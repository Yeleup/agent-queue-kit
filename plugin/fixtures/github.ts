// A stand-in for GitHub as gh answers the queue of a project (plugin/queue.ts): the tests of the queue and of the worker
// (plugin/queue.test.ts, plugin/worker.test.ts) read it through this Sys, never the real gh; `quiet` is a computer with
// no queue at all, for the other tests that mount the worker. The issues, pull requests
// and other numbers are invented; the config files of the projects live in `files`. Orca never loads this file: no
// entry of orca-plugin.json imports it.
//
// For the taking of tasks (plugin/take.ts, plugin/take.test.ts) it also keeps the threads of its issues as GitHub
// does: labels put on and taken off (`gh issue edit`, with the time a label was taken off), comments with their ids and
// times (`gh issue comment`, `gh api …/comments`, deleted with `gh api -X DELETE`), the thread of one issue through
// GraphQL; and, when `git` is set, the few git commands the plugin runs in a main checkout and a workspace — with those
// of an agent's hand-in (plugin/deliver.ts): a clean workspace and the commit its branch has on origin.
import type { GhIssue, GhNode, GhPull } from '../queue.ts'
import type { RunResult, Sys } from '../sys.ts'

/** The git of this computer, as the plugin asks it: the config of the base branch on origin, the branches on origin, the
 *  head of a workspace and its commits over the base, the commits the branches of tasks have on origin; a workspace is
 *  clean (`git status --porcelain`). Paths are those the plugin passes as cwd. */
export type FakeGit = {
  /** `git show origin/<base>:.agent-queue/config.json` in a main checkout; missing: no such file there. */
  baseConfig: Record<string, string>
  /** `git ls-tree -r --name-only origin/<base>` in a main checkout (task #132); missing: a project with code. */
  baseFiles: Record<string, string[]>
  /** Branches on origin (`git ls-remote --heads origin <branch>`). */
  remote: Set<string>
  /** The commit of a branch on origin, by branch (`git ls-remote origin refs/heads/<branch>`): what the agent pushed. */
  pushed: Record<string, string>
  /** `git rev-parse HEAD` and `git rev-list --count origin/<base>..HEAD` of a workspace. */
  heads: Record<string, string>
  commits: Record<string, number>
  /** `git fetch` fails with this, when set. */
  fetchError: string | null
  /** Task #144: orca.yaml of origin/<base> in a main checkout (`git ls-tree … -- orca.yaml`, `git show
   *  origin/<base>:orca.yaml`); missing: none there. */
  orcaYaml: Record<string, string>
  /** Task #144: `git status --porcelain --untracked-files=all` of a workspace (missing: clean); its reflog of HEAD is
   *  the file `<workspace>/.git/logs/HEAD` of the stand-in's files, when a test puts one there. */
  dirty: Record<string, string>
  /** Task #144: the local branches `git branch -d` deleted, by the main checkout. */
  deleted: string[]
  /** Every git call: cwd and arguments. */
  calls: { cwd: string; args: string[] }[]
}

/** A comment as GitHub keeps it in the fake: its id beside what gh lists. */
type FakeComment = { id: number; author: { login: string }; body: string; createdAt: string }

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
  /** Calls whose arguments start with the prefix are done, but their answer is lost (gh fails), `times` times. */
  loseNext(prefix: string, times: number): void
  /** Issues closed meanwhile: no longer listed. */
  closed: Set<number>
  /** When a label was taken off an issue (number → label → times). */
  unlabeled: Record<number, Record<string, string[]>>
  /** The time of the next comment; by default each comment a second after the one before. */
  clock: () => string
  git: FakeGit | null
  /** The comments of an issue now, with their ids. */
  thread(number: number): FakeComment[]
}

/** A git of this computer with the config of the base branch of a main checkout. */
export function fakeGit(baseConfig: Record<string, string> = {}): FakeGit {
  return { baseConfig, baseFiles: {}, remote: new Set(), pushed: {}, heads: {}, commits: {}, fetchError: null, orcaYaml: {}, dirty: {}, deleted: [], calls: [] }
}

const ok = (stdout: string): RunResult => ({ code: 0, stdout, stderr: '' })

/** A computer without projects of the queue and without gh: the tests that mount the worker but read no queue of the
 *  panel run on it (`worker.deps.sys`), so the worker's reading of the queues never reaches the real gh. */
export const quiet: Sys = {
  platform: 'linux',
  run: async () => ({ code: 1, stdout: '', stderr: 'not here' }),
  readText: async () => null,
  writeText: async () => undefined,
  move: async () => false,
  which: async () => null
}

export function fakeGitHub(options: { files?: Record<string, string> } = {}): FakeGitHub {
  const failures: { prefix: string; times: number; stderr: string; done?: boolean }[] = []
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
    },
    loseNext(prefix, times) {
      failures.push({ prefix, times, stderr: 'error connecting to api.github.com', done: true })
    },
    closed: new Set(),
    unlabeled: {},
    clock: () => new Date(Date.parse('2026-12-12T10:00:00Z') + 1000 * ++ticks).toISOString().replace('.000Z', 'Z'),
    git: null,
    thread: (number) => (find(number)?.comments ?? []) as FakeComment[]
  }
  let ticks = 0
  let ids = 7000
  const find = (number: number): GhIssue | undefined =>
    [gh.issues, ...Object.values(gh.byRepo)].flat().find((i) => i.number === number)
  const value = (args: readonly string[], flag: string) => (args.includes(flag) ? args[args.indexOf(flag) + 1] : undefined)
  const comment = (number: number, body: string): FakeComment | null => {
    const target = find(number)
    if (!target) return null
    const c: FakeComment = { id: ++ids, author: { login: gh.login }, body, createdAt: gh.clock() }
    target.comments.push(c)
    return c
  }
  const threadOf = (number: number) => {
    const i = find(number)
    if (!i) return null
    return {
      number: i.number,
      title: i.title,
      url: i.url,
      state: gh.closed.has(i.number) ? 'CLOSED' : 'OPEN',
      createdAt: i.createdAt,
      body: i.body,
      author: i.author,
      labels: { nodes: i.labels },
      comments: { nodes: (i.comments as FakeComment[]).map((c) => ({ databaseId: c.id ?? 0, createdAt: c.createdAt, body: c.body, author: c.author })) },
      timelineItems: {
        nodes: Object.entries(gh.unlabeled[i.number] ?? {}).flatMap(([name, times]) => times.map((t) => ({ createdAt: t, label: { name } })))
      }
    }
  }
  const git = (cwd: string, args: readonly string[]): RunResult => {
    const g = gh.git
    if (!g) return { code: 127, stdout: '', stderr: 'git: not found', missing: true }
    g.calls.push({ cwd, args: [...args] })
    const line = args.join(' ')
    if (args[0] === 'fetch') return g.fetchError ? { code: 128, stdout: '', stderr: g.fetchError } : ok('')
    if (args[0] === 'ls-tree' && args.includes('--')) {
      const path = args[args.indexOf('--') + 1]
      return ok(path === 'orca.yaml' && g.orcaYaml[cwd] !== undefined ? 'orca.yaml\n' : '')
    }
    if (args[0] === 'ls-tree') return ok(`${(g.baseFiles[cwd] ?? ['README.md', '.agent-queue/config.json', 'src/app.ts']).join('\0')}\0`)
    if (args[0] === 'show' && args[1]?.endsWith(':orca.yaml')) {
      const text = g.orcaYaml[cwd]
      return text === undefined ? { code: 128, stdout: '', stderr: `fatal: path 'orca.yaml' does not exist in '${args[1].split(':')[0]}'` } : ok(text)
    }
    if (args[0] === 'show') {
      const text = g.baseConfig[cwd]
      return text === undefined ? { code: 128, stdout: '', stderr: `fatal: path '.agent-queue/config.json' does not exist in '${args[1].split(':')[0]}'` } : ok(text)
    }
    if (args[0] === 'ls-remote' && args[1] === 'origin' && args[2]?.startsWith('refs/heads/')) {
      const sha = g.pushed[args[2].slice('refs/heads/'.length)]
      return ok(sha ? `${sha}\t${args[2]}\n` : '')
    }
    if (args[0] === 'ls-remote') return g.remote.has(args[args.length - 1]) ? ok(`abc\trefs/heads/${args[args.length - 1]}\n`) : { code: 2, stdout: '', stderr: '' }
    if (line === 'rev-parse --path-format=absolute --git-common-dir') return ok(`${cwd}/.git\n`)
    if (line.startsWith('rev-parse --path-format=absolute --git-path ')) return ok(`${cwd}/.git/${args[args.length - 1]}\n`)
    if (line === 'rev-parse HEAD') return ok(`${g.heads[cwd] ?? '0'.repeat(40)}\n`)
    if (args[0] === 'rev-list') return ok(`${g.commits[cwd] ?? 0}\n`)
    if (args[0] === 'status' && args[1] === '--porcelain') return ok(g.dirty[cwd] ?? '')
    if (args[0] === 'branch' && args[1] === '-d') {
      g.deleted.push(args[2])
      return ok(`Deleted branch ${args[2]}.\n`)
    }
    return { code: 1, stdout: '', stderr: `fake git: unexpected ${line}` }
  }
  const answer = (args: readonly string[]): RunResult => {
    gh.calls.push([...args])
    if (gh.missing) return { code: 127, stdout: '', stderr: 'gh: not found', missing: true }
    const line = args.join(' ')
    const f = failures.find((x) => line.startsWith(x.prefix) && x.times > 0)
    if (f) {
      f.times--
      if (f.done) {
        const { times } = f
        f.times = 0
        answer(args)
        f.times = times
        gh.calls.pop()
      }
      return { code: 1, stdout: '', stderr: f.stderr }
    }
    if (args[0] === 'auth') return gh.loggedIn ? ok('Logged in to github.com\n') : { code: 1, stdout: '', stderr: 'You are not logged into any GitHub hosts. To log in, run: gh auth login' }
    if (!gh.loggedIn) return { code: 4, stdout: '', stderr: 'To get started with GitHub CLI, please run:  gh auth login' }
    if (args[0] === 'api' && args[1] === 'user') return ok(`${gh.login}\n`)
    if (args[0] === 'issue' && args[1] === 'list')
      return ok(JSON.stringify((gh.byRepo[args[args.indexOf('--repo') + 1]] ?? gh.issues).filter((i) => !gh.closed.has(i.number))))
    if (args[0] === 'issue' && args[1] === 'edit') {
      const number = Number(args[2])
      const target = find(number)
      if (!target) return { code: 1, stdout: '', stderr: `GraphQL: Could not resolve to an issue with the number of ${number}.` }
      const add = value(args, '--add-label')
      const remove = value(args, '--remove-label')
      if (add && !target.labels.some((l) => l.name === add)) target.labels.push({ name: add })
      if (remove && target.labels.some((l) => l.name === remove)) {
        target.labels = target.labels.filter((l) => l.name !== remove)
        const times = ((gh.unlabeled[number] ??= {})[remove] ??= [])
        times.push(gh.clock())
      }
      return ok(`${target.url}\n`)
    }
    if (args[0] === 'issue' && args[1] === 'comment') {
      const c = comment(Number(args[2]), value(args, '--body') ?? '')
      return c ? ok(`${find(Number(args[2]))?.url}#issuecomment-${c.id}\n`) : { code: 1, stdout: '', stderr: 'no such issue' }
    }
    if (args[0] === 'api' && args[1] === '-X' && args[2] === 'DELETE') {
      const id = Number(/comments\/([0-9]+)$/.exec(args[3] ?? '')?.[1])
      for (const i of [gh.issues, ...Object.values(gh.byRepo)].flat()) i.comments = (i.comments as FakeComment[]).filter((c) => c.id !== id)
      return ok('')
    }
    if (args[0] === 'api' && /^repos\/[^/]+\/[^/]+\/issues\/[0-9]+\/comments$/.test(args[1] ?? '')) {
      const body = (args.find((a) => a.startsWith('body=')) ?? 'body=').slice(5)
      const c = comment(Number(args[1].split('/')[4]), body)
      return c ? ok(JSON.stringify({ id: c.id, created_at: c.createdAt })) : { code: 1, stdout: '', stderr: 'gh: Not Found (HTTP 404)' }
    }
    if (args[0] === 'api' && args[1] === 'graphql' && args.some((a) => a.startsWith('number='))) {
      const number = Number((args.find((a) => a.startsWith('number=')) ?? '').slice(7))
      return ok(JSON.stringify({ data: { repository: { issue: threadOf(number) } } }))
    }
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
    async run(file, args, _options) {
      if (file === 'gh') return answer(args)
      if (file === 'git') return git(_options.cwd, args)
      return { code: 127, stdout: '', stderr: `${file}: not found`, missing: true }
    },
    async readText(path) {
      return gh.files[path] ?? null
    },
    async writeText(path, text) {
      gh.files[path] = text
    },
    async move(from, to) {
      if (!(from in gh.files)) return false
      gh.files[to] = gh.files[from]
      delete gh.files[from]
      return true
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
