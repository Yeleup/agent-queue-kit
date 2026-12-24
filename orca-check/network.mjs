// The network of the trial (orca-check/probe.mjs). The sandbox has a network of its own with nothing but its loopback:
// the MCP server of the owner's plugin listens on a fixed port of 127.0.0.1, and in the owner's network the trial would
// take its answers for those of the plugin under test. The way out is one CONNECT proxy, outside the sandbox, on a unix
// socket the sandbox sees; inside, `Forward` carries 127.0.0.1:<port> to that socket, and HTTPS_PROXY names the port.
// The proxy lets through GitHub and Claude only: the agent of the trial reaches nothing else, no server among it.
//
// The loss of the connection of line 6 is `Forward.cut()`: every open connection is dropped, new ones are refused, until
// `restore()`.
import { connect, createServer } from 'node:net'

/** What the trial needs: GitHub (gh, git) and Claude. */
export const ALLOWED = ['github.com', 'githubusercontent.com', 'anthropic.com', 'claude.ai', 'claude.com']

/** Whether the proxy connects to a host: one of ALLOWED or its subdomain, on the port of HTTPS. */
export function allowed(host, port) {
  const name = host.toLowerCase().replace(/\.$/, '')
  return port === 443 && ALLOWED.some((a) => name === a || name.endsWith(`.${a}`))
}

/** «CONNECT host:port HTTP/1.1» as host and port; null for anything else. */
export function target(line) {
  const m = /^CONNECT ([^\s:]+):([0-9]{1,5}) HTTP\/1\.[01]$/.exec(line.trim())
  return m ? { host: m[1], port: Number(m[2]) } : null
}

const quiet = (socket) => {
  socket.on('error', () => socket.destroy())
}

/** Joins two sockets; the end of one ends the other. */
function join(a, b) {
  a.pipe(b)
  b.pipe(a)
  a.on('close', () => b.destroy())
  b.on('close', () => a.destroy())
}

/** The CONNECT proxy on a unix socket (or a port, for the tests); `refused` hears every host it did not connect to. */
export async function startProxy(at, refused = () => undefined) {
  const open = new Set()
  const server = createServer((client) => {
    open.add(client)
    client.on('close', () => open.delete(client))
    quiet(client)
    let head = Buffer.alloc(0)
    const read = (chunk) => {
      head = Buffer.concat([head, chunk])
      const end = head.indexOf('\r\n\r\n')
      if (end < 0) {
        if (head.length > 16_384) client.destroy()
        return
      }
      client.off('data', read)
      client.pause()
      const to = target(head.subarray(0, head.indexOf('\r\n')).toString('latin1'))
      if (to === null || !allowed(to.host, to.port)) {
        refused(to === null ? '(not a CONNECT)' : `${to.host}:${to.port}`)
        client.end('HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n')
        return
      }
      const rest = head.subarray(end + 4)
      const remote = connect(to.port, to.host)
      quiet(remote)
      client.on('close', () => remote.destroy())
      remote.on('error', () => client.destroyed || client.end('HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n'))
      remote.on('connect', () => {
        client.write('HTTP/1.1 200 Connection Established\r\n\r\n')
        if (rest.length > 0) remote.write(rest)
        join(client, remote)
      })
    }
    client.on('data', read)
  })
  await new Promise((resolve, reject) => {
    server.once('error', reject)
    server.listen(at, resolve)
  })
  return {
    server,
    close: () =>
      new Promise((resolve) => {
        for (const s of open) s.destroy()
        server.close(() => resolve())
      })
  }
}

/** The other end inside the sandbox: a port of its loopback carried to the unix socket of the proxy. */
export class Forward {
  constructor(to) {
    this.to = to
    this.open = new Set()
    this.off = false
    this.server = null
  }

  /** Listens on a free port of 127.0.0.1 (or the one given) and answers it. */
  async start(port = 0) {
    const server = createServer((client) => {
      quiet(client)
      if (this.off) return void client.destroy()
      const remote = connect(this.to)
      quiet(remote)
      for (const s of [client, remote]) {
        this.open.add(s)
        s.on('close', () => this.open.delete(s))
      }
      join(client, remote)
    })
    this.server = server
    await new Promise((resolve, reject) => {
      server.once('error', reject)
      server.listen(port, '127.0.0.1', resolve)
    })
    return server.address().port
  }

  /** The connection is lost: what is open is dropped, what comes is refused. */
  cut() {
    this.off = true
    for (const s of this.open) s.destroy()
  }

  restore() {
    this.off = false
  }

  async close() {
    this.cut()
    await new Promise((resolve) => (this.server === null ? resolve() : this.server.close(() => resolve())))
  }
}
