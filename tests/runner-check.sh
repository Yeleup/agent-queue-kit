#!/usr/bin/env bash
# Check of tests/run.sh itself: a copy of it in a throw-away kit whose shellcheck and checks are fakes. The fakes note
# when they start and end and how many go at once; one waits for the runs named after it, so that they end in the
# order opposite to their lines. The lines and their order are those of the runs one after another — shellcheck first,
# every *-check.sh by name, then every *-test.sh by name (wb-check before wa-test, which a single sort would put
# first), master before main for a script with «# bases: master main» —, whichever run ends first; a failed run gives
# FAIL with its code and exit 1; at most KIT_TEST_JOBS runs go at once (unset or empty: nproc; 1: one after another);
# another value is refused before anything runs; the words choose the scripts, shellcheck always runs; a run whose
# process is gone without its line is an error within seconds; a TERM stops every run still going; nothing of the runs
# is left in TMPDIR.
#
#   bash tests/runner-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake"
R="$T/kit"
mkdir -p "$HOME" "$R/tests" "$T/tmp"
cp "$KIT_ROOT/tests/run.sh" "$R/tests/"

# The fake check: fake.sh <name> [<run that ends first>...]. <name> gets « (<base>)» under CHECK_BASE. FAKE_HOLD=<n>:
# it waits until <n> fakes have gone at once; FAKE_CHAIN set: until the runs named have ended (up to 15 s each);
# FAKE_SLEEP: then it sleeps that long; FAKE_FAIL «|<name>|…»: it fails with code 3; FAKE_KILL «|<name>|…»: it kills
# the process of tests/run.sh that waits for it (its parent), which then can write no line for it.
cat >"$T/fake.sh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
name="$1${CHECK_BASE:+ ($CHECK_BASE)}"
shift
# Its notes are written and read under the lock only, each file replaced whole: a fake that reads while another
# writes never sees a half-written number.
exec 8>>"$FAKE/lock"
put() { echo "$2" >"$FAKE/$1.new" && mv "$FAKE/$1.new" "$FAKE/$1"; }
get() { cat "$FAKE/$1" 2>/dev/null || echo 0; }
flock 8
now=$(($(get now) + 1))
put now "$now"
[ "$now" -le "$(get max)" ] || put max "$now"
echo "start $name" >>"$FAKE/events"
echo "$$" >>"$FAKE/pids"
flock -u 8
[[ "${FAKE_KILL:-}" != *"|$name|"* ]] || kill -KILL "$PPID"
if [ -n "${FAKE_HOLD:-}" ]; then
    for _ in $(seq 150); do
        flock 8
        max="$(get max)"
        flock -u 8
        [ "$max" -lt "$FAKE_HOLD" ] || break
        sleep 0.1
    done
fi
if [ -n "${FAKE_CHAIN:-}" ]; then
    for other in "$@"; do
        for _ in $(seq 150); do
            flock 8
            ended=no
            ! grep -qxF "end $other" "$FAKE/events" || ended=yes
            flock -u 8
            [ "$ended" = no ] || break
            sleep 0.1
        done
    done
fi
sleep "${FAKE_SLEEP:-0}" &
flock 8
echo "$!" >>"$FAKE/pids"
flock -u 8
wait
flock 8
put now $(($(get now) - 1))
echo "end $name" >>"$FAKE/events"
flock -u 8
if [[ "${FAKE_FAIL:-}" == *"|$name|"* ]]; then
    echo "FAIL $name: something broke"
    echo "$name: 0 passed, 1 failed"
    exit 3
fi
echo "$name: 1 passed, 0 failed"
EOF
fake() { printf 'exec bash %q' "$T/fake.sh"; printf ' %q' "$@"; printf '\n'; }
fake shellcheck a-check "b-check (master)" "b-check (main)" wb-check wa-test >"$R/tests/shellcheck.sh"
fake a-check "b-check (master)" "b-check (main)" wb-check wa-test >"$R/tests/a-check.sh"
{
    echo "# bases: master main"
    echo 'if [ "$CHECK_BASE" = master ]; then'
    fake b-check "b-check (main)" wb-check wa-test
    echo 'fi'
    fake b-check wb-check wa-test
} >"$R/tests/b-check.sh"
chmod +x "$R"/tests/*.sh
fake wb-check wa-test >"$R/tests/wb-check.sh"
fake wa-test >"$R/tests/wa-test.sh"
fake helper >"$R/tests/helper.sh"

ORDER=(shellcheck a-check "b-check (master)" "b-check (main)" wb-check wa-test)
# run_sh <env assignment>... [-- <word>...]: the copy of tests/run.sh (KIT_TEST_JOBS unset unless assigned), the
# fakes' notes reset; sets OUT (stdout and stderr) and CODE.
run_sh() {
    local env=() words=()
    while [ "$#" -gt 0 ] && [ "$1" != -- ]; do env+=("$1"); shift; done
    [ "$#" -eq 0 ] || { shift; words=("$@"); }
    rm -rf "$FAKE"
    mkdir -p "$FAKE"
    CODE=0
    OUT="$(env -u KIT_TEST_JOBS TMPDIR="$T/tmp" "${env[@]}" bash "$R/tests/run.sh" "${words[@]}" 2>&1)" || CODE=$?
}
# expected [<failed name>...]: the lines of a run of every fake, those named failed.
expected() {
    local name bad one failed=()
    for name in "${ORDER[@]}"; do
        printf '%-26s' "$name"
        bad=no
        for one in "$@"; do [ "$one" != "$name" ] || bad=yes; done
        if [ "$bad" = yes ]; then
            printf 'FAIL (код 3)\n    FAIL %s: something broke\n    | FAIL %s: something broke\n    | %s: 0 passed, 1 failed\n' \
                "$name" "$name" "$name"
            failed+=("$name")
        else
            printf 'ок   %s: 1 passed, 0 failed\n' "$name"
        fi
    done
    if [ "${#failed[@]}" -gt 0 ]; then echo "не прошли: ${failed[*]}"; else echo "все проверки прошли"; fi
}
events() { grep "^$1 " "$FAKE/events" | cut -d' ' -f2- | paste -sd'|' -; }
# started: the runs that started, sorted (they note their start in any order).
started() { grep '^start ' "$FAKE/events" | cut -d' ' -f2- | sort | paste -sd'|' -; }
sorted() { printf '%s\n' "$@" | sort | paste -sd'|' -; }
max() { cat "$FAKE/max"; }
tmp_clean() { [ -z "$(ls -A "$T/tmp")" ]; }
# alive: a process of a fake run (a fake or its sleep) is still there.
alive() {
    local p
    while IFS= read -r p; do ! kill -0 "$p" 2>/dev/null || return 0; done <"$FAKE/pids"
    return 1
}
REVERSED="$(printf '%s\n' "${ORDER[@]}" | tac | paste -sd'|' -)"

echo "# every run at once: the lines in their order, whichever ends first"
run_sh KIT_TEST_JOBS=8 FAKE_CHAIN=1 FAKE_HOLD=6
same "$(expected)" "$OUT" "the lines: shellcheck, the checks by name, the tests by name, master before main"
same 0 "$CODE" "every run passed: exit 0"
same "$REVERSED" "$(events end)" "the runs ended in the opposite order"
same 6 "$(max)" "all six runs went at once"
check "nothing of the runs left in TMPDIR" tmp_clean
check "a script that is no *-check.sh or *-test.sh does not run" not grep -q helper "$FAKE/events"

echo "# failed runs"
run_sh KIT_TEST_JOBS=8 FAKE_CHAIN=1 FAKE_HOLD=6 "FAKE_FAIL=|b-check (main)|wb-check|"
same "$(expected "b-check (main)" wb-check)" "$OUT" "FAIL with the code and the log's lines, in their order; «не прошли» names both"
same 1 "$CODE" "a failed run: exit 1"
same "$REVERSED" "$(events end)" "the failed runs too ended in the opposite order"

echo "# KIT_TEST_JOBS=2: at most two at once"
run_sh KIT_TEST_JOBS=2 FAKE_HOLD=2 FAKE_SLEEP=0.2
same "$(expected)" "$OUT" "KIT_TEST_JOBS=2: the same lines in the same order"
same 0 "$CODE" "KIT_TEST_JOBS=2: exit 0"
same 2 "$(max)" "KIT_TEST_JOBS=2: two at once, never more"
same "$(sorted "${ORDER[@]}")" "$(started)" "KIT_TEST_JOBS=2: every run started"

echo "# KIT_TEST_JOBS=1: one after another"
run_sh KIT_TEST_JOBS=1 FAKE_SLEEP=0.1
same "$(expected)" "$OUT" "KIT_TEST_JOBS=1: the same lines in the same order"
same 1 "$(max)" "KIT_TEST_JOBS=1: one at a time"
same "$(for name in "${ORDER[@]}"; do printf 'start %s\nend %s\n' "$name" "$name"; done)" "$(cat "$FAKE/events")" \
    "KIT_TEST_JOBS=1: each run ends before the next starts"

CPUS="$(nproc)"
HOLD=$((CPUS < 6 ? CPUS : 6))
echo "# KIT_TEST_JOBS unset or empty: nproc ($CPUS) at once"
run_sh FAKE_HOLD="$HOLD" FAKE_SLEEP=0.2
same "$(expected)" "$OUT" "unset: the same lines in the same order"
same "$HOLD" "$(max)" "unset: as many at once as nproc allows (six runs, nproc $CPUS)"
run_sh KIT_TEST_JOBS= FAKE_HOLD="$HOLD" FAKE_SLEEP=0.2
same "$(expected)" "$OUT" "empty: the same lines in the same order"
same "$HOLD" "$(max)" "empty: as many at once as nproc allows (six runs, nproc $CPUS)"

echo "# another KIT_TEST_JOBS: refused, nothing runs"
for value in 0 -1 abc 2x " 2" 1.5 02; do
    run_sh KIT_TEST_JOBS="$value"
    check "KIT_TEST_JOBS=«$value»: exit 2 naming the variable, nothing ran (exit $CODE: $OUT)" \
        eval '[ "$CODE" = 2 ] && contains "$OUT" "KIT_TEST_JOBS" && [ ! -e "$FAKE/events" ] && tmp_clean'
done

echo "# words choose the scripts, shellcheck always runs"
run_sh KIT_TEST_JOBS=8 -- a-c wa
same "$(printf '%-26s%s\n' shellcheck "ок   shellcheck: 1 passed, 0 failed" a-check "ок   a-check: 1 passed, 0 failed" \
    wa-test "ок   wa-test: 1 passed, 0 failed")"$'\n'"все проверки прошли" "$OUT" "words a-c wa: shellcheck, a-check, wa-test"
same "$(sorted shellcheck a-check wa-test)" "$(started)" "words a-c wa: only these ran"
run_sh KIT_TEST_JOBS=8 -- b-
same "$(printf '%-26s%s\n' shellcheck "ок   shellcheck: 1 passed, 0 failed" "b-check (master)" "ок   b-check (master): 1 passed, 0 failed" \
    "b-check (main)" "ок   b-check (main): 1 passed, 0 failed" wb-check "ок   wb-check: 1 passed, 0 failed")"$'\n'"все проверки прошли" \
    "$OUT" "word b-: shellcheck, b-check for master and main, wb-check"
same "$(sorted shellcheck "b-check (master)" "b-check (main)" wb-check)" "$(started)" "word b-: only these ran"
run_sh KIT_TEST_JOBS=8 -- nothing
same "$(printf '%-26s%s\n' shellcheck "ок   shellcheck: 1 passed, 0 failed")"$'\n'"все проверки прошли" "$OUT" \
    "a word no script has: shellcheck alone"
same shellcheck "$(events start)" "a word no script has: nothing else ran"

echo "# a run whose process is gone without its line: an error, not a wait forever"
started_at=$SECONDS
run_sh KIT_TEST_JOBS=8 FAKE_SLEEP=0.3 "FAKE_KILL=|wb-check|"
check "exit 1 within seconds, the run named (exit $CODE after $((SECONDS - started_at)) s: $(tail -n 1 <<<"$OUT"))" \
    eval '[ "$CODE" = 1 ] && [ $((SECONDS - started_at)) -lt 30 ] && [ "$(tail -n 1 <<<"$OUT")" = "tests/run.sh: wb-check ended without its line" ]'
same "$(expected | head -n 4)" "$(head -n 4 <<<"$OUT")" "the lines of the runs before it are printed"
check "nothing after them but the error" eval '[ "$(wc -l <<<"$OUT")" = 5 ]'
for _ in $(seq 50); do alive || break; sleep 0.1; done
check "no run and no process of a run is left" not alive
check "nothing of the runs left in TMPDIR" tmp_clean

echo "# a TERM stops every run still going"
rm -rf "$FAKE"
mkdir -p "$FAKE"
env -u KIT_TEST_JOBS TMPDIR="$T/tmp" KIT_TEST_JOBS=8 FAKE_SLEEP=60 bash "$R/tests/run.sh" >"$T/term.out" 2>&1 &
pid=$!
for _ in $(seq 150); do [ "$(grep -c '^start ' "$FAKE/events" 2>/dev/null)" != 6 ] || break; sleep 0.1; done
same 6 "$(grep -c '^start ' "$FAKE/events")" "six runs started"
kill -TERM "$pid"
CODE=0
wait "$pid" || CODE=$?
same 143 "$CODE" "TERM: exit 143"
for _ in $(seq 50); do alive || break; sleep 0.1; done
check "TERM: no run and no process of a run is left" not alive
check "TERM: no run ended on its own" not grep -q '^end ' "$FAKE/events"
check "TERM: nothing of the runs left in TMPDIR" tmp_clean

finish
