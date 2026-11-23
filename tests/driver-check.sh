#!/usr/bin/env bash
# Check of the driver of the autopilot of an MVP (docs/autopilot.md, «Драйвер»; lib/autopilot.sh) against a fake gh
# that keeps the issues, pull requests, comments and labels of the repository in files: the lease of the MVP issue (a
# second driver stops at once, the same owner renews it, a lease not renewed for its time is broken, release; no
# GitHub call); `autopilot has-work` (1 and one read of GitHub without an MVP issue under the autopilot; 0 for a task
# on splitting, an unfinished step, a due summary or the acceptance due; 1 for a blocked MVP issue, one without
# agent:autopilot, one whose lease a running driver holds, and once the acceptance step ended; 2 when gh fails, never
# «no work»); `autopilot state`; the step marks (posted once, an end without a start and a start without the autopilot
# refused, a driver that lost the lease posts nothing); the split of a task — Fable's parts plan checked and saved once
# (a malformed answer refused with nothing saved, a second answer never replaces the first), the parts enqueued with
# «MVP: #E» and «Часть #N», the decision «🤖 Решение по #N: деление» in the log and in the task, the dependents waiting
# for the parts (their other numbers and the rest of the body kept) before the original is closed with links to the
# parts, its draft pull request closed unmerged with the branch kept, other issues unchanged; a driver resuming after a
# crash at any of these steps creates no second set of parts and posts no comment twice, also over an empty comment, one
# of blanks, one without a body and a single line before the decision an earlier kit posted; a part is never split
# again; the limit total refuses the parts with exit 5 and nothing created, and `autopilot block` hands the MVP issue
# (or a part) to the owner; a split the owner took back (agent:split removed, agent:blocked, closed) is exit 4 for
# parts and divide — never «no plan», so a resumed driver ends the step without asking Fable —, also with a saved plan;
# the autopilot switched off or #E or #N blocked while enqueue-plan waits for its lock (enqueue-plan --driver) or
# between any two writes of divide (after the first part, the decision in the log, the first dependent, the comment on
# the pull request, the closing comment): no later write, and once switched on again each item exactly once; a valid answer longer than one argument takes; a failure of
# gh or git where a command read it inside an argument before (the last read of the task in divide, its second read in
# parts, the git common dir of the lease) is an error, never «closed», «refused» or «free»; the daily summary (merged,
# in progress, blocked with the question, Fable's decisions, what is left per stage, the limits), posted once a day,
# not after the autopilot was switched off meanwhile; the command of the driver's automation; the acceptance — the
# driver's worktree at a freshly fetched origin/<base> prepared by autopilot.app.setup (a fresh one each time, a failing
# setup named, --remove; no GitHub call), `autopilot acceptance` (the running step, its outcome, the rounds of the cycle,
# the stand and the criteria for review-app), a round of fixes (the answer checked and saved once, the tasks of the
# same MVP with keys accept-<n>-<k> in the checklist, the round comment once; a resumed driver creates and posts nothing
# twice, also after a failed comment), a second round, the stop after two (blocked, resume refused until a task is
# added), the owner's remarks enqueued with --mvp and resume, a new cycle of rounds, ready (the stand and what the owner
# may do, blocked, posted once) and accept (refused before the ready of the current tasks; agent:autopilot removed before
# #E is closed, the comment once, a repeat after a failed close finishes, after success changes nothing); refusals —
# malformed answers, the limit total, a blocked #E, a task open, no autopilot.app, the autopilot switched off between the
# ready comment and the label, gh failing; a driver that crashed between the ready or stop comment and agent:blocked —
# the resumed one runs the same command without a text: one comment, #E blocked, the step ended; not once a task was
# added since; the stand of the ready comment with <main> in its commands — "$M", set by the block itself, which run
# as published from another checkout of the clone starts and stops the stand in the main checkout, no local path
# posted; accept — jq failing on the labels to remove is an error before any write; a task added in another clone or
# reopened between its writes stops it (exit 4) before the comment or the close, #E stays open; it waits for an
# enqueue-plan of this clone that holds the lock.
#
#   bash tests/driver-check.sh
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
# Fake gh over $FAKE/issues.json — issues and pull requests (`pr: true`, `head: <branch>`) as `gh issue view --json`
# prints them, comments included — and $FAKE/labels (one name per line); every call is appended to $FAKE/calls. The REST
# forms (`api repos/<repo>/issues/<n>` and its `/comments`, the listings `issues?state=…&labels=…&creator=…` with
# pull requests, `issues/comments?…`, `pulls?…` from $FAKE/pulls.json) come from the same records; `since` is not
# applied (a superset). $FAKE/fail is a regex: a matching call fails (exit 1, HTTP 502) and changes nothing.
# $FAKE/before is sourced before a call is run (it may fail it), $FAKE/after after a call succeeded ($sub, $pos and
# $body known): the owner acting between two calls of a command.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/calls"
if [ -f "$FAKE/fail" ] && [[ "$*" =~ $(cat "$FAKE/fail") ]]; then
    echo "HTTP 502: Bad Gateway (fake)" >&2
    exit 1
fi
# shellcheck disable=SC1091 # written by the checks
[ ! -f "$FAKE/before" ] || . "$FAKE/before"
sub="${1:-} ${2:-}"
shift 2 || shift "$#"
jq_expr="" state=open title="" body_file="" body="" head="" reason="" labels=() add_labels=() remove_labels=() pos=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        -R | --color | --description | --json | --search | --limit) shift 2 ;;
        --paginate | --force) shift ;;
        --jq) jq_expr="$2"; shift 2 ;;
        --state) state="$2"; shift 2 ;;
        --head) head="$2"; shift 2 ;;
        --title) title="$2"; shift 2 ;;
        --label) labels+=("$2"); shift 2 ;;
        --add-label) add_labels+=("$2"); shift 2 ;;
        --remove-label) remove_labels+=("$2"); shift 2 ;;
        --body-file) body_file="$2"; shift 2 ;;
        --body) body="$2"; shift 2 ;;
        --reason) reason="$2"; shift 2 ;;
        -*) echo "fake gh: unexpected flag $1" >&2; exit 98 ;;
        *) pos+=("$1"); shift ;;
    esac
done
emit() { if [ -n "$jq_expr" ]; then jq -r "$jq_expr"; else cat; fi; }
save() { jq -c . >"$FAKE/issues.tmp" && mv "$FAKE/issues.tmp" "$FAKE/issues.json"; }
read_body() { if [ "$body_file" = - ]; then cat; else cat "$body_file"; fi; }
json_of() { printf '%s\n' "$@" | jq -R . | jq -sc 'map(select(. != ""))'; }
now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
REST='{number, title, body, state: (.state | ascii_downcase), user: {login: .author.login}, labels: [.labels[] | {name}],
    created_at: .createdAt, closed_at: (.closedAt // null)} + (if .pr then {pull_request: {url: "x"}} else {} end)'
issue_of() { jq -c --argjson n "$1" '.[] | select(.number == $n)' "$FAKE/issues.json"; }
comment_on() { # comment_on <number> <body>
    jq --argjson n "$1" --arg b "$2" --arg at "$(now)" \
        'map(if .number == $n then .comments += [{author: {login: "owner"}, body: $b, createdAt: $at}] else . end)' \
        "$FAKE/issues.json" | save
}
case "$sub" in
    "api user") echo '{"login":"owner"}' | emit ;;
    "api repos/acme/shop/issues/comments?"*)
        jq -c '[.[] | .number as $n | .comments[] | {issue_url: "https://api.github.com/repos/acme/shop/issues/\($n)",
            user: {login: .author.login}, body, created_at: .createdAt}]' "$FAKE/issues.json" | emit
        ;;
    "api repos/acme/shop/issues?"*)
        query="${sub#*\?}"
        param() { tr '&' '\n' <<<"$query" | sed -n "s/^$1=//p"; }
        jq -c --arg state "$(param state)" --arg creator "$(param creator)" --arg labels "$(param labels)" --arg direction "$(param direction)" "
            [.[] | select(\$state == \"all\" or (.state | ascii_downcase) == (\$state | if . == \"\" then \"open\" else . end))
                | select(\$creator == \"\" or .author.login == \$creator)
                | [.labels[].name] as \$names | select(all(\$labels | split(\",\")[] | select(. != \"\"); . as \$l | \$names | index(\$l) != null))
                | $REST] | sort_by(.number) | if \$direction == \"asc\" then . else reverse end" "$FAKE/issues.json" | emit
        ;;
    "api repos/acme/shop/pulls?"*)
        query="${sub#*\?}"
        param() { tr '&' '\n' <<<"$query" | sed -n "s/^$1=//p"; }
        per="$(param per_page)" page="$(param page)"
        { cat "$FAKE/pulls.json" 2>/dev/null || echo '[]'; } | jq -c --arg base "$(param base)" \
            --argjson per "${per:-30}" --argjson page "${page:-1}" '
            [.[] | select($base == "" or .base.ref == $base)] | sort_by(.updated_at) | reverse | .[($page - 1) * $per:$page * $per]' | emit
        ;;
    "api repos/acme/shop/issues/"*/comments*)
        n="${sub#api repos/acme/shop/issues/}"
        n="${n%%/*}"
        issue="$(issue_of "$n")"
        [ -n "$issue" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
        jq -c '[.comments | to_entries[] | {id: (.key + 1), user: {login: .value.author.login}}
            + (if .value | has("body") then {body: .value.body} else {} end) + {created_at: .value.createdAt}]' <<<"$issue" | emit
        ;;
    "api repos/acme/shop/issues/"*)
        issue="$(issue_of "${sub##*/}")"
        [ -n "$issue" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
        jq -c "$REST" <<<"$issue" | emit
        ;;
    "label list") jq -R . "$FAKE/labels" | jq -sc 'map(select(. != "") | {name: .})' | emit ;;
    "label create") grep -qxF -- "${pos[0]}" "$FAKE/labels" || printf '%s\n' "${pos[0]}" >>"$FAKE/labels" ;;
    "issue create")
        for label in "${labels[@]}"; do
            grep -qxF -- "$label" "$FAKE/labels" || { echo "could not add label: '$label' not found" >&2; exit 1; }
        done
        body="$(read_body)"
        n="$(jq '[.[].number] | max + 1' "$FAKE/issues.json")"
        jq --argjson n "$n" --arg t "$title" --arg b "$body" --argjson l "$(json_of "${labels[@]}")" --arg at "$(now)" \
            '. + [{number: $n, title: $t, body: $b, state: "OPEN", labels: ($l | map({name: .})), author: {login: "owner"},
                   createdAt: $at, comments: []}]' "$FAKE/issues.json" | save
        echo "https://github.com/acme/shop/issues/$n"
        ;;
    "issue view") issue_of "${pos[0]}" | emit ;;
    "issue edit")
        for label in "${add_labels[@]}"; do
            grep -qxF -- "$label" "$FAKE/labels" || { echo "could not add label: '$label' not found" >&2; exit 1; }
        done
        if [ -n "$body_file" ]; then
            body="$(read_body)"
            jq --argjson n "${pos[0]}" --arg b "$body" 'map(if .number == $n then .body = $b else . end)' "$FAKE/issues.json" | save
        fi
        jq --argjson n "${pos[0]}" --argjson add "$(json_of "${add_labels[@]}")" --argjson remove "$(json_of "${remove_labels[@]}")" \
            'map(if .number == $n then .labels = ([.labels[] | select(.name as $l | $remove | index($l) | not)]
                + [$add[] | {name: .}] | unique_by(.name)) else . end)' "$FAKE/issues.json" | save
        ;;
    "issue comment" | "pr comment")
        [ -z "$body_file" ] || body="$(read_body)"
        comment_on "${pos[0]}" "$body"
        echo "https://github.com/acme/shop/issues/${pos[0]}#issuecomment-1"
        ;;
    "issue close" | "pr close")
        jq --argjson n "${pos[0]}" --arg at "$(now)" --arg reason "$reason" \
            'map(if .number == $n then .state = "CLOSED" | .closedAt = $at | .stateReason = $reason else . end)' "$FAKE/issues.json" | save
        ;;
    "pr list")
        jq -c --arg head "$head" --arg state "$state" \
            '[.[] | select(.pr and (.head // "") == $head and ($state == "all" or (.state | ascii_downcase) == $state)) | {number}]' \
            "$FAKE/issues.json" | emit
        ;;
    *)
        echo "fake gh: unexpected $sub" >&2
        exit 99
        ;;
esac
# shellcheck disable=SC1091 # written by the checks
[ ! -f "$FAKE/after" ] || . "$FAKE/after"
EOF
chmod +x "$T/bin/gh"
# git as it is, but $FAKE/git-fail fails reading the git common dir inside lib/queue.sh — after the command started
# (bin/agent-queue reads it too, to find the project).
REAL_GIT="$(command -v git)"
cat >"$T/bin/git" <<EOF
#!/usr/bin/env bash
if [ -f "\$FAKE/git-fail" ] && [[ " \$* " == *" --git-common-dir "* ]] && tr '\\0' ' ' <"/proc/\$PPID/cmdline" | grep -q 'lib/queue\\.sh'; then
    echo "fatal: cannot read the git dir (fake)" >&2
    exit 128
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$T/bin/git"
export PATH="$T/bin:$PATH"

CONFIG='{"version": 1, "project": "shop", "repo": "acme/shop", "tests": {"full": "make test"},
    "data_rule": "No real data.", "automation": {"name": "shop: очередь агентов", "trigger": "*/5 * * * *"}}'
new_project "$T/shop" "$CONFIG"
cd "$T/shop"
COMMON="$(git rev-parse --path-format=absolute --git-common-dir)"

ago() { date -u -d "$1 hours ago" +%Y-%m-%dT%H:%M:%SZ; }

# The bodies enqueue-plan writes (docs/autopilot.md), shortened. The checklist of #41 holds #42–#46.
MVP_BODY='<!-- agent-queue:mvp plan=0123456789abcdef -->
Задача «MVP» автопилота.

## Только владелец

- Домен и почта

## Задачи по этапам

<!-- agent-queue:checklist -->
### Этап 1
- [ ] #42 Вход владельца <!-- agent-queue:item key=auth -->
- [ ] #43 Каталог <!-- agent-queue:item key=catalog -->
### Этап 2
- [ ] #44 Список заказов <!-- agent-queue:item key=orders -->
- [ ] #45 Оплата заказа <!-- agent-queue:item key=payment -->
- [ ] #46 Статус заказа <!-- agent-queue:item key=status -->
<!-- /agent-queue:checklist -->

## Пределы автопилота

<!-- agent-queue:limits -->
- `in_progress`: 3 — задач MVP в работе одновременно
- `per_day`: 20 — задач MVP, взятых в работу за сутки
- `total`: 9 — всего задач MVP, с частями после деления и исправлениями после приёмки
<!-- /agent-queue:limits -->'
task_body() { # task_body <key> <stage> [<extra lines>]
    printf '<!-- agent-queue:mvp-task mvp=41 key=%s stage=%s -->\nMVP: #41\n%s\n## Что сделать\n\nЗадача %s.\n\nЭтап %s плана MVP #41, ключ `%s`.\n' \
        "$1" "$2" "${3:-}" "$1" "$2" "$1"
}

# world: the repository of the checks, every issue the owner's unless named otherwise.
#   #41 the MVP issue (agent:mvp, agent:autopilot), created two days ago, no comment
#   #42 auth, closed     #43 catalog, in progress     #44 orders, on splitting (agent:split), depends on #42
#   #45 payment — depends on #44 and #43 (a list item)  #46 status — depends on #44, its link form
#   #47 a queue issue outside the MVP that depends on #44 too (it waits for the parts as well)
#   #48 the draft pull request of #44 (branch agent/issue-44)     #49 a stranger's issue that depends on #44
world() {
    rm -f "$FAKE"/*
    rm -rf "$T/cache"
    printf '%s\n' agent agent:in-progress agent:blocked agent:mvp agent:autopilot agent:split >"$FAKE/labels"
    jq -n --arg mvp "$MVP_BODY" --arg t42 "$(task_body auth 1)" --arg t43 "$(task_body catalog 1)" \
        --arg t44 "$(task_body orders 2 'Зависит от #42')" --arg t45 "$(task_body payment 2 '- [ ] **Зависит от:** #44, #43')" \
        --arg t46 "$(task_body status 2 'Зависит от https://github.com/acme/shop/issues/44')" \
        --arg created "$(ago 48)" '
        def issue($n; $title; $body; $labels): {number: $n, title: $title, body: $body, state: "OPEN",
            labels: ($labels | map({name: .})), author: {login: "owner"}, comments: [], createdAt: $created};
        [issue(41; "MVP: Магазин"; $mvp; ["agent:mvp", "agent:autopilot"]),
         (issue(42; "Вход владельца"; $t42; ["agent"]) | .state = "CLOSED"),
         issue(43; "Каталог"; $t43; ["agent", "agent:in-progress"]),
         issue(44; "Список заказов"; $t44; ["agent", "agent:split"]),
         issue(45; "Оплата заказа"; $t45; ["agent"]),
         issue(46; "Статус заказа"; $t46; ["agent"]),
         issue(47; "Обычная задача"; "Зависит от #44\n\nТекст."; ["agent"]),
         (issue(48; "Список заказов (черновик)"; "Closes #44"; []) | .pr = true | .head = "agent/issue-44"),
         (issue(49; "Чужая"; "Зависит от #44"; ["agent"]) | .author.login = "stranger")]' >"$FAKE/issues.json"
    add_comment 44 owner '🤖 Отдано на деление (метка `agent:split`): задачу разделит драйвер автопилота MVP #41.'
    : >"$FAKE/calls"
}
issue_json() { jq -c --argjson n "$1" '.[] | select(.number == $n)' "$FAKE/issues.json"; }
body_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .body' "$FAKE/issues.json"; }
labels_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | [.labels[].name] | join(",")' "$FAKE/issues.json"; }
state_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .state' "$FAKE/issues.json"; }
comments_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .comments | length' "$FAKE/issues.json"; }
last_comment() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .comments[-1].body // ""' "$FAKE/issues.json"; }
count_issues() { jq length "$FAKE/issues.json"; }
add_comment() { # add_comment <number> <author> <body> [<created at>]
    jq --argjson n "$1" --arg a "$2" --arg b "$3" --arg at "${4:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}" \
        'map(if .number == $n then .comments += [{author: {login: $a}, body: $b, createdAt: $at}] else . end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
set_labels() { # set_labels <number> <labels csv>
    jq --argjson n "$1" --arg l "$2" 'map(if .number == $n then .labels = ($l | split(",") | map(select(. != "") | {name: .})) else . end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
set_field() { # set_field <number> <jq assignment>
    jq --argjson n "$1" "map(if .number == \$n then $2 else . end)" "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
writes() { grep -E '^(issue (create|edit|comment|close)|pr (comment|close)|label create)' "$FAKE/calls" || true; }
# gh_calls: the calls of gh but the user's login (a --jq program may span lines of the log).
gh_calls() { grep -E '^(api|issue|pr|label) ' "$FAKE/calls" | grep -cv '^api user ' || true; }

# Fable's answer for the split of #44: two parts, the second after the first, both after auth (#42, closed).
cat >"$T/answer.json" <<'EOF'
{"reasoning": "Список и фильтры независимы: сначала таблица, потом фильтры по статусу.",
 "tasks": [
   {"title": "Таблица заказов", "what": "Страница /admin/orders: таблица заказов, новые сверху.",
    "acceptance": ["Тест: владелец видит заказы, новые сверху"], "depends_on": ["auth"], "stage": 2},
   {"title": "Фильтры заказов", "what": "Фильтр таблицы заказов по статусу.",
    "acceptance": ["Тест: фильтр по статусу оставляет только такие заказы"], "depends_on": [1], "stage": 2}]}
EOF

echo "# lease: a second driver stops at once, the same owner renews, a stale lease is broken"
world
LEASE="$COMMON/agent-autopilot-41.lock"
run_aq autopilot lease acquire orca:term_a 41
check "acquire: exit 0, the file names the owner (exit $CODE, $ERR)" eval '[ "$CODE" = 0 ] && [ "$(cat "$LEASE")" = orca:term_a ]'
check "the lease reads no GitHub (not even the user)" [ ! -s "$FAKE/calls" ]
touch -d '-30 minutes' "$LEASE"
# shellcheck disable=SC2034 # read by the eval in check
start="$(date +%s)"
run_aq autopilot lease acquire orca:term_b 41
check "a second driver: exit 2 at once, holder named, the lease unchanged (exit $CODE)" \
    eval '[ "$CODE" = 2 ] && [ $(( $(date +%s) - start )) -lt 10 ] && contains "$ERR" "orca:term_a" && [ "$(cat "$LEASE")" = orca:term_a ]'
run_aq autopilot lease acquire orca:term_a 41
check "the same owner renews: exit 0, the lease fresh again" eval '[ "$CODE" = 0 ] && [ $(( $(date +%s) - $(stat -c %Y "$LEASE") )) -lt 60 ]'
run_aq autopilot lease acquire orca:term_b 42
check "the lease is per MVP issue: another MVP is free" eval '[ "$CODE" = 0 ] && [ "$(cat "$COMMON/agent-autopilot-42.lock")" = orca:term_b ]'
touch -d '-91 minutes' "$LEASE"
run_aq autopilot lease acquire orca:term_b 41
check "a lease not renewed for 90 minutes is broken: exit 0, the new owner" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$LEASE")" = orca:term_b ] && contains "$ERR" "Breaking the lease"'
run_aq autopilot lease release orca:term_a 41
check "release by another owner: exit 1, the lease kept" eval '[ "$CODE" = 1 ] && [ -f "$LEASE" ]'
run_aq autopilot lease release orca:term_b 41
check "release by its owner: removed" eval '[ "$CODE" = 0 ] && [ ! -e "$LEASE" ]'
run_aq autopilot lease release orca:term_b 41
same 0 "$CODE" "release of a free lease: exit 0"
run_aq autopilot lease acquire 'orca:term a' 41
same 1 "$CODE" "an owner with a space: exit 1"
run_aq autopilot lease take orca:term_a 41
same 1 "$CODE" "an unknown action: exit 1"
rm -f "$COMMON"/agent-autopilot-*.lock

echo "# has-work: one read without an MVP issue under the autopilot; never «no work» on a failure"
world
set_labels 41 agent:mvp
: >"$FAKE/calls"
run_aq autopilot has-work
same 1 "$CODE" "an MVP issue without agent:autopilot: no work"
same 1 "$(gh_calls)" "… after one read of GitHub besides the user"
check "… the read is the listing of the MVP issues under the autopilot" grep -q 'issues?state=open&labels=agent:mvp,agent:autopilot&creator=owner' "$FAKE/calls"
printf '^api repos/acme/shop/issues\\?state=open&labels' >"$FAKE/fail"
run_aq autopilot has-work
check "gh fails reading the MVP issues: exit 2 (exit $CODE)" eval '[ "$CODE" = 2 ] && contains "$ERR" "could not read"'
printf '^api user' >"$FAKE/fail"
run_aq autopilot has-work
same 2 "$CODE" "gh fails reading the user, before the command starts: exit 2"
run_aq autopilot state
same 1 "$CODE" "… the same failure for autopilot state: exit 1"
rm -f "$FAKE/fail"
world
run_aq autopilot has-work
check "a task on splitting: work (exit $CODE, $ERR)" eval '[ "$CODE" = 0 ] && contains "$ERR" "split"'
printf '^api repos/acme/shop/issues/41/comments' >"$FAKE/fail"
run_aq autopilot has-work
same 2 "$CODE" "gh fails reading the comments of the MVP issue: exit 2"
printf '^api repos/acme/shop/issues\\?state=open&creator' >"$FAKE/fail"
run_aq autopilot has-work
same 2 "$CODE" "gh fails reading the open issues: exit 2"
rm -f "$FAKE/fail"
: >"$FAKE/git-fail"
run_aq autopilot has-work
check "git fails reading the common dir of the lease after the start: exit 2, never a free lease in / (exit $CODE)" \
    eval '[ "$CODE" = 2 ] && contains "$ERR" "git common dir"'
run_aq autopilot state 41
same 1 "$CODE" "… autopilot state: exit 1"
run_aq autopilot lease acquire orca:term_a 41
same 1 "$CODE" "… lease acquire: exit 1"
rm -f "$FAKE/git-fail"
run_aq autopilot has-work
same 0 "$CODE" "git reads again: the work is seen"
set_labels 41 agent:mvp,agent:autopilot,agent:blocked
: >"$FAKE/calls"
run_aq autopilot has-work
check "a blocked MVP issue: no work, one read (exit $CODE, $(gh_calls) reads)" eval '[ "$CODE" = 1 ] && [ "$(gh_calls)" = 1 ]'
world
printf 'orca:term_a\n' >"$COMMON/agent-autopilot-41.lock"
: >"$FAKE/calls"
run_aq autopilot has-work
check "a running driver holds the lease: no work, no second driver (exit $CODE)" eval '[ "$CODE" = 1 ] && [ "$(gh_calls)" = 1 ] && contains "$ERR" "orca:term_a"'
touch -d '-91 minutes' "$COMMON/agent-autopilot-41.lock"
run_aq autopilot has-work
same 0 "$CODE" "a stale lease: work again (a crashed driver's step is finished)"
rm -f "$COMMON/agent-autopilot-41.lock"
set_labels 44 agent,agent:split,agent:blocked
add_comment 41 owner '🤖 Сводка автопилота MVP #41 — вчера' "$(ago 2)"
run_aq autopilot has-work
same 1 "$CODE" "a task on splitting that is blocked too is the owner's: no work"
world
set_labels 44 agent
run_aq autopilot has-work
same 0 "$CODE" "no task on splitting, #41 created two days ago without a summary: the summary is due"
add_comment 41 owner '🤖 Сводка автопилота MVP #41 — вчера' "$(ago 23)"
run_aq autopilot has-work
same 1 "$CODE" "the last summary 23 hours ago: no work"
add_comment 41 owner '🤖 Драйвер: начат шаг «сводка» (orca:term_a).'
run_aq autopilot has-work
check "an unfinished step (a start without an end): work" eval '[ "$CODE" = 0 ] && contains "$ERR" "unfinished"'
add_comment 41 owner '🤖 Драйвер: закончен шаг «сводка» (orca:term_a).'
add_comment 41 stranger '🤖 Драйвер: начат шаг «деление #45» (orca:term_x).'
run_aq autopilot has-work
same 1 "$CODE" "the step ended; a stranger's mark does not count: no work"
for n in 43 44 45 46; do set_field "$n" '.state = "CLOSED"'; done
run_aq autopilot has-work
check "every task of the MVP closed: the acceptance is due (exit $CODE, $ERR)" eval '[ "$CODE" = 0 ] && contains "$ERR" "acceptance"'
add_comment 41 owner '🤖 Драйвер: начат шаг «приёмка 5» (orca:term_a).'
add_comment 41 owner '🤖 Драйвер: закончен шаг «приёмка 5» (orca:term_a).'
run_aq autopilot has-work
same 1 "$CODE" "the acceptance step of these five tasks ended: no work on every tick"

echo "# state: what the driver needs, read only"
world
add_comment 41 owner '🤖 Драйвер: начат шаг «деление #44» (orca:term_a).'
printf 'orca:term_a\n' >"$COMMON/agent-autopilot-41.lock"
touch -d '-10 minutes' "$COMMON/agent-autopilot-41.lock"
: >"$FAKE/calls"
run_aq autopilot state 41
check "state: exit 0 (exit $CODE, $ERR)" [ "$CODE" = 0 ]
same '{"autopilot":true,"blocked":false,"lease":{"owner":"orca:term_a","minutes":10,"fresh":true},"unfinished":[{"step":"деление #44","by":"orca:term_a","kind":"split","issue":44}],"split":[{"issue":44,"part_of":null}],"due":true,"tasks":{"count":5,"open":4,"not_queued":0,"all_closed":false},"acceptance":{"due":false,"step":"приёмка 5"},"work":["unfinished","split","summary"]}' \
    "$(jq -c '{autopilot, blocked, lease, unfinished: [.unfinished[] | del(.at)], split, due: .summary.due, tasks, acceptance, work}' <<<"$OUT")" \
    "state: the lease, the unfinished split, the task on splitting, the summary due, the tasks and the acceptance"
check "state changes nothing" [ -z "$(writes)" ]
run_aq autopilot state
same "1 41" "$(jq -r '"\(length) \(.[0].mvp)"' <<<"$OUT")" "state without an issue: the MVP issues under the autopilot"
set_labels 41 agent:mvp
run_aq autopilot state 41
same 'false [] the MVP issue #41 has no label agent:autopilot: the autopilot is off' \
    "$(jq -r '"\(.autopilot) \(.work) \(.reason)"' <<<"$OUT")" "state without agent:autopilot: no work, the reason"
rm -f "$COMMON/agent-autopilot-41.lock"

echo "# step marks: once each, only with the lease and under the autopilot"
world
: >"$FAKE/calls"
run_aq autopilot step start orca:term_a 41 'деление #44'
same '0 {"mvp":41,"step":"деление #44","mark":"start","posted":true}' "$CODE $OUT" "start: posted"
same '🤖 Драйвер: начат шаг «деление #44» (orca:term_a).' "$(last_comment 41)" "start: the mark in #41"
check "start took the lease" eval '[ "$(cat "$COMMON/agent-autopilot-41.lock")" = orca:term_a ]'
run_aq autopilot step start orca:term_a 41 'деление #44'
same '0 false 1' "$CODE $(jq -r .posted <<<"$OUT") $(comments_of 41)" "start again (a resumed driver): not posted twice"
run_aq autopilot step start orca:term_b 41 'деление #44'
same '2 1' "$CODE $(comments_of 41)" "another driver while the lease is fresh: exit 2, nothing posted"
printf 'Части: #50, #51.\n' >"$T/end.md"
run_aq autopilot step end orca:term_a 41 'деление #44' "$T/end.md"
same '0 true' "$CODE $(jq -r .posted <<<"$OUT")" "end: posted"
same $'🤖 Драйвер: закончен шаг «деление #44» (orca:term_a).\n\nЧасти: #50, #51.' "$(last_comment 41)" "end: the mark with its text"
run_aq autopilot step end orca:term_a 41 'деление #44' "$T/end.md"
same '0 false 2' "$CODE $(jq -r .posted <<<"$OUT") $(comments_of 41)" "end again: not posted twice"
run_aq autopilot step end orca:term_a 41 'сводка'
same '4 2' "$CODE $(comments_of 41)" "end of a step never started: exit 4, nothing posted"
run_aq autopilot step start orca:term_a 41 'перекур'
same 1 "$CODE" "an unknown step: exit 1"
set_labels 41 agent:mvp
run_aq autopilot step start orca:term_a 41 'сводка'
same '4 2' "$CODE $(comments_of 41)" "start without agent:autopilot: exit 4, nothing posted"
set_labels 41 agent:mvp,agent:autopilot
printf '^issue comment 41' >"$FAKE/fail"
run_aq autopilot step start orca:term_a 41 'сводка'
same '1 2' "$CODE $(comments_of 41)" "gh fails posting: exit 1"
rm -f "$FAKE/fail" "$COMMON/agent-autopilot-41.lock"

echo "# parts: Fable's answer checked and saved once"
world
PLAN="$T/cache/autopilot/split-44.json"
run_aq autopilot parts 44 "$T/answer.json"
check "parts: exit 0, saved (exit $CODE, $ERR)" eval '[ "$CODE" = 0 ] && [ "$(jq -r .saved <<<"$OUT")" = true ] && [ -f "$PLAN" ]'
same '["split-44-1","split-44-2"]' "$(jq -c .keys <<<"$OUT")" "parts: the keys split-<N>-<k>"
same '44 41 44 ["auth"] ["split-44-1"]' "$(jq -c '[.plan.part_of, .mvp, .issue, .plan.tasks[0].depends_on, .plan.tasks[1].depends_on] | map(tojson) | join(" ")' -r "$PLAN")" \
    "parts: part_of, the MVP, a dependency by key and one on another part by number"
check "parts: the material line names the branch of #44 as material, not as a base" \
    eval 'contains "$(jq -r ".plan.tasks[0].what" "$PLAN")" "только материал, не основа: ветка \`agent/issue-44\`"'
check "parts writes nothing to GitHub" [ -z "$(writes)" ]
jq '.tasks[0].title = "Другое деление"' "$T/answer.json" >"$T/other.json"
run_aq autopilot parts 44 "$T/other.json"
same '0 false Таблица заказов' "$CODE $(jq -r .saved <<<"$OUT") $(jq -r '.plan.tasks[0].title' "$PLAN")" "a second answer never replaces the saved plan"
world
for bad in '{"reasoning": "x", "tasks": [{"title": "Одна", "what": "w", "acceptance": ["a"], "stage": 2}]}' \
    '{"reasoning": "x", "tasks": [{"key": "a", "title": "t", "what": "w", "acceptance": ["a"], "stage": 2}, {"title": "t", "what": "w", "acceptance": ["a"], "stage": 2}]}' \
    '{"reasoning": "x", "tasks": [{"title": "t", "what": "Зависит от #42", "acceptance": ["a"], "stage": 2}, {"title": "t", "what": "w", "acceptance": ["a"], "stage": 2}]}' \
    '{"reasoning": "x", "tasks": [{"title": "t", "what": "w", "acceptance": ["a"], "depends_on": ["payment"], "stage": 2}, {"title": "t", "what": "w", "acceptance": ["a"], "stage": 2}]}' \
    '{"reasoning": "x", "tasks": [{"title": "t", "what": "w", "acceptance": ["a"], "depends_on": [2], "stage": 2}, {"title": "t", "what": "w", "acceptance": ["a"], "depends_on": [1], "stage": 2}]}' \
    'not json'; do
    printf '%s\n' "$bad" >"$T/bad.json"
    run_aq autopilot parts 44 "$T/bad.json"
    check "a malformed answer is refused: exit 5, nothing saved, the reason named ($(head -c 60 <<<"$bad")…; $(grep -m1 REFUSED <<<"$ERR" || true))" \
        eval '[ "$CODE" = 5 ] && [ ! -e "$PLAN" ] && contains "$ERR" "REFUSED"'
done
run_aq autopilot parts 43 "$T/answer.json"
check "parts for a task not on splitting: exit 4, nothing saved" eval '[ "$CODE" = 4 ] && [ ! -e "$T/cache/autopilot/split-43.json" ]'
set_field 44 '.body |= sub("MVP: #41\n"; "MVP: #41\nЧасть #40\n")'
run_aq autopilot parts 44 "$T/answer.json"
check "parts for a part of a split task: exit 4, nothing saved" eval '[ "$CODE" = 4 ] && [ ! -e "$PLAN" ] && contains "$ERR" "never split again"'
world
set_labels 41 agent:mvp
run_aq autopilot parts 44 "$T/answer.json"
check "parts without agent:autopilot: exit 4, nothing saved" eval '[ "$CODE" = 4 ] && [ ! -e "$PLAN" ]'
world
set_labels 41 agent:mvp,agent:autopilot,agent:blocked
run_aq autopilot parts 44 "$T/answer.json"
check "parts while the MVP issue is blocked: exit 4, nothing saved" eval '[ "$CODE" = 4 ] && [ ! -e "$PLAN" ] && contains "$ERR" "waits for the owner"'
world
set_labels 44 agent,agent:split,agent:blocked
run_aq autopilot parts 44 "$T/answer.json"
check "parts for a task on splitting that the owner blocked: exit 4, nothing saved" eval '[ "$CODE" = 4 ] && [ ! -e "$PLAN" ] && contains "$ERR" "owner decides"'
world
# The second read of #44 — parts reads it again for part_of — fails.
cat >"$FAKE/before" <<'EOF'
if [ "$*" = "api repos/acme/shop/issues/44" ]; then
    seen=$(($(cat "$FAKE/seen" 2>/dev/null || echo 0) + 1))
    echo "$seen" >"$FAKE/seen"
    if [ "$seen" -ge 2 ]; then
        echo "HTTP 502: Bad Gateway (fake)" >&2
        exit 1
    fi
fi
EOF
run_aq autopilot parts 44 "$T/answer.json"
check "gh fails reading #44 again: exit 1, an error and not a refused answer, nothing saved (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ ! -e "$PLAN" ] && not contains "$ERR" "REFUSED"'
rm -f "$FAKE/before"

echo "# divide: the parts, the decision, the dependents, the pull request, the original closed — in this order"
world
run_aq autopilot divide 44
check "divide without a saved plan: exit 3, nothing written (exit $CODE)" eval '[ "$CODE" = 3 ] && [ -z "$(writes)" ]'
run_aq autopilot parts 44 "$T/answer.json"
before_49="$(body_of 49)" before_43="$(issue_json 43)"
: >"$FAKE/calls"
run_aq autopilot divide 44
check "divide: exit 0 (exit $CODE, $ERR)" [ "$CODE" = 0 ]
same '{"split-44-1":50,"split-44-2":51}' "$(jq -c .parts <<<"$OUT")" "divide: two parts created, #50 and #51"
check "each part: the marker, «MVP: #41» and «Часть #44» right after it" \
    eval '[ "$(body_of 50 | head -n 3)" = "$(printf "<!-- agent-queue:mvp-task mvp=41 key=split-44-1 stage=2 -->\nMVP: #41\nЧасть #44")" ] && [ "$(body_of 51 | sed -n 3p)" = "Часть #44" ]'
same 'Зависит от #42|Зависит от #50' "$(body_of 50 | grep '^Зависит' || true)|$(body_of 51 | grep '^Зависит' || true)" "the parts' dependencies: auth's #42, the first part"
same agent "$(labels_of 50)" "a part is a queue task"
check "the checklist of #41 lists the parts in stage 2" \
    eval 'contains "$(body_of 41)" "- [ ] #50 Таблица заказов <!-- agent-queue:item key=split-44-1 -->" && contains "$(body_of 41)" "- [ ] #51 Фильтры заказов <!-- agent-queue:item key=split-44-2 -->"'
same '🤖 Решение по #44: деление' "$(jq -r '.[] | select(.number == 41) | .comments[-1].body' "$FAKE/issues.json" | head -n 1)" "the decision in the log of #41"
check "… names the parts and Fable's reasoning" \
    eval 'contains "$(last_comment 41)" "#50 «Таблица заказов», #51 «Фильтры заказов»" && contains "$(last_comment 41)" "**Обоснование:** Список и фильтры независимы"'
check "the decision is in #44 too" eval '[ "$(jq -r ".[] | select(.number == 44) | [.comments[].body | select(startswith(\"🤖 Решение по #44: деление\"))] | length" "$FAKE/issues.json")" = 1 ]'
same '- [ ] **Зависит от:** #50, #51, #43' "$(body_of 45 | grep 'Зависит')" "a dependent: #44 replaced by the parts, its other number and its list form kept"
same 'Зависит от #50, #51' "$(body_of 46 | grep 'Зависит')" "a dependent through a link: the parts"
same "$(task_body payment 2 '- [ ] **Зависит от:** #50, #51, #43')" "$(body_of 45)" "the rest of the dependent's body (the marker line) unchanged"
same $'Зависит от #50, #51\n\nТекст.' "$(body_of 47)" "a queue issue outside the MVP that depended on #44 waits for the parts too"
same "$before_49" "$(body_of 49)" "a stranger's issue is left alone"
same "$before_43" "$(issue_json 43)" "an issue not depending on #44 unchanged"
same "CLOSED" "$(state_of 48)" "the draft pull request closed"
check "… with a comment naming the parts and the branch kept" \
    eval 'contains "$(last_comment 48)" "PR закрыт без мержа" && contains "$(last_comment 48)" "#50, #51" && contains "$(last_comment 48)" "agent/issue-44"'
check "… not merged, the branch not deleted (no merge or delete call)" not grep -qE 'pr merge|--delete-branch|git push' "$FAKE/calls"
same "CLOSED not planned" "$(state_of 44) $(jq -r '.[] | select(.number == 44) | .stateReason' "$FAKE/issues.json")" "#44 closed as not planned"
check "#44's last comment links the parts" eval 'contains "$(last_comment 44)" "🤖 Задача разделена драйвером автопилота MVP #41 на части: #50 «Таблица заказов», #51 «Фильтры заказов»"'
order="$(grep -oE '^(issue (create|close)|issue edit [0-9]+ -R acme/shop --body-file|issue comment 4[14]|pr (comment|close))' "$FAKE/calls" \
    | sed -E 's/^issue edit ([0-9]+).*/edit \1/' | uniq | paste -sd, -)"
same "issue create,edit 41,issue comment 41,issue comment 44,edit 45,edit 46,edit 47,pr comment,pr close,issue comment 44,issue close" "$order" \
    "the order: the parts and the checklist, the decision, the dependents, the pull request, the original closed last"
check "the dependents were rewritten before the original was closed" \
    eval '[ "$(grep -n "^issue edit 47" "$FAKE/calls" | cut -d: -f1)" -lt "$(grep -n "^issue close 44" "$FAKE/calls" | cut -d: -f1)" ]'
same '[45,46,47] [48]' "$(jq -c .dependents <<<"$OUT") $(jq -c .prs <<<"$OUT")" "divide: the dependents and the pull request it changed"
# shellcheck disable=SC2034 # read by the eval in check
snapshot="$(cat "$FAKE/issues.json")"
: >"$FAKE/calls"
run_aq autopilot divide 44
same "0 {\"split-44-1\":50,\"split-44-2\":51} []" "$CODE $(jq -c .parts <<<"$OUT") $(jq -c .dependents <<<"$OUT")" "divide again: the same parts"
check "divide again changes nothing (no issue, comment, edit or close)" eval '[ -z "$(writes)" ] && [ "$snapshot" = "$(cat "$FAKE/issues.json")" ]'

echo "# a driver resuming after a crash at any step creates nothing twice"
for crash in '^issue create .*Фильтры' '^issue edit 41 ' '^issue comment 44' '^issue edit 46' '^pr comment 48' '^pr close 48' '^issue comment 44 .*' '^issue close 44'; do
    world
    bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
    case "$crash" in '^issue comment 44 .*') crash_after=1 ;; *) crash_after=0 ;; esac
    printf '%s' "$crash" >"$FAKE/fail"
    if [ "$crash_after" = 1 ]; then
        # The decision reached #44; the driver dies before the close comment.
        printf '^issue close 44' >"$FAKE/fail"
    fi
    run_aq autopilot divide 44
    first="$CODE"
    rm -f "$FAKE/fail"
    run_aq autopilot divide 44
    check "crash at «$crash» (exit $first), then a resumed divide: exit 0, two parts, each comment once, #44 closed" \
        eval '[ "$first" = 1 ] && [ "$CODE" = 0 ] && [ "$(count_issues)" = 11 ] && [ "$(jq "[.[] | select(.body | test(\"Часть #44\"))] | length" "$FAKE/issues.json")" = 2 ] &&
            [ "$(jq -r ".[] | select(.number == 41) | [.comments[].body | select(startswith(\"🤖 Решение по #44\"))] | length" "$FAKE/issues.json")" = 1 ] &&
            [ "$(jq -r ".[] | select(.number == 44) | [.comments[].body | select(startswith(\"🤖 Решение по #44\") or startswith(\"🤖 Задача разделена\"))] | length" "$FAKE/issues.json")" = 2 ] &&
            [ "$(comments_of 48)" = 1 ] && [ "$(state_of 44)" = CLOSED ] && [ "$(state_of 48)" = CLOSED ] &&
            [ "$(body_of 46 | grep Зависит)" = "Зависит от #50, #51" ]'
done

echo "# divide over comments that are no decision: an empty one, blanks only, one without a body, a single line"
# ODD_COMMENTS: the four, as the owner's comments a jq program gets; GitHub's REST schema allows a comment without a body.
ODD_COMMENTS='[{author: {login: "owner"}, body: "", createdAt: "2026-01-01T00:00:00Z"},
    {author: {login: "owner"}, body: " \r\n\t\r\n", createdAt: "2026-01-01T00:00:00Z"},
    {author: {login: "owner"}, createdAt: "2026-01-01T00:00:00Z"},
    {author: {login: "owner"}, body: "Одна строка.", createdAt: "2026-01-01T00:00:00Z"}]'
decisions_in() { jq -r --argjson n "$1" '.[] | select(.number == $n) | [.comments[] | (.body // "") | select(startswith("🤖 Решение по #44: деление"))] | length' "$FAKE/issues.json"; }
world
bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
set_field 41 ".comments += $ODD_COMMENTS"
set_field 44 ".comments += $ODD_COMMENTS"
run_aq autopilot divide 44
same '0 {"posted":[41,44],"present":[]} 1 1 CLOSED 11' \
    "$CODE $(jq -c .decision <<<"$OUT") $(decisions_in 41) $(decisions_in 44) $(state_of 44) $(count_issues)" \
    "divide over those comments in #41 and #44: exit 0, the decision once in each, #44 closed"
world
bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
printf '^issue comment 44' >"$FAKE/fail"
run_aq autopilot divide 44
first="$CODE"
rm -f "$FAKE/fail"
# The decision reached the log before the driver died; as an earlier kit wrote it — a version of Fable in its last line —
# and after those comments.
set_field 41 ".comments |= (.[:-1] + $ODD_COMMENTS + [.[-1] | .body |= sub(\"Решил Claude Fable \\\\(effort max\\\\)\"; \"Решил Claude Fable 5.1 (effort max)\")])"
check "the log holds the earlier kit's decision after the four comments" \
    eval 'last_comment 41 | grep -qxF "Решил Claude Fable 5.1 (effort max). Журнал решений — задача «MVP» #41." && [ "$(decisions_in 41)" = 1 ]'
run_aq autopilot divide 44
same '1 0 {"posted":[44],"present":[41]} 1 1 CLOSED 11' \
    "$first $CODE $(jq -c .decision <<<"$OUT") $(decisions_in 41) $(decisions_in 44) $(state_of 44) $(count_issues)" \
    "… the resumed divide finds it: not posted into the log twice, the decision in #44, #44 closed, two parts only"
same "Решил Claude Fable (effort max). Журнал решений — задача «MVP» #41." \
    "$(jq -r '.[] | select(.number == 44) | [.comments[] | (.body // "") | select(startswith("🤖 Решение по #44: деление"))][0]' "$FAKE/issues.json" | tail -n 1)" \
    "… #44 gets the decision without a version of Fable"

echo "# a part is never split again; the limit total stops the MVP"
world
set_field 44 '.body |= sub("MVP: #41\n"; "MVP: #41\nЧасть #40\n")'
mkdir -p "$T/cache/autopilot"
bash "$AQ" autopilot parts 43 "$T/answer.json" >/dev/null 2>&1 || true
printf '{"issue": 44, "mvp": 41, "title": "t", "reasoning": "r", "salvage": null, "plan": {"part_of": 44, "tasks": []}}\n' >"$PLAN"
: >"$FAKE/calls"
run_aq autopilot divide 44
check "divide of a part: exit 4, nothing written" eval '[ "$CODE" = 4 ] && [ -z "$(writes)" ] && contains "$ERR" "never split again"'
printf 'Часть разделённой задачи #40 снова не дошла до мержа: ревью не сошлось.\n' >"$T/block.md"
run_aq autopilot block 44 "$T/block.md"
same '0 {"issue":44,"comment":"posted"} agent,agent:blocked' "$CODE $OUT $(labels_of 44)" "block of a part: agent:blocked, agent:split removed"
run_aq autopilot block 44 "$T/block.md"
same '0 {"issue":44,"comment":"present"} 2' "$CODE $OUT $(comments_of 44)" "block again: the comment once (the hand-over and the block)"
world
set_field 41 '.body |= sub("`total`: 9"; "`total`: 6")'
bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
: >"$FAKE/calls"
run_aq autopilot divide 44
check "divide over the limit total (5 tasks + 2 parts > 6): exit 5, nothing created or posted (exit $CODE)" \
    eval '[ "$CODE" = 5 ] && [ -z "$(writes)" ] && contains "$ERR" "its limit total is 6" && [ "$(count_issues)" = 9 ]'
printf '🤖 Автопилот остановлен: деление #44 упёрлось в предел `total`. Поднимите `total` и снимите метку `agent:blocked`.\n' >"$T/stop.md"
run_aq autopilot block 41 "$T/stop.md"
same '0 agent:autopilot,agent:blocked,agent:mvp agent,agent:split' "$CODE $(labels_of 41) $(labels_of 44)" \
    "the driver blocks the MVP issue; the task stays on splitting for later"
run_aq autopilot has-work
same 1 "$CODE" "a blocked MVP issue: no work until the owner removes the label"
set_field 41 '.body |= sub("`total`: 6"; "`total`: 7")'
set_labels 41 agent:mvp,agent:autopilot
run_aq autopilot divide 44
same "0 {\"split-44-1\":50,\"split-44-2\":51}" "$CODE $(jq -c .parts <<<"$OUT")" "total raised by the owner: the same saved plan is divided"
world
bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
set_field 41 '.body |= sub("<!-- /agent-queue:checklist -->\n"; "")'
run_aq autopilot divide 44
check "divide into an MVP issue with a broken checklist: exit 5, nothing created (exit $CODE)" eval '[ "$CODE" = 5 ] && [ "$(count_issues)" = 9 ]'
world
bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
set_labels 41 agent:mvp
: >"$FAKE/calls"
run_aq autopilot divide 44
check "divide without agent:autopilot: exit 4, nothing written" eval '[ "$CODE" = 4 ] && [ -z "$(writes)" ]'
run_aq autopilot block 49 "$T/stop.md"
same 4 "$CODE" "block of an issue that is neither an MVP issue nor its task: exit 4"

echo "# a split taken back before its end mark: the next driver ends the step, never asks Fable again"
# The driver blocked #44 (autopilot block: agent:blocked instead of agent:split) after Fable failed, and died before
# its end mark; no parts plan is saved.
world
add_comment 41 owner '🤖 Сводка автопилота MVP #41 — вчера' "$(ago 2)"
add_comment 41 owner '🤖 Драйвер: начат шаг «деление #44» (orca:term_a).'
set_labels 44 agent,agent:blocked
run_aq autopilot has-work
check "the unfinished step is work (exit $CODE)" eval '[ "$CODE" = 0 ] && contains "$ERR" "unfinished"'
: >"$FAKE/calls"
run_aq autopilot divide 44
check "divide: exit 4, the split taken back — not 3 «no plan» (exit $CODE)" eval '[ "$CODE" = 4 ] && contains "$ERR" "agent:split"'
run_aq autopilot parts 44 "$T/answer.json"
check "parts: exit 4, nothing saved" eval '[ "$CODE" = 4 ] && [ ! -e "$PLAN" ]'
check "… nothing written" [ -z "$(writes)" ]
run_aq autopilot state 41
same 'true false []' "$(jq -c -r '"\(.autopilot) \(.blocked) \(.split)"' <<<"$OUT")" "the state: under the autopilot, not blocked, #44 not on splitting — the step is cancelled"
printf 'Отменено: задача у владельца.\n' >"$T/end.md"
run_aq autopilot step end orca:term_b 41 'деление #44' "$T/end.md"
same '0 true' "$CODE $(jq -r .posted <<<"$OUT")" "the next driver ends the cancelled step"
run_aq autopilot has-work
same 1 "$CODE" "… and the step is no work any more"
rm -f "$COMMON/agent-autopilot-41.lock"
world
set_labels 44 agent
run_aq autopilot divide 44
same 4 "$CODE" "the owner took the task back (agent:split removed): divide exit 4, not 3"
world
set_field 44 '.state = "CLOSED"'
bash "$AQ" autopilot parts 43 "$T/answer.json" >/dev/null 2>&1 || true
run_aq autopilot divide 44
check "a task the owner closed, not the split: divide exit 4 (exit $CODE)" eval '[ "$CODE" = 4 ] && contains "$ERR" "not by a split"'

echo "# the owner blocks a task on splitting after its parts plan was saved: nothing is split"
world
bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
add_comment 41 owner '🤖 Драйвер: начат шаг «деление #44» (orca:term_a).'
set_labels 44 agent,agent:split,agent:blocked
before_45="$(body_of 45)"
: >"$FAKE/calls"
run_aq autopilot divide 44
check "divide of a task with agent:split and agent:blocked: exit 4, nothing written (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ -z "$(writes)" ] && [ "$(count_issues)" = 9 ] && contains "$ERR" "owner decides"'
same "OPEN $before_45" "$(state_of 44) $(body_of 45)" "… #44 open, its dependents unchanged"
set_labels 44 agent,agent:split
run_aq autopilot divide 44
same "0 CLOSED" "$CODE $(state_of 44)" "the owner removes agent:blocked: the same saved plan is divided"

echo "# the autopilot switched off while enqueue-plan waits for its lock: no part is created"
for change in 'set_labels 41 agent:mvp' 'set_labels 41 agent:mvp,agent:autopilot,agent:blocked' 'set_labels 44 agent,agent:split,agent:blocked'; do
    world
    bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
    : >"$FAKE/calls"
    : >"$T/hold"
    flock "$COMMON/agent-enqueue-plan.lock" bash -c 'while [ -e "$0" ]; do sleep 0.1; done' "$T/hold" &
    holder=$!
    for _ in $(seq 100); do flock -n "$COMMON/agent-enqueue-plan.lock" true || break; sleep 0.1; done
    bash "$AQ" autopilot divide 44 >"$T/out" 2>"$T/err" &
    divider=$!
    # The enqueue-plan of divide has started (its own login) and waits for the lock.
    for _ in $(seq 300); do [ "$(grep -c '^api user' "$FAKE/calls")" -lt 2 ] || break; sleep 0.1; done
    sleep 0.5
    eval "$change"
    rm -f "$T/hold"
    wait "$holder"
    code=0
    wait "$divider" || code=$?
    check "«$change» while enqueue-plan waits: divide exit 4, no part created, nothing written (exit $code; $(grep -m1 REFUSED "$T/err" || true))" \
        eval '[ "$code" = 4 ] && [ "$(count_issues)" = 9 ] && [ -z "$(writes)" ] && grep -q "enqueues nothing now" "$T/err"'
done
world
printf '{"part_of": 44, "tasks": [{"key": "split-44-1", "title": "t", "what": "w", "acceptance": ["Тест: a"], "stage": 2}]}\n' >"$T/parts.json"
set_labels 41 agent:mvp
run_aq enqueue-plan --mvp 41 --driver "$T/parts.json"
same "5 9" "$CODE $(count_issues)" "enqueue-plan --driver without agent:autopilot on #41: exit 5, nothing created"
run_aq enqueue-plan --driver "$T/parts.json"
same "1 9" "$CODE $(count_issues)" "--driver without --mvp: exit 1"
run_aq enqueue-plan --mvp 41 "$T/parts.json"
same "0 10" "$CODE $(count_issues)" "without --driver the owner adds the parts as before, the autopilot off"

echo "# the autopilot switched off, #E or #N blocked between two writes of divide: no later write, then each item once"
# Where the owner acts: right after the first part was created (inside enqueue-plan --driver), after the decision
# reached the log of #41, after the first dependent was rewritten, after the comment on the pull request, after the
# closing comment of #44. The hook marks the moment in the log of calls.
declare -A HOOK_AT=(
    [first-part]='[ "$sub" = "issue create" ]'
    [decision]='[ "$sub" = "issue comment" ] && [ "${pos[0]}" = 41 ] && [[ "$body" == "🤖 Решение по #44"* ]]'
    [dependent]='[ "$sub" = "issue edit" ] && [ "${pos[0]}" = 45 ]'
    [pr-comment]='[ "$sub" = "pr comment" ]'
    [closing-comment]='[ "$sub" = "issue comment" ] && [ "${pos[0]}" = 44 ] && [[ "$body" == "🤖 Задача разделена"* ]]'
)
declare -A HOOK_DO=(
    [off]='map(if .number == 41 then .labels = [{name: "agent:mvp"}] else . end)'
    [block-E]='map(if .number == 41 then .labels += [{name: "agent:blocked"}] else . end)'
    [block-N]='map(if .number == 44 then .labels += [{name: "agent:blocked"}] else . end)'
)
hook_after() { # hook_after <at> <change>
    {
        printf 'if %s; then\n' "${HOOK_AT[$1]}"
        printf '    jq %q "$FAKE/issues.json" >"$FAKE/i.tmp"\n' "${HOOK_DO[$2]}"
        printf '    mv "$FAKE/i.tmp" "$FAKE/issues.json"\n    echo "--- hook" >>"$FAKE/calls"\n    rm -f "$FAKE/after"\nfi\n'
    } >"$FAKE/after"
}
writes_after_hook() { sed -n '/^--- hook$/,$p' "$FAKE/calls" | grep -E '^(issue (create|edit|comment|close)|pr (comment|close)|label create)' || true; }
# The split of #44 done, each item once: two parts in the checklist, the decision in #41 and #44, the dependents, the
# pull request commented and closed, #44 closed with one closing comment.
split_once() {
    local n41 n44
    n41="$(jq -r '.[] | select(.number == 41) | [.comments[].body | select(startswith("🤖 Решение по #44"))] | length' "$FAKE/issues.json")"
    n44="$(jq -r '.[] | select(.number == 44) | [.comments[].body | select(startswith("🤖 Решение по #44") or startswith("🤖 Задача разделена"))] | length' "$FAKE/issues.json")"
    [ "$(count_issues)" = 11 ] && [ "$(jq '[.[] | select(.body | test("\nЧасть #44\n"))] | length' "$FAKE/issues.json")" = 2 ] &&
        [ "$(body_of 41 | grep -c 'agent-queue:item key=split-44-')" = 2 ] && [ "$n41" = 1 ] && [ "$n44" = 2 ] &&
        [ "$(body_of 45 | grep 'Зависит')" = '- [ ] **Зависит от:** #50, #51, #43' ] && [ "$(body_of 46 | grep Зависит)" = "Зависит от #50, #51" ] &&
        [ "$(comments_of 48)" = 1 ] && [ "$(state_of 48)" = CLOSED ] && [ "$(state_of 44)" = CLOSED ]
}
for at in first-part decision dependent pr-comment closing-comment; do
    for change in off block-E block-N; do
        world
        bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
        hook_after "$at" "$change"
        : >"$FAKE/calls"
        run_aq autopilot divide 44
        check "«$change» after the $at: divide exit 4, #44 open, no write after it (exit $CODE; $(writes_after_hook | head -n 1))" \
            eval '[ "$CODE" = 4 ] && contains "$ERR" "STOPPED" && grep -qx -- "--- hook" "$FAKE/calls" && [ -z "$(writes_after_hook)" ] && [ "$(state_of 44)" = OPEN ]'
        if [ "$at" = first-part ]; then
            same "10 0" "$(count_issues) $(body_of 41 | grep -c 'key=split-44-' || true)" "… one part created, kept, the checklist not changed"
            check "… stderr names the part created before the stop" contains "$ERR" "#50 «split-44-1»"
        fi
        set_labels 41 agent:mvp,agent:autopilot
        set_labels 44 agent,agent:split
        run_aq autopilot divide 44
        check "… switched on again: divide finishes, each part, comment, edit and close once (exit $CODE)" eval '[ "$CODE" = 0 ] && split_once'
    done
done
world
printf '{"part_of": 44, "tasks": [{"key": "split-44-1", "title": "t1", "what": "w", "acceptance": ["Тест: a"], "stage": 2},
    {"key": "split-44-2", "title": "t2", "what": "w", "acceptance": ["Тест: b"], "stage": 2}]}\n' >"$T/parts.json"
hook_after first-part off
run_aq enqueue-plan --mvp 41 --driver "$T/parts.json"
check "enqueue-plan --driver, the autopilot off after the first part: exit 5, the second not created, the checklist unchanged (exit $CODE)" \
    eval '[ "$CODE" = 5 ] && [ "$(count_issues)" = 10 ] && ! grep -q "^issue edit 41" "$FAKE/calls" && contains "$ERR" "created before the stop and kept — #50 «split-44-1»"'
set_labels 41 agent:mvp,agent:autopilot
run_aq enqueue-plan --mvp 41 --driver "$T/parts.json"
same '0 ["split-44-2"] ["split-44-1"] 11 2' "$CODE $(jq -c .created <<<"$OUT") $(jq -c .existing <<<"$OUT") $(count_issues) $(body_of 41 | grep -c 'key=split-44-')" \
    "… on again: only the missing part created, both in the checklist"

echo "# a failed read of #44 before it is closed is an error, never «closed»"
world
bash "$AQ" autopilot parts 44 "$T/answer.json" >/dev/null 2>&1
cat >"$FAKE/after" <<'EOF'
if [ "$sub" = "issue comment" ] && [ "${pos[0]}" = 44 ] && [[ "$body" == "🤖 Задача разделена"* ]]; then
    printf '^api repos/acme/shop/issues/44$' >"$FAKE/fail"
    rm -f "$FAKE/after"
fi
EOF
run_aq autopilot divide 44
check "gh fails on the last read of #44: exit 1, no answer «closed», #44 open (exit $CODE, $OUT)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ "$(state_of 44)" = OPEN ]'
rm -f "$FAKE/fail"
run_aq autopilot divide 44
same "0 CLOSED 2 true false" "$CODE $(state_of 44) $(jq -r '.[] | select(.number == 44) | [.comments[].body | select(startswith("🤖 Решение по #44") or startswith("🤖 Задача разделена"))] | length' "$FAKE/issues.json") $(jq -r .closed <<<"$OUT") $(jq -r .already_closed <<<"$OUT")" \
    "… the next divide closes it, each comment once"
run_aq autopilot divide 44
same '0 true {"split-44-1":50,"split-44-2":51}' "$CODE $(jq -r .already_closed <<<"$OUT") $(jq -c .parts <<<"$OUT")" "divide of #44 closed by its split: its parts, nothing changed"

echo "# a valid answer longer than one argument takes (128 KiB) is saved and divided"
world
jq -n '{reasoning: "Три независимые части.", tasks: [range(3) as $i | {title: "Часть \($i + 1)", what: ("x" * 45000),
    acceptance: ["Тест: часть \($i + 1) работает"], stage: 2}]}' >"$T/big.json"
check "the answer is longer than 131072 bytes ($(wc -c <"$T/big.json"))" [ "$(wc -c <"$T/big.json")" -gt 131072 ]
run_aq autopilot parts 44 "$T/big.json"
check "parts of a big answer: exit 0, saved (exit $CODE, $(grep -m1 -E 'ERROR|REFUSED|long' <<<"$ERR" || true))" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -r .saved <<<"$OUT")" = true ]'
run_aq autopilot divide 44
check "divide of the big plan: exit 0, three parts, each body within 60000 characters (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq ".parts | length" <<<"$OUT")" = 3 ] && [ "$(count_issues)" = 12 ] && [ "$(body_of 52 | wc -m)" -le 60000 ] && [ "$(body_of 52 | wc -m)" -gt 45000 ]'

echo "# summary: once a day, what was merged, what is in progress, blocked with the question, Fable, the stages, the limits"
world
set_labels 44 agent
set_labels 46 agent,agent:blocked
add_comment 46 owner $'🤖 Нужен владелец: какой статус показывать для отменённого заказа?\nОтветьте и снимите метку `agent:blocked`.'
add_comment 46 owner '🤖 Стоит метка `agent:blocked` — по задаче ничего не делаю (orca:term_c)'
add_comment 41 owner $'🤖 Решение по #43: вопрос\n\n**Вопрос:** …'
add_comment 41 owner $'🤖 Решение по #45: пакет\n\n**Вопрос:** …' "$(ago 30)"
set_field 42 ".closedAt = \"$(ago 3)\""
add_comment 43 owner '🤖 Взял в работу (orca:term_b). Ветка: `agent/issue-43`.'
jq -n --arg at "$(ago 2)" '[{number: 60, state: "closed", merged_at: $at, updated_at: $at, head: {ref: "agent/issue-42"}, base: {ref: "master"}}]' >"$FAKE/pulls.json"
: >"$FAKE/calls"
run_aq autopilot summary 41
check "summary: exit 0, posted (exit $CODE, $ERR)" eval '[ "$CODE" = 0 ] && [ "$(jq -r .posted <<<"$OUT")" = true ]'
SUMMARY="$(last_comment 41)"
for want in "🤖 Сводка автопилота MVP #41 — " "**Влито:** #42 «Вход владельца»." "**В работе:** #43 «Каталог»." \
    "**Заблокировано — нужен владелец:**" "- #46 «Статус заказа»:" "  > 🤖 Нужен владелец: какой статус показывать для отменённого заказа?" \
    "**Решения Fable:** 1 — по #43 (вопрос)." "- Этап 1: осталось 1 из 2 — #43" "- Этап 2: осталось 3 из 3 — #44, #45, #46" \
    "**Пределы:** взято за сутки 1 из 20 (\`per_day\`), в работе 1 из 3 (\`in_progress\`), всего задач 5 из 9 (\`total\`)."; do
    check "the summary says «$want»" contains "$SUMMARY" "$want"
done
check "the summary leaves out the later note about the label and the decision of the day before" \
    eval 'not contains "$SUMMARY" "Стоит метка" && not contains "$SUMMARY" "по #45"'
run_aq autopilot summary 41
same '0 false 1' "$CODE $(jq -r .posted <<<"$OUT") $(grep -c '^issue comment 41' "$FAKE/calls")" "summary again the same day: not posted twice"
check "… it names when the next one is due" eval '[ "$(jq -r .next <<<"$OUT")" != null ]'
set_labels 41 agent:mvp
run_aq autopilot summary 41
same 4 "$CODE" "summary without agent:autopilot: exit 4"
world
printf '^api repos/acme/shop/pulls' >"$FAKE/fail"
run_aq autopilot summary 41
same "1 0" "$CODE $(comments_of 41)" "gh fails reading the merges: exit 1, no summary"
rm -f "$FAKE/fail"
world
# The owner switches the autopilot off while the summary is being read.
cat >"$FAKE/after" <<'EOF'
if [[ "$sub" == "api repos/acme/shop/pulls?"* ]]; then
    jq 'map(if .number == 41 then .labels = [{name: "agent:mvp"}] else . end)' "$FAKE/issues.json" >"$FAKE/i.tmp"
    mv "$FAKE/i.tmp" "$FAKE/issues.json"
    rm -f "$FAKE/after"
fi
EOF
run_aq autopilot summary 41
same "4 0" "$CODE $(comments_of 41)" "the autopilot switched off while the summary was read: exit 4, not posted"
world
set_labels 41 agent:mvp,agent:autopilot,agent:blocked
run_aq autopilot summary 41
same "4 0" "$CODE $(comments_of 41)" "summary while the MVP issue is blocked: exit 4"
run_aq autopilot step start orca:term_a 41 'сводка'
same "4 0" "$CODE $(comments_of 41)" "step start while the MVP issue is blocked: exit 4, nothing posted"
rm -f "$COMMON/agent-autopilot-41.lock"

echo "# the command of the driver's automation"
: >"$FAKE/calls"
run_aq autopilot automation
check "automation: exit 0, no GitHub call" eval '[ "$CODE" = 0 ] && ! grep -q "api user" "$FAKE/calls"'
for want in "orca automations create --name 'shop: автопилот' --trigger '*/30 * * * *' --provider claude" \
    "--workspace path:'$T/shop' --workspace-mode existing --fresh-session --enabled" \
    "--precheck '\"\$HOME/.local/bin/agent-queue\" autopilot has-work'" "references/autopilot-driver.md"; do
    check "automation prints «$want»" contains "$OUT" "$want"
done
check "the reference the prompt names exists" [ -f "$KIT_ROOT/skill/agent-queue/references/autopilot-driver.md" ]

echo "# acceptance: the driver's worktree at origin/<base>, prepared by autopilot.app.setup"
world
APP_CONFIG="$(jq '.autopilot = {app: {setup: "printf ready >prepared.txt", up: "make up", url: "http://127.0.0.1:8080", down: "make down"}}' <<<"$CONFIG")"
printf '%s\n' "$APP_CONFIG" >"$T/shop/.agent-queue/config.json"
git commit -qam "the stand of the acceptance"
git push -q origin master
TREE="$T/cache/autopilot/acceptance-41"
: >"$FAKE/calls"
run_aq autopilot worktree 41
check "worktree: exit 0, the path, at origin/master (exit $CODE, $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -r .path <<<"$OUT")" = "$TREE" ] && [ "$(jq -r .sha <<<"$OUT")" = "$(git rev-parse origin/master)" ]'
check "worktree: detached, prepared by setup, known to git" \
    eval '[ "$(git -C "$TREE" rev-parse --abbrev-ref HEAD)" = HEAD ] && [ "$(cat "$TREE/prepared.txt")" = ready ] && git worktree list --porcelain | grep -qxF "worktree $TREE"'
check "worktree reads no GitHub" [ ! -s "$FAKE/calls" ]
printf 'left\n' >"$TREE/left-over.txt"
run_aq autopilot worktree 41
check "worktree again: a fresh one, what the earlier run left is gone (exit $CODE)" eval '[ "$CODE" = 0 ] && [ ! -e "$TREE/left-over.txt" ] && [ -f "$TREE/prepared.txt" ]'
run_aq autopilot worktree 41 --remove
same "0 true" "$CODE $(jq -r .removed <<<"$OUT")" "worktree --remove: removed"
check "… the directory and the worktree are gone" eval '[ ! -e "$TREE" ] && ! git worktree list --porcelain | grep -qxF "worktree $TREE"'
run_aq autopilot worktree 41 --remove
same "0 false" "$CODE $(jq -r .removed <<<"$OUT")" "worktree --remove again: nothing to remove"
printf '%s\n' "$(jq '.autopilot.app.setup = "echo cannot >&2; exit 7"' <<<"$APP_CONFIG")" >"$T/shop/.agent-queue/config.json"
run_aq autopilot worktree 41
check "setup fails: exit 1, its code named, the worktree kept for a look (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "autopilot.app.setup failed (exit 7)" && [ -d "$TREE" ]'
run_aq autopilot worktree 41 --remove
printf '%s\n' "$APP_CONFIG" >"$T/shop/.agent-queue/config.json"

# sorted_labels <number>: its labels by name (the fake gh sorts them on every edit).
sorted_labels() { jq -r --argjson n "$1" '.[] | select(.number == $n) | [.labels[].name] | sort | join(",")' "$FAKE/issues.json"; }
# idle_driver: the driver released its lease, as it does at the end of its run (has-work skips a fresh lease).
idle_driver() { rm -f "$COMMON/agent-autopilot-41.lock"; }
# acceptance_world: world with every task of #41 closed — «приёмка 5» due — and the criteria in #41.
acceptance_world() {
    world
    for n in 43 44 45 46; do set_field "$n" '.state = "CLOSED"'; done
    set_labels 44 agent
    set_field 41 '.body |= sub("## Только владелец"; "## Критерии приёмки MVP\n\nПокупатель выбирает букет и оформляет заказ.\n\n## Только владелец")'
    : >"$FAKE/calls"
}
cat >"$T/fixes.json" <<'EOF'
{"summary": "Полные тесты прошли. Приёмка Codex: корзина пустеет после обновления страницы, ошибка оплаты не показана.",
 "tasks": [
   {"title": "Корзина после обновления страницы", "what": "Корзина хранится в сессии и переживает обновление страницы.",
    "acceptance": ["Тест: букет в корзине остаётся после обновления страницы"]},
   {"title": "Сообщение об ошибке оплаты", "what": "При отказе оплаты страница заказа показывает причину.",
    "acceptance": ["Тест: отказ оплаты показывает сообщение"], "depends_on": [1], "stage": 2}]}
EOF
printf '{"summary": "Тесты прошли; Codex: фильтр каталога.", "tasks": [{"title": "Фильтр каталога", "what": "Фильтр по цене.", "acceptance": ["Тест: фильтр по цене"]}]}\n' >"$T/fixes-1.json"

echo "# acceptance: where it stands, read only"
acceptance_world
run_aq autopilot acceptance 41
same '{"step":"приёмка 5","tasks":5,"all_closed":true,"open":[],"started":false,"ended":false,"rounds":2,"failed":[],"outcome":null,"round":1,"exhausted":false,"saved":null,"url":"http://127.0.0.1:8080"}' \
    "$(jq -c '{step, tasks, all_closed, open, started, ended, rounds, failed, outcome, round, exhausted, saved, url: .app.url}' <<<"$OUT")" \
    "acceptance: the step of five tasks, nothing done, round 1 of 2, the stand of the config (exit $CODE)"
check "acceptance: request holds the criteria and the list «Только владелец» of #41" \
    eval 'contains "$(jq -r .request <<<"$OUT")" "$(printf "## Критерии приёмки MVP\n\nПокупатель выбирает букет и оформляет заказ.\n\n## Только владелец\n\n- Домен и почта")"'
check "acceptance changes nothing" [ -z "$(writes)" ]

echo "# acceptance fixes: a round of new tasks, each write once"
run_aq autopilot acceptance 41 fixes "$T/fixes.json"
same "4 0 9" "$CODE $(comments_of 41) $(count_issues)" "fixes before the step started: exit 4, nothing written"
run_aq autopilot step start orca:term_a 41 'приёмка 5'
: >"$FAKE/calls"
run_aq autopilot acceptance 41 fixes "$T/fixes.json"
same '0 {"accept-5-1":50,"accept-5-2":51} 1 posted' "$CODE $(jq -c .tasks <<<"$OUT") $(jq -r .round <<<"$OUT") $(jq -r .comment <<<"$OUT")" \
    "fixes: the tasks #50 and #51, round 1, the round comment posted (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
check "the tasks are tasks of the MVP: «MVP: #41», their keys, the last stage; the second waits for the first" \
    eval 'contains "$(body_of 50)" "<!-- agent-queue:mvp-task mvp=41 key=accept-5-1 stage=2 -->" && contains "$(body_of 50)" "MVP: #41" && contains "$(body_of 51)" "Зависит от #50" && [ "$(labels_of 50)" = agent ]'
check "the checklist of #41 lists #50 and #51" eval 'contains "$(body_of 41)" "- [ ] #50 Корзина после обновления страницы <!-- agent-queue:item key=accept-5-1 -->"'
same "🤖 Приёмка MVP не прошла: раунд 1 из 2 (шаг «приёмка 5»). Что не прошло, стало задачами этого MVP: #50 «Корзина после обновления страницы», #51 «Сообщение об ошибке оплаты». Когда они закрыты, драйвер проведёт приёмку снова." \
    "$(last_comment 41 | head -n 1)" "the round comment names the round, the step and the tasks"
check "… with the summary of what failed" contains "$(last_comment 41)" "ошибка оплаты не показана"
check "the tasks are saved in the cache" [ -f "$T/cache/autopilot/acceptance-41-5.json" ]
before="$(comments_of 41)"
run_aq autopilot acceptance 41 fixes "$T/fixes-1.json"
same "0 present 51 $before" "$CODE $(jq -r .comment <<<"$OUT") $(jq -r 'map(.number) | max' "$FAKE/issues.json") $(comments_of 41)" \
    "fixes again with another answer (a resumed driver): the saved tasks, no new issue, no second comment"
run_aq autopilot acceptance 41
same 'приёмка 7 приёмка 5 fixes 1 ["accept-5-1","accept-5-2"]' "$(jq -r '"\(.step) \(.running) \(.outcome) \(.round) \(.saved.keys | tojson)"' <<<"$OUT")" \
    "acceptance: seven tasks now, the running step is still «приёмка 5», its outcome fixes"
run_aq autopilot acceptance 41 ready -  <<<"Готово."
same "4 $before" "$CODE $(comments_of 41)" "ready after fixes of the same step: exit 4, nothing posted"
run_aq autopilot step end orca:term_a 41 'приёмка 5' - <<<"Раунд 1: #50, #51."
idle_driver
run_aq autopilot state 41
same 'false ["summary"]' "$(jq -c '.acceptance.due, .work' <<<"$OUT" | paste -sd ' ')" "the fixes are open: no acceptance due, only the daily summary"

echo "# a second round once the fixes are closed; the third failure stops"
for n in 50 51; do set_field "$n" '.state = "CLOSED"'; done
idle_driver
run_aq autopilot has-work
check "the fixes closed: the acceptance of seven tasks is due (exit $CODE)" eval '[ "$CODE" = 0 ] && contains "$ERR" acceptance'
run_aq autopilot acceptance 41
same 'приёмка 7 2 1 false' "$(jq -r '"\(.step) \(.round) \(.failed | length) \(.exhausted)"' <<<"$OUT")" "acceptance of seven tasks: round 2, one failed round"
run_aq autopilot step start orca:term_a 41 'приёмка 7'
run_aq autopilot acceptance 41 fixes "$T/fixes-1.json"
same '0 {"accept-7-1":52} 2' "$CODE $(jq -c .tasks <<<"$OUT") $(jq -r .round <<<"$OUT")" "round 2: one task (exit $CODE)"
run_aq autopilot step end orca:term_a 41 'приёмка 7' - <<<"Раунд 2."
set_field 52 '.state = "CLOSED"'
run_aq autopilot step start orca:term_a 41 'приёмка 8'
run_aq autopilot acceptance 41
same 'true 3' "$(jq -r '"\(.exhausted) \(.round)"' <<<"$OUT")" "the eighth task closed: both rounds used, a failure now stops"
before="$(count_issues)"
run_aq autopilot acceptance 41 fixes "$T/fixes-1.json"
same "4 $before" "$CODE $(count_issues)" "fixes after the two rounds: exit 4, no task"
run_aq autopilot acceptance 41 stop - <<<"Остаётся: фильтр каталога не работает на телефоне."
same '0 posted true' "$CODE $(jq -r .comment <<<"$OUT") $(jq -r .blocked <<<"$OUT")" "stop: the comment, #41 blocked (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
check "the stop comment: the rounds, the step, the remainder, what the owner may do" \
    eval 'contains "$(last_comment 41)" "🤖 Приёмка MVP не прошла за 2 раунда (шаг «приёмка 8»)" && contains "$(last_comment 41)" "фильтр каталога" && contains "$(last_comment 41)" "agent-queue autopilot resume 41"'
check "#41 has agent:blocked and keeps agent:autopilot" eval '[ "$(sorted_labels 41)" = "agent:autopilot,agent:blocked,agent:mvp" ]'
before="$(comments_of 41)"
run_aq autopilot step end orca:term_a 41 'приёмка 8' - <<<"Остановлено: 2 раунда."
idle_driver
run_aq autopilot has-work
same 1 "$CODE" "#41 blocked after the stop: no work"
run_aq autopilot resume 41
same "4 agent:autopilot,agent:blocked,agent:mvp" "$CODE $(sorted_labels 41)" "resume with no new task since the stop: exit 4, still blocked"

echo "# the owner's remarks: tasks of the same MVP, resume, a new cycle of rounds, ready, accept"
printf '{"tasks": [{"key": "owner-filter", "title": "Фильтр каталога на телефоне", "what": "Фильтр помещается в экран 390.", "acceptance": ["Тест: фильтр на 390"], "stage": 2}]}\n' >"$T/remarks.json"
run_aq enqueue-plan --mvp 41 "$T/remarks.json"
same "0 53" "$CODE $(jq -r '.tasks["owner-filter"]' <<<"$OUT")" "the session enqueues the remarks: #53"
run_aq autopilot resume 41
same '0 true agent:autopilot,agent:mvp' "$CODE $(jq -r .unblocked <<<"$OUT") $(sorted_labels 41)" "resume: agent:blocked removed"
run_aq autopilot resume 41
same '0 false' "$CODE $(jq -r .unblocked <<<"$OUT")" "resume again: not blocked, nothing changed"
set_field 53 '.state = "CLOSED"'
run_aq autopilot acceptance 41
same 'приёмка 9 1 0 false' "$(jq -r '"\(.step) \(.round) \(.failed | length) \(.exhausted)"' <<<"$OUT")" "after the stop a new cycle: round 1 again"
run_aq autopilot accept 41
same "4 agent:autopilot,agent:mvp" "$CODE $(sorted_labels 41)" "accept before the Codex acceptance passed: exit 4, nothing changed"
run_aq autopilot acceptance 41 ready - <<<"Тесты и приёмка Codex прошли."
same 4 "$CODE" "ready before the step started: exit 4"
run_aq autopilot step start orca:term_a 41 'приёмка 9'
: >"$FAKE/calls"
run_aq autopilot acceptance 41 ready - <<<"Полные тесты прошли; Codex прошёл все критерии на 1440 и 390."
same '0 posted true agent:autopilot,agent:blocked,agent:mvp' "$CODE $(jq -r .comment <<<"$OUT") $(jq -r .blocked <<<"$OUT") $(sorted_labels 41)" \
    "ready: the comment, #41 blocked for the owner (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
READY="$(last_comment 41)"
for want in "🤖 MVP готов к вашей приёмке (шаг «приёмка 9»)" "Codex прошёл все критерии" "адрес http://127.0.0.1:8080" \
    $'```bash\nprintf ready >prepared.txt\n\nmake up\n```' $'```bash\nmake down\n```' "agent-queue autopilot accept 41" "«принимаю»" \
    "agent-queue enqueue-plan --mvp 41" "agent-queue autopilot resume 41"; do
    check "the ready comment says «${want//$'\n'/ }»" contains "$READY" "$want"
done
before="$(comments_of 41)"
run_aq autopilot acceptance 41 ready - <<<"Другой текст."
same "4 $before" "$CODE $(comments_of 41)" "ready again on a blocked #41: exit 4, no second comment"
run_aq autopilot step end orca:term_a 41 'приёмка 9' - <<<"MVP готов, ждёт владельца."
idle_driver
run_aq autopilot has-work
same 1 "$CODE" "a ready MVP waits for the owner: no work"
printf '^issue close 41' >"$FAKE/fail"
: >"$FAKE/calls"
run_aq autopilot accept 41
same "1 OPEN agent:mvp" "$CODE $(state_of 41) $(sorted_labels 41)" "accept, gh fails closing #41: exit 1, the labels are gone already"
rm -f "$FAKE/fail"
run_aq autopilot accept 41
same '0 CLOSED agent:mvp false' "$CODE $(state_of 41) $(sorted_labels 41) $(jq -r .already <<<"$OUT")" "accept again: #41 closed (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
same 1 "$(jq -r --argjson n 41 '[.[] | select(.number == $n) | .comments[] | select(.body | startswith("🤖 MVP принят владельцем"))] | length' "$FAKE/issues.json")" \
    "the accept comment is posted once"
same "🤖 MVP принят владельцем (\`agent-queue autopilot accept\`, шаг «приёмка 9»): метка \`agent:autopilot\` снята, задача «MVP» закрыта. Дальше проект живёт обычной очередью." \
    "$(last_comment 41)" "the accept comment"
check "agent:autopilot went before #41 was closed (the watchdog stays silent)" \
    eval '[ "$(grep -nE "^issue edit 41 .*--remove-label agent:autopilot" "$FAKE/calls" | head -n 1 | cut -d: -f1)" -lt "$(grep -n "^issue close 41" "$FAKE/calls" | tail -n 1 | cut -d: -f1)" ]'
: >"$FAKE/calls"
run_aq autopilot accept 41
same '0 true' "$CODE $(jq -r .already <<<"$OUT")" "accept after success: exit 0, already"
check "… and nothing written" [ -z "$(writes)" ]

echo "# acceptance: refusals and stops"
acceptance_world
run_aq autopilot step start orca:term_a 41 'приёмка 5'
for bad in 'not json' '{"summary": "x", "tasks": []}' '{"summary": "x", "tasks": [{"key": "a", "title": "t", "what": "w", "acceptance": ["a"]}]}' \
    '{"summary": "x", "tasks": [{"title": "t", "what": "Зависит от #42", "acceptance": ["a"]}]}' \
    '{"summary": "x", "tasks": [{"title": "t", "what": "w", "acceptance": ["a"], "depends_on": ["auth"]}]}'; do
    printf '%s\n' "$bad" >"$T/bad.json"
    run_aq autopilot acceptance 41 fixes "$T/bad.json"
    same "5 9 false" "$CODE $(count_issues) $([ -f "$T/cache/autopilot/acceptance-41-5.json" ] && echo true || echo false)" \
        "a malformed answer (${bad:0:40}…): exit 5, nothing saved or created"
done
jq '.tasks = [range(5) as $i | {title: "Исправление \($i)", what: "w", acceptance: ["Тест: \($i)"]}]' "$T/fixes.json" >"$T/many.json"
run_aq autopilot acceptance 41 fixes "$T/many.json"
same "5 9" "$CODE $(count_issues)" "five tasks over the limit total 9: exit 5, nothing created"
check "… the limit named" contains "$ERR" "total"
acceptance_world
run_aq autopilot step start orca:term_a 41 'приёмка 5'
printf '^issue comment 41' >"$FAKE/fail"
run_aq autopilot acceptance 41 fixes "$T/fixes.json"
same "1 11" "$CODE $(count_issues)" "gh fails posting the round comment: exit 1, the tasks are created"
rm -f "$FAKE/fail"
run_aq autopilot acceptance 41 fixes "$T/fixes.json"
same "0 11 posted" "$CODE $(count_issues) $(jq -r .comment <<<"$OUT")" "fixes again: no task twice, the comment posted"
acceptance_world
run_aq autopilot step start orca:term_a 41 'приёмка 5'
cat >"$FAKE/after" <<'EOF'
if [ "$sub" = "issue comment" ] && [ "${pos[0]}" = 41 ]; then
    jq 'map(if .number == 41 then .labels = [{name: "agent:mvp"}] else . end)' "$FAKE/issues.json" >"$FAKE/i.tmp"
    mv "$FAKE/i.tmp" "$FAKE/issues.json"
    rm -f "$FAKE/after"
fi
EOF
run_aq autopilot acceptance 41 ready - <<<"Готово."
same "4 agent:mvp" "$CODE $(sorted_labels 41)" "the autopilot switched off after the ready comment: exit 4, #41 not blocked"
check "… STOPPED named" contains "$ERR" "STOPPED"
acceptance_world
add_comment 41 owner '🤖 Драйвер: начат шаг «приёмка 5» (orca:term_a).'
set_field 46 '.state = "OPEN"'
run_aq autopilot acceptance 41 ready - <<<"Готово."
same "4 0" "$CODE $(jq -r '[.[] | select(.number == 41) | .comments[] | select(.body | startswith("🤖 MVP готов"))] | length' "$FAKE/issues.json")" \
    "ready while a task of the MVP is open: exit 4, nothing posted"
set_field 46 '.state = "CLOSED"'
set_labels 41 agent:mvp,agent:autopilot,agent:blocked
run_aq autopilot acceptance 41 fixes "$T/fixes.json"
same "4 9" "$CODE $(count_issues)" "fixes on a blocked #41: exit 4, nothing created"
set_labels 41 agent:mvp,agent:autopilot
run_aq autopilot acceptance 41 stop - <<<"Остаётся."
same 4 "$CODE" "stop before the two rounds are used: exit 4"
printf '%s\n' "$CONFIG" >"$T/shop/.agent-queue/config.json"
run_aq autopilot acceptance 41 ready - <<<"Готово."
same 4 "$CODE" "ready without autopilot.app in the config: exit 4 (no stand for the owner)"
run_aq autopilot acceptance 41
same null "$(jq -c .app <<<"$OUT")" "acceptance without autopilot.app: app null"
printf '%s\n' "$APP_CONFIG" >"$T/shop/.agent-queue/config.json"
printf '^api repos/acme/shop/issues/41/comments' >"$FAKE/fail"
run_aq autopilot acceptance 41
same 1 "$CODE" "gh fails reading the comments: exit 1, never «nothing done»"
run_aq autopilot accept 41
same 1 "$CODE" "… accept: exit 1"
rm -f "$FAKE/fail"
run_aq autopilot accept 47
same 4 "$CODE" "accept of an issue that is no MVP issue: exit 4"
git checkout -q -- .agent-queue/config.json
rm -f "$COMMON/agent-autopilot-41.lock"

# outcome_count <prefix>: the comments of #41 that start with <prefix>.
outcome_count() { jq -r --arg p "$1" '[.[] | select(.number == 41) | .comments[] | select(.body | startswith($p))] | length' "$FAKE/issues.json"; }

echo "# a driver that crashed between the outcome comment and agent:blocked: the resumed one sets the label, posts nothing"
acceptance_world
run_aq autopilot step start orca:term_a 41 'приёмка 5'
printf '^issue edit 41 .*--add-label agent:blocked' >"$FAKE/fail"
run_aq autopilot acceptance 41 ready - <<<"Готово."
same "1 1 agent:autopilot,agent:mvp" "$CODE $(outcome_count '🤖 MVP готов к вашей приёмке') $(sorted_labels 41)" \
    "gh fails setting agent:blocked after the ready comment: exit 1, the comment there, #41 not blocked"
rm -f "$FAKE/fail"
run_aq autopilot acceptance 41
same "ready приёмка 5 приёмка 5" "$(jq -r '"\(.outcome) \(.running) \(.step)"' <<<"$OUT")" \
    "the resumed driver reads the outcome ready of the running step, and no task added since"
run_aq autopilot acceptance 41 ready - </dev/null
same '0 present true 1 agent:autopilot,agent:blocked,agent:mvp' \
    "$CODE $(jq -r .comment <<<"$OUT") $(jq -r .blocked <<<"$OUT") $(outcome_count '🤖 MVP готов к вашей приёмке') $(sorted_labels 41)" \
    "ready again without a text: exit 0, the comment not posted again, #41 blocked (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
run_aq autopilot step end orca:term_a 41 'приёмка 5' - <<<"MVP готов, ждёт владельца."
same "0 true" "$CODE $(jq -r .posted <<<"$OUT")" "… and the step ends"
idle_driver
run_aq autopilot has-work
same 1 "$CODE" "… the ready MVP waits for the owner: no work"

acceptance_world
add_comment 41 owner '🤖 Приёмка MVP не прошла: раунд 1 из 2 (шаг «приёмка 3»). Что не прошло, стало задачами этого MVP: #43 «Каталог».'
add_comment 41 owner '🤖 Приёмка MVP не прошла: раунд 2 из 2 (шаг «приёмка 4»). Что не прошло, стало задачами этого MVP: #46 «Статус заказа».'
run_aq autopilot step start orca:term_a 41 'приёмка 5'
printf '^issue edit 41 .*--add-label agent:blocked' >"$FAKE/fail"
run_aq autopilot acceptance 41 stop - <<<"Остаётся: статус заказа не меняется."
same "1 1 agent:autopilot,agent:mvp" "$CODE $(outcome_count '🤖 Приёмка MVP не прошла за') $(sorted_labels 41)" \
    "gh fails setting agent:blocked after the stop comment: exit 1, the comment there, #41 not blocked"
rm -f "$FAKE/fail"
run_aq autopilot acceptance 41
same "stopped приёмка 5 приёмка 5" "$(jq -r '"\(.outcome) \(.running) \(.step)"' <<<"$OUT")" "the resumed driver reads the outcome stopped"
run_aq autopilot acceptance 41 stop - </dev/null
same '0 present true 1 agent:autopilot,agent:blocked,agent:mvp' \
    "$CODE $(jq -r .comment <<<"$OUT") $(jq -r .blocked <<<"$OUT") $(outcome_count '🤖 Приёмка MVP не прошла за') $(sorted_labels 41)" \
    "stop again without a text: exit 0, the comment not posted again, #41 blocked (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
run_aq autopilot step end orca:term_a 41 'приёмка 5' - <<<"Остановлено: два раунда приёмки не помогли, решает владелец."
same "0 true" "$CODE $(jq -r .posted <<<"$OUT")" "… and the step ends"

for kind in ready stop; do
    acceptance_world
    if [ "$kind" = stop ]; then
        add_comment 41 owner '🤖 Приёмка MVP не прошла: раунд 1 из 2 (шаг «приёмка 3»). Что не прошло, стало задачами этого MVP: #43 «Каталог».'
        add_comment 41 owner '🤖 Приёмка MVP не прошла: раунд 2 из 2 (шаг «приёмка 4»). Что не прошло, стало задачами этого MVP: #46 «Статус заказа».'
    fi
    run_aq autopilot step start orca:term_a 41 'приёмка 5'
    printf '^issue edit 41 .*--add-label agent:blocked' >"$FAKE/fail"
    run_aq autopilot acceptance 41 "$kind" - <<<"Итог."
    rm -f "$FAKE/fail"
    run_aq enqueue-plan --mvp 41 "$T/remarks.json"
    : >"$FAKE/calls"
    run_aq autopilot acceptance 41 "$kind" - </dev/null
    same "4 agent:autopilot,agent:mvp" "$CODE $(sorted_labels 41)" \
        "$kind to finish after a task was added since its comment (the owner had it): exit 4, agent:blocked not set again"
    check "… nothing written" [ -z "$(writes)" ]
done
idle_driver

echo "# the stand in the ready comment: <main> as \"\$M\", set by the block from any checkout of the project"
acceptance_world
printf '%s\n' "$(jq '.autopilot.app = {setup: "printf ready >prepared.txt", up: "printf up > <main>/stand-up.txt",
    url: "http://127.0.0.1:8080", down: "rm -f <main>/stand-up.txt"}' <<<"$CONFIG")" >"$T/shop/.agent-queue/config.json"
run_aq autopilot step start orca:term_a 41 'приёмка 5'
run_aq autopilot acceptance 41 ready - <<<"Готово."
READY="$(last_comment 41)"
same 0 "$CODE" "ready with <main> in the commands of the stand (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
check "the ready comment has no <main> and no local path" eval '! contains "$READY" "<main>" && ! contains "$READY" "$T/"'
check "… <main> is \"\$M\"" eval 'contains "$READY" "printf up > \"\$M\"/stand-up.txt" && contains "$READY" "rm -f \"\$M\"/stand-up.txt"'
# stand_block <k>: the k-th bash block of the ready comment.
stand_block() { awk -v k="$1" '/^```bash$/ {n++; on = (n == k); next} /^```$/ {if (on) exit; next} on' <<<"$READY"; }
git worktree add -q --detach "$T/other" HEAD
(cd "$T/other" && bash -c "$(stand_block 1)") || true
check "the published block, run in another checkout of the clone, starts the stand in the main checkout" \
    eval '[ "$(cat "$T/shop/stand-up.txt" 2>/dev/null)" = up ]'
(cd "$T/other" && bash -c "$(stand_block 2)") || true
check "… and the block «Остановить» stops it" [ ! -e "$T/shop/stand-up.txt" ]
git worktree remove --force "$T/other"
git checkout -q -- .agent-queue/config.json
idle_driver

# ready_world: acceptance_world, and the acceptance of its five tasks passed: «🤖 MVP готов к вашей приёмке», #41 blocked.
ready_world() {
    acceptance_world
    run_aq autopilot step start orca:term_a 41 'приёмка 5'
    run_aq autopilot acceptance 41 ready - <<<"Готово."
    [ "$CODE" = 0 ] || bad "ready_world: acceptance ready failed (exit $CODE: $ERR)"
    run_aq autopilot step end orca:term_a 41 'приёмка 5' - <<<"MVP готов, ждёт владельца."
    idle_driver
    : >"$FAKE/calls"
}
# The task the owner's remarks become in another clone (enqueue-plan there takes another lock): an open task of #41
# with the next number, in the checklist of #41. Sourced by the fake gh, which knows now().
cat >"$T/remote-task" <<'EOF'
n="$(jq '[.[].number] | max + 1' "$FAKE/issues.json")"
jq --argjson n "$n" --arg at "$(now)" --arg b "$(printf '<!-- agent-queue:mvp-task mvp=41 key=owner-late stage=2 -->\nMVP: #41\n\n## Что сделать\n\nЗамечание владельца.\n')" '
    map(if .number == 41 then .body |= sub("<!-- /agent-queue:checklist -->"; "- [ ] #\($n) Замечание <!-- agent-queue:item key=owner-late -->\n<!-- /agent-queue:checklist -->") else . end)
    + [{number: $n, title: "Замечание", body: $b, state: "OPEN", labels: [{name: "agent"}], author: {login: "owner"}, comments: [], createdAt: $at}]' \
    "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
EOF

echo "# accept: jq fails choosing the labels to remove — an error before any write"
ready_world
mkdir -p "$T/jqfail"
printf '#!/usr/bin/env bash\n# jq that fails on a program holding $JQ_FAIL_ON and works otherwise.\ncase "$*" in *"$JQ_FAIL_ON"*) echo "jq: broken" >&2; exit 5 ;; esac\nexec %s "$@"\n' \
    "$(command -v jq)" >"$T/jqfail/jq"
chmod +x "$T/jqfail/jq"
# shellcheck disable=SC2016 # the program text, not an expansion
JQ_FAIL_ON='select(. == $autopilot or . == $blocked)' PATH="$T/jqfail:$PATH" run_aq autopilot accept 41
same "1 OPEN 0 agent:autopilot,agent:blocked,agent:mvp" "$CODE $(state_of 41) $(outcome_count '🤖 MVP принят') $(sorted_labels 41)" \
    "accept, jq fails reading the labels: exit 1, #41 open with its labels, no accept comment"
check "… nothing written, nothing on stdout" eval '[ -z "$(writes)" ] && [ -z "$OUT" ]'

echo "# accept: the owner's remarks enqueued elsewhere between its writes — #E is not closed"
ready_world
cat >"$FAKE/after" <<EOF
if [ "\$sub" = "issue edit" ] && [ "\${pos[0]}" = 41 ] && [ "\${#remove_labels[@]}" -gt 0 ]; then
    rm -f "\$FAKE/after"
    . "$T/remote-task"
fi
EOF
run_aq autopilot accept 41
same "4 OPEN 0 agent:mvp" "$CODE $(state_of 41) $(outcome_count '🤖 MVP принят') $(sorted_labels 41)" \
    "a task added right after accept removed the labels: exit 4, no accept comment, #41 open"
check "… STOPPED before the comment, the added tasks and what stays named" \
    eval 'contains "$ERR" "STOPPED before the accept comment" && contains "$ERR" "tasks were added" && contains "$ERR" "removed agent:autopilot and agent:blocked"'
ready_world
cat >"$FAKE/after" <<'EOF'
if [ "$sub" = "issue comment" ] && [ "${pos[0]}" = 41 ]; then
    rm -f "$FAKE/after"
    jq 'map(if .number == 46 then .state = "OPEN" else . end)' "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
fi
EOF
run_aq autopilot accept 41
same "4 OPEN 1" "$CODE $(state_of 41) $(outcome_count '🤖 MVP принят')" "a task of #41 reopened right after the accept comment: exit 4, #41 not closed"
check "… STOPPED before the close, the open task named" eval 'contains "$ERR" "STOPPED before the close of #41" && contains "$ERR" "#46"'
check "… no close" not grep -q '^issue close 41' "$FAKE/calls"
ready_world
cat >"$FAKE/after" <<EOF
if [ "\$sub" = "issue comment" ] && [ "\${pos[0]}" = 41 ]; then
    rm -f "\$FAKE/after"
    . "$T/remote-task"
fi
EOF
run_aq autopilot accept 41
same "4 OPEN" "$CODE $(state_of 41)" "a task added right after the accept comment: exit 4, #41 not closed"
run_aq autopilot accept 41
same "4 OPEN" "$CODE $(state_of 41)" "accept again with the new task open: refused, #41 stays open"

echo "# accept waits for an enqueue-plan of this clone (its lock), then reads its tasks"
ready_world
rm -f "$T/held" "$T/released" "$T/edit-order"
(
    flock 9
    touch "$T/held"
    sleep 1
    touch "$T/released"
) 9>"$COMMON/agent-enqueue-plan.lock" &
holder=$!
for _ in $(seq 50); do
    [ ! -e "$T/held" ] || break
    sleep 0.1
done
cat >"$FAKE/before" <<EOF
if [ "\$1 \$2" = "issue edit" ]; then
    if [ -e "$T/released" ]; then echo after >>"$T/edit-order"; else echo before >>"$T/edit-order"; fi
fi
EOF
run_aq autopilot accept 41
wait "$holder"
same "0 CLOSED after" "$CODE $(state_of 41) $(paste -sd ' ' "$T/edit-order")" \
    "accept while an enqueue-plan holds its lock: it waits, then accepts (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
rm -f "$COMMON/agent-autopilot-41.lock"

finish
