// «Обновить правило» (task #94, screens Б and В of its picture): a project of the plugin (`plugin.queue` «plugin»)
// whose main checkout still holds the full copy of the plugin's rule in CLAUDE.md, AGENTS.md or the Boost file (its
// first line `<!-- agent-queue plugin rule v1 -->`, written by versions before 0.2.0) gets the short block in its place
// (plugin/rule.ts, SHORT_RULE; plugin/rulefile.ts) — one commit into the base branch, pushed. «Убрать правило» and
// «Записать правило» (task #106, the field «Правило очереди в файлах проекта» of the form): the same commit, which takes
// the plugin's rule — the short block or the old copy — out of the files (ruleRemovals: a file left empty goes; for
// Boost the guideline goes and the section leaves Boost's frame), or writes the short block back the way the move does
// (ruleEdits). None of them touches .agent-queue/config.json or the kit's rule: files that hold the kit's rule
// (`<!-- agent-queue rule v… -->`) are refused, without a change.
//
//   planRuleUpdate(deps, project)          where the plugin's rule lies in the files (per file: the short block or the
//                                          old copy), the files that hold the copy and those the update writes, the
//                                          kit's rule or broken markers found there, and the record of a commit of
//                                          this computer (shown once when done, kept while its push failed)
//   runRuleCommit(deps, project, action)   «Обновить правило» (update), «Убрать правило» (remove), «Записать правило»
//                                          (write), or «Повторить» after a failed push; runRuleUpdate — the update
//
// The checks before the commit are the move's (plugin/move.ts): the main checkout on the base branch, the files of the
// rule without uncommitted changes, the base branch neither diverged from origin nor ahead of it — only behind: a
// fast-forward first, and then the files are read again: the rule may have been updated, removed or written on origin
// from another computer, and then there is no commit (the panel shows what the files hold now). The commit has the
// trailer `Agent-Queue: rule`, and exactly it is pushed. A failed push leaves it unpushed, the files of the main
// checkout changed already: the record in the plugin's storage (key `rule:<project id>`: the action, the stage and the
// SHA of the commit; a record without an action, of 0.3.0 and earlier, is an update) keeps the refusal with
// «Повторить» on the panel, not the files. Any press while it is kept — «Повторить» or another button — goes on with
// that commit: a fetch; the SHA in the history of origin/<base> already (the answer of the push was lost) — done;
// otherwise a push of that same SHA, only when it is a fast-forward of origin/<base>; when origin/<base> went ahead and
// the SHA does not fit on it — the refusal «Базовая ветка разошлась с origin». Never a second commit. A record whose
// commit is no longer in the base branch of the main checkout (the owner dropped or rewrote it while reconciling the
// branch) is dropped: the press is a fresh one then.
import type { JsonValue } from 'orca/worker'
import { CONFIG_PATH } from './config.ts'
import { filesText } from './i18n.ts'
import type { ProjectRef, RuleAction, RuleAnswer, RuleError, RulePlan, RuleRecord } from './protocol.ts'
import { SHORT_RULE } from './rule.ts'
import { brokenFile, kitRuleIn, oldCopies, ruleBlocks, ruleEdits, ruleFiles, ruleRemovals, type RuleChange } from './rulefile.ts'
import type { Sys } from './sys.ts'
import type { Host } from './take.ts'

/** The trailer of a commit of the rule: «Обновить правило», «Убрать правило», «Записать правило». */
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
 * The rule in the files of a project of the plugin: what «Обновить правило» will do, and where the plugin's rule lies for
 * the field «Правило очереди в файлах проекта» — nothing for a project of the kit, nor for files that hold the kit's rule
 * (`kit`) or a block with broken markers (`broken`). A record of a commit that was done is given once — the panel shows
 * «Правило обновлено», «Правило убрано» or «Правило записано» from it — and goes; a record of a push that failed stays
 * until «Повторить» gets the commit through.
 */
export async function planRuleUpdate(deps: RuleDeps, project: ProjectRef): Promise<RulePlan> {
  const storage = deps.orca.storage as Store
  const kept = await record(storage, project.id).catch(() => null)
  if (kept?.stage === 'done') await storage.delete(ruleKey(project.id)).catch(() => undefined)
  const config = await readConfig(deps.sys, project.path).catch(() => null)
  const plan: RulePlan = {
    projectId: project.id,
    base: config?.base ?? 'master',
    entryRule: config?.entryRule ?? 'files',
    old: [],
    files: [],
    blocks: [],
    kit: false,
    broken: null,
    record: kept
  }
  if (config === null || !config.moved) return plan
  try {
    const now = await texts(deps.sys, project.path, config.entryRule)
    // Broken markers of a block: nothing to offer; the files are the owner's to mend.
    plan.broken = brokenFile(config.entryRule, now)
    if (plan.broken !== null) return plan
    plan.kit = kitRuleIn(config.entryRule, now)
    plan.old = oldCopies(config.entryRule, now)
    if (plan.old.length > 0) plan.files = ruleEdits(config.entryRule, SHORT_RULE, now).map((e) => e.file)
    if (!plan.kit) plan.blocks = ruleBlocks(config.entryRule, now)
  } catch (error) {
    deps.orca.log(`the rule files of ${project.name} were not read: ${reason(error)}`)
  }
  return plan
}

/** The message of a commit of the rule: what it did, in which files, and the trailer. */
function commitMessage(action: RuleAction, files: string[]): string {
  const list = filesText('ru', files)
  const [subject, body] =
    action === 'remove'
      ? [
          `agent-queue: правило очереди убрано из ${list}`,
          `Блок правила плагина Orca «Agent Queue» убран из ${list} кнопкой «Убрать правило»: агенты, которых запускает Orca с плагином, берут правило у MCP-сервера плагина (queue.rule).`
        ]
      : action === 'write'
        ? [
            `agent-queue: правило очереди записано в ${list}`,
            `В ${list} снова короткий блок правила плагина Orca «Agent Queue» (кнопка «Записать правило»): сессия без плагина узнаёт из него, что очередь работает в Orca с плагином.`
          ]
        : [
            'agent-queue: короткий блок правила очереди вместо полной копии',
            `В ${files.join(', ')} полная копия правила плагина Orca «Agent Queue» заменена коротким блоком: правило очереди Claude берёт у MCP-сервера плагина (queue.rule).`
          ]
  return [subject, '', body, '', RULE_TRAILER].join('\n')
}

/** What the log says a commit of the rule did. */
const DID = { update: 'is the short block now', remove: 'is out of its files now', write: 'is the short block again' } as const

/** The action of a kept record: a record of 0.3.0 and earlier has none — an update. */
const actionOf = (rec: RuleRecord | null): RuleAction => rec?.action ?? 'update'

/** «Обновить правило»: runRuleCommit with `update`. */
export function runRuleUpdate(deps: RuleDeps, project: ProjectRef): Promise<RuleAnswer> {
  return runRuleCommit(deps, project, 'update')
}

/** «Обновить правило», «Убрать правило», «Записать правило», or «Повторить» after a failed push: see the header. */
export async function runRuleCommit(deps: RuleDeps, project: ProjectRef, action: RuleAction): Promise<RuleAnswer> {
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
    deps.orca.log(`the rule of ${project.name} ${DID[actionOf(rec)]} (${rec.commit.slice(0, 12)} in ${rec.base})`)
    return { ok: true, action: actionOf(rec), commit: rec.commit, base: rec.base, files: rec.files }
  }
  const nothing = async (base: string): Promise<RuleAnswer> => {
    await storage.delete(ruleKey(project.id)).catch(() => undefined)
    return { ok: true, action, commit: null, base, files: [] }
  }

  let kept: RuleRecord | null = null
  try {
    kept = await record(storage, project.id)
    if (kept?.stage === 'push' && !(await ancestor(kept.commit, `refs/heads/${kept.base}`))) {
      // The commit of the failed push is no longer in the base branch of the main checkout (the owner dropped or
      // rewrote it): there is no unpushed commit of the rule — a fresh press.
      await storage.delete(ruleKey(project.id))
      kept = null
    }

    // «Повторить» after a failed push — or any other press while its commit is left: the same commit, never a second
    // one (a new commit on top of it would wait for it anyway: the base branch is ahead of origin).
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

    // The files now — after the fast-forward the rule may be updated, removed or written already, or be the kit's.
    const now = await texts(sys, main, config.entryRule)
    const broken = brokenFile(config.entryRule, now)
    if (broken !== null) stop({ code: 'broken', ...broken })
    let edits: RuleChange[]
    if (action === 'update') {
      if (oldCopies(config.entryRule, now).length === 0) return await nothing(base)
      edits = ruleEdits(config.entryRule, SHORT_RULE, now)
    } else {
      // The kit's rule is the kit's: neither removed nor written over.
      if (kitRuleIn(config.entryRule, now)) stop({ code: 'kit-rule' })
      const blocks = ruleBlocks(config.entryRule, now)
      if (action === 'remove' ? blocks.length === 0 : blocks.length > 0) return await nothing(base)
      edits = action === 'remove' ? ruleRemovals(config.entryRule, now) : ruleEdits(config.entryRule, SHORT_RULE, now)
    }
    const touched = edits.map((e) => e.file)
    try {
      for (const e of edits) {
        // A file left with nothing goes; it is tracked (the files had no uncommitted changes, untracked ones included).
        if (e.text === null) {
          const rm = await git(['rm', '--quiet', '--', e.file])
          if (rm.code !== 0) gitFail('git rm', rm)
        } else await sys.writeText(join(main, e.file), e.text)
      }
      const written = edits.filter((e) => e.text !== null).map((e) => e.file)
      if (written.length > 0) {
        const add = await git(['add', '--', ...written])
        if (add.code !== 0) gitFail('git add', add)
      }
      const made = await git(['commit', '--quiet', '-m', commitMessage(action, touched), '--', ...touched], 300_000)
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
    const rec: RuleRecord = { action, stage: 'push', commit: head.stdout.trim(), base, files: touched, at: deps.now(), error: null }
    await save(rec)
    await push(rec)
    return await done(rec)
  } catch (error) {
    const failure: RuleError = error instanceof RuleFailure ? error.error : { code: 'git', detail: reason(error) }
    return { ok: false, action: kept?.stage === 'push' ? actionOf(kept) : action, error: failure }
  }
}
