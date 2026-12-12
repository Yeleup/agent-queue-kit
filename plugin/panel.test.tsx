// `orca plugin test` (tests/plugin.sh runs it): the panel says that no project is connected, in the language of the
// setting `language`, and follows a change of the setting while it is open.
import { afterEach, assert, hostError, mockHost, mount, test, type TestPanel } from 'orca/testing'
import { settings } from 'orca'
import * as panelModule from './panel.tsx'

let panel: TestPanel | undefined
afterEach(() => panel?.unmount())

test('without a language set, the panel speaks Russian: «Проект не подключён»', async () => {
  panel = await mount(panelModule)
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'EmptyState "Проект не подключён"'])
  assert.ok(panel.find({ type: 'EmptyState', text: /Здесь появятся настройки очереди проекта/ }))
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.warnings, [])
  assert.deepEqual(panel.refusals, [])
})

test('the setting «English» gives the English panel', async () => {
  panel = await mount(panelModule, { host: mockHost({ settings: { language: 'en' } }) })
  assert.deepEqual(panel.summary(), ['Heading "Agent Queue"', 'EmptyState "Project not connected"'])
  assert.ok(panel.find({ type: 'EmptyState', text: /queue settings and its tasks will appear here/ }))
  assert.deepEqual(panel.refusals, [])
})

test('a change of the setting in Settings switches the open panel', async () => {
  const host = mockHost({ settings: { language: 'ru' } })
  panel = await mount(panelModule, { host })
  assert.ok(panel.find({ type: 'EmptyState', label: 'Проект не подключён' }))
  await settings.set('language', 'en')
  await panel.settled()
  assert.ok(panel.find({ type: 'EmptyState', label: 'Project not connected' }))
  await settings.set('language', 'ru')
  await panel.settled()
  assert.ok(panel.find({ type: 'EmptyState', label: 'Проект не подключён' }))
  assert.deepEqual(panel.refusals, [])
})

test('an unknown value of the setting is the default language, never an empty panel', async () => {
  panel = await mount(panelModule, { host: mockHost({ settings: { language: 'de' } }) })
  assert.ok(panel.find({ type: 'EmptyState', label: 'Проект не подключён' }))
})

test('settings Orca does not answer: the panel still shows, in the default language', async () => {
  const host = mockHost({
    results: {
      'settings.get': () => {
        throw hostError('unavailable', 'no settings')
      }
    }
  })
  panel = await mount(panelModule, { host })
  assert.ok(panel.find({ type: 'EmptyState', label: 'Проект не подключён' }))
  assert.deepEqual(panel.errors, [])
})
