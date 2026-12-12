#!/usr/bin/env bash
# Check that the Orca plugin reads who leads a task as the kit does. The plugin claims tasks in the kit's format and
# decides a race between computers by the thread (plugin/take.ts, its `ownership` a port of OWNERSHIP_JQ of
# lib/queue.sh); `agent-queue owner` must name the same owner. Every example of plugin/fixtures/ownership.json — the
# comments of a thread in the plugin's and the kit's words — holds what the plugin reads (plugin/take.test.ts checks
# that); this check reads every example with the kit's own jq, taken from lib/queue.sh as it is now, and compares the
# owner, `pending` and `previous`. A change of the kit's reading that the port does not follow fails here.
#
#   bash tests/ownership-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

QUEUE="$KIT_ROOT/lib/queue.sh"
FIXTURES="$KIT_ROOT/plugin/fixtures/ownership.json"
# shellcheck disable=SC2016
eval "$(sed -n "/^OWNERSHIP_JQ='\$/,/^'\$/p" "$QUEUE")"
check "lib/queue.sh defines OWNERSHIP_JQ" eval '[ -n "${OWNERSHIP_JQ:-}" ]'

count="$(jq length "$FIXTURES")"
check "plugin/fixtures/ownership.json holds at least 5 examples ($count)" eval '[ "$count" -ge 5 ]'
for ((i = 0; i < count; i++)); do
    example="$(jq -c ".[$i]" "$FIXTURES")"
    name="$(jq -r .name <<<"$example")"
    kit="$(jq -c '{author: {login: "owner"}, labels: [],
        comments: [.comments | to_entries[] | {author: {login: (.value.author // "owner")}, body: .value.body,
            createdAt: "2026-12-12T10:00:\(10 + .key)Z"}]}' <<<"$example" \
        | jq -c --arg blocked agent:blocked --arg active agent:in-progress "$OWNERSHIP_JQ"'ownership | {owner, pending, previous}')"
    plugin="$(jq -c '{owner, pending, previous}' <<<"$example")"
    same "$plugin" "$kit" "agent-queue owner reads the example as plugin/fixtures/ownership.json says: $name"
done

finish
