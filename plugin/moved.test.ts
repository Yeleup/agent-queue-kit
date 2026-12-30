// `orca plugin test`: a person drags the tab of a task's agent into another workspace of Orca (task #164; take.ts, moved) —
// possible since Orca 1.4.327, which then lists the agent only there, with the same session and process. The plugin finds
// it there and leads the task on with that one agent: its question, the owner's answer, «Открыть агента», «Остановить»,
// going on after an error or a hung command. Gone from every workspace — it goes on as before (#117, #142, #159); Orca
// did not say where the agents are — nothing is started in that round. The hand-in of such an agent, the plugin's
// messages to it and what follows the merge: plugin/deliver.test.ts.
//
// Only names of take.ts older than the task are used here: on the code before it these tests fail by what the plugin
// does. GitHub, git and Orca are stand-ins (plugin/fixtures/stand.ts); the issues, names and messages are invented.
import { assert, test } from 'orca/testing'
import { issue, type FakeGitHub } from './fixtures/github.ts'
import { mainOf, type FakeAgent } from './fixtures/orca.ts'
import { ASSIGNMENT, MIN, PROJECT, TITLE, bodies, closingTabs, computer, ended, github, hangs, labels, prompts, round, runOf, shows, working, type Computer } from './fixtures/stand.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED } from './queue.ts'
import { COMMAND_MESSAGES, CONTINUE_MESSAGE, ERROR_MESSAGE, LIMITS, runKey } from './take.ts'

const WORKING = [LABEL_QUEUED, LABEL_ACTIVE].sort()
const BLOCKED = [LABEL_QUEUED, LABEL_BLOCKED].sort()
const QUESTION = ['Какой формат даты показывать в письме:', 'ДД.ММ.ГГГГ или ГГГГ-ММ-ДД?']
/** Where the tab goes: the main checkout, another workspace of the project, a workspace of another project. */
const PLACES = { 'the main checkout': 'ws-main', 'another workspace of the project': 'ws-other', 'another project': 'ws-blog' } as const
/** A workspace nobody's tab is in, open in Orca's window. */
const WINDOW = 'ws-docs'

/** The task #44 at work, its agent's tab still in the task's workspace; other workspaces beside it. */
async function atWork(options: Parameters<typeof working>[0] = {}): Promise<{ gh: FakeGitHub; c: Computer; agent: FakeAgent }> {
  const s = await working(options)
  const at = (id: string, projectId: string, path: string) => ({ ...mainOf(projectId, path, id), id })
  s.c.o.mains.push(at('ws-other', 'p1', '/work/wt/other'), at('ws-blog', 'p2', '/work/blog'), at(WINDOW, 'p3', '/work/docs'))
  s.c.o.focused = WINDOW
  return s
}

/** As atWork, the tab of the agent moved to `to`. */
async function movedTo(to: string, options: Parameters<typeof working>[0] = {}): Promise<{ gh: FakeGitHub; c: Computer; agent: FakeAgent }> {
  const s = await atWork(options)
  s.c.o.moveTab(s.agent.terminalId, to)
  return s
}

/** The plugin restarts: Orca and its workspaces stay. */
function restarted(c: Computer, gh: FakeGitHub): Computer {
  const { mains } = c.o
  const again = computer(gh, c.o, c.clock, c.asked)
  c.o.mains = mains
  return again
}

/** Orca's event of an agent, from the workspace its tab is in. */
async function event(c: Computer, a: FakeAgent, state: FakeAgent['state']): Promise<void> {
  a.state = state
  await c.runs.status({ workspaceId: a.workspaceId, workspaceListId: a.workspaceId, terminalId: a.terminalId, sessionId: a.sessionId as string, state })
}

/** Two rounds as far apart as an agent must be missing to count as gone. */
async function twoRounds(c: Computer, gh: FakeGitHub): Promise<void> {
  await round(c, gh)
  c.clock.now += LIMITS.missingMs
  await round(c, gh)
}

/** No agent was started or resumed since the first one, and it is the only one of the task. */
function alone(c: Computer, agent: FakeAgent, message?: string): void {
  assert.deepEqual([c.o.agents.map((a) => a.terminalId), c.o.callsOf('agent.launch').length, c.o.callsOf('agent.resume').length], [[agent.terminalId], 0, 0], message)
}

// --- the test Orca ---------------------------------------------------------------------------------------------------

test('the test Orca moves a tab: the workspace it left lists it no more — neither the agent nor the terminal —, the new one does; the same terminal and session; only there is its session running for agent.resume, and it outlives the workspace it left', async () => {
  const { c, agent } = await atWork()
  const call = c.o.orca.host.call.bind(c.o.orca.host)
  const agentsOf = async (workspaceId: string) => (await call('agents.list', { workspaceId })).agents.map((a) => [a.terminalId, a.sessionId])
  const terminalsOf = async (workspaceId: string) => (await call('terminal.list', { workspaceId })).terminals.map((t) => t.id)
  const row = [agent.terminalId, agent.sessionId]
  assert.deepEqual([await agentsOf('ws-1'), await terminalsOf('ws-1'), await agentsOf('ws-main'), await terminalsOf('ws-main')], [[row], [agent.terminalId], [], []])
  c.o.moveTab(agent.terminalId, 'ws-main')
  assert.deepEqual([await agentsOf('ws-1'), await terminalsOf('ws-1'), await agentsOf('ws-main'), await terminalsOf('ws-main')], [[], [], [row], [agent.terminalId]])
  // A terminal of the plugin moves the same way.
  const { terminalId } = await call('terminal.create', { workspaceId: 'ws-1', title: 'x' })
  c.o.moveTab(terminalId, 'ws-blog')
  assert.deepEqual([await terminalsOf('ws-1'), await terminalsOf('ws-blog')], [[], [terminalId]])
  assert.throws(() => c.o.moveTab('term-unknown', 'ws-main'))
  assert.throws(() => c.o.moveTab(agent.terminalId, 'ws-unknown'))
  // Orca looks for the running agent of a session only in the workspace it is asked for: a second one starts elsewhere.
  const ask = { agent: 'claude' as const, sessionId: agent.sessionId as string }
  assert.deepEqual(await call('agent.resume', { workspaceId: 'ws-main', ...ask }), { terminalId: agent.terminalId, started: false })
  assert.equal((await call('agent.resume', { workspaceId: 'ws-1', ...ask })).started, true)
  assert.equal(c.o.agents.length, 2)
  // The workspace removed: the agent in it ends, the one whose tab moved out does not.
  const path = c.o.workspaces.find((w) => w.id === 'ws-1')!.path
  await call('terminal.create', { workspaceId: 'ws-main', title: 'x', command: `echo "aq-check-1-"start; (orca worktree rm --worktree 'path:${path}' --json) && echo "aq-check-1-"pass || echo "aq-check-1-"fail` })
  assert.deepEqual([c.o.workspaces.length, c.o.agents.map((a) => a.terminalId)], [0, [agent.terminalId]])
})

// --- found where its tab went ----------------------------------------------------------------------------------------

for (const [name, to] of Object.entries(PLACES)) {
  test(`#164: the tab of a working agent moved to ${name} — two rounds 30 seconds apart and more start no second agent: the task goes on with the same one by its session`, async () => {
    const { gh, c, agent } = await movedTo(to)
    await twoRounds(c, gh)
    alone(c, agent)
    for (let k = 0; k < 4; k++) {
      c.clock.now += MIN
      await round(c, gh)
    }
    alone(c, agent)
    const run = await runOf(c)
    assert.deepEqual([run.state, run.sessionId, run.terminalId, run.agentState, run.missingSince, run.workspaceId], ['launched', agent.sessionId, agent.terminalId, 'working', null, 'ws-1'])
    assert.deepEqual([labels(gh, 44), bodies(gh, 44).filter((b) => b.startsWith('🤖')).length], [WORKING, 2])
    // The rounds keep its state as they keep that of an agent in the task's workspace, and told once where it is.
    assert.equal(c.o.logs.filter((l) => l.includes(`in another workspace of Orca (${to})`)).length, 1)
    // The person moves it on, and back: the same agent still.
    c.o.moveTab(agent.terminalId, WINDOW)
    await twoRounds(c, gh)
    c.o.moveTab(agent.terminalId, 'ws-1')
    await twoRounds(c, gh)
    alone(c, agent)
    // The window was never switched for it.
    assert.deepEqual([c.o.callsOf('workspace.open').length, c.o.settled()], [0, WINDOW])
  })
}

test('#164: Orca or the plugin restarted, the tab still in another workspace — the agent is found there by its session, in a terminal of another id', async () => {
  const { gh, c, agent } = await movedTo('ws-blog')
  await round(c, gh)
  // Its turn was over before the restart: nothing was cut off (a turn cut off — plugin/request.test.ts, task #167).
  await ended(c, agent, 'success')
  c.o.focused = 'ws-blog'
  c.o.restart()
  const again = restarted(c, gh)
  await twoRounds(again, gh)
  const [back] = c.o.agents
  assert.notEqual(back.terminalId, agent.terminalId)
  alone(again, back)
  assert.deepEqual([(await runOf(again)).terminalId, (await runOf(again)).sessionId], [back.terminalId, agent.sessionId])
})

test('#164: only by its session or its terminal — another agent of its kind in another workspace is not the task\'s; a workspace of another computer is not asked', async () => {
  const { gh, c, agent } = await atWork()
  c.o.agents.push({ ...agent, terminalId: 'term-person', sessionId: 'session-person', workspaceId: 'ws-main' })
  c.o.mains.push({ ...mainOf('p4', '/srv/remote', 'remote'), id: 'ws-remote', hostId: 'ssh:box' })
  c.o.stopAgent(agent.terminalId)
  await twoRounds(c, gh)
  assert.deepEqual(prompts(c), [CONTINUE_MESSAGE])
  assert.equal(c.o.agents.filter((a) => a.workspaceId === 'ws-1').length, 1)
  assert.equal(c.o.callsOf('agents.list').filter((p) => p.workspaceId === 'ws-remote').length, 0)
})

test('#164: the tab of another task\'s agent moved to the workspace of a task whose agent did not report yet — it is not taken for that task\'s, by a round or by its event', async () => {
  const { gh, c, agent } = await atWork()
  // The task #45 is taken, its agent there silent: Orca does not list it yet.
  gh.issues.push(issue(45, 'Отчёт за неделю', [LABEL_QUEUED]))
  c.o.silent = true
  await round(c, gh)
  assert.equal((await c.runs.get('p1', 45))?.workspaceId, 'ws-2')
  const own = (await c.runs.get('p1', 45))?.terminalId
  // Its terminal is not known either, as after a restart that lost Orca's answer.
  await c.o.orca.storage.set(runKey('p1', 45), { ...(await c.runs.get('p1', 45)), terminalId: null } as never)
  c.o.moveTab(agent.terminalId, 'ws-2')
  // The other task's agent hands in and is no longer followed by its events: they are still not of this task.
  await c.o.orca.storage.set(runKey('p1', 44), { ...(await runOf(c)), state: 'testing' } as never)
  await event(c, agent, 'working')
  await c.o.orca.storage.set(runKey('p1', 44), { ...(await runOf(c)), state: 'launched' } as never)
  await round(c, gh)
  const other = await c.runs.get('p1', 45)
  assert.notEqual(other?.sessionId, agent.sessionId)
  assert.notEqual(other?.terminalId, agent.terminalId)
  assert.equal((await runOf(c)).sessionId, agent.sessionId)
  c.o.appear(own as string)
  await round(c, gh)
  assert.equal((await c.runs.get('p1', 45))?.terminalId, own)
})

// --- gone, or not told -----------------------------------------------------------------------------------------------

test('#164: the agent is in no workspace — it goes on as before: in two rounds 30 seconds apart, once, in the same chat (#117); one moved before it was gone too', async () => {
  for (const moved of [false, true]) {
    const { gh, c, agent } = await atWork()
    if (moved) {
      c.o.moveTab(agent.terminalId, 'ws-blog')
      await round(c, gh)
    }
    c.o.stopAgent(agent.terminalId)
    await round(c, gh)
    assert.deepEqual(prompts(c), [])
    c.clock.now += LIMITS.missingMs
    await round(c, gh)
    assert.deepEqual([prompts(c), c.o.agents.map((a) => [a.workspaceId, a.sessionId])], [[CONTINUE_MESSAGE], [['ws-1', agent.sessionId]]])
    assert.deepEqual(c.o.chats.get(agent.sessionId as string), [ASSIGNMENT, CONTINUE_MESSAGE])
    await twoRounds(c, gh)
    assert.equal(prompts(c).length, 1)
  }
})

test('#164: Orca did not say where the agents are — its workspaces not listed, listed in part, or one of them silent —: no second agent in that round; once it says, a gone agent goes on', async () => {
  const silence: Record<string, [(c: Computer) => void, (c: Computer) => void]> = {
    'no list of the workspaces': [(c) => void (c.o.workspaceLists = 'fails'), (c) => void (c.o.workspaceLists = 'whole')],
    'a part of the workspaces': [(c) => void (c.o.workspaceLists = 'part'), (c) => void (c.o.workspaceLists = 'whole')],
    'a silent workspace': [(c) => void c.o.silentAgents.add('ws-blog'), (c) => c.o.silentAgents.clear()],
    'the silent workspace of the task': [(c) => void c.o.silentAgents.add('ws-1'), (c) => c.o.silentAgents.clear()]
  }
  for (const [name, [begin, end]] of Object.entries(silence)) {
    for (const lives of [true, false]) {
      const { gh, c, agent } = await movedTo('ws-blog')
      if (!lives) c.o.stopAgent(agent.terminalId)
      begin(c)
      for (let k = 0; k < 4; k++) {
        await round(c, gh)
        c.clock.now += LIMITS.missingMs
      }
      assert.deepEqual([c.o.callsOf('agent.launch').length, c.o.callsOf('agent.resume').length, (await runOf(c)).state, labels(gh, 44)], [0, 0, 'launched', WORKING], name)
      end(c)
      await twoRounds(c, gh)
      if (lives) alone(c, agent, name)
      else assert.deepEqual([prompts(c), c.o.agents.length], [[CONTINUE_MESSAGE], 1], name)
    }
  }
})

test('#164: one workspace silent, the agent in another one that answers — it is found', async () => {
  const { gh, c, agent } = await movedTo('ws-blog')
  c.o.silentAgents.add('ws-other')
  await twoRounds(c, gh)
  alone(c, agent)
  assert.equal((await runOf(c)).missingSince, null)
})

test('#164: a task given back to the queue whose moved agent still runs keeps that agent; Orca did not say where it is — none starts, the next round asks again', async () => {
  const { gh, c, agent } = await movedTo('ws-main')
  gh.issues[0].labels = [{ name: LABEL_QUEUED }, { name: LABEL_BLOCKED }]
  await round(c, gh)
  c.o.silentAgents.add('ws-blog')
  c.o.moveTab(agent.terminalId, 'ws-blog')
  gh.issues[0].labels = [{ name: LABEL_QUEUED }]
  gh.unlabeled[44] = { [LABEL_ACTIVE]: [gh.clock()] }
  assert.equal(await round(c, gh), true)
  alone(c, agent)
  assert.equal((await runOf(c)).state, 'claimed')
  c.o.silentAgents.clear()
  await round(c, gh)
  await round(c, gh)
  alone(c, agent)
  assert.deepEqual([(await runOf(c)).state, (await runOf(c)).terminalId, c.o.callsOf('workspace.create').length], ['launched', agent.terminalId, 1])
})

test('#164: the task\'s workspace deleted after the tab moved out — its agent, which Orca leaves alive there, is closed before one starts in the new workspace; not closed — none starts', async () => {
  for (const closes of [true, false]) {
    const { gh, c, agent } = await movedTo('ws-main')
    c.o.workspaces = []
    await round(c, gh)
    assert.deepEqual([labels(gh, 44), c.o.agents.length], [BLOCKED, 1])
    if (!closes) c.o.outcome = (line) => (line.includes('orca terminal close') ? 'fail' : 'pass')
    gh.issues[0].labels = [{ name: LABEL_QUEUED }]
    gh.unlabeled[44] = { [LABEL_ACTIVE]: [gh.clock()] }
    c.clock.now += MIN
    await round(c, gh)
    if (!closes) {
      alone(c, agent)
      continue
    }
    assert.deepEqual(c.o.agents.map((a) => [a.terminalId === agent.terminalId, a.workspaceId]), [[false, c.o.workspaces[0].id]])
    await twoRounds(c, gh)
    assert.deepEqual([c.o.agents.length, (await runOf(c)).terminalId, (await runOf(c)).sessionId], [1, c.o.agents[0].terminalId, c.o.agents[0].sessionId])
  }
})

// --- the task goes on with it ----------------------------------------------------------------------------------------

test('#164: the moved agent asks — by its event, or found by a round —: «Ждёт тебя» with its question; the answer from the panel opens the workspace it is in and comes into the same chat', async () => {
  for (const seen of ['event', 'round']) {
    const { gh, c, agent } = await movedTo('ws-blog')
    await round(c, gh)
    c.o.ask(agent.terminalId, QUESTION, 'waiting')
    if (seen === 'event') await event(c, agent, 'waiting')
    else await round(c, gh)
    assert.deepEqual([(await runOf(c)).state, (await runOf(c)).question?.text, labels(gh, 44)], ['waiting', QUESTION.join('\n'), BLOCKED], seen)
    await twoRounds(c, gh)
    alone(c, agent, seen)
    assert.equal((await c.runs.answer(PROJECT, { repo: 'acme/my-shop', number: 44, text: 'ДД.ММ.ГГГГ', login: 'owner' })).done, true, seen)
    assert.deepEqual([c.o.messages, c.o.callsOf('workspace.open'), c.o.focused], [[{ terminalId: agent.terminalId, text: 'ДД.ММ.ГГГГ' }], [{ workspaceId: 'ws-blog' }], 'ws-blog'], seen)
    assert.deepEqual([(await runOf(c)).state, labels(gh, 44), bodies(gh, 44).at(-1)], ['launched', WORKING, 'ДД.ММ.ГГГГ'], seen)
    alone(c, agent, seen)
  }
})

test('#164: the moved agent answered in its chat takes its task back to work, by its event or by a round', async () => {
  for (const seen of ['event', 'round']) {
    const { gh, c, agent } = await movedTo('ws-main')
    c.o.ask(agent.terminalId, QUESTION, 'waiting')
    await event(c, agent, 'waiting')
    agent.state = 'working'
    if (seen === 'event') await event(c, agent, 'working')
    else await round(c, gh)
    assert.deepEqual([(await runOf(c)).state, labels(gh, 44)], ['launched', WORKING], seen)
    alone(c, agent, seen)
  }
})

test('#164: «Открыть агента» shows the moved agent where it is — also when Orca restarted and its terminal has another id, or cannot be shown: the workspace it is in', async () => {
  const { gh, c, agent } = await movedTo('ws-blog')
  await round(c, gh)
  assert.equal(await c.runs.openAgent('p1', 44), true)
  assert.deepEqual([c.o.callsOf('terminal.focus'), c.o.callsOf('workspace.open'), c.o.settled()], [[{ terminalId: agent.terminalId }], [], 'ws-blog'])
  c.o.focused = WINDOW
  c.o.restart([agent])
  assert.equal(await c.runs.openAgent('p1', 44), true)
  assert.deepEqual([c.o.callsOf('terminal.focus').at(-1), c.o.settled()], [{ terminalId: c.o.agents[0].terminalId }, 'ws-blog'])
  c.o.focused = WINDOW
  c.o.agents[0].unnamed = true
  assert.equal(await c.runs.openAgent('p1', 44), true)
  assert.deepEqual([c.o.callsOf('workspace.open'), c.o.settled()], [[{ workspaceId: 'ws-blog' }], 'ws-blog'])
})

test('#164: «Остановить» closes the terminal of the moved agent, whatever Orca\'s window shows; one that does not close is not said to be stopped', async () => {
  for (const closes of [true, false]) {
    const { gh, c } = await movedTo('ws-blog')
    if (!closes) c.o.outcome = (line) => (line.includes('orca terminal close') ? 'fail' : 'pass')
    assert.equal((await c.runs.stop('p1', 44, 'owner')).state, 'stopped')
    assert.deepEqual([c.o.agents.length, labels(gh, 44)], [closes ? 0 : 1, BLOCKED])
    assert.equal(bodies(gh, 44).at(-1)?.includes('Агент задачи остановлен'), closes, bodies(gh, 44).at(-1))
    assert.deepEqual([c.o.callsOf('workspace.open'), c.o.settled(), closingTabs(c).filter((t) => !t.closed).length], [[], WINDOW, 0])
    await twoRounds(c, gh)
    assert.deepEqual([prompts(c), c.o.agents.length], [[], closes ? 0 : 1])
  }
})

test('#164: the moved agent stopped with an error, or its background command hung — its terminal closed where it is, the same chat goes on, one agent; not closed — no second one', async () => {
  const CASES = {
    error: async (c: Computer, gh: FakeGitHub, agent: FakeAgent) => {
      c.clock.now += 1000
      shows(c, agent, ['⏺ Пишу тест.', '  ⎿  API Error: Connection error.'])
      await ended(c, agent, 'failure')
      c.clock.now += MIN
      await round(c, gh)
      return ERROR_MESSAGE
    },
    hung: async (c: Computer, gh: FakeGitHub, agent: FakeAgent) => {
      await hangs(c, gh, agent)
      return COMMAND_MESSAGES.hung
    }
  }
  for (const [name, due] of Object.entries(CASES)) {
    for (const closes of [true, false]) {
      const { gh, c, agent } = await movedTo('ws-blog')
      if (!closes) c.o.outcome = (line) => (line.includes('orca terminal close') ? 'fail' : 'pass')
      const message = await due(c, gh, agent)
      if (!closes) {
        alone(c, agent, name)
        continue
      }
      assert.deepEqual([prompts(c), c.o.agents.map((a) => [a.workspaceId, a.sessionId])], [[message], [['ws-1', agent.sessionId]]], name)
      assert.deepEqual(c.o.chats.get(agent.sessionId as string), [ASSIGNMENT, message], name)
      assert.deepEqual([c.o.callsOf('workspace.open'), c.o.settled()], [[], WINDOW], name)
    }
  }
})

test('#164: a restart while the terminal of the moved agent was being closed — it is still there: closed again, then the same chat goes on, never beside it', async () => {
  const { gh, c, agent } = await movedTo('ws-blog')
  c.clock.now += 1000
  await ended(c, agent, 'failure')
  c.clock.now += MIN
  const cut = c.o.cut((method, params) => method === 'terminal.close' && params.terminalId === agent.terminalId)
  void round(c, gh)
  await cut
  const again = restarted(c, gh)
  await twoRounds(again, gh)
  assert.deepEqual([prompts(again), c.o.agents.map((a) => [a.workspaceId, a.sessionId])], [[ERROR_MESSAGE], [['ws-1', agent.sessionId]]])
})
