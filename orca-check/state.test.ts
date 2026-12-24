import { mkdtemp, rm, utimes, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { assert, test } from 'orca/testing'
import { DAY_MS, HOURLY_TRIES, LOCK_MS, answered, dropLock, emptyState, notTested, pluginOf, readLock, readState, reasonOf, stateDir, takeLock, tested, waitsOn, writeState } from './state.mjs'

const NOW = Date.parse('2026-12-24T10:00:00Z')
const HOUR = 3600_000
const world = (more: object = {}) => ({ orca: ['1.4.330', '1.4.329', '1.4.321'], installed: '0.3.15', tasks: {}, catalog: null, ...more })
const testedState = (orca: string, ago: number) => tested(emptyState(), { orca, plugin: '0.3.15', passed: 8 }, NOW - ago)
const repair = (more: object = {}) => ({ issue: 151, orca: '1.4.330', keys: ['gone'], titles: ['Папка остаётся'], at: '', trial: null, released: null, asked: false, ...more })
const merged = (version = '0.3.16', commit = 'c1') => ({ state: 'merged', commit, version })

test('a new Orca: the newest one, its changes from the last tested one', () => {
  assert.deepEqual(reasonOf(testedState('1.4.321', 3 * DAY_MS), world(), NOW), { kind: 'orca', orca: '1.4.330', from: '1.4.321' })
  assert.deepEqual(reasonOf(emptyState(), world(), NOW), { kind: 'orca', orca: '1.4.330', from: null })
})

test('no reason — no agent: nothing new, the same version twice, a second new one within a day', () => {
  assert.equal(reasonOf(testedState('1.4.330', 30 * DAY_MS), world(), NOW), null)
  assert.equal(reasonOf(testedState('1.4.331', 30 * DAY_MS), world(), NOW), null, 'a release taken back')
  assert.equal(reasonOf(testedState('1.4.329', DAY_MS - 1), world(), NOW), null)
  assert.equal(reasonOf(testedState('1.4.329', DAY_MS), world(), NOW)?.kind, 'orca')
  assert.equal(reasonOf(emptyState(), world({ orca: [] }), NOW), null)
})

test('a trial that did not come to its end tests nothing: again after an hour, after three in a row once a day', () => {
  let state = testedState('1.4.321', 3 * DAY_MS)
  for (let i = 1; i < HOURLY_TRIES; i++) {
    state = notTested(state, '1.4.330', 'не скачалась', NOW)
    assert.equal(state.tested.orca, '1.4.321')
    assert.equal(reasonOf(state, world(), NOW + HOUR)?.orca, '1.4.330', `try ${i}`)
  }
  state = notTested(state, '1.4.330', 'не скачалась', NOW)
  assert.equal(reasonOf(state, world(), NOW + HOUR), null)
  assert.equal(reasonOf(state, world(), NOW + DAY_MS)?.orca, '1.4.330')
  assert.equal(reasonOf(state, world({ orca: ['1.4.331'] }), NOW + HOUR)?.orca, '1.4.331', 'another version is not held by it')
  assert.equal(notTested(state, '1.4.331', 'x', NOW).notTested.tries, 1)
  assert.equal(tested(state, { orca: '1.4.330', plugin: '0.3.15', passed: 8 }, NOW).notTested, null)
})

test('the plugin of the first trial is the one that stands at the owner, not master', () => {
  // At the owner 0.3.15, on master 0.3.17 already: the owner has the first.
  const reason = reasonOf(testedState('1.4.321', 3 * DAY_MS), world({ installed: '0.3.15' }), NOW)
  assert.equal(pluginOf(reason, '0.3.15'), 'v0.3.15')
  assert.equal(pluginOf(reason, null), null)
  // The commit of master only before the release of a repair.
  assert.equal(pluginOf({ kind: 'merged', commit: 'c1', version: '0.3.17' }, '0.3.15'), 'c1')
})

test('a merged repair: the trial on the commit of the merge, on the same Orca, without waiting for the day', () => {
  const state = { ...testedState('1.4.330', HOUR), repairs: [repair()] }
  assert.equal(reasonOf(state, world({ tasks: { 151: { state: 'open' } } }), NOW), null)
  assert.equal(reasonOf(state, world({ tasks: { 151: { state: 'closed' } } }), NOW), null)
  assert.deepEqual(reasonOf(state, world({ orca: ['1.4.331'], tasks: { 151: merged() } }), NOW), { kind: 'merged', orca: '1.4.330', issues: [151], version: '0.3.16', commit: 'c1', tested: false })
})

test('a merged repair whose trial is not all ✓ is not released; a new commit is tried again', () => {
  const state = { ...testedState('1.4.330', HOUR), repairs: [repair({ trial: { commit: 'c1', ok: false, lines: [], at: '' } })] }
  assert.equal(reasonOf(state, world({ tasks: { 151: merged() } }), NOW), null)
  assert.equal(reasonOf(state, world({ tasks: { 151: merged('0.3.17', 'c2') } }), NOW)?.commit, 'c2')
})

test('a release: the tag, then the catalog, then «можно ставить» once the version stands at the owner', () => {
  const ok = { commit: 'c1', ok: true, lines: [], at: '' }
  const at = (r: object, more: object = {}) => reasonOf({ ...testedState('1.4.330', HOUR), repairs: [repair({ trial: ok, ...r })] }, world({ tasks: { 151: merged() }, ...more }), NOW)
  assert.deepEqual([at({})?.kind, at({})?.tested], ['merged', true], 'the check died before the tag')
  assert.equal(at({ asked: true }), null, "the owner's word is waited for")
  assert.equal(at({ released: '0.3.16' }), null, 'the catalog does not have it')
  assert.equal(at({ released: '0.3.16' }, { catalog: { version: '0.3.16', mirror: false } }), null, "from the author's repository: not yet")
  assert.equal(at({ released: '0.3.16' }, { catalog: { version: '0.3.16', mirror: true } })?.kind, 'install')
  assert.equal(at({ released: '0.3.16' }, { installed: '0.3.16' })?.kind, 'installed')
  assert.equal(at({ released: '0.3.16', asked: true }, { installed: '0.3.16' })?.kind, 'installed')
})

test('repairs merged one after another go out together, by the newest commit', () => {
  const state = { ...testedState('1.4.330', HOUR), repairs: [repair(), repair({ issue: 152, keys: ['b'] })] }
  const reason = reasonOf(state, world({ tasks: { 151: merged('0.3.16', 'c1'), 152: merged('0.3.17', 'c2') } }), NOW)
  assert.deepEqual([reason?.commit, reason?.version, reason?.issues], ['c2', '0.3.17', [151, 152]])
})

test('what is still broken on an Orca: other repairs, and those the owner was asked about', () => {
  const item = (key: string, status: string, kind = 'repair') => ({ kind, key, title: `Т ${key}`, status })
  const state = { ...emptyState(), repairs: [repair(), repair({ issue: 152, keys: ['b'], titles: ['Т b'] })], shown: [{ page: 'p', orca: '1.4.330', items: [item('c', 'asked'), item('d', 'queued'), item('e', 'asked', 'idea')] }, { page: 'q', orca: '1.4.329', items: [item('f', 'asked')] }] }
  assert.deepEqual(waitsOn(state, '1.4.330', [151]), ['Т b', 'Т c'])
  assert.deepEqual(waitsOn({ ...state, repairs: [repair()], shown: [] }, '1.4.330', [151]), [])
})

test('an idea refused is remembered once; a repair refused is no idea', () => {
  const page = { page: 'p', orca: '1.4.330', items: [{ kind: 'idea', key: 'phone', title: 'На телефоне', status: 'asked' }, { kind: 'repair', key: 'gone', title: 'Папка', status: 'asked' }] }
  let state = { ...emptyState(), shown: [page] }
  state = answered(state, page, 0, 'refused', NOW)
  state = answered(state, state.shown[0], 0, 'refused', NOW)
  state = answered(state, state.shown[0], 1, 'refused', NOW)
  assert.deepEqual(state.refused.map((r: { key: string }) => r.key), ['phone'])
  assert.deepEqual(state.shown[0].items.map((i: { status: string }) => i.status), ['refused', 'refused'])
})

test('the state lives in its own directory; one check at a time, a dead one gives way', async () => {
  assert.equal(stateDir({ AGENT_QUEUE_ORCA_CHECK_DIR: '/x' }), '/x')
  assert.equal(stateDir({ HOME: '/h' }), join('/h', '.local', 'state', 'agent-queue-orca-check'))
  assert.equal(stateDir({ HOME: '/h', XDG_STATE_HOME: '/s' }), join('/s', 'agent-queue-orca-check'))
  const dir = await mkdtemp(join(tmpdir(), 'orca-check-'))
  try {
    assert.deepEqual(await readState(dir), emptyState())
    const state = notTested(emptyState(), '1.4.330', 'причина', NOW)
    await writeState(dir, state)
    assert.deepEqual(await readState(dir), state)
    const lock = { at: new Date(NOW).toISOString(), reason: { kind: 'orca' } }
    assert.equal(await takeLock(dir, lock, NOW), true)
    assert.equal(await takeLock(dir, lock, NOW + HOUR), false)
    assert.deepEqual(await readLock(dir, NOW + HOUR), lock)
    assert.equal(await takeLock(dir, { ...lock, at: new Date(NOW + LOCK_MS).toISOString() }, NOW + LOCK_MS), true)
    await dropLock(dir)
    assert.equal(await readLock(dir, NOW), null)
    // Cut off while written: held until it is old.
    await writeFile(join(dir, 'lock.json'), '{"at"')
    await utimes(join(dir, 'lock.json'), NOW / 1000, NOW / 1000)
    assert.equal(await takeLock(dir, lock, NOW + HOUR), false)
    assert.equal(await takeLock(dir, lock, NOW + LOCK_MS), true)
    // A state that does not read is never «nothing tested».
    await writeFile(join(dir, 'state.json'), '{"version":1')
    await assert.rejects(readState(dir), SyntaxError)
    await writeFile(join(dir, 'state.json'), '{"version":2}')
    await assert.rejects(readState(dir), /version 1/)
  } finally {
    await rm(dir, { recursive: true, force: true })
  }
})
