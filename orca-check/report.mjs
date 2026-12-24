// What the checker says and shows (README, «Проверка новой Orca»), in the words of the approved picture of task #151:
// the answer and the notification, the questions, the page «что с плагином», the text of a repair's task and the draft
// of an approved idea. Pure functions: a template and data in, a text out.
import { lineText, passed, total } from './lines.mjs'

const escape = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')

/** The template with its {{places}} filled; a place without a value is an error of the code, never a text of the page. */
export function fill(template, values) {
  return template.replace(/\{\{([a-z]+)\}\}/g, (_, name) => {
    if (!(name in values)) throw new Error(`the template has no value for {{${name}}}`)
    return values[name]
  })
}

/** «1 идея», «2 идеи», «5 идей». */
export function count(n, one, few, many) {
  const [d, h] = [n % 10, n % 100]
  return `${n} ${d === 1 && h !== 11 ? one : d >= 2 && d <= 4 && (h < 12 || h > 14) ? few : many}`
}
const ideasOf = (n) => count(n, 'идея', 'идеи', 'идей')

/** A title in quotes; one that begins with its own stays as it is («Ждёт тебя» на телефоне). */
export const quoted = (title) => (title.startsWith('«') ? title : `«${title}»`)

/** The end of a sentence: one dot. */
const dot = (s) => (/[.!?…]$/.test(s.trim()) ? s.trim() : `${s.trim()}.`)

/** Whether the owner may install this Orca: every line ✓, the plugin's tests passed, and nothing found broken. */
export const good = (check) => passed(check.result.lines) === check.result.lines.length && check.result.tests.ok && brokenAll(check).length === 0

/** The breakages of a check in the order of the page: those in the queue first, then those that wait for the owner. */
export const brokenAll = ({ decision }) => [...decision.queue, ...decision.going, ...decision.ask]

// --- the questions ---------------------------------------------------------------------------------------------------

/** What a page asks the owner about: the repairs that need consent, then the ideas. `heading` — the section of the page,
 *  which the draft of an approved one names. */
export function itemsOf(check) {
  const number = (list, i) => (list.length > 1 ? ` ${i + 1}` : '')
  return [
    ...check.decision.ask.map((f, i, all) => ({ kind: 'repair', ...f, heading: `Починка${number(all, i)} · ${f.title}` })),
    ...check.decision.ideas.map((f, i) => ({ kind: 'idea', ...f, heading: `Улучшение ${i + 1} · ${f.title}` }))
  ]
}

export const ANSWERS = ['Утверждаю', 'Есть правки', 'Не надо']

/** The questions for AskUserQuestion, one for each thing the page asks about; a repair says why it is asked. */
export const questionsOf = (items) =>
  items.map((x) => ({ question: `${x.heading}: ${x.kind === 'repair' ? `${x.why}, ` : ''}утверждаю?`, header: x.kind === 'repair' ? 'Починка' : 'Улучшение', options: ANSWERS }))

// --- the answer and the notification ---------------------------------------------------------------------------------

const lineList = (result) => result.lines.map(lineText).join('\n')

/** The breakages in the answer. A number and «уже чиню» stand only at a repair that is in the queue. */
function brokenText(check) {
  const { going, ask } = check.decision
  const one = (f) => `${f.title} — ${dot(f.cause)}`
  if (going.length + ask.length === 1) {
    const [f] = [...going, ...ask]
    return [`**Сломалось:** ${one(f)}`, going.length === 1 ? `Уже чиню: задача #${f.issue}. Напишу, когда можно ставить.` : `Починку пока не ставлю в очередь: ${f.why}. Нужно твоё слово.`].join('\n')
  }
  return [
    `**Сломалось: ${going.length + ask.length}**`,
    ...going.map((f) => `- ${one(f)} Уже чиню: задача #${f.issue}.`),
    ...ask.map((f) => `- ${one(f)} Нужно твоё слово: ${f.why}.`),
    ...(going.length > 0 ? [ask.length > 0 ? 'Напишу, когда починка выйдет.' : 'Напишу, когда можно ставить.'] : [])
  ].join('\n')
}

/**
 * The answer about a check that came to its end. `check`: the result of the trial, the decision (every breakage of
 * `queue` moved to `going` with the number of its task), the link of the page (null — nothing to show), `after` — the
 * merged repairs this trial was for.
 */
export function answerOf(check) {
  const { result, decision, link } = check
  if (decision.queue.length > 0) throw new Error('починка ещё не в очереди: сначала задача, потом ответ')
  const ok = good(check)
  const after = check.after?.length > 0 ? `Починка ${check.after.map((n) => `#${n}`).join(', ')} влита, но на Orca ${result.orca} плагин ещё не работает: версию не выпускаю.\n` : ''
  const parts = [`● **Orca ${result.orca}: ${ok ? 'можно ставить' : 'пока не ставь'}**`]
  if (ok) parts.push(`${total(result.lines)}. ${decision.ideas.length === 0 ? 'Чинить и улучшать нечего.' : 'Чинить нечего.'}\n${lineList(result)}`)
  else {
    parts.push(`${after}${total(result.lines)}.${result.tests.ok ? '' : ` Тесты плагина на ней не прошли: ${dot(result.tests.why)}`}`)
    parts.push(brokenText(check))
  }
  if (decision.ideas.length > 0) parts.push(`**Можно улучшить:** ${ideasOf(decision.ideas.length)}.`)
  if (link) parts.push(`Картина: ${link}`)
  parts.push(`Проверено на плагине ${result.version}.`)
  return parts.join('\n\n')
}

/** The notification: its title and text. */
export function noticeOf(check) {
  const { decision, result } = check
  const [going, ask, ideas] = [decision.going.length, decision.ask.length, decision.ideas.length]
  const parts = []
  if (going > 0) parts.push(going === 1 ? 'Поломка уже чинится' : `${count(going, 'поломка', 'поломки', 'поломок')} уже чинятся`)
  const wait = [ask > 0 ? count(ask, 'починка', 'починки', 'починок') : '', ideas > 0 ? ideasOf(ideas) : ''].filter((x) => x !== '').join(' и ')
  if (wait !== '') parts.push(`${wait} ${ask + ideas === 1 ? 'ждёт' : 'ждут'} тебя`)
  return { title: `Orca ${result.orca}: ${good(check) ? 'можно ставить' : 'пока не ставь'}`, text: parts.length > 0 ? parts.join(' · ') : `Проба ${passed(result.lines)} из ${result.lines.length}` }
}

export const notTestedText = (orca, why, next) => `● **Orca ${orca}: не проверял**\nПричина: ${dot(why)} ${next}`

/** After a repair: the released version stands at the owner. `waits` — what is still broken on this Orca. */
export function installedText({ orca, issues, trial, version, waits }) {
  const which = issues.map((n) => `#${n}`).join(', ')
  const head = waits.length === 0 ? `● **Orca ${orca}: можно ставить**` : `● **Orca ${orca}: пока не ставь**`
  return [
    head,
    `Починка ${which} влита, проба снова прошла: ${passed(trial.lines)} из ${trial.lines.length}.\n${trial.lines.map(lineText).join('\n')}`,
    `Плагин ${version} выпущен и уже стоит у тебя.`,
    ...(waits.length === 0 ? [] : [`Осталось: ${waits.map(quoted).join(', ')}.`])
  ].join('\n\n')
}

// --- the page --------------------------------------------------------------------------------------------------------

const card = (title, f, status) =>
  `<article class="it"><h3>${escape(title)}${status}</h3><div class="ab"><div><small>было</small>${escape(f.was)}</div><div class="n"><small>станет</small>${escape(f.will)}</div></div></article>`

const grid = (cards) => `<div${cards.length > 1 ? ' class="two"' : ''}>${cards.join('')}</div>`

/** The points every change of the plugin has besides its own; they stand on the page too, as the review compares it with
 *  the draft point by point. */
const common = (result, item) => [
  ...(item.kind === 'repair' ? [`Проба \`node orca-check/probe.mjs --orca ${result.orca} --plugin <коммит ветки>\` на коммите ветки: все 8 строк ✓, тесты плагина прошли. Вывод — в самопроверке.`] : []),
  'Новое поведение закрыто тестом, README описывает его, полные тесты зелёные.',
  'Новый номер версии — в `orca-plugin.json` и `plugin/version.ts`, больше последнего тега.'
]

export const pointsOf = (result, item) => [...item.done, ...common(result, item)]

const section = (result, item, i) => `<details id="q${i + 1}"><summary><h3>${escape(item.heading)}</h3></summary>
<p><b>Было:</b> ${escape(item.was)}<br><b>Станет:</b> ${escape(item.will)}</p>
<p><b>Что изменилось в Orca:</b> ${escape(item.fact)}</p>${item.why ? `\n<p><b>Почему спрашиваю:</b> ${escape(item.why)}.</p>` : ''}
<h4>Готово, когда</h4>
<ul>${pointsOf(result, item).map((p) => `<li>${escape(p).replace(/`([^`]+)`/g, '<code>$1</code>')}</li>`).join('')}</ul></details>`

function summaryOf(check) {
  const { decision, result } = check
  const [going, ask] = [decision.queue.length + decision.going.length, decision.ask.length]
  const parts = [`проба: ${passed(result.lines)} из ${result.lines.length}`]
  if (going + ask === 1) parts.push(going === 1 ? 'поломка чинится' : 'починка ждёт твоего слова')
  else if (going + ask > 1) {
    if (going > 0) parts.push(ask === 0 ? 'поломки чинятся' : `${going} ${going === 1 ? 'чинится' : 'чинятся'}`)
    if (ask > 0) parts.push(`${ask} ${ask === 1 ? 'ждёт' : 'ждут'} твоего слова`)
  }
  return parts.join(' · ')
}

/** The page «Orca X: что с плагином». `at` — «24.12.2026 в 10:40». */
export function pageOf(template, check) {
  const { decision, result } = check
  const broken = brokenAll(check)
  const status = (f) => (f.issue ? ` <span class="st g">уже чинится · #${f.issue}</span>` : ' <span class="st">ждёт твоего слова</span>')
  const named = (f, i, all) => (all.length > 1 ? `${i + 1}. ${f.title}` : f.title)
  const cards = []
  if (broken.length > 0) cards.push(`<h2>Сломалось · ${broken.length}</h2>`, grid(broken.map((f, i, all) => card(named(f, i, all), f, status(f)))))
  if (decision.ideas.length > 0) cards.push(`<h2>Можно улучшить · ${decision.ideas.length}</h2>`, `<div class="two">${decision.ideas.map((f, i) => card(`${i + 1}. ${f.title}`, f, '')).join('')}</div>`)
  const items = itemsOf(check)
  return fill(template, {
    title: escape(`Orca ${result.orca}: что с плагином`),
    checked: escape(`проверено ${check.at} · плагин ${result.version}`),
    ok: good(check) ? ' ok' : '',
    verdict: good(check) ? 'Можно ставить' : 'Пока не ставь',
    summary: escape(summaryOf(check)),
    cards: cards.join('\n'),
    sections: items.length === 0 ? '' : `<h2>Что войдёт в задачу</h2>\n${items.map((x, i) => section(result, x, i)).join('\n')}`
  })
}

// --- the tasks -------------------------------------------------------------------------------------------------------

const describe = (f) => [`- **${f.title}** — ${dot(f.cause)}`, `  - было: ${f.was}`, `  - станет: ${f.will}`, `  - что изменилось в Orca: ${f.fact}`, `  - файлы: ${f.files.map((p) => `\`${p}\``).join(', ')}`].join('\n')

const linesOf = (result) => [...result.lines.map((l) => `- ${l.ok ? '✓' : '✗'} ${l.n}. ${l.title}${l.why ? ` — ${l.why}` : ''}`), ...(result.tests.ok ? [] : [`- ✗ Тесты плагина — ${result.tests.why}`])].join('\n')

/** The points of a repair's task. The trial on the commit of the merge is not among them: the queue compares the points
 *  before the merge, and that trial is the checker's own. */
export const repairPoints = (result, broken) => [
  ...broken.flatMap((f) => f.done),
  ...common(result, { kind: 'repair' }),
  'Панель, тексты, правило очереди и доступ плагина не изменены: сверено по diff ветки с `origin/master`.'
]

/** The task of the breakages that go into the queue at once: its title and body for `queue.enqueue` with `kit: true`. */
export function repairTask(template, result, broken) {
  const title = `Плагин на Orca ${result.orca}: ${broken.length === 1 ? broken[0].title : `починить ${count(broken.length, 'поломку', 'поломки', 'поломок')}`}`
  const body = fill(template, {
    orca: result.orca,
    plugin: result.version,
    broken: broken.map(describe).join('\n'),
    lines: linesOf(result),
    done: repairPoints(result, broken).map((p) => `- ${p}`).join('\n')
  })
  return { title, body }
}

/**
 * The draft of the task of one approved item, for `queue.review`: its first line names its own section of the page. Its
 * body for `queue.enqueue` is the same without that line. `request` — the owner's words, verbatim, for the review.
 */
export function draftOf(page, item, result) {
  const question = questionsOf([item])[0].question
  const request = `«${question}» — «Утверждаю» (${page.approvedAt}).\n\nРешение владельца от 24.12.2026 (#151): улучшения и починки, которые меняют панель, тексты, правило очереди или доступ плагина, идут в очередь только после «Утверждаю».`
  const body = [
    `Проверяющий новой Orca (README, «Проверка новой Orca») нашёл это на Orca ${result.orca} с плагином ${result.version}.`,
    `## Решения пользователя\n\n- На вопрос «${question}» владелец ответил «Утверждаю» (${page.approvedAt}).`,
    `## Что сделать\n\n- Было: ${item.was}\n- Станет: ${item.will}\n- Что изменилось в Orca: ${item.fact}${item.files ? `\n- Файлы: ${item.files.map((p) => `\`${p}\``).join(', ')}` : ''}`,
    ...(item.kind === 'repair'
      ? [`## Проба\n\n- Агенту этой задачи можно запускать пробную Orca в изоляции, как это делает \`orca-check/probe.mjs\`; Orca владельца он не трогает.\n- Пробу на коммите слияния и выпуск проводит проверяющий, не агент задачи.`]
      : []),
    '## Не делаем\n\n- Других карточек страницы: у каждой своё решение владельца.\n- Orca владельца не обновляем, разработчикам Orca не пишем.',
    `## Утверждённая картина\n\n- Ссылка: ${page.link}\n- id: ${page.id}${page.expiry ? `\n- Срок: ${page.expiry}` : ''}\n\nРаздел страницы «${item.heading}» и карточка ${quoted(item.title)} над ним; остальное на странице — не эта задача.`,
    `## Готово, когда\n\n${pointsOf(result, item).map((p) => `- ${p}`).join('\n')}`
  ].join('\n\n')
  return { title: item.title, request, draft: `Раздел картины: «${item.heading}»\n\n${body}\n`, body: `${body}\n` }
}
