// The few parts of Node.js the worker and the tests of the plugin use, typed for `tsc -p .` (tsconfig.json, for an
// editor or a check by hand): the plugin has no package.json and no @types/node — Orca runs the worker and
// `orca plugin test` in Node, and these are the signatures of Node's own modules.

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

declare module 'node:crypto' {
  export function randomBytes(size: number): Buffer
  export function createHmac(algorithm: 'sha256', key: string): {
    update(data: string): { digest(encoding: 'base64url' | 'hex'): string }
  }
  export function timingSafeEqual(a: Uint8Array, b: Uint8Array): boolean
}

declare module 'node:events' {
  export class EventEmitter {
    on(event: string, listener: (...args: any[]) => void): this
    once(event: string, listener: (...args: any[]) => void): this
    off(event: string, listener: (...args: any[]) => void): this
  }
}

declare module 'node:http' {
  import { EventEmitter } from 'node:events'
  export class IncomingMessage extends EventEmitter {
    readonly method?: string
    readonly url?: string
    readonly headers: Record<string, string | string[] | undefined>
    destroy(): void
  }
  export class ServerResponse extends EventEmitter {
    statusCode: number
    readonly headersSent: boolean
    readonly writableEnded: boolean
    setHeader(name: string, value: string | number): this
    writeHead(status: number, headers?: Record<string, string | number>): this
    flushHeaders(): void
    write(chunk: string): boolean
    end(chunk?: string): this
  }
  export class Server extends EventEmitter {
    listen(port: number, host: string, callback?: () => void): this
    address(): { port: number; address: string } | string | null
    close(callback?: (error?: Error) => void): this
    closeAllConnections(): void
    unref(): this
  }
  export function createServer(handler: (request: IncomingMessage, response: ServerResponse) => void): Server
  export class ClientRequest extends EventEmitter {
    end(chunk?: string): this
  }
  export function request(
    options: { host: string; port: number; path: string; method: string; headers?: Record<string, string> },
    callback: (response: IncomingMessage & { statusCode?: number }) => void
  ): ClientRequest
}

declare module 'node:fs/promises' {
  export function readFile(path: string, encoding: 'utf8'): Promise<string>
  export function writeFile(path: string, data: string, options?: 'utf8' | { encoding?: 'utf8'; mode?: number }): Promise<void>
  export function rename(from: string, to: string): Promise<void>
  export function mkdir(path: string, options?: { recursive?: boolean }): Promise<string | undefined>
  export function mkdtemp(prefix: string): Promise<string>
  export function readdir(path: string): Promise<string[]>
  export function rm(path: string, options?: { recursive?: boolean; force?: boolean }): Promise<void>
  export function cp(from: string, to: string, options?: { recursive?: boolean; dereference?: boolean }): Promise<void>
  export function stat(path: string): Promise<{ isFile(): boolean; isDirectory(): boolean; mode: number }>
  export function chmod(path: string, mode: number): Promise<void>
}

declare module 'node:path' {
  export function join(...parts: string[]): string
  export function basename(path: string): string
  export function dirname(path: string): string
  export function resolve(...parts: string[]): string
  export function isAbsolute(path: string): boolean
  export const delimiter: string
  export const sep: string
}

declare module 'node:os' {
  export function tmpdir(): string
}

declare module 'node:url' {
  export function pathToFileURL(path: string): URL
  export function fileURLToPath(url: string | URL): string
}

declare const process: {
  readonly platform: string
  readonly env: Record<string, string | undefined>
}

declare class Buffer extends Uint8Array {
  static concat(list: readonly Uint8Array[]): Buffer
  toString(encoding?: 'utf8' | 'hex' | 'base64url'): string
}

declare module 'node:test' {
  export const mock: {
    timers: {
      enable(options: { apis: ('setTimeout' | 'setInterval' | 'Date')[]; now?: number }): void
      tick(ms: number): void
      reset(): void
    }
  }
}
