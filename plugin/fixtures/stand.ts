// The stand of an agent that stands while its task is in progress (plugin/stall.test.ts — task #142 —, plugin/command.test.ts
// — task #159): one computer with Orca and the plugin on a stand-in GitHub (plugin/fixtures/github.ts,
// plugin/fixtures/orca.ts), a clock the test moves, the task #44 «Письмо о доставке» taken with its agent at work, and
// Orca's events of that agent with its `mainAgent` as `agent.status.changed` carries it. The issues, names, sessions and
// messages are invented. Orca never loads this file: no entry of orca-plugin.json imports it.
import { assert } from 'orca/testing'
import { join } from 'node:path'
import { configOf, fakeGit, fakeGitHub, issue, type FakeGitHub } from './github.ts'
import { fakeOrca, mainOf, type FakeAgent, type FakeOrca } from './orca.ts'
import { LABEL_QUEUED, mayTakeNew, type GhIssue } from '../queue.ts'
import { Runs, STALLS, type Run } from '../take.ts'

export const MAIN = '/work/my-shop'
export const PROJECT = { id: 'p1', name: 'my-shop', path: MAIN }
export const NOW = Date.parse('2026-12-20T09:00:00Z')
export const MIN = 60_000
export const TITLE = 'Письмо о доставке'

/** The assignment of the task #44, as the prompt of its launch. */
export const ASSIGNMENT = `Ты агент задачи #44 очереди этого проекта (плагин Agent Queue). Прочитай файл ${join(MAIN, '.git', 'agent-queue', 'issue-44', 'task.md')} и сделай задачу, как он говорит: это всё твоё задание.`
/** The input box under an agent's last message, as its terminal draws it. */
export const INPUT = [`╭${'─'.repeat(42)}╮`, '│ >                                        │', `╰${'─'.repeat(42)}╯`]

/** GitHub with these issues of my-shop, a project of the plugin: its agent and «Задач одновременно». */
export function github(issues: GhIssue[], options: { agent?: string; max?: number | null } = {}): FakeGitHub {
  const config = configOf('plugin', { plugin: { queue: 'plugin', agent: options.agent ?? 'claude', max_in_progress: options.max ?? null } })
  const gh = fakeGitHub({ files: { [`${MAIN}/.agent-queue/config.json`]: config } })
  gh.git = fakeGit({ [MAIN]: config })
  gh.issues = issues
  return gh
}

/** `waiting.each`: what happens while the plugin waits (its `wait`): by default nothing, no time passes. */
export type Computer = { o: FakeOrca; runs: Runs; clock: { now: number }; asked: { count: number }; waiting: { each: ((ms: number) => void) | null } }

/** One computer with Orca and the plugin on the shared GitHub (`o`: the Orca it runs in — after a restart of Orca, the
 *  same one with its storage; `asked`: the tasks given to their owner); Orca runs every launch through the plugin's hook. */
export function computer(gh: FakeGitHub, o: FakeOrca = fakeOrca(), clock = { now: NOW }, asked = { count: 0 }): Computer {
  const waiting: Computer['waiting'] = { each: null }
  const runs = new Runs(o.orca, gh.sys, {
    now: () => clock.now,
    fetch: async () => ({ status: 404, text: async () => '' }),
    changed: () => undefined,
    wait: async (ms) => waiting.each?.(ms),
    asked: () => void asked.count++
  })
  o.mains = [mainOf('p1', MAIN, 'my-shop')]
  o.branch = (projectId, name) => runs.branchFor(projectId, name)
  o.launchHook = (event) => runs.launches.apply(event)
  return { o, runs, clock, asked, waiting }
}

const readOf = (gh: FakeGitHub, at: number) => ({
  issues: gh.issues.filter((i) => !gh.closed.has(i.number)),
  states: {} as Record<number, string>,
  login: gh.login,
  at
})
/** A round of the worker: it comes only after the queue was read from GitHub — a copy of the issues as they were then. */
export const round = (c: Computer, gh: FakeGitHub) => c.runs.round(PROJECT, structuredClone(readOf(gh, c.clock.now)), () => mayTakeNew(gh.sys, c.o.orca.storage, PROJECT))
export const labels = (gh: FakeGitHub, n: number) => gh.issues.find((i) => i.number === n)!.labels.map((l) => l.name).sort()
export const bodies = (gh: FakeGitHub, n: number) => gh.thread(n).map((c) => c.body)
export const runOf = async (c: Computer) => (await c.runs.get('p1', 44)) as Run
export const live = (c: Computer): FakeAgent[] => c.o.agents.filter((a) => a.workspaceId === 'ws-1' && a.listed !== false && !a.exited)
export const prompts = (c: Computer) => c.o.callsOf('agent.launch').map((p) => p.prompt)
/** The tabs of the main checkout where Orca's CLI closed the terminal of the task's agent (task #163). */
export const closingTabs = (c: Computer) => c.o.terminals.filter((t) => t.workspaceId === 'ws-main' && t.sent.some((line) => line.includes('orca terminal close')))
/** The terminals of agents the plugin asked Orca to close itself (`terminal.close`), those tabs aside. */
export const closedAgents = (c: Computer) => c.o.callsOf('terminal.close').map((p) => p.terminalId).filter((id) => !closingTabs(c).some((t) => t.id === id))
export const codeStep = async (c: Computer) => c.runs.viewOf(await runOf(c), null).steps.find((s) => s.step === 'code')

/** The task #44 taken, its agent started and seen at work; Orca's window shows no workspace. */
export async function working(options: { agent?: string; max?: number | null; more?: GhIssue[] } = {}): Promise<{ gh: FakeGitHub; c: Computer; agent: FakeAgent }> {
  const gh = github([issue(44, TITLE, [LABEL_QUEUED]), ...(options.more ?? [])], options)
  const c = computer(gh)
  assert.equal(await round(c, gh), true)
  await round(c, gh)
  c.o.focused = null
  return { gh, c, agent: c.o.agents[0] }
}

/** The agent's terminal shows its last message (and the error its turn ended with) over its input box. */
export function shows(c: Computer, a: FakeAgent, lines: string[]): void {
  c.o.screens.set(a.terminalId, [...lines, ...INPUT])
}

/** Orca's event: the agent's turn ended at `at` with `outcome`; `command` — its background command goes on (Orca's state
 *  of the agent stays «working»). */
export async function ended(c: Computer, a: FakeAgent, outcome: string, options: { command?: boolean; at?: number } = {}): Promise<void> {
  Object.assign(a, { state: options.command ? 'working' : 'done', late: 0, since: options.at ?? c.clock.now })
  await c.runs.status({
    workspaceId: 'ws-1',
    terminalId: a.terminalId,
    sessionId: a.sessionId as string,
    state: a.state,
    mainAgent: { state: 'done', outcome, stateStartedAt: options.at ?? c.clock.now }
  })
}

/** Orca's event: the agent itself works again. */
export async function works(c: Computer, a: FakeAgent): Promise<void> {
  Object.assign(a, { state: 'working', late: 0, since: c.clock.now })
  await c.runs.status({ workspaceId: 'ws-1', terminalId: a.terminalId, sessionId: a.sessionId as string, state: 'working', mainAgent: { state: 'working', stateStartedAt: c.clock.now } })
}

/** The agent ended its turn now and its background command goes on (task #159); answers the end of the turn. */
export async function leaves(c: Computer, a: FakeAgent, outcome = 'success'): Promise<number> {
  c.clock.now += 1000
  shows(c, a, ['⏺ Полный прогон идёт в фоне, жду его конца.'])
  const at = c.clock.now
  await ended(c, a, outcome, { command: true, at })
  return at
}

/** The command of the agent's turn hangs for an hour: the round after it; answers its time. */
export async function hangs(c: Computer, gh: FakeGitHub, a: FakeAgent): Promise<number> {
  const end = await leaves(c, a)
  c.clock.now = end + STALLS.commandMs
  await round(c, gh)
  return c.clock.now
}

/** The task #44 at work after its background command hung once: the plugin went on with it by itself (task #159), and its
 *  agent (`agent`) works in the same chat; `first`: when. */
export async function hungOnce(options: Parameters<typeof working>[0] = {}): Promise<{ gh: FakeGitHub; c: Computer; agent: FakeAgent; first: number }> {
  const { gh, c, agent } = await working(options)
  const first = await hangs(c, gh, agent)
  await round(c, gh)
  c.clock.now += 1000
  await works(c, live(c)[0])
  return { gh, c, agent: live(c)[0], first }
}
