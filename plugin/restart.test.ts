// `orca plugin test`: the agent the plugin starts again goes on with its task by itself (task #117). Orca restarted (a
// night the laptop was off): the agent of a task is gone from its workspace, missing in two checks half a minute apart.
// Without a fresh report of its self-check the plugin starts it again at once with the message of the approved picture —
// in the prompt of its own launch, never typed into a terminal, so also when the task's workspace is not open in Orca's
// window: Claude in its session (its chat kept), an agent that cannot (Codex) or a session that does not go on — anew
// with the assignment and the same message, as a task given back; one agent of the task in its workspace after it. With a
// fresh report — as before: resumed with its session, no message, and the hand-in goes by the report; «Ждёт тебя» and the
// limit of starts again (after three in a row — agent:blocked) as before.
//
// Only what the plugin had before the task is used here (Runs, LIMITS, REPORT_PATH; the message and the assignment's
// prompt are spelled out), so these checks fail on the code before it by what the plugin does, not by a name it lacks.
// GitHub, git and Orca are stand-ins (plugin/fixtures/github.ts, plugin/fixtures/orca.ts); the issues, names, sessions
// and texts are invented.
import { assert, test } from 'orca/testing'
import { join } from 'node:path'
import { configOf, fakeGit, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { fakeOrca, mainOf, type FakeAgent, type FakeOrca } from './fixtures/orca.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED, mayTakeNew, type GhIssue } from './queue.ts'
import { LIMITS, REPORT_PATH, Runs, type Run } from './take.ts'

const Q = LABEL_QUEUED
const A = LABEL_ACTIVE
const B = LABEL_BLOCKED
const MAIN = '/work/my-shop'
const PROJECT = { id: 'p1', name: 'my-shop', path: MAIN }
const NOW = Date.parse('2026-12-15T03:00:00Z')
const W44 = '/work/wt/agent-issue-44'

/** The message of the approved picture (task #117), word for word. */
const MESSAGE =
  "Agent Queue plugin: Orca restarted and your previous turn was cut off. Go on with the task from where you stopped. If you were waiting for a person's answer, ask again and wait. When the work is ready, write the self-check report about the head of the branch and end your turn."
/** The prompt that names the assignment of #44, as the plugin starts its agent with (path.join: \ on Windows). */
const ASSIGNMENT = `Ты агент задачи #44 очереди этого проекта (плагин Agent Queue). Прочитай файл ${join(MAIN, '.git', 'agent-queue', 'issue-44', 'task.md')} и сделай задачу, как он говорит: это всё твоё задание.`

function github(issues: GhIssue[], plugin: Record<string, unknown> = {}): FakeGitHub {
  const config = configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: null, ...plugin } })
  const gh = fakeGitHub({ files: { [`${MAIN}/.agent-queue/config.json`]: config } })
  gh.git = fakeGit({ [MAIN]: config })
  gh.issues = issues
  return gh
}

type Computer = { o: FakeOrca; runs: Runs; clock: { now: number } }

/** One computer with Orca and the plugin, on the shared GitHub; Orca runs every launch through the plugin's hook. */
function computer(gh: FakeGitHub): Computer {
  const o = fakeOrca()
  const clock = { now: NOW }
  const runs = new Runs(o.orca, gh.sys, {
    now: () => clock.now,
    fetch: async () => ({ status: 404, text: async () => '' }),
    changed: () => undefined,
    wait: async () => undefined,
    models: async () => ({ codex: { models: [{ id: 'demo-model-2.1', label: 'Demo 2.1' }], efforts: ['low', 'high'] } })
  })
  o.mains = [mainOf('p1', MAIN, 'my-shop')]
  o.branch = (projectId, name) => runs.branchFor(projectId, name)
  o.launchHook = (event) => runs.launches.apply(event)
  return { o, runs, clock }
}

const readOf = (gh: FakeGitHub, at: number) => ({
  issues: gh.issues.filter((i) => !gh.closed.has(i.number)),
  states: Object.fromEntries([...gh.closed].map((n) => [n, 'CLOSED'])) as Record<number, string>,
  login: gh.login,
  at
})
const round = (c: Computer, gh: FakeGitHub) => c.runs.round(PROJECT, readOf(gh, c.clock.now), () => mayTakeNew(gh.sys, c.o.orca.storage, PROJECT))
const labels = (gh: FakeGitHub, n: number) => gh.issues.find((i) => i.number === n)!.labels.map((l) => l.name).sort()
const bodies = (gh: FakeGitHub, n: number) => gh.thread(n).map((c) => c.body)
const runOf = async (c: Computer) => (await c.runs.get('p1', 44)) as Run
/** The agents that run in the task's workspace now: listed by Orca, not exited. */
const live = (c: Computer): FakeAgent[] => c.o.agents.filter((a) => a.workspaceId === 'ws-1' && a.listed !== false && !a.exited)
/** What the plugin did through a terminal or Orca's window: text typed, a workspace shown, a terminal focused. */
const typedOrShown = (c: Computer) => [c.o.callsOf('terminal.sendText'), c.o.callsOf('workspace.open'), c.o.callsOf('terminal.focus')]
/** A while for what Orca does after it answered (`answersFirst`). */
const settle = () => new Promise<void>((r) => setTimeout(r, 0))

/** The task #44 taken, its agent started and seen at work; Orca's window shows no workspace (the night). */
async function working(plugin: Record<string, unknown> = {}): Promise<{ gh: FakeGitHub; c: Computer; agent: FakeAgent }> {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], plugin)
  const c = computer(gh)
  assert.equal(await round(c, gh), true)
  await round(c, gh)
  c.o.focused = null
  return { gh, c, agent: c.o.agents[0] }
}

/** The agent is gone (Orca restarted): missing in a round, and again half a minute later — then started again. */
async function gone(c: Computer, gh: FakeGitHub, agent: FakeAgent): Promise<void> {
  c.o.stopAgent(agent.terminalId)
  await round(c, gh)
  c.clock.now += LIMITS.missingMs
  await round(c, gh)
  await settle()
}

/** The agent committed, pushed and wrote the report of its self-check about the head of its branch. */
function reported(gh: FakeGitHub, sha: string): void {
  gh.git!.heads[W44] = sha
  gh.git!.commits[W44] = 1
  gh.git!.pushed['agent/issue-44'] = sha
  gh.files[`${W44}/.git/${REPORT_PATH}`] = JSON.stringify({
    issue: 44,
    sha,
    section: 'Готово, когда',
    points: [{ text: 'письмо уходит', met: true, evidence: 'тест mail.test::delivery' }],
    picture: null
  })
}

// --- no fresh report: started again at once with the message -----------------------------------------------------------

test('#117: the agent gone without a fresh report — Claude is started again at once with the message in its own session: its chat kept, the model and effort of the settings, the workspace not open in Orca\'s window — nothing typed, the window not switched; one agent of the task, which the plugin follows on', async () => {
  const { gh, c, agent } = await working({ model: 'claude-opus-5-5', effort: 'high' })
  const session = agent.sessionId as string
  assert.deepEqual(c.o.chats.get(session), [ASSIGNMENT])
  await gone(c, gh, agent)
  // Not `agent.resume` (it takes no message): the plugin's own launch, the message its prompt.
  assert.deepEqual(c.o.callsOf('agent.resume'), [])
  assert.deepEqual(c.o.callsOf('agent.launch'), [{ workspaceId: 'ws-1', agent: 'claude', prompt: MESSAGE }])
  // The hook continues its session in the command, with the model and effort: its chat is there, the message its next.
  const [now] = live(c)
  assert.deepEqual([live(c).length, now.sessionId, now.command], [1, session, `claude --resume ${session} --model claude-opus-5-5 --effort high --orca-flags -- 'the prompt'`])
  assert.deepEqual(c.o.chats.get(session), [ASSIGNMENT, MESSAGE])
  assert.deepEqual(typedOrShown(c), [[], [], []])
  assert.equal(c.o.focused, null)
  // It runs with the choice of the settings: no mark «после возобновления».
  assert.deepEqual(await c.runs.launchOf('p1', 44), { agent: 'Claude', model: 'Opus 5.5', effort: 'high' })
  // The next rounds follow it as the task's agent: nothing more started, the task in progress.
  await round(c, gh)
  c.clock.now += LIMITS.missingMs
  await round(c, gh)
  let run = await runOf(c)
  assert.deepEqual([c.o.callsOf('agent.launch').length, live(c).length, run.state, run.terminalId, run.sessionId, labels(gh, 44)], [1, 1, 'launched', now.terminalId, session, [Q, A].sort()])
  // It goes on by itself and ends its turn «done» with its report about the head of the branch: the hand-in, as ever.
  const event = (state: 'working' | 'done') => c.runs.status({ workspaceId: 'ws-1', terminalId: now.terminalId, sessionId: session, state })
  await event('working')
  reported(gh, 'b'.repeat(40))
  await event('done')
  run = await runOf(c)
  assert.deepEqual([run.state, run.tests?.sha], ['testing', 'b'.repeat(40)])
})

test('#117: an agent that cannot go on in its session with a message (Codex) — a new launch with the assignment and the same message, as a task given back; its chat is new, one agent of the task', async () => {
  const { gh, c, agent } = await working({ agent: 'codex', model: 'demo-model-2.1', effort: 'low' })
  const session = agent.sessionId as string
  await gone(c, gh, agent)
  assert.deepEqual(c.o.callsOf('agent.resume'), [])
  assert.deepEqual(c.o.callsOf('agent.launch'), [{ workspaceId: 'ws-1', agent: 'codex', prompt: `${MESSAGE} ${ASSIGNMENT}` }])
  const [now] = live(c)
  assert.deepEqual([live(c).length, now.command], [1, "codex -m demo-model-2.1 -c model_reasoning_effort=low --orca-flags -- 'the prompt'"])
  assert.notEqual(now.sessionId, session)
  assert.deepEqual([c.o.chats.get(now.sessionId as string), c.o.chats.get(session)], [[`${MESSAGE} ${ASSIGNMENT}`], [ASSIGNMENT]])
  assert.deepEqual(typedOrShown(c), [[], [], []])
  // The plugin follows the new agent: its session once Orca lists it, a while after its start (task #167).
  await round(c, gh)
  await round(c, gh)
  const run = await runOf(c)
  assert.deepEqual([run.terminalId, run.sessionId, c.o.callsOf('agent.launch').length], [now.terminalId, now.sessionId, 1])
  assert.deepEqual(await c.runs.launchOf('p1', 44), { agent: 'Codex', model: 'Demo 2.1', effort: 'low' })
})

test('#117: Claude\'s session that does not go on (its history gone here) — Claude Code exits; missing again, the terminal of that launch is closed and the agent launched anew with the assignment and the message; one agent', async () => {
  const { gh, c, agent } = await working()
  const session = agent.sessionId as string
  c.o.lostSessions.add(session)
  await gone(c, gh, agent)
  assert.deepEqual(c.o.callsOf('agent.launch').map((p) => p.prompt), [MESSAGE])
  const failed = c.o.agents.find((a) => a.terminalId !== agent.terminalId)!
  assert.deepEqual([failed.command, failed.exited, live(c).length], [`claude --resume ${session} --orca-flags -- 'the prompt'`, true, 0])
  // Still not there two minutes after the launch (task #167): the session did not go on.
  await round(c, gh)
  c.clock.now += LIMITS.startMs - 1
  await round(c, gh)
  assert.deepEqual([c.o.callsOf('terminal.close'), c.o.callsOf('agent.launch').length], [[], 1])
  c.clock.now += 1
  await round(c, gh)
  assert.deepEqual(c.o.callsOf('terminal.close'), [{ terminalId: failed.terminalId }])
  assert.deepEqual(c.o.callsOf('agent.launch').map((p) => p.prompt), [MESSAGE, `${MESSAGE} ${ASSIGNMENT}`])
  const [now] = live(c)
  assert.deepEqual([live(c).length, c.o.agents.length, now.command], [1, 1, "claude --orca-flags -- 'the prompt'"])
  assert.deepEqual([c.o.callsOf('agent.resume'), ...typedOrShown(c)], [[], [], [], []])
  assert.deepEqual([(await runOf(c)).restarts, labels(gh, 44)], [2, [Q, A].sort()])
})

test('#117: a launch whose command the hook cannot continue the session in is refused — Orca\'s launch fails: at once a new launch with the assignment and the message; Orca answered first: its terminal is closed once the agent is missing again; one agent', async () => {
  // A command of Orca that does not start Claude by its name: the session cannot go into it.
  const wrapped = (c: Computer) => {
    c.o.launchHook = (event) => c.runs.launches.apply({ ...event, command: event.command.replace(/^claude /, 'ai-cli ') })
  }
  const one = await working()
  wrapped(one.c)
  await gone(one.c, one.gh, one.agent)
  assert.deepEqual(one.c.o.callsOf('agent.launch').map((p) => p.prompt), [MESSAGE, `${MESSAGE} ${ASSIGNMENT}`])
  assert.deepEqual([live(one.c).length, one.c.o.agents.length, (await runOf(one.c)).restarts], [1, 1, 1])
  // Orca answers the launch first and runs the hook after: the terminal only shows the refusal.
  const two = await working()
  wrapped(two.c)
  two.c.o.answersFirst = true
  await gone(two.c, two.gh, two.agent)
  const refused = two.c.o.agents.find((a) => a.terminalId !== two.agent.terminalId)!
  assert.deepEqual([refused.exited, live(two.c).length], [true, 0])
  await round(two.c, two.gh)
  two.c.clock.now += LIMITS.startMs
  await round(two.c, two.gh)
  await settle()
  assert.deepEqual(two.c.o.callsOf('terminal.close'), [{ terminalId: refused.terminalId }])
  assert.deepEqual(two.c.o.callsOf('agent.launch').map((p) => p.prompt), [MESSAGE, `${MESSAGE} ${ASSIGNMENT}`])
  assert.deepEqual([live(two.c).length, two.c.o.agents.length], [1, 1])
  assert.deepEqual([two.c.o.callsOf('agent.resume'), ...typedOrShown(two.c)], [[], [], [], []])
})

// --- a fresh report, «Ждёт тебя», the limit: as before ------------------------------------------------------------------

test('#117: the agent gone with a fresh report — resumed with its session as before, no message; Orca shows it «done» and the hand-in goes by the report', async () => {
  const { gh, c, agent } = await working()
  const session = agent.sessionId as string
  reported(gh, 'c'.repeat(40))
  await gone(c, gh, agent)
  assert.deepEqual(c.o.callsOf('agent.launch'), [])
  assert.deepEqual(c.o.callsOf('agent.resume'), [{ workspaceId: 'ws-1', agent: 'claude', sessionId: session }])
  assert.deepEqual(c.o.chats.get(session), [ASSIGNMENT])
  assert.deepEqual(typedOrShown(c), [[], [], []])
  // The resumed Claude opened its chat and waits: Orca shows it «done» — its report is fresh, the work is handed in.
  const [now] = live(c)
  now.state = 'done'
  await round(c, gh)
  await round(c, gh)
  const run = await runOf(c)
  assert.deepEqual([run.state, run.tests?.sha, run.handed?.sha], ['testing', 'c'.repeat(40), 'c'.repeat(40)])
})

test('#117: a task in «Ждёт тебя» whose agent is gone — no start again by the rounds; the answer from the panel resumes it with its session and types the answer, as before', async () => {
  const { gh, c, agent } = await working()
  c.o.ask(agent.terminalId, ['Какой адрес отправителя писать?'])
  await round(c, gh)
  assert.deepEqual([(await runOf(c)).state, labels(gh, 44)], ['waiting', [Q, B].sort()])
  c.o.stopAgent(agent.terminalId)
  for (let i = 0; i < 3; i++) {
    c.clock.now += LIMITS.missingMs
    await round(c, gh)
  }
  assert.deepEqual([c.o.callsOf('agent.launch'), c.o.callsOf('agent.resume')], [[], []])
  const outcome = await c.runs.answer(PROJECT, { repo: 'acme/my-shop', number: 44, text: 'noreply@example.test', login: 'owner' })
  assert.equal(outcome.done, true)
  assert.deepEqual(c.o.callsOf('agent.resume'), [{ workspaceId: 'ws-1', agent: 'claude', sessionId: agent.sessionId }])
  assert.deepEqual(c.o.callsOf('agent.launch'), [])
  assert.deepEqual(c.o.messages.map((m) => m.text), ['noreply@example.test'])
})

test('#117: an agent that keeps going away is started again three times in a row, never two at once; the fourth time the task is blocked with the same words as before', async () => {
  const { gh, c, agent } = await working()
  let last = agent
  for (let i = 0; i < LIMITS.restarts; i++) {
    await gone(c, gh, last)
    assert.equal(live(c).length, 1)
    last = live(c)[0]
  }
  // Its session (the first start again), then the assignment and the message (its session did not go on, then none).
  assert.deepEqual(c.o.callsOf('agent.launch').map((p) => p.prompt), [MESSAGE, `${MESSAGE} ${ASSIGNMENT}`, `${MESSAGE} ${ASSIGNMENT}`])
  await gone(c, gh, last)
  assert.deepEqual([c.o.callsOf('agent.launch').length, c.o.callsOf('agent.resume').length, labels(gh, 44)], [LIMITS.restarts, 0, [Q, B].sort()])
  assert.equal(
    bodies(gh, 44).at(-1),
    `🤖 Агент задачи останавливался ${LIMITS.restarts + 1} раз подряд, плагин запускал его снова той же сессией. Посмотрите его терминал в рабочем месте «#44 Письмо о доставке» и снимите метку \`agent:blocked\`.`
  )
})
