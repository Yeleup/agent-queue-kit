// `orca plugin test`: the queue of a project as the panel shows it (screen A2) — read from
// GitHub by the rules of `agent-queue list` (a stand-in gh, plugin/fixtures/github.ts), grouped by the labels and the
// state of the issues, with the step and the times of a task from the kit's 🤖 comments — and the switch «Очередь
// включена» of this computer and the config of the project's base branch on origin, the only way the plugin may take
// new tasks of a project; a task a computer gave back to the queue and the card of that computer (task #108).
import { assert, test } from 'orca/testing'
import { configOf, fakeGit, fakeGitHub, issue } from './fixtures/github.ts'
import { emptyProject, isCode } from './readiness.ts'
import { commandText, stallText } from './take.ts'
import {
  baseConfig,
  baseState,
  LABEL_ACTIVE,
  LABEL_BLOCKED,
  LABEL_QUEUED,
  claimedAt,
  depsOf,
  groupQueue,
  mayTakeNew,
  queueEnabled,
  readQueue,
  returnedFrom,
  setQueueEnabled,
  startOfDay,
  stepOf,
  switchOffUnprepared,
  unpreparedOf
} from './queue.ts'

const Q = LABEL_QUEUED
const A = LABEL_ACTIVE
const B = LABEL_BLOCKED
const at = (iso: string) => Date.parse(iso)
const NOW = at('2026-12-10T12:00:00Z')
const MAIN = '/work/my-shop'
const CONFIG = `${MAIN}/.agent-queue/config.json`

/** A store of the plugin's storage in memory. */
function store() {
  const data: Record<string, unknown> = {}
  return {
    data,
    async get(key: string) {
      return (data[key] ?? null) as never
    },
    async set(key: string, value: unknown) {
      data[key] = value
    }
  }
}

// --- one issue -----------------------------------------------------------------------------------------------------

test('dependency lines are read as the kit reads them; other mentions are not dependencies', () => {
  assert.deepEqual(depsOf('Текст\nЗависит от #44\n'), [44])
  assert.deepEqual(depsOf('- [ ] **Зависит от:** #17, #12'), [12, 17])
  assert.deepEqual(depsOf('1. Depends on https://github.com/acme/my-shop/issues/9'), [9])
  assert.deepEqual(depsOf('> зависит от #3'), [3])
  assert.deepEqual(depsOf('Не зависит от #17\nСвязано с #18\nЗависимость #19'), [])
  assert.deepEqual(depsOf(null), [])
})

test('the step of a task in progress follows the newest of the kit\'s 🤖 comments of its author', () => {
  const comments = [
    { body: '🤖 Взял в работу (orca:t1). Ветка: `agent/issue-41`.', at: '2026-12-10T11:00:00Z' },
    { body: '🤖 Запустил агента задачи orca:t2 (orca:t1): worktree …', at: '2026-12-10T11:00:20Z' },
    { body: '🤖 Агент задачи orca:t2 принял задачу: пункты прочитаны', at: '2026-12-10T11:01:00Z' },
    { body: '🤖 План (orca:t2):\n1. …', at: '2026-12-10T11:05:00Z' },
    { body: '🤖 Реализовано, черновой PR #50 (коммит abc1234). Запускаю полный прогон.', at: '2026-12-10T11:40:00Z' },
    { body: '🤖 Самопроверка: 5 из 5 пунктов на abc1234.', at: '2026-12-10T11:50:00Z' }
  ]
  const upTo = (n: number) => issue(41, 'Тёмная тема', [Q, A], { comments: comments.slice(0, n) })
  assert.deepEqual([0, 1, 2, 3, 4, 5, 6].map((n) => stepOf(upTo(n))), ['taken', 'taken', 'taken', 'code', 'code', 'tests', 'merge'])
  // «Всё ещё в работе» is no step; another person's comment and a comment without 🤖 count for nothing.
  const other = issue(41, 'Тёмная тема', [Q, A], {
    comments: [
      ...comments.slice(0, 4),
      { body: '🤖 Всё ещё в работе: тесты', at: '2026-12-10T11:45:00Z' },
      { body: '🤖 Самопроверка: 5 из 5', at: '2026-12-10T11:46:00Z', author: 'stranger' },
      { body: 'Реализовано', at: '2026-12-10T11:47:00Z' }
    ]
  })
  assert.equal(stepOf(other), 'code')
  // The plugin's own comments of steps 4–6: its full tests, a task given back or a branch to update — the code again.
  const plugin = (...bodies: string[]) =>
    stepOf(issue(41, 'Тёмная тема', [Q, A], { comments: [...comments.slice(0, 4), ...bodies.map((body, i) => ({ body, at: `2026-12-10T12:0${i}:00Z` }))] }))
  assert.equal(plugin('🤖 Полные тесты на `abc1234`: `make test` в терминале «Тесты #41 · плагин» рабочего места задачи (plugin:a1).'), 'tests')
  assert.equal(plugin('🤖 Полные тесты на `abc1234`: …', '🤖 Вернул задачу агенту (1 из 3): полные тесты на `abc1234` красные …'), 'code')
  assert.equal(plugin('🤖 Полные тесты на `abc1234`: …', '🤖 Попросил агента обновить ветку: база `master` ушла вперёд …'), 'code')
  assert.equal(plugin('🤖 Полные тесты на `abc1234` зелёные: …', '🤖 Самопроверка: 5 из 5 пунктов на abc1234 — сверил плагин Agent Queue …'), 'merge')
})

test('#159: the plugin went on by itself over a background command — the comment of each cause means the code, also right after the comments of the claim and the launch, and after «Ждёт тебя»', () => {
  const run = { number: 41, title: 'Тёмная тема', owner: 'plugin:abcd1234' }
  const claim = ['🤖 Взял в работу (plugin:abcd1234). Ветка: `agent/issue-41`.', '🤖 Запустил агента задачи (plugin:abcd1234): рабочее место «#41 Тёмная тема».']
  const at = (bodies: string[]) => stepOf(issue(41, 'Тёмная тема', [Q, A], { comments: bodies.map((body, i) => ({ body, at: `2026-12-10T12:0${i}:00Z` })) }))
  assert.equal(at(claim), 'taken')
  for (const why of ['hung', 'lost'] as const) {
    assert.equal(at([...claim, commandText(run, why)]), 'code', why)
    assert.equal(at([...claim, stallText(run, 'command'), commandText(run, why)]), 'code', why)
  }
})

test('a task in progress counts its time from its newest claim', () => {
  const task = issue(41, 'Тёмная тема', [Q, A], {
    comments: [
      { body: '🤖 Взял в работу (orca:t1).', at: '2026-12-10T08:00:00Z' },
      { body: '🤖 Взял в работу (orca:t3), продолжаю с существующей ветки.', at: '2026-12-10T11:46:00Z' },
      { body: '🤖 Взял в работу (orca:x).', at: '2026-12-10T11:50:00Z', author: 'stranger' }
    ]
  })
  assert.equal(claimedAt(task), at('2026-12-10T11:46:00Z'))
  assert.equal(claimedAt(issue(42, 'Без комментариев', [Q, A])), null)
})

// --- the groups ------------------------------------------------------------------------------------------------------

test('the groups: agent:blocked waits for you (it outweighs agent:in-progress), agent:in-progress works, the rest is queued', () => {
  const issues = [
    issue(45, 'Скидка по промокоду', [Q], { createdAt: '2026-12-09T10:00:00Z', body: 'Зависит от #44' }),
    issue(44, 'Письмо о доставке', [Q], { createdAt: '2026-12-09T09:00:00Z' }),
    issue(43, 'Фильтр по дате', [Q, A, B], {
      comments: [{ body: '🤖 Нужен ответ: какой формат даты?', at: '2026-12-10T11:55:00Z' }]
    }),
    issue(41, 'Тёмная тема в кабинете', [Q, A], {
      createdAt: '2026-12-08T08:00:00Z',
      comments: [
        { body: '🤖 Взял в работу (orca:t1).', at: '2026-12-10T11:46:00Z' },
        { body: '🤖 Реализовано, PR #60.', at: '2026-12-10T11:58:00Z' }
      ]
    }),
    issue(42, 'Экспорт заказов в CSV', [Q, A], {
      createdAt: '2026-12-08T09:00:00Z',
      comments: [{ body: '🤖 Взял в работу (orca:t2).', at: '2026-12-10T11:59:00Z' }]
    }),
    issue(40, 'Только метка блокировки', [B])
  ]
  const groups = groupQueue(issues, {}, [])
  assert.deepEqual(groups.waiting.map((t) => [t.number, t.since]), [
    [40, null],
    [43, at('2026-12-10T11:55:00Z')]
  ])
  assert.deepEqual(groups.working.map((t) => [t.number, t.step, t.since]), [
    [41, 'tests', at('2026-12-10T11:46:00Z')],
    [42, 'taken', at('2026-12-10T11:59:00Z')]
  ])
  assert.deepEqual(groups.queued.map((t) => [t.number, t.next, t.waits]), [
    [44, true, []],
    [45, false, ['#44']]
  ])
  assert.equal(groups.waiting[1].url, 'https://github.com/acme/my-shop/issues/43')
})

test('the queue: by the time of creation; «следующая» is the first that can be taken — no open dependency', () => {
  const issues = [
    issue(50, 'Ждёт закрытую', [Q], { createdAt: '2026-12-09T08:00:00Z', body: 'Зависит от #30' }),
    // A comment of the kit's old autopilot holds nothing back any more.
    issue(48, 'С комментарием «Отложено»', [Q], {
      createdAt: '2026-12-08T08:00:00Z',
      comments: [{ body: '🤖 Отложено до 2026-12-10T15:00:00Z: лимиты агента', at: '2026-12-10T10:00:00Z' }]
    }),
    issue(47, 'Ждёт несуществующую', [Q], { createdAt: '2026-12-07T08:00:00Z', body: 'Зависит от #999' }),
    issue(46, 'Ждёт открытую вне очереди', [Q], { createdAt: '2026-12-06T08:00:00Z', body: 'Зависит от #31' }),
    issue(49, 'Ещё одна', [Q], { createdAt: '2026-12-09T09:00:00Z' })
  ]
  const groups = groupQueue(issues, { 30: 'CLOSED', 31: 'OPEN' }, [])
  assert.deepEqual(groups.queued.map((t) => [t.number, t.next, t.waits]), [
    [46, false, ['#31']],
    [47, false, ['#999?']],
    [48, true, []],
    [50, false, []],
    [49, false, []]
  ])
  assert.equal(groups.queued.some((t) => 'deferredUntil' in t), false)
})

test('#108: a task a computer gave back, its workspace not prepared there — «вернулась с <computer>» by the newest 🤖 comment of its author', () => {
  const back = '🤖 На компьютере plugin:0a1b2c3d проект не подготовить: подготовка рабочего места «#52 Экспорт» не прошла (код 1), а на этом компьютере она ещё ни разу не проходила; агента не запускал.'
  const claim = '🤖 Взял в работу (plugin:0a1b2c3d), попытка 1.'
  const issues = [
    issue(52, 'Экспорт', [Q], { createdAt: '2026-12-08T08:00:00Z', comments: [{ body: claim, at: '2026-12-10T09:00:00Z' }, { body: back, at: '2026-12-10T09:05:00Z' }] }),
    // Given back, then taken and freed by another computer: the newest comment is not the giving back.
    issue(53, 'Отчёт', [Q], {
      createdAt: '2026-12-08T09:00:00Z',
      comments: [{ body: back, at: '2026-12-10T09:05:00Z' }, { body: '🤖 Взял в работу (plugin:9f8e7d6c), попытка 2.', at: '2026-12-10T10:00:00Z' }]
    }),
    // The words of someone else are not the plugin's.
    issue(54, 'Чужие слова', [Q], { createdAt: '2026-12-08T10:00:00Z', comments: [{ body: back, at: '2026-12-10T09:05:00Z', author: 'someone' }] })
  ]
  assert.deepEqual(issues.map((i) => returnedFrom(i)), ['plugin:0a1b2c3d', null, null])
  const groups = groupQueue(issues, {}, [])
  assert.deepEqual(groups.queued.map((t) => [t.number, t.returnedFrom ?? null, t.next]), [
    [52, 'plugin:0a1b2c3d', true],
    [53, null, false],
    [54, null, false]
  ])
})

test('#108: the card «На этом компьютере проект не подготовить» — the queue of the project off here, the card kept while it is off; switched on by the owner, the card goes', async () => {
  const storage = store()
  const card = { number: 52, title: 'Экспорт', code: 1, at: NOW }
  await switchOffUnprepared(storage, 'p1', card)
  assert.equal(await queueEnabled(storage, 'p1'), false)
  assert.deepEqual(await unpreparedOf(storage, 'p1'), card)
  assert.equal(await unpreparedOf(storage, 'p2'), null)
  await setQueueEnabled(storage, 'p1', true)
  assert.deepEqual([await queueEnabled(storage, 'p1'), await unpreparedOf(storage, 'p1')], [true, null])
  // Switched off again by hand: no card.
  await setQueueEnabled(storage, 'p1', false)
  assert.equal(await unpreparedOf(storage, 'p1'), null)
})

// --- reading GitHub -----------------------------------------------------------------------------------------------

test('readQueue asks gh what `agent-queue list` asks, and reads the tasks merged today with their dependencies', async () => {
  const gh = fakeGitHub()
  const now = new Date(2026, 11, 10, 12, 0, 0).getTime()
  const today = (h: number, m: number) => new Date(2026, 11, 10, h, m).toISOString()
  gh.issues = [issue(45, 'Скидка по промокоду', [Q], { body: 'Зависит от #44\nЗависит от #20' }), issue(44, 'Письмо о доставке', [Q])]
  gh.pulls = [
    { number: 60, mergedAt: today(9, 40), headRefName: 'feature/repeat', closingIssuesReferences: [{ number: 38 }] },
    { number: 61, mergedAt: today(11, 15), headRefName: 'agent/issue-39', closingIssuesReferences: [] },
    { number: 62, mergedAt: new Date(2026, 11, 9, 23, 0).toISOString(), headRefName: 'agent/issue-37', closingIssuesReferences: [] },
    { number: 63, mergedAt: today(10, 0), headRefName: 'agent/issue-36', closingIssuesReferences: null },
    { number: 64, mergedAt: today(10, 5), headRefName: 'agent/issue-35', closingIssuesReferences: null }
  ]
  const closed = (n: number, title: string, labels: string[], author = 'owner') => ({
    __typename: 'Issue' as const,
    number: n,
    title,
    url: `https://github.com/acme/my-shop/issues/${n}`,
    state: 'CLOSED',
    author: { login: author },
    labels: { nodes: labels.map((name) => ({ name })) }
  })
  gh.nodes = {
    20: { __typename: 'PullRequest', number: 20, state: 'MERGED' },
    38: closed(38, 'Кнопка «Повторить заказ»', [Q]),
    39: closed(39, 'Поиск по артикулу', [Q, A]),
    36: closed(36, 'Чужая задача', [Q], 'stranger'),
    35: closed(35, 'Не задача очереди', ['bug'])
  }
  const read = await readQueue(gh.sys, { main: MAIN, repo: 'acme/my-shop', login: 'owner', now })
  assert.ok(read.ok, JSON.stringify(read))
  assert.deepEqual(read.groups.queued.map((t) => [t.number, t.next, t.waits]), [
    [44, true, []],
    [45, false, ['#44']]
  ])
  assert.deepEqual(read.groups.merged.map((t) => [t.number, t.title, t.mergedAt]), [
    [38, 'Кнопка «Повторить заказ»', Date.parse(today(9, 40))],
    [39, 'Поиск по артикулу', Date.parse(today(11, 15))]
  ])
  const list = gh.calls.find((c) => c[0] === 'issue')
  assert.deepEqual(list, [
    'issue', 'list', '--repo', 'acme/my-shop', '--state', 'open', '--author', 'owner', '--limit', '1000',
    '--search', 'label:agent,agent:in-progress,agent:blocked', '--json', 'number,title,url,labels,createdAt,author,comments,body'
  ])
  const pulls = gh.calls.find((c) => c[0] === 'pr') ?? []
  assert.equal(pulls[pulls.indexOf('--search') + 1], `merged:>=${new Date(startOfDay(now)).toISOString().slice(0, 10)}`)
  // One GraphQL query for every number it needs: the dependency #20 outside the queue and the issues of today's PRs.
  const graphql = gh.calls.filter((c) => c[0] === 'api' && c[1] === 'graphql')
  assert.equal(graphql.length, 1)
  assert.deepEqual([...graphql[0].join(' ').matchAll(/issueOrPullRequest\(number: ([0-9]+)\)/g)].map((m) => Number(m[1])), [20, 35, 36, 38, 39])
})

test('gh missing, gh not logged in, or a failing call: an error that says which — never an empty queue', async () => {
  const input = { main: MAIN, repo: 'acme/my-shop', login: 'owner', now: NOW }
  let gh = fakeGitHub()
  gh.missing = true
  assert.deepEqual(await readQueue(gh.sys, input), { ok: false, error: { code: 'gh-missing', detail: '' } })
  gh = fakeGitHub()
  gh.loggedIn = false
  const auth = await readQueue(gh.sys, input)
  assert.ok(!auth.ok && auth.error.code === 'gh-auth', JSON.stringify(auth))
  gh = fakeGitHub()
  gh.failNext('issue list', 1)
  assert.deepEqual(await readQueue(gh.sys, input), { ok: false, error: { code: 'gh', detail: 'HTTP 502: Bad Gateway' } })
  gh = fakeGitHub()
  gh.failNext('pr list', 1, 'API rate limit exceeded')
  assert.deepEqual(await readQueue(gh.sys, input), { ok: false, error: { code: 'gh', detail: 'API rate limit exceeded' } })
  gh = fakeGitHub()
  gh.issues = [issue(45, 'Зависит', [Q], { body: 'Зависит от #44' })]
  gh.failNext('api graphql', 1, 'HTTP 500')
  assert.deepEqual(await readQueue(gh.sys, input), { ok: false, error: { code: 'gh', detail: 'HTTP 500' } })
})

// --- the switch «Очередь включена» ---------------------------------------------------------------------------------

test('the switch is kept per project on this computer and read back; on until it is switched off', async () => {
  const storage = store()
  assert.equal(await queueEnabled(storage, 'p1'), true)
  await setQueueEnabled(storage, 'p1', false)
  assert.deepEqual(storage.data, { 'enabled:p1': false })
  assert.equal(await queueEnabled(storage, 'p1'), false)
  assert.equal(await queueEnabled(storage, 'p2'), true)
  await setQueueEnabled(storage, 'p2', false)
  await setQueueEnabled(storage, 'p1', true)
  assert.deepEqual([await queueEnabled(storage, 'p1'), await queueEnabled(storage, 'p2')], [true, false])
})

test('the plugin may take new tasks only of a project of the plugin, by the config of its base branch on origin, whose queue is switched on', async () => {
  const storage = store()
  const project = { id: 'p1', name: 'my-shop', path: MAIN }
  const gh = fakeGitHub({ files: { [CONFIG]: configOf('plugin') } })
  gh.git = fakeGit({ [MAIN]: configOf('plugin', { plugin: { queue: 'plugin', agent: 'codex', max_in_progress: 2, github_language: 'ru' } }) })
  const settings = { repo: 'acme/my-shop', base: 'master', agent: 'codex', agentLabel: 'Codex', model: null, effort: null, maxInProgress: 2, dataRule: 'Только придуманные данные.', noTests: null, setup: 'none' }
  assert.deepEqual(await mayTakeNew(gh.sys, storage, project), settings)
  // The base branch is fetched first, and its config read from origin; then whether its last change is a move from
  // the kit pushed a moment ago (plugin/move.ts, movedLately: a log git cannot give holds nothing).
  assert.deepEqual(gh.git.calls.map((c) => [c.cwd, c.args.join(' ')]), [
    [MAIN, 'fetch --quiet origin master'],
    [MAIN, 'show origin/master:.agent-queue/config.json'],
    // Task #144: whether orca.yaml of origin/master has a setup — none here.
    [MAIN, 'ls-tree --name-only origin/master -- orca.yaml'],
    [MAIN, 'log -1 --format=%ct%n%B origin/master -- .agent-queue/config.json']
  ])
  await setQueueEnabled(storage, 'p1', false)
  assert.equal(await mayTakeNew(gh.sys, storage, project), null)
  await setQueueEnabled(storage, 'p1', true)
  assert.deepEqual(await mayTakeNew(gh.sys, storage, project), settings)
  // Another project's switch is its own.
  await setQueueEnabled(storage, 'p2', false)
  assert.deepEqual(await mayTakeNew(gh.sys, storage, project), settings)
  // The base branch on origin decides: a project whose main checkout says «plugin» while origin/master is the kit's,
  // or has no config, or one that cannot be fetched, is not taken.
  gh.git.baseConfig[MAIN] = configOf('kit')
  assert.equal(await mayTakeNew(gh.sys, storage, project), null)
  delete gh.git.baseConfig[MAIN]
  assert.equal(await mayTakeNew(gh.sys, storage, project), null)
  assert.deepEqual(await baseConfig(gh.sys, project), {
    ok: false,
    why: "no .agent-queue/config.json on origin/master: fatal: path '.agent-queue/config.json' does not exist in 'origin/master'"
  })
  gh.git.baseConfig[MAIN] = configOf('plugin')
  gh.git.fetchError = 'fatal: unable to access the remote'
  assert.equal(await mayTakeNew(gh.sys, storage, project), null)
  assert.deepEqual(await baseConfig(gh.sys, project), { ok: false, why: 'git fetch origin master: fatal: unable to access the remote' })
  gh.git.fetchError = null
  gh.git.baseConfig[MAIN] = '{"version": 1'
  assert.equal(await mayTakeNew(gh.sys, storage, project), null)
  gh.git.baseConfig[MAIN] = configOf('plugin')
  assert.equal((await mayTakeNew(gh.sys, storage, project))?.maxInProgress, null)
  // The model and effort of the tasks (task #104): from the config of origin, «по умолчанию» (null) without them.
  gh.git.baseConfig[MAIN] = configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', model: 'claude-opus-5-5', effort: 'high' } })
  const tuned = await mayTakeNew(gh.sys, storage, project)
  assert.deepEqual([tuned?.agent, tuned?.model, tuned?.effort], ['claude', 'claude-opus-5-5', 'high'])
  gh.git.baseConfig[MAIN] = configOf('plugin')
  // A project of the bash kit in the main checkout: the kit takes its tasks, origin is not even read; a project without
  // a config: nothing to take.
  gh.files[CONFIG] = configOf('kit')
  const calls = gh.git.calls.length
  assert.equal(await mayTakeNew(gh.sys, storage, project), null)
  assert.equal(gh.git.calls.length, calls)
  delete gh.files[CONFIG]
  assert.equal(await mayTakeNew(gh.sys, storage, project), null)
})

test('#132: the base branch without the command of the full tests — a project with code (`noTests: code`), an empty one (`empty`): only README, LICENSE, settings and docs; the panel gets it from baseState', async () => {
  const storage = store()
  const project = { id: 'p1', name: 'my-shop', path: MAIN }
  const gh = fakeGitHub({ files: { [CONFIG]: configOf('plugin') } })
  gh.git = fakeGit({ [MAIN]: configOf('plugin') })
  assert.equal((await mayTakeNew(gh.sys, storage, project))?.noTests, null)
  assert.deepEqual(await baseState(gh.sys, MAIN, false), { tests: true, empty: false, only: [] })
  // No command, the code of a project: its ordinary tasks wait for it.
  gh.git.baseConfig[MAIN] = configOf('plugin', { tests: { full: '' } })
  assert.equal((await mayTakeNew(gh.sys, storage, project))?.noTests, 'code')
  assert.deepEqual(await baseState(gh.sys, MAIN, false), { tests: false, empty: false, only: [] })
  // No tests at all, and only what is no code: an empty project — its top-level files named, the hidden ones not.
  gh.git.baseConfig[MAIN] = configOf('plugin', { tests: undefined })
  gh.git.baseFiles[MAIN] = ['README.md', 'LICENSE', '.gitignore', '.gitattributes', '.github/workflows/ci.yml', 'docs/plan.md', '.agent-queue/config.json', 'orca.yaml', 'CLAUDE.md']
  assert.equal((await mayTakeNew(gh.sys, storage, project))?.noTests, 'empty')
  assert.deepEqual(await baseState(gh.sys, MAIN, true), { tests: false, empty: true, only: ['CLAUDE.md', 'docs', 'LICENSE', 'orca.yaml', 'README.md'] })
  assert.deepEqual(gh.git.calls.slice(-3).map((c) => c.args.join(' ')), [
    'fetch --quiet origin master',
    'show origin/master:.agent-queue/config.json',
    'ls-tree -r --name-only -z origin/master'
  ])
  // One file of code makes it a project with code.
  gh.git.baseFiles[MAIN] = [...gh.git.baseFiles[MAIN], 'index.html']
  assert.equal((await mayTakeNew(gh.sys, storage, project))?.noTests, 'code')
  for (const file of ['src/app.ts', 'package.json', 'Makefile', 'app/Http/Kernel.php', '.env.example']) assert.ok(isCode(file), file)
  for (const file of ['README.md', 'readme.txt', 'LICENSE', 'LICENSE.md', 'COPYING', '.gitignore', '.github/CODEOWNERS', 'docs/a.md', '.agent-queue/task-rules.md', 'orca.yaml', 'AGENTS.md'])
    assert.ok(!isCode(file), file)
  assert.equal(emptyProject([]), true)
})
