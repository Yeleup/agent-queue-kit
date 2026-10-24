#!/usr/bin/env bash
# Check of the test result record (format version 2): reference/test-result.sh, called from the example Makefile of
# docs/test-result.md exactly as the document shows it, and read back by `agent-queue test-result`. Covers a full run, a
# narrowed or skipped JavaScript collection, a filter, a dirty tree, a HEAD that moves during the run, a project
# without JavaScript tests, a custom TEST_RESULT_JS_GLOB, terminal output, failing steps and an unwritable directory.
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
# field <jq expression>: of the newest result file.
field() { jq -r "$1" "$(newest)"; }

echo "# a full run"
mk test TEST_RESULT_DIR=
plain_out="$OUT" plain_code="$CODE"
same 0 "$(count)" "TEST_RESULT_DIR= records nothing"
mk test
same "$plain_out|$plain_code" "$OUT|$CODE" "the same stdout and exit code with and without recording"
same 1 "$(count)" "one file for the run"
same true "$(field '.full and .green and .clean and (.filtered | not)')" "full, green, clean, not filtered"
same "tests 2, pass 2, fail 0|Tests: 10 passed (25 assertions)" "$(field '.js.summary + "|" + .php.summary')" "the summaries"
same "2 2 true" "$(field '"\(.js.files) \(.js.all_files) \(.js.complete)"')" "node got the whole collection"
same "$SHA $SHA $P" "$(field '"\(.sha) \(.head_after) \(.worktree)"')" "sha, head_after and the worktree"
check "every field of format version 2" quiet jq -e '.version == 2 and has("test_args") and has("clean_before") and has("clean_after")
    and has("exit") and has("started_at") and has("finished_at") and (.js | has("ran") and has("exit")) and (.php | has("ran") and has("exit"))' "$(newest)"
res="$(cd "$P" && bash "$AQ" test-result "$SHA")"
same "$(newest)" "$(jq -r .file <<<"$res")" "agent-queue test-result finds the run in <cache_dir>/test-results"

echo "# runs that are not full or not green"
FAKE_PHP_EXIT=1 mk test TEST_RESULT_DIR=
plain_code="$CODE"
FAKE_PHP_EXIT=1 mk test
same "$plain_code" "$CODE" "a failing PHP step keeps make's exit code"
same "1 1 false" "$(field '"\(.exit) \(.php.exit) \(.green)"')" "a failing PHP step: exit 1, not green"
FAKE_JS_EXIT=1 mk test
same "1 false false" "$(field '"\(.js.exit) \(.php.ran) \(.full)"')" "a failing JS step stops the run: PHP did not run, not full"
mk test test_args="--compact --filter='a b'"
same "true false" "$(field '"\(.filtered) \(.full)"')" "a filter: filtered, not full"
same "--compact --filter='a b'" "$(field .test_args)" "the filter is recorded as given"
mapfile -d '' -t php_args <"$FAKE_PHP_ARGS"
same "4|artisan|test|--compact|--filter=a b" "${#php_args[@]}|$(IFS='|'; printf '%s' "${php_args[*]}")" \
    "and reaches the PHP step with its quoting: --filter=a b is one argument"
mk test JS_TEST_FILES=tests/JavaScript/a.test.mjs
same "0 1 2 false false" "$(field '"\(.js.exit) \(.js.files) \(.js.all_files) \(.js.complete) \(.full)"')" \
    "a narrowed JS collection passes but is not full"
mk test JS_TEST_FILES=
same "false 0 false" "$(field '"\(.js.ran) \(.js.files) \(.full)"')" "a skipped JS collection: not full"
FAKE_JS_NO_TOTALS=1 mk test
same "true null false false" "$(field '"\(.js.complete) \(.js.summary) \(.full) \(.green)"')" \
    "the whole JS collection but no totals from node: not full"
FAKE_PHP_NO_SUMMARY=1 mk test
same "0 0 null true false" "$(field '"\(.exit) \(.php.exit) \(.php.summary) \(.full) \(.green)"')" \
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
    "$(count) $(field '.js.summary + "|" + .php.summary + "|" + (.green | tostring)')" "the terminal run is recorded, colours and CR LF parsed"
mk test TEST_RESULT_DIR=/proc/no-such-dir
check "an unwritable result directory: exit 0, the same output, stderr is one warning line" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$plain_out" ] && [ "$(grep -c "" <<<"$ERR")" = 1 ] && [[ "$ERR" == test-result:* ]]'
mk test TEST_RESULT_DIR=relative/results
check "a relative result directory: nothing in the checkout, one warning line, exit 0" \
    eval '[ "$CODE" = 0 ] && [ ! -e "$P/relative" ] && [ "$(grep -c "" <<<"$ERR")" = 1 ] && [[ "$ERR" == test-result:* ]] && [ -z "$(git -C "$P" status --porcelain)" ]'
FAKE_JS_CRLF=1 mk test
same "tests 2, pass 2, fail 0" "$(field .js.summary)" "CR LF line ends written into the record are parsed"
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
