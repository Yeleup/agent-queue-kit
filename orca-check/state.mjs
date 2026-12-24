// What the checker of new Orca versions remembers between its runs, and whether there is a reason for a run (README,
// «Проверка новой Orca»). The state lives outside every repository, in the user's state directory of this computer:
// `state.json`, `lock.json` — one check at a time — and `pages/`, the pages shown to the owner, kept unchanged.
//
//   reasonOf(state, world, now)   why the checker should run now: a merged repair of the plugin that is not released or
//                                 does not stand at the owner yet, then a new Orca; null — no run
//   pluginOf(reason, installed)   the plugin the trial runs: the version that stands at the owner for a new Orca, the
//                                 commit of the merge for a repair
//   tested / notTested / …        the changes of the state
//
// Pure functions and the few that read and write these files; no network, no Orca.
import { mkdir, open, readFile, rename, rm, stat, writeFile } from 'node:fs/promises'
import { homedir } from 'node:os'
import { dirname, join } from 'node:path'
import { compareVersions } from './releases.mjs'

/** A new Orca is taken at most once in this time; the reason itself is looked for every hour. */
export const DAY_MS = 24 * 3600_000
/** A check older than this has died (its session was closed): the next one may begin. Longer than a trial (an hour)
 *  with the reading and the page after it. */
export const LOCK_MS = 3 * 3600_000
/** The trials of one version in a row that did not come to their end and are tried again after an hour; then once a day. */
export const HOURLY_TRIES = 3

/**
 * The state. `tested` — the newest Orca whose trial came to its end; `notTested` — the last one whose trial did not,
 * with the tries in a row; `repairs` — the repairs of the plugin in its queue or merged, until their version stands at
 * the owner; `refused` — the ideas the owner said «Не надо» to; `shown` — the pages the owner was given.
 *
 * @typedef {{ orca: string, plugin: string, passed: number, at: string }} Tested
 * @typedef {{ issue: number, orca: string, keys: string[], titles: string[], at: string,
 *   trial: { commit: string, ok: boolean, lines: object[], at: string } | null, released: string | null, asked: boolean }} Repair
 * @typedef {{ kind: 'idea' | 'repair', key: string, title: string, heading: string, issue: number | null,
 *   status: 'asked' | 'approved' | 'refused' | 'changes' | 'queued' }} Item   the whole finding besides
 * @typedef {{ page: string, orca: string, at: string, sha256: string, link: string | null, id: string | null,
 *   expiry: string | null, result: object, items: Item[] }} Shown   `page` — its directory in `pages/`
 */
export const emptyState = () => ({ version: 1, tested: null, notTested: null, repairs: [], refused: [], shown: [] })

// --- the reason ------------------------------------------------------------------------------------------------------

/**
 * What GitHub and the owner's Orca say now: the versions of Orca that are out, newest first; the plugin's version that
 * stands at the owner; the tasks of the repairs; what the catalog of plugins gives (asked only when a release waits).
 *
 * @typedef {{ orca: string[], installed: string | null, catalog: { version: string, mirror: boolean } | null,
 *   tasks: Record<number, { state: 'open' | 'closed' | 'merged', commit?: string, version?: string }> }} World
 */

const stands = (installed, version) => installed !== null && compareVersions(installed, version) >= 0

/** The reason of a repair, or null: its task is open or closed without a merge, its trial failed on this very commit,
 *  its release waits for the catalog or for the owner. */
function reasonOfRepair(repair, world) {
  const task = world.tasks[repair.issue]
  if (!task || task.state !== 'merged') return null
  const at = { orca: repair.orca, issues: [repair.issue], version: task.version }
  const trial = repair.trial && repair.trial.commit === task.commit ? repair.trial : null
  if (trial === null) return { kind: 'merged', ...at, commit: task.commit, tested: false }
  if (!trial.ok) return null
  if (stands(world.installed, task.version)) return { kind: 'installed', ...at }
  if (repair.asked) return null
  if (!repair.released) return { kind: 'merged', ...at, commit: task.commit, tested: true }
  if (world.catalog !== null && world.catalog.mirror && compareVersions(world.catalog.version, task.version) >= 0) return { kind: 'install', ...at }
  return null
}

const ORDER = { installed: 0, install: 1, merged: 2 }

/**
 * Why the checker should run now; null — no reason, no agent is started. A merged repair comes first and waits for no
 * day; a new Orca — only the newest one, never one tested already, at most one in DAY_MS. A trial that did not come to
 * its end tests nothing: the version is tried again after an hour, after HOURLY_TRIES in a row — once a day.
 */
export function reasonOf(state, world, now) {
  const repairs = state.repairs.map((r) => reasonOfRepair(r, world)).filter((r) => r !== null)
  if (repairs.length > 0) {
    repairs.sort((a, b) => ORDER[a.kind] - ORDER[b.kind] || compareVersions(b.version, a.version))
    const first = repairs[0]
    // Repairs merged one after another go out together: the newest commit holds them all.
    return { ...first, issues: repairs.filter((r) => r.kind === first.kind && r.orca === first.orca).flatMap((r) => r.issues).sort((a, b) => a - b) }
  }
  const newest = world.orca[0]
  if (newest === undefined) return null
  if (state.tested !== null) {
    if (compareVersions(newest, state.tested.orca) <= 0) return null
    if (now - Date.parse(state.tested.at) < DAY_MS) return null
  }
  const failed = state.notTested
  if (failed !== null && failed.orca === newest && failed.tries >= HOURLY_TRIES && now - Date.parse(failed.at) < DAY_MS) return null
  return { kind: 'orca', orca: newest, from: state.tested?.orca ?? null }
}

/** The plugin of the trial: for a new Orca the version that stands at the owner — never `master`, which the owner does
 *  not have —, for a merged repair the commit of its merge. Null: the plugin does not stand at the owner. */
export function pluginOf(reason, installed) {
  if (reason.kind === 'merged') return reason.commit
  if (reason.kind === 'orca') return installed === null ? null : `v${installed}`
  return `v${reason.version}`
}

// --- the changes of the state ----------------------------------------------------------------------------------------

/** A trial of a new Orca came to its end: tested, whatever its lines say. */
export function tested(state, trial, now) {
  return { ...state, tested: { ...trial, at: new Date(now).toISOString() }, notTested: null }
}

/** A trial did not come to its end: the version stays untested. */
export function notTested(state, orca, why, now) {
  const tries = state.notTested?.orca === orca ? state.notTested.tries + 1 : 1
  return { ...state, notTested: { orca, why, tries, at: new Date(now).toISOString() } }
}

/** The trial of a merged repair came to its end, on the commit of its merge. */
export function repairTested(state, issues, trial, now) {
  const at = new Date(now).toISOString()
  return { ...state, notTested: null, repairs: state.repairs.map((r) => (issues.includes(r.issue) ? { ...r, trial: { ...trial, at } } : r)) }
}

export const change = (state, issues, patch) => ({
  ...state,
  repairs: state.repairs.map((r) => (issues.includes(r.issue) ? { ...r, ...patch } : r))
})

/** What is still broken on an Orca besides the repairs that came out: other repairs not merged, and repairs the owner
 *  was asked about — while one is left, this Orca may not be installed. */
export function waitsOn(state, orca, done) {
  const repairs = state.repairs.filter((r) => r.orca === orca && !done.includes(r.issue))
  const queued = new Set(state.repairs.flatMap((r) => r.keys))
  const last = new Map(state.shown.filter((s) => s.orca === orca).flatMap((s) => s.items.filter((x) => x.kind === 'repair').map((x) => [x.key, x])))
  return [...repairs.flatMap((r) => r.titles), ...[...last.values()].filter((x) => x.status !== 'queued' && !queued.has(x.key)).map((x) => x.title)]
}

/** Without the repairs that are done with: standing at the owner and told. */
export const without = (state, issues) => ({ ...state, repairs: state.repairs.filter((r) => !issues.includes(r.issue)) })

/** The owner's answer to a question of a page (`n` — its place on it, from 0): an idea refused is remembered for every
 *  next check. A repair refused is no idea: what is broken stays broken, and the next check says so again. */
export function answered(state, page, n, answer, now) {
  const item = page.items[n]
  const shown = state.shown.map((s) => (s.page === page.page ? { ...s, items: s.items.map((x, i) => (i === n ? { ...x, status: answer } : x)) } : s))
  const refused =
    answer === 'refused' && item.kind === 'idea' && !state.refused.some((r) => r.key === item.key)
      ? [...state.refused, { key: item.key, title: item.title, orca: page.orca, at: new Date(now).toISOString() }]
      : state.refused
  return { ...state, shown, refused }
}

// --- the files -------------------------------------------------------------------------------------------------------

/** The directory of the state: $AGENT_QUEUE_ORCA_CHECK_DIR (the tests' own), else the user's state directory. */
export function stateDir(env = process.env) {
  const own = env.AGENT_QUEUE_ORCA_CHECK_DIR?.trim()
  if (own) return own
  return join(env.XDG_STATE_HOME?.trim() || join(env.HOME ?? homedir(), '.local', 'state'), 'agent-queue-orca-check')
}

const missing = (error) => error.code === 'ENOENT'

/** The state; an empty one when there is none yet. A file that does not read is an error, never «nothing tested». */
export async function readState(dir) {
  let text
  try {
    text = await readFile(join(dir, 'state.json'), 'utf8')
  } catch (error) {
    if (missing(error)) return emptyState()
    throw error
  }
  const value = JSON.parse(text)
  if (value === null || typeof value !== 'object' || value.version !== 1) throw new Error(`${join(dir, 'state.json')}: not a state of version 1`)
  return { ...emptyState(), ...value }
}

export async function writeState(dir, state) {
  const file = join(dir, 'state.json')
  await mkdir(dirname(file), { recursive: true })
  const next = `${file}.${process.pid}.tmp`
  await writeFile(next, `${JSON.stringify(state, null, 2)}\n`, { mode: 0o600 })
  await rename(next, file)
}

/** The check that goes on now; null — none, or one that died longer than LOCK_MS ago. */
export async function readLock(dir, now) {
  try {
    const lock = JSON.parse(await readFile(join(dir, 'lock.json'), 'utf8'))
    return now - Date.parse(lock.at) < LOCK_MS ? lock : null
  } catch (error) {
    if (missing(error)) return null
    // Not written whole: as old as the file.
    const age = await stat(join(dir, 'lock.json')).then((s) => now - s.mtimeMs, () => LOCK_MS)
    if (age < LOCK_MS) return { at: new Date(now - age).toISOString(), reason: { kind: 'orca', orca: '?', from: null }, installed: null }
    return null
  }
}

/** Begins a check: false when another one goes on. Two at once: only one creates the file. */
export async function takeLock(dir, lock, now) {
  await mkdir(dir, { recursive: true })
  if ((await readLock(dir, now)) !== null) return false
  await rm(join(dir, 'lock.json'), { force: true })
  try {
    const file = await open(join(dir, 'lock.json'), 'wx', 0o600)
    await file.writeFile(`${JSON.stringify(lock)}\n`)
    await file.close()
    return true
  } catch (error) {
    if (error.code === 'EEXIST') return false
    throw error
  }
}

export const dropLock = (dir) => rm(join(dir, 'lock.json'), { force: true })
