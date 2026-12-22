// The project of the queue that a directory belongs to, for the tools of the MCP server (plugin/project.ts connects a
// project): the main checkout of its git repository (also from a worktree of it) and the queue's settings there,
// `.agent-queue/config.json` in the kit's format. A project with that file is in the queue; the plugin leads it when its
// config says so (`plugin.queue` is `plugin`: connected by the plugin, README «Настройки проекта») and its CLAUDE.md
// and AGENTS.md hold no rule of the kit (plugin/rulefile.ts) — otherwise the bash kit leads it, and its rule applies as
// before.
import { readFile, stat } from 'node:fs/promises'
import { dirname, isAbsolute, join, resolve } from 'node:path'
import { reviewOf, type Json } from './config.ts'
import type { Choice } from './models.ts'
import { QueueError, system, tail } from './run.ts'

export type EntryRule = 'files' | 'boost'

export type Project = {
  /** The main checkout of the project (the directory of its `.agent-queue/`). */
  main: string
  /** The GitHub repository of the queue, `owner/name`. */
  repo: string
  baseBranch: string
  testsFull: string
  /** What never goes into a task of this project (the config's `data_rule`). */
  dataRule: string
  /** Where the rule lives as a file: blocks in CLAUDE.md and AGENTS.md, or Laravel Boost's guideline (the config's
   *  entry_rule; without it boost when the project has boost.json, as the kit resolves it). */
  entryRule: EntryRule
  /** The config marks the project connected by the plugin (`plugin.queue` is `plugin`). */
  pluginQueue: boolean
  /** The agent that compares a task with its picture before it is enqueued, its model and effort (`plugin.review`;
   *  Codex with its own settings without it). */
  review: Choice
}

/** The directory is in no project of the queue: its rule does not apply there, and work goes on as without the plugin. */
export class NotConnected extends QueueError {}

const exists = (path: string): Promise<boolean> =>
  stat(path).then(
    (s) => s.isFile(),
    () => false
  )

/** The relative path of the queue's settings in a main checkout. */
export const CONFIG = '.agent-queue/config.json'

const REPO = /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/

/** A path as one comparable string: resolved, with forward slashes, lower case on Windows and macOS. */
export function samePath(path: string): string {
  const resolved = resolve(path).replace(/\\/g, '/').replace(/\/+$/, '')
  return process.platform === 'win32' || process.platform === 'darwin' ? resolved.toLowerCase() : resolved
}

/** The main checkout of the git repository of a directory; null when the directory is in no repository. */
export async function mainCheckout(dir: string): Promise<string | null> {
  const result = await system.run('git', ['-C', dir, 'rev-parse', '--path-format=absolute', '--git-common-dir'])
  if (result.code === -1) throw new QueueError(`git не запустился: ${tail(result)}`)
  if (result.code !== 0) return null
  const common = result.stdout.trim()
  return common === '' ? null : dirname(common)
}

/** The settings of the queue of a main checkout, null when it has no `.agent-queue/config.json`. */
export async function readProject(main: string): Promise<Project | null> {
  let text: string
  try {
    text = await readFile(join(main, CONFIG), 'utf8')
  } catch (error) {
    if ((error as { code?: string }).code === 'ENOENT') return null
    throw new QueueError(`не прочитать ${join(main, CONFIG)}: ${error instanceof Error ? error.message : String(error)}`)
  }
  let config: Record<string, unknown>
  try {
    config = JSON.parse(text) as Record<string, unknown>
  } catch {
    throw new QueueError(`${join(main, CONFIG)} — не JSON: поправьте файл настроек очереди`)
  }
  if (typeof config !== 'object' || config === null || Array.isArray(config)) {
    throw new QueueError(`${join(main, CONFIG)} — не объект JSON: поправьте файл настроек очереди`)
  }
  const repo = config.repo
  if (typeof repo !== 'string' || !REPO.test(repo)) {
    throw new QueueError(`${join(main, CONFIG)}: нет ключа repo вида owner/name — поправьте файл настроек очереди`)
  }
  const tests = config.tests as { full?: unknown } | undefined
  return {
    main,
    repo,
    baseBranch: typeof config.base_branch === 'string' ? config.base_branch : 'main',
    testsFull: typeof tests?.full === 'string' ? tests.full : '',
    dataRule:
      typeof config.data_rule === 'string' && config.data_rule.trim() !== ''
        ? config.data_rule.trim()
        : 'The issue never contains data of the project: names, phone numbers, message texts, ids of real customers, tokens or keys.',
    // As the kit resolved it: the config's entry_rule, else boost when the project has Laravel Boost.
    entryRule: config.entry_rule === 'boost' || (config.entry_rule === undefined && (await exists(join(main, 'boost.json')))) ? 'boost' : 'files',
    pluginQueue: (config.plugin as { queue?: unknown } | null | undefined)?.queue === 'plugin',
    review: reviewOf(config as Json)
  }
}

/**
 * The project of the directory an agent names (its working directory): an absolute path in a git repository whose main
 * checkout has the queue's settings. Anything else is refused with the reason.
 */
export async function resolveProject(dir: unknown): Promise<Project> {
  if (typeof dir !== 'string' || dir.trim() === '' || !isAbsolute(dir)) {
    throw new QueueError('project: нужен абсолютный путь рабочего каталога сессии (её основной копии проекта или worktree)')
  }
  const main = await mainCheckout(dir)
  if (main === null) throw new NotConnected(`${dir} — не каталог git-репозитория: очередь есть только у проекта с git`)
  const project = await readProject(main)
  if (project === null) {
    throw new NotConnected(`проект ${main} не подключён к очереди: в нём нет ${CONFIG} — правило очереди здесь не действует`)
  }
  return project
}
