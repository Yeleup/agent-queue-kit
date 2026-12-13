// «Обновить правило» (task #94, screens Б and В of its picture): a project of the plugin (`plugin.queue` «plugin»)
// whose main checkout still holds the full copy of the plugin's rule in CLAUDE.md, AGENTS.md or the Boost file (its
// first line `<!-- agent-queue plugin rule v1 -->`, written by versions before 0.2.0) gets the short block in its place
// (plugin/rule.ts, SHORT_RULE; plugin/rulefile.ts) — one commit into the base branch, pushed.
//
//   planRuleUpdate(deps, project)   the files that hold the copy, the files the update writes, and the record of an
//                                   update of this computer (shown once when done, kept while its push failed)
//   runRuleUpdate(deps, project)    the update, or «Повторить» after a failed push
//
// The checks before the commit are the move's (plugin/move.ts): the main checkout on the base branch, the files of the
// rule without uncommitted changes, the base branch neither diverged from origin nor ahead of it — only behind: a
// fast-forward first, and then the files are read again: the rule may have been updated on origin from another
// computer, and then there is no commit. The commit has the trailer `Agent-Queue: rule`, and exactly it is pushed. A
// failed push leaves it unpushed, the files of the main checkout with the short block already: the record in the
// plugin's storage (key `rule:<project id>`: the stage and the SHA of the commit) keeps the refusal with «Повторить»
// on the panel, not the files. «Повторить» after it: a fetch; the SHA in the history of origin/<base> already (the
// answer of the push was lost) — done; otherwise a push of that same SHA, only when it is a fast-forward of
// origin/<base>; when origin/<base> went ahead and the SHA does not fit on it — the refusal «Базовая ветка разошлась с
// origin». Never a second commit. A record whose commit is no longer in the base branch of the main checkout (the
// owner dropped or rewrote it while reconciling the branch) is dropped: the press is a fresh update then.
import type { JsonValue } from 'orca/worker'
import { CONFIG_PATH } from './config.ts'
import type { ProjectRef, RuleAnswer, RuleError, RulePlan, RuleRecord } from './protocol.ts'
import { SHORT_RULE } from './rule.ts'
import { oldCopies, ruleEdits, ruleFiles } from './rulefile.ts'
import type { Sys } from './sys.ts'
import type { Host } from './take.ts'

/** The trailer of the commit of an update of the rule. */
export const RULE_TRAILER = 'Agent-Queue: rule'

export const ruleKey = (projectId: string): string => `rule:${projectId}`

export type RuleDeps = { sys: Sys; orca: Pick<Host, 'storage' | 'log'>; now(): number }

type Store = Pick<Host['storage'], 'get' | 'set' | 'delete'>

class RuleFailure extends Error {
  constructor(readonly error: RuleError) {
    super(error.code)
  }
}
function stop(error: RuleError): never {
  throw new RuleFailure(error)
}

const join = (main: string, rel: string): string => `${main.replace(/[\\/]+$/, '')}/${rel}`
const lastLine = (s: string): string =>
  s
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l !== '')
    .at(-1) ?? ''
const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))

/** The config of a project as the update reads it. */
type Config = { base: string; entryRule: 'files' | 'boost'; moved: boolean }

async function readConfig(sys: Sys, main: string): Promise<Config> {
  const text = await sys.readText(join(main, CONFIG_PATH))
  if (text === null) return stop({ code: 'vanished' })
  let value: Record<string, unknown>
  try {
    value = JSON.parse(text) as Record<string, unknown>
  } catch {
    return stop({ code: 'invalid', problems: [`${CONFIG_PATH}: not JSON`] })
  }
  const entry = value.entry_rule
  return {
    base: typeof value.base_branch === 'string' ? value.base_branch : 'master',
    entryRule: entry === 'boost' || (entry === undefined && (await sys.readText(join(main, 'boost.json'))) !== null) ? 'boost' : 'files',
    moved: (value.plugin as { queue?: unknown } | null | undefined)?.queue === 'plugin'
  }
}

async function texts(sys: Sys, main: string, entryRule: 'files' | 'boost'): Promise<Record<string, string | null>> {
  const out: Record<string, string | null> = {}
  for (const file of ruleFiles(entryRule)) out[file] = await sys.readText(join(main, file))
  return out
}

async function record(storage: Pick<Store, 'get'>, projectId: string): Promise<RuleRecord | null> {
  const kept = (await storage.get(ruleKey(projectId))) as RuleRecord | null
  return kept && typeof kept === 'object' && (kept.stage === 'push' || kept.stage === 'done') && typeof kept.commit === 'string' ? kept : null
}

/**
 * What «Обновить правило» will do for a project. A record of an update that was done is given once — the panel shows
 * «Правило обновлено» from it — and goes; a record of a push that failed stays until «Повторить» gets the commit through.
 */
export async function planRuleUpdate(deps: RuleDeps, project: ProjectRef): Promise<RulePlan> {
  const storage = deps.orca.storage as Store
  const kept = await record(storage, project.id).catch(() => null)
  if (kept?.stage === 'done') await storage.delete(ruleKey(project.id)).catch(() => undefined)
  const config = await readConfig(deps.sys, project.path).catch(() => null)
  if (config === null || !config.moved) {
    return { projectId: project.id, base: config?.base ?? 'master', entryRule: config?.entryRule ?? 'files', old: [], files: [], record: kept }
  }
  let old: string[] = []
  let files: string[] = []
  try {
    const now = await texts(deps.sys, project.path, config.entryRule)
    old = oldCopies(config.entryRule, now)
    if (old.length > 0) files = ruleEdits(config.entryRule, SHORT_RULE, now).map((e) => e.file)
  } catch (error) {
    // Broken markers of a block: nothing to offer; the files are the owner's to mend.
    deps.orca.log(`the rule files of ${project.name} were not read: ${reason(error)}`)
  }
  return { projectId: project.id, base: config.base, entryRule: config.entryRule, old, files, record: kept }
}

function commitMessage(files: string[]): string {
  return [
    'agent-queue: короткий блок правила очереди вместо полной копии',
    '',
    `В ${files.join(', ')} полная копия правила плагина Orca «Agent Queue» заменена коротким блоком: правило очереди Claude берёт у MCP-сервера плагина (queue.rule).`,
    '',
    RULE_TRAILER
  ].join('\n')
}

/** «Обновить правило», or «Повторить» after a failed push: see the header. */
export async function runRuleUpdate(deps: RuleDeps, project: ProjectRef): Promise<RuleAnswer> {
  const { sys } = deps
  const storage = deps.orca.storage as Store
  const main = project.path
  const git = (args: string[], timeoutMs = 120_000) => sys.run('git', args, { cwd: main, timeoutMs })
  const gitFail = (what: string, r: { code: number; stdout: string; stderr: string }): never =>
    stop({ code: 'git', detail: `${what}: ${lastLine(r.stderr || r.stdout) || `exit ${r.code}`}` })
  const save = (rec: RuleRecord) => storage.set(ruleKey(project.id), rec as unknown as JsonValue)
  const fetch = async (base: string) => {
    const f = await git(['fetch', '--quiet', 'origin', `+refs/heads/${base}:refs/remotes/origin/${base}`], 300_000)
    if (f.code === 0) return
    const remote = await git(['ls-remote', '--exit-code', '--heads', 'origin', base], 60_000)
    if (remote.code === 2) stop({ code: 'no-remote-branch', base })
    gitFail('git fetch', f)
  }
  const ancestor = async (a: string, b: string): Promise<boolean> => (await git(['merge-base', '--is-ancestor', a, b])).code === 0
  const push = async (rec: RuleRecord): Promise<void> => {
    const r = await git(['push', '--quiet', 'origin', `${rec.commit}:refs/heads/${rec.base}`], 300_000)
    if (r.code !== 0) {
      rec.error = { code: 'push', detail: lastLine(r.stderr || r.stdout) || `exit ${r.code}`, commit: rec.commit }
      await save(rec)
      stop(rec.error)
    }
  }
  const done = async (rec: RuleRecord): Promise<RuleAnswer> => {
    Object.assign(rec, { stage: 'done', error: null, at: deps.now() })
    await save(rec)
    deps.orca.log(`the rule of ${project.name} is the short block now (${rec.commit.slice(0, 12)} in ${rec.base})`)
    return { ok: true, commit: rec.commit, base: rec.base, files: rec.files }
  }
  const nothing = async (base: string): Promise<RuleAnswer> => {
    await storage.delete(ruleKey(project.id)).catch(() => undefined)
    return { ok: true, commit: null, base, files: [] }
  }

  let kept: RuleRecord | null = null
  try {
    kept = await record(storage, project.id)
    if (kept?.stage === 'push' && !(await ancestor(kept.commit, `refs/heads/${kept.base}`))) {
      // The commit of the failed push is no longer in the base branch of the main checkout (the owner dropped or
      // rewrote it): there is no unpushed commit of the update — a fresh one.
      await storage.delete(ruleKey(project.id))
      kept = null
    }

    // «Повторить» after a failed push: the same commit, never a second one.
    if (kept?.stage === 'push') {
      const rec = kept
      await fetch(rec.base)
      const origin = `refs/remotes/origin/${rec.base}`
      if (await ancestor(rec.commit, origin)) return await done(rec)
      if (await ancestor(origin, rec.commit)) {
        await push(rec)
        await fetch(rec.base)
        if (!(await ancestor(rec.commit, origin))) stop({ code: 'push', detail: `origin/${rec.base} has no ${rec.commit.slice(0, 12)} after the push`, commit: rec.commit })
        return await done(rec)
      }
      // origin/<base> went ahead: the commit does not fit on it.
      rec.error = { code: 'push-diverged', base: rec.base, commit: rec.commit }
      await save(rec)
      return stop(rec.error)
    }

    const config = await readConfig(sys, main)
    if (!config.moved) stop({ code: 'not-plugin' })
    const base = config.base
    const files = ruleFiles(config.entryRule)
    const branch = await git(['branch', '--show-current'])
    if (branch.code !== 0) gitFail('git branch', branch)
    if (branch.stdout.trim() !== base) stop({ code: 'not-on-base', branch: branch.stdout.trim(), base })
    const status = await git(['status', '--porcelain', '--untracked-files=all', '--', ...files])
    if (status.code !== 0) gitFail('git status', status)
    const dirty = status.stdout
      .split(/\r?\n/)
      .filter((l) => l.trim() !== '')
      .map((l) => l.slice(3))
    if (dirty.length > 0) stop({ code: 'dirty', files: dirty })
    await fetch(base)
    const counts = await git(['rev-list', '--left-right', '--count', `HEAD...refs/remotes/origin/${base}`])
    if (counts.code !== 0) gitFail('git rev-list', counts)
    const [ahead, behind] = counts.stdout.trim().split(/\s+/).map(Number)
    if (ahead > 0 && behind > 0) stop({ code: 'diverged', base, ahead, behind })
    if (ahead > 0) stop({ code: 'ahead', base, ahead, behind })
    if (behind > 0) {
      const ff = await git(['merge', '--ff-only', '--quiet', `refs/remotes/origin/${base}`])
      if (ff.code !== 0) gitFail('git merge --ff-only', ff)
    }

    // The files now — after the fast-forward the rule may be updated already.
    const now = await texts(sys, main, config.entryRule)
    if (oldCopies(config.entryRule, now).length === 0) return await nothing(base)
    const edits = ruleEdits(config.entryRule, SHORT_RULE, now)
    const touched = edits.map((e) => e.file)
    try {
      for (const e of edits) await sys.writeText(join(main, e.file), e.text)
      const add = await git(['add', '--', ...touched])
      if (add.code !== 0) gitFail('git add', add)
      const made = await git(['commit', '--quiet', '-m', commitMessage(touched), '--', ...touched], 300_000)
      if (made.code !== 0) gitFail('git commit', made)
    } catch (error) {
      // No commit: the files go back as HEAD has them (they had no changes of the owner).
      for (const path of touched) {
        await git(['reset', '--quiet', '--', path])
        if ((await git(['cat-file', '-e', `HEAD:${path}`])).code === 0) await git(['checkout', '--quiet', 'HEAD', '--', path])
        else await git(['clean', '--quiet', '--force', '--', path])
      }
      throw error
    }
    const head = await git(['rev-parse', 'HEAD'])
    if (head.code !== 0) gitFail('git rev-parse', head)
    const rec: RuleRecord = { stage: 'push', commit: head.stdout.trim(), base, files: touched, at: deps.now(), error: null }
    await save(rec)
    await push(rec)
    return await done(rec)
  } catch (error) {
    const failure: RuleError = error instanceof RuleFailure ? error.error : { code: 'git', detail: reason(error) }
    return { ok: false, error: failure }
  }
}
