// The contract between the plugin's panel and its worker (orca-plugin.json: panel `kit`, `main` plugin/worker.ts).
// Both sides import this file for its types only.
export {}

declare module 'orca' {
  interface PluginRequests {
    /** The kit version the worker read from orca-plugin.json; null when it could not. */
    'kit.version': { input: undefined; output: { version: string | null } }
  }
}
