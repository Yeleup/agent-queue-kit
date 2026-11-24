// `orca plugin test .` (tests/plugin-check.sh runs it): the panel shows what the worker answers.
import { afterEach, assert, hostError, mockHost, mount, test, type TestPanel } from 'orca/testing'
import * as panelModule from './panel.tsx'

let panel: TestPanel | undefined
afterEach(() => panel?.unmount())

test('the panel shows the version the worker answers', async () => {
  panel = await mount(panelModule, { host: mockHost({ requests: { 'kit.version': () => ({ version: '1.7.0' }) } }) })
  assert.ok(panel.find({ text: 'Версия 1.7.0' }))
  assert.deepEqual(panel.errors, [])
  assert.deepEqual(panel.refusals, [])
})

test('a failed request is named, never shown as a version', async () => {
  panel = await mount(panelModule, {
    host: mockHost({
      requests: {
        'kit.version': () => {
          throw hostError('unavailable', 'no worker')
        }
      }
    })
  })
  assert.ok(panel.find({ text: /Версия не прочитана/ }))
  assert.equal(panel.find({ text: /^Версия \d/ }), null)
})
