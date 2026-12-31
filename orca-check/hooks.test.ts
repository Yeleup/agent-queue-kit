import { readFile } from 'node:fs/promises'
import { assert, test } from 'orca/testing'
import { turnOnHooks } from './hooks.mjs'
import { withHooks } from './lines.mjs'

type Answer = { ok: boolean; result?: object; error?: object }
type Row = { agent: string; state: string; skipReason?: string; errorCode?: string }

const status = (claude: Omit<Row, 'agent'> | null, enabled = true): Answer => ({
  ok: true,
  result: { enabled, statuses: [{ agent: 'codex', state: 'installed' }, ...(claude === null ? [] : [{ agent: 'claude', ...claude }])] }
})
const OFF = status({ state: 'skipped', skipReason: 'hooks_disabled' }, false)
const ON = status({ state: 'installed' })
const UNKNOWN: Answer = { ok: false, error: { code: 'invalid_argument', message: 'Unknown command: agent hooks on' } }

/** An Orca that answers `agent hooks on` with `on` and `agent hooks status` with the answers of `states`, the last one
 *  again and again; and the wait of the trial, five looks long. */
const trial = async (on: Answer, states: Answer[]) => {
  const asked: string[] = []
  const orca = async (args: string[]) => {
    asked.push(args.join(' '))
    return args[2] === 'on' ? on : states.length > 1 ? states.shift() : states[0]
  }
  const until = async (look: () => Promise<boolean>) => {
    for (let i = 0; i < 5; i++) if (await look()) return true
    return null
  }
  return { ...(await turnOnHooks(orca, until)), asked }
}

test("the trial turns Orca's agent hooks on and waits until they stand at Claude Code", async () => {
  const at = await trial(ON, [OFF, status({ state: 'not_installed' }), ON])
  assert.deepEqual([at.state, at.why], ['on', null])
  assert.deepEqual(at.asked, ['agent hooks on', 'agent hooks status', 'agent hooks status', 'agent hooks status'])
  // The answer to `on` is not believed: the state is asked after it.
  assert.equal((await trial(ON, [OFF])).state, 'off')
  // The command failed, and they stand all the same.
  assert.equal((await trial({ ok: false, error: { code: 'timeout', message: 'no answer' } }, [ON])).state, 'on')
})

test('hooks that do not stand at Claude Code: why, whatever the other agents have', async () => {
  const why = async (on: Answer, state: Answer) => (await trial(on, [state])).why
  assert.equal(await why(ON, status({ state: 'skipped', skipReason: 'cli_not_found' })), 'крючки агентов Orca у Claude не стоят (skipped, cli_not_found)')
  assert.equal(await why(ON, status({ state: 'error', errorCode: 'EACCES' })), 'крючки агентов Orca у Claude не стоят (error, EACCES)')
  assert.equal(await why(ON, status({ state: 'partial' })), 'крючки агентов Orca у Claude не стоят (partial)')
  assert.equal(await why(ON, status(null)), 'крючки агентов Orca у Claude не стоят (Orca о них не говорит)')
  // Left in the settings of Claude Code, while Orca itself has them off.
  assert.equal(await why(ON, status({ state: 'installed' }, false)), 'крючки агентов Orca у Claude не стоят (выключены в Orca)')
  assert.equal(await why(ON, { ok: false, error: { code: 'no-answer', message: 'exit 1' } }), 'крючки агентов Orca у Claude не стоят (agent hooks status: no-answer exit 1)')
  assert.equal(await why({ ok: false, error: { code: 'runtime_error', message: 'Orca is running but unavailable.' } }, OFF), 'крючки агентов Orca у Claude не стоят (agent hooks on: runtime_error Orca is running but unavailable.)')
})

test('an Orca without this command: the trial goes on as before, and line 6 blames no hooks', async () => {
  const old = await trial(UNKNOWN, [ON])
  assert.deepEqual([old.state, old.why, old.asked], ['unknown', null, ['agent hooks on']])
  // Told in words, not in JSON: orca-check/inside.mjs keeps them as the message.
  assert.equal((await trial({ ok: false, error: { code: 'no-answer', message: 'Unknown command: agent hooks on' } }, [ON])).state, 'unknown')
  assert.equal((await trial(ON, [{ ok: false, error: { code: 'invalid_argument', message: 'Unknown command: agent hooks status' } }])).state, 'unknown')
  assert.equal(withHooks('плагин не продолжил агента', old), 'плагин не продолжил агента')
})

test('the hooks are turned on before the task of the trial is made, and line 6 gets what came of it', async () => {
  const inside = await readFile(new URL('inside.mjs', import.meta.url), 'utf8')
  const [on, task] = ['await hooksOn()', 'await makeTask()'].map((what) => inside.indexOf(what))
  assert.ok(on > 0 && on < task)
  // Every ✗ of line 6 names them: the two that stop it before its end, and the end itself.
  assert.deepEqual([...inside.matchAll(/(?:stop|lines\.fail)\(6, ([\w.]+)/g)].map((m) => m[1]), ['withHooks', 'withHooks', 'end.why', 'end.why'])
  assert.match(inside, /wentOn\(\{[^\n]* hooks \}\)/)
  assert.match(inside, /follow\(lines, projectId, number, hooks\)\n/)
})
