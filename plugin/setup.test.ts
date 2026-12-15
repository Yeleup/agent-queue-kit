// `orca plugin test`: the agent of a task starts only in a workspace Orca prepared (task #108). A project whose
// orca.yaml asks Orca to start the agent after the setup (`setupAgentStartupPolicy: wait-for-setup`): Orca answers
// `workspace.create` at once with the agent's terminal, where its wrapper waits for the setup, and lists the agent only
// once its hooks report. The case of that computer: the setup failed, Orca did not start the agent — and the plugin took
// it for an agent gone and started another one —; Claude Code on its first screen (a computer where it never ran), after
// a setup that passed. Also a long setup, the first setup of a project on a computer, and Orca's wait that ran out; and
// (task #125) the mark of the task whose terminal showed Orca's «Setup finished», which `queue.readiness` names.
//
// Only what the plugin had before the task is used here (Runs, LIMITS, runKey, the queue's switch), so these checks
// fail on the code before it by what the plugin does, not by a name it lacks. GitHub, git and Orca are stand-ins
// (plugin/fixtures/github.ts, plugin/fixtures/orca.ts); the issues, names and computers are invented.
import { assert, test } from 'orca/testing'
import { configOf, fakeGit, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { fakeOrca, type FakeOrca } from './fixtures/orca.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED, mayTakeNew, queueEnabled, setQueueEnabled, type GhIssue } from './queue.ts'
import { LIMITS, Runs, runKey, type Run } from './take.ts'
import { setupSeenKey } from './readiness.ts'

const Q = LABEL_QUEUED
const A = LABEL_ACTIVE
const B = LABEL_BLOCKED
const MAIN = '/work/my-shop'
const PROJECT = { id: 'p1', name: 'my-shop', path: MAIN }
const NOW = Date.parse('2026-12-14T09:00:00Z')
const MIN = 60_000

function github(issues: GhIssue[]): FakeGitHub {
  const config = configOf('plugin')
  const gh = fakeGitHub({ files: { [`${MAIN}/.agent-queue/config.json`]: config } })
  gh.git = fakeGit({ [MAIN]: config })
  gh.issues = issues
  return gh
}

type Computer = { o: FakeOrca; runs: Runs; clock: { now: number } }

/** One computer with Orca and the plugin, on the shared GitHub, whose project asks Orca to start the agent after the
 *  setup. `prepared`: the setup of the project passed on it before (the plugin's own mark of it). */
async function computer(gh: FakeGitHub, options: { prepared?: boolean; clock?: { now: number } } = {}): Promise<Computer> {
  const o = fakeOrca()
  o.waitForSetup = true
  const clock = options.clock ?? { now: NOW }
  const runs = new Runs(o.orca, gh.sys, {
    now: () => clock.now,
    fetch: async () => ({ status: 404, text: async () => '' }),
    changed: () => undefined,
    wait: async () => undefined,
    models: async () => ({})
  })
  o.branch = (projectId, name) => runs.branchFor(projectId, name)
  o.launchHook = (event) => runs.launches.apply(event)
  if (options.prepared) await o.orca.storage.set('prepared:p1', NOW - 86_400_000)
  return { o, runs, clock }
}

const readOf = (gh: FakeGitHub, at: number) => ({
  issues: gh.issues.filter((i) => !gh.closed.has(i.number)),
  states: Object.fromEntries([...gh.closed].map((n) => [n, 'CLOSED'])) as Record<number, string>,
  login: gh.login,
  at
})
const round = (c: Computer, gh: FakeGitHub) => c.runs.round(PROJECT, readOf(gh, c.clock.now), () => mayTakeNew(gh.sys, c.o.orca.storage, PROJECT))
/** Rounds of the worker a minute apart, for `minutes`. */
async function rounds(c: Computer, gh: FakeGitHub, minutes: number): Promise<void> {
  for (let i = 0; i < minutes; i++) {
    c.clock.now += MIN
    await round(c, gh)
  }
}

const labels = (gh: FakeGitHub, n: number) => gh.issues.find((i) => i.number === n)!.labels.map((l) => l.name).sort()
const bodies = (gh: FakeGitHub, n: number) => gh.thread(n).map((c) => c.body)
const launched = (gh: FakeGitHub, n: number) => bodies(gh, n).filter((b) => b.startsWith('🤖 Запустил агента задачи'))
const runOf = async (c: Computer, n: number) => (await c.runs.get('p1', n)) as Run
/** The owner takes `agent:blocked` off. */
const free = (gh: FakeGitHub, n: number) => {
  const i = gh.issues.find((x) => x.number === n)!
  i.labels = i.labels.filter((l) => l.name !== B)
}
/** Every agent Orca was asked to start or resume. */
const started = (c: Computer) => [...c.o.callsOf('agent.launch'), ...c.o.callsOf('agent.resume')]

// --- (а) the setup failed ----------------------------------------------------------------------------------------------

test('#108 (а): the setup failed and Orca did not start the agent — the plugin starts none, says nothing of a launch, blocks the task with the exit code, the workspace and the computer; freed, it is blocked again', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await computer(gh, { prepared: true })
  assert.equal(await round(c, gh), true)
  const owner = (await runOf(c, 44)).owner
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  // Orca made the workspace and answered with the agent's terminal: the agent has not started yet.
  assert.deepEqual(launched(gh, 44), [])
  c.o.endSetup('ws-1', 1)
  await rounds(c, gh, 3)
  assert.deepEqual(started(c), [])
  assert.deepEqual(launched(gh, 44), [])
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  const why = bodies(gh, 44).at(-1)!
  assert.equal(
    why,
    `🤖 Подготовка рабочего места «#44 Письмо о доставке» не прошла (код 1) на компьютере ${owner}, агента не запускал. Посмотрите терминал Setup в этом рабочем месте. Когда причина устранена, удалите рабочее место и снимите метку \`agent:blocked\`: плагин создаст новое, и Orca подготовит его заново.`
  )
  // Nothing of what the terminals showed goes to GitHub.
  assert.ok(!why.includes('Setup failed') && !why.includes('setup.sh'))
  // The owner takes the label off, the workspace still there: no agent there, the same block again.
  free(gh, 44)
  await rounds(c, gh, 3)
  assert.deepEqual([started(c), c.o.callsOf('workspace.create').length, launched(gh, 44)], [[], 1, []])
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.equal(bodies(gh, 44).at(-1), why)
  assert.equal(c.o.agents.filter((a) => !a.exited).length, 0)
})

test('#108 (а): Orca\'s wait for the setup ran out (2 h) — no agent, the task blocked with exit 124', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await computer(gh, { prepared: true })
  await round(c, gh)
  c.clock.now += LIMITS.setupMs - MIN
  await round(c, gh)
  assert.deepEqual([started(c), labels(gh, 44)], [[], [Q, A].sort()])
  c.o.setupTimesOut('ws-1')
  await rounds(c, gh, 2)
  assert.deepEqual([started(c), launched(gh, 44), labels(gh, 44)], [[], [], [Q, B].sort()])
  assert.ok(bodies(gh, 44).at(-1)!.startsWith('🤖 Подготовка рабочего места «#44 Письмо о доставке» не прошла (код 124: Orca не дождалась её конца за 2 ч)'))
})

test('#108 (а), пункт 4: the setup failed on a computer where it never passed for the project — the task goes back to the queue, the queue is switched off here, this computer takes no task of the project', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Отчёт за неделю', [Q])])
  const c = await computer(gh)
  await round(c, gh)
  const owner = (await runOf(c, 44)).owner
  c.o.endSetup('ws-1', 1)
  await round(c, gh)
  assert.deepEqual([started(c), launched(gh, 44)], [[], []])
  // Back in the queue: agent:in-progress off, never agent:blocked.
  assert.deepEqual(labels(gh, 44), [Q])
  assert.equal(
    bodies(gh, 44).at(-1),
    `🤖 На компьютере ${owner} проект не подготовить: подготовка рабочего места «#44 Письмо о доставке» не прошла (код 1), а на этом компьютере она ещё ни разу не проходила; агента не запускал. Вернул задачу в очередь: её возьмёт другой компьютер. Этот компьютер задач проекта больше не берёт, пока на нём не включат очередь.`
  )
  assert.equal(await queueEnabled(c.o.orca.storage, 'p1'), false)
  const card = (await c.o.orca.storage.get('unprepared:p1')) as { number: number; title: string; code: number }
  assert.deepEqual([card.number, card.title, card.code], [44, 'Письмо о доставке', 1])
  // This computer takes nothing of the project now: neither #44 nor #45.
  await rounds(c, gh, 3)
  assert.deepEqual([c.o.callsOf('workspace.create').length, started(c)], [1, []])
  assert.deepEqual([labels(gh, 44), labels(gh, 45)], [[Q], [Q]])
  // Another computer, where the project was prepared, takes #44.
  const other = await computer(gh, { prepared: true, clock: c.clock })
  assert.equal(await round(other, gh), true)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  assert.notEqual((await runOf(other, 44)).owner, owner)
  // The owner switches the queue on here again: the card goes, the computer takes tasks again.
  await setQueueEnabled(c.o.orca.storage, 'p1', true)
  assert.equal(await c.o.orca.storage.get('unprepared:p1'), null)
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 45), [Q, A].sort())
})

// --- (б) Claude Code's first screen --------------------------------------------------------------------------------

test('#108 (б): the setup passed, Claude Code stands on its first screen — no agent started again, the task blocked; the owner passes the screen and frees the task: the same agent in the same terminal', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await computer(gh)
  c.o.firstRun = true
  await round(c, gh)
  const owner = (await runOf(c, 44)).owner
  const terminal = c.o.agents[0].terminalId
  c.o.endSetup('ws-1', 0)
  await rounds(c, gh, 5)
  assert.deepEqual([started(c), c.o.agents.length], [[], 1])
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.equal(
    bodies(gh, 44).at(-1),
    `🤖 Claude Code на компьютере ${owner} запущен впервые и ждёт ответа на своём первом экране. Откройте терминал агента в рабочем месте «#44 Письмо о доставке», пройдите первый запуск и снимите метку \`agent:blocked\`: агент получит задачу в том же терминале.`
  )
  // The setup passed: the queue of the project stays on here.
  assert.equal(await queueEnabled(c.o.orca.storage, 'p1'), true)
  // The owner frees it before passing the screen: blocked again, the same words, still no agent started.
  free(gh, 44)
  await rounds(c, gh, 2)
  assert.deepEqual([started(c), c.o.agents.length, labels(gh, 44)], [[], 1, [Q, B].sort()])
  assert.equal(bodies(gh, 44).filter((b) => b.startsWith('🤖 Claude Code на компьютере')).length, 2)
  // Passed, then freed: the plugin leads the agent of that terminal — no second one.
  c.o.passFirstScreen(terminal)
  free(gh, 44)
  await rounds(c, gh, 3)
  assert.deepEqual([started(c), c.o.agents.length, c.o.callsOf('workspace.create').length], [[], 1, 1])
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  const run = await runOf(c, 44)
  assert.deepEqual([run.state, run.terminalId], ['launched', terminal])
  assert.equal(launched(gh, 44).length, 1)
})

test('#108 (б): the owner passes the first screen before taking the label off — the plugin finds that agent, starts none', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await computer(gh, { prepared: true })
  c.o.firstRun = true
  await round(c, gh)
  const terminal = c.o.agents[0].terminalId
  c.o.endSetup('ws-1', 0)
  await rounds(c, gh, 2)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  c.o.passFirstScreen(terminal)
  await rounds(c, gh, 2)
  free(gh, 44)
  await rounds(c, gh, 2)
  assert.deepEqual([started(c), c.o.agents.length, labels(gh, 44)], [[], 1, [Q, A].sort()])
  assert.equal((await runOf(c, 44)).terminalId, terminal)
})

// --- (в) a long setup ----------------------------------------------------------------------------------------------

test('#108 (в): a setup of an hour and a half — the agent is not taken for gone: no agent started or resumed, no block; then the agent Orca starts is the task\'s, and «Запустил агента» comes once', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await computer(gh, { prepared: true })
  await round(c, gh)
  await rounds(c, gh, 90)
  assert.deepEqual([started(c), c.o.agents.length, labels(gh, 44), launched(gh, 44)], [[], 1, [Q, A].sort(), []])
  assert.equal((await runOf(c, 44)).state, 'launched')
  c.o.endSetup('ws-1', 0)
  await rounds(c, gh, 3)
  assert.deepEqual([started(c), c.o.agents.length, labels(gh, 44)], [[], 1, [Q, A].sort()])
  assert.equal(launched(gh, 44).length, 1)
  assert.equal((await runOf(c, 44)).terminalId, c.o.agents[0].terminalId)
})

// --- «Готовность к работе ИИ» (#125): «прошла» only by Orca's own line -------------------------------------------------

test('#125: the plugin keeps the task whose agent\'s terminal showed Orca\'s «Setup finished» — for queue.readiness; a setup that goes on or failed is no such mark', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Отчёт за неделю', [Q])])
  const c = await computer(gh, { prepared: true })
  await round(c, gh)
  await rounds(c, gh, 5)
  assert.equal(await c.o.orca.storage.get(setupSeenKey('p1')), null)
  c.clock.now += MIN
  c.o.endSetup('ws-1', 0)
  await rounds(c, gh, 2)
  const seen = (await c.o.orca.storage.get(setupSeenKey('p1'))) as { number: number; at: number }
  assert.equal(seen.number, 44)
  assert.ok(seen.at > NOW && seen.at <= c.clock.now, JSON.stringify(seen))
  // A setup that failed on another computer leaves no mark there.
  const other = github([issue(46, 'Скидка', [Q])])
  const failed = await computer(other, { prepared: true })
  await round(failed, other)
  failed.o.endSetup('ws-1', 3)
  await rounds(failed, other, 3)
  assert.equal(await failed.o.orca.storage.get(setupSeenKey('p1')), null)
})

// --- (г) the first setup of a project on a computer ----------------------------------------------------------------

test('#108 (г): while the first setup of the project on this computer goes on, no other task of it is taken; once it passed, the next one is', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Отчёт за неделю', [Q])])
  const c = await computer(gh)
  await round(c, gh)
  await rounds(c, gh, 10)
  assert.deepEqual([c.o.callsOf('workspace.create').length, labels(gh, 45)], [1, [Q]])
  c.o.endSetup('ws-1', 0)
  await rounds(c, gh, 2)
  assert.equal(c.o.callsOf('workspace.create').length, 2)
  assert.deepEqual(labels(gh, 45), [Q, A].sort())
})

test('#108 (г): the first setup failed — the task back in the queue, and the other task of the project not taken here either', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Отчёт за неделю', [Q])])
  const c = await computer(gh)
  await round(c, gh)
  await rounds(c, gh, 2)
  c.o.endSetup('ws-1', 2)
  await rounds(c, gh, 3)
  assert.deepEqual([c.o.callsOf('workspace.create').length, labels(gh, 44), labels(gh, 45)], [1, [Q], [Q]])
  const run = await c.o.orca.storage.get(runKey('p1', 44))
  assert.equal((run as Run).state as string, 'returned')
})
