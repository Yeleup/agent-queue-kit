// The few parts of Node.js the worker and the tests of the plugin use, typed for `tsc -p .` (tests/plugin.sh): the
// plugin has no package.json and no @types/node — Orca runs the worker and `orca plugin test` in Node, and these are the
// signatures of Node's own modules.

declare module 'node:child_process' {
  export type ExecFileOptions = {
    cwd?: string
    env?: Record<string, string | undefined>
    timeout?: number
    maxBuffer?: number
    windowsHide?: boolean
    encoding?: 'utf8'
  }
  export type ExecFileError = Error & { code?: number | string; killed?: boolean; signal?: string | null }
  export function execFile(
    file: string,
    args: readonly string[],
    options: ExecFileOptions,
    callback: (error: ExecFileError | null, stdout: string, stderr: string) => void
  ): { stdin: { end(data?: string): void } | null }
}

declare module 'node:fs/promises' {
  export function readFile(path: string, encoding: 'utf8'): Promise<string>
  export function writeFile(path: string, data: string, encoding?: 'utf8'): Promise<void>
  export function rename(from: string, to: string): Promise<void>
  export function mkdir(path: string, options?: { recursive?: boolean }): Promise<string | undefined>
  export function mkdtemp(prefix: string): Promise<string>
  export function rm(path: string, options?: { recursive?: boolean; force?: boolean }): Promise<void>
  export function stat(path: string): Promise<{ isFile(): boolean; isDirectory(): boolean; mode: number }>
}

declare module 'node:path' {
  export function join(...parts: string[]): string
  export function basename(path: string): string
  export function dirname(path: string): string
  export function resolve(...parts: string[]): string
  export const delimiter: string
  export const sep: string
}

declare module 'node:os' {
  export function tmpdir(): string
}

declare module 'node:url' {
  export function fileURLToPath(url: string | URL): string
}

declare const process: {
  readonly platform: string
  readonly env: Record<string, string | undefined>
}
