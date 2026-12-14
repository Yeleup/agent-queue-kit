// `orca plugin test`: «Убрать правило» and «Записать правило» of the field «Правило очереди в файлах проекта» (task
// #106, plugin/ruleupdate.ts) end to end — on real git repositories (a bare origin and its clone, the main checkout of a
// project of the plugin) with a fake Orca storage: what the field is offered; one commit with the trailer
// `Agent-Queue: rule` pushed into the base branch — the plugin's block out of CLAUDE.md and AGENTS.md (a file with
// nothing else deleted, the rest of a file as it was), for Boost the guideline deleted and the section out of Boost's
// frame; the short block written back as the move writes it; the file only with the block, the old full copy (v1), the
// block in one file only, no files; .agent-queue/config.json never touched; each refusal without a change (the kit's
// rule after a fast-forward among them); a failed push leaving its one commit, which «Повторить» sends, never a second
// one. Names, paths and texts are invented.
import { afterEach, assert, test } from 'orca/testing'
import { CONFIG_PATH } from './config.ts'
import { configOf } from './fixtures/github.ts'
import { fakeOrca, type FakeOrca } from './fixtures/orca.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import { KIT_BLOCK } from './fixtures/world.ts'
import type { ProjectRef, RuleAction, RuleRecord } from './protocol.ts'
import { RULE_MARK, SHORT_RULE } from './rule.ts'
import { BEGIN, END, GUIDELINE, KIT_BEGIN, boostSection, withBoostSection } from './rulefile.ts'
import { RULE_TRAILER, planRuleUpdate, ruleKey, runRuleCommit, runRuleUpdate, type RuleDeps } from './ruleupdate.ts'

let open: Bench | undefined
afterEach(async () => {
  await open?.done()
  open = undefined
})

const SHORT_BLOCK = `${BEGIN}\n${SHORT_RULE}\n${END}\n`
const CLAUDE = '# my-shop\n\nПроект магазина.\n'
/** The full copy of the plugin's rule (v1, shortened) under the kit's begin marker, as versions before 0.2.0 wrote it. */
const COPY = `${KIT_BEGIN}\n${RULE_MARK}\n# Agent Task Queue\n\nThe full rule of the queue, as the plugin wrote it.\n${END}\n`
const FRAME = '<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost.\n</laravel-boost-guidelines>\n'

type World = { b: Bench; o: FakeOrca; project: ProjectRef; deps: RuleDeps; config: string }

/** A project of the plugin whose main checkout holds `files` (by default the short block after the text of CLAUDE.md
 *  and alone in AGENTS.md, as the move writes it); null leaves a file out. */
async function world(options: { files?: Record<string, string | null>; config?: string } = {}): Promise<World> {
  const config = options.config ?? configOf('plugin')
  const wanted: Record<string, string | null> = { 'CLAUDE.md': `${CLAUDE}\n${SHORT_BLOCK}`, 'AGENTS.md': SHORT_BLOCK, ...(options.files ?? {}) }
  const files: Record<string, string> = { [CONFIG_PATH]: config }
  for (const [path, text] of Object.entries(wanted)) if (text !== null) files[path] = text
  open = await bench({ base: 'master', files })
  const b = open
  const o = fakeOrca()
  return { b, o, project: { id: 'p1', name: 'my-shop', path: b.main }, deps: { sys: b.sys, orca: o.orca, now: () => 1_000 }, config }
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
const clean = async (w: World) => (await w.b.git(w.b.main, 'status', '--porcelain')).trim() === ''
const record = (w: World) => (w.o.storage.get(ruleKey('p1')) as RuleRecord | undefined) ?? null
const press = (w: World, action: RuleAction) => runRuleCommit(w.deps, w.project, action)

/** A commit of another computer on origin/master: `files` written (null: deleted), pushed. */
async function fromElsewhere(w: World, files: Record<string, string | null>, message = 'from another computer'): Promise<void> {
  const other = `${w.b.root}/other-${Math.random().toString(36).slice(2)}`
  await w.b.git(w.b.root, 'clone', '--quiet', w.b.origin, other)
  for (const [path, text] of Object.entries(files)) {
    if (text === null) await w.b.git(other, 'rm', '--quiet', '--', path)
    else await w.b.write(`${other}/${path}`, text)
  }
  await w.b.git(other, 'add', '-A')
  await w.b.git(other, 'commit', '--quiet', '-m', message)
  await w.b.git(other, 'push', '--quiet', 'origin', 'HEAD:master')
}

// --- what the field is offered ---------------------------------------------------------------------------------------

test('the plan of the field: where the plugin\'s block lies, per file; the kit\'s rule and broken markers told apart; a project of the kit — nothing', async () => {
  const w = await world({ files: { 'AGENTS.md': COPY } })
  const plan = await planRuleUpdate(w.deps, w.project)
  assert.deepEqual([plan.blocks, plan.kit, plan.broken, plan.old], [[{ file: 'CLAUDE.md', kind: 'short' }, { file: 'AGENTS.md', kind: 'old' }], false, null, ['AGENTS.md']])
  await open?.done()
  const none = await world({ files: { 'CLAUDE.md': CLAUDE, 'AGENTS.md': null } })
  assert.deepEqual((await planRuleUpdate(none.deps, none.project)).blocks, [])
  await open?.done()
  // The kit's rule in the files though the config says «plugin»: no field.
  const kit = await world({ files: { 'CLAUDE.md': `${CLAUDE}\n${KIT_BLOCK}\n` } })
  const ofKit = await planRuleUpdate(kit.deps, kit.project)
  assert.deepEqual([ofKit.kit, ofKit.blocks], [true, []])
  await open?.done()
  const broken = await world({ files: { 'AGENTS.md': `${BEGIN}\nno end marker\n` } })
  const ofBroken = await planRuleUpdate(broken.deps, broken.project)
  assert.deepEqual([ofBroken.broken, ofBroken.blocks, ofBroken.old], [{ file: 'AGENTS.md', marks: 'b' }, [], []])
  await open?.done()
  // A project of the kit: not the plugin's to offer.
  const ofKitProject = await world({ config: configOf('kit') })
  const plan2 = await planRuleUpdate(ofKitProject.deps, ofKitProject.project)
  assert.deepEqual([plan2.blocks, plan2.kit, plan2.broken], [[], false, null])
})

// --- «Убрать правило» ------------------------------------------------------------------------------------------------

test('«Убрать правило»: one commit with the trailer, pushed — the block out of CLAUDE.md (its text as it was), AGENTS.md with nothing else deleted; config.json untouched', async () => {
  const w = await world()
  const answer = await press(w, 'remove')
  assert.ok(answer.ok, JSON.stringify(answer))
  const made = await commits(w)
  assert.equal(made.length, 1)
  assert.deepEqual(answer, { ok: true, action: 'remove', commit: made[0].sha, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] })
  assert.deepEqual(made[0].files, ['AGENTS.md', 'CLAUDE.md'])
  assert.equal(made[0].message.split('\n')[0], 'agent-queue: правило очереди убрано из CLAUDE.md и AGENTS.md')
  assert.ok(made[0].message.split('\n').includes(RULE_TRAILER), made[0].message)
  assert.equal(await originFile(w, 'CLAUDE.md'), CLAUDE)
  assert.equal(await originFile(w, 'AGENTS.md'), null)
  assert.equal(await originFile(w, CONFIG_PATH), w.config)
  // The main checkout is at that commit, with nothing left over; the record: done, given once by the plan.
  assert.deepEqual([await head(w), await clean(w), await mainFile(w, 'AGENTS.md')], [made[0].sha, true, null])
  assert.deepEqual(record(w), { action: 'remove', stage: 'done', commit: made[0].sha, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'], at: 1_000, error: null })
  const plan = await planRuleUpdate(w.deps, w.project)
  assert.deepEqual([plan.blocks, plan.record?.action, plan.record?.commit], [[], 'remove', made[0].sha])
  assert.equal((await planRuleUpdate(w.deps, w.project)).record, null)
  // Pressed again: nothing to remove, no commit.
  assert.deepEqual(await press(w, 'remove'), { ok: true, action: 'remove', commit: null, base: 'master', files: [] })
  assert.equal((await commits(w)).length, 1)
})

test('«Убрать правило»: the old full copy (v1) under the kit\'s begin marker goes too', async () => {
  const w = await world({ files: { 'CLAUDE.md': `${CLAUDE}\n${COPY}`, 'AGENTS.md': COPY } })
  const answer = await press(w, 'remove')
  assert.ok(answer.ok && answer.commit !== null, JSON.stringify(answer))
  assert.deepEqual([await originFile(w, 'CLAUDE.md'), await originFile(w, 'AGENTS.md')], [CLAUDE, null])
})

test('«Убрать правило»: the block in one file only — only that file changes; no files with a block — no commit', async () => {
  const w = await world({ files: { 'CLAUDE.md': CLAUDE } })
  const answer = await press(w, 'remove')
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual([answer.ok && answer.files, (await commits(w))[0].files], [['AGENTS.md'], ['AGENTS.md']])
  assert.deepEqual([await originFile(w, 'CLAUDE.md'), await originFile(w, 'AGENTS.md')], [CLAUDE, null])
  await open?.done()
  // Neither file there at all: nothing to do.
  const none = await world({ files: { 'CLAUDE.md': null, 'AGENTS.md': null } })
  assert.deepEqual(await press(none, 'remove'), { ok: true, action: 'remove', commit: null, base: 'master', files: [] })
  assert.deepEqual([(await commits(none)).length, record(none)], [0, null])
})

test('«Убрать правило» in a Boost project: the guideline deleted, the section out of Boost\'s frame, a frame with nothing else out', async () => {
  const w = await world({
    files: {
      'boost.json': '{}\n',
      [GUIDELINE]: `${SHORT_RULE}\n`,
      // Boost's own frame with its sections in CLAUDE.md; a frame of the plugin's own after the text of AGENTS.md.
      'CLAUDE.md': withBoostSection(`# my-shop\n\n${FRAME}`, SHORT_RULE),
      'AGENTS.md': withBoostSection(CLAUDE, SHORT_RULE)
    }
  })
  const plan = await planRuleUpdate(w.deps, w.project)
  assert.deepEqual([plan.entryRule, plan.blocks.map((b) => b.file)], ['boost', [GUIDELINE, 'CLAUDE.md', 'AGENTS.md']])
  const answer = await press(w, 'remove')
  assert.ok(answer.ok && answer.commit !== null, JSON.stringify(answer))
  assert.deepEqual((await commits(w))[0].files, [GUIDELINE, 'AGENTS.md', 'CLAUDE.md'].sort())
  assert.equal(await originFile(w, GUIDELINE), null)
  assert.equal(await originFile(w, 'CLAUDE.md'), `# my-shop\n\n${FRAME}`)
  assert.equal(await originFile(w, 'AGENTS.md'), CLAUDE)
  assert.equal(await originFile(w, 'boost.json'), '{}\n')
  await open?.done()
  // Only the frame of the plugin in a file: the file goes.
  const alone = await world({ files: { 'boost.json': '{}\n', [GUIDELINE]: `${SHORT_RULE}\n`, 'CLAUDE.md': withBoostSection(null, SHORT_RULE), 'AGENTS.md': null } })
  assert.ok((await press(alone, 'remove')).ok)
  assert.deepEqual([await originFile(alone, GUIDELINE), await originFile(alone, 'CLAUDE.md')], [null, null])
})

// --- «Записать правило» ----------------------------------------------------------------------------------------------

test('«Записать правило»: one commit with the trailer — the short block the move writes, after the text of a file, a missing file created', async () => {
  const w = await world({ files: { 'CLAUDE.md': CLAUDE, 'AGENTS.md': null } })
  const answer = await press(w, 'write')
  assert.ok(answer.ok, JSON.stringify(answer))
  const made = await commits(w)
  assert.deepEqual(answer, { ok: true, action: 'write', commit: made[0].sha, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] })
  assert.equal(made[0].message.split('\n')[0], 'agent-queue: правило очереди записано в CLAUDE.md и AGENTS.md')
  assert.ok(made[0].message.split('\n').includes(RULE_TRAILER), made[0].message)
  assert.equal(await originFile(w, 'CLAUDE.md'), `${CLAUDE}\n${SHORT_BLOCK}`)
  assert.equal(await originFile(w, 'AGENTS.md'), SHORT_BLOCK)
  assert.equal(await originFile(w, CONFIG_PATH), w.config)
  assert.deepEqual([record(w)?.action, record(w)?.stage, await clean(w)], ['write', 'done', true])
  // A block in the files already: «Записать» has nothing to do.
  assert.deepEqual(await press(w, 'write'), { ok: true, action: 'write', commit: null, base: 'master', files: [] })
  await open?.done()
  // No files at all: both created.
  const none = await world({ files: { 'CLAUDE.md': null, 'AGENTS.md': null } })
  assert.ok((await press(none, 'write')).ok)
  assert.deepEqual([await originFile(none, 'CLAUDE.md'), await originFile(none, 'AGENTS.md')], [SHORT_BLOCK, SHORT_BLOCK])
})

test('«Убрать», then «Записать»: the files of the project are the same as before — two commits', async () => {
  const w = await world()
  const before = [await mainFile(w, 'CLAUDE.md'), await mainFile(w, 'AGENTS.md')]
  assert.ok((await press(w, 'remove')).ok)
  assert.ok((await press(w, 'write')).ok)
  assert.deepEqual([await originFile(w, 'CLAUDE.md'), await originFile(w, 'AGENTS.md')], before)
  assert.deepEqual((await commits(w)).map((c) => c.message.split('\n')[0]), [
    'agent-queue: правило очереди записано в CLAUDE.md и AGENTS.md',
    'agent-queue: правило очереди убрано из CLAUDE.md и AGENTS.md'
  ])
})

test('«Записать правило» in a Boost project: the guideline, and the section in Boost\'s frame of both files', async () => {
  const w = await world({ files: { 'boost.json': '{}\n', 'CLAUDE.md': `# my-shop\n\n${FRAME}`, 'AGENTS.md': null } })
  const answer = await press(w, 'write')
  assert.ok(answer.ok && answer.commit !== null, JSON.stringify(answer))
  assert.equal(await originFile(w, GUIDELINE), `${SHORT_RULE}\n`)
  for (const file of ['CLAUDE.md', 'AGENTS.md']) assert.equal(boostSection(await originFile(w, file))?.trim(), SHORT_RULE)
  assert.ok((await originFile(w, 'CLAUDE.md'))?.includes('=== foundation rules ==='))
})

// --- the refusals ----------------------------------------------------------------------------------------------------

test('each refusal before the commit — not on the base branch, changes in a file of the rule, diverged, ahead, a project of the kit — no commit, files as they were', async () => {
  for (const action of ['remove', 'write'] as const) {
    const w = await world(action === 'write' ? { files: { 'CLAUDE.md': CLAUDE, 'AGENTS.md': null } } : {})
    const files = [await mainFile(w, 'CLAUDE.md'), await mainFile(w, 'AGENTS.md')]
    const start = await head(w)

    await w.b.git(w.b.main, 'checkout', '--quiet', '-b', 'feature/x')
    assert.deepEqual(await press(w, action), { ok: false, action, error: { code: 'not-on-base', branch: 'feature/x', base: 'master' } })
    await w.b.git(w.b.main, 'checkout', '--quiet', 'master')

    await w.b.write(`${w.b.main}/CLAUDE.md`, `${files[0]}\nПравка владельца.\n`)
    assert.deepEqual(await press(w, action), { ok: false, action, error: { code: 'dirty', files: ['CLAUDE.md'] } })
    await w.b.git(w.b.main, 'checkout', '--', 'CLAUDE.md')
    // An untracked file of the rule is a change of the owner too.
    if (action === 'write') {
      await w.b.write(`${w.b.main}/AGENTS.md`, '# Agents\n')
      assert.deepEqual(await press(w, action), { ok: false, action, error: { code: 'dirty', files: ['AGENTS.md'] } })
      await w.b.git(w.b.main, 'clean', '--quiet', '--force', '--', 'AGENTS.md')
    }

    await w.b.write(`${w.b.main}/notes.md`, 'notes\n')
    await w.b.git(w.b.main, 'add', 'notes.md')
    await w.b.git(w.b.main, 'commit', '--quiet', '-m', 'own notes')
    assert.deepEqual(await press(w, action), { ok: false, action, error: { code: 'ahead', base: 'master', ahead: 1, behind: 0 } })
    await fromElsewhere(w, { 'README.md': '# other\n' })
    assert.deepEqual(await press(w, action), { ok: false, action, error: { code: 'diverged', base: 'master', ahead: 1, behind: 1 } })
    await w.b.git(w.b.main, 'reset', '--quiet', '--hard', start)

    assert.deepEqual((await commits(w)).filter((c) => c.message.includes(RULE_TRAILER)), [])
    assert.deepEqual([await mainFile(w, 'CLAUDE.md'), await mainFile(w, 'AGENTS.md'), record(w)], [...files, null])
    await open?.done()
    open = undefined
  }
  const kit = await world({ config: configOf('kit') })
  assert.deepEqual(await press(kit, 'remove'), { ok: false, action: 'remove', error: { code: 'not-plugin' } })
  assert.deepEqual(await press(kit, 'write'), { ok: false, action: 'write', error: { code: 'not-plugin' } })
})

test('the kit\'s rule in the files after the fast-forward: refused, nothing changed; broken markers: refused with the file', async () => {
  const w = await world()
  // Another computer put the kit's rule back meanwhile (the config still says «plugin»).
  await fromElsewhere(w, { 'CLAUDE.md': `${CLAUDE}\n${KIT_BLOCK}\n` })
  for (const action of ['remove', 'write'] as const) {
    assert.deepEqual(await press(w, action), { ok: false, action, error: { code: 'kit-rule' } })
  }
  assert.equal(await mainFile(w, 'CLAUDE.md'), `${CLAUDE}\n${KIT_BLOCK}\n`)
  assert.deepEqual([(await commits(w)).filter((c) => c.message.includes(RULE_TRAILER)).length, await clean(w), await unpushed(w)], [0, true, 0])
  await open?.done()
  const broken = await world({ files: { 'AGENTS.md': `${SHORT_BLOCK}${END}\n` } })
  for (const action of ['remove', 'write'] as const) {
    assert.deepEqual(await press(broken, action), { ok: false, action, error: { code: 'broken', file: 'AGENTS.md', marks: 'bee' } })
  }
  assert.deepEqual([(await commits(broken)).length, await clean(broken)], [0, true])
})

test('removed or written on another computer meanwhile: fast-forwarded, nothing left to do — no commit', async () => {
  const w = await world()
  await fromElsewhere(w, { 'CLAUDE.md': CLAUDE, 'AGENTS.md': null }, `rule\n\n${RULE_TRAILER}`)
  assert.deepEqual(await press(w, 'remove'), { ok: true, action: 'remove', commit: null, base: 'master', files: [] })
  assert.deepEqual([(await commits(w)).length, await mainFile(w, 'AGENTS.md'), await unpushed(w)], [1, null, 0])
  await fromElsewhere(w, { 'CLAUDE.md': `${CLAUDE}\n${SHORT_BLOCK}` }, `rule\n\n${RULE_TRAILER}`)
  assert.deepEqual(await press(w, 'write'), { ok: true, action: 'write', commit: null, base: 'master', files: [] })
  assert.equal((await commits(w)).length, 2)
  // Fast-forwarded and something left: one commit on top of origin.
  await fromElsewhere(w, { 'README.md': '# renamed\n' })
  const answer = await press(w, 'remove')
  assert.ok(answer.ok && answer.commit !== null, JSON.stringify(answer))
  const made = await commits(w)
  assert.deepEqual([made.length, made[0].sha, made[1].message.trim()], [4, answer.ok ? answer.commit : '', 'from another computer'])
})

test('a failed push: its one commit stays, the refusal kept; «Повторить» — or any other press — sends that same commit, never a second one', async () => {
  const w = await world()
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', `${w.b.root}/nowhere.git`)
  const refused = await press(w, 'remove')
  const commit = await head(w)
  assert.deepEqual(!refused.ok && [refused.action, refused.error.code, 'commit' in refused.error && refused.error.commit], ['remove', 'push', commit])
  assert.deepEqual([await unpushed(w), (await commits(w)).length, await mainFile(w, 'AGENTS.md')], [1, 0, null])
  // The panel keeps the refusal from the record, though the files have no block already.
  const plan = await planRuleUpdate(w.deps, w.project)
  assert.deepEqual([plan.blocks, plan.record?.action, plan.record?.stage, plan.record?.commit], [[], 'remove', 'push', commit])
  // «Повторить» with the push still failing: the same commit, still one.
  const again = await press(w, 'remove')
  assert.deepEqual(!again.ok && [again.action, again.error.code], ['remove', 'push'])
  assert.deepEqual([await head(w), await unpushed(w)], [commit, 1])
  // «Записать правило» or «Обновить правило» pressed meanwhile: that same commit goes on, no commit of their own.
  assert.deepEqual(await press(w, 'write').then((a) => !a.ok && [a.action, a.error.code]), ['remove', 'push'])
  assert.deepEqual(await runRuleUpdate(w.deps, w.project).then((a) => !a.ok && [a.action, a.error.code]), ['remove', 'push'])
  assert.deepEqual([await head(w), await unpushed(w)], [commit, 1])
  // Origin reachable: that commit is pushed.
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', w.b.origin)
  assert.deepEqual(await press(w, 'remove'), { ok: true, action: 'remove', commit, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] })
  const made = await commits(w)
  assert.deepEqual([made.length, made[0].sha, await unpushed(w), record(w)?.stage], [1, commit, 0, 'done'])
})

test('«Записать правило» with a failed push: «Повторить» sends its commit; a commit dropped by the owner meanwhile — a fresh press', async () => {
  const w = await world({ files: { 'CLAUDE.md': CLAUDE, 'AGENTS.md': null } })
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', `${w.b.root}/nowhere.git`)
  const refused = await press(w, 'write')
  assert.deepEqual(!refused.ok && [refused.action, refused.error.code], ['write', 'push'])
  const commit = await head(w)
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', w.b.origin)
  // The owner reconciles the branch by hand, dropping the commit (and origin went ahead): the next press is a fresh
  // «Записать» on top of origin.
  await w.b.git(w.b.main, 'reset', '--quiet', '--hard', 'origin/master')
  await fromElsewhere(w, { 'README.md': '# renamed\n' })
  const fresh = await press(w, 'write')
  assert.ok(fresh.ok && fresh.commit !== null && fresh.commit !== commit, JSON.stringify(fresh))
  const made = await commits(w)
  assert.deepEqual([made.length, made[0].sha, made[1].message.trim()], [2, fresh.ok ? fresh.commit : '', 'from another computer'])
  assert.equal(await originFile(w, 'AGENTS.md'), SHORT_BLOCK)
})

test('a commit that fails (a hook of the project refuses it): the files go back as they were — a deleted one too —, nothing recorded', async () => {
  const w = await world()
  await w.b.write(`${w.b.main}/.git/hooks/pre-commit`, '#!/bin/sh\necho "refused by the hook" >&2\nexit 1\n')
  const chmod = await w.b.sys.run('chmod', ['+x', `${w.b.main}/.git/hooks/pre-commit`], { cwd: w.b.main })
  if (chmod.missing || chmod.code !== 0) return // no chmod (Windows): nothing to prove here
  const answer = await press(w, 'remove')
  assert.deepEqual(!answer.ok && answer.error.code, 'git')
  assert.equal(await clean(w), true)
  assert.deepEqual([await mainFile(w, 'CLAUDE.md'), await mainFile(w, 'AGENTS.md')], [`${CLAUDE}\n${SHORT_BLOCK}`, SHORT_BLOCK])
  assert.deepEqual([(await commits(w)).length, record(w)], [0, null])
})
