#!/usr/bin/env bash
# Check of `agent-queue review-doc` with a fake codex first in PATH. The arguments codex gets: exec, -s read-only,
# --ephemeral, -C <main checkout> (from a worktree too, with a space in the path), -o <report> in the temporary
# directory, one -i per image (a copy with the same bytes, in order, also for a name with a comma), `-- -`, and nothing
# that overrides the model, profile or config; it runs under timeout 540 by default, --timeout changes that. The prompt
# on stdin: the request and decisions and the document verbatim, what to look for, the image names, and the changed
# sections, the previous report and the answers only when given. Each exit code: 0 approve, 4 changes (the report on
# stdout and in --output), 1 — no codex, codex failing, stopped at the time limit or by a signal (codex stopped too),
# no report, a report whose last line is not a verdict line, a missing, unreadable, empty or binary input, an image of
# another format, a usage error, an --output or a TMPDIR inside a checkout (a symlink, `..` or a relative path into one
# too: nothing written there, codex not run) — with the reason on stderr and nothing on stdout. No project config is
# needed; both checkouts are clean while codex runs (a relative or symlinked TMPDIR outside them gives codex absolute
# paths) and nothing is left in the repository, the main checkout or the temporary directory.
#
# --pages, with a fake npx as the review browser (codex plays it: starts it from its -c settings, detached as Playwright
# starts a browser, and fetches the screens through its proxy): the copy of the artifact is served on 127.0.0.1 only and
# answers before codex starts (a canvas: support.js next to the screens is the runtime, a stale support.js of the export
# replaced, a missing board answers 404); codex gets --json and the -c settings of one MCP server of its own — npx of a
# pinned @playwright/mcp, headless, isolated, the local copy and the font and CDN hosts as allowed origins, the local
# server as the proxy of every request (loopback too), a config with the switches for WebRTC, QUIC and host names, its
# output, cwd and TMPDIR in the temporary directory, a hex marker of the run, approval for this run, the tools without
# browser_run_code_unsafe, browser_evaluate, browser_file_upload and browser_drop — and nothing else; the local server
# tunnels only to the font and CDN hosts on 443 and refuses (403) a second local server not allowed — plainly, as a
# WebSocket, by other names, as a redirect's next hop over http and https after an allowed host redirects there — which
# gets no request; the server follows no symbolic link (to a file or a directory, out of its directory or in it, a link
# put in place of a file or a directory after it served them: 404 by path and by the proxy's URL), serves no pipe and
# lists no directory, answers 404 for a directory named index.html and keeps no descriptor of it, and with --idle 1
# drops a tunnel into a host that does not read, one from a host whose client does not read and a connection that sends
# nothing, and goes on serving; an export that changes while it is copied is refused; the prompt lists the screens of
# canvas.json in its order with URLs, sizes, pages, expand and the notes, or index.html at 1440 and 390, the document
# and images when given, and the changed screens; exit 0 and 4 only after a completed browser_navigate to the local
# copy, exit 1 with the reason when the browser was never called or never opened it (a report saying VERDICT: approve
# too); refusals before codex runs — a missing, non-directory, empty or unrecognised --pages, a symbolic link or an
# unreadable file in it, a canvas without dc-runtime.js or with a bad canvas.json, --pages inside a checkout (symlink
# and `..` too) or twice, a TMPDIR too long for the browser's socket, no npx, python3 or jq (also with --pages after
# other options; a file named --pages or -- as a value, or --pages after `--`, needs none of them); the author's
# directory is never changed; after success, an error, --timeout and a signal no server or browser process remains, the
# port is closed and the temporary directory is empty, while processes the command did not start live on (also with a
# TMPDIR whose line spells their variable). Without --pages nothing of this is needed: no npx, python3 or jq, and a long
# TMPDIR is fine.
#
# --dir, with the same fakes: a folder of the project committed in the worktree (and one of the main checkout, through a
# symbolic link to it) is accepted and nothing is written into it — both checkouts stay clean while codex runs and the
# folder is unchanged —; the local server serves the copy of the folder in the temporary directory to the same browser;
# the prompt lists the .html files under maket/ — index.html first, then by their paths, a name with a space and
# Cyrillic as its URL — at 1440 and 390, holds every .md file of the folder (the whole tree, those under maket/ too, in
# the order of their paths; a folder whose only .md files are under maket/ is reviewed too) and the document given with
# the folder, and with --changed, --previous and --answers their files and words; exit 0 and 4 only after a completed
# browser_navigate to the local copy, exit 1 otherwise; refusals before codex runs — a missing or non-directory folder,
# no maket/ (maket/ itself passed too), no .html screen under it (.htm is none), no .md file in it, an empty or binary
# .md file (under maket/ too), a symbolic link in it (maket/ itself too), an unreadable file, --dir twice, --dir with
# --pages, no value, a folder changed while it is copied, a TMPDIR too long, no npx, python3 or jq (--dir after other
# arguments too). A Design canvas in maket/ — the whole exported canvas the start skill copies there — is served as
# --pages serves one: the screens of maket/project/canvas.json in its order with their URLs under /maket/project/,
# sizes, pages, expand and the notes (a board without its file: 404; no component of ds/), support.js next to them the
# runtime (a stale one replaced), the prompt with the words of the canvas and each board at its size; the documents are
# the .md files of the folder and of maket/project/, never the Design type's own under maket/artifact-type/ (an empty
# one there is no refused document); a next round with --changed, and no approve without viewing, as with HTML pages;
# refused before codex runs — a canvas without maket/artifact-type/dc-runtime.js (an index.html next to it does not
# make it an HTML mock-up), a canvas.json that is no object with boards, no screen, no .md file but the type's.
#
#   bash tests/review-doc-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# In /tmp: the review browser of --pages needs a short TMPDIR, whatever the caller's is.
T="$(mktemp -d -p /tmp)"
# Fake browsers a failed check may leave go with the directory.
trap '{ [ ! -f "$T/fake/browser-pids" ] || xargs -r kill -9 <"$T/fake/browser-pids" || true; } 2>/dev/null; rm -rf "$T"' EXIT
# Canonical: the command makes its temporary directory in the canonical TMPDIR.
T="$(cd "$T" && pwd -P)"
export HOME="$T/home" FAKE="$T/fake"
mkdir -p "$HOME" "$T/bin" "$FAKE" "$T/in" "$T/tmp" "$T/elsewhere"

# --- the fake codex --------------------------------------------------------------------------------------------------
cat >"$T/bin/codex" <<'EOF'
#!/usr/bin/env bash
# Fake codex: keeps its arguments (one per line), its parent's command line (timeout), its stdin, the attached images
# (in order) and the `git status` of each checkout listed in $FAKE/trees while it runs in $FAKE, counts its calls in
# $FAKE/calls and answers as $FAKE/mode says. The browse modes play the review browser of --pages: start it as codex
# would from the -c settings (the fake npx, detached into a session of its own as Playwright starts a browser), keep
# who listens on the port of the local copy, the browser's config and the local server's command line, fetch every URL
# of THE SCREENS and the support.js next to each screen through the --proxy-server, as Chrome asks a proxy (status and
# body under $FAKE/served), when $FAKE/forbidden-port names a forbidden target ask the proxy for it the ways a page
# could (status and request in $FAKE/forbidden), and print the events of the calls (--json).
set -euo pipefail
echo call >>"$FAKE/calls"
ARGS=("$@")
# conf <key>: the value of `-c mcp_servers.agent_queue_browser.<key>=<value>`.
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
# ask <proxy> <request line> <host> <file>: one request to the proxy http://<host:port>, as the browser sends it
# (absolute URL; CONNECT for https and a WebSocket), the body to <file>, the status code on stdout.
ask() {
    local proxy="${1#http://}"
    exec 3<>"/dev/tcp/${proxy%:*}/${proxy#*:}"
    printf '%s\r\nHost: %s\r\n\r\n' "$2" "$3" >&3
    cat <&3 >"$4.raw"
    exec 3<&-
    sed '1,/^\r$/d' "$4.raw" >"$4"
    head -n 1 "$4.raw" | cut -d ' ' -f 2
    rm -f "$4.raw"
}
# get <proxy> <url> <file>: GET <url> through the proxy.
get() {
    local rest="${2#http://}"
    ask "$1" "GET $2 HTTP/1.1" "${rest%%/*}" "$3"
}
# event <server> <tool> <url> <status>: the item.completed of an MCP tool call, as codex exec --json prints it.
event() {
    jq -nc --arg server "$1" --arg tool "$2" --arg url "$3" --arg status "$4" '{type: "item.completed", item: {id: "item_1",
        type: "mcp_tool_call", server: $server, tool: $tool, arguments: {url: $url}, result: null, error: null, status: $status}}'
}
browse() {
    local origin proxy pid port hex url path code b request
    start_browser
    origin="$(conf args | jq -r '.[index("--allowed-origins") + 1] | split(";")[0]')"
    proxy="$(conf args | jq -r '.[index("--proxy-server") + 1]')"
    printf '%s\n' "$origin" >"$FAKE/origin"
    cp "$(conf args | jq -r '.[index("--config") + 1]')" "$FAKE/browser-config.json"
    pid="$(pgrep -f -- "review-doc-server\.py $(dirname "$out")/(pages|folder)" | head -n 1)" || pid=""
    { [ -z "$pid" ] || tr '\0' '\n' <"/proc/$pid/cmdline"; } >"$FAKE/server-cmdline" 2>/dev/null || true
    port="${origin##*:}"
    hex="$(printf '%04X' "$port")"
    awk -v hex="$hex" 'FNR > 1 && $4 == "0A" && $2 ~ ":" hex "$" { sub(":.*", "", $2); print FILENAME, $2 }' \
        /proc/net/tcp /proc/net/tcp6 >"$FAKE/listen"
    rm -rf "$FAKE/served" "$FAKE/fetched" "$FAKE/forbidden"
    mkdir -p "$FAKE/served"
    echo '{"type":"thread.started","thread_id":"t1"}'
    echo 'not an event'
    sed -n '/^===== BEGIN THE SCREENS =====$/,/^===== END THE SCREENS =====$/p' "$FAKE/stdin" \
        | grep -oE "$origin/[^ ]*" | while IFS= read -r url; do
        for url in "$url" "${url%/*}/support.js"; do
            path="${url#"$origin"/}"
            mkdir -p "$FAKE/served/$(dirname "$path")"
            code="$(get "$proxy" "$url" "$FAKE/served/$path")"
            printf '%s %s\n' "$code" "$path" >>"$FAKE/fetched"
        done
        event agent_queue_browser browser_navigate "$url" completed
    done
    # What a page could ask for besides the copy: the forbidden target plainly, as a WebSocket (ws and wss are a
    # CONNECT), under other names, another scheme; the local server's own port under another name or as a tunnel; an
    # allowed host on another port or over plain http.
    [ -s "$FAKE/forbidden-port" ] || return 0
    b="$(cat "$FAKE/forbidden-port")"
    for request in "GET http://127.0.0.1:$b/plain HTTP/1.1|127.0.0.1:$b" "CONNECT 127.0.0.1:$b HTTP/1.1|127.0.0.1:$b" \
        "GET http://localhost:$b/plain HTTP/1.1|localhost:$b" "GET http://[::1]:$b/plain HTTP/1.1|[::1]:$b" \
        "GET ws://127.0.0.1:$b/socket HTTP/1.1|127.0.0.1:$b" "GET http://localhost:$port/index.html HTTP/1.1|localhost:$port" \
        "CONNECT 127.0.0.1:$port HTTP/1.1|127.0.0.1:$port" "CONNECT fonts.googleapis.com:80 HTTP/1.1|fonts.googleapis.com:80" \
        "GET http://fonts.googleapis.com/css HTTP/1.1|fonts.googleapis.com"; do
        code="$(ask "$proxy" "${request%|*}" "${request#*|}" "$FAKE/forbidden-body")"
        printf '%s %s\n' "$code" "${request%|*}" >>"$FAKE/forbidden"
    done
}
status=""
while IFS= read -r tree; do
    status+="$(git -C "$tree" status --porcelain --untracked-files=all --ignored)"
done <"$FAKE/trees"
printf '%s' "$status" >"$FAKE/status"
printf '%s\n' "$@" >"$FAKE/args"
tr '\0' ' ' <"/proc/$PPID/cmdline" >"$FAKE/parent"
cat >"$FAKE/stdin"
rm -rf "$FAKE/images"
mkdir "$FAKE/images"
out="" prev="" n=0
for arg in "$@"; do
    case "$prev" in
        -o) out="$arg" ;;
        -i)
            n=$((n + 1))
            cp "$arg" "$FAKE/images/$n"
            ;;
    esac
    prev="$arg"
done
echo "codex: reading the repository" >&2
case "$(cat "$FAKE/mode")" in
    browse)
        browse
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    browse-changes)
        browse
        printf '1. high: экран оплаты обрезан на 390.\n\nVERDICT: changes\n' >"$out"
        ;;
    no-browser) printf 'Браузера нет, смотрел исходники.\n\nVERDICT: approve\n' >"$out" ;;
    elsewhere)
        start_browser
        origin="$(conf args | jq -r '.[index("--allowed-origins") + 1] | split(";")[0]')"
        printf '%s\n' "$origin" >"$FAKE/origin"
        event agent_queue_browser browser_navigate https://example.com/ completed
        event agent_queue_browser browser_resize "" completed
        event agent_queue_browser browser_navigate "$origin/index.html" failed
        event playwright browser_navigate "$origin/index.html" completed
        printf 'Смотрел в другом браузере.\n\nVERDICT: approve\n' >"$out"
        ;;
    browse-fail)
        browse
        echo "codex: stream disconnected" >&2
        exit 3
        ;;
    browse-hang)
        browse
        echo "$$" >"$FAKE/pid"
        exec sleep 60
        ;;
    approve) printf 'Замечаний нет.\n\nVERDICT: approve\n' >"$out" ;;
    changes) printf '1. high: шаг 2 противоречит решению 1.\n\nVERDICT: changes\n\n' >"$out" ;;
    crlf) printf 'Fine.\r\n  VERDICT: approve  \r\n\r\n' >"$out" ;;
    no-verdict) printf 'Looks fine.\n' >"$out" ;;
    marked) printf 'Fine.\n**VERDICT: approve**\n' >"$out" ;;
    not-last) printf 'VERDICT: approve\nOne more thought.\n' >"$out" ;;
    silent) ;;
    fail)
        echo "codex: stream disconnected" >&2
        exit 3
        ;;
    hang)
        echo "$$" >"$FAKE/pid"
        exec sleep 60
        ;;
esac
EOF
chmod +x "$T/bin/codex"
# Fake npx: the review browser as codex starts it — keeps its arguments, directory and TMPDIR, and its process id (last),
# then stays, as a browser does, until it is stopped.
cat >"$T/bin/npx" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$FAKE/npx-args"
pwd -P >"$FAKE/npx-cwd"
printf '%s\n' "${TMPDIR:-}" >"$FAKE/npx-tmpdir"
echo "$$" >>"$FAKE/browser-pids"
echo "$$" >"$FAKE/browser-pid"
exec sleep 300
EOF
chmod +x "$T/bin/npx"
export PATH="$T/bin:$PATH" TMPDIR="$T/tmp"
mode() { printf '%s\n' "$1" >"$FAKE/mode"; }
calls() { if [ -f "$FAKE/calls" ]; then wc -l <"$FAKE/calls"; else echo 0; fi; }
PROMPT_TEXT=""
prompt() { PROMPT_TEXT="$(cat "$FAKE/stdin" 2>/dev/null)" || PROMPT_TEXT=""; }
# The arguments of the last codex call, the -o value shown as <report> and each -i value as <image>.
shape() {
    awk 'p == "-o" { print "<report>"; p = ""; next } p == "-i" { print "<image>"; p = ""; next } { print; p = $0 }' "$FAKE/args" \
        | paste -sd ' ' -
}
# The values of an option in the last codex call, one per line.
values() { awk -v o="$1" 'p == o { print } { p = $0 }' "$FAKE/args"; }
tmp_clean() { [ -z "$(ls -A "$T/tmp")" ]; }
# Both checkouts were clean while the last codex call ran.
clean_during() { [ ! -s "$FAKE/status" ]; }
gone() { ! kill -0 "$1" 2>/dev/null; }

# --- the world: a project without a queue config, its worktree, the inputs outside both ------------------------------
P="$T/main checkout"
new_project "$P" ""
MAIN="$(cd "$P" && pwd -P)"
git -C "$P" worktree add -q "$T/wt" -b feature
printf '%s\n' "$P" "$T/wt" >"$FAKE/trees"
printf '# План\n\nШаг 1: $HOME, `команда` и \\n остаются как есть.\nШаг 2: схема ниже.\n' >"$T/in/plan.md"
printf '> Хочу, чтобы план проверял Codex.\n\nРешения:\n1. Только чтение.\n' >"$T/in/request.md"
printf 'PNG first diagram' >"$T/in/flow.png"
printf 'JPEG second diagram' >"$T/in/Schema, v2.JPG"
printf '## Шаг 2\nСхема flow.png\n' >"$T/in/changed.md"
printf '1. high: шаг 2 противоречит решению 1.\n\nVERDICT: changes\n' >"$T/in/previous.md"
printf '1. Исправлено: шаг 2 переписан.\n' >"$T/in/answers.md"

echo "# approve: from the main checkout, two images"
cd "$P"
mode approve
run_aq review-doc --request "$T/in/request.md" "$T/in/plan.md" "$T/in/flow.png" "$T/in/Schema, v2.JPG"
check "exit 0, the report on stdout, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "Замечаний нет.\n\nVERDICT: approve")" ]'
same "exec -s read-only --ephemeral -C $MAIN -o <report> -i <image> -i <image> -- -" "$(shape)" \
    "codex exec read-only, ephemeral, in the main checkout, one -i per image, the prompt from stdin, no override"
check "the report and the images are files of the temporary directory" \
    eval '[ "$(values -o | grep -vc "^$T/tmp/")" = 0 ] && [ "$(values -i | grep -vc "^$T/tmp/")" = 0 ] && [ "$(values -i | grep -c ,)" = 0 ]'
check "the images are attached in order, byte for byte (a name with a comma and a space too)" \
    eval 'cmp -s "$FAKE/images/1" "$T/in/flow.png" && cmp -s "$FAKE/images/2" "$T/in/Schema, v2.JPG" && [ ! -e "$FAKE/images/3" ]'
check "codex runs under timeout 540 by default: $(cat "$FAKE/parent")" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 540 codex exec "
prompt
check "the prompt has the request and decisions verbatim" contains "$PROMPT_TEXT" "$(cat "$T/in/request.md")"
check "the prompt has the document verbatim (nothing expanded)" contains "$PROMPT_TEXT" "$(cat "$T/in/plan.md")"
check "the prompt names the images in order" contains "$PROMPT_TEXT" "$(printf '1. flow.png\n2. Schema, v2.JPG')"
for want in "contradictions with the owner's request and decisions" "discrepancies with the code and documentation" \
    "missing steps" "unclear or ambiguous wording" "overlapping elements and unreadable labels" "severity" \
    "change nothing" "do not start another review" "$(printf 'VERDICT: approve\n')" "$(printf 'VERDICT: changes\n')"; do
    check "the prompt asks for «${want//$'\n'/ }»" contains "$PROMPT_TEXT" "$want"
done
for absent in "CHANGED SECTIONS AND DIAGRAMS" "THE PREVIOUS REPORT" "THE AUTHOR'S ANSWERS" "No images"; do
    check "no «$absent» in a first review with images" not contains "$PROMPT_TEXT" "$absent"
done
check "both checkouts are clean while codex runs" clean_during
check "nothing left in the temporary directory" tmp_clean

echo "# changes: a next round from a worktree, relative paths, options after the document"
cd "$T/wt"
mode changes
run_aq review-doc ../in/plan.md --request ../in/request.md --changed ../in/changed.md --previous ../in/previous.md \
    --answers ../in/answers.md --timeout 30
check "exit 4, the report on stdout (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 4 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "1. high: шаг 2 противоречит решению 1.\n\nVERDICT: changes")" ]'
same "exec -s read-only --ephemeral -C $MAIN -o <report> -- -" "$(shape)" "from a worktree: -C is the main checkout, no -i without images"
check "--timeout 30 is the time limit" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 30 codex exec "
prompt
for file in request plan changed previous answers; do
    check "the prompt has $file.md verbatim" contains "$PROMPT_TEXT" "$(cat "$T/in/$file.md")"
done
for want in "No images of diagrams are attached." "Review only the changed sections and diagrams" \
    "Check every previous finding" "the answer does not justify"; do
    check "the prompt says «$want»" contains "$PROMPT_TEXT" "$want"
done
check "from a worktree: both checkouts are clean while codex runs" clean_during
check "nothing left in the temporary directory" tmp_clean

echo "# --previous without --answers; a verdict line with CR LF and blanks"
mode crlf
run_aq review-doc --request ../in/request.md --previous ../in/previous.md ../in/plan.md
check "exit 0 (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" [ "$CODE" = 0 ]
prompt
check "the previous report is there, no answers" \
    eval 'contains "$PROMPT_TEXT" "$(cat "$T/in/previous.md")" && contains "$PROMPT_TEXT" "Check every one of them" && not contains "$PROMPT_TEXT" "THE AUTHOR'"'"'S ANSWERS" && not contains "$PROMPT_TEXT" "CHANGED SECTIONS AND DIAGRAMS"'

echo "# --output"
mode changes
printf 'old report\n' >"$T/elsewhere/review-1.md"
run_aq review-doc --output "$T/elsewhere/review-1.md" --request ../in/request.md ../in/plan.md
check "exit 4, the report on stdout and in --output, replacing the old file (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ "$(cat "$T/elsewhere/review-1.md")" = "$OUT" ] && contains "$OUT" "VERDICT: changes"'
ln -s "$T/wt" "$T/elsewhere/alias"
for inside in "$P/review.md" "$T/wt/review.md" "$T/elsewhere/../wt/./review.md" "$T/elsewhere/alias/review.md"; do
    before="$(calls)"
    run_aq review-doc --request ../in/request.md --output "$inside" ../in/plan.md
    check "--output ${inside#"$T"/} (inside a checkout): exit 1, nothing written, codex not run (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "is inside the checkout" && [ ! -e "$inside" ] && [ "$(calls)" = "$before" ]'
done

echo "# TMPDIR inside a checkout: refused before anything is written there"
# run_tmpdir <TMPDIR> <args...>: as run_aq, with TMPDIR set for the command only (its output kept outside both).
# shellcheck disable=SC2034 # OUT is read by the checks below (eval)
run_tmpdir() {
    local dir="$1"
    shift
    CODE=0
    TMPDIR="$dir" bash "$AQ" "$@" >"$T/run.out" 2>"$T/run.err" || CODE=$?
    OUT="$(cat "$T/run.out")"
    ERR="$(cat "$T/run.err")"
    rm -f "$T/run.out" "$T/run.err"
}
mkdir "$P/review-tmp" "$T/wt/review-tmp"
ln -s "$P/review-tmp" "$T/elsewhere/tmp-alias"
mode approve
for inside in "$P/review-tmp" "$T/wt/review-tmp" "$T/elsewhere/tmp-alias" "$T/elsewhere/../wt/review-tmp" review-tmp; do
    before="$(calls)"
    run_tmpdir "$inside" review-doc --request ../in/request.md ../in/plan.md
    left="$(find "$P/review-tmp" "$T/wt/review-tmp" -mindepth 1 | head -n 1)"
    check "TMPDIR=${inside#"$T"/} (inside a checkout): exit 1, nothing written, codex not run (exit $CODE: $ERR${left:+; left: $left})" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "(TMPDIR) is inside the checkout" && [ -z "$left" ] && [ "$(calls)" = "$before" ]'
done
rm -r "$P/review-tmp" "$T/wt/review-tmp"
ln -s "$T/tmp" "$T/elsewhere/tmp-link"
for outside in ../tmp "$T/elsewhere/tmp-link"; do
    run_tmpdir "$outside" review-doc --request ../in/request.md ../in/plan.md
    check "TMPDIR=${outside#"$T"/} (outside): exit 0 (exit $CODE${ERR:+: $ERR})" [ "$CODE" = 0 ]
    check "TMPDIR=${outside#"$T"/}: codex gets the report path in the canonical TMPDIR" \
        eval '[ "$(values -o | grep -c "^$T/tmp/tmp\.[^/]*/report\.md$")" = 1 ]'
    check "TMPDIR=${outside#"$T"/}: both checkouts are clean while codex runs, nothing left" eval 'clean_during && tmp_clean'
done

echo "# a report without a valid verdict line, no report, codex failing"
for case in "no-verdict|Looks fine." "marked|**VERDICT: approve**" "not-last|One more thought." "silent|without a report"; do
    mode "${case%%|*}"
    run_aq review-doc --request ../in/request.md ../in/plan.md --output "$T/elsewhere/bad.md"
    check "${case%%|*}: exit 1, nothing on stdout or in --output, the reason on stderr (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/bad.md" ] && contains "$ERR" "${case#*|}"'
    check "${case%%|*}: nothing left in the temporary directory" tmp_clean
done
mode fail
run_aq review-doc --request ../in/request.md ../in/plan.md
check "codex failing: exit 1, its code and last output on stderr (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "codex failed (exit 3)" && contains "$ERR" "stream disconnected"'
check "codex failing: nothing left in the temporary directory" tmp_clean

echo "# the time limit and a signal stop codex"
mode hang
rm -f "$FAKE/pid"
started=$SECONDS
run_aq review-doc --request ../in/request.md ../in/plan.md --timeout 1
check "--timeout 1: exit 1 within seconds, the limit named (exit $CODE after $((SECONDS - started)) s: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ $((SECONDS - started)) -lt 20 ] && contains "$ERR" "did not finish within 1 s"'
check "--timeout 1: codex is stopped, nothing left in the temporary directory" eval 'gone "$(cat "$FAKE/pid")" && tmp_clean'
rm -f "$FAKE/pid"
bash "$AQ" review-doc --request ../in/request.md ../in/plan.md >"$T/signal.out" 2>"$T/signal.err" &
aq=$!
for _ in $(seq 100); do
    [ ! -s "$FAKE/pid" ] || break
    sleep 0.1
done
CODE=0
kill -TERM "$aq"
wait "$aq" || CODE=$?
check "TERM while codex runs: exit 1, «interrupted», codex stopped, nothing left (exit $CODE: $(cat "$T/signal.err"))" \
    eval '[ "$CODE" = 1 ] && [ ! -s "$T/signal.out" ] && grep -q interrupted "$T/signal.err" && gone "$(cat "$FAKE/pid")" && tmp_clean'

echo "# no codex"
NO_CODEX=""
IFS=: read -ra dirs <<<"$PATH"
for dir in "${dirs[@]}"; do
    [ -n "$dir" ] && [ ! -e "$dir/codex" ] || continue
    NO_CODEX+="${NO_CODEX:+:}$dir"
done
before="$(calls)"
PATH="$NO_CODEX" run_aq review-doc --request ../in/request.md ../in/plan.md
check "no codex in PATH: exit 1, «missing tools: codex», never approve (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "missing tools: codex" && [ "$(calls)" = "$before" ] && tmp_clean'

echo "# a wrong input: exit 1, the reason on stderr, codex not run"
printf '' >"$T/in/empty.md"
printf 'a\0b\n' >"$T/in/binary.md"
printf 'secret' >"$T/in/unreadable.md"
chmod 000 "$T/in/unreadable.md"
printf '<svg/>' >"$T/in/flow.svg"
printf 'PNG' >"$T/in/diagram"
mode approve
# refused <what the error says> <args...>
refused() {
    local want="$1" before
    shift
    # shellcheck disable=SC2034 # read by the check below (eval)
    before="$(calls)"
    run_aq review-doc "$@"
    check "${*//$T\//}: exit 1, «$want» (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "$want" && [ "$(calls)" = "$before" ] && tmp_clean'
}
refused "--request <file> with the owner's request" ../in/plan.md
refused "the request file ../in/none.md does not exist" --request ../in/none.md ../in/plan.md
refused "the document ../in/none.md does not exist" --request ../in/request.md ../in/none.md
refused "the document ../in is not a file" --request ../in/request.md ../in
refused "is empty" --request ../in/request.md ../in/empty.md
refused "is not a text file" --request ../in/request.md ../in/binary.md
[ "$(id -u)" = 0 ] || refused "cannot be read" --request ../in/request.md ../in/unreadable.md
refused "the image ../in/none.png does not exist" --request ../in/request.md ../in/plan.md ../in/none.png
refused "is not png, jpg, jpeg, gif or webp" --request ../in/request.md ../in/plan.md ../in/flow.svg
refused "is not png, jpg, jpeg, gif or webp" --request ../in/request.md ../in/plan.md ../in/diagram
refused "the --changed file ../in/none.md does not exist" --request ../in/request.md --changed ../in/none.md ../in/plan.md
refused "--answers needs --previous" --request ../in/request.md --answers ../in/answers.md ../in/plan.md
refused "unknown option --model" --request ../in/request.md --model gpt ../in/plan.md
refused "no document" --request ../in/request.md
refused "--request is given twice" --request ../in/request.md --request ../in/request.md ../in/plan.md
refused "--request needs a value" ../in/plan.md --request
refused "--timeout: a number of seconds expected" --request ../in/request.md --timeout 5m ../in/plan.md
refused "the directory of $T/none/review.md does not exist" --request ../in/request.md --output "$T/none/review.md" ../in/plan.md
cd "$T/elsewhere"
refused "not in a git checkout" --request "$T/in/request.md" "$T/in/plan.md"
chmod 644 "$T/in/unreadable.md"

echo "# -- ends the options"
cd "$T/wt"
printf '# Черновик\n' >"$T/wt/--draft.md"
run_aq review-doc --request ../in/request.md -- --draft.md
check "-- --draft.md: the document, reviewed (exit $CODE: $ERR)" eval '[ "$CODE" = 0 ] && contains "$(cat "$FAKE/stdin")" "THE DOCUMENT (--draft.md)"'
rm "$T/wt/--draft.md"

# --- --pages: a mock-up reviewed in the browser of the run --------------------------------------------------------------
# An invented canvas: two boards in order (one on the second page, a page that fills), a board without its file, a
# screen the index does not list, a component of a design system (not a screen), notes, a stale support.js of its own,
# the runtime and the reference of the type. An invented page artifact: index.html.
CANVAS="$T/in/canvas"
mkdir -p "$CANVAS/project/flows" "$CANVAS/project/ds/brand" "$CANVAS/artifact-type/reference"
printf 'window.inventedRuntime = 3;\n' >"$CANVAS/artifact-type/dc-runtime.js"
printf '# Format\n' >"$CANVAS/artifact-type/reference/format.md"
for screen in Main flows/Pay Extra ds/brand/Button; do
    printf '<!doctype html><script src="./support.js"></script><x-dc>%s</x-dc>\n' "$screen" >"$CANVAS/project/$screen.dc.html"
done
printf 'window.staleRuntime = 1;\n' >"$CANVAS/project/support.js"
cat >"$CANVAS/project/canvas.json" <<'EOF'
{"v": 3, "title": "Запись в кофейню", "pages": [{"id": "flow", "name": "Поток"}, {"id": "pay", "name": "Оплата"}],
 "boards": {"Main.dc.html": {"x": 0, "y": 0, "w": 390, "h": 844, "title": "Главный"},
            "flows/Pay.dc.html": {"x": 500, "y": 0, "w": 1440, "h": 900, "title": "Оплата", "page": "pay", "expand": "fill",
                                  "is_interactive": true},
            "Gone.dc.html": {"x": 0, "y": 1000, "w": 390, "h": 844, "title": "Удалённый"}},
 "order": ["flows/Pay.dc.html", "Main.dc.html", "Gone.dc.html"],
 "notes": {"n1": {"x": 0, "y": -300, "text": "Запись", "kind": "title1", "maxW": 1800},
           "n2": {"x": 0, "y": 900, "text": "Оплата картой\nили наличными", "page": "pay"},
           "n3": {"x": 5, "y": 5, "kind": "arrow"}}}
EOF
PAGE="$T/in/page"
mkdir -p "$PAGE"
printf '<!doctype html><title>Запись</title><button>10:00</button>\n' >"$PAGE/index.html"
# fingerprint <dir>: the paths, types, sizes, modes, times and contents of everything in it.
fingerprint() { (cd "$1" && find . -printf '%p %y %s %m %T@\n' | sort && find . -type f -exec md5sum {} + | sort); }
# shellcheck disable=SC2034 # read by the checks below (eval)
CANVAS_PRINT="$(fingerprint "$CANVAS")" PAGE_PRINT="$(fingerprint "$PAGE")"
# The arguments of the last codex call, -o shown as <report>, -c as <config>, -i as <image>.
pages_shape() {
    awk 'p == "-o" { print "<report>"; p = ""; next } p == "-c" { print "<config>"; p = ""; next }
        p == "-i" { print "<image>"; p = ""; next } { print; p = $0 }' "$FAKE/args" | paste -sd ' ' -
}
# conf <key>: the value of -c mcp_servers.agent_queue_browser.<key> in the last codex call.
conf() { values -c | sed -n "s/^mcp_servers\.agent_queue_browser\.$1=//p"; }
run_dir() { dirname "$(values -o)"; }
served() { grep -qxF "$1 $2" "$FAKE/fetched"; }
# closed <origin>: nothing answers there any more.
closed() { ! (exec 3<>"/dev/tcp/127.0.0.1/${1##*:}") 2>/dev/null; }
# stopped: the fake browser of the last run, the local server (its command line names the copy) and the port are gone,
# nothing left.
stopped() {
    [ -s "$FAKE/browser-pid" ] && [ -s "$FAKE/origin" ] && gone "$(cat "$FAKE/browser-pid")" \
        && ! pgrep -f -- "$T/tmp/tmp" >/dev/null && closed "$(cat "$FAKE/origin")" && tmp_clean
}
# fresh: no trace of an earlier run of the fakes.
fresh() { rm -f "$FAKE/browser-pid" "$FAKE/origin" "$FAKE/pid" "$FAKE/fetched" "$FAKE/stdin"; }
# listener <log> <reply>: a TCP server on a free port of 127.0.0.1 in the background, its port in $FAKE/listener-port,
# its process id in LISTENER and among the fake browsers (they go at the end); the first line of every request goes to
# <log>, and <reply> goes back with {target} replaced by the request's path without its first slash.
LISTENER=""
listener() {
    rm -f "$FAKE/listener-port"
    python3 -I -u -c '
import socket, sys
log, reply = sys.argv[1], sys.argv[2]
server = socket.socket()
server.bind(("127.0.0.1", 0))
server.listen(16)
print(server.getsockname()[1], flush=True)
while True:
    client, _ = server.accept()
    client.settimeout(5)
    try:
        request = client.recv(4096).decode(errors="replace")
    except OSError:
        request = ""
    with open(log, "a") as out:
        out.write(request.split("\r\n")[0] + "\n")
    path = request.split(" ")[1] if request.count(" ") >= 2 else "/"
    try:
        client.sendall(reply.replace("{target}", path[1:]).encode())
    except OSError:
        pass
    client.close()
' "$1" "$2" >"$FAKE/listener-port" &
    LISTENER=$!
    echo "$LISTENER" >>"$FAKE/browser-pids"
    for _ in $(seq 100); do
        [ ! -s "$FAKE/listener-port" ] || return 0
        sleep 0.1
    done
}
# The forbidden target: a second local server, not allowed. Nothing may reach it.
listener "$FAKE/forbidden.log" $'HTTP/1.0 200 OK\r\n\r\nforbidden target reached\n'
cp "$FAKE/listener-port" "$FAKE/forbidden-port"
: >"$FAKE/forbidden.log"
FORBIDDEN="$(cat "$FAKE/forbidden-port")"

echo "# --pages: a Design canvas, from the main checkout, no document"
cd "$P"
mode browse
fresh
run_aq review-doc --request "$T/in/request.md" --pages "$CANVAS"
check "exit 0, the report on stdout, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "Экраны просмотрены.\n\nVERDICT: approve")" ]'
same "exec --json -s read-only --ephemeral -C $MAIN -o <report> $(printf -- '-c <config> %.0s' 1 2 3 4 5 6 7)-- -" "$(pages_shape)" \
    "codex exec --json, read-only, ephemeral, in the main checkout, seven -c, no -i without images, no other override"
same "args command cwd default_tools_approval_mode enabled_tools env startup_timeout_sec" \
    "$(values -c | sed -n 's/^mcp_servers\.agent_queue_browser\.\([a-z_]*\)=.*/\1/p' | sort | paste -sd ' ' -)" \
    "every -c is a key of the one MCP server agent_queue_browser: nothing else of the user's config is overridden"
ORIGIN="$(cat "$FAKE/origin" 2>/dev/null)" || ORIGIN=""
RUN="$(run_dir)"
check "the local copy is served on 127.0.0.1: $ORIGIN" eval '[[ "$ORIGIN" =~ ^http://127\.0\.0\.1:[0-9]+$ ]]'
check "only 127.0.0.1 listens on its port: $(tr '\n' ' ' <"$FAKE/listen")" eval '[ "$(cat "$FAKE/listen")" = "/proc/net/tcp 0100007F" ]'
same "\"$T/bin/npx\"" "$(conf command)" "the server is npx, the one PATH finds"
mapfile -t BARGS < <(conf args | jq -r '.[]')
check "npx -y of a pinned @playwright/mcp, not latest: ${BARGS[*]:0:2}" \
    eval '[ "${BARGS[0]:-}" = -y ] && [[ "${BARGS[1]:-}" =~ ^@playwright/mcp@[0-9]+\.[0-9]+\.[0-9]+$ ]]'
same "--headless --isolated --allowed-origins $ORIGIN;https://fonts.googleapis.com;https://fonts.gstatic.com;https://cdnjs.cloudflare.com;https://cdn.jsdelivr.net;https://unpkg.com;https://cdn.tailwindcss.com;https://code.jquery.com --proxy-server $ORIGIN --proxy-bypass <-loopback> --config $RUN/browser/config.json --output-dir $RUN/browser/output" \
    "${BARGS[*]:2}" "headless, isolated, the local copy and the font and CDN hosts only, every request through the local server (loopback too), its config and output in the temporary directory"
same '{"browser":{"launchOptions":{"args":["--webrtc-ip-handling-policy=disable_non_proxied_udp","--disable-quic","--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1"]}}}' \
    "$(jq -c . "$FAKE/browser-config.json" 2>/dev/null)" "its config: WebRTC without UDP of its own, no QUIC, no host name resolved by the browser"
same "python3 -I -u $KIT_ROOT/lib/review-doc-server.py $RUN/pages fonts.googleapis.com:443 fonts.gstatic.com:443 cdnjs.cloudflare.com:443 cdn.jsdelivr.net:443 unpkg.com:443 cdn.tailwindcss.com:443 code.jquery.com:443" \
    "$(paste -sd ' ' "$FAKE/server-cmdline")" "the local server serves the copy and tunnels only to the font and CDN hosts, on port 443"
same "\"$RUN/browser\"" "$(conf cwd)" "the server starts in the temporary directory"
check "its env: the marker of the run, a hex token, not a path; TMPDIR in the temporary directory: $(conf env)" \
    eval '[[ "$(conf env)" =~ ^\{AGENT_QUEUE_REVIEW_BROWSER=\"[0-9a-f]{32}\",TMPDIR=\"$RUN/b\"\}$ ]]'
same '"approve"' "$(conf default_tools_approval_mode)" "its tool calls are approved in this run"
same 120 "$(conf startup_timeout_sec)" "startup_timeout_sec 120"
TOOLS="$(conf enabled_tools | jq -r '.[]')"
for tool in browser_run_code_unsafe browser_evaluate browser_file_upload browser_drop; do
    check "the tools of the browser exclude $tool" eval '[ -n "$TOOLS" ] && not grep -qx "$tool" <<<"$TOOLS"'
done
for tool in browser_navigate browser_take_screenshot browser_snapshot browser_resize browser_click browser_type; do
    check "the tools of the browser include $tool" grep -qx "$tool" <<<"$TOOLS"
done
check "the browser started as configured: its arguments, directory and TMPDIR" \
    eval '[ "$(cat "$FAKE/npx-args")" = "$(printf "%s\n" "${BARGS[@]}")" ] && [ "$(cat "$FAKE/npx-cwd")" = "$RUN/browser" ] && [ "$(cat "$FAKE/npx-tmpdir")" = "$RUN/b" ]'
check "the screens are served as exported: $(paste -sd ',' "$FAKE/fetched")" \
    eval 'served 200 project/Main.dc.html && cmp -s "$FAKE/served/project/Main.dc.html" "$CANVAS/project/Main.dc.html" && served 200 project/flows/Pay.dc.html && served 200 project/Extra.dc.html'
check "a board without its file answers 404" served 404 project/Gone.dc.html
check "the local server lets nothing else through: the forbidden target plainly, as a WebSocket, by other names and schemes, the server's port by another name or as a tunnel, an allowed host on another port or over http — 403 each: $(paste -sd ',' "$FAKE/forbidden" 2>/dev/null)" \
    eval '[ "$(grep -c "^403 " "$FAKE/forbidden" 2>/dev/null)" = 9 ] && [ "$(wc -l <"$FAKE/forbidden")" = 9 ]'
check "the forbidden target got no request: $(head -n 3 "$FAKE/forbidden.log" | paste -sd ',')" eval '[ ! -s "$FAKE/forbidden.log" ]'
check "support.js next to the screens is the runtime (project/ and project/flows/), the stale one replaced" \
    eval 'served 200 project/support.js && cmp -s "$FAKE/served/project/support.js" "$CANVAS/artifact-type/dc-runtime.js" && served 200 project/flows/support.js && cmp -s "$FAKE/served/project/flows/support.js" "$CANVAS/artifact-type/dc-runtime.js"'
prompt
for want in "1. flows/Pay.dc.html — «Оплата», 1440×900, page «Оплата», expand: fill (a page: 1440 wide, as tall as it grows), interactive — $ORIGIN/project/flows/Pay.dc.html" \
    "2. Main.dc.html — «Главный», 390×844, page «Поток» — $ORIGIN/project/Main.dc.html" \
    "3. Gone.dc.html — «Удалённый», 390×844, page «Поток» — no such file in the copy: $ORIGIN/project/Gone.dc.html answers 404" \
    "4. Extra.dc.html — not in project/canvas.json" "A Design canvas «Запись в кофейню», 4 screens in the order of project/canvas.json" \
    "$(printf 'The notes of the canvas:\n- title, page «Поток»: Запись\n- sticky, page «Оплата»: Оплата картой\n  или наличными\n===== END THE SCREENS =====')"; do
    check "the prompt lists «${want//$'\n'/ | }»" contains "$PROMPT_TEXT" "$want"
done
check "the screens come in the order of canvas.json, then the boards and files it does not order; no component of ds/, no note without text" \
    eval '[ "$(sed -n "/BEGIN THE SCREENS/,/END THE SCREENS/p" <<<"$PROMPT_TEXT" | grep -oE "^[0-9]+\. [^ ]+" | paste -sd " " -)" = "1. flows/Pay.dc.html 2. Main.dc.html 3. Gone.dc.html 4. Extra.dc.html" ] && not contains "$PROMPT_TEXT" "Button.dc.html" && not contains "$PROMPT_TEXT" "arrow"'
for want in "the browser of the MCP server agent_queue_browser" "$ORIGIN/" "fonts.googleapis.com, fonts.gstatic.com" \
    "browser: not the owner's Chrome, not claude.ai, not computer use" "open it with browser_navigate at its URL" \
    "click through its states and transitions" "also at the phone width 390" "compare it with the neighbouring screens" \
    "could not open or view is a finding of severity high" "never approve a screen you have not viewed" \
    "The copy of the artifact's files is in $RUN/pages" "artifact-type/reference/" \
    "The export had its own project/support.js, which the runtime replaced" "/_blob/" \
    "whose href starts with / is relative to the canvas root, project/" \
    "contradictions with the owner's request and decisions" "$(cat "$T/in/request.md")" "$(printf 'VERDICT: approve\n')"; do
    check "the prompt says «${want//$'\n'/ }»" contains "$PROMPT_TEXT" "$want"
done
for absent in "THE DOCUMENT" "No images" "CHANGED" "THE PREVIOUS REPORT"; do
    check "no «$absent» without a document, --changed and --previous" \
        eval 'contains "$PROMPT_TEXT" "BEGIN THE SCREENS" && not contains "$PROMPT_TEXT" "$absent"'
done
check "both checkouts are clean while codex runs" clean_during
check "reviewed, and the canvas exported is unchanged" eval '[ "$CODE" = 0 ] && [ "$(fingerprint "$CANVAS")" = "$CANVAS_PRINT" ]'
check "after success: the browser and the local server stopped, the port closed, nothing left" stopped

# serve <arguments...>: lib/review-doc-server.py alone in the background, its log in $FAKE/server-alone.log; SERVER_PID,
# and SERVER_PORT once it listens (empty when it does not).
serve() {
    python3 -I -u "$KIT_ROOT/lib/review-doc-server.py" "$@" >"$FAKE/server-alone.out" 2>"$FAKE/server-alone.log" &
    SERVER_PID=$!
    echo "$SERVER_PID" >>"$FAKE/browser-pids"
    SERVER_PORT=""
    for _ in $(seq 100); do
        SERVER_PORT="$(sed -n 's/^Serving HTTP on 127\.0\.0\.1 port \([0-9][0-9]*\)$/\1/p' "$FAKE/server-alone.out" 2>/dev/null)"
        [ -z "$SERVER_PORT" ] || return 0
        sleep 0.1
    done
}
# response <port> <request line>: the whole answer of the server on 127.0.0.1:<port> to the request, without CR.
response() {
    local answer
    answer="$({ exec 3<>"/dev/tcp/127.0.0.1/$1" && printf '%s\r\nHost: 127.0.0.1:%s\r\n\r\n' "$2" "$1" >&3 \
        && timeout 5 cat <&3; } 2>/dev/null)" || true
    printf '%s\n' "${answer//$'\r'/}"
}

echo "# --pages: the local server is the browser's proxy — a redirect's next hop and a WebSocket are asked for like any request"
# The server alone, with an allowed host of the test's own: a stand-in for a CDN (plain HTTP inside the tunnel) that
# redirects every request to the URL its path names.
: >"$FAKE/cdn.log"
listener "$FAKE/cdn.log" $'HTTP/1.0 302 Found\r\nLocation: {target}\r\n\r\n'
CDN="$(cat "$FAKE/listener-port")" CDN_PID="$LISTENER"
serve "$PAGE" "127.0.0.1:$CDN"
PROXY="$SERVER_PORT" PROXY_PID="$SERVER_PID"
# through <request line> [<request>]: the request line sent to the local server as a browser sends it, then, when it is
# a CONNECT let through, <request> inside the tunnel; prints the status line of each answer and the Location of the
# second.
through() {
    local line host="${1#* }"
    host="${host%% *}"
    host="${host#*://}"
    host="${host%%/*}"
    exec 3<>"/dev/tcp/127.0.0.1/$PROXY"
    printf '%s\r\nHost: %s\r\n\r\n' "$1" "$host" >&3
    IFS= read -r line <&3 || line=""
    printf '%s\n' "${line%$'\r'}"
    if [ -n "${2:-}" ] && [[ "$line" == "HTTP/1."?" 200 "* ]]; then
        while IFS= read -r line <&3 && [ "$line" != $'\r' ]; do :; done
        printf '%s\r\n\r\n' "$2" >&3
        sed -n '1s/\r$//p; s/^Location: \(.*\)\r$/\1/p' <&3
    fi
    exec 3<&-
}
answer="$(through "GET http://127.0.0.1:$PROXY/index.html HTTP/1.1")" || answer=""
check "its own origin, asked for as of a proxy: 200 ($answer)" contains "$answer" " 200 "
for target in http https; do
    answer="$(through "CONNECT 127.0.0.1:$CDN HTTP/1.1" "GET /$target://127.0.0.1:$FORBIDDEN/hop HTTP/1.0")" || answer=""
    same "$(printf 'HTTP/1.0 200 Connection established\nHTTP/1.0 302 Found\n%s://127.0.0.1:%s/hop' "$target" "$FORBIDDEN")" \
        "$answer" "a CONNECT to an allowed host:port is tunnelled; that host redirects to the forbidden target over $target"
done
answer="$(through "GET http://127.0.0.1:$FORBIDDEN/hop HTTP/1.1")" || answer=""
check "the next hop over http, asked for as the browser does after the redirect: 403 ($answer)" contains "$answer" " 403 Blocked by agent-queue review-doc"
answer="$(through "CONNECT 127.0.0.1:$FORBIDDEN HTTP/1.1" "GET /hop HTTP/1.0")" || answer=""
check "the next hop over https, and a WebSocket to the forbidden target (both a CONNECT): 403, no tunnel ($answer)" \
    eval '[ "$(wc -l <<<"$answer")" = 1 ] && contains "$answer" " 403 Blocked by agent-queue review-doc"'
check "the forbidden target got no request: $(head -n 3 "$FAKE/forbidden.log" | paste -sd ',')" eval '[ ! -s "$FAKE/forbidden.log" ]'
same "$(printf 'GET /http://127.0.0.1:%s/hop HTTP/1.0\nGET /https://127.0.0.1:%s/hop HTTP/1.0' "$FORBIDDEN" "$FORBIDDEN")" \
    "$(cat "$FAKE/cdn.log")" "the allowed host got the two requests sent through the tunnel"
check "the refused requests are logged as blocked" eval '[ "$(grep -c "^blocked " "$FAKE/server-alone.log" 2>/dev/null)" = 2 ]'
kill "$PROXY_PID" "$CDN_PID" 2>/dev/null || true
wait "$PROXY_PID" "$CDN_PID" 2>/dev/null || true

echo "# --pages: the local server serves only the files of its directory and follows no symbolic link, one put there later too"
# Outside the directory served, a file with a line of its own; inside, links to it and to its directory (absolute and
# relative), a link inside, and a pipe.
SERVED="$T/served" OUTSIDE="$T/outside"
mkdir -p "$SERVED/sub" "$OUTSIDE"
printf 'line from outside the copy\n' >"$OUTSIDE/private.txt"
printf '<p>Запись</p>\n' >"$SERVED/index.html"
printf 'file of the copy\n' >"$SERVED/real.txt"
printf 'file of the copy, in sub\n' >"$SERVED/sub/real.txt"
ln -s "$OUTSIDE/private.txt" "$SERVED/file-link"
ln -s "$OUTSIDE" "$SERVED/dir-link"
ln -s ../outside/private.txt "$SERVED/relative-link"
ln -s real.txt "$SERVED/inner-link"
mkfifo "$SERVED/pipe"
mkdir -p "$SERVED/bad/index.html"
serve "$SERVED"
# unseen <path>: the server answers 404 for <path>, asked for as a path and as a proxy's absolute URL, with nothing from
# outside.
unseen() {
    local answer
    for answer in "$(response "$SERVER_PORT" "GET $1 HTTP/1.1")" \
        "$(response "$SERVER_PORT" "GET http://127.0.0.1:$SERVER_PORT$1 HTTP/1.1")"; do
        [[ "$answer" == "HTTP/1.0 404 "* ]] && not contains "$answer" "line from outside the copy" || return 1
    done
}
for want in "/|<p>Запись</p>" "/real.txt|file of the copy" "/sub/real.txt|file of the copy, in sub"; do
    check "${want%%|*} is served: 200 and its file" eval '[[ "$(response "$SERVER_PORT" "GET ${want%%|*} HTTP/1.1")" == "HTTP/1.0 200 "*"${want#*|}" ]]'
done
check "a directory without its slash is redirected to it" \
    eval '[[ "$(response "$SERVER_PORT" "GET /sub HTTP/1.1")" == "HTTP/1.0 301 "*"Location: /sub/"* ]]'
check "a directory without index.html is not listed: 404" eval '[[ "$(response "$SERVER_PORT" "GET /sub/ HTTP/1.1")" == "HTTP/1.0 404 "* ]]'
for path in /file-link /dir-link/private.txt /relative-link /inner-link /pipe /../outside/private.txt \
    /%2e%2e/outside/private.txt; do
    check "$path: 404, as a path and through the proxy, nothing from outside" unseen "$path"
done
# Links put in place of a file and of a directory after the server started and served them.
rm "$SERVED/real.txt"
ln -s "$OUTSIDE/private.txt" "$SERVED/real.txt"
rm -r "$SERVED/sub"
ln -s "$OUTSIDE" "$SERVED/sub"
for path in /real.txt /sub/private.txt; do
    check "$path, made a link after the server served it: 404, as a path and through the proxy, nothing from outside" unseen "$path"
done
check "the server still serves" eval '[[ "$(response "$SERVER_PORT" "GET /index.html HTTP/1.1")" == "HTTP/1.0 200 "* ]]'
# A directory named index.html, asked for again and again: each answer is 404 and the server keeps no descriptor.
descriptors() { find "/proc/$SERVER_PID/fd" -mindepth 1 2>/dev/null | wc -l; }
BEFORE_FDS="$(descriptors)"
ANSWERS=""
for _ in 1 2 3 4 5 6; do
    for request in "GET /bad/" "HEAD /bad/" "GET http://127.0.0.1:$SERVER_PORT/bad/" "HEAD http://127.0.0.1:$SERVER_PORT/bad/"; do
        ANSWERS+="$(response "$SERVER_PORT" "$request HTTP/1.1" | head -n 1)"$'\n'
    done
done
for _ in $(seq 20); do
    [ "$(descriptors)" != "$BEFORE_FDS" ] || break
    sleep 0.1
done
check "/bad/ with a directory index.html: 404 to GET and HEAD, by path and through the proxy, 24 times of 24: $(sort <<<"$ANSWERS" | uniq -c | paste -sd ',')" \
    eval '[ "$(grep -c "^HTTP/1.0 404 " <<<"$ANSWERS")" = 24 ]'
check "after them the server holds as many descriptors as before ($BEFORE_FDS before, $(descriptors) after)" \
    eval '[ "$(descriptors)" = "$BEFORE_FDS" ]'
check "the server still serves" eval '[[ "$(response "$SERVER_PORT" "GET /index.html HTTP/1.1")" == "HTTP/1.0 200 "* ]]'
kill "$SERVER_PID" 2>/dev/null || true
wait "$SERVER_PID" 2>/dev/null || true

echo "# --pages: a connection or tunnel through which nothing moves is dropped at the deadline, and the server goes on"
# Two allowed hosts of the test's own: a sink, which takes connections and never reads, and a flood, which writes
# without end.
rm -f "$FAKE/ends-ports"
python3 -I -u -c '
import socket, threading
def pour(client):
    try:
        while True:
            client.sendall(b"x" * 65536)
    except OSError:
        pass
def end(flood):
    server = socket.socket()
    server.bind(("127.0.0.1", 0))
    server.listen(8)
    def run():
        held = []
        while True:
            client, _ = server.accept()
            held.append(client)
            if flood:
                threading.Thread(target=pour, args=(client,), daemon=True).start()
    threading.Thread(target=run, daemon=True).start()
    return server.getsockname()[1]
print(end(False), end(True), flush=True)
threading.Event().wait()
' >"$FAKE/ends-ports" &
ENDS_PID=$!
echo "$ENDS_PID" >>"$FAKE/browser-pids"
for _ in $(seq 100); do
    [ ! -s "$FAKE/ends-ports" ] || break
    sleep 0.1
done
read -r SINK FLOOD <"$FAKE/ends-ports" || true
serve --idle 1 "$PAGE" "127.0.0.1:$SINK" "127.0.0.1:$FLOOD"
# load: the threads and the sockets of the server.
load() { printf '%s threads, %s sockets' "$(find "/proc/$SERVER_PID/task" -mindepth 1 -maxdepth 1 | wc -l)" \
    "$(find "/proc/$SERVER_PID/fd" -lname 'socket:*' 2>/dev/null | wc -l)"; }
IDLE_LOAD="$(load)"
# Three connections: a tunnel into the sink, written until it takes no more and then closed; a tunnel from the flood,
# never read; a connection that sends nothing. The last two stay open until the client is stopped.
rm -f "$FAKE/tunnels"
python3 -I -u -c '
import socket, sys, time
port, sink, flood = sys.argv[1:4]
def tunnel(target):
    client = socket.create_connection(("127.0.0.1", int(port)))
    client.sendall(f"CONNECT 127.0.0.1:{target} HTTP/1.1\r\nHost: 127.0.0.1:{target}\r\n\r\n".encode())
    reply = b""
    while b"\r\n\r\n" not in reply:
        reply += client.recv(1)
    return client, reply.split(b" ")[1].decode()
into, status = tunnel(sink)
into.setblocking(False)
sent, moved = 0, time.monotonic()
while time.monotonic() - moved < 0.5:
    try:
        sent += into.send(b"y" * 65536)
        moved = time.monotonic()
    except BlockingIOError:
        time.sleep(0.02)
into.close()
print("sink", status, sent)
out, status = tunnel(flood)
print("flood", status)
silent = socket.create_connection(("127.0.0.1", int(port)))
print("ready", flush=True)
time.sleep(60)
' "$SERVER_PORT" "$SINK" "$FLOOD" >"$FAKE/tunnels" 2>/dev/null &
CLIENTS=$!
echo "$CLIENTS" >>"$FAKE/browser-pids"
for _ in $(seq 100); do
    ! grep -q '^ready$' "$FAKE/tunnels" 2>/dev/null || break
    sleep 0.1
done
BUSY_LOAD="$(load)"
for _ in $(seq 60); do
    [ "$(load)" != "$IDLE_LOAD" ] || break
    sleep 0.1
done
check "the sink took data until it stopped, the flood answered: $(paste -sd ',' "$FAKE/tunnels" 2>/dev/null)" \
    eval '[ "$(awk "\$1 == \"sink\" && \$2 == 200 && \$3 > 1000000" "$FAKE/tunnels" | wc -l)" = 1 ] && grep -qx "flood 200" "$FAKE/tunnels"'
check "with the three connections the server holds more than when idle ($IDLE_LOAD; $BUSY_LOAD)" [ "$BUSY_LOAD" != "$IDLE_LOAD" ]
check "within 6 s of --idle 1 the server is back to its idle load, the clients still connected ($(load); idle: $IDLE_LOAD)" \
    eval '[ "$(load)" = "$IDLE_LOAD" ] && kill -0 "$CLIENTS"'
check "the server still serves" eval '[[ "$(response "$SERVER_PORT" "GET /index.html HTTP/1.1")" == "HTTP/1.0 200 "* ]]'
kill "$SERVER_PID" "$CLIENTS" "$ENDS_PID" 2>/dev/null || true
wait "$SERVER_PID" "$CLIENTS" "$ENDS_PID" 2>/dev/null || true

echo "# --pages: a page artifact with its document, an image and a next round, from a worktree"
cd "$T/wt"
mode browse-changes
fresh
run_aq review-doc ../in/plan.md ../in/flow.png --pages ../in/page --request ../in/request.md --changed ../in/changed.md \
    --previous ../in/previous.md --answers ../in/answers.md --timeout 30
check "exit 4, the report on stdout (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 4 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "1. high: экран оплаты обрезан на 390.\n\nVERDICT: changes")" ]'
same "exec --json -s read-only --ephemeral -C $MAIN -o <report> $(printf -- '-c <config> %.0s' 1 2 3 4 5 6 7)-i <image> -- -" \
    "$(pages_shape)" "from a worktree: -C is the main checkout, the image after the -c settings"
check "the image is attached" cmp -s "$FAKE/images/1" "$T/in/flow.png"
check "--timeout 30 is the time limit" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 30 codex exec "
ORIGIN="$(cat "$FAKE/origin" 2>/dev/null)" || ORIGIN=""
check "index.html is served as exported" eval 'served 200 index.html && cmp -s "$FAKE/served/index.html" "$PAGE/index.html"'
prompt
for want in "A page artifact: index.html at $ORIGIN/index.html — view it at the width 1440 and at the phone width 390." \
    "THE DOCUMENT (plan.md)" "$(cat "$T/in/plan.md")" "1. flow.png" "CHANGED SCREENS, SECTIONS AND DIAGRAMS" \
    "Review only the changed screens, sections and diagrams" "every changed screen in the browser" \
    "$(cat "$T/in/changed.md")" "$(cat "$T/in/previous.md")" "$(cat "$T/in/answers.md")" "Check every previous finding"; do
    check "the prompt has «${want//$'\n'/ }»" contains "$PROMPT_TEXT" "$want"
done
check "no canvas words for a page artifact" \
    eval 'contains "$PROMPT_TEXT" "A page artifact:" && not contains "$PROMPT_TEXT" "canvas.json" && not contains "$PROMPT_TEXT" "support.js"'
check "from a worktree: both checkouts are clean while codex runs" clean_during
check "reviewed, and the page exported is unchanged" eval '[ "$CODE" = 4 ] && [ "$(fingerprint "$PAGE")" = "$PAGE_PRINT" ]'
check "after exit 4: the browser and the local server stopped, the port closed, nothing left" stopped

echo "# --pages: no approve without viewing"
for case in "no-browser|made no call of the review browser agent_queue_browser: the browser did not start" \
    "elsewhere|opened the local copy (3 calls, none a completed browser_navigate to http://127.0.0.1:"; do
    mode "${case%%|*}"
    fresh
    run_aq review-doc --request ../in/request.md --pages ../in/page --output "$T/elsewhere/unseen.md"
    check "${case%%|*}: exit 1, the reason on stderr, though the report says approve; nothing on stdout or in --output (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/unseen.md" ] && contains "$ERR" "${case#*|}" && contains "$ERR" "VERDICT: approve"'
    check "${case%%|*}: refused for the reason above, nothing left in the temporary directory" \
        eval 'contains "$ERR" "${case#*|}" && tmp_clean'
done
check "elsewhere: the browser and the local server stopped, the port closed" stopped

echo "# --pages: codex failing, the time limit and a signal stop the browser and the server too"
mode browse-fail
fresh
run_aq review-doc --request ../in/request.md --pages ../in/canvas
check "codex failing: exit 1, its code and last output on stderr (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "codex failed (exit 3)" && contains "$ERR" "stream disconnected"'
check "after an error: the browser and the local server stopped, the port closed, nothing left" stopped
mode browse-hang
fresh
started=$SECONDS
run_aq review-doc --request ../in/request.md --pages ../in/canvas --timeout 2
check "--timeout 2: exit 1 within seconds, the limit named (exit $CODE after $((SECONDS - started)) s: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && [ $((SECONDS - started)) -lt 30 ] && contains "$ERR" "did not finish within 2 s"'
check "after --timeout: codex, the browser and the local server stopped, the port closed, nothing left" \
    eval '[ -s "$FAKE/pid" ] && gone "$(cat "$FAKE/pid")" && stopped'
fresh
bash "$AQ" review-doc --request ../in/request.md --pages ../in/canvas >"$T/signal.out" 2>"$T/signal.err" &
aq=$!
for _ in $(seq 100); do
    [ ! -s "$FAKE/pid" ] || break
    sleep 0.1
done
CODE=0
kill -TERM "$aq" 2>/dev/null || true
wait "$aq" || CODE=$?
check "TERM while codex runs: exit 1, «interrupted» (exit $CODE: $(cat "$T/signal.err"))" \
    eval '[ "$CODE" = 1 ] && [ ! -s "$T/signal.out" ] && grep -q interrupted "$T/signal.err"'
check "after a signal: codex, the browser and the local server stopped, the port closed, nothing left, the canvas unchanged" \
    eval '[ -s "$FAKE/pid" ] && gone "$(cat "$FAKE/pid")" && stopped && [ "$(fingerprint "$CANVAS")" = "$CANVAS_PRINT" ]'

echo "# --pages: a wrong directory, codex not run"
mode browse
mkdir -p "$T/in/empty" "$T/in/notes/project" "$T/in/no-runtime/project" "$T/in/bad-index/project" "$T/in/blank/project" \
    "$T/in/blank/artifact-type" "$T/in/linked" "$T/in/locked"
printf 'notes\n' >"$T/in/notes/readme.txt"
printf '{"boards": {}}\n' >"$T/in/no-runtime/project/canvas.json"
cp -r "$CANVAS/artifact-type" "$T/in/bad-index/"
printf '[1, 2]\n' >"$T/in/bad-index/project/canvas.json"
cp "$CANVAS/artifact-type/dc-runtime.js" "$T/in/blank/artifact-type/"
printf '{"boards": {}, "order": []}\n' >"$T/in/blank/project/canvas.json"
cp "$PAGE/index.html" "$T/in/linked/"
ln -s "$T/in/request.md" "$T/in/linked/request.md"
cp "$PAGE/index.html" "$T/in/locked/"
printf 'secret' >"$T/in/locked/draft.html"
chmod 000 "$T/in/locked/draft.html"
refused "the --pages directory ../in/none does not exist" --request ../in/request.md --pages ../in/none
refused "--pages ../in/plan.md is not a directory" --request ../in/request.md --pages ../in/plan.md
refused "the --pages directory ../in/empty is empty" --request ../in/request.md --pages ../in/empty
refused "is neither a Design canvas (project/canvas.json) nor a page artifact (index.html)" --request ../in/request.md --pages ../in/notes
refused "without artifact-type/dc-runtime.js" --request ../in/request.md --pages ../in/no-runtime
refused "is not a canvas index" --request ../in/request.md --pages ../in/bad-index
refused "has no screen" --request ../in/request.md --pages ../in/blank
refused "has request.md, which is neither a file nor a directory" --request ../in/request.md --pages ../in/linked
[ "$(id -u)" = 0 ] || refused "has draft.html, which cannot be read" --request ../in/request.md --pages ../in/locked
chmod 644 "$T/in/locked/draft.html"
refused "--pages is given twice" --request ../in/request.md --pages ../in/page --pages ../in/canvas
mkdir "$P/mock" "$T/wt/mock"
cp "$PAGE/index.html" "$P/mock/"
cp "$PAGE/index.html" "$T/wt/mock/"
ln -s "$P/mock" "$T/elsewhere/mock-alias"
for inside in "$P/mock" "$T/wt/mock" "$T/elsewhere/mock-alias" "$T/elsewhere/../wt/mock" mock; do
    refused "is inside the checkout" --request ../in/request.md --pages "$inside"
done
rm -r "$P/mock" "$T/wt/mock"

echo "# --pages: an export that changes while it is copied — a link in the copy — is refused, codex not run"
# cp of this scenario: the real one, then, when it has made the copy of --pages, a link out of the copy — as if the
# export had changed between the checks and the copy.
mkdir -p "$T/racing-cp"
cat >"$T/racing-cp/cp" <<EOF
#!/usr/bin/env bash
"$(command -v cp)" "\$@" || exit
case "\${*: -1}" in */pages | */folder) ln -s "$T/in/request.md" "\${*: -1}/late-link" ;; esac
EOF
chmod +x "$T/racing-cp/cp"
# shellcheck disable=SC2034 # read by the check below (eval)
before="$(calls)"
PATH="$T/racing-cp:$PATH" run_aq review-doc --request ../in/request.md --pages ../in/page
check "exit 1, «changed while it was copied: late-link», codex not run, nothing left (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "changed while it was copied: late-link is neither a file nor a directory" && [ "$(calls)" = "$before" ] && tmp_clean'
check "the page exported is unchanged" eval '[ "$(fingerprint "$PAGE")" = "$PAGE_PRINT" ]'

echo "# --pages: a TMPDIR too long for the browser's socket; fine without --pages"
LONG="$T/elsewhere/a-temporary-directory-too-long-for-a-socket"
mkdir "$LONG"
before="$(calls)"
run_tmpdir "$LONG" review-doc --request ../in/request.md --pages ../in/page
check "TMPDIR of ${#LONG} characters with --pages: exit 1, «too long», codex not run, nothing written (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "is too long for the review browser" && [ "$(calls)" = "$before" ] && [ -z "$(ls -A "$LONG")" ]'
mode approve
run_tmpdir "$LONG" review-doc --request ../in/request.md ../in/plan.md
check "the same TMPDIR without --pages: exit 0, nothing left (exit $CODE${ERR:+: $ERR})" eval '[ "$CODE" = 0 ] && [ -z "$(ls -A "$LONG")" ]'

echo "# --pages: the cleanup stops the processes of this run's browser and no other"
# Processes the command did not start, each leading a process group of its own, which must outlive it: one with a
# variable that a line of TMPDIR spells, one with the marker variable of another run.
NL_TMP="$T/n"$'\n'"AQ_UNRELATED=1"$'\n'"x"
mkdir -p "$NL_TMP"
AQ_UNRELATED=1 setsid sleep 300 &
UNRELATED=$!
AGENT_QUEUE_REVIEW_BROWSER=0123456789abcdef0123456789abcdef setsid sleep 300 &
OTHER_RUN=$!
echo "$UNRELATED $OTHER_RUN" >>"$FAKE/browser-pids"
mode browse
fresh
run_tmpdir "$NL_TMP" review-doc --request ../in/request.md --pages ../in/page
check "a TMPDIR with the line AQ_UNRELATED=1: reviewed, exit 0 (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR")})" [ "$CODE" = 0 ]
check "the browser of the run stopped, the port closed, nothing left in that TMPDIR" \
    eval '[ -s "$FAKE/browser-pid" ] && gone "$(cat "$FAKE/browser-pid")" && closed "$(cat "$FAKE/origin")" && [ -z "$(ls -A "$NL_TMP")" ]'
check "a process with AQ_UNRELATED=1 in its environment lives on" kill -0 "$UNRELATED"
check "a process with the marker variable of another run lives on" kill -0 "$OTHER_RUN"
kill "$UNRELATED" "$OTHER_RUN" 2>/dev/null || true
wait "$UNRELATED" "$OTHER_RUN" 2>/dev/null || true
rm -r "$NL_TMP"

echo "# --pages needs npx, python3 and jq; a review without it needs none of them"
# path_without <dir> <tool>...: a directory of links to every command PATH finds but the tools named, for PATH=<dir>.
path_without() {
    local dir="$1" d f name links
    shift
    mkdir "$dir"
    IFS=: read -ra dirs <<<"$PATH"
    for d in "${dirs[@]}"; do
        [ -d "$d" ] || continue
        links=()
        for f in "$d"/*; do
            name="${f##*/}"
            [ -x "$f" ] && [ ! -d "$f" ] && [ ! -e "$dir/$name" ] && [ ! -L "$dir/$name" ] || continue
            contains " $* " " $name " || links+=("$f")
        done
        [ "${#links[@]}" = 0 ] || ln -s -t "$dir" -- "${links[@]}" 2>/dev/null || true
    done
}
for tool in npx python3 jq; do
    path_without "$T/path-no-$tool" "$tool"
    # shellcheck disable=SC2034 # read by the check below (eval)
    before="$(calls)"
    PATH="$T/path-no-$tool" run_aq review-doc --request ../in/request.md --pages ../in/page
    check "no $tool in PATH, --pages: exit 1, «missing tools: $tool», codex not run (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "missing tools: $tool" && [ "$(calls)" = "$before" ] && tmp_clean'
done
path_without "$T/path-none" npx python3 jq
mode approve
PATH="$T/path-none" run_aq review-doc --request ../in/request.md ../in/plan.md
check "no npx, python3 or jq in PATH, without --pages: exit 0 as before (exit $CODE${ERR:+: $ERR})" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "VERDICT: approve" && tmp_clean'
same "exec -s read-only --ephemeral -C $MAIN -o <report> -- -" "$(shape)" "without --pages: the same codex call as before"

echo "# --pages counts only as an option with its value, as the command reads the options"
# Files named as the options, in the worktree for the run (the request and the document are read from where the command
# starts).
printf '> Запрос из файла с именем --pages.\n' >"$T/wt/--pages"
printf '> Запрос из файла с именем --.\n' >"$T/wt/--"
mode approve
PATH="$T/path-none" run_aq review-doc --request --pages ../in/plan.md
check "--request --pages: a request file named --pages, no npx, python3 or jq — a review of the document, exit 0 (exit $CODE${ERR:+: $ERR})" \
    eval '[ "$CODE" = 0 ] && contains "$(cat "$FAKE/stdin")" "Запрос из файла с именем --pages." && [ "$(shape)" = "exec -s read-only --ephemeral -C $MAIN -o <report> -- -" ]'
PATH="$T/path-none" run_aq review-doc --request ../in/request.md -- --pages
check "-- --pages: a document named --pages after the options, no npx, python3 or jq — exit 0 (exit $CODE${ERR:+: $ERR})" \
    eval '[ "$CODE" = 0 ] && contains "$(cat "$FAKE/stdin")" "THE DOCUMENT (--pages)" && [ "$(shape)" = "exec -s read-only --ephemeral -C $MAIN -o <report> -- -" ]'
for options in "--request -- --pages ../in/page" "--pages ../in/page --request ../in/request.md" \
    "../in/plan.md --timeout 30 --pages ../in/page --request ../in/request.md" \
    "--request ../in/request.md --changed ../in/changed.md --pages ../in/page ../in/plan.md"; do
    read -ra words <<<"$options"
    # shellcheck disable=SC2034 # read by the check below (eval)
    before="$(calls)"
    PATH="$T/path-no-npx" run_aq review-doc "${words[@]}"
    check "$options, no npx: exit 1, «missing tools: npx», codex not run (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "missing tools: npx" && [ "$(calls)" = "$before" ] && tmp_clean'
done
rm "$T/wt/--pages" "$T/wt/--"

# --- --dir: the documents and the mock-up of a folder of the project ---------------------------------------------------
# An invented MVP folder, committed in the worktree: three .md files at the top, one deeper and two under maket/ (all of
# them the document), a stylesheet under maket/ (a source, no document), screens at two depths, one with a space and
# Cyrillic in its name.
FOLDER="$T/wt/docs/mvp"
mkdir -p "$FOLDER/maket/orders" "$FOLDER/notes"
printf '# ТЗ MVP: Запись в кофейню\n\n### Ф1. Запись\n\n- К1.1. Тест: гость выбирает время → запись создана.\n' >"$FOLDER/tz.md"
printf '# План MVP\n\n### mvp-docs — Утверждённые документы MVP\n' >"$FOLDER/plan.md"
printf '# Решения по MVP\n\n> Делаем запись без оплаты.\n' >"$FOLDER/decisions.md"
printf '# Заметки\n\nЭкраны по порядку.\n' >"$FOLDER/notes/screens.md"
printf '# Макет\n\nЭкраны открываются из index.html.\n' >"$FOLDER/maket/README.md"
printf '# Состояния экранов\n\n- Заказы: пусто, загрузка, ошибка.\n' >"$FOLDER/maket/states.md"
printf 'body { margin: 0 }\n' >"$FOLDER/maket/style.css"
printf '<!doctype html><title>Экраны</title><a href="orders/list.html">Заказы</a>\n' >"$FOLDER/maket/index.html"
printf '<!doctype html><title>Заказы</title><p>Пусто</p>\n' >"$FOLDER/maket/orders/list.html"
printf '<!doctype html><title>Ошибка оплаты</title>\n' >"$FOLDER/maket/Ошибка оплаты.html"
git -C "$T/wt" add docs
git -C "$T/wt" commit -q -m "docs/mvp"
# shellcheck disable=SC2034 # read by the checks below (eval)
FOLDER_PRINT="$(fingerprint "$FOLDER")"
printf '{"title": "Запись в кофейню", "tasks": [{"key": "mvp-docs"}]}\n' >"$T/in/plan.json"
# The URL path of the screen with a space and Cyrillic in its name.
ERROR_SCREEN="maket/$(jq -rn '"Ошибка оплаты.html" | @uri')"

echo "# --dir: a folder inside a worktree, from the worktree, with the plan file as its document"
cd "$T/wt"
mode browse
fresh
run_aq review-doc --request ../in/request.md --dir docs/mvp ../in/plan.json --output "$T/elsewhere/folder.md"
check "exit 0, the report on stdout and in --output, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "Экраны просмотрены.\n\nVERDICT: approve")" ] && [ "$(cat "$T/elsewhere/folder.md")" = "$OUT" ]'
same "exec --json -s read-only --ephemeral -C $MAIN -o <report> $(printf -- '-c <config> %.0s' 1 2 3 4 5 6 7)-- -" "$(pages_shape)" \
    "codex exec --json in the main checkout with the seven -c of the review browser, as with --pages"
ORIGIN="$(cat "$FAKE/origin" 2>/dev/null)" || ORIGIN=""
RUN="$(run_dir)"
check "the local copy is served on 127.0.0.1 only: $ORIGIN" \
    eval '[[ "$ORIGIN" =~ ^http://127\.0\.0\.1:[0-9]+$ ]] && [ "$(cat "$FAKE/listen")" = "/proc/net/tcp 0100007F" ]'
same "python3 -I -u $KIT_ROOT/lib/review-doc-server.py $RUN/folder fonts.googleapis.com:443 fonts.gstatic.com:443 cdnjs.cloudflare.com:443 cdn.jsdelivr.net:443 unpkg.com:443 cdn.tailwindcss.com:443 code.jquery.com:443" \
    "$(paste -sd ' ' "$FAKE/server-cmdline")" "the local server serves the copy of the folder in the temporary directory, not the folder, and tunnels only to the font and CDN hosts"
mapfile -t BARGS < <(conf args | jq -r '.[]')
same "--headless --isolated --allowed-origins $ORIGIN;https://fonts.googleapis.com;https://fonts.gstatic.com;https://cdnjs.cloudflare.com;https://cdn.jsdelivr.net;https://unpkg.com;https://cdn.tailwindcss.com;https://code.jquery.com --proxy-server $ORIGIN --proxy-bypass <-loopback> --config $RUN/browser/config.json --output-dir $RUN/browser/output" \
    "${BARGS[*]:2}" "the browser of --pages: headless, isolated, the local copy and the font and CDN hosts only, every request through the local server"
check "its env: the marker of the run and TMPDIR in the temporary directory; the tools without browser_evaluate" \
    eval '[[ "$(conf env)" =~ ^\{AGENT_QUEUE_REVIEW_BROWSER=\"[0-9a-f]{32}\",TMPDIR=\"$RUN/b\"\}$ ]] && [ "$(conf default_tools_approval_mode)" = "\"approve\"" ] && not grep -qx browser_evaluate <<<"$(conf enabled_tools | jq -r ".[]")"'
check "the screens are served as they are in the folder: $(paste -sd ',' "$FAKE/fetched")" \
    eval 'served 200 maket/index.html && cmp -s "$FAKE/served/maket/index.html" "$FOLDER/maket/index.html" && served 200 maket/orders/list.html && served 200 "$ERROR_SCREEN" && cmp -s "$FAKE/served/$ERROR_SCREEN" "$FOLDER/maket/Ошибка оплаты.html"'
prompt
for want in "The mock-up maket/ of the folder, 3 screens (maket/index.html first, then by their paths); view each at the width 1440 and at the phone width 390:" \
    "1. maket/index.html — $ORIGIN/maket/index.html" "2. maket/orders/list.html — $ORIGIN/maket/orders/list.html" \
    "3. maket/Ошибка оплаты.html — $ORIGIN/$ERROR_SCREEN" \
    "the browser of the MCP server agent_queue_browser" "the local copy of the folder at $ORIGIN/" \
    "browser: not the owner's Chrome, not claude.ai, not computer use" "open it with browser_navigate at its URL" \
    "click through its states and transitions" "view it at the width 1440 and at the phone width 390 (browser_resize)" \
    "could not open or view is a finding of severity high" "never approve a screen you have not viewed" \
    "The copy of the folder is in $RUN/folder" "a screen, state or transition no" "acceptance criteria that no test could check" \
    "contradictions with the owner's request and decisions" "$(cat "$T/in/request.md")" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE tz.md =====\n%s\n===== END THE FOLDER'"'"'S FILE tz.md =====' "$(cat "$FOLDER/tz.md")")" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE notes/screens.md =====\n%s\n===== END' "$(cat "$FOLDER/notes/screens.md")")" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE maket/README.md =====\n%s\n===== END THE FOLDER'"'"'S FILE maket/README.md =====' "$(cat "$FOLDER/maket/README.md")")" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE maket/states.md =====\n%s\n===== END THE FOLDER'"'"'S FILE maket/states.md =====' "$(cat "$FOLDER/maket/states.md")")" \
    "The .md files of the folder, those under maket/ too, are below" \
    "$(printf '===== BEGIN THE DOCUMENT (plan.json) =====\n%s\n===== END' "$(cat "$T/in/plan.json")")" \
    "No images of diagrams are attached." "$(printf 'VERDICT: approve\n')"; do
    check "the prompt says «${want//$'\n'/ | }»" contains "$PROMPT_TEXT" "$want"
done
same "decisions.md maket/README.md maket/states.md notes/screens.md plan.md tz.md" \
    "$(sed -n "s/^===== BEGIN THE FOLDER'S FILE \(.*\) =====$/\1/p" <<<"$PROMPT_TEXT" | paste -sd ' ' -)" \
    "every .md file of the folder, the whole tree, maket/ too, in the order of their paths"
check "no canvas or page artifact words, no CHANGED or previous report; the stylesheet under maket/ is no document" \
    eval 'not contains "$PROMPT_TEXT" "canvas.json" && not contains "$PROMPT_TEXT" "A page artifact" && not contains "$PROMPT_TEXT" "CHANGED" && not contains "$PROMPT_TEXT" "THE PREVIOUS REPORT" && not contains "$PROMPT_TEXT" "margin: 0" && not contains "$PROMPT_TEXT" "FILE maket/style.css"'
check "both checkouts are clean while codex runs: nothing is written into the folder's worktree" clean_during
check "the folder is unchanged" eval '[ "$(fingerprint "$FOLDER")" = "$FOLDER_PRINT" ]'
check "after success: the browser and the local server stopped, the port closed, nothing left" stopped

echo "# --dir: a next round from the main checkout, the folder by its absolute path"
cd "$P"
git -C "$T/wt" diff HEAD~1 HEAD -- docs/mvp/tz.md docs/mvp/maket/index.html >"$T/in/folder.diff"
mode browse-changes
fresh
run_aq review-doc --dir "$FOLDER" --request "$T/in/request.md" --changed "$T/in/folder.diff" --previous "$T/in/previous.md" \
    --answers "$T/in/answers.md" --timeout 30
check "exit 4, the report on stdout (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 4 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "1. high: экран оплаты обрезан на 390.\n\nVERDICT: changes")" ]'
check "--timeout 30 is the time limit" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 30 codex exec "
prompt
for want in "CHANGED FILES, SECTIONS AND SCREENS" "Review only the changed files, sections and screens" \
    "every changed screen in the browser" "$(cat "$T/in/folder.diff")" "$(cat "$T/in/previous.md")" \
    "$(cat "$T/in/answers.md")" "Check every previous finding" "BEGIN THE FOLDER'S FILE plan.md"; do
    check "the prompt has «${want//$'\n'/ | }»" contains "$PROMPT_TEXT" "$want"
done
check "no extra document: no THE DOCUMENT section and no word on images" \
    eval 'not contains "$PROMPT_TEXT" "BEGIN THE DOCUMENT" && not contains "$PROMPT_TEXT" "No images"'
check "the folder's worktree and the main checkout stay clean, the folder unchanged" \
    eval 'clean_during && [ "$(fingerprint "$FOLDER")" = "$FOLDER_PRINT" ]'
check "after exit 4: the browser and the local server stopped, the port closed, nothing left" stopped

echo "# --dir: a folder of the main checkout, through a symbolic link to it, from the worktree"
mkdir -p "$P/docs"
cp -R "$FOLDER" "$P/docs/mvp"
git -C "$P" add docs
git -C "$P" commit -q -m "docs/mvp"
ln -s "$P/docs/mvp" "$T/elsewhere/mvp-alias"
cd "$T/wt"
mode browse
fresh
run_aq review-doc --request ../in/request.md --dir "$T/elsewhere/mvp-alias"
check "exit 0, both checkouts clean while codex runs, all stopped (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && clean_during && served 200 maket/index.html && stopped'

echo "# --dir: no approve without viewing"
for case in "no-browser|made no call of the review browser agent_queue_browser: the browser did not start" \
    "elsewhere|opened the local copy (3 calls, none a completed browser_navigate to http://127.0.0.1:"; do
    mode "${case%%|*}"
    fresh
    run_aq review-doc --request ../in/request.md --dir docs/mvp --output "$T/elsewhere/unseen-folder.md"
    check "${case%%|*}: exit 1, the reason on stderr, though the report says approve; nothing on stdout or in --output (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/unseen-folder.md" ] && contains "$ERR" "${case#*|}" && contains "$ERR" "VERDICT: approve" && tmp_clean'
done
check "elsewhere: the browser and the local server stopped, the port closed" stopped

echo "# --dir: a wrong folder, codex not run"
mode browse
# folder <name> <file>...: a folder under $T/in with the files named (the parent directories made), each with a line.
folder() {
    local dir="$T/in/$1" file
    shift
    for file in "$@"; do
        mkdir -p "$(dirname "$dir/$file")"
        printf 'line of %s\n' "$file" >"$dir/$file"
    done
}
folder no-maket tz.md
folder no-screen tz.md maket/notes.txt maket/index.htm
folder no-doc maket/index.html maket/notes.txt notes/readme.txt
folder empty-doc tz.md maket/index.html
: >"$T/in/empty-doc/tz.md"
folder binary-doc maket/index.html
printf 'a\0b\n' >"$T/in/binary-doc/tz.md"
folder empty-maket-doc tz.md maket/index.html maket/states.md
: >"$T/in/empty-maket-doc/maket/states.md"
folder binary-maket-doc tz.md maket/index.html maket/states.md
printf 'a\0b\n' >"$T/in/binary-maket-doc/maket/states.md"
folder linked-file tz.md maket/index.html
ln -s "$T/in/request.md" "$T/in/linked-file/maket/logo.png"
folder linked-maket tz.md
ln -s "$FOLDER/maket" "$T/in/linked-maket/maket"
folder locked-doc tz.md maket/index.html
chmod 000 "$T/in/locked-doc/tz.md"
refused "the --dir folder ../in/none does not exist" --request ../in/request.md --dir ../in/none
refused "--dir ../in/plan.md is not a directory" --request ../in/request.md --dir ../in/plan.md
refused "has no maket/: the mock-up is part of the review, and a folder whose mock-up nobody viewed is never approved" \
    --request ../in/request.md --dir ../in/no-maket
refused "has no screen: no .html file under maket/" --request ../in/request.md --dir ../in/no-screen
refused "has no document: no .md file in it" --request ../in/request.md --dir ../in/no-doc
refused "has no maket/" --request ../in/request.md --dir docs/mvp/maket
refused "the document ../in/empty-doc/tz.md of --dir is empty" --request ../in/request.md --dir ../in/empty-doc
refused "the document ../in/binary-doc/tz.md of --dir is not a text file" --request ../in/request.md --dir ../in/binary-doc
refused "the document ../in/empty-maket-doc/maket/states.md of --dir is empty" --request ../in/request.md --dir ../in/empty-maket-doc
refused "the document ../in/binary-maket-doc/maket/states.md of --dir is not a text file" \
    --request ../in/request.md --dir ../in/binary-maket-doc
refused "has maket/logo.png, which is neither a file nor a directory (a symbolic link?)" --request ../in/request.md --dir ../in/linked-file
refused "has maket, which is neither a file nor a directory (a symbolic link?)" --request ../in/request.md --dir ../in/linked-maket
[ "$(id -u)" = 0 ] || refused "has tz.md, which cannot be read" --request ../in/request.md --dir ../in/locked-doc
chmod 644 "$T/in/locked-doc/tz.md"
refused "--dir is given twice" --request ../in/request.md --dir docs/mvp --dir docs/mvp
refused "--pages and --dir do not go together" --request ../in/request.md --dir docs/mvp --pages ../in/page
refused "--dir needs a value" --request ../in/request.md --dir
check "the folder is unchanged" eval '[ "$(fingerprint "$FOLDER")" = "$FOLDER_PRINT" ]'

echo "# --dir: a folder whose only .md file is under maket/ is reviewed, that file the document"
folder maket-doc-only maket/index.html maket/states.md maket/style.css
fresh
run_aq review-doc --request ../in/request.md --dir ../in/maket-doc-only
check "exit 0 (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" eval '[ "$CODE" = 0 ] && [ -z "$ERR" ]'
prompt
same "maket/states.md" "$(sed -n "s/^===== BEGIN THE FOLDER'S FILE \(.*\) =====$/\1/p" <<<"$PROMPT_TEXT" | paste -sd ' ' -)" \
    "maket/states.md is the document, maket/style.css is none"
check "the prompt holds maket/states.md whole" contains "$PROMPT_TEXT" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE maket/states.md =====\nline of maket/states.md\n===== END THE FOLDER'"'"'S FILE maket/states.md =====')"
check "after success: the browser and the local server stopped, the port closed, nothing left" stopped

echo "# --dir: a folder that changes while it is copied, a TMPDIR too long; npx, python3 and jq needed"
# shellcheck disable=SC2034 # read by the check below (eval)
before="$(calls)"
PATH="$T/racing-cp:$PATH" run_aq review-doc --request ../in/request.md --dir docs/mvp
check "a link put into the copy: exit 1, «changed while it was copied: late-link», codex not run, nothing left (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "--dir docs/mvp changed while it was copied: late-link is neither a file nor a directory" && [ "$(calls)" = "$before" ] && tmp_clean'
run_tmpdir "$LONG" review-doc --request ../in/request.md --dir docs/mvp
check "TMPDIR of ${#LONG} characters with --dir: exit 1, «too long», codex not run, nothing written (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "is too long for the review browser" && [ "$(calls)" = "$before" ] && [ -z "$(ls -A "$LONG")" ]'
for tool in npx python3 jq; do
    PATH="$T/path-no-$tool" run_aq review-doc --request ../in/request.md --dir docs/mvp
    check "no $tool in PATH, --dir: exit 1, «missing tools: $tool», codex not run (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "missing tools: $tool" && [ "$(calls)" = "$before" ] && tmp_clean'
done
PATH="$T/path-no-npx" run_aq review-doc docs/mvp/tz.md --timeout 30 --dir docs/mvp --request ../in/request.md
check "--dir after a document and other options, no npx: exit 1, «missing tools: npx» (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "missing tools: npx" && [ "$(calls)" = "$before" ]'
check "the folder is unchanged" eval '[ "$(fingerprint "$FOLDER")" = "$FOLDER_PRINT" ]'

# --- --dir: a Design canvas in maket/, the approved canvas the start skill copies there -------------------------------
# An invented MVP folder, committed in the worktree, whose maket/ is the canvas exported above, whole: its boards in
# order, a board without its file, a screen the index does not list, a component of a design system, notes, a stale
# support.js of its own, the runtime and the reference of the type — and in it an empty .md of the type, which would be
# refused as a document. A note of the project under maket/project/ is a document.
CANVAS_FOLDER="$T/wt/docs/canvas-mvp"
mkdir -p "$CANVAS_FOLDER"
printf '# ТЗ MVP: Запись в кофейню\n\n## Экраны\n\n### Главный\n\n- Состояния: с данными, пусто.\n' >"$CANVAS_FOLDER/tz.md"
printf '# Решения по MVP\n\n> Дизайн: утверждаю.\n' >"$CANVAS_FOLDER/decisions.md"
cp -R "$CANVAS" "$CANVAS_FOLDER/maket"
printf '# Заметки холста\n\nДоски по порядку.\n' >"$CANVAS_FOLDER/maket/project/notes.md"
: >"$CANVAS_FOLDER/maket/artifact-type/reference/empty.md"
git -C "$T/wt" add docs
git -C "$T/wt" commit -q -m "docs/canvas-mvp"
# shellcheck disable=SC2034 # read by the checks below (eval)
CANVAS_FOLDER_PRINT="$(fingerprint "$CANVAS_FOLDER")"

echo "# --dir: a Design canvas in maket/ — the screens of canvas.json, the runtime as support.js, the type's files no document"
cd "$T/wt"
mode browse
fresh
run_aq review-doc --request ../in/request.md --dir docs/canvas-mvp ../in/plan.json
check "exit 0, the report on stdout, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "Экраны просмотрены.\n\nVERDICT: approve")" ]'
same "exec --json -s read-only --ephemeral -C $MAIN -o <report> $(printf -- '-c <config> %.0s' 1 2 3 4 5 6 7)-- -" "$(pages_shape)" \
    "codex exec --json in the main checkout with the seven -c of the review browser, as with an HTML mock-up"
ORIGIN="$(cat "$FAKE/origin" 2>/dev/null)" || ORIGIN=""
RUN="$(run_dir)"
same "python3 -I -u $KIT_ROOT/lib/review-doc-server.py $RUN/folder fonts.googleapis.com:443 fonts.gstatic.com:443 cdnjs.cloudflare.com:443 cdn.jsdelivr.net:443 unpkg.com:443 cdn.tailwindcss.com:443 code.jquery.com:443" \
    "$(paste -sd ' ' "$FAKE/server-cmdline")" "the local server serves the copy of the folder, as with an HTML mock-up"
check "the screens are served from maket/project/ of the copy as exported: $(paste -sd ',' "$FAKE/fetched")" \
    eval 'served 200 maket/project/Main.dc.html && cmp -s "$FAKE/served/maket/project/Main.dc.html" "$CANVAS/project/Main.dc.html" && served 200 maket/project/flows/Pay.dc.html && served 200 maket/project/Extra.dc.html'
check "a board without its file answers 404" served 404 maket/project/Gone.dc.html
check "support.js next to the screens is the runtime (maket/project/ and maket/project/flows/), the stale one replaced" \
    eval 'served 200 maket/project/support.js && cmp -s "$FAKE/served/maket/project/support.js" "$CANVAS/artifact-type/dc-runtime.js" && served 200 maket/project/flows/support.js && cmp -s "$FAKE/served/maket/project/flows/support.js" "$CANVAS/artifact-type/dc-runtime.js"'
prompt
for want in "The mock-up maket/ of the folder: a Design canvas «Запись в кофейню», 4 screens in the order of maket/project/canvas.json (back to front):" \
    "1. flows/Pay.dc.html — «Оплата», 1440×900, page «Оплата», expand: fill (a page: 1440 wide, as tall as it grows), interactive — $ORIGIN/maket/project/flows/Pay.dc.html" \
    "2. Main.dc.html — «Главный», 390×844, page «Поток» — $ORIGIN/maket/project/Main.dc.html" \
    "3. Gone.dc.html — «Удалённый», 390×844, page «Поток» — no such file in the copy: $ORIGIN/maket/project/Gone.dc.html answers 404" \
    "4. Extra.dc.html — not in maket/project/canvas.json" \
    "$(printf 'The notes of the canvas:\n- title, page «Поток»: Запись\n- sticky, page «Оплата»: Оплата картой\n  или наличными\n===== END THE SCREENS =====')" \
    "The mock-up maket/ is a Design canvas: maket/project/canvas.json is the canvas" \
    "support.js next to them is the Design type's runtime" "maket/artifact-type/dc-runtime.js under the name the screens load" \
    "maket/artifact-type/ holds the Design type's own" "relative to the canvas root, maket/project/: open it under" \
    "/maket/project/ of the local copy" "The folder's mock-up had its own maket/project/support.js, which the runtime replaced" \
    "/_blob/" "view it at its size (browser_resize), and every page — a screen with expand: fill" \
    "those under maket/ too but the Design type's own under maket/artifact-type/" "The copy of the folder is in $RUN/folder" \
    "$(printf '===== BEGIN THE DOCUMENT (plan.json) =====\n%s\n===== END' "$(cat "$T/in/plan.json")")"; do
    check "the prompt says «${want//$'\n'/ | }»" contains "$PROMPT_TEXT" "$want"
done
same "decisions.md maket/project/notes.md tz.md" \
    "$(sed -n "s/^===== BEGIN THE FOLDER'S FILE \(.*\) =====$/\1/p" <<<"$PROMPT_TEXT" | paste -sd ' ' -)" \
    "the documents: the .md files of the folder and of maket/project/, none of the Design type's maket/artifact-type/"
check "the screens come in the order of canvas.json, then the files it does not order; no component of ds/, no reference of the type" \
    eval '[ "$(sed -n "/BEGIN THE SCREENS/,/END THE SCREENS/p" <<<"$PROMPT_TEXT" | grep -oE "^[0-9]+\. [^ ]+" | paste -sd " " -)" = "1. flows/Pay.dc.html 2. Main.dc.html 3. Gone.dc.html 4. Extra.dc.html" ] && not contains "$PROMPT_TEXT" "Button.dc.html" && not contains "$PROMPT_TEXT" "# Format"'
check "no words of the HTML mock-up: no maket/index.html, no fixed widths for each screen" \
    eval 'not contains "$PROMPT_TEXT" "maket/index.html first" && not contains "$PROMPT_TEXT" "view it at the width 1440 and at the phone width 390"'
check "both checkouts are clean while codex runs: nothing is written into the folder's worktree" clean_during
check "the folder is unchanged" eval '[ "$(fingerprint "$CANVAS_FOLDER")" = "$CANVAS_FOLDER_PRINT" ]'
check "after success: the browser and the local server stopped, the port closed, nothing left" stopped

echo "# --dir: a Design canvas in maket/, a next round with --changed, codex not viewing it"
mode browse-changes
fresh
printf -- '--- a/maket/project/Main.dc.html\n+++ b/maket/project/Main.dc.html\n@@ -1 +1 @@\n-Главный\n+Главный экран\n' >"$T/in/canvas.diff"
run_aq review-doc --request ../in/request.md --dir docs/canvas-mvp --changed ../in/canvas.diff --previous ../in/previous.md \
    --answers ../in/answers.md
check "exit 4, the report on stdout (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 4 ] && [ -z "$ERR" ] && contains "$OUT" "VERDICT: changes"'
prompt
for want in "CHANGED FILES, SECTIONS AND SCREENS" "Review only the changed files, sections and screens" \
    "$(cat "$T/in/canvas.diff")" "Check every previous finding" "The mock-up maket/ of the folder: a Design canvas"; do
    check "the prompt has «${want//$'\n'/ | }»" contains "$PROMPT_TEXT" "$want"
done
check "after exit 4: the browser and the local server stopped, the port closed, nothing left" stopped
for case in "no-browser|made no call of the review browser agent_queue_browser: the browser did not start" \
    "elsewhere|opened the local copy (3 calls, none a completed browser_navigate to http://127.0.0.1:"; do
    mode "${case%%|*}"
    fresh
    run_aq review-doc --request ../in/request.md --dir docs/canvas-mvp --output "$T/elsewhere/unseen-canvas.md"
    check "${case%%|*}: a canvas not viewed: exit 1, though the report says approve; nothing on stdout or in --output (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/unseen-canvas.md" ] && contains "$ERR" "${case#*|}" && tmp_clean'
done

echo "# --dir: a wrong canvas in maket/, codex not run"
mode browse
# canvas_folder <name>: a folder under $T/in with tz.md and a copy of the canvas in maket/, to be broken by the caller.
canvas_folder() {
    mkdir -p "$T/in/$1"
    printf '# ТЗ\n' >"$T/in/$1/tz.md"
    cp -R "$CANVAS" "$T/in/$1/maket"
}
canvas_folder canvas-no-runtime
rm "$T/in/canvas-no-runtime/maket/artifact-type/dc-runtime.js"
canvas_folder canvas-bad-index
printf '{"title": "Запись", "screens": []}\n' >"$T/in/canvas-bad-index/maket/project/canvas.json"
canvas_folder canvas-blank
rm -r "$T/in/canvas-blank/maket/project"
mkdir -p "$T/in/canvas-blank/maket/project/ds"
cp "$CANVAS/project/ds/brand/Button.dc.html" "$T/in/canvas-blank/maket/project/ds/"
printf '{"boards": {}, "order": []}\n' >"$T/in/canvas-blank/maket/project/canvas.json"
canvas_folder canvas-no-doc
rm "$T/in/canvas-no-doc/tz.md"
canvas_folder canvas-and-pages
printf '<!doctype html><title>Старый экран</title>\n' >"$T/in/canvas-and-pages/maket/index.html"
rm "$T/in/canvas-and-pages/maket/artifact-type/dc-runtime.js"
refused "the mock-up ../in/canvas-no-runtime/maket is a Design canvas (project/canvas.json) without artifact-type/dc-runtime.js, the runtime its screens load" \
    --request ../in/request.md --dir ../in/canvas-no-runtime
refused "project/canvas.json of the mock-up ../in/canvas-bad-index/maket is not a canvas index (a JSON object with boards)" \
    --request ../in/request.md --dir ../in/canvas-bad-index
refused "--dir ../in/canvas-blank has no screen: no board in maket/project/canvas.json and no .dc.html file under maket/project/" \
    --request ../in/request.md --dir ../in/canvas-blank
refused "--dir ../in/canvas-no-doc has no document: no .md file in it but the Design type's own under maket/artifact-type/" \
    --request ../in/request.md --dir ../in/canvas-no-doc
refused "the mock-up ../in/canvas-and-pages/maket is a Design canvas (project/canvas.json) without artifact-type/dc-runtime.js" \
    --request ../in/request.md --dir ../in/canvas-and-pages
check "the canvas folder is unchanged" eval '[ "$(fingerprint "$CANVAS_FOLDER")" = "$CANVAS_FOLDER_PRINT" ]'

echo "# nothing left in the repository"
for tree in "$P" "$T/wt"; do
    left="$(git -C "$tree" status --porcelain --untracked-files=all --ignored)"
    check "${tree#"$T"/}: clean${left:+: $(head -n 1 <<<"$left")}" [ -z "$left" ]
done
check "the temporary directory is empty" tmp_clean

finish
