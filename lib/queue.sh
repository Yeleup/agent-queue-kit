#!/usr/bin/env bash
# The commands of the agent queue (GitHub issues, see skill/agent-queue/SKILL.md), independent of the orchestrator: all
# state lives in issue labels and comments, locks live in the shared git dir. Run through bin/agent-queue, which finds
# the project and passes its config (lib/config.sh) in AQ_* variables; <base> below is the config's base_branch and
# «the full test command» its tests.full.
#
#   setup-labels                      create the queue labels if they are missing
#   enqueue <title> [body-file|-]     create an issue in the queue (label `agent`), print its URL
#   enqueue-plan [--mvp <E> [--driver]] [--autopilot] <plan-file>
#                                     put an MVP plan (a JSON file, docs/autopilot.md) into the queue: the «MVP» issue
#                                     (label agent:mvp, with --autopilot also agent:autopilot, never `agent`; with --mvp
#                                     the open MVP issue #E instead), the plan's tasks in dependency order (queue issues
#                                     with «MVP: #E»; with the plan's part_of <N>, --mvp only, also «Часть #<N>»: the
#                                     parts of the split task #N of #E), every task in the MVP's checklist; print JSON
#                                     {mvp, mvp_created, autopilot, tasks, created, existing}; exit 4 when the plan or #E
#                                     is refused (nothing created, reasons on stderr) — also when #E has agent:autopilot
#                                     and the plan's keys new to #E would take it over the limit total of #E; with
#                                     --driver (the driver of the autopilot: `autopilot divide`, `autopilot acceptance …
#                                     fixes`) exit 5 when — read under
#                                     its lock before anything is created, and again right before each of its writes —
#                                     #E is not under the autopilot or has agent:blocked, or the part_of #N is not open
#                                     with agent:split and without agent:blocked: nothing more is created or changed,
#                                     the parts created before stay; after exit 5 or any other failure (exit 1) the same
#                                     command creates only what is missing
#   list                              show open queue issues with their state and open dependencies (waits:#N), a
#                                     deferral (deferred:<time>) and a hold by the limits of an MVP (held:<limit>)
#   has-work                          exit 0 if an issue can be claimed or an update of the main checkout was left
#                                     unfinished (sync-open; scheduler precheck), 1 if neither, 2 if the queue could not
#                                     be read (gh or jq failed); a task held by the limits of its MVP is no work
#   claim <owner> [issue]             claim the oldest claimable issue (or the given one), print JSON;
#                                     exit 3 when the queue is empty; a task held by the limits of its MVP is not taken,
#                                     nor one whose task agent is being launched (an open attempt of starter, below)
#   owner <issue> [wait-seconds]      who leads the issue according to its thread, print JSON
#                                     {owner,pending,previous,blocked,split,in_progress,events}; while `pending`
#                                     (a newer claim not yet confirmed or cancelled) wait up to wait-seconds; `blocked`
#                                     is true for agent:blocked and for agent:split (`split`: only agent:split)
#   confirm <owner> <issue> <starter> <worktree name> <instance>
#                                     the task agent <owner> takes the task over from the starting session <starter>
#                                     (SKILL.md step 1b): under the lock of claim, only while <starter> leads it (newest
#                                     ownership event, not pending, agent:in-progress, no agent:blocked or agent:split)
#                                     and only for the launch <starter> recorded for an attempt of its present claim
#                                     (starter … attempt and launched: this agent, worktree and Orca instance; waited for
#                                     up to AGENT_QUEUE_CONFIRM_WAIT_SECONDS, 300), the comment «🤖 Перехват подтверждён
#                                     (<owner>): агент задачи, …»; the same confirmation written already is success,
#                                     nothing written twice; prints the ownership with `confirmed`; exit 4 when not
#                                     confirmed (nothing posted)
#   starter <owner> <issue> takeover | cancel <it> [<instance>] | attempt | launched <attempt> <agent> <worktree name> <instance> | failed <attempt> <file|-> | block <file|->
#                                     the writes of the starting session <owner> that decide who leads the task and who
#                                     may be started (SKILL.md step 1), each under the lock of claim against the thread
#                                     read now (see cmd_starter); prints the ownership with `done`; exit 4 when the
#                                     thread says otherwise (nothing written but the outcome of an attempt)
#   worktree-setup --check | <worktree> <log>
#                                     the setup of a task's worktree: the command worktree_setup.run of the config, run by
#                                     the kit as it is (cmd_worktree_setup). --check: whether the config names one; with a
#                                     worktree runs it there synchronously, output into <log>; exit 3 when it failed, 4
#                                     when the key worktree_setup is missing or the worktree is not at a commit of
#                                     origin/<base>
#   finish <owner> <issue> <worktree> <comment-file>
#                                     the end of a merged task (SKILL.md step 8), the agent's last action in a process of
#                                     its own: only for the agent that leads the merged task and its confirmed Orca
#                                     instance, Orca removes the worktree (archive hook), then worktree_cleanup, then the
#                                     final comment with their outcome in safe words (raw output stays local); each stage
#                                     recorded, so that the same command goes on from it; print JSON (see cmd_finish);
#                                     exit 4 when it may not finish (nothing removed)
#   salvage <issue>                   save the work of the issue's worktrees before a takeover removes them,
#                                     print JSON (see cmd_salvage); needs only git, jq and tar
#   sync-main [<owner>]               fast-forward the main checkout's <base> to origin/<base> when safe, print JSON
#                                     {action,branch,old,new,migrations,composer,npm,front,image,steps,notes}; with the
#                                     owner of the merge lock it records the update and lists the after_merge steps
#                                     (see cmd_sync_main); exit 1 when <owner> does not hold the merge lock
#   after-merge-done <owner> <target SHA> [--failed <i>...]
#                                     close the record of the update once its steps ran (see cmd_after_merge_done)
#   sync-open                         the open record of an update as JSON {record, abandoned}; exit 3 when none
#   block <issue> <reason-file|->     hand the issue back to a human: label `agent:blocked` + comment (under the lock of
#                                     claim)
#   release <issue>                   drop `agent:in-progress` (after merge or when giving up quietly; under the lock of
#                                     claim)
#   merge-lock acquire <owner> [wait-seconds]   take (or refresh) the repository-wide merge lock;
#                                               exit 2 if someone else holds it after waiting (default 540 s)
#   merge-lock release <owner>                  release it
#   review-check <file> <expected SHA> [issue]  check a reviewer's review.json (the format of the skill before rule v10,
#                                     unused since; task #55 removes it; rules: REVIEW_JQ)
#                                     and print its verdict: `approve`, `changes` or `head-mismatch <HEAD SHA>`;
#                                     exit 3 when the file does not exist, 4 when it fails a check (reason on stderr);
#                                     a file that cannot be read, or a failing jq, is an error (exit 1)
#   test-result <SHA>                 print the latest full green run of the full test command for the commit as JSON
#                                     (the result file plus `file`); exit 4 when there is none (the runs found on stderr)
#   self-check <issue> [<file>]       without a file: the points of the task now as the skeleton of a self-check file
#                                     (JSON {issue, sha, section, points, picture}, SELF_CHECK_JQ); exit 4 when the task
#                                     has none (no «Готово, когда», for a task of an MVP plan no «Критерии приёмки»)
#                                     or its sections are not in the simple format the kit reads (a code block or HTML
#                                     in them, a heading of them not at the start of a line…: the reasons on stderr).
#                                     With a file: check it against the task now and the recorded full green run of its
#                                     SHA and print the section «Самопроверка» of the PR body; exit 4 with the problems
#                                     on stderr (SKILL.md step 5)
#   merge <owner> <issue> <tested SHA> <self-check file> <pr-body-file>
#                                     step 6 of SKILL.md: check, merge the PR, delete the branch, close the issue,
#                                     print JSON (see cmd_merge); exit 4 when a check refuses (nothing merged), 5 when
#                                     the PR is MERGED but not as the tested SHA into <base> (branch and issue kept)
#   autopilot task <issue>            whether the issue is under the autopilot (docs/autopilot.md, «Агент задачи под
#                                     автопилотом»): JSON {issue, mvp, autopilot, reason, part_of, attempts, packages,
#                                     packages_in_task, owner_only, takeovers, returns, history}; changes nothing
#   autopilot decide <issue> <question|package|review> <body-file|->
#                                     a decision of Fable: the comment «🤖 Решение по #<issue>: <kind>» with the body
#                                     in the decision log (the MVP issue) and in the issue, each once; JSON {issue, mvp,
#                                     posted, present}; exit 4 when the issue is not under the autopilot (nothing posted)
#   autopilot split <issue> <reason-file|->
#                                     hand the issue over to splitting: comment «🤖 Отдано на деление …» with the
#                                     reason + label agent:split instead of agent:in-progress; JSON {issue, mvp}; exit 4
#                                     when the issue is not under the autopilot, is a part of a split one or was started
#                                     anew twice (returns ≥ 2) — unchanged
#   autopilot defer <issue> [minutes]
#                                     defer the issue: comment «🤖 Отложено до <UTC time>» (in 60 minutes by default)
#                                     and drop agent:in-progress; JSON {issue, mvp, until}; exit 4 when the issue is
#                                     not under the autopilot (unchanged)
#   autopilot limits <mvp-issue>      the limits of the MVP issue (its block «Пределы автопилота») and its counts now:
#                                     JSON {mvp, title, state, created_at, autopilot, reason, blocked, limits, problem,
#                                     counts, tasks_in_progress, tasks_taken, last_closed, last_merged, reached, held}
#                                     (docs/autopilot.md, «Пределы и остановка»); changes nothing
#
# The commands of the driver of the autopilot — autopilot has-work, state, lease, step, parts, divide, summary, block and
# automation — and of the acceptance of an MVP — autopilot worktree, acceptance, accept and resume — are in
# lib/autopilot.sh, which this script sources; its header describes them.
#
# `agent-queue <command> -h|--help` (an argument equal to -h or --help, in any position) never reaches this script:
# bin/agent-queue prints the command's help from lib/help.sh, which starts with the synopsis above word for word
# (tests/help-check.sh), and runs nothing. A change of a command's arguments here changes its help there.
#
# Unless named above, exit 0 means success and any other an error (message on stderr, nothing usable on stdout).
# The coordinators' files live in the config's cache_dir (AGENT_QUEUE_CACHE_DIR overrides it; salvage writes there).
# Test results: the full test command writes one file per run to <cache_dir>/test-results/<SHA>/<start>-<random>.json
# (reference/test-result.sh: format, and when a run is full and green); a later run never replaces an earlier one. Format
# versions 2 and 3 count.
#
# Only open issues authored by the gh-authenticated user are queue items, and only that user's comments
# count as activity: other collaborators' issues and comments are ignored.
#
# An issue whose body has a line "Зависит от #N" (or "Depends on #N"; several numbers allowed, Markdown
# list, checkbox, quote and emphasis marks are ignored) is not claimable while any of those issues is open.
#
# Only the autopilot of an MVP writes these two, but claim and has-work read them for every issue: an issue with the
# label agent:split (handed over to splitting, `autopilot split`) is never claimable, like one with agent:blocked; an
# issue is deferred — not claimable — while the LAST comment of its author that starts with «🤖 Отложено до <time>»
# (`autopilot defer`; <time> in UTC as YYYY-MM-DDTHH:MM:SSZ) names a time still to come — the last of the whole thread,
# also beyond the first 100 comments that `gh issue list` gives (with_full_deferrals).
#
# A queued task under the autopilot of an MVP (one line «MVP: #E», #E with agent:mvp and agent:autopilot) is held —
# not claimable — while #E holds its new tasks: its limit in_progress or per_day is reached, or its limits block cannot
# be read (mvp_hold, the section «limits of an MVP» below). A stale one is a takeover and never held; every other issue
# is claimed as before, with no read more.
#
# Claims and the merge lock are serialised with flock in the git common dir: every coordinator must run
# on this machine against a checkout of this clone (the main checkout or one of its worktrees).
#
# Requires bash, git, gh (authenticated), jq, flock, tar; worktree-setup also timeout, finish also the Orca CLI (`orca`).
set -euo pipefail
# Command substitutions abort on errors too: a failed gh call must never read as an empty queue.
shopt -s inherit_errexit

LABEL_QUEUED=agent
LABEL_ACTIVE=agent:in-progress
LABEL_BLOCKED=agent:blocked
# Set by the autopilot only (autopilot split), created on first need.
LABEL_SPLIT=agent:split
STALE_HOURS="${AGENT_QUEUE_STALE_HOURS:-3}"
MERGE_LOCK_STALE_MINUTES="${AGENT_QUEUE_MERGE_LOCK_STALE_MINUTES:-60}"
# How long merge waits for `Closes #N` to close the issue before it closes it itself.
CLOSE_WAIT_SECONDS="${AGENT_QUEUE_CLOSE_WAIT_SECONDS:-10}"
# More open queue issues than this are not expected; beyond it oldest-first is not guaranteed.
ISSUE_LIMIT=1000

log() { printf '[agent-queue] %s\n' "$*" >&2; }
die() {
    log "ERROR: $*"
    exit 1
}

command="${1:-}"
# `autopilot has-work` answers like has-work: 2 for any failure (driver_has_work_failed, lib/autopilot.sh).
subcommand="${2:-}"
# EXIT trap of has-work until it has its answer: a failure anywhere before it (reading the config below, init_github,
# issue_states, claimable — gh, jq, the script itself) exits 2, not with the failed command's code, so the scheduler
# precheck and the watchdog never take a GitHub error for an empty queue.
has_work_failed() {
    local status=$?
    [ "$status" -ne 0 ] || return 0
    # A failed diagnostic (stderr closed or full) must not change the answer.
    log "ERROR: has-work could not read the queue (exit $status)." || :
    exit 2
}
# Exit codes of review-check, test-result, self-check, merge and enqueue-plan are answers. answer exits with one; the EXIT trap turns
# any other failure (gh, git or jq failed, whatever its code) into 1, so that an error never reads as «no file» or
# «refused».
ANSWER_CODE=""
answer() {
    ANSWER_CODE="$1"
    exit "$1"
}
# The snapshot of the self-check file self-check and merge check (cmd_self_check, cmd_merge), removed when the command
# ends, whatever its end.
CHECK_SNAPSHOT=""
answer_or_error() {
    local status=$?
    [ -z "$CHECK_SNAPSHOT" ] || rm -f -- "$CHECK_SNAPSHOT" "$CHECK_SNAPSHOT.pr" || :
    { [ "$status" -ne 0 ] && [ "$status" -ne 1 ] && [ "$status" != "$ANSWER_CODE" ]; } || return 0
    log "ERROR: $command failed (exit $status)." || :
    exit 1
}
# Until the config and the GitHub user are read every command has one rule: any failure is exit 1, exit 2 for has-work
# — never a code that a command uses as an answer (claim's 3, merge-lock's 2, merge's 4). Then each command's own trap
# takes over (right before the dispatch at the end).
startup_failed() {
    local status=$?
    [ "$status" -ne 0 ] || return 0
    if [ "$command" = has-work ] || { [ "$command" = autopilot ] && [ "$subcommand" = has-work ]; }; then
        log "ERROR: $command could not read the queue (exit $status)." || :
        exit 2
    fi
    log "ERROR: lib/queue.sh could not start: reading the project's config or the GitHub user failed (exit $status)." || :
    exit 1
}
trap startup_failed EXIT

# json_list <array name> <jq path> <JSON>: the strings of a JSON array into a bash array, NUL-separated so that each
# stays whole; a failing jq is an error, never an empty list.
json_list() {
    local -n json_list_out="$1"
    local tmp status=0
    tmp="$(mktemp)"
    jq -j "$2"' | .[] | . + "\u0000"' <<<"$3" >"$tmp" || status=$?
    if [ "$status" -ne 0 ]; then
        rm -f "$tmp"
        die "Could not read $2 (jq exit $status)."
    fi
    # shellcheck disable=SC2034 # json_list_out is a nameref: this sets the caller's array
    mapfile -d '' -t json_list_out <"$tmp"
    rm -f "$tmp"
}

# The project, from bin/agent-queue (AGENT_QUEUE_CACHE_DIR is already applied to AQ_CACHE_DIR).
[ -n "${AQ_RESOLVED:-}" ] || die "Run the queue commands through bin/agent-queue: it reads the project's config."
REPO="$AQ_REPO"
BASE="$AQ_BASE_BRANCH"
CACHE_DIR="$AQ_CACHE_DIR"
TESTS_FULL="$AQ_TESTS_FULL"
RECORDER="$AQ_RECORDER"

common_dir() { git rev-parse --path-format=absolute --git-common-dir; }

OWNER=""
init_github() {
    [ -n "$OWNER" ] || OWNER="$(gh api user --jq .login)"
}

branch_for() { printf 'agent/issue-%s\n' "$1"; }

require_issue_number() {
    [[ "${1:-}" =~ ^[0-9]+$ ]] || die "Issue number expected, got '${1:-}'."
}

# jq definitions of the lines of a body that the autopilot reads (formats: docs/autopilot.md), with Markdown decoration
# ignored as in deps; shared by JQ_DEFS and AUTOPILOT_JQ:
#   mvp_refs   the numbers of the lines «MVP: #<E>» (a task of the MVP issue #E, enqueue-plan writes it)
#   mvp_ref    the one MVP of a body (.body of an issue): its number when the body has exactly one such line, else null —
#              the task is under the autopilot of #E only then (`autopilot task`), and only then do its MVP's limits hold
#   part_refs  the numbers of the lines «Часть #<N>» (a part of the split issue #N, the driver of the autopilot writes it)
MVP_LINES_JQ='
def ap_lines: (. // "") | split("\n") | map(sub("\r$"; "") | gsub("[*_`]"; "") | sub("^[\\s>#]*"; "")
    | sub("^([-+]|[0-9]+[.)])\\s+"; "") | sub("^\\[[ xX]\\]\\s*"; ""));
def mvp_refs: [ap_lines[] | capture("^MVP:\\s*#(?<n>[0-9]+)\\s*$") | .n | tonumber] | unique;
def mvp_ref: (.body | mvp_refs) as $r | if ($r | length) == 1 then $r[0] else null end;
def part_refs: [ap_lines[] | capture("^Часть\\s+#(?<n>[0-9]+)\\s*$") | .n | tonumber] | unique;
'

# jq definitions for one issue object (number, createdAt, author, comments, labels, body), run by the system
# jq so that tests and production use one regex engine. Arguments: $blocked, $split, $active, $stale_seconds, $states.
#   deferred_until  the time of the last comment of the author that starts with «🤖 Отложено до <time>» (autopilot
#             defer), null when there is none; read from .full_deferrals when the issue has it (with_full_deferrals:
#             the deferrals of the whole thread of an issue whose list answer may be cut), from .comments otherwise
#   qstate    queued | stale (in progress, no author comment for STALE_HOURS) | active | blocked | split (handed over
#             to splitting) | deferred (not in progress, deferred_until still to come)
#   deps      numbers from dependency lines; Markdown decoration is ignored, so "- [ ] **Зависит от:** #17",
#             "1. Depends on #17" and ".../issues/17" count, "Не зависит от #17" and "Связано с #17" do not
#   waits     "#N" for every dependency that is open, "#N?" for one that is not an issue of this repository
#             (held until the line is fixed); the issue itself is never its own dependency
#   row       "<number>\t<qstate>\t<MVP>\t<waits>": <MVP> is mvp_ref, «-» for none (a tab-separated field is never empty
#             before the last: `read` would merge it with the next)
JQ_DEFS="$MVP_LINES_JQ"'
def deferred_until:
    (.author.login) as $author
    | [(.full_deferrals // .comments)[]? | select(.author.login == $author) | (.body // "")
        | capture("^🤖 Отложено до (?<at>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z)") | .at] | last;
def deferred: deferred_until as $at | $at != null and ($at | fromdateiso8601) > now;
def qstate:
    ([.labels[].name]) as $names
    | (.author.login) as $author
    | ([.comments[]? | select(.author.login == $author) | .createdAt] + [.createdAt] | max | fromdateiso8601) as $active_at
    | if ($names | index($blocked)) then "blocked"
      elif ($names | index($split)) then "split"
      elif ($names | index($active)) then (if $active_at < (now - $stale_seconds) then "stale" else "active" end)
      elif deferred then "deferred"
      else "queued" end;
def deps:
    [(.body // "") | split("\n")[]
        | sub("\r$"; "") | gsub("[*_`]"; "")
        | sub("^[\\s>#]*"; "") | sub("^([-+]|[0-9]+[.)])\\s+"; "") | sub("^\\[[ xX]\\]\\s*"; "")
        | select(test("^(Зависит|зависит|Depends|depends) (от|on)([\\s:#]|$)"))
        | scan("(?:#|/issues/)([0-9]+)")[] | tonumber] | unique;
def waits:
    .number as $self
    | [deps[] | select(. != $self) | tostring as $d
        | ($states[$d] // "MISSING") as $st
        | if $st == "OPEN" then "#" + $d elif $st == "MISSING" then "#" + $d + "?" else empty end];
def row: (qstate) as $s | (waits) as $w | "\(.number)\t\($s)\t\(mvp_ref // "-")\t\($w | join(","))";
'

# {"<number>": "OPEN|CLOSED"} for every issue and pull request of the repository: dependency targets need not
# be queue issues, and PRs share the issue number sequence (a merged or closed PR counts as CLOSED).
# The lists stop at ISSUE_LIMIT, newest first: a dependency of an open queue issue that is older than that is read on
# its own (dependency_state), so that a long history never turns a closed dependency into «#N?» for good.
issue_states() {
    local issues prs states queue wanted number state
    issues="$(gh issue list -R "$REPO" --state all --limit "$ISSUE_LIMIT" --json number,state \
        --jq 'map({key: (.number | tostring), value: .state}) | from_entries')"
    prs="$(gh pr list -R "$REPO" --state all --limit "$ISSUE_LIMIT" --json number,state \
        --jq 'map({key: (.number | tostring), value: (if .state == "OPEN" then "OPEN" else "CLOSED" end)}) | from_entries')"
    states="$(jq -cn --argjson issues "$issues" --argjson prs "$prs" '$prs + $issues')"
    queue="$(gh issue list -R "$REPO" --state open --label "$LABEL_QUEUED" --limit "$ISSUE_LIMIT" --json number,body)"
    wanted="$(queue_jq "$states" '[.[] | deps[]] | unique | map(tostring) | .[]' <<<"$queue")"
    for number in $wanted; do
        [ "$(jq -r --arg n "$number" 'has($n)' <<<"$states")" = false ] || continue
        state="$(dependency_state "$number")"
        [ -z "$state" ] || states="$(jq -c --arg n "$number" --arg s "$state" '. + {($n): $s}' <<<"$states")"
    done
    printf '%s\n' "$states"
}

# dependency_state N: OPEN or CLOSED for issue or pull request N of the repository, nothing when there is none (404);
# any other failure is an error, never «missing».
dependency_state() {
    local err state status=0
    err="$(mktemp)"
    state="$(gh api "repos/$REPO/issues/$1" --jq '.state | ascii_upcase' 2>"$err")" || status=$?
    if [ "$status" -ne 0 ]; then
        if grep -q 'HTTP 404' "$err"; then
            rm -f "$err"
            return 0
        fi
        rm -f "$err"
        die "gh api repos/$REPO/issues/$1 failed (exit $status)."
    fi
    rm -f "$err"
    printf '%s\n' "$state"
}

# queue_jq <states> <program> [jq options...]: jq PROGRAM over issue JSON on stdin, with the definitions above; STATES is
# issue_states output.
queue_jq() {
    local states="$1" program="$2"
    jq -r "${@:3}" --arg blocked "$LABEL_BLOCKED" --arg split "$LABEL_SPLIT" --arg active "$LABEL_ACTIVE" \
        --argjson stale_seconds "$((STALE_HOURS * 3600))" --argjson states "$states" "$JQ_DEFS $program"
}

# `gh issue list --json comments` gives at most the first LIST_COMMENTS comments of an issue (gh 2.98 asks GraphQL for
# comments(first: 100) and reads no further page; `gh issue view --json comments` reads them all). The last deferral of an
# issue with that many may lie beyond them: with_full_deferrals reads it from the whole thread.
LIST_COMMENTS=100

# with_full_deferrals: the JSON array of a `gh issue list` answer (number, comments, …) from stdin to stdout, every issue
# with LIST_COMMENTS comments or more given .full_deferrals — the comments of its whole thread that start with «🤖 Отложено
# до », oldest first, as {author: {login}, body} (REST, read to the last page). deferred_until reads them instead of
# .comments; the rest of qstate (the last activity of «stale») reads .comments as before. One more read per such issue
# and none for the others: has-work runs every few minutes for every project. Any failure — a page included — is an
# error (exit 1), never a thread without a deferral. Called where errexit may be off (`queue_rows … || return 1`), so
# every step is checked.
with_full_deferrals() {
    local list numbers number deferrals
    list="$(cat)" || die "Could not read the list of issues."
    numbers="$(jq -r --argjson page "$LIST_COMMENTS" '.[] | select((.comments // []) | length >= $page) | .number' <<<"$list")" \
        || die "Could not read the list of issues (jq failed)."
    for number in $numbers; do
        deferrals="$(gh api "repos/$REPO/issues/$number/comments?per_page=100" --paginate \
            --jq '.[] | select((.body // "") | startswith("🤖 Отложено до ")) | {author: {login: .user.login}, body}' \
            | jq -c -s .)" || die "Could not read the comments of #$number (gh api failed)."
        list="$(printf '%s\n%s\n' "$list" "$deferrals" \
            | jq -c -s --argjson n "$number" '.[1] as $d | .[0] | map(if .number == $n then .full_deferrals = $d else . end)')" \
            || die "Could not add the deferrals of #$number (jq failed)."
    done
    printf '%s\n' "$list"
}

# Queue issues as "<number>\t<qstate>\t<waits>", oldest first (search index: may lag a few seconds).
queue_rows() {
    local issues
    issues="$(gh issue list -R "$REPO" --state open --label "$LABEL_QUEUED" --author "$OWNER" --limit "$ISSUE_LIMIT" \
        --json number,createdAt,author,comments,labels,body)" || return 1
    issues="$(with_full_deferrals <<<"$issues")" || return 1
    queue_jq "$1" 'sort_by(.createdAt) | .[] | row' <<<"$issues"
}

# The queue issues a coordinator could take, oldest first, as "<number>\t<qstate>\t<MVP>" (<MVP>: mvp_ref, «-» for
# none); ones waiting for a dependency are logged. The limits of an MVP under the autopilot are not applied here: the
# caller does it (mvp_hold), in its own shell, where the reads of an MVP are kept for the next task of the same MVP.
claimable() {
    local rows number state mvp waits
    rows="$(queue_rows "$1")" || return 1
    while IFS=$'\t' read -r number state mvp waits; do
        case "$state" in queued | stale) ;; *) continue ;; esac
        if [ -n "$waits" ]; then
            log "Issue #$number waits for $waits."
            continue
        fi
        printf '%s\t%s\t%s\n' "$number" "$state" "$mvp"
    done <<<"$rows"
}

# "<number>\t<qstate>\t<MVP>" if the issue is claimable right now, nothing otherwise (the limits of its MVP aside, as in
# claimable). Reads the issue directly, not through the search index, which lags a few seconds behind label changes.
# Any gh failure aborts.
verify_claimable() {
    local line number state mvp waits
    line="$(gh issue view "$1" -R "$REPO" --json number,state,createdAt,author,comments,labels,body \
        | queue_jq "$2" "select(.state == \"OPEN\" and .author.login == \"$OWNER\")
            | select([.labels[].name] | index(\"$LABEL_QUEUED\")) | row")" || return 1
    [ -n "$line" ] || return 0
    IFS=$'\t' read -r number state mvp waits <<<"$line"
    case "$state" in queued | stale) ;; *) return 0 ;; esac
    if [ -n "$waits" ]; then
        log "Issue #$number waits for $waits."
        return 0
    fi
    printf '%s\t%s\t%s\n' "$number" "$state" "$mvp"
}

cmd_setup_labels() {
    gh label create "$LABEL_QUEUED" -R "$REPO" --color 1d76db --description 'Очередь агентов: задача ждёт координатора' --force >/dev/null
    gh label create "$LABEL_ACTIVE" -R "$REPO" --color fbca04 --description 'Очередь агентов: задача в работе у координатора' --force >/dev/null
    gh label create "$LABEL_BLOCKED" -R "$REPO" --color d93f0b --description 'Очередь агентов: нужен человек (вопрос в комментарии)' --force >/dev/null
    log "Labels ready in $REPO: $LABEL_QUEUED, $LABEL_ACTIVE, $LABEL_BLOCKED."
}

cmd_enqueue() {
    local title="${1:-}" body="${2:-}" body_file
    [ -n "$title" ] || die "usage: agent-queue enqueue <title> [body-file|-]"
    body_file="$(mktemp)"
    trap 'rm -f "$body_file"' RETURN
    if [ "$body" = - ]; then
        cat >"$body_file"
    elif [ -n "$body" ]; then
        cp "$body" "$body_file"
    fi
    # Labels first, then exactly one create request: retrying a create could duplicate the issue.
    if [ -z "$(gh label list -R "$REPO" --search "$LABEL_QUEUED" --json name --jq ".[] | select(.name == \"$LABEL_QUEUED\") | .name")" ]; then
        cmd_setup_labels
    fi
    gh issue create -R "$REPO" --title "$title" --body-file "$body_file" --label "$LABEL_QUEUED"
}

# --- enqueue-plan: an MVP plan into the queue in one call (docs/autopilot.md) ----------------------------------------
LABEL_MVP=agent:mvp
LABEL_AUTOPILOT=agent:autopilot
# The limits of the autopilot when the plan names none: MVP tasks in progress at once and claimed per day. The total
# (parts of split tasks and fixes after acceptance included) defaults to the number of the plan's tasks × 1.5, rounded
# up.
MVP_IN_PROGRESS=3
MVP_PER_DAY=20
# Every body stays below GitHub's limit of 65536 characters.
BODY_MAX=60000

# jq definitions of enqueue-plan, run after JQ_DEFS (deps: a line of a task's text that the queue would read as a
# dependency is refused). The machine-readable parts of the bodies, described in docs/autopilot.md for the later tasks
# of the autopilot:
#   «MVP» issue  first line <!-- agent-queue:mvp plan=<id> -->, <id> the first 16 hex digits of
#                `git hash-object` of the plan's title (a re-run finds the issue by it);
#                the checklist between the lines <!-- agent-queue:checklist --> and <!-- /agent-queue:checklist -->:
#                lines «### Этап <S>» and items «- [ ] #<N> <title> <!-- agent-queue:item key=<key> -->» ([x] kept as
#                it is; a task not created yet: «- [ ] <title> — ещё не в очереди <!-- agent-queue:item key=<key> -->»);
#                the limits between <!-- agent-queue:limits --> and <!-- /agent-queue:limits -->: lines
#                «- `in_progress`: <n> …», «- `per_day`: <n> …», «- `total`: <n> …»
#   plan task    first line <!-- agent-queue:mvp-task mvp=<E> key=<key> stage=<S> -->, then «MVP: #<E>», for a part
#                of a split task (the plan's part_of, --mvp only) «Часть #<N>» and, with dependencies, «Зависит от #<N>,
#                #<M>» (real numbers, never #<E>: the MVP issue stays open until the acceptance and would hold every task)
PLAN_JQ='
def plan_lines: split("\n") | map(sub("\r$"; ""));
def ctrl_free($multi): explode | all(.[]; (. >= 32 and . != 127) or . == 9 or ($multi and (. == 10 or . == 13)));
def line_ok: type == "string" and test("\\S") and ctrl_free(false);
def text_ok: type == "string" and test("\\S") and ctrl_free(true);
def key_ok: type == "string" and test("\\A[a-z0-9]+(-[a-z0-9]+)*\\z") and length <= 40;
def count_ok: type == "number" and . == floor and . >= 1 and . <= 100000;
def title_ok: line_ok and length <= 251 and (contains("<!--") | not);
# What the parsers would misread in a text of the plan: a marker anywhere; in the text of a task (a queue issue) also a
# dependency line, a line «MVP: #N» and a line «Часть #N».
def marker_problem: select(test("<!--\\s*/?agent-queue:")) | "holds a marker of agent-queue («<!-- agent-queue:…»)";
def text_problem:
    if test("<!--\\s*/?agent-queue:") then marker_problem
    elif ({body: .} | deps | length) > 0 then "has a dependency line («Зависит от #N»): dependencies go into depends_on only"
    elif any(plan_lines[] | gsub("[*_`]"; "") | sub("^[\\s>#]*"; "") | sub("^([-+]|[0-9]+[.)])\\s+"; "")
            | sub("^\\[[ xX]\\]\\s*"; ""); test("^MVP:\\s*#")) then "has a line «MVP: #…»: enqueue-plan writes it itself"
    elif any(plan_lines[] | gsub("[*_`]"; "") | sub("^[\\s>#]*"; "") | sub("^([-+]|[0-9]+[.)])\\s+"; "")
            | sub("^\\[[ xX]\\]\\s*"; ""); test("^Часть\\s+#")) then "has a line «Часть #…»: enqueue-plan writes it itself from part_of"
    else empty end;
# One cycle among tasks that wait for each other ($left: [{key, deps}], each with a dependency among them), as
# «a → b → a» (a waits for b, b for a): follow the first such dependency until a key comes again.
def cycle_of($left):
    ($left | map({key: .key, value: [.deps[] as $d | select(any($left[]; .key == $d)) | $d][0]}) | from_entries) as $next
    | [$left[0].key]
    | until(.[-1] as $last | .[:-1] | index([$last]) != null; . + [$next[.[-1]]])
    | .[-1] as $last | .[(.[:-1] | index([$last])):] | join(" → ");
# The keys of the tasks in dependency order (plan order among the ready ones); an error names a cycle.
def topo:
    [.[].key] as $keys
    | [.[] | {key, deps: ([(.depends_on // [])[] | select(. as $d | $keys | index([$d]) != null)] | unique)}]
    | {order: [], left: .}
    | until(.left == [];
        .order as $order
        | ([.left[] | select(all(.deps[]; . as $d | $order | index([$d]) != null))] | first) as $next
        | if $next == null then error("the dependencies form a cycle: \(cycle_of(.left))")
          else .order += [$next.key] | .left |= map(select(.key != $next.key)) end)
    | .order;
def task_errors($w):
    if type != "object" then ["\($w): an object expected"]
    else
        [(keys_unsorted - ["key", "title", "what", "acceptance", "packages", "depends_on", "stage"])[] | "\($w): unknown field \(tojson)"]
        + (if .key | key_ok then [] else ["\($w): key: lowercase Latin letters and digits, single hyphens between them, at most 40 characters (auth, orders-list) expected, got \(.key | tojson)"] end)
        + (if .title | title_ok then [] else ["\($w): title: one non-empty line of at most 251 characters without «<!--» expected"] end)
        + (if .what | text_ok then [] else ["\($w): what: a non-empty text expected (everything the task needs from the spec and the mock-up)"] end)
        + (if (.acceptance | type) == "array" and (.acceptance | length) > 0 and all(.acceptance[]; line_ok) then [] else ["\($w): acceptance: a non-empty array of non-empty lines expected"] end)
        + (if (.packages // [] | type) == "array" and all(.packages // [] | .[]; line_ok and test("\\A[^\\s`]+\\z")) then [] else ["\($w): packages: an array of package names without spaces or backquotes expected"] end)
        + (if (.depends_on // [] | type) == "array" and all(.depends_on // [] | .[]; key_ok) then [] else ["\($w): depends_on: an array of task keys expected"] end)
        + (if .stage | count_ok then [] else ["\($w): stage: a positive integer expected"] end)
        + [(["title", .title], ["what", .what], (.acceptance | if type == "array" then .[] else empty end | ["acceptance", .]))
            | select(.[1] | type == "string") | .[0] as $field | .[1] | text_problem | "\($w): \($field) \(.)"]
    end;
def limits_errors:
    if . == null then []
    elif type != "object" then ["limits: an object expected"]
    else [(keys_unsorted - ["in_progress", "per_day", "total"])[] | "limits: unknown field \(tojson)"]
        + [to_entries[] | select(.key == "in_progress" or .key == "per_day" or .key == "total") | select(.value | count_ok | not)
            | "limits.\(.key): a positive integer expected"]
    end;
def plan_errors($with_mvp; $mvp; $known):
    if type != "object" then ["the plan is not a JSON object"]
    else
        (if $with_mvp then ["tasks", "part_of"] else ["title", "acceptance", "owner_only", "limits", "tasks"] end) as $fields
        | [(keys_unsorted - $fields - (if $with_mvp then [] else ["part_of"] end))[] | "unknown field \(tojson) of the plan\(if $with_mvp then " (with --mvp the plan holds tasks only, and part_of for the parts of a split task: #\($mvp) keeps its own title, criteria, list and limits)" else "" end)"]
        + (if has("part_of") and ($with_mvp | not) then ["part_of: the parts of a split task go into an existing MVP issue only (--mvp <E>)"]
           elif has("part_of") and (.part_of | count_ok | not) then ["part_of: the number of the split task (a positive integer) expected"]
           else [] end)
        + (if $with_mvp then [] else
            (if .title | title_ok then [] else ["title: one non-empty line of at most 251 characters without «<!--» expected"] end)
            + (if .acceptance | text_ok then [] else ["acceptance: the acceptance criteria of the MVP as a non-empty text expected"] end)
            + (if (.owner_only | type) == "array" and all(.owner_only[]; line_ok) then [] else ["owner_only: an array of lines expected (what only the owner does: accounts, keys, payment, domain, access to external services)"] end)
            + (.limits | limits_errors)
            + (if (.limits | type) == "object" and (.limits.total | count_ok) and (.tasks | type) == "array" and .limits.total < (.tasks | length)
                then ["limits.total \(.limits.total) is below the \(.tasks | length) tasks of the plan"] else [] end)
            + [(["title", .title], ["acceptance", .acceptance], (.owner_only | if type == "array" then .[] else empty end | ["owner_only", .]))
                | select(.[1] | type == "string") | .[0] as $field | .[1] | marker_problem | "\($field) \(.)"]
          end)
        + (if (.tasks | type) != "array" or (.tasks | length) == 0 then ["tasks: a non-empty array expected"]
           else
             [.tasks | to_entries[] | .key as $i | .value
                | task_errors("tasks[\($i)]\(if type == "object" and (.key | key_ok) then " «\(.key)»" else "" end)")[]]
             + [[.tasks[] | objects | .key | select(key_ok)] | group_by(.)[] | select(length > 1) | "key «\(.[0])» names \(length) tasks of the plan"]
             + (([.tasks[] | objects | .key | select(key_ok)] + $known) as $all
                | [.tasks[] | objects | select(.key | key_ok) | .key as $k
                    | (.depends_on | if type == "array" then .[] else empty end) | select(key_ok) | select(. as $d | $all | index([$d]) == null)
                    | "task «\($k)»: dependency «\(.)» is not a task of the plan\(if $with_mvp then " nor of MVP #\($mvp)" else "" end)"])
           end)
    end;
def task_body($mvp; $deps; $part):
    "<!-- agent-queue:mvp-task mvp=\($mvp) key=\(.key) stage=\(.stage) -->\n"
    + "MVP: #\($mvp)\n"
    + (if $part == null then "" else "Часть #\($part)\n" end)
    + (if ($deps | length) > 0 then "Зависит от \($deps | map("#\(.)") | join(", "))\n" else "" end)
    + "\n## Что сделать\n\n\(.what | sub("\\s+$"; ""))\n"
    + "\n## Критерии приёмки\n\n\(.acceptance | map("- \(.)") | join("\n"))\n"
    + "\n## Пакеты\n\n"
    + (if (.packages // []) == [] then "Новых пакетов задача не ставит." else "Задача ставит пакеты: \(.packages | map("`\(.)`") | join(", "))." end)
    + " Другой пакет — только по решению Fable, записанному в журнал решений задачи «MVP» #\($mvp) (комментарий «🤖 Решение по #N»).\n"
    + "\nЭтап \(.stage) плана MVP #\($mvp), ключ `\(.key)`.\n";
def item_line($check; $number; $title; $key):
    "- [\($check)] \(if $number == null then "\($title) — ещё не в очереди" else "#\($number) \($title)" end) <!-- agent-queue:item key=\($key) -->";
def checklist_lines($items):
    ["<!-- agent-queue:checklist -->"]
    + [$items | group_by(.stage)[] | (if .[0].stage == null then [] else ["### Этап \(.[0].stage)"] end) + map(.line) | .[]]
    + ["<!-- /agent-queue:checklist -->"];
def plan_limits($in_progress; $per_day):
    {in_progress: (.limits.in_progress // $in_progress), per_day: (.limits.per_day // $per_day),
     total: (.limits.total // ((((.tasks | length) * 3 + 1) / 2) | floor))};
def mvp_body($id; $docs; $limits; $entries):
    ["<!-- agent-queue:mvp plan=\($id) -->",
     "Задача «MVP» автопилота (agent-queue-kit, docs/autopilot.md). Координаторы её не берут: у неё нет метки `agent`. Задачи MVP — обычные задачи очереди со строкой «MVP: #» и номером этой задачи.",
     "", "## Документы", "",
     "ТЗ, план, макет и решения — в [docs/mvp/](\($docs)) базовой ветки.",
     "", "## Критерии приёмки MVP", "",
     (.acceptance | sub("\\s+$"; "")),
     "", "## Только владелец", "",
     (if .owner_only == [] then "Ничего." else .owner_only | map("- \(.)") | join("\n") end),
     "", "## Задачи по этапам", ""]
    + checklist_lines($entries | map({stage, line: item_line(" "; .number; .title; .key)}))
    + ["", "## Пределы автопилота", "",
       "<!-- agent-queue:limits -->",
       "- `in_progress`: \($limits.in_progress) — задач MVP в работе одновременно",
       "- `per_day`: \($limits.per_day) — задач MVP, взятых в работу за сутки",
       "- `total`: \($limits.total) — всего задач MVP, с частями после деления и исправлениями после приёмки",
       "<!-- /agent-queue:limits -->",
       "", "## Журнал решений", "",
       "Решения автопилота — комментарии «🤖 Решение по #N» в этой задаче: их пишут координаторы и драйвер автопилота."]
    | join("\n") + "\n";
# The problems of a plan, one per line: its fields, then (only when they are right) a cycle and the sizes of the bodies
# (a new MVP issue is checked as it is created, every task «not queued yet», and with the longest numbers; an existing
# one by cmd_enqueue_plan, with mvp_update).
def plan_problems($with_mvp; $mvp; $known; $max; $in_progress; $per_day; $docs):
    plan_errors($with_mvp; $mvp; $known) as $errors
    | if $errors != [] then $errors[]
      else
        (try (.tasks | topo | empty) catch .),
        (.part_of as $part | .tasks[] | select((task_body(999999999; [(.depends_on // [])[] | 999999999]; if $part == null then null else 999999999 end) | length) > $max)
            | "task «\(.key)»: its issue body would be longer than \($max) characters"),
        (if $with_mvp then empty
         else . as $plan
            | select(any((null, 999999999) as $n | $plan | mvp_body("0000000000000000"; $docs; plan_limits($in_progress; $per_day);
                [.tasks[] | {key, stage, title, number: $n}]) | length; . > $max))
            | "the body of the MVP issue would be longer than \($max) characters"
         end)
      end;
# The checklist of an MVP body as {before, items: [{key, stage, number, check, line}], after}; null when its markers are
# missing, repeated or in the wrong order.
def checklist_parse:
    plan_lines as $l
    | [$l | to_entries[] | select(.value | test("^<!-- agent-queue:checklist -->\\s*$")) | .key] as $s
    | [$l | to_entries[] | select(.value | test("^<!-- /agent-queue:checklist -->\\s*$")) | .key] as $e
    | if ($s | length) != 1 or ($e | length) != 1 or $s[0] > $e[0] then null
      else {before: $l[:$s[0]], after: $l[$e[0] + 1:],
            items: (reduce $l[$s[0] + 1:$e[0]][] as $line ({stage: null, items: []};
                if ($line | test("^### Этап [0-9]+\\s*$")) then .stage = ($line | capture("(?<n>[0-9]+)") | .n | tonumber)
                else ([$line | capture("^- \\[(?<check>[ xX])\\] (?<text>.*) <!-- agent-queue:item key=(?<key>[a-z0-9]+(?:-[a-z0-9]+)*) -->\\s*$")] | first) as $m
                    | if $m == null then .
                      else .items += [{key: $m.key, stage: .stage, check: $m.check, line: $line,
                            number: ([$m.text | capture("^#(?<n>[0-9]+)(?: |$)") | .n | tonumber] | first)}] end
                end) | .items)}
      end;
# The MVP body with every entry ({key, stage, number, title}) in its checklist: an item that is there stays as it is
# (a tick included) and gets its number once the task exists; a new one goes to the end of its stage.
def checklist_update($entries):
    checklist_parse as $c
    | if $c == null then error("the checklist markers are broken") else . end
    | (reduce $entries[] as $e ($c.items;
        (map(.key) | index($e.key)) as $i
        | if $i == null then . + [{key: $e.key, stage: $e.stage, line: item_line(" "; $e.number; $e.title; $e.key)}]
          elif .[$i].number == null and $e.number != null then .[$i] |= (.number = $e.number | .line = item_line(.check; $e.number; $e.title; $e.key))
          else . end)) as $items
    | $c.before + checklist_lines($items) + $c.after | join("\n");
# Over a plan: the entries of its MVP checklist — the plan tasks in dependency order with their numbers (null when not
# created), then the other tasks of the MVP ($others) by number.
def plan_entries($numbers; $others):
    (.tasks | topo) as $order
    | [$order[] as $k | .tasks[] | select(.key == $k) | {key, stage, title, number: $numbers[$k]}]
      + [$others[] | select(.key as $k | $order | index([$k]) == null) | {key, stage, title, number}];
# Over [plan, others, MVP issue as `gh api` JSON]: its body with every task of the plan ($numbers: the issue of each
# key, a key without one is «not queued yet») and of the MVP in the checklist, as {changed, body, length}.
def mvp_update($numbers):
    .[0] as $plan | .[1] as $others | (.[2].body // "") as $b
    | ($b | checklist_update($plan | plan_entries($numbers; $others))) as $new
    | {changed: ($new != $b), body: $new, length: ($new | length)};
# Over part_of #$n of a plan ($t: that issue as `gh api` JSON), the plan and the tasks of MVP #$mvp ($others): why
# part_of is refused — #$n is no task of #$mvp, or a part itself (a part is never split again), or a key of the plan names
# a task of #$mvp that is no part of #$n (it would read as created, and the part would be left out) — nothing when it is
# not.
def part_problem($t; $plan; $others; $n; $mvp; $owner):
    if ($t | has("pull_request")) then "part_of: #\($n) is a pull request, not a task of MVP #\($mvp)"
    elif $t.user.login != $owner then "part_of: #\($n) was not opened by \($owner): not a task of MVP #\($mvp)"
    elif ($t | mvp_ref) != $mvp then "part_of: #\($n) is not a task of MVP #\($mvp): its body has no one line «MVP: #\($mvp)»"
    elif ($t.body | part_refs) != [] then "part_of: #\($n) is itself a part of the split task #\($t.body | part_refs | first): a part is never split again"
    else ($plan.tasks[].key as $k | $others[] | select(.key == $k and .part_of != $n)
        | "task «\(.key)»: the key names #\(.number) of MVP #\($mvp), which is not a part of #\($n)") end;
# Over an issue of `gh api repos/<repo>/issues/<n>`: why it is not an open MVP issue of enqueue-plan, nothing when it is.
def mvp_problem($n; $owner; $label):
    if has("pull_request") then "#\($n) is a pull request, not an MVP issue"
    elif .state != "open" then "#\($n) is closed: a closed MVP issue takes no tasks"
    elif .user.login != $owner then "#\($n) was not opened by \($owner): not an MVP issue of the queue"
    elif ([.labels[]?.name] | index($label)) == null then "#\($n) has no label \($label): not an MVP issue of enqueue-plan"
    elif ((.body // "") | test("<!-- agent-queue:mvp plan=[0-9a-f]{16} -->") | not) then "#\($n) has no marker <!-- agent-queue:mvp plan=… -->: not an MVP issue of enqueue-plan"
    elif ((.body // "") | checklist_parse) == null then "#\($n): its checklist markers <!-- agent-queue:checklist --> and <!-- /agent-queue:checklist --> are missing, repeated or out of order"
    else empty end;
# Over owner_issues JSON: the open MVP issues of the plan with id $id, and the tasks of MVP $mvp (any state) by number.
def plan_mvps($id; $owner):
    [.[] | select(.author.login == $owner and .state == "OPEN" and ((.body // "") | contains("<!-- agent-queue:mvp plan=\($id) -->"))) | .number] | sort;
def mvp_tasks($mvp; $owner):
    [.[] | select(.author.login == $owner) | . as $issue
        | ([(.body // "") | capture("<!-- agent-queue:mvp-task mvp=(?<mvp>[0-9]+) key=(?<key>[a-z0-9]+(?:-[a-z0-9]+)*) stage=(?<stage>[0-9]+) -->")] | first) as $m
        | select($m != null) | select(($m.mvp | tonumber) == $mvp)
        | {key: $m.key, stage: ($m.stage | tonumber), number: $issue.number, state: $issue.state, title: $issue.title,
           part_of: ($issue.body | part_refs | first)}]
    | sort_by(.number);
'

# plan_jq [jq options] <program>: jq with JQ_DEFS, PLAN_JQ and LIMITS_JQ (the limits of an MVP under the autopilot,
# below); the arguments of JQ_DEFS get neutral values.
plan_jq() {
    local program="${*: -1}"
    jq "${@:1:$#-1}" --arg blocked "$LABEL_BLOCKED" --arg split "$LABEL_SPLIT" --arg active "$LABEL_ACTIVE" \
        --argjson stale_seconds 0 --argjson states '{}' "$JQ_DEFS $PLAN_JQ $LIMITS_JQ $program"
}

# refuse <problems>: enqueue-plan refuses (exit 4), each line of <problems> on stderr. Called plainly in the main shell
# of the command, never in a command substitution: the exit code is the answer.
refuse() {
    local line
    while IFS= read -r line; do log "REFUSED: $line"; done <<<"$1"
    log "Nothing was created: fix the plan (or the MVP issue) and run the same enqueue-plan again."
    answer 4
}

# check_part <plan> <E> <tasks of #E>: refuses (exit 4) a plan whose part_of is refused (part_problem). One read more,
# only for a plan with part_of (the driver of the autopilot enqueues the parts of a split task with it); PART_NUMBER and
# PART_TASK := its number and that issue as `gh api` JSON (check_driver reads them), nothing without part_of. In the
# shell of the command.
PART_NUMBER="" PART_TASK=""
check_part() {
    local part task problem
    PART_NUMBER="" PART_TASK=""
    part="$(jq -r '.part_of // empty' <<<"$1")"
    [ -n "$part" ] || return 0
    task="$(issue_rest "$part")"
    [ -n "$task" ] || refuse "part_of: #$part is not an issue of $REPO."
    PART_NUMBER="$part" PART_TASK="$task"
    problem="$(printf '%s\n' "$task" "$1" "$3" | plan_jq -r -s --argjson n "$part" --argjson mvp "$2" --arg owner "$OWNER" \
        '.[0] as $t | .[1] as $plan | .[2] as $others | part_problem($t; $plan; $others; $n; $mvp; $owner)')"
    [ -z "$problem" ] || refuse "$problem"
}

# check_driver <E> <MVP issue JSON> [<created so far>]: enqueue-plan --driver — the driver of the autopilot enqueues the
# parts of a split task only while it may: #E open, under the autopilot (agent:autopilot) and without agent:blocked, the
# part_of #N (PART_TASK, once check_part has read it) open with agent:split and without agent:blocked. Under the lock of
# enqueue-plan, before anything is created (the owner may have switched the autopilot off while the driver waited for
# the lock) and again right before each of its writes (recheck_driver). Exit 5, the reason on stderr: nothing more is
# created or changed; what was created before stays (<created so far> names it), and the same command later creates
# only what is missing. In the shell of the command.
check_driver() {
    local problem
    problem="$(printf '%s\n' "$2" "${PART_TASK:-null}" | jq -r -s --argjson n "$1" --arg autopilot "$LABEL_AUTOPILOT" \
        --arg blocked "$LABEL_BLOCKED" --arg split "$LABEL_SPLIT" '.[0] as $m | .[1] as $t | [$m.labels[]?.name] as $ml
        | if $m.state != "open" then "the MVP issue #\($n) is closed"
          elif ($ml | index($autopilot)) == null then "the MVP issue #\($n) has no label \($autopilot): the autopilot is off"
          elif ($ml | index($blocked)) != null then "the MVP issue #\($n) has \($blocked): the driver waits for the owner"
          elif $t == null then empty
          else [$t.labels[]?.name] as $tl
            | if $t.state != "open" then "the split task #\($t.number) is closed"
              elif ($tl | index($split)) == null then "the split task #\($t.number) has no label \($split) any more: it was taken back"
              elif ($tl | index($blocked)) != null then "the split task #\($t.number) has \($blocked): the owner decides about it"
              else empty end
          end')"
    [ -n "$problem" ] || return 0
    if [ -n "${3:-}" ]; then
        log "STOPPED: $problem. The driver of the autopilot enqueues nothing more now (--driver): created before the stop and kept — $3; the checklist of #$1 is not changed. The same enqueue-plan later creates only what is missing."
    else
        log "REFUSED: $problem. The driver of the autopilot enqueues nothing now (--driver): nothing was created."
    fi
    answer 5
}

# recheck_driver <E> <created so far>: enqueue-plan --driver right before each of its writes (a label, a part, the
# checklist) — #E and the part_of #N read again, check_driver. In the shell of the command.
recheck_driver() {
    local json
    json="$(issue_rest "$1")"
    [ -n "$json" ] || die "#$1 is not an issue of $REPO (any more): nothing more is created${2:+; created before — $2}."
    if [ -n "$PART_NUMBER" ]; then
        PART_TASK="$(issue_rest "$PART_NUMBER")"
        [ -n "$PART_TASK" ] || die "#$PART_NUMBER is not an issue of $REPO (any more): nothing more is created${2:+; created before — $2}."
    fi
    check_driver "$1" "$json" "$2"
}

# The docs/mvp/ folder of the project on its base branch, linked from the MVP issue.
mvp_docs_url() { printf 'https://github.com/%s/tree/%s/docs/mvp\n' "$REPO" "$BASE"; }

# check_plan <plan> <with_mvp> <mvp> <known keys JSON>: refuses a plan that has a problem (plan_problems) — and one
# whose task, as enqueue-plan would write it, the agent of the task could not read: every body is read as `self-check`
# reads a task (SELF_CHECK_JQ, the simple format of 30.11.2026) before anything is written to GitHub, and it must have
# no doubt and give the plan's acceptance, in order and by text, as its points of «Критерии приёмки» (a criterion with
# HTML, or a `what` whose unclosed code block hides the section, is refused with the task's key).
check_plan() {
    local problems bodies row
    problems="$(plan_jq -r --argjson with_mvp "$2" --argjson mvp "$3" --argjson known "$4" --argjson max "$BODY_MAX" \
        --argjson in_progress "$MVP_IN_PROGRESS" --argjson per_day "$MVP_PER_DAY" --arg docs "$(mvp_docs_url)" \
        'plan_problems($with_mvp; $mvp; $known; $max; $in_progress; $per_day; $docs)' <<<"$1")"
    [ -z "$problems" ] || refuse "$problems"
    bodies="$(plan_jq -c '.part_of as $part | .tasks[]
        | {key, acceptance, body: task_body(999999999; [(.depends_on // [])[] | 999999999]; if $part == null then null else 999999999 end)}' <<<"$1")"
    while IFS= read -r row; do
        [ -n "$row" ] || continue
        problems+="$(jq -r --argjson row "$row" "$SELF_CHECK_JQ"'
            {author: {login: "owner"}, body: $row.body, comments: []} | expected as $e
            | if ($e.doubts | length) > 0 then $e.doubts[] | "task «\($row.key)»: its issue would not be read by self-check — \(.) (fix that criterion or what of the task)"
              elif $e.section != "Критерии приёмки" or $e.points != ($row.acceptance | map(trim)) then
                "task «\($row.key)»: self-check would not read its «Критерии приёмки» as the acceptance of the plan (what hides the section — an unclosed code block, a heading — or a criterion reads otherwise): fix what or the criteria"
              else empty end' <<<'null')"$'\n'
    done <<<"$bodies"
    problems="$(sed '/^$/d' <<<"$problems")"
    [ -z "$problems" ] || refuse "$problems"
}

# mvp_update <plan> <numbers JSON> <others JSON> <MVP issue JSON>: {changed, body, length} (PLAN_JQ mvp_update). The
# texts go through stdin, never the command line, which takes at most 128 KiB in one argument.
mvp_update() {
    printf '%s\n' "$1" "$3" "$4" | plan_jq -c -s --argjson numbers "$2" 'mvp_update($numbers)'
}

# owner_issues: every issue the owner opened in the repository, closed ones included, as [{number, state (OPEN or
# CLOSED), title, body, author: {login}}] by number. The REST listing is read to its last page (gh api --paginate follows
# the pages until there is no next one; a page that fails fails the command): not the search index, which lags behind a
# create, nor a list that stops at a limit, after which an old issue would read as «not created yet». Oldest first, so
# that an issue created meanwhile only adds to the last page; pull requests are left out.
owner_issues() {
    gh api "repos/$REPO/issues?state=all&creator=$OWNER&sort=created&direction=asc&per_page=100" --paginate \
        --jq '.[] | select(has("pull_request") | not)
            | {number, state: (.state | ascii_upcase), title, body: (.body // ""), author: {login: .user.login}}' \
        | jq -c -s 'unique_by(.number)'
}

# issue_rest N: issue N of the repository as `gh api` JSON, nothing when there is none (404); any other failure is an
# error, never «no such issue».
issue_rest() {
    local err json status=0
    err="$(mktemp)"
    json="$(gh api "repos/$REPO/issues/$1" 2>"$err")" || status=$?
    if [ "$status" -ne 0 ]; then
        if grep -q 'HTTP 404' "$err"; then
            rm -f "$err"
            return 0
        fi
        rm -f "$err"
        die "gh api repos/$REPO/issues/$1 failed (exit $status)."
    fi
    rm -f "$err"
    printf '%s\n' "$json"
}

# issue_number_of <output of gh issue create>: the number of the issue it created.
issue_number_of() {
    [[ "$1" =~ /issues/([0-9]+)$ ]] \
        || die "gh issue create printed «$1», not the URL of an issue: run the same enqueue-plan again, it finds what was created."
    printf '%s\n' "${BASH_REMATCH[1]}"
}

# label_present NAME: prints NAME when the label exists in the repository.
label_present() {
    gh label list -R "$REPO" --search "$1" --json name --jq ".[] | select(.name == \"$1\") | .name"
}

# enqueue-plan [--mvp <E> [--driver]] [--autopilot] <plan-file>. The plan (format: lib/help.sh, docs/autopilot.md) is checked
# whole before anything is created: a refusal is exit 4 with nothing created. Then, under a lock of the clone, the
# open MVP issue of the plan (or #E) and its tasks are read from every issue of the owner (owner_issues) — not from the
# search index, which lags behind a create — the body of an existing MVP issue is checked with the new checklist items,
# every missing issue is created with exactly one request (a retried create could duplicate it), in dependency order,
# and the checklist of the MVP issue gets every task. A failure on the way is exit 1:
# the same command again creates only what is missing, since every task carries its key and the MVP issue the id of its
# plan. Prints {mvp, mvp_created, autopilot, tasks: {<key>: <number>}, created: [<key>], existing: [<key>]}.
cmd_enqueue_plan() {
    local usage="usage: agent-queue enqueue-plan [--mvp <E> [--driver]] [--autopilot] <plan-file>"
    local mvp="" with_mvp=false autopilot=no driver=no file="" raw plan listing mvp_json problem id="" found others dups numbers
    local order key title body url number current updated has_autopilot mvp_created=false created='[]'
    local existing='[]' to_create present known changed longest size part_of made=""
    local -a labels
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --mvp)
                [[ "${2:-}" =~ ^[0-9]+$ ]] || die "--mvp needs the number of an MVP issue; $usage"
                mvp="$2"
                with_mvp=true
                shift 2
                ;;
            --autopilot)
                autopilot=yes
                shift
                ;;
            --driver)
                driver=yes
                shift
                ;;
            -?*) die "unknown option $1; $usage" ;;
            *)
                [ -z "$file" ] && [ -n "$1" ] || die "$usage"
                file="$1"
                shift
                ;;
        esac
    done
    [ -n "$file" ] || die "$usage"
    [ -z "$mvp" ] || [ "$autopilot" = no ] \
        || die "--autopilot labels a new MVP issue and does not go with --mvp: $LABEL_AUTOPILOT on #$mvp is set by the owner or the session."
    [ "$driver" = no ] || [ -n "$mvp" ] \
        || die "--driver goes with --mvp <E> only: the driver of the autopilot adds the parts of a split task to an MVP issue; $usage"
    [ -f "$file" ] && [ -r "$file" ] || die "Cannot read the plan file $file."

    # Parsed inside a try: invalid JSON is a refused plan, a failing jq an error.
    raw="$(jq -c -n --rawfile text "$file" 'try {plan: ($text | fromjson)} catch {error: (tostring | .[:300])}')"
    known="$(jq -r 'has("error")' <<<"$raw")"
    if [ "$known" = true ]; then
        refuse "the plan file $file is not valid JSON: $(jq -r .error <<<"$raw")"
    fi
    plan="$(jq -c .plan <<<"$raw")"
    # Without --mvp the plan is checked before GitHub is read; with it, once the tasks of #E are known. (Plain calls,
    # never in a condition: errexit must stay in force inside them.)
    if [ "$with_mvp" = false ]; then
        check_plan "$plan" false 0 '[]'
    fi

    # One enqueue-plan of this clone at a time (the session and the driver of the autopilot may add tasks to one MVP).
    exec 9>"$(common_dir)/agent-enqueue-plan.lock"
    flock -w 300 9 || die "Another enqueue-plan holds $(common_dir)/agent-enqueue-plan.lock."

    # Every issue of the owner, closed ones included: a task done since an interrupted run must not come again.
    listing="$(owner_issues)"
    if [ -z "$mvp" ]; then
        id="$(jq -j .title <<<"$plan" | git hash-object --stdin)"
        id="${id:0:16}"
        found="$(plan_jq -r --arg id "$id" --arg owner "$OWNER" 'plan_mvps($id; $owner) | map(tostring) | join(" ")' <<<"$listing")"
        case "$found" in
            *' '*) refuse "several open MVP issues of this plan: #${found// /, #}; the owner closes the extra ones." ;;
            ?*)
                mvp="$found"
                log "The MVP issue #$mvp of this plan exists already: only what is missing is added."
                ;;
        esac
    fi
    others='[]'
    if [ -n "$mvp" ]; then
        mvp_json="$(issue_rest "$mvp")"
        [ -n "$mvp_json" ] || refuse "#$mvp is not an issue of $REPO."
        [ "$driver" = no ] || check_driver "$mvp" "$mvp_json"
        problem="$(plan_jq -r --argjson n "$mvp" --arg owner "$OWNER" --arg label "$LABEL_MVP" 'mvp_problem($n; $owner; $label)' <<<"$mvp_json")"
        [ -z "$problem" ] || refuse "$problem"
        # #E is an issue of the owner: a listing without it is incomplete, and its tasks would read as missing.
        found="$(jq --argjson n "$mvp" 'any(.[]; .number == $n)' <<<"$listing")"
        [ "$found" = true ] || die "#$mvp is missing from the listing of the issues of $OWNER: the listing is incomplete, nothing was created; run the same enqueue-plan again."
        others="$(plan_jq -c --argjson mvp "$mvp" --arg owner "$OWNER" 'mvp_tasks($mvp; $owner)' <<<"$listing")"
        dups="$(jq -r 'group_by(.key)[] | select(length > 1) | "Issues \(map("#\(.number)") | join(", ")) are the same task «\(.[0].key)»: #\(.[0].number) counts."' <<<"$others")"
        [ -z "$dups" ] || log "$dups"
        others="$(jq -c 'group_by(.key) | map(.[0]) | sort_by(.number)' <<<"$others")"
        if [ "$with_mvp" = true ]; then
            check_plan "$plan" true "$mvp" "$(jq -c 'map(.key)' <<<"$others")"
            check_part "$plan" "$mvp" "$others"
            [ "$driver" = no ] || check_driver "$mvp" "$mvp_json"
        fi
    fi
    numbers="$(jq -c 'map({key, value: .number}) | from_entries' <<<"$others")"
    part_of="$(jq -c '.part_of // null' <<<"$plan")"
    order="$(plan_jq -r '.tasks | topo[]' <<<"$plan")"
    to_create="$(jq -r --argjson n "$numbers" '[.tasks[] | select($n[.key] == null)] | length' <<<"$plan")"
    # An existing MVP issue with the new items of its checklist, each with the longest number: an edit that GitHub would
    # refuse after the creates (and again on every re-run) is refused now, before anything is created.
    if [ -n "$mvp" ]; then
        longest="$(jq -c --argjson n "$numbers" '[.tasks[] | {key, value: 999999999}] | from_entries + $n' <<<"$plan")"
        size="$(mvp_update "$plan" "$longest" "$others" "$mvp_json" | jq -r 'if .changed then .length else 0 end')"
        [ "$size" -le "$BODY_MAX" ] \
            || refuse "#$mvp: with the tasks of the plan in its checklist its body would be $size characters long, more than $BODY_MAX (GitHub takes at most 65536): put the tasks into a new MVP issue or shorten their titles."
        # Under the autopilot the MVP takes at most `total` tasks, read from #E now (the owner may have raised it).
        problem="$(printf '%s\n' "$mvp_json" "$plan" "$others" \
            | plan_jq -r -s --argjson n "$mvp" --arg label "$LABEL_AUTOPILOT" '.[1] as $plan | .[2] as $others | .[0] | total_problem($plan; $others; $n; $label)')"
        [ -z "$problem" ] || refuse "$problem"
    fi

    # Labels first, created on first need (as enqueue does): projects without an MVP never get the MVP labels.
    if [ "$to_create" -gt 0 ]; then
        present="$(label_present "$LABEL_QUEUED")"
        if [ -z "$present" ]; then
            # With --driver every write of the command comes right after #E and #N are read again (recheck_driver).
            [ "$driver" = no ] || recheck_driver "$mvp" ""
            cmd_setup_labels
        fi
    fi
    if [ -z "$mvp" ]; then
        present="$(label_present "$LABEL_MVP")"
        [ -n "$present" ] || gh label create "$LABEL_MVP" -R "$REPO" --color 5319e7 \
            --description 'Автопилот MVP: задача «MVP» плана (agent-queue enqueue-plan), координаторы её не берут' --force >/dev/null
        labels=(--label "$LABEL_MVP")
        if [ "$autopilot" = yes ]; then
            present="$(label_present "$LABEL_AUTOPILOT")"
            [ -n "$present" ] || gh label create "$LABEL_AUTOPILOT" -R "$REPO" --color 0e8a16 \
                --description 'Автопилот MVP включён для этой задачи «MVP»; снять метку — выключить' --force >/dev/null
            labels+=(--label "$LABEL_AUTOPILOT")
        fi
        body="$(plan_jq -r --arg id "$id" --arg docs "$(mvp_docs_url)" \
            --argjson in_progress "$MVP_IN_PROGRESS" --argjson per_day "$MVP_PER_DAY" \
            'mvp_body($id; $docs; plan_limits($in_progress; $per_day); plan_entries({}; []))' <<<"$plan")"
        title="$(jq -r .title <<<"$plan")"
        url="$(printf '%s\n' "$body" | gh issue create -R "$REPO" --title "MVP: $title" --body-file - "${labels[@]}")"
        mvp="$(issue_number_of "$url")"
        mvp_created=true
        log "Created the MVP issue #$mvp."
    fi

    for key in $order; do
        # Plain assignments, never inside a test: a failing jq must stop the command, not read as «not created yet».
        known="$(jq -r --arg k "$key" 'has($k)' <<<"$numbers")"
        if [ "$known" = true ]; then
            existing="$(jq -c --arg k "$key" '. + [$k]' <<<"$existing")"
            continue
        fi
        title="$(jq -r --arg k "$key" '.tasks[] | select(.key == $k) | .title' <<<"$plan")"
        body="$(plan_jq -r --arg k "$key" --argjson mvp "$mvp" --argjson numbers "$numbers" --argjson part "$part_of" '.tasks[] | select(.key == $k)
            | task_body($mvp; [(.depends_on // [])[] | $numbers[.] // error("no issue for the dependency «\(.)»")] | unique; $part)' <<<"$plan")"
        [ "$driver" = no ] || recheck_driver "$mvp" "$made"
        url="$(printf '%s\n' "$body" | gh issue create -R "$REPO" --title "$title" --body-file - --label "$LABEL_QUEUED")"
        number="$(issue_number_of "$url")"
        numbers="$(jq -c --arg k "$key" --argjson n "$number" '. + {($k): $n}' <<<"$numbers")"
        created="$(jq -c --arg k "$key" '. + [$k]' <<<"$created")"
        made+="${made:+, }#$number «$key»"
        log "Created #$number for «$key»."
    done

    # The checklist of the MVP issue, read again right before the edit: a tick set meanwhile stays.
    current="$(issue_rest "$mvp")"
    [ -n "$current" ] || die "#$mvp is gone: the tasks are created, the checklist is not updated."
    updated="$(mvp_update "$plan" "$numbers" "$others" "$current")" \
        || die "Could not update the checklist of #$mvp (its markers are broken?): the tasks are created."
    changed="$(jq -r .changed <<<"$updated")"
    if [ "$changed" = true ]; then
        if [ "$driver" = yes ]; then
            # #E was read right above; #N is read again too.
            if [ -n "$PART_NUMBER" ]; then
                PART_TASK="$(issue_rest "$PART_NUMBER")"
                [ -n "$PART_TASK" ] || die "#$PART_NUMBER is not an issue of $REPO (any more): the checklist of #$mvp is not updated${made:+; created before — $made}."
            fi
            check_driver "$mvp" "$current" "$made"
        fi
        body="$(jq -r .body <<<"$updated")"
        printf '%s\n' "$body" | gh issue edit "$mvp" -R "$REPO" --body-file - >/dev/null
    fi
    has_autopilot="$(jq --arg label "$LABEL_AUTOPILOT" '[.labels[]?.name] | index($label) != null' <<<"$current")"
    [ "$autopilot" = no ] || [ "$has_autopilot" = true ] \
        || log "The MVP issue #$mvp existed without $LABEL_AUTOPILOT: its labels are left as they are."

    jq -c -n --argjson mvp "$mvp" --argjson mvp_created "$mvp_created" --argjson autopilot "$has_autopilot" \
        --argjson numbers "$numbers" --argjson keys "$(jq -c '[.tasks[].key]' <<<"$plan")" \
        --argjson created "$created" --argjson existing "$existing" \
        '{mvp: $mvp, mvp_created: $mvp_created, autopilot: $autopilot, tasks: ([$keys[] | {key: ., value: $numbers[.]}] | from_entries),
          created: $created, existing: $existing}'
}

cmd_list() {
    local states issues mvps mvp holds='{}'
    states="$(issue_states)"
    issues="$(gh issue list -R "$REPO" --state open --author "$OWNER" --limit "$ISSUE_LIMIT" \
        --search "label:$LABEL_QUEUED,$LABEL_ACTIVE,$LABEL_BLOCKED" \
        --json number,title,labels,updatedAt,createdAt,author,comments,body)"
    issues="$(with_full_deferrals <<<"$issues")"
    # held:<limit> for a queued task of an MVP that holds its new tasks (mvp_hold), read once per MVP.
    mvps="$(queue_jq "$states" '[.[] | select(qstate == "queued") | mvp_ref | select(. != null)] | unique | .[]' <<<"$issues")"
    for mvp in $mvps; do
        mvp_hold "$mvp"
        [ -z "$HOLD" ] || holds="$(jq -c --arg n "$mvp" --arg h "$HOLD" '. + {($n): $h}' <<<"$holds")"
    done
    queue_jq "$states" '.[] | (waits) as $w | (qstate) as $s
            | "#\(.number)\t\([.labels[].name | select(startswith("agent"))] | join(","))\(if ($w | length) > 0 then "\twaits:" + ($w | join(",")) else "" end)\(if $s == "deferred" then "\tdeferred:" + deferred_until elif $s == "queued" and $holds[mvp_ref // 0 | tostring] != null then "\theld:" + $holds[mvp_ref | tostring] else "" end)\t\(.updatedAt)\t\(.title)"' \
        --argjson holds "$holds" <<<"$issues"
}

cmd_has_work() {
    local states candidates line number state mvp abandoned work=no seen=""
    local -a lines mvps=()
    states="$(issue_states)"
    candidates="$(claimable "$states")"
    # Any claimable issue that is not a new task of an MVP is work: no read more (has-work runs every few minutes for
    # every project). Only when every candidate is a queued task of an MVP are the MVPs read (mvp_hold, once each).
    mapfile -t lines <<<"$candidates"
    for line in "${lines[@]}"; do
        [ -n "$line" ] || continue
        IFS=$'\t' read -r number state mvp <<<"$line"
        if [ "$state" != queued ] || [ "$mvp" = - ]; then
            work=yes
            break
        fi
        mvps+=("$mvp")
    done
    if [ "$work" = no ]; then
        for mvp in "${mvps[@]}"; do
            [[ " $seen " != *" $mvp "* ]] || continue
            seen="$seen $mvp"
            mvp_hold "$mvp"
            if [ -z "$HOLD" ]; then
                work=yes
                break
            fi
            log "The new tasks of MVP #$mvp are held (held:$HOLD)."
        done
    fi
    # An update of the main checkout that a coordinator left unfinished is work too, with no issue open for it: the
    # skill finishes it before it claims (sync-open).
    abandoned="$(sync_abandoned)"
    trap - EXIT
    [ "$work" = yes ] || [ "$abandoned" = true ]
}

# sync_abandoned: «true» when last-sync.json holds an open record and no coordinator holds the merge lock (it is free,
# or its lease ran out) — nobody is in step 7 to finish it; «false» otherwise. A record or a lock that cannot be read is
# an error.
sync_abandoned() {
    local record lock holder
    record="$(open_sync_record)"
    if [ -z "$record" ]; then
        echo false
        return 0
    fi
    lock="$(common_dir)/agent-merge.lock"
    holder="$(read_lock_holder "$lock")" || die "Cannot read $lock."
    if [ -n "$holder" ] && [ -z "$(find "$lock" -maxdepth 0 -mmin +"$MERGE_LOCK_STALE_MINUTES" 2>/dev/null)" ]; then
        echo false
    else
        echo true
    fi
}

# sync-open: the open record of an update of the main checkout as JSON {record, abandoned}, exit 0; exit 3 when there is
# none; any failure (a broken or unreadable record included) is an error, exit 1 — never read as «none».
cmd_sync_open() {
    local record abandoned
    record="$(open_sync_record)"
    [ -n "$record" ] || exit 3
    abandoned="$(sync_abandoned)"
    jq -nc --argjson record "$record" --argjson abandoned "$abandoned" '{record: $record, abandoned: $abandoned}'
}

# open_attempt <issue>: the open attempt to launch the issue's task agent as {id, starter, at} — recorded by starter …
# attempt, without its outcome, younger than AGENT_QUEUE_LAUNCH_ATTEMPT_MINUTES (HANDOVER_JQ) —, nothing when there is
# none; read now. While one is open, claim takes no task: no second launch before the first one's outcome.
open_attempt() {
    gh issue view "$1" -R "$REPO" --json author,comments \
        | jq -c --argjson now "$(date +%s)" --argjson max "$LAUNCH_ATTEMPT_SECONDS" "$HANDOVER_JQ"'open_attempts($now; $max) | first // empty | {id, starter, at}'
}

cmd_claim() {
    local owner="${1:-}" wanted="${2:-}" states candidates line candidate number state branch resumed status open
    local -a lines
    [ -n "$owner" ] || die "usage: agent-queue claim <owner> [issue]"
    [ -z "$wanted" ] || require_issue_number "$wanted"

    # Serialises claims of every coordinator on this machine: pick + label happen under one lock. The limits of an MVP
    # are counted under it too, from REST listings (limits_listings), never from the search index: the claim before
    # this one counts.
    exec 8>"$(common_dir)/agent-queue.lock"
    flock -w 60 8 || die "Another coordinator holds $(common_dir)/agent-queue.lock."

    states="$(issue_states)"
    line=""
    if [ -n "$wanted" ]; then
        line="$(verify_claimable "$wanted" "$states")"
        [ -n "$line" ] || die "Issue #$wanted is not claimable (needs to be open, yours, labelled $LABEL_QUEUED, not blocked, not handed over to splitting ($LABEL_SPLIT), not in progress, not deferred («🤖 Отложено до …» still to come), not waiting for an open issue it depends on, not held by a limit of its MVP under the autopilot)."
        task_hold "$line"
        [ -z "$HOLD" ] || die "Issue #$wanted is not claimable: $HOLD_TEXT."
        open="$(open_attempt "$wanted")"
        [ -z "$open" ] || die "Issue #$wanted is not claimable: the launch of its task agent $(jq -r '"\(.id) of \(.starter)"' <<<"$open") has no outcome yet (starter … attempt); no claim before it."
    else
        candidates="$(claimable "$states")"
        mapfile -t lines <<<"$candidates"
        for candidate in "${lines[@]}"; do
            [ -n "$candidate" ] || continue
            line="$(verify_claimable "${candidate%%$'\t'*}" "$states")"
            [ -n "$line" ] || continue
            task_hold "$line"
            if [ -z "$HOLD" ]; then
                open="$(open_attempt "${line%%$'\t'*}")"
                [ -n "$open" ] || break
                log "Issue #${line%%$'\t'*} is not taken: the launch of its task agent $(jq -r '"\(.id) of \(.starter)"' <<<"$open") has no outcome yet."
            else
                log "Issue #${line%%$'\t'*} is not taken: $HOLD_TEXT."
            fi
            line=""
        done
        [ -n "$line" ] || {
            log "Queue is empty."
            exit 3
        }
    fi
    IFS=$'\t' read -r number state _ <<<"$line"
    branch="$(branch_for "$number")"

    # Exit code 2 means "no such branch"; any other failure must not be mistaken for a fresh start.
    status=0
    git ls-remote --exit-code --heads origin "$branch" >/dev/null 2>&1 || status=$?
    case "$status" in
        0) resumed=true ;;
        2) resumed=false ;;
        *) die "git ls-remote origin failed (exit $status): cannot tell whether $branch exists." ;;
    esac

    gh issue edit "$number" -R "$REPO" --add-label "$LABEL_ACTIVE" >/dev/null
    if [ "$state" = stale ]; then
        gh issue comment "$number" -R "$REPO" --body "🤖 Предыдущий координатор молчал больше ${STALE_HOURS} ч — задачу забрал $owner и продолжает$([ "$resumed" = true ] && echo " с ветки \`$branch\`")." >/dev/null
    elif [ "$resumed" = true ]; then
        gh issue comment "$number" -R "$REPO" --body "🤖 Взял в работу ($owner), продолжаю с существующей ветки \`$branch\`." >/dev/null
    else
        gh issue comment "$number" -R "$REPO" --body "🤖 Взял в работу ($owner). Ветка: \`$branch\`." >/dev/null
    fi
    exec 8>&-
    # For the watchdog: a claim it may never see as an open issue (one claimed and finished between two of its checks).
    { mkdir -p "$CACHE_DIR" && date +%s >"$CACHE_DIR/last-claim"; } || log "Could not write $CACHE_DIR/last-claim."

    printf '{"number":%s,"url":"https://github.com/%s/issues/%s","branch":"%s","resumed":%s,"stale":%s}\n' \
        "$number" "$REPO" "$number" "$branch" "$resumed" "$([ "$state" = stale ] && echo true || echo false)"
}

# jq definitions over one issue object (author, labels, comments). Arguments: $blocked, $split, $active.
#   events     the ownership comments of the issue author, oldest first, as {kind, who, to, at}; `to` is the
#              owner after the comment. claim: «Взял в работу (X)» and «… задачу забрал X и продолжает» (cmd_claim);
#              confirm: «Перехват подтверждён (X)»; cancel: «Повторный захват ошибочный (X): задачу ведёт Y»
#              (SKILL.md step 1). Every other comment leaves the owner as it is.
#   ownership  the newest event names the owner; a claim is `pending` while it took the issue from another
#              owner and its claimant has not confirmed or cancelled it yet; `blocked` — the issue waits for someone
#              else than a coordinator: agent:blocked (a human) or agent:split (the driver of the autopilot, `split`)
OWNERSHIP_JQ='
def events:
    (.author.login) as $author
    | [.comments[]? | select(.author.login == $author) | .createdAt as $at | .body
        | ((capture("^🤖 Взял в работу \\((?<who>[^)\\s]+)\\)") | {kind: "claim", who, to: .who})
            // (capture("^🤖 Предыдущий координатор молчал[^\\n]*? задачу забрал (?<who>\\S+) и продолжает")
                | {kind: "claim", who, to: .who})
            // (capture("^🤖 Перехват подтверждён \\((?<who>[^)\\s]+)\\)") | {kind: "confirm", who, to: .who})
            // (capture("^🤖 Повторный захват ошибочный \\((?<who>[^)\\s]+)\\): задачу ведёт (?<to>[^\\s,;)]+)")
                | {kind: "cancel", who, to: (.to | sub("[.]$"; ""))}))
        | . + {at: $at}];
def ownership:
    events as $e
    | ($e | last) as $last
    | (if ($e | length) > 1 then $e[-2].to else null end) as $previous
    | [.labels[].name] as $names
    | {owner: ($last.to // null),
        pending: ($last.kind == "claim" and $previous != null and $previous != $last.to),
        previous: $previous,
        blocked: (($names | index($blocked)) != null or ($names | index($split)) != null),
        split: (($names | index($split)) != null),
        in_progress: ($names | index($active) != null),
        events: ($e | .[-10:])};
'

cmd_owner() {
    local number="${1:-}" wait="${2:-0}" waited=0 state
    require_issue_number "$number"
    [[ "$wait" =~ ^[0-9]+$ ]] || die "wait-seconds must be a number."
    while true; do
        # Read directly, not through the search index: a confirmation posted seconds ago must count.
        state="$(gh issue view "$number" -R "$REPO" --json author,labels,comments \
            | jq -c --arg blocked "$LABEL_BLOCKED" --arg split "$LABEL_SPLIT" --arg active "$LABEL_ACTIVE" "$OWNERSHIP_JQ ownership")"
        if [ "$(jq -r .pending <<<"$state")" != true ] || [ "$waited" -ge "$wait" ]; then
            printf '%s\n' "$state"
            return 0
        fi
        [ "$waited" -gt 0 ] || log "The claim of $(jq -r .owner <<<"$state") is not confirmed or cancelled yet: waiting up to ${wait}s."
        sleep 30
        waited=$((waited + 30))
    done
}

# NUL-separated paths on stdin as a JSON array of strings.
json_paths() { jq -Rsc 'split("\u0000") | map(select(length > 0))'; }

# Untracked files of worktree $1 that are not ignored, NUL-separated; the other arguments are pathspecs.
untracked_files() {
    local path="$1"
    shift
    git -C "$path" ls-files --others --exclude-standard -z -- "$@"
}

# Paths salvage never copies: every path with a component that starts with `.env` (.env.local, config/.env.testing,
# the tracked template .env.example), tracked or not, ignored or not. .env files hold secrets.
NO_ENV=(':(exclude,glob)**/.env*' ':(exclude,glob)**/.env*/**')
ONLY_ENV=(':(glob)**/.env*' ':(glob)**/.env*/**')

# One line per worktree of the issue: path, HEAD, local branch ("-" when detached) and whether its directory is gone.
issue_worktrees() {
    local number="$1" list
    list="$(git worktree list --porcelain)"
    # Exact names, matched on the path alone (a worktree elsewhere may be on a branch named agent-issue-17):
    # agent-issue-17 and agent-issue-17-2 (Orca's suffix), never agent-issue-170.
    awk -v re="/agent-issue-$number(-[0-9]+)?\$" '
        function out() { if (p ~ re) print p "\t" h "\t" b "\t" x }
        /^worktree / { if (p != "") out(); p = substr($0, 10); h = "-"; b = "-"; x = "-" }
        /^HEAD / { h = $2 }
        /^branch / { b = substr($0, 8) }
        /^prunable/ { x = "missing" }
        END { if (p != "") out() }' <<<"$list"
}

# Writes the commits of <head> that none of the <sha>s has to the bundle <file>. A throw-away repository next to it
# borrows the clone's objects and holds <head> as its HEAD: this works for a detached HEAD and for a worktree whose
# directory is gone (its metadata still keeps the objects), and adds no ref to the shared clone.
bundle_commits() {
    local file="$1" head="$2" repo="$1.repo"
    shift 2
    # A subshell, so that its EXIT trap removes the repository also when a step fails (the exit code is kept).
    (
        trap 'rm -rf "$repo"' EXIT
        git init -q --bare "$repo"
        printf '%s/objects\n' "$(common_dir)" >"$repo/objects/info/alternates"
        git --git-dir="$repo" update-ref --no-deref HEAD "$head"
        git --git-dir="$repo" bundle create -q "$file" HEAD --not "$@"
    )
}

# Saves the work of every worktree of the issue under $CACHE_DIR/issue-<N>/salvage-<UTC time>/<worktree name>/ —
# changes.patch (`git diff --binary HEAD`: staged and unstaged changes of tracked files), untracked.tar (untracked
# files that are not ignored: vendor/ and node_modules/ never leave the worktree) and commits.bundle (the commits
# that are neither on origin/<branch> nor on origin/<base>; a bundle keeps them after the worktree, its local branch
# and its metadata are gone, without leaving refs behind in the shared clone) — and prints one JSON object:
#   {issue, branch, origin_branch (SHA, null when the branch is not on origin), origin_master (origin/<base>; the key keeps
#    its old name), dir (null without
#    worktrees), worktrees: [{path, head, local_branch, missing, base, base_sha, ahead, behind, relation
#    (equal|ahead|behind|diverged from ahead/behind), commits: [{sha, subject}] oldest first, changed, untracked,
#    skipped, saved: {dir, patch, untracked, bundle}}]}
# base is origin/<branch>, or origin/<base> when the branch is not on origin. `ahead` counts the commits of HEAD that
# are neither on base nor on origin/<base> (work that exists nowhere on origin), `behind` those of base that HEAD lacks.
# `.env*` paths (NO_ENV) are in neither the patch nor the tar, whatever .gitignore says: `skipped` names the changed
# and untracked ones, so a change to a tracked template such as .env.example is redone by hand.
# The remote is read first and any failure aborts: a stale origin/<branch> could show a commit as pushed that is no
# longer there, so a wrong «0 ahead» is never printed. Exit 0 also when there is no worktree; on any error (remote
# unreadable, commits that cannot be bundled) a non-zero exit and nothing on stdout.
cmd_salvage() {
    local number="${1:-}" branch status origin_branch="" origin_master base_ref base_sha rows dir sub path head
    local local_branch missing relation ahead behind commits changed untracked skipped patch tarball bundle result
    local -a entries=() not=()
    require_issue_number "$number"
    branch="$(branch_for "$number")"

    status=0
    git ls-remote --exit-code --heads origin "refs/heads/$branch" >/dev/null 2>&1 || status=$?
    case "$status" in
        0)
            git fetch -q origin "+refs/heads/$BASE:refs/remotes/origin/$BASE" \
                "+refs/heads/$branch:refs/remotes/origin/$branch" || die "git fetch origin failed: cannot tell which commits are pushed."
            origin_branch="$(git rev-parse --verify -q "refs/remotes/origin/$branch^{commit}")" || die "origin/$branch is missing after fetch."
            ;;
        2)
            git fetch -q origin "+refs/heads/$BASE:refs/remotes/origin/$BASE" || die "git fetch origin failed: cannot tell which commits are pushed."
            # What `fetch --prune` would do: a leftover tracking ref of a deleted branch must not read as pushed work.
            git update-ref -d "refs/remotes/origin/$branch" 2>/dev/null || true
            ;;
        *) die "git ls-remote origin failed (exit $status): cannot tell which commits are pushed." ;;
    esac
    origin_master="$(git rev-parse --verify -q "refs/remotes/origin/$BASE^{commit}")" || die "origin/$BASE is missing."
    if [ -n "$origin_branch" ]; then
        base_ref="origin/$branch" base_sha="$origin_branch"
        not=("$origin_branch" "$origin_master")
    else
        base_ref="origin/$BASE" base_sha="$origin_master"
        not=("$origin_master")
    fi

    rows="$(issue_worktrees "$number")"
    dir=""
    if [ -n "$rows" ]; then
        # Saved work can hold anything the agents wrote: readable by this user only.
        umask 077
        mkdir -p "$CACHE_DIR/issue-$number"
        # Absolute: git -C <worktree> resolves relative output paths against the worktree.
        dir="$(cd "$CACHE_DIR/issue-$number" && pwd -P)/salvage-$(date -u +%Y%m%dT%H%M%SZ)"
        mkdir "$dir" || die "$dir already exists: run salvage again in a second."
    fi
    while IFS=$'\t' read -r path head local_branch missing; do
        [ -n "$path" ] || continue
        [ "$head" != - ] || die "No HEAD for worktree $path."
        sub="$dir/$(basename "$path")"
        [ ! -e "$sub" ] || sub="$sub-${#entries[@]}"
        mkdir "$sub"

        # Commits already on origin/<base> count on neither side: a worktree cut from a newer <base> is not "ahead".
        ahead="$(git rev-list --count "$head" --not "${not[@]}")"
        behind="$(git rev-list --count "$base_sha" --not "$head" "$origin_master")"
        case "$((ahead > 0))$((behind > 0))" in
            00) relation=equal ;;
            10) relation=ahead ;;
            01) relation=behind ;;
            *) relation=diverged ;;
        esac
        commits="$(git log --no-color --reverse --format='%H%x09%s' "$head" --not "${not[@]}" \
            | jq -Rsc 'split("\n") | map(select(length > 0) | capture("^(?<sha>[0-9a-f]+)\t(?<subject>.*)$"))')"

        bundle=""
        if [ "$ahead" -gt 0 ]; then
            bundle="$sub/commits.bundle"
            bundle_commits "$bundle" "$head" "${not[@]}"
        fi

        changed="[]" untracked="[]" skipped="[]" patch="" tarball=""
        if [ "$missing" = - ]; then
            # Explicit options: user diff settings (colour, external drivers, no prefixes, renames) must not break
            # `git apply` or make the patch differ from `changed`.
            git -C "$path" diff --binary --no-color --no-ext-diff --no-textconv --no-renames --src-prefix=a/ --dst-prefix=b/ \
                HEAD -- . "${NO_ENV[@]}" >"$sub/changes.patch"
            if [ -s "$sub/changes.patch" ]; then patch="$sub/changes.patch"; else rm -f "$sub/changes.patch"; fi
            changed="$(git -C "$path" diff --name-only --no-renames --no-color -z HEAD -- . "${NO_ENV[@]}" | json_paths)"
            untracked="$(untracked_files "$path" . "${NO_ENV[@]}" | json_paths)"
            skipped="$({
                git -C "$path" diff --name-only --no-renames --no-color -z HEAD -- "${ONLY_ENV[@]}"
                untracked_files "$path" "${ONLY_ENV[@]}"
            } | json_paths)"
            if [ "$untracked" != "[]" ]; then
                tarball="$sub/untracked.tar"
                untracked_files "$path" . "${NO_ENV[@]}" | tar -cf "$tarball" -C "$path" --null -T -
            fi
        else
            log "Worktree $path is gone: only its commits can be saved."
        fi

        entries+=("$(jq -nc --arg path "$path" --arg head "$head" --arg local_branch "$local_branch" \
            --argjson missing "$([ "$missing" = - ] && echo false || echo true)" --arg base "$base_ref" \
            --arg base_sha "$base_sha" --arg relation "$relation" --argjson ahead "$ahead" --argjson behind "$behind" \
            --argjson commits "$commits" --argjson changed "$changed" --argjson untracked "$untracked" \
            --argjson skipped "$skipped" --arg sub "$sub" --arg patch "$patch" --arg tarball "$tarball" --arg bundle "$bundle" \
            '{path: $path, head: $head, local_branch: (if $local_branch == "-" then null else ($local_branch | sub("^refs/heads/"; "")) end),
              missing: $missing, base: $base, base_sha: $base_sha, relation: $relation, ahead: $ahead, behind: $behind,
              commits: $commits, changed: $changed, untracked: $untracked, skipped: $skipped,
              saved: {dir: $sub, patch: ($patch | select(. != "") // null), untracked: ($tarball | select(. != "") // null),
                bundle: ($bundle | select(. != "") // null)}}')")
        log "Salvaged $path: $ahead commit(s) not on origin, $(jq length <<<"$changed") changed and $(jq length <<<"$untracked") untracked file(s), $(jq length <<<"$skipped") .env file(s) skipped."
    done <<<"$rows"

    result="$(printf '%s\n' "${entries[@]}" | jq -sc --argjson issue "$number" --arg branch "$branch" \
        --arg origin_branch "$origin_branch" --arg origin_master "$origin_master" --arg dir "$dir" \
        '{issue: $issue, branch: $branch, origin_branch: ($origin_branch | select(. != "") // null),
          origin_master: $origin_master, dir: ($dir | select(. != "") // null), worktrees: .}')"
    [ -z "$dir" ] || printf '%s\n' "$result" >"$dir/salvage.json"
    printf '%s\n' "$result"
}

# JSON array of the files under database/migrations that differ between two commits of repository $1; a failing git
# diff is an error, never «no migrations».
changed_migrations() {
    local files
    files="$(git -C "$1" diff --name-only --no-relative "$2" "$3" -- database/migrations)" || die "git diff failed in $1 (exit $?)."
    jq -Rsc 'split("\n") | map(select(length > 0))' <<<"$files"
}

# changed_any REPO OLD NEW PATH...: true if any PATH differs between two commits, false otherwise; a failing git diff is
# an error.
changed_any() {
    local repo="$1" old="$2" new="$3" files
    shift 3
    files="$(git -C "$repo" diff --name-only --no-relative "$old" "$new" -- "$@")" || die "git diff failed in $repo (exit $?)."
    if [ -n "$files" ]; then echo true; else echo false; fi
}

# The record of the last update of the main checkout: {old, target, completed, planned, owner, started_at, steps, notes,
# failed, finished_at}; planned says that its steps were decided (an empty list included). sync-main <owner> opens it (completed false) right before it moves the main checkout, after-merge-done
# closes it; while it is open, merge refuses (check pending) and the next sync-main <owner> finishes that update first.
LAST_SYNC="$CACHE_DIR/last-sync.json"
SYNC_RECORD_JQ='
def sha40: type == "string" and test("\\A[0-9a-f]{40}\\z");
def record: type == "object" and (.old | sha40) and (.target | sha40) and (.completed | type) == "boolean"
    and (.planned | type) == "boolean" and (.steps | type) == "array" and (.notes | type) == "array";
'

# The open record as one JSON line, nothing when there is no file or its record is closed. A file that cannot be read,
# is empty or holds anything but one record is an error, never «no record»: merge would skip the check pending.
open_sync_record() {
    [ -e "$LAST_SYNC" ] || return 0
    jq -c -s "$SYNC_RECORD_JQ"'if length == 1 and (.[0] | record) then .[0] | select(.completed == false) else error("not one record") end' \
        "$LAST_SYNC" || die "$LAST_SYNC is not a record of an update of the main checkout: the owner looks at it and removes it by hand."
}

# Writes record $1 atomically (a temporary file in the same directory, then a rename) — only a valid record: a failed
# producer upstream must never replace an open record with nothing.
write_sync_record() {
    local tmp
    jq -e "$SYNC_RECORD_JQ"'record' >/dev/null 2>&1 <<<"$1" || die "Refusing to write an invalid record of the update: «$1»."
    mkdir -p "$CACHE_DIR"
    tmp="$(mktemp "$CACHE_DIR/.last-sync.XXXXXXXX")"
    printf '%s\n' "$1" >"$tmp"
    mv -f "$tmp" "$LAST_SYNC"
}

# worktree_status MAIN: `git status --porcelain` of the main checkout into WORKTREE_STATUS (empty: clean); a failing git
# status is an error, never «clean». Called plainly, never in a condition, so that errexit holds inside.
WORKTREE_STATUS=""
worktree_status() {
    WORKTREE_STATUS="$(git -C "$1" status --porcelain)" || die "git status failed in $1 (exit $?)."
}

# fast_forward MAIN TARGET: moves the checked-out <base> of the main checkout to TARGET, a descendant of its HEAD, and
# checks that HEAD is TARGET afterwards; a failure is an error, not «diverged» (the ancestry was checked before).
fast_forward() {
    local head
    git -C "$1" merge -q --ff-only "$2" || die "git merge --ff-only $2 failed in $1 (exit $?)."
    head="$(git -C "$1" rev-parse HEAD)"
    [ "$head" = "$2" ] || die "The main checkout $1 is at $head after the fast-forward, not at $2."
}

# is_ancestor MAIN A B: 0 when A is an ancestor of B, 1 when not; any other git failure is an error.
is_ancestor() {
    local status=0
    git -C "$1" merge-base --is-ancestor "$2" "$3" || status=$?
    case "$status" in
        0 | 1) return "$status" ;;
        *) die "git merge-base failed in $1 (exit $status)." ;;
    esac
}

# The after_merge steps of the config for the range $2..$3 of main checkout $1, as {steps: [{i, run, cwd}], notes: [...]}.
# A step counts when every condition holds: if_changed — git diff --name-only <old> <new> -- <paths> is not empty;
# if_running — docker ps finds the container by its exact name. Each command of `run` becomes one step, in order; a
# `note` becomes a note. The kit runs none of them: the coordinator does, one call per step. A git or docker command
# that fails is an error: no condition is guessed, the update stays open and the next sync-main <owner> plans it again.
after_merge_plan() {
    local main="$1" old="$2" new="$3" count i step cond container running changed plan='{"steps":[],"notes":[]}'
    local -a paths
    count="$(jq '.after_merge | length' <<<"$AQ_RESOLVED")"
    for ((i = 0; i < count; i++)); do
        step="$(jq -c --argjson i "$i" '.after_merge[$i]' <<<"$AQ_RESOLVED")"
        cond="$(jq 'has("if_changed")' <<<"$step")"
        if [ "$cond" = true ]; then
            json_list paths .if_changed "$step"
            changed="$(git -C "$main" diff --name-only --no-relative "$old" "$new" -- "${paths[@]}")" \
                || die "git diff $old $new failed in $main (exit $?): the after-merge steps are not planned."
            [ -n "$changed" ] || continue
        fi
        cond="$(jq 'has("if_running")' <<<"$step")"
        if [ "$cond" = true ]; then
            container="$(jq -r .if_running <<<"$step")"
            # The names of the running containers, compared literally: docker's name filter is a regular expression.
            running="$(docker ps --format '{{.Names}}')" \
                || die "docker ps failed (exit $?): cannot tell whether $container runs, the after-merge steps are not planned."
            grep -qxF -- "$container" <<<"$running" || continue
        fi
        plan="$(jq -c --argjson step "$step" --arg cwd "$main" '
            if $step | has("run") then .steps += [$step.run[] | {run: ., cwd: $cwd}] else .notes += [$step.note] end
            | .steps |= (to_entries | map(.value + {i: .key}))' <<<"$plan")"
    done
    printf '%s\n' "$plan"
}

# The answer of sync-main as one JSON line, from the locals of the caller: old and new are the local <base> before and
# after (the old keys keep their meaning), steps and notes come from plan.
sync_json() {
    local migrations composer npm front image steps notes
    migrations="$(changed_migrations "$main" "$old" "$new")"
    composer="$(changed_any "$main" "$old" "$new" composer.json composer.lock)"
    npm="$(changed_any "$main" "$old" "$new" package.json package-lock.json)"
    front="$(changed_any "$main" "$old" "$new" package.json package-lock.json vite.config.js resources/js resources/css resources/views)"
    image="$(changed_any "$main" "$old" "$new" Dockerfile docker/app .dockerignore docker-compose.yml docker-compose.override.yml)"
    steps="$(jq -c .steps <<<"$plan")"
    notes="$(jq -c .notes <<<"$plan")"
    # jq builds the line: a branch name may hold quotes. The keys and their order are the old ones, steps and notes last.
    jq -nc --arg action "$action" --arg branch "$branch" --arg old "$old" --arg new "$new" --argjson migrations "$migrations" \
        --argjson composer "$composer" --argjson npm "$npm" --argjson front "$front" --argjson image "$image" \
        --argjson steps "$steps" --argjson notes "$notes" \
        '{action: $action, branch: $branch, old: $old, new: $new, migrations: $migrations, composer: $composer, npm: $npm,
          front: $front, image: $image, steps: $steps, notes: $notes}'
}

# Step 7 of SKILL.md. The main checkout moves only by fast-forward: on <base> with a clean status its working tree, on
# another branch only the local <base> ref; anything else changes nothing. Whether <base> can move forward is decided by
# ancestry; a git command that fails is an error (exit 1), never «diverged». The action keeps the old precedence: on
# <base> a dirty status wins over up-to-date and diverged.
# With <owner> (the holder of the merge lock) everything that reads or changes the record or the main checkout happens
# under the merge mutex, after checking that <owner> still holds the lock — a coordinator whose lease another one broke
# stops there. A fast-forward of the working tree is recorded in last-sync.json first and the answer lists the
# after_merge steps for old..new and the notes; an open record from an interrupted update is finished first
# (sync_recover), without the network. Without <owner> (the old project copies' call) nothing is recorded and steps
# and notes are empty.
cmd_sync_main() {
    local owner="${1:-}" main status holder flag
    main="$(dirname "$(common_dir)")"
    if [ -z "$owner" ]; then
        # The old copies' call (through the shim of a switched project): as before, but never past an update the kit
        # recorded and has not finished — it would leave that record behind HEAD for good. Under the mutex, like the
        # kit's own updates.
        git -C "$main" fetch -q origin "+refs/heads/$BASE:refs/remotes/origin/$BASE" || die "git fetch origin $BASE failed in $main."
        (
            local record
            flock -w 120 7 || die "Could not take $(common_dir)/agent-merge.mutex."
            record="$(open_sync_record)"
            [ -z "$record" ] || die "An update of the main checkout to $(jq -r .target <<<"$record") recorded by the kit is open: finish it with sync-main <owner> (step 7 of the agent-queue skill)."
            sync_update "$main" ""
        ) 7>"$(common_dir)/agent-merge.mutex"
        return 0
    fi
    status=0
    holder="$(merge_lock_renew "$owner")" || status=$?
    case "$status" in
        0) ;;
        2) die "The merge lock is held by '${holder:-nobody}', not '$owner': sync-main <owner> runs under the caller's merge lock." ;;
        *) die "Could not read the merge lock (exit $status)." ;;
    esac
    # An open record is finished at once, without the network: its target was fetched when the record was opened. With
    # no open record the section only says so in the flag file: fetch outside the mutex, then update under it. (Plain
    # calls, never in a condition: errexit must stay in force inside them.)
    flag="$(mktemp)"
    sync_locked "$main" "$owner" recover-only "$flag"
    if [ ! -s "$flag" ]; then
        rm -f "$flag"
        return 0
    fi
    rm -f "$flag"
    # Fully qualified refspecs: a base branch called «tag» or one that shares its name with a tag stays a branch.
    git -C "$main" fetch -q origin "+refs/heads/$BASE:refs/remotes/origin/$BASE" || die "git fetch origin $BASE failed in $main."
    sync_locked "$main" "$owner" update ""
}

# sync_locked MAIN OWNER recover-only|update FLAG: under the merge mutex, after checking that OWNER still holds the merge
# lock, finishes an open record (sync_recover) — or, with no record, writes «none» into FLAG (recover-only) or updates
# (update).
sync_locked() {
    local main="$1" owner="$2" mode="$3" flag="$4" lock
    lock="$(common_dir)/agent-merge.lock"
    (
        local holder record
        flock -w 120 7 || die "Could not take $(common_dir)/agent-merge.mutex."
        holder="$(read_lock_holder "$lock")" || die "Cannot read $lock."
        [ "$holder" = "$owner" ] || die "The merge lock is held by '${holder:-nobody}' now, not '$owner': nothing changed."
        record="$(open_sync_record)"
        if [ -n "$record" ]; then
            sync_recover "$main"
        elif [ "$mode" = recover-only ]; then
            printf 'none\n' >"$flag"
        else
            sync_update "$main" "$owner"
        fi
    ) 7>"$(common_dir)/agent-merge.mutex"
}

# sync_update MAIN [OWNER]: one update from the fetched origin/<base>; with OWNER a fast-forward of the working tree is
# recorded and its steps planned. Prints the answer.
sync_update() {
    local main="$1" owner="$2" branch old new target action plan='{"steps":[],"notes":[]}' record
    branch="$(git -C "$main" branch --show-current)" || die "git branch failed in $main."
    old="$(git -C "$main" rev-parse --verify -q "refs/heads/$BASE")" || die "$main has no local branch $BASE."
    target="$(git -C "$main" rev-parse --verify -q "refs/remotes/origin/$BASE")" || die "origin/$BASE is missing in $main."
    if [ "$branch" != "$BASE" ]; then
        if [ "$old" = "$target" ]; then
            action=up-to-date
        elif is_ancestor "$main" "$old" "$target"; then
            # A local fetch: no network, fast-forward only, and git refuses a branch checked out in another worktree.
            git -C "$main" fetch -q . "refs/remotes/origin/$BASE:refs/heads/$BASE" \
                || die "Could not move the local $BASE of $main to $target (exit $?)."
            action=ref-only
        else
            action=diverged
        fi
    elif worktree_status "$main" && [ -n "$WORKTREE_STATUS" ]; then
        action=dirty
    elif [ "$old" = "$target" ]; then
        action=up-to-date
    elif ! is_ancestor "$main" "$old" "$target"; then
        action=diverged
    else
        if [ -n "$owner" ]; then
            record="$(jq -nc --arg old "$old" --arg target "$target" --arg owner "$owner" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
                '{old: $old, target: $target, completed: false, planned: false, owner: $owner, started_at: $at, steps: [], notes: []}')"
            write_sync_record "$record"
        fi
        fast_forward "$main" "$target"
        action=pulled
        if [ -n "$owner" ]; then
            sync_steps "$main" "$old" "$target"
            [ "$STEPS_PLANNED" = yes ] || action=pending
        fi
    fi
    new="$(git -C "$main" rev-parse "refs/heads/$BASE")"
    sync_json
}

# sync_steps MAIN OLD TARGET: plans the after_merge steps of OLD..TARGET into the caller's `plan` and writes them into
# the open record (planned true) — only while the main checkout is on <base>, clean and at TARGET. Otherwise nothing is
# planned: a note, the record stays unplanned (after-merge-done refuses it) and STEPS_PLANNED is «no» — the caller
# answers pending, never «pulled» with no steps. Called plainly, never in a condition, so that errexit holds inside.
STEPS_PLANNED=""
sync_steps() {
    local main="$1" from="$2" to="$3" head current record clean=yes
    STEPS_PLANNED=no
    head="$(git -C "$main" rev-parse HEAD)"
    current="$(git -C "$main" branch --show-current)" || die "git branch failed in $main."
    worktree_status "$main"
    [ -z "$WORKTREE_STATUS" ] || clean=no
    if [ "$current" != "$BASE" ] || [ "$head" != "$to" ] || [ "$clean" = no ]; then
        plan="$(jq -c --arg r "${from:0:12}..${to:0:12}" '.notes += ["шаги после влития для \($r) не решены: основной чекаут не на базовой ветке, не чистый или не на \($r | split("..") | last) — нужен владелец"]' <<<"$plan")"
        return 0
    fi
    [ "$from" = "$to" ] || plan="$(after_merge_plan "$main" "$from" "$to")"
    record="$(open_sync_record)"
    [ -n "$record" ] || die "The record of the update $from..$to is gone."
    record="$(jq -c --argjson plan "$plan" '.steps = $plan.steps | .notes = $plan.notes | .planned = true' <<<"$record")"
    write_sync_record "$record"
    STEPS_PLANNED=yes
}

# sync_recover MAIN: the open record {old, target} of an update that did not finish is finished first, only while the
# main checkout is on <base> and clean. HEAD at target — the steps for old..target again; HEAD at old — the fast-forward
# to target again; anything else — no steps, the record is kept and the note asks for the owner (action pending). old
# and new of the answer are the local <base> before and after this call. Prints the answer.
sync_recover() {
    local main="$1" branch old new target from head range action plan='{"steps":[],"notes":[]}' record
    record="$(open_sync_record)"
    from="$(jq -r .old <<<"$record")"
    target="$(jq -r .target <<<"$record")"
    range="${from:0:12}..${target:0:12}"
    # old and new of the answer are the local <base> before and after this call, as for any update.
    old="$(git -C "$main" rev-parse "refs/heads/$BASE")"
    branch="$(git -C "$main" branch --show-current)" || die "git branch failed in $main."
    head="$(git -C "$main" rev-parse HEAD)"
    action=pending
    worktree_status "$main"
    if [ "$branch" != "$BASE" ] || [ -n "$WORKTREE_STATUS" ]; then
        plan="$(jq -c --arg r "$range" --arg b "$BASE" '.notes += ["незавершённое обновление основного чекаута \($r): он не на \($b) или не чистый — шаги не выполнены, нужен владелец"]' <<<"$plan")"
    elif [ "$(jq -r .planned <<<"$record")" = true ] && [ "$head" = "$target" ]; then
        # Planned already: the recorded steps as they were decided, never decided again — a step may have changed what
        # its own condition reads (a container stopped by the step before the coordinator died).
        action=pulled
        plan="$(jq -c --arg r "$range" '{steps: .steps, notes: (["продолжено незавершённое обновление основного чекаута \($r): шаги из записи"] + .notes)}' <<<"$record")"
    elif [ "$(jq -r .planned <<<"$record")" != true ] && { [ "$head" = "$target" ] || [ "$head" = "$from" ]; }; then
        if [ "$head" = "$from" ]; then
            git -C "$main" cat-file -e "$target^{commit}" 2>/dev/null || die "The commit $target of the open record is not in $main."
            fast_forward "$main" "$target"
        fi
        action=pulled
        sync_steps "$main" "$from" "$target"
        [ "$STEPS_PLANNED" = yes ] || action=pending
        plan="$(jq -c --arg r "$range" '.notes = ["продолжено незавершённое обновление основного чекаута \($r)"] + .notes' <<<"$plan")"
    else
        plan="$(jq -c --arg r "$range" '.notes += ["незавершённое обновление основного чекаута \($r), HEAD другой: нужен владелец"]' <<<"$plan")"
    fi
    new="$(git -C "$main" rev-parse "refs/heads/$BASE")"
    sync_json
}

# after-merge-done <owner> <target> [--failed <i>...]: closes the open record of the update to <target> once the
# coordinator has run its steps; the steps that failed are kept in it (they go into the final comment). Under the merge
# mutex it checks that <owner> holds the merge lock, the open record is the update to <target> and the main checkout is
# at <target>; otherwise — a late or foreign confirmation — exit 1 and the record stays as it is.
cmd_after_merge_done() {
    local owner="${1:-}" target="${2:-}" arg main lock failed="[]"
    if [ -z "$owner" ] || ! is_sha "$target"; then
        die "usage: agent-queue after-merge-done <owner> <target SHA> [--failed <step index>...]"
    fi
    shift 2
    for arg in "$@"; do
        case "$arg" in
            --failed) ;;
            *)
                [[ "$arg" =~ ^[0-9]+$ ]] || die "A step index expected after --failed, got '$arg'."
                failed="$(jq -c --argjson i "$arg" '. + [$i] | unique' <<<"$failed")"
                ;;
        esac
    done
    main="$(dirname "$(common_dir)")"
    lock="$(common_dir)/agent-merge.lock"
    (
        flock -w 120 7 || die "Could not take $(common_dir)/agent-merge.mutex."
        local holder record head bad closed
        holder="$(read_lock_holder "$lock")" || die "Cannot read $lock."
        [ "$holder" = "$owner" ] || die "The merge lock is held by '${holder:-nobody}', not '$owner': not confirmed."
        record="$(open_sync_record)"
        [ -n "$record" ] || die "No open update of the main checkout in $LAST_SYNC: a late confirmation, nothing changed."
        [ "$(jq -r .target <<<"$record")" = "$target" ] \
            || die "The open update of the main checkout goes to $(jq -r .target <<<"$record"), not $target: nothing changed."
        [ "$(jq -r .planned <<<"$record")" = true ] \
            || die "The steps of the update to $target were never planned (sync-main answered pending): nothing changed."
        head="$(git -C "$main" rev-parse HEAD)"
        [ "$head" = "$target" ] || die "The main checkout is at $head, not $target: nothing changed."
        bad="$(jq -r --argjson failed "$failed" '.steps as $steps | [$failed[] | select(. >= ($steps | length)) | tostring] | join(", ")' \
            <<<"$record")"
        [ -z "$bad" ] || die "No step $bad in the open record."
        closed="$(jq -c --argjson failed "$failed" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
            '.completed = true | .failed = [.steps[] | select(.i as $i | $failed | index($i))] | .finished_at = $at' <<<"$record")"
        write_sync_record "$closed"
        log "Update of the main checkout to $target closed$([ "$failed" = "[]" ] || echo ", failed steps: $failed")."
    ) 7>"$(common_dir)/agent-merge.mutex"
}

# The lock of claim (agent-queue.lock in the git common dir) serialises every write that decides who leads a task: a
# claim, the hand-over to the task agent (confirm), the starting session's writes (starter) and the kit's own label
# changes (block, release, autopilot defer). So no claim, confirmation or label change of the kit falls between the read
# and the write of another (#54, review round 1). A label the owner changes by hand is outside it: the ownership check
# of the skill reads it.
queue_lock() {
    exec 8>"$(common_dir)/agent-queue.lock"
    flock -w 60 8 || die "Another session holds $(common_dir)/agent-queue.lock."
}
queue_unlock() { exec 8>&-; }

# block_now <issue> <reason-file|->: the comment and the labels of a block; the caller holds the lock of claim.
block_now() {
    gh issue comment "$1" -R "$REPO" --body-file "$2" >/dev/null
    gh issue edit "$1" -R "$REPO" --add-label "$LABEL_BLOCKED" --remove-label "$LABEL_ACTIVE" >/dev/null
    log "Issue #$1 blocked: answer in the issue and remove $LABEL_BLOCKED to put it back in the queue."
}

cmd_block() {
    local number="${1:-}" reason="${2:-}"
    require_issue_number "$number"
    [ -n "$reason" ] || die "usage: agent-queue block <issue> <reason-file|->"
    queue_lock
    block_now "$number" "$reason"
    queue_unlock
}

cmd_release() {
    local number="${1:-}"
    require_issue_number "$number"
    queue_lock
    gh issue edit "$number" -R "$REPO" --remove-label "$LABEL_ACTIVE" >/dev/null
    queue_unlock
}

# --- one agent per task: the starting session, the hand-over, the setup of the worktree and the end (rule v10, #54) ---

# The comments of the hand-over, beside the ownership events of OWNERSHIP_JQ (jq definitions, after it; k is the index of
# a comment in the thread, only the issue author's comments count):
#   attempts       «🤖 Запускаю агента задачи (<starter>): попытка <id>.» — the starting session's right to one launch
#                  of the task agent (starter … attempt), as {k, at, starter, id}
#   resolved($id; $k)  a later comment names the attempt («попытка <id>»): its outcome — the launch recorded, not
#                  recorded, or failed (starter … launched | failed)
#   open_attempts($now; $max)  the attempts without an outcome, younger than $max seconds: while one is open no claim
#                  takes the task (cmd_claim) and no second attempt is recorded
#   launches       «🤖 Запустил агента задачи <agent> (<starter>): worktree `<name>` (Orca <instance>) от origin/<base>,
#                  попытка <id>. …» — the starting session's record of the task agent it started for that attempt, as
#                  {k, agent, starter, name, instance, attempt}
#   confirmations  «🤖 Перехват подтверждён (<agent>): агент задачи, запустил <starter>; worktree `<name>` (Orca
#                  <instance>).» — the task agent's (confirm), as {k, agent, starter, name, instance}
#   since($s)      the index of the newest claim or confirmation written by $s (its claim, or its takeover of a silent
#                  predecessor); null without one
#   launched_for($s; $agent; $name; $instance)
#                  a launch of the agent $agent in the worktree $name of the Orca instance $instance, recorded by $s for an
#                  attempt $s recorded after since($s): the task agent was started for the claim $s leads by now — never
#                  for an earlier claim of the same session
#   linked($prev; $it)  a comment links the session $it to $prev: «(<it>, прежде <prev>)», the form a session resumed under
#                  a new handle writes (SKILL.md, «Ownership check»)
HANDOVER_JQ='
def escape: gsub("(?<c>[.*+?()\\[\\]{}|^$\\\\])"; "\\\\\(.c)");
def own_comments: (.author.login) as $a
    | [.comments // [] | to_entries[] | select(.value.author.login == $a) | {k: .key, b: (.value.body // ""), at: .value.createdAt}];
def attempt_id: "[0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}";
def attempts: [own_comments[] | .k as $k | .at as $at | .b
    | capture("^🤖 Запускаю агента задачи \\((?<starter>[^)\\s]+)\\): попытка (?<id>" + attempt_id + ")\\.")
    | . + {k: $k, at: $at}];
def resolved($id; $k): any(own_comments[]; .k > $k and (.b | contains("попытка " + $id)));
def epoch: if type == "string" then (sub("\\.[0-9]+Z$"; "Z") | try fromdateiso8601 catch 0) else 0 end;
def open_attempts($now; $max): own_comments as $c
    | [attempts[] | . as $a | select(any($c[]; .k > $a.k and (.b | contains("попытка " + $a.id))) | not) | select((.at | epoch) > $now - $max)];
def launches: [own_comments[] | .k as $k | .b
    | capture("^🤖 Запустил агента задачи (?<agent>\\S+) \\((?<starter>[^)\\s]+)\\): worktree `(?<name>[^`]+)` \\(Orca (?<instance>[^)\\s]+)\\) от \\S+, попытка (?<attempt>" + attempt_id + ")\\.")
    | . + {k: $k}];
def confirmations: [own_comments[] | .k as $k | .b
    | capture("^🤖 Перехват подтверждён \\((?<agent>[^)\\s]+)\\): агент задачи, запустил (?<starter>[^;\\s]+); worktree `(?<name>[^`]+)` \\(Orca (?<instance>[^)\\s]+)\\)")
    | . + {k: $k}];
def since($s): [own_comments[] | select(.b | test("^🤖 Взял в работу \\(" + ($s | escape) + "\\)")
        or test("^🤖 Предыдущий координатор молчал[^\\n]*? задачу забрал " + ($s | escape) + " и продолжает")
        or test("^🤖 Перехват подтверждён \\(" + ($s | escape) + "\\)")) | .k] | last;
def launched_for($s; $agent; $name; $instance): since($s) as $from | attempts as $atts
    | $from != null and ([launches[] | select(.starter == $s and .agent == $agent and .name == $name and .instance == $instance)
        | . as $l | $atts[] | select(.id == $l.attempt and .starter == $s and .k > $from and .k < $l.k)] | length > 0);
def linked($prev; $it): $prev != null and any(own_comments[]; .b | contains("(" + $it + ", прежде " + $prev + ")"));
'

# ownership_now <issue>: the ownership of the issue as `owner` prints it (OWNERSHIP_JQ), read now, not from the index.
ownership_now() {
    gh issue view "$1" -R "$REPO" --json author,labels,comments \
        | jq -c --arg blocked "$LABEL_BLOCKED" --arg split "$LABEL_SPLIT" --arg active "$LABEL_ACTIVE" "$OWNERSHIP_JQ ownership"
}

# require_word <what> <value>...: each value a word without blanks, backticks, parentheses or semicolons (ids, worktree
# names and Orca instances go into comments the kit parses back).
require_word() {
    local what="$1" value
    shift
    for value in "$@"; do
        [ -n "$value" ] && [[ "$value" != *[[:space:]\`\(\)\;,]* ]] || die "$what: a word without blanks, backticks, parentheses, commas or semicolons expected, got «$value»."
    done
}

# The longest confirm waits for the starting session's record of the launch (starter … launched), and its step.
CONFIRM_WAIT_SECONDS="${AGENT_QUEUE_CONFIRM_WAIT_SECONDS:-300}"
CONFIRM_STEP_SECONDS="${AGENT_QUEUE_CONFIRM_STEP_SECONDS:-15}"
# How long a launch attempt without its outcome holds the task (starter … attempt): longer than any launch with its
# retries takes, and than a task agent of an unrecorded launch waits for its record before it gives up (confirm).
LAUNCH_ATTEMPT_MINUTES="${AGENT_QUEUE_LAUNCH_ATTEMPT_MINUTES:-15}"
[[ "$LAUNCH_ATTEMPT_MINUTES" =~ ^[0-9]{1,4}$ ]] || LAUNCH_ATTEMPT_MINUTES=15
LAUNCH_ATTEMPT_SECONDS=$((10#$LAUNCH_ATTEMPT_MINUTES * 60))

# confirm <owner> <issue> <starter> <worktree name> <instance>: the task agent <owner> takes the task over from the
# starting session <starter> that started it (SKILL.md step 1b). Under the lock of claim it reads the thread now and
# confirms only while <starter> leads the task — the newest ownership event names it, not pending, agent:in-progress, no
# agent:blocked or agent:split — and only for the launch <starter> recorded for an attempt of its present claim
# («🤖 Запустил агента задачи <owner> (<starter>): worktree `<name>` (Orca <instance>) …, попытка <id>.», starter …
# attempt and launched). While <starter> leads and that record is not there yet (the starting session writes it once
# Orca answered) it waits for it, at most AGENT_QUEUE_CONFIRM_WAIT_SECONDS (300). Then it posts «🤖 Перехват
# подтверждён (<owner>): агент задачи, запустил <starter>; worktree `<name>` (Orca <instance>).» and prints the ownership
# (owner's JSON) with confirmed true. A confirmation of that very launch already in the thread (an earlier confirm whose
# answer was lost) counts the same while <owner> leads the active task: confirmed true, nothing written again.
# Otherwise it posts nothing, prints the ownership with confirmed false and exits 4.
cmd_confirm() {
    local owner="${1:-}" number="${2:-}" starter="${3:-}" name="${4:-}" instance="${5:-}" thread state verdict waited=0
    [ -n "$owner" ] && [ -n "$starter" ] && [ -n "$name" ] && [ -n "$instance" ] \
        || die "usage: agent-queue confirm <owner> <issue> <starter> <worktree name> <instance>"
    require_issue_number "$number"
    require_word "Ids, the worktree name and the instance" "$owner" "$starter" "$name" "$instance"
    while :; do
        queue_lock
        thread="$(gh issue view "$number" -R "$REPO" --json author,labels,comments)"
        state="$(jq -c --arg blocked "$LABEL_BLOCKED" --arg split "$LABEL_SPLIT" --arg active "$LABEL_ACTIVE" "$OWNERSHIP_JQ ownership" <<<"$thread")"
        verdict="$(jq -r --arg s "$starter" --arg o "$owner" --arg n "$name" --arg i "$instance" --argjson st "$state" "$HANDOVER_JQ"'
            ($st.pending == false and $st.blocked == false and $st.in_progress == true) as $active
            | if $active and $st.owner == $o
                and any(confirmations[]; .agent == $o and .starter == $s and .name == $n and .instance == $i) then "already"
              elif ($active and $st.owner == $s) | not then "no"
              elif launched_for($s; $o; $n; $i) then "yes" else "wait" end' <<<"$thread")"
        case "$verdict" in
            yes | already)
                [ "$verdict" = already ] \
                    || gh issue comment "$number" -R "$REPO" --body "🤖 Перехват подтверждён ($owner): агент задачи, запустил $starter; worktree \`$name\` (Orca $instance)." >/dev/null
                queue_unlock
                [ "$verdict" = yes ] || log "#$number: $owner confirmed the task already (the same launch) and leads it — nothing written again."
                jq -c --arg o "$owner" '. + {confirmed: true, owner: $o, pending: false}' <<<"$state"
                return 0
                ;;
            no)
                queue_unlock
                jq -c '. + {confirmed: false}' <<<"$state"
                log "#$number is not confirmed for $owner: $starter does not lead it now ($(jq -r '"owner \(.owner), pending \(.pending), blocked \(.blocked), in progress \(.in_progress)"' <<<"$state"))."
                answer 4
                ;;
            wait)
                queue_unlock
                if [ "$waited" -ge "$CONFIRM_WAIT_SECONDS" ]; then
                    jq -c '. + {confirmed: false}' <<<"$state"
                    log "#$number is not confirmed for $owner: $starter recorded no launch of $owner in worktree $name (Orca $instance) for an attempt of its claim within ${CONFIRM_WAIT_SECONDS}s."
                    answer 4
                fi
                [ "$waited" -gt 0 ] || log "Waiting up to ${CONFIRM_WAIT_SECONDS}s for $starter to record the launch of $owner in #$number."
                sleep "$CONFIRM_STEP_SECONDS"
                waited=$((waited + CONFIRM_STEP_SECONDS))
                ;;
            *) die "Could not read the ownership of #$number (jq gave «$verdict»)." ;;
        esac
    done
}

# new_attempt_id: the id of a launch attempt — its UTC time and 8 random hex digits.
new_attempt_id() {
    local random
    random="$(od -An -N4 -tx1 /dev/urandom | tr -d ' \n')" && [[ "$random" =~ ^[0-9a-f]{8}$ ]] || die "Cannot read /dev/urandom."
    printf '%s-%s\n' "$(date -u +%Y%m%dT%H%M%SZ)" "$random"
}

# starter <owner> <issue> takeover | cancel <it> [<instance>] | attempt | launched <attempt> <agent> <worktree name>
#   <instance> | failed <attempt> <file|-> | block <file|->
# The writes of the starting session <owner> that decide who leads the task or may be started (SKILL.md step 1), each
# under the lock of claim, against the thread read now — never against an answer of `owner` read earlier:
#   takeover   «🤖 Перехват подтверждён (<owner>): предыдущий координатор не работает» — only while the claim of <owner>
#              is the newest ownership event and still pending (it took the task from another owner), the issue has
#              agent:in-progress and no label that holds it
#   cancel     «🤖 Повторный захват ошибочный (<owner>): задачу ведёт <it>» — only while the claim of <owner> is the
#              newest and pending, and only for the owner before it: <it> is `previous`, or a comment links <it> to it
#              («(<it>, прежде <previous>)»: a session resumed under a new handle); with <instance>, <it> is `previous`
#              itself and its confirmation names that Orca instance
#   attempt    «🤖 Запускаю агента задачи (<owner>): попытка <id>.» — the right to one launch of the task agent, only
#              while <owner> leads the task (not pending, agent:in-progress, no label that holds it) and no other
#              attempt is open (without its outcome, younger than AGENT_QUEUE_LAUNCH_ATTEMPT_MINUTES, 15): while it is
#              open, no claim takes the task. Prints the ownership with `attempt` (the id) — or, refused, with `open`
#              (the open attempt, null when the refusal is the ownership)
#   launched   the outcome of the attempt <attempt> of <owner> with a launched agent: «🤖 Запустил агента задачи <agent>
#              (<owner>): worktree `<name>` (Orca <instance>) от origin/<base>, попытка <attempt>. …» — the record the
#              task agent's confirm waits for —, only while <owner> leads the task and the attempt is its own, without an
#              outcome, recorded after its present claim; the same record already written is success (nothing written
#              twice), also once the agent took the task over. Otherwise, for its own attempt still open, «🤖 Запуск агента задачи не записан (<owner>), попытка
#              <attempt>: …; агент <agent> (worktree `<name>`, Orca <instance>) её не возьмёт.» and exit 4
#   failed     the outcome of the attempt <attempt> that started no agent the session knows of: «🤖 Запуск агента задачи
#              не удался (<owner>), попытка <attempt>.», then, while <owner> leads the task, its block (the comment
#              from the file + agent:blocked); exit 4 when it leads no more (the outcome written, nothing blocked)
#   block      a block (comment from the file + agent:blocked) — only while <owner> leads the task (pending or not),
#              the issue in progress and not blocked: never one another session or the task agent took over
# Prints the ownership read (owner's JSON) with `done`; exit 4 when the condition does not hold.
cmd_starter() {
    local usage="usage: agent-queue starter <owner> <issue> takeover | cancel <it> [<instance>] | attempt | launched <attempt> <agent> <worktree name> <instance> | failed <attempt> <file|-> | block <file|->"
    local owner="${1:-}" number="${2:-}" what="${3:-}" thread state verdict body="" it="" instance="" agent="" name="" att="" reason=""
    [ -n "$owner" ] && [ -n "$what" ] || die "$usage"
    require_issue_number "$number"
    require_word "The id of the starting session" "$owner"
    case "$what" in
        takeover | attempt) [ "$#" -eq 3 ] || die "$usage" ;;
        cancel)
            [ "$#" -eq 4 ] || [ "$#" -eq 5 ] || die "$usage"
            it="$4" instance="${5:-}"
            require_word "The agent that leads the task" "$it"
            [ -z "$instance" ] || require_word "The Orca instance" "$instance"
            ;;
        launched)
            [ "$#" -eq 7 ] || die "$usage"
            att="$4" agent="$5" name="$6" instance="$7"
            require_word "The task agent, its worktree and its Orca instance" "$agent" "$name" "$instance"
            ;;
        failed | block)
            if [ "$what" = failed ]; then
                [ "$#" -eq 5 ] || die "$usage"
                att="$4" reason="$5"
            else
                [ "$#" -eq 4 ] || die "$usage"
                reason="$4"
            fi
            if [ "$reason" = - ]; then
                # The comment is read before the thread: nothing else of the command reads stdin.
                body="$(cat)" || die "Cannot read the comment from stdin."
            else
                [ -f "$reason" ] || die "Reason file $reason not found."
                body="$(cat -- "$reason")" || die "Cannot read $reason."
            fi
            [ -n "$body" ] || die "The comment of the block is empty."
            ;;
        *) die "$usage" ;;
    esac
    [ -z "$att" ] || [[ "$att" =~ ^[0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}$ ]] || die "The attempt must be the id «starter … attempt» printed, got «$att»."
    queue_lock
    thread="$(gh issue view "$number" -R "$REPO" --json author,labels,comments)"
    state="$(jq -c --arg blocked "$LABEL_BLOCKED" --arg split "$LABEL_SPLIT" --arg active "$LABEL_ACTIVE" "$OWNERSHIP_JQ ownership" <<<"$thread")"
    verdict="$(jq -c --arg me "$owner" --arg what "$what" --arg it "$it" --arg i "$instance" --arg att "$att" --arg agent "$agent" \
        --arg n "$name" --argjson st "$state" --argjson now "$(date +%s)" --argjson max "$LAUNCH_ATTEMPT_SECONDS" "$HANDOVER_JQ"'
        ($st.owner == $me and $st.pending == true) as $mine_pending
        | ($st.owner == $me and $st.pending == false and $st.blocked == false and $st.in_progress == true) as $leads
        | ($st.owner == $me and $st.blocked == false and $st.in_progress == true) as $holds
        | ([attempts[] | select(.id == $att and .starter == $me)] | first) as $mine
        | if $what == "takeover" then {ok: ($mine_pending and $st.blocked == false and $st.in_progress == true)}
          elif $what == "cancel" then
            {ok: ($mine_pending and $st.previous != null
                and (if $i == "" then $st.previous == $it or linked($st.previous; $it)
                     else $st.previous == $it and any(confirmations[]; .agent == $it and .instance == $i) end))}
          elif $what == "attempt" then (open_attempts($now; $max) | first) as $open
            | {ok: ($leads and $open == null), open: $open}
          elif $what == "launched" then
            (any(launches[]; .attempt == $att and .starter == $me and .agent == $agent and .name == $n and .instance == $i)) as $written
            | if $mine == null then {ok: false, outcome: false}
              elif $written then {ok: true, already: true, outcome: false}
              elif resolved($att; $mine.k) then {ok: false, outcome: false}
              else {ok: ($leads and $mine.k > (since($me) // -1)), outcome: true} end
          elif $what == "failed" then {ok: $holds, outcome: ($mine != null and (resolved($att; $mine.k) | not))}
          else {ok: $holds} end' <<<"$thread")"
    jq -e 'type == "object" and (.ok | type) == "boolean"' <<<"$verdict" >/dev/null || die "Could not read the ownership of #$number (jq gave «$verdict»)."
    case "$what:$(jq -r '"\(.ok):\(.already // false):\(.outcome // false)"' <<<"$verdict")" in
        attempt:true:*:*)
            att="$(new_attempt_id)"
            gh issue comment "$number" -R "$REPO" --body "🤖 Запускаю агента задачи ($owner): попытка $att." >/dev/null
            queue_unlock
            jq -c --arg a "$att" '. + {done: true, attempt: $a}' <<<"$state"
            return 0
            ;;
        attempt:false:*:*)
            queue_unlock
            jq -c --argjson v "$verdict" '. + {done: false, attempt: null, open: $v.open}' <<<"$state"
            if [ "$(jq -r '.open != null' <<<"$verdict")" = true ]; then
                log "#$number: no attempt recorded for $owner — the launch $(jq -r '.open | "\(.id) of \(.starter)"' <<<"$verdict") has no outcome yet; no second launch before it."
            else
                log "#$number: no attempt recorded for $owner — it does not lead the task now ($(jq -r '"owner \(.owner), pending \(.pending), blocked \(.blocked), in progress \(.in_progress)"' <<<"$state"))."
            fi
            answer 4
            ;;
        launched:true:true:*)
            queue_unlock
            log "#$number: the launch of $agent for the attempt $att is recorded already — nothing written again."
            jq -c '. + {done: true}' <<<"$state"
            return 0
            ;;
        launched:false:*:true)
            gh issue comment "$number" -R "$REPO" --body "🤖 Запуск агента задачи не записан ($owner), попытка $att: задачу ведёт $(jq -r '.owner // "никто"' <<<"$state")$(jq -r 'if .blocked then ", стоит метка, которая её держит" elif .in_progress | not then ", задача не в работе" else "" end' <<<"$state"); агент $agent (worktree \`$name\`, Orca $instance) её не возьмёт." >/dev/null
            queue_unlock
            jq -c '. + {done: false}' <<<"$state"
            log "#$number: the launch of $agent is not recorded for $owner — it does not lead the task for that attempt now; the outcome of the attempt is written."
            answer 4
            ;;
        failed:*:*:*)
            if [ "$(jq -r .outcome <<<"$verdict")" = true ]; then
                gh issue comment "$number" -R "$REPO" --body "🤖 Запуск агента задачи не удался ($owner), попытка $att." >/dev/null
            fi
            if [ "$(jq -r .ok <<<"$verdict")" = true ]; then
                block_now "$number" - <<<"$body"
                queue_unlock
                jq -c '. + {done: true}' <<<"$state"
                return 0
            fi
            queue_unlock
            jq -c '. + {done: false}' <<<"$state"
            log "#$number: not blocked for $owner — it does not lead the task now ($(jq -r '"owner \(.owner), blocked \(.blocked), in progress \(.in_progress)"' <<<"$state"))."
            answer 4
            ;;
        takeover:true:*:* | cancel:true:*:* | launched:true:false:* | block:true:*:*)
            case "$what" in
                takeover) gh issue comment "$number" -R "$REPO" --body "🤖 Перехват подтверждён ($owner): предыдущий координатор не работает" >/dev/null ;;
                cancel) gh issue comment "$number" -R "$REPO" --body "🤖 Повторный захват ошибочный ($owner): задачу ведёт $it${instance:+, его worktree — Orca $instance}" >/dev/null ;;
                launched) gh issue comment "$number" -R "$REPO" --body "🤖 Запустил агента задачи $agent ($owner): worktree \`$name\` (Orca $instance) от origin/$BASE, попытка $att. Подготовку worktree он запускает сам, задачу дальше ведёт он." >/dev/null ;;
                block) block_now "$number" - <<<"$body" ;;
            esac
            queue_unlock
            jq -c '. + {done: true}' <<<"$state"
            ;;
        *)
            queue_unlock
            jq -c '. + {done: false}' <<<"$state"
            log "#$number: $what not written for $owner — the thread says otherwise now ($(jq -r '"owner \(.owner), pending \(.pending), previous \(.previous), blocked \(.blocked), in progress \(.in_progress)"' <<<"$state"))."
            answer 4
            ;;
    esac
}

# worktree_of <path>: the path as git lists it among the worktrees of this clone, never the main checkout; dies otherwise.
worktree_of() {
    local path list
    path="$(realpath -m -- "$1")" || die "Cannot resolve $1."
    list="$(git worktree list --porcelain)" || die "git worktree list failed."
    [ "$path" != "$AQ_MAIN" ] || die "$path is the main checkout, not a worktree of a task."
    grep -qxF "worktree $path" <<<"$list" || die "$path is no worktree of this clone (git worktree list)."
    printf '%s\n' "$path"
}

# The longest a setup may run (Orca's own wait for a setup is 2 hours too).
SETUP_TIMEOUT_SECONDS="${AGENT_QUEUE_SETUP_TIMEOUT_SECONDS:-7200}"

# setup_of_config: the setup command of a task's worktree, the key worktree_setup of the config (the owner's decision of
# 30.11.2026: the kit's own command, apart from Orca's orca.yaml): sets SETUP_RUN — the command, `<main>` replaced as in
# every command of the config; empty for null (the project needs no setup). The key is required: without it, exit 4
# with the reason (the owner adds it); a failing jq is an error.
SETUP_RUN=""
setup_of_config() {
    local state
    state="$(jq -r 'if has("worktree_setup") | not then "missing" elif .worktree_setup == null then "none" else "run" end' <<<"$AQ_RESOLVED")" \
        || die "Cannot read worktree_setup of the config (jq failed)."
    case "$state" in
        missing)
            log "The config has no key worktree_setup: the owner adds to .agent-queue/config.json either {\"run\": \"<the setup command of a task worktree>\"} or null (the project needs no setup), commits and pushes it. No task is taken and no task worktree is prepared before that."
            answer 4
            ;;
        none) SETUP_RUN="" ;;
        run)
            # A sentinel after the command keeps its trailing line breaks, which a command substitution would drop:
            # the command runs as it is, a final «\» + line break too.
            SETUP_RUN="$(jq -j '.worktree_setup.run + "."' <<<"$AQ_RESOLVED")" || die "Cannot read worktree_setup of the config (jq failed)."
            SETUP_RUN="${SETUP_RUN%.}"
            ;;
        *) die "Cannot read worktree_setup of the config (jq gave «$state»)." ;;
    esac
}

# worktree-setup --check | <worktree> <log>: the setup of a task's worktree — the command `worktree_setup.run` of the
# config, which the kit runs as it is, synchronously, with its exit code (Orca makes the worktree with --setup skip and
# runs no setup there; the kit reads neither orca.yaml nor Orca's settings for it). --check: whether the config names
# one — JSON {check, setup} (setup: the command, null for worktree_setup null); exit 4 when the key is missing. With a
# worktree — a fresh worktree of a task, at a commit of origin/<base> (before the task's own commits) —: opens <log>
# first (a log it cannot write is an error, nothing runs), then runs the command in the worktree with `bash -c`, stdin
# from /dev/null, stdout and stderr into <log>, at most AGENT_QUEUE_SETUP_TIMEOUT_SECONDS (7200); prints {worktree,
# setup, exit, timed_out, log}. Exit 0: it ended with 0, or worktree_setup is null (nothing ran); 3: it failed (`exit`
# its code, 124 when it timed out); 4: the key is missing, or the worktree is not at a commit of origin/<base> — nothing
# ran; 1: an error (git, jq, a log that cannot be written).
cmd_worktree_setup() {
    local first="${1:-}" log="${2:-}" worktree head status timed_out=false
    if [ "$first" = --check ]; then
        [ -z "$log" ] || die "usage: agent-queue worktree-setup --check | <worktree> <log>"
        setup_of_config
        jq -nc --arg x "$SETUP_RUN" '{check: true, setup: (if $x == "" then null else $x end)}'
        return 0
    fi
    [ -n "$first" ] && [ -n "$log" ] || die "usage: agent-queue worktree-setup --check | <worktree> <log>"
    worktree="$(worktree_of "$first")"
    setup_of_config
    git fetch -q origin "+refs/heads/$BASE:refs/remotes/origin/$BASE" || die "git fetch origin $BASE failed."
    head="$(git -C "$worktree" rev-parse --verify -q 'HEAD^{commit}')" || die "$worktree has no commit checked out."
    status=0
    git merge-base --is-ancestor "$head" "refs/remotes/origin/$BASE" || status=$?
    case "$status" in
        0) ;;
        1)
            log "$worktree is at $head, not at a commit of origin/$BASE: the setup runs only in a fresh state of the task's worktree, before its own commits (a worktree Orca made from origin/$BASE, or one reset to origin/$BASE)."
            answer 4
            ;;
        *) die "git merge-base failed (exit $status)." ;;
    esac
    # The log is opened before anything runs: one that cannot be written is an error of the command, never a setup
    # that failed.
    { exec 3>"$log"; } 2>/dev/null || die "Cannot write the log $log: nothing ran."
    if [ -z "$SETUP_RUN" ]; then
        printf 'agent-queue worktree-setup: worktree_setup is null — the project needs no setup, nothing ran\n' >&3 || die "Cannot write the log $log."
        exec 3>&-
        jq -nc --arg w "$worktree" --arg l "$log" '{worktree: $w, setup: null, exit: 0, timed_out: false, log: $l}'
        return 0
    fi
    log "Running the setup of $worktree (worktree_setup.run of the config) — its output goes to $log."
    status=0
    (cd -- "$worktree" && timeout --kill-after=30 "$SETUP_TIMEOUT_SECONDS" bash -c "$SETUP_RUN") </dev/null >&3 2>&3 || status=$?
    exec 3>&-
    [ "$status" != 124 ] && [ "$status" != 137 ] || timed_out=true
    jq -nc --arg w "$worktree" --arg x "$SETUP_RUN" --argjson e "$status" --argjson t "$timed_out" --arg l "$log" \
        '{worktree: $w, setup: $x, exit: $e, timed_out: $t, log: $l}'
    [ "$status" = 0 ] || {
        log "The setup of $worktree failed (exit $status$([ "$timed_out" = false ] || echo ", it ran longer than ${SETUP_TIMEOUT_SECONDS}s")): see $log."
        answer 3
    }
}

# The waits of finish (cmd_finish): for the worktree to be gone once Orca answered «removed», and once Orca's answer was
# lost or unclear (Orca's host keeps deleting after its client stopped waiting: up to 2 minutes of the archive hook
# and 3 of the removal); the attempts to post the final comment and the pause between them.
FINISH_REMOVED_WAIT_SECONDS=60
FINISH_REMOVAL_WAIT_SECONDS="${AGENT_QUEUE_FINISH_REMOVAL_WAIT_SECONDS:-300}"
FINISH_POST_ATTEMPTS="${AGENT_QUEUE_FINISH_POST_ATTEMPTS:-3}"
FINISH_POST_PAUSE_SECONDS="${AGENT_QUEUE_FINISH_POST_PAUSE_SECONDS:-10}"
# The record of one finish (JSON) and where it lives; the parts finish_failed needs without jq.
FINISH="" FINISH_STATE="" FINISH_ID="" FINISH_NAME="" FINISH_KEY="" FINISH_STAGE="" FINISH_BODY="" FINISH_TEXT_POSTED=false
FINISH_RESUMED=false

# finish <owner> <issue> <worktree> <comment-file>: the end of a merged task (SKILL.md step 8), run by the task agent
# as its last action in a process of its own that outlives its session: Orca removes the task's worktree — the agent's
# own — and stops its terminals.
#   0. The comment file is read once, before anything is written; it is never a file finish writes itself (its
#      diagnostics, its record): exit 4, nothing removed or posted.
#   1. The right to finish, before anything is removed (exit 4, nothing removed or posted): the issue is closed and a PR
#      of its branch merged; <owner> leads the task by the thread (owner, not pending); the confirmation of <owner>
#      names the worktree (its last part) and its Orca instance, and Orca shows that very instance at the path now
#      (`orca worktree ps`: worktreeInstanceId) — never a worktree that replaced it at the same path. The instance, its
#      identity key and every stage reached go to the private record finish-state.json beside the comment file.
#   2. `orca worktree rm --worktree identity:<identity key of that instance> --run-hooks` (the project's archive hook
#      runs), then the check that the worktree is gone (git no longer lists it, its directory is gone): up to 60 s after
#      «removed», up to AGENT_QUEUE_FINISH_REMOVAL_WAIT_SECONDS (300) when Orca's answer was lost or unclear — the host
#      may finish the removal after its client stopped waiting.
#   3. Only once it is gone, the config's worktree_cleanup — its `run` in the main checkout, its output searched for
#      `report_if` with jq (the engine the config check uses: a pattern error is told from «no match»).
#   4. The final comment: the comment file with the outcome added, and the line «(finish <id>)» that tells it from any
#      other. GitHub gets only safe words: removed, or Orca's error code (a word, e.g. worktree_archive_hook_failed) and
#      its exit code; a clean-up that failed — its exit code; lines report_if found — how many, with the configured
#      `hint`. Raw output — Orca's answer and message (an archive hook's output rides in it), the clean-up's output, the
#      lines found — goes only to a private file finish-diagnostics-<random>.log of its own beside the comment file
#      (data_rule). Up to AGENT_QUEUE_FINISH_POST_ATTEMPTS (3) sends, AGENT_QUEUE_FINISH_POST_PAUSE_SECONDS (10) apart;
#      before each send after a failed one, the thread is read for the line «(finish <id>)»: a send whose answer was
#      lost is never repeated.
# Run again with the same arguments, it goes on from the stage its record names — after the worktree is gone too: it
# never asks Orca again for a removal it saw done, never runs the clean-up again, never posts the final comment twice.
# Prints {issue, worktree, instance, removed, orca, cleanup: {ran, exit, reported, report_error}, diagnostics,
# commented, stage}. Exit 0 once the comment is posted, also when the removal or the clean-up failed (they are in the
# comment); 4 when it may not finish (the reason on stderr); 1 on an error — the record keeps the stage, and a run with
# the same arguments goes on from it; after the removal was asked, an error is named in the comment too (finish_failed:
# the agent's text with the line «(finish <id>, ошибка)», which a run that goes on finds — the text is never posted
# twice, also when GitHub's answer to that comment was lost), and a jq that could not apply report_if makes exit 1
# after the comment.
cmd_finish() {
    local owner="${1:-}" number="${2:-}" given="${3:-}" comment="${4:-}" real sdir path ok worktree name thread issue_state prs
    local instance ps row row_instance key diag
    [ -n "$owner" ] && [ -n "$given" ] && [ -n "$comment" ] || die "usage: agent-queue finish <owner> <issue> <worktree> <comment-file>"
    require_issue_number "$number"
    require_word "The id of the task agent" "$owner"
    real="$(realpath -e -- "$comment" 2>/dev/null)" && [ -f "$real" ] || die "Comment file $comment not found."
    case "${real##*/}" in
        finish-diagnostics* | finish-state*)
            log "The comment file $comment is $real, a file finish writes itself — its diagnostics or its record never go to GitHub: nothing removed or posted."
            answer 4
            ;;
    esac
    # The agent's text, read once, before anything is written: whatever happens to the file later, this is what is posted.
    FINISH_BODY="$(cat -- "$real")" || die "Cannot read $comment."
    sdir="$(dirname -- "$real")"
    FINISH_STATE="$sdir/finish-state.json"
    path="$(realpath -m -- "$given")" || die "Cannot resolve $given."
    if [ -e "$FINISH_STATE" ]; then
        FINISH="$(jq -c 'if type == "object" and (.stage | type) == "string" then . else error("no record") end' "$FINISH_STATE")" \
            || die "Cannot read the record of finish $FINISH_STATE."
        ok="$(jq -r --argjson n "$number" --arg w "$path" --arg o "$owner" '.issue == $n and .worktree == $w and .owner == $o' <<<"$FINISH")" \
            || die "Cannot read the record of finish $FINISH_STATE."
        if [ "$ok" != true ]; then
            log "$FINISH_STATE records the finish of $(jq -r '"#\(.issue), \(.worktree), \(.owner)"' <<<"$FINISH"): not this one — nothing removed or posted."
            answer 4
        fi
        finish_names || die "Cannot read the record of finish $FINISH_STATE."
        FINISH_RESUMED=true
        [ ! -e "$FINISH_STATE.posted" ] || FINISH_TEXT_POSTED=true
        log "Going on with the finish recorded in $FINISH_STATE, from its stage $FINISH_STAGE."
    else
        worktree="$(worktree_of "$given")"
        name="${worktree##*/}"
        # 1. The right to finish.
        thread="$(gh issue view "$number" -R "$REPO" --json author,state,labels,comments)"
        issue_state="$(jq -r '.state' <<<"$thread")" || die "Cannot read the state of #$number (jq failed)."
        [ "$issue_state" = CLOSED ] || {
            log "#$number is $issue_state: finish ends a merged task — nothing removed."
            answer 4
        }
        prs="$(gh pr list -R "$REPO" --head "$(branch_for "$number")" --state merged --limit 20 --json number,state)"
        ok="$(jq -r 'any(.[]; .state == "MERGED")' <<<"$prs")" || die "Cannot read the pull requests of #$number (jq failed)."
        [ "$ok" = true ] || {
            log "#$number has no merged pull request of $(branch_for "$number"): finish ends a merged task — nothing removed."
            answer 4
        }
        ok="$(jq -r --arg blocked "$LABEL_BLOCKED" --arg split "$LABEL_SPLIT" --arg active "$LABEL_ACTIVE" --arg o "$owner" \
            "$OWNERSHIP_JQ"' ownership | .owner == $o and .pending == false' <<<"$thread")" || die "Cannot read the ownership of #$number (jq failed)."
        [ "$ok" = true ] || {
            log "#$number is not led by $owner now: its worktree is not $owner's to remove — nothing removed."
            answer 4
        }
        instance="$(jq -r --arg o "$owner" --arg n "$name" "$HANDOVER_JQ"'[confirmations[] | select(.agent == $o and .name == $n) | .instance] | last // ""' <<<"$thread")" \
            || die "Cannot read the confirmations of #$number (jq failed)."
        [ -n "$instance" ] || {
            log "No confirmation of $owner in #$number names the worktree $name: it is not $owner's to remove — nothing removed."
            answer 4
        }
        row="$(finish_instance_at "$worktree")" || die "orca worktree ps gave no complete list of worktrees: nothing removed."
        if ! row_instance="$(jq -r .instance <<<"$row")" || ! key="$(jq -r .key <<<"$row")"; then
            die "Cannot read Orca's row of $worktree (jq failed)."
        fi
        [ "$row_instance" = "$instance" ] || {
            log "Orca shows $worktree as instance «$row_instance», not $instance that $owner confirmed: another worktree took its place — nothing removed."
            answer 4
        }
        [ -n "$key" ] || die "Orca shows no identity of the instance $instance of $worktree: nothing removed."
        diag="$(umask 077 && mktemp "$sdir/finish-diagnostics-XXXXXXXX.log")" || die "Cannot create a diagnostics file in $sdir."
        FINISH="$(jq -nc --argjson n "$number" --arg w "$worktree" --arg name "$name" --arg o "$owner" --arg i "$instance" --arg k "$key" \
            --arg d "$diag" --arg id "$(new_attempt_id)" '{issue: $n, worktree: $w, name: $name, owner: $o, instance: $i, key: $k,
                diagnostics: $d, id: $id, stage: "checked", orca: null, orca_exit: null, removed: null,
                cleanup: {ran: false, exit: null, reported: 0, report_error: false, unknown: false}}')" || die "Cannot make the record of finish (jq failed)."
        finish_names || die "Cannot read the record of finish (jq failed)."
        finish_save
    fi
    while :; do
        case "$FINISH_STAGE" in
            checked | removing) finish_remove ;;
            removed) finish_cleanup ;;
            # A clean-up that started and whose end was never recorded: it is not run again; the comment says so.
            cleaning) finish_set '.stage = "cleaned" | .cleanup.ran = true | .cleanup.unknown = true' ;;
            cleaned | not-removed | posting) finish_post ;;
            commented) break ;;
            *) die "The record $FINISH_STATE names no stage of finish («$FINISH_STAGE»)." ;;
        esac
    done
    jq -c '{issue, worktree, instance, removed, orca, cleanup: (.cleanup | {ran, exit, reported, report_error}), diagnostics,
        commented: (.stage == "commented"), stage}' <<<"$FINISH" || die "Cannot print the record of finish (jq failed)."
    if [ "$(jq -r '.cleanup.report_error' <<<"$FINISH")" != false ]; then
        log "ERROR: jq could not apply worktree_cleanup.report_if to the clean-up's output (the final comment says so)."
        exit 1
    fi
}

# finish_names: the parts of the record finish_failed needs without jq (FINISH_ID, FINISH_NAME, FINISH_KEY, FINISH_STAGE).
finish_names() {
    FINISH_ID="$(jq -r .id <<<"$FINISH")" && FINISH_NAME="$(jq -r .name <<<"$FINISH")" && FINISH_KEY="$(jq -r .key <<<"$FINISH")" \
        && FINISH_STAGE="$(jq -r .stage <<<"$FINISH")"
}

# finish_save: the record written whole, private, atomically (a run that is cut off leaves the last stage it reached).
finish_save() {
    { (umask 077 && printf '%s\n' "$FINISH" >"$FINISH_STATE.tmp") && mv -f -- "$FINISH_STATE.tmp" "$FINISH_STATE"; } 2>/dev/null \
        || finish_failed "the record $FINISH_STATE cannot be written"
}

# finish_set <jq filter> [jq arguments...]: the record changed by the filter and saved.
finish_set() {
    local filter="$1" next
    shift
    next="$(jq -c "$@" "$filter" <<<"$FINISH")" || finish_failed "jq failed on the record of finish"
    FINISH="$next"
    FINISH_STAGE="$(jq -r .stage <<<"$FINISH")" || finish_failed "jq failed on the record of finish"
    finish_save
}

# finish_instance_at <path>: {instance, key} of the worktree Orca shows at the path now (both empty when none); fails when
# Orca does not answer with a complete list.
finish_instance_at() {
    local ps status=0
    ps="$(orca worktree ps --json 2>&1)" || status=$?
    [ "$status" = 0 ] || return 1
    jq -c --arg w "$1" 'if .ok == true and (.result.worktrees | type) == "array" and .result.truncated != true
        then [.result.worktrees[] | select(.path == $w)] | if length == 1 then .[0] | {instance: (.worktreeInstanceId // ""), key: (.identity.key // "")}
            elif length == 0 then {instance: "", key: ""} else error("several rows") end
        else error("not ok") end' <<<"$ps" 2>/dev/null
}

# finish_gone <worktree> <seconds>: whether the worktree is gone — git lists it no more and its directory is gone —
# waiting up to the seconds for it.
finish_gone() {
    local end=$((SECONDS + $2)) list
    while :; do
        list="$(git worktree list --porcelain)" || finish_failed "git worktree list failed while finish checked the removal"
        if ! grep -qxF "worktree $1" <<<"$list" && [ ! -e "$1" ]; then return 0; fi
        [ "$SECONDS" -lt "$end" ] || return 1
        sleep 1
    done
}

# finish_remove: stage 2 — Orca removes the recorded instance, by its identity key; the outcome recorded.
finish_remove() {
    local worktree instance diag out status=0 said wait row
    if ! worktree="$(jq -r .worktree <<<"$FINISH")" || ! instance="$(jq -r .instance <<<"$FINISH")" || ! diag="$(jq -r .diagnostics <<<"$FINISH")"; then
        finish_failed "jq failed on the record of finish"
    fi
    if [ "$FINISH_STAGE" = removing ]; then
        # Asked before, its end never recorded: Orca may have finished it meanwhile — never asked again when it did.
        if finish_gone "$worktree" 0; then
            finish_set '.stage = "removed" | .removed = true | .orca = "removed-after-no-answer"'
            return 0
        fi
        row="$(finish_instance_at "$worktree")" || finish_failed "orca worktree ps gave no complete list of worktrees"
        row="$(jq -r .instance <<<"$row")" || finish_failed "jq failed on Orca's list of worktrees"
        if [ "$row" != "$instance" ]; then
            # The recorded instance is gone; another one stands at the path now — never this finish's to remove.
            finish_set '.stage = "removed" | .removed = true | .orca = "removed-after-no-answer"'
            return 0
        fi
    fi
    finish_set '.stage = "removing"'
    out="$(orca worktree rm --worktree "identity:$FINISH_KEY" --run-hooks --json 2>&1)" || status=$?
    printf '== orca worktree rm --worktree identity:%s --run-hooks (exit %s)\n%s\n' "$FINISH_KEY" "$status" "$out" >>"$diag" \
        || finish_failed "the diagnostics file cannot be written"
    # Orca's answer read as text and parsed by jq itself: an answer that is no JSON is «no answer», a failing jq an error.
    said="$(jq -Rrs '(try fromjson catch null) | if type == "object" and .ok == true then "removed"
        elif type == "object" and .ok == false then "refused " + (.error.code // "" | if type == "string" and test("^[a-z][a-z0-9_.-]{0,63}$") then . else "error" end)
        else "no-answer" end' <<<"$out")" || finish_failed "jq failed on Orca's answer to the removal"
    case "$said:$status" in
        refused*)
            finish_set '.stage = "not-removed" | .removed = false | .orca = $o | .orca_exit = $e' --arg o "$said" --argjson e "$status"
            return 0
            ;;
        removed:0) wait="$FINISH_REMOVED_WAIT_SECONDS" ;;
        *) wait="$FINISH_REMOVAL_WAIT_SECONDS" ;;
    esac
    if finish_gone "$worktree" "$wait"; then
        finish_set '.stage = "removed" | .removed = true | .orca = $o | .orca_exit = $e' \
            --arg o "$([ "$said:$status" = removed:0 ] && echo removed || echo removed-after-no-answer)" --argjson e "$status"
    else
        finish_set '.stage = "not-removed" | .removed = false | .orca = $o | .orca_exit = $e' \
            --arg o "$([ "$said" = removed ] && [ "$status" = 0 ] && echo still-there || echo no-answer)" --argjson e "$status"
    fi
}

# finish_cleanup: stage 3 — the config's worktree_cleanup, once, after the worktree is gone; its outcome recorded.
finish_cleanup() {
    local run report hint diag out status=0 lines reported=0 report_error=false
    if ! run="$(jq -r '.worktree_cleanup.run // ""' <<<"$AQ_RESOLVED")" || ! report="$(jq -r '.worktree_cleanup.report_if // ""' <<<"$AQ_RESOLVED")" \
        || ! diag="$(jq -r .diagnostics <<<"$FINISH")"; then
        finish_failed "jq failed on worktree_cleanup of the config"
    fi
    if [ -z "$run" ]; then
        finish_set '.stage = "cleaned"'
        return 0
    fi
    finish_set '.stage = "cleaning"'
    out="$(cd -- "$AQ_MAIN" && bash -c "$run" </dev/null 2>&1)" || status=$?
    printf '== worktree_cleanup.run (exit %s)\n%s\n' "$status" "$out" >>"$diag" || finish_failed "the diagnostics file cannot be written"
    if [ -n "$report" ]; then
        # report_if by jq's test, as the config check validates it; a pattern jq cannot apply is an error, never «no match».
        if lines="$(jq -Rr --arg re "$report" 'select(test($re))' <<<"$out" 2>/dev/null)"; then
            if [ -n "$lines" ]; then
                reported="$(grep -c '' <<<"$lines")"
                printf '== lines report_if found\n%s\n' "$lines" >>"$diag" || finish_failed "the diagnostics file cannot be written"
            fi
        else
            report_error=true
        fi
    fi
    finish_set '.stage = "cleaned" | .cleanup = {ran: true, exit: $e, reported: $r, report_error: $re, unknown: false}' \
        --argjson e "$status" --argjson r "$reported" --argjson re "$report_error"
}

# finish_outcome: the outcome of the record in safe words (no output of Orca, of the hook or of the clean-up).
finish_outcome() {
    local hint
    hint="$(jq -r '.worktree_cleanup.hint // ""' <<<"$AQ_RESOLVED")" || return 1
    jq -r --arg hint "$hint" --arg run "$(jq -r '.worktree_cleanup.run // ""' <<<"$AQ_RESOLVED")" '
        (.diagnostics | split("/") | last) as $d
        | " — в \($d) рядом с итоговым комментарием в кэше задачи на машине очереди" as $where
        | if .removed == true then
            (["worktree `\(.name)` удалена."]
             + (if .cleanup.unknown then ["⚠ очистка после удаления worktree (`worktree_cleanup.run` конфига) запускалась, но её итог не записан (finish прервался) — её вывод\($where)."]
                elif .cleanup.ran and .cleanup.exit != 0 then ["⚠ очистка после удаления worktree (`worktree_cleanup.run` конфига) завершилась с кодом \(.cleanup.exit); её вывод\($where)."]
                else [] end)
             + (if .cleanup.reported > 0 then ["⚠ очистка сообщила то, что ищет `worktree_cleanup.report_if` конфига (строк: \(.cleanup.reported); они\($where))."]
                    + (if $hint == "" then [] else [$hint] end) else [] end)
             + (if .cleanup.report_error then ["⚠ вывод очистки не проверен на `worktree_cleanup.report_if`: jq не применил шаблон."] else [] end))
            | join("\n")
          else
            (if (.orca // "") | startswith("refused ") then "⚠ worktree `\(.name)` не удалена: Orca отказала (`\(.orca | ltrimstr("refused "))`, код выхода \(.orca_exit))"
             elif .orca == "still-there" then "⚠ worktree `\(.name)` не удалена: Orca ответила, что удалила её, но через 60 с она ещё на месте"
             else "⚠ worktree `\(.name)` не удалена: Orca не дала ответа (код выхода \(.orca_exit // "—")), и worktree не исчезла" end)
            + " — удалите её в Orca (`orca worktree rm --worktree identity:\(.key) --run-hooks`); ответ Orca\($where)"
            + (if $run == "" then "" else "; очистка после удаления worktree не запускалась" end) + "."
          end' <<<"$FINISH"
}

# finish_posted <marker>: whether a comment of the issue author holds the marker (0 yes, 1 no, 2 the thread not read).
finish_posted() {
    local thread status=0
    thread="$(gh issue view "$number" -R "$REPO" --json author,comments 2>/dev/null)" || return 2
    jq -e --arg m "$1" '(.author.login) as $a | any(.comments[]?; .author.login == $a and ((.body // "") | contains($m)))' <<<"$thread" >/dev/null 2>&1 || status=$?
    case "$status" in 0) return 0 ;; 1) return 1 ;; *) return 2 ;; esac
}

# finish_post: stage 4 — the final comment, once: the agent's text with the outcome (or, when an error of an earlier run
# posted that text already, a comment with the outcome alone), and the line «(finish <id>)».
finish_post() {
    local outcome text marker n check diag was_posting
    marker="(finish $FINISH_ID)"
    if ! diag="$(jq -r .diagnostics <<<"$FINISH")" || ! outcome="$(finish_outcome)"; then
        finish_failed "jq failed on the outcome of finish"
    fi
    finish_error_posted
    if [ "$FINISH_TEXT_POSTED" = true ]; then
        # The agent's text went out with an error of an earlier run (finish_failed, its marker «(finish <id>, ошибка)»):
        # the outcome alone now, with a marker of its own.
        marker="(finish $FINISH_ID, итог)"
        text="🤖 Итог finish: $outcome"
    else
        text="$FINISH_BODY"$'\n\n'"$outcome"
    fi
    text+=$'\n\n'"$marker"
    was_posting=false
    [ "$FINISH_STAGE" != posting ] || was_posting=true
    finish_set '.stage = "posting"'
    for ((n = 1; ; n++)); do
        if [ "$was_posting" = true ] || [ "$n" -gt 1 ]; then
            # An earlier send may have reached GitHub although its answer did not: never the same comment twice.
            check=0
            finish_posted "$marker" || check=$?
            [ "$check" != 0 ] || break
        else
            check=1
        fi
        if [ "$check" = 1 ] && gh issue comment "$number" -R "$REPO" --body-file - <<<"$text" >/dev/null 2>>"$diag"; then
            break
        fi
        if [ "$n" -ge "$FINISH_POST_ATTEMPTS" ]; then
            log "ERROR: the final comment of #$number is not confirmed after $n attempts: run the same finish again — it goes on from its record $FINISH_STATE."
            exit 1
        fi
        sleep "$FINISH_POST_PAUSE_SECONDS"
    done
    finish_set '.stage = "commented"'
}

# finish_error_posted: on a run that goes on from a record, whether an error of an earlier run posted the agent's text
# (finish_failed, the line «(finish <id>, ошибка)») although GitHub's answer was lost: then FINISH_TEXT_POSTED — the
# text is never posted twice. A thread that cannot be read leaves it as it is.
finish_error_posted() {
    [ "$FINISH_RESUMED" = true ] && [ "$FINISH_TEXT_POSTED" != true ] || return 0
    finish_posted "(finish $FINISH_ID, ошибка)" || return 0
    FINISH_TEXT_POSTED=true
    (umask 077 && : >"$FINISH_STATE.posted") 2>/dev/null || true
}

# finish_failed <what>: an error of finish after it confirmed its right to remove the worktree: the record keeps the
# stage reached (a run with the same arguments goes on from it), the final comment — the agent's text once, with the
# line «(finish <id>, ошибка)» — is posted with the error named in safe words, and finish exits 1. Without jq it
# still posts (it then cannot check whether an earlier run's error comment reached GitHub).
finish_failed() {
    log "ERROR: $1."
    finish_error_posted
    if [ "$FINISH_TEXT_POSTED" != true ]; then
        local text="$FINISH_BODY"$'\n\n'"⚠ finish не довёл конец задачи на этапе ${FINISH_STAGE:-—}: $1 — worktree \`$FINISH_NAME\` (\`orca worktree rm --worktree identity:$FINISH_KEY --run-hooks\`). Повторите \`agent-queue finish\` с теми же аргументами в основном чекауте: он продолжит с этого этапа и допишет итог отдельным комментарием."$'\n\n'"(finish $FINISH_ID, ошибка)"
        if gh issue comment "$number" -R "$REPO" --body-file - <<<"$text" >/dev/null 2>&1; then
            FINISH_TEXT_POSTED=true
            (umask 077 && : >"$FINISH_STATE.posted") 2>/dev/null || log "ERROR: $FINISH_STATE.posted cannot be written: a run with the same arguments would post the agent's text again."
        else
            log "ERROR: the final comment of #$number could not be posted either."
        fi
    fi
    exit 1
}

# --- autopilot: the coordinator's commands for a task under the autopilot of an MVP (docs/autopilot.md) --------------

# How long `autopilot defer` defers an issue by default (the agents' limits are reset within the hour), and at most.
DEFER_MINUTES=60
DEFER_MAX_MINUTES=1440

# jq definitions over issues as `gh api repos/<repo>/issues/<n>` prints them, run after MVP_LINES_JQ (the lines «MVP:
# #<E>» and «Часть #<N>»). The other parts the coordinator reads (formats: docs/autopilot.md):
#   section «## Пакеты»    of a plan task: «Задача ставит пакеты: `a`, `b`. …» (enqueue-plan)
#   section «## Только владелец»  of the MVP issue: one «- <item>» line per item, «Ничего.» for none (enqueue-plan)
#   returns                the times the task was started anew: the comments of the owner «🤖 Новая попытка (<coordinator>):
#                          …» (a new attempt after a rebase conflict) and «🤖 Предыдущий координатор молчал … задачу забрал
#                          <coordinator> и продолжает…» (a takeover after a silent coordinator, claim); a deferral, a claim
#                          after it and «🤖 Перехват подтверждён» are no returns
AUTOPILOT_JQ='
# The lines of the section «## <name>» of a body up to the next heading of level 1 or 2; null when there is none.
def section($name):
    ((. // "") | split("\n") | map(sub("\r$"; ""))) as $l
    | ([$l | to_entries[] | select(.value | test("^##\\s+\($name)\\s*$")) | .key] | first) as $s
    | if $s == null then null
      else $l[$s + 1:] as $rest
        | ([$rest | to_entries[] | select(.value | test("^#{1,2}\\s")) | .key] | first) as $e
        | $rest[:($e // ($rest | length))] end;
def package_names:
    (section("Пакеты") // []) | map(select(test("ставит пакеты:")) | split("ставит пакеты:")[1] | split(" Другой пакет")[0]
        | [scan("`([^`]+)`") | .[0]]) | add // [];
def owner_only_items:
    (section("Только владелец") // []) | map(select(test("^\\s*[-*]\\s+\\S")) | sub("^\\s*[-*]\\s+"; "") | sub("\\s+$"; ""));
# The returns of a task as {kind: attempt|takeover, at, by, text} over the comments of the owner that start with «🤖 Новая
# попытка» or «🤖 Предыдущий координатор молчал», as {created_at, body: the first line}; by — the coordinator it names
# (null when the line has none).
def returns_of:
    map(if (.body | startswith("🤖 Новая попытка")) then
            {kind: "attempt", at: .created_at, by: ([.body | capture("^🤖 Новая попытка \\((?<by>[^)]+)\\)") | .by] | first), text: .body}
        else {kind: "takeover", at: .created_at, by: ([.body | capture(" задачу забрал (?<by>\\S+) и продолжает") | .by] | first),
              text: .body} end);
# Over [task, MVP issue or null (the line names no issue of the repository), returns (the comments above), own]: the
# state printed by `autopilot task`. attempts — the new attempts, takeovers — the takeovers, returns — both, history —
# each of them (returns_of), oldest first; own — the worktrees of the project install their own dependencies
# (worktree_dependencies "own" in the config).
def ap_state($owner; $mvp_label; $autopilot_label):
    .[0] as $t | .[1] as $m | (.[2] | returns_of) as $history | .[3] as $own
    | ([$history[] | select(.kind == "attempt")] | length) as $attempts
    | ([$history[] | select(.kind == "takeover")] | length) as $takeovers
    | ($t.body | mvp_refs) as $refs
    | (if $m == null then false
       else ($m | has("pull_request") | not) and $m.user.login == $owner and ([$m.labels[]?.name] | index($mvp_label)) != null end) as $is_mvp
    | (if ($t | has("pull_request")) then "#\($t.number) is a pull request, not a queue issue"
       elif $t.user.login != $owner then "#\($t.number) was not opened by \($owner): not a queue issue"
       elif ($refs | length) == 0 then "#\($t.number) has no line «MVP: #E»: not a task of an MVP"
       elif ($refs | length) > 1 then "#\($t.number) has several lines «MVP: #E» (\($refs | map("#\(.)") | join(", "))): not a task of one MVP"
       elif $m == null then "#\($refs[0]) is not an issue of this repository"
       elif ($is_mvp | not) then "#\($refs[0]) is not an MVP issue (an issue of \($owner) with the label \($mvp_label))"
       elif $m.state != "open" then "the MVP issue #\($refs[0]) is closed"
       elif ([$m.labels[]?.name] | index($autopilot_label)) == null then "the MVP issue #\($refs[0]) has no label \($autopilot_label): the autopilot is off"
       else null end) as $reason
    | {issue: $t.number, mvp: (if ($refs | length) == 1 then $refs[0] else null end), autopilot: ($reason == null),
       reason: $reason, part_of: ($t.body | part_refs | first), attempts: $attempts,
       packages: ($t.body | package_names), packages_in_task: ($reason == null and $own),
       owner_only: (if $is_mvp then ($m.body | owner_only_items) else [] end),
       takeovers: $takeovers, returns: ($attempts + $takeovers), history: $history};
'

# ap_task <issue>: the autopilot state of the issue (ap_state), read from GitHub right now. A failure of gh or jq is an
# error of the command, never «not under the autopilot»; the issues go to jq through stdin (an argument takes at most
# 128 KiB, a body up to 65536 characters).
ap_task() {
    local number="$1" task mvp_ref mvp_json=null returns own
    task="$(issue_rest "$number")"
    [ -n "$task" ] || die "#$number is not an issue of $REPO."
    mvp_ref="$(jq -r "$MVP_LINES_JQ"' mvp_ref // ""' <<<"$task")"
    if [ -n "$mvp_ref" ]; then
        mvp_json="$(issue_rest "$mvp_ref")"
        [ -n "$mvp_json" ] || mvp_json=null
    fi
    # The whole thread, page by page: the new attempts and the takeovers of the owner, oldest first.
    returns="$(gh api "repos/$REPO/issues/$number/comments?per_page=100" --paginate \
        --jq ".[] | select(.user.login == \"$OWNER\" and ((.body // \"\") | startswith(\"🤖 Новая попытка\") or startswith(\"🤖 Предыдущий координатор молчал\")))
            | {created_at, body: (.body | split(\"\n\")[0] | sub(\"\r$\"; \"\"))}" \
        | jq -c -s .)"
    own="$(jq '.worktree_dependencies == "own"' <<<"$AQ_RESOLVED")"
    printf '%s\n' "$task" "$mvp_json" "$returns" "$own" \
        | jq -c -s --arg owner "$OWNER" --arg mvp_label "$LABEL_MVP" --arg autopilot_label "$LABEL_AUTOPILOT" \
            "$MVP_LINES_JQ $AUTOPILOT_JQ"' ap_state($owner; $mvp_label; $autopilot_label)'
}

# ap_require <state>: a command that acts only under the autopilot refuses (exit 4, the reason on stderr) when the issue
# is not under it. Called plainly in the main shell of the command, never in a command substitution: the code is the
# answer.
ap_require() {
    local autopilot reason
    autopilot="$(jq -r .autopilot <<<"$1")"
    if [ "$autopilot" != true ]; then
        reason="$(jq -r .reason <<<"$1")"
        log "REFUSED: $reason. The issue is not under the autopilot: nothing was changed, it goes on as without the autopilot."
        answer 4
    fi
}

# ap_text <variable> <file|->: the text of the file (stdin for «-») into the variable; an unreadable or empty one is an
# error.
ap_text() {
    local -n ap_text_out="$1"
    local source="$2"
    if [ "$source" = - ]; then
        ap_text_out="$(cat)"
    else
        [ -f "$source" ] && [ -r "$source" ] || die "Cannot read $source."
        ap_text_out="$(cat -- "$source")"
    fi
    [[ "$ap_text_out" =~ [^[:space:]] ]] || die "The text of $source is empty."
}

# comment_once <issue> <file> [decision]: the text of <file> as a comment of the issue, unless the owner has posted the
# same text there already (a re-run after a failure posts nothing twice); prints «posted» or «present». With «decision»
# (the text is a decision_text, its last line «Решил Claude Fable (effort max). Журнал решений — задача «MVP» #<E>.»)
# the same decision as an earlier kit posted it counts too: every line but the last exactly the same, and the last one
# the whole service line with a numeric version of Fable — «Решил Claude Fable <digits and dots> (effort max). Журнал
# решений — задача «MVP» #<E>.», the same #<E>. So a decide or a split resumed after an upgrade of the kit posts
# nothing twice; any other text, and a decision whose reasoning or kind differs, is compared exactly, as before.
comment_once() {
    local number="$1" file="$2" decision="${3:-}" found
    [ -z "$decision" ] || [ "$decision" = decision ] || die "comment_once: unknown mode '$decision'."
    found="$(gh api "repos/$REPO/issues/$number/comments?per_page=100" --paginate --jq '.[] | {user: .user.login, body}' \
        | jq -s --arg owner "$OWNER" --rawfile text "$file" --arg decision "$decision" \
            'def norm: gsub("\r"; "") | sub("\\s+$"; "");
             # A decision text: [every line but the last, the log part of the last line]; null for any other text — an
             # empty one (a comment without a body or of blanks only) and a single line included: the lines are counted
             # before the last one is read. The last line is split at «(effort max).», never searched for in the text: a
             # quote of it above is no last line.
             def decision($old):
                 if type != "string" then null
                 else split("\n") as $l
                   | if ($l | length) < 2 then null
                     else ($l[-1] | split(" (effort max). ")) as $p
                       | if ($p | length) == 2
                           and ($p[0] | if $old then test("^Решил Claude Fable [0-9]+(\\.[0-9]+)*$") else . == "Решил Claude Fable" end)
                           and ($p[1] | test("^Журнал решений — задача «MVP» #[0-9]+\\.$"))
                         then [($l[:-1] | join("\n")), $p[1]] else null end
                     end
                 end;
             ($text | norm) as $t
             | (if $decision == "decision" then $t | decision(false) else null end) as $d
             | any(.[]; .user == $owner and (((.body // "") | norm) as $b | $b == $t or ($d != null and ($b | decision(true)) == $d)))')"
    if [ "$found" = true ]; then
        echo present
        return 0
    fi
    gh issue comment "$number" -R "$REPO" --body-file "$file" >/dev/null
    echo posted
}

cmd_autopilot_task() {
    [ "$#" -eq 1 ] || die "usage: agent-queue autopilot task <issue>"
    require_issue_number "$1"
    ap_task "$1"
}

# autopilot decide: Fable's decision, logged in the MVP issue (the decision log) and in the task with the same text. The
# body has the parts «**Вопрос:**», «**Решение:**» and «**Обоснование:**», each at the start of a line; the command adds
# the first line «🤖 Решение по #<issue>: <вопрос|пакет|ревью>» (the daily summary of the driver counts these) and the
# last.
cmd_autopilot_decide() {
    local usage="usage: agent-queue autopilot decide <issue> <question|package|review> <body-file|->"
    local number="${1:-}" kind="${2:-}" source="${3:-}" heading body missing state mvp
    [ "$#" -le 3 ] || die "$usage"
    require_issue_number "$number"
    case "$kind" in
        question) heading=вопрос ;;
        package) heading=пакет ;;
        review) heading=ревью ;;
        *) die "$usage" ;;
    esac
    [ -n "$source" ] || die "$usage"
    ap_text body "$source"
    missing="$(jq -Rrs '[("Вопрос", "Решение", "Обоснование") as $p | select(test("(^|\\n)\\*\\*\($p):\\*\\*") | not)
        | "**\($p):**"] | join(", ")' <<<"$body")"
    [ -z "$missing" ] || die "The decision needs the parts $missing, each at the start of a line (docs/autopilot.md)."
    state="$(ap_task "$number")"
    ap_require "$state"
    mvp="$(jq -r .mvp <<<"$state")"
    decision_post "$number" "$mvp" "$heading" "$body"
}

# decision_text <issue> <E> <kind> <body>: the comment «🤖 Решение по #<issue>: <kind>» with the body and the last line.
decision_text() {
    printf '🤖 Решение по #%s: %s\n\n%s\n\nРешил Claude Fable (effort max). Журнал решений — задача «MVP» #%s.\n' \
        "$1" "$3" "$4" "$2"
}

# decision_json <issue> <E> <in the log: posted|present> <in the issue: posted|present>: {issue, mvp, posted, present}.
decision_json() {
    jq -c -n --argjson issue "$1" --argjson mvp "$2" --arg log "$3" --arg task "$4" \
        '[[$mvp, $log], [$issue, $task]] as $r
         | {issue: $issue, mvp: $mvp, posted: [$r[] | select(.[1] == "posted") | .[0]], present: [$r[] | select(.[1] == "present") | .[0]]}'
}

# decision_post <issue> <E> <kind> <body>: decision_text in the decision log (#E) and in the issue, each once
# (comment_once … decision); prints decision_json. The driver of the autopilot logs Fable's split with the same text (lib/
# autopilot.sh, kind «деление»), each comment after its own check of the autopilot.
decision_post() {
    local number="$1" mvp="$2" heading="$3" body="$4" tmp in_log in_task
    tmp="$(mktemp)"
    # Once: a RETURN trap stays set, and would run again when cmd_autopilot returns.
    trap 'rm -f "$tmp"; trap - RETURN' RETURN
    decision_text "$number" "$mvp" "$heading" "$body" >"$tmp"
    in_log="$(comment_once "$mvp" "$tmp" decision)"
    in_task="$(comment_once "$number" "$tmp" decision)"
    decision_json "$number" "$mvp" "$in_log" "$in_task"
}

# autopilot split: hand the issue over to the driver of the autopilot, which splits it — like block, with the label
# agent:split instead of agent:blocked. A part of a split issue is never split again, nor a task started anew twice
# (returns ≥ 2, «Зацикливание» of docs/autopilot.md): refused, the coordinator blocks it with the history of attempts.
cmd_autopilot_split() {
    local usage="usage: agent-queue autopilot split <issue> <reason-file|->"
    local number="${1:-}" source="${2:-}" reason state part returns attempts takeovers mvp present tmp
    [ "$#" -le 2 ] || die "$usage"
    require_issue_number "$number"
    [ -n "$source" ] || die "$usage"
    ap_text reason "$source"
    state="$(ap_task "$number")"
    ap_require "$state"
    part="$(jq -r '.part_of // empty' <<<"$state")"
    if [ -n "$part" ]; then
        log "REFUSED: #$number is a part of the split issue #$part (the line «Часть #$part»): a part is never split again — block it with the history of its attempts, the owner decides. Nothing was changed."
        answer 4
    fi
    returns="$(jq -r '"\(.returns) \(.attempts) \(.takeovers)"' <<<"$state")"
    read -r returns attempts takeovers <<<"$returns"
    [[ "$returns $attempts $takeovers" =~ ^[0-9]+\ [0-9]+\ [0-9]+$ ]] \
        || die "Could not read the returns of #$number (got '$returns $attempts $takeovers')."
    if [ "$returns" -ge 2 ]; then
        log "REFUSED: #$number was started anew $returns times (new attempts: $attempts, takeovers: $takeovers): a task that came back twice is not taken apart again — block it with the history of its attempts, the owner decides. Nothing was changed."
        answer 4
    fi
    mvp="$(jq -r .mvp <<<"$state")"
    present="$(label_present "$LABEL_SPLIT")"
    [ -n "$present" ] || gh label create "$LABEL_SPLIT" -R "$REPO" --color c5def5 \
        --description 'Автопилот MVP: задача отдана на деление, её делит драйвер автопилота' --force >/dev/null
    tmp="$(mktemp)"
    # Once: a RETURN trap stays set, and would run again when cmd_autopilot returns.
    trap 'rm -f "$tmp"; trap - RETURN' RETURN
    printf '🤖 Отдано на деление (метка `%s`): задачу разделит драйвер автопилота MVP #%s. Worktree задачи остаются — их работу сохранит драйвер.\n\n%s\n' \
        "$LABEL_SPLIT" "$mvp" "$reason" >"$tmp"
    comment_once "$number" "$tmp" >/dev/null
    gh issue edit "$number" -R "$REPO" --add-label "$LABEL_SPLIT" --remove-label "$LABEL_ACTIVE" >/dev/null
    log "Issue #$number handed over to splitting ($LABEL_SPLIT)."
    jq -c -n --argjson issue "$number" --argjson mvp "$mvp" '{issue: $issue, mvp: $mvp}'
}

# autopilot defer: the agents' limits are spent — the issue leaves the queue until the time named in the comment, so
# that the automation does not start coordinators for it in vain (claim and has-work read the comment, JQ_DEFS).
cmd_autopilot_defer() {
    local usage="usage: agent-queue autopilot defer <issue> [minutes]"
    local number="${1:-}" minutes="${2:-$DEFER_MINUTES}" state mvp until tmp
    [ "$#" -le 2 ] || die "$usage"
    require_issue_number "$number"
    [[ "$minutes" =~ ^[0-9]{1,5}$ ]] && [ "$((10#$minutes))" -ge 1 ] && [ "$((10#$minutes))" -le "$DEFER_MAX_MINUTES" ] \
        || die "minutes: a whole number from 1 to $DEFER_MAX_MINUTES expected, got '$minutes'."
    state="$(ap_task "$number")"
    ap_require "$state"
    mvp="$(jq -r .mvp <<<"$state")"
    until="$(date -u -d "+$((10#$minutes)) minutes" +%Y-%m-%dT%H:%M:%SZ)"
    tmp="$(mktemp)"
    # Once: a RETURN trap stays set, and would run again when cmd_autopilot returns.
    trap 'rm -f "$tmp"; trap - RETURN' RETURN
    printf '🤖 Отложено до %s: кончились лимиты агентов. До этого времени (UTC) координаторы задачу не берут, потом её возьмёт следующий.\n' \
        "$until" >"$tmp"
    queue_lock
    gh issue comment "$number" -R "$REPO" --body-file "$tmp" >/dev/null
    gh issue edit "$number" -R "$REPO" --remove-label "$LABEL_ACTIVE" >/dev/null
    queue_unlock
    log "Issue #$number deferred until $until."
    jq -c -n --argjson issue "$number" --argjson mvp "$mvp" --arg until "$until" '{issue: $issue, mvp: $mvp, until: $until}'
}

# --- limits of an MVP under the autopilot (docs/autopilot.md, «Пределы и остановка») ---------------------------------
#
# A task under the autopilot (its one line «MVP: #E», #E an open MVP issue of the owner with agent:mvp and
# agent:autopilot, as `autopilot task` decides) is a new take only while it is queued: claim does not take it, and
# has-work does not count it, while its MVP holds it — the limit in_progress (tasks of #E in progress now: open, labelled
# agent and agent:in-progress, neither agent:blocked nor agent:split) or per_day (tasks of #E with a claim comment of the
# owner, «🤖 Взял в работу (…», created within the last 24 hours; closed tasks too, a takeover is no new take) is
# reached, or the limits block of #E cannot be read (never «no limits»). A stale task — a takeover — is never held. The
# limits are read from #E every time (the owner may change them there). Every other queue issue is claimed as before,
# with no read more: the reads below happen only for tasks with a line «MVP: #E», once per #E and per command.

# jq definitions over an MVP issue and the REST listings of limits_listings, run with JQ_DEFS and PLAN_JQ (plan_jq:
# plan_lines, checklist_parse).
#   limits_of   over a body: {limits: {in_progress, per_day, total}, problem: null} when its limits block — the lines
#               «- `<name>`: <n> …» between <!-- agent-queue:limits --> and <!-- /agent-queue:limits -->, each name
#               once, n a whole number from 1 to 100000 — is whole; {limits: null, problem: <why not>} otherwise
#   mvp_state   the answer of `autopilot limits` (docs/autopilot.md): tasks of #E — issues of the owner (not pull
#               requests) whose one line «MVP: #E» names it (mvp_ref); total — the items of the checklist of #E
LIMITS_JQ='
def limits_of:
    ((. // "") | plan_lines) as $l
    | [$l | to_entries[] | select(.value | test("^<!-- agent-queue:limits -->\\s*$")) | .key] as $s
    | [$l | to_entries[] | select(.value | test("^<!-- /agent-queue:limits -->\\s*$")) | .key] as $e
    | if ($s | length) != 1 or ($e | length) != 1 or $s[0] > $e[0] then
        {limits: null, problem: "its limits markers <!-- agent-queue:limits --> and <!-- /agent-queue:limits --> are missing, repeated or out of order"}
      else
        [$l[$s[0] + 1:$e[0]][] | capture("^\\s*[-*+]\\s+`(?<key>[a-z_]+)`:\\s*(?<value>.*)$")] as $m
        | [("in_progress", "per_day", "total") as $k | [$m[] | select(.key == $k) | .value] as $v
            | if ($v | length) == 0 then "the line «- `\($k)`: <number>» is missing"
              elif ($v | length) > 1 then "`\($k)` is given \($v | length) times"
              else ([$v[0] | capture("^(?<n>[0-9]{1,6})(\\s|$)") | .n | tonumber] | first) as $n
                | if $n == null or $n < 1 or $n > 100000 then "`\($k)`: «\($v[0] | .[:40])» is not a whole number from 1 to 100000"
                  else empty end
              end] as $errors
        | if $errors != [] then {limits: null, problem: ($errors | join("; "))}
          else {limits: ([$m[] | select(.key == "in_progress" or .key == "per_day" or .key == "total")
                    | {key, value: (.value | capture("^(?<n>[0-9]+)") | .n | tonumber)}] | from_entries),
                problem: null} end
      end;
def task_of($n; $owner): (has("pull_request") | not) and .user.login == $owner and mvp_ref == $n;
# Over [MVP issue #$n as `gh api` JSON, the open issues in progress, the issues of the owner updated since $since, the
# claim comments of the owner since $since, the merges since $since (merges_listing)] — each listing null when it was
# not read: then its counts are null. last_closed — the latest close of a task of #$n, with its pull request merged or
# not; last_merged — the latest merge of the pull request of a task of #$n (closing an issue is no merge).
def mvp_state($n; $owner; $since; $labels):
    .[0] as $m | .[1] as $active | .[2] as $recent | .[3] as $claims | .[4] as $merges
    | [$m.labels[]?.name] as $ml
    | (if ($m | has("pull_request")) then "#\($n) is a pull request, not an MVP issue"
       elif $m.user.login != $owner then "#\($n) was not opened by \($owner): not an MVP issue of the queue"
       elif ($ml | index($labels.mvp)) == null then "#\($n) has no label \($labels.mvp): not an MVP issue"
       elif $m.state != "open" then "the MVP issue #\($n) is closed"
       elif ($ml | index($labels.autopilot)) == null then "the MVP issue #\($n) has no label \($labels.autopilot): the autopilot is off"
       else null end) as $reason
    | ($m.body | limits_of) as $lim
    | (($m.body // "") | checklist_parse) as $checklist
    | (if $active == null then null
       else [$active[] | select(task_of($n; $owner) and .state == "open") | [.labels[]?.name] as $l
            | select(($l | index($labels.queued)) != null and ($l | index($labels.active)) != null
                and ($l | index($labels.blocked)) == null and ($l | index($labels.split)) == null) | .number] | unique end) as $in_progress
    | (if $recent == null or $claims == null then null
       else [$recent[], ($active // [])[] | select(task_of($n; $owner)) | .number] as $tasks
         | [$claims[] | select((.created_at | fromdateiso8601) >= $since) | .issue | select(. as $i | $tasks | index($i) != null)]
         | unique end) as $taken
    | (if $recent == null then null
       else [$recent[] | select(task_of($n; $owner) and .state == "closed") | .closed_at | select(. != null)] | max end) as $last_closed
    | (if $merges == null then null
       else [($recent // [])[], ($active // [])[] | select(task_of($n; $owner)) | .number] as $tasks
         | [$merges[] | select(.issue as $i | $tasks | index($i) != null) | .merged_at] | max end) as $last_merged
    | {in_progress: ($in_progress | if . == null then null else length end),
       per_day: ($taken | if . == null then null else length end),
       total: (if $checklist == null then null else $checklist.items | map(.key) | unique | length end)} as $counts
    | (if $lim.limits == null then []
       else [("in_progress", "per_day", "total") as $k | select($counts[$k] != null and $counts[$k] >= $lim.limits[$k]) | $k] end) as $reached
    | {mvp: $n, title: $m.title, state: $m.state, created_at: $m.created_at, autopilot: ($reason == null), reason: $reason,
       blocked: (($ml | index($labels.blocked)) != null), limits: $lim.limits, problem: $lim.problem, counts: $counts,
       tasks_in_progress: $in_progress, tasks_taken: $taken, last_closed: $last_closed, last_merged: $last_merged,
       reached: $reached,
       held: (if $reason != null then [] elif $lim.limits == null then ["limits"] else $reached - ["total"] end)};
# Over an MVP issue #$n (`gh api` JSON) to which enqueue-plan would add the tasks of $plan ($others: its tasks found in the
# listing of the issues of the owner): why the limit total refuses it, nothing when it does not — no agent:autopilot on #$n
# (the limits hold only under the autopilot), no key new to #$n (a recovery re-run), or the count within total. The
# count: the tasks #$n has — the items of its checklist («ещё не в очереди» ones included: planned tasks) and its tasks of
# the listing — plus the keys of the plan it has not.
def total_problem($plan; $others; $n; $label):
    if ([.labels[]?.name] | index($label)) == null then empty
    else
        ((((.body // "") | checklist_parse // {items: []}) | .items | map(.key)) + ($others | map(.key)) | unique) as $have
        | [$plan.tasks[].key | select(. as $k | $have | index($k) == null)] as $new
        | if $new == [] then empty
          else (.body | limits_of) as $lim
            | if $lim.limits == null then
                "MVP #\($n) is under the autopilot (\($label)) and its limit total cannot be read: \($lim.problem). The owner fixes the block «Пределы автопилота» of #\($n)."
              elif ($have | length) + ($new | length) > $lim.limits.total then
                "MVP #\($n) is under the autopilot (\($label)) and its limit total is \($lim.limits.total): it has \($have | length) tasks, the plan adds \($new | length) (\($new | join(", "))) — \(($have | length) + ($new | length)) in all. The owner raises total in the block «Пределы автопилота» of #\($n), or removes \($label)."
              else empty end
          end
    end;
# Over a state of mvp_state that holds: why, in one sentence.
def hold_text:
    "MVP #\(.mvp) is under the autopilot and holds its new tasks: "
    + ([.held[] as $h
        | if $h == "limits" then "its limits cannot be read (\(.problem)) — the owner fixes the block «Пределы автопилота» of #\(.mvp)"
          elif $h == "in_progress" then "the limit in_progress is reached: \(.counts.in_progress) of its tasks are in progress (\(.tasks_in_progress | map("#\(.)") | join(", "))), at most \(.limits.in_progress)"
          else "the limit per_day is reached: \(.counts.per_day) of its tasks were taken within the last 24 hours (\(.tasks_taken | map("#\(.)") | join(", "))), at most \(.limits.per_day)" end]
       | join("; "))
    + " (agent-queue autopilot limits \(.mvp); held:\(.held | join(",")))";
'
# The labels mvp_state reads, as one JSON object.
limit_labels() {
    jq -cn --arg mvp "$LABEL_MVP" --arg autopilot "$LABEL_AUTOPILOT" --arg queued "$LABEL_QUEUED" --arg active "$LABEL_ACTIVE" \
        --arg blocked "$LABEL_BLOCKED" --arg split "$LABEL_SPLIT" \
        '{mvp: $mvp, autopilot: $autopilot, queued: $queued, active: $active, blocked: $blocked, split: $split}'
}

# limits_listings: the three REST listings every count of every MVP comes from, read once per command — never the search
# index, which lags seconds behind a label or a comment: under the claim lock a claim counts what the claim before it
# did. The open issues of the owner in progress (a stale one too, however old); the issues of the owner updated within
# the last 24 hours (a task claimed or closed in that time is one of them); the claim comments of the owner in the
# repository updated within them (the whole thread of every issue, page by page). Any failure — a page included — is an
# error, never a count.
LIMITS_READ=no LIMITS_SINCE=0 LIMITS_ACTIVE=null LIMITS_RECENT=null LIMITS_CLAIMS=null
REST_ISSUE_JQ='.[] | {number, title, state, created_at, closed_at, body: (.body // ""), user: {login: .user.login},
    labels: [.labels[]? | {name}]} + (if has("pull_request") then {pull_request: true} else {} end)'
limits_listings() {
    local now since
    [ "$LIMITS_READ" = no ] || return 0
    now="$(date -u +%s)" || die "Could not read the clock."
    LIMITS_SINCE=$((now - 86400))
    since="$(date -u -d "@$LIMITS_SINCE" +%Y-%m-%dT%H:%M:%SZ)" || die "Could not read the clock."
    LIMITS_ACTIVE="$(gh api "repos/$REPO/issues?state=open&labels=$LABEL_ACTIVE&creator=$OWNER&per_page=100" --paginate \
        --jq "$REST_ISSUE_JQ" | jq -c -s .)" || die "Could not read the issues in progress of $REPO (gh api failed)."
    LIMITS_RECENT="$(gh api "repos/$REPO/issues?state=all&creator=$OWNER&since=$since&per_page=100" --paginate \
        --jq "$REST_ISSUE_JQ" | jq -c -s .)" || die "Could not read the issues of $REPO updated since $since (gh api failed)."
    LIMITS_CLAIMS="$(gh api "repos/$REPO/issues/comments?since=$since&per_page=100" --paginate \
        --jq ".[] | select(.user.login == \"$OWNER\" and ((.body // \"\") | startswith(\"🤖 Взял в работу (\")))
            | {issue: ((.issue_url // \"\") | capture(\"/issues/(?<n>[0-9]+)$\") | .n | tonumber), created_at}" \
        | jq -c -s .)" || die "Could not read the comments of $REPO since $since (gh api failed)."
    LIMITS_READ=yes
}

# merges_listing: LIMITS_MERGES := the merges of queue tasks within the window of limits_listings, as [{issue: <N>,
# merged_at}] — the pull requests from agent/issue-<N> into the base (what `merge` merges) merged since LIMITS_SINCE.
# Read from the closed pull requests into the base, the latest update first, page by page until a page reaches past the
# window: a merge updates its pull request, so one merged within the window comes before any updated earlier — usually
# one call. Read for `autopilot limits` only (last_merged), never by claim, has-work or list. Any failure — a page
# included — is an error, never «no merge».
LIMITS_MERGES=null
merges_listing() {
    local page=1 out merges='[]' more
    [ "$LIMITS_MERGES" = null ] || return 0
    limits_listings
    while true; do
        out="$(gh api "repos/$REPO/pulls?state=closed&base=$BASE&sort=updated&direction=desc&per_page=100&page=$page" \
            --jq '[.[] | {head: .head.ref, merged_at, updated_at}]')" \
            || die "Could not read the pull requests of $REPO into $BASE (gh api failed, page $page)."
        merges="$(printf '%s\n' "$merges" "$out" | jq -c -s --argjson since "$LIMITS_SINCE" '.[0] + [.[1][]
            | select(.merged_at != null and (.merged_at | fromdateiso8601) >= $since)
            | {issue: ((.head // "") | capture("^agent/issue-(?<n>[0-9]+)$") | .n | tonumber), merged_at}]')" \
            || die "Could not read the pull requests of $REPO into $BASE (jq failed, page $page)."
        more="$(jq -r --argjson since "$LIMITS_SINCE" \
            'if length == 100 and all(.[]; (.updated_at | fromdateiso8601) >= $since) then "yes" else "no" end' <<<"$out")" \
            || die "Could not read the pull requests of $REPO into $BASE (jq failed, page $page)."
        [ "$more" = yes ] || break
        page=$((page + 1))
    done
    LIMITS_MERGES="$merges"
}

# mvp_status <E> [full]: MVP_STATUS := the state of the MVP issue #E (mvp_state), nothing when #E is no issue of the
# repository (404). Its counts are read only when they decide something — #E is under the autopilot and its limits
# are readable — or with «full», which reads the merges (last_merged) too. Called in the shell of the command, never in
# a command substitution: #E is read once per command. Any failure is an error (exit 1), never «not under the
# autopilot» or «not held».
declare -A MVP_STATES=()
MVP_STATUS=""
mvp_status() {
    local number="$1" full="${2:-}" json state need
    MVP_STATUS=""
    if [ -n "${MVP_STATES[$number]+set}" ]; then
        MVP_STATUS="${MVP_STATES[$number]}"
        return 0
    fi
    json="$(issue_rest "$number")" || die "Could not read #$number."
    if [ -n "$json" ]; then
        state="$(mvp_state_of "$number" "$json")" || die "Could not read the limits of #$number (jq failed)."
        need="$(jq -r --arg full "$full" 'if $full == "full" or (.autopilot and .limits != null) then "yes" else "no" end' <<<"$state")" \
            || die "Could not read the limits of #$number (jq failed)."
        if [ "$need" = yes ]; then
            limits_listings
            [ "$full" != full ] || merges_listing
            state="$(mvp_state_of "$number" "$json" "$LIMITS_ACTIVE" "$LIMITS_RECENT" "$LIMITS_CLAIMS" "$LIMITS_MERGES")" \
                || die "Could not count the tasks of #$number (jq failed)."
        fi
        MVP_STATUS="$state"
    fi
    MVP_STATES[$number]="$MVP_STATUS"
}
# mvp_state_of <E> <issue JSON> [<in progress> <recent> <claims> <merges>]: mvp_state; the texts go through stdin.
mvp_state_of() {
    local labels
    labels="$(limit_labels)" || return 1
    printf '%s\n' "$2" "${3:-null}" "${4:-null}" "${5:-null}" "${6:-null}" \
        | plan_jq -c -s --argjson n "$1" --arg owner "$OWNER" --argjson since "$LIMITS_SINCE" --argjson labels "$labels" \
            'mvp_state($n; $owner; $since; $labels)'
}

# mvp_hold <E>: HOLD := what of MVP #E holds its new (queued) tasks — «in_progress», «per_day» (comma-separated), «limits»
# (its limits block cannot be read) — or nothing; HOLD_TEXT := why, in a sentence. Nothing when #E is not under the
# autopilot. In the shell of the command, as mvp_status.
HOLD="" HOLD_TEXT=""
mvp_hold() {
    HOLD="" HOLD_TEXT=""
    mvp_status "$1"
    [ -n "$MVP_STATUS" ] || return 0
    HOLD="$(jq -r '.held | join(",")' <<<"$MVP_STATUS")" || die "Could not read the limits of #$1 (jq failed)."
    [ -n "$HOLD" ] || return 0
    HOLD_TEXT="$(plan_jq -r 'hold_text' <<<"$MVP_STATUS")" || die "Could not read the limits of #$1 (jq failed)."
}

# task_hold <"<number>\t<qstate>\t<MVP>">: mvp_hold for a queued task of an MVP; nothing (HOLD empty) for any other — a
# stale one is a takeover, not a new take.
task_hold() {
    local number state mvp
    HOLD="" HOLD_TEXT=""
    IFS=$'\t' read -r number state mvp <<<"$1"
    [ "$state" = queued ] && [ "$mvp" != - ] || return 0
    mvp_hold "$mvp"
}

# autopilot limits <E>: the limits of MVP #E and its counts now (mvp_status full), read only.
cmd_autopilot_limits() {
    [ "$#" -eq 1 ] || die "usage: agent-queue autopilot limits <mvp-issue>"
    require_issue_number "$1"
    mvp_status "$1" full
    [ -n "$MVP_STATUS" ] || die "#$1 is not an issue of $REPO."
    printf '%s\n' "$MVP_STATUS"
}

cmd_autopilot() {
    case "${1:-}" in
        task) cmd_autopilot_task "${@:2}" ;;
        decide) cmd_autopilot_decide "${@:2}" ;;
        split) cmd_autopilot_split "${@:2}" ;;
        defer) cmd_autopilot_defer "${@:2}" ;;
        limits) cmd_autopilot_limits "${@:2}" ;;
        has-work) cmd_autopilot_has_work "${@:2}" ;;
        state) cmd_autopilot_state "${@:2}" ;;
        lease) cmd_autopilot_lease "${@:2}" ;;
        step) cmd_autopilot_step "${@:2}" ;;
        parts) cmd_autopilot_parts "${@:2}" ;;
        divide) cmd_autopilot_divide "${@:2}" ;;
        summary) cmd_autopilot_summary "${@:2}" ;;
        block) cmd_autopilot_block "${@:2}" ;;
        automation) cmd_autopilot_automation "${@:2}" ;;
        worktree) cmd_autopilot_worktree "${@:2}" ;;
        stand) cmd_autopilot_stand "${@:2}" ;;
        acceptance) cmd_autopilot_acceptance "${@:2}" ;;
        accept) cmd_autopilot_accept "${@:2}" ;;
        resume) cmd_autopilot_resume "${@:2}" ;;
        *) die "usage: agent-queue autopilot task <issue> | decide <issue> <question|package|review> <body-file|-> | split <issue> <reason-file|-> | defer <issue> [minutes] | limits <mvp-issue>; the driver: autopilot has-work | state [<mvp-issue>] | lease acquire|release <owner> <mvp-issue> | step start|end <owner> <mvp-issue> <step> [text-file|-] | parts <issue> <answer-file|-> | divide <issue> | summary <mvp-issue> | block <issue> <reason-file|-> | automation [--check]; the acceptance: autopilot worktree <mvp-issue> [--remove] | stand check <app-file> [--wait <seconds>] | stand save <app-file> | acceptance <mvp-issue> [fixes|ready|stop <text-file|->] | accept <mvp-issue> | resume <mvp-issue>" ;;
    esac
}

# The holder the merge lock file $1 names, nothing when there is no file. A file that exists but cannot be read is an
# error (exit 3), never a free lock.
read_lock_holder() {
    [ -e "$1" ] || return 0
    cat "$1" 2>/dev/null || return 3
}

# The merge lock is a file naming its owner; every read-modify-write of it happens under a short flock,
# so two coordinators can never both take it or break each other's fresh lock. Its mtime is the lease:
# taking it again as the same owner renews it; a lease older than MERGE_LOCK_STALE_MINUTES may be broken.
merge_lock_try() {
    local owner="$1" lock holder
    lock="$(common_dir)/agent-merge.lock"
    (
        flock -w 120 7 || exit 1
        holder="$(read_lock_holder "$lock")" || exit 3
        if [ -n "$holder" ] && [ "$holder" != "$owner" ]; then
            if [ -z "$(find "$lock" -maxdepth 0 -mmin +"$MERGE_LOCK_STALE_MINUTES" 2>/dev/null)" ]; then
                printf '%s\n' "$holder"
                exit 2
            fi
            log "Breaking merge lock of '$holder': not renewed for $MERGE_LOCK_STALE_MINUTES min."
        fi
        printf '%s\n' "$owner" >"$lock"
    ) 7>"$(common_dir)/agent-merge.mutex"
}

cmd_merge_lock() {
    local action="${1:-}" owner="${2:-}" wait="${3:-540}" lock holder status waited=0
    [ -n "$owner" ] || die "usage: agent-queue merge-lock acquire|release <owner> [wait-seconds]"
    lock="$(common_dir)/agent-merge.lock"
    case "$action" in
        acquire)
            [[ "$wait" =~ ^[0-9]+$ ]] || die "wait-seconds must be a number."
            while true; do
                status=0
                holder="$(merge_lock_try "$owner")" || status=$?
                case "$status" in
                    0)
                        log "Merge lock held by $owner (lease renewed$([ "$waited" -eq 0 ] || echo ", after waiting ${waited}s"))."
                        return 0
                        ;;
                    2) ;;
                    3) die "Cannot read $lock: an unreadable lock is never taken for a free one." ;;
                    *) die "Could not take $(common_dir)/agent-merge.mutex." ;;
                esac
                if [ "$waited" -ge "$wait" ]; then
                    log "Merge lock is held by '$holder'; gave up after ${wait}s."
                    return 2
                fi
                [ "$waited" -gt 0 ] || log "Merge lock is held by '$holder': waiting up to ${wait}s."
                sleep 5
                waited=$((waited + 5))
            done
            ;;
        release)
            (
                flock -w 120 7 || exit 1
                holder="$(read_lock_holder "$lock")" || die "Cannot read $lock."
                if [ -z "$holder" ]; then
                    exit 0
                fi
                [ "$holder" = "$owner" ] || die "Merge lock is held by '$holder', not '$owner'."
                rm -f "$lock"
                log "Merge lock released by $owner."
            ) 7>"$(common_dir)/agent-merge.mutex"
            ;;
        *) die "usage: agent-queue merge-lock acquire|release <owner> [wait-seconds]" ;;
    esac
}

is_sha() { [[ "${1:-}" =~ ^[0-9a-f]{40}$ ]]; }


# jq definitions that check a review.json (step 4 of the skill before rule v10; merge takes the self-check since). Arguments: $sha (the expected reviewed SHA, empty: any)
# and $issue (empty: any). `problems` yields one text per problem, nothing for a valid file. Beyond the types:
# reviewed_sha is the expected SHA whatever the verdict; head-mismatch names the actual HEAD, another SHA, in `head`;
# approve has no critical or major finding; changes has at least one finding.
REVIEW_JQ='
def sha40: type == "string" and test("^[0-9a-f]{40}$");
def positive: type == "number" and . == floor and . >= 1;
def finding_problems($at):
    if type != "object" then "\($at): an object expected"
    else
        (if .severity | IN("critical", "major", "minor", "nit") then empty
            else "\($at).severity: critical, major, minor or nit expected" end),
        (if .file == null or (.file | type == "string" and length > 0) then empty else "\($at).file: a path or null expected" end),
        (if .line == null or (.line | positive) then empty else "\($at).line: a line number or null expected" end),
        (if .summary | type == "string" and length > 0 then empty else "\($at).summary: a text expected" end)
    end;
def problems:
    if type != "object" then "not a JSON object"
    else
        (if .issue | positive then empty else "issue: a number expected" end),
        (if $issue == "" or (.issue | tostring) == $issue then empty else "issue: \(.issue | tojson), expected \($issue)" end),
        (if .round | positive then empty else "round: a number from 1 expected" end),
        (if .reviewed_sha | sha40 then empty else "reviewed_sha: a full 40-hex SHA expected" end),
        (if $sha == "" or .reviewed_sha == $sha then empty else "reviewed_sha: \(.reviewed_sha | tojson), expected \($sha)" end),
        (if .verdict | IN("approve", "changes", "head-mismatch") then empty else "verdict: approve, changes or head-mismatch expected" end),
        (if (.findings | type) != "array" then "findings: an array expected"
            else .findings | to_entries[] | .key as $i | .value | finding_problems("findings[\($i)]") end),
        (if .tests == null or (.tests | type) == "string" then empty else "tests: a path or a summary expected" end),
        (if .verdict != "head-mismatch" or ((.head | sha40) and .head != .reviewed_sha) then empty
            else "head: the actual HEAD (40 hex, not reviewed_sha) expected with head-mismatch" end),
        (if .verdict == "approve" and ([.findings[]? | objects | select(.severity == "critical" or .severity == "major")] | length) > 0
            then "verdict approve with a critical or major finding" else empty end),
        (if .verdict == "changes" and (.findings | type) == "array" and (.findings | length) == 0
            then "verdict changes without findings" else empty end)
    end;
'

# The problems of review file $1 for expected SHA $2 and issue $3 (either empty: any), one per line; nothing when the
# file is valid. jq reads the file as text and parses it itself: a file that is not exactly one JSON value is a problem,
# while a failing jq or an unreadable file fails the call (an error, never «invalid»).
review_problems() {
    jq -Rrs --arg sha "$2" --arg issue "$3" "$REVIEW_JQ"'
        (try {value: fromjson} catch null) as $doc
        | if $doc == null then "not valid JSON (exactly one JSON value expected)" else $doc.value | problems end' "$1"
}

cmd_review_check() {
    local file="${1:-}" sha="${2:-}" issue="${3:-}" problems line
    [ -n "$file" ] || die "usage: agent-queue review-check <file> <expected SHA> [issue]"
    is_sha "$sha" || die "The expected SHA must be 40 hex digits, got '$sha'."
    [ -z "$issue" ] || require_issue_number "$issue"
    if [ ! -e "$file" ]; then
        log "No review file $file."
        answer 3
    fi
    problems="$(review_problems "$file" "$sha" "$issue")"
    if [ -n "$problems" ]; then
        log "Review file $file fails the check:"
        while IFS= read -r line; do log "  $line"; done <<<"$problems"
        answer 4
    fi
    jq -r 'if .verdict == "head-mismatch" then "head-mismatch \(.head)" else .verdict end' "$file"
}

# The steps of a run of format 3 that are objects; anything else in a file never fails the reading.
TEST_RUN_JQ='def steps: if (.steps | type) == "array" then [.steps[] | select(type == "object")] else [] end; '

# Every run of the full test command for commit $1 (reference/test-result.sh) as one JSON line with `file` added; a file that is
# not a JSON object of this commit is skipped. A failing jq or an unreadable file fails the call.
test_runs() {
    local file
    for file in "$CACHE_DIR/test-results/$1"/*.json; do
        [ -f "$file" ] || continue
        jq -cRs --arg sha "$1" --arg file "$file" \
            '(try fromjson catch null) | select(type == "object" and .sha == $sha) | . + {file: $file}' "$file"
    done
}

# The full green run of commit $1 that finished last, nothing when there is none. Formats 2 (the PHP and JavaScript
# steps; project copies of the recorder still write it) and 3 (any steps) count: version 1 called a run with a narrowed
# JavaScript collection full. A run of format 3 counts only when it names its required steps and they all ran and
# passed, whatever its full and green say.
green_test_run() {
    test_runs "$1" | jq -sc "$TEST_RUN_JQ"'map(select((.version == 2 or (.version == 3 and (.required | type) == "array"
            and (.required | length) > 0 and ((.required - [steps[].name]) | length) == 0 and all(steps[]; .exit == 0)))
        and .full == true and .green == true)) | sort_by(.finished_at) | last // empty'
}

# One line per run of commit $1: its file name and why it is not full green.
test_run_notes() {
    test_runs "$1" | jq -r "$TEST_RUN_JQ"'(.file | split("/") | last) + ": " + ([
        (if .version != 2 and .version != 3 then "format version \(.version | tojson), not 2 or 3: run it again" else empty end),
        (if .filtered != false then "filtered (test_args \(.test_args | tojson))" else empty end),
        (if .js.complete == false then "JS collection narrowed (\(.js.files) of \(.js.all_files) files)" else empty end),
        (if .clean != true then "worktree not clean or HEAD moved" else empty end),
        (if .version == 3 then
            [steps[] | .name] as $ran
            | (if ($ran | length) == 0 then "no step ran" else empty end),
              (if (.required | type) != "array" or (.required | length) == 0 then "no required steps (TEST_RESULT_STEPS)" else empty end),
              (if (.required | type) == "array" then ((.required - $ran) | if length > 0 then "steps did not run: \(map(tostring) | join(" "))" else empty end) else empty end),
              (if .js.all_files > 0 and ([steps[] | select(.name == "js" and .summary != null)] | length) == 0
                  then "no JS summary (test-js skipped or cut short)" else empty end),
              (steps[] | select(.exit != 0) | "step \(.name): exit \(.exit)"),
              (steps[] | select(.summary == null and .name != "js") | "no summary of step \(.name)")
        else
            (if .php.ran != true then "PHP tests did not run" else empty end),
            (if .js.files > 0 and .js.summary == null then "no JS summary (test-js skipped or cut short)" else empty end),
            (if .php.ran == true and .php.summary == null then "no PHP summary" else empty end)
        end),
        (if .exit != 0 then "exit \(.exit)" else empty end)]
        | if length == 0 then "full \(.full), green \(.green)" else join(", ") end)'
}

cmd_test_result() {
    local sha="${1:-}" run notes line
    is_sha "$sha" || die "usage: agent-queue test-result <40-hex SHA>"
    run="$(green_test_run "$sha")"
    if [ -z "$run" ]; then
        notes="$(test_run_notes "$sha")"
        log "No full green $TESTS_FULL run of $sha in $CACHE_DIR/test-results/$sha:"
        while IFS= read -r line; do log "  $line"; done <<<"${notes:-no runs at all}"
        # A commit without the recorder never records a run: only a rebase helps (SKILL.md step 3).
        [ -n "$notes" ] || git cat-file -e "$sha:$RECORDER" 2>/dev/null \
            || log "  $sha has no $RECORDER (or is not in this clone): rebase onto origin/$BASE and run $TESTS_FULL again"
        answer 4
    fi
    printf '%s\n' "$run"
}

# --- self-check: the points of a task and the agent's check of them (SKILL.md step 5) ---------------------------------

# jq definitions of the self-check, over the thread of an issue (`gh issue view --json author,body,comments`). The
# sections of a task are read in one simple format (the owner's decision of 30.11.2026, #54); anything outside it is a
# refusal with the reason (doubts), never read some other way:
#   - a heading of the task («Готово, когда», «Критерии приёмки», «Утверждённая картина», «Утверждённый макет») is the
#     line «## <title>» at the start of the line, outside code blocks and HTML. A heading-like line with one of these
#     titles in any other form — indented, in a list item or a quote, of another level, underlined on the next line,
#     inside a code block, an HTML block or an HTML comment — is refused wherever it stands;
#   - a section of points («Готово, когда», «Критерии приёмки») is a list only: each point starts at the start of a
#     line with «- », «* », «+ » or «1. » / «1) » (a checkbox [ ] / [x] after it is dropped); the lines right under it,
#     with no blank line between, are the same point (its wrapped text or nested items); blank lines may stand between
#     points. Inline code in backticks is text. A code block (a line starting with ``` or ~~~ after any indentation),
#     HTML (a tag or «<!--» outside backticks), a quote, a heading, a rule, an empty point or other text (a line after a
#     blank line that is not a new point) is refused;
#   - the section of the picture («Утверждённая картина», «Утверждённый макет») is text without code blocks (fenced, or
#     a line indented by 4 or more right after a blank line), HTML and quotes;
#   - the picture is cancelled only by a later comment of the issue author that says just «без картины» (for
#     «Утверждённый макет» «без макета»): letter case free, blanks around it and between the two words, at most a full
#     stop after it, nothing else.
# A section ends at the next line that starts with «# » or «## ». The PR body: one line «## Самопроверка» at the start
# of the line, outside code blocks and HTML, followed by the section self-check printed, line for line.
#   zoned         the lines of a text as {raw, zone}: zone «code» — a fenced code block at the margin (its fences too),
#                 «comment» — an HTML comment (from a line starting «<!--», or from «<!--» left open on a line, up to
#                 the line with «-->»), «html» — an HTML block (from a line starting with a tag up to a blank line;
#                 <pre>, <script>, <style>, <textarea> up to their end tag), null — Markdown
#   heading_text  the title of a heading-like line (container marks, list markers, a checkbox, #s and HTML comments
#                 dropped), null when the line is no heading of any form
#   top_heading   the title of a line «## <title>» outside every zone, null otherwise
#   sources       the body, then the comments of the issue author that do not start with «🤖», oldest first, as
#                 {text, at}: only the owner's own words set the points and the picture
#   found($ts)    every section under a top heading with one of the titles $ts, in the order of the sources and their
#                 lines: {source, where, heading, start (its line index), lines (zoned)}
#   scan_points   the points of a section and the problems of its format
#   expected      {section, points, picture, doubts} of the task now. section: for a task of an MVP plan «Критерии
#                 приёмки» (its newest section; «Готово, когда» only when it has none), for any other task «Готово,
#                 когда» («Критерии приёмки» only when it has none); null with neither. picture: the newest section
#                 «Утверждённая картина» or «Утверждённый макет» (rule v7), unless a later comment cancels it; null
#                 without one: {heading, section (its lines), link, id, expiry (its lines «- Ссылка:», «- id:»,
#                 «- Срок:», null when missing)}. doubts: why the thread is not in the simple format, one text each
#   problems($e; $issue; $sha)
#                 why a self-check file (the input) is not the self-check of the task $e now, one text each, nothing for
#                 a valid one: no doubts, issue $issue, sha 40 hex ($sha when given), the same section, the same points
#                 in the same order and by text, character for character, each met (true) and with evidence (a text);
#                 with a picture the comparison with it — the same heading, link, id and section text — met and with
#                 evidence; without one, no comparison
#   pr_problem($want)
#                 why the PR body (the input) does not hold the section «Самопроверка» $want that self-check printed:
#                 a heading-like «Самопроверка» in another form or place, none or several, its lines not those of $want
#                 (the line of the full run may name another run of the same commit), or a code block, HTML, a point
#                 or a mark after it before the next heading
SELF_CHECK_JQ='
def text_lines: gsub("\r"; "") | split("\n");
def trim: sub("^\\s+"; "") | sub("\\s+$"; "");
def trim_end: sub("\\s+$"; "");
def blank: test("^\\s*$");
def cols: capture("^(?<i>[ \t]*)").i | gsub("\t"; "    ") | length;
def spans_out: gsub("``.+?``"; "") | gsub("`[^`]*`"; "");
def html: spans_out | test("<!--|-->|<[?]|<![A-Za-z\\[]|</?[A-Za-z][A-Za-z0-9-]*([ \t][^<>]*)?/?>|^[ \t]*</?[A-Za-z]");
def fence_like: test("^[ \t>]*(([-*+]|[0-9]{1,9}[.)])[ \t]+)*(`{3,}|~{3,})");
def rule_like: test("^ {0,3}([-*_])([ \t]*\\1){2,}[ \t]*$") or test("^ {0,3}=+[ \t]*$");
def item: [capture("^(?<m>[-*+]|[0-9]{1,9}[.)])[ \t]+(?<rest>.*\\S)[ \t]*$")] | .[0];
def zoned: reduce text_lines[] as $l ({out: [], fence: null, comment: false, html: null};
    if .fence != null then .fence as $f
        | .out += [{raw: $l, zone: "code"}]
        | if ($l | test("^ {0,3}" + $f.ch + "{" + ($f.len | tostring) + ",}[ \t]*$")) then .fence = null else . end
    elif .comment then .out += [{raw: $l, zone: "comment"}] | .comment = ($l | test("-->") | not)
    elif .html == "" then if ($l | blank) then .out += [{raw: $l, zone: null}] | .html = null else .out += [{raw: $l, zone: "html"}] end
    elif .html != null then .html as $end | .out += [{raw: $l, zone: "html"}] | if ($l | test($end; "i")) then .html = null else . end
    else ([$l | capture("^ {0,3}(?<f>`{3,}|~{3,})(?<info>.*)$")] | .[0]) as $m
        | if $m != null and ($m.f[0:1] == "~" or ($m.info | test("`") | not)) then
            .out += [{raw: $l, zone: "code"}] | .fence = {ch: $m.f[0:1], len: ($m.f | length)}
          elif ($l | test("^ {0,3}<!--")) then
            .out += [{raw: $l, zone: "comment"}] | .comment = ($l | sub("^ {0,3}<!--"; "") | test("-->") | not)
          elif ($l | test("^ {0,3}<(pre|script|style|textarea)([ \t>]|$)"; "i")) then
            .out += [{raw: $l, zone: "html"}]
            | .html = (if ($l | test("</(pre|script|style|textarea)>"; "i")) then null else "</(pre|script|style|textarea)>" end)
          elif ($l | test("^ {0,3}<[A-Za-z/?!]")) then .out += [{raw: $l, zone: "html"}] | .html = ""
          else .out += [{raw: $l, zone: null}] | .comment = ($l | spans_out | test("<!--((?!-->).)*$")) end
    end) | .out;
def heading_text: ([capture("^[ \t>]*(([-*+]|[0-9]{1,9}[.)])[ \t]+)*(\\[[ xX]\\][ \t]+)?#{1,6}(?<h>([ \t].*)?)$")] | .[0]) as $m
    | if $m == null then null else $m.h | gsub("<!--.*?-->"; "") | sub("[ \t]#+[ \t]*$"; "") | trim end;
def top_heading: if .zone == null then ([.raw | capture("^##[ \t]+(?<h>.*\\S)[ \t]*$")] | .[0].h) else null end;
def titles: ["Готово, когда", "Критерии приёмки", "Утверждённая картина", "Утверждённый макет"];
def sources: (.author.login // "") as $a
    | [{text: (.body // ""), at: null, k: 0}]
      + [(.comments // []) | to_entries[] | .key as $k | .value | select((.author.login // "") == $a)
         | {text: (.body // ""), at: .createdAt, k: ($k + 1)} | select(.text | test("^\\s*🤖") | not)];
def where: if .k == 0 then "the issue body"
    else "the comment of the issue author \(if .at == null then "no. \(.k) of the thread" else "of \(.at)" end)" end;
def excerpt: trim | if length > 80 then .[0:80] + "…" else . end;
def place($z): if $z == "code" then "is inside a code block" elif $z == "comment" then "is inside an HTML comment"
    elif $z == "html" then "is inside HTML" else "is not a line «## <title>» at the start of the line" end;
def heading_problems($ts; $where): . as $z | range(0; $z | length) as $i | $z[$i] as $l
    | ($l.raw | heading_text) as $h
    | (if $h != null and ($ts | index([$h])) != null and ($l | top_heading) != $h then
         "\($where), line \($i + 1): «\($l.raw | excerpt)» — the heading «\($h)» \(place($l.zone)): a heading of the task is the line «## \($h)» at the start of the line, outside lists, quotes, code blocks and HTML"
       else empty end),
      (if $i + 1 < ($z | length) and ($z[$i + 1].raw | test("^ {0,3}(=+|-+)[ \t]*$"))
          and (($l.raw | sub("^[ \t>]*"; "") | gsub("<!--.*?-->"; "") | trim) as $t | $ts | index([$t])) != null then
         "\($where), line \($i + 1): «\($l.raw | excerpt)» is underlined on the next line: a heading of the task is the line «## <title>» at the start of the line"
       else empty end);
def found($ts): [sources | to_entries[] | .key as $s | .value as $src | ($src.text | zoned) as $z
    | range(0; $z | length) as $i | ($z[$i] | top_heading) as $h | select($h != null and ($ts | index([$h])) != null)
    | {source: $s, where: ($src | where), heading: $h, start: $i,
       lines: ($z[$i + 1:] | (map(.raw | test("^#{1,2}([ \t]|$)")) | index(true)) as $e | if $e == null then . else .[0:$e] end)}];
def bad($p; $n; $raw; $why): "\($p.where), section «\($p.heading)», line \($n): «\($raw | excerpt)» — \($why)";
def scan_points: . as $p | reduce ($p.lines | to_entries[]) as $e ({points: [], cur: null, open: false, problems: [], zone: null};
    $e.value.raw as $l | $e.value.zone as $z | ($p.start + $e.key + 2) as $n
    | if $z != null and .zone == $z then .
      else .zone = $z
        | if ($l | blank) then (if .cur != null then .points += [.cur] | .cur = null else . end) | .open = false
          elif $z == "code" or ($l | fence_like) then .problems += [bad($p; $n; $l; "a code block: a point is plain text, a command or an output goes inline in backticks")]
          elif $z != null or ($l | html) then .problems += [bad($p; $n; $l; "HTML (a tag or a comment): a point is plain text, without HTML")]
          elif ($l | test("^[ \t]*>")) then .problems += [bad($p; $n; $l; "a quote: a point is plain text")]
          elif ($l | rule_like) then .problems += [bad($p; $n; $l; "a rule or an underline: the section holds the list only")]
          elif ($l | test("^ {0,3}#{1,6}([ \t]|$)")) then .problems += [bad($p; $n; $l; "a heading inside the section: the section holds the list only")]
          elif ($l | test("^([-*+]|[0-9]{1,9}[.)])([ \t]+(\\[[ xX]\\])?)?[ \t]*$")) then .problems += [bad($p; $n; $l; "an empty point")]
          elif ($l | item) != null then (if .cur != null then .points += [.cur] else . end)
            | .cur = [$l | item | .rest | sub("^\\[[ xX]\\]([ \t]+|$)"; "") | trim] | .open = true
          elif .open then .cur += [$l | trim]
          else .problems += [bad($p; $n; $l; "text that is not a point: every line of the section is a list item at the start of the line, or the next line of one with no blank line between")] end
      end)
    | {points: ((.points + (if .cur == null then [] else [.cur] end)) | map(join("\n"))), problems};
def picture_problems: . as $p | reduce ($p.lines | to_entries[]) as $e ({after_blank: true, problems: [], zone: null};
    $e.value.raw as $l | $e.value.zone as $z | ($p.start + $e.key + 2) as $n
    | if $z != null and .zone == $z then .
      else .zone = $z
        | if ($l | blank) then .after_blank = true
          else (if $z == "code" or ($l | fence_like) then .problems += [bad($p; $n; $l; "a code block: the section of the picture is text without code blocks")]
                elif $z != null or ($l | html) then .problems += [bad($p; $n; $l; "HTML (a tag or a comment): the section of the picture is text without HTML")]
                elif ($l | test("^[ \t]*>")) then .problems += [bad($p; $n; $l; "a quote: the section of the picture is plain text and list items")]
                elif .after_blank and ($l | cols) >= 4 then .problems += [bad($p; $n; $l; "indented by 4 or more right after a blank line, as a code block: start the line at the margin")]
                else . end) | .after_blank = false end
      end) | .problems;
def field_line($name): test("^ {0,3}([-*+][ \t]+)?" + $name + ":");
def field_value($name): sub("^ {0,3}([-*+][ \t]+)?" + $name + ":[ \t]*"; "") | trim;
def picture_fields_problems: . as $p | [$p.lines[] | .raw] as $r
    | ("\($p.where), section «\($p.heading)»") as $at
    | " — the section names the approved publication by its link («- Ссылка: <link>»), its id («- id: <id>») and what the picture shows for this task, each once" as $why
    | (["Ссылка", "id"][] as $f | [$r[] | select(field_line($f))] as $l
        | if ($l | length) == 0 then "\($at): no line «\($f): …»\($why)"
          elif ($l | length) > 1 then "\($at): \($l | length) lines «\($f): …», one expected\($why)"
          elif ($l[0] | field_value($f)) == "" then "\($at): the line «\($f):» is empty\($why)"
          else empty end),
      (if ([$r[] | select(field_line("Срок"))] | length) > 1 then "\($at): several lines «Срок: …», at most one expected\($why)" else empty end),
      (if any($r[]; (blank | not) and (field_line("Ссылка") or field_line("id") or field_line("Срок") | not)) then empty
       else "\($at): no text of what the picture shows for this task (its section of the page, the screens and states)\($why)" end);
def cancels($w): gsub("\r"; "") | test("^\\s*без[ \t]+" + $w + "\\.?\\s*$"; "i");
def section_text: map(.raw) | (map(blank | not) | index(true)) as $a | (map(blank | not) | rindex(true)) as $b
    | if $a == null then "" else .[$a:$b + 1] | join("\n") end;
def field_of($lines; $name): first($lines[] | .raw | select(test("^ {0,3}([-*+][ \t]+)?" + $name + ":[ \t]*\\S"))
    | sub("^ {0,3}([-*+][ \t]+)?" + $name + ":[ \t]*"; "") | trim) // null;
def mvp_task: (.body // "") | test("^\\s*<!-- agent-queue:mvp-task ");
def picture_section: found(["Утверждённая картина", "Утверждённый макет"]) as $f
    | if ($f | length) == 0 then null
      else ($f | last) as $s
        | (if $s.heading == "Утверждённая картина" then "картины" else "макета" end) as $w
        | if any(sources | .[$s.source + 1:][]; .text | cancels($w)) then null else $s end end;
def expected:
    (if mvp_task then ["Критерии приёмки", "Готово, когда"] else ["Готово, когда", "Критерии приёмки"] end) as $order
    | ((found([$order[0]]) | last) // (found([$order[1]]) | last)) as $p
    | picture_section as $pic
    | (if $p == null then {points: [], problems: []} else $p | scan_points end) as $scan
    | {section: (if $p == null then null else $p.heading end), points: $scan.points,
       picture: (if $pic == null then null else {heading: $pic.heading, section: ($pic.lines | section_text),
           link: field_of($pic.lines; "Ссылка"), id: field_of($pic.lines; "id"), expiry: field_of($pic.lines; "Срок")} end),
       doubts: ([sources[] | where as $w | .text | zoned | heading_problems(titles; $w)] + $scan.problems
           + (if $pic == null then [] else ($pic | picture_problems) + [$pic | picture_fields_problems] end))};
def has_points: .section != null and (.points | length) > 0;
def skeleton($issue; $e): {issue: $issue, sha: null, section: $e.section,
    points: [$e.points[] | {text: ., met: null, evidence: null}],
    picture: (if $e.picture == null then null else $e.picture + {met: null, evidence: null} end)};
def sha40: type == "string" and test("^[0-9a-f]{40}$");
def said: type == "string" and test("\\S");
def problems($e; $issue; $sha):
    if type != "object" then "not a JSON object"
    elif ($e.doubts // [] | length) > 0 then $e.doubts[]
    elif ($e | has_points | not) then
        "the task has no points: no section «Готово, когда» or «Критерии приёмки» with a list in it — the owner adds one"
    else
        (if (.issue | tostring) == $issue then empty else "issue: \(.issue | tojson), expected \($issue)" end),
        (if .sha | sha40 then empty else "sha: the full 40-hex SHA of the checked commit expected" end),
        (if $sha == "" or .sha == $sha then empty
            else "sha: \(.sha | tojson) is not the tested SHA \($sha): after a new commit or a rebase run the full tests and the self-check again" end),
        (if .section == $e.section then empty else "section: \(.section | tojson), the task'"'"'s points are in «\($e.section)»" end),
        (if (.points | type) != "array" then "points: an array expected"
         else
            (if (.points | length) == ($e.points | length) then empty
                else "points: \(.points | length) in the file, the task has \($e.points | length) in «\($e.section)»" end),
            (.points | to_entries[] | .key as $i | .value as $p
                | if ($p | type) != "object" then "points[\($i)]: an object expected"
                  else
                    (if $i < ($e.points | length) and ($p.text | type) == "string" and ($p.text | gsub("\r"; "")) == $e.points[$i] then empty
                        elif $i < ($e.points | length) then "points[\($i)]: the text is not point \($i + 1) of the task, character for character: «\($e.points[$i])»"
                        else "points[\($i)]: not a point of the task" end),
                    (if $p.met == true then empty else "points[\($i)]: not met (met must be true) — a point not met or not checkable blocks the task" end),
                    (if $p.evidence | said then empty else "points[\($i)]: no evidence — say how it was checked (a test, a command or a viewing)" end)
                  end)
         end),
        (if $e.picture == null then
            (if .picture == null then empty
                else "picture: the task has no approved picture in force now (none, or cancelled by «без картины» / «без макета»): no comparison point" end)
         elif (.picture | type) != "object" then
            "picture: the task has the section «\($e.picture.heading)» in force: the comparison with it is missing"
         else .picture as $c
            | (if $c.heading == $e.picture.heading then empty
                else "picture: the comparison names «\($c.heading)», the section in force is «\($e.picture.heading)»" end),
              (if $c.link == $e.picture.link and $c.id == $e.picture.id then empty
                else "picture: the comparison names \($c.link // "no link") (id \($c.id // "none")), the picture in force is \($e.picture.link // "no link") (id \($e.picture.id // "none"))" end),
              (if ($c.section | type) == "string" and ($c.section | gsub("\r"; "")) == $e.picture.section then empty
                else "picture: the comparison is with another section, other screens or states than the section «\($e.picture.heading)» in force (its text, character for character)" end),
              (if $c.met == true then empty else "picture: the comparison is not met (met must be true)" end),
              (if $c.evidence | said then empty else "picture: no evidence of the comparison (what was viewed)" end)
         end)
    end;
def shown($first): text_lines | map(trim) | map(select(. != "")) | (.[0:1] | map($first + .)) + (.[1:] | map("  " + .));
def picture_lines: (.section | text_lines | map(select(test("^ {0,3}([-*+][ \t]+)?(Ссылка|id|Срок):") | not))
        | map(trim | sub("^[-*+][ \t]+"; "")) | map(select(. != ""))) as $shows
    | ["✓ сверено с \(if .heading == "Утверждённый макет" then "макетом" else "картиной" end): \(.link // "без ссылки") (id \(.id // "нет"))"]
      + ($shows | map("  " + .));
def run_line: if test("^Полный прогон: .* на [0-9a-f]+$") then sub("^Полный прогон: .* на "; "Полный прогон: … на ") else . end;
def pr_problem($want): zoned as $z | ($want | text_lines) as $w
    | [range(0; $z | length) | select(($z[.].raw | heading_text) == "Самопроверка")] as $like
    | [$like[] | select(($z[.] | top_heading) == "Самопроверка")] as $at
    | def odd($k): $z[$k] as $l
        | "line \($k + 1) of the PR body: «\($l.raw | excerpt)» — the heading «Самопроверка» \(place($l.zone)): it is the line «## Самопроверка» at the start of the line, outside lists, quotes, code blocks and HTML";
    if ($at | length) == 0 then (if ($like | length) > 0 then odd($like[0]) else "the PR body has no section «## Самопроверка»" end)
    elif ($at | length) > 1 then "the PR body has \($at | length) sections «## Самопроверка»"
    else $at[0] as $i | ($z[$i:$i + ($w | length)] | map(.raw)) as $h
      | if ($h | map(run_line)) != ($w | map(run_line)) then
          ([range(0; $w | length)] | map(select(. >= ($h | length) or ($h[.] | run_line) != ($w[.] | run_line))) | first) as $k
          | "line \($i + $k + 1) of the PR body: «\($h[$k] // "nothing")», the section self-check printed has «\($w[$k])» there: paste that section unchanged"
        else
          # The section self-check printed is compared whole: a line of its own block that looks like the heading (an
          # evidence of several lines) is part of it, never a second heading; one anywhere else is refused.
          ([$like[] | select(. < $i or . >= $i + ($w | length))] | first) as $o
          | if $o != null then odd($o)
            else ($z[$i + ($w | length):] | (map(.raw | test("^#{1,2}([ \t]|$)")) | index(true)) as $end
                  | if $end == null then . else .[0:$end] end) as $after
              | (first($after[] | select((.raw | fence_like) or (.raw | html) or (.raw | test("^[ \t]*([-*+]|[0-9]+[.)]|✓|✗)([ \t]|$)")))) // null) as $x
              | if $x == null then empty
                else "the section «Самопроверка» of the PR body has «\($x.raw | excerpt)» after the list self-check printed: nothing of the section goes outside it (no other code block, HTML, point or mark)" end
            end
        end
    end;'

# issue_thread <issue>: the thread of the issue as `gh issue view --json author,body,comments` gives it (every comment).
issue_thread() { gh issue view "$1" -R "$REPO" --json author,body,comments; }

# self_check_expected <thread>: {section, points, picture, doubts} of the task now (SELF_CHECK_JQ, expected).
self_check_expected() { jq -c "$SELF_CHECK_JQ"'expected' <<<"$1"; }

# self_check_problems <file> <issue> <tested SHA or empty> <expected>: the problems of the file, one per line, nothing
# for a valid one. The file is read as text and parsed here: a file that is not exactly one JSON value is a problem,
# while a failing jq or an unreadable file fails the call (an error, never «invalid»).
self_check_problems() {
    jq -Rrs --arg issue "$2" --arg sha "$3" --argjson e "$4" "$SELF_CHECK_JQ"'
        (try {value: fromjson} catch null) as $doc
        | if $doc == null then "not valid JSON (exactly one JSON value expected)" else $doc.value | problems($e; $issue; $sha) end' "$1"
}

# run_summary <run JSON>: the summaries of a full green run in one line.
run_summary() {
    jq -r "$TEST_RUN_JQ"'if .version == 3 then [steps[] | "\(.name): \(.summary)"] | join("; ")
        else [(.js.summary // empty), (.php.summary // empty)] | join("; ") end' <<<"$1"
}

# self_check_section <file> <run summary>: the section «Самопроверка» of the PR body for a valid self-check file, in the
# format the owner approved (rule v10): the task, the commit, the count of points; each point «✓ <its first line>», its
# further lines and how it was checked under it, indented; the comparison with the picture; the full run. In a code
# block, so that GitHub keeps its lines.
self_check_section() {
    jq -r --arg summary "$2" "$SELF_CHECK_JQ"'
        ([.points[] | ((.text | shown("✓ ")) + (.evidence | shown("  ")))[]]
            + (if .picture == null then [] else (.picture | picture_lines) + (.picture.evidence | shown("  ")) end)) as $items
        | (["Задача #\(.issue), коммит \(.sha[0:7]), пункты «\(.section)»: \(.points | length) из \(.points | length)"] + $items
            + ["", "Полный прогон: \($summary) на \(.sha[0:7])"]) as $body
        | ([$body[] | [match("`+"; "g").length] | max // 0] | max // 0) as $ticks
        | ([range([$ticks + 1, 3] | max)] | map("`") | add) as $fence
        | (["## Самопроверка", "", $fence + "text"] + $body + [$fence]) | join("\n")' "$1"
}

# pr_list_problem <pr-body-file> <expected section>: why the section «Самопроверка» of the PR body is not the list of
# the self-check (SELF_CHECK_JQ, pr_problem); nothing when it is.
pr_list_problem() { jq -Rrs --arg want "$2" "$SELF_CHECK_JQ"'pr_problem($want)' "$1"; }

# self-check <issue> [<file>]: the points of the task, or the check of a self-check file and its section of the PR body.
# Every jq is an assignment of its own: a failing one is an error (exit 1), never «no points» or a passed check.
cmd_self_check() {
    local number="${1:-}" file="${2:-}" thread expected problems line run sha has summary section doubts
    require_issue_number "$number"
    thread="$(issue_thread "$number")"
    expected="$(self_check_expected "$thread")"
    if [ -z "$file" ]; then
        doubts="$(jq -r '.doubts[]' <<<"$expected")"
        if [ -n "$doubts" ]; then
            log "#$number cannot be read for sure: its sections are not in the simple format the kit reads (the reasons below). The owner rewrites them; nothing of the task is done before that:"
            while IFS= read -r line; do log "  $line"; done <<<"$doubts"
            answer 4
        fi
        has="$(jq -r "$SELF_CHECK_JQ"'has_points' <<<"$expected")"
        case "$has" in
            true) ;;
            false)
                log "#$number has no points to check: no section «## Готово, когда» (for a task of an MVP plan «## Критерии приёмки») with a list in it. The owner adds one; nothing of the task is done before that."
                answer 4
                ;;
            *) die "Could not read the points of #$number (jq gave «$has»)." ;;
        esac
        jq --argjson n "$number" --argjson e "$expected" -n "$SELF_CHECK_JQ"'skeleton($n; $e)'
        return 0
    fi
    [ -f "$file" ] || die "Self-check file $file not found."
    # One snapshot of the file for its check, its SHA and the section printed: a file replaced meanwhile changes nothing.
    CHECK_SNAPSHOT="$(mktemp)" || die "Cannot make a temporary file for the snapshot of $file."
    cp -- "$file" "$CHECK_SNAPSHOT" || die "Cannot read $file."
    problems="$(self_check_problems "$CHECK_SNAPSHOT" "$number" "" "$expected")"
    if [ -z "$problems" ]; then
        sha="$(jq -r .sha "$CHECK_SNAPSHOT")"
        run="$(green_test_run "$sha")"
        [ -n "$run" ] || problems="no full green $TESTS_FULL run of $sha is recorded (agent-queue test-result $sha): the self-check comes after the full tests of the same commit"
    fi
    if [ -n "$problems" ]; then
        log "Self-check file $file fails the check against #$number now:"
        while IFS= read -r line; do log "  $line"; done <<<"$problems"
        answer 4
    fi
    summary="$(run_summary "$run")"
    section="$(self_check_section "$CHECK_SNAPSHOT" "$summary")"
    printf '%s\n' "$section"
}

# Renews the merge lock's lease when owner $1 holds it. Otherwise prints its holder (nothing when it is free) and
# returns 2: merge never takes the lock itself.
merge_lock_renew() {
    local owner="$1" lock holder
    lock="$(common_dir)/agent-merge.lock"
    (
        flock -w 120 7 || exit 1
        holder="$(read_lock_holder "$lock")" || exit 3
        if [ "$holder" != "$owner" ]; then
            printf '%s\n' "$holder"
            exit 2
        fi
        touch "$lock"
    ) 7>"$(common_dir)/agent-merge.mutex"
}

# The commit origin's branch $1 points at, nothing when there is no such branch; dies when origin is unreachable.
remote_branch_head() {
    local refs
    refs="$(git ls-remote --heads origin "refs/heads/$1")" || die "git ls-remote origin failed: cannot tell where $1 is; run merge again."
    # ls-remote matches patterns by their tail: keep the exact ref only.
    awk -v ref="refs/heads/$1" '$2 == ref { print $1 }' <<<"$refs"
}

# The answer of merge as one JSON line, from the locals of cmd_merge. $1 outcome, $2 the check that refused, $3 reason.
merge_json() {
    jq -nc --argjson issue "$number" --arg pr "$pr" --arg outcome "$1" --arg check "${2:-}" --arg reason "${3:-}" \
        --arg tested "$tested" --arg reviewed "$reviewed" --arg merge_commit "$merge_commit" \
        --argjson branch_deleted "$branch_deleted" --arg branch_moved "${branch_moved:-}" --argjson issue_closed "$issue_closed" \
        'def text: if . == "" then null else . end;
         {issue: $issue, pr: ($pr | text | if . == null then . else tonumber end), outcome: $outcome,
          check: ($check | text), reason: ($reason | text), tested_sha: $tested, reviewed_sha: ($reviewed | text),
          rebase: (if $reviewed == "" then null else $reviewed != $tested end), merge_commit: ($merge_commit | text),
          branch_deleted: $branch_deleted, branch_moved: ($branch_moved | text), issue_closed: $issue_closed}'
}

# Refuses the merge: reason on stderr, the answer on stdout, exit 4. $1 the check, $2 the reason.
merge_refuse() {
    log "Merge of #$number refused ($1): $2"
    merge_json refused "$1" "$2"
    answer 4
}

# The PR is MERGED, but not as the tested SHA into <base> ($1 the reason): reason on stderr, the answer on stdout,
# exit 5. Unlike a refusal something was merged; the branch and the issue are left as they are for a human.
merge_bad() {
    log "PR #$pr of #$number is MERGED, but not as checked: $1. $branch and the issue are left as they are."
    merge_json bad-merge merged "$1"
    answer 5
}

# The postcondition of a merge, by this call or an earlier one, before merge deletes the branch or closes the issue:
# the PR as GitHub shows it now is MERGED into <base> at <tested SHA>, and origin/<base>, fetched, contains it.
# --match-head-commit pins the head only: the base may have been changed up to the merge. Sets merge_commit; a MERGED
# PR that fails it ends the call (merge_bad); a PR that is not MERGED, a git command that fails, or a shallow clone
# that cannot show origin/<base>'s whole history is an error. Uses the locals of cmd_merge.
verify_merged() {
    local view state merged_head merged_base base_commits shallow
    view="$(gh pr view "$pr" -R "$REPO" --json state,headRefOid,baseRefName,mergeCommit)"
    state="$(jq -r .state <<<"$view")"
    [ "$state" = MERGED ] || die "PR #$pr is $state, not MERGED: run merge again."
    merged_head="$(jq -r .headRefOid <<<"$view")"
    merged_base="$(jq -r .baseRefName <<<"$view")"
    merge_commit="$(jq -r '.mergeCommit.oid // ""' <<<"$view")"
    [ "$merged_head" = "$tested" ] || merge_bad "PR #$pr was merged at $merged_head, not at the tested SHA"
    [ "$merged_base" = "$BASE" ] || merge_bad "PR #$pr was merged into $merged_base, not $BASE"
    git fetch -q origin "+refs/heads/$BASE:refs/remotes/origin/$BASE" || die "git fetch origin failed."
    # "Not contained" must come from a complete read of origin/<base>'s history, not from a lookup of the tested SHA:
    # `cat-file -e` gives exit 1, as for a missing object, for one it cannot read too (its objects/ directory is not
    # searchable). rev-list lists every commit of origin/<base> and fails when it cannot read one, so a tested SHA
    # that is missing, is not a commit or is not an ancestor is simply not in the list.
    base_commits="$(git rev-list "refs/remotes/origin/$BASE" --)" || die "git rev-list origin/$BASE failed (exit $?)."
    case $'\n'"$base_commits"$'\n' in
        *$'\n'"$tested"$'\n'*) ;;
        *)
            # A shallow clone lists only the commits down to its depth: there the absence proves nothing.
            shallow="$(git rev-parse --is-shallow-repository)" || die "git rev-parse failed (exit $?)."
            [ "$shallow" = false ] \
                || die "This clone is shallow: it cannot show that origin/$BASE lacks the tested SHA $tested."
            merge_bad "PR #$pr is MERGED into $BASE, but origin/$BASE does not contain the tested SHA"
            ;;
    esac
}

# Step 6 of SKILL.md, run while the caller holds the merge lock. Merges the PR of agent/issue-<issue> only when every
# check holds, in this order (the first that fails names `check` and refuses: nothing is merged):
#   lock        the merge lock names <owner> (its lease is renewed; a free or foreign lock is never taken)
#   pending     no update of the main checkout is left open in last-sync.json (sync-main <owner>, after-merge-done)
#   pr          the branch has an open PR into <base> (or a MERGED one, below); checked again right before the merge
#   branch      after a fetch, origin/<branch> is <tested SHA>
#   base        origin/<base> is an ancestor of it
#   config      the branch's change does not touch .agent-queue/: the queue's settings are the owner's to change
#   self-check  <self-check file> is the self-check of this task now at <tested SHA> (self_check_problems: the issue,
#               the SHA, the section and every point of the task by text, each met and with evidence, the comparison
#               with the approved picture in force — exactly its section — or none when the task has none), and the
#               section «Самопроверка» of <pr-body-file> holds the same list (pr_list_problem). An old SHA — a self-check
#               made before a new commit or a rebase — is refused: the agent runs the full tests and the self-check again.
#               Checked again under the merge mutex right before gh pr merge, from the task and the PR as GitHub shows
#               them then: a change posted meanwhile — a new picture section, a cancellation, a changed point, an
#               edited section «Самопроверка» of the PR — refuses (`self-check`), nothing merged
#   tests       a full green run of the full test command at <tested SHA> is recorded (test-result)
# Then: PR body from <pr-body-file>, gh pr ready, gh pr merge --merge --match-head-commit <tested SHA>, and
# verify_merged: the PR is MERGED into <base> at <tested SHA> and origin/<base> contains it — otherwise outcome
# bad-merge, exit 5, and nothing more. Only then the remote branch is deleted and the issue closed — with a 🤖 comment
# naming the PR and the merge commit when `Closes #N` has not closed it within AGENT_QUEUE_CLOSE_WAIT_SECONDS. The
# branch is deleted only while it is <tested SHA> (a lease): one that moved is kept and named in branch_moved. A
# repeated call after a partial success, when the PR is MERGED already, checks the lock and verify_merged (bad-merge,
# exit 5, when it fails), merges nothing and finishes the rest.
# Prints one JSON line {issue, pr, outcome: merged|already-merged|refused|bad-merge, check (`merged` for bad-merge),
# reason (both null unless refused or bad-merge),
# tested_sha, reviewed_sha (the SHA of the self-check file — the tested SHA once it passed — null when the file gives
# none), rebase (reviewed_sha ≠ tested_sha; false once the self-check passed), merge_commit, branch_deleted,
# branch_moved, issue_closed}; the names of reviewed_sha and rebase stay from the review of rule v9, for the readers of
# the answer. branch_deleted and issue_closed say whether this call deleted the branch and closed the issue,
# branch_moved is the commit a kept branch points at (null otherwise). Exit 0: merged and finished — the issue closed
# and the branch gone unless branch_moved; 4: refused, nothing merged; 5: bad-merge, a human must look; any other: an
# error (stderr only) at any point, maybe after the merge: run merge again.
cmd_merge() {
    local owner="${1:-}" number="${2:-}" tested="${3:-}" selfcheck="${4:-}" body="${5:-}" branch status holder prs pick
    local pr="" state draft base origin_branch touched problems reviewed="" run merge_commit="" outcome expected section thread view
    local branch_deleted=false branch_moved="" remote_head issue_closed=false issue_state waited=0 record
    [ -n "$owner" ] && [ -n "$selfcheck" ] && [ -n "$body" ] \
        || die "usage: agent-queue merge <owner> <issue> <tested SHA> <self-check file> <pr-body-file>"
    require_issue_number "$number"
    is_sha "$tested" || die "The tested SHA must be 40 hex digits, got '$tested'."
    [ -f "$body" ] || die "PR body file $body not found."
    branch="$(branch_for "$number")"

    status=0
    holder="$(merge_lock_renew "$owner")" || status=$?
    case "$status" in
        0) ;;
        2)
            if [ -n "$holder" ]; then
                merge_refuse lock "the merge lock is held by '$holder', not '$owner'"
            fi
            merge_refuse lock "the merge lock is free: take it first (merge-lock acquire)"
            ;;
        3) die "Cannot read $(common_dir)/agent-merge.lock." ;;
        *) die "Could not take $(common_dir)/agent-merge.mutex." ;;
    esac
    # An update of the main checkout that did not finish (last-sync.json) is finished before the next merge.
    record="$(open_sync_record)"
    [ -z "$record" ] || merge_refuse pending "the update of the main checkout to $(jq -r .target <<<"$record") is not finished: run sync-main <owner>, its steps and after-merge-done first (step 7)"

    prs="$(gh pr list -R "$REPO" --head "$branch" --state all --limit 20 \
        --json number,state,isDraft,baseRefName)"
    # The open PR when there is one (a branch reused after an earlier merge), otherwise the newest merged one.
    pick="$(jq -c '(map(select(.state == "OPEN")) | first) // (map(select(.state == "MERGED")) | first) // empty' <<<"$prs")"
    [ -n "$pick" ] || merge_refuse pr "no open or merged pull request from $branch"
    pr="$(jq -r .number <<<"$pick")"
    state="$(jq -r .state <<<"$pick")"
    draft="$(jq -r .isDraft <<<"$pick")"
    base="$(jq -r .baseRefName <<<"$pick")"

    if [ "$state" = MERGED ]; then
        verify_merged
        # The SHA of the self-check, for the answer only: the PR is merged, nothing is checked against the task any more.
        if [ -f "$selfcheck" ]; then
            reviewed="$(jq -Rr '(try fromjson catch null) | if type == "object" and (.sha | type == "string" and test("^[0-9a-f]{40}$")) then .sha else "" end' "$selfcheck")"
        fi
        outcome=already-merged
    else
        [ "$base" = "$BASE" ] || merge_refuse pr "PR #$pr targets $base, not $BASE"

        # Exit code 2 means "no such branch"; any other failure must not read as a missing branch.
        status=0
        git ls-remote --exit-code --heads origin "refs/heads/$branch" >/dev/null 2>&1 || status=$?
        case "$status" in
            0) ;;
            2) merge_refuse branch "origin has no branch $branch" ;;
            *) die "git ls-remote origin failed (exit $status)." ;;
        esac
        git fetch -q origin "+refs/heads/$BASE:refs/remotes/origin/$BASE" "+refs/heads/$branch:refs/remotes/origin/$branch" \
            || die "git fetch origin failed."
        origin_branch="$(git rev-parse --verify -q "refs/remotes/origin/$branch^{commit}")" || die "origin/$branch is missing after fetch."
        [ "$origin_branch" = "$tested" ] || merge_refuse branch "origin/$branch is $origin_branch, not the tested SHA"
        # Exit code 1 means "not an ancestor"; any other failure must not read as an outdated base.
        status=0
        git merge-base --is-ancestor "refs/remotes/origin/$BASE" "$tested" || status=$?
        case "$status" in
            0) ;;
            1) merge_refuse base "origin/$BASE is not an ancestor of the tested SHA: rebase first" ;;
            *) die "git merge-base failed (exit $status)." ;;
        esac
        # The coordinator runs the commands of .agent-queue/config.json: a task never changes them, only the owner does.
        # Explicit options: diff.relative, diff.ignoreSubmodules, an external diff or GIT_LITERAL_PATHSPECS must not hide a
        # change, and icase catches an alias such as .AGENT-QUEUE/ that a case-insensitive checkout would write over the
        # real directory.
        touched="$(git --no-literal-pathspecs diff --name-only --no-renames --no-relative --ignore-submodules=none --no-ext-diff --no-textconv \
            "refs/remotes/origin/$BASE...$tested" -- ':(top,literal,icase).agent-queue')" \
            || die "git diff origin/$BASE...$tested failed (exit $?)."
        [ -z "$touched" ] || merge_refuse config "the branch changes ${touched//$'\n'/, }: the queue's settings (.agent-queue/) are changed by the owner only"

        # The self-check of this task at the tested SHA, against the task as it is now (its points, its picture in force),
        # and the same list in the PR body. The file is read once, into a snapshot: every check below and the section
        # compared with the PR body are of that snapshot, whatever happens to the file meanwhile.
        [ -f "$selfcheck" ] || merge_refuse self-check "no self-check file $selfcheck"
        CHECK_SNAPSHOT="$(mktemp)" || die "Cannot make a temporary file for the snapshot of $selfcheck."
        cp -- "$selfcheck" "$CHECK_SNAPSHOT" || die "Cannot read $selfcheck."
        thread="$(issue_thread "$number")"
        expected="$(self_check_expected "$thread")"
        problems="$(self_check_problems "$CHECK_SNAPSHOT" "$number" "$tested" "$expected")"
        [ -z "$problems" ] || merge_refuse self-check "$selfcheck: ${problems//$'\n'/; }"
        # The list only: the line of the full run is not compared (a later run of the same commit may word it otherwise).
        section="$(self_check_section "$CHECK_SNAPSHOT" "")"
        problems="$(pr_list_problem "$body" "$section")"
        [ -z "$problems" ] || merge_refuse self-check "the section «Самопроверка» of $body is not the list of $selfcheck: $problems (agent-queue self-check $number $selfcheck prints it)"
        reviewed="$tested"

        run="$(green_test_run "$tested")"
        if [ -z "$run" ]; then
            problems="$(test_run_notes "$tested")"
            merge_refuse tests "no full green $TESTS_FULL run of the tested SHA is recorded ($([ -n "$problems" ] && echo "runs: ${problems//$'\n'/; }" || echo "no runs at all"))"
        fi

        # The changes in GitHub happen under the merge mutex, after checking again that <owner> holds the lock and no update
        # of the main checkout is open: a coordinator whose lease another one broke while it checked stops here. The
        # section is a subshell with its own trap; a refusal there exits 4 with its answer printed (ANSWER_CODE).
        ANSWER_CODE=4
        (
            flock -w 120 7 || die "Could not take $(common_dir)/agent-merge.mutex."
            ANSWER_CODE=""
            trap answer_or_error EXIT
            holder="$(read_lock_holder "$(common_dir)/agent-merge.lock")" || die "Cannot read the merge lock."
            [ "$holder" = "$owner" ] || merge_refuse lock "the merge lock is held by '${holder:-nobody}' now, not '$owner'"
            record="$(open_sync_record)"
            [ -z "$record" ] || merge_refuse pending "an update of the main checkout to $(jq -r .target <<<"$record") was opened meanwhile: finish it first (step 7)"
            gh pr edit "$pr" -R "$REPO" --body-file "$body" >/dev/null
            [ "$draft" != true ] || gh pr ready "$pr" -R "$REPO" >/dev/null
            # The task, then the PR, read again as close to the merge as can be — the PR last: a new picture section, a
            # cancellation or a changed point of the task, and an edited section «Самопроверка» of the PR, posted while
            # merge ran, are not merged. Both are checked against the same snapshot of the self-check, and its section.
            thread="$(issue_thread "$number")"
            expected="$(self_check_expected "$thread")"
            problems="$(self_check_problems "$CHECK_SNAPSHOT" "$number" "$tested" "$expected")"
            [ -z "$problems" ] || merge_refuse self-check "the task changed while merge ran: $selfcheck: ${problems//$'\n'/; }"
            # The base may have changed since the list above; verify_merged checks the result whatever happens in between.
            view="$(gh pr view "$pr" -R "$REPO" --json baseRefName,body)"
            base="$(jq -r .baseRefName <<<"$view")"
            [ "$base" = "$BASE" ] || merge_refuse pr "PR #$pr now targets $base, not $BASE"
            jq -j '.body // ""' <<<"$view" >"$CHECK_SNAPSHOT.pr" || die "Cannot write $CHECK_SNAPSHOT.pr."
            problems="$(pr_list_problem "$CHECK_SNAPSHOT.pr" "$section")"
            [ -z "$problems" ] || merge_refuse self-check "the section «Самопроверка» of PR #$pr changed while merge ran: $problems (agent-queue self-check $number $selfcheck prints it)"
            # Merges only while the PR's head is still the tested commit.
            gh pr merge "$pr" -R "$REPO" --merge --match-head-commit "$tested" >/dev/null
        ) 7>"$(common_dir)/agent-merge.mutex"
        ANSWER_CODE=""
        verify_merged
        log "PR #$pr merged: $merge_commit."
        outcome=merged
    fi

    # The clean-up changes GitHub too: under the merge mutex, after checking again that <owner> holds the lock and no
    # update of the main checkout is open — for this call's merge and for one an earlier call made. A coordinator that
    # lost the lease meanwhile stops with an error (the PR is merged; the coordinator holding the lock finishes the rest).
    (
        local holder record
        flock -w 120 7 || die "Could not take $(common_dir)/agent-merge.mutex."
        holder="$(read_lock_holder "$(common_dir)/agent-merge.lock")" || die "Cannot read the merge lock."
        [ "$holder" = "$owner" ] \
            || die "PR #$pr is merged, but the merge lock is held by '${holder:-nobody}' now, not '$owner': the branch and the issue are left to it."
        record="$(open_sync_record)"
        [ -z "$record" ] \
            || die "PR #$pr is merged, but an update of the main checkout to $(jq -r .target <<<"$record") was opened meanwhile: the branch and the issue are left as they are."
        merge_cleanup
    ) 7>"$(common_dir)/agent-merge.mutex"
}

# The clean-up after a merge (in the fenced section of cmd_merge, with its locals): the branch, the issue, the answer.
merge_cleanup() {
    # The branch is deleted only while it is the tested commit (a lease on it): commits pushed after it are nobody's
    # tested work, so a moved branch is kept and named in branch_moved.
    remote_head="$(remote_branch_head "$branch")"
    if [ "$remote_head" = "$tested" ]; then
        if git push -q --force-with-lease="refs/heads/$branch:$tested" origin --delete "$branch"; then
            branch_deleted=true
            remote_head=""
        else
            # Refused or failed: the branch moved or went away in the meantime, or origin is unreachable.
            remote_head="$(remote_branch_head "$branch")"
            [ "$remote_head" != "$tested" ] || die "git push --delete $branch failed; run merge again."
        fi
    fi
    if [ -z "$remote_head" ]; then
        git update-ref -d "refs/remotes/origin/$branch" 2>/dev/null || true
    else
        branch_moved="$remote_head"
        log "origin/$branch is $branch_moved, not the tested SHA: kept, not deleted."
    fi

    # GitHub closes the issue by `Closes #N` a moment after the merge, but not always (#165).
    while true; do
        issue_state="$(gh issue view "$number" -R "$REPO" --json state --jq .state)"
        [ "$issue_state" = OPEN ] || break
        if [ "$waited" -ge "$CLOSE_WAIT_SECONDS" ]; then
            gh issue close "$number" -R "$REPO" --comment "🤖 Задачу закрыл координатор: PR #$pr влит (merge-коммит \`$merge_commit\`), а \`Closes #$number\` её не закрыл." >/dev/null
            issue_closed=true
            break
        fi
        sleep 2
        waited=$((waited + 2))
    done

    merge_json "$outcome"
}

# The driver of the autopilot (autopilot has-work, lease, step, parts, divide, …).
# shellcheck source=lib/autopilot.sh
. "$(dirname "${BASH_SOURCE[0]}")/autopilot.sh"

# The config and the GitHub user are read (under the startup trap): from here on each command's own trap.
case "$command" in
    setup-labels | enqueue | enqueue-plan | list | has-work | claim | owner | confirm | starter | block | release | self-check | merge | finish) init_github ;;
    # The lease, the automation's command and its check, the worktree of the acceptance and the stand check need no GitHub.
    autopilot) case "$subcommand" in lease | automation | worktree | stand) ;; *) init_github ;; esac ;;
esac
case "$command" in
    has-work) trap has_work_failed EXIT ;;
    autopilot) if [ "$subcommand" = has-work ]; then trap driver_has_work_failed EXIT; else trap answer_or_error EXIT; fi ;;
    review-check | test-result | self-check | merge | enqueue-plan | confirm | starter | worktree-setup | finish) trap answer_or_error EXIT ;;
    *) trap - EXIT ;;
esac
case "$command" in
    setup-labels) cmd_setup_labels ;;
    enqueue) cmd_enqueue "${2:-}" "${3:-}" ;;
    enqueue-plan) cmd_enqueue_plan "${@:2}" ;;
    list) cmd_list ;;
    has-work) cmd_has_work ;;
    claim) cmd_claim "${2:-}" "${3:-}" ;;
    owner) cmd_owner "${2:-}" "${3:-}" ;;
    confirm) cmd_confirm "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}" ;;
    starter) cmd_starter "${@:2}" ;;
    worktree-setup) cmd_worktree_setup "${2:-}" "${3:-}" ;;
    finish) cmd_finish "${2:-}" "${3:-}" "${4:-}" "${5:-}" ;;
    salvage) cmd_salvage "${2:-}" ;;
    block) cmd_block "${2:-}" "${3:-}" ;;
    release) cmd_release "${2:-}" ;;
    merge-lock) cmd_merge_lock "${2:-}" "${3:-}" "${4:-}" ;;
    sync-main) cmd_sync_main "${2:-}" ;;
    after-merge-done) cmd_after_merge_done "${@:2}" ;;
    sync-open) cmd_sync_open ;;
    review-check) cmd_review_check "${2:-}" "${3:-}" "${4:-}" ;;
    test-result) cmd_test_result "${2:-}" ;;
    self-check) cmd_self_check "${2:-}" "${3:-}" ;;
    merge) cmd_merge "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}" ;;
    autopilot) cmd_autopilot "${@:2}" ;;
    *) die "usage: agent-queue setup-labels|enqueue|enqueue-plan|list|has-work|claim|owner|confirm|starter|worktree-setup|finish|salvage|block|release|merge-lock|sync-main|review-check|test-result|self-check|merge|after-merge-done|sync-open|autopilot (see the header)" ;;
esac
