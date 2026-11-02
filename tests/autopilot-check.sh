#!/usr/bin/env bash
# Check of the coordinator under the autopilot (docs/autopilot.md, «Координатор под автопилотом») against a fake gh that
# keeps the issues, comments and labels of the repository in files: `autopilot task` reads whether a task is under the
# autopilot (a line «MVP: #E», #E an open MVP issue of the owner with agent:autopilot; removing the label turns it off at
# once), its part line «Часть #N», its packages, the owner-only list of its MVP and the new attempts, and changes nothing;
# `autopilot decide` posts the same decision «🤖 Решение по #N: …» into the decision log and the task, once each;
# `autopilot split` hands a task over to splitting (agent:split, created on first need, instead of agent:in-progress)
# and refuses a part of a split task; `autopilot defer` releases a task and defers it for an hour; every one of them
# refuses (exit 4, nothing written) a task that is not under the autopilot; claim and has-work never take a task with
# agent:split or one whose last deferral of its author is still to come (an earlier or a stranger's does not count; the
# last one also beyond the first 100 comments that `gh issue list` gives, read in full only for such an issue),
# `list` shows the deferral, `owner` reports agent:split as blocked; an issue without the autopilot is claimed as
# before; a gh failure is exit 1 (has-work 2), never «not under the autopilot», «refused» or «nothing to claim».
#
#   bash tests/autopilot-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake" AGENT_QUEUE_CACHE_DIR="$T/cache"
mkdir -p "$HOME" "$T/bin" "$FAKE"

# --- the fake gh -----------------------------------------------------------------------------------------------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh over $FAKE/issues.json (issues as `gh issue view --json` prints them, comments included) and $FAKE/labels (one
# name per line); every call is appended to $FAKE/calls. The REST forms (`api repos/<repo>/issues/<n>` and its
# `/comments`) are derived from the same records. Like gh 2.98, `issue list` gives only the first 100 comments of an
# issue, `issue view` and the REST listing all of them. $FAKE/fail is a regex: a matching call fails (exit 1, HTTP 502)
# and changes nothing; with $FAKE/fail-page the REST listing of more than 100 comments prints the first page, then
# fails on the second.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/calls"
if [ -f "$FAKE/fail" ] && [[ "$*" =~ $(cat "$FAKE/fail") ]]; then
    echo "HTTP 502: Bad Gateway (fake)" >&2
    exit 1
fi
sub="${1:-} ${2:-}"
shift 2 || shift "$#"
jq_expr="" state=open author="" search="" body_file="" body="" limit=30 labels=() add_labels=() remove_labels=() pos=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        -R | --color | --description | --json) shift 2 ;;
        --limit) limit="$2"; shift 2 ;;
        --paginate | --force) shift ;;
        --jq) jq_expr="$2"; shift 2 ;;
        --state) state="$2"; shift 2 ;;
        --author) author="$2"; shift 2 ;;
        --search) search="$2"; shift 2 ;;
        --label) labels+=("$2"); shift 2 ;;
        --add-label) add_labels+=("$2"); shift 2 ;;
        --remove-label) remove_labels+=("$2"); shift 2 ;;
        --body-file) body_file="$2"; shift 2 ;;
        --body) body="$2"; shift 2 ;;
        -*) echo "fake gh: unexpected flag $1" >&2; exit 98 ;;
        *) pos+=("$1"); shift ;;
    esac
done
emit() { if [ -n "$jq_expr" ]; then jq -r "$jq_expr"; else cat; fi; }
save() { jq -c . >"$FAKE/issues.tmp" && mv "$FAKE/issues.tmp" "$FAKE/issues.json"; }
json_of() { printf '%s\n' "$@" | jq -R . | jq -sc 'map(select(. != ""))'; }
rest() { jq -c '{number, title, body, state: (.state | ascii_downcase), user: {login: .author.login}, labels: [.labels[] | {name}]}
    + (if .pr then {pull_request: {url: "x"}} else {} end)'; }
issue_of() { jq -c --argjson n "$1" '.[] | select(.number == $n)' "$FAKE/issues.json"; }
case "$sub" in
    "api user") echo '{"login":"owner"}' | emit ;;
    "api repos/acme/shop/issues/"*/comments*)
        n="${sub#api repos/acme/shop/issues/}"
        n="${n%%/*}"
        issue="$(issue_of "$n")"
        [ -n "$issue" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
        rest_comments="$(jq -c '[.comments | to_entries[] | {id: (.key + 1), user: {login: .value.author.login}, body: .value.body,
            created_at: .value.createdAt}]' <<<"$issue")"
        if [ -f "$FAKE/fail-page" ] && [ "$(jq length <<<"$rest_comments")" -gt 100 ]; then
            jq -c '.[:100]' <<<"$rest_comments" | emit
            echo "HTTP 502: Bad Gateway (fake, page 2)" >&2
            exit 1
        fi
        emit <<<"$rest_comments"
        ;;
    "api repos/acme/shop/issues/"*)
        issue="$(issue_of "${sub##*/}")"
        [ -n "$issue" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
        rest <<<"$issue" | emit
        ;;
    "label list") jq -R . "$FAKE/labels" | jq -sc --arg s "$search" 'map(select(. != "" and contains($s)) | {name: .})' | emit ;;
    "label create") grep -qxF -- "${pos[0]}" "$FAKE/labels" || printf '%s\n' "${pos[0]}" >>"$FAKE/labels" ;;
    "issue list")
        jq -c --arg state "$state" --arg author "$author" --arg search "$search" --argjson labels "$(json_of "${labels[@]}")" '
            [.[] | select(.pr | not) | select($state == "all" or (.state | ascii_downcase) == $state)
                | select($author == "" or .author.login == $author)
                | [.labels[].name] as $names
                | select(all($labels[]; . as $l | $names | index($l) != null))
                | select(($search | startswith("label:") | not)
                    or any($search | ltrimstr("label:") | split(",")[]; . as $l | $names | index($l) != null))]
            | sort_by(-.number) | .[:($limit | tonumber)] | map(.comments |= .[:100])' --arg limit "$limit" "$FAKE/issues.json" | emit
        ;;
    "issue view") issue_of "${pos[0]}" | emit ;;
    "issue edit")
        for label in "${add_labels[@]}"; do
            grep -qxF -- "$label" "$FAKE/labels" || { echo "could not add label: '$label' not found" >&2; exit 1; }
        done
        jq --argjson n "${pos[0]}" --argjson add "$(json_of "${add_labels[@]}")" --argjson remove "$(json_of "${remove_labels[@]}")" \
            'map(if .number == $n then .labels = ([.labels[] | select(.name as $l | $remove | index($l) | not)]
                + [$add[] | {name: .}] | unique_by(.name)) else . end)' "$FAKE/issues.json" | save
        ;;
    "issue comment")
        [ -z "$body_file" ] || body="$(cat "$body_file")"
        jq --argjson n "${pos[0]}" --arg b "$body" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
            'map(if .number == $n then .comments += [{author: {login: "owner"}, body: $b, createdAt: $at}] else . end)' \
            "$FAKE/issues.json" | save
        echo "https://github.com/acme/shop/issues/${pos[0]}#issuecomment-1"
        ;;
    "pr list") echo '[]' | emit ;;
    *)
        echo "fake gh: unexpected $sub" >&2
        exit 99
        ;;
esac
EOF
chmod +x "$T/bin/gh"
export PATH="$T/bin:$PATH"

CONFIG='{"version": 1, "project": "shop", "repo": "acme/shop", "tests": {"full": "make test"},
    "data_rule": "No real data.", "automation": {"name": "shop: очередь агентов", "trigger": "*/5 * * * *"}}'
new_project "$T/shop" "$CONFIG"
cd "$T/shop"

# The bodies enqueue-plan writes (docs/autopilot.md), shortened.
MVP_BODY='<!-- agent-queue:mvp plan=0123456789abcdef -->
Задача «MVP» автопилота.

## Критерии приёмки MVP

Покупатель оформляет заказ.

## Только владелец

- Аккаунт платёжной системы и его ключи
- Домен и почта

## Задачи по этапам

<!-- agent-queue:checklist -->
<!-- /agent-queue:checklist -->'
task_body() { # task_body <mvp> [extra line]
    printf '<!-- agent-queue:mvp-task mvp=%s key=auth stage=1 -->\nMVP: #%s\n%s\n## Что сделать\n\nВход владельца.\n\n## Пакеты\n\nЗадача ставит пакеты: `laravel/breeze`, `acme/forms.v2`. Другой пакет — только по решению Fable, записанному в журнал решений задачи «MVP» #%s (комментарий «🤖 Решение по #N»).\n\nЭтап 1 плана MVP #%s, ключ `auth`.\n' \
        "$1" "$1" "${2:-}" "$1" "$1"
}

# world: the repository of the checks, every issue the owner's unless named otherwise.
#   #41  open MVP issue, agent:mvp + agent:autopilot          #42  its task, in progress
#   #43  a queue issue without «MVP: #E»                       #44  a part of the split #40 of MVP #41
#   #45  task of #46, an MVP issue without agent:autopilot     #47  task of #48, a closed MVP issue with the label
#   #49  a stranger's issue with agent:mvp + agent:autopilot   #50  task of #49
#   #51  task whose line names #999, no issue                  #52  task with two lines «MVP: #E»
world() {
    rm -f "$FAKE"/*
    printf '%s\n' agent agent:in-progress agent:blocked agent:mvp agent:autopilot >"$FAKE/labels"
    jq -n --arg mvp "$MVP_BODY" --arg t41 "$(task_body 41)" --arg part "$(task_body 41 'Часть #40')" \
        --arg t46 "$(task_body 46)" --arg t48 "$(task_body 48)" --arg t49 "$(task_body 49)" --arg t999 "$(task_body 999)" \
        --arg two "$(task_body 41 'MVP: #46')" '
        def issue($n; $body; $labels): {number: $n, title: "Задача \($n)", body: $body, state: "OPEN",
            labels: ($labels | map({name: .})), author: {login: "owner"}, comments: []};
        [issue(41; $mvp; ["agent:mvp", "agent:autopilot"]),
         issue(42; $t41; ["agent", "agent:in-progress"]),
         issue(43; "Обычная задача без автопилота."; ["agent"]),
         issue(44; $part; ["agent", "agent:in-progress"]),
         issue(45; $t46; ["agent"]),
         issue(46; $mvp; ["agent:mvp"]),
         issue(47; $t48; ["agent"]),
         (issue(48; $mvp; ["agent:mvp", "agent:autopilot"]) | .state = "CLOSED"),
         (issue(49; $mvp; ["agent:mvp", "agent:autopilot"]) | .author.login = "stranger"),
         issue(50; $t49; ["agent"]),
         issue(51; $t999; ["agent"]),
         issue(52; $two; ["agent"])]
        | map(. + {createdAt: "2026-01-01T00:00:\(.number - 40 | tostring | if length < 2 then "0" + . else . end)Z",
                   updatedAt: "2026-01-01T00:00:00Z"})' >"$FAKE/issues.json"
}
labels_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | [.labels[].name] | join(",")' "$FAKE/issues.json"; }
comments_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .comments | length' "$FAKE/issues.json"; }
last_comment() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .comments[-1].body // ""' "$FAKE/issues.json"; }
# writes() is empty when no call changed GitHub.
writes() { grep -E '^(issue (create|edit|comment|close)|label create)' "$FAKE/calls" || true; }
# only_open <numbers...>: every other issue of the world closed (claim and has-work see these alone).
only_open() {
    jq --argjson keep "$(printf '%s\n' "$@" | jq -sc .)" \
        'map(if (.number as $n | $keep | index($n)) or (.labels | any(.name == "agent:mvp")) then . else .state = "CLOSED" end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
add_comment() { # add_comment <number> <author> <body>
    jq --argjson n "$1" --arg a "$2" --arg b "$3" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        'map(if .number == $n then .comments += [{author: {login: $a}, body: $b, createdAt: $at}] else . end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
set_labels() { # set_labels <number> <labels csv>
    jq --argjson n "$1" --arg l "$2" 'map(if .number == $n then .labels = ($l | split(",") | map(select(. != "") | {name: .})) else . end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
in_hours() { date -u -d "$1 hours" +%Y-%m-%dT%H:%M:%SZ; }

echo "# autopilot task: under the autopilot or not, and why"
world
run_aq autopilot task 42
check "task of an open MVP issue with agent:autopilot: exit 0, one JSON object (exit $CODE, $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -s length <<<"$OUT")" = 1 ]'
same '{"issue":42,"mvp":41,"autopilot":true,"reason":null,"part_of":null,"attempts":0,"packages":["laravel/breeze","acme/forms.v2"],"packages_in_task":false,"owner_only":["Аккаунт платёжной системы и его ключи","Домен и почта"]}' \
    "$OUT" "the state: MVP #41, the packages of «Пакеты», the owner-only list of #41; packages_in_task false by default (shared)"
check "autopilot task changes nothing" [ -z "$(writes)" ]
run_aq autopilot task 44
same "true 40" "$(jq -r '"\(.autopilot) \(.part_of)"' <<<"$OUT")" "a part: under the autopilot, part_of the split issue"
# not_under <issue> <reason part> <name>
not_under() {
    # shellcheck disable=SC2034 # read by the eval in check
    WANT="$2"
    run_aq autopilot task "$1"
    check "$3: exit 0, autopilot false, reason «$2» (exit $CODE, $OUT$ERR)" \
        eval '[ "$CODE" = 0 ] && [ "$(jq -r .autopilot <<<"$OUT")" = false ] && contains "$(jq -r .reason <<<"$OUT")" "$WANT"'
}
not_under 43 'has no line «MVP: #E»' "a queue issue without the line"
same null "$(jq -r .mvp <<<"$OUT")" "… and no MVP"
not_under 45 "has no label agent:autopilot: the autopilot is off" "an MVP issue without agent:autopilot"
same 46 "$(jq -r .mvp <<<"$OUT")" "… its MVP is still named"
not_under 47 "#48 is closed" "a closed MVP issue, label or not"
not_under 50 "not an MVP issue" "an MVP issue opened by someone else"
same '[]' "$(jq -c .owner_only <<<"$OUT")" "… and its owner-only list is not read"
not_under 51 "#999 is not an issue of this repository" "a line naming no issue"
not_under 52 "several lines «MVP: #E»" "two lines «MVP: #E»"
not_under 41 "has no line «MVP: #E»" "the MVP issue itself"
set_labels 41 agent:mvp
not_under 42 "has no label agent:autopilot" "the label removed from #41: the task in progress is no longer under the autopilot"
world
add_comment 42 owner '🤖 Новая попытка от свежего origin/master (orca:term_a): конфликт ребейза.'
add_comment 42 stranger '🤖 Новая попытка — чужая, не считается.'
add_comment 42 owner 'Текст. 🤖 Новая попытка не в начале — не считается.'
run_aq autopilot task 42
same 1 "$(jq -r .attempts <<<"$OUT")" "attempts: only the owner's comments that start with «🤖 Новая попытка»"
jq '.worktree_dependencies = "own"' .agent-queue/config.json >"$T/c.json" && mv "$T/c.json" .agent-queue/config.json
run_aq autopilot task 42
same true "$(jq -r .packages_in_task <<<"$OUT")" "worktree_dependencies own + autopilot: packages_in_task"
set_labels 41 agent:mvp
run_aq autopilot task 42
same false "$(jq -r .packages_in_task <<<"$OUT")" "worktree_dependencies own without the autopilot: no packages in the task"
printf '%s\n' "$CONFIG" >.agent-queue/config.json
world
printf '^api repos/acme/shop/issues/41$' >"$FAKE/fail"
run_aq autopilot task 42
check "gh fails reading the MVP issue: exit 1, nothing on stdout (never «not under the autopilot»)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
printf '^api repos/acme/shop/issues/42/comments' >"$FAKE/fail"
run_aq autopilot task 42
check "gh fails reading the comments: exit 1, nothing on stdout" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
rm -f "$FAKE/fail"
run_aq autopilot task 999
check "an issue that does not exist: exit 1" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "#999 is not an issue"'
run_aq autopilot task x
same 1 "$CODE" "an issue that is not a number: exit 1"
run_aq autopilot task 42 43
same 1 "$CODE" "an extra argument: exit 1"
run_aq autopilot
check "no subcommand: exit 1 with the usage" eval '[ "$CODE" = 1 ] && contains "$ERR" "usage: agent-queue autopilot task"'

echo "# autopilot decide: one text in the decision log and in the task, once each"
cat >"$T/decision.md" <<'EOF'
**Вопрос:** нужен ли пакет `acme/dates` для разбора дат заказа?
**Решение:** не ставить: разобрать даты встроенными средствами.
**Обоснование:** пакета нет в задаче; встроенного разбора хватает для формата заказа.
EOF
world
: >"$FAKE/calls"
run_aq autopilot decide 42 package "$T/decision.md"
check "decide: exit 0 (exit $CODE, $ERR)" [ "$CODE" = 0 ]
same '{"issue":42,"mvp":41,"posted":[41,42],"present":[]}' "$OUT" "decide: posted into #41 and #42"
same "$(last_comment 41)" "$(last_comment 42)" "decide: the same text in the log and in the task"
same "🤖 Решение по #42: пакет" "$(last_comment 41 | head -n 1)" "decide: the first line names the task and the kind"
check "decide: the body and the last line are there" \
    eval 'contains "$(last_comment 41)" "**Обоснование:** пакета нет в задаче" && contains "$(last_comment 41)" "Решил Claude Fable 5.1 (effort max). Журнал решений — задача «MVP» #41."'
check "decide: the log first, then the task" \
    eval '[ "$(grep "^issue comment" "$FAKE/calls" | cut -d" " -f3 | paste -sd,)" = "41,42" ]'
run_aq autopilot decide 42 package "$T/decision.md"
same '0 {"issue":42,"mvp":41,"posted":[],"present":[41,42]}|1|1' "$CODE $OUT|$(comments_of 41)|$(comments_of 42)" \
    "decide again: nothing posted twice"
world
printf '^issue comment 42' >"$FAKE/fail"
run_aq autopilot decide 42 question - <"$T/decision.md"
check "gh fails posting into the task: exit 1, not 4 (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
rm -f "$FAKE/fail"
run_aq autopilot decide 42 question - <"$T/decision.md"
same '0 {"issue":42,"mvp":41,"posted":[42],"present":[41]}' "$CODE $OUT" "the same decide again: only the task gets it"
same "🤖 Решение по #42: вопрос" "$(last_comment 42 | head -n 1)" "decide question: the kind вопрос"
world
: >"$FAKE/calls"
run_aq autopilot decide 43 question "$T/decision.md"
check "decide for a task without the autopilot: exit 4, nothing written (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ -z "$OUT" ] && [ -z "$(writes)" ] && contains "$ERR" "REFUSED"'
set_labels 41 agent:mvp
run_aq autopilot decide 42 review "$T/decision.md"
check "decide after the label was removed: exit 4, nothing written" eval '[ "$CODE" = 4 ] && [ -z "$(writes)" ]'
world
grep -v Обоснование "$T/decision.md" >"$T/half.md"
run_aq autopilot decide 42 package "$T/half.md"
check "a decision without «**Обоснование:**»: exit 1, named, nothing written" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "**Обоснование:**" && [ -z "$(writes)" ]'
run_aq autopilot decide 42 opinion "$T/decision.md"
same 1 "$CODE" "an unknown kind: exit 1"
run_aq autopilot decide 42 package "$T/missing.md"
same 1 "$CODE" "a missing body file: exit 1"

echo "# autopilot split: agent:split instead of agent:in-progress; a part is never split again"
world
printf 'Причина: ревью не сошлось после разбора Fable и раундов 4–6.\n' >"$T/reason.md"
: >"$FAKE/calls"
run_aq autopilot split 42 "$T/reason.md"
same '0 {"issue":42,"mvp":41}' "$CODE $OUT" "split: exit 0 and JSON"
check "split: the label agent:split created on first need" grep -qx agent:split "$FAKE/labels"
same "agent,agent:split" "$(labels_of 42)" "split: agent:split instead of agent:in-progress"
check "split: the comment starts with «🤖 Отдано на деление» and holds the reason" \
    eval '[[ "$(last_comment 42)" == "🤖 Отдано на деление (метка \`agent:split\`): задачу разделит драйвер автопилота MVP #41."* ]] && contains "$(last_comment 42)" "Причина: ревью не сошлось"'
run_aq owner 42
same "true true false" "$(jq -r '"\(.blocked) \(.split) \(.in_progress)"' <<<"$OUT")" "owner: agent:split reads as blocked, split true"
world
: >"$FAKE/calls"
run_aq autopilot split 44 "$T/reason.md"
check "split of a part (Часть #40): exit 4, nothing written, says so" \
    eval '[ "$CODE" = 4 ] && [ -z "$(writes)" ] && contains "$ERR" "is a part of the split issue #40"'
run_aq autopilot split 43 "$T/reason.md"
check "split of a task without the autopilot: exit 4, nothing written" eval '[ "$CODE" = 4 ] && [ -z "$(writes)" ]'
printf '^issue edit 42' >"$FAKE/fail"
run_aq autopilot split 42 "$T/reason.md"
check "gh fails setting the label: exit 1, not 4" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
rm -f "$FAKE/fail"
run_aq autopilot split 42 "$T/reason.md"
same "0 1 agent,agent:split" "$CODE $(comments_of 42) $(labels_of 42)" "the same split again: the comment once, the label set"
printf ' \n' >"$T/empty.md"
run_aq autopilot split 42 "$T/empty.md"
same 1 "$CODE" "an empty reason: exit 1"

echo "# autopilot defer: release and «🤖 Отложено до <time>» an hour ahead"
world
: >"$FAKE/calls"
# shellcheck disable=SC2034 # read by the eval in check
before="$(date -u -d '+59 minutes' +%s)"
run_aq autopilot defer 42
# shellcheck disable=SC2034
after="$(date -u -d '+61 minutes' +%s)"
check "defer: exit 0 (exit $CODE, $ERR)" [ "$CODE" = 0 ]
until="$(jq -r .until <<<"$OUT")"
check "defer: until is an hour ahead, in UTC ($until)" \
    eval '[[ "$until" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] && [ "$(date -u -d "$until" +%s)" -ge "$before" ] && [ "$(date -u -d "$until" +%s)" -le "$after" ]'
same "🤖 Отложено до $until: кончились лимиты агентов. До этого времени (UTC) координаторы задачу не берут, потом её возьмёт следующий." \
    "$(last_comment 42)" "defer: the comment"
same agent "$(labels_of 42)" "defer: agent:in-progress dropped"
run_aq autopilot defer 42 15
check "defer with minutes: a quarter of an hour" \
    eval '[ "$CODE" = 0 ] && [ $(( $(date -u -d "$(jq -r .until <<<"$OUT")" +%s) - $(date -u +%s) )) -le 901 ]'
: >"$FAKE/calls"
for bad in 0 1441 abc -5; do
    run_aq autopilot defer 42 "$bad"
    check "defer $bad minutes: exit 1, nothing written" eval '[ "$CODE" = 1 ] && [ -z "$(writes)" ]'
done
run_aq autopilot defer 43
check "defer of a task without the autopilot: exit 4, nothing written" eval '[ "$CODE" = 4 ] && [ -z "$(writes)" ]'

echo "# claim and has-work: agent:split and a deferral still to come are not taken"
# has_work <code> <name>
has_work() {
    local status=0
    bash "$AQ" has-work >/dev/null 2>"$T/hw.err" || status=$?
    check "$2 (has-work exit $status)" [ "$status" = "$1" ]
}
world
only_open 43
has_work 0 "an issue without the autopilot: work, as before"
run_aq claim orca:term_a
same "0 43" "$CODE $(jq -r .number <<<"$OUT")" "an issue without the autopilot is claimed as before"
world
only_open 42
set_labels 42 agent,agent:split
has_work 1 "only a task with agent:split: no work"
run_aq claim orca:term_a
same 3 "$CODE" "claim: a task with agent:split is not taken (queue empty)"
run_aq claim orca:term_a 42
check "claim 42 with agent:split: exit 1, says why" eval '[ "$CODE" = 1 ] && contains "$ERR" "not handed over to splitting (agent:split)"'
run_aq list
check "list shows agent:split" contains "$OUT" $'#42\tagent,agent:split'
world
only_open 42
set_labels 42 agent
add_comment 42 owner "🤖 Отложено до $(in_hours +1): кончились лимиты агентов."
has_work 1 "only a deferred task: no work"
run_aq claim orca:term_a
same 3 "$CODE" "claim: a deferred task is not taken"
run_aq claim orca:term_a 42
check "claim 42 while deferred: exit 1, says why" eval '[ "$CODE" = 1 ] && contains "$ERR" "not deferred"'
run_aq list
check "list shows deferred:<time>" contains "$OUT" "deferred:$(in_hours +1 | cut -c1-13)"
add_comment 42 stranger "🤖 Отложено до $(in_hours -1): чужой комментарий."
has_work 1 "a stranger's later deferral does not count"
add_comment 42 owner "🤖 Отложено до $(in_hours -1): кончились лимиты агентов."
has_work 0 "the owner's last deferral is past: work again"
run_aq list
check "list: no deferral once it is past" not contains "$OUT" "deferred:"
add_comment 42 owner "🤖 Отложено до $(in_hours +2): кончились лимиты агентов."
add_comment 42 owner "Отложено до $(in_hours -1): без 🤖 не считается."
add_comment 42 owner "Текст. 🤖 Отложено до $(in_hours -1) не в начале."
has_work 1 "the last deferral that counts is still to come"
world
only_open 42
set_labels 42 agent
add_comment 42 owner "🤖 Отложено до $(in_hours -2): кончились лимиты агентов."
run_aq claim orca:term_b
same "0 42" "$CODE $(jq -r .number <<<"$OUT")" "a deferral that is past: the task is claimed"
world
only_open 42 43
set_labels 42 agent
add_comment 42 owner "🤖 Отложено до $(in_hours +1): кончились лимиты агентов."
has_work 0 "a deferred task does not hold an independent one"
run_aq claim orca:term_a
same "0 43" "$CODE $(jq -r .number <<<"$OUT")" "claim passes the deferred task and takes the next"
printf '^issue list' >"$FAKE/fail"
has_work 2 "gh fails: has-work exits 2, never «no work»"

echo "# a deferral after the 100th comment: gh issue list gives no more, the deferrals are read from the whole thread"
# add_many <number> <count>: that many comments of the owner, none of them a deferral.
add_many() {
    jq --argjson n "$1" --argjson c "$2" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        'map(if .number == $n then .comments += [range($c) | {author: {login: "owner"}, body: "Заметка \(. + 1).", createdAt: $at}] else . end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
# comment_reads <number>: how many times the comments of the issue were read in full (REST) since $FAKE/calls was emptied.
comment_reads() { grep -c "^api repos/acme/shop/issues/$1/comments" "$FAKE/calls" || true; }
world
only_open 42
set_labels 42 agent
add_many 42 100
add_comment 42 owner "🤖 Отложено до $(in_hours +1): кончились лимиты агентов."
has_work 1 "a deferral in the 101st comment: no work"
run_aq list
check "list shows the deferral of the 101st comment" contains "$OUT" "deferred:$(in_hours +1 | cut -c1-13)"
run_aq claim orca:term_a
same 3 "$CODE" "claim: a task deferred in its 101st comment is not taken"
world
only_open 42
set_labels 42 agent
add_comment 42 owner "🤖 Отложено до $(in_hours +2): кончились лимиты агентов."
add_many 42 99
add_comment 42 owner "🤖 Отложено до $(in_hours -1): кончились лимиты агентов."
has_work 0 "the 1st comment defers, the 101st (the last deferral) is past: work"
run_aq list
check "list: no deferral when the last one, after the 100th comment, is past" not contains "$OUT" "deferred:"
run_aq claim orca:term_a
same "0 42" "$CODE $(jq -r .number <<<"$OUT")" "claim takes a task whose last deferral, the 101st comment, is past"
world
only_open 42
set_labels 42 agent
add_many 42 100
add_comment 42 stranger "🤖 Отложено до $(in_hours +1): чужой комментарий."
has_work 0 "a stranger's deferral after the 100th comment does not count"
world
only_open 42 43
set_labels 42 agent
add_many 42 99
add_many 43 100
: >"$FAKE/calls"
has_work 0 "plain issues with 99 and 100 comments: work, as before"
same "0 1" "$(comment_reads 42) $(comment_reads 43)" \
    "the whole thread is read only for an issue whose list answer may be cut (100 comments), once"
run_aq claim orca:term_a
same "0 42" "$CODE $(jq -r .number <<<"$OUT")" "an issue without the autopilot with 99 comments is claimed as before"
world
only_open 42 43
set_labels 42 agent
add_many 42 150
touch "$FAKE/fail-page"
has_work 2 "the second page of the comments fails: has-work exits 2, never «no work» or «work»"
run_aq list
check "list: the second page fails, exit 1 (exit $CODE)" [ "$CODE" = 1 ]
: >"$FAKE/calls"
run_aq claim orca:term_a
check "claim: the second page fails, exit 1, nothing claimed (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$(writes)" ]'
rm -f "$FAKE/fail-page"
has_work 0 "the same thread read in full again: work"

finish
