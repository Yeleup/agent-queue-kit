// «Проверить запуском»: the full test command runs in a terminal of Orca in the main checkout of the project, where the
// owner sees it, and the panel learns how it ended — by the exit code of the command.
//
// The plugin opens the terminal (terminal.create), waits for the shell's prompt, types the command (terminal.sendText)
// followed by a mark the shell prints by the exit code — `<marker>-pass` after 0, `<marker>-fail` otherwise — and reads
// the terminal (terminal.read) until the mark appears on a line of its own. The typed line never holds the mark as it is
// printed (the shell joins it from two pieces), so the echo of the command is never taken for the outcome. Which shell
// the terminal runs Orca's settings decide: on Linux and macOS a POSIX shell or fish, on Windows PowerShell (Orca's
// default), cmd, or Git Bash and WSL, told apart by the prompt. `<main>` in the command is the path of the main
// checkout, quoted for that shell; the form and the config keep `<main>` as written.
import type { CheckState } from './protocol.ts'

export type Shell = 'posix' | 'powershell' | 'cmd'

/** The host calls the run needs (the worker's `orca.host.call`). */
export type CheckHost = {
  create(workspaceId: string, title: string): Promise<string>
  send(terminalId: string, text: string): Promise<void>
  read(terminalId: string): Promise<string[]>
}

/** How long a run is followed, and how often its terminal is read. */
export const CHECK_LIMITS = { promptMs: 15_000, pollMs: 2_000, runMs: 6 * 3600_000 }

/** A path quoted for a shell. */
export function quotePath(path: string, shell: Shell): string {
  if (shell === 'powershell') return `'${path.replace(/'/g, "''")}'`
  if (shell === 'cmd') return `"${path}"`
  return `'${path.replace(/'/g, `'\\''`)}'`
}

/** The line typed into the terminal: the command with `<main>` replaced, then the mark of its exit code. */
export function checkLine(command: string, main: string, shell: Shell, marker: string): string {
  const cmd = command.replace(/<main>/g, quotePath(main, shell))
  if (shell === 'powershell') return `${cmd}; if ($?) { '${marker}-' + 'pass' } else { '${marker}-' + 'fail' }`
  if (shell === 'cmd') return `${cmd} && echo ${marker}-^pass || echo ${marker}-^fail`
  return `${cmd} && echo "${marker}-"pass || echo "${marker}-"fail`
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

const sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms))

/** A fresh mark for a run. */
export function newMarker(): string {
  return `aq-check-${Math.random().toString(36).slice(2, 10)}`
}

/**
 * Starts a run: opens the terminal, waits for its prompt (at most CHECK_LIMITS.promptMs), types the line. Resolves with
 * the running state; `follow` then reads the terminal until the mark.
 */
export async function startCheck(
  host: CheckHost,
  run: { projectId: string; workspaceId: string; main: string; command: string; platform: string; title: string }
): Promise<CheckState> {
  const marker = newMarker()
  const terminalId = await host.create(run.workspaceId, run.title)
  let lines: string[] = []
  const until = Date.now() + CHECK_LIMITS.promptMs
  while (Date.now() < until) {
    lines = await host.read(terminalId)
    if (lines.some((l) => l.trim() !== '')) break
    await sleep(Math.min(500, CHECK_LIMITS.pollMs))
  }
  await host.send(terminalId, checkLine(run.command, run.main, shellOf(lines, run.platform), marker))
  return { projectId: run.projectId, command: run.command, state: 'running', terminalId, marker, startedAt: Date.now() }
}

/** Reads the terminal of a running check until its mark appears, the terminal goes, or the run is too long. */
export async function follow(host: CheckHost, state: CheckState, stopped: () => boolean): Promise<CheckState> {
  if (!state.terminalId || !state.marker) return { ...state, state: 'unknown', detail: 'no terminal', endedAt: Date.now() }
  while (!stopped()) {
    let lines: string[]
    try {
      lines = await host.read(state.terminalId)
    } catch (error) {
      const code = (error as { code?: string }).code ?? 'error'
      return { ...state, state: 'unknown', detail: `terminal: ${code}`, endedAt: Date.now() }
    }
    const outcome = outcomeOf(lines, state.marker)
    if (outcome) return { ...state, state: outcome, endedAt: Date.now() }
    if (Date.now() - state.startedAt > CHECK_LIMITS.runMs) return { ...state, state: 'unknown', detail: 'too long', endedAt: Date.now() }
    await sleep(CHECK_LIMITS.pollMs)
  }
  return state
}
