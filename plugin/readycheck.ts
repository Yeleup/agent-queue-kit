// «Готовность к работе ИИ» on the worker's side (task #125, the owner's decision of 15.12.2026 — variant Б «Проверяет
// агент»: the plugin itself checks neither the computer nor the projects, only on a press of the owner an agent does;
// one project per check since task #132, the owner's decision of 16.12.2026):
//
//   - «🤖 Подготовить с ИИ» / «Проверить снова» of the card (`queue.readinessCheck`): a new tab in the main checkout of
//     the project picked in the panel, with the project's agent «Делает задачи» (Claude by default, with its model and
//     effort — the hook agent.launch.before, plugin/launch.ts) and a short prompt naming the project: check through
//     `queue.readiness` and follow its order. The tab is kept (READINESS_LAUNCH) for the mark of the wait for «Утверждаю»;
//   - `queue.readiness` of the MCP server without `verdict`: the order of the conversation (check → save the verdict at
//     once → one picture «Рабочее место для ИИ · <проект>» of what changes on this computer and in the project → one
//     «Утверждаю» → the changes of the computer, the task, the verdict again), the list of the checks, what the plugin
//     knows of that project only — its main checkout, the agents of its settings, whether orca.yaml of the main checkout
//     has a setup, the last event of the setup of its task here — Orca's line «Setup finished» the plugin read in the
//     terminal of its agent, or the setup Orca skipped (task #138) —, the command of the full tests in the config of
//     its base branch, an open task agent:readiness — and the standard «Рабочее место для ИИ»; the check of the setup
//     says ✗ «Orca здесь не запускает подготовку» only by those facts or by the project's setting in Orca, never by a
//     guess from Orca's code (SKIP_RULE); Orca's hooks of the project's agent «Делает задачи» off or not installed are a
//     ⚠ of «Компьютер», turned on after «Утверждаю» (task #153, hooksCheck); with `verdict`: the verdict of that project
//     checked and kept in the plugin's storage with the time of the check (plugin/readiness.ts) — the other projects'
//     verdicts stay —, which the panel shows at once; `awaiting: true` marks that the agent waits for «Утверждаю» on its
//     picture;
//   - the setup approved in the panel on this computer (task #144, plugin/consent.ts): «Сведения плагина» say so, and
//     SKIP_RULE takes neither the project's `setupRunPolicy` nor a skip before the consent for a ✗ — the plugin runs the
//     setup of each workspace itself (`--setup run`); a skip after the consent is a ✗ as before;
//   - the mark of the wait goes with the enqueue of the task (`enqueued`, from `queue.enqueue` with `readiness: true`),
//     a verdict saved again without it, or the tab of the check closed before (`sweep`, after each read of the queues).
//
// The whole order reaches the agent of the check from this tool, not from the text of `queue.rule`.
import { CONFIG_PATH, configProblems, formOf, type Json } from './config.ts'
import type { Launches } from './launch.ts'
import { continues } from './models.ts'
import { AGENTS, orcaSetup, waitsInYaml } from './project.ts'
import type { ProjectRef } from './protocol.ts'
import { baseState, connection } from './queue.ts'
import {
  LABEL_READINESS,
  PREPARING_SETTLE_MS,
  REASON_MAX,
  STANDARD,
  TASK_RULES,
  holding,
  parseVerdict,
  pathKey,
  preparingBy,
  readVerdict,
  readVerdicts,
  setupEventOf,
  setupSeenKey,
  updateVerdict,
  updateVerdicts,
  verdictLines,
  whenText,
  type QueueProject,
  type Reason,
  type SetupEvent,
  type Verdict
} from './readiness.ts'
import { QueueError } from './run.ts'
import { readApproval, withConsent, type SetupApproval } from './consent.ts'
import type { Sys } from './sys.ts'
import type { Host } from './take.ts'

/** The prompt of the agent of the check of a project (the picture of #132). */
export const readinessPrompt = (name: string): string =>
  `Плагин Agent Queue: проверь, готов ли этот компьютер и проект ${name} к работе ИИ. Вызови queue.readiness и следуй его порядку.`

/** The key of the last check the panel started for a project: its tab in the workspace of the main checkout. */
export const READINESS_LAUNCH = (projectId: string): string => `readiness-check:${projectId}`

/** How long the mark of the wait for «Утверждаю» stays when the plugin does not know the agent's tab (the agent was not
 *  started by the card): then nothing tells that the tab was closed. */
export const AWAIT_UNKNOWN_MS = 12 * 3600_000

/** The CLI of Orca as the agents call it: never a bare `orca` (on Linux outside an Orca terminal that is GNOME's screen
 *  reader). */
const ORCA = '"${ORCA_CLI_COMMAND:-orca-ide}"'

/** The order of the conversation of the agent of the check (the picture of #132, steps 3–9). */
export const ORDER: readonly string[] = [
  'До начала: боевые серверы не проверяй и на них не заходи; значения .env и данные баз не выводи, в итог, на картину и в задачи не пиши. Файлы проекта не меняй: их меняет задача.',
  'Проверь этот компьютер и этот проект по списку «Что проверить» — только этот проект, другие проекты очереди не проверяй. Сбой компьютера, который мешает проекту, — ✗ в строке «Проект» с источником «компьютер» («… · компьютер»). MCP-сервер, который смотрит в основную копию, когда .agent-queue/task-rules.md проекта называет это задуманным, — ⚠ «так задумано» (intended: true): исправлять его не надо.',
  'Сразу сохрани итог: queue.readiness с verdict (формат ниже) — панель Agent Queue покажет его в карточке проекта; новый итог заменяет прежний итог этого проекта. Покажи владельцу итог таблицей: «Компьютер», «MCP-серверы», «Проект» — ✓, ⚠ или ✗ и причина.',
  'Открыта задача проекта с меткой agent:readiness (сведения плагина ниже) — новой картины нет: скажи владельцу, что проект готовит задача #N, и закончи.',
  'Есть что менять на компьютере или в проекте — сделай одну картину «Рабочее место для ИИ · <проект>» по правилу очереди (queue.rule с основной копией проекта) с блоками: «Нашёл» — строки итога со ✓, ⚠ и ✗; «На этом компьютере сделаю сам» — каждое изменение отдельной строкой (плагины и MCP-серверы Claude Code, настройки Orca, крючки агентов Orca), что затронет другие проекты — сказано; «Сделайте вы» — что требует пароля, sudo или входа (вход gh, запуск Docker); «Задача проекту» — по стандарту ниже только то, чего проекту не хватает: было → станет, для .agent-queue/task-rules.md — сам предлагаемый текст, и «Готово, когда».',
  'Опубликовав картину, сохрани итог снова с awaiting: true — карточка покажет, что ты ждёшь «Утверждаю». До «Утверждаю» на компьютере ничего не меняй и задач не ставь. «Есть правки» — новая версия картины и снова «Утверждаю».',
  `Одно «Утверждаю» на всё: сделай ровно перечисленные изменения компьютера — и никаких других; затем, если на картине есть задача, сверка (queue.review) и queue.enqueue с readiness: true — у задачи будет метка ${LABEL_READINESS}: её берут и в проекте с ✗ и без команды тестов, ей можно менять ${TASK_RULES} и, пока в конфиге базовой ветки нет команды полных тестов, вписать её в tests.full. В конце проверь снова изменённое и сохрани итог (без awaiting).`,
  'Нечего менять или только «Сделайте вы» — картины нет: скажи словами в чате, что сделать владельцу, и проверь снова, когда он скажет.',
  'Картину не опубликовать — скажи владельцу почему; итог уже сохранён, на компьютере ничего не меняй и задач не ставь.'
]

/**
 * When the check may say ✗ «Orca здесь не запускает подготовку» (task #138): only by facts — the project's setting in
 * Orca, or a skip of the setup the plugin itself saw in a task of the project («Сведения плагина»); never by what an
 * agent makes of Orca's code, its logs or its list of approvals (a check of 18.12.2026 held a project's tasks by such a
 * guess, and Orca had run that setup all along).
 */
export const SKIP_RULE =
  '✗ «Orca здесь не запускает подготовку» — только в двух случаях: у проекта в Orca setupRunPolicy не run-by-default (в причине — что поменять в настройках проекта в Orca; явно заданную политику не run-by-default отсутствие истории задач не отменяет) или в «Сведениях плагина» записано, что Orca пропустила подготовку задачи этого проекта (тогда причина называет номер задачи и время из «Сведений плагина» и советует проверить в настройках проекта в Orca, что подготовка запускается, например: «Orca здесь не запускает подготовку: пропустила её у задачи #N <время> (в orca.yaml она есть). Проверьте в настройках проекта в Orca, что подготовка запускается»); обе причины — с источником «компьютер». Подготовка одобрена в панели Agent Queue на этом компьютере («Сведения плагина») — плагин сам запускает подготовку каждого рабочего места командой Orca (--setup run): тогда ни setupRunPolicy, ни пропуск подготовки до одобрения — не ✗ и не ⚠; ✗ — только пропуск после одобрения. Выводы о поведении Orca по её коду, журналам и списку одобрений — не причина ✗ и ⚠; нет сведений о подготовке на этом компьютере — не ✗'

/** One check of the agent: where, what, and what follows when it does not hold. */
export type Check = { where: string; what: string; otherwise: string }

/** What the agent checks in any project (the table of the picture); the whole list of a project — `checksOf`. */
export const CHECKS: readonly Check[] = [
  {
    where: 'Компьютер',
    what: 'git; gh найден и вошёл в GitHub; агент «Делает задачи» этого проекта найден; Claude Code уже прошёл первый запуск (тема, вход); Docker отвечает — когда в основной копии проекта есть файл Compose',
    otherwise: '✗ в строке «Проект», если это мешает проекту: «… · компьютер»'
  },
  { where: 'Компьютер', what: 'Проверяющий «Сверяет задачу с картиной» из настроек этого проекта найден', otherwise: '⚠ — сверка картины не запустится' },
  {
    where: 'MCP-серверы',
    what: 'Каждый сервер подключается в основной копии этого проекта (claude mcp list), откуда бы он ни был: плагин Claude Code, настройки пользователя, .mcp.json',
    otherwise: '⚠ — с тем, откуда сервер и как исправить'
  },
  {
    where: 'Проект',
    what: 'В конфиге базовой ветки есть команда полных тестов (tests.full), и тесты проекта есть',
    otherwise: '✗ «Нет команды тестов — задачи не берутся»'
  },
  { where: 'Проект', what: 'В orca.yaml базовой ветки есть scripts.setup и setupAgentStartupPolicy: wait-for-setup', otherwise: '✗ «Нет подготовки рабочего места»' },
  {
    where: 'Проект',
    what: `Orca на этом компьютере берёт подготовку из orca.yaml (настройки проекта в Orca: ${ORCA} repo show --repo <основная копия> --json, поле hookSettings, его setupRunPolicy)`,
    otherwise: SKIP_RULE
  },
  {
    where: 'Проект',
    what: 'Подготовка даёт рабочему месту свой .env, свою базу для тестов (или тесты в одноразовых контейнерах со своей базой) и свои зависимости — по скрипту подготовки, Makefile и настройкам тестов',
    otherwise: '✗ «Тесты рабочего места идут в базу основной копии»'
  },
  {
    where: 'Проект',
    what: 'MCP-серверы в .mcp.json и .codex/config.toml, запущенные из рабочего места, смотрят в его код и базу. Если сервер смотрит в основную копию и это записано в task-rules как задуманное — «так задумано»',
    otherwise: '⚠ «MCP-сервер смотрит в основную копию» или ⚠ «так задумано» — без задачи'
  },
  { where: 'Проект', what: 'Есть CLAUDE.md и AGENTS.md: что это за проект, как его собрать и проверить', otherwise: '⚠ «Нет CLAUDE.md и AGENTS.md»' },
  { where: 'Проект', what: `Есть ${TASK_RULES} — правила рабочего места для агента задачи`, otherwise: '⚠ «Нет правил для агента задачи»' }
]

/** The agent «Делает задачи» of a project as the checks name it: its id in Orca and its name in the form. */
type Agent = { id: string; label: string }

/**
 * The reason of the ⚠ «Компьютер» when Orca's hooks of the agent are off or not installed (task #153). Without them Orca
 * reads the agent's state from its terminal (OSC 7501), if at all, and does not know its session. Going on in the same
 * chat is promised only for an agent whose session the plugin continues (plugin/models.ts, `continues`), and only when
 * Orca knows it.
 */
export const hooksReason = (agent: Agent, state: 'off' | 'missing'): string =>
  `Крючки Orca для ${agent.label} ${state === 'off' ? 'выключены' : 'не стоят'}: ${
    continues(agent.id)
      ? 'после обрыва связи агент начнёт разговор заново. С крючками продолжит тот же разговор, если Orca знает его номер'
      : 'Orca хуже видит, работает агент, ждёт ответа или закончил'
  }`

/**
 * The check of Orca's hooks of the project's agent (task #153): since Orca 1.4.320 a new profile gets them only after a
 * choice in its setup. The row of the agent decides, not `enabled` alone, which stays true when the hooks are on for
 * other agents only or their install failed for this one; an agent Orca lists no row for (OpenCode has a plugin) goes by
 * `enabled`.
 */
export function hooksCheck(agent: Agent): Check {
  return {
    where: 'Компьютер',
    what: `Крючки агентов Orca стоят у агента «Делает задачи» этого проекта (${agent.label}): ${ORCA} agent hooks status --json — в result поле enabled — true, а в statuses у строки с agent "${agent.id}" state — "installed" (такой строки нет — смотри только enabled). Стоят — замечания нет. Orca не знает этой команды («Unknown command») — проверку пропусти: это не ✗ и не ⚠`,
    otherwise: [
      `⚠ в строке «Компьютер», не ✗: «${hooksReason(agent, 'off')}» (enabled — true и skipReason не "hooks_disabled" — вместо «выключены» пиши «не стоят»)`,
      ...(continues(agent.id) ? [] : [`Про разговор после обрыва связи ничего не обещай: плагин и с крючками запускает ${agent.label} заново с его заданием`]),
      `На картине в блоке «На этом компьютере сделаю сам» — отдельная строка: включить крючки агентов Orca командой ${ORCA} agent hooks on — для всех агентов и проектов этого компьютера, Orca допишет их в настройки агентов. До «Утверждаю» не включай, после — включи и проверь состояние снова. skipReason "agent_disabled" — агент выключен в настройках Orca, и команда его крючки не поставит: включить его — строка в «Сделайте вы»`
    ].join('. ')
  }
}

/** The checks of a project: those of the computer — with the hooks of its agent —, then the others. */
export const checksOf = (agent: Agent): Check[] => {
  const computer = CHECKS.filter((c) => c.where === 'Компьютер')
  return [...computer, hooksCheck(agent), ...CHECKS.filter((c) => !computer.includes(c))]
}

/** A project of the queue as the plugin knows it on this computer. */
export type ProjectInfo = QueueProject & {
  queue: 'plugin' | 'kit' | 'invalid'
  repo: string | null
  agent: { id: string; label: string; command: string; model: string | null; effort: string | null }
  reviewer: { id: string; label: string; command: string; model: string | null; effort: string | null }
  /** orca.yaml of the main checkout: its `scripts.setup`, its `setupAgentStartupPolicy: wait-for-setup`. */
  setup: { file: boolean; script: boolean; waits: boolean }
  /** The last event of the setup of a task of the project here (task #138): the plugin saw Orca's line «Setup finished»
   *  in the terminal of its agent, or saw that Orca skipped the setup orca.yaml asks for; null — no such event. */
  seen: SetupEvent | null
  /** The owner's consent to the setup of the project on this computer (task #144); null — not given here. */
  approval: SetupApproval | null
}

/** «подготовка одобрена в панели» of «Сведения плагина» (task #144). */
export function approvalLine(approval: SetupApproval | null): string {
  if (approval === null) return 'нет'
  const after = approval.skipped ? `; Orca всё равно пропустила подготовку у задачи #${approval.skipped.number} (${whenText(approval.skipped.at)}) — это ✗` : ''
  return `да, ${whenText(approval.at)} — плагин сам запускает подготовку каждого рабочего места командой Orca (--setup run): setupRunPolicy и пропуск до одобрения — не ✗${after}`
}

/** «подготовка на этом компьютере» of «Сведения плагина» (task #138): the last event of the setup of a task of the
 *  project here — passed, skipped by Orca —, or none. */
export function setupLine(event: SetupEvent | null): string {
  if (event === null) return 'нет сведений — подготовку проверит первая задача; это не ✗'
  if (event.state === 'passed') return `прошла (плагин видел строку Orca «Setup finished» у задачи #${event.number}, ${whenText(event.at)})`
  return `Orca пропустила у задачи #${event.number} (${whenText(event.at)}): в orca.yaml есть setup и wait-for-setup, агент стартовал без подготовки`
}

/** The tab of a check the card started: the agent's terminal in the workspace of the main checkout. */
type LaunchRecord = { terminalId: string; workspaceId: string; at: number }

const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))
const agentOf = (id: string, model: string | null, effort: string | null) => {
  const known = AGENTS.find((a) => a.id === id)
  return { id, label: known?.label ?? id, command: known?.commands[0] ?? id, model, effort }
}
const isObject = (v: unknown): v is Record<string, unknown> => v !== null && typeof v === 'object' && !Array.isArray(v)

export type ReadinessDeps = {
  orca: Host
  sys: Sys
  now(): number
  launches: Launches
  /** The git projects of Orca on this computer (the worker's list). */
  projects(): Promise<ProjectRef[]>
  /** The open tasks agent:readiness of a project, by the worker's last read of its queue; null when it was not read. */
  openReadiness?(projectId: string): number[] | null
  /** A verdict or its marks changed: the worker reads the queues soon (the card shows the task enqueued). */
  changed?(): void
}

export class Readiness {
  private count = 0
  constructor(private readonly deps: ReadinessDeps) {}

  /** The projects of the queue of this Orca: the git projects of this computer with .agent-queue/config.json. */
  async queueProjects(): Promise<ProjectInfo[]> {
    const out: ProjectInfo[] = []
    for (const p of await this.deps.projects()) {
      const info = await this.info(p)
      if (info !== null) out.push(info)
    }
    return out
  }

  /** One project of the queue as the plugin knows it here; null when it is not connected. */
  private async info(p: ProjectRef): Promise<ProjectInfo | null> {
    const connected = await connection(this.deps.sys, p)
    if (connected.status === 'none') return null
    const main = p.path.replace(/[\\/]+$/, '')
    const text = await this.deps.sys.readText(`${main}/${CONFIG_PATH}`)
    let values = formOf({}).values
    try {
      if (text !== null && configProblems(text).length === 0) values = formOf(JSON.parse(text) as Json).values
    } catch {
      // A config that is not JSON: the defaults, the project is «invalid».
    }
    const yaml = await this.deps.sys.readText(`${main}/orca.yaml`)
    const seen = setupEventOf(await this.deps.orca.storage.get(setupSeenKey(p.id)).catch(() => null))
    return {
      id: p.id,
      name: p.name,
      path: p.path,
      queue: connected.status,
      repo: connected.status === 'invalid' ? null : connected.repo,
      agent: agentOf(values.agent, values.model, values.effort),
      reviewer: agentOf(values.reviewAgent, values.reviewModel, values.reviewEffort),
      setup: {
        file: yaml !== null,
        script: yaml !== null && (orcaSetup(yaml) ?? '').trim() !== '',
        waits: yaml !== null && waitsInYaml(yaml)
      },
      seen,
      approval: await readApproval(this.deps.orca.storage, p.id)
    }
  }

  /**
   * The project of the queue a working directory belongs to: the one whose main checkout it is, or whose worktree (git's
   * common directory). A refusal when it is none of the queue of this Orca: the check is of one project.
   */
  async projectOf(dir: string): Promise<ProjectInfo> {
    const platform = this.deps.sys.platform
    const projects = await this.queueProjects()
    const key = pathKey(dir, platform)
    let found = projects.find((p) => pathKey(p.path, platform) === key)
    if (!found) {
      const common = await this.deps.sys.run('git', ['rev-parse', '--path-format=absolute', '--git-common-dir'], { cwd: dir, timeoutMs: 30_000 }).catch(() => null)
      const main = common && common.code === 0 ? common.stdout.trim().replace(/[\\/]+\.git[\\/]*$/, '') : null
      if (main) found = projects.find((p) => pathKey(p.path, platform) === pathKey(main, platform))
    }
    if (!found) {
      throw new QueueError(
        `${dir} — не основная копия проекта очереди этой Orca: проверка готовности — одного проекта, выбранного в панели Agent Queue; вызови queue.readiness с основной копией этого проекта`
      )
    }
    return found
  }

  /** The verdict of a project on this computer; null when it was not checked here. */
  verdict(projectId: string): Promise<Verdict | null> {
    return readVerdict(this.deps.orca.storage, projectId)
  }

  /** The verdict of the last check of a project on this computer by its main checkout; null when it was not checked. */
  async rowOf(main: string): Promise<Verdict | null> {
    const key = pathKey(main, this.deps.sys.platform)
    const all = await readVerdicts(this.deps.orca.storage)
    return Object.values(all).find((v) => pathKey(v.project.path, this.deps.sys.platform) === key) ?? null
  }

  /** The answer of `queue.readiness` without `verdict`: the order, the checks, what the plugin knows of the project,
   *  the standard. */
  async brief(dir: string): Promise<{ text: string; project: ProjectInfo }> {
    const p = await this.projectOf(dir)
    const verdict = await this.verdict(p.id)
    const base = await baseState(this.deps.sys, p.path.replace(/[\\/]+$/, ''), false).catch(() => null)
    const open = this.deps.openReadiness?.(p.id) ?? null
    const lines: string[] = [
      `# Готовность к работе ИИ: этот компьютер и проект ${p.name}`,
      '',
      `Проверку попросил владелец кнопкой в карточке «Готовность к работе ИИ» панели Agent Queue — для проекта ${p.name}; ты в ${dir}. Сам плагин ничего не проверяет: проверяешь ты, по порядку ниже, итог сохраняешь этим же инструментом. Итог — этого проекта на этом компьютере: у другого проекта и у другого компьютера свой.`,
      '',
      '## Порядок разговора',
      '',
      ...ORDER.map((line, i) => `${i + 1}. ${line}`),
      '',
      '## Что проверить',
      '',
      ...checksOf(p.agent).map((c) => `- ${c.where}: ${c.what}. Если нет — ${c.otherwise}.`),
      '',
      `✗ держит задачи проекта на этом компьютере, кроме задач с меткой ${LABEL_READINESS}; ⚠ — нет. Причины проекта (источник «проект») — ✗ и ⚠, кроме «так задумано», — снимает слияние его задачи с меткой ${LABEL_READINESS}; ✗ и ⚠ «· компьютер» и строки «Компьютер» и «MCP-серверы» — только новая проверка. Значения .env не выводи и в итог не пиши, боевые серверы не проверяй.`,
      '',
      '## Сведения плагина',
      ''
    ]
    const queue = p.queue === 'plugin' ? 'ведёт плагин' : p.queue === 'kit' ? 'ведёт bash-кит' : 'конфиг очереди не проходит проверку'
    const agent = [p.agent.label, p.agent.model, p.agent.effort].filter((x): x is string => x !== null).join(' · ')
    const reviewer = [p.reviewer.label, p.reviewer.model, p.reviewer.effort].filter((x): x is string => x !== null).join(' · ')
    const yaml = !p.setup.file
      ? 'нет orca.yaml'
      : `scripts.setup — ${p.setup.script ? 'есть' : 'нет'}, setupAgentStartupPolicy: wait-for-setup — ${p.setup.waits ? 'есть' : 'нет'}`
    const seen = setupLine(p.seen)
    lines.push(
      `- Проект ${p.name} — основная копия ${p.path}; ${queue}${p.repo ? `, ${p.repo}` : ''}`,
      `- «Делает задачи»: ${agent} (команда ${p.agent.command}); «Сверяет задачу с картиной»: ${reviewer} (команда ${p.reviewer.command})`,
      `- orca.yaml основной копии: ${yaml}; подготовка на этом компьютере: ${seen}`,
      `- Подготовка одобрена в панели Agent Queue на этом компьютере: ${approvalLine(p.approval)}`,
      `- Команда полных тестов в конфиге базовой ветки: ${base === null ? 'нет сведений' : base.tests ? 'есть' : base.empty ? 'нет — проект пустой: тесты и рабочее место подготовит первая задача вместе с кодом, картина подготовки не нужна' : 'нет — обычные задачи проекта не берутся, задача на картине заводит тесты и вписывает их команду'}`,
      `- Открытая задача с меткой ${LABEL_READINESS}: ${open === null ? 'очередь ещё не прочитана — посмотри queue.list' : open.length === 0 ? 'нет' : open.map((n) => `#${n}`).join(', ')}`
    )
    lines.push('', '## Стандарт «Рабочее место для ИИ» — что делает задача на подготовку', '', ...STANDARD.map((s, i) => `${i + 1}. ${s}`), '')
    lines.push(
      '## Итог: queue.readiness с verdict',
      '',
      '```json',
      '{"computer": {"mark": "✓", "reasons": ["…"]},',
      ' "mcp": {"mark": "⚠", "reasons": ["…"]},',
      ' "project": {"mark": "✗",',
      '   "reasons": [{"mark": "✗", "text": "…", "source": "проект"}, {"mark": "✗", "text": "Docker не отвечает", "source": "компьютер"}, {"mark": "⚠", "text": "…", "source": "проект", "intended": true}]},',
      ' "awaiting": false}',
      '```',
      '',
      `- «Компьютер» и «MCP-серверы»: ✓, ⚠ или ✗ и одна или несколько причин (у ✓ — что проверено и что исправлено) — в объёме этого проекта.`,
      `- project — строка «Проект» только этого проекта: у каждой причины свой вид («✗» или «⚠») и свой источник: «проект» или «компьютер»; у ⚠ — intended: true, если так задумано. Строка — ✗, пока у неё есть причина ✗; у ✓ причин нет. Строка другого проекта не принимается.`,
      `- awaiting: true — только пока ты ждёшь «Утверждаю» по опубликованной картине.`,
      `- Каждая причина — до ${REASON_MAX} знаков (лимит на каждую), без значений .env и данных проектов: имён, телефонов, текстов сообщений, токенов.`,
      ''
    )
    lines.push(`## Итог прошлой проверки ${p.name} на этом компьютере`, '')
    if (verdict === null) lines.push('Ещё не проверялся.')
    else lines.push(`${whenText(verdict.at)}:`, ...verdictLines(verdict).map((l) => `- ${l}`))
    return { text: lines.join('\n'), project: p }
  }

  /** `queue.readiness` with `verdict`: checked against the project of `dir` and kept with the time now; the verdicts of
   *  the other projects stay. `awaiting: true` — the agent waits for «Утверждаю» on its picture. */
  async save(dir: string, input: unknown): Promise<{ verdict: Verdict; project: ProjectInfo; held: Reason[] } | { problems: string[] }> {
    const project = await this.projectOf(dir)
    const parsed = parseVerdict(input, project, this.deps.now(), this.deps.sys.platform)
    if ('problems' in parsed) return parsed
    let verdict = parsed.verdict
    if (isObject(input) && input.awaiting === true) {
      const launched = await this.deps.orca.storage.get(READINESS_LAUNCH(project.id)).catch(() => null)
      const record = isObject(launched) && typeof launched.terminalId === 'string' && typeof launched.workspaceId === 'string' ? (launched as LaunchRecord) : null
      verdict = { ...verdict, awaiting: { terminalId: record?.terminalId ?? null, workspaceId: record?.workspaceId ?? null, since: verdict.at } }
    }
    await updateVerdict(this.deps.orca.storage, project.id, (before) => {
      // The task the check enqueued before stays named until the queue no longer has it open.
      const preparing = before?.preparing
      return preparing ? { ...verdict, preparing } : verdict
    })
    this.deps.orca.log(`the readiness of ${project.name} on this computer was checked${verdict.awaiting ? ': its agent waits for «Утверждаю»' : ''}`)
    this.deps.changed?.()
    // What holds the project's tasks, as the rounds take it: after the consent (task #144) not a skip before it.
    return { verdict, project, held: holding(withConsent(verdict, project.approval)) }
  }

  /** `queue.enqueue` with `readiness: true` made task #number in the project of `main`: the card names it, the mark of the
   *  wait goes. Nothing when the project has no verdict here. */
  async enqueued(main: string, number: number): Promise<void> {
    const key = pathKey(main, this.deps.sys.platform)
    const project = (await this.queueProjects()).find((p) => pathKey(p.path, this.deps.sys.platform) === key)
    if (!project) return
    if (await preparingBy(this.deps.orca.storage, project.id, number, this.deps.now())) this.deps.changed?.()
  }

  /**
   * After a read of the queues: the mark of the wait for «Утверждаю» goes when the agent's tab is no longer there (Orca
   * lists the terminals of the workspace of the main checkout, and the tab is not among them), or — a tab the plugin does
   * not know — after AWAIT_UNKNOWN_MS; the task the check enqueued is no longer named once the queue has it no more open.
   */
  async sweep(open: (projectId: string) => number[] | null): Promise<void> {
    const all = await readVerdicts(this.deps.orca.storage)
    const now = this.deps.now()
    const gone = new Set<string>()
    for (const [id, v] of Object.entries(all)) {
      const a = v.awaiting
      if (!a) continue
      if (a.terminalId === null || a.workspaceId === null) {
        if (now - a.since > AWAIT_UNKNOWN_MS) gone.add(id)
        continue
      }
      try {
        const { terminals, truncated } = await this.deps.orca.host.call('terminal.list', { workspaceId: a.workspaceId })
        if (!terminals.some((t) => t.id === a.terminalId) && !truncated) gone.add(id)
      } catch (error) {
        // The workspace of the main checkout is gone with the tab: the mark goes too; any other failure keeps it.
        const message = reason(error)
        if (/not.?found|no workspace|unknown workspace/i.test(message)) gone.add(id)
        else this.deps.orca.log(`terminal.list for the readiness check of ${v.project.name}: ${message}`)
      }
    }
    // A task just enqueued may be missing from a list GitHub gave a moment after: it is let go a few minutes later.
    const done = Object.entries(all)
      .filter(([id, v]) => v.preparing && now - v.preparing.at > PREPARING_SETTLE_MS && !(open(id) ?? [v.preparing.number]).includes(v.preparing.number))
      .map(([id]) => id)
    if (gone.size === 0 && done.length === 0) return
    await updateVerdicts(this.deps.orca.storage, (current) => {
      const out = { ...current }
      for (const id of gone) {
        if (!out[id]?.awaiting) continue
        const { awaiting: _awaiting, ...rest } = out[id]
        out[id] = rest
      }
      for (const id of done) {
        if (!out[id]?.preparing) continue
        const { preparing: _preparing, ...rest } = out[id]
        out[id] = rest
      }
      return out
    })
    for (const id of gone) this.deps.orca.log(`the tab of the readiness check of ${all[id].project.name} was closed before its task was enqueued: the wait for «Утверждаю» is over`)
  }

  /**
   * «🤖 Подготовить с ИИ» / «Проверить снова»: a new tab in the main checkout of the project with its agent «Делает
   * задачи» (its model and effort through the hook agent.launch.before) and the short prompt naming the project; Orca
   * shows it. The tab is kept for the mark of the wait. An error when Orca has no workspace of the main checkout or
   * refuses the launch.
   */
  async launch(project: ProjectRef): Promise<{ opened: boolean; terminalId: string }> {
    const { workspaces } = await this.deps.orca.host.call('workspace.list', {})
    const key = pathKey(project.path, this.deps.sys.platform)
    const main = workspaces.find((w) => w.projectId === project.id && (w.hostId === null || w.hostId === 'local') && pathKey(w.path, this.deps.sys.platform) === key)
    if (!main) throw Object.assign(new Error(`в Orca нет рабочего места основной копии ${project.name} (${project.path})`), { code: 'no-workspace' })
    const info = await this.info(project)
    const agent = info?.agent ?? agentOf('claude', null, null)
    const drop = this.deps.launches.expect(`readiness ${++this.count}`, { agent: agent.id, model: agent.model, effort: agent.effort }, { workspaceId: main.id, path: main.path })
    let terminalId: string
    try {
      terminalId = (await this.deps.orca.host.call('agent.launch', { workspaceId: main.id, agent: agent.id, prompt: readinessPrompt(project.name) })).terminalId
    } catch (error) {
      drop()
      throw error
    }
    const record: LaunchRecord = { terminalId, workspaceId: main.id, at: this.deps.now() }
    await this.deps.orca.storage.set(READINESS_LAUNCH(project.id), record as never).catch((error: unknown) => this.deps.orca.log(`the tab of the readiness check was not kept: ${reason(error)}`))
    let opened = false
    try {
      opened = (await this.deps.orca.host.call('terminal.focus', { terminalId })).focused === true
    } catch (error) {
      this.deps.orca.log(`terminal.focus of the readiness check: ${reason(error)}`)
    }
    if (!opened) {
      await this.deps.orca.host.call('workspace.open', { workspaceId: main.id }).catch((error: unknown) => this.deps.orca.log(`workspace.open of the readiness check: ${reason(error)}`))
    }
    return { opened: true, terminalId }
  }
}
