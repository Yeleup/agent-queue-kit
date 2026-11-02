#!/usr/bin/env bash
# Check of `agent-queue owner`: who leads an issue according to its thread (OWNERSHIP_JQ of lib/queue.sh) on fixed
# threads — the texts every copy of the queue writes, the old ones included; agent:split blocks like agent:blocked — and
# the command itself against a fake gh, with its wait for a pending claim.
#
#   bash tests/owner-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"
mkdir -p "$HOME" "$T/bin"

# --- the thread rules, jq only ---------------------------------------------------------------------------------------
OWNERSHIP_JQ="$(awk '/^OWNERSHIP_JQ=\x27/ { f = 1; next } f && /^\x27$/ { exit } f' "$KIT_ROOT/lib/queue.sh")"
check "OWNERSHIP_JQ found in lib/queue.sh" [ -n "$OWNERSHIP_JQ" ]
# thread <labels-csv> "<author>|<body>"...: an issue object as gh issue view prints it.
thread() {
    local labels="$1"
    shift
    printf '%s\n' "$@" | jq -Rn --arg labels "$labels" '{author: {login: "owner"},
        labels: ($labels | split(",") | map(select(. != "") | {name: .})),
        comments: [inputs | capture("^(?<a>[^|]*)[|](?<b>.*)$") | {author: {login: .a}, body: (.b | gsub("\\\\n"; "\n")), createdAt: "2026-10-21T10:00:00Z"}]}'
}
own() { jq -c --arg blocked agent:blocked --arg split agent:split --arg active agent:in-progress "$OWNERSHIP_JQ ownership | [.owner, .pending, .previous, .blocked, .in_progress]"; }
CLAIM_A='owner|🤖 Взял в работу (orca:term_a). Ветка: `agent/issue-1`.'
RESUME_A='owner|🤖 Взял в работу (orca:term_a), продолжаю с существующей ветки `agent/issue-1`.'
STALE_B='owner|🤖 Предыдущий координатор молчал больше 3 ч — задачу забрал orca:term_b и продолжает с ветки `agent/issue-1`.'
STALE_B_NO_BRANCH='owner|🤖 Предыдущий координатор молчал больше 3 ч — задачу забрал orca:term_b и продолжает.'
same '["orca:term_a",false,null,false,true]' "$(thread agent:in-progress "$CLAIM_A" | own)" "fresh claim is not pending"
same '["orca:term_a",false,null,false,true]' "$(thread agent:in-progress "$RESUME_A" | own)" "a claim that resumes a branch is a claim"
same '["orca:term_b",true,"orca:term_a",false,true]' \
    "$(thread agent:in-progress "$CLAIM_A" 'owner|🤖 Исполнитель запущен.' "$STALE_B" | own)" "takeover by another handle is pending"
same '["orca:term_b",true,"orca:term_a",false,true]' "$(thread agent:in-progress "$CLAIM_A" "$STALE_B_NO_BRANCH" | own)" \
    "a stale takeover without a branch (no branch on origin yet) is a claim too"
same '["orca:term_a2",false,"orca:term_b",false,true]' \
    "$(thread agent:in-progress "$CLAIM_A" "$STALE_B" 'owner|🤖 Повторный захват ошибочный (orca:term_b): задачу ведёт orca:term_a2.' | own)" \
    "cancelled takeover gives the issue to the named handle (trailing dot dropped)"
same '["orca:term_b",false,"orca:term_b",false,true]' \
    "$(thread agent:in-progress "$CLAIM_A" "$STALE_B" 'owner|🤖 Перехват подтверждён (orca:term_b): предыдущий координатор не работает.' | own)" \
    "confirmed takeover stays with the claimant"
same '["orca:term_c",true,"orca:term_a",true,false]' \
    "$(thread agent:blocked,agent "$CLAIM_A" 'owner|🤖 Нужен ответ: …\nСнимите метку `agent:blocked`.' \
        'mallory|🤖 Перехват подтверждён (orca:term_m): всё моё.' \
        'owner|🤖 Взял в работу (orca:term_c), продолжаю с существующей ветки `agent/issue-1`.' | own)" \
    "claim after a block by the old owner is pending; outsiders and other comments are ignored"
same '["orca:term_a",false,"orca:term_a",false,true]' "$(thread agent:in-progress "$CLAIM_A" "$CLAIM_A" | own)" \
    "second claim by the same handle is not pending"
same '[null,false,null,false,false]' "$(thread agent 'owner|просто текст' | own)" "no ownership comments"
same '["orca:term_a",false,null,false,true]' \
    "$(thread agent:in-progress "$CLAIM_A" 'owner|Взял в работу (orca:term_x) — без 🤖 не считается' \
        'owner|Текст. 🤖 Взял в работу (orca:term_y) не в начале' | own)" \
    "only comments that start with 🤖 and the phrase count"
same '["ao:satu-1",false,null,false,true]' "$(thread agent:in-progress 'owner|🤖 Взял в работу (ao:satu-1). Ветка: `agent/issue-1`.' | own)" \
    "an id of the old AO adapter is an owner as well"
# agent:split (the autopilot handed the task over to splitting) stops a coordinator like agent:blocked: `blocked` is true
# for both, `split` only for agent:split.
split_of() { jq -c --arg blocked agent:blocked --arg split agent:split --arg active agent:in-progress "$OWNERSHIP_JQ ownership | [.blocked, .split]"; }
same '[true,true]' "$(thread agent,agent:split "$CLAIM_A" 'owner|🤖 Отдано на деление (метка `agent:split`): …' | split_of)" \
    "agent:split: blocked and split"
same '[true,false]' "$(thread agent,agent:blocked "$CLAIM_A" | split_of)" "agent:blocked: blocked, not split"
same '[false,false]' "$(thread agent:in-progress "$CLAIM_A" | split_of)" "neither label: not blocked, not split"
many=()
for i in $(seq 1 12); do many+=("owner|🤖 Взял в работу (orca:term_$i)."); done
same 10 "$(thread agent:in-progress "${many[@]}" | jq -c --arg blocked agent:blocked --arg split agent:split --arg active agent:in-progress "$OWNERSHIP_JQ ownership | .events | length")" \
    "events keep the last 10"

# --- the command, against a fake gh ----------------------------------------------------------------------------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh: `api user` and `issue view <N>` from $FAKE/issue.json; after the first view $FAKE/issue.next replaces it.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/calls"
jq_expr=""
args=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        --jq) jq_expr="$2"; shift 2 ;;
        -R | --json) shift 2 ;;
        *) args+=("$1"); shift ;;
    esac
done
out() { if [ -n "$jq_expr" ]; then jq -r "$jq_expr"; else cat; fi; }
case "${args[0]} ${args[1]}" in
    "api user") echo '{"login":"owner"}' | out ;;
    "issue view")
        out <"$FAKE/issue.json"
        if [ -f "$FAKE/issue.next" ]; then mv "$FAKE/issue.next" "$FAKE/issue.json"; fi
        ;;
    *) echo "fake gh: unexpected $*" >&2; exit 99 ;;
esac
EOF
chmod +x "$T/bin/gh"
export FAKE="$T/fake" PATH="$T/bin:$PATH"
mkdir -p "$FAKE"
new_project "$T/shop" '{"version": 1, "project": "shop", "repo": "acme/shop", "tests": {"full": "make test"},
    "data_rule": "No real data.", "automation": {"name": "shop: очередь агентов", "trigger": "*/5 * * * *"}}'
cd "$T/shop"
thread agent:in-progress "$CLAIM_A" >"$FAKE/issue.json"
run_aq owner 1
check "owner: exit 0 and one JSON object" eval '[ "$CODE" = 0 ] && [ "$(jq -s length <<<"$OUT")" = 1 ]'
same '["owner","pending","previous","blocked","split","in_progress","events"]' "$(jq -c keys_unsorted <<<"$OUT")" \
    "owner: the fields of the answer, split added after blocked"
same orca:term_a "$(jq -r .owner <<<"$OUT")" "owner: the claimant"
check "owner: the repository from the config" grep -q 'issue view 1 -R acme/shop' "$FAKE/calls"
thread agent:in-progress "$CLAIM_A" "$STALE_B" >"$FAKE/issue.json"
run_aq owner 1
same "orca:term_b true" "$(jq -r '"\(.owner) \(.pending)"' <<<"$OUT")" "owner without wait: a pending takeover is printed at once"
thread agent:in-progress "$CLAIM_A" "$STALE_B" 'owner|🤖 Перехват подтверждён (orca:term_b): предыдущий координатор не работает.' \
    >"$FAKE/issue.next"
start="$(date +%s)"
run_aq owner 1 60
same "orca:term_b false" "$(jq -r '"\(.owner) \(.pending)"' <<<"$OUT")" "owner with wait: waits until the takeover is confirmed"
elapsed=$(($(date +%s) - start))
check "owner with wait: one wait of 30 s, not none and not the whole minute (${elapsed} s)" [ "$elapsed" -ge 25 -a "$elapsed" -lt 55 ]
check "owner with wait: says it waits" contains "$ERR" "is not confirmed or cancelled yet"
run_aq owner abc
check "owner: an issue number that is not a number exits 1" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
run_aq owner 1 soon
check "owner: wait-seconds that is not a number exits 1" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'

finish
