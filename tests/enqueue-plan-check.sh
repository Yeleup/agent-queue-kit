#!/usr/bin/env bash
# Check of `agent-queue enqueue-plan` (docs/autopilot.md) against a fake gh that keeps the issues and labels of the
# repository in files: the «MVP» issue first (labels agent:mvp and, with --autopilot, agent:autopilot, never `agent`),
# then the plan's tasks in dependency order with «MVP: #E», «Зависит от #N, #M» with the real numbers and their key
# markers, the checklist and the limits of the MVP issue; nothing created for a refused plan (bad JSON, duplicate key,
# unknown dependency, cycle, missing or unknown field, a dependency line in a text) or a refused --mvp; a re-run after
# gh failed on the way (before a create, after a create, at the checklist) creates only what is missing; --mvp appends
# tasks and checklist items to an existing MVP and keeps its ticks and limits; a gh failure is exit 1, never 0 or 4; the
# existing queue commands (list, has-work, claim) never take the MVP issue for a queue item while the plan's tasks are
# claimable in dependency order; with more than 1000 newer issues of the owner a re-run (plain and --mvp) still finds
# the MVP issue and every task (the whole REST listing, page by page, pull requests left out), and a listing that fails
# on a later page or misses #E is exit 1; a new MVP issue whose body as created (every task «not queued yet») is over
# 60000 characters and an --mvp that would make the body of #E too long are refused before anything is created; a task
# allows another package only by a decision of Fable in the log of the MVP; while #E has agent:autopilot, an --mvp (or
# a re-run of the plan file) whose new keys would give the MVP more tasks than the limit total of #E — its checklist
# items, «ещё не в очереди» ones included, plus the new keys — is refused (exit 4) before a label, an issue or an edit,
# total read from #E every time (raised by the owner: accepted; a broken block: refused), a recovery re-run without a
# new key is never refused, and without the label the tasks are added as before; a plan with part_of (the parts of a
# split task, which the driver of a kit before #55 enqueued) is a plan with an unknown field — exit 4, nothing created
# in GitHub, with --mvp, with --mvp --driver and without; a line «Часть #N» in a text is text, enqueue-plan writes no such
# line of its own; a part made before #55 («Часть #N» in its body) is a task of the MVP like any other — found by its
# key, not created again, a dependency of a new task, an item of the checklist.
#
#   bash tests/enqueue-plan-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake" AGENT_QUEUE_CACHE_DIR="$T/cache"
mkdir -p "$HOME" "$T/bin" "$FAKE" "$T/plans"

# --- the fake gh -----------------------------------------------------------------------------------------------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh over $FAKE/issues.json (issues as `gh issue list --json` prints them, `pr: true` for a pull request) and
# $FAKE/labels (one name per line); every call is appended to $FAKE/calls. `issue list` stops at --limit (default 30)
# like gh; `api repos/<repo>/issues?…` is the REST listing (pull requests too, per_page per page, default 30; `labels`
# applied, `since` not: a superset), only its first page without --paginate, every page with it; `api
# repos/<repo>/issues/comments?…` the comments of every issue.
#   $FAKE/fail            a regex: a matching call fails (exit $FAKE/fail-code, default 1) and changes nothing
#   $FAKE/creates-left    so many more `issue create` succeed, the next ones fail — before the issue exists, or with
#                         $FAKE/fail-after-create after it was created (an answer lost on the way back)
#   $FAKE/fail-page       the REST listing prints its first page, then fails (a page lost on the way)
#   $FAKE/hide            an issue number the REST listing leaves out (a listing that is not complete)
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/calls"
if [ -f "$FAKE/fail" ] && [[ "$*" =~ $(cat "$FAKE/fail") ]]; then
    echo "HTTP 502: Bad Gateway (fake)" >&2
    exit "$(cat "$FAKE/fail-code" 2>/dev/null || echo 1)"
fi
sub="${1:-} ${2:-}"
shift 2 || shift "$#"
jq_expr="" state=open author="" search="" title="" body_file="" body="" limit=30 paginate=no labels=() add_labels=() pos=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        -R | --color | --description | --json) shift 2 ;;
        --limit) limit="$2"; shift 2 ;;
        --paginate) paginate=yes; shift ;;
        --jq) jq_expr="$2"; shift 2 ;;
        --state) state="$2"; shift 2 ;;
        --author) author="$2"; shift 2 ;;
        --search) search="$2"; shift 2 ;;
        --label) labels+=("$2"); shift 2 ;;
        --add-label) add_labels+=("$2"); shift 2 ;;
        --title) title="$2"; shift 2 ;;
        --body-file) body_file="$2"; shift 2 ;;
        --body) body="$2"; shift 2 ;;
        --force) shift ;;
        -*) echo "fake gh: unexpected flag $1" >&2; exit 98 ;;
        *) pos+=("$1"); shift ;;
    esac
done
emit() { if [ -n "$jq_expr" ]; then jq -r "$jq_expr"; else cat; fi; }
save() { jq -c . >"$FAKE/issues.tmp" && mv "$FAKE/issues.tmp" "$FAKE/issues.json"; }
read_body() { if [ "$body_file" = - ]; then cat; else cat "$body_file"; fi; }
json_of() { printf '%s\n' "$@" | jq -R . | jq -sc 'map(select(. != ""))'; }
case "$sub" in
    "api user") echo '{"login":"owner"}' | emit ;;
    "api repos/acme/shop/issues/comments?"*)
        jq -c '[.[] | .number as $n | .comments[] | {issue_url: "https://api.github.com/repos/acme/shop/issues/\($n)",
            user: {login: .author.login}, body, created_at: .createdAt}]' "$FAKE/issues.json" | emit
        ;;
    "api repos/acme/shop/issues?"*)
        query="${sub#*\?}"
        param() { tr '&' '\n' <<<"$query" | sed -n "s/^$1=//p"; }
        per_page="$(param per_page)"
        per_page="${per_page:-30}"
        rest="$(jq -c --arg state "$(param state)" --arg creator "$(param creator)" --arg direction "$(param direction)" \
            --arg labels "$(param labels)" --argjson hide "$(cat "$FAKE/hide" 2>/dev/null || echo 0)" '
            [.[] | select(.number != $hide)
                | select(($state | if . == "" then "open" else . end) as $s | $s == "all" or (.state | ascii_downcase) == $s)
                | select($creator == "" or .author.login == $creator)
                | [.labels[].name] as $names | select(all($labels | split(",")[] | select(. != ""); . as $l | $names | index($l) != null))
                | {number, title, body, state: (.state | ascii_downcase), user: {login: .author.login}, labels: [.labels[] | {name}],
                   created_at: .createdAt, closed_at: (.closedAt // null)}
                  + (if .pr then {pull_request: {url: "x"}} else {} end)]
            | sort_by(.number) | if $direction == "asc" then . else reverse end' "$FAKE/issues.json")"
        total="$(jq length <<<"$rest")"
        page=0
        while :; do
            jq -c --argjson p "$page" --argjson s "$per_page" '.[$p * $s:($p + 1) * $s]' <<<"$rest" | emit
            page=$((page + 1))
            { [ "$paginate" = yes ] && [ $((page * per_page)) -lt "$total" ]; } || break
            if [ -f "$FAKE/fail-page" ]; then
                echo "HTTP 502: Bad Gateway (fake, page $((page + 1)))" >&2
                exit 1
            fi
        done
        ;;
    "api repos/"*)
        n="${sub##*/}"
        issue="$(jq -c --argjson n "$n" '.[] | select(.number == $n)' "$FAKE/issues.json")"
        if [ -z "$issue" ]; then
            echo "gh: Not Found (HTTP 404)" >&2
            exit 1
        fi
        jq -c '{number, title, body, state: (.state | ascii_downcase), user: {login: .author.login}, labels: [.labels[] | {name}],
                created_at: .createdAt, closed_at: (.closedAt // null)}
            + (if .pr then {pull_request: {url: "x"}} else {} end)' <<<"$issue" | emit
        ;;
    "label list") jq -R . "$FAKE/labels" | jq -sc --arg s "$search" 'map(select(. != "" and contains($s)) | {name: .})' | emit ;;
    "label create") grep -qxF -- "${pos[0]}" "$FAKE/labels" || printf '%s\n' "${pos[0]}" >>"$FAKE/labels" ;;
    "issue create")
        for label in "${labels[@]}"; do
            grep -qxF -- "$label" "$FAKE/labels" || { echo "could not add label: '$label' not found" >&2; exit 1; }
        done
        lost=no
        if [ -f "$FAKE/creates-left" ]; then
            left="$(cat "$FAKE/creates-left")"
            echo $((left - 1)) >"$FAKE/creates-left"
            if [ "$left" -le 0 ]; then
                [ -f "$FAKE/fail-after-create" ] || { echo "HTTP 502: Bad Gateway (fake create)" >&2; exit 1; }
                lost=yes
            fi
        fi
        body="$(read_body)"
        n="$(jq '[.[].number] | max + 1' "$FAKE/issues.json")"
        jq --argjson n "$n" --arg t "$title" --arg b "$body" --argjson l "$(json_of "${labels[@]}")" \
            --arg at "$(date -u -d "@$((1790000000 + n * 60))" +%Y-%m-%dT%H:%M:%SZ)" \
            '. + [{number: $n, title: $t, body: $b, state: "OPEN", labels: ($l | map({name: .})), author: {login: "owner"},
                   createdAt: $at, updatedAt: $at, comments: []}]' "$FAKE/issues.json" | save
        if [ "$lost" = yes ]; then
            echo "HTTP 502: Bad Gateway (fake, after the create)" >&2
            exit 1
        fi
        echo "https://github.com/acme/shop/issues/$n"
        ;;
    "issue list")
        jq -c --arg state "$state" --arg author "$author" --arg search "$search" --argjson labels "$(json_of "${labels[@]}")" '
            [.[] | select(.pr | not) | select($state == "all" or (.state | ascii_downcase) == $state)
                | select($author == "" or .author.login == $author)
                | [.labels[].name] as $names
                | select(all($labels[]; . as $l | $names | index($l) != null))
                | select(($search | startswith("label:") | not)
                    or any($search | ltrimstr("label:") | split(",")[]; . as $l | $names | index($l) != null))]
            | sort_by(-.number) | .[:($limit | tonumber)]' --arg limit "$limit" "$FAKE/issues.json" | emit
        ;;
    "issue view") jq -c --argjson n "${pos[0]}" '.[] | select(.number == $n)' "$FAKE/issues.json" | emit ;;
    "issue edit")
        if [ -n "$body_file" ]; then
            body="$(read_body)"
            jq --argjson n "${pos[0]}" --arg b "$body" 'map(if .number == $n then .body = $b else . end)' "$FAKE/issues.json" | save
        fi
        jq --argjson n "${pos[0]}" --argjson l "$(json_of "${add_labels[@]}")" \
            'map(if .number == $n then .labels += ($l | map({name: .})) else . end)' "$FAKE/issues.json" | save
        ;;
    "issue comment")
        jq --argjson n "${pos[0]}" --arg b "$body" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
            'map(if .number == $n then .comments += [{author: {login: "owner"}, body: $b, createdAt: $at}] else . end)' \
            "$FAKE/issues.json" | save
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

new_project "$T/shop" '{"version": 1, "project": "shop", "repo": "acme/shop", "tests": {"full": "make test"},
    "data_rule": "No real data.", "automation": {"name": "shop: очередь агентов", "trigger": "*/5 * * * *"}}'
cd "$T/shop"

# world: the repository before a plan — no labels; #38 an open note of the owner, #39 an issue of someone else that
# carries a task marker of MVP #41 (never a task of the plan), #40 a closed queue issue; the next issue is #41.
world() {
    rm -f "$FAKE"/*
    : >"$FAKE/labels"
    jq -n '[{number: 38, title: "Заметка", body: "", state: "OPEN", labels: [], author: {login: "owner"}},
        {number: 39, title: "Чужая", body: "<!-- agent-queue:mvp-task mvp=41 key=auth stage=1 -->\nMVP: #41", state: "OPEN",
         labels: [{name: "agent"}], author: {login: "stranger"}},
        {number: 40, title: "Старая задача", body: "", state: "CLOSED", labels: [{name: "agent"}], author: {login: "owner"}}]
        | map(. + {createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", comments: []})' >"$FAKE/issues.json"
}
issue() { jq -c --argjson n "$1" '.[] | select(.number == $n)' "$FAKE/issues.json"; }
body_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .body' "$FAKE/issues.json"; }
labels_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | [.labels[].name] | join(",")' "$FAKE/issues.json"; }
count_issues() { jq length "$FAKE/issues.json"; }
creates() { grep -c '^issue create' "$FAKE/calls" || true; }
# writes() is empty when no call changed GitHub.
writes() { grep -E '^(issue (create|edit|comment|close)|label create)' "$FAKE/calls" || true; }
close_issue() {
    jq --argjson n "$1" 'map(if .number == $n then .state = "CLOSED" | .labels |= map(select(.name != "agent:in-progress")) else . end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
# section <number> <name>: the lines of the body of the issue between <!-- agent-queue:<name> --> and its end marker.
section() { body_of "$1" | sed -n "/^<!-- agent-queue:$2 -->\$/,/^<!-- \/agent-queue:$2 -->\$/p"; }

# The plan of the checks: five tasks, two stages, not listed in dependency order (orders-list first).
cat >"$T/plans/shop.json" <<'EOF'
{
  "title": "Магазин цветов",
  "acceptance": "Покупатель выбирает букет, оформляет заказ и видит его статус.\nВладелец видит заказы в панели.",
  "owner_only": ["Аккаунт платёжной системы и его ключи", "Домен и почта"],
  "tasks": [
    {"key": "orders-list", "title": "Список заказов в панели", "what": "Страница /admin/orders: таблица заказов, новые сверху.\nКолонки: номер, букет, сумма, статус.",
     "acceptance": ["Тест: владелец видит заказы, новые сверху", "Тест: покупатель получает 403"], "depends_on": ["orders", "auth"], "stage": 2},
    {"key": "auth", "title": "Вход владельца по паролю", "what": "Вход в панель по паролю владельца.", "acceptance": ["Тест: верный пароль пускает, неверный — нет"],
     "packages": ["laravel/breeze"], "stage": 1},
    {"key": "catalog", "title": "Каталог букетов", "what": "Страница каталога с фото и ценой.", "acceptance": ["Тест: каталог показывает букеты"], "stage": 1},
    {"key": "orders", "title": "Оформление заказа", "what": "Форма заказа букета.", "acceptance": ["Тест: заказ сохраняется"], "depends_on": ["catalog"], "stage": 1},
    {"key": "status", "title": "Статус заказа для покупателя", "what": "Страница статуса по ссылке из письма.", "acceptance": ["Тест: статус виден по ссылке"],
     "depends_on": ["orders"], "packages": [], "stage": 2}
  ]
}
EOF
PLAN="$T/plans/shop.json"
PLAN_ID="$(printf '%s' 'Магазин цветов' | git hash-object --stdin | cut -c1-16)"

echo "# a plan into an empty queue, with --autopilot"
world
run_aq enqueue-plan --autopilot "$PLAN"
check "exit 0, nothing on stderr but the log (exit $CODE${ERR:+, stderr: $(tail -n 1 <<<"$ERR")})" [ "$CODE" = 0 ]
same '{"mvp":41,"mvp_created":true,"autopilot":true,"tasks":{"orders-list":45,"auth":42,"catalog":43,"orders":44,"status":46},"created":["auth","catalog","orders","orders-list","status"],"existing":[]}' \
    "$OUT" "the answer: the MVP issue and every task by key, created in dependency order"
same "MVP: Магазин цветов|Вход владельца по паролю|Каталог букетов|Оформление заказа|Список заказов в панели|Статус заказа для покупателя" \
    "$(jq -r '[.[] | select(.number >= 41) | .title] | join("|")' "$FAKE/issues.json")" \
    "the MVP issue first, then the tasks in dependency order (catalog before orders, orders and auth before orders-list)"
same "agent:mvp,agent:autopilot" "$(labels_of 41)" "the MVP issue: labels agent:mvp and agent:autopilot, not agent"
for n in 42 43 44 45 46; do
    same agent "$(labels_of "$n")" "#$n: an ordinary queue issue (label agent only)"
    check "#$n: the line «MVP: #41»" grep -qx 'MVP: #41' <(body_of "$n")
done
same "agent agent:in-progress agent:blocked agent:mvp agent:autopilot" "$(tr '\n' ' ' <"$FAKE/labels" | sed 's/ $//')" \
    "the labels are created on first need: the queue's, then agent:mvp and agent:autopilot"
check "the labels come before the first create" eval '[ "$(grep -n "^label create" "$FAKE/calls" | tail -n 1 | cut -d: -f1)" -lt "$(grep -n "^issue create" "$FAKE/calls" | head -n 1 | cut -d: -f1)" ]'
same "" "$(body_of 42 | grep '^Зависит' || true)" "auth: no dependency line"
same "Зависит от #43" "$(body_of 44 | grep '^Зависит')" "orders: depends on catalog by its number"
same "Зависит от #42, #44" "$(body_of 45 | grep '^Зависит')" "orders-list: the numbers of auth and orders, never the MVP issue"
same "Зависит от #44" "$(body_of 46 | grep '^Зависит')" "status: depends on orders"
same "$(cat <<'EOF'
<!-- agent-queue:mvp-task mvp=41 key=orders-list stage=2 -->
MVP: #41
Зависит от #42, #44

## Что сделать

Страница /admin/orders: таблица заказов, новые сверху.
Колонки: номер, букет, сумма, статус.

## Критерии приёмки

- Тест: владелец видит заказы, новые сверху
- Тест: покупатель получает 403

## Пакеты

Новых пакетов задача не ставит. Другой пакет — только по решению Fable, записанному в журнал решений задачи «MVP» #41 (комментарий «🤖 Решение по #N»).

Этап 2 плана MVP #41, ключ `orders-list`.
EOF
)" "$(body_of 45)" "the body of a task: its key marker, MVP and dependency lines, the text, criteria, packages and stage"
check "auth: its packages" grep -qF 'Задача ставит пакеты: `laravel/breeze`.' <(body_of 42)
for n in 42 43 44 45 46; do
    check "#$n: another package only by a decision of Fable in the log of #41" \
        grep -qF 'Другой пакет — только по решению Fable, записанному в журнал решений задачи «MVP» #41' <(body_of "$n")
done
check "the issues of the owner are read from the REST listing to its last page, oldest first" \
    grep -qF 'api repos/acme/shop/issues?state=all&creator=owner&sort=created&direction=asc&per_page=100 --paginate' "$FAKE/calls"
same "<!-- agent-queue:mvp plan=$PLAN_ID -->" "$(body_of 41 | head -n 1)" "the MVP issue: the marker of its plan (from the title) first"
for want in "https://github.com/acme/shop/tree/master/docs/mvp" "## Критерии приёмки MVP" \
    "Покупатель выбирает букет, оформляет заказ и видит его статус." "Владелец видит заказы в панели." \
    "- Аккаунт платёжной системы и его ключи" "- Домен и почта" "«🤖 Решение по #N»"; do
    check "the MVP issue names «$want»" grep -qF -- "$want" <(body_of 41)
done
CHECKLIST="$(cat <<'EOF'
<!-- agent-queue:checklist -->
### Этап 1
- [ ] #42 Вход владельца по паролю <!-- agent-queue:item key=auth -->
- [ ] #43 Каталог букетов <!-- agent-queue:item key=catalog -->
- [ ] #44 Оформление заказа <!-- agent-queue:item key=orders -->
### Этап 2
- [ ] #45 Список заказов в панели <!-- agent-queue:item key=orders-list -->
- [ ] #46 Статус заказа для покупателя <!-- agent-queue:item key=status -->
<!-- /agent-queue:checklist -->
EOF
)"
same "$CHECKLIST" "$(section 41 checklist)" "the checklist of the MVP issue: every task by stage with its number"
LIMITS="$(cat <<'EOF'
<!-- agent-queue:limits -->
- `in_progress`: 3 — задач MVP в работе одновременно
- `per_day`: 20 — задач MVP, взятых в работу за сутки
- `total`: 8 — всего задач MVP, с исправлениями после приёмки
<!-- /agent-queue:limits -->
EOF
)"
same "$LIMITS" "$(section 41 limits)" "the limits: 3, 20 and 5 tasks × 1.5 rounded up"
same 1 "$(grep -c '^issue create.*agent:mvp' "$FAKE/calls")" "exactly one create of an MVP issue"
same 6 "$(creates)" "one create per issue: the MVP issue and five tasks"

echo "# the queue: the MVP issue is never a queue item, the tasks are claimable in dependency order"
run_aq list
check "list: exit 0 (exit $CODE)" [ "$CODE" = 0 ]
check "list: no MVP issue" not grep -q '^#41' <<<"$OUT"
same "#42 agent||#43 agent||#44 agent|waits:#43|#45 agent|waits:#42,#44|#46 agent|waits:#44|" \
    "$(awk -F'\t' '{ w = ($3 ~ /^waits:/) ? $3 : ""; print $1 " " $2 "|" w "|" }' <<<"$OUT" | sort | tr -d '\n')" \
    "list: the tasks with their dependencies, read by the queue from the lines enqueue-plan wrote"
run_aq has-work
same 0 "$CODE" "has-work: there is work"
run_aq claim orca:a 41
check "claim of the MVP issue: refused, exit 1 (exit $CODE)" eval '[ "$CODE" = 1 ] && contains "$ERR" "is not claimable"'
run_aq claim orca:a
same 42 "$(jq -r .number <<<"$OUT" 2>/dev/null || true)" "claim: the oldest task without dependencies first (auth)"
run_aq claim orca:b
same 43 "$(jq -r .number <<<"$OUT" 2>/dev/null || true)" "claim: then catalog"
run_aq claim orca:c
same 3 "$CODE" "claim: nothing more while catalog and auth are open (exit 3)"
close_issue 43
run_aq claim orca:c
same 44 "$(jq -r .number <<<"$OUT" 2>/dev/null || true)" "claim: orders once catalog is closed"
close_issue 42
close_issue 44
run_aq claim orca:d
same 45 "$(jq -r .number <<<"$OUT" 2>/dev/null || true)" "claim: orders-list once auth and orders are closed (older than status)"
check "the MVP issue is still open and untouched by claim" eval '[ "$(issue 41 | jq -r ".state + \" \" + (.comments | length | tostring)")" = "OPEN 0" ]'

echo "# a re-run of the whole plan: nothing new"
: >"$FAKE/calls"
run_aq enqueue-plan --autopilot "$PLAN"
same '{"mvp":41,"mvp_created":false,"autopilot":true,"tasks":{"orders-list":45,"auth":42,"catalog":43,"orders":44,"status":46},"created":[],"existing":["auth","catalog","orders","orders-list","status"]}' \
    "$OUT" "re-run: exit $CODE, every task exists, the closed ones too"
same "" "$(writes)" "re-run: no create, no edit, no label"

echo "# --mvp: more tasks for the existing MVP #41"
# The owner (or the driver) ticked #42 in the checklist meanwhile.
jq 'map(if .number == 41 then .body |= sub("- \\[ \\] #42 "; "- [x] #42 ") else . end)' "$FAKE/issues.json" >"$FAKE/i.tmp"
mv "$FAKE/i.tmp" "$FAKE/issues.json"
cat >"$T/plans/more.json" <<'EOF'
{"tasks": [
  {"key": "reviews", "title": "Отзывы о заказе", "what": "Отзыв после доставки.", "acceptance": ["Тест: отзыв сохраняется"],
   "depends_on": ["orders-filter", "auth"], "stage": 3},
  {"key": "orders-filter", "title": "Фильтр заказов по статусу", "what": "Фильтр на странице заказов.", "acceptance": ["Тест: фильтр работает"],
   "depends_on": ["orders-list"], "stage": 2}
]}
EOF
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/more.json"
same '{"mvp":41,"mvp_created":false,"autopilot":true,"tasks":{"reviews":48,"orders-filter":47},"created":["orders-filter","reviews"],"existing":[]}' \
    "$OUT" "--mvp: exit $CODE, the new tasks by key"
same 0 "$(grep -c 'agent:mvp' "$FAKE/calls" || true)" "--mvp: no new MVP issue, no MVP label"
same "MVP: #41|Зависит от #45" "$(body_of 47 | sed -n '2,3p' | paste -sd '|')" "orders-filter: depends on the open task orders-list of #41"
same "MVP: #41|Зависит от #42, #47" "$(body_of 48 | sed -n '2,3p' | paste -sd '|')" "reviews: on a task of the file and a (closed) task of #41"
same "$(cat <<'EOF'
<!-- agent-queue:checklist -->
### Этап 1
- [x] #42 Вход владельца по паролю <!-- agent-queue:item key=auth -->
- [ ] #43 Каталог букетов <!-- agent-queue:item key=catalog -->
- [ ] #44 Оформление заказа <!-- agent-queue:item key=orders -->
### Этап 2
- [ ] #45 Список заказов в панели <!-- agent-queue:item key=orders-list -->
- [ ] #46 Статус заказа для покупателя <!-- agent-queue:item key=status -->
- [ ] #47 Фильтр заказов по статусу <!-- agent-queue:item key=orders-filter -->
### Этап 3
- [ ] #48 Отзывы о заказе <!-- agent-queue:item key=reviews -->
<!-- /agent-queue:checklist -->
EOF
)" "$(section 41 checklist)" "--mvp: the checklist gets the new tasks by stage, the tick stays"
same "$LIMITS" "$(section 41 limits)" "--mvp: the limits of #41 stay (the total is not recomputed)"
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/more.json"
check "--mvp again: exit 0, nothing created (exit $CODE)" eval '[ "$CODE" = 0 ] && [ -z "$(writes)" ] && [ "$(jq -c .existing <<<"$OUT")" = "[\"orders-filter\",\"reviews\"]" ]'

# refused <name> <stderr fragment> <args...>: exit 4, nothing on stdout, nothing written to GitHub, the reason on stderr.
refused() {
    local name="$1" want="$2"
    shift 2
    : >"$FAKE/calls"
    run_aq enqueue-plan "$@"
    check "$name: exit 4, nothing created, «$want» on stderr (exit $CODE${ERR:+, stderr: $(grep -m 1 REFUSED <<<"$ERR" || head -n 1 <<<"$ERR")})" \
        eval '[ "$CODE" = 4 ] && [ -z "$OUT" ] && [ -z "$(writes)" ] && contains "$ERR" "$want"'
}
# plan <name> <jq filter over the plan of the checks>: a variant of it in $T/plans/<name>.json.
plan() { jq "$2" "$PLAN" >"$T/plans/$1.json"; }

echo "# --mvp refused"
plan unknown-dep-mvp '{tasks: [{key: "x", title: "X", what: "x", acceptance: ["x"], depends_on: ["nope"], stage: 1}]}'
refused "--mvp, a dependency neither in the file nor in #41" "dependency «nope» is not a task of the plan nor of MVP #41" --mvp 41 "$T/plans/unknown-dep-mvp.json"
refused "--mvp with the fields of a new MVP" "with --mvp the plan holds tasks only" --mvp 41 "$PLAN"
refused "--mvp of a queue task" "#45 has no label agent:mvp" --mvp 45 "$T/plans/more.json"
refused "--mvp of the owner's note" "#38 has no label agent:mvp" --mvp 38 "$T/plans/more.json"
refused "--mvp of someone else's issue" "#39 was not opened by owner" --mvp 39 "$T/plans/more.json"
refused "--mvp of a number that is no issue" "#999 is not an issue of acme/shop" --mvp 999 "$T/plans/more.json"
jq '. + [{number: 60, title: "MVP: старый", body: (.[] | select(.number == 41) | .body), state: "CLOSED", labels: [{name: "agent:mvp"}],
    author: {login: "owner"}, createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", comments: []},
    {number: 61, title: "PR", body: "", state: "OPEN", pr: true, labels: [{name: "agent:mvp"}], author: {login: "owner"},
     createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", comments: []},
    {number: 62, title: "MVP без чек-листа", body: "<!-- agent-queue:mvp plan=0123456789abcdef -->\nтекст", state: "OPEN",
     labels: [{name: "agent:mvp"}], author: {login: "owner"}, createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", comments: []}]' \
    "$FAKE/issues.json" >"$FAKE/i.tmp"
mv "$FAKE/i.tmp" "$FAKE/issues.json"
refused "--mvp of a closed MVP issue" "#60 is closed" --mvp 60 "$T/plans/more.json"
refused "--mvp of a pull request" "#61 is a pull request" --mvp 61 "$T/plans/more.json"
refused "--mvp of an MVP issue whose checklist markers are gone" "#62: its checklist markers" --mvp 62 "$T/plans/more.json"

echo "# part_of (the parts of a split task, before #55): an unknown field — exit 4, nothing created, with --mvp, --driver and without"
jq 'map(if .number == 41 then .body |= sub("- `total`: [0-9]+"; "- `total`: 20") else . end)' "$FAKE/issues.json" >"$FAKE/i.tmp"
mv "$FAKE/i.tmp" "$FAKE/issues.json"
cat >"$T/plans/parts.json" <<'EOF'
{"part_of": 45, "tasks": [
  {"key": "split-45-1", "title": "Таблица заказов", "what": "Таблица заказов.", "acceptance": ["Тест: таблица"], "depends_on": ["auth"], "stage": 2},
  {"key": "split-45-2", "title": "Колонки заказов", "what": "Колонки таблицы.", "acceptance": ["Тест: колонки"], "depends_on": ["split-45-1"], "stage": 2}]}
EOF
plan parts-new '. + {part_of: 45}'
refused "part_of without --mvp: an unknown field of the plan" 'unknown field "part_of" of the plan' "$T/plans/parts-new.json"
refused "part_of with --mvp: an unknown field of the plan" \
    'unknown field "part_of" of the plan (with --mvp the plan holds tasks only: #41 keeps its own title, criteria, list and limits)' \
    --mvp 41 "$T/plans/parts.json"
same "agent:mvp,agent:autopilot" "$(labels_of 41)" "setup: #41 under the autopilot and not blocked — the driver may enqueue into it"
refused "part_of with --mvp --driver (as the driver before #55 enqueued parts): an unknown field of the plan" \
    'unknown field "part_of" of the plan' --mvp 41 --driver "$T/plans/parts.json"
check "… no part anywhere: no issue with a line «Часть #45» or the key split-45-1" \
    eval '! jq -r ".[].body" "$FAKE/issues.json" | grep -qE "^Часть #45\$|key=split-45-1"'
jq 'del(.part_of) | .tasks[0].what += "\n- Часть #45 уже сделана."' "$T/plans/parts.json" >"$T/plans/parts-line.json"
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/parts-line.json"
same '0 {"split-45-1":63,"split-45-2":64}' "$CODE $(jq -c .tasks <<<"$OUT")" \
    "a line «Часть #45» in a text is text now (#55): the tasks are created"
same $'<!-- agent-queue:mvp-task mvp=41 key=split-45-1 stage=2 -->\nMVP: #41\nЗависит от #42' "$(body_of 63 | head -n 3)" \
    "… after «MVP: #41» only its dependencies"
same 0 "$(body_of 63 | grep -c '^Часть' || true)" "… enqueue-plan writes no line «Часть #N» of its own"
check "… the line stays where the plan put it, in «Что сделать»" eval 'body_of 63 | grep -qxF -- "- Часть #45 уже сделана."'

echo "# a part the driver of a kit before #55 made («Часть #N» in its body): a task of #41 like any other"
jq --arg b $'<!-- agent-queue:mvp-task mvp=41 key=split-46-1 stage=2 -->\nMVP: #41\nЧасть #46\nЗависит от #42\n\n## Что сделать\n\nСтраница статуса.\n' \
    '. + [{number: 65, title: "Статус заказа: страница", body: $b, state: "OPEN", labels: [{name: "agent"}], author: {login: "owner"},
           createdAt: "2026-01-02T00:00:00Z", updatedAt: "2026-01-02T00:00:00Z", comments: []}]' "$FAKE/issues.json" >"$FAKE/i.tmp"
mv "$FAKE/i.tmp" "$FAKE/issues.json"
cat >"$T/plans/after-part.json" <<'EOF'
{"tasks": [
  {"key": "split-46-1", "title": "Статус заказа: страница", "what": "Страница статуса.", "acceptance": ["Тест: статус виден"], "stage": 2},
  {"key": "status-mail", "title": "Письмо о статусе", "what": "Письмо при смене статуса.", "acceptance": ["Тест: письмо уходит"],
   "depends_on": ["split-46-1"], "stage": 2}]}
EOF
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/after-part.json"
same '0 {"split-46-1":65,"status-mail":66} ["status-mail"] ["split-46-1"]' "$CODE $(jq -c '.tasks, .created, .existing' <<<"$OUT" | paste -sd ' ')" \
    "the old part is found by its key and not created again; a new task may depend on it"
same "MVP: #41|Зависит от #65" "$(body_of 66 | sed -n '2,3p' | paste -sd '|')" "… the new task waits for the part, as for any task"
check "… the checklist of #41 lists the part like any task" \
    eval 'section 41 checklist | grep -qxF -- "- [ ] #65 Статус заказа: страница <!-- agent-queue:item key=split-46-1 -->"'

echo "# without --autopilot: no agent:autopilot anywhere"
world
# The MVP's own texts may have lines that a task may not: the MVP issue is no queue issue.
jq '.acceptance += "\nMVP: магазин принимает заказы.\nЗависит от #12 не больше, чем раньше." | .tasks[1].what += "\nMVP: сначала вход."' \
    "$PLAN" >"$T/plans/mvp-texts.json"
run_aq enqueue-plan "$T/plans/mvp-texts.json"
check "exit 0, autopilot false; «MVP: …» and «Зависит от #N» lines in the MVP's criteria, «MVP: …» without a number in a task (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -c "[.mvp, .autopilot]" <<<"$OUT")" = "[41,false]" ]'
same "agent:mvp" "$(labels_of 41)" "the MVP issue: agent:mvp only"
check "the label agent:autopilot is not created" not grep -qx 'agent:autopilot' "$FAKE/labels"
world
run_aq setup-labels
same "agent agent:in-progress agent:blocked" "$(tr '\n' ' ' <"$FAKE/labels" | sed 's/ $//')" "setup-labels still creates only the queue's labels"

echo "# a refused plan: nothing is created"
world
printf '{"title": "Магазин цветов",\n' >"$T/plans/broken.json"
refused "invalid JSON" "is not valid JSON" "$T/plans/broken.json"
printf '[1, 2]\n' >"$T/plans/array.json"
refused "not an object" "the plan is not a JSON object" "$T/plans/array.json"
plan dup '.tasks[2].key = "auth"'
refused "a duplicate key" "key «auth» names 2 tasks of the plan" "$T/plans/dup.json"
plan unknown-dep '.tasks[3].depends_on = ["catalog", "payments"]'
refused "an unknown dependency" "task «orders»: dependency «payments» is not a task of the plan" "$T/plans/unknown-dep.json"
plan cycle '.tasks[2].depends_on = ["status"]'
refused "a cycle (catalog waits for status, status for orders, orders for catalog)" \
    "the dependencies form a cycle: orders → catalog → status → orders" \
    "$T/plans/cycle.json"
plan self '.tasks[1].depends_on = ["auth"]'
refused "a task that depends on itself" "the dependencies form a cycle: auth → auth" "$T/plans/self.json"
plan bad-key '.tasks[1].key = "Auth_1"'
refused "a malformed key" "key: lowercase Latin letters" "$T/plans/bad-key.json"
plan no-what 'del(.tasks[2].what)'
refused "a task without what" "tasks[2] «catalog»: what: a non-empty text expected" "$T/plans/no-what.json"
plan no-criteria '.tasks[2].acceptance = []'
refused "a task without acceptance criteria" "acceptance: a non-empty array" "$T/plans/no-criteria.json"
plan no-stage '.tasks[2].stage = 0'
refused "a stage that is not a positive integer" "stage: a positive integer expected" "$T/plans/no-stage.json"
plan typo '.tasks[3] |= (.depends = .depends_on | del(.depends_on))'
refused "an unknown field (a typo of depends_on)" 'unknown field "depends"' "$T/plans/typo.json"
plan no-owner 'del(.owner_only)'
refused "no owner_only" "owner_only: an array of lines expected" "$T/plans/no-owner.json"
plan no-tasks '.tasks = []'
refused "no tasks" "tasks: a non-empty array expected" "$T/plans/no-tasks.json"
plan dep-line '.tasks[2].what += "\n- Зависит от #12"'
refused "a dependency line in the text of a task" "has a dependency line" "$T/plans/dep-line.json"
plan mvp-line '.tasks[2].acceptance += ["MVP: #3"]'
refused "a line «MVP: #…» in the criteria of a task" "has a line «MVP: #…»" "$T/plans/mvp-line.json"
plan mvp-marker '.acceptance += "\n<!-- /agent-queue:checklist -->"'
refused "a marker of agent-queue in the criteria of the MVP" "acceptance holds a marker of agent-queue" "$T/plans/mvp-marker.json"
plan marker '.tasks[2].what += "\n<!-- agent-queue:mvp-task mvp=1 key=x stage=1 -->"'
refused "a marker of agent-queue in a text" "holds a marker of agent-queue" "$T/plans/marker.json"
plan low-total '.limits = {total: 4}'
refused "limits.total below the plan" "limits.total 4 is below the 5 tasks of the plan" "$T/plans/low-total.json"
plan bad-limit '.limits = {per_day: "20"}'
refused "a limit that is not a number" "limits.per_day: a positive integer expected" "$T/plans/bad-limit.json"
# Review round 1 of #54 (finding 9): a task the agent could not read in the simple format of 30.11.2026 is refused
# before anything is written — a criterion with HTML, a what whose unclosed code block hides «Критерии приёмки».
plan html-criterion '.tasks[2].acceptance = ["На странице виден элемент <details> со списком букетов"]'
refused "a criterion with HTML (<details>)" "task «catalog»: its issue would not be read by self-check — the issue body, section «Критерии приёмки», line" "$T/plans/html-criterion.json"
check "… the refusal names the line of the criterion and the reason: HTML" contains "$ERR" "HTML (a tag or a comment): a point is plain text, without HTML"
plan open-fence '.tasks[2].what += "\n\nПример:\n\n```\nphp artisan catalog:import"'
refused "a what with an unclosed code block that hides the section of the criteria" "task «catalog»: its issue would not be read by self-check" "$T/plans/open-fence.json"
check "… the refusal says the heading «Критерии приёмки» is inside a code block" contains "$ERR" "the heading «Критерии приёмки» is inside a code block"
plan comment-criterion '.tasks[0].acceptance += ["<!-- заметка для себя -->"]'
refused "a criterion that is an HTML comment" "task «orders-list»: its issue would not be read by self-check" "$T/plans/comment-criterion.json"
plan box-criterion '.tasks[2].acceptance = ["[x] Тест: каталог показывает букеты"]'
refused "a criterion that self-check would read otherwise (a checkbox mark)" "self-check would not read its «Критерии приёмки» as the acceptance of the plan" "$T/plans/box-criterion.json"
same 3 "$(count_issues)" "nothing was created by any refused plan"

echo "# a task of a plan, from enqueue-plan to the agent's self-check: its criteria are its points (#54, review round 1)"
plan code-criterion '.tasks[2].acceptance = ["Тест: `catalog:list --json` печатает `<details>` и `<!-- x -->` как текст", "Тест: каталог показывает букеты"]'
world
run_aq enqueue-plan "$T/plans/code-criterion.json"
check "inline code with tags in a criterion is text: the plan is accepted (exit $CODE${ERR:+: $(grep -m 1 REFUSED <<<"$ERR")})" [ "$CODE" = 0 ]
CREATED="$OUT"
CAT="$(jq -r .tasks.catalog <<<"$CREATED")"
for key in orders-list auth catalog orders status; do
    n="$(jq -r --arg k "$key" '.tasks[$k]' <<<"$CREATED")"
    run_aq self-check "$n"
    check "the created task «$key» (#$n) reads in self-check: its section «Критерии приёмки», its points the plan's criteria, by text (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR")})" \
        eval '[ "$CODE" = 0 ] && [ "$(jq -c "[.section, [.points[].text]]" <<<"$OUT")" = "$(jq -c --arg k "$key" "[\"Критерии приёмки\", (.tasks[] | select(.key == \$k) | .acceptance)]" "$T/plans/code-criterion.json")" ]'
done
check "… the criterion with inline code kept as text (#$CAT)" eval 'run_aq self-check "$CAT"; [ "$(jq -r ".points[0].text" <<<"$OUT")" = "Тест: \`catalog:list --json\` печатает \`<details>\` и \`<!-- x -->\` как текст" ]'

echo "# usage errors: exit 1, nothing created"
world
for args in "" "--mvp" "--mvp abc $PLAN" "--mvp 41 --autopilot $T/plans/more.json" "--autopilot" "--bogus $PLAN" \
    "$T/plans/no-such.json" "$PLAN $PLAN"; do
    : >"$FAKE/calls"
    # shellcheck disable=SC2086 # the arguments are split on purpose
    run_aq enqueue-plan $args
    check "enqueue-plan $args: exit 1, nothing created (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ -z "$(writes)" ]'
done
run_aq enqueue-plan --kit "$PLAN"
check "enqueue-plan --kit: exit 1, «only with enqueue and list» (exit $CODE)" eval '[ "$CODE" = 1 ] && contains "$ERR" "only with enqueue and list"'
same 3 "$(count_issues)" "nothing was created by a usage error"

echo "# gh fails: exit 1, never 0 or 4"
world
printf '^api repos/acme/shop/issues[?]\n' >"$FAKE/fail"
: >"$FAKE/calls"
run_aq enqueue-plan "$PLAN"
check "the listing of the issues fails: exit 1, nothing created (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ -z "$(writes)" ]'
printf '^issue create\n' >"$FAKE/fail"
printf '4\n' >"$FAKE/fail-code"
run_aq enqueue-plan "$PLAN"
check "a create fails with gh's exit 4: exit 1, not the refusal 4 (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
rm -f "$FAKE/fail" "$FAKE/fail-code"
printf '^api user\n' >"$FAKE/fail"
run_aq enqueue-plan "$PLAN"
check "gh api user fails: exit 1 (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
rm -f "$FAKE/fail"
printf '^api repos/acme/shop/issues/41$\n' >"$FAKE/fail"
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/more.json"
check "reading #E fails (not a 404): exit 1, not a refusal (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ -z "$(writes)" ]'
rm -f "$FAKE/fail"
# The kit's own jq broken: an error, never an accepted or a refused plan.
mkdir -p "$T/jqfail"
printf '#!/usr/bin/env bash\necho "jq: broken" >&2\nexit 127\n' >"$T/jqfail/jq"
chmod +x "$T/jqfail/jq"
: >"$FAKE/calls"
CODE=0
PATH="$T/jqfail:$PATH" bash "$AQ" enqueue-plan "$PLAN" >"$T/out" 2>/dev/null || CODE=$?
check "jq fails: exit 1, nothing created (exit $CODE)" eval '[ "$CODE" = 1 ] && [ ! -s "$T/out" ] && [ -z "$(writes)" ]'

echo "# a re-run after gh failed before a create: only the missing tasks"
world
printf '3\n' >"$FAKE/creates-left"
run_aq enqueue-plan "$PLAN"
check "the 4th create fails: exit 1, nothing on stdout (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
same "41 42 43" "$(jq -r '[.[] | select(.number >= 41) | .number] | join(" ")' "$FAKE/issues.json")" "the MVP issue, auth and catalog exist"
check "the MVP issue lists the missing tasks as not queued yet" grep -qF -- '- [ ] Оформление заказа — ещё не в очереди <!-- agent-queue:item key=orders -->' <(body_of 41)
rm -f "$FAKE/creates-left"
close_issue 42
: >"$FAKE/calls"
run_aq enqueue-plan "$PLAN"
same '{"mvp":41,"mvp_created":false,"autopilot":false,"tasks":{"orders-list":45,"auth":42,"catalog":43,"orders":44,"status":46},"created":["orders","orders-list","status"],"existing":["auth","catalog"]}' \
    "$OUT" "re-run: exit $CODE, the same MVP issue, only the missing tasks (auth, closed meanwhile, is not created again)"
same 3 "$(creates)" "re-run: three creates"
same 0 "$(grep -c '^issue create.*agent:mvp' "$FAKE/calls" || true)" "re-run: no second MVP issue"
same "Зависит от #42, #44" "$(body_of 45 | grep '^Зависит')" "re-run: the dependencies by the numbers of the first run"
same "$CHECKLIST" "$(section 41 checklist)" "re-run: the checklist lists every task"

echo "# a re-run after a create that reached GitHub but not its answer"
world
printf '0\n' >"$FAKE/creates-left"
touch "$FAKE/fail-after-create"
run_aq enqueue-plan "$PLAN"
check "the MVP issue is created, gh fails: exit 1 (exit $CODE)" eval '[ "$CODE" = 1 ] && [ "$(count_issues)" = 4 ]'
rm -f "$FAKE/creates-left" "$FAKE/fail-after-create"
run_aq enqueue-plan "$PLAN"
check "re-run: the MVP issue is found by the id of its plan, five tasks created (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -c "[.mvp, .mvp_created, (.created | length)]" <<<"$OUT")" = "[41,false,5]" ]'
same 1 "$(jq '[.[] | select(.body | startswith("<!-- agent-queue:mvp plan="))] | length' "$FAKE/issues.json")" "one MVP issue"
world
printf '2\n' >"$FAKE/creates-left"
touch "$FAKE/fail-after-create"
run_aq enqueue-plan "$PLAN"
check "catalog is created, gh fails: exit 1 (exit $CODE)" eval '[ "$CODE" = 1 ] && [ "$(count_issues)" = 6 ]'
rm -f "$FAKE/creates-left" "$FAKE/fail-after-create"
run_aq enqueue-plan "$PLAN"
same '["orders","orders-list","status"] ["auth","catalog"]' "$(jq -r '"\(.created | tojson) \(.existing | tojson)"' <<<"$OUT")" \
    "re-run: catalog is not created twice (exit $CODE)"
same 1 "$(jq '[.[] | select(.body | contains("key=catalog stage=1"))] | length' "$FAKE/issues.json")" "one issue of catalog"

echo "# a re-run after the checklist edit failed"
world
printf '^issue edit\n' >"$FAKE/fail"
run_aq enqueue-plan "$PLAN"
check "every task created, the edit fails: exit 1 (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ "$(count_issues)" = 9 ]'
rm -f "$FAKE/fail"
: >"$FAKE/calls"
run_aq enqueue-plan "$PLAN"
check "re-run: nothing created, the checklist written (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(creates)" = 0 ] && [ "$(grep -c "^issue edit 41" "$FAKE/calls")" = 1 ]'
same "$CHECKLIST" "$(section 41 checklist)" "re-run: the checklist lists every task"

echo "# two open MVP issues of one plan: refused"
jq '. + [(.[] | select(.number == 41) | .number = 70)]' "$FAKE/issues.json" >"$FAKE/i.tmp"
mv "$FAKE/i.tmp" "$FAKE/issues.json"
refused "two open MVP issues of the plan" "several open MVP issues of this plan: #41, #70" "$PLAN"

echo "# a long history: the MVP issue and its tasks are older than the newest 1000 issues of the owner"
world
run_aq enqueue-plan "$PLAN"
check "the plan: exit 0 (exit $CODE)" [ "$CODE" = 0 ]
run_aq enqueue-plan --mvp 41 "$T/plans/more.json"
check "--mvp: exit 0, orders-filter #47 and reviews #48 (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -c "[.tasks[\"orders-filter\"], .tasks.reviews]" <<<"$OUT")" = "[47,48]" ]'
# 1060 newer issues and pull requests of the owner (every 20th a pull request); the pull request #1000 carries the
# marker of a task «delivery» of #41 — a pull request is no task.
jq '. + [range(49; 1109) as $n | {number: $n, title: "Заметка \($n)", body: "", state: "CLOSED", labels: [], author: {login: "owner"},
        createdAt: "2026-01-02T00:00:00Z", updatedAt: "2026-01-02T00:00:00Z", comments: [], pr: ($n % 20 == 0)}]
    | map(if .number == 1000 then .body = "<!-- agent-queue:mvp-task mvp=41 key=delivery stage=3 -->\nMVP: #41" | .state = "OPEN" else . end)' \
    "$FAKE/issues.json" >"$FAKE/i.tmp"
mv "$FAKE/i.tmp" "$FAKE/issues.json"
same "" "$(gh issue list -R acme/shop --state all --author owner --limit 1000 --json number --jq '.[] | select(.number <= 48) | .number')" \
    "the MVP issue and its tasks are not among the newest 1000 issues of the owner"
: >"$FAKE/calls"
run_aq enqueue-plan "$PLAN"
same '{"mvp":41,"mvp_created":false,"autopilot":false,"tasks":{"orders-list":45,"auth":42,"catalog":43,"orders":44,"status":46},"created":[],"existing":["auth","catalog","orders","orders-list","status"]}' \
    "$OUT" "a long history, the plan again: exit $CODE, the MVP issue and every task found"
same "" "$(writes)" "a long history, the plan again: no second MVP issue, no task twice, no edit"
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/more.json"
same '{"mvp":41,"mvp_created":false,"autopilot":false,"tasks":{"reviews":48,"orders-filter":47},"created":[],"existing":["orders-filter","reviews"]}' \
    "$OUT" "a long history, --mvp again: exit $CODE, both tasks found"
same "" "$(writes)" "a long history, --mvp again: nothing written"
cat >"$T/plans/later.json" <<'EOF2'
{"tasks": [{"key": "delivery", "title": "Доставка букета", "what": "Выбор времени доставки.", "acceptance": ["Тест: время доставки сохраняется"],
  "depends_on": ["auth", "reviews"], "stage": 3}]}
EOF2
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/later.json"
same '{"mvp":41,"mvp_created":false,"autopilot":false,"tasks":{"delivery":1109},"created":["delivery"],"existing":[]}' \
    "$OUT" "a long history, --mvp with a task on old keys: exit $CODE, created (the pull request with its marker is no task)"
same "MVP: #41|Зависит от #42, #48" "$(body_of 1109 | sed -n '2,3p' | paste -sd '|')" "delivery: the numbers of the old tasks auth and reviews"
check "the checklist of #41 gets delivery in stage 3" grep -qxF -- '- [ ] #1109 Доставка букета <!-- agent-queue:item key=delivery -->' <(section 41 checklist)
same 8 "$(section 41 checklist | grep -c 'agent-queue:item')" "the checklist of #41: every task once (5 + 2 + 1)"
# #1109 is on the last of the 12 pages of the listing, #41 on the first.
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/later.json"
check "a long history, --mvp again: delivery (on the last page of the listing) found, nothing written (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -c .existing <<<"$OUT")" = "[\"delivery\"]" ] && [ -z "$(writes)" ]'
touch "$FAKE/fail-page"
: >"$FAKE/calls"
run_aq enqueue-plan "$PLAN"
check "the listing fails after its first page: exit 1, nothing written (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ -z "$(writes)" ]'
rm -f "$FAKE/fail-page"
printf '41\n' >"$FAKE/hide"
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/later.json"
check "a listing without #41: exit 1, «the listing is incomplete», nothing written (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ -z "$(writes)" ] && contains "$ERR" "the listing is incomplete"'
rm -f "$FAKE/hide"

echo "# a new MVP issue: its body is checked as it is created (every task «not queued yet»), to the character"
world
# The edit of the checklist fails: the MVP issue keeps the body it was created with.
printf '^issue edit\n' >"$FAKE/fail"
run_aq enqueue-plan "$PLAN"
rm -f "$FAKE/fail"
same 5 "$(body_of 41 | grep -c 'ещё не в очереди')" "the MVP issue as created lists its five tasks as not queued yet (exit $CODE)"
# The body as the command makes it ends with a line feed, which the fake drops: «\n» + k letters more in the criteria
# make it CREATED + 2 + k characters long.
CREATED="$(issue 41 | jq '.body | length')"
world
plan edge ".acceptance += \"\\n\" + (\"я\" * $((60000 - CREATED - 2)))"
run_aq enqueue-plan "$T/plans/edge.json"
check "a body of 60000 characters as created: exit 0, the MVP issue made (exit $CODE)" eval '[ "$CODE" = 0 ] && [ "$(jq .mvp <<<"$OUT")" = 41 ]'
world
plan over ".acceptance += \"\\n\" + (\"я\" * $((60000 - CREATED - 1)))"
refused "a body of 60001 characters as created (with the numbers of the tasks it would be shorter)" \
    "the body of the MVP issue would be longer than 60000 characters" "$T/plans/over.json"

echo "# --mvp that would make the body of the MVP issue too long: refused before anything is created"
world
jq -n '{title: "Большой MVP", acceptance: ([range(1; 1701) | "Критерий приёмки MVP номер \(.)."] | join("\n")), owner_only: [],
    limits: {total: 1000}, tasks: [{key: "base", title: "Основа", what: "Основа магазина.", acceptance: ["Тест: основа"], stage: 1}]}' \
    >"$T/plans/big.json"
run_aq enqueue-plan "$T/plans/big.json"
check "a plan with long criteria: exit 0, the MVP issue #41 (exit $CODE)" eval '[ "$CODE" = 0 ] && [ "$(jq .mvp <<<"$OUT")" = 41 ]'
check "its body is over 55000 characters, below 60000" eval '[ "$(issue 41 | jq ".body | length")" -gt 55000 ] && [ "$(issue 41 | jq ".body | length")" -le 60000 ]'
jq -n '{tasks: [range(1; 61) | {key: "extra-\(.)", title: "Дополнительная задача номер \(.) плана", what: "Доработка.",
    acceptance: ["Тест: доработка"], stage: 2}]}' >"$T/plans/many.json"
BIG_BODY="$(body_of 41)"
refused "--mvp of 60 tasks over the size of #41" "#41: with the tasks of the plan in its checklist its body would be" --mvp 41 "$T/plans/many.json"
check "the refusal names the limit" contains "$ERR" "more than 60000"
same "$BIG_BODY" "$(body_of 41)" "the body of #41 is unchanged"
same 2 "$(count_issues | jq '. - 3')" "no task of the refused plan was created"
jq '{tasks: .tasks[:2]}' "$T/plans/many.json" >"$T/plans/two.json"
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/two.json"
check "--mvp of two of them fits: exit 0, two creates, one edit (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(creates)" = 2 ] && [ "$(grep -c "^issue edit 41" "$FAKE/calls")" = 1 ]'

echo "# the limit total of an MVP under the autopilot: enqueue-plan refuses more tasks, before anything is created"
# tasks <key>...: a plan of --mvp with one task per key, in stage 3.
tasks() {
    printf '%s\n' "$@" | jq -R . | jq -sc '{tasks: map({key: ., title: "Доработка \(.)", what: "Доработка.", acceptance: ["Тест: доработка"], stage: 3})}'
}
set_total() { # set_total <n>: the number of total in the limits block of #41, as the owner edits it
    jq --arg t "$1" 'map(if .number == 41 then .body |= sub("`total`: [0-9]+"; "`total`: \($t)") else . end)' "$FAKE/issues.json" >"$FAKE/i.tmp"
    mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
world
run_aq enqueue-plan --autopilot "$PLAN"
check "the plan with --autopilot: #41, five tasks, total 8 (exit $CODE)" eval '[ "$CODE" = 0 ] && [ "$(jq .mvp <<<"$OUT")" = 41 ]'
tasks fix-a fix-b fix-c >"$T/plans/three.json"
run_aq enqueue-plan --mvp 41 "$T/plans/three.json"
same '0 ["fix-a","fix-b","fix-c"]' "$CODE $(jq -c .created <<<"$OUT")" "--mvp of three more: eight of eight, accepted"
tasks fix-d >"$T/plans/one.json"
LABELS_BEFORE="$(cat "$FAKE/labels")"
BODY_BEFORE="$(body_of 41)"
refused "--mvp of a ninth task, total 8" "MVP #41 is under the autopilot (agent:autopilot) and its limit total is 8: it has 8 tasks, the plan adds 1 (fix-d) — 9 in all" \
    --mvp 41 "$T/plans/one.json"
same "$LABELS_BEFORE|$BODY_BEFORE|9" "$(cat "$FAKE/labels")|$(body_of 41)|$(count_issues | jq '. - 3')" \
    "the refusal created no label, no issue and left the checklist of #41 as it was"
set_total 9
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/one.json"
same '0 ["fix-d"]' "$CODE $(jq -c .created <<<"$OUT")" "the owner raises total to 9 in #41: the ninth task is accepted (total read from #41 now)"
set_total 3
: >"$FAKE/calls"
run_aq enqueue-plan --mvp 41 "$T/plans/three.json"
check "a recovery re-run that brings no new key is never refused, even over total (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ -z "$(writes)" ] && [ "$(jq -c .existing <<<"$OUT")" = "[\"fix-a\",\"fix-b\",\"fix-c\"]" ]'
run_aq enqueue-plan --autopilot "$PLAN"
same "0 []" "$CODE $(jq -c .created <<<"$OUT")" "… and so is a re-run of the plan file"
plan more-keys '.tasks += [{key: "gifts", title: "Подарочная открытка", what: "Открытка к букету.", acceptance: ["Тест: открытка"], stage: 2}]'
refused "a re-run of the plan file that brings a new key to #41 over total" "it has 9 tasks, the plan adds 1 (gifts) — 10 in all" \
    "$T/plans/more-keys.json"
set_total 10
run_aq enqueue-plan "$T/plans/more-keys.json"
same '0 ["gifts"]' "$CODE $(jq -c .created <<<"$OUT")" "… accepted once total is 10"
jq 'map(if .number == 41 then .body |= sub("- `total`: 10"; "- `total`: десять") else . end)' "$FAKE/issues.json" >"$FAKE/i.tmp"
mv "$FAKE/i.tmp" "$FAKE/issues.json"
tasks fix-e >"$T/plans/fix-e.json"
refused "a limits block the owner broke: --mvp with a new key refused" "its limit total cannot be read: \`total\`: «десять — всего задач MVP" \
    --mvp 41 "$T/plans/fix-e.json"
jq 'map(if .number == 41 then .labels |= map(select(.name != "agent:autopilot")) else . end)' "$FAKE/issues.json" >"$FAKE/i.tmp"
mv "$FAKE/i.tmp" "$FAKE/issues.json"
run_aq enqueue-plan --mvp 41 "$T/plans/fix-e.json"
same '0 ["fix-e"]' "$CODE $(jq -c .created <<<"$OUT")" "without agent:autopilot on #41 the limits do not hold: added as before"
echo "# total counts the items «ещё не в очереди» of the checklist: planned tasks"
world
plan five-of-five '.limits = {total: 5}'
printf '2\n' >"$FAKE/creates-left"
run_aq enqueue-plan --autopilot "$T/plans/five-of-five.json"
rm -f "$FAKE/creates-left"
same "1 5 1" "$CODE $(body_of 41 | grep -c 'ещё не в очереди') $(count_issues | jq '. - 4')" \
    "an interrupted run: #41 and one task created, the checklist of #41 lists all five as not queued yet"
tasks fix-a >"$T/plans/fix-a.json"
refused "--mvp of a new key while four planned tasks are not created yet" "it has 5 tasks, the plan adds 1 (fix-a) — 6 in all" \
    --mvp 41 "$T/plans/fix-a.json"
run_aq enqueue-plan --autopilot "$T/plans/five-of-five.json"
same "0 4" "$CODE $(jq '.created | length' <<<"$OUT")" "the recovery re-run creates the four: no new key, never refused"

finish
