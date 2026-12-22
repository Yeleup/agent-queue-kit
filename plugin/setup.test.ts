// `orca plugin test`: the agent of a task starts only in a workspace Orca prepared (task #108). A project whose
// orca.yaml asks Orca to start the agent after the setup (`setupAgentStartupPolicy: wait-for-setup`): Orca answers
// `workspace.create` at once with the agent's terminal, where its wrapper waits for the setup, and lists the agent only
// once its hooks report. The case of that computer: the setup failed, Orca did not start the agent — and the plugin took
// it for an agent gone and started another one —; Claude Code on its first screen (a computer where it never ran), after
// a setup that passed. Also a long setup, the first setup of a project on a computer, and Orca's wait that ran out; and
// (task #125) the mark of the task whose terminal showed Orca's «Setup finished», which `queue.readiness` names. And
// (task #138) a setup Orca skipped though orca.yaml asks for it: the agent of the first launch stopped, its terminal
// closed, the task blocked, the skip kept as the last event of the project's setup; what is no skip — «Setup finished»
// without the line of the wait, a history without the start of the launch, a project without the setup before the
// agent —; the agent that appears after 30 s of silence; another agent of the same kind beside a late one.
//
// Only what the plugin had before the task is used here (Runs, LIMITS, runKey, the queue's switch), so these checks
// fail on the code before it by what the plugin does, not by a name it lacks. GitHub, git and Orca are stand-ins
// (plugin/fixtures/github.ts, plugin/fixtures/orca.ts); the issues, names and computers are invented.
import { assert, test } from 'orca/testing'
import { configOf, fakeGit, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { FIRST_SCREEN_LINES, ORCA_PASSED, fakeOrca, type FakeOrca } from './fixtures/orca.ts'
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

// --- (task #138) the setup Orca skipped --------------------------------------------------------------------------------

/** orca.yaml of a project that asks Orca for a setup before the agent of a new workspace (invented). */
const ORCA_YAML = 'scripts:\n  setup: |\n    make worktree-setup\nsetupAgentStartupPolicy: wait-for-setup\n'
const WT = '/work/wt'

/** A computer whose Orca skips the setup orca.yaml of the workspaces of tasks `numbers` asks for (`yaml`): the agent of a
 *  new workspace starts at once, its terminal showing the shell's line of its launch and no word of a setup. */
async function skipping(gh: FakeGitHub, numbers: number[], options: { yaml?: string | null; silent?: boolean; clock?: { now: number } } = {}): Promise<Computer> {
  const c = await computer(gh, { prepared: true, clock: options.clock })
  Object.assign(c.o, { waitForSetup: false, skipsSetup: true, silent: options.silent ?? false })
  if (options.yaml !== null) for (const n of numbers) gh.files[`${WT}/agent-issue-${n}/orca.yaml`] = options.yaml ?? ORCA_YAML
  return c
}
/** The comment of a task whose setup Orca skipped before the consent of this computer (task #138, task #144). */
const skippedText = (owner: string, workspace: string) =>
  `🤖 Orca не подготовила рабочее место «${workspace}» на компьютере ${owner}: подготовка (setup в orca.yaml) не одобрена на этом компьютере. Агент остановлен — его терминал закрыт. Одобрите подготовку в панели Agent Queue («Одобрить и продолжить» на экране задачи или «Одобрить подготовку» в карточке «Готовность к работе ИИ»): плагин сам удалит пустое рабочее место, создаст новое с подготовкой и запустит агента.`
const closedTerminals = (c: Computer) => c.o.callsOf('terminal.close').map((p) => p.terminalId)
const event = async (c: Computer) => (await c.o.orca.storage.get(setupSeenKey('p1'))) as { state: string; number: number; at: number } | null

test('#138: orca.yaml asks for a setup before the agent, the agent of the first launch appeared and its terminal, read from the start of the launch, has no word of Orca on a setup — its terminal closed, the task blocked, the issue told without what the terminal showed, the skip kept for queue.readiness', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await skipping(gh, [44])
  assert.equal(await round(c, gh), true)
  const run = await runOf(c, 44)
  const origin = run.terminalId as string
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.equal(bodies(gh, 44).at(-1), skippedText(run.owner, 'agent-issue-44'))
  // Nothing of what the terminal showed goes to GitHub; no «Запустил агента».
  assert.ok(!bodies(gh, 44).some((b) => b.includes('--orca-flags') || b.includes('$ ')))
  assert.deepEqual(launched(gh, 44), [])
  // Only the terminal of the first launch is closed: no agent is left there, none started.
  assert.deepEqual(closedTerminals(c), [origin])
  assert.deepEqual([c.o.agents.length, started(c)], [0, []])
  assert.deepEqual(await event(c), { state: 'skipped', number: 44, at: NOW })
  assert.deepEqual([run.state, run.halt], ['blocked', { kind: 'skipped', workspace: 'agent-issue-44', closed: true }])
  // Screen A3: «Задача остановлена» by the last part of the workspace's path; the setup «пропущено», the agent stopped.
  const view = c.runs.viewOf(run, null)
  assert.deepEqual(view.halt, { kind: 'skipped', workspace: 'agent-issue-44', closed: true })
  assert.deepEqual(
    view.steps.filter((s) => s.step === 'setup' || s.step === 'code').map((s) => [s.step, s.state, s.skipped]),
    [
      ['setup', 'stopped', true],
      ['code', 'stopped', true]
    ]
  )
  // Freed, the workspace still there: no agent there — the same block again.
  free(gh, 44)
  await rounds(c, gh, 3)
  assert.deepEqual([started(c), c.o.callsOf('workspace.create').length, labels(gh, 44)], [[], 1, [Q, B].sort()])
  assert.equal(bodies(gh, 44).at(-1), skippedText(run.owner, 'agent-issue-44'))
  assert.equal(bodies(gh, 44).filter((b) => b.startsWith('🤖 Orca не подготовила рабочее место')).length, 2)
})

test('#138: «Setup finished» in the terminal without Orca\'s line of the wait — no skip: the task goes on as before', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await skipping(gh, [44], { silent: true })
  await round(c, gh)
  const origin = (await runOf(c, 44)).terminalId as string
  c.o.screens.set(origin, [...(c.o.screens.get(origin) ?? []), ORCA_PASSED])
  c.o.appear(origin)
  await rounds(c, gh, 2)
  assert.deepEqual([labels(gh, 44), closedTerminals(c), c.o.agents.length], [[Q, A].sort(), [], 1])
  assert.equal(launched(gh, 44).length, 1)
  assert.notEqual((await event(c))?.state, 'skipped')
})

test('#138: a history without the start of the launch — its oldest lines gone, or Claude Code drew its screen over them — no skip', async () => {
  for (const history of ['gone', 'drawn over'] as const) {
    const gh = github([issue(44, 'Письмо о доставке', [Q])])
    const c = await skipping(gh, [44], { silent: true })
    await round(c, gh)
    const origin = (await runOf(c, 44)).terminalId as string
    const lines = c.o.screens.get(origin) ?? []
    // More lines than Orca gives (2000), or the agent's own screen alone, as Claude Code leaves it on Orca 1.4.311.
    c.o.screens.set(origin, history === 'gone' ? [...lines, ...Array.from({ length: 2100 }, (_, i) => `line ${i}`)] : [' ✻ Welcome to Claude Code!', '', '> '])
    c.o.appear(origin)
    await rounds(c, gh, 2)
    assert.deepEqual([history, labels(gh, 44), closedTerminals(c), c.o.agents.length], [history, [Q, A].sort(), [], 1])
    assert.equal(await event(c), null)
  }
})

test('#138: an agent that appears later than 30 s of silence is checked the same way — the skip stops it then', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await skipping(gh, [44], { silent: true })
  await round(c, gh)
  const run = await runOf(c, 44)
  const origin = run.terminalId as string
  // Silent for 40 s: the plugin follows it as before (it counts as seen, «Запустил агента» posted) — the silence is
  // no appearance: no stop, no skip kept.
  c.clock.now += 40_000
  await round(c, gh)
  assert.deepEqual([labels(gh, 44), closedTerminals(c), (await runOf(c, 44)).seen, launched(gh, 44).length], [[Q, A].sort(), [], true, 1])
  assert.equal(await event(c), null)
  // Then its hooks report: the same check.
  c.o.appear(origin)
  c.clock.now += 10_000
  await round(c, gh)
  assert.deepEqual([labels(gh, 44), closedTerminals(c), started(c)], [[Q, B].sort(), [origin], []])
  assert.equal(bodies(gh, 44).at(-1), skippedText(run.owner, 'agent-issue-44'))
  assert.equal((await event(c))?.state, 'skipped')
})

test('#138: Claude Code\'s first screen after 30 s of silence still blocks the task first; passed and freed, the agent appears — and the skip stops it', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await skipping(gh, [44], { silent: true })
  await round(c, gh)
  const run = await runOf(c, 44)
  const origin = run.terminalId as string
  c.clock.now += 40_000
  await round(c, gh)
  assert.equal((await runOf(c, 44)).seen, true)
  c.o.screens.set(origin, [...(c.o.screens.get(origin) ?? []), ...FIRST_SCREEN_LINES])
  c.clock.now += 10_000
  await round(c, gh)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.ok(bodies(gh, 44).at(-1)!.startsWith(`🤖 Claude Code на компьютере ${run.owner} запущен впервые`))
  assert.deepEqual(closedTerminals(c), [])
  c.o.passFirstScreen(origin)
  free(gh, 44)
  await rounds(c, gh, 2)
  assert.deepEqual([labels(gh, 44), closedTerminals(c), started(c)], [[Q, B].sort(), [origin], []])
  assert.equal(bodies(gh, 44).at(-1), skippedText(run.owner, 'agent-issue-44'))
})

test('#138: the link to the first launch confirmed only by its own terminal — an agent of the same kind picked before it (pick) or an event of the same workspace (status) is never closed, and no skip is kept; the late agent of the first launch is', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await skipping(gh, [44], { silent: true })
  await round(c, gh)
  const origin = (await runOf(c, 44)).terminalId as string
  // Another Claude of the workspace (started by someone in it) reports first: its event, then the round's list.
  c.o.agents.push({ terminalId: 'term-other', agent: 'claude', state: 'working', sessionId: 'session-other', workspaceId: 'ws-1', command: 'claude' })
  await c.runs.status({ workspaceId: 'ws-1', terminalId: 'term-other', state: 'working' })
  await rounds(c, gh, 2)
  assert.equal((await runOf(c, 44)).terminalId, 'term-other')
  assert.deepEqual([labels(gh, 44), closedTerminals(c), await event(c)], [[Q, A].sort(), [], null])
  // The agent of the first launch appears late: its terminal is the one closed.
  c.o.appear(origin)
  await rounds(c, gh, 1)
  assert.deepEqual([labels(gh, 44), closedTerminals(c)], [[Q, B].sort(), [origin]])
  assert.deepEqual(
    c.o.agents.map((a) => a.terminalId),
    ['term-other']
  )
  assert.equal((await runOf(c, 44)).terminalId, origin)
  assert.equal((await event(c))?.number, 44)
})

test('#138: no skip without wait-for-setup or without scripts.setup in orca.yaml of the workspace — the task goes on as before', async () => {
  const cases: [string, string | null][] = [
    ['без wait-for-setup', 'scripts:\n  setup: |\n    make worktree-setup\n'],
    ['без scripts.setup', 'scripts:\n  archive: |\n    exit 0\nsetupAgentStartupPolicy: wait-for-setup\n'],
    ['без orca.yaml', null]
  ]
  for (const [name, yaml] of cases) {
    const gh = github([issue(44, 'Письмо о доставке', [Q])])
    const c = await skipping(gh, [44], { yaml })
    await rounds(c, gh, 3)
    assert.deepEqual([name, labels(gh, 44), closedTerminals(c), c.o.agents.length, launched(gh, 44).length], [name, [Q, A].sort(), [], 1, 1])
    assert.equal(await event(c), null)
  }
})

test('#138: the last event of the setup of the project on this computer counts — a setup passed after a skip wipes it out, and a skip after a passed setup', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Отчёт за неделю', [Q])])
  const c = await skipping(gh, [44, 46])
  await round(c, gh)
  assert.deepEqual(await event(c), { state: 'skipped', number: 44, at: NOW })
  // Orca runs the setup again (its setting fixed): #45 is prepared, «Setup finished» read.
  Object.assign(c.o, { waitForSetup: true, skipsSetup: false })
  c.clock.now += MIN
  await round(c, gh)
  c.o.endSetup('ws-2', 0)
  await rounds(c, gh, 2)
  const passed = await event(c)
  assert.deepEqual([passed?.state, passed?.number], ['passed', 45])
  // And skipped again at #46, queued then.
  Object.assign(c.o, { waitForSetup: false, skipsSetup: true })
  gh.issues.push(issue(46, 'Скидка', [Q]))
  await rounds(c, gh, 1)
  const last = await event(c)
  assert.deepEqual([last?.state, last?.number], ['skipped', 46])
})

test('#138: the terminal of the agent could not be closed — the task is blocked all the same, the issue says that the agent may have gone on without the setup; a terminal Orca closes only in the workspace its window shows is closed once the workspace is shown', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await skipping(gh, [44])
  const call = c.o.orca.host.call.bind(c.o.orca.host)
  ;(c.o.orca.host as { call: typeof call }).call = (async (method: string, params?: Record<string, unknown>) => {
    if (method === 'terminal.close') throw Object.assign(new Error('the terminal is not of this plugin'), { code: 'action_failed' })
    return call(method as never, params as never)
  }) as typeof call
  await round(c, gh)
  const run = await runOf(c, 44)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.ok(bodies(gh, 44).at(-1)!.includes('его терминал закрыть не удалось: агент мог продолжить работу без подготовки, закройте его терминал сами'))
  assert.deepEqual(run.halt, { kind: 'skipped', workspace: 'agent-issue-44', closed: false })
  // Orca of the other kind: it closes the agent once its workspace is shown.
  const other = github([issue(44, 'Письмо о доставке', [Q])])
  const shown = await skipping(other, [44])
  shown.o.closeOnlyFocused = true
  await round(shown, other)
  assert.deepEqual([labels(other, 44), shown.o.agents.length, shown.o.focused], [[Q, B].sort(), 0, 'ws-1'])
  assert.deepEqual((await runOf(shown, 44)).halt, { kind: 'skipped', workspace: 'agent-issue-44', closed: true })
})

test('#138: a task agent:readiness whose setup Orca skipped stops the same way', async () => {
  const gh = github([issue(44, 'Рабочее место для ИИ', [Q, 'agent:readiness'])])
  const c = await skipping(gh, [44])
  await round(c, gh)
  assert.deepEqual(labels(gh, 44), [Q, B, 'agent:readiness'].sort())
  assert.ok(bodies(gh, 44).at(-1)!.startsWith('🤖 Orca не подготовила рабочее место «agent-issue-44»'))
})
