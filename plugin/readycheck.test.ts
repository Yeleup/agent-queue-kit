// `orca plugin test`: «Готовность к работе ИИ» through the worker (task #125, plugin/readycheck.ts): the tool
// `queue.readiness` of the MCP server — without `verdict` the order of the conversation, the list of the checks, what
// the plugin knows of the projects of the queue of this Orca and the standard «Рабочее место для ИИ»; with `verdict` the
// verdict kept in the plugin's storage with its time, a new one replacing the one before, a verdict that is not one
// refused —; the section «Рабочее место для ИИ» of `queue.rule` and its exception for `.agent-queue/task-rules.md`;
// `queue.enqueue` with `readiness: true` — the label agent:readiness, made when the repository has none; «Проверить с
// агентом» of the panel (`queue.readinessCheck`) — the project's agent in a new tab of its main checkout with the short
// prompt, its model and effort through the hook agent.launch.before. Orca, gh and the files of this computer are
// stand-ins (plugin/fixtures); the projects and reasons are invented.
import { afterEach, assert, mockHost, mountWorker, test } from 'orca/testing'
import * as worker from './worker.ts'
import { configOf, fakeGitHub, issue, quiet } from './fixtures/github.ts'
import { FakeGitHub, McpClient, REPO, project } from './fixtures/world.ts'
import { LABEL_READINESS, READINESS_KEY, STANDARD, setupSeenKey, type Verdict } from './readiness.ts'
import { CHECKS, ORDER, READINESS_PROMPT } from './readycheck.ts'
import { RULE_MARK } from './rule.ts'

worker.options.port = 0
const DEFAULT_REFRESH = { ...worker.REFRESH }
afterEach(() => {
  worker.deps.sys = null
  Object.assign(worker.REFRESH, DEFAULT_REFRESH)
})

const SHOP = '/work/my-shop'
const CRM = '/work/crm'
const ORCA_YAML = 'scripts:\n  setup: |\n    make worktree-setup\nsetupAgentStartupPolicy: wait-for-setup\n'

/** Orca with three git projects of this computer — my-shop and crm of the queue, blog without a config — and the main
 *  checkout of my-shop open as a workspace. */
async function bench(storage: Record<string, unknown> = {}, launch: (p: Record<string, unknown>) => unknown = () => ({ terminalId: 'term-ready' })) {
  const gh = fakeGitHub({
    files: {
      [`${SHOP}/.agent-queue/config.json`]: configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: null, model: 'claude-opus-5-5', effort: 'high' } }),
      [`${SHOP}/orca.yaml`]: ORCA_YAML,
      [`${CRM}/.agent-queue/config.json`]: configOf('kit', { project: 'crm', repo: 'acme/crm' })
    }
  })
  worker.deps.sys = gh.sys
  worker.REFRESH.everyMs = 3_600_000
  const host = mockHost({
    storage: storage as Record<string, never>,
    results: {
      'project.list': {
        projects: [
          { id: 'p1', name: 'my-shop', kind: 'git', hostId: 'local', path: SHOP },
          { id: 'p2', name: 'crm', kind: 'git', hostId: 'local', path: CRM },
          { id: 'p4', name: 'blog', kind: 'git', hostId: 'local', path: '/work/blog' }
        ],
        truncated: false
      },
      'workspace.list': {
        workspaces: [
          { id: 'w-feature', kind: 'worktree', name: 'feature', projectId: 'p1', path: '/work/wt/feature', branch: 'feature', hostId: 'local' },
          { id: 'w-main', kind: 'worktree', name: 'my-shop', projectId: 'p1', path: `${SHOP}/`, branch: 'master', hostId: 'local' }
        ],
        truncated: false
      },
      'workspace.readContext': null,
      'agent.launch': launch,
      'terminal.focus': { focused: true }
    }
  })
  const running = await mountWorker(worker, { host })
  const client = new McpClient(worker.running.server!.url)
  await client.initialize('claude-code')
  return { gh, host, running, client }
}

const stored = (running: Awaited<ReturnType<typeof mountWorker>>) => running.host.data().storage[READINESS_KEY] as Verdict | undefined

test('queue.readiness without verdict: the order of the conversation, the list of the checks, what the plugin knows, the standard', async () => {
  const seenAt = new Date(2026, 11, 15, 14, 3).getTime()
  const { running, client } = await bench({ [setupSeenKey('p1')]: { number: 44, at: seenAt } })
  try {
    const answer = await client.call('queue.readiness', { project: SHOP })
    assert.equal(answer.isError, false, answer.text)
    const text = answer.text
    // The order: no production servers, no .env values; each change of the computer after its own «да»; sudo and logins
    // are the owner's; no files of the projects; the task «Рабочее место для ИИ» by the rule, with readiness: true; the
    // verdict at the end.
    for (const line of ORDER) assert.ok(text.includes(line), line)
    for (const part of [
      'боевые серверы не проверяй и на них не заходи; значения .env и данные баз не выводи, в итог и в задачи не пиши',
      '«… · компьютер»',
      '⚠ «так задумано» (intended: true): задачу на него не ставь',
      'только после «да» владельца на отдельный вопрос',
      'Что требует пароля, sudo или входа (вход gh, запуск Docker), не делай',
      'Файлы проектов не меняй',
      'предлагаемый текст этих изменений (было → станет), не общее описание',
      'поставь её через queue.enqueue с readiness: true',
      'В конце сохрани итог: queue.readiness с verdict'
    ])
      assert.ok(text.includes(part), part)
    // The list of the checks, as the table of the picture; the settings of a project in Orca by its CLI.
    assert.equal(CHECKS.length, 8)
    for (const c of CHECKS) assert.ok(text.includes(`- ${c.where}: ${c.what}. Если нет — ${c.otherwise}.`), c.what)
    assert.ok(text.includes('"${ORCA_CLI_COMMAND:-orca-ide}" repo show --repo <основная копия> --json, поле hookSettings'))
    // What the plugin knows: the projects of the queue of this Orca (blog has no config), their main checkouts, agents,
    // orca.yaml, and «прошла» only by Orca's line «Setup finished» the plugin saw.
    assert.ok(text.includes('Проекты очереди этой Orca (2)'))
    assert.ok(text.includes(`- my-shop — основная копия ${SHOP}; ведёт плагин, acme/my-shop`))
    assert.ok(text.includes('«Делает задачи»: Claude · claude-opus-5-5 · high (команда claude); «Сверяет задачу с картиной»: Codex (команда codex)'))
    assert.ok(text.includes('orca.yaml основной копии: scripts.setup — есть, setupAgentStartupPolicy: wait-for-setup — есть; подготовка на этом компьютере: прошла (плагин видел строку Orca «Setup finished» у задачи #44, 15.12.2026 14:03)'))
    assert.ok(text.includes(`- crm — основная копия ${CRM}; ведёт bash-кит, acme/crm`))
    assert.ok(text.includes('orca.yaml основной копии: нет orca.yaml; подготовка на этом компьютере: нет сведений'))
    assert.ok(!text.includes('blog'))
    // The standard, four points; the format of the verdict; no check yet.
    assert.equal(STANDARD.length, 4)
    for (const [i, s] of STANDARD.entries()) assert.ok(text.includes(`${i + 1}. ${s}`), s)
    assert.ok(text.includes('Этот файл задаче с меткой agent:readiness менять можно, остальное в .agent-queue/ — нет.'))
    assert.ok(text.includes('Каждая причина — до 200 знаков (лимит на каждую), без значений .env и данных проектов'))
    assert.ok(text.endsWith('Ещё не проверялся.'))
    // By name, as Orca's projects are listed.
    assert.deepEqual(answer.structured.projects, [
      { name: 'crm', path: CRM, queue: 'kit' },
      { name: 'my-shop', path: SHOP, queue: 'plugin' }
    ])
    assert.equal(stored(running), undefined)
  } finally {
    await running.deactivate()
  }
})

test('queue.readiness with verdict: kept on this computer with its time, the projects it holds named; a new verdict replaces it; one that is not one is refused, nothing kept', async () => {
  const { running, client } = await bench()
  try {
    const verdict = {
      computer: { mark: '✗', reasons: ['Docker не отвечает: мешает my-shop'] },
      mcp: { mark: '✓', reasons: ['все серверы подключаются'] },
      projects: [
        {
          project: SHOP,
          mark: '✗',
          reasons: [
            { mark: '✗', text: 'Docker не отвечает', source: 'компьютер' },
            { mark: '✗', text: 'нет подготовки рабочего места', source: 'проект' }
          ]
        },
        { project: CRM, mark: '⚠', reasons: [{ mark: '⚠', text: 'Boost смотрит в основную копию', source: 'проект', intended: true }] }
      ]
    }
    const before = Date.now()
    const saved = await client.call('queue.readiness', { project: SHOP, verdict })
    assert.equal(saved.isError, false, saved.text)
    assert.equal(
      saved.text,
      [
        'Итог сохранён на этом компьютере и показан в панели Agent Queue: Компьютер ✗, MCP-серверы ✓, проекты: 1 ✗, 1 ⚠.',
        `Задачи этих проектов на этом компьютере не берутся, кроме задач с меткой ${LABEL_READINESS}: my-shop (✗ Docker не отвечает · компьютер; ✗ нет подготовки рабочего места).`
      ].join('\n')
    )
    const kept = stored(running)!
    assert.ok(kept.at >= before && kept.at <= Date.now())
    assert.deepEqual(kept.projects.map((p) => [p.projectId, p.name, p.reasons.length]), [
      ['p2', 'crm', 1],
      ['p1', 'my-shop', 2]
    ])
    assert.deepEqual(saved.structured, { at: kept.at, held: [SHOP] })
    // Without verdict now: the last check is named.
    const brief = await client.call('queue.readiness', { project: SHOP })
    assert.ok(brief.text.includes('- my-shop: ✗ — ✗ Docker не отвечает · компьютер; ✗ нет подготовки рабочего места'), brief.text)
    assert.ok(brief.text.includes('- crm: ⚠ — ⚠ так задумано: Boost смотрит в основную копию'))
    // Refused: a project missing, data in a reason — the verdict kept stays.
    const refused = await client.call('queue.readiness', {
      project: SHOP,
      verdict: { ...verdict, mcp: { mark: '⚠', reasons: ['APP_KEY=base64:abc'] }, projects: [verdict.projects[0]] }
    })
    assert.equal(refused.isError, true)
    assert.ok(refused.text.startsWith('Итог не сохранён:\n'), refused.text)
    assert.ok(refused.text.includes('- mcp.reasons[0]: в причине значение переменной (.env)'))
    assert.ok(refused.text.includes(`- projects: нет строк проектов очереди crm (${CRM}) — строка на каждый проект`))
    assert.deepEqual(stored(running), kept)
    // A new verdict replaces the one before.
    const again = await client.call('queue.readiness', {
      project: SHOP,
      verdict: { computer: { mark: '✓', reasons: ['Docker отвечает'] }, mcp: verdict.mcp, projects: [{ project: 'my-shop', mark: '✓', reasons: [] }, { project: 'crm', mark: '✓', reasons: [] }] }
    })
    assert.equal(again.isError, false, again.text)
    assert.ok(again.text.endsWith('Ни один проект задач не держит.'))
    assert.deepEqual(stored(running)!.projects.map((p) => p.reasons), [[], []])
  } finally {
    await running.deactivate()
  }
})

test('queue.rule: the section «Рабочее место для ИИ» — the standard, the last check of the project on this computer, what to do with ✗; the exception of agent:readiness for task-rules.md', async () => {
  worker.deps.sys = quiet
  const p = await project()
  let running = await mountWorker(worker)
  const rule = async () => {
    const client = new McpClient(worker.running.server!.url)
    await client.initialize()
    return (await client.call('queue.rule', { project: p.dir })).text
  }
  try {
    let text = await rule()
    assert.ok(text.startsWith(RULE_MARK))
    assert.ok(text.includes('## Рабочее место для ИИ'))
    for (const [i, s] of STANDARD.entries()) assert.ok(text.includes(`${i + 1}. ${s}`), s)
    assert.ok(text.includes('The last check of this project on this computer: none yet'))
    assert.ok(
      text.includes(
        "- The queue's settings (`.agent-queue/`) are changed by the owner only — in the plugin's panel —, never through the queue; the one exception: a task labelled `agent:readiness` («Рабочее место для ИИ», below) may change `.agent-queue/task-rules.md` — `config.json` and the rest of `.agent-queue/` stay the owner's."
      )
    )
    assert.ok(text.includes('- If it is ✗: before you enqueue any other task, tell the user that the project is not ready for the work of AI on this computer'))
    assert.ok(text.includes('offer the task «Рабочее место для ИИ»'))
    // A verdict of this computer with ✗ of the project: its row in the rule.
    const at = new Date(2026, 11, 15, 14, 32).getTime()
    const verdict: Verdict = {
      at,
      computer: { mark: 'ok', reasons: ['…'] },
      mcp: { mark: 'ok', reasons: ['…'] },
      projects: [
        {
          projectId: 'p1',
          name: 'example-shop',
          path: p.main,
          reasons: [
            { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' },
            { mark: 'bad', text: 'Docker не отвечает', source: 'computer' }
          ]
        }
      ]
    }
    await running.deactivate()
    running = await mountWorker(worker, { host: mockHost({ storage: { [READINESS_KEY]: verdict as never } }) })
    text = await rule()
    assert.ok(
      text.includes('The last check of this project on this computer (15.12.2026 14:32): ✗ — ✗ нет подготовки рабочего места; ✗ Docker не отвечает · компьютер.'),
      text.slice(text.indexOf('## Рабочее место для ИИ'), text.indexOf('## Picture of a task'))
    )
  } finally {
    await running.deactivate()
    await p.remove()
  }
})

test('queue.enqueue with readiness: true — the issue labelled agent and agent:readiness, the label made once when the repository has none', async () => {
  worker.deps.sys = quiet
  const p = await project()
  const github = new FakeGitHub()
  const restore = github.install()
  const running = await mountWorker(worker)
  try {
    const client = new McpClient(worker.running.server!.url)
    await client.initialize()
    const body = '## Готово, когда\n\n- В orca.yaml есть подготовка.\n'
    const made = await client.call('queue.enqueue', { project: p.dir, title: 'Рабочее место для ИИ', body, readiness: true })
    assert.equal(made.isError, false, made.text)
    assert.ok(made.text.includes(`Метка ${LABEL_READINESS}: задачу берут и в проекте, который на компьютере не готов к работе ИИ.`))
    assert.deepEqual(github.created.map((c) => c.labels), [['agent', LABEL_READINESS]])
    assert.ok(github.labels.includes(LABEL_READINESS))
    const creates = () => github.calls.filter((c) => c[0] === 'label' && c[1] === 'create' && c[2] === LABEL_READINESS).length
    assert.equal(creates(), 1)
    // Again: the label is there; an ordinary task has only agent.
    await client.call('queue.enqueue', { project: p.dir, title: 'Ещё одна', body, readiness: true })
    assert.equal(creates(), 1)
    await client.call('queue.enqueue', { project: p.dir, title: 'Обычная', body })
    assert.deepEqual(github.created.map((c) => c.labels), [['agent', LABEL_READINESS], ['agent', LABEL_READINESS], ['agent']])
    assert.equal(REPO, 'example-owner/example-shop')
  } finally {
    restore()
    await running.deactivate()
    await p.remove()
  }
})

test('«Проверить с агентом»: the project\'s agent in a new tab of its main checkout with the short prompt, its model and effort through the hook; Orca shows it', async () => {
  const { host, running } = await bench()
  try {
    assert.deepEqual(await running.request('queue.readinessCheck', { projectId: 'p1' }), { opened: true })
    assert.deepEqual(host.callsOf('agent.launch'), [{ workspaceId: 'w-main', agent: 'claude', prompt: READINESS_PROMPT }])
    assert.equal(READINESS_PROMPT, 'Плагин Agent Queue: проверь, готов ли этот компьютер и проекты очереди к работе ИИ. Вызови queue.readiness и следуй его порядку.')
    assert.deepEqual(host.callsOf('terminal.focus'), [{ terminalId: 'term-ready' }])
    // The launch gets the model and effort of the project's settings, once.
    const event = { agent: 'claude', workspaceId: 'w-main', workspaceKind: 'worktree' as const, command: "claude -- 'the prompt'", env: {} }
    assert.deepEqual(await running.hooks.fire('agent.launch.before', event), {
      kind: 'continue',
      event: { ...event, command: "claude --model claude-opus-5-5 --effort high -- 'the prompt'" }
    })
    assert.deepEqual(await running.hooks.fire('agent.launch.before', event), { kind: 'continue', event })
    // A project whose main checkout is no workspace of Orca: the press fails with the reason.
    await assert.rejects(running.request('queue.readinessCheck', { projectId: 'p2' }), /нет рабочего места основной копии crm/)
    assert.deepEqual(running.refusals, [])
  } finally {
    await running.deactivate()
  }
})

test('a task agent:readiness merged today — here or by another computer — fixes the reasons ✗ «проект» of its project when the worker reads the queue; the queue marks the tasks agent:readiness', async () => {
  const now = Date.now()
  const verdict: Verdict = {
    at: now - 2000,
    computer: { mark: 'ok', reasons: ['…'] },
    mcp: { mark: 'ok', reasons: ['…'] },
    projects: [
      {
        projectId: 'p1',
        name: 'my-shop',
        path: SHOP,
        reasons: [
          { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' },
          { mark: 'bad', text: 'Docker не отвечает', source: 'computer' }
        ]
      }
    ]
  }
  const { gh, running } = await bench({ [READINESS_KEY]: verdict })
  try {
    gh.byRepo['acme/my-shop'] = [issue(48, 'Рабочее место для ИИ', ['agent', LABEL_READINESS]), issue(44, 'Письмо о доставке', ['agent'])]
    gh.pulls = [{ number: 70, mergedAt: new Date(now - 1000).toISOString(), headRefName: 'agent/issue-47', closingIssuesReferences: [{ number: 47 }] }]
    gh.nodes = {
      47: {
        __typename: 'Issue',
        number: 47,
        title: 'Рабочее место для ИИ',
        url: 'https://github.com/acme/my-shop/issues/47',
        state: 'CLOSED',
        author: { login: 'owner' },
        labels: { nodes: [{ name: 'agent' }, { name: LABEL_READINESS }] }
      }
    }
    const answer = await running.request('queue.list', { projectId: 'p1' })
    assert.ok(answer.ok, JSON.stringify(answer))
    assert.deepEqual(answer.queue.merged.map((t) => [t.number, t.readiness]), [[47, true]])
    assert.deepEqual(answer.queue.queued.map((t) => [t.number, t.readiness ?? false]), [
      [44, false],
      [48, true]
    ])
    assert.deepEqual(stored(running)!.projects[0].reasons.map((r) => [r.source, r.fixedBy ?? null]), [
      ['project', 47],
      ['computer', null]
    ])
  } finally {
    await running.deactivate()
  }
})
