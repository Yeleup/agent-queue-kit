// What the checker found on a new Orca, and what happens to it (README, «Проверка новой Orca»). The checker's agent
// writes the findings into a file; here they are checked and decided on, so that no rule of the owner depends on what
// an agent remembers:
//
//   a breakage   whose repair changes neither the panel, the texts, the rule of the queue nor the access of the plugin
//                goes into the queue at once — all of them in one task; any other waits for the owner's word;
//   an idea      always waits for «Утверждаю»; at most three at a time, none the owner refused, none an open task has.
//
// The file: { "broken": [Breakage], "ideas": [Idea] }. A breakage and an idea have `key` (a short name in Latin that stays
// the same from check to check), `title` (at most 80 characters), `was` and `will` (at most 200), `fact` (what in Orca is
// behind it: the version, the document or the file), `done` (the points «Готово, когда») and, when an open task of the
// queue holds it already, `issue`. A breakage has besides: `lines` (the ✗ lines of the trial it explains; 0 — the
// plugin's own tests), `cause` (one phrase for the answer, at most 200), `files` (the plugin's files its repair changes),
// `touches` (what of the owner's the repair changes: panel, texts, rule, access; [] — nothing) and, when it needs the
// owner's word for another reason, `ask`.
//
// Pure functions: no network, no Orca, no files.

export const TITLE_MAX = 80
export const TEXT_MAX = 200
export const FACT_MAX = 600
export const IDEAS_MAX = 3

/** What a repair may not change without the owner's word, as the answer names it. */
export const TOUCHES = { panel: 'панель', texts: 'тексты', rule: 'правило очереди', access: 'доступ плагина' }

/** The files of the plugin whose change is one of TOUCHES, whatever the finding says. */
const OWNERS = [
  [/^plugin\/(panel\.tsx|status\.ts)$/, 'panel'],
  [/^plugin\/i18n\.ts$/, 'texts'],
  [/^plugin\/(rule|rulefile|ruleupdate)\.ts$/, 'rule']
]

/** What the repair of a breakage changes of the owner's: what the finding names and what its files are. */
export function touchesOf(broken) {
  const out = new Set(broken.touches)
  for (const file of broken.files) for (const [pattern, what] of OWNERS) if (pattern.test(file)) out.add(what)
  return Object.keys(TOUCHES).filter((t) => out.has(t))
}

/** Why the repair waits for the owner's word; null — it goes into the queue at once. */
export function consentOf(broken) {
  const touches = touchesOf(broken)
  if (touches.length > 0) return `починка меняет ${touches.map((t) => TOUCHES[t]).join(', ')}`
  return broken.ask ?? null
}

// --- what a text may not hold ----------------------------------------------------------------------------------------

/** The data of the projects never go into a task or onto a page. A text with one of these is refused: the checker words
 *  it anew. `names` — the other projects of the owner's Orca. */
const LEAKS = [
  [/(?:\/home\/|\/Users\/|[A-Za-z]:\\Users\\)[^\s/\\]+/, 'путь домашней папки'],
  [/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/, 'почта'],
  [/(?<![\w.])(?:\+?\d[\s()-]*){10,15}(?![\w.])/, 'номер телефона'],
  [/\b(?:gh[pousr]_[A-Za-z0-9]{16,}|github_pat_\w{16,}|sk-[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{12,})/, 'ключ или токен'],
  [/-----BEGIN [A-Z ]*PRIVATE KEY-----/, 'ключ'],
  [/(?<![\d.])(?!127\.0\.0\.1|0\.0\.0\.0)(?:\d{1,3}\.){3}\d{1,3}(?![\d.])/, 'адрес сервера']
]

export function leaksIn(text, names = []) {
  const found = LEAKS.filter(([pattern]) => pattern.test(text)).map(([, what]) => what)
  for (const name of names) {
    const word = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
    if (name.length > 2 && new RegExp(`(?<![\\p{L}\\p{N}_-])${word}(?![\\p{L}\\p{N}_-])`, 'iu').test(text)) found.push(`имя проекта «${name}»`)
  }
  return found
}

// --- the file of the findings ----------------------------------------------------------------------------------------

const KEY = /^[a-z0-9]+(?:-[a-z0-9]+)*$/

/** The findings of the file, checked against the trial they come from: every ✗ with a cause of its own is explained.
 *  Throws one error that names everything wrong. */
export function readFindings(value, result, names = []) {
  const wrong = []
  const text = (at, s, most) => {
    if (typeof s !== 'string' || s.trim() === '') wrong.push(`${at}: нужен текст`)
    else if (/[\r\n]/.test(s)) wrong.push(`${at}: одной строкой`)
    else if ([...s].length > most) wrong.push(`${at}: ${[...s].length} знаков, можно до ${most}`)
    for (const leak of typeof s === 'string' ? leaksIn(s, names) : []) wrong.push(`${at}: ${leak} — данные проектов в задачи и на страницу не попадают`)
  }
  const common = (at, f) => {
    if (typeof f.key !== 'string' || !KEY.test(f.key)) wrong.push(`${at}.key: латиницей через дефис`)
    text(`${at}.title`, f.title, TITLE_MAX)
    text(`${at}.was`, f.was, TEXT_MAX)
    text(`${at}.will`, f.will, TEXT_MAX)
    text(`${at}.fact`, f.fact, FACT_MAX)
    if (!Array.isArray(f.done) || f.done.length === 0) wrong.push(`${at}.done: пункты «Готово, когда»`)
    else f.done.forEach((d, i) => text(`${at}.done[${i}]`, d, FACT_MAX))
    if (f.issue != null && !(Number.isInteger(f.issue) && f.issue > 0)) wrong.push(`${at}.issue: номер открытой задачи`)
  }
  const list = (name) => {
    if (Array.isArray(value?.[name]) && value[name].every((f) => f !== null && typeof f === 'object')) return value[name]
    wrong.push(`${name}: нужен список`)
    return []
  }
  const broken = list('broken')
  const ideas = list('ideas')
  broken.forEach((f, i) => {
    const at = `broken[${i}]`
    common(at, f)
    text(`${at}.cause`, f.cause, TEXT_MAX)
    if (f.ask != null) text(`${at}.ask`, f.ask, TEXT_MAX)
    if (!Array.isArray(f.lines) || !f.lines.every((n) => Number.isInteger(n) && n >= 0 && n <= 8)) wrong.push(`${at}.lines: номера строк пробы (0 — тесты плагина)`)
    if (!Array.isArray(f.files) || f.files.length === 0 || !f.files.every((p) => typeof p === 'string')) wrong.push(`${at}.files: файлы плагина, которые меняет починка`)
    if (!Array.isArray(f.touches) || !f.touches.every((t) => t in TOUCHES)) wrong.push(`${at}.touches: из ${Object.keys(TOUCHES).join(', ')}; [] — ничего из этого`)
  })
  ideas.forEach((f, i) => common(`ideas[${i}]`, f))
  const keys = [...broken, ...ideas].map((f) => f.key)
  for (const key of new Set(keys.filter((k, i) => keys.indexOf(k) !== i))) wrong.push(`key «${key}» назван дважды`)
  const explained = new Set(broken.flatMap((f) => (Array.isArray(f.lines) ? f.lines : [])))
  for (const line of result.lines) {
    if (!line.ok && line.reached !== false && !explained.has(line.n)) wrong.push(`строка ${line.n} пробы — ✗, а поломки о ней нет`)
    if (line.ok && explained.has(line.n)) wrong.push(`строка ${line.n} пробы — ✓, а поломка её называет`)
  }
  if (!result.tests.ok && !explained.has(0)) wrong.push('тесты плагина на этой Orca не прошли, а поломки о них нет (строка 0)')
  if (wrong.length > 0) throw new Error(`Находки не приняты:\n${wrong.map((w) => `- ${w}`).join('\n')}`)
  return { broken, ideas }
}

// --- the decision ----------------------------------------------------------------------------------------------------

const same = (a, b) => a.trim().toLowerCase().replace(/\s+/g, ' ') === b.trim().toLowerCase().replace(/\s+/g, ' ')

/**
 * What happens to the findings. `open` — the open tasks of the plugin's queue, `state` — orca-check/state.mjs.
 *   queue    the breakages that go into the queue now, in one task
 *   going    those an open task repairs already, each with its number: no second task
 *   ask      those whose repair waits for the owner's word, each with the reason
 *   ideas    at most three, each a question to the owner
 *   dropped  the ideas not shown, each with the reason — for the checker, never for the owner
 */
export function decide(findings, state, open) {
  const isOpen = (n) => open.some((t) => t.number === n)
  const out = { queue: [], going: [], ask: [], ideas: [], dropped: [] }
  for (const f of findings.broken) {
    const known = state.repairs.find((r) => isOpen(r.issue) && r.keys.includes(f.key))
    const issue = f.issue != null && isOpen(f.issue) ? f.issue : (known?.issue ?? null)
    const why = consentOf(f)
    if (issue !== null) out.going.push({ ...f, issue })
    else if (why !== null) out.ask.push({ ...f, issue: null, why })
    else out.queue.push({ ...f, issue: null })
  }
  for (const idea of findings.ideas) {
    const drop = (why) => out.dropped.push({ key: idea.key, title: idea.title, why })
    const refused = state.refused.find((r) => r.key === idea.key || same(r.title, idea.title))
    const task = open.find((t) => t.number === idea.issue || same(t.title, idea.title)) ?? open.find((t) => state.shown.some((s) => s.items.some((x) => x.key === idea.key && x.issue === t.number)))
    if (refused) drop('владелец отказался')
    else if (task) drop(`уже есть в открытой задаче #${task.number}`)
    else if (out.ideas.length >= IDEAS_MAX) drop(`больше ${IDEAS_MAX} за раз`)
    else out.ideas.push(idea)
  }
  return out
}
