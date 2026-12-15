// `orca plugin test`: the manifest orca-plugin.json — its entries and its access: only what this version uses — and the
// places of the code that must agree with it: the port of the MCP server's address in plugin/worker.ts, the version in
// plugin/version.ts (the one the worker's MCP server names and the panel shows; plugin/panel.test.tsx checks the drawn
// panel against the manifest too), the languages of the setting `language` in plugin/i18n.ts. `orca plugin check`
// validates the manifest itself.
import { assert, test } from 'orca/testing'
import { readFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { DEFAULT_LANGUAGE, LANGUAGES, LANGUAGE_SETTING } from './i18n.ts'
import { VERSION } from './version.ts'
import { MCP_PORT, MCP_URL, STATUS_ITEM, VERSION as SERVED } from './worker.ts'

type Manifest = {
  manifestVersion: number
  id: string
  name: string
  version: string
  execution: string
  pluginApi: number
  main: string
  engines: { orca: string }
  capabilities: { kind: string }[]
  contributes: {
    panels: { id: string; title: string; icon: string; entry: string; ui: string }[]
    statusBarItems: { id: string; text: string; icon: string; command: string }[]
    commands: { id: string; action: string }[]
    settings: { key: string; type: string; enum: string[]; enumLabels: string[]; default: string }[]
    events: { on: string }[]
    hooks: { event: string }[]
    mcpServers: { name: string; url: string }[]
  }
}

const manifest = async (): Promise<Manifest> =>
  JSON.parse(await readFile(fileURLToPath(new URL('../orca-plugin.json', import.meta.url)), 'utf8')) as Manifest

test('format 2, id agent-queue, name Agent Queue, a trusted worker plugin/worker.ts', async () => {
  const m = await manifest()
  assert.deepEqual([m.manifestVersion, m.id, m.name, m.execution, m.pluginApi, m.main], [2, 'agent-queue', 'Agent Queue', 'trusted-worker', 1, 'plugin/worker.ts'])
})

test('the version is x.y.z, the tag vX.Y.Z of a release; plugin/version.ts and the MCP server of plugin/worker.ts name the same', async () => {
  const m = await manifest()
  assert.match(m.version, /^[0-9]+\.[0-9]+\.[0-9]+$/)
  assert.equal(VERSION, m.version)
  assert.equal(SERVED, m.version)
})

test('engines.orca is at least 1.4.276, the first Orca with project.list and the MCP servers of plugins', async () => {
  const m = await manifest()
  const found = /^>=([0-9]+)\.([0-9]+)\.([0-9]+)$/.exec(m.engines.orca)
  assert.ok(found, `engines.orca «${m.engines.orca}» is no «>=x.y.z»`)
  const [major, minor, patch] = found.slice(1).map(Number)
  assert.ok(major * 1e6 + minor * 1e3 + patch >= 1 * 1e6 + 4 * 1e3 + 276, m.engines.orca)
})

// The access of this version, and no more: an update that asks for more needs the owner's approval. settings:own the
// language, storage:own the state of the queues, the moves and the updates of the rule; workspace:read and terminal:*
// the projects, «Проверить запуском», the terminals of the tests and of the steps after a merge, the chat of an agent
// that waits; agent:read the status of the reviewing Codex and of the agents of the tasks, agent:launch their start;
// workspace:create and workspace:write the workspace of a task, its name and showing it; notifications:show «#N влито»
// and «Ждёт тебя»; automation:read and automation:write the kit's automation that «Перевести на плагин» switches off.
test('the access: its settings and storage, the workspaces and terminals, the agents, notifications and the automations', async () => {
  const m = await manifest()
  assert.deepEqual(
    m.capabilities.map((c) => c.kind),
    [
      'settings:own',
      'storage:own',
      'workspace:read',
      'terminal:send',
      'terminal:read',
      'agent:read',
      'agent:launch',
      'workspace:create',
      'workspace:write',
      'notifications:show',
      'automation:read',
      'automation:write'
    ]
  )
})

test('one components panel «Agent Queue» in the right sidebar, one status bar item, its command toggles the sidebar', async () => {
  const { contributes: c } = await manifest()
  assert.deepEqual(
    c.panels.map(({ id, title, icon, entry, ui }) => ({ id, title, icon, entry, ui })),
    [{ id: 'queue', title: 'Agent Queue', icon: 'layers', entry: 'plugin/panel.tsx', ui: 'components' }]
  )
  assert.deepEqual(
    c.statusBarItems.map(({ id, text, icon, command }) => ({ id, text, icon, command })),
    [{ id: STATUS_ITEM, text: 'Agent Queue', icon: 'layers', command: 'queue.sidebar' }]
  )
  // A built-in action: no worker, no access.
  assert.deepEqual(
    c.commands.map(({ id, action }) => ({ id, action })),
    [{ id: 'queue.sidebar', action: 'sidebar.right.toggle' }]
  )
})

// The hook agent.launch.before needs no access of its own: the capabilities stay those of 0.2.x (the test above).
test('the events: the status of agents; the hooks: the creation of workspaces (the branch agent/issue-N of a task) and the launch of agents (the model and effort of the plugin\'s own)', async () => {
  const { contributes: c } = await manifest()
  assert.deepEqual(c.events, [{ on: 'agent.status.changed' }])
  assert.deepEqual(c.hooks, [{ event: 'workspace.create.before' }, { event: 'agent.launch.before' }])
})

test('one MCP server agent-queue, on this computer only, at the port plugin/worker.ts serves', async () => {
  const { contributes: c } = await manifest()
  assert.deepEqual(c.mcpServers, [{ name: 'agent-queue', url: 'http://127.0.0.1:28647/mcp' }])
  assert.equal(MCP_URL, c.mcpServers[0].url)
  assert.equal(String(MCP_PORT), /:([0-9]+)\//.exec(c.mcpServers[0].url)?.[1])
})

test('the setting language: the languages of plugin/i18n.ts, its default the default there', async () => {
  const { contributes: c } = await manifest()
  assert.deepEqual(
    c.settings.map(({ key, type, enum: values, enumLabels, default: value }) => ({ key, type, enum: values, enumLabels, default: value })),
    [{ key: LANGUAGE_SETTING, type: 'string', enum: [...LANGUAGES], enumLabels: ['Русский', 'English'], default: DEFAULT_LANGUAGE }]
  )
  assert.deepEqual([[...LANGUAGES].join(','), DEFAULT_LANGUAGE], ['ru,en', 'ru'])
})
