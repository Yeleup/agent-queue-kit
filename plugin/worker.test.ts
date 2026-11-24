// `orca plugin test .` (tests/plugin-check.sh runs it): the worker and its status bar item.
import { readFileSync } from 'node:fs'
import { assert, mountWorker, test } from 'orca/testing'
import * as worker from './worker.ts'
import { readKitVersion, statusText, statusTooltip } from './version.ts'

const manifest = JSON.parse(readFileSync(new URL('../orca-plugin.json', import.meta.url), 'utf8')) as {
  version: string
}

test('the status bar item shows the version of orca-plugin.json', async () => {
  const running = await mountWorker(worker)
  // callsOf gives the params of each call of the method.
  assert.deepEqual(running.host.callsOf('statusBar.update'), [
    { id: 'kit', text: `кит ${manifest.version}`, tooltip: `agent-queue-kit ${manifest.version}` }
  ])
  assert.deepEqual(running.refusals, [])
  await running.deactivate()
})

test('the command of the status bar item and the panel request answer with the version', async () => {
  const running = await mountWorker(worker)
  assert.equal(await running.command('kit.open'), `agent-queue-kit ${manifest.version}`)
  assert.deepEqual(await running.request('kit.version'), { version: manifest.version })
  await running.deactivate()
})

test('an unreadable manifest gives no version, never a wrong one', () => {
  assert.equal(readKitVersion(new URL('./no-such-manifest.json', import.meta.url)), null)
  assert.equal(statusText(null), 'кит')
  assert.equal(statusTooltip(null), 'agent-queue-kit: версия неизвестна')
  assert.equal(statusText('1.7.0'), 'кит 1.7.0')
})
