// `orca plugin test`: an agent Orca launched connects to the worker's MCP server «agent-queue» and does what the rule of
// the queue asks with its tools alone, no bash command of the kit: queue.rule (the rule of the project), queue.list
// (as `agent-queue list`) and queue.enqueue (the body checked as the kit reads it, the dependencies checked, then the
// issue). Each answer is text only (#134; the client of plugin/fixtures/world.ts fails on anything else), and its text
// holds what the short set of fields of 0.3.10 held: the project and its repository, the number and link of the task,
// the repository and its tasks. gh answers from memory (plugin/fixtures/world.ts); git runs for real.
import { assert, mountWorker, test } from 'orca/testing'
import * as worker from './worker.ts'
import { FakeGitHub, KIT_BLOCK, LOGIN, McpClient, REPO, issueOf, project } from './fixtures/world.ts'
import { FIRST_LINE, FIRST_LINE_MAX, INSTRUCTIONS_MAX, KIT_REPO, RULE_MARK } from './rule.ts'
import { NO_RULE } from './tools.ts'
import { runProcess } from './run.ts'
import { quiet } from './fixtures/github.ts'

// The worker also reads the queues of the connected projects for its panel in the background (plugin/queue.ts): never
// with the real gh here (plugin/worker.test.ts tests that reading).
worker.deps.sys = quiet

worker.options.port = 0

const GOOD_BODY = [
  '## Запрос пользователя',
  '',
  '> Сделай выгрузку заказов в CSV',
  '',
  'Зависит от #3',
  '',
  '## Готово, когда',
  '',
  '- На странице заказов есть кнопка «Скачать CSV».',
  '- В файле номер, сумма и статус заказа',
  '  за выбранный период.',
  ''
].join('\n')

/** The worker on a free port with an MCP client of its server, and a fake GitHub. */
async function setup() {
  const running = await mountWorker(worker)
  const server = worker.running.server
  assert.ok(server, 'the MCP server of the worker runs')
  const github = new FakeGitHub()
  const restore = github.install()
  const client = new McpClient(server.url)
  await client.initialize()
  return {
    running,
    github,
    client,
    async done() {
      restore()
      await running.deactivate()
    }
  }
}

test('the server gives every agent the instructions: queue.rule in a project of the queue, no kit commands', async () => {
  const running = await mountWorker(worker)
  try {
    const client = new McpClient(worker.running.server!.url)
    const init = await client.initialize()
    assert.equal(init.serverInfo.name, 'agent-queue')
    assert.match(init.instructions, /`queue\.rule`/)
    assert.match(init.instructions, /\.agent-queue\/config\.json/)
    assert.match(init.instructions, /never with bash commands of agent-queue-kit/)
    const { tools } = await client.rpc('tools/list')
    assert.deepEqual(
      tools.map((t: { name: string }) => t.name),
      ['queue.rule', 'queue.list', 'queue.enqueue', 'queue.questions', 'queue.review', 'queue.readiness']
    )
    for (const tool of tools) assert.deepEqual(tool.inputSchema.required.slice(0, 1), ['project'])
  } finally {
    await running.deactivate()
  }
})

test('#145: the first line of the instructions is the rule in itself — all Codex shows of a server before it searches its deferred tools, cut to 250 characters —, and Claude Code shows the whole text', async () => {
  const running = await mountWorker(worker)
  try {
    const { instructions } = await new McpClient(worker.running.server!.url).initialize()
    // As Codex 0.179.0 makes it: the first line that is not blank, over 250 characters cut to 247 and «...».
    const line = (instructions as string).split('\n').find((l) => l.trim() !== '')!.trim()
    const shown = line.length > 250 ? `${line.slice(0, 247)}...` : line
    assert.equal(shown, FIRST_LINE)
    assert.ok(FIRST_LINE.length <= FIRST_LINE_MAX, `the first line has ${FIRST_LINE.length} characters`)
    for (const part of ['.agent-queue/config.json', 'asks to change code, even after a question', 'call queue.rule BEFORE any edit', 'if it is unavailable, say why, edit nothing', '«сделай сам»', '«без очереди»', 'queue task agents']) {
      assert.ok(shown.includes(part), `the first line names ${part}`)
    }
    assert.ok(instructions.length <= INSTRUCTIONS_MAX, `the instructions have ${instructions.length} characters`)
    assert.match(instructions, /Questions are answered directly; in a project without that file nothing changes/)
    assert.match(instructions, /none of them enqueues anything/)
  } finally {
    await running.deactivate()
  }
})

test('#145: queue.rule in a path with spaces, from the main checkout and its subdirectory: the rule, and no file of the project written', async () => {
  const s = await setup()
  const p = await project({ folder: 'my shop — проект', files: { 'src dir/app.txt': 'app' } })
  try {
    const files = async () => (await runProcess('git', ['-C', p.dir, 'status', '--porcelain', '--untracked-files=all'])).stdout
    const before = await files()
    for (const dir of [p.dir, `${p.dir}/src dir`]) {
      const rule = await s.client.call('queue.rule', { project: dir })
      assert.equal(rule.isError, false, rule.text)
      assert.ok(rule.text.includes(`the main checkout ${p.main}, the GitHub repository ${REPO}`))
    }
    assert.equal(await files(), before)
  } finally {
    await p.remove()
    await s.done()
  }
})

test('#145: a connected project whose rule cannot be had: the reason and no direct edits; outside the queue no such ban', async () => {
  const s = await setup()
  const broken = await project({ files: { '.agent-queue/config.json': '{oops' } })
  const plain = await project({ config: null })
  try {
    const refused = await s.client.call('queue.rule', { project: broken.dir })
    assert.equal(refused.isError, true)
    assert.match(refused.text, /не JSON/)
    assert.ok(refused.text.endsWith(NO_RULE))
    const outside = await s.client.call('queue.rule', { project: plain.dir })
    assert.equal(outside.isError, true)
    assert.match(outside.text, /не подключён к очереди/)
    assert.ok(!outside.text.includes(NO_RULE))
  } finally {
    await broken.remove()
    await plain.remove()
    await s.done()
  }
})

test('queue.rule: the rule of a connected project — the picture, «Утверждаю», queue.review, «Готово, когда», «сразу», «сделай сам», no data — also from a subdirectory', async () => {
  const s = await setup()
  const p = await project({ files: { 'src/app.txt': 'app' } })
  try {
    for (const dir of [p.dir, `${p.dir}/src`]) {
      const rule = await s.client.call('queue.rule', { project: dir })
      assert.equal(rule.isError, false)
      assert.ok(rule.text.startsWith(RULE_MARK))
      // #134: the project, its repository and who leads its queue — in the text, under the heading.
      assert.equal(
        rule.text.split('\n').slice(1, 4).join('\n'),
        `# Agent Task Queue (the Orca plugin Agent Queue)\n\nThis project: the main checkout ${p.main}, the GitHub repository ${REPO}; its queue is led by the plugin.`
      )
      for (const part of [
        '## Picture of a task', '«Утверждаю»', '`queue.review`', '`queue.enqueue`', '`queue.list`', '## Готово, когда',
        '«сразу»', '«сделай сам»', 'No customer data in issues.', '`"$O" artifacts share <dir>/index.html --json`',
        '«<проверяющий> не проверял: <причина>»', 'the reviewer of the project\'s settings (Codex by default)', '## Утверждённая картина', KIT_REPO
      ]) {
        assert.ok(rule.text.includes(part), `the rule names ${part}`)
      }
      assert.ok(!/agent-queue (enqueue|list|review-doc)/.test(rule.text), "no bash command of the kit")
    }
  } finally {
    await p.remove()
    await s.done()
  }
})

test('queue.rule (#120): the loaded frame at 390 and 1440 before «Утверждаю», the reviewer\'s three questions, findings «меняет вид» and «не меняет вид», the points beyond the picture and the point of a check of the display; queue.review says the same', async () => {
  const s = await setup()
  const p = await project()
  try {
    const rule = (await s.client.call('queue.rule', { project: p.dir })).text as string
    const has = (part: string) => assert.ok(rule.includes(part), `the rule names ${part}`)
    // The picture: a loaded frame of a screen with a list, a menu or text users write, at once; empty screens and errors
    // still a list in the text.
    for (const part of [
      '- The loaded frame: a screen with a list, a menu or text users write is shown at once, from the first showing, before «Утверждаю», also as a loaded frame at 390 and 1440, a page that visitors of the site open also at 1920 — the most data the code of the project allows: many items, the longest name',
      'Empty screens and errors are still no frames — a list in the text of the task, as above.',
      '- Short: errors, empty screens and rare states are no frames of the picture — they go into the text of the task as a list.'
    ]) has(part)
    // «Готово, когда»: the points of the picture, and beyond them only the points of findings «не меняет вид».
    for (const part of [
      'checkable points, the same as on the picture, and beyond them only the points the user\'s answers in the window ask for and the points the review\'s findings «не меняет вид» add',
      'holds the same points as the picture (on a shared page, as the task\'s own section), and beyond them only the points the user\'s answers in the window ask for and those of the review\'s findings «не меняет вид» (below).'
    ]) has(part)
    // queue.review: three questions in order, no new screens, at most 5 findings of two kinds.
    for (const part of [
      'which answers three questions in order: 1) will the agent do what the picture shows',
      '2) will the screens the picture shows hold other data — first ordinary data, what people enter and see every day, then the extreme, many items and few, the longest names and texts; at 390 and 1440, a page that visitors of the site open also at 1920 — with the numbers from the project\'s code (seed data, migrations, validations of fields, limits, page sizes), or else an assumption named in the finding',
      '3) will the change fit into the product — the neighbouring pages, the components the project already has, its current behaviour',
      'It asks for no new screen, function or scenario, and look and taste are no finding; at most 5 findings'
    ]) has(part)
    assert.ok(!rule.includes('adds no screen, state or scenario the picture does not show'), 'the old words of the review are replaced')
    // The two kinds of findings: «меняет вид» a new version of the picture and «Картина: утверждаю?» again; «не меняет
    // вид» a point of «Готово, когда» with the data and the widths, or the component and its check in the code.
    for (const part of [
      '«меняет вид»: a new version of the picture with that frame and «Картина: утверждаю?» again, as any fix that changes what the picture shows',
      '«не меняет вид»: a point of `## Готово, когда` in the draft, without a new version of the picture — for a check of the display the point names the data and the widths (for example «при 30 категориях на 390 и 1440 …», a page that visitors of the site open also on 1920), for a component the project already has, the component itself and a check in the code that the change uses it.',
      '- A point of a check of the display is written so that the agent of the task, who does not follow this rule, finds everything in the point itself: check it on the built product, with test data of what volume (never production data), at which widths — 390 and 1440, for a page that visitors of the site open also 1920 —, and describe in the self-check how it was checked',
      '«на собранном сайте с 30 тестовыми категориями, у одной название в 60 знаков, на 390 и 1440 …; в самопроверке — как проверено»'
    ]) has(part)
    // The kinds come after the review in the rule, and the second round after them.
    const order = ['- Review, after «Утверждаю»', '- `changes`: fix the findings by their kind.', '- A point of a check of the display', '- Then run `queue.review` again'].map((x) => rule.indexOf(x))
    assert.ok(order.every((i) => i >= 0) && order.every((i, n) => n === 0 || i > order[n - 1]), JSON.stringify(order))
    const { tools } = await s.client.rpc('tools/list')
    const review = tools.find((t: { name: string }) => t.name === 'queue.review').description as string
    for (const part of ['answers three questions in order', 'will the screens the picture shows hold other data', 'will the change fit into the product', 'No new screens, functions or scenarios', 'at most 5 findings, each of two kinds: «меняет вид»', '«не меняет вид» (a point of «Готово, когда» in the draft)']) {
      assert.ok(review.includes(part), `queue.review says ${part}`)
    }
  } finally {
    await p.remove()
    await s.done()
  }
})

test('queue.rule: a project the bash kit leads — its rule in the files, or no mark of the plugin in its config — keeps the kit\'s rule; a project without the queue and a relative path are refused', async () => {
  const s = await setup()
  const kit = await project({ files: { 'CLAUDE.md': `# Project\n\n${KIT_BLOCK}\n`, 'AGENTS.md': `${KIT_BLOCK}\n` } })
  const unmarked = await project({ config: { repo: REPO } })
  const plain = await project({ config: null })
  try {
    for (const p of [kit, unmarked]) {
      const led = await s.client.call('queue.rule', { project: p.dir })
      assert.equal(led.isError, false)
      // #134: the project and its repository in the text, and that the kit leads it.
      assert.ok(led.text.startsWith(`Проект ${p.main} (репозиторий ${REPO}) пока ведёт bash-кит agent-queue-kit`), led.text)
      assert.ok(!led.text.includes(RULE_MARK))
    }
    const none = await s.client.call('queue.rule', { project: plain.dir })
    assert.equal(none.isError, true)
    assert.match(none.text, /не подключён к очереди/)
    const relative = await s.client.call('queue.rule', { project: 'some/dir' })
    assert.equal(relative.isError, true)
    assert.match(relative.text, /абсолютный путь/)
  } finally {
    await kit.remove()
    await unmarked.remove()
    await plain.remove()
    await s.done()
  }
})

test('queue.list: the open tasks of the queue as `agent-queue list` prints them, with the dependencies still open', async () => {
  const s = await setup()
  const p = await project()
  try {
    const empty = await s.client.call('queue.list', { project: p.dir })
    assert.deepEqual(empty, { text: `Очередь ${REPO}: открытых задач нет.`, isError: false })
    s.github.add({ number: 3, title: 'Closed earlier', state: 'CLOSED', labels: ['agent'] })
    s.github.add({ number: 5, title: 'Импорт товаров', labels: ['agent', 'agent:in-progress'], updatedAt: '2026-12-02T09:00:00Z' })
    s.github.add({ number: 7, title: 'Экспорт заказов', labels: ['agent'], body: 'Зависит от #3, #5, #40\n\n## Готово, когда\n\n- пункт\n', updatedAt: '2026-12-03T09:00:00Z' })
    s.github.add({ number: 8, title: 'Not a task', labels: ['bug'] })
    s.github.add({ number: 9, title: 'Someone else', labels: ['agent'], author: 'stranger' })
    const list = await s.client.call('queue.list', { project: p.dir })
    assert.equal(list.isError, false)
    assert.equal(
      list.text,
      [
        `Очередь ${REPO}, открытые задачи (2):`,
        '#7\tagent\twaits:#5,#40?\t2026-12-03T09:00:00Z\tЭкспорт заказов',
        '#5\tagent,agent:in-progress\t2026-12-02T09:00:00Z\tИмпорт товаров'
      ].join('\n')
    )
    assert.ok(s.github.calls.some((c) => c.includes('--author') && c.includes(LOGIN)))
  } finally {
    await p.remove()
    await s.done()
  }
})

test('queue.enqueue: the issue is created with the label agent and the body as given; the labels are made when the repository has none', async () => {
  const s = await setup()
  const p = await project()
  try {
    s.github.add({ number: 3, title: 'Done', state: 'CLOSED' })
    const answer = await s.client.call('queue.enqueue', { project: p.dir, title: 'Экспорт заказов в CSV', body: GOOD_BODY })
    assert.equal(answer.isError, false)
    assert.match(answer.text, new RegExp(`^issue #4 https://github\\.com/${REPO}/issues/4\\n`))
    assert.match(answer.text, /Дальше её ведёт плагин/)
    // #134: the number, the link, the dependencies and the repository — in the text.
    assert.deepEqual(issueOf(answer.text), { number: 4, url: `https://github.com/${REPO}/issues/4` })
    assert.equal(
      answer.text,
      `issue #4 https://github.com/${REPO}/issues/4\nЗависит от: #3 — очередь держит задачу, пока они открыты.\nЗадача в очереди ${REPO}. Дальше её ведёт плагин.`
    )
    assert.deepEqual(s.github.created, [{ title: 'Экспорт заказов в CSV', body: GOOD_BODY, labels: ['agent'] }])
    assert.deepEqual(s.github.labels, ['agent', 'agent:in-progress', 'agent:blocked'])
    // The labels exist now: the next task makes none.
    const creates = s.github.calls.filter((c) => c[0] === 'label' && c[1] === 'create').length
    await s.client.call('queue.enqueue', { project: p.dir, title: 'Второй', body: GOOD_BODY })
    assert.equal(s.github.calls.filter((c) => c[0] === 'label' && c[1] === 'create').length, creates)
  } finally {
    await p.remove()
    await s.done()
  }
})

test('queue.enqueue refuses, creating nothing, a body without «Готово, когда», one the agent could not read for sure, and a dependency that is no issue or PR', async () => {
  const s = await setup()
  const p = await project()
  try {
    const cases: [string, RegExp][] = [
      ['## Запрос\n\nСделай экспорт.\n', /has no section «Готово, когда»/],
      ['## Готово, когда\n\n', /has no points/],
      ['## Готово, когда\n\n- пункт\n\n```\nmake test\n```\n', /a code block/],
      ['## Готово, когда\n\n- пункт\n\nЗависит от #2\n', /text that is not a point/],
      ['Зависит от #77\n\n## Готово, когда\n\n- пункт\n', /#77 — не issue и не PR репозитория/]
    ]
    for (const [body, reason] of cases) {
      const answer = await s.client.call('queue.enqueue', { project: p.dir, title: 'Задача', body })
      assert.equal(answer.isError, true, body)
      assert.match(answer.text, /^Задача не поставлена/)
      assert.match(answer.text, reason)
    }
    assert.deepEqual(s.github.created, [])
    assert.ok(!s.github.calls.some((c) => c[0] === 'issue' && c[1] === 'create'))
  } finally {
    await p.remove()
    await s.done()
  }
})

test('queue.enqueue with kit: true goes to the queue of agent-queue-kit; gh missing is an error with the reason', async () => {
  const s = await setup()
  const p = await project()
  try {
    s.github.labels = ['agent']
    const answer = await s.client.call('queue.enqueue', { project: p.dir, title: 'Правка правила', body: '## Готово, когда\n\n- пункт\n', kit: true })
    assert.equal(answer.isError, false)
    assert.ok(answer.text.endsWith(`Задача в очереди ${KIT_REPO}. Дальше её ведёт плагин.`), answer.text)
    assert.equal(issueOf(answer.text).url, `https://github.com/${KIT_REPO}/issues/${issueOf(answer.text).number}`)
    const create = s.github.calls.find((c) => c[0] === 'issue' && c[1] === 'create')!
    assert.equal(create[create.indexOf('-R') + 1], KIT_REPO)
    s.github.missing = true
    const failed = await s.client.call('queue.list', { project: p.dir })
    assert.equal(failed.isError, true)
    assert.match(failed.text, /gh не запустился/)
  } finally {
    await p.remove()
    await s.done()
  }
})
