// The worker of the Agent Queue plugin (orca-plugin.json `main`). Orca runs it as a trusted worker for as long as the
// plugin is enabled, because the plugin has a status bar item. It keeps the item's tooltip in the language of the
// setting `language` (plugin/i18n.ts), and answers the panel (plugin/protocol.ts): the projects of Orca, what the form
// of a project shows, «Подключить» / «Сохранить» (plugin/project.ts) and «Проверить запуском» (plugin/check.ts), whose
// running state lives in the plugin's storage, so a restarted worker follows the run on. The item's text and icon come
// from the manifest; pressing it runs the declarative command `queue.sidebar`, which shows or hides Orca's right
// sidebar, where the panel `queue` lives.
//
// It also serves the MCP server «agent-queue» that Orca offers to the agents it launches (`contributes.mcpServers`: the
// address MCP_URL), with the rule of the queue and its tools (plugin/mcp.ts, plugin/tools.ts) — when its port is taken
// by another copy of this plugin (another Orca process on this computer), that copy serves the agents —; starts Codex
// for the review of a task (plugin/review.ts) and hears its status (agent.status.changed); and watches Orca launch
// Claude (the hook agent.launch.before, which only watches and never changes a launch), writing the rule as a file where
// the server does not reach Claude (plugin/fallback.ts), which the panel shows.
import type { OrcaWorkerApi } from 'orca/worker'
import { follow, startCheck, type CheckHost } from './check.ts'
import { CONNECT_WAIT_MS, FallbackWatch } from './fallback.ts'
import { DEFAULT_LANGUAGE, LANGUAGE_SETTING, languageOf, texts, type Language } from './i18n.ts'
import { PROTOCOL_VERSIONS, startMcpServer, type McpServer } from './mcp.ts'
import { describe, save } from './project.ts'
import type { CheckState, ProjectRef } from './protocol.ts'
import { Reviews } from './review.ts'
import { INSTRUCTIONS, SERVER } from './rule.ts'
import { nodeSys, type Sys } from './sys.ts'
import { queueTools } from './tools.ts'

/** The id of the status bar item in orca-plugin.json. */
export const STATUS_ITEM = 'queue'
/** The port of the MCP server: the one of its address in orca-plugin.json (tests/plugin.sh checks they agree). */
export const MCP_PORT = 28647
export const MCP_URL = `http://127.0.0.1:${MCP_PORT}/mcp`
/** The version the server names (orca-plugin.json `version`; tests/plugin.sh checks they agree). */
export const VERSION = '0.1.0'

/** What the tests change: a free port instead of MCP_PORT, a shorter wait for Claude to connect. */
export const options = { port: MCP_PORT, connectWaitMs: CONNECT_WAIT_MS }

/** The running parts of the MCP server, for deactivate and the tests. */
export const running: { server: McpServer | null; watch: FallbackWatch | null } = { server: null, watch: null }

/** What the worker runs on: this computer; the tests put their own Sys here before they mount the worker. */
export const deps: { sys: Sys | null } = { sys: null }

const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))

/** The language of the setting; the default when Orca does not answer (the worker never stops for it). */
async function settingLanguage(orca: OrcaWorkerApi): Promise<Language> {
  try {
    return languageOf(await orca.settings.get(LANGUAGE_SETTING))
  } catch (error) {
    orca.log(`the setting ${LANGUAGE_SETTING} was not read: ${reason(error)}`)
    return DEFAULT_LANGUAGE
  }
}

/** Puts the tooltip of the status bar item in the language of the setting. Never rejects. */
export async function showStatus(orca: OrcaWorkerApi): Promise<void> {
  const language = await settingLanguage(orca)
  try {
    await orca.host.call('statusBar.update', { id: STATUS_ITEM, tooltip: texts(language).statusTooltip })
  } catch (error) {
    // A host without a status bar (an Orca server without the desktop app) refuses it; the worker goes on.
    orca.log(`statusBar.update failed: ${reason(error)}`)
  }
}

/** A path as Orca and git may spell it: separators and a final one aside, letter case on Windows. */
export function samePath(a: string, b: string, platform: string): boolean {
  const norm = (p: string) => {
    const n = p.replace(/\\/g, '/').replace(/\/+$/, '')
    return platform === 'win32' ? n.toLowerCase() : n
  }
  return norm(a) === norm(b)
}

/** The git projects of Orca on this computer, by name. */
async function projects(orca: OrcaWorkerApi): Promise<ProjectRef[]> {
  const { projects: all } = await orca.host.call('project.list', {})
  return all
    .filter((p) => p.kind === 'git' && p.hostId === 'local' && p.hidden !== true)
    .map((p) => ({ id: p.id, name: p.name, path: p.path }))
    .sort((a, b) => a.name.localeCompare(b.name))
}

async function projectById(orca: OrcaWorkerApi, id: string): Promise<ProjectRef> {
  const found = (await projects(orca)).find((p) => p.id === id)
  if (!found) throw Object.assign(new Error(`no git project of Orca on this computer has the id ${id}`), { code: 'invalid_params' })
  return found
}

/** The project of the focused workspace, or null. */
async function focusedProject(orca: OrcaWorkerApi): Promise<string | null> {
  try {
    const context = await orca.host.call('workspace.readContext', {})
    if (!context) return null
    const { workspaces } = await orca.host.call('workspace.list', {})
    const row =
      workspaces.find((w) => w.id === context.workspaceId) ??
      workspaces.find((w) => w.name === context.displayName && w.branch === context.branch)
    return row?.projectId ?? null
  } catch {
    return null
  }
}

const checkKey = (projectId: string) => `check:${projectId}`

/** Whether the MCP server of this plugin answers at an address: another copy of the plugin serves it. */
async function ownServerAt(url: string): Promise<boolean> {
  try {
    const answer = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream' },
      body: JSON.stringify({
        jsonrpc: '2.0',
        id: 1,
        method: 'initialize',
        params: { protocolVersion: PROTOCOL_VERSIONS[0], capabilities: {}, clientInfo: { name: 'agent-queue-probe', version: VERSION } }
      }),
      signal: AbortSignal.timeout(3000)
    })
    const text = await answer.text()
    const data = text.trimStart().startsWith('{') ? text : (/^data: (.*)$/m.exec(text)?.[1] ?? '')
    return (JSON.parse(data) as { result?: { serverInfo?: { name?: string } } }).result?.serverInfo?.name === SERVER
  } catch {
    return false
  }
}

/** Why the server could not listen, in a few words. */
function listenError(error: unknown, port: number): string {
  const code = (error as { code?: string }).code
  if (code === 'EADDRINUSE') return `port ${port} of 127.0.0.1 is in use by another program`
  if (code === 'EACCES') return `port ${port} of 127.0.0.1 is not allowed for this program`
  return reason(error)
}

/** Starts the MCP server, or records why it did not start and writes the rule as a file instead. */
async function serveMcp(orca: OrcaWorkerApi): Promise<void> {
  const reviews = new Reviews(orca)
  const watch = new FallbackWatch(orca, MCP_URL, options.connectWaitMs)
  running.watch = watch
  orca.events.on('agent.status.changed', (event) => reviews.status(event.terminalId, event.state))
  orca.hooks.on('agent.launch.before', (event) => {
    // Only watches: nothing is returned, so the launch goes on unchanged.
    watch.launched(event.agent, event.workspaceId)
  })
  await watch.load()
  try {
    running.server = await startMcpServer({
      port: options.port,
      name: SERVER,
      version: VERSION,
      instructions: INSTRUCTIONS,
      tools: queueTools(reviews),
      onInitialize: () => watch.connected(),
      log: (message) => orca.log(message)
    })
    orca.log(`the MCP server ${SERVER} listens at ${running.server.url}`)
    await watch.serverRunning(running.server.url)
  } catch (error) {
    const url = `http://127.0.0.1:${options.port}/mcp`
    if ((error as { code?: string }).code === 'EADDRINUSE' && (await ownServerAt(url))) {
      orca.log(`the MCP server ${SERVER} at ${url} is served by another copy of this plugin`)
      await watch.serverRunning(url, true)
      return
    }
    const why = listenError(error, options.port)
    orca.log(`the MCP server ${SERVER} did not start: ${why}`)
    await watch.serverFailed(url, why)
  }
}

export default async function activate(orca: OrcaWorkerApi): Promise<void> {
  const sys = deps.sys ?? nodeSys()
  const following = new Set<string>()
  let active = true
  stopFollowing = () => {
    active = false
  }

  const host: CheckHost = {
    async create(workspaceId, title) {
      return (await orca.host.call('terminal.create', { workspaceId, title })).terminalId
    },
    async send(terminalId, text) {
      const { accepted } = await orca.host.call('terminal.sendText', { terminalId, text, enter: true })
      if (!accepted) throw Object.assign(new Error('the terminal did not take the command'), { code: 'not_accepted' })
    },
    async read(terminalId) {
      return (await orca.host.call('terminal.read', { terminalId, maxLines: 400 })).lines
    }
  }

  const publish = async (state: CheckState) => {
    await orca.storage.set(checkKey(state.projectId), state)
    orca.panels.post('queue.check.changed', state)
  }

  /** Follows a running check to its end, once per project. */
  const track = (state: CheckState) => {
    if (following.has(state.projectId)) return
    following.add(state.projectId)
    void follow(host, state, () => !active)
      .then(async (end) => {
        if (active && end.state !== 'running') await publish(end)
      })
      .catch((error) => orca.log(`the check of ${state.projectId} was not followed: ${reason(error)}`))
      .finally(() => following.delete(state.projectId))
  }

  orca.settings.onDidChange(({ key }) => {
    if (key === LANGUAGE_SETTING) void showStatus(orca)
  })

  orca.panels.handle('queue.projects', async () => {
    const list = await projects(orca)
    const focused = await focusedProject(orca)
    return { projects: list, current: list.some((p) => p.id === focused) ? focused : (list[0]?.id ?? null) }
  })

  orca.panels.handle('queue.project', async ({ projectId }) => describe(sys, await projectById(orca, projectId)))

  orca.panels.handle('queue.save', async ({ projectId, before, values }) => save(sys, await projectById(orca, projectId), before, values))

  orca.panels.handle('queue.checkState', async ({ projectId }) => {
    const state = (await orca.storage.get(checkKey(projectId))) as CheckState | null
    if (state?.state === 'running') track(state)
    return state
  })

  orca.panels.handle('queue.check', async ({ projectId, command }) => {
    const project = await projectById(orca, projectId)
    const { workspaces } = await orca.host.call('workspace.list', {})
    const main = workspaces.find((w) => w.projectId === projectId && samePath(w.path, project.path, sys.platform))
    if (!main) {
      const state: CheckState = { projectId, command, state: 'unknown', detail: 'no workspace of the main checkout', startedAt: Date.now(), endedAt: Date.now() }
      await publish(state)
      return state
    }
    let state: CheckState
    try {
      const language = await settingLanguage(orca)
      state = await startCheck(host, {
        projectId,
        workspaceId: main.id,
        main: project.path,
        command,
        platform: sys.platform,
        title: texts(language).checkTerminal
      })
    } catch (error) {
      const code = (error as { code?: string }).code ?? reason(error)
      state = { projectId, command, state: 'unknown', detail: `terminal: ${code}`, startedAt: Date.now(), endedAt: Date.now() }
    }
    await publish(state)
    if (state.state === 'running') track(state)
    return state
  })

  await showStatus(orca)

  // Runs a restarted worker had been following.
  try {
    const keys = (await orca.storage.keys()).filter((k) => k.startsWith('check:'))
    for (const key of keys) {
      const state = (await orca.storage.get(key)) as CheckState | null
      if (state?.state === 'running') track(state)
    }
  } catch (error) {
    orca.log(`the running checks were not read: ${reason(error)}`)
  }

  await serveMcp(orca)
}

/** Stops the runs the worker follows (set by activate). */
let stopFollowing = (): void => undefined

export async function deactivate(): Promise<void> {
  stopFollowing()
  running.watch?.dispose()
  running.watch = null
  const server = running.server
  running.server = null
  await server?.close()
}
