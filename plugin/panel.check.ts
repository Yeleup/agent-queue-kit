// `orca plugin check` renders the panel once per scenario, each with the worker on a fresh host (tests/plugin.sh reads
// what each one drew): Orca without git projects in the default language and in each language of the setting
// `language`; the form «Проект ещё не подключён» of screen A1; the queue of a connected project, screen A2, in both
// languages; a project of the kit with «Перевести на плагин» and what the move will do; a computer without gh. The
// worker's answers about a project, its queue and its move are stand-ins (`requests`, invented tasks): a check never runs
// git or gh on this computer.
import { defineCheck } from 'orca/testing'
import { DATA_RULE_TEMPLATE } from './config.ts'
import type { MovePlan, ProjectState, QueueAnswer, QueueView } from './protocol.ts'

const NONE = { 'queue.projects': { projects: [], current: null } }
const PROJECT = { id: 'p1', name: 'my-shop', path: '/work/my-shop' }

const found: ProjectState = {
  project: PROJECT,
  status: 'none',
  problems: [],
  values: {
    baseBranch: 'master',
    testsFull: 'make test',
    agent: 'claude',
    maxInProgress: null,
    afterMerge: '',
    dataRule: DATA_RULE_TEMPLATE,
    githubLanguage: 'ru'
  },
  sources: { baseBranch: 'git', testsFull: 'Makefile' },
  fixedSteps: [],
  setup: { kind: 'orca', script: 'npm ci' },
  agents: [{ id: 'claude', label: 'Claude', installed: true }],
  gh: { ok: true }
}

const MIN = 60_000
const NOW = Date.now()
const ISSUE = 'https://github.com/acme/my-shop/issues/'
const today = (h: number, m: number) => new Date(new Date(NOW).setHours(h, m, 0, 0)).getTime()
const queue = (kit: boolean): QueueAnswer => {
  const view: QueueView = {
    projectId: 'p1',
    repo: 'acme/my-shop',
    kit,
    agent: 'Claude',
    enabled: true,
    readAt: NOW,
    waiting: [{ number: 43, title: 'Фильтр по дате', url: `${ISSUE}43`, createdAt: 3, since: NOW - 5 * MIN }],
    working: [
      { number: 41, title: 'Тёмная тема в кабинете', url: `${ISSUE}41`, createdAt: 1, step: 'tests', since: NOW - 14 * MIN },
      { number: 42, title: 'Экспорт заказов в CSV', url: `${ISSUE}42`, createdAt: 2, step: 'code', since: NOW - MIN }
    ],
    queued: [
      { number: 44, title: 'Письмо о доставке', url: `${ISSUE}44`, createdAt: 4, next: true, waits: [], deferredUntil: null },
      { number: 45, title: 'Скидка по промокоду', url: `${ISSUE}45`, createdAt: 5, next: false, waits: ['#44'], deferredUntil: null }
    ],
    merged: [
      { number: 38, title: 'Кнопка «Повторить заказ»', url: `${ISSUE}38`, createdAt: 0, mergedAt: today(9, 40) },
      { number: 39, title: 'Поиск по артикулу', url: `${ISSUE}39`, createdAt: 0, mergedAt: today(11, 15) }
    ]
  }
  return { ok: true, queue: view }
}

const project = (state: ProjectState) => ({
  'queue.projects': {
    projects: [
      { ...PROJECT, connected: state.status !== 'none' },
      { id: 'p2', name: 'blog', path: '/work/blog', connected: false }
    ],
    current: 'p1'
  },
  'queue.project': state,
  'queue.checkState': null,
  'queue.list': queue(state.status === 'kit'),
  'queue.setEnabled': { enabled: true },
  'queue.movePlan': movePlan(state.status === 'kit')
})
/** What «Перевести на плагин» will do: the kit's automation off, the rule out, the kit's setup into orca.yaml. */
const movePlan = (kit: boolean): MovePlan => ({
  projectId: 'p1',
  moved: !kit,
  blocked: null,
  automation: { name: 'my-shop: очередь агентов', found: true, enabled: kit },
  entryRule: 'files',
  rule: { kind: 'remove' },
  setup: { kind: 'add', command: 'make setup' },
  record: null,
  pending: false
})
const plugged: ProjectState = { ...found, status: 'plugin', sources: { baseBranch: 'config', testsFull: 'config' } }

export default defineCheck({
  default: { requests: NONE },
  ru: { settings: { language: 'ru' }, requests: NONE },
  en: { settings: { language: 'en' }, requests: NONE },
  connect: { requests: project(found) },
  'connect en': { settings: { language: 'en' }, requests: project(found) },
  queue: { requests: project(plugged) },
  'queue en': { settings: { language: 'en' }, requests: project(plugged) },
  kit: {
    requests: project({
      ...found,
      status: 'kit',
      sources: { baseBranch: 'config', testsFull: 'config' },
      setup: { kind: 'kit-run', command: 'make setup' }
    })
  },
  'no gh': { requests: project({ ...found, gh: { ok: false, problem: 'missing', detail: '' } }) }
})
