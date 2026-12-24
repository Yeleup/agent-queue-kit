import { assert, test } from 'orca/testing'
import { LINES, Lines, green, lineText, readResult, total } from './lines.mjs'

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
