// `orca plugin test` (tests/plugin.sh runs it): the worker keeps the tooltip of the status bar item in the language of
// the setting `language`, and answers the panel: the projects of Orca, the form of a project and its save (on a real git
// repository with a fake gh, plugin/fixtures/repo.ts), «Проверить запуском» in a terminal of the main checkout.
import { afterEach, assert, hostError, mockHost, mount, mountWorker, test, type MockHost } from 'orca/testing'
import { settings } from 'orca'
import * as worker from './worker.ts'
import * as panelModule from './panel.tsx'
import { texts } from './i18n.ts'
import { CHECK_LIMITS, checkLine } from './check.ts'
import { DATA_RULE_TEMPLATE } from './config.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import type { CheckState } from './protocol.ts'
import type { Sys } from './sys.ts'

let open: Bench | undefined
afterEach(async () => {
  worker.deps.sys = null
  await open?.done()
  open = undefined
})

// The MCP server of the worker listens on a free port of its own here, never on the one of orca-plugin.json.
worker.options.port = 0

test('at start, the status bar item gets the tooltip of the default language (Russian)', async () => {
  const running = await mountWorker(worker)
  assert.deepEqual(running.host.callsOf('statusBar.update'), [{ id: 'queue', tooltip: texts('ru').statusTooltip }])
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('with the setting «English», the tooltip is English', async () => {
  const running = await mountWorker(worker, { host: mockHost({ settings: { language: 'en' } }) })
  assert.deepEqual(running.host.callsOf('statusBar.update'), [{ id: 'queue', tooltip: texts('en').statusTooltip }])
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('a change of the setting switches the tooltip of the running worker', async () => {
  // The setting changes on the host the worker runs on — here through the settings API of a panel on the same host,
  // as when the person picks another language in Settings.
  const host = mockHost()
  const running = await mountWorker(worker, { host })
  const panel = await mount(panelModule, { host })
  await settings.set('language', 'en')
  await panel.settled()
  assert.deepEqual(running.host.callsOf('statusBar.update'), [
    { id: 'queue', tooltip: texts('ru').statusTooltip },
    { id: 'queue', tooltip: texts('en').statusTooltip }
  ])
  assert.deepEqual(running.refusals, [])
  panel.unmount()
  await running.deactivate()
})

test('a host without a status bar: the worker logs it and goes on', async () => {
  const host = mockHost({
    results: {
      'statusBar.update': () => {
        throw hostError('not_permitted', 'no status bar here')
      }
    }
  })
  const running = await mountWorker(worker, { host })
  assert.ok(running.logs.some((line) => line.includes('statusBar.update failed')))
  await running.deactivate()
})

test('settings Orca does not answer: the tooltip of the default language, the worker goes on', async () => {
  const host = mockHost({
    results: {
      'settings.get': () => {
        throw hostError('unavailable', 'no settings')
      }
    }
  })
  const running = await mountWorker(worker, { host })
  assert.deepEqual(running.host.callsOf('statusBar.update'), [{ id: 'queue', tooltip: texts('ru').statusTooltip }])
  assert.ok(running.logs.some((line) => line.includes('the setting language was not read')))
  await running.deactivate()
})

// --- the requests of the panel --------------------------------------------------------------------------------------

/** A computer the check tests never touch: they go through the terminal only. */
const quiet: Sys = {
  platform: 'linux',
  run: async () => ({ code: 1, stdout: '', stderr: 'not here' }),
  readText: async () => null,
  writeText: async () => undefined,
  which: async () => null
}

function orcaOf(main: string, terminal: Record<string, unknown> = {}): MockHost {
  return mockHost({
    results: {
      'project.list': {
        projects: [
          { id: 'p2', name: 'zeta', kind: 'git', hostId: 'local', path: '/work/zeta' },
          { id: 'p1', name: 'my-shop', kind: 'git', hostId: 'local', path: main },
          { id: 'f1', name: 'notes', kind: 'folder', hostId: 'local', path: '/work/notes' },
          { id: 'r1', name: 'server', kind: 'git', hostId: 'ssh:box', path: '/srv/app' },
          { id: 'h1', name: 'hidden', kind: 'git', hostId: 'local', path: '/work/hidden', hidden: true }
        ],
        truncated: false
      },
      'workspace.list': {
        workspaces: [
          { id: 'w-feature', kind: 'worktree', name: 'feature', projectId: 'p1', path: '/work/wt/feature', branch: 'feature', hostId: 'local' },
          { id: 'w-main', kind: 'worktree', name: 'my-shop', projectId: 'p1', path: `${main}/`, branch: 'master', hostId: 'local' }
        ],
        truncated: false
      },
      'workspace.readContext': { workspaceId: 'w-feature', branch: 'feature', displayName: 'feature', terminals: [] },
      ...terminal
    }
  })
}

async function until<T>(get: () => T | undefined, ms = 3000): Promise<T> {
  const end = Date.now() + ms
  for (;;) {
    const value = get()
    if (value !== undefined) return value
    if (Date.now() > end) throw new Error('timed out')
    await new Promise((resolve) => setTimeout(resolve, 5))
  }
}

test('the projects: the git projects of Orca on this computer, by name; the focused workspace\'s project first', async () => {
  worker.deps.sys = quiet
  const running = await mountWorker(worker, { host: orcaOf('/work/my-shop') })
  assert.deepEqual(await running.request('queue.projects', {}), {
    projects: [
      { id: 'p1', name: 'my-shop', path: '/work/my-shop' },
      { id: 'p2', name: 'zeta', path: '/work/zeta' }
    ],
    current: 'p1'
  })
  await assert.rejects(running.request('queue.project', { projectId: 'f1' }), (e: unknown) => (e as { code?: string }).code === 'invalid_params')
  await running.deactivate()
})

test('the form of a project and «Подключить» go through the worker to the project\'s main checkout', async () => {
  open = await bench({ files: { Makefile: 'test:\n\ttrue\n' } })
  worker.deps.sys = open.sys
  const running = await mountWorker(worker, { host: orcaOf(open.main) })
  const state = await running.request('queue.project', { projectId: 'p1' })
  assert.equal(state.status, 'none')
  assert.deepEqual([state.values.baseBranch, state.values.testsFull, state.values.dataRule], ['main', 'make test', DATA_RULE_TEMPLATE])
  const answer = await running.request('queue.save', { projectId: 'p1', before: null, values: state.values })
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.equal(answer.pushed, true)
  assert.equal((await open.git(open.origin, 'log', '-1', '--format=%H', 'main')).trim(), answer.commit)
  assert.equal((await running.request('queue.project', { projectId: 'p1' })).status, 'plugin')
  await running.deactivate()
})

test('«Проверить запуском»: a terminal of the main checkout, the line typed at its prompt, the outcome posted and kept', async () => {
  CHECK_LIMITS.pollMs = 5
  worker.deps.sys = quiet
  const created: unknown[] = []
  const sent: string[] = []
  let screen: string[] = []
  const host = orcaOf('/work/my-shop', {
    'terminal.create': (params: unknown) => {
      created.push(params)
      screen = ['owner@pc:/work/my-shop$']
      return { terminalId: 't1' }
    },
    'terminal.sendText': (params: { text: string }) => {
      sent.push(params.text)
      screen.push(`owner@pc:/work/my-shop$ ${params.text}`, 'running the tests')
      return { accepted: true }
    },
    'terminal.read': () => ({ lines: [...screen], truncated: false })
  })
  const running = await mountWorker(worker, { host })
  const state = await running.request('queue.check', { projectId: 'p1', command: 'make -C <main> test' })
  assert.equal(state.state, 'running')
  assert.deepEqual(created, [{ workspaceId: 'w-main', title: texts('ru').checkTerminal }])
  assert.deepEqual(sent, [checkLine('make -C <main> test', '/work/my-shop', 'posix', String(state.marker))])
  assert.ok(sent[0].startsWith("make -C '/work/my-shop' test && "))

  screen.push(`${state.marker}-fail`)
  const end = await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running'))
  assert.equal((end.payload as CheckState).state, 'failed')
  assert.equal((end.payload as CheckState).command, 'make -C <main> test')
  assert.equal((host.data().storage['check:p1'] as CheckState).state, 'failed')
  assert.equal((await running.request('queue.checkState', { projectId: 'p1' }))?.state, 'failed')
  await running.deactivate()
})

test('«Проверить запуском» that passes', async () => {
  CHECK_LIMITS.pollMs = 5
  worker.deps.sys = quiet
  let screen: string[] = []
  const host = orcaOf('/work/my-shop', {
    'terminal.create': () => {
      screen = ['$']
      return { terminalId: 't1' }
    },
    'terminal.sendText': () => ({ accepted: true }),
    'terminal.read': () => ({ lines: [...screen], truncated: false })
  })
  const running = await mountWorker(worker, { host })
  const state = await running.request('queue.check', { projectId: 'p1', command: 'make test' })
  screen.push('ok', `${state.marker}-pass`)
  const end = await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running'))
  assert.equal((end.payload as CheckState).state, 'passed')
  await running.deactivate()
})

test('«Проверить запуском» without a terminal: the outcome is unknown, with the reason', async () => {
  worker.deps.sys = quiet
  let host = orcaOf('/work/my-shop', {
    'terminal.create': () => {
      throw hostError('not_permitted', 'no terminals here')
    }
  })
  let running = await mountWorker(worker, { host })
  let state = await running.request('queue.check', { projectId: 'p1', command: 'make test' })
  assert.deepEqual([state.state, state.detail], ['unknown', 'terminal: not_permitted'])
  await running.deactivate()

  // No workspace of the main checkout in Orca.
  host = orcaOf('/work/elsewhere')
  host.respond('workspace.list', { workspaces: [], truncated: false })
  running = await mountWorker(worker, { host })
  state = await running.request('queue.check', { projectId: 'p1', command: 'make test' })
  assert.deepEqual([state.state, state.detail], ['unknown', 'no workspace of the main checkout'])
  await running.deactivate()
})
