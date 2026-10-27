# shellcheck shell=bash
# Shared helpers of the kit's check scripts: results, a throw-away project with a config, and runs of the command.
#
#   check <name> <command...>          ok when the command succeeds (quiet, not and contains help to write one)
#   same <expected> <actual> <name>    ok when both are equal
#   run_aq <args...>                   bin/agent-queue in the current directory; sets OUT, ERR, CODE
#   new_project <dir> [<config json>]  a git repository with an `origin` and the config (none for an empty argument)
#   finish                             the summary line; exit 1 when a check failed

KIT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
AQ="$KIT_ROOT/bin/agent-queue"
PASSED=0
FAILED=0

ok() {
    PASSED=$((PASSED + 1))
    printf 'ok   %s\n' "$*"
}
bad() {
    FAILED=$((FAILED + 1))
    printf 'FAIL %s\n' "$*"
}
check() {
    local name="$1"
    shift
    if "$@"; then ok "$name"; else bad "$name"; fi
}
same() {
    if [ "$1" = "$2" ]; then
        ok "$3"
    else
        bad "$3 (expected «$1», got «$2»)"
    fi
}
contains() { [[ "$1" == *"$2"* ]]; }
quiet() { "$@" >/dev/null; }
not() { ! "$@"; }

# Read by the scripts that source this file.
# shellcheck disable=SC2034
OUT="" ERR="" CODE=0
# shellcheck disable=SC2034
run_aq() {
    local out err
    out="$(mktemp)"
    err="$(mktemp)"
    CODE=0
    bash "$AQ" "$@" >"$out" 2>"$err" || CODE=$?
    OUT="$(cat "$out")"
    ERR="$(cat "$err")"
    rm -f "$out" "$err"
}

# The caller's queue, recorder and make settings never reach the checks: each one sets what it needs.
unset "${!AGENT_QUEUE_@}" "${!TEST_RESULT_@}" MAKEFLAGS MFLAGS MAKEOVERRIDES MAKELEVEL test_args JS_TEST_FILES
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=check GIT_AUTHOR_EMAIL=check@example.com
export GIT_COMMITTER_NAME=check GIT_COMMITTER_EMAIL=check@example.com

new_project() {
    local dir="$1" config="${2-}"
    git init -q -b master --bare "$dir.origin.git"
    git init -q -b master "$dir"
    git -C "$dir" remote add origin "$dir.origin.git"
    printf 'project\n' >"$dir/README.md"
    if [ -n "$config" ]; then
        mkdir -p "$dir/.agent-queue"
        printf '%s\n' "$config" >"$dir/.agent-queue/config.json"
    fi
    git -C "$dir" add -A
    git -C "$dir" commit -q -m init
    git -C "$dir" push -q origin master
}

finish() {
    printf '%s passed, %s failed\n' "$PASSED" "$FAILED"
    [ "$FAILED" -eq 0 ]
}
