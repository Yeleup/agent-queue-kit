// The worker of the Agent Queue plugin (orca-plugin.json `main`). Orca runs it as a trusted worker for as long as the
// plugin is enabled, because the plugin has a status bar item. It answers the panel (plugin/protocol.ts): the projects
// of Orca, what the form of a project shows, «Подключить» / «Сохранить» (plugin/project.ts) and «Проверить запуском»
// (plugin/check.ts), whose running state lives in the plugin's storage, so a restarted worker follows the run on; the
// queue of a connected project (plugin/queue.ts) and its switch «Очередь включена».
//
// It reads the queues of all connected projects — the git projects of Orca on this computer with
// .agent-queue/config.json — from GitHub once a minute and a few seconds after each agent event of Orca
// (`agent.status.changed`), posts each to the open panels, and shows on the status bar item how many tasks of them are in
// progress and how many wait for the owner, in the language of the setting `language` (plugin/i18n.ts). Pressing the
// item runs the declarative command `queue.sidebar`, which shows or hides Orca's right sidebar, where the panel `queue`
// lives.
//
// After each read of a project it takes the project's tasks itself (plugin/take.ts): the tasks this computer runs go on
// — their agents are followed through `agent.status.changed`, one that is gone is started again with its session — and,
// while the project may take new tasks (a project of the plugin by the config of its base branch, its queue switched on
// here), the next task is claimed and an Orca workspace made for it with the project's agent; the hook
// workspace.create.before names the branch of that workspace. When an agent hands its task in, the worker runs its full
// tests, checks the report, merges the PR and runs the steps after the merge (plugin/deliver.ts); the terminals of the
// tests and of those steps — opened with their line, in any workspace, the one open in Orca's window or another — are
// read every few seconds (REFRESH.tickMs). The panel's screen of a task (A3) asks for it with `queue.task`, «Остановить»
// is `queue.stop`, «Открыть агента» `queue.openAgent`, «Открыть терминал Setup» `queue.openSetup` (task #108). A project
// whose first setup on this computer failed has its queue switched off here; its answer carries the card «На этом
// компьютере проект не подготовить» until the owner switches the queue on again (`queue.setEnabled`).
//
// «Перевести на плагин» (task 8 of the set, plugin/move.ts): `queue.movePlan` — what the move of a project of the kit
// will do, `queue.move` — the move: the kit's automation of this computer off, one commit (the mark plugin.queue, the
// kit's rule out of the files with nothing in its place, orca.yaml) pushed into the base branch. «Убрать правило» (task
// #106, plugin/ruleupdate.ts): `queue.rulePlan` — where the plugin's block lies in the files of a project of the plugin
// (since 0.3.6 the plugin writes none, task #122), `queue.ruleChange` — one commit that takes it out, pushed (again
// after a failed push: the same commit; «Повторить» of a commit of «Обновить правило» or «Записать правило» an earlier
// version left unpushed sends that commit); one commit of the rule of a project at a time.
//
// «Ждёт тебя» (screen A4): a task that went to «Ждёт тебя» since the project's last read — its agent waits for a
// person, or a 🤖 comment blocked it — gets a notification of Orca, once per block (plugin/waiting.ts); «Ответить
// агенту» is `queue.answer` (plugin/take.ts: the comment in the issue, the agent's chat — its workspace opened first
// when Orca's window shows another, as Orca types text only there —, the labels). An agent that stands while its task is
// in progress (task #142, plugin/take.ts): one that stopped with an error goes on in its chat by itself in the rounds
// (only after a read of the queue from GitHub: no internet, no try spent), «В работе» telling when it stopped; one whose
// background command goes on for over an hour after its turn, or whose turn ended without its report 15 minutes ago,
// or that stopped with an error three times in a row — «Ждёт тебя» with its notification.
//
// It also serves the MCP server «agent-queue» that Orca offers to the agents it launches (`contributes.mcpServers`: the
// address MCP_URL), with the rule of the queue and its tools (plugin/mcp.ts, plugin/tools.ts) — when its port is taken
// by another copy of this plugin (another Orca process on this computer), that copy serves the agents —, and keeps its
// state in the plugin's storage (plugin/status.ts), which the panel shows: a server that did not start is a warning,
// and nothing is written into the projects; the secret its session ids are signed with lives in the storage too
// (SECRET_KEY), so a session issued before a restart or an update is known after it; starts the reviewer of the
// project's settings (Codex by default) for the review of a task (plugin/review.ts) and hears its status
// (agent.status.changed). The hook agent.launch.before gives the plugin's own launches of agents — a task's agent, the
// reviewer — the model and effort of the project's settings (plugin/launch.ts); every other launch runs as Orca made it.
//
// «Готовность к работе ИИ» (task #125, one project per check since task #132, plugin/readycheck.ts): «🤖 Подготовить с
// ИИ» and «Проверить снова» of the card are `queue.readinessCheck` — a new tab in the main checkout of the project
// picked in the panel with its agent «Делает задачи» and the prompt naming the project, to check through the tool
// `queue.readiness`, whose verdict of that project the plugin keeps in its storage (plugin/readiness.ts) and the panel
// shows at once. A task labelled `agent:readiness` merged today — by this computer or another — fixes the reasons of
// the source «проект» of its project here (✗ and ⚠, not «так задумано»), when the worker reads the queue; so does the
// first task of an empty project, the merge that brought the command of the full tests into its base branch. After each
// round the mark of the wait for «Утверждаю» goes once the tab of the check was closed, and the task the check enqueued
// is no longer named once the queue has it no more open. The verdict of 0.3.8–0.3.9 — one for the computer — is split by
// project at the start. Each read of a queue gives the panel the base branch: the command of the full tests in its
// config, and whether it is an empty project (fetched again every BASE_FETCH_MS, and after a merge).
//
// The consent to the setup (task #144, plugin/consent.ts): each read of the queue of a project of the plugin gives the
// panel the setup of orca.yaml of its base branch — the script and the commands of `defaultTabs` the consent covers, or
// why it was not read — and whether the project was prepared on this computer. «Одобрить» of the panel's question is
// `queue.approveSetup`, the only way the consent is given (no MCP tool, no agent, no task can): kept in the plugin's
// storage by project, then the tasks of the project Orca did not prepare before it go on (plugin/take.ts, Runs.approved).
import type { OrcaWorkerApi } from 'orca/worker'
import { Shells, follow, startCheck, type CheckHost } from './check.ts'
import { DEFAULT_LANGUAGE, LANGUAGE_SETTING, fill, languageOf, statusCounts, texts, type Language } from './i18n.ts'
import { PROTOCOL_VERSIONS, newSecret, startMcpServer, type McpServer } from './mcp.ts'
import { Launches } from './launch.ts'
import { choiceLine, readModels } from './models.ts'
import { planMove, runMove } from './move.ts'
import { AGENTS, describe, save } from './project.ts'
import type { CheckState, MoveAnswer, ProjectChoice, ProjectRef, QueueAnswer, QueueError, QueueTotals, QueueView, RuleAction, RuleAnswer, SavedNote, SetupView } from './protocol.ts'
import { notifiedKey, toNotify } from './waiting.ts'
import { baseSetupOf, baseState, connection, ghLogin, mayTakeNew, queueEnabled, readQueue, setQueueEnabled, unpreparedOf } from './queue.ts'
import { approve } from './consent.ts'
import { Reviews } from './review.ts'
import { READINESS_KEY, fixReadiness, isOldVerdict, isReadinessTask, storedVerdicts, verdictsOf } from './readiness.ts'
import { Readiness } from './readycheck.ts'
import { INSTRUCTIONS, SERVER } from './rule.ts'
import { planRule, runRuleCommit } from './ruleupdate.ts'
import { STATUS_KEY, type McpStatus } from './status.ts'
import { nodeSys, type Sys } from './sys.ts'
import { Runs, type Fetcher, type ProjectRead } from './take.ts'
import { queueTools } from './tools.ts'
import { VERSION } from './version.ts'

/** How long the panel's «Одобрить» waits for the tasks of the project to go on (task #144): under Orca's two minutes. */
const APPROVE_ANSWER_MS = 100_000

/** The id of the status bar item in orca-plugin.json. */
export const STATUS_ITEM = 'queue'
/** The port of the MCP server: the one of its address in orca-plugin.json (plugin/manifest.test.ts checks they agree). */
export const MCP_PORT = 28647
export const MCP_URL = `http://127.0.0.1:${MCP_PORT}/mcp`
/** The version the server names: the plugin's own (plugin/version.ts, which the panel shows too). */
export { VERSION }

/** The key of the secret the MCP server signs its session ids with, in the plugin's storage (plugin/mcp.ts). */
export const SECRET_KEY = 'mcp:secret'

/** What the tests change: a free port instead of MCP_PORT. */
export const options = { port: MCP_PORT }

/** The running MCP server, for deactivate and the tests. */
export const running: { server: McpServer | null } = { server: null }

/** What the worker runs on: this computer, its clock and the web (the links of approved pictures); the tests put their
 *  own here before they mount the worker. */
export const deps: { sys: Sys | null; now: () => number; fetch: Fetcher | null; env: Record<string, string | undefined> | null } = {
  sys: null,
  now: () => Date.now(),
  fetch: null,
  env: null
}

/** How often the queues are read again, how long after an agent event (the events of one change come in bursts), and
 *  how often the terminals of the tasks' tests and of their steps after the merge are read. */
export const REFRESH = { everyMs: 60_000, afterEventMs: 3_000, tickMs: 5_000 }
/** How often a read of a queue fetches the base branch for the panel (task #132): a merge today fetches it at once. */
export const BASE_FETCH_MS = 10 * 60_000
/** The key of the last base branch a read of a project's queue saw (task #132): `{tests, empty, at}`. */
export const baseKey = (projectId: string): string => `base:${projectId}`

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

/** The status bar item for the totals of the connected projects (null: not read yet) in a language. */
export function statusItem(language: Language, totals: QueueTotals | null) {
  const t = texts(language)
  if (totals === null || (totals.projects === 0 && totals.failed.length === 0))
    return { id: STATUS_ITEM, text: 'Agent Queue', tone: 'neutral' as const, tooltip: texts(language).statusTooltip }
  const failed = totals.failed.length > 0 ? ` ${fill(t.statusFailed, { projects: totals.failed.join(', ') })}` : ''
  if (totals.projects === 0) return { id: STATUS_ITEM, text: 'Agent Queue', tone: 'warning' as const, tooltip: `${t.statusTooltip}.${failed}` }
  return {
    id: STATUS_ITEM,
    text: statusCounts(language, totals.working, totals.waiting),
    tone: totals.waiting > 0 ? ('warning' as const) : ('neutral' as const),
    tooltip: `${fill(t.statusProjects, { projects: totals.projects })} ${t.statusTooltip}.${failed}`
  }
}

/** Puts the status bar item in the language of the setting, with the totals when they are read — only when it changed
 *  since `shown` (what the last update sent). Never rejects; resolves with what it sent, or `shown`. */
export async function showStatus(orca: OrcaWorkerApi, totals: QueueTotals | null, shown = ''): Promise<string> {
  const item = statusItem(await settingLanguage(orca), totals)
  const key = JSON.stringify(item)
  if (key === shown) return shown
  try {
    await orca.host.call('statusBar.update', item)
    return key
  } catch (error) {
    // A host without a status bar (an Orca server without the desktop app) refuses it; the worker goes on.
    orca.log(`statusBar.update failed: ${reason(error)}`)
    return shown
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

/** Keeps the state of the MCP server in the plugin's storage, for the panel (an earlier version kept more there: it
 *  goes). */
async function keepServer(orca: OrcaWorkerApi, server: McpStatus['server']): Promise<void> {
  try {
    const state: McpStatus = { server }
    await orca.storage.set(STATUS_KEY, state)
  } catch (error) {
    orca.log(`the MCP state was not stored: ${reason(error)}`)
  }
}

/** The secret of the MCP server's session ids: the stored one, or a new one — `store` when it is to be stored (none
 *  was there), once the server listens, so a copy of the plugin whose port is taken writes none. */
async function sessionSecret(orca: OrcaWorkerApi): Promise<{ secret: string; store: boolean }> {
  try {
    const kept = await orca.storage.get(SECRET_KEY)
    if (typeof kept === 'string' && /^[0-9a-f]{64}$/.test(kept)) return { secret: kept, store: false }
    return { secret: newSecret(), store: true }
  } catch (error) {
    // Unread, it is not overwritten either: the sessions of this run end with it.
    orca.log(`the MCP session secret was not read: ${reason(error)}`)
    return { secret: newSecret(), store: false }
  }
}

/** Starts the MCP server, or records why it did not start; nothing is written into the projects either way. */
async function serveMcp(orca: OrcaWorkerApi, launches: Launches, readiness: Readiness): Promise<Reviews> {
  const reviews = new Reviews(orca, launches)
  orca.events.on('agent.status.changed', (event) => reviews.status(event.terminalId, event.state, { title: event.title, sessionId: event.sessionId }))
  const url = `http://127.0.0.1:${options.port}/mcp`
  await keepServer(orca, { state: 'starting', url, at: Date.now() })
  const { secret, store } = await sessionSecret(orca)
  try {
    running.server = await startMcpServer({
      port: options.port,
      name: SERVER,
      version: VERSION,
      instructions: INSTRUCTIONS,
      tools: queueTools(reviews, readiness),
      secret,
      log: (message) => orca.log(message)
    })
    orca.log(`the MCP server ${SERVER} listens at ${running.server.url}`)
    if (store) {
      await orca.storage.set(SECRET_KEY, secret).catch((error: unknown) => orca.log(`the MCP session secret was not stored: ${reason(error)}`))
    }
    await keepServer(orca, { state: 'running', url: running.server.url, at: Date.now() })
  } catch (error) {
    if ((error as { code?: string }).code === 'EADDRINUSE' && (await ownServerAt(url))) {
      orca.log(`the MCP server ${SERVER} at ${url} is served by another copy of this plugin`)
      await keepServer(orca, { state: 'running', url, shared: true, at: Date.now() })
      return reviews
    }
    const why = listenError(error, options.port)
    orca.log(`the MCP server ${SERVER} did not start: ${why}`)
    await keepServer(orca, { state: 'failed', url, reason: why, at: Date.now() })
  }
  return reviews
}

export default async function activate(orca: OrcaWorkerApi): Promise<void> {
  const sys = deps.sys ?? nodeSys()
  /** The environment of the worker: where Codex keeps its list of models (CODEX_HOME, HOME). */
  const env = deps.env ?? process.env
  /** The tickets of the plugin's own launches of agents, which the hook agent.launch.before takes. */
  const launches = new Launches(() => deps.now(), (message) => orca.log(message))
  const runs = new Runs(orca, sys, {
    now: () => deps.now(),
    fetch: deps.fetch ?? ((url) => fetch(url, { signal: AbortSignal.timeout(30_000) })),
    changed: (view) => orca.panels.post('queue.task.changed', view),
    language: () => settingLanguage(orca),
    asked: () => refreshSoon(),
    launches,
    models: () => readModels(sys, env)
  })
  /** The open issues of each project's last read, the states of their other numbers and when the read began: what a
   *  round takes from. */
  /** «Готовность к работе ИИ»: the check the panel asks for, the tool of the MCP server (task #125). */
  const lastRead = new Map<string, ProjectRead>()
  /** The open tasks agent:readiness of a project by its last read; null when it was not read. */
  const openReadiness = (projectId: string): number[] | null => {
    const read = lastRead.get(projectId)
    return read ? read.issues.filter((i) => isReadinessTask(i.labels)).map((i) => i.number) : null
  }
  const readiness = new Readiness({
    orca,
    sys,
    now: () => deps.now(),
    launches,
    projects: () => projects(orca),
    openReadiness,
    changed: () => refreshSoon()
  })
  // The verdict of 0.3.8–0.3.9, one for the computer, split by project: each its row, «Компьютер», «MCP-серверы» and the
  // time of that check (the panel reads either).
  try {
    const kept = await orca.storage.get(READINESS_KEY)
    if (isOldVerdict(kept)) {
      await orca.storage.set(READINESS_KEY, storedVerdicts(verdictsOf(kept)) as never)
      orca.log('the verdict of «Готовность к работе ИИ» of this computer was split by project')
    }
  } catch (error) {
    orca.log(`the verdict of «Готовность к работе ИИ» was not split by project: ${reason(error)}`)
  }
  /** When a read of each project last fetched its base branch. */
  const baseFetched = new Map<string, number>()
  const following = new Set<string>()
  /** The last answer of each connected project, and its last queue read. */
  const answers = new Map<string, QueueAnswer>()
  const lastGood = new Map<string, QueueView>()
  let totals: QueueTotals | null = null
  let shown = ''
  const show = async () => {
    shown = await showStatus(orca, totals, shown)
  }
  let active = true
  let timer: ReturnType<typeof setInterval> | null = null
  let ticker: ReturnType<typeof setInterval> | null = null
  let soon: ReturnType<typeof setTimeout> | null = null
  stop = () => {
    active = false
    if (timer !== null) clearInterval(timer)
    if (ticker !== null) clearInterval(ticker)
    if (soon !== null) clearTimeout(soon)
  }

  // «Проверить запуском» opens its terminal with the command: Orca runs it in any workspace (plugin/check.ts).
  const host: CheckHost = {
    async create(workspaceId, title, command) {
      return (await orca.host.call('terminal.create', command === undefined ? { workspaceId, title } : { workspaceId, title, command })).terminalId
    },
    async read(terminalId) {
      const { lines, truncated } = await orca.host.call('terminal.read', { terminalId, maxLines: 400 })
      return { lines, truncated }
    },
    async close(terminalId) {
      await orca.host.call('terminal.close', { terminalId })
    }
  }
  const shells = new Shells(host, sys.platform)

  const publish = async (state: CheckState) => {
    await orca.storage.set(checkKey(state.projectId), state)
    orca.panels.post('queue.check.changed', state)
  }

  /** Follows a running check to its end, once per project. */
  const track = (state: CheckState) => {
    if (following.has(state.projectId)) return
    following.add(state.projectId)
    void follow(host, state, () => !active, { keep: publish, shells, log: (message) => orca.log(message) })
      .then(async (end) => {
        if (active && end.state !== 'running') await publish(end)
      })
      .catch((error) => orca.log(`the check of ${state.projectId} was not followed: ${reason(error)}`))
      .finally(() => following.delete(state.projectId))
  }

  // --- the queues ---------------------------------------------------------------------------------------------------

  /** The queue of one project now; `login` is read when not given (one read per round of all projects). */
  const readOne = async (project: ProjectRef, login?: { login: string } | { error: QueueError }): Promise<QueueAnswer> => {
    const connected = await connection(sys, project)
    if (connected.status === 'none') return { ok: false, error: { code: 'not-connected' }, queue: null }
    if (connected.status === 'invalid') return { ok: false, error: { code: 'invalid', problems: connected.problems }, queue: null }
    const who = login ?? (await ghLogin(sys, project.path))
    const enabled = await queueEnabled(orca.storage, project.id)
    // «На этом компьютере проект не подготовить» (task #108), while the queue is off here for it.
    const unprepared = await unpreparedOf(orca.storage, project.id)
    const last = lastGood.get(project.id)
    if ('error' in who) return { ok: false, error: who.error, queue: last ? { ...last, enabled, unprepared } : null }
    const now = deps.now()
    const read = await readQueue(sys, { main: project.path, repo: connected.repo, login: who.login, now })
    if (!read.ok) return { ok: false, error: read.error, queue: last ? { ...last, enabled, unprepared } : null }
    lastRead.set(project.id, { issues: read.issues, states: read.states, login: who.login, at: now })
    // The base branch (task #132): fetched every BASE_FETCH_MS, and at once after a merge of today the last fetch did not
    // see; the state before, to know the merge that brought the command into an empty project.
    const lastMerge = Math.max(0, ...read.groups.merged.map((t) => t.mergedAt ?? 0))
    const fetchedAt = baseFetched.get(project.id) ?? 0
    const fetch = now - fetchedAt >= BASE_FETCH_MS || lastMerge > fetchedAt
    if (fetch) baseFetched.set(project.id, now)
    const base = await baseState(sys, project.path.replace(/[\\/]+$/, ''), fetch).catch(() => null)
    const before = await orca.storage.get(baseKey(project.id)).catch(() => null)
    if (base !== null) await orca.storage.set(baseKey(project.id), { tests: base.tests, empty: base.empty, at: now }).catch(() => undefined)
    // A task agent:readiness merged today, here or on another computer, fixes the reasons «проект» of the project here;
    // so does the first merge of today after an empty project without the command got it (task #132).
    const wasEmpty = before !== null && typeof before === 'object' && (before as { empty?: unknown }).empty === true && (before as { tests?: unknown }).tests === false
    const firstAfter = wasEmpty && base?.tests === true ? read.groups.merged.find((t) => (t.mergedAt ?? 0) >= ((before as { at?: number }).at ?? 0)) : undefined
    for (const task of read.groups.merged) {
      if ((task.readiness !== true && task !== firstAfter) || task.mergedAt === undefined) continue
      await fixReadiness(orca.storage, project.id, task.number, task.mergedAt).catch((error: unknown) =>
        orca.log(`the readiness of ${project.name} was not fixed by #${task.number}: ${reason(error)}`)
      )
    }
    // A task in progress this computer runs says what its agent was launched with («Claude · Opus 5.5 · high») — and
    // when its agent stopped with an error the plugin goes on from (task #142).
    for (const task of read.groups.working) {
      const launch = await runs.launchOf(project.id, task.number).catch(() => undefined)
      if (launch) task.launch = launch
      const failedAt = await runs.failedOf(project.id, task.number).catch(() => undefined)
      if (failedAt !== undefined) task.failedAt = failedAt
    }
    // The setup of orca.yaml of the base branch (task #144): the card asks for the consent to it, a project of the plugin
    // never prepared here waits for it.
    const setup = connected.status === 'plugin' ? await setupView(project).catch(() => null) : null
    const queue: QueueView = {
      projectId: project.id,
      repo: connected.repo,
      kit: connected.status === 'kit',
      agent: connected.agent,
      enabled,
      readAt: now,
      ...read.groups,
      unprepared,
      base,
      setup
    }
    lastGood.set(project.id, queue)
    await notify(project, queue)
    return { ok: true, queue }
  }

  /** The setup of orca.yaml of a project's base branch for the card (task #144): what the consent covers, or why it was
   *  not read; null — none there. */
  const setupView = async (project: ProjectRef): Promise<SetupView | null> => {
    const found = await baseSetupOf(sys, project.path.replace(/[\\/]+$/, ''))
    if (found === null || found.kind === 'none') return null
    const prepared = await runs.preparedHere(project.id)
    return found.kind === 'script' ? { kind: 'script', text: found.text, prepared } : { kind: 'unread', why: found.why, prepared }
  }

  /** A notification of Orca for each task of the project that went to «Ждёт тебя» since its last read — not one whose
   *  answer from the panel is on its way (a 🤖 comment of its launch is no new question). One read after another: two
   *  reads at once (the panel's and the minute's) never notify a task twice. */
  let notifying: Promise<void> = Promise.resolve()
  const notify = (project: ProjectRef, queue: QueueView): Promise<void> => (notifying = notifying.then(() => notifyNow(project, queue)))
  const notifyNow = async (project: ProjectRef, queue: QueueView) => {
    try {
      const kept = await orca.storage.get(notifiedKey(project.id))
      const before = kept !== null && typeof kept === 'object' && !Array.isArray(kept) ? (kept as Record<string, number>) : null
      const { tasks, record } = toNotify(queue.waiting, before)
      await orca.storage.set(notifiedKey(project.id), record)
      if (tasks.length === 0) return
      const t = texts(await settingLanguage(orca))
      for (const task of tasks) {
        if ((await runs.get(project.id, task.number))?.answer) continue
        await orca.host
          .call('notifications.show', { title: fill(t.waitingNotice, { number: task.number, title: task.title }), body: fill(t.waitingNoticeBody, { project: project.name }) })
          .catch((error: unknown) => orca.log(`the notification of #${task.number} was not shown: ${reason(error)}`))
      }
    } catch (error) {
      orca.log(`the notifications of ${project.name} were not shown: ${reason(error)}`)
    }
  }

  /** Keeps an answer, tells the open panels, and recounts the status bar item from every connected project's queue. */
  /** The reads of the queues in the order they began: the answer of a read that began before the one kept (a round's,
   *  slower than the panel's «Обновить») does not replace it. */
  let reads = 0
  const keptRead = new Map<string, number>()
  const keep = (project: ProjectRef, answer: QueueAnswer, began: number) => {
    if (began < (keptRead.get(project.id) ?? 0)) return
    keptRead.set(project.id, began)
    if (answer.ok || answer.error.code !== 'not-connected') answers.set(project.id, answer)
    else answers.delete(project.id)
    orca.panels.post('queue.list.changed', { projectId: project.id, answer })
  }

  const recount = async (names: Map<string, string>) => {
    const next: QueueTotals = { projects: 0, working: 0, waiting: 0, failed: [] }
    for (const [id, answer] of answers) {
      if (answer.ok) {
        next.projects += 1
        next.working += answer.queue.working.length
        next.waiting += answer.queue.waiting.length
      } else next.failed.push(names.get(id) ?? id)
    }
    next.failed.sort((a, b) => a.localeCompare(b))
    totals = next
    await show()
  }

  let running: Promise<void> | null = null
  let again = false
  /** Reads the queues of all connected projects; one round at a time, a round asked for meanwhile runs after it. */
  const refreshAll = async (): Promise<void> => {
    if (running) {
      again = true
      return running
    }
    running = (async () => {
      do {
        again = false
        try {
          const list = await projects(orca)
          const names = new Map(list.map((p) => [p.id, p.name]))
          const connected: ProjectRef[] = []
          for (const p of list) if ((await connection(sys, p)).status !== 'none') connected.push(p)
          const ids = new Set(connected.map((p) => p.id))
          for (const id of [...answers.keys()]) if (!ids.has(id)) answers.delete(id)
          const login = connected.length > 0 ? await ghLogin(sys, connected[0].path) : undefined
          for (const project of connected) {
            if (!active) return
            lastRead.delete(project.id)
            const began = ++reads
            keep(project, await readOne(project, login), began)
            const read = lastRead.get(project.id)
            if (!read || !active) continue
            try {
              // A task taken changes the queue: the round after this one shows it in progress.
              if (await runs.round(project, read, () => mayTakeNew(sys, orca.storage, project, deps.now()))) again = true
            } catch (error) {
              orca.log(`the tasks of ${project.name} were not taken: ${reason(error)}`)
            }
          }
          if (active) await recount(names)
          // The mark of the wait for «Утверждаю» of a check whose tab is closed; the task of a check no longer open.
          if (active) await readiness.sweep(openReadiness).catch((error: unknown) => orca.log(`the marks of the readiness checks were not looked at: ${reason(error)}`))
        } catch (error) {
          orca.log(`the queues were not read: ${reason(error)}`)
        }
      } while (again && active)
    })().finally(() => {
      running = null
    })
    return running
  }

  /** A round a few seconds from now; the events of one change of an agent come in bursts. */
  const refreshSoon = () => {
    if (!active || soon !== null) return
    soon = background(
      setTimeout(() => {
        soon = null
        void refreshAll()
      }, REFRESH.afterEventMs)
    )
  }

  orca.events.on('agent.status.changed', (event) => {
    void runs.status(event).catch((error) => orca.log(`an agent event was not taken: ${reason(error)}`))
    refreshSoon()
  })

  // The workspace of a task gets the task's branch (agent/issue-N): Orca would name it after the workspace, with its prefix.
  orca.hooks.on('workspace.create.before', (event, next) => {
    const branch = runs.branchFor(event.projectId, event.name)
    if (branch !== undefined) return next({ ...event, branch })
  })

  // A launch of the plugin's own — a task's agent, the reviewer — gets the model and effort of the project's settings
  // in its command, and the session it continues (#117); one whose command cannot take that session is refused (the
  // plugin then launches the agent anew with its assignment). Any other launch (the owner's) runs as Orca made it.
  orca.hooks.on('agent.launch.before', (event, next) => {
    const change = launches.apply(event)
    if (change === null) return
    if ('deny' in change) return { deny: change.deny }
    return next({ ...event, command: change.command, env: { ...event.env, ...change.env } })
  })

  orca.settings.onDidChange(({ key }) => {
    if (key === LANGUAGE_SETTING) void show()
  })

  orca.panels.handle('queue.projects', async () => {
    const list = await projects(orca)
    const choices: ProjectChoice[] = []
    for (const p of list) choices.push({ ...p, connected: (await connection(sys, p)).status !== 'none' })
    // Those with .agent-queue/config.json first; the other git projects after them, for the form that connects them.
    choices.sort((a, b) => Number(b.connected) - Number(a.connected) || a.name.localeCompare(b.name))
    const focused = await focusedProject(orca)
    return { projects: choices, current: choices.some((p) => p.id === focused) ? focused : (choices[0]?.id ?? null) }
  })

  /** The last «Подключить» or «Сохранить» of each project that no panel has shown yet: the next `queue.project` gives
   *  it once (the panel that saved reads the project right after; one closed meanwhile shows it when it opens). */
  const savedNotes = new Map<string, SavedNote>()
  orca.panels.handle('queue.project', async ({ projectId }) => {
    const state = await describe(sys, await projectById(orca, projectId), env)
    const saved = savedNotes.get(projectId)
    savedNotes.delete(projectId)
    return saved ? { ...state, saved } : state
  })

  orca.panels.handle('queue.save', async ({ projectId, before, values }) => {
    const answer = await save(sys, await projectById(orca, projectId), before, values)
    if (answer.ok && answer.commit) {
      const label = AGENTS.find((a) => a.id === values.agent)?.label ?? values.agent
      const agent = choiceLine(label, { agent: values.agent, model: values.model, effort: values.effort }, await readModels(sys, env))
      savedNotes.set(projectId, { commit: answer.commit, base: before ? before.baseBranch : values.baseBranch.trim(), fresh: before === null, agent })
    }
    return answer
  })

  // «Перевести на плагин» (plugin/move.ts): one move of a project at a time; a press while it runs waits for it.
  const moveDeps = { sys, orca, now: () => deps.now() }
  const moving = new Map<string, Promise<MoveAnswer>>()
  orca.panels.handle('queue.movePlan', async ({ projectId }) => planMove(moveDeps, await projectById(orca, projectId)))
  orca.panels.handle('queue.move', async ({ projectId, setup }) => {
    const project = await projectById(orca, projectId)
    const going = moving.get(projectId)
    if (going) return going
    const move = runMove(moveDeps, project, setup).finally(() => moving.delete(projectId))
    moving.set(projectId, move)
    const answer = await move
    refreshSoon()
    return answer
  })

  // «Убрать правило» and «Повторить» of a commit of the rule (plugin/ruleupdate.ts): one commit of the rule of a project
  // at a time; a press while one runs waits for it and gets its answer.
  const updating = new Map<string, Promise<RuleAnswer>>()
  const ruleCommit = async (projectId: string, action: RuleAction): Promise<RuleAnswer> => {
    const project = await projectById(orca, projectId)
    const going = updating.get(projectId)
    if (going) return going
    const commit = runRuleCommit(moveDeps, project, action).finally(() => updating.delete(projectId))
    updating.set(projectId, commit)
    return commit
  }
  orca.panels.handle('queue.rulePlan', async ({ projectId }) => planRule(moveDeps, await projectById(orca, projectId)))
  orca.panels.handle('queue.ruleChange', async ({ projectId, action }) => {
    if (action !== 'remove' && action !== 'update' && action !== 'write') throw new Error(`queue.ruleChange: unknown action ${JSON.stringify(action)}`)
    return ruleCommit(projectId, action)
  })

  orca.panels.handle('queue.list', async ({ projectId }) => {
    const project = await projectById(orca, projectId)
    const began = ++reads
    const answer = await readOne(project)
    keep(project, answer, began)
    await recount(new Map((await projects(orca)).map((p) => [p.id, p.name])))
    return answer
  })

  orca.panels.handle('queue.setEnabled', async ({ projectId, enabled }) => {
    await projectById(orca, projectId)
    await setQueueEnabled(orca.storage, projectId, enabled)
    const queue = lastGood.get(projectId)
    if (queue) lastGood.set(projectId, { ...queue, enabled, unprepared: await unpreparedOf(orca.storage, projectId) })
    return { enabled: await queueEnabled(orca.storage, projectId) }
  })

  orca.panels.handle('queue.task', async ({ projectId, number }) => {
    const project = await projectById(orca, projectId)
    const connected = await connection(sys, project)
    const agent = connected.status === 'kit' || connected.status === 'plugin' ? connected.agent : 'Claude'
    const issue = lastRead.get(projectId)?.issues.find((i) => i.number === number) ?? null
    return runs.view(project, issue, agent, number)
  })

  orca.panels.handle('queue.stop', async ({ projectId, number }) => {
    const project = await projectById(orca, projectId)
    const who = await ghLogin(sys, project.path)
    const view = await runs.stop(projectId, number, 'login' in who ? who.login : 'owner')
    refreshSoon()
    return view
  })

  orca.panels.handle('queue.openAgent', async ({ projectId, number }) => {
    await projectById(orca, projectId)
    return { opened: await runs.openAgent(projectId, number) }
  })

  orca.panels.handle('queue.openSetup', async ({ projectId, number }) => {
    await projectById(orca, projectId)
    return { opened: await runs.openSetup(projectId, number) }
  })

  orca.panels.handle('queue.answer', async ({ projectId, number, text }) => {
    const project = await projectById(orca, projectId)
    const connected = await connection(sys, project)
    if (connected.status !== 'kit' && connected.status !== 'plugin') {
      throw Object.assign(new Error(`${project.name} is not connected to the queue`), { code: 'invalid_params' })
    }
    const who = await ghLogin(sys, project.path)
    const outcome = await runs.answer(project, { repo: connected.repo, number, text, login: 'login' in who ? who.login : 'owner' })
    refreshSoon()
    return outcome
  })

  // «Одобрить» of the consent to the setup (task #144): only this press of the panel gives it — no MCP tool and no agent
  // can. Then the tasks of the project stopped by a setup Orca skipped go on (their empty workspaces removed).
  // The consent is kept at once; the tasks go on behind it — the panel's request is answered within APPROVE_ANSWER_MS
  // (Orca's limit of a panel's request is two minutes), with the tasks done by then, and the queue is read again when
  // the rest is done.
  orca.panels.handle('queue.approveSetup', async ({ projectId }) => {
    await projectById(orca, projectId)
    const approval = await approve(orca.storage, projectId, deps.now())
    refreshSoon()
    const going = runs.approved(projectId).then(
      (done) => {
        refreshSoon()
        return done
      },
      (error: unknown) => {
        orca.log(`the tasks of ${projectId} did not go on after the setup was approved: ${error instanceof Error ? error.message : String(error)}`)
        return { continued: [], kept: [] }
      }
    )
    let timer: ReturnType<typeof setTimeout> | undefined
    const late = new Promise<null>((resolve) => {
      timer = setTimeout(() => resolve(null), APPROVE_ANSWER_MS)
    })
    const done = await Promise.race([going, late])
    clearTimeout(timer)
    return { at: approval.at, continued: done?.continued ?? [], kept: done?.kept ?? [] }
  })

  orca.panels.handle('queue.readinessCheck', async ({ projectId }) => {
    const { opened } = await readiness.launch(await projectById(orca, projectId))
    return { opened }
  })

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
      state = await startCheck(host, shells, {
        projectId,
        workspaceId: main.id,
        main: project.path,
        command,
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

  await show()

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

  const reviews = await serveMcp(orca, launches, readiness)

  // The queues now, then once a minute; the terminals of the tasks' tests and steps after the merge every few seconds,
  // one reading at a time, and then the tabs of reviewers Orca started again.
  void refreshAll()
  timer = background(setInterval(() => void refreshAll(), REFRESH.everyMs))
  let ticking = false
  ticker = background(
    setInterval(() => {
      if (ticking || !active) return
      ticking = true
      void runs
        .tick()
        .catch((error) => orca.log(`the tasks' terminals were not read: ${reason(error)}`))
        // A reviewer Orca started again in the workspace open in its window is closed (plugin/review.ts).
        .then(() => reviews.sweep())
        .catch((error) => orca.log(`the reviewers started again were not looked for: ${reason(error)}`))
        .finally(() => {
          ticking = false
        })
    }, REFRESH.tickMs)
  )
}

/** A timer that never keeps Node alive by itself (the worker's process lives as long as Orca keeps the plugin on; a
 *  test that fails before it deactivates the worker still ends). */
function background<T>(timer: T): T {
  ;(timer as { unref?: () => void }).unref?.()
  return timer
}

/** Stops the runs the worker follows and its reading of the queues (set by activate). */
let stop = (): void => undefined

export async function deactivate(): Promise<void> {
  stop()
  const server = running.server
  running.server = null
  await server?.close()
}
