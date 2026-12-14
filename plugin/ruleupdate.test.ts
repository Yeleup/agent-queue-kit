// `orca plugin test`: «Обновить правило» (plugin/ruleupdate.ts) end to end — on real git repositories (a bare origin
// and its clone, the main checkout of a project of the plugin whose files still hold the full copy of the rule) with a
// fake Orca storage: what the panel is offered, the one commit with the short block and its trailer pushed into the
// base branch, the record shown once; each refusal of the list «Отказы» without a commit; a failed push leaving its one
// commit, which «Повторить» sends (or finds on origin already), never a second one; a base branch only behind origin
// fast-forwarded first, with no commit when origin has the short block already; a Boost project. Names, paths and texts
// are invented.
import { afterEach, assert, test } from 'orca/testing'
import { CONFIG_PATH } from './config.ts'
import { configOf } from './fixtures/github.ts'
import { fakeOrca, type FakeOrca } from './fixtures/orca.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import type { ProjectRef, RuleRecord } from './protocol.ts'
import { RULE_MARK, SHORT_RULE } from './rule.ts'
import { BEGIN, END, GUIDELINE, KIT_BEGIN, boostSection, fileBlock, withBoostSection } from './rulefile.ts'
import { RULE_TRAILER, planRuleUpdate, ruleKey, runRuleUpdate, type RuleDeps } from './ruleupdate.ts'

let open: Bench | undefined
afterEach(async () => {
  await open?.done()
  open = undefined
})

/** The full copy of the plugin's rule as versions before 0.2.0 wrote it (shortened), and a file with it in the block. */
const COPY = `${RULE_MARK}\n# Agent Task Queue\n\nThe full rule of the queue, as the plugin wrote it.`
const copyFile = (before: string): string => `${before}${before === '' ? '' : '\n'}${KIT_BEGIN}\n${COPY}\n${END}\n`
const SHORT_BLOCK = `${BEGIN}\n${SHORT_RULE}\n${END}\n`
const CLAUDE = '# my-shop\n\nПроект магазина.\n'

type World = { b: Bench; o: FakeOrca; project: ProjectRef; deps: RuleDeps }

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

const originFile = async (w: World, path: string): Promise<string | null> => {
  await w.b.git(w.b.main, 'fetch', '--quiet', 'origin')
  try {
    return await w.b.git(w.b.main, 'show', `origin/master:${path}`)
  } catch {
    return null
  }
}
const head = async (w: World) => (await w.b.git(w.b.main, 'rev-parse', 'HEAD')).trim()
const unpushed = async (w: World) => Number((await w.b.git(w.b.main, 'rev-list', '--count', 'origin/master..HEAD')).trim())
const record = (w: World) => (w.o.storage.get(ruleKey('p1')) as RuleRecord | undefined) ?? null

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

test('the plan: the files that hold the full copy and those the update writes; nothing for the short block or a project of the kit', async () => {
  const w = await world()
  assert.deepEqual(await planRuleUpdate(w.deps, w.project), {
    projectId: 'p1',
    base: 'master',
    entryRule: 'files',
    old: ['CLAUDE.md', 'AGENTS.md'],
    files: ['CLAUDE.md', 'AGENTS.md'],
    blocks: [
      { file: 'CLAUDE.md', kind: 'old' },
      { file: 'AGENTS.md', kind: 'old' }
    ],
    kit: false,
    broken: null,
    record: null
  })
  await open?.done()
  // Only CLAUDE.md holds the copy; AGENTS.md has no block yet: the update writes both.
  const one = await world({ files: { 'AGENTS.md': '# Agents\n' } })
  const plan = await planRuleUpdate(one.deps, one.project)
  assert.deepEqual([plan.old, plan.files], [['CLAUDE.md'], ['CLAUDE.md', 'AGENTS.md']])
  await open?.done()
  const fine = await world({ files: { 'CLAUDE.md': SHORT_BLOCK, 'AGENTS.md': SHORT_BLOCK } })
  assert.deepEqual((await planRuleUpdate(fine.deps, fine.project)).old, [])
  await open?.done()
  // A project of the kit: its rule is the kit's to lead — never offered here.
  const kit = await world({ kind: 'kit' })
  assert.deepEqual((await planRuleUpdate(kit.deps, kit.project)).old, [])
})

// --- the update ------------------------------------------------------------------------------------------------------

test('«Обновить правило»: one commit with the trailer — the short block in place of the copy, the rest kept — pushed; В shown once', async () => {
  const w = await world()
  const answer = await runRuleUpdate(w.deps, w.project)
  assert.ok(answer.ok, JSON.stringify(answer))
  const made = await commits(w)
  assert.equal(made.length, 1)
  assert.deepEqual(answer, { ok: true, action: 'update', commit: made[0].sha, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] })
  assert.deepEqual(made[0].files, ['AGENTS.md', 'CLAUDE.md'])
  assert.ok(made[0].message.split('\n').includes(RULE_TRAILER), made[0].message)
  assert.equal(await originFile(w, 'CLAUDE.md'), `${CLAUDE}\n${SHORT_BLOCK}`)
  assert.equal(await originFile(w, 'AGENTS.md'), SHORT_BLOCK)
  // The main checkout is at that commit, with nothing left over.
  assert.equal(await head(w), made[0].sha)
  assert.equal((await w.b.git(w.b.main, 'status', '--porcelain')).trim(), '')
  // The record: done; the plan gives it once (screen В), then there is nothing to offer.
  assert.deepEqual(record(w), { action: 'update', stage: 'done', commit: made[0].sha, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'], at: 1_000, error: null })
  const first = await planRuleUpdate(w.deps, w.project)
  assert.deepEqual([first.old, first.record?.stage, first.record?.commit], [[], 'done', made[0].sha])
  const next = await planRuleUpdate(w.deps, w.project)
  assert.deepEqual([next.old, next.record], [[], null])
  // Pressed again: no copy, no commit.
  assert.deepEqual(await runRuleUpdate(w.deps, w.project), { ok: true, action: 'update', commit: null, base: 'master', files: [] })
  assert.equal((await commits(w)).length, 1)
})

test('a Boost project: the guideline and the section in Boost\'s frame of both files, in one commit', async () => {
  const framed = withBoostSection('# my-shop\n\n<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost.\n</laravel-boost-guidelines>\n', COPY)
  const w = await world({ files: { 'boost.json': '{}\n', [GUIDELINE]: `${COPY}\n`, 'CLAUDE.md': framed, 'AGENTS.md': framed } })
  const plan = await planRuleUpdate(w.deps, w.project)
  assert.deepEqual([plan.entryRule, plan.old], ['boost', [GUIDELINE, 'CLAUDE.md', 'AGENTS.md']])
  const answer = await runRuleUpdate(w.deps, w.project)
  assert.ok(answer.ok && answer.commit !== null, JSON.stringify(answer))
  assert.deepEqual((await commits(w))[0].files, ['.ai/guidelines/agent-queue.md', 'AGENTS.md', 'CLAUDE.md'])
  assert.equal(await originFile(w, GUIDELINE), `${SHORT_RULE}\n`)
  for (const file of ['CLAUDE.md', 'AGENTS.md']) {
    const text = (await originFile(w, file)) ?? ''
    assert.equal(boostSection(text)?.trim(), SHORT_RULE)
    assert.ok(text.includes('=== foundation rules ===') && !text.includes(RULE_MARK))
  }
})

test('a base branch only behind origin: fast-forwarded first, then the copy is looked for again', async () => {
  // Origin has another change: after the fast-forward the copy is still there — one commit on top of it.
  const w = await world()
  await fromElsewhere(w, { 'README.md': '# my shop, renamed\n' })
  const answer = await runRuleUpdate(w.deps, w.project)
  assert.ok(answer.ok && answer.commit !== null, JSON.stringify(answer))
  const made = await commits(w)
  assert.deepEqual([made.length, made[0].sha, made[1].message.trim()], [2, answer.ok ? answer.commit : '', 'from another computer'])
  await open?.done()
  // Another computer updated the rule already: after the fast-forward no copy — no commit, nothing to offer.
  const v = await world()
  await fromElsewhere(v, { 'CLAUDE.md': `${CLAUDE}\n${SHORT_BLOCK}`, 'AGENTS.md': SHORT_BLOCK }, `rule\n\n${RULE_TRAILER}`)
  assert.deepEqual(await runRuleUpdate(v.deps, v.project), { ok: true, action: 'update', commit: null, base: 'master', files: [] })
  assert.equal((await commits(v)).length, 1)
  assert.equal(await head(v), (await commits(v))[0].sha)
  assert.deepEqual([(await planRuleUpdate(v.deps, v.project)).old, record(v)], [[], null])
})

// --- the refusals ----------------------------------------------------------------------------------------------------

test('each refusal before the commit: not on the base branch, changes in a file of the rule, diverged, ahead — no commit, files as they were', async () => {
  const w = await world()
  const before = async () => [await head(w), await unpushed(w), (await commits(w)).length]
  const start = await before()

  await w.b.git(w.b.main, 'checkout', '--quiet', '-b', 'feature/x')
  assert.deepEqual(await runRuleUpdate(w.deps, w.project), { ok: false, action: 'update', error: { code: 'not-on-base', branch: 'feature/x', base: 'master' } })
  await w.b.git(w.b.main, 'checkout', '--quiet', 'master')

  await w.b.write(`${w.b.main}/AGENTS.md`, `${copyFile('')}\nПравка владельца.\n`)
  assert.deepEqual(await runRuleUpdate(w.deps, w.project), { ok: false, action: 'update', error: { code: 'dirty', files: ['AGENTS.md'] } })
  await w.b.git(w.b.main, 'checkout', '--', 'AGENTS.md')

  // A commit of its own in the main checkout: ahead of origin.
  await w.b.write(`${w.b.main}/notes.md`, 'notes\n')
  await w.b.git(w.b.main, 'add', 'notes.md')
  await w.b.git(w.b.main, 'commit', '--quiet', '-m', 'own notes')
  assert.deepEqual(await runRuleUpdate(w.deps, w.project), { ok: false, action: 'update', error: { code: 'ahead', base: 'master', ahead: 1, behind: 0 } })
  // And origin went ahead too: diverged.
  await fromElsewhere(w, { 'README.md': '# other\n' })
  assert.deepEqual(await runRuleUpdate(w.deps, w.project), { ok: false, action: 'update', error: { code: 'diverged', base: 'master', ahead: 1, behind: 1 } })
  await w.b.git(w.b.main, 'reset', '--quiet', '--hard', start[0] as string)

  // No commit of the update anywhere, the files still with the copy, nothing recorded.
  assert.deepEqual((await commits(w)).filter((c) => c.message.includes(RULE_TRAILER)), [])
  assert.equal(fileBlock(await w.b.sys.readText(`${w.b.main}/CLAUDE.md`), 'CLAUDE.md'), COPY)
  assert.equal(record(w), null)
  // A project of the kit: refused too.
  await open?.done()
  const kit = await world({ kind: 'kit' })
  assert.deepEqual(await runRuleUpdate(kit.deps, kit.project), { ok: false, action: 'update', error: { code: 'not-plugin' } })
})

test('a failed push: its one commit stays, the refusal kept by the record; «Повторить» sends that same commit — never a second one', async () => {
  const w = await world()
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', `${w.b.root}/nowhere.git`)
  const refused = await runRuleUpdate(w.deps, w.project)
  assert.equal(refused.ok, false)
  const commit = await head(w)
  assert.deepEqual(!refused.ok && [refused.error.code, 'commit' in refused.error && refused.error.commit], ['push', commit])
  assert.deepEqual([await unpushed(w), (await commits(w)).length], [1, 0])
  // The panel keeps the refusal from the record, though the files hold the short block already.
  const plan = await planRuleUpdate(w.deps, w.project)
  assert.deepEqual([plan.old, plan.record?.stage, plan.record?.commit, plan.record?.error?.code], [[], 'push', commit, 'push'])
  // «Повторить» with the push still failing: the same commit, still one.
  const again = await runRuleUpdate(w.deps, w.project)
  assert.deepEqual(!again.ok && again.error.code, 'push')
  assert.deepEqual([await head(w), await unpushed(w)], [commit, 1])
  // «Повторить» with origin reachable: that commit is pushed.
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', w.b.origin)
  assert.deepEqual(await runRuleUpdate(w.deps, w.project), { ok: true, action: 'update', commit, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] })
  const made = await commits(w)
  assert.deepEqual([made.length, made[0].sha, await unpushed(w)], [1, commit, 0])
  assert.equal(record(w)?.stage, 'done')
})

test('«Повторить» when the push reached origin and its answer was lost: done, nothing pushed again', async () => {
  const w = await world()
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', `${w.b.root}/nowhere.git`)
  await runRuleUpdate(w.deps, w.project)
  const commit = await head(w)
  // The commit got to origin after all (by hand, here).
  await w.b.git(w.b.main, 'push', '--quiet', w.b.origin, `${commit}:refs/heads/master`)
  const answer = await runRuleUpdate(w.deps, w.project)
  assert.deepEqual(answer, { ok: true, action: 'update', commit, base: 'master', files: ['CLAUDE.md', 'AGENTS.md'] })
  assert.equal((await commits(w)).length, 1)
})

test('«Повторить» when origin went ahead and the commit does not fit on it: «Базовая ветка разошлась с origin», no second commit', async () => {
  const w = await world()
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', `${w.b.root}/nowhere.git`)
  await runRuleUpdate(w.deps, w.project)
  const commit = await head(w)
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', w.b.origin)
  await fromElsewhere(w, { 'README.md': '# other\n' })
  assert.deepEqual(await runRuleUpdate(w.deps, w.project), { ok: false, action: 'update', error: { code: 'push-diverged', base: 'master', commit } })
  assert.deepEqual([await head(w), (await commits(w)).length], [commit, 1])
  assert.deepEqual([record(w)?.stage, record(w)?.error?.code], ['push', 'push-diverged'])
  // The owner reconciles the branch by hand, dropping the commit: the press is a fresh update on top of origin.
  await w.b.git(w.b.main, 'reset', '--quiet', '--hard', 'origin/master')
  const fresh = await runRuleUpdate(w.deps, w.project)
  assert.ok(fresh.ok && fresh.commit !== null && fresh.commit !== commit, JSON.stringify(fresh))
  const made = await commits(w)
  assert.deepEqual([made.length, made.filter((c) => c.message.includes(RULE_TRAILER)).length], [2, 1])
})

test('a commit that fails (a hook of the project refuses it): the files go back as they were, nothing recorded', async () => {
  const w = await world()
  await w.b.write(`${w.b.main}/.git/hooks/pre-commit`, '#!/bin/sh\necho "refused by the hook" >&2\nexit 1\n')
  const chmod = await w.b.sys.run('chmod', ['+x', `${w.b.main}/.git/hooks/pre-commit`], { cwd: w.b.main })
  if (chmod.missing || chmod.code !== 0) return // no chmod (Windows): nothing to prove here
  const answer = await runRuleUpdate(w.deps, w.project)
  assert.deepEqual(!answer.ok && answer.error.code, 'git')
  assert.equal((await w.b.git(w.b.main, 'status', '--porcelain')).trim(), '')
  assert.equal(fileBlock(await w.b.sys.readText(`${w.b.main}/CLAUDE.md`), 'CLAUDE.md'), COPY)
  assert.deepEqual([(await commits(w)).length, record(w)], [0, null])
})
