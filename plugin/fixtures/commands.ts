// The panel's data of task #159 — the background command of a task's agent hung or is gone and the plugin went on with
// it by itself —, as the worker answers them (plugin/panel.check.ts, plugin/panel.test.tsx): the queue with one task and
// the loaded frame of 12, the screen of a task in progress with the new line of its step, and «Ждёт тебя» with the time
// of the attempt before. Every title, name and message is invented. Orca never loads this file.
import type { CommandWentOn, LaunchView, QueueAnswer, QueueTask, QueueView, StepError, TaskView } from '../protocol.ts'

const MIN = 60_000
const HOUR = 60 * MIN
const URL = 'https://github.com/acme/my-shop/issues/'
const OPUS: LaunchView = { agent: 'Claude', model: 'Opus 5.5', effort: 'xhigh' }

/** The agent's last message of 1500 characters: words, or one word without a space. */
export const WORDS_1500 = Array.from({ length: 300 }, (_, i) => `слово${i % 10}`).join(' ').slice(0, 1500)
export const SOLID_1500 = 'ы'.repeat(1500)

/** Today at `h`:`m` on this computer's clock, and the same time the day before. */
export const todayAt = (h: number, m: number): number => new Date(new Date().setHours(h, m, 0, 0)).getTime()
export const dayBefore = (at: number): number => {
  const d = new Date(at)
  d.setDate(d.getDate() - 1)
  return d.getTime()
}

const queueOf = (over: Partial<QueueView>): QueueAnswer => ({
  ok: true,
  queue: { projectId: 'p1', repo: 'acme/my-shop', kit: false, agent: 'Claude', enabled: true, readAt: Date.now(), waiting: [], working: [], queued: [], merged: [], ...over }
})
const task = (number: number, title: string): QueueTask => ({ number, title, url: `${URL}${number}`, createdAt: number })

/** The queue with one task: in progress after the plugin went on with its agent by itself. */
export const oneWentOn = (wentOn: CommandWentOn, title = 'Учёт возвратной тары'): QueueAnswer =>
  queueOf({ working: [{ ...task(86, title), step: 'code', since: Date.now() - 147 * MIN, launch: OPUS, wentOn }] })

/** The loaded frame: 12 tasks — four waiting for the owner, five in progress (both causes, of the day before and of
 *  today; an error; two at the later steps), three in the queue —, the longest titles `title`. */
export const loadedWentOn = (title: string): QueueAnswer => {
  const now = Date.now()
  const at = todayAt(0, 1)
  return queueOf({
    waiting: [
      { ...task(7310, title), since: now - 17 * HOUR - 26 * MIN, stall: 'command' },
      { ...task(7311, 'Бонусы за отзывы курьеру'), since: now - 75 * HOUR, stall: 'idle' },
      { ...task(7312, title), since: now - 53 * MIN, stall: 'errors' },
      { ...task(7313, 'Печать накладной'), since: now - 9 * MIN }
    ],
    working: [
      { ...task(7314, title), step: 'code', since: now - 14 * HOUR - 37 * MIN, launch: OPUS, wentOn: { why: 'hung', at: dayBefore(todayAt(21, 17)) } },
      { ...task(7315, title), step: 'code', since: now - 5 * HOUR - 19 * MIN, launch: OPUS, wentOn: { why: 'lost', at: dayBefore(todayAt(22, 6)) } },
      { ...task(7316, 'Подбор по размеру'), step: 'code', since: now - 34 * MIN, launch: OPUS, failedAt: at },
      { ...task(7317, 'Напоминание о корзине'), step: 'code', since: now - 27 * MIN, launch: OPUS, wentOn: { why: 'lost', at } },
      { ...task(7318, 'Заказ в один шаг'), step: 'merge', since: now - 20_000, launch: OPUS }
    ],
    queued: [
      { ...task(7319, title), next: false, waits: ['#7314', '#7315'] },
      { ...task(7320, 'Отзывы с фотографиями'), next: true, waits: [] },
      { ...task(7321, 'Список желаний'), next: false, waits: [] }
    ]
  })
}

const viewOf = (over: Partial<TaskView>): TaskView => ({
  projectId: 'p1',
  number: 7314,
  title: 'Учёт возвратной тары',
  url: `${URL}7314`,
  agent: 'Claude',
  branch: 'agent/issue-7314',
  launch: OPUS,
  status: 'working',
  mine: true,
  owner: 'plugin:abcd1234',
  state: 'launched',
  steps: [],
  report: null,
  tests: null,
  picture: 'https://share.example.test/a/picture',
  reason: null,
  stopped: null,
  waiting: null,
  ...over
})

/** The screen of a task in progress (A3): its step «Агент делает код…» after the plugin went on with the agent. */
export const stepsWentOn = (wentOn: CommandWentOn, title: string, error?: StepError): TaskView =>
  viewOf({
    title,
    steps: [
      { step: 'picture', state: 'done', at: todayAt(0, 1) },
      { step: 'taken', state: 'done', at: todayAt(0, 2) },
      { step: 'setup', state: 'done', at: todayAt(0, 3) },
      { step: 'code', state: 'active', at: Date.now() - 147 * MIN - 10_000, wentOn, ...(error ? { error } : {}) },
      { step: 'tests', state: 'pending', at: null },
      { step: 'review', state: 'pending', at: null },
      { step: 'merge', state: 'pending', at: null }
    ]
  })

/** «Ждёт тебя» (A4) of a task whose background command hung again: the agent's last message, when the plugin already
 *  went on with it by itself. */
export const waitsAgain = (wentOnAt: number | undefined, title: string, message: string): TaskView =>
  viewOf({
    number: 7310,
    url: `${URL}7310`,
    title,
    status: 'waiting',
    state: 'waiting',
    waiting: {
      since: Date.now() - 6 * MIN - 10_000,
      question: { text: message, from: 'agent' },
      route: 'chat',
      canOpen: true,
      answer: null,
      why: 'command',
      ...(wentOnAt !== undefined ? { wentOnAt } : {})
    }
  })
