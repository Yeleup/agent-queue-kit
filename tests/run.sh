#!/usr/bin/env bash
# Every check of the kit: shellcheck, then each tests/*-check.sh and tests/*-test.sh. Exit 0 only when all pass.
#
#   tests/run.sh               everything
#   tests/run.sh merge sync    only the scripts whose names contain one of the words (shellcheck always runs)
#
# A script with the header line «# bases: master main» runs once per base branch, with CHECK_BASE set. The caller's
# AGENT_QUEUE_*, TEST_RESULT_* and make settings are cleared first (tests/full.sh records this very run).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
# The caller's queue, recorder and make settings never reach the checks: each one sets what it needs.
unset "${!AGENT_QUEUE_@}" "${!TEST_RESULT_@}" MAKEFLAGS MFLAGS MAKEOVERRIDES MAKELEVEL test_args JS_TEST_FILES
failed=()
run() {
    local name="$1" log status
    shift
    log="$(mktemp)"
    printf '%-26s' "$name"
    "$@" >"$log" 2>&1
    status=$?
    if [ "$status" -eq 0 ]; then
        printf 'ок   %s\n' "$(grep -E 'passed|ок' "$log" | tail -n 1)"
    else
        printf 'FAIL (код %s)\n' "$status"
        grep -E '^(FAIL|not ok)' "$log" | head -n 20 | sed 's/^/    /'
        tail -n 5 "$log" | sed 's/^/    | /'
        failed+=("$name")
    fi
    rm -f "$log"
}
run shellcheck bash tests/shellcheck.sh
for script in tests/*-check.sh tests/*-test.sh; do
    [ -f "$script" ] || continue
    name="$(basename "$script" .sh)"
    if [ "$#" -gt 0 ]; then
        wanted=no
        for word in "$@"; do [[ "$name" != *"$word"* ]] || wanted=yes; done
        [ "$wanted" = yes ] || continue
    fi
    # A script whose header has «# bases: master main» runs once per base branch (CHECK_BASE).
    bases="$(sed -n 's/^# bases: //p' "$script" | head -n 1)"
    if [ -z "$bases" ]; then
        run "$name" bash "$script"
    else
        for base in $bases; do
            run "$name ($base)" env CHECK_BASE="$base" bash "$script"
        done
    fi
done
if [ "${#failed[@]}" -gt 0 ]; then
    echo "не прошли: ${failed[*]}"
    exit 1
fi
echo "все проверки прошли"
