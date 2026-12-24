#!/usr/bin/env node
// The trial of the plugin on an Orca (README, «Проверка новой Orca»): one command, no person needed.
//
//   node orca-check/probe.mjs [--orca latest|1.4.321] [--plugin v0.3.15|<commit>] [--out result.json] [--logs DIR]
//                             [--app FILE]
//
// --orca    the version of Orca; without it — the newest release
// --plugin  the plugin under test: a tag or a commit of this repository; without it — the version that stands in the
//           Orca of this computer
// --out     where the result goes, for the checker (orca-check/check.mjs)
// --logs    where the logs of the trial are copied; with a ✗ — what the terminals showed too: never into an issue
// --app     an AppImage downloaded already; its sum is checked all the same
//
// It downloads Orca and checks its sha512, runs it beside the owner's in a sandbox — its own network, its own profile, a
// layer over the home directory that vanishes —, loads the plugin there, runs the plugin's own tests on that Orca, and
// follows one real task of the trial repository through eight lines (orca-check/lines.mjs, orca-check/inside.mjs). Then
// it removes everything it made and compares the owner's Orca with what it was.
//
// Code 0 — all eight lines ✓ and the plugin's own tests passed; 1 — something is ✗; 2 — «не проверял»: the trial did not
// come to its end, and nothing is said of the plugin; 64 — a wrong argument.
import { spawn } from 'node:child_process'
import { createHash } from 'node:crypto'
import { createReadStream, existsSync } from 'node:fs'
import { cp, mkdir, mkdtemp, open, readFile, readdir, rm, writeFile } from 'node:fs/promises'
import { homedir } from 'node:os'
import { dirname, join, resolve } from 'node:path'
import { createInterface } from 'node:readline'
import { fileURLToPath } from 'node:url'
import { parseArgs } from 'node:util'
import { green, total } from './lines.mjs'
import { startProxy } from './network.mjs'
import { ORCA_REPO, RELEASES, filesOf, sumOf, versionOf, versionsOf } from './releases.mjs'
import { oneLine, orcaCli, run, which } from './sys.mjs'

const HERE = dirname(fileURLToPath(import.meta.url))
const KIT = dirname(HERE)
/** The repository of the trial tasks: the owner's, private, with nothing but what the trials wrote. */
const PROBE_REPO = 'Yeleup/agent-queue-probe'
/** Where the trials work: on the disk — an Orca is a gigabyte, and /tmp may be memory. */
const WORK = process.env.AGENT_QUEUE_TRIAL_DIR?.trim() || '/var/tmp'
const PREFIX = 'agent-queue-orca-trial-'
/** The whole trial, the download included. */
const HOUR_MS = 3600_000

class NotTested extends Error {}

const say = (text) => console.log(`● ${text}`)

/** The trial was stopped from outside: what it is waiting for ends at once. */
const stopping = new AbortController()

async function must(what, file, args, options) {
  const r = await run(file, args, { ...options, signal: stopping.signal })
  if (r.code !== 0) throw new NotTested(`${what}: ${oneLine(r.stderr || r.stdout) || `код ${r.code}`}`)
  return r.stdout
}

// --- the owner's Orca: only read -------------------------------------------------------------------------------------

/** What must be the same after the trial: the version, the plugins and the settings of the owner's Orca. */
async function ownerOrca() {
  const json = async (args) => {
    const r = await run(orcaCli(), [...args, '--json'], { seconds: 30 })
    try {
      return JSON.parse(r.stdout).result
    } catch {
      return null
    }
  }
  const [status, plugins] = await Promise.all([json(['status']), json(['plugin', 'list'])])
  const list = plugins?.plugins?.map((p) => `${p.pluginKey} ${p.version} ${p.status === 'disabled' ? 'off' : 'on'}`).sort() ?? null
  const profile = process.env.ORCA_USER_DATA_PATH?.trim() || join(process.env.XDG_CONFIG_HOME?.trim() || join(homedir(), '.config'), 'orca')
  const lock = await readFile(join(profile, 'plugins/plugins.lock.json')).then((b) => createHash('sha256').update(b).digest('hex'), () => null)
  return {
    version: status?.runtime?.appVersion ?? null,
    plugins: list === null ? null : [...list, `lock ${lock}`].join('\n'),
    settings: await settingsHash(profile),
    kit: plugins?.plugins?.find((p) => p.pluginKey === 'yeleup.agent-queue')?.version ?? null
  }
}

/** The hash Orca itself keeps of its settings in the store of the profile; null — this Orca keeps them otherwise. */
async function settingsHash(profile) {
  const warn = process.emitWarning
  try {
    // Node calls its SQLite experimental: the person who reads the trial needs no such line.
    process.emitWarning = () => undefined
    const { DatabaseSync } = await import('node:sqlite')
    const hashes = []
    for (const name of (await readdir(join(profile, 'profiles'))).sort()) {
      const file = join(profile, 'profiles', name, 'profile-state.db')
      if (!existsSync(file)) continue
      const db = new DatabaseSync(file, { readOnly: true })
      const row = db.prepare("SELECT content_hash AS hash FROM profile_state_documents WHERE domain = 'settings'").get()
      db.close()
      hashes.push(`${name} ${row?.hash}`)
    }
    return hashes.length > 0 ? hashes.join('\n') : null
  } catch {
    return null
  } finally {
    process.emitWarning = warn
  }
}

/** What of the owner's Orca is not as it was: a trial cannot write there, so it is the owner's own change — or a hole. */
function changesOf(before, after) {
  const out = []
  if (before.version !== after.version) out.push(`версия: была ${before.version ?? '—'}, стала ${after.version ?? '—'}`)
  if (before.plugins !== after.plugins) out.push('плагины')
  if (before.settings !== after.settings) out.push('настройки')
  return out
}

/** What could not be read of the owner's Orca: nothing is said of it. */
const unreadOf = (owner) => [owner.version === null && 'версию', owner.plugins === null && 'плагины', owner.settings === null && 'настройки'].filter(Boolean)

// --- what the trial needs --------------------------------------------------------------------------------------------

/** The time the login of Claude is still good for: the trial must not renew it (the renewed login would vanish with the
 *  sandbox, and the owner's own would end). Null — no login with an end was found. */
async function claudeLogin() {
  try {
    const { claudeAiOauth } = JSON.parse(await readFile(join(homedir(), '.claude/.credentials.json'), 'utf8'))
    return typeof claudeAiOauth?.expiresAt === 'number' ? claudeAiOauth.expiresAt : null
  } catch {
    return null
  }
}

async function checkLogin(until) {
  const end = await claudeLogin()
  if (end !== null && end < until) {
    const minutes = Math.max(0, Math.round((end - Date.now()) / 60_000))
    throw new NotTested(`вход Claude Code действует ещё ${minutes} мин, на пробу не хватит — он продлится сам, когда Claude Code поработает`)
  }
}

/** Downloads the AppImage of the version and checks its sum; `given` — a file downloaded before. */
async function download(version, dir, given) {
  const { app, sums } = filesOf(process.arch)
  const get = (name, seconds) => must(`Orca ${version} не скачалась`, 'gh', ['release', 'download', `v${version}`, '-R', ORCA_REPO, '-p', name, '-D', dir, '--clobber'], { seconds })
  await Promise.all([get(sums, 120), given ? cp(resolve(given), join(dir, app)) : get(app, 2400)])
  const expected = sumOf(await readFile(join(dir, sums), 'utf8'), app)
  if (expected === null) throw new NotTested(`в ${sums} нет суммы файла ${app}`)
  const hash = createHash('sha512')
  for await (const chunk of createReadStream(join(dir, app))) hash.update(chunk)
  if (hash.digest('base64') !== expected) throw new NotTested(`сумма файла ${app} не сошлась с ${sums}`)
  // Unpacked without a network and with nothing to write to but this directory.
  await must('AppImage не распаковался', 'chmod', ['+x', join(dir, app)])
  await must('AppImage не распаковался', 'bwrap', ['--ro-bind', '/', '/', '--dev', '/dev', '--proc', '/proc', '--unshare-all', '--die-with-parent', '--bind', dir, dir, '--chdir', dir, `./${app}`, '--appimage-extract'], { seconds: 300 })
  await rm(join(dir, app))
  return join(dir, 'squashfs-root')
}

/** The plugin's files at a tag or a commit of this repository. */
async function plugin(ref, dir) {
  const commit = async () => (await run('git', ['-C', KIT, 'rev-parse', '--verify', '--quiet', `${ref}^{commit}`])).stdout.trim()
  let sha = await commit()
  if (sha === '') {
    await run('git', ['-C', KIT, 'fetch', '--quiet', '--tags', 'origin'], { seconds: 120 })
    sha = await commit()
  }
  if (sha === '') throw new NotTested(`плагина ${ref} в репозитории нет`)
  await mkdir(dir)
  const tar = join(dir, '..', 'plugin.tar')
  await must('плагин не распаковался', 'git', ['-C', KIT, 'archive', '--format=tar', '-o', tar, sha])
  await must('плагин не распаковался', 'tar', ['-xf', tar, '-C', dir])
  await rm(tar)
  return { commit: sha, version: JSON.parse(await readFile(join(dir, 'orca-plugin.json'), 'utf8')).version }
}

/** The screen of the trial: Xvfb of this computer, else of Ubuntu's archive — nothing is installed. */
async function screen(dir) {
  const own = which('Xvfb')
  if (own !== null) return own
  await mkdir(dir)
  await must('Xvfb не скачался', 'apt-get', ['download', 'xvfb'], { cwd: dir, seconds: 120 })
  const deb = (await readdir(dir)).find((n) => n.endsWith('.deb'))
  await must('Xvfb не распаковался', 'dpkg', ['-x', join(dir, deb), join(dir, 'x')])
  return '/tmp/trial/xvfb/x/usr/bin/Xvfb'
}

// --- what a trial leaves ---------------------------------------------------------------------------------------------

/** Nothing of a trial stays open in its repository: its tasks, pull requests and branches. One trial runs at a time, so
 *  what is open is of this one, or of one that was killed. */
async function closeTasks() {
  const list = async (what) => JSON.parse((await run('gh', [what, 'list', '-R', PROBE_REPO, '--state', 'open', '--limit', '100', '--json', 'number,title'])).stdout || '[]')
  const left = []
  for (const pull of await list('pr')) await run('gh', ['pr', 'close', String(pull.number), '-R', PROBE_REPO])
  for (const issue of (await list('issue')).filter((i) => i.title.startsWith('Проба '))) {
    const r = await run('gh', ['issue', 'close', String(issue.number), '-R', PROBE_REPO, '--reason', 'not planned', '--comment', 'Проба кончилась, задача закрыта ею.'])
    if (r.code !== 0) left.push(`задача #${issue.number}`)
  }
  const refs = await run('gh', ['api', `repos/${PROBE_REPO}/git/matching-refs/heads/agent/issue-`, '--jq', '.[].ref'])
  for (const ref of refs.stdout.split('\n').filter((r) => r !== '')) {
    if ((await run('gh', ['api', '-X', 'DELETE', `repos/${PROBE_REPO}/git/${ref}`])).code !== 0) left.push(ref)
  }
  return left
}

const alive = (pid) => {
  try {
    process.kill(pid, 0)
    return true
  } catch (error) {
    return error.code === 'EPERM'
  }
}

/** One trial at a time: two would share the repository of their tasks. What a killed one left is removed. */
async function begin() {
  const lock = join(WORK, `${PREFIX}lock`)
  const other = Number(await readFile(lock, 'utf8').catch(() => ''))
  if (other && other !== process.pid && alive(other)) throw new NotTested(`идёт другая проба (процесс ${other})`)
  await rm(lock, { force: true })
  const file = await open(lock, 'wx', 0o600).catch(() => null)
  if (file === null) throw new NotTested('идёт другая проба')
  await file.writeFile(String(process.pid))
  await file.close()
  for (const name of await readdir(WORK)) if (name.startsWith(PREFIX) && name !== `${PREFIX}lock`) await rm(join(WORK, name), { recursive: true, force: true })
  return { dir: await mkdtemp(join(WORK, PREFIX)), end: () => rm(lock, { force: true }) }
}

// --- the sandbox -----------------------------------------------------------------------------------------------------

/**
 * The arguments of bwrap: this computer read-only; the home directory under a layer in memory, so that Claude Code and
 * gh are signed in and nothing written stays; without the ssh keys, the profile of the owner's Orca, the keyring and the
 * sockets of the session; processes and network of its own.
 */
export function sandboxArgs({ home, box, tmp, app, xvfb, plugin, kit, command }) {
  return [
    '--ro-bind', '/', '/', '--dev', '/dev', '--proc', '/proc',
    '--unshare-pid', '--unshare-net', '--unshare-ipc', '--die-with-parent', '--new-session',
    '--overlay-src', home, '--tmp-overlay', home,
    '--tmpfs', join(home, '.ssh'), '--tmpfs', join(home, '.config/orca'), '--tmpfs', join(home, '.local/share/keyrings'),
    '--tmpfs', '/run/user',
    '--bind', tmp, '/tmp', '--dir', '/tmp/trial', '--bind', box, '/tmp/trial',
    '--ro-bind', app, '/tmp/trial/app', '--ro-bind', plugin, '/tmp/trial/plugin', '--ro-bind', kit, '/tmp/trial/kit',
    ...(xvfb === null ? [] : ['--ro-bind', xvfb, '/tmp/trial/xvfb']),
    '--chdir', '/tmp/trial', ...command
  ]
}

/** Runs the inner part, tells its words on, and gives what it found. */
async function runInside(work, conf, left, xvfb, track) {
  const token = (await must('gh не вошёл в GitHub', 'gh', ['auth', 'token'])).trim()
  const home = homedir()
  for (const dir of ['.ssh', '.config/orca', '.local/share/keyrings']) if (!existsSync(join(home, dir))) throw new NotTested(`нет папки ~/${dir}: песочницу не собрать`)
  const env = { HOME: home, USER: process.env.USER ?? '', LANG: process.env.LANG ?? 'C.UTF-8', SHELL: '/bin/bash', TERM: 'xterm-256color', PATH: `${join(home, '.local/bin')}:/usr/local/bin:/usr/bin:/bin` }
  const args = sandboxArgs({
    home,
    box: join(work, 'box'),
    tmp: join(work, 'tmp'),
    app: join(work, 'download/squashfs-root'),
    xvfb,
    plugin: join(work, 'plugin'),
    kit: join(work, 'kit'),
    command: [process.execPath, '/tmp/trial/kit/inside.mjs']
  })
  const child = spawn(which('bwrap'), args, { env, stdio: ['pipe', 'pipe', 'pipe'] })
  track(child)
  const closed = new Promise((done) => child.on('close', done))
  child.on('error', () => undefined)
  child.stdin.on('error', () => undefined)
  child.stdin.end(JSON.stringify({ gh: token }))
  let words = ''
  child.stderr.on('data', (chunk) => (words = (words + chunk).slice(-2000)))
  const result = { lines: null, tests: null, notTested: null, issue: null }
  let late = false
  const timer = setTimeout(() => {
    late = true
    child.kill('SIGKILL')
  }, left)
  for await (const raw of createInterface({ input: child.stdout })) {
    let event
    try {
      event = JSON.parse(raw)
    } catch {
      continue
    }
    if (event.say) say(event.say)
    if (event.show) console.log(event.show)
    if (event.issue) result.issue = event.issue
    if (event.tests) result.tests = event.tests
    if (event.lines) result.lines = event.lines
    if (event.notTested) result.notTested = event.notTested
  }
  await closed
  clearTimeout(timer)
  if (late) result.notTested = 'проба шла дольше часа'
  else if (result.lines === null && result.notTested === null) result.notTested = `проба оборвалась: ${oneLine(words) || 'без слов'}`
  return result
}

// --- the command -----------------------------------------------------------------------------------------------------

async function trial(options) {
  const started = Date.now()
  const result = { orca: options.orca ?? 'latest', plugin: options.plugin ?? '', at: new Date(started).toISOString() }
  let place = null
  let proxy = null
  let child = null
  let before = null
  // A trial that is stopped removes what it made as one that ended: the sandbox dies, the rest goes on below.
  let stopped = null
  const stop = (signal) => {
    stopped = signal
    stopping.abort()
    child?.kill('SIGKILL')
  }
  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(signal, stop)
  const going = () => {
    if (stopped !== null) throw new NotTested('')
  }
  try {
    if (process.platform !== 'linux') throw new NotTested('проба идёт только на Linux')
    for (const name of ['bwrap', 'gh', 'git', 'claude', 'tar']) if (which(name) === null) throw new NotTested(`на компьютере нет ${name}`)
    place = await begin()
    before = await ownerOrca()
    const ref = options.plugin ?? (before.kit === null ? null : `v${before.kit}`)
    if (ref === null) throw new NotTested('в твоей Orca плагина Agent Queue нет, а --plugin не назван')
    result.plugin = ref
    await checkLogin(started + HOUR_MS / 2)
    if (options.orca === undefined || options.orca === 'latest') {
      const releases = JSON.parse(await must('GitHub не ответил', 'gh', ['api', RELEASES]))
      const newest = versionsOf(releases, process.arch)[0]
      if (newest === undefined) throw new NotTested(`в ${ORCA_REPO} нет выпусков Orca`)
      result.orca = newest
    } else result.orca = versionOf(options.orca)
    going()
    const work = place.dir
    for (const name of ['box', 'tmp', 'download']) await mkdir(join(work, name))
    await cp(HERE, join(work, 'kit'), { recursive: true })
    const [, tested, xvfb] = await Promise.all([
      download(result.orca, join(work, 'download'), options.app).then(() => say(`Orca ${result.orca} скачана, сумма сошлась`)),
      plugin(ref, join(work, 'plugin')),
      screen(join(work, 'xvfb')),
      closeTasks()
    ])
    going()
    Object.assign(result, { version: tested.version, commit: tested.commit })
    const id = `${new Date(started).toISOString().slice(0, 19).replace(/[:]/g, '-')}Z`
    const conf = {
      id,
      orca: result.orca,
      owner: before.version,
      version: tested.version,
      repo: PROBE_REPO,
      title: `Проба ${id}: Orca ${result.orca}, плагин ${tested.version}`,
      // A word no agent would write by itself.
      word: `слово${createHash('sha256').update(id).digest('hex').slice(0, 6)}`,
      gh: which('gh'),
      xvfb
    }
    await writeFile(join(work, 'box/conf.json'), JSON.stringify(conf))
    await writeFile(join(work, 'box/task.md'), (await readFile(join(HERE, 'probe-task.md'), 'utf8')).replaceAll('{{id}}', id))
    proxy = await startProxy(join(work, 'box/proxy.sock'))
    const left = started + HOUR_MS - Date.now()
    await checkLogin(Date.now() + Math.min(left, HOUR_MS / 2))
    say(`Плагин ${tested.version} (${ref === `v${tested.version}` ? `тег ${ref}` : `коммит ${tested.commit.slice(0, 7)}`})`)
    const found = await runInside(work, conf, left, existsSync(join(work, 'xvfb')) ? join(work, 'xvfb') : null, (c) => (child = c))
    going()
    Object.assign(result, found)
    if (options.logs && existsSync(join(work, 'box/logs'))) await cp(join(work, 'box/logs'), resolve(options.logs), { recursive: true })
  } catch (error) {
    result.notTested = stopped !== null ? `пробу остановили (${stopped})` : error instanceof NotTested ? error.message : `ошибка пробы: ${oneLine(error?.stack ?? error)}`
  }
  // Whatever happened: nothing of the trial stays.
  await proxy?.close()
  if (place !== null) {
    result.left = await closeTasks().catch((error) => [`не проверил ${PROBE_REPO}: ${oneLine(error.message)}`])
    await rm(place.dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 500 }).catch(() => result.left.push(place.dir))
    await place.end()
  }
  if (before !== null) {
    const after = await ownerOrca()
    result.owner = { version: before.version, changed: changesOf(before, after), unread: [...new Set([...unreadOf(before), ...unreadOf(after)])] }
  }
  result.seconds = Math.round((Date.now() - started) / 1000)
  return result
}

function print(result) {
  if (result.notTested) {
    // Lines of a trial that did not come to its end say nothing of the plugin.
    say(`не проверял: ${result.notTested}`)
  } else {
    say(`${total(result.lines)}${result.tests?.ok === false ? `; тесты плагина не прошли — ${result.tests.why}` : ''}`)
  }
  if (result.owner) {
    const { version, changed, unread } = result.owner
    if (changed.length > 0) say(`В твоей Orca за это время изменилось: ${changed.join(', ')}`)
    else if (unread.length === 0) say(`Твоя Orca ${version}: версия, плагины и настройки те же`)
    if (unread.length > 0) say(`Не сверил в твоей Orca: ${unread.join(', ')} — прочитать не удалось`)
  }
  if (result.left?.length > 0) say(`Не убрано: ${result.left.join(', ')}`)
  say(`Прошло ${Math.floor(result.seconds / 60)} мин ${result.seconds % 60} с`)
}

const USAGE = 'usage: node orca-check/probe.mjs [--orca latest|<version>] [--plugin <tag|commit>] [--out FILE] [--logs DIR] [--app FILE]'

async function main() {
  let options
  try {
    options = parseArgs({ options: { orca: { type: 'string' }, plugin: { type: 'string' }, out: { type: 'string' }, logs: { type: 'string' }, app: { type: 'string' } } }).values
    if (options.orca !== undefined && options.orca !== 'latest' && versionOf(options.orca) === null) throw new Error(`--orca ${options.orca}: not a version`)
    if (options.plugin?.startsWith('-')) throw new Error(`--plugin ${options.plugin}: not a tag or a commit`)
  } catch (error) {
    console.error(`${error.message}\n${USAGE}`)
    return 64
  }
  const result = await trial(options)
  print(result)
  if (options.out) await writeFile(resolve(options.out), `${JSON.stringify(result, null, 2)}\n`)
  if (result.notTested) return 2
  return green(result) ? 0 : 1
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) process.exitCode = await main()
