// A stand-in for GitHub as gh answers the queue of a project (plugin/queue.ts): the tests of the queue and of the worker
// (plugin/queue.test.ts, plugin/worker.test.ts) read it through this Sys, never the real gh; `quiet` is a computer with
// no queue at all, for the other tests that mount the worker. The issues, pull requests
// and other numbers are invented; the config files of the projects live in `files`. Orca never loads this file: no
// entry of orca-plugin.json imports it.
import type { GhIssue, GhNode, GhPull } from '../queue.ts'
import type { RunResult, Sys } from '../sys.ts'

export type FakeGitHub = {
  sys: Sys
  /** Every gh call, in order. */
  calls: string[][]
  /** The files of this computer: path → text. */
  files: Record<string, string>
  /** The open issues `gh issue list` answers (its search is the test's to set up); `byRepo` for another repository. */
  issues: GhIssue[]
  byRepo: Record<string, GhIssue[]>
  /** The pull requests `gh pr list --state merged` answers. */
  pulls: GhPull[]
  /** What GraphQL answers for a number; a number missing here is no issue or pull request (NOT_FOUND). */
  nodes: Record<number, GhNode>
  login: string
  loggedIn: boolean
  missing: boolean
  /** Calls whose arguments start with the prefix fail, `times` times. */
  failNext(prefix: string, times: number, stderr?: string): void
}

const ok = (stdout: string): RunResult => ({ code: 0, stdout, stderr: '' })

/** A computer without projects of the queue and without gh: the tests that mount the worker but read no queue of the
 *  panel run on it (`worker.deps.sys`), so the worker's reading of the queues never reaches the real gh. */
export const quiet: Sys = {
  platform: 'linux',
  run: async () => ({ code: 1, stdout: '', stderr: 'not here' }),
  readText: async () => null,
  writeText: async () => undefined,
  which: async () => null
}

export function fakeGitHub(options: { files?: Record<string, string> } = {}): FakeGitHub {
  const failures: { prefix: string; times: number; stderr: string }[] = []
  const gh: FakeGitHub = {
    sys: null as unknown as Sys,
    calls: [],
    files: { ...(options.files ?? {}) },
    issues: [],
    byRepo: {},
    pulls: [],
    nodes: {},
    login: 'owner',
    loggedIn: true,
    missing: false,
    failNext(prefix, times, stderr = 'HTTP 502: Bad Gateway') {
      failures.push({ prefix, times, stderr })
    }
  }
  const answer = (args: readonly string[]): RunResult => {
    gh.calls.push([...args])
    if (gh.missing) return { code: 127, stdout: '', stderr: 'gh: not found', missing: true }
    const line = args.join(' ')
    const f = failures.find((x) => line.startsWith(x.prefix) && x.times > 0)
    if (f) {
      f.times--
      return { code: 1, stdout: '', stderr: f.stderr }
    }
    if (args[0] === 'auth') return gh.loggedIn ? ok('Logged in to github.com\n') : { code: 1, stdout: '', stderr: 'You are not logged into any GitHub hosts. To log in, run: gh auth login' }
    if (!gh.loggedIn) return { code: 4, stdout: '', stderr: 'To get started with GitHub CLI, please run:  gh auth login' }
    if (args[0] === 'api' && args[1] === 'user') return ok(`${gh.login}\n`)
    if (args[0] === 'issue' && args[1] === 'list') return ok(JSON.stringify(gh.byRepo[args[args.indexOf('--repo') + 1]] ?? gh.issues))
    if (args[0] === 'pr' && args[1] === 'list') return ok(JSON.stringify(gh.pulls))
    if (args[0] === 'api' && args[1] === 'graphql') {
      const query = args.find((a) => a.startsWith('query=')) ?? ''
      const numbers = [...query.matchAll(/n([0-9]+): issueOrPullRequest\(number: ([0-9]+)\)/g)].map((m) => Number(m[2]))
      const repository: Record<string, GhNode> = {}
      const errors: { type: string; path: string[] }[] = []
      for (const n of numbers) {
        repository[`n${n}`] = gh.nodes[n] ?? null
        if (!(n in gh.nodes)) errors.push({ type: 'NOT_FOUND', path: ['repository', `n${n}`] })
      }
      const body = JSON.stringify({ data: { repository }, ...(errors.length > 0 ? { errors } : {}) })
      return errors.length > 0 ? { code: 1, stdout: body, stderr: 'gh: Could not resolve to an issue or pull request' } : ok(body)
    }
    return { code: 1, stdout: '', stderr: `fake gh: unexpected ${line}` }
  }
  gh.sys = {
    platform: 'linux',
    async run(file, args) {
      if (file === 'gh') return answer(args)
      return { code: 127, stdout: '', stderr: `${file}: not found`, missing: true }
    },
    async readText(path) {
      return gh.files[path] ?? null
    },
    async writeText(path, text) {
      gh.files[path] = text
    },
    async which() {
      return null
    }
  }
  return gh
}

/** An issue as gh lists it; `comments` are the author's unless they name another. */
export function issue(
  number: number,
  title: string,
  labels: string[],
  over: { createdAt?: string; body?: string; author?: string; comments?: { body: string; at: string; author?: string }[] } = {}
): GhIssue {
  const author = over.author ?? 'owner'
  return {
    number,
    title,
    url: `https://github.com/acme/my-shop/issues/${number}`,
    createdAt: over.createdAt ?? `2026-12-0${Math.min(9, Math.max(1, number % 10))}T08:00:00Z`,
    author: { login: author },
    labels: labels.map((name) => ({ name })),
    body: over.body ?? 'Задача.\n\n## Готово, когда\n\n- работает\n',
    comments: (over.comments ?? []).map((c) => ({ author: { login: c.author ?? author }, body: c.body, createdAt: c.at }))
  }
}

/** A config of a project of the plugin (`plugin.queue` «plugin») or of the kit, for the repository acme/my-shop. */
export function configOf(kind: 'plugin' | 'kit', over: Record<string, unknown> = {}): string {
  const base: Record<string, unknown> = {
    version: 1,
    project: 'my-shop',
    repo: 'acme/my-shop',
    base_branch: 'master',
    tests: { full: 'make test' },
    data_rule: 'Только придуманные данные.',
    automation: { name: 'my-shop: очередь агентов', trigger: '*/5 * * * *' },
    ...(kind === 'plugin' ? { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: null, github_language: 'ru' } } : { worktree_setup: null }),
    ...over
  }
  return `${JSON.stringify(base, null, 2)}\n`
}
