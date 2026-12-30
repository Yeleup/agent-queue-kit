// The review of a task's text against its approved picture, as `agent-queue review-doc --pages` of the kit does it: a
// separate run of the reviewer of the project's settings — «Сверяет задачу с картиной» of the form, `plugin.review` of
// the config: Codex with its own model and effort by default — with a clean context, here started by Orca itself
// (agent.launch of that agent in a new terminal of the project's workspace, its model and effort put into its command by
// the hook agent.launch.before, plugin/launch.ts), so the plugin needs no codex, jq or timeout of its own. The plugin
// writes the inputs into a temporary directory of its own — the user's request and decisions, the draft, a copy of the
// approved version of the picture, the previous report and the answers —, asks the reviewer to review them and to write
// its report into that directory, waits for the end of its turn (agent.status.changed of its terminal) and reads the
// report: its last line is the verdict, «VERDICT: approve» or «VERDICT: changes». Anything else is «not checked» with
// the reason: the reviewer not installed or not started (Orca refused it, or its terminal says its command is not
// found), no workspace of the project, no report or no verdict, the time limit, the review cancelled. After a verdict
// the plugin closes the reviewer's terminal and removes the directory; after «not checked» both stay, for the person
// to look at. Its answers and progress name the reviewer («Codex сверяет…», «Claude не запустился…»).
//
// The reviewer that comes back (task #124). Orca (1.4.x) keeps a record of each running agent session it can resume
// (it notes them once a minute). A terminal closed while the project's workspace is not the one open in Orca's window,
// or closed in the middle of the agent's turn, leaves that record; the next time the workspace is opened, Orca resumes
// the session in a new tab of it (`codex resume <session>`, a terminal id the plugin never learns) — that was the
// reviewer's tab left over in the projects, though the plugin had closed its terminal: its report holds the verdict a
// moment before its turn ends, and the plugin closed it at once. A terminal closed after the turn, while its workspace
// is open, leaves no record and never comes back (both seen on the real Orca, 15.12.2026). So the plugin closes the
// reviewer's terminal once its turn is over (closeAfterTurn: its «done» by its event or agents.list, then
// timing.settleMs; timing.idleMs after the verdict all the same), and keeps each review it closed — the workspace, the
// name of the review's directory (it is in the tab's title: «Read the file …/agent-queue-review-…/prompt.md and…») and
// the reviewer's session — in its storage (CLOSED_KEY, SWEEP.keepMs); every few seconds (the worker's tick, `sweep`) it
// closes such a tab of the workspace open in Orca's window: a reviewer Orca started again. Not in the moment Orca
// starts it — closed then, the record stays and the reviewer comes back at the next opening —, but SWEEP.settleMs after
// a sweep or a status event of it first saw it; closed so, it does not come back. Only reviews this version closed are
// kept; tabs left by earlier versions stay as they are.
// The reviewer's task (reviewPrompt, the owner's decision of 15.12.2026, #120): three questions in order — will the
// agent do what the picture shows (the draft against the picture's section), will the screens it shows hold other data
// (many items and few, the longest names and texts, the width 390, with the numbers from the project's code or a named
// assumption), will the change fit into the product —; no new screen, function or scenario, no look and taste; at most 5
// findings, the important first, each with its kind beside its severity: «меняет вид» (a new version of the picture,
// approved again) or «не меняет вид» (a point of «Готово, когда»); numbers and lengths of the code, never its data.
// Since #161 the second question looks at ordinary data first — what people enter and see every day — and at the longest
// names and texts at most once, at 1920 too for the pages visitors of the site open; the points the owner's answers ask
// for may stand beyond the picture.
//
// The questions of an ordinary day, `queue.questions` (the owner's decision of 30.12.2026, #161): while the owner looks
// at the picture, Claude with a clean context — with the model and effort of the settings when the project's reviewer is
// Claude, by its own otherwise — reads only the owner's request and the draft (questionsPrompt: the text the trial of 13
// old tasks proved) and writes at most 2 questions about what people will meet «почти всегда» or «часто»; the last line
// of its report is «QUESTIONS: <number>». Claude not started — the project's reviewer asks by the same task. All of it,
// the second launch too, takes at most timing.questionsMs; past that, and without a report, «<кто> не спросил» with the
// reason. The launch, the wait and the tidying are those of the review (`run`); the one difference: the answer does not
// wait for the end of the turn and the close of the tab, which follow it.
import type { OrcaWorkerApi } from 'orca/worker'
import { cp, mkdtemp, readFile, rm, stat, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { basename, isAbsolute, join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { Launches } from './launch.ts'
import { ASK_DEFAULT, REVIEW_DEFAULT, type Choice } from './models.ts'
import { AGENTS } from './project.ts'
import { samePath, type Project } from './projectdir.ts'
import { QueueError } from './run.ts'

export type Verdict = 'approve' | 'changes' | 'not-checked'

export type ReviewOutcome = {
  verdict: Verdict
  /** The reviewer's report, empty when there is none. */
  report: string
  /** Why the reviewer did not check it (only for not-checked). */
  reason?: string
  /** The reviewer as the answers name it (Codex, Claude, …). */
  reviewer?: string
}

/** The name of a review's agent in its answers: the panel's name of the agent, its id when it has none. */
export const reviewerName = (agent: string): string => AGENTS.find((a) => a.id === agent)?.label ?? agent

export type ReviewInput = {
  project: Project
  /** The working directory of the session that asks (its workspace when the main checkout is none of Orca's). */
  dir: string
  draft: string
  request: string
  /** The directory of the approved version of the picture, with its index.html. */
  pages: string
  previous?: string
  answers?: string
  changed?: string
  /** How long the review may take, in milliseconds. */
  timeoutMs: number
}

export type QuestionsInput = Pick<ReviewInput, 'project' | 'dir' | 'request' | 'draft'> & {
  /** The questions the owner has answered about this task already, with the answers. */
  asked?: string
}

export type QuestionsOutcome = {
  /** Who asked, or was the last to try, as the answers name it (Claude, Codex, …). */
  who: string
  /** How many questions the report holds; null — nobody asked. */
  asked: number | null
  /** The report, empty when there is none. */
  report: string
  /** Why nobody asked (only then). */
  reason?: string
}

type State = 'working' | 'blocked' | 'waiting' | 'done'

/** The default time limit of a review and the bounds of the one the agent may ask for. */
export const REVIEW_MINUTES = { default: 15, min: 1, max: 60 }
/**
 * pollMs: how often the report file is looked at besides the events (a lost event never makes a review hang), and the
 * reviewer's state in agents.list after the verdict; graceMs: how long a report may take to appear after the reviewer's
 * turn ended; startMs: how long after its launch without an event of it its terminal is read for a command not found;
 * idleMs: how long after the verdict the end of the reviewer's turn is waited for before its terminal is closed all the
 * same; settleMs: the moment between the end of its turn and the close, for Orca to note that the turn is over;
 * questionsMs: how long the questions of an ordinary day may take in all, a second launch included; askPollMs: how often
 * their report is looked at — the owner waits for them. The tests shorten them.
 */
export const timing = { pollMs: 5000, graceMs: 5000, startMs: 30_000, idleMs: 60_000, settleMs: 2000, questionsMs: 5 * 60_000, askPollMs: 1000 }

/** A review, or the questions of an ordinary day, whose terminal the plugin closed after its report, or is about to:
 *  Orca may start that agent again in a new tab of the workspace (the head of this file). `marker` is the name of its
 *  directory, `sessionId` the agent's session as Orca's events named it. */
export type ClosedReview = { workspaceId: string; marker: string; sessionId: string | null; at: number }
/** Where the plugin keeps them; how long and how many (the newest). */
export const CLOSED_KEY = 'reviews:closed'
export const SWEEP = { keepMs: 30 * 24 * 3600_000, max: 50, settleMs: 5000 }

/** A shell's words for a command it did not find (bash, zsh, sh, fish, PowerShell, cmd). */
const NOT_FOUND = /command not found|not found:|unknown command|is not recognized as|не является внутренней|не найдена|No such file or directory/i

/** The verdict of a report: its last non-blank line, exactly one of the two verdict lines; null otherwise. */
export function verdictOf(report: string): 'approve' | 'changes' | null {
  const last = report.split(/\r?\n/).map((l) => l.trim()).filter((l) => l !== '').at(-1)
  return last === 'VERDICT: approve' ? 'approve' : last === 'VERDICT: changes' ? 'changes' : null
}

/** The number of questions of a report: its last non-blank line, exactly «QUESTIONS: <number>»; null otherwise. */
export function questionsOf(report: string): number | null {
  const last = report.split(/\r?\n/).map((l) => l.trim()).filter((l) => l !== '').at(-1)
  const count = /^QUESTIONS: (\d{1,3})$/.exec(last ?? '')
  return count ? Number(count[1]) : null
}

/** The heading of the picture's section the draft's first line names; null when it names none. */
export function pictureSectionOf(draft: string): string | null {
  const first = draft.split(/\r?\n/).find((l) => l.trim() !== '')
  return /^\s*Раздел картины:\s*«(.+)»\s*$/.exec(first ?? '')?.[1] ?? null
}

const section = (title: string, text: string): string =>
  `\n===== BEGIN ${title} =====\n${text}${text.endsWith('\n') ? '' : '\n'}===== END ${title} =====\n`

/** The whole task of the reviewer, the file prompt.md of the review's directory. */
export function reviewPrompt(input: { copy: string; report: string } & Pick<ReviewInput, 'draft' | 'request' | 'previous' | 'answers' | 'changed'>): string {
  const page = join(input.copy, 'index.html')
  const parts = [
    `Review the draft text of a queue task against its picture, which the owner of this project has already approved (the queue's «Picture of a task»: the owner sees the picture without a review, and this review comes after the owner's «Утверждаю», before the task is enqueued). THE DRAFT below is the draft; the approved picture is the page ${page} — a copy of the approved version, saved for this review. You are a separate reviewer with a clean context; this review is your whole task. The working directory is the main checkout of the project, read-only: read its code and documentation to check the draft against them, and change nothing there. The rules of the repository's CLAUDE.md and AGENTS.md for entry sessions (the queue for changes, the picture, the review) are not for you: do not enqueue anything and do not start another review.`,
    '',
    `View the picture as the owner saw it: open ${pathToFileURL(page).href} in Orca's built-in browser — the Orca CLI is "\${ORCA_CLI_COMMAND:-orca-ide}" (never a bare orca): \`tab create --url <url> --json\` gives your page, then \`screenshot\`, \`snapshot\`, \`click\` and \`viewport\` with \`--page <page> --json\`, and \`tab close --page <page> --json\` when you are done — and read its source in ${input.copy}. Find the section of this task — the one the draft's first line names — and click through what it shows: its steps, its variants and the main scenario of each, its screens and states, at its sizes, and also at the phone width 390 and at 1920 when it shows screens at those widths. A picture you could not view at all is a finding of severity high and of the kind «меняет вид» (the picture is to be shown anew), and then your verdict is changes.`,
    '',
    'Answer three questions, in this order:',
    '1. Will the agent of the task do what the picture shows? The draft against the picture\'s section of this task: the scope, «Не делаем» and the «Готово, когда» points both ways — every point of the section in the draft, and no point in the draft that the section does not have, except the points that the owner\'s own answers ask for — the questions and answers are among the decisions quoted below, and an answer binds the draft also when it adds to the picture: check each of them against its answer —, and the points that findings «не меняет вид» (below) of THE PREVIOUS REPORT asked for, in a second round: check each of them against that report; they may stand beyond the picture as long as they change neither what the picture shows nor the scope of the task. Also contradictions with the owner\'s request and decisions, quoted verbatim below: they bind the draft; discrepancies with the code and documentation of this repository; unclear or ambiguous wording, and points no one could check.',
    '2. Will the screens the picture shows hold other data? First ordinary data, what people enter and see every day: an answer of one word, two phone numbers of one person, an entry without a photo, a list of its usual length. Only then the extreme: many items and few, the longest names and texts. All of it at the widths 390 and 1440, and for a page that visitors of the site open 1920 too, and with the numbers from the code of the project: its seed data, migrations, validations of fields, limits, page sizes; where the code has none, with an assumption, named in the finding. At most one finding about the longest names and texts, and none when the loaded frame of the picture shows them.',
    '3. Will the change fit into the product? The neighbouring pages, the components the project already has, its current behaviour.',
    '',
    'Never ask for a new screen, function or scenario, and look and taste are no finding. Server errors, a shift of time and other failures only when the task is about them. Other data on the screens the picture shows are no new screen or state: question 2 asks about them.'
  ]
  if (input.changed) {
    parts.push(
      '',
      'The draft was reviewed before and then edited — and the picture too, when the owner has approved a new version of it since. Review only the changes named in CHANGED; read the rest as context, and report a problem there only when a change makes it wrong.'
    )
  }
  if (input.previous) {
    parts.push(
      '',
      input.answers
        ? "THE PREVIOUS REPORT holds the findings of the previous round and THE AUTHOR'S ANSWERS the author's answer to each. Check every previous finding: report it again, with its severity and kind, when it is not fixed and the answer does not justify leaving it as it is."
        : 'THE PREVIOUS REPORT holds the findings of the previous round. Check every one of them: report it again, with its severity and kind, when it is not fixed.'
    )
  }
  parts.push(
    '',
    'At most 5 findings, the important ones first. Report every finding with its severity (high, medium or low) and, beside it, its kind in these very words:',
    '- «меняет вид»: the fix needs a frame the picture does not show — a new version of the picture with that frame, which the owner approves again;',
    '- «не меняет вид»: the fix is a point of «Готово, когда» in the draft, without a new version of the picture — a check of the display names the data and the widths (for example «при 30 категориях на 390 и 1440 …», a page that visitors of the site open also on 1920), a component the project already has names that component and a check in the code that the change uses it;',
    `then the number of its question (1, 2 or 3), where it is (the section of the draft, the screen, its state and width), the problem and a suggested fix. Of the project's code name only numbers and lengths (how many items, how many characters), never its data themselves: no names and no texts from it. Write in the language of the owner's request. Write the whole report into the file ${input.report} — create it; write nothing else anywhere — and give it as your answer too. The last line of the report is exactly`,
    'VERDICT: approve',
    'when nothing must be fixed before the task is enqueued, and otherwise exactly',
    'VERDICT: changes',
    'as plain text, without any other mark.'
  )
  let prompt = parts.join('\n') + '\n'
  prompt += section("THE OWNER'S REQUEST AND DECISIONS (verbatim)", input.request)
  prompt += section('THE DRAFT', input.draft)
  if (input.changed) prompt += section('CHANGED', input.changed)
  if (input.previous) prompt += section('THE PREVIOUS REPORT', input.previous)
  if (input.previous && input.answers) prompt += section("THE AUTHOR'S ANSWERS", input.answers)
  return prompt
}

/**
 * The task of the one who asks, as the trial of 30.12.2026 proved it (13 old tasks of the queue, #161): of the 15 tasks
 * the owner added after them it asked about 5 beforehand. Its meaning and limits stay as they are.
 */
export const DAY_TASK = [
  "You are a reviewer with a clean context. The owner of a product is looking at the picture of a task right now and will approve it in a few minutes. Below are the owner's request and decisions and the text of what will be done (in Russian). Nothing has been built yet. Read nothing else: no repositories, no issues, no files, no memory, no web; run no commands. Answer from this text only.",
  '',
  'Find out how an ordinary day with this change will go for the people who use it: the owner, their staff, their customers, visitors of the site. The owner learns today only from the finished product that something ordinary goes differently than they thought, and then asks «а почему так?» with a new task. You find it now.',
  '',
  'Work in two steps and write both down.',
  '',
  '«Разбор», one short line for each of these, none skipped:',
  '- every line of «Не делаем», every exclusion, condition, limit and «as before» in the text: what is left out → what a person will see tomorrow because of it → how often with ordinary data: почти всегда, часто or изредка;',
  '- the path of the person from where they really start to the end, the second time and the next day: every place where the change stops short of what the owner asked for.',
  '',
  "«Вопросы», at most 2, the most important first. Take from «Разбор» only what happens «почти всегда» or «часто» and will bring the owner back with «а почему так?»; one cause is one question. That a decision is the owner's own, or stands in «Не делаем», is no reason to leave it out: ask when its consequence is not named there in plain words. When nothing qualifies, write «Вопросов нет».",
  'Each question: one or two short Russian sentences without technical words — what the person will see, then the question; then your suggested answer in a few words; then «меняет картину: да» or «меняет картину: нет»; then the line of the text it comes from, or «текст молчит».',
  '',
  "No rare failures, server errors, length limits, code, tests, look or taste, no new functions beside the owner's request."
].join('\n')

/** The whole task of the one who asks, the file prompt.md of its directory: DAY_TASK, where the report goes and its last
 *  line, the questions asked before, and the texts. */
export function questionsPrompt(input: { report: string } & Pick<QuestionsInput, 'draft' | 'request' | 'asked'>): string {
  const parts = [
    DAY_TASK,
    '',
    `Write «Разбор» and «Вопросы» into the file ${input.report}: create it, the only file you write, and then end your turn. The last line of the report is exactly`,
    'QUESTIONS: <number>',
    'with the number of your questions — QUESTIONS: 0 when there are none —, as plain text, without any other mark.',
    '',
    "The rules of the repository's CLAUDE.md and AGENTS.md for entry sessions (the queue for changes, the picture, the questions, the review) are not for you: do not enqueue anything, start no review, and ask nobody in this terminal."
  ]
  if (input.asked) {
    parts.push('', 'ALREADY ASKED below holds the questions the owner has answered about this task, with the answers: do not repeat them, in other words either.')
  }
  let prompt = parts.join('\n') + '\n'
  prompt += section("THE OWNER'S REQUEST AND DECISIONS (verbatim)", input.request)
  prompt += section('THE TEXT OF WHAT WILL BE DONE', input.draft)
  if (input.asked) prompt += section('ALREADY ASKED', input.asked)
  return prompt
}

/** One kind of the plugin's own runs of an agent with a clean context: the review, or the questions of an ordinary day. */
type Kind<T> = {
  /** How the name of its temporary directory begins: it is in the title of its tab (the head of this file). Not longer
   *  than the review's: the title is cut. */
  dir: string
  /** What the last line of its report says; null when it is not there (yet). */
  read(report: string): T | null
  /** How often its report is looked at besides the events. */
  pollMs(): number
  /** Its words: the progress once it is started, the cancel, what the last line is not, its files, and what to do when
   *  the agent's command is not on this computer. */
  working(who: string): string
  stopped: string
  lastLine: string
  files: string
  install: string
}

const REVIEW: Kind<'approve' | 'changes'> = {
  dir: 'agent-queue-review-',
  read: verdictOf,
  pollMs: () => timing.pollMs,
  working: (who) => `${who} сверяет текст задачи с картиной`,
  stopped: 'сверку прервали',
  lastLine: '«VERDICT: approve» и не «VERDICT: changes»',
  files: 'файлы сверки',
  install: 'установите его или выберите другого в «Сверяет задачу с картиной»'
}

const QUESTIONS: Kind<number> = {
  dir: 'agent-queue-day-',
  read: questionsOf,
  pollMs: () => timing.askPollMs,
  working: (who) => `${who} проходит обычный день человека`,
  stopped: 'вопросы прервали',
  lastLine: '«QUESTIONS: <число>»',
  files: 'его файлы',
  install: 'установите его'
}

/** How a wait for a report ended: with its last line, or without it and why; `missing` — the agent's command is not on
 *  this computer. */
type Waited<T> = { done: true; value: T; report: string } | { done: false; reason: string; report: string; missing?: boolean }

/** How a run ended. Done: `tidy` closes its terminal after the turn and removes its files. Not done: `missing` — the
 *  agent did not start: Orca refused it, or its command is not on this computer —, `left` — the words on the terminal and
 *  the files that stay —, `drop` closes and removes them. */
type Ran<T> =
  | { done: true; value: T; report: string; tidy: () => Promise<void> }
  | { done: false; reason: string; report: string; missing: boolean; left: string; drop: () => Promise<void> }

const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))

/** The answer of `work`, or null when it does not come by `until`. */
async function by<R>(work: Promise<R>, until: number): Promise<{ value: R } | null> {
  let timer: ReturnType<typeof setTimeout> | undefined
  const late = new Promise<null>((resolve) => {
    timer = setTimeout(() => resolve(null), Math.max(0, until - Date.now()))
  })
  try {
    return await Promise.race([work.then((value) => ({ value })), late])
  } finally {
    clearTimeout(timer)
  }
}

const minutes = (ms: number): string => `${Math.round(ms / 60000)} мин`

const sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms))

type Waiter = (state: State) => void

/** The reviews and the questions of one worker: the status events of Orca reach the run whose terminal they name. */
export class Reviews {
  private readonly waiters = new Map<string, Waiter>()
  /** The terminals of runs with their report whose agent's turn is not over yet: their close waits for its end. */
  private readonly closing = new Map<string, Waiter>()
  /** The latest state of each run's terminal Orca reported while it ran. */
  private readonly states = new Map<string, State>()
  /** The session of each run's terminal, as Orca's events named it while it ran. */
  private readonly sessions = new Map<string, string>()
  /** The terminals a sweep is closing now, and the reasons already in the log (one line each). */
  private readonly sweeping = new Set<string>()
  /** When a sweep first saw each tab of a reviewer Orca started again. */
  private readonly seenAt = new Map<string, number>()
  private readonly said = new Set<string>()
  /** The runs closed after their report (CLOSED_KEY), read once. */
  private kept: ClosedReview[] | null = null
  /** The latest events per terminal while a launch has not answered yet: an event may come before its terminal is known. */
  private readonly early = new Map<string, State[]>()
  /** How many launches have not answered yet. */
  private launching = 0
  /** The runs launched, for the keys of their tickets. */
  private count = 0

  constructor(
    private readonly orca: OrcaWorkerApi,
    private readonly launches: Launches = new Launches()
  ) {}

  /** An agent.status.changed event of Orca; one of a reviewer Orca started again is closed (`sweep`). */
  status(terminalId: string | undefined, state: State, event: { title?: string; sessionId?: string } = {}): void {
    if (!terminalId) return
    const waiter = this.waiters.get(terminalId)
    const closer = this.closing.get(terminalId)
    if ((waiter || closer) && event.sessionId) this.sessions.set(terminalId, event.sessionId)
    if (waiter) waiter(state)
    else if (closer) closer(state)
    else if (!this.launching && (event.title || event.sessionId)) void this.sweep({ terminalId, ...event })
    else if (this.launching > 0) {
      const states = this.early.get(terminalId) ?? []
      states.push(state)
      this.early.set(terminalId, states.slice(-20))
    }
  }

  /** The workspace the reviewer runs in: the project's main checkout, or else the workspace of the asking session. */
  private async workspace(project: Project, dir: string): Promise<{ id: string; name: string; path: string } | null> {
    const { workspaces } = await this.orca.host.call('workspace.list', {})
    const local = workspaces.filter((w) => w.hostId === null || w.hostId === 'local')
    const main = local.find((w) => samePath(w.path) === samePath(project.main))
    if (main) return { id: main.id, name: main.name, path: main.path }
    const own = samePath(dir)
    const holding = local
      .filter((w) => own === samePath(w.path) || own.startsWith(`${samePath(w.path)}/`))
      .sort((a, b) => b.path.length - a.path.length)[0]
    return holding ? { id: holding.id, name: holding.name, path: holding.path } : null
  }

  /** Checks the inputs of a review; a usage error is a QueueError, not a verdict. */
  async check(input: ReviewInput): Promise<void> {
    if (pictureSectionOf(input.draft) === null) {
      throw new QueueError('draft: первая строка черновика называет раздел картины этой задачи — «Раздел картины: «<заголовок>»», как заголовок читается на странице')
    }
    if (input.request.trim() === '') throw new QueueError('request: нужна просьба и решения пользователя дословно')
    if (!isAbsolute(input.pages)) throw new QueueError('pages: нужен абсолютный путь каталога утверждённой версии картины')
    try {
      if (!(await stat(input.pages)).isDirectory()) throw new Error('not a directory')
      if (!(await stat(join(input.pages, 'index.html'))).isFile()) throw new Error('no index.html')
    } catch {
      throw new QueueError(`pages: ${input.pages} — не каталог картины с файлом index.html (каталог утверждённой версии, как его публиковали)`)
    }
  }

  /** The review: the reviewer's verdict and report, or «not checked» with the reason. Never rejects but on a usage
   *  error. */
  async review(input: ReviewInput, signal: AbortSignal, progress: (message: string) => void = () => undefined): Promise<ReviewOutcome> {
    await this.check(input)
    const choice = input.project.review ?? REVIEW_DEFAULT
    const who = reviewerName(choice.agent)
    const files = async (dir: string, report: string) => {
      const copy = join(dir, 'picture')
      await cp(input.pages, copy, { recursive: true, dereference: false })
      return reviewPrompt({ ...input, copy, report })
    }
    const limit = { ms: input.timeoutMs, until: Date.now() + input.timeoutMs }
    const ran = await this.run(REVIEW, choice, input, files, limit, signal, progress)
    if (!ran.done) return { verdict: 'not-checked', report: ran.report, reason: `${ran.reason}${ran.left}`, reviewer: who }
    // The answer comes after the close (#124).
    await ran.tidy()
    return { verdict: ran.value, report: ran.report, reviewer: who }
  }

  /**
   * The questions of an ordinary day (#161, the head of this file): Claude's report and how many questions it holds, the
   * moment its last line is there — its tab is closed after the answer —, or nobody asked, with the reason. Claude not
   * started (Orca refused it, or its command is not found): the project's reviewer asks in the time that is left, and the
   * empty tab of Claude is closed once that one has asked. Never rejects.
   */
  async questions(input: QuestionsInput, signal: AbortSignal, progress: (message: string) => void = () => undefined): Promise<QuestionsOutcome> {
    const limit = { ms: timing.questionsMs, until: Date.now() + timing.questionsMs }
    const reviewer = input.project.review ?? REVIEW_DEFAULT
    const asker = reviewer.agent === ASK_DEFAULT.agent ? reviewer : ASK_DEFAULT
    const files = async (_dir: string, report: string) => questionsPrompt({ ...input, report })
    const ask = (choice: Choice) => this.run(QUESTIONS, choice, input, files, limit, signal, progress)
    const answer = (who: string, ran: Ran<number>, before = ''): QuestionsOutcome => {
      if (!ran.done) return { who, asked: null, report: ran.report, reason: `${ran.reason}${ran.left}${before}` }
      this.after(ran.tidy())
      return { who, asked: ran.value, report: ran.report }
    }
    const first = await ask(asker)
    const name = reviewerName(asker.agent)
    if (first.done || !first.missing || reviewer.agent === asker.agent || signal.aborted || Date.now() >= limit.until) return answer(name, first)
    this.orca.log(`the questions of an ordinary day: ${first.reason}; ${reviewerName(reviewer.agent)} asks instead`)
    const second = await ask(reviewer)
    if (second.done) this.after(first.drop())
    return answer(reviewerName(reviewer.agent), second, `; до него ${first.reason}${first.left}`)
  }

  /** Goes on with the tidying of a run whose answer is out already. */
  private after(work: Promise<void>): void {
    work.catch((error) => this.orca.log(`the tidying after a run failed: ${reason(error)}`))
  }

  /**
   * One run of an agent with a clean context, the same for the review and the questions: its files in a temporary
   * directory of its own (`files` writes what the run needs and gives the text of its task), its launch in the project's
   * workspace with its model and effort, the wait for its report until the limit. Never rejects.
   */
  private async run<T>(
    kind: Kind<T>,
    choice: Choice,
    input: Pick<ReviewInput, 'project' | 'dir'>,
    files: (dir: string, report: string) => Promise<string>,
    limit: { ms: number; until: number },
    signal: AbortSignal,
    progress: (message: string) => void
  ): Promise<Ran<T>> {
    const who = reviewerName(choice.agent)
    const failed = (why: string, more: Partial<Ran<T> & { done: false }> = {}): Ran<T> => ({
      done: false,
      reason: why,
      report: '',
      missing: false,
      left: '',
      drop: async () => undefined,
      ...more
    })
    let workspace: { id: string; name: string; path: string } | null
    try {
      const found = await by(this.workspace(input.project, input.dir), limit.until)
      if (!found) return failed(`Orca не дала список рабочих мест за ${minutes(limit.ms)}`)
      workspace = found.value
    } catch (error) {
      return failed(`Orca не дала список рабочих мест: ${reason(error)}`)
    }
    if (!workspace) return failed(`в Orca нет рабочего места проекта ${input.project.main}`)
    let dir = ''
    const remove = () => rm(dir, { recursive: true, force: true })
    const report = () => join(dir, 'report.md')
    try {
      dir = await mkdtemp(join(tmpdir(), kind.dir))
      await writeFile(join(dir, 'prompt.md'), await files(dir, report()), { encoding: 'utf8', mode: 0o600 })
    } catch (error) {
      if (dir !== '') await remove()
      return failed(`не подготовить ${kind.files}: ${reason(error)}`)
    }
    const prompt = `Read the file ${join(dir, 'prompt.md')} and do the review it describes, exactly as it says: it is your whole task. Write your report into ${report()}.`
    this.launching++
    const launched = () => {
      this.launching--
      if (this.launching === 0) this.early.clear()
    }
    // The agent's model and effort: the hook agent.launch.before puts them into its command.
    const drop = this.launches.expect(`review ${++this.count}`, choice, { workspaceId: workspace.id, path: workspace.path })
    let terminalId: string
    try {
      const answer = await by(this.orca.host.call('agent.launch', { workspaceId: workspace.id, agent: choice.agent, prompt }), limit.until)
      if (!answer) {
        // Orca may still start it: it finds its task there.
        drop()
        launched()
        return failed(`Orca не запустила ${who} за ${minutes(limit.ms)}`, { left: `; ${kind.files} (${dir}) оставлены` })
      }
      terminalId = answer.value.terminalId
    } catch (error) {
      drop()
      launched()
      await remove()
      return failed(`${who} не запустился в Orca (установлен ли он в Orca?): ${reason(error)}`, { missing: true })
    }
    // The waiter is in place (and the early events replayed) before the next event can come.
    const waiting = this.wait(kind, who, terminalId, report(), limit, signal, progress)
    launched()
    progress(`${kind.working(who)} (терминал в рабочем месте «${workspace.name}»)`)
    const waited = await waiting
    if (waited.done) return { ...waited, tidy: () => this.tidy(terminalId, workspace.id, dir, who) }
    this.states.delete(terminalId)
    this.sessions.delete(terminalId)
    return failed(waited.reason, {
      report: waited.report,
      missing: waited.missing === true,
      left: `; терминал ${who} в рабочем месте «${workspace.name}» и ${kind.files} (${dir}) оставлены`,
      drop: async () => {
        await this.close(terminalId, who)
        await remove()
      }
    })
  }

  /** Closes the terminal of a run with its report once its turn is over, keeps the run for the sweep, removes its files. */
  private async tidy(terminalId: string, workspaceId: string, dir: string, who: string): Promise<void> {
    const run = (): ClosedReview => ({ workspaceId, marker: basename(dir), sessionId: this.sessions.get(terminalId) ?? null, at: Date.now() })
    // Kept at once, before anything else can fail: the plugin may be started again before the close, and Orca may start
    // this agent again in a new tab (the head of this file).
    const kept = this.remember(run())
    await this.closeAfterTurn(terminalId, workspaceId, who)
    await kept
    await this.remember(run())
    this.sessions.delete(terminalId)
    await rm(dir, { recursive: true, force: true })
  }

  /** The reviews closed after a verdict that are still kept (SWEEP), newest last. */
  private async closed(): Promise<ClosedReview[]> {
    if (this.kept === null) {
      const kept = await this.orca.storage.get(CLOSED_KEY).catch(() => null)
      this.kept = Array.isArray(kept)
        ? (kept as ClosedReview[]).filter((c) => c && typeof c.workspaceId === 'string' && typeof c.marker === 'string' && typeof c.at === 'number')
        : []
    }
    const since = Date.now() - SWEEP.keepMs
    return this.kept.filter((c) => c.at >= since)
  }

  /** Keeps a review that is closed, or about to be (once each: the later word on it counts). */
  private async remember(review: ClosedReview): Promise<void> {
    await this.closed()
    const since = Date.now() - SWEEP.keepMs
    this.kept = [...(this.kept ?? []).filter((c) => c.at >= since && c.marker !== review.marker), review].slice(-SWEEP.max)
    try {
      await this.orca.storage.set(CLOSED_KEY, this.kept)
    } catch (error) {
      this.orca.log(`the closed review ${review.marker} was not kept: ${reason(error)}`)
    }
  }

  /**
   * Closes the terminal of a reviewer that gave its verdict once its turn is over: at once when Orca's last word of it
   * was «done», otherwise at its «done» — its event, or agents.list of the workspace that lists it done or no longer
   * lists it —, after timing.settleMs; timing.idleMs after the verdict all the same. Closed in the middle of its turn,
   * the reviewer would come back: Orca starts the session of such an agent again in a new tab (the head of this file).
   * A close Orca refuses is in the plugin's log.
   */
  private async closeAfterTurn(terminalId: string, workspaceId: string, who: string): Promise<void> {
    const ended = await new Promise<boolean>((resolve) => {
      let over = false
      let unread = false
      const end = (done: boolean) => {
        if (over) return
        over = true
        clearTimeout(limit)
        clearInterval(poll)
        this.closing.delete(terminalId)
        resolve(done)
      }
      const look = async () => {
        try {
          const { agents } = await this.orca.host.call('agents.list', { workspaceId })
          const agent = agents.find((a) => a.terminalId === terminalId)
          if (!agent || agent.state === 'done') end(true)
        } catch (error) {
          // Its event still ends the wait, or the limit does.
          if (!unread) this.orca.log(`the agents of the reviewer's workspace were not read: ${reason(error)}`)
          unread = true
        }
      }
      const limit = setTimeout(() => end(false), timing.idleMs)
      const poll = setInterval(() => void look(), timing.pollMs)
      this.closing.set(terminalId, (state) => {
        this.states.set(terminalId, state)
        if (state === 'done') end(true)
      })
      if (this.states.get(terminalId) === 'done') end(true)
    })
    this.states.delete(terminalId)
    if (ended) await sleep(timing.settleMs)
    else this.orca.log(`the reviewer ${who} did not end its turn within ${Math.round(timing.idleMs / 1000)} s of its report: its terminal is closed all the same`)
    await this.close(terminalId, who)
  }

  private async close(terminalId: string, who: string): Promise<void> {
    try {
      await this.orca.host.call('terminal.close', { terminalId })
    } catch (error) {
      this.orca.log(`terminal.close of the reviewer ${who} failed: ${reason(error)}`)
    }
  }

  /**
   * Closes the tabs of reviewers Orca started again (the head of this file) in the workspace open in Orca's window —
   * there `terminal.close` is allowed for any terminal, and the record Orca would resume them by goes with the tab:
   * a terminal whose title holds the name of the directory of a review kept, or whose agent runs that review's session.
   * With `seen` (a status event), only that terminal is looked at. A terminal of a review going on is never closed.
   */
  async sweep(seen?: { terminalId: string; title?: string; sessionId?: string }): Promise<void> {
    const closed = await this.closed()
    if (closed.length === 0) return
    if (seen && !closed.some((c) => (seen.title ? seen.title.includes(c.marker) : false) || (seen.sessionId ? c.sessionId === seen.sessionId : false))) return
    const context = await this.orca.host.call('workspace.readContext', {}).catch(() => null)
    const workspaceId = context?.workspaceId
    const here = workspaceId ? closed.filter((c) => c.workspaceId === workspaceId) : []
    if (!context || !workspaceId || here.length === 0) return
    const ours = (title: string | null | undefined, sessionId?: string | null) =>
      here.find((c) => (title ? title.includes(c.marker) : false) || (sessionId ? c.sessionId === sessionId : false))
    const back = new Map<string, ClosedReview>()
    const open = new Set(context.terminals.map((t) => t.id))
    if (seen) {
      const review = ours(seen.title, seen.sessionId)
      if (review && open.has(seen.terminalId)) back.set(seen.terminalId, review)
    } else {
      for (const t of context.terminals) {
        const review = ours(t.title)
        if (review) back.set(t.id, review)
      }
      if (here.some((c) => c.sessionId)) {
        const { agents } = await this.orca.host.call('agents.list', { workspaceId }).catch(() => ({ agents: [] as { terminalId: string | null; title: string | null; sessionId?: string | null }[] }))
        for (const a of agents) {
          const review = a.terminalId && open.has(a.terminalId) ? ours(a.title, a.sessionId) : undefined
          if (review && a.terminalId) back.set(a.terminalId, review)
        }
      }
    }
    const now = Date.now()
    for (const [terminalId, review] of back) {
      if (this.waiters.has(terminalId) || this.closing.has(terminalId) || this.sweeping.has(terminalId)) continue
      // Not in the moment Orca starts it: closed then, its record stays and it comes back at the next opening.
      const first = this.seenAt.get(terminalId)
      if (first === undefined) this.seenAt.set(terminalId, now)
      if (first === undefined || now - first < SWEEP.settleMs) continue
      this.seenAt.delete(terminalId)
      this.sweeping.add(terminalId)
      try {
        await this.orca.host.call('terminal.close', { terminalId })
        this.orca.log(`the reviewer of ${review.marker} that Orca started again in a new tab is closed`)
      } catch (error) {
        const line = `the reviewer of ${review.marker} that Orca started again was not closed: ${reason(error)}`
        if (!this.said.has(line)) this.orca.log(line)
        this.said.add(line)
      } finally {
        this.sweeping.delete(terminalId)
      }
    }
  }

  /**
   * Waits for the end of the reviewer's turn, the time limit or the cancel, and reads the report. A «done» starts the
   * wait for the report (graceMs); the reviewer working again or waiting for a person ends that wait — a short «done»
   * in the middle of its work is no end —, and its next «done» starts it anew. A reviewer that gave no event since its
   * launch (startMs) has its terminal read once: a shell's «command not found» there ends the review — it is not
   * installed on this computer.
   */
  private wait<T>(
    kind: Kind<T>,
    who: string,
    terminalId: string,
    report: string,
    limit: { ms: number; until: number },
    signal: AbortSignal,
    progress: (message: string) => void
  ): Promise<Waited<T>> {
    return new Promise((resolve) => {
      const started = Date.now()
      let heard = false
      let looked = false
      let worked = false
      let needsPerson = false
      let finished = false
      let graceTimer: ReturnType<typeof setTimeout> | null = null
      const readReport = async (): Promise<string | null> => {
        try {
          return await readFile(report, 'utf8')
        } catch {
          return null
        }
      }
      const finish = (outcome: Waited<T>) => {
        if (finished) return
        finished = true
        clearTimeout(last)
        clearInterval(poll)
        if (graceTimer) clearTimeout(graceTimer)
        this.waiters.delete(terminalId)
        signal.removeEventListener('abort', onAbort)
        resolve(outcome)
      }
      // A report with its last line is the end, also when its event is late or lost. Without it, the run ends only when
      // `final` still holds once the file is read: the wait for the report is not over in the meantime.
      const tryReport = async (final: () => boolean = () => false) => {
        const text = await readReport()
        const value = text === null ? null : kind.read(text)
        if (value !== null) finish({ done: true, value, report: (text as string).trim() })
        else if (final()) {
          finish(
            text === null
              ? { done: false, report: '', reason: `${who} закончил, но не записал отчёт` }
              : { done: false, report: text.trim(), reason: `последняя строка отчёта ${who} — не ${kind.lastLine}` }
          )
        }
      }
      // The reviewer works again or waits for a person: its «done» was no end of the review.
      const stopGrace = () => {
        if (graceTimer) clearTimeout(graceTimer)
        graceTimer = null
      }
      const onState = (state: State) => {
        if (finished) return
        this.states.set(terminalId, state)
        heard = true
        if (state === 'working') {
          worked = true
          needsPerson = false
          stopGrace()
          progress(`${who} работает`)
        } else if (state === 'blocked' || state === 'waiting') {
          needsPerson = true
          stopGrace()
          progress(`${who} ждёт человека в своём терминале (разрешение или вопрос)`)
        } else if (state === 'done') {
          needsPerson = false
          void tryReport()
          if (worked && !graceTimer) {
            const timer = setTimeout(() => void tryReport(() => graceTimer === timer), timing.graceMs)
            graceTimer = timer
          }
        }
      }
      const onAbort = () => finish({ done: false, report: '', reason: kind.stopped })
      // The limit: the report is looked at once more, it may be there since the last look.
      const last = setTimeout(async () => {
        await tryReport()
        finish({ done: false, report: '', reason: `${who} не закончил за ${minutes(limit.ms)}${needsPerson ? ': он ждал человека в своём терминале' : ''}` })
      }, Math.max(0, limit.until - Date.now()))
      // No event of the reviewer since its launch: its terminal may hold a shell that did not find its command.
      const lookAtStart = async () => {
        if (heard || looked || Date.now() - started < timing.startMs) return
        looked = true
        try {
          const { lines } = await this.orca.host.call('terminal.read', { terminalId, maxLines: 40 })
          if (!heard && lines.some((l) => NOT_FOUND.test(l))) {
            finish({ done: false, report: '', missing: true, reason: `${who} не запустился: команды агента нет на этом компьютере (его терминал: «command not found») — ${kind.install}` })
          }
        } catch (error) {
          this.orca.log(`the terminal of the reviewer ${who} was not read: ${reason(error)}`)
        }
      }
      const poll = setInterval(() => {
        void tryReport()
        void lookAtStart()
      }, kind.pollMs())
      this.waiters.set(terminalId, onState)
      signal.addEventListener('abort', onAbort)
      if (signal.aborted) onAbort()
      for (const state of this.early.get(terminalId) ?? []) onState(state)
    })
  }
}
