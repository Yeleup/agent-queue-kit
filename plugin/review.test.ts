// `orca plugin test`: the review of a task's text against its approved picture (plugin/review.ts) — the plugin starts
// Codex through Orca (agent.launch) in the project's workspace with a clean context, on a copy of the picture's local
// directory, waits for the end of its turn (agent.status.changed, and the report file itself), reads its report and
// gives the verdict approve or changes, or «не проверил» with the reason. Orca is a mock host here; «Codex» is the
// mock's answer to agent.launch, which writes the report where the prompt says. The reviewer of the project's settings
// (task #104, `plugin.review`): another agent with its model and effort, which the hook agent.launch.before puts into
// its command; the answers name it; one not installed is «не проверял» with the reason. The reviewer's task (#120): three
// questions in order, findings of two kinds, at most 5, no new screens. The same on Linux, macOS and Windows
// (`orca plugin test` in GitHub Actions, .github/workflows/plugin.yml).
import { assert, hostError, mockHost, mountWorker, test } from 'orca/testing'
import type { OrcaWorkerApi } from 'orca/worker'
import { mkdir, mkdtemp, readFile, rm, stat, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import * as worker from './worker.ts'
import { McpClient, project, until, type Project as TempProject } from './fixtures/world.ts'
import { readProject, type Project } from './projectdir.ts'
import { Launches } from './launch.ts'
import { Reviews, reviewPrompt, timing, type ReviewInput } from './review.ts'
import { QueueError } from './run.ts'
import { quiet } from './fixtures/github.ts'

// The worker also reads the queues of the connected projects for its panel in the background (plugin/queue.ts): never
// with the real gh here (plugin/worker.test.ts tests that reading).
worker.deps.sys = quiet

worker.options.port = 0
timing.pollMs = 50
timing.graceMs = 150
timing.startMs = 200
timing.idleMs = 400
timing.settleMs = 10

const DRAFT = 'Раздел картины: «Задача 1 · Выгрузка заказов»\n\n## Готово, когда\n\n- Есть кнопка «Скачать CSV».\n'
const REQUEST = '> Сделай выгрузку заказов в CSV\n\nРешение: только за выбранный период.'
const PAGE = '<!doctype html><title>Картина</title><h2>Задача 1 · Выгрузка заказов</h2>'

type Launch = { workspaceId: string; agent: string; prompt?: string }

/** The report file and the prompt file a launch names. */
const reportOf = (prompt: string) => /Write your report into (.+)\.$/.exec(prompt)![1]
const promptFileOf = (prompt: string) => /^Read the file (.+?) and do the review/.exec(prompt)![1]
const exists = (path: string) => stat(path).then(() => true, () => false)

/** A mock Orca for Reviews: its workspaces, a launch that does `codex`, the agents it lists (`agents`; without it
 *  agents.list is an unknown method), and every call. */
function orcaWith(options: {
  workspaces: { id: string; name: string; path: string; hostId?: string | null }[]
  codex?: (launch: Launch, terminalId: string) => void | Promise<void>
  agents?: (workspaceId: string) => { terminalId: string; state: 'working' | 'blocked' | 'waiting' | 'done' }[]
}) {
  const calls: { method: string; params: any }[] = []
  const logs: string[] = []
  let terminals = 0
  const orca = {
    log: (line: string) => logs.push(line),
    host: {
      call: async (method: string, params: any) => {
        calls.push({ method, params })
        if (method === 'workspace.list') {
          return { workspaces: options.workspaces.map((w) => ({ kind: 'worktree', branch: 'main', hostId: 'local', ...w })), truncated: false }
        }
        if (method === 'agent.launch') {
          const terminalId = `term-${++terminals}`
          await options.codex?.(params, terminalId)
          return { terminalId }
        }
        if (method === 'terminal.close') return { closed: true }
        if (method === 'agents.list' && options.agents) {
          return { agents: options.agents(params.workspaceId).map((a) => ({ ...a, title: null, agent: 'codex', stateStartedAt: 0 })) }
        }
        throw hostError('unknown_method', method)
      }
    }
  }
  return { orca: orca as unknown as OrcaWorkerApi, calls, logs }
}

async function world(): Promise<{ p: TempProject; project: Project; pages: string; remove: () => Promise<void> }> {
  const p = await project()
  const pages = await mkdtemp(join(tmpdir(), 'agent-queue-picture-'))
  await writeFile(join(pages, 'index.html'), PAGE)
  return {
    p,
    project: (await readProject(p.main))!,
    pages,
    remove: async () => {
      await p.remove()
      await rm(pages, { recursive: true, force: true })
    }
  }
}

const input = (w: { project: Project; pages: string; p: TempProject }, extra: Partial<ReviewInput> = {}): ReviewInput => ({
  project: w.project,
  dir: w.p.dir,
  draft: DRAFT,
  request: REQUEST,
  pages: w.pages,
  timeoutMs: 5000,
  ...extra
})

test('approve: Codex is launched in the project\'s workspace on a copy of the picture, its report read at the end of its turn; its terminal closed, the files removed', async () => {
  const w = await world()
  let reviews: Reviews
  let prompt = ''
  let promptText = ''
  let copied = ''
  const { orca, calls } = orcaWith({
    workspaces: [
      { id: 'ws-task', name: 'agent-issue-4', path: `${w.p.main}-worktrees/agent-issue-4` },
      { id: 'ws-main', name: 'example-shop', path: w.p.main }
    ],
    codex: async (launch, terminalId) => {
      prompt = launch.prompt!
      promptText = await readFile(promptFileOf(prompt), 'utf8')
      copied = await readFile(join(promptFileOf(prompt), '..', 'picture', 'index.html'), 'utf8')
      setTimeout(async () => {
        reviews.status(terminalId, 'working')
        await writeFile(reportOf(prompt), 'Раздел совпадает с картиной.\nVERDICT: approve\n')
        reviews.status(terminalId, 'done')
      }, 30)
    }
  })
  reviews = new Reviews(orca)
  const progress: string[] = []
  try {
    const outcome = await reviews.review(input(w), new AbortController().signal, (m) => progress.push(m))
    assert.deepEqual(outcome, { verdict: 'approve', report: 'Раздел совпадает с картиной.\nVERDICT: approve', reviewer: 'Codex' })
    const launch = calls.find((c) => c.method === 'agent.launch')!.params
    assert.equal(launch.workspaceId, 'ws-main')
    assert.equal(launch.agent, 'codex')
    assert.equal(copied, PAGE)
    for (const part of [DRAFT, REQUEST, 'Задача 1 · Выгрузка заказов', 'VERDICT: approve', 'VERDICT: changes', 'index.html', 'Answer three questions, in this order:', '«меняет вид»', '«не меняет вид»']) {
      assert.ok(promptText.includes(part), `the prompt holds ${part}`)
    }
    assert.deepEqual(calls.filter((c) => c.method === 'terminal.close').map((c) => c.params), [{ terminalId: 'term-1' }])
    assert.equal(await exists(promptFileOf(prompt)), false)
    assert.ok(progress.some((m) => m.includes('example-shop')))
  } finally {
    await w.remove()
  }
})

test('changes: the report ending with «VERDICT: changes»; a second round gives Codex the previous report, the answers and what changed', async () => {
  const w = await world()
  let reviews: Reviews
  let promptText = ''
  const { orca } = orcaWith({
    workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
    codex: async (launch, terminalId) => {
      promptText = await readFile(promptFileOf(launch.prompt!), 'utf8')
      await writeFile(reportOf(launch.prompt!), '1. В тексте нет пункта про период.\nVERDICT: changes\n')
      setTimeout(() => {
        reviews.status(terminalId, 'working')
        reviews.status(terminalId, 'done')
      }, 10)
    }
  })
  reviews = new Reviews(orca)
  try {
    const outcome = await reviews.review(
      input(w, { previous: 'PREVIOUS REPORT TEXT', answers: 'ANSWER: fixed', changed: 'CHANGED: the second point' }),
      new AbortController().signal
    )
    assert.equal(outcome.verdict, 'changes')
    assert.match(outcome.report, /нет пункта про период/)
    for (const part of ['PREVIOUS REPORT TEXT', 'ANSWER: fixed', 'CHANGED: the second point']) assert.ok(promptText.includes(part), part)
  } finally {
    await w.remove()
  }
})

test('the reviewer\'s task (#120): three questions in order — the picture, other data with the numbers of the code, the product —; no new screens, functions or scenarios; at most 5 findings, each with its kind beside its severity; numbers and lengths, never data of the code', () => {
  const dir = join(tmpdir(), 'agent-queue-review-prompt')
  const prompt = reviewPrompt({ copy: join(dir, 'picture'), report: join(dir, 'report.md'), draft: DRAFT, request: REQUEST })
  const has = (part: string) => assert.ok(prompt.includes(part), `the reviewer's task holds ${part}`)
  // The three questions, in this order, before the forbidden and the report.
  const questions = [
    'Answer three questions, in this order:',
    '1. Will the agent of the task do what the picture shows?',
    '2. Will the screens the picture shows hold other data?',
    '3. Will the change fit into the product?',
    'Never ask for a new screen, function or scenario',
    'At most 5 findings, the important ones first.',
    'VERDICT: approve'
  ]
  const at = questions.map((q) => prompt.indexOf(q))
  assert.ok(at.every((i) => i >= 0), `every part is there: ${JSON.stringify(at)}`)
  assert.deepEqual([...at].sort((a, b) => a - b), at, 'the questions in order, then what is never asked, then the report')
  // 1: the draft against the picture's section, as before; points beyond it only from findings «не меняет вид».
  for (const part of [
    '«Не делаем» and the «Готово, когда» points both ways — every point of the section in the draft, and no point in the draft that the section does not have',
    'except the points that findings «не меняет вид» (below) of THE PREVIOUS REPORT asked for, in a second round: check each of them against that report; they may stand beyond the picture as long as they change neither what the picture shows nor the scope of the task',
    "contradictions with the owner's request and decisions",
    'discrepancies with the code and documentation of this repository',
    'points no one could check'
  ]) has(part)
  // 2: other data of the shown screens, with the numbers of the code or a named assumption.
  for (const part of ['Many items and few', 'the longest names and texts', 'the phone width 390', 'the numbers from the code of the project: its seed data, migrations, validations of fields, limits, page sizes', 'where the code has none, with an assumption, named in the finding']) has(part)
  // 3: the product.
  for (const part of ['The neighbouring pages', 'the components the project already has', 'its current behaviour']) has(part)
  // Still forbidden: new screens, functions and scenarios, look and taste, failures the task is not about; other data of
  // the shown screens no longer are.
  for (const part of [
    'Never ask for a new screen, function or scenario, and look and taste are no finding.',
    'Server errors, a shift of time and other failures only when the task is about them.',
    'Other data on the screens the picture shows are no new screen or state: question 2 asks about them.'
  ]) has(part)
  assert.ok(!prompt.includes('Never ask for a screen, state or scenario the picture does not show'), 'the old ban of other states is gone')
  // The findings: at most 5, the important first, the kind beside the severity, the question, numbers but no data.
  for (const part of [
    'Report every finding with its severity (high, medium or low) and, beside it, its kind in these very words:',
    '- «меняет вид»: the fix needs a frame the picture does not show — a new version of the picture with that frame, which the owner approves again;',
    '- «не меняет вид»: the fix is a point of «Готово, когда» in the draft, without a new version of the picture — a check of the display names the data and the widths',
    'a component the project already has names that component and a check in the code that the change uses it',
    'the number of its question (1, 2 or 3)',
    "Of the project's code name only numbers and lengths (how many items, how many characters), never its data themselves: no names and no texts from it.",
    'A picture you could not view at all is a finding of severity high and of the kind «меняет вид»'
  ]) has(part)
  // A second round: the previous findings again with their kind, the points beyond the picture against the previous report.
  const second = reviewPrompt({ copy: join(dir, 'picture'), report: join(dir, 'report.md'), draft: DRAFT, request: REQUEST, previous: '1. не меняет вид · средняя · вопрос 2', answers: 'исправлено: пункт добавлен', changed: 'пункт «Готово, когда» по находке 1' })
  for (const part of ['report it again, with its severity and kind', '===== BEGIN THE PREVIOUS REPORT =====\n1. не меняет вид · средняя · вопрос 2', "===== BEGIN THE AUTHOR'S ANSWERS =====", '===== BEGIN CHANGED =====']) {
    assert.ok(second.includes(part), `the second round holds ${part}`)
  }
})

test('events that come before Orca answers the launch, and a report with its events lost, still end the review', async () => {
  const w = await world()
  let reviews: Reviews
  const early = orcaWith({
    workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
    codex: async (launch, terminalId) => {
      reviews.status(terminalId, 'working')
      await writeFile(reportOf(launch.prompt!), 'VERDICT: approve\n')
      reviews.status(terminalId, 'done')
    }
  })
  reviews = new Reviews(early.orca)
  try {
    assert.equal((await reviews.review(input(w), new AbortController().signal)).verdict, 'approve')
    const lost = orcaWith({
      workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
      codex: (launch) => void setTimeout(() => void writeFile(reportOf(launch.prompt!), 'VERDICT: changes\n'), 30)
    })
    assert.equal((await new Reviews(lost.orca).review(input(w), new AbortController().signal)).verdict, 'changes')
  } finally {
    await w.remove()
  }
})

test('#124: a verdict in the report while the reviewer still works — its terminal is closed only once its turn is over, never in the middle of it; the answer after the close', async () => {
  const w = await world()
  let reviews: Reviews
  let prompt = ''
  const mock = orcaWith({
    workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
    codex: async (launch, terminalId) => {
      prompt = launch.prompt!
      setTimeout(async () => {
        reviews.status(terminalId, 'working')
        // The report with its verdict is there; the reviewer goes on with its turn (it reads the report once more).
        await writeFile(reportOf(prompt), '1. В тексте нет пункта про период.\nVERDICT: changes\n')
      }, 10)
    }
  })
  reviews = new Reviews(mock.orca)
  try {
    let settled = false
    const review = reviews.review(input(w), new AbortController().signal)
    void review.then(() => (settled = true), () => (settled = true))
    await until(() => prompt !== '')
    // Several looks at the report file later: the verdict is read, but the reviewer has not ended its turn.
    await sleep(6 * timing.pollMs)
    assert.equal(settled, false, 'the answer waits for the end of the reviewer\'s turn')
    assert.equal(mock.calls.some((c) => c.method === 'terminal.close'), false, 'never closed in the middle of the reviewer\'s turn')
    reviews.status('term-1', 'done')
    const outcome = await review
    assert.equal(outcome.verdict, 'changes')
    assert.deepEqual(mock.calls.filter((c) => c.method === 'terminal.close').map((c) => c.params), [{ terminalId: 'term-1' }])
    assert.equal(await exists(join(promptFileOf(prompt), '..')), false, 'the files of the review are removed')
  } finally {
    await w.remove()
  }
})

test('#124: the end of the reviewer\'s turn with its events lost — agents.list shows it done, or lists it no more: closed then; a turn that never ends — closed all the same after the limit, said in the log', async () => {
  const w = await world()
  try {
    const run = async (state: () => 'working' | 'done' | null) => {
      let launched = false
      const mock = orcaWith({
        workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
        // No event ever comes; the report file holds the verdict at once.
        codex: async (launch) => {
          launched = true
          await writeFile(reportOf(launch.prompt!), 'VERDICT: approve\n')
        },
        agents: (workspaceId) => {
          const now = launched ? state() : null
          return workspaceId === 'ws-main' && now !== null ? [{ terminalId: 'term-1', state: now }] : []
        }
      })
      const started = Date.now()
      const outcome = await new Reviews(mock.orca).review(input(w), new AbortController().signal)
      assert.equal(outcome.verdict, 'approve')
      assert.deepEqual(mock.calls.filter((c) => c.method === 'terminal.close').map((c) => c.params), [{ terminalId: 'term-1' }])
      const prompt = mock.calls.find((c) => c.method === 'agent.launch')!.params.prompt
      assert.equal(await exists(join(promptFileOf(prompt), '..')), false, 'the files of the review are removed')
      return { ms: Date.now() - started, logs: mock.logs, lists: mock.calls.filter((c) => c.method === 'agents.list').map((c) => c.params) }
    }
    // Listed working first, then done.
    let looks = 0
    const done = await run(() => (++looks < 3 ? 'working' : 'done'))
    assert.ok(done.ms < timing.idleMs, `closed at its «done», ${done.ms} ms`)
    assert.ok(done.lists.length >= 3 && done.lists.every((p) => p.workspaceId === 'ws-main'), JSON.stringify(done.lists))
    assert.deepEqual(done.logs, [])
    // No longer listed: its agent is gone from the terminal.
    const gone = await run(() => null)
    assert.ok(gone.ms < timing.idleMs, `closed once it is listed no more, ${gone.ms} ms`)
    // Working on and on: the limit, then closed all the same.
    const never = await run(() => 'working')
    assert.ok(never.ms >= timing.idleMs, `closed after the limit, ${never.ms} ms`)
    assert.ok(never.logs.some((l) => /did not end its turn within .* its terminal is closed all the same/.test(l)), JSON.stringify(never.logs))
  } finally {
    await w.remove()
  }
})

test('«не проверил» with the reason, the terminal and the files left for a look: no report, a report without a verdict, the time limit, a cancel', async () => {
  const w = await world()
  try {
    const run = async (codex: (reviews: Reviews) => (launch: Launch, terminalId: string) => void | Promise<void>, extra: Partial<ReviewInput> = {}, signal = new AbortController().signal) => {
      let reviews: Reviews
      const mock = orcaWith({ workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }], codex: (l, t) => codex(reviews)(l, t) })
      reviews = new Reviews(mock.orca)
      const outcome = await reviews.review(input(w, extra), signal)
      const prompt = mock.calls.find((c) => c.method === 'agent.launch')!.params.prompt
      assert.equal(mock.calls.some((c) => c.method === 'terminal.close'), false)
      assert.equal(await exists(promptFileOf(prompt)), true, 'the files of the review stay')
      await rm(join(promptFileOf(prompt), '..'), { recursive: true, force: true })
      return outcome
    }
    const ends = (reviews: Reviews, terminalId: string) =>
      setTimeout(() => {
        reviews.status(terminalId, 'working')
        reviews.status(terminalId, 'done')
      }, 10)

    const none = await run((reviews) => (_l, t) => void ends(reviews, t))
    assert.equal(none.verdict, 'not-checked')
    assert.match(none.reason!, /^Codex закончил, но не записал отчёт; терминал Codex в рабочем месте «example-shop» и файлы сверки \(.+\) оставлены$/)

    const noVerdict = await run((reviews) => async (l, t) => {
      await writeFile(reportOf(l.prompt!), 'Всё хорошо.\n')
      ends(reviews, t)
    })
    assert.equal(noVerdict.verdict, 'not-checked')
    assert.equal(noVerdict.report, 'Всё хорошо.')
    assert.match(noVerdict.reason!, /последняя строка отчёта Codex — не «VERDICT: approve» и не «VERDICT: changes»/)

    const limit = await run((reviews) => (_l, t) => void setTimeout(() => reviews.status(t, 'blocked'), 10), { timeoutMs: 300 })
    assert.equal(limit.verdict, 'not-checked')
    assert.match(limit.reason!, /^Codex не закончил за 0 мин: он ждал человека в своём терминале;/)

    const controller = new AbortController()
    const cancelled = await run(() => () => void setTimeout(() => controller.abort(), 30), {}, controller.signal)
    assert.match(cancelled.reason!, /^сверку прервали;/)
  } finally {
    await w.remove()
  }
})

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms))

test('a short «done» and then Codex waits for a person: the wait for the report is over, the review waits on to the time limit, «он ждал человека в своём терминале»', async () => {
  const w = await world()
  try {
    // Both at once: Orca's «blocked» (a permission, a choice) and «waiting» (a turn ended with a question).
    await Promise.all(
      (['blocked', 'waiting'] as const).map(async (person) => {
        const mock = orcaWith({ workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }] })
        const reviews = new Reviews(mock.orca)
        const progress: string[] = []
        let settled = false
        const review = reviews.review(input(w, { timeoutMs: 2000 }), new AbortController().signal, (m) => progress.push(m))
        void review.then(() => (settled = true), () => (settled = true))
        await until(() => progress.some((m) => m.startsWith('Codex сверяет')))
        const prompt = mock.calls.find((c) => c.method === 'agent.launch')!.params.prompt
        reviews.status('term-1', 'working')
        reviews.status('term-1', 'done')
        reviews.status('term-1', person)
        // The deadline of the wait for the report the «done» started is long past, and there is still no report.
        await sleep(3 * timing.graceMs)
        assert.equal(await exists(reportOf(prompt)), false)
        assert.equal(settled, false, `${person}: the review still goes on after the short «done»`)
        const outcome = await review
        assert.equal(outcome.verdict, 'not-checked')
        assert.doesNotMatch(outcome.reason!, /не записал отчёт/)
        assert.match(outcome.reason!, /^Codex не закончил за 0 мин: он ждал человека в своём терминале; терминал Codex в рабочем месте «example-shop» и файлы сверки \(.+\) оставлены$/)
        assert.equal(mock.calls.some((c) => c.method === 'terminal.close'), false)
        assert.equal(await exists(promptFileOf(prompt)), true, 'the files of the review stay')
        await rm(join(promptFileOf(prompt), '..'), { recursive: true, force: true })
      })
    )
  } finally {
    await w.remove()
  }
})

test('«не проверил» when Orca refuses the launch (no Codex) or has no workspace of the project; usage errors are refused before anything starts', async () => {
  const w = await world()
  try {
    const refusing = orcaWith({ workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }] })
    const call = refusing.orca.host.call.bind(refusing.orca.host)
    ;(refusing.orca.host as any).call = async (method: string, params: any) => {
      if (method === 'agent.launch') throw hostError('action_failed', 'unknown agent codex')
      return call(method as any, params)
    }
    const refused = await new Reviews(refusing.orca).review(input(w), new AbortController().signal)
    assert.equal(refused.verdict, 'not-checked')
    assert.match(refused.reason!, /^Codex не запустился в Orca \(установлен ли он в Orca\?\): .*unknown agent codex/)

    const elsewhere = orcaWith({ workspaces: [{ id: 'ws-other', name: 'other', path: join(tmpdir(), 'another-project') }] })
    const none = await new Reviews(elsewhere.orca).review(input(w), new AbortController().signal)
    assert.equal(none.verdict, 'not-checked')
    assert.match(none.reason!, /^в Orca нет рабочего места проекта /)
    assert.equal(elsewhere.calls.some((c) => c.method === 'agent.launch'), false)

    const reviews = new Reviews(orcaWith({ workspaces: [] }).orca)
    await assert.rejects(() => reviews.review(input(w, { draft: '## Готово, когда\n\n- пункт\n' }), new AbortController().signal), (e) => e instanceof QueueError && /Раздел картины/.test(e.message))
    const empty = await mkdtemp(join(tmpdir(), 'agent-queue-empty-'))
    await assert.rejects(() => reviews.review(input(w, { pages: empty }), new AbortController().signal), (e) => e instanceof QueueError && /index\.html/.test(e.message))
    await assert.rejects(() => reviews.review(input(w, { pages: 'relative/dir' }), new AbortController().signal), (e) => e instanceof QueueError && /абсолютный путь/.test(e.message))
    await rm(empty, { recursive: true, force: true })
  } finally {
    await w.remove()
  }
})

test('queue.review through the MCP server: Codex started by the worker, its status heard from Orca\'s events, the verdict in the answer', async () => {
  const w = await world()
  await mkdir(join(w.pages, 'img'), { recursive: true })
  await writeFile(join(w.pages, 'img', 'note.txt'), 'a file beside the page')
  const host = mockHost({
    results: {
      'workspace.list': () => ({ workspaces: [{ id: 'ws-main', kind: 'folder', name: 'example-shop', path: w.p.main, branch: 'main', hostId: 'local' }], truncated: false }),
      'agent.launch': async (params: Launch) => {
        await writeFile(reportOf(params.prompt!), 'Замечаний нет.\nVERDICT: approve\n')
        return { terminalId: 'codex-term' }
      },
      'terminal.close': () => ({ closed: true })
    }
  })
  const running = await mountWorker(worker, { host })
  try {
    const client = new McpClient(worker.running.server!.url)
    await client.initialize()
    const answer = client.call('queue.review', { project: w.p.dir, draft: DRAFT, request: REQUEST, pages: w.pages })
    await until(() => host.callsOf('agent.launch').length === 1)
    for (const state of ['working', 'done'] as const) {
      await running.emit('agent.status.changed', { workspaceId: 'ws-main', paneKey: 'pane-1', terminalId: 'codex-term', state, receivedAt: Date.now() })
    }
    const result = await answer
    assert.equal(result.isError, false)
    assert.equal(result.text, 'Codex сверил текст задачи с картиной: замечаний нет\n\nЗамечаний нет.\nVERDICT: approve')
    assert.deepEqual(result.structured, { verdict: 'approve', reviewer: 'Codex', report: 'Замечаний нет.\nVERDICT: approve' })
    assert.deepEqual(host.callsOf('terminal.close'), [{ terminalId: 'codex-term' }])
    assert.deepEqual(running.refusals, [])

    // A second review whose events never come: the report file itself ends it.
    const polled = await client.call('queue.review', { project: w.p.dir, draft: DRAFT, request: REQUEST, pages: w.pages, timeoutMinutes: 1 })
    assert.equal(polled.structured.verdict, 'approve')
    const usage = await client.call('queue.review', { project: w.p.dir, draft: 'no section line', request: REQUEST, pages: w.pages })
    assert.equal(usage.isError, true)
    assert.match(usage.text, /Раздел картины/)
  } finally {
    await running.deactivate()
    await w.remove()
  }
})

test('queue.review: «working» → «done» → «working» again before the wait for the report is over, then «done» with the report — its verdict, not «Codex не проверял»; the terminal closed, the files removed', async () => {
  const w = await world()
  const host = mockHost({
    results: {
      'workspace.list': () => ({ workspaces: [{ id: 'ws-main', kind: 'folder', name: 'example-shop', path: w.p.main, branch: 'main', hostId: 'local' }], truncated: false }),
      'agent.launch': () => ({ terminalId: 'codex-term' }),
      'terminal.close': () => ({ closed: true })
    }
  })
  const running = await mountWorker(worker, { host })
  const status = (state: 'working' | 'done') =>
    running.emit('agent.status.changed', { workspaceId: 'ws-main', paneKey: 'pane-1', terminalId: 'codex-term', state, receivedAt: Date.now() })
  try {
    const client = new McpClient(worker.running.server!.url)
    await client.initialize()
    let settled = false
    const answer = client.call('queue.review', { project: w.p.dir, draft: DRAFT, request: REQUEST, pages: w.pages })
    void answer.then(() => (settled = true), () => (settled = true))
    await until(() => host.callsOf('agent.launch').length === 1)
    const prompt: string = host.callsOf('agent.launch')[0].prompt
    await status('working')
    await status('done')
    await status('working')
    // The deadline of the wait for the report the first «done» started is long past, and there is still no report.
    await sleep(3 * timing.graceMs)
    assert.equal(await exists(reportOf(prompt)), false)
    assert.equal(settled, false, 'the review still goes on after the short «done»')
    assert.deepEqual(host.callsOf('terminal.close'), [])
    await writeFile(reportOf(prompt), '1. В тексте нет пункта про период.\nVERDICT: changes\n')
    await status('done')
    const result = await answer
    assert.equal(result.isError, false)
    assert.equal(result.text, 'Codex сверил текст задачи с картиной: есть замечания (VERDICT: changes)\n\n1. В тексте нет пункта про период.\nVERDICT: changes')
    assert.deepEqual(result.structured, { verdict: 'changes', reviewer: 'Codex', report: '1. В тексте нет пункта про период.\nVERDICT: changes' })
    assert.deepEqual(host.callsOf('terminal.close'), [{ terminalId: 'codex-term' }])
    assert.equal(await exists(join(promptFileOf(prompt), '..')), false, 'the files of the review are removed')
  } finally {
    await running.deactivate()
    await w.remove()
  }
})

// --- task #104: the reviewer of the project's settings ---------------------------------------------------------------

/** A project whose «Сверяет задачу с картиной» is Claude with Sonnet 5.5 and the effort high. */
async function claudeWorld() {
  const w = await world()
  const config = JSON.parse(await readFile(join(w.p.main, '.agent-queue', 'config.json'), 'utf8'))
  config.plugin = { ...config.plugin, review: { agent: 'claude', model: 'claude-sonnet-5-5', effort: 'high' } }
  await writeFile(join(w.p.main, '.agent-queue', 'config.json'), JSON.stringify(config))
  return { ...w, project: (await readProject(w.p.main))! }
}

test('plugin.review: the reviewer of the settings is launched with its model and effort (the hook puts them into its command); the answers name it', async () => {
  const w = await claudeWorld()
  assert.deepEqual(w.project.review, { agent: 'claude', model: 'claude-sonnet-5-5', effort: 'high' })
  const launches = new Launches()
  let reviews: Reviews
  let command: string | null = null
  const { orca, calls } = orcaWith({
    workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }],
    codex: async (launch, terminalId) => {
      // Orca runs the hook while it starts the agent: the event names its worktree «<project>::<path>».
      const change = launches.apply({ agent: launch.agent, workspaceId: `repo-1::${w.p.main}`, command: "claude --dangerously-skip-permissions -- 'Read the file'" })
      command = change !== null && 'command' in change ? change.command : null
      setTimeout(async () => {
        reviews.status(terminalId, 'working')
        await writeFile(reportOf(launch.prompt!), 'Замечаний нет.\nVERDICT: approve\n')
        reviews.status(terminalId, 'done')
      }, 30)
    }
  })
  reviews = new Reviews(orca, launches)
  const progress: string[] = []
  try {
    const outcome = await reviews.review(input(w), new AbortController().signal, (m) => progress.push(m))
    assert.deepEqual(outcome, { verdict: 'approve', report: 'Замечаний нет.\nVERDICT: approve', reviewer: 'Claude' })
    assert.equal(calls.find((c) => c.method === 'agent.launch')!.params.agent, 'claude')
    assert.equal(command, "claude --model claude-sonnet-5-5 --effort high --dangerously-skip-permissions -- 'Read the file'")
    assert.ok(progress.some((m) => m.startsWith('Claude сверяет текст задачи с картиной')), JSON.stringify(progress))
    // The ticket was taken: a launch of the owner's Claude there afterwards runs as Orca made it.
    assert.equal(launches.apply({ agent: 'claude', workspaceId: `repo-1::${w.p.main}`, command: 'claude' }), null)
  } finally {
    await w.remove()
  }
})

test('the reviewer not installed: Orca refuses it, or its terminal says its command is not found — «Claude не проверял» with the reason', async () => {
  const w = await claudeWorld()
  try {
    const refusing = orcaWith({ workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }] })
    const call = refusing.orca.host.call.bind(refusing.orca.host)
    ;(refusing.orca.host as any).call = async (method: string, params: any) => {
      if (method === 'agent.launch') throw hostError('action_failed', 'unknown agent claude')
      return call(method as any, params)
    }
    const refused = await new Reviews(refusing.orca).review(input(w), new AbortController().signal)
    assert.equal(refused.verdict, 'not-checked')
    assert.equal(refused.reviewer, 'Claude')
    assert.match(refused.reason!, /^Claude не запустился в Orca \(установлен ли он в Orca\?\): .*unknown agent claude/)

    // Orca opened its terminal, but the shell there did not find the command: no event ever comes.
    const shell = orcaWith({ workspaces: [{ id: 'ws-main', name: 'example-shop', path: w.p.main }] })
    const call2 = shell.orca.host.call.bind(shell.orca.host)
    ;(shell.orca.host as any).call = async (method: string, params: any) => {
      if (method === 'terminal.read') return { lines: ['$ claude --model claude-sonnet-5-5', 'bash: claude: command not found', '$'], truncated: false }
      return call2(method as any, params)
    }
    const missing = await new Reviews(shell.orca).review(input(w, { timeoutMs: 20_000 }), new AbortController().signal)
    assert.equal(missing.verdict, 'not-checked')
    assert.match(missing.reason!, /^Claude не запустился: команды агента нет на этом компьютере/)
    assert.match(missing.reason!, /терминал Claude в рабочем месте «example-shop» и файлы сверки \(.+\) оставлены$/)
    // The files left for a look are the test's to remove: a run of the tests leaves no directory of a review behind.
    const left = promptFileOf(shell.calls.find((c) => c.method === 'agent.launch')!.params.prompt)
    assert.equal(await exists(left), true, 'the files of the review stay')
    await rm(join(left, '..'), { recursive: true, force: true })
  } finally {
    await w.remove()
  }
})

test('queue.review through the MCP server of the worker: the reviewer of the settings, its model and effort by the worker\'s hook; «Claude сверил…»', async () => {
  const w = await claudeWorld()
  const host = mockHost({
    results: {
      'workspace.list': () => ({ workspaces: [{ id: 'ws-main', kind: 'folder', name: 'example-shop', path: w.p.main, branch: 'main', hostId: 'local' }], truncated: false }),
      'agent.launch': () => ({ terminalId: 'claude-term' }),
      'terminal.close': () => ({ closed: true })
    }
  })
  const running = await mountWorker(worker, { host })
  // Orca runs the hook as it starts the agent; the ticket of the review is in place before agent.launch is called.
  const fire = (command: string, workspaceId = `repo-1::${w.p.main}`) =>
    running.hooks.fire('agent.launch.before', { agent: 'claude', workspaceId, workspaceKind: 'folder', command, env: {} })
  try {
    const client = new McpClient(worker.running.server!.url)
    await client.initialize()
    const answer = client.call('queue.review', { project: w.p.dir, draft: DRAFT, request: REQUEST, pages: w.pages, timeoutMinutes: 1 })
    await until(() => host.callsOf('agent.launch').length === 1)
    const launch: Launch = host.callsOf('agent.launch')[0]
    assert.equal(launch.agent, 'claude')
    // A launch of the owner's in another place is not the review's: as Orca made it.
    const other = await fire('claude', `repo-1::${join(tmpdir(), 'another-project')}`)
    assert.deepEqual(other, { kind: 'continue', event: { agent: 'claude', workspaceId: `repo-1::${join(tmpdir(), 'another-project')}`, workspaceKind: 'folder', command: 'claude', env: {} } })
    const hooked = await fire('claude --dangerously-skip-permissions')
    assert.equal(hooked.kind === 'continue' && hooked.event.command, 'claude --model claude-sonnet-5-5 --effort high --dangerously-skip-permissions')
    await writeFile(reportOf(launch.prompt!), 'Замечаний нет.\nVERDICT: approve\n')
    for (const state of ['working', 'done'] as const) {
      await running.emit('agent.status.changed', { workspaceId: 'ws-main', paneKey: 'pane-1', terminalId: 'claude-term', state, receivedAt: Date.now() })
    }
    const result = await answer
    assert.equal(result.isError, false)
    assert.equal(result.text, 'Claude сверил текст задачи с картиной: замечаний нет\n\nЗамечаний нет.\nVERDICT: approve')
    assert.deepEqual(result.structured, { verdict: 'approve', reviewer: 'Claude', report: 'Замечаний нет.\nVERDICT: approve' })
  } finally {
    await running.deactivate()
    await w.remove()
  }
})
