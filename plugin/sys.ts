// The worker's access to this computer: running git and gh, reading and writing the files of a project. The worker
// (plugin/project.ts) goes through `Sys` only, so its tests run it on real git repositories with a fake gh.
//
// Programs run without a shell (execFile), from their absolute path found on PATH and the usual install directories:
// Orca started from the desktop may give its worker a short PATH (macOS: /usr/bin:/bin:…), while git and gh live in
// /opt/homebrew/bin, ~/.local/bin or Program Files. The variables that would point git or gh at another repository than
// the directory's (GIT_DIR, GIT_WORK_TREE, the pathspec ones, GH_REPO) are dropped, as aq_clear_git_env of the kit does,
// and neither asks in a terminal (GIT_TERMINAL_PROMPT=0, GH_PROMPT_DISABLED=1).
import { execFile } from 'node:child_process'
import { mkdir, readFile, rename, stat, writeFile } from 'node:fs/promises'
import { dirname, join } from 'node:path'

export type RunResult = {
  code: number
  stdout: string
  stderr: string
  /** The program is not on this computer. */
  missing?: boolean
}

export type Sys = {
  readonly platform: string
  /** Runs a program with its arguments in `cwd`; never rejects. */
  run(file: string, args: readonly string[], options: { cwd: string; timeoutMs?: number }): Promise<RunResult>
  /** The text of a file; null when there is none. */
  readText(path: string): Promise<string | null>
  /** Writes a file, its directory created first; the text replaces the file at once (a temporary file renamed). */
  writeText(path: string, text: string): Promise<void>
  /** Moves a file, the directory of its new place created first; false when there was nothing to move. */
  move(from: string, to: string): Promise<boolean>
  /** The absolute path of a program on this computer, or null. */
  which(name: string): Promise<string | null>
}

const DROPPED = /^(GIT_DIR|GIT_WORK_TREE|GIT_INDEX_FILE|GIT_OBJECT_DIRECTORY|GIT_COMMON_DIR|GIT_NAMESPACE|GIT_PREFIX|GIT_.*_PATHSPECS?|GH_REPO)$/

/** The directories searched for a program: PATH, then where git, gh and the agents' CLIs are usually installed. */
export function searchDirs(env: Record<string, string | undefined>, platform: string): string[] {
  const home = env.HOME ?? env.USERPROFILE ?? ''
  const own = (env.PATH ?? env.Path ?? '').split(platform === 'win32' ? ';' : ':')
  const extra =
    platform === 'win32'
      ? [
          join(env.ProgramFiles ?? 'C:\\Program Files', 'Git', 'cmd'),
          join(env.ProgramFiles ?? 'C:\\Program Files', 'GitHub CLI'),
          join(env.APPDATA ?? join(home, 'AppData', 'Roaming'), 'npm'),
          join(env.LOCALAPPDATA ?? join(home, 'AppData', 'Local'), 'Programs')
        ]
      : // Paths of macOS and Linux with their own separator, whatever system computes them (the tests of one run on
        // the others); no directory of a home that is not known.
        ['/opt/homebrew/bin', '/usr/local/bin', '/usr/bin', '/bin',
          ...(home ? ['.local/bin', '.claude/local', '.npm-global/bin', 'bin'].map((d) => `${home.replace(/\/+$/, '')}/${d}`) : [])]
  return [...new Set([...own, ...extra].filter((d) => d.length > 0))]
}

/** The environment of a program: the worker's, without the variables that point git or gh elsewhere, PATH searched. */
export function childEnv(env: Record<string, string | undefined>, platform: string): Record<string, string | undefined> {
  const out: Record<string, string | undefined> = {}
  for (const [key, value] of Object.entries(env)) if (!DROPPED.test(key)) out[key] = value
  const pathKey = Object.keys(out).find((k) => k.toUpperCase() === 'PATH') ?? 'PATH'
  out[pathKey] = searchDirs(env, platform).join(platform === 'win32' ? ';' : ':')
  // No program waits for an answer in a terminal the worker does not have: git and gh fail at once instead.
  out.GIT_TERMINAL_PROMPT = '0'
  out.GH_PROMPT_DISABLED = '1'
  return out
}

async function isFile(path: string): Promise<boolean> {
  try {
    return (await stat(path)).isFile()
  } catch {
    return false
  }
}

/** The Sys of the worker: this computer, with `extraEnv` added for every program (the tests' own git config). */
export function nodeSys(extraEnv: Record<string, string> = {}): Sys {
  const platform = process.platform
  const env = { ...childEnv(process.env, platform), ...extraEnv }
  const found = new Map<string, string | null>()
  const which = async (name: string): Promise<string | null> => {
    if (found.has(name)) return found.get(name) ?? null
    const exts = platform === 'win32' ? ['.exe', '.cmd', '.bat', ''] : ['']
    let hit: string | null = null
    for (const dir of searchDirs(env, platform)) {
      for (const ext of exts) {
        if (await isFile(join(dir, name + ext))) {
          hit = join(dir, name + ext)
          break
        }
      }
      if (hit) break
    }
    found.set(name, hit)
    return hit
  }
  return {
    platform,
    which,
    async run(file, args, { cwd, timeoutMs }) {
      const path = await which(file)
      if (!path) return { code: 127, stdout: '', stderr: `${file}: not found`, missing: true }
      return new Promise<RunResult>((resolve) => {
        execFile(
          path,
          args,
          { cwd, env, timeout: timeoutMs ?? 120_000, maxBuffer: 16 * 1024 * 1024, windowsHide: true, encoding: 'utf8' },
          (error, stdout, stderr) => {
            if (!error) return resolve({ code: 0, stdout, stderr })
            const code = typeof error.code === 'number' ? error.code : error.code === 'ENOENT' ? 127 : 1
            resolve({ code, stdout: stdout ?? '', stderr: stderr || error.message, ...(error.code === 'ENOENT' ? { missing: true } : {}) })
          }
        ).stdin?.end()
      })
    },
    async readText(path) {
      try {
        return await readFile(path, 'utf8')
      } catch {
        return null
      }
    },
    async writeText(path, text) {
      await mkdir(dirname(path), { recursive: true })
      const tmp = `${path}.${Date.now().toString(36)}${Math.random().toString(36).slice(2, 8)}.tmp`
      await writeFile(tmp, text, 'utf8')
      await rename(tmp, path)
    },
    async move(from, to) {
      if (!(await isFile(from))) return false
      await mkdir(dirname(to), { recursive: true })
      await rename(from, to)
      return true
    }
  }
}
