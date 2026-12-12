#!/usr/bin/env bash
# Check that the Orca plugin checks the report of an agent as the kit checks a self-check file. Before it merges a task
# the plugin compares the agent's report with «Готово, когда» and the picture of the task (plugin/selfcheck.ts, a port of
# `problems` of SELF_CHECK_JQ in lib/queue.sh) and puts the section «Самопроверка» into the PR (a port of
# `self_check_section`); `agent-queue merge` must accept what the plugin accepts. Every example of
# plugin/fixtures/selfcheck.json — a thread, the tested SHA and a report — holds what the plugin says of it
# (plugin/selfcheck.test.ts checks that); this check reads every example with the kit's own jq, taken from lib/queue.sh
# as it is now, and compares every problem word for word and, for a valid report, the section. A change of the kit that
# the port does not follow fails here.
#
#   bash tests/selfcheck-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

QUEUE="$KIT_ROOT/lib/queue.sh"
FIXTURES="$KIT_ROOT/plugin/fixtures/selfcheck.json"
# shellcheck disable=SC2016
eval "$(sed -n "/^SELF_CHECK_JQ='\$/,/^    end;'\$/p" "$QUEUE")"
check "lib/queue.sh defines SELF_CHECK_JQ" eval '[ -n "${SELF_CHECK_JQ:-}" ]'
# The section of the kit, taken from self_check_section of lib/queue.sh as it is now (its jq program between the quotes).
SECTION_JQ="$(sed -n '/^self_check_section() {$/,/^}$/p' "$QUEUE" | sed -n "/SELF_CHECK_JQ\"'\$/,/join(\"\\\\n\")' \"\$1\"\$/p" | sed -e "1d" -e "\$s/' \"\$1\"\$//")"
check "lib/queue.sh defines self_check_section" eval '[ -n "$SECTION_JQ" ]'

count="$(jq length "$FIXTURES")"
check "plugin/fixtures/selfcheck.json holds at least 15 examples ($count)" eval '[ "$count" -ge 15 ]'
for ((i = 0; i < count; i++)); do
    example="$(jq -c ".[$i]" "$FIXTURES")"
    name="$(jq -r .name <<<"$example")"
    expected="$(jq -c "$SELF_CHECK_JQ"'{author: {login: "owner"}, body: .body,
        comments: ((.comments // []) | map({author: {login: (.author // "owner")}, body: .body, createdAt: .at}))} | expected' <<<"$example")"
    problems="$(jq -c .report <<<"$example" \
        | jq -r --arg issue 44 --arg sha "$(jq -r .sha <<<"$example")" --argjson e "$expected" "$SELF_CHECK_JQ"'problems($e; $issue; $sha)' \
        | jq -Rsc 'split("\n") | map(select(. != ""))')"
    same "$(jq -c .problems <<<"$example")" "$problems" "agent-queue self-check finds the problems plugin/fixtures/selfcheck.json names: $name"
    if [ "$problems" = '[]' ]; then
        section="$(jq -c .report <<<"$example" | jq -r --arg summary "$(jq -r .summary <<<"$example")" "$SELF_CHECK_JQ$SECTION_JQ")"
        same "$(jq -r .section <<<"$example")" "$section" "agent-queue self-check prints the section plugin/fixtures/selfcheck.json holds: $name"
    fi
done

finish
