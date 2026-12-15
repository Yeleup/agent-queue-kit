// `orca plugin test`: the panel in the language of the setting `language`; the form of
// screen A1 — «Проект ещё не подключён» filled with what the worker found, «Проверить запуском», «Подключить проект» —
// with the groups of task #104: «Агенты» (agent › model › effort of «Делает задачи» and «Сверяет задачу с картиной»),
// «Задачи», «Дополнительно» folded with «Подготовка рабочего места», no language of GitHub; «Сохранено: коммит … ·
// новые задачи — Claude · Opus 5.5 · high»; a task in progress with the model and effort it was launched with;
// the queue of a connected project, screen A2 — the groups «Ждёт тебя», «В работе», «Очередь», «Влито сегодня», the
// filter, the step and time of a task in progress, «новая», the switch «Очередь включена»; a project of the kit, whose
// queue shows the same way and whose form opens with its values; the screen of a task in progress, A3 — its steps, the
// points of the agent's report, «Открыть агента», «Картина», «Issue», «Остановить»; the screen of a task that waits
// for its owner, A4 — the agent's question, «Твой ответ», «Ответить агенту», «Открыть агента»; Orca's setup step of A3,
// a task stopped by its setup or by Claude Code's first screen («Задача остановлена» with «Открыть терминал Setup» or
// «Открыть агента»), the card «На этом компьютере проект не подготовить» and «вернулась с …» (task #108); «Перевести на плагин»
// with the line about the kit's rule leaving the files, nothing in its place (task #122); no plaque of the rule over
// the queue but a commit of it — «Повторить» of one an earlier version left unpushed, with its action —; the field
// «Правило очереди в файлах проекта» of «Дополнительно» (tasks #106, #122) only while a block of the plugin lies in the
// files — «⚠ … — блок правила плагина» or the old full copy, «Убрать правило» with its confirmation, «Отмена»,
// «Убрать», «Правило убрано» and no field after it, no «Записать правило», each refusal with «Повторить», a commit of
// the rule left unpushed, no field for no block, the kit's rule or a plan not read, broken markers —; above them, the
// warning that
// the MCP server did not start (the state the worker keeps in storage); right of the heading, the version of the plugin
// (task #128), checked against orca-plugin.json on every tab and screen and with other data in the header. The worker
// is a stand-in here (mockHost `requests`); plugin/worker.test.ts,
// plugin/queue.test.ts and plugin/project.test.ts test the worker itself.
import { afterEach, assert, hostError, mockHost, mount, test, type MockRequests, type TestPanel, type TreeSnapshot } from 'orca/testing'
import { settings, storage, type JsonValue } from 'orca'
import { readFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import * as panelModule from './panel.tsx'
import { DATA_RULE_TEMPLATE, type FormValues } from './config.ts'
import { CLAUDE_EFFORTS, CLAUDE_MODELS } from './models.ts'
import type { AnswerOutcome, CheckState, LaunchView, MoveAnswer, MovePlan, ProjectState, QueueAnswer, QueueView, RuleAction, RuleAnswer, RulePlan, SaveAnswer, TaskView } from './protocol.ts'
import { READINESS_KEY, type Verdict } from './readiness.ts'
import { LONG_NAME, heldVerdict, loadedVerdict, readyVerdict } from './fixtures/readiness.ts'
import { SHORT_NAME, oneProject, twelveProjects } from './fixtures/projects.ts'

let panel: TestPanel | undefined
afterEach(() => panel?.unmount())

const PROJECT = { id: 'p1', name: 'my-shop', path: '/work/my-shop' }

const found = (over: Partial<ProjectState> = {}): ProjectState => ({
  project: PROJECT,
  status: 'none',
  problems: [],
  values: {
    baseBranch: 'master',
    testsFull: 'make test',
    agent: 'claude',
    model: null,
    effort: null,
    reviewAgent: 'codex',
    reviewModel: null,
    reviewEffort: null,
    maxInProgress: null,
    afterMerge: '',
    dataRule: DATA_RULE_TEMPLATE
  },
  sources: { baseBranch: 'git', testsFull: 'Makefile' },
  fixedSteps: [],
  setup: { kind: 'orca', script: 'npm ci' },
  agents: [
    { id: 'claude', label: 'Claude', installed: true },
    { id: 'codex', label: 'Codex', installed: true },
    { id: 'gemini', label: 'Gemini', installed: true }
  ],
  // Claude's list; an invented list of Codex (the worker reads the real one from Codex on the computer).
  models: {
    claude: { models: [...CLAUDE_MODELS], efforts: [...CLAUDE_EFFORTS] },
    codex: { models: [{ id: 'demo-model-2.1', label: 'Demo 2.1' }, { id: 'demo-model-2-mini', label: 'Demo 2 mini' }], efforts: ['low', 'medium', 'high'] }
  },
  gh: { ok: true },
  ...over
})

/** The labels of the three lists of a row of «Агенты». */
const DOES = 'Делает задачи'
const REVIEWS = 'Сверяет задачу с картиной · до постановки'
const pick = (row: string, what: 'агент' | 'модель' | 'effort') => ({ type: 'Select', label: `${row}: ${what}` })

const kit = (): ProjectState =>
  found({
    status: 'kit',
    values: { ...found().values, testsFull: 'tests/full.sh', afterMerge: 'make migrate', dataRule: 'No real data.' },
    sources: { baseBranch: 'config', testsFull: 'config' },
    fixedSteps: [{ index: 1, text: '{"if_changed":["composer.lock"],"run":["composer install"]}' }],
    setup: { kind: 'kit-run', command: 'make setup' }
  })

const MIN = 60_000
const URL = 'https://github.com/acme/my-shop/issues/'
/** The queue of screen A2 (invented tasks): one waits, two are in progress, two queued, two merged today. */
const view = (over: Partial<QueueView> = {}): QueueView => {
  const now = Date.now()
  return {
    projectId: 'p1',
    repo: 'acme/my-shop',
    kit: false,
    agent: 'Claude',
    enabled: true,
    readAt: now,
    waiting: [{ number: 43, title: 'Фильтр по дате', url: `${URL}43`, createdAt: 3, since: now - 5 * MIN - 10_000 }],
    working: [
      { number: 41, title: 'Тёмная тема в кабинете', url: `${URL}41`, createdAt: 1, step: 'tests', since: now - 14 * MIN - 10_000 },
      { number: 42, title: 'Экспорт заказов в CSV', url: `${URL}42`, createdAt: 2, step: 'code', since: now - MIN - 10_000 }
    ],
    queued: [
      { number: 44, title: 'Письмо о доставке', url: `${URL}44`, createdAt: 4, next: true, waits: [] },
      { number: 45, title: 'Скидка по промокоду', url: `${URL}45`, createdAt: 5, next: false, waits: ['#44'] }
    ],
    merged: [
      { number: 38, title: 'Кнопка «Повторить заказ»', url: `${URL}38`, createdAt: 0, mergedAt: new Date(2026, 11, 12, 9, 40).getTime() },
      { number: 39, title: 'Поиск по артикулу', url: `${URL}39`, createdAt: 0, mergedAt: new Date(2026, 11, 12, 11, 15).getTime() }
    ],
    ...over
  }
}

/** A stand-in worker: the projects, the state of the project (it changes after a save), the answers of save, check and
 *  the queue. */
function worker(
  first: ProjectState,
  options: {
    saved?: ProjectState
    save?: SaveAnswer
    check?: CheckState['state']
    queue?: QueueAnswer | (() => QueueAnswer)
    plan?: MovePlan | (() => MovePlan)
    move?: MoveAnswer
    moved?: ProjectState
    rule?: RulePlan | (() => RulePlan)
    ruleChange?: RuleAnswer | ((input: { projectId: string; action: RuleAction }) => RuleAnswer)
  } = {}
) {
  const calls: { name: string; input: unknown }[] = []
  let state = first
  const requests: MockRequests = {
    'queue.movePlan': (input) => {
      calls.push({ name: 'queue.movePlan', input })
      const p = options.plan ?? movePlan()
      return typeof p === 'function' ? p() : p
    },
    'queue.move': (input) => {
      calls.push({ name: 'queue.move', input })
      const answer = options.move ?? { ok: true, commit: '9f8e7d6c5b4a3210', pushed: true, automation: 'disabled', rule: 'removed', setup: 'add' }
      if (answer.ok && options.moved) state = options.moved
      return answer
    },
    'queue.rulePlan': (input) => {
      calls.push({ name: 'queue.rulePlan', input })
      const r = options.rule ?? rulePlan()
      return typeof r === 'function' ? r() : r
    },
    'queue.ruleChange': (input) => {
      calls.push({ name: 'queue.ruleChange', input })
      const r = options.ruleChange ?? { ok: true, action: input.action, commit: '0a1b2c3d4e5f6071', base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] }
      return typeof r === 'function' ? r(input) : r
    },
    'queue.projects': () => ({
      projects: [
        { ...PROJECT, connected: state.status !== 'none' },
        { id: 'p2', name: 'blog', path: '/work/blog', connected: false }
      ],
      current: 'p1'
    }),
    'queue.list': (input) => {
      calls.push({ name: 'queue.list', input })
      const q = options.queue ?? { ok: true, queue: view() }
      return typeof q === 'function' ? q() : q
    },
    'queue.setEnabled': (input) => {
      calls.push({ name: 'queue.setEnabled', input })
      return { enabled: input.enabled }
    },
    'queue.project': (input) => {
      calls.push({ name: 'queue.project', input })
      return state
    },
    'queue.checkState': () => null,
    'queue.check': (input) => {
      calls.push({ name: 'queue.check', input })
      return { projectId: input.projectId, command: input.command, state: options.check ?? 'running', startedAt: 1 }
    },
    'queue.save': (input) => {
      calls.push({ name: 'queue.save', input })
      const answer = options.save ?? { ok: true, commit: 'abcdef1234567890', pushed: true, labelsCreated: ['agent:blocked'] }
      if (answer.ok && options.saved) state = options.saved
      return answer
    }
  }
  return { calls, requests }
}

const button = (text: string | RegExp) => ({ type: 'Button', text })

/** What «Перевести на плагин» will do for my-shop (invented): the automation on, the kit's rule out of both files, the
 *  setup into orca.yaml. */
const movePlan = (over: Partial<MovePlan> = {}): MovePlan => ({
  projectId: 'p1',
  moved: false,
  blocked: null,
  automation: { name: 'my-shop: очередь агентов', found: true, enabled: true },
  entryRule: 'files',
  kitRule: ['CLAUDE.md', 'AGENTS.md'],
  setup: { kind: 'add', command: 'make setup' },
  record: null,
  pending: false,
  ...over
})

/** The rule in the files of my-shop (invented): by default the short block of an earlier version in both files. */
const rulePlan = (over: Partial<RulePlan> = {}): RulePlan => ({
  projectId: 'p1',
  base: 'master',
  entryRule: 'files',
  blocks: [
    { file: 'CLAUDE.md', kind: 'short' },
    { file: 'AGENTS.md', kind: 'short' }
  ],
  kit: false,
  broken: null,
  record: null,
  ...over
})

test('Orca has no git project: the panel says that no project is connected, in Russian by default', async () => {
  panel = await mount(panelModule, { host: mockHost({ requests: { 'queue.projects': { projects: [], current: null } } }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'EmptyState "Проект не подключён"'])
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
  assert.deepEqual(panel.refusals, [])
})

test('a project without a config: the form «Проект ещё не подключён» with what the plugin found (screen A1)', async () => {
  const { requests } = worker(found())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'Callout accent "Проект ещё не подключён"'])
  assert.equal(panel.valueOf({ type: 'Select', label: 'Проект' }), 'p1')
  assert.ok(panel.find({ type: 'Callout', text: /Я посмотрел репозиторий и заполнил всё, что нашёл/ }))
  assert.equal(panel.valueOf({ type: 'Input', label: 'Базовая ветка' }), 'master')
  assert.ok(panel.find({ type: 'Badge', text: '✓ из git' }))
  assert.equal(panel.valueOf({ type: 'Input', label: 'Полные тесты' }), 'make test')
  assert.ok(panel.find({ type: 'Badge', text: '✓ нашёл в Makefile' }))
  assert.ok(panel.find({ type: 'Link', text: 'Проверить запуском' }))
  // The groups «Агенты» and «Задачи»: agent › model › effort for the tasks and for the review, «по умолчанию» first.
  for (const group of ['АГЕНТЫ', 'ЗАДАЧИ']) assert.ok(panel.find({ type: 'Text', text: group }), group)
  assert.deepEqual(
    [pick(DOES, 'агент'), pick(DOES, 'модель'), pick(DOES, 'effort'), pick(REVIEWS, 'агент'), pick(REVIEWS, 'модель'), pick(REVIEWS, 'effort')].map((q) => panel?.valueOf(q)),
    ['claude', '(default)', '(default)', 'codex', '(default)', '(default)']
  )
  assert.ok(panel.find({ type: 'Text', text: '«по умолчанию» — как в настройках самого агента (так работает сейчас).' }))
  // A new project says whether each agent is on this computer.
  assert.equal(panel.findAll({ type: 'Badge', text: 'установлен в Orca' }).length, 2)
  assert.equal(panel.valueOf({ type: 'RadioGroup', label: 'Задач одновременно' }), 'none')
  assert.deepEqual(
    (panel.find({ type: 'RadioGroup', label: 'Задач одновременно' })?.props.options as { label: string }[]).map((o) => o.label),
    ['1', '2', '3', 'без ограничения']
  )
  // «Дополнительно» is folded: its fields show once it is opened — after the merge, the data rule, the workspace setup
  // in one row. No language of the texts in GitHub.
  assert.ok(panel.find({ type: 'Collapsible', label: 'Дополнительно', text: /после слияния · чего нельзя писать в задачах · подготовка рабочего места/ }))
  assert.equal(panel.find({ type: 'Textarea', label: 'После слияния' }), null)
  assert.equal(panel.find({ type: 'Field', label: 'Подготовка рабочего места' }), null)
  await panel.toggle({ type: 'Collapsible', label: 'Дополнительно' })
  assert.ok(panel.find({ type: 'Textarea', label: 'После слияния' }))
  assert.equal(panel.valueOf({ type: 'Textarea', label: 'Чего нельзя писать в задачах' }), DATA_RULE_TEMPLATE)
  assert.ok(panel.find({ type: 'Field', label: 'Подготовка рабочего места', text: /скрипт setup из orca\.yaml:/ }))
  assert.ok(panel.find({ type: 'Code', text: 'npm ci' }))
  assert.ok(panel.find({ type: 'Badge', text: '✓ Orca' }))
  assert.equal(panel.find({ type: 'RadioGroup', label: 'Язык текстов в GitHub' }), null)
  assert.equal(panel.find({ text: /Язык текстов/ }), null)
  const connect = panel.find(button('Подключить проект'))
  assert.ok(connect && !connect.disabled)
  assert.ok(panel.find({ type: 'Text', text: 'Сохранится в .agent-queue/config.json и уйдёт коммитом в master.' }))
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
  assert.deepEqual(panel.refusals, [])
})

test('«Подключить проект» sends the values of the form as edited; then the panel shows the project connected', async () => {
  const connected = found({ status: 'plugin', sources: { baseBranch: 'config', testsFull: 'config' } })
  const { calls, requests } = worker(found(), { saved: connected })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.type({ type: 'Input', label: 'Полные тесты' }, 'make check', { replace: true })
  await panel.select(pick(DOES, 'агент'), 'codex')
  await panel.select({ type: 'RadioGroup', label: 'Задач одновременно' }, '2')
  await panel.toggle({ type: 'Collapsible', label: 'Дополнительно' })
  await panel.type({ type: 'Textarea', label: 'После слияния' }, 'make migrate')
  await panel.press(button('Подключить проект'))
  const expected: FormValues = {
    ...found().values,
    testsFull: 'make check',
    agent: 'codex',
    maxInProgress: 2,
    afterMerge: 'make migrate'
  }
  assert.deepEqual(
    calls.filter((c) => c.name === 'queue.save').map((c) => c.input),
    [{ projectId: 'p1', before: null, values: expected }]
  )
  // Connected: the panel shows the project's queue (screen A2) and the switch of the plugin's queue.
  assert.deepEqual(panel.summary(), [
    'Heading "Agent Queue"',
    'Callout success "Подключено: коммит abcdef1 в master · новые задачи — Codex"',
    'Tabs "Какие задачи показать": "Все" selected',
    'Text warning "●"'
  ])
  assert.ok(panel.find({ type: 'Callout', text: /Созданы метки в GitHub: agent:blocked\./ }))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.list').map((c) => c.input), [{ projectId: 'p1' }])
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь включена' }), true)
  assert.ok(panel.find(button('Настройки очереди')))
})

test('the test command not found: the field says so and «Подключить» is unavailable until it is typed', async () => {
  const { requests } = worker(found({ values: { ...found().values, testsFull: '' }, sources: { baseBranch: 'git', testsFull: 'none' } }))
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(panel.find(button('Подключить проект'))?.disabled)
  assert.ok(panel.find({ type: 'Field', label: 'Полные тесты', text: /Команда тестов не найдена/ }))
  assert.equal(panel.find({ type: 'Link', text: 'Проверить запуском' }), null)
  assert.ok(panel.find({ type: 'Badge', text: 'не нашёл' }))
  await panel.type({ type: 'Input', label: 'Полные тесты' }, 'pytest')
  assert.equal(panel.find(button('Подключить проект'))?.disabled, false)
  assert.ok(panel.find({ type: 'Link', text: 'Проверить запуском' }))
})

test('no gh, or gh not logged in: the panel says what to do, «Подключить» is unavailable', async () => {
  let { requests } = worker(found({ gh: { ok: false, problem: 'missing', detail: '' } }))
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(panel.find({ type: 'Callout', label: 'Нет gh', text: /Поставьте GitHub CLI.*gh auth login/ }))
  assert.ok(panel.find(button('Подключить проект'))?.disabled)
  await panel.unmount()
  ;({ requests } = worker(found({ gh: { ok: false, problem: 'auth', detail: 'not logged in' } })))
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(panel.find({ type: 'Callout', label: 'gh не вошёл в GitHub', text: /Выполните gh auth login/ }))
  assert.ok(panel.find(button('Подключить проект'))?.disabled)
})

test('«Проверить запуском» runs the command now in the field; the panel shows how it ended', async () => {
  const { calls, requests } = worker(found())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.type({ type: 'Input', label: 'Полные тесты' }, 'make test-all', { replace: true })
  await panel.press({ type: 'Link', text: 'Проверить запуском' })
  assert.deepEqual(
    calls.filter((c) => c.name === 'queue.check').map((c) => c.input),
    [{ projectId: 'p1', command: 'make test-all' }]
  )
  assert.ok(panel.find({ type: 'Spinner', label: 'Идёт проверка…' }))
  const end = { projectId: 'p1', command: 'make test-all', state: 'passed' as const, startedAt: 1, endedAt: 2 }
  await panel.post('queue.check.changed', end)
  assert.ok(panel.find({ type: 'Badge', text: 'Прошла' }))
  await panel.post('queue.check.changed', { ...end, state: 'failed' })
  assert.ok(panel.find({ type: 'Badge', text: 'Не прошла' }))
  // A run of another project is not this form's.
  await panel.post('queue.check.changed', { ...end, projectId: 'p2', state: 'passed' })
  assert.ok(panel.find({ type: 'Badge', text: 'Не прошла' }))
  // The command changed after the run: the status names the command it ran.
  await panel.type({ type: 'Input', label: 'Полные тесты' }, ' -j4')
  assert.ok(panel.find({ type: 'Badge', text: 'Не прошла · команда: make test-all' }))
})

test('a save that stopped: the panel says why and what to do', async () => {
  const { requests } = worker(found(), { save: { ok: false, error: { code: 'not-on-base', branch: 'feature', base: 'master' } } })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press(button('Подключить проект'))
  assert.ok(
    panel.find({ type: 'Callout', label: 'Не сохранено', text: /Основная копия на ветке feature, а нужна master: переключите её на master/ })
  )
  assert.ok(panel.find(button('Подключить проект')))
})

test('the worker does not answer «Подключить» in time: the panel says so; nothing is shown as saved', async () => {
  const { requests } = worker(found())
  requests['queue.save'] = () => {
    throw hostError('timeout', 'the request timed out')
  }
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press(button('Подключить проект'))
  assert.ok(panel.find({ type: 'Callout', label: 'Не сохранено', text: /Работник плагина не ответил: timeout/ }))
  assert.equal(panel.find(button('Подключить проект'))?.disabled, false)
})

test('a project of the kit: «Проект на ките» over its queue, no switch; «Настройки очереди» opens the same form with its values and saves it', async () => {
  const before = kit()
  const { calls, requests } = worker(before, { saved: kit(), queue: { ok: true, queue: view({ kit: true }) } })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.deepEqual(panel.summary(), [
    'Heading "Agent Queue"',
    'Callout neutral "Проект на ките"',
    'Tabs "Какие задачи показать": "Все" selected',
    'Text warning "●"'
  ])
  assert.ok(panel.find({ type: 'Link', text: '#41 Тёмная тема в кабинете' }))
  // The kit takes the tasks of its project: the plugin's switch is not for it.
  assert.equal(panel.find({ type: 'Switch' }), null)
  await panel.press(button('Настройки очереди'))
  assert.equal(panel.valueOf({ type: 'Input', label: 'Полные тесты' }), 'tests/full.sh')
  // A connected project's values are its config's: no «из config.json», no «установлен в Orca» of an agent that is.
  assert.equal(panel.find({ type: 'Badge', text: '✓ из config.json' }), null)
  assert.equal(panel.find({ type: 'Badge', text: 'установлен в Orca' }), null)
  await panel.toggle({ type: 'Collapsible', label: 'Дополнительно' })
  assert.ok(panel.find({ type: 'Field', label: 'Подготовка рабочего места', text: /worktree_setup из config\.json:/ }))
  assert.ok(panel.find({ type: 'Code', text: 'make setup' }))
  assert.equal(panel.valueOf({ type: 'Textarea', label: 'После слияния' }), 'make migrate')
  assert.ok(panel.find({ type: 'Code', text: /composer install/ }))
  assert.equal(panel.find(button('Подключить проект')), null)
  await panel.select({ type: 'RadioGroup', label: 'Задач одновременно' }, '3')
  await panel.press(button('Сохранить'))
  assert.deepEqual(
    calls.filter((c) => c.name === 'queue.save').map((c) => c.input),
    [{ projectId: 'p1', before: before.values, values: { ...before.values, maxInProgress: 3 } }]
  )
  assert.ok(panel.find({ type: 'Callout', label: 'Сохранено: коммит abcdef1 в master · новые задачи — Claude' }))
  assert.ok(panel.find(button('Настройки очереди')))
})

test('a project of the kit: «Перевести на плагин» with what it will do; the press moves it and the panel shows it on the plugin', async () => {
  const { calls, requests } = worker(kit(), { queue: { ok: true, queue: view({ kit: true }) }, moved: plugged() })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  const shown = textsOf(panel, 'Text')
  for (const line of [
    'Автоматизация «my-shop: очередь агентов» на этом компьютере выключится — Orca спросит разрешение.',
    'Правило кита уйдёт из CLAUDE.md и AGENTS.md, вместо него ничего не встанет: правило очереди Claude берёт у плагина.',
    'Подготовка worktree кита станет скриптом setup в orca.yaml:',
    'Один коммит в master: признак перевода, правило и orca.yaml. Кит на всех компьютерах перестаёт брать задачи проекта, открытые задачи доводит плагин.'
  ])
    assert.ok(shown.includes(line), `${line} in ${JSON.stringify(shown)}`)
  assert.ok(!shown.some((l) => /короткий блок/.test(l ?? '')), JSON.stringify(shown))
  assert.ok(panel.find({ type: 'Code', text: 'make setup' }))
  assert.equal(panel.find(button('Перевести на плагин'))?.disabled, false)
  await panel.press(button('Перевести на плагин'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.move').map((c) => c.input), [{ projectId: 'p1', setup: null }])
  // The project is the plugin's now: the outcome, no «Проект на ките», the switch of its queue.
  assert.ok(panel.find({ type: 'Callout', label: 'Проект переведён на плагин: коммит 9f8e7d6 в master.' }))
  assert.equal(panel.find({ type: 'Callout', label: 'Проект на ките' }), null)
  assert.ok(panel.find({ type: 'Switch' }))
})

test('a Boost project without the kit\'s automation and setup: the guideline in the line of the rule; nothing blocks the move', async () => {
  const plan = movePlan({
    entryRule: 'boost',
    kitRule: ['.ai/guidelines/agent-queue.md', 'CLAUDE.md', 'AGENTS.md'],
    setup: { kind: 'none' },
    automation: { name: 'my-shop: очередь агентов', found: false, enabled: false }
  })
  panel = await mount(panelModule, { host: mockHost({ requests: worker(kit(), { queue: { ok: true, queue: view({ kit: true }) }, plan }).requests }) })
  const shown = textsOf(panel, 'Text')
  for (const line of [
    'Автоматизации «my-shop: очередь агентов» на этом компьютере нет — выключать нечего.',
    'Правило кита уйдёт из .ai/guidelines/agent-queue.md, CLAUDE.md и AGENTS.md, вместо него ничего не встанет: правило очереди Claude берёт у плагина.',
    'У кита нет подготовки worktree — orca.yaml не меняется.'
  ])
    assert.ok(shown.includes(line), `${line} in ${JSON.stringify(shown)}`)
  assert.equal(panel.find(button('Перевести на плагин'))?.disabled, false)
  assert.ok(!shown.some((l) => /MVP|тег|подключался|файловое правило/.test(l ?? '')), JSON.stringify(shown))
})

test('no kit\'s rule in the files of the project: the plan has no line about the rule; the rule only in one file — that file', async () => {
  const none = worker(kit(), { queue: { ok: true, queue: view({ kit: true }) }, plan: movePlan({ kitRule: [] }) })
  panel = await mount(panelModule, { host: mockHost({ requests: none.requests }) })
  const shown = textsOf(panel, 'Text')
  assert.ok(!shown.some((l) => /Правило кита|короткий блок/.test(l ?? '')), JSON.stringify(shown))
  assert.ok(shown.includes('Подготовка worktree кита станет скриптом setup в orca.yaml:'), JSON.stringify(shown))
  assert.equal(panel.find(button('Перевести на плагин'))?.disabled, false)
  panel.unmount()
  const one = worker(kit(), { queue: { ok: true, queue: view({ kit: true }) }, plan: movePlan({ kitRule: ['CLAUDE.md'] }) })
  panel = await mount(panelModule, { host: mockHost({ requests: one.requests }) })
  assert.ok(textsOf(panel, 'Text').includes('Правило кита уйдёт из CLAUDE.md, вместо него ничего не встанет: правило очереди Claude берёт у плагина.'))
})

test('orca.yaml with another setup: «Перевести на плагин» waits for the owner\'s choice and sends it', async () => {
  const { calls, requests } = worker(kit(), {
    queue: { ok: true, queue: view({ kit: true }) },
    plan: movePlan({ setup: { kind: 'conflict', kit: 'make setup', orca: 'npm ci' } }),
    moved: plugged()
  })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  const choice = panel.find({ type: 'RadioGroup', label: 'Подготовка рабочего места: в orca.yaml не та, что у кита — выберите' })
  assert.deepEqual((choice?.props.options as { label: string; description: string }[]).map((o) => [o.label, o.description]), [
    ['Оставить из orca.yaml', 'npm ci'],
    ['Взять из кита', 'make setup']
  ])
  assert.ok(panel.find(button('Перевести на плагин'))?.disabled)
  await panel.select({ type: 'RadioGroup', label: 'Подготовка рабочего места: в orca.yaml не та, что у кита — выберите' }, 'kit')
  await panel.press(button('Перевести на плагин'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.move').map((c) => c.input), [{ projectId: 'p1', setup: 'kit' }])
})

test('a move that stopped: why, and «Продолжить перевод»; a project of the plugin with a move not finished here: «Довести перевод»', async () => {
  const stopped: MoveAnswer = { ok: false, error: { code: 'automation', reason: 'cancelled' }, stage: 'automation' }
  const { calls, requests } = worker(kit(), { queue: { ok: true, queue: view({ kit: true }) }, move: stopped })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press(button('Перевести на плагин'))
  assert.ok(panel.find({ type: 'Callout', label: 'Перевод остановился' }))
  assert.ok(panel.find({ type: 'Text', text: 'Выключение автоматизации кита не разрешено: перевод не начат. Нажмите ещё раз и разрешите.' }))
  await panel.press(button('Продолжить перевод'))
  assert.equal(calls.filter((c) => c.name === 'queue.move').length, 2)
  panel.unmount()
  const pending = movePlan({
    moved: true,
    pending: true,
    record: { startedAt: 1, stage: 'push', commit: 'abc', pushedAt: null, error: { code: 'push', detail: 'rejected' } }
  })
  const plugin = worker(plugged(), { plan: pending })
  panel = await mount(panelModule, { host: mockHost({ requests: plugin.requests }) })
  assert.ok(panel.find({ type: 'Callout', label: 'Перевод с кита не доведён' }))
  const shown = textsOf(panel, 'Text')
  for (const line of ['Перевод на этом компьютере остановился на шаге «отправка коммита в origin».', 'Автоматизация кита «my-shop: очередь агентов» на этом компьютере ещё включена.'])
    assert.ok(shown.includes(line), `${line} in ${JSON.stringify(shown)}`)
  await panel.press(button('Довести перевод'))
  assert.deepEqual(plugin.calls.filter((c) => c.name === 'queue.move').map((c) => c.input), [{ projectId: 'p1', setup: null }])
})

test('«Перевести на плагин» in English', async () => {
  const { requests } = worker(kit(), { queue: { ok: true, queue: view({ kit: true }) } })
  panel = await mount(panelModule, { host: mockHost({ requests, settings: { language: 'en' } }) })
  assert.ok(panel.find({ type: 'Callout', label: 'A project of the kit' }))
  assert.ok(panel.find(button('Move to the plugin')))
  assert.ok(textsOf(panel, 'Text').includes("The kit's rule leaves CLAUDE.md and AGENTS.md, and nothing takes its place: Claude takes the rule of the queue from the plugin."))
})

test('«Отмена» closes the form of a connected project without saving', async () => {
  const { calls, requests } = worker(kit())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press(button('Настройки очереди'))
  await panel.type({ type: 'Input', label: 'Базовая ветка' }, 'main', { replace: true })
  await panel.press(button('Отмена'))
  assert.equal(calls.filter((c) => c.name === 'queue.save').length, 0)
  await panel.press(button('Настройки очереди'))
  assert.equal(panel.valueOf({ type: 'Input', label: 'Базовая ветка' }), 'master')
})

test('another project picked: the form of that project', async () => {
  const { calls, requests } = worker(found())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.select({ type: 'Select', label: 'Проект' }, 'p2')
  assert.deepEqual(calls.filter((c) => c.name === 'queue.project').map((c) => c.input), [{ projectId: 'p1' }, { projectId: 'p2' }])
  assert.deepEqual(panel.persisted.plugin['picked-project'], 'p2')
})

test('the worker does not answer: the panel says so, with «Обновить»', async () => {
  const host = mockHost({
    requests: {
      'queue.projects': () => {
        throw hostError('timeout', 'no answer')
      }
    }
  })
  panel = await mount(panelModule, { host })
  assert.ok(panel.find({ type: 'Callout', label: 'Панель не прочитала проект', text: /timeout/ }))
  assert.ok(panel.find(button('Обновить')))
})

// --- the queue (screen A2) -------------------------------------------------------------------------------------------

const plugged = (over: Partial<ProjectState> = {}) => found({ status: 'plugin', sources: { baseBranch: 'config', testsFull: 'config' }, ...over })
const textsOf = (p: TestPanel, type: string) => p.findAll({ type }).map((e) => (type === 'Tab' ? e.label : e.text))

test('a connected project: its queue by the groups of screen A2, with the step and time of a task in progress', async () => {
  const { requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'Tabs "Какие задачи показать": "Все" selected', 'Text warning "●"'])
  assert.deepEqual(textsOf(panel, 'Tab'), ['Все', 'Ждут 1', 'В работе 2', 'Очередь 2'])
  const shown = panel.findAll({ type: 'Text' }).map((e) => e.text)
  for (const line of ['ЖДЁТ ТЕБЯ', 'В РАБОТЕ', 'ОЧЕРЕДЬ', 'ВЛИТО СЕГОДНЯ'])
    assert.ok(shown.some((t) => t.toUpperCase() === line), `${line} in ${JSON.stringify(shown)}`)
  assert.deepEqual(textsOf(panel, 'Link'), [
    '#43 Фильтр по дате',
    '#41 Тёмная тема в кабинете',
    '#42 Экспорт заказов в CSV',
    '#44 Письмо о доставке',
    '#45 Скидка по промокоду',
    '#38 Кнопка «Повторить заказ»',
    '#39 Поиск по артикулу'
  ])
  assert.equal(panel.find({ type: 'Link', text: '#43 Фильтр по дате' })?.props.href, 'https://github.com/acme/my-shop/issues/43')
  for (const line of [
    'агент спрашивает · 5 мин',
    'Claude · тесты на коммите · 14 мин',
    'Claude · пишет код · 1 мин',
    'следующая',
    'ждёт #44',
    'PR влит · 09:40',
    'PR влит · 11:15'
  ])
    assert.ok(panel.find({ type: 'Text', text: line }), `${line} in ${JSON.stringify(shown)}`)
  assert.deepEqual(textsOf(panel, 'Badge'), ['этот компьютер', 'ответить'])
  // The bar of a task in progress: the share of the six steps passed before its own.
  assert.deepEqual(
    panel.findAll({ type: 'Progress' }).map((e) => [e.label, e.props.value]),
    [
      ['шаг 4 из 6', 50],
      ['шаг 3 из 6', 33]
    ]
  )
  assert.ok(panel.find({ type: 'Text', text: /^Обновлено в \d\d:\d\d$/ }))
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
  assert.deepEqual(panel.refusals, [])
})

test('the filter: «Ждут», «В работе», «Очередь» show only their group', async () => {
  const { requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.select({ type: 'Tabs' }, 'waiting')
  assert.deepEqual(textsOf(panel, 'Link'), ['#43 Фильтр по дате'])
  await panel.select({ type: 'Tabs' }, 'working')
  assert.deepEqual(textsOf(panel, 'Link'), ['#41 Тёмная тема в кабинете', '#42 Экспорт заказов в CSV'])
  await panel.select({ type: 'Tabs' }, 'queued')
  assert.deepEqual(textsOf(panel, 'Link'), ['#44 Письмо о доставке', '#45 Скидка по промокоду'])
  await panel.select({ type: 'Tabs' }, 'all')
  assert.equal(textsOf(panel, 'Link').length, 7)
})

test('the project picker on top: the projects with .agent-queue/config.json, the others marked «не подключён»', async () => {
  const { requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  const picker = panel.find({ type: 'Select', label: 'Проект' })
  assert.deepEqual(picker?.props.options, [
    { value: 'p1', label: 'my-shop' },
    { value: 'p2', label: 'blog · не подключён' }
  ])
  assert.equal(panel.valueOf({ type: 'Select', label: 'Проект' }), 'p1')
})

test('the switch «очередь включена» goes to the worker for this project; the panel shows what it kept', async () => {
  const { calls, requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь включена' }), true)
  await panel.toggle({ type: 'Switch', label: 'очередь включена' })
  assert.deepEqual(calls.filter((c) => c.name === 'queue.setEnabled').map((c) => c.input), [{ projectId: 'p1', enabled: false }])
  // Switched off, it says so (task #108).
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь выключена' }), false)
  await panel.toggle({ type: 'Switch', label: 'очередь выключена' })
  assert.deepEqual(calls.filter((c) => c.name === 'queue.setEnabled').map((c) => c.input).slice(-1), [{ projectId: 'p1', enabled: true }])
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь включена' }), true)
})

test('a queue switched off on this computer opens with the switch off; a switch the worker refuses goes back', async () => {
  const { requests } = worker(plugged(), { queue: { ok: true, queue: view({ enabled: false }) } })
  requests['queue.setEnabled'] = () => {
    throw hostError('timeout', 'no answer')
  }
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь выключена' }), false)
  await panel.toggle({ type: 'Switch', label: 'очередь выключена' })
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь выключена' }), false)
})

test('«новая»: a task that was not in the list the panel showed the time before', async () => {
  const { requests } = worker(plugged())
  // The previous opening showed every task but #42.
  const host = mockHost({ requests, storage: { 'seen:p1': [43, 41, 44, 45, 38, 39] } })
  panel = await mount(panelModule, { host })
  assert.deepEqual(textsOf(panel, 'Badge'), ['этот компьютер', 'ответить', 'новая'])
  // Its row stands out: the accent border of screen A2.
  assert.deepEqual(
    panel.findAll({ type: 'Box' }).filter((b) => b.props.border === 'accent').map((b) => b.text.split(' ').slice(0, 2).join(' ')),
    ['● #42']
  )
  // What it shows now is kept for the next opening.
  assert.deepEqual(panel.persisted.storage['seen:p1'], [43, 41, 42, 44, 45, 38, 39])
})

test('the first opening marks nothing «новая»; a task the worker brings while the panel is open is', async () => {
  const { requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.deepEqual(textsOf(panel, 'Badge'), ['этот компьютер', 'ответить'])
  const next = view()
  next.queued = [...next.queued, { number: 46, title: 'Отчёт по складу', url: `${URL}46`, createdAt: 6, next: false, waits: [] }]
  await panel.post('queue.list.changed', { projectId: 'p1', answer: { ok: true, queue: next } })
  assert.deepEqual(textsOf(panel, 'Badge'), ['этот компьютер', 'ответить', 'новая'])
  assert.deepEqual(textsOf(panel, 'Tab'), ['Все', 'Ждут 1', 'В работе 2', 'Очередь 3'])
  // Another project's queue does not change this one.
  await panel.post('queue.list.changed', { projectId: 'p2', answer: { ok: true, queue: view({ projectId: 'p2', queued: [] }) } })
  assert.deepEqual(textsOf(panel, 'Tab'), ['Все', 'Ждут 1', 'В работе 2', 'Очередь 3'])
})

test('an empty queue: «Задач нет» with what to do', async () => {
  const { requests } = worker(plugged(), { queue: { ok: true, queue: view({ waiting: [], working: [], queued: [], merged: [] }) } })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(panel.find({ type: 'EmptyState', label: 'Задач нет' }))
  assert.deepEqual(textsOf(panel, 'Tab'), ['Все', 'Ждут 0', 'В работе 0', 'Очередь 0'])
})

test('gh not logged in: the panel says why the queue is not read and what to do; «Обновить» asks again', async () => {
  let answer: QueueAnswer = { ok: false, error: { code: 'gh-auth', detail: '' }, queue: null }
  const { calls, requests } = worker(plugged(), { queue: () => answer })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(panel.find({ type: 'Callout', label: 'Очередь не прочитана', text: /gh auth login/ }))
  answer = { ok: true, queue: view() }
  await panel.press(button('Обновить'))
  assert.equal(calls.filter((c) => c.name === 'queue.list').length, 2)
  assert.equal(textsOf(panel, 'Link').length, 7)
})

test('a read that failed after a good one: the last list stays, with when it was read and why it is old', async () => {
  const { requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.post('queue.list.changed', {
    projectId: 'p1',
    answer: { ok: false, error: { code: 'gh', detail: 'HTTP 502' }, queue: view() }
  })
  assert.equal(textsOf(panel, 'Link').length, 7)
  assert.ok(panel.find({ type: 'Text', text: /HTTP 502/ }))
})

// --- the language ---------------------------------------------------------------------------------------------------

test('the setting «English» gives the English panel and form', async () => {
  const { requests } = worker(found())
  panel = await mount(panelModule, { host: mockHost({ settings: { language: 'en' }, requests }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'Callout accent "The project is not connected yet"'])
  assert.ok(panel.find(button('Connect the project')))
  assert.ok(panel.find({ type: 'Text', text: 'Saved to .agent-queue/config.json and committed to master.' }))
  assert.ok(panel.find({ type: 'Badge', text: '✓ found in Makefile' }))
})

test('the setting «English»: the queue in English', async () => {
  const { requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests, settings: { language: 'en' } }) })
  assert.deepEqual(textsOf(panel, 'Tab'), ['All', 'Waiting 1', 'Working 2', 'Queued 2'])
  for (const line of ['the agent asks · 5 min', 'Claude · tests on the commit · 14 min', 'next', 'waits for #44', 'PR merged · 09:40'])
    assert.ok(panel.find({ type: 'Text', text: line }), line)
  assert.deepEqual(textsOf(panel, 'Badge'), ['this computer', 'answer'])
  assert.equal(panel.valueOf({ type: 'Switch', label: 'queue on' }), true)
})

test('a change of the setting in Settings switches the open panel', async () => {
  const host = mockHost({ settings: { language: 'ru' }, requests: { 'queue.projects': { projects: [], current: null } } })
  panel = await mount(panelModule, { host })
  assert.ok(panel.find({ type: 'EmptyState', label: 'Проект не подключён' }))
  await settings.set('language', 'en')
  await panel.settled()
  assert.ok(panel.find({ type: 'EmptyState', label: 'Project not connected' }))
  await settings.set('language', 'ru')
  await panel.settled()
  assert.ok(panel.find({ type: 'EmptyState', label: 'Проект не подключён' }))
  assert.deepEqual(panel.refusals, [])
})

test('an unknown value of the setting is the default language, never an empty panel', async () => {
  const host = mockHost({ settings: { language: 'de' }, requests: { 'queue.projects': { projects: [], current: null } } })
  panel = await mount(panelModule, { host })
  assert.ok(panel.find({ type: 'EmptyState', label: 'Проект не подключён' }))
})

test('settings Orca does not answer: the panel still shows, in the default language', async () => {
  const host = mockHost({
    requests: { 'queue.projects': { projects: [], current: null } },
    results: {
      'settings.get': () => {
        throw hostError('unavailable', 'no settings')
      }
    }
  })
  panel = await mount(panelModule, { host })
  assert.ok(panel.find({ type: 'EmptyState', label: 'Проект не подключён' }))
  assert.deepEqual(panel.errors, [])
})

/** A stand-in worker that knows no git project of Orca. */
const NONE: MockRequests = { 'queue.projects': { projects: [], current: null } }

/** The state the worker keeps when its MCP server did not start and the rule went into a project as a file. */
const FAILED = {
  server: { state: 'failed', url: 'http://127.0.0.1:28647/mcp', reason: 'port 28647 of 127.0.0.1 is in use by another program', at: 1 }
}

test('a working MCP server: no warning above «Проект не подключён»', async () => {
  panel = await mount(panelModule, { host: mockHost({ requests: NONE, storage: { mcp: { server: { state: 'running', url: 'http://127.0.0.1:28647/mcp', at: 1 } } } }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'EmptyState "Проект не подключён"'])
})

test('the server did not start: the panel warns with the reason, and shows no copy of the rule in any project', async () => {
  panel = await mount(panelModule, { host: mockHost({ requests: NONE, storage: { mcp: FAILED } }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'Callout warning "MCP-сервер agent-queue не запустился"', 'EmptyState "Проект не подключён"'])
  assert.ok(panel.find({ text: /port 28647 of 127\.0\.0\.1 is in use/ }))
  assert.equal(panel.find({ text: /файлом|CLAUDE\.md/ }), null)
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
})

test('a state written by an earlier version (its list of the rule as a file): only the server counts, in English too', async () => {
  const state: JsonValue = {
    server: { state: 'running', url: 'http://127.0.0.1:28647/mcp', at: 1 },
    fallbacks: [{ project: '/home/someone/shop', name: 'shop', kind: 'connect', at: 2, files: ['CLAUDE.md'] }],
    connected: [{ project: '/home/someone/shop', at: 3 }]
  }
  panel = await mount(panelModule, { host: mockHost({ requests: NONE, settings: { language: 'en' }, storage: { mcp: state } }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'EmptyState "Project not connected"'])
  panel.unmount()
  panel = await mount(panelModule, { host: mockHost({ requests: NONE, settings: { language: 'en' }, storage: { mcp: { ...FAILED, fallbacks: state.fallbacks } } }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'Callout warning "The MCP server agent-queue did not start"', 'EmptyState "Project not connected"'])
})

test('the warning appears in an open panel as soon as the worker records it', async () => {
  const host = mockHost({ requests: NONE })
  panel = await mount(panelModule, { host })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'EmptyState "Проект не подключён"'])
  await storage.set('mcp', FAILED)
  await panel.settled()
  assert.ok(panel.find({ type: 'Callout', label: 'MCP-сервер agent-queue не запустился' }))
})

// --- the rule over the queue: only a commit of the rule (tasks #94, #106, #122) -------------------------------------

const UPDATED = '5d4c3b2a19087f6e'
const RULE_FIELD = 'Правило очереди в файлах проекта'
const REMOVED = 'c0ffee1234abcd56'
const WRITTEN = 'beef5678dead9012'
const BOTH = ['CLAUDE.md', 'AGENTS.md']
const NO_BLOCK = rulePlan({ blocks: [] })
const OLD_COPY = rulePlan({ blocks: [{ file: 'CLAUDE.md', kind: 'old' }, { file: 'AGENTS.md', kind: 'old' }] })

test('the queue of a project of the plugin: no plaque of the rule, the short block or the old copy in the files alike; the kit\'s project is not even asked', async () => {
  for (const rule of [rulePlan(), OLD_COPY, NO_BLOCK]) {
    const plugin = worker(plugged(), { rule })
    panel = await mount(panelModule, { host: mockHost({ requests: plugin.requests }) })
    assert.equal(panel.find({ type: 'Callout', label: /Правило|Старое правило/ }), null)
    assert.deepEqual([panel.find(button('Обновить правило')), panel.find(button('Записать правило'))], [null, null])
    assert.ok(panel.find({ type: 'Switch' }))
    assert.deepEqual(plugin.calls.filter((c) => c.name === 'queue.rulePlan').map((c) => c.input), [{ projectId: 'p1' }])
    assert.deepEqual(panel.errors, [])
    panel.unmount()
  }
  const ofKit = worker(kit(), { queue: { ok: true, queue: view({ kit: true }) }, rule: OLD_COPY })
  panel = await mount(panelModule, { host: mockHost({ requests: ofKit.requests }) })
  assert.equal(panel.find({ type: 'Callout', label: /Правило|Старое правило/ }), null)
  assert.deepEqual(ofKit.calls.filter((c) => c.name === 'queue.rulePlan'), [])
})

test('a commit of «Обновить правило» or «Записать правило» an earlier version left unpushed: its refusal over the queue; «Повторить» sends it with its action', async () => {
  // A record of 0.3.0 and earlier has no action: an update.
  const cases: [RuleAction | undefined, string, string, RuleAction][] = [
    [undefined, 'Правило не обновлено', 'Правило обновлено: коммит 5d4c3b2 в master', 'update'],
    ['update', 'Правило не обновлено', 'Правило обновлено: коммит 5d4c3b2 в master', 'update'],
    ['write', 'Правило не записано', 'Правило записано: коммит 5d4c3b2 в master', 'write']
  ]
  for (const [action, refused, done, sent] of cases) {
    let pushed = false
    const record = { ...(action ? { action } : {}), stage: 'push' as const, commit: UPDATED, base: 'master', files: BOTH, at: 1, error: { code: 'push' as const, detail: 'network', commit: UPDATED } }
    const { calls, requests } = worker(plugged(), {
      rule: () => (pushed ? rulePlan() : rulePlan({ record })),
      ruleChange: ({ action: pressed }) => {
        pushed = true
        return { ok: true, action: pressed, commit: UPDATED, base: 'master', files: BOTH }
      }
    })
    panel = await mount(panelModule, { host: mockHost({ requests }) })
    assert.equal(panel.summary()[1], `Callout danger "${refused}"`, String(action))
    assert.ok(panel.find({ type: 'Text', text: /^Push не прошёл \(network\): коммит 5d4c3b2/ }))
    await panel.press(button('Повторить'))
    assert.deepEqual(calls.filter((c) => c.name === 'queue.ruleChange').map((c) => c.input), [{ projectId: 'p1', action: sent }])
    assert.equal(panel.summary()[1], `Callout success "${done}"`, String(action))
    assert.equal(panel.find(button('Повторить')), null)
    panel.unmount()
  }
  panel = undefined
})

test('«Повторить» over the queue refused again, or the worker does not answer it: the refusal says why, with «Повторить»', async () => {
  const record = { action: 'update' as const, stage: 'push' as const, commit: UPDATED, base: 'master', files: BOTH, at: 1, error: { code: 'push' as const, detail: 'network', commit: UPDATED } }
  const diverged = worker(plugged(), { rule: rulePlan({ record }), ruleChange: { ok: false, action: 'update', error: { code: 'push-diverged', base: 'master', commit: UPDATED } } })
  panel = await mount(panelModule, { host: mockHost({ requests: diverged.requests }) })
  await panel.press(button('Повторить'))
  assert.equal(panel.summary()[1], 'Callout danger "Правило не обновлено"')
  assert.ok(panel.find({ type: 'Text', text: 'Базовая ветка разошлась с origin: коммит 5d4c3b2 не ложится на origin/master. Сведите master с origin/master руками и нажмите «Повторить».' }))
  await panel.press(button('Повторить'))
  assert.equal(diverged.calls.filter((c) => c.name === 'queue.ruleChange').length, 2)
  panel.unmount()
  const silent = worker(plugged(), { rule: rulePlan({ record }) })
  silent.requests['queue.ruleChange'] = () => {
    throw hostError('timeout', 'no answer in time')
  }
  panel = await mount(panelModule, { host: mockHost({ requests: silent.requests }) })
  await panel.press(button('Повторить'))
  assert.equal(panel.summary()[1], 'Callout danger "Правило не обновлено"')
  assert.ok(panel.find({ type: 'Text', text: /^Работник плагина не ответил/ }))
  assert.ok(panel.find(button('Повторить')))
})

test('a commit of the rule done while no panel showed it (its record, once): «Правило убрано», or «Правило обновлено» / «Правило записано» of an earlier version', async () => {
  const done = (action: RuleAction | undefined, commit: string, base = 'master', files = BOTH) =>
    rulePlan({ record: { ...(action ? { action } : {}), stage: 'done', commit, base, files, at: 1, error: null } })
  panel = await mount(panelModule, { host: mockHost({ requests: worker(plugged(), { rule: done('remove', REMOVED) }).requests }) })
  assert.equal(panel.summary()[1], 'Callout success "Правило убрано: коммит c0ffee1 в master"')
  assert.ok(panel.find({ type: 'Text', text: 'В CLAUDE.md и AGENTS.md блока плагина больше нет.' }))
  panel.unmount()
  const boost = done(undefined, UPDATED, 'main', ['.ai/guidelines/agent-queue.md', 'CLAUDE.md', 'AGENTS.md'])
  panel = await mount(panelModule, { host: mockHost({ requests: worker(plugged(), { rule: boost }).requests, settings: { language: 'en' } }) })
  assert.equal(panel.summary()[1], 'Callout success "Rule updated: commit 5d4c3b2 to main"')
  assert.ok(panel.find({ type: 'Text', text: 'There is the short block in .ai/guidelines/agent-queue.md, CLAUDE.md and AGENTS.md now.' }))
  panel.unmount()
  panel = await mount(panelModule, { host: mockHost({ requests: worker(plugged(), { rule: done('write', WRITTEN) }).requests, settings: { language: 'en' } }) })
  assert.equal(panel.summary()[1], 'Callout success "Rule written: commit beef567 to master"')
})

// --- the field «Правило очереди в файлах проекта» (tasks #106, #122) ------------------------------------------------

/** The form of the project opened with «Дополнительно» unfolded. */
async function openMore(p: TestPanel): Promise<void> {
  await p.press(button('Настройки очереди'))
  await p.toggle({ type: 'Collapsible', label: 'Дополнительно' })
}

test('step 1: a block in the files — the field last in «Дополнительно»: «⚠ CLAUDE.md, AGENTS.md — блок правила плагина», that it is not needed, «Убрать правило»', async () => {
  const { calls, requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press(button('Настройки очереди'))
  // «Дополнительно» folded, its hint names the rule in the files.
  assert.ok(panel.find({ type: 'Collapsible', label: 'Дополнительно', text: /после слияния · чего нельзя писать в задачах · подготовка рабочего места · правило в файлах проекта/ }))
  assert.equal(panel.find({ type: 'Field', label: RULE_FIELD }), null)
  await panel.toggle({ type: 'Collapsible', label: 'Дополнительно' })
  const field = panel.find({ type: 'Field', label: RULE_FIELD })
  assert.ok(field, JSON.stringify(textsOf(panel, 'Field')))
  assert.match(field.text, /⚠\s*CLAUDE\.md, AGENTS\.md — блок правила плагина/)
  assert.equal(panel.find({ type: 'Text', text: '⚠' })?.props.tone, 'warning')
  assert.ok(panel.find({ type: 'Text', text: 'Блок больше не нужен: правило очереди Claude берёт у плагина. Уберите его одним коммитом.' }))
  assert.equal(panel.find(button('Убрать правило'))?.disabled, false)
  assert.equal(panel.find(button('Записать правило')), null)
  assert.ok(!/короткий блок|✓/.test(field.text), field.text)
  // Last in «Дополнительно», after «Подготовка рабочего места».
  assert.deepEqual(panel.findAll({ type: 'Field' }).map((f) => f.label).slice(-2), ['Подготовка рабочего места', RULE_FIELD])
  // The files are read again when the form opens.
  assert.equal(calls.filter((c) => c.name === 'queue.rulePlan').length, 2)
  assert.deepEqual(panel.errors, [])
})

test('step 2: «Убрать правило» shows the confirmation in place of the field — what changes, «Убрать», «Отмена»; «Отмена» commits nothing', async () => {
  const { calls, requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await openMore(panel)
  await panel.press(button('Убрать правило'))
  assert.ok(panel.find({ type: 'Callout', label: 'Убрать правило из CLAUDE.md и AGENTS.md?' }))
  for (const line of [
    'Сразу один коммит в master — «Сохранить» для этого не нужен.',
    'Очередь работает дальше: агенты, которых запускает Orca с плагином, берут правило у плагина. Сессия без плагина про очередь не узнает.'
  ])
    assert.ok(panel.find({ type: 'Text', text: line }), line)
  assert.equal(panel.find({ type: 'Field', label: RULE_FIELD }), null)
  assert.ok(panel.find(button('Убрать')))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.ruleChange'), [])
  // «Отмена» of the confirmation (the form's own «Отмена» comes after it): the field again, nothing sent.
  await panel.press(panel.findAll(button('Отмена'))[0])
  assert.equal(panel.find({ type: 'Callout', label: /^Убрать правило из/ }), null)
  assert.ok(panel.find({ type: 'Field', label: RULE_FIELD }))
  assert.ok(panel.find({ type: 'Heading', text: 'Настройки очереди' }))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.ruleChange' || c.name === 'queue.save'), [])
})

test('step 3: «Убрать» — one commit, no «Сохранить»; «Правило убрано» stays, the field and «· правило в файлах проекта» go together; no «Записать правило»; the edits of the form stay', async () => {
  let removed = false
  const { calls, requests } = worker(plugged(), {
    rule: () => (removed ? NO_BLOCK : rulePlan()),
    ruleChange: ({ action }) => {
      removed = action === 'remove'
      return { ok: true, action, commit: REMOVED, base: 'master', files: BOTH }
    }
  })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await openMore(panel)
  // An edit of the form, not saved.
  await panel.type({ type: 'Input', label: 'Полные тесты' }, 'make test-all', { replace: true })
  await panel.press(button('Убрать правило'))
  await panel.press(button('Убрать'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.ruleChange').map((c) => c.input), [{ projectId: 'p1', action: 'remove' }])
  assert.ok(panel.find({ type: 'Callout', label: 'Правило убрано: коммит c0ffee1 в master' }))
  assert.ok(panel.find({ type: 'Text', text: 'В CLAUDE.md и AGENTS.md блока плагина больше нет.' }))
  // No field any more, and nothing to write the block back with.
  assert.equal(panel.find({ type: 'Field', label: RULE_FIELD }), null)
  assert.deepEqual([panel.find(button('Убрать правило')), panel.find(button('Записать правило'))], [null, null])
  const more = panel.find({ type: 'Collapsible', label: 'Дополнительно' })
  assert.ok(more && /подготовка рабочего места/.test(more.text) && !/правило в файлах проекта/.test(more.text), more?.text)
  // Still the form, with the edit as it was: the press saved nothing and lost nothing.
  assert.ok(panel.find({ type: 'Heading', text: 'Настройки очереди' }))
  assert.equal(panel.valueOf({ type: 'Input', label: 'Полные тесты' }), 'make test-all')
  // The config, the switch and the tasks are not the field's: nothing saved, nothing switched.
  assert.deepEqual(calls.filter((c) => c.name === 'queue.save' || c.name === 'queue.setEnabled'), [])
  // Back on the queue: the plaque was the form's — none over the queue.
  await panel.press(panel.findAll(button('Отмена')).at(-1)!)
  assert.equal(panel.find({ type: 'Callout', label: /Правило/ }), null)
  assert.ok(panel.find({ type: 'Switch' }))
})

test('step 4: the old full copy — no plaque over the queue; the same field «— полная копия правила плагина (старая)» with «Убрать правило»; Boost and its base branch in the confirmation', async () => {
  const { calls, requests } = worker(plugged(), { rule: OLD_COPY })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.equal(panel.find({ type: 'Callout', label: /Правило|Старое правило/ }), null)
  await openMore(panel)
  const field = panel.find({ type: 'Field', label: RULE_FIELD })?.text ?? ''
  assert.match(field, /⚠\s*CLAUDE\.md, AGENTS\.md — полная копия правила плагина \(старая\)/)
  assert.ok(panel.find({ type: 'Text', text: 'Блок больше не нужен: правило очереди Claude берёт у плагина. Уберите его одним коммитом.' }))
  await panel.press(button('Убрать правило'))
  await panel.press(button('Убрать'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.ruleChange').map((c) => c.input), [{ projectId: 'p1', action: 'remove' }])
  panel.unmount()
  // The short block in one file, the old copy in the other: each named.
  const mixed = rulePlan({ blocks: [{ file: 'CLAUDE.md', kind: 'short' }, { file: 'AGENTS.md', kind: 'old' }] })
  panel = await mount(panelModule, { host: mockHost({ requests: worker(plugged(), { rule: mixed }).requests }) })
  await openMore(panel)
  const both = panel.find({ type: 'Field', label: RULE_FIELD })?.text ?? ''
  assert.match(both, /CLAUDE\.md — блок правила плагина/)
  assert.match(both, /AGENTS\.md — полная копия правила плагина \(старая\)/)
  panel.unmount()
  // The block in one file only; a Boost project with its own base branch.
  const boost = rulePlan({ base: 'main', entryRule: 'boost', blocks: [{ file: '.ai/guidelines/agent-queue.md', kind: 'short' }, { file: 'CLAUDE.md', kind: 'short' }] })
  panel = await mount(panelModule, { host: mockHost({ requests: worker(plugged(), { rule: boost }).requests }) })
  await openMore(panel)
  assert.match(panel.find({ type: 'Field', label: RULE_FIELD })?.text ?? '', /\.ai\/guidelines\/agent-queue\.md, CLAUDE\.md — блок правила плагина/)
  await panel.press(button('Убрать правило'))
  assert.ok(panel.find({ type: 'Callout', label: 'Убрать правило из .ai/guidelines/agent-queue.md и CLAUDE.md?' }))
  assert.ok(panel.find({ type: 'Text', text: 'Сразу один коммит в main — «Сохранить» для этого не нужен.' }))
})

test('each refusal of «Убрать»: «Правило не убрано», the reason, «Повторить» asking again with the same press', async () => {
  const refusals: [(RuleAnswer & { ok: false })['error'], string][] = [
    [{ code: 'not-on-base', branch: 'feature/x', base: 'master' }, 'Основная копия на ветке feature/x, а нужна master: переключите её на master и нажмите ещё раз.'],
    [{ code: 'dirty', files: ['CLAUDE.md'] }, 'В основной копии незакоммиченные правки в CLAUDE.md: закоммитьте или уберите их и нажмите ещё раз.'],
    [{ code: 'diverged', base: 'master', ahead: 1, behind: 2 }, 'Ветка master основной копии разошлась с origin/master (своих коммитов 1, чужих 2): сведите их и нажмите ещё раз.'],
    [{ code: 'ahead', base: 'master', ahead: 1, behind: 0 }, 'Основная копия опережает origin/master своими коммитами (1): отправьте или уберите их и нажмите ещё раз.'],
    [{ code: 'push', detail: 'rejected', commit: REMOVED }, 'Push не прошёл (rejected): коммит c0ffee1 остался в основной копии неотправленным. «Повторить» отправит его же — второго коммита не будет.'],
    [{ code: 'push-diverged', base: 'master', commit: REMOVED }, 'Базовая ветка разошлась с origin: коммит c0ffee1 не ложится на origin/master. Сведите master с origin/master руками и нажмите «Повторить».'],
    [{ code: 'kit-rule' }, 'В файлах правила — правило кита: его ведёт кит, а не плагин. Файлы не изменены.'],
    [{ code: 'broken', file: 'AGENTS.md', marks: 'bbe' }, 'AGENTS.md: метки блока agent-queue не по порядку или не по одному разу (bbe) — поправьте файл руками и нажмите ещё раз. Файлы не изменены.'],
    [{ code: 'not-plugin' }, 'Проект не переведён на плагин: правило в его файлах ведёт кит.']
  ]
  for (const [error, line] of refusals) {
    const { calls, requests } = worker(plugged(), { ruleChange: { ok: false, action: 'remove', error } })
    panel = await mount(panelModule, { host: mockHost({ requests }) })
    await openMore(panel)
    await panel.press(button('Убрать правило'))
    await panel.press(button('Убрать'))
    assert.ok(panel.find({ type: 'Callout', label: 'Правило не убрано' }), `${error.code}: ${JSON.stringify(panel.summary())}`)
    assert.ok(panel.find({ type: 'Text', text: line }), `${error.code}: ${JSON.stringify(textsOf(panel, 'Text'))}`)
    await panel.press(button('Повторить'))
    assert.deepEqual(calls.filter((c) => c.name === 'queue.ruleChange').map((c) => c.input), [
      { projectId: 'p1', action: 'remove' },
      { projectId: 'p1', action: 'remove' }
    ])
    panel.unmount()
  }
  panel = undefined
})

test('a commit of the rule left unpushed (its record): its refusal over the queue and in the form, «Убрать правило» waits; «Повторить» sends it', async () => {
  let pushed = false
  const record = { action: 'remove' as const, stage: 'push' as const, commit: REMOVED, base: 'master', files: BOTH, at: 1, error: { code: 'push' as const, detail: 'network', commit: REMOVED } }
  const { calls, requests } = worker(plugged(), {
    rule: () => (pushed ? NO_BLOCK : rulePlan({ blocks: [], record })),
    // «Повторить» goes on with the commit of the record: the worker answers with its action.
    ruleChange: () => {
      pushed = true
      return { ok: true, action: 'remove', commit: REMOVED, base: 'master', files: BOTH }
    }
  })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.equal(panel.summary()[1], 'Callout danger "Правило не убрано"')
  assert.ok(panel.find({ type: 'Text', text: /^Push не прошёл \(network\): коммит c0ffee1/ }))
  await openMore(panel)
  // The files hold no block already: the refusal in the form, without the field.
  assert.ok(panel.find({ type: 'Callout', label: 'Правило не убрано' }))
  assert.equal(panel.find({ type: 'Field', label: RULE_FIELD }), null)
  await panel.press(button('Повторить'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.ruleChange').map((c) => c.input), [{ projectId: 'p1', action: 'remove' }])
  assert.ok(panel.find({ type: 'Callout', label: 'Правило убрано: коммит c0ffee1 в master' }))
  assert.equal(panel.find({ type: 'Field', label: RULE_FIELD }), null)
  panel.unmount()
  // A commit of «Обновить правило» of an earlier version left unpushed, the short block in the files: «Убрать правило»
  // waits for «Повторить».
  const update = { ...record, action: 'update' as const, commit: UPDATED, error: { code: 'push' as const, detail: 'network', commit: UPDATED } }
  panel = await mount(panelModule, { host: mockHost({ requests: worker(plugged(), { rule: rulePlan({ record: update }) }).requests }) })
  await openMore(panel)
  assert.ok(panel.find({ type: 'Callout', label: 'Правило не обновлено' }))
  assert.ok(panel.find({ type: 'Field', label: RULE_FIELD }))
  assert.equal(panel.find(button('Убрать правило'))?.disabled, true)
})

test('no field: no block in the files, the plan not read, the kit\'s rule in the files, a project of the kit, a project not connected; broken markers — the refusal with the file, no button', async () => {
  const unread = worker(plugged())
  unread.requests['queue.rulePlan'] = () => {
    throw hostError('timeout', 'no answer in time')
  }
  for (const requests of [worker(plugged(), { rule: NO_BLOCK }).requests, unread.requests, worker(plugged(), { rule: rulePlan({ kit: true, blocks: [] }) }).requests]) {
    panel = await mount(panelModule, { host: mockHost({ requests }) })
    await panel.press(button('Настройки очереди'))
    const more = panel.find({ type: 'Collapsible', label: 'Дополнительно' })
    assert.ok(more && /подготовка рабочего места/.test(more.text) && !/правило в файлах проекта/.test(more.text), more?.text)
    await panel.toggle({ type: 'Collapsible', label: 'Дополнительно' })
    assert.equal(panel.find({ type: 'Field', label: RULE_FIELD }), null)
    assert.deepEqual([panel.find(button('Убрать правило')), panel.find(button('Записать правило'))], [null, null])
    assert.equal(panel.find({ type: 'Callout', label: /Правило/ }), null)
    panel.unmount()
  }
  const ofKit = worker(kit(), { queue: { ok: true, queue: view({ kit: true }) } })
  panel = await mount(panelModule, { host: mockHost({ requests: ofKit.requests }) })
  await openMore(panel)
  assert.equal(panel.find({ type: 'Field', label: RULE_FIELD }), null)
  assert.deepEqual(ofKit.calls.filter((c) => c.name === 'queue.rulePlan'), [])
  panel.unmount()
  panel = await mount(panelModule, { host: mockHost({ requests: worker(found()).requests }) })
  await panel.toggle({ type: 'Collapsible', label: 'Дополнительно' })
  assert.equal(panel.find({ type: 'Field', label: RULE_FIELD }), null)
  panel.unmount()
  const broken = worker(plugged(), { rule: rulePlan({ blocks: [], broken: { file: 'AGENTS.md', marks: 'bbe' } }) })
  panel = await mount(panelModule, { host: mockHost({ requests: broken.requests }) })
  await openMore(panel)
  assert.ok(panel.find({ type: 'Field', label: RULE_FIELD }))
  assert.ok(
    panel.find({
      type: 'Text',
      text: 'AGENTS.md: метки блока agent-queue не по порядку или не по одному разу (bbe) — поправьте файл руками. Пока он не исправлен, «Убрать правило» недоступна.'
    })
  )
  assert.deepEqual([panel.find(button('Убрать правило')), panel.find(button('Записать правило'))], [null, null])
})

test('the worker does not answer «Убрать»: «Правило не убрано» says so, with «Повторить»', async () => {
  const { requests } = worker(plugged())
  requests['queue.ruleChange'] = () => {
    throw hostError('timeout', 'no answer in time')
  }
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await openMore(panel)
  await panel.press(button('Убрать правило'))
  await panel.press(button('Убрать'))
  assert.ok(panel.find({ type: 'Callout', label: 'Правило не убрано' }))
  assert.ok(panel.find({ type: 'Text', text: /^Работник плагина не ответил/ }))
  assert.ok(panel.find(button('Повторить')))
})

test('the field in English: «The rule of the queue in the project files», the confirmation, «Remove», then no field', async () => {
  let removed = false
  const { requests } = worker(plugged(), {
    rule: () => (removed ? NO_BLOCK : rulePlan()),
    ruleChange: ({ action }) => {
      removed = action === 'remove'
      return { ok: true, action, commit: REMOVED, base: 'master', files: BOTH }
    }
  })
  panel = await mount(panelModule, { host: mockHost({ requests, settings: { language: 'en' } }) })
  await panel.press(button('Queue settings'))
  assert.ok(panel.find({ type: 'Collapsible', label: 'More', text: /workspace setup · the rule in the project files/ }))
  await panel.toggle({ type: 'Collapsible', label: 'More' })
  assert.match(panel.find({ type: 'Field', label: 'The rule of the queue in the project files' })?.text ?? '', /⚠\s*CLAUDE\.md, AGENTS\.md — the block of the plugin's rule/)
  assert.ok(panel.find({ type: 'Text', text: 'The block is no longer needed: Claude takes the rule of the queue from the plugin. Remove it with one commit.' }))
  await panel.press(button('Remove the rule'))
  assert.ok(panel.find({ type: 'Callout', label: 'Remove the rule from CLAUDE.md and AGENTS.md?' }))
  assert.ok(panel.find({ type: 'Text', text: 'One commit to master right away — no «Save» needed for it.' }))
  await panel.press(button('Remove'))
  assert.ok(panel.find({ type: 'Callout', label: 'Rule removed: commit c0ffee1 to master' }))
  assert.ok(panel.find({ type: 'Text', text: 'There is no block of the plugin in CLAUDE.md and AGENTS.md any more.' }))
  assert.equal(panel.find({ type: 'Field', label: 'The rule of the queue in the project files' }), null)
  assert.equal(panel.find(button('Write the rule')), null)
  assert.ok(!/the rule in the project files/.test(panel.find({ type: 'Collapsible', label: 'More' })?.text ?? ''))
})

// --- the screen of a task (A3) ---------------------------------------------------------------------------------------

const clockAt = (h: number, m: number) => new Date(2026, 11, 12, h, m).getTime()
const PICTURE = 'https://share.example.test/a/Pic777'
/** A task this computer runs (invented): the picture approved, taken, the agent's code and report in. */
const taskOf = (over: Partial<TaskView> = {}): TaskView => ({
  projectId: 'p1',
  number: 47,
  title: 'Печать накладной',
  url: `${URL}47`,
  agent: 'Claude',
  branch: 'agent/issue-47',
  status: 'working',
  mine: true,
  owner: 'plugin:k2x9m4qa',
  state: 'launched',
  steps: [
    { step: 'picture', state: 'done', at: clockAt(9, 12) },
    { step: 'taken', state: 'done', at: clockAt(9, 15) },
    { step: 'code', state: 'done', at: clockAt(9, 48), commits: 4 },
    { step: 'tests', state: 'pending', at: null, sha: `5b7c0de${'1'.repeat(33)}` },
    { step: 'review', state: 'pending', at: null },
    { step: 'merge', state: 'pending', at: null }
  ],
  report: {
    fresh: true,
    sha: `5b7c0de${'1'.repeat(33)}`,
    points: [
      { text: 'Кнопка «Печать» на странице заказа', met: true },
      { text: 'Накладная открывается в PDF', met: true }
    ]
  },
  tests: null,
  picture: PICTURE,
  reason: null,
  stopped: null,
  ...over
})

/** The stand-in worker with a task in progress, its screen and the buttons of the screen. */
function taskWorker(first: TaskView | null = taskOf()) {
  const working = view({
    working: [{ number: 47, title: 'Печать накладной', url: `${URL}47`, createdAt: 1, step: 'code', since: Date.now() - 30 * MIN }]
  })
  const { calls, requests } = worker(plugged(), { queue: { ok: true, queue: working } })
  let shown = first
  requests['queue.task'] = (input: { projectId: string; number: number }) => {
    calls.push({ name: 'queue.task', input })
    return shown
  }
  requests['queue.stop'] = (input: { projectId: string; number: number }) => {
    calls.push({ name: 'queue.stop', input })
    shown = taskOf({ status: 'waiting', state: 'stopped', stopped: { at: clockAt(11, 5), by: 'owner' } })
    return shown
  }
  requests['queue.openAgent'] = (input: { projectId: string; number: number }) => {
    calls.push({ name: 'queue.openAgent', input })
    return { opened: true }
  }
  return { calls, requests }
}

const stepLines = (p: TestPanel) =>
  ['Картина утверждена', 'Плагин взял задачу и создал рабочее место', 'Orca готовит рабочее место', 'Orca подготовила рабочее место', 'Агент сделал код и отчёт самопроверки', 'Агент делает код и отчёт самопроверки', 'Полные тесты', 'Полные тесты на 5b7c0de', 'Сверка с «Готово, когда»', 'PR и слияние'].filter((line) =>
    p.find({ type: 'Text', text: line })
  )

test('«Шаги задачи» on a task in progress opens its screen (A3): the steps with their marks and times, the points of the agent\'s report, the buttons', async () => {
  const { calls, requests } = taskWorker()
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  assert.deepEqual(calls.filter((c) => c.name === 'queue.task').map((c) => c.input), [{ projectId: 'p1', number: 47 }])
  assert.ok(panel.find({ type: 'Link', text: 'Очередь my-shop' }))
  assert.ok(panel.find({ type: 'Heading', text: '#47 Печать накладной' }))
  assert.deepEqual(textsOf(panel, 'Badge'), ['в работе'])
  assert.ok(panel.find({ type: 'Text', text: 'Claude · ветка agent/issue-47' }))
  assert.deepEqual(stepLines(panel), [
    'Картина утверждена',
    'Плагин взял задачу и создал рабочее место',
    'Агент сделал код и отчёт самопроверки',
    'Полные тесты на 5b7c0de',
    'Сверка с «Готово, когда»',
    'PR и слияние'
  ])
  for (const line of ['09:12', '09:15', '4 коммита · 09:48', '✓', '4', '5', '6']) assert.ok(panel.find({ type: 'Text', text: line }), line)
  assert.equal(panel.findAll({ type: 'Text', text: '✓' }).length, 3)
  assert.deepEqual(panel.findAll({ type: 'Card' }).map((e) => e.props.title), ['Готово, когда — по отчёту агента'])
  assert.deepEqual(
    panel.findAll({ type: 'Checkbox' }).map((e) => [e.label, e.props.checked]),
    [
      ['Кнопка «Печать» на странице заказа', true],
      ['Накладная открывается в PDF', true],
      // The plugin's own full run meets this line; it has not run yet.
      ['Полные тесты зелёные', false]
    ]
  )
  // The screen of the task in place of the queue: its four buttons only.
  assert.deepEqual(textsOf(panel, 'Button'), ['Открыть агента', 'Картина', 'Issue', 'Остановить'])
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
  // Back to the queue.
  await panel.press({ type: 'Link', text: 'Очередь my-shop' })
  assert.ok(panel.find({ type: 'Tabs' }))
  assert.equal(panel.find({ type: 'Heading', text: '#47 Печать накладной' }), null)
})

test('the buttons of screen A3: «Открыть агента» asks the worker, «Картина» and «Issue» open their links, «Остановить» stops the task', async () => {
  const { calls, requests } = taskWorker()
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  await panel.press(button('Открыть агента'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.openAgent').map((c) => c.input), [{ projectId: 'p1', number: 47 }])
  await panel.press(button('Картина'))
  await panel.press(button('Issue'))
  assert.deepEqual(panel.host.callsOf('shell.openExternal'), [{ url: PICTURE }, { url: `${URL}47` }])
  await panel.press(button('Остановить'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.stop').map((c) => c.input), [{ projectId: 'p1', number: 47 }])
  assert.deepEqual(panel.findAll({ type: 'Callout' }).map((e) => e.props.title), ['Задача остановлена'])
  assert.ok(panel.find({ type: 'Text', text: 'Остановлено: owner, 11:05' }))
  assert.deepEqual(textsOf(panel, 'Badge'), ['ждёт тебя'])
  assert.equal(panel.find(button('Остановить'))?.props.disabled, true)
  assert.equal(panel.find(button('Открыть агента'))?.props.disabled, true)
  assert.deepEqual(panel.refusals, [])
})

test('the worker posts a task as it moves on: the step going on, the report not in yet, then a report of an older commit', async () => {
  const going = taskOf({
    steps: [
      { step: 'picture', state: 'done', at: null, noPicture: true },
      { step: 'taken', state: 'done', at: clockAt(9, 15) },
      { step: 'code', state: 'active', at: Date.now() - 12 * MIN },
      { step: 'tests', state: 'pending', at: null },
      { step: 'review', state: 'pending', at: null },
      { step: 'merge', state: 'pending', at: null }
    ],
    report: null,
    picture: null
  })
  const { requests } = taskWorker(going)
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  assert.deepEqual(stepLines(panel).slice(0, 3), ['Плагин взял задачу и создал рабочее место', 'Агент делает код и отчёт самопроверки', 'Полные тесты'])
  assert.ok(panel.find({ type: 'Text', text: 'Без картины' }))
  assert.ok(panel.find({ type: 'Spinner' }))
  assert.ok(panel.find({ type: 'Text', text: 'идёт 12 мин' }))
  assert.ok(panel.find({ type: 'Text', text: 'Агент ещё не сдал отчёт самопроверки.' }))
  assert.equal(panel.find(button('Картина'))?.props.disabled, true)
  // Orca is still preparing the workspace: its own step (task #108), the code step waits.
  const preparing = [
    going.steps[0],
    going.steps[1],
    { step: 'setup' as const, state: 'active' as const, at: Date.now() - 4 * MIN },
    { step: 'code' as const, state: 'pending' as const, at: null },
    ...going.steps.slice(3)
  ]
  await panel.post('queue.task.changed', taskOf({ ...going, steps: preparing }))
  assert.deepEqual(stepLines(panel).slice(0, 4), [
    'Плагин взял задачу и создал рабочее место',
    'Orca готовит рабочее место',
    'Агент делает код и отчёт самопроверки',
    'Полные тесты'
  ])
  assert.ok(panel.find({ type: 'Text', text: '· идёт 4 мин' }))
  assert.ok(panel.find({ type: 'Text', text: 'Агент начнёт после подготовки. Плагин ждёт и агента не трогает.' }))
  await panel.post('queue.task.changed', going)
  // A report of a commit the branch has moved past.
  await panel.post('queue.task.changed', taskOf({ ...going, report: { fresh: false, sha: `9e8d7c6${'2'.repeat(33)}`, points: [{ text: 'Кнопка «Печать» на странице заказа', met: false }] } }))
  assert.ok(panel.find({ type: 'Text', text: 'Отчёт о коммите 9e8d7c6: после него в ветке есть новые коммиты — агент пишет отчёт заново.' }))
  assert.deepEqual(panel.findAll({ type: 'Checkbox' }).map((e) => e.props.checked), [false, false])
  // A post of another task changes nothing here.
  await panel.post('queue.task.changed', taskOf({ number: 48, title: 'Другая' }))
  assert.equal(panel.find({ type: 'Heading', text: '#48 Другая' }), null)
})

test('steps 4–6 of screen A3: the full tests going on with their commit, then the check, the PR and its merge; «Полные тесты зелёные» by the plugin\'s own run', async () => {
  const SHA = `3f2a1c9${'4'.repeat(33)}`
  const report = { fresh: true, sha: SHA, points: [{ text: 'Кнопка «Печать» на странице заказа', met: true }] }
  const testing = taskOf({
    state: 'testing',
    steps: [
      { step: 'picture', state: 'done', at: clockAt(9, 12) },
      { step: 'taken', state: 'done', at: clockAt(9, 15) },
      { step: 'code', state: 'done', at: clockAt(9, 48), commits: 6 },
      { step: 'tests', state: 'active', at: Date.now() - 2 * MIN, sha: SHA },
      { step: 'review', state: 'pending', at: null },
      { step: 'merge', state: 'pending', at: null }
    ],
    report,
    tests: { sha: SHA, state: 'running', at: Date.now() - 2 * MIN }
  })
  const { requests } = taskWorker(testing)
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  // As on the picture: «Полные тесты на 3f2a1c9 · идут 2 мин», the steps after it still to come.
  assert.ok(panel.find({ type: 'Text', text: 'Полные тесты на 3f2a1c9' }))
  assert.ok(panel.find({ type: 'Text', text: 'идут 2 мин' }))
  assert.ok(panel.find({ type: 'Spinner', label: 'Полные тесты на 3f2a1c9' }))
  for (const line of ['5', '6']) assert.ok(panel.find({ type: 'Text', text: line }), line)
  assert.deepEqual(panel.findAll({ type: 'Checkbox' }).map((e) => [e.label, e.props.checked]), [
    ['Кнопка «Печать» на странице заказа', true],
    ['Полные тесты зелёные', false]
  ])
  // «Остановить» works while the tests run.
  assert.notEqual(panel.find(button('Остановить'))?.props.disabled, true)
  // Green: the check done, the PR being merged.
  await panel.post(
    'queue.task.changed',
    taskOf({
      state: 'merging',
      steps: [
        ...testing.steps.slice(0, 3),
        { step: 'tests', state: 'done', at: clockAt(10, 31), sha: SHA },
        { step: 'review', state: 'done', at: clockAt(10, 31) },
        { step: 'merge', state: 'active', at: Date.now() - MIN, pr: 12 }
      ],
      report,
      tests: { sha: SHA, state: 'passed', at: clockAt(10, 31) }
    })
  )
  assert.ok(panel.find({ type: 'Text', text: 'PR #12 · идёт 1 мин' }))
  assert.equal(panel.findAll({ type: 'Text', text: '✓' }).length, 5)
  assert.deepEqual(panel.findAll({ type: 'Checkbox' }).map((e) => e.props.checked), [true, true])
  assert.equal(panel.find(button('Остановить'))?.props.disabled, true)
  // Merged: every step done, the badge «влито».
  await panel.post(
    'queue.task.changed',
    taskOf({
      state: 'merged',
      status: 'merged',
      steps: [
        ...testing.steps.slice(0, 3),
        { step: 'tests', state: 'done', at: clockAt(10, 31), sha: SHA },
        { step: 'review', state: 'done', at: clockAt(10, 31) },
        { step: 'merge', state: 'done', at: clockAt(10, 33), pr: 12 }
      ],
      report,
      tests: { sha: SHA, state: 'passed', at: clockAt(10, 31) }
    })
  )
  assert.deepEqual(textsOf(panel, 'Badge'), ['влито'])
  assert.ok(panel.find({ type: 'Text', text: 'PR #12 · 10:33' }))
  assert.equal(panel.findAll({ type: 'Text', text: '✓' }).length, 6)
  assert.deepEqual(panel.errors, [])
})

test('a task another computer leads shows its steps from the thread, without the agent\'s buttons; a task closed meanwhile says so', async () => {
  const other = taskOf({ mine: false, owner: 'orca:term_9', state: null, report: null })
  const { requests } = taskWorker(other)
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  assert.ok(panel.find({ type: 'Text', text: 'Задачу ведёт orca:term_9: шаги — по её комментариям в issue.' }))
  assert.equal(panel.find({ type: 'Card' }), null)
  assert.equal(panel.find(button('Остановить'))?.props.disabled, true)
  assert.equal(panel.find(button('Открыть агента'))?.props.disabled, true)
  assert.notEqual(panel.find(button('Issue'))?.props.disabled, true)
  panel.unmount()
  const { requests: none } = taskWorker(null)
  panel = await mount(panelModule, { host: mockHost({ requests: none }) })
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  assert.deepEqual(panel.findAll({ type: 'EmptyState' }).map((e) => e.props.title), ['Задачи #47 нет среди открытых задач очереди.'])
})

test('screen A3 in English', async () => {
  const { requests } = taskWorker()
  panel = await mount(panelModule, { host: mockHost({ requests, settings: { language: 'en' } }) })
  await panel.press({ type: 'IconButton', label: 'Steps of the task' })
  for (const line of ['Picture approved', 'The plugin took the task and made the workspace', 'The agent made the code and the self-check report', '4 commits · 09:48', 'Claude · branch agent/issue-47'])
    assert.ok(panel.find({ type: 'Text', text: line }), line)
  assert.deepEqual(textsOf(panel, 'Button'), ['Open the agent', 'Picture', 'Open the issue', 'Stop'])
})

// --- «Ждёт тебя» (A4) ------------------------------------------------------------------------------------------------

const ASKS = 'Какой формат даты показывать в фильтре:\nДД.ММ.ГГГГ или ГГГГ-ММ-ДД?'
/** Task #43 of the queue of screen A2 waiting for its owner (invented): its agent asks in its chat. */
const waitingOf = (over: Partial<NonNullable<TaskView['waiting']>> = {}, task: Partial<TaskView> = {}): TaskView =>
  taskOf({
    number: 43,
    title: 'Фильтр по дате',
    url: `${URL}43`,
    branch: 'agent/issue-43',
    status: 'waiting',
    state: 'waiting',
    report: null,
    waiting: { since: Date.now() - 5 * MIN - 10_000, question: { text: ASKS, from: 'agent' }, route: 'chat', canOpen: true, answer: null, ...over },
    ...task
  })

/** The stand-in worker with task #43 waiting: its screen, and what «Ответить агенту» answers (`answers`, in turn). */
function waitingWorker(first: TaskView, answers: (() => AnswerOutcome)[] = [() => ({ done: true, view: null })]) {
  const { calls, requests } = worker(plugged())
  requests['queue.task'] = (input: { projectId: string; number: number }) => {
    calls.push({ name: 'queue.task', input })
    return first
  }
  requests['queue.answer'] = (input: { projectId: string; number: number; text: string }) => {
    calls.push({ name: 'queue.answer', input })
    return (answers.shift() ?? (() => ({ done: true, view: null })))()
  }
  requests['queue.openAgent'] = (input: { projectId: string; number: number }) => {
    calls.push({ name: 'queue.openAgent', input })
    return { opened: true }
  }
  return { calls, requests }
}

// --- a task stopped before its agent worked, and a computer where the project cannot be prepared (task #108) --------

/** Task #43 the plugin stopped before its agent worked (invented): `halt`, the steps 3 and 4 as they stopped. */
const haltedOf = (halt: NonNullable<TaskView['halt']>, setup: TaskView['steps'][number], code: TaskView['steps'][number]): TaskView =>
  waitingOf(
    { question: null, canOpen: false },
    {
      state: 'blocked',
      reason: '🤖 Задача остановлена.',
      halt,
      steps: [
        { step: 'picture', state: 'done', at: clockAt(9, 12) },
        { step: 'taken', state: 'done', at: clockAt(9, 15) },
        setup,
        code,
        { step: 'tests', state: 'pending', at: null },
        { step: 'review', state: 'pending', at: null },
        { step: 'merge', state: 'pending', at: null }
      ]
    }
  )

test('#108: a task whose setup failed shows its steps under «Задача остановлена» — the code, the workspace, «Открыть терминал Setup» and «Issue» —, never screen A4', async () => {
  const halted = haltedOf(
    { kind: 'setup', code: 1, workspace: '#43 Фильтр по дате' },
    { step: 'setup', state: 'stopped', at: clockAt(9, 19), code: 1 },
    { step: 'code', state: 'pending', at: null }
  )
  const { calls, requests } = waitingWorker(halted)
  requests['queue.openSetup'] = (input: { projectId: string; number: number }) => {
    calls.push({ name: 'queue.openSetup', input })
    return { opened: true }
  }
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
  assert.deepEqual(textsOf(panel, 'Badge'), ['задача остановлена'])
  assert.deepEqual(panel.findAll({ type: 'Callout' }).map((e) => [e.props.tone, e.props.title]), [['danger', 'Задача остановлена']])
  assert.ok(panel.find({ type: 'Callout', text: /Подготовка рабочего места «#43 Фильтр по дате» не прошла \(код 1\), агента не запускал\. Посмотрите терминал Setup/ }))
  assert.equal(panel.find({ type: 'Textarea', label: 'Твой ответ' }), null)
  assert.deepEqual(stepLines(panel).slice(0, 4), ['Картина утверждена', 'Плагин взял задачу и создал рабочее место', 'Orca готовит рабочее место', 'Агент делает код и отчёт самопроверки'])
  assert.ok(panel.find({ type: 'Text', text: 'Подготовка не прошла (код 1). Агент не запущен.' }))
  assert.ok(panel.find({ type: 'Text', text: '✕' }))
  const buttons = textsOf(panel, 'Button')
  assert.deepEqual(buttons.slice(0, 2), ['Открыть терминал Setup', 'Issue'])
  for (const gone of ['Открыть агента', 'Остановить', 'Ответить агенту']) assert.ok(!buttons.includes(gone), gone)
  await panel.press(button('Открыть терминал Setup'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.openSetup').map((c) => c.input), [{ projectId: 'p1', number: 43 }])
  assert.deepEqual(panel.errors, [])
})

test('#108: Orca\'s wait for the setup ran out — «код 124: Orca не дождалась её конца за 2 ч»', async () => {
  const halted = haltedOf(
    { kind: 'setup', code: 124, workspace: '#43 Фильтр по дате' },
    { step: 'setup', state: 'stopped', at: clockAt(11, 15), code: 124 },
    { step: 'code', state: 'pending', at: null }
  )
  const { requests } = waitingWorker(halted)
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
  assert.ok(panel.find({ type: 'Text', text: 'Подготовка не прошла (код 124: Orca не дождалась её конца за 2 ч). Агент не запущен.' }))
})

test('#108: Claude Code on its first screen — the setup done, the agent\'s step stopped, «Открыть агента» and «Issue» in the card', async () => {
  const halted = haltedOf(
    { kind: 'first-screen', workspace: '#43 Фильтр по дате' },
    { step: 'setup', state: 'done', at: clockAt(9, 19) },
    { step: 'code', state: 'stopped', at: null }
  )
  const { calls, requests } = waitingWorker(halted)
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
  assert.ok(panel.find({ type: 'Callout', label: 'Задача остановлена', text: /Claude Code на этом компьютере запущен впервые и ждёт ответа на своём первом экране\. Откройте терминал агента в рабочем месте «#43 Фильтр по дате»/ }))
  assert.deepEqual(stepLines(panel).slice(2, 4), ['Orca подготовила рабочее место', 'Агент делает код и отчёт самопроверки'])
  assert.ok(panel.find({ type: 'Text', text: 'Claude Code ждёт ответа на своём первом экране.' }))
  assert.deepEqual(textsOf(panel, 'Button').slice(0, 2), ['Открыть агента', 'Issue'])
  await panel.press(button('Открыть агента'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.openAgent').map((c) => c.input), [{ projectId: 'p1', number: 43 }])
})

test('#108: «На этом компьютере проект не подготовить» over the queue — the switch off, the task back in the queue «вернулась с …»; «Включить очередь снова» switches it on and the card goes', async () => {
  const off = view({
    enabled: false,
    unprepared: { number: 44, title: 'Письмо о доставке', code: 1, at: Date.now() - 2 * MIN },
    queued: [
      { number: 44, title: 'Письмо о доставке', url: `${URL}44`, createdAt: 4, next: true, waits: [], returnedFrom: 'plugin:0a1b2c3d' },
      { number: 45, title: 'Скидка по промокоду', url: `${URL}45`, createdAt: 5, next: false, waits: ['#44'] }
    ]
  })
  const { calls, requests } = worker(plugged(), { queue: { ok: true, queue: off } })
  requests['queue.openSetup'] = (input: { projectId: string; number: number }) => {
    calls.push({ name: 'queue.openSetup', input })
    return { opened: true }
  }
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(
    panel.find({
      type: 'Callout',
      label: 'На этом компьютере проект не подготовить',
      text: /Подготовка рабочего места задачи #44 не прошла \(код 1\), а здесь подготовка my-shop ещё ни разу не проходила\. Задача вернулась в очередь, её возьмёт другой компьютер\. Очередь проекта на этом компьютере выключена\./
    })
  )
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь выключена' }), false)
  assert.ok(panel.find({ type: 'Text', text: 'в очереди · вернулась с plugin:0a1b2c3d' }))
  assert.ok(panel.find({ type: 'Badge', text: 'следующая' }))
  await panel.press(button('Открыть терминал Setup'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.openSetup').map((c) => c.input), [{ projectId: 'p1', number: 44 }])
  await panel.press(button('Включить очередь снова'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.setEnabled').map((c) => c.input), [{ projectId: 'p1', enabled: true }])
  assert.equal(panel.find({ type: 'Callout', label: 'На этом компьютере проект не подготовить' }), null)
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь включена' }), true)
  assert.deepEqual(panel.errors, [])
})

test('a task of «Ждёт тебя» opens screen A4: the agent\'s question, «Твой ответ», «Ответить агенту» and «Открыть агента»', async () => {
  const { calls, requests } = waitingWorker(waitingOf())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  // The row of A2 as before: «агент спрашивает · 5 мин» and the badge «ответить».
  assert.ok(panel.find({ type: 'Text', text: 'агент спрашивает · 5 мин' }))
  await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
  assert.deepEqual(calls.filter((c) => c.name === 'queue.task').map((c) => c.input), [{ projectId: 'p1', number: 43 }])
  assert.ok(panel.find({ type: 'Link', text: 'Очередь my-shop' }))
  assert.ok(panel.find({ type: 'Heading', text: '#43 Фильтр по дате' }))
  assert.deepEqual(textsOf(panel, 'Badge'), ['ждёт тебя'])
  assert.ok(panel.find({ type: 'Text', text: 'Claude · 5 мин' }))
  assert.deepEqual(panel.findAll({ type: 'Callout' }).map((e) => [e.props.tone, e.props.title]), [['warning', 'Агент спрашивает']])
  for (const line of ['Какой формат даты показывать в фильтре:', 'ДД.ММ.ГГГГ или ГГГГ-ММ-ДД?']) assert.ok(panel.find({ type: 'Text', text: line }), line)
  assert.ok(panel.find({ type: 'Textarea', label: 'Твой ответ' }))
  assert.deepEqual(textsOf(panel, 'Button'), ['Ответить агенту', 'Открыть агента'])
  assert.ok(panel.find({ type: 'Text', text: 'Ответ уйдёт агенту в чат и комментарием в issue #43.' }))
  // Nothing to send yet.
  assert.equal(panel.find(button('Ответить агенту'))?.props.disabled, true)
  await panel.press(button('Открыть агента'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.openAgent').map((c) => c.input), [{ projectId: 'p1', number: 43 }])
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
  // «Очередь» goes back to A2 without an answer.
  await panel.press({ type: 'Link', text: 'Очередь my-shop' })
  assert.ok(panel.find({ type: 'Tabs' }))
  assert.equal(calls.filter((c) => c.name === 'queue.answer').length, 0)
})

test('«Ответить агенту» sends the answer to the worker, then the panel goes back to the queue (A2) and reads it again', async () => {
  const { calls, requests } = waitingWorker(waitingOf())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
  await panel.type({ type: 'Textarea', label: 'Твой ответ' }, 'ГГГГ-ММ-ДД, как в отчётах')
  const lists = calls.filter((c) => c.name === 'queue.list').length
  await panel.press(button('Ответить агенту'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.answer').map((c) => c.input), [{ projectId: 'p1', number: 43, text: 'ГГГГ-ММ-ДД, как в отчётах' }])
  assert.ok(panel.find({ type: 'Tabs' }))
  assert.equal(panel.find({ type: 'Heading', text: '#43 Фильтр по дате' }), null)
  assert.equal(calls.filter((c) => c.name === 'queue.list').length, lists + 1)
  assert.deepEqual(panel.refusals, [])
})

test('an answer not through yet stays on A4 with how far it got; a failed request says why; a press goes on with it', async () => {
  const onWay = waitingOf({ answer: { text: 'Да', stage: 'agent', error: "timeout: the agent's terminal did not answer" } })
  const { calls, requests } = waitingWorker(waitingOf(), [
    () => {
      throw hostError('timeout', 'the worker did not answer in time')
    },
    () => ({ done: false, view: onWay }),
    () => ({ done: true, view: null })
  ])
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
  await panel.type({ type: 'Textarea', label: 'Твой ответ' }, 'Да')
  await panel.press(button('Ответить агенту'))
  assert.ok(panel.find({ type: 'Text', text: /^Не отправлено: / }))
  assert.ok(panel.find({ type: 'Heading', text: '#43 Фильтр по дате' }))
  await panel.press(button('Ответить агенту'))
  assert.ok(panel.find({ type: 'Text', text: "Ответ не дошёл: timeout: the agent's terminal did not answer. Нажмите «Ответить агенту» ещё раз." }))
  // The answer is on its way: no field, the button goes on with it.
  assert.equal(panel.find({ type: 'Textarea', label: 'Твой ответ' }), null)
  assert.notEqual(panel.find(button('Ответить агенту'))?.props.disabled, true)
  await panel.press(button('Ответить агенту'))
  assert.deepEqual(calls.filter((c) => c.name === 'queue.answer').map((c) => (c.input as { text: string }).text), ['Да', 'Да', ''])
  assert.ok(panel.find({ type: 'Tabs' }))
})

test('the agent answered in its chat while A4 is open: the worker posts the task back in work, and the screen shows its steps', async () => {
  const { requests } = waitingWorker(waitingOf())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
  assert.ok(panel.find({ type: 'Textarea', label: 'Твой ответ' }))
  await panel.post('queue.task.changed', waitingOf({}, { status: 'working', state: 'launched', waiting: null }))
  assert.equal(panel.find({ type: 'Textarea', label: 'Твой ответ' }), null)
  assert.deepEqual(textsOf(panel, 'Badge'), ['в работе'])
})

test('A4 of a task without a live agent, of the kit and of another computer: what the answer does, or where to answer', async () => {
  const cases: [Partial<NonNullable<TaskView['waiting']>>, Partial<TaskView>, string, string[]][] = [
    [{ route: 'restart', canOpen: false }, {}, 'Ответ уйдёт комментарием в issue #43, а плагин снова запустит агента задачи и передаст ему ответ в чат.', ['Ответить агенту', 'Открыть агента']],
    [{ route: 'queue', canOpen: false, question: { text: 'Нужен ответ: какой формат?', from: 'issue' } }, { mine: false, owner: 'orca:term_5', state: null }, 'Ответ уйдёт комментарием в issue #43, метка agent:blocked снимется — задача вернётся в очередь, и агент прочитает ответ в issue.', ['Ответить агенту', 'Открыть агента']],
    [{ route: 'other', canOpen: false, question: null }, { mine: false, owner: 'plugin:zzzz9999', state: null }, 'Задачу ведёт plugin:zzzz9999: ответьте на том компьютере или в issue.', ['Issue']]
  ]
  for (const [over, task, line, buttons] of cases) {
    const { requests } = waitingWorker(waitingOf(over, task))
    panel = await mount(panelModule, { host: mockHost({ requests }) })
    await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
    assert.ok(panel.find({ type: 'Text', text: line }), line)
    assert.deepEqual(textsOf(panel, 'Button'), buttons)
    if (buttons.includes('Открыть агента')) assert.equal(panel.find(button('Открыть агента'))?.props.disabled, true)
    if (over.question === null) assert.ok(panel.find({ type: 'Text', text: 'Вопрос агента не прочитан: он в чате агента — «Открыть агента».' }))
    if (over.question?.from === 'issue') assert.deepEqual(panel.findAll({ type: 'Callout' }).map((e) => e.props.title), ['Агент спрашивает в issue'])
    panel.unmount()
  }
  panel = undefined
})

test('screen A4 in English', async () => {
  const { requests } = waitingWorker(waitingOf())
  panel = await mount(panelModule, { host: mockHost({ requests, settings: { language: 'en' } }) })
  await panel.press({ type: 'IconButton', label: "Answer the task's question" })
  assert.deepEqual(panel.findAll({ type: 'Callout' }).map((e) => e.props.title), ['The agent asks'])
  assert.ok(panel.find({ type: 'Textarea', label: 'Your answer' }))
  assert.deepEqual(textsOf(panel, 'Button'), ['Answer the agent', 'Open the agent'])
  assert.ok(panel.find({ type: 'Text', text: "The answer goes to the agent's chat and as a comment in issue #43." }))
})

// --- task #104: agent › model › effort -------------------------------------------------------------------------------

const optionLabels = (p: TestPanel, q: { type: string; label: string }) => (p.find(q)?.props.options as { label: string }[]).map((o) => o.label)

test('the lists of «Делает задачи» and «Сверяет задачу с картиной»: Claude its models and efforts, Codex the list of this computer, any other agent only «по умолчанию»', async () => {
  let { requests } = worker(found())
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.deepEqual(optionLabels(panel, pick(DOES, 'модель')), ['по умолчанию', 'Fable 5.2', 'Opus 5.5', 'Sonnet 5.5', 'Haiku 5.5'])
  assert.deepEqual(optionLabels(panel, pick(DOES, 'effort')), ['по умолчанию', 'low', 'medium', 'high', 'xhigh', 'max'])
  assert.deepEqual(
    (panel.find(pick(DOES, 'модель'))?.props.options as { value: string }[]).map((o) => o.value),
    ['(default)', 'claude-fable-5-2', 'claude-opus-5-5', 'claude-sonnet-5-5', 'claude-haiku-5-5']
  )
  // Codex: «по умолчанию» and the list Codex keeps on this computer (here the worker's stand-in).
  assert.deepEqual(optionLabels(panel, pick(REVIEWS, 'модель')), ['по умолчанию', 'Demo 2.1', 'Demo 2 mini'])
  assert.deepEqual(optionLabels(panel, pick(REVIEWS, 'effort')), ['по умолчанию', 'low', 'medium', 'high'])
  // Another agent: only «по умолчанию», the lists unavailable; a new agent starts with its own model and effort.
  await panel.select(pick(DOES, 'модель'), 'claude-opus-5-5')
  await panel.select(pick(DOES, 'агент'), 'gemini')
  assert.deepEqual(optionLabels(panel, pick(DOES, 'модель')), ['по умолчанию'])
  assert.deepEqual(optionLabels(panel, pick(DOES, 'effort')), ['по умолчанию'])
  assert.equal(panel.find(pick(DOES, 'модель'))?.disabled, true)
  assert.equal(panel.find(pick(DOES, 'модель'))?.props.value, '(default)')
  // Codex without its list on this computer: «по умолчанию» only.
  await panel.unmount()
  ;({ requests } = worker(found({ models: { claude: found().models.claude } })))
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.deepEqual(optionLabels(panel, pick(REVIEWS, 'модель')), ['по умолчанию'])
  assert.deepEqual(optionLabels(panel, pick(REVIEWS, 'effort')), ['по умолчанию'])
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
})

test('«Claude › Opus 5.5 › high» saved: the values sent; «Сохранено: коммит … в master · новые задачи — Claude · Opus 5.5 · high» over the queue (step 6)', async () => {
  const before = plugged()
  const { calls, requests } = worker(before, { saved: found({ ...plugged(), values: { ...before.values, model: 'claude-opus-5-5', effort: 'high' } }) })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press(button('Настройки очереди'))
  assert.equal(panel.find({ type: 'Heading', text: 'Настройки очереди' })?.type, 'Heading')
  await panel.select(pick(DOES, 'модель'), 'claude-opus-5-5')
  await panel.select(pick(DOES, 'effort'), 'high')
  await panel.select(pick(REVIEWS, 'effort'), 'medium')
  await panel.press(button('Сохранить'))
  assert.deepEqual(
    calls.filter((c) => c.name === 'queue.save').map((c) => c.input),
    [{ projectId: 'p1', before: before.values, values: { ...before.values, model: 'claude-opus-5-5', effort: 'high', reviewEffort: 'medium' } }]
  )
  // Back on the queue, the confirmation over it.
  assert.ok(panel.find({ type: 'Callout', label: 'Сохранено: коммит abcdef1 в master · новые задачи — Claude · Opus 5.5 · high' }))
  assert.deepEqual(panel.summary().map((line) => line.split(' ')[0]), ['Heading', 'Callout', 'Tabs', 'Text'])
  // «по умолчанию» again: the agent alone.
  await panel.press(button('Настройки очереди'))
  await panel.select(pick(DOES, 'модель'), '(default)')
  await panel.select(pick(DOES, 'effort'), '(default)')
  await panel.press(button('Сохранить'))
  assert.ok(panel.find({ type: 'Callout', label: 'Сохранено: коммит abcdef1 в master · новые задачи — Claude' }))
  const last = calls.filter((c) => c.name === 'queue.save').at(-1)?.input as { values: FormValues }
  assert.deepEqual([last.values.model, last.values.effort], [null, null])
})

test('a save the panel did not see the end of: the confirmation the worker gives with the project, once', async () => {
  const note = { commit: '3f2a91c0d4e5b6a7980c1d2e3f4a5b6c7d8e9f01', base: 'master', fresh: false, agent: 'Claude · Opus 5.5 · high' }
  const { requests } = worker(plugged({ saved: note }))
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(panel.find({ type: 'Callout', label: 'Сохранено: коммит 3f2a91c в master · новые задачи — Claude · Opus 5.5 · high' }))
  await panel.unmount()
  const { requests: en } = worker(plugged({ saved: { ...note, agent: 'Codex' } }))
  panel = await mount(panelModule, { host: mockHost({ requests: en, settings: { language: 'en' } }) })
  assert.ok(panel.find({ type: 'Callout', label: 'Saved: commit 3f2a91c to master · new tasks — Codex' }))
})

test('a model of the config that the list has not: shown as it is, sent back unchanged with the other fields', async () => {
  const odd = plugged({ values: { ...plugged().values, agent: 'codex', model: 'vendor/model-9:beta', effort: 'ultra' } })
  const { calls, requests } = worker(odd)
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press(button('Настройки очереди'))
  assert.equal(panel.valueOf(pick(DOES, 'модель')), 'vendor/model-9:beta')
  assert.deepEqual(optionLabels(panel, pick(DOES, 'модель')), ['по умолчанию', 'Demo 2.1', 'Demo 2 mini', 'vendor/model-9:beta'])
  assert.equal(panel.valueOf(pick(DOES, 'effort')), 'ultra')
  await panel.select({ type: 'RadioGroup', label: 'Задач одновременно' }, '1')
  await panel.press(button('Сохранить'))
  const sent = calls.find((c) => c.name === 'queue.save')?.input as { values: FormValues }
  assert.deepEqual([sent.values.agent, sent.values.model, sent.values.effort, sent.values.maxInProgress], ['codex', 'vendor/model-9:beta', 'ultra', 1])
})

const OPUS: LaunchView = { agent: 'Claude', model: 'Opus 5.5', effort: 'high' }

test('«В работе»: a task this computer launched says «Claude · Opus 5.5 · high · пишет код»; another, the queue\'s agent alone', async () => {
  const launched = view({
    working: [
      { number: 41, title: 'Тёмная тема в кабинете', url: `${URL}41`, createdAt: 1, step: 'tests', since: Date.now() - 14 * MIN - 10_000 },
      { number: 42, title: 'Экспорт заказов в CSV', url: `${URL}42`, createdAt: 2, step: 'code', since: Date.now() - MIN - 10_000, launch: OPUS },
      { number: 46, title: 'Поиск', url: `${URL}46`, createdAt: 6, step: 'code', since: Date.now() - MIN - 10_000, launch: { agent: 'Codex', model: null, effort: null } }
    ]
  })
  const { requests } = worker(plugged(), { queue: { ok: true, queue: launched } })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  for (const line of ['Claude · тесты на коммите · 14 мин', 'Claude · Opus 5.5 · high · пишет код · 1 мин', 'Codex · пишет код · 1 мин'])
    assert.ok(panel.find({ type: 'Text', text: line }), line)
  assert.equal(panel.find({ type: 'Text', text: /после возобновления/ }), null)
})

test('an agent resumed without its effort or model: the mark on its card and on its screen', async () => {
  const resumed = view({
    working: [
      { number: 42, title: 'Экспорт заказов в CSV', url: `${URL}42`, createdAt: 2, step: 'code', since: Date.now() - MIN - 10_000, launch: { ...OPUS, resumed: ['effort'] } },
      { number: 46, title: 'Поиск', url: `${URL}46`, createdAt: 6, step: 'code', since: Date.now() - MIN - 10_000, launch: { agent: 'Codex', model: 'Demo 2.1', effort: 'high', resumed: ['model', 'effort'] } }
    ]
  })
  const { requests } = worker(plugged(), { queue: { ok: true, queue: resumed } })
  requests['queue.task'] = () => taskOf({ number: 42, launch: { ...OPUS, resumed: ['effort'] } })
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(panel.find({ type: 'Text', text: '⚠ после возобновления — effort по умолчанию' }))
  assert.ok(panel.find({ type: 'Text', text: '⚠ после возобновления — модель и effort по умолчанию' }))
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  assert.ok(panel.find({ type: 'Text', text: 'Claude · Opus 5.5 · high · ветка agent/issue-47' }))
  assert.ok(panel.find({ type: 'Text', text: '⚠ после возобновления — effort по умолчанию' }))
})

test('screen A3 and A4 name the agent with the model and effort of its launch; without them the agent alone', async () => {
  const { requests } = taskWorker(taskOf({ launch: OPUS }))
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  assert.ok(panel.find({ type: 'Text', text: 'Claude · Opus 5.5 · high · ветка agent/issue-47' }))
  await panel.unmount()
  const { requests: plain } = taskWorker(taskOf({ launch: { agent: 'Claude', model: null, effort: null } }))
  panel = await mount(panelModule, { host: mockHost({ requests: plain }) })
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  assert.ok(panel.find({ type: 'Text', text: 'Claude · ветка agent/issue-47' }))
  await panel.unmount()
  const { requests: waits } = waitingWorker(waitingOf({}, { launch: OPUS }))
  panel = await mount(panelModule, { host: mockHost({ requests: waits }) })
  await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
  assert.ok(panel.find({ type: 'Text', text: /^Claude · Opus 5\.5 · high/ }))
})

test('the form in English: «Agents», «Does the tasks» and «Compares a task with its picture», «default», no language of GitHub', async () => {
  const { requests } = worker(found())
  panel = await mount(panelModule, { host: mockHost({ requests, settings: { language: 'en' } }) })
  for (const group of ['AGENTS', 'TASKS']) assert.ok(panel.find({ type: 'Text', text: group }), group)
  assert.equal(panel.valueOf({ type: 'Select', label: 'Does the tasks: agent' }), 'claude')
  assert.deepEqual(optionLabels(panel, { type: 'Select', label: 'Does the tasks: model' }), ['default', 'Fable 5.2', 'Opus 5.5', 'Sonnet 5.5', 'Haiku 5.5'])
  assert.equal(panel.valueOf({ type: 'Select', label: 'Compares a task with its picture · before it is enqueued: agent' }), 'codex')
  await panel.toggle({ type: 'Collapsible', label: 'More' })
  assert.ok(panel.find({ type: 'Field', label: 'Workspace setup' }))
  assert.equal(panel.find({ text: /Language of texts/ }), null)
})

// --- «Готовность к работе ИИ» (task #125) -----------------------------------------------------------------------------

/** 14:32 today, on this computer's clock. */
const CHECKED = (() => {
  const d = new Date()
  d.setHours(14, 32, 0, 0)
  return d.getTime()
})()

const VERDICT = heldVerdict(CHECKED)
const READY = readyVerdict(CHECKED)

const texts = (p: TestPanel) => p.findAll({ type: 'Text' }).map((e) => e.text)

test('«Готовность к работе ИИ · этот компьютер» not checked yet: «Ещё не проверялась», «Проверить с агентом» opens the agent of the project; a launch that fails says why', async () => {
  const { requests } = worker(plugged())
  const asked: unknown[] = []
  requests['queue.readinessCheck'] = (input) => {
    asked.push(input)
    return { opened: true }
  }
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(panel.find({ type: 'Text', text: 'Готовность к работе ИИ' }))
  assert.ok(panel.find({ type: 'Text', text: /^Ещё не проверялась\. Агент проверит компьютер, MCP-серверы и проекты очереди/ }))
  assert.equal(panel.find({ type: 'Text', text: /^проверил агент/ }), null)
  await panel.press(button('🤖 Проверить с агентом'))
  assert.deepEqual(asked, [{ projectId: 'p1' }])
  assert.ok(panel.find({ type: 'Text', text: 'Агент проверки открыт в основной копии my-shop: отвечайте на его вопросы там. Итог появится здесь.' }))
  // Nothing holds the queue of a project never checked: its tasks as before.
  assert.equal(panel.find({ type: 'Callout', label: /Проект не готов к работе ИИ/ }), null)
  assert.ok(panel.find({ type: 'Text', text: 'следующая' }))
  panel.unmount()
  requests['queue.readinessCheck'] = () => {
    throw hostError('internal_error', 'в Orca нет рабочего места основной копии my-shop (/work/my-shop)')
  }
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  await panel.press(button('🤖 Проверить с агентом'))
  assert.ok(panel.find({ type: 'Text', text: /^Агент проверки не запустился: .*нет рабочего места основной копии my-shop/ }))
  assert.deepEqual(panel.errors, [])
})

test('after a check: its time, «Компьютер», «MCP-серверы», a row per project with ✓, ⚠ or ✗ and its reasons; «Проверить снова с агентом»; it shows as soon as the worker keeps it', async () => {
  const { requests } = worker(plugged())
  const asked: unknown[] = []
  requests['queue.readinessCheck'] = (input) => {
    asked.push(input)
    return { opened: true }
  }
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.ok(panel.find(button('🤖 Проверить с агентом')))
  await storage.set(READINESS_KEY, VERDICT as unknown as JsonValue)
  await panel.settled()
  assert.equal(panel.find(button('🤖 Проверить с агентом')), null)
  const shown = texts(panel)
  for (const line of [
    'проверил агент · 14:32',
    'Компьютер',
    'Docker не отвечает',
    'MCP-серверы',
    'Проекты · 1 ✗ · 1 ⚠ · 1 ✓',
    'my-shop',
    'нет подготовки рабочего места',
    'Docker не отвечает · компьютер',
    'crm',
    '⚠ так задумано: Boost смотрит в основную копию',
    'bot'
  ])
    assert.ok(shown.includes(line), `${line} in ${JSON.stringify(shown)}`)
  // ✗ first, then ⚠, then ✓; one ready project is a row of its own.
  assert.ok(shown.indexOf('my-shop') < shown.indexOf('crm') && shown.indexOf('crm') < shown.indexOf('bot'))
  assert.equal(panel.find({ type: 'Collapsible', label: /готов/ }), null)
  // The plaque over the queue of my-shop: the reasons, only agent:readiness is taken, its own «Проверить снова».
  const plaque = panel.find({ type: 'Callout', label: 'Проект не готов к работе ИИ — задачи на этом компьютере не берутся' })
  assert.ok(plaque)
  assert.equal(plaque.props.tone, 'danger')
  assert.ok(panel.find({ type: 'Text', text: 'Берётся только задача с меткой agent:readiness.' }))
  const again = panel.findAll(button('🤖 Проверить снова с агентом'))
  assert.equal(again.length, 2)
  await panel.press(button('🤖 Проверить снова с агентом'))
  assert.deepEqual(asked, [{ projectId: 'p1' }])
  // «Показать проект crm» opens crm in the panel.
  assert.equal(panel.find({ type: 'IconButton', label: 'Показать проект crm' })?.props.tooltip, 'crm')
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
})

test('the queue of a project with ✗: its tasks «ждёт готовности проекта», a task agent:readiness with its badge goes on; a merged one that fixed its reasons «✗ my-shop снят»', async () => {
  const mergedAt = new Date(new Date().setHours(15, 2, 0, 0)).getTime()
  const fixed: Verdict = {
    ...VERDICT,
    projects: [
      {
        ...VERDICT.projects[0],
        reasons: [{ ...VERDICT.projects[0].reasons[0], fixedBy: 46, fixedAt: mergedAt }, VERDICT.projects[0].reasons[1]]
      },
      ...VERDICT.projects.slice(1)
    ]
  }
  const queued = view({
    queued: [
      { number: 44, title: 'Письмо о доставке', url: `${URL}44`, createdAt: 4, next: false, waits: [] },
      { number: 45, title: 'Скидка по промокоду', url: `${URL}45`, createdAt: 5, next: false, waits: ['#44'] },
      { number: 47, title: 'Рабочее место для ИИ', url: `${URL}47`, createdAt: 7, next: true, waits: [], readiness: true }
    ],
    merged: [{ number: 46, title: 'Рабочее место для ИИ', url: `${URL}46`, createdAt: 0, mergedAt, readiness: true }]
  })
  const { requests } = worker(plugged(), { queue: { ok: true, queue: queued } })
  panel = await mount(panelModule, { host: mockHost({ requests, storage: { [READINESS_KEY]: fixed as unknown as JsonValue } }) })
  const shown = texts(panel)
  for (const line of ['ждёт готовности проекта', 'ждёт готовности проекта · ждёт #44', 'следующая', 'PR влит · 15:02 · ✗ my-shop снят', 'исправлено задачей #46 · 15:02', 'Docker не отвечает · компьютер'])
    assert.ok(shown.includes(line), `${line} in ${JSON.stringify(shown)}`)
  assert.equal(textsOf(panel, 'Badge').filter((b) => b === 'agent:readiness').length, 2)
  // Still ✗ by the computer: the plaque stays, with the reason left.
  assert.ok(panel.find({ type: 'Callout', label: /^Проект не готов к работе ИИ/ }))
  // A project of the kit: the plugin does not take its tasks, nothing holds there.
  panel.unmount()
  const { requests: kit } = worker(found({ status: 'kit', sources: { baseBranch: 'config', testsFull: 'config' } }), { queue: { ok: true, queue: { ...queued, kit: true } } })
  panel = await mount(panelModule, { host: mockHost({ requests: kit, storage: { [READINESS_KEY]: fixed as unknown as JsonValue } }) })
  assert.equal(panel.find({ type: 'Callout', label: /^Проект не готов к работе ИИ/ }), null)
  assert.equal(panel.find({ type: 'Text', text: /ждёт готовности проекта/ }), null)
})

test('all rows ✓ or ⚠ «так задумано»: the card folded — «✓ Компьютер и 3 проекта готовы к работе ИИ · проверено в 14:32»; in English too', async () => {
  const { requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests, storage: { [READINESS_KEY]: READY as unknown as JsonValue } }) })
  const card = panel.find({ type: 'Collapsible', label: '✓ Компьютер и 3 проекта готовы к работе ИИ' })
  assert.ok(card, JSON.stringify(panel.findAll({ type: 'Collapsible' }).map((c) => c.label)))
  assert.equal(card.props.description, 'проверено в 14:32')
  assert.equal(panel.find({ type: 'Callout', label: /Проект не готов/ }), null)
  assert.equal(panel.find({ type: 'Text', text: 'Готовность к работе ИИ' }), null)
  await panel.toggle({ type: 'Collapsible', label: '✓ Компьютер и 3 проекта готовы к работе ИИ' })
  assert.ok(panel.find(button('🤖 Проверить снова с агентом')))
  panel.unmount()
  panel = await mount(panelModule, { host: mockHost({ requests, settings: { language: 'en' }, storage: { [READINESS_KEY]: READY as unknown as JsonValue } }) })
  assert.ok(panel.find({ type: 'Collapsible', label: '✓ The computer and 3 projects are ready for AI work' }))
})

test('a loaded check: 12 projects — the ready ones folded into «✓ 7 проектов готовы», a name of 60 characters cut with an ellipsis and whole in its tooltip, reasons of 200 characters wrapped', async () => {
  const loaded = loadedVerdict(CHECKED)
  const { requests } = worker(plugged())
  panel = await mount(panelModule, { host: mockHost({ requests, storage: { [READINESS_KEY]: loaded as unknown as JsonValue } }) })
  assert.ok(panel.find({ type: 'Text', text: 'Проекты · 4 ✗ · 1 ⚠ · 7 ✓' }))
  const group = panel.find({ type: 'Collapsible', label: '✓ 7 проектов готовы' })
  assert.ok(group)
  assert.equal(group.props.description, ['api', 'docs', 'mobile', 'landing', 'admin', 'reports', 'chat'].join(', '))
  const name = LONG_NAME
  assert.equal(name.length, 60)
  const title = panel.find({ type: 'Text', text: name })
  assert.ok(title)
  assert.equal(title.props.truncate, true)
  assert.equal(panel.find({ type: 'IconButton', label: `Показать проект ${name}` })?.props.tooltip, name)
  // The reasons: whole, never cut — they wrap.
  const reasons = panel.findAll({ type: 'Text' }).filter((e) => e.text.length >= 200)
  // Four in the card, the two of my-shop (p1, the project of the panel) again in its plaque.
  assert.equal(reasons.length, 6)
  assert.ok(reasons.every((r) => r.text.length === 200))
  for (const r of reasons) assert.notEqual(r.props.truncate, true)
  assert.equal(panel.findAll({ type: 'Text', text: 'Docker не отвечает · компьютер' }).length, 3)
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
})


// --- the version of the plugin next to the heading (task #128) -----------------------------------------------------

/** The version of this very build: orca-plugin.json `version`, read from the file, not from the code (the global URL:
 *  this file's URL is the issues' address). */
const manifestVersion = async (): Promise<string> =>
  (JSON.parse(await readFile(fileURLToPath(new globalThis.URL('../orca-plugin.json', import.meta.url)), 'utf8')) as { version: string }).version

/** «версия X.Y.Z» / «version X.Y.Z» as the panel writes it: a no-break space between the word and the number. */
const versionLine = (word: string, version: string) => `${word}\u00a0${version}`

/** The header of the panel as drawn: its row, the heading with the version, the controls (switch, picker, refresh). */
function header(p: TestPanel) {
  const root = p.tree() as TreeSnapshot
  const row = root.children?.[0] as TreeSnapshot
  const [title, controls, ...rest] = (row.children ?? []) as TreeSnapshot[]
  return { root, row, title, controls, rest }
}

/** The header with the version: right of «Agent Queue», muted and small, plain text (no frame, no badge, never cut — no
 *  `truncate`), in a row of its own that wraps, so in a narrow panel it goes under the heading whole; the controls are
 *  the next item of the header's wrapping row — beside it or under it, never over it. The version is nowhere else. */
function assertHeader(p: TestPanel, shown: string, where: string) {
  const { root, row, title, controls, rest } = header(p)
  assert.equal(root.type, 'Stack', where)
  assert.deepEqual([row.type, row.props?.wrap, row.props?.justify], ['Row', true, 'between'], where)
  assert.deepEqual(
    title,
    {
      type: 'Row',
      props: { gap: 'sm', align: 'center', wrap: true },
      children: [
        { type: 'Heading', props: { level: 2 }, children: ['Agent Queue'] },
        { type: 'Text', props: { muted: true, size: 'xs' }, children: [shown] }
      ]
    },
    where
  )
  assert.deepEqual(rest, [], where)
  if (controls !== undefined) {
    assert.equal(controls.type, 'Row', where)
    assert.ok(!JSON.stringify(controls).includes(shown), where)
  }
  assert.equal(p.findAll({ type: 'Text', text: shown }).length, 1, where)
  assert.equal(p.findAll({ text: /(версия|version)\s\d/ }).filter((e) => e.type !== 'Stack' && e.type !== 'Row').length, 1, where)
}

test('#128: right of the heading «Agent Queue» — «версия X.Y.Z», in English «version X.Y.Z»: X.Y.Z the version of orca-plugin.json of this build; muted, small, no frame', async () => {
  const version = await manifestVersion()
  assert.match(version, /^[0-9]+\.[0-9]+\.[0-9]+$/)
  for (const [language, word] of [
    ['ru', 'версия'],
    ['en', 'version']
  ]) {
    const { requests } = worker(plugged())
    panel = await mount(panelModule, { host: mockHost({ requests, settings: { language } }) })
    const shown = versionLine(word, version)
    assert.equal(shown.replace('\u00a0', ' '), `${word} ${version}`)
    assertHeader(panel, shown, language)
    // A person reads it as a muted line, not a heading, a callout or a warning: the summary is as before.
    assert.equal(panel.summary()[0], 'Heading "Agent Queue"')
    assert.ok(!panel.summary().some((line) => line.includes(version)), language)
    assert.deepEqual(panel.errors, [])
    assert.deepEqual(panel.warnings, [])
    await panel.unmount()
    panel = undefined
  }
})

test('#128: the version on every tab and screen — «Все», «Ждут», «В работе», «Очередь», the screens of a task, «Настройки очереди», a project not connected, Orca without projects', async () => {
  const shown = versionLine('версия', await manifestVersion())
  panel = await mount(panelModule, { host: mockHost({ requests: { 'queue.projects': { projects: [], current: null } } }) })
  assertHeader(panel, shown, 'no project')
  await panel.unmount()
  panel = await mount(panelModule, { host: mockHost({ requests: worker(found()).requests }) })
  assertHeader(panel, shown, 'not connected (A1)')
  await panel.unmount()

  panel = await mount(panelModule, { host: mockHost({ requests: worker(plugged()).requests }) })
  for (const tab of ['all', 'waiting', 'working', 'queued']) {
    await panel.select({ type: 'Tabs' }, tab)
    assert.equal(panel.valueOf({ type: 'Tabs' }), tab)
    assertHeader(panel, shown, tab)
  }
  // «Настройки очереди»: the form under the same header, itself without the version.
  await panel.press(button('Настройки очереди'))
  assert.ok(panel.find({ type: 'Heading', text: 'Настройки очереди' }))
  assertHeader(panel, shown, 'settings')
  await panel.unmount()

  panel = await mount(panelModule, { host: mockHost({ requests: taskWorker().requests }) })
  await panel.press({ type: 'IconButton', label: 'Шаги задачи' })
  assert.ok(panel.find({ type: 'Heading', text: '#47 Печать накладной' }))
  assertHeader(panel, shown, 'A3')
  await panel.unmount()

  panel = await mount(panelModule, { host: mockHost({ requests: waitingWorker(waitingOf()).requests }) })
  await panel.press({ type: 'IconButton', label: 'Ответить на вопрос задачи' })
  assert.ok(panel.find({ type: 'Heading', text: '#43 Фильтр по дате' }))
  assertHeader(panel, shown, 'A4')
})

test('#128: the header holds other data — one project of 7 characters, twelve with a picked name of 60 characters, in both languages: the version beside the heading, whole, apart from the switch, the picker and the refresh', async () => {
  const version = await manifestVersion()
  assert.deepEqual([SHORT_NAME.length, LONG_NAME.length, twelveProjects().length], [7, 60, 12])
  for (const [language, word, on, reload] of [
    ['ru', 'версия', 'очередь включена', 'Обновить'],
    ['en', 'version', 'queue on', 'Reload']
  ]) {
    for (const list of [oneProject(), twelveProjects()]) {
      const picked = list[0]
      const { requests } = worker(plugged({ project: { id: picked.id, name: picked.name, path: picked.path } }))
      requests['queue.projects'] = () => ({ projects: list, current: picked.id })
      panel = await mount(panelModule, { host: mockHost({ requests, settings: { language } }) })
      const where = `${language}, ${list.length} project(s), «${picked.name}»`
      assertHeader(panel, versionLine(word, version), where)
      // The controls, each in the second item of the header row: the switch, the picker with the picked project, the refresh.
      const { controls } = header(panel)
      assert.deepEqual(
        (controls.children as TreeSnapshot[]).map((c) => c.type),
        ['Switch', 'Select', 'IconButton'],
        where
      )
      assert.equal(panel.valueOf({ type: 'Switch', label: on }), true, where)
      const picker = panel.find({ type: 'Select', label: language === 'ru' ? 'Проект' : 'Project' })
      assert.equal(panel.valueOf({ type: 'Select', label: picker?.label ?? '' }), picked.id, where)
      assert.equal((picker?.props.options as { label: string }[]).length, list.length, where)
      assert.equal((picker?.props.options as { label: string }[])[0].label, picked.name, where)
      assert.ok(panel.find({ type: 'IconButton', label: reload }), where)
      assert.deepEqual(panel.errors, [], where)
      assert.deepEqual(panel.warnings, [], where)
      await panel.unmount()
      panel = undefined
    }
  }
})
