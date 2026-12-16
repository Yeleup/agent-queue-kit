// The project config of the agent queue, .agent-queue/config.json, as the plugin reads and writes it: the same file and
// format as the kit's (README.md, «Настройки проекта»). Pure functions, no Orca and no Node: the worker
// (plugin/project.ts) reads the files and runs git, these decide what the file says.
//
//   configProblems(text)     the problems of a config text, one line each, in the words and the order of the kit's
//                            check; [] for a valid config (git's check of base_branch is branchProblem here, and the
//                            worker runs git check-ref-format before a commit too)
//   unknownKeys(value)       the keys the kit does not know (its warnings)
//   projectName(name)        a project name by the kit's rule of a new project
//   newConfig(...)           the config a new connection writes
//   configChange(base, branch) what a branch changes in the config: nothing, only tests.full where the base has none,
//                            or anything else (task #132)
//   formOf(value)            the values of the form for a config
//   changedText(text, ...)   the config text with only the changed fields replaced, everything else as written
//
// The key `autopilot` (the MVP autopilot of the kit, removed by task #94) stays a known key, so that the projects that
// have it get no warning, but nothing in it is checked or read. So does `plugin.github_language` (the language of the
// texts in GitHub, a field of the form before 0.3.0): checked, never shown or written by the form; the form's commit
// message is in its language. plugin/fixtures/configs.json holds configs with the
// problems and warnings the check finds in them (plugin/config.test.ts).
import { AGENT_PATTERN, EFFORT_PATTERN, MODEL_PATTERN, REVIEW_DEFAULT } from './models.ts'

export type Json = null | boolean | number | string | Json[] | { [key: string]: Json }
type Obj = { [key: string]: Json }

/** The data rule a new connection writes (the kit's template had the same). */
export const DATA_RULE_TEMPLATE =
  'The issue never contains data from the local database or real conversations (names, phone numbers, addresses, ids of real customers, tokens or keys).'

/** The schedule of the kit's automation of the queue (the plugin creates no automation). */
export const AUTOMATION_TRIGGER = '*/5 * * * *'

/** The path of the config in a project. */
export const CONFIG_PATH = '.agent-queue/config.json'

/** What a config without the object `plugin` (or without one of its keys) reads as: Claude with its own model and
 *  effort, no limit, the texts of GitHub in Russian, the review by Codex with its own settings. */
export const PLUGIN_DEFAULTS = {
  agent: 'claude',
  model: null as string | null,
  effort: null as string | null,
  max_in_progress: null as number | null,
  github_language: 'ru' as 'ru' | 'en',
  review: REVIEW_DEFAULT
}

const isObj = (v: unknown): v is Obj => typeof v === 'object' && v !== null && !Array.isArray(v)
const has = (o: Obj, key: string): boolean => Object.prototype.hasOwnProperty.call(o, key)
const text = (v: unknown): v is string => typeof v === 'string' && v.length > 0
const pathText = (v: unknown): boolean => text(v) && (v === '~' || v.startsWith('~/') || v.startsWith('/'))
const branchText = (v: unknown): boolean => text(v) && /^[A-Za-z0-9][A-Za-z0-9._/-]*$/.test(v)
const relPath = (v: unknown): boolean => text(v) && !v.startsWith('/') && !v.split('/').includes('..')
const nul = (s: string): boolean => s.includes('\u0000')

function cronField(field: string, min: number, max: number): boolean {
  const num = (s: string) => /^[0-9]+$/.test(s) && Number(s) >= min && Number(s) <= max
  const span = (s: string) => {
    if (s === '*') return true
    if (s.includes('-')) {
      const p = s.split('-')
      return p.length === 2 && num(p[0]) && num(p[1]) && Number(p[0]) <= Number(p[1])
    }
    return num(s)
  }
  const item = (s: string) => {
    const p = s.split('/')
    if (p.length === 1) return span(p[0])
    if (p.length === 2) return span(p[0]) && /^[0-9]+$/.test(p[1]) && Number(p[1]) >= 1
    return false
  }
  return field.split(',').every((s) => s.length > 0 && item(s))
}

function cron(v: unknown): boolean {
  if (!text(v)) return false
  const f = v.split(/[ \t]+/).filter((s) => s.length > 0)
  return (
    f.length === 5 &&
    cronField(f[0], 0, 59) &&
    cronField(f[1], 0, 23) &&
    cronField(f[2], 1, 31) &&
    cronField(f[3], 1, 12) &&
    cronField(f[4], 0, 7)
  )
}

function regexOk(v: unknown): boolean {
  if (!text(v)) return false
  try {
    new RegExp(v)
    return true
  } catch {
    return false
  }
}

type Path = (string | number)[]
const pathName = (p: Path): string => p.map((k) => (typeof k === 'number' ? `[${k}]` : `.${k}`)).join('').replace(/^\./, '')

/** Every key the kit does not know, as a path; nothing inside `autopilot` is looked at. */
function unknownPaths(v: Json): Path[] {
  if (!isObj(v)) return []
  const extra = (o: Json, known: string[]): string[] => (isObj(o) ? Object.keys(o).filter((k) => !known.includes(k)) : [])
  const out: Path[] = []
  const top = ['version', 'project', 'repo', 'base_branch', 'cache_dir', 'history_dirs', 'tests', 'data_rule', 'worktree_setup',
    'worktree_cleanup', 'rebase_ignore', 'automation', 'after_merge', 'entry_rule', 'worktree_dependencies', 'autopilot', 'plugin']
  for (const k of extra(v, top)) out.push([k])
  for (const k of extra(v.tests, ['full', 'filtered', 'recorder'])) out.push(['tests', k])
  for (const k of extra(v.worktree_setup, ['run'])) out.push(['worktree_setup', k])
  for (const k of extra(v.worktree_cleanup, ['run', 'report_if', 'hint'])) out.push(['worktree_cleanup', k])
  for (const k of extra(v.automation, ['name', 'trigger'])) out.push(['automation', k])
  if (Array.isArray(v.after_merge))
    v.after_merge.forEach((step, i) => {
      for (const k of extra(step, ['run', 'note', 'if_changed', 'if_running'])) out.push(['after_merge', i, k])
    })
  for (const k of extra(v.plugin, ['agent', 'model', 'effort', 'max_in_progress', 'github_language', 'queue', 'review'])) out.push(['plugin', k])
  if (isObj(v.plugin)) for (const k of extra(v.plugin.review, ['agent', 'model', 'effort'])) out.push(['plugin', 'review', k])
  return out
}

/** The paths of every string in a value, in document order. */
function stringPaths(v: Json, at: Path = []): [Path, string][] {
  if (typeof v === 'string') return [[at, v]]
  if (Array.isArray(v)) return v.flatMap((x, i) => stringPaths(x, [...at, i]))
  if (isObj(v)) return Object.keys(v).flatMap((k) => stringPaths(v[k], [...at, k]))
  return []
}

function without(v: Json, paths: Path[]): Json {
  const copy = JSON.parse(JSON.stringify(v)) as Json
  for (const p of paths) {
    let at: Json = copy
    for (const k of p.slice(0, -1)) at = (at as Obj)[k as string] ?? (at as Json[])[k as number]
    const last = p[p.length - 1]
    if (isObj(at)) delete at[last as string]
  }
  return copy
}

/** The key whose content is not checked: the kit's MVP autopilot, gone with task #94. */
const IGNORED: Path = ['autopilot']

function controlProblems(v: Obj): string[] {
  const out: string[] = []
  for (const [p, s] of stringPaths(without(v, [IGNORED]))) if (nul(s)) out.push(`${pathName(p)}: a NUL character is not allowed`)
  const multiline = (p: Path) => {
    const last = p[p.length - 1]
    return (
      last === 'note' ||
      last === 'hint' ||
      (p.length === 1 && p[0] === 'data_rule') ||
      (p[0] === 'tests' && (p[1] === 'full' || p[1] === 'filtered')) ||
      (p.length === 2 && p[0] === 'worktree_cleanup' && p[1] === 'run') ||
      (p.length === 2 && p[0] === 'worktree_setup' && p[1] === 'run') ||
      (p[0] === 'after_merge' && p.length === 4 && p[2] === 'run')
    )
  }
  for (const [p, s] of stringPaths(without(v, [...unknownPaths(v), IGNORED]))) {
    const name = pathName(p)
    if (nul(s)) continue
    if (multiline(p)) {
      if (/[\u0001-\u0008\u000b-\u001f\u007f]/.test(s)) out.push(`${name}: a control character other than a line break or tab is not allowed`)
    } else if (p.length === 2 && p[0] === 'automation' && p[1] === 'trigger') {
      if (/[\u0001-\u0008\u000a-\u001f\u007f]/.test(s)) out.push(`${name}: a control character is not allowed`)
    } else if (/[\u0001-\u001f\u007f]/.test(s)) out.push(`${name}: a line break or control character is not allowed`)
  }
  return out
}

function stepProblems(step: Json, at: string): string[] {
  if (!isObj(step)) return [`${at}: an object expected`]
  const out: string[] = []
  const ifChanged = () => {
    if (!has(step, 'if_changed')) return
    const c = step.if_changed
    if (!(Array.isArray(c) && c.length > 0 && c.every(relPath))) out.push(`${at}.if_changed: a non-empty list of paths in the repository expected`)
  }
  if (has(step, 'run') && has(step, 'note')) return [`${at}: run or note, not both`]
  if (has(step, 'run')) {
    const r = step.run
    if (!(Array.isArray(r) && r.length > 0 && r.every(text))) out.push(`${at}.run: a non-empty list of commands expected`)
    ifChanged()
    if (has(step, 'if_running') && !(text(step.if_running) && /^[A-Za-z0-9][A-Za-z0-9_.-]*$/.test(step.if_running)))
      out.push(`${at}.if_running: a container name expected`)
  } else if (has(step, 'note')) {
    if (!text(step.note)) out.push(`${at}.note: a text expected`)
    ifChanged()
    if (has(step, 'if_running')) out.push(`${at}.if_running: only for a step with run`)
  } else out.push(`${at}: run or note expected`)
  return out
}

/** The problems of a parsed config, as the kit's check finds them. */
function valueProblems(v: Json): string[] {
  if (!isObj(v)) return ['not a JSON object']
  const out: string[] = []
  const req = (key: string, ok: (x: Json) => boolean, what: string) => {
    if (!(has(v, key) && ok(v[key]))) out.push(`${key}: ${what}`)
  }
  const opt = (key: string, ok: (x: Json) => boolean, what: string) => {
    if (has(v, key) && !ok(v[key])) out.push(`${key}: ${what}`)
  }
  req('version', (x) => x === 1, '1 expected')
  out.push(...controlProblems(v))
  req('project', (x) => text(x) && /^[a-z0-9][a-z0-9-]*$/.test(x), 'a name of [a-z0-9-] expected')
  req('repo', (x) => text(x) && /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(x), 'owner/name expected')
  opt('base_branch', branchText, 'a branch name expected')
  opt('cache_dir', pathText, 'an absolute path or ~/… expected')
  opt('history_dirs', (x) => Array.isArray(x) && x.every(pathText), 'a list of absolute paths or ~/… expected')
  // The command of the full tests may be missing or empty (task #132): the queue then takes no ordinary task of the
  // project — the task «Рабочее место для ИИ», or the first task of an empty project, writes it.
  const tests = has(v, 'tests') ? v.tests : {}
  if (!isObj(tests)) out.push('tests: an object {"full": <the full test command>} expected')
  else {
    if (has(tests, 'full') && typeof tests.full !== 'string') out.push('tests.full: the full test command (text) expected')
    if (has(tests, 'filtered') && !(text(tests.filtered) && tests.filtered.includes('<Name>')))
      out.push('tests.filtered: a command with <Name> expected')
    if (has(tests, 'recorder') && !relPath(tests.recorder)) out.push('tests.recorder: a path in the repository expected')
  }
  req('data_rule', text, 'the rule on data that never goes to GitHub expected')
  if (has(v, 'worktree_setup') && v.worktree_setup !== null) {
    if (!isObj(v.worktree_setup))
      out.push('worktree_setup: an object {"run": <the setup command of a task worktree>} or null (no setup) expected')
    else if (!text(v.worktree_setup.run))
      out.push('worktree_setup.run: the setup command of a task worktree expected (null for the whole key: no setup)')
  }
  if (has(v, 'worktree_cleanup')) {
    const c = v.worktree_cleanup
    if (!isObj(c)) out.push('worktree_cleanup: an object with run expected')
    else {
      if (!text(c.run)) out.push('worktree_cleanup.run: a command expected')
      if (has(c, 'report_if') && !regexOk(c.report_if)) out.push('worktree_cleanup.report_if: a regular expression expected')
      if (has(c, 'hint') && !text(c.hint)) out.push('worktree_cleanup.hint: a text expected')
    }
  }
  opt('rebase_ignore', (x) => Array.isArray(x) && x.every(relPath), 'a list of paths in the repository expected')
  const a = v.automation
  if (!isObj(a)) out.push('automation: an object with name and trigger expected')
  else {
    if (!text(a.name)) out.push('automation.name: a name expected')
    if (!cron(a.trigger)) out.push('automation.trigger: a cron expression of 5 fields expected')
  }
  if (has(v, 'after_merge')) {
    if (!Array.isArray(v.after_merge)) out.push('after_merge: a list of steps expected')
    else v.after_merge.forEach((s, i) => out.push(...stepProblems(s, `after_merge[${i}]`)))
  }
  opt('entry_rule', (x) => x === 'boost' || x === 'files', 'boost or files expected')
  opt('worktree_dependencies', (x) => x === 'own' || x === 'shared', 'own or shared expected')
  if (has(v, 'plugin')) {
    const p = v.plugin
    if (!isObj(p)) out.push('plugin: an object expected (the settings of the Orca plugin Agent Queue)')
    else {
      if (has(p, 'agent') && !(text(p.agent) && AGENT_PATTERN.test(p.agent))) out.push('plugin.agent: the id of an Orca agent expected')
      out.push(...choiceProblems(p, 'plugin'))
      const m = p.max_in_progress
      if (has(p, 'max_in_progress') && !(m === null || (typeof m === 'number' && Number.isInteger(m) && m >= 1)))
        out.push('plugin.max_in_progress: a whole number from 1, or null (no limit), expected')
      if (has(p, 'github_language') && p.github_language !== 'ru' && p.github_language !== 'en')
        out.push('plugin.github_language: ru or en expected')
      if (has(p, 'queue') && p.queue !== 'plugin') out.push('plugin.queue: plugin expected')
      if (has(p, 'review')) {
        const r = p.review
        if (!isObj(r)) out.push('plugin.review: an object expected (the agent that compares a task with its picture: agent, model, effort)')
        else {
          if (has(r, 'agent') && !(text(r.agent) && AGENT_PATTERN.test(r.agent))) out.push('plugin.review.agent: the id of an Orca agent expected')
          out.push(...choiceProblems(r, 'plugin.review'))
        }
      }
    }
  }
  return out
}

/** The model and effort of an agent's settings (`plugin`, `plugin.review`): null (the agent's own) or a value a shell
 *  reads as one word. */
function choiceProblems(o: Obj, at: string): string[] {
  const out: string[] = []
  if (has(o, 'model') && !(o.model === null || (typeof o.model === 'string' && MODEL_PATTERN.test(o.model))))
    out.push(`${at}.model: the id of a model (letters, digits and . _ - : /), or null (the agent's own), expected`)
  if (has(o, 'effort') && !(o.effort === null || (typeof o.effort === 'string' && EFFORT_PATTERN.test(o.effort))))
    out.push(`${at}.effort: a word of lowercase latin letters, or null (the agent's own), expected`)
  return out
}

/** Every string token of a JSON text, keys and repeated members included, decoded. */
function jsonStrings(src: string): string[] {
  const out: string[] = []
  for (let i = 0; i < src.length; i++) {
    if (src[i] !== '"') continue
    let j = i + 1
    while (j < src.length && src[j] !== '"') j += src[j] === '\\' ? 2 : 1
    try {
      out.push(JSON.parse(src.slice(i, j + 1)) as string)
    } catch {
      // Not a string token after all: the text was valid JSON, so this cannot happen.
    }
    i = j
  }
  return out
}

/** Whether git would take the name as a branch (git check-ref-format --branch), for the names the kit's pattern lets
 *  through ([A-Za-z0-9][A-Za-z0-9._/-]*). */
export function branchProblem(name: string): boolean {
  if (!branchText(name)) return true
  if (name.includes('..') || name.includes('//') || name.endsWith('/') || name.endsWith('.') || name === 'HEAD') return true
  return name.split('/').some((part) => part.startsWith('.') || part.endsWith('.lock'))
}

/** The problems of a config text, as the kit's check prints them; [] when the kit takes it. */
export function configProblems(src: string): string[] {
  let value: Json
  try {
    value = JSON.parse(src) as Json
  } catch {
    return ['not valid JSON (exactly one JSON value expected)']
  }
  const problems = valueProblems(value)
  if (problems.length > 0) return problems
  if (jsonStrings(src).some(nul)) return ['a NUL character is not allowed (in a key or a repeated member)']
  const base = (value as Obj).base_branch
  if (typeof base === 'string' && branchProblem(base)) return [`base_branch: a branch name expected (git check-ref-format rejects «${base}»)`]
  return []
}

/** The keys the kit does not know, as its warnings print them. */
export function unknownKeys(value: Json): string[] {
  return unknownPaths(value).map(pathName)
}

/** A project name by the rule of agent-queue init: `tr 'A-Z_. ' 'a-z---' | tr -cd 'a-z0-9-' | sed 's/^-*//'`. */
export function projectName(name: string): string {
  return name
    .replace(/[A-Z]/g, (c) => c.toLowerCase())
    .replace(/[_. ]/g, '-')
    .replace(/[^a-z0-9-]/g, '')
    .replace(/^-+/, '')
}

// --- the form ---------------------------------------------------------------------------------------------------------

/** A step of after_merge the form shows as it is: with a condition, a note, or a command over several lines. */
export type FixedStep = { index: number; text: string }

/** The values of the form, as the panel shows and edits them. A model or an effort null: «по умолчанию», the agent's
 *  own setting. */
export type FormValues = {
  baseBranch: string
  testsFull: string
  /** «Делает задачи»: the agent, its model and effort (`plugin.agent`, `plugin.model`, `plugin.effort`). */
  agent: string
  model: string | null
  effort: string | null
  /** «Сверяет задачу с картиной»: the agent of the review before a task is enqueued, its model and effort
   *  (`plugin.review`). */
  reviewAgent: string
  reviewModel: string | null
  reviewEffort: string | null
  /** null: no limit. */
  maxInProgress: number | null
  /** The commands of the simple steps of after_merge, one per line. */
  afterMerge: string
  dataRule: string
}

/** The text of a model or an effort of the config: a string, or null for anything else (a missing key, null). */
const choiceText = (v: Json | undefined): string | null => (typeof v === 'string' && v !== '' ? v : null)

/** The agent of the review before a task is enqueued, as the config says it: `plugin.review`, Codex with its own
 *  settings without it. */
export function reviewOf(value: Json): { agent: string; model: string | null; effort: string | null } {
  const v = isObj(value) ? value : {}
  const plugin = isObj(v.plugin) ? v.plugin : {}
  const review = isObj(plugin.review) ? plugin.review : {}
  return {
    agent: typeof review.agent === 'string' && review.agent !== '' ? review.agent : PLUGIN_DEFAULTS.review.agent,
    model: choiceText(review.model),
    effort: choiceText(review.effort)
  }
}

/** The language of the texts in GitHub (`plugin.github_language`): the form's commit message is in it. */
export function githubLanguageOf(value: Json): 'ru' | 'en' {
  const v = isObj(value) ? value : {}
  return isObj(v.plugin) && v.plugin.github_language === 'en' ? 'en' : PLUGIN_DEFAULTS.github_language
}

/** The values a form shows for a config (defaults for what it lacks), and the steps of after_merge it shows as they are. */
export function formOf(value: Json): { values: FormValues; fixedSteps: FixedStep[] } {
  const v = isObj(value) ? value : {}
  const tests = isObj(v.tests) ? v.tests : {}
  const plugin = isObj(v.plugin) ? v.plugin : {}
  const simple: string[] = []
  const fixedSteps: FixedStep[] = []
  ;(Array.isArray(v.after_merge) ? v.after_merge : []).forEach((step, index) => {
    const cmds = simpleCommands(step)
    if (cmds) simple.push(...cmds)
    else fixedSteps.push({ index, text: JSON.stringify(step) })
  })
  const max = plugin.max_in_progress
  const review = reviewOf(value)
  return {
    values: {
      baseBranch: typeof v.base_branch === 'string' ? v.base_branch : 'master',
      testsFull: typeof tests.full === 'string' ? tests.full : '',
      agent: typeof plugin.agent === 'string' ? plugin.agent : PLUGIN_DEFAULTS.agent,
      model: choiceText(plugin.model),
      effort: choiceText(plugin.effort),
      reviewAgent: review.agent,
      reviewModel: review.model,
      reviewEffort: review.effort,
      maxInProgress: typeof max === 'number' ? max : null,
      afterMerge: simple.join('\n'),
      dataRule: typeof v.data_rule === 'string' ? v.data_rule : ''
    },
    fixedSteps
  }
}

/** The commands of a step the form edits as lines: `{run: [...]}` without conditions, each command on one line. */
function simpleCommands(step: Json): string[] | null {
  if (!isObj(step) || Object.keys(step).length !== 1 || !Array.isArray(step.run)) return null
  const run = step.run
  return run.length > 0 && run.every((c) => text(c) && !/[\r\n]/.test(c) && c.trim() === c) ? (run as string[]) : null
}

/** The lines of the field «после слияния» as commands: blank lines and surrounding blanks dropped. */
export function commandLines(field: string): string[] {
  return field
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line.length > 0)
}

/** after_merge with its simple steps replaced by one step per command of the field, at the place of the first simple
 *  step (at the end when there was none); the other steps keep their order. */
export function afterMergeWith(current: Json, field: string): Json[] {
  const steps = Array.isArray(current) ? current : []
  const fresh: Json[] = commandLines(field).map((cmd) => ({ run: [cmd] }))
  const out: Json[] = []
  let placed = false
  for (const step of steps) {
    if (simpleCommands(step)) {
      if (!placed) out.push(...fresh)
      placed = true
    } else out.push(step)
  }
  if (!placed) out.push(...fresh)
  return out
}

/** The review's settings as the config writes them. */
const reviewValue = (values: FormValues): Obj => ({ agent: values.reviewAgent, model: values.reviewModel, effort: values.reviewEffort })
/** The review of the form is the one without `plugin.review`: Codex with its own settings. */
const defaultReview = (values: FormValues): boolean =>
  values.reviewAgent === PLUGIN_DEFAULTS.review.agent && values.reviewModel === null && values.reviewEffort === null

/** A JSON value as one text with the keys of its objects sorted: two equal configs give the same text. */
function canonical(v: unknown): string {
  if (Array.isArray(v)) return `[${v.map(canonical).join(',')}]`
  if (isObj(v)) return `{${Object.keys(v).sort().map((k) => `${JSON.stringify(k)}:${canonical(v[k])}`).join(',')}}`
  return JSON.stringify(v)
}

/**
 * What a branch changes in the config of the queue against the base branch (task #132): `none` — nothing (the order of
 * keys and the spaces aside); `tests` — only the command of the full tests (`tests.full`), written where the base names
 * none; `other` — anything else: another key, a command changed or taken away, a text that is no JSON object.
 */
export function configChange(baseText: string, branchText: string): 'none' | 'tests' | 'other' {
  let base: unknown
  let branch: unknown
  try {
    base = JSON.parse(baseText)
    branch = JSON.parse(branchText)
  } catch {
    return 'other'
  }
  if (!isObj(base) || !isObj(branch)) return 'other'
  const fullOf = (v: Obj): unknown => (isObj(v.tests) ? v.tests.full : undefined)
  const rest = (v: Obj): string => {
    const copy: Obj = { ...v }
    if (isObj(copy.tests)) {
      const { full: _full, ...tests } = copy.tests
      if (Object.keys(tests).length === 0) delete copy.tests
      else copy.tests = tests
    }
    return canonical(copy)
  }
  if (rest(base) !== rest(branch)) return 'other'
  const before = fullOf(base)
  const after = fullOf(branch)
  if (canonical(before) === canonical(after) || ((before === undefined || before === '') && (after === undefined || after === ''))) return 'none'
  const none = before === undefined || (typeof before === 'string' && before.trim() === '')
  return none && typeof after === 'string' && after.trim() !== '' ? 'tests' : 'other'
}

/** The config of a new connection: the kit's format, with the plugin's own settings in `plugin` — a model, an effort and
 *  the review only when the form chose them. */
export function newConfig(repo: string, values: FormValues): Obj {
  const project = projectName(repo.split('/')[1] ?? '')
  const afterMerge = afterMergeWith([], values.afterMerge)
  return {
    version: 1,
    project,
    repo,
    base_branch: values.baseBranch,
    tests: { full: values.testsFull },
    data_rule: values.dataRule.trim() === '' ? DATA_RULE_TEMPLATE : values.dataRule,
    automation: { name: `${project}: очередь агентов`, trigger: AUTOMATION_TRIGGER },
    after_merge: afterMerge,
    plugin: {
      agent: values.agent,
      ...(values.model !== null ? { model: values.model } : {}),
      ...(values.effort !== null ? { effort: values.effort } : {}),
      max_in_progress: values.maxInProgress,
      queue: 'plugin',
      ...(defaultReview(values) ? {} : { review: reviewValue(values) })
    }
  }
}

/** The fields the owner changed, as the paths of the config and their new values. */
export function changesOf(value: Json, before: FormValues, after: FormValues): [Path, Json][] {
  const v = isObj(value) ? value : {}
  const out: [Path, Json][] = []
  if (after.baseBranch !== before.baseBranch) out.push([['base_branch'], after.baseBranch])
  if (after.testsFull !== before.testsFull) out.push([['tests', 'full'], after.testsFull])
  if (after.dataRule !== before.dataRule) out.push([['data_rule'], after.dataRule.trim() === '' ? DATA_RULE_TEMPLATE : after.dataRule])
  if (commandLines(after.afterMerge).join('\n') !== commandLines(before.afterMerge).join('\n'))
    out.push([['after_merge'], afterMergeWith(v.after_merge ?? [], after.afterMerge)])
  if (after.agent !== before.agent) out.push([['plugin', 'agent'], after.agent])
  if (after.model !== before.model) out.push([['plugin', 'model'], after.model])
  if (after.effort !== before.effort) out.push([['plugin', 'effort'], after.effort])
  if (after.maxInProgress !== before.maxInProgress) out.push([['plugin', 'max_in_progress'], after.maxInProgress])
  const plugin = isObj(v.plugin) ? v.plugin : {}
  const review: [keyof FormValues, string][] = [['reviewAgent', 'agent'], ['reviewModel', 'model'], ['reviewEffort', 'effort']]
  const changed = review.filter(([field]) => after[field] !== before[field])
  if (changed.length > 0) {
    // A config without plugin.review gets the whole object; one with it, only the keys changed (its others kept).
    if (!isObj(plugin.review)) out.push([['plugin', 'review'], reviewValue(after)])
    else for (const [field, key] of changed) out.push([['plugin', 'review', key], after[field] as Json])
  }
  return out
}

/** The value with the changes applied. */
export function applied(value: Json, changes: [Path, Json][]): Json {
  const copy = JSON.parse(JSON.stringify(value)) as Json
  for (const [path, next] of changes) {
    let at = copy as Obj
    for (const key of path.slice(0, -1)) {
      if (!isObj(at[key as string])) at[key as string] = {}
      at = at[key as string] as Obj
    }
    at[path[path.length - 1] as string] = next
  }
  return copy
}

// --- the text of the file ---------------------------------------------------------------------------------------------

type Member = { key: string; keyStart: number; start: number; end: number; node: Node }
type Node = { start: number; end: number; members?: Member[]; close?: number }

/** A JSON text parsed for the spans of its values (the text is valid JSON: JSON.parse read it first). */
function spans(src: string): Node {
  let i = 0
  const ws = () => {
    while (i < src.length && ' \t\r\n'.includes(src[i])) i++
  }
  const str = () => {
    const start = i
    i++
    while (src[i] !== '"') i += src[i] === '\\' ? 2 : 1
    i++
    return JSON.parse(src.slice(start, i)) as string
  }
  const value = (): Node => {
    ws()
    const start = i
    const c = src[i]
    if (c === '{') {
      i++
      const members: Member[] = []
      ws()
      if (src[i] === '}') {
        i++
        return { start, end: i, members, close: i - 1 }
      }
      for (;;) {
        ws()
        const keyStart = i
        const key = str()
        ws()
        i++ // :
        const node = value()
        members.push({ key, keyStart, start: node.start, end: node.end, node })
        ws()
        if (src[i] === ',') {
          i++
          continue
        }
        i++ // }
        return { start, end: i, members, close: i - 1 }
      }
    }
    if (c === '[') {
      i++
      ws()
      if (src[i] === ']') {
        i++
        return { start, end: i }
      }
      for (;;) {
        value()
        ws()
        if (src[i++] === ',') continue
        return { start, end: i }
      }
    }
    if (c === '"') {
      str()
      return { start, end: i }
    }
    while (i < src.length && !',}] \t\r\n'.includes(src[i])) i++
    return { start, end: i }
  }
  return value()
}

/** The indentation of the line that holds position `at`. */
function lineIndent(src: string, at: number): string {
  const lineStart = src.lastIndexOf('\n', at - 1) + 1
  return /^[ \t]*/.exec(src.slice(lineStart))?.[0] ?? ''
}

/** A value as JSON, two spaces deeper per level, its lines after the first indented by `indent`. */
function formatted(value: Json, indent: string): string {
  return JSON.stringify(value, null, 2).replace(/\n/g, `\n${indent}`)
}

/**
 * The config text with each change written into it and everything else exactly as written: a changed value replaces
 * its old text; a new key goes after the last member of its object, on a line of its own when the object spans lines.
 * The result is checked to read as the config with the changes applied.
 */
export function changedText(src: string, changes: [Path, Json][]): string {
  let out = src
  for (const [path, next] of changes) out = setPath(out, path, next)
  const want = applied(JSON.parse(src) as Json, changes)
  if (JSON.stringify(JSON.parse(out)) !== JSON.stringify(want)) throw new Error('the config text did not take the change')
  return out
}

function setPath(src: string, path: Path, next: Json): string {
  let node = spans(src)
  for (let depth = 0; depth < path.length; depth++) {
    const key = path[depth] as string
    const member = node.members?.find((m) => m.key === key)
    const rest = path.slice(depth + 1)
    if (member && (rest.length === 0 || member.node.members)) {
      if (rest.length === 0) {
        const indent = lineIndent(src, member.keyStart)
        return src.slice(0, member.start) + formatted(next, indent) + src.slice(member.end)
      }
      node = member.node
      continue
    }
    // A missing key (or one that is no object while the path goes deeper): the whole rest as one new value.
    let value: Json = next
    for (const k of [...rest].reverse()) value = { [k as string]: value }
    if (member) {
      const indent = lineIndent(src, member.keyStart)
      return src.slice(0, member.start) + formatted(value, indent) + src.slice(member.end)
    }
    return insertMember(src, node, key, value)
  }
  return src
}

function insertMember(src: string, node: Node, key: string, value: Json): string {
  const members = node.members ?? []
  const close = node.close ?? node.end - 1
  if (members.length === 0) {
    const indent = lineIndent(src, node.start)
    return `${src.slice(0, close)}\n${indent}  ${JSON.stringify(key)}: ${formatted(value, `${indent}  `)}\n${indent}${src.slice(close)}`
  }
  const last = members[members.length - 1]
  const multiline = src.slice(node.start, close).includes('\n')
  if (multiline) {
    const indent = lineIndent(src, members[0].keyStart)
    return `${src.slice(0, last.end)},\n${indent}${JSON.stringify(key)}: ${formatted(value, indent)}${src.slice(last.end)}`
  }
  return `${src.slice(0, last.end)}, ${JSON.stringify(key)}: ${JSON.stringify(value)}${src.slice(last.end)}`
}

/** The text of a new config file. */
export function configText(value: Json): string {
  return `${JSON.stringify(value, null, 2)}\n`
}
