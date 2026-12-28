// «Проверить запуском»: the full test command runs in a terminal of Orca in the main checkout of the project, where the
// owner sees it, and the panel learns how it ended — by the exit code of the command.
//
// The plugin opens the terminal with its line (terminal.create with `command`): Orca types the line into the shell it
// starts there, in any workspace of the project — the one open in its window or another. The plugin itself never types
// into it: Orca takes a plugin's text (terminal.sendText) only for a terminal of the workspace open in its window. The
// line prints a mark of its start first — `<marker>-start` —, then runs the command, followed by a mark the shell
// prints by the exit code — `<marker>-pass` after 0, `<marker>-fail` otherwise —; the plugin reads the terminal
// (terminal.read) until the mark appears on a line of its own. The line never holds a mark as it is printed (the shell
// joins it from two pieces), so the echo of the line is never taken for the start or the outcome. A terminal whose
// command did not begin — no mark of its start, nor more output than a read gives, within CHECK_LIMITS.startMs — is
// closed (terminal.close), and the outcome is unknown («not started»); the next press opens a new one.
//
// The terminal of a run that passed is closed once its outcome is kept (task #124: the terminals of the main checkout
// no longer pile up there) — the form keeps «Прошла»; one that failed stays open, its output is what the owner reads,
// and so does one whose outcome is unknown for another reason (too long, the terminal gone).
//
// A terminal closed (task #155), or ended by itself — its shell exited or was killed (task #157). What a read of one gives
// tells nothing: Orca 1.4.322 answers with success and no line at all — as of a terminal with no output yet —, an earlier
// one and one restarted with an error, and Orca 1.4.324 keeps up to 120 last lines of a terminal that ended by itself. So
// a terminal is told closed (`look`) when the whole list of its workspace's terminals (`terminal.list`) has no such
// terminal, whatever was read: Orca lists every terminal whose process runs. Only the outcome of the run in what was read
// comes first: it is counted, the terminal there or not. A list Orca did not give, or gave in part (`truncated`), tells
// nothing: the terminal is followed on. And it counts as closed only when every look says so for CHECK_LIMITS.goneMs: Orca
// may end its terminals a moment before it stops the plugin's worker, and may list a terminal a moment after it opened, or
// after Orca started.
//
// The shell. Orca types the line into the shell it starts in a new terminal: on Linux and macOS the login shell — a
// POSIX shell (checked on a real Orca: bash got the line after its prompt), or fish —, on Windows the one of Orca's
// settings — PowerShell (its default), cmd, Git Bash, or the shell of WSL in a WSL project. A terminal opened with its
// command shows no prompt before the line, so the line is written for the shell before the terminal opens: on Linux
// and macOS for a POSIX shell at once; on Windows the plugin opens a terminal without a command once per project,
// tells the shell by its prompt (`PS C:\…>` PowerShell, `C:\…>` cmd, anything else POSIX: shellOf), closes it, and
// keeps the answer until a line of that project does not begin (Shells). `<main>` in the command is the path of the
// main checkout, quoted for that shell; the form and the config keep `<main>` as written.
import type { OrcaWorkerApi } from 'orca/worker'
import type { CheckState } from './protocol.ts'

export type Shell = 'posix' | 'powershell' | 'cmd'

/** The terminals of a workspace as Orca lists them; `complete` — all of them: Orca answered, and not with a part. */
export type Listed = { terminals: { id: string; title?: string }[]; complete: boolean }

/** The host calls the plugin's terminals need (the worker's `orca.host.call`: `terminalsOf`). */
export type CheckHost = {
  /** Opens a terminal of a workspace — with `command`, the line Orca types into its shell —; its id. */
  create(workspaceId: string, title: string, command?: string): Promise<string>
  /** The newest lines of a terminal, 400 at most unless `maxLines` says otherwise; `truncated` when it holds more. */
  read(terminalId: string, maxLines?: number): Promise<{ lines: string[]; truncated: boolean }>
  /** The terminals of a workspace; null — Orca lists no such workspace. Never rejects: no answer is an incomplete list. */
  list(workspaceId: string | null): Promise<Listed>
  /** Closes a terminal the plugin opened, stopping what runs in it. */
  close(terminalId: string): Promise<void>
}

/** How long a new terminal's prompt is waited for, how often a run's terminal is read, how long its line may take to
 *  begin, how long a terminal must be gone to count as closed, and how long a run is followed. */
export const CHECK_LIMITS = { promptMs: 15_000, pollMs: 2_000, startMs: 60_000, goneMs: 15_000, runMs: 6 * 3600_000 }

/** The most lines Orca gives of a terminal. */
export const MAX_LINES = 2000

/** The plugin's terminals through Orca's host calls. */
export function terminalsOf(host: OrcaWorkerApi['host'], log: (message: string) => void = () => undefined): CheckHost {
  return {
    create: async (workspaceId, title, command) => (await host.call('terminal.create', command === undefined ? { workspaceId, title } : { workspaceId, title, command })).terminalId,
    read: async (terminalId, maxLines = 400) => {
      const { lines, truncated } = await host.call('terminal.read', { terminalId, maxLines })
      return { lines, truncated }
    },
    list: async (workspaceId) => {
      if (workspaceId !== null) {
        try {
          const { terminals, truncated } = await host.call('terminal.list', { workspaceId })
          return { terminals, complete: !truncated }
        } catch (error) {
          log(`terminal.list of ${workspaceId}: ${error instanceof Error ? error.message : String(error)}`)
        }
      }
      // A workspace Orca no longer has holds no terminal; any other silence tells nothing.
      const all = await host.call('workspace.list', {}).catch(() => null)
      return { terminals: [], complete: all !== null && !all.truncated && !all.workspaces.some((w) => w.id === workspaceId) }
    },
    close: async (terminalId) => {
      await host.call('terminal.close', { terminalId })
    }
  }
}

/**
 * What Orca says of a terminal now. `open` — its newest lines: Orca lists it (none yet: its shell printed nothing), or
 * gave no whole list and there is text in it, or the text shows the outcome waited for; `closed` — the whole list has no
 * such terminal: `lines` — what Orca still keeps of one that ended by itself, none of one closed or not read (`code`:
 * Orca's error); `unknown` — Orca did not tell: no text and no whole list, or a terminal it lists that it did not read.
 */
export type Look =
  | { state: 'open'; lines: string[]; truncated: boolean }
  | { state: 'closed'; code: string | null; lines: string[]; truncated: boolean }
  | { state: 'unknown' }

/** Looks at a terminal; `list` gives the terminals of its workspace, asked unless the lines show the outcome waited for
 *  (`ended`): then it is counted, whatever became of the terminal. */
export async function look(host: CheckHost, terminalId: string, list: () => Promise<Listed>, ended: (lines: readonly string[]) => boolean): Promise<Look> {
  let read: { lines: string[]; truncated: boolean } | null = null
  let code: string | null = null
  try {
    read = await host.read(terminalId)
  } catch (error) {
    code = (error as { code?: string }).code ?? 'error'
  }
  if (read !== null && ended(read.lines)) return { state: 'open', ...read }
  const listed = await list().catch((): Listed => ({ terminals: [], complete: false }))
  if (listed.terminals.some((t) => t.id === terminalId)) return read === null ? { state: 'unknown' } : { state: 'open', ...read }
  if (listed.complete) return { state: 'closed', code, lines: read?.lines ?? [], truncated: read?.truncated ?? false }
  const text = read !== null && (read.truncated || read.lines.some((l) => l.trim() !== ''))
  return read !== null && text ? { state: 'open', ...read } : { state: 'unknown' }
}

/** The title of the terminal that tells the shell on Windows: open for a moment, without a command. */
export const SHELL_PROBE_TITLE = 'Agent Queue'

/** A path quoted for a shell. */
export function quotePath(path: string, shell: Shell): string {
  if (shell === 'powershell') return `'${path.replace(/'/g, "''")}'`
  if (shell === 'cmd') return `"${path}"`
  return `'${path.replace(/'/g, `'\\''`)}'`
}

/** The command with `<main>` replaced, then the mark of its exit code. */
export function checkLine(command: string, main: string, shell: Shell, marker: string): string {
  const cmd = command.replace(/<main>/g, quotePath(main, shell))
  if (shell === 'powershell') return `${cmd}; if ($?) { '${marker}-' + 'pass' } else { '${marker}-' + 'fail' }`
  if (shell === 'cmd') return `${cmd} && echo ${marker}-^pass || echo ${marker}-^fail`
  return `${cmd} && echo "${marker}-"pass || echo "${marker}-"fail`
}

/** The line a terminal opens with: the mark of its start (`<marker>-start`, joined from two pieces), then `line`. */
export function startLine(line: string, shell: Shell, marker: string): string {
  if (shell === 'powershell') return `'${marker}-' + 'start'; ${line}`
  if (shell === 'cmd') return `echo ${marker}-^start& ${line}`
  return `echo "${marker}-"start; ${line}`
}

/** The shell of a terminal on Windows, by its prompt: `PS C:\…>` PowerShell, `C:\…>` cmd, anything else POSIX. */
export function shellOf(lines: readonly string[], platform: string): Shell {
  if (platform !== 'win32') return 'posix'
  const last = [...lines].reverse().find((l) => l.trim() !== '')?.trim() ?? ''
  if (/^PS .*>$/.test(last)) return 'powershell'
  if (/^[A-Za-z]:\\.*>$/.test(last)) return 'cmd'
  return last === '' ? 'powershell' : 'posix'
}

/** The outcome the terminal shows: `passed`, `failed`, or null while the mark is not there. */
export function outcomeOf(lines: readonly string[], marker: string): 'passed' | 'failed' | null {
  for (let i = lines.length - 1; i >= 0; i--) {
    const line = lines[i].trim()
    if (line === `${marker}-pass`) return 'passed'
    if (line === `${marker}-fail`) return 'failed'
  }
  return null
}

/** Whether the line of a run began in its terminal: the mark of its start is there on a line of its own. */
export function startedIn(lines: readonly string[], marker: string): boolean {
  return lines.some((l) => l.trim() === `${marker}-start`)
}

const sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms))

/** A fresh mark for a run. */
export function newMarker(): string {
  return `aq-check-${Math.random().toString(36).slice(2, 10)}`
}

/**
 * The shell Orca starts in the new terminals of a project's workspaces (see the head of this file): POSIX on Linux
 * and macOS; on Windows told by the prompt of a terminal opened without a command and closed at once — once per
 * project, until `forget` (a line of the project that did not begin: it may have been written for another shell).
 */
export class Shells {
  private readonly known = new Map<string, Shell>()

  constructor(
    private readonly host: CheckHost,
    private readonly platform: string,
    private readonly clock: { now(): number; wait(ms: number): Promise<void> } = { now: () => Date.now(), wait: sleep }
  ) {}

  async of(projectId: string, workspaceId: string): Promise<Shell> {
    if (this.platform !== 'win32') return 'posix'
    const kept = this.known.get(projectId)
    if (kept) return kept
    const terminalId = await this.host.create(workspaceId, SHELL_PROBE_TITLE)
    let lines: string[] = []
    try {
      const until = this.clock.now() + CHECK_LIMITS.promptMs
      for (let i = 0; i < 60; i++) {
        lines = (await this.host.read(terminalId)).lines
        if (lines.some((l) => l.trim() !== '') || this.clock.now() >= until) break
        await this.clock.wait(250)
      }
    } finally {
      await this.host.close(terminalId).catch(() => undefined)
    }
    const shell = shellOf(lines, this.platform)
    this.known.set(projectId, shell)
    return shell
  }

  forget(projectId: string): void {
    this.known.delete(projectId)
  }
}

/**
 * Starts a run: opens the terminal of the main checkout with its line. Resolves with the running state; `follow` then
 * reads the terminal until the mark.
 */
export async function startCheck(
  host: CheckHost,
  shells: Shells,
  run: { projectId: string; workspaceId: string; main: string; command: string; title: string }
): Promise<CheckState> {
  const shell = await shells.of(run.projectId, run.workspaceId)
  const marker = newMarker()
  const terminalId = await host.create(run.workspaceId, run.title, startLine(checkLine(run.command, run.main, shell, marker), shell, marker))
  return { projectId: run.projectId, command: run.command, state: 'running', workspaceId: run.workspaceId, terminalId, marker, startedAt: Date.now(), began: false }
}

/**
 * Reads the terminal of a running check until its mark appears, the terminal is closed (`look`), the run is too long —
 * or its line does not begin in time: then its terminal is closed. `keep` stores the state once the line began, and the end of a
 * run that passed before its terminal is closed (a close that fails goes to `log`).
 */
export async function follow(
  host: CheckHost,
  state: CheckState,
  stopped: () => boolean,
  options: { keep?: (state: CheckState) => Promise<void>; shells?: Shells; log?: (message: string) => void } = {}
): Promise<CheckState> {
  if (!state.terminalId || !state.marker) return { ...state, state: 'unknown', detail: 'no terminal', endedAt: Date.now() }
  const terminalId = state.terminalId
  const marker = state.marker
  let now = state
  let goneAt: number | null = null
  while (!stopped()) {
    // A state an older version kept names no workspace, so no list tells of its terminal: one with text is followed on,
    // one not read, or without a line, is gone.
    const untold = state.workspaceId === undefined
    const read = await look(host, terminalId, () => host.list(state.workspaceId ?? null), (lines) => outcomeOf(lines, marker) !== null || (untold && lines.some((l) => l.trim() !== '')))
    if (read.state !== 'open') {
      goneAt = read.state === 'closed' ? (goneAt ?? Date.now()) : null
      if (read.state === 'closed' && Date.now() - (goneAt as number) >= CHECK_LIMITS.goneMs) return { ...now, state: 'unknown', detail: `terminal: ${read.code ?? 'closed'}`, endedAt: Date.now() }
      if (read.state === 'unknown' && Date.now() - now.startedAt > CHECK_LIMITS.runMs) return { ...now, state: 'unknown', detail: 'too long', endedAt: Date.now() }
      await sleep(CHECK_LIMITS.pollMs)
      continue
    }
    goneAt = null
    const outcome = outcomeOf(read.lines, marker)
    if (outcome === 'passed') {
      // Kept first: a restart in between still shows «Прошла», never the outcome of a terminal gone.
      const end: CheckState = { ...now, state: 'passed', endedAt: Date.now() }
      await options.keep?.(end)
      await host.close(terminalId).catch((error: unknown) => options.log?.(`the terminal of the passed check of ${now.projectId} was not closed: ${error instanceof Error ? error.message : String(error)}`))
      return end
    }
    if (outcome) return { ...now, state: outcome, endedAt: Date.now() }
    // A state an older version kept has no `began`: it typed the command into the terminal itself.
    if (now.began === false) {
      if (startedIn(read.lines, marker) || read.truncated) {
        now = { ...now, began: true }
        await options.keep?.(now)
      } else if (Date.now() - now.startedAt > CHECK_LIMITS.startMs) {
        await host.close(terminalId).catch(() => undefined)
        options.shells?.forget(now.projectId)
        return { ...now, state: 'unknown', detail: 'not started', endedAt: Date.now() }
      }
    }
    if (Date.now() - now.startedAt > CHECK_LIMITS.runMs) return { ...now, state: 'unknown', detail: 'too long', endedAt: Date.now() }
    await sleep(CHECK_LIMITS.pollMs)
  }
  return now
}
