// `orca plugin test`: the MCP server of the plugin (plugin/mcp.ts) speaks MCP's Streamable HTTP as an agent's client
// does — initialize with the instructions and a session, tools/list, tools/call answered as JSON or as a stream with
// progress —, and refuses what does not come from this computer's agents before any tool is called (#95): another Host,
// any Origin header, a body that is not application/json, a request without a session or with one the server never
// issued — and knows its sessions after a restart with the same secret. Another path or method is refused too. A tool's
// answer is its text alone, never structuredContent (#134).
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
    // More than the text, as the tools of 0.3.10 answered (`structured`): none of it reaches the agent (#134).
    const answer = { text: `echo ${String(args.text)}`, structured: { text: args.text as string }, structuredContent: { text: args.text as string } }
    return answer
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

/** A tool that counts its calls: a refused request never reaches a tool. */
function counted(): { tool: Tool; calls: () => number } {
  let calls = 0
  return {
    calls: () => calls,
    tool: {
      name: 'queue.enqueue',
      title: 'Enqueue',
      description: 'Counts its calls',
      inputSchema: { type: 'object' },
      call: async () => {
        calls++
        return { text: 'created' }
      }
    }
  }
}

async function server(tools: Tool[] = [echo], secret?: string) {
  return startMcpServer({ port: 0, name: 'agent-queue', version: '0.1.0', instructions: 'Call queue.rule first.', tools, secret })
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

/** A new session of a server, as an agent opens it: its `initialize`. */
async function session(url: string): Promise<string> {
  const response = await post(url, { jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: PROTOCOL_VERSIONS[0], capabilities: {} } })
  await response.text()
  const id = response.headers.get('mcp-session-id') ?? ''
  assert.ok(id.length >= 16, 'initialize gives a session id')
  return id
}

const PING = JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping' })
const CALL = JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'queue.enqueue', arguments: { title: 'a task' } } })
const INITIALIZE = { jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: PROTOCOL_VERSIONS[0], capabilities: {} } }

/** The headers of an agent's request: this server's Host, a JSON body, its session; no Origin. */
const agent = (port: number, session: string): Record<string, string> => ({
  Host: `127.0.0.1:${port}`,
  'Content-Type': 'application/json',
  Accept: 'application/json, text/event-stream',
  'Mcp-Session-Id': session
})

/** A raw request with exactly these headers, for those fetch does not let a page set (Host) or always sets. */
function raw(port: number, headers: Record<string, string>, body = PING, method = 'POST'): Promise<{ status: number; body: string }> {
  return new Promise((resolve, reject) => {
    const req = request({ host: '127.0.0.1', port, path: '/mcp', method, headers }, (response) => {
      const chunks: Uint8Array[] = []
      response.on('data', (chunk: Uint8Array) => chunks.push(chunk))
      response.on('end', () => resolve({ status: response.statusCode ?? 0, body: Buffer.concat(chunks).toString('utf8') }))
    })
    req.on('error', reject)
    req.end(body)
  })
}

test('initialize: the server names itself, offers tools and gives the instructions; a session id; the protocol of the client', async () => {
  const mcp = await server([echo])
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
    const unknown = await messages(await post(mcp.url, { jsonrpc: '2.0', id: 2, method: 'initialize', params: { protocolVersion: '1999-01-01' } }))
    assert.equal(unknown[0].result.protocolVersion, PROTOCOL_VERSIONS[0])
  } finally {
    await mcp.close()
  }
})

test('notifications are accepted with 202 and no body; ping answers; an unknown method is an error', async () => {
  const mcp = await server()
  try {
    const own = { 'Mcp-Session-Id': await session(mcp.url) }
    const note = await post(mcp.url, { jsonrpc: '2.0', method: 'notifications/initialized' }, own)
    assert.equal(note.status, 202)
    assert.equal(await note.text(), '')
    assert.deepEqual((await messages(await post(mcp.url, { jsonrpc: '2.0', id: 'p', method: 'ping' }, own)))[0], { jsonrpc: '2.0', id: 'p', result: {} })
    const unknown = (await messages(await post(mcp.url, { jsonrpc: '2.0', id: 3, method: 'resources/list' }, own)))[0]
    assert.equal(unknown.error.code, -32601)
    const parse = await post(mcp.url, '{not json', own)
    assert.equal(parse.status, 400)
    assert.equal((await parse.json()).error.code, -32700)
  } finally {
    await mcp.close()
  }
})

test('tools/list gives every tool with its schema', async () => {
  const mcp = await server()
  try {
    const [reply] = await messages(await post(mcp.url, { jsonrpc: '2.0', id: 1, method: 'tools/list' }, { 'Mcp-Session-Id': await session(mcp.url) }))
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
    }, { 'Mcp-Session-Id': await session(mcp.url) })
    assert.equal(response.headers.get('content-type'), 'text/event-stream')
    const events = await messages(response)
    assert.deepEqual(events[0], { jsonrpc: '2.0', method: 'notifications/progress', params: { progressToken: 'tok', progress: 1, message: 'working' } })
    assert.deepEqual(events[events.length - 1], {
      jsonrpc: '2.0', id: 7,
      result: { content: [{ type: 'text', text: 'echo hi' }], isError: false }
    })
  } finally {
    await mcp.close()
  }
})

test('tools/call as JSON for a client that takes no stream; a refusal and a fault are error results; an unknown tool is an error', async () => {
  const mcp = await server()
  try {
    const own = await session(mcp.url)
    const call = (id: number, params: unknown) =>
      fetch(mcp.url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json', 'Mcp-Session-Id': own },
        body: JSON.stringify({ jsonrpc: '2.0', id, method: 'tools/call', params })
      })
    const plain = await call(1, { name: 'queue.echo', arguments: { text: 'x' } })
    assert.equal(plain.headers.get('content-type'), 'application/json')
    assert.deepEqual((await plain.json()).result, { content: [{ type: 'text', text: 'echo x' }], isError: false })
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

test('#134: every tool call is answered with its text only — content and isError, never structuredContent, whatever else the tool\'s answer holds —: an answer, a refusal and a fault, as a stream and as JSON', async () => {
  const mcp = await server()
  try {
    const own = await session(mcp.url)
    const cases: [string, { content: { type: string; text: string }[]; isError: boolean }][] = [
      ['hi', { content: [{ type: 'text', text: 'echo hi' }], isError: false }],
      ['refuse', { content: [{ type: 'text', text: 'refused: a reason' }], isError: true }],
      ['throw', { content: [{ type: 'text', text: 'a fault of the tool' }], isError: true }]
    ]
    let id = 0
    for (const accept of ['application/json, text/event-stream', 'application/json']) {
      for (const [text, expected] of cases) {
        const response = await fetch(mcp.url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', Accept: accept, 'Mcp-Session-Id': own },
          body: JSON.stringify({ jsonrpc: '2.0', id: ++id, method: 'tools/call', params: { name: 'queue.echo', arguments: { text } } })
        })
        const reply = (await messages(response)).pop()!
        assert.equal(reply.id, id)
        assert.deepEqual(reply.result, expected, `${text}, Accept: ${accept}`)
        assert.ok(!('structuredContent' in reply.result), `${text}, Accept: ${accept}`)
      }
    }
  } finally {
    await mcp.close()
  }
})

test('a cancelled call is aborted: notifications/cancelled of its session and id', async () => {
  const wait = waiting()
  const mcp = await server([wait.tool])
  try {
    const init = await post(mcp.url, { jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: PROTOCOL_VERSIONS[0] } })
    const own = init.headers.get('mcp-session-id') ?? ''
    await init.text()
    let aborted = false
    void wait.aborted.then(() => (aborted = true))
    const call = post(mcp.url, { jsonrpc: '2.0', id: 9, method: 'tools/call', params: { name: 'queue.wait', arguments: {} } }, { 'Mcp-Session-Id': own })
    await new Promise((resolve) => setTimeout(resolve, 100))
    // Another session's cancellation of the same id does not touch it.
    const another = await post(mcp.url, { jsonrpc: '2.0', method: 'notifications/cancelled', params: { requestId: 9 } }, { 'Mcp-Session-Id': await session(mcp.url) })
    assert.equal(another.status, 202)
    await new Promise((resolve) => setTimeout(resolve, 50))
    assert.equal(aborted, false)
    const cancel = await post(mcp.url, { jsonrpc: '2.0', method: 'notifications/cancelled', params: { requestId: 9 } }, { 'Mcp-Session-Id': own })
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
    const own = await session(mcp.url)
    assert.equal((await raw(mcp.port, agent(mcp.port, own))).status, 200)
    assert.equal((await raw(mcp.port, { ...agent(mcp.port, own), Host: `localhost:${mcp.port}` })).status, 200)
    assert.equal((await raw(mcp.port, { ...agent(mcp.port, own), Host: `evil.example:${mcp.port}` })).status, 403)
    assert.equal((await raw(mcp.port, { ...agent(mcp.port, own), Origin: 'https://evil.example' })).status, 403)
    // Its own address is a page's too (#95): 0.2.3 let it through.
    assert.equal((await raw(mcp.port, { ...agent(mcp.port, own), Origin: `http://localhost:${mcp.port}` })).status, 403)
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
    const own = { 'Mcp-Session-Id': await session(first.url) }
    const call = post(first.url, { jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'queue.wait', arguments: {} } }, own).then((r) => r.text()).catch(() => '')
    await new Promise((resolve) => setTimeout(resolve, 100))
    await first.close()
    await wait.aborted
    await call
  } finally {
    await first.close().catch(() => undefined)
  }
})

test('#95, point 1: a request with an Origin header — empty, null, localhost or 127.0.0.1 with any port, the server\'s own address, a site — is 403, and no tool is called', async () => {
  const enqueue = counted()
  const mcp = await server([enqueue.tool])
  try {
    const own = await session(mcp.url)
    const origins = ['', 'null', 'http://localhost', 'http://localhost:3000', `http://localhost:${mcp.port}`, 'http://127.0.0.1:8080', `http://127.0.0.1:${mcp.port}`, 'https://evil.example']
    for (const origin of origins) {
      const answer = await raw(mcp.port, { ...agent(mcp.port, own), Origin: origin }, CALL)
      assert.equal(answer.status, 403, `Origin: «${origin}»`)
      assert.equal(answer.body, 'Forbidden: requests from web pages are refused')
    }
    // A page's initialize gets no session, and a page's GET is refused the same way.
    const init = await raw(mcp.port, { Host: `127.0.0.1:${mcp.port}`, 'Content-Type': 'application/json', Origin: 'null' }, JSON.stringify(INITIALIZE))
    assert.equal(init.status, 403)
    assert.equal((await raw(mcp.port, { Host: `127.0.0.1:${mcp.port}`, Origin: 'null' }, '', 'GET')).status, 403)
    assert.equal(enqueue.calls(), 0)
    // The same call without Origin — the agent's — reaches the tool.
    const call = await raw(mcp.port, agent(mcp.port, own), CALL)
    assert.equal(call.status, 200)
    assert.equal(enqueue.calls(), 1)
  } finally {
    await mcp.close()
  }
})

test('#95, point 2: a POST to /mcp whose body is not application/json, or without Content-Type, is 415 before its body is read; application/json with a charset or in another case is taken', async () => {
  const enqueue = counted()
  const mcp = await server([enqueue.tool])
  try {
    const own = await session(mcp.url)
    const { 'Content-Type': _json, ...untyped } = agent(mcp.port, own)
    for (const type of ['text/plain', 'text/plain;charset=UTF-8', 'application/x-www-form-urlencoded', 'multipart/form-data; boundary=x', 'application/jsonp', 'text/json']) {
      const answer = await raw(mcp.port, { ...untyped, 'Content-Type': type }, CALL)
      assert.equal(answer.status, 415, `Content-Type: ${type}`)
    }
    assert.equal((await raw(mcp.port, untyped, CALL)).status, 415, 'no Content-Type')
    // Before the body is read: a body that is not JSON at all is 415 too, not a parse error.
    assert.equal((await raw(mcp.port, { ...untyped, 'Content-Type': 'text/plain' }, 'not json')).status, 415)
    // fetch with a text body and no type sends text/plain, as a page's does: a POST that needs no CORS preflight.
    const page = await fetch(mcp.url, { method: 'POST', headers: { 'Mcp-Session-Id': own }, body: CALL })
    assert.equal(page.status, 415)
    assert.equal(enqueue.calls(), 0)
    const charset = await raw(mcp.port, { ...untyped, 'Content-Type': 'application/json; charset=utf-8' }, CALL)
    assert.equal(charset.status, 200)
    assert.equal(enqueue.calls(), 1)
    assert.equal((await raw(mcp.port, { ...untyped, 'Content-Type': 'Application/JSON' }, CALL)).status, 200)
    assert.equal(enqueue.calls(), 2)
  } finally {
    await mcp.close()
  }
})

test('#95, point 3: every message but initialize needs a session this server issued — none is 400, an id it never issued is 404 —, a tool call batched with initialize too; no tool is called', async () => {
  const enqueue = counted()
  const mcp = await server([enqueue.tool])
  const other = await server([])
  try {
    const own = await session(mcp.url)
    const { 'Mcp-Session-Id': _session, ...sessionless } = agent(mcp.port, own)
    const none = await raw(mcp.port, sessionless, CALL)
    assert.equal(none.status, 400)
    assert.equal(JSON.parse(none.body).error.code, -32000)
    assert.equal((await raw(mcp.port, { ...sessionless, 'Mcp-Session-Id': '' }, CALL)).status, 400, 'an empty session id')
    for (const message of [PING, JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/list' }), JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' })]) {
      assert.equal((await raw(mcp.port, sessionless, message)).status, 400, message)
    }
    const [nonce, signature] = own.split('.')
    const foreign = [
      'not-issued',
      crypto.randomUUID(), // what 0.2.3 issued
      `${nonce}.${'A'.repeat(signature.length)}`, // its random part with a made-up signature
      `${'A'.repeat(nonce.length)}.${signature}`, // its signature on another random part
      await session(other.url) // issued by another server, whose secret is another
    ]
    for (const id of foreign) {
      const answer = await raw(mcp.port, { ...sessionless, 'Mcp-Session-Id': id }, CALL)
      assert.equal(answer.status, 404, `Mcp-Session-Id: ${id}`)
      assert.equal(JSON.parse(answer.body).error.code, -32001)
    }
    // A tool call batched with initialize: the session that very request issues is not its own.
    const batch = JSON.stringify([INITIALIZE, JSON.parse(CALL)])
    const batched = await raw(mcp.port, sessionless, batch)
    assert.equal(batched.status, 400)
    assert.equal((await raw(mcp.port, { ...sessionless, 'Mcp-Session-Id': 'not-issued' }, batch)).status, 404)
    assert.equal(enqueue.calls(), 0)
    // initialize alone needs none; with its own session the batch is answered, and the tool called.
    assert.equal((await raw(mcp.port, { ...sessionless, 'Mcp-Session-Id': 'not-issued' }, JSON.stringify(INITIALIZE))).status, 200)
    const answered = await raw(mcp.port, agent(mcp.port, own), batch)
    assert.equal(answered.status, 200)
    assert.equal(enqueue.calls(), 1)
  } finally {
    await mcp.close()
    await other.close()
  }
})

test('#95, point 4: a session issued before a restart is known after it — the same secret —, and an id the server never issued is 404 after it too, no tool called', async () => {
  const secret = '5e'.repeat(32)
  const enqueue = counted()
  const before = await server([enqueue.tool], secret)
  const own = await session(before.url)
  await before.close()
  const after = await server([enqueue.tool], secret)
  try {
    const call = await post(after.url, JSON.parse(CALL), { 'Mcp-Session-Id': own })
    assert.equal(call.status, 200)
    assert.equal((await messages(call)).pop()?.result.content[0].text, 'created')
    assert.equal(enqueue.calls(), 1)
    const [nonce] = own.split('.')
    for (const id of ['not-issued', crypto.randomUUID(), `${nonce}.${'A'.repeat(43)}`]) {
      const answer = await post(after.url, JSON.parse(CALL), { 'Mcp-Session-Id': id })
      assert.equal(answer.status, 404, `Mcp-Session-Id: ${id}`)
      await answer.text()
    }
    assert.equal(enqueue.calls(), 1)
  } finally {
    await after.close()
  }
  // A server with another secret does not know it.
  const stranger = await server([enqueue.tool], 'a7'.repeat(32))
  try {
    const answer = await post(stranger.url, JSON.parse(CALL), { 'Mcp-Session-Id': own })
    assert.equal(answer.status, 404)
    await answer.text()
    assert.equal(enqueue.calls(), 1)
  } finally {
    await stranger.close()
  }
})
