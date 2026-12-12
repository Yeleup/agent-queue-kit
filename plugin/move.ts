// «Перевести на плагин» (task 8 of the set, the panel of a project of the kit): a project the bash kit leads moves to the
// plugin. The mark of the move is `plugin.queue` «plugin» in the config that the move commits into the base branch: a
// project without it is «Проект на ките»; an automation switched off is no move by itself. The kit (agent-queue claim
// and has-work, from the version that reads it) reads the config of origin/<base> after a fetch and takes nothing of a
// project with the mark, on every computer; the plugin takes its tasks once every step below is done.
//
//   planMove(deps, project)            what the move will do: the kit's automation, the rule, the worktree setup, an
//                                      open MVP that holds it, a move of this computer left unfinished
//   runMove(deps, project, choice)     the move, step by step; again after a failure, only what is left
//   moveHolds(storage, projectId, now) whether a move of this computer holds the taking of new tasks of the project
//
// The steps, in order, and nothing after the first that fails:
//   1. the kit's automation of the project on this computer (`automation.name` of the config, by default «<project>:
//      очередь агентов») switched off — `automation.update`; Orca asks the person first (the plugin did not create it):
//      declined, or not asked, the move stops;
//   2. one commit into the base branch of the main checkout, with the trailer `Agent-Queue: move`: the mark in the
//      config; the kit's rule — taken out of CLAUDE.md and AGENTS.md (entry_rule files: its block; boost: the guideline
//      .ai/guidelines/agent-queue.md and its section in Boost's frame of both files) when the plugin's MCP server is
//      proved here: it runs on this computer, a Claude of this project has connected to it on this computer
//      (plugin/fallback.ts records it), and the workflow `plugin` of the tag v<version> of this plugin is green on
//      Linux, macOS and Windows (the tests of the rule through the server, task 7); otherwise the plugin's file rule
//      takes its place (plugin/rule.ts, `file`: no claim by bash at «сразу»); the kit's worktree setup
//      (`worktree_setup.run`, `<main>` → "$ORCA_ROOT_PATH") into `scripts.setup` of orca.yaml, with
//      `setupAgentStartupPolicy: wait-for-setup` when orca.yaml does not say otherwise, so that the agent of a task
//      starts in a prepared workspace, as with the kit; another setup already there — only after the owner's choice;
//   3. a push of exactly that commit to origin/<base>.
// The main checkout must be on the base branch and not diverged from origin (behind only: a fast-forward first), the
// files the move writes without uncommitted changes, and the project without an open MVP (agent:mvp): its autopilot is
// the kit's. A move again after a failure checks every step — the automation, the mark on origin/<base>, its own commit
// not pushed yet — and does what is missing without a second commit. While a move of this computer is unfinished, and
// MOVE_GRACE_MS after its push — or after the push of a move by another computer (the time of the commit of the move on
// origin/<base>, movedLately) —, the plugin takes no new task of the project: a claim of the kit that read the config
// right before the push has labelled its task by then, so that task keeps one executor.
import type { JsonValue } from 'orca/worker'
import { CONFIG_PATH, changedText, configProblems, type Json } from './config.ts'
import { ghState, orcaSetup } from './project.ts'
import type { MoveAnswer, MoveError, MovePlan, MoveRecord, MoveRule, MoveSetup, MoveStage, ProjectRef } from './protocol.ts'
import { samePath, type Project } from './projectdir.ts'
import { KIT_REPO, ruleText } from './rule.ts'
import { FILES, GUIDELINE, ruleEdits } from './rulefile.ts'
import { STATUS_KEY, type McpStatus } from './status.ts'
import type { Sys } from './sys.ts'
import type { Host } from './take.ts'

/** The trailer of the commit of a move: the only commit of its own a move again pushes. */
export const MOVE_TRAILER = 'Agent-Queue: move'
/** How long after the push of a move the plugin takes no new task of the project. */
export const MOVE_GRACE_MS = 2 * 60_000
/** The jobs of the workflow `plugin` (.github/workflows/plugin.yml) that prove a version on the three systems. */
export const CHECK_RUNS = ['plugin (ubuntu-latest)', 'plugin (macos-latest)', 'plugin (windows-latest)'] as const
export const ORCA_YAML = 'orca.yaml'
const LABEL_MVP = 'agent:mvp'
const POLICY = 'setupAgentStartupPolicy'

export const moveKey = (projectId: string): string => `move:${projectId}`

export type MoveDeps = {
  sys: Sys
  orca: Host
  now(): number
  /** The version of this plugin (orca-plugin.json): its tag v<version> must be green. */
  version: string
}

type Store = Pick<Host['storage'], 'get' | 'set'>

class MoveFailure extends Error {
  constructor(readonly error: MoveError) {
    super(error.code)
  }
}
function stop(error: MoveError): never {
  throw new MoveFailure(error)
}

const join = (main: string, rel: string): string => `${main.replace(/[\\/]+$/, '')}/${rel}`
const lastLine = (s: string): string =>
  s
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l !== '')
    .at(-1) ?? ''
const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))

// --- the project of the kit ------------------------------------------------------------------------------------------

/** The config of a project as the move reads it. */
type Kit = {
  text: string
  value: Record<string, Json>
  repo: string
  base: string
  automation: string
  entryRule: 'files' | 'boost'
  /** The kit's worktree setup, `<main>` replaced for Orca's setup; null when the kit has none. */
  setup: string | null
  moved: boolean
}

async function readKit(sys: Sys, main: string): Promise<Kit> {
  const text = await sys.readText(join(main, CONFIG_PATH))
  if (text === null) return stop({ code: 'vanished' })
  const problems = configProblems(text)
  if (problems.length > 0) return stop({ code: 'invalid', problems })
  const value = JSON.parse(text) as Record<string, Json>
  const project = String(value.project ?? '')
  const automation = (value.automation as { name?: unknown } | undefined)?.name
  const run = (value.worktree_setup as { run?: unknown } | null | undefined)?.run
  const entry = value.entry_rule
  return {
    text,
    value,
    repo: String(value.repo),
    base: typeof value.base_branch === 'string' ? value.base_branch : 'master',
    automation: typeof automation === 'string' && automation !== '' ? automation : `${project}: очередь агентов`,
    entryRule: entry === 'boost' || (entry === undefined && (await sys.readText(join(main, 'boost.json'))) !== null) ? 'boost' : 'files',
    // The kit runs it with `<main>` as the quoted path of the main checkout; Orca's setup has it in ORCA_ROOT_PATH.
    setup: typeof run === 'string' && run.trim() !== '' ? run.replace(/<main>/g, '"$ORCA_ROOT_PATH"') : null,
    moved: (value.plugin as { queue?: unknown } | undefined)?.queue === 'plugin'
  }
}

/** The project as the rule of the plugin names it (plugin/rule.ts). */
const ruleProject = (main: string, kit: Kit): Project => ({
  main,
  repo: kit.repo,
  baseBranch: kit.base,
  testsFull: String((kit.value.tests as { full?: unknown } | undefined)?.full ?? ''),
  dataRule:
    typeof kit.value.data_rule === 'string' && kit.value.data_rule.trim() !== ''
      ? kit.value.data_rule.trim()
      : 'The issue never contains data of the project: names, phone numbers, message texts, ids of real customers, tokens or keys.',
  entryRule: kit.entryRule,
  pluginQueue: true
})

// --- the worktree setup ----------------------------------------------------------------------------------------------

/** What the move does with the kit's setup, by orca.yaml now. */
export function setupPlan(kit: string | null, orcaYaml: string | null): MoveSetup {
  if (kit === null) return { kind: 'none' }
  const orca = orcaYaml === null ? null : orcaSetup(orcaYaml)
  if (orca === null) return { kind: 'add', command: kit }
  if (orca.trim() === kit.trim()) return { kind: 'same', command: kit }
  return { kind: 'conflict', kit, orca }
}

const indentOf = (line: string): number => /^ */.exec(line)?.[0].length ?? 0

/**
 * orca.yaml with `scripts.setup` set to the command (a block `|`, the rest of the file kept) and
 * `setupAgentStartupPolicy: wait-for-setup` added when the file has no such key. A `scripts` that is not a block of
 * keys (a flow mapping, say) is not guessed: an error.
 */
export function withOrcaSetup(text: string | null, command: string, policy: boolean): string {
  const body = command
    .replace(/\r\n/g, '\n')
    .replace(/\s+$/, '')
    .split('\n')
  const entry = (indent: number) => [`${' '.repeat(indent)}setup: |`, ...body.map((l) => (l.trim() === '' ? '' : `${' '.repeat(indent + 2)}${l}`))]
  let lines = text === null || text.trim() === '' ? [] : text.replace(/\r\n/g, '\n').replace(/\n+$/, '').split('\n')
  const scripts = lines.findIndex((l) => /^scripts:/.test(l))
  if (scripts >= 0 && !/^scripts:\s*(#.*)?$/.test(lines[scripts])) {
    throw new Error(`${ORCA_YAML}: «${lines[scripts].trim()}» — scripts is not a block of keys; set its setup by hand`)
  }
  if (scripts < 0) {
    lines = [...lines, ...(lines.length > 0 ? [''] : []), 'scripts:', ...entry(2)]
  } else {
    let end = lines.length
    let child = -1
    let setup = -1
    for (let i = scripts + 1; i < lines.length; i++) {
      const l = lines[i]
      if (l.trim() === '' || /^\s*#/.test(l)) continue
      if (indentOf(l) === 0) {
        end = i
        break
      }
      if (child < 0) child = indentOf(l)
      if (indentOf(l) === child && /^\s+setup:/.test(l)) setup = i
    }
    const indent = child < 0 ? 2 : child
    if (setup < 0) {
      lines = [...lines.slice(0, scripts + 1), ...entry(indent), ...lines.slice(scripts + 1)]
    } else {
      // The old entry: its line and every line under it indented deeper (blank lines inside it too).
      let last = setup
      for (let i = setup + 1; i < end; i++) {
        const l = lines[i]
        if (l.trim() === '') continue
        if (indentOf(l) <= indent) break
        last = i
      }
      lines = [...lines.slice(0, setup), ...entry(indent), ...lines.slice(last + 1)]
    }
  }
  if (policy && !lines.some((l) => new RegExp(`^${POLICY}:`).test(l))) lines = [...lines, `${POLICY}: wait-for-setup`]
  const out = `${lines.join('\n')}\n`
  if ((orcaSetup(out) ?? '').trim() !== body.join('\n').trim()) throw new Error(`${ORCA_YAML}: the setup written does not read back as the kit's command; set it by hand`)
  return out
}

// --- the rule --------------------------------------------------------------------------------------------------------

/** Whether the workflow `plugin` of the tag v<version> is green on the three systems; why not, when it is not. */
export async function versionChecked(sys: Sys, cwd: string, version: string): Promise<{ ok: true } | { ok: false; detail: string }> {
  const r = await sys.run(
    'gh',
    ['api', `repos/${KIT_REPO}/commits/v${version}/check-runs?per_page=100`, '--jq', '.check_runs[] | [.name, .status, (.conclusion // ""), (.started_at // "")] | @tsv'],
    { cwd, timeoutMs: 60_000 }
  )
  if (r.code !== 0) {
    if (/HTTP 404|HTTP 422|No commit found/i.test(r.stderr)) return { ok: false, detail: `нет тега v${version}` }
    return { ok: false, detail: `gh api: ${lastLine(r.stderr || r.stdout) || `exit ${r.code}`}` }
  }
  const runs = r.stdout
    .split(/\r?\n/)
    .filter((l) => l.trim() !== '')
    .map((l) => {
      const [name, status, conclusion, started] = l.split('\t')
      return { name, status, conclusion, started }
    })
  const missing: string[] = []
  for (const name of CHECK_RUNS) {
    const newest = runs.filter((x) => x.name === name).sort((a, b) => b.started.localeCompare(a.started))[0]
    if (!newest || newest.status !== 'completed' || newest.conclusion !== 'success') missing.push(name)
  }
  return missing.length === 0 ? { ok: true } : { ok: false, detail: `v${version}: не зелёные ${missing.join(', ')}` }
}

/** Whether a Claude of the project, launched by Orca on this computer, has connected to the server (plugin/fallback.ts
 *  records it in the state of the server). */
export function connectedHere(status: McpStatus | null, main: string): boolean {
  return (status?.connected ?? []).some((c) => samePath(c.project) === samePath(main))
}

/** Whether the kit's rule goes, or the plugin's file rule takes its place, and why. */
export async function rulePlan(deps: MoveDeps, main: string): Promise<MoveRule> {
  const why: ('server' | 'connect' | 'checks')[] = []
  const status = (await deps.orca.storage.get(STATUS_KEY).catch(() => null)) as McpStatus | null
  if (status?.server?.state !== 'running') why.push('server')
  if (!connectedHere(status, main)) why.push('connect')
  const checked = await versionChecked(deps.sys, main, deps.version)
  if (!checked.ok) why.push('checks')
  return why.length === 0 ? { kind: 'remove' } : { kind: 'file', why, detail: checked.ok ? null : checked.detail }
}

// --- reading the state -----------------------------------------------------------------------------------------------

type Automation = { id: string; name: string; projectId: string | null; enabled: boolean }

/** The kit's automations of the project on this computer: by name, of this project or of none. */
async function automations(orca: Host, project: ProjectRef, name: string): Promise<Automation[]> {
  const { automations: all } = await orca.host.call('automation.list', {})
  return all.filter((a) => a.name === name && (a.projectId === null || a.projectId === project.id))
}

/** The open issues of an MVP (agent:mvp): the move waits for them (the autopilot is the kit's). */
async function openMvps(sys: Sys, main: string, repo: string): Promise<number[]> {
  const r = await sys.run('gh', ['issue', 'list', '--repo', repo, '--label', LABEL_MVP, '--state', 'open', '--limit', '100', '--json', 'number', '--jq', '.[].number'], {
    cwd: main,
    timeoutMs: 60_000
  })
  if (r.code !== 0) return stop({ code: 'git', detail: `gh issue list: ${lastLine(r.stderr || r.stdout) || `exit ${r.code}`}` })
  return r.stdout
    .split(/\r?\n/)
    .map((l) => Number(l.trim()))
    .filter((n) => Number.isInteger(n) && n > 0)
}

/** Whether the config of origin/<base> says plugin.queue «plugin»; `fetch` — after a fetch of the base branch. */
async function originMoved(sys: Sys, main: string, base: string, fetch: boolean): Promise<boolean> {
  if (fetch) {
    const f = await sys.run('git', ['fetch', '--quiet', 'origin', `+refs/heads/${base}:refs/remotes/origin/${base}`], { cwd: main, timeoutMs: 300_000 })
    if (f.code !== 0) {
      const remote = await sys.run('git', ['ls-remote', '--exit-code', '--heads', 'origin', base], { cwd: main, timeoutMs: 60_000 })
      if (remote.code === 2) return stop({ code: 'no-remote-branch', base })
      return stop({ code: 'git', detail: `git fetch: ${lastLine(f.stderr || f.stdout) || `exit ${f.code}`}` })
    }
  }
  const shown = await sys.run('git', ['show', `refs/remotes/origin/${base}:${CONFIG_PATH}`], { cwd: main, timeoutMs: 30_000 })
  if (shown.code !== 0) return false
  try {
    return (JSON.parse(shown.stdout) as { plugin?: { queue?: unknown } }).plugin?.queue === 'plugin'
  } catch {
    return false
  }
}

async function record(storage: Store, projectId: string): Promise<MoveRecord | null> {
  const kept = (await storage.get(moveKey(projectId))) as MoveRecord | null
  return kept && typeof kept === 'object' && typeof kept.stage === 'string' ? kept : null
}

/** Whether a move of this computer holds the taking of new tasks: unfinished, or pushed less than MOVE_GRACE_MS ago. */
export async function moveHolds(storage: Store, projectId: string, now: number): Promise<boolean> {
  const kept = await record(storage, projectId).catch(() => null)
  if (kept === null) return false
  if (kept.stage !== 'done') return true
  return kept.pushedAt !== null && now - kept.pushedAt < MOVE_GRACE_MS
}

/** Whether the last change of the config on origin/<base> is a move (its trailer) pushed less than MOVE_GRACE_MS ago
 *  — by any computer: the plugin waits that long before it takes a new task (a claim of the kit that read the config
 *  right before the push has labelled its task by then). A log git cannot give holds nothing. */
export async function movedLately(sys: Sys, main: string, base: string, now: number): Promise<boolean> {
  const r = await sys.run('git', ['log', '-1', '--format=%ct%n%B', `origin/${base}`, '--', CONFIG_PATH], { cwd: main, timeoutMs: 30_000 })
  if (r.code !== 0) return false
  const [first, ...rest] = r.stdout.split(/\r?\n/)
  if (!rest.some((l) => l.trim() === MOVE_TRAILER)) return false
  const at = Number(first.trim()) * 1000
  return Number.isFinite(at) && Math.abs(now - at) < MOVE_GRACE_MS
}

/** What «Перевести на плагин» will do for the project. */
export async function planMove(deps: MoveDeps, project: ProjectRef): Promise<MovePlan> {
  const main = project.path
  const kept = await record(deps.orca.storage, project.id)
  let kit: Kit
  try {
    kit = await readKit(deps.sys, main)
  } catch (error) {
    const blocked = error instanceof MoveFailure ? error.error : ({ code: 'git', detail: reason(error) } as MoveError)
    return {
      projectId: project.id,
      moved: false,
      blocked,
      automation: { name: '', found: false, enabled: false },
      entryRule: 'files',
      rule: { kind: 'file', why: [], detail: null },
      setup: { kind: 'none' },
      record: kept,
      pending: kept !== null && kept.stage !== 'done'
    }
  }
  const [orcaYaml, autos, moved] = await Promise.all([
    deps.sys.readText(join(main, ORCA_YAML)),
    automations(deps.orca, project, kit.automation).catch(() => [] as Automation[]),
    originMoved(deps.sys, main, kit.base, true).catch(() => false)
  ])
  let blocked: MoveError | null = null
  const gh = await ghState(deps.sys, main)
  if (!gh.ok) blocked = { code: gh.problem === 'missing' ? 'gh-missing' : 'gh-auth', detail: gh.detail }
  else if (!moved && !kit.moved) {
    try {
      const mvps = await openMvps(deps.sys, main, kit.repo)
      if (mvps.length > 0) blocked = { code: 'mvp', issues: mvps }
    } catch (error) {
      blocked = error instanceof MoveFailure ? error.error : { code: 'git', detail: reason(error) }
    }
  }
  const enabled = autos.some((a) => a.enabled)
  return {
    projectId: project.id,
    moved,
    blocked,
    automation: { name: kit.automation, found: autos.length > 0, enabled },
    entryRule: kit.entryRule,
    rule: await rulePlan(deps, main),
    setup: setupPlan(kit.setup, orcaYaml),
    record: kept,
    // Left to do here: a move that stopped, the kit's automation still on in a moved project, the mark not pushed.
    pending: (kept !== null && kept.stage !== 'done') || ((moved || kit.moved) && enabled) || (kit.moved && !moved)
  }
}

// --- the move --------------------------------------------------------------------------------------------------------

/** The paths of a move that did not commit, back as HEAD has them: a file of HEAD checked out again, a new one removed. */
async function restore(git: (args: string[]) => Promise<{ code: number }>, paths: string[]): Promise<void> {
  for (const path of paths) {
    await git(['reset', '--quiet', '--', path])
    if ((await git(['cat-file', '-e', `HEAD:${path}`])).code === 0) await git(['checkout', '--quiet', 'HEAD', '--', path])
    else await git(['clean', '--quiet', '--force', '--', path])
  }
}

function commitMessage(rule: MoveRule['kind'], setup: string): string {
  const parts = [
    'agent-queue: проект переведён на плагин Orca «Agent Queue»',
    '',
    'В .agent-queue/config.json признак plugin.queue: plugin — задачи проекта берёт плагин, bash-кит их больше не берёт.',
    rule === 'remove'
      ? 'Правило кита убрано из CLAUDE.md и AGENTS.md: правило очереди даёт MCP-сервер плагина.'
      : 'На месте правила кита — файловое правило плагина.',
    ...(setup === '' ? [] : [setup]),
    '',
    MOVE_TRAILER
  ]
  return parts.join('\n')
}

/**
 * «Перевести на плагин»: the steps of the header, each one checked first, so that a move again after a failure does
 * only what is left. `choice` — the owner's answer when orca.yaml has another setup than the kit's.
 */
export async function runMove(deps: MoveDeps, project: ProjectRef, choice: 'orca' | 'kit' | null): Promise<MoveAnswer> {
  const { sys, orca } = deps
  const main = project.path
  const now = deps.now()
  const rec: MoveRecord = (await record(orca.storage, project.id)) ?? { startedAt: now, stage: 'automation', commit: null, pushedAt: null, error: null }
  if (rec.stage === 'done') Object.assign(rec, { startedAt: now, stage: 'automation' as MoveStage, commit: null, error: null })
  const save = () => orca.storage.set(moveKey(project.id), rec as unknown as JsonValue)
  const git = (args: string[], timeoutMs = 120_000) => sys.run('git', args, { cwd: main, timeoutMs })
  const gitFail = (what: string, r: { code: number; stdout: string; stderr: string }): never =>
    stop({ code: 'git', detail: `${what}: ${lastLine(r.stderr || r.stdout) || `exit ${r.code}`}` })
  let automation: 'disabled' | 'off' | 'missing' = 'missing'
  let rule: MoveRule['kind'] | 'kept' = 'kept'
  let setupDone: Extract<MoveAnswer, { ok: true }>['setup'] = 'none'
  let pushed = false
  try {
    await save()
    const gh = await ghState(sys, main)
    if (!gh.ok) stop({ code: gh.problem === 'missing' ? 'gh-missing' : 'gh-auth', detail: gh.detail })
    const kit = await readKit(sys, main)
    const moved = await originMoved(sys, main, kit.base, true)
    const orcaYaml = await sys.readText(join(main, ORCA_YAML))
    const setup = setupPlan(kit.setup, orcaYaml)
    if (!moved && !kit.moved) {
      const mvps = await openMvps(sys, main, kit.repo)
      if (mvps.length > 0) stop({ code: 'mvp', issues: mvps })
      if (setup.kind === 'conflict' && choice === null) stop({ code: 'setup-choice' })
    }

    // 1. The kit's automation of this computer, off.
    rec.stage = 'automation'
    await save()
    const autos = await automations(orca, project, kit.automation)
    automation = autos.length === 0 ? 'missing' : 'off'
    for (const a of autos.filter((x) => x.enabled)) {
      let answer: { updated: boolean; reason?: string }
      try {
        answer = await orca.host.call('automation.update', { automationId: a.id, enabled: false })
      } catch (error) {
        return stop({ code: 'automation', reason: `${(error as { code?: string }).code ?? 'error'}: ${reason(error)}` })
      }
      if (!answer.updated) stop({ code: 'automation', reason: answer.reason ?? 'not-updated' })
      automation = 'disabled'
    }

    // 2. The commit of the move, unless origin/<base> has the mark already (this computer's push, or another's).
    rec.stage = 'commit'
    await save()
    if (!moved) {
      const base = kit.base
      const branch = await git(['branch', '--show-current'])
      if (branch.code !== 0) gitFail('git branch', branch)
      if (branch.stdout.trim() !== base) stop({ code: 'not-on-base', branch: branch.stdout.trim(), base })
      const counts = async () => {
        const r = await git(['rev-list', '--left-right', '--count', `HEAD...refs/remotes/origin/${base}`])
        if (r.code !== 0) return gitFail('git rev-list', r)
        const [ahead, behind] = r.stdout.trim().split(/\s+/).map(Number)
        return { ahead, behind }
      }
      const ownHead = async (): Promise<boolean> => {
        const msg = await git(['log', '-1', '--format=%B', 'HEAD'])
        return msg.code === 0 && msg.stdout.split(/\r?\n/).some((l) => l.trim() === MOVE_TRAILER)
      }
      let c = await counts()
      if (c.ahead > 0 && c.behind > 0) stop({ code: 'diverged', base, ...c })
      if (c.behind > 0) {
        const ff = await git(['merge', '--ff-only', '--quiet', `refs/remotes/origin/${base}`])
        if (ff.code !== 0) gitFail('git merge --ff-only', ff)
        c = { ahead: 0, behind: 0 }
      }
      const reuse = c.ahead === 1 && (await ownHead())
      if (c.ahead > 1 || (c.ahead === 1 && !reuse)) stop({ code: 'ahead', base, ...c })
      if (!reuse) {
        // What the move writes: the config, the rule files, orca.yaml — none of them with changes of the owner.
        const ruleFiles = kit.entryRule === 'boost' ? [GUIDELINE, ...FILES] : [...FILES]
        const paths = [CONFIG_PATH, ...ruleFiles, ORCA_YAML]
        const status = await git(['status', '--porcelain', '--untracked-files=all', '--', ...paths])
        if (status.code !== 0) gitFail('git status', status)
        const dirty = status.stdout
          .split(/\r?\n/)
          .filter((l) => l.trim() !== '')
          .map((l) => l.slice(3))
        if (dirty.length > 0) stop({ code: 'dirty', files: dirty })
        const texts: Record<string, string | null> = {}
        for (const f of ruleFiles) texts[f] = await sys.readText(join(main, f))
        const plan = await rulePlan(deps, main)
        rule = plan.kind
        const edits = ruleEdits(kit.entryRule, plan.kind, ruleText(ruleProject(main, kit), 'file'), texts)
        let setupLine = ''
        let nextYaml: string | null = null
        const take = setup.kind === 'add' || setup.kind === 'same' || (setup.kind === 'conflict' && choice === 'kit')
        if (kit.setup !== null && take) {
          try {
            nextYaml = withOrcaSetup(orcaYaml, kit.setup, true)
          } catch (error) {
            stop({ code: 'orca-yaml', detail: reason(error) })
          }
          if (nextYaml === orcaYaml) nextYaml = null
          setupDone = setup.kind === 'conflict' ? 'kit' : setup.kind
          if (setup.kind !== 'same') setupLine = 'Команда подготовки worktree кита (worktree_setup.run) — теперь скрипт setup в orca.yaml.'
        } else {
          setupDone = setup.kind === 'conflict' ? 'orca' : setup.kind
        }
        const config = changedText(kit.text, [[['plugin', 'queue'], 'plugin']])
        if (configProblems(config).length > 0) stop({ code: 'invalid', problems: configProblems(config) })
        const written = [CONFIG_PATH, ...edits.filter((e) => e.text !== null).map((e) => e.file), ...(nextYaml !== null ? [ORCA_YAML] : [])]
        const touched = [...written, ...edits.filter((e) => e.text === null).map((e) => e.file)]
        try {
          await sys.writeText(join(main, CONFIG_PATH), config)
          for (const e of edits) {
            if (e.text === null) {
              const rm = await git(['rm', '--quiet', '--force', '--', e.file])
              if (rm.code !== 0) gitFail(`git rm ${e.file}`, rm)
            } else await sys.writeText(join(main, e.file), e.text)
          }
          if (nextYaml !== null) await sys.writeText(join(main, ORCA_YAML), nextYaml)
          // The files removed are staged by git rm; the others are added: then only these paths are committed.
          const add = await git(['add', '--', ...written])
          if (add.code !== 0) gitFail('git add', add)
          const made = await git(['commit', '--quiet', '-m', commitMessage(plan.kind, setupLine), '--', ...touched], 300_000)
          if (made.code !== 0) gitFail('git commit', made)
        } catch (error) {
          // No commit: the files go back as they were (they had no changes of the owner), so a move again finds them clean.
          await restore(git, touched)
          throw error
        }
      } else {
        setupDone = setup.kind === 'conflict' ? (choice ?? 'orca') : setup.kind
      }
      rec.commit = (await git(['rev-parse', 'HEAD'])).stdout.trim()
      rec.stage = 'push'
      await save()

      // 3. The push of exactly that commit.
      c = await counts()
      if (c.ahead !== 1 || c.behind !== 0 || !(await ownHead())) stop({ code: 'ahead', base, ...c })
      const push = await git(['push', '--quiet', 'origin', `HEAD:refs/heads/${base}`], 300_000)
      if (push.code !== 0) stop({ code: 'push', detail: lastLine(push.stderr || push.stdout) || `exit ${push.code}` })
      pushed = true
      rec.pushedAt = deps.now()
      if (!(await originMoved(sys, main, base, true))) stop({ code: 'push', detail: `origin/${base} has no plugin.queue «plugin» after the push` })
    } else {
      setupDone = 'none'
      // Another computer (or an earlier push of this one) moved it: the main checkout follows when it can.
      const ff = await git(['merge', '--ff-only', '--quiet', `refs/remotes/origin/${kit.base}`])
      if (ff.code !== 0) orca.log(`the main checkout of ${project.name} was not brought up to origin/${kit.base}: ${lastLine(ff.stderr)}`)
    }
    rec.stage = 'done'
    rec.error = null
    await save()
    orca.log(`${project.name} moved to the plugin${rec.commit ? ` (${rec.commit.slice(0, 12)})` : ''}`)
    return { ok: true, commit: rec.commit, pushed, automation, rule, setup: setupDone }
  } catch (error) {
    const failure: MoveError = error instanceof MoveFailure ? error.error : { code: 'git', detail: reason(error) }
    rec.error = failure
    await save().catch(() => undefined)
    return { ok: false, error: failure, stage: rec.stage }
  }
}
