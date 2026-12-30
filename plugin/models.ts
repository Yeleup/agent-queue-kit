// The models and efforts the form offers for an agent — «агент › модель › effort» of «Делает задачи» and «Сверяет задачу
// с картиной» —, and how a launch of the plugin's own carries them: the flags put into the agent's command by the hook
// `agent.launch.before` (plugin/launch.ts). Pure functions, no Orca and no Node, but `readModels`, which reads the
// file through Sys.
//
// Only Claude and Codex take a model and an effort: Claude by its own list (Claude Code: `--model <id>`, `--effort
// <level>`), Codex by the list Codex keeps on this computer ($CODEX_HOME/models_cache.json, `~/.codex` by default:
// `-m <slug>`, `-c model_reasoning_effort=<effort>`). Every other agent runs with its own settings («по умолчанию»).
//
// A value of the config goes into a shell command (the hook's `command` is a line a shell runs): a model is letters,
// digits and . _ - : / with a letter or digit first, an effort lowercase latin letters — never a space, a quote or
// anything else a shell reads. A value that is not so adds nothing to the command.
//
// A launch of the plugin's own may also continue the agent's session, its prompt the session's next message (task
// #117: the agent gone without its report goes on in its chat): only Claude (Claude Code: `--resume <session>`, the same
// session id), and only a session id that is one word for a shell (Claude Code's are UUIDs).
import type { Sys } from './sys.ts'

/** A model of the form's list: its id as the agent takes it, and the name the panel shows. */
export type ModelChoice = { id: string; label: string }

/** The models and efforts of an agent the form offers besides «по умолчанию». */
export type ModelOptions = { models: ModelChoice[]; efforts: string[] }

/** What an agent is launched with: the agent of Orca, its model and effort; null — the agent's own setting. */
export type Choice = { agent: string; model: string | null; effort: string | null }

/** The id of an agent of Orca, as `plugin.agent` holds it. */
export const AGENT_PATTERN = /^[a-z0-9][a-z0-9-]*$/
/** A model: `claude-opus-5-5`, `vendor/model-9:beta`, a model not in this computer's list — no space, no shell character. */
export const MODEL_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._:/-]{0,127}$/
/** An effort: a word of lowercase latin letters. */
export const EFFORT_PATTERN = /^[a-z]{1,32}$/

export const CLAUDE_MODELS: readonly ModelChoice[] = [
  { id: 'claude-fable-5-2', label: 'Fable 5.2' },
  { id: 'claude-opus-5-5', label: 'Opus 5.5' },
  { id: 'claude-sonnet-5-5', label: 'Sonnet 5.5' },
  { id: 'claude-haiku-5-5', label: 'Haiku 5.5' }
]
export const CLAUDE_EFFORTS: readonly string[] = ['low', 'medium', 'high', 'xhigh', 'max']

/** The agents whose model and effort the plugin sets. */
export const TUNED_AGENTS: readonly string[] = ['claude', 'codex']

/** The review's agent when the config names none (`plugin.review` missing). */
export const REVIEW_DEFAULT: Choice = { agent: 'codex', model: null, effort: null }
/** Who asks the questions of an ordinary day (#161): Claude, by its own settings; with the model and effort of the review
 *  when the review's agent is Claude. */
export const ASK_DEFAULT: Choice = { agent: 'claude', model: null, effort: null }

/**
 * The models of Codex from the text of its models_cache.json: those it lists (`visibility` «list») with their names and
 * efforts, in its order; no models when there is no file or it does not read.
 */
export function codexModels(text: string | null): ModelOptions {
  const none: ModelOptions = { models: [], efforts: [] }
  if (text === null) return none
  let data: unknown
  try {
    data = JSON.parse(text)
  } catch {
    return none
  }
  const list = (data as { models?: unknown } | null)?.models
  if (!Array.isArray(list)) return none
  const models: ModelChoice[] = []
  const efforts: string[] = []
  for (const m of list as { slug?: unknown; display_name?: unknown; visibility?: unknown; supported_reasoning_levels?: unknown }[]) {
    if (m === null || typeof m !== 'object' || m.visibility !== 'list') continue
    if (typeof m.slug !== 'string' || !MODEL_PATTERN.test(m.slug) || models.some((x) => x.id === m.slug)) continue
    const name = typeof m.display_name === 'string' && m.display_name.trim() !== '' ? m.display_name.trim() : m.slug
    models.push({ id: m.slug, label: name })
    for (const level of Array.isArray(m.supported_reasoning_levels) ? m.supported_reasoning_levels : []) {
      const effort = (level as { effort?: unknown } | null)?.effort
      if (typeof effort === 'string' && EFFORT_PATTERN.test(effort) && !efforts.includes(effort)) efforts.push(effort)
    }
  }
  return { models, efforts }
}

/** The path of Codex's list of models on this computer: $CODEX_HOME, else ~/.codex. */
export function codexCachePath(env: Record<string, string | undefined>): string | null {
  const home = env.HOME ?? env.USERPROFILE
  const dir = env.CODEX_HOME?.trim() || (home ? `${home.replace(/[\\/]+$/, '')}/.codex` : '')
  return dir ? `${dir.replace(/[\\/]+$/, '')}/models_cache.json` : null
}

/** The models of each agent the form offers: Claude's list, and Codex's of this computer (none when it is not there). */
export async function readModels(sys: Sys, env: Record<string, string | undefined>): Promise<Record<string, ModelOptions>> {
  const path = codexCachePath(env)
  const codex = codexModels(path === null ? null : await sys.readText(path).catch(() => null))
  return {
    claude: { models: [...CLAUDE_MODELS], efforts: [...CLAUDE_EFFORTS] },
    codex
  }
}

/** The name the panel shows for a model: its name in the agent's list, else the id as it is. */
export function modelLabel(agent: string, model: string, lists: Record<string, ModelOptions> = {}): string {
  const list = lists[agent]?.models ?? (agent === 'claude' ? CLAUDE_MODELS : [])
  return list.find((m) => m.id === model)?.label ?? model
}

/** «Claude · Opus 5.5 · high»: the agent as the panel names it, then the model and the effort chosen; the agent alone
 *  without a choice. */
export function choiceLine(agentLabel: string, choice: Choice, lists: Record<string, ModelOptions> = {}): string {
  const parts = [agentLabel]
  if (choice.model !== null) parts.push(modelLabel(choice.agent, choice.model, lists))
  if (choice.effort !== null) parts.push(choice.effort)
  return parts.join(' · ')
}

/** A choice with what the agent cannot take dropped: a model or an effort only for Claude and Codex, and only a value
 *  a shell reads as one word. */
export function tuned(choice: Choice): Choice {
  if (!TUNED_AGENTS.includes(choice.agent)) return { agent: choice.agent, model: null, effort: null }
  return {
    agent: choice.agent,
    model: choice.model !== null && MODEL_PATTERN.test(choice.model) ? choice.model : null,
    effort: choice.effort !== null && EFFORT_PATTERN.test(choice.effort) ? choice.effort : null
  }
}

/** The flags that give an agent its model and effort. */
export function flagsOf(choice: Choice): string[] {
  const c = tuned(choice)
  if (c.agent === 'claude') return [...(c.model ? ['--model', c.model] : []), ...(c.effort ? ['--effort', c.effort] : [])]
  if (c.agent === 'codex') return [...(c.model ? ['-m', c.model] : []), ...(c.effort ? ['-c', `model_reasoning_effort=${c.effort}`] : [])]
  return []
}

/** A session id the plugin puts into a command: letters, digits, `-` and `_`, a letter or digit first. */
export const SESSION_PATTERN = /^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$/

/** The flag of an agent's CLI that continues its session in a new launch, the launch's prompt its next message. */
const CONTINUE_FLAGS: Record<string, string> = { claude: '--resume' }

/** Whether the plugin can continue a session of this agent at all, once its id is known (Claude only). */
export const continues = (agent: string): boolean => CONTINUE_FLAGS[agent] !== undefined

/** Whether a launch of the plugin's own can continue this session of the agent, with its prompt as the next message. */
export const continuable = (agent: string, sessionId: string | null): boolean =>
  sessionId !== null && continues(agent) && SESSION_PATTERN.test(sessionId)

/** The flags that continue a session (`--resume <session>`); none when the agent cannot, or for no session. */
export function continueFlags(agent: string, sessionId: string | null): string[] {
  return continuable(agent, sessionId) ? [CONTINUE_FLAGS[agent], sessionId as string] : []
}

/** The executables of an agent's CLI, as a command names them. */
const EXECUTABLES: Record<string, string> = { claude: 'claude', codex: 'codex' }

/** The name of the program that runs an agent's CLI (`claude`, `codex`); undefined for an agent the plugin does not tune. */
export const executableOf = (agent: string): string | undefined => EXECUTABLES[agent]

/** The words of a shell command with where each ends in the text: quotes ('…', "…" with \ escapes) kept in a word. */
function words(command: string): { word: string; end: number }[] {
  const out: { word: string; end: number }[] = []
  let i = 0
  while (i < command.length) {
    while (i < command.length && /\s/.test(command[i])) i++
    if (i >= command.length) break
    let word = ''
    while (i < command.length && !/\s/.test(command[i])) {
      const c = command[i]
      if (c === "'") {
        const close = command.indexOf("'", i + 1)
        const stop = close < 0 ? command.length : close
        word += command.slice(i + 1, stop)
        i = stop + 1
      } else if (c === '"') {
        i++
        while (i < command.length && command[i] !== '"') {
          if (command[i] === '\\' && i + 1 < command.length) i++
          word += command[i]
          i++
        }
        i++
      } else {
        word += c
        i++
      }
    }
    out.push({ word, end: Math.min(i, command.length) })
  }
  return out
}

/** The name of a program a word names: its last path part, lowercase, without .exe, .cmd, .bat, .ps1, .js; none for
 *  an option (`--mcp-config=…`) or a variable set before the program (`NAME=…`). */
const programName = (word: string): string =>
  word.startsWith('-') || /^[A-Za-z_][A-Za-z0-9_]*=/.test(word)
    ? ''
    : (word.split(/[\\/]/).pop() ?? '').toLowerCase().replace(/\.(exe|cmd|bat|ps1|js|mjs|cjs)$/, '')

/**
 * The command of an agent's launch with its model and effort — and the session it continues, when given: the flags
 * right after the word that runs the agent's CLI (`claude`, `/home/u/.local/bin/claude`, `& 'C:\…\codex.cmd'`), before
 * its own arguments and the prompt; null when there is nothing to add or no word runs the CLI (the command stays as
 * Orca made it).
 */
export function withChoice(command: string, choice: Choice, sessionId: string | null = null): string | null {
  const flags = [...continueFlags(choice.agent, sessionId), ...flagsOf(choice)]
  const exe = EXECUTABLES[choice.agent]
  if (flags.length === 0 || exe === undefined) return null
  const at = words(command).find((w) => programName(w.word) === exe)
  if (!at) return null
  return `${command.slice(0, at.end)} ${flags.join(' ')}${command.slice(at.end)}`
}
