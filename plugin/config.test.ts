// `orca plugin test`: the config of the queue as the plugin reads and writes it. The schema check finds in every config
// of plugin/fixtures/configs.json exactly its problems and warnings (the key autopilot of the kit's MVP is accepted and
// not looked into); a new connection writes a config the check takes; a change rewrites only its own fields.
import { assert, test } from 'orca/testing'
import { readFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import {
  AUTOMATION_TRIGGER,
  DATA_RULE_TEMPLATE,
  afterMergeWith,
  applied,
  branchProblem,
  changedText,
  changesOf,
  configProblems,
  configText,
  formOf,
  newConfig,
  projectName,
  unknownKeys,
  type FormValues,
  type Json
} from './config.ts'

type Case = { name: string; config?: Json; text?: string; problems: string[]; warnings: string[] }
const cases = async (): Promise<Case[]> =>
  JSON.parse(await readFile(fileURLToPath(new URL('./fixtures/configs.json', import.meta.url)), 'utf8')) as Case[]

const values = (over: Partial<FormValues> = {}): FormValues => ({
  baseBranch: 'main',
  testsFull: 'make test',
  agent: 'claude',
  maxInProgress: null,
  afterMerge: '',
  dataRule: '',
  githubLanguage: 'ru',
  ...over
})

test('the schema check finds exactly the problems and unknown keys of each fixture, in its words and order', async () => {
  const all = await cases()
  assert.ok(all.length >= 15, 'the fixture holds the cases')
  for (const c of all) {
    const text = c.text ?? JSON.stringify(c.config, null, 2)
    assert.deepEqual(configProblems(text), c.problems, c.name)
    let parsed: Json | undefined
    try {
      parsed = JSON.parse(text) as Json
    } catch {
      parsed = undefined
    }
    if (parsed !== undefined) assert.deepEqual(unknownKeys(parsed), c.warnings, `${c.name}: unknown keys`)
  }
})

test('a new connection writes the config of the fixture: the kit takes it, the plugin keys are known', async () => {
  const config = newConfig('acme/my-shop', values({ afterMerge: 'make migrate\n' }))
  const fixture = (await cases()).find((c) => c.name === 'the config a new connection writes')
  assert.deepEqual(config, fixture?.config)
  assert.deepEqual(configProblems(configText(config)), [])
  assert.deepEqual(unknownKeys(config), [])
})

test('a new connection: the project name by the rule of init, the data rule of the template when none is written', () => {
  const config = newConfig('Acme/My_Shop.Web 2', values({ dataRule: '   ', maxInProgress: 3, githubLanguage: 'en', agent: 'codex' }))
  assert.equal(config.project, 'my-shop-web-2')
  assert.deepEqual(config.automation, { name: 'my-shop-web-2: очередь агентов', trigger: '*/5 * * * *' })
  assert.equal(config.data_rule, DATA_RULE_TEMPLATE)
  assert.deepEqual(config.after_merge, [])
  assert.deepEqual(config.plugin, { agent: 'codex', max_in_progress: 3, github_language: 'en', queue: 'plugin' })
  assert.equal(newConfig('o/p', values({ dataRule: 'Only invented names.' })).data_rule, 'Only invented names.')
})

test('the data rule and the trigger of a new connection are those of the fixture of a new connection', async () => {
  const fixture = (await cases()).find((c) => c.name === 'the config a new connection writes')?.config as { data_rule: string; automation: { trigger: string } }
  assert.equal(DATA_RULE_TEMPLATE, fixture.data_rule)
  assert.equal(AUTOMATION_TRIGGER, fixture.automation.trigger)
})

test('the key autopilot of the kit\'s MVP: no problem and no warning, whatever it holds', () => {
  for (const autopilot of [{ app: { up: 'make up', url: 'http://127.0.0.1:8080', down: 'make down' } }, { app: 'x', mode: 1 }, 'on', null, [1, '\u0001']]) {
    const config = { version: 1, project: 'p', repo: 'o/p', tests: { full: 't' }, data_rule: 'd', automation: { name: 'n', trigger: '* * * * *' }, autopilot }
    assert.deepEqual(configProblems(JSON.stringify(config)), [], JSON.stringify(autopilot))
    assert.deepEqual(unknownKeys(config as Json), [], JSON.stringify(autopilot))
  }
})

test('projectName: lower case, runs of other characters a single dash, no dash at the ends', () => {
  assert.equal(projectName('satu-plus'), 'satu-plus')
  assert.equal(projectName('My Shop'), 'my-shop')
  assert.equal(projectName('--Über_App.v2'), 'ber-app-v2')
  assert.equal(projectName('___'), '')
})

test('branchProblem: what git check-ref-format --branch refuses among the names of the kit pattern', () => {
  for (const ok of ['master', 'main', 'release/1.2', 'team/dev-x']) assert.equal(branchProblem(ok), false, ok)
  for (const bad of ['', '-x', 'a b', 'a..b', 'a//b', 'a/', 'a.', 'x.lock', 'a/.b', 'HEAD']) assert.equal(branchProblem(bad), true, bad)
})

test('the form reads a config: defaults for what it lacks, simple steps as lines, the others as they are', async () => {
  const kit = (await cases()).find((c) => c.name === 'a project of the kit, edited by the form')
  const { values: v, fixedSteps } = formOf(kit?.config ?? null)
  assert.deepEqual(v, {
    baseBranch: 'master',
    testsFull: 'make test-worktree',
    agent: 'codex',
    maxInProgress: 2,
    afterMerge: 'make migrate',
    dataRule: 'No real data.\nNever.',
    githubLanguage: 'en'
  })
  assert.deepEqual(
    fixedSteps.map((s) => s.index),
    [1, 2, 3]
  )
  const bare = formOf({ version: 1 }).values
  assert.equal(bare.agent, 'claude')
  assert.equal(bare.maxInProgress, null)
  assert.equal(bare.githubLanguage, 'ru')
  // A command over two lines is no simple step: the form shows it as it is.
  assert.equal(formOf({ after_merge: [{ run: ['a\nb'] }, { run: ['c', 'd'] }] }).values.afterMerge, 'c\nd')
})

test('after_merge: the simple steps become one step per line, in the place of the first one; the others stay', () => {
  const current: Json = [{ note: 'n' }, { run: ['a'] }, { run: ['b'], if_changed: ['x'] }, { run: ['c', 'd'] }]
  assert.deepEqual(afterMergeWith(current, ' e \n\n f'), [{ note: 'n' }, { run: ['e'] }, { run: ['f'] }, { run: ['b'], if_changed: ['x'] }])
  assert.deepEqual(afterMergeWith(current, ''), [{ note: 'n' }, { run: ['b'], if_changed: ['x'] }])
  assert.deepEqual(afterMergeWith([{ note: 'n' }], 'x'), [{ note: 'n' }, { run: ['x'] }])
})

test('a saved form changes only the fields the owner changed; the rest of the text stays byte for byte', async () => {
  const kitConfig = (await cases()).find((c) => c.name === 'a project of the kit, edited by the form')?.config ?? null
  const before = formOf(kitConfig).values
  // Compact objects, a key order of its own and a long line, as the kit's own config is written.
  const src = `{
  "version": 1,
  "project": "satu-plus",
  "repo": "acme/satu-plus",
  "tests": { "full": "make test-worktree", "filtered": "make test-worktree f=<Name>" },
  "data_rule": "No real data.\\nNever.",
  "automation": { "name": "satu-plus: очередь агентов", "trigger": "*/5 * * * *" },
  "after_merge": [
    { "run": ["make migrate"] },
    { "if_changed": ["package.json"], "run": ["npm ci"] }
  ],
  "worktree_setup": {"run": "make setup"}
}
`
  assert.deepEqual(changesOf(JSON.parse(src) as Json, formOf(JSON.parse(src) as Json).values, formOf(JSON.parse(src) as Json).values), [])
  const after = { ...formOf(JSON.parse(src) as Json).values, testsFull: 'make test', maxInProgress: 2 }
  const changes = changesOf(JSON.parse(src) as Json, formOf(JSON.parse(src) as Json).values, after)
  assert.deepEqual(changes, [
    [['tests', 'full'], 'make test'],
    [['plugin', 'max_in_progress'], 2]
  ])
  const out = changedText(src, changes)
  assert.equal(
    out,
    src
      .replace('{ "full": "make test-worktree",', '{ "full": "make test",')
      .replace('"worktree_setup": {"run": "make setup"}\n', '"worktree_setup": {"run": "make setup"},\n  "plugin": {\n    "max_in_progress": 2\n  }\n')
  )
  assert.deepEqual(configProblems(out), [])
  // No queue key for a project of the kit: saving its form keeps it on the kit.
  assert.equal((JSON.parse(out) as { plugin: Record<string, Json> }).plugin.queue, undefined)
  // after_merge rewritten, the conditional step kept after the new simple ones.
  const steps = changedText(src, changesOf(JSON.parse(src) as Json, formOf(JSON.parse(src) as Json).values, { ...after, testsFull: 'make test-worktree', maxInProgress: null, afterMerge: 'make migrate\nmake cache' }))
  assert.deepEqual((JSON.parse(steps) as { after_merge: Json }).after_merge, [
    { run: ['make migrate'] },
    { run: ['make cache'] },
    { if_changed: ['package.json'], run: ['npm ci'] }
  ])
  assert.ok(steps.includes('"worktree_setup": {"run": "make setup"}'), 'worktree_setup as written')
  assert.ok(before.testsFull.length > 0)
})

test('a key added into an existing object, and a cleared data rule back to the template', () => {
  const src = '{\n  "version": 1,\n  "plugin": { "agent": "codex" },\n  "data_rule": "x"\n}\n'
  const out = changedText(src, [
    [['plugin', 'github_language'], 'en'],
    [['data_rule'], DATA_RULE_TEMPLATE]
  ])
  assert.equal(out, `{\n  "version": 1,\n  "plugin": { "agent": "codex", "github_language": "en" },\n  "data_rule": ${JSON.stringify(DATA_RULE_TEMPLATE)}\n}\n`)
  assert.deepEqual(applied(JSON.parse(src) as Json, [[['plugin', 'agent'], 'claude']]), { version: 1, plugin: { agent: 'claude' }, data_rule: 'x' })
  const cleared = changesOf({ data_rule: 'x' }, values({ dataRule: 'x' }), values({ dataRule: '' }))
  assert.deepEqual(cleared, [[['data_rule'], DATA_RULE_TEMPLATE]])
})
