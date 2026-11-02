#!/usr/bin/env python3
# The local server of `agent-queue review-doc --pages` and `--dir` (lib/review-doc.sh) and of `agent-queue review-app`
# (lib/review-app.sh), and the only way out of their review browser.
#
#   python3 -I lib/review-doc-server.py [--idle <seconds>] [--forward <host>:<port>] <directory> [<host>:<port>...]
#
# Listens on 127.0.0.1 only, on a free port, and prints «Serving HTTP on 127.0.0.1 port <port>» once it does. It serves
# the files of <directory> and never follows a symbolic link: <directory> is opened once at the start, and each request
# walks its path from that descriptor one name at a time without following a link (O_NOFOLLOW), so a link — to a file or
# a directory, inside <directory> or out of it, there at the start or put there later — answers 404, and so does
# anything that is neither a file nor a directory. A directory asked for without its slash is redirected to it, one with
# it serves its index.html (404 when that is missing or not a file); no directory is listed. It is also the HTTP proxy
# of the review browser, which sends every request through it, loopback ones too (--proxy-server with --proxy-bypass
# '<-loopback>'):
#   - a request for its own origin http://127.0.0.1:<port>/, in a proxy's absolute form or as a path, gets the file;
#   - a CONNECT to one of the <host>:<port> given — how a browser sends https and every WebSocket through a proxy — is
#     tunnelled to it;
#   - with --forward <host>:<port> — the stand of `review-app`, a loopback address: <host> 127.0.0.1 or localhost — a
#     request in absolute form for http://127.0.0.1:<port>/… or http://localhost:<port>/… goes on to <host>:<port>, any
#     method that is an HTTP token (GET, POST, PROPFIND, …; the local copy answers every method but GET and HEAD with
#     501, as before), as one request with «Connection: close» (the proxy headers dropped, the body of its
#     Content-Length passed on, a chunked body refused with 411), and its answer comes back as it is; a CONNECT to
#     either name on <port> (a WebSocket of the stand) is tunnelled to <host>:<port>;
#   - anything else is answered 403 and goes nowhere: another host, another port of 127.0.0.1, localhost, plain http to
#     an allowed host, another scheme. A redirect is no exception: the browser asks for its next hop the same way, and
#     that request is checked like any other.
# A tunnel holds at most one chunk read from each side and not yet written to the other; it ends when a side closes, or
# when nothing has been read or written for --idle seconds (300 by default), also when a side stops reading and a write
# to it cannot go on. Every other read and write of a connection has the same limit. Every request goes to stderr, a
# refused one as «blocked <request line>». Runs until it is stopped.
import http.server
import io
import os
import posixpath
import re
import select
import socket
import stat
import sys
import time
import urllib.parse
from http import HTTPStatus

# Seconds without any data moving before a connection is dropped.
IDLE = 300.0
# A method of HTTP: a token (RFC 9110, 5.6.2).
METHOD = re.compile(r"[!#$%&'*+.^_`|~0-9A-Za-z-]+")
USAGE = "usage: review-doc-server.py [--idle <seconds>] [--forward <host>:<port>] <directory> [<host>:<port>...]"


class Handler(http.server.SimpleHTTPRequestHandler):
    # Unbuffered: what a client sends right after its CONNECT goes into the tunnel, not into a buffer of the handler.
    rbufsize = 0
    origin = ""
    allowed = frozenset()
    # The descriptor of the directory served, opened at the start; the limit of a read or write (StreamRequestHandler).
    root = -1
    timeout = IDLE
    # --forward: the stand (host, port) and the names a request for it may use ({("127.0.0.1", port), ("localhost",
    # port)}); forwarding — this request goes on to the stand.
    forward = None
    stand = frozenset()
    forwarding = False

    def parse_request(self):
        self.forwarding = False
        if not super().parse_request():
            return False
        if self.command == "CONNECT":
            host, _, port = self.path.rpartition(":")
            return (host.lower(), port) in self.allowed or (host.lower(), port) in self.stand or self.refuse()
        if self.path.startswith("/"):
            return True
        url = urllib.parse.urlsplit(self.path)
        if url.scheme == "http" and url.netloc == self.origin:
            self.path = urllib.parse.urlunsplit(("", "", url.path or "/", url.query, ""))
            return True
        host, _, port = url.netloc.lower().rpartition(":")
        if url.scheme == "http" and (host, port) in self.stand:
            self.path = urllib.parse.urlunsplit(("", "", url.path or "/", url.query, ""))
            self.forwarding = True
            return True
        return self.refuse()

    def refuse(self):
        sys.stderr.write(f"blocked {self.requestline}\n")
        self.send_error(403, "Blocked by agent-queue review-doc: the review browser reaches only the local copy and the "
                        "allowed font and CDN hosts")
        return False

    def walk(self, names):
        """The descriptor of the file or directory at the path <names> under the root, each name opened without
        following a symbolic link; OSError for a link, a missing name, or what is neither a file nor a directory."""
        fd = os.dup(self.root)
        try:
            for name in names:
                if not stat.S_ISDIR(os.fstat(fd).st_mode):
                    raise NotADirectoryError(name)
                mode = os.stat(name, dir_fd=fd, follow_symlinks=False).st_mode
                if not (stat.S_ISREG(mode) or stat.S_ISDIR(mode)):
                    raise FileNotFoundError(name)
                # O_NOFOLLOW: a link put there since the stat is not followed either; O_NONBLOCK: nor does a pipe block.
                child = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
                os.close(fd)
                fd = child
            mode = os.fstat(fd).st_mode
            if not (stat.S_ISREG(mode) or stat.S_ISDIR(mode)):
                raise FileNotFoundError("/".join(names))
            return fd
        except BaseException:
            os.close(fd)
            raise

    def open_file(self, names):
        """The file object of the regular file at the path <names> under the root (see walk); OSError for anything else,
        a directory too. The descriptor is closed on every error, once: by this method until the FileIO owns it, then by
        the FileIO."""
        fd = self.walk(names)
        try:
            if not stat.S_ISREG(os.fstat(fd).st_mode):
                raise IsADirectoryError("/".join(names))
            raw = io.FileIO(fd, "rb")
        except BaseException:
            os.close(fd)
            raise
        try:
            return io.BufferedReader(raw)
        except BaseException:
            raw.close()
            raise

    def not_found(self):
        self.send_error(HTTPStatus.NOT_FOUND, "File not found")

    def do_GET(self):
        if self.forwarding:
            self.forward_request()
        else:
            super().do_GET()

    def do_HEAD(self):
        if self.forwarding:
            self.forward_request()
        else:
            super().do_HEAD()

    def other_method(self):
        """Any method but GET, HEAD and CONNECT: the stand gets it; the local copy answers as http.server always did."""
        if self.forwarding:
            self.forward_request()
        else:
            self.send_error(HTTPStatus.NOT_IMPLEMENTED, f"Unsupported method ({self.command!r})")

    def __getattr__(self, name):
        """do_<METHOD> of every method that is an HTTP token (RFC 9110: POST, PUT, PATCH, DELETE, OPTIONS, the
        methods of WebDAV, any other): other_method — http.server calls only the do_ methods it finds. Anything else is
        not found, and http.server answers 501 as it always did."""
        if name.startswith("do_") and METHOD.fullmatch(name[3:]):
            return self.other_method
        raise AttributeError(name)

    def forward_request(self):
        """The request to the stand as one request with «Connection: close»: its line in origin form, its headers but
        those of the proxy hop, its body of Content-Length; then the answer of the stand back to the browser until the
        stand closes. What the browser sends after the body is never read: it is no part of this request."""
        if self.headers.get("Transfer-Encoding"):
            self.send_error(411, "Length Required: agent-queue review-app passes a request body of Content-Length only")
            return
        try:
            length = int(self.headers.get("Content-Length") or 0)
            if length < 0:
                raise ValueError(length)
        except ValueError:
            self.send_error(400, "Bad Content-Length")
            return
        host, port = self.forward
        try:
            upstream = socket.create_connection((host, port), timeout=self.timeout)
        except OSError as error:
            self.send_error(502, f"Cannot reach the stand {host}:{port}: {error}")
            return
        self.close_connection = True
        with upstream:
            try:
                head = [f"{self.command} {self.path} {self.request_version}"]
                head += [f"{name}: {value}" for name, value in self.headers.items()
                         if name.lower() not in ("connection", "proxy-connection", "keep-alive", "proxy-authorization")]
                head.append("Connection: close")
                upstream.sendall(("\r\n".join(head) + "\r\n\r\n").encode("latin-1"))
                while length > 0:
                    data = self.rfile.read(min(length, 65536))
                    if not data:
                        return
                    upstream.sendall(data)
                    length -= len(data)
                while True:
                    data = upstream.recv(65536)
                    if not data:
                        return
                    self.connection.sendall(data)
            except OSError:
                return

    def send_head(self):
        path = self.path.split("#", 1)[0].split("?", 1)[0]
        try:
            path = urllib.parse.unquote(path, errors="surrogatepass")
        except UnicodeDecodeError:
            path = urllib.parse.unquote(path)
        names = [name for name in posixpath.normpath(path).split("/") if name not in ("", ".", "..")]
        try:
            fd = self.walk(names)
            try:
                directory = stat.S_ISDIR(os.fstat(fd).st_mode)
            finally:
                os.close(fd)
            if directory and not path.endswith("/"):
                url = urllib.parse.urlsplit(self.path)
                self.send_response(HTTPStatus.MOVED_PERMANENTLY)
                self.send_header("Location", urllib.parse.urlunsplit(url._replace(path=url.path + "/")))
                self.send_header("Content-Length", "0")
                self.end_headers()
                return None
            if directory:
                names = names + ["index.html"]
            elif path.endswith("/"):
                raise NotADirectoryError(path)
            file = self.open_file(names)
        except (OSError, ValueError):
            self.not_found()
            return None
        try:
            status = os.fstat(file.fileno())
            self.send_response(HTTPStatus.OK)
            self.send_header("Content-type", self.guess_type(names[-1]))
            self.send_header("Content-Length", str(status.st_size))
            self.send_header("Last-Modified", self.date_time_string(status.st_mtime))
            self.end_headers()
            return file
        except BaseException:
            file.close()
            raise

    def do_CONNECT(self):
        host, _, port = self.path.rpartition(":")
        if (host.lower(), port) in self.stand and (host.lower(), port) not in self.allowed:
            host, port = self.forward
        try:
            upstream = socket.create_connection((host.strip("[]"), int(port)), timeout=30)
        except (OSError, ValueError) as error:
            self.send_error(502, f"Cannot reach {self.path}: {error}")
            return
        with upstream:
            self.send_response(200, "Connection established")
            self.end_headers()
            self.close_connection = True
            self.relay(self.connection, upstream)

    def relay(self, client, upstream):
        """Copies bytes both ways, non-blocking, holding at most one chunk per direction: a side is read only once what
        was read from it before has been written to the other. Ends when a side has closed and what it sent is
        written, on an error, or when nothing has moved for self.timeout seconds."""
        peer = {client: upstream, upstream: client}
        held = {client: b"", upstream: b""}
        closed = set()
        for sock in peer:
            sock.setblocking(False)
        deadline = time.monotonic() + self.timeout
        try:
            while not any(sock in closed and not held[sock] for sock in peer):
                left = deadline - time.monotonic()
                if left <= 0:
                    return
                readers = [sock for sock in peer if not held[sock] and sock not in closed]
                writers = [peer[sock] for sock in peer if held[sock]]
                readable, writable, _ = select.select(readers, writers, [], left)
                moved = False
                for sock in readable:
                    data = sock.recv(65536)
                    if data:
                        held[sock] = data
                        moved = True
                    else:
                        closed.add(sock)
                for sock in writable:
                    source = peer[sock]
                    try:
                        sent = sock.send(held[source])
                    except BlockingIOError:
                        continue
                    held[source] = held[source][sent:]
                    moved = moved or sent > 0
                if moved:
                    deadline = time.monotonic() + self.timeout
        except OSError:
            return


def main():
    args = sys.argv[1:]
    idle = IDLE
    forward = None
    while args[:1] in (["--idle"], ["--forward"]):
        if args[0] == "--idle":
            try:
                idle = float(args[1])
            except (IndexError, ValueError):
                idle = 0
            if not 0 < idle <= 86400:
                sys.exit("review-doc-server.py: --idle needs a number of seconds above 0, a day at most.")
        else:
            host, _, port = (args[1] if len(args) > 1 else "").rpartition(":")
            if host.lower() not in ("127.0.0.1", "localhost") or not port.isdigit() or not 0 < int(port) < 65536:
                sys.exit("review-doc-server.py: --forward needs <host>:<port> of a stand on 127.0.0.1 or localhost.")
            forward = (host.lower(), int(port))
        args = args[2:]
    if not args:
        sys.exit(USAGE)
    allowed = set()
    for target in args[1:]:
        host, _, port = target.rpartition(":")
        if not host or not port.isdigit():
            sys.exit(f"review-doc-server.py: {target} is not <host>:<port>.")
        allowed.add((host.lower(), port))
    try:
        Handler.root = os.open(args[0], os.O_RDONLY | os.O_DIRECTORY)
    except OSError as error:
        sys.exit(f"review-doc-server.py: cannot open the directory {args[0]}: {error}")
    Handler.timeout = idle
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    port = server.server_address[1]
    Handler.origin = f"127.0.0.1:{port}"
    Handler.allowed = frozenset(allowed)
    if forward is not None:
        Handler.forward = forward
        Handler.stand = frozenset({("127.0.0.1", str(forward[1])), ("localhost", str(forward[1]))})
    print(f"Serving HTTP on 127.0.0.1 port {port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
