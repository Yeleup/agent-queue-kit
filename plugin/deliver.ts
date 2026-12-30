// Steps 4–6 of a task the plugin runs (task 5 of the set, screen A3 of the picture): what the kit's agent did with
// `agent-queue merge` and steps 7–9 of the skill, the plugin does itself, on Linux, macOS and Windows alike.
//
//   hand-in   the agent's status is «done» (`agent.status.changed`, `agents.list`) and its report is fresh: the file
//             agent-queue/report.json of the workspace's git directory, in the format of the kit's self-check, whose
//             `sha` is the head of the branch. The workspace must be clean (files git ignores aside), its HEAD that
//             commit and the branch on origin too — otherwise the task goes back to the agent.
//   tests     the full tests of the config of the base branch (`tests.full`) on that commit, in a terminal of their
//             own «Тесты #N · плагин» in the task's workspace, where the owner sees them; their outcome is the exit code
//             of the command (the mark of plugin/check.ts). The start and the outcome are comments of the issue. One
//             run of the tests a commit: a hand-in of the same commit again — the next round, a new report, a new turn
//             of the agent, a restart of the plugin — follows that run, or takes its outcome. A run whose terminal was
//             closed before its end has no outcome (below): the plugin runs the tests of that commit once more.
//   review    the report checked against «Готово, когда» of the task now, as the kit's self-check checks it
//             (plugin/selfcheck.ts): the same points by text, each met and with evidence, the comparison with exactly
//             the picture in force. The full run is the plugin's own, of the same commit.
//   merge     the PR (made when there is none) gets the section «Самопроверка» the plugin makes, and is merged as
//             `agent-queue merge` merges it: the branch on origin is the tested commit, the base its ancestor, the
//             branch leaves `.agent-queue/` alone (a task labelled `agent:readiness` may change
//             `.agent-queue/task-rules.md` and only it, task #125), the review holds right before; `gh pr merge --merge
//             --match-head-commit <tested>`, then the PR checked MERGED at that commit into the base, which origin's base
//             contains; the branch deleted only while it is still at that commit; the issue closed once the merge is
//             confirmed (by `Closes #N`, or by the plugin). The merge of a task `agent:readiness` fixes the reasons ✗ of
//             its project on this computer of the source «проект» (plugin/readiness.ts).
//   after     the main checkout moves forward as the kit's sync-main moves it (on the base and clean: fast-forward; on
//             another branch: only the local ref of the base), the steps of `after_merge` that apply (`if_changed`,
//             `if_running`) run in the order of the config in a terminal of the main checkout «После слияния #N ·
//             плагин», one line for all of them — a step that fails does not stop the next ones —; then Orca removes
//             the task's workspace there (`orca worktree rm --run-hooks`, the end of the same line), a notification
//             «#N влито» comes, and the issue gets the final comment with the notes and every step that failed.
//
// Red tests, a point not met, a workspace not clean or not pushed — the task goes back to its agent: the reason as a
// message to the agent and as a comment, and the report it handed in moves to the archive of attempts
// (agent-queue/attempts/ beside it: a report belongs to one attempt); after three returns the next failure blocks the task
// (agent:blocked: «Ждёт тебя»). A base that moved on, or a head of the branch that changed after the tests, is no return:
// the agent is asked to update its branch, and nothing is merged without a new green run and a new review of the new
// commit; a conflict with the base the same, and the comment names its files.
//
// Such a message goes to the same agent (`tell`, task #167): typed into its chat, or, as Orca types only into the workspace
// open in its window, its terminal closed and the same chat gone on with it; an agent that cannot go on so is started again
// with its assignment and the message. Never a second agent beside it: while its terminal is open, Orca does not say
// where it is, or it works on what a person wrote, the message waits. It is kept with the return of the task, before the
// issue is told, and until the agent has it (`untold`, `given` of the run): a restart in the middle neither loses it nor
// gives it twice (plugin/take.ts, due).
//
// The terminals of the tests and of the steps after the merge are opened with their line (`terminal.create` with
// `command`): Orca types it into the shell it starts there (plugin/check.ts: the shell, the marks), in any workspace —
// it takes text the plugin types (`terminal.sendText`) only for a terminal of the workspace open in its window, and
// the plugin never switches the window. The record of a run is kept before its terminal opens, so an answer of Orca
// that is lost, or a restart in between, never opens a second terminal for it: the run's terminal is the one of the
// workspace whose output holds the run's mark — Orca types the line right after the terminal opens, long before the
// outcome. A line that does not begin within DELIVER_LIMITS.startMs (no mark of its start) is a failed start, not red
// tests: its terminal is closed and the record dropped; the next hand-in of the commit opens a new one, and the steps
// after the merge get a new terminal (a few times at most). A terminal of red tests stays open: the comments point to
// its output.
//
// A terminal closed before the end of its run (task #155), told by `look` of plugin/check.ts for CHECK_LIMITS.goneMs — so
// terminals Orca ends while it goes down with the computer are told once it is up again —: closed by a person, or by
// a restart of the computer. The code is not to blame, so the agent is left alone and no return is counted.
// The full tests: the first time on a commit the plugin runs them again itself, on the same commit in a new terminal,
// and the issue says so; from the second time on the task waits for its owner (agent:blocked) — the tab may be closed on
// purpose —, and once the label is off, the ordinary round takes the task and `retest` runs the tests of the hand-in
// already taken: no turn of the agent, no agent started. The closings of a commit are counted in the run (`closings`),
// each by the mark of its run, so a step tried again counts none twice. The steps after the merge: never run again — the
// line may have done them —, so what has no outcome is written as failed, also when the terminal was closed before the
// plugin saw it begin, or when Orca, asked for the terminal, did not name it and does not list it a minute later.
// While Orca does not give the whole list of the terminals, a run is kept as it is and no second terminal opens for it.
//
// The terminal «После слияния #N · плагин» is closed once the steps after the merge are all green (task #124): the
// steps were decided as usual (`planned`: the main checkout moved forward on the base and the config of the base branch
// was read, each condition of a step decided — or the main checkout on the base was at the merge already; no step that
// applies is all green too), every step that applies ended with exit code 0, and the removal of the task's workspace
// counted. The decision is kept in the run with the outcomes of the steps (`tab`), and the terminal is closed only
// after that: a restart in between closes it on the next tick; the final comment and the notification «#N влито» go
// out as before, whatever they meet. A step that failed, steps skipped (the main checkout on another branch, not clean,
// diverged, not updated, the config of the base branch not read, a condition not decided) or a workspace not removed —
// the terminal stays, for the owner to read. A run of an older version has no `planned`: its terminal stays.
import { CHECK_LIMITS, MAX_LINES, Shells, checkLine, look, newMarker, outcomeOf, quotePath, startLine, startedIn, terminalsOf, type CheckHost, type Listed, type Look, type Shell } from './check.ts'
import { fill, texts, type Language } from './i18n.ts'
import { CONFIG_PATH, configChange } from './config.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, baseConfig, testsOf, type AfterMergeStep } from './queue.ts'
import { TASK_RULES, isReadinessTask } from './readiness.ts'
import { readThread } from './sections.ts'
import { reportProblems, selfCheckSection } from './selfcheck.ts'
import type { RunResult, Sys } from './sys.ts'
import type { Host, Run, Thread } from './take.ts'

/** The report of the agent's self-check, in the git directory of the task's workspace, and the archive of the reports
 *  of earlier attempts beside it. */
export const REPORT_FILE = 'agent-queue/report.json'
export const ATTEMPTS_DIR = 'agent-queue/attempts'
/** Returns to the agent before the next failure blocks; requests to update the branch before a block; how long the
 *  tests and a step after the merge may run; how long the line of a new terminal may take to begin; how long Orca must
 *  tell nothing of a terminal before a run past its time ends without an answer; the tries of a merge and the terminals
 *  opened for the steps after the merge. */
export const DELIVER_LIMITS = { returns: 3, updates: 5, runMs: 6 * 3600_000, startMs: CHECK_LIMITS.startMs, silentMs: 10 * 60_000, tries: 3 }

/** The plugin's run of the full tests of a commit, in its terminal of the task's workspace. */
export type TestsRun = {
  sha: string
  command: string
  /** The run's terminal; null until Orca names it (an answer of Orca lost: the terminal is looked for by the mark). */
  terminalId: string | null
  marker: string
  startedAt: number
  /** The line began in the terminal (its mark of the start was seen); the start of the tests is then a comment. */
  began: boolean
  endedAt: number | null
  outcome: 'passed' | 'failed' | null
  /** Why a run ended without the outcome of the command (too long). */
  detail: string | null
}

/**
 * The runs of the full tests of a commit whose terminal was closed before their end (task #155): how many, and the mark of
 * the last one. `told` — the issue says that they run again. `again` — the tests of the hand-in already taken are to run once more, by its report as it is
 * (Delivery.retest): the task waited for its owner after the second closing, or a run after a closing did not begin.
 */
export type Closings = { sha: string; times: number; marker: string; told?: boolean; again?: boolean }

/** The merge of a task's PR: the tested commit, the PR once there is one, the merge once confirmed. */
export type MergeRun = { sha: string; startedAt: number; pr: number | null; prUrl: string | null; at: number | null; commit: string | null }

/** What the main checkout did after the merge, as sync-main of the kit names it. */
export type MainAction = 'pulled' | 'up-to-date' | 'ref-only' | 'dirty' | 'diverged' | 'failed'

/** The steps after the merge in their terminal of the main checkout, then the removal of the task's workspace. */
export type AfterRun = {
  startedAt: number
  action: MainAction
  branch: string | null
  old: string | null
  new: string | null
  /** The commands of `after_merge` that apply, in the order of the config; the notes that apply. */
  steps: string[]
  notes: string[]
  /** The step followed now; steps.length — the removal of the workspace. */
  index: number
  /** The terminal of the main checkout opened with the line of the steps from `from` on and the removal, its shell and
   *  the mark of the line (`<marker>-start`, `<marker>-<step>-…`, `<marker>-rm-…`); null before it opens. */
  terminalId: string | null
  shell: Shell | null
  marker: string | null
  from: number
  /** The line began in the terminal; how many terminals were opened for the steps (one whose line does not begin is
   *  closed and another opened, DELIVER_LIMITS.tries at most). */
  began: boolean
  opens: number
  /** When the step followed now began, as the plugin saw it: its line opened, or the step before it ended. */
  sentAt: number | null
  /** The mark of the one command an older version typed into the terminal (`<typed>-pass`): the steps after it get a
   *  terminal of their own. */
  typed?: string | null
  /** Orca's error of the last `terminal.create` of the steps, its outcome unknown: the terminal is looked for. */
  openError?: string | null
  failed: string[]
  removal: 'pending' | 'running' | 'done' | 'failed' | 'skipped'
  removalDetail: string | null
  /** The branch of the task on origin deleted, or why not. */
  branchDeleted: boolean | string
  endedAt: number | null
  /** The steps were decided as usual (the head of this file): absent in a run of an older version. */
  planned?: boolean
  /** The terminal of the steps at their end: `close` — all green, to be closed (a restart closes it); `closed` — the
   *  close done (a close Orca refused is in the log); `keep` — it stays. Absent before the end and in older runs. */
  tab?: 'close' | 'closed' | 'keep'
}

/** The task's agent as Orca lists it now: its terminal (null when Orca does not name it) and its state. */
type AgentNow = { terminalId: string | null; state: string }

/** Whether the agent is in the middle of a turn: it works, or it asks — Claude's `waiting` is a question in its turn, its end
 *  is `done`; another agent may wait so after its turn (plugin/take.ts, asks). */
const inTurn = (run: Pick<Run, 'agent'>, state: string): boolean => state === 'working' || state === 'blocked' || (state === 'waiting' && run.agent === 'claude')

/** What the steps 4–6 of the plugin need of the run of a task (plugin/take.ts gives them). */
export type DeliverCtx = {
  orca: Host
  sys: Sys
  now(): number
  wait(ms: number): Promise<void>
  language(): Promise<Language>
  /** Keeps the run and tells the open panels. */
  save(run: Run): Promise<void>
  /** Blocks the task as the kit does: the comment, agent:blocked on, agent:in-progress off. */
  block(run: Run, text: string): Promise<void>
  /** The thread of the task's issue now, and who leads it by its thread. */
  thread(run: Run): Promise<Thread>
  leader(thread: Thread): string | null
  /** Reads the report of the agent into run.report; its text and value, or null when there is none. */
  readReport(run: Run): Promise<{ text: string; value: unknown } | null>
  /** Forgets the run (its issue was closed without the merge). */
  forget(run: Run): Promise<void>
  /** The task's agent now, in its workspace or where a person moved its tab; null when Orca lists none. Rejects when Orca
   *  did not say where it is (task #164). */
  agent(run: Run): Promise<AgentNow | null>
  /** The agent's last message in its terminal; null when it is not read. */
  lastMessage(terminalId: string): Promise<string | null>
  /** Tasks #164, #167: a message Orca did not take into the agent's chat — its terminal closed, the same chat goes on with
   *  it in the task's workspace; false when nothing was started, as its terminal is still open. */
  bring(run: Run, terminalId: string, message: string): Promise<boolean>
  /** Task #164: closes the agent of a merged task whose tab is in another workspace than the one that goes now. */
  closeMoved(run: Run): Promise<void>
  /** The PR of a task labelled `agent:readiness` (task #125) — or of the first task of an empty project (task #132) —
   *  was merged at `at`: the reasons ✗ and ⚠ of the source «проект» of its project on this computer are fixed, not a ⚠
   *  «так задумано» (plugin/readiness.ts). */
  readinessMerged?(run: Run, at: number): Promise<void>
}

const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))
const lastLine = (s: string): string =>
  s
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l !== '')
    .at(-1) ?? ''
const tail = (r: RunResult): string => lastLine(r.stderr || r.stdout) || `exit ${r.code}`
const short = (sha: string): string => sha.slice(0, 7)

/** The outcome of any run's command, on a line of its own: a terminal that shows one ran to its end. */
const ENDED = /^aq-check-[a-z0-9]+(?:-(?:[0-9]+|rm))?-(?:pass|fail)$/

/** The block of a task whose tests were closed again on the same commit (task #155). */
export const closedAgainText = (times: number): string => `🤖 Тесты закрыли ${times === 2 ? 'второй раз' : 'ещё раз'}. Снимите метку \`agent:blocked\`, и я запущу их снова.`

/** A digest of a report's text: a report returned unchanged is not taken again. */
export function digest(text: string): string {
  let h = 0x811c9dc5
  for (let i = 0; i < text.length; i++) {
    h ^= text.charCodeAt(i)
    h = Math.imul(h, 0x01000193) >>> 0
  }
  return h.toString(16).padStart(8, '0')
}

/** «12 мин», «1 ч 5 мин»: how long something ran, in the words of the issue comments. */
export function minutes(ms: number): string {
  const m = Math.max(0, Math.round(ms / 60_000))
  if (m < 1) return 'меньше минуты'
  if (m < 60) return `${m} мин`
  return `${Math.floor(m / 60)} ч ${m % 60} мин`
}

/** A line the shell of a terminal prints as it is, then the command and the mark of its exit code (plugin/check.ts). */
export function bannerLine(banner: string, command: string, cwd: string | null, main: string, shell: Shell, marker: string): string {
  const say = shell === 'posix' ? `echo ${quotePath(banner, shell)}; ` : shell === 'powershell' ? `${quotePath(banner, shell)}; ` : `echo ${banner}& `
  return say + markedLine(command, cwd, main, shell, marker)
}

/** The command, in `cwd` when given (each step of after_merge runs in the main checkout, whatever the one before did),
 *  then the mark of its exit code; in a POSIX shell the command is a group of its own, so that its `;` or `||` cannot
 *  decide the mark. */
export function markedLine(command: string, cwd: string | null, main: string, shell: Shell, marker: string): string {
  if (shell === 'posix') return checkLine(`(${cwd ? `cd ${quotePath(cwd, shell)} && ` : ''}${command})`, main, shell, marker)
  if (shell === 'powershell') return checkLine(`${cwd ? `Set-Location -LiteralPath ${quotePath(cwd, shell)}; ` : ''}${command}`, main, shell, marker)
  return checkLine(`${cwd ? `cd /d ${quotePath(cwd, shell)} && ` : ''}${command}`, main, shell, marker)
}

/** The line the terminal of the full tests opens with: the mark of its start, the banner, the command, the mark of its
 *  exit code. */
export function testsLine(banner: string, command: string, main: string, shell: Shell, marker: string): string {
  return startLine(bannerLine(banner, command, null, main, shell, marker), shell, marker)
}

/** Orca's removal of the task's workspace, from a terminal of the main checkout (never of that workspace). */
const removalCommand = (path: string, shell: Shell): string => `orca worktree rm --worktree ${quotePath(`path:${path}`, shell)} --run-hooks --json`

/** The line the terminal of the steps after the merge opens with, from step `from` on: the mark of its start; each
 *  step in the main checkout (whatever the one before did) with the mark of its exit code, `<marker>-<step>`; then the
 *  removal of the task's workspace at `removal`, `<marker>-rm`. A step that fails does not stop the next ones. */
export function afterLine(steps: readonly string[], from: number, removal: string | null, main: string, shell: Shell, marker: string): string {
  const parts = steps.slice(from).map((step, k) => markedLine(step, main, main, shell, `${marker}-${from + k}`))
  if (removal !== null) parts.push(markedLine(removalCommand(removal, shell), null, main, shell, `${marker}-rm`))
  return startLine(parts.join(shell === 'cmd' ? '& ' : '; '), shell, marker)
}

/** The steps of `after_merge` for the change old..new of the main checkout, as after_merge_plan of the kit decides
 *  them: a step with `if_changed` only when old..new changes one of its paths, with `if_running` only while a container
 *  of exactly that name runs (`docker ps`); its commands in order, its note. A condition that cannot be decided skips
 *  its step with a note, and the plan is not `decided`. */
export async function afterMergePlan(
  sys: Sys,
  main: string,
  old: string,
  next: string,
  config: AfterMergeStep[]
): Promise<{ steps: string[]; notes: string[]; decided: boolean }> {
  const steps: string[] = []
  const notes: string[] = []
  let decided = true
  let running: string[] | null | undefined
  for (const step of config) {
    if (Array.isArray(step.if_changed) && step.if_changed.length > 0) {
      const changed = await sys.run('git', ['diff', '--name-only', '--no-relative', old, next, '--', ...step.if_changed], { cwd: main, timeoutMs: 60_000 })
      if (changed.code !== 0) {
        notes.push(`⚠ шаг после слияния пропущен: не узнать, что изменилось (git diff: ${tail(changed)}) — ${what(step)}`)
        decided = false
        continue
      }
      if (changed.stdout.trim() === '') continue
    }
    if (typeof step.if_running === 'string') {
      if (running === undefined) {
        const ps = await sys.run('docker', ['ps', '--format', '{{.Names}}'], { cwd: main, timeoutMs: 60_000 })
        running = ps.code === 0 ? ps.stdout.split(/\r?\n/).map((l) => l.trim()) : null
        if (running === null) notes.push(`⚠ docker ps не ответил (${tail(ps)}): шаги с условием «контейнер запущен» пропущены`)
      }
      if (running === null) decided = false
      if (running === null || !running.includes(step.if_running)) continue
    }
    if (Array.isArray(step.run)) steps.push(...step.run)
    else if (typeof step.note === 'string') notes.push(step.note)
  }
  return { steps, notes, decided }
}

const what = (step: AfterMergeStep): string => (Array.isArray(step.run) ? step.run.map((c) => `\`${c}\``).join(', ') : `«${step.note ?? ''}»`)

/** The body of the task's PR: why, the commits, the plugin's full run, the section «Самопроверка», `Closes #N`. */
export function prBody(input: { number: number; title: string; subjects: string[]; command: string; sha: string; section: string; terminal: string }): string {
  const done = input.subjects.length > 0 ? input.subjects.map((s) => `- ${s}`) : ['- (коммиты ветки — в PR)']
  return [
    '## Зачем',
    '',
    `Задача #${input.number}: ${input.title}.`,
    '',
    '## Что сделано',
    '',
    ...done,
    '',
    '## Проверка',
    '',
    `Полные тесты \`${input.command}\` на \`${input.sha}\` — зелёные: их запустил плагин Agent Queue в терминале «${input.terminal}» рабочего места задачи. Пункты «Готово, когда» сверены с отчётом агента.`,
    '',
    input.section,
    '',
    `Closes #${input.number}`,
    ''
  ].join('\n')
}

/** Why a reason goes back to the agent: one text for the issue (Russian, as the kit writes), one for the agent's terminal. */
type Why = { ru: string; en: string }

/** The steps 4–6 of the tasks this computer runs. Every call comes under the lock of its task (plugin/take.ts). */
export class Delivery {
  /** One merge of a project at a time on this computer: its main checkout and its base are shared. */
  private readonly merging = new Map<string, Promise<unknown>>()
  /** The plugin's terminals: opened with their line, read, closed (plugin/check.ts). */
  private readonly terminals: CheckHost
  private readonly shells: Shells
  /** What this worker's looks for the terminal of a run said last, and since when, by the mark of the run (lasting). */
  private readonly looks = new Map<string, { state: string; at: number }>()

  constructor(private readonly ctx: DeliverCtx) {
    this.terminals = terminalsOf(ctx.orca.host, (message) => ctx.orca.log(message))
    this.shells = new Shells(this.terminals, ctx.sys.platform, { now: () => ctx.now(), wait: (ms) => ctx.wait(ms) })
  }

  /** The report of one attempt goes to the archive of attempts when the task goes back to its agent: the next hand-in
   *  is a report written anew, never the one already taken. In the git directory of the workspace, beside the report:
   *  agent-queue/attempts/<time>-<commit>.json. */
  private async archive(run: Run, sha: string): Promise<void> {
    if (!run.path) return
    const where = async (path: string) => {
      const r = await this.git(run.path as string, ['rev-parse', '--path-format=absolute', '--git-path', path])
      return r.code === 0 ? r.stdout.trim() : null
    }
    const stamp = new Date(this.ctx.now()).toISOString().replace(/[-:]/g, '').replace(/\.\d+Z$/, 'Z')
    const from = await where(REPORT_FILE)
    const to = await where(`${ATTEMPTS_DIR}/${stamp}-${short(sha)}.json`)
    if (from === null || to === null) return
    try {
      await this.ctx.sys.move(from, to)
    } catch (error) {
      this.ctx.orca.log(`#${run.number}: the report was not moved to the archive of attempts (${reason(error)})`)
    }
  }

  private git(cwd: string, args: string[], timeoutMs = 60_000): Promise<RunResult> {
    return this.ctx.sys.run('git', args, { cwd, timeoutMs })
  }

  private gh(run: Run, args: string[]): Promise<RunResult> {
    return this.ctx.sys.run('gh', args, { cwd: run.main, timeoutMs: 120_000 })
  }

  private async ghOk(run: Run, args: string[]): Promise<string> {
    const r = await this.gh(run, args)
    if (r.code !== 0) throw new Error(`gh ${args.slice(0, 2).join(' ')}: ${tail(r)}`)
    return r.stdout
  }

  private async comment(run: Run, body: string): Promise<void> {
    await this.ghOk(run, ['issue', 'comment', String(run.number), '--repo', run.repo, '--body', body])
  }

  private async t() {
    return texts(await this.ctx.language())
  }

  /** The configuration of the base branch now: the tests and the steps after the merge. */
  private async config(run: Run) {
    return baseConfig(this.ctx.sys, { id: run.projectId, name: run.repo, path: run.main })
  }

  // --- the hand-in -----------------------------------------------------------------------------------------------------

  /**
   * The agent's status is «done»: when its report is fresh and new (not one returned unchanged), the workspace is
   * checked as handed in and the full tests start. Answers whether it took the hand-in.
   */
  async handIn(run: Run): Promise<boolean> {
    if (run.state !== 'launched' || run.agentState !== 'done' || !run.path || !run.workspaceId) return false
    const report = await this.ctx.readReport(run)
    if (report === null || run.report === null || !run.report.fresh) return false
    const sha = run.report.sha
    const hash = digest(report.text)
    // Once per turn of the agent that ends «done», and again for a report it writes anew.
    if (run.handed && run.handed.sha === sha && run.handed.digest === hash && run.handed.turn === run.turns) return false
    // Task #159: a report handed in — the attempts to go on over the agent's background command start anew.
    // A message of the plugin that waited for the agent is over with it (task #167).
    Object.assign(run, { commandTries: null, goingOn: null, untold: null, given: null, askedAt: null, standing: null })
    const status = await this.git(run.path, ['status', '--porcelain', '--untracked-files=all'])
    if (status.code !== 0) throw new Error(`git status: ${tail(status)}`)
    const dirty = status.stdout
      .split(/\r?\n/)
      .filter((l) => l.trim() !== '')
      .map((l) => l.slice(3))
    if (dirty.length > 0) {
      const files = dirty.slice(0, 10).join(', ') + (dirty.length > 10 ? ` и ещё ${dirty.length - 10}` : '')
      return this.giveBack(run, sha, hash, {
        ru: `в рабочем месте есть незакоммиченные или неотслеживаемые файлы (${files}): сдаётся только закоммиченная работа`,
        en: `the workspace has uncommitted or untracked files (${files}): commit what belongs to the task (or remove it) and push`
      })
    }
    const remote = await this.originSha(run)
    if (remote !== sha) {
      return this.giveBack(run, sha, hash, {
        ru: `ветка \`${run.branch}\` на origin ${remote === null ? 'отсутствует' : `на коммите \`${short(remote)}\``}, а отчёт — о \`${short(sha)}\`: работа не отправлена (\`git push origin HEAD:${run.branch}\`)`,
        en: `the branch ${run.branch} on origin is ${remote === null ? 'missing' : `at ${short(remote)}`}, the report is of ${short(sha)}: push it — git push origin HEAD:${run.branch}`
      })
    }
    // One run of the full tests a commit: its hand-in again follows that run, or takes its outcome.
    if (run.tests?.sha === sha) {
      run.handed = { sha, digest: hash, turn: run.turns }
      await this.again(run, run.tests)
      return true
    }
    return this.begin(run, sha, hash)
  }

  /**
   * The full tests of the hand-in already taken, once more on its commit (Closings.again): by its report as it is — no
   * turn of the agent, none started. False when the report or the branch is no longer of that commit: the task goes on
   * as any other.
   */
  async retest(run: Run): Promise<boolean> {
    const sha = run.closings?.again === true ? run.closings.sha : null
    if (sha === null || !run.path || !run.workspaceId) return false
    const report = await this.ctx.readReport(run)
    if (report === null || run.report?.fresh !== true || run.report.sha !== sha) return false
    if ((await this.originSha(run)) !== sha) return false
    return this.begin(run, sha, digest(report.text))
  }

  /** The full tests of a commit handed in, by the command of the config — or the task blocked or given back without one. */
  private async begin(run: Run, sha: string, hash: string): Promise<true> {
    const config = await this.config(run)
    if (!config.ok) throw new Error(`the config of the base branch: ${config.why}`)
    let tests = config.tests.trim()
    if (tests === '') {
      // No command in the config of the base branch (task #132): a task «Рабочее место для ИИ» and the first task of an
      // empty project write it — their full tests run with the command of their branch; any other task waits for it.
      const preparing = run.prepares === true || (run.readiness ?? isReadinessTask((await this.ctx.thread(run)).labels))
      if (!preparing) {
        await this.ctx.block(run, '🤖 В конфиге базовой ветки нет команды полных тестов (`tests.full`): без полного прогона задачу не вливаю. Добавьте её и снимите метку `agent:blocked`.')
        return true
      }
      tests = await this.branchTests(run, sha)
      if (tests === '') {
        return this.giveBack(run, sha, hash, {
          ru: 'в конфиге базовой ветки нет команды полных тестов, и ветка её не вписывает: впишите в `tests.full` `.agent-queue/config.json` команду полных тестов, которые завела задача, — плагин прогонит ими коммит',
          en: `the config of the base branch names no command of the full tests, and the branch does not write one: put the command of the full tests the task wrote into tests.full of ${CONFIG_PATH} — the plugin runs the commit's full tests with it`
        })
      }
    }
    run.handed = { sha, digest: hash, turn: run.turns }
    await this.startTests(run, sha, tests)
    return true
  }

  /** The command of the full tests the config of the branch names at the commit (task #132); '' when none. */
  private async branchTests(run: Run, sha: string): Promise<string> {
    const shown = await this.git(run.path ?? run.main, ['show', `${sha}:${CONFIG_PATH}`], 30_000)
    return shown.code === 0 ? testsOf(shown.stdout) : ''
  }

  /** A hand-in of a commit whose full tests run or ran: never a second run of them, nor a second terminal. Running —
   *  followed on; green — the check and the merge; red — back to the agent with the same reason. */
  private async again(run: Run, tests: TestsRun): Promise<void> {
    if (tests.outcome === null) {
      run.state = 'testing'
      return this.ctx.save(run)
    }
    if (tests.outcome === 'failed') {
      run.state = 'launched'
      await this.giveBack(run, tests.sha, run.handed?.digest ?? '', await this.red(run, tests))
      return
    }
    return this.toMerge(run, tests.sha)
  }

  /** The commit of the task's branch on origin now, or null when it is not there. */
  private async originSha(run: Run): Promise<string | null> {
    const r = await this.git(run.main, ['ls-remote', 'origin', `refs/heads/${run.branch}`])
    if (r.code !== 0) throw new Error(`git ls-remote origin ${run.branch}: ${tail(r)}`)
    return /^([0-9a-f]{40})\s/.exec(r.stdout)?.[1] ?? null
  }

  /** Text typed into a terminal (the agent's chat): Orca takes it only for a terminal of the workspace open in its window. */
  private async send(terminalId: string, text: string): Promise<void> {
    const { accepted } = await this.ctx.orca.host.call('terminal.sendText', { terminalId, text, enter: true })
    if (!accepted) throw new Error('the terminal did not take the command')
  }

  /**
   * The full tests of the commit in their own terminal of the task's workspace, opened with their line. The record of
   * the run is kept first: when Orca's answer is lost, followTests looks for the terminal by the run's mark and never
   * opens a second one.
   */
  private async startTests(run: Run, sha: string, command: string): Promise<void> {
    const t = await this.t()
    const workspaceId = run.workspaceId as string
    const shell = await this.shells.of(run.projectId, workspaceId)
    const marker = newMarker()
    const tests: TestsRun = { sha, command, terminalId: null, marker, startedAt: this.ctx.now(), began: false, endedAt: null, outcome: null, detail: null }
    run.tests = tests
    if (run.closings) run.closings = { ...run.closings, again: false }
    run.state = 'testing'
    await this.ctx.save(run)
    try {
      tests.terminalId = await this.terminals.create(
        workspaceId,
        fill(t.testsTerminal, { number: run.number }),
        testsLine(fill(t.testsBanner, { sha: short(sha) }), command, run.main, shell, marker)
      )
      await this.ctx.save(run)
    } catch (error) {
      this.ctx.orca.log(`#${run.number}: the terminal of the full tests did not answer (${reason(error)}): it is looked for by the mark of the run`)
    }
  }

  /**
   * The terminal of a run whose `terminal.create` gave no answer, among those of its workspace (`list`): the one whose
   * output holds the run's mark (the echo of its line, or the mark of its start) — Orca types the line right after the
   * terminal opens, long before its outcome. Found late, after a while without the whole list, the mark may have gone out
   * of the lines Orca keeps: then the one terminal of the run's title that holds more than a read gives and shows no
   * outcome of another run. `none` — the whole list has no such terminal; `unknown` — Orca did not give the whole list,
   * or did not read a terminal of it.
   */
  private async findTerminal(list: () => Promise<Listed>, marker: string, title: string): Promise<{ state: 'found'; id: string } | { state: 'none' } | { state: 'unknown' }> {
    const listed = await list().catch((error: unknown): Listed => {
      this.ctx.orca.log(`the terminals of a run were not listed: ${reason(error)}`)
      return { terminals: [], complete: false }
    })
    let told = listed.complete
    const titled: string[] = []
    for (const terminal of listed.terminals) {
      const read = await this.terminals.read(terminal.id, MAX_LINES).catch(() => null)
      if (read === null) told = false
      else if (read.lines.some((l) => l.includes(marker))) return { state: 'found', id: terminal.id }
      else if (terminal.title === title && read.truncated && !read.lines.some((l) => ENDED.test(l.trim()))) titled.push(terminal.id)
    }
    if (titled.length === 1) return { state: 'found', id: titled[0] }
    return told && titled.length === 0 ? { state: 'none' } : { state: 'unknown' }
  }

  /** How long this worker's looks for the terminal of a run (its mark) have given the same state; 0 for a new one. */
  private lasting(marker: string, state: string): number {
    const now = this.ctx.now()
    const kept = this.looks.get(marker)
    if (kept?.state === state && kept.at <= now) return now - kept.at
    this.looks.set(marker, { state, at: now })
    return 0
  }

  /**
   * What Orca says of the terminal of a run now (`look` of plugin/check.ts; `ended` — its lines show the last outcome
   * waited for), or null: nothing to act on yet. One gone is `closed` once it has been so for CHECK_LIMITS.goneMs;
   * `unknown` comes only of a run that is `late` — longer than its limit —, Orca silent for DELIVER_LIMITS.silentMs: a
   * computer switched on again after a night gets its time to answer.
   */
  private async look(terminalId: string, marker: string, list: () => Promise<Listed>, ended: (lines: readonly string[]) => boolean, late: boolean): Promise<Look | null> {
    const seen = await look(this.terminals, terminalId, list, ended)
    const lasted = this.lasting(marker, seen.state)
    if (seen.state === 'closed') return lasted >= CHECK_LIMITS.goneMs ? seen : null
    if (seen.state === 'unknown') return late && lasted >= DELIVER_LIMITS.silentMs ? seen : null
    return seen
  }

  /** Whether the terminal of a run, not found among those of its workspace (findTerminal), is no longer looked for: the
   *  whole list has not had it DELIVER_LIMITS.startMs after it was asked for, or Orca is silent and the run is late. */
  private givenUp(marker: string, state: 'none' | 'unknown', since: number): boolean {
    const lasted = this.lasting(marker, state)
    const age = this.ctx.now() - since
    return state === 'none' ? age > DELIVER_LIMITS.startMs : age > DELIVER_LIMITS.runMs && lasted >= DELIVER_LIMITS.silentMs
  }

  // --- the tests going on ------------------------------------------------------------------------------------------------

  /** Follows what runs in a terminal of the task: its tests, or the steps after the merge. */
  async tick(run: Run): Promise<void> {
    if (run.state === 'testing' && run.tests && run.tests.outcome === null) return this.followTests(run)
    if (run.state === 'merged' && run.after && run.after.endedAt === null) return this.followAfter(run)
    if (run.state === 'merged' && run.after?.tab === 'close') return this.closeAfter(run)
  }

  /** Whether the line of a terminal began: the mark of its start, an outcome of it, or more output than a read gives. */
  private static began(read: { lines: string[]; truncated: boolean }, marks: string[]): boolean {
    return read.truncated || marks.some((m) => startedIn(read.lines, m) || outcomeOf(read.lines, m) !== null)
  }

  private async followTests(run: Run): Promise<void> {
    const tests = run.tests as TestsRun
    const now = this.ctx.now()
    const t = await this.t()
    const terminal = fill(t.testsTerminal, { number: run.number })
    const list = () => this.terminals.list(run.workspaceId as string)
    if (tests.terminalId === null) {
      const found = await this.findTerminal(list, tests.marker, terminal)
      if (found.state !== 'found') return this.givenUp(tests.marker, found.state, tests.startedAt) ? this.notStarted(run, 'Orca named no terminal of it') : undefined
      tests.terminalId = found.id
      await this.ctx.save(run)
    }
    const late = now - tests.startedAt > DELIVER_LIMITS.runMs
    const seen = await this.look(tests.terminalId, tests.marker, list, (lines) => outcomeOf(lines, tests.marker) !== null, late)
    if (seen === null) return
    if (!tests.began) {
      if (seen.state === 'unknown') return this.notStarted(run, 'Orca did not tell of its terminal')
      // Gone already: what Orca keeps of a terminal that ended by itself (task #157) may show that the tests began.
      if (!Delivery.began(seen, [tests.marker])) {
        if (seen.state === 'closed') return this.notStarted(run, 'its terminal is gone')
        if (now - tests.startedAt <= DELIVER_LIMITS.startMs) return
        return this.notStarted(run, `no mark of its start in ${minutes(DELIVER_LIMITS.startMs)}`)
      }
      tests.began = true
      await this.ctx.save(run)
      await this.comment(run, `🤖 Полные тесты на \`${short(tests.sha)}\`: \`${tests.command}\` в терминале «${terminal}» рабочего места задачи (${run.owner}).`)
    }
    if (seen.state === 'closed') return this.testsClosed(run)
    let outcome = seen.state === 'open' ? outcomeOf(seen.lines, tests.marker) : null
    if (outcome === null) {
      if (!late) return
      tests.detail = `тесты не закончились за ${minutes(DELIVER_LIMITS.runMs)}`
      outcome = 'failed'
    }
    tests.outcome = outcome
    tests.endedAt = now
    const took = minutes(now - tests.startedAt)
    if (outcome === 'failed') {
      // Its terminal stays: the comments point to its output.
      run.state = 'launched'
      await this.giveBack(run, tests.sha, run.handed?.digest ?? '', await this.red(run, tests))
      return
    }
    // Green: the commit must still be the head of the workspace and of the branch on origin.
    const head = run.path ? (await this.git(run.path, ['rev-parse', 'HEAD'])).stdout.trim() : ''
    const remote = await this.originSha(run)
    if (head !== tests.sha || remote !== tests.sha) {
      run.state = 'launched'
      await this.ctx.save(run)
      await this.comment(run, `🤖 Полные тесты на \`${short(tests.sha)}\` зелёные (${took}), но ветка ушла дальше (${short(remote ?? head)}): жду новый отчёт агента — затем снова полные тесты и сверка.`)
      return
    }
    await this.comment(run, `🤖 Полные тесты на \`${short(tests.sha)}\` зелёные: \`${tests.command}\`, ${took}, терминал «${terminal}».`)
    await this.toMerge(run, tests.sha)
  }

  /**
   * The terminal of the tests was closed before their end (task #155), or ended by itself (task #157): no outcome, no
   * return to the agent. The first time on the commit they run again at once, in a new terminal, and the issue says so;
   * from the second time on the task waits for its owner, and runs them once the label is off (retest). The closing is kept
   * before anything else is done, by the mark of its run: a step that fails here is tried again on the next tick, the
   * closing counted once. A workspace that left the commit meanwhile has nothing to run again: the report of the new one
   * is waited for.
   */
  private async testsClosed(run: Run): Promise<void> {
    const { sha, marker, command } = run.tests as TestsRun
    const before = run.closings?.sha === sha ? run.closings : null
    const closings = before?.marker === marker ? before : { sha, times: (before?.times ?? 0) + 1, marker }
    if (closings !== before) {
      run.closings = closings
      await this.ctx.save(run)
      this.ctx.orca.log(`#${run.number}: the terminal of the full tests of ${short(sha)} was closed before their end (${closings.times})`)
    }
    const head = run.path ? (await this.git(run.path, ['rev-parse', 'HEAD'])).stdout.trim() : ''
    if (head !== sha) {
      if (head !== '') await this.comment(run, `🤖 Терминал тестов на \`${short(sha)}\` закрыли до их конца, а рабочее место уже на \`${short(head)}\`: жду новый отчёт агента — затем снова полные тесты и сверка.`)
      Object.assign(run, { tests: null, handed: null, state: 'launched' })
      return this.ctx.save(run)
    }
    if (closings.times > 1) {
      Object.assign(run, { tests: null, closings: { ...closings, again: true } })
      return this.ctx.block(run, closedAgainText(closings.times))
    }
    if (closings.told !== true) {
      await this.comment(run, `🤖 Терминал тестов закрыли до их конца, запускаю ещё раз на том же коммите \`${short(sha)}\`.`)
      run.closings = { ...closings, told: true }
      await this.ctx.save(run)
    }
    await this.startTests(run, sha, command)
  }

  /** Green tests of the commit: the check of the report and the merge. */
  private async toMerge(run: Run, sha: string): Promise<void> {
    run.state = 'merging'
    run.tries = 0
    run.merge = { sha, startedAt: this.ctx.now(), pr: run.merge?.sha === sha ? run.merge.pr : null, prUrl: null, at: null, commit: null }
    await this.ctx.save(run)
    await this.merge(run)
  }

  /** Why red tests go back to the agent: the same words for every hand-in of the commit. */
  private async red(run: Run, tests: TestsRun): Promise<Why> {
    const t = await this.t()
    const terminal = fill(t.testsTerminal, { number: run.number })
    const took = minutes((tests.endedAt ?? this.ctx.now()) - tests.startedAt)
    return {
      ru: `полные тесты на \`${short(tests.sha)}\` красные (\`${tests.command}\`, ${took}${tests.detail ? `; ${tests.detail}` : ''}) — их вывод в терминале «${terminal}» рабочего места задачи`,
      en: `the full tests (${tests.command}) failed at ${short(tests.sha)}${tests.detail ? ` (${tests.detail})` : ''}; their output is in the terminal «${terminal}» of this workspace. The plugin runs the full tests of a commit once: a new run needs a new commit of the branch`
    }
  }

  /** The line of the tests did not begin: its terminal is closed and the run dropped; the next hand-in of the commit
   *  (the next round) opens a new terminal, the shell asked again. After a closing on that commit the hand-in is the one
   *  already taken (retest): the agent may be gone since. */
  private async notStarted(run: Run, why: string): Promise<void> {
    const tests = run.tests as TestsRun
    if (tests.terminalId !== null) {
      await this.terminals.close(tests.terminalId).catch((error) => this.ctx.orca.log(`#${run.number}: terminal.close: ${reason(error)}`))
    }
    this.shells.forget(run.projectId)
    this.ctx.orca.log(`#${run.number}: the full tests of ${short(tests.sha)} did not begin (${why}): their terminal is closed, the next hand-in opens a new one`)
    if (run.closings?.sha === tests.sha) run.closings = { ...run.closings, again: true }
    run.tests = null
    run.handed = null
    run.state = 'launched'
    await this.ctx.save(run)
  }

  // --- back to the agent ---------------------------------------------------------------------------------------------

  /** The task goes back to its agent with the reason, or — after DELIVER_LIMITS.returns returns — to its owner. */
  private async giveBack(run: Run, sha: string, hash: string, why: Why): Promise<true> {
    await this.archive(run, sha)
    run.handed = { sha, digest: hash, turn: run.turns }
    run.state = 'launched'
    // The message starts a new turn of the agent: its next «done» is a new hand-in.
    run.agentState = 'working'
    if (run.returns >= DELIVER_LIMITS.returns) {
      await this.ctx.block(
        run,
        `🤖 Задача возвращалась агенту ${run.returns} раза, и снова: ${why.ru}. Дальше без вас не веду: посмотрите агента в рабочем месте «#${run.number} ${run.title}» и снимите метку \`agent:blocked\`.`
      )
      return true
    }
    run.returns += 1
    const message = `Agent Queue plugin: your work at ${short(sha)} goes back to you (${run.returns} of ${DELIVER_LIMITS.returns}): ${why.en}. Fix it, commit, push to ${run.branch} and write the report anew for the new head of the branch; the plugin then runs the full tests and checks the report again.`
    this.asks(run, message)
    await this.ctx.save(run)
    await this.comment(run, `🤖 Вернул задачу агенту (${run.returns} из ${DELIVER_LIMITS.returns}): ${why.ru}.`)
    await this.tell(run, message)
    return true
  }

  /** The task goes back to work with a message for its agent (task #167): kept in the run with that return — before the
   *  issue is told, so a restart in between loses nothing —, and since when: the agent's silence before it counts for
   *  nothing. */
  private asks(run: Run, message: string): void {
    Object.assign(run, { untold: message, given: null, askedAt: this.ctx.now(), standing: null, stall: null, interrupted: false })
  }

  /** The agent is asked to update its branch: the base moved on, or the branch conflicts with it. No return. */
  private async askUpdate(run: Run, sha: string, why: Why): Promise<void> {
    await this.archive(run, sha)
    run.updates += 1
    run.state = 'launched'
    run.handed = { sha, digest: run.handed?.digest ?? '', turn: run.turns }
    run.agentState = 'working'
    if (run.updates > DELIVER_LIMITS.updates) {
      await this.ctx.block(run, `🤖 Агента просили обновить ветку ${run.updates - 1} раз, и снова: ${why.ru}. Не вливаю: посмотрите ветку \`${run.branch}\` и снимите метку \`agent:blocked\`.`)
      return
    }
    const message = `Agent Queue plugin: ${why.en}. Update the branch: git fetch origin && git rebase origin/${run.base}, resolve the conflicts if any, run the tests, push with --force-with-lease to ${run.branch} and write the report anew for the new head; the plugin then runs the full tests and checks the report again. Nothing is merged before that.`
    this.asks(run, message)
    await this.ctx.save(run)
    await this.comment(run, `🤖 Попросил агента обновить ветку: ${why.ru}. Не вливаю: после обновления — новый полный прогон и сверка нового коммита.`)
    await this.tell(run, message)
  }

  /**
   * A message of the plugin for the task's agent (`row`: how Orca lists it now, asked when not given), to that same agent
   * and to no other (task #167). Typed into its chat when Orca takes it: only while the workspace the agent is in is the one
   * open in its window, which the plugin never switches. Orca refuses it: the same chat goes on with the message in a new
   * terminal, the former one closed first (`bring`) — unless the agent works, as a person wrote to it meanwhile: its
   * turn is never cut, the message waits for its end. The message is kept (`untold`) until the agent has it, and the next
   * round of the task gives it again (plugin/take.ts, due) when nothing came of it here: Orca did not say where the agent is,
   * does not list it now — then it goes on as an agent gone, with this message —, or its terminal did not close. An answer of
   * Orca that is lost leaves the attempt (`given`): the end of the chat tells then whether the message is there.
   */
  async tell(run: Run, message: string, row?: AgentNow | null): Promise<void> {
    if (!run.workspaceId) return
    if (run.untold !== message) this.asks(run, message)
    await this.ctx.save(run)
    const later = (why: string) => this.ctx.orca.log(`#${run.number}: ${why}: nothing is started beside its agent, a next round gives it the message`)
    let agent: AgentNow | null
    try {
      agent = row !== undefined ? row : await this.ctx.agent(run)
    } catch (error) {
      return later(reason(error))
    }
    if (agent === null) return later('Orca does not list its agent now')
    if (agent.terminalId === null) return later('Orca does not name the terminal of its agent')
    const { terminalId } = agent
    run.given = { at: this.ctx.now(), terminalId, typed: true, after: await this.ctx.lastMessage(terminalId) }
    await this.ctx.save(run)
    try {
      await this.send(terminalId, message)
      // Its next turn begins: whatever ended before is over.
      Object.assign(run, { terminalId, untold: null, given: null, askedAt: this.ctx.now(), agentState: 'working', stall: null, standing: null, interrupted: false })
      return this.ctx.save(run)
    } catch (error) {
      if ((error as { retryable?: unknown }).retryable === true) return later(`Orca did not answer whether the chat took the message (${reason(error)})`)
      this.ctx.orca.log(`#${run.number}: the chat of its agent did not take the message (${reason(error)})`)
    }
    run.given = null
    await this.ctx.save(run)
    if (inTurn(run, agent.state)) return later('its agent works')
    if (!(await this.ctx.bring(run, terminalId, message))) later('the terminal of its agent is still open')
  }

  // --- the review and the merge ----------------------------------------------------------------------------------------

  /** One merge of a project at a time on this computer. */
  private exclusive<T>(projectId: string, fn: () => Promise<T>): Promise<T> {
    const before = this.merging.get(projectId) ?? Promise.resolve()
    const next = before.then(fn, fn)
    const settled = next.then(
      () => undefined,
      () => undefined
    )
    this.merging.set(projectId, settled)
    return next
  }

  /** The review of the report, then the PR and its merge; again after a restart, never a second merge. */
  merge(run: Run): Promise<void> {
    return this.exclusive(run.projectId, () => this.mergeNow(run))
  }

  private async mergeNow(run: Run): Promise<void> {
    if (run.state !== 'merging' || !run.merge) return
    const sha = run.merge.sha
    // A PR merged already (a restart after the merge): only what follows the merge.
    const merged = await this.mergedPr(run)
    if (merged) return this.afterMerged(run, merged)
    const thread = await this.ctx.thread(run)
    if (thread.state !== 'OPEN') {
      this.ctx.orca.log(`#${run.number} was closed before its merge: nothing merged`)
      return this.ctx.forget(run)
    }
    if (thread.labels.includes(LABEL_BLOCKED) || this.ctx.leader(thread) !== run.owner) {
      this.ctx.orca.log(`#${run.number} is blocked or led by another now: nothing merged`)
      return
    }
    // The review against the task now.
    const report = await this.ctx.readReport(run)
    if (report === null || (report.value as { sha?: unknown })?.sha !== sha) {
      run.state = 'launched'
      await this.ctx.save(run)
      await this.comment(run, `🤖 Отчёт агента сменился после полных тестов на \`${short(sha)}\`: не вливаю — жду его отчёт заново, затем снова полные тесты и сверка.`)
      return
    }
    const reading = readThread(
      thread.body,
      thread.comments.map((c) => ({ author: c.author, body: c.body, createdAt: c.createdAt })),
      thread.author
    )
    const problems = reportProblems(report.value, reading, run.number, sha)
    if (problems.length > 0) {
      run.merge = null
      return void (await this.giveBack(run, sha, digest(report.text), {
        ru: `отчёт не сходится с «Готово, когда» задачи: ${problems.join('; ')}`,
        en: `your report does not hold against «Готово, когда» of the task now: ${problems.join('; ')}`
      }))
    }
    if (run.reviewed?.sha !== sha) {
      run.reviewed = { sha, at: this.ctx.now() }
      await this.ctx.save(run)
      await this.comment(
        run,
        `🤖 Самопроверка: ${reading.points.length} из ${reading.points.length} пунктов на ${sha}${reading.picture ? ', сверено с картиной' : ''} — сверил плагин Agent Queue по отчёту агента и своему полному прогону.`
      )
    }
    // The branch, the base and the queue's settings, as `agent-queue merge` checks them.
    const fetched = await this.git(run.main, ['fetch', '--quiet', 'origin', `+refs/heads/${run.base}:refs/remotes/origin/${run.base}`], 120_000)
    if (fetched.code !== 0) throw new Error(`git fetch origin ${run.base}: ${tail(fetched)}`)
    const remote = await this.originSha(run)
    if (remote !== sha) {
      return this.askUpdate(run, sha, {
        ru: `ветка \`${run.branch}\` на origin ушла с проверенного \`${short(sha)}\` (${remote === null ? 'её нет' : `теперь \`${short(remote)}\``})`,
        en: `the branch ${run.branch} on origin moved from the tested ${short(sha)} (${remote === null ? 'it is gone' : `now ${short(remote)}`}): write the report for the head you want merged`
      })
    }
    const ancestor = await this.git(run.main, ['merge-base', '--is-ancestor', `refs/remotes/origin/${run.base}`, sha])
    if (ancestor.code === 1) return this.askUpdate(run, sha, await this.baseMoved(run, sha))
    if (ancestor.code !== 0) throw new Error(`git merge-base: ${tail(ancestor)}`)
    // Without renames: a file renamed into .agent-queue/task-rules.md is the change of the file it was, too.
    const touched = await this.git(run.main, ['diff', '--name-only', '--no-renames', `refs/remotes/origin/${run.base}...${sha}`, '--', ':(top,literal,icase).agent-queue'])
    if (touched.code !== 0) throw new Error(`git diff: ${tail(touched)}`)
    // A task labelled agent:readiness («Рабочее место для ИИ», task #125) may change .agent-queue/task-rules.md; while
    // the config of the base branch names no command of the full tests (task #132), it and the first task of an empty
    // project may also write that command into tests.full of .agent-queue/config.json — and nothing else of it — and
    // the first task may change task-rules.md too. The rest of .agent-queue/ is the owner's.
    run.readiness = isReadinessTask(thread.labels)
    const changed = touched.stdout.trim() === '' ? [] : touched.stdout.trim().split(/\r?\n/)
    const allowed = changed.length === 0 ? true : await this.queueChangeAllowed(run, sha, changed)
    if (!allowed) {
      const files = changed.join(', ')
      return this.ctx.block(run, `🤖 Ветка меняет настройки очереди (${files}): их меняет только владелец. Не вливаю — уберите эти изменения из ветки или решите сами, затем снимите метку \`agent:blocked\`.`)
    }
    // The PR, its body with the section «Самопроверка», ready; then the merge bound to the tested commit.
    const pr = await this.pullRequest(run, sha, report.value as Record<string, unknown>)
    if (pr === null) return
    const mergedNow = await this.gh(run, ['pr', 'merge', String(pr.number), '--repo', run.repo, '--merge', '--match-head-commit', sha])
    const after = await this.prView(run, pr.number)
    if (after.state === 'MERGED') return this.afterMerged(run, after)
    if (mergedNow.code !== 0) {
      // The head or the base moved under the merge: the next round finds it; anything else is tried again, then blocked.
      run.tries += 1
      if (run.tries >= DELIVER_LIMITS.tries)
        return this.ctx.block(run, `🤖 PR #${pr.number} не влит: ${tail(mergedNow)} (${run.tries} попытки). Посмотрите PR и снимите метку \`agent:blocked\`.`)
      await this.ctx.save(run)
      this.ctx.orca.log(`#${run.number}: gh pr merge refused: ${tail(mergedNow)}`)
    }
  }

  /** Whether the branch may change these files of .agent-queue/ (task #125, task #132). */
  private async queueChangeAllowed(run: Run, sha: string, changed: string[]): Promise<boolean> {
    const preparing = run.readiness === true || run.prepares === true
    if (!preparing) return false
    const base = await this.git(run.main, ['show', `refs/remotes/origin/${run.base}:${CONFIG_PATH}`], 30_000)
    if (base.code !== 0) throw new Error(`git show origin/${run.base}:${CONFIG_PATH}: ${tail(base)}`)
    const noCommand = testsOf(base.stdout) === ''
    for (const file of changed) {
      if (file === TASK_RULES && (run.readiness === true || noCommand)) continue
      if (file === CONFIG_PATH && noCommand) {
        const branch = await this.git(run.main, ['show', `${sha}:${CONFIG_PATH}`], 30_000)
        if (branch.code === 0 && configChange(base.stdout, branch.stdout) === 'tests') continue
      }
      return false
    }
    return true
  }

  /** The reason to update the branch: the base moved on, with the files of a conflict when merging it conflicts. */
  private async baseMoved(run: Run, sha: string): Promise<Why> {
    const tree = await this.git(run.main, ['merge-tree', '--write-tree', '--name-only', '--no-messages', `refs/remotes/origin/${run.base}`, sha])
    const files =
      tree.code === 1
        ? [...new Set(tree.stdout.split(/\r?\n/).slice(1).map((l) => l.trim()).filter((l) => l !== ''))]
        : []
    const list = files.slice(0, 10).join(', ') + (files.length > 10 ? ` и ещё ${files.length - 10}` : '')
    return files.length > 0
      ? {
          ru: `ветка конфликтует с \`${run.base}\`, ушедшей вперёд после \`${short(sha)}\` (конфликт в ${list})`,
          en: `the branch conflicts with origin/${run.base}, which moved on after ${short(sha)} (conflicts in ${list})`
        }
      : {
          ru: `база \`${run.base}\` ушла вперёд после \`${short(sha)}\``,
          en: `the base origin/${run.base} moved on after ${short(sha)}`
        }
  }

  private async prView(run: Run, number: number): Promise<{ number: number; url: string; state: string; headRefOid: string; baseRefName: string; commit: string | null }> {
    const out = await this.ghOk(run, ['pr', 'view', String(number), '--repo', run.repo, '--json', 'number,url,state,headRefOid,baseRefName,mergeCommit'])
    const v = JSON.parse(out) as { number: number; url: string; state: string; headRefOid: string; baseRefName: string; mergeCommit?: { oid?: string } | null }
    return { number: v.number, url: v.url, state: v.state, headRefOid: v.headRefOid, baseRefName: v.baseRefName, commit: v.mergeCommit?.oid ?? null }
  }

  /** The task's PR merged already (by an earlier try of this computer), or null. */
  private async mergedPr(run: Run) {
    if (run.merge?.pr == null) return null
    const pr = await this.prView(run, run.merge.pr)
    return pr.state === 'MERGED' ? pr : null
  }

  /** The open PR of the task's branch with the body the plugin writes, made when there is none; ready for the merge. */
  private async pullRequest(run: Run, sha: string, report: Record<string, unknown>): Promise<{ number: number } | null> {
    const t = await this.t()
    const command = run.tests?.sha === sha ? run.tests.command : '—'
    const section = selfCheckSection(report, `\`${command}\` — зелёный, плагин Agent Queue`)
    const log = await this.git(run.main, ['log', '--reverse', '--format=%s', `refs/remotes/origin/${run.base}..${sha}`])
    const common = await this.git(run.main, ['rev-parse', '--path-format=absolute', '--git-common-dir'])
    if (common.code !== 0) throw new Error(`git rev-parse --git-common-dir: ${tail(common)}`)
    const file = `${common.stdout.trim()}/agent-queue/issue-${run.number}/pr-body.md`
    const body = prBody({
      number: run.number,
      title: run.title,
      subjects: log.code === 0 ? log.stdout.split(/\r?\n/).filter((l) => l.trim() !== '').slice(0, 30) : [],
      command,
      sha,
      section,
      terminal: fill(t.testsTerminal, { number: run.number })
    })
    await this.ctx.sys.writeText(file, body)
    const listed = JSON.parse(
      await this.ghOk(run, ['pr', 'list', '--repo', run.repo, '--head', run.branch, '--state', 'open', '--json', 'number,url,isDraft,baseRefName'])
    ) as { number: number; url: string; isDraft: boolean; baseRefName: string }[]
    let pr = listed[0]
    if (!pr) {
      const url = lastLine(await this.ghOk(run, ['pr', 'create', '--repo', run.repo, '--base', run.base, '--head', run.branch, '--title', run.title, '--body-file', file]))
      const number = Number(/\/pull\/([0-9]+)/.exec(url)?.[1])
      if (!Number.isFinite(number)) throw new Error(`gh pr create: no PR in its answer (${url})`)
      pr = { number, url, isDraft: false, baseRefName: run.base }
      await this.comment(run, `🤖 PR #${number}: ${url}`)
    } else {
      if (pr.baseRefName !== run.base) {
        await this.ctx.block(run, `🤖 PR #${pr.number} ветки \`${run.branch}\` направлен в \`${pr.baseRefName}\`, а не в \`${run.base}\`: не вливаю. Поправьте базу PR и снимите метку \`agent:blocked\`.`)
        return null
      }
      await this.ghOk(run, ['pr', 'edit', String(pr.number), '--repo', run.repo, '--body-file', file])
      if (pr.isDraft) await this.ghOk(run, ['pr', 'ready', String(pr.number), '--repo', run.repo])
    }
    run.merge = { ...(run.merge as MergeRun), pr: pr.number, prUrl: pr.url }
    await this.ctx.save(run)
    return { number: pr.number }
  }

  /** The PR is MERGED: checked as the tested commit into the base, which origin's base contains; then the branch, the
   *  issue, and the steps after the merge. */
  private async afterMerged(run: Run, pr: { number: number; url: string; headRefOid: string; baseRefName: string; commit: string | null }): Promise<void> {
    const sha = (run.merge as MergeRun).sha
    if (pr.headRefOid !== sha || pr.baseRefName !== run.base) {
      return this.ctx.block(
        run,
        `🤖 PR #${pr.number} влит, но не как проверенный коммит в \`${run.base}\`: его голова \`${short(pr.headRefOid)}\`, база \`${pr.baseRefName}\` (проверен \`${short(sha)}\`). Ветку и задачу не трогаю — посмотрите сами.`
      )
    }
    let contains = false
    for (let i = 0; i < 3 && !contains; i++) {
      if (i > 0) await this.ctx.wait(2000)
      await this.git(run.main, ['fetch', '--quiet', 'origin', `+refs/heads/${run.base}:refs/remotes/origin/${run.base}`], 120_000)
      contains = (await this.git(run.main, ['merge-base', '--is-ancestor', sha, `refs/remotes/origin/${run.base}`])).code === 0
    }
    if (!contains) throw new Error(`origin/${run.base} does not contain ${sha} yet`)
    run.merge = { ...(run.merge as MergeRun), pr: pr.number, prUrl: pr.url, at: run.merge?.at ?? this.ctx.now(), commit: pr.commit }
    run.state = 'merged'
    await this.ctx.save(run)
    if (run.readiness === true || run.prepares === true) {
      await this.ctx.readinessMerged?.(run, (run.merge as MergeRun).at ?? this.ctx.now()).catch((error: unknown) => this.ctx.orca.log(`#${run.number}: the readiness was not fixed: ${reason(error)}`))
    }
    await this.close(run)
  }

  /** After the confirmed merge: the branch, the issue, then the steps after the merge. Again after a restart: what is
   *  done already is not done twice. */
  async close(run: Run): Promise<void> {
    const merge = run.merge as MergeRun
    const sha = merge.sha
    // The branch goes only while it is still at the tested commit.
    const remote = await this.originSha(run)
    let branchDeleted: boolean | string = true
    if (remote === sha) {
      const deleted = await this.git(run.main, ['push', `--force-with-lease=refs/heads/${run.branch}:${sha}`, 'origin', '--delete', run.branch], 120_000)
      branchDeleted = deleted.code === 0 ? true : tail(deleted)
    } else if (remote !== null) branchDeleted = `она ушла дальше проверенного коммита (\`${short(remote)}\`) — оставлена`
    // The issue: closed by `Closes #N`, otherwise by the plugin; agent:in-progress off.
    let state = (await this.ctx.thread(run)).state
    for (let i = 0; i < 2 && state !== 'CLOSED'; i++) {
      await this.ctx.wait(3000)
      state = (await this.ctx.thread(run)).state
    }
    if (state !== 'CLOSED') {
      await this.ghOk(run, [
        'issue', 'close', String(run.number), '--repo', run.repo, '--comment',
        `🤖 Задачу закрыл плагин Agent Queue: PR #${merge.pr} влит (merge-коммит \`${short(merge.commit ?? '')}\`), а \`Closes #${run.number}\` её не закрыл.`
      ])
    }
    await this.gh(run, ['issue', 'edit', String(run.number), '--repo', run.repo, '--remove-label', LABEL_ACTIVE])
    await this.startAfter(run, branchDeleted)
  }

  // --- after the merge -------------------------------------------------------------------------------------------------

  /** The main checkout moves forward as sync-main of the kit moves it; nothing else of it changes. */
  private async moveMain(run: Run): Promise<{ action: MainAction; branch: string | null; old: string | null; next: string | null; why: string | null }> {
    const main = run.main
    const fetched = await this.git(main, ['fetch', '--quiet', 'origin', `+refs/heads/${run.base}:refs/remotes/origin/${run.base}`], 120_000)
    if (fetched.code !== 0) return { action: 'failed', branch: null, old: null, next: null, why: `git fetch: ${tail(fetched)}` }
    const branch = (await this.git(main, ['branch', '--show-current'])).stdout.trim()
    const oldR = await this.git(main, ['rev-parse', '--verify', '-q', `refs/heads/${run.base}`])
    const target = (await this.git(main, ['rev-parse', '--verify', '-q', `refs/remotes/origin/${run.base}`])).stdout.trim()
    if (oldR.code !== 0) return { action: 'failed', branch, old: null, next: null, why: `в основной копии нет ветки \`${run.base}\`` }
    const old = oldR.stdout.trim()
    const isAncestor = async () => (await this.git(main, ['merge-base', '--is-ancestor', old, target])).code === 0
    if (branch !== run.base) {
      if (old === target) return { action: 'up-to-date', branch, old, next: old, why: null }
      if (!(await isAncestor())) return { action: 'diverged', branch, old, next: old, why: null }
      const moved = await this.git(main, ['fetch', '--quiet', '.', `refs/remotes/origin/${run.base}:refs/heads/${run.base}`])
      if (moved.code !== 0) return { action: 'failed', branch, old, next: old, why: tail(moved) }
      return { action: 'ref-only', branch, old, next: target, why: null }
    }
    const status = await this.git(main, ['status', '--porcelain'])
    if (status.code !== 0) return { action: 'failed', branch, old, next: old, why: `git status: ${tail(status)}` }
    if (status.stdout.trim() !== '') return { action: 'dirty', branch, old, next: old, why: null }
    if (old === target) return { action: 'up-to-date', branch, old, next: old, why: null }
    if (!(await isAncestor())) return { action: 'diverged', branch, old, next: old, why: null }
    const ff = await this.git(main, ['merge', '--ff-only', '--quiet', target], 300_000)
    if (ff.code !== 0) return { action: 'failed', branch, old, next: old, why: `git merge --ff-only: ${tail(ff)}` }
    return { action: 'pulled', branch, old, next: target, why: null }
  }

  /** The update of the main checkout, the plan of the steps after the merge, and their terminal. */
  private async startAfter(run: Run, branchDeleted: boolean | string): Promise<void> {
    const moved = await this.moveMain(run)
    // Decided as usual: pulled with the config read and every condition decided, or on the base at the merge already.
    // Not updated, another branch, not clean, diverged, the config not read: no steps, and that is no green.
    const plan = { steps: [] as string[], notes: [] as string[], decided: moved.action === 'up-to-date' && moved.branch === run.base }
    if (moved.action === 'pulled' && moved.old && moved.next) {
      const config = await this.config(run)
      if (config.ok) Object.assign(plan, await afterMergePlan(this.ctx.sys, run.main, moved.old, moved.next, config.afterMerge))
      else plan.notes.push(`⚠ шаги после слияния не решены: конфиг базовой ветки не прочитан (${config.why})`)
    }
    const after: AfterRun = {
      startedAt: this.ctx.now(),
      action: moved.action,
      branch: moved.branch,
      old: moved.old,
      new: moved.next,
      steps: plan.steps,
      notes: moved.why ? [...plan.notes, `⚠ основная копия: ${moved.why}`] : plan.notes,
      index: 0,
      terminalId: null,
      shell: null,
      marker: null,
      from: 0,
      began: false,
      opens: 0,
      sentAt: null,
      typed: null,
      failed: [],
      removal: 'pending',
      removalDetail: null,
      branchDeleted,
      endedAt: null,
      planned: plan.decided
    }
    run.after = after
    await this.ctx.save(run)
    await this.openAfter(run)
  }

  /** The workspace of the main checkout in Orca, or undefined. */
  private async mainWorkspace(run: Run): Promise<{ id: string } | undefined> {
    const { workspaces } = await this.ctx.orca.host.call('workspace.list', {})
    const norm = (p: string) => {
      const n = p.replace(/\\/g, '/').replace(/\/+$/, '')
      return this.ctx.sys.platform === 'win32' ? n.toLowerCase() : n
    }
    return workspaces.find((w) => (w.projectId ?? null) === run.projectId && norm(w.path) === norm(run.main))
  }

  /**
   * Opens the terminal of the main checkout «После слияния #N · плагин» with the line of the steps from the one
   * followed now, then the removal of the task's workspace (Orca refuses it from a terminal of that very workspace) —
   * or ends when nothing is left. The record of the terminal is kept before it opens: when `terminal.create` errs, or
   * the worker stops in between, followAfter looks for the terminal by its mark. The main checkout not found in Orca
   * ends the steps after the merge, as not run.
   */
  private async openAfter(run: Run): Promise<void> {
    const after = run.after as AfterRun
    if (after.removal === 'pending' && !run.path) {
      after.removal = 'skipped'
      after.removalDetail = 'путь рабочего места не известен'
    }
    const removal = after.removal === 'pending' || after.removal === 'running' ? run.path : null
    if (after.index >= after.steps.length && removal === null) return this.finishAfter(run)
    let main: { id: string } | undefined
    let shell: Shell
    try {
      main = await this.mainWorkspace(run)
      if (!main) {
        after.failed.push(...after.steps.slice(after.index))
        after.index = after.steps.length
        after.notes.push('⚠ в Orca нет рабочего места основной копии: шаги после слияния не запущены')
        after.removal = 'skipped'
        after.removalDetail = 'нет рабочего места основной копии в Orca'
        return this.finishAfter(run)
      }
      shell = await this.shells.of(run.projectId, main.id)
    } catch (error) {
      return this.notOpened(run, reason(error))
    }
    if (removal !== null && after.opens === 0) await this.ctx.closeMoved(run)
    const marker = newMarker()
    Object.assign(after, { terminalId: null, shell, marker, from: after.index, began: false, opens: after.opens + 1, sentAt: this.ctx.now(), typed: null, openError: null })
    if (removal !== null) after.removal = 'running'
    await this.ctx.save(run)
    const t = await this.t()
    try {
      after.terminalId = await this.terminals.create(main.id, fill(t.afterTerminal, { number: run.number }), afterLine(after.steps, after.index, removal, run.main, shell, marker))
    } catch (error) {
      after.openError = reason(error)
      this.ctx.orca.log(`#${run.number}: the terminal of the steps after the merge did not answer (${after.openError}): it is looked for by the mark of its line`)
    }
    await this.ctx.save(run)
  }

  /** No terminal of the main checkout for the steps after the merge: the steps left are written as not run. */
  private async notOpened(run: Run, why: string): Promise<void> {
    const after = run.after as AfterRun
    after.failed.push(...after.steps.slice(after.index))
    after.index = after.steps.length
    after.notes.push(`⚠ терминал основной копии не открылся (${why}): шаги после слияния не запущены`)
    after.removal = 'skipped'
    after.removalDetail = `терминал основной копии не открылся (${why})`
    return this.finishAfter(run)
  }

  /** The mark of step `i` (steps.length: the removal) in the terminal of the steps now. */
  private static markOf(after: AfterRun, i: number): string {
    if (after.typed) return after.typed
    return i < after.steps.length ? `${after.marker}-${i}` : `${after.marker}-rm`
  }

  /** Reads the outcomes of the steps after the merge in their terminal, in order, then the removal of the workspace. */
  private async followAfter(run: Run): Promise<void> {
    const after = run.after as AfterRun
    const now = this.ctx.now()
    const since = after.sentAt ?? after.startedAt
    if (!after.marker) return this.openAfter(run)
    const list = async () => this.terminals.list((await this.mainWorkspace(run))?.id ?? null)
    if (!after.terminalId) {
      // Kept before Orca answered (its answer lost, or the worker stopped in between): the terminal holding the mark.
      const found = await this.findTerminal(list, after.marker, fill((await this.t()).afterTerminal, { number: run.number }))
      if (found.state !== 'found') {
        // Not there a minute later: it never opened, or was closed since, its line maybe run — never another one.
        if (!this.givenUp(after.marker, found.state, since)) return
        const what = `не открылся или закрыт${after.openError ? ` (${after.openError})` : ''}`
        if (after.openError) after.notes.push(`⚠ терминал основной копии ${what}: шаги после слияния без подтверждённого результата`)
        return this.afterClosed(run, what)
      }
      Object.assign(after, { terminalId: found.id, openError: null })
      await this.ctx.save(run)
    }
    const last = Delivery.markOf(after, after.removal === 'running' ? after.steps.length : after.steps.length - 1)
    const read = await this.look(after.terminalId as string, after.marker, list, (lines) => outcomeOf(lines, last) !== null, now - since > DELIVER_LIMITS.runMs)
    if (read === null) return
    if (read.state === 'unknown') return this.afterClosed(run, 'не читается')
    // Gone: the outcomes in what Orca keeps of a terminal that ended by itself (task #157) count, the rest have none.
    const closed = read.state === 'closed'
    if (!after.began) {
      const marks = [after.marker, ...Array.from({ length: after.steps.length + 1 - after.index }, (_, k) => Delivery.markOf(after, after.index + k))]
      if (!Delivery.began(read, marks)) {
        if (closed) return this.afterClosed(run, 'закрыт')
        if (now - since <= DELIVER_LIMITS.startMs) return
        return this.afterNotStarted(run)
      }
      after.began = true
      await this.ctx.save(run)
    }
    let moved = false
    for (;;) {
      const i = after.index
      if (i >= after.steps.length && after.removal !== 'running') return this.finishAfter(run)
      let outcome = outcomeOf(read.lines, Delivery.markOf(after, i))
      // A later mark there: this one went out of the lines a read gives — its step ended, its outcome unknown.
      if (outcome === null && !after.typed) {
        for (let j = i + 1; j <= after.steps.length && outcome === null; j++) if (outcomeOf(read.lines, Delivery.markOf(after, j)) !== null) outcome = 'failed'
      }
      if (outcome === null) {
        if (closed) return this.afterClosed(run, 'закрыт')
        if (now - (after.sentAt ?? after.startedAt) <= DELIVER_LIMITS.runMs) return moved ? this.ctx.save(run) : undefined
        outcome = 'failed'
      }
      if (i < after.steps.length) {
        if (outcome === 'failed') after.failed.push(after.steps[i])
        after.index += 1
        after.sentAt = now
        moved = true
        // An older version typed this one step alone: the steps after it, and the removal, get a terminal of their own.
        if (after.typed) return this.openAfter(run)
        continue
      }
      const gone = !(await this.ctx.orca.host.call('workspace.list', {})).workspaces.some((w) => w.id === run.workspaceId)
      after.removal = outcome === 'passed' && gone ? 'done' : 'failed'
      if (after.removal === 'failed') after.removalDetail = 'Orca не убрала его: ответ — в терминале «После слияния»'
      return this.finishAfter(run)
    }
  }

  /** The terminal of the steps was closed before their end — or before the plugin saw them begin (task #155): the steps
   *  not seen through count as failed, the workspace as not removed; nothing is run again. `what` became of it. */
  private async afterClosed(run: Run, what: string): Promise<void> {
    const after = run.after as AfterRun
    after.failed.push(...after.steps.slice(after.index))
    after.index = after.steps.length
    if (after.removal === 'running') {
      after.removal = 'failed'
      after.removalDetail = `терминал основной копии ${what}`
    }
    return this.finishAfter(run)
  }

  /** The line of the steps did not begin in an open terminal: it is closed and another opened — DELIVER_LIMITS.tries
   *  terminals at most, then the steps not run are written as failed. */
  private async afterNotStarted(run: Run): Promise<void> {
    const after = run.after as AfterRun
    if (after.terminalId !== null) {
      await this.terminals.close(after.terminalId).catch((error) => this.ctx.orca.log(`#${run.number}: terminal.close: ${reason(error)}`))
    }
    this.shells.forget(run.projectId)
    this.ctx.orca.log(`#${run.number}: the steps after the merge did not begin in their terminal (${after.opens} of ${DELIVER_LIMITS.tries}): it is closed`)
    Object.assign(after, { terminalId: null, marker: null, began: false })
    if (after.opens < DELIVER_LIMITS.tries) {
      await this.ctx.save(run)
      return this.openAfter(run)
    }
    after.failed.push(...after.steps.slice(after.index))
    after.index = after.steps.length
    after.notes.push(`⚠ терминал основной копии не принял команду (она не началась за ${minutes(DELIVER_LIMITS.startMs)})`)
    if (after.removal === 'running' || after.removal === 'pending') {
      after.removal = 'skipped'
      after.removalDetail = 'терминал основной копии не принял команду'
    }
    return this.finishAfter(run)
  }

  /** All green after the merge: the steps decided as usual, none failed or left not run, the workspace removed, and a
   *  terminal of them there. */
  private static green(after: AfterRun): boolean {
    return after.planned === true && after.failed.length === 0 && after.index >= after.steps.length && after.removal === 'done' && after.terminalId !== null
  }

  /** Closes the terminal of steps that are all green, once; a close Orca refuses is in the log, the terminal stays. */
  private async closeAfter(run: Run): Promise<void> {
    const after = run.after as AfterRun
    if (after.tab !== 'close') return
    if (after.terminalId !== null) {
      await this.terminals
        .close(after.terminalId)
        .catch((error) => this.ctx.orca.log(`#${run.number}: the terminal of the steps after the merge was not closed: ${reason(error)}`))
    }
    after.tab = 'closed'
    await this.ctx.save(run)
  }

  /** The end: the terminal of the steps closed when all is green (kept first, with the outcomes of the steps), the
   *  notification «#N влито» and the final comment; the run stays, as merged, for the panel. */
  private async finishAfter(run: Run): Promise<void> {
    const after = run.after as AfterRun
    after.endedAt = this.ctx.now()
    after.tab = Delivery.green(after) ? 'close' : 'keep'
    await this.ctx.save(run)
    if (after.tab === 'close') await this.closeAfter(run)
    const t = await this.t()
    const merge = run.merge as MergeRun
    const skipped = after.action !== 'pulled' && after.action !== 'up-to-date'
    const mainLine: Record<MainAction, string> = {
      pulled: `обновлена до \`${short(after.new ?? '')}\` (fast-forward)`,
      'up-to-date': `уже на \`${short(after.new ?? '')}\``,
      'ref-only': `она на ветке \`${after.branch}\`: обновлена только ссылка \`${run.base}\` (до \`${short(after.new ?? '')}\`), шаги после слияния не выполнялись`,
      dirty: `в ней незакоммиченные изменения: не обновлена (обновлена только \`origin/${run.base}\`), шаги после слияния не выполнялись`,
      diverged: `её \`${run.base}\` разошлась с \`origin/${run.base}\`: не обновлена, шаги после слияния не выполнялись`,
      failed: 'не обновлена (ошибка ниже), шаги после слияния не выполнялись'
    }
    const steps =
      after.steps.length === 0
        ? 'шагов нет'
        : after.steps.map((s) => (after.failed.includes(s) ? `⚠ \`${s}\` — упала` : `\`${s}\` — выполнена`)).join('; ')
    const removal =
      after.removal === 'done'
        ? `Рабочее место задачи «#${run.number} ${run.title}» убрано (Orca, \`orca worktree rm --run-hooks\`).`
        : `⚠ Рабочее место задачи «#${run.number} ${run.title}» не убрано: ${after.removalDetail ?? after.removal} — уберите его в Orca.`
    const lines = [
      `🤖 Влито: PR #${merge.pr} (merge-коммит \`${short(merge.commit ?? '')}\`) в \`${run.base}\` — плагин Agent Queue (${run.owner}).`,
      '',
      `- Полные тесты на \`${short(merge.sha)}\` зелёные, самопроверка сверена с «Готово, когда».`,
      `- Основная копия: ${mainLine[after.action]}.`,
      `- После слияния: ${steps}.`,
      ...after.notes.map((n) => `- ${n}`),
      after.branchDeleted === true ? `- Ветка \`${run.branch}\` удалена.` : `- ⚠ Ветка \`${run.branch}\` не удалена: ${after.branchDeleted}.`,
      `- ${removal}`,
      ...(run.picture ? [`- Картина не удалялась: удалить или оставить — решает владелец в панели артефактов Orca.`] : [])
    ]
    try {
      await this.comment(run, lines.join('\n'))
    } catch (error) {
      this.ctx.orca.log(`#${run.number}: the final comment was not posted: ${reason(error)}`)
    }
    const notes = [
      skipped ? fill(t.notifySkipped, { base: run.base }) : '',
      after.failed.length > 0 ? fill(t.notifyFailed, { count: after.failed.length }) : '',
      after.removal === 'done' ? '' : t.notifyNotRemoved
    ].filter((n) => n !== '')
    try {
      await this.ctx.orca.host.call('notifications.show', {
        title: fill(t.notifyMerged, { number: run.number }),
        body: [run.title, ...notes].join(' · ')
      })
    } catch (error) {
      this.ctx.orca.log(`#${run.number}: the notification was not shown: ${reason(error)}`)
    }
  }
}
