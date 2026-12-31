// The eight lines of the trial (orca-check/probe.mjs), as the approved picture of task #151 names them, and what the
// trial prints. A line is judged by a fact — a file, a process, a label of the task, an answer of the plugin —, never by
// the text of a screen: Claude Code draws over what was there before it.
import { compareVersions } from './releases.mjs'

/** The lines in their order: the title the trial prints, and the fact it is judged by. */
export const LINES = [
  { title: 'Плагин работает', fact: 'ответ плагина' },
  { title: 'Подготовка рабочего места прошла', fact: 'файл, который оставила подготовка' },
  { title: 'Агент один, модель из настроек', fact: 'процесс агента' },
  { title: 'Правило очереди получено', fact: 'ответ queue.rule' },
  { title: 'Вопрос дошёл до «Ждёт тебя», ответ — до агента', fact: 'метка задачи и файл с ответом' },
  { title: 'После обрыва связи продолжил сам', fact: 'новый процесс агента, разговор тот же, агент один, окно на месте' },
  { title: 'Самопроверка → тесты → слияние', fact: 'PR влит, задача закрыта' },
  { title: 'Рабочее место убрано', fact: 'папки и ветки нет' }
]

/**
 * The lines while the trial goes on. Every line ends once: `pass` or `fail` with its reason, the first word counts.
 * What the trial never came to is ✗ too, with the line that stopped it and `reached: false`: it has no cause of its own.
 */
export class Lines {
  constructor(say = () => undefined) {
    this.say = say
    this.ends = LINES.map(() => null)
  }

  /** Line n (1–8) is ✓; `why` — the fact. */
  pass(n, why) {
    this.end(n, true, why)
  }

  /** Line n is ✗ for the reason. */
  fail(n, why) {
    this.end(n, false, why)
  }

  end(n, ok, why) {
    if (this.ends[n - 1] !== null) return
    this.ends[n - 1] = { n, title: LINES[n - 1].title, ok, why }
    this.say(lineText(this.ends[n - 1]))
  }

  has(n) {
    return this.ends[n - 1] !== null
  }

  /** The end of the trial: a line without a word was not reached. */
  close() {
    // The last ✗ is the one that ended the task: some let it go on.
    const stopped = this.ends.findLast((e) => e !== null && !e.ok)
    LINES.forEach((_, i) => {
      if (this.ends[i] !== null) return
      this.fail(i + 1, stopped ? `не дошло: остановилось на строке ${stopped.n}` : 'не дошло')
      this.ends[i].reached = false
    })
    return this.ends
  }
}

/** From this version on the plugin closes its agent's terminal without switching Orca's window (task #163). */
export const WINDOW_SINCE = '0.3.21'
/** Whether line 6 looks at Orca's window too: the trial also runs with the version that stands at the owner, and an
 *  older plugin does switch it. */
export const watchesWindow = (version) => compareVersions(version, WINDOW_SINCE) >= 0

/**
 * What is seen after the connection came back, tick by tick (line 6). `before` — the processes of the agent before it was
 * cut. The plugin went on when only new processes are there; a word written before that is of the old one, which went on
 * by itself, and proves nothing of the plugin.
 */
export class Again {
  constructor(before) {
    this.before = before
    this.fresh = false
    this.early = false
  }

  /** `pids` — the agent's processes now, `word` — the word it wrote after the pause, null while there is none; the word is
   *  read before the processes. Answers true once it is known whether the plugin went on. */
  look(pids, word) {
    if (!this.fresh && word !== null) this.early = true
    else if (pids.length > 0 && pids.every((pid) => !this.before.includes(pid))) this.fresh = true
    return this.fresh || this.early
  }
}

/** The reason of a ✗ of line 6, with the cause when Orca's agent hooks do not stand; `hooks` — orca-check/hooks.mjs. */
export const withHooks = (why, hooks) => (hooks?.state === 'off' ? `${why}; причина — ${hooks.why}` : why)

/**
 * The end of line 6 «После обрыва связи продолжил сам». `again` — what was seen (Again); `word` — what the agent wrote
 * after the pause (null: nothing), `expected` — what it had to; `pids` — its processes now; `talks` — its conversations
 * before and now; `window` — whether the main checkout of the trial was the workspace in Orca's window before the
 * connection was cut and after the agent went on (true, false, null: Orca did not say), or null: not looked at; `hooks` —
 * whether Orca's agent hooks stand (withHooks). `stopped`: the task goes no further.
 */
export function wentOn({ again, word, expected, pids, talks, window, hooks }) {
  const fail = (why, stopped = false) => ({ ok: false, why: withHooks(why, hooks), stopped })
  if (again.early) return fail('плагин не продолжил агента: слово после обрыва записал прежний процесс')
  if (!again.fresh) return fail('плагин не продолжил агента', true)
  if (word === null) return fail('агент запущен снова, но работу не продолжил', true)
  if (word !== expected) return fail('после обрыва агент записал другое слово')
  if (talks.now.length !== 1 || talks.now.join() !== talks.before.join()) return fail(`разговоров агента: ${talks.now.length}, а был один`)
  if (pids.length > 1 || pids.some((pid) => again.before.includes(pid))) return fail(`процессов агента: ${pids.length}${pids.some((pid) => again.before.includes(pid)) ? ', среди них прежний' : ''}`)
  if (window !== null) {
    if (window.before !== true) return fail(window.before === null ? 'Orca не сказала, что открыто в её окне перед обрывом связи' : 'основная копия не открылась в окне Orca перед обрывом связи: продолжение при другом рабочем месте в окне не проверено')
    if (window.after !== true) return fail(window.after === null ? 'Orca не сказала, что открыто в её окне после продолжения агента' : 'плагин переключил окно Orca: после продолжения агента в нём не основная копия проекта')
  }
  return { ok: true, why: `новый процесс, разговор тот же, агент один${window === null ? '' : ', окно Orca на месте'}`, stopped: false }
}

/** Whether the workspace at `path` is the one in Orca's window, by the answer of `orca worktree ps`; null — it does not say. */
export function inWindow(answer, path) {
  const all = answer?.ok === true && Array.isArray(answer.result?.worktrees) ? answer.result.worktrees : []
  const active = all.filter((w) => w.isActive === true)
  return active.length === 0 ? null : active.length === 1 && active[0].path === path
}

/** «✗ Подготовка рабочего места прошла — нет файла .trial/setup.txt». */
export const lineText = (line) => `  ${line.ok ? '✓' : '✗'} ${line.title}${line.why ? ` — ${line.why}` : ''}`

export const passed = (lines) => lines.filter((l) => l.ok).length

/** The end the trial prints: «Проба: 7 из 8». */
export const total = (lines) => `Проба: ${passed(lines)} из ${LINES.length}`

/**
 * The result of a trial, as the checker keeps it: the Orca and the plugin it ran, the plugin's own tests on that Orca,
 * the lines — or `why` it did not come to its end (then nothing was tested).
 */
export function readResult(text) {
  const r = JSON.parse(text)
  if (r === null || typeof r !== 'object' || typeof r.orca !== 'string' || typeof r.plugin !== 'string') throw new Error('not a result of a trial')
  if (typeof r.notTested === 'string') return { ...r, lines: [], tests: null }
  if (!Array.isArray(r.lines) || r.lines.length !== LINES.length || !r.lines.every((l, i) => l.n === i + 1 && typeof l.ok === 'boolean')) {
    throw new Error(`a result of a trial has ${LINES.length} lines`)
  }
  if (r.tests === null || typeof r.tests !== 'object' || typeof r.tests.ok !== 'boolean') throw new Error("a result of a trial tells of the plugin's own tests")
  return r
}

/** Whether Orca may be installed as far as the trial tells: all eight lines ✓ and the plugin's own tests passed. */
export const green = (result) => result.lines.length === LINES.length && result.lines.every((l) => l.ok) && result.tests !== null && result.tests.ok
