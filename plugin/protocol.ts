// What the panel asks the worker and what the worker tells the panel (declaration merging of `orca`, as Orca's recipe
// «A panel backed by its own worker» says): both sides import this file, so the names and shapes are checked end to end.
import type { FixedStep, FormValues } from './config.ts'

/** A git project of Orca on this computer: its id in Orca, its name and its main checkout. */
export type ProjectRef = { id: string; name: string; path: string }

/** Where a value of the form came from. */
export type Source = 'git' | 'gh' | 'Makefile' | 'package.json' | 'composer.json' | 'config' | 'none'

/** The setup of a new worktree the project has now (shown, never written by the form). */
export type SetupInfo =
  | { kind: 'kit-run'; command: string } // worktree_setup.run of a project of the kit
  | { kind: 'kit-none' } // worktree_setup: null
  | { kind: 'kit-missing' } // no key worktree_setup
  | { kind: 'orca'; script: string } // scripts.setup of orca.yaml, which Orca runs when it creates a workspace
  | { kind: 'orca-none' } // no setup script in orca.yaml

/** An agent of Orca the form offers; `installed` when its command is on this computer. */
export type AgentChoice = { id: string; label: string; installed: boolean }

/** gh and its login to GitHub. */
export type GhState = { ok: true } | { ok: false; problem: 'missing' | 'auth'; detail: string }

/**
 * A project as the form shows it. `status`: `none` — no .agent-queue/config.json; `plugin` — connected by the plugin
 * (`plugin.queue` is `plugin`); `kit` — a project of the bash kit; `invalid` — a config the kit's check refuses
 * (`problems`).
 */
export type ProjectState = {
  project: ProjectRef
  status: 'none' | 'kit' | 'plugin' | 'invalid'
  problems: string[]
  values: FormValues
  sources: { baseBranch: Source; testsFull: Source }
  fixedSteps: FixedStep[]
  setup: SetupInfo
  agents: AgentChoice[]
  gh: GhState
}

/** The run of «Проверить запуском»: its command, its terminal and how it ended (by the exit code of the command). */
export type CheckState = {
  projectId: string
  command: string
  state: 'running' | 'passed' | 'failed' | 'unknown'
  /** Why the outcome is unknown: the terminal closed, Orca refused it. */
  detail?: string
  terminalId?: string
  /** The mark the terminal prints at the end: `<marker>-pass` or `<marker>-fail`. */
  marker?: string
  startedAt: number
  endedAt?: number
}

/** Why «Подключить» or «Сохранить» stopped; what the panel tells the owner to do. */
export type SaveError =
  | { code: 'gh-missing' | 'gh-auth'; detail: string }
  | { code: 'not-on-base'; branch: string; base: string }
  | { code: 'diverged' | 'ahead'; base: string; ahead: number; behind: number }
  | { code: 'no-remote-branch'; base: string }
  | { code: 'exists' | 'vanished' }
  | { code: 'invalid'; problems: string[] }
  | { code: 'no-repo' | 'project-name' | 'git' | 'push' | 'labels'; detail: string }
  /** Set by the panel: the worker did not answer the request (a timeout, the worker stopped). */
  | { code: 'request'; detail: string }

/** The outcome of a save: the commit it made (null: none was needed), whether it pushed, the labels it created. */
export type SaveAnswer =
  | { ok: true; commit: string | null; pushed: boolean; labelsCreated: string[] }
  | { ok: false; error: SaveError }

declare module 'orca' {
  interface PluginRequests {
    /** The git projects of Orca on this computer, and the one of the focused workspace. */
    'queue.projects': { input: Record<string, never>; output: { projects: ProjectRef[]; current: string | null } }
    /** What the form shows for a project: its config, or what the plugin found. */
    'queue.project': { input: { projectId: string }; output: ProjectState }
    /** «Подключить» (before: null) or «Сохранить» (before: the values the form showed). */
    'queue.save': { input: { projectId: string; before: FormValues | null; values: FormValues }; output: SaveAnswer }
    /** «Проверить запуском»: runs the command in a terminal of the main checkout. */
    'queue.check': { input: { projectId: string; command: string }; output: CheckState }
    /** The last run of «Проверить запуском» of a project, if any. */
    'queue.checkState': { input: { projectId: string }; output: CheckState | null }
  }
  interface PluginPanelEvents {
    /** A run of «Проверить запуском» started or ended. */
    'queue.check.changed': CheckState
  }
}
