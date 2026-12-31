import { assert, test } from 'orca/testing'
import { Again, LINES, Lines, green, inWindow, lineText, readResult, total, watchesWindow, wentOn } from './lines.mjs'

const all = () => {
  const lines = new Lines()
  LINES.forEach((_: unknown, i: number) => lines.pass(i + 1, 'факт'))
  return lines.close()
}
const result = (lines: object[], tests: object = { ok: true, passed: 3, all: 3, why: null }) => ({ orca: '1.4.330', plugin: 'v0.3.15', version: '0.3.15', at: '2026-12-24T05:40:00.000Z', lines, tests })

test('the trial: a line ends once, and what was not reached is ✗ with the line that stopped it', () => {
  const said: string[] = []
  const lines = new Lines((l: string) => said.push(l))
  lines.pass(1, 'плагин отвечает')
  lines.fail(2, 'файла нет')
  lines.pass(2, 'поздно')
  lines.pass(3, '')
  lines.fail(4, 'агент его не записал')
  const ends = lines.close()
  assert.equal(ends.length, 8)
  assert.deepEqual(ends.map((l: { ok: boolean }) => l.ok), [true, false, true, false, false, false, false, false])
  assert.deepEqual(ends.map((l: { reached?: boolean }) => l.reached !== false), [true, true, true, true, false, false, false, false])
  assert.match(ends[4].why, /остановилось на строке 4/)
  assert.equal(said[0], '  ✓ Плагин работает — плагин отвечает')
  assert.equal(said[1], '  ✗ Подготовка рабочего места прошла — файла нет')
  assert.equal(said[2], '  ✓ Агент один, модель из настроек')
  assert.equal(total(ends), 'Проба: 2 из 8')
  assert.equal(lineText(ends[2]), said[2])
})

test('the trial is green only with all eight lines ✓ and the tests of the plugin passed', () => {
  assert.equal(green(result(all())), true)
  assert.equal(green(result(all(), { ok: false, why: 'plugin test: прошли 2 из 3' })), false)
  for (let n = 0; n < 8; n++) assert.equal(green(result(all().map((l: { n: number }, i: number) => (i === n ? { ...l, ok: false } : l)))), false, `line ${n + 1}`)
})

test('the result of a trial is read whole or not at all', () => {
  assert.equal(readResult(JSON.stringify(result(all()))).lines.length, 8)
  assert.throws(() => readResult(JSON.stringify(result(all().slice(0, 7)))), /8 lines/)
  assert.throws(() => readResult(JSON.stringify({ ...result(all()), tests: null })), /own tests/)
  assert.throws(() => readResult('{"orca":'), SyntaxError)
  // A trial that did not come to its end says nothing of the plugin, whatever lines it had.
  const cut = readResult(JSON.stringify({ ...result(all()), notTested: 'проба шла дольше часа' }))
  assert.deepEqual([cut.notTested, cut.lines, cut.tests], ['проба шла дольше часа', [], null])
})

/** What the trial saw after the connection came back: the old agent 100, then the new one 200 in the same conversation. */
const seen = (ticks: [number[], string | null][]) => {
  const again = new Again([100])
  for (const [pids, word] of ticks) if (again.look(pids, word)) break
  return again
}
const NEW: [number[], string | null][] = [[[100], null], [[], null], [[200], null]]
const line6 = (over: object = {}) => wentOn({ again: seen(NEW), word: 'клён', expected: 'клён', pids: [200], talks: { before: ['a'], now: ['a'] }, window: { before: true, after: true }, ...over })

test('line 6: ✓ only when the plugin went on — a new process, one agent, the same conversation — and the main checkout stayed in Orca\'s window', () => {
  assert.deepEqual(line6(), { ok: true, why: 'новый процесс, разговор тот же, агент один, окно Orca на месте', stopped: false })
  assert.equal(line6({ talks: { before: ['a'], now: ['a', 'b'] } }).why, 'разговоров агента: 2, а был один')
  assert.equal(line6({ talks: { before: ['a'], now: ['b'] } }).ok, false)
  assert.equal(line6({ pids: [200, 201] }).why, 'процессов агента: 2')
  assert.equal(line6({ pids: [100, 200] }).why, 'процессов агента: 2, среди них прежний')
  assert.equal(line6({ word: 'дуб' }).why, 'после обрыва агент записал другое слово')
  assert.deepEqual(line6({ word: null }), { ok: false, why: 'агент запущен снова, но работу не продолжил', stopped: true })
})

test('line 6: ✗ names the agent hooks of Orca as the cause when they do not stand at Claude Code', () => {
  const talks = { before: ['a'], now: ['a', 'b'] }
  const off = { state: 'off', why: 'крючки агентов Orca у Claude не стоят (skipped, hooks_disabled)' }
  assert.equal(line6({ talks, hooks: off }).why, 'разговоров агента: 2, а был один; причина — крючки агентов Orca у Claude не стоят (skipped, hooks_disabled)')
  assert.deepEqual(line6({ again: seen([[[100], null], [[], null]]), hooks: off }), { ok: false, why: `плагин не продолжил агента; причина — ${off.why}`, stopped: true })
  for (const state of ['on', 'unknown']) assert.equal(line6({ talks, hooks: { state, why: null } }).why, 'разговоров агента: 2, а был один')
  // The conversation went on all the same: ✓, by the facts.
  assert.equal(line6({ hooks: off }).ok, true)
})

test('line 6: a word of the old process does not count — written before a new one came, or with none at all', () => {
  const early = seen([[[100], null], [[100], 'клён'], [[200], 'клён']])
  assert.deepEqual([early.early, early.fresh], [true, false])
  assert.deepEqual(line6({ again: early }), { ok: false, why: 'плагин не продолжил агента: слово после обрыва записал прежний процесс', stopped: false })
  // The old one wrote it and ended; the new one is there at the same look: the word was there first.
  assert.equal(line6({ again: seen([[[100], null], [[200], 'клён']]) }).ok, false)
  assert.deepEqual(line6({ again: seen([[[100], null], [[], null]]) }), { ok: false, why: 'плагин не продолжил агента', stopped: true })
  // An old process beside the new one: the plugin has not gone on yet.
  assert.equal(seen([[[100, 200], null]]).fresh, false)
})

test('line 6: the window of Orca — the main checkout confirmed before the connection is cut and after the agent went on', () => {
  assert.match(line6({ window: { before: true, after: false } }).why, /^плагин переключил окно Orca/)
  assert.match(line6({ window: { before: false, after: true } }).why, /^основная копия не открылась в окне Orca/)
  assert.match(line6({ window: { before: null, after: true } }).why, /^Orca не сказала/)
  assert.match(line6({ window: { before: true, after: null } }).why, /^Orca не сказала/)
  // A plugin older than 0.3.21 switches the window: it is not looked at.
  assert.deepEqual(['0.3.20', '0.3.21', '0.3.22', '0.4.0', '1.0.0'].map(watchesWindow), [false, true, true, true, true])
  assert.deepEqual(line6({ window: null }), { ok: true, why: 'новый процесс, разговор тот же, агент один', stopped: false })
})

test('the workspace in Orca\'s window by `orca worktree ps`', () => {
  const answer = (active: string | null) => ({ ok: true, result: { worktrees: ['/tmp/trial/project', '/tmp/trial/wt/agent-issue-7'].map((path) => ({ path, isActive: path === active })) } })
  assert.equal(inWindow(answer('/tmp/trial/project'), '/tmp/trial/project'), true)
  assert.equal(inWindow(answer('/tmp/trial/wt/agent-issue-7'), '/tmp/trial/project'), false)
  assert.equal(inWindow(answer(null), '/tmp/trial/project'), null)
  assert.equal(inWindow({ ok: false, error: { code: 'no-answer' } }, '/tmp/trial/project'), null)
})
