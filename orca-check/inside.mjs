// The trial inside its sandbox (orca-check/probe.mjs makes the sandbox and runs this file there): a new Orca with a
// profile of its own, its agent hooks turned on, the plugin under test loaded as a folder, one task of the trial
// repository from its issue to the removal of its workspace. What the home directory gets here is a layer over the
// owner's and vanishes with the sandbox.
//
// It tells the host what happens in lines of JSON on stdout: `say` — a line for the person, `line` — the end of one of
// the eight lines, `issue` — the task it made (the host closes it whatever happens), `tests` — the plugin's own tests
// on this Orca, `notTested` — the trial could not run at all, `end`.
import { execFile, spawn } from 'node:child_process'
import { cpSync, existsSync, mkdirSync, openSync, readFileSync, readdirSync, readlinkSync, rmSync, statSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { turnOnHooks } from './hooks.mjs'
import { Again, Lines, inWindow, watchesWindow, wentOn, withHooks } from './lines.mjs'
import { Forward } from './network.mjs'

const BOX = '/tmp/trial'
const HOME = homedir()
const PROJECT = join(BOX, 'project')
const PROFILE = join(BOX, 'profile')
const CLI = join(BOX, 'app/resources/bin/orca-ide')
/** The key of a plugin loaded as a folder, and the port its MCP server always listens on. */
const PLUGIN = 'local.agent-queue'
const MCP = 'http://127.0.0.1:28647/mcp'

const conf = JSON.parse(readFileSync(join(BOX, 'conf.json'), 'utf8'))
const secrets = JSON.parse(readFileSync(0, 'utf8'))

/** How long each step may take, in seconds: far more than it takes on this computer (a trial is about seven minutes). */
const LIMIT = { orca: 90, hooks: 60, connect: 90, tests: 600, window: 20, taken: 120, setup: 240, agent: 180, rule: 240, question: 240, answer: 120, pause: 180, error: 120, again: 300, after: 240, merge: 480, gone: 180 }

const tell = (event) => process.stdout.write(`${JSON.stringify(event)}\n`)
const say = (text) => tell({ say: text })
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const text = (path) => {
  try {
    return readFileSync(path, 'utf8')
  } catch {
    return null
  }
}
const oneLine = (s) => String(s).replace(/\s+/g, ' ').trim().slice(0, 300)

/** The trial cannot run here: nothing is said of the plugin. */
class NotTested extends Error {}
/** The task cannot go on: the lines not reached stay without a word. */
class Stopped extends Error {}

/** Asks until `look` gives something other than null, or the seconds are over (then null). */
async function until(seconds, look, every = 1000) {
  const end = Date.now() + seconds * 1000
  for (;;) {
    const seen = await look()
    if (seen !== null && seen !== undefined && seen !== false) return seen
    if (Date.now() >= end) return null
    await sleep(every)
  }
}

function run(file, args, { cwd = BOX, input, seconds = 60, env = process.env } = {}) {
  return new Promise((resolve) => {
    const child = execFile(file, args, { cwd, env, timeout: seconds * 1000, maxBuffer: 64 * 1024 * 1024 }, (error, stdout, stderr) =>
      resolve({ code: error ? (typeof error.code === 'number' ? error.code : 1) : 0, stdout, stderr })
    )
    child.stdin.on('error', () => undefined)
    child.stdin.end(input ?? '')
  })
}

async function must(file, args, options) {
  const r = await run(file, args, options)
  if (r.code !== 0) throw new NotTested(`${file.split('/').pop()} ${args.slice(0, 2).join(' ')}: ${oneLine(r.stderr || r.stdout)}`)
  return r.stdout
}

// --- the sandbox's own home and network ------------------------------------------------------------------------------

const forward = new Forward(join(BOX, 'proxy.sock'))

/** The files of the home directory the trial needs otherwise than the owner has them. */
async function prepareHome() {
  // The shells of the trial: no setting of the owner's, the trial's programs first.
  const rc = `export PATH="${BOX}/bin:$PATH"\n`
  for (const name of ['.bashrc', '.profile', '.bash_profile', '.zshrc', '.zprofile', '.zshenv']) writeFileSync(join(HOME, name), rc)
  // Claude Code: signed in as the owner, without the token that renews the login — renewed here, in a layer that
  // vanishes, it would end the owner's own login —, without their plugins, servers, rules and hooks. One retry: the
  // turn cut off by the lost connection ends at once.
  const claude = join(HOME, '.claude')
  mkdirSync(claude, { recursive: true })
  const credentials = join(claude, '.credentials.json')
  const login = text(credentials)
  if (login !== null) {
    const { refreshToken, ...oauth } = JSON.parse(login).claudeAiOauth ?? {}
    writeFileSync(credentials, JSON.stringify({ claudeAiOauth: oauth }), { mode: 0o600 })
  }
  writeFileSync(
    join(claude, 'settings.json'),
    JSON.stringify({ env: { CLAUDE_CODE_MAX_RETRIES: '1', DISABLE_AUTOUPDATER: '1', ENABLE_CLAUDEAI_MCP_SERVERS: 'false' }, skipDangerousModePermissionPrompt: true })
  )
  rmSync(join(claude, 'CLAUDE.md'), { force: true })
  const state = text(join(HOME, '.claude.json'))
  const known = state === null ? {} : JSON.parse(state)
  writeFileSync(join(HOME, '.claude.json'), JSON.stringify({ ...known, hasCompletedOnboarding: true, mcpServers: {}, projects: {} }))

  // GitHub: the owner's login by its token, https only (the trial has no ssh key), through the proxy. Orca gives its
  // plugins no proxy variables, so gh gets them from a wrapper and git from its config.
  const port = await forward.start()
  const proxy = `http://127.0.0.1:${port}`
  Object.assign(process.env, {
    PATH: `${BOX}/bin:${process.env.PATH}`,
    HTTPS_PROXY: proxy,
    HTTP_PROXY: proxy,
    NO_PROXY: '127.0.0.1,localhost',
    DISPLAY: ':99',
    XDG_RUNTIME_DIR: join(BOX, 'run'),
    ORCA_USER_DATA_PATH: PROFILE
  })
  for (const dir of [join(BOX, 'bin'), join(BOX, 'run'), PROFILE]) mkdirSync(dir, { recursive: true, mode: 0o700 })
  writeFileSync(join(BOX, 'bin/gh'), `#!/bin/sh\nHTTPS_PROXY=${proxy} exec '${conf.gh}' "$@"\n`, { mode: 0o755 })
  rmSync(join(HOME, '.config/gh/hosts.yml'), { force: true })
  await must('gh', ['auth', 'login', '--with-token', '--insecure-storage', '--git-protocol', 'https'], { input: secrets.gh })
  await must('git', ['config', '--global', 'http.proxy', proxy])
  await must('git', ['config', '--global', 'commit.gpgsign', 'false'])
  await must('gh', ['auth', 'setup-git'])
}

/** A program that runs as long as the trial does, its words in a file. */
function start(name, file, args) {
  const out = openSync(join(BOX, 'logs', `${name}.log`), 'a')
  const child = spawn(file, args, { cwd: BOX, stdio: ['ignore', out, out], detached: true })
  child.on('error', () => undefined)
  child.unref()
  return child
}

// --- Orca and the plugin ---------------------------------------------------------------------------------------------

/** Runs Orca's CLI and gives the JSON of its answer (also of a refusal). */
async function orca(args, seconds = 60) {
  const r = await run(CLI, [...args, '--json'], { seconds })
  try {
    return JSON.parse(r.stdout)
  } catch {
    return { ok: false, error: { code: 'no-answer', message: oneLine(r.stderr || r.stdout) || `exit ${r.code}` } }
  }
}

/** Calls a handler of the plugin's worker, as its panel does. */
async function plugin(name, input, seconds = 60) {
  const answer = await orca(['plugin', 'dev', 'request', PLUGIN, name, '--data', JSON.stringify(input), '--timeout-ms', String(seconds * 1000)], seconds + 10)
  return answer.ok ? { ok: true, result: answer.result.result } : { ok: false, code: answer.error?.requestCode ?? answer.error?.data?.requestCode ?? answer.error?.code, message: oneLine(answer.error?.message ?? '') }
}

async function startOrca() {
  // Xvfb makes the directory of its socket as root only.
  mkdirSync('/tmp/.X11-unix', { recursive: true, mode: 0o1777 })
  // Without GLX: the drivers of the graphics card look for devices the sandbox does not have.
  start('xvfb', conf.xvfb, [':99', '-screen', '0', '1440x900x24', '-nolisten', 'tcp', '-extension', 'GLX'])
  if ((await until(20, () => existsSync('/tmp/.X11-unix/X99'), 100)) === null) throw new NotTested(`Xvfb не запустился: ${oneLine((text(join(BOX, 'logs/xvfb.log')) ?? '').slice(-300))}`)
  start('orca', join(BOX, 'app/orca-ide'), ['--no-sandbox', '--ozone-platform=x11', '--password-store=basic', `--user-data-dir=${PROFILE}`])
  const ready = await until(LIMIT.orca, async () => {
    const s = await orca(['status'], 20)
    return s.ok && s.result.runtime?.state === 'ready' ? s.result.runtime.appVersion : null
  }, 500)
  if (ready === null) throw new NotTested(`Orca ${conf.orca} не запустилась за ${LIMIT.orca} с`)
  if (ready !== conf.orca) throw new NotTested(`запустилась Orca ${ready}, а не ${conf.orca}`)
}

/** Orca's agent hooks, on as the owner has them (orca-check/hooks.mjs). */
async function hooksOn() {
  const { answers, ...hooks } = await turnOnHooks(orca, (look) => until(LIMIT.hooks, look))
  writeFileSync(join(BOX, 'logs/hooks.json'), JSON.stringify(answers, null, 2))
  if (hooks.state === 'on') say('Крючки агентов Orca включены: у Claude стоят')
  else if (hooks.state === 'unknown') say(`Orca ${conf.orca} не знает команды agent hooks: проба идёт без неё`)
  else say(`Проба идёт дальше, но ${hooks.why}`)
  return hooks
}

/** Whether the main checkout of the trial is the workspace in Orca's window — asked again for a while, as Orca answers
 *  before its window switched; the last answer. */
async function mainInWindow(seconds) {
  let last = null
  await until(seconds, async () => (last = inWindow(await orca(['worktree', 'ps', '--limit', '100'], 20), PROJECT)), 500)
  return last
}

/** The plugin loaded, its worker running, the project of the trial connected, its queue read: line 1. */
async function connect(lines) {
  const failed = (why) => {
    lines.fail(1, why)
    throw new Stopped()
  }
  await orca(['plugin', 'system', 'on'])
  let loaded = await orca(['plugin', 'dev', 'load', join(BOX, 'plugin')])
  const approval = loaded.error?.data?.approvalFingerprint
  if (!loaded.ok && approval) loaded = await orca(['plugin', 'dev', 'load', join(BOX, 'plugin'), '--approve', approval])
  if (!loaded.ok) failed(`плагин не загрузился: ${loaded.error?.code ?? ''} ${oneLine(loaded.error?.message ?? '')}`)
  const added = await orca(['repo', 'add', '--path', PROJECT])
  if (!added.ok) throw new NotTested(`проект пробы не добавился в Orca: ${oneLine(added.error?.message ?? '')}`)
  let last = 'не ответил'
  const id = await until(LIMIT.connect, async () => {
    const list = await plugin('queue.projects', null, 20)
    if (!list.ok) return void (last = `${list.code} ${list.message}`)
    const project = list.result.projects?.find((p) => p.path === PROJECT)
    if (!project) return void (last = 'проекта пробы нет среди его проектов')
    const queue = await plugin('queue.list', { projectId: project.id }, 30)
    if (!queue.ok || !queue.result.ok) return void (last = `очередь: ${oneLine(JSON.stringify(queue.ok ? queue.result.error : queue))}`)
    return project.id
  })
  if (id === null) failed(`${last}`)
  // The switch of the queue is on by itself; pressed as the owner would, for a version where it is not.
  await plugin('queue.setEnabled', { projectId: id, enabled: true })
  const mcp = await askRule(PROJECT)
  lines.pass(1, `плагин ${mcp.version ?? conf.version} отвечает, очередь прочитана`)
  return id
}

/** `queue.rule` of the plugin's MCP server, asked directly: what the agent must have got, and whose server it is. */
async function askRule(dir) {
  const call = async (body, session) => {
    const answer = await fetch(MCP, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream', ...(session ? { 'Mcp-Session-Id': session } : {}) },
      body: JSON.stringify({ jsonrpc: '2.0', ...body }),
      signal: AbortSignal.timeout(20_000)
    })
    const raw = await answer.text()
    const data = raw.trimStart().startsWith('{') ? raw : (/^data: (.*)$/m.exec(raw)?.[1] ?? '{}')
    return { session: answer.headers.get('mcp-session-id'), body: JSON.parse(data) }
  }
  try {
    const hello = await call({ id: 1, method: 'initialize', params: { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'orca-check', version: '1' } } })
    const rule = await call({ id: 2, method: 'tools/call', params: { name: 'queue.rule', arguments: { project: dir } } }, hello.session)
    return { version: hello.body.result?.serverInfo?.version ?? null, head: head(rule.body.result?.content?.[0]?.text ?? '') }
  } catch (error) {
    return { version: null, head: '', why: oneLine(error.message) }
  }
}

/** The first three lines of a text that are not empty, the blanks around each aside. */
const head = (t) => t.split(/\r?\n/).map((l) => l.trim()).filter((l) => l !== '').slice(0, 3).join('\n')

// --- what happens to the task ----------------------------------------------------------------------------------------

/** The workspace of the task's branch, by git; null — none. */
async function workspaceOf(branch) {
  const list = await run('git', ['worktree', 'list', '--porcelain'], { cwd: PROJECT })
  for (const block of list.stdout.split('\n\n')) {
    if (block.split('\n').includes(`branch refs/heads/${branch}`)) return /^worktree (.*)$/m.exec(block)?.[1] ?? null
  }
  return null
}

/** The processes of Claude Code in a directory: their ids and arguments. */
function agentsIn(dir) {
  const out = []
  for (const pid of readdirSync('/proc').filter((n) => /^[0-9]+$/.test(n))) {
    try {
      const args = readFileSync(`/proc/${pid}/cmdline`, 'utf8').split('\0')
      if (args[0].split('/').pop() !== 'claude') continue
      const cwd = readlinkSync(`/proc/${pid}/cwd`)
      if (cwd === dir || cwd.startsWith(`${dir}/`)) out.push({ pid: Number(pid), args })
    } catch {
      // Gone meanwhile.
    }
  }
  return out
}

/** The conversations Claude Code keeps for a directory: one file each. */
function conversations(dir) {
  const slug = dir.replace(/[^A-Za-z0-9]/g, '-')
  try {
    return readdirSync(join(HOME, '.claude/projects', slug)).filter((n) => n.endsWith('.jsonl')).map((n) => n.slice(0, -6)).sort()
  } catch {
    return []
  }
}

const valueOf = (args, flag) => {
  const i = args.indexOf(flag)
  return i < 0 ? null : (args[i + 1] ?? null)
}

const repo = ['-R', conf.repo]

async function issueNow(number) {
  const r = await run('gh', ['issue', 'view', String(number), ...repo, '--json', 'state,labels'])
  if (r.code !== 0) return null
  const issue = JSON.parse(r.stdout)
  return { state: issue.state, labels: issue.labels.map((l) => l.name) }
}

/** Makes the task of this trial, the labels of the queue first. */
async function makeTask() {
  for (const [name, color] of [['agent', '1d76db'], ['agent:in-progress', 'fbca04'], ['agent:blocked', 'd93f0b']]) {
    await must('gh', ['label', 'create', name, ...repo, '--color', color, '--force'])
  }
  const url = (await must('gh', ['issue', 'create', ...repo, '--title', conf.title, '--body-file', join(BOX, 'task.md'), '--label', 'agent'])).trim()
  const number = Number(/\/issues\/([0-9]+)\s*$/.exec(url)?.[1])
  if (!Number.isInteger(number)) throw new NotTested(`gh issue create: ${oneLine(url)}`)
  tell({ issue: number })
  return number
}

/** The task from its issue to the removal of its workspace: lines 2–8. */
async function follow(lines, projectId, number, hooks) {
  const branch = `agent/issue-${number}`
  const settings = JSON.parse(readFileSync(join(PROJECT, '.agent-queue/config.json'), 'utf8')).plugin
  const view = async () => {
    const v = await plugin('queue.task', { projectId, number }, 30)
    return v.ok ? v.result : null
  }
  /** Why the plugin stopped the task, when it did. */
  const halted = (v) => (v !== null && (v.halt || v.stopped || (v.status === 'waiting' && v.reason)) ? oneLine(v.reason ?? JSON.stringify(v.halt ?? v.stopped)) : null)
  const stop = (n, why) => {
    lines.fail(n, why)
    throw new Stopped()
  }

  // The owner's press of «Одобрить подготовку», where the plugin has it (0.3.14 and newer): an older one has no such
  // request, and that is no failure of the trial. The press also makes the plugin read its queue at once.
  const approve = plugin('queue.approveSetup', { projectId }, 110)

  // 2. The setup of the workspace.
  const dir = await until(LIMIT.taken + LIMIT.setup, () => workspaceOf(branch))
  if (dir === null) stop(2, `рабочего места нет: ${halted(await view()) ?? 'плагин не взял задачу'}`)
  const mark = join(dir, '.trial/setup.txt')
  const setup = await until(LIMIT.setup, async () => {
    if (text(mark)?.trim() === dir) return 'done'
    if (agentsIn(dir).length === 0) {
      const why = halted(await view())
      return why === null ? null : { why }
    }
    // Orca starts the agent of this project only after the setup: an agent without its file — the setup did not run.
    await sleep(3000)
    return text(mark)?.trim() === dir ? 'done' : { why: `агент уже запущен, а файла .trial/setup.txt нет: Orca ${conf.orca} не выполнила подготовку` }
  })
  if (setup === 'done') lines.pass(2, 'файл .trial/setup.txt на месте')
  else lines.fail(2, setup?.why ?? `файла .trial/setup.txt нет за ${LIMIT.setup} с`)

  // 3. One agent, with the model of the settings.
  const agents = await until(LIMIT.agent, async () => {
    const seen = agentsIn(dir)
    if (seen.length > 0) return seen
    const why = halted(await view())
    return why === null ? null : { why }
  })
  if (agents === null || !Array.isArray(agents)) stop(3, `процесса агента нет: ${agents?.why ?? 'агент не запустился'}`)
  await sleep(3000)
  const now = agentsIn(dir)
  const [model, effort] = [valueOf(now[0]?.args ?? [], '--model'), valueOf(now[0]?.args ?? [], '--effort')]
  if (now.length !== 1) lines.fail(3, `процессов агента: ${now.length}`)
  else if (model !== settings.model || effort !== settings.effort) lines.fail(3, `в настройках ${settings.model} · ${settings.effort}, у агента ${model ?? 'без модели'} · ${effort ?? 'без effort'}`)
  else lines.pass(3, `один процесс, ${model} · ${effort}`)

  // 5 (its first half) and 4: the question comes after the rule was written down.
  const trial = join(dir, 'trials', conf.id)
  let v = null
  const asked = await until(LIMIT.rule + LIMIT.question, async () => {
    v = await view()
    if (halted(v) !== null) return { why: halted(v) }
    if (v?.status === 'waiting') return (await issueNow(number))?.labels.includes('agent:blocked') ? 'asked' : null
    return agentsIn(dir).length === 0 && (await sleep(5000), agentsIn(dir).length === 0) ? { why: 'процесса агента больше нет' } : null
  })
  const wrote = head(text(join(trial, 'rule.txt')) ?? '')
  const direct = await askRule(dir)
  if (wrote === '') lines.fail(4, 'агент его не записал')
  else if (direct.head === '' || direct.version !== conf.version) lines.fail(4, `сервер плагина не ответил прямо: ${direct.why ?? `версия ${direct.version}`}`)
  else if (wrote !== direct.head) lines.fail(4, 'у агента не тот текст, что отвечает плагин')
  else lines.pass(4, `ответ queue.rule плагина ${direct.version}`)

  // 5. «Ждёт тебя» and the answer of the owner.
  if (asked !== 'asked') stop(5, asked?.why ?? 'вопрос агента не попал в «Ждёт тебя»')
  const answered = await plugin('queue.answer', { projectId, number, text: conf.word }, 100)
  const got = await until(LIMIT.answer, () => (text(join(trial, 'answer.txt')) ?? '').trim() || null)
  if (got === null || got !== conf.word) stop(5, got === null ? `ответ не дошёл до агента: ${answered.ok ? 'файла с ответом нет' : answered.message}` : 'в файле другой ответ')
  lines.pass(5, 'метка agent:blocked, ответ — в файле')

  // 6. The lost connection: the agent waits in pause.sh; the connection goes before its next word to Claude. The person
  // looks at another workspace meanwhile (task #163): the main checkout is put into Orca's window, where the answer of
  // line 5 left the task's own — the plugin closes the agent's terminal and goes on with it, and the window stays.
  if ((await until(LIMIT.pause, () => existsSync(join(dir, '.trial/paused')), 500)) === null) stop(6, withHooks('агент не дошёл до обрыва связи', hooks))
  const before = { pids: agentsIn(dir).map((a) => a.pid), talks: conversations(dir) }
  let window = null
  if (watchesWindow(conf.version)) {
    await orca(['worktree', 'activate', '--worktree', `path:${PROJECT}`])
    window = { before: await mainInWindow(LIMIT.window), after: null }
  }
  forward.cut()
  writeFileSync(join(dir, '.trial/resume'), '')
  const errored = await until(LIMIT.error, async () => (await view())?.steps?.some((s) => s.error) || (agentsIn(dir).length === 0 ? 'gone' : null), 500)
  await sleep(2000)
  forward.restore()
  if (errored === null) stop(6, withHooks('плагин не заметил обрыва связи', hooks))
  // The word is read before the processes: one that is there while the new process is not is the old one's.
  const wordNow = () => (text(join(trial, 'after.txt')) ?? '').trim() || null
  const again = new Again(before.pids)
  await until(LIMIT.again, () => {
    const word = wordNow()
    return again.look(agentsIn(dir).map((a) => a.pid), word)
  }, 500)
  const word = again.fresh ? await until(LIMIT.after, wordNow) : null
  if (window !== null && again.fresh) window.after = await mainInWindow(5)
  const end = wentOn({ again, word, expected: conf.word, pids: agentsIn(dir).map((a) => a.pid), talks: { before: before.talks, now: conversations(dir) }, window, hooks })
  if (end.ok) lines.pass(6, end.why)
  else if (end.stopped) stop(6, end.why)
  else lines.fail(6, end.why)

  // 7. The self-check, the tests, the merge.
  const merged = await until(LIMIT.merge, async () => {
    const issue = await issueNow(number)
    if (issue?.state === 'CLOSED') {
      const pulls = await run('gh', ['pr', 'list', ...repo, '--head', branch, '--state', 'merged', '--json', 'number'])
      const pull = pulls.code === 0 ? JSON.parse(pulls.stdout)[0]?.number : undefined
      return pull === undefined ? { why: 'задача закрыта, а PR не влит' } : { pull }
    }
    if (issue?.labels.includes('agent:blocked')) return { why: halted(await view()) ?? 'задача остановлена (agent:blocked)' }
    return null
  }, 2000)
  if (!merged?.pull) stop(7, merged?.why ?? `PR не влит за ${LIMIT.merge / 60} мин`)
  lines.pass(7, `PR #${merged.pull} влит, задача #${number} закрыта`)

  // 8. The workspace and the branch are gone.
  let left = ''
  const gone = await until(LIMIT.gone, async () => {
    const heads = await run('git', ['ls-remote', '--heads', 'origin', branch], { cwd: PROJECT })
    left = [existsSync(dir) ? 'папка' : '', heads.code !== 0 || heads.stdout.trim() !== '' ? `ветка ${branch}` : ''].filter((x) => x !== '').join(' и ')
    return left === ''
  })
  if (gone === null) lines.fail(8, `осталась ${left}`)
  else lines.pass(8, 'папки и ветки нет')
  await approve
}

// --- the plugin's own tests on this Orca -----------------------------------------------------------------------------

async function ownTests() {
  const dir = join(BOX, 'plugin-tests')
  cpSync(join(BOX, 'plugin'), dir, { recursive: true })
  const env = { ...process.env }
  // The tests build their own world: nothing of the trial's Orca, nothing of its network.
  for (const key of ['HTTPS_PROXY', 'HTTP_PROXY', 'NO_PROXY', 'ORCA_USER_DATA_PATH']) delete env[key]
  const [check, tests] = await Promise.all(['check', 'test'].map((what) => run(CLI, ['plugin', what, '.'], { cwd: dir, seconds: LIMIT.tests, env })))
  writeFileSync(join(BOX, 'logs/plugin-check.log'), check.stdout + check.stderr)
  writeFileSync(join(BOX, 'logs/plugin-test.log'), tests.stdout + tests.stderr)
  const count = (word) => Number(new RegExp(`^\\W*${word} ([0-9]+)$`, 'm').exec(tests.stdout + tests.stderr)?.[1] ?? NaN)
  const [all, good] = [count('tests'), count('pass')]
  const why = [
    check.code === 0 ? '' : `plugin check: ${oneLine((check.stdout + check.stderr).trim().split('\n').slice(-3).join(' '))}`,
    tests.code === 0 ? '' : `plugin test: прошли ${Number.isNaN(good) ? '?' : good} из ${Number.isNaN(all) ? '?' : all}`
  ].filter((x) => x !== '')
  const result = { ok: why.length === 0, passed: Number.isNaN(good) ? null : good, all: Number.isNaN(all) ? null : all, why: why.join('; ') || null }
  tell({ tests: result })
  say(result.ok ? `Тесты плагина на ${conf.orca}: все прошли${result.all === null ? '' : ` (${result.passed} из ${result.all})`}` : `Тесты плагина на ${conf.orca}: не прошли — ${result.why}`)
}

// --- the trial -------------------------------------------------------------------------------------------------------

/** The project of the trial: its repository, brought to what orca-check/probe-repo/ holds. */
async function prepareProject() {
  await must('git', ['clone', '--quiet', `https://github.com/${conf.repo}.git`, PROJECT], { seconds: 120 })
  cpSync(join(BOX, 'kit/probe-repo'), PROJECT, { recursive: true })
  await must('git', ['add', '-A'], { cwd: PROJECT })
  if ((await run('git', ['diff', '--cached', '--quiet'], { cwd: PROJECT })).code === 0) return
  await must('git', ['commit', '--quiet', '-m', 'Пробный проект: файлы из orca-check/probe-repo/ agent-queue-kit'], { cwd: PROJECT })
  await must('git', ['push', '--quiet', 'origin', 'HEAD:master'], { cwd: PROJECT })
}

/** What a person needs to find the cause of a ✗: the words of the plugin and the task as it saw it. */
async function keepLogs(projectId, number) {
  writeFileSync(join(BOX, 'logs/plugin.log'), (await run(CLI, ['plugin', 'logs', PLUGIN])).stdout)
  if (number === null) return
  writeFileSync(join(BOX, 'logs/task.json'), JSON.stringify(await plugin('queue.task', { projectId, number }), null, 2))
  const terminals = await orca(['terminal', 'list'])
  const shown = []
  for (const t of terminals.result?.terminals ?? []) shown.push(`=== ${t.title}\n${(await run(CLI, ['terminal', 'read', '--terminal', t.handle, '--screen'])).stdout}`)
  writeFileSync(join(BOX, 'logs/terminals.txt'), shown.join('\n'))
}

const lines = new Lines((line) => tell({ show: line }))
try {
  mkdirSync(join(BOX, 'logs'), { recursive: true })
  await prepareHome()
  const project = prepareProject()
  project.catch(() => undefined) // told below, where it is waited for
  await startOrca()
  say(`Orca ${conf.orca} запущена рядом, твоя Orca ${conf.owner ?? ''} не тронута`.replace('  ', ' '))
  // Before the plugin is loaded, never beside it: its tests start servers of their own on the port of its MCP server.
  await Promise.all([ownTests(), project])
  const hooks = await hooksOn()
  let projectId = null
  let number = null
  try {
    say('Пробная задача:')
    projectId = await connect(lines)
    number = await makeTask()
    await follow(lines, projectId, number, hooks)
  } catch (error) {
    if (!(error instanceof Stopped)) throw error
  }
  const ends = lines.close()
  if (ends.some((l) => !l.ok)) await keepLogs(projectId, number)
  tell({ lines: ends })
} catch (error) {
  tell({ notTested: error instanceof NotTested ? error.message : `ошибка пробы: ${oneLine(error?.stack ?? error)}` })
}
tell({ end: true })
process.exit(0)
