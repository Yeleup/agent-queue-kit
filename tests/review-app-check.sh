#!/usr/bin/env bash
# Check of `agent-queue review-app` (lib/review-app.sh) with a fake codex and npx first in PATH and a small real stand
# (python3 http.server answering GET and POST) started by the commands of autopilot.app: the stand starts in the given
# checkout with the mark of the run and answers before codex starts; codex gets exec --json -s read-only --ephemeral -C
# <checkout> -o <report>, the -c settings of the review browser of review-doc (npx of the pinned @playwright/mcp, the
# local copy, the stand under 127.0.0.1 and localhost and the font and CDN hosts as allowed origins, the local server as
# the proxy) and a prompt with the criteria of the request, the screens of docs/mvp/maket/ with their URLs (index.html
# first) and docs/mvp/tz.md verbatim; the browser (codex plays it) reaches through the proxy the stand under both names
# — GET, a POST and a PROPFIND with their body —, the screens of the copy and nothing else (another local port: 403, a
# PROPFIND too, it gets no request; a PROPFIND to the copy: 501 as before); exit 0 and 4 with the report on stdout and in --output only after a completed browser_navigate to the
# stand, exit 1 when codex never opened the stand (the screens of the mock-up only) or never called the browser; after
# success, changes, an error, --timeout and a signal: `down` ran once in the checkout, no process of the stand or the
# browser remains (a stand that keeps its command in the foreground and ignores `down`, too), the address answers no
# more, the local server is gone and the temporary directory is empty; refusals before anything starts — no
# autopilot.app in the config, no request, no checkout, no tz.md, no screen, a symbolic link in maket/, a canvas in
# maket/ without its runtime, with a canvas.json that is no object with boards or without a screen (an index.html next
# to it does not make it an HTML mock-up), --output or a TMPDIR inside a checkout, a TMPDIR too long, something
# answering at the address already (`up` never runs) —; a checkout whose docs/mvp/maket/ is the approved Design canvas
# (the old HTML pages gone): the prompt lists the screens of maket/project/canvas.json in its order with their URLs,
# sizes and the notes (no component of ds/) and the words of the canvas, and the browser gets each screen from the copy
# with the support.js next to it, the runtime of the canvas, while the stand is used and stopped as before; `up`
# failing or the stand never answering within --wait: exit 1, `down` ran, nothing left; `up` failing after the stand
# answered — at once, or while codex runs —: exit 1, nothing on stdout or in --output, `down` ran, nothing left; `down`
# failing after the review: exit 1, the report not used; no npx or python3: exit 1 before anything.
#
#   bash tests/review-app-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# In /tmp: the review browser needs a short TMPDIR, whatever the caller's is.
T="$(mktemp -d -p /tmp)"
# The stand, the browsers and the forbidden server a failed check may leave go with the directory.
trap 'cat "$T"/fake/*-pids 2>/dev/null | xargs -r kill -9 2>/dev/null; rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
export HOME="$T/home" FAKE="$T/fake"
mkdir -p "$HOME" "$T/bin" "$FAKE" "$T/in" "$T/tmp" "$T/elsewhere"

# free_port: a port nobody listens on now.
free_port() { python3 -I -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()'; }

# --- the stand: GET answers «Магазин <path>», POST and PROPFIND echo their body; every request line goes to
# $FAKE/stand-requests -------------------------------------------------------------------------------------------------
cat >"$T/stand.py" <<'EOF'
import http.server, os, sys
log = os.environ["FAKE"] + "/stand-requests"
class H(http.server.BaseHTTPRequestHandler):
    def answer(self, body):
        with open(log, "a") as f:
            f.write(f"{self.command} {self.path} {self.headers.get('Host')}\n")
        data = body.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)
    def do_GET(self): self.answer("Магазин " + self.path)
    def do_HEAD(self): self.answer("")
    def do_POST(self): self.answer("echo " + self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode())
    def do_PROPFIND(self): self.answer("propfind " + self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode())
    def log_message(self, *args): pass
with open(os.environ["FAKE"] + "/stand-pids", "a") as f:
    f.write(f"{os.getpid()}\n")
with open(os.environ["FAKE"] + "/stand-env", "w") as f:
    f.write(os.environ.get("AGENT_QUEUE_REVIEW_STAND", "") + "\n" + os.getcwd() + "\n")
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
EOF
# The stand's commands, as $FAKE/stand-mode says: background (up returns, the server stays), foreground (up is the
# server), fail (up fails), never (up returns, nothing answers), answer-fail (up starts the server, waits until it
# answers, then fails), late-fail (up starts the server, then fails once codex has started — $FAKE/up-exited says so);
# down logs itself and stops the server it started — unless $FAKE/down-mode says ignore (it does nothing) or fail
# (exit 5).
cat >"$T/stand.sh" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    up)
        printf 'up %s\n' "$PWD" >>"$FAKE/updown"
        case "$(cat "$FAKE/stand-mode")" in
            background) python3 -I "$STAND_PY" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 & ;;
            foreground) exec python3 -I "$STAND_PY" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 ;;
            fail) echo "stand: no docker here" >&2; exit 3 ;;
            never) ;;
            answer-fail | late-fail)
                python3 -I "$STAND_PY" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 &
                for _ in $(seq 100); do
                    (exec 3<>"/dev/tcp/127.0.0.1/$(cat "$FAKE/port")") 2>/dev/null && break
                    sleep 0.1
                done
                if [ "$(cat "$FAKE/stand-mode")" = late-fail ]; then
                    for _ in $(seq 200); do
                        [ ! -e "$FAKE/codex-started" ] || break
                        sleep 0.1
                    done
                    touch "$FAKE/up-exited"
                fi
                echo "stand: migrations failed" >&2
                exit 7
                ;;
        esac
        ;;
    down)
        printf 'down %s\n' "$PWD" >>"$FAKE/updown"
        case "$(cat "$FAKE/down-mode" 2>/dev/null)" in
            ignore) ;;
            fail) echo "stand: cannot stop" >&2; exit 5 ;;
            *) [ ! -s "$FAKE/stand-pids" ] || xargs -r kill <"$FAKE/stand-pids" 2>/dev/null || true ;;
        esac
        ;;
esac
EOF
chmod +x "$T/stand.sh"
export STAND_PY="$T/stand.py"

# --- the fake codex ---------------------------------------------------------------------------------------------------
cat >"$T/bin/codex" <<'EOF'
#!/usr/bin/env bash
# Fake codex: keeps its arguments, its stdin and its parent's command line, starts the review browser from its -c
# settings (the fake npx, detached as Playwright starts a browser) and plays it through the --proxy-server as $FAKE/mode
# says: browse — GET the stand under both names, a POST and a PROPFIND to it, every screen of THE MOCK-UP, and the
# forbidden port; maket-only — the screens only; then the events of the calls (--json) and a report. With
# $FAKE/wait-up it first waits until the stand's up has failed ($FAKE/up-exited, stand mode late-fail).
set -euo pipefail
echo call >>"$FAKE/calls"
touch "$FAKE/codex-started"
if [ -e "$FAKE/wait-up" ]; then
    for _ in $(seq 100); do
        [ ! -e "$FAKE/up-exited" ] || break
        sleep 0.1
    done
    sleep 0.5
fi
ARGS=("$@")
conf() {
    local prev="" arg
    for arg in "${ARGS[@]}"; do
        if [ "$prev" = -c ] && [[ "$arg" == "mcp_servers.agent_queue_browser.$1="* ]]; then
            printf '%s\n' "${arg#*=}"
            return 0
        fi
        prev="$arg"
    done
    return 1
}
start_browser() {
    local command cwd env args=()
    command="$(conf command | jq -r .)"
    mapfile -t args < <(conf args | jq -r '.[]')
    cwd="$(conf cwd | jq -r .)"
    env="$(conf env | sed -E 's/([{,])([A-Z_]+)=/\1"\2":/g')"
    rm -f "$FAKE/browser-pid"
    (
        cd "$cwd"
        AGENT_QUEUE_REVIEW_BROWSER="$(jq -r .AGENT_QUEUE_REVIEW_BROWSER <<<"$env")" TMPDIR="$(jq -r .TMPDIR <<<"$env")" \
            exec setsid "$command" "${args[@]}" </dev/null >/dev/null 2>&1
    ) &
    for _ in $(seq 50); do
        [ ! -s "$FAKE/browser-pid" ] || return 0
        sleep 0.1
    done
}
# ask <proxy> <request> <file>: one request (its head and body as given) to the proxy, the body of the answer to <file>,
# the status code on stdout.
ask() {
    local proxy="${1#http://}"
    exec 3<>"/dev/tcp/${proxy%:*}/${proxy#*:}"
    printf '%b' "$2" >&3
    cat <&3 >"$3.raw"
    exec 3<&-
    sed '1,/^\r$/d' "$3.raw" >"$3"
    head -n 1 "$3.raw" | cut -d ' ' -f 2
    rm -f "$3.raw"
}
event() {
    jq -nc --arg tool "$1" --arg url "$2" --arg status "$3" '{type: "item.completed", item: {id: "item_1",
        type: "mcp_tool_call", server: "agent_queue_browser", tool: $tool, arguments: {url: $url}, result: null, error: null, status: $status}}'
}
printf '%s\n' "$@" >"$FAKE/args"
tr '\0' ' ' <"/proc/$PPID/cmdline" >"$FAKE/parent"
cat >"$FAKE/stdin"
out="" prev=""
for arg in "$@"; do
    [ "$prev" != -o ] || out="$arg"
    prev="$arg"
done
mode="$(cat "$FAKE/mode")"
start_browser
allowed="$(conf args | jq -r '.[index("--allowed-origins") + 1]')"
printf '%s\n' "$allowed" >"$FAKE/allowed"
origin="${allowed%%;*}"
proxy="$(conf args | jq -r '.[index("--proxy-server") + 1]')"
port="$(cat "$FAKE/port")"
rm -rf "$FAKE/got"
mkdir -p "$FAKE/got"
echo '{"type":"thread.started","thread_id":"t1"}'
if [ "$mode" != maket-only ] && [ "$mode" != silent-browser ]; then
    {
        echo "$(ask "$proxy" "GET http://127.0.0.1:$port/catalog?page=2 HTTP/1.1\r\nHost: 127.0.0.1:$port\r\nConnection: keep-alive\r\nProxy-Connection: keep-alive\r\n\r\n" "$FAKE/got/stand") stand"
        echo "$(ask "$proxy" "GET http://localhost:$port/cart HTTP/1.1\r\nHost: localhost:$port\r\n\r\n" "$FAKE/got/alias") alias"
        echo "$(ask "$proxy" "POST http://127.0.0.1:$port/order HTTP/1.1\r\nHost: 127.0.0.1:$port\r\nContent-Length: 11\r\n\r\nbouquet=red" "$FAKE/got/post") post"
        echo "$(ask "$proxy" "GET http://127.0.0.1:$(cat "$FAKE/forbidden-port")/x HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n" "$FAKE/got/forbidden") forbidden"
        echo "$(ask "$proxy" "CONNECT 127.0.0.1:$(cat "$FAKE/forbidden-port") HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n" "$FAKE/got/forbidden-connect") forbidden-connect"
        echo "$(ask "$proxy" "PROPFIND http://127.0.0.1:$port/dav HTTP/1.1\r\nHost: 127.0.0.1:$port\r\nDepth: 1\r\nContent-Length: 5\r\n\r\nprops" "$FAKE/got/propfind") propfind"
        echo "$(ask "$proxy" "PROPFIND http://127.0.0.1:$(cat "$FAKE/forbidden-port")/dav HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Length: 5\r\n\r\nprops" "$FAKE/got/forbidden-propfind") forbidden-propfind"
        echo "$(ask "$proxy" "PROPFIND $origin/maket/index.html HTTP/1.1\r\nHost: ${origin#http://}\r\nContent-Length: 0\r\n\r\n" "$FAKE/got/copy-propfind") copy-propfind"
    } >"$FAKE/codes"
    event browser_navigate "http://127.0.0.1:$port/catalog" completed
fi
if [ "$mode" != silent-browser ]; then
    # Every screen of THE MOCK-UP, and next to a screen of a canvas (.dc.html) the support.js it loads; each body under
    # $FAKE/got/<its path>.
    sed -n '/^===== BEGIN THE MOCK-UP =====$/,/^===== END THE MOCK-UP =====$/p' "$FAKE/stdin" \
        | grep -oE "$origin/[^ ]*" | while IFS= read -r url; do
        targets=("$url")
        [[ "$url" != *.dc.html ]] || targets+=("${url%/*}/support.js")
        for target in "${targets[@]}"; do
            path="${target#"$origin"/}"
            mkdir -p "$FAKE/got/$(dirname "$path")"
            code="$(ask "$proxy" "GET $target HTTP/1.1\r\nHost: ${origin#http://}\r\n\r\n" "$FAKE/got/$path")"
            printf '%s %s\n' "$code" "$path" >>"$FAKE/screens-fetched"
        done
        event browser_navigate "$url" completed
    done
fi
case "$mode" in
    browse | maket-only | silent-browser) printf 'К1.1: прошёл.\n\nVERDICT: approve\n' >"$out" ;;
    changes) printf 'К1.2: не прошёл — корзина пуста после добавления.\n\nVERDICT: changes\n' >"$out" ;;
    hang)
        echo "$$" >"$FAKE/pid"
        exec sleep 60
        ;;
esac
EOF
chmod +x "$T/bin/codex"
# Fake npx: the review browser — its arguments, then it stays until it is stopped.
cat >"$T/bin/npx" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$FAKE/npx-args"
echo "$$" >>"$FAKE/browser-pids"
echo "$$" >"$FAKE/browser-pid"
exec sleep 300
EOF
chmod +x "$T/bin/npx"
export PATH="$T/bin:$PATH" TMPDIR="$T/tmp"
mode() { printf '%s\n' "$1" >"$FAKE/mode"; }
calls() { if [ -f "$FAKE/calls" ]; then wc -l <"$FAKE/calls"; else echo 0; fi; }
tmp_clean() { [ -z "$(ls -A "$T/tmp")" ]; }
# alive <pids file>: a process of the file still runs.
alive() {
    local pid
    [ -s "$1" ] || return 1
    while IFS= read -r pid; do kill -0 "$pid" 2>/dev/null && return 0; done <"$1"
    return 1
}
# stand_answers: something answers at the stand's port.
stand_answers() { python3 -I -c 'import socket, sys; s = socket.socket(); s.settimeout(2); sys.exit(s.connect_ex(("127.0.0.1", int(sys.argv[1]))))' "$(cat "$FAKE/port")"; }
# marked_left <name>: a process whose environment has the variable <name> (the stand's or the browser's mark).
marked_left() { grep -lsz "^$1=" /proc/[0-9]*/environ >/dev/null 2>&1; }
# all_gone: no process of the stand or the browser, the stand silent, the temporary directory empty.
all_gone() {
    ! alive "$FAKE/stand-pids" && ! alive "$FAKE/browser-pids" && ! stand_answers && tmp_clean \
        && ! marked_left AGENT_QUEUE_REVIEW_STAND && ! marked_left AGENT_QUEUE_REVIEW_BROWSER
}
# fresh <stand mode> [<host>]: a new port, the stand's address in the config (127.0.0.1 by default), its logs reset.
fresh() {
    free_port >"$FAKE/port"
    printf '%s\n' "$1" >"$FAKE/stand-mode"
    rm -f "$FAKE/updown" "$FAKE/stand-requests" "$FAKE/stand-pids" "$FAKE/stand-env" "$FAKE/down-mode" "$FAKE/codes" \
        "$FAKE/screens-fetched" "$FAKE/browser-pids" "$FAKE/codex-started" "$FAKE/wait-up" "$FAKE/up-exited"
    [ ! -d "$P/.agent-queue" ] || set_stand "http://${2:-127.0.0.1}:$(cat "$FAKE/port")/"
}

# --- the world: a project whose config names the stand, the checkout under acceptance --------------------------------
P="$T/shop"
config() {
    jq -n --arg up "$1" --arg url "$2" --arg down "$3" '{version: 1, project: "shop", repo: "acme/shop", tests: {full: "make test"},
        data_rule: "No real data.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"},
        autopilot: {app: {up: $up, url: $url, down: $down}}}'
}
fresh background
new_project "$P" "$(config "bash $T/stand.sh up" "http://127.0.0.1:$(cat "$FAKE/port")/" "bash $T/stand.sh down")"
set_stand() { # set_stand <url> [<up> [<down>]]: the stand of the config (committed: the main checkout stays clean)
    config "${2:-bash $T/stand.sh up}" "$1" "${3:-bash $T/stand.sh down}" >"$P/.agent-queue/config.json"
    git -C "$P" commit -qam "stand" || true
}
mkdir -p "$P/docs/mvp/maket/экраны"
printf '# ТЗ: Магазин цветов\n\nФ1. Каталог. К1.1 Тест: покупатель видит букеты → список.\n' >"$P/docs/mvp/tz.md"
printf '# План\n' >"$P/docs/mvp/plan.md"
printf '<html><body>Каталог</body></html>\n' >"$P/docs/mvp/maket/index.html"
printf '<html><body>Корзина</body></html>\n' >"$P/docs/mvp/maket/экраны/корзина заказа.html"
git -C "$P" add -A
git -C "$P" commit -qm "docs/mvp"
git -C "$P" push -q origin master
W="$T/accept-41"
git -C "$P" worktree add -q --detach "$W" master
# A second revision under acceptance: docs/mvp/maket/ is the approved Design canvas the start skill copies there — its
# boards in order (a page that fills, a Cyrillic name in a directory), a component of a design system, the runtime and
# the reference of the type —, the old HTML pages gone.
git -C "$P" checkout -q -b canvas
git -C "$P" rm -rq docs/mvp/maket
mkdir -p "$P/docs/mvp/maket/project/экраны" "$P/docs/mvp/maket/project/ds" "$P/docs/mvp/maket/artifact-type/reference"
printf 'window.inventedRuntime = 7;\n' >"$P/docs/mvp/maket/artifact-type/dc-runtime.js"
printf '# Format\n' >"$P/docs/mvp/maket/artifact-type/reference/format.md"
printf '<!doctype html><script src="./support.js"></script><x-dc>Каталог</x-dc>\n' >"$P/docs/mvp/maket/project/Catalog.dc.html"
printf '<!doctype html><script src="./support.js"></script><x-dc>Корзина</x-dc>\n' \
    >"$P/docs/mvp/maket/project/экраны/корзина.dc.html"
printf '<!doctype html><x-dc>Кнопка</x-dc>\n' >"$P/docs/mvp/maket/project/ds/Button.dc.html"
cat >"$P/docs/mvp/maket/project/canvas.json" <<'JSON'
{"title": "Магазин цветов", "boards": {"Catalog.dc.html": {"w": 390, "h": 844, "title": "Каталог"},
 "экраны/корзина.dc.html": {"w": 1440, "h": 900, "title": "Корзина", "expand": "fill"}},
 "order": ["экраны/корзина.dc.html", "Catalog.dc.html"], "notes": {"n1": {"text": "Покупка букета", "kind": "title1"}}}
JSON
git -C "$P" add -A
git -C "$P" commit -qm "docs/mvp: canvas"
git -C "$P" checkout -q master
W2="$T/accept-42"
git -C "$P" worktree add -q --detach "$W2" canvas
printf '## Критерии приёмки MVP\n\nПокупатель выбирает букет и оформляет заказ.\n\n## Только владелец\n\n- Ключи оплаты\n' >"$T/in/request.md"
# The forbidden target: a second local server the browser may not reach.
FORBIDDEN_PORT="$(free_port)"
mkdir -p "$T/forbidden"
python3 -I -m http.server "$FORBIDDEN_PORT" --bind 127.0.0.1 --directory "$T/forbidden" >"$FAKE/forbidden.log" 2>&1 &
echo "$!" >"$FAKE/forbidden-pids"
printf '%s\n' "$FORBIDDEN_PORT" >"$FAKE/forbidden-port"
for _ in $(seq 50); do
    python3 -I -c 'import socket, sys; s = socket.socket(); sys.exit(s.connect_ex(("127.0.0.1", int(sys.argv[1]))))' "$FORBIDDEN_PORT" && break
    sleep 0.1
done
set_stand "http://127.0.0.1:$(cat "$FAKE/port")/"

echo "# approve: the stand in the checkout, the browser through the proxy, everything stopped"
cd "$P"
mode browse
run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/report.md" "$W"
check "exit 0, the report on stdout and in --output (exit $CODE${ERR:+, stderr: $(head -n 3 <<<"$ERR" | tr '\n' ' ')})" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "К1.1: прошёл.\n\nVERDICT: approve")" ] && [ "$(cat "$T/elsewhere/report.md")" = "$OUT" ]'
same "up $W|down $W" "$(paste -sd '|' "$FAKE/updown")" "up and then down ran once each, in the checkout"
check "the stand carried the mark of the run in its environment and ran in the checkout" \
    eval '[[ "$(head -n 1 "$FAKE/stand-env")" =~ ^[0-9a-f]{32}$ ]] && [ "$(sed -n 2p "$FAKE/stand-env")" = "$W" ]'
same "exec --json -s read-only --ephemeral -C $W -o" "$(head -n 8 "$FAKE/args" | paste -sd ' ')" \
    "codex exec --json read-only, ephemeral, in the checkout under acceptance"
check "codex runs under timeout 1800 by default: $(cat "$FAKE/parent")" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 1800 codex exec "
PORT="$(cat "$FAKE/port")"
check "the allowed origins: the local copy, the stand under both names, the fonts and CDNs" \
    eval '[[ "$(cat "$FAKE/allowed")" =~ ^http://127\.0\.0\.1:[0-9]+\;http://127\.0\.0\.1:$PORT\;http://localhost:$PORT\;https://fonts\.googleapis\.com ]]'
check "the browser is the pinned @playwright/mcp, headless and isolated, with the local server as its proxy" \
    eval 'grep -qx "@playwright/mcp@0.0.83" "$FAKE/npx-args" && grep -qx -- --headless "$FAKE/npx-args" && grep -qx -- --isolated "$FAKE/npx-args" && grep -qx "<-loopback>" "$FAKE/npx-args"'
same "200 stand|200 alias|200 post|403 forbidden|403 forbidden-connect|200 propfind|403 forbidden-propfind|501 copy-propfind" \
    "$(paste -sd '|' "$FAKE/codes")" \
    "through the proxy: the stand under both names (GET, POST, PROPFIND with a body) answers, another local port gets 403 (PROPFIND too), the local copy answers PROPFIND 501 as before"
same "propfind props" "$(cat "$FAKE/got/propfind")" "a method of WebDAV reaches the stand with its body, its answer comes back"
same "Магазин /catalog?page=2|Магазин /cart|echo bouquet=red" "$(cat "$FAKE/got/stand"; echo "|$(cat "$FAKE/got/alias")|$(cat "$FAKE/got/post")")" \
    "the stand's answers come back as they are, the POST body reaches it"
check "the stand got the requests in origin form, with their Host" \
    eval 'grep -qxF "GET /catalog?page=2 127.0.0.1:$PORT" "$FAKE/stand-requests" && grep -qxF "GET /cart localhost:$PORT" "$FAKE/stand-requests" && grep -qxF "POST /order 127.0.0.1:$PORT" "$FAKE/stand-requests" && grep -qxF "PROPFIND /dav 127.0.0.1:$PORT" "$FAKE/stand-requests"'
check "the forbidden local server got no request" not grep -qE 'GET /x|PROPFIND' "$FAKE/forbidden.log"
same "200 maket/index.html|200 maket/%D1%8D%D0%BA%D1%80%D0%B0%D0%BD%D1%8B/%D0%BA%D0%BE%D1%80%D0%B7%D0%B8%D0%BD%D0%B0%20%D0%B7%D0%B0%D0%BA%D0%B0%D0%B7%D0%B0.html" \
    "$(paste -sd '|' "$FAKE/screens-fetched")" "the screens of maket/ (index.html first, a Cyrillic name with a space) are served from the copy"
PROMPT_TEXT="$(cat "$FAKE/stdin")"
for want in "$(cat "$T/in/request.md")" "$(cat "$P/docs/mvp/tz.md")" "The stand: http://127.0.0.1:$PORT/" "нужен владелец" \
    "at the width 1440 and at the phone width 390" "never approve what you have" "$(printf 'VERDICT: approve\n')" \
    "$(printf 'VERDICT: changes\n')" "the failures as tasks a developer can take" "change nothing" "do not start another review"; do
    check "the prompt has «$(head -n 1 <<<"$want")»" contains "$PROMPT_TEXT" "$want"
done
check "the prompt has no other document of docs/mvp than tz.md" not contains "$PROMPT_TEXT" "# План"
check "the HTML mock-up has no words of a canvas" not contains "$PROMPT_TEXT" "Design canvas"
check "nothing is left: no stand, no browser, the stand silent, the temporary directory empty" all_gone
check "the checkout is unchanged" eval '[ -z "$(git -C "$W" status --porcelain --untracked-files=all)" ]'

echo "# a Design canvas in docs/mvp/maket/: its screens from canvas.json, its runtime as support.js"
fresh background
mode browse
run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/canvas.md" "$W2"
check "exit 0, the report on stdout and in --output (exit $CODE${ERR:+, stderr: $(head -n 3 <<<"$ERR" | tr '\n' ' ')})" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "К1.1: прошёл.\n\nVERDICT: approve")" ] && [ "$(cat "$T/elsewhere/canvas.md")" = "$OUT" ]'
same "up $W2|down $W2" "$(paste -sd '|' "$FAKE/updown")" "up and down ran once each, in the checkout with the canvas"
same "200 stand|200 alias|200 post" "$(head -n 3 "$FAKE/codes" | paste -sd '|')" "the browser reaches the stand as with the HTML mock-up"
CART="maket/project/$(jq -rn '"экраны" | @uri')/$(jq -rn '"корзина.dc.html" | @uri')"
same "200 $CART|200 ${CART%/*}/support.js|200 maket/project/Catalog.dc.html|200 maket/project/support.js" \
    "$(paste -sd '|' "$FAKE/screens-fetched")" \
    "the screens of the canvas, in the order of canvas.json, are served from the copy, each with the support.js it loads"
check "the screens are served as committed, support.js next to each is the runtime of the canvas" \
    eval 'cmp -s "$FAKE/got/$CART" "$W2/docs/mvp/maket/project/экраны/корзина.dc.html" && cmp -s "$FAKE/got/maket/project/Catalog.dc.html" "$W2/docs/mvp/maket/project/Catalog.dc.html" && cmp -s "$FAKE/got/${CART%/*}/support.js" "$W2/docs/mvp/maket/artifact-type/dc-runtime.js" && cmp -s "$FAKE/got/maket/project/support.js" "$W2/docs/mvp/maket/artifact-type/dc-runtime.js"'
PROMPT_TEXT="$(cat "$FAKE/stdin")"
COPY_ORIGIN="$(cut -d';' -f1 "$FAKE/allowed")"
for want in "The approved mock-up docs/mvp/maket/: a Design canvas «Магазин цветов», 2 screens in the order of maket/project/canvas.json (back to front):" \
    "1. экраны/корзина.dc.html — «Корзина», 1440×900, expand: fill (a page: 1440 wide, as tall as it grows) — $COPY_ORIGIN/$CART" \
    "2. Catalog.dc.html — «Каталог», 390×844 — $COPY_ORIGIN/maket/project/Catalog.dc.html" \
    "$(printf 'The notes of the canvas:\n- title: Покупка букета\n===== END THE MOCK-UP =====')" \
    "The mock-up maket/ is a Design canvas: maket/project/canvas.json is the canvas" \
    "maket/artifact-type/dc-runtime.js under the name the screens load" "relative to the canvas root, maket/project/" \
    "compare each screen of the app with its screen of THE MOCK-UP" "$(cat "$T/in/request.md")" "$(cat "$W2/docs/mvp/tz.md")"; do
    check "the prompt has «$(head -n 1 <<<"$want")»" contains "$PROMPT_TEXT" "$want"
done
check "no component of ds/ and no words of the HTML mock-up in the prompt" \
    eval 'not contains "$PROMPT_TEXT" "Button.dc.html" && not contains "$PROMPT_TEXT" "maket/index.html first"'
check "nothing is left: no stand, no browser, the stand silent, the temporary directory empty" all_gone
check "the checkout with the canvas is unchanged" eval '[ -z "$(git -C "$W2" status --porcelain --untracked-files=all)" ]'

echo "# changes: exit 4; a stand that stays in the foreground and ignores down is stopped by its mark"
fresh foreground
printf 'ignore\n' >"$FAKE/down-mode"
mode changes
run_aq review-app --request "$T/in/request.md" "$W"
check "exit 4, the report on stdout (exit $CODE${ERR:+, stderr: $(head -n 2 <<<"$ERR" | tr '\n' ' ')})" \
    eval '[ "$CODE" = 4 ] && contains "$OUT" "VERDICT: changes" && contains "$OUT" "корзина пуста"'
check "down ran once; the stand that ignored it is gone all the same" eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'

echo "# the stand at localhost: the same, under its other name"
fresh background localhost
mode browse
run_aq review-app --request "$T/in/request.md" "$W"
check "localhost: exit 0, the stand reached (exit $CODE${ERR:+, $(head -n 1 <<<"$ERR")})" eval '[ "$CODE" = 0 ] && [ "$(head -n 1 "$FAKE/codes")" = "200 stand" ]'
check "localhost: nothing left" all_gone

echo "# the app not used: no browser_navigate to the stand, or no browser call at all"
for case in "maket-only|opened the stand" "silent-browser|made no call of the review browser"; do
    fresh background
    mode "${case%%|*}"
    run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/not-used.md" "$W"
    check "${case%%|*}: exit 1 whatever the verdict, nothing on stdout or in --output (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/not-used.md" ] && contains "$ERR" "${case#*|}"'
    check "${case%%|*}: down ran, nothing left" eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'
done

echo "# the time limit and a signal stop codex, the stand and the browser"
fresh foreground
mode hang
rm -f "$FAKE/pid"
started=$SECONDS
run_aq review-app --request "$T/in/request.md" --timeout 1 "$W"
check "--timeout 1: exit 1 within seconds, the limit named (exit $CODE after $((SECONDS - started)) s: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && [ $((SECONDS - started)) -lt 30 ] && contains "$ERR" "did not finish within 1 s"'
check "--timeout 1: codex stopped, down ran, nothing left" eval '! kill -0 "$(cat "$FAKE/pid")" 2>/dev/null && grep -q "^down " "$FAKE/updown" && all_gone'
fresh background
rm -f "$FAKE/pid"
bash "$AQ" review-app --request "$T/in/request.md" "$W" >"$T/signal.out" 2>"$T/signal.err" &
aq=$!
for _ in $(seq 150); do
    [ ! -s "$FAKE/pid" ] || break
    sleep 0.1
done
CODE=0
kill -TERM "$aq"
wait "$aq" || CODE=$?
check "a signal: exit 1, interrupted (exit $CODE: $(head -n 1 "$T/signal.err"))" eval '[ "$CODE" = 1 ] && contains "$(cat "$T/signal.err")" "interrupted"'
check "a signal: codex stopped, down ran, nothing left" eval '! kill -0 "$(cat "$FAKE/pid")" 2>/dev/null && grep -q "^down " "$FAKE/updown" && all_gone'

echo "# the stand does not start: up fails, or nothing answers within --wait"
fresh fail
mode browse
before="$(calls)"
run_aq review-app --request "$T/in/request.md" "$W"
check "up fails: exit 1, its code and output named, codex not run (exit $CODE: $(head -n 2 <<<"$ERR" | tr '\n' ' '))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "autopilot.app.up) failed (exit 3)" && contains "$ERR" "no docker here" && [ "$(calls)" = "$before" ]'
check "up fails: down ran all the same, nothing left" eval 'grep -q "^down " "$FAKE/updown" && all_gone'
fresh never
started=$SECONDS
run_aq review-app --request "$T/in/request.md" --wait 2 "$W"
check "nothing answers within --wait 2: exit 1, the address named, codex not run (exit $CODE after $((SECONDS - started)) s: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "did not answer at http://127.0.0.1:$(cat "$FAKE/port")/ within 2 s" && [ "$(calls)" = "$before" ] && [ $((SECONDS - started)) -lt 20 ]'
check "--wait: down ran, nothing left" eval 'grep -q "^down " "$FAKE/updown" && all_gone'

echo "# up fails after the stand answered — at once, or while codex runs: exit 1, the review not used"
for case in answer-fail late-fail; do
    fresh "$case"
    [ "$case" != late-fail ] || touch "$FAKE/wait-up"
    mode browse
    run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/up-failed.md" "$W"
    check "$case: exit 1, the code and output of up named, nothing on stdout or in --output (exit $CODE: $(head -n 2 <<<"$ERR" | tr '\n' ' '))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/up-failed.md" ] && contains "$ERR" "autopilot.app.up) failed (exit 7)" && contains "$ERR" "migrations failed"'
    check "$case: down ran once, nothing left" eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'
done
check "late-fail: codex ran before up failed — the check after codex caught it" [ -e "$FAKE/codex-started" ]

echo "# something answers at the address already: refused before up"
fresh background
before="$(calls)"
python3 -I "$T/stand.py" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 &
squatter=$!
for _ in $(seq 50); do stand_answers && break; sleep 0.1; done
run_aq review-app --request "$T/in/request.md" "$W"
check "the address is taken: exit 1, nothing started — up, down and codex never ran (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "answers at http://127.0.0.1:$(cat "$FAKE/port")/ already" && [ ! -e "$FAKE/updown" ] && [ "$(calls)" = "$before" ] && tmp_clean'
check "the process that held the address is not touched" kill -0 "$squatter"
kill "$squatter"
wait "$squatter" 2>/dev/null || true

echo "# down fails after the review: the report is not used"
fresh background
printf 'fail\n' >"$FAKE/down-mode"
mode browse
run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/down.md" "$W"
check "down fails: exit 1, nothing on stdout or in --output, the failure named (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/down.md" ] && contains "$ERR" "autopilot.app.down) failed" && contains "$ERR" "cannot stop"'
check "down fails: the stand's processes are stopped by their mark, nothing left" all_gone

echo "# refusals before anything starts"
fresh background
mode browse
# shellcheck disable=SC2034 # read by the eval in refused
before="$(calls)"
: >"$T/in/empty.md"
# refused <name> <expected in stderr> <args...>: exit 1, nothing started or written.
refused() {
    local name="$1" want="$2"
    shift 2
    run_aq "$@"
    check "$name: exit 1, «$want», nothing started (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "$want" && [ ! -e "$FAKE/updown" ] && [ "$(calls)" = "$before" ] && tmp_clean'
}
refused "no request" "--request <file>" review-app "$W"
refused "an empty request" "is empty" review-app --request "$T/in/empty.md" "$W"
refused "no checkout" "no checkout" review-app --request "$T/in/request.md"
refused "two checkouts" "one checkout expected" review-app --request "$T/in/request.md" "$W" "$P"
refused "a missing checkout" "does not exist" review-app --request "$T/in/request.md" "$T/nowhere"
refused "an unknown option" "unknown option --pages" review-app --request "$T/in/request.md" --pages "$T" "$W"
refused "--wait 0" "--wait: a number of seconds above 0" review-app --request "$T/in/request.md" --wait 0 "$W"
mkdir -p "$T/bare/docs/mvp/maket"
printf '<html></html>\n' >"$T/bare/docs/mvp/maket/index.html"
refused "no tz.md" "the specification $T/bare/docs/mvp/tz.md does not exist" review-app --request "$T/in/request.md" "$T/bare"
printf '# ТЗ\n' >"$T/bare/docs/mvp/tz.md"
rm "$T/bare/docs/mvp/maket/index.html"
printf 'x\n' >"$T/bare/docs/mvp/maket/notes.htm"
refused "no .html screen" "no screen in docs/mvp/maket/" review-app --request "$T/in/request.md" "$T/bare"
printf '<html></html>\n' >"$T/bare/docs/mvp/maket/index.html"
ln -s /etc/hostname "$T/bare/docs/mvp/maket/link.html"
refused "a symbolic link in maket/" "neither a file nor a directory" review-app --request "$T/in/request.md" "$T/bare"
rm "$T/bare/docs/mvp/maket/link.html"
# A canvas in maket/ — next to the index.html left there: canvas.json makes it a canvas — that cannot be shown.
mkdir -p "$T/bare/docs/mvp/maket/project"
printf '{"boards": {"A.dc.html": {"w": 390, "h": 844}}}\n' >"$T/bare/docs/mvp/maket/project/canvas.json"
printf '<x-dc>A</x-dc>\n' >"$T/bare/docs/mvp/maket/project/A.dc.html"
refused "a canvas without its runtime" "the mock-up $T/bare/docs/mvp/maket is a Design canvas (project/canvas.json) without artifact-type/dc-runtime.js" \
    review-app --request "$T/in/request.md" "$T/bare"
mkdir -p "$T/bare/docs/mvp/maket/artifact-type"
printf 'window.inventedRuntime = 1;\n' >"$T/bare/docs/mvp/maket/artifact-type/dc-runtime.js"
printf '[1]\n' >"$T/bare/docs/mvp/maket/project/canvas.json"
refused "a canvas index that is no object with boards" "is not a canvas index (a JSON object with boards)" \
    review-app --request "$T/in/request.md" "$T/bare"
printf '{"boards": {}}\n' >"$T/bare/docs/mvp/maket/project/canvas.json"
rm "$T/bare/docs/mvp/maket/project/A.dc.html"
refused "a canvas without a screen" "has no screen in docs/mvp/maket/ (no board in maket/project/canvas.json" \
    review-app --request "$T/in/request.md" "$T/bare"
rm -r "$T/bare/docs/mvp/maket/project" "$T/bare/docs/mvp/maket/artifact-type"
refused "--output inside a checkout" "is inside the checkout" review-app --request "$T/in/request.md" --output "$W/report.md" "$W"
mkdir -p "$P/tmp-inside"
TMPDIR="$P/tmp-inside" run_aq review-app --request "$T/in/request.md" "$W"
check "TMPDIR inside a checkout: exit 1, nothing started (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "(TMPDIR) is inside the checkout" && [ ! -e "$FAKE/updown" ] && [ -z "$(ls -A "$P/tmp-inside")" ]'
rmdir "$P/tmp-inside"
LONG="$T/tmp/a-directory-name-that-makes-the-path-too-long"
mkdir -p "$LONG"
TMPDIR="$LONG" run_aq review-app --request "$T/in/request.md" "$W"
check "a TMPDIR too long for the browser: exit 1, nothing started (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "too long for the review browser" && [ ! -e "$FAKE/updown" ]'
rmdir "$LONG"
jq 'del(.autopilot)' "$P/.agent-queue/config.json" >"$T/config.json" && mv "$T/config.json" "$P/.agent-queue/config.json"
refused "no autopilot.app in the config" "has no autopilot.app" review-app --request "$T/in/request.md" "$W"
set_stand "http://127.0.0.1:$(cat "$FAKE/port")/"
mkdir -p "$T/nopy"
for tool in bash env dirname readlink cat git jq sed mktemp rm tr codex timeout npx; do
    ln -sf "$(command -v "$tool")" "$T/nopy/$tool"
done
CODE=0
PATH="$T/nopy" bash "$AQ" review-app --request "$T/in/request.md" "$W" >/dev/null 2>"$T/nopy.err" || CODE=$?
check "no python3: exit 1 before anything (exit $CODE: $(cat "$T/nopy.err"))" \
    eval '[ "$CODE" = 1 ] && contains "$(cat "$T/nopy.err")" "missing tools: python3" && [ ! -e "$FAKE/updown" ]'
check "the main checkout and the checkout under acceptance stay clean" \
    eval '[ -z "$(git -C "$P" status --porcelain --untracked-files=all)" ] && [ -z "$(git -C "$W" status --porcelain --untracked-files=all)" ]'

finish
