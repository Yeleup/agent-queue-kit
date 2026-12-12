// The sections of a queue task, read as the kit reads them: a port of the kit's reading of a task (SELF_CHECK_JQ and
// the dependency lines of JQ_DEFS in lib/queue.sh, the simple format of 30.11.2026). queue.enqueue checks the issue body
// with it before the issue exists, so that the agent of the task can read its points («Готово, когда») and its picture
// («Утверждённая картина») for sure; the plugin reads the whole thread with it (readThread) when it takes a task: the
// points and the picture in force that go into the agent's assignment (plugin/take.ts). plugin/fixtures/sections.json
// holds the examples — a body, and a thread with the author's comments — on which this port and the kit's own reading
// must agree (plugin/sections.test.ts here, tests/sections-check.sh there). The texts of the problems are the kit's,
// word for word.

/** The titles of the sections of a task. */
export const TITLES = ['Готово, когда', 'Критерии приёмки', 'Утверждённая картина'] as const
export const READY = 'Готово, когда'
export const PICTURE = 'Утверждённая картина'

type Zone = 'code' | 'comment' | 'html' | null
type Line = { raw: string; zone: Zone }

const textLines = (text: string): string[] => text.replace(/\r/g, '').split('\n')
const trim = (s: string): string => s.replace(/^\s+/, '').replace(/\s+$/, '')
const blank = (s: string): boolean => /^\s*$/.test(s)
const cols = (s: string): number => (/^[ \t]*/.exec(s)?.[0] ?? '').replace(/\t/g, '    ').length
const spansOut = (s: string): string => s.replace(/``.+?``/g, '').replace(/`[^`]*`/g, '')
const html = (s: string): boolean =>
  /<!--|-->|<[?]|<![A-Za-z[]|<\/?[A-Za-z][A-Za-z0-9-]*([ \t][^<>]*)?\/?>|^[ \t]*<\/?[A-Za-z]/.test(spansOut(s))
const fenceLike = (s: string): boolean => /^[ \t>]*(([-*+]|[0-9]{1,9}[.)])[ \t]+)*(`{3,}|~{3,})/.test(s)
const ruleLike = (s: string): boolean => /^ {0,3}([-*_])([ \t]*\1){2,}[ \t]*$/.test(s) || /^ {0,3}=+[ \t]*$/.test(s)
const item = (s: string): string | null => /^([-*+]|[0-9]{1,9}[.)])[ \t]+(.*\S)[ \t]*$/.exec(s)?.[2] ?? null
const regexEscape = (s: string): string => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')

/** The lines of a text with their zone: a fenced code block, an HTML comment, an HTML block, or Markdown (null). */
export function zoned(text: string): Line[] {
  const out: Line[] = []
  let fence: { ch: string; len: number } | null = null
  let comment = false
  let htmlEnd: string | null = null
  for (const l of textLines(text)) {
    if (fence !== null) {
      out.push({ raw: l, zone: 'code' })
      if (new RegExp(`^ {0,3}${regexEscape(fence.ch)}{${fence.len},}[ \\t]*$`).test(l)) fence = null
    } else if (comment) {
      out.push({ raw: l, zone: 'comment' })
      comment = !l.includes('-->')
    } else if (htmlEnd === '') {
      if (blank(l)) {
        out.push({ raw: l, zone: null })
        htmlEnd = null
      } else out.push({ raw: l, zone: 'html' })
    } else if (htmlEnd !== null) {
      out.push({ raw: l, zone: 'html' })
      if (new RegExp(htmlEnd, 'i').test(l)) htmlEnd = null
    } else {
      const m = /^ {0,3}(`{3,}|~{3,})(.*)$/.exec(l)
      if (m && (m[1][0] === '~' || !m[2].includes('`'))) {
        out.push({ raw: l, zone: 'code' })
        fence = { ch: m[1][0], len: m[1].length }
      } else if (/^ {0,3}<!--/.test(l)) {
        out.push({ raw: l, zone: 'comment' })
        comment = !l.replace(/^ {0,3}<!--/, '').includes('-->')
      } else if (/^ {0,3}<(pre|script|style|textarea)([ \t>]|$)/i.test(l)) {
        out.push({ raw: l, zone: 'html' })
        htmlEnd = /<\/(pre|script|style|textarea)>/i.test(l) ? null : '</(pre|script|style|textarea)>'
      } else if (/^ {0,3}<[A-Za-z/?!]/.test(l)) {
        out.push({ raw: l, zone: 'html' })
        htmlEnd = ''
      } else {
        out.push({ raw: l, zone: null })
        comment = /<!--((?!-->).)*$/.test(spansOut(l))
      }
    }
  }
  return out
}

/** The title of a heading-like line of any form, null when the line is no heading. */
function headingText(raw: string): string | null {
  const m = /^[ \t>]*(([-*+]|[0-9]{1,9}[.)])[ \t]+)*(\[[ xX]\][ \t]+)?#{1,6}(([ \t].*)?)$/.exec(raw)
  if (!m) return null
  return trim(m[4].replace(/<!--.*?-->/g, '').replace(/[ \t]#+[ \t]*$/, ''))
}

/** The title of a line «## <title>» outside every zone, null otherwise. */
function topHeading(line: Line): string | null {
  if (line.zone !== null) return null
  return /^##[ \t]+(.*\S)[ \t]*$/.exec(line.raw)?.[1] ?? null
}

/** A shortened line for a message: trimmed, at most 80 characters. */
function excerpt(raw: string): string {
  const chars = Array.from(trim(raw))
  return chars.length > 80 ? chars.slice(0, 80).join('') + '…' : chars.join('')
}

function place(zone: Zone): string {
  if (zone === 'code') return 'is inside a code block'
  if (zone === 'comment') return 'is inside an HTML comment'
  if (zone === 'html') return 'is inside HTML'
  return 'is not a line «## <title>» at the start of the line'
}

/** Heading-like lines with a title of the task in any form other than «## <title>» at the start of a line. */
function headingProblems(lines: Line[], where: string): string[] {
  const problems: string[] = []
  const titles: readonly string[] = TITLES
  lines.forEach((l, i) => {
    const h = headingText(l.raw)
    if (h !== null && titles.includes(h) && topHeading(l) !== h) {
      problems.push(
        `${where}, line ${i + 1}: «${excerpt(l.raw)}» — the heading «${h}» ${place(l.zone)}: a heading of the task is the line «## ${h}» at the start of the line, outside lists, quotes, code blocks and HTML`
      )
    }
    const next = lines[i + 1]
    if (next && /^ {0,3}(=+|-+)[ \t]*$/.test(next.raw)) {
      const t = trim(l.raw.replace(/^[ \t>]*/, '').replace(/<!--.*?-->/g, ''))
      if (titles.includes(t)) {
        problems.push(
          `${where}, line ${i + 1}: «${excerpt(l.raw)}» is underlined on the next line: a heading of the task is the line «## <title>» at the start of the line`
        )
      }
    }
  })
  return problems
}

type Found = { where: string; heading: string; start: number; lines: Line[] }

/** Every section of the text under a line «## <title>» with one of the titles, in the order of the lines. */
function found(lines: Line[], where: string, titles: readonly string[]): Found[] {
  const sections: Found[] = []
  lines.forEach((l, i) => {
    const h = topHeading(l)
    if (h === null || !titles.includes(h)) return
    const rest = lines.slice(i + 1)
    const end = rest.findIndex((x) => /^#{1,2}([ \t]|$)/.test(x.raw))
    sections.push({ where, heading: h, start: i, lines: end < 0 ? rest : rest.slice(0, end) })
  })
  return sections
}

const bad = (p: Found, n: number, raw: string, why: string): string =>
  `${p.where}, section «${p.heading}», line ${n}: «${excerpt(raw)}» — ${why}`

/** The points of a section and the problems of its format. */
function scanPoints(p: Found): { points: string[]; problems: string[] } {
  const points: string[][] = []
  const problems: string[] = []
  let cur: string[] | null = null
  let open = false
  let zone: Zone | undefined
  p.lines.forEach((line, key) => {
    const l = line.raw
    const z = line.zone
    const n = p.start + key + 2
    if (z !== null && zone === z) return
    zone = z
    if (blank(l)) {
      if (cur !== null) {
        points.push(cur)
        cur = null
      }
      open = false
    } else if (z === 'code' || fenceLike(l)) {
      problems.push(bad(p, n, l, 'a code block: a point is plain text, a command or an output goes inline in backticks'))
    } else if (z !== null || html(l)) {
      problems.push(bad(p, n, l, 'HTML (a tag or a comment): a point is plain text, without HTML'))
    } else if (/^[ \t]*>/.test(l)) {
      problems.push(bad(p, n, l, 'a quote: a point is plain text'))
    } else if (ruleLike(l)) {
      problems.push(bad(p, n, l, 'a rule or an underline: the section holds the list only'))
    } else if (/^ {0,3}#{1,6}([ \t]|$)/.test(l)) {
      problems.push(bad(p, n, l, 'a heading inside the section: the section holds the list only'))
    } else if (/^([-*+]|[0-9]{1,9}[.)])([ \t]+(\[[ xX]\])?)?[ \t]*$/.test(l)) {
      problems.push(bad(p, n, l, 'an empty point'))
    } else if (item(l) !== null) {
      if (cur !== null) points.push(cur)
      cur = [trim((item(l) as string).replace(/^\[[ xX]\]([ \t]+|$)/, ''))]
      open = true
    } else if (open && cur !== null) {
      cur.push(trim(l))
    } else {
      problems.push(
        bad(
          p,
          n,
          l,
          'text that is not a point: every line of the section is a list item at the start of the line, or the next line of one with no blank line between'
        )
      )
    }
  })
  if (cur !== null) points.push(cur)
  return { points: points.map((point) => point.join('\n')), problems }
}

/** The problems of the format of the section of the picture: no code block, HTML or quote. */
function pictureProblems(p: Found): string[] {
  const problems: string[] = []
  let afterBlank = true
  let zone: Zone | undefined
  p.lines.forEach((line, key) => {
    const l = line.raw
    const z = line.zone
    const n = p.start + key + 2
    if (z !== null && zone === z) return
    zone = z
    if (blank(l)) {
      afterBlank = true
      return
    }
    if (z === 'code' || fenceLike(l)) {
      problems.push(bad(p, n, l, 'a code block: the section of the picture is text without code blocks'))
    } else if (z !== null || html(l)) {
      problems.push(bad(p, n, l, 'HTML (a tag or a comment): the section of the picture is text without HTML'))
    } else if (/^[ \t]*>/.test(l)) {
      problems.push(bad(p, n, l, 'a quote: the section of the picture is plain text and list items'))
    } else if (afterBlank && cols(l) >= 4) {
      problems.push(bad(p, n, l, 'indented by 4 or more right after a blank line, as a code block: start the line at the margin'))
    }
    afterBlank = false
  })
  return problems
}

const fieldLine = (s: string, name: string): boolean => new RegExp(`^ {0,3}([-*+][ \\t]+)?${name}:`).test(s)
const fieldValue = (s: string, name: string): string => trim(s.replace(new RegExp(`^ {0,3}([-*+][ \\t]+)?${name}:[ \\t]*`), ''))

/** The section of the picture names the publication by its link and id, and says what the picture shows. */
function pictureFieldsProblems(p: Found): string[] {
  const raw = p.lines.map((l) => l.raw)
  const at = `${p.where}, section «${p.heading}»`
  const why =
    ' — the section names the approved publication by its link («- Ссылка: <link>»), its id («- id: <id>») and what the picture shows for this task, each once'
  const problems: string[] = []
  for (const f of ['Ссылка', 'id']) {
    const ls = raw.filter((r) => fieldLine(r, f))
    if (ls.length === 0) problems.push(`${at}: no line «${f}: …»${why}`)
    else if (ls.length > 1) problems.push(`${at}: ${ls.length} lines «${f}: …», one expected${why}`)
    else if (fieldValue(ls[0], f) === '') problems.push(`${at}: the line «${f}:» is empty${why}`)
  }
  if (raw.filter((r) => fieldLine(r, 'Срок')).length > 1) problems.push(`${at}: several lines «Срок: …», at most one expected${why}`)
  const describes = raw.some((r) => !blank(r) && !(fieldLine(r, 'Ссылка') || fieldLine(r, 'id') || fieldLine(r, 'Срок')))
  if (!describes) problems.push(`${at}: no text of what the picture shows for this task (its section of the page, the screens and states)${why}`)
  return problems
}

function fieldOf(lines: Line[], name: string): string | null {
  const re = new RegExp(`^ {0,3}([-*+][ \\t]+)?${name}:[ \\t]*\\S`)
  const line = lines.find((l) => re.test(l.raw))
  return line ? fieldValue(line.raw, name) : null
}

function sectionText(lines: Line[]): string {
  const raw = lines.map((l) => l.raw)
  const a = raw.findIndex((r) => !blank(r))
  if (a < 0) return ''
  let b = raw.length - 1
  while (blank(raw[b])) b--
  return raw.slice(a, b + 1).join('\n')
}

export type Picture = { heading: string; section: string; link: string | null; id: string | null; expiry: string | null }

export type Reading = {
  /** The section of the points: «Готово, когда», or «Критерии приёмки» when the text has no «Готово, когда»; null with neither. */
  section: string | null
  points: string[]
  picture: Picture | null
  /** Why the text is not in the simple format the kit reads, one text each. */
  doubts: string[]
}

/** The reading of an issue body as the kit reads the task (no comments yet: the body is the whole thread). */
export function readTask(body: string): Reading {
  const where = 'the issue body'
  const lines = zoned(body)
  const ready = found(lines, where, [READY])
  const criteria = found(lines, where, ['Критерии приёмки'])
  const p = ready.at(-1) ?? criteria.at(-1) ?? null
  const pic = found(lines, where, [PICTURE]).at(-1) ?? null
  const scan = p === null ? { points: [], problems: [] } : scanPoints(p)
  const doubts = [
    ...headingProblems(lines, where),
    ...scan.problems,
    ...(pic === null ? [] : [...pictureProblems(pic), ...pictureFieldsProblems(pic)])
  ]
  return {
    section: p === null ? null : p.heading,
    points: scan.points,
    picture:
      pic === null
        ? null
        : {
            heading: pic.heading,
            section: sectionText(pic.lines),
            link: fieldOf(pic.lines, 'Ссылка'),
            id: fieldOf(pic.lines, 'id'),
            expiry: fieldOf(pic.lines, 'Срок')
          },
    doubts
  }
}

/** A comment of an issue as the thread gives it: its author, text and time (ISO). */
export type ThreadComment = { author: string | null; body: string; createdAt: string | null }

/** A source of the task's sections: the body, or a comment of the issue author that is not the queue's own (🤖). */
type Source = { text: string; at: string | null; k: number }

/** The sources of a thread as the kit's `sources` takes them: the body, then the author's own comments, oldest first. */
function sources(body: string, comments: ThreadComment[], author: string | null): Source[] {
  const out: Source[] = [{ text: body, at: null, k: 0 }]
  comments.forEach((c, i) => {
    if ((c.author ?? '') !== (author ?? '')) return
    if (/^\s*🤖/u.test(c.body)) return
    out.push({ text: c.body, at: c.createdAt, k: i + 1 })
  })
  return out
}

const whereOf = (s: Source): string =>
  s.k === 0 ? 'the issue body' : `the comment of the issue author ${s.at === null ? `no. ${s.k} of the thread` : `of ${s.at}`}`

/** A comment that cancels the picture: just «без картины» (letter case free, at most a full stop after it). */
export const cancelsPicture = (text: string): boolean => /^\s*без[ \t]+картины\.?\s*$/i.test(text.replace(/\r/g, ''))

/** The reading of a whole thread, with the time of the source that holds the picture in force (null: the body). */
export type ThreadReading = Reading & { pictureAt: string | null }

/**
 * The reading of the task as the kit reads its thread now (SELF_CHECK_JQ `expected`): the body, then the comments of
 * the issue author that do not start with 🤖, oldest first. The points: the newest section «Готово, когда» («Критерии
 * приёмки» only when there is none; the other way round for a task of an MVP plan, whose body starts with
 * «<!-- agent-queue:mvp-task »). The picture: the newest section «Утверждённая картина», unless a later source says just
 * «без картины». The doubts: every heading of the task in another form, in any source, and the problems of the two
 * sections in force.
 */
export function readThread(body: string, comments: ThreadComment[], author: string | null): ThreadReading {
  const src = sources(body, comments, author)
  const zonedSources = src.map((s) => ({ s, lines: zoned(s.text) }))
  const all = (titles: readonly string[]): (Found & { source: number })[] =>
    zonedSources.flatMap(({ s, lines }, source) => found(lines, whereOf(s), titles).map((f) => ({ ...f, source })))
  const order = /^\s*<!-- agent-queue:mvp-task /.test(body) ? ['Критерии приёмки', READY] : [READY, 'Критерии приёмки']
  const p = all([order[0]]).at(-1) ?? all([order[1]]).at(-1) ?? null
  const last = all([PICTURE]).at(-1) ?? null
  const pic = last !== null && src.slice(last.source + 1).some((s) => cancelsPicture(s.text)) ? null : last
  const scan = p === null ? { points: [], problems: [] } : scanPoints(p)
  const doubts = [
    ...zonedSources.flatMap(({ s, lines }) => headingProblems(lines, whereOf(s))),
    ...scan.problems,
    ...(pic === null ? [] : [...pictureProblems(pic), ...pictureFieldsProblems(pic)])
  ]
  return {
    section: p === null ? null : p.heading,
    points: scan.points,
    picture:
      pic === null
        ? null
        : {
            heading: pic.heading,
            section: sectionText(pic.lines),
            link: fieldOf(pic.lines, 'Ссылка'),
            id: fieldOf(pic.lines, 'id'),
            expiry: fieldOf(pic.lines, 'Срок')
          },
    doubts,
    pictureAt: pic === null ? null : src[pic.source].at
  }
}

/**
 * The numbers of the dependency lines of a body, sorted and unique: a line «Зависит от #N» or «Depends on #N» (several
 * numbers allowed; Markdown list, checkbox, quote and emphasis marks are ignored; «/issues/N» counts too). «Не зависит
 * от #N» and «Связано с #N» are no dependency.
 */
export function dependencies(body: string): number[] {
  const numbers = new Set<number>()
  for (let line of body.split('\n')) {
    line = line
      .replace(/\r$/, '')
      .replace(/[*_`]/g, '')
      .replace(/^[\s>#]*/, '')
      .replace(/^([-+]|[0-9]+[.)])\s+/, '')
      .replace(/^\[[ xX]\]\s*/, '')
    if (!/^(Зависит|зависит|Depends|depends) (от|on)([\s:#]|$)/.test(line)) continue
    for (const m of line.matchAll(/(?:#|\/issues\/)([0-9]+)/g)) numbers.add(Number(m[1]))
  }
  return [...numbers].sort((a, b) => a - b)
}
