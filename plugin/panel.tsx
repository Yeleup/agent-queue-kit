// The panel `queue` of the Agent Queue plugin: a components panel in Orca's right sidebar (orca-plugin.json), in the
// language of the setting `language` (plugin/i18n.ts), following its changes while it is open.
//
// On top the project picker: the git projects of Orca on this computer with .agent-queue/config.json, then the others
// (marked «не подключён»); the focused workspace's project is picked first. A project without a config gets the form
// «Проект ещё не подключён» (screen A1 of the picture) with what the worker found filled in; «Подключить проект» writes
// the config, commits and pushes it and creates the labels (plugin/project.ts). A connected project — by the plugin, or
// of the bash kit — shows its queue (screen A2): the groups «Ждёт тебя», «В работе», «Очередь», «Влито сегодня» with
// the filter «Все / Ждут / В работе / Очередь», the step and time of a task in progress, «следующая» and «ждёт #N» in
// the queue, «новая» on a task that came into the list since the panel was opened the time before; the switch
// «Очередь включена» of this computer for a project of the plugin. The worker reads the queue (plugin/queue.ts) and posts
// it again after Orca's agent events and once a minute. «Настройки очереди» opens the form with the project's values:
// the group «Агенты» — «Делает задачи» and «Сверяет задачу с картиной», each agent › model › effort —, the group
// «Задачи» and «Дополнительно» folded; after «Сохранить», «Сохранено: коммит … в … · новые задачи — Claude · Opus 5.5 ·
// high». A task in progress this computer launched says its agent so: «Claude · Opus 5.5 · high · пишет код».
//
// «Шаги задачи» on a task in progress opens its screen (A3): back to the queue, the task with «в работе», its agent and
// branch, the six steps «Картина утверждена → Плагин взял задачу и создал рабочее место → Агент сделал код и отчёт
// самопроверки → Полные тесты → Сверка с «Готово, когда» → PR и слияние» with their marks and times — and between the
// second and the third Orca's setup when the agent waits for it: «Orca готовит рабочее место · идёт N мин», done or
// stopped (task #108) —, the block «Готово, когда — по отчёту агента» once the agent handed in its report, and «Открыть
// агента», «Картина», «Issue», «Остановить». A task the plugin stopped before its agent worked — its setup failed, or
// Claude Code waits on its first screen — shows its steps under «Задача остановлена» with «Открыть терминал Setup» or
// «Открыть агента», and «Issue». The worker answers it (`queue.task`) and posts every change of a task this computer
// runs. A computer where the project's first setup failed has the card «На этом компьютере проект не подготовить» over
// the queue, with «Открыть терминал Setup» and «Включить очередь снова»; the task it gave back is «вернулась с …».
//
// An agent that stands while its task is in progress (task #142): one that stopped with an error has, under its row of
// «В работе», «⚠ агент остановился с ошибкой в 14:07 — плагин продолжит сам», and on its step «Агент делает код…» when,
// why — «нет связи с сервером Claude», or the first line of the error — and the try of the plugin that comes next. A row
// of «Ждёт тебя» says why the plugin gave the task to its owner — «агент ждёт фоновую команду больше часа», «агент
// закончил ход без отчёта», «агент три раза остановился с ошибкой» —, and its screen A4 says so over the agent's last
// message (or the error); for the background command «Твой ответ» holds a ready answer the owner may change, otherwise
// it is empty — the agent may have asked.
//
// A project of the kit shows «Проект на ките» over its queue, with what «Перевести на плагин» will do (plugin/move.ts):
// the line about the rule — «Правило кита уйдёт из CLAUDE.md и AGENTS.md, вместо него ничего не встанет: …» — names the
// files that hold the kit's rule, and is not there when none does.
//
// The plugin writes no rule into the files of a project (task #122). The form of a project of the plugin whose files
// still hold a block of the plugin — the short block of 0.2.0–0.3.5 or the full copy of the rule of versions before —
// has, last in «Дополнительно», the field «Правило очереди в файлах проекта» (task #106): «⚠ CLAUDE.md, AGENTS.md —
// блок правила плагина» (or «— полная копия правила плагина (старая)»), «Блок больше не нужен: …» and «Убрать правило»,
// whose confirmation «Убрать правило из CLAUDE.md и AGENTS.md?» takes the place of the field with «Убрать» and
// «Отмена»; with no block in the files there is no field, and the hint of «Дополнительно» does not name it. The press is
// one commit of the files of the rule (plugin/ruleupdate.ts), never a «Сохранить»: over the field's place «Правило
// убрано: коммит … в …», and the field is gone; a refusal «Правило не убрано» with «Повторить». A commit of the rule left
// unpushed — of «Убрать правило», or of «Обновить правило» and «Записать правило» of an earlier version — shows its
// refusal with «Повторить» over the queue and in the form, and a commit done while no panel showed it shows over the
// queue once.
//
// Right of the heading «Agent Queue», muted and small, the version of the plugin — «версия X.Y.Z» (task #128) — from
// plugin/version.ts, the same constant the worker's MCP server names (orca-plugin.json `version`): on every screen of
// the panel, as the heading is; in a narrow panel it goes under the heading whole. Under the heading, a warning when
// the MCP server of the plugin did not start on this computer (the worker keeps its state in the plugin's storage,
// plugin/status.ts, which this panel reads and follows).
//
// Over the queue, the card «Готовность к работе ИИ» of the project picked in the panel (task #125; one project per
// check since task #132), with the label «<проект> · этот компьютер» — a long name cut with an ellipsis, in full in the
// tooltip of «ⓘ» beside it: «Ещё не проверялся…» with «🤖 Подготовить с ИИ» until the project was checked here — the
// press opens a tab in its main checkout with its agent, which checks through `queue.readiness` and shows at once one
// picture of the preparation —; then the verdict of its last check, which the worker keeps in the plugin's storage by
// project (plugin/readiness.ts) and this panel reads and follows: its time, the rows «Компьютер», «MCP-серверы» and
// «Проект» with ✓, ⚠ or ✗ and each reason on its own line. A project with ✗ has a red border and the line «Задачи
// <проект> на этом компьютере не берутся, кроме задачи подготовки»; while the agent of the check waits for «Утверждаю»
// on its picture the card says so, without a button; an open task agent:readiness of the project is named — «Проект
// готовит задача #N» — with «Проверить снова» instead of «🤖 Подготовить с ИИ». A ready project (every row ✓, ⚠ only
// «так задумано») is one folded line «✓ <проект> готов к работе ИИ» with the time of the check, and «✗ снят задачей
// #N в ЧЧ:ММ» when the merge of that task fixed a ✗. A project whose base branch names no command of the full tests
// has ✗ «Нет команды тестов — задачи не берутся» without a check, and its tasks «ждёт команды тестов»; an empty project
// has ⚠ «Проект пустой» and no button, its tasks going one at a time. The tasks of a project with ✗ wait in the queue
// («ждёт готовности проекта»), but those labelled `agent:readiness`.
//
// The consent to the setup (task #144): a project of the plugin whose base branch has a setup in orca.yaml, not approved
// on this computer, has the row ⚠ «Одобрите подготовку рабочего места» in the card — also without a verdict, and the card
// is never folded without it — with «Одобрить подготовку»: the question «Выполнять этот скрипт на этом компьютере?»
// shows the script of the base branch whole (CodeView: long lines wrap, a long script scrolls), and only its «Одобрить»
// gives the consent (`queue.approveSetup`); «Не сейчас» closes it. A project never prepared here has its tasks «ждёт
// одобрения подготовки». Once approved, the folded card names the time of the check and the time of the consent. A task
// Orca did not prepare shows on its screen why, with «Одобрить и продолжить» (the same question) — «Продолжить» once the
// consent is there; the workspace the plugin kept, and why.
import {
  Badge,
  Box,
  Button,
  Callout,
  Card,
  Checkbox,
  Code,
  CodeView,
  Collapsible,
  Field,
  Heading,
  IconButton,
  Input,
  Link,
  Progress,
  RadioGroup,
  Row,
  Select,
  Separator,
  Skeleton,
  Spinner,
  Stack,
  Switch,
  Tab,
  Tabs,
  Text,
  Textarea,
  EmptyState,
  atom,
  plugin,
  read,
  set,
  settings,
  shell,
  storage,
  type PanelContext
} from 'orca'
import type { FormValues } from './config.ts'
import {
  DEFAULT_LANGUAGE,
  LANGUAGE_SETTING,
  clockText,
  commitsText,
  durationText,
  filesText,
  fill,
  languageOf,
  stampText,
  texts,
  sentenceStart,
  whenCheckedText,
  type Language,
  type Texts
} from './i18n.ts'
import { choiceLine } from './models.ts'
import { STEPS } from './protocol.ts'
import type {
  RuleAction,
  LaunchView,
  CheckState,
  MoveAnswer,
  MoveError,
  MovePlan,
  ProjectChoice,
  ProjectState,
  QueueAnswer,
  QueueError,
  QueueTask,
  QueueView,
  RuleAnswer,
  RuleError,
  RulePlan,
  StallKind,
  RuleRecord,
  SaveAnswer,
  SaveError,
  Source,
  Step,
  StepView,
  SetupView,
  KeptWhy,
  TaskView,
  UnpreparedView
} from './protocol.ts'
import { APPROVALS_KEY, approvalOf, withConsent, type SetupApproval } from './consent.ts'
import { STATUS_KEY, type McpStatus } from './status.ts'
import { VERSION } from './version.ts'
import {
  LABEL_READINESS,
  MARK_SYMBOL,
  READINESS_KEY,
  fixedBad,
  holding,
  lastFixedBad,
  preparingTask,
  projectMark,
  verdictReady,
  verdictsOf,
  type Mark,
  type Reason,
  type Verdict
} from './readiness.ts'

/** The language of the setting; null until it is read. */
const language = atom<Language | null>(null)
/** The projects of Orca; null until read. */
const projects = atom<ProjectChoice[] | null>(null)
/** The project picked, remembered between runs of the panel. */
const picked = atom<string | null>('picked-project', null, { persist: 'plugin' })
/** What the form shows for the picked project; null while it is read. */
const project = atom<ProjectState | null>(null)
/** The last error of a request to the worker. */
const failure = atom<string | null>(null)
/** The values of the form now, and those it showed first (null for a project not connected yet). */
const values = atom<FormValues | null>(null)
const before = atom<FormValues | null>(null)
/** The form of a connected project is open. */
const editing = atom(false)
const saving = atom(false)
/** The last «Подключить» or «Сохранить»: the worker's answer, the base branch, and the agent new tasks get
 *  («Claude · Opus 5.5 · high»). */
const outcome = atom<{ answer: SaveAnswer; base: string; fresh: boolean; agent: string } | null>(null)
const check = atom<CheckState | null>(null)
/** The state of the MCP server that the worker keeps in storage; null before the worker wrote one. */
const mcp = atom<McpStatus | null>(STATUS_KEY, null, { persist: 'storage' })
/** The verdicts of «Готовность к работе ИИ» on this computer by project, as the worker keeps them in the plugin's
 *  storage (task #125, task #132; the verdict of 0.3.8–0.3.9 is split by project as it is read); null before any check. */
const readinessStored = atom<unknown>(READINESS_KEY, null, { persist: 'storage' })
/** «🤖 Подготовить с ИИ» / «Проверить снова» on its way, the project whose check was opened, and why it did not open. */
const readinessStarting = atom(false)
const readinessOpened = atom<{ id: string; name: string } | null>(null)
const readinessFailure = atom<{ id: string; text: string } | null>(null)
/** The consents to the setup of the projects on this computer (task #144): the worker keeps them, the panel reads them. */
const approvalsStored = atom<unknown>(APPROVALS_KEY, null, { persist: 'storage' })
/** The question «Выполнять этот скрипт на этом компьютере?» open: of which project, in the card or on a task's screen. */
const approvalAsked = atom<{ id: string; where: 'card' | 'task' } | null>(null)
const approvalBusy = atom(false)
const approvalFailure = atom<{ id: string; text: string } | null>(null)
/** The queue of the picked project (screen A2): the worker's last answer, null until it comes. */
const queue = atom<QueueAnswer | null>(null)
const queueLoading = atom(false)
/** Which groups the queue shows. */
type Filter = 'all' | 'waiting' | 'working' | 'queued'
const filter = atom<Filter>('all')
/** Per project, the tasks the panel showed the time before it was opened this time (null: never shown, until its first
 *  list): the others are «новая». Read once per project in a run of the panel; each list shown is kept for the next. */
const baseline = atom<Record<string, number[] | null>>({})
/** The time now, for «14 мин»: set when a queue comes — the worker posts it at least once a minute. */
const clock = atom(Date.now())
/** The task whose screen (A3) is open, its view from the worker (null while it is read), and the last error of a
 *  button of that screen. */
const opened = atom<number | null>(null)
const taskView = atom<TaskView | null>(null)
const taskFailure = atom<string | null>(null)
/** The worker has no such open task (it was closed meanwhile). */
const taskMissing = atom(false)
const stopping = atom(false)
/** Screen A4: the answer being written, and whether «Ответить агенту» is on its way. */
const answerText = atom('')
const answering = atom(false)
/** Screen A4 of an agent whose background command goes on for over an hour (task #142): the task whose ready answer
 *  was put into «Твой ответ» in this opening — once, so the owner's change of it stays. */
const drafted = atom<number | null>(null)
/** How the open task was opened: «Шаги задачи» (A3) or a row of «Ждёт тебя» (A4). */
const openedAs = atom<'steps' | 'answer'>('steps')
/** The card «На этом компьютере проект не подготовить» over the queue: why its «Открыть терминал Setup» failed. */
const setupOpenFailure = atom<string | null>(null)
/** «Перевести на плагин»: what the move will do for the picked project (null while it is read), why it could not be
 *  read, the owner's choice of the workspace setup, a move on its way and its outcome. */
const movePlan = atom<MovePlan | null>(null)
const movePlanError = atom<string | null>(null)
const moveChoice = atom<'orca' | 'kit' | null>(null)
const moving = atom(false)
const moveOutcome = atom<{ answer: MoveAnswer; base: string } | null>(null)
/** The rule in the files of a project of the plugin (null while it is read, or not read); a press of the rule going on
 *  (any of its buttons), what a «Повторить» over the queue did. */
const rulePlan = atom<RulePlan | null>(null)
const ruleRunning = atom(false)
const ruleOutcome = atom<RuleAnswer | null>(null)
/** The field «Правило очереди в файлах проекта» of the form: the confirmation of «Убрать правило» in place of the field,
 *  and what the last press of the field did, with the action pressed. */
const ruleConfirm = atom(false)
const ruleFieldOutcome = atom<{ action: RuleAction; answer: RuleAnswer } | null>(null)

const seenKey = (projectId: string) => `seen:${projectId}`
const connected = (state: ProjectState | null) => state !== null && (state.status === 'kit' || state.status === 'plugin')
const shownNumbers = (q: QueueView) => [...q.waiting, ...q.working, ...q.queued, ...q.merged].map((task) => task.number)

const errorText = (error: unknown): string => {
  const e = error as { code?: string; message?: string }
  return [e.code, e.message].filter(Boolean).join(': ') || String(error)
}

/** Reads the setting; the default when Orca does not answer, so the panel never stays a placeholder. */
async function readLanguage(): Promise<void> {
  try {
    set(language, languageOf(await settings.get(LANGUAGE_SETTING)))
  } catch {
    set(language, DEFAULT_LANGUAGE)
  }
}

/** Reads, once per project in this run of the panel, the tasks it showed the time before. */
async function rememberBaseline(id: string): Promise<void> {
  if (id in read(baseline)) return
  let seen: number[] | null = null
  try {
    const stored = await storage.get(seenKey(id))
    if (Array.isArray(stored)) seen = stored.filter((n): n is number => typeof n === 'number')
  } catch {
    seen = null
  }
  if (!(id in read(baseline))) set(baseline, { ...read(baseline), [id]: seen })
}

/** Shows a queue answer of the picked project and keeps its tasks for the next run's «новая». A project never shown
 *  before has nothing new at its first list; a task that comes after it, while the panel is open, is new. */
function showQueue(id: string, answer: QueueAnswer): void {
  if (read(picked) !== id || !(id in read(baseline))) return
  set(clock, Date.now())
  set(queue, answer)
  if (!answer.queue) return
  const shown = shownNumbers(answer.queue)
  if (read(baseline)[id] === null) set(baseline, { ...read(baseline), [id]: shown })
  void storage.set(seenKey(id), shown).catch(() => undefined)
}

async function loadQueue(id: string): Promise<void> {
  await rememberBaseline(id)
  set(queueLoading, true)
  try {
    showQueue(id, await plugin.request('queue.list', { projectId: id }, { timeoutMs: 120_000 }))
  } catch (error) {
    const last = read(queue)
    showQueue(id, { ok: false, error: { code: 'gh', detail: errorText(error) }, queue: last?.queue ?? null })
  } finally {
    set(queueLoading, false)
  }
}

/** Opens the screen of a task — its steps (A3), or its question and the answer (A4) —, or reads it again. */
async function loadTask(number: number, as?: 'steps' | 'answer'): Promise<void> {
  const id = read(picked)
  if (!id) return
  if (as) set(openedAs, as)
  if (read(opened) !== number) {
    set(opened, number)
    set(taskView, null)
    set(taskFailure, null)
    set(taskMissing, false)
    set(answerText, '')
    set(drafted, null)
  }
  try {
    const view = await plugin.request('queue.task', { projectId: id, number }, { timeoutMs: 60_000 })
    if (read(opened) !== number || read(picked) !== id) return
    set(taskView, view)
    draft(view)
    set(taskMissing, view === null)
  } catch (error) {
    if (read(opened) === number) set(taskFailure, errorText(error))
  }
}

function closeTask(): void {
  set(opened, null)
  set(taskView, null)
  set(taskFailure, null)
  set(taskMissing, false)
  set(answerText, '')
  set(drafted, null)
}

/** «Ждёт тебя» of an agent whose background command goes on for over an hour (task #142): its ready answer in «Твой
 *  ответ», in the panel's language, once per opening of the task and only into an empty field — the owner may change
 *  it. Nothing for an answer already on its way, or for any other wait (the agent may have asked: the field stays empty). */
function draft(view: TaskView | null): void {
  if (view === null || view.waiting?.why !== 'command' || view.waiting.answer !== null || read(drafted) === view.number) return
  set(drafted, view.number)
  if (read(answerText) === '') set(answerText, texts(read(language) ?? DEFAULT_LANGUAGE).answerDraftCommand)
}

/**
 * «Ответить агенту» (A4): the worker writes the answer in the issue, brings it to the agent and takes the task back to
 * work. Through — back to the queue (A2), where the task is in progress now; otherwise the task's screen shows how far
 * the answer got. A press with an answer on its way goes on with it.
 */
async function sendAnswer(view: TaskView): Promise<void> {
  if (read(answering)) return
  const text = read(answerText).trim()
  if (text === '' && !view.waiting?.answer) return
  set(answering, true)
  set(taskFailure, null)
  const t = texts(read(language) ?? DEFAULT_LANGUAGE)
  try {
    const outcome = await plugin.request('queue.answer', { projectId: view.projectId, number: view.number, text }, { timeoutMs: 120_000 })
    if (read(opened) !== view.number) return
    set(answerText, '')
    if (outcome.done) {
      closeTask()
      const id = read(picked)
      if (id) void loadQueue(id)
      return
    }
    if (outcome.view) set(taskView, outcome.view)
  } catch (error) {
    if (read(opened) === view.number) set(taskFailure, fill(t.answerFailed, { detail: errorText(error) }))
  } finally {
    set(answering, false)
  }
}

async function stopTask(view: TaskView): Promise<void> {
  if (read(stopping)) return
  set(stopping, true)
  set(taskFailure, null)
  const t = texts(read(language) ?? DEFAULT_LANGUAGE)
  try {
    const next = await plugin.request('queue.stop', { projectId: view.projectId, number: view.number }, { timeoutMs: 120_000 })
    if (read(opened) === view.number) set(taskView, next)
  } catch (error) {
    set(taskFailure, fill(t.stopFailed, { detail: errorText(error) }))
  } finally {
    set(stopping, false)
  }
}

async function openAgent(view: TaskView): Promise<void> {
  const t = texts(read(language) ?? DEFAULT_LANGUAGE)
  set(taskFailure, null)
  try {
    await plugin.request('queue.openAgent', { projectId: view.projectId, number: view.number })
  } catch (error) {
    set(taskFailure, fill(t.openFailed, { detail: errorText(error) }))
  }
}

/** «Открыть терминал Setup» of a task stopped by its setup (A3), or of the card over the queue (task #108). */
async function openSetup(projectId: string, number: number, onScreen: boolean): Promise<void> {
  const t = texts(read(language) ?? DEFAULT_LANGUAGE)
  set(onScreen ? taskFailure : setupOpenFailure, null)
  try {
    await plugin.request('queue.openSetup', { projectId, number })
  } catch (error) {
    set(onScreen ? taskFailure : setupOpenFailure, fill(t.openFailed, { detail: errorText(error) }))
  }
}

/** «🤖 Подготовить с ИИ» / «Проверить снова» (task #125, task #132): the worker opens the agent of the check of the
 *  project in its main checkout. */
async function checkReadiness(projectId: string, name: string): Promise<void> {
  const t = texts(read(language) ?? DEFAULT_LANGUAGE)
  set(readinessFailure, null)
  set(readinessStarting, true)
  try {
    await plugin.request('queue.readinessCheck', { projectId }, { timeoutMs: 60_000 })
    set(readinessOpened, { id: projectId, name })
  } catch (error) {
    set(readinessOpened, null)
    set(readinessFailure, { id: projectId, text: fill(t.readinessFailed, { detail: errorText(error) }) })
  } finally {
    set(readinessStarting, false)
  }
}

/** «Одобрить» of the question, or «Продолжить» of a task once the consent is there (task #144): the worker keeps the
 *  consent and takes the tasks Orca did not prepare on; the queue is read again. */
async function approveSetup(projectId: string): Promise<void> {
  const t = texts(read(language) ?? DEFAULT_LANGUAGE)
  set(approvalFailure, null)
  set(approvalBusy, true)
  try {
    await plugin.request('queue.approveSetup', { projectId }, { timeoutMs: 120_000 })
    set(approvalAsked, null)
    void loadQueue(projectId)
  } catch (error) {
    set(approvalFailure, { id: projectId, text: fill(t.setupApproveFailed, { detail: errorText(error) }) })
  } finally {
    set(approvalBusy, false)
  }
}

async function openLink(url: string): Promise<void> {
  const t = texts(read(language) ?? DEFAULT_LANGUAGE)
  try {
    await shell.openExternal(url)
  } catch (error) {
    set(taskFailure, fill(t.openFailed, { detail: errorText(error) }))
  }
}

/** Reads what «Перевести на плагин» will do for a connected project (the worker fetches origin and asks gh). */
async function loadMovePlan(id: string): Promise<void> {
  set(movePlanError, null)
  try {
    const plan = await plugin.request('queue.movePlan', { projectId: id }, { timeoutMs: 120_000 })
    if (read(picked) === id) set(movePlan, plan)
  } catch (error) {
    if (read(picked) === id) set(movePlanError, errorText(error))
  }
}

/** «Перевести на плагин» (or «Продолжить перевод», «Довести перевод»): the worker does what is left of the move; the
 *  panel then reads the project again — a project of the plugin now — and keeps the outcome above it. */
async function runMove(id: string, base: string): Promise<void> {
  if (read(moving)) return
  set(moving, true)
  let answer: MoveAnswer
  try {
    answer = await plugin.request('queue.move', { projectId: id, setup: read(moveChoice) }, { timeoutMs: 120_000 })
  } catch (error) {
    answer = { ok: false, error: { code: 'request', detail: errorText(error) }, stage: 'automation' }
  } finally {
    set(moving, false)
  }
  if (read(picked) !== id) return
  if (answer.ok) await loadProject(id)
  set(moveOutcome, { answer, base })
  await loadMovePlan(id)
}

/** Reads where the plugin's block lies in the files of a project of the plugin (and a commit of the rule of this
 *  computer left unpushed, or done and not shown yet). A plan not read leaves the plaques and the field out. */
async function loadRulePlan(id: string): Promise<void> {
  try {
    const plan = await plugin.request('queue.rulePlan', { projectId: id }, { timeoutMs: 60_000 })
    if (read(picked) === id) set(rulePlan, plan)
  } catch {
    if (read(picked) === id) set(rulePlan, null)
  }
}

/**
 * A press of the rule: «Убрать» after the confirmation of the field «Правило очереди в файлах проекта», or «Повторить»
 * of a refusal with the action it refused — the worker commits the files of the rule and pushes them, or pushes the
 * commit of a failed push again (also one of «Обновить правило» or «Записать правило» an earlier version left). The
 * panel keeps the outcome where the press was — in the form (`field`) or over the queue — and reads the files again; a
 * commit it shows in the form is not shown again over the queue. The values of the form stay as they are, saved or not.
 */
async function runRule(id: string, action: RuleAction, where: 'field' | 'queue'): Promise<void> {
  if (read(ruleRunning)) return
  set(ruleRunning, true)
  let answer: RuleAnswer
  try {
    answer = await plugin.request('queue.ruleChange', { projectId: id, action }, { timeoutMs: 120_000 })
  } catch (error) {
    answer = { ok: false, action, error: { code: 'request', detail: errorText(error) } }
  } finally {
    set(ruleRunning, false)
  }
  if (read(picked) !== id) return
  if (where === 'queue') {
    set(ruleOutcome, answer)
    await loadRulePlan(id)
    return
  }
  set(ruleConfirm, false)
  set(ruleFieldOutcome, { action, answer })
  await loadRulePlan(id)
  const plan = read(rulePlan)
  if (answer.ok && plan?.record?.stage === 'done' && plan.record.commit === answer.commit) set(rulePlan, { ...plan, record: null })
}

/** «Настройки очереди»: the form of a connected project, with the field of the rule read again from the files. */
function openSettings(state: ProjectState): void {
  set(ruleConfirm, false)
  set(ruleFieldOutcome, null)
  set(editing, true)
  if (state.status === 'plugin') void loadRulePlan(state.project.id)
}

async function loadProject(id: string): Promise<void> {
  closeTask()
  set(movePlan, null)
  set(movePlanError, null)
  set(moveChoice, null)
  set(moveOutcome, null)
  set(rulePlan, null)
  set(ruleOutcome, null)
  set(ruleConfirm, false)
  set(ruleFieldOutcome, null)
  set(project, null)
  set(values, null)
  set(before, null)
  set(editing, false)
  set(outcome, null)
  set(check, null)
  set(failure, null)
  set(queue, null)
  set(filter, 'all')
  try {
    const state = await plugin.request('queue.project', { projectId: id }, { timeoutMs: 60_000 })
    set(project, state)
    set(values, state.values)
    set(before, state.status === 'none' ? null : state.values)
    // A save this panel did not see the end of (it was closed meanwhile): its confirmation, once.
    const saved = state.saved
    if (saved) set(outcome, { answer: { ok: true, commit: saved.commit, pushed: true, labelsCreated: [] }, base: saved.base, fresh: saved.fresh, agent: saved.agent })
    const last = await plugin.request('queue.checkState', { projectId: id })
    set(check, last)
    if (connected(state)) {
      void loadMovePlan(id)
      if (state.status === 'plugin') void loadRulePlan(id)
      await loadQueue(id)
    }
  } catch (error) {
    set(failure, errorText(error))
  }
}

async function loadProjects(): Promise<void> {
  set(failure, null)
  try {
    const answer = await plugin.request('queue.projects', {}, { timeoutMs: 30_000 })
    set(projects, answer.projects)
    const keep = answer.projects.some((p) => p.id === read(picked)) ? read(picked) : answer.current
    set(picked, keep)
    if (keep) await loadProject(keep)
  } catch (error) {
    set(projects, [])
    set(failure, errorText(error))
  }
}

export function setup(ctx: PanelContext): void {
  ctx.subscriptions.push(
    settings.onDidChange(({ key }) => {
      if (key === LANGUAGE_SETTING) void readLanguage()
    }),
    plugin.on('queue.check.changed', (state) => {
      if (state.projectId === read(picked)) set(check, state)
    }),
    plugin.on('queue.list.changed', ({ projectId, answer }) => {
      if (connected(read(project)) && read(project)?.project.id === projectId) {
        showQueue(projectId, answer)
        // A task another computer or the kit leads moves on with the queue's 🤖 comments.
        const number = read(opened)
        if (number !== null && read(taskView)?.mine !== true) void loadTask(number)
      }
    }),
    plugin.on('queue.task.changed', (view) => {
      if (view.projectId === read(picked) && view.number === read(opened)) {
        set(clock, Date.now())
        set(taskView, view)
        draft(view)
      }
    })
  )
  void readLanguage()
  void loadProjects()
}

function change<K extends keyof FormValues>(key: K, value: FormValues[K]): void {
  const now = read(values)
  if (now) set(values, { ...now, [key]: value })
}

async function runCheck(): Promise<void> {
  const id = read(picked)
  const now = read(values)
  if (!id || !now || now.testsFull.trim() === '') return
  try {
    set(check, await plugin.request('queue.check', { projectId: id, command: now.testsFull }, { timeoutMs: 60_000 }))
  } catch (error) {
    set(check, { projectId: id, command: now.testsFull, state: 'unknown', detail: errorText(error), startedAt: Date.now(), endedAt: Date.now() })
  }
}

async function submit(): Promise<void> {
  const id = read(picked)
  const now = read(values)
  const state = read(project)
  if (!id || !now || !state || read(saving)) return
  const shown = read(before)
  const base = shown ? shown.baseBranch : now.baseBranch
  const agent = formChoiceLine(state, now)
  set(saving, true)
  set(outcome, null)
  try {
    const answer = await plugin.request('queue.save', { projectId: id, before: shown, values: now }, { timeoutMs: 120_000 })
    if (answer.ok) {
      const fresh = await plugin.request('queue.project', { projectId: id }, { timeoutMs: 60_000 })
      set(project, fresh)
      set(values, fresh.values)
      set(before, fresh.values)
      set(editing, false)
      const list = read(projects)
      if (list) set(projects, list.map((p) => (p.id === id ? { ...p, connected: connected(fresh) } : p)))
    }
    set(outcome, { answer, base, fresh: shown === null, agent })
    if (answer.ok && connected(read(project)) && read(queue) === null) await loadQueue(id)
  } catch (error) {
    set(outcome, { answer: { ok: false, error: { code: 'request', detail: errorText(error) } }, base, fresh: shown === null, agent })
  } finally {
    set(saving, false)
  }
}

function sourceText(t: Texts, source: Source): string {
  if (source === 'git') return t.fromGit
  if (source === 'gh') return t.fromGh
  if (source === 'config') return t.fromConfig
  if (source === 'none') return t.notFound
  return fill(t.foundIn, { source })
}

function SourceBadge({ t, source }: { t: Texts; source: Source }) {
  if (source === 'none') return <Badge tone="warning">{t.notFound}</Badge>
  return <Badge tone="success">{`✓ ${sourceText(t, source)}`}</Badge>
}

function errorOf(t: Texts, error: SaveError): string {
  switch (error.code) {
    case 'gh-missing':
      return `${t.ghMissing}. ${t.ghMissingHint}`
    case 'gh-auth':
      return `${t.ghAuth}${error.detail ? ` (${error.detail})` : ''}. ${t.ghAuthHint}`
    case 'not-on-base':
      return fill(t.errNotOnBase, { branch: error.branch || 'HEAD', base: error.base })
    case 'diverged':
      return fill(t.errDiverged, { base: error.base, ahead: error.ahead, behind: error.behind })
    case 'ahead':
      return fill(t.errAhead, { base: error.base, ahead: error.ahead })
    case 'no-remote-branch':
      return fill(t.errNoRemoteBranch, { base: error.base })
    case 'exists':
      return t.errExists
    case 'vanished':
      return t.errVanished
    case 'invalid':
      return `${t.errInvalid} ${error.problems.join('; ')}`
    case 'no-repo':
      return fill(t.errNoRepo, { detail: error.detail })
    case 'project-name':
      return fill(t.errProjectName, { detail: error.detail })
    case 'push':
      return fill(t.errPush, { detail: error.detail })
    case 'labels':
      return fill(t.errLabels, { detail: error.detail })
    case 'request':
      return fill(t.errRequest, { detail: error.detail })
    default:
      return fill(t.errGit, { detail: error.detail })
  }
}

function moveErrorOf(t: Texts, error: MoveError, plan: MovePlan | null): string {
  switch (error.code) {
    case 'setup-choice':
      return t.errMoveChoice
    case 'automation':
      return /^cancelled|consent/.test(error.reason) ? t.errMoveAutomationCancelled : fill(t.errMoveAutomation, { reason: error.reason, name: plan?.automation.name ?? '' })
    case 'dirty':
      return fill(t.errMoveDirty, { files: error.files.join(', ') })
    case 'orca-yaml':
      return fill(t.errMoveYaml, { detail: error.detail })
    case 'not-kit':
      return t.errMoveNotKit
    default:
      return errorOf(t, error)
  }
}

const stageText = (t: Texts, stage: string): string =>
  stage === 'automation' ? t.moveStageAutomation : stage === 'commit' ? t.moveStageCommit : t.moveStagePush

/** What the move did, or why it stopped (with «Продолжить перевод»). */
function MoveOutcome({ t, state }: { t: Texts; state: ProjectState }) {
  const now = read(moveOutcome)
  if (!now) return null
  const { answer } = now
  if (answer.ok)
    return <Callout tone="success" title={answer.commit ? fill(t.moveDone, { commit: answer.commit.slice(0, 7), base: now.base }) : t.moveDoneNoCommit} icon="check" />
  return (
    <Callout tone="danger" title={t.moveFailedTitle} icon="error">
      <Stack gap="sm">
        <Text>{moveErrorOf(t, answer.error, read(movePlan))}</Text>
        <Button variant="outline" icon="refresh" disabled={read(moving)} onPress={() => runMove(state.project.id, now.base)}>
          {t.moveContinue}
        </Button>
      </Stack>
    </Callout>
  )
}

/** The plan of «Перевести на плагин» in the callout «Проект на ките»: the automation, the rule (only when the files hold
 *  the kit's rule), the setup, the commit. */
function MovePlanView({ t, state }: { t: Texts; state: ProjectState }) {
  const plan = read(movePlan)
  const lang = read(language) ?? DEFAULT_LANGUAGE
  const error = read(movePlanError)
  const base = state.values.baseBranch || 'master'
  if (error) return <Text tone="warning" size="sm">{fill(t.movePlanFailed, { detail: error })}</Text>
  if (plan === null) return <Spinner label={t.moveChecking} />
  if (plan.blocked) {
    return (
      <Stack gap="sm">
        <Text tone="warning">{moveErrorOf(t, plan.blocked, plan)}</Text>
        <Button variant="solid" icon="next" disabled>
          {t.moveButton}
        </Button>
      </Stack>
    )
  }
  const a = plan.automation
  const automation = !a.found ? t.moveAutomationNone : a.enabled ? t.moveAutomationOff : t.moveAutomationAlready
  // A worker of another version may give no list: no line then.
  const kitRule = plan.kitRule ?? []
  const s = plan.setup
  const choice = read(moveChoice)
  return (
    <Stack gap="sm">
      <Text size="sm">{fill(automation, { name: a.name })}</Text>
      {kitRule.length > 0 ? <Text size="sm">{fill(t.moveRule, { files: filesText(lang, kitRule) })}</Text> : null}
      {s.kind === 'add' ? (
        <Stack gap="xs">
          <Text size="sm">{t.moveSetupAdd}</Text>
          <Code>{s.command}</Code>
        </Stack>
      ) : s.kind === 'same' ? (
        <Text size="sm">{t.moveSetupSame}</Text>
      ) : s.kind === 'none' ? (
        <Text size="sm">{t.moveSetupNone}</Text>
      ) : (
        <RadioGroup
          label={t.moveSetupConflict}
          value={choice ?? ''}
          options={[
            { value: 'orca', label: t.moveSetupOrca, description: s.orca },
            { value: 'kit', label: t.moveSetupKit, description: s.kit }
          ]}
          onChange={(v) => set(moveChoice, v === 'kit' ? 'kit' : 'orca')}
        />
      )}
      <Text size="sm" muted>
        {fill(t.moveCommit, { base })}
      </Text>
      {read(moving) ? (
        <Spinner label={t.moveRunning} />
      ) : (
        <Button variant="solid" icon="next" disabled={s.kind === 'conflict' && choice === null} onPress={() => runMove(state.project.id, base)}>
          {t.moveButton}
        </Button>
      )}
    </Stack>
  )
}

/** A project of the plugin whose move from the kit is left unfinished on this computer: what is left, «Довести перевод». */
function MovePending({ t, state }: { t: Texts; state: ProjectState }) {
  const plan = read(movePlan)
  if (plan === null || !plan.pending || read(moveOutcome)) return null
  const base = state.values.baseBranch || 'master'
  const lines: string[] = []
  if (plan.record && plan.record.stage !== 'done') lines.push(fill(t.movePendingStopped, { stage: stageText(t, plan.record.stage) }))
  if (plan.automation.enabled) lines.push(fill(t.movePendingAutomation, { name: plan.automation.name }))
  if (!plan.moved) lines.push(t.movePendingPush)
  return (
    <Callout tone="warning" title={t.movePendingTitle} icon="warning">
      <Stack gap="sm">
        {lines.map((l) => (
          <Text key={l}>{l}</Text>
        ))}
        {plan.record?.error ? <Text tone="danger" size="sm">{moveErrorOf(t, plan.record.error, plan)}</Text> : null}
        <Button variant="outline" icon="refresh" disabled={read(moving)} onPress={() => runMove(state.project.id, base)}>
          {t.moveFinish}
        </Button>
      </Stack>
    </Callout>
  )
}

function ruleErrorOf(t: Texts, error: RuleError): string {
  switch (error.code) {
    case 'not-plugin':
      return t.errRuleNotPlugin
    case 'kit-rule':
      return t.errRuleKit
    case 'broken':
      return fill(t.errRuleBroken, { file: error.file, marks: error.marks })
    case 'dirty':
      return fill(t.errMoveDirty, { files: error.files.join(', ') })
    case 'push':
      return 'commit' in error ? fill(t.errRulePush, { detail: error.detail, commit: error.commit.slice(0, 7) }) : errorOf(t, error)
    case 'push-diverged':
      return fill(t.errRulePushDiverged, { base: error.base, commit: error.commit.slice(0, 7) })
    default:
      return errorOf(t, error)
  }
}

/** The plaque of a commit of the rule that went through — its title and line by what it did: «Правило обновлено»,
 *  «Правило убрано», «Правило записано». */
function RuleDone({ t, action, commit, base, files }: { t: Texts; action: RuleAction; commit: string; base: string; files: string[] }) {
  const lang = read(language) ?? DEFAULT_LANGUAGE
  const [title, hint] = action === 'remove' ? [t.ruleRemoved, t.ruleRemovedHint] : action === 'write' ? [t.ruleWritten, t.ruleWrittenHint] : [t.ruleDone, t.ruleDoneHint]
  return (
    <Callout tone="success" title={fill(title, { commit: commit.slice(0, 7), base })} icon="check">
      <Text muted>{fill(hint, { files: filesText(lang, files) })}</Text>
    </Callout>
  )
}

/** The plaque of a commit of the rule that stopped — «Правило не обновлено», «Правило не убрано», «Правило не записано» —
 *  with its reason and «Повторить». */
function RuleFailed({ t, action, why, onRetry }: { t: Texts; action: RuleAction; why: string; onRetry: () => void }) {
  const title = action === 'remove' ? t.ruleRemoveFailedTitle : action === 'write' ? t.ruleWriteFailedTitle : t.ruleFailedTitle
  return (
    <Callout tone="danger" title={title} icon="error">
      <Stack gap="sm">
        <Text>{why}</Text>
        {read(ruleRunning) ? (
          <Spinner label={action === 'remove' ? t.ruleRemoving : action === 'write' ? t.ruleWriting : t.ruleRunning} />
        ) : (
          <Button variant="outline" icon="refresh" onPress={onRetry}>
            {t.ruleRetry}
          </Button>
        )}
      </Stack>
    </Callout>
  )
}

/** Why a commit of the rule left unpushed (its record) is not through: its refusal, or the push that failed. */
const pendingWhy = (t: Texts, record: RuleRecord): string =>
  record.error ? ruleErrorOf(t, record.error) : fill(t.errRulePush, { detail: '—', commit: record.commit.slice(0, 7) })

/**
 * Over the queue of a project of the plugin: a commit of the rule done while no panel showed it (its record, given once:
 * «Правило убрано», or «Правило обновлено», «Правило записано» of an earlier version), or one left unpushed — its
 * refusal with «Повторить», and what that press did; nothing otherwise.
 */
function RuleView({ t, state }: { t: Texts; state: ProjectState }) {
  const plan = read(rulePlan)
  const outcome = read(ruleOutcome)
  const id = state.project.id
  const record = plan?.record ?? null
  const done = outcome?.ok ? outcome : record?.stage === 'done' && !outcome ? record : null
  if (done) {
    if (done.commit === null) return null
    return <RuleDone t={t} action={done.action ?? 'update'} commit={done.commit} base={done.base} files={done.files} />
  }
  if (outcome && !outcome.ok) {
    const action = outcome.action ?? 'update'
    return <RuleFailed t={t} action={action} why={ruleErrorOf(t, outcome.error)} onRetry={() => runRule(id, action, 'queue')} />
  }
  if (record?.stage === 'push') {
    const action = record.action ?? 'update'
    return <RuleFailed t={t} action={action} why={pendingWhy(t, record)} onRetry={() => runRule(id, action, 'queue')} />
  }
  return null
}

/** The field «Правило очереди в файлах проекта» is the form's: a project of the plugin whose files hold a block of the
 *  plugin — the short block or the old full copy —, or a block with broken markers; never the kit's rule. */
const ruleFieldShown = (state: ProjectState): boolean => {
  const plan = read(rulePlan)
  // A worker of another version may give no list: no block then.
  return state.status === 'plugin' && plan !== null && !plan.kit && ((plan.blocks ?? []).length > 0 || plan.broken !== null)
}

/**
 * The field «Правило очереди в файлах проекта», last in «Дополнительно» of the form (task #106), only while a block of
 * the plugin lies in the files (task #122): where it lies (the files with the short block, the files with the old full
 * copy), that it is no longer needed, and «Убрать правило» — whose confirmation takes the place of the field. Over its
 * place, what the last press did — after «Убрать», «Правило убрано» and no field —, or a commit of the rule left
 * unpushed with «Повторить» (the button waits for it). Broken markers of a block: the refusal with the file, no
 * button. Only the files of the rule are committed: the form is not saved.
 */
function RuleField({ t, state }: { t: Texts; state: ProjectState }) {
  if (state.status !== 'plugin') return null
  const plan = read(rulePlan)
  const lang = read(language) ?? DEFAULT_LANGUAGE
  const id = state.project.id
  const running = read(ruleRunning)
  const busy = running || read(saving)
  const outcome = read(ruleFieldOutcome)
  const record = plan?.record ?? null
  const pending = record?.stage === 'push'
  const blocks = plan?.blocks ?? []
  let plaque = null
  if (outcome?.answer.ok) {
    const a = outcome.answer
    if (a.commit !== null) plaque = <RuleDone t={t} action={a.action ?? outcome.action} commit={a.commit} base={a.base} files={a.files} />
  } else if (outcome && !outcome.answer.ok) {
    const action = outcome.answer.action ?? outcome.action
    plaque = <RuleFailed t={t} action={action} why={ruleErrorOf(t, outcome.answer.error)} onRetry={() => runRule(id, action, 'field')} />
  }
  if (plaque === null && record && pending) {
    const action = record.action ?? 'update'
    plaque = <RuleFailed t={t} action={action} why={pendingWhy(t, record)} onRetry={() => runRule(id, action, 'field')} />
  }
  if (plan === null || !ruleFieldShown(state)) return plaque
  if (read(ruleConfirm) && blocks.length > 0) {
    return (
      <Stack gap="sm">
        {plaque}
        <Callout tone="warning" title={fill(t.ruleConfirmTitle, { files: filesText(lang, blocks.map((b) => b.file)) })}>
          <Stack gap="sm">
            <Text>{fill(t.ruleConfirmCommit, { base: plan.base })}</Text>
            <Text muted size="sm">
              {t.ruleConfirmHint}
            </Text>
            {running ? (
              <Spinner label={t.ruleRemoving} />
            ) : (
              <Row gap="sm">
                <Button variant="solid" tone="danger" disabled={busy || pending} onPress={() => runRule(id, 'remove', 'field')}>
                  {t.ruleConfirmRemove}
                </Button>
                <Button variant="ghost" onPress={() => set(ruleConfirm, false)}>
                  {t.cancel}
                </Button>
              </Row>
            )}
          </Stack>
        </Callout>
      </Stack>
    )
  }
  let body
  if (plan.broken) {
    body = <Text tone="danger">{fill(t.ruleFieldBroken, { file: plan.broken.file, marks: plan.broken.marks })}</Text>
  } else {
    const kinds = (['short', 'old'] as const).map((kind) => ({ kind, files: blocks.filter((b) => b.kind === kind).map((b) => b.file) }))
    body = (
      <Stack gap="xs">
        {kinds
          .filter((k) => k.files.length > 0)
          .map((k) => (
            <Row key={k.kind} gap="xs" align="center" wrap>
              <Text tone="warning">⚠</Text>
              <Text>{`${k.files.join(', ')} — ${k.kind === 'old' ? t.ruleFieldOld : t.ruleFieldShort}`}</Text>
            </Row>
          ))}
        <Text muted size="sm">
          {t.ruleFieldHint}
        </Text>
        <Button variant="outline" icon="close" disabled={busy || pending} onPress={() => set(ruleConfirm, true)}>
          {t.ruleRemoveButton}
        </Button>
      </Stack>
    )
  }
  return (
    <Stack gap="sm">
      {plaque}
      <Field label={t.ruleField}>{body}</Field>
    </Stack>
  )
}

function Outcome({ t }: { t: Texts }) {
  const now = read(outcome)
  if (!now) return null
  const { answer } = now
  if (!answer.ok)
    return (
      <Callout tone="danger" title={t.errorTitle} icon="error">
        <Text>{errorOf(t, answer.error)}</Text>
      </Callout>
    )
  const done = answer.commit
    ? fill(now.fresh ? t.savedConnect : t.savedEdit, { commit: answer.commit.slice(0, 7), base: now.base, agent: now.agent })
    : t.savedNothing
  return (
    <Callout tone="success" title={done} icon="check">
      {answer.labelsCreated.length > 0 ? <Text>{fill(t.labelsCreated, { labels: answer.labelsCreated.join(', ') })}</Text> : null}
    </Callout>
  )
}

function CheckStatus({ t }: { t: Texts }) {
  const state = read(check)
  const now = read(values)
  if (!state) return null
  const other = now && state.command !== now.testsFull ? ` · ${fill(t.checkOther, { command: state.command })}` : ''
  if (state.state === 'running') return <Spinner label={t.checkRunning + other} />
  if (state.state === 'passed') return <Badge tone="success">{t.checkPassed + other}</Badge>
  if (state.state === 'failed') return <Badge tone="danger">{t.checkFailed + other}</Badge>
  return <Badge tone="warning">{fill(t.checkUnknown, { detail: state.detail ?? '?' }) + other}</Badge>
}

/** «Подготовка рабочего места»: one row of what prepares a new workspace — Orca's setup script, or the kit's. */
function Setup({ t, state }: { t: Texts; state: ProjectState }) {
  const s = state.setup
  const kit = s.kind !== 'orca' && s.kind !== 'orca-none'
  const what =
    s.kind === 'orca'
      ? t.setupOrca
      : s.kind === 'orca-none'
        ? t.setupOrcaNone
        : s.kind === 'kit-run'
          ? t.setupKit
          : s.kind === 'kit-none'
            ? t.setupKitNone
            : t.setupKitMissing
  const command = s.kind === 'orca' ? s.script : s.kind === 'kit-run' ? s.command : null
  return (
    <Field label={t.setup} description={kit ? t.setupKitHint : t.setupOrcaHint}>
      <Row gap="sm" align="center" justify="between" wrap>
        <Row gap="sm" align="center" wrap>
          <Text tone={s.kind === 'kit-missing' ? 'warning' : 'neutral'} muted={s.kind === 'orca-none' || s.kind === 'kit-none'}>
            {command !== null ? `${what}:` : what}
          </Text>
          {command !== null ? <Code>{command}</Code> : null}
        </Row>
        {kit ? null : <Badge tone={s.kind === 'orca' ? 'success' : 'neutral'}>{s.kind === 'orca' ? '✓ Orca' : 'Orca'}</Badge>}
      </Row>
    </Field>
  )
}

/** The value of «по умолчанию» in the lists of a model and an effort: no model or effort is written so. */
const DEFAULT_CHOICE = '(default)'

/** The models the form offers for an agent: «по умолчанию», the agent's list, and a model of the config that is not in
 *  it, as it is (a save keeps it). */
function modelOptions(t: Texts, state: ProjectState, agent: string, value: string | null) {
  const options = [{ value: DEFAULT_CHOICE, label: t.byDefault }, ...(state.models?.[agent]?.models ?? []).map((m) => ({ value: m.id, label: m.label }))]
  if (value !== null && !options.some((o) => o.value === value)) options.push({ value, label: value })
  return options
}

/** The efforts the form offers for an agent, the same way. */
function effortOptions(t: Texts, state: ProjectState, agent: string, value: string | null) {
  const options = [{ value: DEFAULT_CHOICE, label: t.byDefault }, ...(state.models?.[agent]?.efforts ?? []).map((e) => ({ value: e, label: e }))]
  if (value !== null && !options.some((o) => o.value === value)) options.push({ value, label: value })
  return options
}

/** «Claude · Opus 5.5 · high»: the agent of the tasks the form says, its model's name and its effort; the agent alone
 *  without a choice. */
function formChoiceLine(state: ProjectState, form: FormValues): string {
  const label = state.agents.find((a) => a.id === form.agent)?.label ?? form.agent
  return choiceLine(label, { agent: form.agent, model: form.model, effort: form.effort }, state.models ?? {})
}

/** A row of «Агенты»: agent › model › effort. A new agent starts with its own model and effort. */
function AgentRow({
  t,
  state,
  fresh,
  title,
  choice,
  onChange
}: {
  t: Texts
  state: ProjectState
  fresh: boolean
  title: string
  choice: { agent: string; model: string | null; effort: string | null }
  onChange: (next: { agent: string; model: string | null; effort: string | null }) => void
}) {
  const found = state.agents.find((a) => a.id === choice.agent)
  const models = modelOptions(t, state, choice.agent, choice.model)
  const efforts = effortOptions(t, state, choice.agent, choice.effort)
  const pick = (v: string): string | null => (v === DEFAULT_CHOICE ? null : v)
  // A new project says whether the agent is on this computer; a connected one only when it is not.
  const installed = found?.installed === true
  return (
    <Field label={title}>
      <Row gap="xs" align="center">
        <Box grow>
          <Select
            label={`${title}: ${t.pickAgent}`}
            labelHidden
            value={choice.agent}
            options={state.agents.map((a) => ({ value: a.id, label: a.label }))}
            onChange={(v) => onChange(v === choice.agent ? choice : { agent: v, model: null, effort: null })}
          />
        </Box>
        <Text muted>›</Text>
        <Box grow>
          <Select
            label={`${title}: ${t.pickModel}`}
            labelHidden
            value={choice.model ?? DEFAULT_CHOICE}
            options={models}
            disabled={models.length === 1}
            onChange={(v) => onChange({ ...choice, model: pick(v) })}
          />
        </Box>
        <Text muted>›</Text>
        <Box grow>
          <Select
            label={`${title}: ${t.pickEffort}`}
            labelHidden
            value={choice.effort ?? DEFAULT_CHOICE}
            options={efforts}
            disabled={efforts.length === 1}
            onChange={(v) => onChange({ ...choice, effort: pick(v) })}
          />
        </Box>
      </Row>
      {fresh || !installed ? (
        <Row gap="sm">
          <Badge tone={installed ? 'neutral' : 'warning'}>{installed ? t.installed : t.notInstalled}</Badge>
        </Row>
      ) : null}
    </Field>
  )
}

/** The title of a group of the form, with its line. */
function GroupTitle({ title }: { title: string }) {
  return (
    <Stack gap="xs">
      <Text size="sm" weight="semibold" muted>
        {title.toUpperCase()}
      </Text>
      <Separator />
    </Stack>
  )
}

function Form({ t, state, form }: { t: Texts; state: ProjectState; form: FormValues }) {
  const fresh = state.status === 'none'
  const shown = read(before)
  const base = shown ? shown.baseBranch : form.baseBranch
  const busy = read(saving)
  const testsEmpty = form.testsFull.trim() === ''
  const maxValue = form.maxInProgress === null ? 'none' : String(form.maxInProgress)
  const maxOptions = [
    ...['1', '2', '3'].map((n) => ({ value: n, label: n })),
    ...(form.maxInProgress !== null && form.maxInProgress > 3 ? [{ value: maxValue, label: maxValue }] : []),
    { value: 'none', label: t.noLimit }
  ]
  // The source of a value is a hint of a new project; a connected project's values are those of its config.
  const source = (s: Source) => (fresh || s !== 'config' ? <SourceBadge t={t} source={s} /> : null)
  return (
    <Stack gap="md">
      {fresh ? (
        <Callout tone="accent" title={t.formTitle}>
          <Text>{t.formHint}</Text>
        </Callout>
      ) : (
        <Heading level={3}>{t.editTitle}</Heading>
      )}
      {state.status === 'invalid' ? (
        <Callout tone="danger" title={t.invalidTitle} icon="warning">
          <Stack gap="xs">
            {state.problems.map((p) => (
              <Text key={p}>{p}</Text>
            ))}
          </Stack>
        </Callout>
      ) : null}
      {state.gh.ok ? null : (
        <Callout tone="warning" title={state.gh.problem === 'missing' ? t.ghMissing : t.ghAuth} icon="warning">
          <Text>{state.gh.problem === 'missing' ? t.ghMissingHint : t.ghAuthHint}</Text>
        </Callout>
      )}
      <GroupTitle title={t.groupAgents} />
      <AgentRow
        t={t}
        state={state}
        fresh={fresh}
        title={t.agent}
        choice={{ agent: form.agent, model: form.model, effort: form.effort }}
        onChange={(c) => {
          const now = read(values)
          if (now) set(values, { ...now, agent: c.agent, model: c.model, effort: c.effort })
        }}
      />
      <AgentRow
        t={t}
        state={state}
        fresh={fresh}
        title={t.review}
        choice={{ agent: form.reviewAgent, model: form.reviewModel, effort: form.reviewEffort }}
        onChange={(c) => {
          const now = read(values)
          if (now) set(values, { ...now, reviewAgent: c.agent, reviewModel: c.model, reviewEffort: c.effort })
        }}
      />
      <Text muted size="sm">
        {t.agentsHint}
      </Text>
      <GroupTitle title={t.groupTasks} />
      <RadioGroup
        label={t.maxInProgress}
        orientation="horizontal"
        value={maxValue}
        options={maxOptions}
        onChange={(v) => change('maxInProgress', v === 'none' ? null : Number(v))}
      />
      <Field label={t.testsFull}>
        <Row gap="sm" align="center">
          <Box grow>
            <Input
              label={t.testsFull}
              labelHidden
              value={form.testsFull}
              placeholder={testsEmpty ? t.testsEmptyPlaceholder : undefined}
              onChange={(v) => change('testsFull', v)}
            />
          </Box>
          {source(state.sources.testsFull)}
        </Row>
        {testsEmpty ? (
          // Without the command the project connects and saves all the same (task #132): its tasks wait for it.
          <Text muted size="sm">
            {fresh ? t.testsEmptyConnect : t.testsEmptySave}
          </Text>
        ) : (
          <Row gap="sm" align="center">
            <Link onPress={() => runCheck()}>{t.checkRun}</Link>
            <CheckStatus t={t} />
          </Row>
        )}
      </Field>
      <Field label={t.baseBranch}>
        <Row gap="sm" align="center">
          <Box grow>
            <Input label={t.baseBranch} labelHidden value={form.baseBranch} onChange={(v) => change('baseBranch', v)} />
          </Box>
          {source(state.sources.baseBranch)}
        </Row>
      </Field>
      <Collapsible title={t.more} description={ruleFieldShown(state) ? `${t.moreHint} · ${t.moreHintRule}` : t.moreHint} defaultOpen={false}>
        <Stack gap="md">
          <Textarea
            label={t.afterMerge}
            value={form.afterMerge}
            rows={3}
            placeholder="make migrate"
            onChange={(v) => change('afterMerge', v)}
          />
          <Text muted size="sm">
            {t.afterMergeHint}
          </Text>
          {state.fixedSteps.length > 0 ? (
            <Stack gap="xs">
              <Text muted size="sm">
                {t.fixedSteps}
              </Text>
              {state.fixedSteps.map((s) => (
                <Code key={String(s.index)} block>
                  {s.text}
                </Code>
              ))}
            </Stack>
          ) : null}
          <Textarea label={t.dataRule} value={form.dataRule} rows={4} onChange={(v) => change('dataRule', v)} />
          <Setup t={t} state={state} />
          <RuleField t={t} state={state} />
        </Stack>
      </Collapsible>
      <Outcome t={t} />
      <Row gap="sm" align="center">
        <Button
          variant="solid"
          tone="accent"
          icon={busy ? undefined : 'check'}
          disabled={busy || !state.gh.ok || read(ruleRunning)}
          onPress={() => submit()}
        >
          {busy ? t.saving : fresh ? t.connect : t.save}
        </Button>
        {!fresh ? (
          <Button variant="ghost" disabled={busy} onPress={() => cancel()}>
            {t.cancel}
          </Button>
        ) : null}
      </Row>
      <Text muted size="sm">
        {fill(t.saveHint, { base: base || '…' })}
      </Text>
    </Stack>
  )
}

function cancel(): void {
  set(values, read(before))
  set(editing, false)
  set(ruleConfirm, false)
}

/** The switch «Очередь включена»: kept by the worker for this computer; the panel shows the change at once. */
async function switchQueue(on: boolean): Promise<void> {
  const id = read(picked)
  const answer = read(queue)
  if (!id || !answer?.queue) return
  // Switched on by the worker, the card «На этом компьютере проект не подготовить» is gone with it (task #108).
  const put = (enabled: boolean, settled = false) => {
    const now = read(queue)
    if (now?.queue && read(picked) === id)
      set(queue, { ...now, queue: { ...now.queue, enabled, ...(settled && enabled ? { unprepared: null } : {}) } } as QueueAnswer)
  }
  put(on)
  try {
    put((await plugin.request('queue.setEnabled', { projectId: id, enabled: on })).enabled, true)
  } catch {
    put(!on)
  }
}

const STEP_TEXT: Record<Step, keyof Texts> = {
  picture: 'stepPicture',
  taken: 'stepTaken',
  code: 'stepCode',
  tests: 'stepTests',
  review: 'stepReview',
  merge: 'stepMerge'
}

function queueErrorText(t: Texts, error: QueueError): string {
  if (error.code === 'gh-missing') return `${t.ghMissing}. ${t.ghMissingHint}`
  if (error.code === 'gh-auth') return `${t.ghAuth}${error.detail ? ` (${error.detail})` : ''}. ${t.ghAuthHint}`
  if (error.code === 'invalid') return `${t.invalidTitle}: ${error.problems.join('; ')}`
  if (error.code === 'not-connected') return t.notConnected
  return error.detail
}

/** «Claude · Opus 5.5 · high»: the agent, model and effort this computer launched a task with; the queue's agent for a
 *  task it does not run. */
function launchLine(launch: LaunchView | undefined, agent: string): string {
  if (!launch) return agent
  return [launch.agent, launch.model, launch.effort].filter((x): x is string => x !== null).join(' · ')
}

/** The mark of a task whose agent was resumed without its model or effort; null when it has them. */
function resumedText(t: Texts, launch: LaunchView | undefined): string | null {
  const lost = launch?.resumed ?? []
  if (lost.length === 0) return null
  return lost.includes('model') && lost.includes('effort') ? t.resumedBoth : lost.includes('model') ? t.resumedModel : t.resumedEffort
}

/** How the queue of the picked project stands by «Готовность к работе ИИ» (task #125, task #132): `held` — the project
 *  has ✗ on this computer, its tasks but those agent:readiness wait; `noTests` — the config of its base branch names no
 *  command of the full tests: `code` — its tasks but those agent:readiness wait for it, `empty` — an empty project, its
 *  tasks go one at a time (`busy`: one is in progress or waits for its owner); `name` and `verdict` — for «✗ <проект>
 *  снят» of a merged task that fixed a ✗; `consent` — its setup is not approved here and it was never prepared here
 *  (task #144): its tasks, agent:readiness too, wait for the consent. */
type Hold = { held: boolean; name: string; verdict: Verdict | null; noTests: 'code' | 'empty' | null; busy: boolean; consent?: boolean }
const NO_HOLD: Hold = { held: false, name: '', verdict: null, noTests: null, busy: false }

/** The longest run of characters without a space the title of a task keeps before a break opportunity. */
const TITLE_RUN = 24

/**
 * A title as the link of a task shows it: a zero-width space after every TITLE_RUN characters of a run without a space
 * (task #132). Orca draws a link as a button as wide as its longest word: a title of 120 characters without a space
 * would stick out of the panel; with these it wraps, and reads the same. Also the link back to the queue and the
 * heading of the screen of a task (task #138): Orca draws that heading without a break inside a word.
 */
function breakable(title: string): string {
  return title.replace(new RegExp(`[^\\s\u200b]{${TITLE_RUN + 1},}`, 'g'), (run) => (run.match(new RegExp(`.{1,${TITLE_RUN}}`, 'gu')) ?? [run]).join('\u200b'))
}

/** One task of the queue: its number and title (a link to the issue), what it is doing, how long, «новая». */
function TaskRow({ t, task, kind, agent, fresh, hold = NO_HOLD }: { t: Texts; task: QueueTask; kind: Filter | 'merged'; agent: string; fresh: boolean; hold?: Hold }) {
  const now = read(clock)
  const lang = read(language) ?? DEFAULT_LANGUAGE
  const since = task.since != null ? ` · ${durationText(lang, task.since, now)}` : ''
  let line: string
  let mark = <Text muted>●</Text>
  let badge = fresh ? <Badge tone="accent">{t.isNew}</Badge> : null
  let progress = null
  let resumed: string | null = null
  // A task of the queue of a project with ✗ waits here (task #125); one agent:readiness is taken. Without the command of
  // the full tests (task #132) the tasks of a project with code wait for it, and those of an empty project go one by one.
  const ordinary = kind === 'queued' && task.readiness !== true
  const waitsTests = ordinary && hold.noTests === 'code'
  const waitsReady = ordinary && !waitsTests && hold.held
  // Task #144: after those, the consent to the setup — a task agent:readiness waits for it too.
  const waitsConsent = kind === 'queued' && !waitsTests && !waitsReady && hold.consent === true
  const waitsOne = ordinary && !waitsTests && !waitsReady && !waitsConsent && hold.noTests === 'empty' && (hold.busy || task.next !== true)
  const waitLine = waitsTests ? t.readinessWaitsTests : waitsReady ? t.readinessWaits : waitsConsent ? t.setupWaits : waitsOne ? t.readinessWaitsOne : null
  // Its agent stopped with an error and the plugin goes on with it by itself (task #142): a warning under the row.
  let failed: string | null = null
  if (kind === 'waiting') {
    // Why it waits (task #142): its agent asks, or the plugin gave it to its owner — a background command over an
    // hour, a turn without its report, three errors in a row.
    const why = task.stall === 'command' ? t.stallCommandRow : task.stall === 'idle' ? t.stallIdleRow : task.stall === 'errors' ? t.stallErrorsRow : t.agentAsks
    line = `${why}${since}`
    mark = <Text tone="warning">●</Text>
    badge = <Badge tone="warning">{t.answer}</Badge>
  } else if (kind === 'working') {
    const step = task.step ?? 'taken'
    const index = STEPS.indexOf(step)
    line = `${launchLine(task.launch, agent)} · ${t[STEP_TEXT[step]]}${since}`
    resumed = resumedText(t, task.launch)
    if (task.failedAt != null) failed = fill(t.agentFailedRow, { when: whenCheckedText(lang, task.failedAt, now) })
    // The plugin went on with it by itself over its background command (task #159); an error is what happens now.
    else if (task.wentOn) failed = fill(task.wentOn.why === 'hung' ? t.wentOnHungRow : t.wentOnLostRow, { when: whenCheckedText(lang, task.wentOn.at, now) })
    mark = <Text tone="success">●</Text>
    // The share of the six steps of screen A3 passed: the steps before the one the task is at.
    progress = (
      <Progress label={fill(t.stepOf, { step: index + 1, count: STEPS.length })} labelHidden value={Math.round((index / STEPS.length) * 100)} />
    )
  } else if (kind === 'merged') {
    line = fill(t.mergedAt, { time: clockText(task.mergedAt ?? 0) })
    if (fixedBad(hold.verdict, task.number)) line = `${line} · ${fill(t.readinessFixedTask, { project: hold.name })}`
    mark = <Text tone="success">✓</Text>
  } else if (waitLine !== null) {
    line = task.waits && task.waits.length > 0 ? `${waitLine} · ${fill(t.waitsFor, { deps: task.waits.join(', ') })}` : waitLine
  } else if (task.returnedFrom) {
    // A task a computer gave back (task #108): «в очереди · вернулась с <computer>», «следующая» as its badge.
    const waits = task.waits && task.waits.length > 0 ? fill(t.waitsFor, { deps: task.waits.join(', ') }) : t.inQueue
    line = `${waits} · ${fill(t.returnedFrom, { machine: task.returnedFrom })}`
    if (task.next && badge === null) badge = <Badge tone="neutral">{t.next}</Badge>
  } else if (task.next) line = t.next
  else if (task.waits && task.waits.length > 0) line = fill(t.waitsFor, { deps: task.waits.join(', ') })
  else line = t.inQueue
  // A task in progress opens its screen with its steps (A3); a task waiting for its owner the screen of its question
  // and the answer (A4).
  const steps =
    kind === 'working' ? (
      <IconButton icon="next" label={t.openTask} tooltip={t.openTask} variant="ghost" size="sm" onPress={() => loadTask(task.number, 'steps')} />
    ) : kind === 'waiting' ? (
      <IconButton icon="next" label={t.answerOpen} tooltip={t.answerOpen} variant="ghost" size="sm" onPress={() => loadTask(task.number, 'answer')} />
    ) : null
  return (
    <Box border={fresh ? 'accent' : false} background={fresh ? 'muted' : 'none'} radius="md" paddingX="sm" paddingY="xs">
      <Stack gap="xs">
        <Row gap="sm" align="center" justify="between">
          <Row gap="sm" align="center">
            <Box shrink={false}>{mark}</Box>
            <Link href={task.url}>{`#${task.number} ${breakable(task.title)}`}</Link>
          </Row>
          {/* Its mark, its badges and its button keep their size: a long title wraps beside them, never squeezes them
              (task #142, the loaded frame at 390). */}
          <Box direction="row" gap="xs" align="center" shrink={false}>
            {task.readiness ? <Badge tone="success">{LABEL_READINESS}</Badge> : null}
            {badge}
            {steps}
          </Box>
        </Row>
        {waitLine !== null ? (
          <Text tone="warning" size="sm">
            {line}
          </Text>
        ) : (
          <Text muted size="sm">
            {line}
          </Text>
        )}
        {resumed !== null ? (
          <Text tone="warning" size="sm">
            {`⚠ ${resumed}`}
          </Text>
        ) : null}
        {failed !== null ? (
          <Text tone="warning" size="sm">
            {`⚠ ${failed}`}
          </Text>
        ) : null}
        {progress}
      </Stack>
    </Box>
  )
}

function Group({ t, title, tasks, kind, view, seen, hold }: { t: Texts; title: string; tasks: QueueTask[]; kind: Filter | 'merged'; view: QueueView; seen: number[] | null; hold: Hold }) {
  return (
    <Stack gap="xs">
      <Text size="sm" weight="semibold" muted>
        {title}
      </Text>
      {tasks.length === 0 ? (
        <Text muted size="sm">
          {t.groupEmpty}
        </Text>
      ) : (
        tasks.map((task) => (
          <TaskRow key={String(task.number)} t={t} task={task} kind={kind} agent={view.agent} fresh={seen !== null && !seen.includes(task.number)} hold={hold} />
        ))
      )}
    </Stack>
  )
}

/** The queue of a connected project: the filter, the groups, when it was read. */
function QueueList({ t, view, seen, hold }: { t: Texts; view: QueueView; seen: number[] | null; hold: Hold }) {
  const groups = [
    { kind: 'waiting' as const, title: t.groupWaiting, tasks: view.waiting },
    { kind: 'working' as const, title: t.groupWorking, tasks: view.working },
    { kind: 'queued' as const, title: t.groupQueued, tasks: view.queued },
    { kind: 'merged' as const, title: t.groupMerged, tasks: view.merged }
  ]
  const all = groups.filter((g) => g.tasks.length > 0)
  const one = (kind: Filter) => groups.filter((g) => g.kind === kind)
  const draw = (list: typeof groups) =>
    list.map((g) => <Group key={g.kind} t={t} title={g.title} tasks={g.tasks} kind={g.kind} view={view} seen={seen} hold={hold} />)
  return (
    <Tabs label={t.queueFilter} value={read(filter)} onChange={(v) => set(filter, (['all', 'waiting', 'working', 'queued'].includes(v) ? v : 'all') as Filter)}>
      <Tab value="all" label={t.filterAll}>
        <Stack gap="md">
          {all.length > 0 ? draw(all) : <EmptyState icon="layers" title={t.queueEmpty} description={t.queueEmptyHint} />}
        </Stack>
      </Tab>
      <Tab value="waiting" label={fill(t.filterWaiting, { count: view.waiting.length })}>
        <Stack gap="md">{draw(one('waiting'))}</Stack>
      </Tab>
      <Tab value="working" label={fill(t.filterWorking, { count: view.working.length })}>
        <Stack gap="md">{draw(one('working'))}</Stack>
      </Tab>
      <Tab value="queued" label={fill(t.filterQueued, { count: view.queued.length })}>
        <Stack gap="md">{draw(one('queued'))}</Stack>
      </Tab>
    </Tabs>
  )
}

/** «код 1» of a setup's exit code; the code of Orca's wait that ran out says so. */
const setupCodeText = (t: Texts, code: number | null | undefined): string =>
  fill(code === 124 ? t.setupCodeTimeout : t.setupCode, { code: code ?? '?' })

/** The texts of a step of screen A3: its label, what goes right after it (`inline`: how long Orca's setup goes), on its
 *  right (a time, the commits, how long it goes), and under it (`note`: what the plugin does, why it stopped). */
function stepTexts(t: Texts, lang: Language, view: TaskView, step: StepView, now: number): { label: string; detail: string; inline?: string; note?: string; warn?: boolean } {
  const time = step.at !== null ? clockText(step.at) : ''
  const going = step.at !== null ? fill(t.taskGoing, { time: durationText(lang, step.at, now) }) : ''
  switch (step.step) {
    case 'picture':
      return { label: step.noPicture ? t.taskNoPicture : t.taskPicture, detail: step.noPicture ? '' : time }
    case 'taken':
      if (step.state === 'done') return { label: t.taskTaken, detail: time }
      return { label: t.taskTaken, detail: step.state === 'active' ? t.taskTaking : '' }
    case 'setup':
      // Orca's setup before the agent (task #108): «Orca готовит рабочее место · идёт 4 мин», done, or stopped.
      if (step.state === 'done') return { label: t.taskPrepared, detail: time }
      // Orca skipped it (task #138): «пропущено».
      if (step.state === 'stopped' && step.skipped) return { label: t.taskPreparing, detail: t.taskSetupSkipped }
      if (step.state === 'stopped') return { label: t.taskPreparing, detail: '', note: fill(t.taskSetupFailed, { code: setupCodeText(t, step.code) }) }
      if (step.state === 'active') return { label: t.taskPreparing, detail: '', inline: going ? `· ${going}` : undefined, note: t.taskPreparingNote }
      return { label: t.taskPreparing, detail: '' }
    case 'code': {
      // The plugin went on with it by itself over its background command (task #159): why and when, until its report is
      // handed in — under the step that is done too.
      let went: { note?: string; warn?: true } = {}
      if (step.wentOn) {
        const text = step.wentOn.why === 'hung' ? t.wentOnHungStep : t.wentOnLostStep
        went = { note: `⚠ ${fill(text, { when: sentenceStart(whenCheckedText(lang, step.wentOn.at, now)) })}`, warn: true }
      }
      if (step.state === 'done')
        return { label: t.taskCodeDone, detail: [step.commits != null ? commitsText(lang, step.commits) : '', time].filter(Boolean).join(' · '), ...went }
      if (step.state === 'stopped' && step.skipped) return { label: t.taskCode, detail: t.taskAgentHalted }
      if (step.state === 'stopped') return { label: t.taskCode, detail: '', note: t.taskFirstScreen }
      // Its agent stopped with an error (task #142): when, why, and the try of the plugin that comes next.
      if (step.state === 'active' && step.error) {
        const e = step.error
        const said = e.network ? fill(t.stepErrorNetwork, { agent: view.agent }) : (e.text ?? t.stepErrorUnread)
        // The sentence ends once: «Connection error.», «…перегруз…» as they are, a period after the others.
        const why = /[.!?…]$/u.test(said) ? said : `${said}.`
        const note = `⚠ ${fill(t.stepErrorNote, { when: whenCheckedText(lang, e.at, now), why, attempt: e.attempt, of: e.of })}`
        return { label: t.taskCode, detail: going, note, warn: true }
      }
      return { label: t.taskCode, detail: step.state === 'active' ? going : '', ...(step.state === 'active' ? went : {}) }
    }
    case 'tests': {
      const sha = step.sha ?? null
      const label = sha ? fill(t.taskTestsOn, { sha: sha.slice(0, 7) }) : t.taskTests
      if (step.state === 'active') return { label, detail: step.at !== null ? fill(t.taskTestsGoing, { time: durationText(lang, step.at, now) }) : '' }
      return { label, detail: step.state === 'done' ? time : '' }
    }
    case 'review':
      return { label: t.taskReview, detail: step.state === 'active' ? going : step.state === 'done' ? time : '' }
    case 'merge': {
      const pr = step.pr != null ? fill(t.taskPr, { pr: step.pr }) : ''
      if (step.state === 'active') return { label: t.taskMerge, detail: [pr, going].filter(Boolean).join(' · ') }
      return { label: t.taskMerge, detail: step.state === 'done' ? [pr, time].filter(Boolean).join(' · ') : '' }
    }
  }
}

/** The link back to the queue of the project (A2), at the top of the screen of a task. */
function Back({ t, name }: { t: Texts; name: string }) {
  return (
    <Row gap="sm" align="center">
      <Text muted>←</Text>
      <Link onPress={() => closeTask()}>{breakable(fill(t.taskBack, { project: name }))}</Link>
    </Row>
  )
}

/** The screen of a task (A3): its steps, the points of the agent's report and the buttons. */
function TaskScreen({ t, state }: { t: Texts; state: ProjectState }) {
  const number = read(opened) as number
  const view = read(taskView)
  const failed = read(taskFailure)
  const lang = read(language) ?? DEFAULT_LANGUAGE
  const now = read(clock)
  const back = <Back t={t} name={state.project.name} />
  if (view === null)
    return (
      <Stack gap="md">
        {back}
        {failed ? (
          <Callout tone="danger" title={t.loadFailed} icon="error">
            <Stack gap="sm">
              <Text>{failed}</Text>
              <Button variant="outline" icon="refresh" onPress={() => loadTask(number)}>
                {t.reload}
              </Button>
            </Stack>
          </Callout>
        ) : read(taskMissing) ? (
          <EmptyState icon="layers" title={fill(t.taskNotFound, { number })} />
        ) : (
          <Skeleton shape="text" lines={6} label={`#${number}`} />
        )}
      </Stack>
    )
  // A task waiting for its owner shows its question (A4) — one just stopped on its screen of steps keeps that screen.
  // A task the plugin stopped before its agent worked (task #108) shows its steps with the card «Задача остановлена».
  const halt = view.halt ?? null
  if (view.status === 'waiting' && view.waiting && halt === null && (read(openedAs) === 'answer' || view.state !== 'stopped'))
    return <WaitingScreen t={t} view={view} name={state.project.name} />
  const status =
    halt !== null
      ? t.taskHalted
      : view.status === 'working'
        ? t.taskWorking
        : view.status === 'waiting'
          ? t.taskWaiting
          : view.status === 'merged'
            ? t.taskMerged
            : t.taskQueued
  const tone = halt !== null ? 'danger' : view.status === 'working' || view.status === 'merged' ? 'success' : view.status === 'waiting' ? 'warning' : 'neutral'
  const live = view.mine && (view.state === 'launched' || view.state === 'claimed' || view.state === 'testing')
  return (
    <Stack gap="md">
      {back}
      <Stack gap="xs">
        <Heading level={3}>{`#${view.number} ${breakable(view.title)}`}</Heading>
        <Row gap="sm" align="center" wrap>
          <Badge tone={tone}>{status}</Badge>
          <Text muted size="sm">
            {fill(t.taskAgentBranch, { agent: launchLine(view.launch, view.agent), branch: view.branch })}
          </Text>
        </Row>
        {resumedText(t, view.launch) !== null ? (
          <Text tone="warning" size="sm">
            {`⚠ ${resumedText(t, view.launch)}`}
          </Text>
        ) : null}
      </Stack>
      {halt !== null ? <HaltCard t={t} view={view} halt={halt} name={state.project.name} /> : null}
      <Stack gap="xs">
        {view.steps.map((step, i) => {
          const { label, detail, inline, note, warn } = stepTexts(t, lang, view, step, now)
          const mark =
            step.state === 'done' ? (
              <Text tone="success">✓</Text>
            ) : step.state === 'active' ? (
              <Spinner label={label} labelHidden />
            ) : step.state === 'stopped' ? (
              <Text tone="danger">✕</Text>
            ) : (
              <Text muted>{String(i + 1)}</Text>
            )
          return (
            <Stack key={step.step} gap="none">
              <Row gap="sm" align="center" justify="between">
                <Row gap="sm" align="center">
                  {mark}
                  <Text muted={step.state === 'pending'} weight={step.state === 'active' || step.state === 'stopped' ? 'medium' : 'regular'}>
                    {label}
                  </Text>
                  {inline ? (
                    <Text muted size="sm">
                      {inline}
                    </Text>
                  ) : null}
                </Row>
                {/* A time or a duration, short: it keeps its width and the label wraps beside it, «09:15» never broken
                    in two at 390 (task #142). */}
                <Box shrink={false}>
                  <Text muted size="sm">
                    {detail}
                  </Text>
                </Box>
              </Row>
              {note && warn ? (
                <Text tone="warning" size="sm">
                  {note}
                </Text>
              ) : note ? (
                <Text muted size="sm">
                  {note}
                </Text>
              ) : null}
            </Stack>
          )
        })}
      </Stack>
      {view.mine ? (
        <Card title={t.reportTitle}>
          {view.report === null ? (
            <Text muted size="sm">
              {t.reportNone}
            </Text>
          ) : (
            <Stack gap="xs">
              {view.report.points.map((point, i) => (
                <Checkbox key={String(i)} label={point.text} checked={point.met === true} disabled />
              ))}
              <Checkbox
                label={t.reportTests}
                checked={view.tests?.state === 'passed' && view.tests.sha === view.report.sha}
                disabled
              />
              {view.report.fresh ? null : (
                <Text tone="warning" size="sm">
                  {fill(t.reportStale, { sha: view.report.sha.slice(0, 7) })}
                </Text>
              )}
            </Stack>
          )}
        </Card>
      ) : (
        <Text muted size="sm">
          {fill(t.taskOther, { owner: view.owner ?? '—' })}
        </Text>
      )}
      {view.stopped ? (
        <Callout tone="warning" icon="stop" title={t.taskBlocked}>
          <Text>{fill(t.stopped, { who: view.stopped.by, time: clockText(view.stopped.at) })}</Text>
        </Callout>
      ) : view.reason && halt === null ? (
        <Callout tone="warning" icon="warning" title={t.taskBlocked}>
          <Text>{view.reason}</Text>
        </Callout>
      ) : null}
      {failed ? (
        <Text tone="danger" size="sm">
          {failed}
        </Text>
      ) : null}
      <Row gap="sm" wrap>
        {halt === null ? (
          <Button variant="outline" icon="agent" disabled={!view.mine || !live} onPress={() => openAgent(view)}>
            {t.openAgent}
          </Button>
        ) : null}
        <Button variant="outline" icon="link" disabled={view.picture === null} onPress={() => view.picture && openLink(view.picture)}>
          {t.picture}
        </Button>
        {halt === null ? (
          <Button variant="outline" icon="open-external" onPress={() => openLink(view.url)}>
            {t.issue}
          </Button>
        ) : null}
        {halt === null ? (
          <Button variant="outline" tone="danger" icon="stop" disabled={!live || read(stopping)} onPress={() => stopTask(view)}>
            {t.stop}
          </Button>
        ) : null}
      </Row>
    </Stack>
  )
}

/**
 * «Задача остановлена» over the steps of a task the plugin stopped before its agent worked (task #108): why, and what
 * to do — the setup failed: «Открыть терминал Setup» and «Issue»; Claude Code waits on its first screen, or Orca skipped
 * the setup (task #138: no Setup terminal there; the workspace by its own name, the project by `name`): «Открыть
 * агента» and «Issue».
 */
function HaltCard({ t, view, halt, name }: { t: Texts; view: TaskView; halt: NonNullable<TaskView['halt']>; name: string }) {
  // Task #144: Orca skipped the setup before the consent, or the plugin kept the workspace after it.
  if (halt.kind === 'skipped' && (halt.approved !== true || halt.kept !== undefined)) return <ConsentHalt t={t} view={view} halt={halt} />
  const text =
    halt.kind === 'setup'
      ? fill(t.haltSetup, { workspace: halt.workspace, code: setupCodeText(t, halt.code) })
      : halt.kind === 'skipped'
        ? fill(halt.approved ? (halt.closed ? t.haltSkippedApproved : t.haltSkippedApprovedOpen) : halt.closed ? t.haltSkipped : t.haltSkippedOpen, { workspace: halt.workspace, project: name })
        : fill(t.haltFirstScreen, { workspace: halt.workspace })
  return (
    <Callout tone="danger" icon="stop" title={t.taskBlocked}>
      <Stack gap="sm">
        <Text>{text}</Text>
        <Row gap="sm" wrap>
          {halt.kind === 'setup' ? (
            <Button variant="solid" tone="accent" icon="terminal" onPress={() => openSetup(view.projectId, view.number, true)}>
              {t.openSetup}
            </Button>
          ) : (
            <Button variant="solid" tone="accent" icon="agent" onPress={() => openAgent(view)}>
              {t.openAgent}
            </Button>
          )}
          <Button variant="outline" icon="open-external" onPress={() => openLink(view.url)}>
            {t.issue}
          </Button>
        </Row>
      </Stack>
    </Callout>
  )
}

/** Why the plugin kept a task's workspace after the consent (task #144). */
function keptText(t: Texts, why: KeptWhy): string {
  return why === 'changed' ? t.keptChanged : why === 'commits' ? t.keptCommits : why === 'unknown' ? t.keptUnknown : why === 'live' ? t.keptLive : t.keptFailed
}

/**
 * «Задача остановлена» of a task whose workspace Orca did not prepare (task #144, as the picture shows it): the setup not
 * approved here — «Одобрить и продолжить», which opens the question with the script under the buttons; the consent there
 * already — «Продолжить»; the workspace the plugin kept after the consent, and why.
 */
function ConsentHalt({ t, view, halt }: { t: Texts; view: TaskView; halt: Extract<NonNullable<TaskView['halt']>, { kind: 'skipped' }> }) {
  const approval = approvalOf(read(approvalsStored), view.projectId)
  const answer = read(queue)
  const setup = answer?.queue?.projectId === view.projectId ? (answer.queue.setup ?? null) : null
  const asked = read(approvalAsked)
  const open = approval === null && asked !== null && asked.id === view.projectId && asked.where === 'task' && setup?.kind === 'script'
  const busy = read(approvalBusy)
  const failed = read(approvalFailure)
  const text =
    halt.kept !== undefined
      ? fill(halt.kept === 'failed' || halt.kept === 'live' ? t.haltKeptRetry : t.haltKept, { workspace: halt.workspace, why: keptText(t, halt.kept) })
      : fill(halt.closed ? t.haltConsent : t.haltConsentOpen, { workspace: halt.workspace })
  return (
    <Callout tone="danger" icon="stop" title={t.taskBlocked}>
      <Stack gap="sm">
        <Text>{text}</Text>
        <Row gap="sm" wrap>
          {approval !== null ? (
            <Button variant="solid" tone="accent" icon="play" disabled={busy} onPress={() => approveSetup(view.projectId)}>
              {t.haltContinue}
            </Button>
          ) : open ? null : (
            <Button variant="solid" tone="accent" icon="check" disabled={busy || setup?.kind !== 'script'} onPress={() => set(approvalAsked, { id: view.projectId, where: 'task' })}>
              {t.haltApproveContinue}
            </Button>
          )}
          <Button variant="outline" icon="open-external" onPress={() => openLink(view.url)}>
            {t.issue}
          </Button>
        </Row>
        {approval === null && setup?.kind === 'unread' ? (
          <Text tone="warning" size="sm">
            {fill(t.setupUnread, { why: setup.why })}
          </Text>
        ) : null}
        {open && setup?.kind === 'script' ? <SetupQuestion t={t} projectId={view.projectId} script={setup.text} /> : null}
        {!open && failed !== null && failed.id === view.projectId ? (
          <Text tone="danger" size="sm">
            {failed.text}
          </Text>
        ) : null}
      </Stack>
    </Callout>
  )
}

/** The question of the consent (task #144): the script of the base branch whole — long lines wrap, a long script
 *  scrolls —, «Одобрить» (only this press gives the consent) and «Не сейчас» (nothing changes). */
function SetupQuestion({ t, projectId, script }: { t: Texts; projectId: string; script: string }) {
  const busy = read(approvalBusy)
  const failed = read(approvalFailure)
  return (
    <Box border="warning" radius="md" padding="sm">
      <Stack gap="sm">
        <Text weight="semibold">{t.setupQuestion}</Text>
        <CodeView code={script} label={t.setupScriptLabel} language="shell" wrap maxHeight="sm" />
        <Text muted size="sm">
          {t.setupQuestionNote}
        </Text>
        <Row gap="sm" wrap>
          <Button variant="solid" tone="accent" icon="check" disabled={busy} onPress={() => approveSetup(projectId)}>
            {t.setupYes}
          </Button>
          <Button variant="outline" disabled={busy} onPress={() => set(approvalAsked, null)}>
            {t.setupNotNow}
          </Button>
        </Row>
        {failed !== null && failed.id === projectId ? (
          <Text tone="danger" size="sm">
            {failed.text}
          </Text>
        ) : null}
      </Stack>
    </Box>
  )
}

/** The row ⚠ «Одобрите подготовку рабочего места» of the card (task #144), or why the script was not read. */
function ConsentRow({ t, setup }: { t: Texts; setup: SetupView }) {
  return <CheckRow mark="warn" name={t.setupApprove} reasons={[setup.kind === 'script' ? t.setupApproveWhy : fill(t.setupUnread, { why: setup.why })]} />
}

/**
 * «На этом компьютере проект не подготовить» over the queue (task #108): the setup of the first task of the project on
 * this computer failed, the task went back to the queue and the queue is off here — «Открыть терминал Setup» of that
 * task's workspace, «Включить очередь снова» (the switch «Очередь включена»; the card goes with it).
 */
function UnpreparedCard({ t, card, name, projectId }: { t: Texts; card: UnpreparedView; name: string; projectId: string }) {
  const failed = read(setupOpenFailure)
  return (
    <Callout tone="warning" icon="warning" title={t.unpreparedTitle}>
      <Stack gap="sm">
        <Text>{fill(t.unpreparedText, { number: card.number, code: setupCodeText(t, card.code), project: name })}</Text>
        <Row gap="sm" wrap>
          <Button variant="outline" icon="terminal" onPress={() => openSetup(projectId, card.number, false)}>
            {t.openSetup}
          </Button>
          <Button variant="solid" tone="accent" icon="play" onPress={() => switchQueue(true)}>
            {t.queueOnAgain}
          </Button>
        </Row>
        {failed ? (
          <Text tone="danger" size="sm">
            {failed}
          </Text>
        ) : null}
      </Stack>
    </Callout>
  )
}

/** Lines of a text, each its own Text: the panel draws no line breaks inside one. */
function Lines({ text, muted }: { text: string; muted?: boolean }) {
  return (
    <Stack gap="none">
      {text.split('\n').map((line, i) => (
        <Text key={String(i)} muted={muted}>
          {line === '' ? ' ' : line}
        </Text>
      ))}
    </Stack>
  )
}

/**
 * Why the plugin gave the task to its owner though its agent asks nothing (task #142), on screen A4: its background
 * command over an hour — the agent's last message, and that the command may hang —, its turn without its report — its
 * last message (it may have asked) —, or three errors in a row — the error. `question`: what its terminal showed, or —
 * a task of another computer — the plugin's comment in the issue; null: not read (a terminal Orca did not give).
 * `before`: when the plugin already went on with the agent by itself over its command (task #159), as the panel says it.
 */
function StallCallout({ t, why, question, before }: { t: Texts; why: StallKind; question: NonNullable<TaskView['waiting']>['question']; before: string | null }) {
  const title = why === 'command' ? t.stallCommandTitle : why === 'idle' ? t.stallIdleTitle : t.stallErrorsTitle
  // The plugin's comment in the issue (another computer's task): as it is; the agent's terminal: its message, its error.
  const said = question === null ? null : question.from === 'issue' ? question.text : fill(why === 'errors' ? t.stallErrorText : t.stallLastMessage, { text: question.text })
  return (
    <Callout tone="warning" icon="bot" title={title}>
      <Stack gap="xs">
        {said !== null ? <Lines text={said} /> : <Text muted>{t.stallUnread}</Text>}
        {why === 'command' ? <Text>{before === null ? t.stallCommandHangs : `${t.stallCommandHangs} ${fill(t.stallCommandBefore, { when: before })}`}</Text> : null}
      </Stack>
    </Callout>
  )
}

/** The screen of a task that waits for its owner (A4): what the agent asks, «Твой ответ», «Ответить агенту». */
function WaitingScreen({ t, view, name }: { t: Texts; view: TaskView; name: string }) {
  const waiting = view.waiting as NonNullable<TaskView['waiting']>
  const lang = read(language) ?? DEFAULT_LANGUAGE
  const now = read(clock)
  const failed = read(taskFailure)
  const busy = read(answering)
  const text = read(answerText)
  const since = waiting.since !== null ? ` · ${durationText(lang, waiting.since, now)}` : ''
  const question = waiting.question
  const onWay = waiting.answer
  const answerable = waiting.route === 'chat' || waiting.route === 'restart' || waiting.route === 'queue'
  const hint = waiting.route === 'chat' ? t.answerHintChat : waiting.route === 'restart' ? t.answerHintRestart : t.answerHintQueue
  const stage = onWay === null ? '' : onWay.stage === 'comment' ? t.answerStageComment : onWay.stage === 'agent' ? t.answerStageAgent : t.answerStageLabels
  return (
    <Stack gap="md">
      <Back t={t} name={name} />
      <Stack gap="xs">
        <Heading level={3}>{`#${view.number} ${breakable(view.title)}`}</Heading>
        <Row gap="sm" align="center" wrap>
          <Badge tone="warning">{t.taskWaiting}</Badge>
          <Text muted size="sm">{`${launchLine(view.launch, view.agent)}${since}`}</Text>
        </Row>
      </Stack>
      {waiting.why ? (
        <StallCallout t={t} why={waiting.why} question={question} before={waiting.wentOnAt != null ? whenCheckedText(lang, waiting.wentOnAt, now) : null} />
      ) : (
        <Callout tone="warning" icon="bot" title={question?.from === 'issue' ? t.asksIssue : t.asksAgent}>
          {question ? <Lines text={question.text} /> : <Text muted>{t.askUnread}</Text>}
        </Callout>
      )}
      {onWay ? (
        onWay.error ? (
          <Callout tone="danger" icon="error">
            <Text>{fill(t.answerStuck, { detail: onWay.error })}</Text>
          </Callout>
        ) : (
          <Callout tone="neutral" icon="info">
            <Text>{fill(t.answerOnWay, { text: onWay.text, stage })}</Text>
          </Callout>
        )
      ) : null}
      {answerable ? (
        <Stack gap="sm">
          {onWay ? null : (
            <Textarea label={t.yourAnswer} value={text} rows={4} disabled={busy} onChange={(value) => set(answerText, value)} />
          )}
          <Row gap="sm" wrap>
            <Button variant="solid" tone="accent" icon="next" disabled={busy || (onWay === null && text.trim() === '')} onPress={() => sendAnswer(view)}>
              {t.answerSend}
            </Button>
            <Button variant="outline" icon="agent" disabled={!waiting.canOpen} onPress={() => openAgent(view)}>
              {t.openAgent}
            </Button>
          </Row>
          {busy ? <Spinner label={t.answerSend} /> : null}
          <Text muted size="sm">
            {fill(hint, { number: view.number })}
          </Text>
        </Stack>
      ) : (
        <Stack gap="sm">
          <Text muted size="sm">
            {fill(t.answerOther, { owner: view.owner ?? '—' })}
          </Text>
          <Row gap="sm" wrap>
            <Button variant="outline" icon="open-external" onPress={() => openLink(view.url)}>
              {t.issue}
            </Button>
          </Row>
        </Stack>
      )}
      {failed ? (
        <Text tone="danger" size="sm">
          {failed}
        </Text>
      ) : null}
    </Stack>
  )
}

// --- «Готовность к работе ИИ» (task #125, task #132) ------------------------------------------------------------------

const MARK_TONE: Record<Mark, 'success' | 'warning' | 'danger'> = { ok: 'success', warn: 'warning', bad: 'danger' }
/** A name longer than this may be cut in the label of the card: «ⓘ» beside it shows it whole. */
const LABEL_FULL_AFTER = 24

/** A reason of the row «Проект» as the card shows it: «… · компьютер», «так задумано: …», «исправлено задачей #N · 15:02». */
function reasonShown(t: Texts, r: Reason): string {
  if (r.fixedBy !== undefined) return `${r.text} — ${fill(t.readinessFixed, { number: r.fixedBy, time: clockText(r.fixedAt ?? 0) })}`
  if (r.intended) return `${t.readinessIntended}: ${r.text}`
  return r.source === 'computer' ? `${r.text} · ${t.readinessOnComputer}` : r.text
}

/** A row of the card: its mark, its name, each reason on its own line under it, wrapped. */
function CheckRow({ mark, name, reasons }: { mark: Mark; name: string; reasons: string[] }) {
  // The mark keeps its width beside long reasons: Orca's Row lets every child shrink (task #144).
  return (
    <Row gap="sm" align="start">
      <Box shrink={false}>
        <Text tone={MARK_TONE[mark]} weight="semibold">
          {MARK_SYMBOL[mark]}
        </Text>
      </Box>
      <Stack gap="none">
        <Text weight="medium">{name}</Text>
        {reasons.map((reason, i) => (
          <Text key={String(i)} muted size="xs">
            {reason}
          </Text>
        ))}
      </Stack>
    </Row>
  )
}

/** «<проект> · этот компьютер»: the name cut with an ellipsis when it does not fit, «ⓘ» with the whole name beside a
 *  long one. */
function ProjectLabel({ t, name }: { t: Texts; name: string }) {
  return (
    <Row gap="xs" align="center">
      <Box direction="row" align="center" border radius="full" paddingX="sm" minWidth={0} shrink>
        <Text size="xs" weight="medium" truncate>
          {name}
        </Text>
        <Box shrink={false}>
          <Text size="xs" muted>
            {`\u00a0· ${t.readinessHere}`}
          </Text>
        </Box>
      </Box>
      {[...name].length > LABEL_FULL_AFTER ? (
        <IconButton icon="info" label={fill(t.readinessFullName, { name })} tooltip={name} variant="ghost" size="xs" />
      ) : null}
    </Row>
  )
}

/** The three rows of a verdict: «Компьютер», «MCP-серверы», «Проект». */
function VerdictRows({ t, verdict }: { t: Texts; verdict: Verdict }) {
  return (
    <Stack gap="sm">
      <CheckRow mark={verdict.computer.mark} name={t.readinessComputer} reasons={verdict.computer.reasons} />
      <CheckRow mark={verdict.mcp.mark} name={t.readinessMcp} reasons={verdict.mcp.reasons} />
      <CheckRow mark={projectMark(verdict.project)} name={t.readinessProject} reasons={verdict.project.reasons.map((r) => reasonShown(t, r))} />
    </Stack>
  )
}

/** «🤖 Подготовить с ИИ» (solid) or «Проверить снова» (outline), and what its last press did for this project. */
function ReadinessButton({ t, state, again }: { t: Texts; state: ProjectState; again: boolean }) {
  return (
    <Row gap="sm" wrap>
      <Button variant={again ? 'outline' : 'solid'} tone={again ? undefined : 'accent'} disabled={read(readinessStarting)} onPress={() => checkReadiness(state.project.id, state.project.name)}>
        {again ? t.readinessCheckAgain : t.readinessCheck}
      </Button>
    </Row>
  )
}

/** What the last press of the card did for this project: the agent's tab opened, or why it did not open. */
function ReadinessNotes({ t, state }: { t: Texts; state: ProjectState }) {
  const opened = read(readinessOpened)
  const failed = read(readinessFailure)
  const shown = opened !== null && opened.id === state.project.id
  const wrong = failed !== null && failed.id === state.project.id
  if (!shown && !wrong) return null
  return (
    <Stack gap="xs">
      {shown ? (
        <Text muted size="sm">
          {fill(t.readinessRunning, { project: opened.name })}
        </Text>
      ) : null}
      {wrong ? (
        <Text tone="danger" size="sm">
          {failed.text}
        </Text>
      ) : null}
    </Stack>
  )
}

/** Where the preparation of the project stands: the wait for «Утверждаю» on the picture of the check, the task that
 *  prepares it, or the button. */
function ReadinessAction({ t, state, verdict, preparing, again }: { t: Texts; state: ProjectState; verdict: Verdict | null; preparing: number | null; again: boolean }) {
  if (preparing !== null)
    return (
      <Row gap="sm" align="center" justify="between" wrap>
        <Text weight="medium">{fill(t.readinessPreparing, { number: preparing })}</Text>
        <ReadinessButton t={t} state={state} again />
      </Row>
    )
  if (verdict?.awaiting)
    return (
      <Text tone="accent" weight="medium">
        {t.readinessAwaiting}
      </Text>
    )
  return <ReadinessButton t={t} state={state} again={again} />
}

/** How the base branch of the picked project stands (task #132): no command of the full tests, an empty project. */
type BaseNote = { noTests: 'code' | 'empty' | null; only: string[] }

/**
 * The card «Готовность к работе ИИ» of the picked project (task #125, task #132): its verdict on this computer, or «Ещё
 * не проверялся»; ✗ «Нет команды тестов» and ⚠ «Проект пустой» from its base branch; the line of a project with ✗; the
 * wait for «Утверждаю»; the task that prepares it; folded into «✓ <проект> готов к работе ИИ» when it is ready. Task
 * #144: ⚠ «Одобрите подготовку рабочего места» while the setup of the base branch (`setup`) is not approved here
 * (`approval`) — never folded then —, its question with the script; the folded card names the time of the consent.
 */
function ReadinessCard({
  t,
  state,
  verdict,
  base = { noTests: null, only: [] },
  preparing = null,
  setup = null,
  approval = null
}: {
  t: Texts
  state: ProjectState
  verdict: Verdict | null
  base?: BaseNote
  preparing?: number | null
  setup?: SetupView | null
  approval?: SetupApproval | null
}) {
  const lang = read(language) ?? DEFAULT_LANGUAGE
  const now = read(clock)
  const name = state.project.name
  // Task #144: the consent asked while the setup of the base branch is not approved here.
  const asks = setup !== null && approval === null
  const asked = read(approvalAsked)
  const questionOpen = asks && setup?.kind === 'script' && asked !== null && asked.id === state.project.id && asked.where === 'card'
  if (!asks && verdict !== null && base.noTests === null && preparing === null && !verdict.awaiting && verdictReady(verdict)) {
    const fixed = lastFixedBad(verdict)
    const checked = fill(t.readinessCheckedAt, { when: whenCheckedText(lang, verdict.at, now) })
    const description = approval !== null ? `${checked} · ${fill(t.setupApprovedAt, { when: whenCheckedText(lang, approval.at, now) })}` : checked
    return (
      <Box border="success" radius="md" paddingX="sm" paddingY="xs">
        <Stack gap="xs">
          <Collapsible title={fill(t.readinessReady, { project: name })} description={description} defaultOpen={false}>
            <Stack gap="sm">
              <VerdictRows t={t} verdict={verdict} />
              <ReadinessButton t={t} state={state} again />
              <ReadinessNotes t={t} state={state} />
            </Stack>
          </Collapsible>
          {fixed !== null ? (
            <Text muted size="xs">
              {fill(t.readinessFixedBad, { number: fixed.number, when: whenCheckedText(lang, fixed.at, now) })}
            </Text>
          ) : null}
        </Stack>
      </Box>
    )
  }
  const empty = base.noTests === 'empty'
  // An empty project's first task is held only by a ✗ of this computer.
  const held = verdict === null ? [] : holding(verdict).filter((r) => !empty || r.source === 'computer')
  const red = held.length > 0 || base.noTests === 'code'
  return (
    <Box border={red ? 'danger' : true} radius="md" padding="sm">
      <Stack gap="sm">
        <Row gap="sm" align="center" justify="between" wrap>
          <Row gap="sm" align="center" wrap>
            <Text weight="semibold">{t.readinessTitle}</Text>
            <ProjectLabel t={t} name={name} />
          </Row>
          {verdict !== null ? (
            <Text muted size="xs">
              {fill(t.readinessCheckedBy, { time: stampText(verdict.at, now) })}
            </Text>
          ) : null}
        </Row>
        {base.noTests === 'code' ? <CheckRow mark="bad" name={t.readinessNoTests} reasons={[t.readinessNoTestsWhy]} /> : null}
        {empty ? (
          <CheckRow mark="warn" name={t.readinessEmpty} reasons={[base.only.length > 0 ? fill(t.readinessEmptyOnly, { files: base.only.join(', ') }) : t.readinessEmptyNoCode]} />
        ) : null}
        {verdict !== null ? <VerdictRows t={t} verdict={verdict} /> : null}
        {asks && setup !== null ? <ConsentRow t={t} setup={setup} /> : null}
        {held.length > 0 ? (
          <Text tone="danger" weight="medium">
            {fill(t.readinessHeld, { project: name })}
          </Text>
        ) : null}
        {questionOpen && setup?.kind === 'script' ? <SetupQuestion t={t} projectId={state.project.id} script={setup.text} /> : null}
        {empty ? (
          <Text muted size="sm">
            {t.readinessEmptyHint}
          </Text>
        ) : verdict === null ? (
          <Text muted size="sm">
            {base.noTests === 'code' ? t.readinessNoTestsHint : fill(t.readinessNone, { project: name })}
          </Text>
        ) : null}
        {asks && setup?.kind === 'script' && !questionOpen ? (
          <Row gap="sm" wrap>
            <Button variant="solid" tone="accent" icon="check" onPress={() => set(approvalAsked, { id: state.project.id, where: 'card' })}>
              {t.setupApproveButton}
            </Button>
            {empty ? (
              verdict !== null ? (
                <ReadinessButton t={t} state={state} again />
              ) : null
            ) : (
              <ReadinessAction t={t} state={state} verdict={verdict} preparing={preparing} again={verdict !== null && verdictReady(verdict)} />
            )}
          </Row>
        ) : empty ? (
          verdict !== null ? (
            <ReadinessButton t={t} state={state} again />
          ) : null
        ) : (
          <ReadinessAction t={t} state={state} verdict={verdict} preparing={preparing} again={asks && verdict !== null && verdictReady(verdict)} />
        )}
        <ReadinessNotes t={t} state={state} />
      </Stack>
    </Box>
  )
}

function Connected({ t, state }: { t: Texts; state: ProjectState }) {
  if (read(opened) !== null) return <TaskScreen t={t} state={state} />
  const answer = read(queue)
  const seen = read(baseline)[state.project.id] ?? null
  // «Готовность к работе ИИ» (task #125, task #132): the verdict of this project; the plugin takes the tasks of a project
  // of the plugin, so only there a ✗ and a missing command of the full tests hold them.
  // Task #144: the consent to the setup of the project here; after it a skip before it and `setupRunPolicy` hold nothing.
  const approval = approvalOf(read(approvalsStored), state.project.id)
  const verdict = withConsent(verdictsOf(read(readinessStored))[state.project.id] ?? null, approval)
  const view = answer?.queue ?? null
  const setup = state.status === 'plugin' && view?.projectId === state.project.id ? (view.setup ?? null) : null
  const baseView = view?.base ?? null
  const noTests: Hold['noTests'] = baseView === null || baseView.tests ? null : baseView.empty ? 'empty' : 'code'
  const held = state.status === 'plugin' ? holding(verdict).filter((r) => noTests !== 'empty' || r.source === 'computer') : []
  const hold: Hold = {
    held: held.length > 0,
    name: state.project.name,
    verdict,
    noTests: state.status === 'plugin' ? noTests : null,
    busy: view !== null && view.working.length + view.waiting.length > 0,
    consent: setup !== null && approval === null && !setup.prepared
  }
  const open = view === null ? null : [...view.working, ...view.waiting, ...view.queued].filter((task) => task.readiness === true).map((task) => task.number)
  const preparing = preparingTask(open, view?.readAt ?? null, verdict)
  let body
  if (answer === null) body = <Skeleton shape="text" lines={5} label={t.groupQueued} />
  else if (answer.queue === null)
    body = (
      <Callout tone="danger" title={t.queueFailed} icon="error">
        <Stack gap="sm">
          <Text>{answer.ok ? '' : queueErrorText(t, answer.error)}</Text>
          <Button variant="outline" icon="refresh" disabled={read(queueLoading)} onPress={() => loadQueue(state.project.id)}>
            {t.reload}
          </Button>
        </Stack>
      </Callout>
    )
  else
    body = (
      <Stack gap="sm">
        <QueueList t={t} view={answer.queue} seen={seen} hold={hold} />
        {answer.ok ? (
          <Text muted size="xs">
            {fill(t.queueReadAt, { time: clockText(answer.queue.readAt) })}
          </Text>
        ) : (
          <Text tone="warning" size="sm">
            {fill(t.queueStale, { time: clockText(answer.queue.readAt), detail: queueErrorText(t, answer.error) })}
          </Text>
        )}
      </Stack>
    )
  return (
    <Stack gap="md">
      <ReadinessCard t={t} state={state} verdict={verdict} base={{ noTests, only: baseView?.only ?? [] }} preparing={preparing} setup={setup} approval={approval} />
      <MoveOutcome t={t} state={state} />
      {state.status === 'kit' ? (
        <Callout tone="neutral" title={t.kitTitle} icon="info">
          <Stack gap="sm">
            <Text>{t.kitHint}</Text>
            {read(moveOutcome)?.answer.ok === false ? null : <MovePlanView t={t} state={state} />}
          </Stack>
        </Callout>
      ) : (
        <MovePending t={t} state={state} />
      )}
      {state.status === 'plugin' ? <RuleView t={t} state={state} /> : null}
      <Outcome t={t} />
      {answer?.queue?.unprepared && !answer.queue.enabled ? (
        <UnpreparedCard t={t} card={answer.queue.unprepared} name={state.project.name} projectId={state.project.id} />
      ) : null}
      {body}
      <Button variant="ghost" icon="settings" onPress={() => openSettings(state)}>
        {t.editSettings}
      </Button>
    </Stack>
  )
}

function Body({ t }: { t: Texts }) {
  const list = read(projects)
  const state = read(project)
  const form = read(values)
  const error = read(failure)
  if (error)
    return (
      <Callout tone="danger" title={t.loadFailed} icon="error">
        <Stack gap="sm">
          <Text>{fill(t.errRequest, { detail: error })}</Text>
          <Button variant="outline" icon="refresh" onPress={() => loadProjects()}>
            {t.reload}
          </Button>
        </Stack>
      </Callout>
    )
  if (list === null) return <Skeleton shape="text" lines={4} label="Agent Queue" />
  if (list.length === 0) return <EmptyState icon="layers" title={t.notConnected} description={t.notConnectedHint} />
  if (!state || !form) return <Skeleton shape="text" lines={6} label="Agent Queue" />
  if (state.status === 'none' || state.status === 'invalid' || read(editing)) return <Form t={t} state={state} form={form} />
  return <Connected t={t} state={state} />
}

/** The warning that the MCP server did not start on this computer, with its reason; none while it works. */
function McpWarnings({ status, t }: { status: McpStatus | null; t: Texts }) {
  if (status === null || typeof status !== 'object' || status.server?.state !== 'failed') return null
  return (
    <Callout tone="warning" icon="warning" title={t.serverFailed}>
      <Text>{status.server.reason ?? ''}</Text>
    </Callout>
  )
}

export default function Panel() {
  const now = read(language)
  if (now === null) return <Skeleton shape="text" lines={2} label="Agent Queue" />
  const t = texts(now)
  const list = read(projects)
  const id = read(picked)
  const state = read(project)
  const answer = read(queue)
  // The switch of a project of the plugin, once its queue is read: the kit takes the tasks of a project of the kit.
  const enabled = state?.status === 'plugin' && !read(editing) && answer?.queue ? answer.queue.enabled : null
  return (
    <Stack gap="md">
      <Row gap="sm" align="center" justify="between" wrap>
        <Row gap="sm" align="center" wrap>
          <Heading level={2}>Agent Queue</Heading>
          <Text muted size="xs">
            {fill(t.version, { version: VERSION })}
          </Text>
        </Row>
        {list && list.length > 0 ? (
          <Row gap="xs" align="center" wrap>
            {enabled !== null ? <Switch label={enabled ? t.queueEnabled : t.queueDisabled} checked={enabled} onChange={(on) => switchQueue(on)} /> : null}
            <Select
              label={t.project}
              labelHidden
              value={id ?? undefined}
              options={list.map((p) => ({ value: p.id, label: p.connected ? p.name : fill(t.notConnectedMark, { name: p.name }) }))}
              onChange={(v) => {
                set(picked, v)
                void loadProject(v)
              }}
            />
            <IconButton icon="refresh" label={t.reload} tooltip={t.reload} variant="ghost" size="sm" onPress={() => loadProjects()} />
          </Row>
        ) : null}
      </Row>
      <McpWarnings status={read(mcp)} t={t} />
      <Body t={t} />
    </Stack>
  )
}
