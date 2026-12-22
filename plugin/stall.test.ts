// `orca plugin test`: an agent that stands while its task is in progress (task #142). Its turn ended with an error and
// no fresh report: the task stays «в работе», its step says when and why, and the plugin goes on with the same chat by
// itself — the message in the prompt of its own launch, the session continued by the hook, so also when the task's
// workspace is not open in Orca's window; the terminal of the agent that stopped is closed first (shown first when Orca
// refuses), one agent of the task. Tries 1, 5 and 15 minutes after the error, only in a round (after a read of the queue
// from GitHub: no internet, no try spent); a turn without an error starts the count anew; the third try that fails gives
// the task to its owner. A restart of Orca keeps the stop: no try before it is due, then exactly one. Its background
// command over an hour after the end of its turn, or its turn over without its report for 15 minutes: «Ждёт тебя», once
// per stop — the plugin never restarts the agent or stops the command; the agent's own work takes the task back. An
// interrupted turn (Esc) or «Остановить» — nothing goes on by itself; the tasks of another computer are not touched.
//
// GitHub, git and Orca are stand-ins (plugin/fixtures/github.ts, plugin/fixtures/orca.ts): Orca's events carry its
// `mainAgent` as the event `agent.status.changed` does; the issues, names, sessions, errors and messages are invented.
import { assert, test } from 'orca/testing'
import { join } from 'node:path'
import { configOf, fakeGit, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { fakeOrca, type FakeAgent, type FakeOrca } from './fixtures/orca.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED, groupQueue, mayTakeNew, type GhIssue } from './queue.ts'
import { ERROR_MESSAGE, LIMITS, Runs, STALLS, stallText, type Run } from './take.ts'
import { ERROR_MAX, STALL_OPENINGS, errorOf, networkError, stallOf } from './waiting.ts'

const Q = LABEL_QUEUED
const A = LABEL_ACTIVE
const B = LABEL_BLOCKED
const MAIN = '/work/my-shop'
const PROJECT = { id: 'p1', name: 'my-shop', path: MAIN }
const NOW = Date.parse('2026-12-20T09:00:00Z')
const MIN = 60_000

/** The message to an agent an error stopped (task #142), word for word. */
const MESSAGE =
  "Agent Queue plugin: an error cut off your previous turn. Go on with the task from where you stopped. If you were waiting for a person's answer, ask again and wait. When the work is ready, write the self-check report about the head of the branch and end your turn."
const ASSIGNMENT = `Ты агент задачи #44 очереди этого проекта (плагин Agent Queue). Прочитай файл ${join(MAIN, '.git', 'agent-queue', 'issue-44', 'task.md')} и сделай задачу, как он говорит: это всё твоё задание.`
/** The input box under an agent's last message, as its terminal draws it. */
const INPUT = [`╭${'─'.repeat(42)}╮`, '│ >                                        │', `╰${'─'.repeat(42)}╯`]
const CONNECTION = 'API Error: Connection error.'

function github(issues: GhIssue[]): FakeGitHub {
  const config = configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: null } })
  const gh = fakeGitHub({ files: { [`${MAIN}/.agent-queue/config.json`]: config } })
  gh.git = fakeGit({ [MAIN]: config })
  gh.issues = issues
  return gh
}

type Computer = { o: FakeOrca; runs: Runs; clock: { now: number }; asked: { count: number } }

/** One computer with Orca and the plugin on the shared GitHub (`o`: the Orca it runs in — after a restart of Orca, the
 *  same one with its storage); Orca runs every launch through the plugin's hook. */
function computer(gh: FakeGitHub, o: FakeOrca = fakeOrca(), clock = { now: NOW }): Computer {
  const asked = { count: 0 }
  const runs = new Runs(o.orca, gh.sys, {
    now: () => clock.now,
    fetch: async () => ({ status: 404, text: async () => '' }),
    changed: () => undefined,
    wait: async () => undefined,
    asked: () => void asked.count++
  })
  o.branch = (projectId, name) => runs.branchFor(projectId, name)
  o.launchHook = (event) => runs.launches.apply(event)
  return { o, runs, clock, asked }
}

const readOf = (gh: FakeGitHub, at: number) => ({
  issues: gh.issues.filter((i) => !gh.closed.has(i.number)),
  states: {} as Record<number, string>,
  login: gh.login,
  at
})
/** A round of the worker: it comes only after the queue was read from GitHub. */
const round = (c: Computer, gh: FakeGitHub) => c.runs.round(PROJECT, readOf(gh, c.clock.now), () => mayTakeNew(gh.sys, c.o.orca.storage, PROJECT))
const labels = (gh: FakeGitHub, n: number) => gh.issues.find((i) => i.number === n)!.labels.map((l) => l.name).sort()
const bodies = (gh: FakeGitHub, n: number) => gh.thread(n).map((c) => c.body)
const runOf = async (c: Computer) => (await c.runs.get('p1', 44)) as Run
const live = (c: Computer): FakeAgent[] => c.o.agents.filter((a) => a.workspaceId === 'ws-1' && a.listed !== false && !a.exited)
const prompts = (c: Computer) => c.o.callsOf('agent.launch').map((p) => p.prompt)
const codeStep = async (c: Computer) => c.runs.viewOf(await runOf(c), null).steps.find((s) => s.step === 'code')

/** The task #44 taken, its agent started and seen at work; Orca's window shows no workspace. */
async function working(): Promise<{ gh: FakeGitHub; c: Computer; agent: FakeAgent }> {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = computer(gh)
  assert.equal(await round(c, gh), true)
  await round(c, gh)
  c.o.focused = null
  return { gh, c, agent: c.o.agents[0] }
}

/** The agent's terminal shows its last message (and the error its turn ended with) over its input box. */
function shows(c: Computer, a: FakeAgent, lines: string[]): void {
  c.o.screens.set(a.terminalId, [...lines, ...INPUT])
}

/** Orca's event: the agent's turn ended at `at` with `outcome`; `command` — its background command goes on (Orca's state
 *  of the agent stays «working»). */
async function ended(c: Computer, a: FakeAgent, outcome: string, options: { command?: boolean; at?: number } = {}): Promise<void> {
  a.state = options.command ? 'working' : 'done'
  await c.runs.status({
    workspaceId: 'ws-1',
    terminalId: a.terminalId,
    sessionId: a.sessionId as string,
    state: a.state,
    mainAgent: { state: 'done', outcome, stateStartedAt: options.at ?? c.clock.now }
  })
}

/** Orca's event: the agent itself works again. */
async function works(c: Computer, a: FakeAgent): Promise<void> {
  a.state = 'working'
  await c.runs.status({ workspaceId: 'ws-1', terminalId: a.terminalId, sessionId: a.sessionId as string, state: 'working', mainAgent: { state: 'working', stateStartedAt: c.clock.now } })
}

/** The agent's turn fails with the error of the connection: its terminal shows it, Orca says the turn failed. */
async function fails(c: Computer, a: FakeAgent): Promise<void> {
  shows(c, a, ['⏺ Читаю файлы задачи.', `  ⎿  ${CONNECTION}`])
  await ended(c, a, 'failure')
}

// --- the error, the tries ------------------------------------------------------------------------------------------------

test('#142: the turn ended with an error and no fresh report — the task stays «в работе»; the step says when, why («нет связи»), the try that comes next; the queue knows when it stopped', async () => {
  const { gh, c, agent } = await working()
  const at = c.clock.now
  await fails(c, agent)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  const run = await runOf(c)
  assert.deepEqual([run.state, run.stall], ['launched', { kind: 'error', at, error: CONNECTION, network: true, dueAt: at + MIN }])
  assert.deepEqual((await codeStep(c))?.error, { at, text: CONNECTION, network: true, attempt: 1, of: 3 })
  assert.equal(await c.runs.failedOf('p1', 44), at)
  // Nothing written to the issue: the error stays on this computer.
  assert.deepEqual(bodies(gh, 44).filter((b) => b.includes('API Error')), [])
  assert.equal(c.asked.count, 0)
})

test('#142: the plugin goes on with the same chat by itself — the workspace not open in Orca\'s window: the stopped agent\'s terminal closed, the message in the prompt of its own launch, the session continued; nothing typed, the window not switched; one agent', async () => {
  const { gh, c, agent } = await working()
  const session = agent.sessionId as string
  await fails(c, agent)
  c.clock.now += MIN
  await round(c, gh)
  assert.equal(MESSAGE, ERROR_MESSAGE)
  assert.deepEqual(c.o.callsOf('terminal.close'), [{ terminalId: agent.terminalId }])
  assert.deepEqual(c.o.callsOf('agent.launch'), [{ workspaceId: 'ws-1', agent: 'claude', prompt: MESSAGE }])
  const [now] = live(c)
  assert.deepEqual([live(c).length, c.o.agents.length, now.sessionId, now.command], [1, 1, session, `claude --resume ${session} --orca-flags -- 'the prompt'`])
  assert.deepEqual(c.o.chats.get(session), [ASSIGNMENT, MESSAGE])
  assert.deepEqual([c.o.callsOf('terminal.sendText'), c.o.callsOf('workspace.open'), c.o.focused], [[], [], null])
  // The next rounds follow it as the task's agent: nothing more started; a late event of the closed terminal is no word.
  await round(c, gh)
  await ended(c, agent, 'failure')
  c.clock.now += 20 * MIN
  await round(c, gh)
  const run = await runOf(c)
  assert.deepEqual([prompts(c).length, run.terminalId, run.sessionId, run.stall ?? null, labels(gh, 44)], [1, now.terminalId, session, null, [Q, A].sort()])
})

test('#142: tries 1, 5 and 15 minutes after each error, never before; the third that fails — «Ждёт тебя» «Агент три раза остановился с ошибкой», the error for the panel, not in the issue; no more launches', async () => {
  const { gh, c, agent } = await working()
  let last = agent
  for (const [i, delay] of [MIN, 5 * MIN, 15 * MIN].entries()) {
    const at = c.clock.now
    await fails(c, last)
    assert.deepEqual([(await codeStep(c))?.error?.attempt, labels(gh, 44)], [i + 1, [Q, A].sort()])
    c.clock.now = at + delay - 1
    await round(c, gh)
    assert.equal(prompts(c).length, i, `no try ${i + 1} before it is due`)
    c.clock.now = at + delay
    await round(c, gh)
    assert.deepEqual([prompts(c).length, live(c).length], [i + 1, 1])
    last = live(c)[0]
    await round(c, gh)
    c.clock.now += 1000
  }
  assert.deepEqual(prompts(c), [MESSAGE, MESSAGE, MESSAGE])
  await fails(c, last)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.equal(bodies(gh, 44).at(-1), stallText({ number: 44, title: 'Письмо о доставке', owner: (await runOf(c)).owner }, 'errors'))
  assert.ok(bodies(gh, 44).at(-1)!.startsWith('🤖 Агент задачи три раза подряд остановился с ошибкой'))
  assert.ok(!bodies(gh, 44).some((b) => b.includes('API Error')))
  const view = c.runs.viewOf(await runOf(c), null)
  assert.deepEqual([view.status, view.waiting?.why, view.waiting?.question], ['waiting', 'errors', { text: CONNECTION, from: 'agent' }])
  assert.equal(c.asked.count, 1)
  for (let i = 0; i < 3; i++) {
    c.clock.now += 20 * MIN
    await round(c, gh)
  }
  assert.deepEqual([prompts(c).length, labels(gh, 44), c.asked.count, bodies(gh, 44).filter((b) => b.startsWith(STALL_OPENINGS.errors)).length], [3, [Q, B].sort(), 1, 1])
})

test('#142: a turn that ends without an error starts the count anew — the next error is try 1 of 3, a minute after it', async () => {
  const { gh, c, agent } = await working()
  await fails(c, agent)
  c.clock.now += MIN
  await round(c, gh)
  const next = live(c)[0]
  c.clock.now += 1000
  await works(c, next)
  await ended(c, next, 'success')
  assert.equal((await runOf(c)).errorTries, 0)
  await works(c, next)
  const at = c.clock.now
  await fails(c, next)
  assert.deepEqual([(await codeStep(c))?.error?.attempt, (await runOf(c)).stall], [1, { kind: 'error', at, error: CONNECTION, network: true, dueAt: at + MIN }])
})

test('#142: an error that is not the connection (a limit, an overload) — the same way; the step names the first line of its text, 200 characters at most', async () => {
  const { c, agent } = await working()
  const long = `API Error: 529 ${'overloaded '.repeat(30)}`
  shows(c, agent, ['⏺ Пишу тест.', `  ⎿  ${long}`, '     second line of it'])
  await ended(c, agent, 'failure')
  const error = (await codeStep(c))?.error
  assert.equal(error?.network, false)
  assert.equal(error?.text?.length, ERROR_MAX)
  assert.ok(error?.text?.startsWith('API Error: 529 overloaded'))
})

test('#142: Orca refuses to close the terminal Orca opened with the workspace — another workspace is open in its window: the try is not spent, no second agent; shown, the terminal closes, the same chat goes on, one agent', async () => {
  const { gh, c, agent } = await working()
  const session = agent.sessionId as string
  c.o.closeOnlyFocused = true
  c.o.focused = 'ws-other'
  await fails(c, agent)
  c.clock.now += MIN
  c.o.openRefusals = 1
  await round(c, gh)
  let run = await runOf(c)
  assert.deepEqual([prompts(c), c.o.agents.length, c.o.agents[0].terminalId, run.errorTries ?? 0, run.stall?.kind], [[], 1, agent.terminalId, 0, 'error'])
  assert.deepEqual((await codeStep(c))?.error?.attempt, 1)
  await round(c, gh)
  run = await runOf(c)
  assert.deepEqual(c.o.callsOf('workspace.open'), [{ workspaceId: 'ws-1' }, { workspaceId: 'ws-1' }])
  assert.deepEqual([prompts(c), live(c).length, c.o.agents.length, live(c)[0].sessionId, run.errorTries], [[MESSAGE], 1, 1, session, 1])
  assert.deepEqual(c.o.chats.get(session), [ASSIGNMENT, MESSAGE])
})

test('#142: Orca restarted after the first error — the stop is kept: no try before it is due, then the same chat goes on by itself', async () => {
  const { gh, c, agent } = await working()
  const session = agent.sessionId as string
  const at = c.clock.now
  await fails(c, agent)
  // Orca restarts: the plugin's storage and the workspace stay, the agent is gone.
  c.o.stopAgent(agent.terminalId)
  const again = computer(gh, c.o, c.clock)
  c.clock.now = at + 30_000
  await round(again, gh)
  c.clock.now = at + 50_000
  await round(again, gh)
  assert.deepEqual(prompts(again), [])
  c.clock.now = at + MIN
  await round(again, gh)
  assert.deepEqual([prompts(again), live(again).length, live(again)[0].sessionId], [[MESSAGE], 1, session])
  assert.deepEqual(again.o.chats.get(session), [ASSIGNMENT, MESSAGE])
})

test('#142: Orca restarted after the second failed try, no agents: no launch before the third is due; then, the queue read, exactly one — its failure gives the task to its owner, no new cycle of starts', async () => {
  const { gh, c, agent } = await working()
  let last = agent
  for (const delay of [MIN, 5 * MIN]) {
    await fails(c, last)
    c.clock.now += delay
    await round(c, gh)
    last = live(c)[0]
    await round(c, gh)
    c.clock.now += 1000
  }
  const at = c.clock.now
  await fails(c, last)
  assert.deepEqual([(await runOf(c)).errorTries, prompts(c).length], [2, 2])
  for (const a of [...c.o.agents]) c.o.stopAgent(a.terminalId)
  const again = computer(gh, c.o, c.clock)
  for (const t of [1, 2, 8, 14]) {
    c.clock.now = at + t * MIN
    await round(again, gh)
  }
  assert.equal(prompts(again).length, 2, 'no launch before the third try is due')
  // GitHub does not answer meanwhile: the worker makes no round — nothing is spent. Then it answers.
  c.clock.now = at + 15 * MIN + 30_000
  await round(again, gh)
  assert.deepEqual([prompts(again).length, live(again).length], [3, 1])
  const third = live(again)[0]
  await round(again, gh)
  c.clock.now += 1000
  await fails(again, third)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  for (let i = 0; i < 4; i++) {
    c.clock.now += LIMITS.missingMs + 20 * MIN
    await round(again, gh)
  }
  assert.deepEqual([prompts(again).length, again.o.callsOf('agent.resume').length, again.asked.count], [3, 0, 1])
})

test('#142: the launch of a try whose agent never comes (its session gone) is a try that failed — the next one launches anew with the assignment and the message; the third gives the task to its owner', async () => {
  const { gh, c, agent } = await working()
  c.o.lostSessions.add(agent.sessionId as string)
  await fails(c, agent)
  c.clock.now += MIN
  await round(c, gh)
  assert.deepEqual([prompts(c), live(c).length], [[MESSAGE], 0])
  await round(c, gh)
  c.clock.now += LIMITS.missingMs
  await round(c, gh)
  const run = await runOf(c)
  assert.deepEqual([run.stall?.kind, run.errorTries, run.sessionId], ['error', 1, null])
  c.clock.now += 5 * MIN
  await round(c, gh)
  assert.deepEqual(prompts(c), [MESSAGE, `${MESSAGE} ${ASSIGNMENT}`])
  assert.deepEqual([live(c).length, c.o.agents.filter((a) => !a.exited).length], [1, 1])
})

// --- the background command, the turn without its report ---------------------------------------------------------------

test('#142: the hour of a background command counts from the end of the agent\'s last turn — 11 minutes after it (the command went 50 before) the task is in progress, nothing restarted or stopped; 60 minutes after — the first round gives it to its owner', async () => {
  const { gh, c, agent } = await working()
  const end = c.clock.now
  shows(c, agent, ['⏺ Полный прогон идёт в фоне, жду его конца.'])
  await ended(c, agent, 'success', { command: true, at: end })
  c.clock.now = end + 11 * MIN
  await round(c, gh)
  assert.deepEqual([labels(gh, 44), c.asked.count], [[Q, A].sort(), 0])
  c.clock.now = end + STALLS.commandMs - 1
  await round(c, gh)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  assert.deepEqual([prompts(c), c.o.callsOf('terminal.close'), c.o.callsOf('terminal.sendText'), c.o.callsOf('agent.resume')], [[], [], [], []])
  c.clock.now = end + 60 * MIN
  await round(c, gh)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.ok(bodies(gh, 44).at(-1)!.startsWith('🤖 Агент задачи закончил ход, а его фоновая команда идёт больше часа'))
  const view = c.runs.viewOf(await runOf(c), null)
  assert.deepEqual([view.waiting?.why, view.waiting?.question], ['command', { text: 'Полный прогон идёт в фоне, жду его конца.', from: 'agent' }])
  assert.equal(c.asked.count, 1)
  assert.deepEqual([prompts(c), c.o.callsOf('terminal.close'), live(c).length], [[], [], 1])
})

test('#142: a turn that failed while its background command goes on — the plugin waits for the command: no restart, nothing stopped; an hour after the turn — «Ждёт тебя»', async () => {
  const { gh, c, agent } = await working()
  const end = c.clock.now
  shows(c, agent, ['⏺ Тесты в фоне.', `  ⎿  ${CONNECTION}`])
  await ended(c, agent, 'failure', { command: true, at: end })
  for (const t of [2, 10, 30, 59]) {
    c.clock.now = end + t * MIN
    await round(c, gh)
  }
  assert.deepEqual([prompts(c), c.o.callsOf('terminal.close'), labels(gh, 44)], [[], [], [Q, A].sort()])
  c.clock.now = end + 60 * MIN
  await round(c, gh)
  assert.deepEqual([labels(gh, 44), (await runOf(c)).question?.why], [[Q, B].sort(), 'command'])
})

test('#142: the task waits for its owner over the background command — rounds and events of Orca\'s «working» with the same ended turn keep agent:blocked, no second notification; the agent\'s own work takes it back to work', async () => {
  const { gh, c, agent } = await working()
  const end = c.clock.now
  await ended(c, agent, 'success', { command: true, at: end })
  c.clock.now = end + 60 * MIN
  await round(c, gh)
  const comments = bodies(gh, 44).length
  for (let i = 0; i < 3; i++) {
    c.clock.now += 5 * MIN
    await round(c, gh)
    await ended(c, agent, 'success', { command: true, at: end })
    await c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId as string, state: 'working' })
  }
  assert.deepEqual([labels(gh, 44), bodies(gh, 44).length, c.asked.count, (await runOf(c)).state], [[Q, B].sort(), comments, 1, 'waiting'])
  // The command ended by itself and the agent works again: back to work, no comment.
  await works(c, agent)
  assert.deepEqual([labels(gh, 44), bodies(gh, 44).length, (await runOf(c)).state], [[Q, A].sort(), comments, 'launched'])
  // The same turn's command never gives it to the owner again.
  await ended(c, agent, 'success', { command: true, at: end })
  c.clock.now += 2 * 60 * MIN
  await round(c, gh)
  assert.deepEqual([labels(gh, 44), c.asked.count], [[Q, A].sort(), 1])
})

test('#142: «Ответить агенту» while the background command goes on — the changed answer comes into the agent\'s chat and as a comment in the issue exactly once; through only once typed, not by Orca\'s «working»', async () => {
  const { gh, c, agent } = await working()
  const end = c.clock.now
  shows(c, agent, ['⏺ Полный прогон идёт в фоне, жду его конца.'])
  await ended(c, agent, 'success', { command: true, at: end })
  c.clock.now = end + 60 * MIN
  await round(c, gh)
  const text = 'Останови прогон: он завис. Запусти только тесты письма и продолжай.'
  // Orca's window shows another workspace; the first typing is refused: the answer is in the issue, not with the agent.
  c.o.typing = 'refused'
  let outcome = await c.runs.answer(PROJECT, { repo: 'acme/my-shop', number: 44, text, login: 'owner' })
  assert.equal(outcome.done, false)
  let run = await runOf(c)
  assert.deepEqual([run.answer?.delivered, run.answer?.commentId !== null, labels(gh, 44)], [false, true, [Q, B].sort()])
  // Orca's state of the agent is «working» (its command): neither the round nor its event make the answer through.
  await ended(c, agent, 'success', { command: true, at: end })
  await round(c, gh)
  run = await runOf(c)
  assert.deepEqual([run.answer?.delivered, labels(gh, 44), c.o.messages], [false, [Q, B].sort(), []])
  c.o.typing = 'shows'
  c.o.worksOnAnswer = false
  outcome = await c.runs.answer(PROJECT, { repo: 'acme/my-shop', number: 44, text, login: 'owner' })
  assert.equal(outcome.done, true)
  assert.deepEqual(c.o.messages, [{ terminalId: agent.terminalId, text }])
  assert.deepEqual(bodies(gh, 44).filter((b) => b === text).length, 1)
  assert.deepEqual([labels(gh, 44), (await runOf(c)).state], [[Q, A].sort(), 'launched'])
})

test('#142: the turn ended without an error, without a fresh report and without a background command — 15 minutes later «Ждёт тебя» with the agent\'s last message; before that the task is in progress', async () => {
  const { gh, c, agent } = await working()
  const end = c.clock.now
  shows(c, agent, ['⏺ Код готов. Какой шаблон письма брать для возврата?'])
  await ended(c, agent, 'success', { at: end })
  c.clock.now = end + 14 * MIN
  await round(c, gh)
  assert.deepEqual([labels(gh, 44), c.asked.count], [[Q, A].sort(), 0])
  c.clock.now = end + STALLS.idleMs
  await round(c, gh)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.ok(bodies(gh, 44).at(-1)!.startsWith('🤖 Агент задачи закончил ход без отчёта самопроверки'))
  assert.ok(!bodies(gh, 44).at(-1)!.includes('шаблон'))
  const view = c.runs.viewOf(await runOf(c), null)
  assert.deepEqual([view.waiting?.why, view.waiting?.question], ['idle', { text: 'Код готов. Какой шаблон письма брать для возврата?', from: 'agent' }])
  assert.deepEqual([c.asked.count, prompts(c)], [1, []])
  // Answered in its chat: its own work takes the task back.
  await works(c, agent)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
})

test('#142: an Orca without `mainAgent` — a turn that ended is an error only when the terminal shows Claude Code\'s «API Error» (not its try again); otherwise the 15 minutes; Orca\'s «working» is work', async () => {
  const { c, agent } = await working()
  const event = (state: 'working' | 'done') => {
    agent.state = state
    return c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId as string, state })
  }
  shows(c, agent, ['⏺ Читаю.', '  ⎿  API Error (Connection error.) · Retrying in 2 seconds… (attempt 1/10)', '⏺ Готово, жду ответа.'])
  await event('done')
  assert.equal((await runOf(c)).stall?.kind, 'idle')
  await event('working')
  assert.equal((await runOf(c)).stall ?? null, null)
  shows(c, agent, ['⏺ Читаю.', `  ⎿  ${CONNECTION}`])
  await event('done')
  assert.deepEqual([(await runOf(c)).stall?.kind, (await codeStep(c))?.error?.network], ['error', true])
})

// --- what does not go on by itself --------------------------------------------------------------------------------------

test('#142: a turn the person interrupted (Esc) or cancelled — the plugin goes on with nothing and gives nothing to the owner; «Остановить» after an error — no try', async () => {
  for (const outcome of ['interruption', 'cancellation']) {
    const { gh, c, agent } = await working()
    shows(c, agent, ['⏺ Читаю.', `  ⎿  ${CONNECTION}`])
    await ended(c, agent, outcome)
    for (let i = 0; i < 4; i++) {
      c.clock.now += 20 * MIN
      await round(c, gh)
    }
    assert.deepEqual([prompts(c), c.o.callsOf('terminal.close'), labels(gh, 44), c.asked.count], [[], [], [Q, A].sort(), 0])
  }
  const { gh, c, agent } = await working()
  await fails(c, agent)
  await c.runs.stop('p1', 44, 'owner')
  for (let i = 0; i < 4; i++) {
    c.clock.now += 20 * MIN
    await round(c, gh)
  }
  assert.deepEqual([prompts(c), (await runOf(c)).state, labels(gh, 44)], [[], 'stopped', [Q, B].sort()])
})

test('#142: the tasks of another computer are not touched — its rounds and an event of an agent it does not run start nothing, change no label', async () => {
  const { gh, c, agent } = await working()
  await fails(c, agent)
  const other = computer(gh, fakeOrca({ root: '/work/other' }), c.clock)
  c.clock.now += 20 * MIN
  await round(other, gh)
  await other.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId as string, state: 'done', mainAgent: { state: 'done', outcome: 'failure', stateStartedAt: c.clock.now } })
  assert.deepEqual([prompts(other), other.o.callsOf('terminal.close'), other.o.callsOf('workspace.create'), labels(gh, 44), await other.runs.get('p1', 44)], [[], [], [], [Q, A].sort(), null])
})

// --- the texts -----------------------------------------------------------------------------------------------------------

test('#142: the error of a turn as its terminal shows it — Claude Code\'s final «API Error», never its try again; what is the loss of the connection', () => {
  assert.equal(errorOf(['⏺ Читаю.', `  ⎿  ${CONNECTION}`, ...INPUT]), CONNECTION)
  assert.equal(errorOf(['⏺ Читаю.', '  ⎿  API Error (Request timed out.) · Retrying in 4 seconds… (attempt 3/10)', ...INPUT]), null)
  assert.equal(errorOf(['⏺ Всё готово.', ...INPUT]), null)
  assert.equal(errorOf(['⏺ Ошибка сборки: Error: missing module', 'дальше чиню', ...INPUT]), null)
  assert.equal(errorOf(['⏺ Ошибка сборки: Error: missing module', 'дальше чиню', ...INPUT], true), 'Ошибка сборки: Error: missing module')
  assert.equal(errorOf([], true), null)
  for (const e of [CONNECTION, 'API Error: Request timed out.', 'API Error: fetch failed', 'API Error: getaddrinfo EAI_AGAIN api.example.test', 'API Error: socket hang up'])
    assert.equal(networkError(e), true, e)
  for (const e of ['API Error: 529 overloaded', 'API Error: 429 rate limit', 'API Error: 401 invalid api key', null]) assert.equal(networkError(e), false, String(e))
})

test('#142: the reason of «Ждёт тебя» from the newest 🤖 comment, on every computer — the queue\'s row and the screen of a task another computer leads', () => {
  const owner = { number: 44, title: 'Письмо о доставке', owner: 'plugin:abcd1234' }
  for (const why of ['command', 'idle', 'errors'] as const) assert.equal(stallOf(stallText(owner, why)), why)
  assert.equal(stallOf('🤖 Агент задачи ждёт человека (статус Orca: waiting): …'), null)
  const blocked = (body: string) => issue(44, 'Письмо о доставке', [Q, B], { comments: [{ body: '🤖 Взял в работу', at: '2026-12-20T08:00:00Z' }, { body, at: '2026-12-20T09:00:00Z' }] })
  assert.equal(groupQueue([blocked(stallText(owner, 'command'))], {}, []).waiting[0].stall, 'command')
  assert.equal(groupQueue([blocked(stallText(owner, 'idle'))], {}, []).waiting[0].stall, 'idle')
  assert.equal(groupQueue([blocked('🤖 Агент задачи ждёт человека')], {}, []).waiting[0].stall, undefined)
})
