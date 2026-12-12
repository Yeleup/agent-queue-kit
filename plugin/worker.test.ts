// `orca plugin test` (tests/plugin.sh runs it): the worker keeps the tooltip of the status bar item in the language of
// the setting `language`.
import { assert, hostError, mockHost, mount, mountWorker, test } from 'orca/testing'
import { settings } from 'orca'
import * as worker from './worker.ts'
import * as panelModule from './panel.tsx'
import { texts } from './i18n.ts'

test('at start, the status bar item gets the tooltip of the default language (Russian)', async () => {
  const running = await mountWorker(worker)
  assert.deepEqual(running.host.callsOf('statusBar.update'), [{ id: 'queue', tooltip: texts('ru').statusTooltip }])
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('with the setting «English», the tooltip is English', async () => {
  const running = await mountWorker(worker, { host: mockHost({ settings: { language: 'en' } }) })
  assert.deepEqual(running.host.callsOf('statusBar.update'), [{ id: 'queue', tooltip: texts('en').statusTooltip }])
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('a change of the setting switches the tooltip of the running worker', async () => {
  // The setting changes on the host the worker runs on — here through the settings API of a panel on the same host,
  // as when the person picks another language in Settings.
  const host = mockHost()
  const running = await mountWorker(worker, { host })
  const panel = await mount(panelModule, { host })
  await settings.set('language', 'en')
  await panel.settled()
  assert.deepEqual(running.host.callsOf('statusBar.update'), [
    { id: 'queue', tooltip: texts('ru').statusTooltip },
    { id: 'queue', tooltip: texts('en').statusTooltip }
  ])
  assert.deepEqual(running.refusals, [])
  panel.unmount()
  await running.deactivate()
})

test('a host without a status bar: the worker logs it and goes on', async () => {
  const host = mockHost({
    results: {
      'statusBar.update': () => {
        throw hostError('not_permitted', 'no status bar here')
      }
    }
  })
  const running = await mountWorker(worker, { host })
  assert.ok(running.logs.some((line) => line.includes('statusBar.update failed')))
  await running.deactivate()
})

test('settings Orca does not answer: the tooltip of the default language, the worker goes on', async () => {
  const host = mockHost({
    results: {
      'settings.get': () => {
        throw hostError('unavailable', 'no settings')
      }
    }
  })
  const running = await mountWorker(worker, { host })
  assert.deepEqual(running.host.callsOf('statusBar.update'), [{ id: 'queue', tooltip: texts('ru').statusTooltip }])
  assert.ok(running.logs.some((line) => line.includes('the setting language was not read')))
  await running.deactivate()
})
