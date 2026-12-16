// The MCP server «agent-queue» of the plugin: the address orca-plugin.json gives Orca (`contributes.mcpServers`), which
// Orca offers to the agents it launches. The worker serves it itself — Node's http, on 127.0.0.1 only — with the
// Streamable HTTP transport of MCP: JSON-RPC 2.0 messages POSTed to /mcp, answered as JSON, or, for a tool call, as a
// stream of server-sent events that stays open while the tool works (a review takes minutes): a comment line
// every 15 seconds keeps it alive, progress goes as notifications when the client asked for them, and the answer is the
// last event. Each agent that connects gets a session id (Mcp-Session-Id) with its `initialize`, which it names in every
// later request; the id also tells apart the calls of two agents when one of them cancels its own. The server keeps no
// state of a session and offers tools only.
//
// A tool's answer is its text alone (`content`, with `isError`), never `structuredContent` (#134): when an answer has
// one, Claude Code shows the agent only that and drops the text — through 0.3.10 the agent got a short set of fields
// instead of the rule of the queue or the order of the readiness check. What a tool knows goes into its text.
//
// It answers this computer's agents only, never a web page (#95): a page open in a browser here can send requests to
// 127.0.0.1, so every request is checked before any tool is called —
// - Host must name the server's own host and port (127.0.0.1:<port> or localhost:<port>): the defence against DNS
//   rebinding the MCP specification asks for; otherwise 403;
// - an Origin header of any value — empty, `null` (a sandboxed frame), localhost or 127.0.0.1 with any port, this
//   server's own address, a site — is a browser's, as agents send none: 403;
// - a POST to /mcp must carry a JSON body, Content-Type application/json (any case, parameters such as charset allowed):
//   anything else, or no Content-Type, is 415 before the body is read — a page's text/plain POST needs no CORS
//   preflight, an application/json one does, and the preflight carries an Origin;
// - every message but `initialize` itself needs an Mcp-Session-Id this server issued — a tool call batched with
//   `initialize` too, as the id that very request issues is not its own: without the header 400, with an id the server
//   never issued 404 (the answers of the MCP specification, on which a client starts a new session).
// A session id is a random part and its HMAC-SHA256 under a secret the worker keeps in the plugin's storage
// (plugin/worker.ts), so a session issued before a restart or an update of the plugin is still known after it, and no
// id can be made up without the secret. The ids of 0.2.3 — random, written nowhere — get 404 once after the update to
// 0.2.4, like any id this server never issued, and their agents start a new session.
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto'
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http'

/** The protocol versions this server speaks, newest first. */
export const PROTOCOL_VERSIONS = ['2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05']
/** The largest request body read. */
const MAX_BODY = 4 * 1024 * 1024
/** How often an open stream gets a comment line. */
const KEEPALIVE_MS = 15000

export type ToolResult = {
  /** The whole answer as text: what the agent reads, and all it gets (#134). */
  text: string
  isError?: boolean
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
  /** The secret session ids are signed with (newSecret): a server started again with the same secret knows the
   *  sessions of the earlier one. Without it, a new secret of this server alone (tests). */
  secret?: string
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
/** Whether a body is JSON: Content-Type application/json, in any case, with or without parameters. */
const jsonBody = (type: string): boolean => type.split(';')[0].trim().toLowerCase() === 'application/json'
const isInitialize = (message: unknown): boolean =>
  message !== null && typeof message === 'object' && !Array.isArray(message) && (message as Message).method === 'initialize'

/** A new secret for the session ids: 32 random bytes, as 64 hex digits. */
export const newSecret = (): string => randomBytes(32).toString('hex')

/** The session ids of a secret: a random part and its signature, which only the holder of the secret can make. */
export function sessionIds(secret: string): { issue(): string; issued(id: string): boolean } {
  const sign = (nonce: string) => createHmac('sha256', secret).update(nonce).digest('base64url')
  return {
    issue() {
      const nonce = randomBytes(16).toString('base64url')
      return `${nonce}.${sign(nonce)}`
    },
    issued(id) {
      const parts = /^([A-Za-z0-9_-]{22})\.([A-Za-z0-9_-]{43})$/.exec(id)
      if (!parts) return false
      const expected = new TextEncoder().encode(sign(parts[1]))
      const given = new TextEncoder().encode(parts[2])
      return expected.length === given.length && timingSafeEqual(expected, given)
    }
  }
}

/** Starts the server; rejects when the port cannot be listened on (taken, refused). */
export function startMcpServer(options: McpOptions): Promise<McpServer> {
  const log = options.log ?? (() => undefined)
  let port = options.port
  const open = new Set<ServerResponse>()
  const inFlight = new Map<string, AbortController>()

  const sessions = sessionIds(options.secret ?? newSecret())

  const allowedHost = (host: string): boolean => host === `127.0.0.1:${port}` || host === `localhost:${port}`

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
          // The text and isError only, whatever else the tool's answer holds (#134).
          return result(id, { content: [{ type: 'text', text: answer.text }], isError: answer.isError === true })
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

  /** A refusal of the whole request as a JSON-RPC error without an id. */
  function rpcError(response: ServerResponse, status: number, code: number, message: string): void {
    response.writeHead(status, { 'Content-Type': 'application/json' })
    response.end(JSON.stringify(errorReply(null, code, message)))
  }

  async function serve(request: IncomingMessage, response: ServerResponse): Promise<void> {
    if (!allowedHost(header(request, 'host'))) return plain(response, 403, 'Forbidden: not this server\'s host')
    // The header itself, whatever its value: an empty one is still a browser's.
    if (request.headers.origin !== undefined) return plain(response, 403, 'Forbidden: requests from web pages are refused')
    const path = (request.url ?? '').split('?')[0]
    if (path !== '/mcp') return plain(response, 404, 'Not found: the MCP endpoint is /mcp')
    if (request.method !== 'POST') return plain(response, 405, 'Method not allowed: POST JSON-RPC messages to /mcp', { Allow: 'POST' })
    if (!jsonBody(header(request, 'content-type'))) {
      return plain(response, 415, 'Unsupported Media Type: POST JSON-RPC messages to /mcp as application/json')
    }
    const body = await readBody(request)
    if (body === null) return plain(response, 413, 'Payload too large')
    let parsed: unknown
    try {
      parsed = JSON.parse(body)
    } catch {
      return rpcError(response, 400, -32700, 'Parse error')
    }
    const messages = (Array.isArray(parsed) ? parsed : [parsed]) as Message[]
    // Only `initialize` itself goes without a session; every other message names one this server issued, before any of
    // them is handled.
    const session = header(request, 'mcp-session-id')
    if (messages.length === 0 || !messages.every(isInitialize)) {
      if (session === '') return rpcError(response, 400, -32000, 'Bad Request: Mcp-Session-Id header is required')
      if (!sessions.issued(session)) return rpcError(response, 404, -32001, 'Session not found: start a new session with initialize')
    }
    // A session of its own for every agent that connects (its `initialize`), which it names in its later requests.
    if (messages.some(isInitialize)) response.setHeader('Mcp-Session-Id', sessions.issue())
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
