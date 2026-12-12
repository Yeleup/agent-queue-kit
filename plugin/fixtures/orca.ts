// A stand-in for the Orca of one computer as the taking of tasks uses it (plugin/take.ts, plugin/take.test.ts): its
// workspaces, the agents in them, the plugin's storage, and every host call in order. `workspace.create` makes a
// workspace on the branch the plugin's hook names (`branch`, the stand-in of workspace.create.before) and starts its
// agent, or fails as a setup Orca could not run; an agent can stop (`stopAgent`) and be resumed with its session. The
// names, paths, ids and texts are invented. Orca never loads this file: no entry of orca-plugin.json imports it.
//
// For the steps after the hand-in (plugin/deliver.ts, plugin/deliver.test.ts) it also keeps the terminals the plugin
// opens (`terminal.create`): a new one shows a prompt; a command typed into it with the mark of plugin/check.ts ends
// as `outcome` decides — passed, failed, or still running until `finish` — and `orca worktree rm --worktree
// 'path:<path>'` removes that workspace, as Orca would. Text typed into an agent's terminal is a message to the agent
// (`messages`); notifications are kept in `notifications`.
//
// For «Ждёт тебя» (plugin/take.ts, screen A4) an agent's terminal shows lines (`screens`; `ask` puts a question there
// and makes the agent wait): `terminal.read` reads them, `terminal.sendText` types into it as `typing` says, and an
// agent that gets an answer works again (`worksOnAnswer`).
//
// For «Перевести на плагин» (plugin/move.ts, plugin/move.test.ts) it keeps Orca's automations (`automations`):
// `automation.list` lists them, `automation.update` switches one as the person allows it (`consent`: allowed, declined
// — `cancelled` —, or Orca could not ask — `consent-unavailable`), or fails as Orca did not answer (`automationFails`).
import type { Host } from '../take.ts'

export type FakeWorkspace = { id: string; kind: 'worktree'; name: string; projectId: string; path: string; branch: string | null; hostId: string }
export type FakeAgent = { terminalId: string; agent: string; state: 'working' | 'blocked' | 'waiting' | 'done'; sessionId: string | null; workspaceId: string }
/** A terminal the plugin opened: its output lines, the commands typed, and the mark of a command still running. */
export type FakeTerminal = { id: string; workspaceId: string; title: string; lines: string[]; sent: string[]; running: string | null; closed: boolean }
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
  /** The next `workspace.create` fails with this error (code, retryable) after making the workspace, or before. */
  createError: { code: string; message: string; retryable: boolean; made: boolean } | null
  /** `workspace.create` makes the workspace without starting its agent (the setup still runs). */
  agentLater: boolean
  /** Closing a terminal is refused unless its workspace is the focused one. */
  closeOnlyFocused: boolean
  focused: string | null
  terminals: FakeTerminal[]
  /** How a command typed into a plugin's terminal ends: passed, failed, or null — running until `finish`. */
  outcome: (text: string, terminal: FakeTerminal) => 'pass' | 'fail' | null
  /** Text typed into an agent's terminal. */
  messages: { terminalId: string; text: string }[]
  notifications: { title: string; body?: string }[]
  callsOf(method: string): Record<string, unknown>[]
  stopAgent(terminalId: string): void
  /** The command running in a terminal ends. */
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
  'workspace.create',
  'workspace.rename',
  'workspace.open',
  'agents.list',
  'agent.launch',
  'agent.resume',
  'terminal.close',
  'terminal.focus',
  'terminal.create',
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
    createError: null,
    agentLater: false,
    closeOnlyFocused: false,
    focused: null,
    terminals: [],
    outcome: () => 'pass',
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
      if (!t || t.running === null) throw new Error(`nothing runs in ${terminalId}`)
      end(t, t.running, outcome)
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
  /** A command's end: Orca removes the workspace `orca worktree rm` names when it passes; the mark is printed. */
  const end = (t: FakeTerminal, marker: string, outcome: 'pass' | 'fail') => {
    const text = t.sent.at(-1) ?? ''
    const removed = /orca worktree rm --worktree 'path:([^']+)'/.exec(text)?.[1]
    if (removed && outcome === 'pass') world.workspaces = world.workspaces.filter((w) => w.path !== removed)
    t.lines.push(`${marker}-${outcome}`, '$ ')
    t.running = null
  }
  const start = (workspaceId: string, agent: string, sessionId: string | null = null): FakeAgent => {
    const a: FakeAgent = { terminalId: `term-${++terminals}`, agent, state: 'working', sessionId: sessionId ?? `session-${++sessions}`, workspaceId }
    world.agents.push(a)
    return a
  }
  const handlers: Record<string, (p: Record<string, unknown>) => unknown> = {
    'workspace.list': () => ({ workspaces: world.workspaces, truncated: false }),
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
      return { workspaceId: ws.id, terminalId: start(ws.id, String(p.agent)).terminalId }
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
    'terminal.focus': (p) => ({ focused: world.agents.some((a) => a.terminalId === p.terminalId) }),
    'terminal.create': (p) => {
      if (!world.workspaces.some((w) => w.id === p.workspaceId)) throw hostError('invalid_params', 'no workspace has that id')
      const t: FakeTerminal = { id: `pterm-${++opened}`, workspaceId: String(p.workspaceId), title: String(p.title ?? ''), lines: ['$ '], sent: [], running: null, closed: false }
      world.terminals.push(t)
      return { terminalId: t.id }
    },
    'terminal.read': (p) => {
      const t = world.terminals.find((x) => x.id === p.terminalId)
      if (t) {
        if (t.closed) throw hostError('invalid_params', 'no terminal has that id')
        return { lines: t.lines.slice(-Number(p.maxLines ?? 400)), truncated: false }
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
      t.sent.push(text)
      t.lines.push(`$ ${text}`)
      const marker = /(aq-check-[a-z0-9]+)-/.exec(text)?.[1]
      if (marker) {
        t.running = marker
        const outcome = world.outcome(text, t)
        if (outcome) end(t, marker, outcome)
      }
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
