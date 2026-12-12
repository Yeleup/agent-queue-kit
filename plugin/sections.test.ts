// `orca plugin test`: the plugin's reading of a task body (plugin/sections.ts) is the kit's own. Every example of
// plugin/fixtures/sections.json holds what the kit's jq reading (SELF_CHECK_JQ and the dependency lines of lib/queue.sh)
// gives for its body — tests/sections-check.sh checks that against the kit itself —, and the port must give the same:
// the section, the points, the picture, every problem word for word, and the dependencies.
import { assert, test } from 'orca/testing'
import { readFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { dependencies, readTask } from './sections.ts'

type Case = {
  name: string
  body: string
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
})

for (const c of cases) {
  test(`as the kit reads it: ${c.name}`, () => {
    const reading = readTask(c.body)
    assert.equal(reading.section, c.section)
    assert.deepEqual(reading.points, c.points)
    assert.deepEqual(reading.picture, c.picture)
    assert.deepEqual(reading.doubts, c.doubts)
    assert.deepEqual(dependencies(c.body), c.dependencies)
  })
}
