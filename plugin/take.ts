// The plugin takes the tasks of a project itself (task 4 of the set, screen A3 of the picture, steps 1–3): instead of the
// Orca automation and the Claude coordinator of the bash kit, the worker takes the next task of a project of the plugin,
// makes an Orca workspace for it with the project's agent and follows that agent through Orca's events.
//
//   candidates(issues, states)       the tasks that may be taken, in the kit's order: the issue number
//   abandoned(issues, now)           the tasks of the kit that the kit's own rule lets another take over
//   readIssue(sys, …)                the thread of an issue now: labels, comments with their ids, when it was last freed
//   ownership(thread)                who leads a task by its thread, as `agent-queue owner` of the kit reads it
//   claimIssue(sys, …)               the claim, in the kit's format and atomic between the plugins of several computers
//   checkPicture(fetch, …)           the approved picture in force is there: its link opens it and has not expired
//   assignment(…)                    the agent's assignment: the task, its points, its picture, what to hand in
//   setupOf(lines), firstScreen(…)   what the agent's terminal says: Orca's setup before it, Claude Code's first screen
//   Runs                             the tasks this computer runs, kept in the plugin's storage: the round of a
//                                    project, the agent's events, «Остановить», the view of screen A3
//   stallText(run, why)              the issue's word of a task the plugin gave to its owner (task #142)
//
// Which tasks: the open issues of the author gh is logged in as, with the label agent and without agent:in-progress and
// agent:blocked, whose dependencies («Зависит от #N») are closed issues or pull requests of the repository (an open one
// or a number that is neither holds the task) — by issue number (the kit takes them by the time of creation: the same
// order, and no two issues share a number). Only while the project may take new
// tasks (mayTakeNew of plugin/queue.ts: a project of the plugin by the config of its base branch, its queue switched on
// on this computer) and fewer of its tasks are in progress (agent:in-progress, on any computer) than its «Задач
// одновременно» (`plugin.max_in_progress`, none: no limit); one task a round.
//
// The claim is the kit's: the label agent:in-progress and the comment «🤖 Взял в работу (plugin:<computer>). Ветка: …»
// with the attempt of this computer. Several computers may claim the same task at once, so after its comment the plugin
// reads the issue again: the claims of this attempt — the claim comments after the last time agent:in-progress was
// taken off the issue — are ordered by time (equal times: the smaller comment id first) and the first one leads. Every
// other claimant deletes its comment and starts nothing (a comment it cannot delete is cancelled by the kit's «🤖
// Повторный захват ошибочный»), so the thread names one owner, the one `agent-queue owner` names. A claim that takes the
// task over from another owner is confirmed with the kit's «🤖 Перехват подтверждён».
//
// Before the agent starts, the task must be one it can do: its points («Готово, когда») and its picture in force are
// read from its whole thread as the kit reads them (readThread of plugin/sections.ts), and the picture must open — its
// link holds the picture and its file loads, and its «Срок» has not passed; otherwise the task is blocked
// (agent:blocked with the reason), as the kit blocks it. Then the assignment goes into a file of the project's git
// directory (outside every checkout and commit), and Orca makes the workspace: `workspace.create` with the project's
// agent, which starts it once the project's setup has run (the setup script of `orca.yaml`, as Orca runs it; the kit's
// `worktree_setup` is not the plugin's). Its branch is agent/issue-<N> — the plugin's hook workspace.create.before names
// it, Orca would prefix its own —, and the workspace is renamed «#N <title>». A create Orca refuses (the error of
// workspace.create), or an agent that never starts in it, blocks the task with the reason. The
// agent starts with the model and effort of the project's config (`plugin.model`, `plugin.effort`, when the task was
// taken): every launch of the task's agent leaves its ticket for the hook agent.launch.before (plugin/launch.ts), which
// puts them into the agent's command. A session resumed (`agent.resume`) runs no such hook: what the agent loses then —
// Codex its model and effort, Claude its effort — is marked on the task («после возобновления — …»); a session of
// Claude the plugin's own launch continues (task #117, below) goes through the hook and keeps them.
//
// The state of every task this computer runs lives in the plugin's storage (`run:<project>:<N>`), so after a restart of
// Orca or of the plugin the task goes on from its step: the next round finds the task's agent among the agents of its
// workspace (by its session, its terminal, or the one agent of its kind there) or, its tab moved, of another one (task
// #164, below) and starts nothing more; an agent that is
// gone in two checks at least half a minute apart is started again in the same workspace, never a second one. With a
// fresh report its work is in: resumed with its session (`agent.resume`), or anew with the same assignment when its
// session is not known, and the hand-in goes by the report. Without one (task #117: after a night the laptop was off,
// a resumed Claude opened its chat and waited, its task «in progress» until someone wrote to it) it is started at once
// with the message to go on (CONTINUE_MESSAGE) in the prompt of the plugin's own launch — never typed into a terminal,
// which Orca takes only in the workspace open in its window: Claude in its session (the hook puts `--resume <session>`
// into its command), its chat kept; an agent that cannot, a launch the hook refused, a session that did not go on —
// anew with the assignment and the same message, the terminal of the former closed first. No watchdog and no
// automation do it.
//
// The plugin does not lose its own agent (task #167). A message of the plugin — a request (the work given back, the branch
// to update: plugin/deliver.ts, tell) or the one to go on — is for the task's agent and no other: typed into its chat, or
// its terminal closed and the same chat gone on with it (bring, launchWith). It is kept until the agent has it: Orca took
// the text, or the agent launched with it began a turn (atWork). Each attempt is kept before Orca is asked (`given`), so
// after a restart in the middle the end of the chat tells whether the message is there (settle, due; the agent gone — its
// chat is opened first, with no message), and it is never given twice; an agent that works on what a person wrote gets a request after that turn. An agent the plugin launched is on
// its way into Orca's list for up to two minutes (LIMITS.startMs, starting), not missing. Silence counts from the last
// message of the plugin at the earliest (`askedAt`). An agent whose chat Orca itself opened after a restart — it does so for
// the workspace its window shows —, its turn cut off, stands with no message (cutOff): in two checks LIMITS.missingMs
// apart it is told to go on, once for that start of Orca; never once it works again, nor when the end of its turn was seen
// before.
//
// An agent that stands while its task is in progress (task #142) is followed by its events — Orca's `mainAgent`: its
// own state apart from the background commands it left running, how its turn ended, since when — and kept in the run
// (`stall`), so a restart of Orca or of the computer forgets nothing. A turn that failed (no connection to its server,
// a limit, an overload) without a fresh report: the task stays in progress, its step says when and why, and the plugin
// goes on with the same chat by itself — ERROR_MESSAGE, the terminal of the stopped agent closed first (task #163), as
// #117 goes on — 1, 5 and 15 minutes after each error (STALLS), only in a round, which comes after a read of the queue from GitHub
// (no internet: no try spent); the third try that fails gives the task to its owner. Its turn over while its background
// command goes on for over an hour after the end of that turn: see below (task #159); its turn over without its report:
// 15 minutes after, «Ждёт тебя» with its last message. An interrupted turn (Esc) goes on with nothing, whatever its
// background command does.
//
// The background command hung, or is gone (task #159): the plugin goes on with the agent by itself, once for each of the
// two causes, and only then calls the owner. `hung` — the command goes on an hour after the turn (hungCommand): the
// agent's terminal is closed, the command stops with it, and the same chat goes on with COMMAND_MESSAGES by the plugin's
// own launch, as after an error; the labels stay. A terminal that stays open, or one Orca does not name: nothing is
// started, «Ждёт тебя» at once, the attempt not spent. `lost` — the task waits for its owner over its command and its
// agent is gone from Orca in two checks LIMITS.missingMs apart (lostCommand): the task goes back to work and the same
// chat goes on. Each says so in the issue (commandText), its row and its step. The attempts (`commandTries`) are kept in
// the run and start anew once the owner answers or a report is handed in — never by the plugin's own going on. What is
// under way (`goingOn`) is kept before each step: a step that fails, or a restart in the middle, goes on with the same
// attempt — an agent already there is never started twice, a comment already in the issue never posted again.
//
// The terminal of a task's agent is closed one way (task #163, closeAgent) in the four cases: the command hung, the turn
// ended with an error, «Остановить», a setup Orca skipped. Orca's `terminal.close` closes only a terminal this plugin
// opened or one of the workspace open in its window — never the first agent of a task, which Orca started, nor any agent
// after a restart of Orca —, and `workspace.open` answers before the window switched; so on a refusal Orca's CLI closes
// it: `orca terminal close` in a tab of the main checkout, which opens in the background and is closed whatever became of
// the line. The window is never switched. CLOSE_LIMITS.totalMs for everything, the end told by the fact: not known to be
// closed is not closed, and then no agent is started beside it. What is being closed, and why, is kept first (`closing`,
// `closingTab`): the round after a restart in the middle finishes it. The plugin goes on with the agent only once the
// terminal is absent from Orca's whole list and the agent from Orca in two rounds LIMITS.missingMs apart (closingLeft); an
// agent without its setup is closed — by its session too, a restarted Orca gives its terminals other ids — and its task
// blocked (skipLeft); «Остановить» is pressed again.
//
// The tab of the task's agent may be in another workspace (task #164): since Orca 1.4.327 a person drags it there, and
// Orca then lists the agent and its terminal only there — the same session and process, its folder still the task's. An
// agent not in its workspace is looked for in the others of this computer, by its session or its terminal only (moved), and
// the task goes on with it there: its state, its question, the answer, «Открыть агента», «Остановить», the hand-in. Gone
// is only an agent no workspace has; when Orca did not tell of every one and it was not found, nothing is started in that
// round. A message Orca does not take into its chat there goes on in the same chat in the task's workspace (bring), and a
// merged task closes it before its workspace is removed (closeMoved), as Orca ends the agents of a workspace.
//
// The steps of screen A3 follow the agent's events (`agent.status.changed` of its session or
// terminal) and the report of its self-check: the file `agent-queue/report.json` of the workspace's git directory (`git
// rev-parse --git-path`), in the format of the kit's self-check file; a report whose `sha` is not the head of the
// branch is stale. When the agent's turn ends «done» with a fresh report, the tests, the check against «Готово, когда»
// and the merge (steps 4–6) follow: plugin/deliver.ts; `tick` follows the terminals of the tests and of the steps after
// the merge every few seconds.
//
// A project moved from the bash kit («Перевести на плагин», plugin/move.ts) has open tasks of the kit; the plugin leads
// them on from where they are. One the kit holds — agent:in-progress by a claim of the kit — is left alone until the
// kit lets it go: its label taken off (then it is a task of the queue, taken as any other), or abandoned by the kit's
// own rule — no comment of the issue author for STALE_MS (3 h: a live agent of the kit posts one at least every 2 h, and
// an attempt to launch one is younger) — while no agent of it lives in an Orca workspace of the task on this computer
// (agents.list: one whose turn is not over); then the plugin takes it over with the kit's text of a takeover. A task
// with a branch of an earlier attempt goes on from it: the workspace of the task on this computer — the worktree the
// kit made through Orca — is used as it is, its local commits and changes kept (the agent is told never to reset it,
// and an agent of the kit still there is never taken for the plugin's: its terminal is set aside); without one Orca
// makes a workspace and the agent starts from the branch on origin. An open pull request of the branch is used by the
// merge; the agent writes its report anew, and the plugin runs the full tests of its commit itself.
//
// Orca's setup before the agent (task #108). Orca answers `workspace.create` at once, with the agent's terminal, and a
// project that asks Orca to start the agent after the setup (`setupAgentStartupPolicy: wait-for-setup`) has Orca's
// wrapper wait in that terminal: the agent is among the agents of its workspace only once its hooks report. So the
// plugin reads that terminal (setupOf): while the setup goes on the agent is not missing — nothing is started or
// resumed there, up to Orca's own wait —; a setup that failed, or Orca's wait that ran out, leaves no agent, and none is
// ever started in that workspace (`agent.launch` runs no setup): the task is blocked with the exit code, the workspace
// and the computer — never what a terminal shows —, or, on a computer where the setup of the project never passed
// (`prepared:<project>`), given back to the queue with the queue of the project switched off here (plugin/queue.ts,
// switchOffUnprepared) until the owner switches it on. Claude Code on its first screen (firstScreen: a computer where it
// never ran) blocks the task — no second agent: freed, the plugin leads the agent of that terminal. While the first
// setup of a project on this computer goes on, no other task of it is taken. «🤖 Запустил агента задачи» is posted
// once the agent really started (in `agents.list`, its event, the terminal's word that the setup passed, or the
// plugin's own `agent.launch`). A terminal that says nothing of a setup: a project whose agent Orca starts beside the
// setup, followed as before — unless orca.yaml of the workspace asks for the setup before the agent (`scripts.setup`
// and `setupAgentStartupPolicy: wait-for-setup`): then, once the agent of the task's first launch appeared at Orca (in
// `agents.list` or its event, never by the terminal's silence) and its terminal, read from the start of the launch, has
// no word of Orca on a setup, Orca skipped it (task #138) — the plugin closes that agent's terminal and blocks the task,
// as by a setup that failed; a history whose start is not seen is no skip. The last event of the setup of a project on
// this computer — Orca's line «Setup finished» read in the terminal of an agent of a task, or a skip — is kept per
// project (setupSeenKey of plugin/readiness.ts): only that tells the check of «Готовность к работе ИИ» how the setup
// went on this computer — `prepared:<project>` is set by an agent's start too.
//
// The consent to the setup (task #144, plugin/consent.ts). Since Orca 1.4.317 Orca runs the setup of orca.yaml only once
// it was approved on that computer, and `workspace.create` of a plugin cannot approve it. A project whose orca.yaml of
// the base branch has a setup, never prepared here, takes no task here — agent:readiness too — until the owner approves
// it in the panel («Одобрить подготовку»); one prepared here goes on through `workspace.create` as before. With the
// consent the task's workspace is made by Orca's CLI, its setup run explicitly whatever Orca's own approval and
// `setupRunPolicy` say: `orca worktree create … --setup run --agent …` in a terminal of the main checkout (as
// `orca worktree rm` of the steps after the merge), its prompt only the plugin's words and the task file; the hook
// workspace.create.before names its branch and agent.launch.before gives the agent its model and effort (on Windows the
// CLI's own --model and --effort, never both). The workspace is found by its name and branch — a line still running
// after a restart is followed, never run twice —, and its first commit is recorded (`initial`). A task Orca did not
// prepare before the consent goes on once it is given: its workspace removed — only an empty one (no change in its
// files, HEAD on that first commit; an older one by its own reflog), no agent in it, `orca worktree rm` without hooks
// and never `--force`, its branch by `git branch -d` only —, agent:blocked off, a new workspace made with the setup;
// one that stays keeps the task stopped with why. A skip after the consent stops the task with the advice on the
// settings of the project in Orca, and counts for the check again until a setup of the project passes here.
//
// «Готовность к работе ИИ» (task #125): a project whose last check on this computer is ✗ (plugin/readiness.ts) takes
// no new task here but those labelled `agent:readiness`; the tasks it runs go on.
//
// «Остановить» closes the agent's terminal by the first press, whatever Orca's window shows (task #163), takes agent:in-progress off, puts agent:blocked on and says in the issue who
// stopped it and when; the task stays stopped after a restart, until its owner takes the label off.
//
// A task whose full tests were closed again on the same commit (task #155, plugin/deliver.ts) waits for its owner with its
// record and its report kept. Once the label is off, the round takes it as any free task — the same claim —, but the
// work is handed in already: the plugin goes on with the record and runs the tests of that commit (retest) without a new
// turn of the agent, and starts none. Not when the owner wrote in the issue after the block (their words are for the
// agent), the agent works again, or the workspace, the report or the branch is no longer that of the hand-in: then the
// task is taken as any other.
//
// «Ждёт тебя» (task 6 of the set, screen A4). The agent of a task this computer runs waits for a person — Orca's status
// `blocked` of its session, or `waiting` right after it worked, by its event or by `agents.list` of a round; also once
// the report of its self-check is about the head of its branch (#107): only a turn that ended «done» with that report
// hands its work in, and `waiting` right after such a turn is no question —: its question is read from
// its terminal (its last message, plugin/waiting.ts), the issue says that the agent waits (never what its terminal
// shows: the project's data stay out of GitHub) and the task is blocked as the kit blocks it — agent:blocked on,
// agent:in-progress off; the worker's next read of the queue notifies the owner. An answer from the panel goes, each
// step after the one before: a comment of the answer in the issue (one: a try again finds it), the answer typed into
// the agent's chat (`terminal.sendText`; a try again reads the terminal first and types nothing already there after the
// question — Orca types it only into a terminal of the workspace open in its window, so the owner's press of «Ответить
// агенту» opens the task's workspace first, `workspace.open`, as a click in the sidebar; the plugin's own tries again
// never switch the window), then agent:in-progress on and agent:blocked off — in that order, so the task is never free to claim, and
// only once the answer reached the agent: it is in the agent's terminal after the question, or the agent works. An
// agent that is gone is resumed with its session (its chat gets the answer once it is ready) or launched with the
// answer in its prompt; a task with no workspace left is launched anew (its assignment has the answer among the owner's
// comments). A step that fails is tried again by the owner's press and by the next rounds (a few times), from the step
// that is missing. An agent that works again while the task waits for its owner — answered in its chat — takes the task
// back to work the same way, without a comment. A task this computer does not run (the kit's, or one nobody leads) is
// answered by a comment and agent:blocked off: it goes back to the queue, and the agent that takes it reads the answer
// in the thread, as the kit's block asks the owner to do.
//
// A round acts by the list of the project's issues read before it; an agent's event and a request of the panel change
// a task meanwhile under the task's lock, which the round waits for. A task this computer changed after the list was
// read — its labels, or its state by an event or a request (Run.changedAt) — is left to the next round, which reads its
// labels anew: a list from before an answer in the agent's chat would block a task back at work, one from before its
// agent's question would take it back to work and lose the question. A task blocked here though its issue is in
// progress by this computer's claim and not blocked (a round of 0.2.0–0.2.1 left it so) goes back to work, its agent
// followed as it is.
import type { OrcaWorkerApi } from 'orca/worker'
import { isAbsolute, join, resolve } from 'node:path'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED, depsOf, stepOf, switchOffUnprepared, type GhIssue, type TakeConfig } from './queue.ts'
import { ATTEMPTS_DIR, Delivery, REPORT_FILE, markedLine, type AfterRun, type Closings, type MergeRun, type TestsRun } from './deliver.ts'
import { CHECK_LIMITS, Shells, look, newMarker, outcomeOf, startLine, startedIn, terminalsOf, type CheckHost, type Listed, type Look, type Shell } from './check.ts'
import { closeCommand, createCommand, placeState, readApproval, removeCommand, skippedAfter, withConsent } from './consent.ts'
import { DEFAULT_LANGUAGE, type Language } from './i18n.ts'
import { STEPS, type AnswerOutcome, type AnswerRoute, type ApproveAnswer, type CommandWentOn, type HaltView, type KeptWhy, type LaunchView, type ProjectRef, type RunState, type StallKind, type StepError, type StepView, type TaskView, type WaitingView } from './protocol.ts'
import { LAUNCH_TICKET_MS, Launches, type LaunchPlace } from './launch.ts'
import { continuable, executableOf, modelLabel, tuned, type Choice, type ModelOptions } from './models.ts'
import { readThread, type Picture } from './sections.ts'
import type { RunResult, Sys } from './sys.ts'
import { STALL_OPENINGS, answerSeen, errorOf, messageIn, networkError, noteOf, oneLine, questionOf, stallOf } from './waiting.ts'
import { STANDARD, TASK_RULES, fixReadiness, holding, isReadinessTask, readVerdict, setupSeenKey, type SetupEvent } from './readiness.ts'
import { setupBeforeAgent } from './project.ts'

/** What of the worker's `orca` the runs use. */
export type Host = Pick<OrcaWorkerApi, 'host' | 'storage' | 'log'>

/** Fetches a page: the global fetch in the worker; the tests give their own. */
export type Fetcher = (url: string) => Promise<{ status: number; text(): Promise<string> }>

/** The path of the report in the git directory of a task's workspace (`git rev-parse --git-path`). */
export const REPORT_PATH = REPORT_FILE

/** Limits: tries of a launch Orca could not answer, starts again of an agent that keeps stopping, the wait for an agent
 *  Orca starts after the setup (Orca's own wait for the setup, 7200 s) and how long past it the plugin still waits for
 *  Orca's word on a setup its terminal says goes on, how long an agent must be missing before it is started again; the
 *  tries of an answer the rounds go on with after a step failed, the looks at the agent's terminal after the answer was
 *  typed and the looks for an agent started for an answer (a second apart, and a second and a half); the tries to type
 *  the answer while Orca shows the workspace the owner's press opened (half a second apart); how long an agent the plugin
 *  launched itself may be on its way into Orca's list before it counts as missing (task #167). */
export const LIMITS = { tries: 3, restarts: 3, setupMs: 2 * 3600_000, setupGraceMs: 5 * 60_000, missingMs: 30_000, answerTries: 3, seenChecks: 5, startChecks: 10, openChecks: 6, startMs: 2 * 60_000 }

/** Task #144: how long the line of Orca's CLI in a terminal of the main checkout may take to begin and to make the
 *  task's workspace (`orca worktree create`) or remove one (`orca worktree rm`), how often its terminal is read, and at
 *  most how many reads. */
export const CLI_LIMITS = { startMs: 60_000, runMs: 10 * 60_000, pollMs: 2_000, polls: 400 }

/** Task #163: how long closing the terminal of a task's agent may take in all — Orca's own call, the line of its CLI in the
 *  main checkout, the looks at both —, how often the terminal of that line is read, and how many of the last lines of one
 *  that did not pass go to the plugin's log. */
export const CLOSE_LIMITS = { totalMs: 30_000, pollMs: 500, logLines: 8 }

/** The agent of the first launch in a workspace Orca's CLI made (task #144): its terminal is not known until it appears
 *  — the one agent of the workspace then. */
const ANY_ORIGIN = '*'

/** How a line of Orca's CLI in a terminal of the main checkout ended (task #144). */
type CliOutcome = 'passed' | 'failed' | 'not-started' | 'too-long' | 'gone'

/** A line of Orca's CLI in its terminal of the main checkout (`workspaceId`; absent in a run an earlier version kept). */
type CliLine = { terminalId: string; marker: string; at: number; workspaceId?: string }

/** The time one closing has (CLOSE_LIMITS.totalMs): since when, and how much of it was waited. */
type Budget = { from: number; waited: number }

/** How closing the terminals of a task's agent ended (task #163): the ones that are closed now — `found`: one of them was
 *  there —, or why one may still be open. */
type Closed = { ok: true; found: boolean; terminals: string[] } | { ok: false; why: string }

/** Task #142, the agent that stands while its task is in progress (as the approved picture sets them; no setting of
 *  the panel changes them): the tries to go on with it after its turn failed with an error — the first one minute after
 *  the error, the next ones 5 and 15 minutes after the error of the try before; after the third one fails, the task goes
 *  to its owner —; how long its background command may go on after its turn ended (a full run of the tests takes
 *  almost an hour) before the plugin goes on with the agent by itself, once, and the next time the task goes to its
 *  owner (task #159); and how long its turn may stand ended without its report, before the task goes to its owner. */
export const STALLS = { tries: 3, delaysMs: [60_000, 5 * 60_000, 15 * 60_000], commandMs: 3600_000, idleMs: 15 * 60_000 }

// --- Orca's setup before the agent, and Claude Code's first screen (task #108) ----------------------------------------

/**
 * What Orca prints in the terminal of an agent that starts only after the setup of its workspace (a project whose
 * orca.yaml has `setupAgentStartupPolicy: wait-for-setup`), the same on Linux, macOS and Windows (Orca 1.4.x): it
 * waits, then the setup passed and the agent starts, or the setup failed with its exit code, or Orca's wait (7200 s) ran
 * out (exit 124). Orca tells the plugin nothing else of the setup's outcome: `workspace.create` answers once the
 * terminals of the setup and of the agent started, and `agents.list` lists an agent only once its hooks report.
 */
export const ORCA_SETUP = {
  waiting: 'Waiting for setup to finish before starting agent...',
  passed: 'Setup finished; starting agent.',
  failed: /Setup failed \(exit ([0-9]+)\); skipping agent startup/,
  timeout: 'Timed out waiting for setup before starting agent.'
}
/** The exit code of Orca's wrapper when its wait for the setup ran out. */
export const SETUP_TIMEOUT_CODE = 124
/** The title Orca gives the terminal of a workspace's setup. */
export const SETUP_TITLE = 'Setup'
/** The line Orca's setup prints at its end in the setup terminal (with a completion token): `…:<token>:<code>`. */
const SETUP_COMPLETE = '__ORCA_SETUP_COMPLETE__:'

/** The setup as the agent's terminal tells it: running, passed, or failed with its exit code. */
export type SetupSeen = { state: 'running' } | { state: 'passed' } | { state: 'failed'; code: number }

/** Whether a terminal says any of Orca's words on a setup before the agent: its wait, «Setup finished», a failure, the end
 *  of its wait (task #138: a terminal of the first launch without any of them, read from its start, is a setup skipped). */
export function saysSetup(lines: readonly string[]): boolean {
  const text = glued(lines)
  return text.includes(ORCA_SETUP.waiting) || text.includes(ORCA_SETUP.passed) || ORCA_SETUP.failed.test(text) || text.includes(ORCA_SETUP.timeout)
}

/**
 * Whether a read of a terminal holds the start of the agent's launch (task #138): it is the terminal's whole history
 * (`truncated` false) and shows the line where the shell ran the agent's program — after the prompt's end (`$`, `#`, `%`,
 * `>`), maybe with its directory, `.exe` or `.cmd`. Orca types the command of the launch into the shell, so its line
 * opens the launch; a terminal Claude Code drew its screen over (it clears what was there, Orca's lines of the setup and
 * the line of the launch with them — seen on Orca 1.4.311) or one whose oldest lines are gone shows no such line: from
 * it the plugin cannot tell whether Orca said a word of a setup.
 */
export function launchSeen(read: { lines: readonly string[]; truncated: boolean }, agent: string): boolean {
  if (read.truncated) return false
  const program = (executableOf(agent) ?? agent).replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  return new RegExp(`[$#%>]\\s?(?:[^\\s'"]*[\\\\/])?${program}(?:\\.exe|\\.cmd)?(?![\\w.-])`).test(glued(read.lines))
}

/** The lines of a terminal as one text: a line the terminal wrapped is read whole (its parts glued). */
const glued = (lines: readonly string[]): string => lines.map((l) => l.replace(/\s+$/, '')).join('')

/**
 * What the agent's terminal says of the setup Orca runs before the agent: null when it does not wait for one (no line
 * of Orca's wait — a project without wait-for-setup, or nothing printed yet).
 */
export function setupOf(lines: readonly string[]): SetupSeen | null {
  const text = glued(lines)
  const at = text.lastIndexOf(ORCA_SETUP.waiting)
  if (at < 0) return null
  const after = text.slice(at + ORCA_SETUP.waiting.length)
  const failed = ORCA_SETUP.failed.exec(after)
  if (failed) return { state: 'failed', code: Number(failed[1]) }
  if (after.includes(ORCA_SETUP.timeout)) return { state: 'failed', code: SETUP_TIMEOUT_CODE }
  if (after.includes(ORCA_SETUP.passed)) return { state: 'passed' }
  return { state: 'running' }
}

/** The screens of Claude Code on a computer where it never ran: the choice of the text style (the theme), the login. */
export const FIRST_SCREEN = [/Choose the text style that looks best with your terminal/, /Select login method/]
/** How many of a terminal's newest lines show what it shows now. */
const SCREEN_LINES = 40

/** Whether a terminal shows Claude Code's first screen now (among its newest lines). */
export function firstScreen(lines: readonly string[]): boolean {
  const now = lines.filter((l) => l.trim() !== '').slice(-SCREEN_LINES)
  const text = glued(now)
  return FIRST_SCREEN.some((re) => re.test(text) || now.some((l) => re.test(l)))
}

/** The kit's rule of an abandoned task: in progress, no comment of its author for 3 h. */
export const STALE_MS = 3 * 3600_000

export const branchOf = (number: number): string => `agent/issue-${number}`
export const runKey = (projectId: string, number: number): string => `run:${projectId}:${number}`
const MACHINE_KEY = 'machine'
/** The key of a project that was prepared on this computer (task #108): a setup of a workspace of its tasks passed here
 *  — or an agent of its task ran here —, and when. */
export const preparedKey = (projectId: string): string => `prepared:${projectId}`

const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))
const code = (error: unknown): string => (error as { code?: string }).code ?? 'error'
const time = (iso: string | null | undefined): number => {
  const t = iso ? Date.parse(iso) : NaN
  return Number.isFinite(t) ? t : 0
}
const lastLine = (s: string): string =>
  s
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l !== '')
    .at(-1) ?? ''

export class TakeError extends Error {}

/** A task this computer runs, as its storage keeps it. */
export type Run = {
  projectId: string
  repo: string
  main: string
  base: string
  number: number
  title: string
  url: string
  /** The id of this computer in the claim («plugin:<computer>»), and the attempt of the claim. */
  owner: string
  attempt: string
  agent: string
  agentLabel: string
  /** The model and effort the plugin launches the agent with (`plugin.model`, `plugin.effort` when the task was taken),
   *  and the model's name in the panel; null — the agent's own. Absent in a run an earlier version kept. */
  model?: string | null
  effort?: string | null
  modelName?: string | null
  /** What of them the agent runs without: its session was resumed (`agent.resume` runs no hook of a launch). */
  resumed?: ('model' | 'effort')[]
  /** The rule of the project's data, for the assignment (also when a restart writes it). */
  dataRule: string
  branch: string
  claimedAt: number
  /** When the picture in force was approved (the time of its comment; the issue's creation for the body); null without one. */
  pictureAt: number | null
  picture: string | null
  /** The assignment file and the prompt the agent got. */
  task: string | null
  workspaceId: string | null
  /** When the plugin asked Orca for the workspace, and when Orca made it. */
  requestedAt: number | null
  createdAt: number | null
  path: string | null
  terminalId: string | null
  sessionId: string | null
  /** The agent was seen in its workspace (Orca starts it only after the setup). */
  seen: boolean
  agentState: 'working' | 'blocked' | 'waiting' | 'done' | null
  /** Since when the agent is missing from its workspace; how many times in a row it was started again. */
  missingSince: number | null
  restarts: number
  /** The plugin's launch that continues the session of the agent gone without its report, with the message to go on
   *  (task #117), until its agent is seen: one still here when the agent is missing again — the session did not go
   *  on. `error` — the launch went on after an error of its turn (task #142); `command` — over its background command
   *  (task #159). Absent in a run an earlier version kept. */
  continued?: { sessionId: string; terminalId: string; at: number; error?: boolean; command?: CommandCause } | null
  /** Tries of a launch Orca could not answer (it was unavailable). */
  tries: number
  report: { sha: string; fresh: boolean; commits: number | null; at: number; points: { text: string; met: boolean | null }[] } | null
  state: RunState
  reason: string | null
  stopped: { at: number; by: string } | null
  // Steps 4–6 (plugin/deliver.ts); a run an older version kept gets them empty when it is read (`filled`).
  /** The turns of the agent that ended «done» (a hand-in is taken once per turn, and for a report written anew). */
  turns: number
  /** The last hand-in taken: its commit, the digest of its report and the turn. */
  handed: { sha: string; digest: string; turn: number } | null
  /** Returns to the agent (tests red, a point not met, work not committed or pushed) and requests to update the branch. */
  returns: number
  updates: number
  tests: TestsRun | null
  /** The full tests of a commit whose terminal was closed before their end (task #155). Absent in a run an earlier
   *  version kept: none. */
  closings?: Closings | null
  /** The review of the report against «Готово, когда» that passed, for the commit. */
  reviewed: { sha: string; at: number } | null
  merge: MergeRun | null
  after: AfterRun | null
  /** What its agent asks while the task waits for its owner (state `waiting`): its last message, read from its terminal
   *  (null when it could not be read), and since when; `why` — the plugin gave the task to its owner though the agent
   *  asks nothing (task #142). Absent in a run an earlier version kept. */
  question?: { text: string | null; at: number; why?: StallKind } | null
  /** An answer from the panel on its way. */
  answer?: RunAnswer | null
  /** The issue is labelled `agent:readiness` (task #125), as the merge read it: its branch may change
   *  `.agent-queue/task-rules.md`, and its merge fixes the reasons of the source «проект» of the project on this
   *  computer. */
  readiness?: boolean
  /** Taken while the base branch was an empty project without the command of the full tests (task #132): the first task,
   *  which prepares the workspace, writes the tests and their command; its branch may add `tests.full` and change
   *  `.agent-queue/task-rules.md` while the base has no command, and its merge fixes the reasons «проект» here. */
  prepares?: boolean
  /** The terminals of the agents that were in the task's workspace before the plugin's agent — an agent of the kit in
   *  the worktree the plugin took over —: never taken for the task's agent. Absent in a run an earlier version kept. */
  foreign?: string[]
  /** When this computer last changed the task — its labels on GitHub, or its state by an agent's event or a request of
   *  the panel —: a round acts on it only by a list of issues read after that (ProjectRead.at). Absent in a run an
   *  earlier version kept. */
  changedAt?: number | null
  /** Orca's setup of the task's workspace as the agent's terminal tells it (task #108); null — not known yet, or no
   *  setup the agent waits for. Absent in a run an earlier version kept. */
  setup?: RunSetup | null
  /** Why the plugin stopped the task before its agent worked (task #108): the card «Задача остановлена». */
  halt?: RunHalt | null
  /** The terminal of the task's agent that stood on Claude Code's first screen: the same agent goes on there once the
   *  owner passed it, never a second one. */
  firstTerminal?: string | null
  /** The comment «🤖 Запустил агента задачи» of this attempt is in the issue: it is posted once the agent really started
   *  (Orca's setup passed, or the agent is among the agents of its workspace) — task #108. Absent: posted (an earlier
   *  version posted it at once). */
  announced?: boolean
  /** The terminal Orca answered `workspace.create` with — the agent of the task's first launch in its new workspace —
   *  while the plugin has yet to tell whether Orca ran the setup orca.yaml asks for before it (task #138); null once it
   *  told, or with nothing to tell (a workspace used again, a launch of the plugin's own). Absent in a run an earlier
   *  version kept. */
  origin?: string | null
  /** Task #142: why the task's agent stands while its task is in progress, kept until it works again — after a restart
   *  of Orca or of the computer too; null — it does not stand. Absent in a run an earlier version kept. */
  stall?: RunStall | null
  /** Task #142: the tries to go on after an error made in a row — the plugin's launches with ERROR_MESSAGE since the
   *  last turn of the agent that did not fail. Absent: none. */
  errorTries?: number
  /** Task #142: the terminals of the task's agent the plugin closed to go on with its session elsewhere: never its agent
   *  again (an event of one may come late). Absent: none. */
  gone?: string[]
  /** When the plugin last went on by itself — after an error (task #142) or over the background command (task #159): a
   *  turn that ended before it is an old one. */
  triedAt?: number | null
  /** Task #142: the last error a turn of the agent ended with (its first line, null when not read), for «Ждёт тебя»
   *  after the third try. */
  lastError?: { text: string | null; network: boolean } | null
  /** Task #142: the end of the turn whose background command gave the task to its owner: that turn's command never
   *  gives it to them again. */
  heldAt?: number | null
  /** Task #159: when the plugin went on by itself over the agent's background command, by its cause — one attempt of
   *  each until the owner answers or a report is handed in. Absent in a run an earlier version kept: none. */
  commandTries?: { hung?: number | null; lost?: number | null } | null
  /** Task #159: going on over the background command, under way: kept before each step, so a step that fails or a restart
   *  in the middle goes on with the same attempt. */
  goingOn?: GoingOn | null
  /** Task #159: the person interrupted or cancelled the agent's last turn: nothing goes on by itself after it. */
  interrupted?: boolean
  /** Task #144: the commit HEAD was on when the plugin made the task's workspace — only a workspace still on it, with no
   *  change in its files, is removed after the consent. Absent in a run an earlier version kept (its reflog tells). */
  initial?: { workspaceId: string; sha: string } | null
  /** Task #144: the line of Orca's CLI that makes the task's workspace (`orca worktree create … --setup run`), in a
   *  terminal of the main checkout, while it runs. */
  creating?: CliLine | null
  /** A message of the plugin for the agent — a request (the branch to update, the work given back), or the one to go on,
   *  CONTINUE_MESSAGE — that it is not known to have yet (tasks #164, #167): kept with the return of the task to work,
   *  before the issue is told and Orca is asked anything, until Orca took it into the chat or the agent launched with it
   *  began a turn. A request also waits for the end of a turn a person began meanwhile; the message to go on is dropped
   *  then. */
  untold?: string | null
  /** Task #167: when that message was asked for, or last given: no turn that ended before it counts as the silence of an
   *  agent without its report. Absent in a run an earlier version kept. */
  askedAt?: number | null
  /** Task #167: that message was given, and whether the agent has it is not known yet — kept before Orca is asked. */
  given?: GivenMessage | null
  /** Task #167: since when the plugin sees the task's agent stand (Orca's state «done») in its terminal where it should
   *  work: Orca itself opened its chat after a restart, the turn cut off (cutOff), or it was given a message (`given`)
   *  and no turn of it was seen. */
  standing?: { at: number; terminalId: string | null } | null
  /** Task #167: when the plugin asked Orca to start the agent, until Orca lists it. */
  launchedAt?: number | null
  /** Task #163: the plugin is closing the terminal of the task's agent, kept before it asks Orca: one a round finds here
   *  was cut in the middle by a restart of Orca or of the plugin, and the round finishes it. Not for «Остановить»: its
   *  owner presses it again. */
  closing?: AgentClosing | null
  /** Task #163: the tab of the main checkout where Orca's CLI closes that terminal, until it is closed itself: one a round
   *  finds here was left by a restart. */
  closingTab?: CliLine | null
  /** Task #144: Orca's CLI made the workspace with the model and effort of the task in its own options (Windows, where
   *  the hook cannot put them into Orca's wrapper of the setup): no ticket of the hook for its agent. */
  byCli?: boolean
}

/**
 * Why the agent of a task in progress stands (task #142), since `at` — the end of its turn —: its turn failed with an
 * error (`error`: the first line of the error's text from its terminal, null when not read; whether it is the loss of
 * the connection; when the next try to go on is due), its turn is over while its background command goes on
 * (`command`: Orca's state of the agent stays «working»), or its turn ended without its fresh report (`idle`).
 */
export type RunStall =
  | { kind: 'error'; at: number; error: string | null; network: boolean; dueAt: number }
  | { kind: 'command'; at: number }
  | { kind: 'idle'; at: number }

/**
 * A message of the plugin given to the task's agent at `at` (task #167), as the attempt is kept before Orca is asked:
 * `typed` — into its chat, otherwise in the prompt of the plugin's own launch, so that agent at work has it; also once its
 * chat was opened anew to see: only the end of the chat tells —, the terminal (null while Orca did not
 * answer the launch), and the agent's last message before it (`after`, null when not read): after a restart in the middle
 * the end of its chat tells whether the message is there.
 */
export type GivenMessage = { at: number; terminalId: string | null; typed?: boolean; after: string | null }

/**
 * Going on with the agent over its background command (task #159), under way: `after` — the newest comment of the issue
 * when it began (the plugin's own comment is looked for after it); `spent` — the agent's terminal is closed (`hung`), or
 * the labels are those of a task in progress again (`lost`): the attempt is made; `told` — the comment is in the issue;
 * `asked` — Orca is asked to start the agent; `started` — the agent is there.
 */
export type GoingOn = { why: CommandCause; after: number; spent?: boolean; told?: boolean; asked?: boolean; started?: boolean }

/**
 * The terminal of a task's agent the plugin is closing (task #163), and why: its background command hung (`hung`), its
 * turn ended with an error (`error`), Orca skipped the setup before it (`skipped`: the skip itself is in `setup` and
 * `halt` by then). `sessionId` — its session when known: a restarted Orca gives its terminals other ids, so the same agent
 * is looked for by it too. `done` — closed, or (`skipped`) how it ended is kept: only the launch after an error, or the
 * block of the task, is left. `again` — closed again after a restart, and Orca still listed it.
 */
export type AgentClosing = { why: 'hung' | 'error' | 'skipped'; terminalId: string | null; sessionId: string | null; at: number; done?: boolean; again?: boolean }

/** Why the plugin went on with an agent by itself over its background command (task #159): it went on for over an hour
 *  after the turn (`hung`), or it is gone — Orca or the computer restarted — while the task waited for its owner (`lost`). */
export type CommandCause = CommandWentOn['why']

/** An event `agent.status.changed` as the runs take it: `mainAgent` (an Orca that gives it) — the agent's own state,
 *  apart from the background commands it left running, how its last turn ended and since when. */
export type AgentEvent = {
  workspaceId: string | null
  workspaceListId?: string
  terminalId?: string
  sessionId?: string
  state: NonNullable<Run['agentState']>
  receivedAt?: number
  mainAgent?: { state: NonNullable<Run['agentState']>; outcome?: string; stateStartedAt: number }
}

/**
 * The setup Orca runs in a task's new workspace before its agent (`setupAgentStartupPolicy: wait-for-setup`): running
 * since the workspace was made, passed, or failed with its exit code (124: Orca's wait ran out) — or skipped: orca.yaml
 * asks for it, and Orca started the agent without it (task #138; `closed` — the plugin closed that agent's terminal).
 * `workspaceId` — the workspace it ran in: the plugin never starts an agent in a workspace whose setup failed or was
 * skipped.
 */
export type RunSetup = { workspaceId: string; state: 'running' | 'passed' | 'failed' | 'skipped'; code: number | null; since: number; at: number | null; closed?: boolean }

/** Why the plugin stopped a task before its agent worked: its setup failed (its exit code), Claude Code waits on its
 *  first screen, or Orca skipped the setup (task #138: the workspace by the last part of its path, whether the agent's
 *  terminal was closed; task #144: whether the setup was approved here then, and why its workspace stayed after the
 *  consent). */
export type RunHalt =
  | { kind: 'setup'; code: number }
  | { kind: 'first-screen' }
  | { kind: 'skipped'; workspace: string; closed: boolean; approved?: boolean; kept?: KeptWhy }

/** A run as the storage keeps it, with the fields of steps 4–6 an older version did not keep filled in. A run of the
 *  tests or of the steps after the merge of a version before 0.2.1 typed its command into the terminal: it began. */
function filled(run: Run): Run {
  const kept = run as Partial<Run>
  const after = kept.after ?? null
  const older = after !== null && (after as Partial<AfterRun>).began === undefined
  return {
    ...run,
    turns: kept.turns ?? 0,
    handed: kept.handed ?? null,
    returns: kept.returns ?? 0,
    updates: kept.updates ?? 0,
    tests: kept.tests ? { ...kept.tests, began: kept.tests.began ?? true } : null,
    reviewed: kept.reviewed ?? null,
    merge: kept.merge ?? null,
    setup: kept.setup ?? null,
    halt: kept.halt ?? null,
    firstTerminal: kept.firstTerminal ?? null,
    announced: kept.announced ?? true,
    origin: kept.origin ?? null,
    after:
      after === null || !older
        ? after
        : { ...after, from: after.index, began: true, opens: 1, typed: after.endedAt === null && after.terminalId && after.marker ? after.marker : null }
  }
}

/** A task whose workspace Orca did not prepare: its setup failed (task #108) or was skipped (task #138). */
const unprepared = (run: Pick<Run, 'setup'>): boolean => run.setup?.state === 'failed' || run.setup?.state === 'skipped'

/** The agent, model and effort the plugin launches a task's agent with. */
export const choiceOfRun = (run: Run): Choice => tuned({ agent: run.agent, model: run.model ?? null, effort: run.effort ?? null })

/** The key of the tickets of a task's launches (plugin/launch.ts). */
export const launchKey = (run: Pick<Run, 'projectId' | 'number'>): string => `task ${run.projectId} #${run.number}`

/** What a resumed session of an agent keeps of the model and effort of its launch: Claude its model, Codex nothing
 *  (their CLIs resume so without the flags). */
const RESUME_KEEPS: Record<string, ('model' | 'effort')[]> = { claude: ['model'], codex: [] }

/** What of its choice a task's agent runs without after its session was resumed. */
export function lostOnResume(run: Run): ('model' | 'effort')[] {
  const choice = choiceOfRun(run)
  const keeps = RESUME_KEEPS[run.agent] ?? []
  return (['model', 'effort'] as const).filter((k) => choice[k] !== null && !keeps.includes(k))
}

/** The panel's view of what a task's agent was launched with. */
export function launchViewOf(run: Run): LaunchView {
  const choice = choiceOfRun(run)
  const resumed = run.resumed ?? []
  return {
    agent: run.agentLabel,
    model: choice.model === null ? null : (run.modelName ?? choice.model),
    effort: choice.effort,
    ...(resumed.length > 0 ? { resumed } : {})
  }
}

/** A turn of the agent ends when its state becomes «done». */
function turned(run: Run, state: Run['agentState']): void {
  if (state === 'done' && run.agentState !== 'done') run.turns += 1
}

/** An answer from the panel to a task this computer runs, kept in the run until it is through. */
export type RunAnswer = {
  text: string
  /** Who answered (the login of gh) and when. */
  by: string
  at: number
  /** Its comment in the issue, once it is there. */
  commentId: number | null
  /** How it reaches the agent: typed into the chat of the agent there, of a session resumed for it, or in the prompt of
   *  an agent launched for it; null before the agent was looked at. */
  via: 'chat' | 'resume' | 'launch' | null
  /** When it was last given to the agent's terminal — written before Orca is asked, so a try again after a lost
   *  answer of Orca reads the terminal first —, and when the terminal took it (or a launch got it in its prompt). */
  typedAt: number | null
  sentAt: number | null
  /** It reached the agent: it is in the agent's terminal after the question, or the agent works. */
  delivered: boolean
  /** Steps that failed since the owner last pressed «Ответить агенту», and the last error. */
  tries: number
  error: string | null
}

/** A row of `agents.list`: `stateStartedAt` — since when its state is what it is (ms). `workspaceId` — the workspace of
 *  Orca it was found in, when that is not the task's own: a person moved its tab there (task #164). */
type AgentRow = { terminalId: string | null; agent: string | null; state: NonNullable<Run['agentState']>; sessionId?: string | null; stateStartedAt?: number; workspaceId?: string }

/**
 * Whether the agent of a launched task waits for a person: Orca's status `blocked` (it asks for a permission, a
 * choice), or `waiting` right after it worked (it asks in the middle of its turn) or right after its turn ended (it
 * ended it with a question). Not an agent that never worked yet (it starts, its prompt still to come). A report of its
 * self-check about the head of the branch hides no question asked before its turn ended (#107): only a turn that ended
 * «done» with it hands the work in (plugin/deliver.ts), and `waiting` after such a turn is no question.
 */
export function asks(state: Run['agentState'], before: Run['agentState'], run: Pick<Run, 'report'>): boolean {
  if (state === 'blocked') return true
  if (state !== 'waiting') return false
  if (before === 'working') return true
  return before === 'done' && run.report?.fresh !== true
}

/** The attempts to go on over the agent's background command (task #159) start anew: the owner answered, or a report is
 *  handed in. Nothing is left of a going on a restart cut (task #163). */
export const COUNT_ANEW = { commandTries: null, goingOn: null, closing: null } as const

/** The title of a terminal of the main checkout where a line of Orca's CLI runs for a task. */
const cliTitle = (run: Pick<Run, 'number'>): string => `#${run.number} · Agent Queue`

/** Orca did not answer in time: what it was asked may still be done. */
const unanswered = (error: unknown): boolean => (error as { retryable?: unknown }).retryable === true

/** Terminals of the task's agent the plugin closed: what still comes of them is no word of the task's agent. */
function leaveBehind(run: Run, terminals: readonly string[]): void {
  run.gone = [...(run.gone ?? []).filter((t) => !terminals.includes(t)), ...terminals].slice(-20)
}

/**
 * Task #167: whether Orca itself opened the chat of the task's agent (`agent`: how it shows it now) after it restarted, the
 * turn of before cut off: the same session in a terminal that is not the run's — so the plugin did not launch it —, its
 * state «done», and the last the plugin knew of it is work, its own or its background command's: no end of its turn was
 * seen, no person interrupted it. Such an agent gets no message from Orca and stands. Not while a request waits for it:
 * that one says what to do.
 */
function cutOff(run: Run, agent: { state: Run['agentState']; sessionId?: string | null; terminalId?: string | null }): boolean {
  if (agent.state !== 'done' || run.interrupted === true) return false
  if (run.sessionId === null || agent.sessionId !== run.sessionId) return false
  if (run.terminalId === null || !agent.terminalId || agent.terminalId === run.terminalId) return false
  if (run.stall?.kind === 'idle' || run.stall?.kind === 'error') return false
  if (run.untold && !run.given) return false
  // Launched by the plugin with a message and never seen: it was to work.
  return run.agentState === 'working' || (run.agentState === null && (run.launchedAt ?? null) !== null)
}

/** The task's agent stands where it should work (task #167): since when, in that terminal. */
function stand(run: Run, now: number): void {
  if (!run.standing || run.standing.terminalId !== run.terminalId) run.standing = { at: now, terminalId: run.terminalId }
}

/** The message to go on is no longer needed (task #167): the agent works by itself, or the task is its owner's. A request
 *  stays: it asks for something. */
function dropGoOn(run: Run): void {
  run.standing = null
  if (run.untold === CONTINUE_MESSAGE) Object.assign(run, { untold: null, given: null })
}

/** The end of the turn of an agent Orca lists as «done»: since when it is, or `now` when Orca does not say. */
const endOf = (row: AgentRow, now: number): number => (row.stateStartedAt && row.stateStartedAt > 0 && row.stateStartedAt <= now ? row.stateStartedAt : now)

/** Whether the task is in progress and this computer leads it, by its issue now. */
const inProgressHere = (run: Pick<Run, 'owner'>, thread: Thread): boolean =>
  thread.state === 'OPEN' && ownership(thread).owner === run.owner && thread.labels.includes(LABEL_ACTIVE) && !thread.labels.includes(LABEL_BLOCKED)

/** What tells the agent of a run from the others. */
type Known = Pick<Run, 'sessionId' | 'terminalId' | 'foreign' | 'gone'>

/** The agents a run may take for its own: not those set aside, nor what is left of a terminal the plugin closed. */
function free(all: readonly AgentRow[], run: Known): AgentRow[] {
  const set = new Set([...(run.foreign ?? []), ...(run.gone ?? [])])
  return all.filter((a) => a.terminalId === null || !set.has(a.terminalId))
}

/** The agent of a run among agents of any workspace: by its session, or its terminal. */
function mine(all: readonly AgentRow[], run: Known): AgentRow | null {
  const agents = free(all, run)
  return agents.find((a) => run.sessionId !== null && a.sessionId === run.sessionId) ?? agents.find((a) => run.terminalId !== null && a.terminalId === run.terminalId) ?? null
}

/** The agent of a run among the agents of its workspace: its session, its terminal, or — before its session is known —
 *  the first agent of its kind. */
function pick(all: readonly AgentRow[], run: Known & Pick<Run, 'agent'>): AgentRow | null {
  return mine(all, run) ?? (run.sessionId === null ? (free(all, run).find((a) => a.agent === run.agent) ?? null) : null)
}

// --- which tasks -----------------------------------------------------------------------------------------------------

/** The tasks that may be taken now, by issue number: label agent, not in progress or blocked, every dependency a
 *  closed issue or pull request of the repository. */
export function candidates(issues: GhIssue[], states: Record<number, string>): GhIssue[] {
  const open = new Set(issues.map((i) => i.number))
  return issues
    .filter((issue) => {
      const labels = new Set(issue.labels.map((l) => l.name))
      if (!labels.has(LABEL_QUEUED) || labels.has(LABEL_ACTIVE) || labels.has(LABEL_BLOCKED)) return false
      return !depsOf(issue.body).some((d) => d !== issue.number && (open.has(d) || states[d] !== 'CLOSED'))
    })
    .sort((a, b) => a.number - b.number)
}

/**
 * The tasks of the bash kit that the kit's own rule lets another take over, by issue number: label agent and
 * agent:in-progress, not blocked, led by a claim that is not the plugin's (a computer of the plugin keeps its own
 * tasks), and no comment of the issue author — nor the issue itself — younger than STALE_MS. Whether an agent of it
 * still lives in Orca the round checks (Runs.round).
 */
export function abandoned(issues: GhIssue[], now: number): GhIssue[] {
  return issues
    .filter((issue) => {
      const labels = new Set(issue.labels.map((l) => l.name))
      if (!labels.has(LABEL_QUEUED) || !labels.has(LABEL_ACTIVE) || labels.has(LABEL_BLOCKED)) return false
      const owner = ownership(issueThread(issue)).owner
      if (owner !== null && owner.startsWith('plugin:')) return false
      return now - lastActivity(issue) > STALE_MS
    })
    .sort((a, b) => a.number - b.number)
}

/** The last activity of a task by the kit's rule: its newest comment of the issue author, or its creation. */
function lastActivity(issue: { createdAt: string; author: { login: string } | null; comments: { author: { login: string } | null; createdAt: string }[] }): number {
  const author = issue.author?.login ?? null
  return Math.max(time(issue.createdAt), ...issue.comments.filter((c) => author !== null && c.author?.login === author).map((c) => time(c.createdAt)))
}

// --- the thread of an issue ------------------------------------------------------------------------------------------

export type ThreadComment = { id: number; author: string | null; body: string; createdAt: string }

/** An issue as the claim reads it, straight from GitHub (never the search index). */
export type Thread = {
  number: number
  title: string
  url: string
  state: string
  createdAt: string
  body: string
  author: string | null
  labels: string[]
  comments: ThreadComment[]
  /** When agent:in-progress was last taken off the issue (ms); null when never. */
  freedAt: number | null
}

const THREAD_QUERY = `query($owner: String!, $name: String!, $number: Int!) { repository(owner: $owner, name: $name) { issue(number: $number) {
  number title url state createdAt body author { login } labels(first: 50) { nodes { name } }
  comments(last: 100) { nodes { databaseId createdAt body author { login } } }
  timelineItems(last: 100, itemTypes: [UNLABELED_EVENT]) { nodes { ... on UnlabeledEvent { createdAt label { name } } } } } } }`

async function gh(sys: Sys, cwd: string, args: string[]): Promise<RunResult> {
  return sys.run('gh', args, { cwd, timeoutMs: 60_000 })
}

/** Runs gh and fails with its last line. */
async function ghOk(sys: Sys, cwd: string, args: string[]): Promise<string> {
  const r = await gh(sys, cwd, args)
  if (r.code !== 0) throw new TakeError(`gh ${args.slice(0, 2).join(' ')}: ${lastLine(r.stderr || r.stdout) || `exit ${r.code}`}`)
  return r.stdout
}

/** The thread of an issue now. */
export async function readIssue(sys: Sys, cwd: string, repo: string, number: number): Promise<Thread> {
  const [owner, name] = repo.split('/')
  const out = await ghOk(sys, cwd, ['api', 'graphql', '-f', `query=${THREAD_QUERY}`, '-f', `owner=${owner}`, '-f', `name=${name}`, '-F', `number=${number}`])
  type Node = {
    number: number
    title: string
    url: string
    state: string
    createdAt: string
    body: string | null
    author: { login: string } | null
    labels: { nodes: { name: string }[] }
    comments: { nodes: { databaseId: number; createdAt: string; body: string | null; author: { login: string } | null }[] }
    timelineItems: { nodes: ({ createdAt?: string; label?: { name: string } } | null)[] }
  }
  let issue: Node | null | undefined
  try {
    issue = (JSON.parse(out) as { data?: { repository?: { issue?: Node | null } | null } }).data?.repository?.issue
  } catch {
    issue = undefined
  }
  if (!issue) throw new TakeError(`gh api graphql: no issue #${number} of ${repo}`)
  const freed = issue.timelineItems.nodes
    .filter((n): n is { createdAt: string; label: { name: string } } => !!n && n.label?.name === LABEL_ACTIVE && typeof n.createdAt === 'string')
    .map((n) => time(n.createdAt))
  return {
    number: issue.number,
    title: issue.title,
    url: issue.url,
    state: issue.state,
    createdAt: issue.createdAt,
    body: issue.body ?? '',
    author: issue.author?.login ?? null,
    labels: issue.labels.nodes.map((l) => l.name),
    comments: issue.comments.nodes.map((c) => ({ id: c.databaseId, author: c.author?.login ?? null, body: c.body ?? '', createdAt: c.createdAt })),
    freedAt: freed.length > 0 ? Math.max(...freed) : null
  }
}

/** The owner a claim comment of the kit names («Взял в работу (X)», «… задачу забрал X и продолжает»), or null. */
export function claimOwner(body: string): string | null {
  return (
    /^🤖 Взял в работу \(([^)\s]+)\)/u.exec(body)?.[1] ??
    /^🤖 Предыдущий координатор молчал[^\n]*? задачу забрал (\S+) и продолжает/u.exec(body)?.[1] ??
    null
  )
}

/** Who leads a task by its thread, as the kit reads it (`agent-queue owner`): the
 *  newest claim, confirmation or cancellation of the issue author; `pending` — a claim that took the task from another
 *  owner and is not confirmed yet. */
export function ownership(thread: { author: string | null; comments: { author: string | null; body: string }[] }): {
  owner: string | null
  pending: boolean
  previous: string | null
} {
  const events: { kind: 'claim' | 'confirm' | 'cancel'; to: string }[] = []
  for (const c of thread.comments) {
    if (thread.author === null || c.author !== thread.author) continue
    const claim = claimOwner(c.body)
    const confirm = /^🤖 Перехват подтверждён \(([^)\s]+)\)/u.exec(c.body)?.[1]
    const cancel = /^🤖 Повторный захват ошибочный \(([^)\s]+)\): задачу ведёт ([^\s,;)]+)/u.exec(c.body)?.[2]
    if (claim) events.push({ kind: 'claim', to: claim })
    else if (confirm) events.push({ kind: 'confirm', to: confirm })
    else if (cancel) events.push({ kind: 'cancel', to: cancel.replace(/[.]$/, '') })
  }
  const last = events.at(-1)
  const previous = events.length > 1 ? events[events.length - 2].to : null
  return { owner: last?.to ?? null, pending: last?.kind === 'claim' && previous !== null && previous !== last.to, previous }
}

/** The claims of the task's present attempt — after the last time agent:in-progress was taken off —, first one first. */
export function attemptClaims(thread: Thread): { id: number; owner: string; at: number }[] {
  const since = thread.freedAt ?? -Infinity
  return thread.comments
    .filter((c) => thread.author !== null && c.author === thread.author && claimOwner(c.body) !== null && time(c.createdAt) >= since)
    .map((c) => ({ id: c.id, owner: claimOwner(c.body) as string, at: time(c.createdAt) }))
    .sort((a, b) => a.at - b.at || a.id - b.id)
}

/** A task the plugin may claim now: open, of the logged-in author, label agent, not in progress or blocked. */
export function claimable(thread: Thread, login: string): boolean {
  return (
    thread.state === 'OPEN' &&
    thread.author === login &&
    thread.labels.includes(LABEL_QUEUED) &&
    !thread.labels.includes(LABEL_ACTIVE) &&
    !thread.labels.includes(LABEL_BLOCKED)
  )
}

export const claimText = (owner: string, branch: string, attempt: string, resumed: boolean): string =>
  resumed
    ? `🤖 Взял в работу (${owner}), продолжаю с существующей ветки \`${branch}\`. Плагин Agent Queue, попытка ${attempt}.`
    : `🤖 Взял в работу (${owner}). Ветка: \`${branch}\`. Плагин Agent Queue, попытка ${attempt}.`

/** The claim of a task the kit abandoned, in the kit's text of a takeover (the claim of a stale task). */
export const takeoverText = (owner: string, branch: string, attempt: string, resumed: boolean): string =>
  `🤖 Предыдущий координатор молчал больше ${STALE_MS / 3600_000} ч — задачу забрал ${owner} и продолжает${resumed ? ` с ветки \`${branch}\`` : ''}. Плагин Agent Queue, попытка ${attempt}.`

/** A task of the kit the plugin may take over now (the thread read straight from GitHub): see abandoned. */
export function takeable(thread: Thread, login: string, now: number): boolean {
  const owner = ownership(thread).owner
  return (
    thread.state === 'OPEN' &&
    thread.author === login &&
    thread.labels.includes(LABEL_QUEUED) &&
    thread.labels.includes(LABEL_ACTIVE) &&
    !thread.labels.includes(LABEL_BLOCKED) &&
    !(owner !== null && owner.startsWith('plugin:')) &&
    now - lastActivity({ createdAt: thread.createdAt, author: thread.author === null ? null : { login: thread.author }, comments: thread.comments.map((c) => ({ author: c.author === null ? null : { login: c.author }, createdAt: c.createdAt })) }) > STALE_MS
  )
}

/** Whether a branch is on origin: `git ls-remote --exit-code` answers 2 when it is not; anything else is an error. */
async function onOrigin(sys: Sys, main: string, branch: string): Promise<boolean> {
  const r = await sys.run('git', ['ls-remote', '--exit-code', '--heads', 'origin', branch], { cwd: main, timeoutMs: 60_000 })
  if (r.code === 0) return true
  if (r.code === 2) return false
  throw new TakeError(`git ls-remote origin ${branch}: ${lastLine(r.stderr || r.stdout) || `exit ${r.code}`}`)
}

export type Claim =
  | { won: true; thread: Thread; resumed: boolean }
  | { won: false; why: string }

/**
 * Claims a task for this computer: the label agent:in-progress and the claim comment, then the issue read again —
 * the first claim of the attempt leads. A claim that came later is deleted (or cancelled in the kit's format when it
 * cannot be), and nothing is started for it.
 *
 * `takeover` (at `now`) — a task the kit abandoned (abandoned, takeable): its label stays, the claim is the kit's text
 * of a takeover, and the claims of this takeover are those after the newest comment the plugin read before its own;
 * any other comment of the author after that one — a sign that its agent lives — or the task no longer in progress
 * takes the claim back.
 */
export async function claimIssue(
  sys: Sys,
  input: { main: string; repo: string; number: number; owner: string; attempt: string; login: string; takeover?: { now: number } },
  wait: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms))
): Promise<Claim> {
  const { main, repo, number, owner, attempt, login, takeover } = input
  const before = await readIssue(sys, main, repo, number)
  if (takeover ? !takeable(before, login, takeover.now) : !claimable(before, login)) return { won: false, why: 'the task is no longer free' }
  const branch = branchOf(number)
  const resumed = await onOrigin(sys, main, branch)
  if (!takeover) await ghOk(sys, main, ['issue', 'edit', String(number), '--repo', repo, '--add-label', LABEL_ACTIVE])
  const since = Math.max(0, ...before.comments.map((c) => c.id))
  let posted: string
  try {
    const text = takeover ? takeoverText(owner, branch, attempt, resumed) : claimText(owner, branch, attempt, resumed)
    posted = await ghOk(sys, main, ['api', `repos/${repo}/issues/${number}/comments`, '-f', `body=${text}`])
  } catch (error) {
    // No claim in the thread: the label goes off again, unless another claim came meanwhile, so the task is free.
    const now = await readIssue(sys, main, repo, number).catch(() => null)
    if (!takeover && now && attemptClaims(now).length === 0) await gh(sys, main, ['issue', 'edit', String(number), '--repo', repo, '--remove-label', LABEL_ACTIVE])
    throw error
  }
  let mine: number
  try {
    mine = Number((JSON.parse(posted) as { id?: unknown }).id)
  } catch {
    mine = NaN
  }
  if (!Number.isFinite(mine)) throw new TakeError('gh api: the claim comment has no id')
  let after = await readIssue(sys, main, repo, number)
  for (let i = 0; i < 2 && !after.comments.some((c) => c.id === mine); i++) {
    await wait(1000)
    after = await readIssue(sys, main, repo, number)
  }
  let first = attemptClaims(after)[0]
  if (takeover) {
    const later = after.comments.filter((c) => after.author !== null && c.author === after.author && c.id > since)
    const lives = later.some((c) => c.id < mine && claimOwner(c.body) === null)
    const held = !after.labels.includes(LABEL_ACTIVE) || after.labels.includes(LABEL_BLOCKED)
    const claims = later
      .filter((c) => claimOwner(c.body) !== null)
      .map((c) => ({ id: c.id, owner: claimOwner(c.body) as string, at: time(c.createdAt) }))
      .sort((a, b) => a.at - b.at || a.id - b.id)
    // Its old owner spoke, or the task was let go meanwhile: the old owner leads on, or the task is in the queue again.
    first = lives || held ? { id: -1, owner: ownership(before).owner ?? '', at: 0 } : claims[0]
  }
  if (!first || first.id !== mine) {
    const leader = first?.owner || null
    let deleted = false
    for (let i = 0; i < 3 && !deleted; i++) {
      deleted = (await gh(sys, main, ['api', '-X', 'DELETE', `repos/${repo}/issues/comments/${mine}`])).code === 0
    }
    if (!deleted && leader) {
      await gh(sys, main, ['issue', 'comment', String(number), '--repo', repo, '--body', `🤖 Повторный захват ошибочный (${owner}): задачу ведёт ${leader}.`])
    }
    return { won: false, why: leader ? `the claim of ${leader} came first` : 'the claim is not in the thread' }
  }
  const prior = ownership(before)
  if (prior.owner !== null && prior.owner !== owner) {
    await ghOk(sys, main, [
      'issue', 'comment', String(number), '--repo', repo, '--body',
      takeover
        ? `🤖 Перехват подтверждён (${owner}): плагин Agent Queue, попытка ${attempt}; задачу вёл ${prior.owner}, он молчал больше ${STALE_MS / 3600_000} ч, и живого агента задачи в Orca на этом компьютере нет.`
        : `🤖 Перехват подтверждён (${owner}): плагин Agent Queue, попытка ${attempt}; задачу вёл ${prior.owner}, она была свободна.`
    ])
  }
  return { won: true, thread: after, resumed }
}

// --- the picture -----------------------------------------------------------------------------------------------------

export type PictureCheck = { ok: true } | { ok: false; why: string } | { ok: 'unknown'; why: string }

/**
 * Whether the approved picture in force is there: its «Срок» has not passed, its link (Orca's share page) holds the
 * frame of the picture, and the picture's own file loads with text. A page or a file that is not found is gone; a
 * network error or another answer cannot tell (`unknown`: the plugin tries again later).
 */
export async function checkPicture(fetch: Fetcher, picture: Pick<Picture, 'link' | 'expiry'>, now: number): Promise<PictureCheck> {
  if (picture.expiry !== null && Number.isFinite(Date.parse(picture.expiry)) && Date.parse(picture.expiry) <= now) {
    return { ok: false, why: `её ссылка истекла ${picture.expiry}` }
  }
  if (picture.link === null || !/^https?:\/\//.test(picture.link)) return { ok: false, why: 'в разделе нет ссылки на публикацию' }
  const get = async (url: string) => {
    try {
      const r = await fetch(url)
      return { status: r.status, text: r.status === 200 ? await r.text() : '' }
    } catch (error) {
      return { status: 0, text: reason(error) }
    }
  }
  const page = await get(picture.link)
  if (page.status === 404 || page.status === 410) return { ok: false, why: `публикации по ссылке ${picture.link} нет (HTTP ${page.status})` }
  if (page.status !== 200) return { ok: 'unknown', why: `ссылка ${picture.link} не ответила (${page.status === 0 ? page.text : `HTTP ${page.status}`})` }
  const src = /<iframe\b[^>]*\ssrc="(https?:\/\/[^"]+)"/i.exec(page.text)?.[1]
  if (!src) return { ok: false, why: `страница ссылки ${picture.link} не показывает картину (публикация удалена или закрыта)` }
  const file = await get(src.replace(/&amp;/g, '&'))
  if (file.status === 404 || file.status === 410) return { ok: false, why: `файл картины по ссылке ${picture.link} не найден (HTTP ${file.status})` }
  if (file.status !== 200) return { ok: 'unknown', why: `файл картины не ответил (${file.status === 0 ? file.text : `HTTP ${file.status}`})` }
  if (file.text.trim() === '') return { ok: false, why: `файл картины по ссылке ${picture.link} пустой` }
  return { ok: true }
}

// --- «Ждёт тебя» -----------------------------------------------------------------------------------------------------

/**
 * How an answer from the panel reaches a waiting task (protocol.ts, AnswerRoute): a task this computer runs — its claim
 * leads the thread — through its agent (`chat` while the agent waits, otherwise `restart`); a task another computer of
 * the plugin leads, there; any other (the kit's, or nobody's) by a comment and back to the queue.
 */
export function routeOf(run: Pick<Run, 'owner' | 'state'> | null, owner: string | null, machine: string): AnswerRoute {
  if (run && owner === run.owner) return run.state === 'waiting' ? 'chat' : 'restart'
  if (owner !== null && owner.startsWith('plugin:') && owner !== machine) return 'other'
  return 'queue'
}

/** The comment of an answer already in the thread — the author's, with this text, after the newest 🤖 comment (the
 *  block it answers) —, or null. */
export function answerComment(thread: Pick<Thread, 'author' | 'comments'>, text: string): number | null {
  let note = -1
  thread.comments.forEach((c, i) => {
    if (thread.author !== null && c.author === thread.author && c.body.startsWith('🤖')) note = i
  })
  const found = thread.comments.slice(note + 1).find((c) => thread.author !== null && c.author === thread.author && c.body.trim() === text.trim())
  return found ? found.id : null
}

/** The id of the newest comment of an issue; 0 without one. */
const newestComment = (thread: Pick<Thread, 'comments'>): number => Math.max(0, ...thread.comments.map((c) => c.id))

/** Posts a comment and answers its id. */
async function postComment(sys: Sys, main: string, repo: string, number: number, body: string): Promise<number> {
  const posted = await ghOk(sys, main, ['api', `repos/${repo}/issues/${number}/comments`, '-f', `body=${body}`])
  let id: number
  try {
    id = Number((JSON.parse(posted) as { id?: unknown }).id)
  } catch {
    id = NaN
  }
  if (!Number.isFinite(id)) throw new TakeError('gh api: the comment has no id')
  return id
}

/** The issue's word that the agent waits for a person — never its question: what its terminal shows stays out of
 *  GitHub (the rule of the project's data). */
export const askText = (run: Pick<Run, 'number' | 'title' | 'owner'>, state: string): string =>
  `🤖 Агент задачи ждёт человека (статус Orca: ${state}): его вопрос — в чате агента, рабочее место «#${run.number} ${run.title}» (${run.owner}). Ответьте в панели Agent Queue («Ждёт тебя» → «Ответить агенту») или прямо в чате агента — задача вернётся в работу.`

const answerPrompt = (answer: string): string => ` Ответ владельца на вопрос задачи: ${oneLine(answer)}`

/** The issue's word that the plugin gave the task to its owner though its agent asks nothing (task #142) — never the
 *  agent's message, its error or its command: what its terminal shows stays out of GitHub (the rule of the project's
 *  data). Each opens with its STALL_OPENINGS, by which the queue tells «Ждёт тебя» why on every computer. `tried`: the
 *  plugin already went on by itself over the agent's background command (task #159). */
export function stallText(run: Pick<Run, 'number' | 'title' | 'owner'>, why: StallKind, tried = false): string {
  const place = `рабочее место «#${run.number} ${run.title}» (${run.owner})`
  const answer = 'Ответьте в панели Agent Queue («Ждёт тебя» → «Ответить агенту») или прямо в чате агента — задача вернётся в работу.'
  if (why === 'command')
    return `${STALL_OPENINGS.command} после конца хода: ${place}. Возможно, она зависла — посмотрите её в чате агента. ${tried ? 'Плагин уже продолжал агента сам.' : 'Сам плагин агента не продолжил: закрыть его терминал не удалось.'} ${answer}`
  if (why === 'idle')
    return `${STALL_OPENINGS.idle} и молчит ${STALLS.idleMs / 60_000} мин: его последнее сообщение — в чате агента, ${place}. ${answer}`
  return `${STALL_OPENINGS.errors}, плагин продолжал его сам ${STALLS.tries} раза: ${place}. Текст ошибки — в панели Agent Queue и в чате агента. ${answer}`
}

/** The issue's word that the plugin went on with the agent by itself over its background command (task #159) — never the
 *  command or the agent's words (the rule of the project's data), and never opening as a reason of «Ждёт тебя»
 *  (STALL_OPENINGS). The queue reads the step «Агент делает код…» from it (plugin/queue.ts, stepOf). */
export const commandText = (run: Pick<Run, 'number' | 'title'>, why: CommandCause): string =>
  why === 'hung'
    ? `🤖 Фоновая команда агента задачи шла больше часа после конца хода. Плагин один раз продолжил агента сам: рабочее место «#${run.number} ${run.title}».`
    : `🤖 Фоновой команды агента задачи больше нет: Orca или компьютер перезапускали. Плагин сам вернул задачу в работу: рабочее место «#${run.number} ${run.title}».`

// --- the assignment --------------------------------------------------------------------------------------------------

/** The skeleton of the report: the self-check file of the kit, with nothing checked yet. */
export function reportSkeleton(number: number, section: string | null, points: string[], picture: Picture | null) {
  return {
    issue: number,
    sha: null,
    section,
    points: points.map((text) => ({ text, met: null, evidence: null })),
    picture: picture === null ? null : { ...picture, met: null, evidence: null }
  }
}

/** The whole assignment of the task's agent, the file task.md the prompt names. */
export function assignment(input: {
  number: number
  title: string
  url: string
  repo: string
  base: string
  branch: string
  resumed: boolean
  /** The workspace is the task's worktree of an earlier attempt this computer did not make (the kit's): kept as it is. */
  adopted?: boolean
  body: string
  comments: { body: string; createdAt: string }[]
  section: string | null
  points: string[]
  picture: Picture | null
  dataRule: string
  /** The first task of an empty project without the command of the full tests (task #132). */
  prepares?: boolean
}): string {
  const skeleton = JSON.stringify(reportSkeleton(input.number, input.section, input.points, input.picture), null, 2)
  const quote = (text: string) => (text.trim() === '' ? '(empty)' : text.trim())
  const parts = [
    `# Task #${input.number} of the agent queue: ${input.title}`,
    '',
    `You are the agent of task #${input.number} of this project's agent queue (${input.repo}, ${input.url}). The Orca plugin Agent Queue took the task, made this workspace on the branch \`${input.branch}\` and started you: you write the code and the report of your self-check, alone. The plugin runs the full tests of your commit, checks your report against «Готово, когда», opens the pull request and merges it. The rules of the project's CLAUDE.md and AGENTS.md for entry sessions (putting requests into the queue, the picture, the review) are not for you: never enqueue anything.`,
    '',
    '## What to hand in',
    '',
    `1. The change, committed on the branch \`${input.branch}\` and pushed: \`git push origin HEAD:${input.branch}\` — never to \`${input.base}\`, and with \`--force-with-lease\` only after a rebase onto \`origin/${input.base}\`. ${
      input.adopted
        ? `This workspace is the worktree of an earlier attempt of the task (the agent queue of the bash kit led it before the project moved to the plugin): its local commits and its uncommitted changes are that attempt's work — keep them, never \`git reset --hard\`, \`git checkout --\` or \`git clean\` it. Look at it first (\`git status\`, \`git log\`), then \`git fetch origin\`${input.resumed ? `, and when \`origin/${input.branch}\` has commits this worktree lacks, bring them in (\`git merge --ff-only origin/${input.branch}\`, or a rebase of the local commits onto it)` : ''}; go on from there — the plan and the steps of the earlier attempt are in the issue's 🤖 comments. Its earlier self-check, test runs and pull request text do not count: write your report anew, as below; the plugin runs the full tests of your commit itself and uses an open pull request of the branch.`
        : input.resumed
          ? `The branch \`${input.branch}\` is on origin already (an earlier attempt): start from it — \`git fetch origin ${input.branch} && git reset --hard FETCH_HEAD\` — and go on from there.`
          : `Start from \`origin/${input.base}\`.`
    }`,
    `2. The report of your self-check: the file whose path \`git rev-parse --path-format=absolute --git-path ${REPORT_PATH}\` prints in this workspace (in the git directory: never commit it). Its format is the kit's self-check file (\`agent-queue self-check\`): the JSON below, with \`sha\` — all 40 hex digits of the commit of the branch the report is about, the head of the branch after your last commit —, and for every point \`met\` (true only when you checked it) and \`evidence\` (how: the test that proves it, the command and what it showed, what you viewed); the texts of the points and their order unchanged. With a picture, \`picture.met\` and \`picture.evidence\`: what you viewed and compared; its other fields as they are. A report whose \`sha\` is not the head of the branch is stale: write it anew after every commit. A report belongs to one attempt: when the plugin gives the task back to you, it moves the report it took to ${ATTEMPTS_DIR}/ beside it, and you write a new one.`,
    '3. Never open or merge a pull request, change the labels of the issue or run the queue\'s commands (`agent-queue`): the plugin does that.',
    '',
    '```json',
    skeleton,
    '```',
    '',
    '## How to work',
    '',
    '- Read `.agent-queue/task-rules.md` of the project when it has one, and follow it: which documents to read, the commands of its tests, what a worktree must never do.',
    '- «Рабочее место — твоё» (this workspace is yours): the tests, the migrations and the commands of a database only with the project\'s commands for a workspace (`.agent-queue/task-rules.md`), with this workspace\'s own .env and its own database. Never the containers, the database or the .env of the main checkout (`docker exec <project>-app-1`, `docker compose exec` of its stack): that is the owner\'s development database, and RefreshDatabase wipes it. An MCP server that answers from the main checkout — for the schema and the documentation only. The setup did not pass, there is no .env or it is not this workspace\'s: never work around it with the main checkout\'s database — ask the person in this terminal.',
    `- The rule of this project's data, for commits, documents, test fixtures and the report: ${input.dataRule.trim() === '' ? '(none given)' : input.dataRule.trim()}`,
    '- A question the task and the project\'s documents do not settle — a choice of technology among them —, a dependency to add or change, a point you cannot meet or cannot check: never guess. Ask the person in this terminal and wait for the answer; in the report a point is `met: true` only when you checked it.',
    '',
    ...(input.prepares ? [...prepareSection(), ''] : []),
    '## The task (the issue body, verbatim)',
    '',
    quote(input.body),
    ''
  ]
  if (input.comments.length > 0) {
    parts.push("## The owner's comments (verbatim, oldest first)", '')
    for (const c of input.comments) parts.push(`### ${c.createdAt}`, '', quote(c.body), '')
  }
  parts.push(`## «${input.section ?? 'Готово, когда'}» — the points of your self-check`, '', ...input.points.map((p) => `- ${p.replace(/\n/g, '\n  ')}`), '')
  parts.push('## The approved picture', '')
  if (input.picture === null) {
    parts.push('The task has no approved picture in force: no comparison with one.')
  } else {
    parts.push(
      `The owner approved the picture of this task before it was enqueued: link ${input.picture.link}, id ${input.picture.id ?? '?'}${input.picture.expiry ? `, expires ${input.picture.expiry}` : ''}. Its section in force («${input.picture.heading}»):`,
      '',
      input.picture.section,
      '',
      'Open it as the owner saw it, in Orca\'s built-in browser — the Orca CLI is `"${ORCA_CLI_COMMAND:-orca-ide}"`, never a bare `orca`: `tab create --url <link> --json` gives your page; `eval --page <page> --expression "document.querySelector(\'iframe\').src" --json` gives the address of the picture\'s own file, `goto --page <page> --url <that address> --json` opens it alone; read and click through it (`snapshot`, `click`, `screenshot`, `viewport --width 390 --height 844 --mobile` and `--width 1440 --height 900`, and `--width 1920 --height 1080` when it shows a page that visitors of the site open), then `tab close --page <page> --json`. Reading the link without a browser gives only Orca\'s frame page. Build what its part for this task shows — the steps, the screens and states with their layout, elements and interface texts, «Не делаем» and «Готово, когда»; its data are invented, never copy them into the code or the fixtures; other tasks on the same page are not this task. Compare what you built with it: a page that visitors of the site open at 390, 1440 and 1920, the working pages of the owner and the staff at 390 and 1440, and write into `picture.evidence` at which widths you looked and what you saw — also when no point of the task asks for 1920. Never change or delete the publication. When it does not open, stop and ask the person in this terminal.'
    )
  }
  return parts.join('\n') + '\n'
}

/** The part of the assignment of the first task of an empty project without the command of the full tests (task
 *  #132): it also prepares the workspace for AI, writes the full tests and puts their command into tests.full. */
function prepareSection(): string[] {
  return [
    '## The first task of an empty project: the workspace for AI, the tests and their command',
    '',
    `The base branch of this project holds no code yet, and its \`.agent-queue/config.json\` names no command of the full tests (\`tests.full\`): the queue takes the project's tasks one at a time until this one is merged. Besides the task, in the same branch:`,
    '',
    `- prepare the workspace for AI by the standard «Рабочее место для ИИ» below, \`${TASK_RULES}\` included (the commands of the tests of a workspace and what a workspace must never do);`,
    '- write the full tests of the code you add, and put the command that runs them into `tests.full` of `.agent-queue/config.json` — the only change of that file the plugin merges; nothing else in `.agent-queue/` but `task-rules.md`.',
    '',
    'The plugin runs the full tests of your commit with that command; a branch without it comes back to you. The stack of the project (the language, the framework, the test runner) is the task\'s or the owner\'s choice: when the task does not name it, ask the person in this terminal — never choose it yourself.',
    '',
    'The standard «Рабочее место для ИИ»:',
    '',
    ...STANDARD.map((line, i) => `${i + 1}. ${line}`)
  ]
}

export const promptOf = (number: number, file: string): string =>
  `Ты агент задачи #${number} очереди этого проекта (плагин Agent Queue). Прочитай файл ${file} и сделай задачу, как он говорит: это всё твоё задание.`

/** The message to a task's agent the plugin starts again without a fresh report (task #117, as the approved picture
 *  words it): in English, as the plugin's other messages to an agent. */
export const CONTINUE_MESSAGE =
  "Agent Queue plugin: Orca restarted and your previous turn was cut off. Go on with the task from where you stopped. If you were waiting for a person's answer, ask again and wait. When the work is ready, write the self-check report about the head of the branch and end your turn."

/** The message to a task's agent whose turn an error cut off (task #142): the plugin goes on with it by itself, in its
 *  session — no restart of Orca, so not CONTINUE_MESSAGE. In English, as the plugin's other messages to an agent. */
export const ERROR_MESSAGE =
  "Agent Queue plugin: an error cut off your previous turn. Go on with the task from where you stopped. If you were waiting for a person's answer, ask again and wait. When the work is ready, write the self-check report about the head of the branch and end your turn."

/** The messages to a task's agent whose background command hung or is gone (task #159): the plugin goes on with it by
 *  itself. In English, as the plugin's other messages to an agent. */
const COMMAND_CHECK =
  "Check what is left of it (processes, containers, browsers) and stop only what this task started. Find out where it got stuck. Go on with the task; if you run the command again, limit its time and keep its log in the git directory of this workspace, not in a temporary folder. If you were waiting for a person's answer, ask again and wait. When the work is ready, write the self-check report about the head of the branch and end your turn; if such a report is there already, just end your turn."
export const COMMAND_MESSAGES: Record<CommandCause, string> = {
  hung: `Agent Queue plugin: your background command was still running over an hour after your turn ended, so the plugin closed your terminal. ${COMMAND_CHECK}`,
  lost: `Agent Queue plugin: Orca or the computer was restarted while the task waited for your background command, and the command is gone. ${COMMAND_CHECK}`
}

// --- the runs of this computer ---------------------------------------------------------------------------------------

export type RunsOptions = {
  now(): number
  fetch: Fetcher
  /** A task's view changed: the worker posts it to the open panels. */
  changed(view: TaskView): void
  /** A task was blocked because its agent waits for a person: the worker reads the queues again soon (and notifies). */
  asked?: () => void
  wait?: (ms: number) => Promise<void>
  /** The language of the setting, for the titles of the plugin's terminals and its notifications (default ru). */
  language?: () => Promise<Language>
  /** The tickets of the plugin's launches, which the worker's hook agent.launch.before takes (one per worker). */
  launches?: Launches
  /** The models of the agents on this computer, for the names of a task's model in the panel (Claude's list without). */
  models?: () => Promise<Record<string, ModelOptions>>
}

/** How long a run merged by this computer stays for the panel (screen A3) after its end. */
export const MERGED_KEPT_MS = 24 * 3600_000

/** What a round of a project knows: its open issues of the queue and the states of their other numbers, and when their
 *  read began (the clock of RunsOptions.now). */
export type ProjectRead = { issues: GhIssue[]; states: Record<number, string>; login: string; at: number }

/** The kit's texts for a task it cannot do: the owner answers them the same way. */
const NO_POINTS =
  '🤖 В задаче нет раздела «Готово, когда»: без пунктов самопроверки задачу не веду. Добавьте раздел с проверяемыми пунктами (тело задачи или комментарий) и снимите метку `agent:blocked`.'
const doubtsText = (doubts: string[]) =>
  `🤖 Разделы задачи не читаются однозначно: ${doubts.join('; ')}. Перепишите их простым Markdown: заголовок — строка \`## <название>\` с начала строки, вне блоков кода и HTML; пункты «Готово, когда» — обычный список (\`- пункт\`, продолжение — следующей строкой без пустой между ними), без блоков кода и HTML (код в обратных кавычках можно); раздел картины — без блоков кода и HTML. Затем снимите метку \`agent:blocked\`.`
const pictureText = (why: string) =>
  `🤖 Утверждённой картины нет в Orca: ${why}. Без неё задачу не веду: покажите картину заново и добавьте комментарием новый раздел «Утверждённая картина» (правило входа) или ответьте «без картины», затем снимите метку \`agent:blocked\`.`

const utc = (at: number): string => `${new Date(at).toISOString().slice(0, 16).replace('T', ' ')} UTC`

// The plugin's words when it stops a task before its agent worked (task #108): the exit code of the setup, the name of
// the workspace and the computer's mark of the claim — never what a terminal showed (the rule of the project's data).

/** The name of a task's workspace in Orca, as the plugin renamed it. */
const workspaceName = (run: Pick<Run, 'number' | 'title'>): string => `#${run.number} ${run.title}`

/** «код 1»; Orca's wait that ran out — «код 124: Orca не дождалась её конца за 2 ч». */
const codeText = (code: number): string =>
  code === SETUP_TIMEOUT_CODE ? `код ${code}: Orca не дождалась её конца за ${LIMITS.setupMs / 3600_000} ч` : `код ${code}`

/** The setup of the task's workspace failed (or Orca's wait for it ran out): the task is blocked, no agent there. */
export const setupFailedText = (run: Pick<Run, 'number' | 'title' | 'owner'>, code: number): string =>
  `🤖 Подготовка рабочего места «${workspaceName(run)}» не прошла (${codeText(code)}) на компьютере ${run.owner}, агента не запускал. Посмотрите терминал Setup в этом рабочем месте. Когда причина устранена, удалите рабочее место и снимите метку \`agent:blocked\`: плагин создаст новое, и Orca подготовит его заново.`

/** Claude Code waits on its first screen in the agent's terminal: the task is blocked until the owner passed it. */
export const firstScreenText = (run: Pick<Run, 'number' | 'title' | 'owner'>): string =>
  `🤖 Claude Code на компьютере ${run.owner} запущен впервые и ждёт ответа на своём первом экране. Откройте терминал агента в рабочем месте «${workspaceName(run)}», пройдите первый запуск и снимите метку \`agent:blocked\`: агент получит задачу в том же терминале.`

/** The name of a task's workspace by the last part of its path — Orca's own, with its suffix («agent-issue-12043-2»),
 *  whatever the workspace was renamed to (task #138); `agent-issue-N` while its path is not known. */
export const workspaceDir = (run: Pick<Run, 'number' | 'path'>): string =>
  (run.path ?? '').replace(/[\\/]+$/, '').split(/[\\/]/).at(-1) || `agent-issue-${run.number}`

/** The agent's terminal closed or not, in the words of a skip. */
const closedText = (closed: boolean): string =>
  closed ? 'его терминал закрыт' : 'его терминал закрыть не удалось: агент мог продолжить работу без подготовки, закройте его терминал сами'

/**
 * Orca skipped the setup orca.yaml asks for before the agent of the task's new workspace (task #138): the task is
 * blocked, as by a setup that failed. `closed` — the plugin closed the agent's terminal; otherwise the agent may have
 * gone on without the setup. Task #144: the setup of the project is not approved on this computer — the words of the
 * card of the task: «Одобрить и продолжить» in the panel removes the empty workspace and takes the task on; `approved` —
 * it was, and Orca still did not run the setup the plugin asked for: the settings of the project in Orca. Never what a
 * terminal showed.
 */
export const setupSkippedText = (run: Pick<Run, 'owner'>, workspace: string, closed: boolean, approved = false): string =>
  approved
    ? `🤖 Orca не запустила подготовку рабочего места «${workspace}» на компьютере ${run.owner}, хотя подготовка проекта на этом компьютере одобрена в панели Agent Queue и плагин просил её явно: агент стартовал без неё — ${closedText(closed)}. Проверьте в настройках проекта в Orca на этом компьютере запуск подготовки и источник команд (команды orca.yaml проекта). Потом удалите рабочее место и снимите метку \`agent:blocked\`: плагин создаст новое и запустит подготовку.`
    : `🤖 Orca не подготовила рабочее место «${workspace}» на компьютере ${run.owner}: подготовка (setup в orca.yaml) не одобрена на этом компьютере. Агент остановлен — ${closedText(closed)}. Одобрите подготовку в панели Agent Queue («Одобрить и продолжить» на экране задачи или «Одобрить подготовку» в карточке «Готовность к работе ИИ»): плагин сам удалит пустое рабочее место, создаст новое с подготовкой и запустит агента.`

/** Why the plugin did not remove the workspace Orca did not prepare once the setup was approved (task #144). */
const keptText = (why: KeptWhy): string =>
  why === 'changed'
    ? 'в нём есть изменения в файлах'
    : why === 'commits'
      ? 'в нём есть коммиты, которых не было при его создании'
      : why === 'unknown'
        ? 'не установить, с какого коммита оно создано'
        : why === 'live'
          ? 'в нём работает агент: он мог продолжить без подготовки'
          : 'команда Orca его не удалила'

/** The consent is there, yet the task's workspace stays (task #144): the owner removes it, or presses again. */
export const keptPlaceText = (run: Pick<Run, 'owner'>, workspace: string, why: KeptWhy): string =>
  `🤖 Подготовка проекта одобрена на компьютере ${run.owner}, но рабочее место «${workspace}» плагин не удалил: ${keptText(why)}. ${why === 'failed' || why === 'live' ? 'Нажмите «Продолжить» на экране задачи в панели Agent Queue ещё раз или удалите рабочее место сами' : 'Удалите его сами, если работа в нём не нужна,'} и снимите метку \`agent:blocked\`: плагин создаст новое рабочее место с подготовкой и запустит агента.`

/** The consent is there and the empty workspace removed (task #144): the task goes back to the queue. */
export const removedPlaceText = (run: Pick<Run, 'owner'>, workspace: string): string =>
  `🤖 Подготовка проекта одобрена на компьютере ${run.owner}: пустое рабочее место «${workspace}», где Orca не запустила подготовку, удалено, задача вернулась в очередь — плагин создаст новое рабочее место с подготовкой и запустит агента.`

/** The setup failed on a computer where the project was never prepared: the task goes back to the queue (plugin/queue.ts
 *  reads «вернулась с <computer>» from this comment, returnedFrom). */
export const unpreparedText = (run: Pick<Run, 'number' | 'title' | 'owner'>, code: number): string =>
  `🤖 На компьютере ${run.owner} проект не подготовить: подготовка рабочего места «${workspaceName(run)}» не прошла (${codeText(code)}), а на этом компьютере она ещё ни разу не проходила; агента не запускал. Вернул задачу в очередь: её возьмёт другой компьютер. Этот компьютер задач проекта больше не берёт, пока на нём не включат очередь.`

/** The tasks this computer runs, kept in the plugin's storage; every change of one goes through its own lock. */
export class Runs {
  /** The branches of the workspaces Orca is making for the plugin now, by project and workspace name: the hook
   *  workspace.create.before gives them to Orca. */
  private readonly creating = new Map<string, string>()
  private readonly locks = new Map<string, Promise<unknown>>()
  /** The workspace the agent of a task was found in last, when a person moved its tab out of the task's (task #164). */
  private readonly places = new Map<string, string>()
  /** The projects prepared on this computer (preparedKey), as read or marked since the worker started. */
  private readonly prepared = new Set<string>()
  private readonly delivery: Delivery
  readonly launches: Launches
  /** The plugin's terminals of the main checkout for Orca's CLI (task #144), and the shell of each project's. */
  private readonly terminals: CheckHost
  private readonly shells: Shells

  constructor(
    private readonly orca: Host,
    private readonly sys: Sys,
    private readonly options: RunsOptions
  ) {
    this.launches = options.launches ?? new Launches(() => options.now(), (m) => orca.log(m))
    this.terminals = terminalsOf(orca.host, (message) => orca.log(message))
    this.shells = new Shells(this.terminals, sys.platform, { now: () => options.now(), wait: (ms) => this.wait(ms) })
    this.delivery = new Delivery({
      orca,
      sys,
      now: () => options.now(),
      wait: (ms) => this.wait(ms),
      language: options.language ?? (async () => DEFAULT_LANGUAGE),
      save: (run) => this.save(run),
      block: (run, text) => this.block(run, text),
      thread: (run) => readIssue(sys, run.main, run.repo, run.number),
      leader: (thread) => ownership(thread).owner,
      readReport: (run) => this.report(run),
      forget: (run) => this.orca.storage.delete(runKey(run.projectId, run.number)),
      agent: (run) => this.agentRow(run),
      lastMessage: async (terminalId) => questionOf(await this.screen(terminalId)),
      bring: (run, terminalId, message) => this.bring(run, terminalId, message),
      closeMoved: (run) => this.closeMoved(run),
      readinessMerged: async (run, at) => {
        if (await fixReadiness(this.orca.storage, run.projectId, run.number, at)) {
          this.orca.log(`#${run.number} ${run.readiness ? 'agent:readiness' : 'the first task of the empty project'} merged: the reasons «проект» of the project are fixed on this computer`)
        }
      }
    })
  }

  /**
   * `agent.launch` of a task's agent in a workspace Orca has, with its ticket for the hook agent.launch.before: the
   * model and effort of the task go into its command — and `session`, the session it continues (Claude: `--resume`),
   * the prompt then its next message. The agent starts with them: what a resumed session lost is no longer so. The launch
   * is kept before Orca is asked (`starting`): Orca lists the agent only a while later, and its answer may be lost.
   */
  private async launchAgent(run: Run, workspaceId: string, prompt: string, session: string | null = null): Promise<string> {
    const place: LaunchPlace = { workspaceId, path: run.path }
    const undo = await this.asksToStart(run)
    const drop = this.launches.expect(launchKey(run), choiceOfRun(run), place, LAUNCH_TICKET_MS, session)
    try {
      const { terminalId } = await this.orca.host.call('agent.launch', { workspaceId, agent: run.agent, prompt })
      run.resumed = []
      // The turn that begins is no one's interrupted one (task #159).
      run.interrupted = false
      return terminalId
    } catch (error) {
      drop()
      undo(error)
      throw error
    }
  }

  /** Orca is about to be asked to start the task's agent (task #167): kept first, its terminal not known until Orca
   *  answers. Answers what takes it back when Orca said that it started none. */
  private async asksToStart(run: Run): Promise<(error: unknown) => void> {
    const { terminalId } = run
    Object.assign(run, { launchedAt: this.options.now(), terminalId: null, standing: null })
    await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
    return (error) => {
      if (!unanswered(error)) Object.assign(run, { launchedAt: null, terminalId })
    }
  }

  /** Whether an agent the plugin launched itself may still be on its way into Orca's list (task #167): LIMITS.startMs after
   *  the launch at most, while its terminal is open — or not known, as Orca did not answer. It is not missing then. */
  private async starting(run: Run): Promise<boolean> {
    const at = run.launchedAt ?? null
    if (at === null || this.options.now() - at >= LIMITS.startMs) return false
    return run.terminalId === null || (await this.terminalNow(run, run.terminalId)) !== 'gone'
  }

  /** `agent.resume` of a task's agent: Orca starts its session with no hook of a launch, so the model and effort the
   *  agent does not keep are marked on the task. */
  private async resumeAgent(run: Run, workspaceId: string, sessionId: string): Promise<string> {
    const undo = await this.asksToStart(run)
    try {
      const { terminalId } = await this.orca.host.call('agent.resume', { workspaceId, agent: run.agent as 'claude', sessionId })
      run.resumed = lostOnResume(run)
      return terminalId
    } catch (error) {
      undo(error)
      throw error
    }
  }

  /**
   * The task's agent, gone without a fresh report, goes on by itself (task #117): the message to go on
   * (CONTINUE_MESSAGE) is the prompt of the plugin's own launch — Orca sends it once the agent is ready, whatever
   * workspace its window shows; nothing is typed into a terminal and the window is never switched. Claude goes on in its
   * session: the ticket of the launch has the hook put `--resume <session>` into its command, with the model and effort
   * of the task — its chat is kept. An agent that cannot (any but Claude, its session not known), a launch that failed
   * or the hook refused, and a session that did not go on (that launch's agent was never seen before it was missing
   * again) — a new launch with the assignment and the same message: its chat is lost, the work in its branch and workspace
   * stays. A request that waits for the agent (`untold`, task #167) is that message instead. One agent of the task in
   * its workspace: the terminal of a launch never seen is closed before (alive), `agent.resume` is not asked for here.
   * Answers how it went, for the log.
   */
  private async goOn(run: Run, workspaceId: string): Promise<string> {
    const failed = run.continued ?? null
    if (failed !== null) this.orca.log(`#${run.number}: its session ${failed.sessionId} did not go on`)
    // A launch over its background command whose session did not go on (task #159): its message, not that of a restart.
    const message = failed?.command ? COMMAND_MESSAGES[failed.command] : (run.untold ?? CONTINUE_MESSAGE)
    return this.launchWith(run, workspaceId, message, { anew: failed !== null, kept: !failed?.command })
  }

  /**
   * The plugin's own launch that gives the task's agent a message (task #167), with no agent of the task left at Orca:
   * Claude in its session, the message its prompt (`anew`: its session did not go on, so not that way), otherwise anew with
   * the assignment and the message. The attempt is kept before Orca is asked (`given`; `after` — the agent's last message
   * before it), and the message until the agent begins a turn (atWork) — but for the one over a background command (`kept`
   * false), which goes on by its own steps (`goingOn`, `continued`). An answer of Orca that is lost: the agent may have
   * started, so nothing more is — the next rounds look for it. Rejects when Orca started none: the message is kept.
   */
  private async launchWith(run: Run, workspaceId: string, message: string, how: { anew?: boolean; kept?: boolean; after?: string | null } = {}): Promise<string> {
    const { anew = false, kept = true, after = null } = how
    const now = this.options.now()
    const sessionId = anew ? null : run.sessionId
    if (kept) Object.assign(run, { untold: message, askedAt: now, given: { at: now, terminalId: null, after } })
    const started = (terminalId: string) => {
      run.terminalId = terminalId
      if (kept) run.given = { at: now, terminalId, after }
    }
    run.continued = null
    if (sessionId !== null && continuable(run.agent, sessionId)) {
      try {
        started(await this.launchAgent(run, workspaceId, message, sessionId))
        run.continued = { sessionId, terminalId: run.terminalId as string, at: now }
        return `with the message in its session ${sessionId}`
      } catch (error) {
        this.orca.log(`#${run.number}: the launch that continues its session ${sessionId} failed: ${reason(error)}`)
        if (unanswered(error)) return `with the message in its session ${sessionId}, maybe: Orca did not answer`
      }
    }
    // Its new session is not known: it is found as the agent of its workspace.
    Object.assign(run, { sessionId: null, terminalId: null })
    try {
      started(await this.launchAgent(run, workspaceId, `${message} ${promptOf(run.number, run.task ?? '')}`))
      return 'anew with its assignment and the message'
    } catch (error) {
      if (unanswered(error)) return 'anew with its assignment and the message, maybe: Orca did not answer'
      Object.assign(run, { sessionId, ...(kept ? { given: null } : {}) })
      throw error
    }
  }

  /**
   * The task's agent stopped with an error and its try is due (task #142): the plugin goes on with it by itself, in the
   * same chat — ERROR_MESSAGE the prompt of its own launch, Claude's session continued by the hook (`--resume`), as for
   * an agent gone without its report (goOn, task #117), so also when the task's workspace is not open in Orca's window.
   * One agent of the task: the terminal of the agent that stopped (`row`) is closed first (closeAgent, task #163); one
   * still open, or one Orca does not name, means no launch, and the try is not spent: the next round tries again. An agent
   * that cannot go on in its session (any but Claude, its session not known, a session that did not go on) is launched anew
   * with its assignment and the message. The launch is kept before Orca is asked: when its answer is lost, or a restart
   * comes in between, the next rounds look for that agent before they start one (errorLeft). Answers false when nothing
   * was launched.
   */
  private async goOnAfterError(run: Run, workspaceId: string, row: AgentRow | null): Promise<boolean> {
    if (row !== null) {
      if (row.terminalId === null) {
        this.orca.log(`#${run.number}: Orca does not name the terminal of its agent that stopped with an error — no second agent; the next round tries again`)
        return false
      }
      run.closing = { why: 'error', terminalId: row.terminalId, sessionId: run.sessionId, at: this.options.now() }
      await this.save(run)
      const closed = await this.closeAgent(run, [row.terminalId], run.sessionId)
      if (!closed.ok) {
        run.closing = null
        this.orca.log(`#${run.number}: the terminal of its agent that stopped with an error is still open — no second agent; the next round tries again`)
        return false
      }
      leaveBehind(run, closed.terminals)
    }
    const now = this.options.now()
    run.closing = { why: 'error', terminalId: run.closing?.terminalId ?? null, sessionId: run.sessionId, at: now, done: true }
    await this.save(run)
    const sessionId = run.sessionId
    let continued: Run['continued'] = null
    let terminalId: string | null = null
    const failed = (what: string, error: unknown) => this.orca.log(`#${run.number}: ${what} failed: ${reason(error)}`)
    if (sessionId !== null && continuable(run.agent, sessionId)) {
      try {
        terminalId = await this.launchAgent(run, workspaceId, ERROR_MESSAGE, sessionId)
        continued = { sessionId, terminalId, at: now, error: true }
      } catch (error) {
        failed(`the launch that continues its session ${sessionId}`, error)
        // Orca did not answer: the agent may have started — never another one beside it.
        if (unanswered(error)) return false
      }
    }
    if (terminalId === null) {
      // Its new session is not known: it is found as the agent of its workspace.
      Object.assign(run, { sessionId: null, terminalId: null })
      await this.save(run)
      try {
        terminalId = await this.launchAgent(run, workspaceId, `${ERROR_MESSAGE} ${promptOf(run.number, run.task ?? '')}`)
      } catch (error) {
        // No agent started: the try is not spent, the next round tries again.
        failed('the launch after the error', error)
        if (!unanswered(error)) Object.assign(run, { sessionId, closing: null })
        return false
      }
    }
    Object.assign(run, { terminalId, sessionId: continued === null ? null : sessionId, continued })
    this.triedAfterError(run, now)
    const how = continued === null ? 'anew with its assignment and the message' : `with the message in its session ${sessionId}`
    this.orca.log(`#${run.number}: its agent stopped with an error — it goes on ${how} (try ${run.errorTries} of ${STALLS.tries})`)
    return true
  }

  /** A try after an error is made (task #142): counted, its agent followed from now on. */
  private triedAfterError(run: Run, at: number): void {
    Object.assign(run, { errorTries: (run.errorTries ?? 0) + 1, triedAt: at, stall: null, missingSince: null, agentState: null, closing: null })
  }

  // --- the terminal of the task's agent is closed (task #163) ---------------------------------------------------------

  /**
   * Closes the terminals of the task's agent (`terminals`), whatever workspace Orca's window shows and never switching it:
   * the one way for the four cases — its background command hung, its turn ended with an error, «Остановить», a setup Orca
   * skipped. Orca's `terminal.close` first; it closes only a terminal this plugin opened, or one of the workspace open in
   * its window — the agent Orca started with the workspace is neither, nor is any agent after a restart of Orca —, so on
   * its refusal Orca's CLI closes it (closeByOrca). CLOSE_LIMITS.totalMs for everything (`budget`). It ends by the fact:
   * closed — Orca said so, or no workspace has such a terminal by its whole list (terminalNow), also when none had from the
   * start; what Orca does not tell is not closed. The same agent (`sessionId`) in another terminal, as a restarted Orca
   * shows it, is closed too.
   */
  private async closeAgent(run: Run, terminals: readonly (string | null | undefined)[], sessionId: string | null, budget: Budget = this.budget()): Promise<Closed> {
    const left = [...new Set(terminals.filter((t): t is string => typeof t === 'string'))]
    const closed: string[] = []
    let found = false
    const open = (why: string): Closed => {
      this.orca.log(`#${run.number}: the terminal of its agent was not closed: ${why}`)
      return { ok: false, why }
    }
    for (;;) {
      const next = left.find((t) => !closed.includes(t))
      if (next !== undefined) {
        const end = await this.closeTerminal(run, next, budget)
        if (typeof end !== 'string') return open(end.why)
        found ||= end === 'closed'
        closed.push(next)
        continue
      }
      if (sessionId === null) break
      const agents = await this.agentsNow(run, sessionId)
      // One of its terminals was closed right now: that was the agent. None was there: Orca must say it is nowhere else.
      if (agents === null && !found) return open('Orca не ответила, где агент')
      const other = (agents ?? []).find((a) => a.sessionId === sessionId && (a.terminalId === null ? !found : !closed.includes(a.terminalId) && !(run.foreign ?? []).includes(a.terminalId)))
      if (!other) break
      if (other.terminalId === null) return open('Orca не назвала терминал агента')
      left.push(other.terminalId)
    }
    return { ok: true, found, terminals: closed }
  }

  /** One terminal: `closed` now, `absent` — the whole lists had no such one before —, or why it may still be open. */
  private async closeTerminal(run: Run, terminalId: string, budget: Budget): Promise<'closed' | 'absent' | { why: string }> {
    const gone = async () => (await this.terminalNow(run, terminalId)) === 'gone'
    try {
      await this.orca.host.call('terminal.close', { terminalId })
      return 'closed'
    } catch (error) {
      if (await gone()) return 'absent'
      this.orca.log(`#${run.number}: Orca did not close the terminal of its agent for the plugin (${reason(error)}) — its CLI closes it`)
    }
    const why = await this.closeByOrca(run, terminalId, budget)
    return why === null || (await gone()) ? 'closed' : { why }
  }

  /**
   * `orca terminal close` in a terminal of the main checkout (startInMain), which opens in the background: null when the
   * line passed, or why it did not. That terminal is the plugin's own, so it closes in any case — a line that did not pass
   * too, unlike those of `worktree create` and `worktree rm`: after an error the closing is tried again every round, and
   * the tabs would pile up. One that would not close holds back the next line, until a round closes it.
   */
  private async closeByOrca(run: Run, terminalId: string, budget: Budget): Promise<string | null> {
    if (!(await this.closeTab(run))) return 'вкладка прежней команды Orca «terminal close» ещё открыта'
    try {
      const main = await this.mainWorkspace(run)
      const before = main ? await this.terminals.list(main.id) : null
      let line: CliLine
      try {
        line = await this.startInMain(run, (shell) => closeCommand(terminalId, shell), (started) => this.keepTab(run, started))
      } catch (error) {
        if (main && before) await this.lostTab(run, main.id, before)
        throw error
      }
      return await this.followClosing(run, line, budget)
    } catch (error) {
      return error instanceof TakeError ? error.message : `${code(error)}: ${reason(error)}`
    } finally {
      await this.closeTab(run)
    }
  }

  /** Reads the terminal of that line every CLOSE_LIMITS.pollMs until the mark of its exit code, or the time is over. */
  private async followClosing(run: Run, line: CliLine, budget: Budget): Promise<string | null> {
    let began = false
    for (;;) {
      const read = await this.lookAtLine(run, line)
      const lines = read.state === 'unknown' ? [] : read.lines
      const outcome = outcomeOf(lines, line.marker)
      if (outcome === 'passed') return null
      began ||= startedIn(lines, line.marker)
      const over = Math.max(this.options.now() - budget.from, budget.waited) >= CLOSE_LIMITS.totalMs
      if (outcome === 'failed' || over) {
        const last = lines.filter((l) => l.trim() !== '').slice(-CLOSE_LIMITS.logLines)
        this.orca.log(`#${run.number}: «orca terminal close» ${outcome === 'failed' ? 'failed' : 'did not end in time'}; its last lines: ${last.map((l) => l.trim().slice(0, 300)).join(' ⏎ ') || 'none'}`)
        // Its line did not even begin: it may have been written for another shell.
        if (!began) this.shells.forget(run.projectId)
        return outcome === 'failed' ? 'команда Orca «terminal close» не прошла' : `команда Orca «terminal close» не закончилась за ${CLOSE_LIMITS.totalMs / 1000} с`
      }
      budget.waited += CLOSE_LIMITS.pollMs
      await this.wait(CLOSE_LIMITS.pollMs)
    }
  }

  private budget(): Budget {
    return { from: this.options.now(), waited: 0 }
  }

  /** The tab of the line that closes the agent's terminal, kept with the task before anything waits for it. */
  private async keepTab(run: Run, line: CliLine | null): Promise<void> {
    run.closingTab = line
    await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
  }

  /** Orca did not answer the opening of that tab: the one that is new among the terminals of the main checkout with the
   *  plugin's title is it — told by the lists, no terminal is read. */
  private async lostTab(run: Run, workspaceId: string, before: Listed): Promise<void> {
    if (run.closingTab || !before.complete) return
    const now = await this.terminals.list(workspaceId)
    const [opened, ...more] = now.terminals.filter((t) => t.title === cliTitle(run) && !before.terminals.some((b) => b.id === t.id))
    if (opened && more.length === 0) await this.keepTab(run, { terminalId: opened.id, marker: '', at: this.options.now(), workspaceId })
  }

  /** Closes the tab of a line that closed the agent's terminal, whatever became of the line — also one a restart left.
   *  False while it is still there. */
  private async closeTab(run: Run): Promise<boolean> {
    const line = run.closingTab ?? null
    if (line === null) return true
    try {
      await this.terminals.close(line.terminalId)
    } catch (error) {
      const listed = await this.terminals.list(line.workspaceId ?? null)
      if (!listed.complete || listed.terminals.some((t) => t.id === line.terminalId)) {
        this.orca.log(`#${run.number}: the tab of «orca terminal close» was not closed: ${reason(error)} — the next round tries again`)
        return false
      }
    }
    await this.keepTab(run, null)
    return true
  }

  /** The agents of the task's workspace now — none when Orca has no such workspace —, and the task's agent (`sessionId`:
   *  its session) when a person moved its tab to another one (task #164); null when Orca did not say. */
  private async agentsNow(run: Run, sessionId: string | null = run.sessionId): Promise<AgentRow[] | null> {
    const known = { ...run, sessionId }
    let agents: AgentRow[] = []
    try {
      if (run.workspaceId) agents = await this.agentsIn(run, run.workspaceId)
    } catch (error) {
      this.orca.log(`#${run.number}: the agents of its workspace were not read: ${reason(error)}`)
      if ((await this.workspaceOf(run).catch(() => undefined)) !== null) return null
    }
    if (mine(agents, known) !== null) return agents
    try {
      const row = await this.moved(known)
      return row === null ? agents : [...agents, row]
    } catch (error) {
      this.orca.log(`#${run.number}: ${reason(error)}`)
      return null
    }
  }

  // --- the tab of the agent moved to another workspace (task #164) ----------------------------------------------------

  /** The agents Orca lists in a workspace of the task. While the session of its agent is not known, the first agent of its
   *  kind there is taken for it (pick) — never the agent of another task, whose tab a person moved there. */
  private async agentsIn(run: Run, workspaceId: string): Promise<AgentRow[]> {
    const agents: AgentRow[] = (await this.orca.host.call('agents.list', { workspaceId })).agents
    if (run.sessionId !== null || agents.length === 0) return agents
    const others = (await this.all()).filter((r) => r.number !== run.number || r.projectId !== run.projectId)
    return agents.filter((a) => !others.some((r) => mine([a], r) !== null))
  }

  /** The other workspaces of this computer, where a tab of the task's workspace may have gone: the one its agent was found
   *  in last, those of its project, the rest. A tab stays on the computer its terminal runs on. `whole`: Orca listed all. */
  private async otherWorkspaces(run: Run): Promise<{ ids: string[]; whole: boolean }> {
    const { workspaces, truncated } = await this.orca.host.call('workspace.list', {})
    const hostOf = (w: { hostId?: string | null } | undefined): string => w?.hostId ?? 'local'
    const host = hostOf(workspaces.find((w) => w.id === run.workspaceId))
    const last = this.places.get(runKey(run.projectId, run.number))
    const rank = (w: { id: string; projectId?: string | null }): number => (w.id === last ? 0 : w.projectId === run.projectId ? 1 : 2)
    const others = workspaces.filter((w) => w.id !== run.workspaceId && hostOf(w) === host)
    return { ids: others.sort((a, b) => rank(a) - rank(b)).map((w) => w.id), whole: !truncated }
  }

  /**
   * The task's agent, not among the agents of the task's workspace, in another one: since Orca 1.4.327 a person may drag
   * its tab there, and Orca then lists it only there — the same terminal, session and process. Only by its session or its
   * terminal: an agent of its kind there is another's. Null — no workspace has it. Rejects when it was not found and Orca
   * did not tell of every workspace: whether it is gone is not known then, and nothing may be started beside it.
   */
  private async moved(run: Run): Promise<AgentRow | null> {
    if (run.sessionId === null && run.terminalId === null) return null
    const key = runKey(run.projectId, run.number)
    const { ids, whole } = await this.otherWorkspaces(run)
    let silent = whole ? null : 'Orca listed only a part of its workspaces'
    for (const id of ids) {
      let agents: AgentRow[]
      try {
        agents = (await this.orca.host.call('agents.list', { workspaceId: id })).agents
      } catch (error) {
        silent ??= `agents.list of ${id}: ${reason(error)}`
        continue
      }
      const row = mine(agents, run)
      if (row === null) continue
      if (this.places.get(key) !== id) this.orca.log(`#${run.number}: the tab of its agent is in another workspace of Orca (${id}) — the plugin goes on with it there`)
      this.places.set(key, id)
      return { ...row, workspaceId: id }
    }
    if (silent !== null) throw new TakeError(`Orca did not say where the agent is — ${silent}`)
    return null
  }

  /** A terminal of the task's workspace now, wherever its tab is: `open` — a workspace lists it; `gone` — none does, by
   *  their whole lists; `unknown` — Orca did not say. */
  private async terminalNow(run: Run, terminalId: string | null): Promise<'open' | 'gone' | 'unknown'> {
    const own = await this.terminals.list(run.workspaceId)
    if (own.terminals.some((t) => t.id === terminalId)) return 'open'
    if (!own.complete) return 'unknown'
    if (terminalId === null) return 'gone'
    const others = await this.otherWorkspaces(run).catch(() => null)
    if (others === null) return 'unknown'
    let whole = others.whole
    for (const id of others.ids) {
      const listed = await this.terminals.list(id)
      if (listed.terminals.some((t) => t.id === terminalId)) return 'open'
      whole &&= listed.complete
    }
    return whole ? 'gone' : 'unknown'
  }

  /**
   * A message of the plugin Orca did not take into the agent's chat (task #167; #164 for a tab in another workspace): Orca
   * types only into the workspace open in its window, and the plugin never switches it. The same agent gets it: its
   * terminal is closed (closeAgent) and its chat goes on in the task's workspace by the plugin's own launch, the message its
   * prompt, as after an error (goOnAfterError); one that cannot go on so is launched anew with its assignment and the
   * message (launchWith). False — its terminal is still open: nothing was started beside it.
   */
  private async bring(run: Run, terminalId: string, message: string): Promise<boolean> {
    const after = questionOf(await this.screen(terminalId))
    const closed = await this.closeAgent(run, [terminalId], run.sessionId)
    if (!closed.ok) return false
    leaveBehind(run, closed.terminals)
    Object.assign(run, { agentState: 'working' as const, missingSince: null, continued: null, stall: null })
    try {
      const how = await this.launchWith(run, run.workspaceId as string, message, { after })
      this.orca.log(`#${run.number}: its chat did not take the message of the plugin — it goes on ${how}`)
    } catch (error) {
      this.orca.log(`#${run.number}: the launch with the message of the plugin failed: ${reason(error)} — the next rounds try again`)
    }
    await this.save(run)
    return true
  }

  /** The task is merged and its workspace goes: its agent ends with it, as Orca ends the agents of a workspace it removes —
   *  also one whose tab is in another workspace, which Orca leaves there with its process in the removed folder (Windows
   *  does not remove such a folder). One that would not close holds nothing up. */
  private async closeMoved(run: Run): Promise<void> {
    try {
      const row = await this.agentRow(run)
      if (row?.workspaceId === undefined || row.terminalId === null) return
      await this.closeAgent(run, [row.terminalId], run.sessionId)
    } catch (error) {
      this.orca.log(`#${run.number}: ${reason(error)}`)
    }
  }

  /** Whether an agent of the task whose session is not known may still run in another terminal of its workspace: one of
   *  its kind is there, or Orca did not say. Never closed for it: it may be a person's. */
  private async mayBeThere(run: Run): Promise<boolean> {
    const agents = await this.agentsNow(run)
    return agents === null || agents.some((a) => a.agent === run.agent && ![...(run.foreign ?? []), ...(run.gone ?? [])].includes(a.terminalId ?? ''))
  }

  /**
   * A closing a restart cut in the middle, before the plugin goes on with the agent (`hung`, `error`): `cut` — what was
   * being closed, `row` — the task's agent at Orca now. Its terminal there, or the agent in another one: closed again, in
   * the same time as ever. `gone` — the agent may be started: no workspace of Orca has such a terminal or such an agent
   * by its whole list in two rounds at least LIMITS.missingMs apart, as an Orca just started may list them
   * late; `wait` — the second of them is still to come; `open` — it did not close, or Orca did not say.
   */
  private async closingLeft(run: Run, cut: AgentClosing, row: AgentRow | null): Promise<'gone' | 'wait' | 'open'> {
    let agent = row
    for (let again = true; ; again = false) {
      const now = await this.terminalNow(run, cut.terminalId)
      const there = now === 'open'
      if (agent === null && !there) {
        if (now === 'unknown') return 'open'
        break
      }
      run.missingSince = null
      if (!again) {
        // Closed, and still listed: Orca may be a moment late with its lists — once.
        if (cut.again) return 'open'
        cut.again = true
        return 'wait'
      }
      if (agent !== null && agent.terminalId === null) return 'open'
      this.orca.log(`#${run.number}: a restart cut the closing of its agent's terminal — closed again`)
      const closed = await this.closeAgent(run, [there ? cut.terminalId : null, agent?.terminalId], cut.sessionId)
      if (!closed.ok) return 'open'
      leaveBehind(run, closed.terminals)
      const agents = await this.agentsNow(run)
      if (agents === null) return 'open'
      agent = pick(agents, run)
    }
    if (cut.terminalId !== null) leaveBehind(run, [cut.terminalId])
    const now = this.options.now()
    if (run.missingSince !== null && now - run.missingSince >= LIMITS.missingMs) return 'gone'
    run.missingSince = run.missingSince ?? now
    return 'wait'
  }

  /**
   * A round of a task whose going on after an error a restart cut (task #163; `row`: its agent now). Its terminal not
   * closed yet: closed first (closingLeft); not closed — the next round tries again, the try not spent. Orca was asked to
   * start the agent and it is there: that was the try. Answers true when the round of the task ends here.
   */
  private async errorLeft(run: Run, cut: AgentClosing, row: AgentRow | null): Promise<boolean> {
    if (cut.done && row !== null) {
      this.triedAfterError(run, cut.at)
      return false
    }
    // Orca was asked to start it a moment ago (task #167).
    if (cut.done && (await this.starting(run))) {
      run.missingSince = run.missingSince ?? this.options.now()
      await this.save(run)
      return true
    }
    const left = await this.closingLeft(run, cut, row)
    if (left === 'gone') await this.goOnAfterError(run, run.workspaceId as string, null)
    else if (left === 'open') this.orca.log(`#${run.number}: whether the terminal of its agent that stopped with an error is closed is not known — no second agent; the next round tries again`)
    await this.save(run)
    return true
  }

  /** The ticket of the agent Orca starts in a task's new workspace after its setup: by the project and the workspace's
   *  name, and its path once known. Kept while the setup may run. */
  private expectCreated(run: Run, name: string): () => void {
    // Orca's CLI got the model and effort itself (task #144, Windows): a ticket would put them twice into the command.
    if (run.byCli === true) return () => undefined
    const place: LaunchPlace = { projectId: run.projectId, name, workspaceId: run.workspaceId, path: run.path }
    const now = this.options.now()
    const left = (run.createdAt ?? run.requestedAt ?? now) + LIMITS.setupMs - now
    return this.launches.expect(launchKey(run), choiceOfRun(run), place, Math.max(left, 60_000))
  }

  /** «Claude · Opus 5.5 · high» of a task this computer runs (the queue's «В работе»); undefined for another. */
  async launchOf(projectId: string, number: number): Promise<LaunchView | undefined> {
    const run = await this.get(projectId, number)
    return run && run.state !== 'merged' ? launchViewOf(run) : undefined
  }

  /** When the agent of a task this computer runs stopped with an error the plugin goes on from (task #142: the queue's
   *  «В работе» warns of it); undefined when it did not, or for another computer's task. */
  async failedOf(projectId: string, number: number): Promise<number | undefined> {
    const run = await this.get(projectId, number)
    return run && run.state === 'launched' && run.stall?.kind === 'error' ? run.stall.at : undefined
  }

  /** When and why the plugin went on by itself with the agent of a task this computer runs over its background command
   *  (task #159: the queue's «В работе» says so); undefined when it did not, or for another computer's task. */
  async wentOnOf(projectId: string, number: number): Promise<CommandWentOn | undefined> {
    const run = await this.get(projectId, number)
    return (run ? wentOnOf(run) : null) ?? undefined
  }

  private wait(ms: number): Promise<void> {
    return (this.options.wait ?? ((t: number) => new Promise<void>((r) => setTimeout(r, t))))(ms)
  }

  /** The branch of a workspace the plugin is creating now (hook workspace.create.before), or undefined. */
  branchFor(projectId: string, name: string): string | undefined {
    return this.creating.get(`${projectId}\n${name}`)
  }

  /** The id of this computer in the claims, made once and kept in the plugin's storage. */
  async machine(): Promise<string> {
    const kept = await this.orca.storage.get(MACHINE_KEY)
    if (typeof kept === 'string' && /^plugin:[a-z0-9]{8}$/.test(kept)) return kept
    const id = `plugin:${Array.from({ length: 8 }, () => '0123456789abcdefghijklmnopqrstuvwxyz'[Math.floor(Math.random() * 36)]).join('')}`
    await this.orca.storage.set(MACHINE_KEY, id)
    return id
  }

  async all(): Promise<Run[]> {
    const out: Run[] = []
    for (const key of await this.orca.storage.keys()) {
      if (!key.startsWith('run:')) continue
      const run = (await this.orca.storage.get(key)) as Run | null
      if (run && typeof run === 'object' && typeof run.number === 'number') out.push(filled(run))
    }
    return out.sort((a, b) => a.number - b.number)
  }

  async get(projectId: string, number: number): Promise<Run | null> {
    const run = (await this.orca.storage.get(runKey(projectId, number))) as Run | null
    return run && typeof run === 'object' ? filled(run) : null
  }

  private async save(run: Run, issue: GhIssue | Thread | null = null): Promise<void> {
    await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
    this.options.changed(this.viewOf(run, issue))
  }

  /** Runs `fn` on one task, after every other change of it. */
  private locked<T>(projectId: string, number: number, fn: () => Promise<T>): Promise<T> {
    const key = runKey(projectId, number)
    const before = this.locks.get(key) ?? Promise.resolve()
    const next = before.then(fn, fn)
    const settled = next.then(
      () => undefined,
      () => undefined
    )
    this.locks.set(key, settled)
    void settled.then(() => {
      if (this.locks.get(key) === settled) this.locks.delete(key)
    })
    return next
  }

  // --- a round ----------------------------------------------------------------------------------------------------

  /**
   * A round of a project after its queue was read: the tasks this computer runs go on (an agent gone is started again,
   * a task closed is forgotten), then — when the project may take new tasks (`take`, mayTakeNew) — the next one is
   * taken while fewer of its tasks are in progress than its limit. Answers whether the queue is to be read again: a task
   * was taken, or — in a project whose tasks go one at a time — another computer's claim came first. A task this
   * computer changed after the list was read (an agent's event or the panel took its lock meanwhile) is left to the
   * next round: the list says what its labels were before the change.
   *
   * Task #132: while the config of the base branch names no command of the full tests, a project with code takes only
   * its tasks agent:readiness (on every computer: the base branch is the same); an empty project takes its tasks one at
   * a time for the whole project — none while one is in progress anywhere, and only the first one of the list: a
   * computer whose claim another one won reads the queue again rather than taking the next task of the old list.
   */
  async round(project: ProjectRef, read: ProjectRead, take: (() => Promise<TakeConfig | null>) | null): Promise<boolean> {
    const byNumber = new Map(read.issues.map((i) => [i.number, i]))
    for (const run of (await this.all()).filter((r) => r.projectId === project.id)) {
      try {
        await this.locked(run.projectId, run.number, () => this.keep(run.number, project, byNumber.get(run.number) ?? null, read.at))
      } catch (error) {
        this.orca.log(`the task #${run.number} of ${project.name} was not kept going: ${reason(error)}`)
      }
    }
    const now = this.options.now()
    let list = candidates(read.issues, read.states)
    let left = abandoned(read.issues, now)
    if ((list.length === 0 && left.length === 0) || take === null) return false
    const ready = (i: GhIssue) => isReadinessTask(i.labels)
    // Task #144: after the consent to the setup here, a skip before it and `setupRunPolicy` hold nothing.
    const verdict = withConsent(await readVerdict(this.orca.storage, project.id), await readApproval(this.orca.storage, project.id))
    // «Готовность к работе ИИ» (task #125): a project with ✗ on this computer takes only its tasks agent:readiness here
    // — and the first task of an empty project, which prepares it, is held only by a ✗ of this computer (task #132).
    // A ✗ of this computer holds every other task whatever the base branch is: then origin is not asked.
    const byComputer = holding(verdict).filter((r) => r.source === 'computer')
    if (byComputer.length > 0 && !list.some(ready) && !left.some(ready)) {
      this.orca.log(`${project.name}: not ready for the work of AI on this computer (✗ ${holding(verdict).map((r) => r.text).join('; ')}) — only tasks agent:readiness are taken`)
      return false
    }
    // A task blocked in the list and back at work since — the plugin took it back in this very round (task #159) — holds
    // its place too.
    const blocked = (n: number) => byNumber.get(n)?.labels.some((l) => l.name === LABEL_BLOCKED) === true
    const back = (await this.all()).filter((r) => r.projectId === project.id && blocked(r.number) && (r.state === 'launched' || (r.goingOn ?? null) !== null)).length
    const working = back + read.issues.filter((i) => i.labels.some((l) => l.name === LABEL_ACTIVE) && !i.labels.some((l) => l.name === LABEL_BLOCKED)).length
    const config = await take()
    if (config === null) return false
    const held = holding(verdict).filter((r) => config.noTests !== 'empty' || r.source === 'computer')
    if (held.length > 0) {
      if (list.some((i) => !ready(i)) || left.some((i) => !ready(i))) {
        this.orca.log(`${project.name}: not ready for the work of AI on this computer (✗ ${held.map((r) => r.text).join('; ')}) — only tasks agent:readiness are taken`)
      }
      list = list.filter(ready)
      left = left.filter(ready)
    }
    // No command of the full tests in the config of the base branch (task #132): a project with code takes only its tasks
    // agent:readiness — one of them writes the command.
    if (config.noTests === 'code') {
      if (list.some((i) => !ready(i)) || left.some((i) => !ready(i))) {
        this.orca.log(`${project.name}: no command of the full tests in the config of origin/${config.base} — only tasks agent:readiness are taken`)
      }
      list = list.filter(ready)
      left = left.filter(ready)
    }
    if (list.length === 0 && left.length === 0) return false
    // Task #144: a project with a setup in orca.yaml of its base branch that was never prepared on this computer takes no
    // task here — agent:readiness too — until the owner approves its setup in the panel; one prepared here goes on as
    // before. orca.yaml of the base branch not read: no consent can be asked — nothing is taken either.
    if (config.setup !== undefined && config.setup !== 'none' && !(await this.isPrepared(project.id)) && (await readApproval(this.orca.storage, project.id)) === null) {
      this.orca.log(`${project.name}: the setup of orca.yaml of origin/${config.base} is not approved on this computer, where the project was never prepared — its tasks wait for «Одобрить подготовку»`)
      return false
    }
    // The first setup of the project on this computer is not over: no other task is taken here meanwhile (task #108) —
    // should it fail, that task goes back to the queue, and no other one is left with a workspace here.
    if (await this.firstSetupGoes(project.id)) {
      this.orca.log(`${project.name}: the first setup of its tasks on this computer goes on — no other task is taken meanwhile`)
      return false
    }
    // A task the kit abandoned first: it is in progress already, so the limit does not hold it.
    for (const issue of left.slice(0, 5)) {
      if (await this.kitAgentLives(project.id, issue.number)) continue
      const taken = await this.locked(project.id, issue.number, () => this.takeOne(project, issue, config, read.login, true))
      if (taken) return true
    }
    // An empty project without the command (task #132): one task at a time for the whole project — none while one is in
    // progress or waits for its owner, on any computer; only the first one of the list; a claim lost to another
    // computer reads the queue again (the next round sees the task in progress there).
    if (config.noTests === 'empty') {
      const busy = read.issues.some((i) => i.labels.some((l) => l.name === LABEL_ACTIVE || l.name === LABEL_BLOCKED))
      if (busy || list.length === 0) return false
      const first = list[0]
      const taken = await this.locked(project.id, first.number, () => this.takeOne(project, first, config, read.login))
      if (!taken) this.orca.log(`${project.name}: its tasks go one at a time until the base branch has the command of the full tests — the queue is read again`)
      return true
    }
    if (config.maxInProgress !== null && working >= config.maxInProgress) return false
    for (const issue of list.slice(0, 5)) {
      const taken = await this.locked(project.id, issue.number, () => this.takeOne(project, issue, config, read.login))
      if (taken) return true
    }
    return false
  }

  /** Whether an agent of a task lives in an Orca workspace of it on this computer (its branch, or named after it):
   *  one whose turn is not over. A list Orca does not give counts as one that lives. */
  private async kitAgentLives(projectId: string, number: number): Promise<boolean> {
    try {
      const { workspaces } = await this.orca.host.call('workspace.list', {})
      const named = new RegExp(`[\\/]agent-issue-${number}(-[0-9]+)?$`)
      const mine = workspaces.filter(
        (w) => w.kind === 'worktree' && (w.projectId ?? null) === projectId && (w.branch === branchOf(number) || named.test(w.path))
      )
      for (const w of mine) {
        const { agents } = await this.orca.host.call('agents.list', { workspaceId: w.id })
        if (agents.some((a) => a.state !== 'done')) return true
      }
      return false
    } catch (error) {
      this.orca.log(`the agents of #${number} were not read: ${reason(error)}`)
      return true
    }
  }

  /** Keeps one task of this computer going, by its issue in the list of the round (null: closed, no longer in the
   *  queue), read at `readAt`. */
  private async keep(number: number, project: ProjectRef, issue: GhIssue | null, readAt: number): Promise<void> {
    const run = await this.get(project.id, number)
    if (!run) return
    // Task #163: the tab of a closing a restart cut — of the agent's terminal, also by «Остановить» —, whatever became of
    // its line and of the task.
    if (run.closingTab) await this.closeTab(run)
    // Merged by this computer: the steps after the merge go on; the run stays a day for the panel.
    if (run.state === 'merged') {
      if (!run.after) await this.delivery.close(run)
      else if (run.after.endedAt !== null && this.options.now() - run.after.endedAt > MERGED_KEPT_MS) await this.orca.storage.delete(runKey(run.projectId, run.number))
      return
    }
    // A merge under way when the issue closed (by its `Closes #N`) is finished; any other closed task is forgotten.
    if (run.state === 'merging') return this.delivery.merge(run)
    // Changed here after the list was read — back to work by its agent's event, blocked by its question, stopped —: the
    // list has its labels from before (a block taken for a new one, a question lost); the next round reads them anew.
    // A time ahead of the clock (the clock was set back) holds nothing.
    const changedAt = run.changedAt ?? 0
    if (changedAt > readAt && changedAt <= this.options.now()) {
      this.orca.log(`#${run.number} of ${project.name} changed after its list was read: the next round keeps it`)
      return
    }
    if (issue === null) {
      if (run.closingTab) return // its tab first: the record names it
      await this.orca.storage.delete(runKey(run.projectId, run.number))
      return
    }
    // Task #163: a restart cut the stop of a task whose setup Orca skipped: finished before anything else could go on.
    if (run.closing?.why === 'skipped') return this.skipLeft(run)
    const labels = new Set(issue.labels.map((l) => l.name))
    if (labels.has(LABEL_BLOCKED)) {
      // An answer from the panel not through yet goes on (a few times after a failed step: then the owner's press).
      if (run.answer && run.answer.tries < LIMITS.answerTries) return this.continueAnswer(run)
      // A task waiting for its owner whose agent works again — answered in its chat — goes back to work. Not one that
      // waits for its agent's background command (task #142): Orca's «working» of its agent is that command, its own
      // work again only comes in an event (status) — but its agent may be gone, and the command with it (task #159).
      if (run.state === 'waiting' && !run.answer) {
        if (run.question?.why === 'command') return this.lostCommand(run, issue)
        const row = await this.agentRow(run).catch(() => null)
        if (row?.state === 'working') return this.backToWork(run)
        return
      }
      if (run.state === 'launched' || run.state === 'claimed' || run.state === 'testing') {
        run.state = 'blocked'
        // Blocked by hand: a closing a restart cut (task #163) is not gone on with once the task is freed.
        if (run.closing) Object.assign(run, { closing: null, ...(run.goingOn?.spent ? {} : { goingOn: null }) })
        await this.save(run, issue)
      }
      return
    }
    // Not blocked: an answer still on its way has nothing left to answer (the owner freed the task by hand).
    if (run.answer) {
      run.answer = null
      await this.save(run, issue)
    }
    if (!labels.has(LABEL_ACTIVE)) return // back in the queue: its workspace is used again when it is taken
    if (ownership(issueThread(issue)).owner !== run.owner) return // another claim leads it now
    if (run.state === 'waiting') {
      // The plugin was taking it back to work itself (task #159) and stopped after the labels: it goes on with that.
      if (run.goingOn?.why === 'lost') await this.spend(run)
      else Object.assign(run, { state: 'launched', question: null, stall: null, ...COUNT_ANEW })
    }
    // Blocked here, yet in progress by this computer's claim and not blocked on GitHub: a round of 0.2.0–0.2.1 blocked
    // it by a list read before its agent went back to work (answered in its chat). It goes on as a launched task: its
    // agent followed, none started while it lives, no comment, no label.
    if (run.state === 'blocked') {
      Object.assign(run, { state: 'launched' as const, reason: null, missingSince: null })
      this.orca.log(`#${run.number} of ${project.name} was blocked here while in progress on GitHub: back to work`)
    }
    if (run.state === 'claimed') await this.launch(run, null)
    else if (run.state === 'launched') {
      if (await this.retest(run)) return
      await this.alive(run, issue)
    }
    else if (run.state === 'testing') await this.delivery.tick(run)
  }

  /**
   * Follows the terminals of the tasks this computer runs — their full tests, the steps after their merge — every few
   * seconds (the worker's timer): an outcome moves the task on at once (the check, the merge, the next step).
   */
  async tick(): Promise<void> {
    for (const run of await this.all()) {
      if (run.state !== 'testing' && !(run.state === 'merged' && run.after && (run.after.endedAt === null || run.after.tab === 'close'))) continue
      try {
        await this.locked(run.projectId, run.number, async () => {
          const now = await this.get(run.projectId, run.number)
          if (now) await this.delivery.tick(now)
        })
      } catch (error) {
        this.orca.log(`the task #${run.number} was not followed: ${reason(error)}`)
      }
    }
  }

  /**
   * The full tests of the hand-in already taken, once more on its commit (task #155, Closings.again; plugin/deliver.ts):
   * in the task's own workspace, while its agent does not work or ask there — no turn of it is needed, none is started.
   * False when they do not run so: the task goes on as any other, and the tests are no longer asked for — unless Orca
   * does not list the workspace now (the next round asks again).
   */
  private async retest(run: Run): Promise<boolean> {
    if (run.closings?.again !== true) return false
    const place = await this.workspaceOf(run)
    if (place === null) return false
    if (place.id === run.workspaceId) {
      const row = await this.agentRow(run)
      const busy = row !== null && (row.state === 'working' || asks(row.state, run.agentState, run))
      if (!busy && (await this.delivery.retest(run))) return true
    }
    run.closings = { ...run.closings, again: false }
    await this.save(run)
    return false
  }

  /** Claims one task (`takeover`: one the kit abandoned) and starts its agent; false when another computer claimed it
   *  first, or the task is no longer free. */
  private async takeOne(project: ProjectRef, issue: GhIssue, config: TakeConfig, login: string, takeover = false): Promise<boolean> {
    const owner = await this.machine()
    const now = this.options.now()
    const attempt = `${new Date(now).toISOString().replace(/[-:]/g, '').slice(0, 15)}Z-${Math.random().toString(16).slice(2, 10)}`
    const claim = await claimIssue(
      this.sys,
      { main: project.path, repo: config.repo, number: issue.number, owner, attempt, login, ...(takeover ? { takeover: { now } } : {}) },
      (ms) => this.wait(ms)
    )
    if (!claim.won) {
      this.orca.log(`#${issue.number} of ${project.name} not taken: ${claim.why}`)
      return false
    }
    const old = await this.get(project.id, issue.number)
    // Task #155: its tests were closed again on the same commit, and the owner only took the label off — the record goes
    // on with the new claim, and the tests of its hand-in run again.
    if (old?.state === 'blocked' && old.closings?.again === true && !spokeAfter(claim.thread, old.reason ?? '')) {
      const kept: Run = {
        ...old,
        repo: config.repo,
        main: project.path,
        base: config.base,
        title: claim.thread.title,
        url: claim.thread.url,
        owner,
        attempt,
        dataRule: config.dataRule,
        claimedAt: now,
        changedAt: now,
        state: 'launched',
        reason: null,
        missingSince: null,
        restarts: 0,
        tries: 0,
        stall: null,
        ...COUNT_ANEW
      }
      await this.save(kept, claim.thread)
      if (await this.retest(kept)) return true
    }
    const run: Run = {
      projectId: project.id,
      repo: config.repo,
      main: project.path,
      base: config.base,
      number: issue.number,
      title: claim.thread.title,
      url: claim.thread.url,
      owner,
      attempt,
      agent: config.agent,
      agentLabel: config.agentLabel,
      model: config.model,
      effort: config.effort,
      modelName: config.model === null ? null : modelLabel(config.agent, config.model, (await this.options.models?.().catch(() => ({}))) ?? {}),
      resumed: [],
      dataRule: config.dataRule,
      branch: branchOf(issue.number),
      claimedAt: now,
      pictureAt: null,
      picture: null,
      task: null,
      // The workspace of an earlier attempt of this computer is used again: one workspace per task.
      workspaceId: old?.workspaceId ?? null,
      requestedAt: null,
      createdAt: null,
      path: old?.path ?? null,
      terminalId: null,
      sessionId: old?.sessionId ?? null,
      seen: false,
      agentState: null,
      missingSince: null,
      restarts: 0,
      tries: 0,
      report: null,
      state: 'claimed',
      reason: null,
      stopped: null,
      turns: 0,
      handed: null,
      returns: 0,
      updates: 0,
      tests: null,
      closings: old?.closings ? { ...old.closings, again: false } : null,
      reviewed: null,
      merge: null,
      after: null,
      question: null,
      answer: null,
      foreign: old?.foreign ?? [],
      changedAt: now,
      // What the workspace used again went through (a setup that failed there holds every agent out of it), and the
      // agent that stood on Claude Code's first screen there.
      setup: old?.workspaceId && old.setup?.workspaceId === old.workspaceId ? old.setup : null,
      halt: null,
      firstTerminal: old?.firstTerminal ?? null,
      announced: false,
      // The agent of the first launch there may still be to tell of (task #138).
      origin: old?.workspaceId ? (old.origin ?? null) : null,
      // Task #144: the first state of the workspace used again — only one still on it is removed after the consent.
      initial: old?.workspaceId && old.initial?.workspaceId === old.workspaceId ? old.initial : null,
      closingTab: old?.closingTab ?? null,
      ...(config.noTests === 'empty' ? { prepares: true } : {})
    }
    await this.save(run, claim.thread)
    await this.launch(run, { thread: claim.thread, resumed: claim.resumed })
    return true
  }

  /** Blocks a task as the kit does: the comment (unless it is in the issue already: `told`), then agent:blocked on and
   *  agent:in-progress off. */
  private async block(run: Run, text: string, told = false): Promise<void> {
    if (!told) await ghOk(this.sys, run.main, ['issue', 'comment', String(run.number), '--repo', run.repo, '--body', text])
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--add-label', LABEL_BLOCKED, '--remove-label', LABEL_ACTIVE])
    run.state = 'blocked'
    run.reason = text
    run.goingOn = null
    run.closing = null
    dropGoOn(run)
    run.changedAt = this.options.now()
    await this.save(run)
  }

  // --- the setup approved (task #144) ---------------------------------------------------------------------------------

  /** Whether a project was prepared on this computer (a setup of its tasks passed here, or an agent of its task ran):
   *  its tasks go on without the consent to its setup. */
  async preparedHere(projectId: string): Promise<boolean> {
    return this.isPrepared(projectId)
  }

  /** The workspace of the project's main checkout in Orca, or undefined. */
  private async mainWorkspace(run: Pick<Run, 'projectId' | 'main'>): Promise<{ id: string } | undefined> {
    const { workspaces } = await this.orca.host.call('workspace.list', {})
    const norm = (p: string) => {
      const n = p.replace(/\\/g, '/').replace(/\/+$/, '')
      return this.sys.platform === 'win32' ? n.toLowerCase() : n
    }
    return workspaces.find((w) => (w.projectId ?? null) === run.projectId && norm(w.path) === norm(run.main))
  }

  /**
   * A line of Orca's CLI in a new terminal of the project's main checkout (task #144), as the steps after the merge run
   * `orca worktree rm` (plugin/deliver.ts): opened with its line — the mark of its start, the command, the mark of its
   * exit code (plugin/check.ts) — in the shell of that project's terminals. `kept` gets the terminal and its mark before
   * anything waits for it. Never a person's text in the line: only the plugin's own words, paths and ids.
   */
  private async startInMain(run: Run, command: (shell: Shell) => string, kept?: (line: CliLine) => Promise<void>): Promise<CliLine> {
    const main = await this.mainWorkspace(run)
    if (!main) throw new TakeError('основная копия проекта не открыта в Orca')
    const shell = await this.shells.of(run.projectId, main.id)
    const marker = newMarker()
    const terminalId = await this.terminals.create(main.id, cliTitle(run), startLine(markedLine(command(shell), null, run.main, shell, marker), shell, marker))
    const line = { terminalId, marker, at: this.options.now(), workspaceId: main.id }
    await kept?.(line)
    return line
  }

  /** What Orca says of the terminal of a line of its CLI now (`look` of plugin/check.ts). */
  private lookAtLine(run: Run, line: CliLine): Promise<Look> {
    const list = async () => this.terminals.list(line.workspaceId ?? (await this.mainWorkspace(run))?.id ?? null)
    return look(this.terminals, line.terminalId, list, (lines) => outcomeOf(lines, line.marker) !== null)
  }

  /** The same for a line of an earlier round: `closed` only when looks say so for CHECK_LIMITS.goneMs — Orca just started
   *  may not list every terminal yet, and a line still running must not get a second one beside it (task #157). */
  private async lineNow(run: Run, line: CliLine): Promise<Look> {
    for (let gone = 0; ; gone++) {
      const read = await this.lookAtLine(run, line)
      if (read.state !== 'closed' || gone * CLI_LIMITS.pollMs >= CHECK_LIMITS.goneMs) return read
      await this.wait(CLI_LIMITS.pollMs)
    }
  }

  /**
   * Reads the terminal of a line of Orca's CLI until the mark of its exit code — or `done` says it need not wait more (the
   * workspace it makes is there). A line that passed has its terminal closed (task #124: the terminals of the main
   * checkout do not pile up); one that failed keeps it open — its output is the owner's to read —; one that did not begin
   * in time is closed, and the shell of the project is told anew next time. `gone` — the terminal was closed (task #155) or
   * ended by itself (task #157): told by looks that go on for CHECK_LIMITS.goneMs.
   */
  private async follow(run: Run, line: CliLine, done?: () => Promise<boolean>): Promise<CliOutcome | 'done'> {
    let began = false
    let gone = 0
    for (let i = 0; i < CLI_LIMITS.polls; i++) {
      const read = await this.lookAtLine(run, line)
      if (read.state === 'closed' && gone++ * CLI_LIMITS.pollMs >= CHECK_LIMITS.goneMs) return 'gone'
      if (read.state === 'open') gone = 0
      const outcome = read.state === 'open' ? outcomeOf(read.lines, line.marker) : null
      if (outcome === 'passed') {
        await this.terminals.close(line.terminalId).catch((error: unknown) => this.orca.log(`#${run.number}: the terminal of Orca's CLI was not closed: ${reason(error)}`))
        return 'passed'
      }
      if (outcome === 'failed') return 'failed'
      if (!began && read.state === 'open') {
        if (startedIn(read.lines, line.marker) || read.truncated) began = true
        else if (this.options.now() - line.at > CLI_LIMITS.startMs) {
          await this.terminals.close(line.terminalId).catch(() => undefined)
          this.shells.forget(run.projectId)
          return 'not-started'
        }
      }
      if (done && (await done())) return 'done'
      if (this.options.now() - line.at > CLI_LIMITS.runMs) return 'too-long'
      await this.wait(CLI_LIMITS.pollMs)
    }
    return 'too-long'
  }

  /**
   * The task's workspace made by Orca's CLI with its setup run explicitly (task #144, the setup approved here):
   * `orca worktree create … --setup run --agent …` in a terminal of the main checkout (createCommand of
   * plugin/consent.ts). Its prompt is only promptOf — the plugin's words and the path of the task file. The workspace is
   * found as Orca lists it (its name, its branch): the line is waited for only until it is there, or until the line ended
   * — Orca may still start the agent after the setup —, and a line still running after a restart is followed, never run
   * twice. On Windows the model and effort go into the CLI's own options (Orca's wrapper of the setup there takes no flag
   * of the hook); elsewhere the hook agent.launch.before puts them into the agent's command, as for `workspace.create`.
   */
  private async createByOrca(run: Run, name: string, prompt: string): Promise<{ id: string; path: string; name: string }> {
    const win = this.sys.platform === 'win32'
    const input = { projectId: run.projectId, name, base: run.base, agent: run.agent, prompt, model: win ? (run.model ?? null) : null, effort: win ? (run.effort ?? null) : null }
    let line = run.creating ?? null
    if (line !== null) {
      // A line of an earlier round (a restart in between): followed while its terminal is there and it has not ended.
      const read = await this.lineNow(run, line)
      if (read.state === 'closed' || (read.state === 'open' && outcomeOf(read.lines, line.marker) !== null)) line = null
    }
    if (line === null) {
      line = await this.startInMain(run, (shell) => createCommand(input, shell), async (started) => {
        Object.assign(run, { creating: started, byCli: win && (input.model !== null || input.effort !== null) })
        await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
      })
    }
    const outcome = await this.follow(run, line, async () => (await this.workspaceOf(run)) !== null)
    const made = await this.workspaceOf(run)
    if (outcome !== 'done' && outcome !== 'passed') this.orca.log(`#${run.number}: the line of Orca's CLI that makes its workspace: ${outcome}`)
    // Ended: nothing to close later. A line still running (too long) stays the task's: the next launch follows it, and
    // never runs a second one beside it.
    if (outcome === 'passed' || outcome === 'not-started' || outcome === 'gone') run.creating = null
    if (made) return made
    if (outcome !== 'too-long') run.creating = null
    throw new TakeError(
      outcome === 'failed'
        ? `команда Orca «worktree create» не прошла — её терминал «#${run.number} · Agent Queue» открыт в основной копии проекта`
        : outcome === 'not-started'
          ? 'команда Orca «worktree create» не началась в терминале основной копии проекта'
          : `Orca не создала рабочее место за ${Math.round(CLI_LIMITS.runMs / 60_000)} мин`
    )
  }

  /** The terminal of Orca's CLI that made the task's workspace, once its line ended: closed when it passed (task #124),
   *  left to the owner when it failed. */
  private async createdLine(run: Run): Promise<void> {
    const line = run.creating ?? null
    if (line === null) return
    const read = await this.lineNow(run, line)
    const outcome = read.state === 'closed' ? 'gone' : read.state === 'open' ? outcomeOf(read.lines, line.marker) : null
    if (outcome === null) return
    if (outcome === 'passed') await this.terminals.close(line.terminalId).catch((error: unknown) => this.orca.log(`#${run.number}: the terminal of Orca's CLI was not closed: ${reason(error)}`))
    else if (outcome === 'failed') this.orca.log(`#${run.number}: the line of Orca's CLI that made its workspace failed — its terminal stays open in the main checkout`)
    run.creating = null
  }

  /** The first state of a workspace the plugin made (task #144): the commit its HEAD is on; null when git does not
   *  answer. */
  private async initialOf(place: { id: string; path: string }): Promise<Run['initial']> {
    const head = await this.sys.run('git', ['rev-parse', 'HEAD'], { cwd: place.path, timeoutMs: 30_000 }).catch(() => null)
    const sha = head !== null && head.code === 0 ? head.stdout.trim() : ''
    return /^[0-9a-f]{40}$/.test(sha) ? { workspaceId: place.id, sha } : null
  }

  /**
   * Removes the workspace of a task Orca did not prepare (task #144), once the setup is approved — only an empty one:
   * no agent in it (one that went on without the setup is never removed under it), no change in its files and HEAD on the
   * commit it was made on (placeState of plugin/consent.ts). Orca removes it (`orca worktree rm`, no hooks, never
   * `--force`); its local branch goes only by `git branch -d` — a branch left is used again by the new workspace. Answers
   * null when the workspace is gone, or why it stays.
   */
  private async clearPlace(run: Run, place: { id: string; path: string } | null): Promise<KeptWhy | null> {
    if (place !== null) {
      const listed = await this.orca.host.call('agents.list', { workspaceId: place.id }).catch(() => null)
      if (listed === null) return 'failed'
      if (listed.agents.length > 0) return 'live'
      const initial = run.initial && run.initial.workspaceId === place.id ? run.initial.sha : null
      const state = await placeState(this.sys, place.path, initial)
      if (state !== 'empty') return state
      let outcome: CliOutcome | 'done'
      try {
        outcome = await this.follow(run, await this.startInMain(run, (shell) => removeCommand(place.path, shell)))
      } catch (error) {
        this.orca.log(`#${run.number}: the empty workspace was not removed: ${reason(error)}`)
        return 'failed'
      }
      if (outcome !== 'passed' || (await this.workspaceOf(run)) !== null) {
        this.orca.log(`#${run.number}: Orca did not remove its empty workspace (${outcome})`)
        return 'failed'
      }
    }
    const deleted = await this.sys.run('git', ['branch', '-d', run.branch], { cwd: run.main, timeoutMs: 30_000 })
    if (deleted.code !== 0) this.orca.log(`#${run.number}: its local branch ${run.branch} stays (git branch -d: ${lastLine(deleted.stderr) || `exit ${deleted.code}`}) — the new workspace uses it`)
    Object.assign(run, {
      workspaceId: null,
      path: null,
      terminalId: null,
      sessionId: null,
      setup: null,
      origin: null,
      initial: null,
      firstTerminal: null,
      seen: false,
      requestedAt: null,
      createdAt: null,
      creating: null,
      byCli: false,
      foreign: []
    })
    return null
  }

  /**
   * The setup of a project approved in the panel (task #144, the worker's `queue.approveSetup`): each task of it this
   * computer stopped because Orca skipped the setup before the consent goes on — its empty workspace removed (clearPlace),
   * the issue told, agent:blocked taken off: the next round takes the task again, and Orca's CLI makes its new workspace
   * with the setup. A workspace that stays — changes or commits in it, its first state not known, an agent in it, Orca's
   * removal that did not pass — keeps the task stopped, the reason on its screen (and in the issue, once). A skip after
   * the consent is not gone on from: the settings of the project in Orca are the cause.
   */
  async approved(projectId: string): Promise<Pick<ApproveAnswer, 'continued' | 'kept'>> {
    const continued: number[] = []
    const kept: ApproveAnswer['kept'] = []
    const stopped = (r: Run | null): r is Run => r !== null && r.projectId === projectId && r.state === 'blocked' && r.halt?.kind === 'skipped' && r.halt.approved !== true
    for (const found of (await this.all()).filter(stopped)) {
      try {
        await this.locked(found.projectId, found.number, async () => {
          const run = await this.get(found.projectId, found.number)
          if (!stopped(run)) return
          const why = await this.goOnApproved(run)
          if (why === null) continued.push(run.number)
          else kept.push({ number: run.number, why })
        })
      } catch (error) {
        this.orca.log(`#${found.number} did not go on after the setup was approved: ${reason(error)}`)
        kept.push({ number: found.number, why: 'failed' })
      }
    }
    if (continued.length > 0) this.options.asked?.()
    return { continued, kept }
  }

  /** One task stopped by a skip before the consent goes on (approved): null — its workspace removed and the task back in
   *  the queue; otherwise why its workspace stays. */
  private async goOnApproved(run: Run): Promise<KeptWhy | null> {
    const halt = run.halt as Extract<RunHalt, { kind: 'skipped' }>
    let why: KeptWhy | null
    try {
      why = await this.clearPlace(run, await this.workspaceOf(run))
    } catch (error) {
      this.orca.log(`#${run.number}: its workspace was not looked at: ${reason(error)}`)
      why = 'failed'
    }
    const now = this.options.now()
    if (why !== null) {
      const told = halt.kept === why
      Object.assign(run, { halt: { ...halt, kept: why }, reason: keptPlaceText(run, halt.workspace, why), changedAt: now })
      await this.save(run)
      if (!told) {
        await ghOk(this.sys, run.main, ['issue', 'comment', String(run.number), '--repo', run.repo, '--body', keptPlaceText(run, halt.workspace, why)]).catch((error) =>
          this.orca.log(`the comment of #${run.number} on its workspace kept was not posted: ${reason(error)}`)
        )
      }
      return why
    }
    // Saved first, the halt kept until the label is off: a press again finds no workspace and only takes the label off.
    run.changedAt = now
    await this.save(run)
    await ghOk(this.sys, run.main, ['issue', 'comment', String(run.number), '--repo', run.repo, '--body', removedPlaceText(run, halt.workspace)])
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--remove-label', LABEL_BLOCKED])
    Object.assign(run, { halt: null, reason: null, changedAt: this.options.now() })
    await this.save(run)
    this.orca.log(`#${run.number}: the setup approved — its empty workspace removed, the task back in the queue`)
    return null
  }

  /** The workspace of a task in Orca: the one the run names, or one of the project on its branch or named after it. */
  private async workspaceOf(run: Run): Promise<{ id: string; path: string; name: string } | null> {
    const { workspaces } = await this.orca.host.call('workspace.list', {})
    const own = workspaces.filter((w) => w.kind === 'worktree' && (w.projectId ?? null) === run.projectId)
    const found =
      (run.workspaceId ? own.find((w) => w.id === run.workspaceId) : undefined) ??
      own.find((w) => w.branch === run.branch) ??
      own.find((w) => new RegExp(`[\\\\/]agent-issue-${run.number}(-[0-9]+)?$`).test(w.path))
    return found ? { id: found.id, path: found.path, name: found.name } : null
  }

  /**
   * Starts the agent of a claimed task: the points and the picture checked, the assignment written, the workspace made
   * by Orca with the agent (or the task's own workspace used again). `fresh` — right after the claim; null — a run that
   * a restart left claimed, or a task launched anew for an answer (`answer`: its prompt names it too).
   */
  private async launch(run: Run, fresh: { thread: Thread; resumed: boolean } | null, answer: string | null = null): Promise<void> {
    const thread = fresh?.thread ?? (await readIssue(this.sys, run.main, run.repo, run.number))
    const reading = readThread(
      thread.body,
      thread.comments.map((c) => ({ author: c.author, body: c.body, createdAt: c.createdAt })),
      thread.author
    )
    if (reading.doubts.length > 0) return this.block(run, doubtsText(reading.doubts))
    if (reading.section === null || reading.points.length === 0) return this.block(run, NO_POINTS)
    const now = this.options.now()
    if (reading.picture !== null) {
      const check = await checkPicture(this.options.fetch, reading.picture, now)
      if (check.ok === false) return this.block(run, pictureText(check.why))
      if (check.ok === 'unknown') return this.retry(run, `картину не проверить: ${check.why}`)
    }
    run.picture = reading.picture?.link ?? null
    run.pictureAt = reading.picture === null ? null : reading.pictureAt === null ? time(thread.createdAt) : time(reading.pictureAt)
    // A run a restart left claimed asked Orca for its workspace already: Orca starts the agent there after the setup.
    if (run.requestedAt !== null) {
      const made = await this.workspaceOf(run)
      if (made) {
        Object.assign(run, { workspaceId: made.id, path: made.path, createdAt: run.createdAt ?? now, state: 'launched' as const })
        if (run.creating && run.initial == null) run.initial = await this.initialOf(made)
        if (!run.seen && !this.launches.used(launchKey(run))) this.expectCreated(run, `agent-issue-${run.number}`)
        return this.save(run, thread)
      }
    }
    // Task #144: the setup of the project approved on this computer — Orca's CLI makes the workspace with the setup run.
    const approval = await readApproval(this.orca.storage, run.projectId)
    const resumed = fresh?.resumed ?? (await onOrigin(this.sys, run.main, run.branch))
    let existing = await this.workspaceOf(run)
    // A workspace Orca did not prepare before the consent (task #144): removed now when it is empty, and a new one made
    // with the setup; one that stays keeps the task stopped, with why.
    let kept: KeptWhy | null = null
    const skippedBefore = existing !== null && run.setup?.state === 'skipped' && run.setup.workspaceId === existing.id && !(run.halt?.kind === 'skipped' && run.halt.approved === true)
    if (skippedBefore && approval !== null) {
      try {
        kept = await this.clearPlace(run, existing)
      } catch (error) {
        this.orca.log(`#${run.number}: its workspace was not looked at: ${reason(error)}`)
        kept = 'failed'
      }
      if (kept === null) existing = null
    }
    if (existing === null && run.sessionId !== null) {
      // Its workspace is gone. Orca ends the terminals of a workspace it removes, but not one whose tab a person moved out
      // before (task #164): that agent, its folder gone, is closed before another one starts in the new workspace.
      const left = await this.closeAgent(run, [], run.sessionId)
      if (!left.ok) return this.retry(run, left.why)
      leaveBehind(run, left.terminals)
      run.sessionId = null
    }
    // A workspace of the task this computer did not make (the worktree of the kit's agent): its work is kept as it is.
    const adopted = existing !== null && existing.id !== run.workspaceId
    const common = await this.sys.run('git', ['rev-parse', '--path-format=absolute', '--git-common-dir'], { cwd: run.main, timeoutMs: 30_000 })
    if (common.code !== 0) throw new TakeError(`git rev-parse --git-common-dir: ${lastLine(common.stderr) || `exit ${common.code}`}`)
    const file = join(common.stdout.trim(), 'agent-queue', `issue-${run.number}`, 'task.md')
    const author = thread.author
    await this.sys.writeText(
      file,
      assignment({
        number: run.number,
        title: thread.title,
        url: thread.url,
        repo: run.repo,
        base: run.base,
        branch: run.branch,
        resumed,
        adopted,
        body: thread.body,
        comments: thread.comments.filter((c) => c.author === author && !/^\s*🤖/u.test(c.body)).map((c) => ({ body: c.body, createdAt: c.createdAt })),
        section: reading.section,
        points: reading.points,
        picture: reading.picture,
        dataRule: run.dataRule ?? '',
        prepares: run.prepares === true
      })
    )
    run.task = file
    const prompt = promptOf(run.number, file) + (answer === null ? '' : answerPrompt(answer))
    const name = `agent-issue-${run.number}`
    /** Why no agent may start in the task's workspace (task #108): the block it gets instead. */
    let held: string | null = null
    try {
      if (existing) {
        // The agent of the first launch is told of only in the workspace it was launched in (task #138).
        if (run.workspaceId !== existing.id) run.origin = null
        run.workspaceId = existing.id
        run.path = existing.path
        if (run.setup && run.setup.workspaceId !== existing.id) run.setup = null
        const failed = run.setup?.state === 'failed' ? (run.setup.code ?? 1) : null
        if (run.setup?.state === 'skipped') {
          // A workspace Orca did not prepare (task #138): never an agent there either — the same block again, until the
          // owner removes the workspace and Orca makes and prepares a new one; or, once the setup is approved here (task
          // #144), until it is empty and the plugin removes it.
          const approved = run.halt?.kind === 'skipped' && run.halt.approved === true
          const halt: RunHalt = { kind: 'skipped', workspace: workspaceDir(run), closed: run.setup.closed !== false, ...(approved ? { approved: true } : {}), ...(kept !== null ? { kept } : {}) }
          Object.assign(run, { createdAt: run.createdAt ?? now, halt })
          held = kept !== null ? keptPlaceText(run, halt.workspace, kept) : setupSkippedText(run, halt.workspace, halt.closed, approved)
        } else if (failed !== null) {
          // A workspace whose setup failed: never an agent there (task #108) — `agent.launch` runs no setup. The task
          // is blocked again with the same reason, until the owner removes the workspace and Orca prepares a new one.
          Object.assign(run, { createdAt: run.createdAt ?? now, halt: { kind: 'setup', code: failed } })
          held = setupFailedText(run, failed)
        } else {
          // The task's own workspace, used again (the task was blocked and freed): an agent of the task still running
          // there goes on; otherwise a new one starts with the assignment written anew. In a workspace this computer
          // did not make, every agent there is another's (the kit's): set aside, never taken for the task's.
          const agents = await this.agentsIn(run, existing.id)
          if (adopted) run.foreign = agents.map((a) => a.terminalId).filter((t): t is string => typeof t === 'string')
          let there = adopted ? undefined : agents.find((a) => a.agent === run.agent && (run.sessionId === null || a.sessionId === run.sessionId))
          if (!there && !adopted) {
            // Its tab may be in another workspace (task #164): the same agent goes on there; not told — no agent starts.
            try {
              there = (await this.moved(run)) ?? undefined
            } catch (error) {
              return this.retry(run, `Orca: ${reason(error)}`)
            }
          }
          const first = there || adopted || !run.firstTerminal ? null : await this.lines(run.firstTerminal)
          if (there) Object.assign(run, { terminalId: there.terminalId, sessionId: there.sessionId ?? run.sessionId, seen: true })
          else if (first !== null) {
            // The agent that stood on Claude Code's first screen is still in its terminal (task #108): the same agent
            // goes on there once the owner passed the screen, never a second one; still on it — blocked again.
            Object.assign(run, { terminalId: run.firstTerminal, seen: false })
            if (run.agent === 'claude' && firstScreen(first)) {
              Object.assign(run, { createdAt: run.createdAt ?? now, halt: { kind: 'first-screen' } })
              held = firstScreenText(run)
            }
          } else {
            if (adopted) run.sessionId = null
            run.terminalId = await this.launchAgent(run, existing.id, prompt)
            run.seen = true
          }
        }
      } else if (approval !== null) {
        // Task #144: Orca's CLI makes the workspace with the setup run explicitly, and starts the agent there. Its prompt
        // is the plugin's own (promptOf): an answer of the owner is in the task file, among the comments of the issue.
        if (run.requestedAt === null) run.requestedAt = now
        Object.assign(run, { byCli: false, initial: null })
        await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
        this.creating.set(`${run.projectId}\n${name}`, run.branch)
        const win = this.sys.platform === 'win32'
        const drop = win ? () => undefined : this.expectCreated(run, name)
        try {
          const made = await this.createByOrca(run, name, promptOf(run.number, file))
          // The agent's terminal is not known from the CLI here: the one agent of the workspace once it appears, or the
          // terminal where Orca's wrapper waits for the setup (unseen). Task #138 tells whether Orca ran the setup.
          Object.assign(run, { workspaceId: made.id, path: made.path, terminalId: null, seen: false, setup: null, firstTerminal: null, origin: ANY_ORIGIN, resumed: [] })
          run.initial = await this.initialOf(made)
        } catch (error) {
          drop()
          throw error
        } finally {
          this.creating.delete(`${run.projectId}\n${name}`)
        }
      } else {
        run.requestedAt = now
        await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
        this.creating.set(`${run.projectId}\n${name}`, run.branch)
        const drop = this.expectCreated(run, name)
        try {
          const made = await this.orca.host.call('workspace.create', {
            projectId: run.projectId,
            name,
            baseBranch: `origin/${run.base}`,
            agent: run.agent,
            prompt
          })
          // Orca answers once the terminals of the setup and of the agent started, not once the agent did (task #108):
          // `terminalId` is the agent's terminal, which waits there for the setup when the project asks Orca so. The
          // agent is seen once its hooks report (agents.list, its events); its terminal tells how the setup goes.
          run.workspaceId = made.workspaceId
          run.terminalId = made.terminalId ?? null
          // Task #138: whether Orca ran the setup before this agent is told once it appeared (skipped).
          Object.assign(run, { seen: false, setup: null, firstTerminal: null, origin: run.terminalId })
          run.resumed = []
          // Task #144: the first state of the workspace — only one still on it may be removed after the consent.
          const path = (await this.workspaceOf(run).catch(() => null))?.path ?? null
          run.initial = path === null ? null : await this.initialOf({ id: made.workspaceId, path })
        } catch (error) {
          drop()
          throw error
        } finally {
          this.creating.delete(`${run.projectId}\n${name}`)
        }
      }
    } catch (error) {
      const made = await this.workspaceOf(run).catch(() => null)
      if (made) Object.assign(run, { workspaceId: made.id, path: made.path })
      if ((error as { retryable?: boolean }).retryable === true && !made) return this.retry(run, `Orca: ${code(error)}: ${reason(error)}`)
      return this.block(
        run,
        `🤖 Рабочее место задачи не создано или агент ${run.agentLabel} в нём не запустился (${code(error)}: ${reason(error)}): задачу не веду. Проверьте подготовку проекта (скрипт setup в \`orca.yaml\`) и снимите метку \`agent:blocked\`.`
      )
    }
    if (held !== null) return this.block(run, held)
    // The workspace as Orca lists it (its id there is the one its other calls take), then its name «#N <title>».
    const made = await this.workspaceOf(run).catch(() => null)
    if (made) Object.assign(run, { workspaceId: made.id, path: made.path })
    // An agent Orca starts after the setup: its ticket knows the workspace's path now.
    if (!run.seen && this.launches.waiting(launchKey(run))) this.expectCreated(run, name)
    try {
      await this.orca.host.call('workspace.rename', { workspaceId: run.workspaceId as string, name: `#${run.number} ${thread.title}` })
    } catch (error) {
      this.orca.log(`the workspace of #${run.number} was not renamed: ${reason(error)}`)
    }
    run.createdAt = now
    run.state = 'launched'
    run.tries = 0
    await this.save(run, thread)
    // «Запустил агента задачи» once the agent really started (task #108): Orca's `agent.launch` answered, or — the
    // agent Orca starts in a new workspace after its setup — it is among the agents of its workspace or its terminal
    // says the setup passed; until then the claim is all the issue says.
    if (run.seen) return this.announce(run)
    return this.look(run, thread)
  }

  /** Posts «🤖 Запустил агента задачи» of this attempt, once. */
  private async announce(run: Run): Promise<void> {
    if (run.announced === true) return
    run.announced = true
    await this.save(run)
    await ghOk(this.sys, run.main, [
      'issue', 'comment', String(run.number), '--repo', run.repo, '--body',
      `🤖 Запустил агента задачи ${run.agentLabel} (${run.owner}): рабочее место «#${run.number} ${run.title}», ветка \`${run.branch}\`, попытка ${run.attempt}. Подготовку рабочего места делает Orca (скрипт setup), агент начинает после неё.`
    ]).catch((error) => this.orca.log(`the launch comment of #${run.number} was not posted: ${reason(error)}`))
  }

  /** A launched task whose agent was not seen yet, right after its workspace was made: its agent among the agents of
   *  the workspace, or what its terminal says (unseen). */
  private async look(run: Run, issue: GhIssue | Thread | null): Promise<void> {
    const agents = run.workspaceId ? await this.agentsIn(run, run.workspaceId).catch(() => null) : null
    if (agents && (await this.skipped(run, agents))) return
    const row = agents ? pick(agents, run) : null
    if (row) {
      // Seen: the rounds take its session and state, as of an agent seen later.
      Object.assign(run, { terminalId: row.terminalId ?? run.terminalId, seen: true, missingSince: null })
      await this.started(run)
      return this.save(run, issue)
    }
    if (await this.unseen(run)) return
    await this.save(run, issue)
  }

  /** The task's agent is seen for the first time: Orca's setup passed (when it ran one), the project is prepared on this
   *  computer, and the issue says the agent started. */
  private async started(run: Run): Promise<void> {
    if (run.setup?.state === 'running') Object.assign(run.setup, { state: 'passed', code: 0, at: this.options.now() })
    if (!unprepared(run)) await this.markPrepared(run.projectId)
    if (run.terminalId) {
      const lines = await this.lines(run.terminalId)
      if (lines !== null && setupOf(lines)?.state === 'passed') await this.setupEvent(run, 'passed')
    }
    run.firstTerminal = null
    await this.announce(run)
  }

  /**
   * The task's agent is not among the agents of its workspace: what its terminal shows says why (task #108). Claude Code
   * on its first screen — an agent that never reported yet — blocks the task (no second agent); the setup Orca runs
   * before the agent goes on — it is waited for, the agent left alone —, failed or ran out of Orca's wait — no agent is
   * started, the task is blocked (or given back, on a computer the project was never prepared on) —, or passed — the
   * issue says the agent started. Answers true when the task was stopped here.
   */
  private async unseen(run: Run): Promise<boolean> {
    const fresh = run.agentState === null
    if (!fresh && run.seen && run.setup?.state !== 'running') return false
    const terminal = run.terminalId ?? (!run.seen && run.workspaceId ? await this.startTerminal(run) : null)
    if (terminal === null) return false
    const lines = await this.lines(terminal)
    if (lines === null) return false
    run.terminalId = terminal
    const seen = setupOf(lines)
    const now = this.options.now()
    const since = run.setup?.since ?? run.createdAt ?? now
    const workspaceId = run.workspaceId as string
    if (fresh && run.agent === 'claude' && firstScreen(lines)) {
      // Claude Code runs: the setup before it passed.
      if (seen !== null || run.setup) run.setup = { workspaceId, state: 'passed', code: 0, since, at: run.setup?.at ?? now }
      if (run.setup?.state !== 'failed') await this.markPrepared(run.projectId)
      if (seen?.state === 'passed') await this.setupEvent(run, 'passed')
      Object.assign(run, { halt: { kind: 'first-screen' }, firstTerminal: terminal, missingSince: null })
      this.orca.log(`#${run.number}: Claude Code waits on its first screen in the agent's terminal — the task is blocked, no agent started`)
      await this.block(run, firstScreenText(run))
      return true
    }
    if (seen === null) {
      // No word of a setup Orca waits for, a while after the workspace was made (Orca types its wrapper as soon as the
      // shell is ready): a project whose agent Orca starts beside the setup. Its agent is followed as before task #108 —
      // one Orca started with the workspace, started again once missing for a while.
      if (!run.seen && run.setup === null && run.createdAt !== null && now - run.createdAt >= LIMITS.missingMs) {
        run.seen = true
        await this.announce(run)
      }
      return false
    }
    if (seen.state === 'failed') {
      await this.setupFailed(run, seen.code, since)
      return true
    }
    if (seen.state === 'running') {
      // The agent waits for its setup: never missing meanwhile, however long the setup goes (Orca's wait, 7200 s).
      Object.assign(run, { setup: { workspaceId, state: 'running', code: null, since, at: null }, seen: false, missingSince: null })
      return false
    }
    // Passed: Orca started the agent — followed as any agent Orca started (missing for a while, started again).
    if (run.setup?.state !== 'passed') run.setup = { workspaceId, state: 'passed', code: 0, since, at: now }
    run.seen = true
    await this.markPrepared(run.projectId)
    await this.setupEvent(run, 'passed')
    await this.announce(run)
    return false
  }

  /** The last event of the setup of the project's tasks on this computer, as the check of «Готовность к работе ИИ» is
   *  told (setupSeenKey): Orca's line «Setup finished» read in the terminal of the task's agent (task #125), or the setup
   *  Orca skipped (task #138) — the newer one replaces the older. */
  private async setupEvent(run: Run, state: SetupEvent['state']): Promise<void> {
    const event: SetupEvent = { state, number: run.number, at: this.options.now() }
    await this.orca.storage
      .set(setupSeenKey(run.projectId), event as never)
      .catch((error: unknown) => this.orca.log(`the setup of #${run.number} ${state} was not kept: ${reason(error)}`))
    // Task #144: a setup that passed after a skip that came after the consent — the ✗ of that skip holds no more.
    if (state === 'passed') await skippedAfter(this.orca.storage, run.projectId, null).catch(() => undefined)
  }

  /**
   * Task #138: the agent of the task's first launch in its new workspace (`origin`) appeared at Orca — its terminal is
   * among `appeared`: the terminals of the agents Orca lists in the workspace, or of its event —, so whether Orca ran the
   * setup before it can be told. Only that agent: one the plugin took for the task's by its kind (`pick`) or by an event
   * of the same workspace (`status`) may be another, and is never closed for it. A skip is: orca.yaml of the workspace
   * has `scripts.setup` and `setupAgentStartupPolicy: wait-for-setup`, the terminal of that launch — read whole, from the
   * line where the shell ran the agent (launchSeen) — has no word of Orca on a setup (saysSetup): no wait, no «Setup
   * finished», no failure. Then the agent's terminal is closed and the task blocked (setupSkipped). A terminal that told
   * of a setup (the run knows it), «Setup finished» without the line of the wait, a history whose start is not seen — no
   * skip: the task goes on as before. Told once; a terminal Orca did not give now is read at the next look. Answers true
   * when the task was stopped.
   */
  private async skipped(run: Run, appeared: readonly { terminalId?: string | null; sessionId?: string | null }[]): Promise<boolean> {
    let origin = run.origin ?? null
    if (origin === ANY_ORIGIN) {
      // A workspace Orca's CLI made (task #144): the agent of its first launch is the one agent there once it appears.
      const there = [...new Set(appeared.map((a) => a.terminalId).filter((t): t is string => typeof t === 'string'))]
      if (there.length === 0) return false
      if (there.length > 1) {
        run.origin = null
        return false
      }
      origin = there[0]
      run.origin = origin
    }
    const agent = origin === null ? undefined : appeared.find((a) => a.terminalId === origin)
    if (origin === null || agent === undefined) return false
    if (run.setup) {
      run.origin = null
      return false
    }
    const yaml = run.path ? await this.sys.readText(`${run.path.replace(/[\\/]+$/, '')}/orca.yaml`).catch(() => null) : null
    if (yaml === null || !setupBeforeAgent(yaml)) {
      run.origin = null
      return false
    }
    const read = await this.history(origin)
    if (read === null) return false
    run.origin = null
    if (!launchSeen(read, run.agent) || saysSetup(read.lines)) return false
    await this.setupSkipped(run, origin, agent.sessionId ?? null)
    return true
  }

  /**
   * Orca skipped the setup orca.yaml asks for before the task's agent (task #138): its terminal closed (closeAgent, task
   * #163), the task blocked as by a setup that failed (never given back to the queue: the cause is a setting of this
   * computer), the skip kept for the check of «Готовность к работе ИИ». A terminal that could not be closed: the task is
   * blocked all the same, and the issue and the card say that its agent may have gone on without the setup. The skip, the
   * terminal and the session of the agent are kept before the closing: after a restart in the middle nothing at Orca would
   * tell of the skip any more, and the task would go on without the setup (skipLeft).
   */
  private async setupSkipped(run: Run, terminalId: string, sessionId: string | null): Promise<void> {
    const now = this.options.now()
    // Task #144: the setup approved here before the skip — the plugin asked Orca to run it, and Orca did not.
    const approved = (await readApproval(this.orca.storage, run.projectId)) !== null
    Object.assign(run, {
      terminalId,
      setup: { workspaceId: run.workspaceId as string, state: 'skipped', code: null, since: run.createdAt ?? now, at: now, closed: false },
      halt: { kind: 'skipped', workspace: workspaceDir(run), closed: false, ...(approved ? { approved: true } : {}) },
      missingSince: null,
      closing: { why: 'skipped', terminalId, sessionId, at: now }
    })
    this.orca.log(`#${run.number}: Orca skipped the setup orca.yaml asks for before its agent${approved ? ', though it is approved here' : ''} — the task is blocked`)
    await this.save(run)
    await this.setupEvent(run, 'skipped')
    if (approved) {
      await skippedAfter(this.orca.storage, run.projectId, { number: run.number, at: now }).catch((error: unknown) =>
        this.orca.log(`the skip of #${run.number} after the consent was not kept: ${reason(error)}`)
      )
    }
    const closed = await this.closeAgent(run, [terminalId], sessionId)
    await this.skipEnded(run, closed.ok)
    await this.block(run, this.skipText(run))
  }

  /** How closing the agent of a skipped setup ended, kept before the issue is told. */
  private async skipEnded(run: Run, closed: boolean): Promise<void> {
    Object.assign(run.setup as RunSetup, { closed })
    Object.assign(run.halt as RunHalt, { closed })
    Object.assign(run.closing as AgentClosing, { done: true })
    await this.save(run)
  }

  private skipText(run: Run): string {
    const halt = run.halt as Extract<RunHalt, { kind: 'skipped' }>
    return setupSkippedText(run, halt.workspace, halt.closed, halt.approved === true)
  }

  /**
   * A round of a task whose stop over a skipped setup was cut by a restart (task #163). Its agent's terminal closed, if it
   * is still there — and the terminal where a restarted Orca shows the same session; none there: Orca just started may list
   * them a moment later, so it is looked for CHECK_LIMITS.goneMs, within the time of one closing. An agent of the same kind
   * whose session is not known may be the one: nothing is confirmed then. The task is blocked with one comment — one already
   * in the issue since the claim is not posted again —, and no agent is started.
   */
  private async skipLeft(run: Run): Promise<void> {
    const cut = run.closing as AgentClosing
    if (!cut.done) {
      const budget = this.budget()
      let closed = await this.closeAgent(run, [cut.terminalId], cut.sessionId, budget)
      for (let waited = 0; closed.ok && !closed.found && waited < CHECK_LIMITS.goneMs; waited += CLI_LIMITS.pollMs) {
        budget.waited += CLI_LIMITS.pollMs
        await this.wait(CLI_LIMITS.pollMs)
        closed = await this.closeAgent(run, [cut.terminalId], cut.sessionId, budget)
      }
      await this.skipEnded(run, closed.ok && (closed.found || cut.sessionId !== null || !(await this.mayBeThere(run))))
    }
    const thread = await readIssue(this.sys, run.main, run.repo, run.number)
    if (thread.state !== 'OPEN' || ownership(thread).owner !== run.owner || !(thread.labels.includes(LABEL_ACTIVE) || thread.labels.includes(LABEL_BLOCKED))) {
      // Another claim leads it, or it is back in the queue: nothing to say here — the skip holds every agent out of it.
      run.closing = null
      return this.save(run, thread)
    }
    const text = this.skipText(run)
    const claimed = thread.comments.map((c) => c.body.includes(run.attempt)).lastIndexOf(true)
    return this.block(run, text, thread.comments.slice(claimed + 1).some((c) => c.author === thread.author && c.body.trim() === text))
  }

  /**
   * The setup of the task's workspace failed, or Orca's wait for it ran out (task #108): no agent is started there, ever.
   * The task is blocked as `block` blocks it — or, on a computer where the project was never prepared, given back to the
   * queue, and the project's queue switched off here (giveBack).
   */
  private async setupFailed(run: Run, code: number, since: number): Promise<void> {
    const now = this.options.now()
    Object.assign(run, {
      setup: { workspaceId: run.workspaceId as string, state: 'failed', code, since, at: now },
      halt: { kind: 'setup', code },
      missingSince: null
    })
    this.orca.log(`#${run.number}: the setup of its workspace failed (exit ${code}) — no agent started there`)
    if (!(await this.isPrepared(run.projectId))) return this.giveBack(run, code)
    return this.block(run, setupFailedText(run, code))
  }

  /**
   * The setup of a task failed on a computer where the project was never prepared (task #108): the task goes back to
   * the queue — agent:in-progress off, no agent:blocked — for another computer, the queue of the project is switched off
   * here (the card «На этом компьютере проект не подготовить»), and only the owner switches it on again.
   */
  private async giveBack(run: Run, code: number): Promise<void> {
    const now = this.options.now()
    await switchOffUnprepared(this.orca.storage, run.projectId, { number: run.number, title: run.title, code, at: now })
    const text = unpreparedText(run, code)
    await ghOk(this.sys, run.main, ['issue', 'comment', String(run.number), '--repo', run.repo, '--body', text])
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--remove-label', LABEL_ACTIVE])
    Object.assign(run, { state: 'returned' as const, reason: text, changedAt: now })
    await this.save(run)
    this.options.asked?.()
  }

  /** Whether a project was prepared on this computer: a setup of its tasks passed here, or an agent of its task ran —
   *  also one an earlier version of the plugin kept (it reported, wrote a report, or its task was handed in). */
  private async isPrepared(projectId: string): Promise<boolean> {
    if (this.prepared.has(projectId)) return true
    if ((await this.orca.storage.get(preparedKey(projectId))) === null) {
      const ran = (await this.all()).some(
        (r) => r.projectId === projectId && !unprepared(r) && (r.agentState !== null || r.report !== null || r.state === 'testing' || r.state === 'merging' || r.state === 'merged')
      )
      if (!ran) return false
      await this.orca.storage.set(preparedKey(projectId), this.options.now())
    }
    this.prepared.add(projectId)
    return true
  }

  private async markPrepared(projectId: string): Promise<void> {
    if (await this.isPrepared(projectId)) return
    await this.orca.storage.set(preparedKey(projectId), this.options.now())
    this.prepared.add(projectId)
  }

  /** Whether the first setup of a project on this computer goes on: the project was never prepared here, and the agent
   *  of a task of it was not seen yet. */
  private async firstSetupGoes(projectId: string): Promise<boolean> {
    if (await this.isPrepared(projectId)) return false
    return (await this.all()).some((r) => r.projectId === projectId && (r.state === 'claimed' || r.state === 'launched') && !r.seen)
  }

  /** The lines of a terminal (Orca gives its newest 2000 at most); null when Orca does not give them. */
  private async lines(terminalId: string): Promise<string[] | null> {
    try {
      return (await this.orca.host.call('terminal.read', { terminalId, maxLines: 2000 })).lines
    } catch (error) {
      this.orca.log(`terminal.read ${terminalId}: ${reason(error)}`)
      return null
    }
  }

  /** A terminal's newest lines (2000 at most) and whether older ones are gone (`truncated`); null when Orca does not
   *  give them. */
  private async history(terminalId: string): Promise<{ lines: string[]; truncated: boolean } | null> {
    try {
      const { lines, truncated } = await this.orca.host.call('terminal.read', { terminalId, maxLines: 2000 })
      return { lines, truncated }
    } catch (error) {
      this.orca.log(`terminal.read ${terminalId}: ${reason(error)}`)
      return null
    }
  }

  /** The terminal of the task's workspace where its agent waits for the setup (Orca's line of the wait), when the run
   *  does not know the agent's terminal (a restart lost Orca's answer); null when none. */
  private async startTerminal(run: Run): Promise<string | null> {
    const { terminals } = await this.orca.host.call('terminal.list', { workspaceId: run.workspaceId as string }).catch(() => ({ terminals: [] as { id: string; title?: string }[] }))
    for (const t of terminals) {
      if (t.title === SETUP_TITLE || (run.foreign ?? []).includes(t.id)) continue
      const lines = await this.lines(t.id)
      if (lines !== null && glued(lines).includes(ORCA_SETUP.waiting)) return t.id
    }
    return null
  }

  /** The terminal of Orca's setup in a task's workspace: titled «Setup», or the one that ends with Orca's mark of the
   *  setup's end; null when none. */
  private async setupTerminal(run: Run): Promise<string | null> {
    const { terminals } = await this.orca.host.call('terminal.list', { workspaceId: run.workspaceId as string })
    const titled = terminals.find((t) => t.title === SETUP_TITLE)
    if (titled) return titled.id
    for (const t of terminals) {
      if (t.id === run.terminalId) continue
      const lines = await this.lines(t.id)
      if (lines !== null && lines.some((l) => l.includes(SETUP_COMPLETE))) return t.id
    }
    return null
  }

  /** Orca or the picture could not answer now: the next round tries again, a few times, then the task is blocked. */
  private async retry(run: Run, why: string): Promise<void> {
    run.tries += 1
    if (run.tries >= LIMITS.tries) {
      return this.block(run, `🤖 Задачу не запустить: ${why} (${run.tries} попытки). Снимите метку \`agent:blocked\`, когда причина устранена.`)
    }
    run.reason = why
    await this.save(run)
  }

  /** The agent of a launched task is still there; one that is gone is started again with its session. */
  private async alive(run: Run, issue: GhIssue): Promise<void> {
    if (!run.workspaceId) return this.launch(run, null)
    // Task #144: the terminal of Orca's CLI that made the workspace, once its line ended.
    if (run.creating) await this.createdLine(run)
    const now = this.options.now()
    let agents: AgentRow[]
    try {
      agents = await this.agentsIn(run, run.workspaceId)
    } catch (error) {
      if (await this.workspaceOf(run)) throw error
      return this.block(
        run,
        `🤖 Рабочее место задачи «#${run.number} ${run.title}» удалено: агенту задачи работать негде. Снимите метку \`agent:blocked\` — плагин создаст новое рабочее место.`
      )
    }
    let row = pick(agents, run)
    if (row === null) {
      // Not there: a person may have moved its tab to another workspace (task #164). Orca did not tell of every one — the
      // round ends here, as when it does not tell of the task's own: nothing is started beside an agent that may live.
      // An agent not seen yet is waited for all the same: none is started for it.
      try {
        row = await this.moved(run)
      } catch (error) {
        if (run.seen) throw error
        this.orca.log(`#${run.number}: ${reason(error)}`)
      }
      if (row !== null) agents = [...agents, row]
    }
    await this.report(run)
    // Task #138: the agent of the first launch among them — did Orca run the setup before it?
    if (await this.skipped(run, agents)) return
    // Task #159: the plugin was going on over its background command, and a step of it is left.
    if (run.goingOn && (await this.goesOn(run, row))) return
    // Task #163: the plugin was going on after an error, and a restart cut it.
    if (run.closing?.why === 'error' && (await this.errorLeft(run, run.closing, row))) return
    if (row) {
      const before = run.agentState
      const first = !run.seen
      const cut = cutOff(run, row)
      turned(run, row.state)
      Object.assign(run, {
        terminalId: row.terminalId ?? run.terminalId,
        sessionId: row.sessionId ?? run.sessionId,
        agentState: row.state,
        seen: true,
        missingSince: null,
        restarts: 0,
        continued: null,
        launchedAt: null,
        firstTerminal: null
      })
      if (row.state === 'done' && (cut || run.given)) stand(run, now)
      if (first) await this.started(run)
      else if (!unprepared(run)) await this.markPrepared(run.projectId)
      if (await this.delivery.handIn(run)) return
      if (row.state !== 'done') await this.atWork(run)
      // An agent that waits for a person, whose event this worker missed (it was not running then).
      if (asks(row.state, before, run)) return this.ask(run, run.terminalId, row.state as 'blocked' | 'waiting')
      // Task #167: a message of the plugin it does not have yet, or a turn a restart of Orca cut off — never in the middle
      // of a turn a person began meanwhile.
      if (row.state !== 'working' && (await this.due(run, row))) return
      // Task #142: an agent that stands — stopped with an error, its background command too long, its turn over without
      // its report.
      if (await this.stands(run, row, before)) return
      return this.save(run, issue)
    }
    // Not among the agents of Orca: its terminal may say why — Orca's setup before it, Claude Code's first
    // screen (task #108).
    if (await this.unseen(run)) return
    if (!run.seen) {
      // Orca starts the agent once the setup has run: a setup its terminal says goes on is waited for while Orca waits
      // for it (and a while more for Orca's word that its wait ran out); an agent whose start is not known, up to that
      // wait. A worker started again meanwhile leaves the ticket of that launch anew.
      const running = run.setup?.state === 'running'
      const since = running ? (run.setup as RunSetup).since : (run.createdAt ?? now)
      if (now - since < LIMITS.setupMs + (running ? LIMITS.setupGraceMs : 0)) {
        if (!this.launches.waiting(launchKey(run)) && !this.launches.used(launchKey(run))) this.expectCreated(run, `agent-issue-${run.number}`)
        return this.save(run, issue)
      }
      if (running) return this.setupFailed(run, SETUP_TIMEOUT_CODE, since)
      return this.block(
        run,
        `🤖 Агент ${run.agentLabel} не запустился в рабочем месте «#${run.number} ${run.title}» за ${Math.round(LIMITS.setupMs / 3600_000)} ч после его создания: подготовка рабочего места (скрипт setup в \`orca.yaml\`) не закончилась или не прошла. Проверьте её в Orca и снимите метку \`agent:blocked\`.`
      )
    }
    // Task #167: the plugin launched it a moment ago, and Orca does not list it yet — not missing.
    if (await this.starting(run)) {
      run.missingSince = run.missingSince ?? now
      return this.save(run, issue)
    }
    // Task #142: an agent that stopped with an error has one count of tries and one pause, whatever made it gone (a
    // restart of Orca or of the computer): never the starts again of an agent gone (task #117) beside them.
    if (run.stall?.kind === 'error' || run.continued?.error === true) return this.goneAfterError(run, issue)
    // Its background command, its turn over without its report: gone with the agent — it goes on as any agent gone.
    if (run.stall) run.stall = null
    if (run.missingSince === null || now - run.missingSince < LIMITS.missingMs) {
      run.missingSince = run.missingSince ?? now
      return this.save(run, issue)
    }
    if (run.restarts >= LIMITS.restarts) {
      return this.block(
        run,
        `🤖 Агент задачи останавливался ${run.restarts + 1} раз подряд, плагин запускал его снова той же сессией. Посмотрите его терминал в рабочем месте «#${run.number} ${run.title}» и снимите метку \`agent:blocked\`.`
      )
    }
    // Task #167: a launch of the plugin that never showed its agent — its session did not go on, or it is slow —, or an
    // agent a request waits for: never a second one beside it, so its terminal is closed first.
    if (run.continued || run.launchedAt || run.untold) {
      const closed = await this.closeAgent(run, [run.continued?.terminalId, run.terminalId], run.sessionId)
      if (!closed.ok) {
        this.orca.log(`#${run.number}: whether the terminal of its agent is closed is not known — nothing is started beside it, the next round tries again`)
        return this.save(run, issue)
      }
      leaveBehind(run, closed.terminals)
    }
    let how: string
    if (run.given && run.untold && run.untold !== CONTINUE_MESSAGE && !run.continued && continuable(run.agent, run.sessionId)) {
      // Task #167: it was given a request, whether it has it is not known, and then it was gone (Orca restarted before it
      // answered). Its chat is opened first, with no message: the end of it tells (due) — never the request a second time.
      const sessionId = run.sessionId as string
      Object.assign(run.given, { typed: true })
      run.terminalId = await this.resumeAgent(run, run.workspaceId, sessionId)
      run.continued = { sessionId, terminalId: run.terminalId, at: now }
      how = `with its session ${sessionId}, to see whether it has the message of the plugin`
    } else if (run.report?.fresh !== true || run.continued?.command || run.untold) {
      // No fresh report: its work is not handed in — it goes on by itself, with the message (task #117), or with the
      // request of the plugin it does not have yet (tasks #164, #167). A session that
      // did not go on over its background command (task #159) is not there to be resumed, whatever its report.
      how = await this.goOn(run, run.workspaceId)
    } else if (run.sessionId !== null) {
      // Its work is in, its report fresh: resumed as before, no message — the hand-in goes by the report.
      run.continued = null
      run.terminalId = await this.resumeAgent(run, run.workspaceId, run.sessionId)
      how = `with its session ${run.sessionId}`
    } else {
      run.continued = null
      run.terminalId = await this.launchAgent(run, run.workspaceId, promptOf(run.number, run.task ?? ''))
      how = 'with its assignment'
    }
    Object.assign(run, { restarts: run.restarts + 1, missingSince: null, agentState: null })
    this.orca.log(`the agent of #${run.number} was gone: started again ${how}`)
    await this.save(run, issue)
  }

  // --- a message of the plugin for the agent (task #167) -------------------------------------------------------------

  /**
   * The agent works or asks — it began a turn. Launched with a message of the plugin: it has it. Typed into its chat, and
   * Orca did not answer whether it took it: the end of the chat tells — the turn may be a person's. The message to go on is
   * dropped: it goes on by itself. A request it does not have stays for the end of this turn.
   */
  private async atWork(run: Run): Promise<void> {
    const given = run.given ?? null
    if (given !== null) {
      if (!given.typed && (given.terminalId === null || given.terminalId === run.terminalId)) Object.assign(run, { untold: null, given: null })
      else await this.settle(run)
    }
    dropGoOn(run)
  }

  /** Whether the agent has the message it was given, by the end of its chat (`lines`; read now when not given): `there` —
   *  it has it —; `absent` — the chat is seen without it, so it is given again —; `unseen` — nothing of the chat is on the
   *  screen: never given twice, it counts as received. */
  private async settle(run: Run, lines?: string[] | null): Promise<'there' | 'absent' | 'unseen'> {
    const seen = lines !== undefined ? lines : run.terminalId ? await this.lines(run.terminalId) : null
    const where = messageIn(seen, run.untold ?? '', run.given?.after ?? null)
    run.given = null
    if (where !== 'absent') run.untold = null
    return where
  }

  /**
   * The round of a task whose agent (`row`) does not work: the message of the plugin it does not have yet is given (tell).
   * One that stands where it should work (`standing`) is looked at twice, LIMITS.missingMs apart, as it may begin its turn
   * by itself; then the end of its chat tells. It was given a message: there — it has it —, not there — it is given again —,
   * nothing on the screen — CONTINUE_MESSAGE, never the request a second time. Orca opened its chat after a restart, the
   * turn cut off: an error at its end is an error's (task #142), otherwise CONTINUE_MESSAGE, once for that start of Orca.
   * A message that does not get through leaves the agent silent since it was asked for. Answers true when the task was
   * saved here and its round ends.
   */
  private async due(run: Run, row: AgentRow): Promise<boolean> {
    if (run.stall?.kind === 'error') return false // it goes on by its tries, and a request waits for the end of that turn
    const now = this.options.now()
    const standing = run.standing ?? null
    if (standing !== null) {
      const lines = run.terminalId ? await this.lines(run.terminalId) : null
      const error = lines === null ? null : errorOf(lines)
      if (error !== null && !run.given) return this.failed(run, endOf(row, now), error, true)
      if (now - standing.at < LIMITS.missingMs) {
        await this.save(run)
        return true
      }
      run.standing = null
      const launched = run.given?.terminalId ?? null
      const where = run.given ? await this.settle(run, lines) : null
      // In the very terminal it was launched in, with the message in its chat: its turn is over.
      const over = where === 'there' && launched !== null && launched === run.terminalId
      if (where !== 'absent') {
        if (error !== null) return this.failed(run, endOf(row, now), error, true)
        if (over && run.report?.fresh !== true) run.stall = run.stall ?? { kind: 'idle', at: Math.max(endOf(row, standing.at), run.askedAt ?? 0) }
        if (!over && run.report?.fresh !== true && run.interrupted !== true) Object.assign(run, { untold: CONTINUE_MESSAGE, askedAt: now, stall: null })
      }
    }
    if (!run.untold) return false
    run.askedAt = run.askedAt ?? now
    await this.delivery.tell(run, run.untold, row)
    if (!run.untold || run.given) return true
    if (!run.stall && run.report?.fresh !== true && run.interrupted !== true) run.stall = { kind: 'idle', at: run.askedAt }
    return false
  }

  // --- the agent stands (task #142) ----------------------------------------------------------------------------------

  /**
   * The round of a task whose agent is among the agents of its workspace (task #142), by what made it stand: stopped
   * with an error — its try is due: the plugin goes on with it (goOnAfterError) —, its turn over while its background
   * command goes on — an hour after the end of that turn the plugin goes on with it once, then the task goes to its owner
   * (hungCommand, task #159) —, its turn over without its report — 15 minutes after, to its owner with its last message
   * (`idle`). Orca's state of the agent in its list is the background command's too: «working» clears only a stall of no
   * command. An agent seen «done» whose end
   * of turn no event told (`before`: its state the plugin knew; the worker was not running) gets a stall now by its
   * terminal — never one whose event said the person interrupted it. Answers true when the task was saved here.
   */
  private async stands(run: Run, row: AgentRow, before: Run['agentState']): Promise<boolean> {
    const now = this.options.now()
    const stall = run.stall ?? null
    if (row.state === 'working') {
      if (stall?.kind === 'command' && run.heldAt !== stall.at && now - stall.at >= STALLS.commandMs) {
        await this.hungCommand(run, row)
        return true
      }
      if (stall !== null && stall.kind !== 'command') run.stall = null
      return false
    }
    if (row.state !== 'done') return false
    if (stall === null || stall.kind === 'command') {
      // A turn whose end this worker did not see, or a background command that ended unseen: what its terminal says.
      if (before === 'done' || run.interrupted === true) return false
      if (run.report?.fresh === true) {
        run.stall = null
        return false
      }
      const at = stall?.at ?? endOf(row, now)
      const lines = run.terminalId ? await this.lines(run.terminalId) : null
      const text = lines === null ? null : errorOf(lines)
      if (text !== null) return this.failed(run, at, text, true)
      // Never from before the plugin's last message to it (task #167).
      Object.assign(run, { stall: { kind: 'idle', at: Math.max(stall === null ? at : now, run.askedAt ?? 0) }, errorTries: 0 })
      return false
    }
    if (stall.kind === 'error') {
      if (now < stall.dueAt || !run.workspaceId) return false
      await this.goOnAfterError(run, run.workspaceId, row)
      await this.save(run)
      return true
    }
    if (run.report?.fresh !== true && now - stall.at >= STALLS.idleMs) {
      await this.giveToOwner(run, 'idle', await this.lastMessage(run))
      return true
    }
    return false
  }

  /** The last message of the task's agent, read from its terminal (questionOf); null when it is not read. */
  private async lastMessage(run: Run): Promise<string | null> {
    return run.terminalId ? questionOf(await this.screen(run.terminalId)) : null
  }

  /**
   * The agent's turn ended with an error at `at` (task #142): its text read from its terminal (`text`; undefined — read
   * it now). Tries left: the next one is due 1, 5 or 15 minutes after the error; none: the task goes to its owner with
   * the error. A failed turn that ended before the plugin's last try is an old one: nothing. `save`: the task is saved
   * here — answers true then.
   */
  private async failed(run: Run, at: number, text?: string | null, save = false): Promise<boolean> {
    if (at <= (run.triedAt ?? 0)) return false
    run.standing = null
    const error = text !== undefined ? text : run.terminalId ? errorOf((await this.lines(run.terminalId)) ?? [], true) : null
    const known = run.stall?.kind === 'error' && run.stall.at === at ? run.stall : null
    const shown = error ?? known?.error ?? null
    run.lastError = { text: shown, network: networkError(shown) }
    const tries = run.errorTries ?? 0
    if (tries >= STALLS.tries) {
      await this.giveToOwner(run, 'errors', shown)
      return true
    }
    run.stall = { kind: 'error', at, error: shown, network: networkError(shown), dueAt: at + STALLS.delaysMs[Math.min(tries, STALLS.delaysMs.length - 1)] }
    if (known === null) this.orca.log(`#${run.number}: its agent stopped with an error — the plugin goes on with it at ${new Date(run.stall.dueAt).toISOString()} (try ${tries + 1} of ${STALLS.tries})`)
    if (!save) return false
    await this.save(run)
    return true
  }

  /**
   * The round of a task whose agent stopped with an error and is gone from its workspace (task #142: Orca or the
   * computer restarted, or the launch that went on did not start). No try before it is due — then exactly one, with
   * nothing to close; the launch of a try whose agent is missing a while is a try that failed: the next one is due, or
   * — the third — the task goes to its owner. Never the starts again of an agent gone (task #117).
   */
  private async goneAfterError(run: Run, issue: GhIssue): Promise<void> {
    const now = this.options.now()
    const tried = run.continued?.error === true ? run.continued : null
    if (tried !== null) {
      if (run.missingSince === null || now - run.missingSince < LIMITS.missingMs) {
        run.missingSince = run.missingSince ?? now
        return this.save(run, issue)
      }
      // Its session did not go on: never a second agent beside a late one (closeAgent), and the next try launches anew.
      const closed = await this.closeAgent(run, [tried.terminalId], tried.sessionId)
      if (!closed.ok) return this.save(run, issue)
      leaveBehind(run, closed.terminals)
      this.orca.log(`#${run.number}: its session ${tried.sessionId} did not go on after the error`)
      Object.assign(run, { continued: null, sessionId: null, missingSince: null })
      if (!(await this.failed(run, now, run.lastError?.text ?? null, true))) await this.save(run, issue)
      return
    }
    const stall = run.stall as Extract<RunStall, { kind: 'error' }>
    if (now < stall.dueAt || !run.workspaceId) return this.save(run, issue)
    await this.goOnAfterError(run, run.workspaceId, null)
    await this.save(run, issue)
  }

  /**
   * The plugin gives the task to its owner though its agent asks nothing (task #142): «Ждёт тебя» as a question blocks it
   * — its 🤖 comment (stallText: why, never the agent's message or error), agent:blocked on and agent:in-progress off,
   * Orca's notification —, only while this computer leads it and it is in progress. `text`: the agent's last message, or
   * the error — the panel shows it.
   */
  private async giveToOwner(run: Run, why: StallKind, text: string | null): Promise<void> {
    const thread = await readIssue(this.sys, run.main, run.repo, run.number)
    if (!inProgressHere(run, thread)) return this.save(run, thread)
    await ghOk(this.sys, run.main, ['issue', 'comment', String(run.number), '--repo', run.repo, '--body', stallText(run, why, (run.commandTries?.hung ?? null) !== null)])
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--add-label', LABEL_BLOCKED, '--remove-label', LABEL_ACTIVE])
    const now = this.options.now()
    const held = why === 'command' && run.stall?.kind === 'command' ? run.stall.at : (run.heldAt ?? null)
    Object.assign(run, { state: 'waiting' as const, question: { text, at: now, why }, answer: null, changedAt: now, stall: null, heldAt: held, goingOn: null, closing: null, missingSince: null })
    dropGoOn(run)
    this.orca.log(`#${run.number}: given to its owner — ${why === 'command' ? 'its background command goes on for over an hour after its turn' : why === 'idle' ? 'its turn ended without its report' : 'it stopped with an error three times in a row'}`)
    await this.save(run)
    this.options.asked?.()
  }

  // --- the background command hung, or is gone (task #159) -----------------------------------------------------------

  /**
   * The agent's background command goes on for over an hour after its turn (`row`: the agent, still there). The attempt
   * not spent: its terminal is closed (closeAgent, task #163) — the command stops with it — and the same chat goes on
   * (goFurther), the task in progress as it is. Spent, or its terminal not named by Orca, or still open: nothing is
   * started, the task goes to its owner — with the attempt kept in the last two cases. Only while this computer leads the
   * task.
   */
  private async hungCommand(run: Run, row: AgentRow): Promise<void> {
    if ((run.commandTries?.hung ?? null) === null) {
      if (row.terminalId === null) this.orca.log(`#${run.number}: Orca does not name the terminal of its agent — nothing is started beside it`)
      else {
        const thread = await readIssue(this.sys, run.main, run.repo, run.number)
        if (!inProgressHere(run, thread)) return this.save(run, thread)
        run.goingOn = { why: 'hung', after: newestComment(thread) }
        run.closing = { why: 'hung', terminalId: row.terminalId, sessionId: run.sessionId, at: this.options.now() }
        await this.save(run, thread)
        const closed = await this.closeAgent(run, [row.terminalId], run.sessionId)
        run.closing = null
        if (closed.ok) {
          leaveBehind(run, closed.terminals)
          await this.spend(run)
          return this.goFurther(run)
        }
        run.goingOn = null
      }
    }
    await this.giveToOwner(run, 'command', await this.lastMessage(run))
  }

  /**
   * The round of a task that waits for its owner over its agent's background command. Its agent is there, or Orca does not
   * list the agents of its workspace, or the attempt is spent: it waits on. Gone in two checks LIMITS.missingMs apart —
   * Orca or the computer restarted, the command is gone too —: the task goes back to work, agent:in-progress on before
   * agent:blocked off, and the same chat goes on (goFurther).
   */
  private async lostCommand(run: Run, issue: GhIssue): Promise<void> {
    if (!run.workspaceId || (run.commandTries?.lost ?? null) !== null || ownership(issueThread(issue)).owner !== run.owner) return
    let row: AgentRow | null
    try {
      row = await this.agentRow(run)
    } catch (error) {
      this.orca.log(`#${run.number}: the agents of its workspace were not read: ${reason(error)}`)
      return
    }
    if (row !== null) {
      if (run.missingSince === null && !run.goingOn) return
      Object.assign(run, { missingSince: null, goingOn: null })
      return this.save(run, issue)
    }
    const now = this.options.now()
    if (run.missingSince === null || now - run.missingSince < LIMITS.missingMs) {
      run.missingSince = run.missingSince ?? now
      return this.save(run, issue)
    }
    const thread = await readIssue(this.sys, run.main, run.repo, run.number)
    if (thread.state !== 'OPEN' || ownership(thread).owner !== run.owner || !thread.labels.includes(LABEL_BLOCKED)) return this.save(run, thread)
    run.goingOn = run.goingOn ?? { why: 'lost', after: newestComment(thread) }
    await this.save(run, thread)
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--add-label', LABEL_ACTIVE])
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--remove-label', LABEL_BLOCKED])
    await this.spend(run)
    await this.goFurther(run)
  }

  /** The attempt of going on is made — its terminal closed, or its labels back —: counted from now, the task launched, the
   *  tries of an error (task #142) and the starts of an agent gone (task #117) from none. */
  private async spend(run: Run): Promise<void> {
    const now = this.options.now()
    const goingOn = { ...(run.goingOn as GoingOn), spent: true }
    Object.assign(run, {
      goingOn,
      commandTries: { ...(run.commandTries ?? {}), [goingOn.why]: now },
      state: 'launched' as const,
      question: null,
      reason: null,
      stall: null,
      errorTries: 0,
      restarts: 0,
      missingSince: null,
      continued: null,
      agentState: null,
      interrupted: false,
      triedAt: now,
      changedAt: now
    })
    await this.save(run)
  }

  /**
   * A round of a task whose going on was cut in the middle (`row`: its agent now). Its terminal not known to be closed yet
   * (task #163): the closing is finished first (closingLeft), the attempt not spent before it is; not confirmed — the task
   * goes to its owner, as with a terminal that would not close. Its agent there: it started — never a second one. Orca
   * asked to start it and no agent there: asked again only after LIMITS.missingMs, as an agent may come late. Answers
   * true when the round of the task ends here.
   */
  private async goesOn(run: Run, row: AgentRow | null): Promise<boolean> {
    const step = run.goingOn as GoingOn
    if (!step.spent && step.why === 'hung') {
      // A record of 0.3.20 names no closing: the terminal of the run was being closed.
      run.closing = run.closing ?? { why: 'hung', terminalId: run.terminalId, sessionId: run.sessionId, at: this.options.now() }
      const left = await this.closingLeft(run, run.closing, row)
      if (left === 'wait') {
        await this.save(run)
        return true
      }
      run.closing = null
      if (left === 'open') {
        this.orca.log(`#${run.number}: whether the terminal of its agent is closed is not known — nothing is started beside it`)
        run.goingOn = null
        await this.giveToOwner(run, 'command', await this.lastMessage(run))
        return true
      }
      await this.spend(run)
    } else if (!step.spent) {
      if (row !== null) {
        run.goingOn = null
        return false
      }
      await this.spend(run)
    } else if (row !== null || step.started) {
      await this.wentOnSeen(run)
      return false
    } else if (step.asked) {
      const now = this.options.now()
      if (run.missingSince === null || now - run.missingSince < LIMITS.missingMs || (await this.starting(run))) {
        run.missingSince = run.missingSince ?? now
        await this.save(run)
        return true
      }
    }
    await this.goFurther(run)
    return true
  }

  /** The agent the plugin went on with is there: only its comment may be left. */
  private async wentOnSeen(run: Run): Promise<void> {
    const step = run.goingOn as GoingOn
    step.started = true
    if (await this.toldCommand(run)) run.goingOn = null
  }

  /** The comment, then the launch: what is left of going on after the attempt was made. */
  private async goFurther(run: Run): Promise<void> {
    const told = await this.toldCommand(run)
    const step = run.goingOn as GoingOn
    step.started = await this.launchOver(run, step)
    if (told && step.started) run.goingOn = null
    await this.save(run)
  }

  /** The comment of going on is in the issue: posted now unless it is there since the going on began. One GitHub did not
   *  take holds nothing: the next round posts it. */
  private async toldCommand(run: Run): Promise<boolean> {
    const step = run.goingOn as GoingOn
    if (step.told) return true
    const body = commandText(run, step.why)
    try {
      const thread = await readIssue(this.sys, run.main, run.repo, run.number)
      if (!thread.comments.some((c) => c.id > step.after && c.author === thread.author && c.body.trim() === body)) {
        await ghOk(this.sys, run.main, ['issue', 'comment', String(run.number), '--repo', run.repo, '--body', body])
      }
      step.told = true
      return true
    } catch (error) {
      this.orca.log(`#${run.number}: the comment on its background command was not posted: ${reason(error)} — the next round tries again`)
      return false
    }
  }

  /**
   * The launch that goes on over the background command: the same session of Claude with the message (as goOnAfterError),
   * otherwise anew with the assignment and the same message. Kept before Orca is asked. When Orca did not answer, the
   * agent may have started: false, and the next rounds look for it before they ask again.
   */
  private async launchOver(run: Run, step: GoingOn): Promise<boolean> {
    const workspaceId = run.workspaceId as string
    const message = COMMAND_MESSAGES[step.why]
    const sessionId = run.sessionId
    step.asked = true
    Object.assign(run, { missingSince: null, continued: null })
    await this.save(run)
    if (sessionId !== null && continuable(run.agent, sessionId)) {
      try {
        run.terminalId = await this.launchAgent(run, workspaceId, message, sessionId)
        run.continued = { sessionId, terminalId: run.terminalId, at: this.options.now(), command: step.why }
        this.orca.log(`#${run.number}: its background command ${step.why === 'hung' ? 'went on for over an hour' : 'is gone'} — it goes on with the message in its session ${sessionId}`)
        return true
      } catch (error) {
        this.orca.log(`#${run.number}: the launch that continues its session ${sessionId} failed: ${reason(error)}`)
        if (unanswered(error)) return false
      }
    }
    // Its new session is not known: it is found as the agent of its workspace.
    Object.assign(run, { sessionId: null, terminalId: null })
    await this.save(run)
    try {
      run.terminalId = await this.launchAgent(run, workspaceId, `${message} ${promptOf(run.number, run.task ?? '')}`)
      this.orca.log(`#${run.number}: its background command ${step.why === 'hung' ? 'went on for over an hour' : 'is gone'} — it goes on anew with its assignment and the message`)
      return true
    } catch (error) {
      this.orca.log(`#${run.number}: the launch over its background command failed: ${reason(error)} — the next round tries again`)
      if (!unanswered(error)) run.sessionId = sessionId
      return false
    }
  }

  /**
   * What an event of the agent says of its turn (task #142). Orca's `mainAgent` tells the agent's own state from that of
   * the background commands it left running: its own work clears any stall; its turn interrupted (Esc) or cancelled:
   * nothing, the person is there — whatever its background command does (task #159), so that is looked at first; its turn
   * over while Orca's state stays «working» — its command goes on, the hour counted from the end of that turn (one whose
   * command gave the task to its owner already, or one before the plugin last went on by itself, never again); its turn
   * over and nothing running — failed: an error (its tries); otherwise the count of errors starts anew, and without a
   * fresh report the 15 minutes begin. An Orca without `mainAgent`: its «working» clears a stall, and a turn that ended is an error only
   * when the agent's terminal shows one.
   */
  private async turnOf(run: Run, event: AgentEvent): Promise<void> {
    const now = this.options.now()
    const main = event.mainAgent
    const own = main?.state ?? event.state
    if (own === 'working') {
      Object.assign(run, { stall: null, interrupted: false })
      return
    }
    if (own !== 'done') {
      if (event.state !== 'working') run.stall = null
      return
    }
    const started = main && Number.isFinite(main.stateStartedAt) && main.stateStartedAt > 0 ? Math.min(main.stateStartedAt, now) : null
    if (main && (main.outcome === 'interruption' || main.outcome === 'cancellation')) {
      Object.assign(run, { stall: null, errorTries: 0, interrupted: true })
      if (!run.given) run.standing = null
      return
    }
    run.interrupted = false
    if (main && event.state === 'working') {
      const at = started ?? (run.stall?.kind === 'command' ? run.stall.at : now)
      if (at !== run.heldAt && at > (run.triedAt ?? 0)) run.stall = { kind: 'command', at }
      return
    }
    const at = started ?? (run.stall?.kind === 'error' ? run.stall.at : now)
    if (main) {
      if (main.outcome === 'failure') {
        if (run.given) await this.settle(run)
        await this.failed(run, at)
        return
      }
    } else {
      const text = run.terminalId ? errorOf((await this.lines(run.terminalId)) ?? []) : null
      if (text !== null) {
        if (run.given) await this.settle(run)
        await this.failed(run, at, text)
        return
      }
    }
    run.errorTries = 0
    if (run.report?.fresh === true || (run.standing && !run.given)) {
      // Task #167: a turn a restart of Orca cut off did not end: the plugin has the agent go on (due).
      run.stall = null
      return
    }
    // Since the end of this turn — one that ended before the plugin's last message to the agent is no silence after it. The
    // same end told again, or the chat of an agent that stood already opened by an Orca started again, changes nothing.
    const known = run.stall?.kind === 'idle' ? run.stall.at : null
    run.stall = { kind: 'idle', at: known ?? Math.max(at, run.askedAt ?? 0) }
  }

  /** Reads the report of the agent's self-check in the task's workspace into the run — fresh when its commit is the
   *  head of the branch —; its text and value, or null when there is none to read. */
  private async report(run: Run): Promise<{ text: string; value: unknown } | null> {
    if (!run.path) return null
    const git = (args: string[]) => this.sys.run('git', args, { cwd: run.path as string, timeoutMs: 30_000 })
    const where = await git(['rev-parse', '--path-format=absolute', '--git-path', REPORT_PATH])
    if (where.code !== 0) return null
    const path = where.stdout.trim()
    const text = await this.sys.readText(isAbsolute(path) ? path : resolve(run.path, path))
    if (text === null) {
      run.report = null
      return null
    }
    let data: { issue?: unknown; sha?: unknown; points?: { text?: unknown; met?: unknown }[] }
    try {
      data = JSON.parse(text) as typeof data
    } catch {
      return null
    }
    if (typeof data.sha !== 'string' || !Array.isArray(data.points)) return null
    const head = (await git(['rev-parse', 'HEAD'])).stdout.trim()
    const count = await git(['rev-list', '--count', `origin/${run.base}..HEAD`])
    const fresh = data.sha === head && data.issue === run.number
    const before = run.report
    run.report = {
      sha: data.sha,
      fresh,
      commits: count.code === 0 && /^[0-9]+$/.test(count.stdout.trim()) ? Number(count.stdout.trim()) : null,
      at: before && before.sha === data.sha && before.fresh === fresh ? before.at : this.options.now(),
      points: data.points.map((p) => ({ text: String(p.text ?? ''), met: typeof p.met === 'boolean' ? p.met : null }))
    }
    return { text, value: data }
  }

  // --- events and requests -------------------------------------------------------------------------------------------

  /**
   * An agent's status changed: the task whose agent it is (its session, its terminal, or its workspace) moves on. An
   * agent that waits for a person blocks its task with its question; one that works again while its task waits —
   * answered in its chat, or by the answer from the panel on its way — takes the task back to work.
   */
  async status(event: AgentEvent): Promise<void> {
    // A terminal the plugin closed to go on elsewhere (task #142): its late event is no word of the task's agent.
    const all = await this.all()
    const runs = all.filter(
      (r) => (r.state === 'launched' || r.state === 'waiting' || (r.answer ?? null) !== null) && !(event.terminalId !== undefined && (r.gone ?? []).includes(event.terminalId))
    )
    // An agent of another task, its tab moved to the workspace of this one (task #164), is not taken for this one's.
    const another = all.some((r) => (event.sessionId !== undefined && r.sessionId === event.sessionId) || (event.terminalId !== undefined && r.terminalId === event.terminalId))
    const run =
      runs.find((r) => event.sessionId !== undefined && r.sessionId === event.sessionId) ??
      runs.find((r) => event.terminalId !== undefined && r.terminalId === event.terminalId) ??
      runs.find(
        (r) =>
          r.sessionId === null &&
          !another &&
          r.workspaceId !== null &&
          (r.workspaceId === event.workspaceListId || r.workspaceId === event.workspaceId) &&
          !(event.terminalId !== undefined && (r.foreign ?? []).includes(event.terminalId))
      )
    if (!run) return
    await this.locked(run.projectId, run.number, async () => {
      const now = await this.get(run.projectId, run.number)
      if (!now) return
      // Closed while this event waited for the task (task #163: a closing takes seconds).
      if (event.terminalId !== undefined && (now.gone ?? []).includes(event.terminalId)) return
      // Task #163: the stop over a skipped setup was cut by a restart: the round finishes it, and nothing its agent does
      // meanwhile is progress of the task. Only its session is taken, to know it in another terminal.
      if (now.closing?.why === 'skipped') {
        if (now.closing.sessionId === null && event.sessionId !== undefined && event.terminalId !== undefined && event.terminalId === now.closing.terminalId) {
          now.closing.sessionId = event.sessionId
          await this.save(now)
        }
        return
      }
      // The agent Orca was asked to start after an error, seen after a restart in between: that was the try.
      if (now.closing?.why === 'error' && now.closing.done) this.triedAfterError(now, now.closing.at)
      const before = now.agentState
      turned(now, event.state)
      const cut = cutOff(now, event)
      const agent = { agentState: event.state, sessionId: event.sessionId ?? now.sessionId, terminalId: event.terminalId ?? now.terminalId, seen: true, missingSince: null, continued: null, launchedAt: null }
      // The agent's own work (task #142): Orca's `mainAgent`; without it, Orca's state — but not of an agent whose task
      // waits for its background command, which keeps Orca's state «working».
      const command = now.state === 'waiting' && now.question?.why === 'command'
      const works = event.mainAgent ? event.mainAgent.state === 'working' : event.state === 'working' && !command
      const answer = now.answer ?? null
      if (answer !== null && !answer.delivered) {
        Object.assign(now, agent)
        // The agent works during the panel's answer: it has it (a session resumed for it, or an agent whose background
        // command went on, only once it was typed).
        if (works && ((answer.via !== 'resume' && !command) || answer.sentAt !== null)) {
          answer.delivered = true
          return this.continueAnswer(now)
        }
        return this.save(now)
      }
      if (now.state === 'waiting') {
        if (works) return this.backToWork(now)
        Object.assign(now, agent)
        return this.save(now)
      }
      if (now.state !== 'launched') return
      // Task #138: the event of the agent of the first launch — did Orca run the setup before it?
      if (await this.skipped(now, [event])) return
      // Task #163: its agent works on by itself after a restart cut the closing of its terminal: nothing to go on with.
      if (now.closing && !now.closing.done && event.mainAgent?.state === 'working') Object.assign(now, { closing: null, goingOn: null })
      const first = !now.seen
      Object.assign(now, agent)
      // Task #167: Orca opened its chat after a restart, its turn cut off, or it does not show the turn of the plugin's
      // message: the rounds see to it (due). It works — or asks —: a message it was launched with is received.
      if (event.state === 'done' && (cut || now.given)) stand(now, this.options.now())
      else if (event.state !== 'done') await this.atWork(now)
      if (first) await this.started(now)
      // Task #159: the agent the plugin went on with over its background command is there.
      if (now.goingOn?.spent) await this.wentOnSeen(now)
      await this.report(now)
      // Its turn ended «done» with a fresh report: it handed its work in (plugin/deliver.ts).
      if (await this.delivery.handIn(now)) return
      // The agent asks while its background command goes on (task #142): Orca's state stays «working», its own says so.
      const asking = event.mainAgent?.state === 'waiting' || event.mainAgent?.state === 'blocked' ? event.mainAgent.state : event.state
      if (asks(asking, before, now)) return this.ask(now, now.terminalId, asking as 'blocked' | 'waiting')
      // Task #142: how its turn ended — an error, its background command, no report.
      await this.turnOf(now, event)
      if (now.state !== 'launched') return
      await this.save(now)
    })
  }

  // --- «Ждёт тебя» ---------------------------------------------------------------------------------------------------

  /** The task's agent now, in its workspace or where a person moved its tab (moved); null when there is none (or no
   *  workspace). Rejects when Orca did not say. */
  private async agentRow(run: Run): Promise<AgentRow | null> {
    if (!run.workspaceId) return null
    return pick(await this.agentsIn(run, run.workspaceId), run) ?? (await this.moved(run))
  }

  /** The newest lines of a terminal; none when Orca does not give them. */
  private async screen(terminalId: string): Promise<string[]> {
    try {
      return (await this.orca.host.call('terminal.read', { terminalId, maxLines: 400 })).lines
    } catch (error) {
      this.orca.log(`terminal.read ${terminalId}: ${reason(error)}`)
      return []
    }
  }

  /**
   * The agent of a launched task waits for a person: its question is read from its terminal, the issue says that it
   * waits, and the task is blocked as the kit blocks it (agent:blocked on, agent:in-progress off) — only while this
   * computer leads it and it is in progress.
   */
  private async ask(run: Run, terminalId: string | null, state: 'blocked' | 'waiting'): Promise<void> {
    const text = terminalId ? questionOf(await this.screen(terminalId)) : null
    const thread = await readIssue(this.sys, run.main, run.repo, run.number)
    run.agentState = state
    if (!inProgressHere(run, thread)) return this.save(run, thread)
    await ghOk(this.sys, run.main, ['issue', 'comment', String(run.number), '--repo', run.repo, '--body', askText(run, state)])
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--add-label', LABEL_BLOCKED, '--remove-label', LABEL_ACTIVE])
    Object.assign(run, { state: 'waiting' as const, question: { text, at: this.options.now() }, answer: null, changedAt: this.options.now(), stall: null, goingOn: null, closing: null, standing: null })
    await this.save(run)
    this.options.asked?.()
  }

  /** The task goes back to work: agent:in-progress on, then agent:blocked off — never free to claim in between. */
  private async unblock(run: Run): Promise<void> {
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--add-label', LABEL_ACTIVE])
    await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--remove-label', LABEL_BLOCKED])
    Object.assign(run, { state: 'launched' as const, question: null, answer: null, stopped: null, reason: null, halt: null, missingSince: null, restarts: 0, changedAt: this.options.now(), stall: null, errorTries: 0, ...COUNT_ANEW })
    // The agent has the owner's answer: its next hand-in runs the tests, not the one taken before (task #155).
    if (run.closings) run.closings = { ...run.closings, again: false }
    await this.save(run)
  }

  /** The agent of a task waiting for its owner works again — answered in its chat: the task goes back to work, without
   *  a comment (while it is still blocked and this computer leads it). */
  private async backToWork(run: Run): Promise<void> {
    const thread = await readIssue(this.sys, run.main, run.repo, run.number)
    run.agentState = 'working'
    if (thread.state === 'OPEN' && ownership(thread).owner === run.owner && thread.labels.includes(LABEL_BLOCKED)) return this.unblock(run)
    Object.assign(run, { state: 'launched' as const, question: null, changedAt: this.options.now(), stall: null, errorTries: 0, ...COUNT_ANEW })
    await this.save(run, thread)
  }

  /**
   * «Ответить агенту» on screen A4: the answer to a waiting task. A task this computer runs gets it through its agent
   * (continueAnswer); a task of the kit or of nobody by a comment and agent:blocked off — back to the queue. A task
   * another computer leads is not answered here.
   */
  async answer(project: ProjectRef, input: { repo: string; number: number; text: string; login: string }): Promise<AnswerOutcome> {
    const { repo, number, login } = input
    const text = input.text.trim()
    return this.locked(project.id, number, async () => {
      const thread = await readIssue(this.sys, project.path, repo, number)
      const run = await this.get(project.id, number)
      if (thread.state !== 'OPEN' || !thread.labels.includes(LABEL_BLOCKED)) {
        // It waits no more (answered in the agent's chat meanwhile, or by hand).
        if (run?.answer) {
          run.answer = null
          await this.save(run, thread)
        }
        return { done: true, view: run ? this.viewOf(run, thread) : null }
      }
      const route = routeOf(run, ownership(thread).owner, await this.machine())
      if (route === 'other') throw Object.assign(new Error(`#${number} is led by ${ownership(thread).owner}: answer it there`), { code: 'conflict' })
      if (run === null || route === 'queue') {
        if (text === '') throw Object.assign(new Error('the answer is empty'), { code: 'invalid_params' })
        if (answerComment(thread, text) === null) await postComment(this.sys, project.path, repo, number, text)
        await ghOk(this.sys, project.path, ['issue', 'edit', String(number), '--repo', repo, '--remove-label', LABEL_BLOCKED])
        return { done: true, view: null }
      }
      if (!run.answer) {
        if (text === '') throw Object.assign(new Error('the answer is empty'), { code: 'invalid_params' })
        run.answer = { text, by: login, at: this.options.now(), commentId: null, via: null, typedAt: null, sentAt: null, delivered: false, tries: 0, error: null }
        // Task #159: the plugin was taking the task back to work itself — the agent gets the owner's answer instead.
        run.goingOn = null
      } else {
        // A press again goes on with the answer on its way, from the step that is missing.
        Object.assign(run.answer, { tries: 0, error: null })
      }
      await this.continueAnswer(run, true)
      return { done: (run.answer ?? null) === null && run.state === 'launched', view: this.viewOf(run, null) }
    })
  }

  /**
   * An answer of the panel, from the step that is missing: its comment in the issue, the agent (deliver), the labels.
   * A step that fails is counted and named; the next press or round goes on from it. `press`: the owner pressed
   * «Ответить агенту» (the window may show the task's workspace for it).
   */
  private async continueAnswer(run: Run, press = false): Promise<void> {
    const a = run.answer as RunAnswer
    try {
      const thread = await readIssue(this.sys, run.main, run.repo, run.number)
      if (thread.state !== 'OPEN' || !thread.labels.includes(LABEL_BLOCKED) || ownership(thread).owner !== run.owner) {
        // It waits no more, or another claim leads it now: the answer has nothing left to do here.
        run.answer = null
        if (run.state === 'waiting' && thread.state === 'OPEN' && !thread.labels.includes(LABEL_BLOCKED)) {
          Object.assign(run, { state: 'launched' as const, question: null, changedAt: this.options.now(), ...COUNT_ANEW })
        }
        return this.save(run, thread)
      }
      if (a.commentId === null) {
        a.commentId = answerComment(thread, a.text) ?? (await postComment(this.sys, run.main, run.repo, run.number, a.text))
        await this.save(run, thread)
      }
      if (!a.delivered) await this.deliver(run, press)
      if ((run.answer ?? null) === null) return // the launch for it blocked the task anew: the new block asks anew
      if (!a.delivered) return this.save(run, thread)
      await this.unblock(run)
    } catch (error) {
      if ((run.answer ?? null) === null) throw error
      a.tries += 1
      a.error = `${code(error) === 'error' ? '' : `${code(error)}: `}${reason(error)}`
      this.orca.log(`the answer to #${run.number} stopped: ${a.error}`)
      await this.save(run)
    }
  }

  /**
   * Brings the answer to the task's agent: typed into the chat of the agent there (a try again first reads its terminal
   * and types nothing already there after the question); an agent that is gone resumed with its session (its chat gets
   * the answer once it is ready) or launched with the answer in its prompt; a task without its workspace launched anew.
   * `delivered` once the answer is in the agent's terminal after the question, or the agent works. Orca types the
   * plugin's text only into a terminal of the workspace open in its window: on the owner's press (`press`) the workspace
   * the agent is in is opened first, as a click in the sidebar does, unless it is open already; the plugin's own tries again
   * never switch the window — Orca's refusal is then the error the panel shows.
   */
  private async deliver(run: Run, press = false): Promise<void> {
    const a = run.answer as RunAnswer
    const question = run.question?.text ?? null
    const now = () => this.options.now()
    if (!(await this.workspaceOf(run))) {
      if (a.via === 'launch' && run.state === 'launched') return // Orca is making the workspace of the launch for it
      Object.assign(run, { state: 'claimed' as const, workspaceId: null, terminalId: null, requestedAt: null, createdAt: null, seen: false, tries: 0, agentState: null })
      await this.launch(run, null, a.text)
      if (run.state === 'blocked') {
        // The launch blocked the task anew (its points, its picture): the new block is what the panel shows now.
        run.answer = null
        return this.save(run)
      }
      if (run.state !== 'launched') return // Orca could not answer now: the launch is asked for again next time
      Object.assign(a, { via: 'launch', typedAt: now(), sentAt: now() })
      await this.save(run)
    }
    let row = await this.agentRow(run)
    if (!row && a.via !== 'resume' && a.via !== 'launch') {
      if (run.sessionId !== null) {
        run.terminalId = await this.resumeAgent(run, run.workspaceId as string, run.sessionId)
        Object.assign(a, { via: 'resume', typedAt: null, sentAt: null })
      } else {
        const prompt = promptOf(run.number, run.task ?? '') + answerPrompt(a.text)
        run.terminalId = await this.launchAgent(run, run.workspaceId as string, prompt)
        Object.assign(a, { via: 'launch', typedAt: now(), sentAt: now() })
      }
      Object.assign(run, { seen: true, missingSince: null, agentState: null })
      await this.save(run)
      for (let i = 0; i < LIMITS.startChecks && !row; i++) {
        await this.wait(1500)
        row = pick(await this.agentsIn(run, run.workspaceId as string), run)
      }
    }
    if (!row) return // not there yet: the next round goes on
    if (a.via === null) a.via = 'chat'
    Object.assign(run, { terminalId: row.terminalId ?? run.terminalId, sessionId: row.sessionId ?? run.sessionId, agentState: row.state })
    const terminal = run.terminalId
    const seen = async () => terminal !== null && answerSeen(await this.screen(terminal), a.text, question)
    // Its background command keeps Orca's state «working» (task #142): the answer is through only once it is typed.
    const command = run.question?.why === 'command'
    // It works: it has the answer — in its chat, or in the prompt of its launch —, unless it is a session resumed for
    // the answer that has not got it typed yet.
    if (row.state === 'working' && !command && (a.via !== 'resume' || a.sentAt !== null)) {
      a.delivered = true
      return
    }
    // A try again reads the terminal first: an answer typed already is not typed twice.
    if (a.typedAt !== null && (await seen())) {
      a.delivered = true
      return
    }
    if (a.via === 'launch') return // its prompt has it: the agent shows it once it is ready
    if (terminal === null) throw new TakeError('Orca names no terminal of the agent of the task')
    a.typedAt = now()
    await this.save(run)
    const typed = await this.type(terminal, oneLine(a.text), press ? (row.workspaceId ?? run.workspaceId) : null)
    if (!typed.accepted) throw Object.assign(new TakeError("the agent's terminal did not take the answer"), { code: 'not_accepted' })
    a.sentAt = now()
    for (let i = 0; i < LIMITS.seenChecks && !a.delivered; i++) {
      await this.wait(1000)
      if ((await seen()) || (!command && (await this.agentRow(run))?.state === 'working')) a.delivered = true
    }
    if (!a.delivered) throw Object.assign(new TakeError("the answer is not in the agent's terminal yet, and the agent does not work"), { code: 'not_delivered' })
  }

  /** Types the answer into the agent's chat (see deliver): on the owner's press the workspace it is in (`shown`) is opened
   *  first, and Orca is given a moment to show it. */
  private async type(terminalId: string, text: string, shown: string | null): Promise<{ accepted: boolean }> {
    if (shown !== null) {
      const open = await this.orca.host.call('workspace.readContext', {}).catch(() => null)
      if (open?.workspaceId !== shown) await this.orca.host.call('workspace.open', { workspaceId: shown })
    }
    for (let i = 1; ; i++) {
      try {
        return await this.orca.host.call('terminal.sendText', { terminalId, text, enter: true })
      } catch (error) {
        // Refused while the window does not show that workspace yet: nothing was typed, so it is typed again.
        if (shown === null || i >= LIMITS.openChecks || !/active worktree/.test(reason(error))) throw error
        await this.wait(500)
      }
    }
  }

  /** «Остановить»: the agent stopped, the task blocked, the issue told who stopped it and when. */
  async stop(projectId: string, number: number, login: string): Promise<TaskView> {
    return this.locked(projectId, number, async () => {
      const run = await this.get(projectId, number)
      if (!run) throw Object.assign(new Error(`this computer runs no task #${number} of the project`), { code: 'invalid_params' })
      if (run.state !== 'stopped') {
        const leader = ownership(await readIssue(this.sys, run.main, run.repo, run.number)).owner
        if (leader !== run.owner) throw Object.assign(new Error(`the task #${number} is led by ${leader ?? 'nobody'} now, not by this computer`), { code: 'conflict' })
      }
      const now = this.options.now()
      let why: string | null = null
      if (run.state !== 'stopped') {
        // The terminal the task knows, and the one a closing cut by a restart names; by its session also another.
        const sessionId = run.sessionId ?? run.closing?.sessionId ?? null
        const closed = await this.closeAgent(run, [run.terminalId, run.closing?.terminalId], sessionId)
        if (!closed.ok) why = closed.why
        else {
          leaveBehind(run, closed.terminals)
          if (!closed.found && sessionId === null && (await this.mayBeThere(run))) why = 'Orca показывает похожего агента в другом терминале'
        }
        if (run.closing?.why === 'skipped') Object.assign(run.setup as RunSetup, { closed: why === null })
      }
      // Full tests going on stop too (their terminal is the plugin's own).
      if (run.state === 'testing' && run.tests && run.tests.outcome === null && run.tests.terminalId !== null) {
        await this.orca.host.call('terminal.close', { terminalId: run.tests.terminalId }).catch(() => undefined)
      }
      const first = run.state !== 'stopped'
      run.state = 'stopped'
      run.stopped = run.stopped ?? { at: now, by: login }
      run.agentState = null
      run.goingOn = null
      run.closing = null
      await this.orca.storage.set(runKey(run.projectId, run.number), run as never)
      if (first) {
        const agent =
          why === null
            ? 'агент задачи остановлен'
            : `агента задачи остановить не удалось (${why}): закройте его терминал в рабочем месте «#${run.number} ${run.title}» сами`
        await ghOk(this.sys, run.main, [
          'issue', 'comment', String(run.number), '--repo', run.repo, '--body',
          `🤖 Остановлено кнопкой «Остановить» в панели Agent Queue: кто — ${login} (${run.owner}), когда — ${utc(run.stopped.at)}. ${agent[0].toUpperCase()}${agent.slice(1)}; задача ждёт решения — снимите метку \`agent:blocked\`, чтобы вернуть её в очередь.`
        ])
      }
      await ghOk(this.sys, run.main, ['issue', 'edit', String(run.number), '--repo', run.repo, '--add-label', LABEL_BLOCKED, '--remove-label', LABEL_ACTIVE])
      run.reason = null
      run.changedAt = this.options.now()
      await this.save(run)
      return this.viewOf(run, null)
    })
  }

  /** «Открыть агента»: Orca shows the terminal of the task's agent wherever its tab is, or the workspace it is in. */
  async openAgent(projectId: string, number: number): Promise<boolean> {
    const run = await this.get(projectId, number)
    if (!run || !run.workspaceId) return false
    const shown = async (terminalId: string): Promise<boolean> => {
      try {
        return (await this.orca.host.call('terminal.focus', { terminalId })).focused
      } catch (error) {
        this.orca.log(`terminal.focus of #${number}: ${reason(error)}`)
        return false
      }
    }
    if (run.terminalId && (await shown(run.terminalId))) return true
    const row = await this.agentRow(run).catch(() => null)
    if (row?.terminalId && row.terminalId !== run.terminalId && (await shown(row.terminalId))) return true
    await this.orca.host.call('workspace.open', { workspaceId: row?.workspaceId ?? run.workspaceId })
    return true
  }

  /** «Открыть терминал Setup» (task #108): Orca shows the terminal of the setup of the task's workspace, or the
   *  workspace when that terminal is not found. */
  async openSetup(projectId: string, number: number): Promise<boolean> {
    const run = await this.get(projectId, number)
    if (!run || !run.workspaceId) return false
    try {
      const terminal = await this.setupTerminal(run)
      if (terminal !== null && (await this.orca.host.call('terminal.focus', { terminalId: terminal })).focused) return true
    } catch (error) {
      this.orca.log(`the setup terminal of #${number}: ${reason(error)}`)
    }
    await this.orca.host.call('workspace.open', { workspaceId: run.workspaceId })
    return true
  }

  // --- the view of screen A3 -----------------------------------------------------------------------------------------

  /** A task as screen A3 shows it: from this computer's run when it runs it, otherwise from the issue's 🤖 comments. */
  async view(project: ProjectRef, issue: GhIssue | null, agentLabel: string, number: number): Promise<TaskView | null> {
    const run = await this.get(project.id, number)
    if (issue === null) return run ? this.viewOf(run, null) : null
    const owner = ownership(issueThread(issue)).owner
    if (run && (run.owner === owner || run.state === 'stopped' || run.state === 'blocked')) return this.viewOf(run, issue)
    const labels = new Set(issue.labels.map((l) => l.name))
    const reading = readThread(issue.body ?? '', issue.comments.map((c) => ({ author: c.author?.login ?? null, body: c.body ?? '', createdAt: c.createdAt })), issue.author?.login ?? null)
    const status = labels.has(LABEL_BLOCKED) ? 'waiting' : labels.has(LABEL_ACTIVE) ? 'working' : 'queued'
    // The picture was approved before the task was enqueued; the other steps of a task in progress from the kit's 🤖
    // comments, those of a queued or waiting one still to come.
    const at = status === 'working' ? STEPS.indexOf(stepOf(issue)) : STEPS.length
    const note = status === 'waiting' ? noteOf(issue.comments, issue.author?.login ?? null) : null
    const waiting: WaitingView | null =
      status === 'waiting'
        ? {
            since: note?.at ?? null,
            question: note && note.text !== '' ? { text: note.text, from: 'issue' } : null,
            route: routeOf(null, owner, await this.machine()),
            canOpen: false,
            answer: null
          }
        : null
    return {
      projectId: project.id,
      number,
      title: issue.title,
      url: issue.url,
      agent: agentLabel,
      branch: branchOf(number),
      status,
      mine: false,
      owner,
      state: null,
      steps: STEPS.map((step, i) => ({
        step,
        state: i === 0 || (i < at && status === 'working') ? 'done' : i === at ? 'active' : 'pending',
        at: i === 0 && reading.picture !== null ? (reading.pictureAt === null ? time(issue.createdAt) : time(reading.pictureAt)) : null,
        ...(i === 0 && reading.picture === null ? { noPicture: true } : {})
      })),
      report: null,
      tests: null,
      picture: reading.picture?.link ?? null,
      reason: null,
      stopped: null,
      waiting
    }
  }

  /** The view of a run of this computer. */
  viewOf(run: Run, issue: GhIssue | Thread | null): TaskView {
    const labels = issue === null ? null : new Set(issue.labels.map((l) => (typeof l === 'string' ? l : l.name)))
    const status: TaskView['status'] =
      run.state === 'merged'
        ? 'merged'
        : labels === null
          ? run.state === 'blocked' || run.state === 'stopped' || run.state === 'waiting'
            ? 'waiting'
            : 'working'
          : labels.has(LABEL_BLOCKED)
            ? 'waiting'
            : labels.has(LABEL_ACTIVE)
              ? 'working'
              : 'queued'
    const launched = run.createdAt !== null
    const fresh = run.report?.fresh === true
    const handed = run.state === 'testing' || run.state === 'merging' || run.state === 'merged'
    const tests = run.tests
    const merge = run.merge
    const reviewed = merge !== null && run.reviewed?.sha === merge.sha ? run.reviewed : null
    // Orca's setup before the agent (task #108): its own step once the agent's terminal said that it waits for it.
    const setup = run.setup ?? null
    const halt = run.state === 'blocked' ? (run.halt ?? null) : null
    const prepared = setup === null || setup.state === 'passed'
    const preparing: StepView[] =
      setup === null
        ? []
        : setup.state === 'running'
          ? [{ step: 'setup', state: run.state === 'launched' ? 'active' : 'pending', at: setup.since }]
          : setup.state === 'passed'
            ? [{ step: 'setup', state: 'done', at: setup.at }]
            : setup.state === 'skipped'
              ? [{ step: 'setup', state: 'stopped', at: setup.at, skipped: true }]
              : [{ step: 'setup', state: 'stopped', at: setup.at, code: setup.code }]
    const steps: StepView[] = [
      { step: 'picture', state: 'done', at: run.pictureAt, ...(run.picture === null ? { noPicture: true } : {}) },
      launched ? { step: 'taken', state: 'done', at: run.createdAt } : { step: 'taken', state: run.state === 'claimed' ? 'active' : 'pending', at: run.claimedAt },
      ...preparing,
      fresh || handed
        ? { step: 'code', state: 'done', at: run.report?.at ?? null, commits: run.report?.commits ?? null, ...stepWentOn(run) }
        : halt?.kind === 'first-screen'
          ? { step: 'code', state: 'stopped', at: null }
          : halt?.kind === 'skipped'
            ? { step: 'code', state: 'stopped', at: null, skipped: true }
          : { step: 'code', state: launched && prepared && run.state === 'launched' ? 'active' : 'pending', at: launched && prepared ? (setup?.at ?? run.createdAt) : null, ...stepError(run), ...stepWentOn(run) },
      run.state === 'testing' && tests
        ? { step: 'tests', state: 'active', at: tests.startedAt, sha: tests.sha }
        : (run.state === 'merging' || run.state === 'merged') && tests
          ? { step: 'tests', state: 'done', at: tests.endedAt, sha: tests.sha }
          : { step: 'tests', state: 'pending', at: null, sha: fresh ? (run.report?.sha ?? null) : null },
      run.state === 'merged' || (run.state === 'merging' && reviewed)
        ? { step: 'review', state: 'done', at: reviewed?.at ?? null }
        : { step: 'review', state: run.state === 'merging' ? 'active' : 'pending', at: run.state === 'merging' ? (merge?.startedAt ?? null) : null },
      run.state === 'merged'
        ? { step: 'merge', state: 'done', at: merge?.at ?? null, pr: merge?.pr ?? null }
        : run.state === 'merging' && reviewed
          ? { step: 'merge', state: 'active', at: reviewed.at, pr: merge?.pr ?? null }
          : { step: 'merge', state: 'pending', at: null }
    ]
    return {
      projectId: run.projectId,
      number: run.number,
      title: issue?.title ?? run.title,
      url: issue?.url ?? run.url,
      agent: run.agentLabel,
      branch: run.branch,
      launch: launchViewOf(run),
      status,
      mine: true,
      owner: run.owner,
      state: run.state,
      steps,
      report: run.report ? { fresh: run.report.fresh, sha: run.report.sha, points: run.report.points } : null,
      tests: tests ? { sha: tests.sha, state: tests.outcome ?? 'running', at: tests.endedAt ?? tests.startedAt } : null,
      picture: run.picture,
      reason: run.reason,
      stopped: run.stopped,
      halt: halt === null ? null : haltView(halt, run),
      waiting: status === 'waiting' ? waitingOf(run, issue) : null
    }
  }
}

/** «Агент делает код…» of a task whose agent stopped with an error the plugin goes on from (task #142): when, the error,
 *  and the try that comes next of how many. */
function stepError(run: Run): { error?: StepError } {
  const stall = run.stall ?? null
  if (run.state !== 'launched' || stall?.kind !== 'error') return {}
  return { error: { at: stall.at, text: stall.error, network: stall.network, attempt: Math.min((run.errorTries ?? 0) + 1, STALLS.tries), of: STALLS.tries } }
}

/** The plugin's last going on by itself over the agent's background command, of both causes (task #159), or null. */
function lastTry(run: Pick<Run, 'commandTries'>): CommandWentOn | null {
  const hung = run.commandTries?.hung ?? null
  const lost = run.commandTries?.lost ?? null
  if (lost !== null && lost >= (hung ?? 0)) return { why: 'lost', at: lost }
  return hung === null ? null : { why: 'hung', at: hung }
}

/** What the row of a task in progress and its step «Агент делает код…» both say of it — until its report is handed in or
 *  its owner answers (COUNT_ANEW) —: not while its agent stands with an error — that is what happens now (task #142). */
function wentOnOf(run: Run): CommandWentOn | null {
  return run.state !== 'launched' || run.stall?.kind === 'error' ? null : lastTry(run)
}

const stepWentOn = (run: Run): { wentOn?: CommandWentOn } => {
  const wentOn = wentOnOf(run)
  return wentOn === null ? {} : { wentOn }
}

/** The card «Задача остановлена» of a task the plugin stopped before its agent worked (task #108). */
function haltView(halt: RunHalt, run: Run): HaltView {
  // Orca skipped the setup (task #138): the workspace by the last part of its path, as Orca made it.
  if (halt.kind === 'skipped')
    return { kind: 'skipped', workspace: halt.workspace, closed: halt.closed, ...(halt.approved ? { approved: true } : {}), ...(halt.kept ? { kept: halt.kept } : {}) }
  const workspace = workspaceName(run)
  return halt.kind === 'setup' ? { kind: 'setup', code: halt.code, workspace } : { kind: 'first-screen', workspace }
}

/**
 * Screen A4 of a run of this computer that waits for its owner: the question of its agent (read from its terminal), or
 * the newest 🤖 comment of the issue — the reason of its block —, and how an answer reaches it.
 */
function waitingOf(run: Run, issue: GhIssue | Thread | null): WaitingView {
  const comments: { author: string | null; body: string; createdAt: string }[] =
    issue === null ? [] : (issue.comments as (GhIssue['comments'][number] | ThreadComment)[]).map((c) => ({ author: typeof c.author === 'string' || c.author === null ? c.author : (c.author?.login ?? null), body: c.body ?? '', createdAt: c.createdAt }))
  const author = issue === null ? null : typeof issue.author === 'string' || issue.author === null ? issue.author : (issue.author?.login ?? null)
  const note = noteOf(comments, author) ?? (run.reason ? { text: run.reason.replace(/^🤖\s*/u, ''), at: run.stopped?.at ?? 0 } : null)
  const asked = run.state === 'waiting' && run.question ? run.question : null
  // Task #142: why the plugin gave the task to its owner — its own word, or the newest 🤖 comment of the issue.
  const why = asked?.why ?? (asked === null ? (stallOf(note === null ? null : `🤖 ${note.text}`) ?? undefined) : undefined)
  const owner = issue === null ? run.owner : 'freedAt' in issue ? ownership(issue).owner : ownership(issueThread(issue)).owner
  const a = run.answer ?? null
  // Task #159: the plugin already went on by itself over the command.
  const before = why === 'command' ? lastTry(run) : null
  return {
    since: asked?.at ?? (note && note.at > 0 ? note.at : null),
    question: asked?.text ? { text: asked.text, from: 'agent' } : note && note.text !== '' ? { text: note.text, from: 'issue' } : null,
    route: routeOf(run, owner, run.owner),
    canOpen: run.workspaceId !== null,
    answer: a === null ? null : { text: a.text, stage: a.commentId === null ? 'comment' : a.delivered ? 'labels' : 'agent', error: a.error },
    ...(why ? { why } : {}),
    ...(before !== null ? { wentOnAt: before.at } : {})
  }
}

/** Whether the author of the issue wrote in it — no 🤖 comment — after the plugin's comment `text`. */
function spokeAfter(thread: Thread, text: string): boolean {
  const own = thread.comments.filter((c) => thread.author !== null && c.author === thread.author).map((c) => c.body.trim())
  const at = own.lastIndexOf(text.trim())
  return at >= 0 && own.slice(at + 1).some((body) => !body.startsWith('🤖'))
}

/** An issue as the queue lists it, read as a thread for its ownership. */
function issueThread(issue: GhIssue): { author: string | null; comments: { author: string | null; body: string }[] } {
  return {
    author: issue.author?.login ?? null,
    comments: [...issue.comments]
      .sort((a, b) => time(a.createdAt) - time(b.createdAt))
      .map((c) => ({ author: c.author?.login ?? null, body: c.body ?? '' }))
  }
}
