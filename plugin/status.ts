// The state of the MCP server of the plugin, which the worker keeps in the plugin's storage (key STATUS_KEY) and the
// panel shows: whether the server runs on this computer, and why not. Shared by the worker and the panel, which imports
// nothing of the worker itself. When the server does not run, the plugin writes nothing into the projects: their short
// block of the rule (plugin/rule.ts) tells Claude to put nothing into the queue without the server's tools.

/** The key of the state in the plugin's storage. */
export const STATUS_KEY = 'mcp'

export type McpStatus = {
  /** The server: `shared` when another copy of this plugin (another Orca process) already serves its address. */
  server: { state: 'starting' | 'running' | 'failed'; url: string; reason?: string; shared?: boolean; at: number }
}
