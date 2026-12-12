// A stand-in for the Orca of one computer as the taking of tasks uses it (plugin/take.ts, plugin/take.test.ts): its
// workspaces, the agents in them, the plugin's storage, and every host call in order. `workspace.create` makes a
// workspace on the branch the plugin's hook names (`branch`, the stand-in of workspace.create.before) and starts its
// agent, or fails as a setup Orca could not run; an agent can stop (`stopAgent`) and be resumed with its session. The
// names, paths and ids are invented. Orca never loads this file: no entry of orca-plugin.json imports it.
import type { Host } from '../take.ts'

export type FakeWorkspace = { id: string; kind: 'worktree'; name: string; projectId: string; path: string; branch: string | null; hostId: string }
export type FakeAgent = { terminalId: string; agent: string; state: 'working' | 'blocked' | 'waiting' | 'done'; sessionId: string | null; workspaceId: string }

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
  callsOf(method: string): Record<string, unknown>[]
  stopAgent(terminalId: string): void
}

const hostError = (code: string, message: string, retryable = false) => Object.assign(new Error(message), { code, retryable })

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
  'terminal.focus'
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
    callsOf: (method) => world.calls.filter((c) => c.method === method).map((c) => c.params),
    stopAgent(terminalId) {
      world.agents = world.agents.filter((a) => a.terminalId !== terminalId)
    }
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
      const a = world.agents.find((x) => x.terminalId === p.terminalId)
      if (world.closeOnlyFocused && a && a.workspaceId !== world.focused) throw hostError('action_failed', 'not a terminal of the focused workspace')
      world.stopAgent(String(p.terminalId))
      return { closed: true }
    },
    'terminal.focus': (p) => ({ focused: world.agents.some((a) => a.terminalId === p.terminalId) })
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
