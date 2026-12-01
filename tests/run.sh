#!/usr/bin/env bash
# Every check of the kit: shellcheck, then each tests/*-check.sh and tests/*-test.sh. Exit 0 only when all pass.
#
#   tests/run.sh               everything
#   tests/run.sh merge sync    only the scripts whose names contain one of the words (shellcheck always runs)
#
# A script with the header line «# bases: master main» runs once per base branch, with CHECK_BASE set. The caller's
# AGENT_QUEUE_*, TEST_RESULT_* and make settings are cleared first (tests/full.sh records this very run).
#
# The runs go at the same time, at most KIT_TEST_JOBS of them at once (a whole number from 1; unset or empty: the
# number of processors, nproc; 1: one after another). Each one writes to a log of its own; its lines are printed in the
# order above — shellcheck, the *-check.sh by name, the *-test.sh by name, master before main — as soon as it and every
# run before it have ended, whichever ends first. Each run is a process group of its own: an INT, TERM or HUP to this
# script stops every run still going (TERM to its group) and exits 128 + the signal's number. A run whose process is
# gone without its line (killed from outside) is an error (exit 1, the run named), never a wait forever.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
limit="${KIT_TEST_JOBS:-}"
if [ -z "$limit" ]; then
    limit="$(nproc 2>/dev/null)" || limit=1
fi
if ! [[ "$limit" =~ ^[1-9][0-9]*$ ]]; then
    echo "tests/run.sh: KIT_TEST_JOBS: a whole number from 1 expected, not «$limit»" >&2
    exit 2
fi
# The caller's queue, recorder and make settings never reach the checks: each one sets what it needs.
unset "${!AGENT_QUEUE_@}" "${!TEST_RESULT_@}" MAKEFLAGS MFLAGS MAKEOVERRIDES MAKELEVEL test_args JS_TEST_FILES

# The runs, in the order of their lines: name, script and base branch (empty: no CHECK_BASE).
names=()
scripts=()
bases=()
add() {
    names+=("$1")
    scripts+=("$2")
    bases+=("$3")
}
add shellcheck tests/shellcheck.sh ""
for script in tests/*-check.sh tests/*-test.sh; do
    [ -f "$script" ] || continue
    name="$(basename "$script" .sh)"
    if [ "$#" -gt 0 ]; then
        wanted=no
        for word in "$@"; do [[ "$name" != *"$word"* ]] || wanted=yes; done
        [ "$wanted" = yes ] || continue
    fi
    # A script whose header has «# bases: master main» runs once per base branch (CHECK_BASE).
    script_bases="$(sed -n 's/^# bases: //p' "$script" | head -n 1)"
    if [ -z "$script_bases" ]; then
        add "$name" "$script" ""
    else
        for base in $script_bases; do
            add "$name ($base)" "$script" "$base"
        done
    fi
done

work="$(mktemp -d)" || exit 1
trap 'rm -rf "$work"' EXIT
# Each run writes «<index> <exit code>» here when it ends; this script holds it open both ways, so a read waits for the
# next line and never sees an end of file.
mkfifo "$work/ended" && exec {ended}<>"$work/ended" || exit 1
pids=()
codes=()
failed=()

# start <i>: run <i> in the background, in a process group of its own (job control only while it starts: this
# script's own commands stay in its group), its output to its log, nothing from the terminal. Its end is known by its
# line alone: it is no job of this shell (disown), which so never prints a job's status between the lines.
start() {
    local i="$1"
    set -m
    (
        if [ -n "${bases[i]}" ]; then
            env CHECK_BASE="${bases[i]}" bash "${scripts[i]}" </dev/null >"$work/$i.log" 2>&1 {ended}>&-
        else
            bash "${scripts[i]}" </dev/null >"$work/$i.log" 2>&1 {ended}>&-
        fi
        printf '%s %s\n' "$i" "$?" >&"$ended"
    ) &
    pids[i]=$!
    set +m
    disown "${pids[i]}"
}

# stop <exit code>: TERM to every run still going, then exit.
stop() {
    local i
    trap - INT TERM HUP
    for i in "${!pids[@]}"; do
        [ -n "${codes[i]+set}" ] || kill -TERM -- "-${pids[i]}" 2>/dev/null
    done
    exit "$1"
}
trap 'stop 130' INT
trap 'stop 143' TERM
trap 'stop 129' HUP

# report <i>: the lines of run <i>, as they were when the runs went one after another.
report() {
    local i="$1" log="$work/$1.log"
    printf '%-26s' "${names[i]}"
    if [ "${codes[i]}" -eq 0 ]; then
        printf 'ок   %s\n' "$(grep -E 'passed|ок' "$log" | tail -n 1)"
    else
        printf 'FAIL (код %s)\n' "${codes[i]}"
        grep -E '^(FAIL|not ok)' "$log" | head -n 20 | sed 's/^/    /'
        tail -n 5 "$log" | sed 's/^/    | /'
        failed+=("${names[i]}")
    fi
    rm -f "$log"
}

# gone: the first run started and not ended whose process is gone — it can write its line no more.
gone() {
    local j
    for ((j = 0; j < next; j++)); do
        [ -n "${codes[j]+set}" ] || kill -0 "${pids[j]}" 2>/dev/null || { printf '%s\n' "$j"; return 0; }
    done
    return 1
}

total="${#names[@]}"
next=0
shown=0
running=0
while [ "$shown" -lt "$total" ]; do
    while [ "$running" -lt "$limit" ] && [ "$next" -lt "$total" ]; do
        start "$next"
        next=$((next + 1))
        running=$((running + 1))
    done
    # Every 5 s without a line: a run whose process is gone (killed from outside) would keep this script waiting
    # forever. Its line, when it wrote one before it went, is read first.
    status=0
    read -r -t 5 i code <&"$ended" || status=$?
    if [ "$status" -gt 128 ]; then
        j="$(gone)" || continue
        status=0
        read -r -t 1 i code <&"$ended" || status=$?
        if [ "$status" -gt 128 ]; then
            echo "tests/run.sh: ${names[j]} ended without its line" >&2
            stop 1
        fi
    fi
    if [ "$status" -ne 0 ] || ! [[ "$i" =~ ^[0-9]+$ && "$code" =~ ^[0-9]+$ ]] || [ "$i" -ge "$next" ] || [ -n "${codes[i]+set}" ]; then
        echo "tests/run.sh: a line no run wrote: «${i:-} ${code:-}»" >&2
        stop 1
    fi
    codes[i]="$code"
    running=$((running - 1))
    while [ "$shown" -lt "$total" ] && [ -n "${codes[shown]+set}" ]; do
        report "$shown"
        shown=$((shown + 1))
    done
done
if [ "${#failed[@]}" -gt 0 ]; then
    echo "не прошли: ${failed[*]}"
    exit 1
fi
echo "все проверки прошли"
