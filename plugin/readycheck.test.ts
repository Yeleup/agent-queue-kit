// `orca plugin test`: «Готовность к работе ИИ» through the worker (task #125; one project, task #132,
// plugin/readycheck.ts): the tool `queue.readiness` of the MCP server — without `verdict` the order of the
// conversation (check, save at once, one picture «Рабочее место для ИИ · <проект>», one «Утверждаю», the changes, the
// task, the verdict again), the list of the checks, what the plugin knows of that project only and the standard
// «Рабочее место для ИИ»; with `verdict` the verdict of that project kept in the plugin's storage with its time, a new
// one replacing only its project's, the row of another project and a verdict that is not one refused; `awaiting: true`
// — the mark of the wait for «Утверждаю», gone with the enqueue of the task or the tab of the check closed —; the
// section «Рабочее место для ИИ» of `queue.rule` and its exceptions for `.agent-queue/`; `queue.enqueue` with
// `readiness: true` — the label agent:readiness, made when the repository has none, the task named in the card;
// «🤖 Подготовить с ИИ» of the panel (`queue.readinessCheck`) — the project's agent in a new tab of its main checkout with
// the prompt naming the project, its model and effort through the hook agent.launch.before; the merge of a task
// agent:readiness — and of the first task of an empty project — fixing the reasons «проект» when the worker reads the
// queue. The answers of `queue.readiness` are text only (#134): without `verdict` the project, its main checkout and who
// leads its queue in «Сведения плагина»; with `verdict` the main checkout, the time of the verdict kept, whether it holds
// the project's tasks and whether the agent waits for «Утверждаю»; ✗ «Orca здесь не запускает подготовку» only by the facts
// and the three kinds of «подготовка на этом компьютере» (#138); Orca's hooks of the project's agent «Делает задачи»
// (#153) — ⚠ of «Компьютер» when off or not installed, turned on only after «Утверждаю», both commands through the CLI of
// this Orca, «продолжит тот же разговор» only for an agent whose session the plugin continues. Orca, gh and the files of
// this computer are stand-ins (plugin/fixtures); the projects and reasons are invented.
import { afterEach, assert, mockHost, mountWorker, test } from 'orca/testing'
import * as worker from './worker.ts'
import { configOf, fakeGit, fakeGitHub, issue, quiet } from './fixtures/github.ts'
import { FakeGitHub, McpClient, REPO, issueOf, project } from './fixtures/world.ts'
import { continuable } from './models.ts'
import { AGENTS } from './project.ts'
import { LABEL_READINESS, PREPARING_SETTLE_MS, READINESS_KEY, REASON_MAX, STANDARD, setupEventOf, setupSeenKey, whenText, type Verdict } from './readiness.ts'
import { AWAIT_UNKNOWN_MS, CHECKS, ORDER, READINESS_LAUNCH, Readiness, SKIP_RULE, checksOf, hooksReason, readinessPrompt, setupLine } from './readycheck.ts'
import { Launches } from './launch.ts'
import { RULE_MARK } from './rule.ts'
import { readFile } from 'node:fs/promises'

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

/** The verdicts the worker keeps, by project. */
const stored = (running: Awaited<ReturnType<typeof mountWorker>>) =>
  (running.host.data().storage[READINESS_KEY] as { version: number; projects: Record<string, Verdict> } | undefined)?.projects
const storageOf = (...verdicts: Verdict[]) => ({ [READINESS_KEY]: { version: 2, projects: Object.fromEntries(verdicts.map((v) => [v.project.projectId, v])) } })

/** The lines of an answer of queue.readiness with verdict (#134): the main checkout and the time of the verdict kept —
 *  local and exact —, and whether the agent waits for «Утверждаю». */
const savedLine = (path: string, at: number) => `Основная копия проекта: ${path}; итог сохранён ${whenText(at)} (${new Date(at).toISOString()}).`
const AWAITING = 'Карточка показывает, что ты ждёшь «Утверждаю» по картине подготовки.'
const NOT_AWAITING = 'Ожидание «Утверждаю» карточка не показывает: итог сохранён без awaiting: true.'

const shopVerdict = (at: number, over: Partial<Verdict> = {}): Verdict => ({
  at,
  computer: { mark: 'ok', reasons: ['…'] },
  mcp: { mark: 'ok', reasons: ['…'] },
  project: {
    projectId: 'p1',
    name: 'my-shop',
    path: SHOP,
    reasons: [
      { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' },
      { mark: 'warn', text: 'нет .agent-queue/task-rules.md', source: 'project' },
      { mark: 'bad', text: 'Docker не отвечает', source: 'computer' }
    ]
  },
  ...over
})

test('#132 queue.readiness without verdict: the order, the checks, what the plugin knows of this project only, the standard; a directory of no project of the queue is refused', async () => {
  const seenAt = new Date(2026, 11, 15, 14, 3).getTime()
  const { gh, running, client } = await bench({ [setupSeenKey('p1')]: { number: 44, at: seenAt } })
  try {
    gh.git = fakeGit({ [SHOP]: configOf('plugin', { tests: { full: '' } }) })
    const answer = await client.call('queue.readiness', { project: SHOP })
    assert.equal(answer.isError, false, answer.text)
    const text = answer.text
    assert.ok(text.startsWith('# Готовность к работе ИИ: этот компьютер и проект my-shop\n'), text.slice(0, 200))
    for (const line of ORDER) assert.ok(text.includes(line), line)
    assert.equal(ORDER.length, 9)
    for (const part of [
      'боевые серверы не проверяй и на них не заходи; значения .env и данные баз не выводи, в итог, на картину и в задачи не пиши. Файлы проекта не меняй',
      'только этот проект, другие проекты очереди не проверяй',
      'Сразу сохрани итог: queue.readiness с verdict',
      'Открыта задача проекта с меткой agent:readiness (сведения плагина ниже) — новой картины нет',
      'одну картину «Рабочее место для ИИ · <проект>»',
      '«Нашёл»',
      '«На этом компьютере сделаю сам»',
      '«Сделайте вы»',
      '«Задача проекту»',
      'сохрани итог снова с awaiting: true',
      'Одно «Утверждаю» на всё: сделай ровно перечисленные изменения компьютера — и никаких других; затем, если на картине есть задача, сверка (queue.review) и queue.enqueue с readiness: true',
      'Нечего менять или только «Сделайте вы» — картины нет: скажи словами в чате',
      'Картину не опубликовать — скажи владельцу почему; итог уже сохранён, на компьютере ничего не меняй и задач не ставь.'
    ])
      assert.ok(text.includes(part), part)
    // The checks, in the scope of this project: its agent and reviewer, Docker only with a Compose file, its MCP servers.
    assert.equal(CHECKS.length, 10)
    for (const c of checksOf({ id: 'claude', label: 'Claude' })) assert.ok(text.includes(`- ${c.where}: ${c.what}. Если нет — ${c.otherwise}.`), c.what)
    for (const part of [
      'агент «Делает задачи» этого проекта найден',
      'Docker отвечает — когда в основной копии проекта есть файл Compose',
      'Проверяющий «Сверяет задачу с картиной» из настроек этого проекта найден',
      'Каждый сервер подключается в основной копии этого проекта (claude mcp list)',
      'В конфиге базовой ветки есть команда полных тестов (tests.full), и тесты проекта есть. Если нет — ✗ «Нет команды тестов — задачи не берутся»',
      'Есть CLAUDE.md и AGENTS.md'
    ])
      assert.ok(text.includes(part), part)
    // What the plugin knows: this project only.
    assert.ok(text.includes(`- Проект my-shop — основная копия ${SHOP}; ведёт плагин, acme/my-shop`))
    assert.ok(text.includes('«Делает задачи»: Claude · claude-opus-5-5 · high (команда claude); «Сверяет задачу с картиной»: Codex (команда codex)'))
    assert.ok(text.includes('orca.yaml основной копии: scripts.setup — есть, setupAgentStartupPolicy: wait-for-setup — есть; подготовка на этом компьютере: прошла (плагин видел строку Orca «Setup finished» у задачи #44, 15.12.2026 14:03)'))
    assert.ok(text.includes('- Команда полных тестов в конфиге базовой ветки: нет — обычные задачи проекта не берутся, задача на картине заводит тесты и вписывает их команду'), text)
    assert.ok(text.includes(`- Открытая задача с меткой ${LABEL_READINESS}: `))
    for (const other of ['crm', CRM, 'blog']) assert.ok(!text.includes(other), other)
    // The standard, six points with the tests and CLAUDE.md and AGENTS.md; the format of the verdict; no check yet.
    assert.equal(STANDARD.length, 6)
    for (const [i, s] of STANDARD.entries()) assert.ok(text.includes(`${i + 1}. ${s}`), s)
    assert.ok(STANDARD[0].includes('tests.full'))
    assert.ok(STANDARD.some((s) => s.startsWith('CLAUDE.md и AGENTS.md')))
    assert.ok(text.includes(' "project": {"mark": "✗",'))
    assert.ok(text.includes(' "awaiting": false}'))
    assert.ok(text.includes('Каждая причина — до 200 знаков (лимит на каждую), без значений .env и данных проектов'))
    assert.ok(text.includes('Строка другого проекта не принимается.'))
    assert.ok(text.endsWith('## Итог прошлой проверки my-shop на этом компьютере\n\nЕщё не проверялся.'), text.slice(-200))
    // #134: the name, the main checkout and who leads the queue are in the text (the line of «Сведения плагина» above).
    assert.ok(text.startsWith('# Готовность к работе ИИ: этот компьютер и проект my-shop\n'))
    assert.ok(text.includes(`\n- Проект my-shop — основная копия ${SHOP}; ведёт плагин, acme/my-shop\n`))
    // An empty project: no picture is needed.
    gh.git = fakeGit({ [SHOP]: configOf('plugin', { tests: undefined }) })
    gh.git.baseFiles[SHOP] = ['README.md', 'LICENSE', '.agent-queue/config.json']
    const empty = await client.call('queue.readiness', { project: SHOP })
    assert.ok(empty.text.includes('- Команда полных тестов в конфиге базовой ветки: нет — проект пустой: тесты и рабочее место подготовит первая задача вместе с кодом, картина подготовки не нужна'), empty.text)
    // crm — the other project of the queue — has its own brief.
    const crm = await client.call('queue.readiness', { project: CRM })
    assert.ok(crm.text.startsWith('# Готовность к работе ИИ: этот компьютер и проект crm\n'))
    assert.ok(crm.text.includes(`\n- Проект crm — основная копия ${CRM}; ведёт bash-кит, acme/crm\n`), crm.text)
    assert.ok(!crm.text.includes('my-shop'))
    // A directory of no project of the queue: refused.
    const blog = await client.call('queue.readiness', { project: '/work/blog' })
    assert.equal(blog.isError, true)
    assert.ok(blog.text.includes('/work/blog — не основная копия проекта очереди этой Orca: проверка готовности — одного проекта'), blog.text)
    assert.equal(stored(running), undefined)
  } finally {
    await running.deactivate()
  }
})

test('#138 queue.readiness without verdict: ✗ «Orca здесь не запускает подготовку» only by the facts — the project\'s setupRunPolicy not run-by-default, or a skip of Orca the plugin wrote down (the task, its time, the source «компьютер», check the project\'s settings in Orca); guesses from Orca\'s code, logs and approvals no reason for ✗ or ⚠; no facts — no ✗', async () => {
  const { running, client } = await bench()
  try {
    const answer = await client.call('queue.readiness', { project: SHOP })
    assert.equal(answer.isError, false, answer.text)
    const check = CHECKS.find((c) => c.what.startsWith('Orca на этом компьютере берёт подготовку из orca.yaml'))!
    assert.equal(check.where, 'Проект')
    assert.equal(check.otherwise, SKIP_RULE)
    const line = answer.text.split('\n').find((l) => l.startsWith('- Проект: Orca на этом компьютере берёт подготовку из orca.yaml'))!
    assert.ok(line.includes('setupRunPolicy'), line)
    for (const part of [
      'Если нет — ✗ «Orca здесь не запускает подготовку» — только в двух случаях: у проекта в Orca setupRunPolicy не run-by-default',
      'в причине — что поменять в настройках проекта в Orca',
      'явно заданную политику не run-by-default отсутствие истории задач не отменяет',
      'или в «Сведениях плагина» записано, что Orca пропустила подготовку задачи этого проекта',
      'причина называет номер задачи и время из «Сведений плагина» и советует проверить в настройках проекта в Orca, что подготовка запускается',
      'обе причины — с источником «компьютер»',
      'Выводы о поведении Orca по её коду, журналам и списку одобрений — не причина ✗ и ⚠',
      'нет сведений о подготовке на этом компьютере — не ✗.'
    ])
      assert.ok(line.includes(part), part)
    // No facts of this computer yet: the line says so, and that it is no ✗.
    assert.ok(answer.text.includes('подготовка на этом компьютере: нет сведений — подготовку проверит первая задача; это не ✗'), answer.text)
  } finally {
    await running.deactivate()
  }
})

/** The line of the check of Orca's hooks in an answer of queue.readiness. */
const hooksLine = (text: string): string => text.split('\n').find((l) => l.startsWith('- Компьютер: Крючки агентов Orca')) ?? ''
/** The CLI of Orca as the answer writes it, and its two commands of the hooks. */
const CLI = '"${ORCA_CLI_COMMAND:-orca-ide}"'
const HOOKS_STATUS = `${CLI} agent hooks status --json`
const HOOKS_ON = `${CLI} agent hooks on`

test('#153 queue.readiness without verdict: Orca\'s hooks of the project\'s agent «Делает задачи» — off or not installed a ⚠ of «Компьютер» with its reason, never a ✗; installed — no remark; an Orca without the command — the check is skipped; on only as a line of «На этом компьютере сделаю сам», after «Утверждаю»', async () => {
  const { running, client } = await bench()
  try {
    const { text, isError } = await client.call('queue.readiness', { project: SHOP })
    assert.equal(isError, false, text)
    const line = hooksLine(text)
    // The state of the hooks, by the row of this agent: `enabled` alone stays true when only other agents have them.
    for (const part of [
      'у агента «Делает задачи» этого проекта (Claude)',
      HOOKS_STATUS,
      'enabled — true',
      'в statuses у строки с agent "claude" state — "installed"',
      'Стоят — замечания нет',
      'Orca не знает этой команды («Unknown command») — проверку пропусти: это не ✗ и не ⚠',
      'Если нет — ⚠ в строке «Компьютер», не ✗',
      hooksReason({ id: 'claude', label: 'Claude' }, 'off'),
      '«не стоят»'
    ])
      assert.ok(line.includes(part), `${part}\n${line}`)
    // Turning them on: a line of the picture, for the whole computer, only after «Утверждаю», then checked again.
    for (const part of [
      `в блоке «На этом компьютере сделаю сам» — отдельная строка: включить крючки агентов Orca командой ${HOOKS_ON}`,
      'для всех агентов и проектов этого компьютера',
      'До «Утверждаю» не включай',
      'после — включи и проверь состояние снова'
    ])
      assert.ok(line.includes(part), `${part}\n${line}`)
    // An agent switched off in Orca's settings: the command leaves it without hooks.
    assert.ok(line.includes('skipReason "agent_disabled"') && line.includes('«Сделайте вы»'), line)
    // The checks of the computer come first, the order names the hooks among the changes of the computer.
    const checks = text.split('\n').filter((l) => /^- (Компьютер|MCP-серверы|Проект): .+ Если нет — /.test(l))
    assert.equal(checks.length, CHECKS.length + 1)
    assert.equal(checks.indexOf(line), 2)
    assert.ok(text.includes('каждое изменение отдельной строкой (плагины и MCP-серверы Claude Code, настройки Orca, крючки агентов Orca)'))
    assert.ok(text.includes('До «Утверждаю» на компьютере ничего не меняй и задач не ставь.'))
  } finally {
    await running.deactivate()
  }
})

test('#153 both commands of the hooks in the answer go through "${ORCA_CLI_COMMAND:-orca-ide}", as the check of the setup does; a bare `orca` command is nowhere in it', async () => {
  const { gh, running, client } = await bench()
  try {
    for (const agent of ['claude', 'codex', 'opencode']) {
      gh.files[`${SHOP}/.agent-queue/config.json`] = configOf('plugin', { plugin: { queue: 'plugin', agent } })
      const { text } = await client.call('queue.readiness', { project: SHOP })
      for (const command of [HOOKS_STATUS, HOOKS_ON, `${CLI} repo show --repo`]) assert.ok(text.includes(command), `${agent}: ${command}`)
      // Every command of the hooks is written with this CLI …
      assert.equal(text.split('agent hooks ').length, text.split(`${CLI} agent hooks `).length, agent)
      // … and no command starts with a bare `orca` (`orca.yaml` is a file, `orca-ide` the default of the CLI above).
      assert.equal(/(?<![\w.-])orca(?![\w.-])/.exec(text), null, agent)
      assert.equal(/(?<!:-)orca-ide/.exec(text), null, agent)
    }
  } finally {
    await running.deactivate()
  }
})

test('#153 the check is of the agent the project chose: its row of the status, its name in the reason; «продолжит тот же разговор» only for an agent whose session the plugin continues, and only when Orca knows its number', async () => {
  const { gh, running, client } = await bench()
  try {
    for (const agent of AGENTS) {
      gh.files[`${SHOP}/.agent-queue/config.json`] = configOf('plugin', { plugin: { queue: 'plugin', agent: agent.id } })
      const { text } = await client.call('queue.readiness', { project: SHOP })
      const line = hooksLine(text)
      assert.ok(line.includes(`(${agent.label})`) && line.includes(`у строки с agent "${agent.id}"`), line)
      for (const other of AGENTS) if (other.id !== agent.id) assert.ok(!line.includes(`agent "${other.id}"`), line)
      const promised = continuable(agent.id, 'session-1')
      assert.equal(promised, agent.id === 'claude')
      assert.equal(text.includes('тот же разговор'), promised, agent.id)
      for (const state of ['off', 'missing'] as const) {
        const reason = hooksReason(agent, state)
        assert.ok(reason.startsWith(`Крючки Orca для ${agent.label} ${state === 'off' ? 'выключены' : 'не стоят'}: `), reason)
        assert.ok(reason.length <= REASON_MAX, `${reason.length}: ${reason}`)
        assert.equal(reason.includes('продолжит тот же разговор, если Orca знает его номер'), promised, reason)
      }
      if (!promised) assert.ok(line.includes(`плагин и с крючками запускает ${agent.label} заново с его заданием`), line)
    }
  } finally {
    await running.deactivate()
  }
})

test('#153 with verdict: the ⚠ of the hooks is kept in «Компьютер» and holds no task of the project', async () => {
  const { running, client } = await bench()
  try {
    const reason = hooksReason({ id: 'claude', label: 'Claude' }, 'off')
    const saved = await client.call('queue.readiness', {
      project: SHOP,
      verdict: { computer: { mark: '⚠', reasons: [reason] }, mcp: { mark: '✓', reasons: ['на месте'] }, project: { project: SHOP, mark: '✓', reasons: [] } }
    })
    assert.equal(saved.isError, false, saved.text)
    assert.ok(saved.text.includes('Задачи my-shop итог не держит.'), saved.text)
    assert.deepEqual(stored(running)!.p1.computer, { mark: 'warn', reasons: [reason] })
  } finally {
    await running.deactivate()
  }
})

test('#138 «подготовка на этом компьютере» of «Сведения плагина»: three kinds — passed (the task and the time «Setup finished» was seen), skipped by Orca (the task and the time), no facts — by the one record of the project\'s last event here (plugin/take.ts writes the newer over the older: plugin/setup.test.ts)', async () => {
  const at = new Date(2026, 11, 17, 9, 41).getTime()
  const kinds: [unknown, string][] = [
    [{ state: 'passed', number: 44, at }, 'прошла (плагин видел строку Orca «Setup finished» у задачи #44, 17.12.2026 09:41)'],
    // A record of #125 without its state: a passed setup.
    [{ number: 44, at }, 'прошла (плагин видел строку Orca «Setup finished» у задачи #44, 17.12.2026 09:41)'],
    [{ state: 'skipped', number: 12043, at }, 'Orca пропустила у задачи #12043 (17.12.2026 09:41): в orca.yaml есть setup и wait-for-setup, агент стартовал без подготовки'],
    [undefined, 'нет сведений — подготовку проверит первая задача; это не ✗']
  ]
  for (const [event, line] of kinds) {
    assert.equal(setupLine(setupEventOf(event)), line)
    const { running, client } = await bench(event === undefined ? {} : { [setupSeenKey('p1')]: event })
    try {
      const answer = await client.call('queue.readiness', { project: SHOP })
      assert.ok(answer.text.includes(`setupAgentStartupPolicy: wait-for-setup — есть; подготовка на этом компьютере: ${line}\n`), answer.text)
    } finally {
      await running.deactivate()
    }
  }
})

test('#132 queue.readiness with verdict: kept for its project only — two projects saved one after another both kept, a new check replaces only its own; the row of another project, a list of projects and data are refused', async () => {
  const { running, client } = await bench()
  try {
    const verdict = {
      computer: { mark: '✗', reasons: ['Docker не отвечает: в основной копии есть файл Compose'] },
      mcp: { mark: '✓', reasons: ['все серверы подключаются'] },
      project: {
        project: SHOP,
        mark: '✗',
        reasons: [
          { mark: '✗', text: 'Docker не отвечает', source: 'компьютер' },
          { mark: '✗', text: 'нет подготовки рабочего места', source: 'проект' }
        ]
      }
    }
    const before = Date.now()
    const saved = await client.call('queue.readiness', { project: SHOP, verdict })
    assert.equal(saved.isError, false, saved.text)
    const shop = stored(running)!.p1
    assert.ok(shop.at >= before && shop.at <= Date.now())
    assert.deepEqual([shop.project.projectId, shop.project.name, shop.project.path, shop.project.reasons.length], ['p1', 'my-shop', SHOP, 2])
    // #134: the main checkout and the time of the verdict kept, it holds the tasks, no wait for «Утверждаю».
    assert.equal(
      saved.text,
      [
        'Итог my-shop сохранён на этом компьютере и показан в карточке панели Agent Queue: Компьютер ✗, MCP-серверы ✓, Проект ✗.',
        savedLine(shop.project.path, shop.at),
        `Задачи my-shop на этом компьютере не берутся, кроме задач с меткой ${LABEL_READINESS}: ✗ Docker не отвечает · компьютер; ✗ нет подготовки рабочего места.`,
        NOT_AWAITING
      ].join('\n')
    )
    // crm, checked after it: both kept.
    const crmSaved = await client.call('queue.readiness', {
      project: CRM,
      verdict: { computer: { mark: '✓', reasons: ['на месте'] }, mcp: { mark: '✓', reasons: ['на месте'] }, project: { mark: '⚠', reasons: [{ mark: '⚠', text: 'Boost смотрит в основную копию', source: 'проект', intended: true }] } }
    })
    assert.equal(crmSaved.isError, false, crmSaved.text)
    // It holds no tasks, no wait.
    const crmKept = stored(running)!.p2
    assert.equal(crmKept.project.path, CRM)
    assert.ok(crmSaved.text.endsWith([savedLine(CRM, crmKept.at), 'Задачи crm итог не держит.', NOT_AWAITING].join('\n')), crmSaved.text)
    assert.deepEqual(Object.keys(stored(running)!).sort(), ['p1', 'p2'])
    assert.deepEqual(stored(running)!.p1, shop)
    // Without verdict now: the last check of the project is named.
    const brief = await client.call('queue.readiness', { project: SHOP })
    assert.ok(brief.text.includes('- Проект ✗ — ✗ Docker не отвечает · компьютер; ✗ нет подготовки рабочего места'), brief.text)
    assert.ok(!brief.text.includes('Boost'))
    // Refused: the row of crm in the check of my-shop, a list of projects, data in a reason — the verdicts kept stay.
    const kept = stored(running)
    for (const [bad, part] of [
      [{ ...verdict, project: { ...verdict.project, project: 'crm' } }, `- project.project: «crm» — строка другого проекта: проверка только проекта my-shop (${SHOP}), строки других проектов в итог не пишутся`],
      [{ ...verdict, projects: [{ project: CRM, mark: '✓', reasons: [] }] }, `- projects: строки других проектов (${CRM}) — проверка только проекта my-shop`],
      [{ ...verdict, mcp: { mark: '⚠', reasons: ['APP_KEY=base64:abc'] } }, '- mcp.reasons[0]: в причине значение переменной (.env)']
    ] as const) {
      const refused = await client.call('queue.readiness', { project: SHOP, verdict: bad })
      assert.equal(refused.isError, true)
      assert.ok(refused.text.startsWith('Итог не сохранён:\n'), refused.text)
      assert.ok(refused.text.includes(part), refused.text)
    }
    assert.deepEqual(stored(running), kept)
    // A new check of my-shop replaces its verdict only.
    const again = await client.call('queue.readiness', {
      project: SHOP,
      verdict: { computer: { mark: '✓', reasons: ['Docker отвечает'] }, mcp: verdict.mcp, project: { project: 'my-shop', mark: '✓', reasons: [] } }
    })
    assert.equal(again.isError, false, again.text)
    assert.ok(again.text.endsWith([savedLine(SHOP, stored(running)!.p1.at), 'Задачи my-shop итог не держит.', NOT_AWAITING].join('\n')), again.text)
    assert.deepEqual(stored(running)!.p1.project.reasons, [])
    assert.deepEqual(stored(running)!.p2, kept!.p2)
  } finally {
    await running.deactivate()
  }
})

test('#132 «🤖 Подготовить с ИИ»: the agent of the project in a new tab of its main checkout with the prompt naming the project, its model and effort through the hook; the tab kept for the wait for «Утверждаю»', async () => {
  const { host, running, client } = await bench()
  try {
    assert.deepEqual(await running.request('queue.readinessCheck', { projectId: 'p1' }), { opened: true })
    assert.deepEqual(host.callsOf('agent.launch'), [{ workspaceId: 'w-main', agent: 'claude', prompt: readinessPrompt('my-shop') }])
    assert.equal(readinessPrompt('my-shop'), 'Плагин Agent Queue: проверь, готов ли этот компьютер и проект my-shop к работе ИИ. Вызови queue.readiness и следуй его порядку.')
    assert.deepEqual(host.callsOf('terminal.focus'), [{ terminalId: 'term-ready' }])
    const record = running.host.data().storage[READINESS_LAUNCH('p1')] as { terminalId: string; workspaceId: string }
    assert.deepEqual([record.terminalId, record.workspaceId], ['term-ready', 'w-main'])
    // The launch gets the model and effort of the project's settings, once.
    const event = { agent: 'claude', workspaceId: 'w-main', workspaceKind: 'worktree' as const, command: "claude -- 'the prompt'", env: {} }
    assert.deepEqual(await running.hooks.fire('agent.launch.before', event), {
      kind: 'continue',
      event: { ...event, command: "claude --model claude-opus-5-5 --effort high -- 'the prompt'" }
    })
    assert.deepEqual(await running.hooks.fire('agent.launch.before', event), { kind: 'continue', event })
    // The picture published: the verdict saved with awaiting — the tab of this launch named; saved again without it — gone.
    const verdict = { computer: { mark: '✓', reasons: ['на месте'] }, mcp: { mark: '✓', reasons: ['на месте'] }, project: { mark: '✗', reasons: [{ mark: '✗', text: 'нет подготовки рабочего места', source: 'проект' }] } }
    const waiting = await client.call('queue.readiness', { project: SHOP, verdict: { ...verdict, awaiting: true } })
    assert.equal(waiting.isError, false, waiting.text)
    const p1 = stored(running)!.p1
    assert.deepEqual(p1.awaiting, { terminalId: 'term-ready', workspaceId: 'w-main', since: p1.at })
    // #134: the wait in the text, with the main checkout and the time of this verdict.
    assert.ok(waiting.text.endsWith([savedLine(SHOP, p1.at), `Задачи my-shop на этом компьютере не берутся, кроме задач с меткой ${LABEL_READINESS}: ✗ нет подготовки рабочего места.`, AWAITING].join('\n')), waiting.text)
    assert.ok(!waiting.text.includes(NOT_AWAITING))
    const over = await client.call('queue.readiness', { project: SHOP, verdict })
    assert.equal(stored(running)!.p1.awaiting, undefined)
    assert.ok(over.text.endsWith(NOT_AWAITING) && !over.text.includes(AWAITING), over.text)
    // A project whose main checkout is no workspace of Orca: the press fails with the reason.
    await assert.rejects(running.request('queue.readinessCheck', { projectId: 'p2' }), /нет рабочего места основной копии crm/)
    assert.deepEqual(running.refusals, [])
  } finally {
    await running.deactivate()
  }
})

test('#132 the mark of the wait for «Утверждаю» goes when the tab of the check is closed (or its workspace is gone, or — a tab not known — after 12 hours); the task the check enqueued is no longer named once the queue has it no more open', async () => {
  const NOW = Date.parse('2026-12-16T10:00:00Z')
  let clock = NOW
  const map = new Map<string, unknown>()
  const tabs: Record<string, string[] | Error> = { 'w-main': ['term-ready', 'term-other'], 'w-crm': [] }
  const host = {
    call: async (method: string, params: { workspaceId: string }) => {
      assert.equal(method, 'terminal.list')
      const list = tabs[params.workspaceId]
      if (list instanceof Error) throw list
      return { terminals: (list ?? []).map((id) => ({ id })), truncated: false }
    }
  }
  const orca = { host, storage: { get: async (k: string) => map.get(k) ?? null, set: async (k: string, v: unknown) => void map.set(k, JSON.parse(JSON.stringify(v))) }, log: () => undefined }
  const readiness = new Readiness({ orca: orca as never, sys: quiet, now: () => clock, launches: new Launches(), projects: async () => [] })
  const crm = (over: Partial<Verdict>): Verdict => ({ ...shopVerdict(NOW, over), project: { projectId: 'p2', name: 'crm', path: CRM, reasons: [] } })
  const bot = (over: Partial<Verdict>): Verdict => ({ ...shopVerdict(NOW, over), project: { projectId: 'p3', name: 'bot', path: '/work/bot', reasons: [] } })
  const all = () => (map.get(READINESS_KEY) as { projects: Record<string, Verdict> }).projects
  map.set(READINESS_KEY, {
    version: 2,
    projects: {
      p1: shopVerdict(NOW, { awaiting: { terminalId: 'term-ready', workspaceId: 'w-main', since: NOW } }),
      p2: crm({ awaiting: { terminalId: 'term-crm', workspaceId: 'w-gone', since: NOW } }),
      p3: bot({ awaiting: { terminalId: null, workspaceId: null, since: NOW } })
    }
  })
  tabs['w-gone'] = new Error('workspace not found')
  // The tab is there: the mark stays; the workspace of crm is gone: its mark goes; the tab of bot unknown: it stays.
  await readiness.sweep(() => [])
  assert.ok(all().p1.awaiting)
  assert.equal(all().p2.awaiting, undefined)
  assert.ok(all().p3.awaiting)
  // The tab of my-shop closed before the enqueue: the mark goes, the verdict is the same ✗ as before — the button returns.
  tabs['w-main'] = ['term-other']
  await readiness.sweep(() => [])
  assert.deepEqual(all().p1, shopVerdict(NOW))
  // 12 hours on: the unknown tab of bot is let go.
  clock = NOW + AWAIT_UNKNOWN_MS + 1
  await readiness.sweep(() => [])
  assert.equal(all().p3.awaiting, undefined)
  // The task the check enqueued: named while the queue has it open, or was read a moment after; let go after it.
  map.set(READINESS_KEY, { version: 2, projects: { p1: shopVerdict(NOW, { preparing: { number: 47, at: clock } }) } })
  clock += PREPARING_SETTLE_MS + 1
  await readiness.sweep((id) => (id === 'p1' ? [47] : null))
  assert.deepEqual(all().p1.preparing, { number: 47, at: clock - PREPARING_SETTLE_MS - 1 })
  await readiness.sweep(() => null)
  assert.ok(all().p1.preparing)
  await readiness.sweep(() => [])
  assert.equal(all().p1.preparing, undefined)
})

test('queue.rule: the section «Рабочее место для ИИ» — the standard, the last check of the project on this computer, what to do with ✗, without the command, an empty project; the exceptions of .agent-queue/', async () => {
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
    assert.ok(text.includes('The last check of this project on this computer: none yet — the project works as before («🤖 Подготовить с ИИ» in the card «Готовность к работе ИИ» of the plugin\'s panel checks it).'))
    assert.ok(
      text.includes(
        "- The queue's settings (`.agent-queue/`) are changed by the owner only — in the plugin's panel —, never through the queue; the exceptions: a task labelled `agent:readiness` («Рабочее место для ИИ», below) may change `.agent-queue/task-rules.md`; while the config of the base branch names no command of the full tests (`tests.full`), that task and the first task of an empty project may write th"
      ),
      text
    )
    assert.ok(text.includes('- If it is ✗: before you enqueue any other task, tell the user that the project is not ready for the work of AI on this computer'))
    assert.ok(text.includes('offer «🤖 Подготовить с ИИ» in the card «Готовность к работе ИИ» of the plugin\'s panel'))
    assert.ok(text.includes('- No command of the full tests in the config of the base branch: no computer takes the project\'s ordinary tasks («ждёт команды тестов»)'))
    // A verdict of this computer with ✗ of the project: its rows in the rule.
    const at = new Date(2026, 11, 15, 14, 32).getTime()
    const verdict: Verdict = {
      at,
      computer: { mark: 'ok', reasons: ['на месте'] },
      mcp: { mark: 'ok', reasons: ['все подключаются'] },
      project: {
        projectId: 'p1',
        name: 'example-shop',
        path: p.main,
        reasons: [
          { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' },
          { mark: 'bad', text: 'Docker не отвечает', source: 'computer' }
        ]
      }
    }
    await running.deactivate()
    running = await mountWorker(worker, { host: mockHost({ storage: storageOf(verdict) as never }) })
    text = await rule()
    const section = text.slice(text.indexOf('## Рабочее место для ИИ'), text.indexOf('## Picture of a task'))
    for (const line of ['15.12.2026 14:32', 'Компьютер ✓ — на месте', 'MCP-серверы ✓ — все подключаются', 'Проект ✗ — ✗ нет подготовки рабочего места; ✗ Docker не отвечает · компьютер'])
      assert.ok(section.includes(line), `${line}\n---\n${section}`)
  } finally {
    await running.deactivate()
    await p.remove()
  }
})

test('queue.enqueue with readiness: true — the issue labelled agent and agent:readiness, the label made once when the repository has none; the card of the project names the task, the wait for «Утверждаю» over', async () => {
  // The worker reads the config of the project from its files; git and gh of the worker's rounds answer nothing.
  worker.deps.sys = { ...quiet, readText: (path: string) => readFile(path, 'utf8').catch(() => null) }
  const p = await project()
  const github = new FakeGitHub()
  const restore = github.install()
  const at = Date.now() - 60_000
  const waiting: Verdict = { ...shopVerdict(at), project: { ...shopVerdict(at).project, name: 'example-shop', path: p.main }, awaiting: { terminalId: 'term-ready', workspaceId: 'w-main', since: at } }
  const running = await mountWorker(worker, {
    host: mockHost({
      storage: storageOf(waiting) as never,
      results: { 'project.list': { projects: [{ id: 'p1', name: 'example-shop', kind: 'git', hostId: 'local', path: p.main }], truncated: false } }
    })
  })
  try {
    const client = new McpClient(worker.running.server!.url)
    await client.initialize()
    const body = '## Готово, когда\n\n- В orca.yaml есть подготовка.\n'
    const made = await client.call('queue.enqueue', { project: p.dir, title: 'Рабочее место для ИИ', body, readiness: true })
    assert.equal(made.isError, false, made.text)
    assert.ok(made.text.includes(`Метка ${LABEL_READINESS}: задачу берут и в проекте, который на компьютере не готов к работе ИИ`), made.text)
    assert.deepEqual(github.created.map((c) => c.labels), [['agent', LABEL_READINESS]])
    assert.ok(github.labels.includes(LABEL_READINESS))
    // #134: the number of the task from the text of the answer.
    const number = issueOf(made.text).number
    assert.equal(issueOf(made.text).url, `https://github.com/${REPO}/issues/${number}`)
    const after = stored(running)!.p1
    assert.equal(after.awaiting, undefined)
    assert.equal(after.preparing?.number, number)
    assert.deepEqual(after.project, waiting.project)
    const creates = () => github.calls.filter((c) => c[0] === 'label' && c[1] === 'create' && c[2] === LABEL_READINESS).length
    assert.equal(creates(), 1)
    // Again: the label is there; an ordinary task has only agent, and names no task in the card.
    await client.call('queue.enqueue', { project: p.dir, title: 'Ещё одна', body, readiness: true })
    assert.equal(creates(), 1)
    await client.call('queue.enqueue', { project: p.dir, title: 'Обычная', body })
    assert.deepEqual(github.created.map((c) => c.labels), [['agent', LABEL_READINESS], ['agent', LABEL_READINESS], ['agent']])
    assert.equal(stored(running)!.p1.preparing?.number, number + 1)
    assert.equal(REPO, 'example-owner/example-shop')
  } finally {
    restore()
    await running.deactivate()
    await p.remove()
  }
})

test('a task agent:readiness merged today — here or by another computer — fixes the reasons «проект» of its project, ✗ and ⚠, when the worker reads the queue; not those «компьютер»; the queue marks the tasks agent:readiness', async () => {
  const now = Date.now()
  const crm: Verdict = { ...shopVerdict(now - 2000), project: { projectId: 'p2', name: 'crm', path: CRM, reasons: [{ mark: 'bad', text: 'нет подготовки', source: 'project' }] } }
  const { gh, running } = await bench(storageOf(shopVerdict(now - 2000), crm))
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
    assert.deepEqual(stored(running)!.p1.project.reasons.map((r) => [r.mark, r.source, r.fixedBy ?? null]), [
      ['bad', 'project', 47],
      ['warn', 'project', 47],
      ['bad', 'computer', null]
    ])
    // crm is another project: not touched.
    assert.deepEqual(stored(running)!.p2, crm)
  } finally {
    await running.deactivate()
  }
})

test('#132 an empty project without the command: the merge that brought the command into its base branch fixes the reasons «проект» here, though its task has no label agent:readiness; the panel gets the base branch with the queue', async () => {
  const now = Date.now()
  const { gh, running } = await bench(storageOf(shopVerdict(now - 60_000, { computer: { mark: 'ok', reasons: ['…'] } })))
  try {
    gh.git = fakeGit({ [SHOP]: configOf('plugin', { tests: undefined }) })
    gh.git.baseFiles[SHOP] = ['README.md', '.agent-queue/config.json']
    gh.byRepo['acme/my-shop'] = [issue(44, 'Каталог', ['agent'])]
    let answer = await running.request('queue.list', { projectId: 'p1' })
    assert.ok(answer.ok, JSON.stringify(answer))
    assert.deepEqual(answer.queue.base, { tests: false, empty: true, only: ['README.md'] })
    assert.ok(stored(running)!.p1.project.reasons.every((r) => r.fixedBy === undefined))
    // #44 merged with the code, the tests and their command.
    gh.git.baseConfig[SHOP] = configOf('plugin')
    gh.git.baseFiles[SHOP] = ['README.md', '.agent-queue/config.json', 'src/app.js']
    gh.byRepo['acme/my-shop'] = []
    gh.pulls = [{ number: 71, mergedAt: new Date(now + 1000).toISOString(), headRefName: 'agent/issue-44', closingIssuesReferences: [{ number: 44 }] }]
    gh.nodes = {
      44: { __typename: 'Issue', number: 44, title: 'Каталог', url: 'https://github.com/acme/my-shop/issues/44', state: 'CLOSED', author: { login: 'owner' }, labels: { nodes: [{ name: 'agent' }] } }
    }
    answer = await running.request('queue.list', { projectId: 'p1' })
    assert.ok(answer.ok, JSON.stringify(answer))
    assert.deepEqual(answer.queue.base, { tests: true, empty: false, only: [] })
    assert.deepEqual(stored(running)!.p1.project.reasons.map((r) => [r.source, r.fixedBy ?? null]), [
      ['project', 44],
      ['project', 44],
      ['computer', null]
    ])
  } finally {
    await running.deactivate()
  }
})

test('#144, пункт 13: the setup approved in the panel — «Сведения плагина» say so and SKIP_RULE takes no skip before it and no setupRunPolicy for a ✗; a new verdict with that ✗ holds no task after the consent, a skip after the consent holds them', async () => {
  const at = new Date(2026, 11, 22, 15, 4).getTime()
  const skip = { mark: '✗', text: 'Orca здесь не запускает подготовку: пропустила её у задачи #44 22.12.2026 09:16 (в orca.yaml она есть). Проверьте в настройках проекта в Orca, что подготовка запускается', source: 'компьютер' }
  const verdict = { computer: { mark: '✓', reasons: ['на месте'] }, mcp: { mark: '✓', reasons: ['на месте'] }, project: { project: SHOP, mark: '✗', reasons: [skip] } }
  const without = await bench()
  try {
    const brief = await without.client.call('queue.readiness', { project: SHOP })
    assert.ok(brief.text.includes('- Подготовка одобрена в панели Agent Queue на этом компьютере: нет\n'), brief.text)
    assert.ok(SKIP_RULE.includes('Подготовка одобрена в панели Agent Queue на этом компьютере («Сведения плагина») — плагин сам запускает подготовку каждого рабочего места командой Orca (--setup run): тогда ни setupRunPolicy, ни пропуск подготовки до одобрения — не ✗ и не ⚠; ✗ — только пропуск после одобрения.'))
    // No consent: the ✗ holds the tasks.
    const saved = await without.client.call('queue.readiness', { project: SHOP, verdict })
    assert.ok(saved.text.includes('Задачи my-shop на этом компьютере не берутся'), saved.text)
  } finally {
    await without.running.deactivate()
  }
  const approved = await bench({ 'setup-approved': { p1: { at } } })
  try {
    const brief = await approved.client.call('queue.readiness', { project: SHOP })
    assert.ok(
      brief.text.includes(
        `- Подготовка одобрена в панели Agent Queue на этом компьютере: да, ${whenText(at)} — плагин сам запускает подготовку каждого рабочего места командой Orca (--setup run): setupRunPolicy и пропуск до одобрения — не ✗\n`
      ),
      brief.text
    )
    // The verdict is kept as the agent wrote it; it holds no task after the consent.
    const saved = await approved.client.call('queue.readiness', { project: SHOP, verdict })
    assert.equal(saved.isError, false, saved.text)
    assert.ok(saved.text.includes('Задачи my-shop итог не держит.'), saved.text)
    assert.equal(stored(approved.running)!.p1.project.reasons.length, 1)
  } finally {
    await approved.running.deactivate()
  }
  const after = await bench({ 'setup-approved': { p1: { at, skipped: { number: 46, at: at + 60_000 } } } })
  try {
    const brief = await after.client.call('queue.readiness', { project: SHOP })
    assert.ok(brief.text.includes(`; Orca всё равно пропустила подготовку у задачи #46 (${whenText(at + 60_000)}) — это ✗\n`), brief.text)
    const saved = await after.client.call('queue.readiness', { project: SHOP, verdict })
    assert.ok(saved.text.includes('Задачи my-shop на этом компьютере не берутся'), saved.text)
  } finally {
    await after.running.deactivate()
  }
})
