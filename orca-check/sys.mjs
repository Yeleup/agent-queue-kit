// The programs the check runs (git, gh, bwrap, Orca's CLI): found on PATH and, for a precheck that Orca starts without the
// shell's settings, in the usual directories besides — as plugin/sys.ts does for the plugin. The commands of the check
// are plain JavaScript: the Node of Ubuntu does not run TypeScript, and the project has no build.
import { execFile } from 'node:child_process'
import { statSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'

export function searchDirs(env = process.env) {
  const home = env.HOME ?? homedir()
  // Orca puts its CLI on the PATH of its terminals only, from a directory of its profile.
  const orca = join(env.ORCA_USER_DATA_PATH?.trim() || join(env.XDG_CONFIG_HOME?.trim() || join(home, '.config'), 'orca'), 'linux-orca-cli-shim')
  const extra = ['/usr/local/bin', '/usr/bin', '/bin', '/usr/sbin', join(home, '.local/bin'), join(home, '.claude/local'), join(home, 'bin'), orca]
  return [...new Set([...(env.PATH ?? '').split(':'), ...extra].filter((d) => d !== ''))]
}

/** The path of a program; null — not on this computer. */
export function which(name, env = process.env) {
  for (const dir of searchDirs(env)) {
    try {
      if (statSync(join(dir, name)).isFile()) return join(dir, name)
    } catch {
      // Not here.
    }
  }
  return null
}

/** Orca's CLI: of the terminal of Orca this runs in, else `orca-ide`. Never a bare `orca`: on Linux that is the screen
 *  reader of GNOME. */
export const orcaCli = (env = process.env) => env.ORCA_CLI_COMMAND?.trim() || 'orca-ide'

/** Runs a program to its end, its time or the `signal` to stop; it never waits for an answer in a terminal. Code 127 —
 *  there is no such program. */
export function run(file, args, { cwd, seconds = 60, input, env = process.env, signal } = {}) {
  const path = file.includes('/') ? file : which(file, env)
  if (path === null) return Promise.resolve({ code: 127, stdout: '', stderr: `${file}: not found` })
  return new Promise((resolve) => {
    const child = execFile(
      path,
      args,
      { cwd, env: { ...env, PATH: searchDirs(env).join(':'), GIT_TERMINAL_PROMPT: '0', GH_PROMPT_DISABLED: '1' }, timeout: seconds * 1000, signal, maxBuffer: 64 * 1024 * 1024 },
      (error, stdout, stderr) =>
        resolve({ code: error ? (typeof error.code === 'number' ? error.code : 1) : 0, stdout, stderr: error?.killed ? `не закончил за ${seconds} с` : error && !stderr ? error.message : stderr })
    )
    child.stdin.on('error', () => undefined)
    child.stdin.end(input ?? '')
  })
}

/** The last words of a program that failed, on one line. */
export const oneLine = (text, most = 300) => String(text).replace(/\s+/g, ' ').trim().slice(0, most)
