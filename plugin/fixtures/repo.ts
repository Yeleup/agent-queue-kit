// The test bench of the worker's tests (plugin/project.test.ts, plugin/worker.test.ts): throw-away git repositories in a
// temporary directory — a bare origin, the project's main checkout cloned from it — with git configured there alone
// (GIT_CONFIG_GLOBAL, no system config: the owner's signing or hooks never reach a test), and a fake gh that answers as
// GitHub would. Orca never loads this file: no entry of orca-plugin.json imports it.
import { mkdtemp, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { nodeSys, type RunResult, type Sys } from '../sys.ts'

export type GhCall = readonly string[]
export type Gh = {
  /** Every call, in order. */
  calls: GhCall[]
  /** The labels the repository has. */
  labels: Set<string>
  /** Make the next calls whose arguments start with `prefix` fail, `times` times (Infinity: always). */
  failNext(prefix: string, times: number, stderr?: string): void
  missing: boolean
  loggedIn: boolean
  repo: string
  defaultBranch: string
}

export type Bench = {
  root: string
  origin: string
  main: string
  sys: Sys
  gh: Gh
  git(cwd: string, ...args: string[]): Promise<string>
  write(path: string, text: string): Promise<void>
  done(): Promise<void>
}

const ok = (stdout = ''): RunResult => ({ code: 0, stdout, stderr: '' })

/** A bench with the files of the project committed to `base` of origin and cloned into `main`. */
export async function bench(options: { base?: string; files?: Record<string, string>; agents?: string[] } = {}): Promise<Bench> {
  const base = options.base ?? 'main'
  const root = await mkdtemp(join(tmpdir(), 'aq-plugin-'))
  const env = {
    GIT_CONFIG_GLOBAL: join(root, 'gitconfig'),
    GIT_CONFIG_NOSYSTEM: '1',
    GIT_AUTHOR_NAME: 'Test Owner',
    GIT_AUTHOR_EMAIL: 'owner@example.com',
    GIT_COMMITTER_NAME: 'Test Owner',
    GIT_COMMITTER_EMAIL: 'owner@example.com',
    GIT_TERMINAL_PROMPT: '0'
  }
  const real = nodeSys(env)
  const git = async (cwd: string, ...args: string[]): Promise<string> => {
    const r = await real.run('git', args, { cwd })
    if (r.code !== 0) throw new Error(`git ${args.join(' ')} in ${cwd}: ${r.stderr}`)
    return r.stdout
  }
  const write = (path: string, text: string) => real.writeText(path, text)
  const origin = join(root, 'origin.git')
  const seed = join(root, 'seed')
  const main = join(root, 'main')
  await write(join(root, 'gitconfig'), '[core]\n\tautocrlf = false\n[commit]\n\tgpgsign = false\n')
  await git(root, 'init', '--quiet', '--bare', `--initial-branch=${base}`, origin)
  await git(root, 'init', '--quiet', `--initial-branch=${base}`, seed)
  const files = { 'README.md': '# my shop\n', ...(options.files ?? {}) }
  for (const [path, text] of Object.entries(files)) await write(join(seed, path), text)
  await git(seed, 'add', '-A')
  await git(seed, 'commit', '--quiet', '-m', 'start')
  await git(seed, 'push', '--quiet', origin, `HEAD:refs/heads/${base}`)
  await git(root, 'clone', '--quiet', origin, main)

  const failures: { prefix: string; times: number; stderr: string }[] = []
  const gh: Gh = {
    calls: [],
    labels: new Set(['bug', 'agent']),
    failNext(prefix, times, stderr = 'HTTP 502: Bad Gateway') {
      failures.push({ prefix, times, stderr })
    },
    missing: false,
    loggedIn: true,
    repo: 'acme/my-shop',
    defaultBranch: base
  }
  const fakeGh = (args: readonly string[]): RunResult => {
    gh.calls.push(args)
    if (gh.missing) return { code: 127, stdout: '', stderr: 'gh: not found', missing: true }
    const line = args.join(' ')
    const f = failures.find((x) => line.startsWith(x.prefix) && x.times > 0)
    if (f) {
      f.times--
      return { code: 1, stdout: '', stderr: f.stderr }
    }
    if (args[0] === '--version') return ok('gh version 2.80.0\n')
    if (args[0] === 'auth') return gh.loggedIn ? ok('Logged in to github.com\n') : { code: 1, stdout: '', stderr: 'You are not logged into any GitHub hosts. To log in, run: gh auth login' }
    if (args[0] === 'repo' && args.includes('defaultBranchRef')) return ok(`${gh.defaultBranch}\n`)
    if (args[0] === 'repo' && args.includes('nameWithOwner')) return ok(`${gh.repo}\n`)
    if (args[0] === 'label' && args[1] === 'list') return ok([...gh.labels].map((l) => `${l}\n`).join(''))
    if (args[0] === 'label' && args[1] === 'create') {
      gh.labels.add(args[2])
      return ok('')
    }
    return { code: 1, stdout: '', stderr: `fake gh: unexpected ${line}` }
  }
  const agents = new Set(options.agents ?? ['claude'])
  const sys: Sys = {
    platform: real.platform,
    readText: real.readText,
    writeText: real.writeText,
    move: real.move,
    async which(name) {
      return agents.has(name) ? `/fake/bin/${name}` : null
    },
    async run(file, args, opts) {
      return file === 'gh' ? fakeGh(args) : real.run(file, args, opts)
    }
  }
  return { root, origin, main, sys, gh, git, write, done: () => rm(root, { recursive: true, force: true }) }
}
