// The plugin does not lose its own agent (task #167; plugin/take.ts, plugin/deliver.ts), on the stand of
// plugin/fixtures/stand.ts. A message of the plugin — the branch to update, the work given back — goes to the same agent in
// the same chat, whatever Orca's window shows: typed there, or the terminal closed and the chat gone on with it; never a
// second agent beside it, never twice, never lost at a restart, and the 15 minutes of silence count anew after it. An
// agent whose chat Orca itself opened after a restart, its turn cut off, is told to go on, once for that start. The
// requests come from a hand-in the plugin gives back (files not committed); the one to update the branch is checked with a
// real git in plugin/deliver.test.ts. The issues, names, sessions and messages are invented.
import { assert, test } from 'orca/testing'
import { mainOf, type FakeAgent } from './fixtures/orca.ts'
import { ASSIGNMENT, MIN, PROJECT, bodies, closedAgents, closingTabs, computer, ended, labels, live, prompts, round, runOf, shows, working, works, type Computer } from './fixtures/stand.ts'
import type { FakeGitHub } from './fixtures/github.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED } from './queue.ts'
import { CONTINUE_MESSAGE, ERROR_MESSAGE, runKey } from './take.ts'
import { messageIn } from './waiting.ts'

const WORKING = [LABEL_QUEUED, LABEL_ACTIVE].sort()
const WAITING = [LABEL_QUEUED, LABEL_BLOCKED].sort()
const SEC = 1000
const HEAD = 'a'.repeat(40)
/** The beginning of the request the plugin gives the work back with. */
const REQUEST = 'Agent Queue plugin: your work at aaaaaaa goes back to you (1 of 3): '
const RETURNED = '🤖 Вернул задачу агенту (1 из 3)'
/** The workspace of another project, and where its tab may be moved to. */
const WINDOW = 'ws-docs'

type Scene = { gh: FakeGitHub; c: Computer; agent: FakeAgent }

/** The task #44 at work, another project in Orca's window. */
async function atWork(options: Parameters<typeof working>[0] = {}): Promise<Scene> {
  const s = await working(options)
  const at = (id: string, projectId: string, path: string) => ({ ...mainOf(projectId, path, id), id })
  s.c.o.mains.push(at('ws-other', 'p1', '/work/wt/other'), at(WINDOW, 'p3', '/work/docs'))
  s.c.o.focused = WINDOW
  return s
}

/** The plugin restarts: Orca, its workspaces and the storage stay. */
function plugin(c: Computer, gh: FakeGitHub): Computer {
  const { mains } = c.o
  const again = computer(gh, c.o, c.clock, c.asked)
  c.o.mains = mains
  return again
}

/** The agent writes its report about the head of its branch; a file of the task is not committed. */
async function reports(c: Computer, gh: FakeGitHub, head = HEAD, dirty = '?? notes.txt\n'): Promise<void> {
  const path = (await runOf(c)).path as string
  gh.git!.heads[path] = head
  gh.git!.pushed['agent/issue-44'] = head
  gh.git!.dirty[path] = dirty
  gh.files[`${path}/.git/agent-queue/report.json`] = JSON.stringify({ issue: 44, sha: head, points: [{ text: 'письмо уходит', met: true, evidence: 'тест' }] })
}

/** The work is handed in and comes back: the agent's turn ended 20 minutes ago, the plugin sees it only now. */
async function returned(s: Scene): Promise<void> {
  await reports(s.c, s.gh)
  shows(s.c, s.agent, ['⏺ Готово: отчёт записан.'])
  Object.assign(s.agent, { state: 'done', since: s.c.clock.now - 20 * MIN })
  await round(s.c, s.gh).catch(() => undefined)
}

/** Rounds of the worker, one every `step`, until `ms` from now. */
async function rounds(c: Computer, gh: FakeGitHub, ms: number, step = MIN): Promise<void> {
  const end = c.clock.now + ms
  while (c.clock.now < end) {
    c.clock.now = Math.min(end, c.clock.now + step)
    await round(c, gh)
  }
}

/** Everything the chat of a session got, whatever way: the prompts of its launches, then what was typed into it. */
const chat = (c: Computer, session: string) => [...(c.o.chats.get(session) ?? []), ...c.o.messages.map((m) => m.text)]
/** What of it is not the assignment, by name. */
const told = (c: Computer, session: string) =>
  chat(c, session)
    .filter((t) => t !== ASSIGNMENT)
    .map((t) => (t.startsWith(REQUEST) ? 'request' : t === CONTINUE_MESSAGE ? 'go on' : t === ERROR_MESSAGE ? 'error' : t))

/** One agent of the task anywhere in Orca: of this session, in its workspace; the window as it was, no tab left. */
function one(c: Computer, session: string | null, note?: string, window = WINDOW): void {
  assert.deepEqual(c.o.agents.filter((a) => !a.exited).map((a) => [a.workspaceId, session === null || a.sessionId === session]), [['ws-1', true]], note)
  assert.deepEqual([c.o.callsOf('workspace.open'), c.o.callsOf('terminal.focus'), c.o.settled()], [[], [], window], note)
  assert.deepEqual(closingTabs(c).filter((t) => !t.closed).length, 0, note)
}

/** The task is in progress and its owner was not called. */
function quiet(c: Computer, gh: FakeGitHub, note?: string): void {
  assert.deepEqual([labels(gh, 44), c.asked.count], [WORKING, 0], note)
}

/** Orca restarts while its window shows the task's workspace: it opens the agent's chat itself; its event, with
 *  `mainAgent` or without, or missed. */
async function reopened(c: Computer, gh: FakeGitHub, how: 'mainAgent' | 'plain' | 'missed' = 'mainAgent'): Promise<{ c: Computer; agent: FakeAgent }> {
  const [agent] = c.o.restart()
  const next = plugin(c, gh)
  c.clock.now += 2 * SEC
  if (how === 'mainAgent') await ended(next, agent, 'success')
  else if (how === 'plain') await next.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId as string, state: 'done' })
  return { c: next, agent }
}

// --- the test Orca ---------------------------------------------------------------------------------------------------

test('the test Orca lists an agent it started only a while later: the first look at the agents of the workspace does not have it, though its terminal is there', async () => {
  const { c, agent } = await atWork()
  const call = c.o.orca.host.call.bind(c.o.orca.host)
  const listed = async () => (await call('agents.list', { workspaceId: 'ws-1' })).agents.map((a) => a.terminalId)
  const { terminalId } = await call('agent.launch', { workspaceId: 'ws-1', agent: 'claude', prompt: 'Проба' })
  const terminals = (await call('terminal.list', { workspaceId: 'ws-1' })).terminals.map((t) => t.id)
  assert.deepEqual([await listed(), terminals.includes(terminalId)], [[agent.terminalId], true])
  assert.deepEqual(await listed(), [agent.terminalId, terminalId])
  // A slow one: more looks, or until its hooks report.
  c.o.listsAfter = 100
  const slow = (await call('agent.launch', { workspaceId: 'ws-1', agent: 'claude', prompt: 'Проба' })).terminalId
  for (let i = 0; i < 5; i++) assert.ok(!(await listed()).includes(slow))
  c.o.appear(slow)
  assert.ok((await listed()).includes(slow))
})

test('the test Orca opens after its restart the chat of the agent of the workspace its window shows, and of no other: the same session, a new terminal, «done», no new message, the end of the chat on its screen', async () => {
  const shown = await atWork()
  shows(shown.c, shown.agent, ['⏺ Пишу тест письма.'])
  shown.c.o.focused = 'ws-1'
  const [back, ...more] = shown.c.o.restart()
  assert.deepEqual([more.length, back.sessionId, back.state, back.workspaceId], [0, shown.agent.sessionId, 'done', 'ws-1'])
  assert.notEqual(back.terminalId, shown.agent.terminalId)
  assert.deepEqual([shown.c.o.screens.get(back.terminalId)?.[0], chat(shown.c, back.sessionId as string)], ['⏺ Пишу тест письма.', [ASSIGNMENT]])
  const hidden = await atWork()
  assert.deepEqual([hidden.c.o.restart(), hidden.c.o.agents], [[], []])
})

test('the end of a chat tells whether a message is in it: after the agent\'s last message before it, wrapped as the terminal wraps it; nothing of a chat on the screen is no answer', () => {
  const message = 'Agent Queue plugin: update the branch agent/issue-44 and write the report anew.'
  const typed = ['> Agent Queue plugin: update the branch ag', '  ent/issue-44 and write the report anew.']
  assert.equal(messageIn(['⏺ Готово.', '', ...typed], message, 'Готово.'), 'there')
  assert.equal(messageIn([...typed, '', '⏺ Обновил, отчёт записан.'], message, 'Обновил, отчёт записан.'), 'absent')
  assert.equal(messageIn(['⏺ Готово.'], message, null), 'absent')
  for (const lines of [null, [], ['', '$ claude --resume s-1', ' ✻ Welcome to Claude Code!']]) assert.equal(messageIn(lines, message, null), 'unseen')
})

// --- a request, another workspace in Orca's window ------------------------------------------------------------------

test('#167: the work goes back to the agent while Orca\'s window shows another project — the same agent gets the request in the same chat, its former tab closed, the window not switched; «Ждёт тебя» does not come', async () => {
  const s = await atWork()
  const session = s.agent.sessionId as string
  await returned(s)
  const { c, gh } = s
  assert.ok(bodies(gh, 44).at(-1)!.startsWith(RETURNED))
  one(c, session)
  assert.deepEqual([told(c, session), closedAgents(c), live(c)[0].terminalId === s.agent.terminalId], [['request'], [s.agent.terminalId], false])
  assert.ok(!String(prompts(c)[0]).includes(ASSIGNMENT), 'the chat goes on: no assignment again')
  // The rounds while Orca does not list it yet, and after: nothing more is started, its owner not called.
  await rounds(c, gh, 21 * SEC, 7 * SEC)
  await rounds(c, gh, 10 * MIN)
  one(c, session)
  assert.deepEqual([told(c, session), prompts(c).length], [['request'], 1])
  const run = await runOf(c)
  assert.deepEqual([run.terminalId, run.sessionId, run.untold ?? null, run.given ?? null], [live(c)[0].terminalId, session, null, null])
  quiet(c, gh)
})

for (const slow of [false, true]) {
  test(`#167: after a request the 15 minutes of silence start anew${slow ? ', also for an agent that starts for 40 seconds' : ''} — the end of the turn before it counts for nothing`, async () => {
    const s = await atWork()
    const { c, gh } = s
    if (slow) c.o.listsAfter = 100
    await returned(s)
    const asked = c.clock.now
    const session = s.agent.sessionId as string
    if (slow) {
      await rounds(c, gh, 40 * SEC, 10 * SEC)
      c.o.appear(live(c)[0].terminalId)
    } else await round(c, gh)
    // It opened its chat and never began a turn.
    Object.assign(live(c)[0], { state: 'done', since: asked + 1 * SEC })
    c.clock.now = asked + MIN
    await round(c, gh)
    await rounds(c, gh, 14 * MIN - SEC)
    one(c, session)
    quiet(c, gh)
    assert.deepEqual(told(c, session), ['request'])
    c.clock.now = asked + 15 * MIN + SEC
    await round(c, gh)
    assert.deepEqual([labels(gh, 44), (await runOf(c)).question?.why, c.asked.count], [WAITING, 'idle', 1])
  })
}

test('#167: the agent\'s workspace is the one in Orca\'s window — its own, or the one its tab was moved to: the request is typed into its chat, the tab stays; 15 minutes from the request without a turn — «Ждёт тебя»', async () => {
  for (const place of ['ws-1', 'ws-other']) {
    const s = await atWork()
    const { c, gh } = s
    if (place !== 'ws-1') c.o.moveTab(s.agent.terminalId, place)
    c.o.focused = place
    c.o.worksOnAnswer = false
    await returned(s)
    const asked = c.clock.now
    assert.deepEqual([told(c, s.agent.sessionId as string), prompts(c), closedAgents(c)], [['request'], [], []], place)
    assert.deepEqual(c.o.agents.map((a) => [a.terminalId, a.workspaceId]), [[s.agent.terminalId, place]], place)
    await rounds(c, gh, 15 * MIN - SEC)
    quiet(c, gh, place)
    c.clock.now = asked + 15 * MIN
    await round(c, gh)
    assert.deepEqual([labels(gh, 44), (await runOf(c)).question?.why, told(c, s.agent.sessionId as string)], [WAITING, 'idle', ['request']], place)
  }
})

test('#167: after the request, or after «go on», the agent worked for 10 minutes and ended its turn without its report — «Ждёт тебя» 15 minutes after the end of that turn, not 5', async () => {
  for (const what of ['request', 'go on'] as const) {
    const s = await atWork()
    let { c } = s
    const { gh } = s
    if (what === 'request') await returned(s)
    else {
      c.o.focused = 'ws-1'
      c = (await reopened(c, gh)).c
      await rounds(c, gh, 2 * MIN)
    }
    assert.deepEqual(told(c, s.agent.sessionId as string), [what])
    c.clock.now += 5 * SEC
    await works(c, live(c)[0])
    await rounds(c, gh, 10 * MIN)
    await ended(c, live(c)[0], 'success')
    const end = c.clock.now
    await rounds(c, gh, 15 * MIN - SEC)
    quiet(c, gh, what)
    c.clock.now = end + 15 * MIN
    await round(c, gh)
    assert.deepEqual([labels(gh, 44), (await runOf(c)).question?.why, told(c, s.agent.sessionId as string)], [WAITING, 'idle', [what]], what)
  }
})

test('#167: an agent that ended its turn without a report and is silent for 15 minutes goes to «Ждёт тебя» as before, nothing written to it', async () => {
  const { c, gh, agent } = await atWork()
  shows(c, agent, ['⏺ Готово.'])
  await ended(c, agent, 'success')
  await rounds(c, gh, 15 * MIN - SEC)
  quiet(c, gh)
  await rounds(c, gh, SEC)
  assert.deepEqual([labels(gh, 44), (await runOf(c)).question?.why, told(c, agent.sessionId as string), prompts(c)], [WAITING, 'idle', [], []])
})

test('#167: the agent the plugin started with the request is in Orca\'s list only 90 seconds later — the plugin waits for it: its terminal stays, no second one, the same chat; the request there once', async () => {
  const s = await atWork()
  const { c, gh } = s
  const session = s.agent.sessionId as string
  c.o.listsAfter = 1000
  await returned(s)
  const started = live(c)[0]
  await rounds(c, gh, 90 * SEC, 15 * SEC)
  assert.deepEqual([prompts(c).length, closedAgents(c), live(c).map((a) => a.terminalId)], [1, [s.agent.terminalId], [started.terminalId]])
  c.o.appear(started.terminalId)
  await works(c, started)
  await rounds(c, gh, 10 * MIN)
  one(c, session)
  assert.deepEqual([told(c, session), prompts(c).length, (await runOf(c)).terminalId], [['request'], 1, started.terminalId])
  quiet(c, gh)
})

test('#167: an agent that cannot go on in its chat — not Claude, its session not known, or its session did not go on in two minutes — is closed first, then started anew with its assignment and the same request: one agent in the workspace', async () => {
  for (const why of ['codex', 'no session', 'lost session', 'slow and never there'] as const) {
    const s = await atWork(why === 'codex' ? { agent: 'codex' } : {})
    const { c, gh } = s
    if (why === 'no session') {
      s.agent.sessionId = null
      await c.o.orca.storage.set(runKey('p1', 44), { ...(await runOf(c)), sessionId: null } as never)
    }
    if (why === 'lost session') c.o.lostSessions.add(s.agent.sessionId as string)
    if (why === 'slow and never there') c.o.listsAfter = 1000
    await returned(s)
    assert.ok(closedAgents(c).includes(s.agent.terminalId), why)
    if (why === 'lost session' || why === 'slow and never there') {
      const first = c.o.agents[0].terminalId
      await rounds(c, gh, 2 * MIN - SEC, 20 * SEC)
      assert.deepEqual([prompts(c).length, c.o.agents.map((a) => a.terminalId)], [1, [first]], why)
      c.o.listsAfter = 1
      await rounds(c, gh, SEC)
      assert.ok(closedAgents(c).includes(first), why)
    }
    const last = String(prompts(c).at(-1))
    assert.ok(last.startsWith(REQUEST) && last.endsWith(ASSIGNMENT), `${why}: ${last}`)
    await rounds(c, gh, 5 * MIN)
    one(c, null, why)
    assert.deepEqual([c.o.agents.length, prompts(c).length, (await runOf(c)).untold ?? null], [1, why === 'codex' || why === 'no session' ? 1 : 2, null], why)
    quiet(c, gh, why)
  }
})

// --- the terminal does not close --------------------------------------------------------------------------------------

test('#167: the former terminal does not close, or Orca does not say where the agent is — no second agent, the request kept; the next check that can gives it, once', async () => {
  for (const why of ['open', 'silent', 'unnamed'] as const) {
    const s = await atWork()
    const { c, gh } = s
    const session = s.agent.sessionId as string
    if (why === 'open') c.o.outcome = (line) => (line.includes('orca terminal close') ? 'fail' : 'pass')
    if (why === 'unnamed') s.agent.unnamed = true
    if (why === 'silent') {
      // The hand-in is taken by the event: only then Orca stops telling of the agents.
      await reports(c, gh)
      c.o.silentAgents.add('ws-1')
      await ended(c, s.agent, 'success')
    } else await returned(s)
    await rounds(c, gh, 3 * MIN).catch(() => undefined)
    assert.deepEqual([prompts(c), told(c, session), c.o.agents.map((a) => a.terminalId)], [[], [], [s.agent.terminalId]], why)
    assert.ok((await runOf(c)).untold?.startsWith(REQUEST), why)
    quiet(c, gh, why)
    c.o.outcome = () => 'pass'
    c.o.silentAgents.clear()
    s.agent.unnamed = false
    await rounds(c, gh, 5 * MIN)
    one(c, session, why)
    assert.deepEqual([told(c, session), bodies(gh, 44).filter((b) => b.startsWith(RETURNED)).length], [['request'], 1], why)
    quiet(c, gh, why)
  }
})

test('#167: the session did not go on and the terminal of that launch does not close (Orca restarted since: it is the plugin\'s no more) — nothing is started beside it until it closes', async () => {
  for (const what of ['request', 'go on'] as const) {
    const s = await atWork()
    const { c, gh } = s
    c.o.lostSessions.add(s.agent.sessionId as string)
    if (what === 'request') await returned(s)
    else {
      c.o.stopAgent(s.agent.terminalId)
      await rounds(c, gh, MIN, 30 * SEC)
    }
    assert.equal(prompts(c).length, 1, what)
    c.o.own.clear()
    c.o.outcome = (line) => (line.includes('orca terminal close') ? 'fail' : 'pass')
    await rounds(c, gh, 6 * MIN)
    assert.deepEqual([prompts(c).length, c.o.agents.length], [1, 1], what)
    c.o.outcome = () => 'pass'
    await rounds(c, gh, MIN)
    assert.deepEqual([prompts(c).length, live(c).length, c.o.agents.length], [2, 1, 1], what)
    assert.ok(String(prompts(c)[1]).startsWith(what === 'request' ? REQUEST : CONTINUE_MESSAGE) && String(prompts(c)[1]).endsWith(ASSIGNMENT), what)
  }
})

test('#167: Orca does not list the agent right now — nothing is started at once; it goes on as an agent gone, after two checks 30 seconds apart, with the request instead of the message to go on', async () => {
  const s = await atWork()
  const { c, gh } = s
  await reports(c, gh)
  shows(c, s.agent, ['⏺ Готово.'])
  s.agent.late = 1000
  await c.runs.status({ workspaceId: 'ws-1', terminalId: s.agent.terminalId, sessionId: s.agent.sessionId as string, state: 'done' })
  assert.deepEqual([prompts(c), (await runOf(c)).untold?.startsWith(REQUEST)], [[], true])
  await round(c, gh)
  c.clock.now += 30 * SEC - 1
  await round(c, gh)
  assert.deepEqual(prompts(c), [])
  c.clock.now += 1
  await round(c, gh)
  one(c, s.agent.sessionId)
  assert.deepEqual([told(c, s.agent.sessionId as string), closedAgents(c).includes(s.agent.terminalId)], [['request'], true])
})

// --- a restart in the middle -----------------------------------------------------------------------------------------

/** Where the plugin stops while it gives the work back: before the comment is in the issue, before Orca starts the agent,
 *  and after, its answer not come; and the same for the text typed into the chat. */
const STOPS = {
  'the comment on the return': (c: Computer, gh: FakeGitHub) => {
    const { run } = gh.sys
    let stopped!: () => void
    const stop = new Promise<void>((resolve) => void (stopped = resolve))
    gh.sys.run = ((cmd, args, options) => {
      if (args[0] !== 'issue' || args[1] !== 'comment') return run.call(gh.sys, cmd, args, options)
      gh.sys.run = run
      stopped()
      return new Promise(() => undefined)
    }) as typeof run
    return stop
  },
  'before the launch': (c: Computer) => c.o.cut((method) => method === 'agent.launch', false),
  'after the launch': (c: Computer) => c.o.cut((method) => method === 'agent.launch', true),
  'before the text is typed': (c: Computer) => c.o.cut((method) => method === 'terminal.sendText', false),
  'after the text is typed': (c: Computer) => c.o.cut((method) => method === 'terminal.sendText', true)
} as const
type Stop = keyof typeof STOPS
const typedAt = (stop: Stop) => stop.endsWith('typed')

/** The plugin got to where it stops; it never does — this test fails, not the whole file with it. */
async function reached(stopped: Promise<void>): Promise<void> {
  let timer: ReturnType<typeof setTimeout> | undefined
  const never = new Promise<void>((_, reject) => void (timer = setTimeout(() => reject(new Error('the plugin never got there')), 2000)))
  await Promise.race([stopped, never]).finally(() => clearTimeout(timer))
}

/** The work is given back and the plugin stops there. */
async function stoppedAt(stop: Stop, window = typedAt(stop) ? 'ws-1' : WINDOW): Promise<Scene> {
  const s = await atWork()
  s.c.o.focused = window
  await reports(s.c, s.gh)
  shows(s.c, s.agent, ['⏺ Готово: отчёт записан.'])
  const stopped = STOPS[stop](s.c, s.gh)
  void ended(s.c, s.agent, 'success')
  await reached(stopped)
  return s
}

for (const stop of Object.keys(STOPS) as Stop[]) {
  test(`#167: the plugin restarts in the middle of the request — ${stop} —: one agent, the request in its chat once, never «go on» in its place`, async () => {
    const s = await stoppedAt(stop)
    const { gh } = s
    const session = s.agent.sessionId as string
    const c = plugin(s.c, gh)
    await rounds(c, gh, 6 * MIN, 30 * SEC)
    one(c, session, stop, typedAt(stop) ? 'ws-1' : WINDOW)
    assert.deepEqual([told(c, session), (await runOf(c)).untold ?? null], [['request'], null], stop)
    quiet(c, gh, stop)
  })

  test(`#167: Orca restarts in the middle of the request — ${stop} —, its window on the task's workspace or on another: one agent, the request in its chat once; nothing of the chat on the screen gives no second one`, async () => {
    for (const window of ['ws-1', WINDOW]) {
      for (const screen of ['printed', 'empty'] as const) {
        const note = `${window}, ${screen}`
        const s = await stoppedAt(stop, typedAt(stop) ? 'ws-1' : WINDOW)
        const { gh } = s
        const session = s.agent.sessionId as string
        const got = told(s.c, session).length > 0
        s.c.o.focused = window
        s.c.o.restart()
        const c = plugin(s.c, gh)
        // Not in the window: Orca opens no chat — the plugin opens it itself, with no message, to see what is in it.
        for (let k = 0; k < 16; k++) {
          if (screen === 'empty') for (const a of c.o.agents) if (a.state === 'done') c.o.screens.set(a.terminalId, [])
          await rounds(c, gh, 30 * SEC)
        }
        one(c, session, note, window)
        // The request it has: its turn was cut off by the restart, so it is told to go on. One nobody gave it is given —
        // unless nothing of its chat is on the screen: then it is only told to go on, never the request a second time.
        const tried = stop !== 'the comment on the return'
        const lost = !got && screen === 'empty' && tried
        assert.deepEqual(told(c, session).sort(), lost ? ['go on'] : got ? ['go on', 'request'] : ['request'], note)
        quiet(c, gh, note)
      }
    }
  })
}

test('#167: the chat opened to see whether the request is in it — its owner writes there first: the request stays for the end of that turn; that chat never opens — anew with the assignment and the request, after two minutes', async () => {
  for (const then of ['a person wrote', 'never opens'] as const) {
    const s = await stoppedAt('before the launch')
    const { gh } = s
    const session = s.agent.sessionId as string
    s.c.o.restart()
    const c = plugin(s.c, gh)
    // The launch the plugin stopped at: asked, never made.
    const asked = prompts(c).length
    if (then === 'never opens') c.o.listsAfter = 1000
    for (let k = 0; k < 10 && c.o.callsOf('agent.resume').length === 0; k++) await rounds(c, gh, 30 * SEC)
    assert.equal(c.o.callsOf('agent.resume').length, 1, then)
    assert.deepEqual([prompts(c).length, live(c).length, told(c, session)], [asked, 1, []], then)
    if (then === 'a person wrote') {
      shows(c, live(c)[0], ['⏺ Готово: отчёт записан.', '', '> Проверь ещё тему письма.'])
      await works(c, live(c)[0])
      await rounds(c, gh, 3 * MIN)
      assert.deepEqual([told(c, session), prompts(c).length], [[], asked], then)
      assert.ok((await runOf(c)).untold?.startsWith(REQUEST), then)
      await ended(c, live(c)[0], 'success')
      await rounds(c, gh, 5 * MIN)
      one(c, session, then)
      assert.deepEqual(told(c, session), ['request'], then)
    } else {
      const opened = live(c)[0].terminalId
      await rounds(c, gh, 2 * MIN - SEC, 30 * SEC)
      assert.deepEqual([prompts(c).length, live(c).map((a) => a.terminalId)], [asked, [opened]], then)
      c.o.listsAfter = 1
      await rounds(c, gh, 5 * MIN)
      one(c, null, then)
      assert.deepEqual([prompts(c).length, closedAgents(c).includes(opened), c.o.callsOf('agent.resume').length], [asked + 1, true, 1], then)
      assert.ok(String(prompts(c).at(-1)).startsWith(REQUEST) && String(prompts(c).at(-1)).endsWith(ASSIGNMENT), then)
    }
    quiet(c, gh, then)
  }
})

test('#167: while it is not confirmed that the former terminal is closed nobody is started, also after a restart in the middle of the closing', async () => {
  const s = await atWork()
  const { gh } = s
  await reports(s.c, gh)
  s.c.o.outcome = (line) => (line.includes('orca terminal close') ? null : 'pass')
  const stopped = s.c.o.cut((method, p) => method === 'terminal.read' && closingTabs(s.c).some((t) => t.id === p.terminalId))
  void ended(s.c, s.agent, 'success')
  await reached(stopped)
  const c = plugin(s.c, gh)
  c.waiting.each = (ms) => void (c.clock.now += ms)
  await rounds(c, gh, 3 * MIN)
  assert.deepEqual([prompts(c), c.o.agents.map((a) => a.terminalId)], [[], [s.agent.terminalId]])
  c.o.outcome = () => 'pass'
  await rounds(c, gh, 4 * MIN)
  one(c, s.agent.sessionId)
  assert.deepEqual(told(c, s.agent.sessionId as string), ['request'])
})

test('#167: Orca did not answer whether the chat took the text — the end of the chat tells: there — once; not there — given again; the agent works on what a person wrote meanwhile — after that turn', async () => {
  for (const then of ['taken', 'not taken', 'a person wrote'] as const) {
    const s = await atWork()
    const { c, gh } = s
    const session = s.agent.sessionId as string
    c.o.focused = 'ws-1'
    const call = c.o.orca.host.call.bind(c.o.orca.host)
    let lost = false
    c.o.orca.host.call = (async (method: string, params: Record<string, unknown>) => {
      if (method !== 'terminal.sendText' || lost) return call(method as never, params as never)
      lost = true
      if (then === 'taken') await call(method as never, params as never)
      throw Object.assign(new Error('Orca gave up waiting'), { code: 'timeout', retryable: true })
    }) as typeof call
    await returned(s)
    if (then === 'a person wrote') {
      shows(c, s.agent, ['⏺ Готово: отчёт записан.', '', '> Проверь ещё тему письма.'])
      await works(c, s.agent)
      await rounds(c, gh, 3 * MIN)
      assert.deepEqual(told(c, session), [], then)
      shows(c, s.agent, ['⏺ Готово: отчёт записан.', '', '> Проверь ещё тему письма.', '', '⏺ Тема верная.'])
      await ended(c, s.agent, 'success')
    }
    await rounds(c, gh, 5 * MIN)
    assert.deepEqual([told(c, session), prompts(c), c.o.agents.map((a) => a.terminalId)], [['request'], [], [s.agent.terminalId]], then)
    quiet(c, gh, then)
  }
})

// --- a person's turn meanwhile ---------------------------------------------------------------------------------------

test('#167: the plugin is about to give the work back while the agent works on what its owner wrote, its tab not in the window — the turn is not cut; the request goes once after its end, also when the plugin restarts in the middle of it', async () => {
  for (const restarts of [false, true]) {
    const s = await atWork()
    const { gh } = s
    let { c } = s
    const session = s.agent.sessionId as string
    // The comment holds the return up, and the owner writes to the agent meanwhile.
    await reports(c, gh)
    gh.failNext('issue comment', 1)
    await ended(c, s.agent, 'success').catch(() => undefined)
    assert.ok((await runOf(c)).untold?.startsWith(REQUEST), 'kept before the issue is told')
    await works(c, s.agent)
    await rounds(c, gh, 4 * MIN)
    if (restarts) c = plugin(c, gh)
    await rounds(c, gh, 4 * MIN)
    assert.deepEqual([prompts(c), told(c, session), closedAgents(c), live(c).map((a) => a.terminalId)], [[], [], [], [s.agent.terminalId]], String(restarts))
    await ended(c, s.agent, 'success')
    await rounds(c, gh, 5 * MIN)
    one(c, session)
    assert.deepEqual([told(c, session), prompts(c).length], [['request'], 1], String(restarts))
    quiet(c, gh)
  }
})

test('#167: the agent asks its owner something in the middle of such a turn when the plugin gives the work back — its terminal with the question is not closed: «Ждёт тебя» with that question, and the request goes once after its answer and the end of that turn', async () => {
  const s = await atWork()
  const { c, gh } = s
  const session = s.agent.sessionId as string
  await reports(c, gh)
  // While the plugin writes the comment on the return, the owner's message is under way and the agent asks.
  const { run } = gh.sys
  gh.sys.run = ((cmd, args, options) => {
    if (args[0] === 'issue' && args[1] === 'comment' && s.agent.state === 'done') c.o.ask(s.agent.terminalId, ['Проверить и тему письма?'])
    return run.call(gh.sys, cmd, args, options)
  }) as typeof run
  await ended(c, s.agent, 'success')
  assert.deepEqual([prompts(c), told(c, session), closedAgents(c), live(c).map((a) => a.terminalId)], [[], [], [], [s.agent.terminalId]])
  await round(c, gh)
  assert.deepEqual([labels(gh, 44), (await runOf(c)).question?.text, closedAgents(c)], [WAITING, 'Проверить и тему письма?', []])
  // Answered in its chat: it works on, then ends that turn.
  await works(c, s.agent)
  await rounds(c, gh, 2 * MIN)
  assert.deepEqual([labels(gh, 44), told(c, session), closedAgents(c)], [WORKING, [], []])
  await ended(c, s.agent, 'success')
  await rounds(c, gh, 5 * MIN)
  one(c, session)
  assert.deepEqual([told(c, session), labels(gh, 44)], [['request'], WORKING])
})

test('#167: the agent handed its work in anew in that turn — the request is dropped', async () => {
  const s = await atWork()
  const { c, gh } = s
  await reports(c, gh)
  gh.failNext('issue comment', 1)
  await ended(c, s.agent, 'success').catch(() => undefined)
  await works(c, s.agent)
  await round(c, gh)
  await reports(c, gh, 'b'.repeat(40), '')
  await ended(c, s.agent, 'success')
  const run = await runOf(c)
  assert.deepEqual([run.state, run.tests?.sha, run.untold ?? null, told(c, s.agent.sessionId as string), prompts(c)], ['testing', 'b'.repeat(40), null, [], []])
})

// --- Orca opened the agent's chat itself -----------------------------------------------------------------------------

for (const how of ['mainAgent', 'plain', 'missed'] as const) {
  test(`#167: the computer is on again and Orca opened the chat of the agent whose turn was cut off (its event: ${how}) — within two minutes the plugin writes «go on» into it, once; the task in progress, no «Ждёт тебя»`, async () => {
    const s = await atWork()
    const { gh } = s
    const session = s.agent.sessionId as string
    shows(s.c, s.agent, ['⏺ Пишу тест письма.'])
    s.c.o.focused = 'ws-1'
    s.c.clock.now += 9 * 60 * MIN
    const from = s.c.clock.now
    const { c, agent } = await reopened(s.c, gh, how)
    c.clock.now = from + 5 * SEC
    await round(c, gh)
    assert.deepEqual([told(c, session), (await runOf(c)).stall ?? null], [[], null])
    await rounds(c, gh, MIN)
    assert.ok(c.clock.now - from <= 2 * MIN)
    assert.deepEqual([told(c, session), c.o.messages.map((m) => m.terminalId), prompts(c)], [['go on'], [agent.terminalId], []])
    await rounds(c, gh, 20 * MIN)
    one(c, session, how, 'ws-1')
    assert.deepEqual(told(c, session), ['go on'])
    quiet(c, gh)
  })
}

test('#167: Orca opened the chat, and by the second check the window shows another project — the same chat goes on in a new tab, the opened one closed', async () => {
  const s = await atWork()
  const { gh } = s
  s.c.o.focused = 'ws-1'
  const { c, agent } = await reopened(s.c, gh)
  c.o.focused = WINDOW
  await round(c, gh)
  await rounds(c, gh, MIN)
  one(c, s.agent.sessionId)
  assert.deepEqual([told(c, s.agent.sessionId as string), closedAgents(c)], [['go on'], [agent.terminalId]])
  await rounds(c, gh, 10 * MIN)
  assert.deepEqual([told(c, s.agent.sessionId as string), prompts(c).length], [['go on'], 1])
  quiet(c, gh)
})

test('#167: the background command of the agent went on when Orca restarted — its chat opened by Orca is told to go on too', async () => {
  const s = await atWork()
  await ended(s.c, s.agent, 'success', { command: true })
  s.c.clock.now += 20 * MIN
  s.c.o.focused = 'ws-1'
  const { c } = await reopened(s.c, s.gh)
  await round(c, s.gh)
  await rounds(c, s.gh, MIN)
  assert.deepEqual(told(c, s.agent.sessionId as string), ['go on'])
  quiet(c, s.gh)
})

test('#167: nothing is written to an agent that works after the restart by itself or on what its owner wrote — also not after that turn', async () => {
  for (const seen of ['by its event', 'by a round'] as const) {
    const s = await atWork()
    const { gh } = s
    s.c.o.focused = 'ws-1'
    const { c, agent } = await reopened(s.c, gh)
    await round(c, gh)
    c.clock.now += 20 * SEC
    if (seen === 'by its event') await works(c, agent)
    else {
      agent.state = 'working'
      await round(c, gh)
    }
    await rounds(c, gh, 5 * MIN)
    await ended(c, agent, 'success')
    const end = c.clock.now
    await rounds(c, gh, 15 * MIN - SEC)
    assert.deepEqual([told(c, s.agent.sessionId as string), prompts(c), closedAgents(c)], [[], [], []], seen)
    quiet(c, gh, seen)
    // That turn ended without its report: the 15 minutes as ever.
    c.clock.now = end + 15 * MIN
    await round(c, gh)
    assert.deepEqual([labels(gh, 44), told(c, s.agent.sessionId as string)], [WAITING, []], seen)
  }
})

test('#167: nothing is written after the restart when the work is handed in, when the task waits for its owner, or when its owner interrupted the turn', async () => {
  for (const why of ['handed in', 'report ready', 'waits', 'interrupted'] as const) {
    const s = await atWork()
    const { gh } = s
    const session = s.agent.sessionId as string
    s.c.o.focused = 'ws-1'
    if (why === 'handed in') {
      s.c.o.outcome = () => null // the full tests go on
      await reports(s.c, gh, HEAD, '')
      await ended(s.c, s.agent, 'success')
      assert.equal((await runOf(s.c)).state, 'testing')
    } else if (why === 'report ready') {
      s.c.o.outcome = () => null
      await reports(s.c, gh, HEAD, '')
    }
    else if (why === 'waits') {
      s.c.o.ask(s.agent.terminalId, ['Какой адрес отправителя писать?'])
      await round(s.c, gh)
      assert.equal((await runOf(s.c)).state, 'waiting')
    } else await ended(s.c, s.agent, 'interruption')
    const { c } = await reopened(s.c, gh, why === 'interrupted' ? 'missed' : 'mainAgent')
    await rounds(c, gh, 5 * MIN, 30 * SEC)
    assert.deepEqual([told(c, session), prompts(c), c.o.callsOf('agent.resume')], [[], [], []], why)
    assert.deepEqual(labels(gh, 44), why === 'waits' ? WAITING : WORKING, why)
    if (why === 'report ready') assert.equal((await runOf(c)).state, 'testing', 'its report is handed in')
  }
})

test('#167: the plugin saw the end of the turn before the computer went off — no «go on»: the 15 minutes from that end, as before', async () => {
  const s = await atWork()
  const { gh } = s
  s.c.o.focused = 'ws-1'
  await ended(s.c, s.agent, 'success')
  const end = s.c.clock.now
  await rounds(s.c, gh, 5 * MIN)
  const { c } = await reopened(s.c, gh)
  await rounds(c, gh, end + 15 * MIN - SEC - c.clock.now)
  assert.deepEqual(told(c, s.agent.sessionId as string), [])
  quiet(c, gh)
  c.clock.now = end + 15 * MIN
  await round(c, gh)
  assert.deepEqual([labels(gh, 44), (await runOf(c)).question?.why, told(c, s.agent.sessionId as string)], [WAITING, 'idle', []])
})

test('#167: only the plugin restarted, the agent alive in the same terminal — no «go on»: the 15 minutes as before', async () => {
  for (const missed of [false, true]) {
    const s = await atWork()
    const { gh, agent } = s
    s.c.o.focused = 'ws-1'
    const c = plugin(s.c, gh)
    // Its turn ended while the plugin was down, or right after.
    if (missed) Object.assign(agent, { state: 'done', since: c.clock.now })
    else await ended(c, agent, 'success')
    const end = c.clock.now
    await rounds(c, gh, 15 * MIN - SEC)
    assert.deepEqual([told(c, agent.sessionId as string), prompts(c)], [[], []], String(missed))
    quiet(c, gh, String(missed))
    c.clock.now = end + 15 * MIN
    await round(c, gh)
    assert.deepEqual([labels(gh, 44), (await runOf(c)).question?.why], [WAITING, 'idle'], String(missed))
  }
})

test('#167: the chat Orca opened ends with an error of the turn — the tries after an error (#142), not «go on»', async () => {
  const s = await atWork()
  const { gh } = s
  shows(s.c, s.agent, ['⏺ Пишу тест.', '  ⎿  API Error: Connection error.'])
  s.c.o.focused = 'ws-1'
  const { c } = await reopened(s.c, gh)
  await round(c, gh)
  assert.equal((await runOf(c)).stall?.kind, 'error')
  await rounds(c, gh, 5 * MIN)
  assert.deepEqual([told(c, s.agent.sessionId as string), (await runOf(c)).errorTries], [['error'], 1])
  quiet(c, gh)
})

test('#167: Orca started once more and the turn was cut off again — «go on» once more, one for each start; a restart in the middle of «go on» gives no second one', async () => {
  const s = await atWork()
  const { gh } = s
  const session = s.agent.sessionId as string
  s.c.o.focused = 'ws-1'
  let { c } = await reopened(s.c, gh)
  await round(c, gh)
  await rounds(c, gh, MIN)
  await works(c, live(c)[0])
  await rounds(c, gh, 10 * MIN)
  assert.deepEqual(told(c, session), ['go on'])
  c = (await reopened(c, gh)).c
  await round(c, gh)
  await rounds(c, gh, 10 * MIN)
  assert.deepEqual(told(c, session), ['go on', 'go on'])
  quiet(c, gh)
  for (const made of [true, false]) {
    for (const window of ['ws-1', WINDOW]) {
      const note = `${made} ${window}`
      const t = await atWork()
      t.c.o.focused = 'ws-1'
      const first = (await reopened(t.c, t.gh)).c
      await round(first, t.gh)
      first.o.focused = window
      first.clock.now += MIN
      const stopped = first.o.cut((method) => method === (window === 'ws-1' ? 'terminal.sendText' : 'agent.launch'), made)
      void round(first, t.gh)
      await reached(stopped)
      const next = plugin(first, t.gh)
      await rounds(next, t.gh, 6 * MIN, 30 * SEC)
      one(next, t.agent.sessionId, note, window)
      assert.deepEqual(told(next, t.agent.sessionId as string), ['go on'], note)
      quiet(next, t.gh, note)
    }
  }
})

test('#167: Orca restarted before the plugin gave «go on» a first time — one, for the last start; the workspace not in the window then — the plugin goes on with the agent itself (#117)', async () => {
  for (const window of ['ws-1', WINDOW]) {
    const s = await atWork()
    const { gh } = s
    s.c.o.focused = 'ws-1'
    let { c } = await reopened(s.c, gh)
    await round(c, gh)
    c.o.focused = window
    if (window === 'ws-1') c = (await reopened(c, gh)).c
    else {
      c.o.restart()
      c = plugin(c, gh)
    }
    await rounds(c, gh, 5 * MIN, 30 * SEC)
    one(c, s.agent.sessionId, window, window)
    assert.deepEqual(told(c, s.agent.sessionId as string), ['go on'], window)
    quiet(c, gh, window)
  }
})

test('#167: a record of 0.3.22 with a message kept for the agent — given as before, once', async () => {
  const s = await atWork()
  const { c, gh } = s
  await ended(c, s.agent, 'success')
  const { askedAt: _, given: __, standing: ___, launchedAt: ____, ...old } = await runOf(c)
  await c.o.orca.storage.set(runKey(PROJECT.id, 44), { ...old, untold: `${REQUEST}files not committed.` } as never)
  await rounds(c, gh, 5 * MIN)
  one(c, s.agent.sessionId)
  assert.deepEqual(told(c, s.agent.sessionId as string), ['request'])
  quiet(c, gh)
})
