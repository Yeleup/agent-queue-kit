// A stand-in for the Orca of one computer as the taking of tasks uses it (plugin/take.ts, plugin/take.test.ts): its
// workspaces, the agents in them, the plugin's storage, and every host call in order. `workspace.create` makes a
// workspace on the branch the plugin's hook names (`branch`, the stand-in of workspace.create.before) and starts its
// agent, or fails as a setup Orca could not run; an agent can stop (`stopAgent`) and be resumed with its session. The
// command an agent is started with is Orca's (`<agent> --flags of Orca -- <prompt>`) as the plugin's hook leaves it
// (`launchHook`, the stand-in of agent.launch.before, which Orca runs for a new agent and never for a resumed one); with
// `setupScript` a new workspace's agent starts after the setup, and the hook sees Orca's wrapper of it instead (the
// agent's own command in the environment, `startup`), as the real Orca on Linux and macOS. The
// names, paths, ids and texts are invented. Orca never loads this file: no entry of orca-plugin.json imports it.
//
// For the steps after the hand-in (plugin/deliver.ts, plugin/deliver.test.ts) it also keeps the terminals the plugin
// opens (`terminal.create`): a new one shows a prompt; the line it opens with (`command`), as the shell runs it, prints
// the mark of its start (unless `starts` says the line never begins) and runs each command up to a mark of plugin/check.ts,
// which ends as `outcome` decides — passed, failed, or still running until `finish` —; `orca worktree rm --worktree
// 'path:<path>'` removes that workspace, as Orca would. `terminal.create` with a line can fail as Orca did not answer,
// after making the terminal or before (`createFails`; a terminal without a line — the one that tells the shell on
// Windows — opens as usual). Text typed into an agent's terminal is a message to the agent (`messages`);
// notifications are kept in `notifications`.
//
// A closed terminal (`close` — a person closes its tab —, or `terminal.close`; task #155) answers `terminal.read` as the
// real Orca 1.4.322 does: with success, no line, `truncated` false — and `terminal.list` of its workspace no longer has it.
// With `closedReads` «error» it answers as an earlier Orca, and as any Orca after a restart: no such terminal. The list
// comes whole, in part — `truncated`, the plugin's terminals not in it — or not at all (`lists`).
//
// A terminal ends by itself (`exits` — its shell exited, or was killed —; task #157): the list no longer has it at once,
// and `terminal.read` answers as the real Orca 1.4.324 does — with its last lines, 120 at most (`endedReads` «lines») —,
// or as an earlier Orca, which kept nothing of it («empty»: as of a closed one). An Orca restarted since knows no such
// terminal (`closedReads` «error»).
//
// Like the real Orca, it types a plugin's text (`terminal.sendText`) only into a terminal of the workspace open in its
// window (`focused`): any other is refused with Orca's own error, `terminal is outside the active worktree`.
// `workspace.open` and `terminal.focus` show a workspace there; `workspace.readContext` names it.
//
// `workspace.open` answers before the window switched (task #163), as the real Orca 1.4.327 does (0.2–0.4 s): the next
// `opensAfter` calls that look at the window — `workspace.readContext`, `terminal.close`, `terminal.sendText` — still see
// the workspace that was there; `settled` tells where the window ends up. And `terminal.close` closes only a terminal
// this plugin opened (`terminal.create`, `agent.launch`, `agent.resume`; Orca keeps that list in its memory, `own`) or one
// of the workspace open in its window; any other, also one Orca no longer knows, is refused with Orca's own words. The
// agent Orca started with its workspace is not the plugin's. The main checkout of a project (`mains`, mainOf) is a workspace
// of Orca too, where the plugin runs the lines of Orca's CLI; kept apart from the workspaces of the tasks (`workspaces`). `orca terminal close --terminal '<id>' --json` in a plugin's
// terminal closes any terminal whatever the window shows — or fails (`outcome` «fail»; an id Orca does not know), or
// hangs (`outcome` null). `restart` restarts Orca (below): no terminal keeps its id, none is the plugin's any more. `cut`
// stops the plugin in the middle of a call of Orca: it never gets the answer — the test then goes on with a new plugin on
// the same Orca.
//
// An agent Orca started — for a new workspace, `agent.launch`, `agent.resume` — is among its agents only a while later
// (task #167), as the real Orca 1.4.327 lists one once its hooks reported: the next `listsAfter` looks at the agents of its
// workspace (`agents.list`) do not have it yet, though it runs and its terminal is there; `appear` lists it at once, and
// so does an event of it (plugin/fixtures/stand.ts). And `restart` does what the real Orca does by itself when it starts
// again: it opens the chats of the agents of the workspace its window shows, and of no other — the same session, a new
// terminal (its id changes twice: an empty tab first, then the agent in it), `done`, no new message, the end of the former
// chat on its screen. A session that goes on (`--resume`, `agent.resume`) prints that end too, then its new prompt.
//
// A person drags the tab of a terminal into another workspace (`moveTab`; task #164), as the real Orca lets them since
// 1.4.327: `agents.list` and `terminal.list` of the workspace it left have it no more, those of the new one do; the
// terminal keeps its id, the agent its session and its process. `agent.resume` takes for the running agent of a session
// only one of the workspace it is asked for: elsewhere Orca starts a second one. A workspace Orca removes takes the
// agents in it along, never one whose tab moved out. Orca may not answer who is in a workspace (`silentAgents`), or list
// its workspaces in part or not at all (`workspaceLists`).
//
// For «Ждёт тебя» (plugin/take.ts, screen A4) an agent's terminal shows lines (`screens`; `ask` puts a question there
// and makes the agent wait): `terminal.read` reads them, `terminal.sendText` types into it as `typing` says, and an
// agent that gets an answer works again (`worksOnAnswer`).
//
// For Orca's setup before the agent (task #108) — a project whose orca.yaml has `setupAgentStartupPolicy:
// wait-for-setup` (`waitForSetup`) —, `workspace.create` opens the terminal «Setup» and the agent's terminal, whose
// Orca's wrapper prints that it waits, and answers at once with the id of that terminal, as the real Orca does; the
// agent is not among `agents.list` until its hooks report. `endSetup` ends the setup with its exit code (the wrapper
// says so, and on 0 the agent starts), `setupTimesOut` ends Orca's wait (exit 124). With `firstRun` Claude Code was
// never run on this computer: it stands on its first screen (the choice of a theme) and reports nothing until the
// owner passes it there (`passFirstScreen`). The lines are Orca's and Claude Code's own (Orca 1.4.x).
//
// For a setup Orca skipped (task #138) — orca.yaml asks for one, yet Orca starts the agent of a new workspace at once —
// `skipsSetup` starts it without a word of a setup, its terminal showing first the shell's line of its launch (`$
// <command>`), as Orca types the command into the shell; a silent agent (`silent`) is listed once its hooks report
// (`appear`). A new workspace whose path is taken gets Orca's suffix: `agent-issue-12043-2`.
//
// For an agent started again without its report (task #117) it keeps the chat of each session (`chats`: the prompts it
// got — the launch's, sent once the agent is ready — in order) and runs Claude Code's `--resume <session>` of a command
// as Claude Code does: the same session goes on, its chat kept and the launch's prompt its next message; a session
// whose history is gone on this computer (`lostSessions`) does not — Claude Code says so and exits, no agent in its
// terminal. A launch the hook refuses (`{ deny }`) is refused with the hook's reason, no agent started. The hook may
// answer later (`launchHook` returns a promise), as a worker's hook does.
//
// For an agent whose background command hung or is gone (task #159) `agents.list` can list it without its terminal
// (`unnamed`), and `agent.launch` can fail as Orca did not answer, after starting the agent or before (`launchFails`).
//
// For the setup approved in the panel (task #144) a line of a plugin's terminal runs Orca's CLI `orca worktree create
// --repo id:<project> --name <name> --base-branch <base> --setup run --agent <agent> … --prompt <prompt> --json` as Orca
// does: the hook workspace.create.before names the branch, the setup runs whatever `skipsSetup` says — Orca's own
// trust of the setup does not stop an explicit `--setup run` —, unless Orca skips it even so (`cliSkipsSetup`); with
// `waitForSetup` the agent waits for it, otherwise it starts at once beside it; `--model` and `--effort` are kept on
// the agent (`cliOptions`). The CLI can fail before making the workspace (`cliError`); its arguments are kept (`cli`).
//
// For «Перевести на плагин» (plugin/move.ts, plugin/move.test.ts) it keeps Orca's automations (`automations`):
// `automation.list` lists them, `automation.update` switches one as the person allows it (`consent`: allowed, declined
// — `cancelled` —, or Orca could not ask — `consent-unavailable`), or fails as Orca did not answer (`automationFails`).
import { ORCA_SETUP_WRAPPER, type LaunchAnswer, type LaunchEvent } from '../launch.ts'
import type { Host } from '../take.ts'

/** What Orca's wrapper of a setup prints in the agent's terminal (Orca 1.4.x, the same on every platform). */
export const ORCA_WAIT = 'Waiting for setup to finish before starting agent...'
export const ORCA_PASSED = 'Setup finished; starting agent.'
export const orcaFailed = (code: number): string => `Setup failed (exit ${code}); skipping agent startup. See the Setup terminal for details.`
export const ORCA_TIMEOUT = 'Timed out waiting for setup before starting agent.'
/** Claude Code's first screen on a computer where it never ran: the choice of a theme. */
export const FIRST_SCREEN_LINES = [
  ' Welcome to Claude Code',
  '',
  " Let's get started.",
  '',
  ' Choose the text style that looks best with your terminal',
  ' To change this later, run /theme',
  '',
  ' ❯ 1. Dark mode ✔',
  '   2. Light mode',
  '   3. Dark mode (colorblind-friendly)',
  '   4. Light mode (colorblind-friendly)'
]

export type FakeWorkspace = { id: string; kind: 'worktree'; name: string; projectId: string; path: string; branch: string | null; hostId: string }
/** The main checkout of a project, as Orca lists it among its workspaces. */
export const mainOf = (projectId: string, path: string, name: string): FakeWorkspace => ({ id: 'ws-main', kind: 'worktree', name, projectId, path, branch: 'master', hostId: 'local' })
export type FakeAgent = {
  terminalId: string
  agent: string
  state: 'working' | 'blocked' | 'waiting' | 'done'
  sessionId: string | null
  workspaceId: string
  /** The command its terminal ran: the hook's, or Orca's own; a resumed agent's is Orca's command of the resume. */
  command: string
  /** The prompt of its launch (`agent.launch`, `workspace.create`): Orca sends it once the agent is ready. */
  prompt?: string
  /** What the hook added to the environment of its launch. */
  env?: Record<string, string>
  /** Started after the setup: Orca's own command of the agent, which its wrapper runs from the environment. */
  startup?: string
  /** Task #144: the model and effort Orca's CLI was given for it (`--model`, `--effort`). */
  cliOptions?: { model?: string; effort?: string }
  /** Not among `agents.list`: its hooks never reported — it waits for the setup, stands on Claude Code's first screen,
   *  or its terminal only shows why Orca did not start it (`exited`). */
  listed?: boolean
  /** No agent runs in its terminal: Orca's wrapper ended there (the setup failed, or Orca's wait ran out). */
  exited?: boolean
  /** Task #159: `agents.list` lists it without its terminal (`terminalId` null). */
  unnamed?: boolean
  /** Task #167: how many more looks at the agents of its workspace do not have it yet: it was started a moment ago. */
  late?: number
  /** Since when its state is what it is, as `agents.list` says it (`stateStartedAt`); absent — 0, Orca does not say. */
  since?: number
}
/** The most lines the real Orca 1.4.324 keeps of a terminal that ended by itself. */
export const ENDED_LINES = 120
/** The most terminals of a workspace the real Orca lists for a plugin. */
export const LISTED_MAX = 50
/** A terminal the plugin opened: its output lines, the lines it ran (the one it opened with, or typed), the commands of
 *  them still to end (the first one running, its mark `running`), whether it is closed, and whether it ended by itself. */
export type FakeTerminal = {
  id: string
  workspaceId: string
  title: string
  lines: string[]
  sent: string[]
  queue: { mark: string; text: string }[]
  running: string | null
  closed: boolean
  exited?: boolean
}
export type FakeAutomation = { id: string; name: string; projectId: string | null; enabled: boolean }

export type FakeOrca = {
  orca: Host
  workspaces: FakeWorkspace[]
  agents: FakeAgent[]
  storage: Map<string, unknown>
  calls: { method: string; params: Record<string, unknown> }[]
  logs: string[]
  /** The branch the plugin's hook gives a workspace being created (project id, name); Orca's own name otherwise. */
  branch: (projectId: string, name: string) => string | undefined | Promise<string | undefined>
  /** The change the plugin's hook agent.launch.before makes to the launch of a new agent (null: Orca's own command), or
   *  its refusal. */
  launchHook: (event: LaunchEvent) => LaunchAnswer | Promise<LaunchAnswer>
  /** The chat of each session on this computer: the prompts it got, in order (task #117). */
  chats: Map<string, string[]>
  /** Sessions whose history is gone on this computer: Claude Code cannot go on with them (`--resume`). */
  lostSessions: Set<string>
  /** `agent.launch` answers with the agent's terminal at once and runs the hook and the agent after it, as the real Orca
   *  may (its hook a moment after it answered: plugin/launch.ts). */
  answersFirst: boolean
  /** The project has a setup script: the agent of a new workspace starts after it, through Orca's wrapper. */
  setupScript: boolean
  /** The next `workspace.create` fails with this error (code, retryable) after making the workspace, or before. */
  createError: { code: string; message: string; retryable: boolean; made: boolean } | null
  /** The project asks Orca to start the agent of a new workspace after its setup (`wait-for-setup`): the terminal
   *  «Setup» runs it, the agent's terminal waits (task #108). */
  waitForSetup: boolean
  /** Claude Code was never run on this computer: an agent of it stands on its first screen once it starts. */
  firstRun: boolean
  /** The agent `workspace.create` starts beside the setup reports nothing: its hooks are silent. */
  silent: boolean
  /** Orca skips the setup orca.yaml asks for (task #138): the agent of a new workspace starts at once, its terminal
   *  showing the shell's line of its launch and no word of a setup. */
  skipsSetup: boolean
  /** Task #144: Orca skips the setup even when its CLI is asked for it (`--setup run`): the settings of the project. */
  cliSkipsSetup: boolean
  /** Task #144: the next `orca worktree create` of a terminal fails with this, no workspace made. */
  cliError: string | null
  /** Task #144: the arguments of every `orca worktree create` a terminal ran, by option. */
  cli: Record<string, string | true>[]
  /** The hooks of an agent report — a silent one, or one started a moment ago —: Orca lists it. */
  appear(terminalId: string): void
  /** Task #167: how many looks at the agents of a workspace (`agents.list`) an agent Orca just started is not in them. */
  listsAfter: number
  /** The setup of a workspace ends with its exit code: Orca's wrapper starts the agent (0) or says why not. */
  endSetup(workspaceId: string, code: number): void
  /** Orca's wait for the setup of a workspace runs out (exit 124). */
  setupTimesOut(workspaceId: string): void
  /** The owner passes Claude Code's first screen in a terminal: the same agent starts there, its hooks report. */
  passFirstScreen(terminalId: string): void
  /** The main checkouts of the projects open in Orca (task #163); none — not open there. */
  mains: FakeWorkspace[]
  /** The workspace open in Orca's window as Orca sees it now; set — the person opened another one. */
  focused: string | null
  /** How many looks at the window after `workspace.open` still see the workspace that was there (task #163). */
  opensAfter: number
  /** The workspace the window shows once a switch under way is over. */
  settled(): string | null
  /** The terminals this plugin opened, as Orca remembers them until it restarts (task #163). */
  own: Set<string>
  /** Orca restarts (tasks #163, #167): every terminal is gone, and Orca opens the chats of the agents that come `back` —
   *  by default those of the workspace its window shows, as the real one —: each in a new terminal, with its session, its
   *  turn over, the end of its former chat on the screen. Answers them. */
  restart(back?: readonly FakeAgent[]): FakeAgent[]
  /** The plugin stops in the middle of the first call `at` names (task #163) — Orca did what it asked (`made`), or not —:
   *  resolves then; the call never answers. */
  cut(at: (method: string, params: Record<string, unknown>) => boolean, made?: boolean): Promise<void>
  /** A person drags the tab of a terminal — an agent's, or one the plugin opened — into another workspace (task #164). */
  moveTab(terminalId: string, workspaceId: string): void
  /** The workspaces whose `agents.list` Orca does not answer (task #164). */
  silentAgents: Set<string>
  /** How `workspace.list` answers: every workspace, a part — without those of other projects than the first —, or not. */
  workspaceLists: 'whole' | 'part' | 'fails'
  /** The next `agent.launch` fails as Orca did not answer: after starting the agent (`made`), or before (task #159). */
  launchFails: { made: boolean } | null
  terminals: FakeTerminal[]
  /** How a command of a plugin's terminal ends: passed, failed, or null — running until `finish`. */
  outcome: (text: string, terminal: FakeTerminal) => 'pass' | 'fail' | null
  /** Whether the line a terminal opens with begins (its shell runs it); otherwise the terminal shows only its prompt. */
  starts: (line: string, terminal: FakeTerminal) => boolean
  /** A person closes a terminal the plugin opened: what runs in it stops. */
  close(terminalId: string): void
  /** How `terminal.read` answers of a closed terminal: with success and nothing in it (Orca 1.4.322), or with an error. */
  closedReads: 'empty' | 'error'
  /** The shell of a terminal the plugin opened ends by itself: what runs in it stops, Orca lists it no more. */
  exits(terminalId: string): void
  /** How `terminal.read` answers of a terminal that ended by itself: with its last lines (Orca 1.4.324), or with nothing. */
  endedReads: 'lines' | 'empty'
  /** How `terminal.list` answers: the whole list, a part without the plugin's terminals, or not at all. */
  lists: 'whole' | 'part' | 'fails'
  /** The next `terminal.create` with a line fails as Orca did not answer: after making the terminal (`made`), or before. */
  createFails: { made: boolean } | null
  /** Text typed into an agent's terminal. */
  messages: { terminalId: string; text: string }[]
  notifications: { title: string; body?: string }[]
  callsOf(method: string): Record<string, unknown>[]
  stopAgent(terminalId: string): void
  /** The command running in a terminal ends; the next ones of its line run on. */
  finish(terminalId: string, outcome: 'pass' | 'fail'): void
  /** The plugin's terminal with this title (the last one). */
  terminal(title: string): FakeTerminal | undefined
  /** The lines each agent's terminal shows, by its id. */
  screens: Map<string, string[]>
  /** What typing into an agent's terminal does: shows the text there; takes it and shows nothing (an agent not ready);
   *  is refused (`accepted` false); or fails as Orca did not answer. */
  typing: 'shows' | 'lost' | 'refused' | 'fails'
  /** An agent works again once an answer is typed into its terminal with Enter. */
  worksOnAnswer: boolean
  /** `terminal.read` of an agent's terminal fails. */
  readFails: boolean
  /** The agent of a terminal asks: its question is its newest lines, under them its empty input, and it waits. */
  ask(terminalId: string, question: string[], state?: 'waiting' | 'blocked'): void
  /** Orca's automations; how the person answers Orca's question before one the plugin did not create is changed. */
  automations: FakeAutomation[]
  consent: 'allow' | 'cancelled' | 'consent-unavailable'
  automationFails: boolean
}

const hostError = (code: string, message: string, retryable = false) => Object.assign(new Error(message), { code, retryable })

/** The frame of an agent's input box, as its terminal draws it. */
const INPUT_TOP = `╭${'─'.repeat(42)}╮`
const INPUT_BOTTOM = `╰${'─'.repeat(42)}╯`

/** The host methods this stand-in answers, for a mockHost of orca/testing that hands them over (`results`). */
export const ORCA_METHODS = [
  'workspace.list',
  'workspace.readContext',
  'workspace.create',
  'workspace.rename',
  'workspace.open',
  'agents.list',
  'agent.launch',
  'agent.resume',
  'terminal.close',
  'terminal.focus',
  'terminal.create',
  'terminal.list',
  'terminal.read',
  'terminal.sendText',
  'notifications.show',
  'automation.list',
  'automation.update'
] as const

export function fakeOrca(options: { root?: string; storage?: Map<string, unknown> } = {}): FakeOrca {
  const root = options.root ?? '/work/wt'
  let terminals = 0
  let sessions = 0
  /** The terminals of agents that stopped by themselves. */
  const stopped = new Set<string>()
  /** Ids no agent here has or had: a test may bring agents of its own, and Orca never gives one id twice. */
  const newTerminal = (): string => {
    const id = `term-${++terminals}`
    return closedAgents.has(id) || stopped.has(id) || world.agents.some((a) => a.terminalId === id) ? newTerminal() : id
  }
  const newSession = (): string => {
    const id = `session-${++sessions}`
    return world.agents.some((a) => a.sessionId === id) ? newSession() : id
  }
  let shown: string | null = null
  /** The window switches (`workspace.open`): where to, and how many looks still see the old workspace. */
  let opening: { to: string; looks: number } | null = null
  /** The workspace the window shows, as a call that depends on it sees it. */
  const looksAt = (): string | null => {
    if (opening !== null && opening.looks-- <= 0) world.settled()
    return shown
  }
  /** Every workspace Orca has. */
  const places = (): FakeWorkspace[] => [...world.mains, ...world.workspaces]
  /** What the terminal of each session showed last, without its empty input box: the end of its chat (task #167). */
  const ends = new Map<string, string[]>()
  const isInput = (l: string): boolean => l === INPUT_TOP || l === INPUT_BOTTOM || l.startsWith('│ >')
  const keepEnd = (a: FakeAgent) => {
    const lines = (world.screens.get(a.terminalId) ?? []).filter((l) => !isInput(l))
    if (a.sessionId !== null && lines.length > 0) ends.set(a.sessionId, lines)
  }
  /** A message of the person as an agent's terminal shows it, wrapped at 40 columns. */
  const typed = (text: string): string[] => (text.match(/.{1,40}/gu) ?? ['']).map((part, i) => (i === 0 ? `> ${part}` : `  ${part}`))
  /** The end of a session's chat as Claude Code prints it when the session goes on: what its terminal showed last — or,
   *  never shown, the prompts it got —, the new `prompt`, the empty input box. */
  const endOf = (sessionId: string | null, prompt?: string): string[] => {
    if (sessionId === null) return []
    const chat = ends.get(sessionId) ?? (world.chats.get(sessionId) ?? []).flatMap((p) => [...typed(p), ''])
    return [...chat, ...(prompt === undefined ? [] : ['', ...typed(prompt)]), INPUT_TOP, '│ >                                        │', INPUT_BOTTOM]
  }
  let cutting: { at: (method: string, params: Record<string, unknown>) => boolean; made: boolean; done: () => void } | null = null
  const world: FakeOrca = {
    orca: null as unknown as Host,
    workspaces: [],
    mains: [],
    agents: [],
    storage: options.storage ?? new Map(),
    calls: [],
    logs: [],
    branch: () => undefined,
    launchHook: () => null,
    chats: new Map(),
    lostSessions: new Set(),
    answersFirst: false,
    setupScript: false,
    createError: null,
    waitForSetup: false,
    firstRun: false,
    silent: false,
    skipsSetup: false,
    cliSkipsSetup: false,
    cliError: null,
    cli: [],
    get focused() {
      return shown
    },
    set focused(id) {
      shown = id
      opening = null
    },
    opensAfter: 1,
    settled() {
      if (opening !== null) shown = opening.to
      opening = null
      return shown
    },
    own: new Set(),
    listsAfter: 1,
    restart(back) {
      const window = world.settled()
      const opened = back ?? world.agents.filter((a) => window !== null && a.workspaceId === window && a.sessionId !== null && !a.exited)
      for (const a of [...world.agents, ...opened]) keepEnd(a)
      world.own.clear()
      world.closedReads = 'error'
      for (const t of world.terminals) t.closed = true
      const again = opened.map((a): FakeAgent => {
        newTerminal() // the empty tab Orca opens first
        return { ...a, terminalId: newTerminal(), state: 'done', late: 0, since: 0, unnamed: false }
      })
      for (const a of again) world.screens.set(a.terminalId, endOf(a.sessionId))
      world.agents = again
      return again
    },
    cut: (at, made = false) => new Promise((resolve) => void (cutting = { at, made, done: () => resolve() })),
    moveTab(terminalId, workspaceId) {
      if (!places().some((w) => w.id === workspaceId)) throw new Error(`no workspace ${workspaceId}`)
      const tab = world.agents.find((a) => a.terminalId === terminalId) ?? world.terminals.find((t) => t.id === terminalId && !t.closed)
      if (!tab) throw new Error(`no open terminal ${terminalId}`)
      tab.workspaceId = workspaceId
    },
    silentAgents: new Set(),
    workspaceLists: 'whole',
    launchFails: null,
    terminals: [],
    outcome: () => 'pass',
    starts: () => true,
    createFails: null,
    closedReads: 'empty',
    endedReads: 'lines',
    lists: 'whole',
    messages: [],
    notifications: [],
    screens: new Map(),
    typing: 'shows',
    worksOnAnswer: true,
    readFails: false,
    automations: [],
    consent: 'allow',
    automationFails: false,
    callsOf: (method) => world.calls.filter((c) => c.method === method).map((c) => c.params),
    stopAgent(terminalId) {
      stopped.add(terminalId)
      for (const a of world.agents) if (a.terminalId === terminalId) keepEnd(a)
      world.agents = world.agents.filter((a) => a.terminalId !== terminalId)
    },
    endSetup(workspaceId, code) {
      const setup = world.terminals.find((t) => t.workspaceId === workspaceId && t.title === 'Setup')
      if (setup) setup.lines.push(`__ORCA_SETUP_COMPLETE__:tok-${workspaceId}:${code}`, '$ ')
      for (const a of world.agents.filter((x) => x.workspaceId === workspaceId && x.listed === false && !x.exited)) {
        if (!(world.screens.get(a.terminalId) ?? []).includes(ORCA_WAIT)) continue
        if (code !== 0) {
          exit(a, orcaFailed(code))
          continue
        }
        show(a, [ORCA_PASSED])
        begin(a)
      }
    },
    setupTimesOut(workspaceId) {
      for (const a of world.agents.filter((x) => x.workspaceId === workspaceId && x.listed === false && !x.exited)) exit(a, ORCA_TIMEOUT)
    },
    appear(terminalId) {
      const a = world.agents.find((x) => x.terminalId === terminalId)
      if (!a || a.exited) throw new Error(`no agent in ${terminalId}`)
      report(a)
    },
    passFirstScreen(terminalId) {
      const a = world.agents.find((x) => x.terminalId === terminalId)
      if (!a || a.exited) throw new Error(`no agent in ${terminalId}`)
      world.screens.set(terminalId, [...(world.screens.get(terminalId) ?? []).filter((l) => !FIRST_SCREEN_LINES.includes(l)), ' ✻ Welcome to Claude Code!'])
      report(a)
    },
    close(terminalId) {
      const t = world.terminals.find((x) => x.id === terminalId)
      if (!t || t.closed) throw new Error(`no open terminal ${terminalId}`)
      t.closed = true
    },
    exits(terminalId) {
      world.close(terminalId)
      const t = world.terminals.find((x) => x.id === terminalId) as FakeTerminal
      t.exited = true
    },
    finish(terminalId, outcome) {
      const t = world.terminals.find((x) => x.id === terminalId)
      if (!t || t.running === null || t.closed) throw new Error(`nothing runs in ${terminalId}`)
      const command = t.queue[0]
      if (outcome === 'pass' && /orca worktree create /.test(command.text)) return void created(t, command)
      end(t, t.queue.shift() as { mark: string; text: string }, outcome)
      t.running = null
      next(t)
    },
    terminal: (title) => world.terminals.filter((t) => t.title === title).at(-1),
    ask(terminalId, question, state = 'waiting') {
      const a = world.agents.find((x) => x.terminalId === terminalId)
      if (a) a.state = state
      const lines = world.screens.get(terminalId) ?? []
      world.screens.set(terminalId, [...lines, '', ...question.map((l, i) => (i === 0 ? `⏺ ${l}` : `  ${l}`)), '', INPUT_TOP, '│ >                                        │', INPUT_BOTTOM])
    }
  }
  let opened = 0
  /** The terminals of agents closed in Orca. */
  const closedAgents = new Set<string>()
  /** Whether Orca has an open terminal with this id. */
  const has = (terminalId: string): boolean => world.agents.some((a) => a.terminalId === terminalId) || world.terminals.some((t) => t.id === terminalId && !t.closed)
  /** Orca closes a terminal: what runs in it stops. */
  const shut = (terminalId: string) => {
    const t = world.terminals.find((x) => x.id === terminalId)
    if (t) Object.assign(t, { closed: true, exited: false })
    if (world.agents.some((a) => a.terminalId === terminalId)) closedAgents.add(terminalId)
    world.stopAgent(terminalId)
  }
  /** The terminal a line of Orca's CLI closes (task #163), its id unquoted as each shell of plugin/check.ts quotes it. */
  const closedBy = (text: string): string | null => {
    const id = /orca terminal close /.test(text) ? optionsOf(text).terminal : undefined
    return typeof id === 'string' ? id : null
  }
  /** A command's end: Orca removes the workspace `orca worktree rm` names when it passes; its mark is printed. */
  const end = (t: FakeTerminal, command: { mark: string; text: string }, outcome: 'pass' | 'fail') => {
    const closes = closedBy(command.text)
    if (closes !== null && outcome === 'pass') shut(closes)
    const removed = /orca worktree rm --worktree 'path:([^']+)'/.exec(command.text)?.[1]
    if (removed && outcome === 'pass') {
      const gone = world.workspaces.filter((w) => w.path === removed).map((w) => w.id)
      world.workspaces = world.workspaces.filter((w) => w.path !== removed)
      for (const a of world.agents.filter((x) => gone.includes(x.workspaceId))) shut(a.terminalId)
    }
    t.lines.push(`${command.mark}-${outcome}`)
  }
  /** The commands of a terminal's line run in order until one runs on (`outcome` null); then the prompt. Orca's CLI
   *  that makes a workspace (task #144) runs on until Orca answered it. */
  const next = (t: FakeTerminal) => {
    while (t.queue.length > 0) {
      let outcome = world.outcome(t.queue[0].text, t)
      if (outcome === null) {
        t.running = t.queue[0].mark
        return
      }
      const command = t.queue[0]
      const closes = closedBy(command.text)
      if (outcome === 'pass' && closes !== null && !has(closes)) {
        t.lines.push('{"ok":false,"error":{"code":"terminal_handle_stale"}}')
        outcome = 'fail'
      }
      if (outcome === 'pass' && /orca worktree create /.test(command.text)) return void created(t, command)
      end(t, t.queue.shift() as { mark: string; text: string }, outcome)
    }
    t.running = null
    t.lines.push('$ ')
  }
  /** A line as the shell runs it: its echo after the prompt, the mark of its start (in any shell's spelling of
   *  plugin/check.ts), then its commands, each up to the mark of its exit code. */
  const run = (t: FakeTerminal, line: string) => {
    t.sent.push(line)
    t.lines.push(`$ ${line}`)
    const start = /(aq-check-[a-z0-9]+)-(?:"|' \+ '|\^)?start/.exec(line)?.[1]
    if (start) {
      if (!world.starts(line, t)) return
      t.lines.push(`${start}-start`)
    }
    let from = 0
    for (const m of line.matchAll(/(aq-check-[a-z0-9]+(?:-(?:[0-9]+|rm))?)-(?:"|' \+ '|\^)?pass/g)) {
      const to = (m.index ?? 0) + m[0].length
      t.queue.push({ mark: m[1], text: line.slice(from, to) })
      from = to
    }
    next(t)
  }
  /** Orca's CLI makes the workspace of a line (task #144); the line goes on once Orca answered it. */
  const created = (t: FakeTerminal, command: { mark: string; text: string }): Promise<void> => {
    t.running = command.mark
    return cliCreate(command.text, t).then((made) => {
      if (t.running !== command.mark || t.closed) return
      t.queue.shift()
      end(t, command, made ? 'pass' : 'fail')
      t.running = null
      next(t)
    })
  }
  /** The options of a line of Orca's CLI, unquoted as each shell of plugin/check.ts quotes them. */
  const optionsOf = (text: string): Record<string, string | true> => {
    const out: Record<string, string | true> = {}
    for (const m of text.matchAll(/--([a-z][a-z-]*)(?:\s+('(?:[^']|'\\''|'')*'|"[^"]*"|[^\s'"()-][^\s()]*))?/g)) {
      const raw = m[2]
      out[m[1]] =
        raw === undefined ? true : raw.startsWith("'") ? raw.slice(1, -1).replace(/'\\''/g, "'").replace(/''/g, "'") : raw.startsWith('"') ? raw.slice(1, -1) : raw
    }
    return out
  }
  /** `orca worktree create` of a terminal (task #144): the workspace as `workspace.create` makes it, its setup run. */
  const cliCreate = async (text: string, t: FakeTerminal): Promise<boolean> => {
    const o = optionsOf(text)
    world.cli.push(o)
    const error = world.cliError
    world.cliError = null
    if (error !== null) {
      t.lines.push(`Error: ${error}`)
      return false
    }
    try {
      const made = await create(
        { projectId: String(o.repo).replace(/^id:/, ''), name: String(o.name), agent: o.agent === undefined ? undefined : String(o.agent), prompt: typeof o.prompt === 'string' ? o.prompt : undefined },
        { cli: true, model: typeof o.model === 'string' ? o.model : undefined, effort: typeof o.effort === 'string' ? o.effort : undefined }
      )
      t.lines.push(JSON.stringify({ result: { worktree: { id: made.workspaceId } } }))
      return true
    } catch (e) {
      t.lines.push(`Error: ${(e as Error).message}`)
      return false
    }
  }
  /** The workspace of a terminal: the plugin's, or an agent's. */
  const workspaceOf = (terminalId: string): string | null =>
    world.terminals.find((x) => x.id === terminalId)?.workspaceId ?? world.agents.find((a) => a.terminalId === terminalId)?.workspaceId ?? null
  /** Lines an agent's terminal prints. */
  const show = (a: FakeAgent, lines: string[]) => world.screens.set(a.terminalId, [...(world.screens.get(a.terminalId) ?? []), ...lines])
  /** The agent's hooks report: Orca lists it, with its session (a new one's chat begins with its launch's prompt). */
  const report = (a: FakeAgent) => {
    a.listed = true
    a.late = 0
    if (a.sessionId === null) {
      a.sessionId = newSession()
      world.chats.set(a.sessionId, a.prompt === undefined ? [] : [a.prompt])
    }
  }
  /** An agent Orca does not list yet: no session known — the one its start made is dropped with its chat. */
  const unlisted = (a: FakeAgent) => {
    if (a.sessionId !== null) world.chats.delete(a.sessionId)
    Object.assign(a, { listed: false, sessionId: null })
  }
  /** Orca's wrapper starts the agent after the setup passed: Claude Code's first screen on a computer it never ran on
   *  (nothing reported), or the agent at work. */
  const begin = (a: FakeAgent) => {
    if (world.firstRun && a.agent === 'claude') return void show(a, FIRST_SCREEN_LINES)
    report(a)
  }
  /** Orca's wrapper ends without the agent: why, then the shell's prompt. */
  const exit = (a: FakeAgent, why: string) => {
    show(a, [why, '$ '])
    a.exited = true
    a.state = 'done'
  }
  /** An agent starts: a new one with Orca's command as the hook leaves it — its workspace named `<project>::<path>` as
   *  Orca names a worktree; refused when the hook refuses it —, a resumed one (`sessionId`) with Orca's command of the
   *  resume, no hook. Claude Code with `--resume <session>` in its command goes on in that session (its chat kept, the
   *  prompt its next message), or exits when that session's history is gone here. `terminalId`: the terminal Orca
   *  already answered with (`answersFirst`), where a refusal of the hook only shows. */
  const start = async (
    workspaceId: string,
    agent: string,
    options: { sessionId?: string | null; afterSetup?: boolean; prompt?: string; terminalId?: string } = {}
  ): Promise<FakeAgent> => {
    const { sessionId = null, afterSetup = false, prompt } = options
    let command = `${agent} --resume ${sessionId}`
    let env: Record<string, string> | undefined
    if (sessionId === null) {
      const ws = places().find((w) => w.id === workspaceId)
      const own = `${agent} --orca-flags -- 'the prompt'`
      const orca = afterSetup ? ORCA_SETUP_WRAPPER : own
      const change = await world.launchHook({ agent, workspaceId: ws ? `${ws.projectId}::${ws.path}` : workspaceId, command: orca })
      if (change !== null && 'deny' in change) {
        // A refusal of the hook: Orca starts no agent. The stand-in's reading of it: the launch fails with the reason —
        // or, when Orca answered before the hook ran, its terminal only shows the reason.
        if (options.terminalId === undefined) throw hostError('action_failed', change.deny)
        const refused: FakeAgent = { terminalId: options.terminalId, agent, state: 'done', sessionId: null, workspaceId, command: orca, listed: false }
        world.agents.push(refused)
        exit(refused, change.deny)
        return refused
      }
      command = change?.command ?? orca
      env = change?.env
    }
    const goesOn = sessionId === null && agent === 'claude' ? /(?:^|\s)--resume\s+([^\s'"]+)/.exec(command)?.[1] : undefined
    const kept = goesOn !== undefined && world.chats.has(goesOn) && !world.lostSessions.has(goesOn)
    const a: FakeAgent = {
      terminalId: options.terminalId ?? newTerminal(),
      agent,
      state: 'working',
      sessionId: sessionId ?? (kept ? (goesOn as string) : newSession()),
      workspaceId,
      command,
      late: world.listsAfter
    }
    if (env) a.env = env
    if (sessionId === null && afterSetup) a.startup = `${agent} --orca-flags -- 'the prompt'`
    if (prompt !== undefined) a.prompt = prompt
    world.agents.push(a)
    if (goesOn !== undefined && !kept) {
      // Claude Code finds no such session here: it says so and exits — no agent in its terminal, no session.
      exit(a, `No conversation found with session ID: ${goesOn}`)
      unlisted(a)
      return a
    }
    if (sessionId !== null || kept) world.screens.set(a.terminalId, endOf(a.sessionId, prompt))
    const chat = world.chats.get(a.sessionId as string) ?? []
    world.chats.set(a.sessionId as string, prompt === undefined ? chat : [...chat, prompt])
    return a
  }
  /** A new workspace and its agent: `workspace.create` of the plugin, or Orca's CLI (`cli`: its setup run explicitly —
   *  task #144 —, its model and effort on the agent). */
  /** The id of a new workspace: `ws-<n>` after the ones listed, never one listed now. */
  const freeId = (): string => {
    let n = world.workspaces.length + 1
    while (world.workspaces.some((w) => w.id === `ws-${n}`)) n++
    return `ws-${n}`
  }
  const create = async (p: Record<string, unknown>, how: { cli?: boolean; model?: string; effort?: string } = {}): Promise<{ workspaceId: string; terminalId?: string }> => {
    const name = String(p.name)
    const error = how.cli ? null : world.createError
    if (!how.cli) world.createError = null
    if (error && !error.made) throw hostError(error.code, error.message, error.retryable)
    // A path already taken gets Orca's suffix.
    let path = `${root}/${name}`
    for (let n = 2; world.workspaces.some((w) => w.path === path); n++) path = `${root}/${name}-${n}`
    const ws: FakeWorkspace = {
      id: freeId(),
      kind: 'worktree',
      name,
      projectId: String(p.projectId),
      path,
      branch: (await world.branch(String(p.projectId), name)) ?? `someone/${name}`,
      hostId: 'local'
    }
    world.workspaces.push(ws)
    if (error) throw hostError(error.code, `${error.message} (workspace ${ws.id})`, error.retryable)
    if (!p.agent) return { workspaceId: ws.id }
    const prompt = typeof p.prompt === 'string' ? p.prompt : undefined
    const skips = how.cli ? world.cliSkipsSetup : world.skipsSetup
    const options = (a: FakeAgent) => {
      if (how.model !== undefined || how.effort !== undefined) a.cliOptions = { model: how.model, effort: how.effort }
      return a
    }
    if (world.waitForSetup && !skips) {
      // Orca opens the setup's terminal and the agent's, which waits for it; it answers with the agent's terminal.
      world.terminals.push({ id: `setup-${ws.id}`, workspaceId: ws.id, title: 'Setup', lines: ['$ ./setup.sh'], sent: [], queue: [], running: null, closed: false })
      const a = options(await start(ws.id, String(p.agent), { afterSetup: true, prompt }))
      unlisted(a)
      show(a, [`$ ${ORCA_SETUP_WRAPPER}`, ORCA_WAIT])
      return { workspaceId: ws.id, terminalId: a.terminalId }
    }
    // Orca's CLI runs the setup it was asked for beside an agent that does not wait for it (task #144).
    if (how.cli && !skips) world.terminals.push({ id: `setup-${ws.id}`, workspaceId: ws.id, title: 'Setup', lines: ['$ ./setup.sh'], sent: [], queue: [], running: null, closed: false })
    const a = options(await start(ws.id, String(p.agent), { afterSetup: world.setupScript && !skips, prompt }))
    // Orca skipped the setup (task #138): the shell's line of the launch, then the agent — no word of a setup.
    if (skips) show(a, [`$ ${a.command}`])
    if (world.silent) unlisted(a)
    if (world.firstRun && a.agent === 'claude') {
      unlisted(a)
      show(a, FIRST_SCREEN_LINES)
    }
    return { workspaceId: ws.id, terminalId: a.terminalId }
  }
  const handlers: Record<string, (p: Record<string, unknown>) => unknown> = {
    'workspace.list': () => {
      if (world.workspaceLists === 'fails') throw hostError('timeout', 'Orca gave up waiting', true)
      const all = places()
      return world.workspaceLists === 'part' ? { workspaces: all.filter((w) => w.projectId === all[0].projectId), truncated: true } : { workspaces: all, truncated: false }
    },
    'workspace.readContext': () => {
      const id = looksAt()
      const ws = places().find((w) => w.id === id)
      if (!ws) return null
      const terminals = [...world.terminals.filter((t) => t.workspaceId === ws.id && !t.closed).map((t) => t.id), ...world.agents.filter((a) => a.workspaceId === ws.id).map((a) => a.terminalId)]
      return { workspaceId: ws.id, branch: ws.branch ?? '', displayName: ws.name, terminals: terminals.map((id) => ({ id })) }
    },
    'workspace.create': (p) => create(p),
    'workspace.rename': (p) => {
      const ws = places().find((w) => w.id === p.workspaceId)
      if (!ws) throw hostError('invalid_params', 'no such workspace')
      ws.name = String(p.name)
      return { name: ws.name }
    },
    'workspace.open': (p) => {
      opening = { to: String(p.workspaceId), looks: world.opensAfter }
      return { opened: true }
    },
    'agents.list': (p) => {
      if (!places().some((w) => w.id === p.workspaceId)) throw hostError('invalid_params', 'no workspace has that id')
      if (world.silentAgents.has(String(p.workspaceId))) throw hostError('timeout', 'Orca gave up waiting', true)
      const there = world.agents.filter((a) => a.workspaceId === p.workspaceId && a.listed !== false)
      const listed = there.filter((a) => (a.late ?? 0) <= 0)
      for (const a of there) if ((a.late ?? 0) > 0) a.late = (a.late as number) - 1
      return {
        agents: listed
          .map((a) => ({ terminalId: a.unnamed ? null : a.terminalId, title: null, agent: a.agent, state: a.state, stateStartedAt: a.since ?? 0, sessionId: a.sessionId }))
      }
    },
    'agent.launch': async (p) => {
      const prompt = typeof p.prompt === 'string' ? p.prompt : undefined
      const fails = world.launchFails
      world.launchFails = null
      if (fails) {
        if (fails.made) world.own.add((await start(String(p.workspaceId), String(p.agent), { prompt })).terminalId)
        throw hostError('timeout', 'Orca gave up waiting', true)
      }
      if (!world.answersFirst) {
        const a = await start(String(p.workspaceId), String(p.agent), { prompt })
        world.own.add(a.terminalId)
        return { terminalId: a.terminalId }
      }
      // Orca answers with the agent's terminal at once; the hook and the agent come after.
      const terminalId = newTerminal()
      world.own.add(terminalId)
      void start(String(p.workspaceId), String(p.agent), { prompt, terminalId }).catch((error) => world.logs.push(`agent.launch: ${String(error)}`))
      return { terminalId }
    },
    'agent.resume': async (p) => {
      const running = world.agents.find((a) => a.sessionId === p.sessionId && a.workspaceId === p.workspaceId)
      if (running) return { terminalId: running.terminalId, started: false }
      const a = await start(String(p.workspaceId), String(p.agent), { sessionId: String(p.sessionId) })
      // It opened its chat and waits: no message, no turn.
      if (!a.exited) a.state = 'done'
      world.own.add(a.terminalId)
      return { terminalId: a.terminalId, started: true }
    },
    'terminal.close': (p) => {
      const id = String(p.terminalId)
      const window = looksAt()
      if (!world.own.has(id) && !(has(id) && window !== null && workspaceOf(id) === window)) {
        throw hostError('action_failed', 'terminal.close closes only terminals of the focused workspace or ones this plugin opened')
      }
      world.own.delete(id)
      shut(id)
      return { closed: true }
    },
    'terminal.focus': (p) => {
      const workspaceId = workspaceOf(String(p.terminalId))
      if (workspaceId !== null) world.focused = workspaceId
      return { focused: workspaceId !== null }
    },
    'terminal.create': (p) => {
      if (!places().some((w) => w.id === p.workspaceId)) throw hostError('invalid_params', 'no workspace has that id')
      const fails = typeof p.command === 'string' ? world.createFails : null
      if (fails) world.createFails = null
      if (fails && !fails.made) throw hostError('timeout', 'Orca gave up waiting', true)
      const t: FakeTerminal = { id: `pterm-${++opened}`, workspaceId: String(p.workspaceId), title: String(p.title ?? ''), lines: ['$ '], sent: [], queue: [], running: null, closed: false }
      world.terminals.push(t)
      world.own.add(t.id)
      if (typeof p.command === 'string') run(t, p.command)
      if (fails) throw hostError('timeout', 'Orca gave up waiting', true)
      return { terminalId: t.id }
    },
    'terminal.list': (p) => {
      if (!places().some((w) => w.id === p.workspaceId)) throw hostError('invalid_params', 'no workspace has that id')
      if (world.lists === 'fails') throw hostError('timeout', 'Orca gave up waiting', true)
      const own = world.terminals.filter((t) => t.workspaceId === p.workspaceId && !t.closed).map((t) => ({ id: t.id, title: t.title }))
      const agents = world.agents.filter((a) => a.workspaceId === p.workspaceId).map((a) => ({ id: a.terminalId }))
      if (world.lists === 'part') return { terminals: agents, truncated: true }
      // Orca gives the first 50 at most.
      const all = [...agents, ...own]
      return { terminals: all.slice(0, LISTED_MAX), truncated: all.length > LISTED_MAX }
    },
    'terminal.read': (p) => {
      const t = world.terminals.find((x) => x.id === p.terminalId)
      if (t) {
        if (t.closed) {
          if (world.closedReads === 'error') throw hostError('invalid_params', 'no terminal has that id')
          if (!t.exited || world.endedReads === 'empty') return { lines: [], truncated: false }
        }
        const max = Math.min(Number(p.maxLines ?? 400), t.closed ? ENDED_LINES : Infinity)
        return { lines: t.lines.slice(-max), truncated: t.lines.length > max }
      }
      // An agent's terminal: what it shows.
      if (closedAgents.has(String(p.terminalId)) && world.closedReads === 'empty') return { lines: [], truncated: false }
      if (world.readFails) throw hostError('timeout', 'Orca gave up waiting', true)
      const lines = world.screens.get(String(p.terminalId))
      if (!lines && !world.agents.some((a) => a.terminalId === p.terminalId)) throw hostError('invalid_params', 'no terminal has that id')
      const max = typeof p.maxLines === 'number' ? p.maxLines : 2000
      const all = lines ?? []
      return { lines: all.slice(-max), truncated: all.length > max }
    },
    'terminal.sendText': (p) => {
      const text = String(p.text)
      const id = String(p.terminalId)
      // Orca's own check, its plain error reaching the plugin as `action_failed`: a terminal of the workspace open in its
      // window, or none.
      const window = looksAt()
      if (window === null) throw hostError('action_failed', 'no active worktree is available for terminal input')
      if (workspaceOf(id) !== window) throw hostError('action_failed', 'terminal is outside the active worktree')
      const a = world.agents.find((x) => x.terminalId === id)
      if (a) {
        if (world.typing === 'fails') throw hostError('timeout', 'Orca gave up waiting', true)
        if (world.typing === 'refused') return { accepted: false }
        world.messages.push({ terminalId: id, text })
        if (world.typing === 'shows') {
          // The text goes into the input box at the bottom, wrapped at 40 columns as a terminal would wrap it.
          const lines = (world.screens.get(id) ?? []).filter((l) => !isInput(l))
          world.screens.set(id, [...lines, ...typed(text), INPUT_TOP, '│ >                                        │', INPUT_BOTTOM])
          if (p.enter === true && world.worksOnAnswer) a.state = 'working'
        }
        return { accepted: true }
      }
      const t = world.terminals.find((x) => x.id === p.terminalId)
      if (!t || t.closed) throw hostError('invalid_params', 'no terminal has that id')
      run(t, text)
      return { accepted: true }
    },
    'notifications.show': (p) => {
      world.notifications.push({ title: String(p.title), ...(p.body === undefined ? {} : { body: String(p.body) }) })
      return { delivered: true }
    },
    'automation.list': () => ({
      automations: world.automations.map((a) => ({
        ...a,
        agent: 'claude',
        prompt: 'agent-queue',
        promptTruncated: false,
        hostId: 'local',
        workspaceId: null,
        workspaceMode: 'existing',
        schedule: '*/10 * * * *',
        timezone: 'UTC',
        nextRunAt: null,
        lastRunAt: null,
        createdByThisPlugin: false
      })),
      truncated: false
    }),
    'automation.update': (p) => {
      if (world.automationFails) throw hostError('unavailable', 'Orca did not answer', true)
      const a = world.automations.find((x) => x.id === p.automationId)
      if (!a) throw hostError('not_found', `no automation ${String(p.automationId)}`)
      if (world.consent !== 'allow') return { updated: false, reason: world.consent }
      if (typeof p.enabled === 'boolean') a.enabled = p.enabled
      return { updated: true }
    }
  }
  world.orca = {
    host: {
      async call(method: string, params: Record<string, unknown> = {}) {
        world.calls.push({ method, params })
        const handler = handlers[method]
        if (!handler) throw hostError('unknown_method', method)
        if (cutting?.at(method, params)) {
          const { made, done } = cutting
          cutting = null
          if (made) await handler(params)
          done()
          return new Promise(() => undefined)
        }
        return handler(params)
      },
      has: (method: string) => method in handlers
    },
    storage: {
      async get(key: string) {
        return world.storage.has(key) ? JSON.parse(JSON.stringify(world.storage.get(key))) : null
      },
      async set(key: string, value: unknown) {
        world.storage.set(key, JSON.parse(JSON.stringify(value)))
      },
      async delete(key: string) {
        world.storage.delete(key)
      },
      async keys() {
        return [...world.storage.keys()]
      }
    },
    log: (message: string) => {
      world.logs.push(message)
    }
  } as unknown as Host
  return world
}
