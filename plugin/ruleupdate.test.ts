// `orca plugin test`: the commits of the rule (plugin/ruleupdate.ts) of a project of the plugin whose files still hold
// what earlier versions wrote — end to end, on real git repositories (a bare origin and its clone, the main checkout)
// with a fake Orca storage. Since 0.3.6 the plugin writes no block (task #122): what the field is offered; the old full
// copy (v1) taken out by «Убрать правило» like the short block, for Boost too; a press of «Обновить правило» or
// «Записать правило» with no commit of theirs left makes none; a commit of theirs that an earlier version left unpushed
// (its record, with or without its action) is sent by «Повторить» — or found on origin already —, never a second one;
// such a commit the owner dropped meanwhile is forgotten. Names, paths and texts are invented.
import { afterEach, assert, test } from 'orca/testing'
import { CONFIG_PATH } from './config.ts'
import { configOf } from './fixtures/github.ts'
import { fakeOrca, type FakeOrca } from './fixtures/orca.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import { KIT_BEGIN, SHORT_BLOCK, SHORT_RULE, withBoostSection } from './fixtures/rules.ts'
import type { ProjectRef, RuleAction, RuleRecord } from './protocol.ts'
import { RULE_MARK } from './rule.ts'
import { END, GUIDELINE } from './rulefile.ts'
import { RULE_TRAILER, planRule, ruleKey, runRuleCommit, type RuleDeps } from './ruleupdate.ts'

let open: Bench | undefined
afterEach(async () => {
  await open?.done()
  open = undefined
})

/** The full copy of the plugin's rule as versions before 0.2.0 wrote it (shortened), and a file with it in the block. */
const COPY = `${RULE_MARK}\n# Agent Task Queue\n\nThe full rule of the queue, as the plugin wrote it.`
const copyFile = (before: string): string => `${before}${before === '' ? '' : '\n'}${KIT_BEGIN}\n${COPY}\n${END}\n`
const CLAUDE = '# my-shop\n\nПроект магазина.\n'
const FRAME = '# my-shop\n\n<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost.\n</laravel-boost-guidelines>\n'

type World = { b: Bench; o: FakeOrca; project: ProjectRef; deps: RuleDeps }

/** A project of the plugin (or of the kit) whose main checkout holds the full copy in CLAUDE.md and AGENTS.md, unless
 *  `files` says otherwise. */
async function world(options: { files?: Record<string, string>; kind?: 'plugin' | 'kit' } = {}): Promise<World> {
  open = await bench({
    base: 'master',
    files: { [CONFIG_PATH]: configOf(options.kind ?? 'plugin'), 'CLAUDE.md': copyFile(CLAUDE), 'AGENTS.md': copyFile(''), ...(options.files ?? {}) }
  })
  const b = open
  const o = fakeOrca()
  return { b, o, project: { id: 'p1', name: 'my-shop', path: b.main }, deps: { sys: b.sys, orca: o.orca, now: () => 1_000 } }
}

/** The commits of origin/master after the start, newest first: their message and the files they touched. */
async function commits(w: World): Promise<{ sha: string; message: string; files: string[] }[]> {
  await w.b.git(w.b.main, 'fetch', '--quiet', 'origin')
  const log = (await w.b.git(w.b.main, 'log', '--format=%H', 'origin/master')).trim().split('\n')
  const out: { sha: string; message: string; files: string[] }[] = []
  for (const sha of log.slice(0, -1)) {
    const message = await w.b.git(w.b.main, 'log', '-1', '--format=%B', sha)
    const files = (await w.b.git(w.b.main, 'show', '--name-only', '--format=', sha)).trim().split('\n').filter(Boolean).sort()
    out.push({ sha, message, files })
  }
  return out
}

/** A file of origin/master now; null when it has none. */
async function originFile(w: World, path: string): Promise<string | null> {
  await w.b.git(w.b.main, 'fetch', '--quiet', 'origin')
  const listed = (await w.b.git(w.b.main, 'ls-tree', '--name-only', 'origin/master', '--', path)).trim()
  return listed === '' ? null : w.b.git(w.b.main, 'show', `origin/master:${path}`)
}
const mainFile = (w: World, path: string) => w.b.sys.readText(`${w.b.main}/${path}`)
const head = async (w: World) => (await w.b.git(w.b.main, 'rev-parse', 'HEAD')).trim()
const unpushed = async (w: World) => Number((await w.b.git(w.b.main, 'rev-list', '--count', 'origin/master..HEAD')).trim())
const record = (w: World) => (w.o.storage.get(ruleKey('p1')) as RuleRecord | undefined) ?? null
const press = (w: World, action: RuleAction) => runRuleCommit(w.deps, w.project, action)

/**
 * A commit of the rule an earlier version made and could not push: «Обновить правило» (the short block in place of the
 * copy) or «Записать правило» (the short block written), with the trailer, in the base branch of the main checkout, and
 * its record in the storage — of 0.3.0 and earlier without its action.
 */
async function leftOver(w: World, action: 'update' | 'write' | undefined): Promise<string> {
  await w.b.write(`${w.b.main}/CLAUDE.md`, `${CLAUDE}\n${SHORT_BLOCK}`)
  await w.b.write(`${w.b.main}/AGENTS.md`, SHORT_BLOCK)
  await w.b.git(w.b.main, 'add', '--', 'CLAUDE.md', 'AGENTS.md')
  await w.b.git(w.b.main, 'commit', '--quiet', '-m', `agent-queue: правило очереди\n\n${RULE_TRAILER}`)
  const commit = await head(w)
  const rec: RuleRecord = {
    ...(action ? { action } : {}),
    stage: 'push',
    commit,
    base: 'master',
    files: ['CLAUDE.md', 'AGENTS.md'],
    at: 500,
    error: { code: 'push', detail: 'unable to access origin', commit }
  }
  w.o.storage.set(ruleKey('p1'), rec)
  return commit
}

/** A commit of another computer on origin/master: `files` written, pushed. */
async function fromElsewhere(w: World, files: Record<string, string>, message = 'from another computer'): Promise<void> {
  const other = `${w.b.root}/other-${Math.random().toString(36).slice(2)}`
  await w.b.git(w.b.root, 'clone', '--quiet', w.b.origin, other)
  for (const [path, text] of Object.entries(files)) await w.b.write(`${other}/${path}`, text)
  await w.b.git(other, 'add', '-A')
  await w.b.git(other, 'commit', '--quiet', '-m', message)
  await w.b.git(other, 'push', '--quiet', 'origin', 'HEAD:master')
}

// --- the plan --------------------------------------------------------------------------------------------------------

test('the plan: where the plugin\'s rule lies — the old copy too —, nothing to write anywhere; nothing for a project of the kit', async () => {
  const w = await world()
  assert.deepEqual(await planRule(w.deps, w.project), {
    projectId: 'p1',
    base: 'master',
    entryRule: 'files',
    blocks: [
      { file: 'CLAUDE.md', kind: 'old' },
      { file: 'AGENTS.md', kind: 'old' }
    ],
    kit: false,
    broken: null,
    record: null
  })
  await open?.done()
  // The copy in CLAUDE.md, no block in AGENTS.md: only CLAUDE.md is named.
  const one = await world({ files: { 'AGENTS.md': '# Agents\n' } })
  assert.deepEqual((await planRule(one.deps, one.project)).blocks, [{ file: 'CLAUDE.md', kind: 'old' }])
  await open?.done()
  // No block of the plugin in the files: nothing — the field is not there.
  const none = await world({ files: { 'CLAUDE.md': CLAUDE, 'AGENTS.md': '# Agents\n' } })
  assert.deepEqual((await planRule(none.deps, none.project)).blocks, [])
  await open?.done()
  // A project of the kit: its rule is the kit's to lead — never offered here.
  const kit = await world({ kind: 'kit' })
  const ofKit = await planRule(kit.deps, kit.project)
  assert.deepEqual([ofKit.blocks, ofKit.kit, ofKit.broken], [[], false, null])
})

// --- «Убрать правило» of the old copy --------------------------------------------------------------------------------

test('«Убрать правило» of the old full copy: one commit with the trailer — the copy out, nothing in its place —, pushed; no field after it', async () => {
  const w = await world()
  const answer = await press(w, 'remove')
  assert.ok(answer.ok, JSON.stringify(answer))
  const made = await commits(w)
  assert.equal(made.length, 1)
  assert.deepEqual(answer, { ok: true, action: 'remove', commit: made[0].sha, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] })
  assert.deepEqual(made[0].files, ['AGENTS.md', 'CLAUDE.md'])
  assert.ok(made[0].message.split('\n').includes(RULE_TRAILER), made[0].message)
  assert.ok(!/короткий блок/.test(made[0].message), made[0].message)
  assert.equal(await originFile(w, 'CLAUDE.md'), CLAUDE)
  assert.equal(await originFile(w, 'AGENTS.md'), null)
  assert.equal((await w.b.git(w.b.main, 'status', '--porcelain')).trim(), '')
  // The plan gives the record once («Правило убрано»), and no block: no field.
  const first = await planRule(w.deps, w.project)
  assert.deepEqual([first.blocks, first.record?.action, first.record?.stage], [[], 'remove', 'done'])
  const next = await planRule(w.deps, w.project)
  assert.deepEqual([next.blocks, next.record], [[], null])
})

test('«Убрать правило» of the old copy in a Boost project: the guideline deleted, the section out of Boost\'s frame of both files', async () => {
  const framed = withBoostSection(FRAME, COPY)
  const w = await world({ files: { 'boost.json': '{}\n', [GUIDELINE]: `${COPY}\n`, 'CLAUDE.md': framed, 'AGENTS.md': framed } })
  const plan = await planRule(w.deps, w.project)
  assert.deepEqual([plan.entryRule, plan.blocks.map((b) => `${b.file}:${b.kind}`)], ['boost', [`${GUIDELINE}:old`, 'CLAUDE.md:old', 'AGENTS.md:old']])
  const answer = await press(w, 'remove')
  assert.ok(answer.ok && answer.commit !== null, JSON.stringify(answer))
  assert.deepEqual((await commits(w))[0].files, ['.ai/guidelines/agent-queue.md', 'AGENTS.md', 'CLAUDE.md'])
  assert.equal(await originFile(w, GUIDELINE), null)
  for (const file of ['CLAUDE.md', 'AGENTS.md']) assert.equal(await originFile(w, file), FRAME, file)
})

// --- «Обновить правило» and «Записать правило» of earlier versions ---------------------------------------------------

test('a press of «Обновить правило» or «Записать правило» with no commit of theirs left: no commit, the files as they were', async () => {
  for (const files of [{}, { 'CLAUDE.md': CLAUDE, 'AGENTS.md': '# Agents\n' }]) {
    const w = await world({ files })
    const before = [await mainFile(w, 'CLAUDE.md'), await mainFile(w, 'AGENTS.md')]
    for (const action of ['update', 'write'] as const) {
      assert.deepEqual(await press(w, action), { ok: true, action, commit: null, base: 'master', files: [] })
    }
    assert.deepEqual([(await commits(w)).length, await unpushed(w), record(w)], [0, 0, null])
    assert.deepEqual([await mainFile(w, 'CLAUDE.md'), await mainFile(w, 'AGENTS.md')], before)
    assert.ok(!(await mainFile(w, 'CLAUDE.md'))?.includes(SHORT_RULE))
    await open?.done()
    open = undefined
  }
  // A project of the kit: refused as before.
  const kit = await world({ kind: 'kit' })
  assert.deepEqual(await press(kit, 'update'), { ok: false, action: 'update', error: { code: 'not-plugin' } })
})

test('a commit of «Обновить правило» an earlier version left unpushed: «Повторить» sends that same commit, never a second one', async () => {
  // A record of 0.3.0 and earlier has no action: an update.
  for (const action of ['update', undefined] as const) {
    const w = await world()
    const commit = await leftOver(w, action)
    // The plan keeps the refusal from the record; the files hold the short block — the field names it, its button waits.
    const plan = await planRule(w.deps, w.project)
    assert.deepEqual([plan.record?.stage, plan.record?.commit, plan.blocks.map((b) => b.kind)], ['push', commit, ['short', 'short']])
    // Origin unreachable still: the same commit, still one.
    await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', `${w.b.root}/nowhere.git`)
    const again = await press(w, 'update')
    assert.deepEqual(!again.ok && [again.action, again.error.code], ['update', 'push'])
    // «Убрать правило» pressed meanwhile: that same commit goes on, no commit of its own.
    assert.deepEqual(await press(w, 'remove').then((a) => !a.ok && [a.action, a.error.code]), ['update', 'push'])
    assert.deepEqual([await head(w), await unpushed(w)], [commit, 1])
    // Origin reachable: that commit is pushed.
    await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', w.b.origin)
    assert.deepEqual(await press(w, 'update'), { ok: true, action: 'update', commit, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] })
    const made = await commits(w)
    assert.deepEqual([made.length, made[0].sha, await unpushed(w), record(w)?.stage], [1, commit, 0, 'done'])
    assert.equal(await originFile(w, 'AGENTS.md'), SHORT_BLOCK)
    // Done: the plan gives the record once, then the field offers «Убрать правило» for the block that commit wrote.
    const done = await planRule(w.deps, w.project)
    assert.deepEqual([done.record?.stage, done.blocks.length], ['done', 2])
    assert.deepEqual([(await planRule(w.deps, w.project)).record], [null])
    await open?.done()
    open = undefined
  }
})

test('a commit of «Записать правило» left unpushed whose push reached origin and its answer was lost: done, nothing pushed again', async () => {
  const w = await world({ files: { 'CLAUDE.md': CLAUDE, 'AGENTS.md': '# Agents\n' } })
  const commit = await leftOver(w, 'write')
  await w.b.git(w.b.main, 'push', '--quiet', w.b.origin, `${commit}:refs/heads/master`)
  assert.deepEqual(await press(w, 'write'), { ok: true, action: 'write', commit, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] })
  assert.equal((await commits(w)).length, 1)
})

test('a commit of an earlier version left unpushed, origin went ahead: «Базовая ветка разошлась с origin»; dropped by the owner — forgotten, no commit', async () => {
  const w = await world()
  const commit = await leftOver(w, 'update')
  await fromElsewhere(w, { 'README.md': '# other\n' })
  assert.deepEqual(await press(w, 'update'), { ok: false, action: 'update', error: { code: 'push-diverged', base: 'master', commit } })
  assert.deepEqual([await head(w), (await commits(w)).length], [commit, 1])
  assert.deepEqual([record(w)?.stage, record(w)?.error?.code], ['push', 'push-diverged'])
  // The owner reconciles the branch by hand, dropping the commit: the record goes, and «Обновить» makes no commit.
  await w.b.git(w.b.main, 'reset', '--quiet', '--hard', 'origin/master')
  assert.deepEqual(await press(w, 'update'), { ok: true, action: 'update', commit: null, base: 'master', files: [] })
  assert.deepEqual([(await commits(w)).length, await unpushed(w), record(w)], [1, 0, null])
  assert.equal(await mainFile(w, 'AGENTS.md'), copyFile(''))
})
