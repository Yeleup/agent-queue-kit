#!/usr/bin/env bash
# The tests of the kit's Orca plugin «Agent Queue» (orca-plugin.json, tsconfig.json, plugin/): the step `plugin` of
# tests/full.sh. It is no tests/*-check.sh, so tests/run.sh never runs it: the activation of the bash kit (bin/activate
# runs tests/run.sh in an archived copy) never needs Orca. The GitHub Actions workflow .github/workflows/plugin.yml
# runs it on Linux, macOS and Windows (Git Bash).
#
# It runs the real Orca CLI — ORCA_CLI_COMMAND when it is set, otherwise orca-ide; never a bare orca, which on Linux is
# GNOME's screen reader — on a copy of the kit's files in a temporary directory, with a temporary HOME and XDG
# directories: offline, never reaching the Orca app, writing nothing into the checkout.
#   orca plugin validate      the plugin is valid, without errors and warnings
#   the manifest              its entries and its access: only what this version uses — its settings and storage,
#                             workspaces and terminals (the form of a project and «Проверить запуском»), the agents of
#                             Orca (the MCP server's review by Codex; their events, after which the queues are read
#                             again and the agents of the tasks followed), the workspaces of the tasks it takes and
#                             their agents (the hook that names their branches), the notifications of «Ждёт тебя» —
#                             and the MCP server «agent-queue» at the address the worker serves
#   orca plugin types + tsc   the type check: TypeScript $TYPESCRIPT through npx (Orca transpiles without checking types
#                             and brings no compiler); npx needs Node.js and, the first time, the npm registry
#   orca plugin test          plugin/*.test.ts(x) pass (the worker's on throw-away git repositories with a fake gh);
#                             a copy whose worker shows the wrong language fails, and so does one whose queue.enqueue
#                             skips the check of the body, one whose claim lets the later computer lead, and one that
#                             types an answer again without reading the agent's terminal first
#   orca plugin check         every scenario of plugin/panel.check.ts renders without issues: no project, the form
#                             «Проект ещё не подключён», the queue of a project, a project of the kit, no gh — in its
#                             language
#
#   bash tests/plugin.sh
set -euo pipefail
# bash 4.4 and newer; the bash 3.2 of macOS has no such option and goes on without it.
shopt -s inherit_errexit 2>/dev/null || true
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# The TypeScript of the type check: one fixed version, so that every machine checks the same way.
TYPESCRIPT=5.9.3

# A path to a file is taken as it is: Git Bash on Windows runs the orca.cmd of Orca, but command -v does not find it.
cli="${ORCA_CLI_COMMAND:-orca-ide}"
if [[ "$cli" == */* && -f "$cli" ]]; then
    ORCA="$cli"
elif ! ORCA="$(command -v -- "$cli")"; then
    bad "the Orca CLI $cli is missing (ORCA_CLI_COMMAND, otherwise orca-ide): install Orca, its CLI runs these tests"
    finish || exit 1
fi

# Whether the checkout has a .orca/ of its own (orca plugin dev watch in it writes one): this script adds none.
had_orca="$(if [ -e "$KIT_ROOT/.orca" ]; then echo yes; else echo no; fi)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/kit" "$T/home" "$T/xdg"
# The files of the kit: those git knows (an untracked file that is not ignored too) in a working copy, every file
# but .git and .orca in a copy without git.
if [ -e "$KIT_ROOT/.git" ]; then
    git -C "$KIT_ROOT" ls-files -z --cached --others --exclude-standard | while IFS= read -r -d '' file; do
        [ ! -f "$KIT_ROOT/$file" ] || printf '%s\0' "$file"
    done >"$T/files"
else
    (cd "$KIT_ROOT" && find . -type f -not -path './.git/*' -not -path './.orca/*' -print0) >"$T/files"
fi
tar -C "$KIT_ROOT" --null -T "$T/files" -cf - | tar -C "$T/kit" -xf -
P="$T/kit"
M="$P/orca-plugin.json"

# orca <args...>: the Orca CLI with a HOME and XDG directories of its own and no paired server; sets OUT, CODE.
orca() {
    CODE=0
    OUT="$(env -u ORCA_ENVIRONMENT -u ORCA_PAIRING_CODE HOME="$T/home" USERPROFILE="$T/home" \
        XDG_CONFIG_HOME="$T/xdg/config" XDG_DATA_HOME="$T/xdg/data" XDG_CACHE_HOME="$T/xdg/cache" \
        XDG_STATE_HOME="$T/xdg/state" "$ORCA" "$@" 2>"$T/err")" || CODE=$?
}
# f <jq program>: a value of the last answer of orca; m <jq program>: of the manifest. Carriage returns (jq on Windows)
# are dropped, a jq that fails gives «jq failed».
f() { jq -r "$1" <<<"$OUT" 2>/dev/null | tr -d '\r' || echo "jq failed"; }
m() { jq -r "$1" "$M" 2>/dev/null | tr -d '\r' || echo "jq failed"; }
# The last lines of the CLI's stderr, on one line.
err() { tail -n "${1:-5}" "$T/err" | tr '\r\n' '  '; }

echo "# orca plugin validate ($("$ORCA" --version 2>/dev/null | tr -d '\r' || echo "version unknown"))"
orca plugin validate "$P" --json
same "0 true true [] []" "$CODE $(f .ok) $(f .result.valid) $(f '.result.errors | tojson') $(f '.result.warnings // [] | tojson')" \
    "validate: ok, valid, no errors and no warnings"
same "trusted-worker settings:own storage:own workspace:read terminal:send terminal:read agent:read agent:launch workspace:create workspace:write notifications:show automation:read automation:write" \
    "$(f .result.plugin.grants.execution) $(f '[.result.plugin.grants.capabilities[].kind] | join(" ")')" \
    "validate: a trusted worker with its own settings and storage, the workspaces, the terminals, the agents, notifications and the automations"
# What Orca shows a person before the install and in Settings → MCP servers, among the servers of plugins.
same '{"kind":"mcpServers","name":"agent-queue","detail":"http://127.0.0.1:28647/mcp"}' \
    "$(f '.result.plugin.grants.contributions[] | select(.kind == "mcpServers") | tojson')" \
    "validate: the plugin gives Orca's agents the MCP server agent-queue at http://127.0.0.1:28647/mcp"

echo "# the manifest"
same "2 agent-queue Agent Queue trusted-worker 1 plugin/worker.ts" \
    "$(m '[.manifestVersion, .id, .name, .execution, .pluginApi, .main] | map(tostring) | join(" ")')" \
    "format 2, id agent-queue, name Agent Queue, a trusted worker plugin/worker.ts"
check "version is x.y.z, the tag vX.Y.Z of a release ($(m .version))" \
    eval '[[ "$(m .version)" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]'
same "true" "$(m '.engines.orca | ltrimstr(">=") | split(".") | map(tonumber) | . >= [1, 4, 276]')" \
    "engines.orca is at least 1.4.276, the first Orca with project.list and the MCP servers of plugins ($(m .engines.orca))"
# agent:read the status of the Codex that reviews a task (the MCP server's queue.review) and the agents' events after
# which the queues are read again, agent:launch the Codex's start and the agents of the tasks the plugin takes;
# terminal:send also closes a terminal (the Codex's, the agent of a task stopped), opens the plugin's terminals of the
# full tests and of the steps after the merge and types into them, a message into the agent's terminal, and the
# owner's answer into the chat of an agent that waits for a person; terminal:read the plugin's terminals and the
# question of an agent that waits; workspace:create the workspace of a task, workspace:write its name «#N <title>»,
# showing it («Открыть агента») and its terminal; notifications:show «#N влито» and a task that went to «Ждёт тебя»;
# automation:read and automation:write the kit's automation of a project that moves to the plugin («Перевести на
# плагин», #81): found and switched off — Orca asks the person first, the plugin did not create it.
same '["settings:own","storage:own","workspace:read","terminal:send","terminal:read","agent:read","agent:launch","workspace:create","workspace:write","notifications:show","automation:read","automation:write"]' "$(m '[.capabilities[].kind] | tojson')" \
    "the access of this version: its settings and storage, the projects and workspaces, terminals, the agents' status, the reviewing Codex, the workspaces and agents of the tasks it takes, the notifications of a merge and of «Ждёт тебя», the kit's automation of a project it moves"
same '[{"id":"queue","title":"Agent Queue","icon":"layers","entry":"plugin/panel.tsx","ui":"components"}]' \
    "$(m '[.contributes.panels[] | {id, title, icon, entry, ui}] | tojson')" "one components panel «Agent Queue» in the right sidebar"
same '[{"id":"queue","text":"Agent Queue","icon":"layers","command":"queue.sidebar"}]' \
    "$(m '[.contributes.statusBarItems[] | {id, text, icon, command}] | tojson')" "one status bar item «Agent Queue»"
same '[{"id":"queue.sidebar","action":"sidebar.right.toggle"}]' "$(m '[.contributes.commands[] | {id, action}] | tojson')" \
    "pressing the item shows or hides the right sidebar (a built-in action: no worker, no access)"
same '[{"on":"agent.status.changed"}] [{"event":"agent.launch.before"},{"event":"workspace.create.before"}]' \
    "$(m '.contributes.events | tojson') $(m '.contributes.hooks | tojson')" \
    "the status of agents (the reviewing Codex, the agents of the tasks; the queues are read again after it), the launches of agents (Claude that must connect to the server) and the creation of workspaces (the branch agent/issue-N of a task)"
same '[{"name":"agent-queue","url":"http://127.0.0.1:28647/mcp"}]' "$(m '.contributes.mcpServers | tojson')" \
    "one MCP server agent-queue for the agents Orca launches, on this computer only"
# The worker serves the address and names the version of the manifest.
WORKER="$P/plugin/worker.ts"
same "$(m '.contributes.mcpServers[0].url | capture(":(?<p>[0-9]+)/").p') $(m .version)" \
    "$(sed -n 's/^export const MCP_PORT = \([0-9]*\).*/\1/p' "$WORKER" | tr -d '\r') $(sed -n "s/^export const VERSION = '\(.*\)'.*/\1/p" "$WORKER" | tr -d '\r')" \
    "plugin/worker.ts: MCP_PORT is the port of the server's address, VERSION the version of the manifest"
# The setting of the language and plugin/i18n.ts agree: LANGUAGES is its enum, DEFAULT_LANGUAGE its default.
I18N="$P/plugin/i18n.ts"
languages="$(sed -n "s/^export const LANGUAGES = \[\(.*\)\] as const.*/\1/p" "$I18N" | tr -d "' " | tr -d '\r')"
default="$(sed -n "s/^export const DEFAULT_LANGUAGE: Language = '\(.*\)'.*/\1/p" "$I18N" | tr -d '\r')"
same "ru,en ru" "$languages $default" "plugin/i18n.ts: Russian and English, Russian by default"
same "$(jq -nc --arg l "$languages" --arg d "$default" '[{key: "language", type: "string", enum: ($l | split(",")),
    enumLabels: ["Русский", "English"], default: $d}]' | tr -d '\r')" \
    "$(m '[.contributes.settings[] | {key, type, enum, enumLabels, default}] | tojson')" \
    "the setting language: the languages of plugin/i18n.ts, its default the default there"

echo "# orca plugin types and tsc $TYPESCRIPT"
orca plugin types "$P" --json
same "0 true" "$CODE $(f .ok)" "types: .orca/types written ($(err 3))"
if command -v npx >/dev/null 2>&1; then
    CODE=0
    (cd "$P" && npx --yes --package "typescript@$TYPESCRIPT" tsc -p . --pretty false) >"$T/tsc" 2>&1 || CODE=$?
    same "0" "$CODE" "tsc -p .: no type errors ($(tail -n 5 "$T/tsc" | tr '\r\n' '  '))"
else
    bad "npx is missing: the type check needs Node.js with npm (TypeScript $TYPESCRIPT through npx)"
fi

echo "# orca plugin test"
orca plugin test "$P" --json
same "0 true 0" "$CODE $(f .ok) $(f .result.code)" "test: every test of plugin/ passes ($(err))"
# A failure names its tests: each block «not ok» of the TAP on stderr, up to its end «...» (at most 40 lines a block).
if [ "$CODE" != 0 ]; then
    tr -d '\r' <"$T/err" | awk '/^ *not ok /{p=1; n=0} p{print "#   " $0; n++; if ($0 ~ /^ *\.\.\.$/ || n >= 40) p=0}' | head -n 200
fi
same '["plugin/check.test.ts","plugin/config.test.ts","plugin/deliver.test.ts","plugin/fallback.test.ts","plugin/i18n.test.ts","plugin/mcp.test.ts","plugin/move.test.ts","plugin/panel.test.tsx","plugin/project.test.ts","plugin/queue.test.ts","plugin/review.test.ts","plugin/rulefile.test.ts","plugin/sections.test.ts","plugin/selfcheck.test.ts","plugin/take.test.ts","plugin/tools.test.ts","plugin/waiting.test.ts","plugin/worker.test.ts"]' \
    "$(f '.result.files // [] | map(gsub("\\\\"; "/")) | sort | tojson')" "test: every test file of plugin/ ran"
# A worker that always shows the Russian tooltip: its test of the English setting fails, and so does the step.
cp -R "$P" "$T/broken"
sed 's/tooltip: texts(language).statusTooltip/tooltip: texts("ru").statusTooltip/' "$P/plugin/worker.ts" >"$T/broken/plugin/worker.ts"
check "the broken copy really changed the worker" not cmp -s "$P/plugin/worker.ts" "$T/broken/plugin/worker.ts"
orca plugin test "$T/broken" --json
same "1 plugin_tests_failed" "$CODE $(f .error.code)" "test: a worker that ignores the language setting fails the tests"
# A queue.enqueue that creates the issue without checking its body: the tests of the tool fail.
rm -rf "$T/broken"
cp -R "$P" "$T/broken"
sed 's/if (problems.length > 0) {/if (problems.length < 0) {/' "$P/plugin/github.ts" >"$T/broken/plugin/github.ts"
check "the broken copy really changed queue.enqueue" not cmp -s "$P/plugin/github.ts" "$T/broken/plugin/github.ts"
orca plugin test "$T/broken" --json
same "1 plugin_tests_failed" "$CODE $(f .error.code)" "test: a queue.enqueue that skips the check of the body fails the tests"
# A claim where the last claimant of a task leads instead of the first: two computers would both start an agent — the
# tests of the claim fail.
rm -rf "$T/broken"
cp -R "$P" "$T/broken"
sed 's/let first = attemptClaims(after)\[0\]/let first = attemptClaims(after).at(-1)/' "$P/plugin/take.ts" >"$T/broken/plugin/take.ts"
check "the broken copy really changed the claim" not cmp -s "$P/plugin/take.ts" "$T/broken/plugin/take.ts"
orca plugin test "$T/broken" --json
same "1 plugin_tests_failed" "$CODE $(f .error.code)" "test: a claim the later computer wins fails the tests"
# An answer from the panel typed again without reading the agent's terminal first: the agent would get it twice — the
# tests of «Ждёт тебя» fail.
rm -rf "$T/broken"
cp -R "$P" "$T/broken"
sed 's/if (a.typedAt !== null \&\& (await seen()))/if (a.typedAt === -1 \&\& (await seen()))/' "$P/plugin/take.ts" >"$T/broken/plugin/take.ts"
check "the broken copy really changed the answer" not cmp -s "$P/plugin/take.ts" "$T/broken/plugin/take.ts"
orca plugin test "$T/broken" --json
same "1 plugin_tests_failed" "$CODE $(f .error.code)" "test: an answer typed again without reading the terminal first fails the tests"

echo "# orca plugin check"
orca plugin check "$P" --json
same "0 true" "$CODE $(f .ok)" "check: ok ($(err))"
same '["queue connect","queue connect en","queue default","queue en","queue kit","queue no gh","queue queue","queue queue en","queue ru"]' \
    "$(f '[.result.panels[] | "\(.panel) \(.scenario)"] | sort | tojson')" \
    "check: the panel queue rendered in every scenario of plugin/panel.check.ts"
same "[] []" "$(f '[.result.panels[].issues[]] | tojson') $(f '[.result.panels[].warnings[]] | tojson')" \
    "check: no issues and no warnings"
# summary <scenario>: what the scenario drew first, one line each.
summary() { f "[.result.panels[] | select(.scenario == \"$1\") | .summary[]] | join(\"; \")"; }
for scenario in "default Проект не подключён" "ru Проект не подключён" "en Project not connected"; do
    name="${scenario%% *}"
    same "Heading \"Agent Queue\"; EmptyState \"${scenario#* }\"" "$(summary "$name")" \
        "check, scenario $name: no git project in Orca — «Agent Queue» and «${scenario#* }»"
done
same 'Heading "Agent Queue"; Callout accent "Проект ещё не подключён"' "$(summary connect)" \
    "check, scenario connect: the form «Проект ещё не подключён» of screen A1"
same 'Heading "Agent Queue"; Callout accent "The project is not connected yet"' "$(summary "connect en")" \
    "check, scenario connect en: the form in English"
same 'Heading "Agent Queue"; Tabs "Какие задачи показать": "Все" selected; Text warning "●"' "$(summary queue)" \
    "check, scenario queue: the queue of a connected project, screen A2, its filter on «Все»"
same 'Heading "Agent Queue"; Tabs "Which tasks to show": "All" selected; Text warning "●"' "$(summary "queue en")" \
    "check, scenario queue en: the queue in English"
same 'Heading "Agent Queue"; Callout neutral "Проект на ките"; Tabs "Какие задачи показать": "Все" selected; Text warning "●"' \
    "$(summary kit)" "check, scenario kit: a project of the kit over its queue, its form one press away"
same 'Heading "Agent Queue"; Callout accent "Проект ещё не подключён"; Callout warning "Нет gh"' "$(summary "no gh")" \
    "check, scenario no gh: the form says that gh is missing"

same "$had_orca" "$(if [ -e "$KIT_ROOT/.orca" ]; then echo yes; else echo no; fi)" "the checkout is untouched: no .orca/ of the CLI added"
finish
