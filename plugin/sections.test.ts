// `orca plugin test`: the plugin's reading of a task body and of its whole thread (plugin/sections.ts) is the kit's own.
// Every example of plugin/fixtures/sections.json holds what the kit's jq reading (SELF_CHECK_JQ and the dependency lines
// of lib/queue.sh) gives for its body, or for its thread when it has comments — tests/sections-check.sh checks that
// against the kit itself —, and the port must give the same: the section, the points, the picture, every problem word
// for word, and the dependencies.
import { assert, test } from 'orca/testing'
import { readFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { cancelsPicture, dependencies, readTask, readThread } from './sections.ts'

type Case = {
  name: string
  body: string
  comments?: { body: string; at: string; author?: string }[]
  section: string | null
  points: string[]
  picture: { heading: string; section: string; link: string | null; id: string | null; expiry: string | null } | null
  doubts: string[]
  dependencies: number[]
}

const cases = JSON.parse(await readFile(fileURLToPath(new URL('./fixtures/sections.json', import.meta.url)), 'utf8')) as Case[]

test('the examples cover good bodies, every kind of problem and the dependency lines', () => {
  assert.ok(cases.length >= 20)
  assert.ok(cases.some((c) => c.doubts.length === 0 && c.points.length > 0 && c.picture !== null))
  assert.ok(cases.some((c) => c.section === null))
  assert.ok(cases.some((c) => c.dependencies.length > 3))
  assert.ok(cases.filter((c) => (c.comments ?? []).length > 0).length >= 5)
})

test('«без картины» cancels the picture only as the whole comment: letter case free, at most a full stop after it', () => {
  for (const text of ['без картины', 'Без картины.', '  БЕЗ   картины \n', 'без\tкартины'])
    assert.equal(cancelsPicture(text), true, text)
  for (const text of ['без картины, спасибо', 'Без картины!', 'пока без картины', 'без картины..', '🤖 без картины'])
    assert.equal(cancelsPicture(text), false, text)
})

for (const c of cases) {
  test(`as the kit reads it: ${c.name}`, () => {
    const comments = (c.comments ?? []).map((m) => ({ author: m.author ?? 'owner', body: m.body, createdAt: m.at }))
    const thread = readThread(c.body, comments, 'owner')
    // A body alone reads the same as a thread without comments.
    const reading = comments.length === 0 ? readTask(c.body) : thread
    for (const r of [reading, thread]) {
      assert.equal(r.section, c.section)
      assert.deepEqual(r.points, c.points)
      assert.deepEqual(r.picture, c.picture)
      assert.deepEqual(r.doubts, c.doubts)
    }
    assert.deepEqual(dependencies(c.body), c.dependencies)
  })
}

test('the time of the picture in force: null for the body, the time of the comment that holds it', () => {
  const body = 'Задача.\n\n## Утверждённая картина\n\n- Ссылка: https://share.example.test/a/P1\n- id: P1\n- Экран A.\n\n## Готово, когда\n\n- Есть.\n'
  assert.equal(readThread(body, [], 'owner').pictureAt, null)
  const newer = '## Утверждённая картина\n\n- Ссылка: https://share.example.test/a/P2\n- id: P2\n- Экран A, версия 2.\n'
  const thread = readThread(body, [{ author: 'owner', body: newer, createdAt: '2026-12-10T10:00:00Z' }], 'owner')
  assert.deepEqual([thread.picture?.id, thread.pictureAt], ['P2', '2026-12-10T10:00:00Z'])
})
