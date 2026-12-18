// The worker's side of connecting a project (the form of the panel, screen A1 of the picture): what the plugin finds in
// a project by itself, and «Подключить» / «Сохранить» — the config written in the kit's format, one commit with only
// .agent-queue/config.json pushed into the base branch, the queue's labels created in GitHub. git and gh only, through
// Sys (plugin/sys.ts); GitHub through gh, no token of its own.
//
//   describe(sys, project, env)           what the form shows: the config's values, or what the plugin found, and
//                                         the models of the agents (Codex's list from env's CODEX_HOME or HOME)
//   save(sys, project, before, values)    «Подключить» (before null) or «Сохранить» (before: the values shown)
import {
  CONFIG_PATH,
  DATA_RULE_TEMPLATE,
  changedText,
  changesOf,
  configProblems,
  configText,
  formOf,
  githubLanguageOf,
  newConfig,
  projectName,
  type FormValues,
  type Json
} from './config.ts'
import { readModels } from './models.ts'
import type { AgentChoice, GhState, ProjectRef, ProjectState, SaveAnswer, SaveError, SetupInfo, Source } from './protocol.ts'
import type { Sys } from './sys.ts'

/** The labels of the queue, as the kit created them. */
export const LABELS = [
  { name: 'agent', color: '1d76db', description: 'Очередь агентов: задача ждёт координатора' },
  { name: 'agent:in-progress', color: 'fbca04', description: 'Очередь агентов: задача в работе у координатора' },
  { name: 'agent:blocked', color: 'd93f0b', description: 'Очередь агентов: нужен человек (вопрос в комментарии)' }
] as const

/** The agents of Orca the form offers, with the commands their CLIs install; Claude first, the default. */
export const AGENTS: readonly { id: string; label: string; commands: readonly string[] }[] = [
  { id: 'claude', label: 'Claude', commands: ['claude'] },
  { id: 'codex', label: 'Codex', commands: ['codex'] },
  { id: 'gemini', label: 'Gemini', commands: ['gemini'] },
  { id: 'opencode', label: 'OpenCode', commands: ['opencode'] },
  { id: 'copilot', label: 'GitHub Copilot', commands: ['copilot'] },
  { id: 'cursor', label: 'Cursor', commands: ['cursor-agent'] },
  { id: 'qwen-code', label: 'Qwen Code', commands: ['qwen'] },
  { id: 'droid', label: 'Droid', commands: ['droid'] },
  { id: 'grok', label: 'Grok', commands: ['grok'] },
  { id: 'kimi', label: 'Kimi', commands: ['kimi'] }
]

/** The trailer that marks a commit of the plugin's form: the only kind of commit a retry may push for itself. */
export const COMMIT_TRAILER = 'Agent-Queue: config'

const join = (main: string, rel: string): string => `${main.replace(/[\\/]+$/, '')}/${rel}`
const lastLine = (s: string): string =>
  s
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l.length > 0)
    .slice(-1)[0] ?? ''

// --- what the plugin finds ---------------------------------------------------------------------------------------------

/** Whether a Makefile has a target `test` (a rule line `test:` or `a test b:`, not a variable `test := …`). */
export function makefileHasTest(text: string): boolean {
  return text.split(/\r?\n/).some((line) => {
    if (/^[\s#.]/.test(line) || line.startsWith('\t')) return false
    const m = /^([^:=#]+?)\s*::?(?!=)/.exec(line)
    return m !== null && m[1].split(/\s+/).includes('test')
  })
}

/** Whether a package.json or composer.json has a script `test`. */
export function scriptsHaveTest(text: string): boolean {
  try {
    const scripts = (JSON.parse(text) as { scripts?: Record<string, unknown> }).scripts
    const t = scripts && typeof scripts === 'object' ? scripts.test : undefined
    return (typeof t === 'string' && t.trim() !== '') || (Array.isArray(t) && t.length > 0)
  } catch {
    return false
  }
}

/** The full test command the plugin finds, the first of: target test of the Makefile, script test of package.json,
 *  script test of composer.json. */
export async function detectTests(sys: Sys, main: string): Promise<{ command: string; source: Source }> {
  for (const name of ['GNUmakefile', 'makefile', 'Makefile']) {
    const text = await sys.readText(join(main, name))
    if (text !== null) {
      if (makefileHasTest(text)) return { command: 'make test', source: 'Makefile' }
      break
    }
  }
  const pkg = await sys.readText(join(main, 'package.json'))
  if (pkg !== null && scriptsHaveTest(pkg)) return { command: 'npm test', source: 'package.json' }
  const composer = await sys.readText(join(main, 'composer.json'))
  if (composer !== null && scriptsHaveTest(composer)) return { command: 'composer test', source: 'composer.json' }
  return { command: '', source: 'none' }
}

/** The setup script of orca.yaml (`scripts.setup`: a block `|`/`>` or one line), or null. A small reader of this one
 *  key, not of YAML at large. */
export function orcaSetup(text: string): string | null {
  const lines = text.split(/\r?\n/)
  const indentOf = (l: string) => /^ */.exec(l)?.[0].length ?? 0
  const scripts = lines.findIndex((l) => /^scripts:\s*(#.*)?$/.test(l))
  if (scripts < 0) return null
  for (let i = scripts + 1; i < lines.length; i++) {
    const line = lines[i]
    if (line.trim() === '' || /^\s*#/.test(line)) continue
    if (indentOf(line) === 0) return null
    const m = /^(\s+)setup:\s*(.*)$/.exec(line)
    if (!m) continue
    const own = m[1].length
    const rest = m[2].replace(/\s+#.*$/, '').trim()
    if (/^[|>][-+0-9]*$/.test(rest)) {
      const body: string[] = []
      let indent = -1
      for (let j = i + 1; j < lines.length; j++) {
        const l = lines[j]
        if (l.trim() === '') {
          body.push('')
          continue
        }
        if (indentOf(l) <= own) break
        if (indent < 0) indent = indentOf(l)
        body.push(l.slice(Math.min(indent, indentOf(l))))
      }
      const script = body.join(rest.startsWith('>') ? ' ' : '\n').trim()
      return script === '' ? null : script
    }
    if (rest === '') return null
    const quoted = /^"(.*)"$/.exec(rest) ?? /^'(.*)'$/.exec(rest)
    return quoted ? quoted[1] : rest
  }
  return null
}

/** orca.yaml asks Orca to start a new workspace's agent only after its setup: `setupAgentStartupPolicy: wait-for-setup`. */
export const waitsInYaml = (text: string): boolean => /^setupAgentStartupPolicy:\s*["']?wait-for-setup["']?\s*(#.*)?$/m.test(text)

/** orca.yaml has a setup Orca runs before a new workspace's agent: a non-empty `scripts.setup` and wait-for-setup (task
 *  #138: only there may the plugin tell that Orca skipped the setup). */
export const setupBeforeAgent = (text: string): boolean => (orcaSetup(text) ?? '').trim() !== '' && waitsInYaml(text)

/** The base branch: origin/HEAD of the main checkout, else the default branch GitHub names (gh), as agent-queue init. */
export async function detectBase(sys: Sys, main: string): Promise<{ branch: string; source: Source }> {
  const head = await sys.run('git', ['symbolic-ref', '--quiet', '--short', 'refs/remotes/origin/HEAD'], { cwd: main })
  const fromGit = head.code === 0 ? head.stdout.trim().replace(/^origin\//, '') : ''
  if (fromGit !== '') return { branch: fromGit, source: 'git' }
  const gh = await sys.run('gh', ['repo', 'view', '--json', 'defaultBranchRef', '--jq', '.defaultBranchRef.name'], { cwd: main, timeoutMs: 30_000 })
  const fromGh = gh.code === 0 ? gh.stdout.trim() : ''
  if (fromGh !== '') return { branch: fromGh, source: 'gh' }
  return { branch: '', source: 'none' }
}

/** gh on this computer, logged in to GitHub. */
export async function ghState(sys: Sys, main: string): Promise<GhState> {
  const version = await sys.run('gh', ['--version'], { cwd: main, timeoutMs: 15_000 })
  if (version.missing) return { ok: false, problem: 'missing', detail: '' }
  if (version.code !== 0) return { ok: false, problem: 'missing', detail: lastLine(version.stderr) }
  const auth = await sys.run('gh', ['auth', 'status', '--hostname', 'github.com'], { cwd: main, timeoutMs: 30_000 })
  if (auth.code !== 0) return { ok: false, problem: 'auth', detail: lastLine(auth.stderr || auth.stdout) }
  return { ok: true }
}

/** The agents the form offers: those whose CLI is on this computer, and the ones the config names (the agent of the
 *  tasks, the agent of the review); Claude when none. */
export async function detectAgents(sys: Sys, current: string | null | readonly string[]): Promise<AgentChoice[]> {
  const named = (current === null ? [] : typeof current === 'string' ? [current] : current).filter((id) => id !== '')
  const out: AgentChoice[] = []
  for (const agent of AGENTS) {
    let installed = false
    for (const command of agent.commands) if (await sys.which(command)) installed = true
    if (installed || named.includes(agent.id)) out.push({ id: agent.id, label: agent.label, installed })
  }
  for (const id of named) if (!out.some((a) => a.id === id)) out.push({ id, label: id, installed: false })
  if (!out.some((a) => a.id === 'claude')) out.unshift({ id: 'claude', label: 'Claude', installed: false })
  return out
}

/** owner/name of a GitHub remote URL (git@github.com:o/n.git, ssh://git@github.com/o/n, https://github.com/o/n.git). */
export function originRepo(url: string): string | null {
  const m = /^(?:git@github\.com:|ssh:\/\/git@github\.com\/|https:\/\/(?:[^@/]+@)?github\.com\/)([A-Za-z0-9_.-]+)\/([A-Za-z0-9_.-]+?)(?:\.git)?\/?$/.exec(url.trim())
  return m ? `${m[1]}/${m[2]}` : null
}

/** The GitHub repository of the main checkout, owner/name as gh names it: the origin's, else gh's own pick. */
async function repoOf(sys: Sys, main: string): Promise<{ repo: string } | { error: string }> {
  const url = await sys.run('git', ['remote', 'get-url', 'origin'], { cwd: main })
  const guess = url.code === 0 ? originRepo(url.stdout) : null
  const view = await sys.run('gh', ['repo', 'view', ...(guess ? [guess] : []), '--json', 'nameWithOwner', '--jq', '.nameWithOwner'], {
    cwd: main,
    timeoutMs: 30_000
  })
  const repo = view.stdout.trim()
  if (view.code !== 0 || !/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(repo)) return { error: lastLine(view.stderr) || repo }
  return { repo }
}

/** Which project a config makes: the plugin's (`plugin.queue` is `plugin`), the kit's, or one the kit refuses. */
function statusOf(text: string): { status: 'kit' | 'plugin' | 'invalid'; value: Json; problems: string[] } {
  const problems = configProblems(text)
  let value: Json = null
  try {
    value = JSON.parse(text) as Json
  } catch {
    value = null
  }
  if (problems.length > 0) return { status: 'invalid', value, problems }
  const plugin = (value as { plugin?: { queue?: unknown } }).plugin
  return { status: plugin?.queue === 'plugin' ? 'plugin' : 'kit', value, problems }
}

function setupOf(value: Json, kit: boolean, orcaYaml: string | null): SetupInfo {
  const v = value as Record<string, Json> | null
  if (kit && v && typeof v === 'object') {
    if (!Object.prototype.hasOwnProperty.call(v, 'worktree_setup')) return { kind: 'kit-missing' }
    const s = v.worktree_setup as { run?: unknown } | null
    if (s === null) return { kind: 'kit-none' }
    return { kind: 'kit-run', command: typeof s.run === 'string' ? s.run : '' }
  }
  const script = orcaYaml === null ? null : orcaSetup(orcaYaml)
  return script === null ? { kind: 'orca-none' } : { kind: 'orca', script }
}

/** What the form shows for a project. */
export async function describe(sys: Sys, project: ProjectRef, env: Record<string, string | undefined> = {}): Promise<ProjectState> {
  const main = project.path
  const [text, orcaYaml, gh, models] = await Promise.all([
    sys.readText(join(main, CONFIG_PATH)),
    sys.readText(join(main, 'orca.yaml')),
    ghState(sys, main),
    readModels(sys, env)
  ])
  if (text !== null) {
    const { status, value, problems } = statusOf(text)
    const { values, fixedSteps } = formOf(value)
    return {
      project,
      status,
      problems,
      values,
      sources: { baseBranch: 'config', testsFull: 'config' },
      fixedSteps,
      setup: setupOf(value, status !== 'plugin', orcaYaml),
      agents: await detectAgents(sys, [values.agent, values.reviewAgent]),
      models,
      gh
    }
  }
  const [base, tests, agents] = await Promise.all([detectBase(sys, main), detectTests(sys, main), detectAgents(sys, ['codex'])])
  const agent = agents.find((a) => a.id === 'claude' && a.installed) ?? agents.find((a) => a.installed) ?? agents[0]
  return {
    project,
    status: 'none',
    problems: [],
    values: {
      baseBranch: base.branch,
      testsFull: tests.command,
      agent: agent?.id ?? 'claude',
      model: null,
      effort: null,
      reviewAgent: 'codex',
      reviewModel: null,
      reviewEffort: null,
      maxInProgress: null,
      afterMerge: '',
      dataRule: DATA_RULE_TEMPLATE
    },
    sources: { baseBranch: base.source, testsFull: tests.source },
    fixedSteps: [],
    setup: setupOf(null, false, orcaYaml),
    agents,
    models,
    gh
  }
}

// --- «Подключить» and «Сохранить» -------------------------------------------------------------------------------------

const fail = (error: SaveError): SaveAnswer => ({ ok: false, error })

function commitMessage(language: 'ru' | 'en', fresh: boolean): string {
  const title =
    language === 'en'
      ? fresh
        ? 'agent-queue: connect the project to the agent queue'
        : 'agent-queue: change the settings of the agent queue'
      : fresh
        ? 'agent-queue: проект подключён к очереди агентов'
        : 'agent-queue: настройки очереди агентов изменены'
  const body =
    language === 'en'
      ? 'The settings of the queue in .agent-queue/config.json, from the form of the Orca plugin «Agent Queue».'
      : 'Настройки очереди — .agent-queue/config.json, из формы плагина Orca «Agent Queue».'
  return `${title}\n\n${body}\n\n${COMMIT_TRAILER}`
}

/**
 * «Подключить» (before null: no config yet) or «Сохранить» (before: the values the form showed; only what changed since
 * is written). In order, and nothing after the first step that fails:
 *   1. gh is there and logged in;
 *   2. the main checkout is on the base branch (of the config; for a new one, of the form); `git fetch origin <base>`;
 *      behind origin/<base> only — a fast-forward; diverged, or ahead with commits of its own — nothing is committed;
 *      ahead by one commit of this form (a retry after a push or the labels failed) — that commit is reused;
 *   3. the new text of the config (a new one in the kit's format, or the old text with the changed fields) checked
 *      against the kit's schema, and the branch by git check-ref-format;
 *   4. one commit with only .agent-queue/config.json (other changes of the main checkout untouched); none when the
 *      committed config already says it;
 *   5. a push of exactly that commit to origin/<base>;
 *   6. the labels agent, agent:in-progress, agent:blocked created in GitHub when missing.
 */
export async function save(sys: Sys, project: ProjectRef, before: FormValues | null, typed: FormValues): Promise<SaveAnswer> {
  const main = project.path
  // A branch and a command typed in the form: blanks around them are no part of them (a field left as it was stays so).
  const tidy = (key: 'baseBranch' | 'testsFull') => (before && typed[key] === before[key] ? typed[key] : typed[key].trim())
  const values: FormValues = { ...typed, baseBranch: tidy('baseBranch'), testsFull: tidy('testsFull') }
  const git = (args: string[], timeoutMs?: number) => sys.run('git', args, { cwd: main, ...(timeoutMs ? { timeoutMs } : {}) })
  const gitError = (what: string, r: { stderr: string; stdout: string; code: number }) =>
    fail({ code: 'git', detail: `${what}: ${lastLine(r.stderr || r.stdout) || `exit ${r.code}`}` })

  const gh = await ghState(sys, main)
  if (!gh.ok) return fail({ code: gh.problem === 'missing' ? 'gh-missing' : 'gh-auth', detail: gh.detail })
  // The form's own values first, before git is touched: a base branch and a test command the kit takes.
  const early = configProblems(configText(newConfig('owner/name', values))).filter((p) => /^(base_branch|tests\.full|data_rule)\b/.test(p))
  if (early.length > 0) return fail({ code: 'invalid', problems: early })

  const path = join(main, CONFIG_PATH)
  const onDisk = await sys.readText(path)
  if (before === null && onDisk !== null) {
    // A config appeared since the form was read — or this form's own commit of an earlier attempt: reused below.
    const own = statusOf(onDisk)
    if (own.status !== 'plugin') return fail({ code: 'exists' })
  }
  if (before !== null && onDisk === null) return fail({ code: 'vanished' })

  // The base branch the commit goes into: the config's for a saved form, the form's for a new connection.
  const base = before === null ? values.baseBranch : before.baseBranch
  const branch = await git(['branch', '--show-current'])
  if (branch.code !== 0) return gitError('git branch', branch)
  if (branch.stdout.trim() !== base) return fail({ code: 'not-on-base', branch: branch.stdout.trim(), base })
  const fetch = await git(['fetch', '--quiet', 'origin', `+refs/heads/${base}:refs/remotes/origin/${base}`], 300_000)
  if (fetch.code !== 0) {
    const remote = await git(['ls-remote', '--exit-code', '--heads', 'origin', base], 60_000)
    if (remote.code === 2) return fail({ code: 'no-remote-branch', base })
    return gitError('git fetch', fetch)
  }
  const counts = async () => {
    const r = await git(['rev-list', '--left-right', '--count', `HEAD...refs/remotes/origin/${base}`])
    if (r.code !== 0) return null
    const [ahead, behind] = r.stdout.trim().split(/\s+/).map(Number)
    return { ahead, behind }
  }
  let c = await counts()
  if (!c) return gitError('git rev-list', { code: 1, stdout: '', stderr: 'HEAD and origin cannot be compared' })
  if (c.ahead > 0 && c.behind > 0) return fail({ code: 'diverged', base, ...c })
  if (c.behind > 0) {
    const ff = await git(['merge', '--ff-only', '--quiet', `refs/remotes/origin/${base}`])
    if (ff.code !== 0) return gitError('git merge --ff-only', ff)
    c = { ahead: 0, behind: 0 }
  }
  const ownHead = async (): Promise<boolean> => {
    const msg = await git(['log', '-1', '--format=%B', 'HEAD'])
    const files = await git(['diff-tree', '--no-commit-id', '--name-only', '-r', 'HEAD'])
    return (
      msg.code === 0 &&
      files.code === 0 &&
      msg.stdout.split(/\r?\n/).some((l) => l.trim() === COMMIT_TRAILER) &&
      files.stdout.trim() === CONFIG_PATH
    )
  }
  const reuse = c.ahead === 1 && (await ownHead())
  if (c.ahead > 1 || (c.ahead === 1 && !reuse)) return fail({ code: 'ahead', base, ...c })

  // The new text of the config.
  const current = await sys.readText(path)
  let next: string
  let repo: string
  // The language of the commit's message: the config's `plugin.github_language` (Russian without it).
  let language: 'ru' | 'en' = 'ru'
  if (before === null) {
    const found = await repoOf(sys, main)
    if ('error' in found) return fail({ code: 'no-repo', detail: found.error })
    repo = found.repo
    if (projectName(repo.split('/')[1]) === '') return fail({ code: 'project-name', detail: repo })
    next = configText(newConfig(repo, values))
    // A config of this form's own commit not pushed yet (a retry) may change; any other is the project's.
    if (current !== null && current !== next && !reuse) return fail({ code: 'exists' })
  } else {
    if (current === null) return fail({ code: 'vanished' })
    let value: Json
    try {
      value = JSON.parse(current) as Json
    } catch {
      return fail({ code: 'invalid', problems: configProblems(current) })
    }
    repo = String((value as { repo?: unknown }).repo ?? '')
    language = githubLanguageOf(value)
    next = changedText(current, changesOf(value, before, values))
  }
  const problems = configProblems(next)
  if (problems.length > 0) return fail({ code: 'invalid', problems })
  const nextBase = String((JSON.parse(next) as { base_branch?: unknown }).base_branch ?? 'master')
  const ref = await git(['check-ref-format', '--branch', nextBase])
  if (ref.code !== 0) return fail({ code: 'invalid', problems: [`base_branch: a branch name expected (git check-ref-format rejects «${nextBase}»)`] })

  // One commit with only the config.
  if (current !== next) await sys.writeText(path, next)
  const shown = await git(['cat-file', 'blob', `HEAD:${CONFIG_PATH}`])
  const committed = shown.code === 0 ? shown.stdout : null
  let commit: string | null = null
  if (committed !== next) {
    const add = await git(['add', '--', CONFIG_PATH])
    if (add.code !== 0) return gitError('git add', add)
    const message = commitMessage(language, before === null)
    // A retry amends the form's own commit not pushed yet, keeping its message: still one commit to push.
    const made = await git(['commit', '--quiet', ...(reuse ? ['--amend', '--no-edit'] : ['-m', message]), '--only', '--', CONFIG_PATH], 300_000)
    if (made.code !== 0) return gitError('git commit', made)
    const sha = await git(['rev-parse', 'HEAD'])
    commit = sha.stdout.trim()
  } else if (reuse) {
    commit = (await git(['rev-parse', 'HEAD'])).stdout.trim()
  }

  // Push exactly that commit.
  c = await counts()
  if (!c) return gitError('git rev-list', { code: 1, stdout: '', stderr: 'HEAD and origin cannot be compared' })
  let pushed = false
  if (c.ahead > 0) {
    if (c.ahead !== 1 || c.behind !== 0 || !(await ownHead())) return fail({ code: 'ahead', base, ...c })
    const push = await git(['push', '--quiet', 'origin', `HEAD:refs/heads/${base}`], 300_000)
    if (push.code !== 0) return fail({ code: 'push', detail: lastLine(push.stderr || push.stdout) || `exit ${push.code}` })
    await git(['fetch', '--quiet', 'origin', `+refs/heads/${base}:refs/remotes/origin/${base}`], 120_000)
    pushed = true
  }

  // The labels of the queue.
  const list = await sys.run('gh', ['label', 'list', '--repo', repo, '--limit', '500', '--json', 'name', '--jq', '.[].name'], {
    cwd: main,
    timeoutMs: 60_000
  })
  if (list.code !== 0) return fail({ code: 'labels', detail: lastLine(list.stderr) || `exit ${list.code}` })
  const present = new Set(list.stdout.split(/\r?\n/).map((l) => l.trim()))
  const labelsCreated: string[] = []
  for (const label of LABELS) {
    if (present.has(label.name)) continue
    const made = await sys.run('gh', ['label', 'create', label.name, '--repo', repo, '--color', label.color, '--description', label.description], {
      cwd: main,
      timeoutMs: 60_000
    })
    if (made.code !== 0) return fail({ code: 'labels', detail: `${label.name}: ${lastLine(made.stderr) || `exit ${made.code}`}` })
    labelsCreated.push(label.name)
  }
  return { ok: true, commit, pushed, labelsCreated }
}
