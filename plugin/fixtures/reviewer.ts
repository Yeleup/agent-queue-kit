// The stand of the tests of the plugin's own reviewers (plugin/review.ts): the review of a task's text (`queue.review`,
// plugin/review.test.ts) and the questions of an ordinary day (`queue.questions`, plugin/questions.test.ts). A mock Orca
// for `Reviews` — «the agent» is the mock's answer to agent.launch, which writes the report where the prompt says —, a
// project with the directory of a picture, and the files a launch names.
import { hostError } from 'orca/testing'
import type { OrcaWorkerApi } from 'orca/worker'
import { mkdtemp, rm, stat, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { project, type Project as TempProject } from './world.ts'
import { readProject, type Project } from '../projectdir.ts'

/** The page of the picture of `world`. */
export const PAGE = '<!doctype html><title>Картина</title><h2>Задача 1 · Выгрузка заказов</h2>'

export type Launch = { workspaceId: string; agent: string; prompt?: string }

/** The report file and the prompt file a launch names. */
export const reportOf = (prompt: string) => /Write your report into (.+)\.$/.exec(prompt)![1]
export const promptFileOf = (prompt: string) => /^Read the file (.+?) and do the review/.exec(prompt)![1]
export const exists = (path: string) => stat(path).then(() => true, () => false)

/** A row of agents.list in the mock. */
export type AgentRow = { terminalId: string; state: 'working' | 'blocked' | 'waiting' | 'done'; title?: string | null; sessionId?: string | null }

/** A mock Orca for Reviews: its workspaces, a launch that does `codex`, the agents it lists (`agents`; without it
 *  agents.list is an unknown method), the focused workspace (`context`, null by default), `terminal.close` (`close`;
 *  it closes by default), the lines of a terminal (`lines`; without it terminal.read is an unknown method), the plugin's
 *  storage, and every call. A `codex` that throws is a launch Orca refuses. */
export function orcaWith(options: {
  workspaces: { id: string; name: string; path: string; hostId?: string | null }[]
  codex?: (launch: Launch, terminalId: string) => void | Promise<void>
  agents?: (workspaceId: string) => AgentRow[]
  context?: () => { workspaceId?: string; branch: string; displayName: string; terminals: { id: string; title?: string }[] } | null
  close?: (terminalId: string) => void
  lines?: (terminalId: string) => string[]
  storage?: Map<string, unknown>
}) {
  const calls: { method: string; params: any }[] = []
  const logs: string[] = []
  const storage = options.storage ?? new Map<string, unknown>()
  let terminals = 0
  const orca = {
    log: (line: string) => logs.push(line),
    storage: {
      get: async (key: string) => (storage.has(key) ? structuredClone(storage.get(key)) : null),
      set: async (key: string, value: unknown) => void storage.set(key, structuredClone(value))
    },
    host: {
      call: async (method: string, params: any) => {
        calls.push({ method, params })
        if (method === 'workspace.list') {
          return { workspaces: options.workspaces.map((w) => ({ kind: 'worktree', branch: 'main', hostId: 'local', ...w })), truncated: false }
        }
        if (method === 'agent.launch') {
          const terminalId = `term-${++terminals}`
          await options.codex?.(params, terminalId)
          return { terminalId }
        }
        if (method === 'terminal.close') {
          options.close?.(params.terminalId)
          return { closed: true }
        }
        if (method === 'terminal.read' && options.lines) return { lines: options.lines(params.terminalId), truncated: false }
        if (method === 'workspace.readContext') return options.context?.() ?? null
        if (method === 'agents.list' && options.agents) {
          return { agents: options.agents(params.workspaceId).map((a) => ({ title: null, ...a, agent: 'codex', stateStartedAt: 0 })) }
        }
        throw hostError('unknown_method', method)
      }
    }
  }
  return { orca: orca as unknown as OrcaWorkerApi, calls, logs, storage }
}

export async function world(): Promise<{ p: TempProject; project: Project; pages: string; remove: () => Promise<void> }> {
  const p = await project()
  const pages = await mkdtemp(join(tmpdir(), 'agent-queue-picture-'))
  await writeFile(join(pages, 'index.html'), PAGE)
  return {
    p,
    project: (await readProject(p.main))!,
    pages,
    remove: async () => {
      await p.remove()
      await rm(pages, { recursive: true, force: true })
    }
  }
}
