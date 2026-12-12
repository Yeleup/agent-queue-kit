// `orca plugin check` renders the panel once per scenario, each with the worker on a fresh host (tests/plugin.sh reads
// what each one drew): Orca without git projects in the default language and in each language of the setting
// `language`; the form «Проект ещё не подключён» of screen A1; a project of the kit; a computer without gh. The worker's
// answers about a project are stand-ins (`requests`): a check never runs git or gh on this computer.
import { defineCheck } from 'orca/testing'
import { DATA_RULE_TEMPLATE } from './config.ts'
import type { ProjectState } from './protocol.ts'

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

const project = (state: ProjectState) => ({
  'queue.projects': { projects: [PROJECT], current: 'p1' },
  'queue.project': state,
  'queue.checkState': null
})

export default defineCheck({
  default: { requests: NONE },
  ru: { settings: { language: 'ru' }, requests: NONE },
  en: { settings: { language: 'en' }, requests: NONE },
  connect: { requests: project(found) },
  'connect en': { settings: { language: 'en' }, requests: project(found) },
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
