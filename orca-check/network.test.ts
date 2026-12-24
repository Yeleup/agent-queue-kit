import { connect, createServer } from 'node:net'
import type { AddressInfo, Socket } from 'node:net'
import { assert, test } from 'orca/testing'
import { Forward, allowed, startProxy, target } from './network.mjs'

const say = (port: number, words: string) =>
  new Promise<string>((resolve) => {
    let got = ''
    const s = connect(port, '127.0.0.1', () => s.write(words))
    s.on('data', (d) => (got += d))
    s.on('error', () => resolve('refused'))
    s.on('close', () => resolve(got))
  })

test('the network of the trial: GitHub and Claude on port 443, nothing else', () => {
  for (const host of ['github.com', 'api.github.com', 'objects.githubusercontent.com', 'api.anthropic.com', 'GitHub.com', 'claude.ai']) assert.equal(allowed(host, 443), true, host)
  for (const host of ['example.com', 'notgithub.com', 'github.com.example.com', 'localhost', '10.0.0.1']) assert.equal(allowed(host, 443), false, host)
  assert.equal(allowed('github.com', 22), false)
  assert.deepEqual(target('CONNECT api.github.com:443 HTTP/1.1'), { host: 'api.github.com', port: 443 })
  assert.equal(target('GET http://github.com/ HTTP/1.1'), null)
})

test('the proxy refuses what is not allowed, and says what it was', async () => {
  const refused: string[] = []
  const proxy = await startProxy(0, (h: string) => refused.push(h))
  const port = (proxy.server.address() as AddressInfo).port
  assert.match(await say(port, 'CONNECT example.com:443 HTTP/1.1\r\n\r\n'), /^HTTP\/1\.1 403/)
  assert.match(await say(port, 'GET / HTTP/1.1\r\n\r\n'), /^HTTP\/1\.1 403/)
  assert.deepEqual(refused, ['example.com:443', '(not a CONNECT)'])
  await proxy.close()
})

test('the lost connection: what is open drops, what comes is refused, until it is restored', async () => {
  const open = new Set<Socket>()
  const echo = createServer((s) => {
    open.add(s)
    s.on('error', () => undefined)
    s.on('data', (d) => s.write(d))
  })
  await new Promise<void>((r) => echo.listen(0, '127.0.0.1', r))
  const forward = new Forward((echo.address() as AddressInfo).port)
  const port = await forward.start()
  const s = connect(port, '127.0.0.1')
  s.on('error', () => undefined)
  const first = await new Promise((resolve) => {
    s.once('data', (d) => resolve(String(d)))
    s.write('one')
  })
  assert.equal(first, 'one')
  const dropped = new Promise((resolve) => s.once('close', () => resolve(true)))
  forward.cut()
  assert.equal(await dropped, true)
  assert.ok(['', 'refused'].includes(await say(port, 'two')))
  forward.restore()
  const back = connect(port, '127.0.0.1', () => back.write('three'))
  assert.equal(await new Promise((resolve) => back.once('data', (d) => resolve(String(d)))), 'three')
  back.destroy()
  await forward.close()
  for (const o of open) o.destroy()
  await new Promise((r) => echo.close(r))
})
