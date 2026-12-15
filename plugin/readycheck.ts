// «Готовность к работе ИИ» on the worker's side (task #125, the owner's decision of 15.12.2026 — variant Б «Проверяет
// агент»: the plugin itself checks neither the computer nor the projects, only on a press of the owner an agent does):
//
//   - «Проверить с агентом» of the panel (`queue.readinessCheck`): a new tab in the main checkout of the project picked
//     in the panel, with the project's agent «Делает задачи» (Claude by default, with its model and effort — the hook
//     agent.launch.before, plugin/launch.ts) and a short prompt: check through `queue.readiness` and follow its order;
//   - `queue.readiness` of the MCP server without `verdict`: the order of the conversation, the list of the checks (the
//     table «Что проверяет агент» of the picture), what the plugin knows — the projects of the queue of this Orca, their
//     main checkouts, the agents of their settings, whether orca.yaml of the main checkout has a setup, whether the
//     plugin saw Orca's line «Setup finished» in the terminal of an agent of a task of the project here (only that is
//     «прошла»; otherwise «нет сведений») — and the standard «Рабочее место для ИИ»; with `verdict`: the verdict checked
//     and kept in the plugin's storage with the time of the check (plugin/readiness.ts), which the panel shows at once.
//
// The whole order reaches the agent of the check from this tool, not from the text of `queue.rule`.
import { CONFIG_PATH, configProblems, formOf, type Json } from './config.ts'
import type { Launches } from './launch.ts'
import { AGENTS, orcaSetup } from './project.ts'
import type { ProjectRef } from './protocol.ts'
import { connection } from './queue.ts'
import {
  LABEL_READINESS,
  MARK_SYMBOL,
  READINESS_KEY,
  REASON_MAX,
  STANDARD,
  TASK_RULES,
  holding,
  parseVerdict,
  pathKey,
  readVerdict,
  rowText,
  setupSeenKey,
  whenText,
  type ProjectRow,
  type QueueProject,
  type Verdict
} from './readiness.ts'
import type { Sys } from './sys.ts'
import type { Host } from './take.ts'

/** The prompt of the agent of «Проверить с агентом» (the picture of #125). */
export const READINESS_PROMPT =
  'Плагин Agent Queue: проверь, готов ли этот компьютер и проекты очереди к работе ИИ. Вызови queue.readiness и следуй его порядку.'

/** The CLI of Orca as the agents call it: never a bare `orca` (on Linux outside an Orca terminal that is GNOME's screen
 *  reader). */
const ORCA = '"${ORCA_CLI_COMMAND:-orca-ide}"'

/** The order of the conversation of the agent of the check. */
export const ORDER: readonly string[] = [
  'До начала: боевые серверы не проверяй и на них не заходи; значения .env и данные баз не выводи, в итог и в задачи не пиши.',
  'Проверь всё по списку «Что проверить» и покажи владельцу итог таблицей: «Компьютер», «MCP-серверы» и строка на каждый проект очереди — ✓, ⚠ или ✗ и причина. Сбой компьютера — ✗ в строке каждого проекта, которому он мешает: причина с источником «компьютер» («… · компьютер»). MCP-сервер, который смотрит в основную копию, когда .agent-queue/task-rules.md проекта называет это задуманным, — ⚠ «так задумано» (intended: true): задачу на него не ставь.',
  'Любое изменение этого компьютера (плагины и MCP-серверы Claude Code, настройки Orca, запуск программ) — только после «да» владельца на отдельный вопрос (AskUserQuestion): один вопрос — одно изменение.',
  'Что требует пароля, sudo или входа (вход gh, запуск Docker), не делай: скажи владельцу, что сделать, и проверь снова, когда он скажет.',
  `Файлы проектов не меняй. Проекту с ✗ самого проекта (источник «проект») или с ⚠ (кроме «так задумано») сделай картину задачи «Рабочее место для ИИ» по правилу очереди (queue.rule с основной копией этого проекта): по стандарту ниже — только то, чего проекту не хватает. Если задача меняет ${TASK_RULES}, на картине до «Утверждаю» — предлагаемый текст этих изменений (было → станет), не общее описание. После «Утверждаю» и сверки (queue.review) поставь её через queue.enqueue с readiness: true — у задачи будет метка ${LABEL_READINESS}: её берут и в проекте с ✗, и ей можно менять ${TASK_RULES} (остальное в .agent-queue/ — нет).`,
  'В конце сохрани итог: queue.readiness с verdict (формат ниже). Панель Agent Queue покажет его сразу; новый итог заменяет прежний.'
]

/** What the agent checks: where, what, and what follows when it does not hold (the table of the picture). */
export const CHECKS: readonly { where: string; what: string; otherwise: string }[] = [
  {
    where: 'Компьютер',
    what: 'git; gh найден и вошёл в GitHub; агент «Делает задачи» каждого проекта найден; Claude Code уже прошёл первый запуск (тема, вход); Docker отвечает — когда в основной копии проекта есть файл Compose',
    otherwise: '✗ в строке каждого проекта, которому это мешает: «… · компьютер»'
  },
  { where: 'Компьютер', what: 'Проверяющий «Сверяет задачу с картиной» найден', otherwise: '⚠ — сверка картины не запустится' },
  {
    where: 'MCP-серверы',
    what: 'Каждый сервер подключается в основной копии каждого проекта (claude mcp list), откуда бы он ни был: плагин Claude Code, настройки пользователя, .mcp.json. Сервер, включённый для всех проектов, нужен везде, где включён',
    otherwise: '⚠ — с тем, откуда сервер и как исправить'
  },
  { where: 'Проект', what: 'В orca.yaml базовой ветки есть scripts.setup и setupAgentStartupPolicy: wait-for-setup', otherwise: '✗ «Нет подготовки рабочего места»' },
  {
    where: 'Проект',
    what: `Orca на этом компьютере берёт подготовку из orca.yaml (настройки проекта в Orca: ${ORCA} repo show --repo <основная копия> --json, поле hookSettings)`,
    otherwise: '✗ «Orca здесь не запускает подготовку»'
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
  { where: 'Проект', what: `Есть ${TASK_RULES} — правила рабочего места для агента задачи`, otherwise: '⚠ «Нет правил для агента задачи»' }
]

/** A project of the queue as the plugin knows it on this computer. */
export type ProjectInfo = QueueProject & {
  queue: 'plugin' | 'kit' | 'invalid'
  repo: string | null
  agent: { id: string; label: string; command: string; model: string | null; effort: string | null }
  reviewer: { id: string; label: string; command: string; model: string | null; effort: string | null }
  /** orca.yaml of the main checkout: its `scripts.setup`, its `setupAgentStartupPolicy: wait-for-setup`. */
  setup: { file: boolean; script: boolean; waits: boolean }
  /** When the plugin saw Orca's line «Setup finished» in the terminal of an agent of a task of the project here. */
  seen: { number: number; at: number } | null
}

const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))
const agentOf = (id: string, model: string | null, effort: string | null) => {
  const known = AGENTS.find((a) => a.id === id)
  return { id, label: known?.label ?? id, command: known?.commands[0] ?? id, model, effort }
}

export type ReadinessDeps = {
  orca: Host
  sys: Sys
  now(): number
  launches: Launches
  /** The git projects of Orca on this computer (the worker's list). */
  projects(): Promise<ProjectRef[]>
}

export class Readiness {
  private count = 0
  constructor(private readonly deps: ReadinessDeps) {}

  /** The projects of the queue of this Orca: the git projects of this computer with .agent-queue/config.json. */
  async queueProjects(): Promise<ProjectInfo[]> {
    const out: ProjectInfo[] = []
    for (const p of await this.deps.projects()) {
      const connected = await connection(this.deps.sys, p)
      if (connected.status === 'none') continue
      const main = p.path.replace(/[\\/]+$/, '')
      const text = await this.deps.sys.readText(`${main}/${CONFIG_PATH}`)
      let values = formOf({}).values
      try {
        if (text !== null && configProblems(text).length === 0) values = formOf(JSON.parse(text) as Json).values
      } catch {
        // A config that is not JSON: the defaults, the project is «invalid».
      }
      const yaml = await this.deps.sys.readText(`${main}/orca.yaml`)
      const seen = await this.deps.orca.storage.get(setupSeenKey(p.id)).catch(() => null)
      const seenAt = seen !== null && typeof seen === 'object' && typeof (seen as { at?: unknown }).at === 'number' ? (seen as { number: number; at: number }) : null
      out.push({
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
          waits: yaml !== null && /^setupAgentStartupPolicy:\s*["']?wait-for-setup["']?\s*(#.*)?$/m.test(yaml)
        },
        seen: seenAt ? { number: seenAt.number, at: seenAt.at } : null
      })
    }
    return out
  }

  verdict(): Promise<Verdict | null> {
    return readVerdict(this.deps.orca.storage)
  }

  /** The row of the last check of a project on this computer by its main checkout; null when it was not checked. */
  async rowOf(main: string): Promise<{ at: number; row: ProjectRow } | null> {
    const verdict = await this.verdict()
    const key = pathKey(main, this.deps.sys.platform)
    const row = verdict?.projects.find((p) => pathKey(p.path, this.deps.sys.platform) === key)
    return verdict && row ? { at: verdict.at, row } : null
  }

  /** The answer of `queue.readiness` without `verdict`: the order, the checks, what the plugin knows, the standard. */
  async brief(dir: string): Promise<{ text: string; projects: ProjectInfo[] }> {
    const projects = await this.queueProjects()
    const verdict = await this.verdict()
    const lines: string[] = [
      '# Готовность к работе ИИ: этот компьютер и проекты очереди',
      '',
      `Проверку попросил владелец кнопкой «Проверить с агентом» в панели Agent Queue; ты в ${dir}. Сам плагин ничего не проверяет: проверяешь ты, по порядку ниже, итог сохраняешь этим же инструментом. Итог — этого компьютера: у другого компьютера свой.`,
      '',
      '## Порядок разговора',
      '',
      ...ORDER.map((line, i) => `${i + 1}. ${line}`),
      '',
      '## Что проверить',
      '',
      ...CHECKS.map((c) => `- ${c.where}: ${c.what}. Если нет — ${c.otherwise}.`),
      '',
      `✗ держит задачи проекта на этом компьютере, ⚠ — нет. ✗ проекта (источник «проект») снимает слияние его задачи с меткой ${LABEL_READINESS}, ✗ «· компьютер» — только новая проверка. Значения .env не выводи и в итог не пиши, боевые серверы не проверяй.`,
      '',
      '## Сведения плагина',
      ''
    ]
    if (projects.length === 0) lines.push('В этой Orca нет проектов очереди (git-проектов этого компьютера с .agent-queue/config.json): проверь только компьютер и MCP-серверы, в verdict — projects: [].')
    else {
      lines.push(`Проекты очереди этой Orca (${projects.length}) — строка на каждый в итоге:`, '')
      for (const p of projects) {
        const queue = p.queue === 'plugin' ? 'ведёт плагин' : p.queue === 'kit' ? 'ведёт bash-кит' : 'конфиг очереди не проходит проверку'
        const agent = [p.agent.label, p.agent.model, p.agent.effort].filter((x): x is string => x !== null).join(' · ')
        const reviewer = [p.reviewer.label, p.reviewer.model, p.reviewer.effort].filter((x): x is string => x !== null).join(' · ')
        const yaml = !p.setup.file
          ? 'нет orca.yaml'
          : `scripts.setup — ${p.setup.script ? 'есть' : 'нет'}, setupAgentStartupPolicy: wait-for-setup — ${p.setup.waits ? 'есть' : 'нет'}`
        const seen = p.seen ? `прошла (плагин видел строку Orca «Setup finished» у задачи #${p.seen.number}, ${whenText(p.seen.at)})` : 'нет сведений'
        lines.push(
          `- ${p.name} — основная копия ${p.path}; ${queue}${p.repo ? `, ${p.repo}` : ''}`,
          `  «Делает задачи»: ${agent} (команда ${p.agent.command}); «Сверяет задачу с картиной»: ${reviewer} (команда ${p.reviewer.command})`,
          `  orca.yaml основной копии: ${yaml}; подготовка на этом компьютере: ${seen}`
        )
      }
    }
    lines.push('', '## Стандарт «Рабочее место для ИИ» — что делает задача на подготовку', '', ...STANDARD.map((s, i) => `${i + 1}. ${s}`), '')
    lines.push(
      '## Итог: queue.readiness с verdict',
      '',
      '```json',
      '{"computer": {"mark": "✓", "reasons": ["…"]},',
      ' "mcp": {"mark": "⚠", "reasons": ["…"]},',
      ' "projects": [{"project": "<основная копия>", "mark": "✗",',
      '   "reasons": [{"mark": "✗", "text": "…", "source": "проект"}, {"mark": "✗", "text": "Docker не отвечает", "source": "компьютер"}, {"mark": "⚠", "text": "…", "source": "проект", "intended": true}]}]}',
      '```',
      '',
      `- «Компьютер» и «MCP-серверы»: ✓, ⚠ или ✗ и одна или несколько причин (у ✓ — что проверено и что исправлено с «да» владельца).`,
      `- Строка на каждый проект очереди из сведений выше (project — его основная копия); у каждой причины проекта свой вид («✗» или «⚠») и свой источник: «проект» или «компьютер»; у ⚠ — intended: true, если так задумано. Строка проекта — ✗, пока у него есть причина ✗; у ✓ причин нет.`,
      `- Каждая причина — до ${REASON_MAX} знаков (лимит на каждую), без значений .env и данных проектов: имён, телефонов, текстов сообщений, токенов.`,
      ''
    )
    lines.push('## Итог прошлой проверки на этом компьютере', '')
    if (verdict === null) lines.push('Ещё не проверялся.')
    else {
      lines.push(
        `${whenText(verdict.at)}: Компьютер ${MARK_SYMBOL[verdict.computer.mark]} — ${verdict.computer.reasons.join('; ')}; MCP-серверы ${MARK_SYMBOL[verdict.mcp.mark]} — ${verdict.mcp.reasons.join('; ')}.`,
        ...verdict.projects.map((row) => `- ${row.name}: ${rowText(row)}`)
      )
    }
    return { text: lines.join('\n'), projects }
  }

  /** `queue.readiness` with `verdict`: checked against the projects of the queue and kept with the time now. */
  async save(input: unknown): Promise<{ verdict: Verdict } | { problems: string[] }> {
    const projects = await this.queueProjects()
    const parsed = parseVerdict(input, projects, this.deps.now(), this.deps.sys.platform)
    if ('problems' in parsed) return parsed
    await this.deps.orca.storage.set(READINESS_KEY, parsed.verdict as never)
    const held = parsed.verdict.projects.filter((p) => holding(parsed.verdict, p.projectId).length > 0)
    this.deps.orca.log(`the readiness of this computer was checked: ${held.length} project(s) with ✗`)
    return parsed
  }

  /**
   * «Проверить с агентом»: a new tab in the main checkout of the project with its agent «Делает задачи» (its model and
   * effort through the hook agent.launch.before) and the short prompt; Orca shows it. An error when Orca has no
   * workspace of the main checkout or refuses the launch.
   */
  async launch(project: ProjectRef): Promise<{ opened: boolean; terminalId: string }> {
    const { workspaces } = await this.deps.orca.host.call('workspace.list', {})
    const key = pathKey(project.path, this.deps.sys.platform)
    const main = workspaces.find((w) => w.projectId === project.id && (w.hostId === null || w.hostId === 'local') && pathKey(w.path, this.deps.sys.platform) === key)
    if (!main) throw Object.assign(new Error(`в Orca нет рабочего места основной копии ${project.name} (${project.path})`), { code: 'no-workspace' })
    const info = (await this.queueProjects()).find((p) => p.id === project.id)
    const agent = info?.agent ?? agentOf('claude', null, null)
    const drop = this.deps.launches.expect(`readiness ${++this.count}`, { agent: agent.id, model: agent.model, effort: agent.effort }, { workspaceId: main.id, path: main.path })
    let terminalId: string
    try {
      terminalId = (await this.deps.orca.host.call('agent.launch', { workspaceId: main.id, agent: agent.id, prompt: READINESS_PROMPT })).terminalId
    } catch (error) {
      drop()
      throw error
    }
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
