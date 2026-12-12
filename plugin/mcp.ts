// The MCP server «agent-queue» of the plugin: the address orca-plugin.json gives Orca (`contributes.mcpServers`), which
// Orca offers to the agents it launches. The worker serves it itself — Node's http, on 127.0.0.1 only — with the
// Streamable HTTP transport of MCP: JSON-RPC 2.0 messages POSTed to /mcp, answered as JSON, or, for a tool call, as a
// stream of server-sent events that stays open while the tool works (a review by Codex takes minutes): a comment line
// every 15 seconds keeps it alive, progress goes as notifications when the client asked for them, and the answer is the
// last event. Each agent that connects gets a session id (Mcp-Session-Id), which only tells apart the calls of two agents
// when one of them cancels its own; the server keeps no other state of a session and offers tools only.
//
// Only this computer may call it: the socket listens on 127.0.0.1, a request must name the server's own host and port
// (Host: 127.0.0.1:<port> or localhost:<port>), and a request from a web page (an Origin header of another origin) is
// refused — the defence against DNS rebinding that the MCP specification asks for.
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http'

/** The protocol versions this server speaks, newest first. */
export const PROTOCOL_VERSIONS = ['2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05']
/** The largest request body read. */
const MAX_BODY = 4 * 1024 * 1024
/** How often an open stream gets a comment line. */
const KEEPALIVE_MS = 15000

export type ToolResult = {
  /** The answer as text, what the agent reads. */
  text: string
  isError?: boolean
  /** The same answer as data. */
  structured?: Record<string, unknown>
}

export type ToolContext = {
  /** Aborted when the client cancels the call or goes away. */
  signal: AbortSignal
  /** A progress message; sent only when the client asked for progress. */
  progress(message: string): void
}

export type Tool = {
  name: string
  title: string
  description: string
  inputSchema: Record<string, unknown>
  call(args: Record<string, unknown>, context: ToolContext): Promise<ToolResult>
}

export type McpOptions = {
  /** The port; 0 picks a free one (tests). */
  port: number
  name: string
  version: string
  instructions: string
  tools: readonly Tool[]
  /** Called on every `initialize`: an agent connected. */
  onInitialize?: (client: { name?: string; version?: string }) => void
  log?: (message: string) => void
}

export type McpServer = {
  port: number
  url: string
  close(): Promise<void>
}

type Message = { jsonrpc?: unknown; id?: unknown; method?: unknown; params?: unknown }
type Reply = { jsonrpc: '2.0'; id: unknown; result?: unknown; error?: { code: number; message: string } }

const errorReply = (id: unknown, code: number, message: string): Reply => ({ jsonrpc: '2.0', id, error: { code, message } })
const header = (request: IncomingMessage, name: string): string => {
  const value = request.headers[name]
  return Array.isArray(value) ? value.join(',') : (value ?? '')
}

/** Starts the server; rejects when the port cannot be listened on (taken, refused). */
export function startMcpServer(options: McpOptions): Promise<McpServer> {
  const log = options.log ?? (() => undefined)
  let port = options.port
  const open = new Set<ServerResponse>()
  const inFlight = new Map<string, AbortController>()

  const allowedHost = (host: string): boolean => host === `127.0.0.1:${port}` || host === `localhost:${port}`
  const allowedOrigin = (origin: string): boolean =>
    origin === '' || origin === 'null' || /^https?:\/\/(127\.0\.0\.1|localhost)(:[0-9]+)?$/.test(origin)

  const result = (id: unknown, value: unknown): Reply => ({ jsonrpc: '2.0', id, result: value })

  /** The answer to one request; null for a notification or a response. */
  async function handle(
    message: Message,
    context: { session: string; stream: (data: unknown) => void; signal: AbortSignal }
  ): Promise<Reply | null> {
    if (message === null || typeof message !== 'object' || Array.isArray(message) || message.jsonrpc !== '2.0') {
      return errorReply(null, -32600, 'Invalid Request: a JSON-RPC 2.0 message expected')
    }
    const { id, method } = message
    if (typeof method !== 'string') return id === undefined ? null : errorReply(id, -32600, 'Invalid Request: no method')
    const params = (message.params ?? {}) as Record<string, unknown>
    if (id === undefined || id === null) {
      if (method === 'notifications/cancelled') {
        const requestId = (params as { requestId?: unknown }).requestId
        inFlight.get(`${context.session} ${JSON.stringify(requestId)}`)?.abort()
      }
      return null
    }
    switch (method) {
      case 'initialize': {
        const asked = typeof params.protocolVersion === 'string' ? params.protocolVersion : ''
        const clientInfo = (params.clientInfo ?? {}) as { name?: string; version?: string }
        options.onInitialize?.(clientInfo)
        return result(id, {
          protocolVersion: PROTOCOL_VERSIONS.includes(asked) ? asked : PROTOCOL_VERSIONS[0],
          capabilities: { tools: { listChanged: false } },
          serverInfo: { name: options.name, title: 'Agent Queue', version: options.version },
          instructions: options.instructions
        })
      }
      case 'ping':
        return result(id, {})
      case 'tools/list':
        return result(id, {
          tools: options.tools.map((tool) => ({ name: tool.name, title: tool.title, description: tool.description, inputSchema: tool.inputSchema }))
        })
      case 'tools/call': {
        const tool = options.tools.find((t) => t.name === params.name)
        if (!tool) return errorReply(id, -32602, `Unknown tool: ${String(params.name)}`)
        const args = (params.arguments ?? {}) as Record<string, unknown>
        const token = (params._meta as { progressToken?: unknown } | undefined)?.progressToken
        let step = 0
        const controller = new AbortController()
        // Two agents may use the same request ids: a call is known by its session and id.
        const key = `${context.session} ${JSON.stringify(id)}`
        inFlight.set(key, controller)
        const onAbort = () => controller.abort()
        context.signal.addEventListener('abort', onAbort)
        try {
          const answer = await tool.call(args, {
            signal: controller.signal,
            progress: (text) => {
              if (token === undefined) return
              step++
              context.stream({ jsonrpc: '2.0', method: 'notifications/progress', params: { progressToken: token, progress: step, message: text } })
            }
          })
          return result(id, {
            content: [{ type: 'text', text: answer.text }],
            ...(answer.structured ? { structuredContent: answer.structured } : {}),
            isError: answer.isError === true
          })
        } catch (error) {
          log(`tool ${tool.name} failed: ${error instanceof Error ? error.stack ?? error.message : String(error)}`)
          return result(id, { content: [{ type: 'text', text: error instanceof Error ? error.message : String(error) }], isError: true })
        } finally {
          inFlight.delete(key)
          context.signal.removeEventListener('abort', onAbort)
        }
      }
      default:
        return errorReply(id, -32601, `Method not found: ${method}`)
    }
  }

  function readBody(request: IncomingMessage): Promise<string | null> {
    return new Promise((resolve) => {
      const chunks: Uint8Array[] = []
      let size = 0
      request.on('data', (chunk: Uint8Array) => {
        size += chunk.length
        if (size > MAX_BODY) {
          resolve(null)
          request.destroy()
        } else chunks.push(chunk)
      })
      request.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')))
      request.on('error', () => resolve(null))
    })
  }

  function plain(response: ServerResponse, status: number, text: string, extra: Record<string, string> = {}): void {
    response.writeHead(status, { 'Content-Type': 'text/plain; charset=utf-8', ...extra })
    response.end(text)
  }

  async function serve(request: IncomingMessage, response: ServerResponse): Promise<void> {
    if (!allowedHost(header(request, 'host'))) return plain(response, 403, 'Forbidden: not this server\'s host')
    if (!allowedOrigin(header(request, 'origin'))) return plain(response, 403, 'Forbidden: requests from web pages are refused')
    const path = (request.url ?? '').split('?')[0]
    if (path !== '/mcp') return plain(response, 404, 'Not found: the MCP endpoint is /mcp')
    if (request.method !== 'POST') return plain(response, 405, 'Method not allowed: POST JSON-RPC messages to /mcp', { Allow: 'POST' })
    const body = await readBody(request)
    if (body === null) return plain(response, 413, 'Payload too large')
    let parsed: unknown
    try {
      parsed = JSON.parse(body)
    } catch {
      response.writeHead(400, { 'Content-Type': 'application/json' })
      response.end(JSON.stringify(errorReply(null, -32700, 'Parse error')))
      return
    }
    const messages = (Array.isArray(parsed) ? parsed : [parsed]) as Message[]
    // A session of its own for every agent that connects (its `initialize`), which it names in its later requests.
    let session = header(request, 'mcp-session-id')
    if (messages.some((m) => m && typeof m === 'object' && m.method === 'initialize')) {
      session = crypto.randomUUID()
      response.setHeader('Mcp-Session-Id', session)
    }
    const requests = messages.filter((m) => m && typeof m === 'object' && m.id !== undefined && m.id !== null && typeof m.method === 'string')
    if (requests.length === 0) {
      for (const m of messages) await handle(m, { session, stream: () => undefined, signal: new AbortController().signal })
      response.writeHead(202)
      response.end()
      return
    }
    const gone = new AbortController()
    response.on('close', () => {
      if (!response.writableEnded) gone.abort()
    })
    // A tool call is answered as a stream: its headers go at once, and comment lines keep it open while the tool works.
    const streaming = header(request, 'accept').includes('text/event-stream') && requests.some((m) => m.method === 'tools/call')
    let keepalive: ReturnType<typeof setInterval> | null = null
    const send = (data: unknown) => {
      if (streaming && !response.writableEnded) response.write(`event: message\ndata: ${JSON.stringify(data)}\n\n`)
    }
    if (streaming) {
      response.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-cache', Connection: 'keep-alive' })
      response.flushHeaders()
      open.add(response)
      keepalive = setInterval(() => {
        if (!response.writableEnded) response.write(': keepalive\n\n')
      }, KEEPALIVE_MS)
    }
    try {
      const replies = (await Promise.all(messages.map((m) => handle(m, { session, stream: send, signal: gone.signal })))).filter(
        (r): r is Reply => r !== null
      )
      const answer = Array.isArray(parsed) ? replies : replies[0]
      if (streaming) {
        send(answer)
        response.end()
      } else {
        response.writeHead(200, { 'Content-Type': 'application/json' })
        response.end(JSON.stringify(answer))
      }
    } finally {
      if (keepalive) clearInterval(keepalive)
      open.delete(response)
    }
  }

  const server = createServer((request, response) => {
    serve(request, response).catch((error) => {
      log(`MCP request failed: ${error instanceof Error ? error.message : String(error)}`)
      if (!response.headersSent) plain(response, 500, 'Internal error')
      else if (!response.writableEnded) response.end()
    })
  })

  return new Promise((resolve, reject) => {
    server.once('error', reject)
    server.listen(options.port, '127.0.0.1', () => {
      server.off('error', reject)
      server.on('error', (error: Error) => log(`MCP server error: ${error.message}`))
      const address = server.address()
      port = typeof address === 'object' && address !== null ? address.port : options.port
      // The worker's process lives as long as Orca keeps it; the server never holds it alive on its own.
      server.unref()
      resolve({
        port,
        url: `http://127.0.0.1:${port}/mcp`,
        close: () =>
          new Promise<void>((done) => {
            for (const controller of inFlight.values()) controller.abort()
            for (const response of open) if (!response.writableEnded) response.end()
            server.close(() => done())
            server.closeAllConnections()
          })
      })
    })
  })
}
