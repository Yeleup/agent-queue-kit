// The rule of the queue in the files of a project as earlier versions wrote it. Since 0.3.6 the plugin writes nothing
// there (plugin/rulefile.ts, task #122), but what was written stays in projects: the plugin's block until «Убрать
// правило» takes it out, the kit's rule until «Перевести на плагин». The tests build the files of a project with these,
// so that both removals are proved against exactly what was written: the short block of versions 0.2.0–0.3.5 (word for
// word as the approved picture of task #94 shows it) under the plugin's begin marker; the begin marker of the kit (and
// of the plugin before 0.2.0, over its full copy of the rule); the way a block went into a file — between the markers in
// CLAUDE.md and AGENTS.md (withBlock), or as a section in the frame of Laravel Boost (withBoostSection).
import { BOOST_SECTION, END, fileBlock } from '../rulefile.ts'

/** The begin marker the plugin wrote over its block (0.2.0–0.3.5). */
export const BEGIN = '<!-- agent-queue:begin (the Orca plugin Agent Queue writes this block) -->'
/** The begin marker the kit wrote, and the plugin before version 0.2.0. */
export const KIT_BEGIN = '<!-- agent-queue:begin (agent-queue rules writes this block; edit templates/agent-queue.md of the kit or the config) -->'

/** The first line of the short block: the version of its text. */
export const SHORT_MARK = '<!-- agent-queue plugin rule v2 -->'

/** The short block of the rule, without its markers, as versions 0.2.0–0.3.5 wrote it. */
export const SHORT_RULE = [
  SHORT_MARK,
  '# Agent Task Queue',
  '',
  'Code changes of this project go through its queue of agent tasks, led by the Orca plugin «Agent Queue». When the user asks for a code change (feature, bug fix, refactoring, migration, UI change), call `queue.rule` — a tool of the plugin\'s MCP server `agent-queue` — with `project`, the absolute path of this checkout, and follow the rule it returns.',
  '',
  'Without the tools of `agent-queue` in this session, put nothing into the queue in another way: tell the user that the queue works in a session started by Orca with the plugin «Agent Queue» on. «Сделай сам» or «без очереди»: the change is made in this session, without the queue.',
  '',
  'The agent of a queue task follows its task, not this rule.'
].join('\n')

/** The short block with its markers, alone in a file. */
export const SHORT_BLOCK = `${BEGIN}\n${SHORT_RULE}\n${END}\n`

const lineOf = (line: string): string => line.replace(/\r$/, '')
const isBegin = (line: string): boolean => /^<!-- agent-queue:begin(?: .*)? -->$/.test(line)
const BOOST_START = '<laravel-boost-guidelines>'
const BOOST_END = '</laravel-boost-guidelines>'

/** A file with the block of `rule` under the plugin's begin marker: replaced in place, or appended after a blank line. */
export function withBlock(text: string | null, rule: string, path: string): string {
  const block = `${BEGIN}\n${rule}\n${END}`
  if (text === null || text === '') return `${block}\n`
  if (fileBlock(text, path) !== null) {
    const out: string[] = []
    let skip = false
    for (const raw of text.split('\n')) {
      const l = lineOf(raw)
      if (isBegin(l)) {
        out.push(block)
        skip = true
      } else if (skip && l === END) skip = false
      else if (!skip) out.push(raw)
    }
    return out.join('\n')
  }
  return `${text}${text.endsWith('\n') ? '' : '\n'}\n${block}\n`
}

/** A file with `rule` as the section of the queue in Boost's frame: replaced, or added inside the frame (a frame of its
 *  own after a blank line when there is none). */
export function withBoostSection(text: string | null, rule: string): string {
  const section = `${BOOST_SECTION}\n\n${rule}\n`
  if (text === null || text === '') return `${BOOST_START}\n${section}${BOOST_END}\n`
  const lines = text.split('\n')
  const start = lines.findIndex((l) => lineOf(l) === BOOST_SECTION)
  if (start >= 0) {
    const rest = lines.slice(start + 1)
    const offset = rest.findIndex((l) => lineOf(l).startsWith('=== ') || lineOf(l).startsWith(BOOST_END))
    const end = offset < 0 ? lines.length : start + 1 + offset
    return [...lines.slice(0, start), ...section.split('\n'), ...lines.slice(end)].join('\n')
  }
  const close = lines.findIndex((l) => lineOf(l).startsWith(BOOST_END))
  if (close >= 0) return [...lines.slice(0, close), ...section.split('\n'), ...lines.slice(close)].join('\n')
  return `${text}${text.endsWith('\n') ? '' : '\n'}\n${BOOST_START}\n${section}${BOOST_END}\n`
}
