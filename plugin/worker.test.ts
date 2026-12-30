// `orca plugin test`: the worker keeps the status bar item in the language of the setting
// `language`, with the counts of the connected projects' queues, and answers the panel: the projects of Orca, the form of
// a project and its save (on a real git repository with a fake gh, plugin/fixtures/repo.ts), «Проверить запуском» in a
// terminal of the main checkout, the queue of a project (a stand-in GitHub, plugin/fixtures/github.ts) and its switch;
// it reads the queues again after Orca's agent events and once a minute; it takes the tasks of a project of the
// plugin itself (plugin/take.ts): the workspace through its hook, a restart — the gone agent going on in its session
// through the hook agent.launch.before (#117) —, «Остановить»; and «Ждёт тебя»: a
// notification of Orca for a task that went there (also for an agent that asks after its report: #107), the answer
// from the panel (`queue.answer`); «Убрать правило» (`queue.rulePlan`, `queue.ruleChange`) — the plugin's block of
// earlier versions out of the files, nothing ever written there (#122).
import { afterEach, assert, beforeEach, hostError, mockHost, mount, mountWorker, test, type MockHost } from 'orca/testing'
import { settings } from 'orca'
import * as worker from './worker.ts'
import { ORCA_SETUP_WRAPPER, PLUGIN_SETUP_WRAPPER, STARTUP_SCRIPT, type LaunchAnswer, type LaunchEvent } from './launch.ts'
import { COMMAND_MESSAGES, CONTINUE_MESSAGE, ERROR_MESSAGE } from './take.ts'
import * as panelModule from './panel.tsx'
import { sentenceStart, texts, whenCheckedText } from './i18n.ts'
import { CHECK_LIMITS, checkLine, startLine } from './check.ts'
import { CONFIG_PATH, DATA_RULE_TEMPLATE } from './config.ts'
import { RULE_MARK } from './rule.ts'
import { END } from './rulefile.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import { KIT_BEGIN, SHORT_BLOCK } from './fixtures/rules.ts'
import { configOf, fakeGit, fakeGitHub, issue, quiet, type FakeGitHub } from './fixtures/github.ts'
import { ORCA_METHODS, fakeOrca, mainOf, type FakeOrca } from './fixtures/orca.ts'
import type { CheckState, QueueAnswer, TaskView } from './protocol.ts'


const DEFAULT_REFRESH = { ...worker.REFRESH }
let open: Bench | undefined
beforeEach(() => {
  worker.deps.sys = quiet
})
afterEach(async () => {
  worker.deps.sys = null
  worker.deps.fetch = null
  Object.assign(worker.REFRESH, DEFAULT_REFRESH)
  await open?.done()
  open = undefined
})

// The MCP server of the worker listens on a free port of its own here, never on the one of orca-plugin.json.
worker.options.port = 0

const plain = (language: 'ru' | 'en') => ({ id: 'queue', text: 'Agent Queue', tone: 'neutral', tooltip: texts(language).statusTooltip })

test('at start, the status bar item gets the tooltip of the default language (Russian)', async () => {
  const running = await mountWorker(worker)
  assert.deepEqual(running.host.callsOf('statusBar.update'), [plain('ru')])
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('with the setting «English», the tooltip is English', async () => {
  const running = await mountWorker(worker, { host: mockHost({ settings: { language: 'en' } }) })
  assert.deepEqual(running.host.callsOf('statusBar.update'), [plain('en')])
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
  assert.deepEqual(running.host.callsOf('statusBar.update'), [plain('ru'), plain('en')])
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
  assert.deepEqual(running.host.callsOf('statusBar.update'), [plain('ru')])
  assert.ok(running.logs.some((line) => line.includes('the setting language was not read')))
  await running.deactivate()
})

// --- the requests of the panel --------------------------------------------------------------------------------------

function orcaOf(main: string, terminal: Record<string, unknown> = {}, storage: Record<string, unknown> = {}): MockHost {
  return mockHost({
    storage: storage as Record<string, never>,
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

test('the projects: the git projects of Orca on this computer — those with .agent-queue/config.json first, by name; the focused workspace\'s project is current', async () => {
  const gh = fakeGitHub({ files: { '/work/zeta/.agent-queue/config.json': configOf('kit') } })
  worker.deps.sys = gh.sys
  const running = await mountWorker(worker, { host: orcaOf('/work/my-shop') })
  assert.deepEqual(await running.request('queue.projects', {}), {
    projects: [
      { id: 'p2', name: 'zeta', path: '/work/zeta', connected: true },
      { id: 'p1', name: 'my-shop', path: '/work/my-shop', connected: false }
    ],
    current: 'p1'
  })
  await assert.rejects(running.request('queue.project', { projectId: 'f1' }), (e: unknown) => (e as { code?: string }).code === 'invalid_params')
  await running.deactivate()
})

test('the form of a project and «Подключить» go through the worker to the project\'s main checkout', async () => {
  open = await bench({ files: { Makefile: 'test:\n\ttrue\n' } })
  worker.deps.sys = open.sys
  worker.REFRESH.everyMs = 3_600_000
  const running = await mountWorker(worker, { host: orcaOf(open.main) })
  const state = await running.request('queue.project', { projectId: 'p1' })
  assert.equal(state.status, 'none')
  assert.deepEqual([state.values.baseBranch, state.values.testsFull, state.values.dataRule], ['main', 'make test', DATA_RULE_TEMPLATE])
  const answer = await running.request('queue.save', { projectId: 'p1', before: null, values: state.values })
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.equal(answer.pushed, true)
  assert.equal((await open.git(open.origin, 'log', '-1', '--format=%H', 'main')).trim(), answer.commit)
  // The confirmation of the save, once: «Подключено: коммит … · новые задачи — Claude».
  const after = await running.request('queue.project', { projectId: 'p1' })
  assert.equal(after.status, 'plugin')
  assert.deepEqual(after.saved, { commit: answer.commit, base: 'main', fresh: true, agent: 'Claude' })
  // «Claude › Opus 5.5 › high» saved: the confirmation names them.
  const chosen = await running.request('queue.save', { projectId: 'p1', before: after.values, values: { ...after.values, model: 'claude-opus-5-5', effort: 'high' } })
  assert.ok(chosen.ok && chosen.commit, JSON.stringify(chosen))
  const again = await running.request('queue.project', { projectId: 'p1' })
  assert.deepEqual(again.saved, { commit: chosen.commit, base: 'main', fresh: false, agent: 'Claude · Opus 5.5 · high' })
  assert.deepEqual([again.values.model, again.values.effort], ['claude-opus-5-5', 'high'])
  assert.equal((await running.request('queue.project', { projectId: 'p1' })).saved, undefined)
  await running.deactivate()
})

test('«Убрать правило» goes through the worker: the plan with the block, one commit pushed, the plan says done once; the config as it was', async () => {
  open = await bench({ base: 'master', files: { [CONFIG_PATH]: configOf('plugin'), 'CLAUDE.md': `# my-shop\n\n${SHORT_BLOCK}`, 'AGENTS.md': SHORT_BLOCK } })
  worker.deps.sys = open.sys
  worker.REFRESH.everyMs = 3_600_000
  const running = await mountWorker(worker, { host: orcaOf(open.main) })
  const plan = await running.request('queue.rulePlan', { projectId: 'p1' })
  assert.deepEqual([plan.base, plan.blocks, plan.kit, plan.broken, plan.record], ['master', [{ file: 'CLAUDE.md', kind: 'short' }, { file: 'AGENTS.md', kind: 'short' }], false, null, null])
  const removed = await running.request('queue.ruleChange', { projectId: 'p1', action: 'remove' })
  assert.ok(removed.ok && removed.action === 'remove' && removed.commit !== null, JSON.stringify(removed))
  assert.equal((await open.git(open.origin, 'log', '-1', '--format=%H', 'master')).trim(), removed.ok ? removed.commit : '')
  assert.equal((await open.git(open.origin, 'show', 'master:CLAUDE.md')), '# my-shop\n')
  assert.equal((await open.git(open.origin, 'show', `master:${CONFIG_PATH}`)), configOf('plugin'))
  const after = await running.request('queue.rulePlan', { projectId: 'p1' })
  assert.deepEqual([after.blocks, after.record?.stage], [[], 'done'])
  assert.equal((await running.request('queue.rulePlan', { projectId: 'p1' })).record, null)
  // «Записать правило» and «Обновить правило» of an earlier panel: nothing is written back.
  for (const action of ['write', 'update'] as const) {
    assert.deepEqual(await running.request('queue.ruleChange', { projectId: 'p1', action }), { ok: true, action, commit: null, base: 'master', files: [] })
  }
  // Any other action is refused before anything runs.
  await assert.rejects(running.request('queue.ruleChange', { projectId: 'p1', action: 'bogus' as 'remove' }), /unknown action/)
  assert.equal((await open.git(open.origin, 'rev-list', '--count', 'master')).trim(), '2')
  await running.deactivate()
})

test('the old full copy of the rule: «Убрать правило» takes it out through the worker the same way', async () => {
  const copy = `${KIT_BEGIN}\n${RULE_MARK}\n# Agent Task Queue\n\nThe full rule.\n${END}\n`
  open = await bench({ base: 'master', files: { [CONFIG_PATH]: configOf('plugin'), 'CLAUDE.md': copy, 'AGENTS.md': copy } })
  worker.deps.sys = open.sys
  worker.REFRESH.everyMs = 3_600_000
  const running = await mountWorker(worker, { host: orcaOf(open.main) })
  const plan = await running.request('queue.rulePlan', { projectId: 'p1' })
  assert.deepEqual(plan.blocks, [{ file: 'CLAUDE.md', kind: 'old' }, { file: 'AGENTS.md', kind: 'old' }])
  const removed = await running.request('queue.ruleChange', { projectId: 'p1', action: 'remove' })
  assert.ok(removed.ok && removed.commit !== null, JSON.stringify(removed))
  assert.equal((await open.git(open.origin, 'ls-tree', '--name-only', 'master', '--', 'CLAUDE.md', 'AGENTS.md')).trim(), '')
  await running.deactivate()
})

/** Orca's terminals as «Проверить запуском» meets them: one opened with a line runs it in the shell (the mark of its
 *  start unless `starts` is off); text is refused, as Orca refuses it outside the workspace open in its window. */
function checkTerminals(options: { starts?: boolean } = {}) {
  const orca = { reads: true, lists: true, listed: true, truncated: false }
  const created: { workspaceId: string; title: string; command?: string }[] = []
  const closed: string[] = []
  let screen: string[] = []
  return {
    created,
    closed,
    /** Whether Orca reads the terminal, gives the list of terminals, has it there, and says there are more (#155). */
    orca,
    screen: () => screen,
    handlers: {
      'terminal.create': (params: { workspaceId: string; title: string; command?: string }) => {
        created.push(params)
        const mark = /^echo "(aq-check-[a-z0-9]+)-"start; /.exec(params.command ?? '')?.[1]
        screen = [`owner@pc:/work/my-shop$ ${params.command ?? ''}`, ...(mark && options.starts !== false ? [`${mark}-start`, 'running the tests'] : [])]
        return { terminalId: 't1' }
      },
      'terminal.sendText': () => {
        throw hostError('action_failed', 'terminal is outside the active worktree')
      },
      'terminal.read': () => {
        if (!orca.reads) throw hostError('invalid_params', 'no terminal has that id')
        return { lines: [...screen], truncated: false }
      },
      'terminal.list': () => {
        if (!orca.lists) throw hostError('timeout', 'Orca gave up waiting')
        return { terminals: orca.listed ? [{ id: 't1', title: 'Agent Queue' }] : [], truncated: orca.truncated }
      },
      'terminal.close': (params: { terminalId: string }) => {
        closed.push(params.terminalId)
        return { closed: true }
      }
    }
  }
}

test('«Проверить запуском»: a terminal of the main checkout opened with its line — nothing typed —, the outcome posted and kept', async () => {
  CHECK_LIMITS.pollMs = 5
  worker.deps.sys = quiet
  const terminals = checkTerminals()
  const host = orcaOf('/work/my-shop', terminals.handlers)
  const running = await mountWorker(worker, { host })
  const state = await running.request('queue.check', { projectId: 'p1', command: 'make -C <main> test' })
  assert.equal(state.state, 'running')
  const marker = String(state.marker)
  const line = startLine(checkLine('make -C <main> test', '/work/my-shop', 'posix', marker), 'posix', marker)
  assert.deepEqual(terminals.created, [{ workspaceId: 'w-main', title: texts('ru').checkTerminal, command: line }])
  assert.equal(line, `echo "${marker}-"start; make -C '/work/my-shop' test && echo "${marker}-"pass || echo "${marker}-"fail`)
  assert.deepEqual(host.callsOf('terminal.sendText'), [])
  // Its start seen, the state kept says so.
  const began = await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).began === true))
  assert.equal((began.payload as CheckState).state, 'running')

  terminals.screen().push(`${state.marker}-fail`)
  const end = await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running'))
  assert.equal((end.payload as CheckState).state, 'failed')
  assert.equal((end.payload as CheckState).command, 'make -C <main> test')
  assert.equal((host.data().storage['check:p1'] as CheckState).state, 'failed')
  assert.equal((await running.request('queue.checkState', { projectId: 'p1' }))?.state, 'failed')
  // A terminal of failed tests stays open: its output is what the owner reads.
  assert.deepEqual(terminals.closed, [])
  await running.deactivate()
})

test('«Проверить запуском» whose line does not begin: its terminal is closed, the outcome unknown («not started»)', async () => {
  CHECK_LIMITS.pollMs = 5
  const startMs = CHECK_LIMITS.startMs
  CHECK_LIMITS.startMs = 30
  try {
    worker.deps.sys = quiet
    const terminals = checkTerminals({ starts: false })
    const host = orcaOf('/work/my-shop', terminals.handlers)
    const running = await mountWorker(worker, { host })
    await running.request('queue.check', { projectId: 'p1', command: 'make test' })
    const end = await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running'))
    assert.deepEqual([(end.payload as CheckState).state, (end.payload as CheckState).detail], ['unknown', 'not started'])
    assert.deepEqual(terminals.closed, ['t1'])
    await running.deactivate()
  } finally {
    CHECK_LIMITS.startMs = startMs
  }
})

test('«Проверить запуском» with the fake Orca of the other tests, another workspace open in its window: the check passes, nothing typed; a line that does not begin — its terminal closed', async () => {
  CHECK_LIMITS.pollMs = 5
  const startMs = CHECK_LIMITS.startMs
  worker.deps.sys = quiet
  const o = fakeOrca()
  o.workspaces.push(
    { id: 'w-main', kind: 'worktree', name: 'my-shop', projectId: 'p1', path: '/work/my-shop', branch: 'master', hostId: 'local' },
    { id: 'w-blog', kind: 'worktree', name: 'blog', projectId: 'p2', path: '/work/blog', branch: 'main', hostId: 'local' }
  )
  o.focused = 'w-blog'
  const via = (m: string) => [m, (params: Record<string, unknown>) => o.orca.host.call(m as never, params as never)]
  const host = orcaOf('/work/my-shop', Object.fromEntries(['terminal.create', 'terminal.read', 'terminal.list', 'terminal.close', 'terminal.sendText'].map(via)))
  const running = await mountWorker(worker, { host })
  try {
    const first = await running.request('queue.check', { projectId: 'p1', command: 'make test' })
    const ended = (marker: unknown) => until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).marker === marker && (p.payload as CheckState).state !== 'running'))
    assert.equal(((await ended(first.marker)).payload as CheckState).state, 'passed')
    const terminal = o.terminal(texts('ru').checkTerminal)!
    // Passed: its terminal is closed — though its workspace is not the one open in Orca's window —, «Прошла» kept.
    await until(() => terminal.closed || undefined)
    assert.deepEqual([terminal.workspaceId, terminal.sent.length, terminal.closed, o.focused], ['w-main', 1, true, 'w-blog'])
    assert.equal((host.data().storage['check:p1'] as CheckState).state, 'passed')
    assert.equal((await running.request('queue.checkState', { projectId: 'p1' }))?.state, 'passed')
    assert.deepEqual(o.callsOf('terminal.sendText'), [])
    // The next press: its line does not begin — the terminal is closed, the outcome unknown.
    CHECK_LIMITS.startMs = 30
    o.starts = () => false
    const second = await running.request('queue.check', { projectId: 'p1', command: 'make test' })
    const end = (await ended(second.marker)).payload as CheckState
    assert.deepEqual([end.state, end.detail], ['unknown', 'not started'])
    assert.deepEqual(o.terminals.map((t) => t.closed), [true, true])
  } finally {
    CHECK_LIMITS.startMs = startMs
    await running.deactivate()
  }
})

test('«Проверить запуском» that passes (#124): «Прошла» kept, then its terminal closed; a close Orca refuses — «Прошла» all the same, the reason in the log', async () => {
  CHECK_LIMITS.pollMs = 5
  worker.deps.sys = quiet
  const terminals = checkTerminals()
  const host = orcaOf('/work/my-shop', terminals.handlers)
  const running = await mountWorker(worker, { host })
  const state = await running.request('queue.check', { projectId: 'p1', command: 'make test' })
  terminals.screen().push('ok', `${state.marker}-pass`)
  const end = await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running'))
  assert.equal((end.payload as CheckState).state, 'passed')
  await until(() => terminals.closed.length > 0 || undefined)
  assert.deepEqual(terminals.closed, ['t1'])
  // The outcome was kept before the close: a restart after it shows «Прошла».
  assert.deepEqual(host.callsOf('terminal.close'), [{ terminalId: 't1' }])
  assert.equal((host.data().storage['check:p1'] as CheckState).state, 'passed')
  assert.equal((await running.request('queue.checkState', { projectId: 'p1' }))?.state, 'passed')
  await running.deactivate()

  const refusing = checkTerminals()
  refusing.handlers['terminal.close'] = () => {
    throw hostError('action_failed', 'terminal.close closes only terminals of the focused workspace or ones this plugin opened')
  }
  const host2 = orcaOf('/work/my-shop', refusing.handlers)
  const again = await mountWorker(worker, { host: host2 })
  const second = await again.request('queue.check', { projectId: 'p1', command: 'make test' })
  refusing.screen().push(`${second.marker}-pass`)
  await until(() => host2.callsOf('terminal.close').length > 0 || undefined)
  await until(() => (host2.data().storage['check:p1'] as CheckState).state === 'passed' || undefined)
  assert.equal((await again.request('queue.checkState', { projectId: 'p1' }))?.state, 'passed')
  assert.ok(again.logs.some((l) => /the terminal of the passed check of p1 was not closed: .*focused workspace/.test(l)), JSON.stringify(again.logs))
  await again.deactivate()
})

test('«Проверить запуском» whose outcome is unknown for another reason — the run too long: nothing closed (#124)', async () => {
  CHECK_LIMITS.pollMs = 5
  const runMs = CHECK_LIMITS.runMs
  CHECK_LIMITS.runMs = 40
  try {
    worker.deps.sys = quiet
    const terminals = checkTerminals()
    const host = orcaOf('/work/my-shop', terminals.handlers)
    const running = await mountWorker(worker, { host })
    await running.request('queue.check', { projectId: 'p1', command: 'make test' })
    const end = await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running'))
    assert.deepEqual([(end.payload as CheckState).state, (end.payload as CheckState).detail], ['unknown', 'too long'])
    assert.deepEqual(terminals.closed, [])
    await running.deactivate()
  } finally {
    CHECK_LIMITS.runMs = runMs
  }
})

/** `fn` with the limits of a check run changed for it. */
async function limited(over: Partial<typeof CHECK_LIMITS>, fn: () => Promise<void>): Promise<void> {
  const before = { ...CHECK_LIMITS }
  Object.assign(CHECK_LIMITS, over)
  try {
    await fn()
  } finally {
    Object.assign(CHECK_LIMITS, before)
  }
}

test('#155: «Проверить запуском» whose terminal is closed — read as empty (Orca 1.4.322) or with an error, and not in the list — ends without an outcome; nothing is closed', async () => {
  // Told within a minute: a look every pollMs for goneMs.
  assert.ok(CHECK_LIMITS.goneMs <= 30_000)
  worker.deps.sys = quiet
  for (const [read, detail] of [['empty', 'terminal: closed'], ['error', 'terminal: invalid_params']] as const) {
    await limited({ pollMs: 5, goneMs: 60 }, async () => {
      const gone = checkTerminals()
      const host = orcaOf('/work/my-shop', gone.handlers)
      const running = await mountWorker(worker, { host })
      const state = await running.request('queue.check', { projectId: 'p1', command: 'make test' })
      assert.equal(state.workspaceId, 'w-main')
      await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).began === true))
      gone.orca.listed = false
      if (read === 'empty') gone.screen().length = 0
      else gone.orca.reads = false
      const end = await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running'))
      assert.deepEqual([(end.payload as CheckState).state, (end.payload as CheckState).detail], ['unknown', detail])
      assert.deepEqual(gone.closed, [])
      await running.deactivate()
    })
  }
})

test('#157: «Проверить запуском» whose shell ended by itself, its last lines still read (Orca 1.4.324) and it is not in the list — ends without an outcome; the outcome in those lines is counted; without a whole list, and of a run an older version began, a terminal with text is followed on', async () => {
  worker.deps.sys = quiet
  await limited({ pollMs: 5, goneMs: 60 }, async () => {
    for (const mark of [null, 'pass', 'fail'] as const) {
      const terminals = checkTerminals()
      const host = orcaOf('/work/my-shop', terminals.handlers)
      const running = await mountWorker(worker, { host })
      const ended = () => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running')
      const state = await running.request('queue.check', { projectId: 'p1', command: 'make test' })
      await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).began === true))
      Object.assign(terminals.orca, { listed: false, truncated: true })
      await new Promise((resolve) => setTimeout(resolve, 150))
      assert.equal(ended(), undefined, 'text, the list in part')
      if (mark !== null) terminals.screen().push(`${state.marker}-${mark}`)
      const at = Date.now()
      terminals.orca.truncated = false
      const end = (await until(ended)).payload as CheckState
      assert.deepEqual([end.state, end.detail], mark === null ? ['unknown', 'terminal: closed'] : [mark === 'pass' ? 'passed' : 'failed', undefined])
      if (mark === null) assert.ok(Date.now() - at >= 50, 'told at once')
      await running.deactivate()
    }
    // A run an older version began names no workspace: no list tells of its terminal, its text does.
    const terminals = checkTerminals()
    terminals.handlers['terminal.create']({ workspaceId: 'w-main', title: 'Agent Queue', command: 'echo "aq-check-old1-"start; make test' })
    const old = { projectId: 'p1', command: 'make test', state: 'running', terminalId: 't1', marker: 'aq-check-old1', began: true, startedAt: Date.now() }
    const host = orcaOf('/work/my-shop', terminals.handlers, { 'check:p1': old })
    const running = await mountWorker(worker, { host })
    const ended = () => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running')
    await new Promise((resolve) => setTimeout(resolve, 200))
    assert.equal(ended(), undefined, 'text, no workspace named')
    terminals.screen().push('aq-check-old1-fail')
    assert.equal(((await until(ended)).payload as CheckState).state, 'failed')
    await running.deactivate()
  })
})

test('#155: «Проверить запуском» in a live terminal — nothing in it yet but listed, or no whole list — is followed on to its outcome; without an answer of Orca it ends at the limit of the run', async () => {
  worker.deps.sys = quiet
  await limited({ pollMs: 5, goneMs: 30 }, async () => {
    const terminals = checkTerminals()
    const host = orcaOf('/work/my-shop', terminals.handlers)
    const running = await mountWorker(worker, { host })
    const ended = () => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running')
    const state = await running.request('queue.check', { projectId: 'p1', command: 'make test' })
    await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).began === true))
    terminals.screen().length = 0
    await new Promise((resolve) => setTimeout(resolve, 150))
    assert.equal(ended(), undefined, 'empty, listed')
    Object.assign(terminals.orca, { listed: false, truncated: true })
    await new Promise((resolve) => setTimeout(resolve, 150))
    assert.equal(ended(), undefined, 'empty, the list in part')
    terminals.orca.lists = false
    await new Promise((resolve) => setTimeout(resolve, 150))
    assert.equal(ended(), undefined, 'empty, no list')
    terminals.screen().push(`${state.marker}-pass`)
    assert.equal(((await until(ended)).payload as CheckState).state, 'passed')
    await running.deactivate()
  })
  await limited({ pollMs: 5, goneMs: 30, runMs: 200 }, async () => {
    const terminals = checkTerminals()
    Object.assign(terminals.orca, { listed: false, truncated: true })
    const host = orcaOf('/work/my-shop', terminals.handlers)
    const running = await mountWorker(worker, { host })
    await running.request('queue.check', { projectId: 'p1', command: 'make test' })
    terminals.screen().length = 0
    const end = await until(() => running.posts.find((p) => p.event === 'queue.check.changed' && (p.payload as CheckState).state !== 'running'))
    assert.deepEqual([(end.payload as CheckState).state, (end.payload as CheckState).detail, terminals.closed], ['unknown', 'too long', []])
    await running.deactivate()
  })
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

// --- the queues ------------------------------------------------------------------------------------------------------

/** Orca with two connected projects — my-shop of the plugin, crm of the kit — and blog without a config. */
function queueBench(language: 'ru' | 'en' = 'ru') {
  const gh = fakeGitHub({
    files: {
      '/work/my-shop/.agent-queue/config.json': configOf('plugin'),
      '/work/crm/.agent-queue/config.json': configOf('kit', { project: 'crm', repo: 'acme/crm' })
    }
  })
  const claim = (at: string) => ({ body: '🤖 Взял в работу (orca:t1).', at })
  gh.byRepo['acme/my-shop'] = [
    issue(43, 'Фильтр по дате', ['agent', 'agent:in-progress', 'agent:blocked']),
    issue(41, 'Тёмная тема в кабинете', ['agent', 'agent:in-progress'], { comments: [claim('2026-12-10T11:46:00Z')] }),
    issue(42, 'Экспорт заказов в CSV', ['agent', 'agent:in-progress'], { comments: [claim('2026-12-10T11:59:00Z')] }),
    issue(44, 'Письмо о доставке', ['agent']),
    issue(45, 'Скидка по промокоду', ['agent'], { body: 'Зависит от #44' })
  ]
  gh.byRepo['acme/crm'] = [
    issue(7, 'Импорт контактов', ['agent', 'agent:blocked']),
    issue(8, 'Карточка сделки', ['agent', 'agent:in-progress'])
  ]
  worker.deps.sys = gh.sys
  const host = mockHost({
    settings: { language },
    results: {
      'project.list': {
        projects: [
          { id: 'p1', name: 'my-shop', kind: 'git', hostId: 'local', path: '/work/my-shop' },
          { id: 'p3', name: 'crm', kind: 'git', hostId: 'local', path: '/work/crm' },
          { id: 'p4', name: 'blog', kind: 'git', hostId: 'local', path: '/work/blog' }
        ],
        truncated: false
      },
      'workspace.list': { workspaces: [], truncated: false },
      'workspace.readContext': null
    }
  })
  return { gh, host }
}

const issueLists = (calls: string[][]) => calls.filter((c) => c[0] === 'issue' && c[1] === 'list').length
const lastStatus = (host: MockHost) => host.callsOf('statusBar.update').slice(-1)[0] as { text: string; tone: string; tooltip: string }

test('the queue of a connected project: read from GitHub by the worker, in the groups of screen A2', async () => {
  const { gh, host } = queueBench()
  worker.REFRESH.everyMs = 3_600_000
  const running = await mountWorker(worker, { host })
  const answer = await running.request('queue.list', { projectId: 'p1' })
  assert.ok(answer.ok, JSON.stringify(answer))
  const q = answer.queue
  assert.deepEqual([q.projectId, q.repo, q.kit, q.agent, q.enabled], ['p1', 'acme/my-shop', false, 'Claude', true])
  assert.deepEqual(q.waiting.map((t) => t.number), [43])
  assert.deepEqual(q.working.map((t) => [t.number, t.step, t.since]), [
    [41, 'taken', Date.parse('2026-12-10T11:46:00Z')],
    [42, 'taken', Date.parse('2026-12-10T11:59:00Z')]
  ])
  assert.deepEqual(q.queued.map((t) => [t.number, t.next, t.waits]), [
    [44, true, []],
    [45, false, ['#44']]
  ])
  assert.ok(gh.calls.some((c) => c.join(' ').includes('--repo acme/my-shop --state open --author owner')))
  // A project of the kit is read the same way; a project without a config is not connected.
  const kit = await running.request('queue.list', { projectId: 'p3' })
  assert.ok(kit.ok && kit.queue.kit && kit.queue.waiting.length === 1)
  assert.deepEqual(await running.request('queue.list', { projectId: 'p4' }), { ok: false, error: { code: 'not-connected' }, queue: null })
  await running.deactivate()
})

test('the status bar item: over all connected projects, how many tasks are in progress and how many wait for you', async () => {
  const { host } = queueBench()
  worker.REFRESH.everyMs = 3_600_000
  const running = await mountWorker(worker, { host })
  const item = await until(() => {
    const last = lastStatus(host)
    return last?.text !== 'Agent Queue' ? last : undefined
  })
  // my-shop: 2 in progress, 1 waits; crm: 1 and 1.
  assert.deepEqual([item.text, item.tone], ['3 в работе · 2 ждут тебя', 'warning'])
  assert.ok(item.tooltip.includes('Подключённых проектов: 2.'), item.tooltip)
  // Each project's queue went to the open panels.
  assert.deepEqual(running.posts.filter((p) => p.event === 'queue.list.changed').map((p) => (p.payload as { projectId: string }).projectId).sort(), ['p1', 'p3'])
  await running.deactivate()
})

test('the status bar item in English, and without waiting tasks in its usual colour', async () => {
  const { gh, host } = queueBench('en')
  gh.byRepo['acme/crm'] = []
  gh.byRepo['acme/my-shop'] = [issue(41, 'Тёмная тема', ['agent', 'agent:in-progress'])]
  worker.REFRESH.everyMs = 3_600_000
  const running = await mountWorker(worker, { host })
  const item = await until(() => (lastStatus(host)?.text !== 'Agent Queue' ? lastStatus(host) : undefined))
  assert.deepEqual([item.text, item.tone], ['1 working · 0 waiting for you', 'neutral'])
  assert.ok(item.tooltip.startsWith('Connected projects: 2.'), item.tooltip)
  await running.deactivate()
})

test('an agent event of Orca reads the queues again a few seconds later', async () => {
  const { gh, host } = queueBench()
  worker.REFRESH.everyMs = 3_600_000
  worker.REFRESH.afterEventMs = 10
  const running = await mountWorker(worker, { host })
  await until(() => (issueLists(gh.calls) >= 2 ? true : undefined))
  await until(() => (host.callsOf('statusBar.update').length >= 2 ? true : undefined))
  const before = issueLists(gh.calls)
  gh.byRepo['acme/my-shop'] = [issue(41, 'Тёмная тема в кабинете', ['agent', 'agent:in-progress', 'agent:blocked'])]
  await running.emit('agent.status.changed', { workspaceId: 'w1', paneKey: 'pane-1', state: 'blocked', receivedAt: Date.now() })
  await until(() => (issueLists(gh.calls) >= before + 2 ? true : undefined))
  const item = await until(() => (lastStatus(host).text === '1 в работе · 2 ждут тебя' ? lastStatus(host) : undefined))
  assert.equal(item.tone, 'warning')
  const posted = running.posts.filter((p) => p.event === 'queue.list.changed').slice(-2).map((p) => p.payload as { projectId: string; answer: QueueAnswer })
  const mine = posted.find((p) => p.projectId === 'p1')
  assert.ok(mine?.answer.ok && mine.answer.queue.waiting.map((t) => t.number).join() === '41')
  await running.deactivate()
})

test('without events, the queues are read again once a minute', async () => {
  const { gh, host } = queueBench()
  worker.REFRESH.everyMs = 40
  const running = await mountWorker(worker, { host })
  // The first round at start, then a round each period: two projects a round.
  await until(() => (issueLists(gh.calls) >= 6 ? true : undefined))
  await running.deactivate()
  const after = issueLists(gh.calls)
  await new Promise((resolve) => setTimeout(resolve, 150))
  assert.ok(issueLists(gh.calls) <= after + 2, 'a stopped worker reads no more')
  assert.equal(DEFAULT_REFRESH.everyMs, 60_000)
})

test('the switch «Очередь включена»: kept per project in the plugin\'s storage on this computer; the queue answers it', async () => {
  const { host } = queueBench()
  worker.REFRESH.everyMs = 3_600_000
  const running = await mountWorker(worker, { host })
  assert.deepEqual(await running.request('queue.setEnabled', { projectId: 'p1', enabled: false }), { enabled: false })
  assert.equal(host.data().storage['enabled:p1'], false)
  assert.equal(host.data().storage['enabled:p3'], undefined)
  const off = await running.request('queue.list', { projectId: 'p1' })
  assert.equal(off.queue?.enabled, false)
  assert.equal((await running.request('queue.list', { projectId: 'p3' })).queue?.enabled, true)
  assert.deepEqual(await running.request('queue.setEnabled', { projectId: 'p1', enabled: true }), { enabled: true })
  assert.equal((await running.request('queue.list', { projectId: 'p1' })).queue?.enabled, true)
  await running.deactivate()
})

test('gh not logged in: the queue says so, the last list stays; the status bar names the project not read', async () => {
  const { gh, host } = queueBench()
  worker.REFRESH.everyMs = 3_600_000
  const running = await mountWorker(worker, { host })
  const first = await running.request('queue.list', { projectId: 'p1' })
  assert.ok(first.ok)
  gh.loggedIn = false
  const answer = await running.request('queue.list', { projectId: 'p1' })
  assert.ok(!answer.ok && answer.error.code === 'gh-auth', JSON.stringify(answer))
  assert.deepEqual(answer.queue?.working.map((t) => t.number), [41, 42])
  const item = lastStatus(host)
  assert.ok(item.tooltip.includes('Очередь не прочитана: my-shop.'), item.tooltip)
  await running.deactivate()
})

// --- the taking of tasks (plugin/take.ts) ----------------------------------------------------------------------------

/** The queue bench with Orca's workspaces and agents (plugin/fixtures/orca.ts) behind the worker's host, and the git of
 *  the main checkout: my-shop is a project of the plugin on origin/master, crm a project of the kit. (The test kit runs
 *  a hook only while the worker waits for nothing, so the branch the hook gives a workspace being created is checked in
 *  plugin/take.test.ts, on the function the hook calls.) */
function takeBench(storage: Record<string, unknown> = {}, o: FakeOrca = fakeOrca(), config = configOf('plugin')) {
  const { gh } = queueBench()
  o.mains = [mainOf('p1', '/work/my-shop', 'my-shop')]
  gh.git = fakeGit({ '/work/my-shop': config, '/work/crm': configOf('kit', { project: 'crm', repo: 'acme/crm' }) })
  worker.deps.fetch = async () => ({ status: 404, text: async () => '' })
  let running: Awaited<ReturnType<typeof mountWorker>> | null = null
  const host = mockHost({
    storage: storage as Record<string, never>,
    results: {
      'project.list': {
        projects: [
          { id: 'p1', name: 'my-shop', kind: 'git', hostId: 'local', path: '/work/my-shop' },
          { id: 'p3', name: 'crm', kind: 'git', hostId: 'local', path: '/work/crm' }
        ],
        truncated: false
      },
      'workspace.readContext': null,
      ...Object.fromEntries(ORCA_METHODS.map((m) => [m, (params: Record<string, unknown>) => o.orca.host.call(m as never, params as never)]))
    }
  })
  gh.byRepo['acme/crm'].push(issue(9, 'Отчёт по сделкам', ['agent']))
  // #41 and #42 are led by an agent of the kit now (claims of a minute ago): the plugin never takes them over.
  const fresh = new Date(Date.now() - 60_000).toISOString()
  for (const i of gh.byRepo['acme/my-shop'].filter((x) => x.number === 41 || x.number === 42)) i.comments = i.comments.map((c) => ({ ...c, createdAt: fresh }))
  const mount = async () => {
    running = await mountWorker(worker, { host })
    return running
  }
  return { gh, host, o, mount }
}

const labelsOf = (gh: FakeGitHub, repo: string, n: number) => gh.byRepo[repo].find((i) => i.number === n)!.labels.map((l) => l.name).sort()

test('the worker takes the next task of a project of the plugin: its workspace on agent/issue-N, the agent of the project; never a task of the kit', async () => {
  const { gh, o, mount } = takeBench()
  worker.REFRESH.everyMs = 3_600_000
  const running = await mount()
  await until(() => (o.agents.length === 1 ? true : undefined))
  assert.deepEqual(labelsOf(gh, 'acme/my-shop', 44), ['agent', 'agent:in-progress'])
  assert.deepEqual(o.workspaces.map((w) => [w.name, w.projectId]), [['#44 Письмо о доставке', 'p1']])
  assert.deepEqual(o.callsOf('workspace.create').map((p) => [p.name, p.baseBranch, p.agent]), [['agent-issue-44', 'origin/master', 'claude']])
  // The hook workspace.create.before leaves every other workspace as Orca names it.
  const other = { kind: 'worktree' as const, projectId: 'p1', name: 'feature-x' }
  assert.deepEqual(await running.hooks.fire('workspace.create.before', other), { kind: 'continue', event: other })
  // The task #45 waits for #44, the kit's crm is the kit's.
  assert.deepEqual(labelsOf(gh, 'acme/my-shop', 45), ['agent'])
  assert.deepEqual(labelsOf(gh, 'acme/crm', 9), ['agent'])
  assert.ok(!gh.calls.some((c) => c.includes('acme/crm') && c[0] === 'issue' && c[1] === 'edit'))
  // The panel's screen of the task: its steps, posted as it moved on.
  const view = await running.request('queue.task', { projectId: 'p1', number: 44 })
  assert.deepEqual([view?.mine, view?.status, view?.agent, view?.branch], [true, 'working', 'Claude', 'agent/issue-44'])
  assert.deepEqual(view?.steps.map((s) => s.state), ['done', 'done', 'active', 'pending', 'pending', 'pending'])
  assert.ok(running.posts.some((p) => p.event === 'queue.task.changed' && (p.payload as TaskView).number === 44))
  // A task another computer leads: its steps from the thread.
  const led = await running.request('queue.task', { projectId: 'p1', number: 41 })
  assert.deepEqual([led?.mine, led?.owner], [false, 'orca:t1'])
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('the hook agent.launch.before: the agent of a task the worker took gets the model and effort of the project, once; the owner\'s launches run as Orca made them; the queue says «Claude · Opus 5.5 · high»', async () => {
  const config = configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: null, model: 'claude-opus-5-5', effort: 'high' } })
  const { o, mount } = takeBench({}, fakeOrca(), config)
  worker.REFRESH.everyMs = 3_600_000
  const running = await mount()
  await until(() => (o.agents.length === 1 ? true : undefined))
  const event = (over: Partial<{ agent: string; workspaceId: string; command: string }> = {}) => ({
    agent: 'claude',
    workspaceId: 'p1::/work/wt/agent-issue-44',
    workspaceKind: 'worktree' as const,
    command: "claude --dangerously-skip-permissions -- 'the prompt'",
    env: {},
    ...over
  })
  // The owner's Codex there, the owner's Claude in another workspace: as Orca made them.
  for (const other of [event({ agent: 'codex', command: 'codex' }), event({ workspaceId: 'p1::/work/wt/feature-x' })]) {
    assert.deepEqual(await running.hooks.fire('agent.launch.before', other), { kind: 'continue', event: other })
  }
  assert.deepEqual(await running.hooks.fire('agent.launch.before', event()), {
    kind: 'continue',
    event: event({ command: "claude --model claude-opus-5-5 --effort high --dangerously-skip-permissions -- 'the prompt'" })
  })
  // Once: the owner's Claude started in the task's workspace afterwards runs as Orca made it.
  assert.deepEqual(await running.hooks.fire('agent.launch.before', event()), { kind: 'continue', event: event() })
  await until(() => (running.posts.some((p) => p.event === 'queue.task.changed') ? true : undefined))
  const listed = await running.request('queue.list', { projectId: 'p1' })
  assert.ok(listed.ok, JSON.stringify(listed))
  const task = listed.queue.working.find((t) => t.number === 44)
  assert.deepEqual(task?.launch, { agent: 'Claude', model: 'Opus 5.5', effort: 'high' })
  // The tasks of the kit's agents: no launch of this computer.
  assert.deepEqual(listed.queue.working.filter((t) => t.number !== 44).map((t) => t.launch), [undefined, undefined])
  const view = await running.request('queue.task', { projectId: 'p1', number: 44 })
  assert.deepEqual(view?.launch, { agent: 'Claude', model: 'Opus 5.5', effort: 'high' })
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('the hook agent.launch.before and Orca\'s wrapper of a workspace\'s setup: the plugin\'s wrapper, the flags in the env Orca adds to the launch', async () => {
  const config = configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: null, model: 'claude-opus-5-5', effort: 'high' } })
  const { o, mount } = takeBench({}, fakeOrca(), config)
  worker.REFRESH.everyMs = 3_600_000
  const running = await mount()
  await until(() => (o.agents.length === 1 ? true : undefined))
  const event = { agent: 'claude', workspaceId: 'p1::/work/wt/agent-issue-44', workspaceKind: 'worktree' as const, command: ORCA_SETUP_WRAPPER, env: { OTHER_X: '1' } }
  assert.deepEqual(await running.hooks.fire('agent.launch.before', event), {
    kind: 'continue',
    event: {
      ...event,
      command: PLUGIN_SETUP_WRAPPER,
      env: { OTHER_X: '1', AGENT_QUEUE_STARTUP: STARTUP_SCRIPT, AGENT_QUEUE_FLAGS: '--model claude-opus-5-5 --effort high', AGENT_QUEUE_AGENT: 'claude' }
    }
  })
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

/** The stand-in Orca runs its launches through the worker's own hook agent.launch.before, as Orca does: it answers
 *  `agent.launch` first and runs the hook after (the harness fires a hook once no host call is pending). */
function throughHook(o: FakeOrca, running: Awaited<ReturnType<typeof mountWorker>>, command = (c: string) => c): void {
  o.answersFirst = true
  o.launchHook = async (event: LaunchEvent): Promise<LaunchAnswer> => {
    const decided = await running.hooks.fire('agent.launch.before', { ...event, command: command(event.command), workspaceKind: 'worktree', env: {} })
    return decided.kind === 'deny' ? { deny: decided.reason } : { command: decided.event.command, env: decided.event.env }
  }
}

test('after a restart of the worker the task goes on: no second workspace, a gone agent without its report goes on in its session with the message (#117)', async () => {
  const first = takeBench()
  worker.REFRESH.everyMs = 3_600_000
  const one = await first.mount()
  await until(() => (first.o.agents.length === 1 ? true : undefined))
  const agent = first.o.agents[0]
  await one.emit('agent.status.changed', {
    workspaceId: 'ws-1',
    paneKey: 'pane-1',
    terminalId: agent.terminalId,
    state: 'working',
    receivedAt: Date.now(),
    sessionId: agent.sessionId!
  })
  await one.deactivate()
  // Orca restarts: the plugin's storage and the workspace stay, the agent is gone.
  first.o.stopAgent(agent.terminalId)
  const now = { t: Date.now() }
  worker.deps.now = () => now.t
  const second = takeBench(first.host.data().storage, first.o)
  second.gh.byRepo['acme/my-shop'] = first.gh.byRepo['acme/my-shop']
  worker.REFRESH.everyMs = 40
  // Two rounds of the new worker: the agent missed, then missing for a while.
  const listed = first.o.callsOf('agents.list').length
  const two = await second.mount()
  throughHook(first.o, two)
  await until(() => (first.o.callsOf('agents.list').length >= listed + 2 ? true : undefined))
  now.t += 31_000
  // No report of its self-check: the plugin's own launch with the message, and the worker's hook continues the session.
  await until(() => (first.o.callsOf('agent.launch').length === 1 ? true : undefined))
  assert.deepEqual(first.o.callsOf('agent.launch'), [{ workspaceId: 'ws-1', agent: 'claude', prompt: CONTINUE_MESSAGE }])
  assert.deepEqual(first.o.callsOf('agent.resume'), [])
  const goesOn = await until(() => first.o.agents.find((a) => a.terminalId !== agent.terminalId))
  assert.deepEqual([goesOn.command, goesOn.sessionId], [`claude --resume ${agent.sessionId} --orca-flags -- 'the prompt'`, agent.sessionId])
  assert.deepEqual(first.o.chats.get(agent.sessionId!)?.slice(1), [CONTINUE_MESSAGE])
  assert.deepEqual([first.o.agents.length, first.o.callsOf('workspace.create').length, first.o.callsOf('terminal.sendText')], [1, 1, []])
  await two.deactivate()
  worker.deps.now = () => Date.now()
})

test('#117: a launch whose command cannot take the session — the worker\'s hook refuses it, Orca takes the refusal; missing again, the agent is launched anew with its assignment and the message', async () => {
  const bench = takeBench()
  const now = { t: Date.now() }
  worker.deps.now = () => now.t
  worker.REFRESH.everyMs = 40
  const running = await bench.mount()
  const agent = await until(() => bench.o.agents[0])
  await until(() => (bench.o.callsOf('agents.list').length >= 2 ? true : undefined))
  // Orca's command of the launch does not start Claude by its name.
  throughHook(bench.o, running, (command) => command.replace(/^claude /, 'ai-cli '))
  const gone = async (ms: number) => {
    const listed = bench.o.callsOf('agents.list').length
    await until(() => (bench.o.callsOf('agents.list').length >= listed + 2 ? true : undefined))
    now.t += ms
  }
  bench.o.stopAgent(agent.terminalId)
  await gone(31_000)
  const refused = await until(() => bench.o.agents.find((a) => a.terminalId !== agent.terminalId && a.exited))
  assert.deepEqual(bench.o.callsOf('agent.launch').map((p) => p.prompt), [CONTINUE_MESSAGE])
  assert.match(bench.o.screens.get(refused.terminalId)?.join('\n') ?? '', /Agent Queue: the command of this launch does not start claude/)
  assert.ok(!running.logs.some((l) => l.includes('result ignored')), running.logs.join('\n'))
  // The plugin's own launch gets two minutes to show its agent (task #167).
  await gone(121_000)
  const anew = await until(() => bench.o.agents.find((a) => !a.exited))
  const prompts = bench.o.callsOf('agent.launch').map((p) => String(p.prompt))
  assert.equal(prompts.length, 2)
  assert.ok(prompts[1].startsWith(`${CONTINUE_MESSAGE} Ты агент задачи #44 очереди этого проекта`), prompts[1])
  assert.deepEqual([bench.o.agents.length, anew.command, bench.o.callsOf('terminal.close')], [1, "ai-cli --orca-flags -- 'the prompt'", [{ terminalId: refused.terminalId }]])
  assert.deepEqual([bench.o.callsOf('agent.resume'), bench.o.callsOf('terminal.sendText'), running.refusals], [[], [], []])
  await running.deactivate()
  worker.deps.now = () => Date.now()
})

/** Orca's event of the task's agent with its `mainAgent` (task #142): its own state and how its turn ended, apart from
 *  Orca's state of it (which stays «working» while its background command goes on). Orca lists an agent that reported. */
const mainEvent = (agent: { terminalId: string; sessionId: string | null; late?: number }, state: 'working' | 'done', main: { state: 'working' | 'done'; outcome?: 'success' | 'failure'; stateStartedAt: number }) => {
  agent.late = 0
  return { workspaceId: 'ws-1', paneKey: 'pane-1', terminalId: agent.terminalId, state, receivedAt: main.stateStartedAt, sessionId: agent.sessionId!, mainAgent: main }
}

test('#142: the agent stopped with an error — while GitHub does not answer (no internet) the worker makes no round and spends no try; the first read that works brings exactly one try: the same chat goes on with the message', async () => {
  const bench = takeBench()
  const now = { t: Date.now() }
  worker.deps.now = () => now.t
  worker.REFRESH.everyMs = 40
  worker.REFRESH.afterEventMs = 10
  const running = await bench.mount()
  const agent = await until(() => bench.o.agents[0])
  await until(() => (bench.o.callsOf('agents.list').length >= 2 ? true : undefined))
  throughHook(bench.o, running)
  bench.o.screens.set(agent.terminalId, ['⏺ Читаю файлы задачи.', '  ⎿  API Error: Connection error.'])
  agent.state = 'done'
  await running.emit('agent.status.changed', mainEvent(agent, 'done', { state: 'done', outcome: 'failure', stateStartedAt: now.t }))
  // GitHub stops answering; a read under way before is over (its round ran) once two reads failed.
  const lists = () => bench.gh.calls.filter((c) => c[0] === 'issue' && c[1] === 'list').length
  const before = lists()
  bench.gh.failNext('issue list', 10, 'error connecting to api.github.com')
  await until(() => (lists() >= before + 2 ? true : undefined))
  // The try is long due: no round, no try.
  now.t += 20 * 60_000
  const mark = lists()
  await until(() => (lists() >= mark + 4 ? true : undefined))
  assert.deepEqual(bench.o.callsOf('agent.launch'), [])
  const launched = await until(() => bench.o.callsOf('agent.launch')[0])
  assert.ok(lists() >= before + 11, `the try came after the reads that failed: ${lists() - before}`)
  assert.deepEqual(launched, { workspaceId: 'ws-1', agent: 'claude', prompt: ERROR_MESSAGE })
  const goesOn = await until(() => bench.o.agents.find((a) => a.terminalId !== agent.terminalId && a.listed !== false))
  assert.equal(goesOn.sessionId, agent.sessionId)
  assert.deepEqual(bench.o.chats.get(agent.sessionId!)?.slice(1), [ERROR_MESSAGE])
  assert.deepEqual([bench.o.agents.length, bench.o.callsOf('agent.launch').length], [1, 1])
  await running.deactivate()
  worker.deps.now = () => Date.now()
})

test('#142: «В работе» says when the agent stopped with an error; its background command an hour after its turn — once the plugin goes on by itself, no notification (#159), then «Ждёт тебя» with one notification of Orca, whatever the rounds and events after', async () => {
  const bench = takeBench()
  const now = { t: Date.now() }
  worker.deps.now = () => now.t
  worker.REFRESH.everyMs = 40
  worker.REFRESH.afterEventMs = 10
  const running = await bench.mount()
  const agent = await until(() => bench.o.agents[0])
  await until(() => (bench.o.callsOf('agents.list').length >= 2 ? true : undefined))
  bench.o.screens.set(agent.terminalId, ['⏺ Читаю файлы задачи.', '  ⎿  API Error: Connection error.'])
  agent.state = 'done'
  const stopped = now.t
  await running.emit('agent.status.changed', mainEvent(agent, 'done', { state: 'done', outcome: 'failure', stateStartedAt: stopped }))
  const listed = await running.request('queue.list', { projectId: 'p1' })
  assert.ok(listed.ok, JSON.stringify(listed))
  assert.deepEqual(listed.queue.working.filter((t) => t.number === 44).map((t) => t.failedAt), [stopped])
  // It works again (answered in its chat), then ends its turn while its background command goes on.
  agent.state = 'working'
  await running.emit('agent.status.changed', mainEvent(agent, 'working', { state: 'working', stateStartedAt: now.t }))
  await running.emit('agent.status.changed', mainEvent(agent, 'working', { state: 'done', outcome: 'success', stateStartedAt: now.t }))
  // Task #159: the first time the plugin goes on with it itself; the queue and the task say why and when.
  const went = (now.t += 60 * 60_000)
  const next = await until(() => bench.o.agents.find((a) => a.terminalId !== agent.terminalId))
  await until(() => (bench.gh.thread(44).at(-1)?.body.startsWith('🤖 Фоновая команда агента задачи шла больше часа') ? true : undefined))
  assert.deepEqual([bench.o.callsOf('agent.launch').map((p) => p.prompt), labelsOf(bench.gh, 'acme/my-shop', 44)], [[COMMAND_MESSAGES.hung], ['agent', 'agent:in-progress']])
  const again = await running.request('queue.list', { projectId: 'p1' })
  assert.ok(again.ok, JSON.stringify(again))
  assert.deepEqual(again.queue.working.filter((t) => t.number === 44).map((t) => [t.step, t.wentOn, t.failedAt]), [['code', { why: 'hung', at: went }, undefined]])
  assert.deepEqual((await running.request('queue.task', { projectId: 'p1', number: 44 }))?.steps.find((s) => s.step === 'code')?.wentOn, { why: 'hung', at: went })
  assert.deepEqual(bench.o.callsOf('notifications.show'), [])
  now.t += 1000
  await running.emit('agent.status.changed', mainEvent(next, 'working', { state: 'working', stateStartedAt: now.t }))
  const end = (now.t += 1000)
  await running.emit('agent.status.changed', mainEvent(next, 'working', { state: 'done', outcome: 'success', stateStartedAt: end }))
  now.t = end + 30 * 60_000
  const reads = bench.o.callsOf('agents.list').length
  await until(() => (bench.o.callsOf('agents.list').length >= reads + 3 ? true : undefined))
  assert.deepEqual(labelsOf(bench.gh, 'acme/my-shop', 44), ['agent', 'agent:in-progress'])
  now.t = end + 60 * 60_000
  await until(() => (labelsOf(bench.gh, 'acme/my-shop', 44).includes('agent:blocked') ? true : undefined))
  await until(() => (bench.o.callsOf('notifications.show').length === 1 ? true : undefined))
  // Rounds (each after a read of the queue) and events of Orca's «working» with the same ended turn.
  const lists = () => bench.gh.calls.filter((c) => c[0] === 'issue' && c[1] === 'list').length
  for (let i = 0; i < 3; i++) {
    await running.emit('agent.status.changed', mainEvent(next, 'working', { state: 'done', outcome: 'success', stateStartedAt: end }))
    const more = lists()
    await until(() => (lists() >= more + 4 ? true : undefined))
  }
  assert.deepEqual([labelsOf(bench.gh, 'acme/my-shop', 44), bench.o.callsOf('notifications.show').length], [['agent', 'agent:blocked'], 1])
  const answer = await running.request('queue.list', { projectId: 'p1' })
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual(answer.queue.waiting.filter((t) => t.number === 44).map((t) => t.stall), ['command'])
  const view = await running.request('queue.task', { projectId: 'p1', number: 44 })
  assert.deepEqual([view?.waiting?.why, view?.waiting?.wentOnAt], ['command', went])
  assert.deepEqual([bench.o.callsOf('agent.launch').length, bench.o.callsOf('terminal.close')[0], running.refusals], [1, { terminalId: agent.terminalId }, []])
  await running.deactivate()
  worker.deps.now = () => Date.now()
})

/** The panel on the worker `running`: the warning of #159 and the share of the row of #44, then — its row pressed — the
 *  warning of its step. */
async function shownOf(running: Awaited<ReturnType<typeof mountWorker>>): Promise<{ warning: string[]; share: unknown[]; step: string[] }> {
  const requests = Object.fromEntries(
    ['queue.projects', 'queue.project', 'queue.checkState', 'queue.list', 'queue.task', 'queue.rulePlan', 'queue.movePlan'].map((name) => [name, (input: unknown) => running.request(name as never, input as never)])
  )
  const { projects } = await running.request('queue.projects', {})
  const panel = await mount(panelModule, { host: mockHost({ requests: { ...requests, 'queue.projects': { projects, current: 'p1' } } as never }) })
  try {
    const warning = panel.findAll({ type: 'Text', text: /^⚠ фонов/ }).map((e) => e.text)
    const share = panel.findAll({ type: 'Progress' }).map((e) => e.props.value)
    await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
    return { warning, share, step: panel.findAll({ type: 'Text', text: /^⚠ Фонов/ }).map((e) => e.text) }
  } finally {
    panel.unmount()
  }
}

test('#159: from the comments of the issue to the panel — after each of the two times the plugin went on by itself the row of the task shows the work on the code (33 %) and a warning with the cause and the time of its step; before them the issue had the comments of the claim and the launch only', async () => {
  const bench = takeBench()
  bench.gh.byRepo['acme/my-shop'] = bench.gh.byRepo['acme/my-shop'].filter((i) => i.number === 44)
  const now = { t: Date.now() }
  worker.deps.now = () => now.t
  worker.REFRESH.everyMs = 40
  worker.REFRESH.afterEventMs = 10
  const running = await bench.mount()
  const first = await until(() => bench.o.agents[0])
  await until(() => (bench.o.callsOf('agents.list').length >= 2 ? true : undefined))
  throughHook(bench.o, running)
  const shown = () => shownOf(running)
  const opened = (body: string) => /^🤖 \S+ \S+ \S+/u.exec(body)?.[0]
  assert.deepEqual(bench.gh.thread(44).map((c) => opened(c.body)), ['🤖 Взял в работу', '🤖 Запустил агента задачи'])
  // It hung: an hour after the turn.
  await running.emit('agent.status.changed', mainEvent(first, 'working', { state: 'done', outcome: 'success', stateStartedAt: now.t }))
  const hung = (now.t += 60 * 60_000)
  const second = await until(() => bench.o.agents.find((a) => a.terminalId !== first.terminalId))
  await until(() => (bench.o.callsOf('agent.launch').length === 1 && bench.gh.thread(44).length === 3 ? true : undefined))
  assert.deepEqual(await shown(), {
    warning: [`⚠ фоновая команда шла больше часа — плагин сам продолжил агента ${whenCheckedText('ru', hung, Date.now())}`],
    share: [33],
    step: [`⚠ Фоновая команда шла больше часа после конца хода. ${sentenceStart(whenCheckedText('ru', hung, Date.now()))} плагин сам продолжил агента. Зависнет снова — позовёт тебя.`]
  })
  // It hangs again: «Ждёт тебя»; then Orca restarts and the agent is gone with its command.
  now.t += 1000
  await running.emit('agent.status.changed', mainEvent(second, 'working', { state: 'done', outcome: 'success', stateStartedAt: now.t }))
  now.t += 60 * 60_000
  await until(() => (labelsOf(bench.gh, 'acme/my-shop', 44).includes('agent:blocked') ? true : undefined))
  bench.o.stopAgent(second.terminalId)
  const looks = bench.o.callsOf('agents.list').length
  await until(() => (bench.o.callsOf('agents.list').length >= looks + 3 ? true : undefined))
  // GitHub does not answer (a read under way before is over once two reads failed): no round, the task waits on.
  const lists = () => bench.gh.calls.filter((c) => c[0] === 'issue' && c[1] === 'list').length
  const before = lists()
  bench.gh.failNext('issue list', 10, 'error connecting to api.github.com')
  await until(() => (lists() >= before + 2 ? true : undefined))
  const lost = (now.t += 31_000)
  const mark = lists()
  await until(() => (lists() >= mark + 4 ? true : undefined))
  assert.deepEqual([bench.o.callsOf('agent.launch').length, labelsOf(bench.gh, 'acme/my-shop', 44).includes('agent:blocked')], [1, true])
  await until(() => (bench.o.callsOf('agent.launch').length === 2 && labelsOf(bench.gh, 'acme/my-shop', 44).includes('agent:in-progress') ? true : undefined))
  await until(() => (bench.o.agents.length === 1 ? true : undefined))
  assert.deepEqual(await shown(), {
    warning: [`⚠ фоновой команды больше нет — плагин сам продолжил агента ${whenCheckedText('ru', lost, Date.now())}`],
    share: [33],
    step: [`⚠ Фоновой команды больше нет: Orca или компьютер перезапускали. ${sentenceStart(whenCheckedText('ru', lost, Date.now()))} плагин сам продолжил агента.`]
  })
  assert.deepEqual([bench.o.callsOf('agent.launch').map((p) => p.prompt), running.refusals], [[COMMAND_MESSAGES.hung, COMMAND_MESSAGES.lost], []])
  await running.deactivate()
  worker.deps.now = () => Date.now()
})

test('#159: from the comments of the issue to the panel, a command that is gone alone — before it the issue had the comments of the claim, the launch and «Ждёт тебя» only (Orca did not name the terminal, so the plugin had not gone on yet)', async () => {
  const bench = takeBench()
  bench.gh.byRepo['acme/my-shop'] = bench.gh.byRepo['acme/my-shop'].filter((i) => i.number === 44)
  const now = { t: Date.now() }
  worker.deps.now = () => now.t
  worker.REFRESH.everyMs = 40
  worker.REFRESH.afterEventMs = 10
  const running = await bench.mount()
  const agent = await until(() => bench.o.agents[0])
  await until(() => (bench.o.callsOf('agents.list').length >= 2 ? true : undefined))
  throughHook(bench.o, running)
  agent.unnamed = true
  await running.emit('agent.status.changed', mainEvent(agent, 'working', { state: 'done', outcome: 'success', stateStartedAt: now.t }))
  now.t += 60 * 60_000
  await until(() => (labelsOf(bench.gh, 'acme/my-shop', 44).includes('agent:blocked') ? true : undefined))
  bench.o.stopAgent(agent.terminalId)
  const looks = bench.o.callsOf('agents.list').length
  await until(() => (bench.o.callsOf('agents.list').length >= looks + 3 ? true : undefined))
  const lost = (now.t += 31_000)
  await until(() => (bench.o.callsOf('agent.launch').length === 1 && bench.o.agents.length === 1 && bench.gh.thread(44).length === 4 ? true : undefined))
  assert.deepEqual(bench.gh.thread(44).map((c) => c.body.split(' ').slice(0, 4).join(' ')), ['🤖 Взял в работу', '🤖 Запустил агента задачи', '🤖 Агент задачи закончил', '🤖 Фоновой команды агента'])
  assert.deepEqual(await shownOf(running), {
    warning: [`⚠ фоновой команды больше нет — плагин сам продолжил агента ${whenCheckedText('ru', lost, Date.now())}`],
    share: [33],
    step: [`⚠ Фоновой команды больше нет: Orca или компьютер перезапускали. ${sentenceStart(whenCheckedText('ru', lost, Date.now()))} плагин сам продолжил агента.`]
  })
  await running.deactivate()
  worker.deps.now = () => Date.now()
})

test('«Остановить» from the panel: the agent stops, the task is blocked, the issue says who stopped it and when', async () => {
  const { gh, o, mount } = takeBench()
  worker.REFRESH.everyMs = 3_600_000
  const running = await mount()
  await until(() => (o.agents.length === 1 ? true : undefined))
  const view = await running.request('queue.stop', { projectId: 'p1', number: 44 })
  assert.deepEqual([view.state, view.status, view.stopped?.by], ['stopped', 'waiting', 'owner'])
  assert.deepEqual(o.agents, [])
  assert.deepEqual(labelsOf(gh, 'acme/my-shop', 44), ['agent', 'agent:blocked'])
  assert.match(gh.thread(44).at(-1)!.body, /^🤖 Остановлено кнопкой «Остановить» в панели Agent Queue: кто — owner \(plugin:[a-z0-9]{8}\), когда — \d{4}-\d\d-\d\d \d\d:\d\d UTC\./)
  // «Открыть агента» of a stopped task has nothing to show; of a task this computer does not run, an error.
  await assert.rejects(running.request('queue.stop', { projectId: 'p1', number: 41 }))
  await running.deactivate()
})

// --- «Ждёт тебя» -----------------------------------------------------------------------------------------------------

const notices = (calls: unknown[]) => (calls as { title: string; body?: string }[]).map((c) => [c.title, c.body])

test('a task that went to «Ждёт тебя» gets a notification of Orca, once a block; what waited at the first read gets none', async () => {
  const { gh, host } = queueBench()
  worker.REFRESH.everyMs = 3_600_000
  const running = await mountWorker(worker, { host })
  await until(() => (lastStatus(host)?.text !== 'Agent Queue' ? true : undefined))
  // #43 of my-shop and #7 of crm waited already when the worker read the queues first.
  assert.deepEqual(host.callsOf('notifications.show'), [])
  // #44 gets blocked: a 🤖 comment of its agent and agent:blocked.
  const task = gh.byRepo['acme/my-shop'].find((i) => i.number === 44)!
  task.labels.push({ name: 'agent:in-progress' }, { name: 'agent:blocked' })
  task.comments.push({ author: { login: 'owner' }, body: '🤖 Нужен ответ: какой текст письма?', createdAt: '2026-12-12T10:00:00Z' })
  await running.request('queue.list', { projectId: 'p1' })
  assert.deepEqual(notices(host.callsOf('notifications.show')), [['#44 Письмо о доставке ждёт твоего ответа', 'Проект my-shop: ответ — в панели Agent Queue.']])
  // Read again: the same block, no second notification.
  await running.request('queue.list', { projectId: 'p1' })
  assert.equal(host.callsOf('notifications.show').length, 1)
  // Answered and blocked again later: a new block, a new notification.
  task.comments.push({ author: { login: 'owner' }, body: '🤖 Ещё вопрос: какая тема письма?', createdAt: '2026-12-12T11:00:00Z' })
  await running.request('queue.list', { projectId: 'p1' })
  assert.equal(host.callsOf('notifications.show').length, 2)
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('an agent of a task asks: the task goes to «Ждёт тебя» with its question and a notification; the answer from the panel reaches its chat', async () => {
  const { gh, o, mount } = takeBench()
  worker.REFRESH.everyMs = 3_600_000
  worker.REFRESH.afterEventMs = 10
  const running = await mount()
  await until(() => (o.agents.length === 1 ? true : undefined))
  const agent = o.agents[0]
  const event = (state: 'working' | 'waiting') =>
    running.emit('agent.status.changed', { workspaceId: 'ws-1', paneKey: 'pane-1', terminalId: agent.terminalId, state, receivedAt: Date.now(), sessionId: agent.sessionId! })
  await event('working')
  o.ask(agent.terminalId, ['Какой текст письма о доставке:', 'короткий или с составом заказа?'])
  await event('waiting')
  await until(() => (labelsOf(gh, 'acme/my-shop', 44).includes('agent:blocked') ? true : undefined))
  await until(() => (o.callsOf('notifications.show').length === 1 ? true : undefined))
  assert.deepEqual(notices(o.callsOf('notifications.show')), [['#44 Письмо о доставке ждёт твоего ответа', 'Проект my-shop: ответ — в панели Agent Queue.']])
  const view = await running.request('queue.task', { projectId: 'p1', number: 44 })
  assert.deepEqual([view?.status, view?.waiting?.question, view?.waiting?.route], ['waiting', { text: 'Какой текст письма о доставке:\nкороткий или с составом заказа?', from: 'agent' }, 'chat'])
  // «Открыть агента»: Orca shows the task's workspace with the agent's chat.
  assert.deepEqual(await running.request('queue.openAgent', { projectId: 'p1', number: 44 }), { opened: true })
  assert.deepEqual(o.callsOf('terminal.focus'), [{ terminalId: agent.terminalId }])
  const outcome = await running.request('queue.answer', { projectId: 'p1', number: 44, text: 'Короткий, с номером заказа' })
  assert.equal(outcome.done, true)
  assert.deepEqual(o.callsOf('terminal.sendText'), [{ terminalId: agent.terminalId, text: 'Короткий, с номером заказа', enter: true }])
  assert.equal(gh.thread(44).at(-1)!.body, 'Короткий, с номером заказа')
  assert.deepEqual(labelsOf(gh, 'acme/my-shop', 44), ['agent', 'agent:in-progress'])
  // An empty answer to a task that waits is refused; a task not connected, too.
  await assert.rejects(running.request('queue.answer', { projectId: 'p1', number: 43, text: '  ' }))
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('#107: an agent that asks after the report of its self-check, before its turn ended: «Ждёт тебя», its question in the panel and a notification', async () => {
  const { gh, o, mount } = takeBench()
  worker.REFRESH.everyMs = 3_600_000
  worker.REFRESH.afterEventMs = 10
  const running = await mount()
  await until(() => (o.agents.length === 1 ? true : undefined))
  const agent = o.agents[0]
  const event = (state: 'working' | 'waiting') =>
    running.emit('agent.status.changed', { workspaceId: 'ws-1', paneKey: 'pane-1', terminalId: agent.terminalId, state, receivedAt: Date.now(), sessionId: agent.sessionId! })
  await event('working')
  // Its report about the head of its branch, then a question in its terminal, its turn not over.
  const W = '/work/wt/agent-issue-44'
  const sha = 'c'.repeat(40)
  gh.git!.heads[W] = sha
  gh.files[`${W}/.git/agent-queue/report.json`] = JSON.stringify({ issue: 44, sha, section: 'Готово, когда', points: [{ text: 'работает', met: true, evidence: 'тест' }], picture: null })
  o.ask(agent.terminalId, ['Пункт о письме проверить здесь нельзя:', 'проверите сами?'])
  await event('waiting')
  await until(() => (labelsOf(gh, 'acme/my-shop', 44).includes('agent:blocked') ? true : undefined))
  assert.deepEqual(labelsOf(gh, 'acme/my-shop', 44), ['agent', 'agent:blocked'])
  assert.match(gh.thread(44).at(-1)!.body, /^🤖 Агент задачи ждёт человека/)
  await until(() => (o.callsOf('notifications.show').length === 1 ? true : undefined))
  assert.deepEqual(notices(o.callsOf('notifications.show')), [['#44 Письмо о доставке ждёт твоего ответа', 'Проект my-shop: ответ — в панели Agent Queue.']])
  const view = await running.request('queue.task', { projectId: 'p1', number: 44 })
  assert.deepEqual(
    [view?.status, view?.waiting?.question, view?.report?.fresh],
    ['waiting', { text: 'Пункт о письме проверить здесь нельзя:\nпроверите сами?', from: 'agent' }, true]
  )
  // The queue (A2): #44 in «Ждёт тебя», no longer «В работе».
  const answer = await running.request('queue.list', { projectId: 'p1' })
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual([answer.queue.waiting.some((t) => t.number === 44), answer.queue.working.some((t) => t.number === 44)], [true, false])
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})
