// The state of the MCP server of the plugin, which the worker keeps in the plugin's storage (key STATUS_KEY) and the
// panel shows: whether the server runs on this computer, and every project where the rule of the queue went as a file
// instead (plugin/fallback.ts). Shared by the worker and the panel, which imports nothing of the worker itself.

/** The key of the state in the plugin's storage. */
export const STATUS_KEY = 'mcp'

export type Fallback = {
  /** The main checkout of the project. */
  project: string
  name: string
  /** Why the rule went to a file: the server did not start, or Claude did not connect to it in time. */
  kind: 'server' | 'connect'
  /** The cause in a few words (the server's error), when there is one. */
  detail?: string
  at: number
  /** The files written (relative to the main checkout); empty when they held the rule already. */
  files: string[]
  /** Why the files could not be written, when they could not. */
  error?: string
}

export type McpStatus = {
  /** The server: `shared` when another copy of this plugin (another Orca process) already serves its address. */
  server: { state: 'starting' | 'running' | 'failed'; url: string; reason?: string; shared?: boolean; at: number }
  fallbacks: Fallback[]
  /** The projects (main checkouts) whose Claude, launched by Orca on this computer, connected to the server — when it
   *  was last seen: the move of a project from the kit removes the kit's rule only for such a project (task #81).
   *  Absent in a state an earlier version kept. */
  connected?: { project: string; at: number }[]
}
