// The plugin takes the tasks of a project itself (task 4 of the set, screen A3 of the picture, steps 1–3): instead of the
// Orca automation and the Claude coordinator of the bash kit, the worker takes the next task of a project of the plugin,
// makes an Orca workspace for it with the project's agent and follows that agent through Orca's events.
//
//   candidates(issues, states, now)  the tasks that may be taken, in the kit's order: the issue number
//   readIssue(sys, …)                the thread of an issue now: labels, comments with their ids, when it was last freed
//   ownership(thread)                who leads a task by its thread, as `agent-queue owner` of the kit reads it
//   claimIssue(sys, …)               the claim, in the kit's format and atomic between the plugins of several computers
//   checkPicture(fetch, …)           the approved picture in force is there: its link opens it and has not expired
//   assignment(…)                    the agent's assignment: the task, its points, its picture, what to hand in
//   Runs                             the tasks this computer runs, kept in the plugin's storage: the round of a
//                                    project, the agent's events, «Остановить», the view of screen A3
//
// Which tasks: the open issues of the author gh is logged in as, with the label agent and without agent:in-progress and
// agent:blocked, whose dependencies («Зависит от #N») are closed issues or pull requests of the repository (an open one
// or a number that is neither holds the task) and that no «🤖 Отложено до …» defers — by issue number (the kit takes
// them by the time of creation: the same order, and no two issues share a number). Only while the project may take new
// tasks (mayTakeNew of plugin/queue.ts: a project of the plugin by the config of its base branch, its queue switched on
// on this computer) and fewer of its tasks are in progress (agent:in-progress, on any computer) than its «Задач
// одновременно» (`plugin.max_in_progress`, none: no limit); one task a round.
//
// The claim is the kit's: the label agent:in-progress and the comment «🤖 Взял в работу (plugin:<computer>). Ветка: …»
// with the attempt of this computer. Several computers may claim the same task at once, so after its comment the plugin
// reads the issue again: the claims of this attempt — the claim comments after the last time agent:in-progress was
// taken off the issue — are ordered by time (equal times: the smaller comment id first) and the first one leads. Every
// other claimant deletes its comment and starts nothing (a comment it cannot delete is cancelled by the kit's «🤖
// Повторный захват ошибочный»), so the thread names one owner, the one `agent-queue owner` names. A claim that takes the
// task over from another owner is confirmed with the kit's «🤖 Перехват подтверждён».
//
// Before the agent starts, the task must be one it can do: its points («Готово, когда») and its picture in force are
// read from its whole thread as the kit reads them (readThread of plugin/sections.ts), and the picture must open — its
// link holds the picture and its file loads, and its «Срок» has not passed; otherwise the task is blocked
// (agent:blocked with the reason), as the kit blocks it. Then the assignment goes into a file of the project's git
// directory (outside every checkout and commit), and Orca makes the workspace: `workspace.create` with the project's
// agent, which starts it once the project's setup has run (the setup script of `orca.yaml`, as Orca runs it; the kit's
// `worktree_setup` is not the plugin's). Its branch is agent/issue-<N> — the plugin's hook workspace.create.before names
// it, Orca would prefix its own —, and the workspace is renamed «#N <title>». A create Orca refuses or a setup that
// fails (the error of workspace.create), or an agent that never starts in it, blocks the task with the reason.
//
// The state of every task this computer runs lives in the plugin's storage (`run:<project>:<N>`), so after a restart of
// Orca or of the plugin the task goes on from its step: the next round finds the task's agent among the agents of its
// workspace (by its session, its terminal, or the one agent of its kind there) and starts nothing more; an agent that is
// gone in two checks at least half a minute apart is started again with its session (`agent.resume`), or anew with the
// same assignment when its session is not known — in the same workspace, never a second one. No watchdog and no
// automation do it. The steps of screen A3 follow the agent's events (`agent.status.changed` of its session or
// terminal) and the report of its self-check: the file `agent-queue/report.json` of the workspace's git directory (`git
// rev-parse --git-path`), in the format of the kit's self-check file; a report whose `sha` is not the head of the
// branch is stale. When the agent's turn ends «done» with a fresh report, the tests, the check against «Готово, когда»
// and the merge (steps 4–6) follow: plugin/deliver.ts; `tick` follows the terminals of the tests and of the steps after
// the merge every few seconds.
//
// «Остановить» closes the agent's terminal, takes agent:in-progress off, puts agent:blocked on and says in the issue who
// stopped it and when; the task stays stopped after a restart, until its owner takes the label off.
import type { OrcaWorkerApi } from 'orca/worker'
import { isAbsolute, join, resolve } from 'node:path'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED, deferredUntil, depsOf, stepOf, type GhIssue, type TakeConfig } from './queue.ts'
import { ATTEMPTS_DIR, Delivery, REPORT_FILE, type AfterRun, type MergeRun, type TestsRun } from './deliver.ts'
import { DEFAULT_LANGUAGE, type Language } from './i18n.ts'
import { STEPS, type ProjectRef, type RunState, type StepView, type TaskView } from './protocol.ts'
import { readThread, type Picture } from './sections.ts'
import type { RunResult, Sys } from './sys.ts'

/** What of the worker's `orca` the runs use. */
export type Host = Pick<OrcaWorkerApi, 'host' | 'storage' | 'log'>

/** Fetches a page: the global fetch in the worker; the tests give their own. */
export type Fetcher = (url: string) => Promise<{ status: number; text(): Promise<string> }>

/** The path of the report in the git directory of a task's workspace (`git rev-parse --git-path`). */
export const REPORT_PATH = REPORT_FILE

/** Limits: tries of a launch Orca could not answer, starts again of an agent that keeps stopping, the wait for an agent
 *  Orca starts after the setup, and how long an agent must be missing before it is started again. */
export const LIMITS = { tries: 3, restarts: 3, setupMs: 2 * 3600_000, missingMs: 30_000 }

export const branchOf = (number: number): string => `agent/issue-${number}`
export const runKey = (projectId: string, number: number): string => `run:${projectId}:${number}`
const MACHINE_KEY = 'machine'

const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))
const code = (error: unknown): string => (error as { code?: string }).code ?? 'error'
const time = (iso: string | null | undefined): number => {
  const t = iso ? Date.parse(iso) : NaN
  return Number.isFinite(t) ? t : 0
}
const lastLine = (s: string): string =>
  s
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l !== '')
    .at(-1) ?? ''

export class TakeError extends Error {}

/** A task this computer runs, as its storage keeps it. */
export type Run = {
  projectId: string
  repo: string
  main: string
  base: string
  number: number
  title: string
  url: string
  /** The id of this computer in the claim («plugin:<computer>»), and the attempt of the claim. */
  owner: string
  attempt: string
  agent: string
  agentLabel: string
  /** The rule of the project's data, for the assignment (also when a restart writes it). */
  dataRule: string
  branch: string
  claimedAt: number
  /** When the picture in force was approved (the time of its comment; the issue's creation for the body); null without one. */
  pictureAt: number | null
  picture: string | null
  /** The assignment file and the prompt the agent got. */
  task: string | null
  workspaceId: string | null
  /** When the plugin asked Orca for the workspace, and when Orca made it. */
  requestedAt: number | null
  createdAt: number | null
  path: string | null
  terminalId: string | null
  sessionId: string | null
  /** The agent was seen in its workspace (Orca starts it only after the setup). */
  seen: boolean
  agentState: 'working' | 'blocked' | 'waiting' | 'done' | null
  /** Since when the agent is missing from its workspace; how many times in a row it was started again. */
  missingSince: number | null
  restarts: number
  /** Tries of a launch Orca could not answer (it was unavailable). */
  tries: number
  report: { sha: string; fresh: boolean; commits: number | null; at: number; points: { text: string; met: boolean | null }[] } | null
  state: RunState
  reason: string | null
  stopped: { at: number; by: string } | null
  // Steps 4–6 (plugin/deliver.ts); a run an older version kept gets them empty when it is read (`filled`).
  /** The turns of the agent that ended «done» (a hand-in is taken once per turn, and for a report written anew). */
  turns: number
  /** The last hand-in taken: its commit, the digest of its report and the turn. */
  handed: { sha: string; digest: string; turn: number } | null
  /** Returns to the agent (tests red, a point not met, work not committed or pushed) and requests to update the branch. */
  returns: number
  updates: number
  tests: TestsRun | null
  /** The review of the report against «Готово, когда» that passed, for the commit. */
  reviewed: { sha: string; at: number } | null
  merge: MergeRun | null
  after: AfterRun | null
}

/** A run as the storage keeps it, with the fields of steps 4–6 an older version did not keep filled in. */
function filled(run: Run): Run {
  const kept = run as Partial<Run>
  return {
    ...run,
    turns: kept.turns ?? 0,
    handed: kept.handed ?? null,
    returns: kept.returns ?? 0,
    updates: kept.updates ?? 0,
    tests: kept.tests ?? null,
    reviewed: kept.reviewed ?? null,
    merge: kept.merge ?? null,
    after: kept.after ?? null
  }
}

/** A turn of the agent ends when its state becomes «done». */
function turned(run: Run, state: Run['agentState']): void {
  if (state === 'done' && run.agentState !== 'done') run.turns += 1
}

// --- which tasks ------------------------------------------------------------------------------------------------------

/** The tasks that may be taken now, by issue number: label agent, not in progress or blocked, every dependency a
 *  closed issue or pull request of the repository, not deferred. */
export function candidates(issues: GhIssue[], states: Record<number, string>, now: number): GhIssue[] {
  const open = new Set(issues.map((i) => i.number))
  return issues
    .filter((issue) => {
      const labels = new Set(issue.labels.map((l) => l.name))
      if (!labels.has(LABEL_QUEUED) || labels.has(LABEL_ACTIVE) || labels.has(LABEL_BLOCKED)) return false
      const held = depsOf(issue.body).some((d) => d !== issue.number && (open.has(d) || states[d] !== 'CLOSED'))
      const until = deferredUntil(issue)
      return !held && !(until !== null && until > now)
    })
    .sort((a, b) => a.number - b.number)
}

// --- the thread of an issue --------------------------------------------------------------------------------------------

export type ThreadComment = { id: number; author: string | null; body: string; createdAt: string }

/** An issue as the claim reads it, straight from GitHub (never the search index). */
export type Thread = {
  number: number
  title: string
  url: string
  state: string
  createdAt: string
  body: string
  author: string | null
  labels: string[]
  comments: ThreadComment[]
  /** When agent:in-progress was last taken off the issue (ms); null when never. */
  freedAt: number | null
}

const THREAD_QUERY = `query($owner: String!, $name: String!, $number: Int!) { repository(owner: $owner, name: $name) { issue(number: $number) {
  number title url state createdAt body author { login } labels(first: 50) { nodes { name } }
  comments(last: 100) { nodes { databaseId createdAt body author { login } } }
  timelineItems(last: 100, itemTypes: [UNLABELED_EVENT]) { nodes { ... on UnlabeledEvent { createdAt label { name } } } } } } }`

async function gh(sys: Sys, cwd: string, args: string[]): Promise<RunResult> {
  return sys.run('gh', args, { cwd, timeoutMs: 60_000 })
}

/** Runs gh and fails with its last line. */
async function ghOk(sys: Sys, cwd: string, args: string[]): Promise<string> {
  const r = await gh(sys, cwd, args)
  if (r.code !== 0) throw new TakeError(`gh ${args.slice(0, 2).join(' ')}: ${lastLine(r.stderr || r.stdout) || `exit ${r.code}`}`)
  return r.stdout
}

/** The thread of an issue now. */
export async function readIssue(sys: Sys, cwd: string, repo: string, number: number): Promise<Thread> {
  const [owner, name] = repo.split('/')
  const out = await ghOk(sys, cwd, ['api', 'graphql', '-f', `query=${THREAD_QUERY}`, '-f', `owner=${owner}`, '-f', `name=${name}`, '-F', `number=${number}`])
  type Node = {
    number: number
    title: string
    url: string
    state: string
    createdAt: string
    body: string | null
    author: { login: string } | null
    labels: { nodes: { name: string }[] }
    comments: { nodes: { databaseId: number; createdAt: string; body: string | null; author: { login: string } | null }[] }
    timelineItems: { nodes: ({ createdAt?: string; label?: { name: string } } | null)[] }
  }
  let issue: Node | null | undefined
  try {
    issue = (JSON.parse(out) as { data?: { repository?: { issue?: Node | null } | null } }).data?.repository?.issue
  } catch {
    issue = undefined
  }
  if (!issue) throw new TakeError(`gh api graphql: no issue #${number} of ${repo}`)
  const freed = issue.timelineItems.nodes
    .filter((n): n is { createdAt: string; label: { name: string } } => !!n && n.label?.name === LABEL_ACTIVE && typeof n.createdAt === 'string')
    .map((n) => time(n.createdAt))
  return {
    number: issue.number,
    title: issue.title,
    url: issue.url,
    state: issue.state,
    createdAt: issue.createdAt,
    body: issue.body ?? '',
    author: issue.author?.login ?? null,
    labels: issue.labels.nodes.map((l) => l.name),
    comments: issue.comments.nodes.map((c) => ({ id: c.databaseId, author: c.author?.login ?? null, body: c.body ?? '', createdAt: c.createdAt })),
    freedAt: freed.length > 0 ? Math.max(...freed) : null
  }
}

/** The owner a claim comment of the kit names («Взял в работу (X)», «… задачу забрал X и продолжает»), or null. */
export function claimOwner(body: string): string | null {
  return (
    /^🤖 Взял в работу \(([^)\s]+)\)/u.exec(body)?.[1] ??
    /^🤖 Предыдущий координатор молчал[^\n]*? задачу забрал (\S+) и продолжает/u.exec(body)?.[1] ??
    null
  )
}

/** Who leads a task by its thread, as `agent-queue owner` of the kit reads it (OWNERSHIP_JQ of lib/queue.sh): the
 *  newest claim, confirmation or cancellation of the issue author; `pending` — a claim that took the task from another
 *  owner and is not confirmed yet. */
export function ownership(thread: { author: string | null; comments: { author: string | null; body: string }[] }): {
  owner: string | null
  pending: boolean
  previous: string | null
} {
  const events: { kind: 'claim' | 'confirm' | 'cancel'; to: string }[] = []
  for (const c of thread.comments) {
    if (thread.author === null || c.author !== thread.author) continue
    const claim = claimOwner(c.body)
    const confirm = /^🤖 Перехват подтверждён \(([^)\s]+)\)/u.exec(c.body)?.[1]
    const cancel = /^🤖 Повторный захват ошибочный \(([^)\s]+)\): задачу ведёт ([^\s,;)]+)/u.exec(c.body)?.[2]
    if (claim) events.push({ kind: 'claim', to: claim })
    else if (confirm) events.push({ kind: 'confirm', to: confirm })
    else if (cancel) events.push({ kind: 'cancel', to: cancel.replace(/[.]$/, '') })
  }
  const last = events.at(-1)
  const previous = events.length > 1 ? events[events.length - 2].to : null
  return { owner: last?.to ?? null, pending: last?.kind === 'claim' && previous !== null && previous !== last.to, previous }
}

/** The claims of the task's present attempt — after the last time agent:in-progress was taken off —, first one first. */
export function attemptClaims(thread: Thread): { id: number; owner: string; at: number }[] {
  const since = thread.freedAt ?? -Infinity
  return thread.comments
    .filter((c) => thread.author !== null && c.author === thread.author && claimOwner(c.body) !== null && time(c.createdAt) >= since)
    .map((c) => ({ id: c.id, owner: claimOwner(c.body) as string, at: time(c.createdAt) }))
    .sort((a, b) => a.at - b.at || a.id - b.id)
}

/** A task the plugin may claim now: open, of the logged-in author, label agent, not in progress or blocked. */
export function claimable(thread: Thread, login: string): boolean {
  return (
    thread.state === 'OPEN' &&
    thread.author === login &&
    thread.labels.includes(LABEL_QUEUED) &&
    !thread.labels.includes(LABEL_ACTIVE) &&
    !thread.labels.includes(LABEL_BLOCKED)
  )
}

export const claimText = (owner: string, branch: string, attempt: string, resumed: boolean): string =>
  resumed
    ? `🤖 Взял в работу (${owner}), продолжаю с существующей ветки \`${branch}\`. Плагин Agent Queue, попытка ${attempt}.`
    : `🤖 Взял в работу (${owner}). Ветка: \`${branch}\`. Плагин Agent Queue, попытка ${attempt}.`

/** Whether a branch is on origin: `git ls-remote --exit-code` answers 2 when it is not; anything else is an error. */
async function onOrigin(sys: Sys, main: string, branch: string): Promise<boolean> {
  const r = await sys.run('git', ['ls-remote', '--exit-code', '--heads', 'origin', branch], { cwd: main, timeoutMs: 60_000 })
  if (r.code === 0) return true
  if (r.code === 2) return false
  throw new TakeError(`git ls-remote origin ${branch}: ${lastLine(r.stderr || r.stdout) || `exit ${r.code}`}`)
}

export type Claim =
  | { won: true; thread: Thread; resumed: boolean }
  | { won: false; why: string }

/**
 * Claims a task for this computer: the label agent:in-progress and the claim comment, then the issue read again —
 * the first claim of the attempt leads. A claim that came later is deleted (or cancelled in the kit's format when it
 * cannot be), and nothing is started for it.
 */
export async function claimIssue(
  sys: Sys,
  input: { main: string; repo: string; number: number; owner: string; attempt: string; login: string },
  wait: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms))
): Promise<Claim> {
  const { main, repo, number, owner, attempt, login } = input
  const before = await readIssue(sys, main, repo, number)
  if (!claimable(before, login)) return { won: false, why: 'the task is no longer free' }
  const branch = branchOf(number)
  const resumed = await onOrigin(sys, main, branch)
  await ghOk(sys, main, ['issue', 'edit', String(number), '--repo', repo, '--add-label', LABEL_ACTIVE])
  let posted: string
  try {
    posted = await ghOk(sys, main, ['api', `repos/${repo}/issues/${number}/comments`, '-f', `body=${claimText(owner, branch, attempt, resumed)}`])
  } catch (error) {
    // No claim in the thread: the label goes off again, unless another claim came meanwhile, so the task is free.
    const now = await readIssue(sys, main, repo, number).catch(() => null)
    if (now && attemptClaims(now).length === 0) await gh(sys, main, ['issue', 'edit', String(number), '--repo', repo, '--remove-label', LABEL_ACTIVE])
    throw error
  }
  let mine: number
  try {
    mine = Number((JSON.parse(posted) as { id?: unknown }).id)
  } catch {
    mine = NaN
  }
  if (!Number.isFinite(mine)) throw new TakeError('gh api: the claim comment has no id')
  let after = await readIssue(sys, main, repo, number)
  for (let i = 0; i < 2 && !after.comments.some((c) => c.id === mine); i++) {
    await wait(1000)
    after = await readIssue(sys, main, repo, number)
  }
  const first = attemptClaims(after)[0]
  if (!first || first.id !== mine) {
    const leader = first?.owner ?? null
    let deleted = false
    for (let i = 0; i < 3 && !deleted; i++) {
      deleted = (await gh(sys, main, ['api', '-X', 'DELETE', `repos/${repo}/issues/comments/${mine}`])).code === 0
    }
    if (!deleted && leader) {
      await gh(sys, main, ['issue', 'comment', String(number), '--repo', repo, '--body', `🤖 Повторный захват ошибочный (${owner}): задачу ведёт ${leader}.`])
    }
    return { won: false, why: leader ? `the claim of ${leader} came first` : 'the claim is not in the thread' }
  }
  const prior = ownership(before)
  if (prior.owner !== null && prior.owner !== owner) {
    await ghOk(sys, main, [
      'issue', 'comment', String(number), '--repo', repo, '--body',
      `🤖 Перехват подтверждён (${owner}): плагин Agent Queue, попытка ${attempt}; задачу вёл ${prior.owner}, она была свободна.`
    ])
  }
  return { won: true, thread: after, resumed }
}

// --- the picture -------------------------------------------------------------------------------------------------------

export type PictureCheck = { ok: true } | { ok: false; why: string } | { ok: 'unknown'; why: string }

/**
 * Whether the approved picture in force is there: its «Срок» has not passed, its link (Orca's share page) holds the
 * frame of the picture, and the picture's own file loads with text. A page or a file that is not found is gone; a
 * network error or another answer cannot tell (`unknown`: the plugin tries again later).
 */
export async function checkPicture(fetch: Fetcher, picture: Pick<Picture, 'link' | 'expiry'>, now: number): Promise<PictureCheck> {
  if (picture.expiry !== null && Number.isFinite(Date.parse(picture.expiry)) && Date.parse(picture.expiry) <= now) {
    return { ok: false, why: `её ссылка истекла ${picture.expiry}` }
  }
  if (picture.link === null || !/^https?:\/\//.test(picture.link)) return { ok: false, why: 'в разделе нет ссылки на публикацию' }
  const get = async (url: string) => {
    try {
      const r = await fetch(url)
      return { status: r.status, text: r.status === 200 ? await r.text() : '' }
    } catch (error) {
      return { status: 0, text: reason(error) }
    }
  }
  const page = await get(picture.link)
  if (page.status === 404 || page.status === 410) return { ok: false, why: `публикации по ссылке ${picture.link} нет (HTTP ${page.status})` }
  if (page.status !== 200) return { ok: 'unknown', why: `ссылка ${picture.link} не ответила (${page.status === 0 ? page.text : `HTTP ${page.status}`})` }
  const src = /<iframe\b[^>]*\ssrc="(https?:\/\/[^"]+)"/i.exec(page.text)?.[1]
  if (!src) return { ok: false, why: `страница ссылки ${picture.link} не показывает картину (публикация удалена или закрыта)` }
  const file = await get(src.replace(/&amp;/g, '&'))
  if (file.status === 404 || file.status === 410) return { ok: false, why: `файл картины по ссылке ${picture.link} не найден (HTTP ${file.status})` }
  if (file.status !== 200) return { ok: 'unknown', why: `файл картины не ответил (${file.status === 0 ? file.text : `HTTP ${file.status}`})` }
  if (file.text.trim() === '') return { ok: false, why: `файл картины по ссылке ${picture.link} пустой` }
  return { ok: true }
}

// --- the assignment ---------------------------------------------------------------------------------------------------

/** The skeleton of the report: the self-check file of the kit, with nothing checked yet. */
export function reportSkeleton(number: number, section: string | null, points: string[], picture: Picture | null) {
  return {
    issue: number,
    sha: null,
    section,
    points: points.map((text) => ({ text, met: null, evidence: null })),
    picture: picture === null ? null : { ...picture, met: null, evidence: null }
  }
}

/** The whole assignment of the task's agent, the file task.md the prompt names. */
export function assignment(input: {
  number: number
  title: string
  url: string
  repo: string
  base: string
  branch: string
  resumed: boolean
  body: string
  comments: { body: string; createdAt: string }[]
  section: string | null
  points: string[]
  picture: Picture | null
  dataRule: string
}): string {
  const skeleton = JSON.stringify(reportSkeleton(input.number, input.section, input.points, input.picture), null, 2)
  const quote = (text: string) => (text.trim() === '' ? '(empty)' : text.trim())
  const parts = [
    `# Task #${input.number} of the agent queue: ${input.title}`,
    '',
    `You are the agent of task #${input.number} of this project's agent queue (${input.repo}, ${input.url}). The Orca plugin Agent Queue took the task, made this workspace on the branch \`${input.branch}\` and started you: you write the code and the report of your self-check, alone. The plugin runs the full tests of your commit, checks your report against «Готово, когда», opens the pull request and merges it. The rules of the project's CLAUDE.md and AGENTS.md for entry sessions (putting requests into the queue, the picture, the review) are not for you: never enqueue anything.`,
    '',
    '## What to hand in',
    '',
    `1. The change, committed on the branch \`${input.branch}\` and pushed: \`git push origin HEAD:${input.branch}\` — never to \`${input.base}\`, and with \`--force-with-lease\` only after a rebase onto \`origin/${input.base}\`. ${input.resumed ? `The branch \`${input.branch}\` is on origin already (an earlier attempt): start from it — \`git fetch origin ${input.branch} && git reset --hard FETCH_HEAD\` — and go on from there.` : `Start from \`origin/${input.base}\`.`}`,
    `2. The report of your self-check: the file whose path \`git rev-parse --path-format=absolute --git-path ${REPORT_PATH}\` prints in this workspace (in the git directory: never commit it). Its format is the kit's self-check file (\`agent-queue self-check\`): the JSON below, with \`sha\` — all 40 hex digits of the commit of the branch the report is about, the head of the branch after your last commit —, and for every point \`met\` (true only when you checked it) and \`evidence\` (how: the test that proves it, the command and what it showed, what you viewed); the texts of the points and their order unchanged. With a picture, \`picture.met\` and \`picture.evidence\`: what you viewed and compared; its other fields as they are. A report whose \`sha\` is not the head of the branch is stale: write it anew after every commit. A report belongs to one attempt: when the plugin gives the task back to you, it moves the report it took to ${ATTEMPTS_DIR}/ beside it, and you write a new one.`,
    '3. Never open or merge a pull request, change the labels of the issue or run the queue\'s commands (`agent-queue`): the plugin does that.',
    '',
    '```json',
    skeleton,
    '```',
    '',
    '## How to work',
    '',
    '- Read `.agent-queue/task-rules.md` of the project when it has one, and follow it: which documents to read, the commands of its tests, what a worktree must never do.',
    `- The rule of this project's data, for commits, documents, test fixtures and the report: ${input.dataRule.trim() === '' ? '(none given)' : input.dataRule.trim()}`,
    '- A question the task and the project\'s documents do not settle — a choice of technology among them —, a dependency to add or change, a point you cannot meet or cannot check: never guess. Ask the person in this terminal and wait for the answer; in the report a point is `met: true` only when you checked it.',
    '',
    '## The task (the issue body, verbatim)',
    '',
    quote(input.body),
    ''
  ]
  if (input.comments.length > 0) {
    parts.push("## The owner's comments (verbatim, oldest first)", '')
    for (const c of input.comments) parts.push(`### ${c.createdAt}`, '', quote(c.body), '')
  }
  parts.push(`## «${input.section ?? 'Готово, когда'}» — the points of your self-check`, '', ...input.points.map((p) => `- ${p.replace(/\n/g, '\n  ')}`), '')
  parts.push('## The approved picture', '')
  if (input.picture === null) {
    parts.push('The task has no approved picture in force: no comparison with one.')
  } else {
    parts.push(
      `The owner approved the picture of this task before it was enqueued: link ${input.picture.link}, id ${input.picture.id ?? '?'}${input.picture.expiry ? `, expires ${input.picture.expiry}` : ''}. Its section in force («${input.picture.heading}»):`,
      '',
      input.picture.section,
      '',
      'Open it as the owner saw it, in Orca\'s built-in browser — the Orca CLI is `"${ORCA_CLI_COMMAND:-orca-ide}"`, never a bare `orca`: `tab create --url <link> --json` gives your page; `eval --page <page> --expression "document.querySelector(\'iframe\').src" --json` gives the address of the picture\'s own file, `goto --page <page> --url <that address> --json` opens it alone; read and click through it (`snapshot`, `click`, `screenshot`, `viewport --width 390 --height 844 --mobile` and `--width 1440 --height 900`), then `tab close --page <page> --json`. Reading the link without a browser gives only Orca\'s frame page. Build what its part for this task shows — the steps, the screens and states with their layout, elements and interface texts, «Не делаем» and «Готово, когда»; its data are invented, never copy them into the code or the fixtures; other tasks on the same page are not this task. Never change or delete the publication. When it does not open, stop and ask the person in this terminal.'
    )
  }
  return parts.join('\n') + '\n'
}

export const promptOf = (number: number, file: string): string =>
  `Ты агент задачи #${number} очереди этого проекта (плагин Agent Queue). Прочитай файл ${file} и сделай задачу, как он говорит: это всё твоё задание.`

// --- the runs of this computer ------------------------------------------------------------------------------------------

export type RunsOptions = {
  now(): number
  fetch: Fetcher
  /** A task's view changed: the worker posts it to the open panels. */
  changed(view: TaskView): void
  wait?: (ms: number) => Promise<void>
  /** The language of the setting, for the titles of the plugin's terminals and its notifications (default ru). */
  language?: () => Promise<Language>
}

/** How long a run merged by this computer stays for the panel (screen A3) after its end. */
export const MERGED_KEPT_MS = 24 * 3600_000

/** What a round of a project knows: its open issues of the queue and the states of their other numbers. */
export type ProjectRead = { issues: GhIssue[]; states: Record<number, string>; login: string }

/** The kit's texts for a task it cannot do (lib/queue.sh, the skill agent-queue): the owner answers them the same way. */
const NO_POINTS =
  '🤖 В задаче нет раздела «Готово, когда» (у задачи MVP — «Критерии приёмки»): без пунктов самопроверки задачу не веду. Добавьте раздел с проверяемыми пунктами (тело задачи или комментарий) и снимите метку `agent:blocked`.'
const doubtsText = (doubts: string[]) =>
  `🤖 Разделы задачи не читаются однозначно: ${doubts.join('; ')}. Перепишите их простым Markdown: заголовок — строка \`## <название>\` с начала строки, вне блоков кода и HTML; пункты «Готово, когда» и «Критерии приёмки» — обычный список (\`- пункт\`, продолжение — следующей строкой без пустой между ними), без блоков кода и HTML (код в обратных кавычках можно); раздел картины — без блоков кода и HTML. Затем снимите метку \`agent:blocked\`.`
const pictureText = (why: string) =>
  `🤖 Утверждённой картины нет в Orca: ${why}. Без неё задачу не веду: покажите картину заново и добавьте комментарием новый раздел «Утверждённая картина» (правило входа) или ответьте «без картины», затем снимите метку \`agent:blocked\`.`

const utc = (at: number): string => `${new Date(at).toISOString().slice(0, 16).replace('T', ' ')} UTC`

/** The tasks this computer runs, kept in the plugin's storage; every change of one goes through its own lock. */
export class Runs {
  /** The branches of the workspaces Orca is making for the plugin now, by project and workspace name: the hook
   *  workspace.create.before gives them to Orca. */
  private readonly creating = new Map<string, string>()
  private readonly locks = new Map<string, Promise<unknown>>()
  private readonly delivery: Delivery

  constructor(
    private readonly orca: Host,
    private readonly sys: Sys,
    private readonly options: RunsOptions
  ) {
    this.delivery = new Delivery({
      orca,
      sys,
      now: () => options.now(),
      wait: (ms) => this.wait(ms),
      language: options.language ?? (async () => DEFAULT_LANGUAGE),
      save: (run) => this.save(run),
      block: (run, text) => this.block(run, text),
      thread: (run) => readIssue(sys, run.main, run.repo, run.number),
      leader: (thread) => ownership(thread).owner,
      prompt: (run) => promptOf(run.number, run.task ?? ''),
      readReport: (run) => this.report(run),
      forget: (run) => this.orca.storage.delete(runKey(run.projectId, run.number))
    })
  }

  private wait(ms: number): Promise<void> {
    return (this.options.wait ?? ((t: number) => new Promise<void>((r) => setTimeout(r, t))))(ms)
  }

  /** The branch of a workspace the plugin is creating now (hook workspace.create.before), or undefined. */
  branchFor(projectId: string, name: string): string | undefined {
    return this.creating.get(`${projectId}\n${name}`)
  }

  /** The id of this computer in the claims, made once and kept in the plugin's storage. */
  async machine(): Promise<string> {
    const kept = await this.orca.storage.get(MACHINE_KEY)
    if (typeof kept === 'string' && /^plugin:[a-z0-9]{8}$/.test(kept)) return kept
    const id = `plugin:${Array.from({ length: 8 }, () => '0123456789abcdefghijklmnopqrstuvwxyz'[Math.floor(Math.random() * 36)]).join('')}`
    await this.orca.storage.set(MACHINE_KEY, id)
    return id
  }

  async all(): Promise<Run[]> {
    const out: Run[] = []
    for (const key of await this.orca.storage.keys()) {
      if (!key.startsWith('run:')) continue
      const run = (await this.orca.storage.get(key)) as Run | null
      if (run && typeof run === 'object' && typeof run.number === 'number') out.push(filled(run))
    }
    return out.sort((a, b) => a.number - b.number)
  }

  async get(projectId: string, number: number): Promise<Run | null> {
    const run = (await this.orca.storage.get(runKey(projectId, number))) as Run | null
    return run && typeof run === 'object' ? filled(run) : null
  }

  private async save(run: Run, issue: GhIssue | Thread | null = null): Promise<void> {
    await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
    this.options.changed(this.viewOf(run, issue))
  }

  /** Runs `fn` on one task, after every other change of it. */
  private locked<T>(projectId: string, number: number, fn: () => Promise<T>): Promise<T> {
    const key = runKey(projectId, number)
    const before = this.locks.get(key) ?? Promise.resolve()
    const next = before.then(fn, fn)
    const settled = next.then(
      () => undefined,
      () => undefined
    )
    this.locks.set(key, settled)
    void settled.then(() => {
      if (this.locks.get(key) === settled) this.locks.delete(key)
    })
    return next
  }

  // --- a round ----------------------------------------------------------------------------------------------------

  /**
   * A round of a project after its queue was read: the tasks this computer runs go on (an agent gone is started again,
   * a task closed is forgotten), then — when the project may take new tasks (`take`, mayTakeNew) — the next one is
   * taken while fewer of its tasks are in progress than its limit. Answers whether a task was taken.
   */
  async round(project: ProjectRef, read: ProjectRead, take: (() => Promise<TakeConfig | null>) | null): Promise<boolean> {
    const byNumber = new Map(read.issues.map((i) => [i.number, i]))
    for (const run of (await this.all()).filter((r) => r.projectId === project.id)) {
      try {
        await this.locked(run.projectId, run.number, () => this.keep(run.number, project, byNumber.get(run.number) ?? null))
      } catch (error) {
        this.orca.log(`the task #${run.number} of ${project.name} was not kept going: ${reason(error)}`)
      }
    }
    const list = candidates(read.issues, read.states, this.options.now())
    if (list.length === 0 || take === null) return false
    const working = read.issues.filter((i) => i.labels.some((l) => l.name === LABEL_ACTIVE) && !i.labels.some((l) => l.name === LABEL_BLOCKED)).length
    const config = await take()
    if (config === null) return false
    if (config.maxInProgress !== null && working >= config.maxInProgress) return false
    for (const issue of list.slice(0, 5)) {
      const taken = await this.locked(project.id, issue.number, () => this.takeOne(project, issue, config, read.login))
      if (taken) return true
    }
    return false
  }

  /** Keeps one task of this computer going, by its issue now (null: closed, no longer in the queue). */
  private async keep(number: number, project: ProjectRef, issue: GhIssue | null): Promise<void> {
    const run = await this.get(project.id, number)
    if (!run) return
    // Merged by this computer: the steps after the merge go on; the run stays a day for the panel.
    if (run.state === 'merged') {
      if (!run.after) await this.delivery.close(run)
      else if (run.after.endedAt !== null && this.options.now() - run.after.endedAt > MERGED_KEPT_MS) await this.orca.storage.delete(runKey(run.projectId, run.number))
      return
    }
    // A merge under way when the issue closed (by its `Closes #N`) is finished; any other closed task is forgotten.
    if (run.state === 'merging') return this.delivery.merge(run)
    if (issue === null) {
      await this.orca.storage.delete(runKey(run.projectId, run.number))
      return
    }
    const labels = new Set(issue.labels.map((l) => l.name))
    if (labels.has(LABEL_BLOCKED)) {
      if (run.state === 'launched' || run.state === 'claimed' || run.state === 'testing') {
        run.state = 'blocked'
        await this.save(run, issue)
      }
      return
    }
    if (!labels.has(LABEL_ACTIVE)) return // back in the queue: its workspace is used again when it is taken
    if (ownership(issueThread(issue)).owner !== run.owner) return // another claim leads it now
    if (run.state === 'claimed') await this.launch(run, null)
    else if (run.state === 'launched') await this.alive(run, issue)
    else if (run.state === 'testing') await this.delivery.tick(run)
  }

  /**
   * Follows the terminals of the tasks this computer runs — their full tests, the steps after their merge — every few
   * seconds (the worker's timer): an outcome moves the task on at once (the check, the merge, the next step).
   */
  async tick(): Promise<void> {
    for (const run of await this.all()) {
      if (run.state !== 'testing' && !(run.state === 'merged' && run.after && run.after.endedAt === null)) continue
      try {
        await this.locked(run.projectId, run.number, async () => {
          const now = await this.get(run.projectId, run.number)
          if (now) await this.delivery.tick(now)
        })
      } catch (error) {
        this.orca.log(`the task #${run.number} was not followed: ${reason(error)}`)
      }
    }
  }

  /** Claims one task and starts its agent; false when another computer claimed it first. */
  private async takeOne(project: ProjectRef, issue: GhIssue, config: TakeConfig, login: string): Promise<boolean> {
    const owner = await this.machine()
    const now = this.options.now()
    const attempt = `${new Date(now).toISOString().replace(/[-:]/g, '').slice(0, 15)}Z-${Math.random().toString(16).slice(2, 10)}`
    const claim = await claimIssue(this.sys, { main: project.path, repo: config.repo, number: issue.number, owner, attempt, login }, (ms) => this.wait(ms))
    if (!claim.won) {
      this.orca.log(`#${issue.number} of ${project.name} not taken: ${claim.why}`)
      return false
    }
    const old = await this.get(project.id, issue.number)
    const run: Run = {
      projectId: project.id,
      repo: config.repo,
      main: project.path,
      base: config.base,
      number: issue.number,
      title: claim.thread.title,
      url: claim.thread.url,
      owner,
      attempt,
      agent: config.agent,
      agentLabel: config.agentLabel,
      dataRule: config.dataRule,
      branch: branchOf(issue.number),
      claimedAt: now,
      pictureAt: null,
      picture: null,
      task: null,
      // The workspace of an earlier attempt of this computer is used again: one workspace per task.
      workspaceId: old?.workspaceId ?? null,
      requestedAt: null,
      createdAt: null,
      path: old?.path ?? null,
      terminalId: null,
      sessionId: old?.sessionId ?? null,
      seen: false,
      agentState: null,
      missingSince: null,
      restarts: 0,
      tries: 0,
      report: null,
      state: 'claimed',
      reason: null,
      stopped: null,
      turns: 0,
      handed: null,
      returns: 0,
      updates: 0,
      tests: null,
      reviewed: null,
      merge: null,
      after: null
    }
    await this.save(run, claim.thread)
    await this.launch(run, { thread: claim.thread, resumed: claim.resumed })
    return true
  }

  /** Blocks a task as the kit does: the comment, then agent:blocked on and agent:in-progress off. */
  private async block(run: Run, text: string): Promise<void> {
    await ghOk(this.sys, run.main, ['issue', 'comment', String(run.number), '--repo', run.repo, '--body', text])
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--add-label', LABEL_BLOCKED, '--remove-label', LABEL_ACTIVE])
    run.state = 'blocked'
    run.reason = text
    await this.save(run)
  }

  /** The workspace of a task in Orca: the one the run names, or one of the project on its branch or named after it. */
  private async workspaceOf(run: Run): Promise<{ id: string; path: string; name: string } | null> {
    const { workspaces } = await this.orca.host.call('workspace.list', {})
    const own = workspaces.filter((w) => w.kind === 'worktree' && (w.projectId ?? null) === run.projectId)
    const found =
      (run.workspaceId ? own.find((w) => w.id === run.workspaceId) : undefined) ??
      own.find((w) => w.branch === run.branch) ??
      own.find((w) => new RegExp(`[\\\\/]agent-issue-${run.number}(-[0-9]+)?$`).test(w.path))
    return found ? { id: found.id, path: found.path, name: found.name } : null
  }

  /**
   * Starts the agent of a claimed task: the points and the picture checked, the assignment written, the workspace made
   * by Orca with the agent (or the task's own workspace used again). `fresh` — right after the claim; null — a run that
   * a restart left claimed.
   */
  private async launch(run: Run, fresh: { thread: Thread; resumed: boolean } | null): Promise<void> {
    const thread = fresh?.thread ?? (await readIssue(this.sys, run.main, run.repo, run.number))
    const reading = readThread(
      thread.body,
      thread.comments.map((c) => ({ author: c.author, body: c.body, createdAt: c.createdAt })),
      thread.author
    )
    if (reading.doubts.length > 0) return this.block(run, doubtsText(reading.doubts))
    if (reading.section === null || reading.points.length === 0) return this.block(run, NO_POINTS)
    const now = this.options.now()
    if (reading.picture !== null) {
      const check = await checkPicture(this.options.fetch, reading.picture, now)
      if (check.ok === false) return this.block(run, pictureText(check.why))
      if (check.ok === 'unknown') return this.retry(run, `картину не проверить: ${check.why}`)
    }
    run.picture = reading.picture?.link ?? null
    run.pictureAt = reading.picture === null ? null : reading.pictureAt === null ? time(thread.createdAt) : time(reading.pictureAt)
    // A run a restart left claimed asked Orca for its workspace already: Orca starts the agent there after the setup.
    if (run.requestedAt !== null) {
      const made = await this.workspaceOf(run)
      if (made) {
        Object.assign(run, { workspaceId: made.id, path: made.path, createdAt: run.createdAt ?? now, state: 'launched' as const })
        return this.save(run, thread)
      }
    }
    const resumed = fresh?.resumed ?? (await onOrigin(this.sys, run.main, run.branch))
    const common = await this.sys.run('git', ['rev-parse', '--path-format=absolute', '--git-common-dir'], { cwd: run.main, timeoutMs: 30_000 })
    if (common.code !== 0) throw new TakeError(`git rev-parse --git-common-dir: ${lastLine(common.stderr) || `exit ${common.code}`}`)
    const file = join(common.stdout.trim(), 'agent-queue', `issue-${run.number}`, 'task.md')
    const author = thread.author
    await this.sys.writeText(
      file,
      assignment({
        number: run.number,
        title: thread.title,
        url: thread.url,
        repo: run.repo,
        base: run.base,
        branch: run.branch,
        resumed,
        body: thread.body,
        comments: thread.comments.filter((c) => c.author === author && !/^\s*🤖/u.test(c.body)).map((c) => ({ body: c.body, createdAt: c.createdAt })),
        section: reading.section,
        points: reading.points,
        picture: reading.picture,
        dataRule: run.dataRule ?? ''
      })
    )
    run.task = file
    const prompt = promptOf(run.number, file)
    const existing = await this.workspaceOf(run)
    const name = `agent-issue-${run.number}`
    try {
      if (existing) {
        run.workspaceId = existing.id
        run.path = existing.path
        // The task's own workspace, used again (the task was blocked and freed): an agent of the task still running
        // there goes on; otherwise a new one starts with the assignment written anew.
        const { agents } = await this.orca.host.call('agents.list', { workspaceId: existing.id })
        const there = agents.find((a) => a.agent === run.agent && (run.sessionId === null || a.sessionId === run.sessionId))
        if (there) Object.assign(run, { terminalId: there.terminalId, sessionId: there.sessionId ?? run.sessionId })
        else run.terminalId = (await this.orca.host.call('agent.launch', { workspaceId: existing.id, agent: run.agent, prompt })).terminalId
        run.seen = true
      } else {
        run.requestedAt = now
        await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
        this.creating.set(`${run.projectId}\n${name}`, run.branch)
        try {
          const made = await this.orca.host.call('workspace.create', {
            projectId: run.projectId,
            name,
            baseBranch: `origin/${run.base}`,
            agent: run.agent,
            prompt
          })
          run.workspaceId = made.workspaceId
          run.terminalId = made.terminalId ?? null
          run.seen = made.terminalId !== undefined
        } finally {
          this.creating.delete(`${run.projectId}\n${name}`)
        }
      }
    } catch (error) {
      const made = await this.workspaceOf(run).catch(() => null)
      if (made) Object.assign(run, { workspaceId: made.id, path: made.path })
      if ((error as { retryable?: boolean }).retryable === true && !made) return this.retry(run, `Orca: ${code(error)}: ${reason(error)}`)
      return this.block(
        run,
        `🤖 Рабочее место задачи не создано или агент ${run.agentLabel} в нём не запустился (${code(error)}: ${reason(error)}): задачу не веду. Проверьте подготовку проекта (скрипт setup в \`orca.yaml\`) и снимите метку \`agent:blocked\`.`
      )
    }
    // The workspace as Orca lists it (its id there is the one its other calls take), then its name «#N <title>».
    const made = await this.workspaceOf(run).catch(() => null)
    if (made) Object.assign(run, { workspaceId: made.id, path: made.path })
    try {
      await this.orca.host.call('workspace.rename', { workspaceId: run.workspaceId as string, name: `#${run.number} ${thread.title}` })
    } catch (error) {
      this.orca.log(`the workspace of #${run.number} was not renamed: ${reason(error)}`)
    }
    run.createdAt = now
    run.state = 'launched'
    run.tries = 0
    await this.save(run, thread)
    await ghOk(this.sys, run.main, [
      'issue', 'comment', String(run.number), '--repo', run.repo, '--body',
      `🤖 Запустил агента задачи ${run.agentLabel} (${run.owner}): рабочее место «#${run.number} ${thread.title}», ветка \`${run.branch}\`, попытка ${run.attempt}. Подготовку рабочего места делает Orca (скрипт setup), агент начинает после неё.`
    ]).catch((error) => this.orca.log(`the launch comment of #${run.number} was not posted: ${reason(error)}`))
  }

  /** Orca or the picture could not answer now: the next round tries again, a few times, then the task is blocked. */
  private async retry(run: Run, why: string): Promise<void> {
    run.tries += 1
    if (run.tries >= LIMITS.tries) {
      return this.block(run, `🤖 Задачу не запустить: ${why} (${run.tries} попытки). Снимите метку \`agent:blocked\`, когда причина устранена.`)
    }
    run.reason = why
    await this.save(run)
  }

  /** The agent of a launched task is still there; one that is gone is started again with its session. */
  private async alive(run: Run, issue: GhIssue): Promise<void> {
    if (!run.workspaceId) return this.launch(run, null)
    const now = this.options.now()
    let agents: { terminalId: string | null; agent: string | null; state: Run['agentState']; sessionId?: string | null }[]
    try {
      agents = (await this.orca.host.call('agents.list', { workspaceId: run.workspaceId })).agents
    } catch (error) {
      if (await this.workspaceOf(run)) throw error
      return this.block(
        run,
        `🤖 Рабочее место задачи «#${run.number} ${run.title}» удалено: агенту задачи работать негде. Снимите метку \`agent:blocked\` — плагин создаст новое рабочее место.`
      )
    }
    const row =
      agents.find((a) => run.sessionId !== null && a.sessionId === run.sessionId) ??
      agents.find((a) => run.terminalId !== null && a.terminalId === run.terminalId) ??
      (run.sessionId === null ? agents.filter((a) => a.agent === run.agent).at(0) : undefined)
    await this.report(run)
    if (row) {
      turned(run, row.state)
      Object.assign(run, {
        terminalId: row.terminalId ?? run.terminalId,
        sessionId: row.sessionId ?? run.sessionId,
        agentState: row.state,
        seen: true,
        missingSince: null,
        restarts: 0
      })
      if (await this.delivery.handIn(run)) return
      return this.save(run, issue)
    }
    if (!run.seen) {
      // Orca starts the agent once the setup has run: a setup that never ends, or fails, leaves no agent.
      if (now - (run.createdAt ?? now) < LIMITS.setupMs) return this.save(run, issue)
      return this.block(
        run,
        `🤖 Агент ${run.agentLabel} не запустился в рабочем месте «#${run.number} ${run.title}» за ${Math.round(LIMITS.setupMs / 3600_000)} ч после его создания: подготовка рабочего места (скрипт setup в \`orca.yaml\`) не закончилась или не прошла. Проверьте её в Orca и снимите метку \`agent:blocked\`.`
      )
    }
    if (run.missingSince === null || now - run.missingSince < LIMITS.missingMs) {
      run.missingSince = run.missingSince ?? now
      return this.save(run, issue)
    }
    if (run.restarts >= LIMITS.restarts) {
      return this.block(
        run,
        `🤖 Агент задачи останавливался ${run.restarts + 1} раз подряд, плагин запускал его снова той же сессией. Посмотрите его терминал в рабочем месте «#${run.number} ${run.title}» и снимите метку \`agent:blocked\`.`
      )
    }
    if (run.sessionId !== null) {
      const resumed = await this.orca.host.call('agent.resume', { workspaceId: run.workspaceId, agent: run.agent as 'claude', sessionId: run.sessionId })
      run.terminalId = resumed.terminalId
    } else {
      run.terminalId = (await this.orca.host.call('agent.launch', { workspaceId: run.workspaceId, agent: run.agent, prompt: promptOf(run.number, run.task ?? '') })).terminalId
    }
    Object.assign(run, { restarts: run.restarts + 1, missingSince: null, agentState: null })
    this.orca.log(`the agent of #${run.number} was gone: started again${run.sessionId ? ` with its session ${run.sessionId}` : ''}`)
    await this.save(run, issue)
  }

  /** Reads the report of the agent's self-check in the task's workspace into the run — fresh when its commit is the
   *  head of the branch —; its text and value, or null when there is none to read. */
  private async report(run: Run): Promise<{ text: string; value: unknown } | null> {
    if (!run.path) return null
    const git = (args: string[]) => this.sys.run('git', args, { cwd: run.path as string, timeoutMs: 30_000 })
    const where = await git(['rev-parse', '--path-format=absolute', '--git-path', REPORT_PATH])
    if (where.code !== 0) return null
    const path = where.stdout.trim()
    const text = await this.sys.readText(isAbsolute(path) ? path : resolve(run.path, path))
    if (text === null) {
      run.report = null
      return null
    }
    let data: { issue?: unknown; sha?: unknown; points?: { text?: unknown; met?: unknown }[] }
    try {
      data = JSON.parse(text) as typeof data
    } catch {
      return null
    }
    if (typeof data.sha !== 'string' || !Array.isArray(data.points)) return null
    const head = (await git(['rev-parse', 'HEAD'])).stdout.trim()
    const count = await git(['rev-list', '--count', `origin/${run.base}..HEAD`])
    const fresh = data.sha === head && data.issue === run.number
    const before = run.report
    run.report = {
      sha: data.sha,
      fresh,
      commits: count.code === 0 && /^[0-9]+$/.test(count.stdout.trim()) ? Number(count.stdout.trim()) : null,
      at: before && before.sha === data.sha && before.fresh === fresh ? before.at : this.options.now(),
      points: data.points.map((p) => ({ text: String(p.text ?? ''), met: typeof p.met === 'boolean' ? p.met : null }))
    }
    return { text, value: data }
  }

  // --- events and requests ---------------------------------------------------------------------------------------------

  /** An agent's status changed: the task whose agent it is (its session, its terminal, or its workspace) moves on. */
  async status(event: { workspaceId: string | null; workspaceListId?: string; terminalId?: string; sessionId?: string; state: NonNullable<Run['agentState']> }): Promise<void> {
    const runs = (await this.all()).filter((r) => r.state === 'launched')
    const run =
      runs.find((r) => event.sessionId !== undefined && r.sessionId === event.sessionId) ??
      runs.find((r) => event.terminalId !== undefined && r.terminalId === event.terminalId) ??
      runs.find((r) => r.sessionId === null && r.workspaceId !== null && (r.workspaceId === event.workspaceListId || r.workspaceId === event.workspaceId))
    if (!run) return
    await this.locked(run.projectId, run.number, async () => {
      const now = await this.get(run.projectId, run.number)
      if (!now || now.state !== 'launched') return
      turned(now, event.state)
      Object.assign(now, {
        agentState: event.state,
        sessionId: event.sessionId ?? now.sessionId,
        terminalId: event.terminalId ?? now.terminalId,
        seen: true,
        missingSince: null
      })
      await this.report(now)
      if (await this.delivery.handIn(now)) return
      await this.save(now)
    })
  }

  /** «Остановить»: the agent stopped, the task blocked, the issue told who stopped it and when. */
  async stop(projectId: string, number: number, login: string): Promise<TaskView> {
    return this.locked(projectId, number, async () => {
      const run = await this.get(projectId, number)
      if (!run) throw Object.assign(new Error(`this computer runs no task #${number} of the project`), { code: 'invalid_params' })
      if (run.state !== 'stopped') {
        const leader = ownership(await readIssue(this.sys, run.main, run.repo, run.number)).owner
        if (leader !== run.owner) throw Object.assign(new Error(`the task #${number} is led by ${leader ?? 'nobody'} now, not by this computer`), { code: 'conflict' })
      }
      const now = this.options.now()
      let closed: string | null = null
      if (run.state !== 'stopped' && run.terminalId) {
        const close = () => this.orca.host.call('terminal.close', { terminalId: run.terminalId as string })
        try {
          await close()
        } catch {
          // Orca closes a terminal this plugin opened, or one of the focused workspace: the agent Orca started with the
          // workspace is closed once its workspace is shown.
          try {
            if (run.workspaceId) await this.orca.host.call('workspace.open', { workspaceId: run.workspaceId })
            await close()
          } catch (error) {
            closed = `${code(error)}: ${reason(error)}`
          }
        }
      }
      // Full tests going on stop too (their terminal is the plugin's own).
      if (run.state === 'testing' && run.tests && run.tests.outcome === null) {
        await this.orca.host.call('terminal.close', { terminalId: run.tests.terminalId }).catch(() => undefined)
      }
      const first = run.state !== 'stopped'
      run.state = 'stopped'
      run.stopped = run.stopped ?? { at: now, by: login }
      run.agentState = null
      await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
      if (first) {
        const agent =
          closed === null
            ? 'агент задачи остановлен'
            : `агента задачи остановить не удалось (${closed}): закройте его терминал в рабочем месте «#${run.number} ${run.title}» сами`
        await ghOk(this.sys, run.main, [
          'issue', 'comment', String(run.number), '--repo', run.repo, '--body',
          `🤖 Остановлено кнопкой «Остановить» в панели Agent Queue: кто — ${login} (${run.owner}), когда — ${utc(run.stopped.at)}. ${agent[0].toUpperCase()}${agent.slice(1)}; задача ждёт решения — снимите метку \`agent:blocked\`, чтобы вернуть её в очередь.`
        ])
      }
      await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--add-label', LABEL_BLOCKED, '--remove-label', LABEL_ACTIVE])
      run.reason = null
      await this.save(run)
      return this.viewOf(run, null)
    })
  }

  /** «Открыть агента»: Orca shows the terminal of the task's agent, or its workspace. */
  async openAgent(projectId: string, number: number): Promise<boolean> {
    const run = await this.get(projectId, number)
    if (!run || !run.workspaceId) return false
    if (run.terminalId) {
      try {
        if ((await this.orca.host.call('terminal.focus', { terminalId: run.terminalId })).focused) return true
      } catch (error) {
        this.orca.log(`terminal.focus of #${number}: ${reason(error)}`)
      }
    }
    await this.orca.host.call('workspace.open', { workspaceId: run.workspaceId })
    return true
  }

  // --- the view of screen A3 -------------------------------------------------------------------------------------------

  /** A task as screen A3 shows it: from this computer's run when it runs it, otherwise from the issue's 🤖 comments. */
  async view(project: ProjectRef, issue: GhIssue | null, agentLabel: string, number: number): Promise<TaskView | null> {
    const run = await this.get(project.id, number)
    if (issue === null) return run ? this.viewOf(run, null) : null
    const owner = ownership(issueThread(issue)).owner
    if (run && (run.owner === owner || run.state === 'stopped' || run.state === 'blocked')) return this.viewOf(run, issue)
    const labels = new Set(issue.labels.map((l) => l.name))
    const reading = readThread(issue.body ?? '', issue.comments.map((c) => ({ author: c.author?.login ?? null, body: c.body ?? '', createdAt: c.createdAt })), issue.author?.login ?? null)
    const status = labels.has(LABEL_BLOCKED) ? 'waiting' : labels.has(LABEL_ACTIVE) ? 'working' : 'queued'
    // The picture was approved before the task was enqueued; the other steps of a task in progress from the kit's 🤖
    // comments, those of a queued or waiting one still to come.
    const at = status === 'working' ? STEPS.indexOf(stepOf(issue)) : STEPS.length
    return {
      projectId: project.id,
      number,
      title: issue.title,
      url: issue.url,
      agent: agentLabel,
      branch: branchOf(number),
      status,
      mine: false,
      owner,
      state: null,
      steps: STEPS.map((step, i) => ({
        step,
        state: i === 0 || (i < at && status === 'working') ? 'done' : i === at ? 'active' : 'pending',
        at: i === 0 && reading.picture !== null ? (reading.pictureAt === null ? time(issue.createdAt) : time(reading.pictureAt)) : null,
        ...(i === 0 && reading.picture === null ? { noPicture: true } : {})
      })),
      report: null,
      tests: null,
      picture: reading.picture?.link ?? null,
      reason: null,
      stopped: null
    }
  }

  /** The view of a run of this computer. */
  viewOf(run: Run, issue: GhIssue | Thread | null): TaskView {
    const labels = issue === null ? null : new Set(issue.labels.map((l) => (typeof l === 'string' ? l : l.name)))
    const status: TaskView['status'] =
      run.state === 'merged'
        ? 'merged'
        : labels === null
          ? run.state === 'blocked' || run.state === 'stopped'
            ? 'waiting'
            : 'working'
          : labels.has(LABEL_BLOCKED)
            ? 'waiting'
            : labels.has(LABEL_ACTIVE)
              ? 'working'
              : 'queued'
    const launched = run.createdAt !== null
    const fresh = run.report?.fresh === true
    const handed = run.state === 'testing' || run.state === 'merging' || run.state === 'merged'
    const tests = run.tests
    const merge = run.merge
    const reviewed = merge !== null && run.reviewed?.sha === merge.sha ? run.reviewed : null
    const steps: StepView[] = [
      { step: 'picture', state: 'done', at: run.pictureAt, ...(run.picture === null ? { noPicture: true } : {}) },
      launched
        ? { step: 'taken', state: 'done', at: run.createdAt }
        : { step: 'taken', state: run.state === 'claimed' ? 'active' : 'pending', at: run.claimedAt, preparing: run.requestedAt !== null },
      fresh || handed
        ? { step: 'code', state: 'done', at: run.report?.at ?? null, commits: run.report?.commits ?? null }
        : { step: 'code', state: launched && run.state === 'launched' ? 'active' : 'pending', at: launched ? run.createdAt : null, preparing: launched && !run.seen },
      run.state === 'testing' && tests
        ? { step: 'tests', state: 'active', at: tests.startedAt, sha: tests.sha }
        : (run.state === 'merging' || run.state === 'merged') && tests
          ? { step: 'tests', state: 'done', at: tests.endedAt, sha: tests.sha }
          : { step: 'tests', state: 'pending', at: null, sha: fresh ? (run.report?.sha ?? null) : null },
      run.state === 'merged' || (run.state === 'merging' && reviewed)
        ? { step: 'review', state: 'done', at: reviewed?.at ?? null }
        : { step: 'review', state: run.state === 'merging' ? 'active' : 'pending', at: run.state === 'merging' ? (merge?.startedAt ?? null) : null },
      run.state === 'merged'
        ? { step: 'merge', state: 'done', at: merge?.at ?? null, pr: merge?.pr ?? null }
        : run.state === 'merging' && reviewed
          ? { step: 'merge', state: 'active', at: reviewed.at, pr: merge?.pr ?? null }
          : { step: 'merge', state: 'pending', at: null }
    ]
    return {
      projectId: run.projectId,
      number: run.number,
      title: issue?.title ?? run.title,
      url: issue?.url ?? run.url,
      agent: run.agentLabel,
      branch: run.branch,
      status,
      mine: true,
      owner: run.owner,
      state: run.state,
      steps,
      report: run.report ? { fresh: run.report.fresh, sha: run.report.sha, points: run.report.points } : null,
      tests: tests ? { sha: tests.sha, state: tests.outcome ?? 'running', at: tests.endedAt ?? tests.startedAt } : null,
      picture: run.picture,
      reason: run.reason,
      stopped: run.stopped
    }
  }
}

/** An issue as the queue lists it, read as a thread for its ownership. */
function issueThread(issue: GhIssue): { author: string | null; comments: { author: string | null; body: string }[] } {
  return {
    author: issue.author?.login ?? null,
    comments: [...issue.comments]
      .sort((a, b) => time(a.createdAt) - time(b.createdAt))
      .map((c) => ({ author: c.author?.login ?? null, body: c.body ?? '' }))
  }
}
