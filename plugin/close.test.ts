// `orca plugin test`: the plugin closes the terminal of a task's agent whatever workspace Orca's window shows, and never
// switches it (task #163; take.ts, closeAgent) — in the four cases where it closes one: its background command hung (task
// #159), its turn ended with an error (#142), «Остановить», Orca skipped the setup before it (#138). Orca refuses the
// plugin a terminal that is not its own while another workspace is in the window, so Orca's CLI closes it in a tab of the
// main checkout, which closes whatever becomes of it; 30 seconds for everything. Not closed — as before the task: no
// second agent. A restart of the plugin or of Orca in the middle: the next round finishes it, one agent, one comment.
//
// Only names of take.ts older than the task are used here: on the code before it these tests fail by what the plugin
// does. GitHub, git and Orca are stand-ins (plugin/fixtures/stand.ts); the issues, names and messages are invented.
import { assert, test } from 'orca/testing'
import { issue } from './fixtures/github.ts'
import type { FakeGitHub } from './fixtures/github.ts'
import { mainOf, type FakeAgent } from './fixtures/orca.ts'
import { markedLine } from './deliver.ts'
import { ASSIGNMENT, MAIN, MIN, TITLE, bodies, closedAgents, closingTabs, computer, ended, github, hangs, labels, leaves, live, prompts, round, runOf, shows, working, works, type Computer } from './fixtures/stand.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED } from './queue.ts'
import { COMMAND_MESSAGES, ERROR_MESSAGE, LIMITS, STALLS, runKey, type Run } from './take.ts'

const WORKING = [LABEL_QUEUED, LABEL_ACTIVE].sort()
const BLOCKED = [LABEL_QUEUED, LABEL_BLOCKED].sort()
const HUNG = '🤖 Фоновая команда агента задачи шла больше часа после конца хода.'
const STOPPED = '🤖 Остановлено кнопкой «Остановить»'
const SKIPPED = '🤖 Orca не подготовила рабочее место'
const MAYBE = 'агент мог продолжить работу без подготовки'
/** The time the plugin has to close a terminal. */
const CLOSE_MS = 30_000
/** The workspace of another project, open in Orca's window. */
const OTHER = 'ws-blog'

const said = (gh: FakeGitHub, text: string) => bodies(gh, 44).filter((b) => b.startsWith(text)).length
const isClose = (line: string) => line.includes('orca terminal close')
/** How Orca's CLI ends when it closes a terminal; every other line passes. */
const closing = (c: Computer, outcome: 'pass' | 'fail' | null) => void (c.o.outcome = (line) => (isClose(line) ? outcome : 'pass'))
/** The person looks at another project. */
function elsewhere(c: Computer): void {
  if (!c.o.mains.some((w) => w.id === OTHER)) c.o.mains.push({ ...mainOf('p2', '/work/blog', 'blog'), id: OTHER })
  c.o.focused = OTHER
}
/** Orca's window did not move, and no tab of Orca's CLI is left in the main checkout. */
function untouched(c: Computer, message?: string): void {
  assert.deepEqual([c.o.callsOf('workspace.open'), c.o.callsOf('terminal.focus'), c.o.settled()], [[], [], OTHER], message)
  assert.deepEqual(closingTabs(c).filter((t) => !t.closed).map((t) => t.id), [], message)
}

/** The task #44 at work, another project in Orca's window. */
async function atWork(options: Parameters<typeof working>[0] = {}): Promise<{ gh: FakeGitHub; c: Computer; agent: FakeAgent }> {
  const s = await working(options)
  elsewhere(s.c)
  return s
}

/** The agent's turn ended with an error and the first try is due. */
async function errorDue(c: Computer, a: FakeAgent): Promise<void> {
  c.clock.now += 1000
  shows(c, a, ['⏺ Пишу тест.', '  ⎿  API Error: Connection error.'])
  await ended(c, a, 'failure')
  c.clock.now += MIN
}

/** The background command of the agent goes on an hour after the turn. */
async function hungDue(c: Computer, a: FakeAgent): Promise<void> {
  const end = await leaves(c, a)
  c.clock.now = end + STALLS.commandMs
}

/** The task #44 taken where Orca skips the setup orca.yaml asks for, its agent about to be listed (task #167: a while after
 *  its start); another project in the window. */
async function skips(): Promise<{ gh: FakeGitHub; c: Computer }> {
  const gh = github([issue(44, TITLE, [LABEL_QUEUED])])
  gh.files['/work/wt/agent-issue-44/orca.yaml'] = 'scripts:\n  setup: |\n    make worktree-setup\nsetupAgentStartupPolicy: wait-for-setup\n'
  const c = computer(gh)
  await c.o.orca.storage.set('prepared:p1', c.clock.now - 86_400_000)
  Object.assign(c.o, { waitForSetup: false, skipsSetup: true })
  elsewhere(c)
  await round(c, gh)
  return { gh, c }
}

/** The two cases where the plugin goes on with the agent. */
const GOES_ON = {
  hung: { due: hungDue, message: COMMAND_MESSAGES.hung, spent: (r: Run) => (r.commandTries?.hung ? 1 : 0), comments: 1 },
  error: { due: errorDue, message: ERROR_MESSAGE, spent: (r: Run) => r.errorTries ?? 0, comments: 0 }
} as const
type Case = keyof typeof GOES_ON
const CASES = Object.keys(GOES_ON) as Case[]

/** The plugin restarts: Orca, its storage and what it knows of the plugin's terminals stay. */
const again = (c: Computer, gh: FakeGitHub): Computer => computer(gh, c.o, c.clock, c.asked)

// --- the test Orca ---------------------------------------------------------------------------------------------------

test('the test Orca closes for the plugin only its own terminals and those of the workspace in its window, and switches the window after it answered', async () => {
  const { c, agent } = await atWork()
  const call = c.o.orca.host.call.bind(c.o.orca.host)
  const refused = (e: unknown) => (e as { code?: string }).code === 'action_failed' && (e as Error).message === 'terminal.close closes only terminals of the focused workspace or ones this plugin opened'
  await assert.rejects(call('terminal.close', { terminalId: agent.terminalId }), refused)
  await assert.rejects(call('terminal.close', { terminalId: 'term-unknown' }), refused)
  // workspace.open answers first: the next look at the window still sees the other workspace, the one after it the new.
  await call('workspace.open', { workspaceId: 'ws-1' })
  assert.equal((await call('workspace.readContext', {}))?.workspaceId, OTHER)
  assert.equal((await call('workspace.readContext', {}))?.workspaceId, 'ws-1')
  c.o.focused = OTHER
  await call('workspace.open', { workspaceId: 'ws-1' })
  await assert.rejects(call('terminal.sendText', { terminalId: agent.terminalId, text: 'Да', enter: true }), /^Error: terminal is outside the active worktree$/)
  c.o.focused = OTHER
  await call('workspace.open', { workspaceId: 'ws-1' })
  await assert.rejects(call('terminal.close', { terminalId: agent.terminalId }), refused)
  // The plugin's own terminal closes under any window, until Orca restarts: then it is a stranger's too.
  c.o.focused = OTHER
  const own = async () => (await call('terminal.create', { workspaceId: 'ws-main', title: 'x' })).terminalId
  assert.deepEqual(await call('terminal.close', { terminalId: await own() }), { closed: true })
  const left = await own()
  c.o.restart()
  await assert.rejects(call('terminal.close', { terminalId: left }), refused)
})

test('the line of Orca\'s CLI in a terminal of the test Orca closes the agent\'s terminal, or does not pass, or hangs', async () => {
  for (const outcome of ['pass', 'fail', null] as const) {
    const { c, agent } = await atWork()
    closing(c, outcome)
    await c.o.orca.host.call('terminal.create', { workspaceId: 'ws-main', title: 'x', command: markedLine(`orca terminal close --terminal '${agent.terminalId}' --json`, null, MAIN, 'posix', 'aq-check-1') })
    assert.equal(live(c).length, outcome === 'pass' ? 0 : 1, String(outcome))
  }
})

// --- another workspace in Orca's window ------------------------------------------------------------------------------

test('#163: the background command hung, another workspace in Orca\'s window — the agent\'s terminal closed, the same agent goes on in the same chat; the task in progress, no «Ждёт тебя»; the window not switched, the tab closed', async () => {
  const { gh, c, agent } = await atWork()
  await hangs(c, gh, agent)
  assert.deepEqual([prompts(c), live(c).length, live(c)[0]?.sessionId], [[COMMAND_MESSAGES.hung], 1, agent.sessionId])
  assert.deepEqual(c.o.chats.get(agent.sessionId as string), [ASSIGNMENT, COMMAND_MESSAGES.hung])
  assert.deepEqual([labels(gh, 44), (await runOf(c)).state, c.asked.count, said(gh, HUNG)], [WORKING, 'launched', 0, 1])
  assert.equal(closingTabs(c).length, 1)
  untouched(c)
})

test('#163: the agent stopped with an error, another workspace in Orca\'s window — at the time of the try its terminal is closed and the same chat goes on in the same round; the window not switched, the tab closed', async () => {
  const { gh, c, agent } = await atWork()
  await errorDue(c, agent)
  await round(c, gh)
  assert.deepEqual([prompts(c), live(c).length, live(c)[0]?.sessionId, (await runOf(c)).errorTries], [[ERROR_MESSAGE], 1, agent.sessionId, 1])
  assert.deepEqual(c.o.chats.get(agent.sessionId as string), [ASSIGNMENT, ERROR_MESSAGE])
  assert.equal(closingTabs(c).length, 1)
  untouched(c)
})

test('#163: «Остановить», another workspace in Orca\'s window — the agent\'s terminal closed by the first press, the issue says the agent is stopped; the window not switched, the tab closed', async () => {
  const { gh, c } = await atWork()
  await c.runs.stop('p1', 44, 'owner')
  assert.deepEqual([live(c).length, labels(gh, 44), said(gh, STOPPED)], [0, BLOCKED, 1])
  assert.match(bodies(gh, 44).at(-1)!, /UTC\. Агент задачи остановлен; задача ждёт решения/)
  assert.ok(!bodies(gh, 44).some((b) => b.includes('остановить не удалось')))
  assert.equal(closingTabs(c).length, 1)
  untouched(c)
})

test('#163: Orca skipped the setup, another workspace in its window — the agent\'s terminal closed; neither the issue nor the card says it may have gone on without the setup; the window not switched, the tab closed', async () => {
  const { gh, c } = await skips()
  await round(c, gh)
  const run = await runOf(c)
  assert.deepEqual([live(c).length, labels(gh, 44), said(gh, SKIPPED)], [0, BLOCKED, 1])
  assert.ok(!bodies(gh, 44).some((b) => b.includes(MAYBE)))
  assert.deepEqual(c.runs.viewOf(run, null).halt, { kind: 'skipped', workspace: 'agent-issue-44', closed: true })
  assert.equal(closingTabs(c).length, 1)
  untouched(c)
})

test('#163: the line names the terminal alone, without --tab, in a tab of the main checkout; a terminal Orca closes for the plugin itself, or one that is gone already, needs no line', async () => {
  const { gh, c, agent } = await atWork()
  await hangs(c, gh, agent)
  const [tab] = closingTabs(c)
  assert.deepEqual([tab.workspaceId, tab.title], ['ws-main', '#44 · Agent Queue'])
  assert.ok(tab.sent[0].includes(`orca terminal close --terminal '${agent.terminalId}' --json`), tab.sent[0])
  assert.ok(!tab.sent[0].includes('--tab'))
  // The agent the plugin went on with is in the plugin's own terminal: Orca closes it itself.
  await round(c, gh)
  await c.runs.stop('p1', 44, 'owner')
  assert.deepEqual([live(c).length, closingTabs(c).length], [0, 1])
  // Gone before the press: Orca refuses an id it does not know, its whole list has no such terminal.
  const gone = await atWork()
  gone.c.o.stopAgent(gone.agent.terminalId)
  await gone.c.runs.stop('p1', 44, 'owner')
  assert.deepEqual([closingTabs(gone.c).length, bodies(gone.gh, 44).at(-1)!.includes('Агент задачи остановлен')], [0, true])
})

test('#163: on Windows the line is written for the shell of the project\'s terminals — PowerShell, cmd — and the terminal that told it is closed too', async () => {
  for (const [prompt, quoted] of [['PS C:\\work\\my-shop>', "'term-1'"], ['C:\\work\\my-shop>', '"term-1"']]) {
    const s = await atWork()
    await errorDue(s.c, s.agent)
    const c = computer({ ...s.gh, sys: { ...s.gh.sys, platform: 'win32' } }, s.c.o, s.c.clock, s.c.asked)
    const call = c.o.orca.host.call.bind(c.o.orca.host)
    c.o.orca.host.call = (async (method: string, params: Record<string, unknown>) => {
      const answer = await call(method as never, params as never)
      if (method === 'terminal.create' && params.command === undefined) c.o.terminals.at(-1)!.lines = [prompt]
      return answer
    }) as typeof call
    await round(c, s.gh)
    const [tab] = closingTabs(c)
    assert.ok(tab.sent[0].includes(`orca terminal close --terminal ${quoted} --json`), tab.sent[0])
    assert.deepEqual([prompts(c), live(c).length, c.o.terminals.filter((t) => t.workspaceId === 'ws-main' && !t.closed).length], [[ERROR_MESSAGE], 1, 0], prompt)
    untouched(c, prompt)
  }
})

test('#163: an agent that is not Claude, or one whose session is not known, goes on by a new launch with its assignment and the same message', async () => {
  for (const kind of CASES) {
    for (const options of [{ agent: 'codex' }, {}]) {
      const { gh, c, agent } = await atWork(options)
      const { due, message } = GOES_ON[kind]
      await due(c, agent)
      if (!options.agent) {
        agent.sessionId = null
        await c.o.orca.storage.set(runKey('p1', 44), { ...(await runOf(c)), sessionId: null } as never)
      }
      await round(c, gh)
      assert.deepEqual([prompts(c), live(c).length], [[`${message} ${ASSIGNMENT}`], 1], `${kind} ${options.agent ?? 'no session'}`)
      untouched(c)
    }
  }
})

test('#163: a session that did not go on — after the hung command a new launch in the same attempt; after an error only when the next try is due, and after the third the task goes to its owner', async () => {
  {
    const { gh, c, agent } = await atWork()
    c.o.lostSessions.add(agent.sessionId as string)
    await hangs(c, gh, agent)
    const at = (await runOf(c)).commandTries?.hung
    await round(c, gh)
    // The plugin's own launch gets two minutes to show its agent (task #167).
    c.clock.now += LIMITS.startMs - 1
    await round(c, gh)
    assert.equal(prompts(c).length, 1)
    c.clock.now += 1
    await round(c, gh)
    assert.deepEqual([prompts(c), live(c).length, said(gh, HUNG), (await runOf(c)).commandTries?.hung], [[COMMAND_MESSAGES.hung, `${COMMAND_MESSAGES.hung} ${ASSIGNMENT}`], 1, 1, at])
    untouched(c)
  }
  const { gh, c, agent } = await atWork()
  c.o.lostSessions.add(agent.sessionId as string)
  await errorDue(c, agent)
  await round(c, gh)
  await round(c, gh)
  c.clock.now += LIMITS.startMs
  await round(c, gh)
  const failed = c.clock.now
  c.clock.now = failed + 5 * MIN - 1
  await round(c, gh)
  assert.deepEqual([prompts(c), live(c).length], [[ERROR_MESSAGE], 0])
  c.clock.now = failed + 5 * MIN
  await round(c, gh)
  assert.deepEqual([prompts(c), live(c).length, (await runOf(c)).errorTries], [[ERROR_MESSAGE, `${ERROR_MESSAGE} ${ASSIGNMENT}`], 1, 2])
  for (const wait of [15 * MIN, 0]) {
    await round(c, gh)
    const [now] = live(c)
    c.clock.now += 1000
    shows(c, now, ['  ⎿  API Error: Connection error.'])
    await ended(c, now, 'failure')
    c.clock.now += wait
    if (wait > 0) await round(c, gh)
  }
  assert.deepEqual([prompts(c).length, live(c).length, labels(gh, 44), c.asked.count], [3, 1, BLOCKED, 1])
  untouched(c)
})

// --- the terminal does not close -------------------------------------------------------------------------------------

test('#163: the terminal does not close in 30 seconds, or the line does not pass — the hung command: «Ждёт тебя», the attempt not spent; the error: the next round tries again, the tabs do not pile up; no second agent', async () => {
  for (const outcome of [null, 'fail'] as const) {
    for (const kind of CASES) {
      const { gh, c, agent } = await atWork()
      const { due, message, spent } = GOES_ON[kind]
      const note = `${kind} ${outcome}`
      await due(c, agent)
      closing(c, outcome)
      c.waiting.each = (ms) => void (c.clock.now += ms)
      const from = c.clock.now
      await round(c, gh)
      const took = c.clock.now - from
      assert.ok(outcome === null ? took >= CLOSE_MS && took < CLOSE_MS + 1000 : took < 1000, `${note}: ${took}`)
      assert.deepEqual([prompts(c), live(c).map((a) => a.terminalId), spent(await runOf(c))], [[], [agent.terminalId], 0], note)
      assert.deepEqual([labels(gh, 44), c.asked.count], kind === 'hung' ? [BLOCKED, 1] : [WORKING, 0], note)
      untouched(c, note)
      if (kind === 'hung') continue
      await round(c, gh)
      await round(c, gh)
      assert.deepEqual([closingTabs(c).length, prompts(c)], [3, []], note)
      untouched(c, note)
      closing(c, 'pass')
      await round(c, gh)
      assert.deepEqual([prompts(c), live(c).length, spent(await runOf(c))], [[message], 1, 1], note)
      untouched(c, note)
    }
  }
})

test('#163: «Остановить» and the skipped setup, the terminal not closed in 30 seconds — the task is stopped all the same, and the words are those of before: close it yourself, the agent may have gone on', async () => {
  const pressed = await atWork()
  closing(pressed.c, null)
  pressed.c.waiting.each = (ms) => void (pressed.c.clock.now += ms)
  const from = pressed.c.clock.now
  await pressed.c.runs.stop('p1', 44, 'owner')
  const took = pressed.c.clock.now - from
  assert.ok(took >= CLOSE_MS && took < CLOSE_MS + 1000, String(took))
  assert.match(bodies(pressed.gh, 44).at(-1)!, new RegExp(`Агента задачи остановить не удалось \\(.+\\): закройте его терминал в рабочем месте «#44 ${TITLE}» сами`))
  assert.deepEqual([live(pressed.c).length, labels(pressed.gh, 44), said(pressed.gh, STOPPED)], [1, BLOCKED, 1])
  untouched(pressed.c)
  const { gh, c } = await skips()
  closing(c, null)
  c.waiting.each = (ms) => void (c.clock.now += ms)
  await round(c, gh)
  assert.deepEqual([live(c).length, labels(gh, 44), said(gh, SKIPPED)], [1, BLOCKED, 1])
  assert.ok(bodies(gh, 44).at(-1)!.includes(MAYBE))
  assert.equal((c.runs.viewOf(await runOf(c), null).halt as { closed: boolean }).closed, false)
  untouched(c)
})

test('#163: the main checkout is not open in Orca — as a terminal that did not close', async () => {
  for (const kind of CASES) {
    const { gh, c, agent } = await atWork()
    await GOES_ON[kind].due(c, agent)
    c.o.mains = c.o.mains.filter((w) => w.id === OTHER)
    await round(c, gh)
    assert.deepEqual([prompts(c), live(c).length, GOES_ON[kind].spent(await runOf(c)), labels(gh, 44)], [[], 1, 0, kind === 'hung' ? BLOCKED : WORKING], kind)
    untouched(c, kind)
  }
})

test('#163: the line did not pass, yet the whole list has the terminal no more — closed; what Orca does not list whole is not known to be closed', async () => {
  for (const lists of ['whole', 'part', 'fails'] as const) {
    const { gh, c, agent } = await atWork()
    await hungDue(c, agent)
    c.o.outcome = (line) => {
      if (!isClose(line)) return 'pass'
      c.o.stopAgent(agent.terminalId)
      c.o.lists = lists
      return 'fail'
    }
    await round(c, gh)
    assert.deepEqual([prompts(c).length, labels(gh, 44)], lists === 'whole' ? [1, WORKING] : [0, BLOCKED], lists)
    c.o.lists = 'whole'
    untouched(c, lists)
  }
})

test('#163: Orca did not answer the opening of the tab, but opened it — the tab is closed all the same', async () => {
  const { gh, c, agent } = await atWork()
  await errorDue(c, agent)
  c.o.createFails = { made: true }
  await round(c, gh)
  await round(c, gh)
  assert.deepEqual([prompts(c), live(c).length, c.o.terminals.filter((t) => t.workspaceId === 'ws-main' && !t.closed).length], [[ERROR_MESSAGE], 1, 0])
  untouched(c)
})

test('#163: events of the terminal that come while it is being closed are no word of the agent the plugin goes on with', async () => {
  const { gh, c, agent } = await atWork()
  await errorDue(c, agent)
  closing(c, null)
  const late: Promise<void>[] = []
  c.waiting.each = () => {
    if (late.length > 0) return
    late.push(ended(c, agent, 'failure', { at: c.clock.now }))
    c.o.finish(closingTabs(c)[0].id, 'pass')
  }
  await round(c, gh)
  await Promise.all(late)
  const run = await runOf(c)
  assert.deepEqual([late.length, prompts(c), live(c).length, run.terminalId, run.stall ?? null, run.errorTries], [1, [ERROR_MESSAGE], 1, live(c)[0].terminalId, null, 1])
})

// --- a restart in the middle -----------------------------------------------------------------------------------------

/** Where the closing of the agent's terminal is cut: how Orca's CLI ends, and the call of Orca that never answers. */
const CUTS: { name: string; outcome: 'pass' | 'fail' | null; at: (c: Computer) => (method: string, params: Record<string, unknown>) => boolean; made?: boolean }[] = [
  { name: 'before Orca answered the first closing', outcome: 'pass', at: () => (method) => method === 'terminal.close' },
  { name: 'the line runs', outcome: null, at: (c) => (method, p) => method === 'terminal.read' && closingTabs(c).some((t) => t.id === p.terminalId) },
  { name: 'the line did not pass', outcome: 'fail', at: (c) => (method, p) => method === 'terminal.read' && closingTabs(c).some((t) => t.id === p.terminalId) },
  { name: 'the line passed', outcome: 'pass', at: (c) => (method, p) => method === 'terminal.read' && closingTabs(c).some((t) => t.id === p.terminalId) },
  { name: 'the line passed, its tab closes', outcome: 'pass', at: (c) => (method, p) => method === 'terminal.close' && closingTabs(c).some((t) => t.id === p.terminalId) }
]

/** `what` is cut in the middle of the closing; the plugin starts again on the same Orca. */
async function cutIn(c: Computer, gh: FakeGitHub, cut: (typeof CUTS)[number], what: () => Promise<unknown>): Promise<Computer> {
  closing(c, cut.outcome)
  const stopped = c.o.cut(cut.at(c), cut.made)
  void what()
  await stopped
  closing(c, 'pass')
  return again(c, gh)
}

/** Orca restarts too: the agent comes back in another terminal, or not at all. */
function orcaRestarts(c: Computer, agent: FakeAgent, back: boolean): void {
  c.o.restart(back ? [agent] : [])
  if (back) assert.notEqual(live(c)[0].terminalId, agent.terminalId)
}

test('#163: the plugin, or Orca, restarts while the terminal is being closed over a hung command or an error — closed again if it is there; the same chat goes on after two rounds 30 seconds apart without it, the task in progress and the attempt not spent before; one agent, one comment, no tab left', async () => {
  for (const kind of CASES) {
    for (const cut of CUTS) {
      for (const orca of ['stays', 'agent back', 'agent gone'] as const) {
        const note = `${kind}: ${cut.name}; Orca: ${orca}`
        const s = await atWork()
        const { due, message, spent, comments } = GOES_ON[kind]
        await due(s.c, s.agent)
        const c = await cutIn(s.c, s.gh, cut, () => round(s.c, s.gh))
        if (orca !== 'stays') {
          orcaRestarts(c, s.agent, orca === 'agent back')
          elsewhere(c)
        }
        await round(c, s.gh)
        assert.deepEqual([live(c).length, prompts(c), labels(s.gh, 44), spent(await runOf(c)), c.asked.count], [0, [], WORKING, 0, 0], note)
        assert.equal((await runOf(c)).state, 'launched', note)
        untouched(c, note)
        c.clock.now += LIMITS.missingMs - 1
        await round(c, s.gh)
        assert.deepEqual([prompts(c), spent(await runOf(c))], [[], 0], note)
        c.clock.now += 1
        await round(c, s.gh)
        assert.deepEqual([prompts(c), live(c).length, live(c)[0]?.sessionId, spent(await runOf(c))], [[message], 1, s.agent.sessionId, 1], note)
        assert.deepEqual(c.o.chats.get(s.agent.sessionId as string), [ASSIGNMENT, message], note)
        for (let i = 0; i < 2; i++) {
          c.clock.now += LIMITS.missingMs
          await round(c, s.gh)
        }
        assert.deepEqual([prompts(c).length, live(c).length, said(s.gh, HUNG), labels(s.gh, 44)], [1, 1, comments, WORKING], note)
        untouched(c, note)
      }
    }
  }
})

test('#163: after the restart the terminal does not close, or Orca does not list the terminals whole — as one that did not close in 30 seconds: the hung command goes to its owner, the error waits for the next round; the attempt not spent, no second agent', async () => {
  for (const kind of CASES) {
    for (const why of ['does not close', 'more than 50', 'no answer'] as const) {
      const note = `${kind}: ${why}`
      const s = await atWork()
      const { due, message, spent } = GOES_ON[kind]
      await due(s.c, s.agent)
      const c = await cutIn(s.c, s.gh, CUTS[why === 'does not close' ? 1 : 3], () => round(s.c, s.gh))
      c.waiting.each = (ms) => void (c.clock.now += ms)
      const crowd = Array.from({ length: 55 }, (_, i) => `term-own-${i}`)
      if (why === 'does not close') closing(c, null)
      else if (why === 'no answer') c.o.lists = 'fails'
      else for (const id of crowd) c.o.agents.push({ terminalId: id, agent: 'none', state: 'done', sessionId: null, workspaceId: 'ws-1', command: '', listed: false })
      const from = c.clock.now
      await round(c, s.gh)
      assert.ok(c.clock.now - from < CLOSE_MS + 1000, note)
      assert.deepEqual([prompts(c), spent(await runOf(c)), labels(s.gh, 44), c.asked.count], kind === 'hung' ? [[], 0, BLOCKED, 1] : [[], 0, WORKING, 0], note)
      if (kind === 'hung') continue
      // Orca tells again: the next rounds go on with it.
      closing(c, 'pass')
      c.o.lists = 'whole'
      c.o.agents = c.o.agents.filter((a) => !crowd.includes(a.terminalId))
      await round(c, s.gh)
      assert.deepEqual(prompts(c), [], note)
      c.clock.now += LIMITS.missingMs
      await round(c, s.gh)
      assert.deepEqual([prompts(c), live(c).length, spent(await runOf(c))], [[message], 1, 1], note)
      untouched(c, note)
    }
  }
})

test('#163: a restart after Orca was asked to start the agent again after the error — the agent that is there is the one: no second one, the try counted once', async () => {
  for (const made of [true, false]) {
    const s = await atWork()
    await errorDue(s.c, s.agent)
    const stopped = s.c.o.cut((method) => method === 'agent.launch', made)
    void round(s.c, s.gh)
    await stopped
    const c = again(s.c, s.gh)
    for (let i = 0; i < 7; i++) {
      await round(c, s.gh)
      c.clock.now += LIMITS.missingMs
    }
    assert.deepEqual([live(c).length, live(c)[0].sessionId, (await runOf(c)).errorTries], [1, s.agent.sessionId, 1], String(made))
    assert.deepEqual(c.o.chats.get(s.agent.sessionId as string), [ASSIGNMENT, ERROR_MESSAGE], String(made))
    untouched(c)
  }
})

test('#163: the agent works by itself after the restart — nothing is closed or started', async () => {
  for (const kind of CASES) {
    const s = await atWork()
    await GOES_ON[kind].due(s.c, s.agent)
    const c = await cutIn(s.c, s.gh, CUTS[2], () => round(s.c, s.gh))
    await works(c, s.agent)
    const before = closedAgents(c).length
    for (let i = 0; i < 3; i++) {
      await round(c, s.gh)
      c.clock.now += LIMITS.missingMs
    }
    assert.deepEqual([prompts(c), live(c).map((a) => a.terminalId), closedAgents(c).length, labels(s.gh, 44)], [[], [s.agent.terminalId], before, WORKING], kind)
    untouched(c, kind)
  }
})

test('#163: a closing 0.3.20 left in the middle, its record without the terminal — the terminal of the task is looked for the same way', async () => {
  const s = await atWork()
  await hungDue(s.c, s.agent)
  const c = await cutIn(s.c, s.gh, CUTS[0], () => round(s.c, s.gh))
  const { closing: _, closingTab: __, ...old } = (await runOf(c)) as Run & Record<string, unknown>
  await c.o.orca.storage.set(runKey('p1', 44), old as never)
  await round(c, s.gh)
  assert.deepEqual([live(c).length, prompts(c)], [0, []])
  c.clock.now += LIMITS.missingMs
  await round(c, s.gh)
  assert.deepEqual([prompts(c), live(c).length, said(s.gh, HUNG)], [[COMMAND_MESSAGES.hung], 1, 1])
  untouched(c)
})

test('#163: the plugin, or Orca, restarts while the terminal of an agent without its setup is being closed — kept before: the next round closes it, also in another terminal by its session; the task blocked, one comment, no agent started', async () => {
  for (const cut of CUTS) {
    for (const orca of ['stays', 'agent back', 'agent gone'] as const) {
      const note = `${cut.name}; Orca: ${orca}`
      const s = await skips()
      const c = await cutIn(s.c, s.gh, cut, () => round(s.c, s.gh))
      const kept = await runOf(c)
      assert.equal(kept.workspaceId, 'ws-1', note)
      const running = live(c).length
      assert.equal(running, cut.outcome === 'pass' && cut !== CUTS[0] ? 0 : 1, note)
      assert.deepEqual([kept.setup?.state, kept.halt?.kind, kept.terminalId !== null], ['skipped', 'skipped', true], note)
      const agent = s.c.o.agents[0] ?? { terminalId: kept.terminalId as string, agent: 'claude', state: 'done', sessionId: 'session-1', workspaceId: 'ws-1', command: '' }
      if (orca !== 'stays') {
        orcaRestarts(c, agent, orca === 'agent back' && running > 0)
        elsewhere(c)
      }
      for (let i = 0; i < 3; i++) {
        await round(c, s.gh)
        c.clock.now += LIMITS.missingMs
      }
      assert.deepEqual([live(c).length, labels(s.gh, 44), said(s.gh, SKIPPED), prompts(c), c.o.callsOf('agent.resume')], [0, BLOCKED, 1, [], []], note)
      assert.ok(!bodies(s.gh, 44).some((b) => b.includes(MAYBE)), note)
      assert.deepEqual(c.runs.viewOf(await runOf(c), null).halt, { kind: 'skipped', workspace: 'agent-issue-44', closed: true }, note)
      untouched(c, note)
    }
  }
})

test('#163: the closing of an agent without its setup is not confirmed after the restart — the issue and the card say that it may have gone on; one comment, no agent started', async () => {
  for (const why of ['does not close', 'no answer', 'session not known'] as const) {
    const s = await skips()
    if (why === 'session not known') {
      // Orca lists the agent before its hooks told its session.
      const call = s.c.o.orca.host.call.bind(s.c.o.orca.host)
      s.c.o.orca.host.call = (async (method: string, params: Record<string, unknown>) => {
        const answer = await call(method as never, params as never)
        return method === 'agents.list' ? { agents: (answer as { agents: object[] }).agents.map((a) => ({ ...a, sessionId: null })) } : answer
      }) as typeof s.c.o.orca.host.call
    }
    const c = await cutIn(s.c, s.gh, CUTS[why === 'no answer' ? 3 : 2], () => round(s.c, s.gh))
    if (why === 'does not close') closing(c, 'fail')
    if (why === 'no answer') c.o.lists = 'fails'
    if (why === 'session not known') {
      orcaRestarts(c, s.c.o.agents[0], true)
      elsewhere(c)
    }
    const there = why === 'no answer' ? 0 : 1
    assert.equal(live(c).length, there, why)
    for (let i = 0; i < 3; i++) await round(c, s.gh)
    assert.deepEqual([live(c).length, labels(s.gh, 44), said(s.gh, SKIPPED), prompts(c)], [there, BLOCKED, 1, []], why)
    assert.ok(bodies(s.gh, 44).at(-1)!.includes(MAYBE), why)
    assert.equal((c.runs.viewOf(await runOf(c), null).halt as { closed: boolean }).closed, false, why)
    untouched(c, why)
  }
})

test('#163: a restart between the comment on the skipped setup and its labels — the labels follow, no second comment', async () => {
  const s = await skips()
  s.c.o.outcome = (line) => {
    if (isClose(line)) s.gh.failNext('issue edit 44', 1)
    return 'pass'
  }
  await round(s.c, s.gh).catch(() => undefined)
  assert.deepEqual([labels(s.gh, 44), said(s.gh, SKIPPED), live(s.c).length], [WORKING, 1, 0])
  const c = again(s.c, s.gh)
  for (let i = 0; i < 3; i++) await round(c, s.gh)
  assert.deepEqual([labels(s.gh, 44), said(s.gh, SKIPPED), live(c).length, prompts(c)], [BLOCKED, 1, 0, []])
  assert.ok(!bodies(s.gh, 44).some((b) => b.includes(MAYBE)))
})

test('#163: «Остановить» cut by a restart is not finished by itself, but its tab is closed by the next round, whatever became of the line; pressed again, it stops the agent, one comment', async () => {
  for (const cut of CUTS) {
    const s = await atWork()
    const c = await cutIn(s.c, s.gh, cut, () => s.c.runs.stop('p1', 44, 'owner'))
    const there = live(c).length
    await round(c, s.gh)
    assert.deepEqual([closingTabs(c).filter((t) => !t.closed).length, live(c).length, labels(s.gh, 44), said(s.gh, STOPPED)], [0, there, WORKING, 0], cut.name)
    await c.runs.stop('p1', 44, 'owner')
    assert.deepEqual([live(c).length, labels(s.gh, 44), said(s.gh, STOPPED)], [0, BLOCKED, 1], cut.name)
    assert.ok(bodies(s.gh, 44).at(-1)!.includes('Агент задачи остановлен'), cut.name)
    for (let i = 0; i < 2; i++) {
      c.clock.now += LIMITS.missingMs
      await round(c, s.gh)
    }
    assert.deepEqual([live(c).length, prompts(c)], [0, []], cut.name)
    untouched(c, cut.name)
  }
})

test('#163: «Остановить» after Orca restarted — the agent is found by its session in its new terminal, and stopped', async () => {
  const { gh, c, agent } = await atWork()
  orcaRestarts(c, agent, true)
  elsewhere(c)
  await c.runs.stop('p1', 44, 'owner')
  assert.deepEqual([live(c).length, bodies(gh, 44).at(-1)!.includes('Агент задачи остановлен')], [0, true])
  untouched(c)
})

test('#163: «Остановить» after Orca restarted, the session of the agent not known — another agent of its kind in the workspace is never closed, and the issue does not say the agent is stopped', async () => {
  const { gh, c, agent } = await atWork()
  agent.sessionId = null
  await c.o.orca.storage.set(runKey('p1', 44), { ...(await runOf(c)), sessionId: null } as never)
  orcaRestarts(c, agent, true)
  elsewhere(c)
  await c.runs.stop('p1', 44, 'owner')
  assert.deepEqual([live(c).length, labels(gh, 44), said(gh, STOPPED)], [1, BLOCKED, 1])
  assert.match(bodies(gh, 44).at(-1)!, /Агента задачи остановить не удалось \(.+\): закройте его терминал/)
  untouched(c)
})

test('#163: the agent started again after the error reports before the round that follows the restart — the try is counted, a new error of it is the next one', async () => {
  const s = await atWork()
  await errorDue(s.c, s.agent)
  const stopped = s.c.o.cut((method) => method === 'agent.launch', true)
  void round(s.c, s.gh)
  await stopped
  const c = again(s.c, s.gh)
  c.clock.now += 1000
  const at = c.clock.now
  shows(c, live(c)[0], ['  ⎿  API Error: Connection error.'])
  await ended(c, live(c)[0], 'failure')
  const due = { kind: 'error', at, error: 'API Error: Connection error.', network: true, dueAt: at + 5 * MIN }
  assert.deepEqual([(await runOf(c)).errorTries, (await runOf(c)).stall], [1, due])
  await round(c, s.gh)
  assert.deepEqual([(await runOf(c)).errorTries, (await runOf(c)).stall, live(c).length], [1, due, 1])
})

test('#163: a tab that would not close at the restart is tried again by every round, also of a task that is stopped', async () => {
  const s = await atWork()
  const c = await cutIn(s.c, s.gh, CUTS[2], () => s.c.runs.stop('p1', 44, 'owner'))
  const [tab] = closingTabs(c)
  const call = c.o.orca.host.call.bind(c.o.orca.host)
  let refuse = true
  c.o.orca.host.call = (async (method: string, params: Record<string, unknown>) => {
    if (refuse && method === 'terminal.close' && params.terminalId === tab.id) throw Object.assign(new Error('Orca gave up waiting'), { code: 'timeout', retryable: true })
    return call(method as never, params as never)
  }) as typeof call
  await round(c, s.gh)
  assert.equal(tab.closed, false)
  refuse = false
  await round(c, s.gh)
  assert.equal(tab.closed, true)
})
