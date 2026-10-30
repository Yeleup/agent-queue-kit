#!/usr/bin/env python3
# The local server of `agent-queue review-doc --pages` (lib/review-doc.sh) and the only way out of its review browser.
#
#   python3 -I lib/review-doc-server.py <directory> [<host>:<port>...]
#
# Listens on 127.0.0.1 only, on a free port, and prints «Serving HTTP on 127.0.0.1 port <port>» once it does. It serves
# the files of <directory>, as `python3 -m http.server` does, and it is the HTTP proxy of the review browser, which
# sends every request through it, loopback ones too (--proxy-server with --proxy-bypass '<-loopback>'):
#   - a request for its own origin http://127.0.0.1:<port>/, in a proxy's absolute form or as a path, gets the file;
#   - a CONNECT to one of the <host>:<port> given — how a browser sends https and every WebSocket through a proxy — is
#     tunnelled to it;
#   - anything else is answered 403 and goes nowhere: another host, another port of 127.0.0.1, localhost, plain http to
#     an allowed host, another scheme. A redirect is no exception: the browser asks for its next hop the same way, and
#     that request is checked like any other.
# Every request goes to stderr, a refused one as «blocked <request line>». Runs until it is stopped.
import functools
import http.server
import select
import socket
import sys
import urllib.parse

# Seconds a tunnel may stay silent before it is closed.
IDLE = 300


class Handler(http.server.SimpleHTTPRequestHandler):
    # Unbuffered: what a client sends right after its CONNECT goes into the tunnel, not into a buffer of the handler.
    rbufsize = 0
    origin = ""
    allowed = frozenset()

    def parse_request(self):
        if not super().parse_request():
            return False
        if self.command == "CONNECT":
            host, _, port = self.path.rpartition(":")
            return (host.lower(), port) in self.allowed or self.refuse()
        if self.path.startswith("/"):
            return True
        url = urllib.parse.urlsplit(self.path)
        if url.scheme == "http" and url.netloc == self.origin:
            self.path = urllib.parse.urlunsplit(("", "", url.path or "/", url.query, ""))
            return True
        return self.refuse()

    def refuse(self):
        sys.stderr.write(f"blocked {self.requestline}\n")
        self.send_error(403, "Blocked by agent-queue review-doc: the review browser reaches only the local copy and the "
                        "allowed font and CDN hosts")
        return False

    def do_CONNECT(self):
        host, _, port = self.path.rpartition(":")
        try:
            upstream = socket.create_connection((host.strip("[]"), int(port)), timeout=30)
        except (OSError, ValueError) as error:
            self.send_error(502, f"Cannot reach {self.path}: {error}")
            return
        with upstream:
            upstream.settimeout(None)
            self.send_response(200, "Connection established")
            self.end_headers()
            self.close_connection = True
            peers = {self.connection: upstream, upstream: self.connection}
            while True:
                ready, _, _ = select.select(list(peers), [], [], IDLE)
                if not ready:
                    return
                for sock in ready:
                    try:
                        data = sock.recv(65536)
                        if data:
                            peers[sock].sendall(data)
                    except OSError:
                        return
                    if not data:
                        return


def main():
    if len(sys.argv) < 2:
        sys.exit("usage: review-doc-server.py <directory> [<host>:<port>...]")
    allowed = set()
    for target in sys.argv[2:]:
        host, _, port = target.rpartition(":")
        if not host or not port.isdigit():
            sys.exit(f"review-doc-server.py: {target} is not <host>:<port>.")
        allowed.add((host.lower(), port))
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Handler, directory=sys.argv[1]))
    port = server.server_address[1]
    Handler.origin = f"127.0.0.1:{port}"
    Handler.allowed = frozenset(allowed)
    print(f"Serving HTTP on 127.0.0.1 port {port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
