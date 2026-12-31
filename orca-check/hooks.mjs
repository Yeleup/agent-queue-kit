// Orca's agent hooks in the trial (task #169). By them Orca knows the conversation of an agent, and after a lost
// connection the plugin goes on with the same one: line 6. The profile of a trial is always new, and since Orca 1.4.329
// a new profile has them off until its setup wizard is closed — which nobody does here. So the trial turns them on
// itself, as they stand at the owner.
import { oneLine } from './sys.mjs'

/** Whether Orca says it has no such command: an older one. */
const unknown = (answer) => answer?.ok === false && /Unknown command/.test(answer.error?.message ?? '')
const refusal = (command, answer) => `${command}: ${oneLine([answer?.error?.code, answer?.error?.message].filter(Boolean).join(' ')) || 'нет ответа'}`

/** What there is instead of the hooks at Claude Code, the agent of the trial, by the answer of `orca agent hooks status`;
 *  null — they stand. `enabled` alone tells of all the agents together: the row of Claude decides. */
function missing(status) {
  if (status?.ok !== true) return refusal('agent hooks status', status)
  const claude = status.result?.statuses?.find((s) => s.agent === 'claude')
  if (claude === undefined) return 'Orca о них не говорит'
  if (claude.state !== 'installed') return [claude.state, claude.skipReason ?? claude.errorCode].filter(Boolean).join(', ')
  return status.result.enabled === false ? 'выключены в Orca' : null
}

/**
 * Turns the hooks on and waits until they stand. `orca` runs Orca's CLI and gives its answer; `until` asks again until
 * the look is true, or the time is over. `state`: `on`; `off` — with `why`, the cause line 6 names when it is ✗;
 * `unknown` — this Orca has no such command, and the trial goes on as before. `answers` — what Orca said, for the logs.
 */
export async function turnOnHooks(orca, until) {
  const on = await orca(['agent', 'hooks', 'on'])
  if (unknown(on)) return { state: 'unknown', why: null, answers: { on } }
  let status = null
  await until(async () => {
    status = await orca(['agent', 'hooks', 'status'])
    return unknown(status) || missing(status) === null
  })
  const answers = { on, status }
  if (unknown(status)) return { state: 'unknown', why: null, answers }
  const what = missing(status)
  if (what === null) return { state: 'on', why: null, answers }
  return { state: 'off', why: `крючки агентов Orca у Claude не стоят (${on?.ok === true ? what : refusal('agent hooks on', on)})`, answers }
}
