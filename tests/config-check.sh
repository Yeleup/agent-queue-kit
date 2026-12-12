#!/usr/bin/env bash
# Check of the entry point and the config: how bin/agent-queue finds the project (from the main checkout, a worktree, a
# copy of the kit reached through a link), reads and checks .agent-queue/config.json, fills in defaults, and which exit
# codes a problem before the command gives (has-work: 2, every other command: 1); the optional autopilot.app — the stand
# of the acceptance of an MVP (<main> replaced in its commands, its address only on 127.0.0.1 or localhost with a port).
#
#   bash tests/config-check.sh
#
# Throw-away repositories in a temporary directory; HOME points there too, so no real gh, Orca shim or cache is reached.
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"
mkdir -p "$HOME"
unset AGENT_QUEUE_CACHE_DIR

# The satu-plus config of the design, with a main checkout whose path has a space and a quote.
SATU='{
  "version": 1,
  "project": "satu-plus",
  "repo": "Yeleup/satu-plus",
  "cache_dir": "~/.cache/satu-coord",
  "history_dirs": ["~/.cache/satu-agent-reports", "~/.cache/satu-plus-agent-reports"],
  "tests": {"full": "make test-worktree", "filtered": "make test-worktree test_args=\"--compact --filter=<Name>\""},
  "data_rule": "The local database is a copy of real customer data.",
  "worktree_cleanup": {"run": "make -C <main> --no-print-directory test-worktree-prune"},
  "automation": {"name": "satu-plus: очередь агентов", "trigger": "*/5 * * * *"},
  "after_merge": [
    {"run": ["docker exec satu-plus-app-1 php artisan migrate --force --no-interaction", "make -C <main> migrate-search"]},
    {"if_changed": ["package.json", "package-lock.json"], "run": ["npm --prefix <main> ci"]},
    {"if_changed": ["composer.json", "composer.lock"], "note": "в основном checkout нужен `composer install`"}
  ]
}'
MAIN="$T/my shop's/satu-plus"
mkdir -p "$(dirname "$MAIN")"
new_project "$MAIN" "$SATU"

echo "# a valid config, read from the main checkout"
cd "$MAIN"
run_aq config
check "config: exit 0" [ "$CODE" = 0 ]
same "$MAIN" "$(jq -r .main <<<"$OUT")" "main is the main checkout"
same master "$(jq -r .base_branch <<<"$OUT")" "base_branch defaults to master"
same "$HOME/.cache/satu-coord" "$(jq -r .cache_dir <<<"$OUT")" "~ in cache_dir is the home directory"
same "$HOME/.cache/satu-coord/test-results" "$(jq -r .test_results_dir <<<"$OUT")" "test results live in <cache_dir>/test-results"
same "$HOME/.cache/satu-agent-reports" "$(jq -r '.history_dirs[0]' <<<"$OUT")" "~ in history_dirs is expanded"
same '["docs/changelog.md"]' "$(jq -c .rebase_ignore <<<"$OUT")" "rebase_ignore defaults to docs/changelog.md"
same docker/test-result.sh "$(jq -r .tests.recorder <<<"$OUT")" "tests.recorder defaults to docker/test-result.sh"
same files "$(jq -r .entry_rule <<<"$OUT")" "entry_rule defaults to files without boost.json"
same shared "$(jq -r .worktree_dependencies <<<"$OUT")" "worktree_dependencies defaults to shared"
same "make test-worktree" "$(bash "$AQ" config tests.full)" "config <key> prints one value"
same 3 "$(bash "$AQ" config after_merge | jq length)" "config <key> prints a list as JSON"
cmd="$(jq -r '.after_merge[0].run[1]' <<<"$OUT")"
same "make -C '$T/my shop'\\''s/satu-plus' migrate-search" "$cmd" "<main> becomes the quoted path"
cmd="$(jq -r '.worktree_cleanup.run' <<<"$OUT")"
check "<main> in worktree_cleanup is replaced too" contains "$cmd" "make -C '$T/"
same "$MAIN" "$(bash -c "printf '%s' $(jq -r '.after_merge[1].run[0] | sub("^npm --prefix "; "") | sub(" ci$"; "")' <<<"$OUT")")" \
    "the quoted path is the path again in a shell, space and quote included"
touch boost.json
same boost "$(bash "$AQ" config entry_rule)" "entry_rule defaults to boost with boost.json"
rm boost.json
AGENT_QUEUE_CACHE_DIR="$T/elsewhere" run_aq config
same "$T/elsewhere" "$(jq -r .cache_dir <<<"$OUT")" "AGENT_QUEUE_CACHE_DIR overrides cache_dir"
same "$T/elsewhere/test-results" "$(jq -r .test_results_dir <<<"$OUT")" "and moves the test results with it"
jq '.worktree_dependencies = "own"' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config worktree_dependencies
same "0 own " "$CODE $OUT $ERR" "worktree_dependencies own: valid, read as written, no warning"
same '{"app":null}' "$(bash "$AQ" config autopilot)" "autopilot.app: none by default (a project without an autopilot)"
jq '.autopilot = {app: {setup: "cp <main>/.env.example .env\nmake build", up: "make -C <main> up", url: "http://127.0.0.1:8080/app", down: "make down"}}' \
    <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config autopilot.app
check "autopilot.app: valid, no warning, setup over two lines (exit $CODE${ERR:+: $ERR})" eval '[ "$CODE" = 0 ] && [ -z "$ERR" ]'
same "make -C '$T/my shop'\''s/satu-plus' up|http://127.0.0.1:8080/app|make down" "$(jq -r '"\(.up)|\(.url)|\(.down)"' <<<"$OUT")" \
    "autopilot.app: <main> in up becomes the quoted path, url and down as written"
same "cp '$T/my shop'\''s/satu-plus'/.env.example .env"$'\n'"make build" "$(jq -r .setup <<<"$OUT")" "autopilot.app.setup: <main> replaced, the line break kept"
jq '.autopilot = {app: {up: "make up", url: "http://localhost:3000", down: "make down", port: 3000}}' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config autopilot.app.setup
check "autopilot.app at localhost without setup: valid, setup null, an unknown key a warning (exit $CODE: $OUT $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = null ] && contains "$ERR" "unknown key autopilot.app.port"'
printf '%s\n' "$SATU" >"$MAIN/.agent-queue/config.json"

echo "# worktree_setup (#54, the owner's answer of 30.11.2026): {run} or null; required by the setup, not by the config"
run_aq config
check "a config without worktree_setup is valid, no warning; the resolved config has no such key (exit $CODE${ERR:+: $ERR})" \
    eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ "$(jq -r "has(\"worktree_setup\")" <<<"$OUT")" = false ]'
jq '.worktree_setup = null' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config
check "worktree_setup null: valid, kept as null — the project needs no setup (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ "$(jq -c "{h: has(\"worktree_setup\"), v: .worktree_setup}" <<<"$OUT")" = "{\"h\":true,\"v\":null}" ]'
jq '.worktree_setup = {run: "make -C <main> setup-worktree\ncp .env.example .env"}' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config worktree_setup.run
same "make -C '$T/my shop'\''s/satu-plus' setup-worktree"$'\n'"cp .env.example .env" "$OUT" "worktree_setup.run: <main> replaced, the line break kept"
jq '.worktree_setup = {run: "make setup", when: "always"}' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config worktree_setup
check "worktree_setup with a key of its own besides run: valid, the key a warning and left out (exit $CODE: $OUT $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "{\"run\":\"make setup\"}" ] && contains "$ERR" "unknown key worktree_setup.when"'
printf '%s\n' "$SATU" >"$MAIN/.agent-queue/config.json"

echo "# from a worktree, and through a link to a copy of the kit"
git -C "$MAIN" worktree add -q "$T/wt" -b agent/issue-7
mkdir -p "$T/wt/.agent-queue"
printf '{"version": 1}\n' >"$T/wt/.agent-queue/config.json"
cd "$T/wt/.agent-queue"
run_aq config main
same "$MAIN" "$OUT" "a worktree finds the main checkout"
run_aq config project
same satu-plus "$OUT" "the config of the main checkout counts, not the worktree's"
mkdir -p "$T/copy" "$T/bin"
cp -r "$KIT_ROOT/bin" "$KIT_ROOT/lib" "$T/copy/"
# VERSION as a working copy holds it (in an activated copy git archive has filled it in already).
printf '%s\n' '$Format:%H$' >"$T/copy/VERSION"
ln -s "$T/copy/bin/agent-queue" "$T/bin/agent-queue"
same satu-plus "$("$T/bin/agent-queue" config project)" "a link to a copy without .git finds the project from the directory"
same "unknown $T/copy" "$("$T/bin/agent-queue" version)" "version of a copy without VERSION filled in: unknown and its path"
printf '0123456789abcdef0123456789abcdef01234567\n' >"$T/copy/VERSION"
same "0123456789abcdef0123456789abcdef01234567 $T/copy" "$(cd / && "$T/bin/agent-queue" version)" \
    "version prints the archived commit and the directory, outside any project"

echo "# invalid configs: every problem named; has-work exits 2, other commands 1"
cd "$MAIN"
# invalid <name> <jq filter over SATU> <expected text in the message>
invalid() {
    # shellcheck disable=SC2034 # read by the eval in check
    local expected="$3"
    jq "$2" <<<"$SATU" >"$MAIN/.agent-queue/config.json"
    run_aq config
    check "$1: config exits 1 and names it" eval '[ "$CODE" = 1 ] && contains "$ERR" "$expected"'
    run_aq has-work
    check "$1: has-work exits 2" [ "$CODE" = 2 ]
}
invalid "version 2" '.version = 2' "version: 1 expected"
invalid "no version" 'del(.version)' "version: 1 expected"
invalid "bad project name" '.project = "Satu Plus"' "project:"
invalid "bad repo" '.repo = "satu-plus"' "repo: owner/name expected"
invalid "no tests" 'del(.tests)' "tests: an object"
invalid "no tests.full" 'del(.tests.full)' "tests.full:"
invalid "filtered without <Name>" '.tests.filtered = "make test"' "tests.filtered:"
invalid "absolute recorder" '.tests.recorder = "/tmp/x.sh"' "tests.recorder:"
invalid "no data_rule" 'del(.data_rule)' "data_rule:"
invalid "relative cache_dir" '.cache_dir = "cache"' "cache_dir:"
invalid "trigger of 4 fields" '.automation.trigger = "*/5 * * *"' "automation.trigger:"
invalid "no automation" 'del(.automation)' "automation: an object"
invalid "step with run and note" '.after_merge[0].note = "x"' "after_merge[0]: run or note, not both"
invalid "empty run" '.after_merge[1].run = []' "after_merge[1].run:"
invalid "if_running on a note" '.after_merge[2].if_running = "app"' "after_merge[2].if_running: only for a step with run"
invalid "if_changed outside the repository" '.after_merge[1].if_changed = ["../x"]' "after_merge[1].if_changed:"
invalid "bad report_if" '.worktree_cleanup.report_if = "(stale"' "worktree_cleanup.report_if:"
invalid "worktree_setup a string" '.worktree_setup = "make setup"' "worktree_setup: an object {\"run\": <the setup command of a task worktree>} or null (no setup) expected"
invalid "worktree_setup a list" '.worktree_setup = ["make setup"]' "worktree_setup: an object"
invalid "worktree_setup without run" '.worktree_setup = {}' "worktree_setup.run: the setup command of a task worktree expected"
invalid "worktree_setup.run empty" '.worktree_setup = {run: ""}' "worktree_setup.run:"
invalid "worktree_setup.run a number" '.worktree_setup = {run: 5}' "worktree_setup.run:"
invalid "worktree_setup.run with a control character" '.worktree_setup = {run: "make\u0007setup"}' "worktree_setup.run: a control character"
invalid "bad base_branch" '.base_branch = "a..b"' "base_branch:"
invalid "entry_rule other" '.entry_rule = "global"' "entry_rule: boost or files expected"
invalid "worktree_dependencies other" '.worktree_dependencies = "yes"' "worktree_dependencies: own or shared expected"
invalid "worktree_dependencies a boolean" '.worktree_dependencies = true' "worktree_dependencies: own or shared expected"
invalid "autopilot a string" '.autopilot = "on"' "autopilot: an object expected"
invalid "autopilot.app a list" '.autopilot = {app: ["make up"]}' "autopilot.app: an object {up, url, down} expected"
invalid "autopilot.app without up" '.autopilot = {app: {url: "http://127.0.0.1:8080", down: "make down"}}' "autopilot.app.up: the command that starts the stand expected"
invalid "autopilot.app without down" '.autopilot = {app: {up: "make up", url: "http://127.0.0.1:8080"}}' "autopilot.app.down: the command that stops the stand expected"
invalid "autopilot.app.url another host" '.autopilot = {app: {up: "make up", url: "http://example.com:8080", down: "make down"}}' "autopilot.app.url: the address of the stand"
invalid "autopilot.app.url https" '.autopilot = {app: {up: "make up", url: "https://127.0.0.1:8443", down: "make down"}}' "autopilot.app.url:"
invalid "autopilot.app.url without a port" '.autopilot = {app: {up: "make up", url: "http://127.0.0.1/", down: "make down"}}' "autopilot.app.url:"
invalid "autopilot.app.url port 0" '.autopilot = {app: {up: "make up", url: "http://127.0.0.1:0", down: "make down"}}' "autopilot.app.url:"
invalid "autopilot.app.url over two lines" '.autopilot = {app: {up: "make up", url: "http://127.0.0.1:8080/\nx", down: "make down"}}' "autopilot.app.url"
invalid "autopilot.app.setup empty" '.autopilot = {app: {setup: "", up: "make up", url: "http://127.0.0.1:8080", down: "make down"}}' "autopilot.app.setup: a command expected"
printf '{"version": 1} {"version": 1}\n' >"$MAIN/.agent-queue/config.json"
run_aq has-work
check "two JSON values: has-work exits 2 and says so" eval '[ "$CODE" = 2 ] && contains "$ERR" "not valid JSON"'
printf '{"version": 1,\n' >"$MAIN/.agent-queue/config.json"
run_aq list
check "broken JSON: a queue command exits 1" eval '[ "$CODE" = 1 ] && contains "$ERR" "not valid JSON"'
printf '%s\n' "$SATU" >"$MAIN/.agent-queue/config.json"

echo "# unknown keys are warnings, not errors"
# shellcheck source=lib/config.sh
. "$KIT_ROOT/lib/config.sh"
jq '.extra = 1 | .tests.extra = 2 | .after_merge[0].when = 3' <<<"$SATU" >"$T/unknown.json"
same "" "$(aq_config_check "$T/unknown.json")" "unknown keys: no problems"
same "extra tests.extra after_merge[0].when" "$(aq_config_warnings "$T/unknown.json" | tr '\n' ' ' | sed 's/ $//')" \
    "unknown keys: each named as a warning"

echo "# the settings of the Orca plugin «Agent Queue» (the key plugin), and the same check in plugin/config.ts"
jq '.plugin = {agent: "codex", max_in_progress: 2, github_language: "en", queue: "plugin"}' <<<"$SATU" >"$T/plugin.json"
same "" "$(aq_config_check "$T/plugin.json")" "plugin: valid values, no problems"
same "" "$(aq_config_warnings "$T/plugin.json")" "plugin: a known key, no warning"
jq '.plugin = {max_in_progress: null}' <<<"$SATU" >"$T/plugin.json"
same "" "$(aq_config_check "$T/plugin.json")" "plugin: max_in_progress null (no limit), the other keys left out"
jq '.plugin = {agent: "Claude Code", max_in_progress: 0, github_language: "de", queue: "kit", colour: 1}' <<<"$SATU" >"$T/plugin.json"
same "plugin.agent plugin.max_in_progress plugin.github_language plugin.queue" \
    "$(aq_config_check "$T/plugin.json" | cut -d: -f1 | tr '\n' ' ' | sed 's/ $//')" "plugin: each wrong value named"
same "plugin.colour" "$(aq_config_warnings "$T/plugin.json")" "plugin: an unknown key inside it is a warning"
# The cases of plugin/fixtures/configs.json hold the problems and warnings of this check; plugin/config.test.ts checks
# plugin/config.ts against the same cases, so the plugin refuses exactly what the kit refuses.
F="$KIT_ROOT/plugin/fixtures/configs.json"
for ((i = 0; i < $(jq length "$F"); i++)); do
    name="$(jq -r ".[$i].name" "$F")"
    if [ "$(jq ".[$i] | has(\"text\")" "$F")" = true ]; then
        jq -j ".[$i].text" "$F" >"$T/case.json"
    else
        jq ".[$i].config" "$F" >"$T/case.json"
    fi
    same "$(jq -c ".[$i].problems" "$F")" "$(aq_config_check "$T/case.json" | jq -Rsc 'split("\n") | map(select(length > 0))')" \
        "plugin/fixtures/configs.json, «$name»: the problems"
    same "$(jq -c ".[$i].warnings" "$F")" "$(aq_config_warnings "$T/case.json" | jq -Rsc 'split("\n") | map(select(length > 0))')" \
        "plugin/fixtures/configs.json, «$name»: the warnings"
done

echo "# values that only look valid (Codex round 1 of task 1)"
cd "$MAIN"
invalid "trailing newline in project" '.project = "satu-plus\n"' "project:"
invalid "trailing newline in repo" '.repo = "Yeleup/satu-plus\n"' "repo:"
invalid "hidden branch component" '.base_branch = "topic/.hidden"' "base_branch:"
invalid ".lock inside a branch" '.base_branch = "topic/x.lock/y"' "base_branch:"
invalid "cron out of range" '.automation.trigger = "99 99 99 99 99"' "automation.trigger:"
invalid "cron step 0" '.automation.trigger = "*/0 * * * *"' "automation.trigger:"
invalid "cron range backwards" '.automation.trigger = "0 18-9 * * *"' "automation.trigger:"
invalid "NUL in cache_dir" '.cache_dir = "/tmp/a\u0000b"' "cache_dir: a NUL character is not allowed"
invalid "NUL in a command" '.after_merge[1].run[0] = "npm\u0000ci"' "after_merge[1].run[0]: a NUL character is not allowed"
jq '.automation.trigger = "*/5  * *\t* 1-5" | .history_dirs = ["~", "/srv/reports"] | .base_branch = "release/2026.10"' <<<"$SATU" \
    >"$MAIN/.agent-queue/config.json"
run_aq config
check "valid: cron with doubled spaces and a tab, bare ~ in history_dirs, a dotted branch (exit $CODE)" [ "$CODE" = 0 ]
same "$HOME" "$(jq -r '.history_dirs[0]' <<<"$OUT")" "bare ~ in history_dirs is the home directory"
jq '.tests.full = "make -C <main> test" | .tests.filtered = "make -C <main> test FILTER=<Name>"' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config tests
same "make -C '$T/my shop'\\''s/satu-plus' test" "$(jq -r .full <<<"$OUT")" "<main> in tests.full is replaced"
check "<main> in tests.filtered is replaced, <Name> kept" eval 'contains "$(jq -r .filtered <<<"$OUT")" "make -C '"'"'$T/" && contains "$OUT" "FILTER=<Name>"'
jq '.extra = 1 | .after_merge[1].if_chagned = ["x"]' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config
check "unknown keys: the command works and warns on stderr" \
    eval '[ "$CODE" = 0 ] && contains "$ERR" "unknown key extra" && contains "$ERR" "unknown key after_merge[1].if_chagned"'
printf '%s\n' "$SATU" >"$MAIN/.agent-queue/config.json"
# shellcheck disable=SC2088 # a literal ~, as a user may set it
AGENT_QUEUE_CACHE_DIR='~/cache' run_aq config cache_dir
same "$HOME/cache" "$OUT" "AGENT_QUEUE_CACHE_DIR=~/… is expanded"
AGENT_QUEUE_CACHE_DIR=relative/cache run_aq has-work
check "a relative AGENT_QUEUE_CACHE_DIR: has-work exits 2 and says so" eval '[ "$CODE" = 2 ] && contains "$ERR" "AGENT_QUEUE_CACHE_DIR"'

echo "# git's location variables never pick the project"
git init -q "$T/other"
cd "$MAIN"
GIT_DIR="$T/other/.git" GIT_WORK_TREE="$T/other" run_aq config project
same satu-plus "$OUT" "GIT_DIR of another repository: the current directory still decides"
mkdir -p "$T/plain"
cd "$T/plain"
GIT_DIR="$MAIN/.git" run_aq has-work
check "GIT_DIR set outside any checkout: has-work exits 2" eval '[ "$CODE" = 2 ] && contains "$ERR" "not in a git checkout"'
git init -q --bare "$T/bare.git"
cd "$T/bare.git"
run_aq has-work
check "inside a bare repository: has-work exits 2" eval '[ "$CODE" = 2 ] && contains "$ERR" "bare repository"'
git init -q --separate-git-dir "$T/sep.git" "$T/sep"
cd "$T/sep"
run_aq list
check "a git dir outside the checkout: list exits 1" eval '[ "$CODE" = 1 ] && contains "$ERR" "bare repository or a git dir outside"'

echo "# failures before the command keep has-work at 2"
cd "$MAIN"
mkdir -p "$T/noreadlink"
for tool in bash env dirname cat git jq sed flock mktemp rm tr gh tar; do
    ln -s "$(command -v "$tool")" "$T/noreadlink/$tool"
done
CODE=0
PATH="$T/noreadlink" bash "$AQ" has-work >/dev/null 2>&1 || CODE=$?
same 2 "$CODE" "readlink missing while the kit finds itself: has-work exits 2"
mkdir -p "$T/broken"
cp -r "$KIT_ROOT/bin" "$KIT_ROOT/lib" "$T/broken/"
rm -f "$T/broken/lib/queue.sh"
mkdir -p "$T/fakebin"
printf '#!/bin/sh\necho "fake gh" >&2\nexit 1\n' >"$T/fakebin/gh"
chmod +x "$T/fakebin/gh"
CODE=0
ERR="$(PATH="$T/fakebin:$PATH" bash "$T/broken/bin/agent-queue" has-work 2>&1 >/dev/null)" || CODE=$?
check "a kit copy without lib/queue.sh: has-work exits 2 and names it" eval '[ "$CODE" = 2 ] && contains "$ERR" "lib/queue.sh is missing"'

echo "# Codex round 2 of task 1"
cd "$MAIN"
invalid "trailing newline in cache_dir" '.cache_dir = "/tmp/cache\n"' "cache_dir: a line break or control character is not allowed"
invalid "line break in a path" '.history_dirs = ["/srv/a\nb"]' "history_dirs[0]: a line break"
invalid "line break in an if_changed path" '.after_merge[1].if_changed = ["package.json\napp"]' "after_merge[1].if_changed[0]: a line break"
invalid "escape character in a command" '.tests.full = "make \u001b[31mtest"' "tests.full: a control character other than a line break"
jq '.data_rule = "Две строки:\nвторая." | .tests.full = "set -eu\nmake test\n" | .after_merge[0].run[0] = "a\tb\nc"' <<<"$SATU" \
    >"$MAIN/.agent-queue/config.json"
run_aq config
check "multi-line data_rule and commands with tabs are valid (exit $CODE)" [ "$CODE" = 0 ]
same "$(printf 'set -eu\nmake test\n.')" "$(jq -j .tests.full <<<"$OUT"; printf .)" "a command keeps its line breaks, the trailing one too"
# What lib/queue.sh receives: a stub in a copy of the kit prints the exported value as it is.
mkdir -p "$T/export"
cp -r "$KIT_ROOT/bin" "$KIT_ROOT/lib" "$T/export/"
printf 'printf "%%s." "$AQ_TESTS_FULL"\n' >"$T/export/lib/queue.sh"
printf '#!/bin/sh\nexit 0\n' >"$T/export/gh"
chmod +x "$T/export/gh"
same "$(printf 'set -eu\nmake test\n.')" "$(PATH="$T/export:$PATH" bash "$T/export/bin/agent-queue" list)" \
    "AQ_TESTS_FULL reaches lib/queue.sh with its trailing line break"
printf '%s\n' "$SATU" >"$MAIN/.agent-queue/config.json"
jq '.extra = "plain" | .automation.extra = "x" | .after_merge[2].note = "две\nстроки"' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config
check "unknown keys and a two-line note: valid, the keys only warn (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && contains "$ERR" "unknown key extra" && contains "$ERR" "unknown key automation.extra"'
same '{"name":"satu-plus: очередь агентов","trigger":"*/5 * * * *"}' "$(jq -c .automation <<<"$OUT")" "unknown keys never reach the resolved config"
invalid "NUL under an unknown key" '.automation.extra = "a\u0000b"' "automation.extra: a NUL character is not allowed"
for value in p satu-plus "a b"; do
    jq --arg v "$value" '.data_rule = $v' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
    run_aq config data_rule
    same "0 $value" "$CODE $OUT" "an ordinary value «$value» is not taken for a NUL"
done
printf '%s\n' "$SATU" >"$MAIN/.agent-queue/config.json"
AGENT_QUEUE_CACHE_DIR="$T/cache"$'\n' run_aq has-work
check "AGENT_QUEUE_CACHE_DIR with a line break: has-work exits 2" eval '[ "$CODE" = 2 ] && contains "$ERR" "AGENT_QUEUE_CACHE_DIR"'
cd "$MAIN/.git"
run_aq has-work
check "inside .git: has-work exits 2" [ "$CODE" = 2 ]
run_aq config project
check "inside .git: refused with the reason, no config read (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "bare repository or a git dir outside"'
mkdir -p "$T/store"
git init -q --separate-git-dir "$T/store/.git" "$T/project"
mkdir -p "$T/store/.agent-queue"
printf '%s\n' "$SATU" >"$T/store/.agent-queue/config.json"
cd "$T/project"
run_aq config project
check "a separate git dir named .git: refused, its parent's config is not read (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "git dir outside"'
# A readlink that fails, or answers nothing, never lets the kit fall back to the current directory.
mkdir -p "$T/trap/lib" "$T/trap/sub" "$T/badlink"
printf 'touch %q\n' "$T/trap/sourced" >"$T/trap/lib/config.sh"
for tool in bash env dirname cat git jq sed flock mktemp rm tr gh tar touch; do
    ln -s "$(command -v "$tool")" "$T/badlink/$tool"
done
printf '#!/bin/sh\nexit 1\n' >"$T/badlink/readlink"
chmod +x "$T/badlink/readlink"
cd "$T/trap/sub"
CODE=0
PATH="$T/badlink" bash "$AQ" version >/dev/null 2>&1 || CODE=$?
check "readlink fails: version exits 1 and nothing from the current directory is sourced" eval '[ "$CODE" = 1 ] && [ ! -e "$T/trap/sourced" ]'
CODE=0
PATH="$T/badlink" bash "$AQ" has-work >/dev/null 2>&1 || CODE=$?
check "readlink fails: has-work exits 2 and nothing is sourced" eval '[ "$CODE" = 2 ] && [ ! -e "$T/trap/sourced" ]'
printf '#!/bin/sh\nexit 0\n' >"$T/badlink/readlink"
CODE=0
PATH="$T/badlink" bash "$AQ" version >/dev/null 2>&1 || CODE=$?
check "readlink answers nothing: version exits 1 and nothing is sourced" eval '[ "$CODE" = 1 ] && [ ! -e "$T/trap/sourced" ]'
cd "$MAIN"
mkdir -p "$T/unstartable"
cp -r "$KIT_ROOT/bin" "$KIT_ROOT/lib" "$T/unstartable/"
printf 'exit 0\n' >"$T/unstartable/lib/queue.sh"
chmod 000 "$T/unstartable/lib/queue.sh"
CODE=0
PATH="$T/fakebin:$PATH" bash "$T/unstartable/bin/agent-queue" has-work >/dev/null 2>&1 || CODE=$?
same 2 "$CODE" "lib/queue.sh that cannot be read: has-work exits 2"
CODE=0
ERR="$(PATH="$T/fakebin:$PATH" bash "$T/unstartable/bin/agent-queue" release 7 2>&1 >/dev/null)" || CODE=$?
check "lib/queue.sh that cannot be read: release exits 1 and names it" eval '[ "$CODE" = 1 ] && contains "$ERR" "missing or unreadable"'
chmod 644 "$T/unstartable/lib/queue.sh"
# The command replaces agent-queue (exec): a signal to the process agent-queue started reaches the queue command.
printf 'sleep 30\n' >"$T/unstartable/lib/queue.sh"
PATH="$T/fakebin:$PATH" bash "$T/unstartable/bin/agent-queue" release 7 >/dev/null 2>&1 &
pid=$!
for _ in $(seq 1 50); do
    if tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null | grep -q 'lib/queue.sh release 7'; then break; fi
    sleep 0.1
done
check "agent-queue execs lib/queue.sh in its own process" eval 'tr "\\0" " " <"/proc/$pid/cmdline" | grep -q "lib/queue.sh release 7"'
kill -TERM "$pid"
wait "$pid" 2>/dev/null || true
check "a TERM to agent-queue ends the queue command" not kill -0 "$pid" 2>/dev/null

echo "# Codex round 5 of task 1: NUL in keys and repeated members, unknown step fields, a failing warning read"
cd "$MAIN"
printf '%s' "$SATU" | jq -c '. + {"extra\u0000key": "x"}' >"$MAIN/.agent-queue/config.json"
run_aq config
check "a NUL in a key: invalid (exit $CODE)" eval '[ "$CODE" = 1 ] && contains "$ERR" "in a key or a repeated member"'
printf '%s' "$SATU" | jq -c . | sed 's/^{/{"extra":"a\\u0000b","extra":"plain",/' >"$MAIN/.agent-queue/config.json"
check "setup: the file repeats a member, the first one with a NUL" grep -q '"extra":"a\\u0000b","extra":"plain"' "$MAIN/.agent-queue/config.json"
run_aq has-work
check "a NUL in a member a later one replaces: has-work exits 2" eval '[ "$CODE" = 2 ] && contains "$ERR" "in a key or a repeated member"'
jq '.after_merge[0].extra = "survives" | .after_merge[2].extra = "too"' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq config after_merge
same '[["run"],["if_changed","run"],["if_changed","note"]]' "$(jq -c 'map(keys)' <<<"$OUT")" \
    "unknown fields of run and note steps never reach the resolved config"
mkdir -p "$T/jqfail"
printf '#!/bin/sh\ncase "$*" in *"catch null) | unknown"*) echo "jq: injected" >&2; exit 42 ;; esac\nexec %q "$@"\n' "$(command -v jq)" >"$T/jqfail/jq"
chmod +x "$T/jqfail/jq"
CODE=0
OUT="$(PATH="$T/jqfail:$PATH" bash "$AQ" config 2>/dev/null)" || CODE=$?
check "a failing read of the unknown keys: config exits 1 and prints nothing (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
CODE=0
PATH="$T/jqfail:$PATH" bash "$AQ" has-work >/dev/null 2>&1 || CODE=$?
same 2 "$CODE" "and has-work exits 2"
printf '%s\n' "$SATU" >"$MAIN/.agent-queue/config.json"

echo "# cache_dir inside the main checkout"
cd "$MAIN"
jq --arg c "$MAIN/.cache" '.cache_dir = $c' <<<"$SATU" >"$MAIN/.agent-queue/config.json"
run_aq has-work
check "cache_dir inside the main checkout: has-work exits 2 and says so" eval '[ "$CODE" = 2 ] && contains "$ERR" "is inside the main checkout"'
printf '%s\n' "$SATU" >"$MAIN/.agent-queue/config.json"
AGENT_QUEUE_CACHE_DIR="$MAIN" run_aq config
check "AGENT_QUEUE_CACHE_DIR at the main checkout: refused" eval '[ "$CODE" = 1 ] && contains "$ERR" "is inside the main checkout"'
AGENT_QUEUE_CACHE_DIR="${MAIN}-cache" run_aq config cache_dir
same "${MAIN}-cache" "$OUT" "a sibling directory with the same prefix is not inside"
AGENT_QUEUE_CACHE_DIR="$(dirname "$MAIN")/./$(basename "$MAIN")/queue-cache" run_aq config
check "a dotted alias of a path inside the checkout: refused" eval '[ "$CODE" = 1 ] && contains "$ERR" "is inside the main checkout"'
ln -s "$MAIN" "$T/alias-of-main"
AGENT_QUEUE_CACHE_DIR="$T/alias-of-main/queue-cache" run_aq config
check "a symlink into the checkout: refused" eval '[ "$CODE" = 1 ] && contains "$ERR" "is inside the main checkout"'
mkdir -p "$T/jqcache"
printf '#!/bin/sh\n[ "$*" != "-r .cache_dir" ] || { echo "jq: injected" >&2; exit 5; }\nexec %q "$@"\n' "$(command -v jq)" >"$T/jqcache/jq"
chmod +x "$T/jqcache/jq"
CODE=0
OUT="$(PATH="$T/jqcache:$PATH" bash "$AQ" config 2>/dev/null)" || CODE=$?
check "the cache_dir check cannot read the value: config exits 1, prints nothing (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'

echo "# the GitHub repository of a checkout, from origin's URL only"
# shellcheck source=lib/config.sh
. "$KIT_ROOT/lib/config.sh"
git init -q "$T/origins"
origin_of() { git -C "$T/origins" remote remove origin 2>/dev/null || true; git -C "$T/origins" remote add origin "$1"; aq_origin_repo "$T/origins" || echo "-"; }
same "Yeleup/sala" "$(origin_of git@github.com:Yeleup/sala.git)" "git@github.com:owner/name.git"
same "Yeleup/sala" "$(origin_of ssh://git@github.com/Yeleup/sala)" "ssh://git@github.com/owner/name"
same "Yeleup/sala" "$(origin_of https://github.com/Yeleup/sala.git)" "https://github.com/owner/name.git"
same "-" "$(origin_of Yeleup/sala.git)" "a relative local path is not a GitHub identity"
same "-" "$(origin_of /srv/git/Yeleup/sala.git)" "an absolute local path neither"
same "-" "$(origin_of https://gitlab.com/Yeleup/sala.git)" "another host neither"

echo "# no config, no checkout, no tool"
rm "$MAIN/.agent-queue/config.json"
run_aq list
check "no config: a queue command exits 1 and points to init" eval '[ "$CODE" = 1 ] && contains "$ERR" "agent-queue init"'
run_aq has-work
check "no config: has-work exits 2" [ "$CODE" = 2 ]
run_aq version
check "no config: version works" [ "$CODE" = 0 ]
printf '%s\n' "$SATU" >"$MAIN/.agent-queue/config.json"
mkdir -p "$T/nowhere"
cd "$T/nowhere"
run_aq has-work
check "outside a checkout: has-work exits 2" eval '[ "$CODE" = 2 ] && contains "$ERR" "not in a git checkout"'
run_aq claim me
check "outside a checkout: claim exits 1" [ "$CODE" = 1 ]
cd "$MAIN"
mkdir -p "$T/only"
for tool in bash env dirname readlink cat git jq sed flock mktemp rm tr; do
    ln -s "$(command -v "$tool")" "$T/only/$tool"
done
CODE=0
# shellcheck disable=SC2034 # read by the eval in check
ERR="$(PATH="$T/only" bash "$AQ" has-work 2>&1 >/dev/null)" || CODE=$?
check "no gh and no tar: has-work exits 2 and names them" eval '[ "$CODE" = 2 ] && contains "$ERR" "missing tools: gh tar"'
CODE=0
PATH="$T/only" bash "$AQ" release 7 >/dev/null 2>&1 || CODE=$?
same 1 "$CODE" "no gh: another queue command exits 1"
run_aq frobnicate
check "an unknown command exits 1" eval '[ "$CODE" = 1 ] && contains "$ERR" "unknown command"'

finish
