// What the plugin's tests run against instead of the real world: a project of the queue in a temporary directory (a git
// repository with `.agent-queue/config.json`), a GitHub repository that gh answers from memory (system.run of
// plugin/run.ts replaced: gh never reaches the network, git still runs for real), and an MCP client of the worker's
// server, which fails a test on any answer of a tool that is not text alone (#134). The names, numbers and texts are
// invented.
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { runProcess, system, type RunResult } from '../run.ts'

export const REPO = 'example-owner/example-shop'
export const LOGIN = 'example-owner'

/** The kit's own rule block, as `agent-queue rules` writes it into a project the bash kit leads. */
export const KIT_BLOCK = [
  '<!-- agent-queue:begin (agent-queue rules writes this block; edit templates/agent-queue.md of the kit or the config) -->',
  '<!-- agent-queue rule v12 -->',
  '# Agent Task Queue',
  '',
  'The rule of the bash kit.',
  '<!-- agent-queue:end -->'
].join('\n')

export type Project = { dir: string; main: string; remove: () => Promise<void> }

/** A git repository connected to the queue by the plugin (`plugin.queue`); `files` are written into it (relative path → text);
 *  `folder` — a directory of its own inside the temporary one, for a path with spaces (#145). */
export async function project(options: { config?: Record<string, unknown> | null; files?: Record<string, string>; folder?: string } = {}): Promise<Project> {
  const temporary = await mkdtemp(join(tmpdir(), 'agent-queue-project-'))
  const dir = options.folder === undefined ? temporary : join(temporary, options.folder)
  await mkdir(dir, { recursive: true })
  const init = await runProcess('git', ['init', '-q', dir])
  if (init.code !== 0) throw new Error(`git init failed: ${init.stderr}`)
  const config =
    options.config === undefined
      ? { repo: REPO, base_branch: 'main', tests: { full: 'make test' }, data_rule: 'No customer data in issues.', plugin: { queue: 'plugin' } }
      : options.config
  if (config !== null) {
    await mkdir(join(dir, '.agent-queue'), { recursive: true })
    await writeFile(join(dir, '.agent-queue', 'config.json'), JSON.stringify(config))
  }
  for (const [path, text] of Object.entries(options.files ?? {})) {
    await mkdir(join(dir, path, '..'), { recursive: true })
    await writeFile(join(dir, path), text)
  }
  // The main checkout as git names it (on macOS the temporary directory is a link; on Windows git writes C:/…).
  const common = (await runProcess('git', ['-C', dir, 'rev-parse', '--path-format=absolute', '--git-common-dir'])).stdout.trim()
  const main = common.replace(/[\\/]\.git$/, '')
  return { dir, main, remove: () => rm(temporary, { recursive: true, force: true }) }
}

export const read = (path: string): Promise<string | null> => readFile(path, 'utf8').catch(() => null)

type Issue = { number: number; title: string; state: 'OPEN' | 'CLOSED'; labels: string[]; body: string; author: string; updatedAt: string }

/** A GitHub repository in memory, answering the gh commands the plugin runs; every gh call is recorded. */
export class FakeGitHub {
  issues = new Map<number, Issue>()
  labels: string[] = []
  calls: string[][] = []
  created: { title: string; body: string; labels: string[] }[] = []
  /** Makes gh fail as when it is not installed. */
  missing = false
  private next = 1

  add(issue: Partial<Issue> & { number: number }): void {
    this.issues.set(issue.number, {
      title: `Task ${issue.number}`,
      state: 'OPEN',
      labels: [],
      body: '',
      author: LOGIN,
      updatedAt: '2026-12-01T10:00:00Z',
      ...issue
    })
    this.next = Math.max(this.next, issue.number + 1)
  }

  /** Replaces system.run: gh answers from this repository, every other command runs for real. */
  install(): () => void {
    const before = system.run
    system.run = async (command, args, options) => (command === 'gh' ? this.gh([...args]) : runProcess(command, args, options))
    return () => {
      system.run = before
    }
  }

  private async gh(args: string[]): Promise<RunResult> {
    this.calls.push(args)
    if (this.missing) return { code: -1, stdout: '', stderr: 'spawn gh ENOENT: not found (is it installed and on PATH?)' }
    const ok = (stdout: string): RunResult => ({ code: 0, stdout, stderr: '' })
    const fail = (stderr: string): RunResult => ({ code: 1, stdout: '', stderr })
    const flag = (name: string) => args[args.indexOf(name) + 1]
    if (args[0] === 'api' && args[1] === 'user') return ok(`${LOGIN}\n`)
    const issuePath = /^repos\/([^/]+\/[^/]+)\/issues\/([0-9]+)$/.exec(args[1] ?? '')
    if (args[0] === 'api' && issuePath) {
      const issue = issuePath[1] === REPO ? this.issues.get(Number(issuePath[2])) : undefined
      return issue ? ok(`${issue.state.toLowerCase()}\n`) : fail('gh: Not Found (HTTP 404)')
    }
    if (args[0] === 'issue' && args[1] === 'list') {
      if (flag('-R') !== REPO) return fail('GraphQL: Could not resolve to a Repository')
      const queue = ['agent', 'agent:in-progress', 'agent:blocked']
      const rows = [...this.issues.values()]
        .filter((i) => i.state === 'OPEN' && i.author === flag('--author') && i.labels.some((l) => queue.includes(l)))
        .sort((a, b) => b.number - a.number)
        .map((i) => ({ number: i.number, title: i.title, labels: i.labels.map((name) => ({ name })), updatedAt: i.updatedAt, body: i.body }))
      return ok(JSON.stringify(rows))
    }
    if (args[0] === 'label' && args[1] === 'list') return ok(JSON.stringify(this.labels.filter((l) => l.includes(flag('--search'))).map((name) => ({ name }))))
    if (args[0] === 'label' && args[1] === 'create') {
      if (!this.labels.includes(args[2])) this.labels.push(args[2])
      return ok('')
    }
    if (args[0] === 'issue' && args[1] === 'create') {
      const body = await readFile(flag('--body-file'), 'utf8')
      const number = this.next++
      const labels = args.flatMap((a, i) => (a === '--label' ? [args[i + 1]] : []))
      this.created.push({ title: flag('--title'), body, labels })
      this.add({ number, title: flag('--title'), body, labels })
      return ok(`https://github.com/${flag('-R')}/issues/${number}\n`)
    }
    return fail(`fake gh: unknown command gh ${args.join(' ')}`)
  }
}

/** An MCP client of a server address: initialize once, then tools/call as an agent makes it, with the session id the
 *  server gave (or one given here: the session of an earlier client). */
export class McpClient {
  private id = 0
  constructor(
    readonly url: string,
    public session = ''
  ) {}

  async rpc(method: string, params: unknown = {}): Promise<any> {
    const response = await fetch(this.url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Accept: 'application/json, text/event-stream',
        ...(this.session ? { 'Mcp-Session-Id': this.session } : {})
      },
      body: JSON.stringify({ jsonrpc: '2.0', id: ++this.id, method, params })
    })
    this.session = response.headers.get('mcp-session-id') ?? this.session
    const text = await response.text()
    const data = (response.headers.get('content-type') ?? '').startsWith('text/event-stream')
      ? text.split('\n').filter((l) => l.startsWith('data: ')).map((l) => JSON.parse(l.slice(6))).filter((m) => m.id !== undefined).pop()
      : JSON.parse(text)
    if (data.error) throw new Error(`${method}: ${data.error.message}`)
    return data.result
  }

  /** `client` — the name the agent gives (Claude Code names itself claude-code). */
  initialize(client = 'test-agent'): Promise<any> {
    return this.rpc('initialize', { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: client, version: '1' } })
  }

  /** A tool's answer: its text and whether it is an error — all it holds (#134): an answer with structuredContent, with
   *  any other field, or with content that is not text fails the call, whatever the tool. */
  async call(name: string, args: Record<string, unknown>): Promise<{ text: string; isError: boolean }> {
    const result = await this.rpc('tools/call', { name, arguments: args })
    if ('structuredContent' in result) throw new Error(`${name}: the answer has structuredContent — a tool answers text only (#134)`)
    const fields = Object.keys(result).sort().join(',')
    if (fields !== 'content,isError') throw new Error(`${name}: the answer has the fields ${fields}, not content and isError only`)
    const content = result.content as { type: string; text: string }[]
    if (content.length === 0 || content.some((c) => c.type !== 'text' || typeof c.text !== 'string')) {
      throw new Error(`${name}: the content of the answer is not text only: ${JSON.stringify(content)}`)
    }
    return { text: content.map((c) => c.text).join('\n'), isError: result.isError === true }
  }
}

/** The task an answer of queue.enqueue names in its first line, «issue #N <link>». */
export function issueOf(text: string): { number: number; url: string } {
  const first = /^issue #([0-9]+) (https:\/\/\S+)$/.exec(text.split('\n')[0])
  if (!first) throw new Error(`the answer does not start with «issue #N <link>»: ${text}`)
  return { number: Number(first[1]), url: first[2] }
}

/** Waits until a condition holds (a call reached the host, a file appeared), at most `ms`. */
export async function until(condition: () => boolean | Promise<boolean>, ms = 5000): Promise<void> {
  const end = Date.now() + ms
  while (!(await condition())) {
    if (Date.now() > end) throw new Error('the condition did not hold in time')
    await new Promise((resolve) => setTimeout(resolve, 20))
  }
}
