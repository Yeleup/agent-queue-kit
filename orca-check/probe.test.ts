import { readFile } from 'node:fs/promises'
import { assert, test } from 'orca/testing'
import { sandboxArgs } from './probe.mjs'

const at = { home: '/h', box: '/w/box', tmp: '/w/tmp', app: '/w/app', xvfb: '/w/xvfb', plugin: '/w/plugin', kit: '/w/kit', command: ['node', '/tmp/trial/kit/inside.mjs'] }

test('the sandbox of the trial: nothing of the owner is written, its network and processes are its own', () => {
  const line = ` ${sandboxArgs(at).map((a: string) => a.replace(/\\/g, '/')).join(' ')} `
  assert.ok(line.startsWith(' --ro-bind / / '))
  // What is writable: two directories of the trial, and layers that vanish.
  assert.deepEqual([...line.matchAll(/ --bind (\S+) (\S+)/g)].map((m) => [m[1], m[2]]), [['/w/tmp', '/tmp'], ['/w/box', '/tmp/trial']])
  assert.ok(line.includes(' --overlay-src /h --tmp-overlay /h '))
  for (const flag of ['--unshare-net', '--unshare-pid', '--unshare-ipc', '--die-with-parent']) assert.ok(line.includes(` ${flag} `), flag)
  // After the layer over the home directory, or it would show them again.
  for (const dir of ['/h/.ssh', '/h/.config/orca', '/h/.local/share/keyrings', '/run/user']) assert.ok(line.indexOf(` --tmpfs ${dir} `) > line.indexOf('--tmp-overlay'), dir)
  assert.ok(line.endsWith(' node /tmp/trial/kit/inside.mjs '))
  assert.equal(sandboxArgs({ ...at, xvfb: null }).includes('/tmp/trial/xvfb'), false)
})

test("the task of the trial and its project agree: the files its tests ask for, the setup's mark, the model", async () => {
  const file = (name: string) => readFile(new URL(name, import.meta.url), 'utf8')
  const [task, tests, setup, inside, config] = await Promise.all(['probe-task.md', 'probe-repo/tests.sh', 'probe-repo/orca.yaml', 'inside.mjs', 'probe-repo/.agent-queue/config.json'].map(file))
  for (const name of ['rule.txt', 'answer.txt', 'after.txt']) assert.ok(task.includes(`trials/{{id}}/${name}`) && tests.includes(name), name)
  assert.ok(setup.includes('.trial/setup.txt') && inside.includes("'.trial/setup.txt'"))
  assert.match(setup, /setupAgentStartupPolicy: wait-for-setup/)
  const { plugin } = JSON.parse(config)
  assert.equal(plugin.queue, 'plugin')
  assert.ok(plugin.model && plugin.effort, 'line 3 compares both')
})
