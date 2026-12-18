// «Готовность к работе ИИ» (task #125, the owner's decision of 15.12.2026; one project per check since task #132, the
// owner's decision of 16.12.2026): the verdict of the last check of a project on this computer, which the agent of
// «🤖 Подготовить с ИИ» / «Проверить снова» saves through `queue.readiness` with `verdict` (plugin/readycheck.ts) —
// the rows «Компьютер» and «MCP-серверы» as far as that project needs them, and the row «Проект». The plugin itself
// checks nothing: it keeps each project's verdict in its storage on this computer (READINESS_KEY: a map by the id of the
// project) with the time of the check — a new check replaces the verdict of its project only —, the panel shows the
// verdict of the project picked in it at once (plugin/panel.tsx reads the key as an atom of the storage), and the
// verdict holds the tasks of its project here:
//
//   - a project with ✗ — a reason ✗ not fixed — takes no task on this computer but those labelled `agent:readiness`
//     (plugin/take.ts); ⚠ and ✓ hold nothing; a project not checked works as before;
//   - each reason of a project has its kind (✗ or ⚠) and its source — «проект» or «компьютер» (a failure of this
//     computer, such as Docker not answering, is ✗ «· компьютер» in the project's row); a ⚠ may be «так задумано»;
//   - the merge of a task of the project labelled `agent:readiness` (or of the first task of an empty project) fixes its
//     reasons of the source «проект» here — ✗ and ⚠, never a ⚠ «так задумано» («исправлено задачей #N») —, never
//     those of the source «компьютер» nor the rows «Компьютер» and «MCP-серверы»: only a new check of the project
//     takes those away.
//
// The verdict of versions 0.3.8–0.3.9 was one for the whole computer (`{at, computer, mcp, projects: [...]}`): read, it
// is split by project — each project its row, the rows «Компьютер» and «MCP-серверы» and the time of that check —,
// and the next write keeps the split.
//
// A verdict may carry two marks of the check's conversation: `awaiting` — the agent of the check showed the picture of
// the preparation and waits for the owner's «Утверждаю» (the panel says so, without a button), taken off by the enqueue
// of its task, by a verdict saved again, or once the agent's tab is closed; `preparing` — the task «Рабочее место для
// ИИ» it enqueued, which the card names until the queue no longer has it open.
//
// Pure: no Node, so the panel imports it too. The texts of the standard «Рабочее место для ИИ» are here as well: the
// tool gives them to the agent of the check, and the rule of the queue (plugin/rule.ts) names them.

/** The key of the verdicts in the plugin's storage (this computer's): `{ version: 2, projects: { <id>: … } }`. */
export const READINESS_KEY = 'readiness'
/** The label of a task «Рабочее место для ИИ»: taken also in a project with ✗ and in a project without the command of
 *  its full tests, and allowed to change `.agent-queue/task-rules.md` — and, while the config of the base branch has no
 *  command of the full tests, to write `tests.full` into `.agent-queue/config.json` (nothing else in `.agent-queue/`). */
export const LABEL_READINESS = 'agent:readiness'
/** The one file of `.agent-queue/` a branch of a task labelled `agent:readiness` may always change. */
export const TASK_RULES = '.agent-queue/task-rules.md'
/** How long one reason may be, in characters (the limit is per reason). */
export const REASON_MAX = 200
/** The key of the last event of the setup of a task of a project on this computer (SetupEvent): the only grounds of
 *  «подготовка прошла» and «Orca пропустила подготовку» the check is told. */
export const setupSeenKey = (projectId: string): string => `setup-seen:${projectId}`

/**
 * The last event of the setup of a project's task on this computer, kept under setupSeenKey — the newest one replaces
 * the one before (a setup passed after a skip wipes the skip out, and the other way round): `passed` — the plugin read
 * Orca's line «Setup finished» in the terminal of the task's agent; `skipped` — orca.yaml of the task's workspace asks
 * for a setup before the agent (`scripts.setup`, `setupAgentStartupPolicy: wait-for-setup`), yet the agent of the
 * task's first launch appeared and its terminal, read from the start of the launch, had no word of Orca on a setup
 * (task #138). A record of 0.3.8–0.3.11 has no `state`: it is a setup passed.
 */
export type SetupEvent = { state: 'passed' | 'skipped'; number: number; at: number }

/** The event a stored record of setupSeenKey holds; null when there is none (or not one). */
export function setupEventOf(value: unknown): SetupEvent | null {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) return null
  const v = value as { state?: unknown; number?: unknown; at?: unknown }
  if (typeof v.number !== 'number' || typeof v.at !== 'number') return null
  return { state: v.state === 'skipped' ? 'skipped' : 'passed', number: v.number, at: v.at }
}

export type Mark = 'ok' | 'warn' | 'bad'
export type ReasonSource = 'project' | 'computer'

/** A reason of a project's row: its kind and source; a ⚠ may be «так задумано»; a reason of the project fixed by the
 *  merge of a task `agent:readiness` keeps the task and the time. */
export type Reason = {
  mark: 'warn' | 'bad'
  text: string
  source: ReasonSource
  intended?: boolean
  fixedBy?: number
  fixedAt?: number
}

/** The row «Компьютер» or «MCP-серверы»: its mark and one or more reasons. */
export type Row = { mark: Mark; reasons: string[] }

export type ProjectRow = { projectId: string; name: string; path: string; reasons: Reason[] }

/** The agent of the check waits for the owner's «Утверждаю» on the picture it published: its terminal in the workspace
 *  of the main checkout (null when the plugin did not start it) and since when. */
export type Awaiting = { terminalId: string | null; workspaceId: string | null; since: number }

/** The verdict of the last check of one project on this computer. */
export type Verdict = {
  at: number
  computer: Row
  mcp: Row
  /** The row «Проект». */
  project: ProjectRow
  awaiting?: Awaiting
  /** The task «Рабочее место для ИИ» the check enqueued, and when. */
  preparing?: { number: number; at: number }
}

/** How long the task the check enqueued (`preparing`) stays named though the queue read does not list it yet: GitHub
 *  may give a list without an issue made a moment before. */
export const PREPARING_SETTLE_MS = 3 * 60_000

/** The verdicts of this computer, by the id of the project. */
export type Verdicts = Record<string, Verdict>

/** A project of the queue of this Orca, as the check covers it. */
export type QueueProject = { id: string; name: string; path: string }

/** The standard «Рабочее место для ИИ»: what a task «Рабочее место для ИИ» makes of a project (the pictures of #125 and
 *  #132). */
export const STANDARD: readonly string[] = [
  'Полные тесты проекта и их команда в tests.full .agent-queue/config.json — если их нет: без полного прогона задачи не вливаются.',
  'orca.yaml: setup готовит рабочее место, setupAgentStartupPolicy: wait-for-setup, archive убирает созданное при удалении рабочего места.',
  'У рабочего места свой .env, свои базы для тестов (или тесты идут в одноразовых контейнерах со своей базой) и свои зависимости — без ссылок на основную копию.',
  'MCP-серверы проекта, запущенные из рабочего места, смотрят в его код и его базу, а не в основную копию.',
  'CLAUDE.md и AGENTS.md: что это за проект, как его собрать и проверить.',
  `${TASK_RULES}: команды тестов рабочего места и что в нём нельзя. Этот файл задаче с меткой ${LABEL_READINESS} менять можно, а пока в конфиге базовой ветки нет команды полных тестов — и вписать tests.full в .agent-queue/config.json; остальное в .agent-queue/ — нет.`
]

export const MARK_SYMBOL: Record<Mark, string> = { ok: '✓', warn: '⚠', bad: '✗' }

const active = (r: Reason): boolean => r.fixedBy === undefined

/** The mark of a project's row: ✗ while a reason ✗ is not fixed, else ⚠ while a reason ⚠ is, else ✓. */
export function projectMark(row: ProjectRow): Mark {
  if (row.reasons.some((r) => active(r) && r.mark === 'bad')) return 'bad'
  if (row.reasons.some((r) => active(r) && r.mark === 'warn')) return 'warn'
  return 'ok'
}

/** A project ready for the work of AI: ✓, or ⚠ only «так задумано». */
export function projectReady(row: ProjectRow): boolean {
  const mark = projectMark(row)
  return mark === 'ok' || (mark === 'warn' && row.reasons.every((r) => !active(r) || r.mark !== 'warn' || r.intended === true))
}

/** Every row of a project's verdict ✓, or ⚠ «так задумано» in its row «Проект»: the card folds into one line. */
export function verdictReady(verdict: Verdict): boolean {
  return verdict.computer.mark === 'ok' && verdict.mcp.mark === 'ok' && projectReady(verdict.project)
}

/** The reasons ✗ that hold the tasks of a project on this computer, by its verdict; empty when nothing holds them (✓,
 *  ⚠, a project not checked). */
export function holding(verdict: Verdict | null | undefined): Reason[] {
  return verdict ? verdict.project.reasons.filter((r) => active(r) && r.mark === 'bad') : []
}

/** Whether the merge of task #number fixed a reason ✗ of the project: only then the card and the merged task say
 *  «✗ снят». */
export function fixedBad(verdict: Verdict | null | undefined, number: number): boolean {
  return verdict?.project.reasons.some((r) => r.fixedBy === number && r.mark === 'bad') ?? false
}

/** The task whose merge fixed a reason ✗ of the project last, and when; null when none did. */
export function lastFixedBad(verdict: Verdict | null | undefined): { number: number; at: number } | null {
  let last: { number: number; at: number } | null = null
  for (const r of verdict?.project.reasons ?? []) {
    if (r.mark !== 'bad' || r.fixedBy === undefined) continue
    const at = r.fixedAt ?? 0
    if (last === null || at > last.at) last = { number: r.fixedBy, at }
  }
  return last
}

/**
 * The task «Рабочее место для ИИ» that prepares a project now, which the card names instead of its button: the first
 * open task agent:readiness of the queue read (`open`, null when it was not read), or — the queue read before it was
 * listed — the one the check enqueued (`verdict.preparing`).
 */
export function preparingTask(open: readonly number[] | null, readAt: number | null, verdict: Verdict | null | undefined): number | null {
  if (open !== null && open.length > 0) return [...open].sort((a, b) => a - b)[0]
  const p = verdict?.preparing
  if (p && (open === null || readAt === null || readAt < p.at + PREPARING_SETTLE_MS)) return p.number
  return null
}

/** Whether a task's labels hold `agent:readiness`. */
export const isReadinessTask = (labels: readonly (string | { name: string })[]): boolean =>
  labels.some((l) => (typeof l === 'string' ? l : l.name) === LABEL_READINESS)

// --- the verdicts as stored -------------------------------------------------------------------------------------------

const isObject = (v: unknown): v is Record<string, unknown> => v !== null && typeof v === 'object' && !Array.isArray(v)
const isMark = (v: unknown): v is Mark => v === 'ok' || v === 'warn' || v === 'bad'

function rowOf(v: unknown): Row | null {
  return isObject(v) && isMark(v.mark) && Array.isArray(v.reasons) && v.reasons.every((r) => typeof r === 'string') ? { mark: v.mark, reasons: v.reasons as string[] } : null
}

function projectRowOf(p: unknown, at: number): ProjectRow | null {
  if (!isObject(p) || typeof p.projectId !== 'string' || typeof p.name !== 'string' || typeof p.path !== 'string' || !Array.isArray(p.reasons)) return null
  const reasons: Reason[] = []
  for (const r of p.reasons) {
    if (!isObject(r) || (r.mark !== 'warn' && r.mark !== 'bad') || typeof r.text !== 'string' || (r.source !== 'project' && r.source !== 'computer')) return null
    reasons.push({
      mark: r.mark,
      text: r.text,
      source: r.source,
      ...(r.intended === true ? { intended: true } : {}),
      ...(typeof r.fixedBy === 'number' ? { fixedBy: r.fixedBy, fixedAt: typeof r.fixedAt === 'number' ? r.fixedAt : at } : {})
    })
  }
  return { projectId: p.projectId, name: p.name, path: p.path, reasons }
}

/** One project's stored verdict, or null when it is not one (the storage is the plugin's own, but a value of another
 *  version is not trusted). */
export function verdictOf(value: unknown): Verdict | null {
  if (!isObject(value) || typeof value.at !== 'number') return null
  const computer = rowOf(value.computer)
  const mcp = rowOf(value.mcp)
  const project = projectRowOf(value.project, value.at)
  if (!computer || !mcp || !project) return null
  const awaiting = isObject(value.awaiting) && typeof value.awaiting.since === 'number' ? value.awaiting : null
  const preparing = isObject(value.preparing) && typeof value.preparing.number === 'number' && typeof value.preparing.at === 'number' ? value.preparing : null
  return {
    at: value.at,
    computer,
    mcp,
    project,
    ...(awaiting
      ? {
          awaiting: {
            terminalId: typeof awaiting.terminalId === 'string' ? awaiting.terminalId : null,
            workspaceId: typeof awaiting.workspaceId === 'string' ? awaiting.workspaceId : null,
            since: awaiting.since as number
          }
        }
      : {}),
    ...(preparing ? { preparing: { number: preparing.number as number, at: preparing.at as number } } : {})
  }
}

/**
 * The verdicts the storage holds, by project: the map of this version, or the one verdict of the whole computer of
 * 0.3.8–0.3.9 split by project — each its row, «Компьютер», «MCP-серверы» and the time of that check. Anything else is
 * no verdict; a project's entry that is not one is left out.
 */
export function verdictsOf(value: unknown): Verdicts {
  if (!isObject(value)) return {}
  if (value.version === 2 && isObject(value.projects)) {
    const out: Verdicts = {}
    for (const [id, v] of Object.entries(value.projects)) {
      const verdict = verdictOf(v)
      if (verdict && verdict.project.projectId === id) out[id] = verdict
    }
    return out
  }
  // The verdict of 0.3.8–0.3.9: one for the computer and every project of the queue.
  if (typeof value.at !== 'number' || !Array.isArray(value.projects)) return {}
  const computer = rowOf(value.computer)
  const mcp = rowOf(value.mcp)
  if (!computer || !mcp) return {}
  const out: Verdicts = {}
  for (const p of value.projects) {
    const row = projectRowOf(p, value.at)
    if (row === null) return {}
    out[row.projectId] = { at: value.at, computer: { ...computer, reasons: [...computer.reasons] }, mcp: { ...mcp, reasons: [...mcp.reasons] }, project: row }
  }
  return out
}

/** Whether the stored value is the verdict of 0.3.8–0.3.9, which the next write splits. */
export const isOldVerdict = (value: unknown): boolean => isObject(value) && value.version !== 2 && Array.isArray(value.projects)

/** The value the storage keeps for the verdicts. */
export const storedVerdicts = (verdicts: Verdicts): { version: 2; projects: Verdicts } => ({ version: 2, projects: verdicts })

/** The storage of the plugin, as far as the verdicts need it (the worker's and the panel's alike). */
export type Store = { get(key: string): Promise<unknown>; set(key: string, value: never): Promise<void> }

export async function readVerdicts(store: Pick<Store, 'get'>): Promise<Verdicts> {
  try {
    return verdictsOf(await store.get(READINESS_KEY))
  } catch {
    return {}
  }
}

/** The verdict of one project on this computer; null when it was not checked here. */
export async function readVerdict(store: Pick<Store, 'get'>, projectId: string): Promise<Verdict | null> {
  return (await readVerdicts(store))[projectId] ?? null
}

/** The writes of the verdicts, one after another for each store: two checks, a merge and a check, never lose a write. */
const writes = new WeakMap<object, Promise<unknown>>()

/**
 * Changes the verdicts of this computer: `change` gets them as they are now (the old verdict split) and answers the new
 * ones, or null for no change. Writes go one after another per store. Answers whether it wrote.
 */
export function updateVerdicts(store: Store, change: (verdicts: Verdicts) => Verdicts | null): Promise<boolean> {
  const before = writes.get(store) ?? Promise.resolve()
  const run = async (): Promise<boolean> => {
    const value = await store.get(READINESS_KEY)
    const next = change(verdictsOf(value))
    if (next === null) {
      if (!isOldVerdict(value)) return false
      // Nothing changed, but the old verdict of the computer is kept split from now on.
      await store.set(READINESS_KEY, storedVerdicts(verdictsOf(value)) as never)
      return false
    }
    await store.set(READINESS_KEY, storedVerdicts(next) as never)
    return true
  }
  const next = before.then(run, run)
  writes.set(
    store,
    next.catch(() => undefined)
  )
  return next
}

/** Changes the verdict of one project (null: none); answers whether it wrote. */
export function updateVerdict(store: Store, projectId: string, change: (verdict: Verdict | null) => Verdict | null | undefined): Promise<boolean> {
  return updateVerdicts(store, (all) => {
    const next = change(all[projectId] ?? null)
    if (next === undefined) return null
    const out = { ...all }
    if (next === null) delete out[projectId]
    else out[projectId] = next
    return out
  })
}

/**
 * The merge of task #number of the project labelled `agent:readiness` (or the first task of an empty project), at
 * `mergedAt`: the reasons of the source «проект» of its verdict are fixed by it — ✗ and ⚠, not a ⚠ «так задумано», not
 * those of the source «компьютер», not the rows «Компьютер» and «MCP-серверы» —, when the merge came after the check
 * (a check made after a merge saw what it changed). Answers the new verdict, or null when nothing changed.
 */
export function fixedByMerge(verdict: Verdict, number: number, mergedAt: number): Verdict | null {
  if (mergedAt < verdict.at) return null
  let changed = false
  const reasons = verdict.project.reasons.map((r) => {
    if (r.source !== 'project' || !active(r) || r.intended === true) return r
    changed = true
    return { ...r, fixedBy: number, fixedAt: mergedAt }
  })
  return changed ? { ...verdict, project: { ...verdict.project, reasons } } : null
}

/** Fixes the reasons of a merge in the stored verdict of the project (fixedByMerge); answers whether it changed. */
export function fixReadiness(store: Store, projectId: string, number: number, mergedAt: number): Promise<boolean> {
  return updateVerdict(store, projectId, (verdict) => (verdict === null ? undefined : (fixedByMerge(verdict, number, mergedAt) ?? undefined)))
}

/** The task «Рабочее место для ИИ» of the check was enqueued: its number is kept, the mark of the wait for «Утверждаю»
 *  taken off. Nothing when the project has no verdict here. */
export function preparingBy(store: Store, projectId: string, number: number, at: number): Promise<boolean> {
  return updateVerdict(store, projectId, (verdict) => {
    if (verdict === null) return undefined
    const { awaiting: _awaiting, ...rest } = verdict
    return { ...rest, preparing: { number, at } }
  })
}

// --- the verdict the agent hands in (`queue.readiness` with `verdict`) --------------------------------------------------

const SYMBOL_MARK: Record<string, Mark> = { '✓': 'ok', '⚠': 'warn', '✗': 'bad', ok: 'ok', warn: 'warn', bad: 'bad' }
const SOURCE: Record<string, ReasonSource> = { проект: 'project', компьютер: 'computer', project: 'project', computer: 'computer' }

/** A path as one comparable string: forward slashes, no final one, lower case on Windows and macOS. */
export function pathKey(path: string, platform: string): string {
  const p = path.replace(/\\/g, '/').replace(/\/+$/, '')
  return platform === 'win32' || platform === 'darwin' ? p.toLowerCase() : p
}

/** What a reason may not hold: a value of .env, a token or a key, an e-mail address, a phone number. The check never
 *  writes data of a project or of this computer's secrets into the verdict. */
const DATA: readonly [RegExp, string][] = [
  [/\b[A-Z][A-Z0-9_]{2,}\s*=\s*\S/, 'значение переменной (.env)'],
  [/\b(gh[pousr]_[A-Za-z0-9]{10,}|github_pat_[A-Za-z0-9_]{10,}|sk-[A-Za-z0-9_-]{10,}|xox[abprs]-[A-Za-z0-9-]{6,}|AKIA[0-9A-Z]{12,})/, 'токен или ключ'],
  [/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/, 'адрес почты'],
  [/(\+\d[\d\s()-]{8,}\d|\d{10,})/, 'номер телефона или длинный номер']
]

/** One reason as the verdict keeps it: one line, spaces folded; a problem when it is empty, too long or holds data. */
function reasonInput(value: unknown, where: string, problems: string[]): string {
  if (typeof value !== 'string' || value.trim() === '') {
    problems.push(`${where}: нужна причина — текст`)
    return ''
  }
  const text = value.replace(/\s+/g, ' ').trim()
  const length = [...text].length
  if (length > REASON_MAX) problems.push(`${where}: причина длиннее ${REASON_MAX} знаков (${length}) — сократите её или разбейте на несколько причин`)
  for (const [re, what] of DATA) {
    if (re.test(text)) problems.push(`${where}: в причине ${what} — в итог не пишутся значения .env и данные проектов, опишите случай общими словами`)
  }
  return text
}

/** Whether `named` (a main checkout or a name) names the project. */
function names(named: string, project: QueueProject, platform: string): boolean {
  return pathKey(project.path, platform) === pathKey(named, platform) || project.name === named
}

/**
 * The verdict of the agent of the check of one project, read as the plugin keeps it: «Компьютер» and «MCP-серверы» —
 * ✓, ⚠ or ✗ with one or more reasons —, and the row «Проект» (`project`) — ✓, ⚠ or ✗ with its reasons (✓ may have
 * none), each reason with its kind (✗ or ⚠), its source («проект» or «компьютер») and, for a ⚠, «так задумано»; every
 * reason at most REASON_MAX characters, without data; the row's mark agrees with its reasons (✗ while a reason ✗ is
 * there). The verdict is of `project` only: a row of another project — `project.project` naming it, or a list
 * `projects` of the verdict of 0.3.8–0.3.9 — is refused with the reason. The problems, in Russian, when it is not one.
 */
export function parseVerdict(input: unknown, project: QueueProject, at: number, platform: string): { verdict: Verdict } | { problems: string[] } {
  const problems: string[] = []
  if (!isObject(input)) return { problems: ['verdict: нужен объект с computer, mcp и project'] }
  const markOf = (value: unknown, where: string): Mark | null => {
    const mark = typeof value === 'string' ? SYMBOL_MARK[value.trim()] : undefined
    if (!mark) problems.push(`${where}: отметка — «✓», «⚠» или «✗»`)
    return mark ?? null
  }
  const row = (value: unknown, where: string): Row => {
    if (!isObject(value)) {
      problems.push(`${where}: нужен объект с mark и reasons`)
      return { mark: 'ok', reasons: [] }
    }
    const mark = markOf(value.mark, `${where}.mark`) ?? 'ok'
    const list = Array.isArray(value.reasons) ? value.reasons : []
    if (list.length === 0) problems.push(`${where}.reasons: одна или несколько причин`)
    return { mark, reasons: list.map((r, i) => reasonInput(r, `${where}.reasons[${i}]`, problems)) }
  }
  const computer = row(input.computer, 'computer')
  const mcp = row(input.mcp, 'mcp')
  // A list of the rows of the projects of the queue (the verdict of 0.3.8–0.3.9): a check is of one project now.
  if (input.projects !== undefined) {
    const others = (Array.isArray(input.projects) ? input.projects : [])
      .map((p) => (isObject(p) && typeof p.project === 'string' ? p.project.trim() : ''))
      .filter((named) => named !== '' && !names(named, project, platform))
    problems.push(
      others.length > 0
        ? `projects: строки других проектов (${others.join(', ')}) — проверка только проекта ${project.name}: строки других проектов в итог не пишутся`
        : `projects: итог — только проекта ${project.name}: его строка — project, а не список projects`
    )
  }
  const value = input.project
  const reasons: Reason[] = []
  let mark: Mark | null = null
  if (!isObject(value)) problems.push('project: нужен объект с mark и reasons — строка «Проект»')
  else {
    const named = typeof value.project === 'string' ? value.project.trim() : ''
    if (named !== '' && !names(named, project, platform)) {
      problems.push(`project.project: «${named}» — строка другого проекта: проверка только проекта ${project.name} (${project.path}), строки других проектов в итог не пишутся`)
    }
    mark = markOf(value.mark, 'project.mark')
    for (const [k, r] of (Array.isArray(value.reasons) ? value.reasons : []).entries()) {
      const where = `project.reasons[${k}]`
      if (!isObject(r)) {
        problems.push(`${where}: нужен объект с mark, text и source`)
        continue
      }
      const kind = typeof r.mark === 'string' ? SYMBOL_MARK[r.mark.trim()] : undefined
      if (kind !== 'warn' && kind !== 'bad') problems.push(`${where}.mark: у причины проекта вид «✗» или «⚠»`)
      const source = typeof r.source === 'string' ? SOURCE[r.source.trim()] : undefined
      if (!source) problems.push(`${where}.source: источник причины — «проект» или «компьютер»`)
      if (r.intended === true && kind !== 'warn') problems.push(`${where}.intended: «так задумано» бывает только у ⚠`)
      const text = reasonInput(r.text, `${where}.text`, problems)
      if ((kind === 'warn' || kind === 'bad') && source) reasons.push({ mark: kind, text, source, ...(r.intended === true ? { intended: true } : {}) })
    }
  }
  const projectRow: ProjectRow = { projectId: project.id, name: project.name, path: project.path, reasons }
  if (mark !== null && mark !== projectMark(projectRow)) {
    const own = projectMark(projectRow)
    problems.push(
      own === 'bad'
        ? 'project.mark: строка «Проект» — ✗, пока у неё есть причина ✗'
        : mark === 'ok'
          ? 'project.mark: у ✓ нет причин ✗ и ⚠'
          : `project.mark: ${MARK_SYMBOL[mark]} — нужна хотя бы одна причина ${MARK_SYMBOL[mark]}`
    )
  }
  if (problems.length > 0) return { problems }
  return { verdict: { at, computer, mcp, project: projectRow } }
}

/** «15.12.2026 14:32» on this computer's clock. */
export function whenText(at: number): string {
  const d = new Date(at)
  const two = (n: number) => String(n).padStart(2, '0')
  return `${two(d.getDate())}.${two(d.getMonth() + 1)}.${d.getFullYear()} ${two(d.getHours())}:${two(d.getMinutes())}`
}

/** A reason of a project's row as text for an agent: its kind, «так задумано», the source «компьютер», «исправлено
 *  задачей #N» once a merge fixed it. */
export function reasonText(r: Reason): string {
  const fixed = r.fixedBy !== undefined ? ` — исправлено задачей #${r.fixedBy}` : ''
  if (r.intended) return `⚠ так задумано: ${r.text}${fixed}`
  return `${MARK_SYMBOL[r.mark]} ${r.text}${r.source === 'computer' ? ' · компьютер' : ''}${fixed}`
}

/** A project's row as one line: its mark and its reasons. */
export function rowText(row: ProjectRow): string {
  const mark = projectMark(row)
  return row.reasons.length === 0 ? MARK_SYMBOL[mark] : `${MARK_SYMBOL[mark]} — ${row.reasons.map(reasonText).join('; ')}`
}

/** A whole verdict as lines for an agent: «Компьютер», «MCP-серверы», «Проект». */
export function verdictLines(verdict: Verdict): string[] {
  return [
    `Компьютер ${MARK_SYMBOL[verdict.computer.mark]} — ${verdict.computer.reasons.join('; ')}`,
    `MCP-серверы ${MARK_SYMBOL[verdict.mcp.mark]} — ${verdict.mcp.reasons.join('; ')}`,
    `Проект ${rowText(verdict.project)}`
  ]
}

// --- an empty project -------------------------------------------------------------------------------------------------

/** The files of a project that are no code: README, LICENSE and the like at the top, the settings of git, GitHub,
 *  Orca, the queue and the agents, and docs/. A base branch with only these is an empty project (task #132). */
const NOT_CODE: readonly RegExp[] = [
  /^(readme|licen[cs]e|copying|notice|changelog|contributing|code_of_conduct|security|authors)([._-][^/]*)?$/i,
  /^\.(gitignore|gitattributes|gitmodules|editorconfig|mailmap)$/,
  /^(\.github|docs|\.agent-queue)\//,
  /^(orca\.yaml|CLAUDE\.md|AGENTS\.md)$/
]

/** Whether a path of the base branch is code (anything but NOT_CODE). */
export const isCode = (path: string): boolean => !NOT_CODE.some((re) => re.test(path))

/** Whether the files of a base branch make an empty project: none of them is code. */
export const emptyProject = (files: readonly string[]): boolean => files.every((f) => !isCode(f))

/** The top-level entries of the files of a base branch, for «в нём пока только README, LICENSE»: each once, sorted. */
export function topEntries(files: readonly string[]): string[] {
  return [...new Set(files.map((f) => f.split('/')[0]).filter((f) => f !== ''))].sort((a, b) => a.localeCompare(b))
}
