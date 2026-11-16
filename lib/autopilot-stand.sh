#!/usr/bin/env bash
# agent-queue autopilot stand check|save — the stand of the acceptance of an MVP before it goes into the config: the start
# skill (skill/agent-queue-start, step 7) picks a stand for the project's stack, checks it before the launch question,
# shows it there and, after the owner's «Да», writes it as autopilot.app of .agent-queue/config.json (docs/autopilot.md,
# «Стенд»). lib/autopilot.sh runs this script for `agent-queue autopilot stand …`; bin/agent-queue has read the project's
# config: AQ_RESOLVED, the main checkout AQ_MAIN, base_branch AQ_BASE_BRANCH, cache_dir AQ_CACHE_DIR.
#
#   autopilot stand check <app-file> [--wait <seconds>]
#   autopilot stand save <app-file>
#
# <app-file>: the stand as autopilot.app of the config holds it — one JSON object of the keys setup (optional), up, url
# and down, and nothing else (README.md, «Настройки проекта»; <main> in a command is the main checkout). This project's
# config with it as autopilot.app must pass the config's own check (lib/config.sh); otherwise exit 4, nothing started or
# written.
#
# check — the stand as the driver runs it: nothing may answer at its url (the owner's stack or another checkout on that
# port: exit 4, nothing started); a worktree of the check, <cache_dir>/autopilot/stand-check (one an earlier check left
# is removed first), detached at a freshly fetched origin/<base>; `setup` there (when given); nothing may answer at the
# address after it either (review-app checks it after the driver's setup: exit 4, step port); then `up` — setup and up
# with the mark of the run in their environment, as review-app starts the stand (lib/stand.sh); the address answers within
# --wait seconds (300 by default) and still answers 2 s later, while `up` has not failed; `down` (at most 300 s), then
# every process with the mark; the address silent within 10 s, and at the probe after the first it did not answer (as in
# review-app: one connection the stand drops on its way out proves nothing); the worktree removed. Exit 0 and
# {"passed": true, "url", "sha", "answered_after"} — sha: the commit of origin/<base> it ran on, answered_after: seconds
# from `up` to the first answer; the check is kept in <cache_dir>/autopilot/stand-passed.json ({app, url, sha, at}), the
# only stand save writes. Exit 4 and {"passed": false, "step", "reason"} on stdout, the reason and the last lines of
# the stand's output on stderr — it did not pass: step app (not a valid autopilot.app), port (before the check, or
# after setup), setup, up (its command
# ended with a non-zero status before the stand was stopped), answer (no answer within --wait, or none 2 s after the
# first), down (its command failed), stop (it still answers after down and its marked processes were stopped) or remove
# (the worktree cannot be removed: the stand left files there that this user cannot delete — so could the driver not
# remove its worktree after an acceptance; it stays for a look). Exit 1 — an error: usage, the file missing or
# unreadable, git failing (fetch, worktree add, rev-parse), the record not written, no timeout. A check that starts
# removes the record of the one before it. At any exit — also after a failed step, an error or a signal — the stand
# is stopped (`down`, then its marked processes; a `down` that fails then is named on stderr) and the worktree removed
# (one that cannot be is named on stderr).
#
# save — under the merge lock (as agent-queue-start, waiting up to 60 s — AGENT_QUEUE_STAND_LOCK_WAIT seconds, for the
# checks of the kit), in the main checkout on <base>, clean and at a freshly fetched origin/<base>, with
# .agent-queue/config.json a regular file of that commit (no symbolic link) and no autopilot.app in it: the key
# written (jq: the rest of the config as it was, printed as jq prints it), checked again (lib/config.sh), committed alone
# and pushed to <base>. Only the stand of the last check, and only when it passed: the file must hold the app of
# stand-passed.json. Exit 0 and {"saved": true, "commit", "url"}. Exit 4 — refused, nothing written, the reason on
# stderr: no passed check of this stand, not a valid autopilot.app, autopilot.app in the config already, the main
# checkout not on <base>, not clean or not at origin/<base>, or the config no regular file of its commit. Exit 2 —
# another holds the merge lock (a coordinator merging): nothing written, run it again in a minute. Exit 1 — an error:
# the lock not taken or not released, git or jq failing while the checkout is read (nothing written), or the write,
# commit or push failing (the change undone: the checkout back at its commit; when that reset fails too, stderr says so
# — the main checkout needs the owner).
# The write, the commit and the push are one transaction: a failure in it, or a signal (HUP, INT, TERM) or any other exit
# before origin confirmed the push, undoes it before the merge lock is released — git reset --hard to the commit the
# save checked (the config of that commit back, the commit of the save gone) — unless origin/<base> has the commit of
# the save already: then the key is saved and stays. A signal is exit 1 naming what became of the key; a reset that fails
# is named on stderr — the main checkout needs the owner. A failing jq or stdout while answering — of check, of a stand
# that did not pass, of save — is exit 1 too, never another code; after the push it says that the key is saved.
set -euo pipefail
shopt -s inherit_errexit

die() {
    printf '[agent-queue] ERROR: %s\n' "$*" >&2
    exit 1
}
[ -n "${AQ_MAIN:-}" ] && [ -n "${AQ_RESOLVED:-}" ] && [ -n "${AQ_BASE_BRANCH:-}" ] && [ -n "${AQ_CACHE_DIR:-}" ] \
    || die "Run through agent-queue autopilot stand: it reads the project's config."

LIB="$(readlink -f -- "${BASH_SOURCE[0]}")" || die "cannot resolve ${BASH_SOURCE[0]}."
LIB="${LIB%/*}"
for lib in config.sh stand.sh; do
    [ -f "$LIB/$lib" ] && [ -r "$LIB/$lib" ] || die "$LIB/$lib is missing or unreadable: the kit copy is incomplete."
done
# shellcheck source=lib/config.sh
. "$LIB/config.sh" || die "cannot read $LIB/config.sh."
# shellcheck source=lib/stand.sh
. "$LIB/stand.sh" || die "cannot read $LIB/stand.sh."
QUEUE="${LIB%/*}/bin/agent-queue"

USAGE="usage: agent-queue autopilot stand check <app-file> [--wait <seconds>] | save <app-file>"
MAIN="$AQ_MAIN"
BASE="$AQ_BASE_BRANCH"
CONFIG_REL=.agent-queue/config.json
CONFIG="$MAIN/$CONFIG_REL"
# Canonical, as git lists its worktrees: symbolic links of the cache directory resolved.
CACHE="$(realpath -m -- "$AQ_CACHE_DIR")" || die "cannot resolve the cache directory $AQ_CACHE_DIR."
RECORD="$CACHE/autopilot/stand-passed.json"
CHECK_TREE="$CACHE/autopilot/stand-check"
# The merge lock's owner: the start skill, as its step 8 takes it; how long save waits for it (AGENT_QUEUE_STAND_LOCK_WAIT:
# the checks of the kit).
LOCK_OWNER=agent-queue-start
LOCK_WAIT="${AGENT_QUEUE_STAND_LOCK_WAIT:-60}"
[[ "$LOCK_WAIT" =~ ^[0-9]{1,4}$ ]] || die "AGENT_QUEUE_STAND_LOCK_WAIT: a number of seconds expected, got «$LOCK_WAIT»."

ACTION="${1:-}"
[ "$#" -ge 1 ] && shift
FILE=""
WAIT=300
case "$ACTION" in
    check)
        wait_given=no
        while [ "$#" -gt 0 ]; do
            case "$1" in
                --wait)
                    [ "$#" -ge 2 ] && [ -n "$2" ] || die "--wait needs a value. $USAGE"
                    [ "$wait_given" = no ] || die "--wait is given twice."
                    wait_given=yes
                    WAIT="$2"
                    shift 2
                    ;;
                -?*) die "unknown option $1. $USAGE" ;;
                *)
                    [ -z "$FILE" ] || die "one app file expected, got «$FILE» and «$1». $USAGE"
                    FILE="$1"
                    shift
                    ;;
            esac
        done
        [[ "$WAIT" =~ ^[0-9]{1,5}$ ]] && [ "$((10#$WAIT))" -ge 1 ] || die "--wait: a number of seconds above 0 expected, got «$WAIT»."
        WAIT=$((10#$WAIT))
        ;;
    save)
        [ "$#" -eq 1 ] || die "$USAGE"
        FILE="$1"
        ;;
    *) die "$USAGE" ;;
esac
[ -n "$FILE" ] || die "no app file. $USAGE"
[ -e "$FILE" ] || die "the app file $FILE does not exist."
[ -f "$FILE" ] && [ -r "$FILE" ] || die "the app file $FILE is not a readable file."

# refused <reason>: save refuses — nothing written; exit 4.
refused() {
    printf '[agent-queue] REFUSED: %s\n' "$*" >&2
    exit 4
}

# APP_RAW: the stand of the file, compact, its keys in the order of the file — what is written into the config —, or null
# when the file is not one JSON object of the keys setup, up, url and down only (an empty file too, whatever jq makes
# of it); APP: the same with sorted keys — what the record of the check is compared with.
APP_RAW="$(jq -c -Rs '[try fromjson catch null] | if length == 1 then .[0] else null end
    | if type == "object" and (keys - ["setup", "up", "url", "down"]) == [] then . else null end' "$FILE")" \
    || die "cannot read the app file $FILE (jq)."
[ -n "$APP_RAW" ] || die "cannot read the app file $FILE (jq)."
APP="$(jq -cS . <<<"$APP_RAW")" || die "cannot read the app file $FILE (jq)."

# app_problems <config file>: why this project's config with APP as autopilot.app does not pass lib/config.sh, one line
# each — and why the file is not an autopilot.app at all; nothing when it passes. The candidate is written to <config
# file>, from the config of the main checkout as it is on disk.
app_problems() {
    local problems
    if [ "$APP" = null ]; then
        printf '%s is not one JSON object of the keys setup (optional), up, url and down, and nothing else — autopilot.app of the config (README of the kit, «Настройки проекта»)\n' "$FILE"
        return 0
    fi
    jq --argjson app "$APP_RAW" '.autopilot = ((.autopilot // {}) + {app: $app})' "$CONFIG" >"$1" \
        || die "cannot write the config with the stand of $FILE (jq on $CONFIG)."
    problems="$(aq_config_check "$1")" || die "cannot check the config with the stand of $FILE (lib/config.sh)."
    [ -z "$problems" ] || printf '%s\n' "$problems"
}

# ---------------------------------------------------------------------------------------------------------------------
# check
# ---------------------------------------------------------------------------------------------------------------------

# not_passed <step> <reason> [<log>]: the stand did not pass — the reason and the last lines of <log> on stderr, the
# answer {"passed": false, "step", "reason"} on stdout, exit 4. The cleanup stops the stand and removes the worktree.
not_passed() {
    local answer
    printf '[agent-queue] NOT PASSED (%s): %s\n' "$1" "$2" >&2
    if [ -n "${3:-}" ] && [ -s "$3" ]; then
        tail -n 20 -- "$3" | sed 's/^/[agent-queue]   | /' >&2
    fi
    # The answer is made, then printed, each checked: a failing jq or stdout is an error (exit 1), never another code.
    answer="$(jq -cn --arg step "$1" --arg reason "$2" '{passed: false, step: $step, reason: $reason}')" \
        || die "the stand did not pass ($1), and its answer could not be made (jq)."
    printf '%s\n' "$answer" || die "the stand did not pass ($1), and its answer could not be printed."
    exit 4
}
# stand_failed <step> <reason>: lib/stand.sh found the stand failing (up, answer).
# shellcheck disable=SC2329 # run by lib/stand.sh
stand_failed() { not_passed "$1" "$2" "$TMP/stand.log"; }

# tree_remove <path>: the worktree at <path> removed (git worktree remove --force; a directory git does not know any
# more, rm -rf), then the worktrees of the clone pruned; status 1, git's or rm's words in remove.log of TMP, when it
# cannot be removed.
tree_remove() {
    local path="$1" listed
    listed="$(git -C "$MAIN" worktree list --porcelain)" || return 1
    if grep -qxF "worktree $path" <<<"$listed"; then
        git -C "$MAIN" worktree remove --force --force "$path" >>"$TMP/remove.log" 2>&1 || return 1
    fi
    if [ -e "$path" ] || [ -L "$path" ]; then
        rm -rf -- "$path" >>"$TMP/remove.log" 2>&1 || return 1
    fi
    git -C "$MAIN" worktree prune >>"$TMP/remove.log" 2>&1 || return 1
}

TMP=""
TREE=no
# shellcheck disable=SC2329 # run by the trap below
cleanup() {
    [ -n "$TMP" ] || return 0
    if [ "$STAND" = yes ] && ! stop_stand; then
        printf '[agent-queue] the command that stops the stand (autopilot.app.down) failed; the last lines of the stand:\n' >&2
        tail -n 5 "$TMP/stand.log" 2>/dev/null | sed 's/^/[agent-queue]   | /' >&2 || true
    fi
    [ -z "$STAND_MARK" ] || stop_marked "$STAND_MARK" || true
    if [ "$TREE" = yes ] && ! tree_remove "$CHECK_TREE"; then
        printf '[agent-queue] WARNING: the worktree %s of the stand check could not be removed: remove it by hand (git worktree remove --force --force %s).\n' \
            "$CHECK_TREE" "$CHECK_TREE" >&2
    fi
    rm -rf -- "$TMP"
}
# A signal stops the command running in the background (setup, up) and every process with the mark first; the stand and
# the worktree go after it (cleanup).
# shellcheck disable=SC2329 # run by the trap below
interrupted() {
    local pids
    trap - HUP INT TERM
    pids="$(jobs -p)"
    if [ -n "$pids" ]; then
        # shellcheck disable=SC2086 # one process id per word
        kill -TERM $pids 2>/dev/null || true
    fi
    [ -z "$STAND_MARK" ] || stop_marked "$STAND_MARK" || true
    wait 2>/dev/null || true
    die "interrupted: the stand check did not finish."
}

cmd_check() {
    local resolved problems status=0 started sha answered answer
    command -v timeout >/dev/null 2>&1 || die "timeout is missing: the check stops the stand's down after 300 s, as review-app does."
    TMP="$(mktemp -d)" || die "cannot create a temporary directory."
    trap cleanup EXIT
    trap interrupted HUP INT TERM
    # Only the stand of this check, once it passed, may be saved.
    rm -f -- "$RECORD" || die "cannot remove $RECORD, the record of an earlier check."
    problems="$(app_problems "$TMP/config.json")"
    [ -z "$problems" ] || not_passed app "$(paste -sd ';' - <<<"$problems" | sed 's/;/; /g')"
    # The commands as the config resolves them: <main> is the quoted path of the main checkout (lib/config.sh).
    resolved="$(jq -c --arg qmain "$(aq_shell_quote "$MAIN")" 'def cmd: gsub("<main>"; $qmain);
        {setup: (.setup | if . == null then null else cmd end), up: (.up | cmd), url, down: (.down | cmd)}' <<<"$APP")" \
        || die "cannot read the stand of $FILE (jq)."
    stand_app "$resolved"
    if answers "$PORT" "$HOST" "$STAND_PATH"; then
        not_passed port "something answers at $URL already, before the stand started: the owner's stack or another checkout uses port $PORT — give the stand a port of its own. Nothing was started."
    fi

    # The worktree of the check at a freshly fetched origin/<base>, as the driver's acceptance worktree.
    TREE=yes
    tree_remove "$CHECK_TREE" || die "$CHECK_TREE, left by an earlier check, cannot be removed: $(tail -n 1 "$TMP/remove.log" 2>/dev/null)"
    git -C "$MAIN" fetch -q origin "$BASE" >&2 || die "git fetch origin $BASE failed in $MAIN."
    mkdir -p "$(dirname "$CHECK_TREE")" || die "cannot create $(dirname "$CHECK_TREE")."
    git -C "$MAIN" worktree add -q --detach "$CHECK_TREE" "refs/remotes/origin/$BASE" >&2 \
        || die "cannot add the worktree $CHECK_TREE at origin/$BASE."
    sha="$(git -C "$CHECK_TREE" rev-parse --verify HEAD)" || die "cannot read HEAD of $CHECK_TREE."

    # From here on the cleanup runs `down` too: whatever setup and up made of the stand goes.
    stand_prepare "$TMP" "$CHECK_TREE"
    if [ -n "$SETUP" ]; then
        # In the background with wait, so that a signal reaches the trap above while it runs.
        (cd "$CHECK_TREE" && exec env "$STAND_MARK" bash -c "$SETUP") </dev/null >"$TMP/setup.log" 2>&1 &
        wait "$!" || status=$?
        [ "$status" = 0 ] || not_passed setup "the command that prepares the worktree (autopilot.app.setup) failed (exit $status) in $CHECK_TREE." "$TMP/setup.log"
    fi
    # As review-app, which runs after the driver's setup: nothing may answer at the address before up.
    if answers "$PORT" "$HOST" "$STAND_PATH"; then
        not_passed port "something answers at $URL after autopilot.app.setup, before up: setup must not start the app — the acceptance refuses an address that answers before up." "$TMP/setup.log"
    fi
    started=$SECONDS
    stand_start
    stand_wait "$WAIT"
    answered=$((SECONDS - started))
    # The stand runs on for 2 s: an `up` that fails right after the answer, or a stand that answers once, is no stand
    # the acceptance can use.
    for _ in $(seq 10); do
        up_check
        sleep 0.2
    done
    up_check
    answers "$PORT" "$HOST" "$STAND_PATH" \
        || not_passed answer "the stand answered at $URL once and no more 2 s later." "$TMP/stand.log"
    stop_stand || not_passed down "the command that stops the stand (autopilot.app.down) failed in $CHECK_TREE." "$TMP/stand.log"
    stand_silent \
        || not_passed stop "the stand still answers at $URL after autopilot.app.down and its processes were stopped: down must stop it, or the next acceptance would use it." "$TMP/stand.log"
    if ! tree_remove "$CHECK_TREE"; then
        TREE=kept
        not_passed remove "the worktree $CHECK_TREE cannot be removed (git worktree remove, rm -rf): the stand left files there that this user cannot delete — the driver could not remove its acceptance worktree either; it stays for a look." "$TMP/remove.log"
    fi
    TREE=no
    # The answer is made before the record and printed after it, each checked: a stand whose answer cannot be given is
    # not recorded (exit 1), so save never writes a stand the caller did not see pass.
    answer="$(jq -cn --arg url "$URL" --arg sha "$sha" --argjson answered "$answered" \
        '{passed: true, url: $url, sha: $sha, answered_after: $answered}')" \
        || die "the stand passed, but its answer could not be made (jq): it is not recorded — check it again."
    mkdir -p "$(dirname "$RECORD")" || die "cannot create $(dirname "$RECORD")."
    if ! jq -cn --argjson app "$APP_RAW" --arg url "$URL" --arg sha "$sha" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        '{app: $app, url: $url, sha: $sha, at: $at}' >"$RECORD.tmp" || ! mv -f -- "$RECORD.tmp" "$RECORD"; then
        die "the stand passed, but its record $RECORD was not written: check it again."
    fi
    if ! printf '%s\n' "$answer"; then
        rm -f -- "$RECORD"
        die "the stand passed, but its answer could not be printed: it is not recorded — check it again."
    fi
}

# ---------------------------------------------------------------------------------------------------------------------
# save
# ---------------------------------------------------------------------------------------------------------------------

# The merge lock of the save: no, acquiring (asked for: it may be taken), yes. The transaction of the save: SAVE_HEAD, the
# commit of the main checkout it checked; SAVE_STEP — none (nothing written yet), written (the config is being written
# or committed), committed (committed, the push not confirmed), pushed (origin has the commit: saved), undone, failed
# (the undo failed: the owner resolves it).
LOCKED=no
SAVE_HEAD=""
SAVE_STEP=none
SAVE_MESSAGE="autopilot.app: стенд приёмки MVP — записал навык старта после «Да» владельца"

# save_undo: an unfinished save undone — written or committed and not pushed: the main checkout back at SAVE_HEAD (git
# reset --hard; the config of the commit, the commit of the save gone). A commit whose push reached origin before an
# interruption or a failure is saved, never undone: origin/<base> is asked first (SAVE_STEP pushed). Status 1, the reason
# on stderr, when the reset fails.
save_undo() {
    local local_head remote
    case "$SAVE_STEP" in
        written | committed) ;;
        *) return 0 ;;
    esac
    if [ "$SAVE_STEP" = committed ] && local_head="$(git -C "$MAIN" rev-parse --verify HEAD 2>/dev/null)" \
        && remote="$(git -C "$MAIN" ls-remote origin "refs/heads/$BASE" 2>/dev/null)" \
        && [ "${remote%%[[:space:]]*}" = "$local_head" ]; then
        SAVE_STEP=pushed
        return 0
    fi
    if git -C "$MAIN" reset -q --hard "$SAVE_HEAD"; then
        SAVE_STEP=undone
        return 0
    fi
    # Not tried again by the cleanup: the owner resolves it.
    SAVE_STEP=failed
    printf '[agent-queue] ERROR: git reset --hard %s failed: the main checkout needs the owner — it holds the unfinished save of %s (a change or a commit nobody pushed).\n' \
        "$SAVE_HEAD" "$CONFIG_REL" >&2
    return 1
}

# save_cleanup (EXIT): an unfinished save undone first — the merge lock is released through agent-queue, which reads the
# config —, then the lock released, then the temporary directory removed.
# shellcheck disable=SC2329 # run by the trap below
save_cleanup() {
    case "$SAVE_STEP" in
        written | committed)
            if save_undo; then
                if [ "$SAVE_STEP" = pushed ]; then
                    printf '[agent-queue] the push reached origin/%s: autopilot.app is saved.\n' "$BASE" >&2
                else
                    printf '[agent-queue] the unfinished save is undone: the main checkout is back at %s.\n' "$SAVE_HEAD" >&2
                fi
            fi
            ;;
    esac
    case "$LOCKED" in
        yes)
            (cd "$MAIN" && bash "$QUEUE" merge-lock release "$LOCK_OWNER") >/dev/null 2>&1 \
                || printf '[agent-queue] WARNING: merge-lock release %s failed: release it (agent-queue merge-lock release %s).\n' "$LOCK_OWNER" "$LOCK_OWNER" >&2
            ;;
        # A lock asked for and not confirmed: released when it is this save's, left alone when it is another's.
        acquiring) (cd "$MAIN" && bash "$QUEUE" merge-lock release "$LOCK_OWNER") >/dev/null 2>&1 || true ;;
    esac
    LOCKED=no
    [ -z "$TMP" ] || rm -rf -- "$TMP"
}

# save_interrupted (HUP, INT, TERM): further signals ignored while the save is undone; then exit 1 naming what became of
# it (the cleanup releases the lock after the undo).
# shellcheck disable=SC2329 # run by the trap below
save_interrupted() {
    trap '' HUP INT TERM
    save_undo || die "interrupted: the unfinished save is not undone (above)."
    case "$SAVE_STEP" in
        pushed) die "interrupted after its push reached origin/$BASE: autopilot.app is saved there and in the main checkout." ;;
        undone) die "interrupted: autopilot.app is not saved — what was written or committed of it is undone, the main checkout is back at $SAVE_HEAD." ;;
        *) die "interrupted: nothing was written." ;;
    esac
}

cmd_save() {
    local passed problems status=0 code=0 reason="" branch dirty head base tracked present commit="" mode path answer
    TMP="$(mktemp -d)" || die "cannot create a temporary directory."
    trap save_cleanup EXIT
    trap save_interrupted HUP INT TERM
    [ "$APP" != null ] || refused "$(app_problems "$TMP/config.json")"
    [ -f "$RECORD" ] || refused "no stand passed agent-queue autopilot stand check in this project since the last check started: check $FILE first."
    passed="$(jq -cS '.app' "$RECORD")" || die "cannot read $RECORD (jq)."
    [ "$passed" = "$APP" ] || refused "$FILE is not the stand the last check passed ($RECORD): check it first — only a stand that passed is written."

    cd "$MAIN" || die "cannot enter $MAIN."
    LOCKED=acquiring
    bash "$QUEUE" merge-lock acquire "$LOCK_OWNER" "$LOCK_WAIT" >&2 || code=$?
    case "$code" in
        0) LOCKED=yes ;;
        2)
            LOCKED=no
            printf '[agent-queue] the merge lock is held (a coordinator merging): nothing written — run agent-queue autopilot stand save again in a minute.\n' >&2
            exit 2
            ;;
        *)
            LOCKED=no
            die "merge-lock acquire $LOCK_OWNER failed (exit $code): nothing written."
            ;;
    esac
    # Every read of the checkout is checked on its own: a failing git or jq is an error, never a clean checkout.
    error() {
        printf '[agent-queue] ERROR: %s\n' "$*" >&2
        status=1
    }
    if ! git -C "$MAIN" fetch -q origin "$BASE"; then error "git fetch origin $BASE failed: nothing written"
    elif ! branch="$(git -C "$MAIN" branch --show-current)"; then error "git branch --show-current failed: nothing written"
    elif ! dirty="$(git -C "$MAIN" status --porcelain)"; then error "git status failed: nothing written"
    elif ! head="$(git -C "$MAIN" rev-parse --verify HEAD)"; then error "git rev-parse HEAD failed: nothing written"
    elif ! base="$(git -C "$MAIN" rev-parse --verify "origin/$BASE")"; then error "git rev-parse origin/$BASE failed: nothing written"
    elif ! tracked="$(git -C "$MAIN" ls-tree "$head" -- "$CONFIG_REL")"; then error "git ls-tree failed: nothing written"
    elif mode="${tracked%% *}" path="${tracked#*$'\t'}" \
        && { [ "$branch" != "$BASE" ] || [ -n "$dirty" ] || [ "$head" != "$base" ] || [ "$path" != "$CONFIG_REL" ] \
            || { [ "$mode" != 100644 ] && [ "$mode" != 100755 ]; } || [ -L "$CONFIG" ] || [ ! -f "$CONFIG" ]; }; then
        # A symbolic link of the config would have its target written, never the file of the commit.
        reason="the main checkout $MAIN is not on $BASE, clean and at origin/$BASE with $CONFIG_REL a regular file of its commit: nothing written"
    elif ! present="$(jq -r '.autopilot.app != null' "$CONFIG")"; then error "cannot read $CONFIG (jq): nothing written"
    elif [ "$present" != false ]; then
        reason="$CONFIG_REL has autopilot.app already — the owner's key stays: nothing written"
    elif ! problems="$(app_problems "$TMP/config.json")"; then error "cannot check the config with the stand: nothing written"
    elif [ -n "$problems" ]; then
        reason="$CONFIG_REL with this stand does not pass the config's check: $(paste -sd ';' - <<<"$problems" | sed 's/;/; /g') — nothing written"
    else
        # The transaction: from the write on, a failure or an interruption (save_interrupted, save_cleanup) undoes it —
        # back to the commit checked above — until origin confirms the push.
        SAVE_HEAD="$head"
        SAVE_STEP=written
        if cat -- "$TMP/config.json" >"$CONFIG" && git -C "$MAIN" commit -q -m "$SAVE_MESSAGE" -- "$CONFIG_REL" \
            && SAVE_STEP=committed && git -C "$MAIN" push -q origin "HEAD:$BASE"; then
            SAVE_STEP=pushed
        elif ! save_undo; then
            error "$CONFIG_REL not written, committed or pushed, and the unfinished save is not undone (above)"
        elif [ "$SAVE_STEP" != pushed ]; then
            error "$CONFIG_REL not written, committed or pushed: the change is undone"
        fi
        if [ "$SAVE_STEP" = pushed ] && ! commit="$(git -C "$MAIN" rev-parse --verify HEAD)"; then
            error "git rev-parse HEAD failed after the push: autopilot.app is written, committed and pushed to $BASE"
        fi
    fi
    # LOCKED turns no only once the release ran: a signal before it leaves the release to the cleanup.
    if ! bash "$QUEUE" merge-lock release "$LOCK_OWNER" >&2; then
        LOCKED=no
        error "merge-lock release $LOCK_OWNER failed"
    fi
    LOCKED=no
    [ "$status" = 0 ] || exit 1
    [ -z "$reason" ] || refused "$reason"
    # The key is saved: a failing jq or stdout now is an error (exit 1) that says so, never another code.
    answer="$(jq -cn --arg commit "$commit" --argjson app "$APP" '{saved: true, commit: $commit, url: $app.url}')" \
        || die "autopilot.app is written, committed and pushed to $BASE ($commit), but the answer could not be made (jq)."
    printf '%s\n' "$answer" \
        || die "autopilot.app is written, committed and pushed to $BASE ($commit), but the answer could not be printed."
}

case "$ACTION" in
    check) cmd_check ;;
    save) cmd_save ;;
esac
