#!/usr/bin/env bash
# Check of the coordinator under the autopilot (docs/autopilot.md, «Координатор под автопилотом») against a fake gh that
# keeps the issues, comments and labels of the repository in files: `autopilot task` reads whether a task is under the
# autopilot (a line «MVP: #E», #E an open MVP issue of the owner with agent:autopilot; removing the label turns it off at
# once), its part line «Часть #N», its packages, the owner-only list of its MVP and the new attempts, and changes nothing;
# `autopilot decide` posts the same decision «🤖 Решение по #N: …» into the decision log and the task, once each;
# `review-decision` posts Fable's decision on the review after round 3 («🤖 Решение по #N: ревью», its own last line)
# into the task alone — never into an MVP issue, which it does not even read: of a normal task, of one under the
# autopilot, after `autopilot decide … review` refused (exit 4) —, once within a count of rounds (the same file again:
# present), and the same answer of another count — another first line «**Раунд 3:** …» — again, as autopilot decide
# does; it refuses a decision without its parts and an issue that is no queue issue (missing, a pull request, someone
# else's, one without the label agent, an MVP issue with or without the autopilot: nothing written), and every
# failure of gh or jq is exit 1;
# `autopilot split` hands a task over to splitting (agent:split, created on first need, instead of agent:in-progress)
# and refuses a part of a split task; `autopilot defer` releases a task and defers it for an hour; every one of them
# refuses (exit 4, nothing written) a task that is not under the autopilot; claim and has-work never take a task with
# agent:split or one whose last deferral of its author is still to come (an earlier or a stranger's does not count; the
# last one also beyond the first 100 comments that `gh issue list` gives, read in full only for such an issue),
# `list` shows the deferral, `owner` reports agent:split as blocked; an issue without the autopilot is claimed as
# before; a gh failure is exit 1 (has-work 2), never «not under the autopilot», «refused» or «nothing to claim». The
# limits of an MVP (docs/autopilot.md, «Пределы и остановка»): a queue without a line «MVP: #E» makes the reads of
# before and no REST read; a queued task of an MVP is held — claim does not take it (by number: exit 1 naming the
# limit), has-work does not count it, list shows held:<limit> — while its tasks in progress reach in_progress (blocked,
# split and closed ones do not count; a stale one is taken over all the same), its tasks claimed within 24 hours reach
# per_day (closed ones too, a claim after the 100th comment too; a takeover, a stranger's claim and a claim of another
# issue do not count), or its limits block cannot be read (the rest of the queue goes on); the limits are read from #E
# every time, #E once per command; two claims seconds apart count each other while the search index lags (REST under
# the claim lock); without agent:autopilot nothing is held; a failed read of #E, a listing or jq is an error; `autopilot
# limits <E>` prints the limits, counts, tasks, last close, last merge (of the pull request of a task into the base, page
# by page while the pages are within the 24 hours; a close without a merge is none; read by it alone, never by has-work,
# claim or list), reached and held, read only; `autopilot task` counts the new
# attempts and the takeovers of the owner as returns with their history, and `autopilot split` refuses a task with two
# returns; the lines of the autopilot in `doctor` (every open MVP issue, its label, limits and counts, a broken block,
# a label agent, the driver's automation «shop: автопилот» — missing, disabled or with settings other than its template's
# — only while one has the label, one «--» line without an open
# MVP issue, «!!» for a failed read — also of the answer of `autopilot limits` or of the automations by the local jq);
# `autopilot automation --check`, the start skill's check of the driver: enabled (with the settings that differ from the
# template named) exit 0, disabled or missing exit 4, a failed read of Orca — no CLI, a failure, not ok, no list, no
# JSON, the local jq failing — exit 1, never «missing»; no GitHub read; without --check the command of init as before.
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
# `/comments`, the listings `issues?state=…&labels=…&creator=…` and `issues/comments?…` of the repository; `since` is
# not applied: a superset) are derived from the same records. Like gh 2.98, `issue list` gives only the first 100
# comments of an issue, `issue view` and the REST listing all of them. $FAKE/fail is a regex: a matching call fails
# (exit 1, HTTP 502) and changes nothing; with $FAKE/fail-page the REST listing of more than 100 comments prints the
# first page, then fails on the second. With $FAKE/search.json `issue list` (the search index) answers from it — an
# index that lags behind the labels — while every other call reads issues.json. The pull requests of the REST listing
# `pulls?state=…&base=…&sort=updated&direction=desc&per_page=…&page=…` are $FAKE/pulls.json (none without it), in their
# REST form {number, state, merged_at, updated_at, head: {ref}, base: {ref}}, the latest update first, page by page.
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
REST='{number, title, body, state: (.state | ascii_downcase), user: {login: .author.login}, labels: [.labels[] | {name}],
    created_at: .createdAt, closed_at: (.closedAt // null)} + (if .pr then {pull_request: {url: "x"}} else {} end)'
rest() { jq -c "$REST"; }
issue_of() { jq -c --argjson n "$1" '.[] | select(.number == $n)' "$FAKE/issues.json"; }
case "$sub" in
    "api user") echo '{"login":"owner"}' | emit ;;
    "api repos/acme/shop/issues/comments?"*)
        jq -c '[.[] | .number as $n | .comments[] | {issue_url: "https://api.github.com/repos/acme/shop/issues/\($n)",
            user: {login: .author.login}, body, created_at: .createdAt}]' "$FAKE/issues.json" | emit
        ;;
    "api repos/acme/shop/issues?"*)
        query="${sub#*\?}"
        param() { tr '&' '\n' <<<"$query" | sed -n "s/^$1=//p"; }
        jq -c --arg state "$(param state)" --arg creator "$(param creator)" --arg labels "$(param labels)" "
            [.[] | select(\$state == \"all\" or (.state | ascii_downcase) == (\$state | if . == \"\" then \"open\" else . end))
                | select(\$creator == \"\" or .author.login == \$creator)
                | [.labels[].name] as \$names | select(all(\$labels | split(\",\")[] | select(. != \"\"); . as \$l | \$names | index(\$l) != null))
                | $REST] | sort_by(.number)" "$FAKE/issues.json" | emit
        ;;
    "api repos/acme/shop/pulls?"*)
        query="${sub#*\?}"
        param() { tr '&' '\n' <<<"$query" | sed -n "s/^$1=//p"; }
        per="$(param per_page)" page="$(param page)"
        { cat "$FAKE/pulls.json" 2>/dev/null || echo '[]'; } | jq -c --arg state "$(param state)" --arg base "$(param base)" \
            --argjson per "${per:-30}" --argjson page "${page:-1}" '
            [.[] | select($state == "all" or .state == $state) | select($base == "" or .base.ref == $base)]
            | sort_by(.updated_at) | reverse | .[($page - 1) * $per:$page * $per]' | emit
        ;;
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
        index="$FAKE/issues.json"
        [ ! -f "$FAKE/search.json" ] || index="$FAKE/search.json"
        jq -c --arg state "$state" --arg author "$author" --arg search "$search" --argjson labels "$(json_of "${labels[@]}")" '
            [.[] | select(.pr | not) | select($state == "all" or (.state | ascii_downcase) == $state)
                | select($author == "" or .author.login == $author)
                | [.labels[].name] as $names
                | select(all($labels[]; . as $l | $names | index($l) != null))
                | select(($search | startswith("label:") | not)
                    or any($search | ltrimstr("label:") | split(",")[]; . as $l | $names | index($l) != null))]
            | sort_by(-.number) | .[:($limit | tonumber)] | map(.comments |= .[:100])' --arg limit "$limit" "$index" | emit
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
### Этап 1
- [ ] #42 Задача 42 <!-- agent-queue:item key=auth -->
<!-- /agent-queue:checklist -->

## Пределы автопилота

<!-- agent-queue:limits -->
- `in_progress`: 3 — задач MVP в работе одновременно
- `per_day`: 20 — задач MVP, взятых в работу за сутки
- `total`: 8 — всего задач MVP, с частями после деления и исправлениями после приёмки
<!-- /agent-queue:limits -->'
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
same '{"issue":42,"mvp":41,"autopilot":true,"reason":null,"part_of":null,"attempts":0,"packages":["laravel/breeze","acme/forms.v2"],"packages_in_task":false,"owner_only":["Аккаунт платёжной системы и его ключи","Домен и почта"],"takeovers":0,"returns":0,"history":[]}' \
    "$OUT" "the state: MVP #41, the packages of «Пакеты», the owner-only list of #41; packages_in_task false by default (shared); no returns"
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

echo "# review-decision: Fable's decision on the review after round 3 in the task itself, never in an MVP's log"
cat >"$T/review-decision.md" <<'EOF'
**Раунд 3:** ревью `1111111111111111111111111111111111111111`, Fable спрошен 20260101T100000Z, режим обычный
**Вопрос:** замечания третьего раунда: 1) major — нет проверки пустого списка заказов; 2) nit — имя переменной.
**Решение:** 1) исправить — и как: вернуть пустой ответ до запроса; 2) не исправлять — имя принято в модуле.
**Обоснование:** пустой список ломает страницу; имя переменной — стиль соседнего кода.
EOF
REVIEW_LAST='Решил Fable (effort max) после третьего раунда ревью; раунды 4–6 идут по этому решению.'
# reads_of <number>: how many REST reads of the issue <number> itself the calls hold.
reads_of() { grep -cx "api repos/acme/shop/issues/$1" "$FAKE/calls" || true; }
world
: >"$FAKE/calls"
run_aq review-decision 43 "$T/review-decision.md"
check "review-decision of a normal task: exit 0 (exit $CODE, $ERR)" [ "$CODE" = 0 ]
same '{"issue":43,"posted":[43],"present":[]}' "$OUT" "review-decision: posted into the task"
same "🤖 Решение по #43: ревью" "$(last_comment 43 | head -n 1)" "review-decision: the first line as autopilot decide writes it, the kind ревью"
same "$(printf '🤖 Решение по #43: ревью\n\n%s\n\n%s' "$(cat "$T/review-decision.md")" "$REVIEW_LAST")" "$(last_comment 43)" \
    "review-decision: the whole comment — the first line, the decision, the last line"
same "issue comment 43 -R acme/shop --body-file" "$(writes | cut -d' ' -f1-6)" "review-decision: one write, the comment of #43"
# review_once <issue> <file|->: the decision is there already — present, no comment more, no write.
review_once() {
    local before
    before="$(comments_of "$1")"
    run_aq review-decision "$@"
    same "0 {\"issue\":$1,\"posted\":[],\"present\":[$1]}|$before|" "$CODE $OUT|$(comments_of "$1")|$(writes)" \
        "review-decision $1 $(basename "$2") again$([ "$2" != - ] || echo ' from stdin'): nothing posted twice, no write"
}
: >"$FAKE/calls"
review_once 43 "$T/review-decision.md"
: >"$FAKE/calls"
review_once 43 - <"$T/review-decision.md"
world
: >"$FAKE/calls"
run_aq review-decision 42 "$T/review-decision.md"
same '0 {"issue":42,"posted":[42],"present":[]}' "$CODE $OUT" "review-decision of a task of an MVP under the autopilot: posted into the task"
same "0 0 0" "$(comments_of 41) $(reads_of 41) $(grep -c "issues/41/comments" "$FAKE/calls" || true)" \
    "… and nothing into the log #41, the MVP issue not even read: it reads nothing of the autopilot"
world
set_labels 41 agent:mvp
run_aq autopilot decide 42 review "$T/review-decision.md"
same 4 "$CODE" "autopilot decide review after the label was removed: exit 4, as before"
: >"$FAKE/calls"
run_aq review-decision 42 "$T/review-decision.md"
same '0 {"issue":42,"posted":[42],"present":[]}|0|1' "$CODE $OUT|$(comments_of 41)|$(comments_of 42)" \
    "… then review-decision: the decision in the task, the MVP issue untouched — the review goes on"
world
run_aq autopilot decide 42 review "$T/review-decision.md"
run_aq review-decision 42 "$T/review-decision.md"
check "autopilot decide and review-decision write their own last lines: two different comments in the task" \
    eval '[ "$(comments_of 42)" = 2 ] && [ "$(comments_of 41)" = 1 ] && contains "$(jq -r ".[] | select(.number == 42) | .comments[0].body" "$FAKE/issues.json")" "Журнал решений — задача «MVP» #41." && contains "$(last_comment 42)" "$REVIEW_LAST"'
world
for fail in '^issue comment 43' '^api repos/acme/shop/issues/43/comments' '^api repos/acme/shop/issues/43$'; do
    printf '%s' "$fail" >"$FAKE/fail"
    : >"$FAKE/calls"
    run_aq review-decision 43 "$T/review-decision.md"
    check "review-decision, «$fail» fails: exit 1, nothing on stdout, nothing posted (exit $CODE)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ "$(comments_of 43)" = 0 ]'
done
rm -f "$FAKE/fail"
run_aq review-decision 43 "$T/review-decision.md"
same '0 {"issue":43,"posted":[43],"present":[]}|1' "$CODE $OUT|$(comments_of 43)" "the same review-decision after the failures: the comment once"
mkdir -p "$T/jqreview"
printf '#!/usr/bin/env bash\n# jq that fails on a program holding $JQ_FAIL_ON and works otherwise.\ncase "$*" in *"$JQ_FAIL_ON"*) echo "jq: broken" >&2; exit 5 ;; esac\nexec %s "$@"\n' \
    "$(command -v jq)" >"$T/jqreview/jq"
chmod +x "$T/jqreview/jq"
for program in Обоснование 'not a queue issue' 'def norm'; do
    world
    : >"$FAKE/calls"
    CODE=0
    OUT="$(JQ_FAIL_ON="$program" PATH="$T/jqreview:$PATH" bash "$AQ" review-decision 43 "$T/review-decision.md" 2>/dev/null)" || CODE=$?
    check "review-decision, jq fails on «$program»: exit 1, nothing on stdout, nothing posted (exit $CODE)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ -z "$(writes)" ]'
done
world
: >"$FAKE/calls"
grep -v Обоснование "$T/review-decision.md" >"$T/half.md"
run_aq review-decision 43 "$T/half.md"
check "a decision without «**Обоснование:**»: exit 1, named, nothing written" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "**Обоснование:**" && [ -z "$(writes)" ]'
printf ' \n' >"$T/empty.md"
for args in "43 $T/empty.md" "43 $T/missing.md" "43" "x $T/review-decision.md" "43 $T/review-decision.md extra"; do
    # shellcheck disable=SC2086 # the arguments of each case, split on purpose
    run_aq review-decision $args
    check "review-decision ${args//$T\//}: exit 1, nothing written (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ -z "$(writes)" ]'
done
echo "# review-decision: one comment per count of rounds — the same answer of another count is another comment"
world
# The same answer of Fable in a later count: only its first line (round 3's SHA, the time Fable was asked) differs.
sed '1s/.*/**Раунд 3:** ревью `2222222222222222222222222222222222222222`, Fable спрошен 20260102T100000Z, режим обычный/' \
    "$T/review-decision.md" >"$T/review-decision-2.md"
run_aq review-decision 43 "$T/review-decision.md"
run_aq review-decision 43 "$T/review-decision-2.md"
same '0 {"issue":43,"posted":[43],"present":[]}|2' "$CODE $OUT|$(comments_of 43)" \
    "the same answer in the next count: posted, not taken for the earlier count's comment"
check "… the comment of the later count names its round 3 and the time Fable was asked" \
    contains "$(last_comment 43)" '**Раунд 3:** ревью `2222222222222222222222222222222222222222`, Fable спрошен 20260102T100000Z, режим обычный'
: >"$FAKE/calls"
review_once 43 "$T/review-decision-2.md"
: >"$FAKE/calls"
review_once 43 "$T/review-decision.md"
run_aq autopilot decide 42 review "$T/review-decision.md"
run_aq autopilot decide 42 review "$T/review-decision-2.md"
same '0 {"issue":42,"mvp":41,"posted":[41,42],"present":[]}|2|2' "$CODE $OUT|$(comments_of 41)|$(comments_of 42)" \
    "autopilot decide review with the line of the next count: posted into the log and the task again"

echo "# review-decision: only a queue issue — never the MVP issue, whose comments are the autopilot's log"
world
for case in "41|is an MVP issue (agent:mvp)|the MVP issue under the autopilot" "46|is an MVP issue (agent:mvp)|an MVP issue without agent:autopilot"; do
    IFS='|' read -r number want name <<<"$case"
    : >"$FAKE/calls"
    run_aq review-decision "$number" "$T/review-decision.md"
    check "review-decision of $name (#$number): exit 1, «$want», nothing written (exit $CODE)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "#$number $want" && [ -z "$(writes)" ] && [ "$(comments_of "$number")" = 0 ]'
done
set_labels 43 agent:in-progress
: >"$FAKE/calls"
run_aq review-decision 43 "$T/review-decision.md"
check "review-decision of an issue without the label agent: exit 1, not a queue issue, nothing written (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "#43 has no label agent: not a queue issue" && [ -z "$(writes)" ]'
world
run_aq review-decision 999 "$T/review-decision.md"
check "review-decision of an issue that does not exist: exit 1, named" eval '[ "$CODE" = 1 ] && contains "$ERR" "#999 is not an issue of acme/shop"'
run_aq review-decision 49 "$T/review-decision.md"
check "review-decision of an issue someone else opened: exit 1, not a queue issue, nothing written" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "#49 was not opened by owner: not a queue issue" && [ -z "$(writes)" ]'
jq 'map(if .number == 43 then .pr = true else . end)' "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
run_aq review-decision 43 "$T/review-decision.md"
check "review-decision of a pull request: exit 1, not a queue issue, nothing written" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "#43 is a pull request, not a queue issue" && [ -z "$(writes)" ]'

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

echo "# the limits of an MVP under the autopilot: a queue without a line «MVP: #E» reads GitHub as before"
# limits_world: #41 the MVP under the autopilot (limits in_progress 3, per_day 20, total 8), its queued tasks #60–#64 and
# the plain issue #43 open; every other task of world() closed.
limits_world() {
    world
    jq --arg t "$(task_body 41)" '. + [range(60; 65) as $n | {number: $n, title: "Задача \($n)", body: $t, state: "OPEN",
        labels: [{name: "agent"}], author: {login: "owner"}, comments: [], createdAt: "2026-01-02T\($n - 50):00:00Z",
        updatedAt: "2026-01-02T00:00:00Z"}]' "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
    only_open 43 60 61 62 63 64
}
# set_limits <in_progress> <per_day> <total>: the numbers of the limits block of #41, as the owner edits them.
set_limits() {
    jq --arg ip "$1" --arg pd "$2" --arg t "$3" 'map(if .number == 41 then .body |= (sub("`in_progress`: [0-9]+"; "`in_progress`: \($ip)")
        | sub("`per_day`: [0-9]+"; "`per_day`: \($pd)") | sub("`total`: [0-9]+"; "`total`: \($t)")) else . end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
set_field() { # set_field <number> <jq update of the issue>
    jq --argjson n "$1" "map(if .number == \$n then $2 else . end)" "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
add_comment_at() { # add_comment_at <number> <author> <body> <ISO time>
    jq --argjson n "$1" --arg a "$2" --arg b "$3" --arg at "$4" \
        'map(if .number == $n then .comments += [{author: {login: $a}, body: $b, createdAt: $at}] else . end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
# working <number> [hours ago]: in progress, claimed by the owner's coordinator then (now by default).
working() {
    set_labels "$1" agent,agent:in-progress
    add_comment_at "$1" owner "🤖 Взял в работу (orca:term_$1). Ветка: \`agent/issue-$1\`." "$(in_hours "-${2:-0}")"
}
# rest_reads [pattern]: the REST reads of issues since $FAKE/calls was emptied (the listings, an issue, its comments).
rest_reads() { grep -cE "^api repos/acme/shop/issues${1:-}" "$FAKE/calls" || true; }
limits_world
only_open 43
: >"$FAKE/calls"
has_work 0 "a plain queue issue: work"
same "api user|issue list|pr list|issue list|issue list" "$(cut -d' ' -f1,2 "$FAKE/calls" | paste -sd '|')" \
    "a queue without a line «MVP: #E»: the reads of before — the user, the states of issues and pull requests, the queue twice"
same 0 "$(rest_reads)" "… and no REST read of an issue, a listing or comments"
limits_world
: >"$FAKE/calls"
has_work 0 "a plain queue issue next to queued tasks of an MVP: work"
same 0 "$(rest_reads)" "… without a read of the MVP: a plain candidate is work already"
: >"$FAKE/calls"
run_aq claim orca:term_a
same "0 43 0" "$CODE $(jq -r .number <<<"$OUT") $(rest_reads)" \
    "claim takes the oldest, the plain #43, without a read of the MVP"

echo "# in_progress: no new task of the MVP while its tasks in progress reach the limit"
limits_world
only_open 60 61 62 63
set_limits 2 20 8
working 60
working 61
: >"$FAKE/calls"
has_work 1 "two of two tasks of #41 in progress, the others queued: no work"
same "1 1 1 1" "$(rest_reads '/41$') $(rest_reads '\?state=open&labels=agent:in-progress') $(rest_reads '\?state=all') $(rest_reads '/comments\?since=')" \
    "has-work reads #41 once for its two queued tasks, and each listing once"
check "has-work says why (in stderr)" contains "$(cat "$T/hw.err")" "held:in_progress"
: >"$FAKE/calls"
run_aq claim orca:term_c
check "claim: no task taken, exit 3, nothing written (exit $CODE)" eval '[ "$CODE" = 3 ] && [ -z "$(writes)" ]'
check "claim says the limit holds #62 (stderr)" contains "$ERR" "Issue #62 is not taken: MVP #41 is under the autopilot and holds its new tasks: the limit in_progress is reached: 2 of its tasks are in progress (#60, #61), at most 2"
run_aq claim orca:term_c 62
check "claim 62: exit 1, names the limit, nothing written (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "Issue #62 is not claimable: MVP #41" && contains "$ERR" "in_progress" && [ -z "$(writes)" ]'
run_aq list
check "list: the queued tasks of #41 held:in_progress (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" $'"'"'#62\tagent\theld:in_progress\t'"'"' && contains "$OUT" $'"'"'#63\tagent\theld:in_progress\t'"'"''
check "list: the tasks in progress are not marked held" not grep -q $'^#60\t.*held:' <<<"$OUT"
set_limits 3 20 8
has_work 0 "the owner raises in_progress to 3 in #41: work again, the limit is read every time"
run_aq claim orca:term_c
same "0 62" "$CODE $(jq -r .number <<<"$OUT")" "claim takes #62 under the raised limit"
set_limits 2 20 8
set_labels 61 agent,agent:blocked
set_labels 62 agent
has_work 0 "a blocked task is not in progress: one of two, work"
set_labels 61 agent,agent:split
has_work 0 "a task handed over to splitting is not in progress either"
set_field 61 '.state = "CLOSED"'
has_work 0 "nor is a closed one"
set_labels 61 agent,agent:in-progress
set_field 61 '.state = "OPEN"'
has_work 1 "#61 back in progress: no work again"
echo "# in_progress: a stale task (takeover of a silent coordinator) is counted and stays claimable"
limits_world
only_open 60 61 62
set_limits 2 20 8
set_labels 60 agent,agent:in-progress
working 61
has_work 0 "#60 in progress without a word for 3 hours (stale) and #61: the limit is reached, the takeover is work"
run_aq claim orca:term_d
same "0 60 true" "$CODE $(jq -r '"\(.number) \(.stale)"' <<<"$OUT")" "claim takes over the stale #60"
has_work 1 "then #62 is held: two in progress"
echo "# in_progress: two claims seconds apart count each other (REST under the claim lock, not the search index)"
limits_world
only_open 60 62 63
set_limits 2 20 8
working 60
cp "$FAKE/issues.json" "$FAKE/search.json"
run_aq claim orca:term_a
same "0 62" "$CODE $(jq -r .number <<<"$OUT")" "the first claim takes #62 (one of two in progress)"
check "the search index still shows #62 queued" eval 'jq -e "any(.[]; .number == 62 and (.labels | map(.name) | index(\"agent:in-progress\") | not))" "$FAKE/search.json" >/dev/null'
: >"$FAKE/calls"
run_aq claim orca:term_b
check "the second claim seconds later takes nothing: #62 is in progress, #63 held — two of two (exit $CODE)" \
    eval '[ "$CODE" = 3 ] && [ -z "$(writes)" ] && contains "$ERR" "2 of its tasks are in progress (#60, #62)"'
has_work 1 "has-work, with the index lagging: no work either"
rm -f "$FAKE/search.json"

echo "# per_day: tasks of the MVP taken within the last 24 hours"
limits_world
only_open 61 62 63
set_limits 3 2 8
add_comment_at 60 owner "🤖 Взял в работу (orca:term_x). Ветка: \`agent/issue-60\`." "$(in_hours -5)"
set_field 60 '.state = "CLOSED" | .closedAt = "2026-01-03T00:00:00Z"'
add_comment_at 61 owner "🤖 Взял в работу (orca:term_y), продолжаю с существующей ветки \`agent/issue-61\`." "$(in_hours -23)"
has_work 1 "#60 (closed since) and #61 (released since) taken within 24 hours, at most 2: no work"
run_aq claim orca:term_c
check "claim: nothing taken, the limit per_day named (exit $CODE)" eval '[ "$CODE" = 3 ] && contains "$ERR" "the limit per_day is reached: 2 of its tasks were taken within the last 24 hours (#60, #61), at most 2"'
run_aq list
check "list: #62 and #63 held:per_day" eval 'contains "$OUT" $'"'"'#62\tagent\theld:per_day\t'"'"' && contains "$OUT" $'"'"'#63\tagent\theld:per_day\t'"'"''
set_field 61 '.comments = []'
add_comment_at 61 owner "🤖 Взял в работу (orca:term_y). Ветка: \`agent/issue-61\`." "$(in_hours -25)"
has_work 0 "#61 taken 25 hours ago: out of the window, one of two, work"
add_comment_at 61 owner "🤖 Предыдущий координатор молчал больше 3 ч — задачу забрал orca:term_z и продолжает." "$(in_hours -1)"
add_comment_at 61 stranger "🤖 Взял в работу (orca:term_s). Ветка: \`agent/issue-61\`." "$(in_hours -1)"
add_comment_at 62 owner "Текст. 🤖 Взял в работу не в начале." "$(in_hours -1)"
add_comment_at 43 owner "🤖 Взял в работу (orca:term_p). Ветка: \`agent/issue-43\`." "$(in_hours -1)"
has_work 0 "a takeover, a stranger's claim, a claim not at the start and a claim of a plain issue are no takes of #41: work"
run_aq autopilot limits 41
same '1 [60]' "$(jq -c '"\(.counts.per_day) \(.tasks_taken)"' -r <<<"$OUT")" "autopilot limits: only #60 taken within the day"
jq --arg at "$(in_hours -2)" 'map(if .number == 61 then .comments += [range(120) | {author: {login: "owner"}, body: "Заметка \(. + 1).", createdAt: $at}] else . end)' \
    "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
add_comment_at 61 owner "🤖 Взял в работу (orca:term_w), продолжаю с существующей ветки \`agent/issue-61\`." "$(in_hours -1)"
has_work 1 "a claim after the 120th comment of #61 counts (the whole thread): two of two, no work"

echo "# a limits block the owner broke: the tasks of that MVP are held, the rest of the queue goes on"
limits_world
only_open 43 60 61 62
set_field 41 '.body |= sub("- `per_day`: 20"; "- `per_day`: двадцать")'
working 60
set_labels 61 agent,agent:in-progress
: >"$FAKE/calls"
run_aq claim orca:term_a 62
check "claim 62: exit 1, «its limits cannot be read» naming per_day (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "its limits cannot be read" && contains "$ERR" "per_day" && [ -z "$(writes)" ]'
run_aq list
check "list: #62 held:limits" contains "$OUT" $'#62\tagent\theld:limits\t'
run_aq claim orca:term_a
same "0 43" "$CODE $(jq -r .number <<<"$OUT")" "claim takes the plain #43: the other tasks of the queue go on"
run_aq claim orca:term_a
same "0 61 true" "$CODE $(jq -r '"\(.number) \(.stale)"' <<<"$OUT")" "and takes over the stale #61 of the MVP: a takeover is no new take"
has_work 1 "only #62 left, held by the broken block: no work"
set_field 41 '.body |= sub("<!-- /agent-queue:limits -->"; "")'
run_aq autopilot limits 41
same "null true" "$(jq -r '"\(.limits) \(.problem | test("markers"))"' <<<"$OUT")" "the end marker gone: no limits, the problem named"
set_labels 41 agent:mvp
has_work 0 "the label agent:autopilot removed: no limits, #62 is work as before"
run_aq claim orca:term_a
same "0 62" "$CODE $(jq -r .number <<<"$OUT")" "and claimed as before"

echo "# a failed read of the limits is an error, never «not held» or «held»"
limits_world
only_open 60 61
working 60
for fail in '^api repos/acme/shop/issues/41$' '^api repos/acme/shop/issues\?state=open' '^api repos/acme/shop/issues\?state=all' \
    '^api repos/acme/shop/issues/comments\?'; do
    printf '%s' "$fail" >"$FAKE/fail"
    has_work 2 "has-work, «$fail» fails: exit 2"
    : >"$FAKE/calls"
    run_aq claim orca:term_a
    check "claim, «$fail» fails: exit 1, nothing claimed (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$(writes)" ]'
    run_aq list
    same 1 "$CODE" "list, «$fail» fails: exit 1"
    run_aq autopilot limits 41
    check "autopilot limits, «$fail» fails: exit 1, nothing on stdout" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
done
rm -f "$FAKE/fail"
mkdir -p "$T/jqfail"
cat >"$T/jqfail/jq" <<EOF
#!/usr/bin/env bash
# jq that fails on the program of the limits (mvp_state) and works otherwise.
case "\$*" in *'mvp_state(\$n'*) echo "jq: broken" >&2; exit 5 ;; esac
exec $(command -v jq) "\$@"
EOF
chmod +x "$T/jqfail/jq"
CODE=0
PATH="$T/jqfail:$PATH" bash "$AQ" has-work >/dev/null 2>&1 || CODE=$?
same 2 "$CODE" "jq fails counting the tasks of the MVP: has-work exits 2"

echo "# autopilot limits <E>: the limits and the counts, read only"
limits_world
only_open 60 61 62
working 60 2
working 61 30
set_labels 61 agent
set_field 62 '.state = "CLOSED" | .closedAt = "2026-01-05T10:00:00Z"'
add_comment_at 62 owner "🤖 Взял в работу (orca:term_62). Ветка: \`agent/issue-62\`." "$(in_hours -3)"
set_limits 1 2 1
: >"$FAKE/calls"
run_aq autopilot limits 41
check "exit 0, one JSON object (exit $CODE, $ERR)" eval '[ "$CODE" = 0 ] && [ "$(jq -s length <<<"$OUT")" = 1 ]'
same '{"mvp":41,"autopilot":true,"reason":null,"blocked":false,"limits":{"in_progress":1,"per_day":2,"total":1},"problem":null,"counts":{"in_progress":1,"per_day":2,"total":1},"tasks_in_progress":[60],"tasks_taken":[60,62],"last_closed":"2026-01-05T10:00:00Z","last_merged":null,"reached":["in_progress","per_day","total"],"held":["in_progress","per_day"]}' \
    "$(jq -c 'del(.title, .state, .created_at)' <<<"$OUT")" \
    "the limits of #41, its counts (the checklist has one item), the tasks behind them, its last close — closed without a merge: no last merge; total never holds a claim"
same "MVP: Задача 41|open|2026-01-01T00:00:01Z" "$(jq -r '"\(.title)|\(.state)|\(.created_at)"' <<<"$OUT" | sed 's/^Задача 41/MVP: Задача 41/')" \
    "… and the title, state and creation of #41"
check "autopilot limits changes nothing" [ -z "$(writes)" ]
set_labels 41 agent:mvp
run_aq autopilot limits 41
same 'false [] ["in_progress","per_day","total"] 1' "$(jq -c '"\(.autopilot) \(.held) \(.reached) \(.counts.in_progress)"' -r <<<"$OUT")" \
    "without agent:autopilot: not under the autopilot, nothing held; the counts are read all the same"
run_aq autopilot limits 43
check "a plain issue: exit 0, not an MVP issue, no limits" \
    eval '[ "$CODE" = 0 ] && contains "$(jq -r .reason <<<"$OUT")" "has no label agent:mvp" && [ "$(jq -c .limits <<<"$OUT")" = null ]'
run_aq autopilot limits 999
check "no such issue: exit 1" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "#999 is not an issue"'
run_aq autopilot limits x
same 1 "$CODE" "not a number: exit 1"
run_aq autopilot limits 41 42
same 1 "$CODE" "an extra argument: exit 1"

echo "# autopilot limits: last_merged — the merge of the pull request of a task, never the close of its issue"
# pr <number> <head> <base> <merged_at, empty: closed without a merge> <updated_at>: a closed pull request (REST form).
pr() {
    jq -nc --argjson n "$1" --arg head "$2" --arg base "$3" --arg merged "$4" --arg updated "$5" '{number: $n,
        state: "closed", head: {ref: $head}, base: {ref: $base}, merged_at: (if $merged == "" then null else $merged end),
        updated_at: $updated}'
}
pulls() { if [ "$#" -eq 0 ]; then echo '[]'; else printf '%s\n' "$@" | jq -s .; fi >"$FAKE/pulls.json"; }
# noise <count> <hours ago> [first number]: closed pull requests of other branches, never merged, updated then.
noise() {
    jq -nc --argjson c "$1" --arg at "$(in_hours "-$2")" --argjson from "${3:-1000}" '[range($c) | {number: ($from + .),
        state: "closed", head: {ref: "feature/x\($from + .)"}, base: {ref: "master"}, merged_at: null, updated_at: $at}]'
}
pulls_reads() { grep -c '^api repos/acme/shop/pulls' "$FAKE/calls" || true; }
limits_world
only_open 60 61
working 60
CLOSED_62="$(in_hours -1)"
MERGED_63="$(in_hours -2)"
LATER="$(in_hours -1)"
set_field 62 ".state = \"CLOSED\" | .closedAt = \"$CLOSED_62\""
set_field 63 ".state = \"CLOSED\" | .closedAt = \"$MERGED_63\""
pulls "$(pr 500 agent/issue-62 master "" "$CLOSED_62")" "$(pr 501 agent/issue-63 master "$MERGED_63" "$MERGED_63")" \
    "$(pr 502 agent/issue-43 master "$LATER" "$LATER")" "$(pr 503 agent/issue-61 release "$LATER" "$LATER")" \
    "$(pr 504 feature/agent/issue-61 master "$LATER" "$LATER")" "$(pr 505 agent/issue-60 master "$(in_hours -25)" "$(in_hours -25)")"
: >"$FAKE/calls"
run_aq autopilot limits 41
same "0 $CLOSED_62 $MERGED_63 1" "$CODE $(jq -r '"\(.last_closed) \(.last_merged)"' <<<"$OUT") $(pulls_reads)" \
    "#62 closed an hour ago without a merge, #63 merged two hours ago: last_closed is #62's close, last_merged #63's merge — not the later merges of the plain #43, into another base or of another branch, nor one 25 hours ago (one read)"
same 1 "$(grep -c '^api repos/acme/shop/pulls?state=closed&base=master&sort=updated&direction=desc&per_page=100&page=1 ' "$FAKE/calls")" \
    "the closed pull requests into the base, the latest update first"
pulls "$(pr 500 agent/issue-62 master "" "$CLOSED_62")"
run_aq autopilot limits 41
same "$CLOSED_62 null" "$(jq -r '"\(.last_closed) \(.last_merged)"' <<<"$OUT")" "only a close without a merge: last_merged null"
noise 100 1 | jq -c --argjson merged "$(pr 501 agent/issue-63 master "$MERGED_63" "$MERGED_63")" --argjson old "$(noise 20 30 2000)" \
    '. + [$merged] + $old' >"$FAKE/pulls.json"
: >"$FAKE/calls"
run_aq autopilot limits 41
same "$MERGED_63 2" "$(jq -r .last_merged <<<"$OUT") $(pulls_reads)" \
    "a hundred pull requests updated later: the merge on the second page is found (two reads)"
noise 60 1 | jq -c --argjson old "$(noise 140 30 2000)" '. + $old' >"$FAKE/pulls.json"
: >"$FAKE/calls"
run_aq autopilot limits 41
same "null 1" "$(jq -r .last_merged <<<"$OUT") $(pulls_reads)" "a first page that reaches past the 24 hours: no second read"
: >"$FAKE/calls"
has_work 0 "has-work: #61, a queued task of #41 within its limits, is work"
run_aq list
run_aq claim orca:term_a
same "0 61 0" "$CODE $(jq -r .number <<<"$OUT") $(pulls_reads)" \
    "list and claim (it takes #61) read no pull request, nor does has-work: only autopilot limits does"
printf '^api repos/acme/shop/pulls' >"$FAKE/fail"
run_aq autopilot limits 41
check "the pull requests not read: autopilot limits exit 1, nothing on stdout (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "Could not read the pull requests of acme/shop into master"'
noise 100 1 | jq -c --argjson old "$(noise 20 30 2000)" '. + $old' >"$FAKE/pulls.json"
printf '^api repos/acme/shop/pulls.*&page=2 ' >"$FAKE/fail"
: >"$FAKE/calls"
run_aq autopilot limits 41
check "the second page not read: exit 1, never «no merge» (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ "$(pulls_reads)" = 2 ]'
rm -f "$FAKE/fail"
printf '#!/usr/bin/env bash\n# jq that fails on the program over the merged pull requests (merges_listing), works otherwise.\ncase "$*" in *%s*) echo "jq: broken" >&2; exit 5 ;; esac\nexec %s "$@"\n' \
    "'agent/issue-(?<n>'" "$(command -v jq)" >"$T/jqfail/jq"
CODE=0
OUT="$(PATH="$T/jqfail:$PATH" bash "$AQ" autopilot limits 41 2>/dev/null)" || CODE=$?
check "jq fails over the pull requests: exit 1, nothing on stdout (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
rm -f "$FAKE/pulls.json"


echo "# looping: new attempts and takeovers are returns; a task started anew twice is not split"
world
add_comment 42 owner '🤖 Новая попытка (orca:term_a): конфликт ребейза в app/Order.php исполнитель не разрешил — задача делается заново от свежего origin/master.'
add_comment 42 owner '🤖 Отложено до 2026-01-01T00:00:00Z: кончились лимиты агентов.'
add_comment 42 owner '🤖 Взял в работу (orca:term_b), продолжаю с существующей ветки `agent/issue-42`.'
add_comment 42 owner '🤖 Перехват подтверждён (orca:term_b).'
add_comment 42 stranger '🤖 Предыдущий координатор молчал больше 3 ч — задачу забрал orca:term_s и продолжает.'
run_aq autopilot task 42
same "1 0 1" "$(jq -r '"\(.attempts) \(.takeovers) \(.returns)"' <<<"$OUT")" \
    "a new attempt is a return; a deferral, a claim after it, a confirmation and a stranger's takeover are not"
: >"$FAKE/calls"
run_aq autopilot split 42 "$T/reason.md"
same "0 agent,agent:split" "$CODE $(labels_of 42)" "one return: split as before"
world
add_comment 42 owner '🤖 Новая попытка (orca:term_a): конфликт ребейза в app/Order.php исполнитель не разрешил — задача делается заново от свежего origin/master.'
add_comment 42 owner '🤖 Предыдущий координатор молчал больше 3 ч — задачу забрал orca:term_c и продолжает с ветки `agent/issue-42`.'
run_aq autopilot task 42
same "1 1 2" "$(jq -r '"\(.attempts) \(.takeovers) \(.returns)"' <<<"$OUT")" "a new attempt and a takeover: two returns"
same '[["attempt","orca:term_a"],["takeover","orca:term_c"]]' "$(jq -c '[.history[] | [.kind, .by]]' <<<"$OUT")" \
    "history: each return with its kind and coordinator, oldest first"
check "history: the time and the first line of each comment" \
    eval '[ "$(jq -r ".history[1].text" <<<"$OUT")" = "🤖 Предыдущий координатор молчал больше 3 ч — задачу забрал orca:term_c и продолжает с ветки \`agent/issue-42\`." ] && [[ "$(jq -r ".history[0].at" <<<"$OUT")" =~ ^[0-9]{4}-.*Z$ ]]'
: >"$FAKE/calls"
run_aq autopilot split 42 "$T/reason.md"
check "split of a task started anew twice: exit 4, nothing written, says so (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ -z "$OUT" ] && [ -z "$(writes)" ] && contains "$ERR" "was started anew 2 times (new attempts: 1, takeovers: 1)"'
run_aq autopilot decide 42 question "$T/decision.md"
same 0 "$CODE" "decide stays as it is for such a task"

echo "# doctor: the lines of the autopilot"
# The Orca CLI of the kit: the shim Orca puts into ~/.config/orca/linux-orca-cli-shim (HOME is the check's own).
SHIM="$HOME/.config/orca/linux-orca-cli-shim/orca"
mkdir -p "$(dirname "$SHIM")"
cat >"$SHIM" <<'EOF'
#!/usr/bin/env bash
# Fake Orca CLI: automations list from $FAKE/automations.json (none by default); $FAKE/orca-fail makes it fail.
[ ! -f "$FAKE/orca-fail" ] || exit 1
case "$*" in
    "automations list --json") cat "$FAKE/automations.json" 2>/dev/null || echo '{"ok":true,"result":{"automations":[]}}' ;;
    *) echo "fake orca: unexpected $*" >&2; exit 99 ;;
esac
EOF
printf '#!/usr/bin/env bash\nexit 3\n' >"$T/bin/systemctl"
chmod +x "$SHIM" "$T/bin/systemctl"
# doctor_autopilot: the autopilot lines of `agent-queue doctor` (the other checks fail in this throw-away project).
doctor_autopilot() { bash "$AQ" doctor 2>&1 | grep -E 'автопилот|автоматизация драйвера' || true; }
driver() { # driver <enabled> [<schedule>]: the automations of the project in Orca's shape; the driver's «shop: автопилот» as init creates it
    jq -n --argjson on "$1" --arg rrule "${2:-*/30 * * * *}" --arg main "$T/shop" '
        def auto($id; $name; $on; $rrule; $pre): {id: $id, name: $name, prompt: "…", precheck: {command: $pre, timeoutSeconds: 60},
            agentId: "claude", runContext: {kind: "workspace-run", path: $main}, workspaceMode: "existing",
            workspaceId: "repo-1::\($main)", reuseSession: false, rrule: $rrule, enabled: $on};
        {ok: true, result: {automations: [auto("auto-1"; "shop: очередь агентов"; true; "*/5 * * * *"; "\"$HOME/.local/bin/agent-queue\" has-work"),
            auto("auto-2"; "shop: автопилот"; $on; $rrule; "\"$HOME/.local/bin/agent-queue\" autopilot has-work")],
            items: [], orphanCount: 0}}' >"$FAKE/automations.json"
}
world
only_open 42 44 45
OUT="$(doctor_autopilot)"
same "$(sort <<'EOF'
  ок   автопилот: задача «MVP» #41 «Задача 41» — метка agent:autopilot стоит, автопилот включён
  ок   автопилот #41: в работе 2 из 3, взято за сутки 0 из 20, всего задач 1 из 8
  ок   автопилот: задача «MVP» #46 «Задача 46» — метки agent:autopilot нет, задачи идут обычной очередью
  ок   автопилот #46: в работе 0 из 3, взято за сутки 0 из 20, всего задач 1 из 8
  !!   автопилот: в конфиге нет autopilot.app — стенда приёмки: когда закроются все задачи MVP, драйвер заблокирует задачу «MVP», приёмка Codex не начнётся (ключ — README кита, «Настройки проекта»)
  !!   автоматизация драйвера «shop: автопилот» не найдена — без неё застрявшие задачи MVP никто не делит; её создаёт agent-queue init (повторите его в основном чекауте)
EOF
)" "$(sort <<<"$OUT")" "doctor: every open MVP issue of the owner (not the stranger's #49), its label, limits and counts; no stand of the acceptance and the driver missing are «!!»"
same "  !!   автоматизация драйвера «shop: автопилот» не найдена — без неё застрявшие задачи MVP никто не делит; её создаёт agent-queue init (повторите его в основном чекауте)" \
    "$(tail -n 1 <<<"$OUT")" "doctor: the driver's line comes after the MVP issues"
jq '.autopilot = {app: {up: "make up", url: "http://127.0.0.1:8080", down: "make down"}}' .agent-queue/config.json >"$T/config.json"
cp .agent-queue/config.json "$T/config.saved"
mv "$T/config.json" .agent-queue/config.json
check "doctor: the stand of the acceptance in the config is «ок» with its address" \
    contains "$(doctor_autopilot)" "  ок   автопилот: стенд приёмки — autopilot.app конфига, адрес http://127.0.0.1:8080"
mv "$T/config.saved" .agent-queue/config.json
driver true
check "doctor: the driver enabled is «ок»" contains "$(doctor_autopilot)" "  ок   автоматизация драйвера «shop: автопилот»: включена"
driver true '*/10 * * * *'
check "doctor: the driver's settings differ from its template — «!!» naming them, as for the coordinators' automation" \
    contains "$(doctor_autopilot)" "  !!   автоматизация драйвера «shop: автопилот»: расписание */10 * * * *, в шаблоне */30 * * * *"
driver false
check "doctor: the driver disabled is «!!» with the command to enable it" \
    contains "$(doctor_autopilot)" "  !!   автоматизация драйвера «shop: автопилот» выключена — orca automations edit auto-2 --enabled"
touch "$FAKE/orca-fail"
check "doctor: the automations not read — the driver «!!» too" contains "$(doctor_autopilot)" "  !!   автоматизация драйвера «shop: автопилот» не прочитана"
rm -f "$FAKE/orca-fail"
set_field 41 '.body |= sub("- `total`: 8"; "- `total`: восемь")'
set_field 46 '.body |= sub("<!-- agent-queue:limits -->"; "")'
OUT="$(doctor_autopilot)"
check "doctor: a broken limits block under the autopilot is «!!» naming the problem" \
    contains "$OUT" "  !!   автопилот #41: блок «Пределы автопилота» не прочитан (\`total\`: «восемь"
check "doctor: without the label it is «--»: the limits do not hold" \
    contains "$OUT" "  --   автопилот #46: блок «Пределы автопилота» не прочитан (its limits markers"
set_labels 41 agent:mvp,agent:autopilot,agent
check "doctor: an MVP issue with the label agent is «!!»" contains "$(doctor_autopilot)" "  !!   автопилот: задача «MVP» #41 «Задача 41» с меткой agent"
set_labels 41 agent:mvp
set_field 46 '.state = "CLOSED"'
OUT="$(doctor_autopilot)"
same "  --   автоматизация драйвера «shop: автопилот»: ни у одной открытой задачи «MVP» нет agent:autopilot" "$(tail -n 1 <<<"$OUT")" \
    "doctor: no open MVP issue with agent:autopilot — the driver is «--»"
check "doctor: no open MVP issue with agent:autopilot — nothing about the stand" not contains "$OUT" "autopilot.app"
set_field 41 '.state = "CLOSED"'
same "  --   автопилот: нет открытой задачи «MVP»" "$(doctor_autopilot)" "doctor: no open MVP issue — one «--» line, no «!!»"
printf '^issue list .*agent:mvp' >"$FAKE/fail"
same "  !!   автопилот: открытые задачи «MVP» не прочитаны (gh api user, gh issue list --label agent:mvp: gh auth status)" \
    "$(doctor_autopilot)" "doctor: the MVP issues not read — «!!», never «no MVP issue»"
world
printf '^api repos/acme/shop/issues/41$' >"$FAKE/fail"
check "doctor: autopilot limits fails — «!!» naming it" contains "$(doctor_autopilot)" "  !!   автопилот #41: пределы не прочитаны (agent-queue autopilot limits 41, код 1)"
rm -f "$FAKE/fail"
mkdir -p "$T/jqdoctor"
printf '#!/usr/bin/env bash\n# jq that fails on a program holding $JQ_FAIL_ON and works otherwise.\ncase "$*" in *"$JQ_FAIL_ON"*) echo "jq: broken" >&2; exit 5 ;; esac\nexec %s "$@"\n' \
    "$(command -v jq)" >"$T/jqdoctor/jq"
chmod +x "$T/jqdoctor/jq"
# doctor_jq_failing <text> [all]: the autopilot lines of doctor while the local jq fails on a program holding <text>;
# with «all» all its output, then «exit <code>».
doctor_jq_failing() {
    (
        # shellcheck disable=SC2030 # this subshell's own jq, as the check of automation --check below has its own
        export JQ_FAIL_ON="$1" PATH="$T/jqdoctor:$PATH"
        if [ "${2:-}" = all ]; then
            code=0
            bash "$AQ" doctor 2>&1 || code=$?
            echo "exit $code"
        else
            doctor_autopilot
        fi
    )
}
OUT="$(doctor_jq_failing 'взято за сутки')"
check "doctor: autopilot limits answers, but jq fails reading its limits and counts — «!!» naming the read, never «ок» without numbers" \
    eval 'contains "$OUT" "  !!   автопилот #41: ответ agent-queue autopilot limits 41 не прочитан (jq, код 5)" && ! grep -q "автопилот #41: в работе\|ок   автопилот #41:" <<<"$OUT"'
driver true
OUT="$(doctor_jq_failing 'shop: автопилот')"
check "doctor: jq fails reading the driver's automation — «!!», never «включена»" \
    eval 'contains "$OUT" "  !!   автоматизация драйвера «shop: автопилот» не прочитана" && ! grep -q "включена" <<<"$OUT"'
cp .agent-queue/config.json "$T/config.saved"
for app in none stand; do
    if [ "$app" = stand ]; then
        jq '.autopilot = {app: {up: "make up", url: "http://127.0.0.1:8080", down: "make down"}}' "$T/config.saved" >.agent-queue/config.json
    fi
    OUT="$(doctor_jq_failing '.autopilot.app == null' all)"
    check "doctor ($app in the config): jq fails reading autopilot.app — exit 1 naming the read, never «ок» with the address or «нет autopilot.app» ($(tail -n 1 <<<"$OUT"))" \
        eval '[ "$(tail -n 1 <<<"$OUT")" = "exit 1" ] && contains "$OUT" "doctor could not read autopilot.app of" && ! grep -q "стенд приёмки\|нет autopilot.app" <<<"$OUT"'
done
cp "$T/config.saved" .agent-queue/config.json

echo "# autopilot automation --check: the driver's automation in Orca, read as doctor reads it — the start skill's check"
# check_driver <name> <exit> <answer>: autopilot automation --check answers <answer> (compact JSON) with <exit>, and
# reads neither GitHub nor anything but `orca automations list`.
check_driver() {
    local code="$2" answer="$3"
    : >"$FAKE/calls"
    run_aq autopilot automation --check
    check "$1: exit $code, $answer (exit $CODE: $OUT${ERR:+; $(head -n 1 <<<"$ERR")})" \
        eval '[ "$CODE" = "$code" ] && [ "$(jq -c . <<<"$OUT")" = "$answer" ] && [ ! -s "$FAKE/calls" ]'
}
driver true
check_driver "enabled, as its template" 0 '{"name":"shop: автопилот","state":"enabled","id":"auto-2","problems":""}'
driver true '*/10 * * * *'
check_driver "enabled, its schedule changed by the owner — named in doctor's words, no failure" 0 \
    '{"name":"shop: автопилот","state":"enabled","id":"auto-2","problems":"расписание */10 * * * *, в шаблоне */30 * * * *"}'
driver false
check_driver "disabled" 4 '{"name":"shop: автопилот","state":"disabled","id":"auto-2","problems":""}'
jq '.result.automations |= map(select(.name != "shop: автопилот"))' "$FAKE/automations.json" >"$T/automations.json"
mv "$T/automations.json" "$FAKE/automations.json"
check_driver "missing" 4 '{"name":"shop: автопилот","state":"missing","id":null,"problems":""}'
# not_read <name> <want>: exit 1, the reason on stderr, nothing on stdout — never «missing».
not_read() {
    local want="$2"
    run_aq autopilot automation --check
    check "$1: exit 1, «$want», nothing on stdout (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "$want"'
}
touch "$FAKE/orca-fail"
not_read "Orca fails" "orca automations list failed (exit 1, no list of automations)"
rm -f "$FAKE/orca-fail"
printf '{"ok":false,"error":{"code":"runtime_unavailable","message":"Orca is not running"}}\n' >"$FAKE/automations.json"
not_read "Orca answers not ok" "orca automations list failed (Orca is not running)"
printf '{"ok":true,"result":{}}\n' >"$FAKE/automations.json"
not_read "an answer without its list" "orca automations list failed"
printf 'not json\n' >"$FAKE/automations.json"
not_read "an answer that is no JSON" "orca automations list failed"
driver true
mv "$SHIM" "$T/shim.away"
not_read "no Orca CLI" "No Orca CLI $SHIM"
mv "$T/shim.away" "$SHIM"
CODE=0
# shellcheck disable=SC2016,SC2031 # the jq program of the check, as written; PATH of this one call
OUT="$(JQ_FAIL_ON='select(.name == $n)' PATH="$T/jqdoctor:$PATH" bash "$AQ" autopilot automation --check 2>"$T/jq.err")" \
    || CODE=$?
check "jq failing on the listing: exit 1, never «missing» (exit $CODE: $(head -n 1 "$T/jq.err"))" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$(cat "$T/jq.err")" "Cannot read the listing of the Orca automations (jq failed)"'
run_aq autopilot automation --check --all
check "an unknown argument: exit 1, the usage (exit $CODE)" eval '[ "$CODE" = 1 ] && contains "$ERR" "usage: agent-queue autopilot automation [--check]"'
run_aq autopilot automation
check "without --check: the command of init as before (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [[ "$OUT" == "orca automations create --name '"'"'shop: автопилот'"'"' "* ]]'

finish
