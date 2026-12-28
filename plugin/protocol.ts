// What the panel asks the worker and what the worker tells the panel (declaration merging of `orca`, as Orca's recipe
// «A panel backed by its own worker» says): both sides import this file, so the names and shapes are checked end to end.
import type { FixedStep, FormValues } from './config.ts'
import type { ModelOptions } from './models.ts'

/** A git project of Orca on this computer: its id in Orca, its name and its main checkout. */
export type ProjectRef = { id: string; name: string; path: string }

/** A project of the picker: `connected` when its main checkout has .agent-queue/config.json. */
export type ProjectChoice = ProjectRef & { connected: boolean }

/**
 * The six steps of a task on screen A3 of the picture, in order: the picture approved, the task taken, the code and the
 * report, the tests, the check against «Готово, когда», the PR and its merge.
 */
export const STEPS = ['picture', 'taken', 'code', 'tests', 'review', 'merge'] as const
export type Step = (typeof STEPS)[number]

/**
 * A step of the screen of a task this computer runs (A3): the six steps, and between «taken» and «code» Orca's setup of
 * the task's workspace (`setup`, task #108) — shown once the agent's terminal said that it waits for the setup (a
 * project whose orca.yaml has `setupAgentStartupPolicy: wait-for-setup`), never in the queue's count of the steps.
 */
export type TaskStep = Step | 'setup'

/** A task of the queue as the panel shows it (screen A2 of the picture). */
export type QueueTask = {
  number: number
  title: string
  url: string
  /** When the issue was created (ms): the order of the queue. */
  createdAt: number
  /** «В работе»: the step the task is at, from the kit's 🤖 comments. */
  step?: Step
  /** «В работе»: since its newest claim (ms); «Ждёт тебя»: since its newest 🤖 comment; null when the thread has none. */
  since?: number | null
  /** «Очередь»: the first task that can be taken. */
  next?: boolean
  /** «Очередь»: «#N» for each open dependency, «#N?» for one that is no issue of the repository. */
  waits?: string[]
  /** «Очередь»: «вернулась с <computer>» — its newest 🤖 comment says a computer gave it back, its workspace not
   *  prepared there (task #108). */
  returnedFrom?: string
  /** «Влито сегодня»: when its PR was merged (ms). */
  mergedAt?: number
  /** «В работе»: what this computer launched its agent with; absent for a task it does not run (the queue's agent). */
  launch?: LaunchView
  /** The issue is labelled `agent:readiness` — a task «Рабочее место для ИИ» (task #125): taken also while the project
   *  is not ready for the work of AI on this computer. */
  readiness?: boolean
  /** «Ждёт тебя» (task #142): why the plugin gave the task to its owner, by its newest 🤖 comment — the agent's turn
   *  is over and its background command goes on for over an hour (`command`), its turn ended without its report
   *  (`idle`), it stopped with an error three times in a row (`errors`); absent — the agent asks, or another block. */
  stall?: StallKind
  /** «В работе» (task #142): when the agent of a task this computer runs stopped with an error (ms) — the plugin goes on
   *  with it by itself; absent otherwise (and for a task another computer runs: the error stays on its computer). */
  failedAt?: number
  /** «В работе» (task #159): the plugin went on with the agent of a task this computer runs by itself over its background
   *  command — why and when (ms) —, until its report is handed in or the owner answers; absent otherwise, and while its
   *  agent stands with an error (`failedAt`). */
  wentOn?: CommandWentOn
}

/** The plugin went on with a task's agent by itself over its background command (task #159), at `at`: the command went on
 *  for over an hour after the turn (`hung`), or it is gone — Orca or the computer restarted — (`lost`). */
export type CommandWentOn = { why: 'hung' | 'lost'; at: number }

/** Why the plugin gave a task to its owner though its agent asks nothing (task #142): see QueueTask.stall. */
export type StallKind = 'command' | 'idle' | 'errors'

/**
 * What the plugin launched a task's agent with: the agent as the panel names it, the model's name from the agent's list
 * (its id when the list has none) and the effort; null — the agent's own setting. `resumed`: what of the choice the
 * agent no longer has — its session resumed after Orca or the agent stopped, which starts it without the choice (Claude
 * keeps its model, not its effort; Codex keeps neither).
 */
export type LaunchView = { agent: string; model: string | null; effort: string | null; resumed?: ('model' | 'effort')[] }

/**
 * The queue of a connected project, read from GitHub by the rules of `agent-queue list`: the open issues of the author gh
 * is logged in as, with any of the labels agent, agent:in-progress, agent:blocked, and their author's 🤖 comments.
 * `waiting` — agent:blocked; `working` — agent:in-progress without agent:blocked; `queued` — the others, in the order
 * of creation; `merged` — the queue's issues whose PR was merged today (this computer's day), newest last.
 */
export type QueueView = {
  projectId: string
  repo: string
  /** A project of the bash kit (its config has no `plugin.queue` «plugin»): the kit takes its tasks. */
  kit: boolean
  /** The agent that does the tasks, as the panel names it (Claude, Codex, …). */
  agent: string
  /** The switch «Очередь включена» of this computer. */
  enabled: boolean
  /** When the queue was read (ms). */
  readAt: number
  waiting: QueueTask[]
  working: QueueTask[]
  queued: QueueTask[]
  merged: QueueTask[]
  /** «На этом компьютере проект не подготовить» (task #108): the setup of the first task of the project on this computer
   *  failed, the task went back to the queue and the queue was switched off here; null (or absent) otherwise. */
  unprepared?: UnpreparedView | null
  /** The base branch of the project as the queue last read it (task #132); null (or absent) when it was not read. */
  base?: BaseView | null
  /** The setup of orca.yaml of the base branch, for the consent of the card «Готовность к работе ИИ» (task #144); null
   *  (or absent) — no setup there, or the base branch was not read. */
  setup?: SetupView | null
}

/**
 * The setup of orca.yaml of a project's base branch as the card «Готовность к работе ИИ» asks to approve it (task
 * #144): `script` — the text the consent covers (the script of `scripts.setup` and the commands of `defaultTabs`, as
 * Orca shows them for its own approval); `unread` — git did not give orca.yaml of the base branch: no consent is asked,
 * the card says why. `prepared` — the setup of a task of the project ran on this computer before: its tasks go on as
 * before without the consent; a project never prepared here waits for it.
 */
export type SetupView = { kind: 'script'; text: string; prepared: boolean } | { kind: 'unread'; why: string; prepared: boolean }

/** Why the plugin kept the workspace of a task Orca did not prepare instead of removing it after the consent (task
 *  #144): changes in its files, commits since it was made, its first state not known, an agent alive in it, or Orca's
 *  removal that did not pass. */
export type KeptWhy = 'changed' | 'commits' | 'unknown' | 'live' | 'failed'

/** «Одобрить» of the consent (task #144): the consent kept (when, this computer's), the tasks stopped by a setup Orca
 *  skipped that went back to the queue — their empty workspaces removed —, and those whose workspace stayed. */
export type ApproveAnswer = { at: number; continued: number[]; kept: { number: number; why: KeptWhy }[] }

/**
 * The base branch of a project, as the queue reads it (task #132): `tests` — its `.agent-queue/config.json` names the
 * command of the full tests (`tests.full`); `empty` — without that command, the branch holds no code (README, LICENSE,
 * .gitignore and the like only: plugin/readiness.ts, isCode), with its top-level files and folders not hidden in `only`.
 * A project without the command takes no ordinary task on any computer — but an empty one, which takes its tasks one at
 * a time.
 */
export type BaseView = { tests: boolean; empty: boolean; only: string[] }

/** The card «На этом компьютере проект не подготовить» over the queue: the task whose setup failed, its exit code. */
export type UnpreparedView = { number: number; title: string; code: number; at: number }

/** A step of a task on screen A3: done (with its time), the one going on now, still to come, or the one where the
 *  plugin stopped the task (`stopped`: the setup failed, Claude Code waits on its first screen — task #108). */
export type StepView = {
  step: TaskStep
  state: 'done' | 'active' | 'pending' | 'stopped'
  /** When it was done, or since when it goes on (ms); null when not known (a task this computer does not lead). */
  at: number | null
  /** «картина утверждена»: the task goes without a picture («без картины», or none). */
  noPicture?: boolean
  /** «код и отчёт»: how many commits the branch has over the base, when the report is in. */
  commits?: number | null
  /** «Orca готовит рабочее место» stopped: the exit code of the setup. */
  code?: number | null
  /** Orca skipped the setup (task #138): «Orca готовит рабочее место» stopped «пропущено», the agent's step stopped
   *  «агент остановлен». */
  skipped?: boolean
  /** «полные тесты»: the commit the plugin tests or tested (40 hex). */
  sha?: string | null
  /** «PR и слияние»: the number of the task's pull request, once there is one. */
  pr?: number | null
  /** «Агент делает код…» (task #142): its agent stopped with an error and the plugin goes on with it by itself — when
   *  (ms), the first line of the error's text from the agent's terminal (200 characters at most; null — not read), whether
   *  it is the loss of the connection, and the try to go on that comes next of how many. */
  error?: StepError | null
  /** «Агент делает код…» (task #159): the plugin went on with its agent by itself over its background command — see
   *  QueueTask.wentOn; never beside `error`. */
  wentOn?: CommandWentOn
}

/** The agent of a task stopped with an error (task #142), as its step shows it: see StepView.error. */
export type StepError = { at: number; text: string | null; network: boolean; attempt: number; of: number }

/**
 * Where a task this computer runs is: claimed, its agent launched (it writes the code and the report), its agent waiting
 * for a person (`waiting`: Orca's status `blocked` or `waiting` — the task is blocked until it is answered, screen A4),
 * the plugin runs the full tests of the commit handed in (`testing`), checks the report and merges the PR (`merging`),
 * runs the steps after the merge and cleans the workspace up (`merged`, until `done`); blocked or stopped for the owner;
 * given back to the queue (`returned`: the setup of its workspace failed on a computer where the project was never
 * prepared — task #108).
 */
export type RunState = 'claimed' | 'launched' | 'waiting' | 'testing' | 'merging' | 'merged' | 'blocked' | 'stopped' | 'returned'

/**
 * Why the plugin stopped a task before its agent worked (task #108): the setup of its workspace failed or Orca's wait for
 * it ran out (`setup`, its exit code — 124 for the wait), or Claude Code waits on its first screen in the agent's
 * terminal (`first-screen`) — `workspace` the workspace's name «#N <title>» —; or Orca skipped the setup orca.yaml asks
 * for and started the agent without it (`skipped`, task #138) — `workspace` the last part of the workspace's path, as
 * Orca made it («agent-issue-12043-2»), `closed` whether the plugin closed the agent's terminal. Task #144: `approved` —
 * the setup of the project was approved here before the skip (the plugin asked Orca to run it, and it did not); `kept`
 * — after the consent the plugin did not remove that workspace, and why.
 */
export type HaltView =
  | { kind: 'setup'; code: number; workspace: string }
  | { kind: 'first-screen'; workspace: string }
  | { kind: 'skipped'; workspace: string; closed: boolean; approved?: boolean; kept?: KeptWhy }

/**
 * How an answer from the panel reaches a waiting task (screen A4): `chat` — into its agent's chat (the agent of this
 * computer waits); `restart` — this computer starts the task's agent again (its session, or anew) with the answer;
 * `queue` — a comment, and agent:blocked off: the task goes back to the queue, and the agent that takes it reads the
 * answer in the thread (a task of the kit); `other` — another computer of the plugin leads it: no answer from this
 * panel.
 */
export type AnswerRoute = 'chat' | 'restart' | 'queue' | 'other'

/** An answer from the panel on its way: the step it is at (the comment in the issue, the agent, the labels) and the
 *  last error, if any. */
export type AnswerView = { text: string; stage: 'comment' | 'agent' | 'labels'; error: string | null }

/** Screen A4: what a task waiting for its owner asks, and how an answer from the panel reaches it. */
export type WaitingView = {
  /** Since when it waits (ms): the question of its agent, or the newest 🤖 comment of the issue; null when not known. */
  since: number | null
  /** What it asks: the agent's last message in its terminal (`agent`), or the newest 🤖 comment of the issue — the
   *  reason of the block (`issue`); null when neither was read. */
  question: { text: string; from: 'agent' | 'issue' } | null
  route: AnswerRoute
  /** «Открыть агента» has the task's workspace to show. */
  canOpen: boolean
  /** An answer from the panel not through yet, or null. */
  answer: AnswerView | null
  /** Why the plugin gave the task to its owner though its agent asks nothing (task #142): its background command goes
   *  on for over an hour — the panel puts its ready answer into «Твой ответ» —, its turn ended without its report, or it
   *  stopped with an error three times; `question` is then the agent's last message, or the error. Absent: it asks. */
  why?: StallKind
  /** Of a background command (task #159): when the plugin last went on with the agent by itself (ms); absent — it did not. */
  wentOnAt?: number
}

/** What «Ответить агенту» did: `done` — the answer reached the task (or it waits no more), and the task's view now. */
export type AnswerOutcome = { done: boolean; view: TaskView | null }

/**
 * A task as screen A3 of the picture shows it. `mine` — this computer leads it (its plugin took it): then the steps
 * come with their times, the report of the agent with its points, and «Открыть агента» and «Остановить» work. A task
 * another computer or the bash kit leads shows its step from the kit's 🤖 comments.
 */
export type TaskView = {
  projectId: string
  number: number
  title: string
  url: string
  /** The agent that does the tasks, as the panel names it, and the task's branch. */
  agent: string
  branch: string
  /** What this computer launched the task's agent with (absent: a task it does not run — `agent` alone). */
  launch?: LaunchView
  /** Where the task is in the queue: in progress, waiting for its owner, queued; merged (this computer merged it). */
  status: 'working' | 'waiting' | 'queued' | 'merged'
  mine: boolean
  /** Who leads the task by its thread (the newest claim), or null. */
  owner: string | null
  /** The state of the task on this computer (null: it does not run it). */
  state: RunState | null
  steps: StepView[]
  /** The report of the agent's self-check, when it is in: its points; `fresh` when its commit is the head of the branch. */
  report: { fresh: boolean; sha: string; points: { text: string; met: boolean | null }[] } | null
  /** The plugin's own full run of the tests (step 4): the commit, how it goes, since when; null before the first. The
   *  line «Полные тесты зелёные» of the report's block is met by a green run of the report's commit. */
  tests: { sha: string; state: 'running' | 'passed' | 'failed'; at: number } | null
  /** The link of the approved picture in force, or null. */
  picture: string | null
  /** Why the task stopped (a block of the plugin), or null. */
  reason: string | null
  /** The card «Задача остановлена» over the steps, while the task is stopped before its agent worked (task #108). */
  halt?: HaltView | null
  /** When and by whom «Остановить» stopped it. */
  stopped: { at: number; by: string } | null
  /** Screen A4, while the task waits for its owner (status `waiting`). */
  waiting?: WaitingView | null
}

/** Why the queue was not read: no config, gh missing or not logged in, GitHub or gh failed. */
export type QueueError =
  | { code: 'not-connected' }
  | { code: 'invalid'; problems: string[] }
  | { code: 'gh-missing' | 'gh-auth' | 'gh'; detail: string }

/** The queue of a project, or why it was not read — with the last queue read, when there is one. */
export type QueueAnswer = { ok: true; queue: QueueView } | { ok: false; error: QueueError; queue: QueueView | null }

/** The counts of the status bar item: over every connected project whose queue was read. */
export type QueueTotals = { projects: number; working: number; waiting: number; failed: string[] }

/** Where a value of the form came from. */
export type Source = 'git' | 'gh' | 'Makefile' | 'package.json' | 'composer.json' | 'config' | 'none'

/** The setup of a new worktree the project has now (shown, never written by the form). */
export type SetupInfo =
  | { kind: 'kit-run'; command: string } // worktree_setup.run of a project of the kit
  | { kind: 'kit-none' } // worktree_setup: null
  | { kind: 'kit-missing' } // no key worktree_setup
  | { kind: 'orca'; script: string } // scripts.setup of orca.yaml, which Orca runs when it creates a workspace
  | { kind: 'orca-none' } // no setup script in orca.yaml

/** An agent of Orca the form offers; `installed` when its command is on this computer. */
export type AgentChoice = { id: string; label: string; installed: boolean }

/** gh and its login to GitHub. */
export type GhState = { ok: true } | { ok: false; problem: 'missing' | 'auth'; detail: string }

/**
 * A project as the form shows it. `status`: `none` — no .agent-queue/config.json; `plugin` — connected by the plugin
 * (`plugin.queue` is `plugin`); `kit` — a project of the bash kit; `invalid` — a config the kit's check refuses
 * (`problems`).
 */
export type ProjectState = {
  project: ProjectRef
  status: 'none' | 'kit' | 'plugin' | 'invalid'
  problems: string[]
  values: FormValues
  sources: { baseBranch: Source; testsFull: Source }
  fixedSteps: FixedStep[]
  setup: SetupInfo
  agents: AgentChoice[]
  /** The models and efforts of the agents that take them (Claude, and Codex by its list on this computer); an agent
   *  without an entry runs with its own («по умолчанию» only). */
  models: Record<string, ModelOptions>
  gh: GhState
  /** The last «Подключить» or «Сохранить» of the project on this computer that no panel has shown yet: given once. */
  saved?: SavedNote | null
}

/** «Сохранено: коммит 3f2a91c в master · новые задачи — Claude · Opus 5.5 · high»: the commit of a save, its base
 *  branch, a connection or a change, and the agent new tasks get («Claude» alone without a model or an effort). */
export type SavedNote = { commit: string; base: string; fresh: boolean; agent: string }

/** The run of «Проверить запуском»: its command, its terminal and how it ended (by the exit code of the command). */
export type CheckState = {
  projectId: string
  command: string
  state: 'running' | 'passed' | 'failed' | 'unknown'
  /** Why the outcome is unknown: the terminal closed, Orca refused it, the line did not begin («not started»). */
  detail?: string
  /** The workspace of the main checkout, whose list of terminals tells a closed one; absent in a state an older version
   *  kept. */
  workspaceId?: string
  terminalId?: string
  /** The mark of the run: `<marker>-start` before the command, `<marker>-pass` or `<marker>-fail` at its end. */
  marker?: string
  /** The line began in its terminal (its mark of the start was seen); absent in a state an older version kept. */
  began?: boolean
  startedAt: number
  endedAt?: number
}

/** Why «Подключить» or «Сохранить» stopped; what the panel tells the owner to do. */
export type SaveError =
  | { code: 'gh-missing' | 'gh-auth'; detail: string }
  | { code: 'not-on-base'; branch: string; base: string }
  | { code: 'diverged' | 'ahead'; base: string; ahead: number; behind: number }
  | { code: 'no-remote-branch'; base: string }
  | { code: 'exists' | 'vanished' }
  | { code: 'invalid'; problems: string[] }
  | { code: 'no-repo' | 'project-name' | 'git' | 'push' | 'labels'; detail: string }
  /** Set by the panel: the worker did not answer the request (a timeout, the worker stopped). */
  | { code: 'request'; detail: string }

/** The outcome of a save: the commit it made (null: none was needed), whether it pushed, the labels it created. */
export type SaveAnswer =
  | { ok: true; commit: string | null; pushed: boolean; labelsCreated: string[] }
  | { ok: false; error: SaveError }

/**
 * «Перевести на плагин» (task 8 of the set): what the move of a project of the bash kit does with its worktree setup —
 * `none`: the kit has no command (worktree_setup null or no key); `add`: the kit's command goes into `scripts.setup` of
 * orca.yaml; `same`: orca.yaml has that command already; `conflict`: orca.yaml has another setup — the owner picks.
 */
export type MoveSetup =
  | { kind: 'none' }
  | { kind: 'add'; command: string }
  | { kind: 'same'; command: string }
  | { kind: 'conflict'; kit: string; orca: string }

/** Why the move stopped, or why it cannot start; what the panel tells the owner. */
export type MoveError =
  | { code: 'setup-choice' }
  | { code: 'automation'; reason: string }
  | { code: 'dirty'; files: string[] }
  | { code: 'orca-yaml'; detail: string }
  | { code: 'not-kit' }
  | SaveError

/** The stage a move of this computer reached: its automation, its commit, its push, done. */
export type MoveStage = 'automation' | 'commit' | 'push' | 'done'

/** A move started on this computer (the plugin's storage), and where it stopped. */
export type MoveRecord = {
  startedAt: number
  stage: MoveStage
  /** The commit of the move, once made; when it was pushed (null: not by this computer). */
  commit: string | null
  pushedAt: number | null
  error: MoveError | null
}

/** What «Перевести на плагин» will do for a project, and whether it may now. */
export type MovePlan = {
  projectId: string
  /** The config of the base branch on origin says `plugin.queue` «plugin»: the move is committed (by any computer). */
  moved: boolean
  /** Why the move cannot start now (gh), or null. */
  blocked: MoveError | null
  /** The kit's automation «<project>: очередь агентов» on this computer: whether Orca has it, and whether it is on. */
  automation: { name: string; found: boolean; enabled: boolean }
  /** The files of the rule of the project: CLAUDE.md and AGENTS.md, or for Boost also .ai/guidelines/agent-queue.md. */
  entryRule: 'files' | 'boost'
  /** Those of them that hold the kit's rule now, which the move takes out (nothing in its place); empty: the move does
   *  not touch them, and the plan has no line about the rule. */
  kitRule: string[]
  setup: MoveSetup
  /** The move of this computer, when one started; `pending` — a step is left to do on this computer (its automation
   *  still on, the commit not pushed, a move that stopped). */
  record: MoveRecord | null
  pending: boolean
}

/** The outcome of «Перевести на плагин»: what it did (`rule`: the kit's rule taken out of the files, or kept — none in
 *  them, or origin had the move already), or why it stopped (nothing after that step was done). */
export type MoveAnswer =
  | { ok: true; commit: string | null; pushed: boolean; automation: 'disabled' | 'off' | 'missing'; rule: 'removed' | 'kept'; setup: MoveSetup['kind'] | 'kit' | 'orca' }
  | { ok: false; error: MoveError; stage: MoveStage }

/**
 * Why a commit of the rule stopped — «Убрать правило», or «Повторить» of a commit left unpushed (the list «Отказы» of
 * task #94; task #106): the project not on the plugin, the main checkout not on the base branch, uncommitted changes in
 * the files of the rule, the base branch diverged from origin or ahead of it, the push failed (its commit stays,
 * unpushed), the commit of a failed push no longer fits on origin/<base>; the files hold the kit's rule (`kit-rule`) or
 * a block with broken markers (`broken`: the file and its markers) — nothing changed then.
 */
export type RuleError =
  | { code: 'not-plugin' | 'kit-rule' }
  | { code: 'broken'; file: string; marks: string }
  | { code: 'dirty'; files: string[] }
  | { code: 'push'; detail: string; commit: string }
  | { code: 'push-diverged'; base: string; commit: string }
  | SaveError

/** What a commit of the rule does: «Убрать правило» (the plugin's rule out of the files); and, made by versions before
 *  0.3.6 only, «Обновить правило» (the short block in place of the old copy) and «Записать правило» (the short block
 *  back) — since 0.3.6 they only send a commit of theirs left unpushed (task #122). */
export type RuleAction = 'update' | 'remove' | 'write'

/** The commit of the rule of this computer that is left unpushed (`push`), or was pushed (`done`, kept until a panel
 *  showed it once): the plugin's storage, key `rule:<project id>`. */
export type RuleRecord = {
  /** What the commit does; absent in a record of 0.3.0 and earlier — an update. */
  action?: RuleAction
  stage: 'push' | 'done'
  /** The commit (40 hex), the base branch it went into, the files it changed. */
  commit: string
  base: string
  files: string[]
  at: number
  error: RuleError | null
}

/** The plugin's rule in a file of the rule: the short block, or the old full copy (v1). */
export type RuleBlockView = { file: string; kind: 'short' | 'old' }

/** The rule in the files of the main checkout of a project of the plugin, for the field «Правило очереди в файлах
 *  проекта» (task #106; since 0.3.6 there only while a block lies there, task #122): where the plugin's rule lies
 *  (`blocks`; empty: no field), whether the files hold the kit's rule (`kit`: no field) or a block with broken markers
 *  (`broken`: the field says so, without a button); and the record of a commit of the rule of this computer, if any. */
export type RulePlan = {
  projectId: string
  base: string
  entryRule: 'files' | 'boost'
  blocks: RuleBlockView[]
  kit: boolean
  broken: { file: string; marks: string } | null
  record: RuleRecord | null
}

/** The outcome of a commit of the rule: the commit in the base branch (null: none was needed — no block left in the
 *  files of origin, or no commit of «Обновить правило» or «Записать правило» left to send) and what it did (for
 *  «Повторить», the action of the commit it pushed; absent: an update), or why it stopped. */
export type RuleAnswer =
  | { ok: true; action?: RuleAction; commit: string | null; base: string; files: string[] }
  | { ok: false; action?: RuleAction; error: RuleError }

declare module 'orca' {
  interface PluginRequests {
    /** The git projects of Orca on this computer, those with .agent-queue/config.json first, and the one to show first. */
    'queue.projects': { input: Record<string, never>; output: { projects: ProjectChoice[]; current: string | null } }
    /** The queue of a connected project, read from GitHub now. */
    'queue.list': { input: { projectId: string }; output: QueueAnswer }
    /** The switch «Очередь включена» of a project on this computer; answers the value stored. */
    'queue.setEnabled': { input: { projectId: string; enabled: boolean }; output: { enabled: boolean } }
    /** What the form shows for a project: its config, or what the plugin found. */
    'queue.project': { input: { projectId: string }; output: ProjectState }
    /** «Подключить» (before: null) or «Сохранить» (before: the values the form showed). */
    'queue.save': { input: { projectId: string; before: FormValues | null; values: FormValues }; output: SaveAnswer }
    /** «Проверить запуском»: runs the command in a terminal of the main checkout. */
    'queue.check': { input: { projectId: string; command: string }; output: CheckState }
    /** The last run of «Проверить запуском» of a project, if any. */
    'queue.checkState': { input: { projectId: string }; output: CheckState | null }
    /** Screen A3: a task of the project's queue with its steps; null when the queue has no such open task. */
    'queue.task': { input: { projectId: string; number: number }; output: TaskView | null }
    /** «Остановить»: stops the agent of a task this computer runs, blocks the task and says so in its issue. */
    'queue.stop': { input: { projectId: string; number: number }; output: TaskView }
    /** «Открыть агента»: shows the terminal of the task's agent (its workspace) in Orca. */
    'queue.openAgent': { input: { projectId: string; number: number }; output: { opened: boolean } }
    /** «Открыть терминал Setup» (task #108): shows the terminal of Orca's setup of the task's workspace (or the workspace). */
    'queue.openSetup': { input: { projectId: string; number: number }; output: { opened: boolean } }
    /** «Ответить агенту» (screen A4): the answer to a waiting task — a comment in its issue, its agent's chat, the
     *  labels. */
    'queue.answer': { input: { projectId: string; number: number; text: string }; output: AnswerOutcome }
    /** What «Перевести на плагин» will do for a project of the kit (and whether a move of this computer is left
     *  unfinished). */
    'queue.movePlan': { input: { projectId: string }; output: MovePlan }
    /** «Перевести на плагин»: the kit's automation off, one commit (the mark, the kit's rule out, orca.yaml) pushed into
     *  the base branch; again after a failure, it does only what is left. `setup` — the owner's choice when orca.yaml
     *  has another setup: keep orca.yaml's, or take the kit's command. */
    'queue.move': { input: { projectId: string; setup: 'orca' | 'kit' | null }; output: MoveAnswer }
    /** The rule in the files of a project of the plugin: where the plugin's block lies for «Убрать правило», and a commit
     *  of the rule of this computer left unpushed. */
    'queue.rulePlan': { input: { projectId: string }; output: RulePlan }
    /** «Убрать правило» of the field «Правило очереди в файлах проекта»: one commit of the files of the rule into the
     *  base branch, pushed; after a failed push, the same commit. «Повторить» of a commit left unpushed sends its own
     *  action — `update` and `write` of earlier versions too, which make no commit of their own since 0.3.6. */
    'queue.ruleChange': { input: { projectId: string; action: RuleAction }; output: RuleAnswer }
    /** «Проверить с агентом» of «Готовность к работе ИИ» (task #125): a new tab in the project's main checkout with its
     *  agent «Делает задачи» and the prompt to check through `queue.readiness`; Orca shows it. */
    'queue.readinessCheck': { input: { projectId: string }; output: { opened: boolean } }
    /** «Одобрить» of «Одобрить подготовку» or «Одобрить и продолжить» (task #144): the consent to the setup of the
     *  project on this computer — only this press of the panel gives it —, then the tasks of the project stopped by a
     *  setup Orca skipped go on: an empty workspace removed, the task back in the queue. */
    'queue.approveSetup': { input: { projectId: string }; output: ApproveAnswer }
  }
  interface PluginPanelEvents {
    /** A run of «Проверить запуском» started or ended. */
    'queue.check.changed': CheckState
    /** The worker read the queue of a project again (after an agent event of Orca, or its minute passed). */
    'queue.list.changed': { projectId: string; answer: QueueAnswer }
    /** A task this computer runs moved on: taken, its agent's status, its report, stopped or blocked. */
    'queue.task.changed': TaskView
  }
}
