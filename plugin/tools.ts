// The tools of the MCP server «agent-queue» (plugin/mcp.ts): what an entry session in a project of the queue does with
// a request for a change, instead of the kit's bash commands —
//   queue.rule     the rule of the queue for the project (plugin/rule.ts);
//   queue.list     the open tasks of the queue, as `agent-queue list`;
//   queue.enqueue  a new task, as `agent-queue enqueue`, after the checks of its body (plugin/github.ts);
//   queue.review   the reviewer of the project's settings (Codex by default) compares the draft of a task with its
//                  approved picture, as `agent-queue review-doc --pages`, and asks whether the screens it shows hold
//                  other data and whether the change fits into the product — three questions, findings of two kinds
//                  (plugin/review.ts, #120).
// Every tool names the project by `project`, the absolute path of the session's working directory. A refusal (a project
// that is not connected, a body the agent of the task could not read, gh failing) is an error result with the reason,
// which the session tells the user; «<проверяющий> не проверял» is a result, not an error.
import type { Tool, ToolResult } from './mcp.ts'
import { enqueue, listQueue, taskLine } from './github.ts'
import { resolveProject } from './projectdir.ts'
import { REVIEW_MINUTES, reviewerName, type Reviews } from './review.ts'
import { ledByKit } from './rulefile.ts'
import { KIT_REPO, ruleText } from './rule.ts'
import { QueueError } from './run.ts'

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

export function queueTools(reviews: Reviews): Tool[] {
  return [
    {
      name: 'queue.rule',
      title: 'The rule of the queue',
      description:
        'The rule of the agent queue for a project: how an entry session puts a requested code change into the queue (the picture of the task, «Утверждаю», queue.review, «Готово, когда», queue.enqueue, «сразу», «сделай сам», no data of the project in tasks). Call it before you answer a request for a code change in a project with .agent-queue/config.json, and follow it.',
      inputSchema: { type: 'object', properties: { project: PROJECT }, required: ['project'], additionalProperties: false },
      call: (args) =>
        guarded(async () => {
          const project = await resolveProject(args.project)
          if (await ledByKit(project)) {
            return {
              text: `Проект ${project.main} пока ведёт bash-кит agent-queue-kit (плагин его не подключал: в конфиге нет plugin.queue: plugin, или в CLAUDE.md и AGENTS.md — правило кита). Следуй правилу кита из CLAUDE.md и AGENTS.md («Agent Task Queue», команды agent-queue); нет его там — владелец пишет его командой agent-queue rules. Инструменты этого сервера для этого проекта не нужны.`,
              structured: { project: project.main, repo: project.repo, ledBy: 'kit' }
            }
          }
          return { text: ruleText(project), structured: { project: project.main, repo: project.repo, ledBy: 'plugin' } }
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
          return { text: [head, ...tasks.map(taskLine)].join('\n'), structured: { repo, tasks } }
        })
    },
    {
      name: 'queue.enqueue',
      title: 'Put a task into the queue',
      description:
        'Creates the queue task: a GitHub issue labelled `agent` with the title and the body. Only after the user approved the picture and queue.review (or the user\'s decision). Before the issue exists it checks the body as the agent of the task will read it — the section «## Готово, когда» with its points as a list, the section «## Утверждённая картина» when there is one — and that every number of a line «Зависит от #N» / «Depends on #N» is an issue or PR of the repository; a body that fails is refused with the lines to fix, and nothing is created. Answers «issue #N <link>»; the plugin takes the task on its own.',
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
          kit: KIT
        },
        required: ['project', 'title', 'body'],
        additionalProperties: false
      },
      call: (args) =>
        guarded(async () => {
          const repo = await repoOf(args)
          const issue = await enqueue(repo, text(args.title, 'title'), text(args.body, 'body'))
          const deps = issue.dependencies.length ? `\nЗависит от: ${issue.dependencies.map((d) => `#${d}`).join(', ')} — очередь держит задачу, пока они открыты.` : ''
          return {
            text: `issue #${issue.number} ${issue.url}${deps}\nЗадача в очереди ${repo}. Дальше её ведёт плагин.`,
            structured: { repo, number: issue.number, url: issue.url, dependencies: issue.dependencies }
          }
        })
    },
    {
      name: 'queue.review',
      title: 'The reviewer compares the task with its picture',
      description:
        'After the user\'s «Утверждаю»: the reviewer of the project\'s settings (Codex by default; «Сверяет задачу с картиной» of the plugin\'s form), started by the plugin with a clean context in this project, answers three questions in order: 1) will the agent do what the picture shows — the draft of the issue body against the approved picture\'s section the draft\'s first line names (`Раздел картины: «<heading>»`): its scope, «Не делаем» and the «Готово, когда» points both ways; 2) will the screens the picture shows hold other data — many items and few, the longest names and texts, the width 390 — with the numbers from the project\'s code, or an assumption named in the finding; 3) will the change fit into the product — the neighbouring pages, the existing components, the current behaviour. No new screens, functions or scenarios, no look and taste; at most 5 findings, each of two kinds: «меняет вид» (a new version of the picture, «Утверждаю» again) or «не меняет вид» (a point of «Готово, когда» in the draft). Waits for the reviewer (minutes) and answers its report and the verdict: approve, changes, or «<reviewer> не проверял: <причина>». At most 2 rounds; the second passes `previous`, `answers` and `changed`.',
      inputSchema: {
        type: 'object',
        properties: {
          project: PROJECT,
          draft: { type: 'string', description: 'The draft of the issue body; its first line is «Раздел картины: «<heading>»».' },
          request: { type: 'string', description: "The user's request and decisions, quoted verbatim (never your own assessment of the draft)." },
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
              ? `${who} сверил текст задачи с картиной: замечаний нет`
              : outcome.verdict === 'changes'
                ? `${who} сверил текст задачи с картиной: есть замечания (VERDICT: changes)`
                : `${who} не проверял: ${outcome.reason}`
          return {
            text: outcome.report ? `${head}\n\n${outcome.report}` : head,
            structured: { verdict: outcome.verdict, reviewer: who, report: outcome.report, ...(outcome.reason ? { reason: outcome.reason } : {}) }
          }
        })
    }
  ]
}
