// The worker's side of the queue of a project (screen A2 of the picture): what the panel shows of a connected project,
// read from GitHub through gh by the same rules as `agent-queue list` of the kit, and the switch
// «Очередь включена» of this computer.
//
//   connection(sys, project)          whether a project is connected: its config, its repository and agent
//   readQueue(sys, input)             the queue of a repository now: the groups of screen A2, or why it was not read
//   groupQueue(issues, ...)           the groups of the open issues (pure: the tests give it issues as gh answers them)
//   stepOf(issue)                     the step of a task in progress, by the kit's 🤖 comments
//   stallNoteOf(issue)                why a task waits for its owner though its agent asks nothing (task #142)
//   depsOf(body)                      the dependency lines of an issue, read as the kit reads them
//   queueEnabled, setQueueEnabled     the switch «Очередь включена» of a project, in the plugin's storage on this computer
//   unpreparedOf, switchOffUnprepared the card «На этом компьютере проект не подготовить» (task #108) and its switch off
//   baseConfig(sys, project)          the config of the project's base branch on origin, after a fetch
//   baseState(sys, main, base)        whether the base branch names the command of the full tests, and whether it is an
//                                     empty project (task #132): what the panel shows and how tasks are taken
//   mayTakeNew(sys, storage, project) whether the plugin may take new tasks of a project, and the settings it takes them
//                                     with: the only way plugin/take.ts takes one — with the setup of orca.yaml of the
//                                     base branch (task #144), whose consent the tasks of a project never prepared here wait for
//   baseSetupOf(sys, main)            that setup, by the base branch as the last fetch left it: the panel's question shows it
//
// The queue: the open issues of the author gh is logged in as (`gh api user`), with any of the labels agent,
// agent:in-progress, agent:blocked; their author's comments that start with 🤖 tell the step and the times. «Ждёт тебя» —
// agent:blocked (it outweighs agent:in-progress); «В работе» — agent:in-progress; «Очередь» — the others, by the time of
// creation: «следующая» is the first one that can be taken (label agent, no open dependency), and a task whose
// dependency is open waits for it; «Влито сегодня» — the issues of the queue whose PR was merged today on this
// computer's clock (the PR's closing references, or its branch agent/issue-<N>).
import type { OrcaWorkerApi } from 'orca/worker'
import { CONFIG_PATH, configProblems, formOf, type Json } from './config.ts'
import { moveHolds, movedLately } from './move.ts'
import { AGENTS } from './project.ts'
import type { BaseView, ProjectRef, QueueError, QueueTask, StallKind, Step, UnpreparedView } from './protocol.ts'
import type { RunResult, Sys } from './sys.ts'
import { emptyProject, isReadinessTask } from './readiness.ts'
import { baseSetup, type BaseSetup } from './consent.ts'
import { stallOf } from './waiting.ts'

export const LABEL_QUEUED = 'agent'
export const LABEL_ACTIVE = 'agent:in-progress'
export const LABEL_BLOCKED = 'agent:blocked'

/** How many open issues gh lists, as ISSUE_LIMIT of the kit. */
export const ISSUE_LIMIT = 1000

/** An open issue as `gh issue list --json` gives it. */
export type GhIssue = {
  number: number
  title: string
  url: string
  createdAt: string
  author: { login: string } | null
  labels: { name: string }[]
  body: string | null
  comments: { author: { login: string } | null; body: string | null; createdAt: string }[]
}

/** A pull request merged lately, as `gh pr list --json` gives it. */
export type GhPull = {
  number: number
  mergedAt: string | null
  headRefName: string
  closingIssuesReferences: { number: number; repository?: { name: string; owner: { login: string } } | null }[] | null
}

/** An issue or pull request read by its number (GraphQL `issueOrPullRequest`); null when the number is neither. */
export type GhNode =
  | { __typename: 'Issue'; number: number; title?: string; url?: string; state: string; author?: { login: string } | null; labels?: { nodes: { name: string }[] } }
  | { __typename: 'PullRequest'; number: number; state: string }
  | null

export type Groups = { waiting: QueueTask[]; working: QueueTask[]; queued: QueueTask[]; merged: QueueTask[] }

const time = (iso: string | null | undefined): number => {
  const t = iso ? Date.parse(iso) : NaN
  return Number.isFinite(t) ? t : 0
}
const lastLine = (s: string): string =>
  s
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l.length > 0)
    .slice(-1)[0] ?? ''

// --- one issue -------------------------------------------------------------------------------------------------------

/** A line of a body as the kit reads it: the Markdown of emphasis, quotes, headings, lists and checkboxes dropped. */
function plainLine(line: string): string {
  return line
    .replace(/\r$/, '')
    .replace(/[*_`]/g, '')
    .replace(/^[\s>#]*/, '')
    .replace(/^([-+]|[0-9]+[.)])\s+/, '')
    .replace(/^\[[ xX]\]\s*/, '')
}

/** The issues a body depends on: «Зависит от #N» / «Depends on #N» lines, several numbers allowed (as the kit reads them). */
export function depsOf(body: string | null): number[] {
  const out = new Set<number>()
  for (const raw of (body ?? '').split('\n')) {
    const line = plainLine(raw)
    if (!/^(Зависит|зависит|Depends|depends) (от|on)([\s:#]|$)/.test(line)) continue
    for (const m of line.matchAll(/(?:#|\/issues\/)([0-9]+)/g)) out.add(Number(m[1]))
  }
  return [...out].sort((a, b) => a - b)
}

/** The comments of the issue's author that start with 🤖, oldest first. */
function ownComments(issue: GhIssue): { body: string; at: number }[] {
  const author = issue.author?.login
  return issue.comments
    .filter((c) => author !== undefined && c.author?.login === author && (c.body ?? '').startsWith('🤖'))
    .map((c) => ({ body: c.body ?? '', at: time(c.createdAt) }))
    .sort((a, b) => a.at - b.at)
}

/** The kit's 🤖 comments that move a task to a step of screen A3 (the comments of the skill agent-queue), and the
 *  plugin's own (plugin/take.ts, plugin/deliver.ts). */
const STEP_MARKS: readonly [RegExp, Step][] = [
  [/^🤖 (Взял в работу|Запускаю агента задачи|Запустил агента задачи|Перехват подтверждён)/, 'taken'],
  [/^🤖 (Агент задачи \S+ (принял|взял) задачу|План[\s:(]|Вернул задачу агенту|Попросил агента обновить ветку|Фоновая команда агента задачи шла|Фоновой команды агента задачи больше нет)/, 'code'],
  [/^🤖 (Реализовано|Полные тесты на )/, 'tests'],
  [/^🤖 Самопроверка/, 'merge']
]

/** The 🤖 comment of a computer that gave a task back to the queue, its workspace not prepared there (plugin/take.ts,
 *  unpreparedText): the computer it names. */
const RETURNED = /^🤖 На компьютере (\S+) проект не подготовить:/u

/** «вернулась с <computer>»: the computer the newest 🤖 comment of a task says gave it back; null for any other. */
export function returnedFrom(issue: GhIssue): string | null {
  return RETURNED.exec(ownComments(issue).at(-1)?.body ?? '')?.[1] ?? null
}

/** The step of a task in progress: the step of the newest comment that names one; «taken» when none does. */
export function stepOf(issue: GhIssue): Step {
  let step: Step = 'taken'
  for (const c of ownComments(issue)) {
    const mark = STEP_MARKS.find(([re]) => re.test(c.body))
    if (mark) step = mark[1]
  }
  return step
}

/** Since when a task is in progress: its newest «🤖 Взял в работу» (the claim), or null. */
export function claimedAt(issue: GhIssue): number | null {
  const claims = ownComments(issue).filter((c) => c.body.startsWith('🤖 Взял в работу'))
  return claims.length > 0 ? claims[claims.length - 1].at : null
}

/** Since when a task waits for its owner: its newest 🤖 comment (the block's), or null. */
export function lastNoteAt(issue: GhIssue): number | null {
  const own = ownComments(issue)
  return own.length > 0 ? own[own.length - 1].at : null
}

/** Why a task waits for its owner though its agent asks nothing (task #142), by its newest 🤖 comment; null otherwise. */
export function stallNoteOf(issue: GhIssue): StallKind | null {
  return stallOf(ownComments(issue).at(-1)?.body ?? null)
}

// --- the groups --------------------------------------------------------------------------------------------------------

/**
 * The groups of screen A2. `issues` — the open issues of the queue; `states` — «OPEN» or «CLOSED» of the other issues
 * and pull requests the dependencies name (a number missing from both is no issue of the repository); `merged` — the
 * tasks merged today.
 */
export function groupQueue(issues: GhIssue[], states: Record<number, string>, merged: QueueTask[]): Groups {
  const open = new Set(issues.map((i) => i.number))
  const task = (i: GhIssue): QueueTask => ({
    number: i.number,
    title: i.title,
    url: i.url,
    createdAt: time(i.createdAt),
    ...(isReadinessTask(i.labels) ? { readiness: true } : {})
  })
  const order = (a: QueueTask, b: QueueTask) => a.createdAt - b.createdAt || a.number - b.number
  const groups: Groups = { waiting: [], working: [], queued: [], merged: [...merged].sort((a, b) => (a.mergedAt ?? 0) - (b.mergedAt ?? 0)) }
  for (const issue of issues) {
    const labels = new Set(issue.labels.map((l) => l.name))
    if (labels.has(LABEL_BLOCKED)) {
      const stall = stallNoteOf(issue)
      groups.waiting.push({ ...task(issue), since: lastNoteAt(issue), ...(stall !== null ? { stall } : {}) })
    } else if (labels.has(LABEL_ACTIVE)) {
      groups.working.push({ ...task(issue), step: stepOf(issue), since: claimedAt(issue) })
    } else {
      const waits = depsOf(issue.body)
        .filter((d) => d !== issue.number)
        .flatMap((d) => (open.has(d) || states[d] === 'OPEN' ? [`#${d}`] : states[d] === undefined ? [`#${d}?`] : []))
      const from = returnedFrom(issue)
      groups.queued.push({ ...task(issue), waits, next: false, ...(from !== null ? { returnedFrom: from } : {}) })
    }
  }
  groups.waiting.sort(order)
  groups.working.sort(order)
  groups.queued.sort(order)
  const byNumber = new Map(issues.map((i) => [i.number, i]))
  const next = groups.queued.find(
    (t) => (t.waits ?? []).length === 0 && byNumber.get(t.number)?.labels.some((l) => l.name === LABEL_QUEUED)
  )
  if (next) next.next = true
  return groups
}

// --- reading GitHub ----------------------------------------------------------------------------------------------------

/** What a connected project needs to be read, from its config. */
export type Connection =
  | { status: 'none' }
  | { status: 'invalid'; problems: string[] }
  | { status: 'kit' | 'plugin'; repo: string; agent: string }

/** Whether a project is connected — its .agent-queue/config.json passes the kit's check — and what its config names. */
export async function connection(sys: Sys, project: ProjectRef): Promise<Connection> {
  const text = await sys.readText(`${project.path.replace(/[\\/]+$/, '')}/${CONFIG_PATH}`)
  if (text === null) return { status: 'none' }
  const problems = configProblems(text)
  if (problems.length > 0) return { status: 'invalid', problems }
  const value = JSON.parse(text) as Json
  const config = value as { repo?: unknown; plugin?: { queue?: unknown } }
  const id = formOf(value).values.agent
  const agent = AGENTS.find((a) => a.id === id)?.label ?? id
  return { status: config.plugin?.queue === 'plugin' ? 'plugin' : 'kit', repo: String(config.repo), agent }
}

/** The login gh works as (`gh api user`), or why there is none. */
export async function ghLogin(sys: Sys, cwd: string): Promise<{ login: string } | { error: QueueError }> {
  const r = await sys.run('gh', ['api', 'user', '--jq', '.login'], { cwd, timeoutMs: 30_000 })
  const login = r.stdout.trim()
  if (r.code === 0 && /^[A-Za-z0-9-]+(\[bot\])?$/.test(login)) return { login }
  return { error: await ghError(sys, cwd, r) }
}

/** Why a gh call failed: gh missing, not logged in, or the call itself (its last line). */
async function ghError(sys: Sys, cwd: string, r: RunResult): Promise<QueueError> {
  if (r.missing) return { code: 'gh-missing', detail: '' }
  const auth = await sys.run('gh', ['auth', 'status', '--hostname', 'github.com'], { cwd, timeoutMs: 30_000 })
  if (auth.missing) return { code: 'gh-missing', detail: '' }
  if (auth.code !== 0) return { code: 'gh-auth', detail: lastLine(auth.stderr || auth.stdout) }
  return { code: 'gh', detail: lastLine(r.stderr || r.stdout) || `exit ${r.code}` }
}

function parse<T>(text: string): T | undefined {
  try {
    return JSON.parse(text) as T
  } catch {
    return undefined
  }
}

/** Issues and pull requests of a repository by number, in one GraphQL query per hundred: their nodes (null: no such
 *  number), or an error. */
export async function nodes(sys: Sys, cwd: string, repo: string, numbers: number[]): Promise<{ nodes: Map<number, GhNode> } | { error: QueueError }> {
  const [owner, name] = repo.split('/')
  const out = new Map<number, GhNode>()
  for (let i = 0; i < numbers.length; i += 100) {
    const chunk = numbers.slice(i, i + 100)
    const fields =
      '__typename ... on Issue { number title url state author { login } labels(first: 20) { nodes { name } } } ... on PullRequest { number state }'
    const query = `query($owner: String!, $name: String!) { repository(owner: $owner, name: $name) { ${chunk
      .map((n) => `n${n}: issueOrPullRequest(number: ${n}) { ${fields} }`)
      .join(' ')} } }`
    const r = await sys.run('gh', ['api', 'graphql', '-f', `query=${query}`, '-f', `owner=${owner}`, '-f', `name=${name}`], { cwd, timeoutMs: 60_000 })
    // A number that is neither an issue nor a pull request is a NOT_FOUND error beside the data, and gh exits 1.
    const answer = parse<{ data?: { repository?: Record<string, GhNode> | null }; errors?: { type?: string }[] }>(r.stdout)
    const repository = answer?.data?.repository
    const foreign = (answer?.errors ?? []).some((e) => e.type !== 'NOT_FOUND')
    if (!repository || foreign || (r.code !== 0 && (answer?.errors ?? []).length === 0)) return { error: await ghError(sys, cwd, r) }
    for (const n of chunk) out.set(n, repository[`n${n}`] ?? null)
  }
  return { nodes: out }
}

/** Local midnight of the day of `now` (ms), on this computer's clock. */
export function startOfDay(now: number): number {
  const d = new Date(now)
  d.setHours(0, 0, 0, 0)
  return d.getTime()
}

/** The issue numbers a merged pull request closes: its closing references in the repository, and agent/issue-<N>. */
function closes(pull: GhPull, repo: string): number[] {
  const own = (pull.closingIssuesReferences ?? []).filter(
    (r) => !r.repository || `${r.repository.owner.login}/${r.repository.name}`.toLowerCase() === repo.toLowerCase()
  )
  const branch = /^agent\/issue-([0-9]+)$/.exec(pull.headRefName)
  return [...new Set([...own.map((r) => r.number), ...(branch ? [Number(branch[1])] : [])])]
}

/** A queue read: its groups, and the open issues and the states of the other numbers they were made of (plugin/take.ts
 *  takes the next task from them). */
export type QueueRead = { ok: true; groups: Groups; issues: GhIssue[]; states: Record<number, string> } | { ok: false; error: QueueError }

/**
 * The queue of a repository now: the open issues of the queue (one gh issue list, the search of `agent-queue list`),
 * the pull requests merged since this computer's midnight (gh pr list), and in one GraphQL query the dependencies that
 * are no open issue of the queue and the issues those pull requests close. Any gh failure is an error, never an empty
 * queue.
 */
export async function readQueue(sys: Sys, input: { main: string; repo: string; login: string; now: number }): Promise<QueueRead> {
  const { main, repo, login, now } = input
  const gh = (args: string[]) => sys.run('gh', args, { cwd: main, timeoutMs: 60_000 })
  const list = await gh([
    'issue', 'list', '--repo', repo, '--state', 'open', '--author', login, '--limit', String(ISSUE_LIMIT),
    '--search', `label:${LABEL_QUEUED},${LABEL_ACTIVE},${LABEL_BLOCKED}`,
    '--json', 'number,title,url,labels,createdAt,author,comments,body'
  ])
  const issues = list.code === 0 ? parse<GhIssue[]>(list.stdout) : undefined
  if (!Array.isArray(issues)) return { ok: false, error: await ghError(sys, main, list) }

  const midnight = startOfDay(now)
  const pulls = await gh([
    'pr', 'list', '--repo', repo, '--state', 'merged', '--limit', '100',
    '--search', `merged:>=${new Date(midnight).toISOString().slice(0, 10)}`,
    '--json', 'number,mergedAt,headRefName,closingIssuesReferences'
  ])
  const merged = pulls.code === 0 ? parse<GhPull[]>(pulls.stdout) : undefined
  if (!Array.isArray(merged)) return { ok: false, error: await ghError(sys, main, pulls) }

  const open = new Set(issues.map((i) => i.number))
  const mergedAt = new Map<number, number>()
  for (const pull of merged) {
    const at = time(pull.mergedAt)
    if (at < midnight) continue
    for (const n of closes(pull, repo)) if (!open.has(n)) mergedAt.set(n, Math.max(at, mergedAt.get(n) ?? 0))
  }
  const deps = issues.flatMap((i) => depsOf(i.body).filter((d) => d !== i.number && !open.has(d)))
  const wanted = [...new Set([...deps, ...mergedAt.keys()])].sort((a, b) => a - b)
  const read = wanted.length > 0 ? await nodes(sys, main, repo, wanted) : { nodes: new Map<number, GhNode>() }
  if ('error' in read) return { ok: false, error: read.error }

  const states: Record<number, string> = {}
  for (const [n, node] of read.nodes) if (node) states[n] = node.state === 'OPEN' ? 'OPEN' : 'CLOSED'
  const queueLabels = new Set([LABEL_QUEUED, LABEL_ACTIVE, LABEL_BLOCKED])
  const done: QueueTask[] = []
  for (const [n, at] of mergedAt) {
    const node = read.nodes.get(n)
    if (!node || node.__typename !== 'Issue' || node.state !== 'CLOSED' || node.author?.login !== login) continue
    if (!(node.labels?.nodes ?? []).some((l) => queueLabels.has(l.name))) continue
    done.push({ number: n, title: node.title ?? '', url: node.url ?? '', createdAt: 0, mergedAt: at, ...(isReadinessTask(node.labels?.nodes ?? []) ? { readiness: true } : {}) })
  }
  return { ok: true, groups: groupQueue(issues, states, done), issues, states }
}

// --- the switch «Очередь включена» ---------------------------------------------------------------------------------

type Store = Pick<OrcaWorkerApi['storage'], 'get' | 'set'>

/** The key of the switch of a project in the plugin's storage (this computer's). */
export const enabledKey = (projectId: string): string => `enabled:${projectId}`

/** The switch «Очередь включена» of a project: on until it is switched off on this computer. */
export async function queueEnabled(storage: Store, projectId: string): Promise<boolean> {
  return (await storage.get(enabledKey(projectId))) !== false
}

/** The switch of a project, as the owner sets it; switched on, it also takes the card «На этом компьютере проект не
 *  подготовить» away (task #108: only the owner switches the queue on again). */
export async function setQueueEnabled(storage: Store, projectId: string, enabled: boolean): Promise<void> {
  await storage.set(enabledKey(projectId), enabled)
  if (enabled && (await storage.get(unpreparedKey(projectId))) !== null) await storage.set(unpreparedKey(projectId), null)
}

/** The key of the card «На этом компьютере проект не подготовить» of a project (this computer's). */
export const unpreparedKey = (projectId: string): string => `unprepared:${projectId}`

/** The card of a project, while its queue is switched off for it; null otherwise. */
export async function unpreparedOf(storage: Store, projectId: string): Promise<UnpreparedView | null> {
  const card = (await storage.get(unpreparedKey(projectId))) as UnpreparedView | null
  if (card === null || typeof card !== 'object' || typeof card.number !== 'number' || (await queueEnabled(storage, projectId))) return null
  return card
}

/**
 * The setup of the first task of a project on this computer failed (task #108): the queue of the project is switched
 * off here, and the card says why. The plugin never switches it on again by itself.
 */
export async function switchOffUnprepared(storage: Store, projectId: string, card: UnpreparedView): Promise<void> {
  await storage.set(enabledKey(projectId), false)
  await storage.set(unpreparedKey(projectId), card)
}

/** The settings the plugin takes the tasks of a project with, from the config of its base branch on origin. */
export type TakeConfig = {
  repo: string
  base: string
  /** The id of the Orca agent that does the tasks (`plugin.agent`), and its name in the panel. */
  agent: string
  agentLabel: string
  /** Its model and effort (`plugin.model`, `plugin.effort`); null — the agent's own. */
  model: string | null
  effort: string | null
  /** «Задач одновременно» (`plugin.max_in_progress`); null — no limit. */
  maxInProgress: number | null
  /** The rule of the project's data (`data_rule`), for the agent's assignment. */
  dataRule: string
  /** The config of the base branch has no command of the full tests (task #132): `code` — the project has code, its
   *  ordinary tasks are not taken (only those labelled agent:readiness); `empty` — an empty project, whose tasks go one
   *  at a time and prepare it; null — the command is there. */
  noTests: 'code' | 'empty' | null
  /** The setup of orca.yaml of the base branch (task #144): `script` — there is one, and a project never prepared on this
   *  computer waits for the owner's consent to it; `none`; `unread` — git did not give orca.yaml. Absent: not read. */
  setup?: BaseSetup['kind']
}

/** What the plugin runs for a task of a project after its agent handed it in (plugin/deliver.ts), by the config of its
 *  base branch: the full tests (`tests.full`) and the steps after the merge (`after_merge`, as the kit checks them). */
export type DeliverConfig = { tests: string; afterMerge: AfterMergeStep[] }

/** A step of `after_merge`: commands to run, or a note; with its conditions. */
export type AfterMergeStep = { run?: string[]; note?: string; if_changed?: string[]; if_running?: string }

/** The config of a project's base branch on origin, read after `git fetch origin <base>`; or why it was not read. */
export type BaseConfig = ({ ok: true; plugin: boolean } & TakeConfig & DeliverConfig) | { ok: false; why: string }

const tail = (r: RunResult): string => lastLine(r.stderr || r.stdout) || `exit ${r.code}`

/**
 * The config of the project's base branch on origin: the base branch the main checkout's config names is fetched
 * (`git fetch origin <base>`), and `.agent-queue/config.json` of `origin/<base>` read and checked as the kit checks it.
 * Whether the plugin takes the project's tasks is decided by this file, never by a change of the main checkout that is
 * not on origin.
 */
export async function baseConfig(sys: Sys, project: ProjectRef): Promise<BaseConfig> {
  const main = project.path.replace(/[\\/]+$/, '')
  const local = await sys.readText(`${main}/${CONFIG_PATH}`)
  if (local === null) return { ok: false, why: 'no .agent-queue/config.json in the main checkout' }
  let base: string
  try {
    base = String((JSON.parse(local) as { base_branch?: unknown }).base_branch ?? '')
  } catch {
    return { ok: false, why: 'the config of the main checkout is no JSON' }
  }
  if (!/^[A-Za-z0-9._/-]+$/.test(base) || base.startsWith('-')) return { ok: false, why: `no base branch in the config (${base})` }
  const fetched = await sys.run('git', ['fetch', '--quiet', 'origin', base], { cwd: main, timeoutMs: 120_000 })
  if (fetched.code !== 0) return { ok: false, why: `git fetch origin ${base}: ${tail(fetched)}` }
  const shown = await sys.run('git', ['show', `origin/${base}:${CONFIG_PATH}`], { cwd: main, timeoutMs: 30_000 })
  if (shown.code !== 0) return { ok: false, why: `no ${CONFIG_PATH} on origin/${base}: ${tail(shown)}` }
  const problems = configProblems(shown.stdout)
  if (problems.length > 0) return { ok: false, why: `the config of origin/${base}: ${problems.join('; ')}` }
  const value = JSON.parse(shown.stdout) as Json
  const config = value as {
    repo?: unknown
    base_branch?: unknown
    data_rule?: unknown
    plugin?: { queue?: unknown }
    tests?: { full?: unknown }
    after_merge?: unknown
  }
  const form = formOf(value).values
  const tests = String(config.tests?.full ?? '')
  let noTests: TakeConfig['noTests'] = null
  if (tests.trim() === '') {
    const files = await baseFiles(sys, main, base)
    if (files === null) return { ok: false, why: `the files of origin/${base} were not listed` }
    noTests = emptyProject(files) ? 'empty' : 'code'
  }
  const setup = await baseSetup(sys, main, base)
  return {
    ok: true,
    plugin: config.plugin?.queue === 'plugin',
    repo: String(config.repo),
    base: String(config.base_branch),
    agent: form.agent,
    agentLabel: AGENTS.find((a) => a.id === form.agent)?.label ?? form.agent,
    model: form.model,
    effort: form.effort,
    maxInProgress: form.maxInProgress,
    dataRule: typeof config.data_rule === 'string' ? config.data_rule : '',
    noTests,
    setup: setup.kind,
    tests,
    afterMerge: Array.isArray(config.after_merge) ? (config.after_merge as AfterMergeStep[]) : []
  }
}

/** The files of origin/<base> as the last fetch left it (`git ls-tree`); null when git does not list them. */
async function baseFiles(sys: Sys, main: string, base: string): Promise<string[] | null> {
  const listed = await sys.run('git', ['ls-tree', '-r', '--name-only', '-z', `origin/${base}`], { cwd: main, timeoutMs: 30_000 })
  if (listed.code !== 0) return null
  return listed.stdout.split('\0').filter((f) => f !== '')
}

/** What of the top-level files and folders of an empty project the panel names: those not hidden, at most five. */
function shownEntries(files: readonly string[]): string[] {
  return [...new Set(files.map((f) => f.split('/')[0]))].filter((f) => f !== '' && !f.startsWith('.')).sort((a, b) => a.localeCompare(b))
}

/**
 * The base branch of a project for the panel and the reasons of its card (task #132), from origin/<base> as the last
 * fetch left it — `fetch` fetches it first: whether its config names the command of the full tests and, without it,
 * whether the branch is an empty project. Null when the config of the main checkout names no base branch, or origin has
 * no config there.
 */
export async function baseState(sys: Sys, main: string, fetch: boolean): Promise<BaseView | null> {
  const base = await localBase(sys, main)
  if (base === null) return null
  if (fetch) await sys.run('git', ['fetch', '--quiet', 'origin', base], { cwd: main, timeoutMs: 120_000 })
  const shown = await sys.run('git', ['show', `origin/${base}:${CONFIG_PATH}`], { cwd: main, timeoutMs: 30_000 })
  if (shown.code !== 0) return null
  if (testsOf(shown.stdout) !== '') return { tests: true, empty: false, only: [] }
  const files = await baseFiles(sys, main, base)
  if (files === null) return null
  const empty = emptyProject(files)
  return { tests: false, empty, only: empty ? shownEntries(files).slice(0, 5) : [] }
}

/** The base branch the config of the main checkout names; null when it names none (or none git takes). */
async function localBase(sys: Sys, main: string): Promise<string | null> {
  const local = await sys.readText(`${main}/${CONFIG_PATH}`)
  if (local === null) return null
  let base: string
  try {
    base = String((JSON.parse(local) as { base_branch?: unknown }).base_branch ?? '')
  } catch {
    return null
  }
  return /^[A-Za-z0-9._/-]+$/.test(base) && !base.startsWith('-') ? base : null
}

/** The setup of orca.yaml of the project's base branch as the last fetch left it (task #144: the consent of the card
 *  «Готовность к работе ИИ»); null when the config of the main checkout names no base branch. */
export async function baseSetupOf(sys: Sys, main: string): Promise<BaseSetup | null> {
  const base = await localBase(sys, main)
  return base === null ? null : baseSetup(sys, main, base)
}

/** The command of the full tests a config names (`tests.full`), trimmed; '' when it names none or is no JSON. */
export function testsOf(configText: string): string {
  try {
    const full = (JSON.parse(configText) as { tests?: { full?: unknown } } | null)?.tests?.full
    return typeof full === 'string' ? full.trim() : ''
  } catch {
    return ''
  }
}

/**
 * Whether the plugin may take new tasks of a project now, and the settings it takes them with; null when it may not.
 * Only a project connected by the plugin — its main checkout's config and the config of its base branch on origin
 * (after a fetch) both say `plugin.queue` «plugin»: a project of the kit has its tasks taken by the kit, whether its
 * automation is on on this computer or not —, only while its queue is switched on on this computer, and not while a
 * move of the project from the kit on this computer is unfinished, or a move was pushed less than two minutes ago
 * (plugin/move.ts, moveHolds and movedLately). The taking of a task (plugin/take.ts) goes through this check alone.
 */
export async function mayTakeNew(sys: Sys, storage: Store, project: ProjectRef, now: number = Date.now()): Promise<TakeConfig | null> {
  const connected = await connection(sys, project)
  if (connected.status !== 'plugin' || !(await queueEnabled(storage, project.id))) return null
  if (await moveHolds(storage, project.id, now)) return null
  const base = await baseConfig(sys, project)
  if (!base.ok || !base.plugin) return null
  if (await movedLately(sys, project.path, base.base, now)) return null
  const { ok: _ok, plugin: _plugin, tests: _tests, afterMerge: _afterMerge, ...config } = base
  return config
}
