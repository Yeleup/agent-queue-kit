// `orca plugin test` (tests/plugin.sh runs it): «Перевести на плагин» (plugin/move.ts) end to end — on real git
// repositories (a bare origin and its clone, the main checkout of a project of the bash kit) with a fake gh and a fake
// Orca (its automations, the plugin's storage): the kit's automation switched off, one commit with the mark, the rule and
// orca.yaml pushed into the base branch; a failure between every two steps and the move again, which finishes it without
// a second commit while the plugin takes no task; an open MVP, a setup of orca.yaml the owner has to choose, the rule of
// a project the server is not proved for, a Boost project. Names, paths and texts are invented.
import { afterEach, assert, test } from 'orca/testing'
import { CONFIG_PATH } from './config.ts'
import { configOf } from './fixtures/github.ts'
import { fakeOrca, type FakeOrca } from './fixtures/orca.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import { CHECK_RUNS, MOVE_GRACE_MS, MOVE_TRAILER, ORCA_YAML, moveHolds, moveKey, planMove, runMove, setupPlan, versionChecked, withOrcaSetup, type MoveDeps } from './move.ts'
import { orcaSetup } from './project.ts'
import type { MoveRecord, ProjectRef } from './protocol.ts'
import { mayTakeNew } from './queue.ts'
import { RULE_MARK } from './rule.ts'
import { BEGIN, BOOST_SECTION, GUIDELINE, boostSection, fileBlock, ruleEdits, withBlock, withBoostSection, withoutBlock } from './rulefile.ts'
import { STATUS_KEY } from './status.ts'
import type { RunResult, Sys } from './sys.ts'

let open: Bench | undefined
afterEach(async () => {
  await open?.done()
  open = undefined
})

/** The kit's rule as `agent-queue rules` writes it (the first line names its version). */
const KIT = '<!-- agent-queue rule v12 -->\n# Agent Task Queue\n\nКод меняют через очередь задач.'
const NAME = 'my-shop: очередь агентов'
const SETUP = 'composer install --no-interaction\ncp <main>/.env .env'

type World = {
  b: Bench
  o: FakeOrca
  project: ProjectRef
  deps: MoveDeps
  clock: { t: number }
  /** What the fake gh answers for the move: the open MVP issues, the check runs of the tag (null: no tag). */
  mvps: number[]
  runs: { name: string; status: string; conclusion: string; started: string }[] | null
  ghCalls: string[][]
}

async function world(options: { files?: Record<string, string>; config?: Record<string, unknown>; proved?: boolean } = {}): Promise<World> {
  const files: Record<string, string> = {
    [CONFIG_PATH]: configOf('kit', { worktree_setup: { run: SETUP }, ...(options.config ?? {}) }),
    'CLAUDE.md': withBlock('# my-shop\n\nПроект магазина.\n', KIT, 'CLAUDE.md'),
    'AGENTS.md': withBlock(null, KIT, 'AGENTS.md'),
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
    mvps: [],
    runs: CHECK_RUNS.map((name) => ({ name, status: 'completed', conclusion: 'success', started: '2026-12-11T09:00:00Z' })),
    ghCalls: [],
    deps: null as unknown as MoveDeps
  }
  const answer = (args: readonly string[]): RunResult | null => {
    if (args[0] === 'issue' && args[1] === 'list' && args.includes('agent:mvp')) return { code: 0, stdout: w.mvps.map((n) => `${n}\n`).join(''), stderr: '' }
    if (args[0] === 'api' && /check-runs/.test(args[1] ?? '')) {
      if (w.runs === null) return { code: 1, stdout: '', stderr: 'gh: No commit found for SHA: v0.1.0 (HTTP 422)' }
      return { code: 0, stdout: w.runs.map((r) => [r.name, r.status, r.conclusion, r.started].join('\t') + '\n').join(''), stderr: '' }
    }
    return null
  }
  const sys: Sys = {
    ...b.sys,
    async run(file, args, opts) {
      if (file === 'gh') {
        w.ghCalls.push([...args])
        const r = answer(args)
        if (r) return r
      }
      return b.sys.run(file, args, opts)
    }
  }
  w.deps = { sys, orca: o.orca, now: () => w.clock.t, version: '0.1.0' }
  if (options.proved !== false) o.storage.set(STATUS_KEY, { server: { state: 'running', url: 'http://127.0.0.1:1/mcp', at: 0 }, fallbacks: [], connected: [{ project: b.main, at: 0 }] })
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

const originFile = async (w: World, path: string): Promise<string | null> => {
  await w.b.git(w.b.main, 'fetch', '--quiet', 'origin')
  try {
    return await w.b.git(w.b.main, 'show', `origin/master:${path}`)
  } catch {
    return null
  }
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

test('the rule files of the move: the kit\'s block out, a file of nothing else removed; or the plugin\'s rule in its place', () => {
  const claude = withBlock('# my-shop\n\nПроект.\n', KIT, 'CLAUDE.md')
  const agents = withBlock(null, KIT, 'AGENTS.md')
  assert.equal(withoutBlock(claude, 'CLAUDE.md'), '# my-shop\n\nПроект.\n')
  assert.equal(withoutBlock(agents, 'AGENTS.md'), null)
  assert.equal(withoutBlock('a\n\n' + `${BEGIN}\nx\n<!-- agent-queue:end -->` + '\n\nb\n', 'CLAUDE.md'), 'a\n\nb\n')
  assert.deepEqual(ruleEdits('files', 'remove', 'RULE', { 'CLAUDE.md': claude, 'AGENTS.md': agents }), [
    { file: 'CLAUDE.md', text: '# my-shop\n\nПроект.\n' },
    { file: 'AGENTS.md', text: null }
  ])
  const filed = ruleEdits('files', 'file', `${RULE_MARK}\nплагин`, { 'CLAUDE.md': claude, 'AGENTS.md': agents })
  assert.deepEqual(filed.map((e) => e.file), ['CLAUDE.md', 'AGENTS.md'])
  for (const e of filed) assert.equal(fileBlock(e.text, e.file)?.trim(), `${RULE_MARK}\nплагин`)
  assert.ok(filed[0].text?.startsWith('# my-shop\n\nПроект.\n'))
  // Boost: the guideline and the section in Boost's frame of both files.
  const framed = withBoostSection('# my-shop\n\n<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost.\n</laravel-boost-guidelines>\n', KIT)
  const removed = ruleEdits('boost', 'remove', 'RULE', { [GUIDELINE]: `${KIT}\n`, 'CLAUDE.md': framed, 'AGENTS.md': framed })
  assert.deepEqual(removed.map((e) => [e.file, e.text === null]), [[GUIDELINE, true], ['CLAUDE.md', false], ['AGENTS.md', false]])
  assert.equal(removed[1].text, '# my-shop\n\n<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost.\n</laravel-boost-guidelines>\n')
  const boosted = ruleEdits('boost', 'file', `${RULE_MARK}\nплагин`, { [GUIDELINE]: `${KIT}\n`, 'CLAUDE.md': framed, 'AGENTS.md': framed })
  assert.equal(boosted[0].text, `${RULE_MARK}\nплагин\n`)
  assert.equal(boostSection(boosted[1].text)?.trim(), `${RULE_MARK}\nплагин`)
  assert.ok(boosted[1].text?.includes(BOOST_SECTION) && boosted[1].text.includes('=== foundation rules ==='))
})

test('the tests of this version: green on Linux, macOS and Windows; a job not green, or no tag, is not proved', async () => {
  const w = await world()
  assert.deepEqual(await versionChecked(w.deps.sys, w.b.main, '0.1.0'), { ok: true })
  // A rerun of a job that failed counts by its newest run.
  w.runs = [
    ...CHECK_RUNS.map((name) => ({ name, status: 'completed', conclusion: 'success', started: '2026-12-11T09:00:00Z' })),
    { name: 'plugin (windows-latest)', status: 'completed', conclusion: 'failure', started: '2026-12-11T10:00:00Z' }
  ]
  assert.deepEqual(await versionChecked(w.deps.sys, w.b.main, '0.1.0'), { ok: false, detail: 'v0.1.0: не зелёные plugin (windows-latest)' })
  w.runs = null
  assert.deepEqual(await versionChecked(w.deps.sys, w.b.main, '0.1.0'), { ok: false, detail: 'нет тега v0.1.0' })
  assert.ok(w.ghCalls.some((c) => c[0] === 'api' && c[1].startsWith('repos/Yeleup/agent-queue-kit/commits/v0.1.0/check-runs')))
})

// --- the move --------------------------------------------------------------------------------------------------------

test('«Перевести на плагин»: the kit\'s automation off, one commit with the mark, the rule out and the setup in orca.yaml, pushed', async () => {
  const w = await world()
  const plan = await planMove(w.deps, w.project)
  assert.deepEqual(
    [plan.moved, plan.blocked, plan.automation, plan.entryRule, plan.rule, plan.setup.kind, plan.pending],
    [false, null, { name: NAME, found: true, enabled: true }, 'files', { kind: 'remove' }, 'add', false]
  )
  const answer = await runMove(w.deps, w.project, null)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual([answer.pushed, answer.automation, answer.rule, answer.setup], [true, 'disabled', 'remove', 'add'])
  // Orca switched the kit's automation of this project off, and only it.
  assert.deepEqual([automation(w, 'a1'), automation(w, 'a2')], [false, true])
  assert.deepEqual(w.o.callsOf('automation.update'), [{ automationId: 'a1', enabled: false }])
  // One commit on origin/master: the mark, the rule out of CLAUDE.md (AGENTS.md held only it), the setup in orca.yaml.
  const made = await moves(w)
  assert.equal(made.length, 1)
  assert.deepEqual(made[0].files, ['.agent-queue/config.json', 'AGENTS.md', 'CLAUDE.md', 'orca.yaml'])
  assert.ok(made[0].message.split('\n').includes(MOVE_TRAILER), made[0].message)
  assert.equal((JSON.parse((await originFile(w, CONFIG_PATH)) ?? '{}') as { plugin?: { queue?: string } }).plugin?.queue, 'plugin')
  assert.equal(await originFile(w, 'CLAUDE.md'), '# my-shop\n\nПроект магазина.\n')
  assert.equal(await originFile(w, 'AGENTS.md'), null)
  const yaml = (await originFile(w, ORCA_YAML)) ?? ''
  assert.equal(orcaSetup(yaml), 'composer install --no-interaction\ncp "$ORCA_ROOT_PATH"/.env .env')
  assert.ok(yaml.includes('setupAgentStartupPolicy: wait-for-setup'))
  // The main checkout is at that commit, with nothing left over.
  assert.equal((await w.b.git(w.b.main, 'status', '--porcelain')).trim(), '')
  assert.equal((await w.b.git(w.b.main, 'rev-parse', 'HEAD')).trim(), answer.commit)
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

  // 3. The commit is made, the push fails: origin has no mark, so the kit still leads; the plugin takes nothing.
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
  assert.equal((await w.b.git(w.b.main, 'status', '--porcelain')).trim(), '')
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

test('an open MVP: no move — the panel says why; nothing is switched off or committed', async () => {
  const w = await world()
  w.mvps = [12]
  const plan = await planMove(w.deps, w.project)
  assert.deepEqual(plan.blocked, { code: 'mvp', issues: [12] })
  const answer = await runMove(w.deps, w.project, null)
  assert.deepEqual(answer, { ok: false, error: { code: 'mvp', issues: [12] }, stage: 'automation' })
  assert.deepEqual([automation(w, 'a1'), (await moves(w)).length], [true, 0])
  assert.deepEqual(w.o.callsOf('automation.update'), [])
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

test('the server not proved here — not running, no Claude of the project connected, or the version not green: the plugin\'s file rule replaces the kit\'s', async () => {
  const w = await world({ proved: false, config: { worktree_setup: null } })
  const plan = await planMove(w.deps, w.project)
  assert.deepEqual(plan.rule, { kind: 'file', why: ['server', 'connect'], detail: null })
  assert.equal(plan.setup.kind, 'none')
  const answer = await runMove(w.deps, w.project, null)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual([answer.rule, answer.setup], ['file', 'none'])
  const made = await moves(w)
  assert.deepEqual(made[0].files, ['.agent-queue/config.json', 'AGENTS.md', 'CLAUDE.md'])
  for (const file of ['CLAUDE.md', 'AGENTS.md']) {
    const block = (fileBlock(await originFile(w, file), file) ?? '').trim()
    assert.ok(block.startsWith(RULE_MARK), `${file}: ${block.slice(0, 60)}`)
    assert.ok(!block.includes('agent-queue rule v12'))
  }
  assert.ok((await originFile(w, 'CLAUDE.md'))?.startsWith('# my-shop\n\nПроект магазина.\n'))
  // Running and connected, but its tag not green: the file rule still.
  const v = await world({ config: { worktree_setup: null } })
  v.runs = null
  assert.deepEqual((await planMove(v.deps, v.project)).rule, { kind: 'file', why: ['checks'], detail: 'нет тега v0.1.0' })
})

test('a Boost project (boost.json, no entry_rule): the guideline and its section in Boost\'s frame go', async () => {
  const framed = withBoostSection('# my-shop\n\n<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost.\n</laravel-boost-guidelines>\n', KIT)
  const w = await world({
    files: { 'boost.json': '{}\n', [GUIDELINE]: `${KIT}\n`, 'CLAUDE.md': framed, 'AGENTS.md': framed },
    config: { worktree_setup: null }
  })
  const plan = await planMove(w.deps, w.project)
  assert.deepEqual([plan.entryRule, plan.rule.kind], ['boost', 'remove'])
  const answer = await runMove(w.deps, w.project, null)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual((await moves(w))[0].files, ['.agent-queue/config.json', '.ai/guidelines/agent-queue.md', 'AGENTS.md', 'CLAUDE.md'])
  assert.equal(await originFile(w, GUIDELINE), null)
  for (const file of ['CLAUDE.md', 'AGENTS.md']) {
    const text = (await originFile(w, file)) ?? ''
    assert.equal(boostSection(text), null)
    assert.ok(text.includes('=== foundation rules ==='))
  }
})
