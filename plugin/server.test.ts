// `orca plugin test`: the MCP server of the plugin and its state, which the worker keeps in the plugin's storage for the
// panel (plugin/status.ts) — and nothing else: when the server does not start (its port taken by another program) or
// does not reach Claude, the plugin writes no copy of the rule into any project (task #94: the short block in the files
// of a project sends Claude to the server, and without the server the queue is simply not offered), and an agent Orca
// launches goes on as it is. Names and paths are invented.
import { assert, mockHost, mountWorker, test } from 'orca/testing'
import { createServer } from 'node:http'
import { join } from 'node:path'
import * as worker from './worker.ts'
import { project, read } from './fixtures/world.ts'
import { startMcpServer } from './mcp.ts'
import { STATUS_KEY, type McpStatus } from './status.ts'
import { quiet } from './fixtures/github.ts'

// The worker also reads the queues of the connected projects for its panel in the background (plugin/queue.ts): never
// with the real gh here (plugin/worker.test.ts tests that reading).
worker.deps.sys = quiet

worker.options.port = 0

const status = (host: ReturnType<typeof mockHost>) => host.data().storage[STATUS_KEY] as McpStatus

/** A port taken by a program that is not this plugin. */
async function takenPort(): Promise<{ port: number; close: () => Promise<void> }> {
  const server = createServer((_req, res) => {
    res.writeHead(404)
    res.end()
  })
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', () => resolve()))
  const address = server.address() as { port: number }
  return { port: address.port, close: () => new Promise((resolve) => server.close(() => resolve())) }
}

const projects = (main: string) => ({
  'project.list': () => ({ projects: [{ id: 'p1', name: 'shop', kind: 'git', hostId: 'local', path: main }], truncated: false })
})

test('the server did not start: the panel\'s state says why, and no file of a connected project is written', async () => {
  const taken = await takenPort()
  const p = await project({ files: { 'CLAUDE.md': '# Shop\n' } })
  const host = mockHost({ results: projects(p.main) })
  worker.options.port = taken.port
  const running = await mountWorker(worker, { host })
  try {
    assert.equal(worker.running.server, null)
    const state = status(host)
    assert.deepEqual(Object.keys(state), ['server'])
    assert.equal(state.server.state, 'failed')
    assert.match(state.server.reason!, new RegExp(`port ${taken.port} of 127\\.0\\.0\\.1 is in use`))
    assert.equal(await read(join(p.main, 'CLAUDE.md')), '# Shop\n')
    assert.equal(await read(join(p.main, 'AGENTS.md')), null)
    assert.ok(running.logs.some((l) => l.includes('did not start')))
  } finally {
    await running.deactivate()
    worker.options.port = 0
    await taken.close()
    await p.remove()
  }
})

test('the port held by this very plugin of another Orca process: its server serves the agents, nothing is written', async () => {
  const other = await startMcpServer({ port: 0, name: 'agent-queue', version: '0.1.0', instructions: '', tools: [] })
  const p = await project()
  const host = mockHost({ results: projects(p.main) })
  worker.options.port = other.port
  const running = await mountWorker(worker, { host })
  try {
    assert.deepEqual(status(host).server.state, 'running')
    assert.equal(status(host).server.shared, true)
    assert.deepEqual(Object.keys(status(host)), ['server'])
    assert.equal(await read(join(p.main, 'CLAUDE.md')), null)
  } finally {
    await running.deactivate()
    worker.options.port = 0
    await other.close()
    await p.remove()
  }
})

test('a running server; Claude launched in a connected project goes on unchanged, and nothing waits for its connection or writes a file', async () => {
  const p = await project({ files: { 'CLAUDE.md': '# Shop\n' } })
  const host = mockHost({
    results: {
      ...projects(p.main),
      'workspace.list': { workspaces: [{ id: 'ws', kind: 'worktree', name: 'task', projectId: 'p1', path: p.main, branch: 'agent/issue-1', hostId: 'local' }], truncated: false }
    }
  })
  // The hook of earlier versions, run through the worker as Orca would if a manifest still declared it.
  const running = await mountWorker(worker, { host, hooks: ['agent.launch.before'] })
  try {
    assert.equal(status(host).server.state, 'running')
    const event = { agent: 'claude', workspaceId: 'ws', workspaceKind: 'worktree' as const, command: 'claude', env: {} }
    assert.deepEqual(await running.hooks.fire('agent.launch.before', event), { kind: 'continue', event })
    await new Promise((resolve) => setTimeout(resolve, 50))
    assert.equal(await read(join(p.main, 'CLAUDE.md')), '# Shop\n')
    assert.equal(await read(join(p.main, 'AGENTS.md')), null)
    assert.deepEqual(Object.keys(status(host)), ['server'])
  } finally {
    await running.deactivate()
    await p.remove()
  }
})
