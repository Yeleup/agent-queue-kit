#!/usr/bin/env node
// The commands of the checker of new Orca versions (README, «Проверка новой Orca»; its agent follows
// orca-check/checker.md). Everything that must not depend on an agent's memory is here: the reason for a run, one check
// at a time, which plugin the trial runs, what goes into the queue at once, what was refused, the words of the answers.
//
//   reason                    why the checker should run now — the precheck of the automation: 0 — there is a reason,
//                             1 — none, 2 — GitHub or Orca did not answer (the next try is an hour later)
//   begin                     begins the check: prints what to do in it, the open tasks of the queue, the refused ideas
//   trial                     runs the trial of the check and remembers what it found
//   plan FILE                 the findings (orca-check/findings.mjs): what goes into the queue at once and what is asked
//   enqueued N                the repair of `plan` is in the queue as task N
//   shown LINK ID [EXPIRY]    the page of the check is published
//   answer                    the answer for the owner; the check is over, what waits for the owner holds nobody
//   reply PAGE N ANSWER       the owner's answer to question N of a page: approve, changes or refuse
//   queued PAGE N ISSUE       the approved question N is in the queue
//   revise PAGE N FILE        «Есть правки»: a new page with this question alone, worded anew
//   released VERSION          the tag of a repair is pushed; `asked` — the release waits for the owner's word
//   installed                 the released version stands at the owner: the last answer
//   end WHY                   the check ends without a result
import { createHash } from 'node:crypto'
import { spawn } from 'node:child_process'
import { existsSync } from 'node:fs'
import { mkdir, readFile, rm, writeFile } from 'node:fs/promises'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { decide, readFindings } from './findings.mjs'
import { green, passed, readResult, total } from './lines.mjs'
import { RELEASES, compareVersions, versionsOf } from './releases.mjs'
import { answerOf, draftOf, installedText, itemsOf, noticeOf, notTestedText, pageOf, questionsOf, quoted, repairTask } from './report.mjs'
import { answered, change, dropLock, notTested, pluginOf, readLock, readState, reasonOf, repairTested, stateDir, takeLock, tested, waitsOn, without, writeState } from './state.mjs'
import { oneLine, orcaCli, run } from './sys.mjs'

const HERE = dirname(fileURLToPath(import.meta.url))
export const KIT_REPO = 'Yeleup/agent-queue-kit'
const PLUGIN = 'yeleup.agent-queue'
const CATALOG = 'stablyai/orca-community-plugins'
const MIRROR = 'https://github.com/stablyai/orca-community-mirror.git'

/** GitHub or Orca did not answer: nothing is known, nothing is changed. */
export class NoAnswer extends Error {}
/** The command does not fit the check as it stands. */
class Refused extends Error {}

/** What the commands reach outside: replaced by the tests. */
export const outside = (env = process.env) => ({ run: (file, args, options) => run(file, args, { env, ...options }), cli: orcaCli(env), now: Date.now, dir: stateDir(env), trial, env })

// --- what GitHub and Orca say ----------------------------------------------------------------------------------------

/** A precheck has 60 seconds for everything: at most two questions one after the other, the rest beside them. */
const SECONDS = 25

async function ask(deps, what, file, args) {
  const r = await deps.run(file, args, { seconds: SECONDS })
  if (r.code !== 0) throw new NoAnswer(`${what} не ответил: ${oneLine(r.stderr || r.stdout) || `код ${r.code}`}`)
  return r.stdout
}

const json = (what, text) => {
  try {
    return JSON.parse(text)
  } catch {
    throw new NoAnswer(`${what}: ответ не прочитать`)
  }
}

/** The version of the plugin that stands in the owner's Orca; null — it does not stand there. */
async function installed(deps) {
  const list = json('Orca', await ask(deps, 'Orca', deps.cli, ['plugin', 'list', '--json']))
  if (!Array.isArray(list.result?.plugins)) throw new NoAnswer('Orca: в ответе нет списка плагинов')
  return list.result.plugins.find((p) => p.pluginKey === PLUGIN)?.version ?? null
}

async function taskOf(deps, issue) {
  const [state, pulls] = await Promise.all([
    ask(deps, 'GitHub', 'gh', ['issue', 'view', String(issue), '-R', KIT_REPO, '--json', 'state', '--jq', '.state']),
    ask(deps, 'GitHub', 'gh', ['pr', 'list', '-R', KIT_REPO, '--head', `agent/issue-${issue}`, '--state', 'merged', '--json', 'mergeCommit,mergedAt'])
  ])
  const pull = json('GitHub', pulls).sort((a, b) => Date.parse(b.mergedAt) - Date.parse(a.mergedAt))[0]
  if (!pull) return { state: state.trim() === 'OPEN' ? 'open' : 'closed' }
  const commit = pull.mergeCommit.oid
  const manifest = await ask(deps, 'GitHub', 'gh', ['api', '-H', 'Accept: application/vnd.github.raw', `repos/${KIT_REPO}/contents/orca-plugin.json?ref=${commit}`])
  return { state: 'merged', commit, version: json('GitHub', manifest).version }
}

/** What the catalog gives, and whether from its mirror (README, «Выпуск версии», step 4). */
async function catalogOf(deps) {
  const catalog = json('GitHub', await ask(deps, 'GitHub', 'gh', ['api', '-H', 'Accept: application/vnd.github.raw', `repos/${CATALOG}/contents/orca-catalog.json`]))
  const source = catalog.plugins?.find((p) => p.id === PLUGIN)?.source
  const version = /([0-9]+\.[0-9]+\.[0-9]+)$/.exec(source?.ref ?? '')?.[1]
  return version ? { version, mirror: source.url === MIRROR } : null
}

export async function worldOf(deps, state) {
  const [releases, version, tasks, catalog] = await Promise.all([
    ask(deps, 'GitHub', 'gh', ['api', RELEASES]),
    installed(deps),
    Promise.all(state.repairs.map(async (r) => [r.issue, await taskOf(deps, r.issue)])),
    state.repairs.some((r) => r.released !== null) ? catalogOf(deps) : null
  ])
  return { orca: versionsOf(json('GitHub', releases), process.arch), installed: version, tasks: Object.fromEntries(tasks), catalog }
}

/** The open tasks of the plugin's queue: what they hold is neither proposed nor enqueued again. */
async function openTasks(deps) {
  return json('GitHub', await ask(deps, 'GitHub', 'gh', ['issue', 'list', '-R', KIT_REPO, '--state', 'open', '--limit', '200', '--json', 'number,title']))
}

/** The names of the owner's other projects: they never go into a task or onto a page. */
async function projectNames(deps) {
  const list = json('Orca', await ask(deps, 'Orca', deps.cli, ['repo', 'list', '--json']))
  return (list.result?.repos ?? []).map((r) => r.displayName).filter((n) => typeof n === 'string' && !/^(agent-queue|orca)/i.test(n))
}

// --- the check that goes on ------------------------------------------------------------------------------------------

const checkFile = (deps) => join(deps.dir, 'check.json')
const readCheck = async (deps) => {
  const text = await readFile(checkFile(deps), 'utf8').catch(() => null)
  if (text === null || (await readLock(deps.dir, deps.now())) === null) throw new Refused('проверка не идёт: начни её командой begin')
  return JSON.parse(text)
}
const writeCheck = (deps, check) => writeFile(checkFile(deps), `${JSON.stringify(check, null, 2)}\n`, { mode: 0o600 })
const over = async (deps) => {
  await rm(checkFile(deps), { force: true })
  await dropLock(deps.dir)
}

/** Runs the trial as a program of its own: its lines go to the checker as they come. */
function trial({ orca, plugin, out, logs }) {
  return new Promise((done) => {
    const child = spawn(process.execPath, [join(HERE, 'probe.mjs'), '--orca', orca, '--plugin', plugin, '--out', out, '--logs', logs], { stdio: ['ignore', 'inherit', 'inherit'] })
    child.on('error', () => done(1))
    child.on('close', done)
  })
}

const NEXT = 'Попробую снова через час.'

const why = (reason) =>
  ({
    orca: `вышла Orca ${reason.orca} — агент проверяет`,
    merged: `починка ${reason.issues?.map((n) => `#${n}`).join(', ')} влита${reason.tested ? ', проба прошла — выпуск' : ' — проба на коммите слияния'}`,
    install: `каталог отдаёт плагин ${reason.version} — обновить Orca владельца`,
    installed: `плагин ${reason.version} стоит у владельца — сказать «можно ставить»`
  })[reason.kind]

// --- the commands ----------------------------------------------------------------------------------------------------

export const commands = {
  /** The precheck: reads, changes nothing. */
  async reason(deps, say) {
    if ((await readLock(deps.dir, deps.now())) !== null) return say('проверка уже идёт — агент не запускался'), 1
    const state = await readState(deps.dir)
    const world = await worldOf(deps, state)
    const reason = reasonOf(state, world, deps.now())
    if (reason === null) return say('нового нет — агент не запускался'), 1
    if (pluginOf(reason, world.installed) === null) return say('плагина Agent Queue в Orca владельца нет — проверять нечего'), 1
    say(why(reason))
    return 0
  },

  async begin(deps, say) {
    const state = await readState(deps.dir)
    const world = await worldOf(deps, state)
    // Asked again: «Run now» starts the agent without the precheck.
    const reason = reasonOf(state, world, deps.now())
    if (reason === null) return say('Повода нет: новой Orca и влитой починки нет. Закончи ход словами «Нового нет».'), 1
    const plugin = pluginOf(reason, world.installed)
    if (plugin === null) return say('Плагина Agent Queue в Orca владельца нет: проверять нечего.'), 1
    const open = await openTasks(deps)
    if (!(await takeLock(deps.dir, { at: new Date(deps.now()).toISOString(), reason }, deps.now()))) return say('Проверка уже идёт в другой сессии. Закончи ход.'), 1
    await writeCheck(deps, { reason, plugin, installed: world.installed, result: null, findings: null, decision: null, page: null, link: null })
    say(`Повод: ${why(reason)}.`)
    if (reason.kind === 'orca') {
      say(`Orca: ${reason.orca}. Плагин: ${plugin} — та версия, что стоит у владельца.`)
      say(reason.from === null ? 'Прошлой проверенной Orca нет: изменения читай от предыдущего выпуска.' : `Изменения Orca читай от ${reason.from} — прошлой проверенной — до ${reason.orca}.`)
    } else say(`Orca: ${reason.orca}. Плагин: ${plugin}, версия ${reason.version}.`)
    say(reason.kind === 'orca' || !reason.tested ? 'Дальше: trial.' : 'Дальше: выпуск (checker.md, «После слияния починки»).')
    say(`Открытые задачи очереди плагина: ${open.length === 0 ? 'нет' : ''}`)
    for (const t of open) say(`  #${t.number} ${t.title}`)
    say(`Владелец отказался (не предлагать): ${state.refused.length === 0 ? 'ничего' : ''}`)
    for (const r of state.refused) say(`  ${r.key} — ${r.title}`)
    return 0
  },

  async trial(deps, say) {
    const check = await readCheck(deps)
    const { reason, plugin } = check
    if (reason.kind !== 'orca' && reason.kind !== 'merged') throw new Refused('в этой проверке пробы нет: она про выпуск')
    const out = join(deps.dir, 'result.json')
    const logs = join(deps.dir, 'logs')
    await Promise.all([rm(out, { force: true }), rm(logs, { recursive: true, force: true })])
    await deps.trial({ orca: reason.orca, plugin, out, logs })
    let result
    try {
      result = readResult(await readFile(out, 'utf8'))
    } catch (error) {
      result = { orca: reason.orca, plugin, notTested: `проба не оставила итога: ${oneLine(error.message)}` }
    }
    const state = await readState(deps.dir)
    if (result.notTested) {
      await writeState(deps.dir, notTested(state, reason.orca, result.notTested, deps.now()))
      await over(deps)
      say('\nПроверка кончилась. Ответь владельцу ровно этим и закончи ход:\n')
      say(notTestedText(reason.orca, result.notTested, NEXT))
      return 2
    }
    const ok = green(result)
    if (reason.kind === 'merged') await writeState(deps.dir, repairTested(state, reason.issues, { commit: plugin, ok, lines: result.lines }, deps.now()))
    await writeCheck(deps, { ...check, result })
    if (!ok) say(`\n${total(result.lines)}. Логи — ${logs} (в задачи, на страницу и в ответ их не переноси). Дальше: причина каждого ✗, затем plan.`)
    else if (reason.kind === 'merged') say(`\n${total(result.lines)} на коммите слияния. Дальше: выпуск ${reason.version} по README, «Выпуск версии».`)
    else say(`\n${total(result.lines)}. Дальше: изменения Orca, затем plan.`)
    return ok ? 0 : 1
  },

  async plan(deps, say, [file]) {
    const check = await readCheck(deps)
    if (check.result === null) throw new Refused('сначала trial')
    if (!file) throw new Refused('назови файл находок')
    const [value, names, open, state] = await Promise.all([readFile(resolve(file), 'utf8').then((t) => JSON.parse(t)), projectNames(deps), openTasks(deps), readState(deps.dir)])
    const findings = readFindings(value, check.result, names)
    if (check.reason.kind === 'merged' && green(check.result)) throw new Refused('проба на коммите слияния прошла: дальше выпуск, а не находки')
    const decision = decide(findings, state, open)
    for (const d of decision.dropped) say(`Не предлагаю: ${quoted(d.title)} — ${d.why}.`)
    for (const f of decision.going) say(`Уже в очереди: ${quoted(f.title)} — задача #${f.issue}, второй не нужно.`)
    for (const f of decision.ask) say(`Нужно слово владельца: ${quoted(f.title)} — ${f.why}.`)
    // A task that repairs an older Orca also repairs this one: its trial after the merge runs here.
    const going = [...new Set(decision.going.map((f) => f.issue))]
    if (going.length > 0) {
      const known = new Set(state.repairs.map((r) => r.issue))
      const added = going.filter((n) => !known.has(n)).map((n) => repairOf(n, check.result.orca, decision.going.filter((f) => f.issue === n), deps.now()))
      const moved = change(state, going, { orca: check.result.orca })
      await writeState(deps.dir, { ...moved, repairs: [...moved.repairs, ...added] })
    }
    const next = { ...check, findings, decision }
    if (decision.queue.length === 0) return pageStep(deps, say, next)
    const task = repairTask(await readFile(join(HERE, 'repair-task.md'), 'utf8'), check.result, decision.queue)
    const body = join(deps.dir, 'repair.md')
    await writeFile(body, task.body)
    await writeCheck(deps, next)
    say(`\nВ очередь сразу, одной задачей: queue.enqueue с kit: true,\n  title: ${task.title}\n  body: файл ${body} целиком, без изменений\nПотом: enqueued <номер>.`)
    return 0
  },

  async enqueued(deps, say, [number]) {
    const check = await readCheck(deps)
    const issue = numberOf(number)
    if (!check.decision?.queue.length) throw new Refused('починки, которая ждёт очереди, нет')
    const state = await readState(deps.dir)
    const queued = check.decision.queue.map((f) => ({ ...f, issue }))
    await writeState(deps.dir, { ...state, repairs: [...state.repairs, repairOf(issue, check.result.orca, queued, deps.now())] })
    return pageStep(deps, say, { ...check, decision: { ...check.decision, queue: [], going: [...queued, ...check.decision.going] } })
  },

  async shown(deps, say, [link, id, expiry]) {
    const check = await readCheck(deps)
    if (!check.page) throw new Refused('страницы у этой проверки нет')
    await published(deps, check.page, link, id, expiry)
    await writeCheck(deps, { ...check, link })
    say('Дальше: answer.')
    return 0
  },

  async answer(deps, say) {
    const check = await readCheck(deps)
    if (check.decision === null) throw new Refused('сначала plan: и без находок — с пустыми списками')
    if (check.page && !check.link) throw new Refused('страница не опубликована: сначала shown')
    const { reason, result, decision } = check
    const whole = { result, decision, link: check.link, at: when(result.at), after: reason.kind === 'merged' ? reason.issues : [] }
    const text = answerOf(whole)
    const questions = questionsOf(itemsOf(whole))
    const state = await readState(deps.dir)
    if (reason.kind === 'orca') await writeState(deps.dir, tested(state, { orca: result.orca, plugin: result.version, passed: passed(result.lines) }, deps.now()))
    await over(deps)
    if (questions.length === 0) {
      say(`Вопросов нет. Ответь владельцу ровно этим и закончи ход — уведомление Orca покажет начало ответа сама:\n\n${text}`)
      return 0
    }
    // Orca's own notification names the question then, not the answer: the answer gets one of its own.
    const notice = noticeOf(whole)
    const sent = await deps.run('notify-send', ['-a', 'Orca', notice.title, notice.text], { seconds: 10 })
    say(`Уведомление ${sent.code === 0 ? 'показано' : 'не показано (нет notify-send)'}: «${notice.title}» — «${notice.text}».`)
    say(`Ответь владельцу ровно этим:\n\n${text}\n\nЗатем спроси AskUserQuestion, варианты «Утверждаю», «Есть правки», «Не надо»:`)
    questions.forEach((q, i) => say(`  ${i + 1}. ${q.question}`))
    say(`На каждый ответ: reply ${check.page} <номер вопроса> approve | changes | refuse`)
    return 0
  },

  async reply(deps, say, [page, n, answer]) {
    const { state, shown, item, index } = await itemOf(deps, page, n)
    const status = { approve: 'approved', changes: 'changes', refuse: 'refused' }[answer]
    if (!status) throw new Refused('ответ: approve, changes или refuse')
    if (item.status === 'queued') throw new Refused(`уже в очереди: #${item.issue}`)
    await writeState(deps.dir, answered(state, shown, index, status, deps.now()))
    if (status === 'refused') return say(item.kind === 'idea' ? `${quoted(item.title)} — не надо, больше не предложу` : `${quoted(item.title)} — не чиню; на этой Orca плагин останется сломан`), 0
    if (status === 'changes') return say(`Спроси, что поправить, запиши находку заново в файл и вызови: revise ${page} ${n} <файл>`), 0
    // The very page the owner approved: the review reads it, today or from another session next week.
    const copy = join(deps.dir, 'pages', page, 'index.html')
    if (sha256(await readFile(copy)) !== shown.sha256) throw new Refused(`копия страницы ${copy} изменена: сверять не с чем — покажи страницу заново (revise)`)
    const draft = draftOf({ ...shown, approvedAt: when(new Date(deps.now()).toISOString()) }, item, shown.result)
    const base = join(deps.dir, 'pages', page, `task-${n}`)
    await Promise.all([writeFile(`${base}-draft.md`, draft.draft), writeFile(`${base}-body.md`, draft.body), writeFile(`${base}-request.md`, draft.request)])
    say(`Сначала queue.review с project — корнем этого репозитория:\n  request: файл ${base}-request.md\n  pages: ${join(deps.dir, 'pages', page)}\n  draft: файл ${base}-draft.md`)
    say(`После approve — queue.enqueue с kit: true:\n  title: ${draft.title}\n  body: файл ${base}-body.md\nПотом: queued ${page} ${n} <номер задачи>`)
    return 0
  },

  async queued(deps, say, [page, n, number]) {
    const { state, shown, item, index } = await itemOf(deps, page, n)
    const issue = numberOf(number)
    if (item.status !== 'approved') throw new Refused(`${quoted(item.title)}: владелец этого не утверждал`)
    const items = shown.items.map((x, i) => (i === index ? { ...x, status: 'queued', issue } : x))
    const repairs = item.kind === 'repair' ? [...state.repairs, repairOf(issue, shown.orca, [item], deps.now())] : state.repairs
    await writeState(deps.dir, { ...state, repairs, shown: state.shown.map((s) => (s.page === page ? { ...s, items } : s)) })
    say(`● В очереди: #${issue} ${item.title}`)
    return 0
  },

  async revise(deps, say, [page, n, file]) {
    const { state, shown, item } = await itemOf(deps, page, n)
    if (item.status !== 'changes') throw new Refused(`${quoted(item.title)}: правок владелец не просил`)
    const value = JSON.parse(await readFile(resolve(file ?? ''), 'utf8'))
    // Its own trial is behind it: only the finding itself is checked.
    const one = readFindings(item.kind === 'idea' ? { broken: [], ideas: [value] } : { broken: [{ ...value, lines: [] }], ideas: [] }, { ...shown.result, lines: [], tests: { ok: true } }, await projectNames(deps))
    const decision = { queue: [], going: [], ask: one.broken.map((f) => ({ ...f, issue: null, why: item.why })), ideas: one.ideas, dropped: [] }
    const made = await makePage(deps, state, { result: shown.result, decision, at: when(shown.result.at) })
    say(`Новая страница: ${join(deps.dir, 'pages', made, 'index.html')}\nОпубликуй её отдельно (artifacts share, прежнюю не трогай), затем: published ${made} <ссылка> <id> [срок], и спроси снова: ${questionsOf(itemsOf({ decision }))[0].question}`)
    return 0
  },

  async published(deps, say, [page, link, id, expiry]) {
    await published(deps, page, link, id, expiry)
    say(`На ответ: reply ${page} 1 approve | changes | refuse`)
    return 0
  },

  /** Also without a check that goes on: the owner may have allowed the release a week later. */
  async released(deps, say, [version]) {
    const state = await readState(deps.dir)
    const { tasks } = await worldOf(deps, state)
    // The trial went on this very commit, all of it ✓: nothing else is released.
    const out = state.repairs.filter((r) => tasks[r.issue]?.version === version && r.trial?.ok && r.trial.commit === tasks[r.issue].commit)
    if (out.length === 0) throw new Refused(`${version ?? 'версия не названа'}: пробы 8 из 8 на коммите слияния этой версии нет — её не выпускают`)
    await writeState(deps.dir, change(state, out.map((r) => r.issue), { released: version, asked: false }))
    await over(deps)
    say(`Выпуск ${version} записан. Каталог отдаст его из зеркала примерно через час: следующий запуск обновит плагин у владельца. Закончи ход словами: «Плагин ${version} выпущен, жду каталог. Orca ${out[0].orca} пока не ставь.»`)
    return 0
  },

  async asked(deps, say) {
    const { reason } = await readCheck(deps)
    if (!reason.issues) throw new Refused('в этой проверке выпуска нет')
    await writeState(deps.dir, change(await readState(deps.dir), reason.issues, { asked: true }))
    await over(deps)
    say('Записано: выпуск ждёт слова владельца. Скажи ему причину и спроси.')
    return 0
  },

  async installed(deps, say) {
    const state = await readState(deps.dir)
    const world = await worldOf(deps, state)
    // Every repair whose version stands at the owner: also those merged before the one released.
    const done = state.repairs.filter((r) => world.tasks[r.issue]?.state === 'merged' && world.installed !== null && compareVersions(world.installed, world.tasks[r.issue].version) >= 0)
    const last = done.filter((r) => r.trial?.ok).sort((a, b) => compareVersions(b.orca, a.orca) || Date.parse(b.trial.at) - Date.parse(a.trial.at))[0]
    if (!last) throw new Refused(`версия с починкой у владельца ещё не стоит (стоит ${world.installed ?? '—'}): «можно ставить» говорить рано`)
    const issues = done.map((r) => r.issue).sort((a, b) => a - b)
    const waits = waitsOn(state, last.orca, issues)
    await writeState(deps.dir, without(state, issues))
    await over(deps)
    say(`Ответь владельцу ровно этим и закончи ход:\n\n${installedText({ orca: last.orca, issues, trial: last.trial, version: world.installed, waits })}`)
    return 0
  },

  async end(deps, say, words) {
    if (words.length === 0) throw new Refused('назови причину')
    const check = await readCheck(deps)
    if (check.reason.kind === 'orca') await writeState(deps.dir, notTested(await readState(deps.dir), check.reason.orca, words.join(' '), deps.now()))
    await over(deps)
    say(`Ответь владельцу ровно этим и закончи ход:\n\n${notTestedText(check.reason.orca, words.join(' '), NEXT)}`)
    return 0
  }
}

// --- the parts of the commands ---------------------------------------------------------------------------------------

const sha256 = (bytes) => createHash('sha256').update(bytes).digest('hex')

/** «24.12.2026 в 10:40», by the clock of this computer. */
const when = (iso) => {
  const d = new Date(iso)
  const two = (n) => String(n).padStart(2, '0')
  return `${two(d.getDate())}.${two(d.getMonth() + 1)}.${d.getFullYear()} в ${two(d.getHours())}:${two(d.getMinutes())}`
}

function numberOf(text) {
  const n = Number(String(text ?? '').replace(/^#/, ''))
  if (!Number.isInteger(n) || n <= 0) throw new Refused('нужен номер задачи')
  return n
}

const repairOf = (issue, orca, broken, now) => ({ issue, orca, keys: broken.map((f) => f.key), titles: broken.map((f) => f.title), at: new Date(now).toISOString(), trial: null, released: null, asked: false })

/** The page in the directory of the state, its questions in the state; gives its name. */
async function makePage(deps, state, whole) {
  const { orca } = whole.result
  let name = orca
  for (let i = 2; existsSync(join(deps.dir, 'pages', name)); i++) name = `${orca}-${i}`
  const dir = join(deps.dir, 'pages', name)
  const html = pageOf(await readFile(join(HERE, 'page.html'), 'utf8'), whole)
  await mkdir(dir, { recursive: true })
  await writeFile(join(dir, 'index.html'), html)
  const items = itemsOf(whole).map((x) => ({ ...x, issue: null, status: 'asked' }))
  await writeState(deps.dir, { ...state, shown: [...state.shown, { page: name, orca, at: new Date(deps.now()).toISOString(), sha256: sha256(html), link: null, id: null, expiry: null, result: whole.result, items }] })
  return name
}

/** After the decision: the page, when there is something to show. */
async function pageStep(deps, say, check) {
  const { decision, result } = check
  if (decision.going.length + decision.ask.length + decision.ideas.length === 0) {
    await writeCheck(deps, check)
    say('Находок нет: страница не нужна. Дальше: answer.')
    return 0
  }
  const page = await makePage(deps, await readState(deps.dir), { result, decision, at: when(result.at) })
  await writeCheck(deps, { ...check, page })
  say(`Страница: ${join(deps.dir, 'pages', page, 'index.html')}\nПосмотри её, опубликуй (artifacts share) и вызови: shown <ссылка> <id> [срок]`)
  return 0
}

async function published(deps, page, link, id, expiry) {
  if (!/^https:\/\/\S+$/.test(link ?? '') || !id) throw new Refused('нужны ссылка и id публикации')
  const state = await readState(deps.dir)
  if (!state.shown.some((s) => s.page === page)) throw new Refused(`страницы ${page} нет`)
  await writeState(deps.dir, { ...state, shown: state.shown.map((s) => (s.page === page ? { ...s, link, id, expiry: expiry ?? null } : s)) })
}

async function itemOf(deps, page, n) {
  const state = await readState(deps.dir)
  const shown = state.shown.find((s) => s.page === page)
  if (!shown) throw new Refused(`страницы ${page ?? ''} нет: есть ${state.shown.map((s) => s.page).join(', ') || '—'}`)
  const index = Number(n) - 1
  const item = shown.items[index]
  if (!item) throw new Refused(`вопроса ${n} на странице ${page} нет`)
  return { state, shown, item, index }
}

export async function main(args, deps = outside(), say = (text) => console.log(text)) {
  const [name, ...rest] = args
  if (!Object.hasOwn(commands, name ?? '')) {
    say(`usage: node orca-check/check.mjs ${Object.keys(commands).join('|')} …`)
    return 64
  }
  try {
    return await commands[name](deps, say, rest)
  } catch (error) {
    if (error instanceof NoAnswer) {
      say(`${error.message}. ${NEXT}`)
      return 2
    }
    say(error instanceof Refused || /^Находки не приняты/.test(error.message) ? error.message : `ошибка: ${error.stack}`)
    return 3
  }
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) process.exitCode = await main(process.argv.slice(2))
