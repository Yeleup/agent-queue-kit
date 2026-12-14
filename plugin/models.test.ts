// `orca plugin test`: the model and effort of a launch of the plugin's own (plugin/models.ts) — the flags of Claude and
// Codex, put into the command Orca made right after the word that runs the agent, never into its prompt; nothing for any
// other agent or for a value a shell would read otherwise; the line the panel shows («Claude · Opus 5.5 · high»). The
// commands and paths are invented.
import { assert, test } from 'orca/testing'
import { CLAUDE_MODELS, choiceLine, flagsOf, modelLabel, tuned, withChoice } from './models.ts'

const opus = { agent: 'claude', model: 'claude-opus-5-5', effort: 'high' }
const codex = { agent: 'codex', model: 'demo-model-2.1', effort: 'low' }

test('the flags: Claude --model and --effort, Codex -m and -c model_reasoning_effort; only those chosen; none for another agent', () => {
  assert.deepEqual(flagsOf(opus), ['--model', 'claude-opus-5-5', '--effort', 'high'])
  assert.deepEqual(flagsOf({ ...opus, effort: null }), ['--model', 'claude-opus-5-5'])
  assert.deepEqual(flagsOf({ ...opus, model: null }), ['--effort', 'high'])
  assert.deepEqual(flagsOf(codex), ['-m', 'demo-model-2.1', '-c', 'model_reasoning_effort=low'])
  assert.deepEqual(flagsOf({ agent: 'gemini', model: 'some-model', effort: 'high' }), [])
  assert.deepEqual(flagsOf({ agent: 'claude', model: null, effort: null }), [])
})

test('a value a shell would read otherwise adds nothing: spaces, quotes, ; & $ ` | and capitals of an effort', () => {
  for (const model of ['opus; rm -rf ~', "opus' --x", 'opus $(id)', 'opus`id`', 'a|b', '-x', '', ' opus']) {
    assert.equal(tuned({ agent: 'claude', model, effort: null }).model, null, model)
  }
  for (const effort of ['High', 'high;', 'hi gh', '1', '']) assert.equal(tuned({ agent: 'codex', model: null, effort }).effort, null, effort)
  // A model not in the list is kept as it is: versions, dots, a vendor's slash and a tag.
  for (const model of ['demo-model-2.1', 'vendor/model-9:beta', 'claude-opus-5-5']) {
    assert.equal(tuned({ agent: 'codex', model, effort: null }).model, model)
  }
  assert.deepEqual(tuned({ agent: 'gemini', model: 'x', effort: 'high' }), { agent: 'gemini', model: null, effort: null })
})

test('withChoice: the flags right after the word that runs the agent — before its own options, the separator and the prompt', () => {
  const prompt = "'Ты агент задачи #12: --model nothing here'"
  assert.equal(
    withChoice(`claude --mcp-config=/tmp/mcp.json --dangerously-skip-permissions -- ${prompt}`, opus),
    `claude --model claude-opus-5-5 --effort high --mcp-config=/tmp/mcp.json --dangerously-skip-permissions -- ${prompt}`
  )
  // A path to the CLI, a variable set before it, a quoted path with spaces, PowerShell's & and .cmd.
  assert.equal(withChoice('/home/u/.local/bin/claude -- hi', opus), '/home/u/.local/bin/claude --model claude-opus-5-5 --effort high -- hi')
  assert.equal(withChoice('ORCA_X=1 claude -- hi', opus), 'ORCA_X=1 claude --model claude-opus-5-5 --effort high -- hi')
  assert.equal(withChoice("'/opt/my tools/claude' -- hi", opus), "'/opt/my tools/claude' --model claude-opus-5-5 --effort high -- hi")
  assert.equal(
    withChoice("& 'C:\\Users\\u\\AppData\\Roaming\\npm\\codex.cmd' --yolo 'prompt'", codex),
    "& 'C:\\Users\\u\\AppData\\Roaming\\npm\\codex.cmd' -m demo-model-2.1 -c model_reasoning_effort=low --yolo 'prompt'"
  )
  assert.equal(withChoice('codex exec "the prompt"', codex), 'codex -m demo-model-2.1 -c model_reasoning_effort=low exec "the prompt"')
  // An option that names the agent is not the agent: «--claude» or «--agent=claude».
  assert.equal(withChoice('npx --agent=claude claude -- hi', opus), 'npx --agent=claude claude --model claude-opus-5-5 --effort high -- hi')
})

test('withChoice: null — the command as Orca made it — when nothing is chosen, for another agent, or no word runs the agent', () => {
  assert.equal(withChoice('claude -- hi', { agent: 'claude', model: null, effort: null }), null)
  assert.equal(withChoice('gemini -- hi', { agent: 'gemini', model: 'm', effort: 'high' }), null)
  assert.equal(withChoice('my-wrapper --run -- hi', opus), null)
  assert.equal(withChoice("echo 'claude'", { ...opus, agent: 'codex' }), null)
  assert.equal(withChoice('claude -- hi', { ...opus, model: 'opus && curl x', effort: null }), null)
})

test('the line the panel shows: «Claude · Opus 5.5 · high», a model not in the list as it is, the agent alone without a choice', () => {
  assert.equal(choiceLine('Claude', opus), 'Claude · Opus 5.5 · high')
  assert.equal(choiceLine('Claude', { ...opus, effort: null }), 'Claude · Opus 5.5')
  assert.equal(choiceLine('Codex', codex, { codex: { models: [{ id: 'demo-model-2.1', label: 'Demo 2.1' }], efforts: ['low'] } }), 'Codex · Demo 2.1 · low')
  assert.equal(choiceLine('Codex', { agent: 'codex', model: 'vendor/model-9:beta', effort: null }), 'Codex · vendor/model-9:beta')
  assert.equal(choiceLine('Claude', { agent: 'claude', model: null, effort: null }), 'Claude')
  assert.deepEqual(CLAUDE_MODELS.map((m) => modelLabel('claude', m.id)), ['Fable 5.2', 'Opus 5.5', 'Sonnet 5.5', 'Haiku 5.5'])
})
