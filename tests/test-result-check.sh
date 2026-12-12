#!/usr/bin/env bash
# Check of the test result record (format version 3): reference/test-result.sh, called from the example Makefile of
# docs/test-result.md exactly as the document shows it, and read back by `agent-queue test-result`. Covers a full run, a
# narrowed or skipped JavaScript collection, a filter, a dirty tree, a HEAD that moves during the run, a project
# without JavaScript tests, a custom TEST_RESULT_JS_GLOB, terminal output, failing steps and an unwritable directory;
# then a project with steps of its own (TEST_RESULT_STEPS, TEST_RESULT_FULL_ARGS), and the kit's own tests/full.sh with its
# steps kit and plugin.
#
#   bash tests/test-result-check.sh
#
# A throw-away project in a temporary directory; fake `node` and `php` first in PATH print what node --test and Pest
# print; HOME and AGENT_QUEUE_CACHE_DIR point into the temporary directory.
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" AGENT_QUEUE_CACHE_DIR="$T/cache"
mkdir -p "$HOME" "$T/bin"
RESULTS="$AGENT_QUEUE_CACHE_DIR/test-results"

cat >"$T/bin/node" <<'EOF'
#!/usr/bin/env bash
# Fake node --test [--test-reporter=spec] <files>: one passing test per file, the way node prints it — the spec reporter
# with colours for a terminal or when asked for (--test-reporter=spec, FORCE_COLOR), TAP otherwise. FAKE_JS_EXIT fails
# it, FAKE_JS_NO_TOTALS leaves the totals out.
spec=false colour=false n=0
[ ! -t 1 ] || { spec=true; colour=true; }
[ -z "${FORCE_COLOR:-}" ] || colour=true
for arg in "$@"; do
    case "$arg" in
        --test-reporter=spec) spec=true ;;
        *.mjs | *.js) n=$((n + 1)) ;;
    esac
done
if [ -n "${FAKE_JS_NO_TOTALS:-}" ]; then echo "ok 1 - something"; exit "${FAKE_JS_EXIT:-0}"; fi
if [ -n "${FAKE_JS_CRLF:-}" ]; then printf 'TAP version 13\r\n# tests %s\r\n# pass %s\r\n# fail 0\r\n' "$n" "$n"; exit 0; fi
if [ "$spec" = true ] && [ "$colour" = true ]; then
    printf '\033[34mℹ tests %s\033[39m\n\033[34mℹ pass %s\033[39m\n\033[34mℹ fail %s\033[39m\n' "$n" "$n" "${FAKE_JS_EXIT:-0}"
elif [ "$spec" = true ]; then
    printf 'ℹ tests %s\nℹ pass %s\nℹ fail %s\n' "$n" "$n" "${FAKE_JS_EXIT:-0}"
else
    printf 'TAP version 13\n# tests %s\n# pass %s\n# fail %s\n' "$n" "$n" "${FAKE_JS_EXIT:-0}"
fi
exit "${FAKE_JS_EXIT:-0}"
EOF
cat >"$T/bin/php" <<'EOF'
#!/usr/bin/env bash
# Fake php artisan test <args>: records its arguments NUL-separated, prints Pest's summary — coloured for a terminal or
# with --colors=always. FAKE_PHP_EXIT fails it, FAKE_PHP_COMMIT commits in the middle of the run (HEAD moves),
# FAKE_PHP_NO_SUMMARY leaves the summary out.
printf '%s\0' "$@" >"$FAKE_PHP_ARGS"
colour=false
[ ! -t 1 ] || colour=true
for arg in "$@"; do [ "$arg" != --colors=always ] || colour=true; done
[ -z "${FAKE_PHP_COMMIT:-}" ] || git commit -q --allow-empty -m "moved during the run"
if [ -n "${FAKE_PHP_NO_SUMMARY:-}" ]; then echo "  OK"; exit "${FAKE_PHP_EXIT:-0}"; fi
if [ "$colour" = true ]; then
    printf '  \033[32mTests:\033[39m    10 passed (25 assertions)\n'
else
    printf '  Tests:    10 passed (25 assertions)\n'
fi
exit "${FAKE_PHP_EXIT:-0}"
EOF
chmod +x "$T/bin/node" "$T/bin/php"
export PATH="$T/bin:$PATH" FAKE_PHP_ARGS="$T/php-args"

# The example Makefile, verbatim from the document.
MAKEFILE="$(awk '/^<!-- tested: tests\/test-result-check.sh -->$/ { f = 1; next } f && /^```make$/ { b = 1; next } b && /^```$/ { exit } b' \
    "$KIT_ROOT/docs/test-result.md")"
check "the example Makefile is in docs/test-result.md" contains "$MAKEFILE" "TEST_RESULT_DIR ?="

CONFIG='{"version": 1, "project": "shop", "repo": "acme/shop", "tests": {"full": "make test"},
    "data_rule": "No real data.", "automation": {"name": "shop: очередь агентов", "trigger": "*/5 * * * *"}}'
# project <dir> [js files...]: a committed project with the example Makefile, the recorder and the JS test files.
project() {
    local dir="$1" file
    shift
    new_project "$dir" "$CONFIG"
    printf '%s\n' "$MAKEFILE" >"$dir/Makefile"
    mkdir -p "$dir/docker"
    cp "$KIT_ROOT/reference/test-result.sh" "$dir/docker/test-result.sh"
    for file in "$@"; do
        mkdir -p "$dir/$(dirname "$file")"
        echo "test" >"$dir/$file"
    done
    git -C "$dir" add -A
    git -C "$dir" commit -q -m "tests"
}
P="$T/shop"
project "$P" tests/JavaScript/a.test.mjs tests/JavaScript/b.test.mjs
SHA="$(git -C "$P" rev-parse HEAD)"

# mk <make args...>: make in the project; sets OUT (stdout), ERR and CODE.
mk() {
    CODE=0
    OUT="$(cd "$P" && make --no-print-directory "$@" 2>"$T/err")" || CODE=$?
    ERR="$(cat "$T/err")"
}
count() { find "$RESULTS/${1:-$SHA}" -name '*.json' 2>/dev/null | wc -l; }
# newest [SHA]: the result file written last.
newest() { find "$RESULTS/${1:-$SHA}" -name '*.json' -printf '%T@ %p\n' 2>/dev/null | sort -n | tail -n 1 | cut -d' ' -f2-; }
# field <jq expression>: of the newest result file; step("<name>") is that step of .steps, null when it did not run.
field() { jq -r 'def step($n): first(.steps[]? | select(.name == $n)) // null; '"$1" "$(newest)"; }

echo "# a full run"
mk test TEST_RESULT_DIR=
plain_out="$OUT" plain_code="$CODE"
same 0 "$(count)" "TEST_RESULT_DIR= records nothing"
mk test
same "$plain_out|$plain_code" "$OUT|$CODE" "the same stdout and exit code with and without recording"
same 1 "$(count)" "one file for the run"
same true "$(field '.full and .green and .clean and (.filtered | not)')" "full, green, clean, not filtered"
same "js tests 2, pass 2, fail 0|php Tests: 10 passed (25 assertions)" "$(field '[.steps[] | "\(.name) \(.summary)"] | join("|")')" \
    "the steps in their order, with their summaries"
same "2 2 true" "$(field '"\(.js.files) \(.js.all_files) \(.js.complete)"')" "node got the whole collection"
same "$SHA $SHA $P" "$(field '"\(.sha) \(.head_after) \(.worktree)"')" "sha, head_after and the worktree"
check "every field of format version 3" quiet jq -e '.version == 3 and has("test_args") and has("clean_before") and has("clean_after")
    and has("exit") and has("started_at") and has("finished_at") and (.js | keys) == ["all_files", "complete", "files"]
    and .required == ["php"] and ([.steps[] | keys] | unique) == [["exit", "name", "summary"]] and (has("php") | not)' "$(newest)"
res="$(cd "$P" && bash "$AQ" test-result "$SHA")"
same "$(newest)" "$(jq -r .file <<<"$res")" "agent-queue test-result finds the run in <cache_dir>/test-results"

echo "# runs that are not full or not green"
FAKE_PHP_EXIT=1 mk test TEST_RESULT_DIR=
plain_code="$CODE"
FAKE_PHP_EXIT=1 mk test
same "$plain_code" "$CODE" "a failing PHP step keeps make's exit code"
same "1 1 false" "$(field '"\(.exit) \(step("php").exit) \(.green)"')" "a failing PHP step: exit 1, not green"
FAKE_JS_EXIT=1 mk test
same "1 false false" "$(field '"\(step("js").exit) \(step("php") != null) \(.full)"')" "a failing JS step stops the run: PHP did not run, not full"
mk test test_args="--compact --filter='a b'"
same "true false" "$(field '"\(.filtered) \(.full)"')" "a filter: filtered, not full"
same "--compact --filter='a b'" "$(field .test_args)" "the filter is recorded as given"
mapfile -d '' -t php_args <"$FAKE_PHP_ARGS"
same "4|artisan|test|--compact|--filter=a b" "${#php_args[@]}|$(IFS='|'; printf '%s' "${php_args[*]}")" \
    "and reaches the PHP step with its quoting: --filter=a b is one argument"
mk test JS_TEST_FILES=tests/JavaScript/a.test.mjs
same "0 1 2 false false" "$(field '"\(step("js").exit) \(.js.files) \(.js.all_files) \(.js.complete) \(.full)"')" \
    "a narrowed JS collection passes but is not full"
mk test JS_TEST_FILES=
same "false 0 false" "$(field '"\(step("js") != null) \(.js.files) \(.full)"')" "a skipped JS collection: not full"
FAKE_JS_NO_TOTALS=1 mk test
same "true null false false" "$(field '"\(.js.complete) \(step("js").summary) \(.full) \(.green)"')" \
    "the whole JS collection but no totals from node: not full"
FAKE_PHP_NO_SUMMARY=1 mk test
same "0 0 null true false" "$(field '"\(.exit) \(step("php").exit) \(step("php").summary) \(.full) \(.green)"')" \
    "a passing PHP step without Pest's summary: full but not green"
touch "$P/untracked.txt"
mk test
rm "$P/untracked.txt"
same "false false false" "$(field '"\(.clean_before) \(.clean) \(.full)"')" "an untracked file: not clean, not full"
before="$SHA"
FAKE_PHP_COMMIT=1 mk test
moved="$(git -C "$P" rev-parse HEAD)"
same "false false" "$(jq -r '"\(.clean) \(.full)"' "$(newest "$before")")" "HEAD moved during the run: not clean, not full"
same "$moved" "$(jq -r .head_after "$(newest "$before")")" "head_after names the new HEAD"
git -C "$P" reset -q --hard "$SHA"
CODE=0
ERR="$(cd "$P" && bash "$AQ" test-result "$moved" 2>&1 >/dev/null)" || CODE=$?
check "test-result: a commit with no run at all exits 4" [ "$CODE" = 4 ]
mk test JS_TEST_FILES=tests/JavaScript/a.test.mjs
git -C "$P" commit -q --allow-empty -m narrowed
NARROW="$(git -C "$P" rev-parse HEAD)"
mk test JS_TEST_FILES=tests/JavaScript/a.test.mjs
CODE=0
ERR="$(cd "$P" && bash "$AQ" test-result "$NARROW" 2>&1 >/dev/null)" || CODE=$?
check "test-result refuses a commit with only a narrowed run and says why" \
    eval '[ "$CODE" = 4 ] && contains "$ERR" "JS collection narrowed (1 of 2 files)"'
git -C "$P" reset -q --hard "$SHA"
same 11 "$(count)" "every run kept its own file"
res="$(cd "$P" && bash "$AQ" test-result "$SHA")"
same true "$(jq -r '.full and .green' <<<"$res")" "the full green run is still found among the later ones"

echo "# a terminal, an unwritable directory, a directory with ~"
# term <make args>: make test in a pseudo terminal (script), as a person runs it; prints what the terminal shows.
term() { (cd "$P" && script -qec "make --no-print-directory test $1" /dev/null) 2>/dev/null; }
before="$(count)"
plain_term="$(term 'TEST_RESULT_DIR=')"
rec_term="$(term '')"
check "in a terminal the output is the same with and without recording" [ "$plain_term" = "$rec_term" ]
check "in a terminal node shows its spec reporter with colours, and so does the recorded run" \
    eval 'contains "$rec_term" "$(printf "\033[34mℹ tests 2")" && contains "$plain_term" "$(printf "\033[34mℹ tests 2")"'
check "in a terminal Pest's summary is coloured" contains "$rec_term" "$(printf '\033[32mTests:')"
same "$((before + 1)) tests 2, pass 2, fail 0|Tests: 10 passed (25 assertions)|true" \
    "$(count) $(field 'step("js").summary + "|" + step("php").summary + "|" + (.green | tostring)')" "the terminal run is recorded, colours and CR LF parsed"
mk test TEST_RESULT_DIR=/proc/no-such-dir
check "an unwritable result directory: exit 0, the same output, stderr is one warning line" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$plain_out" ] && [ "$(grep -c "" <<<"$ERR")" = 1 ] && [[ "$ERR" == test-result:* ]]'
mk test TEST_RESULT_DIR=relative/results
check "a relative result directory: nothing in the checkout, one warning line, exit 0" \
    eval '[ "$CODE" = 0 ] && [ ! -e "$P/relative" ] && [ "$(grep -c "" <<<"$ERR")" = 1 ] && [[ "$ERR" == test-result:* ]] && [ -z "$(git -C "$P" status --porcelain)" ]'
FAKE_JS_CRLF=1 mk test
same "tests 2, pass 2, fail 0" "$(field 'step("js").summary')" "CR LF line ends written into the record are parsed"
AGENT_QUEUE_CACHE_DIR="$T/queue  cache" mk test
check "a cache directory with two spaces in a row: the run lands there as written" \
    test -n "$(find "$T/queue  cache/test-results/$SHA" -name '*.json' 2>/dev/null)"
res="$(cd "$P" && AGENT_QUEUE_CACHE_DIR="$T/queue  cache" bash "$AQ" test-result "$SHA" 2>/dev/null || true)"
same true "$(jq -r '.green' <<<"${res:-{\}}")" "and agent-queue test-result finds it there"
before="$({ find "$HOME/cache" -name '*.json' 2>/dev/null || true; } | wc -l)"
# shellcheck disable=SC2088 # a literal ~, as a user may set it
AGENT_QUEUE_CACHE_DIR='~/cache' mk test
check "AGENT_QUEUE_CACHE_DIR=~/cache: the run lands in \$HOME/cache/test-results, the checkout stays clean" \
    eval '[ "$(find "$HOME/cache/test-results/$SHA" -name "*.json" | wc -l)" = $((before + 1)) ] && [ ! -e "$P/~" ] && [ -z "$(git -C "$P" status --porcelain)" ]'
# shellcheck disable=SC2088
res="$(cd "$P" && AGENT_QUEUE_CACHE_DIR='~/cache' bash "$AQ" test-result "$SHA" 2>/dev/null || true)"
same true "$(jq -r '.green' <<<"${res:-{\}}")" "and agent-queue test-result finds it there"

echo "# other layouts"
P="$T/no-js"
project "$P"
SHA="$(git -C "$P" rev-parse HEAD)"
mk test
same "0 0 true true true" "$(field '"\(.js.files) \(.js.all_files) \(.js.complete) \(.full) \(.green)"')" \
    "a project without JavaScript tests: full and green with PHP alone"
P="$T/spec"
project "$P" spec/a.test.js spec/b.test.js spec/c.test.js
SHA="$(git -C "$P" rev-parse HEAD)"
TEST_RESULT_JS_GLOB='spec/*.test.js' mk test JS_TEST_FILES="spec/a.test.js spec/b.test.js spec/c.test.js"
same "3 3 true true" "$(field '"\(.js.files) \(.js.all_files) \(.js.complete) \(.green)"')" "TEST_RESULT_JS_GLOB names another collection"
TEST_RESULT_JS_GLOB='spec/*.test.js' mk test JS_TEST_FILES="spec/a.test.js"
same "1 3 false" "$(field '"\(.js.files) \(.js.all_files) \(.full)"')" "and a narrowed list of it is not full"
unset AGENT_QUEUE_CACHE_DIR
P="$T/defaults"
project "$P" tests/JavaScript/a.test.mjs
SHA="$(git -C "$P" rev-parse HEAD)"
mk test
res="$(cd "$P" && bash "$AQ" test-result "$SHA" 2>/dev/null || true)"
same true "$(jq -r '.green' <<<"${res:-{\}}")" "without AGENT_QUEUE_CACHE_DIR the Makefile's default is the kit's default cache_dir"
export AGENT_QUEUE_CACHE_DIR="$T/cache"

echo "# a project with steps of its own (format 3)"
P="$T/own-steps"
new_project "$P" "$CONFIG"
mkdir -p "$P/docker"
cp "$KIT_ROOT/reference/test-result.sh" "$P/docker/test-result.sh"
git -C "$P" add -A
git -C "$P" commit -q -m recorder
SHA="$(git -C "$P" rev-parse HEAD)"
export TEST_RESULT_STEPS=suite TEST_RESULT_FULL_ARGS="" TEST_RESULT_ARGS=""
# own <exit> [<output>] [<step name>]: one recorded run of a step (default suite) that prints <output> (default: a line,
# a blank line, then «все проверки прошли» with blanks around it) and exits with <exit>; sets CODE (the run's) and ERR.
own() {
    local run output="${2-$'проверка 1\n\n  все   проверки прошли  '}" name="${3:-suite}"
    run="$(mktemp -u -t check-run.XXXXXXXX)"
    CODE=0
    (cd "$P" && bash docker/test-result.sh start "$run" "$RESULTS" && status=0 \
        && { bash docker/test-result.sh step "$run" "$name" sh -c 'printf "%s\n" "$1"; exit "$2"' sh "$output" "$1" >/dev/null || status=$?; } \
        && bash docker/test-result.sh finish "$run" "$status" && exit "$status") 2>"$T/err" || CODE=$?
    ERR="$(cat "$T/err")"
}
# notes <SHA>: agent-queue test-result of the commit; sets NOTES (what it says on stderr about the runs) and CODE.
notes() {
    CODE=0
    (cd "$P" && bash "$AQ" test-result "$1") >/dev/null 2>"$T/err" || CODE=$?
    NOTES="$(cat "$T/err")"
}
own 0
same "3 true true false [\"suite\"] suite|0|все проверки прошли" \
    "$(field '"\(.version) \(.full) \(.green) \(.filtered) \(.required | tojson) " + ([.steps[] | "\(.name)|\(.exit)|\(.summary)"] | join(","))')" \
    "TEST_RESULT_STEPS=suite with full args \"\": full and green, the last non-empty line as the summary, blanks collapsed"
res="$(cd "$P" && bash "$AQ" test-result "$SHA")"
same "$(newest)" "$(jq -r .file <<<"$res")" "agent-queue test-result takes a full green run of format 3"
git -C "$P" commit -q --allow-empty -m next
SHA="$(git -C "$P" rev-parse HEAD)"
own 1
same "1 true false" "$CODE $(field '"\(.full) \(.green)"')" "a failing step: the run's exit code kept, full, not green"
notes "$SHA"
check "test-result names the failing step" contains "$NOTES" "step suite: exit 1"
own 0 ""
same "null false" "$(field '"\(step("suite").summary) \(.green)"')" "a step without output: no summary, not green"
notes "$SHA"
check "test-result says the step has no summary" contains "$NOTES" "no summary of step suite"
TEST_RESULT_STEPS="suite lint" own 0
same "false false" "$(field '"\(.full) \(.green)"')" "a required step that did not run: not full"
notes "$SHA"
check "test-result names the step that did not run" contains "$NOTES" "steps did not run: lint"
TEST_RESULT_ARGS=merge own 0
same "true false merge" "$(field '"\(.filtered) \(.full) \(.test_args)"')" "args other than TEST_RESULT_FULL_ARGS: filtered"
TEST_RESULT_STEPS=$'suite\nlint' own 0
same "[\"suite\",\"lint\"] false" "$(field '"\(.required | tojson) \(.full)"')" "required steps on two lines: both required, lint missing, not full"
TEST_RESULT_STEPS=$' \n\t' own 0
same "[] false false" "$(field '"\(.required | tojson) \(.full) \(.green)"')" "required steps of blanks only: no requirement met, not full"
notes "$SHA"
check "test-result says there are no required steps" contains "$NOTES" "no required steps (TEST_RESULT_STEPS)"
TEST_RESULT_STEPS='' own 0
same "[] false" "$(field '"\(.required | tojson) \(.full)"')" "TEST_RESULT_STEPS set but empty: not the default php, no requirement met, not full"
TEST_RESULT_STEPS="suite Bad/x" own 0
same "false" "$(field .full)" "a required name that cannot be a step: not full"
own 0 "x" Bad/name
check "a step name that cannot be a file name: the step runs, one warning, nothing of it recorded" \
    eval '[ "$CODE" = 0 ] && [ "$(grep -c "" <<<"$ERR")" = 1 ] && contains "$ERR" "runs unrecorded"'
same "[] false false" "$(field '"\(.steps | tojson) \(.full) \(.green)"')" "and a run without any recorded step is not full"
notes "$SHA"
check "test-result: no step ran" contains "$NOTES" "no step ran"
# The list of steps cannot be written (other notes can), with errexit exported to the recorder: the step still runs.
run="$(mktemp -u -t check-run.XXXXXXXX)"
OUT="$(cd "$P" && export SHELLOPTS && set -o errexit && code=0 && bash docker/test-result.sh start "$run" "$RESULTS" \
    && : >"$run/steps" && chmod 000 "$run/steps" \
    && { bash docker/test-result.sh step "$run" suite sh -c 'echo "все проверки прошли"; exit 3' || code=$?; } \
    && chmod 600 "$run/steps" && bash docker/test-result.sh finish "$run" "$code" && echo "finish ok, step exit $code")" || true
check "errexit exported and the list of steps unwritable: the step runs, its output and exit code kept, the run not full" \
    eval 'contains "$OUT" "все проверки прошли" && contains "$OUT" "finish ok, step exit 3" && [ "$(field "[.full, .exit, .steps] | tojson")" = "[false,3,[]]" ]'
# The caller's exported shell options reach the test command unchanged, recorded or not: errexit stops it at `false`.
opts_step() {
    (cd "$P" && export SHELLOPTS && set -o errexit -o pipefail && bash docker/test-result.sh step "$1" suite bash -c 'false; echo after-false') \
        2>/dev/null || echo "exit $?"
}
direct="$(cd "$P" && export SHELLOPTS && set -o errexit -o pipefail && bash -c 'false; echo after-false' || echo "exit $?")"
run="$(mktemp -u -t check-run.XXXXXXXX)"
(cd "$P" && bash docker/test-result.sh start "$run" "$RESULTS")
recorded="$(opts_step "$run")"
(cd "$P" && bash docker/test-result.sh finish "$run" 1)
unrecorded="$(opts_step "$T/no-such-run")"
same "exit 1|exit 1|exit 1" "$direct|$recorded|$unrecorded" \
    "SHELLOPTS=errexit:pipefail exported: the command stops at false directly, in a recorded step and in an unrecorded one"
run="$(mktemp -u -t check-run.XXXXXXXX)"
(cd "$P" && bash docker/test-result.sh start "$run" "$RESULTS")
out="$(cd "$P" && set +u && export SHELLOPTS && bash docker/test-result.sh step "$run" suite bash -c 'echo "${NO_SUCH_VARIABLE}set-u-off"' 2>&1)"
# Finished as failed: a green run here would count for the files below.
(cd "$P" && bash docker/test-result.sh finish "$run" 1)
same "set-u-off" "$out" "SHELLOPTS without nounset exported: the recorder's own nounset does not reach the command"
# A step that is a bash builtin runs as bash runs it, recorded or not.
run="$(mktemp -u -t check-run.XXXXXXXX)"
(cd "$P" && bash docker/test-result.sh start "$run" "$RESULTS")
recorded="$(cd "$P" && bash docker/test-result.sh step "$run" suite eval 'printf "%s\n" "builtin ran"' 2>&1; echo "exit $?")"
(cd "$P" && bash docker/test-result.sh finish "$run" 1)
unrecorded="$(cd "$P" && bash docker/test-result.sh step "$T/no-such-run" suite eval 'printf "%s\n" "builtin ran"' 2>&1; echo "exit $?")"
same "builtin ran exit 0|builtin ran exit 0" "$(tr '\n' ' ' <<<"$recorded" | sed 's/ $//')|$(tr '\n' ' ' <<<"$unrecorded" | sed 's/ $//')" \
    "a builtin as the step (eval): it runs and exits 0, recorded and unrecorded"
# Files the recorder never writes: agent-queue test-result reads them without failing and does not count them.
jq -n --arg sha "$SHA" '{version: 3, sha: $sha, filtered: false, clean: true, js: {files: 0, all_files: 0, complete: true},
    required: [], steps: [], exit: 0, full: true, green: true, finished_at: "2026-10-27T00:00:00Z"}' >"$RESULTS/$SHA/forged-1.json"
jq -n --arg sha "$SHA" '{version: 3, sha: $sha, filtered: false, clean: true, js: {files: 0, all_files: 0, complete: true},
    required: ["suite"], steps: "suite", exit: 0, full: true, green: true, finished_at: "2026-10-27T00:00:01Z"}' >"$RESULTS/$SHA/forged-2.json"
jq -n --arg sha "$SHA" '{version: 3, sha: $sha, filtered: false, clean: true, js: {files: 0, all_files: 0, complete: true},
    required: ["suite"], steps: [{name: "suite", exit: 1, summary: "x"}], exit: 0, full: true, green: true,
    finished_at: "2026-10-27T00:00:02Z"}' >"$RESULTS/$SHA/forged-3.json"
notes "$SHA"
check "test-result: format 3 «full green» without required steps, with steps that are not a list or a failed step does not count (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && contains "$NOTES" "forged-1.json: no step ran, no required steps" && contains "$NOTES" "forged-2.json: no step ran, steps did not run: suite" && contains "$NOTES" "forged-3.json: step suite: exit 1"'
unset TEST_RESULT_STEPS TEST_RESULT_FULL_ARGS TEST_RESULT_ARGS

echo "# the kit's own tests/full.sh"
# A copy of the kit with its own queue's config and stand-ins of tests/run.sh (the real one would run this check again)
# and tests/plugin.sh (the real one needs the Orca CLI). Each stand-in fails (exit 7) when the recorder's settings
# reach it, since the checks run the recorder themselves; the plugin's notes in FAKE_PLUGIN_MARK, outside the copy, that
# it ran.
P="$T/kit-copy"
new_project "$P" '{"version": 1, "project": "agent-queue-kit", "repo": "acme/agent-queue-kit",
    "tests": {"full": "tests/full.sh", "recorder": "reference/test-result.sh"}, "data_rule": "No real data.",
    "automation": {"name": "agent-queue-kit: очередь агентов", "trigger": "*/5 * * * *"}}'
mkdir -p "$P/bin" "$P/lib" "$P/tests" "$P/reference"
cp "$KIT_ROOT/bin/agent-queue" "$P/bin/"
cp "$KIT_ROOT"/lib/*.sh "$P/lib/"
cp "$KIT_ROOT/reference/test-result.sh" "$P/reference/"
cp "$KIT_ROOT/tests/full.sh" "$P/tests/"
printf '#!/usr/bin/env bash\n[ -z "${TEST_RESULT_STEPS+x}${TEST_RESULT_ARGS+x}${TEST_RESULT_FULL_ARGS+x}${TEST_RESULT_JS_GLOB+x}" ] || exit 7\necho "shellcheck  ок"\necho "все проверки прошли"\nexit "${FAKE_RUN_EXIT:-0}"\n' >"$P/tests/run.sh"
printf '#!/usr/bin/env bash\n[ -z "${TEST_RESULT_STEPS+x}${TEST_RESULT_ARGS+x}${TEST_RESULT_FULL_ARGS+x}${TEST_RESULT_JS_GLOB+x}" ] || exit 7\necho ran >>"${FAKE_PLUGIN_MARK:-/dev/null}"\necho "ok   check: ok"\necho "24 passed, 0 failed"\nexit "${FAKE_PLUGIN_EXIT:-0}"\n' >"$P/tests/plugin.sh"
git -C "$P" add -A
git -C "$P" commit -q -m kit
SHA="$(git -C "$P" rev-parse HEAD)"
export FAKE_PLUGIN_MARK="$T/plugin-ran"
full_sh() {
    CODE=0
    rm -f "$FAKE_PLUGIN_MARK"
    (cd "$T" && bash "$P/tests/full.sh" "$@") >/dev/null 2>"$T/err" || CODE=$?
    ERR="$(cat "$T/err")"
    PLUGIN_RAN="$(if [ -e "$FAKE_PLUGIN_MARK" ]; then echo plugin-ran; else echo no-plugin; fi)"
}
STEPS='[.steps[] | "\(.name)|\(.exit)|\(.summary)"] | join(",")'
full_sh
same "0 3 true true \"\" [\"kit\",\"plugin\"] kit|0|все проверки прошли,plugin|0|24 passed, 0 failed" \
    "$CODE $(field '"\(.version) \(.full) \(.green) \(.test_args | tojson) \(.required | tojson) " + ('"$STEPS"')')" \
    "tests/full.sh from another directory: a full green run of the steps kit and plugin in the queue's cache"
res="$(cd "$P" && bash "$AQ" test-result "$SHA" 2>/dev/null || true)"
same "$(newest)" "$(jq -r '.file // empty' <<<"${res:-{\}}")" "agent-queue test-result takes it"
TEST_RESULT_JS_GLOB='*' TEST_RESULT_STEPS=php TEST_RESULT_FULL_ARGS=--compact TEST_RESULT_ARGS=x full_sh
same "0 true [\"kit\",\"plugin\"] 0 \"\"" "$CODE $(field '"\(.green) \(.required | tojson) \(.js.all_files) \(.test_args | tojson)"')" \
    "the caller's TEST_RESULT_* change neither the record of tests/full.sh nor reach its checks"
full_sh merge
same "0 true false merge kit no-plugin" "$CODE $(field '"\(.filtered) \(.full) \(.test_args) \([.steps[].name] | join(","))"') $PLUGIN_RAN" \
    "tests/full.sh <word>: filtered; the step plugin, whose name has no such word, does not run"
full_sh plug
same "0 true false kit,plugin plugin-ran" "$CODE $(field '"\(.filtered) \(.full) \([.steps[].name] | join(","))"') $PLUGIN_RAN" \
    "tests/full.sh plug: filtered, with the step plugin"
FAKE_RUN_EXIT=1 full_sh
same "1 false kit|1|все проверки прошли,plugin|0|24 passed, 0 failed" "$CODE $(field .green) $(field "$STEPS")" \
    "failing checks: their exit code, not green; the step plugin still runs"
FAKE_PLUGIN_EXIT=3 full_sh
same "3 false true 3 kit|0|все проверки прошли,plugin|3|24 passed, 0 failed" \
    "$CODE $(field .green) $(field .full) $(field .exit) $(field "$STEPS")" \
    "failing plugin tests: their exit code, a full run that is not green"
res="$(cd "$P" && bash "$AQ" test-result "$SHA" 2>/dev/null || true)"
check "agent-queue test-result never takes that run: it answers with an earlier full green one" \
    eval '[ -n "$(jq -r ".file // empty" <<<"${res:-{\}}")" ] && [ "$(jq -r ".file // empty" <<<"${res:-{\}}")" != "$(newest)" ]'
FAKE_RUN_EXIT=1 FAKE_PLUGIN_EXIT=3 full_sh
same "1 false" "$CODE $(field .green)" "both steps failing: the exit code of the first, kit"
# A full run in which the step plugin did not run is no full run: the recorder requires both steps.
sed -i 's/^if \[ "\$plugin" = yes \]; then bash reference/if false; then bash reference/' "$P/tests/full.sh"
full_sh
same "0 false false plugin-less" "$CODE $(field .full) $(field .green) $(field 'if [.steps[].name] == ["kit"] then "plugin-less" else "plugin ran" end')" \
    "a run without the step plugin: not full, not green"
git -C "$P" checkout -q -- tests/full.sh
before="$(count)"
TEST_RESULT_DIR='' full_sh
same "0 $before plugin-ran" "$CODE $(count) $PLUGIN_RAN" "TEST_RESULT_DIR=: both steps run, nothing recorded"
TEST_RESULT_DIR='' FAKE_PLUGIN_EXIT=3 full_sh
same "3 $before" "$CODE $(count)" "TEST_RESULT_DIR=: failing plugin tests give their exit code, nothing recorded"
TEST_RESULT_DIR='' FAKE_RUN_EXIT=1 full_sh
same "1 plugin-ran" "$CODE $PLUGIN_RAN" "TEST_RESULT_DIR=: failing checks give their exit code; the step plugin still runs"
TEST_RESULT_DIR='' full_sh merge
same "0 no-plugin" "$CODE $PLUGIN_RAN" "TEST_RESULT_DIR=, tests/full.sh <word>: the step plugin runs only for its word"
rm "$P/.agent-queue/config.json"
full_sh
same "0 $before plugin-ran" "$CODE $(count) $PLUGIN_RAN" "no config of the queue: both steps run, nothing recorded"
FAKE_PLUGIN_EXIT=3 full_sh
same "3 $before" "$CODE $(count)" "no config of the queue: failing plugin tests give their exit code"

echo "# tests/run.sh clears the caller's settings for the checks"
mkdir -p "$T/run-sh/tests"
cp "$KIT_ROOT/tests/run.sh" "$T/run-sh/tests/"
printf '#!/usr/bin/env bash\necho "shellcheck: ок"\n' >"$T/run-sh/tests/shellcheck.sh"
cat >"$T/run-sh/tests/env-check.sh" <<'EOF'
#!/usr/bin/env bash
for name in AGENT_QUEUE_CACHE_DIR AGENT_QUEUE_STALE_HOURS TEST_RESULT_STEPS TEST_RESULT_DIR TEST_RESULT_JS_GLOB MAKEFLAGS test_args JS_TEST_FILES; do
    [ -z "${!name+x}" ] || { echo "FAIL $name reached the check"; exit 1; }
done
echo "1 passed, 0 failed"
EOF
CODE=0
OUT="$(AGENT_QUEUE_CACHE_DIR=/elsewhere AGENT_QUEUE_STALE_HOURS=1 TEST_RESULT_STEPS=kit TEST_RESULT_DIR=/elsewhere TEST_RESULT_JS_GLOB='*' \
    MAKEFLAGS='TEST_RESULT_DIR=/elsewhere' test_args=--filter=x JS_TEST_FILES=a.mjs bash "$T/run-sh/tests/run.sh" 2>&1)" || CODE=$?
check "AGENT_QUEUE_*, TEST_RESULT_* and make settings of the caller do not reach a check (exit $CODE: $(tail -n 3 <<<"$OUT" | tr '\n' ' '))" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "все проверки прошли"'

echo "# a commit older than the recorder"
P="$T/old"
new_project "$P" "$CONFIG"
OLD="$(git -C "$P" rev-parse HEAD)"
CODE=0
# shellcheck disable=SC2034 # read by the eval in check
ERR="$(cd "$P" && bash "$AQ" test-result "$OLD" 2>&1 >/dev/null)" || CODE=$?
check "test-result: exit 4 and a hint to rebase for a commit without docker/test-result.sh" \
    eval '[ "$CODE" = 4 ] && contains "$ERR" "has no docker/test-result.sh" && contains "$ERR" "rebase onto origin/master"'

finish
