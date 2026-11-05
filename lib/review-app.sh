#!/usr/bin/env bash
# agent-queue review-app: the Codex acceptance of an MVP in a browser — the step «приёмка <n>» of the driver of the
# autopilot (docs/autopilot.md, «Приёмка»). Codex uses the app on a stand of this run, as its users would, against the
# acceptance criteria of the MVP issue, the specification docs/mvp/tz.md and the approved mock-up docs/mvp/maket/ of the
# checkout. Run through bin/agent-queue, which checks the tools (git, codex, timeout, npx, python3, jq), reads the
# project's config and passes it in AQ_RESOLVED, and the main checkout in AQ_MAIN.
#
#   agent-queue review-app --request <file> [--output <file>] [--timeout <seconds>] [--wait <seconds>] <checkout>
#
#   <checkout>            the checkout of the app at the revision under acceptance — the driver's worktree at
#                         origin/<base> (`agent-queue autopilot worktree <E>`): the stand starts there, Codex reads it
#                         (-C, read-only), and its docs/mvp/ gives the mock-up maket/ (only readable files and
#                         directories) and the specification tz.md (a non-empty text file). maket/ is the approved
#                         Design canvas the start skill copies there — maket/project/canvas.json with a screen at
#                         least, its .dc.html screens, maket/artifact-type/dc-runtime.js — or, for an MVP started
#                         before the canvas, an HTML mock-up: at least one .html file
#   --request <file>      required: the acceptance criteria of the MVP issue and its list «Только владелец»
#                         (`agent-queue autopilot acceptance <E>` prints them as `request`)
#   --output <file>       the report is also written to <file>, which must lie outside every checkout of the clone
#   --timeout <seconds>   the time limit of the Codex run, 1800 by default (0: none); the whole command lasts longer
#                         than a tool call of Claude Code may, so the driver runs it in the background
#   --wait <seconds>      how long the stand may take to answer at its address after its command started, 300 by default
#
# The stand is `autopilot.app` of the project's config: `up` starts it in <checkout> (it may return at once, as `make up`
# or `docker compose up -d` do, or keep running in the foreground, as a dev server does), `url` is where it answers
# (http://127.0.0.1:<port> or http://localhost:<port>, a path may follow), `down` stops it, in <checkout> too. Before
# `up` nothing may answer at the address — another app there would be accepted in its place: exit 1, nothing started.
# `up` and every process it starts carry AGENT_QUEUE_REVIEW_STAND=<a random hex token of the run> in their environment.
# The command waits until the address answers (any HTTP status), at most --wait seconds. `up` ending with a non-zero
# status is exit 1 whenever it ends before the stand is stopped — before the address answers, once it does, or while
# Codex runs (a stand whose command failed is not the app the project starts); an `up` that returned 0 or still runs
# in the foreground passes, and the stop ends the latter.
#
# The mock-up maket/ and tz.md are copied to a temporary directory and the copy is served by `python3 -I
# lib/review-doc-server.py --forward <host>:<port>` on 127.0.0.1, which is the browser's proxy as for `review-doc
# --pages`: it lets through the local copy, a CONNECT to the font and CDN hosts of ORIGINS on 443 and — --forward — the
# stand, by the names 127.0.0.1 and localhost on its port; anything else gets 403. A canvas is served as `review-doc
# --dir` serves one: in the copy maket/project/ and every directory of it with a .dc.html screen get
# maket/artifact-type/dc-runtime.js as support.js. Codex runs as `codex exec --json -s read-only --ephemeral -C
# <checkout> -o <report> -c mcp_servers.agent_queue_browser.… -- -` with the browser of lib/review-browser.sh (the
# allowed origins: the copy, the stand under both names, ORIGINS). The prompt (stdin) lists the screens of the mock-up
# with their URLs — a canvas: those of maket/project/canvas.json in its order, with its notes, and what the canvas and
# its runtime are; an HTML mock-up: maket/index.html first, then the other .html files by their paths — and asks
# Codex to go through every criterion of the request and of the specification in the app on the stand at 1440 and at
# 390, to compare its screens with the mock-up, to report each criterion as passed or failed — a failure with its
# severity, where, how to reproduce it, what is expected and a fix, and the failures at the end as tasks — and to end
# with exactly «VERDICT: approve» or «VERDICT: changes». A run whose events hold no completed browser_navigate of the
# review browser to the stand is exit 1, whatever its verdict: the app was not used.
#
# After Codex the stand is stopped — `down` (at most 300 s), then every process with the mark of the stand — and the
# address must stop answering within 10 seconds; otherwise exit 1, the report not used. Exit 0: VERDICT: approve, 4:
# VERDICT: changes — the report on stdout (and in --output). 1: an error, the reason on stderr and nothing on stdout — a
# usage error, no autopilot.app in the config, an input missing, unreadable or empty, the checkout without docs/mvp/
# tz.md or a screen in docs/mvp/maket/ (or with a symbolic link or an unreadable entry in maket/, or a canvas there
# without maket/artifact-type/dc-runtime.js or with a canvas.json that is not a JSON object with boards), --output or
# TMPDIR inside a checkout of the clone, TMPDIR longer than 46 characters (the browser keeps a socket in it), something
# answering at the address before `up`, `up` failing before the stand is stopped (also after the address answered) or
# the stand not answering within --wait, the local server not answering, codex failing, stopped at the time limit or
# interrupted, no completed browser_navigate to the stand, no report or a report whose last non-blank line is no
# verdict line, the stand not stopped.
# -h or --help never reaches this script: bin/agent-queue prints the help (lib/help.sh) and runs nothing.
#
# Changes nothing but the --output file and what the stand itself does: the prompt, the copy, the report and the logs
# live in a temporary directory made in TMPDIR (/tmp when unset). At the end — also when the command fails or is
# stopped; a signal stops codex and the stand's command first — the stand is stopped (`down`, then its marked
# processes), the local server and every process of the browser are stopped and the directory is removed.
set -euo pipefail
shopt -s inherit_errexit

die() {
    printf '[agent-queue] ERROR: %s\n' "$*" >&2
    exit 1
}
[ -n "${AQ_MAIN:-}" ] && [ -n "${AQ_RESOLVED:-}" ] || die "Run through agent-queue review-app: it reads the project's config."

LIB="$(readlink -f -- "${BASH_SOURCE[0]}")" || die "cannot resolve ${BASH_SOURCE[0]}."
LIB="${LIB%/*}"
[ -f "$LIB/review-browser.sh" ] && [ -r "$LIB/review-browser.sh" ] \
    || die "$LIB/review-browser.sh is missing or unreadable: the kit copy is incomplete."
# shellcheck source=lib/review-browser.sh
. "$LIB/review-browser.sh" || die "cannot read $LIB/review-browser.sh."

USAGE="usage: agent-queue review-app --request <file> [--output <file>] [--timeout <seconds>] [--wait <seconds>] <checkout>"
declare -A OPT=()
CHECKOUT=""
options=yes
while [ "$#" -gt 0 ]; do
    if [ "$options" = yes ]; then
        case "$1" in
            --)
                options=no
                shift
                continue
                ;;
            --request | --output | --timeout | --wait)
                [ "$#" -ge 2 ] && [ -n "$2" ] || die "$1 needs a value. $USAGE"
                [ -z "${OPT[$1]+set}" ] || die "$1 is given twice."
                OPT[$1]="$2"
                shift 2
                continue
                ;;
            -?*) die "unknown option $1. $USAGE" ;;
        esac
    fi
    [ -n "$1" ] || die "an empty path. $USAGE"
    [ -z "$CHECKOUT" ] || die "one checkout expected, got «$CHECKOUT» and «$1». $USAGE"
    CHECKOUT="$1"
    shift
done
REQUEST="${OPT[--request]:-}"
OUTPUT="${OPT[--output]:-}"
LIMIT="${OPT[--timeout]:-1800}"
WAIT="${OPT[--wait]:-300}"
[ -n "$CHECKOUT" ] || die "no checkout. $USAGE"
[ -n "$REQUEST" ] || die "--request <file> with the acceptance criteria of the MVP issue is required. $USAGE"
[[ "$LIMIT" =~ ^[0-9]{1,6}$ ]] || die "--timeout: a number of seconds expected, got «$LIMIT»."
LIMIT=$((10#$LIMIT))
[[ "$WAIT" =~ ^[0-9]{1,5}$ ]] && [ "$((10#$WAIT))" -ge 1 ] || die "--wait: a number of seconds above 0 expected, got «$WAIT»."
WAIT=$((10#$WAIT))

# The stand: autopilot.app of the config (lib/config.sh checks its form; <main> is replaced in the commands).
APP="$(jq -c '.autopilot.app // empty' <<<"$AQ_RESOLVED")" || die "cannot read autopilot.app of the config."
[ -n "$APP" ] || die "the project's config has no autopilot.app — how to start the stand of the acceptance, its address and how to stop it: the owner adds it to .agent-queue/config.json (README of agent-queue-kit, «Настройки проекта»)."
UP="$(jq -j .up <<<"$APP")" || die "cannot read autopilot.app.up."
DOWN="$(jq -j .down <<<"$APP")" || die "cannot read autopilot.app.down."
URL="$(jq -r .url <<<"$APP")" || die "cannot read autopilot.app.url."
[[ "$URL" =~ ^http://(127\.0\.0\.1|localhost):([0-9]{1,5})(/[^[:space:]]*)?$ ]] \
    || die "autopilot.app.url «$URL» is not http://127.0.0.1:<port> or http://localhost:<port>."
HOST="${BASH_REMATCH[1]}"
PORT="$((10#${BASH_REMATCH[2]}))"
STAND_PATH="${BASH_REMATCH[3]:-/}"
STANDS=("http://127.0.0.1:$PORT" "http://localhost:$PORT")

check_text "the request file" "$REQUEST"
[ -e "$CHECKOUT" ] || die "the checkout $CHECKOUT does not exist."
[ -d "$CHECKOUT" ] || die "$CHECKOUT is not a directory: pass the checkout of the app (agent-queue autopilot worktree <E>)."
REAL_CHECKOUT="$(realpath -e -- "$CHECKOUT")" || die "cannot resolve the checkout $CHECKOUT."
DOCS="$REAL_CHECKOUT/docs/mvp"
check_text "the specification" "$DOCS/tz.md"
[ -d "$DOCS/maket" ] || die "$CHECKOUT has no docs/mvp/maket/: the approved mock-up is part of the acceptance."
[ -r "$DOCS/maket" ] && [ -x "$DOCS/maket" ] || die "$CHECKOUT/docs/mvp/maket cannot be read."
odd="$(find "$DOCS/maket" -mindepth 0 ! -type f ! -type d -print -quit 2>/dev/null)" || die "$CHECKOUT/docs/mvp/maket cannot be read."
[ -z "$odd" ] || die "$CHECKOUT/docs/mvp/maket has ${odd#"$DOCS"/}, which is neither a file nor a directory (a symbolic link?)."
unreadable="$(find "$DOCS/maket" \( ! -readable -o -type d ! -executable \) -print -quit 2>/dev/null)" \
    || die "$CHECKOUT/docs/mvp/maket cannot be read."
[ -z "$unreadable" ] || die "$CHECKOUT/docs/mvp/maket has ${unreadable#"$DOCS"/}, which cannot be read."
# MAKET: canvas (maket/project/canvas.json, the approved Design canvas) or pages (the HTML mock-up of an MVP started
# before the canvas).
if [ -f "$DOCS/maket/project/canvas.json" ]; then
    MAKET=canvas
    canvas_check "$DOCS/maket" "the mock-up $CHECKOUT/docs/mvp/maket" "the approved canvas goes into docs/mvp/maket/ whole"
    canvas_screens "$DOCS/maket" "" maket/project/canvas.json >/dev/null \
        || die "$CHECKOUT has no screen in docs/mvp/maket/ (no board in maket/project/canvas.json and no .dc.html file under maket/project/): the approved mock-up is part of the acceptance."
else
    MAKET=pages
    screen="$(cd "$DOCS/maket" && find . -type f -name '*.html' -print -quit)" || die "$CHECKOUT/docs/mvp/maket cannot be read."
    [ -n "$screen" ] || die "$CHECKOUT has no screen in docs/mvp/maket/ (no .html file): the approved mock-up is part of the acceptance."
fi

# Nothing of this run lands in a checkout of the clone: neither --output nor the temporary directory.
review_checkouts "$AQ_MAIN"
if [ -n "$OUTPUT" ]; then
    [ ! -d "$OUTPUT" ] || die "--output $OUTPUT is a directory."
    [ -d "$(dirname -- "$OUTPUT")" ] || die "--output: the directory of $OUTPUT does not exist."
    real_output="$(realpath -m -- "$OUTPUT")" || die "cannot resolve --output $OUTPUT."
    if tree="$(checkout_of "$real_output")"; then
        die "--output $OUTPUT is inside the checkout $tree: write the report to a temporary directory, not into the repository."
    fi
fi
SERVER_PY="$LIB/review-doc-server.py"
[ -f "$SERVER_PY" ] && [ -r "$SERVER_PY" ] \
    || die "$SERVER_PY, the local server of the review browser, is missing or unreadable: the kit copy is incomplete."
base="${TMPDIR:-/tmp}"
real_base="$(realpath -e -- "$base" 2>/dev/null)" || die "the temporary directory $base (TMPDIR) does not exist."
if tree="$(checkout_of "$real_base")"; then
    die "the temporary directory $base (TMPDIR) is inside the checkout $tree: set TMPDIR to a directory outside the repository."
fi
# The browser's TMPDIR is <temporary directory>/b, where Chrome keeps its socket (see lib/review-doc.sh).
[ "${#real_base}" -le 46 ] \
    || die "the temporary directory $real_base (TMPDIR) is too long for the review browser, which keeps a socket in it (46 characters at most): set TMPDIR to a shorter directory, such as /tmp."
if answers "$PORT" "$HOST" "$STAND_PATH"; then
    die "something answers at $URL already, before the stand of this run started: stop it (autopilot.app.down) or give the stand another port — the acceptance would use another app. Nothing was started."
fi

TMP="$(mktemp -d -p "$real_base")" || die "cannot create a temporary directory in $real_base."
SERVER=""
MARK=""
STAND_MARK=""
UP_PID=""
STAND=no
# stop_stand: `down` in the checkout (at most 300 s), then every process of the stand (its mark); status 1 when `down`
# failed. Run once.
# shellcheck disable=SC2329 # run by cleanup and after codex
stop_stand() {
    local status=0
    [ "$STAND" = yes ] || return 0
    STAND=stopped
    (cd "$REAL_CHECKOUT" && exec env "$STAND_MARK" timeout --kill-after=10 300 bash -c "$DOWN") </dev/null >>"$TMP/stand.log" 2>&1 \
        || status=$?
    stop_marked "$STAND_MARK" || true
    if [ -n "$UP_PID" ]; then
        wait "$UP_PID" 2>/dev/null || true
    fi
    return "$status"
}
# shellcheck disable=SC2329 # run by the trap below
cleanup() {
    if [ "$STAND" = yes ] && ! stop_stand; then
        printf '[agent-queue] the command that stops the stand (autopilot.app.down) failed; the last lines of the stand:\n' >&2
        tail -n 5 "$TMP/stand.log" 2>/dev/null | sed 's/^/[agent-queue]   | /' >&2 || true
    fi
    if [ -n "$SERVER" ]; then
        kill "$SERVER" 2>/dev/null || true
        wait "$SERVER" 2>/dev/null || true
    fi
    [ -z "$MARK" ] || stop_marked "$MARK" || true
    rm -rf -- "$TMP"
}
trap cleanup EXIT
# A signal stops codex (timeout passes it on) and the stand's command first; the stand, the server, the browser and the
# temporary directory go after it (cleanup).
# shellcheck disable=SC2329 # run by the trap below
interrupted() {
    local pids
    trap - HUP INT TERM
    pids="$(jobs -p)"
    if [ -n "$pids" ]; then
        # shellcheck disable=SC2086 # one process id per word
        kill -TERM $pids 2>/dev/null || true
        [ -z "$STAND_MARK" ] || stop_marked "$STAND_MARK" || true
        wait 2>/dev/null || true
    fi
    die "interrupted: the Codex acceptance did not finish."
}
trap interrupted HUP INT TERM

# token: a random hex token of this run, the value of a mark.
token() {
    local t
    t="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')" || t=""
    [[ "$t" =~ ^[0-9a-f]{32}$ ]] || die "cannot make the marker of $1 (od of /dev/urandom)."
    printf '%s\n' "$t"
}

# The copy of the mock-up and the specification, outside every checkout; only it is read from here on.
COPY="$TMP/folder"
mkdir -p "$COPY" || die "cannot create $COPY."
cp -R -- "$DOCS/maket" "$COPY/maket" || die "cannot copy $CHECKOUT/docs/mvp/maket."
cp -- "$DOCS/tz.md" "$COPY/tz.md" || die "cannot copy $CHECKOUT/docs/mvp/tz.md."
odd="$(find "$COPY" -mindepth 1 ! -type f ! -type d -print -quit 2>/dev/null)" || die "cannot read the copy of docs/mvp."
[ -z "$odd" ] || die "$CHECKOUT/docs/mvp changed while it was copied: ${odd#"$COPY"/} is neither a file nor a directory (a symbolic link?)."
chmod -R u+rwX -- "$COPY" || die "cannot copy $CHECKOUT/docs/mvp."
check_text "the copy of the specification" "$COPY/tz.md"
# A canvas: its runtime next to its screens in the copy, as review-doc serves one.
if [ "$MAKET" = canvas ]; then
    [ -f "$COPY/maket/project/canvas.json" ] && [ -f "$COPY/maket/artifact-type/dc-runtime.js" ] \
        || die "$CHECKOUT/docs/mvp changed while it was copied: the copy has no maket/project/canvas.json or maket/artifact-type/dc-runtime.js."
    canvas_runtime "$COPY/maket"
fi

# The stand, started in the checkout with its mark; ready once its address answers. The subshell writes the status of
# `up` to up.status when it ends — read by up_check, never by polling the process, so that an `up` that started the
# server and then failed is caught however soon the address answered.
STAND_MARK="AGENT_QUEUE_REVIEW_STAND=$(token "the stand")"
STAND=yes
(
    up=0
    cd "$REAL_CHECKOUT" && env "$STAND_MARK" bash -c "$UP" || up=$?
    printf '%s\n' "$up" >"$TMP/up.status"
) </dev/null >"$TMP/stand.log" 2>&1 &
UP_PID=$!
# up_check: exit 1 when `up` has ended with a non-zero status, its output named; an `up` that returned 0 (make up,
# docker compose up -d) or still runs (a dev server in the foreground — stop_stand stops it) passes. Run before the
# address counts as ready, once it does, and after Codex, before the answer.
up_check() {
    local status
    [ -s "$TMP/up.status" ] || return 0
    status="$(cat -- "$TMP/up.status")" || die "cannot read the status of autopilot.app.up."
    [ "$status" != 0 ] || return 0
    printf '[agent-queue] ERROR: the command that starts the stand (autopilot.app.up) failed (exit %s) in %s.\n' "$status" "$CHECKOUT" >&2
    tail -n 20 "$TMP/stand.log" | sed 's/^/[agent-queue]   | /' >&2
    exit 1
}
ready=no
deadline=$((SECONDS + WAIT))
while [ "$SECONDS" -lt "$deadline" ]; do
    up_check
    if answers "$PORT" "$HOST" "$STAND_PATH"; then
        ready=yes
        break
    fi
    sleep 0.2
done
if [ "$ready" != yes ]; then
    up_check
    printf '[agent-queue] ERROR: the stand did not answer at %s within %s s (--wait) after autopilot.app.up started in %s.\n' "$URL" "$WAIT" "$CHECKOUT" >&2
    if [ -s "$TMP/stand.log" ]; then
        tail -n 20 "$TMP/stand.log" | sed 's/^/[agent-queue]   | /' >&2
    fi
    exit 1
fi
up_check

# The local server: the copy, and the browser's proxy to the copy, the stand and the hosts of ORIGINS.
tunnels=("${ORIGINS[@]#https://}")
python3 -I -u "$SERVER_PY" --forward "$HOST:$PORT" "$COPY" "${tunnels[@]/%/:443}" </dev/null >"$TMP/server.out" 2>"$TMP/server.log" &
SERVER=$!
ORIGIN=""
for _ in $(seq 100); do
    kill -0 "$SERVER" 2>/dev/null || break
    port="$(sed -n 's/^Serving HTTP on 127\.0\.0\.1 port \([0-9][0-9]*\)$/\1/p' "$TMP/server.out")"
    if [ -n "$port" ] && answers "$port"; then
        ORIGIN="http://127.0.0.1:$port"
        break
    fi
    sleep 0.1
done
if [ -z "$ORIGIN" ]; then
    printf '[agent-queue] ERROR: the local server of the copy of docs/mvp (python3 %s) did not answer on 127.0.0.1.\n' "$SERVER_PY" >&2
    if [ -s "$TMP/server.log" ]; then
        tail -n 5 "$TMP/server.log" | sed 's/^/[agent-queue]   | /' >&2
    fi
    exit 1
fi

# The screens of the mock-up: those of the canvas in the order of its canvas.json, with its notes; an HTML mock-up:
# maket/index.html first, then the other .html files under maket/ by their paths.
if [ "$MAKET" = canvas ]; then
    canvas_screens "$COPY/maket" "$ORIGIN/maket/project/" maket/project/canvas.json "The approved mock-up docs/mvp/maket/" \
        >"$TMP/screens.md" || die "$CHECKOUT/docs/mvp changed while it was copied: no screen in the canvas of maket/ in the copy."
else
    html_screens "$COPY/maket" "$ORIGIN/maket/" "The approved mock-up docs/mvp/maket/" ":" >"$TMP/screens.md" \
        || die "$CHECKOUT/docs/mvp changed while it was copied: no .html file under maket/ in the copy."
fi

PROMPT="$TMP/prompt.md"
hosts="$(printf '%s, ' "${ORIGINS[@]#https://}")"
{
    cat <<'EOF'
Accept an MVP before its owner does: the app runs on a stand of this run, and you use it in a browser the way its users
would, against the acceptance criteria of the MVP, its specification and its approved mock-up. You are a separate
reviewer with a clean context; this acceptance is your whole task. The working directory is the checkout of the app at
the revision under acceptance, read-only: read its code and documentation where they help, and change nothing. The
rules of the repository's AGENTS.md for entry sessions (the queue for changes, the review of documents) are not for
you: do not enqueue anything and do not start another review.
EOF
    printf '\nThe stand: %s — the app, started for this run by the project'"'"'s own command. Use it in the browser of the MCP\n' "$URL"
    printf 'server %s: a separate headless browser of this run with an empty profile. It reaches only the stand (as\n' "$BROWSER"
    printf '127.0.0.1:%s or localhost:%s), the local copy of the mock-up at %s/ and, over https, the fonts and CDNs\n' "$PORT" "$PORT" "$ORIGIN"
    printf 'pages load:\n%s.\n' "${hosts%, }"
    cat <<'EOF'
Every request of the browser goes through the local server, which lets nothing else through: a request to another
host or port, a redirect to one and a WebSocket to one fail (net::ERR_BLOCKED_BY_CLIENT,
net::ERR_TUNNEL_CONNECTION_FAILED or 403 «Blocked by agent-queue review-doc»), and WebRTC sends no UDP. Use no other
browser: not the owner's Chrome, not claude.ai, not computer use. Whatever you enter on the stand is invented test data.
EOF
    if [ "$MAKET" = canvas ]; then
        printf '\n'
        maket_canvas_words "The approved mock-up"
    fi
    cat <<'EOF'

Do this:
- go through every criterion of THE MVP'S ACCEPTANCE CRITERIA and every function and criterion of THE SPECIFICATION in
  the app on the stand: open it with browser_navigate, sign up or log in as its roles, enter data, follow every
  scenario to its end, its errors and empty states too (browser_take_screenshot, browser_snapshot, browser_click,
  browser_fill_form);
- view the app at the width 1440 and at the phone width 390 (browser_resize);
- compare each screen of the app with its screen of THE MOCK-UP, which you open in the same browser: what the mock-up
  shows and the app lacks, or does otherwise, is a finding;
- what only the owner provides (accounts, keys, payment, domain, access to external services — the list «Только
  владелец» of the criteria) is no failure of the app: name each criterion that needs it as «нужен владелец».
A criterion you have to check and could not check in the browser is failed, never passed: never approve what you have
not used.

Look for:
- criteria and functions that do not work, or work otherwise than the specification says;
- screens, states and transitions of the mock-up the app lacks or shows otherwise;
- errors on the page and in the console, requests that fail, pages that do not load;
- overlapping or clipped elements, unreadable labels, a layout that breaks at the phone width;
- unclear texts and messages.

Report, in the language of the owner's criteria:
- every criterion: passed or failed, what you did and what you saw;
- every failure with its severity (high, medium or low), where it is (the screen, the path of the URL, the step), how
  to reproduce it, what the specification or the mock-up expects, and a suggested fix;
- at the end, the failures as tasks a developer can take, one per task: what to change and how to check it.
The last line of your answer is exactly
VERDICT: approve
when every criterion passed and nothing must be fixed before the owner accepts the MVP, and otherwise exactly
VERDICT: changes
as plain text, without any other mark.
EOF
} >"$PROMPT"
# section <title> <file>: the file between BEGIN and END lines, appended to the prompt; status 1 when it cannot be read.
section() {
    {
        printf '\n===== BEGIN %s =====\n' "$1" \
            && cat -- "$2" \
            && { [ -z "$(tail -c 1 -- "$2")" ] || printf '\n'; } \
            && printf '===== END %s =====\n' "$1"
    } >>"$PROMPT"
}
section "THE MVP'S ACCEPTANCE CRITERIA (verbatim)" "$REQUEST" || die "cannot read the request file $REQUEST."
section "THE MOCK-UP" "$TMP/screens.md" || die "cannot read the list of the screens."
section "THE SPECIFICATION (docs/mvp/tz.md)" "$COPY/tz.md" || die "cannot read the copy of docs/mvp/tz.md."

allowed="$ORIGIN"
for origin in "${STANDS[@]}" "${ORIGINS[@]}"; do
    allowed+=";$origin"
done
browser_token="$(token "the review browser")"
MARK="AGENT_QUEUE_REVIEW_BROWSER=$browser_token"
args=(exec --json -s read-only --ephemeral -C "$REAL_CHECKOUT" -o "$TMP/report.md")
browser_settings args "$TMP" "$allowed" "$ORIGIN" "$browser_token"
args+=(-- -)
# In the background with wait, so that a signal reaches the trap above while codex runs; its stdout is the stream of
# events (--json).
SECONDS=0
timeout --kill-after=10 "$LIMIT" codex "${args[@]}" <"$PROMPT" >"$TMP/events.jsonl" 2>"$TMP/codex.log" &
status=0
wait "$!" || status=$?

if [ "$status" -ne 0 ]; then
    if [ "$status" = 124 ] || { [ "$status" = 137 ] && [ "$LIMIT" -gt 0 ] && [ "$SECONDS" -ge "$LIMIT" ]; }; then
        reason="Codex did not finish within $LIMIT s (--timeout) and was stopped."
    elif [ "$status" -ge 125 ] && [ "$status" -le 127 ]; then
        reason="codex could not be started (exit $status)."
    else
        reason="codex failed (exit $status)."
    fi
    printf '[agent-queue] ERROR: %s\n' "$reason" >&2
    log="$TMP/codex.log"
    [ -s "$log" ] || log="$TMP/events.jsonl"
    if [ -s "$log" ]; then
        printf '[agent-queue] the last lines of its output:\n' >&2
        tail -n 20 "$log" | sed 's/^/[agent-queue]   | /' >&2
    fi
    exit 1
fi
# No approve without using the app: the events must hold a completed browser_navigate of the review browser to the stand.
calls="$(browser_calls "$TMP/events.jsonl" "${STANDS[@]}")" || die "cannot read the events of the Codex run."
viewed="$(grep -c '^viewed$' <<<"$calls" || true)"
others="$(grep -c '^other$' <<<"$calls" || true)"
if [ "$viewed" = 0 ]; then
    if [ "$others" = 0 ]; then
        reason="Codex made no call of the review browser $BROWSER: the browser did not start (npx -y $PLAYWRIGHT_MCP) or Codex did not use it, so the app was not used and the acceptance does not count."
    else
        reason="no call of the review browser $BROWSER opened the stand ($others calls, none a completed browser_navigate to $URL): the app was not used and the acceptance does not count."
    fi
    printf '[agent-queue] ERROR: %s\n' "$reason" >&2
    if [ -s "$TMP/report.md" ]; then
        printf '[agent-queue] the last lines of its report:\n' >&2
        tail -n 20 "$TMP/report.md" | sed 's/^/[agent-queue]   | /' >&2
    fi
    exit 1
fi
[ -s "$TMP/report.md" ] || die "Codex finished without a report (no last message)."
verdict="$(awk '{ sub(/\r$/, "") } NF { line = $0 } END { gsub(/^[ \t]+|[ \t]+$/, "", line); print line }' "$TMP/report.md")" \
    || die "cannot read the report of Codex."
case "$verdict" in
    "VERDICT: approve") code=0 ;;
    "VERDICT: changes") code=4 ;;
    *) die "the report of Codex does not end with the line «VERDICT: approve» or «VERDICT: changes»; its last line: «${verdict:0:200}»." ;;
esac

# An `up` that failed while Codex ran: the stand Codex used was not the one the project's command starts.
up_check
# The stand goes before the answer: one that cannot be stopped would answer the next acceptance in place of its app.
if ! stop_stand; then
    printf '[agent-queue] ERROR: the command that stops the stand (autopilot.app.down) failed in %s; the acceptance is not used.\n' "$CHECKOUT" >&2
    tail -n 20 "$TMP/stand.log" | sed 's/^/[agent-queue]   | /' >&2
    exit 1
fi
for _ in $(seq 100); do
    answers "$PORT" "$HOST" "$STAND_PATH" || break
    sleep 0.1
done
if answers "$PORT" "$HOST" "$STAND_PATH"; then
    die "the stand still answers at $URL after autopilot.app.down and its processes were stopped: stop it, the next acceptance would use it; this acceptance is not used."
fi

if [ -n "$OUTPUT" ]; then
    cp -- "$TMP/report.md" "$OUTPUT" || die "cannot write the report to $OUTPUT."
fi
cat -- "$TMP/report.md" || die "cannot print the report."
exit "$code"
