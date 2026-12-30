// `orca plugin test`: the consent to the setup of a project on this computer (task #144). The consents in the plugin's
// storage; the text the consent covers (the script and `defaultTabs` of orca.yaml of the base branch); the lines of
// Orca's CLI; whether a task's workspace is empty, on real git repositories in a temporary folder; and the queue with
// the consent: the tasks of a project never prepared here wait for it, after it Orca's CLI makes their workspaces with
// the setup run — the agent after the setup —, a task Orca did not prepare goes on once its empty workspace is removed,
// a workspace with work is kept, a skip after the consent stops the task with the advice on the settings of the project.
//
// GitHub, git of the queue and Orca are stand-ins (plugin/fixtures/github.ts, plugin/fixtures/orca.ts); the issues,
// names, scripts and computers are invented.
import { assert, test } from 'orca/testing'
import { mkdtemp, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import {
  APPROVALS_KEY,
  approvalOf,
  approvalText,
  approvalsOf,
  approve,
  baseSetup,
  closeCommand,
  createCommand,
  defaultTabsOf,
  placeState,
  readApproval,
  removeCommand,
  skippedAfter,
  withConsent
} from './consent.ts'
import { configOf, fakeGit, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { ORCA_PASSED, ORCA_WAIT, fakeOrca, type FakeOrca } from './fixtures/orca.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED, mayTakeNew, type GhIssue } from './queue.ts'
import { LABEL_READINESS, READINESS_KEY, holding, setupSeenKey, type Verdict } from './readiness.ts'
import { nodeSys } from './sys.ts'
import { CLI_LIMITS, Runs, keptPlaceText, promptOf, removedPlaceText, runKey, setupSkippedText, type Run } from './take.ts'

const Q = LABEL_QUEUED
const A = LABEL_ACTIVE
const B = LABEL_BLOCKED
const MAIN = '/work/my-shop'
const WT = '/work/wt'
const PROJECT = { id: 'p1', name: 'my-shop', path: MAIN }
const NOW = Date.parse('2026-12-22T09:00:00Z')
const MIN = 60_000
/** orca.yaml whose setup Orca runs before the agent (`wait-for-setup`), and one whose agent starts beside it. */
const WAITS = 'scripts:\n  setup: |\n    make worktree-setup\nsetupAgentStartupPolicy: wait-for-setup\n'
const BESIDE = 'scripts:\n  setup: |\n    make worktree-setup\n'
/** The task file as the plugin names it: with the separators of this system (`\\` on Windows). */
const FILE = (n: number) => join(`${MAIN}/.git`, 'agent-queue', `issue-${n}`, 'task.md')

// --- the consents in the plugin's storage ----------------------------------------------------------------------------

const store = () => {
  const data: Record<string, unknown> = {}
  return {
    data,
    get: async (key: string) => data[key] ?? null,
    set: async (key: string, value: never) => {
      data[key] = JSON.parse(JSON.stringify(value))
    }
  }
}

test('#144: the consent is kept per project on this computer: the first press keeps its time, another project has none; a skip after it is kept and cleared; junk is no consent', async () => {
  const s = store()
  assert.equal(await readApproval(s, 'p1'), null)
  assert.deepEqual(await approve(s, 'p1', 1000), { at: 1000 })
  assert.deepEqual(await approve(s, 'p1', 2000), { at: 1000 })
  assert.equal(await readApproval(s, 'p2'), null)
  await skippedAfter(s, 'p1', { number: 44, at: 3000 })
  assert.deepEqual(await readApproval(s, 'p1'), { at: 1000, skipped: { number: 44, at: 3000 } })
  // A press again clears nothing of the skip: only a setup that passed does.
  assert.deepEqual(await approve(s, 'p1', 4000), { at: 1000 })
  await skippedAfter(s, 'p1', null)
  assert.deepEqual(await readApproval(s, 'p1'), { at: 1000 })
  // A skip of a project without the consent is not recorded.
  await skippedAfter(s, 'p2', { number: 50, at: 5000 })
  assert.equal(await readApproval(s, 'p2'), null)
  // Two presses at once lose none.
  await Promise.all([approve(s, 'p3', 6000), approve(s, 'p4', 7000)])
  assert.deepEqual(Object.keys(s.data[APPROVALS_KEY] as object).sort(), ['p1', 'p3', 'p4'])
  for (const junk of [null, 'да', [1], { p1: true }, { p1: { at: '1' } }]) assert.equal(approvalOf(junk, 'p1'), null, JSON.stringify(junk))
  assert.deepEqual(approvalsOf({ p1: { at: 5, skipped: { number: 'x' } }, p2: 7 }), { p1: { at: 5 } })
})

const verdict = (reasons: Verdict['project']['reasons']): Verdict => ({
  at: NOW,
  computer: { mark: 'ok', reasons: ['git, gh и агент на месте'] },
  mcp: { mark: 'ok', reasons: ['серверы отвечают'] },
  project: { projectId: 'p1', name: 'my-shop', path: MAIN, reasons }
})
const SKIP = { mark: 'bad' as const, text: 'Orca здесь не запускает подготовку: пропустила её у задачи #44 в 09:16 (в orca.yaml она есть). Проверьте в настройках проекта в Orca, что подготовка запускается', source: 'computer' as const }
const POLICY = { mark: 'bad' as const, text: 'Orca здесь не запускает подготовку: setupRunPolicy проекта — skip-by-default', source: 'computer' as const }
const BASE = { mark: 'bad' as const, text: 'Тесты рабочего места идут в базу основной копии', source: 'project' as const }

test('#144, пункт 13: after the consent neither a skip before it nor setupRunPolicy is a ✗ of a saved verdict — the other ✗ stay; a skip after the consent is a ✗ again', () => {
  const v = verdict([SKIP, POLICY, BASE])
  assert.deepEqual(holding(withConsent(v, null)).map((r) => r.text), [SKIP.text, POLICY.text, BASE.text])
  assert.deepEqual(holding(withConsent(v, { at: NOW })).map((r) => r.text), [BASE.text])
  assert.deepEqual(holding(withConsent(verdict([SKIP, POLICY]), { at: NOW })), [])
  assert.deepEqual(holding(withConsent(v, { at: NOW, skipped: { number: 46, at: NOW + MIN } })).map((r) => r.text), [SKIP.text, POLICY.text, BASE.text])
  // A ⚠ with the same words is no ✗ either way: it stays.
  const warn = verdict([{ ...SKIP, mark: 'warn' }])
  assert.deepEqual(withConsent(warn, { at: NOW }), warn)
  assert.equal(withConsent(null, { at: NOW }), null)
})

// --- the text the consent covers ----------------------------------------------------------------------------------------

test('#144: the consent shows the script of scripts.setup and each command of defaultTabs under «# defaultTabs[n] <title>», as Orca asks to approve them; a tab without a command keeps its number', () => {
  const yaml = [
    'scripts:',
    '  setup: |',
    '    cp .env.example .env',
    '    make worktree-setup',
    'defaultTabs:',
    '  - title: Сервер',
    '    command: make dev',
    '    color: green',
    '  - title: "Пустая"',
    '  - command: |',
    '      docker compose logs -f app',
    '      echo done',
    'other: 1'
  ].join('\n')
  assert.deepEqual(defaultTabsOf(yaml), [
    { title: 'Сервер', command: 'make dev' },
    { title: 'Пустая', command: null },
    { title: null, command: 'docker compose logs -f app\necho done' }
  ])
  assert.equal(
    approvalText('cp .env.example .env\nmake worktree-setup\n', defaultTabsOf(yaml)),
    'cp .env.example .env\nmake worktree-setup\n\n# defaultTabs[1] Сервер\nmake dev\n\n# defaultTabs[3]\ndocker compose logs -f app\necho done'
  )
  assert.deepEqual(defaultTabsOf(BESIDE), [])
})

test('#144: the setup of orca.yaml of origin/<base>: none without orca.yaml or scripts.setup; the script; unread with why when git does not give it', async () => {
  const gh = fakeGitHub()
  gh.git = fakeGit()
  assert.deepEqual(await baseSetup(gh.sys, MAIN, 'master'), { kind: 'none' })
  assert.deepEqual(gh.git.calls.map((c) => c.args.join(' ')), ['ls-tree --name-only origin/master -- orca.yaml'])
  gh.git.orcaYaml[MAIN] = 'scripts:\n  archive: |\n    exit 0\n'
  assert.deepEqual(await baseSetup(gh.sys, MAIN, 'master'), { kind: 'none' })
  gh.git.orcaYaml[MAIN] = WAITS
  assert.deepEqual(await baseSetup(gh.sys, MAIN, 'master'), { kind: 'script', text: 'make worktree-setup' })
  assert.deepEqual(gh.git.calls.at(-1)?.args, ['show', 'origin/master:orca.yaml'])
  const broken = { ...gh.sys, run: async () => ({ code: 128, stdout: '', stderr: "fatal: Not a valid object name origin/master\n" }) }
  assert.deepEqual(await baseSetup(broken, MAIN, 'master'), { kind: 'unread', why: 'git ls-tree origin/master: fatal: Not a valid object name origin/master' })
})

// --- the lines of Orca's CLI ------------------------------------------------------------------------------------------------

test('#144: the line of Orca\'s CLI that makes a workspace runs its setup explicitly, every value quoted for the shell; the model and effort only when given; the removal has no hooks and no --force', () => {
  const input = { projectId: 'p1', name: 'agent-issue-44', base: 'master', agent: 'claude', prompt: promptOf(44, FILE(44)), model: null, effort: null }
  assert.equal(
    createCommand(input, 'posix'),
    `orca worktree create --repo 'id:p1' --name 'agent-issue-44' --base-branch 'origin/master' --setup run --agent 'claude' --surface terminal --no-parent --prompt '${promptOf(44, FILE(44))}' --json`
  )
  const win = { ...input, prompt: "it's", model: 'claude-opus-5-5', effort: 'high' }
  assert.equal(
    createCommand(win, 'powershell'),
    "orca worktree create --repo 'id:p1' --name 'agent-issue-44' --base-branch 'origin/master' --setup run --agent 'claude' --model 'claude-opus-5-5' --effort 'high' --surface terminal --no-parent --prompt 'it''s' --json"
  )
  assert.ok(createCommand(win, 'cmd').includes('--model "claude-opus-5-5" --effort "high"'))
  assert.ok(createCommand(win, 'posix').endsWith(`--prompt 'it'\\''s' --json`))
  assert.equal(removeCommand('/work/wt/agent-issue-44', 'posix'), "orca worktree rm --worktree 'path:/work/wt/agent-issue-44' --json")
  assert.equal(removeCommand('C:\\wt\\agent-issue-44', 'cmd'), 'orca worktree rm --worktree "path:C:\\wt\\agent-issue-44" --json')
  // Task #163: the terminal of an agent, in each shell — only it, never its whole tab.
  assert.equal(closeCommand('term_1a-2b', 'posix'), "orca terminal close --terminal 'term_1a-2b' --json")
  assert.equal(closeCommand("term'x", 'posix'), "orca terminal close --terminal 'term'\\''x' --json")
  assert.equal(closeCommand("term'x", 'powershell'), "orca terminal close --terminal 'term''x' --json")
  assert.equal(closeCommand('term_1a-2b', 'cmd'), 'orca terminal close --terminal "term_1a-2b" --json')
})

// --- whether a workspace is empty: real git ----------------------------------------------------------------------------

const GIT_ENV = { GIT_AUTHOR_NAME: 'Test', GIT_AUTHOR_EMAIL: 'test@example.invalid', GIT_COMMITTER_NAME: 'Test', GIT_COMMITTER_EMAIL: 'test@example.invalid', GIT_CONFIG_NOSYSTEM: '1' }

async function repos(): Promise<{ root: string; git: (cwd: string, ...args: string[]) => Promise<string>; sys: ReturnType<typeof nodeSys> }> {
  const root = await mkdtemp(join(tmpdir(), 'aq-consent-'))
  const sys = nodeSys(GIT_ENV)
  const git = async (cwd: string, ...args: string[]) => {
    const r = await sys.run('git', ['-c', 'init.defaultBranch=master', '-c', 'commit.gpgsign=false', ...args], { cwd, timeoutMs: 60_000 })
    if (r.code !== 0) throw new Error(`git ${args.join(' ')}: ${r.stderr}`)
    return r.stdout.trim()
  }
  await git(root, 'init', '--bare', 'origin.git')
  await git(root, 'init', 'main')
  const main = join(root, 'main')
  await writeFile(join(main, 'README.md'), 'shop\n')
  await git(main, 'add', 'README.md')
  await git(main, 'commit', '-m', 'start')
  await git(main, 'remote', 'add', 'origin', join(root, 'origin.git'))
  await git(main, 'push', '-q', 'origin', 'master')
  await git(main, 'fetch', '-q', 'origin')
  return { root, git, sys }
}

test('#144, пункт 12: a workspace is empty only with no change in its files (a new file too) and HEAD on the commit it was made on; any new commit, pushed too, keeps it; the commits of a resumed task are its first state; no first state known — kept', async () => {
  const { root, git, sys } = await repos()
  try {
    const main = join(root, 'main')
    // A new workspace as Orca makes it: its own branch off origin/master.
    const add = async (name: string, from = 'origin/master') => {
      const path = join(root, name)
      await git(main, 'worktree', 'add', '-q', '-b', `agent/${name}`, path, from)
      return { path, initial: await git(path, 'rev-parse', 'HEAD') }
    }
    const clean = await add('issue-1')
    assert.equal(await placeState(sys, clean.path, clean.initial), 'empty')
    // An older plugin recorded nothing: the workspace's own reflog — HEAD never moved since it was made.
    assert.equal(await placeState(sys, clean.path, null), 'empty')

    const untracked = await add('issue-2')
    await writeFile(join(untracked.path, 'notes.txt'), 'draft\n')
    assert.equal(await placeState(sys, untracked.path, untracked.initial), 'changed')

    const modified = await add('issue-3')
    await writeFile(join(modified.path, 'README.md'), 'shop 2\n')
    assert.equal(await placeState(sys, modified.path, modified.initial), 'changed')

    const committed = await add('issue-4')
    await writeFile(join(committed.path, 'app.ts'), 'export {}\n')
    await git(committed.path, 'add', 'app.ts')
    await git(committed.path, 'commit', '-q', '-m', 'work')
    assert.equal(await placeState(sys, committed.path, committed.initial), 'commits')
    assert.equal(await placeState(sys, committed.path, null), 'commits')

    // A commit already on origin is a commit all the same.
    const pushed = await add('issue-5')
    await writeFile(join(pushed.path, 'app.ts'), 'export {}\n')
    await git(pushed.path, 'add', 'app.ts')
    await git(pushed.path, 'commit', '-q', '-m', 'work')
    await git(pushed.path, 'push', '-q', 'origin', 'HEAD:agent/issue-5')
    assert.equal(await placeState(sys, pushed.path, pushed.initial), 'commits')

    // A commit taken back (reset to the first commit): its reflog moved — kept, when nothing was recorded.
    const undone = await add('issue-6')
    await writeFile(join(undone.path, 'app.ts'), 'export {}\n')
    await git(undone.path, 'add', 'app.ts')
    await git(undone.path, 'commit', '-q', '-m', 'work')
    await git(undone.path, 'reset', '-q', '--hard', undone.initial)
    assert.equal(await placeState(sys, undone.path, null), 'commits')

    // A resumed task: its branch on origin has the commits of its earlier work — the new workspace starts on them.
    await git(main, 'fetch', '-q', 'origin')
    const resumed = await add('issue-5-again', 'origin/agent/issue-5')
    assert.notEqual(resumed.initial, clean.initial)
    assert.equal(await placeState(sys, resumed.path, resumed.initial), 'empty')
    assert.equal(await placeState(sys, resumed.path, null), 'empty')

    // No first state: no record and no reflog of HEAD; or no git there at all.
    const lost = await add('issue-7')
    const gitDir = await git(lost.path, 'rev-parse', '--absolute-git-dir')
    await rm(join(gitDir, 'logs'), { recursive: true, force: true })
    assert.equal(await placeState(sys, lost.path, null), 'unknown')
    assert.equal(await placeState(sys, lost.path, lost.initial), 'empty')
    assert.equal(await placeState(sys, join(root, 'nowhere'), null), 'unknown')
  } finally {
    await rm(root, { recursive: true, force: true })
  }
})

// --- the queue with the consent ------------------------------------------------------------------------------------------

function github(issues: GhIssue[], options: { yaml?: string | null; config?: string } = {}): FakeGitHub {
  const config = options.config ?? configOf('plugin')
  const gh = fakeGitHub({ files: { [`${MAIN}/.agent-queue/config.json`]: config } })
  gh.git = fakeGit({ [MAIN]: config })
  const yaml = options.yaml === undefined ? WAITS : options.yaml
  if (yaml !== null) gh.git.orcaYaml[MAIN] = yaml
  gh.issues = issues
  return gh
}

type Computer = { o: FakeOrca; runs: Runs; clock: { now: number } }

/** One computer with Orca and the plugin, its main checkout open in Orca. `prepared`: a setup of the project passed here
 *  before; `approved`: its setup approved in the panel; `win`: the computer is Windows; `wait`: what happens at each
 *  wait between two looks at a terminal. */
async function computer(gh: FakeGitHub, options: { prepared?: boolean; approved?: boolean; win?: boolean; clock?: { now: number }; wait?: (o: FakeOrca) => void } = {}): Promise<Computer> {
  const o = fakeOrca()
  o.waitForSetup = true
  o.workspaces.push({ id: 'ws-main', kind: 'worktree', name: 'my-shop', projectId: 'p1', path: MAIN, branch: 'master', hostId: 'local' })
  const clock = options.clock ?? { now: NOW }
  const runs = new Runs(o.orca, options.win ? { ...gh.sys, platform: 'win32' } : gh.sys, {
    now: () => clock.now,
    fetch: async () => ({ status: 404, text: async () => '' }),
    changed: () => undefined,
    wait: async () => options.wait?.(o),
    models: async () => ({})
  })
  o.branch = (projectId, name) => runs.branchFor(projectId, name)
  o.launchHook = (event) => runs.launches.apply(event)
  if (options.prepared) await o.orca.storage.set('prepared:p1', NOW - 86_400_000)
  if (options.approved) await approve(o.orca.storage as never, 'p1', NOW - MIN)
  return { o, runs, clock }
}

const readOf = (gh: FakeGitHub, at: number) => ({
  issues: gh.issues.filter((i) => !gh.closed.has(i.number)),
  states: Object.fromEntries([...gh.closed].map((n) => [n, 'CLOSED'])) as Record<number, string>,
  login: gh.login,
  at
})
const round = (c: Computer, gh: FakeGitHub) => c.runs.round(PROJECT, readOf(gh, c.clock.now), () => mayTakeNew(gh.sys, c.o.orca.storage, PROJECT))
async function rounds(c: Computer, gh: FakeGitHub, minutes: number): Promise<void> {
  for (let i = 0; i < minutes; i++) {
    c.clock.now += MIN
    await round(c, gh)
  }
}
const labels = (gh: FakeGitHub, n: number) => gh.issues.find((i) => i.number === n)!.labels.map((l) => l.name).sort()
const bodies = (gh: FakeGitHub, n: number) => gh.thread(n).map((c) => c.body)
const launched = (gh: FakeGitHub, n: number) => bodies(gh, n).filter((b) => b.startsWith('🤖 Запустил агента задачи'))
const runOf = async (c: Computer, n: number) => (await c.runs.get('p1', n)) as Run
const free = (gh: FakeGitHub, n: number) => {
  const i = gh.issues.find((x) => x.number === n)!
  i.labels = i.labels.filter((l) => l.name !== B)
}
/** The plugin's terminals of the main checkout with the lines of Orca's CLI that make and remove workspaces; not those
 *  that close an agent's terminal (task #163). */
const cliTerminals = (c: Computer) => c.o.terminals.filter((t) => t.workspaceId === 'ws-main' && t.title.endsWith('· Agent Queue') && !t.sent.some((line) => line.includes('orca terminal close')))
const listedAgents = (c: Computer) => c.o.agents.filter((a) => a.listed !== false && !a.exited)

test('#144, пункт 3: a project whose orca.yaml of the base branch has a setup, never prepared on this computer and not approved — its tasks wait, agent:readiness too; prepared here — they go as before', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Подготовка проекта', [Q, LABEL_READINESS])])
  const c = await computer(gh)
  assert.equal(await round(c, gh), false)
  await rounds(c, gh, 3)
  assert.deepEqual([c.o.callsOf('workspace.create').length, cliTerminals(c).length, labels(gh, 44), labels(gh, 45)], [0, 0, [Q], [Q, LABEL_READINESS].sort()])
  assert.ok(c.o.logs.some((l) => l.includes('wait for «Одобрить подготовку»')))
  // Without a setup in orca.yaml of the base branch nothing waits.
  const none = github([issue(44, 'Письмо о доставке', [Q])], { yaml: null })
  const n = await computer(none)
  assert.equal(await round(n, none), true)
  assert.equal(n.o.callsOf('workspace.create').length, 1)
  // Prepared here: the task goes through `workspace.create`, as before the consent.
  const pgh = github([issue(44, 'Письмо о доставке', [Q])])
  const q = await computer(pgh, { prepared: true })
  assert.equal(await round(q, pgh), true)
  assert.deepEqual([q.o.callsOf('workspace.create').length, cliTerminals(q).length, q.o.cli.length], [1, 0, 0])
})

test('#144, пункты 4 и 14: after the consent Orca\'s CLI makes the workspace with --setup run in a terminal of the main checkout, the hook names its branch; the agent waits for the setup: its end with code 0, then the agent — Orca\'s answer is no end of the setup', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], { config: configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', model: 'claude-opus-5-5', effort: 'high' } }) })
  const c = await computer(gh, { approved: true })
  const timeline: string[] = []
  assert.equal(await round(c, gh), true)
  assert.deepEqual(c.o.callsOf('workspace.create'), [])
  // The line: only the plugin's words and the path of the task file — never a person's text.
  const [line] = cliTerminals(c)
  assert.deepEqual([line.title, line.closed], ['#44 · Agent Queue', true])
  assert.ok(
    line.sent[0].includes(
      `orca worktree create --repo 'id:p1' --name 'agent-issue-44' --base-branch 'origin/master' --setup run --agent 'claude' --surface terminal --no-parent --prompt '${promptOf(44, FILE(44))}' --json`
    ),
    line.sent[0]
  )
  assert.ok(!line.sent[0].includes('--model'))
  assert.deepEqual(c.o.cli.map((o) => [o.setup, o.agent, o.model]), [['run', 'claude', undefined]])
  const ws = c.o.workspaces.find((w) => w.path === `${WT}/agent-issue-44`)!
  assert.equal(ws.branch, 'agent/issue-44')
  if (line.lines.some((l) => l.endsWith('-pass'))) timeline.push('Orca answered')
  // The agent waits for the setup however many rounds pass: none listed, none started by the plugin, no «Запустил».
  await rounds(c, gh, 5)
  if (listedAgents(c).length > 0) timeline.push('agent')
  assert.deepEqual([listedAgents(c).length, c.o.callsOf('agent.launch').length, launched(gh, 44).length, labels(gh, 44)], [0, 0, 0, [Q, A].sort()])
  const agent = c.o.agents[0]
  assert.deepEqual(c.o.screens.get(agent.terminalId)?.slice(-1), [ORCA_WAIT])
  c.o.endSetup(ws.id, 0)
  timeline.push('setup 0')
  await rounds(c, gh, 2)
  if (listedAgents(c).length > 0) timeline.push('agent')
  assert.deepEqual(timeline, ['Orca answered', 'setup 0', 'agent'])
  assert.equal(c.o.terminals.find((t) => t.id === `setup-${ws.id}`)?.lines.at(-2), `__ORCA_SETUP_COMPLETE__:tok-${ws.id}:0`)
  assert.deepEqual(c.o.screens.get(agent.terminalId)?.slice(-2), [ORCA_WAIT, ORCA_PASSED])
  // The agent of the setup is the task's, with the model and effort of the settings; one agent, one «Запустил».
  assert.deepEqual([c.o.agents.length, launched(gh, 44).length, (await runOf(c, 44)).terminalId], [1, 1, agent.terminalId])
  assert.equal(agent.env?.AGENT_QUEUE_FLAGS, '--model claude-opus-5-5 --effort high')
  assert.equal(agent.prompt, promptOf(44, FILE(44)))
  // The setup passed here: the project is prepared on this computer.
  assert.equal(await c.runs.preparedHere('p1'), true)
})

test('#144, пункт 5: the consent is the project\'s on this computer — after a restart of the plugin (a new Runs over the same storage) and a change of orca.yaml it still holds: the next task is made with --setup run; another computer without it waits', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Экспорт заказов', [Q])])
  const c = await computer(gh, { approved: true })
  // The plugin restarts: the runs of this computer are read again from its storage, nothing else is kept.
  const again = new Runs(c.o.orca, gh.sys, {
    now: () => c.clock.now,
    fetch: async () => ({ status: 404, text: async () => '' }),
    changed: () => undefined,
    wait: async () => undefined,
    models: async () => ({})
  })
  c.o.branch = (projectId, name) => again.branchFor(projectId, name)
  c.o.launchHook = (event) => again.launches.apply(event)
  // The setup of the base branch changed since the consent: no new question.
  gh.git!.orcaYaml[MAIN] = 'scripts:\n  setup: |\n    make worktree-setup\n    npm ci\nsetupAgentStartupPolicy: wait-for-setup\n'
  assert.equal(await again.round(PROJECT, readOf(gh, c.clock.now), () => mayTakeNew(gh.sys, c.o.orca.storage, PROJECT)), true)
  assert.deepEqual([c.o.callsOf('workspace.create').length, c.o.cli.map((o) => o.setup)], [0, ['run']])
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
  // Another computer, the same project and GitHub, no consent there: its tasks wait.
  const other = github([issue(45, 'Экспорт заказов', [Q])])
  const d = await computer(other)
  assert.equal(await round(d, other), false)
  assert.deepEqual([d.o.callsOf('workspace.create').length, d.o.cli.length, labels(other, 45)], [0, 0, [Q]])
})

test('#144, пункт 14 (решение владельца): orca.yaml with scripts.setup and no wait-for-setup — after the consent Orca runs the setup and starts the agent beside it, as Orca does for its own workspaces', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], { yaml: BESIDE })
  const c = await computer(gh, { approved: true })
  c.o.waitForSetup = false
  assert.equal(await round(c, gh), true)
  const ws = c.o.workspaces.find((w) => w.path === `${WT}/agent-issue-44`)!
  // Orca opened the setup and the agent at once: the agent does not wait for the end of the setup.
  assert.ok(c.o.terminals.some((t) => t.id === `setup-${ws.id}` && !t.lines.some((l) => l.startsWith('__ORCA_SETUP_COMPLETE__'))))
  assert.equal(listedAgents(c).length, 1)
  await rounds(c, gh, 2)
  assert.deepEqual([c.o.agents.length, launched(gh, 44).length, labels(gh, 44)], [1, 1, [Q, A].sort()])
})

test('#144, пункт 9: on Windows the model and effort go into Orca\'s CLI, never twice: the hook leaves Orca\'s wrapper as it is', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])], { config: configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', model: 'claude-opus-5-5', effort: 'high' } }) })
  const c = await computer(gh, { approved: true, win: true })
  assert.equal(await round(c, gh), true)
  assert.deepEqual(c.o.cli.map((o) => [o.model, o.effort]), [['claude-opus-5-5', 'high']])
  const ws = c.o.workspaces.find((w) => w.path === `${WT}/agent-issue-44`)!
  c.o.endSetup(ws.id, 0)
  await rounds(c, gh, 2)
  const [agent] = c.o.agents
  assert.deepEqual([agent.cliOptions, agent.env], [{ model: 'claude-opus-5-5', effort: 'high' }, undefined])
  assert.ok(!agent.command.includes('--model'))
  assert.equal(launched(gh, 44).length, 1)
})

test('#144: a line of Orca\'s CLI still running is followed, never run twice: Orca made the workspace later — the task goes on in it; the line failed without a workspace — the task stopped with why, its terminal left open', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await computer(gh, { approved: true })
  // Orca does not answer the line for a long while.
  c.o.outcome = (text) => (/orca worktree create /.test(text) ? null : 'pass')
  await round(c, gh)
  const [line] = cliTerminals(c)
  assert.equal(line.closed, false)
  assert.ok(labels(gh, 44).includes(B))
  assert.ok(bodies(gh, 44).at(-1)!.includes('Orca не создала рабочее место за 10 мин'))
  // Freed meanwhile, and Orca still makes it: the same line is followed, no second one.
  free(gh, 44)
  c.o.finish(line.id, 'pass')
  await rounds(c, gh, 2)
  assert.deepEqual([cliTerminals(c).length, c.o.cli.length, c.o.workspaces.filter((w) => w.path.startsWith(`${WT}/agent-issue-44`)).length], [1, 1, 1])
  assert.equal((await runOf(c, 44)).workspaceId, c.o.workspaces.find((w) => w.path === `${WT}/agent-issue-44`)!.id)

  const failing = github([issue(45, 'Отчёт за неделю', [Q])])
  const f = await computer(failing, { approved: true })
  f.o.cliError = 'repo not found'
  await round(f, failing)
  assert.deepEqual(labels(failing, 45), [Q, B].sort())
  assert.ok(bodies(failing, 45).at(-1)!.startsWith('🤖 Рабочее место задачи не создано или агент Claude в нём не запустился'))
  assert.ok(bodies(failing, 45).at(-1)!.includes('«worktree create» не прошла'))
  assert.equal(cliTerminals(f)[0].closed, false)
})

for (const closedReads of ['empty', 'error'] as const) {
  test(`#155: the terminal of the line of Orca's CLI closed before its end (Orca reads it ${closedReads === 'empty' ? 'as empty, 1.4.322' : 'with an error'}) — noticed within a minute, «no terminal» as before: the task stopped, and freed it gets a new line`, async () => {
    const gh = github([issue(44, 'Письмо о доставке', [Q])])
    let waits = 0
    const c = await computer(gh, {
      approved: true,
      wait: (o) => {
        const line = o.terminals.find((t) => t.title.endsWith('· Agent Queue'))
        // A person closes it at the third look.
        if (line && ++waits === 3) o.close(line.id)
      }
    })
    c.o.closedReads = closedReads
    c.o.outcome = (text) => (/orca worktree create /.test(text) ? null : 'pass')
    await round(c, gh)
    // A wait is CLI_LIMITS.pollMs: closed at the third, told so within a minute more — not after ten.
    assert.ok((waits - 3) * CLI_LIMITS.pollMs <= 60_000, String(waits))
    assert.deepEqual([labels(gh, 44), (await runOf(c, 44)).creating ?? null, cliTerminals(c).length], [[Q, B].sort(), null, 1])
    c.o.outcome = () => 'pass'
    free(gh, 44)
    await rounds(c, gh, 1)
    assert.deepEqual([cliTerminals(c).length, c.o.workspaces.filter((w) => w.path.startsWith(`${WT}/agent-issue-44`)).length], [2, 1])
  })
}

test('#157: the shell of the line of Orca\'s CLI ends by itself, its last lines without an outcome (Orca 1.4.324) — noticed within a minute as a closed one; the outcome there — counted', async () => {
  for (const endedReads of ['lines', 'empty'] as const) {
    const gh = github([issue(44, 'Письмо о доставке', [Q])])
    let waits = 0
    const c = await computer(gh, {
      approved: true,
      wait: (o) => {
        const line = o.terminals.find((t) => t.title.endsWith('· Agent Queue'))
        if (line && ++waits === 3) o.exits(line.id)
      }
    })
    c.o.endedReads = endedReads
    c.o.outcome = (text) => (/orca worktree create /.test(text) ? null : 'pass')
    await round(c, gh)
    assert.ok((waits - 3) * CLI_LIMITS.pollMs <= 60_000, String(waits))
    assert.deepEqual([labels(gh, 44), (await runOf(c, 44)).creating ?? null, cliTerminals(c).length], [[Q, B].sort(), null, 1])
  }
  // Orca refused the line and its shell ended: what it said is the outcome, not the end of the terminal.
  const gh = github([issue(45, 'Отчёт за неделю', [Q])])
  const c = await computer(gh, {
    approved: true,
    wait: (o) => {
      const line = o.terminals.find((t) => t.title.endsWith('· Agent Queue'))
      if (!line || line.closed) return
      o.finish(line.id, 'fail')
      o.exits(line.id)
    }
  })
  c.o.outcome = (text) => (/orca worktree create /.test(text) ? null : 'pass')
  await round(c, gh)
  assert.ok(bodies(gh, 45).at(-1)!.includes('«worktree create» не прошла'), bodies(gh, 45).at(-1))
})

test('#157: the line of an earlier round, its terminal live but not listed yet by an Orca just started — looked at again, never a second line beside it; ended meanwhile — a new line', async () => {
  for (const ended of [false, true]) {
    const gh = github([issue(44, 'Письмо о доставке', [Q])])
    let waits = 0
    const c = await computer(gh, {
      approved: true,
      wait: (o) => {
        const [line] = o.terminals.filter((t) => t.title.endsWith('· Agent Queue'))
        // Listed at the third look after the restart.
        if (amid && !ended && ++waits === 3) Object.assign(line, { closed: false, exited: false })
      }
    })
    let amid = false
    c.o.outcome = (text) => (/orca worktree create /.test(text) ? null : 'pass')
    await round(c, gh)
    const [line] = cliTerminals(c)
    // The plugin restarts while the line runs: the task claimed, its line kept.
    gh.issues[0].labels = [Q, A].map((name) => ({ name }))
    await c.o.orca.storage.set(runKey('p1', 44), { ...(await runOf(c, 44)), state: 'claimed', reason: null } as never)
    c.o.exits(line.id)
    amid = true
    if (ended) c.o.outcome = () => 'pass'
    await rounds(c, gh, 1)
    assert.deepEqual([cliTerminals(c).length, line.closed], ended ? [2, true] : [1, false], String(ended))
  }
})

test('#155: the line of Orca\'s CLI in a live terminal that reads empty, or while Orca gives no whole list of terminals — followed on, never a second line beside it', async () => {
  for (const lists of ['whole', 'part', 'fails'] as const) {
    const gh = github([issue(44, 'Письмо о доставке', [Q])])
    const c = await computer(gh, { approved: true })
    c.o.outcome = (text) => (/orca worktree create /.test(text) ? null : 'pass')
    await round(c, gh)
    const [line] = cliTerminals(c)
    // The task as a restart of the plugin leaves it while the line runs: claimed, its line kept.
    const amid = async () => {
      gh.issues[0].labels = [Q, A].map((name) => ({ name }))
      await c.o.orca.storage.set(runKey('p1', 44), { ...(await runOf(c, 44)), state: 'claimed', reason: null } as never)
    }
    const lines = line.lines
    line.lines = []
    c.o.lists = lists
    await amid()
    await rounds(c, gh, 1)
    assert.deepEqual([cliTerminals(c).length, line.closed, (await runOf(c, 44)).creating?.terminalId], [1, false, line.id], lists)
    // Orca makes the workspace at last: the same line went on.
    line.lines = lines
    c.o.lists = 'whole'
    await amid()
    c.o.finish(line.id, 'pass')
    await rounds(c, gh, 1)
    assert.deepEqual([cliTerminals(c).length, c.o.cli.length], [1, 1], lists)
  }
})

// --- a task Orca did not prepare ---------------------------------------------------------------------------------------

/** A computer where the project was prepared before, whose Orca skips the setup orca.yaml asks for (Orca 1.4.317 without
 *  its approval): the task's agent starts at once, the plugin stops it (task #138). */
async function skipped(gh: FakeGitHub, n = 44): Promise<{ c: Computer; run: Run }> {
  const c = await computer(gh, { prepared: true })
  c.o.skipsSetup = true
  gh.files[`${WT}/agent-issue-${n}/orca.yaml`] = WAITS
  // Orca lists the agent a while after it started it (task #167).
  await rounds(c, gh, 2)
  return { c, run: await runOf(c, n) }
}

test('#144, пункт 6: Orca skipped the setup before the consent — the issue says why and how to go on; the consent removes the empty workspace without hooks, its branch by git branch -d, takes agent:blocked off; the next round makes a new one with the setup and starts the agent', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const { c, run } = await skipped(gh)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.equal(bodies(gh, 44).at(-1), setupSkippedText(run, 'agent-issue-44', true))
  assert.ok(bodies(gh, 44).at(-1)!.includes('«Одобрить и продолжить»'))
  assert.deepEqual(run.halt, { kind: 'skipped', workspace: 'agent-issue-44', closed: true })
  assert.deepEqual(c.runs.viewOf(run, null).halt, { kind: 'skipped', workspace: 'agent-issue-44', closed: true })
  const old = c.o.workspaces.find((w) => w.path === `${WT}/agent-issue-44`)!

  await approve(c.o.orca.storage as never, 'p1', NOW + MIN)
  assert.deepEqual(await c.runs.approved('p1'), { continued: [44], kept: [] })
  const [rm] = cliTerminals(c)
  assert.ok(rm.sent[0].includes(`orca worktree rm --worktree 'path:${WT}/agent-issue-44' --json`), rm.sent[0])
  assert.ok(!rm.sent[0].includes('--run-hooks') && !rm.sent[0].includes('--force'))
  assert.equal(rm.closed, true)
  assert.equal(c.o.workspaces.some((w) => w.id === old.id && w.path === old.path), false)
  assert.deepEqual(gh.git!.deleted, ['agent/issue-44'])
  assert.deepEqual(labels(gh, 44), [Q])
  assert.equal(bodies(gh, 44).at(-1), removedPlaceText(run, 'agent-issue-44'))
  assert.equal((await runOf(c, 44)).halt, null)

  // The next round: Orca's CLI makes a new workspace with the setup (Orca's own approval is still not there).
  await rounds(c, gh, 1)
  assert.deepEqual([c.o.callsOf('workspace.create').length, c.o.cli.length], [1, 1])
  const fresh = c.o.workspaces.find((w) => w.path === `${WT}/agent-issue-44`)!
  assert.equal(fresh.branch, 'agent/issue-44')
  c.o.endSetup(fresh.id, 0)
  await rounds(c, gh, 2)
  assert.deepEqual([labels(gh, 44), launched(gh, 44).length, listedAgents(c).length], [[Q, A].sort(), 1, 1])
  // A second press finds nothing to go on with.
  assert.deepEqual(await c.runs.approved('p1'), { continued: [], kept: [] })
})

test('#144: the consent given while the task is stopped by the skip — the round takes it on as «Одобрить и продолжить» would, once the owner takes agent:blocked off too', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const { c } = await skipped(gh)
  await approve(c.o.orca.storage as never, 'p1', NOW + MIN)
  free(gh, 44)
  await rounds(c, gh, 1)
  assert.deepEqual(gh.git!.deleted, ['agent/issue-44'])
  assert.equal(c.o.cli.length, 1)
  assert.deepEqual(labels(gh, 44), [Q, A].sort())
})

test('#144, пункт 7: a workspace with changes, with commits, with an agent in it, or of no known first state is never removed — the task stays stopped, the owner asked to remove it; a removal Orca did not do keeps it too; pressed again once it is empty — the task goes on', async () => {
  const cases: [string, (c: Computer, gh: FakeGitHub, path: string) => Promise<void> | void, string][] = [
    ['changed', (_c, gh, path) => void (gh.git!.dirty[path] = '?? notes.txt\n'), 'changed'],
    ['commits', (_c, gh, path) => void (gh.git!.heads[path] = 'b'.repeat(40)), 'commits'],
    [
      'unknown',
      async (c, gh, path) => {
        const run = await runOf(c, 44)
        // An older plugin recorded no first state, and the workspace has no reflog of HEAD.
        await c.o.orca.storage.set(runKey('p1', 44), { ...run, initial: null } as never)
        delete gh.files[`${path}/.git/logs/HEAD`]
      },
      'unknown'
    ],
    ['live', (c) => void c.o.agents.push({ terminalId: 'term-live', agent: 'claude', state: 'working', sessionId: 's-live', workspaceId: c.o.workspaces.find((w) => w.path === `${WT}/agent-issue-44`)!.id, command: 'claude' }), 'live'],
    ['failed', (c) => void (c.o.outcome = (text) => (/orca worktree rm/.test(text) ? 'fail' : 'pass')), 'failed']
  ]
  for (const [name, make, why] of cases) {
    const gh = github([issue(44, 'Письмо о доставке', [Q])])
    const { c, run } = await skipped(gh)
    const path = `${WT}/agent-issue-44`
    await make(c, gh, path)
    await approve(c.o.orca.storage as never, 'p1', NOW + MIN)
    assert.deepEqual(await c.runs.approved('p1'), { continued: [], kept: [{ number: 44, why }] }, name)
    assert.ok(c.o.workspaces.some((w) => w.path === path), name)
    assert.deepEqual([labels(gh, 44), gh.git!.deleted], [[Q, B].sort(), []], name)
    assert.equal(bodies(gh, 44).at(-1), keptPlaceText(run, 'agent-issue-44', why as never), name)
    const halt = (await runOf(c, 44)).halt
    assert.deepEqual(halt, { kind: 'skipped', workspace: 'agent-issue-44', closed: true, kept: why }, name)
    // Pressed again with the same reason: one comment of it.
    await c.runs.approved('p1')
    assert.equal(bodies(gh, 44).filter((b) => b === keptPlaceText(run, 'agent-issue-44', why as never)).length, 1, name)
    if (name === 'changed' || name === 'failed') {
      // Emptied (the owner's choice), or Orca removes it now: «Продолжить» goes on.
      delete gh.git!.dirty[path]
      c.o.outcome = () => 'pass'
      assert.deepEqual(await c.runs.approved('p1'), { continued: [44], kept: [] }, name)
      assert.deepEqual(labels(gh, 44), [Q], name)
    }
  }
})

test('#144, пункт 8: the consent is there and Orca still did not run the setup — the task stopped as before, with the advice on the setup run and the command source; the skip after the consent is kept for the check, and a setup that passed clears it', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q]), issue(45, 'Отчёт за неделю', [Q])])
  const c = await computer(gh, { approved: true })
  c.o.cliSkipsSetup = true
  gh.files[`${WT}/agent-issue-44/orca.yaml`] = WAITS
  gh.issues[1].labels = []
  await round(c, gh)
  await round(c, gh)
  gh.issues[1].labels = [{ name: Q }]
  const run = await runOf(c, 44)
  assert.deepEqual(labels(gh, 44), [Q, B].sort())
  assert.equal(bodies(gh, 44).at(-1), setupSkippedText(run, 'agent-issue-44', true, true))
  assert.ok(bodies(gh, 44).at(-1)!.includes('запуск подготовки и источник команд'))
  assert.deepEqual(run.halt, { kind: 'skipped', workspace: 'agent-issue-44', closed: true, approved: true })
  assert.deepEqual(await readApproval(c.o.orca.storage as never, 'p1'), { at: NOW - MIN, skipped: { number: 44, at: NOW } })
  assert.deepEqual(await c.o.orca.storage.get(setupSeenKey('p1')), { state: 'skipped', number: 44, at: NOW })
  // «Одобрить» again changes nothing of it: the settings of the project are the cause.
  assert.deepEqual(await c.runs.approved('p1'), { continued: [], kept: [] })
  // The settings fixed: the setup of #45 passes — the skip after the consent is gone.
  c.o.cliSkipsSetup = false
  await rounds(c, gh, 1)
  const ws = c.o.workspaces.find((w) => w.path === `${WT}/agent-issue-45`)!
  c.o.endSetup(ws.id, 0)
  await rounds(c, gh, 2)
  assert.deepEqual(await readApproval(c.o.orca.storage as never, 'p1'), { at: NOW - MIN })
})

test('#144, пункт 13: a new verdict saved after the consent holds no task by a skip before it; rounds take the tasks of a project whose saved ✗ is only that skip', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [Q])])
  const c = await computer(gh, { prepared: true })
  await c.o.orca.storage.set(READINESS_KEY, { version: 2, projects: { p1: verdict([SKIP, POLICY]) } } as never)
  // Before the consent: held by the ✗.
  assert.equal(await round(c, gh), false)
  await approve(c.o.orca.storage as never, 'p1', NOW)
  assert.equal(await round(c, gh), true)
  assert.equal(c.o.cli.length, 1)
})

// --- only the panel gives the consent ---------------------------------------------------------------------------------

test('#144, пункт 2: only the panel\'s «Одобрить» gives the consent — approve is called only by the worker\'s handler queue.approveSetup, the consents are written only by plugin/consent.ts, and no MCP tool can approve', async () => {
  const { readFile, readdir } = await import('node:fs/promises')
  const { fileURLToPath } = await import('node:url')
  const dir = fileURLToPath(new URL('.', import.meta.url))
  const sources = (await readdir(dir)).filter((f) => /\.tsx?$/.test(f) && !/\.(test|check)\.tsx?$/.test(f) && f !== 'node.d.ts')
  const calls: string[] = []
  for (const file of sources) {
    const text = await readFile(join(dir, file), 'utf8')
    for (const m of text.matchAll(/\bapprove\(/g)) calls.push(`${file}:${text.slice(0, m.index).split('\n').length}`)
    if (file !== 'consent.ts') assert.ok(!/storage\.set\(\s*APPROVALS_KEY/.test(text), `${file} writes the consents`)
  }
  const worker = await readFile(join(dir, 'worker.ts'), 'utf8')
  const handler = worker.slice(worker.indexOf("orca.panels.handle('queue.approveSetup'"))
  const inHandler = handler.slice(0, handler.indexOf('\n  })') + 1)
  assert.ok(/\bapprove\(orca\.storage/.test(inHandler))
  // Its definition (and its line of the header) in consent.ts, and the one call of the handler: nothing else calls it.
  assert.deepEqual([...new Set(calls.map((c) => c.split(':')[0]))].sort(), ['consent.ts', 'worker.ts'], calls.join(', '))
  assert.equal(calls.filter((c) => c.startsWith('worker.ts')).length, 1, calls.join(', '))
  // The MCP tools neither import the consents nor name the panel's request.
  for (const file of ['tools.ts', 'mcp.ts']) {
    const text = await readFile(join(dir, file), 'utf8')
    assert.ok(!/consent\.ts|APPROVALS_KEY|approveSetup|\bapprove\(/.test(text), file)
  }
})
