// The rule of the queue in the files of a project: the short block of the plugin (plugin/rule.ts, SHORT_RULE), which
// «Перевести на плагин» (plugin/move.ts) and «Обновить правило» (plugin/ruleupdate.ts) commit into the main checkout —
//   entry_rule files: the block between «<!-- agent-queue:begin … -->» and «<!-- agent-queue:end -->» in CLAUDE.md and
//     AGENTS.md, replaced in place or appended after a blank line; the files are created when missing, the text around
//     the block is kept as it is; the begin markers of earlier versions (the kit's, the plugin's) are recognised;
//   entry_rule boost: the file .ai/guidelines/agent-queue.md, and the same text in the frame of Laravel Boost in CLAUDE.md
//     and AGENTS.md (the section «=== .ai/agent-queue rules ===» inside <laravel-boost-guidelines>), so that the block
//     reaches Claude without rebuilding Boost.
// «Убрать правило» and «Записать правило» (task #106, plugin/ruleupdate.ts) take the plugin's block out again and put it
// back: ruleBlocks says where it lies (the short block or the old full copy, per file), ruleRemovals what the files
// become without it — files: the block from its begin marker (any version) to its end marker, with the blank line
// withBlock puts before it; boost: the guideline deleted, the section out of Boost's frame, the frame out when nothing
// else is left in it —, a file left with nothing but whitespace deleted.
// A project still led by the bash kit holds the kit's own rule («<!-- agent-queue rule v… -->»): the plugin leads it only
// after its move (ledByKit), and never removes or writes it. Nothing here commits: the callers do.
import { readFile } from 'node:fs/promises'
import { join } from 'node:path'
import type { Project } from './projectdir.ts'
import { QueueError } from './run.ts'
import { RULE_MARK } from './rule.ts'

/** The markers of the block the plugin writes. */
export const BEGIN = '<!-- agent-queue:begin (the Orca plugin Agent Queue writes this block) -->'
export const END = '<!-- agent-queue:end -->'
/** The begin marker the kit wrote, and the plugin before version 0.2.0: a block under it is replaced the same way. */
export const KIT_BEGIN = '<!-- agent-queue:begin (agent-queue rules writes this block; edit templates/agent-queue.md of the kit or the config) -->'
/** Any begin marker of the block, of this version or an earlier one. */
const isBegin = (line: string): boolean => /^<!-- agent-queue:begin(?: .*)? -->$/.test(line)
/** The section of the rule in the files Laravel Boost renders, and the end of its frame. */
export const BOOST_SECTION = '=== .ai/agent-queue rules ==='
const BOOST_START = '<laravel-boost-guidelines>'
const BOOST_END = '</laravel-boost-guidelines>'
export const GUIDELINE = '.ai/guidelines/agent-queue.md'
export const FILES = ['CLAUDE.md', 'AGENTS.md'] as const

/** The first line of the kit's own rule. */
const KIT_RULE = /^<!-- agent-queue rule v[0-9]+ -->$/

const normalized = (text: string): string => text.replace(/\s/g, '')
const lineOf = (line: string): string => line.replace(/\r$/, '')

async function readText(path: string): Promise<string | null> {
  try {
    return await readFile(path, 'utf8')
  } catch (error) {
    if ((error as { code?: string }).code === 'ENOENT') return null
    throw new QueueError(`не прочитать ${path}: ${error instanceof Error ? error.message : String(error)}`)
  }
}

/** The begin (`b`) and end (`e`) markers of the block in a text, in order; '' when there are none. */
const marksOf = (lines: string[]): string => lines.flatMap((l) => (isBegin(l) ? ['b'] : l === END ? ['e'] : [])).join('')

/** The markers of a file's block when they are out of order or not once each (`bbe`, `e`, …); null when they are fine. */
export function brokenMarks(text: string | null): string | null {
  if (text === null) return null
  const marks = marksOf(text.split('\n').map(lineOf))
  return marks === '' || marks === 'be' ? null : marks
}

/** The text between the markers of a file (without them), null when there is no block; broken markers are an error. */
export function fileBlock(text: string | null, path: string): string | null {
  if (text === null) return null
  const lines = text.split('\n').map(lineOf)
  const marks = marksOf(lines)
  if (marks === '') return null
  if (marks !== 'be') {
    throw new QueueError(`${path}: метки блока agent-queue не по порядку или не по одному разу (${marks}) — поправьте файл руками`)
  }
  return lines.slice(lines.findIndex(isBegin) + 1, lines.indexOf(END)).join('\n')
}

/** The text of the Boost section of the rule in a rendered file, null when there is none. */
export function boostSection(text: string | null): string | null {
  if (text === null) return null
  const lines = text.split('\n').map(lineOf)
  const start = lines.indexOf(BOOST_SECTION)
  if (start < 0) return null
  const rest = lines.slice(start + 1)
  const end = rest.findIndex((l) => l.startsWith('=== ') || l.startsWith(BOOST_END))
  return (end < 0 ? rest : rest.slice(0, end)).join('\n')
}

const firstLine = (text: string | null): string => (text ?? '').split('\n').map((l) => l.trim()).find((l) => l !== '') ?? ''

/** The rule a file of the rule holds (relative path → text): the guideline itself, the Boost section of a rendered file
 *  (boost), or the block of CLAUDE.md and AGENTS.md (files); null when there is none. Broken markers are an error. */
function ruleIn(entryRule: 'files' | 'boost', file: string, text: string | null): string | null {
  return file === GUIDELINE ? text : entryRule === 'boost' ? boostSection(text) : fileBlock(text, file)
}

/** Whether the files of the rule (relative path → text, as ruleTexts reads them) hold the kit's own rule. */
export function kitRuleIn(entryRule: 'files' | 'boost', texts: Record<string, string | null>): boolean {
  return ruleFiles(entryRule).some((file) => KIT_RULE.test(firstLine(ruleIn(entryRule, file, texts[file] ?? null))))
}

/** Whether the files of the project hold the kit's own rule. */
export async function kitRule(project: Project): Promise<boolean> {
  return kitRuleIn(project.entryRule, await ruleTexts(project.main, project.entryRule))
}

/**
 * Whether the bash kit leads the project: its config does not mark it connected by the plugin, or its files hold the
 * kit's rule (the move of a project puts the short block in its place, task #81). Broken markers of the block are an
 * error (QueueError), never a guess.
 */
export async function ledByKit(project: Project): Promise<boolean> {
  return !project.pluginQueue || (await kitRule(project))
}

/** The block of the rule replaced in place or appended after a blank line; the rest of the file as it is. */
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

/** The Boost section of the rule replaced, or added inside the Boost frame (a frame of its own when there is none). */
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

/** A file of the rule to write: its new text. */
export type RuleEdit = { file: string; text: string }

/** The files of the rule of a project: the guideline and both files for Boost, else CLAUDE.md and AGENTS.md. */
export const ruleFiles = (entryRule: 'files' | 'boost'): string[] => (entryRule === 'boost' ? [GUIDELINE, ...FILES] : [...FILES])

/**
 * The files of the rule with `rule` in its place, from their texts now (relative path → text, null for a missing file):
 * entry_rule files — the block in CLAUDE.md and AGENTS.md; boost — the guideline .ai/guidelines/agent-queue.md and its
 * section in Boost's frame of both files. Only the files that change are returned (whitespace aside, a block that holds
 * the rule already stays). Broken markers of a block are an error (QueueError).
 */
export function ruleEdits(entryRule: 'files' | 'boost', rule: string, texts: Record<string, string | null>): RuleEdit[] {
  const edits: RuleEdit[] = []
  if (entryRule === 'boost') {
    const guideline = texts[GUIDELINE] ?? null
    if (guideline === null || normalized(guideline) !== normalized(rule)) edits.push({ file: GUIDELINE, text: `${rule}\n` })
    for (const file of FILES) {
      const text = texts[file] ?? null
      const current = boostSection(text)
      if (current === null || normalized(current) !== normalized(rule)) edits.push({ file, text: withBoostSection(text, rule) })
    }
    return edits
  }
  for (const file of FILES) {
    const text = texts[file] ?? null
    const current = fileBlock(text, file)
    if (current === null || normalized(current) !== normalized(rule)) edits.push({ file, text: withBlock(text, rule, file) })
  }
  return edits
}

/**
 * The files of the rule that still hold the full copy of the plugin's rule — its first line RULE_MARK (v1), which
 * versions before 0.2.0 wrote when the MCP server was not proved —, from their texts now: the block in CLAUDE.md and
 * AGENTS.md (files), or the guideline and the Boost section of both files (boost). Broken markers are an error.
 */
export function oldCopies(entryRule: 'files' | 'boost', texts: Record<string, string | null>): string[] {
  return ruleFiles(entryRule).filter((file) => firstLine(ruleIn(entryRule, file, texts[file] ?? null)) === RULE_MARK)
}

/** Where the plugin's rule lies in a file: the short block, or the old full copy (v1, its first line RULE_MARK). */
export type RuleBlock = { file: string; kind: 'short' | 'old' }

/**
 * The files of the rule that hold the plugin's rule now (texts as ruleTexts reads them), in the order of ruleFiles: the
 * block in CLAUDE.md and AGENTS.md (files), or the guideline and the Boost section of both files (boost) — the short
 * block, or the old full copy. A block of the kit's rule is not the plugin's (kitRuleIn). Broken markers are an error.
 */
export function ruleBlocks(entryRule: 'files' | 'boost', texts: Record<string, string | null>): RuleBlock[] {
  const blocks: RuleBlock[] = []
  for (const file of ruleFiles(entryRule)) {
    const rule = ruleIn(entryRule, file, texts[file] ?? null)
    if (rule === null || KIT_RULE.test(firstLine(rule))) continue
    blocks.push({ file, kind: firstLine(rule) === RULE_MARK ? 'old' : 'short' })
  }
  return blocks
}

/** The first file of the rule whose block markers are broken, and its markers (entry_rule files; Boost's files have
 *  none); null when every file is fine. */
export function brokenFile(entryRule: 'files' | 'boost', texts: Record<string, string | null>): { file: string; marks: string } | null {
  if (entryRule === 'boost') return null
  for (const file of FILES) {
    const marks = brokenMarks(texts[file] ?? null)
    if (marks !== null) return { file, marks }
  }
  return null
}

/** The lines of a text without lines[from..to] (inclusive) and the blank line before them — or, with nothing before
 *  them, the blank line after them. */
function cut(lines: string[], from: number, to: number): string[] {
  const blank = (i: number) => i >= 0 && i < lines.length && lineOf(lines[i]).trim() === ''
  if (from > 0 && blank(from - 1)) return [...lines.slice(0, from - 1), ...lines.slice(to + 1)]
  if (from === 0 && blank(to + 1) && to + 2 < lines.length) return lines.slice(to + 2)
  return [...lines.slice(0, from), ...lines.slice(to + 1)]
}

/** A text, or null when nothing but whitespace is left in it (its file goes). */
const leftOver = (lines: string[]): string | null => (lines.join('\n').trim() === '' ? null : lines.join('\n'))

/**
 * A file's text without the block of the rule: its lines from the begin marker (any version) to the end marker, with
 * the blank line withBlock puts before it; the rest of the file as it is. Null when nothing but whitespace is left (the
 * file goes) or there is no file; a text without a block comes back as it is. Broken markers are an error.
 */
export function withoutBlock(text: string | null, path: string): string | null {
  if (text === null || fileBlock(text, path) === null) return text
  const lines = text.split('\n')
  const begin = lines.findIndex((l) => isBegin(lineOf(l)))
  const end = lines.findIndex((l) => lineOf(l) === END)
  return leftOver(cut(lines, begin, end))
}

/**
 * A rendered file's text without the Boost section of the rule (its heading to the next section or the end of the
 * frame); the frame of Boost goes too when nothing else is left in it, with the blank line withBoostSection puts
 * before a frame of its own. Null when nothing but whitespace is left (the file goes) or there is no file; a text
 * without the section comes back as it is.
 */
export function withoutBoostSection(text: string | null): string | null {
  if (text === null) return null
  let lines = text.split('\n')
  const start = lines.findIndex((l) => lineOf(l) === BOOST_SECTION)
  if (start < 0) return text
  const offset = lines.slice(start + 1).findIndex((l) => lineOf(l).startsWith('=== ') || lineOf(l).startsWith(BOOST_END))
  lines = [...lines.slice(0, start), ...lines.slice(offset < 0 ? lines.length : start + 1 + offset)]
  const open = lines.findIndex((l) => lineOf(l).startsWith(BOOST_START))
  const close = lines.findIndex((l, i) => i > open && lineOf(l).startsWith(BOOST_END))
  if (open >= 0 && close > open && lines.slice(open + 1, close).every((l) => lineOf(l).trim() === '')) lines = cut(lines, open, close)
  return leftOver(lines)
}

/** A file of the rule to change: its new text, or null — the file goes. */
export type RuleChange = { file: string; text: string | null }

/**
 * The files of the rule without the plugin's rule, from their texts now (relative path → text, null for a missing
 * file): entry_rule files — the block out of CLAUDE.md and AGENTS.md (withoutBlock); boost — the guideline deleted and
 * the section out of Boost's frame of both files (withoutBoostSection). Only the files that change; a file left with
 * nothing goes (text null). The callers refuse the kit's rule before (kitRuleIn). Broken markers are an error.
 */
export function ruleRemovals(entryRule: 'files' | 'boost', texts: Record<string, string | null>): RuleChange[] {
  const changes: RuleChange[] = []
  for (const { file } of ruleBlocks(entryRule, texts)) {
    const text = texts[file] ?? null
    changes.push({ file, text: file === GUIDELINE ? null : entryRule === 'boost' ? withoutBoostSection(text) : withoutBlock(text, file) })
  }
  return changes
}

/** The texts of the rule files of a project's main checkout (null for a missing file). */
export async function ruleTexts(main: string, entryRule: 'files' | 'boost'): Promise<Record<string, string | null>> {
  const texts: Record<string, string | null> = {}
  for (const file of ruleFiles(entryRule)) texts[file] = await readText(join(main, file))
  return texts
}
