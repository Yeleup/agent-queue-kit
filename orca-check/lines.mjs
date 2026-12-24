// The eight lines of the trial (orca-check/probe.mjs), as the approved picture of task #151 names them, and what the
// trial prints. A line is judged by a fact — a file, a process, a label of the task, an answer of the plugin —, never by
// the text of a screen: Claude Code draws over what was there before it.

/** The lines in their order: the title the trial prints, and the fact it is judged by. */
export const LINES = [
  { title: 'Плагин работает', fact: 'ответ плагина' },
  { title: 'Подготовка рабочего места прошла', fact: 'файл, который оставила подготовка' },
  { title: 'Агент один, модель из настроек', fact: 'процесс агента' },
  { title: 'Правило очереди получено', fact: 'ответ queue.rule' },
  { title: 'Вопрос дошёл до «Ждёт тебя», ответ — до агента', fact: 'метка задачи и файл с ответом' },
  { title: 'После обрыва связи продолжил сам', fact: 'тот же разговор, агент один' },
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
