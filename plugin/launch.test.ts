// `orca plugin test`: the tickets of the plugin's own launches (plugin/launch.ts) — the hook agent.launch.before gives a
// launch the plugin asked for its model and effort, once, by the workspace Orca names («<project>::<path>»): the id the
// plugin called with, the path of a workspace it knows, or the project and name of one Orca is making (with Orca's
// suffix); any other launch — the owner's Claude in the same workspace afterwards, another agent, another workspace, a
// ticket past its time — runs as Orca made it. The ids and paths are invented.
import { assert, test } from 'orca/testing'
import { LAUNCH_TICKET_MS, Launches, placeOf } from './launch.ts'

const opus = { agent: 'claude', model: 'claude-opus-5-5', effort: 'high' }
const WT = '/work/wt/agent-issue-12'
const event = (over: Partial<{ agent: string; workspaceId: string | null; command: string }> = {}) => ({
  agent: 'claude',
  workspaceId: `repo-1::${WT}`,
  command: "claude --dangerously-skip-permissions -- 'the prompt'",
  ...over
})
const WITH = "claude --model claude-opus-5-5 --effort high --dangerously-skip-permissions -- 'the prompt'"

test('Orca\'s id of a worktree: «<project>::<path>»; anything else is no place', () => {
  assert.deepEqual(placeOf('repo-1::/work/wt/a'), { projectId: 'repo-1', path: '/work/wt/a' })
  assert.deepEqual(placeOf('repo-1::C:\\work\\wt\\a'), { projectId: 'repo-1', path: 'C:\\work\\wt\\a' })
  for (const id of [null, 'ws-1', '::/work/wt/a']) assert.equal(placeOf(id), null)
})

test('a launch in a workspace the plugin knows: by its path or by the id it called with; once — the owner\'s launch after it runs as Orca made it', () => {
  const launches = new Launches()
  launches.expect('task p1 #12', opus, { workspaceId: 'ws-7', path: `${WT}/` })
  assert.equal(launches.waiting('task p1 #12'), true)
  // Another agent, another workspace: not this ticket.
  assert.equal(launches.apply(event({ agent: 'codex' })), null)
  assert.equal(launches.apply(event({ workspaceId: 'repo-1::/work/wt/agent-issue-13' })), null)
  assert.equal(launches.apply(event({ workspaceId: null })), null)
  assert.equal(launches.apply(event()), WITH)
  assert.deepEqual([launches.waiting('task p1 #12'), launches.used('task p1 #12')], [false, true])
  assert.equal(launches.apply(event()), null)
  // The id the plugin called with; Windows' separators.
  launches.expect('review 1', opus, { workspaceId: 'ws-7', path: 'C:\\work\\wt\\agent-issue-12' })
  assert.equal(launches.apply(event({ workspaceId: 'repo-1::C:/work/wt/agent-issue-12' })), WITH)
  launches.expect('review 2', opus, { workspaceId: 'ws-7' })
  assert.equal(launches.apply(event({ workspaceId: 'ws-7' })), WITH)
})

test('a workspace Orca is making: its project and the name the plugin gave, or that name with Orca\'s suffix', () => {
  const launches = new Launches()
  const place = { projectId: 'repo-1', name: 'agent-issue-12' }
  launches.expect('task', opus, place)
  assert.equal(launches.apply(event({ workspaceId: 'repo-2::/work/wt/agent-issue-12' })), null)
  assert.equal(launches.apply(event({ workspaceId: 'repo-1::/work/wt/agent-issue-123' })), null)
  assert.equal(launches.apply(event({ workspaceId: 'repo-1::/work/wt/agent-issue-12-x' })), null)
  assert.equal(launches.apply(event({ workspaceId: 'repo-1::/work/wt/agent-issue-12-2' })), WITH)
  launches.expect('task', opus, place)
  assert.equal(launches.apply(event()), WITH)
})

test('a ticket lives its time; a second of the same key replaces the first; a dropped one is gone; «по умолчанию» leaves none', () => {
  let now = 1_000
  const launches = new Launches(() => now)
  launches.expect('task', opus, { path: WT })
  now += LAUNCH_TICKET_MS + 1
  assert.equal(launches.waiting('task'), false)
  assert.equal(launches.apply(event()), null)
  launches.expect('task', opus, { path: WT }, 10)
  launches.expect('task', { ...opus, effort: 'low' }, { path: WT })
  assert.equal(launches.apply(event()), "claude --model claude-opus-5-5 --effort low --dangerously-skip-permissions -- 'the prompt'")
  const drop = launches.expect('task', opus, { path: WT })
  drop()
  assert.equal(launches.apply(event()), null)
  launches.expect('task', { agent: 'claude', model: null, effort: null }, { path: WT })
  assert.equal(launches.waiting('task'), false)
  launches.expect('task', { agent: 'gemini', model: 'x', effort: 'high' }, { path: WT })
  assert.equal(launches.waiting('task'), false)
})

test('a command without the agent\'s word: the ticket taken, the command as Orca made it, the reason in the log', () => {
  const logs: string[] = []
  const launches = new Launches(Date.now, (m) => logs.push(m))
  launches.expect('task p1 #12', opus, { path: WT })
  assert.equal(launches.apply(event({ command: 'my-wrapper -- hi' })), null)
  assert.deepEqual(logs, ['the launch of task p1 #12: no claude in its command, started without its model and effort'])
  assert.equal(launches.used('task p1 #12'), true)
})
