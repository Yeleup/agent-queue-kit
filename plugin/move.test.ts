// `orca plugin test`: «Перевести на плагин» (plugin/move.ts) end to end — on real git
// repositories (a bare origin and its clone, the main checkout of a project of the kit) with a fake gh and a fake
// Orca (its automations, the plugin's storage): the kit's automation switched off, one commit with the mark, the kit's
// rule out and orca.yaml pushed into the base branch — nothing written in place of the kit's rule (task #122): the rest
// of each file as it was, a file left with nothing deleted, files without the kit's rule not touched —, with no check
// of a version tag, of Claude's connection or of an open MVP; a failure between every two steps and the move again,
// which finishes it without a second commit while the plugin takes no task; a setup of orca.yaml the owner has to
// choose, a Boost project. Names, paths and texts are invented.
import { afterEach, assert, test } from 'orca/testing'
import { CONFIG_PATH } from './config.ts'
import { configOf } from './fixtures/github.ts'
import { fakeOrca, type FakeOrca } from './fixtures/orca.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import { KIT_BEGIN, SHORT_BLOCK, withBoostSection } from './fixtures/rules.ts'
import { MOVE_GRACE_MS, MOVE_TRAILER, ORCA_YAML, moveHolds, moveKey, planMove, runMove, setupPlan, withOrcaSetup, type MoveDeps } from './move.ts'
import { orcaSetup } from './project.ts'
import type { MoveRecord, ProjectRef } from './protocol.ts'
import { mayTakeNew } from './queue.ts'
import { END, GUIDELINE, kitRemovals } from './rulefile.ts'
import { STATUS_KEY } from './status.ts'
import type { Sys } from './sys.ts'

let open: Bench | undefined
afterEach(async () => {
  await open?.done()
  open = undefined
})

/** The kit's rule as the kit wrote it (the first line names its version), and a file with it in the kit's block. */
const KIT = '<!-- agent-queue rule v12 -->\n# Agent Task Queue\n\nКод меняют через очередь задач.'
const kitFile = (before: string): string => `${before}${before === '' ? '' : '\n'}${KIT_BEGIN}\n${KIT}\n${END}\n`
const CLAUDE = '# my-shop\n\nПроект магазина.\n'
const FRAME = '# my-shop\n\n<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost.\n</laravel-boost-guidelines>\n'
const NAME = 'my-shop: очередь агентов'
const SETUP = 'composer install --no-interaction\ncp <main>/.env .env'

type World = {
  b: Bench
  o: FakeOrca
  project: ProjectRef
  deps: MoveDeps
  clock: { t: number }
  /** Every gh call of the move. */
  ghCalls: string[][]
}

async function world(options: { files?: Record<string, string>; config?: Record<string, unknown> } = {}): Promise<World> {
  const files: Record<string, string> = {
    [CONFIG_PATH]: configOf('kit', { worktree_setup: { run: SETUP }, ...(options.config ?? {}) }),
    'CLAUDE.md': kitFile(CLAUDE),
    'AGENTS.md': kitFile(''),
    ...(options.files ?? {})
  }
  open = await bench({ base: 'master', files })
  const b = open
  const o = fakeOrca()
  o.automations = [
    { id: 'a1', name: NAME, projectId: 'p1', enabled: true },
    { id: 'a2', name: 'crm: очередь агентов', projectId: 'p3', enabled: true }
  ]
  const w: World = {
    b,
    o,
    project: { id: 'p1', name: 'my-shop', path: b.main },
    // The real time: the commit of a move holds the taking of tasks by its own time (movedLately).
    clock: { t: Date.now() },
    ghCalls: [],
    deps: null as unknown as MoveDeps
  }
  const sys: Sys = {
    ...b.sys,
    async run(file, args, opts) {
      if (file === 'gh') w.ghCalls.push([...args])
      return b.sys.run(file, args, opts)
    }
  }
  w.deps = { sys, orca: o.orca, now: () => w.clock.t }
  return w
}

/** The commits of origin/master after the start, newest first: their message and the files they touched. */
async function moves(w: World): Promise<{ message: string; files: string[] }[]> {
  await w.b.git(w.b.main, 'fetch', '--quiet', 'origin')
  const log = (await w.b.git(w.b.main, 'log', '--format=%H', 'origin/master')).trim().split('\n')
  const out: { message: string; files: string[] }[] = []
  for (const sha of log.slice(0, -1)) {
    const message = await w.b.git(w.b.main, 'log', '-1', '--format=%B', sha)
    const files = (await w.b.git(w.b.main, 'show', '--name-only', '--format=', sha)).trim().split('\n').filter(Boolean).sort()
    out.push({ message, files })
  }
  return out
}

/** A file of origin/master now; null when it has none. */
const originFile = async (w: World, path: string): Promise<string | null> => {
  await w.b.git(w.b.main, 'fetch', '--quiet', 'origin')
  const listed = (await w.b.git(w.b.main, 'ls-tree', '--name-only', 'origin/master', '--', path)).trim()
  return listed === '' ? null : w.b.git(w.b.main, 'show', `origin/master:${path}`)
}

const automation = (w: World, id: string) => w.o.automations.find((a) => a.id === id)?.enabled
const record = (w: World) => w.o.storage.get(moveKey('p1')) as MoveRecord | undefined

// --- the pieces ------------------------------------------------------------------------------------------------------

test('the setup of the kit and orca.yaml: nothing to move, to add, the same, or another one the owner chooses', () => {
  assert.deepEqual(setupPlan(null, 'scripts:\n  setup: npm ci\n'), { kind: 'none' })
  assert.deepEqual(setupPlan('make setup', null), { kind: 'add', command: 'make setup' })
  assert.deepEqual(setupPlan('make setup', 'name: x\n'), { kind: 'add', command: 'make setup' })
  assert.deepEqual(setupPlan('make setup', 'scripts:\n  setup: make setup\n'), { kind: 'same', command: 'make setup' })
  assert.deepEqual(setupPlan('make setup', 'scripts:\n  setup: |\n    npm ci\n'), { kind: 'conflict', kit: 'make setup', orca: 'npm ci' })
})

test('orca.yaml with the kit\'s setup: a new file, a file with another setup and scripts, a policy the owner set', () => {
  const fresh = withOrcaSetup(null, 'composer install\ncp "$ORCA_ROOT_PATH/.env" .env', true)
  assert.equal(fresh, 'scripts:\n  setup: |\n    composer install\n    cp "$ORCA_ROOT_PATH/.env" .env\nsetupAgentStartupPolicy: wait-for-setup\n')
  assert.equal(orcaSetup(fresh), 'composer install\ncp "$ORCA_ROOT_PATH/.env" .env')
  const before = 'name: my-shop\nscripts:\n  setup: |\n    npm ci\n    npm run build\n  archive: rm -rf node_modules\nsetupAgentStartupPolicy: start-immediately\n'
  const after = withOrcaSetup(before, 'make setup', true)
  assert.equal(after, 'name: my-shop\nscripts:\n  setup: |\n    make setup\n  archive: rm -rf node_modules\nsetupAgentStartupPolicy: start-immediately\n')
  assert.equal(withOrcaSetup('name: my-shop\nscripts:\n  archive: rm -rf vendor\n', 'make setup', true), 'name: my-shop\nscripts:\n  setup: |\n    make setup\n  archive: rm -rf vendor\nsetupAgentStartupPolicy: wait-for-setup\n')
  assert.throws(() => withOrcaSetup('scripts: { setup: npm ci }\n', 'make setup', true), /not a block of keys/)
})

test('the rule files of the move: the kit\'s rule out, nothing in its place, the rest of each file kept; for Boost the guideline and the section', () => {
  const claude = kitFile('# my-shop\n\nПроект.\n')
  const agents = kitFile('')
  assert.deepEqual(kitRemovals('files', { 'CLAUDE.md': claude, 'AGENTS.md': agents }), [
    { file: 'CLAUDE.md', text: '# my-shop\n\nПроект.\n' },
    { file: 'AGENTS.md', text: null }
  ])
  // Files without the kit's rule — without a block, or with the plugin's — are not touched.
  assert.deepEqual(kitRemovals('files', { 'CLAUDE.md': '# Notes\n', 'AGENTS.md': null }), [])
  assert.deepEqual(kitRemovals('files', { 'CLAUDE.md': SHORT_BLOCK, 'AGENTS.md': SHORT_BLOCK }), [])
  // Boost: the guideline deleted, the section out of Boost's frame of both files, Boost's own sections kept.
  const framed = withBoostSection(FRAME, KIT)
  assert.deepEqual(kitRemovals('boost', { [GUIDELINE]: `${KIT}\n`, 'CLAUDE.md': framed, 'AGENTS.md': framed }), [
    { file: GUIDELINE, text: null },
    { file: 'CLAUDE.md', text: FRAME },
    { file: 'AGENTS.md', text: FRAME }
  ])
})

// --- the move --------------------------------------------------------------------------------------------------------

test('«Перевести на плагин»: the kit\'s automation off, one commit with the mark, the kit\'s rule out and the setup in orca.yaml, pushed', async () => {
  const w = await world()
  const plan = await planMove(w.deps, w.project)
  assert.deepEqual(
    [plan.moved, plan.blocked, plan.automation, plan.entryRule, plan.kitRule, plan.setup.kind, plan.pending],
    [false, null, { name: NAME, found: true, enabled: true }, 'files', ['CLAUDE.md', 'AGENTS.md'], 'add', false]
  )
  const answer = await runMove(w.deps, w.project, null)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual([answer.pushed, answer.automation, answer.rule, answer.setup], [true, 'disabled', 'removed', 'add'])
  // Orca switched the kit's automation of this project off, and only it.
  assert.deepEqual([automation(w, 'a1'), automation(w, 'a2')], [false, true])
  assert.deepEqual(w.o.callsOf('automation.update'), [{ automationId: 'a1', enabled: false }])
  // One commit on origin/master: the mark, the kit's rule out with nothing in its place, the setup in orca.yaml.
  const made = await moves(w)
  assert.equal(made.length, 1)
  assert.deepEqual(made[0].files, ['.agent-queue/config.json', 'AGENTS.md', 'CLAUDE.md', 'orca.yaml'])
  assert.ok(made[0].message.split('\n').includes(MOVE_TRAILER), made[0].message)
  assert.ok(made[0].message.includes('Правило кита убрано из CLAUDE.md и AGENTS.md, вместо него ничего нет'), made[0].message)
  assert.ok(!/короткий блок/.test(made[0].message), made[0].message)
  assert.equal((JSON.parse((await originFile(w, CONFIG_PATH)) ?? '{}') as { plugin?: { queue?: string } }).plugin?.queue, 'plugin')
  // CLAUDE.md as it was before the kit's block; AGENTS.md had nothing else — it is deleted.
  assert.equal(await originFile(w, 'CLAUDE.md'), CLAUDE)
  assert.equal(await originFile(w, 'AGENTS.md'), null)
  const yaml = (await originFile(w, ORCA_YAML)) ?? ''
  assert.equal(orcaSetup(yaml), 'composer install --no-interaction\ncp "$ORCA_ROOT_PATH"/.env .env')
  assert.ok(yaml.includes('setupAgentStartupPolicy: wait-for-setup'))
  // The main checkout is at that commit, with nothing left over.
  assert.equal((await w.b.git(w.b.main, 'status', '--porcelain')).trim(), '')
  assert.equal((await w.b.git(w.b.main, 'rev-parse', 'HEAD')).trim(), answer.commit)
  assert.equal(await w.b.sys.readText(`${w.b.main}/AGENTS.md`), null)
  // The plugin takes no task of the project for a while after the push, then it does.
  assert.equal(record(w)?.stage, 'done')
  assert.equal(await moveHolds(w.o.orca.storage, 'p1', w.clock.t + MOVE_GRACE_MS - 1), true)
  assert.equal(await moveHolds(w.o.orca.storage, 'p1', w.clock.t + MOVE_GRACE_MS), false)
  assert.equal(await mayTakeNew(w.deps.sys, w.o.orca.storage, w.project, w.clock.t), null)
  // Another computer of the plugin, which did not move it: held by the time of the commit of the move on origin.
  const other = fakeOrca()
  assert.equal(await mayTakeNew(w.deps.sys, other.orca.storage, w.project, Date.now()), null)
  assert.equal((await mayTakeNew(w.deps.sys, other.orca.storage, w.project, Date.now() + 2 * MOVE_GRACE_MS))?.repo, 'acme/my-shop')
  assert.equal((await mayTakeNew(w.deps.sys, w.o.orca.storage, w.project, w.clock.t + 2 * MOVE_GRACE_MS))?.repo, 'acme/my-shop')
  // Done: nothing left to do here.
  assert.deepEqual([(await planMove(w.deps, w.project)).moved, (await planMove(w.deps, w.project)).pending], [true, false])
})

test('a failure between every two steps: the plugin takes nothing, and the move again finishes it with one commit', async () => {
  const w = await world()
  const takes = async () => mayTakeNew(w.deps.sys, w.o.orca.storage, w.project, w.clock.t + 10 * MOVE_GRACE_MS)

  // 1. The person does not allow Orca to switch the automation off: nothing else is done.
  w.o.consent = 'cancelled'
  let answer = await runMove(w.deps, w.project, null)
  assert.deepEqual(answer, { ok: false, error: { code: 'automation', reason: 'cancelled' }, stage: 'automation' })
  assert.deepEqual([automation(w, 'a1'), (await moves(w)).length, await takes()], [true, 0, null])
  assert.equal((await planMove(w.deps, w.project)).pending, true)

  // 2. The automation is off, then the commit stops: the owner's change in CLAUDE.md, not committed.
  w.o.consent = 'allow'
  await w.b.write(`${w.b.main}/CLAUDE.md`, '# my-shop\n\nПравка владельца.\n')
  answer = await runMove(w.deps, w.project, null)
  assert.deepEqual(answer, { ok: false, error: { code: 'dirty', files: ['CLAUDE.md'] }, stage: 'commit' })
  assert.deepEqual([automation(w, 'a1'), (await moves(w)).length, await takes()], [false, 0, null])

  // 3. The commit is made (AGENTS.md deleted by it), the push fails: origin has no mark, so the kit still leads; the
  // plugin takes nothing.
  await w.b.git(w.b.main, 'checkout', '--', 'CLAUDE.md')
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', `${w.b.root}/nowhere.git`)
  answer = await runMove(w.deps, w.project, null)
  assert.equal(answer.ok, false)
  assert.deepEqual(!answer.ok && [answer.stage, answer.error.code], ['push', 'push'])
  assert.deepEqual([(await moves(w)).length, await takes()], [0, null])
  assert.equal((await w.b.git(w.b.main, 'rev-list', '--count', 'origin/master..HEAD')).trim(), '1')

  // 4. Again: the commit of the move is pushed as it is — no second commit, the automation not asked again.
  await w.b.git(w.b.main, 'remote', 'set-url', '--push', 'origin', w.b.origin)
  answer = await runMove(w.deps, w.project, null)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual([answer.pushed, answer.automation], [true, 'off'])
  const made = await moves(w)
  assert.equal(made.length, 1)
  assert.equal(made.filter((m) => m.message.includes(MOVE_TRAILER)).length, 1)
  assert.equal(w.o.callsOf('automation.update').length, 2)
  assert.equal((await takes())?.repo, 'acme/my-shop')

  // 5. Again after it is done: nothing more — no commit, no call to Orca's automations.
  answer = await runMove(w.deps, w.project, null)
  assert.ok(answer.ok)
  assert.deepEqual([answer.commit, answer.pushed, (await moves(w)).length, w.o.callsOf('automation.update').length], [null, false, 1, 2])
})

test('a commit that fails (a hook of the project refuses it): the files of the move go back as they were, and the move again commits', async () => {
  const w = await world()
  await w.b.write(`${w.b.main}/.git/hooks/pre-commit`, '#!/bin/sh\necho "refused by the hook" >&2\nexit 1\n')
  const chmod = await w.b.sys.run('chmod', ['+x', `${w.b.main}/.git/hooks/pre-commit`], { cwd: w.b.main })
  if (chmod.missing || chmod.code !== 0) return // no chmod (Windows): git runs the hook anyway there; nothing to prove here
  const answer = await runMove(w.deps, w.project, null)
  assert.equal(answer.ok, false)
  assert.deepEqual(!answer.ok && [answer.stage, answer.error.code], ['commit', 'git'])
  // The files back as they were — AGENTS.md, which the move deletes, too.
  assert.equal((await w.b.git(w.b.main, 'status', '--porcelain')).trim(), '')
  assert.equal(await w.b.sys.readText(`${w.b.main}/AGENTS.md`), kitFile(''))
  assert.equal((await moves(w)).length, 0)
  await w.b.write(`${w.b.main}/.git/hooks/pre-commit`, '#!/bin/sh\nexit 0\n')
  const again = await runMove(w.deps, w.project, null)
  assert.ok(again.ok, JSON.stringify(again))
  assert.equal((await moves(w)).length, 1)
})

test('a project another computer moved already: this computer only switches its automation off', async () => {
  const w = await world()
  // Another computer's move: the mark on origin/master.
  const other = `${w.b.root}/other`
  await w.b.git(w.b.root, 'clone', '--quiet', w.b.origin, other)
  const config = JSON.parse(configOf('kit', { worktree_setup: { run: SETUP } })) as Record<string, unknown>
  await w.b.write(`${other}/${CONFIG_PATH}`, `${JSON.stringify({ ...config, plugin: { queue: 'plugin' } }, null, 2)}\n`)
  await w.b.git(other, 'commit', '--quiet', '-am', `move\n\n${MOVE_TRAILER}`)
  await w.b.git(other, 'push', '--quiet', 'origin', 'HEAD:master')
  const plan = await planMove(w.deps, w.project)
  assert.deepEqual([plan.moved, plan.pending, plan.automation.enabled], [true, true, true])
  const answer = await runMove(w.deps, w.project, null)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual([answer.commit, answer.pushed, answer.automation], [null, false, 'disabled'])
  assert.equal((await moves(w)).length, 1)
  // The main checkout follows origin.
  assert.equal((await w.b.git(w.b.main, 'rev-parse', 'HEAD')).trim(), (await w.b.git(w.b.main, 'rev-parse', 'origin/master')).trim())
})

test('no check before the move: no tag of the version, no connection of Claude, no open MVP — the MCP server not even running', async () => {
  const w = await world({ config: { worktree_setup: null } })
  // The server of this computer did not start, and no Claude of the project ever connected to it.
  w.o.storage.set(STATUS_KEY, { server: { state: 'failed', url: 'http://127.0.0.1:1/mcp', reason: 'EADDRINUSE', at: 0 } })
  const plan = await planMove(w.deps, w.project)
  assert.deepEqual([plan.blocked, plan.setup.kind, 'rule' in plan], [null, 'none', false])
  const answer = await runMove(w.deps, w.project, null)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual([answer.rule, answer.setup], ['removed', 'none'])
  assert.deepEqual((await moves(w))[0].files, ['.agent-queue/config.json', 'AGENTS.md', 'CLAUDE.md'])
  assert.deepEqual([await originFile(w, 'CLAUDE.md'), await originFile(w, 'AGENTS.md')], [CLAUDE, null])
  // gh was asked neither about check runs of a tag nor about issues of an MVP.
  assert.deepEqual(w.ghCalls.filter((c) => c.some((a) => /check-runs|agent:mvp/.test(a))), [])
})

test('orca.yaml with another setup: no move before the owner chooses; «оставить» keeps it, «взять из кита» puts the kit\'s', async () => {
  const yaml = 'name: my-shop\nscripts:\n  setup: |\n    npm ci\n'
  for (const choice of ['orca', 'kit'] as const) {
    const w = await world({ files: { [ORCA_YAML]: yaml } })
    assert.deepEqual((await planMove(w.deps, w.project)).setup, { kind: 'conflict', kit: 'composer install --no-interaction\ncp "$ORCA_ROOT_PATH"/.env .env', orca: 'npm ci' })
    const refused = await runMove(w.deps, w.project, null)
    assert.deepEqual(refused, { ok: false, error: { code: 'setup-choice' }, stage: 'automation' })
    assert.deepEqual([automation(w, 'a1'), (await moves(w)).length], [true, 0])
    const answer = await runMove(w.deps, w.project, choice)
    assert.ok(answer.ok, JSON.stringify(answer))
    assert.equal(answer.setup, choice)
    const made = await moves(w)
    assert.equal(made.length, 1)
    assert.equal(made[0].files.includes(ORCA_YAML), choice === 'kit')
    assert.equal(orcaSetup((await originFile(w, ORCA_YAML)) ?? ''), choice === 'kit' ? 'composer install --no-interaction\ncp "$ORCA_ROOT_PATH"/.env .env' : 'npm ci')
    await open?.done()
    open = undefined
  }
})

test('a Boost project (boost.json, no entry_rule): the guideline deleted, the section out of Boost\'s frame, a frame of its own out with it', async () => {
  const w = await world({
    files: { 'boost.json': '{}\n', [GUIDELINE]: `${KIT}\n`, 'CLAUDE.md': withBoostSection(FRAME, KIT), 'AGENTS.md': withBoostSection(CLAUDE, KIT) },
    config: { worktree_setup: null }
  })
  const plan = await planMove(w.deps, w.project)
  assert.deepEqual([plan.entryRule, plan.kitRule], ['boost', [GUIDELINE, 'CLAUDE.md', 'AGENTS.md']])
  const answer = await runMove(w.deps, w.project, null)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.equal(answer.rule, 'removed')
  const made = (await moves(w))[0]
  assert.deepEqual(made.files, ['.agent-queue/config.json', '.ai/guidelines/agent-queue.md', 'AGENTS.md', 'CLAUDE.md'])
  assert.ok(made.message.includes('Правило кита убрано из .ai/guidelines/agent-queue.md, CLAUDE.md и AGENTS.md'), made.message)
  assert.equal(await originFile(w, GUIDELINE), null)
  // Boost's own frame and sections stay; the frame of its own after the text of AGENTS.md goes.
  assert.equal(await originFile(w, 'CLAUDE.md'), FRAME)
  assert.equal(await originFile(w, 'AGENTS.md'), CLAUDE)
  assert.equal(await originFile(w, 'boost.json'), '{}\n')
})

test('no kit\'s rule in the files: the move does not touch them — no line about the rule, only the mark committed', async () => {
  // The kit's rule only in CLAUDE.md, AGENTS.md with the owner's own text: only CLAUDE.md changes.
  const one = await world({ files: { 'AGENTS.md': '# Agents\n' }, config: { worktree_setup: null } })
  assert.deepEqual((await planMove(one.deps, one.project)).kitRule, ['CLAUDE.md'])
  assert.ok((await runMove(one.deps, one.project, null)).ok)
  const made = (await moves(one))[0]
  assert.deepEqual(made.files, ['.agent-queue/config.json', 'CLAUDE.md'])
  assert.ok(made.message.includes('Правило кита убрано из CLAUDE.md, вместо него ничего нет'), made.message)
  assert.deepEqual([await originFile(one, 'CLAUDE.md'), await originFile(one, 'AGENTS.md')], [CLAUDE, '# Agents\n'])
  await open?.done()
  // No kit's rule at all — the owner's text, and a block of the plugin left from somewhere: none of them changes.
  const none = await world({ files: { 'CLAUDE.md': CLAUDE, 'AGENTS.md': SHORT_BLOCK }, config: { worktree_setup: null } })
  assert.deepEqual((await planMove(none.deps, none.project)).kitRule, [])
  const answer = await runMove(none.deps, none.project, null)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.equal(answer.rule, 'kept')
  const only = (await moves(none))[0]
  assert.deepEqual(only.files, ['.agent-queue/config.json'])
  assert.ok(!/Правило кита/.test(only.message), only.message)
  assert.deepEqual([await originFile(none, 'CLAUDE.md'), await originFile(none, 'AGENTS.md')], [CLAUDE, SHORT_BLOCK])
})
