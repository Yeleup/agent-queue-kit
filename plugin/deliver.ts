// Steps 4–6 of a task the plugin runs (task 5 of the set, screen A3 of the picture): what the kit's agent did with
// `agent-queue merge` and steps 7–9 of the skill, the plugin does itself, on Linux, macOS and Windows alike.
//
//   hand-in   the agent's status is «done» (`agent.status.changed`, `agents.list`) and its report is fresh: the file
//             agent-queue/report.json of the workspace's git directory, in the format of the kit's self-check, whose
//             `sha` is the head of the branch. The workspace must be clean (files git ignores aside), its HEAD that
//             commit and the branch on origin too — otherwise the task goes back to the agent.
//   tests     the full tests of the config of the base branch (`tests.full`) on that commit, in a terminal of their
//             own «Тесты #N · плагин» in the task's workspace, where the owner sees them; their outcome is the exit code
//             of the command (the mark of plugin/check.ts). The start and the outcome are comments of the issue.
//   review    the report checked against «Готово, когда» of the task now, as the kit's self-check checks it
//             (plugin/selfcheck.ts): the same points by text, each met and with evidence, the comparison with exactly
//             the picture in force. The full run is the plugin's own, of the same commit.
//   merge     the PR (made when there is none) gets the section «Самопроверка» the plugin makes, and is merged as
//             `agent-queue merge` merges it: the branch on origin is the tested commit, the base its ancestor, the
//             branch leaves `.agent-queue/` alone, the review holds right before; `gh pr merge --merge
//             --match-head-commit <tested>`, then the PR checked MERGED at that commit into the base, which origin's base
//             contains; the branch deleted only while it is still at that commit; the issue closed once the merge is
//             confirmed (by `Closes #N`, or by the plugin).
//   after     the main checkout moves forward as the kit's sync-main moves it (on the base and clean: fast-forward; on
//             another branch: only the local ref of the base), the steps of `after_merge` that apply (`if_changed`,
//             `if_running`) run in the order of the config in a terminal of the main checkout «После слияния #N ·
//             плагин»; then Orca removes the task's workspace there (`orca worktree rm --run-hooks`), a notification
//             «#N влито» comes, and the issue gets the final comment with the notes and every step that failed.
//
// Red tests, a point not met, a workspace not clean or not pushed — the task goes back to its agent: the reason as a
// message typed into the agent's terminal and as a comment, and the report it handed in moves to the archive of attempts
// (agent-queue/attempts/ beside it: a report belongs to one attempt); after three returns the next failure blocks the task
// (agent:blocked: «Ждёт тебя»). A base that moved on, or a head of the branch that changed after the tests, is no return:
// the agent is asked to update its branch, and nothing is merged without a new green run and a new review of the new
// commit; a conflict with the base the same, and the comment names its files.
import { checkLine, newMarker, outcomeOf, quotePath, shellOf, type Shell } from './check.ts'
import { fill, texts, type Language } from './i18n.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, baseConfig, type AfterMergeStep } from './queue.ts'
import { readThread } from './sections.ts'
import { reportProblems, selfCheckSection } from './selfcheck.ts'
import type { RunResult, Sys } from './sys.ts'
import type { Host, Run, Thread } from './take.ts'

/** Returns to the agent before the next failure blocks; requests to update the branch before a block; how long the
 *  tests and a step after the merge may run; how long a new terminal's prompt is waited for. */
/** The report of the agent's self-check, in the git directory of the task's workspace, and the archive of the reports
 *  of earlier attempts beside it. */
export const REPORT_FILE = 'agent-queue/report.json'
export const ATTEMPTS_DIR = 'agent-queue/attempts'
export const DELIVER_LIMITS = { returns: 3, updates: 5, runMs: 6 * 3600_000, promptMs: 15_000, tries: 3 }

/** The plugin's run of the full tests of a commit, in its terminal of the task's workspace. */
export type TestsRun = {
  sha: string
  command: string
  terminalId: string
  marker: string
  startedAt: number
  endedAt: number | null
  outcome: 'passed' | 'failed' | null
  /** Why a run ended without the outcome of the command (too long, the terminal gone). */
  detail: string | null
}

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
  /** The step running now; steps.length — the removal of the workspace. */
  index: number
  terminalId: string | null
  shell: Shell | null
  marker: string | null
  /** When the command running now was typed. */
  sentAt: number | null
  failed: string[]
  removal: 'pending' | 'running' | 'done' | 'failed' | 'skipped'
  removalDetail: string | null
  /** The branch of the task on origin deleted, or why not. */
  branchDeleted: boolean | string
  endedAt: number | null
}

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
  /** The prompt that names the task's assignment, for an agent started anew. */
  prompt(run: Run): string
  /** Reads the report of the agent into run.report; its text and value, or null when there is none. */
  readReport(run: Run): Promise<{ text: string; value: unknown } | null>
  /** Forgets the run (its issue was closed without the merge). */
  forget(run: Run): Promise<void>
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

/** The steps of `after_merge` for the change old..new of the main checkout, as after_merge_plan of the kit decides
 *  them: a step with `if_changed` only when old..new changes one of its paths, with `if_running` only while a container
 *  of exactly that name runs (`docker ps`); its commands in order, its note. A condition that cannot be decided skips
 *  its step with a note. */
export async function afterMergePlan(sys: Sys, main: string, old: string, next: string, config: AfterMergeStep[]): Promise<{ steps: string[]; notes: string[] }> {
  const steps: string[] = []
  const notes: string[] = []
  let running: string[] | null | undefined
  for (const step of config) {
    if (Array.isArray(step.if_changed) && step.if_changed.length > 0) {
      const changed = await sys.run('git', ['diff', '--name-only', '--no-relative', old, next, '--', ...step.if_changed], { cwd: main, timeoutMs: 60_000 })
      if (changed.code !== 0) {
        notes.push(`⚠ шаг после слияния пропущен: не узнать, что изменилось (git diff: ${tail(changed)}) — ${what(step)}`)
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
      if (running === null || !running.includes(step.if_running)) continue
    }
    if (Array.isArray(step.run)) steps.push(...step.run)
    else if (typeof step.note === 'string') notes.push(step.note)
  }
  return { steps, notes }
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

  constructor(private readonly ctx: DeliverCtx) {}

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
    const config = await this.config(run)
    if (!config.ok) throw new Error(`the config of the base branch: ${config.why}`)
    if (config.tests.trim() === '') {
      await this.ctx.block(run, '🤖 В конфиге базовой ветки нет команды полных тестов (`tests.full`): без полного прогона задачу не вливаю. Добавьте её и снимите метку `agent:blocked`.')
      return true
    }
    run.handed = { sha, digest: hash, turn: run.turns }
    await this.startTests(run, sha, config.tests)
    return true
  }

  /** The commit of the task's branch on origin now, or null when it is not there. */
  private async originSha(run: Run): Promise<string | null> {
    const r = await this.git(run.main, ['ls-remote', 'origin', `refs/heads/${run.branch}`])
    if (r.code !== 0) throw new Error(`git ls-remote origin ${run.branch}: ${tail(r)}`)
    return /^([0-9a-f]{40})\s/.exec(r.stdout)?.[1] ?? null
  }

  /** Opens a terminal of a workspace and waits for its prompt: its id and the shell it runs. */
  private async terminal(workspaceId: string, title: string): Promise<{ terminalId: string; shell: Shell }> {
    const { terminalId } = await this.ctx.orca.host.call('terminal.create', { workspaceId, title })
    let lines: string[] = []
    const until = this.ctx.now() + DELIVER_LIMITS.promptMs
    for (let i = 0; i < 60; i++) {
      lines = (await this.ctx.orca.host.call('terminal.read', { terminalId, maxLines: 50 })).lines
      if (lines.some((l) => l.trim() !== '') || this.ctx.now() >= until) break
      await this.ctx.wait(250)
    }
    return { terminalId, shell: shellOf(lines, this.ctx.sys.platform) }
  }

  private async send(terminalId: string, text: string): Promise<void> {
    const { accepted } = await this.ctx.orca.host.call('terminal.sendText', { terminalId, text, enter: true })
    if (!accepted) throw new Error('the terminal did not take the command')
  }

  /** The full tests of the commit in their own terminal of the task's workspace. */
  private async startTests(run: Run, sha: string, command: string): Promise<void> {
    const t = await this.t()
    const title = fill(t.testsTerminal, { number: run.number })
    const { terminalId, shell } = await this.terminal(run.workspaceId as string, title)
    const marker = newMarker()
    await this.send(terminalId, bannerLine(fill(t.testsBanner, { sha: short(sha) }), command, null, run.main, shell, marker))
    run.tests = { sha, command, terminalId, marker, startedAt: this.ctx.now(), endedAt: null, outcome: null, detail: null }
    run.state = 'testing'
    await this.ctx.save(run)
    await this.comment(run, `🤖 Полные тесты на \`${short(sha)}\`: \`${command}\` в терминале «${title}» рабочего места задачи (${run.owner}).`)
  }

  // --- the tests going on ------------------------------------------------------------------------------------------------

  /** Follows what runs in a terminal of the task: its tests, or the steps after the merge. */
  async tick(run: Run): Promise<void> {
    if (run.state === 'testing' && run.tests && run.tests.outcome === null) return this.followTests(run)
    if (run.state === 'merged' && run.after && run.after.endedAt === null) return this.followAfter(run)
  }

  private async read(terminalId: string): Promise<string[] | null> {
    try {
      return (await this.ctx.orca.host.call('terminal.read', { terminalId, maxLines: 400 })).lines
    } catch {
      return null
    }
  }

  private async followTests(run: Run): Promise<void> {
    const tests = run.tests as TestsRun
    const lines = await this.read(tests.terminalId)
    const now = this.ctx.now()
    let outcome = lines === null ? null : outcomeOf(lines, tests.marker)
    if (outcome === null) {
      if (lines === null) tests.detail = 'терминал тестов закрыт до их конца'
      else if (now - tests.startedAt > DELIVER_LIMITS.runMs) tests.detail = `тесты не закончились за ${minutes(DELIVER_LIMITS.runMs)}`
      else return
      outcome = 'failed'
    }
    tests.outcome = outcome
    tests.endedAt = now
    const took = minutes(now - tests.startedAt)
    const t = await this.t()
    const terminal = fill(t.testsTerminal, { number: run.number })
    if (outcome === 'failed') {
      run.state = 'launched'
      await this.giveBack(run, tests.sha, run.handed?.digest ?? '', {
        ru: `полные тесты на \`${short(tests.sha)}\` красные (\`${tests.command}\`, ${took}${tests.detail ? `; ${tests.detail}` : ''}) — их вывод в терминале «${terminal}» рабочего места задачи`,
        en: `the full tests (${tests.command}) failed at ${short(tests.sha)}${tests.detail ? ` (${tests.detail})` : ''}; their output is in the terminal «${terminal}» of this workspace`
      })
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
    run.state = 'merging'
    run.tries = 0
    run.merge = { sha: tests.sha, startedAt: now, pr: run.merge?.sha === tests.sha ? run.merge.pr : null, prUrl: null, at: null, commit: null }
    await this.ctx.save(run)
    await this.merge(run)
  }

  // --- back to the agent ---------------------------------------------------------------------------------------------

  /** The task goes back to its agent with the reason, or — after DELIVER_LIMITS.returns returns — to its owner. */
  private async giveBack(run: Run, sha: string, hash: string, why: Why): Promise<boolean> {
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
    await this.ctx.save(run)
    await this.comment(run, `🤖 Вернул задачу агенту (${run.returns} из ${DELIVER_LIMITS.returns}): ${why.ru}.`)
    await this.tell(run, `Agent Queue plugin: your work at ${short(sha)} goes back to you (${run.returns} of ${DELIVER_LIMITS.returns}): ${why.en}. Fix it, commit, push to ${run.branch} and write the report anew for the new head of the branch; the plugin then runs the full tests and checks the report again.`)
    return true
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
    await this.ctx.save(run)
    await this.comment(run, `🤖 Попросил агента обновить ветку: ${why.ru}. Не вливаю: после обновления — новый полный прогон и сверка нового коммита.`)
    await this.tell(run, `Agent Queue plugin: ${why.en}. Update the branch: git fetch origin && git rebase origin/${run.base}, resolve the conflicts if any, run the tests, push with --force-with-lease to ${run.branch} and write the report anew for the new head; the plugin then runs the full tests and checks the report again. Nothing is merged before that.`)
  }

  /** A message typed into the agent's terminal; an agent whose terminal is gone is started again with it. */
  private async tell(run: Run, message: string): Promise<void> {
    if (!run.workspaceId) return
    // Only into a terminal where the agent runs: a terminal whose agent has exited holds a shell.
    const { agents } = await this.ctx.orca.host.call('agents.list', { workspaceId: run.workspaceId }).catch(() => ({ agents: [] as { terminalId: string | null }[] }))
    if (run.terminalId && agents.some((a) => a.terminalId === run.terminalId)) {
      try {
        await this.send(run.terminalId, message)
        return
      } catch (error) {
        this.ctx.orca.log(`#${run.number}: the agent's terminal did not take the message (${reason(error)}): the agent is started again with it`)
      }
    }
    const started = await this.ctx.orca.host.call('agent.launch', { workspaceId: run.workspaceId, agent: run.agent, prompt: `${message} ${this.ctx.prompt(run)}` })
    run.terminalId = started.terminalId
    run.sessionId = null
    run.agentState = 'working'
    await this.ctx.save(run)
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
    const touched = await this.git(run.main, ['diff', '--name-only', `refs/remotes/origin/${run.base}...${sha}`, '--', ':(top,literal,icase).agent-queue'])
    if (touched.code !== 0) throw new Error(`git diff: ${tail(touched)}`)
    if (touched.stdout.trim() !== '') {
      const files = touched.stdout.trim().split(/\r?\n/).join(', ')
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
    const plan = { steps: [] as string[], notes: [] as string[] }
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
      sentAt: null,
      failed: [],
      removal: 'pending',
      removalDetail: null,
      branchDeleted,
      endedAt: null
    }
    run.after = after
    await this.ctx.save(run)
    // A terminal of the main checkout: the steps, then the removal of the task's workspace (Orca refuses it from a
    // terminal of that very workspace).
    const { workspaces } = await this.ctx.orca.host.call('workspace.list', {})
    const norm = (p: string) => {
      const n = p.replace(/\\/g, '/').replace(/\/+$/, '')
      return this.ctx.sys.platform === 'win32' ? n.toLowerCase() : n
    }
    const main = workspaces.find((w) => (w.projectId ?? null) === run.projectId && norm(w.path) === norm(run.main))
    if (!main) {
      after.failed.push(...after.steps)
      after.notes.push('⚠ в Orca нет рабочего места основной копии: шаги после слияния не запущены')
      after.removal = 'skipped'
      after.removalDetail = 'нет рабочего места основной копии в Orca'
      return this.finishAfter(run)
    }
    try {
      const t = await this.t()
      const opened = await this.terminal(main.id, fill(t.afterTerminal, { number: run.number }))
      after.terminalId = opened.terminalId
      after.shell = opened.shell
    } catch (error) {
      after.failed.push(...after.steps)
      after.notes.push(`⚠ терминал основной копии не открылся (${reason(error)}): шаги после слияния не запущены`)
      after.removal = 'skipped'
      after.removalDetail = `терминал основной копии не открылся (${reason(error)})`
      return this.finishAfter(run)
    }
    await this.next(run)
  }

  /** Types the next command of the steps after the merge, or the removal of the workspace, or ends. */
  private async next(run: Run): Promise<void> {
    const after = run.after as AfterRun
    const shell = after.shell ?? 'posix'
    after.marker = newMarker()
    after.sentAt = this.ctx.now()
    let line: string
    if (after.index < after.steps.length) line = markedLine(after.steps[after.index], run.main, run.main, shell, after.marker)
    else if (after.removal === 'pending' && run.path) {
      after.removal = 'running'
      line = markedLine(`orca worktree rm --worktree ${quotePath(`path:${run.path}`, shell)} --run-hooks --json`, null, run.main, shell, after.marker)
    } else {
      if (after.removal === 'pending') {
        after.removal = 'skipped'
        after.removalDetail = 'путь рабочего места не известен'
      }
      return this.finishAfter(run)
    }
    try {
      await this.send(after.terminalId as string, line)
    } catch (error) {
      if (after.removal === 'running') {
        after.removal = 'failed'
        after.removalDetail = `терминал не принял команду (${reason(error)})`
      } else {
        after.failed.push(...after.steps.slice(after.index))
        after.index = after.steps.length
        after.notes.push(`⚠ терминал основной копии не принял команду (${reason(error)})`)
        after.removal = 'skipped'
        after.removalDetail = 'терминал основной копии не принял команду'
      }
      return this.finishAfter(run)
    }
    await this.ctx.save(run)
  }

  private async followAfter(run: Run): Promise<void> {
    const after = run.after as AfterRun
    if (!after.terminalId || !after.marker) return this.finishAfter(run)
    const lines = await this.read(after.terminalId)
    let outcome = lines === null ? null : outcomeOf(lines, after.marker)
    if (outcome === null) {
      if (lines !== null && this.ctx.now() - (after.sentAt ?? after.startedAt) <= DELIVER_LIMITS.runMs) return
      outcome = 'failed'
    }
    if (after.removal === 'running') {
      const gone = !(await this.ctx.orca.host.call('workspace.list', {})).workspaces.some((w) => w.id === run.workspaceId)
      after.removal = outcome === 'passed' && gone ? 'done' : 'failed'
      if (after.removal === 'failed') after.removalDetail = lines === null ? 'терминал основной копии закрыт' : 'Orca не убрала его: ответ — в терминале «После слияния»'
      return this.finishAfter(run)
    }
    if (outcome === 'failed') after.failed.push(after.steps[after.index])
    after.index += 1
    await this.next(run)
  }

  /** The end: the notification «#N влито» and the final comment; the run stays, as merged, for the panel. */
  private async finishAfter(run: Run): Promise<void> {
    const after = run.after as AfterRun
    after.endedAt = this.ctx.now()
    await this.ctx.save(run)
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
