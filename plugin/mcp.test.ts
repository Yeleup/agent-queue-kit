// `orca plugin test`: the MCP server of the plugin (plugin/mcp.ts) speaks MCP's Streamable HTTP as an agent's client
// does — initialize with the instructions, tools/list, tools/call answered as JSON or as a stream with progress —, and
// refuses what does not come from this computer's agents: another Host, a web page's Origin, another path or method.
import { assert, test } from 'orca/testing'
import { request } from 'node:http'
import { PROTOCOL_VERSIONS, startMcpServer, type Tool } from './mcp.ts'

const echo: Tool = {
  name: 'queue.echo',
  title: 'Echo',
  description: 'Answers its text',
  inputSchema: { type: 'object', properties: { text: { type: 'string' } } },
  call: async (args, context) => {
    context.progress('working')
    if (args.text === 'refuse') return { text: 'refused: a reason', isError: true }
    if (args.text === 'throw') throw new Error('a fault of the tool')
    return { text: `echo ${String(args.text)}`, structured: { text: args.text as string } }
  }
}

/** A tool that answers only when its call is aborted (the client went away or cancelled). */
function waiting(): { tool: Tool; aborted: Promise<void> } {
  let done: () => void = () => undefined
  const aborted = new Promise<void>((resolve) => (done = resolve))
  return {
    aborted,
    tool: {
      name: 'queue.wait',
      title: 'Wait',
      description: 'Waits to be aborted',
      inputSchema: { type: 'object' },
      call: (_args, context) =>
        new Promise((resolve) => {
          context.signal.addEventListener('abort', () => {
            done()
            resolve({ text: 'aborted' })
          })
        })
    }
  }
}

async function server(tools: Tool[] = [echo], onInitialize?: () => void) {
  return startMcpServer({ port: 0, name: 'agent-queue', version: '0.1.0', instructions: 'Call queue.rule first.', tools, onInitialize })
}

const post = (url: string, body: unknown, headers: Record<string, string> = {}) =>
  fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream', ...headers },
    body: typeof body === 'string' ? body : JSON.stringify(body)
  })

/** The JSON-RPC messages of an answer: one JSON body, or the `data:` lines of a stream. */
async function messages(response: Response): Promise<Record<string, any>[]> {
  const text = await response.text()
  if ((response.headers.get('content-type') ?? '').startsWith('text/event-stream')) {
    return text
      .split('\n')
      .filter((line) => line.startsWith('data: '))
      .map((line) => JSON.parse(line.slice(6)))
  }
  return [JSON.parse(text)]
}

/** A raw request, for the headers fetch does not let a page set (Host). */
function raw(port: number, headers: Record<string, string>): Promise<number> {
  return new Promise((resolve, reject) => {
    const req = request({ host: '127.0.0.1', port, path: '/mcp', method: 'POST', headers: { 'Content-Type': 'application/json', ...headers } }, (response) => {
      response.on('data', () => undefined)
      response.on('end', () => resolve(response.statusCode ?? 0))
    })
    req.on('error', reject)
    req.end(JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping' }))
  })
}

test('initialize: the server names itself, offers tools and gives the instructions; a session id; the protocol of the client', async () => {
  let connected = 0
  const mcp = await server([echo], () => connected++)
  try {
    assert.match(mcp.url, /^http:\/\/127\.0\.0\.1:[0-9]+\/mcp$/)
    const response = await post(mcp.url, {
      jsonrpc: '2.0', id: 1, method: 'initialize',
      params: { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'claude-code', version: '9' } }
    })
    assert.equal(response.status, 200)
    assert.ok((response.headers.get('mcp-session-id') ?? '').length >= 16)
    const [reply] = await messages(response)
    assert.equal(reply.id, 1)
    assert.equal(reply.result.protocolVersion, '2025-06-18')
    assert.deepEqual(reply.result.serverInfo, { name: 'agent-queue', title: 'Agent Queue', version: '0.1.0' })
    assert.deepEqual(reply.result.capabilities, { tools: { listChanged: false } })
    assert.equal(reply.result.instructions, 'Call queue.rule first.')
    assert.equal(connected, 1)
    const unknown = await messages(await post(mcp.url, { jsonrpc: '2.0', id: 2, method: 'initialize', params: { protocolVersion: '1999-01-01' } }))
    assert.equal(unknown[0].result.protocolVersion, PROTOCOL_VERSIONS[0])
  } finally {
    await mcp.close()
  }
})

test('notifications are accepted with 202 and no body; ping answers; an unknown method is an error', async () => {
  const mcp = await server()
  try {
    const note = await post(mcp.url, { jsonrpc: '2.0', method: 'notifications/initialized' })
    assert.equal(note.status, 202)
    assert.equal(await note.text(), '')
    assert.deepEqual((await messages(await post(mcp.url, { jsonrpc: '2.0', id: 'p', method: 'ping' })))[0], { jsonrpc: '2.0', id: 'p', result: {} })
    const unknown = (await messages(await post(mcp.url, { jsonrpc: '2.0', id: 3, method: 'resources/list' })))[0]
    assert.equal(unknown.error.code, -32601)
    const parse = await post(mcp.url, '{not json')
    assert.equal(parse.status, 400)
    assert.equal((await parse.json()).error.code, -32700)
  } finally {
    await mcp.close()
  }
})

test('tools/list gives every tool with its schema', async () => {
  const mcp = await server()
  try {
    const [reply] = await messages(await post(mcp.url, { jsonrpc: '2.0', id: 1, method: 'tools/list' }))
    assert.deepEqual(reply.result.tools, [
      { name: 'queue.echo', title: 'Echo', description: 'Answers its text', inputSchema: { type: 'object', properties: { text: { type: 'string' } } } }
    ])
  } finally {
    await mcp.close()
  }
})

test('tools/call as a stream: progress for a progress token, then the result as the last event', async () => {
  const mcp = await server()
  try {
    const response = await post(mcp.url, {
      jsonrpc: '2.0', id: 7, method: 'tools/call', params: { name: 'queue.echo', arguments: { text: 'hi' }, _meta: { progressToken: 'tok' } }
    })
    assert.equal(response.headers.get('content-type'), 'text/event-stream')
    const events = await messages(response)
    assert.deepEqual(events[0], { jsonrpc: '2.0', method: 'notifications/progress', params: { progressToken: 'tok', progress: 1, message: 'working' } })
    assert.deepEqual(events[events.length - 1], {
      jsonrpc: '2.0', id: 7,
      result: { content: [{ type: 'text', text: 'echo hi' }], structuredContent: { text: 'hi' }, isError: false }
    })
  } finally {
    await mcp.close()
  }
})

test('tools/call as JSON for a client that takes no stream; a refusal and a fault are error results; an unknown tool is an error', async () => {
  const mcp = await server()
  try {
    const call = (id: number, params: unknown) =>
      fetch(mcp.url, { method: 'POST', headers: { 'Content-Type': 'application/json', Accept: 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id, method: 'tools/call', params }) })
    const plain = await call(1, { name: 'queue.echo', arguments: { text: 'x' } })
    assert.equal(plain.headers.get('content-type'), 'application/json')
    assert.equal((await plain.json()).result.content[0].text, 'echo x')
    const refused = await (await call(2, { name: 'queue.echo', arguments: { text: 'refuse' } })).json()
    assert.deepEqual(refused.result, { content: [{ type: 'text', text: 'refused: a reason' }], isError: true })
    const fault = await (await call(3, { name: 'queue.echo', arguments: { text: 'throw' } })).json()
    assert.deepEqual(fault.result, { content: [{ type: 'text', text: 'a fault of the tool' }], isError: true })
    const unknown = await (await call(4, { name: 'queue.nothing', arguments: {} })).json()
    assert.equal(unknown.error.code, -32602)
  } finally {
    await mcp.close()
  }
})

test('a cancelled call is aborted: notifications/cancelled of its session and id', async () => {
  const wait = waiting()
  const mcp = await server([wait.tool])
  try {
    const init = await post(mcp.url, { jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: PROTOCOL_VERSIONS[0] } })
    const session = init.headers.get('mcp-session-id') ?? ''
    await init.text()
    const call = post(mcp.url, { jsonrpc: '2.0', id: 9, method: 'tools/call', params: { name: 'queue.wait', arguments: {} } }, { 'Mcp-Session-Id': session })
    await new Promise((resolve) => setTimeout(resolve, 100))
    // Another session's cancellation of the same id does not touch it.
    await post(mcp.url, { jsonrpc: '2.0', method: 'notifications/cancelled', params: { requestId: 9 } }, { 'Mcp-Session-Id': 'another' })
    const cancel = await post(mcp.url, { jsonrpc: '2.0', method: 'notifications/cancelled', params: { requestId: 9 } }, { 'Mcp-Session-Id': session })
    assert.equal(cancel.status, 202)
    await wait.aborted
    const events = await messages(await call)
    assert.equal(events[events.length - 1].result.content[0].text, 'aborted')
  } finally {
    await mcp.close()
  }
})

test('only this computer\'s agents: another Host, a web page\'s Origin, another path or method are refused', async () => {
  const mcp = await server()
  try {
    assert.equal(await raw(mcp.port, { Host: `127.0.0.1:${mcp.port}` }), 200)
    assert.equal(await raw(mcp.port, { Host: `localhost:${mcp.port}` }), 200)
    assert.equal(await raw(mcp.port, { Host: `evil.example:${mcp.port}` }), 403)
    assert.equal(await raw(mcp.port, { Host: `127.0.0.1:${mcp.port}`, Origin: 'https://evil.example' }), 403)
    assert.equal(await raw(mcp.port, { Host: `127.0.0.1:${mcp.port}`, Origin: `http://localhost:${mcp.port}` }), 200)
    const other = await fetch(mcp.url.replace('/mcp', '/other'), { method: 'POST', body: '{}' })
    assert.equal(other.status, 404)
    const get = await fetch(mcp.url)
    assert.equal(get.status, 405)
    assert.equal(get.headers.get('allow'), 'POST')
  } finally {
    await mcp.close()
  }
})

test('a taken port rejects the start with EADDRINUSE; close ends a call still running', async () => {
  const wait = waiting()
  const first = await server([wait.tool])
  try {
    await assert.rejects(() => startMcpServer({ port: first.port, name: 'agent-queue', version: '0.1.0', instructions: '', tools: [] }), (error: any) => error.code === 'EADDRINUSE')
    const call = post(first.url, { jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'queue.wait', arguments: {} } }).then((r) => r.text()).catch(() => '')
    await new Promise((resolve) => setTimeout(resolve, 100))
    await first.close()
    await wait.aborted
    await call
  } finally {
    await first.close().catch(() => undefined)
  }
})
