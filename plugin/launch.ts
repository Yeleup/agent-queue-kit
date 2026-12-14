// The plugin's own launches of agents, and their model and effort. Orca runs the hook `agent.launch.before` for every
// agent it starts — the owner's too —, with the command line it will run, which the hook may change; the event names
// the agent and the workspace but not who asked for the launch. So the plugin says beforehand which launch is its own:
// right before its `agent.launch` (the task's agent in its workspace, plugin/take.ts and plugin/deliver.ts; the review,
// plugin/review.ts) or its `workspace.create` with an agent (a task's new workspace, whose agent Orca starts after the
// setup), it leaves a ticket here — the agent, the workspace (its id and path, or the project and the workspace's
// name), the model and the effort. The hook takes the ticket of the launch it sees, once, and puts the model and effort
// into the command (plugin/models.ts, withChoice); a launch no ticket matches — the owner's — runs as Orca made it.
//
// The workspace of the event is Orca's own id, «<project id>::<path>» for a worktree: a ticket matches by that path
// (the plugin knows the path of a workspace it launches in), by the id the plugin called with, or for a new workspace by
// its project and its name (`agent-issue-N`, Orca may add a suffix to a name taken). A ticket lives until the launch it
// waits for: a minute or two after `agent.launch` returns (Orca may run the hook a moment after it answered), the setup
// of a new workspace for `workspace.create`. Only a choice of a model or an effort for Claude or Codex leaves a ticket:
// any other launch has nothing to add.
import { tuned, withChoice, type Choice } from './models.ts'

export type LaunchEvent = { agent: string; workspaceId: string | null; terminalId?: string; command: string }

/** Where a launch of the plugin happens: a workspace it knows (its id as the plugin calls it, its path), or a workspace
 *  Orca is making (its project and name). */
export type LaunchPlace = { workspaceId?: string | null; path?: string | null; projectId?: string | null; name?: string | null }

type Ticket = { key: string; choice: Choice; place: LaunchPlace; until: number }

/** How long a ticket of `agent.launch` waits for its hook after the launch was asked for. */
export const LAUNCH_TICKET_MS = 2 * 60_000

/** A path as compared: separators unified, no trailing separator, case kept (Linux and macOS compare it so). */
const samePath = (p: string): string => p.replace(/\\/g, '/').replace(/\/+$/, '')
const lastPart = (p: string): string => samePath(p).split('/').pop() ?? ''

/** The project and path of Orca's id of a worktree, «<project>::<path>»; null for another kind of id. */
export function placeOf(workspaceId: string | null): { projectId: string; path: string } | null {
  if (workspaceId === null) return null
  const at = workspaceId.indexOf('::')
  if (at <= 0) return null
  return { projectId: workspaceId.slice(0, at), path: workspaceId.slice(at + 2) }
}

export class Launches {
  private readonly tickets: Ticket[] = []
  /** The keys whose ticket a launch took since it was left. */
  private readonly taken = new Set<string>()

  constructor(
    private readonly now: () => number = Date.now,
    private readonly log: (message: string) => void = () => {}
  ) {}

  /**
   * Leaves the ticket of a launch the plugin is about to ask for; `key` names it (a second ticket of the same key
   * replaces the first). Nothing when the choice adds nothing. Returns what drops it (the launch failed).
   */
  expect(key: string, choice: Choice, place: LaunchPlace, ms: number = LAUNCH_TICKET_MS): () => void {
    this.drop(key)
    this.taken.delete(key)
    const c = tuned(choice)
    if (c.model === null && c.effort === null) return () => {}
    this.tickets.push({ key, choice: c, place, until: this.now() + ms })
    return () => this.drop(key)
  }

  /** Whether a ticket of the key waits for its launch. */
  waiting(key: string): boolean {
    this.expire()
    return this.tickets.some((t) => t.key === key)
  }

  /** Whether a launch took the ticket of the key (since the last one was left). */
  used(key: string): boolean {
    return this.taken.has(key)
  }

  /** Drops the ticket of a key. */
  drop(key: string): void {
    for (let i = this.tickets.length - 1; i >= 0; i--) if (this.tickets[i].key === key) this.tickets.splice(i, 1)
  }

  /**
   * The hook `agent.launch.before`: the command of a launch of the plugin with its model and effort (its ticket taken),
   * or null — a launch of the owner, or one with nothing to add.
   */
  apply(event: LaunchEvent): string | null {
    this.expire()
    const at = this.tickets.findIndex((t) => t.choice.agent === event.agent && matches(t.place, event))
    if (at < 0) return null
    const [ticket] = this.tickets.splice(at, 1)
    this.taken.add(ticket.key)
    const command = withChoice(event.command, ticket.choice)
    if (command === null) this.log(`the launch of ${ticket.key}: no ${event.agent} in its command, started without its model and effort`)
    return command
  }

  private expire(): void {
    const now = this.now()
    for (let i = this.tickets.length - 1; i >= 0; i--) if (this.tickets[i].until < now) this.tickets.splice(i, 1)
  }
}

/** Whether the workspace of a launch is the one a ticket waits in. */
function matches(place: LaunchPlace, event: LaunchEvent): boolean {
  if (event.workspaceId === null) return false
  if (place.workspaceId && event.workspaceId === place.workspaceId) return true
  const orca = placeOf(event.workspaceId)
  if (orca === null) return false
  if (place.path && samePath(orca.path) === samePath(place.path)) return true
  if (place.name && place.projectId && orca.projectId === place.projectId) {
    const name = lastPart(orca.path)
    return name === place.name || (name.startsWith(`${place.name}-`) && /^[0-9]+$/.test(name.slice(place.name.length + 1)))
  }
  return false
}
