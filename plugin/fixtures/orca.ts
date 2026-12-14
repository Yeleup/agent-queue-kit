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
// Like the real Orca, it types a plugin's text (`terminal.sendText`) only into a terminal of the workspace open in its
// window (`focused`): any other is refused with Orca's own error, `terminal is outside the active worktree`.
// `workspace.open` and `terminal.focus` show a workspace there; `workspace.readContext` names it.
//
// For «Ждёт тебя» (plugin/take.ts, screen A4) an agent's terminal shows lines (`screens`; `ask` puts a question there
// and makes the agent wait): `terminal.read` reads them, `terminal.sendText` types into it as `typing` says, and an
// agent that gets an answer works again (`worksOnAnswer`).
//
// For «Перевести на плагин» (plugin/move.ts, plugin/move.test.ts) it keeps Orca's automations (`automations`):
// `automation.list` lists them, `automation.update` switches one as the person allows it (`consent`: allowed, declined
// — `cancelled` —, or Orca could not ask — `consent-unavailable`), or fails as Orca did not answer (`automationFails`).
import { ORCA_SETUP_WRAPPER, type LaunchChange, type LaunchEvent } from '../launch.ts'
import type { Host } from '../take.ts'

export type FakeWorkspace = { id: string; kind: 'worktree'; name: string; projectId: string; path: string; branch: string | null; hostId: string }
export type FakeAgent = {
  terminalId: string
  agent: string
  state: 'working' | 'blocked' | 'waiting' | 'done'
  sessionId: string | null
  workspaceId: string
  /** The command its terminal ran: the hook's, or Orca's own; a resumed agent's is Orca's command of the resume. */
  command: string
  /** What the hook added to the environment of its launch. */
  env?: Record<string, string>
  /** Started after the setup: Orca's own command of the agent, which its wrapper runs from the environment. */
  startup?: string
}
/** A terminal the plugin opened: its output lines, the lines it ran (the one it opened with, or typed), the commands of
 *  them still to end (the first one running, its mark `running`), and whether it is closed. */
export type FakeTerminal = {
  id: string
  workspaceId: string
  title: string
  lines: string[]
  sent: string[]
  queue: { mark: string; text: string }[]
  running: string | null
  closed: boolean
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
  /** The change the plugin's hook agent.launch.before makes to the launch of a new agent (null: Orca's own command). */
  launchHook: (event: LaunchEvent) => LaunchChange | null
  /** The project has a setup script: the agent of a new workspace starts after it, through Orca's wrapper. */
  setupScript: boolean
  /** The next `workspace.create` fails with this error (code, retryable) after making the workspace, or before. */
  createError: { code: string; message: string; retryable: boolean; made: boolean } | null
  /** `workspace.create` makes the workspace without starting its agent (the setup still runs). */
  agentLater: boolean
  /** Closing a terminal is refused unless its workspace is the focused one. */
  closeOnlyFocused: boolean
  /** The workspace open in Orca's window. */
  focused: string | null
  terminals: FakeTerminal[]
  /** How a command of a plugin's terminal ends: passed, failed, or null — running until `finish`. */
  outcome: (text: string, terminal: FakeTerminal) => 'pass' | 'fail' | null
  /** Whether the line a terminal opens with begins (its shell runs it); otherwise the terminal shows only its prompt. */
  starts: (line: string, terminal: FakeTerminal) => boolean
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
  const world: FakeOrca = {
    orca: null as unknown as Host,
    workspaces: [],
    agents: [],
    storage: options.storage ?? new Map(),
    calls: [],
    logs: [],
    branch: () => undefined,
    launchHook: () => null,
    setupScript: false,
    createError: null,
    agentLater: false,
    closeOnlyFocused: false,
    focused: null,
    terminals: [],
    outcome: () => 'pass',
    starts: () => true,
    createFails: null,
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
      world.agents = world.agents.filter((a) => a.terminalId !== terminalId)
    },
    finish(terminalId, outcome) {
      const t = world.terminals.find((x) => x.id === terminalId)
      if (!t || t.running === null || t.closed) throw new Error(`nothing runs in ${terminalId}`)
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
  /** A command's end: Orca removes the workspace `orca worktree rm` names when it passes; its mark is printed. */
  const end = (t: FakeTerminal, command: { mark: string; text: string }, outcome: 'pass' | 'fail') => {
    const removed = /orca worktree rm --worktree 'path:([^']+)'/.exec(command.text)?.[1]
    if (removed && outcome === 'pass') world.workspaces = world.workspaces.filter((w) => w.path !== removed)
    t.lines.push(`${command.mark}-${outcome}`)
  }
  /** The commands of a terminal's line run in order until one runs on (`outcome` null); then the prompt. */
  const next = (t: FakeTerminal) => {
    while (t.queue.length > 0) {
      const outcome = world.outcome(t.queue[0].text, t)
      if (outcome === null) {
        t.running = t.queue[0].mark
        return
      }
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
  /** The workspace of a terminal: the plugin's, or an agent's. */
  const workspaceOf = (terminalId: string): string | null =>
    world.terminals.find((x) => x.id === terminalId)?.workspaceId ?? world.agents.find((a) => a.terminalId === terminalId)?.workspaceId ?? null
  /** An agent starts: a new one with Orca's command as the hook leaves it — its workspace named `<project>::<path>` as
   *  Orca names a worktree —, a resumed one with Orca's command of the resume, no hook. */
  const start = (workspaceId: string, agent: string, sessionId: string | null = null, afterSetup = false): FakeAgent => {
    const a: FakeAgent = { terminalId: `term-${++terminals}`, agent, state: 'working', sessionId: sessionId ?? `session-${++sessions}`, workspaceId, command: `${agent} --resume ${sessionId}` }
    if (sessionId === null) {
      const ws = world.workspaces.find((w) => w.id === workspaceId)
      const own = `${agent} --orca-flags -- 'the prompt'`
      const command = afterSetup ? ORCA_SETUP_WRAPPER : own
      const change = world.launchHook({ agent, workspaceId: ws ? `${ws.projectId}::${ws.path}` : workspaceId, command })
      a.command = change?.command ?? command
      if (change) a.env = change.env
      if (afterSetup) a.startup = own
    }
    world.agents.push(a)
    return a
  }
  const handlers: Record<string, (p: Record<string, unknown>) => unknown> = {
    'workspace.list': () => ({ workspaces: world.workspaces, truncated: false }),
    'workspace.readContext': () => {
      const ws = world.workspaces.find((w) => w.id === world.focused)
      if (!ws) return null
      const terminals = [...world.terminals.filter((t) => t.workspaceId === ws.id && !t.closed).map((t) => t.id), ...world.agents.filter((a) => a.workspaceId === ws.id).map((a) => a.terminalId)]
      return { workspaceId: ws.id, branch: ws.branch ?? '', displayName: ws.name, terminals: terminals.map((id) => ({ id })) }
    },
    'workspace.create': async (p) => {
      const name = String(p.name)
      const error = world.createError
      world.createError = null
      if (error && !error.made) throw hostError(error.code, error.message, error.retryable)
      const ws: FakeWorkspace = {
        id: `ws-${world.workspaces.length + 1}`,
        kind: 'worktree',
        name,
        projectId: String(p.projectId),
        path: `${root}/${name}`,
        branch: (await world.branch(String(p.projectId), name)) ?? `someone/${name}`,
        hostId: 'local'
      }
      world.workspaces.push(ws)
      if (error) throw hostError(error.code, `${error.message} (workspace ${ws.id})`, error.retryable)
      if (world.agentLater || !p.agent) return { workspaceId: ws.id }
      return { workspaceId: ws.id, terminalId: start(ws.id, String(p.agent), null, world.setupScript).terminalId }
    },
    'workspace.rename': (p) => {
      const ws = world.workspaces.find((w) => w.id === p.workspaceId)
      if (!ws) throw hostError('invalid_params', 'no such workspace')
      ws.name = String(p.name)
      return { name: ws.name }
    },
    'workspace.open': (p) => {
      world.focused = String(p.workspaceId)
      return { opened: true }
    },
    'agents.list': (p) => {
      if (!world.workspaces.some((w) => w.id === p.workspaceId)) throw hostError('invalid_params', 'no workspace has that id')
      return {
        agents: world.agents
          .filter((a) => a.workspaceId === p.workspaceId)
          .map((a) => ({ terminalId: a.terminalId, title: null, agent: a.agent, state: a.state, stateStartedAt: 0, sessionId: a.sessionId }))
      }
    },
    'agent.launch': (p) => ({ terminalId: start(String(p.workspaceId), String(p.agent)).terminalId }),
    'agent.resume': (p) => {
      const running = world.agents.find((a) => a.sessionId === p.sessionId)
      if (running) return { terminalId: running.terminalId, started: false }
      return { terminalId: start(String(p.workspaceId), String(p.agent), String(p.sessionId)).terminalId, started: true }
    },
    'terminal.close': (p) => {
      const own = world.terminals.find((x) => x.id === p.terminalId)
      if (own) {
        own.closed = true
        return { closed: true }
      }
      const a = world.agents.find((x) => x.terminalId === p.terminalId)
      if (world.closeOnlyFocused && a && a.workspaceId !== world.focused) throw hostError('action_failed', 'not a terminal of the focused workspace')
      world.stopAgent(String(p.terminalId))
      return { closed: true }
    },
    'terminal.focus': (p) => {
      const a = world.agents.find((x) => x.terminalId === p.terminalId)
      if (a) world.focused = a.workspaceId
      return { focused: a !== undefined }
    },
    'terminal.create': (p) => {
      if (!world.workspaces.some((w) => w.id === p.workspaceId)) throw hostError('invalid_params', 'no workspace has that id')
      const fails = typeof p.command === 'string' ? world.createFails : null
      if (fails) world.createFails = null
      if (fails && !fails.made) throw hostError('timeout', 'Orca gave up waiting', true)
      const t: FakeTerminal = { id: `pterm-${++opened}`, workspaceId: String(p.workspaceId), title: String(p.title ?? ''), lines: ['$ '], sent: [], queue: [], running: null, closed: false }
      world.terminals.push(t)
      if (typeof p.command === 'string') run(t, p.command)
      if (fails) throw hostError('timeout', 'Orca gave up waiting', true)
      return { terminalId: t.id }
    },
    'terminal.list': (p) => {
      if (!world.workspaces.some((w) => w.id === p.workspaceId)) throw hostError('invalid_params', 'no workspace has that id')
      const own = world.terminals.filter((t) => t.workspaceId === p.workspaceId && !t.closed).map((t) => ({ id: t.id, title: t.title }))
      const agents = world.agents.filter((a) => a.workspaceId === p.workspaceId).map((a) => ({ id: a.terminalId }))
      return { terminals: [...agents, ...own], truncated: false }
    },
    'terminal.read': (p) => {
      const t = world.terminals.find((x) => x.id === p.terminalId)
      if (t) {
        if (t.closed) throw hostError('invalid_params', 'no terminal has that id')
        const max = Number(p.maxLines ?? 400)
        return { lines: t.lines.slice(-max), truncated: t.lines.length > max }
      }
      // An agent's terminal: what it shows.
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
      if (world.focused === null) throw hostError('action_failed', 'no active worktree is available for terminal input')
      if (workspaceOf(id) !== world.focused) throw hostError('action_failed', 'terminal is outside the active worktree')
      const a = world.agents.find((x) => x.terminalId === id)
      if (a) {
        if (world.typing === 'fails') throw hostError('timeout', 'Orca gave up waiting', true)
        if (world.typing === 'refused') return { accepted: false }
        world.messages.push({ terminalId: id, text })
        if (world.typing === 'shows') {
          // The text goes into the input box at the bottom, wrapped at 40 columns as a terminal would wrap it.
          const lines = (world.screens.get(id) ?? []).filter((l) => l !== INPUT_TOP && l !== INPUT_BOTTOM && !l.startsWith('│ >'))
          const wrapped = text.match(/.{1,40}/gu) ?? ['']
          world.screens.set(id, [...lines, ...wrapped.map((part, i) => (i === 0 ? `> ${part}` : `  ${part}`)), INPUT_TOP, '│ >                                        │', INPUT_BOTTOM])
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
