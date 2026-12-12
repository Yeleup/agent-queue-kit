// `orca plugin test` (tests/plugin.sh runs it): steps 4–6 of a task the plugin runs (plugin/deliver.ts) — the hand-in
// of the agent, the full tests in the plugin's terminal of the task's workspace, the check of the report against
// «Готово, когда», the PR and its merge as `agent-queue merge` merges it, the main checkout and the steps after the
// merge in a terminal of Orca, the notification and the removal of the workspace; the returns to the agent and the
// requests to update the branch. Git is real (a bare origin, the main checkout and the task's worktree:
// plugin/fixtures/repo.ts), and so is the merge of a PR on that origin (plugin/fixtures/pulls.ts); GitHub's issues and
// Orca are stand-ins (plugin/fixtures/github.ts, plugin/fixtures/orca.ts). The issues, names and commands are invented.
import { afterEach, assert, test } from 'orca/testing'
import { join } from 'node:path'
import { configOf, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { fakeOrca, type FakeOrca } from './fixtures/orca.ts'
import { withPulls, type Pulls } from './fixtures/pulls.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import { readdir } from 'node:fs/promises'
import { ATTEMPTS_DIR, DELIVER_LIMITS, afterMergePlan, bannerLine, markedLine, prBody } from './deliver.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED } from './queue.ts'
import type { Sys } from './sys.ts'
import { REPORT_PATH, Runs, runKey, type Run } from './take.ts'
import type { TaskView } from './protocol.ts'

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
async function stand(over: { afterMerge?: unknown[] } = {}): Promise<Stand> {
  const config = configOf('plugin', { tests: { full: 'make test' }, after_merge: over.afterMerge ?? AFTER })
  open = await bench({ base: 'master', files: { '.agent-queue/config.json': config, 'app.txt': 'v1\n', 'mail.txt': 'привет\n' } })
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
    { id: 'ws-1', kind: 'worktree', name: `#44 ${TITLE}`, projectId: 'p1', path: W, branch: 'agent/issue-44', hostId: 'local' }
  )
  o.agents.push({ terminalId: 'term-1', agent: 'claude', state: 'working', sessionId: 'session-1', workspaceId: 'ws-1' })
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

/** The agent's turn ends: Orca's event «done» of its session. */
async function done(s: Stand): Promise<void> {
  await s.runs.status({ workspaceId: 'ws-1', terminalId: 'term-1', sessionId: 'session-1', state: 'working' })
  await s.runs.status({ workspaceId: 'ws-1', terminalId: 'term-1', sessionId: 'session-1', state: 'done' })
}

/** The worker's timer: the terminals of the task read again, a few times. */
async function ticks(s: Stand, n = 12): Promise<void> {
  for (let i = 0; i < n; i++) await s.runs.tick()
}

const readOf = (gh: FakeGitHub) => ({
  issues: gh.issues.filter((i) => !gh.closed.has(i.number)),
  states: Object.fromEntries([...gh.closed].map((n) => [n, 'CLOSED'])) as Record<number, string>,
  login: gh.login
})
const round = (s: Stand) => s.runs.round(s.project, readOf(s.gh), null)
const bodies = (s: Stand) => s.gh.thread(44).map((c) => c.body)
const labels = (s: Stand) => s.gh.issues[0].labels.map((l) => l.name).sort()
const runOf = async (s: Stand) => (await s.runs.get('p1', 44)) as Run
const originHas = async (s: Stand, sha: string) => (await s.b.sys.run('git', ['merge-base', '--is-ancestor', sha, 'refs/heads/master'], { cwd: s.b.origin })).code === 0
const short = (sha: string) => sha.slice(0, 7)

// --- the whole way ------------------------------------------------------------------------------------------------------

test('the agent hands in: the full tests in the plugin\'s terminal of the task\'s workspace, the check, the PR merged as the kit merges it, the main checkout, the steps after the merge, «#44 влито», the workspace removed', async () => {
  const s = await stand()
  const sha = await work(s)
  await done(s)
  // The tests run in a terminal of their own in the task's workspace, on that commit; the issue says so.
  const tests = s.o.terminal('Тесты #44 · плагин')
  assert.ok(tests)
  assert.equal(tests.workspaceId, 'ws-1')
  assert.equal(tests.sent.length, 1)
  assert.ok(tests.sent[0].startsWith(`echo 'agent-queue: полные тесты на ${short(sha)}'; (make test) && echo "aq-check-`), tests.sent[0])
  assert.equal(bodies(s).at(-1), `🤖 Полные тесты на \`${short(sha)}\`: \`make test\` в терминале «Тесты #44 · плагин» рабочего места задачи (${OWNER}).`)
  let view = s.views.at(-1)!
  assert.deepEqual(
    [view.state, view.steps.map((x) => x.state), view.steps[3].sha, view.tests?.state],
    ['testing', ['done', 'done', 'done', 'active', 'pending', 'pending'], sha, 'running']
  )
  // The tests end green: the report checked, the PR made and merged, the issue closed.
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
  // The steps after the merge that apply, in the order of the config, in a terminal of the main checkout; then Orca
  // removes the task's workspace there.
  const after = s.o.terminal('После слияния #44 · плагин')
  assert.ok(after)
  assert.equal(after.workspaceId, 'ws-main')
  const q = `'${s.b.main}'`
  assert.deepEqual(
    after.sent.map((line) => line.replace(/ && echo "aq-check-.*$/, '')),
    [`(cd ${q} && make restart-mail)`, `(cd ${q} && make cache-clear)`, `(cd ${q} && make warm)`, `(orca worktree rm --worktree 'path:${s.W}' --run-hooks --json)`]
  )
  assert.equal(s.o.workspaces.some((w) => w.id === 'ws-1'), false)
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
  // Nothing more on the next rounds and ticks: one merge, one final comment.
  const count = bodies(s).length
  await round(s)
  await ticks(s, 3)
  assert.equal(bodies(s).length, count)
  assert.equal(s.pulls.prs.length, 1)
})

// --- back to the agent ---------------------------------------------------------------------------------------------------

test('red tests: the task goes back to its agent with the reason, a message in its terminal; after three returns the next failure blocks it', async () => {
  const s = await stand()
  s.o.outcome = (text) => (text.includes('make test') ? 'fail' : 'pass')
  const sha = await work(s)
  for (let k = 1; k <= DELIVER_LIMITS.returns; k++) {
    if (k > 1) await report(s, sha)
    await done(s)
    await ticks(s, 2)
    assert.equal(
      bodies(s).at(-1),
      `🤖 Вернул задачу агенту (${k} из ${DELIVER_LIMITS.returns}): полные тесты на \`${short(sha)}\` красные (\`make test\`, меньше минуты) — их вывод в терминале «Тесты #44 · плагин» рабочего места задачи.`
    )
    assert.ok(s.o.messages.at(-1)!.text.startsWith(`Agent Queue plugin: your work at ${short(sha)} goes back to you (${k} of 3): the full tests (make test) failed at ${short(sha)}`))
    assert.deepEqual([(await runOf(s)).state, labels(s)], ['launched', [Q, A].sort()])
    // The report of that attempt went to the archive of attempts: the agent writes a new one.
    const kept = await attempts(s)
    assert.deepEqual([kept.archived.length, kept.report], [k, false])
    assert.ok(kept.archived.every((name) => /^[0-9]{8}T[0-9]{6}Z-[0-9a-f]{7}\.json$/.test(name)), kept.archived.join(' '))
    s.clock.now += 60_000
  }
  // No report, or the same hand-in without a new turn of the agent: nothing is taken.
  await done(s)
  await round(s)
  assert.equal(s.o.terminals.filter((t) => t.title === 'Тесты #44 · плагин').length, DELIVER_LIMITS.returns)
  await report(s, sha)
  await round(s)
  assert.equal(s.o.terminals.filter((t) => t.title === 'Тесты #44 · плагин').length, DELIVER_LIMITS.returns)
  await done(s)
  await ticks(s, 2)
  assert.deepEqual(labels(s), [Q, B].sort())
  assert.ok(bodies(s).at(-1)!.startsWith(`🤖 Задача возвращалась агенту 3 раза, и снова: полные тесты на \`${short(sha)}\` красные`))
  assert.equal(s.pulls.prs.length, 0)
  assert.equal((await runOf(s)).state, 'blocked')
})

test('a point not met: the check of the report sends the task back; the report written anew passes and the PR is merged', async () => {
  const s = await stand()
  const sha = await work(s, 'app.txt', 'v2\n', false)
  await done(s)
  await ticks(s)
  assert.ok(bodies(s).at(-1)!.startsWith('🤖 Вернул задачу агенту (1 из 3): отчёт не сходится с «Готово, когда» задачи: points[0]: not met (met must be true)'), bodies(s).at(-1))
  assert.ok(s.o.messages.at(-1)!.text.includes('your report does not hold against «Готово, когда» of the task now: points[0]: not met'))
  assert.equal(s.pulls.prs.length, 0)
  // The agent checks the point and writes its report anew (the same commit): taken again, merged.
  await report(s, sha, true)
  await done(s)
  await ticks(s)
  assert.equal(s.pulls.prs[0]?.state, 'MERGED')
  assert.equal(await originHas(s, sha), true)
})

test('a workspace with uncommitted files, or work not pushed, goes back to the agent before any test', async () => {
  const s = await stand()
  const sha = await work(s)
  await s.b.write(join(s.W, 'notes.tmp'), 'черновик\n')
  await done(s)
  assert.equal(bodies(s).at(-1), '🤖 Вернул задачу агенту (1 из 3): в рабочем месте есть незакоммиченные или неотслеживаемые файлы (notes.tmp): сдаётся только закоммиченная работа.')
  assert.equal(s.o.terminals.length, 0)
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
  assert.equal(s.o.terminals.length, 0)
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
  assert.ok(s.o.messages.at(-1)!.text.includes(`the branch conflicts with origin/master, which moved on after ${short(sha)} (conflicts in app.txt)`))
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
    s.o.terminals.filter((t) => t.title === 'Тесты #44 · плагин').map((t) => t.sent[0].split(';')[0]),
    [`echo 'agent-queue: полные тесты на ${short(sha)}'`, `echo 'agent-queue: полные тесты на ${short(next)}'`]
  )
  assert.equal((await attempts(s)).archived.length, 1)
  assert.equal(s.pulls.prs[0].mergedHead, next)
  assert.equal(await originHas(s, next), true)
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
  assert.equal(s.o.terminals.filter((t) => t.title === 'Тесты #44 · плагин').length, 1)
  assert.equal(await originHas(s, sha), true)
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
  assert.deepEqual(plan, { steps: ['make migrate', 'docker restart shop-app', 'make warm'], notes: ['Миграции: проверьте базу.'] })
  assert.deepEqual(calls[0], ['git', 'diff', '--name-only', '--no-relative', 'a1', 'b2', '--', 'db'])
  // docker is asked once; when it does not answer, its steps are skipped with a note.
  assert.equal(calls.filter((c) => c[0] === 'docker').length, 1)
  const down = await afterMergePlan({ ...sys, run: async (file) => (file === 'docker' ? { code: 127, stdout: '', stderr: 'docker: not found', missing: true } : { code: 0, stdout: '', stderr: '' }) }, '/w', 'a', 'b', [
    { run: ['docker restart shop-app'], if_running: 'shop-app' }
  ])
  assert.deepEqual(down, { steps: [], notes: ['⚠ docker ps не ответил (docker: not found): шаги с условием «контейнер запущен» пропущены'] })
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
