// `orca plugin test`: the background command an agent waits for hung, or is gone (task #159). Its turn is over and the
// command goes on for over an hour: the plugin closes the agent's terminal — the command stops with it — and goes on with
// the same chat by itself, once; the second time — «Ждёт тебя». The task waits for its owner over such a command and its
// agent is no longer in Orca (Orca or the computer restarted): the plugin takes the task back to work and goes on with
// the same chat, once too. The two causes are counted apart, in the run: a restart forgets nothing; the owner's answer
// and a report handed in start the count anew. Never a second agent: a terminal that stays open, or one Orca does not
// name, means no launch. A step that fails, or a restart in the middle, gives no second attempt, agent or comment.
//
// GitHub, git and Orca are stand-ins (plugin/fixtures/stand.ts); the issues, names, sessions and messages are invented.
import { assert, test } from 'orca/testing'
import { issue } from './fixtures/github.ts'
import { fakeOrca, type FakeAgent } from './fixtures/orca.ts'
import { ASSIGNMENT, MIN, PROJECT, TITLE, bodies, codeStep, computer, ended, hangs, hungOnce, labels, leaves, live, prompts, round, runOf, shows, working, works, type Computer } from './fixtures/stand.ts'
import type { FakeGitHub } from './fixtures/github.ts'
import { LABEL_ACTIVE, LABEL_BLOCKED, LABEL_QUEUED } from './queue.ts'
import { COMMAND_MESSAGES, CONTINUE_MESSAGE, ERROR_MESSAGE, LIMITS, STALLS, commandText, runKey, stallText, type Run } from './take.ts'
import { STALL_OPENINGS, stallOf } from './waiting.ts'

const Q = LABEL_QUEUED
const A = LABEL_ACTIVE
const B = LABEL_BLOCKED
const HOUR = STALLS.commandMs
const WORKING = [Q, A].sort()
const WAITING = [Q, B].sort()
const HUNG = `🤖 Фоновая команда агента задачи шла больше часа после конца хода. Плагин один раз продолжил агента сам: рабочее место «#44 ${TITLE}».`
const LOST = `🤖 Фоновой команды агента задачи больше нет: Orca или компьютер перезапускали. Плагин сам вернул задачу в работу: рабочее место «#44 ${TITLE}».`
const HUNG_MESSAGE = COMMAND_MESSAGES.hung
const LOST_MESSAGE = COMMAND_MESSAGES.lost

const count = (gh: FakeGitHub, body: string) => bodies(gh, 44).filter((b) => b === body).length
const wentOn = (c: Computer) => c.runs.wentOnOf('p1', 44)

/** The task waits for its owner over its command: it hung, the plugin went on, it hung again. */
async function waits(options: Parameters<typeof working>[0] = {}): Promise<{ gh: FakeGitHub; c: Computer; agent: FakeAgent; first: number }> {
  const { gh, c, agent, first } = await hungOnce(options)
  await hangs(c, gh, agent)
  assert.deepEqual([labels(gh, 44), (await runOf(c)).question?.why, c.asked.count], [WAITING, 'command', 1])
  return { gh, c, agent, first }
}

/** Orca (or the computer) restarts: the plugin's storage and the workspaces stay, no agent is there. */
function restarts(gh: FakeGitHub, c: Computer): Computer {
  for (const a of [...c.o.agents]) c.o.stopAgent(a.terminalId)
  return computer(gh, c.o, c.clock, c.asked)
}

/** Two rounds, `missingMs` apart. */
async function twoRounds(c: Computer, gh: FakeGitHub): Promise<void> {
  await round(c, gh)
  c.clock.now += LIMITS.missingMs
  await round(c, gh)
}

const tryRound = (c: Computer, gh: FakeGitHub) => round(c, gh).catch(() => undefined)

// --- the command goes on for over an hour ----------------------------------------------------------------------------

test('#159: the background command goes on an hour after the turn — the plugin closes the terminal and goes on with the same chat by itself: the message in the prompt of its launch, the task in progress, no notification, one agent; the workspace not open in Orca\'s window', async () => {
  const { gh, c, agent } = await working()
  const session = agent.sessionId as string
  const end = await leaves(c, agent)
  c.clock.now = end + HOUR - 1
  await round(c, gh)
  assert.deepEqual([prompts(c), c.o.callsOf('terminal.close'), labels(gh, 44)], [[], [], WORKING])
  c.clock.now = end + HOUR
  await round(c, gh)
  assert.deepEqual(c.o.callsOf('terminal.close'), [{ terminalId: agent.terminalId }])
  assert.deepEqual(c.o.callsOf('agent.launch'), [{ workspaceId: 'ws-1', agent: 'claude', prompt: HUNG_MESSAGE }])
  const [now] = live(c)
  assert.deepEqual([live(c).length, c.o.agents.length, now.sessionId], [1, 1, session])
  assert.deepEqual(c.o.chats.get(session), [ASSIGNMENT, HUNG_MESSAGE])
  assert.deepEqual([c.o.callsOf('terminal.sendText'), c.o.callsOf('workspace.open'), c.o.focused], [[], [], null])
  assert.deepEqual([labels(gh, 44), c.asked.count, bodies(gh, 44).at(-1)], [WORKING, 0, HUNG])
  // The next rounds follow it: nothing more is started or said; a late event of the closed terminal is no word.
  await round(c, gh)
  await ended(c, agent, 'success', { command: true, at: end })
  c.clock.now += 30 * MIN
  await round(c, gh)
  assert.deepEqual([prompts(c).length, count(gh, HUNG), labels(gh, 44), (await runOf(c)).terminalId], [1, 1, WORKING, now.terminalId])
})

test('#159: a turn that failed while its command goes on — the hour, then the same chat goes on with the message about the command', async () => {
  const { gh, c, agent } = await working()
  const end = await leaves(c, agent, 'failure')
  c.clock.now = end + 30 * MIN
  await round(c, gh)
  assert.deepEqual(prompts(c), [])
  c.clock.now = end + HOUR
  await round(c, gh)
  assert.deepEqual([prompts(c), labels(gh, 44)], [[HUNG_MESSAGE], WORKING])
})

test('#159: once — the command hangs again: «Ждёт тебя» with one notification, the card says when the plugin already went on; no more launches', async () => {
  const { gh, c, first } = await waits()
  assert.deepEqual([prompts(c), live(c).length, count(gh, HUNG)], [[HUNG_MESSAGE], 1, 1])
  const last = bodies(gh, 44).at(-1)!
  assert.equal(last, stallText({ number: 44, title: TITLE, owner: (await runOf(c)).owner }, 'command', true))
  assert.ok(last.startsWith(STALL_OPENINGS.command))
  assert.doesNotMatch(last, /не останавливает/)
  const waiting = c.runs.viewOf(await runOf(c), null).waiting
  assert.deepEqual([waiting?.why, waiting?.wentOnAt, waiting?.question?.text], ['command', first, 'Полный прогон идёт в фоне, жду его конца.'])
  for (let i = 0; i < 3; i++) {
    c.clock.now += 20 * MIN
    await round(c, gh)
  }
  assert.deepEqual([prompts(c).length, c.asked.count, labels(gh, 44)], [1, 1, WAITING])
})

test('#159: Orca closes the agent\'s terminal only once its workspace is shown — shown, closed, then the same chat goes on; one agent', async () => {
  const { gh, c, agent } = await working()
  c.o.closeOnlyFocused = true
  c.o.focused = 'ws-other'
  await hangs(c, gh, agent)
  assert.deepEqual(c.o.callsOf('workspace.open'), [{ workspaceId: 'ws-1' }])
  assert.deepEqual([prompts(c), live(c).length, live(c)[0].sessionId, labels(gh, 44)], [[HUNG_MESSAGE], 1, agent.sessionId, WORKING])
})

test('#159: the terminal does not close even then — no second agent, «Ждёт тебя» at once, the attempt not spent', async () => {
  const { gh, c, agent } = await working()
  c.o.closeOnlyFocused = true
  c.o.focused = 'ws-other'
  c.o.openRefusals = 1
  await hangs(c, gh, agent)
  assert.deepEqual([prompts(c), live(c).map((a) => a.terminalId), labels(gh, 44), c.asked.count], [[], [agent.terminalId], WAITING, 1])
  assert.deepEqual([count(gh, HUNG), (await runOf(c)).commandTries?.hung ?? null, c.runs.viewOf(await runOf(c), null).waiting?.wentOnAt], [0, null, undefined])
  assert.equal(bodies(gh, 44).at(-1), stallText({ number: 44, title: TITLE, owner: (await runOf(c)).owner }, 'command', false))
})

test('#159: the agent is there and Orca does not name its terminal — nothing is closed or started, «Ждёт тебя» at once, the attempt not spent', async () => {
  const { gh, c, agent } = await working()
  agent.unnamed = true
  await hangs(c, gh, agent)
  assert.deepEqual([prompts(c), c.o.callsOf('terminal.close'), live(c).length, labels(gh, 44), c.asked.count], [[], [], 1, WAITING, 1])
  assert.deepEqual([(await runOf(c)).commandTries?.hung ?? null, count(gh, HUNG)], [null, 0])
})

test('#159: a person interrupted the turn (Esc) or cancelled it and the command goes on — an hour later and more its terminal is open, nothing started, no attempt spent, the owner not called; also when the command then ends unseen', async () => {
  for (const outcome of ['interruption', 'cancellation']) {
    const { gh, c, agent } = await working()
    await leaves(c, agent, outcome)
    for (let i = 0; i < 5; i++) {
      c.clock.now += 40 * MIN
      await round(c, gh)
    }
    agent.state = 'done'
    for (let i = 0; i < 3; i++) {
      c.clock.now += 20 * MIN
      await round(c, gh)
    }
    assert.deepEqual([prompts(c), c.o.callsOf('terminal.close'), live(c).length, labels(gh, 44), c.asked.count, (await runOf(c)).commandTries ?? null], [[], [], 1, WORKING, 0, null], outcome)
    // The agent works again: the next turn is followed as any other.
    await works(c, agent)
    await hangs(c, gh, agent)
    assert.deepEqual(prompts(c), [HUNG_MESSAGE], outcome)
  }
})

test('#159: an agent that is not Claude — a new launch with its assignment and the same message, one agent', async () => {
  const { gh, c, agent } = await working({ agent: 'codex' })
  await hangs(c, gh, agent)
  assert.deepEqual([prompts(c), live(c).length, labels(gh, 44), count(gh, HUNG)], [[`${HUNG_MESSAGE} ${ASSIGNMENT}`], 1, WORKING, 1])
  await round(c, gh)
  assert.deepEqual([prompts(c).length, (await runOf(c)).terminalId], [1, live(c)[0].terminalId])
})

test('#159: the session did not go on — its terminal closed, a new launch with the assignment and the message about the command (not of a restart); one attempt, one comment, one agent', async () => {
  const { gh, c, agent } = await working()
  c.o.lostSessions.add(agent.sessionId as string)
  const at = await hangs(c, gh, agent)
  assert.deepEqual([prompts(c), live(c).length], [[HUNG_MESSAGE], 0])
  await twoRounds(c, gh)
  assert.deepEqual(prompts(c), [HUNG_MESSAGE, `${HUNG_MESSAGE} ${ASSIGNMENT}`])
  assert.deepEqual([live(c).length, c.o.agents.length, count(gh, HUNG), (await runOf(c)).commandTries?.hung], [1, 1, 1, at])
})

test('#159: the turn that went on ends with an error — the tries of an error (1, 5, 15 minutes) with their own count; the row and the step warn of the error', async () => {
  const { gh, c, agent } = await working()
  await hangs(c, gh, agent)
  await round(c, gh)
  c.clock.now += MIN
  const at = c.clock.now
  shows(c, live(c)[0], ['⏺ Читаю лог.', '  ⎿  API Error: Connection error.'])
  await ended(c, live(c)[0], 'failure')
  const step = await codeStep(c)
  assert.deepEqual([step?.error?.attempt, step?.error?.at, step?.wentOn, await c.runs.failedOf('p1', 44), await wentOn(c)], [1, at, undefined, at, undefined])
  c.clock.now += MIN
  await round(c, gh)
  assert.deepEqual([prompts(c), (await runOf(c)).errorTries, live(c).length], [[HUNG_MESSAGE, ERROR_MESSAGE], 1, 1])
  // The error is over: the warning of the command is there again, with its own time.
  assert.equal((await wentOn(c))?.why, 'hung')
})

test('#159: a restart before the hour is up — as before: the agent goes on with the message of a restart, no attempt spent', async () => {
  const { gh, c, agent } = await working()
  await leaves(c, agent)
  c.clock.now += 20 * MIN
  const again = restarts(gh, c)
  c.clock.now += 3 * 60 * MIN
  await twoRounds(again, gh)
  assert.deepEqual([prompts(again), labels(gh, 44), (await runOf(again)).commandTries ?? null, await wentOn(again)], [[CONTINUE_MESSAGE], WORKING, null, undefined])
  assert.deepEqual([count(gh, HUNG), count(gh, LOST)], [0, 0])
})

test('#159: the command hangs with the report ready — the plugin goes on with the agent and says so, until the agent ends its turn and hands the report in', async () => {
  const { gh, c, agent } = await working()
  const head = await reports(c, gh)
  await hangs(c, gh, agent)
  await round(c, gh)
  assert.deepEqual([prompts(c), labels(gh, 44), (await runOf(c)).report?.fresh, (await wentOn(c))?.why], [[HUNG_MESSAGE], WORKING, true, 'hung'])
  c.clock.now += MIN
  await ended(c, live(c)[0], 'success')
  assert.deepEqual([(await runOf(c)).handed?.sha, await wentOn(c)], [head, undefined])
})

test('#159: a person interrupted the turn, then Orca restarted and the agent goes on as before: its next turn, ended unseen without a report, is no interrupted one — 15 minutes later the task goes to its owner', async () => {
  const { gh, c, agent } = await working()
  await ended(c, agent, 'interruption')
  const again = restarts(gh, c)
  await twoRounds(again, gh)
  assert.deepEqual(prompts(again), [CONTINUE_MESSAGE])
  await round(again, gh)
  live(again)[0].state = 'done'
  await round(again, gh)
  again.clock.now += 16 * MIN
  await round(again, gh)
  assert.deepEqual([(await runOf(again)).question?.why, labels(gh, 44)], ['idle', WAITING])
})

// --- the command is gone while the task waits -------------------------------------------------------------------------

test('#159: the task waits over its command and its agent is gone from Orca — two checks 30 seconds apart, then the task goes back to work (in progress on before blocked off), one comment, the same chat with the message; no notification', async () => {
  const { gh, c } = await waits()
  const session = (await runOf(c)).sessionId as string
  const again = restarts(gh, c)
  c.clock.now += 15 * 60 * MIN
  await round(again, gh)
  c.clock.now += LIMITS.missingMs - 1
  await round(again, gh)
  assert.deepEqual([prompts(again).length, labels(gh, 44)], [1, WAITING])
  const calls = gh.calls.length
  c.clock.now += 1
  await round(again, gh)
  const edits = gh.calls.slice(calls).filter((a) => a[0] === 'issue' && a[1] === 'edit').map((a) => a.slice(5))
  assert.deepEqual(edits, [['--add-label', A], ['--remove-label', B]])
  assert.deepEqual([labels(gh, 44), bodies(gh, 44).at(-1), count(gh, LOST)], [WORKING, LOST, 1])
  assert.deepEqual([prompts(again).at(-1), live(again).length, live(again)[0].sessionId], [LOST_MESSAGE, 1, session])
  assert.deepEqual(again.o.chats.get(session)?.slice(-1), [LOST_MESSAGE])
  assert.deepEqual([again.o.callsOf('agent.resume'), again.o.callsOf('terminal.sendText'), again.asked.count], [[], [], 1])
  assert.deepEqual([(await runOf(again)).state, await wentOn(again)], ['launched', { why: 'lost', at: c.clock.now }])
  for (let i = 0; i < 3; i++) await twoRounds(again, gh)
  assert.deepEqual([prompts(again).length, count(gh, LOST)], [2, 1])
})

test('#159: a task that waits since 0.3.18 — its record has none of the new fields — goes on the same way', async () => {
  const { gh, c } = await waits()
  const key = runKey('p1', 44)
  const old = structuredClone(c.o.storage.get(key)) as Partial<Run>
  for (const field of ['commandTries', 'goingOn', 'interrupted'] as const) delete old[field]
  c.o.storage.set(key, old)
  const again = restarts(gh, c)
  await twoRounds(again, gh)
  assert.deepEqual([prompts(again).at(-1), labels(gh, 44), count(gh, LOST), live(again).length], [LOST_MESSAGE, WORKING, 1, 1])
})

test('#159: gone a second time while it waits — the attempt is spent: the task waits for its owner; the attempt of a hung command is counted apart', async () => {
  const { gh, c, first } = await waits()
  let now = restarts(gh, c)
  await twoRounds(now, gh)
  const lost = c.clock.now
  assert.deepEqual((await runOf(now)).commandTries, { hung: first, lost })
  await round(now, gh)
  await works(now, live(now)[0])
  await hangs(now, gh, live(now)[0])
  assert.deepEqual([labels(gh, 44), now.asked.count, c.runs.viewOf(await runOf(now), null).waiting?.wentOnAt], [WAITING, 2, lost])
  now = restarts(gh, now)
  for (let i = 0; i < 4; i++) await twoRounds(now, gh)
  assert.deepEqual([prompts(now), labels(gh, 44), live(now).length, count(gh, LOST)], [[HUNG_MESSAGE, LOST_MESSAGE], WAITING, 0, 1])
})

test('#159: the agent is there, its workspace is gone, or Orca does not list its agents — the task waits as before', async () => {
  const { gh, c, agent } = await waits()
  for (let i = 0; i < 3; i++) await twoRounds(c, gh)
  agent.state = 'done'
  await twoRounds(c, gh)
  assert.deepEqual([prompts(c).length, labels(gh, 44)], [1, WAITING])
  const again = restarts(gh, c)
  await round(again, gh)
  c.o.workspaces.length = 0
  for (let i = 0; i < 3; i++) await twoRounds(again, gh)
  assert.deepEqual([prompts(again).length, labels(gh, 44), count(gh, LOST), again.o.callsOf('workspace.create').length], [1, WAITING, 0, 1])
})

test('#159: seen again between the checks — the 30 seconds start anew', async () => {
  const { gh, c, agent } = await waits()
  c.o.stopAgent(agent.terminalId)
  await round(c, gh)
  c.o.agents.push(agent)
  c.clock.now += LIMITS.missingMs
  await round(c, gh)
  c.o.stopAgent(agent.terminalId)
  await round(c, gh)
  assert.deepEqual([prompts(c).length, labels(gh, 44)], [1, WAITING])
})

test('#159: an answer of the owner is on its way — the plugin does not go on by itself: the agent gets that answer only, once', async () => {
  const { gh, c } = await waits()
  const again = restarts(gh, c)
  await round(again, gh)
  c.clock.now += LIMITS.missingMs
  c.o.typing = 'refused'
  const text = 'Прогон завис: останови его и запусти только тесты письма.'
  const outcome = await again.runs.answer(PROJECT, { repo: 'acme/my-shop', number: 44, text, login: 'owner' })
  assert.equal(outcome.done, false)
  c.o.typing = 'shows'
  c.o.focused = 'ws-1'
  for (let i = 0; i < 3; i++) await twoRounds(again, gh)
  assert.deepEqual([prompts(again).length, count(gh, LOST), labels(gh, 44), live(again).length], [1, 0, WORKING, 1])
  assert.deepEqual([again.o.messages.map((m) => m.text), count(gh, text)], [[text], 1])
})

test('#159: «Задач одновременно» 1 — the task the plugin took back holds the place in the same round: the next task of the queue is not taken', async () => {
  const { gh, c } = await waits({ max: 1 })
  gh.issues.push(issue(45, 'Печать накладной', [Q]))
  const again = restarts(gh, c)
  // Its place is free while it waits; another computer's rule aside, nothing takes #45 before the round of the return.
  gh.issues.at(-1)!.labels = []
  await round(again, gh)
  gh.issues.at(-1)!.labels = [{ name: Q }]
  c.clock.now += LIMITS.missingMs
  await round(again, gh)
  assert.deepEqual([labels(gh, 44), labels(gh, 45), again.o.callsOf('workspace.create').length], [WORKING, [Q], 1])
  await round(again, gh)
  assert.deepEqual(labels(gh, 45), [Q])
})

// --- the count -----------------------------------------------------------------------------------------------------------

test('#159: the count starts anew after the owner\'s answer from the panel, and in the agent\'s chat; the warning goes with it', async () => {
  for (const how of ['panel', 'chat']) {
    const { gh, c, agent } = await waits()
    if (how === 'panel') {
      c.o.focused = 'ws-1'
      assert.equal((await c.runs.answer(PROJECT, { repo: 'acme/my-shop', number: 44, text: 'Продолжай.', login: 'owner' })).done, true)
    } else await works(c, agent)
    assert.deepEqual([labels(gh, 44), (await runOf(c)).commandTries ?? null, await wentOn(c), (await codeStep(c))?.wentOn], [WORKING, null, undefined, undefined], how)
    await works(c, agent)
    await hangs(c, gh, agent)
    assert.deepEqual([prompts(c), labels(gh, 44)], [[HUNG_MESSAGE, HUNG_MESSAGE], WORKING], how)
  }
})

/** The agent writes the report of its self-check about the head of its branch. */
const reports = async (c: Computer, gh: FakeGitHub): Promise<string> => {
  const head = 'a'.repeat(40)
  const path = (await runOf(c)).path as string
  gh.git!.heads[path] = head
  gh.git!.pushed['agent/issue-44'] = head
  gh.files[`${path}/.git/agent-queue/report.json`] = JSON.stringify({ issue: 44, sha: head, points: [{ text: 'работает', met: true, evidence: 'тест' }] })
  return head
}

test('#159: the count starts anew once a fresh report is handed in; a report not handed in yet changes nothing', async () => {
  const { gh, c, agent } = await working()
  await hangs(c, gh, agent)
  await round(c, gh)
  assert.equal((await wentOn(c))?.why, 'hung')
  const head = await reports(c, gh)
  c.clock.now += MIN
  await round(c, gh)
  assert.deepEqual([(await runOf(c)).report?.fresh, (await wentOn(c))?.why, (await codeStep(c))?.wentOn?.why], [true, 'hung', 'hung'])
  await ended(c, live(c)[0], 'success')
  const run = await runOf(c)
  assert.deepEqual([run.handed?.sha, run.commandTries ?? null, await wentOn(c)], [head, null, undefined])
})

test('#159: «Остановить» after the plugin went on, or while the task waits — nothing goes on by itself', async () => {
  const { gh, c } = await waits()
  await c.runs.stop('p1', 44, 'owner')
  for (let i = 0; i < 4; i++) await twoRounds(c, gh)
  assert.deepEqual([prompts(c).length, (await runOf(c)).state, labels(gh, 44)], [1, 'stopped', WAITING])
})

test('#159: a task another computer leads is not touched — its command, its wait', async () => {
  const { gh, c } = await waits()
  const other = computer(gh, fakeOrca({ root: '/work/other' }), c.clock)
  for (let i = 0; i < 3; i++) await twoRounds(other, gh)
  assert.deepEqual([other.o.callsOf('agent.launch'), other.o.callsOf('terminal.close'), labels(gh, 44)], [[], [], WAITING])
  // This computer's own record of a task another one took over: left alone too.
  const again = restarts(gh, c)
  gh.issues[0].comments.push({ author: { login: 'owner' }, body: '🤖 Взял в работу (plugin:zzzzzzzz)', createdAt: '2026-12-21T09:00:00Z' })
  for (let i = 0; i < 3; i++) await twoRounds(again, gh)
  assert.deepEqual([prompts(again).length, count(gh, LOST), labels(gh, 44)], [1, 0, WAITING])
})

// --- a step that fails, a restart in the middle -----------------------------------------------------------------------

const BREAKS: [string, (gh: FakeGitHub, c: Computer) => void][] = [
  ['the issue is not read', (gh) => gh.failNext('api graphql', 1)],
  ['the comment is refused', (gh) => gh.failNext('issue comment', 1)],
  ['the comment is posted, its answer lost', (gh) => gh.loseNext('issue comment', 1)],
  ['the launch fails', (_, c) => void (c.o.launchFails = { made: false })],
  ['the agent is started, the answer lost', (_, c) => void (c.o.launchFails = { made: true })]
]
const LABEL_BREAKS: typeof BREAKS = [
  ['in progress is not put on', (gh) => gh.failNext('issue edit 44 --repo acme/my-shop --add-label', 1)],
  ['in progress is put on, the answer lost', (gh) => gh.loseNext('issue edit 44 --repo acme/my-shop --add-label', 1)],
  ['blocked is not taken off', (gh) => gh.failNext('issue edit 44 --repo acme/my-shop --remove-label', 1)],
  ['blocked is taken off, the answer lost', (gh) => gh.loseNext('issue edit 44 --repo acme/my-shop --remove-label', 1)]
]

test('#159: a step of going on after a hung command fails, with a restart of the plugin after it or without — one attempt, one comment, one agent, in the same chat', async () => {
  for (const restarted of [false, true]) {
    for (const [name, breaks] of BREAKS) {
      const { gh, c, agent } = await working()
      const session = agent.sessionId as string
      const end = await leaves(c, agent)
      c.clock.now = end + HOUR
      breaks(gh, c)
      await tryRound(c, gh)
      const now = restarted ? computer(gh, c.o, c.clock, c.asked) : c
      for (let i = 0; i < 4; i++) await twoRounds(now, gh)
      const label = `${name}${restarted ? ', restarted' : ''}`
      assert.deepEqual([labels(gh, 44), count(gh, HUNG), live(now).length, now.asked.count], [WORKING, 1, 1, 0], label)
      assert.deepEqual([now.o.chats.get(session), (await runOf(now)).goingOn ?? null], [[ASSIGNMENT, HUNG_MESSAGE], null], label)
      await works(now, live(now)[0])
      await hangs(now, gh, live(now)[0])
      assert.deepEqual([labels(gh, 44), now.asked.count, count(gh, HUNG)], [WAITING, 1, 1], label)
    }
  }
})

test('#159: a step of taking the task back fails, with a restart of the plugin after it or without — one attempt, one comment, one agent, in the same chat', async () => {
  for (const restarted of [false, true]) {
    for (const [name, breaks] of [...BREAKS, ...LABEL_BREAKS]) {
      const { gh, c } = await waits()
      const session = (await runOf(c)).sessionId as string
      let now = restarts(gh, c)
      await round(now, gh)
      c.clock.now += LIMITS.missingMs
      breaks(gh, now)
      await tryRound(now, gh)
      if (restarted) now = computer(gh, now.o, now.clock, now.asked)
      for (let i = 0; i < 4; i++) await twoRounds(now, gh)
      const label = `${name}${restarted ? ', restarted' : ''}`
      assert.deepEqual([labels(gh, 44), count(gh, LOST), live(now).length, now.asked.count], [WORKING, 1, 1, 1], label)
      assert.deepEqual([now.o.chats.get(session), (await runOf(now)).goingOn ?? null], [[ASSIGNMENT, HUNG_MESSAGE, LOST_MESSAGE], null], label)
    }
  }
})

test('#159: a restart of Orca right after the terminal was closed — the plugin goes on with the same chat once, the same attempt', async () => {
  const { gh, c, agent } = await working()
  const session = agent.sessionId as string
  await leaves(c, agent)
  c.clock.now += HOUR
  c.o.launchFails = { made: false }
  await tryRound(c, gh)
  const again = restarts(gh, c)
  c.clock.now += 9 * 60 * MIN
  for (let i = 0; i < 3; i++) await twoRounds(again, gh)
  assert.deepEqual([again.o.chats.get(session), live(again).length, count(gh, HUNG), labels(gh, 44)], [[ASSIGNMENT, HUNG_MESSAGE], 1, 1, WORKING])
})

test('#159: the owner answers while taking the task back stopped halfway — the answer only: no message of the plugin, no comment of it', async () => {
  const { gh, c } = await waits()
  const again = restarts(gh, c)
  await round(again, gh)
  c.clock.now += LIMITS.missingMs
  gh.failNext('issue edit 44 --repo acme/my-shop --remove-label', 1)
  await tryRound(again, gh)
  c.o.focused = 'ws-1'
  const outcome = await again.runs.answer(PROJECT, { repo: 'acme/my-shop', number: 44, text: 'Продолжай без прогона.', login: 'owner' })
  assert.equal(outcome.done, true)
  for (let i = 0; i < 3; i++) await twoRounds(again, gh)
  assert.deepEqual([prompts(again).length, count(gh, LOST), labels(gh, 44), again.o.messages.length, (await runOf(again)).commandTries ?? null], [1, 0, WORKING, 1, null])
})

// --- the texts -----------------------------------------------------------------------------------------------------------

test('#159: the message asks the agent to look at what is left, stop only its own, find where it got stuck, limit the time and keep the log out of a temporary folder; no restart is told of a hung command', () => {
  for (const message of [HUNG_MESSAGE, LOST_MESSAGE]) {
    assert.match(message, /^Agent Queue plugin: /)
    assert.match(message, /processes, containers, browsers/)
    assert.match(message, /stop only what this task started/)
    assert.match(message, /where it got stuck/)
    assert.match(message, /limit its time/)
    assert.match(message, /git directory of this workspace, not in a temporary folder/)
    assert.match(message, /ask again and wait/)
    assert.match(message, /write the self-check report about the head of the branch and end your turn/)
    assert.match(message, /report is there already, just end your turn/)
    assert.doesNotMatch(message, /[\n"$`\\]/)
  }
  assert.match(HUNG_MESSAGE, /over an hour.*closed your terminal/)
  assert.doesNotMatch(HUNG_MESSAGE, /restarted/)
  assert.match(LOST_MESSAGE, /Orca or the computer was restarted.*is gone/)
})

test('#159: the comments — never the command or the agent\'s words, and never read as a reason of «Ждёт тебя»; that one no longer says the command is not stopped', () => {
  const run = { number: 44, title: TITLE, owner: 'plugin:abcd1234' }
  assert.deepEqual([commandText(run, 'hung'), commandText(run, 'lost')], [HUNG, LOST])
  for (const body of [HUNG, LOST]) assert.equal(stallOf(body), null)
  for (const tried of [true, false]) {
    const body = stallText(run, 'command', tried)
    assert.equal(stallOf(body), 'command')
    assert.doesNotMatch(body, /не останавливает/)
    assert.equal(/уже продолжал агента сам/.test(body), tried)
  }
})
