// `orca plugin check` renders the panel once per scenario, each with the worker on a fresh host, and fails on a scenario
// that does not draw: Orca without git projects in the default language and in each language of the setting
// `language`; the form «Проект ещё не подключён» of screen A1 — the groups «Агенты» and «Задачи», «Дополнительно»
// folded —, also with «Claude › Opus 5.5 › high» chosen for «Делает задачи»; the queue of a connected project, screen
// A2, in both languages; the queue after «Сохранить» (step 6 of the picture of task #104): «Сохранено: коммит … в
// master · новые задачи — Claude · Opus 5.5 · high» and the task in progress «Claude · Opus 5.5 · high · пишет код», and
// a task whose agent was resumed without its effort; a project of the kit with «Перевести на плагин» and what the move will do; a project of the plugin whose
// files hold the full copy of the rule, with «Обновить правило» (screen Б of task #94), and the same project after the
// update (screen В), in both languages; the plaques of the field «Правило очереди в файлах проекта» (task #106) over the
// queue — «Правило убрано: коммит … в …» and «Правило записано: коммит … в …» of a press no panel showed, «Правило не
// убрано» and «Правило не записано» with «Повторить» of a commit left unpushed —, in both languages (the field itself
// opens with «Настройки очереди», a press no check makes: plugin/panel.test.tsx presses through it); a computer
// where the project cannot be prepared (task #108): the card «На этом компьютере проект не подготовить» over the queue,
// its switch off and the task back in the queue «вернулась с …», in both languages (the steps of a task stopped by its
// setup or by Claude Code's first screen open with «Шаги задачи», a press no check makes: plugin/panel.test.tsx); a
// computer without gh. The worker's answers about a project, its queue, its move and its rule are stand-ins (`requests`,
// invented tasks): a check never runs git or gh on this computer.
import { defineCheck } from 'orca/testing'
import { DATA_RULE_TEMPLATE } from './config.ts'
import { CLAUDE_EFFORTS, CLAUDE_MODELS } from './models.ts'
import type { LaunchView, MovePlan, ProjectState, QueueAnswer, QueueView, RulePlan } from './protocol.ts'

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

const project = (state: ProjectState, rule: RulePlan = rulePlan([], null), launch: LaunchView | null = null) => ({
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
  'queue.movePlan': movePlan(state.status === 'kit'),
  'queue.rulePlan': rule
})
/** What «Перевести на плагин» will do: the kit's automation off, the rule out, the kit's setup into orca.yaml. */
const movePlan = (kit: boolean): MovePlan => ({
  projectId: 'p1',
  moved: !kit,
  blocked: null,
  automation: { name: 'my-shop: очередь агентов', found: true, enabled: kit },
  entryRule: 'files',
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
/** «Обновить правило»: the files with the full copy of the rule, and an update this computer did (invented commit). */
const RULE_FILES = ['CLAUDE.md', 'AGENTS.md']
const rulePlan = (old: string[], record: RulePlan['record'], blocks: RulePlan['blocks'] = RULE_FILES.map((file) => ({ file, kind: old.includes(file) ? 'old' : 'short' }))): RulePlan => ({
  projectId: 'p1',
  base: 'master',
  entryRule: 'files',
  old,
  files: old,
  blocks,
  kit: false,
  broken: null,
  record
})
/** Screen Б: the files hold the full copy. */
const ruleOld = rulePlan(RULE_FILES, null)
/** Screen В: the update done, shown once. */
const ruleDone = rulePlan([], { stage: 'done', commit: '7b3f0d1c2e4a5968b7c6d5e4f3a2b1c0d9e8f7a6', base: 'master', files: RULE_FILES, at: NOW, error: null })
/** The field «Правило очереди в файлах проекта» (invented commits): «Убрать» and «Записать» done while no panel showed
 *  them, and their commits left unpushed. */
const REMOVED = '4d2e6f8a0b1c3d5e7f9a1b2c3d4e5f6a7b8c9d0e'
const WRITTEN = '8e1f3a5b7c9d0e2f4a6b8c0d1e3f5a7b9c1d3e5f'
const fieldDone = (action: 'remove' | 'write', commit: string) =>
  rulePlan([], { action, stage: 'done', commit, base: 'master', files: RULE_FILES, at: NOW, error: null }, action === 'remove' ? [] : undefined)
const fieldUnpushed = (action: 'remove' | 'write', commit: string) =>
  rulePlan([], { action, stage: 'push', commit, base: 'master', files: RULE_FILES, at: NOW, error: { code: 'push', detail: 'Could not resolve host', commit } }, action === 'remove' ? [] : undefined)

export default defineCheck({
  default: { requests: NONE },
  ru: { settings: { language: 'ru' }, requests: NONE },
  en: { settings: { language: 'en' }, requests: NONE },
  connect: { requests: project(found) },
  'connect en': { settings: { language: 'en' }, requests: project(found) },
  'connect opus high': { requests: project(chosen) },
  'connect opus high en': { settings: { language: 'en' }, requests: project(chosen) },
  saved: { requests: project(saved, rulePlan([], null), OPUS) },
  'saved en': { settings: { language: 'en' }, requests: project(saved, rulePlan([], null), OPUS) },
  resumed: { requests: project(plugged, rulePlan([], null), { ...OPUS, resumed: ['effort'] }) },
  queue: { requests: project(plugged) },
  'queue en': { settings: { language: 'en' }, requests: project(plugged) },
  'rule old': { requests: project(plugged, ruleOld) },
  'rule old en': { settings: { language: 'en' }, requests: project(plugged, ruleOld) },
  'rule updated': { requests: project(plugged, ruleDone) },
  'rule updated en': { settings: { language: 'en' }, requests: project(plugged, ruleDone) },
  'rule removed': { requests: project(plugged, fieldDone('remove', REMOVED)) },
  'rule removed en': { settings: { language: 'en' }, requests: project(plugged, fieldDone('remove', REMOVED)) },
  'rule written': { requests: project(plugged, fieldDone('write', WRITTEN)) },
  'rule written en': { settings: { language: 'en' }, requests: project(plugged, fieldDone('write', WRITTEN)) },
  'rule not removed': { requests: project(plugged, fieldUnpushed('remove', REMOVED)) },
  'rule not removed en': { settings: { language: 'en' }, requests: project(plugged, fieldUnpushed('remove', REMOVED)) },
  'rule not written': { requests: project(plugged, fieldUnpushed('write', WRITTEN)) },
  'rule not written en': { settings: { language: 'en' }, requests: project(plugged, fieldUnpushed('write', WRITTEN)) },
  kit: {
    requests: project({
      ...found,
      status: 'kit',
      sources: { baseBranch: 'config', testsFull: 'config' },
      setup: { kind: 'kit-run', command: 'make setup' }
    })
  },
  unprepared: { requests: { ...project(plugged), 'queue.list': unprepared(queue(false)), 'queue.setEnabled': { enabled: false } } },
  'unprepared en': { settings: { language: 'en' }, requests: { ...project(plugged), 'queue.list': unprepared(queue(false)), 'queue.setEnabled': { enabled: false } } },
  'no gh': { requests: project({ ...found, gh: { ok: false, problem: 'missing', detail: '' } }) }
})
