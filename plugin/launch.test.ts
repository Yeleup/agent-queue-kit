// `orca plugin test`: the tickets of the plugin's own launches (plugin/launch.ts) — the hook agent.launch.before gives a
// launch the plugin asked for its model and effort, once, by the workspace Orca names («<project>::<path>»): the id the
// plugin called with, the path of a workspace it knows, or the project and name of one Orca is making (with Orca's
// suffix); any other launch — the owner's Claude in the same workspace afterwards, another agent, another workspace, a
// ticket past its time — runs as Orca made it. A new workspace with a setup script: Orca's wrapper that waits for the
// setup (the agent's command in its environment) gets the plugin's wrapper, whose bash script puts the flags into that
// command — run here by bash itself on Linux and macOS. A launch that continues the agent's session (task #117): Claude's
// `--resume <session>` with the model and effort, a command it cannot go into refused. The ids and paths are invented.
import { assert, test } from 'orca/testing'
import { spawnSync } from 'node:child_process'
import { LAUNCH_TICKET_MS, Launches, ORCA_SETUP_WRAPPER, PLUGIN_SETUP_WRAPPER, STARTUP_SCRIPT, changeOf, placeOf, type LaunchEvent } from './launch.ts'

const opus = { agent: 'claude', model: 'claude-opus-5-5', effort: 'high' }
const WT = '/work/wt/agent-issue-12'
const event = (over: Partial<{ agent: string; workspaceId: string | null; command: string }> = {}) => ({
  agent: 'claude',
  workspaceId: `repo-1::${WT}`,
  command: "claude --dangerously-skip-permissions -- 'the prompt'",
  ...over
})
const WITH = "claude --model claude-opus-5-5 --effort high --dangerously-skip-permissions -- 'the prompt'"
/** The command the hook gives a launch (null: as Orca made it); a command changed in place adds nothing to the env, and
 *  the launch is not refused. */
const commandOf = (launches: Launches, e: LaunchEvent): string | null => {
  const change = launches.apply(e)
  if (change === null) return null
  assert.ok('command' in change, JSON.stringify(change))
  assert.deepEqual(change.env, {})
  return change.command
}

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
  assert.equal(commandOf(launches, event({ agent: 'codex' })), null)
  assert.equal(commandOf(launches, event({ workspaceId: 'repo-1::/work/wt/agent-issue-13' })), null)
  assert.equal(commandOf(launches, event({ workspaceId: null })), null)
  assert.equal(commandOf(launches, event()), WITH)
  assert.deepEqual([launches.waiting('task p1 #12'), launches.used('task p1 #12')], [false, true])
  assert.equal(commandOf(launches, event()), null)
  // The id the plugin called with; Windows' separators.
  launches.expect('review 1', opus, { workspaceId: 'ws-7', path: 'C:\\work\\wt\\agent-issue-12' })
  assert.equal(commandOf(launches, event({ workspaceId: 'repo-1::C:/work/wt/agent-issue-12' })), WITH)
  launches.expect('review 2', opus, { workspaceId: 'ws-7' })
  assert.equal(commandOf(launches, event({ workspaceId: 'ws-7' })), WITH)
})

test('a workspace Orca is making: its project and the name the plugin gave, or that name with Orca\'s suffix', () => {
  const launches = new Launches()
  const place = { projectId: 'repo-1', name: 'agent-issue-12' }
  launches.expect('task', opus, place)
  assert.equal(commandOf(launches, event({ workspaceId: 'repo-2::/work/wt/agent-issue-12' })), null)
  assert.equal(commandOf(launches, event({ workspaceId: 'repo-1::/work/wt/agent-issue-123' })), null)
  assert.equal(commandOf(launches, event({ workspaceId: 'repo-1::/work/wt/agent-issue-12-x' })), null)
  assert.equal(commandOf(launches, event({ workspaceId: 'repo-1::/work/wt/agent-issue-12-2' })), WITH)
  launches.expect('task', opus, place)
  assert.equal(commandOf(launches, event()), WITH)
})

test('a ticket lives its time; a second of the same key replaces the first; a dropped one is gone; «по умолчанию» leaves none', () => {
  let now = 1_000
  const launches = new Launches(() => now)
  launches.expect('task', opus, { path: WT })
  now += LAUNCH_TICKET_MS + 1
  assert.equal(launches.waiting('task'), false)
  assert.equal(commandOf(launches, event()), null)
  launches.expect('task', opus, { path: WT }, 10)
  launches.expect('task', { ...opus, effort: 'low' }, { path: WT })
  assert.equal(commandOf(launches, event()), "claude --model claude-opus-5-5 --effort low --dangerously-skip-permissions -- 'the prompt'")
  const drop = launches.expect('task', opus, { path: WT })
  drop()
  assert.equal(commandOf(launches, event()), null)
  launches.expect('task', { agent: 'claude', model: null, effort: null }, { path: WT })
  assert.equal(launches.waiting('task'), false)
  launches.expect('task', { agent: 'gemini', model: 'x', effort: 'high' }, { path: WT })
  assert.equal(launches.waiting('task'), false)
})

test('a command without the agent\'s word: the ticket taken, the command as Orca made it, the reason in the log', () => {
  const logs: string[] = []
  const launches = new Launches(Date.now, (m) => logs.push(m))
  launches.expect('task p1 #12', opus, { path: WT })
  assert.equal(commandOf(launches, event({ command: 'my-wrapper -- hi' })), null)
  assert.deepEqual(logs, ['the launch of task p1 #12: no claude in its command (my-wrapper -- hi), started without its model and effort'])
  assert.equal(launches.used('task p1 #12'), true)
})

// --- a launch that continues the agent's session (task #117) ---------------------------------------------------------

const SESSION = 'a1b2c3d4-0000-4000-8000-123456789abc'
const PLAIN = { agent: 'claude', model: null, effort: null }

test('#117: a launch that continues the session — `--resume <session>` right after claude, before the model and effort; without a choice the session alone; once', () => {
  const launches = new Launches()
  launches.expect('task p1 #12', opus, { workspaceId: 'ws-7', path: WT }, LAUNCH_TICKET_MS, SESSION)
  assert.equal(commandOf(launches, event()), `claude --resume ${SESSION} --model claude-opus-5-5 --effort high --dangerously-skip-permissions -- 'the prompt'`)
  assert.equal(commandOf(launches, event()), null)
  launches.expect('task p1 #12', PLAIN, { path: WT }, LAUNCH_TICKET_MS, SESSION)
  assert.equal(launches.waiting('task p1 #12'), true)
  assert.equal(commandOf(launches, event()), `claude --resume ${SESSION} --dangerously-skip-permissions -- 'the prompt'`)
  // Orca's wrapper of a workspace's setup: the session goes into the flags of the plugin's wrapper.
  assert.equal(changeOf(ORCA_SETUP_WRAPPER, PLAIN, SESSION)?.env.AGENT_QUEUE_FLAGS, `--resume ${SESSION}`)
})

test('#117: a command without claude cannot continue the session — the launch is refused, the reason in the log (a new Claude with only the message would not know its task)', () => {
  const logs: string[] = []
  const launches = new Launches(Date.now, (m) => logs.push(m))
  launches.expect('task p1 #12', opus, { path: WT }, LAUNCH_TICKET_MS, SESSION)
  const answer = launches.apply(event({ command: 'my-wrapper -- hi' }))
  assert.ok(answer !== null && 'deny' in answer, JSON.stringify(answer))
  assert.match(answer.deny, /^Agent Queue: the command of this launch does not start claude/)
  assert.deepEqual(logs, [`the launch of task p1 #12: no claude in its command (my-wrapper -- hi), its session ${SESSION} cannot go on there: refused`])
  assert.equal(launches.used('task p1 #12'), true)
})

test('#117: only Claude continues its session in a launch, and only a session id that is one word for a shell; Codex keeps its choice', () => {
  const launches = new Launches()
  for (const [choice, session] of [
    [{ agent: 'codex', model: null, effort: null }, SESSION],
    [{ agent: 'gemini', model: null, effort: null }, SESSION],
    [PLAIN, 'x; rm -rf ~'],
    [PLAIN, "it's"],
    [PLAIN, '-r'],
    [PLAIN, '']
  ] as const) {
    launches.expect('task', choice, { path: WT }, LAUNCH_TICKET_MS, session)
    assert.equal(launches.waiting('task'), false, `${choice.agent} ${session}`)
  }
  launches.expect('task', { agent: 'codex', model: 'demo-model-2.1', effort: 'low' }, { path: WT }, LAUNCH_TICKET_MS, SESSION)
  assert.equal(commandOf(launches, event({ agent: 'codex', command: "codex --yolo -- 'hi'" })), "codex -m demo-model-2.1 -c model_reasoning_effort=low --yolo -- 'hi'")
})

// --- Orca's wrapper of a workspace's setup (seen on the real Orca, task #104) ---------------------------------------

test('Orca\'s wrapper of a workspace\'s setup: the plugin\'s wrapper, its script and the flags in the environment; never for another wrapper', () => {
  assert.deepEqual(changeOf(ORCA_SETUP_WRAPPER, opus), {
    command: PLUGIN_SETUP_WRAPPER,
    env: { AGENT_QUEUE_STARTUP: STARTUP_SCRIPT, AGENT_QUEUE_FLAGS: '--model claude-opus-5-5 --effort high', AGENT_QUEUE_AGENT: 'claude' }
  })
  assert.deepEqual(changeOf(ORCA_SETUP_WRAPPER, { agent: 'codex', model: 'demo-model-2.1', effort: 'low' })?.env.AGENT_QUEUE_FLAGS, '-m demo-model-2.1 -c model_reasoning_effort=low')
  // Nothing to add, another agent, Orca's wrapper on Windows, another command: as Orca made it.
  assert.equal(changeOf(ORCA_SETUP_WRAPPER, { agent: 'claude', model: null, effort: null }), null)
  assert.equal(changeOf(ORCA_SETUP_WRAPPER, { agent: 'gemini', model: 'm', effort: 'high' }), null)
  assert.equal(changeOf('powershell.exe -NoProfile -NonInteractive -EncodedCommand JABvAHIAYwBh', opus), null)
  assert.equal(changeOf(`${ORCA_SETUP_WRAPPER}; rm -rf ~`, opus), null)
  // Through the tickets: the launch of the task's new workspace.
  const launches = new Launches()
  launches.expect('task', opus, { projectId: 'repo-1', name: 'agent-issue-12' })
  const change = launches.apply(event({ command: ORCA_SETUP_WRAPPER }))
  assert.equal(change !== null && 'command' in change ? change.command : null, PLUGIN_SETUP_WRAPPER)
})

/** The environment every terminal of Orca has: PATH and HOME. Started without HOME, bash on a macOS runner of GitHub
 *  Actions wrote «Error: $HOME must be set to run brew.» to stderr before the script. */
const BASE_ENV = { PATH: process.env.PATH ?? '', HOME: process.env.HOME ?? '' }

/** The plugin's wrapper as a shell runs it: the environment of the launch, Orca's script stood in by printing the agent's
 *  command it would run, and what the script wrote to stderr. */
function runWrapper(startup: string, flags: string, agent = 'claude'): { out: string; err: string; code: number | null } {
  const run = spawnSync('bash', ['-c', PLUGIN_SETUP_WRAPPER.slice("bash -c '".length, -1)], {
    env: {
      ...BASE_ENV,
      AGENT_QUEUE_STARTUP: STARTUP_SCRIPT,
      AGENT_QUEUE_FLAGS: flags,
      AGENT_QUEUE_AGENT: agent,
      ORCA_SEQUENCED_STARTUP_COMMAND: startup,
      ORCA_SEQUENCED_STARTUP_SCRIPT: 'printf "%s|%s" "$ORCA_SEQUENCED_STARTUP_COMMAND" "${AGENT_QUEUE_FLAGS-unset}"; exit 7'
    },
    encoding: 'utf8'
  })
  return { out: run.stdout, err: run.stderr, code: run.status }
}

test('the script of the plugin\'s wrapper (bash): the flags right after the agent\'s program, before Orca\'s own arguments and the prompt; then Orca\'s script, its exit code', { skip: process.platform === 'win32' && 'bash is not the shell of Orca\'s wrapper on Windows' }, () => {
  const orcaCommand = "claude '--mcp-config=/home/u/.config/orca/mcp terminal.json' '--dangerously-skip-permissions' '--' 'Ты агент задачи #12: --model nothing; $(id) `id`'"
  const ran = runWrapper(orcaCommand, '--model claude-opus-5-5 --effort high')
  assert.equal(ran.code, 7)
  assert.equal(ran.out, `claude --model claude-opus-5-5 --effort high '--mcp-config=/home/u/.config/orca/mcp terminal.json' '--dangerously-skip-permissions' '--' 'Ты агент задачи #12: --model nothing; $(id) \`id\`'|unset`)
  assert.equal(ran.err, '')
  // A path or quotes around the program; Codex.
  assert.equal(runWrapper("/home/u/.local/bin/claude '--' 'hi'", '--effort low').out, "/home/u/.local/bin/claude --effort low '--' 'hi'|unset")
  assert.equal(runWrapper("'codex' '--yolo' 'hi'", '-m demo-model-2.1 -c model_reasoning_effort=low', 'codex').out, "'codex' -m demo-model-2.1 -c model_reasoning_effort=low '--yolo' 'hi'|unset")
  // Another program first, or no command: as Orca made it, and a line on stderr.
  const other = runWrapper("my-wrapper claude '--' 'hi'", '--effort low')
  assert.equal(other.out, "my-wrapper claude '--' 'hi'|unset")
  assert.match(other.err, /^Agent Queue: the agent's command does not start with claude; it starts without the model and effort of the project's settings\.\n$/)
  assert.equal(runWrapper('', '--effort low').out, '|unset')
})

test('the plugin\'s wrapper without the environment the hook added (bash): Orca\'s own script, as without the plugin', { skip: process.platform === 'win32' && 'bash is not the shell of Orca\'s wrapper on Windows' }, () => {
  const run = spawnSync('bash', ['-c', PLUGIN_SETUP_WRAPPER.slice("bash -c '".length, -1)], {
    env: { ...BASE_ENV, ORCA_SEQUENCED_STARTUP_COMMAND: "claude '--' 'hi'", ORCA_SEQUENCED_STARTUP_SCRIPT: 'printf "%s" "$ORCA_SEQUENCED_STARTUP_COMMAND"' },
    encoding: 'utf8'
  })
  assert.deepEqual([run.stdout, run.stderr, run.status], ["claude '--' 'hi'", '', 0])
  assert.equal(PLUGIN_SETUP_WRAPPER, 'bash -c \'eval "${AGENT_QUEUE_STARTUP:-$ORCA_SEQUENCED_STARTUP_SCRIPT}"\'')
})
