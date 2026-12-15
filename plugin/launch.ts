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
// of a new workspace for `workspace.create`. Only a choice of a model or an effort for Claude or Codex, or a session to
// continue, leaves a ticket: any other launch has nothing to add.
//
// A session to continue (task #117): the plugin's own `agent.launch` of a task's agent gone without its report, its
// prompt the message to go on — the ticket names the session, and the hook puts `--resume <session>` into the command
// with the model and effort (plugin/models.ts), so Claude goes on in its chat. A command the hook cannot put it into is
// refused (`{ deny }`): a new Claude with only that message would not know its task; the plugin then launches the agent
// anew with its assignment (plugin/take.ts).
//
// A new workspace whose project has a setup script (`orca.yaml`): Orca starts its agent only after the setup, through
// its own wrapper — on Linux and macOS the command of the hook is then `bash -c 'eval "$ORCA_SEQUENCED_STARTUP_SCRIPT"'`,
// a script that waits for the setup and runs the agent's own command from the variable ORCA_SEQUENCED_STARTUP_COMMAND,
// which the hook does not see (seen on Orca 1.4.x, task #104). For it the hook gives Orca a wrapper of its own and adds
// to the environment of the launch (Orca merges the env a hook adds): a bash script (`STARTUP_SCRIPT`) that puts the
// flags right after the first word of ORCA_SEQUENCED_STARTUP_COMMAND when that word runs the agent, then runs Orca's
// script as before. Orca's wrapper on Windows (PowerShell, an encoded command) is not changed: there the agent starts
// with its own settings, and the log says so.
import { continuable, continueFlags, executableOf, flagsOf, tuned, withChoice, type Choice } from './models.ts'

export type LaunchEvent = { agent: string; workspaceId: string | null; terminalId?: string; command: string }

/** What the hook changes in a launch: its command, and what it adds to the environment of the launch. */
export type LaunchChange = { command: string; env: Record<string, string> }

/** What the hook answers for a launch: its change, its refusal (a session to continue that its command cannot take),
 *  or null — the launch as Orca made it. */
export type LaunchAnswer = LaunchChange | { deny: string } | null

/** Orca's command of an agent that starts after the setup of its workspace, on Linux and macOS. */
export const ORCA_SETUP_WRAPPER = `bash -c 'eval "$ORCA_SEQUENCED_STARTUP_SCRIPT"'`
/** The plugin's command in its place: the script of `STARTUP_SCRIPT`, from the environment — or, should the launch lose
 *  the environment the hook added, Orca's own script, as without the plugin. */
export const PLUGIN_SETUP_WRAPPER = `bash -c 'eval "\${AGENT_QUEUE_STARTUP:-$ORCA_SEQUENCED_STARTUP_SCRIPT}"'`

/**
 * The bash script of `PLUGIN_SETUP_WRAPPER` (also bash 3.2 of macOS): the flags (`AGENT_QUEUE_FLAGS`) right after the
 * first word of Orca's command of the agent when that word — without quotes and directories — is the agent's program
 * (`AGENT_QUEUE_AGENT`); otherwise a line on stderr and the command as Orca made it. Then Orca's script runs as it would
 * have. The flags are only words of the model and effort that passed `tuned` (no space, no quote, no shell character).
 */
export const STARTUP_SCRIPT = [
  'aq_c=${ORCA_SEQUENCED_STARTUP_COMMAND-}',
  'aq_w=${aq_c%%[[:space:]]*}',
  "aq_p=${aq_w//\\'/}",
  'aq_p=${aq_p//\\"/}',
  'aq_p=${aq_p##*/}',
  'if [ -n "$aq_w" ] && [ "$aq_p" = "$AGENT_QUEUE_AGENT" ]; then',
  '  ORCA_SEQUENCED_STARTUP_COMMAND="$aq_w $AGENT_QUEUE_FLAGS${aq_c#"$aq_w"}"',
  '  export ORCA_SEQUENCED_STARTUP_COMMAND',
  'else',
  `  printf '%s\\n' "Agent Queue: the agent's command does not start with $AGENT_QUEUE_AGENT; it starts without the model and effort of the project's settings." >&2`,
  'fi',
  'unset aq_c aq_w aq_p AGENT_QUEUE_FLAGS AGENT_QUEUE_AGENT AGENT_QUEUE_STARTUP',
  'eval "$ORCA_SEQUENCED_STARTUP_SCRIPT"'
].join('\n')

/**
 * The change of a launch's command for a choice (and the session it continues, when given): the flags in the command
 * itself, or — Orca's wrapper of a workspace's setup — the plugin's wrapper with its script and the flags in the
 * environment; null when there is nothing to add or no way to add it (the command stays as Orca made it).
 */
export function changeOf(command: string, choice: Choice, sessionId: string | null = null): LaunchChange | null {
  const direct = withChoice(command, choice, sessionId)
  if (direct !== null) return { command: direct, env: {} }
  const flags = [...continueFlags(choice.agent, sessionId), ...flagsOf(choice)]
  const exe = executableOf(choice.agent)
  if (command.trim() !== ORCA_SETUP_WRAPPER || flags.length === 0 || exe === undefined) return null
  return { command: PLUGIN_SETUP_WRAPPER, env: { AGENT_QUEUE_STARTUP: STARTUP_SCRIPT, AGENT_QUEUE_FLAGS: flags.join(' '), AGENT_QUEUE_AGENT: exe } }
}

/** Where a launch of the plugin happens: a workspace it knows (its id as the plugin calls it, its path), or a workspace
 *  Orca is making (its project and name). */
export type LaunchPlace = { workspaceId?: string | null; path?: string | null; projectId?: string | null; name?: string | null }

/** A ticket: its key, the choice, the place of its launch, until when it waits, and the session the launch continues. */
type Ticket = { key: string; choice: Choice; place: LaunchPlace; until: number; session: string | null }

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
   * replaces the first), `session` — the agent's session the launch continues (only one its agent can: Claude). Nothing
   * when the choice adds nothing and no session is continued. Returns what drops it (the launch failed).
   */
  expect(key: string, choice: Choice, place: LaunchPlace, ms: number = LAUNCH_TICKET_MS, session: string | null = null): () => void {
    this.drop(key)
    this.taken.delete(key)
    const c = tuned(choice)
    const s = continuable(c.agent, session) ? session : null
    if (c.model === null && c.effort === null && s === null) return () => {}
    this.tickets.push({ key, choice: c, place, until: this.now() + ms, session: s })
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
   * The hook `agent.launch.before`: the change of a launch of the plugin that gives it its model and effort, and the
   * session it continues (its ticket taken); a refusal of a launch that must continue a session its command cannot
   * take; or null — a launch of the owner, or one with nothing to add.
   */
  apply(event: LaunchEvent): LaunchAnswer {
    this.expire()
    const at = this.tickets.findIndex((t) => t.choice.agent === event.agent && matches(t.place, event))
    if (at < 0) return null
    const [ticket] = this.tickets.splice(at, 1)
    this.taken.add(ticket.key)
    const change = changeOf(event.command, ticket.choice, ticket.session)
    if (change !== null) return change
    const shown = event.command.length > 120 ? `${event.command.slice(0, 120)}…` : event.command
    if (ticket.session !== null) {
      this.log(`the launch of ${ticket.key}: no ${event.agent} in its command (${shown}), its session ${ticket.session} cannot go on there: refused`)
      return { deny: `Agent Queue: the command of this launch does not start ${event.agent}, so its session ${ticket.session} cannot go on in it; the plugin launches the agent anew with its assignment.` }
    }
    this.log(`the launch of ${ticket.key}: no ${event.agent} in its command (${shown}), started without its model and effort`)
    return null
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
