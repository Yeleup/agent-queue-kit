// Running the commands of the computer for the MCP server's tools: git and gh, the only programs they need (no bash, jq
// or the kit). They run through the worker's Sys (plugin/sys.ts) — without a shell, found on PATH and in the usual
// install directories (Orca started from the desktop gives its worker a short PATH), with no variable pointing git or
// gh elsewhere and no prompt in a terminal. `system.run` is the one way the tools run a program; the tests replace it
// with a stand-in (a fake gh), the same on Linux, macOS and Windows.
import { tmpdir } from 'node:os'
import { nodeSys } from './sys.ts'

export type RunResult = {
  /** The exit code; -1 when the program could not be started (not installed, not on PATH). */
  code: number
  stdout: string
  stderr: string
}

export type RunOptions = {
  /** The working directory (the temporary directory when none is named). */
  cwd?: string
  /** The program is stopped after this many milliseconds (2 minutes by default). */
  timeoutMs?: number
}

export type Runner = (command: string, args: readonly string[], options?: RunOptions) => Promise<RunResult>

const sys = nodeSys()

/** Runs a program and resolves with its exit code and output; never rejects. */
export const runProcess: Runner = async (command, args, options = {}) => {
  const result = await sys.run(command, args, { cwd: options.cwd ?? tmpdir(), timeoutMs: options.timeoutMs })
  if (result.missing) return { code: -1, stdout: '', stderr: `${command}: not found (is it installed and on PATH?)` }
  return { code: result.code, stdout: result.stdout, stderr: result.stderr }
}

/** The runner the tools use; tests put a stand-in here. */
export const system: { run: Runner } = { run: runProcess }

/** An error the plugin reports to the person or the agent as it is: its message is already the explanation. */
export class QueueError extends Error {}

/** The last lines of a program's stderr (or stdout), on one line, for an error message. */
export function tail(result: RunResult, lines = 3): string {
  const text = (result.stderr.trim() || result.stdout.trim()).split(/\r?\n/).slice(-lines).join(' ').trim()
  return text === '' ? `exit code ${result.code}` : text
}
