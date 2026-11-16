# shellcheck shell=bash
# shellcheck disable=SC2034 # the variables are read by the scripts that source this file
# The stand of the acceptance of an MVP — autopilot.app of the project's config (README.md, «Настройки проекта»): its
# command `up` started in a checkout with the mark of the run in its environment, waited for until its address answers,
# stopped by its command `down` and by that mark, and its address checked silent. `agent-queue review-app`
# (lib/review-app.sh) runs the app there for Codex; `agent-queue autopilot stand check` (lib/autopilot-stand.sh) checks a
# stand the same way before the start skill writes it into the config. Each script defines die and stand_failed, and
# traps that stop the stand (stop_stand) at any exit, before it sources this file.
#
#   stand_app <app JSON>           SETUP, UP, DOWN, URL, HOST, PORT, STAND_PATH, STANDS := the stand of an autopilot.app
#                                  ({setup?, up, url, down}; <main> of its commands replaced already), or die
#   token <what>                   a random hex token of the run (32 characters), or die naming <what>
#   marked <mark>                  the ids of the processes whose environment has the entry <mark>, equal to it as a whole
#   stop_marked <mark>             TERM, then KILL, every such process (a process group it leads too) and wait for them
#   answers <port> [<host> [<path>]]
#                                  an HTTP server answers HEAD <path> (/ by default) on <host> (127.0.0.1) and <port>
#   stand_prepare <dir> <checkout> [<shown>]
#                                  the stand of this run: STAND_MARK := AGENT_QUEUE_REVIEW_STAND=<token> (when not made
#                                  yet), its output goes to <dir>/stand.log, its commands run in <checkout>, the messages
#                                  name the checkout <shown> (<checkout> by default); STAND := yes — from here on
#                                  stop_stand runs `down`
#   stand_start                    `up` started in the checkout in the background, STAND_MARK in its environment, its
#                                  output to <dir>/stand.log and its exit status to <dir>/up.status when it ends;
#                                  UP_PID := that background job (stand_prepare first)
#   up_check                       `up` has ended with a non-zero status: stand_failed up <reason>; otherwise nothing
#   stand_wait <seconds>           until the address answers, at most <seconds> after stand_start, `up` checked before
#                                  every try and once more after the answer (up_check); no answer in time: stand_failed
#                                  answer <reason>
#   stop_stand                     `down` in the checkout (at most 300 s), then every process with the mark; status 1 when
#                                  `down` failed; run once (STAND := stopped)
#   stand_silent                   the address stops answering within 10 s and stays silent at the probe after the first
#                                  one it does not answer; status 1 when it still answers
#
# stand_failed <step> <reason> is the script's: the stand failed at <step> (up: its command ended with a non-zero
# status; answer: it did not answer in time) for <reason>; it never returns — the output of the stand is
# <dir>/stand.log.

SETUP=""
UP=""
DOWN=""
URL=""
HOST=""
PORT=""
STAND_PATH=""
STANDS=()
STAND=no
STAND_MARK=""
UP_PID=""
STAND_DIR=""
STAND_CHECKOUT=""
STAND_SHOWN=""

# stand_app <app JSON>: the stand — its commands as they are run (bash -c), its address and the two names of its port.
stand_app() {
    SETUP="$(jq -j '.setup // empty' <<<"$1")" || die "cannot read autopilot.app.setup."
    UP="$(jq -j .up <<<"$1")" || die "cannot read autopilot.app.up."
    DOWN="$(jq -j .down <<<"$1")" || die "cannot read autopilot.app.down."
    URL="$(jq -r .url <<<"$1")" || die "cannot read autopilot.app.url."
    [[ "$URL" =~ ^http://(127\.0\.0\.1|localhost):([0-9]{1,5})(/[^[:space:]]*)?$ ]] \
        || die "autopilot.app.url «$URL» is not http://127.0.0.1:<port> or http://localhost:<port>."
    HOST="${BASH_REMATCH[1]}"
    PORT="$((10#${BASH_REMATCH[2]}))"
    STAND_PATH="${BASH_REMATCH[3]:-/}"
    STANDS=("http://127.0.0.1:$PORT" "http://localhost:$PORT")
}

# token <what>: a random hex token of this run, the value of a mark.
token() {
    local t
    t="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')" || t=""
    [[ "$t" =~ ^[0-9a-f]{32}$ ]] || die "cannot make the marker of $1 (od of /dev/urandom)."
    printf '%s\n' "$t"
}

# marked <mark>: the ids of the processes whose environment has <mark>, an entry equal to it as a whole. A mark is the
# name and a hex token of the run, never a path: grep takes each line of a pattern for a pattern of its own.
marked() {
    grep -lzxF -- "$1" /proc/[0-9]*/environ 2>/dev/null | sed -n 's|^/proc/\([0-9]*\)/environ$|\1|p' || true
}
# stop_marked <mark>: TERM, then KILL, every process with the mark — the processes of a stand, whatever started them; a
# process that leads a process group of its own takes its whole group along, never this command's — and waits for them.
stop_marked() {
    local signal pids pid group own
    own="$(ps -o pgid= -p "$$" 2>/dev/null | tr -d ' ')" || own=""
    for signal in TERM KILL; do
        pids="$(marked "$1")"
        [ -n "$pids" ] || return 0
        for pid in $pids; do
            group="$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d ' ')" || group=""
            if [ "$group" = "$pid" ] && [ "$group" != "$own" ]; then
                kill "-$signal" -- "-$group" 2>/dev/null || true
            fi
            kill "-$signal" "$pid" 2>/dev/null || true
        done
        for _ in $(seq 50); do
            [ -n "$(marked "$1")" ] || return 0
            sleep 0.1
        done
    done
}

# answers <port> [<host> [<path>]]: an HTTP server answers a request on <host>:<port> (127.0.0.1 by default) — any
# status line counts.
answers() {
    local reply host="${2:-127.0.0.1}" path="${3:-/}"
    reply="$({ exec 3<>"/dev/tcp/$host/$1" && printf 'HEAD %s HTTP/1.0\r\n\r\n' "$path" >&3 && timeout 5 head -n 1 <&3; } 2>/dev/null)" \
        || return 1
    [[ "$reply" == HTTP/* ]]
}

stand_prepare() {
    STAND_DIR="$1"
    STAND_CHECKOUT="$2"
    STAND_SHOWN="${3:-$2}"
    [ -n "$STAND_MARK" ] || STAND_MARK="AGENT_QUEUE_REVIEW_STAND=$(token "the stand")"
    STAND=yes
}

# The subshell writes the status of `up` to up.status when it ends — read by up_check, never by polling the process, so
# that an `up` that started the server and then failed is caught however soon the address answered.
stand_start() {
    (
        up=0
        cd "$STAND_CHECKOUT" && env "$STAND_MARK" bash -c "$UP" || up=$?
        printf '%s\n' "$up" >"$STAND_DIR/up.status"
    ) </dev/null >"$STAND_DIR/stand.log" 2>&1 &
    UP_PID=$!
}

# up_check: an `up` that returned 0 (make up, docker compose up -d) or still runs (a dev server in the foreground —
# stop_stand stops it) passes.
up_check() {
    local status
    [ -s "$STAND_DIR/up.status" ] || return 0
    status="$(cat -- "$STAND_DIR/up.status")" || die "cannot read the status of autopilot.app.up."
    [ "$status" != 0 ] || return 0
    stand_failed up "the command that starts the stand (autopilot.app.up) failed (exit $status) in $STAND_SHOWN."
}

stand_wait() {
    local deadline=$((SECONDS + $1))
    while [ "$SECONDS" -lt "$deadline" ]; do
        up_check
        if answers "$PORT" "$HOST" "$STAND_PATH"; then
            up_check
            return 0
        fi
        sleep 0.2
    done
    up_check
    stand_failed answer "the stand did not answer at $URL within $1 s (--wait) after autopilot.app.up started in $STAND_SHOWN."
}

# shellcheck disable=SC2329 # run by the scripts and their cleanup
stop_stand() {
    local status=0
    [ "$STAND" = yes ] || return 0
    STAND=stopped
    (cd "$STAND_CHECKOUT" && exec env "$STAND_MARK" timeout --kill-after=10 300 bash -c "$DOWN") </dev/null >>"$STAND_DIR/stand.log" 2>&1 \
        || status=$?
    stop_marked "$STAND_MARK" || true
    if [ -n "$UP_PID" ]; then
        wait "$UP_PID" 2>/dev/null || true
    fi
    return "$status"
}

# stand_silent: probed every 0.1 s until a probe gets no answer, at most 10 s, then once more — a single connection the
# stand drops on its way out proves nothing: the probe after it must find the address silent too.
stand_silent() {
    for _ in $(seq 100); do
        answers "$PORT" "$HOST" "$STAND_PATH" || break
        sleep 0.1
    done
    ! answers "$PORT" "$HOST" "$STAND_PATH"
}
