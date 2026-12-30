// The tools of the MCP server «agent-queue» (plugin/mcp.ts): what an entry session in a project of the queue does with
// a request for a change, instead of the kit's bash commands —
//   queue.rule     the rule of the queue for the project (plugin/rule.ts);
//   queue.list     the open tasks of the queue, as `agent-queue list`;
//   queue.enqueue  a new task, as `agent-queue enqueue`, after the checks of its body (plugin/github.ts);
//   queue.questions while the owner looks at the picture: Claude with a clean context goes through an ordinary day of the
//                  people of the change, on the request and the draft alone, and asks at most 2 questions for the one
//                  window with «Картина: утверждаю?» (plugin/review.ts, #161);
//   queue.review   the reviewer of the project's settings (Codex by default) compares the draft of a task with its
//                  approved picture, as `agent-queue review-doc --pages`, and asks whether the screens it shows hold
//                  other data and whether the change fits into the product — three questions, findings of two kinds
//                  (plugin/review.ts, #120);
//   queue.readiness «Готовность к работе ИИ» (#125, one project since #132): without `verdict` the order of the check
//                  of this computer and the project of `project`, its list, what the plugin knows of it and the standard
//                  «Рабочее место для ИИ»; with `verdict` the verdict of that project kept on this computer, which the
//                  panel shows (plugin/readycheck.ts).
// Every tool names the project by `project`, the absolute path of the session's working directory. A refusal (a project
// that is not connected, a body the agent of the task could not read, gh failing) is an error result with the reason,
// which the session tells the user; «<проверяющий> не проверял» and «<кто> не спросил» are results, not errors. Every answer is text only
// (#134, plugin/mcp.ts): all a tool tells — the project and its repository, the number and link of a task, the verdict
// and its reviewer, the time of a saved readiness verdict — is in its text.
import type { Tool, ToolResult } from './mcp.ts'
import { enqueue, listQueue, taskLine } from './github.ts'
import { NotConnected, resolveProject } from './projectdir.ts'
import { REVIEW_MINUTES, reviewerName, type Reviews } from './review.ts'
import { LABEL_READINESS, MARK_SYMBOL, REASON_MAX, projectMark, reasonText, whenText } from './readiness.ts'
import type { Readiness } from './readycheck.ts'
import { ledByKit } from './rulefile.ts'
import { KIT_REPO, ruleText } from './rule.ts'
import { QueueError } from './run.ts'

/** What a session does when the rule of a project of the queue cannot be had. */
export const NO_RULE = 'Правило очереди этого проекта сейчас не получить: скажи пользователю причину и не меняй код напрямую, пока она не устранена.'

const PROJECT = {
  type: 'string',
  description: 'The absolute path of your working directory: the main checkout of the project or a worktree of it.'
}
const KIT = {
  type: 'boolean',
  description: `true: the queue of the queue's own code, agent-queue-kit (${KIT_REPO}) — for a request to change the queue itself (the plugin Agent Queue, its rule or tools).`
}

const text = (value: unknown, name: string): string => {
  if (typeof value !== 'string' || value.trim() === '') throw new QueueError(`${name}: нужен текст`)
  return value
}
const optionalText = (value: unknown): string | undefined => (typeof value === 'string' && value.trim() !== '' ? value : undefined)

/** A refusal as an error result; anything else is a fault of the plugin and goes on to the server's log. */
async function guarded(work: () => Promise<ToolResult>): Promise<ToolResult> {
  try {
    return await work()
  } catch (error) {
    if (error instanceof QueueError) return { text: error.message, isError: true }
    throw error
  }
}

/** The repository of a call: the project's, or the kit's with `kit: true`. */
async function repoOf(args: Record<string, unknown>): Promise<string> {
  if (args.kit === true) return KIT_REPO
  return (await resolveProject(args.project)).repo
}

const MARK = { type: 'string', enum: ['✓', '⚠', '✗'] }
const ROW = {
  type: 'object',
  properties: {
    mark: MARK,
    reasons: { type: 'array', minItems: 1, items: { type: 'string', maxLength: REASON_MAX }, description: `One or more reasons, each at most ${REASON_MAX} characters.` }
  },
  required: ['mark', 'reasons'],
  additionalProperties: false
}
const VERDICT = {
  type: 'object',
  description:
    'The verdict of the check of the project of `project`, saved right after the check (and again with awaiting while you wait for «Утверждаю», and after the changes): the computer and the MCP servers as far as this project needs them, and the row «Проект» of this project only — ✓, ⚠ or ✗ with reasons, each at most 200 characters, without values of .env and data of the projects.',
  properties: {
    computer: ROW,
    mcp: ROW,
    project: {
      type: 'object',
      description: 'The row «Проект» of this project only; a row of another project is refused.',
      properties: {
        project: { type: 'string', description: 'Optional: the main checkout of the project, as queue.readiness names it.' },
        mark: MARK,
        reasons: {
          type: 'array',
          items: {
            type: 'object',
            properties: {
              mark: { type: 'string', enum: ['✗', '⚠'] },
              text: { type: 'string', maxLength: REASON_MAX },
              source: { type: 'string', enum: ['проект', 'компьютер'] },
              intended: { type: 'boolean', description: 'A ⚠ «так задумано».' }
            },
            required: ['mark', 'text', 'source'],
            additionalProperties: false
          }
        }
      },
      required: ['mark', 'reasons'],
      additionalProperties: false
    },
    awaiting: { type: 'boolean', description: 'true: you published the picture «Рабочее место для ИИ · <проект>» and wait for the owner\'s «Утверждаю»; the card of the panel says so.' }
  },
  required: ['computer', 'mcp', 'project'],
  additionalProperties: false
}

/** The section «Рабочее место для ИИ» of the rule needs the last check of the project on this computer. */
async function readinessOf(readiness: Readiness | null, main: string) {
  if (readiness === null) return null
  try {
    return await readiness.rowOf(main)
  } catch {
    return null
  }
}

export function queueTools(reviews: Reviews, readiness: Readiness | null = null): Tool[] {
  return [
    {
      name: 'queue.rule',
      title: 'The rule of the queue',
      description:
        'The rule of the agent queue for a project: how an entry session puts a requested code change into the queue (the picture of the task, queue.questions while the user looks at it, «Утверждаю», queue.review, «Готово, когда», queue.enqueue, «сразу», «сделай сам», no data of the project in tasks). Call it before you answer a request for a code change in a project with .agent-queue/config.json, and follow it.',
      inputSchema: { type: 'object', properties: { project: PROJECT }, required: ['project'], additionalProperties: false },
      call: (args) =>
        guarded(async () => {
          const project = await resolveProject(args.project).catch((error: unknown) => {
            // A project of the queue whose rule cannot be had (#145): no direct edits instead of the queue.
            if (error instanceof QueueError && !(error instanceof NotConnected)) throw new QueueError(`${error.message}\n${NO_RULE}`)
            throw error
          })
          if (await ledByKit(project)) {
            return {
              text: `Проект ${project.main} (репозиторий ${project.repo}) пока ведёт bash-кит agent-queue-kit (плагин его не подключал: в конфиге нет plugin.queue: plugin, или в CLAUDE.md и AGENTS.md — правило кита). Следуй правилу кита из CLAUDE.md и AGENTS.md («Agent Task Queue», команды agent-queue); нет его там — владелец пишет его командой agent-queue rules. Инструменты этого сервера для этого проекта не нужны.`
            }
          }
          return { text: ruleText(project, await readinessOf(readiness, project.main)) }
        })
    },
    {
      name: 'queue.list',
      title: 'Tasks of the queue',
      description:
        "The open tasks of the project's queue, newest first, one per line as `agent-queue list` prints them: #number, labels (agent, agent:in-progress, agent:blocked), waits:#N for a dependency still open (#N? — not an issue or PR of the repository), update time, title. Run it before you enqueue: a change that needs the code of an open task gets a line «Зависит от #N».",
      inputSchema: { type: 'object', properties: { project: PROJECT, kit: KIT }, required: ['project'], additionalProperties: false },
      call: (args) =>
        guarded(async () => {
          const repo = await repoOf(args)
          const tasks = await listQueue(repo)
          const head = tasks.length === 0 ? `Очередь ${repo}: открытых задач нет.` : `Очередь ${repo}, открытые задачи (${tasks.length}):`
          return { text: [head, ...tasks.map(taskLine)].join('\n') }
        })
    },
    {
      name: 'queue.enqueue',
      title: 'Put a task into the queue',
      description:
        'Creates the queue task: a GitHub issue labelled `agent` with the title and the body. Only after the user approved the picture and queue.review — approved, its small findings of the second round fixed, or the user\'s decision. Before the issue exists it checks the body as the agent of the task will read it — the section «## Готово, когда» with its points as a list, the section «## Утверждённая картина» when there is one — and that every number of a line «Зависит от #N» / «Depends on #N» is an issue or PR of the repository; a body that fails is refused with the lines to fix, and nothing is created. Answers «issue #N <link>»; the plugin takes the task on its own.',
      inputSchema: {
        type: 'object',
        properties: {
          project: PROJECT,
          title: { type: 'string', description: 'A short Russian title of the task.' },
          body: {
            type: 'string',
            description:
              'The issue body in Markdown: «Запрос пользователя» (quoted), «Решения пользователя», your proposals apart, the dependency lines, «## Утверждённая картина» (link, id, expiry, what it shows for this task) and last «## Готово, когда» with the checkable points.'
          },
          kit: KIT,
          readiness: {
            type: 'boolean',
            description: `true: a task «Рабочее место для ИИ» of the check queue.readiness — labelled \`${LABEL_READINESS}\` too: taken also in a project with ✗ on a computer or without the command of the full tests, allowed to change .agent-queue/task-rules.md and, while the config of the base branch has no command of the full tests, to write it into tests.full; the card of the panel names it instead of the wait for «Утверждаю».`
          }
        },
        required: ['project', 'title', 'body'],
        additionalProperties: false
      },
      call: (args) =>
        guarded(async () => {
          const repo = await repoOf(args)
          const ready = args.readiness === true
          const issue = await enqueue(repo, text(args.title, 'title'), text(args.body, 'body'), ready)
          if (ready && readiness !== null && typeof args.project === 'string') {
            await readiness.enqueued((await resolveProject(args.project)).main, issue.number).catch(() => undefined)
          }
          const deps = issue.dependencies.length ? `\nЗависит от: ${issue.dependencies.map((d) => `#${d}`).join(', ')} — очередь держит задачу, пока они открыты.` : ''
          const label = ready ? `\nМетка ${LABEL_READINESS}: задачу берут и в проекте, который на компьютере не готов к работе ИИ.` : ''
          return { text: `issue #${issue.number} ${issue.url}${deps}${label}\nЗадача в очереди ${repo}. Дальше её ведёт плагин.` }
        })
    },
    {
      name: 'queue.questions',
      title: 'Questions of an ordinary day',
      description:
        'While the user looks at the picture of a task, right after the message with its link: Claude with a clean context, started by the plugin in this project, reads only the user\'s request and decisions and the draft of the issue body — no picture, no code — and goes through an ordinary day of the people who will use the change: what they press, what they see tomorrow, the second time. Answers its report with at most 2 questions, each with a suggested answer, for the one window whose last question is «Картина: утверждаю?», the moment they are ready, within 5 minutes in all. Claude does not start: the reviewer of the project\'s settings asks by the same task. The first line: «Claude прошёл обычный день: вопросов 2», «…: вопросов нет», or «<кто> не спросил: <причина>» — then the window has only «Картина: утверждаю?», with the reason before it. Not for the first showing with several variants, a task that changes nothing for people, «без картины», «сделай сам», the task «Рабочее место для ИИ» and the ideas of the check of a new Orca. The user wrote «утверждаю» already: do not call it, and drop its questions.',
      inputSchema: {
        type: 'object',
        properties: {
          project: PROJECT,
          request: { type: 'string', description: "The user's request and decisions, quoted verbatim, as for queue.review." },
          draft: { type: 'string', description: 'The draft of the issue body, as for queue.review.' },
          asked: { type: 'string', description: 'The questions the user has answered about this task already, with the answers: they are not asked again. Only when the remarks changed what people see or do.' }
        },
        required: ['project', 'request', 'draft'],
        additionalProperties: false
      },
      call: (args, context) =>
        guarded(async () => {
          const project = await resolveProject(args.project)
          const outcome = await reviews.questions(
            {
              project,
              dir: args.project as string,
              request: text(args.request, 'request'),
              draft: text(args.draft, 'draft'),
              asked: optionalText(args.asked)
            },
            context.signal,
            context.progress
          )
          const head =
            outcome.asked === null
              ? `${outcome.who} не спросил: ${outcome.reason}`
              : `${outcome.who} прошёл обычный день: ${outcome.asked === 0 ? 'вопросов нет' : `вопросов ${outcome.asked}${outcome.asked > 2 ? ' (в окно — первые два)' : ''}`}`
          return { text: outcome.report ? `${head}\n\n${outcome.report}` : head }
        })
    },
    {
      name: 'queue.review',
      title: 'The reviewer compares the task with its picture',
      description:
        'After the user\'s «Утверждаю»: the reviewer of the project\'s settings (Codex by default; «Сверяет задачу с картиной» of the plugin\'s form), started by the plugin with a clean context in this project, answers three questions in order: 1) will the agent do what the picture shows — the draft of the issue body against the approved picture\'s section the draft\'s first line names (`Раздел картины: «<heading>»`): its scope, «Не делаем» and the «Готово, когда» points both ways; 2) will the screens the picture shows hold other data — first ordinary data, what people enter and see every day, then the extreme, many items and few, the longest names and texts; at 390 and 1440, a page that visitors of the site open also at 1920 — with the numbers from the project\'s code, or an assumption named in the finding; at most one finding about the longest names and texts, and none when the loaded frame shows them; 3) will the change fit into the product — the neighbouring pages, the existing components, the current behaviour. No new screens, functions or scenarios, no look and taste; at most 5 findings, each of two kinds: «меняет вид» (a new version of the picture, «Утверждаю» again) or «не меняет вид» (a point of «Готово, когда» in the draft). Waits for the reviewer (minutes) and answers its report and the verdict: approve, changes, or «<reviewer> не проверял: <причина>». At most 2 rounds; the second passes `previous`, `answers` and `changed`, and after it you fix the findings «не меняет вид» yourself.',
      inputSchema: {
        type: 'object',
        properties: {
          project: PROJECT,
          draft: { type: 'string', description: 'The draft of the issue body; its first line is «Раздел картины: «<heading>»».' },
          request: { type: 'string', description: "The user's request and decisions, quoted verbatim, the questions of the window with the user's answers among them (never your own assessment of the draft)." },
          pages: { type: 'string', description: 'The absolute path of the directory of the approved version of the picture, holding its index.html.' },
          previous: { type: 'string', description: 'Round 2: the report of the previous round.' },
          answers: { type: 'string', description: 'Round 2: your answer to each previous finding — fixed, or why you disagree.' },
          changed: { type: 'string', description: 'Round 2: what changed in the draft (and the picture) since the previous round.' },
          timeoutMinutes: {
            type: 'number',
            minimum: REVIEW_MINUTES.min,
            maximum: REVIEW_MINUTES.max,
            description: `How long the reviewer may take, in minutes (${REVIEW_MINUTES.default} by default).`
          }
        },
        required: ['project', 'draft', 'request', 'pages'],
        additionalProperties: false
      },
      call: (args, context) =>
        guarded(async () => {
          const project = await resolveProject(args.project)
          const minutes =
            typeof args.timeoutMinutes === 'number' && Number.isFinite(args.timeoutMinutes)
              ? Math.min(REVIEW_MINUTES.max, Math.max(REVIEW_MINUTES.min, args.timeoutMinutes))
              : REVIEW_MINUTES.default
          const outcome = await reviews.review(
            {
              project,
              dir: args.project as string,
              draft: text(args.draft, 'draft'),
              request: text(args.request, 'request'),
              pages: text(args.pages, 'pages'),
              previous: optionalText(args.previous),
              answers: optionalText(args.answers),
              changed: optionalText(args.changed),
              timeoutMs: minutes * 60000
            },
            context.signal,
            context.progress
          )
          const who = outcome.reviewer ?? reviewerName(project.review.agent)
          const head =
            outcome.verdict === 'approve'
              ? `${who} сверил текст задачи с картиной: замечаний нет (VERDICT: approve)`
              : outcome.verdict === 'changes'
                ? `${who} сверил текст задачи с картиной: есть замечания (VERDICT: changes)`
                : `${who} не проверял: ${outcome.reason}`
          return { text: outcome.report ? `${head}\n\n${outcome.report}` : head }
        })
    },
    {
      name: 'queue.readiness',
      title: 'Готовность к работе ИИ',
      description:
        'The check of «Готовность к работе ИИ» of this computer and of one project — the one of `project`, picked in the panel of Agent Queue, whose card started you. Without `verdict`: the order of the conversation, the list of the checks, what the plugin knows of the project (its main checkout, agents, setup, the command of its full tests, an open task agent:readiness) and the standard «Рабочее место для ИИ» — follow that order. With `verdict`: the verdict of that project is kept on this computer and shown in its card at once, replacing the one before of that project only; awaiting: true — you wait for «Утверждаю» on the picture you published. A project with ✗ takes no tasks on this computer but those labelled agent:readiness.',
      inputSchema: {
        type: 'object',
        properties: { project: PROJECT, verdict: VERDICT },
        required: ['project'],
        additionalProperties: false
      },
      call: (args) =>
        guarded(async () => {
          if (readiness === null) throw new QueueError('Проверка готовности недоступна: сервер запущен без плагина Agent Queue')
          const dir = text(args.project, 'project')
          // The brief names the project, its main checkout and who leads its queue («Сведения плагина»).
          if (args.verdict === undefined) return { text: (await readiness.brief(dir)).text }
          const saved = await readiness.save(dir, args.verdict)
          if ('problems' in saved) throw new QueueError(`Итог не сохранён:\n${saved.problems.map((p) => `- ${p}`).join('\n')}`)
          const v = saved.verdict
          const held = saved.held
          const lines = [
            `Итог ${saved.project.name} сохранён на этом компьютере и показан в карточке панели Agent Queue: Компьютер ${MARK_SYMBOL[v.computer.mark]}, MCP-серверы ${MARK_SYMBOL[v.mcp.mark]}, Проект ${MARK_SYMBOL[projectMark(v.project)]}.`,
            `Основная копия проекта: ${saved.project.path}; итог сохранён ${whenText(v.at)} (${new Date(v.at).toISOString()}).`,
            held.length > 0
              ? `Задачи ${saved.project.name} на этом компьютере не берутся, кроме задач с меткой ${LABEL_READINESS}: ${held.map(reasonText).join('; ')}.`
              : `Задачи ${saved.project.name} итог не держит.`,
            v.awaiting
              ? 'Карточка показывает, что ты ждёшь «Утверждаю» по картине подготовки.'
              : 'Ожидание «Утверждаю» карточка не показывает: итог сохранён без awaiting: true.'
          ]
          return { text: lines.join('\n') }
        })
    }
  ]
}
