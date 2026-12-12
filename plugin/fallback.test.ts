// `orca plugin test`: when the MCP server does not reach Claude, the plugin writes the rule of the queue into the
// project as a file, as `agent-queue rules` does, and records it for the panel (plugin/fallback.ts):
//   - the server did not start (its port taken by another program): every connected project of this computer at once;
//   - Claude, launched by Orca in a connected project (the hook agent.launch.before), did not connect in time.
// A project the bash kit leads, one without the queue and one on another host are never written; a launch whose
// Claude connects in time writes nothing; the hook never changes the launch. Which projects' Claude has connected on
// this computer is recorded — for the move of a project from the kit (plugin/move.ts) —, only when the launches waiting
// for a connection are all of one project.
import { assert, mockHost, mountWorker, test } from 'orca/testing'
import { createServer } from 'node:http'
import { join } from 'node:path'
import * as worker from './worker.ts'
import { KIT_BLOCK, McpClient, project, read, until } from './fixtures/world.ts'
import { startMcpServer } from './mcp.ts'
import { BEGIN } from './rulefile.ts'
import { RULE_MARK } from './rule.ts'
import { STATUS_KEY, type McpStatus } from './status.ts'
import { quiet } from './fixtures/github.ts'

// The worker also reads the queues of the connected projects for its panel in the background (plugin/queue.ts): never
// with the real gh here (plugin/worker.test.ts tests that reading).
worker.deps.sys = quiet

worker.options.port = 0

const launch = (agent: string, workspaceId: string | null) => ({ agent, workspaceId, workspaceKind: 'worktree' as const, command: agent, env: {} })
const status = (host: ReturnType<typeof mockHost>) => host.data().storage[STATUS_KEY] as McpStatus
const holdsRule = async (main: string, file: string) => ((await read(join(main, file))) ?? '').includes(`${BEGIN}\n${RULE_MARK}`)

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

test('the server did not start: every project of this computer the plugin connected gets the rule as a file, the others none; the panel\'s record names it', async () => {
  const taken = await takenPort()
  const plugin = await project({ files: { 'CLAUDE.md': '# Shop\n' } })
  const kit = await project({ files: { 'CLAUDE.md': `${KIT_BLOCK}\n` } })
  const none = await project({ config: null })
  const remote = await project()
  const unmarked = await project({ config: { repo: 'example-owner/old-shop' } })
  const host = mockHost({
    results: {
      'project.list': () => ({
        projects: [
          { id: 'p1', name: 'shop', kind: 'git', hostId: 'local', path: plugin.main },
          { id: 'p2', name: 'kit-led', kind: 'git', hostId: 'local', path: kit.main },
          { id: 'p3', name: 'no-queue', kind: 'git', hostId: 'local', path: none.main },
          { id: 'p4', name: 'remote', kind: 'git', hostId: 'ssh:box', path: remote.main },
          { id: 'p5', name: 'old-shop', kind: 'git', hostId: 'local', path: unmarked.main }
        ],
        truncated: false
      })
    }
  })
  worker.options.port = taken.port
  const running = await mountWorker(worker, { host })
  try {
    assert.equal(worker.running.server, null)
    const state = status(host)
    assert.equal(state.server.state, 'failed')
    assert.match(state.server.reason!, new RegExp(`port ${taken.port} of 127\\.0\\.0\\.1 is in use`))
    assert.deepEqual(
      state.fallbacks.map((f) => ({ project: f.project, kind: f.kind, files: f.files })),
      [{ project: plugin.main, kind: 'server', files: ['CLAUDE.md', 'AGENTS.md'] }]
    )
    assert.ok((await read(join(plugin.main, 'CLAUDE.md')))!.startsWith('# Shop\n'))
    assert.ok(await holdsRule(plugin.main, 'CLAUDE.md'))
    assert.ok(await holdsRule(plugin.main, 'AGENTS.md'))
    assert.equal(await read(join(kit.main, 'CLAUDE.md')), `${KIT_BLOCK}\n`)
    assert.equal(await read(join(kit.main, 'AGENTS.md')), null)
    assert.equal(await read(join(none.main, 'CLAUDE.md')), null)
    assert.equal(await read(join(remote.main, 'CLAUDE.md')), null)
    assert.equal(await read(join(unmarked.main, 'CLAUDE.md')), null)
    assert.ok(running.logs.some((l) => l.includes('did not start')))
  } finally {
    await running.deactivate()
    worker.options.port = 0
    await taken.close()
    for (const p of [plugin, kit, none, remote, unmarked]) await p.remove()
  }
})

test('the port held by this very plugin of another Orca process: its server serves the agents, nothing is written', async () => {
  const other = await startMcpServer({ port: 0, name: 'agent-queue', version: '0.1.0', instructions: '', tools: [] })
  const p = await project()
  const host = mockHost({ results: { 'project.list': () => ({ projects: [{ id: 'p1', name: 'shop', kind: 'git', hostId: 'local', path: p.main }], truncated: false }) } })
  worker.options.port = other.port
  const running = await mountWorker(worker, { host })
  try {
    assert.equal(status(host).server.state, 'running')
    assert.equal(status(host).server.shared, true)
    assert.deepEqual(status(host).fallbacks, [])
    assert.equal(await read(join(p.main, 'CLAUDE.md')), null)
  } finally {
    await running.deactivate()
    worker.options.port = 0
    await other.close()
    await p.remove()
  }
})

test('Claude launched in a connected project without connecting in time: the project gets the rule as a file; the launch goes on unchanged', async () => {
  const p = await project()
  const kit = await project({ files: { 'AGENTS.md': `${KIT_BLOCK}\n` } })
  const host = mockHost({
    results: {
      'workspace.list': () => ({
        workspaces: [
          { id: 'ws-task', kind: 'worktree', name: 'feature', path: p.dir, branch: 'feature', hostId: 'local' },
          { id: 'ws-kit', kind: 'worktree', name: 'kit', path: kit.dir, branch: 'main', hostId: 'local' }
        ],
        truncated: false
      })
    }
  })
  worker.options.connectWaitMs = 150
  const running = await mountWorker(worker, { host })
  try {
    assert.equal(status(host).server.state, 'running')
    const decision = await running.hooks.fire('agent.launch.before', launch('claude', 'ws-task'))
    assert.deepEqual(decision, { kind: 'continue', event: launch('claude', 'ws-task') })
    await running.hooks.fire('agent.launch.before', launch('codex', 'ws-task'))
    await running.hooks.fire('agent.launch.before', launch('claude', 'ws-kit'))
    await until(async () => status(host).fallbacks.length > 0)
    await new Promise((resolve) => setTimeout(resolve, 300))
    assert.deepEqual(
      status(host).fallbacks.map((f) => ({ project: f.project, kind: f.kind, files: f.files })),
      [{ project: p.main, kind: 'connect', files: ['CLAUDE.md', 'AGENTS.md'] }]
    )
    assert.ok(await holdsRule(p.main, 'CLAUDE.md'))
    assert.equal(await read(join(kit.main, 'CLAUDE.md')), null)
  } finally {
    await running.deactivate()
    worker.options.connectWaitMs = 3 * 60 * 1000
    await p.remove()
    await kit.remove()
  }
})

test('Claude that connects in time writes nothing; a record whose file no longer holds the rule is dropped at the next start', async () => {
  const p = await project()
  const host = mockHost({
    results: { 'workspace.list': () => ({ workspaces: [{ id: 'ws', kind: 'folder', name: 'shop', path: p.main, branch: 'main', hostId: 'local' }], truncated: false }) },
    storage: {
      [STATUS_KEY]: {
        server: { state: 'failed', url: 'http://127.0.0.1:1/mcp', reason: 'old', at: 1 },
        fallbacks: [{ project: p.main, name: 'shop', kind: 'server', at: 1, files: ['CLAUDE.md'] }]
      }
    }
  })
  worker.options.connectWaitMs = 150
  const running = await mountWorker(worker, { host })
  try {
    assert.deepEqual(status(host).fallbacks, [], 'the owner removed the file rule: the old record is gone')
    assert.equal(status(host).server.state, 'running')
    await running.hooks.fire('agent.launch.before', launch('claude', 'ws'))
    await new McpClient(worker.running.server!.url).initialize()
    await new Promise((resolve) => setTimeout(resolve, 400))
    assert.deepEqual(status(host).fallbacks, [])
    assert.equal(await read(join(p.main, 'CLAUDE.md')), null)
  } finally {
    await running.deactivate()
    worker.options.connectWaitMs = 3 * 60 * 1000
    await p.remove()
  }
})

test('the projects whose Claude connected on this computer: recorded when every launch waiting is of one project, kept over a restart', async () => {
  const p = await project()
  const q = await project()
  const host = mockHost({
    results: {
      'workspace.list': () => ({
        workspaces: [
          { id: 'ws-p', kind: 'worktree', name: 'shop-task', path: p.dir, branch: 'feature', hostId: 'local' },
          { id: 'ws-q', kind: 'worktree', name: 'blog-task', path: q.dir, branch: 'feature', hostId: 'local' }
        ],
        truncated: false
      })
    }
  })
  worker.options.connectWaitMs = 60_000
  let running = await mountWorker(worker, { host })
  const connected = () => (status(host).connected ?? []).map((c) => c.project)
  try {
    // One launch of Claude in p, then a Claude connects: p is proved.
    await running.hooks.fire('agent.launch.before', launch('claude', 'ws-p'))
    await new McpClient(worker.running.server!.url).initialize('claude-code')
    await until(async () => connected().length > 0)
    assert.deepEqual(connected(), [p.main])
    // Launches in p and q at once: the Claude that connects proves neither.
    await running.hooks.fire('agent.launch.before', launch('claude', 'ws-p'))
    await running.hooks.fire('agent.launch.before', launch('claude', 'ws-q'))
    await new McpClient(worker.running.server!.url).initialize('claude-code')
    // Another client than Claude proves nothing either.
    await running.hooks.fire('agent.launch.before', launch('claude', 'ws-q'))
    await new McpClient(worker.running.server!.url).initialize('test-agent')
    await new Promise((resolve) => setTimeout(resolve, 200))
    assert.deepEqual(connected(), [p.main])
    // Now only launches of q wait: q is proved.
    await new McpClient(worker.running.server!.url).initialize('claude-code')
    await until(async () => connected().length > 1)
    assert.deepEqual(connected().sort(), [p.main, q.main].sort())
    // A restart keeps the record.
    await running.deactivate()
    const again = mockHost({ storage: host.data().storage as never })
    running = await mountWorker(worker, { host: again })
    await until(async () => status(again).server.state === 'running')
    assert.deepEqual((status(again).connected ?? []).map((c) => c.project).sort(), [p.main, q.main].sort())
  } finally {
    await running.deactivate()
    worker.options.connectWaitMs = 3 * 60 * 1000
    await p.remove()
    await q.remove()
  }
})
