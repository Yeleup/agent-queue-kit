// `orca plugin test`: the words that lead an entry session through the questions of an ordinary day (task #161) — the
// rule of a project (plugin/rule.ts, `queue.rule`), the instructions of the server and the descriptions of its tools —
// and the assignment of the task's agent (plugin/take.ts). What a session does is what these texts say: each test takes
// the line of the rule that must say it. The answers of the tools themselves: plugin/questions.test.ts.
import { assert, test } from 'orca/testing'
import { project } from './fixtures/world.ts'
import { readProject } from './projectdir.ts'
import { INSTRUCTIONS, INSTRUCTIONS_MAX, ruleText } from './rule.ts'
import { Reviews } from './review.ts'
import { assignment } from './take.ts'
import { queueTools } from './tools.ts'

const p = await project()
const RULE = ruleText((await readProject(p.main))!)
await p.remove()

/** The one line of the rule that begins so. */
function line(start: string): string {
  const found = RULE.split('\n').filter((l) => l.startsWith(start))
  assert.equal(found.length, 1, `one line of the rule begins with «${start}»`)
  return found[0]
}
const says = (text: string, parts: string[]) => {
  for (const part of parts) assert.ok(text.includes(part), `it says «${part}»:\n${text}`)
}

const SHOWING = '- Showing, without a review before it:'
const QUESTIONS = '- The questions of an ordinary day, while the user looks at the picture:'
const NONE = '- No `queue.questions` and no questions:'
const WINDOW = '- One window'
const QUESTION = '- A question of the window:'
const ANSWERS = '- The answers:'
const CANCELS = '- An answer that cancels a line of «Не делаем»:'
const REMARKS = '- «Есть правки» in the window:'
const EARLY = '- The user wrote before the window came.'
const REVIEW = '- Review, after «Утверждаю»:'
const SECOND = '- After the second `changes`, the findings «не меняет вид»:'

test('the order: the message with the link, the draft and queue.questions, one window, then queue.review and the queue — the lines of the rule in that order', () => {
  const order = line('- The order:')
  const steps = ['the picture', 'the message with its link, without a review', 'the draft of the issue body and `queue.questions`, while the user looks at the picture', 'one window: at most 2 questions of an ordinary day and, last, «Картина: утверждаю?»', '«Утверждаю» → `queue.review`', 'the task in the queue']
  const at = steps.map((s) => order.indexOf(s))
  assert.ok(at.every((i, n) => i >= 0 && (n === 0 || i > at[n - 1])), JSON.stringify(at))
  const lines = [SHOWING, QUESTIONS, NONE, WINDOW, QUESTION, ANSWERS, CANCELS, REMARKS, EARLY, REVIEW, SECOND].map((s) => RULE.indexOf(line(s)))
  assert.deepEqual([...lines].sort((a, b) => a - b), lines)
})

test('the message with the link: the window comes in 2–3 minutes, and «утверждаю» in the chat sends the task on without questions; no window with the message', () => {
  says(line(SHOWING), [
    'the link and its expiry, if any',
    'the window with the questions and «Картина: утверждаю?» comes in 2–3 minutes',
    '«утверждаю» in the chat sends the task on without questions',
    'No window with this message'
  ])
})

test('queue.questions: the request and the draft, no picture; Claude with a clean context, else the reviewer of the settings; 5 minutes; when it is not called', () => {
  says(line(QUESTIONS), [
    'write the draft of the issue body',
    'call `queue.questions` with `project`, `request` (the user\'s request and decisions, quoted verbatim) and `draft`',
    'Claude with a clean context',
    'it sees these texts only',
    'does not start, the reviewer of the project\'s settings asks',
    'within 5 minutes'
  ])
  says(line(NONE), [
    'the first showing with 2–3 variants (call it when the chosen one is shown)',
    'a task that changes nothing for people',
    '«без картины»',
    '«сделай сам» and «без очереди»',
    'the task «Рабочее место для ИИ» (`queue.readiness`)',
    'the ideas of the check of a new Orca (`orca-check/checker.md`)',
    'a new version that an answer of the window or a finding of the review asked for'
  ])
})

test('one window: at most 2 questions, the last one «Картина: утверждаю?»; no questions or «не спросил» — only that one, the reason before it; a window for each task of a shared page', () => {
  says(line(WINDOW), [
    'at most 2 questions of the report — its first two when it has more —, and last «Картина: утверждаю?» with «Утверждаю» and «Есть правки»',
    'No questions: only «Картина: утверждаю?»',
    '«<кто> не спросил: <причина>»: the same, with the reason in one line before the window',
    'On a shared page each task has its own `queue.questions` and its own window',
    'A question whose consequence the user has named already is left out'
  ])
})

test('a question: plain words, two answers, the advised one first; one is «Оставить как на картине» — always this label, also when the picture says nothing, its description what people will see; under the other what the session does', () => {
  says(line(QUESTION), [
    'without technical words: what the person will see, then how to go about it',
    'Two answers, the one you advise first',
    'One is always «Оставить как на картине» — the same label also when the picture says nothing about it',
    'its description says plainly what people will see then',
    '«запишу в задачу»',
    '«добавлю на картину сам»',
    '«покажу новую версию»'
  ])
})

test('the answers: in «Решения пользователя», the checkable ones also in «Готово, когда»; a line or a button — on the picture at the same link, no second «Утверждаю?»; a new screen or other steps — a new version and «Картина: утверждаю?» without the questions again', () => {
  says(line(ANSWERS), [
    'each goes into «Решения пользователя» of the draft',
    'one that can be checked also into `## Готово, когда` as a point',
    'a line, a button, a label, an order',
    '`"$O" artifacts update <dir>/index.html --json`',
    'the new expiry',
    'say in one line what you added («Подпись «Нет в наличии» добавил на картину, ссылка та же»), and do not ask again: «Утверждаю» of this window approves the picture together with the answers',
    'On a shared page where another task is approved already: a separate publication',
    'From then on the approved publication never changes',
    'needs a new screen or other steps of the main scenario: a new version with it and «Картина: утверждаю?» again, without repeating the questions'
  ])
  // The points of the answers may stand beyond the picture, in the rule and in the review.
  says(line('- Every issue body has a section'), ['beyond them only the points the user\'s answers in the window ask for and the points the review\'s findings «не меняет вид» add'])
  says(line('- The text of the task matches the picture:'), ['the points the user\'s answers in the window ask for'])
  says(line(REVIEW), ['the questions of the window with the user\'s answers among them'])
})

test('an answer that cancels a line of «Не делаем»: the line goes before the review, on the picture and in the draft; «Оставить как на картине» keeps it', () => {
  says(line(CANCELS), ['before the review', 'on the picture as well as in the draft', '«Оставить как на картине» keeps the line'])
})

test('«Есть правки» with answers: a new version with them at once, the questions not repeated; queue.questions again, with `asked`, only when what people see or do changed', () => {
  says(line(REMARKS), ['a new version at once with the remarks and the answers', 'never asked again', '`queue.questions` is called again, with `asked` (the questions asked and their answers), only when the remarks changed what people see or do'])
})

test('«утверждаю» at any moment from the link to the window — the draft, the running queue.questions, questions that came — goes straight to the review; remarks — the questions that still fit come in the window of the new version', () => {
  const early = line(EARLY)
  says(early, [
    '«Утверждаю» at any moment from the link to the window',
    'while you write the draft',
    'while `queue.questions` runs',
    'when its questions have come and the window is not open yet',
    'no window, the questions are dropped',
    'a `queue.questions` not started yet is not called',
    'go straight on to `queue.review` and `queue.enqueue`',
    'Look for such a message before you call `queue.questions` and before you open the window',
    'Remarks: a new version, and the questions that still fit it come in its window'
  ])
})

test('after the second round: the session fixes «не меняет вид» itself, enqueues and says in one line what it fixed and left; the user is asked only when people see or do something else, against their decision, or when the reviewer did not check; never a third round', () => {
  const second = line(SECOND)
  says(second, [
    'fix them in the draft yourself, or leave one you disagree with, enqueue the task and tell the user in one line what you fixed and what you left',
    'Ask the user only when a fix changes what people see or do, or goes against the user\'s request or decision',
    'nothing is enqueued before they decide',
    'A finding «меняет вид»: a new version and «Картина: утверждаю?»',
    'never a third round'
  ])
  says(line('- «<проверяющий> не проверял: <причина>»'), ['in any round', 'the task goes to the user with that note, never silently without review, and the user decides'])
  assert.ok(!RULE.includes('After the second `changes` the draft goes to the user'), 'the old order is gone')
})

test('1920: the pages visitors of the site open — on the picture, on its loaded frame and in a point of a check of the display; the working pages stay at 390 and 1440', () => {
  says(line('- What it shows:'), ['each at the widths 390 and 1440, a page that visitors of the site open also at 1920 (the working pages of the owner and the staff: 390 and 1440 only)'])
  says(line('- The loaded frame:'), ['at 390 and 1440, a page that visitors of the site open also at 1920'])
  says(line('- A point of a check of the display'), ['390 and 1440, for a page that visitors of the site open also 1920'])
  says(line(REVIEW), ['first ordinary data', 'then the extreme', 'a page that visitors of the site open also at 1920', 'at most one finding about the longest names and texts, and none when the loaded frame shows them'])
})

test('the instructions of the server name queue.questions and the one window, within what Claude Code shows; the tools say the same', () => {
  assert.ok(INSTRUCTIONS.length <= INSTRUCTIONS_MAX, `${INSTRUCTIONS.length} characters`)
  says(INSTRUCTIONS, ['`queue.questions`', 'one window — at most 2 questions and «Картина: утверждаю?»', '`queue.review`', '`queue.enqueue`', 'none of them enqueues anything'])
  assert.ok(INSTRUCTIONS.indexOf('`queue.questions`') < INSTRUCTIONS.indexOf('`queue.review`'))
  const tools = queueTools(new Reviews(null as never))
  const of = (name: string) => tools.find((t) => t.name === name)!.description
  says(of('queue.rule'), ['queue.questions'])
  says(of('queue.questions'), ['«утверждаю»', 'the first showing with several variants', 'changes nothing for people'])
  says(of('queue.review'), ['first ordinary data', 'also at 1920', 'at most one finding about the longest names and texts'])
  says(of('queue.enqueue'), ['its small findings of the second round fixed'])
})

test('the assignment of the task\'s agent: the picture also at 1920 when it shows a page visitors of the site open; that page as built compared at 1920 and written into the self-check, asked for or not; the working pages at 390 and 1440; without a picture nothing of it', () => {
  const input = {
    number: 44,
    title: 'Галерея работ',
    url: 'https://github.com/acme/my-shop/issues/44',
    repo: 'acme/my-shop',
    base: 'main',
    branch: 'agent/issue-44',
    resumed: false,
    body: 'Галерея работ.\n\n## Готово, когда\n\n- Галерея открывается.',
    comments: [],
    section: 'Готово, когда',
    points: ['Галерея открывается.'],
    picture: { heading: 'Утверждённая картина', section: '- Ссылка: https://share.example.test/a/Pic111', link: 'https://share.example.test/a/Pic111', id: 'Pic111', expiry: null },
    dataRule: ''
  }
  const text = assignment(input)
  says(text, [
    '`--width 1440 --height 900`, and `--width 1920 --height 1080` when it shows a page that visitors of the site open',
    'Compare what you built with it: a page that visitors of the site open at 390, 1440 and 1920, the working pages of the owner and the staff at 390 and 1440',
    'write into `picture.evidence` at which widths you looked and what you saw — also when no point of the task asks for 1920'
  ])
  assert.ok(!assignment({ ...input, picture: null }).includes('1920'))
})
