// `orca plugin test`: the review of a task's text against its approved picture (plugin/review.ts) — the plugin starts
// Codex through Orca (agent.launch) in the project's workspace with a clean context, on a copy of the picture's local
// directory, waits for the end of its turn (agent.status.changed, and the report file itself), reads its report and
// gives the verdict approve or changes, or «не проверил» with the reason. Orca is a mock host here; «Codex» is the
// mock's answer to agent.launch, which writes the report where the prompt says. The reviewer of the project's settings
// (task #104, `plugin.review`): another agent with its model and effort, which the hook agent.launch.before puts into
// its command; the answers name it; one not installed is «не проверял» with the reason. The same on Linux, macOS and Windows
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
import { Reviews, timing, type ReviewInput } from './review.ts'
import { QueueError } from './run.ts'
import { quiet } from './fixtures/github.ts'

// The worker also reads the queues of the connected projects for its panel in the background (plugin/queue.ts): never
// with the real gh here (plugin/worker.test.ts tests that reading).
worker.deps.sys = quiet

worker.options.port = 0
timing.pollMs = 50
timing.graceMs = 150
timing.startMs = 200

const DRAFT = 'Раздел картины: «Задача 1 · Выгрузка заказов»\n\n## Готово, когда\n\n- Есть кнопка «Скачать CSV».\n'
const REQUEST = '> Сделай выгрузку заказов в CSV\n\nРешение: только за выбранный период.'
const PAGE = '<!doctype html><title>Картина</title><h2>Задача 1 · Выгрузка заказов</h2>'

type Launch = { workspaceId: string; agent: string; prompt?: string }

/** The report file and the prompt file a launch names. */
const reportOf = (prompt: string) => /Write your report into (.+)\.$/.exec(prompt)![1]
const promptFileOf = (prompt: string) => /^Read the file (.+?) and do the review/.exec(prompt)![1]
const exists = (path: string) => stat(path).then(() => true, () => false)

/** A mock Orca for Reviews: its workspaces, a launch that does `codex`, and every call. */
function orcaWith(options: { workspaces: { id: string; name: string; path: string; hostId?: string | null }[]; codex?: (launch: Launch, terminalId: string) => void | Promise<void> }) {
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
    for (const part of [DRAFT, REQUEST, 'Задача 1 · Выгрузка заказов', 'VERDICT: approve', 'VERDICT: changes', 'index.html']) {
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
