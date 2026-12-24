import { assert, test } from 'orca/testing'
import { IDEAS_MAX, consentOf, decide, leaksIn, readFindings, touchesOf } from './findings.mjs'
import { broken, idea, second, trialOf } from './samples.ts'
import { emptyState } from './state.mjs'

const read = (value: object, result: object = trialOf([8]), names: string[] = []) => readFindings(value, result, names)

test('findings: every ✗ of the trial with a cause of its own is explained, and no ✓ is', () => {
  assert.equal(read({ broken: [broken()], ideas: [idea(), second()] }).ideas.length, 2)
  assert.throws(() => read({ broken: [], ideas: [] }), /строка 8 пробы — ✗/)
  assert.throws(() => read({ broken: [broken({ lines: [7, 8] })], ideas: [] }), /строка 7 пробы — ✓/)
  const stopped = trialOf([4, 5])
  stopped.lines[4] = { ...stopped.lines[4], reached: false } as never
  assert.doesNotThrow(() => read({ broken: [broken({ lines: [4] })], ideas: [] }, stopped))
  const tests = trialOf([], { tests: { ok: false, passed: 1, all: 2, why: 'plugin test: прошли 1 из 2' } })
  assert.throws(() => read({ broken: [], ideas: [] }, tests), /тесты плагина/)
  assert.doesNotThrow(() => read({ broken: [broken({ lines: [0] })], ideas: [] }, tests))
})

test('findings: the limits of the approved picture, whole words of what is wrong', () => {
  assert.doesNotThrow(() => read({ broken: [broken({ title: 'я'.repeat(80), was: 'я'.repeat(200), will: 'я'.repeat(200) })], ideas: [] }))
  assert.throws(() => read({ broken: [broken({ title: 'я'.repeat(81), was: 'я'.repeat(201), touches: ['look'], files: [], done: [] })], ideas: [idea({ key: 'Не так' })] }), (e: Error) => ['title: 81', 'was: 201', 'touches', 'files', 'done', 'ideas[0].key'].every((w) => e.message.includes(w)))
  assert.throws(() => read({ broken: [broken()], ideas: [idea({ key: 'workspace-stays' })] }), /назван дважды/)
  assert.throws(() => read({ broken: [broken()] }), /ideas: нужен список/)
})

test('no data of the projects goes into a task or onto the page', () => {
  const at = ['/ho' + 'me/someone/shop', 'mail someone@example.com', 'звонить +7 700 000 00 00', 'gh' + 'p_' + 'a1'.repeat(12), 'сервер 192.0.2.10']
  for (const text of at) {
    assert.ok(leaksIn(text).length > 0, text)
    assert.throws(() => read({ broken: [broken({ fact: text })], ideas: [] }), /данные проектов/)
    assert.throws(() => read({ broken: [broken()], ideas: [idea({ done: [text] })] }), /данные проектов/)
  }
  assert.throws(() => read({ broken: [broken()], ideas: [idea({ was: 'в проекте Shop вопрос не виден' })] }, trialOf([8]), ['shop']), /имя проекта «shop»/)
  for (const text of ['Orca 1.4.330, с 1.4.317', 'порт 127.0.0.1:28647', 'workshop', '24.12.2026 в 10:40', '~/.config/orca', '491 из 491']) assert.deepEqual(leaksIn(text, ['shop']), [], text)
})

test('a repair waits for the owner when it changes the panel, the texts, the rule or the access', () => {
  assert.equal(consentOf(broken()), null)
  assert.equal(consentOf(broken({ touches: ['access'] })), 'починка меняет доступ плагина')
  // Named by its files, whatever the finding says.
  for (const [file, what] of [['plugin/panel.tsx', 'panel'], ['plugin/i18n.ts', 'texts'], ['plugin/rule.ts', 'rule']]) assert.deepEqual(touchesOf(broken({ files: [file] })), [what])
  assert.equal(consentOf(broken({ ask: 'ошибка самой Orca, плагином не обойти' })), 'ошибка самой Orca, плагином не обойти')
})

test('two breakages, one repair changes the access: only the other goes into the queue', () => {
  const decision = decide({ broken: [broken({ key: 'a', lines: [2], touches: ['access'] }), broken({ key: 'b', lines: [8] })], ideas: [idea()] }, emptyState(), [])
  assert.deepEqual(decision.queue.map((f: { key: string }) => f.key), ['b'])
  assert.deepEqual(decision.ask.map((f: { key: string }) => f.key), ['a'])
  assert.deepEqual(decision.going, [])
  assert.deepEqual(decision.ideas.map((f: { key: string }) => f.key), ['phone'])
})

test('a repair an open task holds already is not enqueued twice', () => {
  const state = { ...emptyState(), repairs: [{ issue: 151, orca: '1.4.329', keys: ['workspace-stays'], titles: [], trial: null }] }
  const open = [{ number: 151, title: 'Плагин на Orca 1.4.329' }]
  assert.deepEqual(decide({ broken: [broken()], ideas: [] }, state, open).going.map((f: { issue: number }) => f.issue), [151])
  assert.deepEqual(decide({ broken: [broken({ issue: 151 })], ideas: [] }, emptyState(), open).queue, [])
  // Closed meanwhile, and it broke again: a new task.
  assert.equal(decide({ broken: [broken({ issue: 151 })], ideas: [] }, state, []).queue.length, 1)
})

test('ideas: at most three, none refused, none an open task has', () => {
  const ideas = ['a', 'b', 'c', 'd', 'e'].map((key) => idea({ key, title: `Идея ${key}` }))
  const state = { ...emptyState(), refused: [{ key: 'a', title: 'Идея a' }, { key: 'old', title: 'идея  B' }] }
  const decision = decide({ broken: [], ideas: [...ideas, idea({ key: 'f', title: 'Идея f' }), idea({ key: 'g', title: 'Идея g', issue: 9 })] }, state, [{ number: 7, title: 'Идея c' }, { number: 9, title: 'Другое имя' }])
  assert.deepEqual(decision.ideas.map((f: { key: string }) => f.key), ['d', 'e', 'f'])
  assert.deepEqual(decision.dropped.map((d: { key: string; why: string }) => `${d.key}: ${d.why}`), ['a: владелец отказался', 'b: владелец отказался', 'c: уже есть в открытой задаче #7', 'g: уже есть в открытой задаче #9'])
  const many = decide({ broken: [], ideas }, emptyState(), [])
  assert.equal(many.ideas.length, IDEAS_MAX)
  assert.deepEqual(many.dropped.map((d: { why: string }) => d.why), ['больше 3 за раз', 'больше 3 за раз'])
})
