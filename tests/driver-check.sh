#!/usr/bin/env bash
# Check of the driver of the autopilot of an MVP (docs/autopilot.md, «Драйвер»; lib/autopilot.sh) against a fake gh
# that keeps the issues, pull requests, comments and labels of the repository in files: the lease of the MVP issue (a
# second driver stops at once, the same owner renews it, a lease not renewed for its time is broken, release; no
# GitHub call); `autopilot has-work` (1 and one read of GitHub without an MVP issue under the autopilot; 0 for an
# unfinished step, a due summary or the acceptance due; 1 for a blocked MVP issue, one without agent:autopilot, one
# whose lease a running driver holds, and once the acceptance step ended; 2 when gh fails, never «no work»); `autopilot
# state`; the step marks (posted once, an end without a start and a start without the autopilot refused, a driver that
# lost the lease posts nothing; the steps are «сводка» and «приёмка <n>», any other one exit 1); `autopilot block`
# hands the MVP issue or a task of it to the owner (agent:in-progress removed, the comment once);
# `enqueue-plan --mvp --driver` (the tasks of a round of the acceptance) — the autopilot switched off or #E blocked
# while it waits for its lock: exit 5, nothing created; between two of its writes (after a task, before the
# checklist): no later write, what was created stays and is named, and once switched on again each task once;
# without agent:autopilot exit 5, without --mvp exit 1, without --driver the tasks go in as before; the daily summary
# (merged, in progress, blocked with the question, Fable's decisions, what is left per stage, the limits), posted once a
# day, not after the autopilot was switched off meanwhile; the command of the driver's
# automation; the acceptance — the driver's worktree at a freshly fetched origin/<base> prepared by
# autopilot.app.setup (a fresh one each time, a failing setup named, --remove; no GitHub call), `autopilot acceptance`
# (the running step, its outcome, the rounds of the cycle, the stand and the criteria for review-app), a round of fixes
# (the answer checked and saved once, the tasks of the same MVP with keys accept-<n>-<k> in the checklist, the round
# comment once; a resumed driver creates and posts nothing twice, also after a failed comment), a second round, the
# stop after two (blocked, resume refused until a task is added), the owner's remarks enqueued with --mvp and resume, a
# new cycle of rounds, ready (the stand and what the owner may do, blocked, posted once) and accept (refused before the
# ready of the current tasks; agent:autopilot removed before #E is closed, the comment once, a repeat after a failed
# close finishes, after success changes nothing); refusals — malformed answers, the limit total, a blocked #E, a task
# open, no autopilot.app, the autopilot switched off between the ready comment and the label, gh failing; a driver that
# crashed between the ready or stop comment and agent:blocked — the resumed one runs the same command without a text:
# one comment, #E blocked, the step ended; not once a task was added since; the stand of the ready comment with <main>
# in its commands — "$M", set by the block itself, which run as published from another checkout of the clone starts and
# stops the stand in the main checkout, no local path posted; accept — jq failing on the labels to remove is an error
# before any write; a task added in another clone or reopened between its writes stops it (exit 4) before the comment
# or the close, #E stays open; it waits for an enqueue-plan of this clone that holds the lock.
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
# The Orca CLI of the checks is the fake below, never the Orca of the terminal the checks run in.
export ORCA_CLI_COMMAND="$T/bin/orca-fake"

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
            '[.[] | select(.pr and (.head // "") == $head and ($state == "all" or (.state | ascii_downcase) == $state)) | {number, state}]' \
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
- `total`: 9 — всего задач MVP, с исправлениями после приёмки
<!-- /agent-queue:limits -->'
task_body() { # task_body <key> <stage> [<extra lines>]
    printf '<!-- agent-queue:mvp-task mvp=41 key=%s stage=%s -->\nMVP: #41\n%s\n## Что сделать\n\nЗадача %s.\n\nЭтап %s плана MVP #41, ключ `%s`.\n' \
        "$1" "$2" "${3:-}" "$1" "$2" "$1"
}

# world: the repository of the checks, every issue the owner's unless named otherwise.
#   #41 the MVP issue (agent:mvp, agent:autopilot), created two days ago, no comment
#   #42 auth, closed     #43 catalog, in progress     #44 orders, queued, depends on #42
#   #45 payment — depends on #44 and #43 (a list item)  #46 status — depends on #44, its link form
#   #47 a queue issue outside the MVP that depends on #44 too
#   #48 the draft pull request of #44 (branch agent/issue-44)     #49 a stranger's issue that depends on #44
world() {
    rm -f "$FAKE"/*
    rm -rf "$T/cache"
    printf '%s\n' agent agent:in-progress agent:blocked agent:mvp agent:autopilot >"$FAKE/labels"
    jq -n --arg mvp "$MVP_BODY" --arg t42 "$(task_body auth 1)" --arg t43 "$(task_body catalog 1)" \
        --arg t44 "$(task_body orders 2 'Зависит от #42')" --arg t45 "$(task_body payment 2 '- [ ] **Зависит от:** #44, #43')" \
        --arg t46 "$(task_body status 2 'Зависит от https://github.com/acme/shop/issues/44')" \
        --arg created "$(ago 48)" '
        def issue($n; $title; $body; $labels): {number: $n, title: $title, body: $body, state: "OPEN",
            labels: ($labels | map({name: .})), author: {login: "owner"}, comments: [], createdAt: $created};
        [issue(41; "MVP: Магазин"; $mvp; ["agent:mvp", "agent:autopilot"]),
         (issue(42; "Вход владельца"; $t42; ["agent"]) | .state = "CLOSED"),
         issue(43; "Каталог"; $t43; ["agent", "agent:in-progress"]),
         issue(44; "Список заказов"; $t44; ["agent"]),
         issue(45; "Оплата заказа"; $t45; ["agent"]),
         issue(46; "Статус заказа"; $t46; ["agent"]),
         issue(47; "Обычная задача"; "Зависит от #44\n\nТекст."; ["agent"]),
         (issue(48; "Список заказов (черновик)"; "Closes #44"; []) | .pr = true | .head = "agent/issue-44"),
         (issue(49; "Чужая"; "Зависит от #44"; ["agent"]) | .author.login = "stranger")]' >"$FAKE/issues.json"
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
check "#41 created two days ago without a summary: work, the summary (exit $CODE, $ERR)" eval '[ "$CODE" = 0 ] && contains "$ERR" "summary"'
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
world
run_aq autopilot has-work
same 0 "$CODE" "#41 created two days ago without a summary: the summary is due"
add_comment 41 owner '🤖 Сводка автопилота MVP #41 — вчера' "$(ago 23)"
run_aq autopilot has-work
same 1 "$CODE" "the last summary 23 hours ago: no work"
add_comment 41 owner '🤖 Драйвер: начат шаг «сводка» (orca:term_a).'
run_aq autopilot has-work
check "an unfinished step (a start without an end): work" eval '[ "$CODE" = 0 ] && contains "$ERR" "unfinished"'
add_comment 41 owner '🤖 Драйвер: закончен шаг «сводка» (orca:term_a).'
add_comment 41 stranger '🤖 Драйвер: начат шаг «сводка» (orca:term_x).'
run_aq autopilot has-work
same 1 "$CODE" "the step ended; a stranger's mark does not count: no work"
for n in 43 44 45 46; do set_field "$n" '.state = "CLOSED"'; done
run_aq autopilot has-work
check "every task of the MVP closed: the acceptance is due (exit $CODE, $ERR)" \
    eval '[ "$CODE" = 0 ] && contains "$ERR" "(acceptance)"'
add_comment 41 owner '🤖 Драйвер: начат шаг «приёмка 5» (orca:term_a).'
add_comment 41 owner '🤖 Драйвер: закончен шаг «приёмка 5» (orca:term_a).'
run_aq autopilot has-work
same 1 "$CODE" "the acceptance step of these five tasks ended: no work on every tick"

echo "# state: what the driver needs, read only"
world
add_comment 41 owner '🤖 Драйвер: начат шаг «сводка» (orca:term_a).'
printf 'orca:term_a\n' >"$COMMON/agent-autopilot-41.lock"
touch -d '-10 minutes' "$COMMON/agent-autopilot-41.lock"
: >"$FAKE/calls"
run_aq autopilot state 41
check "state: exit 0 (exit $CODE, $ERR)" [ "$CODE" = 0 ]
same '{"autopilot":true,"blocked":false,"lease":{"owner":"orca:term_a","minutes":10,"fresh":true},"unfinished":[{"step":"сводка","by":"orca:term_a","kind":"summary"}],"due":true,"tasks":{"count":5,"open":4,"not_queued":0,"all_closed":false},"acceptance":{"due":false,"step":"приёмка 5"},"work":["unfinished","summary"]}' \
    "$(jq -c '{autopilot, blocked, lease, unfinished: [.unfinished[] | del(.at)], due: .summary.due, tasks, acceptance, work}' <<<"$OUT")" \
    "state: the lease, the unfinished summary, the summary due, the tasks and the acceptance"
same '["mvp","title","autopilot","reason","blocked","lease","unfinished","summary","tasks","first_scenario","acceptance","work"]' "$(jq -c keys_unsorted <<<"$OUT")" \
    "state: its fields"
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
run_aq autopilot step start orca:term_a 41 'сводка'
same '0 {"mvp":41,"step":"сводка","mark":"start","posted":true}' "$CODE $OUT" "start: posted"
same '🤖 Драйвер: начат шаг «сводка» (orca:term_a).' "$(last_comment 41)" "start: the mark in #41"
check "start took the lease" eval '[ "$(cat "$COMMON/agent-autopilot-41.lock")" = orca:term_a ]'
run_aq autopilot step start orca:term_a 41 'сводка'
same '0 false 1' "$CODE $(jq -r .posted <<<"$OUT") $(comments_of 41)" "start again (a resumed driver): not posted twice"
run_aq autopilot step start orca:term_b 41 'сводка'
same '2 1' "$CODE $(comments_of 41)" "another driver while the lease is fresh: exit 2, nothing posted"
printf 'Сводка написана.\n' >"$T/end.md"
run_aq autopilot step end orca:term_a 41 'сводка' "$T/end.md"
same '0 true' "$CODE $(jq -r .posted <<<"$OUT")" "end: posted"
same $'🤖 Драйвер: закончен шаг «сводка» (orca:term_a).\n\nСводка написана.' "$(last_comment 41)" "end: the mark with its text"
run_aq autopilot step end orca:term_a 41 'сводка' "$T/end.md"
same '0 false 2' "$CODE $(jq -r .posted <<<"$OUT") $(comments_of 41)" "end again: not posted twice"
run_aq autopilot step end orca:term_a 41 'приёмка 5'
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

echo "# block: an MVP issue or a task of an MVP to the owner, agent:in-progress removed, the comment once"
world
printf 'Тесты каталога не проходят третий раз подряд: решает владелец.\n' >"$T/block.md"
: >"$FAKE/calls"
run_aq autopilot block 43 "$T/block.md"
same '0 {"issue":43,"comment":"posted"} agent,agent:blocked' "$CODE $OUT $(labels_of 43)" "block of a task in progress: agent:blocked, agent:in-progress removed"
run_aq autopilot block 43 "$T/block.md"
same '0 {"issue":43,"comment":"present"} 1' "$CODE $OUT $(comments_of 43)" "block again: the comment once"
printf '🤖 Автопилот остановлен: приёмка MVP не прошла, а её задачи не поставлены. Поднимите `total` и снимите метку `agent:blocked`.\n' >"$T/stop.md"
run_aq autopilot block 41 "$T/stop.md"
same '0 agent:autopilot,agent:blocked,agent:mvp' "$CODE $(labels_of 41)" "the driver blocks the MVP issue"
run_aq autopilot has-work
same 1 "$CODE" "a blocked MVP issue: no work until the owner removes the label"
run_aq autopilot block 49 "$T/stop.md"
same 4 "$CODE" "block of an issue that is neither an MVP issue nor its task: exit 4"
check "… the stranger's issue unchanged" eval '[ "$(labels_of 49)" = agent ] && [ "$(comments_of 49)" = 0 ]'

# The tasks of a round of the acceptance, as `autopilot acceptance … fixes` enqueues them (enqueue-plan --mvp --driver).
printf '%s\n' '{"tasks": [{"key": "accept-5-1", "title": "t1", "what": "w", "acceptance": ["Тест: a"], "stage": 2},
    {"key": "accept-5-2", "title": "t2", "what": "w", "acceptance": ["Тест: b"], "stage": 2}]}' >"$T/round.json"

echo "# the autopilot switched off or #E blocked while enqueue-plan --driver waits for its lock: nothing is created"
for change in 'set_labels 41 agent:mvp' 'set_labels 41 agent:mvp,agent:autopilot,agent:blocked'; do
    world
    : >"$FAKE/calls"
    : >"$T/hold"
    flock "$COMMON/agent-enqueue-plan.lock" bash -c 'while [ -e "$0" ]; do sleep 0.1; done' "$T/hold" &
    holder=$!
    for _ in $(seq 100); do flock -n "$COMMON/agent-enqueue-plan.lock" true || break; sleep 0.1; done
    bash "$AQ" enqueue-plan --mvp 41 --driver "$T/round.json" >"$T/out" 2>"$T/err" &
    enqueuer=$!
    # The command has started (its login) and waits for the lock.
    for _ in $(seq 300); do [ "$(grep -c '^api user' "$FAKE/calls")" -lt 1 ] || break; sleep 0.1; done
    sleep 0.5
    eval "$change"
    rm -f "$T/hold"
    wait "$holder"
    code=0
    wait "$enqueuer" || code=$?
    check "«$change» while enqueue-plan --driver waits: exit 5, no task created, nothing written (exit $code; $(grep -m1 REFUSED "$T/err" || true))" \
        eval '[ "$code" = 5 ] && [ "$(count_issues)" = 9 ] && [ -z "$(writes)" ] && grep -q "enqueues nothing now" "$T/err"'
done
world
set_labels 41 agent:mvp
run_aq enqueue-plan --mvp 41 --driver "$T/round.json"
same "5 9" "$CODE $(count_issues)" "enqueue-plan --driver without agent:autopilot on #41: exit 5, nothing created"
run_aq enqueue-plan --driver "$T/round.json"
same "1 9" "$CODE $(count_issues)" "--driver without --mvp: exit 1"
run_aq enqueue-plan --mvp 41 "$T/round.json"
same "0 11" "$CODE $(count_issues)" "without --driver the owner adds the tasks as before, the autopilot off"

echo "# the autopilot switched off or #E blocked between two writes of enqueue-plan --driver: no later write, then each task once"
# hook_after <create> <jq change of #41>: right after the <create>-th issue create the owner changes #41; the hook marks
# the moment in the log of calls.
hook_after() {
    {
        printf 'if [ "$sub" = "issue create" ] && [ "$(grep -c "^issue create" "$FAKE/calls")" = %s ]; then\n' "$1"
        printf '    jq %q "$FAKE/issues.json" >"$FAKE/i.tmp"\n' "$2"
        printf '    mv "$FAKE/i.tmp" "$FAKE/issues.json"\n    echo "--- hook" >>"$FAKE/calls"\n    rm -f "$FAKE/after"\nfi\n'
    } >"$FAKE/after"
}
writes_after_hook() { sed -n '/^--- hook$/,$p' "$FAKE/calls" | grep -E '^(issue (create|edit|comment|close)|pr (comment|close)|label create)' || true; }
OFF='map(if .number == 41 then .labels = [{name: "agent:mvp"}] else . end)'
BLOCK_E='map(if .number == 41 then .labels += [{name: "agent:blocked"}] else . end)'
for case in "1 off" "1 block-E" "2 off"; do
    read -r at change <<<"$case"
    world
    if [ "$change" = off ]; then hook_after "$at" "$OFF"; else hook_after "$at" "$BLOCK_E"; fi
    : >"$FAKE/calls"
    run_aq enqueue-plan --mvp 41 --driver "$T/round.json"
    check "«$change» after task $at of 2: exit 5, no write after it, the checklist of #41 unchanged (exit $CODE; $(writes_after_hook | head -n 1))" \
        eval '[ "$CODE" = 5 ] && grep -qx -- "--- hook" "$FAKE/calls" && [ -z "$(writes_after_hook)" ] && [ "$(body_of 41 | grep -c "key=accept-5-")" = 0 ]'
    same "$((9 + at))" "$(count_issues)" "… the tasks created before the stop are kept"
    check "… stderr names them" contains "$ERR" "created before the stop and kept — #50 «accept-5-1»"
    set_labels 41 agent:mvp,agent:autopilot
    run_aq enqueue-plan --mvp 41 --driver "$T/round.json"
    same '0 11 2' "$CODE $(count_issues) $(body_of 41 | grep -c 'key=accept-5-')" \
        "… switched on again: only what is missing created, both tasks in the checklist, none twice"
done

echo "# summary: once a day, what was merged, what is in progress, blocked with the question, Fable, the stages, the limits"
world
set_labels 46 agent,agent:blocked
add_comment 46 owner $'🤖 Нужен владелец: какой статус показывать для отменённого заказа?\nОтветьте и снимите метку `agent:blocked`.'
add_comment 46 owner '🤖 Стоит метка `agent:blocked` — по задаче ничего не делаю (orca:term_c)'
add_comment 41 owner $'🤖 Решение по #43: вопрос\n\n**Вопрос:** …'
add_comment 41 owner $'🤖 Решение по #45: пакет\n\n**Вопрос:** …' "$(ago 30)"
add_comment 41 owner $'🤖 Решение по #44: вопрос\n\n**Вопрос:** …'
set_field 42 ".closedAt = \"$(ago 3)\""
add_comment 43 owner '🤖 Взял в работу (orca:term_b). Ветка: `agent/issue-43`.'
jq -n --arg at "$(ago 2)" '[{number: 60, state: "closed", merged_at: $at, updated_at: $at, head: {ref: "agent/issue-42"}, base: {ref: "master"}}]' >"$FAKE/pulls.json"
: >"$FAKE/calls"
run_aq autopilot summary 41
check "summary: exit 0, posted (exit $CODE, $ERR)" eval '[ "$CODE" = 0 ] && [ "$(jq -r .posted <<<"$OUT")" = true ]'
SUMMARY="$(last_comment 41)"
for want in "🤖 Сводка автопилота MVP #41 — " "**Влито:** #42 «Вход владельца»." "**В работе:** #43 «Каталог»." \
    "**Заблокировано — нужен владелец:**" "- #46 «Статус заказа»:" "  > 🤖 Нужен владелец: какой статус показывать для отменённого заказа?" \
    "**Решения Fable:** 2 — по #43 (вопрос), по #44 (вопрос)." "- Этап 1: осталось 1 из 2 — #43" "- Этап 2: осталось 3 из 3 — #44, #45, #46" \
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

echo "# the first scenario: its show once the task that ends it is merged, the owner's answer, no second stop"
# The fake Orca CLI of the page of the screenshots: $FAKE/orca-mode — share (the page not shared yet: update refuses,
# share gives the link), update (it gives the link at once), fail (every call an error), hang (no answer).
cat >"$T/bin/orca-fake" <<'EOF'
#!/usr/bin/env bash
printf 'orca %s\n' "$*" >>"$FAKE/orca-calls"
mode="$(cat "$FAKE/orca-mode" 2>/dev/null || echo share)"
case "$mode $1 $2" in
    "share artifacts update")
        echo '{"ok":false,"error":{"code":"artifact_not_shared","message":"'"$3"' has not been shared from the active Orca profile"}}'
        exit 1
        ;;
    "share artifacts share" | "update artifacts update")
        echo '{"ok":true,"result":{"shareUrl":"https://share.orca.dev/a/first41","artifact":{"slug":"first41","expiresAt":"2027-01-03T00:00:00Z"}}}'
        ;;
    "fail "*)
        echo '{"ok":false,"error":{"code":"artifact_sharing_disabled","message":"publishing of '"$HOME"'/x is off"}}'
        exit 1
        ;;
    *) echo "fake orca: unexpected $*" >&2; exit 99 ;;
esac
EOF
chmod +x "$T/bin/orca-fake"
FIRST_SECTION='## Первый сценарий

<!-- agent-queue:first-scenario end=catalog keys=auth,catalog -->
Задачи первого сценария: `auth`, `catalog`.

'
SHOTS="$T/cache/autopilot/first-41/shots"
# first_world: world with the block «Первый сценарий» in #41 (auth #42, catalog #43 — the end), a summary posted an
# hour ago (none due) and the stand of the acceptance in the config.
first_world() {
    world
    jq --arg block "$FIRST_SECTION" 'map(if .number == 41 then .body |= sub("## Пределы автопилота"; $block + "## Пределы автопилота") else . end)' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
    add_comment 41 owner '🤖 Сводка автопилота MVP #41 — сегодня' "$(ago 1)"
    printf '%s\n' "$APP_CONFIG" >"$T/shop/.agent-queue/config.json"
    rm -rf "$T/cache/autopilot/first-41" "$FAKE/orca-calls" "$FAKE/orca-mode"
    idle_driver
    : >"$FAKE/calls"
}
# merged_pr <task>: a merged pull request of agent/issue-<task>.
merged_pr() {
    jq --argjson n "$1" '. + [{number: (([.[].number] | max) + 1), title: "PR", body: "Closes #\($n)", state: "MERGED", labels: [],
        author: {login: "owner"}, comments: [], createdAt: "2026-01-01T00:00:00Z", pr: true, head: "agent/issue-\($n)"}]' \
        "$FAKE/issues.json" >"$FAKE/i.tmp" && mv "$FAKE/i.tmp" "$FAKE/issues.json"
}
# shot <name>: a JPEG of the stand in the shots directory (its first bytes are those of a JPEG).
shot() { mkdir -p "$SHOTS" && printf '\xff\xd8\xff\xe0fake jpeg of %s' "$1" >"$SHOTS/$1"; }
first_world
run_aq autopilot state 41
same '{"end":"catalog","end_number":43,"end_closed":false,"problem":null,"shown":false,"answered":false,"due":false} []' \
    "$(jq -c '.first_scenario, .work' <<<"$OUT" | paste -sd ' ')" "state: the first scenario of #41, its end #43 open, no work (exit $CODE)"
set_field 43 '.state = "CLOSED"'
run_aq autopilot state 41
same 'true true ["first_scenario"]' "$(jq -c '.first_scenario.end_closed, .first_scenario.due, .work' <<<"$OUT" | paste -sd ' ')" \
    "the end #43 closed: the show is the driver's work"
run_aq autopilot has-work
check "has-work: the show is work (exit $CODE, $ERR)" eval '[ "$CODE" = 0 ] && contains "$ERR" first_scenario'
: >"$FAKE/calls"
run_aq autopilot first 41
same '0 false первый сценарий false false' "$CODE $(jq -r '"\(.first_scenario.merged) \(.step) \(.started) \(.ended)"' <<<"$OUT")" \
    "first: #43 closed without a merged pull request — merged false, the step not started"
same "$T/cache/autopilot/acceptance-41 $T/cache/autopilot/first-41 http://127.0.0.1:8080" \
    "$(jq -r '"\(.worktree) \(.dir) \(.app.url)"' <<<"$OUT")" "first: the driver's worktree, the directory of the show, the stand of the config"
check "first changes nothing" [ -z "$(writes)" ]
run_aq autopilot step start orca:term_a 41 'первый сценарий'
same "0 start" "$CODE $(jq -r .mark <<<"$OUT")" "the step «первый сценарий» starts"
run_aq autopilot state 41
same '[{"step":"первый сценарий","kind":"first_scenario"}]' "$(jq -c '[.unfinished[] | {step, kind}]' <<<"$OUT")" "… and is a step of the driver, unfinished"
before="$(comments_of 41)"
run_aq autopilot first 41 shown - --no-shots "нет" <<<"Текст."
check "shown, #43 closed without a merge: exit 4, nothing posted, the owner reopens it ($ERR)" \
    eval '[ "$CODE" = 4 ] && [ "$(comments_of 41)" = "$before" ] && contains "$ERR" "reopens #43"'
merged_pr 43
run_aq autopilot first 41
same 'true true' "$(jq -r '"\(.first_scenario.merged) \(.started)"' <<<"$OUT")" "first: the pull request of #43 merged, the step running"
for args in "" "--no-shots" "--shot" "--shot $SHOTS/a.jpg" "--no-shots x --shot $SHOTS/a.jpg x" "--shot a x --shot b y --shot c z"; do
    # shellcheck disable=SC2086 # the words of the case
    run_aq autopilot first 41 shown - $args <<<"Текст."
    same 1 "$CODE" "shown $args: a usage error, exit 1"
done
same "$before" "$(comments_of 41)" "… nothing posted"
printf '%s\n' "$CONFIG" >"$T/shop/.agent-queue/config.json"
run_aq autopilot first 41 shown - --no-shots "стенд" <<<"Текст."
check "shown without autopilot.app: exit 4, nothing posted" eval '[ "$CODE" = 4 ] && [ "$(comments_of 41)" = "$before" ]'
printf '%s\n' "$APP_CONFIG" >"$T/shop/.agent-queue/config.json"
mkdir -p "$SHOTS"
printf 'not an image' >"$SHOTS/note.jpg"
printf '\xff\xd8\xff\xe0jpeg' >"$T/elsewhere.jpg"
ln -sf "$T/elsewhere.jpg" "$SHOTS/link.jpg"
for bad in "$SHOTS/note.jpg" "$T/elsewhere.jpg" "$SHOTS/link.jpg" "$SHOTS/missing.jpg"; do
    run_aq autopilot first 41 shown - --shot "$bad" "Каталог" <<<"Текст."
    check "shown with ${bad#"$T"/}: exit 1, nothing published or posted ($(tail -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ "$(comments_of 41)" = "$before" ] && [ ! -s "$FAKE/orca-calls" ]'
done
rm -f "$SHOTS/note.jpg" "$SHOTS/link.jpg"
shot catalog.jpg
shot order.jpg
: >"$FAKE/calls"
run_aq autopilot first 41 shown - --shot "$SHOTS/catalog.jpg" "Каталог" --shot "$SHOTS/order.jpg" "Заказ оформлен" <<<"«Покупатель выбирает букет и оформляет заказ» работает целиком."
same '0 {"mvp":41,"step":"первый сценарий","comment":"posted","shots":"https://share.orca.dev/a/first41","reason":null,"blocked":true}' "$CODE $OUT" \
    "shown: the page published, the show posted, #41 blocked (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
SHOW="$(last_comment 41)"
for want in "🤖 Первый сценарий готов — посмотрите (шаг «первый сценарий»): задача #43 влита" "«Покупатель выбирает букет и оформляет заказ» работает целиком." \
    "Остальные задачи MVP ждут вашего ответа" "**Скриншоты:** https://share.orca.dev/a/first41 — страница Orca" "вымышленными данными" \
    "адрес http://127.0.0.1:8080" $'```bash\nprintf ready >prepared.txt\n\nmake up\n```' $'```bash\nmake down\n```' \
    "**Ответ** — в сессии Claude этого проекта в Orca" "agent-queue autopilot resume 41" "agent-queue enqueue-plan --mvp 41" \
    "второй остановки после них нет" "Комментарии здесь драйвер не читает"; do
    check "the show says «${want//$'\n'/ }»" contains "$SHOW" "$want"
done
check "the show names no path of this machine" eval '! contains "$SHOW" "$T"'
same "agent:autopilot,agent:blocked,agent:mvp" "$(sorted_labels 41)" "#41 blocked for the owner"
check "Orca: update of the page first, then share (it was not shared yet)" \
    eval '[ "$(cut -d" " -f2,3 "$FAKE/orca-calls" | paste -sd ,)" = "artifacts update,artifacts share" ]'
# shellcheck disable=SC2034 # read in eval
PAGE="$T/cache/autopilot/first-41/page/index.html"
check "the page: both screenshots inside it as data: URIs, their captions, the invented data said" \
    eval '[ "$(grep -o "data:image/jpeg;base64," "$PAGE" | wc -l)" = 2 ] && grep -q "Скриншот 2: Заказ оформлен" "$PAGE" && grep -q "данные на них вымышленные" "$PAGE"'
before="$(comments_of 41)"
run_aq autopilot first 41 shown - --no-shots "x" <<<"Другой текст."
same "4 $before" "$CODE $(comments_of 41)" "shown again on a blocked #41: exit 4, no second show"
run_aq autopilot step end orca:term_a 41 'первый сценарий' - <<<"Показан первый сценарий."
idle_driver
run_aq autopilot has-work
same 1 "$CODE" "#41 waits for the owner's answer: no work"
run_aq autopilot limits 41
same '{"numbers":[42,43],"end_number":43,"shown":true,"answered":false,"holds":true}' \
    "$(jq -c '.first_scenario | {numbers, end_number, shown, answered, holds}' <<<"$OUT")" "limits: the tasks outside the first scenario are held"
echo "# the owner removed agent:blocked without an answer: the show is set blocked again, nothing posted twice"
set_labels 41 agent:mvp,agent:autopilot
run_aq autopilot state 41
same '["first_scenario"]' "$(jq -c .work <<<"$OUT")" "unblocked without an answer: the show is due again"
run_aq autopilot step start orca:term_a 41 'первый сценарий'
: >"$FAKE/orca-calls"
run_aq autopilot first 41 shown - </dev/null
same '0 present null agent:autopilot,agent:blocked,agent:mvp' "$CODE $(jq -r .comment <<<"$OUT") $(jq -r .shots <<<"$OUT") $(sorted_labels 41)" \
    "shown again without a text: the show is there, #41 blocked again, nothing posted"
same 1 "$(jq -r '[.[] | select(.number == 41) | .comments[] | select(.body | startswith("🤖 Первый сценарий готов"))] | length' "$FAKE/issues.json")" \
    "… one show only"
check "… nothing published" [ ! -s "$FAKE/orca-calls" ]
run_aq autopilot step end orca:term_a 41 'первый сценарий'
idle_driver
echo "# resume: the owner's answer, posted once; the tasks outside the first scenario go; no second stop"
run_aq autopilot resume 41
same '0 {"mvp":41,"unblocked":true,"first_scenario_answer":"posted"} agent:autopilot,agent:mvp' "$CODE $OUT $(sorted_labels 41)" \
    "resume after the show: the answer, agent:blocked removed (exit $CODE${ERR:+, $(tail -n 1 <<<"$ERR")})"
check "the answer comment" contains "$(last_comment 41)" "🤖 Первый сценарий: ответ владельца получен"
run_aq autopilot resume 41
same '0 {"mvp":41,"unblocked":false,"first_scenario_answer":"present"}' "$CODE $OUT" "resume again: nothing posted, nothing changed"
run_aq autopilot state 41
same 'true false []' "$(jq -c '.first_scenario.answered, .first_scenario.due, .work' <<<"$OUT" | paste -sd ' ')" "answered: no show is due again"
run_aq autopilot limits 41
same false "$(jq -c .first_scenario.holds <<<"$OUT")" "answered: nothing is held by the first scenario"
printf '{"tasks": [{"key": "owner-bouquet", "title": "Подпись к букету", "what": "Поле подписи.", "acceptance": ["Тест: подпись"], "stage": 2}]}\n' >"$T/remarks-first.json"
run_aq enqueue-plan --mvp 41 "$T/remarks-first.json"
same 0 "$CODE" "remarks to the first scenario are tasks of the same MVP"
run_aq autopilot state 41
same 'false []' "$(jq -c '.first_scenario.due, .work' <<<"$OUT" | paste -sd ' ')" "… and bring no second show"
echo "# the acceptance waits for the answer to the show"
first_world
for n in 43 44 45 46; do set_field "$n" '.state = "CLOSED"'; done
merged_pr 43
run_aq autopilot state 41
same 'false ["first_scenario"]' "$(jq -c '.acceptance.due, .work' <<<"$OUT" | paste -sd ' ')" "every task closed, no answer yet: the show, not the acceptance"
add_comment 41 owner '🤖 Первый сценарий готов — посмотрите (шаг «первый сценарий»): задача #43 влита.'
add_comment 41 owner '🤖 Первый сценарий: ответ владельца получен (`agent-queue autopilot resume`).'
run_aq autopilot state 41
same 'true ["acceptance"]' "$(jq -c '.acceptance.due, .work' <<<"$OUT" | paste -sd ' ')" "answered: the acceptance is due"
echo "# the page cannot be published: the show comes all the same, with the reason"
first_world
set_field 43 '.state = "CLOSED"'
merged_pr 43
run_aq autopilot step start orca:term_a 41 'первый сценарий'
shot catalog.jpg
printf 'fail' >"$FAKE/orca-mode"
run_aq autopilot first 41 shown - --shot "$SHOTS/catalog.jpg" "Каталог" <<<"Сценарий работает."
same '0 posted null' "$CODE $(jq -r .comment <<<"$OUT") $(jq -r .shots <<<"$OUT")" "Orca refuses the page: the show posted without the link"
printf '%s\n' "$(last_comment 41)" >"$T/last-show"
check "… the reason in the show, Orca's code named, no path of this machine" \
    eval 'contains "$(last_comment 41)" "**Скриншотов нет:** Orca не опубликовала страницу со скриншотами (artifact_sharing_disabled" && ! contains "$(last_comment 41)" "$HOME"'
first_world
set_field 43 '.state = "CLOSED"'
merged_pr 43
run_aq autopilot step start orca:term_a 41 'первый сценарий'
run_aq autopilot first 41 shown - --no-shots "Orca не открыла браузер: нет окна" <<<"Сценарий работает."
same '0 null Orca не открыла браузер: нет окна' "$CODE $(jq -r .shots <<<"$OUT") $(jq -r .reason <<<"$OUT")" "--no-shots: the show with its reason"
check "… «Скриншотов нет» and the reason in the show" contains "$(last_comment 41)" "**Скриншотов нет:** Orca не открыла браузер: нет окна."
echo "# an MVP without the block «Первый сценарий» runs as before"
world
for n in 43 44 45 46; do set_field "$n" '.state = "CLOSED"'; done
add_comment 41 owner '🤖 Сводка автопилота MVP #41 — сегодня' "$(ago 1)"
run_aq autopilot state 41
same 'null ["acceptance"]' "$(jq -c '.first_scenario, .work' <<<"$OUT" | paste -sd ' ')" "no block: no show, the acceptance as before"
run_aq autopilot step start orca:term_a 41 'первый сценарий'
run_aq autopilot first 41 shown - --no-shots "x" <<<"Текст."
same 4 "$CODE" "shown without the block: exit 4"
rm -f "$COMMON/agent-autopilot-41.lock"

finish
