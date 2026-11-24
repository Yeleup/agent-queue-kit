#!/usr/bin/env bash
# Check of the kit's Orca plugin (orca-plugin.json, plugin/) with the real Orca CLI — ORCA_CLI_COMMAND when it is set,
# otherwise orca-ide, never a bare orca; a missing one fails the check, naming it. `orca plugin validate`, `check` and
# `test` (the worker and panel tests plugin/*.test.ts*, Node's runner with the Node Orca brings) run on a copy of the
# kit in a temporary directory with a temporary HOME and XDG directories: offline, they never reach the Orca app, and
# nothing is written into the checkout. A copy whose worker shows another text fails `orca plugin test`, so a failing
# plugin test fails this check. The manifest keeps the entries and the access of the plan of the plugin (the status bar
# item, the panel, the command, the capabilities): they never change between releases, since a changed one is a new
# consent on every computer (bin/release prepare refuses that growth without --new-access).
#
#   bash tests/plugin-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

cli="${ORCA_CLI_COMMAND:-orca-ide}"
if ! ORCA="$(command -v -- "$cli")"; then
    bad "the Orca CLI $cli is missing (ORCA_CLI_COMMAND, otherwise orca-ide): install Orca, its CLI runs these checks"
    finish || exit 1
fi

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/kit" "$T/home" "$T/xdg"
# The files of the kit under test: from git when it is a working copy, as they are in an activated copy (no .git).
if [ -e "$KIT_ROOT/.git" ]; then
    (cd "$KIT_ROOT" && git ls-files -z --cached --others --exclude-standard | xargs -0 cp --parents -t "$T/kit")
else
    (cd "$KIT_ROOT" && find . -type f -not -path './.git/*' -not -path './.orca/*' -print0 | xargs -0 cp --parents -t "$T/kit")
fi
# orca <args...>: the Orca CLI with a HOME and XDG directories of its own, no paired server; OUT, CODE.
orca() {
    CODE=0
    OUT="$(env -u ORCA_ENVIRONMENT -u ORCA_PAIRING_CODE HOME="$T/home" XDG_CONFIG_HOME="$T/xdg/config" \
        XDG_DATA_HOME="$T/xdg/data" XDG_CACHE_HOME="$T/xdg/cache" XDG_STATE_HOME="$T/xdg/state" \
        timeout 300 "$ORCA" "$@" 2>"$T/err")" || CODE=$?
}
f() { jq -r "$1" <<<"$OUT" 2>/dev/null; }
VERSION="$(jq -r .version "$T/kit/orca-plugin.json")"

echo "# orca plugin validate"
orca plugin validate "$T/kit" --json
same "0 true true []" "$CODE $(f .ok) $(f .result.valid) $(f '.result.errors | tojson')" "validate: ok, valid, no errors"
same "trusted-worker" "$(f .result.plugin.grants.execution)" "validate: the execution profile is trusted-worker"

echo "# orca plugin check"
orca plugin check "$T/kit" --json
same "0 true" "$CODE $(f .ok)" "check: ok (exit $CODE: $(head -c 300 "$T/err"))"
same '["kit"]' "$(f '[.result.panels[].panel] | tojson')" "check: the one panel kit rendered"
same "[] []" "$(f '[.result.panels[].issues[]] | tojson') $(f '[.result.panels[].warnings[]] | tojson')" \
    "check: the panel has no issues and no warnings"
check "check: the panel shows the version the worker read from orca-plugin.json (Версия $VERSION)" \
    contains "$(f '.result.panels[0].tree | tojson')" "Версия $VERSION"

echo "# orca plugin test"
orca plugin test "$T/kit" --json
same "0 true 0" "$CODE $(f .ok) $(f .result.code)" "test: the worker and panel tests pass ($(tail -n 5 "$T/err" | tr '\n' ' '))"
same '["plugin/panel.test.tsx","plugin/worker.test.ts"]' "$(f '.result.files | sort | tojson')" \
    "test: both test files of plugin/ ran"
# A worker that shows another text than the version: its test fails, and so does `orca plugin test`.
cp -r "$T/kit" "$T/broken"
sed -i 's/text: statusText(version)/text: "кит"/' "$T/broken/plugin/worker.ts"
check "the broken copy really changed the worker" not cmp -s "$T/kit/plugin/worker.ts" "$T/broken/plugin/worker.ts"
orca plugin test "$T/broken" --json
same "1 plugin_tests_failed 1" "$CODE $(f .error.code) $(f .error.data.code)" \
    "test: a worker that does not show the version fails: plugin_tests_failed, the runner exited 1"

echo "# the manifest: the entries and access of the plan, fixed for every release"
M="$T/kit/orca-plugin.json"
same "agent-queue-kit 2 trusted-worker 1 plugin/worker.ts" \
    "$(jq -r '[.id, .manifestVersion, .execution, .pluginApi, .main] | join(" ")' "$M")" "id, format, profile, host API, main"
check "the version is x.y.z: $VERSION" eval '[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]'
check "engines.orca is at least 1.4.248, the first Orca with status bar items ($(jq -r .engines.orca "$M"))" \
    eval '[ "$(printf "%s\n" 1.4.248 "$(jq -r ".engines.orca | ltrimstr(\">=\")" "$M")" | sort -V | head -n 1)" = 1.4.248 ]'
same "notifications:show settings:own storage:own terminal:send workspace:read workspace:write" \
    "$(jq -r '[.capabilities[].kind] | sort | join(" ")' "$M")" "the capabilities of the plan"
same '[{"id":"kit","text":"кит","command":"kit.open"}]' "$(jq -c .contributes.statusBarItems "$M")" \
    "the status bar item kit, pressing it runs kit.open (its text the worker changes)"
same '[{"id":"kit.open","when":"global","action":null}]' \
    "$(jq -c '[.contributes.commands[] | {id, when: (.when // "global"), action}]' "$M")" "one worker command kit.open"
same '[{"id":"kit","ui":"components","entry":"plugin/panel.tsx"}]' \
    "$(jq -c '[.contributes.panels[] | {id, ui, entry}]' "$M")" "the panel kit, a components panel"
check "the checkout is untouched: no .orca/ of the CLI in it" not test -e "$KIT_ROOT/.orca/shots"

finish
