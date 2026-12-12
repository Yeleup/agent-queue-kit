// The worker of the Agent Queue plugin (orca-plugin.json `main`). Orca runs it as a trusted worker for as long as the
// plugin is enabled, because the plugin has a status bar item. It keeps the item's tooltip in the language of the
// setting `language` (plugin/i18n.ts), and answers the panel (plugin/protocol.ts): the projects of Orca, what the form
// of a project shows, «Подключить» / «Сохранить» (plugin/project.ts) and «Проверить запуском» (plugin/check.ts), whose
// running state lives in the plugin's storage, so a restarted worker follows the run on. The item's text and icon come
// from the manifest; pressing it runs the declarative command `queue.sidebar`, which shows or hides Orca's right
// sidebar, where the panel `queue` lives.
import type { OrcaWorkerApi } from 'orca/worker'
import { follow, startCheck, type CheckHost } from './check.ts'
import { DEFAULT_LANGUAGE, LANGUAGE_SETTING, languageOf, texts, type Language } from './i18n.ts'
import { describe, save } from './project.ts'
import type { CheckState, ProjectRef } from './protocol.ts'
import { nodeSys, type Sys } from './sys.ts'

/** The id of the status bar item in orca-plugin.json. */
export const STATUS_ITEM = 'queue'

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
}

/** Stops the runs the worker follows (set by activate). */
let stopFollowing = (): void => undefined

export function deactivate(): void {
  stopFollowing()
}
