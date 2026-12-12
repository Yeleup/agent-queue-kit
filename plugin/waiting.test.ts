// `orca plugin test` (tests/plugin.sh runs it): the pure parts of «Ждёт тебя» (plugin/waiting.ts) — the agent's
// question read from the newest lines of its terminal, whether an answer typed there is in it after the question, the
// newest 🤖 comment of the issue, and which tasks of «Ждёт тебя» get a notification. The screens and texts are invented.
import { assert, test } from 'orca/testing'
import { QUESTION_MAX, answerSeen, noteOf, oneLine, questionOf, toNotify } from './waiting.ts'
import type { QueueTask } from './protocol.ts'

const BOX = ['╭──────────────────────────────────────────╮', '│ >                                        │', '╰──────────────────────────────────────────╯', '  ? for shortcuts']

test('questionOf: the agent\'s last message above its input box — not a tool call, not the box', () => {
  const screen = [
    '⏺ Bash(npm test)',
    '  ⎿  12 passing',
    '',
    '⏺ Фильтр готов, но в задаче не сказано, какой формат даты',
    '  показывать:',
    '',
    '  1. ДД.ММ.ГГГГ',
    '  2. ГГГГ-ММ-ДД',
    '',
    '  Какой выбрать?',
    '',
    ...BOX
  ]
  assert.equal(questionOf(screen), 'Фильтр готов, но в задаче не сказано, какой формат даты\nпоказывать:\n\n1. ДД.ММ.ГГГГ\n2. ГГГГ-ММ-ДД\n\nКакой выбрать?')
  // A rule instead of a box (another agent), a message marked «•».
  assert.equal(questionOf(['• Какую ветку взять за основу?', '', '─'.repeat(60), '› ', '─'.repeat(60)]), 'Какую ветку взять за основу?')
})

test('questionOf: a dialog at the bottom (a permission, a choice) is the question; no marked message — the last block', () => {
  const dialog = [
    '⏺ Bash(rm -rf build)',
    '',
    '╭──────────────────────────────────────────╮',
    '│ Bash command                             │',
    '│   rm -rf build                           │',
    '│ Do you want to proceed?                  │',
    '│ ❯ 1. Yes                                 │',
    '│   2. No                                  │',
    '╰──────────────────────────────────────────╯'
  ]
  assert.equal(questionOf(dialog), 'Bash command\nrm -rf build\nDo you want to proceed?\n❯ 1. Yes\n2. No')
  assert.equal(questionOf(['старый вывод', '', 'Нужен ключ доступа к тестовому магазину.', 'Где его взять?', '', ...BOX]), 'Нужен ключ доступа к тестовому магазину.\nГде его взять?')
  assert.equal(questionOf([]), null)
  assert.equal(questionOf(['', ...BOX]), null)
})

test('questionOf: a long question keeps its end, at most QUESTION_MAX characters', () => {
  const long = `⏺ ${'а'.repeat(QUESTION_MAX)} Какой вариант?`
  const q = questionOf([long, '', ...BOX])!
  assert.equal(q.length, QUESTION_MAX)
  assert.ok(q.startsWith('…') && q.endsWith('Какой вариант?'))
})

test('answerSeen: the answer after the question, whatever the terminal wrapped and framed; not the answer before it', () => {
  const question = 'Какой формат даты?\nДД.ММ.ГГГГ или ГГГГ-ММ-ДД?'
  const asked = ['⏺ Какой формат даты?', '  ДД.ММ.ГГГГ или ГГГГ-ММ-ДД?', '']
  const typed = [...asked, '╭────────────────────╮', '│ > ГГГГ-ММ-ДД, как  │', '│   в отчётах        │', '╰────────────────────╯']
  assert.equal(answerSeen(typed, 'ГГГГ-ММ-ДД, как в отчётах', question), true)
  assert.equal(answerSeen(asked, 'ГГГГ-ММ-ДД, как в отчётах', question), false)
  // The same words before the question do not count.
  assert.equal(answerSeen(['> да', ...asked], 'да', question), false)
  // A question not known: anywhere in what was read.
  assert.equal(answerSeen(typed, 'как в отчётах', null), true)
  assert.equal(answerSeen(typed, '   ', question), false)
})

test('oneLine: an answer typed into the chat is one line', () => {
  assert.equal(oneLine('  Да.\n\n  Формат ГГГГ-ММ-ДД  \r\n'), 'Да. Формат ГГГГ-ММ-ДД')
})

test('noteOf: the newest 🤖 comment of the issue author, without «🤖»', () => {
  const comments = [
    { author: { login: 'owner' }, body: '🤖 Взял в работу.', createdAt: '2026-12-12T09:00:00Z' },
    { author: { login: 'owner' }, body: '🤖 Нужен ответ: какой формат?', createdAt: '2026-12-12T09:30:00Z' },
    { author: { login: 'someone' }, body: '🤖 Чужой комментарий.', createdAt: '2026-12-12T10:00:00Z' },
    { author: 'owner', body: 'Ответ владельца', createdAt: '2026-12-12T10:30:00Z' }
  ]
  assert.deepEqual(noteOf(comments, 'owner'), { text: 'Нужен ответ: какой формат?', at: Date.parse('2026-12-12T09:30:00Z') })
  assert.equal(noteOf(comments, null), null)
  assert.equal(noteOf([], 'owner'), null)
})

test('toNotify: a task new in «Ждёт тебя», or blocked again since; nothing at the first read', () => {
  const task = (number: number, since: number | null): QueueTask => ({ number, title: `#${number}`, url: '', createdAt: 0, since })
  const first = toNotify([task(43, 100)], null)
  assert.deepEqual(first, { tasks: [], record: { '43': 100 } })
  const next = toNotify([task(43, 100), task(44, 200)], first.record)
  assert.deepEqual(next.tasks.map((t) => t.number), [44])
  assert.deepEqual(toNotify([task(43, 100), task(44, 200)], next.record).tasks, [])
  // #44 blocked again later (a newer 🤖 comment); #43 answered meanwhile and gone from the record.
  const again = toNotify([task(44, 300)], next.record)
  assert.deepEqual([again.tasks.map((t) => t.number), again.record], [[44], { '44': 300 }])
  assert.deepEqual(toNotify([task(43, 100)], again.record).tasks.map((t) => t.number), [43])
})
