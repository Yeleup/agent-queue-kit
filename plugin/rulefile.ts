// The rule of the queue in the files of a project: the short block of the plugin (plugin/rule.ts, SHORT_RULE), which
// «Перевести на плагин» (plugin/move.ts) and «Обновить правило» (plugin/ruleupdate.ts) commit into the main checkout —
//   entry_rule files: the block between «<!-- agent-queue:begin … -->» and «<!-- agent-queue:end -->» in CLAUDE.md and
//     AGENTS.md, replaced in place or appended after a blank line; the files are created when missing, the text around
//     the block is kept as it is; the begin markers of earlier versions (the kit's, the plugin's) are recognised;
//   entry_rule boost: the file .ai/guidelines/agent-queue.md, and the same text in the frame of Laravel Boost in CLAUDE.md
//     and AGENTS.md (the section «=== .ai/agent-queue rules ===» inside <laravel-boost-guidelines>), so that the block
//     reaches Claude without rebuilding Boost.
// A project still led by the bash kit holds the kit's own rule («<!-- agent-queue rule v… -->»): the plugin leads it only
// after its move (ledByKit). Nothing here commits: the callers do.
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

/** The text between the markers of a file (without them), null when there is no block; broken markers are an error. */
export function fileBlock(text: string | null, path: string): string | null {
  if (text === null) return null
  const lines = text.split('\n').map(lineOf)
  const marks = lines.flatMap((l) => (isBegin(l) ? ['b'] : l === END ? ['e'] : [])).join('')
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

/** Whether the files of the project hold the kit's own rule. */
export async function kitRule(project: Project): Promise<boolean> {
  const texts: (string | null)[] = []
  for (const file of FILES) {
    const path = join(project.main, file)
    const text = await readText(path)
    texts.push(project.entryRule === 'boost' ? boostSection(text) : fileBlock(text, path))
  }
  if (project.entryRule === 'boost') texts.push(await readText(join(project.main, GUIDELINE)))
  return texts.some((text) => KIT_RULE.test(firstLine(text)))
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
  return ruleFiles(entryRule).filter((file) => {
    const text = texts[file] ?? null
    const rule = file === GUIDELINE ? text : entryRule === 'boost' ? boostSection(text) : fileBlock(text, file)
    return firstLine(rule) === RULE_MARK
  })
}

/** The texts of the rule files of a project's main checkout (null for a missing file). */
export async function ruleTexts(main: string, entryRule: 'files' | 'boost'): Promise<Record<string, string | null>> {
  const texts: Record<string, string | null> = {}
  for (const file of ruleFiles(entryRule)) texts[file] = await readText(join(main, file))
  return texts
}
