#!/usr/bin/env bash
# agent-queue autopilot first <E> stand|stop — the stand of the show of the first scenario of an MVP (docs/autopilot.md,
# «Показ первого сценария»): the driver of the autopilot runs `stand` in the background, takes 1–2 screenshots of the
# main scenario in the tab it opens, then ends it with `stop` and posts the show (`autopilot first <E> shown`,
# lib/autopilot.sh). lib/autopilot.sh runs this script for `agent-queue autopilot first <E> stand|stop`; bin/agent-queue
# has read the project's config: AQ_RESOLVED, the main checkout AQ_MAIN, base_branch AQ_BASE_BRANCH, cache_dir
# AQ_CACHE_DIR.
#
#   autopilot first <E> stand [--wait <seconds>] [--minutes <minutes>]
#   autopilot first <E> stop [--wait <seconds>]
#
# stand — in the driver's worktree of #E, <cache_dir>/autopilot/acceptance-<E> (`agent-queue autopilot worktree <E>`
# makes it at a freshly fetched origin/<base> and runs autopilot.app.setup there), which must be at the commit of
# origin/<base>: the stand of autopilot.app started as review-app starts it (lib/stand.sh) — nothing may answer at its
# address before `up`, the address answers within --wait seconds (300 by default) —, then Orca's browser as review-app
# opens it (lib/review-browser.sh): a browser profile of this run (isolated: no cookies or data of the owner) and its tab
# at the address, beside the calling terminal. Then <dir>/ready.json, <dir> = <cache_dir>/autopilot/first-<E>: {url,
# page, profile, orca, shots, sha} — the tab to drive with the Orca CLI (--page <page>), the directory the screenshots go
# to (ORCA_BROWSER_SCREENSHOT_TMPDIR; emptied by each stand, the only images `autopilot first <E> shown` takes) and the
# commit on the stand —, and the stand is held until <dir>/stop appears (`stop`) or --minutes (30 by default) pass, `up`
# checked every second. At its end, at any exit (a signal too): the tabs of the run closed and its profile deleted, the
# stand stopped (`down`, then its marked processes) and its address silent. One stand of the show of #E at a time.
#
# The outcome in <dir>/result.json and the exit code:
#   0  {"outcome": "stopped", "by": "stop" | "timeout"} — the stand answered, was held and stopped
#   3  {"outcome": "stand", "step", "reason"} — the stand failed: no autopilot.app in the config (app), something
#      answering at the address before `up` (port), `up` ending with a non-zero status before the stand was stopped
#      (up), no answer within --wait (answer), `down` failing or the address answering after it (stop): the driver
#      blocks the MVP issue with the reason, and the show comes again once the owner removes agent:blocked
#   5  {"outcome": "browser", "reason"} — the stand answered, but Orca's browser did not open (no Orca CLI, Orca not
#      answering or without its window, the profile or the tab refused): no screenshots — the driver shows the stand
#      without them, naming the reason
#   1  {"outcome": "error", "reason"} when it could be written — an error: usage, another stand of the show of #E
#      running, the worktree missing or not at origin/<base>, a file of <dir> not written, a signal
# The output of the stand goes to <dir>/stand.log, never to the comment.
#
# stop — writes <dir>/stop and waits up to --wait seconds (360 by default: `down` may take 300) for the stand of `stand`
# to end: its result.json on stdout and the exit code of its outcome (0, 3, 5; 1 for an error); no stand running and no
# result of one: exit 1. A stop file left from before is removed by the next stand.
set -euo pipefail
shopt -s inherit_errexit

REASON=""
die() {
    REASON="$*"
    printf '[agent-queue] ERROR: %s\n' "$*" >&2
    exit 1
}
[ -n "${AQ_MAIN:-}" ] && [ -n "${AQ_RESOLVED:-}" ] && [ -n "${AQ_BASE_BRANCH:-}" ] && [ -n "${AQ_CACHE_DIR:-}" ] \
    || die "Run through agent-queue autopilot first: it reads the project's config."

LIB="$(readlink -f -- "${BASH_SOURCE[0]}")" || die "cannot resolve ${BASH_SOURCE[0]}."
LIB="${LIB%/*}"
for lib in review-browser.sh stand.sh; do
    [ -f "$LIB/$lib" ] && [ -r "$LIB/$lib" ] || die "$LIB/$lib is missing or unreadable: the kit copy is incomplete."
done
# shellcheck source=lib/review-browser.sh
. "$LIB/review-browser.sh" || die "cannot read $LIB/review-browser.sh."
# shellcheck source=lib/stand.sh
. "$LIB/stand.sh" || die "cannot read $LIB/stand.sh."

USAGE="usage: agent-queue autopilot first <mvp-issue> stand [--wait <seconds>] [--minutes <minutes>] | stop [--wait <seconds>]"
ACTION="${1:-}"
MVP="${2:-}"
[ "$#" -ge 2 ] || die "$USAGE"
[[ "$MVP" =~ ^[0-9]+$ ]] || die "the number of an MVP issue expected, got «$MVP». $USAGE"
shift 2
WAIT=""
MINUTES=30
case "$ACTION" in
    stand | stop) ;;
    *) die "$USAGE" ;;
esac
while [ "$#" -gt 0 ]; do
    case "$1" in
        --wait)
            [ "$#" -ge 2 ] && [[ "$2" =~ ^[0-9]{1,5}$ ]] && [ "$((10#$2))" -ge 1 ] \
                || die "--wait: a number of seconds above 0 expected. $USAGE"
            WAIT="$((10#$2))"
            shift 2
            ;;
        --minutes)
            [ "$ACTION" = stand ] && [ "$#" -ge 2 ] && [[ "$2" =~ ^[0-9]{1,4}$ ]] && [ "$((10#$2))" -ge 1 ] \
                || die "--minutes: a number of minutes above 0 expected, with stand only. $USAGE"
            MINUTES="$((10#$2))"
            shift 2
            ;;
        *) die "$USAGE" ;;
    esac
done

DIR="$AQ_CACHE_DIR/autopilot/first-$MVP"
TREE="$AQ_CACHE_DIR/autopilot/acceptance-$MVP"
BASE="$AQ_BASE_BRANCH"

# --- stop ------------------------------------------------------------------------------------------------------------
if [ "$ACTION" = stop ]; then
    WAIT="${WAIT:-360}"
    [ -d "$DIR" ] || die "no stand of the show of #$MVP was started ($DIR is missing)."
    running=no
    if [ -e "$DIR/holder.lock" ] && ! flock -n "$DIR/holder.lock" true; then
        running=yes
    fi
    if [ "$running" = no ] && [ ! -s "$DIR/result.json" ]; then
        die "no stand of the show of #$MVP runs, and none left its result in $DIR."
    fi
    if [ "$running" = yes ]; then
        : >"$DIR/stop" || die "cannot write $DIR/stop."
        flock -w "$WAIT" "$DIR/holder.lock" true \
            || die "the stand of the show of #$MVP did not end within $WAIT s after $DIR/stop: run stop again, or stop its process."
    fi
    [ -s "$DIR/result.json" ] || die "the stand of the show of #$MVP ended without its result ($DIR/result.json)."
    outcome="$(jq -r '.outcome' "$DIR/result.json")" || die "cannot read $DIR/result.json."
    cat -- "$DIR/result.json"
    case "$outcome" in
        stopped) exit 0 ;;
        stand) exit 3 ;;
        browser) exit 5 ;;
        *) exit 1 ;;
    esac
fi

# --- stand -----------------------------------------------------------------------------------------------------------
WAIT="${WAIT:-300}"
mkdir -p "$DIR" || die "cannot create $DIR."
# One stand of the show of #E at a time: the lock is held by this process, and by its children, until it ends.
exec 7>"$DIR/holder.lock" || die "cannot open $DIR/holder.lock."
flock -n 7 || die "another stand of the show of #$MVP runs ($DIR): end it with agent-queue autopilot first $MVP stop."
rm -f -- "$DIR/ready.json" "$DIR/result.json" "$DIR/stop" "$DIR/stand.log" "$DIR/up.status" "$DIR/orca.log" \
    || die "cannot clear $DIR."
rm -rf -- "$DIR/shots" || die "cannot clear $DIR/shots."
mkdir -m 700 "$DIR/shots" || die "cannot create $DIR/shots."

# result <JSON>: the outcome of this stand, written once, whole.
WRITTEN=no
result() {
    printf '%s\n' "$1" >"$DIR/result.json.tmp" && mv -f -- "$DIR/result.json.tmp" "$DIR/result.json" || return 1
    WRITTEN=yes
}
# stand_failed <step> <reason>: the stand failed (lib/stand.sh) — the outcome «stand», the reason and where the output of
# the stand is, exit 3; the cleanup stops what runs.
# shellcheck disable=SC2329 # run by lib/stand.sh and below
stand_failed() {
    result "$(jq -cn --arg step "$1" --arg reason "$2" '{outcome: "stand", step: $step, reason: $reason}')" \
        || printf '[agent-queue] ERROR: cannot write %s/result.json.\n' "$DIR" >&2
    printf '[agent-queue] the stand of the show failed (%s): %s The output of the stand: %s/stand.log.\n' "$1" "$2" "$DIR" >&2
    exit 3
}

# STAGE: what runs — the stand (until it answers), the browser (until its tab is open), the hold, the end.
STAGE=stand
# shellcheck disable=SC2329 # run by the trap below
cleanup() {
    local status=$?
    trap - EXIT
    trap '' HUP INT TERM
    browser_close 7>&- || true
    if [ "$STAND" = yes ] && ! stop_stand 7>&-; then
        printf '[agent-queue] the command that stops the stand (autopilot.app.down) failed; its output: %s/stand.log.\n' "$DIR" >&2
    fi
    rm -f -- "$DIR/ready.json"
    if [ "$WRITTEN" = no ]; then
        if [ "$STAGE" = browser ]; then
            result "$(jq -cn --arg reason "${REASON:-the browser of Orca did not open}" '{outcome: "browser", reason: $reason}')" || true
            exit 5
        fi
        result "$(jq -cn --arg reason "${REASON:-exit $status}" '{outcome: "error", reason: $reason}')" || true
        [ "$status" -ne 0 ] || status=1
    fi
    exit "$status"
}
trap cleanup EXIT
# shellcheck disable=SC2329 # run by the trap below
interrupted() {
    trap - HUP INT TERM
    [ -z "$STAND_MARK" ] || stop_marked "$STAND_MARK" || true
    STAGE=end
    die "interrupted: the stand of the show of #$MVP was stopped by a signal."
}
trap interrupted HUP INT TERM

# The driver's worktree at the commit of origin/<base>: the version the owner is shown.
[ -d "$TREE" ] || die "no worktree $TREE: run agent-queue autopilot worktree $MVP first — it makes it at a freshly fetched origin/$BASE."
sha="$(git -C "$TREE" rev-parse --verify HEAD)" || die "cannot read HEAD of $TREE."
origin="$(git -C "$AQ_MAIN" rev-parse --verify "refs/remotes/origin/$BASE")" || die "cannot read origin/$BASE in $AQ_MAIN."
[ "$sha" = "$origin" ] \
    || die "$TREE is at $sha, not at origin/$BASE ($origin): run agent-queue autopilot worktree $MVP again — the show is of origin/$BASE."

APP="$(jq -c '.autopilot.app // empty' <<<"$AQ_RESOLVED")" || die "cannot read autopilot.app of the config."
[ -n "$APP" ] || stand_failed app "the project's config has no autopilot.app — how to start the stand, its address and how to stop it: the owner adds it to .agent-queue/config.json (README of agent-queue-kit, «Настройки проекта»)."
stand_app "$APP"
if answers "$PORT" "$HOST" "$STAND_PATH"; then
    stand_failed port "something answers at $URL already, before the stand of the show started: stop it (autopilot.app.down) or give the stand another port."
fi
stand_prepare "$DIR" "$TREE"
# The lock of this stand (fd 7) stays with this process alone: a process the stand leaves behind never holds it.
stand_start 7>&-
stand_wait "$WAIT"

# The browser: a profile of this run and its tab at the stand; Orca failing here is no failure of the stand.
STAGE=browser
ORCA_LOG="$DIR/orca.log"
orca_cli
orca_ready 7>&-
label="agent-queue first-$MVP $(token "the label of the browser profile")"
browser_open "$label" "$URL" 7>&-
if ! jq -cn --arg url "$URL" --arg page "$PAGE" --arg profile "$PROFILE" --arg orca "$ORCA" --arg shots "$DIR/shots" \
    --arg sha "$sha" '{url: $url, page: $page, profile: $profile, orca: $orca, shots: $shots, sha: $sha}' >"$DIR/ready.json.tmp" \
    || ! mv -f -- "$DIR/ready.json.tmp" "$DIR/ready.json"; then
    die "cannot write $DIR/ready.json."
fi
printf '[agent-queue] The stand of the show of #%s answers at %s; the tab %s of Orca shows it. End it with agent-queue autopilot first %s stop.\n' \
    "$MVP" "$URL" "$PAGE" "$MVP" >&2

# The hold: until the stop file or the time limit, `up` checked every second.
STAGE=hold
by=timeout
deadline=$((SECONDS + MINUTES * 60))
while [ "$SECONDS" -lt "$deadline" ]; do
    if [ -e "$DIR/stop" ]; then
        by=stop
        break
    fi
    up_check
    sleep 1
done

# The end: the tabs and the profile, then the stand, which must stop answering.
STAGE=end
browser_close 7>&- || true
stop_stand 7>&- || stand_failed stop "the command that stops the stand (autopilot.app.down) failed."
stand_silent || stand_failed stop "the stand still answers at $URL after autopilot.app.down and the stop of its processes."
rm -f -- "$DIR/ready.json"
result "$(jq -cn --arg by "$by" '{outcome: "stopped", by: $by}')" || die "cannot write $DIR/result.json."
printf '[agent-queue] The stand of the show of #%s is stopped (%s).\n' "$MVP" "$by" >&2
exit 0
