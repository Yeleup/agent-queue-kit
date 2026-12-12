#!/usr/bin/env bash
# Check that the Orca plugin reads a task body as the kit does. The plugin checks a body before its tool queue.enqueue
# creates the issue (plugin/sections.ts, a port of SELF_CHECK_JQ and of the dependency lines of JQ_DEFS in lib/queue.sh);
# its tests (plugin/sections.test.ts, tests/plugin.sh) compare it with the examples of plugin/fixtures/sections.json.
# This check reads every example's body with the kit's own jq, taken from lib/queue.sh as it is now, and compares the
# result with what the example holds: the section, its points, the picture, every problem word for word and the
# dependencies. A change of the kit's reading that the port does not follow fails here, never silently.
#
#   bash tests/sections-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

QUEUE="$KIT_ROOT/lib/queue.sh"
FIXTURES="$KIT_ROOT/plugin/fixtures/sections.json"

# The jq programs of lib/queue.sh, as the kit defines them (single-quoted assignments, evaluated as the kit does).
# shellcheck disable=SC2016
program() { sed -n "/^$1='\$/,/^$2\$/p" "$QUEUE"; }
eval "$(program SELF_CHECK_JQ "    end;'")"
eval "$(program MVP_LINES_JQ "'")"
eval "$(sed -n '/^JQ_DEFS="\$MVP_LINES_JQ"'"'"'$/,/^'"'"'$/p' "$QUEUE")"
check "lib/queue.sh defines SELF_CHECK_JQ and JQ_DEFS" eval '[ -n "${SELF_CHECK_JQ:-}" ] && [ -n "${JQ_DEFS:-}" ]'

count="$(jq length "$FIXTURES")"
check "plugin/fixtures/sections.json holds at least 20 examples ($count)" eval '[ "$count" -ge 20 ]'

for ((i = 0; i < count; i++)); do
    example="$(jq -c ".[$i]" "$FIXTURES")"
    name="$(jq -r .name <<<"$example")"
    expected="$(jq -c "$SELF_CHECK_JQ"'{author: {login: "owner"}, body: .body, comments: []} | expected' <<<"$example")"
    deps="$(jq -c --arg blocked agent:blocked --arg active agent:in-progress --argjson stale_seconds 0 --argjson states '{}' \
        "$JQ_DEFS"'{body: .body} | deps' <<<"$example")"
    kit="$(jq -cS --argjson e "$expected" --argjson d "$deps" -n '{section: $e.section, points: $e.points,
        picture: (if $e.picture == null then null else $e.picture | {heading, section, link, id, expiry} end),
        doubts: $e.doubts, dependencies: $d}')"
    plugin="$(jq -cS '{section, points, picture, doubts, dependencies}' <<<"$example")"
    same "$kit" "$plugin" "the kit reads the example as plugin/fixtures/sections.json says: $name"
done

finish
