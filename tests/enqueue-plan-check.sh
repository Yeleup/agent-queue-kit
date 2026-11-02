#!/usr/bin/env bash
# Check of `agent-queue enqueue-plan` (docs/autopilot.md) against a fake gh that keeps the issues and labels of the
# repository in files: the «MVP» issue first (labels agent:mvp and, with --autopilot, agent:autopilot, never `agent`),
# then the plan's tasks in dependency order with «MVP: #E», «Зависит от #N, #M» with the real numbers and their key
# markers, the checklist and the limits of the MVP issue; nothing created for a refused plan (bad JSON, duplicate key,
# unknown dependency, cycle, missing or unknown field, a dependency line in a text) or a refused --mvp; a re-run after
# gh failed on the way (before a create, after a create, at the checklist) creates only what is missing; --mvp appends
# tasks and checklist items to an existing MVP and keeps its ticks and limits; a gh failure is exit 1, never 0 or 4; and
# the existing queue commands (list, has-work, claim) never take the MVP issue for a queue item while the plan's tasks
# are claimable in dependency order.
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
# $FAKE/labels (one name per line); every call is appended to $FAKE/calls.
#   $FAKE/fail            a regex: a matching call fails (exit $FAKE/fail-code, default 1) and changes nothing
#   $FAKE/creates-left    so many more `issue create` succeed, the next ones fail — before the issue exists, or with
#                         $FAKE/fail-after-create after it was created (an answer lost on the way back)
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/calls"
if [ -f "$FAKE/fail" ] && [[ "$*" =~ $(cat "$FAKE/fail") ]]; then
    echo "HTTP 502: Bad Gateway (fake)" >&2
    exit "$(cat "$FAKE/fail-code" 2>/dev/null || echo 1)"
fi
sub="${1:-} ${2:-}"
shift 2 || shift "$#"
jq_expr="" state=open author="" search="" title="" body_file="" body="" labels=() add_labels=() pos=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        -R | --limit | --color | --description | --json) shift 2 ;;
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
    "api repos/"*)
        n="${sub##*/}"
        issue="$(jq -c --argjson n "$n" '.[] | select(.number == $n)' "$FAKE/issues.json")"
        if [ -z "$issue" ]; then
            echo "gh: Not Found (HTTP 404)" >&2
            exit 1
        fi
        jq -c '{number, title, body, state: (.state | ascii_downcase), user: {login: .author.login}, labels: [.labels[] | {name}]}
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
            | sort_by(-.number)' "$FAKE/issues.json" | emit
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

Новых пакетов задача не ставит. Другой пакет — только по решению, записанному в журнал решений задачи «MVP» #41 (комментарий «🤖 Решение по #N»).

Этап 2 плана MVP #41, ключ `orders-list`.
EOF
)" "$(body_of 45)" "the body of a task: its key marker, MVP and dependency lines, the text, criteria, packages and stage"
check "auth: its packages" grep -qF 'Задача ставит пакеты: `laravel/breeze`.' <(body_of 42)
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
- `total`: 8 — всего задач MVP, с частями после деления и исправлениями после приёмки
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
same 3 "$(count_issues)" "nothing was created by any refused plan"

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
printf '^issue list\n' >"$FAKE/fail"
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

finish
