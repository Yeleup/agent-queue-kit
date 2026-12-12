// `orca plugin test` (tests/plugin.sh runs it): the panel in the language of the setting `language`; the form of
// screen A1 — «Проект ещё не подключён» filled with what the worker found, «Проверить запуском», «Подключить проект»;
// the queue of a connected project, screen A2 — the groups «Ждёт тебя», «В работе», «Очередь», «Влито сегодня», the
// filter, the step and time of a task in progress, «новая», the switch «Очередь включена»; a project of the kit, whose
// queue shows the same way and whose form opens with its values; above them, the warnings of the MCP server (the state
// the worker keeps in storage). The worker is a stand-in here (mockHost `requests`); plugin/worker.test.ts,
// plugin/queue.test.ts and plugin/project.test.ts test the worker itself.
import { afterEach, assert, hostError, mockHost, mount, test, type MockRequests, type TestPanel } from 'orca/testing'
import { settings, storage, type JsonValue } from 'orca'
import * as panelModule from './panel.tsx'
import { DATA_RULE_TEMPLATE, type FormValues } from './config.ts'
import type { CheckState, ProjectState, QueueAnswer, QueueView, SaveAnswer } from './protocol.ts'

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
    maxInProgress: null,
    afterMerge: '',
    dataRule: DATA_RULE_TEMPLATE,
    githubLanguage: 'ru'
  },
  sources: { baseBranch: 'git', testsFull: 'Makefile' },
  fixedSteps: [],
  setup: { kind: 'orca', script: 'npm ci' },
  agents: [
    { id: 'claude', label: 'Claude', installed: true },
    { id: 'codex', label: 'Codex', installed: true }
  ],
  gh: { ok: true },
  ...over
})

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
      { number: 44, title: 'Письмо о доставке', url: `${URL}44`, createdAt: 4, next: true, waits: [], deferredUntil: null },
      { number: 45, title: 'Скидка по промокоду', url: `${URL}45`, createdAt: 5, next: false, waits: ['#44'], deferredUntil: null }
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
  options: { saved?: ProjectState; save?: SaveAnswer; check?: CheckState['state']; queue?: QueueAnswer | (() => QueueAnswer) } = {}
) {
  const calls: { name: string; input: unknown }[] = []
  let state = first
  const requests: MockRequests = {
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
  assert.ok(panel.find({ type: 'Field', label: 'Подготовка нового worktree', text: /скрипт setup из orca\.yaml/ }))
  assert.ok(panel.find({ type: 'Badge', text: '✓ Orca' }))
  assert.equal(panel.valueOf({ type: 'Select', label: 'Кто делает задачи' }), 'claude')
  assert.ok(panel.find({ type: 'Badge', text: 'установлен в Orca' }))
  assert.equal(panel.valueOf({ type: 'RadioGroup', label: 'Задач одновременно' }), 'none')
  assert.deepEqual(
    (panel.find({ type: 'RadioGroup', label: 'Задач одновременно' })?.props.options as { label: string }[]).map((o) => o.label),
    ['1', '2', '3', 'без ограничения']
  )
  // «Дополнительно» is folded: its fields show once it is opened.
  assert.equal(panel.find({ type: 'Textarea', label: 'После слияния' }), null)
  await panel.toggle({ type: 'Collapsible', label: 'Дополнительно' })
  assert.ok(panel.find({ type: 'Textarea', label: 'После слияния' }))
  assert.equal(panel.valueOf({ type: 'Textarea', label: 'Чего нельзя писать в задачах' }), DATA_RULE_TEMPLATE)
  assert.equal(panel.valueOf({ type: 'RadioGroup', label: 'Язык текстов в GitHub' }), 'ru')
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
  await panel.select({ type: 'Select', label: 'Кто делает задачи' }, 'codex')
  await panel.select({ type: 'RadioGroup', label: 'Задач одновременно' }, '2')
  await panel.toggle({ type: 'Collapsible', label: 'Дополнительно' })
  await panel.type({ type: 'Textarea', label: 'После слияния' }, 'make migrate')
  await panel.select({ type: 'RadioGroup', label: 'Язык текстов в GitHub' }, 'en')
  await panel.press(button('Подключить проект'))
  const expected: FormValues = {
    ...found().values,
    testsFull: 'make check',
    agent: 'codex',
    maxInProgress: 2,
    afterMerge: 'make migrate',
    githubLanguage: 'en'
  }
  assert.deepEqual(
    calls.filter((c) => c.name === 'queue.save').map((c) => c.input),
    [{ projectId: 'p1', before: null, values: expected }]
  )
  // Connected: the panel shows the project's queue (screen A2) and the switch of the plugin's queue.
  assert.deepEqual(panel.summary(), [
    'Heading "Agent Queue"',
    'Callout success "Подключено: коммит abcdef1 в master."',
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
  assert.ok(panel.find({ type: 'Badge', text: '✓ из config.json' }))
  assert.ok(panel.find({ type: 'Field', label: 'Подготовка нового worktree', text: /worktree_setup из config\.json.*make setup/ }))
  await panel.toggle({ type: 'Collapsible', label: 'Дополнительно' })
  assert.equal(panel.valueOf({ type: 'Textarea', label: 'После слияния' }), 'make migrate')
  assert.ok(panel.find({ type: 'Code', text: /composer install/ }))
  assert.equal(panel.find(button('Подключить проект')), null)
  await panel.select({ type: 'RadioGroup', label: 'Задач одновременно' }, '3')
  await panel.press(button('Сохранить'))
  assert.deepEqual(
    calls.filter((c) => c.name === 'queue.save').map((c) => c.input),
    [{ projectId: 'p1', before: before.values, values: { ...before.values, maxInProgress: 3 } }]
  )
  assert.ok(panel.find({ type: 'Callout', label: 'Сохранено: коммит abcdef1 в master.' }))
  assert.ok(panel.find(button('Настройки очереди')))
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

const plugged = () => found({ status: 'plugin', sources: { baseBranch: 'config', testsFull: 'config' } })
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
  assert.deepEqual(textsOf(panel, 'Badge'), ['ответить'])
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
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь включена' }), false)
  await panel.toggle({ type: 'Switch', label: 'очередь включена' })
  assert.deepEqual(calls.filter((c) => c.name === 'queue.setEnabled').map((c) => c.input).slice(-1), [{ projectId: 'p1', enabled: true }])
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь включена' }), true)
})

test('a queue switched off on this computer opens with the switch off; a switch the worker refuses goes back', async () => {
  const { requests } = worker(plugged(), { queue: { ok: true, queue: view({ enabled: false }) } })
  requests['queue.setEnabled'] = () => {
    throw hostError('timeout', 'no answer')
  }
  panel = await mount(panelModule, { host: mockHost({ requests }) })
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь включена' }), false)
  await panel.toggle({ type: 'Switch', label: 'очередь включена' })
  assert.equal(panel.valueOf({ type: 'Switch', label: 'очередь включена' }), false)
})

test('«новая»: a task that was not in the list the panel showed the time before', async () => {
  const { requests } = worker(plugged())
  // The previous opening showed every task but #42.
  const host = mockHost({ requests, storage: { 'seen:p1': [43, 41, 44, 45, 38, 39] } })
  panel = await mount(panelModule, { host })
  assert.deepEqual(textsOf(panel, 'Badge'), ['ответить', 'новая'])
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
  assert.deepEqual(textsOf(panel, 'Badge'), ['ответить'])
  const next = view()
  next.queued = [...next.queued, { number: 46, title: 'Отчёт по складу', url: `${URL}46`, createdAt: 6, next: false, waits: [], deferredUntil: null }]
  await panel.post('queue.list.changed', { projectId: 'p1', answer: { ok: true, queue: next } })
  assert.deepEqual(textsOf(panel, 'Badge'), ['ответить', 'новая'])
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
  assert.deepEqual(textsOf(panel, 'Badge'), ['answer'])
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
  server: { state: 'failed', url: 'http://127.0.0.1:28647/mcp', reason: 'port 28647 of 127.0.0.1 is in use by another program', at: 1 },
  fallbacks: [{ project: '/home/someone/shop', name: 'shop', kind: 'server', detail: 'port 28647 of 127.0.0.1 is in use by another program', at: 2, files: ['CLAUDE.md', 'AGENTS.md'] }]
}

test('a working MCP server: no warning above «Проект не подключён»', async () => {
  panel = await mount(panelModule, { host: mockHost({ requests: NONE, storage: { mcp: { server: { state: 'running', url: 'http://127.0.0.1:28647/mcp', at: 1 }, fallbacks: [] } } }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'EmptyState "Проект не подключён"'])
})

test('the server did not start and the rule went to a project as a file: the panel warns, with the files and the reason', async () => {
  panel = await mount(panelModule, { host: mockHost({ requests: NONE, storage: { mcp: FAILED } }) })
  assert.deepEqual(panel.summary(), [
    'Heading "Agent Queue"',
    'Callout warning "MCP-сервер agent-queue не запустился"',
    'Callout warning "Правило очереди записано файлом: shop"',
    'EmptyState "Проект не подключён"'
  ])
  assert.ok(panel.find({ text: /port 28647 of 127\.0\.0\.1 is in use/ }))
  assert.ok(panel.find({ text: 'Записано, не закоммичено: CLAUDE.md, AGENTS.md' }))
  assert.ok(panel.find({ text: /^MCP-сервер не запустился: port 28647/ }))
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
})

test('Claude did not connect in time (English), and a project whose files could not be written', async () => {
  const state: JsonValue = {
    server: { state: 'running', url: 'http://127.0.0.1:28647/mcp', at: 1 },
    fallbacks: [
      { project: '/home/someone/shop', name: 'shop', kind: 'connect', at: 2, files: [] },
      { project: '/home/someone/blog', name: 'blog', kind: 'connect', at: 3, files: [], error: 'CLAUDE.md: markers out of order' }
    ]
  }
  panel = await mount(panelModule, { host: mockHost({ requests: NONE, settings: { language: 'en' }, storage: { mcp: state } }) })
  assert.deepEqual(panel.summary(), [
    'Heading "Agent Queue"',
    'Callout warning "The rule of the queue written as a file: shop"',
    'Callout warning "The rule of the queue written as a file: blog"',
    'EmptyState "Project not connected"'
  ])
  assert.ok(panel.find({ text: /^Claude, launched by Orca in the project, did not connect/ }))
  assert.ok(panel.find({ text: 'The files held the rule already.' }))
  assert.ok(panel.find({ text: 'Not written: CLAUDE.md: markers out of order' }))
})

test('the warning appears in an open panel as soon as the worker records it', async () => {
  const host = mockHost({ requests: NONE })
  panel = await mount(panelModule, { host })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'EmptyState "Проект не подключён"'])
  await storage.set('mcp', FAILED)
  await panel.settled()
  assert.ok(panel.find({ type: 'Callout', label: 'MCP-сервер agent-queue не запустился' }))
})
