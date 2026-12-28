// `orca plugin check` renders the panel once per scenario, each with the worker on a fresh host, and fails on a scenario
// that does not draw: Orca without git projects in the default language and in each language of the setting
// `language`; the form «Проект ещё не подключён» of screen A1 — the groups «Агенты» and «Задачи», «Дополнительно»
// folded —, also with «Claude › Opus 5.5 › high» chosen for «Делает задачи»; the queue of a connected project, screen
// A2, in both languages; the queue after «Сохранить» (step 6 of the picture of task #104): «Сохранено: коммит … в
// master · новые задачи — Claude · Opus 5.5 · high» and the task in progress «Claude · Opus 5.5 · high · пишет код», and
// a task whose agent was resumed without its effort; a project of the kit with «Перевести на плагин» and what the move
// will do — the kit's rule out of CLAUDE.md and AGENTS.md with nothing in its place (task #122), in both languages, and
// no line about the rule when the files do not hold it; a project of the plugin whose files hold the old full copy of
// the rule — no plaque over its queue any more (task #122); the plaques of a commit of the rule over the queue —
// «Правило убрано: коммит … в …» of a press no panel showed, «Правило не убрано» with «Повторить» of a commit left
// unpushed, and «Правило обновлено», «Правило не обновлено», «Правило записано», «Правило не записано» of a commit of
// an earlier version —, in both languages (the field «Правило очереди в файлах проекта» itself opens with «Настройки
// очереди», a press no check makes: plugin/panel.test.tsx presses through it); a computer
// where the project cannot be prepared (task #108): the card «На этом компьютере проект не подготовить» over the queue,
// its switch off and the task back in the queue «вернулась с …», in both languages (the steps of a task stopped by its
// setup or by Claude Code's first screen open with «Шаги задачи», a press no check makes: plugin/panel.test.tsx); a
// computer without gh; the card «Готовность к работе ИИ» of the picked project (task #125, one project since task
// #132) — not checked yet over every queue above, my-shop ✗ (red, «Задачи my-shop на этом компьютере не берутся…», its
// tasks «ждёт готовности проекта», «Проект готовит задача #47» with «Проверить снова», one merged «✗ my-shop снят»), the
// agent of the check waiting for «Утверждаю», ready — the card folded with «✗ снят задачей #46 в 15:02» —, a project
// without the command of the full tests (✗ «Нет команды тестов», its tasks «ждёт команды тестов»), an empty project (⚠
// «Проект пустой», its tasks one at a time), and the loaded frame — the project named with 60 characters (and with 60
// letters without a hyphen), «Компьютер» with 2 reasons, «Проект» with 5 (one of 200 characters), 12 tasks «ждёт
// готовности проекта», one titled with 120 characters (and with 120 without a space) —, in both languages (the verdict as
// the worker keeps it in the plugin's storage, plugin/fixtures/readiness.ts); the project ✗ by a setup Orca skipped
// (task #138) — named with 100 letters without a break, «Проект» with 1 reason and with 5 of up to 200 characters, a
// task titled with 120 characters without a space —, in both languages (the screen of a task stopped by that skip opens
// with «Шаги задачи», a press no check makes: plugin/panel.test.tsx); the form without a test command found —
// the field may stay empty, «Подключить проект» available — in both languages; the version of the plugin right of the heading
// «Agent Queue» (task #128) — in every scenario, and with other data in the header: one project with a name of 7
// characters, and twelve with the picked one named with 60 characters (plugin/fixtures/projects.ts), in both languages;
// the agent that stands while its task is in progress (task #142) — the queue with one task, in progress whose agent
// stopped with an error («⚠ агент остановился с ошибкой в 14:07 — плагин продолжит сам») or waiting over its background
// command, and the loaded frame: the project named with 60 characters (and 60 letters without a hyphen), 12 tasks — the
// three reasons of «Ждёт тебя» and a question, four warnings of «В работе» of today and the day before, four queued —,
// titles of 120 characters (and 120 without a space) —, in both languages (the step of A3 with an error of 200
// characters and «Ждёт тебя» with a last message of 1500 open with a press no check makes: plugin/panel.test.tsx);
// the background command of an agent hung or is gone and the plugin went on by itself (task #159,
// plugin/fixtures/commands.ts) — the queue with one task («⚠ фоновая команда шла больше часа — плагин сам продолжил
// агента в 00:01», «⚠ фоновой команды больше нет — …») and the loaded frame: the project named with 60 and with 100
// characters (with and without a break), 12 tasks, both causes of today and the day before beside an agent with an error,
// titles of 120 characters (and 120 without a space) —, in both languages (the step and «Ждёт тебя» with the time of the
// attempt before open with a press no check makes: plugin/panel.test.tsx).
// The worker's answers about a project, its queue, its move and its rule are stand-ins (`requests`, invented tasks): a
// check never runs git or gh on this computer.
import { defineCheck } from 'orca/testing'
import { DATA_RULE_TEMPLATE } from './config.ts'
import { CLAUDE_EFFORTS, CLAUDE_MODELS } from './models.ts'
import type { LaunchView, MovePlan, ProjectChoice, ProjectState, QueueAnswer, QueueView, RulePlan } from './protocol.ts'
import type { Verdict } from './readiness.ts'
import { dayBefore, loadedWentOn, oneWentOn, todayAt } from './fixtures/commands.ts'
import { oneProject, twelveProjects } from './fixtures/projects.ts'
import {
  HUNDRED_NAME,
  HUNDRED_SPACED_NAME,
  LONG_NAME,
  LONG_TITLE,
  SCRIPT_14,
  SCRIPT_4,
  SOLID_NAME,
  SOLID_TITLE,
  heldVerdict,
  loadedVerdict,
  readyVerdict,
  skippedVerdict,
  storageOf
} from './fixtures/readiness.ts'
import { APPROVALS_KEY } from './consent.ts'

const NONE = { 'queue.projects': { projects: [], current: null } }
const PROJECT = { id: 'p1', name: 'my-shop', path: '/work/my-shop' }

const found: ProjectState = {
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
    { id: 'codex', label: 'Codex', installed: true }
  ],
  // Claude's list, and an invented list of Codex (the real one is read from this computer's Codex).
  models: {
    claude: { models: [...CLAUDE_MODELS], efforts: [...CLAUDE_EFFORTS] },
    codex: { models: [{ id: 'demo-model-2.1', label: 'Demo 2.1' }, { id: 'demo-model-2-mini', label: 'Demo 2 mini' }], efforts: ['low', 'medium', 'high'] }
  },
  gh: { ok: true }
}
/** «Claude › Opus 5.5 › high» of «Делает задачи». */
const chosen: ProjectState = { ...found, values: { ...found.values, model: 'claude-opus-5-5', effort: 'high' } }
/** What this computer launched a task with. */
const OPUS: LaunchView = { agent: 'Claude', model: 'Opus 5.5', effort: 'high' }

const MIN = 60_000
const NOW = Date.now()
const ISSUE = 'https://github.com/acme/my-shop/issues/'
const today = (h: number, m: number) => new Date(new Date(NOW).setHours(h, m, 0, 0)).getTime()
/** Task #44 went back to the queue from this computer, where the project's setup never passed (invented). */
const unprepared = (answer: QueueAnswer): QueueAnswer => {
  if (!answer.ok) return answer
  const [first, ...rest] = answer.queue.queued
  return {
    ok: true,
    queue: {
      ...answer.queue,
      enabled: false,
      unprepared: { number: first.number, title: first.title, code: 1, at: NOW - 2 * MIN },
      queued: [{ ...first, returnedFrom: 'plugin:0a1b2c3d' }, ...rest]
    }
  }
}
const queue = (kit: boolean, launch: LaunchView | null = null): QueueAnswer => {
  const view: QueueView = {
    projectId: 'p1',
    repo: 'acme/my-shop',
    kit,
    agent: 'Claude',
    enabled: true,
    readAt: NOW,
    waiting: [{ number: 43, title: 'Фильтр по дате', url: `${ISSUE}43`, createdAt: 3, since: NOW - 5 * MIN }],
    working: [
      { number: 41, title: 'Тёмная тема в кабинете', url: `${ISSUE}41`, createdAt: 1, step: 'tests', since: NOW - 14 * MIN },
      { number: 42, title: 'Экспорт заказов в CSV', url: `${ISSUE}42`, createdAt: 2, step: 'code', since: NOW - MIN, ...(launch ? { launch } : {}) }
    ],
    queued: [
      { number: 44, title: 'Письмо о доставке', url: `${ISSUE}44`, createdAt: 4, next: true, waits: [] },
      { number: 45, title: 'Скидка по промокоду', url: `${ISSUE}45`, createdAt: 5, next: false, waits: ['#44'] }
    ],
    merged: [
      { number: 38, title: 'Кнопка «Повторить заказ»', url: `${ISSUE}38`, createdAt: 0, mergedAt: today(9, 40) },
      { number: 39, title: 'Поиск по артикулу', url: `${ISSUE}39`, createdAt: 0, mergedAt: today(11, 15) }
    ]
  }
  return { ok: true, queue: view }
}

const project = (state: ProjectState, rule: RulePlan = rulePlan(null), launch: LaunchView | null = null, move: MovePlan = movePlan(state.status === 'kit')) => ({
  'queue.projects': {
    projects: [
      { ...PROJECT, connected: state.status !== 'none' },
      { id: 'p2', name: 'blog', path: '/work/blog', connected: false }
    ],
    current: 'p1'
  },
  'queue.project': state,
  'queue.checkState': null,
  'queue.list': queue(state.status === 'kit', launch),
  'queue.setEnabled': { enabled: true },
  'queue.movePlan': move,
  'queue.rulePlan': rule
})
/** What «Перевести на плагин» will do: the kit's automation off, the kit's rule out of `kitRule` (by default both files),
 *  the kit's setup into orca.yaml. */
const movePlan = (kit: boolean, kitRule: string[] = kit ? ['CLAUDE.md', 'AGENTS.md'] : []): MovePlan => ({
  projectId: 'p1',
  moved: !kit,
  blocked: null,
  automation: { name: 'my-shop: очередь агентов', found: true, enabled: kit },
  entryRule: 'files',
  kitRule,
  setup: { kind: 'add', command: 'make setup' },
  record: null,
  pending: false
})
const plugged: ProjectState = { ...found, status: 'plugin', sources: { baseBranch: 'config', testsFull: 'config' } }
/** Step 6 of the picture: the queue right after «Сохранить» with «Claude › Opus 5.5 › high» (an invented commit). */
const saved: ProjectState = {
  ...plugged,
  values: chosen.values,
  saved: { commit: '3f2a91c0d4e5b6a7980c1d2e3f4a5b6c7d8e9f01', base: 'master', fresh: false, agent: 'Claude · Opus 5.5 · high' }
}
/** The rule in the files of my-shop: by default the short block an earlier version wrote in both files (the field
 *  offers «Убрать правило»), and a commit of the rule this computer made (invented commits). */
const RULE_FILES = ['CLAUDE.md', 'AGENTS.md']
const rulePlan = (record: RulePlan['record'], blocks: RulePlan['blocks'] = RULE_FILES.map((file) => ({ file, kind: 'short' }))): RulePlan => ({
  projectId: 'p1',
  base: 'master',
  entryRule: 'files',
  blocks,
  kit: false,
  broken: null,
  record
})
/** The files hold the old full copy: no plaque over the queue, the field offers «Убрать правило». */
const ruleOld = rulePlan(
  null,
  RULE_FILES.map((file) => ({ file, kind: 'old' }))
)
/** «Убрать правило» done while no panel showed it, and its commit left unpushed; commits of «Обновить правило» and
 *  «Записать правило» an earlier version made, done or left unpushed. */
const REMOVED = '4d2e6f8a0b1c3d5e7f9a1b2c3d4e5f6a7b8c9d0e'
const UPDATED = '7b3f0d1c2e4a5968b7c6d5e4f3a2b1c0d9e8f7a6'
const WRITTEN = '8e1f3a5b7c9d0e2f4a6b8c0d1e3f5a7b9c1d3e5f'
const ruleDone = (action: 'remove' | 'update' | 'write', commit: string) =>
  rulePlan({ action, stage: 'done', commit, base: 'master', files: RULE_FILES, at: NOW, error: null }, action === 'remove' ? [] : undefined)
const ruleUnpushed = (action: 'remove' | 'update' | 'write', commit: string) =>
  rulePlan({ action, stage: 'push', commit, base: 'master', files: RULE_FILES, at: NOW, error: { code: 'push', detail: 'Could not resolve host', commit } }, action === 'remove' ? [] : undefined)
/** The queue of my-shop held by its ✗ (task #125): #46 «Рабочее место для ИИ» merged at 15:02 fixed the reason of the
 *  project, #47 agent:readiness queued next — «Проект готовит задача #47» —, the other tasks wait for a new check where
 *  Docker answers. */
const CHECKED = NOW - 18 * MIN
const fixedHeld = (): Verdict => {
  const v = heldVerdict(CHECKED)
  const [first, ...rest] = v.project.reasons
  return { ...v, project: { ...v.project, reasons: [{ ...first, fixedBy: 46, fixedAt: today(15, 2) }, ...rest] } }
}
/** Ready, after #46 fixed its ✗ at 15:02: the card folded with «✗ снят задачей #46 в 15:02». */
const fixedReady = (): Verdict => {
  const v = readyVerdict(CHECKED)
  return { ...v, project: { ...v.project, reasons: [{ mark: 'bad', text: 'нет подготовки рабочего места', source: 'project', fixedBy: 46, fixedAt: today(15, 2) }, ...v.project.reasons] } }
}
/** The agent of the check showed its picture and waits for «Утверждаю». */
const awaiting = (): Verdict => ({ ...heldVerdict(CHECKED), awaiting: { terminalId: 'term-check', workspaceId: 'w-main', since: CHECKED } })
const heldQueue = (): QueueAnswer => {
  const answer = queue(false)
  if (!answer.ok) return answer
  return {
    ok: true,
    queue: {
      ...answer.queue,
      queued: [
        { ...answer.queue.queued[0], next: false },
        answer.queue.queued[1],
        { number: 47, title: 'Рабочее место для ИИ', url: `${ISSUE}47`, createdAt: 7, next: true, waits: [], readiness: true }
      ],
      merged: [...answer.queue.merged, { number: 46, title: 'Рабочее место для ИИ', url: `${ISSUE}46`, createdAt: 0, mergedAt: today(15, 2), readiness: true }]
    }
  }
}
/** The queue of a project whose base branch names no command of the full tests (task #132): its tasks wait for it. */
const noTestsQueue = (): QueueAnswer => {
  const answer = queue(false)
  if (!answer.ok) return answer
  return { ok: true, queue: { ...answer.queue, waiting: [], working: [], base: { tests: false, empty: false, only: [] } } }
}
/** An empty project without the command: its first task in progress, the next one waits — one at a time. */
const emptyQueue = (): QueueAnswer => {
  const answer = queue(false)
  if (!answer.ok) return answer
  const [first] = answer.queue.working
  return {
    ok: true,
    queue: {
      ...answer.queue,
      waiting: [],
      working: [first],
      queued: answer.queue.queued.map((t) => ({ ...t, waits: [] })),
      merged: [],
      base: { tests: false, empty: true, only: ['LICENSE', 'README.md'] }
    }
  }
}
/** The loaded frame: 12 tasks «ждёт готовности проекта», one titled with 120 characters, and #14 «Рабочее место для ИИ»
 *  of the check in progress. */
const loadedQueue = (title: string): QueueAnswer => {
  const answer = queue(false)
  if (!answer.ok) return answer
  const titles = ['Страница контактов', title, 'Фильтр каталога', 'Экспорт в CSV', 'Поиск по коду', 'Промокоды', 'История заказов', 'Статусы заказа', 'Пункты выдачи', 'Отзывы', 'Сравнение', 'Подписка на цену']
  return {
    ok: true,
    queue: {
      ...answer.queue,
      waiting: [],
      working: [{ number: 14, title: 'Рабочее место для ИИ', url: `${ISSUE}14`, createdAt: 0, step: 'tests', since: NOW - 22 * MIN, readiness: true }],
      queued: titles.map((t, k) => ({ number: k + 1, title: t, url: `${ISSUE}${k + 1}`, createdAt: k + 1, next: k === 0, waits: [] })),
      merged: []
    }
  }
}
const readiness = (verdict: Verdict) => ({ storage: storageOf(verdict) })
/** The loaded project, picked and connected, named `name`. */
const loaded = (name: string, title: string) => {
  const state: ProjectState = { ...plugged, project: { id: 'p1', name, path: `/work/${name}` } }
  const projects = { projects: [{ id: 'p1', name, path: `/work/${name}`, connected: true }, { id: 'p2', name: 'blog', path: '/work/blog', connected: false }], current: 'p1' }
  return { ...readiness(loadedVerdict(CHECKED, name)), requests: { ...project(state), 'queue.projects': projects, 'queue.list': loadedQueue(title) } }
}
/** The project named with 100 letters without a break, ✗ by the setup Orca skipped (task #138): «Проект» with 1 reason
 *  or 5, its queue held, one task titled with 120 characters without a space, no task of the preparation yet. */
const skipped = (reasons: 1 | 5) => {
  const state: ProjectState = { ...plugged, project: { id: 'p1', name: HUNDRED_NAME, path: `/work/${HUNDRED_NAME}` } }
  const projects = { projects: [{ id: 'p1', name: HUNDRED_NAME, path: `/work/${HUNDRED_NAME}`, connected: true }], current: 'p1' }
  // No task of the preparation open: the card offers «🤖 Подготовить с ИИ».
  const answer = loadedQueue(SOLID_TITLE)
  const list: QueueAnswer = answer.ok ? { ok: true, queue: { ...answer.queue, working: [] } } : answer
  return { ...readiness(skippedVerdict(CHECKED, reasons)), requests: { ...project(state), 'queue.projects': projects, 'queue.list': list } }
}
/** Task #142, the queue with one task: in progress, its agent stopped with an error at 14:07 today — or waiting for its
 *  owner over its background command. */
const oneStalled = (kind: 'working' | 'waiting'): QueueAnswer => {
  const answer = queue(false)
  if (!answer.ok) return answer
  const task = { number: 231, title: 'Учёт возвратной тары', url: `${ISSUE}231`, createdAt: 1 }
  return {
    ok: true,
    queue: {
      ...answer.queue,
      waiting: kind === 'waiting' ? [{ ...task, since: NOW - 4 * MIN, stall: 'command' }] : [],
      working: kind === 'working' ? [{ ...task, step: 'code', since: NOW - 31 * MIN, launch: OPUS, failedAt: today(14, 7) }] : [],
      queued: [],
      merged: []
    }
  }
}
/** Task #142, the loaded frame: 12 tasks — waiting for the owner over a background command, after a turn without its
 *  report, after three errors, and one that asks; four in progress whose agent stopped with an error (today, the day
 *  before); four in the queue —, the titles of two of each group `title` (120 characters, with spaces or without). */
const loadedStalls = (title: string): QueueAnswer => {
  const answer = queue(false)
  if (!answer.ok) return answer
  const task = (n: number, t: string) => ({ number: n, title: t, url: `${ISSUE}${n}`, createdAt: n })
  const yesterday = today(14, 7) - 24 * 3600_000
  return {
    ok: true,
    queue: {
      ...answer.queue,
      waiting: [
        { ...task(201, title), since: NOW - 17 * 60 * MIN - 42 * MIN, stall: 'command' },
        { ...task(202, 'Бонусы за отзывы курьеру'), since: NOW - (24 + 5) * 60 * MIN, stall: 'idle' },
        { ...task(203, title), since: NOW - 27 * MIN, stall: 'errors' },
        { ...task(204, 'Отзывы о товаре'), since: NOW - 7 * MIN }
      ],
      working: [
        { ...task(205, title), step: 'code', since: NOW - 31 * MIN, launch: OPUS, failedAt: yesterday },
        { ...task(206, 'Напоминание о брошенной корзине'), step: 'code', since: NOW - 16 * MIN, launch: OPUS, failedAt: today(14, 7) },
        { ...task(207, title), step: 'code', since: NOW - 3 * MIN, launch: OPUS, failedAt: today(9, 5) },
        { ...task(208, 'Печать накладной'), step: 'tests', since: NOW - 9 * MIN, launch: OPUS }
      ],
      queued: [
        { ...task(209, title), next: true, waits: [] },
        { ...task(210, 'Пункты выдачи'), next: false, waits: ['#209'] },
        { ...task(211, title), next: false, waits: [] },
        { ...task(212, 'Сравнение товаров'), next: false, waits: ['#205', '#206'] }
      ],
      merged: []
    }
  }
}
/** The project named `name` (60 characters), picked and connected, with the loaded frame of task #142. */
const stalls = (name: string, title: string) => {
  const state: ProjectState = { ...plugged, project: { id: 'p1', name, path: `/work/${name}` } }
  const projects = { projects: [{ id: 'p1', name, path: `/work/${name}`, connected: true }, { id: 'p2', name: 'blog', path: '/work/blog', connected: false }], current: 'p1' }
  return { requests: { ...project(state), 'queue.projects': projects, 'queue.list': loadedStalls(title) } }
}

/** Task #159: the project named `name`, picked and connected, with the queue `list` — the plugin went on with an agent by
 *  itself over its background command. */
const wentOn = (name: string, list: QueueAnswer) => {
  const state: ProjectState = { ...plugged, project: { id: 'p1', name, path: `/work/${name}` } }
  const projects = { projects: [{ id: 'p1', name, path: `/work/${name}`, connected: true }, { id: 'p2', name: 'blog', path: '/work/blog', connected: false }], current: 'p1' }
  return { requests: { ...project(state), 'queue.projects': projects, 'queue.list': list } }
}

/** The form of a new project whose test command was not found: the field empty, «не нашёл». */
const noTests: ProjectState = { ...found, values: { ...found.values, testsFull: '' }, sources: { ...found.sources, testsFull: 'none' } }
/** The header of task #128 with other data: the projects of `list`, its first picked and connected by the plugin. */
/**
 * Task #144, the consent to the setup: the project of `name` whose base branch has the setup `script`, never prepared
 * here — the verdict `verdict` (or none), the consent kept or not (`approvedAt`), `tasks` queued (the first with a title
 * `title`), or the script not read (`unread`).
 */
const consent = (options: { name?: string; verdict?: Verdict | null; script?: string; unread?: string; approvedAt?: number; tasks?: 1 | 2 | 12; title?: string }) => {
  const name = options.name ?? 'my-shop'
  const state: ProjectState = { ...plugged, project: { id: 'p1', name, path: `/work/${name}` } }
  const projects = { projects: [{ id: 'p1', name, path: `/work/${name}`, connected: true }, { id: 'p2', name: 'blog', path: '/work/blog', connected: false }], current: 'p1' }
  const answer = queue(false)
  if (!answer.ok) throw new Error('no queue')
  const titles = [options.title ?? 'Фильтр по цене в каталоге', SOLID_TITLE, 'Экспорт в CSV', 'Поиск по коду', 'Промокоды', 'История заказов', 'Статусы заказа', 'Пункты выдачи', 'Отзывы', 'Сравнение', 'Подписка на цену', 'Страница контактов']
  const queued = titles.slice(0, options.tasks ?? 2).map((t, k) => ({ number: 14 + k, title: t, url: `${ISSUE}${14 + k}`, createdAt: k + 1, next: k === 0, waits: [] }))
  const setup = options.unread !== undefined ? { kind: 'unread' as const, why: options.unread, prepared: false } : { kind: 'script' as const, text: options.script ?? SCRIPT_4, prepared: false }
  const list: QueueAnswer = { ok: true, queue: { ...answer.queue, waiting: [], working: [], merged: [], queued, setup } }
  const verdict = options.verdict === undefined ? readyVerdict(CHECKED, { projectId: 'p1', name, path: `/work/${name}` }) : options.verdict
  const storage = {
    ...(verdict === null ? {} : storageOf(verdict)),
    ...(options.approvedAt !== undefined ? { [APPROVALS_KEY]: { p1: { at: options.approvedAt } } as never } : {})
  }
  return { storage, requests: { ...project(state), 'queue.projects': projects, 'queue.list': list } }
}
const en = <T extends object>(scenario: T) => ({ settings: { language: 'en' }, ...scenario })
const header = (list: ProjectChoice[]) => {
  const [first] = list
  const state: ProjectState = { ...plugged, project: { id: first.id, name: first.name, path: first.path } }
  return { ...project(state), 'queue.projects': { projects: list, current: first.id } }
}
const kitState: ProjectState = { ...found, status: 'kit', sources: { baseBranch: 'config', testsFull: 'config' }, setup: { kind: 'kit-run', command: 'make setup' } }

export default defineCheck({
  default: { requests: NONE },
  ru: { settings: { language: 'ru' }, requests: NONE },
  en: { settings: { language: 'en' }, requests: NONE },
  connect: { requests: project(found) },
  'connect en': { settings: { language: 'en' }, requests: project(found) },
  'connect opus high': { requests: project(chosen) },
  'connect opus high en': { settings: { language: 'en' }, requests: project(chosen) },
  saved: { requests: project(saved, rulePlan(null), OPUS) },
  'saved en': { settings: { language: 'en' }, requests: project(saved, rulePlan(null), OPUS) },
  resumed: { requests: project(plugged, rulePlan(null), { ...OPUS, resumed: ['effort'] }) },
  queue: { requests: project(plugged) },
  'queue en': { settings: { language: 'en' }, requests: project(plugged) },
  'rule old': { requests: project(plugged, ruleOld) },
  'rule old en': { settings: { language: 'en' }, requests: project(plugged, ruleOld) },
  'rule removed': { requests: project(plugged, ruleDone('remove', REMOVED)) },
  'rule removed en': { settings: { language: 'en' }, requests: project(plugged, ruleDone('remove', REMOVED)) },
  'rule not removed': { requests: project(plugged, ruleUnpushed('remove', REMOVED)) },
  'rule not removed en': { settings: { language: 'en' }, requests: project(plugged, ruleUnpushed('remove', REMOVED)) },
  'rule updated': { requests: project(plugged, ruleDone('update', UPDATED)) },
  'rule updated en': { settings: { language: 'en' }, requests: project(plugged, ruleDone('update', UPDATED)) },
  'rule not updated': { requests: project(plugged, ruleUnpushed('update', UPDATED)) },
  'rule not updated en': { settings: { language: 'en' }, requests: project(plugged, ruleUnpushed('update', UPDATED)) },
  'rule written': { requests: project(plugged, ruleDone('write', WRITTEN)) },
  'rule written en': { settings: { language: 'en' }, requests: project(plugged, ruleDone('write', WRITTEN)) },
  'rule not written': { requests: project(plugged, ruleUnpushed('write', WRITTEN)) },
  'rule not written en': { settings: { language: 'en' }, requests: project(plugged, ruleUnpushed('write', WRITTEN)) },
  kit: { requests: project(kitState) },
  'kit en': { settings: { language: 'en' }, requests: project(kitState) },
  'kit no rule': { requests: project(kitState, rulePlan(null), null, movePlan(true, [])) },
  unprepared: { requests: { ...project(plugged), 'queue.list': unprepared(queue(false)), 'queue.setEnabled': { enabled: false } } },
  'unprepared en': { settings: { language: 'en' }, requests: { ...project(plugged), 'queue.list': unprepared(queue(false)), 'queue.setEnabled': { enabled: false } } },
  'readiness held': { ...readiness(fixedHeld()), requests: { ...project(plugged), 'queue.list': heldQueue() } },
  'readiness held en': { settings: { language: 'en' }, ...readiness(fixedHeld()), requests: { ...project(plugged), 'queue.list': heldQueue() } },
  'readiness awaiting': { ...readiness(awaiting()), requests: project(plugged) },
  'readiness awaiting en': { settings: { language: 'en' }, ...readiness(awaiting()), requests: project(plugged) },
  'readiness ready': { ...readiness(fixedReady()), requests: project(plugged) },
  'readiness ready en': { settings: { language: 'en' }, ...readiness(fixedReady()), requests: project(plugged) },
  'readiness no tests': { requests: { ...project(plugged), 'queue.list': noTestsQueue() } },
  'readiness no tests en': { settings: { language: 'en' }, requests: { ...project(plugged), 'queue.list': noTestsQueue() } },
  'readiness empty': { requests: { ...project(plugged), 'queue.list': emptyQueue() } },
  'readiness empty en': { settings: { language: 'en' }, requests: { ...project(plugged), 'queue.list': emptyQueue() } },
  'readiness loaded': loaded(LONG_NAME, LONG_TITLE),
  'readiness loaded en': { settings: { language: 'en' }, ...loaded(LONG_NAME, LONG_TITLE) },
  'readiness loaded solid': loaded(SOLID_NAME, SOLID_TITLE),
  'readiness loaded solid en': { settings: { language: 'en' }, ...loaded(SOLID_NAME, SOLID_TITLE) },
  'readiness skipped': skipped(1),
  'readiness skipped en': { settings: { language: 'en' }, ...skipped(1) },
  'readiness skipped five': skipped(5),
  'readiness skipped five en': { settings: { language: 'en' }, ...skipped(5) },
  'connect no tests': { requests: project(noTests) },
  'connect no tests en': { settings: { language: 'en' }, requests: project(noTests) },
  'no gh': { requests: project({ ...found, gh: { ok: false, problem: 'missing', detail: '' } }) },
  'header one project': { requests: header(oneProject()) },
  'header one project en': { settings: { language: 'en' }, requests: header(oneProject()) },
  'header twelve projects': { requests: header(twelveProjects()) },
  'header twelve projects en': { settings: { language: 'en' }, requests: header(twelveProjects()) },
  'stall one working': { requests: { ...project(plugged), 'queue.list': oneStalled('working') } },
  'stall one working en': { settings: { language: 'en' }, requests: { ...project(plugged), 'queue.list': oneStalled('working') } },
  'stall one waiting': { requests: { ...project(plugged), 'queue.list': oneStalled('waiting') } },
  'stall one waiting en': { settings: { language: 'en' }, requests: { ...project(plugged), 'queue.list': oneStalled('waiting') } },
  'stall loaded': stalls(LONG_NAME, LONG_TITLE),
  'stall loaded en': { settings: { language: 'en' }, ...stalls(LONG_NAME, LONG_TITLE) },
  'stall loaded solid': stalls(SOLID_NAME, SOLID_TITLE),
  'stall loaded solid en': { settings: { language: 'en' }, ...stalls(SOLID_NAME, SOLID_TITLE) },
  'command hung one': wentOn('my-shop', oneWentOn({ why: 'hung', at: todayAt(0, 1) })),
  'command hung one en': en(wentOn('my-shop', oneWentOn({ why: 'hung', at: todayAt(0, 1) }))),
  'command lost one': wentOn(HUNDRED_NAME, oneWentOn({ why: 'lost', at: dayBefore(todayAt(22, 6)) }, LONG_TITLE)),
  'command lost one en': en(wentOn(HUNDRED_NAME, oneWentOn({ why: 'lost', at: dayBefore(todayAt(22, 6)) }, LONG_TITLE))),
  'command loaded': wentOn(LONG_NAME, loadedWentOn(LONG_TITLE)),
  'command loaded en': en(wentOn(LONG_NAME, loadedWentOn(LONG_TITLE))),
  'command loaded solid': wentOn(SOLID_NAME, loadedWentOn(SOLID_TITLE)),
  'command loaded solid en': en(wentOn(SOLID_NAME, loadedWentOn(SOLID_TITLE))),
  'command loaded hundred': wentOn(HUNDRED_NAME, loadedWentOn(SOLID_TITLE)),
  'command loaded hundred en': en(wentOn(HUNDRED_NAME, loadedWentOn(SOLID_TITLE))),
  'command loaded spaced': wentOn(HUNDRED_SPACED_NAME, loadedWentOn(LONG_TITLE)),
  'command loaded spaced en': en(wentOn(HUNDRED_SPACED_NAME, loadedWentOn(LONG_TITLE))),
  'setup approve': consent({}),
  'setup approve en': en(consent({})),
  'setup approve unchecked': consent({ verdict: null }),
  'setup approve unchecked en': en(consent({ verdict: null })),
  'setup approved': consent({ approvedAt: CHECKED + 2 * MIN }),
  'setup approved en': en(consent({ approvedAt: CHECKED + 2 * MIN })),
  'setup unread': consent({ unread: 'git show origin/master:orca.yaml: fatal: bad object origin/master' }),
  'setup unread en': en(consent({ unread: 'git show origin/master:orca.yaml: fatal: bad object origin/master' })),
  'setup light': consent({ name: HUNDRED_NAME, verdict: skippedVerdict(CHECKED, 1), tasks: 1, title: LONG_TITLE }),
  'setup light en': en(consent({ name: HUNDRED_NAME, verdict: skippedVerdict(CHECKED, 1), tasks: 1, title: LONG_TITLE })),
  'setup loaded': consent({ name: HUNDRED_NAME, verdict: skippedVerdict(CHECKED, 5), tasks: 12, title: LONG_TITLE, script: SCRIPT_14 }),
  'setup loaded en': en(consent({ name: HUNDRED_NAME, verdict: skippedVerdict(CHECKED, 5), tasks: 12, title: LONG_TITLE, script: SCRIPT_14 })),
  'setup loaded spaced': consent({ name: HUNDRED_SPACED_NAME, verdict: skippedVerdict(CHECKED, 5, HUNDRED_SPACED_NAME), tasks: 12, title: SOLID_TITLE, script: SCRIPT_14 }),
  'setup loaded spaced en': en(consent({ name: HUNDRED_SPACED_NAME, verdict: skippedVerdict(CHECKED, 5, HUNDRED_SPACED_NAME), tasks: 12, title: SOLID_TITLE, script: SCRIPT_14 }))
})
