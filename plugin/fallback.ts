// When the MCP server of the plugin does not reach Claude, the rule of the queue goes to the project as a file
// (plugin/rulefile.ts), so that Claude still gets it. Two cases:
//   - the server did not start on this computer (its port is taken, say): every connected project of Orca on this
//     computer gets the file at once, and so does every project where Orca launches Claude later;
//   - the server runs, but Claude, launched by Orca in a connected project (the hook agent.launch.before, which only
//     watches), did not connect to it within the first minutes (no `initialize` came after the launch): that project
//     gets the file.
// A project led by the bash kit (plugin/rulefile.ts, ledByKit) is never written. What was written, where and why is
// kept in the plugin's storage (key `mcp`), which the panel shows; a record whose file no longer holds the plugin's rule
// (the owner removed it) is dropped when the worker starts.
//
// It also records which projects' Claude has connected to the server on this computer (`connected` of the state), for
// the move of a project from the kit (plugin/move.ts: the kit's rule goes only where the server is proved): an
// `initialize` of a client that names itself Claude counts for the project of the Claude launches Orca made in the
// minutes before it, and only when every one of them is of the same project — two projects launching at once prove
// neither.
import type { JsonValue, OrcaWorkerApi } from 'orca/worker'
import { readFile } from 'node:fs/promises'
import { join } from 'node:path'
import { mainCheckout, readProject, samePath, type Project } from './projectdir.ts'
import { FILES, GUIDELINE, boostSection, fileBlock, ledByKit, writeRuleFiles } from './rulefile.ts'
import { RULE_MARK } from './rule.ts'
import { QueueError } from './run.ts'
import { STATUS_KEY, type Fallback, type McpStatus } from './status.ts'

/** How long Claude has to connect to the server after Orca launched it. */
export const CONNECT_WAIT_MS = 3 * 60 * 1000

type Why = { kind: 'server' | 'connect'; detail?: string }

const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))
const baseName = (path: string): string => path.replace(/[\\/]+$/, '').split(/[\\/]/).pop() ?? path

/** Whether a project's files hold the plugin's own rule (as written by writeRuleFiles). */
async function holdsPluginRule(project: Project): Promise<boolean> {
  const read = async (file: string) => {
    try {
      return await readFile(join(project.main, file), 'utf8')
    } catch {
      return null
    }
  }
  const texts =
    project.entryRule === 'boost'
      ? [await read(GUIDELINE), ...(await Promise.all(FILES.map(async (f) => boostSection(await read(f)))))]
      : await Promise.all(
          FILES.map(async (f) => {
            try {
              return fileBlock(await read(f), f)
            } catch {
              return null
            }
          })
        )
  return texts.some((text) => (text ?? '').trimStart().startsWith(RULE_MARK))
}

export class FallbackWatch {
  status: McpStatus
  /** When an agent last connected to the server (its `initialize`), 0 for never. */
  private lastInitializeAt = 0
  /** The launches of Claude not answered by an `initialize` of Claude yet: when, and in which workspace. */
  private pending: { at: number; workspaceId: string }[] = []
  private readonly timers = new Set<ReturnType<typeof setTimeout>>()
  /** Writes run one after another: two of the same project never meet. */
  private chain: Promise<void> = Promise.resolve()

  constructor(
    private readonly orca: OrcaWorkerApi,
    url: string,
    private readonly waitMs: number = CONNECT_WAIT_MS
  ) {
    this.status = { server: { state: 'starting', url, at: Date.now() }, fallbacks: [] }
  }

  /** The records kept from before, those whose file still holds the plugin's rule. */
  async load(): Promise<void> {
    let kept: Fallback[] = []
    try {
      const stored = (await this.orca.storage.get(STATUS_KEY)) as McpStatus | null
      for (const record of stored?.fallbacks ?? []) {
        const project = await readProject(record.project).catch(() => null)
        if (project && (record.error || (await holdsPluginRule(project)))) kept.push(record)
      }
    } catch (error) {
      this.orca.log(`the stored MCP state was not read: ${reason(error)}`)
      kept = []
    }
    this.status.fallbacks = kept
    try {
      const stored = (await this.orca.storage.get(STATUS_KEY)) as McpStatus | null
      this.status.connected = Array.isArray(stored?.connected) ? stored.connected.filter((c) => c && typeof c.project === 'string') : []
    } catch {
      this.status.connected = []
    }
    await this.save()
  }

  private async save(): Promise<void> {
    try {
      await this.orca.storage.set(STATUS_KEY, this.status as unknown as JsonValue)
    } catch (error) {
      this.orca.log(`the MCP state was not stored: ${reason(error)}`)
    }
  }

  /** An agent connected to the server (`client`: the name its `initialize` gives). */
  connected(client?: string): void {
    const at = Date.now()
    this.lastInitializeAt = at
    if (!client || !/claude/i.test(client)) return
    const recent = this.pending.filter((p) => at - p.at <= this.waitMs)
    // The oldest launch is the one answered; the project counts only when every launch waiting is of it.
    this.pending = recent.slice(1)
    if (recent.length === 0) return
    const ids = [...new Set(recent.map((p) => p.workspaceId))]
    const run = async () => {
      const mains = new Set<string>()
      let main: string | null = null
      for (const id of ids) {
        main = await this.mainOf(id)
        if (!main) return
        mains.add(samePath(main))
      }
      if (mains.size !== 1 || !main) return
      const project = main
      this.status.connected = [...(this.status.connected ?? []).filter((c) => samePath(c.project) !== samePath(project)), { project, at }]
      await this.save()
    }
    this.chain = this.chain.then(run, run)
  }

  async serverRunning(url: string, shared = false): Promise<void> {
    this.status.server = { state: 'running', url, ...(shared ? { shared } : {}), at: Date.now() }
    await this.save()
  }

  /** The server did not start: every connected project of this computer gets the rule as a file. */
  async serverFailed(url: string, why: string): Promise<void> {
    this.status.server = { state: 'failed', url, reason: why, at: Date.now() }
    await this.save()
    let projects: { path: string; kind: string; hostId: string | null }[] = []
    try {
      projects = (await this.orca.host.call('project.list', {})).projects
    } catch (error) {
      this.orca.log(`project.list failed: ${reason(error)}`)
    }
    for (const row of projects) {
      if (row.kind !== 'git' || (row.hostId !== null && row.hostId !== 'local')) continue
      await this.write(row.path, { kind: 'server', detail: why })
    }
  }

  /** Orca is launching an agent (the hook agent.launch.before): Claude in a connected project must connect. */
  launched(agent: string, workspaceId: string | null): void {
    if (agent !== 'claude' || !workspaceId) return
    const at = Date.now()
    this.pending = [...this.pending.filter((p) => at - p.at <= this.waitMs), { at, workspaceId }]
    if (this.status.server.state === 'failed') {
      void this.forWorkspace(workspaceId, { kind: 'server', detail: this.status.server.reason })
      return
    }
    const timer = setTimeout(() => {
      this.timers.delete(timer)
      if (this.lastInitializeAt >= at) return
      void this.forWorkspace(workspaceId, { kind: 'connect' })
    }, this.waitMs)
    this.timers.add(timer)
  }

  /** The main checkout of the project of a workspace of Orca on this computer: its row in workspace.list, then the main
   *  checkout of its path; null when there is none. */
  private async mainOf(workspaceId: string): Promise<string | null> {
    let path: string | null = null
    try {
      const { workspaces } = await this.orca.host.call('workspace.list', {})
      const row = workspaces.find((w) => w.id === workspaceId)
      if (row && row.hostId !== null && row.hostId !== 'local') return null
      path = row?.path ?? (workspaceId.includes('::') ? workspaceId.slice(workspaceId.indexOf('::') + 2) : null)
    } catch (error) {
      this.orca.log(`workspace.list failed: ${reason(error)}`)
      return null
    }
    if (!path) return null
    try {
      return await mainCheckout(path)
    } catch (error) {
      this.orca.log(`the project of ${path} was not found: ${reason(error)}`)
      return null
    }
  }

  /** The rule as a file into the project of a workspace of Orca. */
  private async forWorkspace(workspaceId: string, why: Why): Promise<void> {
    const main = await this.mainOf(workspaceId)
    if (main) await this.write(main, why)
  }

  /** Writes the rule into one project, when it is connected and not led by the kit, and records it. */
  write(main: string, why: Why): Promise<void> {
    const run = async () => {
      let project: Project | null
      try {
        project = await readProject(main)
      } catch (error) {
        this.orca.log(`the queue settings of ${main} were not read: ${reason(error)}`)
        return
      }
      if (!project || (await ledByKit(project).catch(() => false))) return
      const record: Fallback = { project: project.main, name: baseName(project.main), ...why, at: Date.now(), files: [] }
      if (record.detail === undefined) delete record.detail
      try {
        record.files = (await writeRuleFiles(project)).written
        this.orca.log(`the rule of the queue was written as a file into ${project.main} (${why.kind}${why.detail ? `: ${why.detail}` : ''})`)
      } catch (error) {
        record.error = error instanceof QueueError ? error.message : reason(error)
        this.orca.log(`the rule of the queue was not written into ${project.main}: ${record.error}`)
      }
      this.status.fallbacks = [...this.status.fallbacks.filter((f) => samePath(f.project) !== samePath(project.main)), record]
      await this.save()
    }
    this.chain = this.chain.then(run, run)
    return this.chain
  }

  dispose(): void {
    for (const timer of this.timers) clearTimeout(timer)
    this.timers.clear()
  }
}
