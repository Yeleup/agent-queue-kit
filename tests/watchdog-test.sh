#!/usr/bin/env bash
# Scenario test of the queue watchdog (agent-queue watchdog <main checkout>, satu-plus #318 carried over into the kit):
# every signal comes once, a repeated check with the same state is silent, a recovered condition is cleared and its
# recurrence notifies again. It also checks the exit codes of agent-queue has-work that the watchdog relies on: 0 work,
# 1 none, 2 the queue could not be read; the conditions of an MVP under the autopilot — autopilot-stalled-<E> (6 hours
# without a task in progress or a merge, from the creation of #E or the last merge of the pull request of a task; a
# task closed without a merge does not count), autopilot-limit-<E> (per_day or total reached), autopilot-done-<E>
# (#E closed or blocked with the label on; its text names `autopilot accept`), autopilot-driver-<E> (#E open, blocked
# or not, and the driver's automation «<project>: автопилот» missing or disabled in orca automations list; its text names
# agent-queue init or the command that enables it), none without the label, their state kept over a failed read — of GitHub, of
# the answer of `autopilot limits` by the local jq, or of Orca's listing; a project moved to the Orca plugin (plugin.queue
# «plugin» in the config of origin/master: has-work 1, the watchdog silent, its signals cleared, #81); and, for the kit, a copy run from outside the project, two projects side by side without
# WATCHDOG_STATE_DIR, and the project's name in notify-send --app-name.
#
#   bash tests/watchdog-test.sh
#
# Fake gh and notify-send go first in PATH of a temporary directory, HOME points there too, and the fake Orca CLI is
# the shim in that HOME (~/.config/orca/linux-orca-cli-shim/orca) — neither the real gh nor the real Orca CLI can be
# reached; the real agent-queue runs against the fake gh in a throw-away project
# with a config. The clock is WATCHDOG_NOW, the state lives in a temporary WATCHDOG_STATE_DIR. Exit 0 when every check
# passes.
set -euo pipefail
shopt -s inherit_errexit

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
AQ="$HERE/bin/agent-queue"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
# The caller's queue, recorder and make settings never reach the checks: each one sets what it needs.
unset "${!AGENT_QUEUE_@}" "${!TEST_RESULT_@}" MAKEFLAGS MFLAGS MAKEOVERRIDES MAKELEVEL test_args JS_TEST_FILES
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=check GIT_AUTHOR_EMAIL=check@example.com GIT_COMMITTER_NAME=check \
    GIT_COMMITTER_EMAIL=check@example.com
# project <dir> <name> <automation name> [<cache_dir>]: a main checkout with the config of the queue, pushed to its own
# origin (<dir>.origin.git): has-work reads the config of origin/master.
project() {
    git init -q -b master --bare "$1.origin.git"
    git init -q -b master "$1"
    git -C "$1" remote add origin "$1.origin.git"
    mkdir -p "$1/.agent-queue"
    jq -n --arg name "$2" --arg automation "$3" --arg cache "${4:-}" '{version: 1, project: $name, repo: "example/\($name)",
        tests: {full: "make test"}, data_rule: "No real data.", automation: {name: $automation, trigger: "*/5 * * * *"}}
        + (if $cache == "" then {} else {cache_dir: $cache} end)' \
        >"$1/.agent-queue/config.json"
    git -C "$1" add -A
    git -C "$1" commit -q -m init
    git -C "$1" push -q origin master
}
MAIN="$T/satu-plus"
project "$MAIN" satu-plus "satu-plus: очередь агентов"
REPAIR="orca automations edit auto-satu --workspace path:$MAIN --workspace-mode existing --json"
FAKE="$T/fake"
STATE="$T/state"
mkdir -p "$T/bin" "$T/home" "$FAKE" "$STATE"
: >"$FAKE/notifications"
BASE="$(date +%s)"
PASSED=0
FAILED=0

# --- fakes -------------------------------------------------------------------------------------------------

cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh: read-only commands over $FAKE_DIR/issues.json. $FAKE_DIR/gh-fail holds a regex of calls that fail
# (without a word on stderr while $FAKE_DIR/gh-fail-silent exists), $FAKE_DIR/gh-garbage one of calls that
# answer with something that is not JSON. The REST forms (an issue, the listings `issues?…` and `issues/comments?…` of
# a repository; `since` not applied) are derived from the same records; the closed pull requests of the listing
# `pulls?…` are $FAKE_DIR/pulls.json (none without it), the latest update first, page by page.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE_DIR/gh.calls"
if [ -f "$FAKE_DIR/gh-fail" ] && [[ "$*" =~ $(cat "$FAKE_DIR/gh-fail") ]]; then
    [ -f "$FAKE_DIR/gh-fail-silent" ] || echo "HTTP 502: Bad Gateway (https://api.github.com/graphql)" >&2
    exit 1
fi
if [ -f "$FAKE_DIR/gh-garbage" ] && [[ "$*" =~ $(cat "$FAKE_DIR/gh-garbage") ]]; then
    echo "<html>502 Bad Gateway</html>"
    exit 0
fi
command="$1 ${2:-}"
shift 2
state=open jq_expr="" number="" labels="[]" repo=""
while [ $# -gt 0 ]; do
    case "$1" in
        --state) state="$2"; shift 2 ;;
        --label) labels="$(jq -c --arg l "$2" '. + [$l]' <<<"$labels")"; shift 2 ;;
        --jq) jq_expr="$2"; shift 2 ;;
        -R) repo="$2"; printf '%s\n' "$2" >>"$FAKE_DIR/gh.repos"; shift 2 ;;
        --author | --limit | --json | --search) shift 2 ;;
        --paginate) shift ;;
        -*) echo "fake gh: unexpected flag $1" >&2; echo "gh $command $1" >>"$FAKE_DIR/unexpected"; exit 98 ;;
        *) number="$1"; shift ;;
    esac
done
emit() { if [ -n "$jq_expr" ]; then jq -r "$jq_expr"; else cat; fi; }
REST='{number, title, body, state: (.state | ascii_downcase), user: {login: .author.login}, labels: [.labels[] | {name}],
    created_at: .createdAt, closed_at: (.closedAt // null)}'
# The issues of a repository: $FAKE_DIR/issues-<owner>_<name>.json when it exists, the shared issues.json otherwise.
issues_of() { if [ -f "$FAKE_DIR/issues-${1/\//_}.json" ]; then echo "$FAKE_DIR/issues-${1/\//_}.json"; else echo "$FAKE_DIR/issues.json"; fi; }
case "$command" in
    "repo view") echo "fake gh: repo view must not be needed (the repository comes from the config)" >&2; exit 97 ;;
    "api user") echo '{"login":"owner"}' | emit ;;
    "pr list") echo '[]' | emit ;;
    "issue list")
        jq --arg state "$state" --argjson labels "$labels" '[.[]
            | select($state == "all" or (.state | ascii_downcase) == $state)
            | [.labels[].name] as $names | select(all($labels[]; . as $l | $names | index($l) != null))]' \
            "$(issues_of "$repo")" | emit
        ;;
    "issue view") jq --argjson n "$number" '.[] | select(.number == $n)' "$(issues_of "$repo")" | emit ;;
    "api repos/"*/issues/comments\?*)
        r="${command#api repos/}"
        jq '[.[] | .number as $n | .comments[] | {issue_url: "https://api.github.com/repos/x/issues/\($n)",
            user: {login: .author.login}, body, created_at: .createdAt}]' "$(issues_of "${r%%/issues*}")" | emit
        ;;
    "api repos/"*/issues\?*)
        r="${command#api repos/}"
        query="${command#*\?}"
        param() { tr '&' '\n' <<<"$query" | sed -n "s/^$1=//p"; }
        jq --arg state "$(param state)" --arg labels "$(param labels)" "[.[] | select(\$state == \"all\" or (.state | ascii_downcase) == \$state)
            | [.labels[].name] as \$names | select(all(\$labels | split(\",\")[] | select(. != \"\"); . as \$l | \$names | index(\$l) != null))
            | $REST]" "$(issues_of "${r%%/issues*}")" | emit
        ;;
    "api repos/"*/pulls\?*)
        query="${command#*\?}"
        param() { tr '&' '\n' <<<"$query" | sed -n "s/^$1=//p"; }
        per="$(param per_page)" page="$(param page)"
        { cat "$FAKE_DIR/pulls.json" 2>/dev/null || echo '[]'; } | jq --arg base "$(param base)" --argjson per "${per:-30}" \
            --argjson page "${page:-1}" '[.[] | select(.state == "closed") | select($base == "" or .base.ref == $base)]
            | sort_by(.updated_at) | reverse | .[($page - 1) * $per:$page * $per]' | emit
        ;;
    "api repos/"*)
        # An issue of the lists in its REST form; one older than the lists: $FAKE_DIR/api-<n> holds its state; none — 404.
        n="${command##*/}"
        r="${command#api repos/}"
        issue="$(jq -c --argjson n "$n" '.[] | select(.number == $n)' "$(issues_of "${r%%/issues*}")")"
        if [ -n "$issue" ]; then jq "$REST" <<<"$issue" | emit
        elif [ -f "$FAKE_DIR/api-$n" ]; then jq -n --arg s "$(cat "$FAKE_DIR/api-$n")" '{state: $s}' | emit
        else echo "gh: Not Found (HTTP 404)" >&2; exit 1; fi
        ;;
    *) echo "fake gh: unexpected command $command" >&2; echo "gh $command" >>"$FAKE_DIR/unexpected"; exit 99 ;;
esac
EOF

# The Orca CLI is the shim Orca puts into ~/.config/orca/linux-orca-cli-shim: the watchdog runs no other `orca`.
SHIM="$T/home/.config/orca/linux-orca-cli-shim/orca"
mkdir -p "$(dirname "$SHIM")"
cat >"$SHIM" <<'EOF'
#!/usr/bin/env bash
# Fake Orca CLI: status, automations list and runs from $FAKE_DIR; $FAKE_DIR/orca-down makes every call fail.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE_DIR/orca.calls"
if [ -f "$FAKE_DIR/orca-down" ]; then
    echo "Orca is not running" >&2
    exit 1
fi
case "$*" in
    "status --json") cat "$FAKE_DIR/status.json" ;;
    "automations list --json") cat "$FAKE_DIR/automations.json" ;;
    "automations runs --id auto-satu "*"--json") cat "$FAKE_DIR/runs.json" ;;
    *) echo "fake orca: unexpected call $*" >&2; echo "orca $*" >>"$FAKE_DIR/unexpected"; exit 99 ;;
esac
EOF

cat >"$T/bin/notify-send" <<'EOF'
#!/usr/bin/env bash
# Fake notify-send: records "<title> | <body>"; $FAKE_DIR/notify-fail makes it fail like a missing D-Bus.
if [ -f "$FAKE_DIR/notify-fail" ]; then
    echo "Cannot connect to the session bus" >&2
    exit 1
fi
printf '%s | %s\n' "${@: -2:1}" "${@: -1}" >>"$FAKE_DIR/notifications"
printf '%s\n' "$1" >>"$FAKE_DIR/notify-apps"
EOF
# jq of every run: the real one, failing (exit 5) on a program that holds the text of $FAKE_DIR/jq-fail while it exists.
printf '#!/usr/bin/env bash\nif [ -f "$FAKE_DIR/jq-fail" ] && [[ "$*" == *"$(cat "$FAKE_DIR/jq-fail")"* ]]; then\n    echo "jq: error (fake)" >&2\n    exit 5\nfi\nexec %s "$@"\n' \
    "$(command -v jq)" >"$T/bin/jq"
chmod +x "$T/bin/gh" "$SHIM" "$T/bin/notify-send" "$T/bin/jq"

# --- fixtures ----------------------------------------------------------------------------------------------

# ISO time BASE+offset (seconds; negative = in the past).
iso() { date -u -d "@$((BASE + $1))" '+%Y-%m-%dT%H:%M:%SZ'; }

# issue NUMBER LABELS CREATED [AUTHOR-COMMENT] [OTHER-COMMENT]: one open issue of the queue owner; times are
# offsets for iso, LABELS is comma-separated.
issue() {
    jq -nc --argjson n "$1" --arg labels "$2" --arg created "$(iso "$3")" \
        --arg mine "${4:+$(iso "${4:-0}")}" --arg other "${5:+$(iso "${5:-0}")}" '{
            number: $n, state: "OPEN", title: "Задача \($n)", body: "", createdAt: $created, updatedAt: $created,
            author: {login: "owner"}, labels: [$labels | split(",")[] | {name: .}],
            comments: ([if $mine != "" then {author: {login: "owner"}, createdAt: $mine} else empty end]
                + [if $other != "" then {author: {login: "stranger"}, createdAt: $other} else empty end])}'
}
issues() { if [ $# -eq 0 ]; then echo '[]'; else printf '%s\n' "$@" | jq -s .; fi >"$FAKE/issues.json"; }

orca_up() {
    rm -f "$FAKE/orca-down"
    echo '{"ok":true,"result":{"runtime":{"state":"ready","reachable":true}}}' >"$FAKE/status.json"
}
orca_unreachable() { echo '{"ok":true,"result":{"runtime":{"state":"unavailable","reachable":false}}}' >"$FAKE/status.json"; }
orca_down() { touch "$FAKE/orca-down"; }

# The automations of the project: the queue's and the driver's of the autopilot, enabled (the driver_automation below
# changes the latter).
automation_present() {
    echo '{"ok":true,"result":{"automations":[{"id":"auto-other","name":"sala: очередь агентов"},{"id":"auto-satu","name":"satu-plus: очередь агентов"},{"id":"auto-driver","name":"satu-plus: автопилот","enabled":true}]}}' >"$FAKE/automations.json"
}
automation_missing() { echo '{"ok":true,"result":{"automations":[{"id":"auto-other","name":"sala: очередь агентов"}]}}' >"$FAKE/automations.json"; }

# run NUMBER STATUS ERROR [PRECHECK-EXIT [TIMED-OUT [STDERR]]]: one automation run, NUMBER minutes after BASE.
run() {
    jq -nc --argjson n "$1" --arg status "$2" --arg error "$3" --arg exit "${4:-}" --arg timed "${5:-false}" \
        --arg stderr "${6:-}" --argjson at "$(((BASE + $1 * 60) * 1000))" '{
            runNumber: $n, status: $status, error: (if $error == "" then null else $error end), createdAt: $at,
            precheckResult: (if $exit == "" then null else {exitCode: ($exit | fromjson), timedOut: ($timed == "true"),
                stdout: "", stderr: $stderr, error: null} end)}'
}
# Precheck runs: one that answered "no work" (queue.sh notes on stderr), one whose queue.sh could not read GitHub
# (exit 2), one that crashed, one that timed out, one that Orca could not start.
no_work() { run "$1" skipped_precheck 'Precheck exited with code 1.' 1 false $'[agent-queue] Issue #7 waits for #6.\n'; }
gh_down() {
    run "$1" skipped_precheck 'Precheck exited with code 2.' 2 false \
        $'HTTP 502: Bad Gateway (https://api.github.com/graphql)\n[agent-queue] ERROR: has-work could not read the queue (exit 1).\n'
}
crashed() { run "$1" skipped_precheck 'Precheck exited with code 127.' 127 false $'bash: queue.sh: No such file or directory\n'; }
timed_out() { run "$1" skipped_precheck 'Precheck timed out after 60s.' null true; }
not_started() { run "$1" skipped_precheck 'Precheck failed: spawn bash ENOENT' null | jq -c '.precheckResult.error = "spawn bash ENOENT"'; }
# runs RUN...: the page as given (the real CLI lists newest first; the watchdog must not rely on it).
runs() { printf '%s\n' "$@" | jq -s '{ok: true, result: {runs: .}}' >"$FAKE/runs.json"; }

# --- harness -----------------------------------------------------------------------------------------------

SEEN=0
CHECKS=0

pass() {
    PASSED=$((PASSED + 1))
    printf 'ok %s - %s\n' $((PASSED + FAILED)) "$1"
}
fail() {
    FAILED=$((FAILED + 1))
    printf 'not ok %s - %s\n' $((PASSED + FAILED)) "$1"
}

# check AT: one watchdog run at BASE+AT seconds, from / as systemd runs it.
check() {
    local status=0
    CHECKS=$((CHECKS + 1))
    (cd / && env -i HOME="$T/home" PATH="$T/bin:/usr/local/bin:/usr/bin:/bin" FAKE_DIR="$FAKE" LANG="${LANG:-C.UTF-8}" \
        WATCHDOG_STATE_DIR="$STATE" WATCHDOG_NOW="$((BASE + $1))" \
        bash "$AQ" watchdog "$MAIN") 2>"$T/watchdog.err" || status=$?
    if [ "$status" -ne 0 ]; then
        fail "watchdog at +$1 s exited with $status"
        sed 's/^/    /' "$T/watchdog.err"
    fi
}

# expect COUNT PATTERN DESCRIPTION: COUNT new notifications since the previous expect, each matching PATTERN.
expect() {
    local total new
    total="$(wc -l <"$FAKE/notifications")"
    new=$((total - SEEN))
    if [ "$new" -eq "$1" ] && { [ "$1" -eq 0 ] || [ "$(tail -n "$new" "$FAKE/notifications" | grep -c -- "$2")" -eq "$1" ]; }; then
        pass "$3"
    else
        fail "$3 (expected $1 matching «$2», got $new)"
    fi
    [ "$new" -le 0 ] || tail -n "$new" "$FAKE/notifications" | sed 's/^/    → /'
    SEEN="$total"
}

# same EXPECTED ACTUAL DESCRIPTION
same() {
    if [ "$1" = "$2" ]; then
        pass "$3"
    else
        fail "$3 (expected «$1», got «$2»)"
    fi
}

# has_work CODE DESCRIPTION: agent-queue has-work against the fake gh exits with CODE; a failure (2) says so on stderr.
has_work() {
    local status=0
    (cd "$MAIN" && env -i HOME="$T/home" PATH="$T/bin:/usr/local/bin:/usr/bin:/bin" FAKE_DIR="$FAKE" LANG="${LANG:-C.UTF-8}" \
        bash "$AQ" has-work) >/dev/null 2>"$T/has-work.err" || status=$?
    if [ "$status" -eq "$1" ] && { [ "$1" -ne 2 ] || grep -q '^\[agent-queue\] ERROR: has-work could not read the queue' "$T/has-work.err"; }; then
        pass "$2"
    else
        fail "$2 (exit $status, expected $1)"
        sed 's/^/    /' "$T/has-work.err"
    fi
}

# marker KEY present|absent DESCRIPTION
marker() {
    if { [ "$2" = present ] && [ -e "$STATE/active/$1" ]; } || { [ "$2" = absent ] && [ ! -e "$STATE/active/$1" ]; }; then
        pass "$3"
    else
        fail "$3 (marker $1 is not $2)"
    fi
}

# --- scenarios ---------------------------------------------------------------------------------------------

echo "# agent-queue has-work: 1 only for an answer, 2 for any failure"
issues
has_work 1 "empty queue: exit 1"
issues "$(issue 201 agent -60)"
has_work 0 "a claimable issue: exit 0"
issues "$(issue 201 agent -60 | jq -c '.body = "Зависит от #202"')" "$(issue 202 bug -120)"
has_work 1 "only an issue waiting for an open dependency: exit 1, an answer"
issues "$(issue 201 agent -60 | jq -c '.body = "Зависит от #500"')"
echo closed >"$FAKE/api-500"
has_work 0 "a dependency older than the lists, closed (read on its own): claimable"
echo open >"$FAKE/api-500"
has_work 1 "the same dependency open: waits"
issues "$(issue 201 agent -60 | jq -c '.body = "Зависит от #501"')"
has_work 1 "a dependency that does not exist (404): waits as #501?"
rm -f "$FAKE/api-500"
issues "$(issue 201 agent -60)"
touch "$FAKE/gh-fail-silent"
echo "^api user" >"$FAKE/gh-fail"
has_work 2 "gh api user fails without a word (init_github): exit 2"
echo "^issue list .*--state all" >"$FAKE/gh-fail"
has_work 2 "gh issue list --state all fails without a word (issue_states): exit 2"
echo "^pr list" >"$FAKE/gh-fail"
has_work 2 "gh pr list fails without a word (issue_states): exit 2"
echo "^issue list .*--label agent" >"$FAKE/gh-fail"
has_work 2 "the queue's gh issue list fails without a word (claimable): exit 2"
rm -f "$FAKE/gh-fail" "$FAKE/gh-fail-silent"
echo "^pr list" >"$FAKE/gh-garbage"
has_work 2 "gh pr list answers with something that is not JSON (jq fails): exit 2"
echo "^issue list .*--label agent" >"$FAKE/gh-garbage"
has_work 2 "the queue's gh issue list answers with something that is not JSON: exit 2"
rm -f "$FAKE/gh-garbage"
has_work 0 "GitHub back: exit 0"

echo "# baseline: healthy Orca and automation, empty queue"
orca_up
automation_present
runs "$(run 1 skipped_precheck 'Precheck exited with code 1.' 1)"
issues
check 0
expect 0 "" "empty queue, reachable Orca, precheck exit 1: silent"

echo "# claimable: a queued issue nobody claims (threshold 20 minutes)"
issues "$(issue 101 agent -60)"
check 300
check 900
check 1200
expect 0 "" "claimable for 0, 10 and 15 minutes: silent"
check 1500
expect 1 "Очередь стоит" "claimable for 20 minutes: one notification"
check 1650
expect 0 "" "same state on the next check: silent"
issues "$(issue 101 agent,agent:in-progress -60 0)"
check 1800
expect 0 "" "issue claimed, queue empty: silent"
marker claimable absent "recovery clears the claimable condition"
issues "$(issue 101 agent,agent:in-progress -60 0)" "$(issue 102 agent 1700)"
check 1900
check 2800
expect 0 "" "a new queued issue: countdown starts again, silent before 20 minutes"
check 3100
expect 1 "Очередь стоит" "recurrence after recovery: notifies again"
issues "$(issue 101 agent,agent:in-progress -60 0)" "$(issue 102 agent,agent:in-progress 1700 3250)" "$(issue 103 agent 3200)"
check 3300
expect 0 "" "backlog: another issue is still claimable but #102 was claimed: silent"
marker claimable absent "a claim in the meantime clears the condition and restarts the countdown"
check 4200
expect 0 "" "15 minutes after the last claim: silent"
check 4500
expect 1 "уже 20 мин" "20 minutes after the last claim with #103 still waiting: notifies"
issues "$(issue 101 agent,agent:in-progress -60 0)" "$(issue 102 agent,agent:in-progress 1700 3250)" "$(issue 103 agent,agent:in-progress 3200 4550)"
check 4600
expect 0 "" "everything claimed: silent"
marker claimable absent "claimable cleared"

echo "# stale soon: no author comment for 2.5 hours"
# The watchdog clock is BASE+t, so an author comment at t-9300 is 2 h 35 min old.
issues "$(issue 101 agent,agent:in-progress -60 0)" "$(issue 102 agent,agent:in-progress -20000 -4500 4700)" \
    "$(issue 103 agent,agent:in-progress -20000 4400)"
check 4800
expect 1 "#102 скоро" "#102 silent for 2 h 35 min (a newer comment by someone else ignored): one notification"
check 5100
expect 0 "" "same state: silent"
issues "$(issue 101 agent,agent:in-progress -60 0)" "$(issue 102 agent,agent:in-progress -20000 -4500 4700)" \
    "$(issue 103 agent,agent:in-progress -20000 -3900)"
check 5400
expect 1 "#103 скоро" "#103 crosses the threshold too: one notification for #103 only"
issues "$(issue 101 agent,agent:in-progress -60 0)" "$(issue 102 agent,agent:in-progress -20000 5600)" \
    "$(issue 103 agent,agent:in-progress -20000 -3900)"
check 5700
expect 0 "" "#102 got an author comment: silent"
marker stale-102 absent "#102 cleared"
marker stale-103 present "#103 still held"
issues "$(issue 101 agent,agent:in-progress -60 0)" "$(issue 102 agent,agent:in-progress -20000 -3300)" \
    "$(issue 103 agent,agent:in-progress -20000 5900)" "$(issue 104 agent,agent:in-progress,agent:blocked -20000 -9000)"
check 6000
expect 1 "#102 скоро" "#102 silent again: notifies again; blocked #104 is not reported"
marker stale-103 absent "#103 cleared after its comment"
issues "$(issue 101 agent,agent:in-progress -60 6200)" "$(issue 102 agent,agent:in-progress -20000 6200)" \
    "$(issue 103 agent,agent:in-progress -20000 6200)"
check 6300
expect 0 "" "all coordinators commented: silent"
marker stale-102 absent "#102 cleared"

echo "# Orca unreachable while the queue has work"
orca_unreachable
check 6600
expect 1 "Orca недоступна" "runtime.reachable false with issues in progress: one notification (automation not judged)"
check 6900
expect 0 "" "same state: silent"
orca_up
check 7200
expect 0 "" "Orca reachable again: silent"
marker orca-unreachable absent "recovery clears the condition"
orca_down
check 7500
expect 1 "Orca недоступна" "the orca command fails: notifies again"
issues
check 7800
expect 0 "" "Orca still down, queue empty: silent"
marker orca-unreachable absent "nothing to do: the condition is cleared"
issues "$(issue 105 agent 7900)"
check 8100
expect 1 "Orca недоступна" "Orca down and a queued issue appears: notifies"
check 9300
expect 0 "" "20 minutes later, Orca still down: no claimable signal on top"
orca_up
check 9600
check 10200
check 10500
expect 0 "" "Orca back: the claimable countdown starts from its return"
check 10800
expect 1 "Очередь стоит" "20 minutes after Orca's return with #105 still waiting: notifies"
issues "$(issue 105 agent,agent:in-progress 7900 10900)"
check 11000
expect 0 "" "#105 claimed: silent"

echo "# automation: the latest run failed"
runs "$(run 3 skipped_unavailable 'The target workspace is no longer available.')" \
    "$(run 2 skipped_precheck 'Precheck exited with code 1.' 1)"
check 11100
expect 1 "orca automations edit auto-satu --workspace path:.* --workspace-mode existing --json" \
    "skipped_unavailable: one notification with the fix command"
runs "$(run 4 skipped_unavailable 'Project is not set up on the selected automation host anymore')" \
    "$(run 3 skipped_unavailable 'The target workspace is no longer available.')"
check 11400
expect 0 "" "the next run fails the same way: silent"
runs "$(run 4 skipped_unavailable 'Project is not set up on the selected automation host anymore')" \
    "$(run 5 skipped_precheck 'Precheck exited with code 1.' 1)"
check 11700
expect 0 "" "the latest run (last in the page here) is a normal precheck: silent"
marker automation absent "recovery clears the condition"
runs "$(run 6 dispatch_failed 'spawn failed')" "$(run 5 skipped_precheck 'Precheck exited with code 1.' 1)"
check 12000
expect 1 "dispatch_failed" "dispatch_failed: notifies again"
runs "$(run 7 dispatched '' 0)"
check 12300
expect 0 "" "dispatched: silent"
marker automation absent "cleared"
runs "$(crashed 8)" "$(run 7 dispatched '' 0)"
check 12600
expect 1 "precheck падает.*код precheck 127.*No such file.*$REPAIR" "a precheck that crashed: notifies with the fix command"
runs "$(run 9 completed '' 0)"
check 12900
expect 0 "" "completed: silent"
marker automation absent "cleared"
runs "$(timed_out 10)" "$(run 9 completed '' 0)"
check 13200
expect 1 "тайм-аут.*$REPAIR" "a precheck that timed out: notifies"
runs "$(run 11 skipped_precheck 'Precheck exited with code 1.' 1)"
check 13500
expect 0 "" "normal precheck: silent"
automation_missing
check 13800
expect 1 "не найдена" "the automation is gone: notifies"
check 14100
expect 0 "" "still gone: silent"
automation_present
check 14400
expect 0 "" "back: silent"
marker automation absent "cleared"

echo "# GitHub failures: unknown, never an empty queue"
issues "$(issue 105 agent,agent:in-progress 7900 14400)" "$(issue 106 agent 14400)"
check 14500
echo "." >"$FAKE/gh-fail"
check 14800
check 15100
expect 0 "" "two failed GitHub reads: silent"
check 15400
expect 1 "GitHub не отвечает" "third failed read in a row: one notification"
check 15700
expect 0 "" "fourth failure: silent"
rm -f "$FAKE/gh-fail"
check 16000
expect 1 "уже 25 мин" "GitHub back: #106 has been claimable since before the failures, so the countdown was kept"
marker github absent "GitHub recovery clears its condition"
# One gh call inside has-work fails without a word on stderr while the watchdog's own reads after it succeed.
SINCE="$(cat "$STATE/claimable-since")"
touch "$FAKE/gh-fail-silent"
echo "^pr list" >"$FAKE/gh-fail"
check 16300
expect 0 "" "has-work's gh pr list fails without a word: silent"
marker claimable present "the failed has-work is not read as an empty queue: the claimable condition holds"
same "$SINCE" "$(cat "$STATE/claimable-since" 2>/dev/null)" "the claimable countdown is kept"
same 1 "$(cat "$STATE/github-failures" 2>/dev/null)" "the failure is counted"
same 1 "$(tail -n 3 "$STATE/watchdog.log" | grep -c 'доступная задача=? в работе=?')" "the check line says the queue is unknown"
echo "^issue list .*--label agent" >"$FAKE/gh-fail"
check 16600
expect 0 "" "has-work's queue read fails without a word: silent"
same 2 "$(cat "$STATE/github-failures" 2>/dev/null)" "the second failure in a row is counted"
echo "^api user" >"$FAKE/gh-fail"
check 16900
expect 1 "GitHub не отвечает.*код 2" "a third silent failure in a row: notifies again"
marker claimable present "the claimable condition still holds"
rm -f "$FAKE/gh-fail" "$FAKE/gh-fail-silent"
check 17200
expect 0 "" "GitHub back, #106 still waiting: silent, its notification was already sent"
same "$SINCE" "$(cat "$STATE/claimable-since" 2>/dev/null)" "the countdown survived the failures"
marker github absent "github cleared"
issues "$(issue 105 agent,agent:in-progress 7900 17500)" "$(issue 106 agent,agent:in-progress 14400 17500)"
check 17800
expect 0 "" "#106 claimed: silent"
marker claimable absent "claimable cleared"

echo "# notify-send failure is retried"
touch "$FAKE/notify-fail"
orca_unreachable
check 18100
expect 0 "" "notify-send fails: nothing shown"
marker orca-unreachable absent "a notification that failed is not counted as sent"
rm -f "$FAKE/notify-fail"
check 18400
expect 1 "Orca недоступна" "next check: notifies"
orca_up
check 18700
expect 0 "" "Orca back: silent"

echo "# automation: the latest precheck failed"
runs "$(gh_down 41)" "$(no_work 40)"
check 19000
expect 1 "precheck падает.*код precheck 2.*HTTP 502.*gh auth status.*$REPAIR" \
    "precheck exit 2 (queue.sh could not read GitHub): one notification with gh's error and the fix command"
check 19300
check 19900
check 22600
expect 0 "" "no newer run: the same history 5 min, 15 min and 1 hour later is silent"
marker automation present "the condition holds while the latest run is the failed one"
runs "$(gh_down 42)" "$(gh_down 41)" "$(no_work 40)"
check 22900
expect 0 "" "the next run fails too: silent"
runs "$(gh_down 42)" "$(no_work 43)" "$(gh_down 41)"
check 23200
expect 0 "" "the latest run (in the middle of the page) answered «no work» (exit 1, queue.sh notes on stderr): silent"
marker automation absent "a healthy precheck clears the condition"
runs "$(crashed 44)" "$(no_work 43)"
check 23500
expect 1 "код precheck 127.*No such file.*$REPAIR" "a new error, the precheck crashed: notifies again"
runs "$(timed_out 45)" "$(crashed 44)"
check 23800
expect 0 "" "then a timeout: silent, the condition still holds"
marker automation present "still held"
runs "$(run 46 completed '' 0)" "$(timed_out 45)"
check 24100
expect 0 "" "completed: silent"
marker automation absent "cleared"
runs "$(not_started 47)" "$(run 46 completed '' 0)"
check 24400
expect 1 "precheck падает.*spawn bash ENOENT.*$REPAIR" "Orca could not start the precheck: notifies"
runs "$(run 48 skipped_unavailable 'The target workspace is no longer available.')" "$(not_started 47)"
check 24700
expect 0 "" "then skipped_unavailable: silent, the condition still holds"
runs "$(no_work 49)" "$(run 48 skipped_unavailable 'The target workspace is no longer available.')"
check 25000
expect 0 "" "a healthy precheck: silent"
marker automation absent "cleared"

CACHE="$T/home/.cache/agent-queue-kit/satu-plus"
mkdir -p "$CACHE"
echo "# a claim between two checks (its issue gone by the next) still restarts the countdown"
issues "$(issue 601 agent 25000)"
check 25100
printf '%s\n' "$((BASE + 25500))" >"$CACHE/last-claim"
check 26100
check 26400
expect 0 "" "a claim recorded by claim between the checks: no false «nobody claims» after 20 minutes from the first sight"
same "$((BASE + 26100))" "$(cat "$STATE/claimable-since")" "the countdown restarted at the check after the recorded claim"
rm -f "$CACHE/last-claim"
issues

echo "# an update of the main checkout left open, nobody finishing it"
jq -nc '{old: ("a" * 40), target: ("b" * 40), completed: false, planned: true, owner: "orca:dead", steps: [], notes: []}' >"$CACHE/last-sync.json"
touch -d "@$((BASE + 26500 - 1300))" "$CACHE/last-sync.json"
has_work 0 "has-work: an abandoned update is work, with no issue to claim"
check 26500
expect 1 "Обновление основного чекаута не завершено" "an update open for more than 20 minutes and nobody holding the merge lock: one notification"
check 26800
expect 0 "" "same state: silent"
printf 'broken\n' >"$CACHE/last-sync.json"
check 26900
marker sync-open present "a broken journal (sync-open fails): the alert is kept, not cleared"
rm -f "$CACHE/last-sync.json"
check 27100
expect 0 "" "the update finished: silent"
marker sync-open absent "the condition is cleared"

echo "# the autopilot of an MVP: stalled, a limit reached, the MVP issue closed or blocked — one notification each"
# mvp ISSUE-LABELS CREATED [PER_DAY [TOTAL]]: the MVP issue #700 of the owner (agent:mvp and the labels given), its checklist
# of the tasks #701–#703 and its limits (in_progress 3, per_day 2, total 4 by default).
mvp() {
    jq -nc --arg labels "$1" --arg created "$(iso "$2")" --arg body "<!-- agent-queue:mvp plan=0123456789abcdef -->
## Задачи по этапам

<!-- agent-queue:checklist -->
### Этап 1
- [ ] #701 Задача 701 <!-- agent-queue:item key=a -->
- [ ] #702 Задача 702 <!-- agent-queue:item key=b -->
- [ ] #703 Задача 703 <!-- agent-queue:item key=c -->
<!-- /agent-queue:checklist -->

## Пределы автопилота

<!-- agent-queue:limits -->
- \`in_progress\`: 3 — задач MVP в работе одновременно
- \`per_day\`: ${3:-2} — задач MVP, взятых в работу за сутки
- \`total\`: ${4:-4} — всего задач MVP
<!-- /agent-queue:limits -->" '{number: 700, state: "OPEN", title: "MVP: Магазин", body: $body, createdAt: $created, updatedAt: $created,
        author: {login: "owner"}, labels: [$labels | split(",")[] | {name: .}], comments: []}'
}
# task NUMBER LABELS CREATED [CLAIMED [CLOSED]]: a task of MVP #700, claimed (a claim comment) and closed at those offsets.
task() {
    issue "$1" "$2" "$3" | jq -c --arg claimed "${4:+$(iso "${4:-0}")}" --arg closed "${5:+$(iso "${5:-0}")}" '.body = "MVP: #700"
        | .comments = [if $claimed != "" then {author: {login: "owner"}, createdAt: $claimed, body: "🤖 Взял в работу (orca:term_\(.number)). Ветка: `agent/issue-\(.number)`."} else empty end]
        | if $closed != "" then .state = "CLOSED" | .closedAt = $closed | .labels |= map(select(.name != "agent:in-progress")) else . end'
}
# pull NUMBER MERGED UPDATED: the closed pull request of the task #NUMBER (agent/issue-NUMBER into master), merged at the
# offset MERGED (empty: closed without a merge) and updated at UPDATED.
pull() {
    jq -nc --argjson n "$1" --arg merged "${2:+$(iso "${2:-0}")}" --arg updated "$(iso "$3")" '{number: (9000 + $n),
        state: "closed", head: {ref: "agent/issue-\($n)"}, base: {ref: "master"},
        merged_at: (if $merged == "" then null else $merged end), updated_at: $updated}'
}
pulls() { if [ $# -eq 0 ]; then echo '[]'; else printf '%s\n' "$@" | jq -s .; fi >"$FAKE/pulls.json"; }
issues "$(mvp agent:mvp,agent:autopilot 27000)"
check 27400
expect 0 "" "an MVP under the autopilot created 7 minutes ago, nothing in progress: silent"
issues "$(mvp agent:mvp,agent:autopilot 27000)" "$(task 703 agent 27000 "" $((27000 + 5 * 3600)))"
pulls "$(pull 703 "" $((27000 + 5 * 3600)))"
check $((27000 + 6 * 3600 - 60))
expect 0 "" "5 h 59 min after its creation: silent"
check $((27000 + 6 * 3600))
expect 1 "MVP #700: автопилот стоит.*ни одного мержа задачи MVP за 6 ч 0 мин с создания задачи «MVP»" \
    "6 hours without a task in progress or a merge since the creation of #700 — #703, closed an hour ago with its pull request not merged, does not count: one notification"
check $((27000 + 6 * 3600 + 300))
expect 0 "" "same state: silent"
T1=$((27000 + 6 * 3600 + 600))
issues "$(mvp agent:mvp,agent:autopilot 27000)" "$(task 701 agent,agent:in-progress 27000 "$T1")"
check "$T1"
expect 0 "" "a task of #700 in progress: silent"
marker autopilot-stalled-700 absent "the stalled condition is cleared"
T2=$((T1 + 3600))
issues "$(mvp agent:mvp,agent:autopilot 27000)" "$(task 701 agent 27000 "$T1" "$T2")"
pulls "$(pull 703 "" $((27000 + 5 * 3600)))" "$(pull 701 "$T2" "$T2")"
check $((T2 + 6 * 3600 - 300))
expect 0 "" "the pull request of #701 merged, nothing in progress for 5 h 55 min since: silent"
check $((T2 + 6 * 3600))
expect 1 "автопилот стоит.*последний мерж задачи MVP был 6 ч 0 мин назад" "6 hours after the last merge: notifies again"
T2B=$((T2 + 6 * 3600 + 60))
issues "$(mvp agent:mvp,agent:autopilot 27000)" "$(task 701 agent 27000 "$T1" "$T2")" "$(task 703 agent 27000 "" "$T2B")"
check $((T2B + 60))
expect 0 "" "#703 closed a minute ago without a merge: the countdown is not restarted, nothing new"
marker autopilot-stalled-700 present "… and the stalled condition stays"
printf 'def epoch:' >"$FAKE/jq-fail"
check $((T2B + 120))
expect 0 "" "autopilot limits answers, but the local jq fails reading its values: silent"
marker autopilot-stalled-700 present "… the stalled condition is kept, not cleared"
same 1 "$(grep -c 'ОШИБКА: пределы MVP #700 не прочитаны (ответ agent-queue autopilot limits 700 не разобран, jq код 5' "$STATE/watchdog.log")" \
    "… and the failed read is logged"
rm -f "$FAKE/jq-fail"
check $((T2B + 180))
expect 0 "" "jq works again and the condition still holds: no second notification"
marker autopilot-stalled-700 present "… the condition stays"
T3=$((T2 + 6 * 3600 + 300))
issues "$(mvp agent:mvp,agent:autopilot 27000)" "$(task 701 agent 27000 "$T1" "$T2")" "$(task 702 agent,agent:in-progress 27000 "$T3")"
check "$T3"
expect 1 "MVP #700: достигнут предел автопилота.*взято за сутки 2 задач из 2" \
    "two tasks of #700 taken within the day, per_day 2: one notification for the limit (and stalled cleared)"
marker autopilot-stalled-700 absent "stalled cleared: #702 is in progress"
check $((T3 + 300))
expect 0 "" "same state: silent"
printf 'def epoch:' >"$FAKE/jq-fail"
check $((T3 + 400))
marker autopilot-limit-700 present "the local jq fails reading the answer of autopilot limits: the limit condition is kept"
rm -f "$FAKE/jq-fail"
check $((T3 + 500))
expect 0 "" "read again, the limit still reached: no second notification"
issues "$(mvp agent:mvp,agent:autopilot 27000 5)" "$(task 701 agent 27000 "$T1" "$T2")" "$(task 702 agent,agent:in-progress 27000 "$T3")"
check $((T3 + 600))
expect 0 "" "the owner raises per_day to 5: silent"
marker autopilot-limit-700 absent "the limit condition is cleared"
issues "$(mvp agent:mvp,agent:autopilot 27000 5 3)" "$(task 701 agent 27000 "$T1" "$T2")" "$(task 702 agent,agent:in-progress 27000 "$T3")"
check $((T3 + 900))
expect 1 "всего задач MVP 3 из 3" "three tasks in the checklist, total 3: notifies"
echo "^issue list .*agent:autopilot" >"$FAKE/gh-fail"
issues "$(mvp agent:mvp,agent:autopilot 27000 5)" "$(task 701 agent 27000 "$T1" "$T2")" "$(task 702 agent,agent:in-progress 27000 "$T3")"
check $((T3 + 1200))
expect 0 "" "the MVP issues are not read: silent"
marker autopilot-limit-700 present "a failed read keeps the condition"
echo "^api repos/.*/issues/700$" >"$FAKE/gh-fail"
check $((T3 + 1500))
marker autopilot-limit-700 present "autopilot limits fails: the condition is kept"
rm -f "$FAKE/gh-fail"
check $((T3 + 1800))
marker autopilot-limit-700 absent "read again — per_day 5, total 4 of the default: cleared"
issues "$(mvp agent:mvp,agent:autopilot,agent:blocked 27000)" "$(task 702 agent,agent:in-progress 27000 "$T3")"
check $((T3 + 2100))
expect 1 "MVP #700: автопилот остановлен.*заблокирована.*«🤖 Первый сценарий готов».*сессии Claude проекта.*agent-queue autopilot resume 700.*agent-queue autopilot accept 700" "#700 blocked with agent:autopilot on it (the show of the first scenario, a ready MVP too): one notification at once, naming the answer in the session (resume) and accept"
check $((T3 + 2400))
expect 0 "" "same state: silent"
issues "$(mvp agent:mvp,agent:autopilot 27000)" "$(task 702 agent,agent:in-progress 27000 "$T3")"
check $((T3 + 2700))
marker autopilot-done-700 absent "unblocked: cleared"
issues "$(mvp agent:mvp,agent:autopilot 27000 | jq -c '.state = "CLOSED"')"
check $((T3 + 3000))
expect 1 "MVP #700: автопилот остановлен.*закрыта" "#700 closed with agent:autopilot on it: notifies"
issues "$(mvp agent:mvp 27000 | jq -c '.state = "CLOSED"')"
check $((T3 + 3300))
expect 0 "" "the label removed (as the acceptance does before it closes #700): silent"
marker autopilot-done-700 absent "an MVP issue without the label: its conditions cleared"
issues "$(mvp agent:mvp 27000)" "$(task 701 agent 27000)"
check $((T3 + 3600 * 12))
expect 0 "" "an MVP without agent:autopilot, nothing in progress for hours: never stalled"
same "автопилот=нет" "$(grep -o 'автопилот=[^ ]*' "$STATE/watchdog.log" | tail -n 1)" "the check line: no MVP under the autopilot"
issues
pulls

echo "# the autopilot of an MVP: the driver's automation missing or disabled — one notification, until it is there and on"
# driver_automation enabled|disabled|missing: the automations of Orca — the queue's, and the driver's «satu-plus:
# автопилот» in that state.
driver_automation() {
    jq -n --arg state "$1" '{ok: true, result: {automations: ([{id: "auto-other", name: "sala: очередь агентов"},
        {id: "auto-satu", name: "satu-plus: очередь агентов"}]
        + (if $state == "missing" then [] else [{id: "auto-driver", name: "satu-plus: автопилот", enabled: ($state == "enabled")}] end))}}' \
        >"$FAKE/automations.json"
}
D0=$((T3 + 3600 * 13))
issues "$(mvp agent:mvp,agent:autopilot "$D0")"
driver_automation missing
check "$D0"
expect 1 "MVP #700: нет автоматизации драйвера.*«MVP» #700 «MVP: Магазин» стоит agent:autopilot.*«satu-plus: автопилот».*agent-queue init в основном чекауте $MAIN" \
    "an open MVP under the autopilot without the driver's automation: one notification naming agent-queue init"
marker autopilot-driver-700 present "the condition holds"
check $((D0 + 300))
expect 0 "" "same state: silent"
driver_automation disabled
check $((D0 + 600))
expect 0 "" "the automation is there now, but disabled: the same condition, no second notification"
marker autopilot-driver-700 present "… it holds"
driver_automation enabled
check $((D0 + 900))
expect 0 "" "the automation enabled: silent"
marker autopilot-driver-700 absent "the condition is cleared"
driver_automation disabled
check $((D0 + 1200))
expect 1 "MVP #700: автоматизация драйвера выключена.*orca automations edit auto-driver --enabled --json" \
    "disabled again: one notification, naming the command that enables it"
orca_down
check $((D0 + 1500))
expect 0 "" "Orca down: silent"
marker autopilot-driver-700 present "Orca down — the listing not read: the condition kept, not cleared"
orca_up
driver_automation enabled
printf '{"ok":false,"error":{"code":"runtime_unavailable","message":"busy"}}\n' >"$FAKE/automations.json"
check $((D0 + 1800))
marker autopilot-driver-700 present "orca automations list not ok: the condition kept"
printf '{"ok":true,"result":{"automations":null}}\n' >"$FAKE/automations.json"
check $((D0 + 2100))
expect 1 "Автоматизация очереди не найдена" "a listing without its list: the queue's automation counts it as none, as before"
marker autopilot-driver-700 present "… and the driver's condition is kept, never cleared by it"
driver_automation enabled
check $((D0 + 2400))
expect 0 "" "the listing again, the driver enabled: silent"
marker autopilot-driver-700 absent "the driver's condition cleared"
marker automation absent "… and the queue's"
issues "$(mvp agent:mvp,agent:autopilot,agent:blocked "$D0")"
driver_automation missing
check $((D0 + 2700))
expect 2 "MVP #700: " "a blocked MVP under the autopilot without the driver: stopped, and no driver — two notifications"
marker autopilot-driver-700 present "a blocked MVP issue needs the driver too (after the owner's remarks it goes on)"
issues "$(mvp agent:mvp,agent:autopilot "$D0" | jq -c '.state = "CLOSED"')"
check $((D0 + 3000))
marker autopilot-driver-700 absent "a closed MVP issue: the driver's condition cleared"
issues "$(mvp agent:mvp,agent:autopilot "$D0")"
check $((D0 + 3300))
expect 1 "нет автоматизации драйвера" "reopened, still no driver: notifies again"
issues "$(mvp agent:mvp "$D0")"
check $((D0 + 3600))
marker autopilot-driver-700 absent "the label removed: the condition cleared"
issues
check $((D0 + 3900))
expect 0 "" "no MVP issue, no driver: silent"
same "" "$(find "$STATE/active" -name 'autopilot-*' -printf '%f\n')" "no condition of the autopilot is left"
automation_present
issues
pulls

echo "# the kit: a copy outside the project, two projects side by side, the project's name in notifications"
if grep -qx -- '--app-name=satu-plus: очередь' "$FAKE/notify-apps"; then pass "notify-send --app-name names the project"; else
    fail "notify-send --app-name names the project ($(sort -u "$FAKE/notify-apps" | tr '\n' ';'))"; fi
COPY="$T/home/.local/share/agent-queue-kit/0123456789abcdef0123456789abcdef01234567"
mkdir -p "$COPY" "$T/home/.local/bin"
cp -r "$HERE/bin" "$HERE/lib" "$HERE/watchdog" "$COPY/"
ln -sfn "$COPY/bin/agent-queue" "$T/home/.local/bin/agent-queue"
# shop: a checkout whose directory is not its project's name, its own cache_dir and an automation name of its own; its
# queue (example/shop) differs from satu-plus's: one claimable issue, nothing in progress.
SHOP="$T/checkouts/shop-main"
mkdir -p "$T/checkouts"
# shellcheck disable=SC2088 # a literal ~, as the config holds it
project "$SHOP" shop "Магазин: агенты" "~/custom/shop-cache"
issues "$(issue 301 agent,agent:in-progress -60 25990)"
issue 401 agent 25800 | jq -s . >"$FAKE/issues-example_shop.json"
: >"$FAKE/gh.repos"
# watchdog_run <main checkout> AT: the installed copy through the link, as the systemd unit runs it, from /, with the
# default state directory.
watchdog_run() {
    local status=0
    (cd / && env -i HOME="$T/home" PATH="$T/bin:/usr/local/bin:/usr/bin:/bin" FAKE_DIR="$FAKE" LANG="${LANG:-C.UTF-8}" \
        WATCHDOG_NOW="$((BASE + $2))" "$T/home/.local/bin/agent-queue" watchdog "$1") 2>"$T/watchdog.err" || status=$?
    return "$status"
}
if watchdog_run "$MAIN" 26000 && watchdog_run "$SHOP" 26000; then
    pass "the installed copy (no .git) checks both projects from /"
else
    fail "the installed copy failed: $(cat "$T/watchdog.err")"
fi
SATU_LOG="$T/home/.cache/agent-queue-kit/satu-plus/watchdog/watchdog.log"
SHOP_LOG="$T/home/custom/shop-cache/watchdog/watchdog.log"
same 1 "$(grep -c ' проверка: ' "$SATU_LOG" 2>/dev/null || echo 0)" "satu-plus keeps its state in its own <cache_dir>/watchdog"
same 1 "$(grep -c ' проверка: ' "$SHOP_LOG" 2>/dev/null || echo 0)" "shop keeps its state in its cache_dir of the config (~/custom/shop-cache/watchdog)"
same "example/satu-plus example/shop" "$(sort -u "$FAKE/gh.repos" | tr '\n' ' ' | sed 's/ $//')" "each project's queue is read from its own repository"
same "доступная задача=нет в работе=#301" "$(grep -o 'доступная задача=[^ ]* в работе=[^ ]*' "$SATU_LOG" | tail -n 1)" "satu-plus sees its own queue"
same "доступная задача=есть в работе=нет" "$(grep -o 'доступная задача=[^ ]* в работе=[^ ]*' "$SHOP_LOG" | tail -n 1)" "shop sees its own queue"
expect 1 "«Магазин: агенты»" "shop's automation (its own name from the config) is missing: one notification naming it"
if grep -qx -- '--app-name=shop: очередь' "$FAKE/notify-apps"; then pass "shop's notification carries shop's name"; else
    fail "shop's notification carries shop's name ($(sort -u "$FAKE/notify-apps" | tr '\n' ';'))"; fi
git -C "$MAIN" worktree add -q "$T/satu-wt" -b side
status=0
(cd / && env -i HOME="$T/home" PATH="$T/bin:/usr/local/bin:/usr/bin:/bin" FAKE_DIR="$FAKE" bash "$AQ" watchdog "$T/satu-wt") \
    >/dev/null 2>"$T/watchdog.err" || status=$?
same 1 "$status" "a worktree path is refused: the watchdog takes the main checkout only"
status=0
(cd / && env -i HOME="$T/home" PATH="$T/bin:/usr/local/bin:/usr/bin:/bin" FAKE_DIR="$FAKE" bash "$AQ" watchdog) \
    >/dev/null 2>&1 || status=$?
same 1 "$status" "no path: usage, exit 1"
mkdir -p "$T/nonotify"
for tool in bash env readlink dirname cat git jq sed flock tar timeout mktemp rm tr date; do
    ln -s "$(command -v "$tool")" "$T/nonotify/$tool"
done
ln -s "$T/bin/gh" "$T/nonotify/gh"
status=0
(cd / && env -i HOME="$T/home" PATH="$T/nonotify" FAKE_DIR="$FAKE" bash "$AQ" watchdog "$MAIN") \
    >/dev/null 2>"$T/watchdog.err" || status=$?
if [ "$status" = 1 ] && grep -q 'missing tools: notify-send' "$T/watchdog.err"; then pass "no notify-send: exit 1 naming it"; else
    fail "no notify-send: exit $status, $(cat "$T/watchdog.err")"; fi

echo "# no Orca CLI: Orca counts as unreachable, and the system's orca (GNOME's screen reader) is never run"
mv "$SHIM" "$T/shim.away"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$FAKE_DIR/bare-orca"\n' >"$T/bin/orca"
chmod +x "$T/bin/orca"
issues "$(issue 501 agent,agent:in-progress -60 26990)"
status=0
(cd / && env -i HOME="$T/home" PATH="$T/bin:/usr/local/bin:/usr/bin:/bin" FAKE_DIR="$FAKE" LANG="${LANG:-C.UTF-8}" \
    WATCHDOG_STATE_DIR="$T/state-noshim" WATCHDOG_NOW="$((BASE + 27000))" bash "$AQ" watchdog "$MAIN") 2>"$T/watchdog.err" || status=$?
same 0 "$status" "no Orca CLI: the check runs ($(cat "$T/watchdog.err"))"
expect 1 "Orca недоступна" "no Orca CLI with an issue in progress: Orca unreachable, one notification"
same no "$([ -e "$FAKE/bare-orca" ] && echo yes || echo no)" "… and the orca found on PATH never ran"
rm "$T/bin/orca"
mv "$T/shim.away" "$SHIM"

echo "# a project moved to the Orca plugin (#81): has-work has no work for the kit, the watchdog is silent and clears its signals"
issues "$(issue 601 agent -3600)" "$(issue 602 agent,agent:in-progress -60 1)"
git clone -q "$MAIN.origin.git" "$T/mover"
(cd "$T/mover" && jq '.plugin = {queue: "plugin"}' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json \
    && git commit -qam "agent-queue: проект переведён на плагин Orca" && git push -q origin master)
has_work 1 "the config of origin/master says plugin.queue «plugin»: has-work exits 1, no work for the kit"
if grep -q 'moved to the Orca plugin Agent Queue' "$T/has-work.err"; then pass "… and says why"; else fail "… and says why ($(cat "$T/has-work.err"))"; fi
mkdir -p "$T/state-moved/active"
printf '%s\tОчередь стоит\n' "$BASE" >"$T/state-moved/active/claimable"
printf '%s\tОрка\n' "$BASE" >"$T/state-moved/active/orca"
SEEN_BEFORE="$(wc -l <"$FAKE/notifications")"
status=0
(cd / && env -i HOME="$T/home" PATH="$T/bin:/usr/local/bin:/usr/bin:/bin" FAKE_DIR="$FAKE" LANG="${LANG:-C.UTF-8}" \
    WATCHDOG_STATE_DIR="$T/state-moved" WATCHDOG_NOW="$((BASE + 40000))" bash "$AQ" watchdog "$MAIN") 2>"$T/watchdog.err" || status=$?
same 0 "$status" "moved: the check runs ($(cat "$T/watchdog.err" | head -n 3))"
same "$SEEN_BEFORE" "$(wc -l <"$FAKE/notifications")" "moved: a claimable issue and an issue silent for 11 hours notify nothing"
same "" "$(ls -A "$T/state-moved/active")" "moved: the signals of before are cleared"
if grep -q 'проект переведён на плагин Orca Agent Queue' "$T/state-moved/watchdog.log"; then pass "moved: the log says why the watchdog is silent"; else
    fail "moved: the log says why the watchdog is silent ($(tail -n 3 "$T/state-moved/watchdog.log" | tr '\n' ';'))"; fi
(cd "$T/mover" && git revert --no-edit HEAD >/dev/null && git push -q origin master)
has_work 0 "the move reverted on origin: has-work finds the claimable issue again"
SEEN="$(wc -l <"$FAKE/notifications")"

echo "# bookkeeping"
if [ ! -s "$FAKE/unexpected" ]; then
    pass "only read-only gh and orca calls were made"
else
    fail "unexpected calls: $(tr '\n' ';' <"$FAKE/unexpected")"
fi
if [ -s "$FAKE/gh.calls" ] && [ -s "$FAKE/orca.calls" ]; then
    pass "the fakes were used ($(wc -l <"$FAKE/gh.calls") gh and $(wc -l <"$FAKE/orca.calls") orca calls)"
else
    fail "the fakes were not called"
fi
if [ "$(grep -c ' проверка: ' "$STATE/watchdog.log")" -eq "$CHECKS" ]; then
    pass "the log has one check line per run ($CHECKS)"
else
    fail "the log has $(grep -c ' проверка: ' "$STATE/watchdog.log") check lines for $CHECKS runs"
fi
echo "# last lines of watchdog.log:"
tail -n 4 "$STATE/watchdog.log" | sed 's/^/#   /'

echo "# $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
