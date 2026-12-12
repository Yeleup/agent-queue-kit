// The self-check of a task as the kit checks it (SELF_CHECK_JQ of lib/queue.sh, `agent-queue self-check` and `merge`):
// the plugin checks the report the agent handed in against the task now (plugin/take.ts, step «Сверка с «Готово,
// когда»» of screen A3) and puts the section «Самопроверка» it makes from it into the pull request. A port, word for
// word in its problems, of the jq definitions `problems` and of `self_check_section`; plugin/fixtures/selfcheck.json
// holds the examples on which both must agree (plugin/selfcheck.test.ts here, tests/selfcheck-check.sh with the kit's
// own jq).
//
//   reportProblems(report, expected, number, sha)   why a report is not the self-check of the task now, one text each
//   selfCheckSection(report, summary)               the section «## Самопроверка» of the PR body for a valid report
import type { ThreadReading } from './sections.ts'

/** What the kit expects of a self-check: the task now, as readThread of plugin/sections.ts reads its thread. */
export type Expected = Pick<ThreadReading, 'section' | 'points' | 'picture' | 'doubts'>

const sha40 = (v: unknown): v is string => typeof v === 'string' && /^[0-9a-f]{40}$/.test(v)
const said = (v: unknown): v is string => typeof v === 'string' && /\S/.test(v)
const isObj = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v)
/** jq's `tojson`: a missing key is null. */
const json = (v: unknown): string => JSON.stringify(v === undefined ? null : v)
/** jq's `tostring`: a string as it is, anything else as JSON. */
const str = (v: unknown): string => (typeof v === 'string' ? v : json(v))
const noCr = (s: string): string => s.replace(/\r/g, '')

/**
 * Why a report (the parsed file) is not the self-check of the task `expected` now, at `sha` (empty: any SHA), one text
 * each in the kit's words; [] for a valid one: no doubts, the issue, a full SHA (the tested one), the same section, the
 * same points in the same order and by text, each met and with evidence; with a picture in force the comparison with
 * exactly its section, met and with evidence; without one, no comparison.
 */
export function reportProblems(report: unknown, expected: Expected, number: number, sha: string): string[] {
  if (!isObj(report)) return ['not a JSON object']
  if (expected.doubts.length > 0) return [...expected.doubts]
  if (expected.section === null || expected.points.length === 0)
    return ['the task has no points: no section «Готово, когда» or «Критерии приёмки» with a list in it — the owner adds one']
  const out: string[] = []
  const r = report
  if (str(r.issue) !== String(number)) out.push(`issue: ${json(r.issue)}, expected ${number}`)
  if (!sha40(r.sha)) out.push('sha: the full 40-hex SHA of the checked commit expected')
  if (sha !== '' && r.sha !== sha)
    out.push(`sha: ${json(r.sha)} is not the tested SHA ${sha}: after a new commit or a rebase run the full tests and the self-check again`)
  if (r.section !== expected.section) out.push(`section: ${json(r.section)}, the task's points are in «${expected.section}»`)
  const points = expected.points
  if (!Array.isArray(r.points)) out.push('points: an array expected')
  else {
    if (r.points.length !== points.length) out.push(`points: ${r.points.length} in the file, the task has ${points.length} in «${expected.section}»`)
    r.points.forEach((p: unknown, i: number) => {
      if (!isObj(p)) {
        out.push(`points[${i}]: an object expected`)
        return
      }
      if (!(i < points.length && typeof p.text === 'string' && noCr(p.text) === points[i])) {
        out.push(
          i < points.length
            ? `points[${i}]: the text is not point ${i + 1} of the task, character for character: «${points[i]}»`
            : `points[${i}]: not a point of the task`
        )
      }
      if (p.met !== true) out.push(`points[${i}]: not met (met must be true) — a point not met or not checkable blocks the task`)
      if (!said(p.evidence)) out.push(`points[${i}]: no evidence — say how it was checked (a test, a command or a viewing)`)
    })
  }
  const pic = expected.picture
  if (pic === null) {
    if (r.picture !== null && r.picture !== undefined)
      out.push('picture: the task has no approved picture in force now (none, or cancelled by «без картины»): no comparison point')
  } else if (!isObj(r.picture)) {
    out.push(`picture: the task has the section «${pic.heading}» in force: the comparison with it is missing`)
  } else {
    const c = r.picture
    if (c.heading !== pic.heading) out.push(`picture: the comparison names «${str(c.heading)}», the section in force is «${pic.heading}»`)
    if (!(same(c.link, pic.link) && same(c.id, pic.id)))
      out.push(
        `picture: the comparison names ${text(c.link) ?? 'no link'} (id ${text(c.id) ?? 'none'}), the picture in force is ${pic.link ?? 'no link'} (id ${pic.id ?? 'none'})`
      )
    if (!(typeof c.section === 'string' && noCr(c.section) === pic.section))
      out.push(`picture: the comparison is with another section, other screens or states than the section «${pic.heading}» in force (its text, character for character)`)
    if (c.met !== true) out.push('picture: the comparison is not met (met must be true)')
    if (!said(c.evidence)) out.push('picture: no evidence of the comparison (what was viewed)')
  }
  return out
}

/** jq's `==` between a value of the file and one of the task (a missing key is null). */
function same(a: unknown, b: string | null): boolean {
  return (a === undefined ? null : a) === b
}

/** jq's `// "…"` in a message: the value as interpolated, unless it is null or false. */
function text(v: unknown): string | null {
  return v === undefined || v === null || v === false ? null : str(v)
}

const trim = (s: string): string => s.replace(/^\s+/, '').replace(/\s+$/, '')

/** `shown($first)` of the kit: the non-blank lines of a text, trimmed, the first after `first`, the others indented. */
function shown(value: unknown, first: string): string[] {
  const lines = noCr(String(value ?? ''))
    .split('\n')
    .map(trim)
    .filter((l) => l !== '')
  return lines.map((l, i) => (i === 0 ? first + l : `  ${l}`))
}

/** `picture_lines` of the kit: the comparison and what the section shows, without its lines of link, id and expiry. */
function pictureLines(p: Record<string, unknown>): string[] {
  const shows = noCr(String(p.section ?? ''))
    .split('\n')
    .filter((l) => !/^ {0,3}([-*+][ \t]+)?(Ссылка|id|Срок):/.test(l))
    .map((l) => trim(l).replace(/^[-*+][ \t]+/, ''))
    .filter((l) => l !== '')
  return [`✓ сверено с картиной: ${text(p.link) ?? 'без ссылки'} (id ${text(p.id) ?? 'нет'})`, ...shows.map((l) => `  ${l}`)]
}

/**
 * The section «Самопроверка» of the PR body for a valid report, in the format the owner approved (rule v10, the kit's
 * self_check_section): the task, the commit, the count of points; each point «✓ <its first line>», its further lines
 * and how it was checked under it; the comparison with the picture; the full run — `summary` — at the commit. In a code
 * block whose fence is longer than any run of backticks inside it.
 */
export function selfCheckSection(report: Record<string, unknown>, summary: string): string {
  const points = (report.points as Record<string, unknown>[]) ?? []
  const sha = String(report.sha ?? '')
  const items = points.flatMap((p) => [...shown(p.text, '✓ '), ...shown(p.evidence, '  ')])
  const pic = isObj(report.picture) ? report.picture : null
  if (pic !== null) items.push(...pictureLines(pic), ...shown(pic.evidence, '  '))
  const body = [
    `Задача #${str(report.issue)}, коммит ${sha.slice(0, 7)}, пункты «${String(report.section)}»: ${points.length} из ${points.length}`,
    ...items,
    '',
    `Полный прогон: ${summary} на ${sha.slice(0, 7)}`
  ]
  const ticks = Math.max(0, ...body.map((l) => Math.max(0, ...[...l.matchAll(/`+/g)].map((m) => m[0].length))))
  const fence = '`'.repeat(Math.max(ticks + 1, 3))
  return ['## Самопроверка', '', `${fence}text`, ...body, fence].join('\n')
}
