// `orca plugin test`: the questions of an ordinary day, `queue.questions` (task #161, plugin/review.ts). While the owner
// looks at the picture of a task, the plugin starts Claude through Orca with a clean context on the owner's request and
// the draft alone, and gives its report — at most 2 questions — the moment its last line «QUESTIONS: <number>» is there;
// the tab is closed after the answer, once the turn is over. Claude not started: the reviewer of the project's settings
// asks by the same task; all of it within 5 minutes. Orca is a mock host (plugin/fixtures/reviewer.ts); the times of the
// 5 minutes run on the mock clock of node:test. The same on Linux, macOS and Windows.
import { mock } from 'node:test'
import { assert, hostError, mockHost, mountWorker, test } from 'orca/testing'
import { readFile, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { basename, dirname, join } from 'node:path'
import * as worker from './worker.ts'
import { McpClient, until, type Project as TempProject } from './fixtures/world.ts'
import { exists, orcaWith, promptFileOf, reportOf, world, type Launch } from './fixtures/reviewer.ts'
import { quiet } from './fixtures/github.ts'
import { readProject, type Project } from './projectdir.ts'
import { Launches } from './launch.ts'
import { CLOSED_KEY, DAY_TASK, Reviews, SWEEP, questionsOf, questionsPrompt, timing, type ClosedReview, type QuestionsInput } from './review.ts'
import { queueTools } from './tools.ts'

worker.deps.sys = quiet
worker.options.port = 0

/** The times of the real Orca, for the tests of the 5 minutes; the others run with short ones. */
const REAL = { ...timing }
const SHORT = { ...timing, pollMs: 50, askPollMs: 20, graceMs: 150, startMs: 200, idleMs: 400, settleMs: 10 }
Object.assign(timing, SHORT)

const REQUEST = '> Пусть в каталоге будет видно, сколько товара осталось\n\nРешение: остаток — под ценой.'
const DRAFT = 'Раздел картины: «Остаток в каталоге»\n\n## Не делаем\n\n- Товары, которых нет.\n\n## Готово, когда\n\n- Под ценой товара видно, сколько его осталось.\n'
const TWO = 'Разбор\n- товар закончился → в каталоге он без подписи → часто\n\nВопросы\n1. Товар закончился, а покупатель узнаёт об этом только в корзине. Как быть? Писать «Нет в наличии». меняет картину: да.\n2. Остаток виден, а срока поставки нет. Как быть? Записать в задачу. меняет картину: нет.\n\nQUESTIONS: 2'

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms))
const input = (w: { project: Project; p: TempProject }, extra: Partial<QuestionsInput> = {}): QuestionsInput => ({ project: w.project, dir: w.p.dir, request: REQUEST, draft: DRAFT, ...extra })
const dirOf = (launch: Launch) => dirname(promptFileOf(launch.prompt!))
type Calls = { method: string; params: any }[]
const launchesOf = (calls: Calls): Launch[] => calls.filter((c) => c.method === 'agent.launch').map((c) => c.params)
const closesOf = (calls: Calls): string[] => calls.filter((c) => c.method === 'terminal.close').map((c) => c.params.terminalId)

/** The project of `world` with the reviewer «Сверяет задачу с картиной» of its settings. */
async function reviewedBy(review: { agent: string; model: string | null; effort: string | null }) {
  const w = await world()
  const file = join(w.p.main, '.agent-queue', 'config.json')
  const config = JSON.parse(await readFile(file, 'utf8'))
  config.plugin = { ...config.plugin, review }
  await writeFile(file, JSON.stringify(config))
  return { ...w, project: (await readProject(w.p.main))! }
}

test('the task of the one who asks: the text the trial proved, word for word; the request and the draft, its report file and last line; the questions asked before — only when there are some; no rules of entry sessions, no picture', () => {
  const report = join(tmpdir(), 'agent-queue-day-x', 'report.md')
  const prompt = questionsPrompt({ report, request: REQUEST, draft: DRAFT })
  // The text of the trial of 30.12.2026, as task #161 gives it: its meaning and limits stay.
  assert.ok(prompt.startsWith(DAY_TASK))
  for (const line of [
    'You are a reviewer with a clean context. The owner of a product is looking at the picture of a task right now and will approve it in a few minutes. Below are the owner\'s request and decisions and the text of what will be done (in Russian). Nothing has been built yet. Read nothing else: no repositories, no issues, no files, no memory, no web; run no commands. Answer from this text only.',
    'Find out how an ordinary day with this change will go for the people who use it: the owner, their staff, their customers, visitors of the site. The owner learns today only from the finished product that something ordinary goes differently than they thought, and then asks «а почему так?» with a new task. You find it now.',
    '«Разбор», one short line for each of these, none skipped:',
    '- every line of «Не делаем», every exclusion, condition, limit and «as before» in the text: what is left out → what a person will see tomorrow because of it → how often with ordinary data: почти всегда, часто or изредка;',
    '- the path of the person from where they really start to the end, the second time and the next day: every place where the change stops short of what the owner asked for.',
    '«Вопросы», at most 2, the most important first. Take from «Разбор» only what happens «почти всегда» or «часто» and will bring the owner back with «а почему так?»; one cause is one question. That a decision is the owner\'s own, or stands in «Не делаем», is no reason to leave it out: ask when its consequence is not named there in plain words. When nothing qualifies, write «Вопросов нет».',
    'Each question: one or two short Russian sentences without technical words — what the person will see, then the question; then your suggested answer in a few words; then «меняет картину: да» or «меняет картину: нет»; then the line of the text it comes from, or «текст молчит».',
    'No rare failures, server errors, length limits, code, tests, look or taste, no new functions beside the owner\'s request.'
  ]) assert.ok(DAY_TASK.split('\n').includes(line), line)
  // Added to it: the file of the report, its last line, and that the rules of entry sessions are not for it.
  for (const part of [report, 'The last line of the report is exactly', 'QUESTIONS: <number>', 'CLAUDE.md and AGENTS.md for entry sessions', 'do not enqueue anything']) assert.ok(prompt.includes(part), part)
  assert.ok(prompt.includes(`===== BEGIN THE OWNER'S REQUEST AND DECISIONS (verbatim) =====\n${REQUEST}\n`))
  assert.ok(prompt.includes(`===== BEGIN THE TEXT OF WHAT WILL BE DONE =====\n${DRAFT}`))
  assert.ok(!prompt.includes('ALREADY ASKED'), 'nothing asked before, no such section')
  assert.ok(!prompt.includes('index.html'), 'the picture is not given')
  const again = questionsPrompt({ report, request: REQUEST, draft: DRAFT, asked: 'Закончившийся товар — «Писать «Нет в наличии»»' })
  assert.match(again, /ALREADY ASKED[^\n]*do not repeat them/)
  assert.match(again, /===== BEGIN ALREADY ASKED =====\nЗакончившийся товар — «Писать «Нет в наличии»»\n/)
})

test('the last line of the report: «QUESTIONS: <number>» as the last line that is not blank, nothing else', () => {
  assert.equal(questionsOf('Вопросов нет\n\nQUESTIONS: 0\n\n'), 0)
  assert.equal(questionsOf('1. …\r\nQUESTIONS: 2\r\n'), 2)
  for (const text of ['', 'QUESTIONS: 2\nи ещё строка', 'QUESTIONS:', 'QUESTIONS: два', '**QUESTIONS: 1**']) assert.equal(questionsOf(text), null, text)
})

test('Claude asks, by default settings, though the reviewer of the project is Codex: started in the project\'s workspace on the request and the draft alone; the answer comes while it still works, the tab is closed and the files removed only after its turn', async () => {
  const w = await reviewedBy({ agent: 'codex', model: 'gpt-9', effort: 'high' })
  const launches = new Launches()
  let reviews: Reviews
  let task = ''
  let hooked: unknown = 'not run'
  const mock = orcaWith({
    workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
    codex: async (launch, terminalId) => {
      task = await readFile(promptFileOf(launch.prompt!), 'utf8')
      hooked = launches.apply({ agent: launch.agent, workspaceId: `repo-1::${w.p.main}`, command: 'claude' })
      setTimeout(async () => {
        reviews.status(terminalId, 'working', { sessionId: 'session-day-1' })
        await writeFile(reportOf(launch.prompt!), `${TWO}\n`)
      }, 10)
    }
  })
  reviews = new Reviews(mock.orca, launches)
  const progress: string[] = []
  try {
    const outcome = await reviews.questions(input(w), new AbortController().signal, (m) => progress.push(m))
    assert.deepEqual(outcome, { who: 'Claude', asked: 2, report: TWO })
    const [launch] = launchesOf(mock.calls)
    assert.equal(launch.agent, 'claude')
    assert.equal(launch.workspaceId, 'ws-main')
    assert.equal(hooked, null, 'the model and effort of Codex are not Claude\'s: it runs with its own')
    assert.ok(task.includes(REQUEST) && task.includes(DRAFT))
    assert.equal(await exists(join(dirOf(launch), 'picture')), false, 'no copy of the picture')
    assert.ok(progress.some((m) => m.startsWith('Claude проходит обычный день')), JSON.stringify(progress))
    // Answered already; its turn goes on: the tab stays until it is over.
    await sleep(4 * timing.pollMs)
    assert.deepEqual(closesOf(mock.calls), [], 'never closed in the middle of its turn')
    reviews.status('term-1', 'done')
    await until(() => closesOf(mock.calls).length === 1)
    assert.deepEqual(closesOf(mock.calls), ['term-1'])
    for (let i = 0; i < 100 && (await exists(dirOf(launch))); i++) await sleep(10)
    assert.equal(await exists(dirOf(launch)), false, 'the files are removed')
    // Kept as a review is: a tab Orca brings back is closed by the sweep (#124).
    const kept = mock.storage.get(CLOSED_KEY) as ClosedReview[]
    assert.deepEqual(kept.map((c) => [c.workspaceId, c.marker, c.sessionId]), [['ws-main', basename(dirOf(launch)), 'session-day-1']])
  } finally {
    await w.remove()
  }
})

test('a turn that never ends: the answer is out, the tab is closed after timing.idleMs all the same; a tab Orca brings back is closed in the workspace open in its window, also after a restart of the plugin before the close', async () => {
  const w = await world()
  const storage = new Map<string, unknown>()
  const tabs = [{ id: 'term-back', title: '' }]
  let marker = ''
  const mock = orcaWith({
    workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
    storage,
    codex: async (launch) => {
      marker = basename(dirOf(launch))
      tabs[0].title = `Read the file /tmp/${marker}/... | example-shop`
      await writeFile(reportOf(launch.prompt!), 'Вопросов нет\nQUESTIONS: 0\n')
    },
    agents: () => [{ terminalId: 'term-1', state: 'working' }],
    context: () => ({ workspaceId: 'ws-main', branch: 'main', displayName: 'example-shop', terminals: tabs.map((t) => ({ ...t })) }),
    close: (id) => void tabs.splice(0, tabs.length, ...tabs.filter((t) => t.id !== id))
  })
  const settleMs = SWEEP.settleMs
  SWEEP.settleMs = 0
  try {
    const answered = Date.now()
    assert.equal((await new Reviews(mock.orca).questions(input(w), new AbortController().signal)).asked, 0)
    // The plugin restarted now, before it closed the tab: the one started after it knows the tab.
    await until(() => (storage.get(CLOSED_KEY) as ClosedReview[] | undefined)?.length === 1)
    assert.deepEqual(closesOf(mock.calls), [])
    const restarted = new Reviews(mock.orca)
    await restarted.sweep()
    await restarted.sweep()
    assert.deepEqual(closesOf(mock.calls), ['term-back'])
    await until(() => closesOf(mock.calls).includes('term-1'))
    assert.ok(Date.now() - answered >= timing.idleMs)
    await until(() => mock.logs.some((l) => /did not end its turn within/.test(l)))
    assert.equal((storage.get(CLOSED_KEY) as ClosedReview[]).filter((c) => c.marker === marker).length, 1, 'kept once')
    for (let i = 0; i < 100 && (await exists(dirOf(launchesOf(mock.calls)[0]))); i++) await sleep(10)
  } finally {
    SWEEP.settleMs = settleMs
    await w.remove()
  }
})

test('the reviewer of the project is Claude: it asks with that model and effort; not started, no one else asks', async () => {
  const w = await reviewedBy({ agent: 'claude', model: 'claude-sonnet-5-5', effort: 'high' })
  const launches = new Launches()
  let command: string | null = null
  let refuse = false
  const mock = orcaWith({
    workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
    agents: () => [],
    codex: async (launch) => {
      if (refuse) throw hostError('action_failed', 'unknown agent claude')
      const change = launches.apply({ agent: launch.agent, workspaceId: `repo-1::${w.p.main}`, command: 'claude --dangerously-skip-permissions' })
      command = change !== null && 'command' in change ? change.command : null
      await writeFile(reportOf(launch.prompt!), `${TWO}\n`)
    }
  })
  const reviews = new Reviews(mock.orca, launches)
  try {
    assert.equal((await reviews.questions(input(w), new AbortController().signal)).asked, 2)
    assert.equal(command, 'claude --model claude-sonnet-5-5 --effort high --dangerously-skip-permissions')
    await until(() => closesOf(mock.calls).length === 1)
    refuse = true
    const refused = await reviews.questions(input(w), new AbortController().signal)
    assert.equal(refused.asked, null)
    assert.equal(refused.who, 'Claude')
    assert.match(refused.reason!, /^Claude не запустился в Orca \(установлен ли он в Orca\?\): .*unknown agent claude$/)
    assert.deepEqual(launchesOf(mock.calls).map((l) => l.agent), ['claude', 'claude'])
    assert.equal(await exists(dirOf(launchesOf(mock.calls)[1])), false, 'refused: no files left')
  } finally {
    await w.remove()
  }
})

test('Claude not started — Orca refuses it, or its terminal says «command not found» —: the reviewer of the settings asks by the same task, with its own model; the empty tab of Claude is closed with its files', async () => {
  const w = await reviewedBy({ agent: 'codex', model: 'gpt-9', effort: 'high' })
  try {
    for (const missing of [false, true]) {
      const launches = new Launches()
      let command: string | null = null
      const tasks: string[] = []
      const mock = orcaWith({
        workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
        agents: () => [],
        lines: () => ['$ claude', 'bash: claude: command not found', '$'],
        codex: async (launch) => {
          tasks.push((await readFile(promptFileOf(launch.prompt!), 'utf8')).replaceAll(dirOf(launch), '<dir>'))
          if (launch.agent === 'claude') {
            if (!missing) throw hostError('action_failed', 'unknown agent claude')
            return
          }
          const change = launches.apply({ agent: launch.agent, workspaceId: `repo-1::${w.p.main}`, command: 'codex' })
          command = change !== null && 'command' in change ? change.command : null
          await writeFile(reportOf(launch.prompt!), `${TWO}\n`)
        }
      })
      const outcome = await new Reviews(mock.orca, launches).questions(input(w), new AbortController().signal)
      assert.deepEqual(outcome, { who: 'Codex', asked: 2, report: TWO })
      assert.deepEqual(launchesOf(mock.calls).map((l) => l.agent), ['claude', 'codex'])
      assert.equal(tasks[0], tasks[1], 'the same task')
      assert.equal(command, 'codex -m gpt-9 -c model_reasoning_effort=high')
      const tabs = missing ? ['term-1', 'term-2'] : ['term-2']
      await until(() => closesOf(mock.calls).length === tabs.length)
      assert.deepEqual([...closesOf(mock.calls)].sort(), tabs)
      for (const launch of launchesOf(mock.calls)) {
        for (let i = 0; i < 100 && (await exists(dirOf(launch))); i++) await sleep(10)
        assert.equal(await exists(dirOf(launch)), false)
      }
    }
  } finally {
    await w.remove()
  }
})

test('«не спросил» with the reason, the tab and the files left, nothing kept to close: neither starts, no report, a report without its last line, the limit, a cancel; no workspace of the project', async () => {
  const w = await world()
  try {
    const run = async (agent: (reviews: Reviews, launch: Launch, terminalId: string) => void | Promise<void>, signal = new AbortController().signal, lines?: () => string[]) => {
      let reviews: Reviews
      const mock = orcaWith({ workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }], lines, codex: (l, t) => agent(reviews, l, t) })
      reviews = new Reviews(mock.orca)
      const outcome = await reviews.questions(input(w), signal)
      assert.equal(outcome.asked, null)
      await sleep(3 * timing.settleMs)
      assert.deepEqual(closesOf(mock.calls), [])
      assert.equal(mock.storage.has(CLOSED_KEY), false)
      const dirs = launchesOf(mock.calls).map(dirOf)
      const left = await Promise.all(dirs.map(exists))
      for (const dir of dirs) await rm(dir, { recursive: true, force: true })
      return { ...outcome, left }
    }
    const ends = (reviews: Reviews, terminalId: string) =>
      setTimeout(() => {
        reviews.status(terminalId, 'working')
        reviews.status(terminalId, 'done')
      }, 10)
    const LEFT = 'терминал Claude в рабочем месте «example-shop» и его файлы \\(.+\\) оставлены'

    const none = await run((reviews, _l, t) => void ends(reviews, t))
    assert.match(none.reason!, new RegExp(`^Claude закончил, но не записал отчёт; ${LEFT}$`))
    assert.deepEqual(none.left, [true])

    const noLine = await run(async (reviews, l, t) => {
      await writeFile(reportOf(l.prompt!), 'Вопросов нет.\n')
      ends(reviews, t)
    })
    assert.equal(noLine.report, 'Вопросов нет.')
    assert.match(noLine.reason!, new RegExp(`^последняя строка отчёта Claude — не «QUESTIONS: <число>»; ${LEFT}$`))

    const questionsMs = timing.questionsMs
    timing.questionsMs = 300
    const limit = await run((reviews, _l, t) => void setTimeout(() => reviews.status(t, 'waiting'), 10))
    timing.questionsMs = questionsMs
    assert.match(limit.reason!, /^Claude не закончил за 0 мин: он ждал человека в своём терминале;/)

    const controller = new AbortController()
    const cancelled = await run(() => void setTimeout(() => controller.abort(), 30), controller.signal)
    assert.match(cancelled.reason!, new RegExp(`^вопросы прервали; ${LEFT}$`))

    // Neither starts: Claude's command is not there, and Orca refuses Codex.
    const neither = await run((_r, l) => {
      if (l.agent === 'codex') throw hostError('action_failed', 'unknown agent codex')
    }, undefined, () => ['zsh: command not found: claude'])
    assert.equal(neither.who, 'Codex')
    assert.match(neither.reason!, new RegExp(`^Codex не запустился в Orca \\(установлен ли он в Orca\\?\\): .*unknown agent codex; до него Claude не запустился: команды агента нет на этом компьютере .*; ${LEFT}$`))
    assert.deepEqual(neither.left, [true, false])

    const elsewhere = orcaWith({ workspaces: [{ id: 'ws-other', name: 'other', path: join(tmpdir(), 'another-project') }] })
    const nowhere = await new Reviews(elsewhere.orca).questions(input(w), new AbortController().signal)
    assert.match(nowhere.reason!, /^в Orca нет рабочего места проекта /)
    assert.deepEqual(launchesOf(elsewhere.calls), [])
  } finally {
    await w.remove()
  }
})

/** The mock clock of node:test over the times of the real Orca; real files get real time between two steps. */
function clock() {
  const real = setTimeout
  const pause = (ms: number) => new Promise<void>((resolve) => void real(resolve, ms))
  Object.assign(timing, REAL)
  mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'] })
  const started = Date.now()
  return {
    seconds: () => (Date.now() - started) / 1000,
    /** Goes on to that second, in steps of `step` seconds. */
    async to(second: number, step = 1) {
      while ((Date.now() - started) / 1000 < second) {
        mock.timers.tick(Math.min(step * 1000, second * 1000 - (Date.now() - started)))
        await pause(5)
      }
    },
    /** Waits, the clock standing, until it holds. */
    async still(holds: () => boolean) {
      for (let i = 0; i < 400 && !holds(); i++) await pause(5)
      assert.ok(holds(), 'it holds with the clock standing')
    },
    stop() {
      mock.timers.reset()
      Object.assign(timing, SHORT)
    }
  }
}

test('5 minutes: a report ready at the 295th second — queue.questions gives the questions by the 300th; the tab is closed after the end of the turn', async () => {
  const w = await world()
  const c = clock()
  let reviews: Reviews
  const orca = orcaWith({ workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }], agents: () => [{ terminalId: 'term-1', state: 'working' }] })
  reviews = new Reviews(orca.orca)
  try {
    const tool = queueTools(reviews).find((t) => t.name === 'queue.questions')!
    let answer: { text: string; isError?: boolean } | null = null
    let at = 0
    void tool.call({ project: w.p.dir, request: REQUEST, draft: DRAFT }, { signal: new AbortController().signal, progress: () => undefined }).then((a) => {
      answer = a
      at = c.seconds()
    })
    await c.still(() => launchesOf(orca.calls).length === 1)
    await c.to(5)
    reviews.status('term-1', 'working')
    await c.to(295, 10)
    assert.equal(answer, null)
    // No event tells of the report: Claude goes on with its turn.
    await writeFile(reportOf(launchesOf(orca.calls)[0].prompt!), `${TWO}\n`)
    await c.to(299)
    await c.still(() => answer !== null)
    assert.ok(at <= 300, `answered at the ${at}th second`)
    assert.equal(answer!.isError ?? false, false)
    assert.equal(answer!.text, `Claude прошёл обычный день: вопросов 2\n\n${TWO}`)
    assert.deepEqual(closesOf(orca.calls), [], 'the turn goes on: the tab is there')
    await c.to(320)
    assert.deepEqual(closesOf(orca.calls), [])
    reviews.status('term-1', 'done')
    await c.to(325)
    await c.still(() => closesOf(orca.calls).length === 1)
    assert.deepEqual(closesOf(orca.calls), ['term-1'])
  } finally {
    c.stop()
    await w.remove()
  }
})

test('5 minutes for all of it: Claude found missing late, the reviewer of the settings gets only what is left; a report at the very end is still read; a launch Orca never answers ends at the 300th second too', async () => {
  const w = await world()
  const run = async (agent: (launch: Launch, terminalId: string, c: ReturnType<typeof clock>) => void | Promise<void>, drive: (c: ReturnType<typeof clock>, launches: () => Launch[], over: () => boolean) => Promise<void>) => {
    const c = clock()
    try {
      const orca = orcaWith({ workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }], agents: () => [], lines: (id) => (id === 'term-1' ? ['bash: claude: command not found'] : ['codex']), codex: (l, t) => agent(l, t, c) })
      let end: { at: number; outcome: Awaited<ReturnType<Reviews['questions']>> } | null = null
      void new Reviews(orca.orca).questions(input(w), new AbortController().signal).then((outcome) => (end = { at: c.seconds(), outcome }))
      await c.still(() => launchesOf(orca.calls).length === 1)
      await drive(c, () => launchesOf(orca.calls), () => end !== null)
      await c.still(() => end !== null)
      const done = end! as { at: number; outcome: Awaited<ReturnType<Reviews['questions']>> }
      await c.to(done.at + 70, 10)
      for (const launch of launchesOf(orca.calls)) await rm(dirOf(launch), { recursive: true, force: true })
      return { ...done, agents: launchesOf(orca.calls).map((l) => l.agent) }
    } finally {
      c.stop()
    }
  }
  try {
    // Claude's launch is answered after 200 s, its terminal has no command; Codex starts after 230 s and never ends.
    const slow = (seconds: number) => new Promise<void>((resolve) => void setTimeout(resolve, seconds * 1000))
    const late = await run(
      (launch) => (launch.agent === 'claude' ? slow(200) : undefined),
      async (c, launches) => {
        await c.to(240, 10)
        assert.deepEqual(launches().map((l) => l.agent), ['claude', 'codex'])
        await c.to(301, 10)
      }
    )
    assert.deepEqual(late.agents, ['claude', 'codex'])
    assert.ok(late.at >= 299 && late.at <= 301, `ended at the ${late.at}th second`)
    assert.equal(late.outcome.asked, null)
    assert.equal(late.outcome.who, 'Codex')
    assert.match(late.outcome.reason!, /^Codex не закончил за 5 мин;/)

    // The same, but Codex has its report at the last moment, between two looks at the file.
    const last = await run(
      (launch) => (launch.agent === 'claude' ? slow(200) : undefined),
      async (c, launches) => {
        // No look at the file after the 290th second but the one at the limit.
        timing.askPollMs = 60_000
        await c.to(299, 10)
        await writeFile(reportOf(launches()[1].prompt!), 'Вопросов нет\nQUESTIONS: 0\n')
        await c.to(300)
      }
    )
    assert.ok(last.at <= 300, `answered at the ${last.at}th second`)
    assert.deepEqual([last.outcome.who, last.outcome.asked], ['Codex', 0])

    // Orca never answers the launch of Claude.
    const never = await run(
      () => new Promise<void>(() => undefined),
      (c) => c.to(301, 10)
    )
    assert.deepEqual(never.agents, ['claude'])
    assert.ok(never.at >= 299 && never.at <= 301, `ended at the ${never.at}th second`)
    assert.match(never.outcome.reason!, /^Orca не запустила Claude за 5 мин/)
  } finally {
    await w.remove()
  }
})

test('queue.questions through the MCP server of the worker: the first line and the report; no questions; more than 2 — the first two for the window; «не спросил» is an answer, not an error; without a request or a draft — refused', async () => {
  const w = await world()
  let report = `${TWO}\n`
  let refuse = false
  let n = 0
  const host = mockHost({
    results: {
      'workspace.list': () => ({ workspaces: [{ id: 'ws-main', kind: 'folder', name: 'example-shop', path: w.p.main, branch: 'main', hostId: 'local' }], truncated: false }),
      'agent.launch': async (params: Launch) => {
        if (refuse) throw hostError('action_failed', `unknown agent ${params.agent}`)
        await writeFile(reportOf(params.prompt!), report)
        return { terminalId: `day-term-${++n}` }
      },
      'agents.list': () => ({ agents: [] }),
      'terminal.close': () => ({ closed: true })
    }
  })
  const running = await mountWorker(worker, { host })
  try {
    const client = new McpClient(worker.running.server!.url)
    await client.initialize()
    const ask = (extra: Record<string, unknown> = {}) => client.call('queue.questions', { project: w.p.dir, request: REQUEST, draft: DRAFT, ...extra })
    assert.deepEqual(await ask(), { text: `Claude прошёл обычный день: вопросов 2\n\n${TWO}`, isError: false })
    await until(() => host.callsOf('terminal.close').length === 1)
    assert.deepEqual(host.callsOf('terminal.close'), [{ terminalId: 'day-term-1' }])
    report = 'Разбор\n- …\n\nВопросов нет\nQUESTIONS: 0\n'
    assert.equal((await ask({ asked: 'Закончившийся товар — «Писать «Нет в наличии»»' })).text.split('\n')[0], 'Claude прошёл обычный день: вопросов нет')
    report = '1. …\n2. …\n3. …\nQUESTIONS: 3\n'
    assert.equal((await ask()).text.split('\n')[0], 'Claude прошёл обычный день: вопросов 3 (в окно — первые два)')
    refuse = true
    const refused = await ask()
    assert.equal(refused.isError, false)
    assert.match(refused.text, /^Codex не спросил: Codex не запустился в Orca \(установлен ли он в Orca\?\): .*unknown agent codex; до него Claude не запустился в Orca .*unknown agent claude$/)
    for (const args of [{ request: ' ' }, { draft: '' }]) {
      const usage = await ask(args)
      assert.equal(usage.isError, true)
      assert.match(usage.text, /нужен текст/)
    }
    await until(() => host.callsOf('terminal.close').length === 3)
    const { tools } = await client.rpc('tools/list')
    const tool = tools.find((t: { name: string }) => t.name === 'queue.questions')
    assert.deepEqual(tool.inputSchema.required, ['project', 'request', 'draft'])
    assert.deepEqual(Object.keys(tool.inputSchema.properties), ['project', 'request', 'draft', 'asked'])
    for (const part of ['clean context', 'at most 2 questions', 'within 5 minutes', '«Картина: утверждаю?»', '«<кто> не спросил: <причина>»']) assert.ok(tool.description.includes(part), part)
    assert.deepEqual(running.refusals, [])
  } finally {
    await running.deactivate()
    await w.remove()
  }
})
