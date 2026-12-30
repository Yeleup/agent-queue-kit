// `orca plugin test`: the plugin takes the tasks of a project itself (plugin/take.ts) — in the
// kit's order, one computer per task, the workspace «#N <title>» on agent/issue-N with the project's agent and its
// assignment, the task's state kept over a restart, «Остановить», «Ждёт тебя» — the question of an agent that waits for
// a person (also once it wrote the report of its self-check, before its turn ended: #107; a turn that ends «done» with
// that report is a hand-in) and the answer from the panel or from its chat, and a round by a list read before its agent
// asked; the model and effort of the project's settings in the command of each agent the plugin starts (the hook
// agent.launch.before, task #104), and the mark of an agent resumed without them; Orca's setup before the agent as its
// terminal tells it, Claude Code's first screen, the steps and the card of a task stopped by them, «Открыть терминал
// Setup» (task #108 — its cases on a computer: plugin/setup.test.ts), the workspace the card of a setup Orca skipped
// names (task #138). GitHub, git and Orca are stand-ins (plugin/fixtures/github.ts, plugin/fixtures/orca.ts); the issues, names and links are
// invented.
import { assert, test } from 'orca/testing'
import { readFile } from 'node:fs/promises'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { configOf, fakeGit, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { FIRST_SCREEN_LINES, ORCA_PASSED, ORCA_TIMEOUT, ORCA_WAIT, fakeOrca, mainOf, orcaFailed, type FakeOrca } from './fixtures/orca.ts'
import { ORCA_SETUP_WRAPPER, PLUGIN_SETUP_WRAPPER, STARTUP_SCRIPT } from './launch.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED, mayTakeNew, queueEnabled, type GhIssue } from './queue.ts'
import {
  LIMITS,
  REPORT_PATH,
  Runs,
  STALE_MS,
  abandoned,
  askText,
  asks,
  attemptClaims,
  candidates,
  checkPicture,
  claimIssue,
  firstScreen,
  ownership,
  preparedKey,
  readIssue,
  runKey,
  setupOf,
  type Fetcher,
  type Run
} from './take.ts'

const Q = LABEL_QUEUED
const A = LABEL_ACTIVE
const B = LABEL_BLOCKED
const MAIN = '/work/my-shop'
// The file of a task's assignment as the plugin names it: path.join, so with \ on Windows.
const taskFile = (n: number) => join(MAIN, '.git', 'agent-queue', `issue-${n}`, 'task.md')
const PROJECT = { id: 'p1', name: 'my-shop', path: MAIN }
const NOW = Date.parse('2026-12-12T10:30:00Z')
const PIC = 'https://share.example.test/a/Pic111'
const PIC_FILE = 'https://content.example.test/usercontent/Pic111/artifact.html'

const BODY_PICTURE = [
  'Кнопка выгрузки заказов.',
  '',
  '## Утверждённая картина',
  '',
  `- Ссылка: ${PIC}`,
  '- id: Pic111',
  '- Срок: 2027-01-20T10:00:00Z',
  '- Раздел «Экспорт»: кнопка «Скачать CSV» на странице заказов.',
  '',
  '## Готово, когда',
  '',
  '- Кнопка «Скачать CSV» скачивает файл.',
  '- Пустой список — файл с одной строкой заголовков.',
  ''
].join('\n')

/** The share page of the picture and its own file, as Orca serves them; other addresses are not found. */
function pages(over: Record<string, { status: number; text: string } | Error> = {}): Fetcher & { urls: string[] } {
  const all: Record<string, { status: number; text: string } | Error> = {
    [PIC]: { status: 200, text: `<html><body><iframe class="frame" src="${PIC_FILE}" sandbox></iframe></body></html>` },
    [PIC_FILE]: { status: 200, text: '<html><body>Экспорт заказов</body></html>' },
    ...over
  }
  const urls: string[] = []
  const fetch = (async (url: string) => {
    urls.push(url)
    const page = all[url]
    if (page instanceof Error) throw page
    return { status: page?.status ?? 404, text: async () => page?.text ?? 'Not found' }
  }) as Fetcher & { urls: string[] }
  fetch.urls = urls
  return fetch
}

/** GitHub with the project's queue: a project of the plugin on origin/master. */
function github(issues: GhIssue[], config = configOf('plugin')): FakeGitHub {
  const gh = fakeGitHub({ files: { [`${MAIN}/.agent-queue/config.json`]: config } })
  gh.git = fakeGit({ [MAIN]: config })
  gh.issues = issues
  return gh
}

type Computer = { o: FakeOrca; runs: Runs; views: ReturnType<Runs['viewOf']>[]; clock: { now: number } }

/** One computer with Orca and the plugin, on the shared GitHub; `storage` — the plugin's storage, kept over a restart. */
function computer(gh: FakeGitHub, options: { storage?: Map<string, unknown>; fetch?: Fetcher; clock?: { now: number } } = {}): Computer {
  const o = fakeOrca({ storage: options.storage })
  const clock = options.clock ?? { now: NOW }
  const views: Computer['views'] = []
  const runs = new Runs(o.orca, gh.sys, {
    now: () => clock.now,
    fetch: options.fetch ?? pages(),
    changed: (v) => views.push(v),
    wait: async () => undefined,
    models: async () => ({ codex: { models: [{ id: 'demo-model-2.1', label: 'Demo 2.1' }], efforts: ['low', 'high'] } })
  })
  o.mains = [mainOf('p1', MAIN, 'my-shop')]
  o.branch = (projectId, name) => runs.branchFor(projectId, name)
  o.launchHook = (event) => runs.launches.apply(event)
  return { o, runs, views, clock }
}

const readOf = (gh: FakeGitHub, at: number) => ({
  issues: gh.issues.filter((i) => !gh.closed.has(i.number)),
  states: Object.fromEntries([...gh.closed].map((n) => [n, 'CLOSED'])) as Record<number, string>,
  login: gh.login,
  at
})
/** The worker's read of the queue at `at` as GitHub answered it then: a copy, the label changes after it not in it. */
const listed = (gh: FakeGitHub, at: number): ReturnType<typeof readOf> => JSON.parse(JSON.stringify(readOf(gh, at)))

/** A round of the worker on a computer: the tasks it runs, then a new one while the project may take it — by the list
 *  read at its start, or by `read`, read earlier. */
const round = (c: Computer, gh: FakeGitHub, read = readOf(gh, c.clock.now)) => c.runs.round(PROJECT, read, () => mayTakeNew(gh.sys, c.o.orca.storage, PROJECT))

const labels = (gh: FakeGitHub, n: number) => gh.issues.find((i) => i.number === n)!.labels.map((l) => l.name).sort()
const bodies = (gh: FakeGitHub, n: number) => gh.thread(n).map((c) => c.body)
const claimsOf = (gh: FakeGitHub, n: number) => bodies(gh, n).filter((b) => b.startsWith('🤖 Взял в работу'))
const runOf = async (c: Computer, n: number) => (await c.runs.get('p1', n)) as Run

// --- which task ------------------------------------------------------------------------------------------------------

test('the next tasks in the kit order: by issue number, without the ones in progress, blocked or held by a dependency', () => {
  // A comment of the kit's old autopilot «🤖 Отложено до …» defers nothing any more.
  const later = '🤖 Отложено до 2026-12-12T12:00:00Z: лимиты агента.'
  const issues = [
    issue(47, 'Седьмая', [Q]),
    issue(44, 'Четвёртая', [Q], { body: 'Зависит от #40\n\n## Готово, когда\n\n- есть\n' }),
    issue(45, 'Пятая', [Q], { body: 'Зависит от #41\n' }),
    issue(46, 'Шестая', [Q], { body: 'Зависит от #99\n' }),
    issue(41, 'Первая', [Q, A]),
    issue(42, 'Вторая', [Q, B]),
    issue(43, 'Третья', [Q], { comments: [{ body: later, at: '2026-12-12T09:00:00Z' }] }),
    issue(48, 'Без метки очереди', [A])
  ]
  // #40 is closed; #41 is open (in progress); #99 is no issue of the repository.
  assert.deepEqual(candidates(issues, { 40: 'CLOSED' }).map((i) => i.number), [43, 44, 47])
})

test('who leads a task, as `agent-queue owner` reads the thread: the newest claim, confirmation or cancellation', () => {
  const t = (...bodies: (string | [string, string])[]) => ({
    author: 'owner',
    comments: bodies.map((b) => (typeof b === 'string' ? { author: 'owner', body: b } : { author: b[0], body: b[1] }))
  })
  assert.deepEqual(ownership(t()), { owner: null, pending: false, previous: null })
  assert.deepEqual(ownership(t('🤖 Взял в работу (plugin:aaaa1111). Ветка: `agent/issue-5`.')).owner, 'plugin:aaaa1111')
  // A claim that takes the task from another owner is pending until it is confirmed.
  const taken = ['🤖 Взял в работу (orca:t1). Ветка: `agent/issue-5`.', '🤖 Взял в работу (plugin:bbbb2222), продолжаю с существующей ветки `agent/issue-5`.']
  assert.deepEqual(ownership(t(...taken)), { owner: 'plugin:bbbb2222', pending: true, previous: 'orca:t1' })
  assert.deepEqual(ownership(t(...taken, '🤖 Перехват подтверждён (plugin:bbbb2222): плагин.')), { owner: 'plugin:bbbb2222', pending: false, previous: 'plugin:bbbb2222' })
  assert.equal(ownership(t(...taken, '🤖 Повторный захват ошибочный (plugin:bbbb2222): задачу ведёт orca:t1.')).owner, 'orca:t1')
  assert.equal(ownership(t('🤖 Предыдущий координатор молчал 3 ч: задачу забрал orca:t9 и продолжает.')).owner, 'orca:t9')
  // Only the issue author's comments count.
  assert.equal(ownership(t(['someone', '🤖 Взял в работу (plugin:evil0000).'])).owner, null)
})

test('who leads a task, as plugin/fixtures/ownership.json says — the examples of the kit\'s reading of a thread', async () => {
  type Case = { name: string; comments: { author?: string; body: string }[]; owner: string | null; pending: boolean; previous: string | null }
  const cases = JSON.parse(await readFile(fileURLToPath(new URL('./fixtures/ownership.json', import.meta.url)), 'utf8')) as Case[]
  assert.ok(cases.length >= 5)
  for (const c of cases) {
    const thread = { author: 'owner', comments: c.comments.map((m) => ({ author: m.author ?? 'owner', body: m.body })) }
    assert.deepEqual(ownership(thread), { owner: c.owner, pending: c.pending, previous: c.previous }, c.name)
  }
})

// --- one computer per task -------------------------------------------------------------------------------------------

test('two computers claim the same task at once: the first claim leads, the other is deleted — one owner', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const input = (owner: string) => ({ main: MAIN, repo: 'acme/my-shop', number: 44, owner, attempt: `att-${owner}`, login: 'owner' })
  const [a, b] = await Promise.all([claimIssue(gh.sys, input('plugin:aaaa1111')), claimIssue(gh.sys, input('plugin:bbbb2222'))])
  assert.deepEqual([a.won, b.won], [true, false])
  assert.equal(b.won === false && b.why, 'the claim of plugin:aaaa1111 came first')
  assert.deepEqual(claimsOf(gh, 44), ['🤖 Взял в работу (plugin:aaaa1111). Ветка: `agent/issue-44`. Плагин Agent Queue, попытка att-plugin:aaaa1111.'])
  assert.deepEqual(ownership({ author: 'owner', comments: gh.thread(44).map((c) => ({ author: c.author.login, body: c.body })) }), {
    owner: 'plugin:aaaa1111',
    pending: false,
    previous: null
  })
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  // The task is no longer free: a third computer claims nothing.
  assert.deepEqual(await claimIssue(gh.sys, input('plugin:cccc3333')), { won: false, why: 'the task is no longer free' })
})

test('two plugins take the same task at once: exactly one agent starts, and the thread names one owner', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const one = computer(gh)
  const two = computer(gh)
  const taken = await Promise.all([round(one, gh), round(two, gh)])
  assert.deepEqual(taken.sort(), [false, true])
  assert.equal(one.o.callsOf('workspace.create').length + two.o.callsOf('workspace.create').length, 1)
  assert.equal(one.o.agents.length + two.o.agents.length, 1)
  assert.equal(claimsOf(gh, 44).length, 1)
  const winner = one.o.agents.length === 1 ? one : two
  const owner = (await winner.runs.machine()) as string
  assert.equal(ownership({ author: 'owner', comments: gh.thread(44).map((c) => ({ author: c.author.login, body: c.body })) }).owner, owner)
  const loser = winner === one ? two : one
  assert.equal(await loser.runs.get('p1', 44), null)
})

test('the claims of an earlier attempt do not count, and equal times go by the smaller comment id', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  gh.thread(44).push({ id: 10, author: { login: 'owner' }, body: '🤖 Взял в работу (orca:t1). Ветка: `agent/issue-44`.', createdAt: '2026-12-11T09:00:00Z' })
  gh.unlabeled[44] = { [A]: ['2026-12-11T12:00:00Z'] }
  gh.clock = () => '2026-12-12T10:00:00Z'
  const input = (owner: string) => ({ main: MAIN, repo: 'acme/my-shop', number: 44, owner, attempt: 'a', login: 'owner' })
  const [a, b] = await Promise.all([claimIssue(gh.sys, input('plugin:aaaa1111')), claimIssue(gh.sys, input('plugin:bbbb2222'))])
  assert.deepEqual([a.won, b.won], [true, false])
  const thread = await readIssue(gh.sys, MAIN, 'acme/my-shop', 44)
  assert.deepEqual(attemptClaims(thread).map((c) => c.owner), ['plugin:aaaa1111'])
  // The winner took the task over from the owner of the earlier attempt, and says so as the kit does.
  assert.ok(bodies(gh, 44).some((b) => b.startsWith('🤖 Перехват подтверждён (plugin:aaaa1111)')))
  assert.equal(ownership({ author: 'owner', comments: gh.thread(44).map((c) => ({ author: c.author.login, body: c.body })) }).pending, false)
})

// --- the workspace and the agent -------------------------------------------------------------------------------------

test('the plugin takes the next task by number while fewer are in progress than «Задач одновременно», one a round', async () => {
  const config = configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: 2, github_language: 'ru' } })
  const gh = github(
    [
      issue(41, 'Тёмная тема', [Q, A], { comments: [{ body: '🤖 Взял в работу (orca:t1).', at: '2026-12-12T09:00:00Z' }] }),
      issue(46, 'Шестая', [Q]),
      issue(45, 'Пятая', [Q], { body: 'Зависит от #41\n\n## Готово, когда\n\n- есть\n' }),
      issue(44, 'Письмо о доставке', [Q], { body: BODY_PICTURE })
    ],
    config
  )
  const c = computer(gh)
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  assert.deepEqual(labels(gh, 46), [Q])
  // Two in progress now: the limit is reached.
  assert.equal(await round(c, gh), false)
  assert.deepEqual(labels(gh, 46), [Q])
  // The owner switches the queue off: nothing is taken, even under the limit.
  gh.closed.add(41)
  await c.o.orca.storage.set('enabled:p1', false)
  assert.equal(await round(c, gh), false)
  await c.o.orca.storage.set('enabled:p1', true)
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 45), [Q, A].sort())
})

test('the workspace «#N <title>» on agent/issue-N with the project agent and the assignment: the task, its points, its picture and what to hand in', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q], { body: BODY_PICTURE })])
  const fetch = pages()
  const c = computer(gh, { fetch })
  assert.equal(await round(c, gh), true)
  const owner = await c.runs.machine()
  assert.match(owner, /^plugin:[a-z0-9]{8}$/)
  // Orca made the workspace from origin/master with the agent, which it starts once the setup has run.
  const file = taskFile(44)
  assert.deepEqual(c.o.callsOf('workspace.create'), [
    {
      projectId: 'p1',
      name: 'agent-issue-44',
      baseBranch: 'origin/master',
      agent: 'claude',
      prompt: `Ты агент задачи #44 очереди этого проекта (плагин Agent Queue). Прочитай файл ${file} и сделай задачу, как он говорит: это всё твоё задание.`
    }
  ])
  assert.deepEqual(
    c.o.workspaces.map((w) => [w.name, w.branch, w.path]),
    [['#44 Письмо о доставке', 'agent/issue-44', '/work/wt/agent-issue-44']]
  )
  assert.equal(c.runs.branchFor('p1', 'agent-issue-44'), undefined)
  // The picture was checked: its share page, then its own file.
  assert.deepEqual(fetch.urls, [PIC, PIC_FILE])
  const task = gh.files[file]
  for (const part of [
    'Кнопка выгрузки заказов.',
    '- Кнопка «Скачать CSV» скачивает файл.',
    `link ${PIC}, id Pic111, expires 2027-01-20T10:00:00Z`,
    '- Раздел «Экспорт»: кнопка «Скачать CSV» на странице заказов.',
    '`git push origin HEAD:agent/issue-44`',
    `git rev-parse --path-format=absolute --git-path ${REPORT_PATH}`,
    '"text": "Пустой список — файл с одной строкой заголовков.",',
    'Только придуманные данные.',
    'Never open or merge a pull request'
  ])
    assert.ok(task.includes(part), part)
  // «Рабочее место — твоё» (task #125), a point of «How to work».
  const own = task.indexOf('- «Рабочее место — твоё» (this workspace is yours): ')
  assert.ok(own > task.indexOf('## How to work') && task.indexOf('## How to work') >= 0, 'the point in «How to work»')
  assert.ok(task.includes("with this workspace's own .env and its own database. Never the containers, the database or the .env of the main checkout"))
  // The thread: the claim and the launch, in the kit's format — the launch once Orca lists the agent.
  await round(c, gh)
  const run = await runOf(c, 44)
  assert.deepEqual(bodies(gh, 44), [
    `🤖 Взял в работу (${owner}). Ветка: \`agent/issue-44\`. Плагин Agent Queue, попытка ${run.attempt}.`,
    `🤖 Запустил агента задачи Claude (${owner}): рабочее место «#44 Письмо о доставке», ветка \`agent/issue-44\`, попытка ${run.attempt}. Подготовку рабочего места делает Orca (скрипт setup), агент начинает после неё.`
  ])
  assert.deepEqual([run.state, run.workspaceId, run.terminalId, run.path, run.pictureAt], [
    'launched',
    'ws-1',
    'term-1',
    '/work/wt/agent-issue-44',
    Date.parse('2026-12-04T08:00:00Z')
  ])
  // Screen A3: the picture approved, taken, the agent at its code.
  const view = c.views.at(-1)!
  assert.deepEqual(
    view.steps.map((s) => [s.step, s.state]),
    [
      ['picture', 'done'],
      ['taken', 'done'],
      ['code', 'active'],
      ['tests', 'pending'],
      ['review', 'pending'],
      ['merge', 'pending']
    ]
  )
  assert.deepEqual([view.mine, view.agent, view.branch, view.picture], [true, 'Claude', 'agent/issue-44', PIC])
})

test('a branch of an earlier attempt on origin: the claim and the assignment continue from it', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  gh.git!.remote.add('agent/issue-44')
  const c = computer(gh)
  await round(c, gh)
  assert.ok(claimsOf(gh, 44)[0].includes('продолжаю с существующей ветки `agent/issue-44`'))
  assert.ok(gh.files[taskFile(44)].includes('git fetch origin agent/issue-44 && git reset --hard FETCH_HEAD'))
})

test('the newest points and picture of the thread go into the assignment; «без картины» — no picture', async () => {
  const gh = github([
    issue(44, 'Письмо о доставке', [Q], {
      body: BODY_PICTURE,
      comments: [
        { body: '## Готово, когда\n\n- Письмо уходит после смены статуса.\n', at: '2026-12-11T10:00:00Z' },
        { body: 'Без картины.', at: '2026-12-11T11:00:00Z' }
      ]
    })
  ])
  const fetch = pages()
  const c = computer(gh, { fetch })
  assert.equal(await round(c, gh), true)
  assert.deepEqual(fetch.urls, [])
  const task = gh.files[taskFile(44)]
  assert.ok(task.includes('- Письмо уходит после смены статуса.'))
  assert.ok(!task.includes('- Кнопка «Скачать CSV» скачивает файл.\n\n## The approved'))
  assert.ok(task.includes('The task has no approved picture in force'))
  assert.equal(c.views.at(-1)!.steps[0].noPicture, true)
})

test('a task the agent cannot do is blocked before any workspace: no points, sections not read for sure, a picture gone or expired', async () => {
  const cases: { body: string; fetch?: Fetcher; now?: number; says: string }[] = [
    { body: 'Сделать экспорт.\n', says: '🤖 В задаче нет раздела «Готово, когда»' },
    { body: 'Задача.\n\n### Готово, когда\n\n- есть\n', says: '🤖 Разделы задачи не читаются однозначно: the issue body, line 3' },
    { body: BODY_PICTURE, now: Date.parse('2027-01-21T00:00:00Z'), says: '🤖 Утверждённой картины нет в Orca: её ссылка истекла 2027-01-20T10:00:00Z.' },
    { body: BODY_PICTURE, fetch: pages({ [PIC]: { status: 404, text: 'Artifact share link not found' } }), says: `🤖 Утверждённой картины нет в Orca: публикации по ссылке ${PIC} нет (HTTP 404).` },
    { body: BODY_PICTURE, fetch: pages({ [PIC]: { status: 200, text: '<html>removed</html>' } }), says: '🤖 Утверждённой картины нет в Orca: страница ссылки' },
    { body: BODY_PICTURE, fetch: pages({ [PIC_FILE]: { status: 404, text: '' } }), says: '🤖 Утверждённой картины нет в Orca: файл картины' }
  ]
  for (const k of cases) {
    const gh = github([issue(44, 'Письмо о доставке', [Q], { body: k.body })])
    const c = computer(gh, { fetch: k.fetch, clock: { now: k.now ?? NOW } })
    assert.equal(await round(c, gh), true, k.says)
    assert.deepEqual(labels(gh, 44), [Q, B].sort(), k.says)
    assert.ok(bodies(gh, 44).at(-1)!.startsWith(k.says), `${k.says} ≠ ${bodies(gh, 44).at(-1)}`)
    assert.deepEqual(c.o.callsOf('workspace.create'), [], k.says)
    assert.equal((await runOf(c, 44)).state, 'blocked')
    // A blocked task stays: the next round neither takes it nor starts its agent.
    assert.equal(await round(c, gh), false)
    assert.deepEqual(c.o.callsOf('workspace.create'), [])
  }
})

test('a picture the network cannot reach is tried again on the next rounds, then the task is blocked', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q], { body: BODY_PICTURE })])
  const c = computer(gh, { fetch: pages({ [PIC]: new Error('getaddrinfo ENOTFOUND share.example.test') }) })
  await round(c, gh)
  assert.deepEqual([(await runOf(c, 44)).state, labels(gh, 44)], ['claimed', [Q, A].sort()])
  await round(c, gh)
  assert.equal((await runOf(c, 44)).state, 'claimed')
  await round(c, gh)
  assert.deepEqual([(await runOf(c, 44)).state, labels(gh, 44)], ['blocked', [Q, B].sort()])
  assert.ok(bodies(gh, 44).at(-1)!.startsWith('🤖 Задачу не запустить: картину не проверить: ссылка'))
  assert.deepEqual(c.o.callsOf('workspace.create'), [])
})

test('checkPicture: what a share page and its file answer', async () => {
  const pic = { link: PIC, expiry: null }
  assert.deepEqual(await checkPicture(pages(), pic, NOW), { ok: true })
  assert.deepEqual(await checkPicture(pages({ [PIC]: { status: 500, text: '' } }), pic, NOW), { ok: 'unknown', why: `ссылка ${PIC} не ответила (HTTP 500)` })
  assert.deepEqual(await checkPicture(pages({ [PIC_FILE]: { status: 200, text: '  ' } }), pic, NOW), { ok: false, why: `файл картины по ссылке ${PIC} пустой` })
  assert.deepEqual(await checkPicture(pages(), { link: null, expiry: null }, NOW), { ok: false, why: 'в разделе нет ссылки на публикацию' })
})

test('Orca could not make the workspace or run its setup: the task is blocked with the reason', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = computer(gh)
  c.o.createError = { code: 'action_failed', message: 'setup script exited with code 1', retryable: false, made: true }
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.ok(
    bodies(gh, 44).at(-1)!.startsWith(
      '🤖 Рабочее место задачи не создано или агент Claude в нём не запустился (action_failed: setup script exited with code 1 (workspace ws-1)): задачу не веду.'
    )
  )
  // The workspace Orca made is the task's: after the owner unblocks it, the plugin starts the agent there.
  const run = await runOf(c, 44)
  assert.deepEqual([run.state, run.workspaceId], ['blocked', 'ws-1'])
  gh.issues[0].labels = gh.issues[0].labels.filter((l) => l.name !== B)
  assert.equal(await round(c, gh), true)
  assert.equal(c.o.callsOf('workspace.create').length, 1)
  assert.deepEqual(c.o.callsOf('agent.launch').map((p) => [p.workspaceId, p.agent]), [['ws-1', 'claude']])
  assert.equal((await runOf(c, 44)).state, 'launched')
})

test('Orca unavailable for a while: the workspace is asked for again, never twice', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = computer(gh)
  c.o.createError = { code: 'unavailable', message: 'Orca is restarting', retryable: true, made: false }
  await round(c, gh)
  assert.deepEqual([(await runOf(c, 44)).state, c.o.workspaces.length], ['claimed', 0])
  await round(c, gh)
  assert.deepEqual([(await runOf(c, 44)).state, c.o.workspaces.length, c.o.agents.length], ['launched', 1, 1])
  await round(c, gh)
  assert.equal(c.o.callsOf('workspace.create').length, 2)
})

// --- the open tasks of a project moved from the kit -------------------------------------------------------------------

const KIT_CLAIM = (at: string, owner = 'orca:t1') => ({ body: `🤖 Взял в работу (${owner}). Ветка: \`agent/issue-N\`.`, at })
const ownerOf = (gh: FakeGitHub, n: number) => ownership({ author: 'owner', comments: gh.thread(n).map((c) => ({ author: c.author?.login ?? null, body: c.body })) })

test('the tasks the kit abandoned by its own rule: in progress by a claim not the plugin\'s, no comment of the author for 3 h', () => {
  const old = '2026-12-12T07:00:00Z'
  const issues = [
    issue(55, 'Брошена китом', [Q, A], { comments: [KIT_CLAIM(old)] }),
    issue(52, 'Кит молчит, но задача новая', [Q, A], { createdAt: '2026-12-12T08:00:00Z' }),
    issue(53, 'Агент кита пишет', [Q, A], { comments: [KIT_CLAIM(old), { body: '🤖 Всё ещё в работе (orca:t1): тесты', at: '2026-12-12T09:00:00Z' }] }),
    issue(54, 'Заблокирована', [Q, A, B], { comments: [KIT_CLAIM(old)] }),
    issue(56, 'Другой компьютер плагина', [Q, A], { comments: [KIT_CLAIM(old, 'plugin:cccc3333')] }),
    issue(57, 'В очереди', [Q], { comments: [KIT_CLAIM(old)] }),
    issue(51, 'Без комментариев, давно', [Q, A])
  ]
  assert.deepEqual(abandoned(issues, NOW).map((i) => i.number), [51, 55])
  // Exactly 3 h is not yet abandoned.
  assert.deepEqual(abandoned(issues, Date.parse(old) + STALE_MS).map((i) => i.number), [51])
})

test('a task the kit abandoned, with no agent of it in Orca here: the plugin takes it over in the kit\'s words and goes on in the kit\'s worktree, its work kept', async () => {
  const gh = github([issue(50, 'Импорт остатков', [Q, A], { comments: [KIT_CLAIM('2026-12-12T07:00:00Z')] })])
  gh.git!.remote.add('agent/issue-50')
  const c = computer(gh)
  // The kit's worktree of the task, made by Orca, with the kit's agent there, its turn over.
  c.o.workspaces.push({ id: 'wt-50', kind: 'worktree', name: 'agent-issue-50', projectId: 'p1', path: '/work/wt/agent-issue-50', branch: 'owner/agent-issue-50', hostId: 'local' })
  c.o.agents.push({ terminalId: 'term-kit', agent: 'claude', state: 'done', sessionId: 'session-kit', workspaceId: 'wt-50', command: 'claude' })
  assert.equal(await round(c, gh), true)
  const me = await c.runs.machine()
  const thread = bodies(gh, 50)
  assert.match(thread[1], new RegExp(`^🤖 Предыдущий координатор молчал больше 3 ч — задачу забрал ${me} и продолжает с ветки \`agent/issue-50\`\\. Плагин Agent Queue, попытка `))
  assert.match(thread[2], new RegExp(`^🤖 Перехват подтверждён \\(${me}\\): плагин Agent Queue, попытка .*; задачу вёл orca:t1, он молчал больше 3 ч, и живого агента задачи в Orca на этом компьютере нет\\.$`))
  assert.deepEqual(ownerOf(gh, 50), { owner: me, pending: false, previous: me })
  assert.deepEqual(labels(gh, 50), [Q, A].sort())
  // The kit's worktree is the task's workspace: no new one; a new agent of the plugin there, the kit's set aside.
  assert.deepEqual(c.o.callsOf('workspace.create'), [])
  assert.deepEqual(c.o.callsOf('agent.launch').map((p) => p.workspaceId), ['wt-50'])
  const run = await runOf(c, 50)
  assert.deepEqual([run.workspaceId, run.state, run.foreign, run.terminalId !== 'term-kit'], ['wt-50', 'launched', ['term-kit'], true])
  // The assignment keeps the work of the worktree: no reset, and the report anew.
  const task = gh.files[taskFile(50)]
  assert.ok(task.includes('its local commits and its uncommitted changes are that attempt\'s work — keep them, never `git reset --hard`'), task)
  assert.ok(task.includes('`git merge --ff-only origin/agent/issue-50`'))
  assert.ok(!task.includes('git reset --hard FETCH_HEAD'))
  // An event of the kit's agent is not the task's agent: nothing moves, nothing is asked.
  const comments = gh.thread(50).length
  await c.runs.status({ workspaceId: 'wt-50', terminalId: 'term-kit', state: 'blocked' })
  assert.deepEqual([(await runOf(c, 50)).state, (await runOf(c, 50)).agentState, gh.thread(50).length], ['launched', null, comments])
  // A round later the plugin's agent is the task's, never the kit's.
  c.o.stopAgent(run.terminalId!)
  await round(c, gh)
  assert.notEqual((await runOf(c, 50)).terminalId, 'term-kit')
})

test('a move between a claim of the kit and its agent\'s confirmation: the task keeps the kit\'s agent, the plugin takes only the next one; an agent of the kit alive in Orca holds its task however silent', async () => {
  const gh = github([
    // The kit claimed #52 a moment before the move, its starting session tries to launch the agent.
    issue(52, 'Тёмная тема', [Q, A], { comments: [KIT_CLAIM('2026-12-12T10:20:00Z'), { body: '🤖 Запускаю агента задачи (orca:t1): попытка 1765535000-ab.', at: '2026-12-12T10:21:00Z' }] }),
    // The kit's agent of #51 has been silent for 4 h, but it works in its worktree here.
    issue(51, 'Экспорт в CSV', [Q, A], { comments: [KIT_CLAIM('2026-12-12T06:30:00Z')] }),
    issue(53, 'Письмо о доставке', [Q])
  ])
  const c = computer(gh)
  c.o.workspaces.push({ id: 'wt-51', kind: 'worktree', name: 'agent-issue-51', projectId: 'p1', path: '/work/wt/agent-issue-51', branch: 'agent/issue-51', hostId: 'local' })
  c.o.agents.push({ terminalId: 'term-51', agent: 'claude', state: 'working', sessionId: 'session-51', workspaceId: 'wt-51', command: 'claude' })
  const before = { 51: bodies(gh, 51), 52: bodies(gh, 52) }
  assert.equal(await round(c, gh), true)
  assert.equal(claimsOf(gh, 53).length, 1)
  assert.equal(ownerOf(gh, 53).owner, await c.runs.machine())
  // The kit's agent of #52 takes it over from its starting session: one executor, the kit's.
  gh.thread(52).push({ id: 9901, author: { login: 'owner' }, body: '🤖 Перехват подтверждён (orca:t2): агент задачи, запустил orca:t1; worktree `agent-issue-52` (Orca 1111).', createdAt: '2026-12-12T10:25:00Z' })
  before[52] = bodies(gh, 52)
  for (let i = 0; i < 3; i++) await round(c, gh)
  assert.deepEqual([bodies(gh, 51), bodies(gh, 52)], [before[51], before[52]])
  assert.deepEqual([labels(gh, 51), labels(gh, 52)], [[Q, A].sort(), [Q, A].sort()])
  assert.equal(ownerOf(gh, 52).owner, 'orca:t2')
  assert.deepEqual(c.o.callsOf('agent.launch').filter((p) => p.workspaceId === 'wt-51'), [])
  assert.deepEqual(c.o.callsOf('workspace.create').map((p) => p.name), ['agent-issue-53'])
  // The kit's agent of #51 is gone: the kit's rule lets the plugin take it over.
  c.o.stopAgent('term-51')
  assert.equal(await round(c, gh), true)
  assert.equal(ownerOf(gh, 51).owner, await c.runs.machine())
  assert.deepEqual(c.o.callsOf('agent.launch').map((p) => p.workspaceId), ['wt-51'])
})

test('a takeover the old owner answers in time: an author comment after the read takes the claim back, the old owner leads on', async () => {
  const gh = github([issue(58, 'Фильтр по дате', [Q, A], { comments: [KIT_CLAIM('2026-12-12T07:00:00Z')] })])
  // The kit's agent posts «🤖 Всё ещё в работе» between the plugin's read of the thread and its claim.
  const sys = gh.sys
  const spoke = {
    ...sys,
    async run(file: string, args: string[], options: Parameters<typeof sys.run>[2]) {
      if (file === 'git' && args[0] === 'ls-remote') {
        const r = await sys.run('gh', ['issue', 'comment', '58', '--repo', 'acme/my-shop', '--body', '🤖 Всё ещё в работе (orca:t1): тесты'], options)
        assert.equal(r.code, 0, r.stderr)
      }
      return sys.run(file, args, options)
    }
  }
  const claim = await claimIssue(spoke, { main: MAIN, repo: 'acme/my-shop', number: 58, owner: 'plugin:dddd4444', attempt: 'x1', login: 'owner', takeover: { now: NOW } })
  assert.equal(claim.won, false)
  assert.deepEqual(bodies(gh, 58).filter((b) => b.includes('plugin:dddd4444')), [])
  assert.equal(ownerOf(gh, 58).owner, 'orca:t1')
  assert.deepEqual(labels(gh, 58), [Q, A].sort())
})

// --- a restart -------------------------------------------------------------------------------------------------------

test('after a restart the task goes on from its step: its agent is found, a gone one goes on in its session', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const storage = new Map<string, unknown>()
  const clock = { now: NOW }
  const first = computer(gh, { storage, clock })
  await round(first, gh)
  const agent = first.o.agents[0]
  // Orca and the plugin restart: the same storage, the same workspace and agent, the same chats of the sessions.
  const second = computer(gh, { storage, clock })
  second.o.workspaces.push(...first.o.workspaces)
  second.o.agents.push(agent)
  for (const [id, chat] of first.o.chats) second.o.chats.set(id, chat)
  assert.equal(await round(second, gh), false)
  assert.deepEqual([second.o.callsOf('workspace.create'), second.o.callsOf('agent.launch'), second.o.callsOf('agent.resume')], [[], [], []])
  assert.equal((await runOf(second, 44)).sessionId, agent.sessionId)
  // The agent stops: it is missing once, then again half a minute later — and, without a report of its self-check,
  // goes on in its session with the message to go on (#117: plugin/restart.test.ts).
  second.o.stopAgent(agent.terminalId)
  await round(second, gh)
  assert.deepEqual(second.o.callsOf('agent.launch'), [])
  clock.now += LIMITS.missingMs
  await round(second, gh)
  assert.deepEqual(second.o.callsOf('agent.launch').map((p) => [p.workspaceId, p.agent]), [['ws-1', 'claude']])
  assert.deepEqual([second.o.callsOf('agent.resume'), second.o.agents.map((a) => a.sessionId)], [[], [agent.sessionId]])
  assert.equal(second.o.agents.length, 1)
  assert.deepEqual(second.o.callsOf('workspace.create'), [])
  // An agent that keeps stopping: after a few starts the task is blocked, never a loop.
  for (let i = 0; i < LIMITS.restarts; i++) {
    second.o.stopAgent(second.o.agents[0].terminalId)
    await round(second, gh)
    clock.now += LIMITS.missingMs
    await round(second, gh)
  }
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.ok(bodies(gh, 44).at(-1)!.startsWith(`🤖 Агент задачи останавливался ${LIMITS.restarts + 1} раз подряд`))
})

test('a restart between the request of the workspace and its answer: the workspace Orca made is the task\'s, no second one', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const storage = new Map<string, unknown>()
  const first = computer(gh, { storage })
  await round(first, gh)
  // The run as a restart found it: the workspace asked for, Orca's answer lost.
  const run = await runOf(first, 44)
  storage.set(runKey('p1', 44), { ...run, state: 'claimed', workspaceId: null, terminalId: null, createdAt: null })
  const second = computer(gh, { storage })
  second.o.workspaces.push({ ...first.o.workspaces[0], branch: 'agent/issue-44' })
  second.o.agents.push(first.o.agents[0])
  await round(second, gh)
  assert.deepEqual([second.o.callsOf('workspace.create'), second.o.callsOf('agent.launch')], [[], []])
  assert.deepEqual([(await runOf(second, 44)).state, (await runOf(second, 44)).workspaceId], ['launched', 'ws-1'])
})

test('an agent Orca has not started yet, its terminal not read, is waited for; past the limit the task is blocked', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const clock = { now: NOW }
  const c = computer(gh, { clock })
  c.o.waitForSetup = true
  c.o.readFails = true
  await round(c, gh)
  clock.now += LIMITS.setupMs - 1000
  await round(c, gh)
  assert.deepEqual([c.o.callsOf('agent.launch'), c.o.callsOf('agent.resume'), labels(gh, 44)], [[], [], [Q, A].sort()])
  clock.now += 2000
  await round(c, gh)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.ok(bodies(gh, 44).at(-1)!.includes('подготовка рабочего места (скрипт setup в `orca.yaml`) не закончилась или не прошла'))
})

// --- Orca's setup before the agent (task #108; the cases of the task: plugin/setup.test.ts) ------------------------

test('setupOf: what the agent\'s terminal says of the setup Orca runs before it — lines wrapped by the terminal read whole', () => {
  assert.equal(setupOf(['$ ls']), null)
  assert.deepEqual(setupOf(['$ bash -c …', ORCA_WAIT]), { state: 'running' })
  assert.deepEqual(setupOf([ORCA_WAIT, ORCA_PASSED, 'claude …']), { state: 'passed' })
  assert.deepEqual(setupOf([ORCA_WAIT, orcaFailed(1), '$ ']), { state: 'failed', code: 1 })
  assert.deepEqual(setupOf([ORCA_WAIT, ORCA_TIMEOUT, '$ ']), { state: 'failed', code: 124 })
  // A narrow terminal wraps Orca's lines.
  const failed = orcaFailed(127)
  assert.deepEqual(setupOf([ORCA_WAIT.slice(0, 30), ORCA_WAIT.slice(30), failed.slice(0, 20), failed.slice(20)]), { state: 'failed', code: 127 })
  // The newest wait counts: an earlier failure above it in the terminal is over.
  assert.deepEqual(setupOf([ORCA_WAIT, orcaFailed(1), '$ ', ORCA_WAIT]), { state: 'running' })
})

test('firstScreen: Claude Code\'s first screen — the theme, the login — among the newest lines', () => {
  assert.equal(firstScreen(FIRST_SCREEN_LINES), true)
  assert.equal(firstScreen([' Select login method:', ' ❯ 1. Claude account with subscription']), true)
  assert.equal(firstScreen(['⏺ Читаю задачу.', '> ']), false)
  // Long past: the screen scrolled away under the agent's work.
  assert.equal(firstScreen([...FIRST_SCREEN_LINES, ...Array.from({ length: 60 }, (_, i) => `⏺ шаг ${i}`)]), false)
})

test('#108: the setup goes on — its own step on screen A3, the agent\'s step waits; passed — done, the agent works', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const clock = { now: NOW }
  const c = computer(gh, { clock })
  c.o.waitForSetup = true
  await round(c, gh)
  const states = () => c.views.at(-1)!.steps.map((s) => `${s.step}:${s.state}`)
  assert.deepEqual(states(), ['picture:done', 'taken:done', 'setup:active', 'code:pending', 'tests:pending', 'review:pending', 'merge:pending'])
  assert.equal(c.views.at(-1)!.steps[2].at, NOW)
  clock.now += 4 * 60_000
  c.o.endSetup('ws-1', 0)
  await round(c, gh)
  assert.deepEqual(states().slice(2, 4), ['setup:done', 'code:active'])
  assert.equal(c.views.at(-1)!.steps[2].at, clock.now)
  assert.equal(c.views.at(-1)!.halt, null)
  // The project is prepared on this computer.
  assert.equal(typeof (await c.o.orca.storage.get(preparedKey('p1'))), 'number')
})

test('#108: a setup that failed — its step stopped with the code, the card of the stop on screen A3; Claude Code on its first screen — the agent\'s step stopped', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Отчёт за неделю', [Q])])
  const c = computer(gh)
  await c.o.orca.storage.set(preparedKey('p1'), NOW)
  c.o.waitForSetup = true
  await round(c, gh)
  c.o.endSetup('ws-1', 1)
  await round(c, gh)
  let view = (await c.runs.view(PROJECT, gh.issues[0], 'Claude', 44))!
  assert.deepEqual(view.steps.slice(2, 4).map((s) => `${s.step}:${s.state}`), ['setup:stopped', 'code:pending'])
  assert.equal(view.steps[2].code, 1)
  assert.deepEqual([view.status, view.halt], ['waiting', { kind: 'setup', code: 1, workspace: '#44 Письмо о доставке' }])
  // The next task: its setup passes, Claude Code stands on its first screen.
  c.o.firstRun = true
  await round(c, gh)
  c.o.endSetup('ws-2', 0)
  await round(c, gh)
  view = (await c.runs.view(PROJECT, gh.issues[1], 'Claude', 45))!
  assert.deepEqual(view.steps.slice(2, 4).map((s) => `${s.step}:${s.state}`), ['setup:done', 'code:stopped'])
  assert.deepEqual(view.halt, { kind: 'first-screen', workspace: '#45 Отчёт за неделю' })
  // Freed: the card goes with the block.
  gh.issues[1].labels = [{ name: Q }]
  c.o.passFirstScreen(c.o.agents[1].terminalId)
  await round(c, gh)
  view = (await c.runs.view(PROJECT, gh.issues[1], 'Claude', 45))!
  assert.deepEqual([view.halt, view.steps[3].state], [null, 'active'])
})

test('#138: the card of a task whose setup Orca skipped names the workspace by the last part of its path, Orca\'s suffix in it, not by its name after the rename — number 12043, a title of 120 characters without spaces', async () => {
  const title = 'Придуманнаязадачаоченьдлинноеназваниебезпробеловчтобыпроверитьпереносстрокивпанелиочередиипроверитьчтоничегоневылезаетза'
  assert.equal([...title].length, 120)
  const gh = github([issue(12043, title, [Q])])
  const c = computer(gh)
  await c.o.orca.storage.set(preparedKey('p1'), NOW)
  // The path agent-issue-12043 is taken (a workspace of another project): Orca adds its suffix.
  c.o.workspaces.push({ id: 'ws-old', kind: 'worktree', name: 'old', projectId: 'p9', path: '/work/wt/agent-issue-12043', branch: null, hostId: 'local' })
  gh.files['/work/wt/agent-issue-12043-2/orca.yaml'] = 'scripts:\n  setup: make worktree-setup\nsetupAgentStartupPolicy: wait-for-setup\n'
  c.o.skipsSetup = true
  await round(c, gh)
  await round(c, gh)
  const ws = c.o.workspaces.find((w) => w.path === '/work/wt/agent-issue-12043-2')!
  assert.equal(ws.name, `#12043 ${title}`)
  const view = (await c.runs.view(PROJECT, gh.issues[0], 'Claude', 12043))!
  assert.deepEqual([view.status, view.halt], ['waiting', { kind: 'skipped', workspace: 'agent-issue-12043-2', closed: true }])
  assert.ok(bodies(gh, 12043).at(-1)!.startsWith('🤖 Orca не подготовила рабочее место «agent-issue-12043-2»'))
  assert.deepEqual(labels(gh, 12043), [Q, B].sort())
})

test('#108: Orca\'s word on a setup its terminal says goes on never comes — past Orca\'s wait and a while more, the task is blocked as a wait that ran out', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const clock = { now: NOW }
  const c = computer(gh, { clock })
  await c.o.orca.storage.set(preparedKey('p1'), NOW)
  c.o.waitForSetup = true
  await round(c, gh)
  clock.now += LIMITS.setupMs + LIMITS.setupGraceMs - 1000
  await round(c, gh)
  assert.deepEqual([c.o.callsOf('agent.launch'), labels(gh, 44)], [[], [Q, A].sort()])
  clock.now += 2000
  await round(c, gh)
  assert.deepEqual([c.o.callsOf('agent.launch'), labels(gh, 44)], [[], [Q, B].sort()])
  assert.ok(bodies(gh, 44).at(-1)!.includes('не прошла (код 124: Orca не дождалась её конца за 2 ч)'))
})

test('#108: a project whose agent Orca starts beside the setup (no wait of Orca in its terminal) — as before: its agent missing for a while is started again', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const clock = { now: NOW }
  const c = computer(gh, { clock })
  c.o.silent = true
  await round(c, gh)
  clock.now += LIMITS.missingMs
  await round(c, gh)
  assert.equal(bodies(gh, 44).filter((b) => b.startsWith('🤖 Запустил агента задачи')).length, 1)
  assert.deepEqual(c.o.callsOf('agent.launch'), [])
  clock.now += LIMITS.missingMs
  await round(c, gh)
  assert.deepEqual(c.o.callsOf('agent.launch').map((p) => [p.workspaceId, p.agent]), [['ws-1', 'claude']])
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
})

test('#108: «Открыть терминал Setup» shows the setup terminal of the task\'s workspace; without it, the workspace', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = computer(gh)
  await c.o.orca.storage.set(preparedKey('p1'), NOW)
  c.o.waitForSetup = true
  await round(c, gh)
  c.o.endSetup('ws-1', 1)
  await round(c, gh)
  assert.equal(await c.runs.openSetup('p1', 44), true)
  assert.deepEqual([c.o.callsOf('terminal.focus'), c.o.focused], [[{ terminalId: 'setup-ws-1' }], 'ws-1'])
  c.o.terminals = c.o.terminals.filter((t) => t.title !== 'Setup')
  c.o.focused = null
  assert.equal(await c.runs.openSetup('p1', 44), true)
  assert.deepEqual([c.o.callsOf('workspace.open'), c.o.settled()], [[{ workspaceId: 'ws-1' }], 'ws-1'])
  assert.equal(await c.runs.openSetup('p1', 99), false)
})

test('#108: a computer where an agent of the project ran under an earlier version counts as prepared: a failed setup blocks the task there', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Отчёт за неделю', [Q])])
  const storage = new Map<string, unknown>()
  const first = computer(gh, { storage })
  await round(first, gh)
  await first.runs.status({ workspaceId: 'ws-1', terminalId: first.o.agents[0].terminalId, sessionId: first.o.agents[0].sessionId!, state: 'working' })
  assert.equal((await runOf(first, 44)).agentState, 'working')
  // The worker of the new version starts: the run is there, no mark of a prepared project (an earlier version kept none).
  storage.delete(preparedKey('p1'))
  const c = computer(gh, { storage })
  c.o.workspaces.push(...first.o.workspaces)
  c.o.agents.push(...first.o.agents)
  c.o.waitForSetup = true
  await round(c, gh)
  assert.equal(c.o.callsOf('workspace.create').length, 1)
  c.o.endSetup('ws-2', 1)
  await round(c, gh)
  assert.deepEqual(labels(gh, 45), [Q, B].sort())
  assert.equal(await queueEnabled(c.o.orca.storage, 'p1'), true)
})

// --- the agent's events and report -----------------------------------------------------------------------------------

test('the agent events of its session and its report move the steps of screen A3; a report of another commit is stale', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = computer(gh)
  await round(c, gh)
  const agent = c.o.agents[0]
  await c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state: 'waiting' })
  assert.equal((await runOf(c, 44)).agentState, 'waiting')
  // An event of another agent changes nothing.
  await c.runs.status({ workspaceId: 'ws-9', terminalId: 'term-9', sessionId: 'session-9', state: 'done' })
  assert.equal((await runOf(c, 44)).agentState, 'waiting')
  // The report of the self-check in the workspace's git directory, at the head of the branch.
  const W = '/work/wt/agent-issue-44'
  const sha = 'a'.repeat(40)
  gh.git!.heads[W] = sha
  gh.git!.commits[W] = 3
  gh.files[`${W}/.git/${REPORT_PATH}`] = JSON.stringify({
    issue: 44,
    sha,
    section: 'Готово, когда',
    points: [{ text: 'работает', met: true, evidence: 'тест' }],
    picture: null
  })
  // (An agent that waits for the person: its report is shown; a turn that ends «done» hands the task in —
  // plugin/deliver.test.ts.)
  await c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state: 'waiting' })
  let view = c.views.at(-1)!
  assert.deepEqual([view.steps[2].state, view.steps[2].commits, view.report], ['done', 3, { fresh: true, sha, points: [{ text: 'работает', met: true }] }])
  // A new commit after the report: the report is stale, the step goes on.
  gh.git!.heads[W] = 'b'.repeat(40)
  await c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state: 'working' })
  view = c.views.at(-1)!
  assert.deepEqual([view.steps[2].state, view.report?.fresh], ['active', false])
})

// --- «Остановить» ----------------------------------------------------------------------------------------------------

test('«Остановить»: the agent stops, the task is blocked, the issue says who stopped it and when; it stays stopped after a restart', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const storage = new Map<string, unknown>()
  const clock = { now: NOW }
  const c = computer(gh, { storage, clock })
  await round(c, gh)
  // Orca closes for the plugin only its own terminals and those of the workspace in its window: another one is there.
  c.o.focused = 'ws-main'
  clock.now = Date.parse('2026-12-12T11:05:00Z')
  const view = await c.runs.stop('p1', 44, 'owner')
  assert.deepEqual(c.o.agents, [])
  assert.deepEqual([c.o.callsOf('workspace.open'), c.o.settled()], [[], 'ws-main'])
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  const owner = await c.runs.machine()
  assert.equal(
    bodies(gh, 44).at(-1),
    `🤖 Остановлено кнопкой «Остановить» в панели Agent Queue: кто — owner (${owner}), когда — 2026-12-12 11:05 UTC. Агент задачи остановлен; задача ждёт решения — снимите метку \`agent:blocked\`, чтобы вернуть её в очередь.`
  )
  assert.deepEqual([view.state, view.status, view.stopped], ['stopped', 'waiting', { at: Date.parse('2026-12-12T11:05:00Z'), by: 'owner' }])
  // A restart: the task stays stopped, its agent is not started again.
  const again = computer(gh, { storage, clock })
  again.o.workspaces.push(...c.o.workspaces)
  clock.now += LIMITS.missingMs * 3
  await round(again, gh)
  clock.now += LIMITS.missingMs * 3
  await round(again, gh)
  assert.deepEqual([again.o.callsOf('agent.resume'), again.o.callsOf('agent.launch'), again.o.callsOf('workspace.create')], [[], [], []])
  assert.equal((await runOf(again, 44)).state, 'stopped')
  // Pressing it again writes nothing more.
  const count = gh.thread(44).length
  await again.runs.stop('p1', 44, 'owner')
  assert.equal(gh.thread(44).length, count)
})

test('a task closed meanwhile is forgotten; a task another computer leads is shown from its thread', async () => {
  const gh = github([
    issue(44, 'Письмо о доставке', [Q]),
    issue(41, 'Тёмная тема', [Q, A], { comments: [{ body: '🤖 Взял в работу (orca:t1). Ветка: `agent/issue-41`.', at: '2026-12-12T09:00:00Z' }] })
  ])
  const c = computer(gh)
  await round(c, gh)
  const other = await c.runs.view(PROJECT, gh.issues[1], 'Claude', 41)
  assert.deepEqual(
    [other?.mine, other?.owner, other?.status, other?.steps.map((s) => s.state)],
    [false, 'orca:t1', 'working', ['done', 'active', 'pending', 'pending', 'pending', 'pending']]
  )
  gh.closed.add(44)
  await round(c, gh)
  assert.equal(await c.runs.get('p1', 44), null)
})

test('a task taken over by another computer meanwhile is not stopped from here; a freed task whose agent still runs keeps that agent', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = computer(gh)
  await round(c, gh)
  gh.thread(44).push({ id: 99_999, author: { login: 'owner' }, body: '🤖 Перехват подтверждён (orca:term_5): задачу ведёт кит.', createdAt: '2026-12-12T10:59:00Z' })
  await assert.rejects(c.runs.stop('p1', 44, 'owner'), /led by orca:term_5/)
  assert.equal(c.o.agents.length, 1)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  // The owner blocks the task by hand and frees it again while its agent works: the plugin takes it, no second agent.
  gh.thread(44).pop()
  gh.issues[0].labels = [{ name: Q }, { name: B }]
  await round(c, gh)
  gh.issues[0].labels = [{ name: Q }]
  gh.unlabeled[44] = { [A]: [gh.clock()] }
  assert.equal(await round(c, gh), true)
  assert.deepEqual([c.o.agents.length, c.o.callsOf('agent.launch'), c.o.callsOf('workspace.create').length], [1, [], 1])
  assert.equal((await runOf(c, 44)).state, 'launched')
})

// --- «Ждёт тебя» -----------------------------------------------------------------------------------------------------

const REPO = 'acme/my-shop'
const QUESTION = ['Какой формат даты показывать в фильтре:', 'ДД.ММ.ГГГГ или ГГГГ-ММ-ДД?']

/** A task #44 this computer runs, whose agent worked and now asks QUESTION in its terminal. */
async function asking(options: { state?: 'waiting' | 'blocked' } = {}) {
  const gh = github([issue(44, 'Фильтр по дате', [Q])])
  const c = computer(gh)
  await round(c, gh)
  const agent = c.o.agents[0]
  const event = (state: 'working' | 'waiting' | 'blocked' | 'done') => c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state })
  await event('working')
  c.o.ask(agent.terminalId, QUESTION, options.state ?? 'waiting')
  await event(options.state ?? 'waiting')
  return { gh, c, agent, event }
}

const answer = (c: Computer, text: string, number = 44) => c.runs.answer(PROJECT, { repo: REPO, number, text, login: 'owner' })
/** The label changes of an issue, in order: «+label» or «-label». */
const labelMoves = (gh: FakeGitHub, n: number) =>
  gh.calls
    .filter((a) => a[0] === 'issue' && a[1] === 'edit' && a[2] === String(n))
    .flatMap((a) => [
      ...(a.includes('--add-label') ? [`+${a[a.indexOf('--add-label') + 1]}`] : []),
      ...(a.includes('--remove-label') ? [`-${a[a.indexOf('--remove-label') + 1]}`] : [])
    ])

test('an agent that waits for a person blocks its task with its question: the issue says only that it waits', async () => {
  const { gh, c, agent } = await asking()
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  const run = await runOf(c, 44)
  assert.equal(run.state, 'waiting')
  // The question stays on this computer: the issue never gets what the agent's terminal shows.
  assert.equal(bodies(gh, 44).at(-1), askText(run, 'waiting'))
  assert.ok(!bodies(gh, 44).some((b) => b.includes('ДД.ММ.ГГГГ')))
  const view = c.views.at(-1)!
  assert.deepEqual(view.waiting, {
    since: run.question!.at,
    question: { text: QUESTION.join('\n'), from: 'agent' },
    route: 'chat',
    canOpen: true,
    answer: null
  })
  // The agent asks again (another event of the same wait): no second comment.
  const count = gh.thread(44).length
  await c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state: 'waiting' })
  assert.equal(gh.thread(44).length, count)
})

test('Orca status blocked asks at once; waiting asks only right after work or a turn, and not right after a turn that handed the work in', async () => {
  const { gh } = await asking({ state: 'blocked' })
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  // An agent that has not worked yet (it starts, its prompt still to come) asks nothing.
  const gh2 = github([issue(44, 'Фильтр по дате', [Q])])
  const c2 = computer(gh2)
  await round(c2, gh2)
  const a2 = c2.o.agents[0]
  await c2.runs.status({ workspaceId: 'ws-1', terminalId: a2.terminalId, sessionId: a2.sessionId!, state: 'waiting' })
  assert.deepEqual(labels(gh2, 44), [Q, A].sort())
  assert.equal(asks('waiting', null, { report: null }), false)
  assert.equal(asks('waiting', 'working', { report: null }), true)
  assert.equal(asks('blocked', null, { report: null }), true)
  assert.equal(asks('done', 'working', { report: null }), false)
  // Its turn ended «done» without a hand-in, and now it waits: it asks.
  assert.equal(asks('waiting', 'done', { report: null }), true)
  assert.equal(asks('waiting', 'waiting', { report: null }), false)
  // The report of its self-check is about the head of the branch (#107): a question before its turn ended is still a
  // question; `waiting` right after a turn that ended «done» with that report is none — the turn handed the work in.
  const fresh = { report: { sha: 'a'.repeat(40), fresh: true, commits: 1, at: NOW, points: [] } }
  assert.equal(asks('blocked', 'working', fresh), true)
  assert.equal(asks('blocked', 'done', fresh), true)
  assert.equal(asks('waiting', 'working', fresh), true)
  assert.equal(asks('waiting', 'done', fresh), false)
  assert.equal(asks('waiting', null, fresh), false)
  assert.equal(asks('done', 'working', fresh), false)
  // A report of an older commit hides nothing: `waiting` after a turn without a hand-in asks, as without a report.
  const stale = { report: { ...fresh.report, fresh: false } }
  assert.equal(asks('waiting', 'done', stale), true)
  assert.equal(asks('waiting', 'working', stale), true)
})

test('an agent whose turn ended «done» without handing its work in, and that waits then, asks', async () => {
  const gh = github([issue(44, 'Фильтр по дате', [Q])])
  const c = computer(gh)
  await round(c, gh)
  const agent = c.o.agents[0]
  const event = (state: 'working' | 'waiting' | 'done') => c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state })
  await event('working')
  // Its turn ends without a report: no hand-in, the task stays in work.
  await event('done')
  assert.equal((await runOf(c, 44)).state, 'launched')
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  // Then it waits for a person: its question blocks the task.
  c.o.ask(agent.terminalId, QUESTION, 'waiting')
  await event('waiting')
  assert.equal((await runOf(c, 44)).state, 'waiting')
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
})

test('an agent waiting whose event was missed (the worker was off) is found by the next round and asks', async () => {
  const gh = github([issue(44, 'Фильтр по дате', [Q])])
  const c = computer(gh)
  await round(c, gh)
  await round(c, gh) // the agent is seen working
  c.o.ask(c.o.agents[0].terminalId, QUESTION)
  await round(c, gh)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.equal((await runOf(c, 44)).question?.text, QUESTION.join('\n'))
})

// --- a question after the report of the self-check (#107) -----------------------------------------------------------

const W44 = '/work/wt/agent-issue-44'

/** The agent of #44 commits and pushes its work — `sha`, the head of its branch and the branch on origin — and writes
 *  the report of its self-check about that commit. */
function reported(gh: FakeGitHub, sha: string): void {
  gh.git!.heads[W44] = sha
  gh.git!.commits[W44] = 1
  gh.git!.pushed['agent/issue-44'] = sha
  gh.files[`${W44}/.git/${REPORT_PATH}`] = JSON.stringify({
    issue: 44,
    sha,
    section: 'Готово, когда',
    points: [{ text: 'работает', met: true, evidence: 'тест filter.test::date' }],
    picture: null
  })
}
/** The terminals of the full tests of #44 the plugin opened (plugin/deliver.ts). */
const testsOf = (c: Computer) => c.o.terminals.filter((t) => t.title.startsWith('Тесты #44'))

test('#107: the agent wrote its report, then asks before its turn ended — «Ждёт тебя» as any agent that asks; the answer reaches it, and its turn that ends «done» hands the work in', async () => {
  const gh = github([issue(44, 'Фильтр по дате', [Q])])
  const c = computer(gh)
  await round(c, gh)
  const agent = c.o.agents[0]
  const event = (state: 'working' | 'waiting' | 'done') => c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state })
  await event('working')
  // It commits, pushes and writes the report of its self-check about the head of its branch.
  const sha = 'c'.repeat(40)
  reported(gh, sha)
  await event('working')
  assert.deepEqual([(await runOf(c, 44)).report?.fresh, labels(gh, 44)], [true, [Q, A].sort()])
  // Then, its turn not over, it asks in its terminal: Orca's `waiting` right after `working`.
  c.o.ask(agent.terminalId, QUESTION, 'waiting')
  await event('waiting')
  let run = await runOf(c, 44)
  assert.deepEqual([run.state, run.question?.text, labels(gh, 44)], ['waiting', QUESTION.join('\n'), [Q, B].sort()])
  // As for any agent that asks: agent:blocked on, agent:in-progress off, the 🤖 comment that it waits — never its question.
  assert.deepEqual(labelMoves(gh, 44), [`+${A}`, `+${B}`, `-${A}`])
  assert.equal(bodies(gh, 44).at(-1), askText(run, 'waiting'))
  assert.match(bodies(gh, 44).at(-1)!, /^🤖 Агент задачи ждёт человека/)
  assert.ok(!bodies(gh, 44).some((b) => b.includes('ДД.ММ.ГГГГ')))
  // Its turn did not end: no hand-in, no tests.
  assert.deepEqual([run.tests, run.handed, testsOf(c).length], [null, null, 0])
  // The panel: «Ждёт тебя» with its question (screen A4); its report is in, about the head of the branch.
  let view = c.views.at(-1)!
  assert.deepEqual(
    [view.status, view.waiting?.question, view.waiting?.route, view.report?.fresh],
    ['waiting', { text: QUESTION.join('\n'), from: 'agent' }, 'chat', true]
  )
  assert.equal((await c.runs.view(PROJECT, gh.issues[0], 'Claude', 44))?.status, 'waiting')
  // The answer from the panel reaches its chat, as it does now: a comment, the chat, then the labels — back to work.
  const outcome = await answer(c, 'Проверю сам')
  assert.equal(outcome.done, true)
  assert.equal(bodies(gh, 44).at(-1), 'Проверю сам')
  assert.deepEqual(c.o.messages, [{ terminalId: agent.terminalId, text: 'Проверю сам' }])
  assert.deepEqual(labelMoves(gh, 44).slice(-2), [`+${A}`, `-${B}`])
  run = await runOf(c, 44)
  assert.deepEqual([run.state, run.question, labels(gh, 44)], ['launched', null, [Q, A].sort()])
  // It goes on and ends its turn «done» with its report about the head: the usual hand-in — the full tests of the commit.
  await event('working')
  await event('done')
  run = await runOf(c, 44)
  assert.deepEqual([run.state, run.tests?.sha, run.handed?.sha, testsOf(c).length, labels(gh, 44)], ['testing', sha, sha, 1, [Q, A].sort()])
  view = c.views.at(-1)!
  assert.deepEqual([view.status, view.steps[3].state, view.waiting], ['working', 'active', null])
})

test('#107: after the report, Orca\'s `blocked` asks at once, and a round finds a question whose event it missed', async () => {
  const gh = github([issue(44, 'Фильтр по дате', [Q])])
  const c = computer(gh)
  await round(c, gh)
  const agent = c.o.agents[0]
  await c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state: 'working' })
  reported(gh, 'c'.repeat(40))
  c.o.ask(agent.terminalId, QUESTION, 'blocked')
  await c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state: 'blocked' })
  let run = await runOf(c, 44)
  assert.deepEqual([run.state, run.report?.fresh, run.question?.text, labels(gh, 44)], ['waiting', true, QUESTION.join('\n'), [Q, B].sort()])
  assert.equal(bodies(gh, 44).at(-1), askText(run, 'blocked'))
  // The worker was off when the agent asked: the next round reads the same from `agents.list`.
  const gh2 = github([issue(44, 'Фильтр по дате', [Q])])
  const c2 = computer(gh2)
  await round(c2, gh2)
  await round(c2, gh2) // the agent is seen working
  reported(gh2, 'c'.repeat(40))
  c2.o.ask(c2.o.agents[0].terminalId, QUESTION)
  await round(c2, gh2)
  run = await runOf(c2, 44)
  assert.deepEqual([run.state, run.report?.fresh, run.question?.text, labels(gh2, 44)], ['waiting', true, QUESTION.join('\n'), [Q, B].sort()])
  assert.equal(bodies(gh2, 44).at(-1), askText(run, 'waiting'))
})

test('#107: the report and a turn that ends «done» — the hand-in as now; `waiting` after that turn asks nothing', async () => {
  const gh = github([issue(44, 'Фильтр по дате', [Q])])
  const c = computer(gh)
  await round(c, gh)
  const agent = c.o.agents[0]
  const event = (state: 'working' | 'waiting' | 'done') => c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state })
  c.o.outcome = () => null // the full tests run on
  await event('working')
  const sha = 'd'.repeat(40)
  reported(gh, sha)
  await event('done')
  let run = await runOf(c, 44)
  assert.deepEqual([run.state, run.tests?.sha, run.handed?.sha, testsOf(c).length], ['testing', sha, sha, 1])
  const comments = gh.thread(44).length
  const moves = labelMoves(gh, 44).length
  // Orca shows `waiting` after that turn (and a round sees it so): no question — no comment, no label, no «Ждёт тебя».
  agent.state = 'waiting'
  await event('waiting')
  await round(c, gh)
  run = await runOf(c, 44)
  assert.deepEqual([run.state, run.question ?? null, labels(gh, 44)], ['testing', null, [Q, A].sort()])
  assert.deepEqual([labelMoves(gh, 44).length, testsOf(c).length], [moves, 1])
  // The only comment since is the hand-in's own: its full tests began (the round follows their terminal).
  assert.deepEqual(
    bodies(gh, 44).slice(comments).map((b) => b.replace(/:.*$/su, '')),
    [`🤖 Полные тесты на \`${sha.slice(0, 7)}\``]
  )
  assert.equal(c.views.at(-1)?.status, 'working')
})

test('a round by a list read before its agent asked: the task stays in «Ждёт тебя» with the same question; the answer in its chat takes it back to work', async () => {
  const gh = github([issue(44, 'Фильтр по дате', [Q])])
  const c = computer(gh)
  await round(c, gh)
  const agent = c.o.agents[0]
  const event = (state: 'working' | 'waiting') => c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state })
  await event('working')
  // 1. The round reads the list: the task in progress, not blocked.
  const read = listed(gh, c.clock.now)
  assert.deepEqual(read.issues[0].labels.map((l) => l.name).sort(), [Q, A].sort())
  // 2. Then its agent asks: «Ждёт тебя», agent:blocked, its question kept.
  c.clock.now += 5_000
  c.o.ask(agent.terminalId, QUESTION, 'waiting')
  await event('waiting')
  const asked = await runOf(c, 44)
  assert.deepEqual([asked.state, labels(gh, 44), asked.question?.text], ['waiting', [Q, B].sort(), QUESTION.join('\n')])
  const comments = gh.thread(44).length
  const moves = labelMoves(gh, 44).length
  // 3. Then the round reaches the task, by its list from before the question: it stays waiting with the same question,
  // nothing written, no label changed.
  c.clock.now += 5_000
  await round(c, gh, read)
  let run = await runOf(c, 44)
  assert.deepEqual([run.state, run.question, run.answer ?? null], ['waiting', asked.question, null])
  assert.deepEqual([labels(gh, 44), gh.thread(44).length, labelMoves(gh, 44).length], [[Q, B].sort(), comments, moves])
  // The next round reads the list anew: the task still waits for its owner.
  c.clock.now += 60_000
  await round(c, gh)
  run = await runOf(c, 44)
  assert.deepEqual([run.state, run.question, labels(gh, 44)], ['waiting', asked.question, [Q, B].sort()])
  assert.equal((await c.runs.view(PROJECT, gh.issues[0], 'Claude', 44))?.status, 'waiting')
  // The owner answers in the agent's chat: it works again, the task goes back to work without a comment.
  agent.state = 'working'
  await event('working')
  run = await runOf(c, 44)
  assert.deepEqual([run.state, run.question, labels(gh, 44), gh.thread(44).length], ['launched', null, [Q, A].sort(), comments])
})

test('the answer from the panel: a comment in the issue, then the agent\'s chat, then agent:in-progress on and agent:blocked off', async () => {
  const { gh, c, agent } = await asking()
  const before = gh.thread(44).length
  const outcome = await answer(c, 'ГГГГ-ММ-ДД, как в отчётах')
  assert.equal(outcome.done, true)
  assert.equal(gh.thread(44).length, before + 1)
  assert.equal(bodies(gh, 44).at(-1), 'ГГГГ-ММ-ДД, как в отчётах')
  assert.deepEqual(c.o.messages, [{ terminalId: agent.terminalId, text: 'ГГГГ-ММ-ДД, как в отчётах' }])
  // The task is never free to claim: agent:in-progress goes on before agent:blocked comes off.
  assert.deepEqual(labelMoves(gh, 44).slice(-4), [`+${B}`, `-${A}`, `+${A}`, `-${B}`])
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  const run = await runOf(c, 44)
  assert.deepEqual([run.state, run.answer, run.question], ['launched', null, null])
  assert.equal(c.views.at(-1)?.status, 'working')
})

test('a step that fails is tried again from it: one comment, the answer typed once, the labels only after the agent has it', async () => {
  const { gh, c, agent } = await asking()
  // The comment fails: nothing typed, the labels stay.
  gh.failNext(`api repos/${REPO}/issues/44/comments`, 1)
  let outcome = await answer(c, 'Да, как в отчётах')
  assert.deepEqual([outcome.done, outcome.view?.waiting?.answer?.stage, labels(gh, 44)], [false, 'comment', [Q, B].sort()])
  assert.equal(c.o.callsOf('terminal.sendText').length, 0)
  // Orca does not answer the typing: the comment is there, the labels stay.
  c.o.typing = 'fails'
  outcome = await answer(c, '')
  assert.deepEqual([outcome.done, outcome.view?.waiting?.answer?.stage, labels(gh, 44)], [false, 'agent', [Q, B].sort()])
  assert.match(outcome.view?.waiting?.answer?.error ?? '', /timeout/)
  assert.equal(bodies(gh, 44).filter((b) => b === 'Да, как в отчётах').length, 1)
  // It types now, but the terminal cannot be read and the agent does not work: not through yet.
  c.o.typing = 'shows'
  c.o.worksOnAnswer = false
  c.o.readFails = true
  outcome = await answer(c, '')
  assert.deepEqual([outcome.done, labels(gh, 44)], [false, [Q, B].sort()])
  // Three times: the first came before Orca's window switched and was refused, Orca did not answer the second.
  assert.equal(c.o.callsOf('terminal.sendText').length, 3)
  // The next press reads the terminal first: the answer is there after the question — not typed again.
  c.o.readFails = false
  outcome = await answer(c, '')
  assert.equal(outcome.done, true)
  assert.equal(c.o.callsOf('terminal.sendText').length, 3)
  assert.equal(bodies(gh, 44).filter((b) => b === 'Да, как в отчётах').length, 1)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  assert.deepEqual(c.o.screens.get(agent.terminalId)!.filter((l) => l.includes('Да, как в')).length, 1)
})

test('the answer while Orca shows another workspace: the press opens the task\'s workspace, then types; the plugin\'s own tries again never switch the window', async () => {
  const { gh, c, agent } = await asking()
  c.o.workspaces.push({ id: 'ws-9', kind: 'worktree', name: 'blog', projectId: 'p2', path: '/work/blog', branch: 'main', hostId: 'local' })
  c.o.focused = 'ws-9'
  const moves = () => c.o.calls.filter((x) => x.method === 'workspace.open' || x.method === 'terminal.sendText').map((x) => `${x.method} ${String(x.params.workspaceId ?? x.params.terminalId)}`)
  // The press: the task's workspace opened first, as a click in the sidebar — then the answer typed: again, once Orca's
  // window switched (it answers before that and refuses the text meanwhile); Orca does not answer the typing this time.
  c.o.typing = 'fails'
  let outcome = await answer(c, 'Да, как в отчётах')
  const send = `terminal.sendText ${agent.terminalId}`
  assert.deepEqual(moves(), ['workspace.open ws-1', send, send])
  assert.deepEqual([outcome.done, outcome.view?.waiting?.answer?.stage, c.o.focused], [false, 'agent', 'ws-1'])
  // The owner goes to another workspace; the plugin tries again by itself: the window stays, Orca refuses the text,
  // and the panel asks for a press.
  c.o.focused = 'ws-9'
  c.o.typing = 'shows'
  await round(c, gh)
  assert.deepEqual([c.o.callsOf('workspace.open').length, c.o.focused], [1, 'ws-9'])
  const stuck = c.views.at(-1)?.waiting?.answer
  assert.deepEqual([stuck?.stage, stuck?.error], ['agent', 'action_failed: terminal is outside the active worktree'])
  assert.equal(c.o.screens.get(agent.terminalId)!.some((l) => l.includes('Да, как в')), false)
  // The next press opens the workspace again and types the answer once: the agent has it, the task goes back to work.
  outcome = await answer(c, '')
  assert.equal(outcome.done, true)
  assert.deepEqual(moves(), ['workspace.open ws-1', send, send, send, 'workspace.open ws-1', send, send])
  assert.deepEqual(c.o.screens.get(agent.terminalId)!.filter((l) => l.includes('Да, как в')).length, 1)
  assert.equal(bodies(gh, 44).filter((b) => b === 'Да, как в отчётах').length, 1)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  // A press while the task's workspace is open already types at once: no window opened for it.
  const again = await asking()
  again.c.o.focused = 'ws-1'
  assert.equal((await answer(again.c, 'Да')).done, true)
  assert.deepEqual([again.c.o.callsOf('workspace.open').length, again.c.o.callsOf('terminal.sendText').length], [0, 1])
})

test('labels that fail after the agent got the answer are put right by the next round, without a second comment or typing', async () => {
  const { gh, c } = await asking()
  gh.failNext('issue edit 44', 1)
  const outcome = await answer(c, 'Да')
  assert.deepEqual([outcome.done, outcome.view?.waiting?.answer?.stage], [false, 'labels'])
  await round(c, gh)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  assert.deepEqual([bodies(gh, 44).filter((b) => b === 'Да').length, c.o.messages.length], [1, 1])
})

test('an answer typed into the agent\'s chat takes the task back to work, without a comment — by its event or by a round', async () => {
  const { gh, c, agent, event } = await asking()
  const count = gh.thread(44).length
  agent.state = 'working'
  await event('working')
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  assert.equal(gh.thread(44).length, count)
  assert.deepEqual(labelMoves(gh, 44).slice(-2), [`+${A}`, `-${B}`])
  assert.equal((await runOf(c, 44)).state, 'launched')
  // Its event missed: the next round sees the agent working and does the same.
  const again = await asking()
  again.agent.state = 'working'
  await round(again.c, again.gh)
  assert.deepEqual(labels(again.gh, 44), [Q, A].sort())
  assert.equal(c.o.callsOf('terminal.sendText').length, 0)
})

test('no live agent: the answer goes as a comment, the agent is resumed with its session and gets it in its chat', async () => {
  const { gh, c, agent } = await asking()
  c.o.stopAgent(agent.terminalId)
  const outcome = await answer(c, 'Да')
  assert.equal(outcome.done, true)
  assert.deepEqual(c.o.callsOf('agent.resume'), [{ workspaceId: 'ws-1', agent: 'claude', sessionId: agent.sessionId }])
  const resumed = c.o.agents[0]
  assert.notEqual(resumed.terminalId, agent.terminalId)
  assert.deepEqual(c.o.messages, [{ terminalId: resumed.terminalId, text: 'Да' }])
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
})

test('a task stopped by «Остановить» is answered the same way: a comment, its agent resumed with the answer, back to work', async () => {
  const gh = github([issue(44, 'Фильтр по дате', [Q])])
  const c = computer(gh)
  await round(c, gh)
  const agent = c.o.agents[0]
  await c.runs.status({ workspaceId: 'ws-1', terminalId: agent.terminalId, sessionId: agent.sessionId!, state: 'working' })
  await c.runs.stop('p1', 44, 'owner')
  const stopped = await c.runs.view(PROJECT, gh.issues[0], 'Claude', 44)
  assert.equal(stopped?.waiting?.route, 'restart')
  assert.match(stopped?.waiting?.question?.text ?? '', /^Остановлено кнопкой «Остановить»/)
  c.o.worksOnAnswer = false // a resumed session waits at its prompt until it is typed into
  c.o.agents.length = 0
  const outcome = await answer(c, 'Продолжай, формат ГГГГ-ММ-ДД')
  assert.equal(outcome.done, true)
  assert.equal(c.o.callsOf('agent.resume').length, 1)
  assert.equal(c.o.messages.length, 1)
  assert.deepEqual([labels(gh, 44), (await runOf(c, 44)).state, (await runOf(c, 44)).stopped], [[Q, A].sort(), 'launched', null])
})

test('its workspace gone: the task is launched anew with the answer in the agent\'s prompt and among the owner\'s comments', async () => {
  const { gh, c } = await asking()
  c.o.workspaces.length = 0
  c.o.agents.length = 0
  const outcome = await answer(c, 'Да, ГГГГ-ММ-ДД')
  assert.equal(outcome.done, true)
  const made = c.o.callsOf('workspace.create')
  assert.equal(made.length, 2)
  assert.match(String(made[1].prompt), / Ответ владельца на вопрос задачи: Да, ГГГГ-ММ-ДД$/)
  assert.match(gh.files[taskFile(44)] ?? '', /Да, ГГГГ-ММ-ДД/)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
})

test('a task of the kit is answered by a comment and agent:blocked off; a task of another computer is not answered here', async () => {
  const kit = '🤖 Нужен ответ: какой формат даты показывать? Ответьте в комментарии и снимите метку `agent:blocked` — задача вернётся в очередь.'
  const gh = github([
    issue(41, 'Фильтр по дате', [Q, B], { comments: [{ body: '🤖 Взял в работу (orca:term_5). Ветка: `agent/issue-41`.', at: '2026-12-12T09:00:00Z' }, { body: kit, at: '2026-12-12T09:30:00Z' }] }),
    issue(43, 'Экспорт', [Q, B], { comments: [{ body: '🤖 Взял в работу (plugin:zzzz9999). Ветка: `agent/issue-43`.', at: '2026-12-12T09:00:00Z' }] })
  ])
  const c = computer(gh)
  const view = await c.runs.view(PROJECT, gh.issues[0], 'Claude', 41)
  assert.deepEqual(view?.waiting, {
    since: Date.parse('2026-12-12T09:30:00Z'),
    question: { text: kit.replace(/^🤖 /, ''), from: 'issue' },
    route: 'queue',
    canOpen: false,
    answer: null
  })
  assert.deepEqual(await answer(c, 'ДД.ММ.ГГГГ', 41), { done: true, view: null })
  assert.deepEqual([bodies(gh, 41).at(-1), labels(gh, 41)], ['ДД.ММ.ГГГГ', [Q]])
  // A press again (the answer's request lost): it waits no more — nothing written twice.
  await answer(c, 'ДД.ММ.ГГГГ', 41)
  assert.equal(bodies(gh, 41).filter((b) => b === 'ДД.ММ.ГГГГ').length, 1)
  assert.equal((await c.runs.view(PROJECT, gh.issues[1], 'Claude', 43))?.waiting?.route, 'other')
  await assert.rejects(answer(c, 'ок', 43), /led by plugin:zzzz9999/)
  assert.deepEqual(labels(gh, 43), [Q, B].sort())
})

test('the comment of a kit task\'s answer is not written twice when taking agent:blocked off failed', async () => {
  const gh = github([issue(41, 'Фильтр по дате', [Q, B], { comments: [{ body: '🤖 Нужен ответ: какой формат?', at: '2026-12-12T09:30:00Z' }] })])
  const c = computer(gh)
  gh.failNext('issue edit 41', 1)
  await assert.rejects(answer(c, 'ДД.ММ.ГГГГ', 41))
  assert.deepEqual(labels(gh, 41), [Q, B].sort())
  await answer(c, 'ДД.ММ.ГГГГ', 41)
  assert.deepEqual([bodies(gh, 41).filter((b) => b === 'ДД.ММ.ГГГГ').length, labels(gh, 41)], [1, [Q]])
})

test('«Открыть агента» of a task that waits shows the workspace of the task with its agent\'s chat; a chat gone — the workspace', async () => {
  const { c, agent } = await asking()
  assert.equal(await c.runs.openAgent('p1', 44), true)
  assert.deepEqual(c.o.callsOf('terminal.focus'), [{ terminalId: agent.terminalId }])
  assert.deepEqual(c.o.callsOf('workspace.open'), [])
  // Its terminal is gone (the agent stopped): Orca shows the task's workspace.
  c.o.stopAgent(agent.terminalId)
  assert.equal(await c.runs.openAgent('p1', 44), true)
  assert.deepEqual(c.o.callsOf('workspace.open'), [{ workspaceId: 'ws-1' }])
  // A task this computer does not run has no agent here to show.
  assert.equal(await c.runs.openAgent('p1', 41), false)
})

// --- the model and effort of the project's settings (task #104) -------------------------------------------------------

const ORCA_COMMAND = "claude --orca-flags -- 'the prompt'"
const tunedConfig = (plugin: Record<string, unknown>) => configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: null, ...plugin } })

test('«Claude › Opus 5.5 › high»: the agent of a new task starts with --model and --effort; the view says «Claude · Opus 5.5 · high»', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], tunedConfig({ model: 'claude-opus-5-5', effort: 'high' }))
  const c = computer(gh)
  assert.equal(await round(c, gh), true)
  assert.deepEqual(c.o.agents.map((a) => a.command), ["claude --model claude-opus-5-5 --effort high --orca-flags -- 'the prompt'"])
  const run = await runOf(c, 44)
  assert.deepEqual([run.model, run.effort, run.modelName], ['claude-opus-5-5', 'high', 'Opus 5.5'])
  assert.deepEqual(await c.runs.launchOf('p1', 44), { agent: 'Claude', model: 'Opus 5.5', effort: 'high' })
  assert.deepEqual(c.views.at(-1)?.launch, { agent: 'Claude', model: 'Opus 5.5', effort: 'high' })
  // The ticket was the task's: the owner's Claude started in that workspace afterwards runs as Orca made it.
  assert.equal(c.runs.launches.apply({ agent: 'claude', workspaceId: 'p1::/work/wt/agent-issue-44', command: ORCA_COMMAND }), null)
})

test('a project with a setup script: Orca starts the agent of the new workspace after it through its wrapper — the hook gives the plugin\'s wrapper with the flags in the environment', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], tunedConfig({ model: 'claude-opus-5-5', effort: 'high' }))
  const c = computer(gh)
  c.o.setupScript = true
  assert.equal(await round(c, gh), true)
  assert.deepEqual(
    c.o.agents.map((a) => [a.command, a.env, a.startup]),
    [[PLUGIN_SETUP_WRAPPER, { AGENT_QUEUE_STARTUP: STARTUP_SCRIPT, AGENT_QUEUE_FLAGS: '--model claude-opus-5-5 --effort high', AGENT_QUEUE_AGENT: 'claude' }, "claude --orca-flags -- 'the prompt'"]]
  )
  // Without a choice Orca's wrapper stays as it is.
  const plain = github([issue(45, 'Скидка', [Q])])
  const p = computer(plain)
  p.o.setupScript = true
  await round(p, plain)
  assert.deepEqual(p.o.agents.map((a) => [a.command, a.env]), [[ORCA_SETUP_WRAPPER, undefined]])
})

test('Codex with a model of its list and an effort: -m and -c model_reasoning_effort; no choice — the command as Orca made it, the agent alone', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], tunedConfig({ agent: 'codex', model: 'demo-model-2.1', effort: 'low' }))
  const c = computer(gh)
  await round(c, gh)
  assert.deepEqual(c.o.agents.map((a) => a.command), ["codex -m demo-model-2.1 -c model_reasoning_effort=low --orca-flags -- 'the prompt'"])
  assert.deepEqual(await c.runs.launchOf('p1', 44), { agent: 'Codex', model: 'Demo 2.1', effort: 'low' })

  const plain = github([issue(45, 'Скидка', [Q])])
  const p = computer(plain)
  await round(p, plain)
  assert.deepEqual(p.o.agents.map((a) => a.command), [ORCA_COMMAND])
  assert.deepEqual(await p.runs.launchOf('p1', 45), { agent: 'Claude', model: null, effort: null })
})

test('a model or effort for another agent, or one a shell would read otherwise: the command as Orca made it', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], tunedConfig({ agent: 'gemini', model: 'some-model', effort: 'high' }))
  const c = computer(gh)
  await round(c, gh)
  assert.deepEqual(c.o.agents.map((a) => a.command), ["gemini --orca-flags -- 'the prompt'"])
})

test('an agent the plugin launches again in the task\'s workspace gets the choice again; a resumed one is marked with what it runs without', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], tunedConfig({ model: 'claude-opus-5-5', effort: 'high' }))
  const clock = { now: NOW }
  const c = computer(gh, { clock })
  await round(c, gh)
  await round(c, gh)
  const agent = c.o.agents[0]
  // Gone with its report fresh: resumed with its session — Orca runs no hook for a resume; Claude keeps the model of its
  // session, not the effort. (Gone without a fresh report, it goes on through a launch of the plugin's own, with the
  // choice: plugin/restart.test.ts.)
  reported(gh, 'e'.repeat(40))
  c.o.stopAgent(agent.terminalId)
  await round(c, gh)
  clock.now += LIMITS.missingMs
  await round(c, gh)
  assert.deepEqual(c.o.callsOf('agent.resume').length, 1)
  assert.deepEqual(c.o.agents.map((a) => a.command), [`claude --resume ${agent.sessionId}`])
  assert.deepEqual((await runOf(c, 44)).resumed, ['effort'])
  assert.deepEqual(await c.runs.launchOf('p1', 44), { agent: 'Claude', model: 'Opus 5.5', effort: 'high', resumed: ['effort'] })
  assert.deepEqual(c.views.at(-1)?.launch?.resumed, ['effort'])
})

test('Codex resumed keeps neither its model nor its effort: both marked', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], tunedConfig({ agent: 'codex', model: 'demo-model-2.1', effort: 'low' }))
  const clock = { now: NOW }
  const c = computer(gh, { clock })
  await round(c, gh)
  await round(c, gh)
  reported(gh, 'e'.repeat(40))
  c.o.stopAgent(c.o.agents[0].terminalId)
  await round(c, gh)
  clock.now += LIMITS.missingMs
  await round(c, gh)
  assert.equal(c.o.callsOf('agent.resume').length, 1)
  assert.deepEqual(await c.runs.launchOf('p1', 44), { agent: 'Codex', model: 'Demo 2.1', effort: 'low', resumed: ['model', 'effort'] })
})

test('an agent gone without a session: launched again in the task\'s workspace with the choice, the mark of a resume cleared', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], tunedConfig({ model: 'claude-sonnet-5-5', effort: 'max' }))
  const clock = { now: NOW }
  const c = computer(gh, { clock })
  await round(c, gh)
  c.o.agents[0].sessionId = null
  await round(c, gh)
  const run = await runOf(c, 44)
  await c.o.orca.storage.set(runKey('p1', 44), { ...run, resumed: ['effort'] } as never)
  c.o.stopAgent(c.o.agents[0].terminalId)
  await round(c, gh)
  clock.now += LIMITS.missingMs
  await round(c, gh)
  assert.deepEqual(c.o.callsOf('agent.launch').map((p) => [p.workspaceId, p.agent]), [['ws-1', 'claude']])
  assert.deepEqual(c.o.agents.map((a) => a.command), ["claude --model claude-sonnet-5-5 --effort max --orca-flags -- 'the prompt'"])
  assert.deepEqual(await c.runs.launchOf('p1', 44), { agent: 'Claude', model: 'Sonnet 5.5', effort: 'max' })
})
