// The rule of the queue as a file, for when the MCP server of the plugin is not available (plugin/fallback.ts decides
// when): written the way `agent-queue rules` of the kit writes its rule (lib/rules.sh), so that the rule reaches Claude
// without the server —
//   entry_rule files: the block between «<!-- agent-queue:begin … -->» and «<!-- agent-queue:end -->» in CLAUDE.md and
//     AGENTS.md of the main checkout, replaced in place or appended after a blank line; the files are created when
//     missing, the text around the block is kept as it is;
//   entry_rule boost: the file .ai/guidelines/agent-queue.md, and the same text in the frame of Laravel Boost in CLAUDE.md
//     and AGENTS.md (the section «=== .ai/agent-queue rules ===» inside <laravel-boost-guidelines>), so that the rule
//     reaches Claude without rebuilding Boost.
// Nothing is committed: as with `agent-queue rules`, the owner commits the files. A project still led by the bash kit —
// whose files hold the kit's own rule («<!-- agent-queue rule v… -->») — is never written: the kit's rule is already
// there, and the kit keeps working as before until the project moves to the plugin.
import { chmod, readFile, rename, stat, writeFile, mkdir } from 'node:fs/promises'
import { dirname, join } from 'node:path'
import type { Project } from './projectdir.ts'
import { QueueError } from './run.ts'
import { ruleText } from './rule.ts'

/** The markers of the block, exactly as lib/rules.sh of the kit writes them. */
export const BEGIN = '<!-- agent-queue:begin (agent-queue rules writes this block; edit templates/agent-queue.md of the kit or the config) -->'
export const END = '<!-- agent-queue:end -->'
/** The section of the rule in the files Laravel Boost renders, and the end of its frame. */
export const BOOST_SECTION = '=== .ai/agent-queue rules ==='
const BOOST_START = '<laravel-boost-guidelines>'
const BOOST_END = '</laravel-boost-guidelines>'
export const GUIDELINE = '.ai/guidelines/agent-queue.md'
export const FILES = ['CLAUDE.md', 'AGENTS.md'] as const

/** The first line of the kit's own rule (templates/agent-queue.md of the kit). */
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

/** Writes a file through a temporary one beside it, keeping the mode of the file it replaces. */
async function writeText(path: string, text: string): Promise<void> {
  await mkdir(dirname(path), { recursive: true })
  const tmp = `${path}.agent-queue.${Math.random().toString(36).slice(2, 10)}`
  await writeFile(tmp, text, { encoding: 'utf8' })
  try {
    const mode = (await stat(path)).mode & 0o777
    await chmod(tmp, mode)
  } catch {
    // A new file keeps the default mode.
  }
  await rename(tmp, path)
}

/** The text between the markers of a file (without them), null when there is no block; broken markers are an error. */
export function fileBlock(text: string | null, path: string): string | null {
  if (text === null) return null
  const lines = text.split('\n').map(lineOf)
  const marks = lines.flatMap((l) => (l === BEGIN ? ['b'] : l === END ? ['e'] : [])).join('')
  if (marks === '') return null
  if (marks !== 'be') {
    throw new QueueError(`${path}: метки блока agent-queue не по порядку или не по одному разу (${marks}) — поправьте файл руками`)
  }
  return lines.slice(lines.indexOf(BEGIN) + 1, lines.indexOf(END)).join('\n')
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
 * kit's rule (a block of the kit is never overwritten: the transition of a project removes it, task #81). Broken
 * markers of the block are an error (QueueError), never a guess.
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
      if (l === BEGIN) {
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

/** The block of the rule taken out of a file, with the blank line withBlock put before it; null when nothing but blanks
 *  is left (the file goes). A file without the block is returned as it is. */
export function withoutBlock(text: string, path: string): string | null {
  if (fileBlock(text, path) === null) return text
  const lines = text.split('\n')
  const begin = lines.findIndex((l) => lineOf(l) === BEGIN)
  const end = lines.findIndex((l) => lineOf(l) === END)
  let from = begin
  let to = end + 1
  // The blank line before an appended block goes with it; a block between two texts leaves one blank line.
  if (from > 0 && lineOf(lines[from - 1]) === '' && (to >= lines.length || lineOf(lines[to]) === '')) from -= 1
  const out = [...lines.slice(0, from), ...lines.slice(to)].join('\n')
  return out.trim() === '' ? null : out
}

/** The Boost section of the rule taken out of a rendered file (the rest of Boost's frame as it is). */
export function withoutBoostSection(text: string): string {
  const lines = text.split('\n')
  const start = lines.findIndex((l) => lineOf(l) === BOOST_SECTION)
  if (start < 0) return text
  const rest = lines.slice(start + 1)
  const offset = rest.findIndex((l) => lineOf(l).startsWith('=== ') || lineOf(l).startsWith(BOOST_END))
  const end = offset < 0 ? lines.length : start + 1 + offset
  return [...lines.slice(0, start), ...lines.slice(end)].join('\n')
}

/** A file of the rule after the move of a project from the kit (task #81): its new text, or null — the file goes. */
export type RuleEdit = { file: string; text: string | null }

/**
 * The rule files of a project of the kit when it moves to the plugin, from their texts now (relative path → text, null
 * for a missing file): `remove` — the kit's rule goes (files: its block in CLAUDE.md and AGENTS.md; boost: the guideline
 * .ai/guidelines/agent-queue.md and its section in Boost's frame of both files), Claude gets the plugin's rule from its
 * MCP server; `file` — the plugin's file rule takes the kit's place, as writeRuleFiles writes it. Only the files that
 * change are returned. Broken markers of a block are an error (QueueError).
 */
export function ruleEdits(entryRule: 'files' | 'boost', mode: 'remove' | 'file', rule: string, texts: Record<string, string | null>): RuleEdit[] {
  const edits: RuleEdit[] = []
  const put = (file: string, next: string | null) => {
    if (next !== (texts[file] ?? null)) edits.push({ file, text: next })
  }
  if (entryRule === 'boost') {
    const guideline = texts[GUIDELINE] ?? null
    if (mode === 'remove') put(GUIDELINE, null)
    else if (guideline === null || normalized(guideline) !== normalized(rule)) put(GUIDELINE, `${rule}\n`)
    for (const file of FILES) {
      const text = texts[file] ?? null
      if (mode === 'remove') {
        if (text !== null && boostSection(text) !== null) put(file, withoutBoostSection(text))
      } else {
        const current = boostSection(text)
        if (current === null || normalized(current) !== normalized(rule)) put(file, withBoostSection(text, rule))
      }
    }
    return edits
  }
  for (const file of FILES) {
    const text = texts[file] ?? null
    const current = fileBlock(text, file)
    if (mode === 'remove') {
      if (text !== null && current !== null) put(file, withoutBlock(text, file))
    } else if (current === null || normalized(current) !== normalized(rule)) {
      put(file, withBlock(text, rule, file))
    }
  }
  return edits
}

export type Written = {
  /** The files written, relative to the main checkout; empty when every one held the rule already. */
  written: string[]
  /** The files that held the same rule (whitespace aside). */
  unchanged: string[]
}

/**
 * Writes the file rule of the plugin into the project, as `agent-queue rules` writes the kit's: only what differs, the
 * rest of each file kept. A project whose files hold the kit's own rule is refused (QueueError): it is led by the kit.
 */
export async function writeRuleFiles(project: Project): Promise<Written> {
  if (await ledByKit(project)) {
    throw new QueueError(`проект ${project.main} ведёт bash-кит (нет отметки plugin.queue: plugin в конфиге, или в CLAUDE.md и AGENTS.md — правило кита): файлы не меняю`)
  }
  const rule = ruleText(project, 'file')
  const result: Written = { written: [], unchanged: [] }
  const targets: { file: string; current: (text: string | null, path: string) => string | null; next: (text: string | null, path: string) => string }[] =
    project.entryRule === 'boost'
      ? [
          { file: GUIDELINE, current: (text) => text, next: () => `${rule}\n` },
          ...FILES.map((file) => ({ file, current: (text: string | null) => boostSection(text), next: (text: string | null) => withBoostSection(text, rule) }))
        ]
      : FILES.map((file) => ({ file, current: fileBlock, next: (text: string | null, path: string) => withBlock(text, rule, path) }))
  for (const target of targets) {
    const path = join(project.main, target.file)
    const text = await readText(path)
    const current = target.current(text, path)
    if (current !== null && normalized(current) !== '' && normalized(current) === normalized(rule)) {
      result.unchanged.push(target.file)
      continue
    }
    await writeText(path, target.next(text, path))
    result.written.push(target.file)
  }
  return result
}
