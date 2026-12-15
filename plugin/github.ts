// The queue in GitHub, through gh (the owner's decision: GitHub through gh, no tokens in the plugin): the list of the
// queue's open tasks, as `agent-queue list` prints it, and a new task, as `agent-queue enqueue` makes it — with the
// checks the kit's own reading of a task would make later, before the issue exists. The labels and the format of an
// issue are the kit's: the kit and the plugin lead the same queues.
import { mkdtemp, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { QueueError, system, tail } from './run.ts'
import { dependencies, READY, readTask } from './sections.ts'
import { LABEL_READINESS } from './readiness.ts'

export const LABEL_QUEUED = 'agent'
export const LABEL_ACTIVE = 'agent:in-progress'
export const LABEL_BLOCKED = 'agent:blocked'
/** The labels of the queue with their colours and descriptions, as `agent-queue setup-labels` makes them. */
const LABELS: readonly [string, string, string][] = [
  [LABEL_QUEUED, '1d76db', 'Очередь агентов: задача ждёт координатора'],
  [LABEL_ACTIVE, 'fbca04', 'Очередь агентов: задача в работе у координатора'],
  [LABEL_BLOCKED, 'd93f0b', 'Очередь агентов: нужен человек (вопрос в комментарии)']
]
/** The label of a task «Рабочее место для ИИ» (task #125): made when the repository has none. */
const READINESS_LABEL: readonly [string, string, string] = [
  LABEL_READINESS,
  '0e8a16',
  'Очередь агентов: задача «Рабочее место для ИИ» — берётся и в неготовом проекте, может менять .agent-queue/task-rules.md'
]
/** How many open issues the list reads, as the kit's ISSUE_LIMIT. */
const LIMIT = 1000

/** Runs gh and gives its stdout; a failure is an error with gh's own words, never «nothing». */
export async function gh(args: readonly string[]): Promise<string> {
  const result = await system.run('gh', args)
  if (result.code === -1) throw new QueueError(`gh не запустился: ${tail(result)} — установите GitHub CLI и выполните gh auth login`)
  if (result.code !== 0) throw new QueueError(`gh ${args.slice(0, 2).join(' ')}: ${tail(result)}`)
  return result.stdout
}

function json<T>(text: string, what: string): T {
  try {
    return JSON.parse(text) as T
  } catch {
    throw new QueueError(`gh: ответ на ${what} — не JSON`)
  }
}

/** OPEN or CLOSED for issue or pull request N of the repository; null when it has none of that number. */
export async function issueState(repo: string, number: number): Promise<'OPEN' | 'CLOSED' | null> {
  const result = await system.run('gh', ['api', `repos/${repo}/issues/${number}`, '--jq', '.state'])
  if (result.code === 0) return result.stdout.trim().toUpperCase() === 'OPEN' ? 'OPEN' : 'CLOSED'
  if (result.code === -1) throw new QueueError(`gh не запустился: ${tail(result)}`)
  // gh api prints «HTTP 404» for a number the repository does not have; any other failure is an error.
  if (/HTTP 404|Not Found/i.test(result.stderr)) return null
  throw new QueueError(`gh api repos/${repo}/issues/${number}: ${tail(result)}`)
}

type Issue = { number: number; title: string; labels: { name: string }[]; updatedAt: string; body: string }

export type Task = { number: number; title: string; labels: string[]; waits: string[]; updatedAt: string }

/**
 * The open tasks of the queue — the issues of the gh user with a label of the queue — newest first, each with its
 * labels and «waits»: every dependency still open («#N»), or not an issue or PR of the repository («#N?»).
 */
export async function listQueue(repo: string): Promise<Task[]> {
  const owner = (await gh(['api', 'user', '--jq', '.login'])).trim()
  if (owner === '') throw new QueueError('gh не назвал пользователя: выполните gh auth login')
  const issues = json<Issue[]>(
    await gh([
      'issue', 'list', '-R', repo, '--state', 'open', '--author', owner, '--limit', String(LIMIT),
      '--search', `label:${LABEL_QUEUED},${LABEL_ACTIVE},${LABEL_BLOCKED}`,
      '--json', 'number,title,labels,updatedAt,body'
    ]),
    'gh issue list'
  )
  const states = new Map<number, 'OPEN' | 'CLOSED' | null>(issues.map((issue) => [issue.number, 'OPEN']))
  for (const issue of issues) {
    for (const d of dependencies(issue.body ?? '')) {
      if (!states.has(d)) states.set(d, await issueState(repo, d))
    }
  }
  return issues.map((issue) => ({
    number: issue.number,
    title: issue.title,
    labels: issue.labels.map((label) => label.name).filter((name) => name.startsWith('agent')),
    updatedAt: issue.updatedAt,
    waits: dependencies(issue.body ?? '')
      .filter((d) => d !== issue.number)
      .flatMap((d) => (states.get(d) === 'OPEN' ? [`#${d}`] : states.get(d) === null ? [`#${d}?`] : []))
  }))
}

/** A task as a line of `agent-queue list`: number, labels, waits, update time and title, separated by tabs. */
export function taskLine(task: Task): string {
  return [`#${task.number}`, task.labels.join(','), ...(task.waits.length ? [`waits:${task.waits.join(',')}`] : []), task.updatedAt, task.title].join('\t')
}

/** Why a body cannot be enqueued as it is, one text each; nothing for a body the kit reads for sure. */
export function bodyProblems(body: string): string[] {
  const reading = readTask(body)
  const problems = [...reading.doubts]
  if (reading.section !== READY) {
    problems.push(
      `the issue body has no section «${READY}»: the heading «## ${READY}» at the start of a line, then its checkable points as a list`
    )
  } else if (reading.points.length === 0) {
    problems.push(`the section «${READY}» has no points: each point is a list item at the start of a line («- …»)`)
  }
  return problems
}

export type Enqueued = { number: number; url: string; dependencies: number[] }

/**
 * A new task of the queue: the body is checked first — its section «Готово, когда» as the kit reads it, and every
 * number of its dependency lines an issue or PR of the repository —, then the labels are made when the repository has
 * none, and the issue is created with exactly one request, labelled `agent` (a create is never retried: it could
 * duplicate the issue). `readiness`: a task «Рабочее место для ИИ» of the check of «Готовность к работе ИИ» (task #125)
 * — labelled `agent:readiness` too, the label made when the repository has none.
 */
export async function enqueue(repo: string, title: string, body: string, readiness = false): Promise<Enqueued> {
  if (title.trim() === '') throw new QueueError('title: нужен короткий заголовок задачи')
  const problems = bodyProblems(body)
  if (problems.length > 0) {
    throw new QueueError(`Задача не поставлена: агент не прочтёт её разделы однозначно.\n${problems.map((p) => `- ${p}`).join('\n')}`)
  }
  const deps = dependencies(body)
  const missing: number[] = []
  for (const d of deps) if ((await issueState(repo, d)) === null) missing.push(d)
  if (missing.length > 0) {
    throw new QueueError(
      `Задача не поставлена: в строке «Зависит от» ${missing.map((d) => `#${d}`).join(', ')} — не issue и не PR репозитория ${repo}. Поправьте номера.`
    )
  }
  const labels = json<{ name: string }[]>(
    await gh(['label', 'list', '-R', repo, '--search', LABEL_QUEUED, '--json', 'name', '--limit', '100']),
    'gh label list'
  )
  if (!labels.some((label) => label.name === LABEL_QUEUED)) {
    for (const [name, color, description] of LABELS) {
      await gh(['label', 'create', name, '-R', repo, '--color', color, '--description', description, '--force'])
    }
  }
  if (readiness && !labels.some((label) => label.name === LABEL_READINESS)) {
    const [name, color, description] = READINESS_LABEL
    await gh(['label', 'create', name, '-R', repo, '--color', color, '--description', description, '--force'])
  }
  const dir = await mkdtemp(join(tmpdir(), 'agent-queue-enqueue-'))
  try {
    const file = join(dir, 'body.md')
    await writeFile(file, body, { encoding: 'utf8', mode: 0o600 })
    const out = await gh(['issue', 'create', '-R', repo, '--title', title.trim(), '--body-file', file, '--label', LABEL_QUEUED, ...(readiness ? ['--label', LABEL_READINESS] : [])])
    const url = out.trim().split(/\s+/).find((word) => /\/issues\/[0-9]+$/.test(word))
    if (!url) throw new QueueError(`gh issue create не дал ссылку на issue: ${out.trim().slice(0, 200)}`)
    return { number: Number(/\/issues\/([0-9]+)$/.exec(url)?.[1]), url, dependencies: deps }
  } finally {
    await rm(dir, { recursive: true, force: true })
  }
}
