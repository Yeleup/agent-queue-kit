// The owner's consent to the setup of a project's workspaces on this computer (task #144, the owner's decision of
// 22.12.2026). Since Orca 1.4.317 Orca runs the setup of orca.yaml (`scripts.setup`, and the commands of `defaultTabs`)
// only once it was approved on this computer; `workspace.create` of a plugin cannot approve it, so a task of a project
// never approved here got a workspace without its setup and stopped (task #138). The card «Готовность к работе ИИ»
// asks for the consent once per project — «Одобрить подготовку», the script of the base branch shown whole, «Одобрить» —,
// and with it the plugin makes the workspaces of the project's tasks by the command of Orca that runs the setup
// explicitly (`orca worktree create … --setup run`), whatever Orca's own approval or its `setupRunPolicy` say.
//
//   approvalsOf(value), approvalOf(…)  the consents kept in the plugin's storage (APPROVALS_KEY: a map by project id,
//                                      this computer's) — only the panel's press of «Одобрить» writes one (the worker's
//                                      `queue.approveSetup`); no MCP tool, no agent and no task can
//   approve(storage, id, at)           the consent of a project, kept across restarts, updates and changes of orca.yaml
//   skippedAfter(storage, id, …)       Orca skipped the setup though the consent was there: the check's ✗ counts again
//   withConsent(verdict, approval)     a verdict of «Готовность к работе ИИ» as it holds the tasks after the consent: the
//                                      ✗ «Orca здесь не запускает подготовку» (an old skip, `setupRunPolicy`) no longer
//   baseSetup(sys, main, base)         the setup of orca.yaml of origin/<base> — the script and the commands of
//                                      `defaultTabs`, as Orca asks to approve them —, none, or why it was not read
//   createCommand(…), removeCommand(…) the lines of Orca's CLI the plugin runs in a terminal of the main checkout
//   closeCommand(…)                    the same for the terminal of a task's agent (task #163)
//   placeState(sys, path, initial)     whether a task's workspace is empty: no change in its files (a new file too), its
//                                      HEAD on the commit it was made on — only such a workspace the plugin removes
//
// Pure but for `baseSetup` and `placeState`, which take the worker's Sys: the panel imports this file too.
import { orcaSetup } from './project.ts'
import { quotePath, type Shell } from './check.ts'
import type { Verdict } from './readiness.ts'
import type { Sys } from './sys.ts'

/** The key of the consents in the plugin's storage: `{ <project id>: SetupApproval }`. */
export const APPROVALS_KEY = 'setup-approved'

/** The consent of one project on this computer: when it was given; `skipped` — Orca skipped the setup of a task of the
 *  project after it (task #144, «Согласие есть, а Orca подготовку всё равно не запустила»). */
export type SetupApproval = { at: number; skipped?: { number: number; at: number } }

export type Approvals = Record<string, SetupApproval>

type Store = { get(key: string): Promise<unknown>; set(key: string, value: never): Promise<void> }

const isObject = (v: unknown): v is Record<string, unknown> => v !== null && typeof v === 'object' && !Array.isArray(v)

/** The consents a stored value holds; an empty map for anything else. */
export function approvalsOf(value: unknown): Approvals {
  if (!isObject(value)) return {}
  const out: Approvals = {}
  for (const [id, v] of Object.entries(value)) {
    if (!isObject(v) || typeof v.at !== 'number') continue
    const s = v.skipped
    out[id] = isObject(s) && typeof s.number === 'number' && typeof s.at === 'number' ? { at: v.at, skipped: { number: s.number, at: s.at } } : { at: v.at }
  }
  return out
}

/** The consent of a project, by the stored value of APPROVALS_KEY; null when it was not given here. */
export const approvalOf = (value: unknown, projectId: string): SetupApproval | null => approvalsOf(value)[projectId] ?? null

/** The consent of a project now; null when it was not given on this computer. */
export async function readApproval(storage: Pick<Store, 'get'>, projectId: string): Promise<SetupApproval | null> {
  return approvalOf(await storage.get(APPROVALS_KEY).catch(() => null), projectId)
}

let writing: Promise<unknown> = Promise.resolve()

/** One write of the consents after another: two at once never lose one. */
async function update(storage: Store, change: (all: Approvals) => Approvals): Promise<Approvals> {
  const next = writing.then(async () => {
    const all = change(approvalsOf(await storage.get(APPROVALS_KEY)))
    await storage.set(APPROVALS_KEY, all as never)
    return all
  })
  writing = next.catch(() => undefined)
  return next
}

/** The consent of a project, given by the owner's press of «Одобрить» in the panel (the worker's `queue.approveSetup`):
 *  the first press keeps its time; a later one only clears a skip after it. */
export async function approve(storage: Store, projectId: string, at: number): Promise<SetupApproval> {
  const all = await update(storage, (a) => ({ ...a, [projectId]: { at: a[projectId]?.at ?? at } }))
  return all[projectId]
}

/** Orca skipped the setup of task #number though the project's consent was there (or the setup passed again: `null`):
 *  the ✗ «Orca здесь не запускает подготовку» counts again until a setup of the project passes. */
export async function skippedAfter(storage: Store, projectId: string, skip: { number: number; at: number } | null): Promise<void> {
  await update(storage, (a) => {
    const now = a[projectId]
    if (!now || (skip === null && !now.skipped)) return a
    return { ...a, [projectId]: skip === null ? { at: now.at } : { at: now.at, skipped: skip } }
  })
}

/** The name of the reason ✗ the check gives a project whose setup Orca does not run here (plugin/readycheck.ts,
 *  SKIP_RULE): by an old skip of a task, or by the project's `setupRunPolicy`. */
export const SKIP_REASON = 'Orca здесь не запускает подготовку'

/** Whether a reason is that ✗. */
export const isSkipReason = (r: { mark: string; text: string }): boolean => r.mark === 'bad' && r.text.includes(SKIP_REASON)

/**
 * A verdict as it holds the tasks of its project once the setup is approved here (task #144): the plugin runs the setup
 * itself (`--setup run`), so neither a skip before the consent nor the project's `setupRunPolicy` is a ✗ — in a verdict
 * saved before the consent and in a new one. Unless Orca skipped the setup after the consent: then every reason stays.
 */
export function withConsent(verdict: Verdict | null, approval: SetupApproval | null): Verdict | null {
  if (verdict === null || approval === null || approval.skipped) return verdict
  const reasons = verdict.project.reasons.filter((r) => !isSkipReason(r))
  return reasons.length === verdict.project.reasons.length ? verdict : { ...verdict, project: { ...verdict.project, reasons } }
}

// --- the setup of the base branch -------------------------------------------------------------------------------------

/** One entry of `defaultTabs` of orca.yaml: the tab's title and its command. */
export type DefaultTab = { title: string | null; command: string | null }

const indentOf = (l: string): number => /^ */.exec(l)?.[0].length ?? 0

/** A value of one line: quotes taken off, a comment after it dropped. */
function scalar(raw: string): string {
  const rest = raw.trim()
  const quoted = /^"(.*)"\s*(#.*)?$/.exec(rest) ?? /^'(.*)'\s*(#.*)?$/.exec(rest)
  if (quoted) return quoted[1]
  return rest.replace(/\s+#.*$/, '').trim()
}

/**
 * The entries of `defaultTabs` of orca.yaml, in order (a block list of maps: `- title: …`, `command: …` — one line, or
 * a block `|`/`>`); empty when it has none. A small reader of this one key, as `orcaSetup` of plugin/project.ts reads
 * `scripts.setup`, not of YAML at large.
 */
export function defaultTabsOf(text: string): DefaultTab[] {
  const lines = text.split(/\r?\n/)
  const start = lines.findIndex((l) => /^defaultTabs:\s*(#.*)?$/.test(l))
  if (start < 0) return []
  const tabs: DefaultTab[] = []
  let tab: DefaultTab | null = null
  let keyIndent = -1
  for (let i = start + 1; i < lines.length; i++) {
    const line = lines[i]
    if (line.trim() === '' || /^\s*#/.test(line)) continue
    if (indentOf(line) === 0) break
    let body = line
    const item = /^(\s*)-\s+(.*)$/.exec(line)
    if (item) {
      tab = { title: null, command: null }
      tabs.push(tab)
      keyIndent = item[1].length + 2
      body = ' '.repeat(keyIndent) + item[2]
    }
    if (tab === null) continue
    const m = /^(\s*)(title|command|color):\s*(.*)$/.exec(body)
    if (!m || m[1].length !== keyIndent) continue
    const rest = m[3].replace(/\s+#.*$/, '').trim()
    let value: string
    if (/^[|>][-+0-9]*$/.test(rest)) {
      const block: string[] = []
      let indent = -1
      let j = i + 1
      for (; j < lines.length; j++) {
        const l = lines[j]
        if (l.trim() === '') {
          block.push('')
          continue
        }
        if (indentOf(l) <= keyIndent) break
        if (indent < 0) indent = indentOf(l)
        block.push(l.slice(Math.min(indent, indentOf(l))))
      }
      i = j - 1
      value = block.join(rest.startsWith('>') ? ' ' : '\n').trim()
    } else value = scalar(m[3])
    if (m[2] === 'title') tab.title = value === '' ? null : value
    else if (m[2] === 'command') tab.command = value === '' ? null : value
  }
  return tabs
}

/**
 * The text the consent covers, as Orca composes its own approval of a setup: the script of `scripts.setup`, then each
 * command of `defaultTabs` under its line `# defaultTabs[<n>] <title>`, a blank line between them.
 */
export function approvalText(script: string, tabs: readonly DefaultTab[]): string {
  const entries = tabs
    .map((tab, i) => {
      const command = tab.command?.trim()
      return command ? `# defaultTabs[${i + 1}]${tab.title ? ` ${tab.title}` : ''}\n${command}` : null
    })
    .filter((e): e is string => e !== null)
  return [script.trim(), ...entries].filter((e) => e !== '').join('\n\n')
}

/** The setup of orca.yaml of the project's base branch: its text for the consent; none — no orca.yaml there or no
 *  `scripts.setup` in it; unread — git did not give it (why). */
export type BaseSetup = { kind: 'none' } | { kind: 'script'; text: string } | { kind: 'unread'; why: string }

const tail = (s: string): string =>
  s
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l !== '')
    .at(-1) ?? ''

/** The setup of orca.yaml of origin/<base> as the last fetch left it (`git ls-tree`, `git show` in the main checkout). */
export async function baseSetup(sys: Sys, main: string, base: string): Promise<BaseSetup> {
  const ref = `origin/${base}`
  const listed = await sys.run('git', ['ls-tree', '--name-only', ref, '--', 'orca.yaml'], { cwd: main, timeoutMs: 30_000 })
  if (listed.code !== 0) return { kind: 'unread', why: `git ls-tree ${ref}: ${tail(listed.stderr) || `exit ${listed.code}`}` }
  if (listed.stdout.trim() === '') return { kind: 'none' }
  const shown = await sys.run('git', ['show', `${ref}:orca.yaml`], { cwd: main, timeoutMs: 30_000 })
  if (shown.code !== 0) return { kind: 'unread', why: `git show ${ref}:orca.yaml: ${tail(shown.stderr) || `exit ${shown.code}`}` }
  const script = orcaSetup(shown.stdout)
  if (script === null || script.trim() === '') return { kind: 'none' }
  return { kind: 'script', text: approvalText(script, defaultTabsOf(shown.stdout)) }
}

// --- Orca's commands ----------------------------------------------------------------------------------------------------

/** What a task's new workspace is made with. */
export type CreateInput = {
  projectId: string
  /** `agent-issue-<N>`: the hook workspace.create.before names its branch agent/issue-<N>. */
  name: string
  base: string
  agent: string
  /** Only promptOf of plugin/take.ts: the plugin's own words and the path of the task file — never a person's text. */
  prompt: string
  /** The model and effort given to Orca's CLI — only where the hook agent.launch.before cannot put them into the
   *  agent's command (Windows: Orca's wrapper of the setup there is not changed, plugin/launch.ts); null otherwise. */
  model: string | null
  effort: string | null
}

/**
 * The line of Orca's CLI that makes a task's workspace with its setup run explicitly, whatever Orca's approval and
 * `setupRunPolicy` say (`--setup run`), and the task's agent in a terminal of it (`--surface terminal`), not nested
 * under the main checkout it is typed in (`--no-parent`). Orca starts the agent after the setup when orca.yaml has
 * `setupAgentStartupPolicy: wait-for-setup`, beside it otherwise — as Orca does for its own workspaces. Every value is
 * quoted for the shell of the terminal; `orca` is the CLI of Orca in its terminals (plugin/deliver.ts runs `orca
 * worktree rm` so too).
 */
export function createCommand(input: CreateInput, shell: Shell): string {
  const q = (v: string) => quotePath(v, shell)
  const parts = [
    'orca worktree create',
    `--repo ${q(`id:${input.projectId}`)}`,
    `--name ${q(input.name)}`,
    `--base-branch ${q(`origin/${input.base}`)}`,
    '--setup run',
    `--agent ${q(input.agent)}`,
    ...(input.model !== null ? [`--model ${q(input.model)}`] : []),
    ...(input.effort !== null ? [`--effort ${q(input.effort)}`] : []),
    '--surface terminal',
    '--no-parent',
    `--prompt ${q(input.prompt)}`,
    '--json'
  ]
  return parts.join(' ')
}

/** Orca's removal of an empty workspace of a task: no hooks of orca.yaml (its setup never ran), never `--force` — a
 *  workspace with changes is not removed by it. Its branch stays (`git branch -d` after it). */
export const removeCommand = (path: string, shell: Shell): string => `orca worktree rm --worktree ${quotePath(`path:${path}`, shell)} --json`

/** `orca terminal close`: Orca closes the terminal of a task's agent whatever workspace its window shows (task #163);
 *  only that terminal — without `--tab`, which would close a person's terminals beside it too. */
export const closeCommand = (terminalId: string, shell: Shell): string => `orca terminal close --terminal ${quotePath(terminalId, shell)} --json`

// --- whether a workspace is empty -----------------------------------------------------------------------------------------

/** What a task's workspace holds: `empty` — no change in its files and HEAD on the commit it was made on; `changed` —
 *  a change in its files (a new file too); `commits` — HEAD moved since it was made (a commit, pushed or not);
 *  `unknown` — that commit is not known, or git did not answer: the workspace is kept. */
export type PlaceState = 'empty' | 'changed' | 'commits' | 'unknown'

/**
 * Whether the plugin may remove a task's workspace (task #144): only `empty` — `git status --porcelain
 * --untracked-files=all` says nothing, and HEAD is the commit the workspace was made on (`initial`, recorded when the
 * plugin made it; the commits a resumed task brought are in it). A workspace an older plugin made has no record: its
 * own reflog of HEAD tells (the file `logs/HEAD` of its git dir — `git reflog` shows HEAD even without one) — every
 * entry moved HEAD onto the commit it is on now, from nothing or from that commit: it never moved since it was made. A
 * reflog that is not there or is empty, or git that does not answer: unknown, the workspace stays.
 */
export async function placeState(sys: Sys, path: string, initial: string | null): Promise<PlaceState> {
  const git = (args: string[]) => sys.run('git', args, { cwd: path, timeoutMs: 30_000 })
  const status = await git(['status', '--porcelain', '--untracked-files=all'])
  if (status.code !== 0) return 'unknown'
  if (status.stdout.trim() !== '') return 'changed'
  const head = await git(['rev-parse', 'HEAD'])
  if (head.code !== 0) return 'unknown'
  const now = head.stdout.trim()
  if (initial !== null) return now === initial ? 'empty' : 'commits'
  const log = await git(['rev-parse', '--path-format=absolute', '--git-path', 'logs/HEAD'])
  if (log.code !== 0) return 'unknown'
  const text = await sys.readText(log.stdout.trim()).catch(() => null)
  const entries = (text ?? '')
    .split(/\r?\n/)
    .filter((l) => l.trim() !== '')
    .map((l) => l.split(' '))
  if (entries.length === 0) return 'unknown'
  return entries.every(([from, to]) => to === now && (from === now || /^0+$/.test(from ?? ''))) ? 'empty' : 'commits'
}
