// `orca plugin test`: an agent Orca launched connects to the worker's MCP server «agent-queue» and does what the rule of
// the queue asks with its tools alone, no bash command of the kit: queue.rule (the rule of the project), queue.list
// (as `agent-queue list`) and queue.enqueue (the body checked as the kit reads it, the dependencies checked, then the
// issue). gh answers from memory (plugin/fixtures/world.ts); git runs for real.
import { assert, mountWorker, test } from 'orca/testing'
import * as worker from './worker.ts'
import { FakeGitHub, KIT_BLOCK, LOGIN, McpClient, REPO, project } from './fixtures/world.ts'
import { KIT_REPO, RULE_MARK } from './rule.ts'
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
      ['queue.rule', 'queue.list', 'queue.enqueue', 'queue.review']
    )
    for (const tool of tools) assert.deepEqual(tool.inputSchema.required.slice(0, 1), ['project'])
  } finally {
    await running.deactivate()
  }
})

test('queue.rule: the rule of a connected project — the picture, «Утверждаю», queue.review, «Готово, когда», «сразу», «сделай сам», no data — also from a subdirectory', async () => {
  const s = await setup()
  const p = await project({ files: { 'src/app.txt': 'app' } })
  try {
    for (const dir of [p.dir, `${p.dir}/src`]) {
      const rule = await s.client.call('queue.rule', { project: dir })
      assert.equal(rule.isError, false)
      assert.deepEqual(rule.structured, { project: p.main, repo: REPO, ledBy: 'plugin' })
      assert.ok(rule.text.startsWith(RULE_MARK))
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

test('queue.rule: a project the bash kit leads — its rule in the files, or no mark of the plugin in its config — keeps the kit\'s rule; a project without the queue and a relative path are refused', async () => {
  const s = await setup()
  const kit = await project({ files: { 'CLAUDE.md': `# Project\n\n${KIT_BLOCK}\n`, 'AGENTS.md': `${KIT_BLOCK}\n` } })
  const unmarked = await project({ config: { repo: REPO } })
  const plain = await project({ config: null })
  try {
    for (const dir of [kit.dir, unmarked.dir]) {
      const led = await s.client.call('queue.rule', { project: dir })
      assert.equal(led.isError, false)
      assert.equal(led.structured.ledBy, 'kit')
      assert.match(led.text, /пока ведёт bash-кит/)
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
    assert.deepEqual(answer.structured, { repo: REPO, number: 4, url: `https://github.com/${REPO}/issues/4`, dependencies: [3] })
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
    assert.equal(answer.structured.repo, KIT_REPO)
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
