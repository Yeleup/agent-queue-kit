// «Ждёт тебя» (task 6 of the set, screen A4 of the picture): the pure parts — what the agent of a task asks, read from
// its terminal; whether an answer typed into that terminal is there; which waiting tasks get a notification of Orca.
//
//   questionOf(lines)                 the agent's last message in the newest lines of its terminal (`terminal.read`)
//   oneLine(text)                     an answer as it is typed into the agent's chat: one line
//   answerSeen(lines, answer, q)      the answer is in the terminal after the question (wrapping and frames aside)
//   noteOf(comments, author)          the newest 🤖 comment of the issue author: the reason of a block, and its time
//   toNotify(waiting, before)         the tasks of «Ждёт тебя» not notified yet for their present block
//
// The terminal of an agent is a TUI: its output wraps at the terminal's width, frames its input with box-drawing
// characters and marks the agent's messages (Claude: «⏺»). The reading here holds to what every agent shares — the
// newest lines, the input area at the bottom, a message as a block of lines — and never guesses more: what it cannot
// read is no question (null), and the panel sends the person to the agent's chat.
import type { QueueTask } from './protocol.ts'

/** How much of a question the panel shows: the end of a longer one. */
export const QUESTION_MAX = 1500

/** Lines of blanks and box-drawing characters only (frames, rules). */
const FRAME_ONLY = /^[\s─-╿]*$/u
/** The top of an input area: a box that opens (╭ ┌) or a rule (── …). */
const INPUT_TOP = /^\s*([╭┌]|[─━]{8,}\s*$)/u
/** The bottom of a box (╰ └). */
const BOX_BOTTOM = /^\s*[╰└]/u
/** An empty prompt of an input box. */
const EMPTY_PROMPT = /^[>❯›]?\s*$/u
/** An agent's message: a line marked by the agent (Claude «⏺», «●», Codex «•»). */
const MESSAGE = /^\s*[⏺●•]\s?/u
/** A tool call of the agent (`⏺ Bash(…)`, `⏺ Read(…)`): not a message to the person. */
const TOOL_CALL = /^\s*[⏺●•]\s*[A-Za-z_][\w.-]*\(/u

const trimEnd = (line: string) => line.replace(/\s+$/u, '')
/** A line without the side frames of a box (│ … │). */
const unframe = (line: string) => trimEnd(line.replace(/^\s*[│┃]\s?/u, '').replace(/\s*[│┃]\s*$/u, ''))

/**
 * The agent's last message in the newest lines of its terminal: a dialog at its bottom (a permission, a choice — the
 * boxes there hold more than an empty prompt), otherwise above its input area the newest line the agent marked as its
 * message (not a tool call) with the lines under it, otherwise the last block of text. Null when there is none.
 */
export function questionOf(lines: readonly string[], max = QUESTION_MAX): string | null {
  const all = lines.map((l) => trimEnd(String(l ?? '')))
  const cut = (text: string) => (text.length > max ? `…${text.slice(text.length - max + 1)}` : text)
  // The input area at the bottom: from its topmost frame among the last lines.
  let end = all.length
  for (let i = all.length - 1; i >= Math.max(0, all.length - 30); i--) if (INPUT_TOP.test(all[i])) end = i
  let last = all.length - 1
  while (last > end && !BOX_BOTTOM.test(all[last])) last--
  const dialog = all
    .slice(end, last + 1)
    .filter((l) => !FRAME_ONLY.test(l))
    .map((l) => unframe(l).trim())
    .filter((l) => !EMPTY_PROMPT.test(l))
  if (dialog.length >= 2) return cut(dialog.join('\n'))
  let body = all.slice(0, end)
  while (body.length > 0 && FRAME_ONLY.test(body[body.length - 1])) body.pop()
  if (body.length === 0) return null
  let start = -1
  for (let i = body.length - 1; i >= 0; i--) {
    if (MESSAGE.test(body[i]) && !TOOL_CALL.test(body[i])) {
      start = i
      break
    }
  }
  let block: string[]
  if (start >= 0) {
    block = body.slice(start)
    block[0] = block[0].replace(MESSAGE, '')
  } else {
    // No marked message: the last block of text, up to the blank line above it.
    let from = body.length - 1
    while (from > 0 && !FRAME_ONLY.test(body[from - 1])) from--
    block = body.slice(from)
  }
  const text = block
    .map(unframe)
    .filter((l, i, a) => !(FRAME_ONLY.test(l) && i > 0 && FRAME_ONLY.test(a[i - 1])))
    .map((l) => l.replace(/^\s+/u, ''))
    .join('\n')
    .trim()
  return text === '' ? null : cut(text)
}

/** An answer as it is typed into the agent's chat: one line — a line break there could send it half-typed. */
export function oneLine(text: string): string {
  return text
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l !== '')
    .join(' ')
}

/** Text with no blanks and no box-drawing characters: the terminal wraps and frames what it shows. */
const squash = (text: string) => text.replace(/[\s─-╿]/gu, '')

/**
 * Whether the answer is in the terminal after the question: the newest place of the question's end, then the answer
 * anywhere after it (the whole read when the question is not there, or not known).
 */
export function answerSeen(lines: readonly string[], answer: string, question: string | null): boolean {
  const flat = squash(oneLine(answer))
  if (flat === '') return false
  const all = squash(lines.join('\n'))
  const end = question ? squash(question).slice(-40) : ''
  const at = end !== '' ? all.lastIndexOf(end) : -1
  return all.indexOf(flat, at >= 0 ? at + end.length : 0) >= 0
}

/** A comment as gh lists it (`author.login`) or as the claim reads it (`author`). */
type AnyComment = { author: { login: string } | string | null; body: string | null; createdAt: string }

const loginOf = (c: AnyComment) => (typeof c.author === 'string' ? c.author : (c.author?.login ?? null))
const time = (iso: string): number => {
  const t = Date.parse(iso)
  return Number.isFinite(t) ? t : 0
}

/** The newest 🤖 comment of the issue author — the reason of a block, the question of a kit's agent —, without «🤖». */
export function noteOf(comments: readonly AnyComment[], author: string | null): { text: string; at: number } | null {
  let found: { text: string; at: number } | null = null
  for (const c of comments) {
    const body = c.body ?? ''
    if (author === null || loginOf(c) !== author || !body.startsWith('🤖')) continue
    const at = time(c.createdAt)
    if (found === null || at >= found.at) found = { text: body.replace(/^🤖\s*/u, '').trim(), at }
  }
  return found
}

/** The key of a project's notified tasks in the plugin's storage: number → the time of the block notified. */
export const notifiedKey = (projectId: string): string => `notified:${projectId}`

/**
 * The tasks of «Ждёт тебя» to notify now: those not notified for their present block (a newer 🤖 comment is a new
 * block). `before` — what was notified at the reads before; null at the very first read of the project, which notifies
 * nothing (as the panel marks nothing «новая» at its first opening). `record` is what to keep for the next read.
 */
export function toNotify(waiting: readonly QueueTask[], before: Record<string, number> | null): { tasks: QueueTask[]; record: Record<string, number> } {
  const record: Record<string, number> = {}
  const tasks: QueueTask[] = []
  for (const task of waiting) {
    const at = task.since ?? 0
    record[String(task.number)] = at
    if (before === null) continue
    const was = before[String(task.number)]
    if (typeof was !== 'number' || was < at) tasks.push(task)
  }
  return { tasks, record }
}
