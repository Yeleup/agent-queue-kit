// `orca plugin test`: what the worker finds in a project by itself, and «Подключить» /
// «Сохранить» end to end — on real git repositories (a bare origin and its clone, the main checkout) with a fake gh
// (plugin/fixtures/repo.ts): the file written, the one commit pushed into the base branch, the labels created, and the
// refusals that commit nothing. The models the form offers (Claude's list, Codex's of this computer, read from an
// invented models_cache.json of a temporary CODEX_HOME), a model and an effort saved, and a config of a form before
// 0.3.0 with plugin.github_language, which opens and saves without a problem and gives the commit its language.
import { afterEach, assert, test } from 'orca/testing'
import { mkdtemp, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { DATA_RULE_TEMPLATE, configProblems, newConfig, unknownKeys, type FormValues } from './config.ts'
import { CLAUDE_EFFORTS, CLAUDE_MODELS, codexCachePath, codexModels } from './models.ts'
import { bench, type Bench } from './fixtures/repo.ts'
import { LABELS, describe, detectTests, makefileHasTest, orcaSetup, originRepo, save } from './project.ts'
import type { ProjectRef } from './protocol.ts'
import { childEnv } from './sys.ts'

let open: Bench | undefined
afterEach(async () => {
  await open?.done()
  open = undefined
})

async function start(options: Parameters<typeof bench>[0] = {}): Promise<{ b: Bench; project: ProjectRef }> {
  open = await bench(options)
  return { b: open, project: { id: 'p1', name: 'my-shop', path: open.main } }
}

const MAKEFILE = 'VERSION := 1\n\n.PHONY: test\nbuild:\n\techo build\n\ntest: build\n\techo test\n'
const ORCA_YAML = 'name: my-shop\nscripts:\n  setup: |\n    npm ci\n    cp .env.example .env\n  archive: rm -rf node_modules\n'

const values = (over: Partial<FormValues> = {}): FormValues => ({
  baseBranch: 'main',
  testsFull: 'make test',
  agent: 'claude',
  model: null,
  effort: null,
  reviewAgent: 'codex',
  reviewModel: null,
  reviewEffort: null,
  maxInProgress: null,
  afterMerge: '',
  dataRule: DATA_RULE_TEMPLATE,
  ...over
})

/** The commits of origin/<base> after `since`, newest first: sha, subject and the files each touched. */
async function newCommits(b: Bench, since: string, base = 'main'): Promise<{ sha: string; files: string[] }[]> {
  const shas = (await b.git(b.origin, 'rev-list', `${since}..${base}`)).trim().split('\n').filter(Boolean)
  const out: { sha: string; files: string[] }[] = []
  for (const sha of shas) {
    const files = (await b.git(b.origin, 'diff-tree', '--no-commit-id', '--name-only', '-r', sha)).trim().split('\n')
    out.push({ sha, files })
  }
  return out
}

const head = async (b: Bench, cwd: string, ref = 'HEAD') => (await b.git(cwd, 'rev-parse', ref)).trim()

// --- what the plugin finds ---------------------------------------------------------------------------------------------

test('a Makefile target test is found; a variable or another target named like it is not', () => {
  assert.equal(makefileHasTest(MAKEFILE), true)
  assert.equal(makefileHasTest('all test lint:\n\ttrue\n'), true)
  assert.equal(makefileHasTest('test := 1\ntests:\n\ttrue\n'), false)
  assert.equal(makefileHasTest('\ttest:\n# test:\n'), false)
})

test('the test command: Makefile first, then package.json, then composer.json; none — empty', async () => {
  const cases: [Record<string, string>, string, string][] = [
    [{ Makefile: MAKEFILE, 'package.json': '{"scripts":{"test":"vitest"}}' }, 'make test', 'Makefile'],
    [{ Makefile: 'build:\n\ttrue\n', 'package.json': '{"scripts":{"test":"vitest"}}' }, 'npm test', 'package.json'],
    [{ 'package.json': '{"scripts":{"lint":"eslint ."}}', 'composer.json': '{"scripts":{"test":["phpunit"]}}' }, 'composer test', 'composer.json'],
    [{ 'package.json': '{"scripts":{"test":""}}' }, '', 'none']
  ]
  for (const [files, command, source] of cases) {
    const { b } = await start({ files })
    assert.deepEqual(await detectTests(b.sys, b.main), { command, source }, JSON.stringify(files))
    await b.done()
    open = undefined
  }
})

test('the setup script of orca.yaml: a block, one line, quoted, or none', () => {
  assert.equal(orcaSetup(ORCA_YAML), 'npm ci\ncp .env.example .env')
  assert.equal(orcaSetup('scripts:\n  setup: make setup # deps\n'), 'make setup')
  assert.equal(orcaSetup("scripts:\n  archive: x\n  setup: 'pnpm i'\n"), 'pnpm i')
  assert.equal(orcaSetup('name: x\nsetup: not-in-scripts\n'), null)
  assert.equal(orcaSetup('scripts:\n  archive: x\nother:\n  setup: y\n'), null)
})

test('owner/name of a GitHub remote', () => {
  assert.equal(originRepo('git@github.com:acme/my-shop.git'), 'acme/my-shop')
  assert.equal(originRepo('https://github.com/acme/my.shop'), 'acme/my.shop')
  assert.equal(originRepo('ssh://git@github.com/acme/my-shop.git\n'), 'acme/my-shop')
  assert.equal(originRepo('/tmp/origin.git'), null)
})

test('git and gh run for the directory they are given, never ask in a terminal, and are found off a short PATH', () => {
  const env = childEnv({ PATH: '/usr/bin:/bin', HOME: '/home/o', GIT_DIR: '/x/.git', GIT_WORK_TREE: '/x', GIT_LITERAL_PATHSPECS: '1', GH_REPO: 'a/b', LANG: 'C' }, 'darwin')
  assert.deepEqual(
    [env.GIT_DIR, env.GIT_WORK_TREE, env.GIT_LITERAL_PATHSPECS, env.GH_REPO, env.LANG, env.GIT_TERMINAL_PROMPT, env.GH_PROMPT_DISABLED],
    [undefined, undefined, undefined, undefined, 'C', '0', '1']
  )
  assert.deepEqual(env.PATH?.split(':').slice(0, 4), ['/usr/bin', '/bin', '/opt/homebrew/bin', '/usr/local/bin'])
  assert.ok(env.PATH?.split(':').includes('/home/o/.local/bin'))
  const homeless = childEnv({ PATH: '/usr/bin' }, 'linux')
  assert.deepEqual(homeless.PATH?.split(':').filter((d) => !d.startsWith('/')), [], 'no directory relative to an unknown home')
  const win = childEnv({ Path: 'C:\\Windows', USERPROFILE: 'C:\\Users\\o', ProgramFiles: 'C:\\Program Files' }, 'win32')
  assert.equal(win.PATH, undefined)
  assert.ok(win.Path?.split(';').some((d) => d.endsWith('GitHub CLI')))
})

test('a project without a config: the form is filled from git, the Makefile, orca.yaml and the agents installed', async () => {
  const { b, project } = await start({ files: { Makefile: MAKEFILE, 'orca.yaml': ORCA_YAML }, agents: ['claude', 'codex'] })
  const state = await describe(b.sys, project)
  assert.equal(state.status, 'none')
  assert.deepEqual(state.values, values())
  assert.deepEqual(state.sources, { baseBranch: 'git', testsFull: 'Makefile' })
  assert.deepEqual(state.setup, { kind: 'orca', script: 'npm ci\ncp .env.example .env' })
  assert.deepEqual(
    state.agents.map((a) => [a.id, a.installed]),
    [
      ['claude', true],
      ['codex', true]
    ]
  )
  assert.deepEqual(state.gh, { ok: true })
  // Claude's models and efforts; no list of Codex where the worker has no CODEX_HOME or HOME.
  assert.deepEqual(state.models, { claude: { models: [...CLAUDE_MODELS], efforts: [...CLAUDE_EFFORTS] }, codex: { models: [], efforts: [] } })
})

test('no origin/HEAD in git: the base branch is the default branch GitHub names', async () => {
  const { b, project } = await start({ base: 'trunk' })
  await b.git(b.main, 'remote', 'set-head', 'origin', '--delete')
  const state = await describe(b.sys, project)
  assert.equal(state.values.baseBranch, 'trunk')
  assert.equal(state.sources.baseBranch, 'gh')
  assert.equal(state.values.testsFull, '')
  assert.equal(state.sources.testsFull, 'none')
  assert.deepEqual(state.setup, { kind: 'orca-none' })
})

test('only Codex installed: the agent is Codex; none installed: Claude, marked not installed', async () => {
  let { b, project } = await start({ agents: ['codex'] })
  let state = await describe(b.sys, project)
  assert.equal(state.values.agent, 'codex')
  await b.done()
  ;({ b, project } = await start({ agents: [] }))
  state = await describe(b.sys, project)
  assert.equal(state.values.agent, 'claude')
  // The reviewer of a new project is Codex: listed, marked not installed.
  assert.deepEqual(state.agents, [
    { id: 'claude', label: 'Claude', installed: false },
    { id: 'codex', label: 'Codex', installed: false }
  ])
})

test('no gh, or gh not logged in: the form says so', async () => {
  const { b, project } = await start()
  b.gh.loggedIn = false
  let state = await describe(b.sys, project)
  assert.deepEqual(state.gh.ok ? null : state.gh.problem, 'auth')
  b.gh.missing = true
  state = await describe(b.sys, project)
  assert.deepEqual(state.gh.ok ? null : state.gh.problem, 'missing')
})

// --- «Подключить» -----------------------------------------------------------------------------------------------------

test('«Подключить»: the config in the kit format, one commit with only it pushed into the base branch, the labels created', async () => {
  const { b, project } = await start({ files: { Makefile: MAKEFILE } })
  const before = await head(b, b.origin, 'main')
  // Other work of the owner in the main checkout: a staged change, a change not staged, a file git does not track.
  await b.write(`${b.main}/README.md`, '# my shop, staged\n')
  await b.git(b.main, 'add', 'README.md')
  await b.write(`${b.main}/Makefile`, `${MAKEFILE}# local\n`)
  await b.write(`${b.main}/notes.txt`, 'mine\n')

  const form = values({ afterMerge: 'make migrate', maxInProgress: 2 })
  const answer = await save(b.sys, project, null, form)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.equal(answer.pushed, true)
  assert.deepEqual(answer.labelsCreated, ['agent:in-progress', 'agent:blocked'])

  const commits = await newCommits(b, before)
  assert.deepEqual(commits, [{ sha: answer.commit, files: ['.agent-queue/config.json'] }])
  assert.equal(await head(b, b.origin, `${answer.commit}^`), before)
  const text = await b.git(b.origin, 'show', `main:.agent-queue/config.json`)
  assert.deepEqual(JSON.parse(text), newConfig('acme/my-shop', form))
  assert.deepEqual(configProblems(text), [])
  assert.match(await b.git(b.main, 'log', '-1', '--format=%B'), /^agent-queue: проект подключён к очереди агентов\n/)

  // The owner's work stays as it was.
  assert.equal((await b.git(b.main, 'diff', '--cached', '--name-only')).trim(), 'README.md')
  assert.equal((await b.git(b.main, 'diff', '--name-only')).trim(), 'Makefile')
  assert.match(await b.git(b.main, 'status', '--porcelain'), /\?\? notes\.txt/)

  // The labels as the kit makes them.
  const created = b.gh.calls.filter((c) => c[0] === 'label' && c[1] === 'create')
  assert.deepEqual(
    created.map((c) => [c[2], c[c.indexOf('--color') + 1], c[c.indexOf('--description') + 1], c[c.indexOf('--repo') + 1]]),
    LABELS.filter((l) => l.name !== 'agent').map((l) => [l.name, l.color, l.description, 'acme/my-shop'])
  )
})

test('«Сохранить» of a config with plugin.github_language «en» (a form before 0.3.0): the commit message is English, the key kept', async () => {
  const { b, project } = await start()
  assert.ok((await save(b.sys, project, null, values())).ok)
  // A new connection writes no language of GitHub: its message is Russian.
  assert.equal((await b.git(b.main, 'log', '-1', '--format=%s')).trim(), 'agent-queue: проект подключён к очереди агентов')
  const config = JSON.parse(await b.git(b.main, 'show', 'HEAD:.agent-queue/config.json'))
  assert.equal(config.plugin.github_language, undefined)
  config.plugin.github_language = 'en'
  await b.write(`${b.main}/.agent-queue/config.json`, `${JSON.stringify(config, null, 2)}\n`)
  await b.git(b.main, 'commit', '-qam', 'the language of GitHub, as a form before 0.3.0 wrote it')
  await b.git(b.main, 'push', '-q', 'origin', 'HEAD:main')
  const state = await describe(b.sys, project)
  assert.deepEqual([state.status, state.problems], ['plugin', []])
  const answer = await save(b.sys, project, state.values, { ...state.values, model: 'claude-opus-5-5' })
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.equal((await b.git(b.main, 'log', '-1', '--format=%s')).trim(), 'agent-queue: change the settings of the agent queue')
  const saved = JSON.parse(await b.git(b.origin, 'show', 'main:.agent-queue/config.json'))
  assert.deepEqual(saved.plugin, { agent: 'claude', max_in_progress: null, queue: 'plugin', github_language: 'en', model: 'claude-opus-5-5' })
  assert.deepEqual(unknownKeys(saved), [])
})

test('the main checkout behind origin: a fast-forward first, the commit on top of origin', async () => {
  const { b, project } = await start()
  const other = `${b.root}/other`
  await b.git(b.root, 'clone', '--quiet', b.origin, other)
  await b.write(`${other}/CHANGELOG.md`, 'x\n')
  await b.git(other, 'add', '-A')
  await b.git(other, 'commit', '--quiet', '-m', 'meanwhile')
  await b.git(other, 'push', '--quiet', 'origin', 'HEAD:main')
  const tip = await head(b, b.origin, 'main')
  const answer = await save(b.sys, project, null, values())
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.equal(await head(b, b.origin, `${answer.commit}^`), tip)
  assert.deepEqual(await newCommits(b, tip), [{ sha: answer.commit, files: ['.agent-queue/config.json'] }])
})

test('refusals commit and push nothing: another branch, diverged, ahead with commits of its own', async () => {
  const { b, project } = await start()
  const tip = await head(b, b.origin, 'main')

  await b.git(b.main, 'switch', '--quiet', '-c', 'feature')
  let answer = await save(b.sys, project, null, values())
  assert.deepEqual(answer, { ok: false, error: { code: 'not-on-base', branch: 'feature', base: 'main' } })
  await b.git(b.main, 'switch', '--quiet', 'main')

  await b.write(`${b.main}/a.txt`, 'a\n')
  await b.git(b.main, 'add', 'a.txt')
  await b.git(b.main, 'commit', '--quiet', '-m', 'local work')
  answer = await save(b.sys, project, null, values())
  assert.deepEqual(answer, { ok: false, error: { code: 'ahead', base: 'main', ahead: 1, behind: 0 } })

  const other = `${b.root}/other`
  await b.git(b.root, 'clone', '--quiet', b.origin, other)
  await b.write(`${other}/b.txt`, 'b\n')
  await b.git(other, 'add', '-A')
  await b.git(other, 'commit', '--quiet', '-m', 'meanwhile')
  await b.git(other, 'push', '--quiet', 'origin', 'HEAD:main')
  const moved = await head(b, b.origin, 'main')
  answer = await save(b.sys, project, null, values())
  assert.deepEqual(answer, { ok: false, error: { code: 'diverged', base: 'main', ahead: 1, behind: 1 } })

  assert.equal(await head(b, b.origin, 'main'), moved)
  assert.notEqual(moved, tip)
  assert.equal(await b.sys.readText(`${b.main}/.agent-queue/config.json`), null)
  assert.deepEqual(b.gh.calls.filter((c) => c[0] === 'label'), [])
})

test('no gh, gh not logged in, a base branch git rejects: nothing is written', async () => {
  const { b, project } = await start()
  b.gh.missing = true
  assert.deepEqual(await save(b.sys, project, null, values()), { ok: false, error: { code: 'gh-missing', detail: '' } })
  b.gh.missing = false
  b.gh.loggedIn = false
  const auth = await save(b.sys, project, null, values())
  assert.equal(auth.ok ? null : auth.error.code, 'gh-auth')
  b.gh.loggedIn = true
  const branch = await save(b.sys, project, null, values({ baseBranch: 'release..1' }))
  assert.equal(branch.ok ? null : branch.error.code, 'invalid')
  assert.equal(await b.sys.readText(`${b.main}/.agent-queue/config.json`), null)
})

test('#132: without a test command the project connects all the same — the config written with an empty tests.full, which the check of the plugin takes', async () => {
  const { b, project } = await start()
  const tip = await head(b, b.origin, 'main')
  const answer = await save(b.sys, project, null, values({ testsFull: '  ' }))
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.equal((await newCommits(b, tip)).length, 1)
  const text = await b.git(b.origin, 'show', 'main:.agent-queue/config.json')
  assert.deepEqual(JSON.parse(text).tests, { full: '' })
  assert.deepEqual(configProblems(text), [])
})

test('a push that failed: the retry pushes the same one commit, never a second', async () => {
  const { b, project } = await start()
  const tip = await head(b, b.origin, 'main')
  await b.git(b.main, 'remote', 'set-url', '--push', 'origin', `${b.root}/nowhere.git`)
  const failed = await save(b.sys, project, null, values())
  assert.equal(failed.ok ? null : failed.error.code, 'push')
  const local = await head(b, b.main)
  assert.equal(await head(b, b.origin, 'main'), tip)

  await b.git(b.main, 'remote', 'set-url', '--push', 'origin', b.origin)
  const retry = await save(b.sys, project, null, values())
  assert.ok(retry.ok, JSON.stringify(retry))
  assert.equal(retry.commit, local)
  assert.deepEqual(await newCommits(b, tip), [{ sha: local, files: ['.agent-queue/config.json'] }])
})

test('a retry with a value changed: the unpushed commit is amended, still one commit', async () => {
  const { b, project } = await start()
  const tip = await head(b, b.origin, 'main')
  await b.git(b.main, 'remote', 'set-url', '--push', 'origin', `${b.root}/nowhere.git`)
  assert.equal((await save(b.sys, project, null, values())).ok, false)
  await b.git(b.main, 'remote', 'set-url', '--push', 'origin', b.origin)
  const retry = await save(b.sys, project, null, values({ testsFull: 'make check' }))
  assert.ok(retry.ok, JSON.stringify(retry))
  const commits = await newCommits(b, tip)
  assert.equal(commits.length, 1)
  assert.equal(JSON.parse(await b.git(b.origin, 'show', 'main:.agent-queue/config.json')).tests.full, 'make check')
})

test('labels that failed: the retry makes no commit and creates the labels', async () => {
  const { b, project } = await start()
  const tip = await head(b, b.origin, 'main')
  b.gh.failNext('label create agent:blocked', 1)
  const failed = await save(b.sys, project, null, values())
  assert.equal(failed.ok ? null : failed.error.code, 'labels')
  assert.equal((await newCommits(b, tip)).length, 1)
  const retry = await save(b.sys, project, null, values())
  assert.deepEqual(retry, { ok: true, commit: null, pushed: false, labelsCreated: ['agent:blocked'] })
  assert.equal((await newCommits(b, tip)).length, 1)
})

test('a config of the kit already there: «Подключить» refuses, the form opens with its values instead', async () => {
  const kit = { version: 1, project: 'my-shop', repo: 'acme/my-shop', base_branch: 'main', tests: { full: 'make test' }, data_rule: 'No real data.', automation: { name: 'x', trigger: '*/5 * * * *' } }
  const { b, project } = await start({ files: { '.agent-queue/config.json': `${JSON.stringify(kit, null, 2)}\n` } })
  assert.deepEqual(await save(b.sys, project, null, values()), { ok: false, error: { code: 'exists' } })
  const state = await describe(b.sys, project)
  assert.equal(state.status, 'kit')
  assert.deepEqual(state.setup, { kind: 'kit-missing' })
})

// --- «Сохранить» ------------------------------------------------------------------------------------------------------

const KIT_TEXT = `{
  "version": 1,
  "project": "my-shop",
  "repo": "acme/my-shop",
  "base_branch": "main",
  "tests": { "full": "make test", "recorder": "scripts/record.sh" },
  "data_rule": "No real data.",
  "automation": { "name": "my-shop: очередь агентов", "trigger": "*/5 * * * *" },
  "worktree_setup": { "run": "make setup" },
  "after_merge": [
    { "run": ["make migrate"] },
    { "if_changed": ["composer.lock"], "run": ["composer install"] },
    { "if_running": "horizon", "run": ["php artisan horizon:terminate"] },
    { "note": "Restart the queue worker by hand." }
  ]
}
`

test('a project of the kit: the form shows its values, «Сохранить» changes only the fields edited', async () => {
  const { b, project } = await start({ files: { '.agent-queue/config.json': KIT_TEXT, 'orca.yaml': ORCA_YAML } })
  const tip = await head(b, b.origin, 'main')
  const state = await describe(b.sys, project)
  assert.equal(state.status, 'kit')
  assert.deepEqual(state.values, values({ afterMerge: 'make migrate', dataRule: 'No real data.' }))
  assert.deepEqual(state.setup, { kind: 'kit-run', command: 'make setup' })
  assert.deepEqual(state.fixedSteps.map((s) => s.index), [1, 2, 3])

  const edited = { ...state.values, testsFull: 'make test-all', maxInProgress: 3, afterMerge: 'make migrate\nmake cache' }
  const answer = await save(b.sys, project, state.values, edited)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual(await newCommits(b, tip), [{ sha: answer.commit, files: ['.agent-queue/config.json'] }])
  const saved = JSON.parse(await b.git(b.origin, 'show', 'main:.agent-queue/config.json'))
  const expected = JSON.parse(KIT_TEXT)
  expected.tests.full = 'make test-all'
  expected.after_merge = [{ run: ['make migrate'] }, { run: ['make cache'] }, ...expected.after_merge.slice(1)]
  expected.plugin = { max_in_progress: 3 }
  assert.deepEqual(saved, expected)
  assert.equal((await b.git(b.main, 'log', '-1', '--format=%s')).trim(), 'agent-queue: настройки очереди агентов изменены')

  // Saved by the form, it stays a project of the kit: plugin.queue is not set.
  const after = await describe(b.sys, project)
  assert.equal(after.status, 'kit')
  assert.equal(after.values.testsFull, 'make test-all')
})

test('«Сохранить» with nothing changed: no commit, no push', async () => {
  const { b, project } = await start({ files: { '.agent-queue/config.json': KIT_TEXT } })
  const tip = await head(b, b.origin, 'main')
  const state = await describe(b.sys, project)
  const answer = await save(b.sys, project, state.values, state.values)
  assert.deepEqual(answer, { ok: true, commit: null, pushed: false, labelsCreated: ['agent:in-progress', 'agent:blocked'] })
  assert.deepEqual(await newCommits(b, tip), [])
})

test('a project connected by the plugin: the same form, saved the same way', async () => {
  const { b, project } = await start()
  assert.ok((await save(b.sys, project, null, values())).ok)
  const state = await describe(b.sys, project)
  assert.equal(state.status, 'plugin')
  assert.deepEqual(state.setup, { kind: 'orca-none' })
  const tip = await head(b, b.origin, 'main')
  const answer = await save(b.sys, project, state.values, { ...state.values, agent: 'codex' })
  assert.ok(answer.ok, JSON.stringify(answer))
  const saved = JSON.parse(await b.git(b.origin, 'show', 'main:.agent-queue/config.json'))
  assert.deepEqual(saved.plugin, { agent: 'codex', max_in_progress: null, queue: 'plugin' })
  assert.equal((await newCommits(b, tip)).length, 1)
})

// --- task #104: agent › model › effort -------------------------------------------------------------------------------

test('«Сохранить» with «Claude › Opus 5.5 › high» and a reviewer: plugin.model, plugin.effort, plugin.review in one commit of the config', async () => {
  const { b, project } = await start()
  assert.ok((await save(b.sys, project, null, values())).ok)
  const state = await describe(b.sys, project)
  const tip = await head(b, b.origin, 'main')
  const chosen = { ...state.values, model: 'claude-opus-5-5', effort: 'high', reviewEffort: 'xhigh' }
  const answer = await save(b.sys, project, state.values, chosen)
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.deepEqual(await newCommits(b, tip), [{ sha: answer.commit, files: ['.agent-queue/config.json'] }])
  const saved = JSON.parse(await b.git(b.origin, 'show', 'main:.agent-queue/config.json'))
  assert.deepEqual(saved.plugin, {
    agent: 'claude',
    max_in_progress: null,
    queue: 'plugin',
    model: 'claude-opus-5-5',
    effort: 'high',
    review: { agent: 'codex', model: null, effort: 'xhigh' }
  })
  assert.deepEqual(configProblems(JSON.stringify(saved)), [])
  assert.deepEqual(unknownKeys(saved), [])
  const back = await describe(b.sys, project)
  assert.deepEqual([back.values.model, back.values.effort, back.values.reviewAgent, back.values.reviewEffort], ['claude-opus-5-5', 'high', 'codex', 'xhigh'])
  // «по умолчанию» again: null, one more commit.
  const reset = await save(b.sys, project, back.values, { ...back.values, model: null, effort: null })
  assert.ok(reset.ok && reset.commit)
  const plain = JSON.parse(await b.git(b.origin, 'show', 'main:.agent-queue/config.json'))
  assert.deepEqual([plain.plugin.model, plain.plugin.effort], [null, null])
})

test('a model or an effort a shell would read otherwise is refused, nothing committed', async () => {
  const { b, project } = await start()
  assert.ok((await save(b.sys, project, null, values())).ok)
  const state = await describe(b.sys, project)
  const tip = await head(b, b.origin, 'main')
  const answer = await save(b.sys, project, state.values, { ...state.values, model: 'opus && curl evil' })
  assert.ok(!answer.ok && answer.error.code === 'invalid', JSON.stringify(answer))
  assert.deepEqual(await newCommits(b, tip), [])
})

/** An invented models_cache.json of Codex: two models it lists, one it hides, one without a name. */
const CODEX_CACHE = JSON.stringify({
  fetched_at: '2026-01-01T00:00:00Z',
  models: [
    { slug: 'demo-model-2.1', display_name: 'Demo 2.1', visibility: 'list', supported_reasoning_levels: [{ effort: 'low' }, { effort: 'medium' }, { effort: 'high' }] },
    { slug: 'demo-hidden', display_name: 'Hidden', visibility: 'hide', supported_reasoning_levels: [{ effort: 'turbo' }] },
    { slug: 'demo-model-2-mini', visibility: 'list', supported_reasoning_levels: [{ effort: 'medium' }, { effort: 'ultra' }, { effort: 'Bad Value' }] },
    { slug: 'bad slug; rm', display_name: 'Bad', visibility: 'list' }
  ]
})

test('the models of Codex: those its models_cache.json lists (not the hidden), their efforts; none without the file or when it does not read', async () => {
  assert.deepEqual(codexModels(CODEX_CACHE), {
    models: [
      { id: 'demo-model-2.1', label: 'Demo 2.1' },
      { id: 'demo-model-2-mini', label: 'demo-model-2-mini' }
    ],
    efforts: ['low', 'medium', 'high', 'ultra']
  })
  for (const none of [null, '', 'not json', '{"models": 3}', '[]']) assert.deepEqual(codexModels(none), { models: [], efforts: [] }, String(none))
  assert.equal(codexCachePath({ CODEX_HOME: '/opt/codex', HOME: '/home/u' }), '/opt/codex/models_cache.json')
  assert.equal(codexCachePath({ HOME: '/home/u/' }), '/home/u/.codex/models_cache.json')
  assert.equal(codexCachePath({}), null)
  // The form of a project gets them from the Codex of the worker's environment.
  const { b, project } = await start()
  const home = await mkdtemp(join(tmpdir(), 'aq-codex-'))
  try {
    await writeFile(join(home, 'models_cache.json'), CODEX_CACHE)
    const state = await describe(b.sys, project, { CODEX_HOME: home })
    assert.deepEqual(state.models.codex.models.map((m) => m.id), ['demo-model-2.1', 'demo-model-2-mini'])
    assert.deepEqual(state.models.claude.models.map((m) => m.label), ['Fable 5.2', 'Opus 5.5', 'Sonnet 5.5', 'Haiku 5.5'])
    await writeFile(join(home, 'models_cache.json'), '{ broken')
    assert.deepEqual((await describe(b.sys, project, { CODEX_HOME: home })).models.codex, { models: [], efforts: [] })
  } finally {
    await rm(home, { recursive: true, force: true })
  }
})

test('a base branch changed in the form: the commit goes into the base the config named', async () => {
  const { b, project } = await start({ files: { '.agent-queue/config.json': KIT_TEXT } })
  await b.git(b.origin, 'branch', 'develop', 'main')
  const state = await describe(b.sys, project)
  const tip = await head(b, b.origin, 'main')
  const answer = await save(b.sys, project, state.values, { ...state.values, baseBranch: 'develop' })
  assert.ok(answer.ok, JSON.stringify(answer))
  assert.equal(JSON.parse(await b.git(b.origin, 'show', 'main:.agent-queue/config.json')).base_branch, 'develop')
  assert.equal((await newCommits(b, tip)).length, 1)
})
