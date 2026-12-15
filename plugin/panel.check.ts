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
// computer without gh; «Готовность к работе ИИ · этот компьютер» (task #125) — not checked yet over every queue
// above, a check with my-shop ✗ (its plaque «Проект не готов к работе ИИ…», its tasks «ждёт готовности проекта», a task
// agent:readiness taken and one merged «✗ my-shop снят»), every row ✓ — the card folded —, and the loaded frame of 12
// projects (a name of 60 characters, reasons of 200, ✗ «· компьютер» on three), in both languages (the verdict as the
// worker keeps it in the plugin's storage, plugin/fixtures/readiness.ts); the version of the plugin right of the heading
// «Agent Queue» (task #128) — in every scenario, and with other data in the header: one project with a name of 7
// characters, and twelve with the picked one named with 60 characters (plugin/fixtures/projects.ts), in both languages.
// The worker's answers about a project, its queue, its move and its rule are stand-ins (`requests`, invented tasks): a
// check never runs git or gh on this computer.
import { defineCheck } from 'orca/testing'
import { DATA_RULE_TEMPLATE } from './config.ts'
import { CLAUDE_EFFORTS, CLAUDE_MODELS } from './models.ts'
import type { LaunchView, MovePlan, ProjectChoice, ProjectState, QueueAnswer, QueueView, RulePlan } from './protocol.ts'
import { READINESS_KEY } from './readiness.ts'
import { oneProject, twelveProjects } from './fixtures/projects.ts'
import { heldVerdict, loadedVerdict, readyVerdict } from './fixtures/readiness.ts'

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
 *  project, #47 agent:readiness taken next, the other tasks wait for a new check where Docker answers. */
const CHECKED = NOW - 18 * MIN
const fixedHeld = () => {
  const v = heldVerdict(CHECKED)
  const [first, ...rest] = v.projects
  return { ...v, projects: [{ ...first, reasons: [{ ...first.reasons[0], fixedBy: 46, fixedAt: today(15, 2) }, ...first.reasons.slice(1)] }, ...rest] }
}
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
const readiness = (verdict: unknown) => ({ storage: { [READINESS_KEY]: JSON.parse(JSON.stringify(verdict)) } })
/** The header of task #128 with other data: the projects of `list`, its first picked and connected by the plugin. */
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
  'readiness ready': { ...readiness(readyVerdict(CHECKED)), requests: project(plugged) },
  'readiness ready en': { settings: { language: 'en' }, ...readiness(readyVerdict(CHECKED)), requests: project(plugged) },
  'readiness loaded': { ...readiness(loadedVerdict(CHECKED)), requests: { ...project(plugged), 'queue.list': heldQueue() } },
  'readiness loaded en': { settings: { language: 'en' }, ...readiness(loadedVerdict(CHECKED)), requests: { ...project(plugged), 'queue.list': heldQueue() } },
  'no gh': { requests: project({ ...found, gh: { ok: false, problem: 'missing', detail: '' } }) },
  'header one project': { requests: header(oneProject()) },
  'header one project en': { settings: { language: 'en' }, requests: header(oneProject()) },
  'header twelve projects': { requests: header(twelveProjects()) },
  'header twelve projects en': { settings: { language: 'en' }, requests: header(twelveProjects()) }
})
