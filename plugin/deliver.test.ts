// `orca plugin test`: steps 4–6 of a task the plugin runs (plugin/deliver.ts) — the hand-in
// of the agent, the full tests in the plugin's terminal of the task's workspace, the check of the report against
// «Готово, когда», the PR and its merge as `agent-queue merge` merges it, the main checkout and the steps after the
// merge in a terminal of Orca, the notification and the removal of the workspace; the returns to the agent and the
// requests to update the branch; the hand-in of a task a round reached by a list read before its agent went back to work
// (#97), and of one an earlier version left blocked here while its issue is in progress. Orca's window shows another
// workspace meanwhile, and Orca, as the real one, types a plugin's text only into a terminal of the workspace open there:
// the plugin's terminals open with their line. Git is real (a bare origin, the main checkout and the task's worktree:
// plugin/fixtures/repo.ts), and so is the merge of a PR on that origin (plugin/fixtures/pulls.ts); GitHub's issues and
// Orca are stand-ins (plugin/fixtures/github.ts, plugin/fixtures/orca.ts). The issues, names and commands are invented.
import { afterEach, assert, test } from 'orca/testing'
import { join } from 'node:path'
import { configOf, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { ENDED_LINES, fakeOrca, type FakeOrca } from './fixtures/orca.ts'
import { withPulls, type Pulls } from './fixtures/pulls.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import { readdir } from 'node:fs/promises'
import { ATTEMPTS_DIR, DELIVER_LIMITS, afterLine, afterMergePlan, bannerLine, markedLine, prBody, testsLine } from './deliver.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED, mayTakeNew } from './queue.ts'
import type { RunResult, Sys } from './sys.ts'
import { LIMITS, REPORT_PATH, Runs, promptOf, runKey, type Run } from './take.ts'
import type { TaskView } from './protocol.ts'
import { LABEL_READINESS, READINESS_KEY, type Verdict } from './readiness.ts'

const Q = LABEL_QUEUED
const A = LABEL_ACTIVE
const B = LABEL_BLOCKED
const OWNER = 'plugin:aaaa1111'
const TITLE = 'Письмо о доставке'
const NOW = Date.parse('2026-12-12T10:30:00Z')
const POINT = 'Письмо уходит клиенту после доставки.'
const BODY = `Письмо после доставки заказа.\n\n## Готово, когда\n\n- ${POINT}\n`
const CLAIM = '🤖 Взял в работу (plugin:aaaa1111). Ветка: `agent/issue-44`. Плагин Agent Queue, попытка 20261212T100000Z-1a2b3c4d.'
const AFTER = [
  { run: ['make migrate'], if_changed: ['db'] },
  { run: ['make restart-mail'], if_changed: ['app.txt'] },
  { note: 'Проверьте письмо на тестовом ящике.' },
  { note: 'Миграции влиты: проверьте базу.', if_changed: ['db'] },
  { run: ['make cache-clear', 'make warm'] }
]

let open: Bench | undefined
afterEach(async () => {
  await open?.done()
  open = undefined
})

type Stand = {
  b: Bench
  W: string
  gh: FakeGitHub
  pulls: Pulls
  o: FakeOrca
  runs: Runs
  views: TaskView[]
  clock: { now: number }
  storage: Map<string, unknown>
  project: { id: string; name: string; path: string }
}

/** A project of the plugin with task #44 in progress on this computer: its workspace made, its agent working there. */
async function stand(over: { afterMerge?: unknown[]; tests?: unknown; files?: Record<string, string> } = {}): Promise<Stand> {
  const config = configOf('plugin', { tests: 'tests' in over ? over.tests : { full: 'make test' }, after_merge: over.afterMerge ?? AFTER })
  open = await bench({ base: 'master', files: { '.agent-queue/config.json': config, ...(over.files ?? { 'app.txt': 'v1\n', 'mail.txt': 'привет\n' }) } })
  const b = open
  const W = join(b.root, 'wt', 'agent-issue-44')
  await b.git(b.main, 'worktree', 'add', '--quiet', '-b', 'agent/issue-44', W, 'origin/master')
  const gh = fakeGitHub()
  gh.issues = [issue(44, TITLE, [Q, A], { body: BODY, comments: [{ body: CLAIM, at: '2026-12-12T10:00:00Z' }] })]
  const pulls = withPulls(gh, b.sys, b.origin)
  const storage = new Map<string, unknown>()
  const o = fakeOrca({ storage })
  o.workspaces.push(
    { id: 'ws-main', kind: 'worktree', name: 'my-shop', projectId: 'p1', path: b.main, branch: 'master', hostId: 'local' },
    { id: 'ws-1', kind: 'worktree', name: `#44 ${TITLE}`, projectId: 'p1', path: W, branch: 'agent/issue-44', hostId: 'local' },
    { id: 'ws-9', kind: 'worktree', name: 'blog', projectId: 'p2', path: join(b.root, 'blog'), branch: 'main', hostId: 'local' }
  )
  // The owner looks at another project in Orca's window: neither the task's workspace nor the main checkout is open.
  o.focused = 'ws-9'
  o.agents.push({ terminalId: 'term-1', agent: 'claude', state: 'working', sessionId: 'session-1', workspaceId: 'ws-1', command: 'claude' })
  o.chats.set('session-1', [promptOf(44, '/work/task.md')])
  storage.set('machine', OWNER)
  const run: Run = {
    projectId: 'p1',
    repo: 'acme/my-shop',
    main: b.main,
    base: 'master',
    number: 44,
    title: TITLE,
    url: 'https://github.com/acme/my-shop/issues/44',
    owner: OWNER,
    attempt: '20261212T100000Z-1a2b3c4d',
    agent: 'claude',
    agentLabel: 'Claude',
    dataRule: 'Только придуманные данные.',
    branch: 'agent/issue-44',
    claimedAt: NOW - 3600_000,
    pictureAt: null,
    picture: null,
    task: '/work/task.md',
    workspaceId: 'ws-1',
    requestedAt: NOW - 3600_000,
    createdAt: NOW - 3600_000,
    path: W,
    terminalId: 'term-1',
    sessionId: 'session-1',
    seen: true,
    agentState: 'working',
    missingSince: null,
    restarts: 0,
    tries: 0,
    report: null,
    state: 'launched',
    reason: null,
    stopped: null,
    turns: 0,
    handed: null,
    returns: 0,
    updates: 0,
    tests: null,
    reviewed: null,
    merge: null,
    after: null
  }
  storage.set(runKey('p1', 44), run)
  const clock = { now: NOW }
  const views: TaskView[] = []
  const runs = new Runs(o.orca, pulls.sys, { now: () => clock.now, fetch: async () => ({ status: 404, text: async () => '' }), changed: (v) => views.push(v), wait: async () => undefined })
  o.launchHook = (event) => runs.launches.apply(event)
  return { b, W, gh, pulls, o, runs, views, clock, storage, project: { id: 'p1', name: 'my-shop', path: b.main } }
}

/** The agent commits a change in the task's worktree, pushes it and writes its report of that commit. */
async function work(s: Stand, file = 'app.txt', text = 'v2\n', met = true): Promise<string> {
  await s.b.write(join(s.W, file), text)
  await s.b.git(s.W, 'add', '-A')
  await s.b.git(s.W, 'commit', '--quiet', '-m', `письмо: ${file}`)
  await s.b.git(s.W, 'push', '--quiet', '--force', 'origin', 'HEAD:agent/issue-44')
  const sha = (await s.b.git(s.W, 'rev-parse', 'HEAD')).trim()
  await report(s, sha, met)
  return sha
}

const gitPath = async (s: Stand, path: string) => (await s.b.git(s.W, 'rev-parse', '--path-format=absolute', '--git-path', path)).trim()
/** The reports in the archive of attempts, and whether a report waits in its place. */
async function attempts(s: Stand): Promise<{ archived: string[]; report: boolean }> {
  const archived = await readdir(await gitPath(s, ATTEMPTS_DIR)).catch(() => [] as string[])
  return { archived: archived.sort(), report: (await s.b.sys.readText(await gitPath(s, REPORT_PATH))) !== null }
}

async function report(s: Stand, sha: string, met = true, evidence = 'тест mail.test::sends after delivery'): Promise<void> {
  const path = await gitPath(s, REPORT_PATH)
  await s.b.write(
    path,
    JSON.stringify({ issue: 44, sha, section: 'Готово, когда', points: [{ text: POINT, met, evidence }], picture: null }, null, 2)
  )
}

/** The agent's turn ends: Orca's events of its session, from the terminal and the workspace it is in now. */
async function done(s: Stand): Promise<void> {
  const a = s.o.agents[0]
  for (const state of ['working', 'done'] as const) {
    Object.assign(a, { state, late: 0 })
    await s.runs.status({ workspaceId: a.workspaceId, workspaceListId: a.workspaceId, terminalId: a.terminalId, sessionId: a.sessionId as string, state })
  }
}

/** The worker's timer: the terminals of the task read again, a few times. */
async function ticks(s: Stand, n = 12): Promise<void> {
  for (let i = 0; i < n; i++) await s.runs.tick()
}

const readOf = (gh: FakeGitHub, at: number) => ({
  issues: gh.issues.filter((i) => !gh.closed.has(i.number)),
  states: Object.fromEntries([...gh.closed].map((n) => [n, 'CLOSED'])) as Record<number, string>,
  login: gh.login,
  at
})
/** The worker's read of the queue at `at` as GitHub answered it then: a copy, the label changes after it not in it. */
const listed = (gh: FakeGitHub, at: number): ReturnType<typeof readOf> => JSON.parse(JSON.stringify(readOf(gh, at)))
/** A round of the worker: by the list read at its start, or by `read`, read earlier. */
const round = (s: Stand, read = readOf(s.gh, s.clock.now)) => s.runs.round(s.project, read, null)
const bodies = (s: Stand) => s.gh.thread(44).map((c) => c.body)
const labels = (s: Stand) => s.gh.issues[0].labels.map((l) => l.name).sort()
const runOf = async (s: Stand) => (await s.runs.get('p1', 44)) as Run
const originHas = async (s: Stand, sha: string) => (await s.b.sys.run('git', ['merge-base', '--is-ancestor', sha, 'refs/heads/master'], { cwd: s.b.origin })).code === 0
const short = (sha: string) => sha.slice(0, 7)
const testsTerminals = (s: Stand) => s.o.terminals.filter((t) => t.title === 'Тесты #44 · плагин')
const afterTerminals = (s: Stand) => s.o.terminals.filter((t) => t.title === 'После слияния #44 · плагин')
/** The prompts the agent was started again with: Orca types nothing outside its open workspace, so a message to the agent
 *  comes with a new start of its chat (task #167) — the message alone; anew, the prompt that names its assignment after it. */
const launches = (s: Stand) => s.o.callsOf('agent.launch').map((p) => String(p.prompt))
/** The agent's turn ends as Orca's list of agents shows it (the rounds read it there). */
const idle = (s: Stand) => {
  for (const a of s.o.agents) if (a.workspaceId === 'ws-1') a.state = 'done'
}
const started = (s: Stand, sha: string) => `🤖 Полные тесты на \`${short(sha)}\`: \`make test\` в терминале «Тесты #44 · плагин» рабочего места задачи (${OWNER}).`

// --- the whole way ------------------------------------------------------------------------------------------------------

test('the agent hands in while Orca shows another workspace: the full tests in a terminal of the task\'s workspace opened with their line, the check, the PR merged as the kit merges it, the main checkout, the steps after the merge, «#44 влито», the workspace removed', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  const sha = await work(s)
  await done(s)
  // The tests run in a terminal of their own in the task's workspace, on that commit, opened with their line: the mark
  // of its start, the banner, the command, the mark of its exit code.
  const tests = s.o.terminal('Тесты #44 · плагин')
  assert.ok(tests)
  assert.equal(tests.workspaceId, 'ws-1')
  assert.equal(tests.sent.length, 1)
  const mark = /^echo "(aq-check-[a-z0-9]+)-"start; /.exec(tests.sent[0])?.[1]
  assert.equal(tests.sent[0], `echo "${mark}-"start; echo 'agent-queue: полные тесты на ${short(sha)}'; (make test) && echo "${mark}-"pass || echo "${mark}-"fail`)
  // Its start seen, the issue says so.
  await ticks(s, 1)
  assert.equal(bodies(s).at(-1), started(s, sha))
  let view = s.views.at(-1)!
  assert.deepEqual(
    [view.state, view.steps.map((x) => x.state), view.steps[3].sha, view.tests?.state],
    ['testing', ['done', 'done', 'done', 'active', 'pending', 'pending'], sha, 'running']
  )
  // The tests end green: the report checked, the PR made and merged, the issue closed.
  s.o.finish(tests.id, 'pass')
  await ticks(s)
  const comments = bodies(s)
  assert.ok(comments.includes(`🤖 Полные тесты на \`${short(sha)}\` зелёные: \`make test\`, меньше минуты, терминал «Тесты #44 · плагин».`), comments.join('\n'))
  assert.ok(comments.includes(`🤖 Самопроверка: 1 из 1 пунктов на ${sha} — сверил плагин Agent Queue по отчёту агента и своему полному прогону.`))
  assert.ok(comments.includes('🤖 PR #101: https://github.com/acme/my-shop/pull/101'))
  const pr = s.pulls.prs[0]
  assert.deepEqual([pr.number, pr.state, pr.base, pr.head, pr.mergedHead, pr.title], [101, 'MERGED', 'master', 'agent/issue-44', sha, TITLE])
  // The section «Самопроверка» the plugin made, with its own full run on the same commit.
  assert.ok(pr.body.includes(['## Самопроверка', '', '```text', `Задача #44, коммит ${short(sha)}, пункты «Готово, когда»: 1 из 1`, `✓ ${POINT}`, '  тест mail.test::sends after delivery', '', `Полный прогон: \`make test\` — зелёный, плагин Agent Queue на ${short(sha)}`, '```'].join('\n')), pr.body)
  assert.ok(pr.body.includes('- письмо: app.txt'))
  assert.ok(pr.body.trimEnd().endsWith('Closes #44'))
  assert.equal(await originHas(s, sha), true)
  assert.equal(s.gh.closed.has(44), true)
  assert.deepEqual(labels(s), [Q])
  // The branch on origin is gone; the main checkout moved forward to the merge.
  assert.equal((await s.b.sys.run('git', ['rev-parse', '--verify', '-q', 'refs/heads/agent/issue-44'], { cwd: s.b.origin })).code, 1)
  const master = (await s.b.git(s.b.origin, 'rev-parse', 'refs/heads/master')).trim()
  assert.equal((await s.b.git(s.b.main, 'rev-parse', 'HEAD')).trim(), master)
  assert.equal(pr.mergeCommit, master)
  // The steps after the merge that apply, in the order of the config, in a terminal of the main checkout opened with
  // their line, each with the mark of its exit code; then Orca removes the task's workspace there.
  const after = s.o.terminal('После слияния #44 · плагин')
  assert.ok(after)
  assert.equal(after.workspaceId, 'ws-main')
  const q = `'${s.b.main}'`
  const m = /^echo "(aq-check-[a-z0-9]+)-"start; /.exec(after.sent[0])?.[1]
  const marked = (line: string, k: string) => `${line} && echo "${m}-${k}-"pass || echo "${m}-${k}-"fail`
  assert.deepEqual(after.sent, [
    [
      `echo "${m}-"start`,
      marked(`(cd ${q} && make restart-mail)`, '0'),
      marked(`(cd ${q} && make cache-clear)`, '1'),
      marked(`(cd ${q} && make warm)`, '2'),
      marked(`(orca worktree rm --worktree 'path:${s.W}' --run-hooks --json)`, 'rm')
    ].join('; ')
  ])
  assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), false)
  // All green — every step with exit code 0, the workspace removed —: the terminal of the steps is closed (#124).
  assert.equal(after.closed, true)
  assert.deepEqual([(await runOf(s)).after?.planned, (await runOf(s)).after?.tab], [true, 'closed'])
  // Nothing was typed, no window switched; one terminal of the tests, still open.
  assert.deepEqual([s.o.callsOf('terminal.sendText').length, s.o.callsOf('workspace.open').length, s.o.focused], [0, 0, 'ws-9'])
  assert.deepEqual(testsTerminals(s).map((t) => t.closed), [false])
  assert.deepEqual(s.o.notifications, [{ title: '#44 влито', body: TITLE }])
  assert.equal(
    bodies(s).at(-1),
    [
      `🤖 Влито: PR #101 (merge-коммит \`${short(master)}\`) в \`master\` — плагин Agent Queue (${OWNER}).`,
      '',
      `- Полные тесты на \`${short(sha)}\` зелёные, самопроверка сверена с «Готово, когда».`,
      `- Основная копия: обновлена до \`${short(master)}\` (fast-forward).`,
      '- После слияния: `make restart-mail` — выполнена; `make cache-clear` — выполнена; `make warm` — выполнена.',
      '- Проверьте письмо на тестовом ящике.',
      '- Ветка `agent/issue-44` удалена.',
      `- Рабочее место задачи «#44 ${TITLE}» убрано (Orca, \`orca worktree rm --run-hooks\`).`
    ].join('\n')
  )
  view = s.views.at(-1)!
  assert.deepEqual([view.status, view.state, view.steps.map((x) => x.state), view.steps[5].pr], ['merged', 'merged', ['done', 'done', 'done', 'done', 'done', 'done'], 101])
  // Nothing more on the next rounds and ticks: one merge, one final comment, one comment of the start of the tests.
  const count = bodies(s).length
  await round(s)
  await ticks(s, 3)
  assert.equal(bodies(s).length, count)
  assert.equal(bodies(s).filter((b) => b === started(s, sha)).length, 1)
  assert.equal(s.pulls.prs.length, 1)
})

// --- a round by a list read before the task changed (#99) -----------------------------------------------------------------

const QUESTION = ['Какой текст письма оставить:', '«Заказ доставлен» или «Ваш заказ у вас»?']
const event = (s: Stand, state: 'working' | 'waiting' | 'done') => s.runs.status({ workspaceId: 'ws-1', terminalId: 'term-1', sessionId: 'session-1', state })
const edits = (s: Stand) => s.gh.calls.filter((a) => a[0] === 'issue' && a[1] === 'edit').length

test('#97: the round read the list while the task waited, then the answer in the agent\'s chat took it back to work, then the round reached it — it stays at work, and the agent\'s new report goes to the full tests', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  // The agent asked: «Ждёт тебя», agent:blocked.
  s.o.ask('term-1', QUESTION, 'waiting')
  await event(s, 'waiting')
  assert.deepEqual([(await runOf(s)).state, labels(s)], ['waiting', [Q, B].sort()])
  // A. The round reads the list: the task still blocked.
  const read = listed(s.gh, s.clock.now)
  assert.deepEqual(read.issues[0].labels.map((l) => l.name).sort(), [Q, B].sort())
  // 1–3. The owner answers in the agent's chat, it works again: agent:in-progress on, agent:blocked off, «в работе».
  s.clock.now += 15_000
  s.o.agents[0].state = 'working'
  await event(s, 'working')
  assert.deepEqual([(await runOf(s)).state, labels(s)], ['launched', [Q, A].sort()])
  const comments = bodies(s).length
  const changes = edits(s)
  // C. The round reaches the task by its list from step A: the task stays at work, nothing written, no label changed.
  s.clock.now += 1_000
  await round(s, read)
  assert.deepEqual([(await runOf(s)).state, labels(s), bodies(s).length, edits(s)], ['launched', [Q, A].sort(), comments, changes])
  // The next round, by a fresh list: still at work, shown «в работе».
  s.clock.now += 60_000
  await round(s)
  assert.deepEqual([(await runOf(s)).state, labels(s), s.views.at(-1)?.status], ['launched', [Q, A].sort(), 'working'])
  // The agent ends its turn with a new report: the plugin takes the hand-in — the full tests of its commit begin.
  const sha = await work(s)
  await event(s, 'done')
  const tests = s.o.terminal('Тесты #44 · плагин')
  assert.ok(tests)
  assert.ok(tests.sent[0].includes(`agent-queue: полные тесты на ${short(sha)}`), tests.sent[0])
  assert.deepEqual([(await runOf(s)).state, (await runOf(s)).handed?.sha], ['testing', sha])
  await ticks(s, 1)
  assert.equal(bodies(s).at(-1), started(s, sha))
})

test('a task 0.2.1 left blocked here while its issue is in progress, not blocked: the next round takes it back to work — no new agent, no comment, no label — and the agent\'s new report goes to the full tests', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  const blocked = { ...(await runOf(s)), state: 'blocked' as const }
  // With agent:blocked on GitHub — alone or beside agent:in-progress — the task stays blocked, round after round.
  for (const on of [[Q, B], [Q, A, B]]) {
    s.storage.set(runKey('p1', 44), blocked)
    s.gh.issues[0].labels = on.map((name) => ({ name }))
    s.clock.now += 60_000
    await round(s)
    await round(s)
    assert.deepEqual([(await runOf(s)).state, labels(s).join(' ')], ['blocked', [...on].sort().join(' ')])
  }
  // As 0.2.1 left it: «blocked» in the plugin's data; the issue has agent and agent:in-progress without agent:blocked
  // and this computer's claim; its agent lives in the task's workspace.
  s.storage.set(runKey('p1', 44), blocked)
  s.gh.issues[0].labels = [{ name: Q }, { name: A }]
  // Its agent's events are not followed while it is blocked here.
  await event(s, 'working')
  assert.equal((await runOf(s)).state, 'blocked')
  const comments = bodies(s).length
  const changes = edits(s)
  // The next round takes it back to work: the same agent, no comment, no label changed.
  s.clock.now += 60_000
  await round(s)
  const run = await runOf(s)
  assert.deepEqual([run.state, run.reason, run.terminalId, run.sessionId], ['launched', null, 'term-1', 'session-1'])
  assert.deepEqual(
    [s.o.callsOf('agent.launch').length, s.o.callsOf('agent.resume').length, s.o.callsOf('workspace.create').length, s.o.agents.length],
    [0, 0, 0, 1]
  )
  assert.deepEqual([bodies(s).length, edits(s), labels(s)], [comments, changes, [Q, A].sort()])
  assert.equal(s.views.at(-1)?.status, 'working')
  // The agent ends its turn with a new report: the full tests of its commit begin.
  const sha = await work(s)
  await event(s, 'done')
  const tests = s.o.terminal('Тесты #44 · плагин')
  assert.ok(tests)
  assert.ok(tests.sent[0].includes(`agent-queue: полные тесты на ${short(sha)}`), tests.sent[0])
  assert.equal((await runOf(s)).state, 'testing')
})

test('a task left blocked here whose agent finished with its report meanwhile: the next round takes it back and hands the report in', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  s.storage.set(runKey('p1', 44), { ...(await runOf(s)), state: 'blocked' as const })
  // The agent commits, pushes, writes its report and ends its turn: its event is not followed while the task is
  // blocked here — no hand-in.
  const sha = await work(s)
  idle(s)
  await event(s, 'done')
  assert.deepEqual([(await runOf(s)).state, s.o.terminal('Тесты #44 · плагин')], ['blocked', undefined])
  // The next round: back to work, its agent seen done with a fresh report — the full tests begin.
  s.clock.now += 60_000
  await round(s)
  const tests = s.o.terminal('Тесты #44 · плагин')
  assert.ok(tests)
  assert.ok(tests.sent[0].includes(`agent-queue: полные тесты на ${short(sha)}`), tests.sent[0])
  assert.deepEqual([(await runOf(s)).state, s.o.callsOf('agent.launch').length, s.o.callsOf('agent.resume').length, labels(s)], ['testing', 0, 0, [Q, A].sort()])
})

// --- back to the agent ---------------------------------------------------------------------------------------------------

test('red tests: one run of a commit — each hand-in of it goes back to the agent with the same reason, no new terminal; the same chat goes on with the message; after three returns the next failure blocks it', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
  const sha = await work(s)
  const red = `полные тесты на \`${short(sha)}\` красные (\`make test\`, меньше минуты) — их вывод в терминале «Тесты #44 · плагин» рабочего места задачи`
  for (let k = 1; k <= DELIVER_LIMITS.returns; k++) {
    if (k > 1) await report(s, sha)
    await done(s)
    await ticks(s, 2)
    assert.equal(bodies(s).at(-1), `🤖 Вернул задачу агенту (${k} из ${DELIVER_LIMITS.returns}): ${red}.`)
    // Orca types nothing into the agent's chat while the window shows another workspace: the same chat goes on with the
    // message in a new terminal, the former one closed (task #167); the window stays.
    const prompt = launches(s).at(-1) ?? ''
    assert.ok(prompt.startsWith(`Agent Queue plugin: your work at ${short(sha)} goes back to you (${k} of 3): the full tests (make test) failed at ${short(sha)}`), prompt)
    assert.ok(prompt.includes('The plugin runs the full tests of a commit once: a new run needs a new commit of the branch.'), prompt)
    assert.ok(!prompt.includes(promptOf(44, '/work/task.md')), prompt)
    assert.equal(launches(s).length, k)
    assert.deepEqual(s.o.agents.map((a) => [a.workspaceId, a.sessionId]), [['ws-1', 'session-1']])
    assert.deepEqual([(await runOf(s)).state, labels(s)], ['launched', [Q, A].sort()])
    // The report of that attempt went to the archive of attempts: the agent writes a new one.
    const kept = await attempts(s)
    assert.deepEqual([kept.archived.length, kept.report], [k, false])
    assert.ok(kept.archived.every((name) => /^[0-9]{8}T[0-9]{6}Z-[0-9a-f]{7}\.json$/.test(name)), kept.archived.join(' '))
    // One terminal of the tests of the commit, left open: the comments point to its output.
    assert.deepEqual(testsTerminals(s).map((t) => t.closed), [false])
    s.clock.now += 60_000
  }
  // No report, or the same hand-in without a new turn of the agent: nothing is taken.
  await done(s)
  await round(s)
  await report(s, sha)
  await round(s)
  assert.equal(launches(s).length, DELIVER_LIMITS.returns)
  await done(s)
  await ticks(s, 2)
  assert.deepEqual(labels(s), [Q, B].sort())
  assert.equal(bodies(s).at(-1), `🤖 Задача возвращалась агенту 3 раза, и снова: ${red}. Дальше без вас не веду: посмотрите агента в рабочем месте «#44 ${TITLE}» и снимите метку \`agent:blocked\`.`)
  assert.equal(s.pulls.prs.length, 0)
  assert.equal((await runOf(s)).state, 'blocked')
  // Orca refused the text each time (the plugin tries the chat first): nothing reached it, the window stayed.
  assert.deepEqual([testsTerminals(s).length, s.o.messages.length, s.o.callsOf('workspace.open').length, s.o.focused], [1, 0, 0, 'ws-9'])
})

test('a message to the agent while Orca shows the task\'s workspace is typed into its chat: no new start of the agent', async () => {
  const s = await stand()
  s.o.focused = 'ws-1'
  s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
  const sha = await work(s)
  await done(s)
  await ticks(s, 2)
  assert.ok(s.o.messages.at(-1)!.text.startsWith(`Agent Queue plugin: your work at ${short(sha)} goes back to you (1 of 3): the full tests (make test) failed at ${short(sha)}`))
  assert.deepEqual([launches(s).length, s.o.callsOf('workspace.open').length, (await runOf(s)).terminalId], [0, 0, 'term-1'])
})

/** The agent's tab moved to another workspace of Orca (task #164). */
function movedTo(s: Stand, workspaceId: string): void {
  s.o.chats.set('session-1', [])
  s.o.moveTab('term-1', workspaceId)
}
const isClose = (text: string) => text.includes('orca terminal close')
const resumes = (s: Stand) => s.o.callsOf('agent.resume').length
const RED = (sha: string) => `Agent Queue plugin: your work at ${short(sha)} goes back to you (1 of 3): the full tests (make test) failed at ${short(sha)}`

test('#164: the tab of the agent moved to the main checkout, or to another project — it hands in there, by its event or by a round: the full tests, the check, the merge, the workspace removed as ever, all green; its tab ends with the workspace', async () => {
  for (const [to, how] of [['ws-main', 'event'], ['ws-9', 'round']] as const) {
    const s = await stand()
    movedTo(s, to)
    await round(s)
    s.clock.now += 60_000
    const sha = await work(s)
    if (how === 'event') await done(s)
    else {
      s.o.agents[0].state = 'done'
      await round(s)
    }
    assert.deepEqual(testsTerminals(s).map((t) => t.workspaceId), ['ws-1'], how)
    assert.equal(s.o.agents.length, 1)
    await ticks(s)
    assert.deepEqual([s.pulls.prs.map((p) => p.state), await originHas(s, sha)], [['MERGED'], true], how)
    const run = await runOf(s)
    assert.deepEqual([run.state, run.after?.removal, run.after?.failed, run.after?.tab, s.o.workspaces.some((w) => w.id === 'ws-1')], ['merged', 'done', [], 'closed', false], how)
    assert.ok(bodies(s).at(-1)!.includes(`- Рабочее место задачи «#44 ${TITLE}» убрано (Orca, \`orca worktree rm --run-hooks\`).`), bodies(s).at(-1))
    // Its terminal was closed before the removal; no agent of the task is left, none was started, the window stayed.
    assert.deepEqual([s.o.agents, launches(s), resumes(s), s.o.callsOf('workspace.open').length, s.o.settled()], [[], [], 0, 0, 'ws-9'], how)
    await open?.done()
  }
})

test('#164: the tab of the moved agent does not close after the merge — the workspace is removed all the same, all green', async () => {
  const s = await stand()
  movedTo(s, 'ws-main')
  s.o.outcome = (text) => (isClose(text) ? 'fail' : 'pass')
  await work(s)
  await done(s)
  await ticks(s)
  const run = await runOf(s)
  assert.deepEqual([run.state, run.after?.removal, run.after?.tab, s.o.workspaces.some((w) => w.id === 'ws-1')], ['merged', 'done', 'closed', false])
  assert.deepEqual([s.o.agents.map((a) => a.workspaceId), launches(s)], [['ws-main'], []])
})

test('#164: a message to the moved agent while Orca shows the workspace it is in is typed into its chat', async () => {
  const s = await stand()
  movedTo(s, 'ws-9')
  s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
  const sha = await work(s)
  await done(s)
  await ticks(s, 2)
  assert.deepEqual(s.o.messages.map((m) => [m.terminalId, m.text.startsWith(RED(sha))]), [['term-1', true]])
  s.clock.now += 60_000
  await round(s)
  s.clock.now += 60_000
  await round(s)
  const run = await runOf(s)
  assert.deepEqual([s.o.agents.length, launches(s), resumes(s), run.terminalId, run.sessionId, run.untold ?? null], [1, [], 0, 'term-1', 'session-1', null])
  assert.deepEqual([s.o.messages.length, s.o.callsOf('workspace.open').length], [1, 0])
})

test('#164: a message to the moved agent while Orca shows another workspace — the same chat goes on with it in the task\'s workspace, its terminal where it was closed: one agent, the window stays; its new report is handed in', async () => {
  const s = await stand()
  movedTo(s, 'ws-main')
  s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
  const sha = await work(s)
  await done(s)
  await ticks(s, 2)
  assert.deepEqual([launches(s).length, launches(s)[0]?.startsWith(RED(sha)), launches(s)[0]?.includes(promptOf(44, '/work/task.md'))], [1, true, false])
  assert.deepEqual(s.o.agents.map((a) => [a.workspaceId, a.sessionId]), [['ws-1', 'session-1']])
  assert.deepEqual(s.o.chats.get('session-1'), [launches(s)[0]])
  for (let k = 0; k < 2; k++) {
    s.clock.now += 60_000
    await round(s)
  }
  assert.deepEqual([s.o.agents.length, launches(s).length, s.o.messages.length, s.o.callsOf('workspace.open').length, s.o.settled()], [1, 1, 0, 0, 'ws-9'])
  s.o.outcome = () => 'pass'
  await work(s, 'app.txt', 'v3\n')
  await done(s)
  await ticks(s)
  assert.equal(s.pulls.prs[0]?.state, 'MERGED')
})

test('#164: a message to a moved agent that cannot go on in its session (Codex) — its terminal closed, a new launch with the assignment and the message: one agent', async () => {
  const s = await stand()
  await s.storage.set(runKey('p1', 44), { ...(await runOf(s)), agent: 'codex', agentLabel: 'Codex' })
  s.o.agents[0].agent = 'codex'
  movedTo(s, 'ws-main')
  s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
  const sha = await work(s)
  await done(s)
  await ticks(s, 2)
  assert.deepEqual([launches(s).length, launches(s)[0]?.startsWith(RED(sha)), launches(s)[0]?.endsWith(promptOf(44, '/work/task.md'))], [1, true, true])
  assert.deepEqual(s.o.agents.map((a) => a.workspaceId), ['ws-1'])
})

test('#164: a message kept, as Orca did not say where the moved agent is — not given in the middle of a turn a person began meanwhile, but after it; an agent gone by then goes on with it in its chat only after two rounds 30 seconds apart', async () => {
  for (const then of ['works', 'gone'] as const) {
    const s = await stand()
    movedTo(s, 'ws-main')
    s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
    const sha = await work(s)
    await done(s)
    s.o.silentAgents.add('ws-main')
    await ticks(s, 2)
    assert.ok((await runOf(s)).untold?.startsWith(RED(sha)), then)
    s.o.silentAgents.clear()
    if (then === 'works') s.o.agents[0].state = 'working'
    else s.o.stopAgent('term-1')
    s.clock.now += 1000
    await round(s)
    assert.deepEqual([launches(s), s.o.messages.length, (await runOf(s)).untold?.startsWith(RED(sha))], [[], 0, true], then)
    if (then === 'works') s.o.agents[0].state = 'done'
    s.clock.now += LIMITS.missingMs
    await round(s)
    for (let k = 0; k < 2; k++) {
      s.clock.now += 60_000
      await round(s)
    }
    assert.deepEqual([launches(s).length, launches(s)[0]?.startsWith(RED(sha)), s.o.agents.map((a) => [a.workspaceId, a.sessionId])], [1, true, [['ws-1', 'session-1']]], then)
    assert.equal((await runOf(s)).untold ?? null, null)
    await open?.done()
  }
})

test('#164: Orca\'s answer to the start that goes on with the message in the moved agent\'s chat is lost — the agent it started is the one, the message in its chat once; not started — it goes on as an agent gone, one agent', async () => {
  for (const made of [true, false]) {
    const s = await stand()
    movedTo(s, 'ws-main')
    s.o.screens.set('term-1', ['⏺ Готово: отчёт записан.'])
    s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
    s.o.launchFails = { made }
    const sha = await work(s)
    await done(s)
    await ticks(s, 2)
    // Not known to have it: its chat is opened first, with no message, and the end of it tells (task #167).
    for (let k = 0; k < 7; k++) {
      s.clock.now += 60_000
      await round(s)
    }
    assert.deepEqual(s.o.agents.map((a) => [a.workspaceId, a.sessionId]), [['ws-1', 'session-1']], String(made))
    // Not started: the request, not the message to go on (task #167).
    assert.deepEqual(s.o.chats.get('session-1')?.map((m) => m.startsWith(RED(sha))), [true], String(made))
    assert.deepEqual([launches(s).length, (await runOf(s)).untold ?? null, (await runOf(s)).state], [made ? 1 : 2, null, 'launched'], String(made))
    await open?.done()
  }
})

test('#164: Orca did not say where the agent is, or its terminal would not close — the message starts nothing beside it; the next round gives it, once', async () => {
  for (const why of ['silent', 'open'] as const) {
    const s = await stand()
    movedTo(s, 'ws-main')
    s.o.outcome = (text) => (text.includes('make test') || (why === 'open' && isClose(text)) ? 'fail' : 'pass')
    const sha = await work(s)
    await done(s)
    if (why === 'silent') s.o.silentAgents.add('ws-9')
    // Orca does not tell of the workspace the agent is in either.
    if (why === 'silent') s.o.silentAgents.add('ws-main')
    await ticks(s, 2)
    assert.ok(bodies(s).at(-1)!.startsWith('🤖 Вернул задачу агенту (1 из 3)'), why)
    assert.deepEqual([s.o.agents.length, launches(s), s.o.messages.length], [1, [], 0], why)
    s.clock.now += 60_000
    await round(s)
    s.clock.now += 60_000
    await round(s)
    assert.deepEqual([s.o.agents.length, launches(s), (await runOf(s)).state], [1, [], 'launched'], why)
    s.o.silentAgents.clear()
    s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
    for (let k = 0; k < 3; k++) {
      s.clock.now += 60_000
      await round(s)
    }
    assert.deepEqual([launches(s).length, launches(s)[0]?.startsWith(RED(sha)), s.o.agents.map((a) => [a.workspaceId, a.sessionId])], [1, true, [['ws-1', 'session-1']]], why)
    assert.equal(bodies(s).filter((b) => b.startsWith('🤖 Вернул задачу агенту')).length, 1, why)
    await open?.done()
  }
})

test('the agent started again with a message: the model and effort of the task in its command (task #104)', async () => {
  const s = await stand()
  await s.storage.set(runKey('p1', 44), { ...(await runOf(s)), model: 'claude-opus-5-5', effort: 'high', modelName: 'Opus 5.5', resumed: ['effort'] })
  s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
  await work(s)
  await done(s)
  await ticks(s, 2)
  assert.equal(launches(s).length, 1)
  assert.match(s.o.agents.at(-1)!.command, /^claude --resume session-1 --model claude-opus-5-5 --effort high --orca-flags -- /)
  // A new start, not a resume: nothing lost.
  assert.deepEqual(await s.runs.launchOf('p1', 44), { agent: 'Claude', model: 'Opus 5.5', effort: 'high' })
})

test('a point not met: the check of the report sends the task back; the report written anew passes and the PR is merged', async () => {
  const s = await stand()
  const sha = await work(s, 'app.txt', 'v2\n', false)
  await done(s)
  await ticks(s)
  assert.ok(bodies(s).at(-1)!.startsWith('🤖 Вернул задачу агенту (1 из 3): отчёт не сходится с «Готово, когда» задачи: points[0]: not met (met must be true)'), bodies(s).at(-1))
  assert.ok(launches(s).at(-1)!.includes('your report does not hold against «Готово, когда» of the task now: points[0]: not met'))
  assert.equal(s.pulls.prs.length, 0)
  // The agent checks the point and writes its report anew (the same commit): taken again — its green run, not a new
  // one —, merged.
  await report(s, sha, true)
  await done(s)
  await ticks(s)
  assert.equal(s.pulls.prs[0]?.state, 'MERGED')
  assert.equal(await originHas(s, sha), true)
  assert.equal(testsTerminals(s).length, 1)
  assert.equal(bodies(s).filter((b) => b.startsWith(`🤖 Полные тесты на \`${short(sha)}\` зелёные`)).length, 1)
})

test('a workspace with uncommitted files, or work not pushed, goes back to the agent before any test', async () => {
  const s = await stand()
  const sha = await work(s)
  await s.b.write(join(s.W, 'notes.tmp'), 'черновик\n')
  await done(s)
  assert.equal(bodies(s).at(-1), '🤖 Вернул задачу агенту (1 из 3): в рабочем месте есть незакоммиченные или неотслеживаемые файлы (notes.tmp): сдаётся только закоммиченная работа.')
  assert.equal(testsTerminals(s).length, 0)
  // Removed; then a commit not pushed.
  await s.b.sys.run('git', ['clean', '-fq'], { cwd: s.W })
  await s.b.write(join(s.W, 'mail.txt'), 'здравствуйте\n')
  await s.b.git(s.W, 'commit', '--quiet', '-am', 'письмо: текст')
  const head = (await s.b.git(s.W, 'rev-parse', 'HEAD')).trim()
  await report(s, head)
  await done(s)
  assert.equal(
    bodies(s).at(-1),
    `🤖 Вернул задачу агенту (2 из 3): ветка \`agent/issue-44\` на origin на коммите \`${short(sha)}\`, а отчёт — о \`${short(head)}\`: работа не отправлена (\`git push origin HEAD:agent/issue-44\`).`
  )
  assert.equal(testsTerminals(s).length, 0)
})

// --- the base and the head ---------------------------------------------------------------------------------------------

/** Someone merges another change into origin's master. */
async function moveBase(s: Stand, file: string, text: string): Promise<void> {
  const other = join(s.b.root, 'other')
  await s.b.git(s.b.root, 'clone', '--quiet', s.b.origin, other)
  await s.b.write(join(other, file), text)
  await s.b.git(other, 'commit', '--quiet', '-am', 'другая задача')
  await s.b.git(other, 'push', '--quiet', 'origin', 'HEAD:master')
}

test('a conflict with the base: no merge — the agent is asked to update its branch; the updated branch gets a new green run and is merged', async () => {
  const s = await stand()
  const sha = await work(s, 'app.txt', 'v2 письмо\n')
  await moveBase(s, 'app.txt', 'v3 другая\n')
  await done(s)
  await ticks(s)
  assert.equal(
    bodies(s).at(-1),
    `🤖 Попросил агента обновить ветку: ветка конфликтует с \`master\`, ушедшей вперёд после \`${short(sha)}\` (конфликт в app.txt). Не вливаю: после обновления — новый полный прогон и сверка нового коммита.`
  )
  assert.ok(launches(s).at(-1)!.includes(`the branch conflicts with origin/master, which moved on after ${short(sha)} (conflicts in app.txt)`))
  assert.equal(s.pulls.prs.filter((p) => p.state === 'MERGED').length, 0)
  const run = await runOf(s)
  assert.deepEqual([run.state, run.returns, run.updates], ['launched', 0, 1])
  // The agent updates its branch onto the base: a new commit, a new run of the tests, the merge.
  await s.b.git(s.W, 'fetch', '--quiet', 'origin')
  await s.b.git(s.W, 'reset', '--quiet', '--hard', 'origin/master')
  const next = await work(s, 'mail.txt', 'письмо после доставки\n')
  await done(s)
  await ticks(s)
  assert.deepEqual(
    testsTerminals(s).map((t) => t.sent[0].split('; ')[1]),
    [`echo 'agent-queue: полные тесты на ${short(sha)}'`, `echo 'agent-queue: полные тесты на ${short(next)}'`]
  )
  assert.equal((await attempts(s)).archived.length, 1)
  assert.equal(s.pulls.prs[0].mergedHead, next)
  assert.equal(await originHas(s, next), true)
})

test('#167: the base moved on while Orca\'s window shows another project — the same agent is asked to update its branch, in the same chat: its former tab closed, no second agent, the window stays, «Ждёт тебя» does not come 21 seconds later nor within 15 minutes', async () => {
  const s = await stand()
  await work(s)
  await moveBase(s, 'mail.txt', 'добрый день\n')
  await done(s)
  await ticks(s)
  assert.ok(bodies(s).at(-1)!.startsWith('🤖 Попросил агента обновить ветку'), bodies(s).at(-1))
  const [ask] = launches(s)
  assert.deepEqual([launches(s).length, ask.includes('moved on after'), ask.includes(promptOf(44, '/work/task.md'))], [1, true, false], ask)
  for (const ms of [7000, 7000, 7000, 60_000, 12 * 60_000]) {
    s.clock.now += ms
    await round(s)
    assert.deepEqual(s.o.agents.map((a) => [a.workspaceId, a.sessionId, a.terminalId === 'term-1']), [['ws-1', 'session-1', false]])
    assert.deepEqual(labels(s), [Q, A].sort())
  }
  assert.deepEqual(s.o.chats.get('session-1'), [promptOf(44, '/work/task.md'), ask])
  assert.deepEqual([launches(s).length, s.o.messages.length, s.o.callsOf('workspace.open').length, s.o.settled(), (await runOf(s)).untold ?? null], [1, 0, 0, 'ws-9', null])
})

test('a base that moved on without a conflict: the branch is updated and tested again before the merge, never merged as it was', async () => {
  const s = await stand()
  const sha = await work(s)
  await moveBase(s, 'mail.txt', 'добрый день\n')
  await done(s)
  await ticks(s)
  assert.equal(bodies(s).at(-1), `🤖 Попросил агента обновить ветку: база \`master\` ушла вперёд после \`${short(sha)}\`. Не вливаю: после обновления — новый полный прогон и сверка нового коммита.`)
  assert.equal(s.pulls.prs.length, 0)
})

test('the head of the branch changed after the tests: `gh pr merge --match-head-commit` refuses, nothing is merged, the agent updates the branch', async () => {
  const s = await stand()
  const sha = await work(s)
  // Right before the merge someone pushes to the branch.
  s.pulls.beforeMerge = async () => {
    await s.b.write(join(s.W, 'mail.txt'), 'ещё правка\n')
    await s.b.git(s.W, 'commit', '--quiet', '-am', 'ещё правка')
    await s.b.git(s.W, 'push', '--quiet', 'origin', 'HEAD:agent/issue-44')
  }
  await done(s)
  await ticks(s)
  assert.equal(s.pulls.prs[0].state, 'OPEN')
  assert.equal(await originHas(s, sha), false)
  assert.equal((await runOf(s)).state, 'merging')
  // The next round sees the branch moved from the tested commit: the agent is asked, nothing merged.
  await round(s)
  const head = (await s.b.git(s.W, 'rev-parse', 'HEAD')).trim()
  assert.equal(
    bodies(s).at(-1),
    `🤖 Попросил агента обновить ветку: ветка \`agent/issue-44\` на origin ушла с проверенного \`${short(sha)}\` (теперь \`${short(head)}\`). Не вливаю: после обновления — новый полный прогон и сверка нового коммита.`
  )
  assert.equal((await runOf(s)).state, 'launched')
  assert.equal(s.pulls.prs[0].state, 'OPEN')
})

test('a branch that changes .agent-queue/ is never merged: the task waits for its owner', async () => {
  const s = await stand()
  await work(s, '.agent-queue/config.json', '{"version": 2}\n')
  await done(s)
  await ticks(s)
  assert.deepEqual(labels(s), [Q, B].sort())
  assert.ok(bodies(s).at(-1)!.startsWith('🤖 Ветка меняет настройки очереди (.agent-queue/config.json): их меняет только владелец.'))
  assert.equal(s.pulls.prs.length, 0)
})

// --- «Готовность к работе ИИ» (task #125) -------------------------------------------------------------------------------

/** The verdict of a check an hour ago: my-shop ✗ by Docker of this computer and by its missing setup. */
const VERDICT: Verdict = {
  at: NOW - 3600_000,
  computer: { mark: 'bad', reasons: ['Docker не отвечает'] },
  mcp: { mark: 'ok', reasons: ['все подключаются'] },
  project: {
    projectId: 'p1',
    name: 'my-shop',
    path: '/work/my-shop',
    reasons: [
      { mark: 'bad', text: 'Docker не отвечает', source: 'computer' },
      { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' }
    ]
  }
}
const stored = (...verdicts: Verdict[]) => ({ version: 2, projects: Object.fromEntries(verdicts.map((v) => [v.project.projectId, v])) })
const verdictOf = (s: Stand) => (s.storage.get(READINESS_KEY) as { projects: Record<string, Verdict> }).projects.p1

/** The task's tests end green and the rounds go on to the merge. */
async function green(s: Stand): Promise<void> {
  await done(s)
  const tests = s.o.terminal('Тесты #44 · плагин')
  assert.ok(tests)
  s.o.finish(tests.id, 'pass')
  await ticks(s)
}

test('#125: a branch of a task agent:readiness that changes .agent-queue/task-rules.md is merged as any other; the merge fixes the reason ✗ «проект» of the project here, not the one «компьютер»', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  s.gh.issues[0].labels.push({ name: LABEL_READINESS })
  s.storage.set(READINESS_KEY, stored(VERDICT))
  const sha = await work(s, '.agent-queue/task-rules.md', '# Рабочее место\n\nТесты: make test-worktree.\n')
  await green(s)
  assert.equal(s.pulls.prs[0]?.state, 'MERGED', bodies(s).join('\n'))
  assert.equal(await originHas(s, sha), true)
  assert.equal((await runOf(s)).readiness, true)
  assert.deepEqual(verdictOf(s).project.reasons, [
    { mark: 'bad', text: 'Docker не отвечает', source: 'computer' },
    { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project', fixedBy: 44, fixedAt: NOW }
  ])
})

test('#125: a branch that changes another file of .agent-queue/ — config.json, with or beside task-rules.md — is never merged, agent:readiness or not; task-rules.md without the label neither', async () => {
  for (const [label, files] of [
    [true, ['.agent-queue/config.json']],
    [true, ['.agent-queue/task-rules.md', '.agent-queue/config.json']],
    [false, ['.agent-queue/task-rules.md']]
  ] as const) {
    const s = await stand()
    s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
    if (label) s.gh.issues[0].labels.push({ name: LABEL_READINESS })
    s.storage.set(READINESS_KEY, stored(VERDICT))
    for (const file of files.slice(0, -1)) await s.b.write(join(s.W, file), '# Правила\n')
    await work(s, files.at(-1)!, '{"version": 2}\n')
    await green(s)
    assert.deepEqual(labels(s), [Q, B, ...(label ? [LABEL_READINESS] : [])].sort(), files.join(', '))
    assert.ok(bodies(s).at(-1)!.startsWith(`🤖 Ветка меняет настройки очереди (${[...files].sort().join(', ')}): их меняет только владелец.`), bodies(s).at(-1))
    assert.equal(s.pulls.prs.length, 0)
    // Nothing merged, nothing fixed.
    assert.deepEqual(s.storage.get(READINESS_KEY), stored(VERDICT))
    await open?.done()
    open = undefined
  }
})

// --- no command of the full tests in the base branch (task #132) -----------------------------------------------------

/** The bench of a stand done with, before the next one of the same test. */
async function closeBench(): Promise<void> {
  await open?.done()
  open = undefined
}

/** The config of the branch: the base's with `tests.full` written, and `over` beside it. */
const branchConfig = (full: string, over: Record<string, unknown> = {}) =>
  configOf('plugin', { tests: { full }, after_merge: AFTER, ...over })

/** The full tests of the commit end green, whatever their command; the rounds go on to the merge. */
async function greenWith(s: Stand, command: string): Promise<void> {
  await done(s)
  const tests = s.o.terminal('Тесты #44 · плагин')
  assert.ok(tests, bodies(s).join('\n'))
  assert.ok(tests.sent.some((line) => line.includes(command)), JSON.stringify(tests.sent))
  s.o.finish(tests.id, 'pass')
  await ticks(s)
}

test('#132: the base branch without the command — a branch agent:readiness that writes tests.full and task-rules.md runs its full tests with its own command and is merged; its merge fixes the reasons «проект»', async () => {
  for (const tests of [{ full: '' }, undefined]) {
    const s = await stand({ tests })
    s.o.outcome = (text) => (text.includes('make test-all') ? null : 'pass')
    s.gh.issues[0].labels.push({ name: LABEL_READINESS })
    s.storage.set(READINESS_KEY, stored(VERDICT))
    await s.b.write(join(s.W, 'tests/all.sh'), '#!/bin/sh\nexit 0\n')
    await s.b.write(join(s.W, '.agent-queue/task-rules.md'), '# Рабочее место\n')
    const sha = await work(s, '.agent-queue/config.json', branchConfig('make test-all'))
    await greenWith(s, 'make test-all')
    assert.equal(s.pulls.prs[0]?.state, 'MERGED', bodies(s).join('\n'))
    assert.equal(await originHas(s, sha), true)
    assert.deepEqual(verdictOf(s).project.reasons, [
      { mark: 'bad', text: 'Docker не отвечает', source: 'computer' },
      { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project', fixedBy: 44, fixedAt: NOW }
    ])
    await closeBench()
  }
})

test('#132: the first task of an empty project — README only — adds code, tests, tests.full and task-rules.md: green with its own command, merged; its merge fixes the reasons «проект»', async () => {
  const s = await stand({ tests: undefined, files: { 'README.md': '# my-shop\n' } })
  s.o.outcome = (text) => (text.includes('npm test') ? null : 'pass')
  const run = await runOf(s)
  s.storage.set(runKey('p1', 44), { ...run, prepares: true })
  s.storage.set(READINESS_KEY, stored({ ...VERDICT, computer: { mark: 'ok', reasons: ['на месте'] }, project: { ...VERDICT.project, reasons: [VERDICT.project.reasons[1]] } }))
  await s.b.write(join(s.W, 'src/app.js'), 'export const app = 1\n')
  await s.b.write(join(s.W, 'test/app.test.js'), 'test\n')
  await s.b.write(join(s.W, 'CLAUDE.md'), '# my-shop\n')
  await s.b.write(join(s.W, '.agent-queue/task-rules.md'), '# Рабочее место\n')
  const sha = await work(s, '.agent-queue/config.json', configOf('plugin', { after_merge: AFTER, tests: { full: 'npm test' } }))
  await greenWith(s, 'npm test')
  assert.equal(s.pulls.prs[0]?.state, 'MERGED', bodies(s).join('\n'))
  assert.equal(await originHas(s, sha), true)
  assert.deepEqual(verdictOf(s).project.reasons, [{ mark: 'bad', text: 'нет подготовки рабочего места', source: 'project', fixedBy: 44, fixedAt: NOW }])
})

test('#132: the base branch without the command — a branch of the preparation that changes another key of the config is blocked; one that writes no command goes back to its agent with the reason; an ordinary task is blocked', async () => {
  // Another key beside tests.full: the owner's.
  let s = await stand({ tests: { full: '' } })
  s.o.outcome = (text) => (text.includes('make test-all') ? null : 'pass')
  s.gh.issues[0].labels.push({ name: LABEL_READINESS })
  await work(s, '.agent-queue/config.json', branchConfig('make test-all', { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: 5, github_language: 'ru' } }))
  await greenWith(s, 'make test-all')
  assert.deepEqual(labels(s), [Q, B, LABEL_READINESS].sort())
  assert.ok(bodies(s).at(-1)!.startsWith('🤖 Ветка меняет настройки очереди (.agent-queue/config.json): их меняет только владелец.'), bodies(s).at(-1))
  assert.equal(s.pulls.prs.length, 0)
  await closeBench()

  // The first task of an empty project too: only tests.full.
  s = await stand({ tests: undefined, files: { 'README.md': '# my-shop\n' } })
  s.o.outcome = (text) => (text.includes('npm test') ? null : 'pass')
  s.storage.set(runKey('p1', 44), { ...(await runOf(s)), prepares: true })
  await work(s, '.agent-queue/config.json', configOf('plugin', { after_merge: [], tests: { full: 'npm test' } }))
  await greenWith(s, 'npm test')
  assert.deepEqual(labels(s), [Q, B].sort())
  assert.equal(s.pulls.prs.length, 0)
  await closeBench()

  // No command in the branch either: back to the agent, no tests run.
  s = await stand({ tests: { full: '' } })
  s.gh.issues[0].labels.push({ name: LABEL_READINESS })
  await work(s, '.agent-queue/task-rules.md', '# Рабочее место\n')
  await done(s)
  await ticks(s)
  assert.equal(s.o.terminal('Тесты #44 · плагин'), undefined)
  assert.deepEqual(labels(s), [Q, A, LABEL_READINESS].sort())
  assert.ok(bodies(s).at(-1)!.startsWith('🤖 Вернул задачу агенту (1 из 3): в конфиге базовой ветки нет команды полных тестов, и ветка её не вписывает'), bodies(s).at(-1))
  await closeBench()

  // An ordinary task: blocked until the owner writes the command.
  s = await stand({ tests: { full: '' } })
  await work(s)
  await done(s)
  await ticks(s)
  assert.equal(s.o.terminal('Тесты #44 · плагин'), undefined)
  assert.deepEqual(labels(s), [Q, B].sort())
  assert.ok(bodies(s).at(-1)!.startsWith('🤖 В конфиге базовой ветки нет команды полных тестов (`tests.full`)'), bodies(s).at(-1))
})

// --- after the merge ---------------------------------------------------------------------------------------------------

test('a main checkout on another branch: only its ref of the base moves, the steps after the merge are skipped, the issue and the notification say so', async () => {
  const s = await stand()
  await s.b.git(s.b.main, 'checkout', '--quiet', '-b', 'experiment')
  const sha = await work(s)
  await done(s)
  await ticks(s)
  const master = (await s.b.git(s.b.origin, 'rev-parse', 'refs/heads/master')).trim()
  assert.equal((await s.b.git(s.b.main, 'rev-parse', 'refs/heads/master')).trim(), master)
  assert.equal((await s.b.git(s.b.main, 'branch', '--show-current')).trim(), 'experiment')
  const after = s.o.terminal('После слияния #44 · плагин')!
  assert.deepEqual(after.sent.length, 1)
  assert.ok(after.sent[0].includes('orca worktree rm'))
  // The steps skipped: the terminal stays, though the removal passed (#124).
  assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), false)
  assert.deepEqual([after.closed, (await runOf(s)).after?.tab], [false, 'keep'])
  const final = bodies(s).at(-1)!
  assert.ok(final.includes(`- Основная копия: она на ветке \`experiment\`: обновлена только ссылка \`master\` (до \`${short(master)}\`), шаги после слияния не выполнялись.`), final)
  assert.ok(final.includes('- После слияния: шагов нет.'))
  assert.deepEqual(s.o.notifications, [{ title: '#44 влито', body: `${TITLE} · шаги после слияния пропущены: основная копия не на master, не чистая или разошлась` }])
  assert.equal(await originHas(s, sha), true)
})

test('a dirty main checkout is not touched: the steps are skipped and said so; the task stays merged', async () => {
  const s = await stand()
  await s.b.write(join(s.b.main, 'README.md'), '# правка владельца\n')
  await work(s)
  await done(s)
  await ticks(s)
  assert.equal((await s.b.git(s.b.main, 'status', '--porcelain')).trim(), 'M README.md')
  assert.ok(bodies(s).at(-1)!.includes('- Основная копия: в ней незакоммиченные изменения: не обновлена (обновлена только `origin/master`), шаги после слияния не выполнялись.'))
  assert.equal((await runOf(s)).state, 'merged')
  assert.deepEqual(afterTerminals(s).map((t) => t.closed), [false])
})

test('a step after the merge that fails is recorded, the others run; the task stays merged; `Closes #44` that did not close the issue — the plugin closes it', async () => {
  const s = await stand()
  s.pulls.closes = false
  s.o.outcome = (text) => (text.includes('make cache-clear') ? 'fail' : 'pass')
  await work(s)
  await done(s)
  await ticks(s)
  const final = bodies(s).at(-1)!
  assert.ok(final.includes('- После слияния: `make restart-mail` — выполнена; ⚠ `make cache-clear` — упала; `make warm` — выполнена.'), final)
  assert.ok(bodies(s).some((b) => b.startsWith('🤖 Задачу закрыл плагин Agent Queue: PR #101 влит (merge-коммит')))
  assert.equal(s.gh.closed.has(44), true)
  assert.deepEqual(s.o.notifications.map((n) => n.body), [`${TITLE} · упало шагов после слияния: 1`])
  assert.deepEqual([(await runOf(s)).state, s.views.at(-1)!.status], ['merged', 'merged'])
  // A step failed: the terminal stays, its output is what the owner reads (#124).
  assert.deepEqual(afterTerminals(s).map((t) => t.closed), [false])
})

// --- a restart --------------------------------------------------------------------------------------------------------

test('a restart while the tests run: the new worker reads the same terminal on and merges once', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  const sha = await work(s)
  await done(s)
  const tests = s.o.terminal('Тесты #44 · плагин')!
  await ticks(s, 2)
  assert.equal((await runOf(s)).state, 'testing')
  // The plugin restarts: the same storage and Orca; the tests end meanwhile.
  const again = new Runs(s.o.orca, s.pulls.sys, { now: () => s.clock.now, fetch: async () => ({ status: 404, text: async () => '' }), changed: () => undefined, wait: async () => undefined })
  s.o.finish(tests.id, 'pass')
  for (let i = 0; i < 12; i++) await again.tick()
  assert.equal(s.pulls.prs[0].state, 'MERGED')
  assert.equal(testsTerminals(s).length, 1)
  assert.equal(await originHas(s, sha), true)
})

// --- one terminal of the tests a commit --------------------------------------------------------------------------------

test('a hand-in of the same commit while its tests run, a round, a restart: the same terminal followed, never a second one', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  const sha = await work(s)
  await done(s)
  await ticks(s, 2)
  // A new report of the commit and a new turn of the agent; the rounds; a new worker.
  await report(s, sha)
  await done(s)
  idle(s)
  await round(s)
  const again = new Runs(s.o.orca, s.pulls.sys, { now: () => s.clock.now, fetch: async () => ({ status: 404, text: async () => '' }), changed: () => undefined, wait: async () => undefined })
  await again.status({ workspaceId: 'ws-1', terminalId: 'term-1', sessionId: 'session-1', state: 'done' })
  await again.round(s.project, readOf(s.gh, s.clock.now), null)
  for (let i = 0; i < 3; i++) await again.tick()
  assert.deepEqual([testsTerminals(s).length, (await runOf(s)).state], [1, 'testing'])
  s.o.finish(testsTerminals(s)[0].id, 'pass')
  for (let i = 0; i < 12; i++) await again.tick()
  assert.equal(s.pulls.prs[0].state, 'MERGED')
  assert.equal(testsTerminals(s).length, 1)
  assert.equal(bodies(s).filter((b) => b === started(s, sha)).length, 1)
})

test('Orca opens the terminal of the tests but its answer is lost: the terminal is found by the mark of the run before the outcome, no second one opens', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  s.o.createFails = { made: true }
  const sha = await work(s)
  await done(s)
  assert.deepEqual([testsTerminals(s).length, (await runOf(s)).tests?.terminalId], [1, null])
  await ticks(s, 1)
  const tests = testsTerminals(s)[0]
  assert.equal((await runOf(s)).tests?.terminalId, tests.id)
  assert.equal(bodies(s).at(-1), started(s, sha))
  idle(s)
  await round(s)
  s.o.finish(tests.id, 'pass')
  await ticks(s)
  assert.equal(s.pulls.prs[0].state, 'MERGED')
  assert.equal(testsTerminals(s).length, 1)
})

test('Orca fails to open the terminal of the tests: none found in time — the next hand-in of the commit opens one', async () => {
  const s = await stand()
  s.o.createFails = { made: false }
  const sha = await work(s)
  await done(s)
  await ticks(s, 2)
  assert.deepEqual([testsTerminals(s).length, (await runOf(s)).state], [0, 'testing'])
  s.clock.now += DELIVER_LIMITS.startMs + 1000
  await ticks(s, 1)
  assert.deepEqual([(await runOf(s)).state, (await runOf(s)).tests], ['launched', null])
  // The next round sees the agent idle with its report: the hand-in again, a terminal this time.
  idle(s)
  await round(s)
  await ticks(s)
  assert.equal(testsTerminals(s).length, 1)
  assert.equal(s.pulls.prs[0].state, 'MERGED')
  assert.equal(await originHas(s, sha), true)
})

test('the line of the tests does not begin: its terminal is closed, no comment, the next hand-in opens a new one', async () => {
  const s = await stand()
  s.o.starts = () => false
  const sha = await work(s)
  await done(s)
  await ticks(s, 2)
  assert.equal((await runOf(s)).state, 'testing')
  s.clock.now += DELIVER_LIMITS.startMs + 1000
  await ticks(s, 1)
  assert.deepEqual(testsTerminals(s).map((t) => t.closed), [true])
  assert.deepEqual([(await runOf(s)).state, (await runOf(s)).returns], ['launched', 0])
  assert.equal(bodies(s).some((b) => b.startsWith('🤖 Полные тесты')), false)
  s.o.starts = () => true
  idle(s)
  await round(s)
  await ticks(s)
  assert.deepEqual(testsTerminals(s).map((t) => t.closed), [true, false])
  assert.equal(bodies(s).filter((b) => b === started(s, sha)).length, 1)
  assert.equal(s.pulls.prs[0].state, 'MERGED')
})

// --- the terminal of the tests closed before their end (#155) -------------------------------------------------------------

/** The worker's ticker for `ms`: a reading every 5 seconds, the clock moving with it. */
async function pass(s: Stand, ms: number): Promise<void> {
  for (let t = 0; t < ms; t += 5_000) {
    s.clock.now += 5_000
    await s.runs.tick()
  }
}
/** The plugin started anew (its worker, or the computer): the same storage, nothing remembered. */
function restart(s: Stand): void {
  s.runs = new Runs(s.o.orca, s.pulls.sys, { now: () => s.clock.now, fetch: async () => ({ status: 404, text: async () => '' }), changed: (v) => s.views.push(v), wait: async () => undefined })
  s.o.launchHook = (event) => s.runs.launches.apply(event)
}
/** A round that may take new tasks, as the worker asks before each: the free ones of the queue. */
const fullRound = (s: Stand) => s.runs.round(s.project, readOf(s.gh, s.clock.now), () => mayTakeNew(s.pulls.sys, s.o.orca.storage as never, s.project, s.clock.now))
/** The owner takes agent:blocked off in GitHub, and only that. */
const free = (s: Stand) => {
  s.gh.issues[0].labels = s.gh.issues[0].labels.filter((l) => l.name !== B)
}
const AGAIN = (sha: string) => `🤖 Терминал тестов закрыли до их конца, запускаю ещё раз на том же коммите \`${short(sha)}\`.`
const SECOND = '🤖 Тесты закрыли второй раз. Снимите метку `agent:blocked`, и я запущу их снова.'
const open155 = (s: Stand) => testsTerminals(s).filter((t) => !t.closed)
/** What the plugin did to the agent: it started none, typed nothing into its chat, returned nothing. */
const untouched = async (s: Stand) => [s.o.callsOf('agent.launch').length, s.o.callsOf('agent.resume').length, s.o.callsOf('terminal.sendText').length, s.o.agents.filter((a) => a.workspaceId === 'ws-1').length, (await runOf(s)).returns, bodies(s).filter((b) => b.startsWith('🤖 Вернул задачу')).length]
const UNTOUCHED = [0, 0, 0, 1, 0, 0]

/** The agent handed in, the full tests run in their terminal and were seen to begin; the agent is idle. */
async function testing(s: Stand): Promise<string> {
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  const sha = await work(s)
  await done(s)
  idle(s)
  await pass(s, 5_000)
  assert.equal(bodies(s).at(-1), started(s, sha))
  return sha
}

/** The tests closed twice on the commit: the task waits for its owner. */
async function closedTwice(s: Stand): Promise<string> {
  const sha = await testing(s)
  s.o.close(open155(s)[0].id)
  await pass(s, 30_000)
  s.o.close(open155(s)[0].id)
  await pass(s, 30_000)
  assert.deepEqual([(await runOf(s)).state, labels(s), bodies(s).at(-1)], ['blocked', [Q, B].sort(), SECOND])
  return sha
}

for (const closedReads of ['empty', 'error'] as const) {
  test(`#155: the terminal of the full tests closed before their end (Orca reads it ${closedReads === 'empty' ? 'as empty, 1.4.322' : 'with an error'}): noticed within a minute, the same commit tested again in a new terminal, the issue says so, the agent left alone; green — merged`, async () => {
    const s = await stand()
    s.o.closedReads = closedReads
    const sha = await testing(s)
    const [first] = testsTerminals(s)
    s.o.close(first.id)
    await pass(s, 55_000)
    // One more terminal, on the same commit, with the same command; the comment, then the start of the new run.
    assert.deepEqual(testsTerminals(s).map((t) => [t.closed, t.workspaceId]), [[true, 'ws-1'], [false, 'ws-1']])
    assert.ok(testsTerminals(s)[1].sent[0].includes(`agent-queue: полные тесты на ${short(sha)}'; (make test)`))
    assert.deepEqual(bodies(s).slice(-3), [started(s, sha), AGAIN(sha), started(s, sha)])
    const run = await runOf(s)
    assert.deepEqual([run.state, run.tests?.sha, run.handed?.sha, labels(s)], ['testing', sha, sha, [Q, A].sort()])
    assert.deepEqual(await untouched(s), UNTOUCHED)
    assert.deepEqual(await attempts(s), { archived: [], report: true })
    // The panel goes on showing the tests.
    assert.deepEqual([s.views.at(-1)?.state, s.views.at(-1)?.tests?.state], ['testing', 'running'])
    s.o.finish(open155(s)[0].id, 'pass')
    await pass(s, 10_000)
    assert.equal(merged(s), true)
    assert.deepEqual(await untouched(s).then((x) => x.slice(0, 3)), [0, 0, 0])
    assert.equal(testsTerminals(s).length, 2)
  })
}

test('#155: closed a second time on the same commit — «Ждёт тебя» with the reason, no third run; the round after the owner took agent:blocked off runs the tests of that commit once more by the report already taken: no turn of the agent, none started; a third closing waits again', async () => {
  const s = await stand()
  const sha = await closedTwice(s)
  assert.deepEqual([testsTerminals(s).length, open155(s).length], [2, 0])
  assert.deepEqual(await untouched(s), UNTOUCHED)
  assert.deepEqual(await attempts(s), { archived: [], report: true })
  const view = s.views.at(-1)!
  assert.equal(view.status, 'waiting')
  assert.ok(JSON.stringify(view).includes('Тесты закрыли второй раз.'), JSON.stringify(view))
  // While the label is on, rounds start nothing.
  for (let i = 0; i < 3; i++) {
    s.clock.now += 60_000
    await fullRound(s)
    await pass(s, 10_000)
  }
  assert.deepEqual([testsTerminals(s).length, (await runOf(s)).state], [2, 'blocked'])
  // Only the label goes: the next round claims the task and runs the tests — once, whatever the rounds after it.
  free(s)
  const before = bodies(s).length
  s.clock.now += 60_000
  await fullRound(s)
  let run = await runOf(s)
  assert.deepEqual([run.state, run.tests?.sha, run.handed?.sha, run.returns, run.workspaceId, run.terminalId, labels(s)], ['testing', sha, sha, 0, 'ws-1', 'term-1', [Q, A].sort()])
  await pass(s, 10_000)
  s.clock.now += 60_000
  await fullRound(s)
  await pass(s, 10_000)
  assert.deepEqual([testsTerminals(s).length, open155(s).length], [3, 1])
  assert.deepEqual(await untouched(s), UNTOUCHED)
  // In the issue: the claim and the start of the tests, nothing of an agent.
  const said = bodies(s).slice(before)
  assert.equal(said.length, 2, said.join('\n'))
  assert.ok(said[0].startsWith('🤖 Взял в работу (plugin:aaaa1111)'), said[0])
  assert.equal(said[1], started(s, sha))
  assert.equal(await s.b.git(s.W, 'rev-parse', 'HEAD').then((x) => x.trim()), sha)
  // Closed once more: the same wait, the closings of the commit still counted.
  s.o.close(open155(s)[0].id)
  await pass(s, 30_000)
  assert.deepEqual([(await runOf(s)).state, bodies(s).at(-1)], ['blocked', '🤖 Тесты закрыли ещё раз. Снимите метку `agent:blocked`, и я запущу их снова.'])
  free(s)
  s.clock.now += 60_000
  await fullRound(s)
  await pass(s, 5_000)
  s.o.finish(open155(s)[0].id, 'pass')
  await pass(s, 10_000)
  run = await runOf(s)
  assert.deepEqual([merged(s), run.state, s.pulls.prs[0].mergedHead, run.returns], [true, 'merged', sha, 0])
  assert.deepEqual([testsTerminals(s).length, s.o.callsOf('agent.launch').length], [4, 0])
})

test('#155: the agent\'s chat is closed too, or the plugin restarted between the claim and the start of the tests — after the label is off the tests run all the same, no agent started', async () => {
  const s = await stand()
  const sha = await closedTwice(s)
  s.o.agents.splice(0)
  free(s)
  // origin does not answer the reading of the branch's commit: the round took the task, its tests are not started.
  rewired(s, (file, args) => (file === 'git' && args[0] === 'ls-remote' && args[1] === 'origin' ? failed('fatal: unable to access') : null))
  s.clock.now += 60_000
  await fullRound(s).catch(() => undefined)
  assert.deepEqual([(await runOf(s)).state, testsTerminals(s).length, labels(s)], ['launched', 2, [Q, A].sort()])
  restart(s)
  s.clock.now += 60_000
  await fullRound(s)
  await pass(s, 5_000)
  assert.deepEqual([(await runOf(s)).state, (await runOf(s)).tests?.sha, testsTerminals(s).length], ['testing', sha, 3])
  assert.deepEqual([s.o.callsOf('agent.launch').length, s.o.callsOf('agent.resume').length], [0, 0])
})

test('#155: after the second closing the owner wrote in the issue, or the branch moved on — the task is taken as any other: its agent, gone since, is started, no tests of the old hand-in', async () => {
  {
    const s = await stand()
    await closedTwice(s)
    s.o.agents.splice(0)
    s.gh.issues[0].comments.push({ author: { login: 'owner' }, body: 'Сначала поменяйте тему письма.', createdAt: s.gh.clock() } as never)
    free(s)
    s.clock.now += 60_000
    await fullRound(s)
    assert.deepEqual([(await runOf(s)).state, testsTerminals(s).length, s.o.callsOf('agent.launch').length], ['launched', 2, 1])
    await closeBench()
  }
  const s = await stand()
  await closedTwice(s)
  await s.b.write(join(s.W, 'app.txt'), 'v3\n')
  await s.b.git(s.W, 'commit', '--quiet', '-am', 'письмо: ещё правка')
  await s.b.git(s.W, 'push', '--quiet', 'origin', 'HEAD:agent/issue-44')
  s.o.agents.splice(0)
  free(s)
  s.clock.now += 60_000
  await fullRound(s)
  assert.deepEqual([(await runOf(s)).state, testsTerminals(s).length, s.o.callsOf('agent.launch').length], ['launched', 2, 1])
})

test('#155: a new commit is counted anew — its first closing runs its tests again', async () => {
  const s = await stand()
  await testing(s)
  s.o.close(open155(s)[0].id)
  await pass(s, 30_000)
  // The run again is red: back to the agent, as red tests always are; a new commit.
  s.o.finish(open155(s)[0].id, 'fail')
  await pass(s, 5_000)
  assert.equal((await runOf(s)).returns, 1)
  const next = await work(s, 'app.txt', 'v3\n')
  s.o.agents.forEach((a) => (a.state = 'done'))
  await s.runs.status({ workspaceId: 'ws-1', terminalId: String((await runOf(s)).terminalId), sessionId: 'session-1', state: 'done' })
  await round(s)
  await pass(s, 5_000)
  assert.equal((await runOf(s)).tests?.sha, next)
  // (The terminal of the red tests stays open.)
  s.o.close(open155(s).at(-1)!.id)
  await pass(s, 30_000)
  assert.deepEqual([(await runOf(s)).state, bodies(s).filter((b) => b === AGAIN(next)).length, open155(s).length], ['testing', 1, 2])
})

test('#155: the computer switched off amid the tests, on again after a night — the terminal is gone: the tests run again by themselves, not «не закончились за 6 ч»', async () => {
  for (const closedReads of ['empty', 'error'] as const) {
    const s = await stand()
    s.o.closedReads = closedReads
    const sha = await testing(s)
    s.o.close(open155(s)[0].id)
    s.clock.now += 9 * 3600_000
    restart(s)
    // Orca does not answer at first.
    s.o.lists = 'fails'
    await pass(s, 10_000)
    assert.deepEqual([(await runOf(s)).state, testsTerminals(s).length], ['testing', 1])
    s.o.lists = 'whole'
    await pass(s, 30_000)
    assert.deepEqual([(await runOf(s)).state, testsTerminals(s).length, bodies(s).at(-1)], ['testing', 2, started(s, sha)])
    assert.equal(bodies(s).filter((b) => b === AGAIN(sha)).length, 1)
    assert.deepEqual(await untouched(s), UNTOUCHED)
    await closeBench()
  }
})

test('#155: the comment of the restart does not go out at once, or the plugin restarts right after it — the closing is counted once, one comment, one new terminal', async () => {
  const s = await stand()
  const sha = await testing(s)
  s.o.close(open155(s)[0].id)
  s.gh.failNext('issue comment', 1)
  await pass(s, 30_000)
  assert.deepEqual([(await runOf(s)).closings?.times, bodies(s).filter((b) => b === AGAIN(sha)).length, open155(s).length], [1, 1, 1])
  // The next closing: the label is refused once — the block is tried again, still the second closing.
  s.o.close(open155(s)[0].id)
  s.gh.failNext('issue edit', 1)
  await pass(s, 15_000)
  restart(s)
  await pass(s, 30_000)
  assert.deepEqual([(await runOf(s)).state, (await runOf(s)).closings?.times, testsTerminals(s).length, bodies(s).at(-1)], ['blocked', 2, 2, SECOND])
})

test('#155: a live terminal is never taken for a closed one: nothing in it yet but Orca lists it; Orca gives no list, or a part of it — followed on, no second run', async () => {
  const s = await stand()
  await testing(s)
  const [terminal] = testsTerminals(s)
  const lines = terminal.lines
  const same = async (what: string) => assert.deepEqual([testsTerminals(s).length, terminal.closed, (await runOf(s)).state, (await runOf(s)).closings ?? null, bodies(s).some((b) => b.includes('закрыли'))], [1, false, 'testing', null, false], what)
  // Cleared by the tests: the read is empty, the list has it.
  terminal.lines = []
  await pass(s, 120_000)
  await same('empty, listed')
  // A part of the list without it, then no list at all.
  s.o.lists = 'part'
  await pass(s, 120_000)
  await same('empty, the list in part')
  s.o.lists = 'fails'
  await pass(s, 120_000)
  await same('empty, no list')
  // Gone for a look only: Orca lists it again before it counts as closed.
  s.o.lists = 'whole'
  terminal.closed = true
  await pass(s, 10_000)
  terminal.closed = false
  await pass(s, 60_000)
  await same('gone for two looks')
  terminal.lines = lines
  s.o.finish(terminal.id, 'pass')
  await pass(s, 10_000)
  assert.equal(merged(s), true)
  assert.equal(testsTerminals(s).length, 1)
})

test('#155: closed while Orca gives no whole list — the plugin waits; the list whole again — noticed', async () => {
  for (const closedReads of ['empty', 'error'] as const) {
    const s = await stand()
    s.o.closedReads = closedReads
    const sha = await testing(s)
    s.o.close(open155(s)[0].id)
    s.o.lists = closedReads === 'empty' ? 'part' : 'fails'
    await pass(s, 180_000)
    assert.deepEqual([testsTerminals(s).length, (await runOf(s)).state, bodies(s).at(-1)], [1, 'testing', started(s, sha)])
    s.o.lists = 'whole'
    await pass(s, 30_000)
    assert.deepEqual([testsTerminals(s).length, bodies(s).filter((b) => b === AGAIN(sha)).length], [2, 1])
    await closeBench()
  }
})

test('#155: Orca\'s answer to the opening of the tests is lost, or their terminal reads empty, and the list is in part or not given — past a minute the run is kept, no second terminal; the list whole again — the same run is followed; «unknown» is no id of a terminal', async () => {
  for (const lists of ['part', 'fails'] as const) {
    const s = await stand()
    s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
    s.o.createFails = { made: true }
    s.o.lists = lists
    const sha = await work(s)
    await done(s)
    idle(s)
    const marker = (await runOf(s)).tests?.marker
    for (let k = 0; k < 3; k++) {
      await pass(s, 60_000)
      await round(s)
      const run = await runOf(s)
      assert.deepEqual([testsTerminals(s).length, run.state, run.tests?.terminalId, run.tests?.marker, run.tests?.began], [1, 'testing', null, marker, false], lists)
    }
    // No terminal was ever read, or closed, by a word that is no id.
    const ids = [...s.o.callsOf('terminal.read'), ...s.o.callsOf('terminal.close')].map((p) => String(p.terminalId))
    assert.deepEqual(ids.filter((id) => id !== 'term-1' && !s.o.terminals.some((t) => t.id === id)), [])
    s.o.lists = 'whole'
    await pass(s, 5_000)
    assert.deepEqual([(await runOf(s)).tests?.terminalId, bodies(s).at(-1)], [testsTerminals(s)[0].id, started(s, sha)])
    s.o.finish(testsTerminals(s)[0].id, 'pass')
    await pass(s, 10_000)
    assert.deepEqual([merged(s), testsTerminals(s).length], [true, 1])
    await closeBench()
  }
  // Opened, its id known, nothing in it and no list: past a minute too.
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  await work(s)
  await done(s)
  idle(s)
  const [terminal] = testsTerminals(s)
  const lines = terminal.lines
  terminal.lines = []
  s.o.lists = 'part'
  await pass(s, 180_000)
  assert.deepEqual([testsTerminals(s).length, terminal.closed, (await runOf(s)).tests?.terminalId], [1, false, terminal.id])
  terminal.lines = lines
  s.o.lists = 'whole'
  s.o.finish(terminal.id, 'pass')
  await pass(s, 10_000)
  assert.deepEqual([merged(s), testsTerminals(s).length], [true, 1])
})

test('#155: the terminal of the tests gone before their line was seen to begin — as before: the run dropped, the next hand-in opens a new one, nothing counted', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  const sha = await work(s)
  await done(s)
  idle(s)
  s.o.close(testsTerminals(s)[0].id)
  await pass(s, 30_000)
  assert.deepEqual([(await runOf(s)).state, (await runOf(s)).tests, (await runOf(s)).closings ?? null], ['launched', null, null])
  await round(s)
  await pass(s, 5_000)
  assert.deepEqual([testsTerminals(s).length, bodies(s).at(-1), (await runOf(s)).returns], [2, started(s, sha), 0])
  // The run again after a closing did not begin, and the agent's chat is gone: the tests are asked for again all the same.
  s.o.close(open155(s)[0].id)
  s.o.createFails = { made: false }
  await pass(s, 90_000)
  assert.deepEqual([(await runOf(s)).state, (await runOf(s)).tests], ['launched', null])
  s.o.agents.splice(0)
  await round(s)
  await pass(s, 5_000)
  assert.deepEqual([(await runOf(s)).state, testsTerminals(s).length, (await runOf(s)).closings?.times, s.o.callsOf('agent.launch').length], ['testing', 3, 1, 0])
})

test('#155: closed while the workspace is already on another commit — no run of the old one again: the report of the new one is waited for', async () => {
  const s = await stand()
  const sha = await testing(s)
  const next = await work(s, 'app.txt', 'v3\n')
  s.o.close(testsTerminals(s)[0].id)
  await pass(s, 30_000)
  assert.equal(testsTerminals(s).length, 1)
  assert.equal(bodies(s).at(-1), `🤖 Терминал тестов на \`${short(sha)}\` закрыли до их конца, а рабочее место уже на \`${short(next)}\`: жду новый отчёт агента — затем снова полные тесты и сверка.`)
  await round(s)
  await pass(s, 5_000)
  assert.deepEqual([(await runOf(s)).tests?.sha, bodies(s).at(-1)], [next, started(s, next)])
})

// --- the terminal of the tests ended by itself (#157) ----------------------------------------------------------------------

for (const endedReads of ['lines', 'empty'] as const) {
  test(`#157: the shell of the full tests ends by itself, no outcome in what Orca keeps (${endedReads === 'lines' ? 'its last lines, 1.4.324' : 'nothing, as before'}) — closed after 15 seconds: the same commit tested again in a new terminal, the agent left alone; a second time — «Ждёт тебя»`, async () => {
    const s = await stand()
    s.o.endedReads = endedReads
    const sha = await testing(s)
    const [first] = testsTerminals(s)
    // More than Orca keeps: the mark of the start is no longer in the last lines.
    first.lines.push(...Array.from({ length: 300 }, (_, i) => `ok ${i + 1}`))
    await pass(s, 60_000)
    s.o.exits(first.id)
    const read = (await s.o.orca.host.call('terminal.read', { terminalId: first.id, maxLines: 400 })) as { lines: string[]; truncated: boolean }
    assert.deepEqual([read.lines.length, read.lines.at(-1), read.truncated], endedReads === 'lines' ? [ENDED_LINES, 'ok 300', true] : [0, undefined, false])
    // Not a moment before: 15 seconds of looks.
    await pass(s, 15_000)
    assert.deepEqual([testsTerminals(s).length, (await runOf(s)).state, bodies(s).at(-1)], [1, 'testing', started(s, sha)])
    await pass(s, 10_000)
    assert.deepEqual([testsTerminals(s).length, open155(s).length], [2, 1])
    assert.deepEqual(bodies(s).slice(-3), [started(s, sha), AGAIN(sha), started(s, sha)])
    const run = await runOf(s)
    assert.deepEqual([run.state, run.tests?.sha, run.handed?.sha, run.closings?.times], ['testing', sha, sha, 1])
    assert.deepEqual(await untouched(s), UNTOUCHED)
    s.o.exits(open155(s)[0].id)
    await pass(s, 30_000)
    assert.deepEqual([(await runOf(s)).state, labels(s), bodies(s).at(-1), testsTerminals(s).length], ['blocked', [Q, B].sort(), SECOND, 2])
    assert.deepEqual(await untouched(s), UNTOUCHED)
  })
}

test('#157: the outcome is in the last lines of the terminal that ended by itself — it is counted at once, not the end of the terminal: passed — merged; failed — back to the agent', async () => {
  for (const outcome of ['pass', 'fail'] as const) {
    const s = await stand()
    const sha = await testing(s)
    const [first] = testsTerminals(s)
    s.o.finish(first.id, outcome)
    s.o.exits(first.id)
    await pass(s, 5_000)
    if (outcome === 'pass') await pass(s, 5_000)
    assert.equal(testsTerminals(s).length, 1)
    assert.ok(!bodies(s).includes(AGAIN(sha)), outcome)
    assert.deepEqual([merged(s), (await runOf(s)).returns, (await runOf(s)).closings ?? null], outcome === 'pass' ? [true, 0, null] : [false, 1, null])
    await closeBench()
  }
})

test('#157: a terminal with text is live while Orca lists it, and while Orca gives no whole list — nothing is run again; the list whole again — an ended one is noticed', async () => {
  const s = await stand()
  const sha = await testing(s)
  const [terminal] = testsTerminals(s)
  const same = async (what: string) => assert.deepEqual([testsTerminals(s).length, (await runOf(s)).state, (await runOf(s)).closings ?? null, bodies(s).at(-1)], [1, 'testing', null, started(s, sha)], what)
  await pass(s, 300_000)
  await same('listed')
  for (const lists of ['part', 'fails'] as const) {
    s.o.lists = lists
    await pass(s, 120_000)
    await same(`live, the list: ${lists}`)
  }
  // Not listed for two looks only.
  s.o.lists = 'whole'
  Object.assign(terminal, { closed: true, exited: true })
  await pass(s, 10_000)
  Object.assign(terminal, { closed: false, exited: false })
  await pass(s, 60_000)
  await same('not listed for two looks')
  s.o.exits(terminal.id)
  for (const lists of ['part', 'fails'] as const) {
    s.o.lists = lists
    await pass(s, 120_000)
    await same(`ended, the list: ${lists}`)
  }
  s.o.lists = 'whole'
  await pass(s, 30_000)
  assert.deepEqual([testsTerminals(s).length, bodies(s).filter((b) => b === AGAIN(sha)).length], [2, 1])
})

test('#157: the shell of the tests ends before the plugin looked at them — the mark of their start in its last lines counts: tested again once, then «Ждёт тебя», never a new terminal without end', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  const sha = await work(s)
  await done(s)
  idle(s)
  s.o.exits(testsTerminals(s)[0].id)
  await pass(s, 30_000)
  assert.deepEqual([testsTerminals(s).length, (await runOf(s)).closings?.times, bodies(s).filter((b) => b === AGAIN(sha)).length], [2, 1, 1])
  s.o.exits(open155(s)[0].id)
  await pass(s, 30_000)
  assert.deepEqual([testsTerminals(s).length, (await runOf(s)).state, bodies(s).at(-1)], [2, 'blocked', SECOND])
})

// --- the terminal of the steps after the merge closed (#155) ----------------------------------------------------------------

/** The task merged, the terminal of the steps after the merge open, its command going on as `after` says. */
async function mergedWith(s: Stand, after: 'going' | 'not begun' | 'not seen'): Promise<void> {
  s.o.outcome = (text) => (text.includes('make restart-mail') ? null : 'pass')
  s.o.starts = (_line, t) => after !== 'not begun' || t.title !== 'После слияния #44 · плагин'
  await work(s)
  await done(s)
  idle(s)
  for (let k = 0; k < 6 && afterTerminals(s).length === 0; k++) await pass(s, 5_000)
  assert.deepEqual([afterTerminals(s).length, (await runOf(s)).state, (await runOf(s)).after?.began], [1, 'merged', false])
  if (after === 'going') await pass(s, 5_000)
}
const FAILED_STEPS = '- После слияния: ⚠ `make restart-mail` — упала; ⚠ `make cache-clear` — упала; ⚠ `make warm` — упала.'

for (const closedReads of ['empty', 'error'] as const) {
  test(`#155: «После слияния» closed amid its steps, or before its start was seen (Orca reads it ${closedReads === 'empty' ? 'as empty' : 'with an error'}) — within a minute the steps without an outcome are written as failed, no new terminal; the task stays merged`, async () => {
    for (const after of ['going', 'not seen'] as const) {
      const s = await stand()
      s.o.closedReads = closedReads
      await mergedWith(s, after)
      s.o.close(afterTerminals(s)[0].id)
      await pass(s, 55_000)
      const final = bodies(s).at(-1)!
      assert.ok(final.startsWith('🤖 Влито: PR #101'), final)
      assert.ok(final.includes(FAILED_STEPS), final)
      assert.ok(final.includes(`- ⚠ Рабочее место задачи «#44 ${TITLE}» не убрано: терминал основной копии закрыт — уберите его в Orca.`), final)
      const run = await runOf(s)
      assert.deepEqual([afterTerminals(s).length, run.state, run.after?.failed.length, run.after?.tab, s.o.notifications.map((n) => n.title)], [1, 'merged', 3, 'keep', ['#44 влито']])
      await pass(s, 120_000)
      await round(s)
      assert.equal(afterTerminals(s).length, 1)
      await closeBench()
    }
  })
}

test('#155: a step seen to pass before the terminal was closed stays passed; an open terminal whose command does not begin still gets up to three tries', async () => {
  {
    const s = await stand()
    await mergedWith(s, 'going')
    const [t] = afterTerminals(s)
    t.lines.push(`${(await runOf(s)).after?.marker}-0-pass`)
    await pass(s, 5_000)
    s.o.close(t.id)
    await pass(s, 55_000)
    assert.ok(bodies(s).at(-1)!.includes('- После слияния: `make restart-mail` — выполнена; ⚠ `make cache-clear` — упала; ⚠ `make warm` — упала.'), bodies(s).at(-1))
    assert.equal(afterTerminals(s).length, 1)
    await closeBench()
  }
  const s = await stand()
  await mergedWith(s, 'not begun')
  await pass(s, 55_000)
  assert.equal(afterTerminals(s).length, 1)
  await pass(s, 15_000)
  assert.deepEqual(afterTerminals(s).map((t) => t.closed), [true, false])
  // The second tab is closed by a person before its start: no third one.
  s.o.close(afterTerminals(s)[1].id)
  await pass(s, 55_000)
  assert.equal(afterTerminals(s).length, 2)
  assert.ok(bodies(s).at(-1)!.includes(FAILED_STEPS), bodies(s).at(-1))
})

test('#157: the shell of «После слияния» ends by itself amid its steps — the outcomes in its last lines count, the steps without one are written as failed, no new terminal; every outcome there — all green', async () => {
  for (const endedReads of ['lines', 'empty'] as const) {
    const s = await stand()
    s.o.endedReads = endedReads
    await mergedWith(s, 'going')
    const [t] = afterTerminals(s)
    // The first step passed and the shell ended between two looks of the plugin.
    t.lines.push(`${(await runOf(s)).after?.marker}-0-pass`)
    s.o.exits(t.id)
    await pass(s, 15_000)
    assert.equal((await runOf(s)).after?.endedAt, null)
    await pass(s, 15_000)
    const final = bodies(s).at(-1)!
    assert.ok(final.includes(endedReads === 'lines' ? '- После слияния: `make restart-mail` — выполнена; ⚠ `make cache-clear` — упала; ⚠ `make warm` — упала.' : FAILED_STEPS), final)
    assert.ok(final.includes(`- ⚠ Рабочее место задачи «#44 ${TITLE}» не убрано: терминал основной копии закрыт — уберите его в Orca.`), final)
    await pass(s, 60_000)
    assert.deepEqual([afterTerminals(s).length, (await runOf(s)).state], [1, 'merged'])
    await closeBench()
  }
  const s = await stand()
  await mergedWith(s, 'going')
  s.o.outcome = () => 'pass'
  s.o.finish(afterTerminals(s)[0].id, 'pass')
  s.o.exits(afterTerminals(s)[0].id)
  await pass(s, 5_000)
  assert.ok(bodies(s).at(-1)!.includes('`make restart-mail` — выполнена; `make cache-clear` — выполнена; `make warm` — выполнена.'), bodies(s).at(-1))
  assert.deepEqual([(await runOf(s)).after?.removal, afterTerminals(s).length], ['done', 1])
})

test('#155: «После слияния» whose terminal reads empty, or whose opening Orca did not answer, while the list is in part or not given — waited for, no second terminal; the list whole again — the same steps followed; not there a minute later — written as failed', async () => {
  for (const lists of ['part', 'fails'] as const) {
    const s = await stand()
    // The answer to the opening of the steps alone is lost.
    s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
    await work(s)
    await done(s)
    idle(s)
    await pass(s, 5_000)
    s.o.finish(testsTerminals(s)[0].id, 'pass')
    s.o.createFails = { made: true }
    s.o.lists = 'whole'
    s.pulls.beforeMerge = async () => {
      s.o.lists = lists
    }
    await pass(s, 180_000)
    assert.deepEqual([afterTerminals(s).length, (await runOf(s)).after?.terminalId, (await runOf(s)).after?.endedAt], [1, null, null], lists)
    s.o.lists = 'whole'
    await pass(s, 10_000)
    assert.ok(bodies(s).at(-1)!.includes('`make restart-mail` — выполнена; `make cache-clear` — выполнена; `make warm` — выполнена.'), bodies(s).at(-1))
    assert.equal(afterTerminals(s).length, 1)
    await closeBench()
  }
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  await work(s)
  await done(s)
  idle(s)
  await pass(s, 5_000)
  s.o.finish(testsTerminals(s)[0].id, 'pass')
  s.o.createFails = { made: false }
  await pass(s, 90_000)
  assert.equal(afterTerminals(s).length, 0)
  assert.ok(bodies(s).at(-1)!.includes(FAILED_STEPS), bodies(s).at(-1))
  assert.ok(bodies(s).at(-1)!.includes('- ⚠ терминал основной копии не открылся или закрыт ('), bodies(s).at(-1))
})

test('tests that never end in time count as red', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? null : 'pass')
  await work(s)
  await done(s)
  s.clock.now += DELIVER_LIMITS.runMs + 1000
  await ticks(s, 1)
  assert.ok(bodies(s).at(-1)!.includes('тесты не закончились за 6 ч 0 мин'), bodies(s).at(-1))
})

test('the line of the steps after the merge does not begin: its terminal is closed and a new one runs them; Orca\'s lost answer — the terminal found by its mark', async () => {
  const s = await stand()
  let opened = 0
  s.o.starts = (_line, t) => t.title !== 'После слияния #44 · плагин' || opened++ > 0
  await work(s)
  await done(s)
  await ticks(s, 3)
  assert.deepEqual([afterTerminals(s).length, (await runOf(s)).state], [1, 'merged'])
  s.clock.now += DELIVER_LIMITS.startMs + 1000
  // The second terminal: Orca makes it, but its answer is lost.
  s.o.createFails = { made: true }
  await ticks(s, 3)
  // The first closed as not started; the second, all green, closed too (#124).
  assert.deepEqual(afterTerminals(s).map((t) => t.closed), [true, true])
  assert.ok(bodies(s).at(-1)!.includes('- После слияния: `make restart-mail` — выполнена; `make cache-clear` — выполнена; `make warm` — выполнена.'), bodies(s).at(-1))
  assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), false)
  assert.deepEqual(s.o.notifications, [{ title: '#44 влито', body: TITLE }])
})

test('the steps after the merge never begin: three terminals at most, each closed; the steps written as not run, the workspace kept', async () => {
  const s = await stand()
  s.o.starts = (_line, t) => t.title !== 'После слияния #44 · плагин'
  await work(s)
  await done(s)
  for (let k = 0; k < DELIVER_LIMITS.tries; k++) {
    await ticks(s, 3)
    s.clock.now += DELIVER_LIMITS.startMs + 1000
  }
  await ticks(s, 2)
  assert.deepEqual(afterTerminals(s).map((t) => t.closed), [true, true, true])
  const final = bodies(s).at(-1)!
  assert.ok(final.includes('- ⚠ терминал основной копии не принял команду (она не началась за 1 мин)'), final)
  // Every command written as not run is in the final comment, and the reason (#124).
  assert.ok(final.includes('- После слияния: ⚠ `make restart-mail` — упала; ⚠ `make cache-clear` — упала; ⚠ `make warm` — упала.'), final)
  assert.ok(final.includes(`- ⚠ Рабочее место задачи «#44 ${TITLE}» не убрано: терминал основной копии не принял команду — уберите его в Orca.`), final)
  assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), true)
  assert.deepEqual(s.o.notifications.map((n) => n.title), ['#44 влито'])
})

// --- the terminal of the steps after the merge at their end (#124) -----------------------------------------------------

/** The stand's worker anew, its commands through `over` first: a result there stands for the command's own. */
function rewired(s: Stand, over: (file: string, args: readonly string[]) => RunResult | null): void {
  const base = s.pulls.sys
  const sys: Sys = { ...base, run: async (file, args, options) => over(file, args) ?? base.run(file, args, options) }
  s.runs = new Runs(s.o.orca, sys, { now: () => s.clock.now, fetch: async () => ({ status: 404, text: async () => '' }), changed: (v) => s.views.push(v), wait: async () => undefined })
  s.o.launchHook = (event) => s.runs.launches.apply(event)
}
const merged = (s: Stand) => s.pulls.prs[0]?.state === 'MERGED'
const failed = (stderr: string): RunResult => ({ code: 1, stdout: '', stderr })

test('#124: no step applies to the change of the merge — all green: the terminal of the removal is closed', async () => {
  const s = await stand({ afterMerge: [{ run: ['make migrate'], if_changed: ['db'] }, { note: 'Миграции влиты: проверьте базу.', if_changed: ['db'] }] })
  await work(s)
  await done(s)
  await ticks(s)
  const after = s.o.terminal('После слияния #44 · плагин')!
  assert.equal(after.sent[0].includes('make migrate'), false)
  assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), false)
  assert.ok(bodies(s).at(-1)!.includes('- После слияния: шагов нет.'), bodies(s).at(-1))
  assert.deepEqual([after.closed, (await runOf(s)).after?.tab], [true, 'closed'])
  assert.deepEqual(s.o.notifications, [{ title: '#44 влито', body: TITLE }])
})

test('#124: the main checkout not updated, the config of the base branch not read, a condition not decided — no steps, and that is no green: the terminal stays', async () => {
  // The main checkout has no branch master (it is on another one): not updated.
  {
    const s = await stand()
    await s.b.git(s.b.main, 'checkout', '--quiet', '-b', 'experiment')
    await s.b.git(s.b.main, 'branch', '--quiet', '-D', 'master')
    await work(s)
    await done(s)
    await ticks(s)
    const final = bodies(s).at(-1)!
    assert.ok(final.includes('- Основная копия: не обновлена (ошибка ниже), шаги после слияния не выполнялись.'), final)
    assert.ok(final.includes('- После слияния: шагов нет.'), final)
    assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), false)
    assert.deepEqual([(await runOf(s)).after?.action, (await runOf(s)).after?.planned], ['failed', false])
    assert.deepEqual(afterTerminals(s).map((t) => t.closed), [false])
    await open?.done()
    open = undefined
  }
  // The config of the base branch not read after the merge.
  {
    const s = await stand()
    rewired(s, (file, args) => (merged(s) && file === 'git' && args[0] === 'show' ? failed('fatal: bad object') : null))
    await work(s)
    await done(s)
    await ticks(s)
    const final = bodies(s).at(-1)!
    assert.ok(final.includes('- ⚠ шаги после слияния не решены: конфиг базовой ветки не прочитан'), final)
    assert.ok(final.includes('- После слияния: шагов нет.'), final)
    assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), false)
    assert.deepEqual([(await runOf(s)).after?.action, (await runOf(s)).after?.planned], ['pulled', false])
    assert.deepEqual(afterTerminals(s).map((t) => t.closed), [false])
    await open?.done()
    open = undefined
  }
  // docker ps does not answer: a step of `if_running` not decided; the step that applies passes all the same.
  {
    const s = await stand({ afterMerge: [{ run: ['docker restart shop-app'], if_running: 'shop-app' }, { run: ['make warm'] }] })
    rewired(s, (file) => (file === 'docker' ? failed('Cannot connect to the Docker daemon') : null))
    await work(s)
    await done(s)
    await ticks(s)
    const final = bodies(s).at(-1)!
    assert.ok(final.includes('- После слияния: `make warm` — выполнена.'), final)
    assert.ok(final.includes('- ⚠ docker ps не ответил (Cannot connect to the Docker daemon): шаги с условием «контейнер запущен» пропущены'), final)
    assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), false)
    assert.deepEqual(afterTerminals(s).map((t) => t.closed), [false])
  }
})

test('#124: the workspace of the task not removed — the terminal of the steps stays, though every step passed', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('orca worktree rm') ? 'fail' : 'pass')
  await work(s)
  await done(s)
  await ticks(s)
  const final = bodies(s).at(-1)!
  assert.ok(final.includes('- После слияния: `make restart-mail` — выполнена; `make cache-clear` — выполнена; `make warm` — выполнена.'), final)
  assert.ok(final.includes(`- ⚠ Рабочее место задачи «#44 ${TITLE}» не убрано: Orca не убрала его`), final)
  assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), true)
  assert.deepEqual([afterTerminals(s).map((t) => t.closed), (await runOf(s)).after?.tab], [[false], 'keep'])
})

test('#124: a restart in the middle of the steps keeps the decision — green: closed after the outcomes are kept; red: stays; a restart between the decision and the close closes it; a run an older version began stays', async () => {
  const restart = (s: Stand) => new Runs(s.o.orca, s.pulls.sys, { now: () => s.clock.now, fetch: async () => ({ status: 404, text: async () => '' }), changed: () => undefined, wait: async () => undefined })
  const halfway = async (s: Stand) => {
    s.o.outcome = (text) => (text.includes('make warm') ? null : 'pass')
    await work(s)
    await done(s)
    await ticks(s)
    const after = s.o.terminal('После слияния #44 · плагин')!
    assert.deepEqual([(await runOf(s)).after?.endedAt, (await runOf(s)).after?.index, after.closed], [null, 2, false])
    return after
  }
  // Green: the new worker reads the same terminal on; the close comes after the run keeps the outcomes.
  {
    const s = await stand()
    const after = await halfway(s)
    const again = restart(s)
    const call = s.o.orca.host.call.bind(s.o.orca.host)
    const seen: unknown[] = []
    s.o.orca.host.call = (async (method: string, params: Record<string, unknown>) => {
      if (method === 'terminal.close' && params.terminalId === after.id) seen.push((s.storage.get(runKey('p1', 44)) as Run).after)
      return call(method as never, params as never)
    }) as typeof s.o.orca.host.call
    s.o.finish(after.id, 'pass')
    for (let i = 0; i < 6; i++) await again.tick()
    assert.equal(after.closed, true)
    const kept = seen[0] as Run['after']
    assert.deepEqual([kept?.index, kept?.failed, kept?.removal, kept?.tab, kept?.endedAt !== null], [3, [], 'done', 'close', true])
    assert.deepEqual((await runOf(s)).after?.tab, 'closed')
    assert.equal(bodies(s).filter((b) => b.startsWith('🤖 Влито:')).length, 1)
    // A restart between the decision and the close: the next tick closes it, once.
    const stored = s.storage.get(runKey('p1', 44)) as Run
    s.storage.set(runKey('p1', 44), { ...stored, after: { ...stored.after, tab: 'close' } })
    after.closed = false
    s.o.own.add(after.id)
    for (let i = 0; i < 3; i++) await restart(s).tick()
    assert.equal(after.closed, true)
    assert.deepEqual([(await runOf(s)).after?.tab, s.o.callsOf('terminal.close').filter((p) => p.terminalId === after.id).length], ['closed', 2])
    assert.equal(bodies(s).filter((b) => b.startsWith('🤖 Влито:')).length, 1)
    await open?.done()
    open = undefined
  }
  // Red: the last step fails after the restart — the terminal stays.
  {
    const s = await stand()
    const after = await halfway(s)
    const again = restart(s)
    s.o.finish(after.id, 'fail')
    for (let i = 0; i < 6; i++) await again.tick()
    assert.ok(bodies(s).at(-1)!.includes('⚠ `make warm` — упала'), bodies(s).at(-1))
    assert.deepEqual([after.closed, (await runOf(s)).after?.tab], [false, 'keep'])
    await open?.done()
    open = undefined
  }
  // A run an older version began (no `planned`): the terminal stays, all green as it is.
  {
    const s = await stand()
    const after = await halfway(s)
    const stored = s.storage.get(runKey('p1', 44)) as Run
    const { planned: _planned, ...older } = stored.after!
    s.storage.set(runKey('p1', 44), { ...stored, after: older })
    const again = restart(s)
    s.o.finish(after.id, 'pass')
    for (let i = 0; i < 6; i++) await again.tick()
    assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), false)
    assert.deepEqual([after.closed, (await runOf(s)).after?.tab], [false, 'keep'])
  }
})

// --- the parts ---------------------------------------------------------------------------------------------------------

test('the lines typed into a terminal: the banner, the command in its directory, the mark of its exit code, for each shell', () => {
  assert.equal(
    bannerLine('agent-queue: полные тесты на 3f2a1c9', 'make test', null, '/w/main', 'posix', 'aq-check-x1'),
    `echo 'agent-queue: полные тесты на 3f2a1c9'; (make test) && echo "aq-check-x1-"pass || echo "aq-check-x1-"fail`
  )
  assert.equal(markedLine('a; b || c', '/w/my shop', '/w/my shop', 'posix', 'm'), `(cd '/w/my shop' && a; b || c) && echo "m-"pass || echo "m-"fail`)
  assert.equal(
    markedLine('npm test', 'C:\\w\\shop', 'C:\\w\\shop', 'powershell', 'm'),
    `Set-Location -LiteralPath 'C:\\w\\shop'; npm test; if ($?) { 'm-' + 'pass' } else { 'm-' + 'fail' }`
  )
  assert.equal(markedLine('npm test', 'C:\\w\\shop', 'C:\\w\\shop', 'cmd', 'm'), `cd /d "C:\\w\\shop" && npm test && echo m-^pass || echo m-^fail`)
})

test('the lines terminals open with: the mark of the start first; the steps after the merge one after another, each with its mark, then the removal', () => {
  assert.equal(
    testsLine('agent-queue: полные тесты на 3f2a1c9', 'make test', '/w/main', 'posix', 'aq-check-x1'),
    `echo "aq-check-x1-"start; echo 'agent-queue: полные тесты на 3f2a1c9'; (make test) && echo "aq-check-x1-"pass || echo "aq-check-x1-"fail`
  )
  assert.equal(
    afterLine(['make a', 'make b'], 1, '/w/wt', '/w/main', 'posix', 'm'),
    `echo "m-"start; (cd '/w/main' && make b) && echo "m-1-"pass || echo "m-1-"fail; (orca worktree rm --worktree 'path:/w/wt' --run-hooks --json) && echo "m-rm-"pass || echo "m-rm-"fail`
  )
  assert.equal(
    afterLine(['npm run a'], 0, null, 'C:\\w\\shop', 'powershell', 'm'),
    `'m-' + 'start'; Set-Location -LiteralPath 'C:\\w\\shop'; npm run a; if ($?) { 'm-0-' + 'pass' } else { 'm-0-' + 'fail' }`
  )
  assert.equal(
    afterLine(['npm run a'], 0, 'C:\\w\\wt', 'C:\\w\\shop', 'cmd', 'm'),
    `echo m-^start& cd /d "C:\\w\\shop" && npm run a && echo m-0-^pass || echo m-0-^fail& orca worktree rm --worktree "path:C:\\w\\wt" --run-hooks --json && echo m-rm-^pass || echo m-rm-^fail`
  )
})

test('the steps after the merge that apply, as the kit decides them: `if_changed` by the change of the merge, `if_running` by the running containers', async () => {
  const calls: string[][] = []
  const sys: Sys = {
    platform: 'linux',
    readText: async () => null,
    writeText: async () => undefined,
    move: async () => false,
    which: async () => null,
    async run(file, args) {
      calls.push([file, ...args])
      if (file === 'git') return { code: 0, stdout: args.includes('db') ? 'db/2026_add.sql\n' : '', stderr: '' }
      return { code: 0, stdout: 'shop-app\nshop-db\n', stderr: '' }
    }
  }
  const plan = await afterMergePlan(sys, '/w/main', 'a1', 'b2', [
    { run: ['make migrate'], if_changed: ['db'] },
    { run: ['make assets'], if_changed: ['web'] },
    { run: ['docker restart shop-app'], if_running: 'shop-app' },
    { run: ['docker restart shop'], if_running: 'shop' },
    { note: 'Миграции: проверьте базу.', if_changed: ['db'] },
    { run: ['make warm'] }
  ])
  assert.deepEqual(plan, { steps: ['make migrate', 'docker restart shop-app', 'make warm'], notes: ['Миграции: проверьте базу.'], decided: true })
  assert.deepEqual(calls[0], ['git', 'diff', '--name-only', '--no-relative', 'a1', 'b2', '--', 'db'])
  // docker is asked once; when it does not answer, its steps are skipped with a note.
  assert.equal(calls.filter((c) => c[0] === 'docker').length, 1)
  const down = await afterMergePlan({ ...sys, run: async (file) => (file === 'docker' ? { code: 127, stdout: '', stderr: 'docker: not found', missing: true } : { code: 0, stdout: '', stderr: '' }) }, '/w', 'a', 'b', [
    { run: ['docker restart shop-app'], if_running: 'shop-app' }
  ])
  assert.deepEqual(down, { steps: [], notes: ['⚠ docker ps не ответил (docker: not found): шаги с условием «контейнер запущен» пропущены'], decided: false })
  // git diff that fails: its step skipped with a note, the plan not decided.
  const blind = await afterMergePlan({ ...sys, run: async () => ({ code: 128, stdout: '', stderr: 'fatal: bad revision' }) }, '/w', 'a', 'b', [{ run: ['make migrate'], if_changed: ['db'] }, { run: ['make warm'] }])
  assert.deepEqual([blind.steps, blind.decided], [['make warm'], false])
})

test('the PR body: why, the commits, the plugin\'s full run, the section «Самопроверка» as it is, Closes #N', () => {
  const body = prBody({ number: 44, title: TITLE, subjects: ['письмо: текст'], command: 'make test', sha: 'a'.repeat(40), section: '## Самопроверка\n\n```text\nX\n```', terminal: 'Тесты #44 · плагин' })
  assert.equal(
    body,
    [
      '## Зачем',
      '',
      `Задача #44: ${TITLE}.`,
      '',
      '## Что сделано',
      '',
      '- письмо: текст',
      '',
      '## Проверка',
      '',
      `Полные тесты \`make test\` на \`${'a'.repeat(40)}\` — зелёные: их запустил плагин Agent Queue в терминале «Тесты #44 · плагин» рабочего места задачи. Пункты «Готово, когда» сверены с отчётом агента.`,
      '',
      '## Самопроверка\n\n```text\nX\n```',
      '',
      'Closes #44',
      ''
    ].join('\n')
  )
})
