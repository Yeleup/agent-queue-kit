// `orca plugin test` (tests/plugin.sh runs it): the plugin checks the report of an agent as `agent-queue self-check`
// checks a self-check file, and builds the section «Самопроверка» of the PR the same way (plugin/selfcheck.ts, a port of
// `problems` and `self_check_section` of lib/queue.sh). Every example of plugin/fixtures/selfcheck.json — a thread, the
// tested SHA and a report — holds what the kit's jq says of it, every problem word for word, and for a valid report the
// section; tests/selfcheck-check.sh checks the examples against the kit as it is now. The texts are invented.
import { assert, test } from 'orca/testing'
import { readFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { readThread } from './sections.ts'
import { reportProblems, selfCheckSection } from './selfcheck.ts'

type Case = {
  name: string
  body: string
  comments?: { body: string; at: string; author?: string }[]
  sha: string
  report: unknown
  summary: string
  problems: string[]
  section: string | null
}

const cases = JSON.parse(await readFile(fileURLToPath(new URL('./fixtures/selfcheck.json', import.meta.url)), 'utf8')) as Case[]

test('plugin/fixtures/selfcheck.json covers a valid report, a wrong SHA, points, a picture compared or missing, and a task without points', () => {
  assert.ok(cases.length >= 15)
  assert.ok(cases.some((c) => c.section !== null && c.section.includes('✓ сверено с картиной')))
  assert.ok(cases.some((c) => c.problems.some((p) => p.startsWith('sha: '))))
  assert.ok(cases.some((c) => c.problems.some((p) => p.startsWith('the task has no points'))))
})

for (const c of cases) {
  test(`the report is checked as the kit checks it: ${c.name}`, () => {
    const reading = readThread(
      c.body,
      (c.comments ?? []).map((x) => ({ author: x.author ?? 'owner', body: x.body, createdAt: x.at })),
      'owner'
    )
    assert.deepEqual(reportProblems(c.report, reading, 44, c.sha), c.problems)
    if (c.section !== null) assert.equal(selfCheckSection(c.report as Record<string, unknown>, c.summary), c.section)
  })
}
