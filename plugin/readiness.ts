// «Готовность к работе ИИ» (task #125, the owner's decision of 15.12.2026): the verdict of the last check of this
// computer and the projects of the queue, which the agent of «Проверить с агентом» saves through `queue.readiness` with
// `verdict` (plugin/readycheck.ts). The plugin itself checks nothing: it keeps the verdict in its storage on this
// computer (READINESS_KEY) with the time of the check — a new verdict replaces the one before —, the panel shows it at
// once (plugin/panel.tsx reads the key as an atom of the storage), and the verdict holds the tasks of a project here:
//
//   - a project with ✗ — a reason ✗ not fixed — takes no task on this computer but those labelled `agent:readiness`
//     (plugin/take.ts); ⚠ and ✓ hold nothing; a project the check did not cover works as before;
//   - each reason of a project has its kind (✗ or ⚠) and its source — «проект» or «компьютер» (a failure of this
//     computer, such as Docker not answering, is ✗ «· компьютер» in the row of each project it hinders); a ⚠ may be
//     «так задумано»;
//   - the merge of a task of the project labelled `agent:readiness` fixes its reasons ✗ of the source «проект» here
//     («исправлено задачей #N»), never those of the source «компьютер»: only a new check takes those away.
//
// Pure: no Node, so the panel imports it too. The texts of the standard «Рабочее место для ИИ» are here as well: the
// tool gives them to the agent of the check, and the rule of the queue (plugin/rule.ts) names them.

/** The key of the verdict in the plugin's storage (this computer's). */
export const READINESS_KEY = 'readiness'
/** The label of a task «Рабочее место для ИИ»: taken also in a project with ✗, and allowed to change
 *  `.agent-queue/task-rules.md` (and nothing else in `.agent-queue/`). */
export const LABEL_READINESS = 'agent:readiness'
/** The one file of `.agent-queue/` a branch of a task labelled `agent:readiness` may change. */
export const TASK_RULES = '.agent-queue/task-rules.md'
/** How long one reason may be, in characters (the limit is per reason). */
export const REASON_MAX = 200
/** The key of the last time this plugin saw Orca's line «Setup finished» in the terminal of an agent of a task of a
 *  project on this computer: the only ground of «подготовка прошла» the check is told. */
export const setupSeenKey = (projectId: string): string => `setup-seen:${projectId}`

export type Mark = 'ok' | 'warn' | 'bad'
export type ReasonSource = 'project' | 'computer'

/** A reason of a project's row: its kind and source; a ⚠ may be «так задумано»; a ✗ of the project fixed by the merge
 *  of a task `agent:readiness` keeps the task and the time. */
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

export type Verdict = { at: number; computer: Row; mcp: Row; projects: ProjectRow[] }

/** A project of the queue of this Orca, as the check covers it. */
export type QueueProject = { id: string; name: string; path: string }

/** The standard «Рабочее место для ИИ»: what a task «Рабочее место для ИИ» makes of a project (the picture of #125). */
export const STANDARD: readonly string[] = [
  'orca.yaml: setup готовит рабочее место, setupAgentStartupPolicy: wait-for-setup, archive убирает созданное при удалении рабочего места.',
  'У рабочего места свой .env, свои базы для тестов (или тесты идут в одноразовых контейнерах со своей базой) и свои зависимости — без ссылок на основную копию.',
  'MCP-серверы проекта, запущенные из рабочего места, смотрят в его код и его базу, а не в основную копию.',
  `${TASK_RULES}: команды тестов рабочего места и что в нём нельзя. Этот файл задаче с меткой ${LABEL_READINESS} менять можно, остальное в .agent-queue/ — нет.`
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

/** Every row ✓ or ⚠ «так задумано»: the card folds into one line. */
export function allReady(verdict: Verdict): boolean {
  return verdict.computer.mark === 'ok' && verdict.mcp.mark === 'ok' && verdict.projects.every(projectReady)
}

/** The reasons ✗ that hold the tasks of a project on this computer; empty when nothing holds them (✓, ⚠, a project the
 *  check did not cover, no check at all). */
export function holding(verdict: Verdict | null, projectId: string): Reason[] {
  const row = verdict?.projects.find((p) => p.projectId === projectId)
  return row ? row.reasons.filter((r) => active(r) && r.mark === 'bad') : []
}

/** Whether a task's labels hold `agent:readiness`. */
export const isReadinessTask = (labels: readonly (string | { name: string })[]): boolean =>
  labels.some((l) => (typeof l === 'string' ? l : l.name) === LABEL_READINESS)

// --- the verdict as stored ------------------------------------------------------------------------------------------

const isObject = (v: unknown): v is Record<string, unknown> => v !== null && typeof v === 'object' && !Array.isArray(v)
const isMark = (v: unknown): v is Mark => v === 'ok' || v === 'warn' || v === 'bad'

/** The stored verdict, or null when there is none or it is not one (the storage is the plugin's own, but a value of
 *  another version is not trusted). */
export function verdictOf(value: unknown): Verdict | null {
  if (!isObject(value) || typeof value.at !== 'number') return null
  const row = (v: unknown): Row | null =>
    isObject(v) && isMark(v.mark) && Array.isArray(v.reasons) && v.reasons.every((r) => typeof r === 'string') ? { mark: v.mark, reasons: v.reasons as string[] } : null
  const computer = row(value.computer)
  const mcp = row(value.mcp)
  if (!computer || !mcp || !Array.isArray(value.projects)) return null
  const projects: ProjectRow[] = []
  for (const p of value.projects) {
    if (!isObject(p) || typeof p.projectId !== 'string' || typeof p.name !== 'string' || typeof p.path !== 'string' || !Array.isArray(p.reasons)) return null
    const reasons: Reason[] = []
    for (const r of p.reasons) {
      if (!isObject(r) || (r.mark !== 'warn' && r.mark !== 'bad') || typeof r.text !== 'string' || (r.source !== 'project' && r.source !== 'computer')) return null
      reasons.push({
        mark: r.mark,
        text: r.text,
        source: r.source,
        ...(r.intended === true ? { intended: true } : {}),
        ...(typeof r.fixedBy === 'number' ? { fixedBy: r.fixedBy, fixedAt: typeof r.fixedAt === 'number' ? r.fixedAt : value.at } : {})
      })
    }
    projects.push({ projectId: p.projectId, name: p.name, path: p.path, reasons })
  }
  return { at: value.at, computer, mcp, projects }
}

/** The storage of the plugin, as far as the verdict needs it (the worker's and the panel's alike). */
export type Store = { get(key: string): Promise<unknown>; set(key: string, value: never): Promise<void> }

export async function readVerdict(store: Pick<Store, 'get'>): Promise<Verdict | null> {
  try {
    return verdictOf(await store.get(READINESS_KEY))
  } catch {
    return null
  }
}

/**
 * The merge of task #number of a project labelled `agent:readiness`, at `mergedAt`: the reasons ✗ of the source
 * «проект» of its row are fixed by it — not those of the source «компьютер», not a ⚠ —, when the merge came after the
 * check (a check made after a merge saw what it changed). Answers the new verdict, or null when nothing changed.
 */
export function fixedByMerge(verdict: Verdict, projectId: string, number: number, mergedAt: number): Verdict | null {
  if (mergedAt < verdict.at) return null
  let changed = false
  const projects = verdict.projects.map((row) => {
    if (row.projectId !== projectId) return row
    const reasons = row.reasons.map((r) => {
      if (r.mark !== 'bad' || r.source !== 'project' || !active(r)) return r
      changed = true
      return { ...r, fixedBy: number, fixedAt: mergedAt }
    })
    return { ...row, reasons }
  })
  return changed ? { ...verdict, projects } : null
}

/** Fixes the reasons of a merge in the stored verdict (fixedByMerge); answers whether it changed. */
export async function fixReadiness(store: Store, projectId: string, number: number, mergedAt: number): Promise<boolean> {
  const verdict = await readVerdict(store)
  if (verdict === null) return false
  const next = fixedByMerge(verdict, projectId, number, mergedAt)
  if (next === null) return false
  await store.set(READINESS_KEY, next as never)
  return true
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

/**
 * The verdict of the agent of the check, read as the plugin keeps it: the computer, the MCP servers and each project of
 * the queue — ✓, ⚠ or ✗ with one or more reasons (a ✓ project may have none), each at most REASON_MAX characters;
 * each reason of a project with its kind (✗ or ⚠), its source («проект» or «компьютер») and, for a ⚠, «так задумано»;
 * a project's mark agrees with its reasons (✗ while a reason ✗ is there). Every project of the queue has its row, and
 * only those. The problems, in Russian, when it is not one.
 */
export function parseVerdict(input: unknown, projects: readonly QueueProject[], at: number, platform: string): { verdict: Verdict } | { problems: string[] } {
  const problems: string[] = []
  if (!isObject(input)) return { problems: ['verdict: нужен объект с computer, mcp и projects'] }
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
  const rows: ProjectRow[] = []
  const seen = new Set<string>()
  if (!Array.isArray(input.projects)) problems.push('projects: нужен список — строка на каждый проект очереди')
  for (const [i, value] of (Array.isArray(input.projects) ? input.projects : []).entries()) {
    const where = `projects[${i}]`
    if (!isObject(value)) {
      problems.push(`${where}: нужен объект с project, mark и reasons`)
      continue
    }
    const named = typeof value.project === 'string' ? value.project.trim() : ''
    const byPath = projects.filter((p) => named !== '' && pathKey(p.path, platform) === pathKey(named, platform))
    const byName = projects.filter((p) => p.name === named)
    const project = byPath.length === 1 ? byPath[0] : byName.length === 1 ? byName[0] : null
    if (project === null) {
      problems.push(
        byName.length > 1
          ? `${where}.project: «${named}» — так названы несколько проектов очереди, укажите основную копию`
          : `${where}.project: «${named}» — не проект очереди этой Orca (основная копия или название из сведений плагина)`
      )
      continue
    }
    if (seen.has(project.id)) problems.push(`${where}.project: ${project.name} — вторая строка того же проекта`)
    seen.add(project.id)
    const mark = markOf(value.mark, `${where}.mark`)
    const reasons: Reason[] = []
    for (const [k, r] of (Array.isArray(value.reasons) ? value.reasons : []).entries()) {
      const at = `${where}.reasons[${k}]`
      if (!isObject(r)) {
        problems.push(`${at}: нужен объект с mark, text и source`)
        continue
      }
      const kind = typeof r.mark === 'string' ? SYMBOL_MARK[r.mark.trim()] : undefined
      if (kind !== 'warn' && kind !== 'bad') problems.push(`${at}.mark: у причины проекта вид «✗» или «⚠»`)
      const source = typeof r.source === 'string' ? SOURCE[r.source.trim()] : undefined
      if (!source) problems.push(`${at}.source: источник причины — «проект» или «компьютер»`)
      if (r.intended === true && kind !== 'warn') problems.push(`${at}.intended: «так задумано» бывает только у ⚠`)
      const text = reasonInput(r.text, `${at}.text`, problems)
      if ((kind === 'warn' || kind === 'bad') && source) reasons.push({ mark: kind, text, source, ...(r.intended === true ? { intended: true } : {}) })
    }
    const row: ProjectRow = { projectId: project.id, name: project.name, path: project.path, reasons }
    if (mark !== null && mark !== projectMark(row)) {
      const own = projectMark(row)
      problems.push(
        own === 'bad'
          ? `${where}.mark: строка проекта — ✗, пока у него есть причина ✗`
          : mark === 'ok'
            ? `${where}.mark: у ✓ нет причин ✗ и ⚠`
            : `${where}.mark: ${MARK_SYMBOL[mark]} — нужна хотя бы одна причина ${MARK_SYMBOL[mark]}`
      )
    }
    rows.push(row)
  }
  const missing = projects.filter((p) => !seen.has(p.id))
  if (Array.isArray(input.projects) && missing.length > 0) {
    problems.push(`projects: нет строк проектов очереди ${missing.map((p) => `${p.name} (${p.path})`).join(', ')} — строка на каждый проект`)
  }
  if (problems.length > 0) return { problems }
  // The rows in the order of the projects of the queue.
  const order = new Map(projects.map((p, i) => [p.id, i]))
  rows.sort((a, b) => (order.get(a.projectId) ?? 0) - (order.get(b.projectId) ?? 0))
  return { verdict: { at, computer, mcp, projects: rows } }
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
