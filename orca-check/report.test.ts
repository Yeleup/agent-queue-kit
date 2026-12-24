import { readFile } from 'node:fs/promises'
import { assert, test } from 'orca/testing'
import { bodyProblems } from '../plugin/github.ts'
import { readTask } from '../plugin/sections.ts'
import { decide } from './findings.mjs'
import { count, fill, installedText, noticeOf, pageOf, repairPoints, repairTask } from './report.mjs'
import { broken, idea, trialOf } from './samples.ts'
import { emptyState } from './state.mjs'

const file = (name: string) => readFile(new URL(name, import.meta.url), 'utf8')
const cut = (s: string, n: number) => [...s.repeat(40)].slice(0, n).join('')

test('the task of a repair: the format of the queue, the trial on the commit of the branch, a new version, no trial on the merge', async () => {
  const list = [broken(), broken({ key: 'b', title: 'Подготовка не идёт', lines: [2], done: ['Подготовка идёт без нажатий владельца.', 'Файл подготовки на месте.'] })]
  const result = trialOf([2, 8], { tests: { ok: false, passed: 1, all: 2, why: 'plugin test: прошли 1 из 2' } })
  const { title, body } = repairTask(await file('repair-task.md'), result, list)
  assert.equal(title, 'Плагин на Orca 1.4.330: починить 2 поломки')
  assert.deepEqual(bodyProblems(body), [])
  const { points } = readTask(body)
  assert.deepEqual(points, repairPoints(result, list))
  assert.ok(points.includes('Файл подготовки на месте.'))
  assert.ok(points.some((p) => p.includes('node orca-check/probe.mjs --orca 1.4.330 --plugin <коммит ветки>') && p.includes('все 8 строк ✓')))
  assert.ok(points.some((p) => p.startsWith('Новый номер версии')))
  assert.equal(points.some((p) => /слияни[яи]/.test(p) && p.includes('probe.mjs')), false)
  // The line of the trial, the leave to run a trial Orca, and what its agent leaves to the checker.
  for (const words of ['- ✗ 2. Подготовка рабочего места прошла — факта нет', '- ✗ Тесты плагина — plugin test: прошли 1 из 2', 'можно запускать пробную Orca в изоляции', 'Не ставим тег', 'без картины: постоянное решение владельца']) assert.ok(body.includes(words), words)
  assert.doesNotMatch(body, /\{\{/)
})

test('the page holds the longest titles and texts whole, and nothing of them as markup', async () => {
  const [title, text] = [cut('Заголовок без пробелов'.replace(/ /g, ''), 80), cut('длинный-адрес/', 200)]
  const list = Array.from({ length: 8 }, (_, i) => broken({ key: `k${i}`, title, was: text, will: text, lines: [i + 1], touches: i === 7 ? ['panel'] : [] }))
  const ideas = Array.from({ length: 3 }, (_, i) => idea({ key: `i${i}`, title: `${title.slice(1)}${i}`, was: text, will: '<script>x</script> & "y"' }))
  const decision = decide({ broken: list, ideas }, emptyState(), [])
  decision.going = decision.queue.map((f: object) => ({ ...f, issue: 151 }))
  decision.queue = []
  const html = pageOf(await file('page.html'), { result: trialOf([1, 2, 3, 4, 5, 6, 7, 8]), decision, at: '24.12.2026 в 10:40' })
  assert.equal(html.match(/<article/g)?.length, 11)
  assert.equal(html.split(title).length - 1, 9, 'eight cards and the heading of the one that is asked, none cut')
  assert.ok(html.includes('8. ') && html.includes('уже чинится · #151') && html.includes('ждёт твоего слова'))
  assert.match(html, /Пока не ставь<\/b><span class="mu">проба: 0 из 8 · 7 чинятся · 1 ждёт твоего слова/)
  assert.ok(html.includes('&lt;script&gt;x&lt;/script&gt; &amp; &quot;y&quot;'))
  assert.doesNotMatch(html, /<script|<link|src=|@import/)
  assert.equal(html.match(/<details/g)?.length, 4)
  assert.doesNotMatch(html, /<details[^>]*open/)
})

test('the words: numbers, the notification of a check with questions, what is left after a repair', () => {
  assert.deepEqual([1, 2, 5, 11, 12, 21, 22].map((n) => count(n, 'идея', 'идеи', 'идей')), ['1 идея', '2 идеи', '5 идей', '11 идей', '12 идей', '21 идея', '22 идеи'])
  const decision = { queue: [], going: [{ issue: 1 }, { issue: 1 }], ask: [{}], ideas: [{}, {}], dropped: [] }
  assert.deepEqual(noticeOf({ result: trialOf([1]), decision }), { title: 'Orca 1.4.330: пока не ставь', text: '2 поломки уже чинятся · 1 починка и 2 идеи ждут тебя' })
  const after = { orca: '1.4.330', issues: [151], trial: trialOf(), version: '0.3.16' }
  assert.match(installedText({ ...after, waits: [] }), /можно ставить/)
  assert.match(installedText({ ...after, waits: ['Подготовка не идёт'] }), /пока не ставь[\s\S]*Осталось: «Подготовка не идёт»\./)
  assert.throws(() => fill('{{a}} {{b}}', { a: '1' }), /\{\{b\}\}/)
})
