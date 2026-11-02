# shellcheck shell=bash
# shellcheck disable=SC2154,SC2153 # REPO, BASE, CACHE_DIR, OWNER, the labels and the jq definitions are set by lib/queue.sh
# The driver of the autopilot of an MVP (docs/autopilot.md, «Драйвер»; one run of it: skill/agent-queue/references/
# autopilot-driver.md). The Orca automation «<project>: автопилот» (templates/orca-autopilot.txt, printed by
# `autopilot automation`) starts a driver in the main checkout every 30 minutes when `autopilot has-work` finds work for
# it. The driver holds the lease of the MVP issue, finishes the step a crashed driver left unfinished, splits the tasks
# handed over to splitting (agent:split), posts the daily summary and starts the acceptance step; it writes and merges
# no code. lib/queue.sh sources this file and dispatches `agent-queue autopilot <subcommand>` here; the helpers
# (issue_rest, comment_once, owner_issues, plan_jq, mvp_status, decision_post, …) are its.
#
#   autopilot has-work                exit 0 if an open MVP issue of the owner with agent:mvp and agent:autopilot —
#                                     not blocked, its lease not held by a running driver — has work for the driver
#                                     (`work` of `autopilot state`), 1 if none, 2 if GitHub, git or jq could not be read
#                                     (scheduler precheck of the driver's automation); one read of GitHub when there is
#                                     no such issue
#   autopilot state [<mvp-issue>]     what the driver needs of the MVP issue #E, JSON {mvp, title, autopilot, reason,
#                                     blocked, lease, unfinished, split, summary, tasks, acceptance, work}; without an
#                                     issue a JSON array of the states of every open MVP issue of the owner with
#                                     agent:mvp and agent:autopilot; changes nothing
#   autopilot lease acquire|release <owner> <mvp-issue>
#                                     take, or renew, the lease of #E for the driver <owner> (a file in the git common
#                                     dir, like the merge lock); exit 2 at once, without waiting, when another owner
#                                     holds a lease renewed within DRIVER_LEASE_MINUTES; release it
#   autopilot step start|end <owner> <mvp-issue> <step> [text-file|-]
#                                     renew the lease and post the mark «🤖 Драйвер: начат|закончен шаг «<step>»
#                                     (<owner>).» in #E, once (<step>: «деление #<N>», «сводка», «приёмка <n>»); JSON
#                                     {mvp, step, mark, posted}; exit 2 when another driver holds the lease, 4 (nothing
#                                     posted) when start finds #E not under the autopilot or end finds no started step
#   autopilot parts <issue> <answer-file|->
#                                     check Fable's parts plan for the split of #N and save it once in the cache dir
#                                     (keys split-<N>-<k>, part_of <N>, a line on the material): JSON {issue, mvp, file,
#                                     saved, keys}; a plan saved already is kept, the answer is not read; exit 4 when #N
#                                     is not handed over to splitting under the autopilot or is a part, 5 when the answer
#                                     is refused (reasons on stderr); nothing saved then
#   autopilot divide <issue>          split #N by its saved parts plan, each step once and in this order: the parts
#                                     (enqueue-plan --mvp with part_of), the decision «🤖 Решение по #N: деление», the
#                                     lines «Зависит от» of the tasks that depended on #N, its open pull request closed
#                                     unmerged, #N closed with links to the parts; JSON {issue, mvp, parts, decision,
#                                     dependents, prs, closed}; exit 3 when no parts plan is saved, 4 when #N is not
#                                     handed over to splitting under the autopilot or is a part, 5 when the MVP issue
#                                     refuses the parts (its limit total, its checklist; reasons on stderr): nothing
#                                     changed by that run
#   autopilot summary <mvp-issue>     post the daily summary «🤖 Сводка автопилота MVP #E …» when it is due — 24 hours
#                                     after the last one, or after #E was created: JSON {mvp, posted, last, next}; exit 4
#                                     when #E is not under the autopilot
#   autopilot block <issue> <reason-file|->
#                                     hand an MVP issue or a task of an MVP over to the owner: the reason as a comment
#                                     (once), the label agent:blocked, agent:split and agent:in-progress removed; JSON
#                                     {issue, comment}; exit 4 for an issue that is neither
#   autopilot automation              print the command that creates the driver's automation «<project>: автопилот»
#
# Every command changes GitHub only under the conditions it names; a failure of gh, git or jq is an error (exit 1; 2 for
# has-work), never «no work», «not due», «free» or «refused». Formats of the marks, the summary and the comments:
# docs/autopilot.md, «Драйвер».

# How long a lease of the driver holds without being renewed: a Fable run with effort max lasts well below it. The
# driver renews it at every step and before and after every long call.
DRIVER_LEASE_MINUTES="${AGENT_QUEUE_AUTOPILOT_LEASE_MINUTES:-90}"
# The summary is due this long after the previous one (or after the MVP issue was created).
DRIVER_SUMMARY_SECONDS=86400
DRIVER_SUMMARY_PREFIX='🤖 Сводка автопилота'
# Fable splits a task into so many parts.
DRIVER_PARTS_MIN=2
DRIVER_PARTS_MAX=3
# The schedule of the driver's automation.
DRIVER_TRIGGER='*/30 * * * *'
DRIVER_KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

# jq definitions of the driver, run after JQ_DEFS, PLAN_JQ and LIMITS_JQ (plan_jq; AUTOPILOT_JQ where named).
#   step_marks       the marks of the driver among the comments of an MVP issue ({user, body, created_at, i}, i — the
#                    position in the thread): {kind: start|end, step, by, at, i}
#   unfinished_steps over the marks: every step whose latest mark is a start, oldest first, with {kind, issue}
#   driver_state     the answer of `autopilot state`
#   parts_errors     what is wrong with Fable's answer for the split of #$n; parts_plan — the answer as an enqueue-plan
#                    file with part_of
#   deps_rewrite     a body with every dependency on #$n replaced by the parts
#   summary_text     the daily summary
DRIVER_JQ='
def step_marks($owner):
    [.[] | select(.user == $owner) | . as $c | ((.body // "") | split("\n")[0] | sub("\r$"; ""))
        | capture("^🤖 Драйвер: (?<kind>начат|закончен) шаг «(?<step>[^»]+)» \\((?<by>[^()\\s]+)\\)")
        | {kind: (if .kind == "начат" then "start" else "end" end), step, by, at: $c.created_at, i: $c.i}];
def step_info:
    if test("^деление #[0-9]+$") then {kind: "split", issue: (capture("#(?<n>[0-9]+)") | .n | tonumber)}
    elif . == "сводка" then {kind: "summary", issue: null}
    elif test("^приёмка [0-9]+$") then {kind: "acceptance", issue: null}
    else {kind: "unknown", issue: null} end;
def unfinished_steps:
    group_by(.step) | map(max_by(.i)) | map(select(.kind == "start")) | sort_by(.i)
    | map({step, by, at} + (.step | step_info));
def numbered: to_entries | map(.value + {i: .key});
def mvp_reason($n; $owner; $labels):
    [.labels[]?.name] as $ml
    | if has("pull_request") then "#\($n) is a pull request, not an MVP issue"
      elif .user.login != $owner then "#\($n) was not opened by \($owner): not an MVP issue of the queue"
      elif ($ml | index($labels.mvp)) == null then "#\($n) has no label \($labels.mvp): not an MVP issue"
      elif .state != "open" then "the MVP issue #\($n) is closed"
      elif ($ml | index($labels.autopilot)) == null then "the MVP issue #\($n) has no label \($labels.autopilot): the autopilot is off"
      else null end;
# The last summary of #$n among its comments, null when none.
def last_summary($owner; $prefix): [.[] | select(.user == $owner and ((.body // "") | startswith($prefix))) | .created_at] | max;
# Over [MVP issue #$n as `gh api` JSON, its comments, the open issues of the owner (REST_ISSUE_JQ)]; $lease: {owner, age}
# of the lease file or null.
def driver_state($n; $owner; $labels; $now; $lease; $lease_seconds; $summary_seconds; $prefix):
    .[0] as $m | .[1] as $comments | .[2] as $open
    | ($m | mvp_reason($n; $owner; $labels)) as $reason
    | (([$m.labels[]?.name] | index($labels.blocked)) != null) as $blocked
    | ($comments | numbered | step_marks($owner)) as $marks
    | ($marks | unfinished_steps) as $unfinished
    | [$open[] | select(task_of($n; $owner))] as $tasks
    | [$tasks[] | [.labels[]?.name] as $l | select(($l | index($labels.split)) != null and ($l | index($labels.blocked)) == null)
        | {issue: .number, part_of: (.body | part_refs | first)}] as $split
    | (($m.body // "") | checklist_parse) as $c
    | (if $c == null then null else $c.items | map(.key) | unique | length end) as $count
    | (if $c == null then null else [$c.items[] | select(.number == null)] | length end) as $not_queued
    | ($c != null and $count > 0 and $not_queued == 0 and $tasks == []) as $all_closed
    | ($comments | last_summary($owner; $prefix)) as $last
    | ((($last // $m.created_at) | fromdateiso8601) + $summary_seconds) as $next
    | (if $count == null then null else "приёмка \($count)" end) as $acceptance
    | ($all_closed and ([$marks[] | select(.step == $acceptance)] == [])) as $acceptance_due
    | {mvp: $n, title: $m.title, autopilot: ($reason == null), reason: $reason, blocked: $blocked,
       lease: (if $lease == null then null
               else {owner: $lease.owner, minutes: ($lease.age / 60 | floor), fresh: ($lease.age < $lease_seconds)} end),
       unfinished: $unfinished, split: $split,
       summary: {due: ($now >= $next), last: $last, next: ($next | todate)},
       tasks: {count: $count, open: ($tasks | length), not_queued: $not_queued, all_closed: $all_closed},
       acceptance: {due: $acceptance_due, step: $acceptance},
       work: (if $reason != null or $blocked then []
              else [(if $unfinished != [] then "unfinished" else empty end), (if $split != [] then "split" else empty end),
                    (if $now >= $next then "summary" else empty end), (if $acceptance_due then "acceptance" else empty end)] end)};
# Over Fable answer for the split of #$n: its problems, one string each. $allowed — the keys of tasks of the MVP a part
# may depend on: closed ones and those #$n itself depends on (any other open task could wait for #$n, and the parts that
# replace it would wait for it in turn).
def parts_errors($n; $min; $max; $allowed):
    if type != "object" then ["the answer is not a JSON object {\"reasoning\": …, \"tasks\": […]}"]
    else
        [(keys_unsorted - ["reasoning", "tasks"])[] | "unknown field \(tojson) of the answer (only reasoning and tasks)"]
        + (if .reasoning | text_ok then [] else ["reasoning: the reasoning of Fable as a non-empty text expected"] end)
        + (if (.reasoning | type) == "string" and (.reasoning | length) > 20000 then ["reasoning: at most 20000 characters"] else [] end)
        + [.reasoning | strings | marker_problem | "reasoning \(.)"]
        + (if (.tasks | type) == "array" and (.tasks | length) >= $min and (.tasks | length) <= $max then []
           else ["tasks: \($min) to \($max) parts expected"] end)
        + [(.tasks | if type == "array" then . else [] end) as $t | $t | to_entries[] | .key as $i | .value
            | if type != "object" then "tasks[\($i)]: an object expected"
              else ((keys_unsorted - ["title", "what", "acceptance", "packages", "depends_on", "stage"])[]
                      | "tasks[\($i)]: unknown field \(tojson) (the command names the parts itself: split-\($n)-\($i + 1))"),
                   (if ((.depends_on // []) | type) != "array" then "tasks[\($i)]: depends_on: an array expected"
                    else (.depends_on // [])[]
                        | if type == "number" then
                            select(. != floor or . < 1 or . > ($t | length) or . == $i + 1)
                            | "tasks[\($i)]: depends_on: \(.) is not the number of another part (1 to \($t | length))"
                          elif type == "string" then
                            select(. as $k | $allowed | index([$k]) == null)
                            | "tasks[\($i)]: depends_on: «\(.)» is neither a closed task of the MVP nor one #\($n) depends on: a part depends only on those and on the other parts (by number)"
                          else "tasks[\($i)]: depends_on: \(tojson) is neither a key nor a number" end
                    end)
              end]
    end;
def parts_plan($n; $material):
    {part_of: $n,
     tasks: [.tasks | to_entries[] | .key as $i | .value
        | {key: "split-\($n)-\($i + 1)", title,
           what: (if (.what | type) == "string" then (.what | sub("\\s+$"; "")) + "\n\n" + $material else .what end),
           acceptance}
          + (if has("packages") then {packages} else {} end)
          + (if has("depends_on") then {depends_on: (.depends_on | map(if type == "number" then "split-\($n)-\(.)" else . end))} else {} end)
          + {stage}]};
def deps_rewrite($n; $parts):
    (.body // "") | split("\n")
    | map(. as $line
        | ($line | sub("\r$"; "") | gsub("[*_`]"; "") | sub("^[\\s>#]*"; "") | sub("^([-+]|[0-9]+[.)])\\s+"; "")
            | sub("^\\[[ xX]\\]\\s*"; "")) as $norm
        | if ($norm | test("^(Зависит|зависит|Depends|depends) (от|on)([\\s:#]|$)"))
          then $line | gsub("(?:https?://[^\\s)\\]]*)?/issues/\($n)(?![0-9])|#\($n)(?![0-9])"; $parts)
          else $line end)
    | join("\n");
# Over [MVP issue, its comments, the open issues of the owner, the state of `autopilot limits` (mvp_state), the issues of
# the owner updated within 24 hours, the issues in progress, the merges within 24 hours, the questions of the blocked
# tasks [{issue, question}]].
def summary_text($n; $owner; $labels; $now; $max; $prefix):
    .[0] as $m | .[1] as $comments | .[2] as $open | .[3] as $st | .[4] as $recent | .[5] as $active | .[6] as $merges
    | .[7] as $questions
    | ($now - 86400) as $since
    | [$open[] | select(task_of($n; $owner))] as $tasks
    | ((($recent // []) + ($active // []) + $tasks) | map(select(task_of($n; $owner)))
        | map({key: (.number | tostring), value: .title}) | from_entries) as $titles
    | def name: "#\(.) «\($titles[tostring] // "")»";
      def list: if . == [] then "ничего" else map(name) | join(", ") end;
      def labelled($l): [$tasks[] | select(([.labels[]?.name] | index($l)) != null) | .number] | sort;
    ([($merges // [])[] | select(.issue as $i | $titles | has($i | tostring)) | .issue] | unique) as $merged
    | [$comments[] | select(.user == $owner and ((.body // "") | startswith("🤖 Решение по #"))
        and (.created_at | fromdateiso8601) >= $since)
        | (.body | split("\n")[0]) | capture("^🤖 Решение по #(?<n>[0-9]+): (?<kind>.+)$") | "по #\(.n) (\(.kind | sub("\\s+$"; "")))"] as $decisions
    | ((($m.body // "") | checklist_parse) // {items: []}).items as $items
    | [$tasks[].number] as $open_numbers
    | ($items | group_by(.stage) | map(
        (map(select(.number == null or (.number as $x | $open_numbers | index($x) != null)))) as $left
        | "- Этап \(.[0].stage // "без номера"): "
          + (if $left == [] then "готово (\(length) из \(length))"
             else "осталось \($left | length) из \(length) — \($left | map(if .number == null then "ещё не в очереди" else "#\(.number)" end) | join(", "))" end))) as $stages
    | [("🤖 Сводка автопилота MVP #\($n) — \($now | strftime("%Y-%m-%d %H:%M")) UTC, за последние 24 часа"), "",
       "**Влито:** \($merged | list).",
       "**В работе:** \(($st.tasks_in_progress // labelled($labels.active)) | list).",
       "**На делении:** \(labelled($labels.split) | list).",
       (labelled($labels.blocked) as $b
        | if $b == [] then "**Заблокировано:** ничего."
          else "**Заблокировано — нужен владелец:**",
               ($b[] | . as $i | "- \(name):",
                (([$questions[] | select(.issue == $i) | .question] | first // "вопрос не найден в задаче")
                    | if length > 1500 then .[:1500] + " …" else . end | split("\n") | map("  > " + .) | join("\n")))
          end),
       "**Решения Fable:** \(if $decisions == [] then "нет" else "\($decisions | length) — \($decisions | join(", "))" end).",
       "**Осталось по этапам:**",
       (if $stages == [] then "- чек-лист задачи «MVP» не читается" else $stages[] end),
       (if $st.limits == null then "**Пределы:** блок «Пределы автопилота» не читается: \($st.problem)."
        else "**Пределы:** взято за сутки \($st.counts.per_day // "?") из \($st.limits.per_day) (`per_day`), в работе \($st.counts.in_progress // "?") из \($st.limits.in_progress) (`in_progress`), всего задач \($st.counts.total // "?") из \($st.limits.total) (`total`)." end)]
    | join("\n")
    | if length > $max then .[:$max - 100] + "\n\n… (сводка обрезана: она длиннее, чем принимает GitHub)" else . end;
'

# driver_jq [jq options] <program>: plan_jq with DRIVER_JQ and AUTOPILOT_JQ.
driver_jq() {
    local program="${*: -1}"
    plan_jq "${@:1:$#-1}" "$AUTOPILOT_JQ $DRIVER_JQ $program"
}

# driver_owner_ok <owner>: the id of a driver is one word without parentheses (it is named in the marks).
driver_owner_ok() {
    [[ "${1:-}" =~ ^[^[:space:]\(\)]+$ ]] || die "The owner of the lease is one word without spaces or parentheses (orca:\$ORCA_TERMINAL_HANDLE), got '${1:-}'."
}

driver_lease_file() { printf '%s/agent-autopilot-%s.lock\n' "$(common_dir)" "$1"; }

# driver_lease_json <E>: {owner, age} (seconds since the lease was renewed) of the lease of #E, null when it is free; a
# lease file that cannot be read is an error, never a free lease.
driver_lease_json() {
    local lock holder mtime now
    lock="$(driver_lease_file "$1")"
    holder="$(read_lock_holder "$lock")" || die "Cannot read $lock: an unreadable lease is never taken for a free one."
    if [ -z "$holder" ]; then
        echo null
        return 0
    fi
    if ! mtime="$(stat -c %Y -- "$lock" 2>/dev/null)"; then
        # Released between the two reads (they are not under the mutex): free.
        [ -e "$lock" ] || {
            echo null
            return 0
        }
        die "Cannot read the time of $lock."
    fi
    now="$(date +%s)" || die "Could not read the clock."
    jq -cn --arg owner "$holder" --argjson age "$((now - mtime))" '{owner: $owner, age: $age}'
}

# driver_lease_try <owner> <E>: the lease of #E as merge_lock_try takes the merge lock — the file names its owner, every
# read-modify-write of it under a short flock, its mtime the lease. Exit 2 (the holder on stdout) while another owner
# holds a lease renewed within DRIVER_LEASE_MINUTES; an older one is broken. Exit 3 for a lease file that cannot be read.
driver_lease_try() {
    local owner="$1" mvp="$2" lock holder mtime now
    lock="$(driver_lease_file "$mvp")"
    (
        flock -w 120 7 || exit 1
        holder="$(read_lock_holder "$lock")" || exit 3
        if [ -n "$holder" ] && [ "$holder" != "$owner" ]; then
            mtime="$(stat -c %Y -- "$lock")" || exit 1
            now="$(date +%s)" || exit 1
            if [ "$((now - mtime))" -lt "$((DRIVER_LEASE_MINUTES * 60))" ]; then
                printf '%s\n' "$holder"
                exit 2
            fi
            log "Breaking the lease of MVP #$mvp held by '$holder': not renewed for $DRIVER_LEASE_MINUTES min."
        fi
        printf '%s\n' "$owner" >"$lock"
    ) 7>"$(common_dir)/agent-autopilot.mutex"
}

# driver_lease <owner> <E>: takes or renews the lease; exit 2 (an answer) while another driver holds it.
driver_lease() {
    local holder status=0
    holder="$(driver_lease_try "$1" "$2")" || status=$?
    case "$status" in
        0) ;;
        2)
            log "The lease of MVP #$2 is held by '$holder', renewed within $DRIVER_LEASE_MINUTES min: another driver runs — this one stops here."
            answer 2
            ;;
        3) die "Cannot read $(driver_lease_file "$2"): an unreadable lease is never taken for a free one." ;;
        *) die "Could not take $(common_dir)/agent-autopilot.mutex." ;;
    esac
}

cmd_autopilot_lease() {
    local usage="usage: agent-queue autopilot lease acquire|release <owner> <mvp-issue>"
    local action="${1:-}" owner="${2:-}" mvp="${3:-}" lock holder
    [ "$#" -eq 3 ] || die "$usage"
    driver_owner_ok "$owner"
    require_issue_number "$mvp"
    lock="$(driver_lease_file "$mvp")"
    case "$action" in
        acquire)
            driver_lease "$owner" "$mvp"
            log "The lease of MVP #$mvp is held by $owner (renewed)."
            ;;
        release)
            (
                flock -w 120 7 || exit 1
                holder="$(read_lock_holder "$lock")" || die "Cannot read $lock."
                [ -n "$holder" ] || exit 0
                [ "$holder" = "$owner" ] || die "The lease of MVP #$mvp is held by '$holder', not '$owner'."
                rm -f "$lock"
                log "The lease of MVP #$mvp released by $owner."
            ) 7>"$(common_dir)/agent-autopilot.mutex"
            ;;
        *) die "$usage" ;;
    esac
}

# driver_comments <E>: the comments of #E, oldest first, as [{user, body, created_at}] (REST, every page).
driver_comments() {
    gh api "repos/$REPO/issues/$1/comments?per_page=100" --paginate \
        --jq '.[] | {user: .user.login, body: (.body // ""), created_at}' | jq -c -s . \
        || die "Could not read the comments of #$1 (gh api failed)."
}

# driver_open_load: DRIVER_OPEN := the open issues of the owner (pull requests marked, REST_ISSUE_JQ), every page; read
# once per command, in its shell.
DRIVER_OPEN=""
driver_open_load() {
    [ -z "$DRIVER_OPEN" ] || return 0
    DRIVER_OPEN="$(gh api "repos/$REPO/issues?state=open&creator=$OWNER&per_page=100" --paginate --jq "$REST_ISSUE_JQ" \
        | jq -c -s .)" || die "Could not read the open issues of $REPO (gh api failed)."
}

# driver_mvps: the open MVP issues of the owner with agent:mvp and agent:autopilot (REST, every page), as REST_ISSUE_JQ.
driver_mvps() {
    gh api "repos/$REPO/issues?state=open&labels=$LABEL_MVP,$LABEL_AUTOPILOT&creator=$OWNER&per_page=100" --paginate \
        --jq "$REST_ISSUE_JQ" | jq -c -s 'map(select(.pull_request | not))' \
        || die "Could not read the MVP issues of $REPO (gh api failed)."
}

# driver_state <E> [<issue JSON>]: the answer of `autopilot state <E>`. driver_open_load first, in the shell of the
# command.
driver_state() {
    local number="$1" json="${2:-}" comments lease now labels
    [ -n "$json" ] || json="$(issue_rest "$number")"
    [ -n "$json" ] || die "#$number is not an issue of $REPO."
    comments="$(driver_comments "$number")"
    lease="$(driver_lease_json "$number")"
    now="$(date -u +%s)" || die "Could not read the clock."
    labels="$(limit_labels)"
    printf '%s\n' "$json" "$comments" "$DRIVER_OPEN" \
        | driver_jq -c -s --argjson n "$number" --arg owner "$OWNER" --argjson labels "$labels" --argjson now "$now" \
            --argjson lease "$lease" --argjson lease_seconds "$((DRIVER_LEASE_MINUTES * 60))" \
            --argjson summary_seconds "$DRIVER_SUMMARY_SECONDS" --arg prefix "$DRIVER_SUMMARY_PREFIX" \
            'driver_state($n; $owner; $labels; $now; $lease; $lease_seconds; $summary_seconds; $prefix)'
}

# driver_has_work_failed: the EXIT trap of `autopilot has-work` until it has its answer — any failure is exit 2, never
# «no work».
driver_has_work_failed() {
    local status=$?
    [ "$status" -ne 0 ] || return 0
    log "ERROR: autopilot has-work could not read the MVP issues (exit $status)." || :
    exit 2
}

cmd_autopilot_has_work() {
    local listing numbers number json blocked lease fresh state work found=no
    [ "$#" -eq 0 ] || die "usage: agent-queue autopilot has-work"
    # One read when the project has no MVP issue under the autopilot: the precheck runs every 30 minutes everywhere.
    listing="$(driver_mvps)"
    numbers="$(jq -r '.[].number' <<<"$listing")"
    for number in $numbers; do
        json="$(jq -c --argjson n "$number" '.[] | select(.number == $n)' <<<"$listing")"
        blocked="$(jq -r --arg b "$LABEL_BLOCKED" '[.labels[]?.name] | index($b) != null' <<<"$json")"
        if [ "$blocked" = true ]; then
            log "MVP #$number has $LABEL_BLOCKED: the driver waits for the owner."
            continue
        fi
        lease="$(driver_lease_json "$number")"
        fresh="$(jq -r --argjson s "$((DRIVER_LEASE_MINUTES * 60))" 'if . != null and .age < $s then "yes" else "no" end' <<<"$lease")"
        if [ "$fresh" = yes ]; then
            log "MVP #$number: a driver holds its lease ($(jq -r .owner <<<"$lease")) — no second one."
            continue
        fi
        driver_open_load
        state="$(driver_state "$number" "$json")"
        work="$(jq -r '.work | join(", ")' <<<"$state")"
        if [ -n "$work" ]; then
            log "MVP #$number: work for the driver ($work)."
            found=yes
            break
        fi
        log "MVP #$number: nothing for the driver."
    done
    trap - EXIT
    [ "$found" = yes ]
}

cmd_autopilot_state() {
    local listing numbers number json states=()
    [ "$#" -le 1 ] || die "usage: agent-queue autopilot state [<mvp-issue>]"
    if [ "$#" -eq 1 ]; then
        require_issue_number "$1"
        driver_open_load
        driver_state "$1"
        return 0
    fi
    listing="$(driver_mvps)"
    numbers="$(jq -r '.[].number' <<<"$listing")"
    for number in $numbers; do
        driver_open_load
        json="$(jq -c --argjson n "$number" '.[] | select(.number == $n)' <<<"$listing")"
        states+=("$(driver_state "$number" "$json")")
    done
    printf '%s\n' "${states[@]}" | jq -c -s .
}

# driver_reason <E> <issue JSON>: why #E is not an MVP issue under the autopilot, nothing when it is.
driver_reason() {
    local labels
    labels="$(limit_labels)"
    driver_jq -r --argjson n "$1" --arg owner "$OWNER" --argjson labels "$labels" 'mvp_reason($n; $owner; $labels) // empty' <<<"$2"
}

# driver_require_mvp <E> <issue JSON>: refuses (exit 4, the reason on stderr) when #E is not under the autopilot. In the
# shell of the command: the code is the answer.
driver_require_mvp() {
    local reason
    reason="$(driver_reason "$1" "$2")"
    if [ -n "$reason" ]; then
        log "REFUSED: $reason. The driver does nothing for #$1: nothing was changed."
        answer 4
    fi
}

cmd_autopilot_step() {
    local usage="usage: agent-queue autopilot step start|end <owner> <mvp-issue> <step> [text-file|-]"
    local action="${1:-}" owner="${2:-}" mvp="${3:-}" step="${4:-}" source="${5:-}" text="" json comments last word tmp
    [ "$#" -ge 4 ] && [ "$#" -le 5 ] || die "$usage"
    case "$action" in
        start) word=начат ;;
        end) word=закончен ;;
        *) die "$usage" ;;
    esac
    driver_owner_ok "$owner"
    require_issue_number "$mvp"
    [[ "$step" =~ ^(деление\ #[0-9]+|сводка|приёмка\ [0-9]+)$ ]] \
        || die "step: «деление #<N>», «сводка» or «приёмка <n>» expected, got '$step'."
    [ -z "$source" ] || ap_text text "$source"
    # The lease first: a driver that lost it posts nothing.
    driver_lease "$owner" "$mvp"
    json="$(issue_rest "$mvp")"
    [ -n "$json" ] || die "#$mvp is not an issue of $REPO."
    [ "$action" != start ] || driver_require_mvp "$mvp" "$json"
    comments="$(driver_comments "$mvp")"
    last="$(driver_jq -r --arg owner "$OWNER" --arg step "$step" \
        'numbered | step_marks($owner) | map(select(.step == $step)) | max_by(.i) | .kind // "none"' <<<"$comments")"
    if [ "$action" = end ] && [ "$last" = none ]; then
        log "REFUSED: no step «$step» was started in #$mvp: there is nothing to end, nothing was posted."
        answer 4
    fi
    if [ "$action" = "$last" ]; then
        log "The mark «$word шаг «$step»» is the latest of the step in #$mvp already: not posted again."
        jq -cn --argjson mvp "$mvp" --arg step "$step" --arg mark "$action" '{mvp: $mvp, step: $step, mark: $mark, posted: false}'
        return 0
    fi
    tmp="$(mktemp)"
    # Once: a RETURN trap stays set, and would run again when cmd_autopilot returns.
    trap 'rm -f "$tmp"; trap - RETURN' RETURN
    printf '🤖 Драйвер: %s шаг «%s» (%s).\n' "$word" "$step" "$owner" >"$tmp"
    [ -z "$text" ] || printf '\n%s\n' "$text" >>"$tmp"
    gh issue comment "$mvp" -R "$REPO" --body-file "$tmp" >/dev/null
    jq -cn --argjson mvp "$mvp" --arg step "$step" --arg mark "$action" '{mvp: $mvp, step: $step, mark: $mark, posted: true}'
}

# driver_task <issue>: the issue as the driver sees it — ap_state (no comments read) with {title, open, split (has
# agent:split), deps (the numbers of its dependency lines)}.
driver_task() {
    local number="$1" task mvp_ref mvp_json=null
    task="$(issue_rest "$number")"
    [ -n "$task" ] || die "#$number is not an issue of $REPO."
    mvp_ref="$(jq -r "$MVP_LINES_JQ"' mvp_ref // ""' <<<"$task")"
    if [ -n "$mvp_ref" ]; then
        mvp_json="$(issue_rest "$mvp_ref")"
        [ -n "$mvp_json" ] || mvp_json=null
    fi
    printf '%s\n' "$task" "$mvp_json" '[]' false \
        | driver_jq -c -s --arg owner "$OWNER" --arg mvp_label "$LABEL_MVP" --arg autopilot_label "$LABEL_AUTOPILOT" \
            '.[0] as $t | ap_state($owner; $mvp_label; $autopilot_label)
             + {title: $t.title, open: ($t.state == "open"), split: (([$t.labels[]?.name] | index($split)) != null), deps: ($t | deps)}'
}

# driver_task_require <driver_task JSON>: refuses (exit 4) unless the issue is handed over to splitting (agent:split) under
# the autopilot and is no part of a split one. In the shell of the command.
driver_task_require() {
    local problem
    problem="$(jq -r 'if (.autopilot | not) then "\(.reason): the driver does not split #\(.issue)."
        elif .part_of != null then "#\(.issue) is a part of the split task #\(.part_of): a part is never split again — block it (agent-queue autopilot block), the owner decides."
        elif (.split | not) then "#\(.issue) has no label agent:split: it is not handed over to splitting."
        else empty end' <<<"$1")"
    if [ -n "$problem" ]; then
        log "REFUSED: $problem Nothing was changed."
        answer 4
    fi
}

# The saved parts plan of a split task: written once, read by every later run (a resumed split never asks Fable again).
driver_parts_file() { printf '%s/autopilot/split-%s.json\n' "$CACHE_DIR" "$1"; }

# driver_tasks_of <E>: the tasks of #E from the listing of every issue of the owner (mvp_tasks), one per key.
driver_tasks_of() {
    owner_issues | plan_jq -c --argjson mvp "$1" --arg owner "$OWNER" 'mvp_tasks($mvp; $owner) | group_by(.key) | map(.[0]) | sort_by(.number)'
}

# parts_refuse <problems>: `autopilot parts` refuses Fable's answer (exit 5), each line on stderr. In the shell of the
# command.
parts_refuse() {
    local line
    while IFS= read -r line; do log "REFUSED: $line"; done <<<"$1"
    log "Nothing was saved: give Fable these reasons and its answer back, then run autopilot parts again."
    answer 5
}

cmd_autopilot_parts() {
    local usage="usage: agent-queue autopilot parts <issue> <answer-file|->"
    local number="${1:-}" source="${2:-}" info mvp file answer raw parsed others allowed salvage material plan problems
    local wrapper dir tmp
    [ "$#" -eq 2 ] || die "$usage"
    require_issue_number "$number"
    info="$(driver_task "$number")"
    driver_task_require "$info"
    mvp="$(jq -r .mvp <<<"$info")"
    file="$(driver_parts_file "$number")"
    if [ -f "$file" ]; then
        log "The parts plan of #$number is saved already ($file): it is kept, the new answer is not used."
        jq -c --arg file "$file" '{issue, mvp, file: $file, saved: false, keys: [.plan.tasks[].key]}' "$file"
        return 0
    fi
    ap_text answer "$source"
    # Parsed inside a try: invalid JSON is a refused answer, a failing jq an error.
    raw="$(jq -c -n --arg text "$answer" 'try {plan: ($text | fromjson)} catch {error: (tostring | .[:300])}')"
    parsed="$(jq -r 'has("error")' <<<"$raw")"
    [ "$parsed" = false ] || parts_refuse "the answer is not valid JSON: $(jq -r .error <<<"$raw")"
    answer="$(jq -c .plan <<<"$raw")"
    others="$(driver_tasks_of "$mvp")"
    # A part depends only on closed tasks of the MVP, on those #N depends on and on the other parts.
    allowed="$(jq -c --argjson deps "$(jq -c .deps <<<"$info")" --argjson n "$number" \
        '[.[] | select(.number != $n and (.state == "CLOSED" or (.number as $x | $deps | index($x) != null))) | .key]' <<<"$others")"
    problems="$(driver_jq -r --argjson n "$number" --argjson min "$DRIVER_PARTS_MIN" --argjson max "$DRIVER_PARTS_MAX" \
        --argjson allowed "$allowed" 'parts_errors($n; $min; $max; $allowed)[]' <<<"$answer")"
    [ -z "$problems" ] || parts_refuse "$problems"
    # The material of the parts: the branch of #N and its latest salvage, named relative to the cache dir.
    salvage=""
    if [ -d "$CACHE_DIR/issue-$number" ]; then
        salvage="$(find "$CACHE_DIR/issue-$number" -mindepth 1 -maxdepth 1 -name 'salvage-*' -type d -printf '%f\n' | sort | tail -n 1)" \
            || die "Could not read $CACHE_DIR/issue-$number."
    fi
    material="Это часть задачи #$number, которую разделил автопилот MVP: часть делается заново от свежего \`origin/$BASE\`, как любая задача очереди. Сделанное в задаче #$number — только материал, не основа: ветка \`$(branch_for "$number")\`"
    if [ -n "$salvage" ]; then
        material+=" и сохранённая работа её worktree — \`issue-$number/$salvage\` в каталоге кэша очереди (\`agent-queue config cache_dir\`)."
    else
        material+="."
    fi
    plan="$(driver_jq -c --argjson n "$number" --arg material "$material" 'parts_plan($n; $material)' <<<"$answer")"
    problems="$(plan_jq -r --argjson with_mvp true --argjson mvp "$mvp" --argjson known "$(jq -c 'map(.key)' <<<"$others")" \
        --argjson max "$BODY_MAX" --argjson in_progress "$MVP_IN_PROGRESS" --argjson per_day "$MVP_PER_DAY" --arg docs "$(mvp_docs_url)" \
        'plan_problems($with_mvp; $mvp; $known; $max; $in_progress; $per_day; $docs)' <<<"$plan")"
    [ -z "$problems" ] || parts_refuse "$problems"
    problems="$(printf '%s\n' "$(issue_rest "$number")" "$plan" "$others" | plan_jq -r -s --argjson n "$number" --argjson mvp "$mvp" \
        --arg owner "$OWNER" '.[0] as $t | .[1] as $plan | .[2] as $others | part_problem($t; $plan; $others; $n; $mvp; $owner)')"
    [ -z "$problems" ] || parts_refuse "$problems"
    wrapper="$(jq -c -n --argjson issue "$number" --argjson mvp "$mvp" --arg title "$(jq -r .title <<<"$info")" \
        --argjson reasoning "$(jq -c .reasoning <<<"$answer")" --arg salvage "$salvage" --argjson plan "$plan" \
        '{issue: $issue, mvp: $mvp, title: $title, reasoning: $reasoning, salvage: ($salvage | select(. != "") // null), plan: $plan}')"
    # Written once: a link of a whole file, which fails when another run saved its plan first (that one is kept).
    dir="$(dirname "$file")"
    (umask 077 && mkdir -p "$dir")
    tmp="$(mktemp "$dir/.split-$number.XXXXXX")"
    printf '%s\n' "$wrapper" >"$tmp"
    if ln "$tmp" "$file" 2>/dev/null; then
        rm -f "$tmp"
        log "Saved the parts plan of #$number: $file."
        jq -c --arg file "$file" '{issue, mvp, file: $file, saved: true, keys: [.plan.tasks[].key]}' <<<"$wrapper"
    else
        rm -f "$tmp"
        [ -f "$file" ] || die "Could not save $file."
        log "Another run saved the parts plan of #$number meanwhile ($file): it is kept."
        jq -c --arg file "$file" '{issue, mvp, file: $file, saved: false, keys: [.plan.tasks[].key]}' "$file"
    fi
}

# driver_pr_comment_once <pr> <file>: comment_once for a pull request (its conversation is an issue thread).
driver_pr_comment_once() {
    local number="$1" file="$2" found
    found="$(gh api "repos/$REPO/issues/$number/comments?per_page=100" --paginate --jq '.[] | {user: .user.login, body}' \
        | jq -s --arg owner "$OWNER" --rawfile text "$file" \
            'def norm: gsub("\r"; "") | sub("\\s+$"; ""); ($text | norm) as $t | any(.[]; .user == $owner and ((.body // "") | norm) == $t)')"
    [ "$found" = true ] || gh pr comment "$number" -R "$REPO" --body-file "$file" >/dev/null
}

cmd_autopilot_divide() {
    local usage="usage: agent-queue autopilot divide <issue>"
    local number="${1:-}" file saved info mvp mvp_json others problem plan_file out status=0 parts body decision
    local dependent dependents=() waiting current new prs pr closed_prs=() text_file task_state links branch
    [ "$#" -eq 1 ] || die "$usage"
    require_issue_number "$number"
    file="$(driver_parts_file "$number")"
    if [ ! -f "$file" ]; then
        log "No parts plan of #$number is saved ($file): ask Fable, then agent-queue autopilot parts $number <answer>."
        answer 3
    fi
    saved="$(jq -c --argjson n "$number" 'if .issue == $n and (.mvp | type) == "number" and (.plan.tasks | type) == "array"
        and (.plan.part_of == $n) then . else error("not a parts plan of #\($n)") end' "$file")" \
        || die "$file is not a parts plan of #$number: remove it, and the next split asks Fable again."
    info="$(driver_task "$number")"
    driver_task_require "$info"
    mvp="$(jq -r .mvp <<<"$info")"
    [ "$(jq -r .mvp <<<"$saved")" = "$mvp" ] \
        || die "$file names MVP #$(jq -r .mvp <<<"$saved"), #$number is a task of MVP #$mvp: remove the file, and the next split asks Fable again."
    branch="$(branch_for "$number")"

    # 1. The limit total of #E, before anything is created (enqueue-plan refuses it with the same code as a broken plan).
    mvp_json="$(issue_rest "$mvp")"
    [ -n "$mvp_json" ] || die "#$mvp is not an issue of $REPO."
    others="$(driver_tasks_of "$mvp")"
    problem="$(printf '%s\n' "$mvp_json" "$(jq -c .plan <<<"$saved")" "$others" \
        | plan_jq -r -s --argjson n "$mvp" --arg label "$LABEL_AUTOPILOT" '.[1] as $plan | .[2] as $others | .[0] | total_problem($plan; $others; $n; $label)')"
    if [ -n "$problem" ]; then
        log "REFUSED: $problem"
        log "Nothing was created: #$number stays handed over to splitting until the owner raises total and removes $LABEL_BLOCKED from #$mvp."
        answer 5
    fi

    # 2. The parts, by enqueue-plan in a process of its own (its refusal is an exit code, not the end of this command).
    plan_file="$(mktemp)"
    # Once: a RETURN trap stays set, and would run again when cmd_autopilot returns.
    trap 'rm -f "$plan_file" "${text_file:-}"; trap - RETURN' RETURN
    jq .plan <<<"$saved" >"$plan_file"
    out="$("$BASH" "$0" enqueue-plan --mvp "$mvp" "$plan_file")" || status=$?
    case "$status" in
        0) ;;
        4)
            log "REFUSED: MVP #$mvp refuses the parts of #$number (the lines above): nothing was created; the owner fixes #$mvp."
            rm -f "$plan_file"
            answer 5
            ;;
        *) die "enqueue-plan --mvp $mvp failed (exit $status): run autopilot divide $number again, it creates only what is missing." ;;
    esac
    parts="$(jq -c '.tasks' <<<"$out")"
    links="$(jq -r --argjson parts "$parts" '[.plan.tasks[] | "#\($parts[.key]) «\(.title)»"] | join(", ")' <<<"$saved")"

    # 3. Fable's split in the decision log and in #N — the same text on every run.
    body="$(jq -r --argjson n "$number" --arg links "$links" \
        '"**Вопрос:** как разделить задачу #\($n) «\(.title)», отданную на деление (комментарий «🤖 Отдано на деление» в ней)?\n"
         + "**Решение:** разделить на \(.plan.tasks | length) части, которые вместе заново покрывают весь её объём: \($links). Задача #\($n) закрывается, зависевшие от неё задачи ждут части.\n"
         + "**Обоснование:** \(.reasoning | sub("\\s+$"; ""))"' <<<"$saved")"
    decision="$(decision_post "$number" "$mvp" деление "$body")"

    # 4. The tasks that depended on #N wait for its parts (while #N is open they wait anyway).
    driver_open_load
    waiting="$(plan_jq -r --argjson n "$number" --argjson parts "$parts" --arg owner "$OWNER" \
        '[.[] | select((.pull_request | not) and .user.login == $owner and .number != $n and (.number as $x | [$parts[]] | index($x) == null))
         | select(deps | index($n) != null) | .number] | sort | .[]' <<<"$DRIVER_OPEN")"
    for dependent in $waiting; do
        current="$(issue_rest "$dependent")"
        [ -n "$current" ] || continue
        new="$(driver_jq -r --argjson n "$number" --arg parts "$(jq -r '[.[]] | map("#\(.)") | join(", ")' <<<"$parts")" \
            'deps_rewrite($n; $parts)' <<<"$current")" || die "Could not rewrite the dependencies of #$dependent (jq failed)."
        [ "$new" != "$(jq -r '.body // ""' <<<"$current")" ] || continue
        printf '%s\n' "$new" | gh issue edit "$dependent" -R "$REPO" --body-file - >/dev/null
        dependents+=("$dependent")
        log "#$dependent now waits for the parts of #$number."
    done

    # 5. The pull request of #N: closed without a merge, its branch kept as the material of the parts.
    text_file="$(mktemp)"
    printf '🤖 PR закрыт без мержа: задача #%s разделена драйвером автопилота MVP #%s на части %s. Ветка `%s` остаётся — материал частей.\n' \
        "$number" "$mvp" "$(jq -r '[.[]] | map("#\(.)") | join(", ")' <<<"$parts")" "$branch" >"$text_file"
    prs="$(gh pr list -R "$REPO" --head "$branch" --state open --json number --jq '.[].number')"
    for pr in $prs; do
        driver_pr_comment_once "$pr" "$text_file"
        gh pr close "$pr" -R "$REPO" >/dev/null
        closed_prs+=("$pr")
        log "PR #$pr of #$number closed without a merge; $branch kept."
    done

    # 6. #N closed, last, with the links to its parts.
    printf '🤖 Задача разделена драйвером автопилота MVP #%s на части: %s. Задачи, которые от неё зависели, теперь ждут части. Сделанное здесь — материал частей, не основа: ветка `%s`%s.\n' \
        "$mvp" "$links" "$branch" "$(jq -r 'if .salvage then " и сохранённая работа worktree — `issue-\(.issue)/\(.salvage)` в каталоге кэша очереди" else "" end' <<<"$saved")" >"$text_file"
    comment_once "$number" "$text_file" >/dev/null
    task_state="$(jq -r .state <<<"$(issue_rest "$number")")"
    if [ "$task_state" = open ]; then
        gh issue close "$number" -R "$REPO" --reason "not planned" >/dev/null
        log "#$number closed: split into $(jq -r '[.[]] | map("#\(.)") | join(", ")' <<<"$parts")."
    fi

    jq -c -n --argjson issue "$number" --argjson mvp "$mvp" --argjson parts "$parts" --argjson decision "$decision" \
        --argjson dependents "$(printf '%s\n' "${dependents[@]}" | jq -sc 'map(select(. != null))')" \
        --argjson prs "$(printf '%s\n' "${closed_prs[@]}" | jq -sc 'map(select(. != null))')" \
        '{issue: $issue, mvp: $mvp, parts: $parts, decision: {posted: $decision.posted, present: $decision.present},
          dependents: $dependents, prs: $prs, closed: true}'
}

cmd_autopilot_summary() {
    local usage="usage: agent-queue autopilot summary <mvp-issue>"
    local mvp="${1:-}" json comments now due labels questions='[]' blocked number question text tmp
    [ "$#" -eq 1 ] || die "$usage"
    require_issue_number "$mvp"
    json="$(issue_rest "$mvp")"
    [ -n "$json" ] || die "#$mvp is not an issue of $REPO."
    driver_require_mvp "$mvp" "$json"
    comments="$(driver_comments "$mvp")"
    now="$(date -u +%s)" || die "Could not read the clock."
    due="$(printf '%s\n' "$json" "$comments" | driver_jq -c -s --arg owner "$OWNER" --argjson now "$now" \
        --argjson s "$DRIVER_SUMMARY_SECONDS" --arg prefix "$DRIVER_SUMMARY_PREFIX" \
        '(.[1] | last_summary($owner; $prefix)) as $last | (($last // .[0].created_at) | fromdateiso8601 + $s) as $next
         | {last: $last, next: ($next | todate), due: ($now >= $next)}')"
    if [ "$(jq -r .due <<<"$due")" != true ]; then
        log "The summary of MVP #$mvp is not due before $(jq -r .next <<<"$due"): not posted."
        jq -c --argjson mvp "$mvp" '{mvp: $mvp, posted: false, last, next}' <<<"$due"
        return 0
    fi
    mvp_status "$mvp" full
    driver_open_load
    labels="$(limit_labels)"
    blocked="$(plan_jq -r --argjson n "$mvp" --arg owner "$OWNER" --arg b "$LABEL_BLOCKED" \
        '.[] | select(task_of($n; $owner) and ([.labels[]?.name] | index($b)) != null) | .number' <<<"$DRIVER_OPEN")"
    for number in $blocked; do
        # The question as its coordinator wrote it: the latest comment of the owner that is not a later note about the label.
        question="$(gh api "repos/$REPO/issues/$number/comments?per_page=100" --paginate \
            --jq ".[] | select(.user.login == \"$OWNER\") | {body: (.body // \"\")}" \
            | jq -r -s '[.[] | .body | select(startswith("🤖 Стоит метка") or startswith("🤖 Задачу ведёт") or startswith("🤖 Всё ещё в работе") | not)] | last // ""')" \
            || die "Could not read the comments of #$number (gh api failed)."
        questions="$(jq -c --argjson n "$number" --arg q "$question" '. + [{issue: $n, question: $q}]' <<<"$questions")"
    done
    text="$(printf '%s\n' "$json" "$comments" "$DRIVER_OPEN" "$MVP_STATUS" "$LIMITS_RECENT" "$LIMITS_ACTIVE" "$LIMITS_MERGES" "$questions" \
        | driver_jq -r -s --argjson n "$mvp" --arg owner "$OWNER" --argjson labels "$labels" --argjson now "$now" \
            --argjson max "$BODY_MAX" --arg prefix "$DRIVER_SUMMARY_PREFIX" 'summary_text($n; $owner; $labels; $now; $max; $prefix)')"
    tmp="$(mktemp)"
    # Once: a RETURN trap stays set, and would run again when cmd_autopilot returns.
    trap 'rm -f "$tmp"; trap - RETURN' RETURN
    printf '%s\n' "$text" >"$tmp"
    gh issue comment "$mvp" -R "$REPO" --body-file "$tmp" >/dev/null
    log "Posted the summary of MVP #$mvp."
    jq -c -n --argjson mvp "$mvp" --argjson now "$now" --argjson s "$DRIVER_SUMMARY_SECONDS" \
        '{mvp: $mvp, posted: true, last: ($now | todate), next: ($now + $s | todate)}'
}

cmd_autopilot_block() {
    local usage="usage: agent-queue autopilot block <issue> <reason-file|->"
    local number="${1:-}" source="${2:-}" reason json kind tmp comment present label
    local -a remove=()
    [ "$#" -eq 2 ] || die "$usage"
    require_issue_number "$number"
    ap_text reason "$source"
    json="$(issue_rest "$number")"
    [ -n "$json" ] || die "#$number is not an issue of $REPO."
    kind="$(plan_jq -r --arg owner "$OWNER" --arg mvp "$LABEL_MVP" 'if has("pull_request") or .user.login != $owner then "none"
        elif ([.labels[]?.name] | index($mvp)) != null then "mvp" elif mvp_ref != null then "task" else "none" end' <<<"$json")"
    if [ "$kind" = none ]; then
        log "REFUSED: #$number is neither an MVP issue nor a task of an MVP of $OWNER: the driver blocks nothing else. Nothing was changed."
        answer 4
    fi
    tmp="$(mktemp)"
    # Once: a RETURN trap stays set, and would run again when cmd_autopilot returns.
    trap 'rm -f "$tmp"; trap - RETURN' RETURN
    printf '%s\n' "$reason" >"$tmp"
    comment="$(comment_once "$number" "$tmp")"
    present="$(jq -r --arg split "$LABEL_SPLIT" --arg active "$LABEL_ACTIVE" '.labels[]?.name | select(. == $split or . == $active)' <<<"$json")"
    for label in $present; do
        remove+=(--remove-label "$label")
    done
    present="$(label_present "$LABEL_BLOCKED")"
    [ -n "$present" ] || cmd_setup_labels
    gh issue edit "$number" -R "$REPO" --add-label "$LABEL_BLOCKED" "${remove[@]}" >/dev/null
    log "#$number blocked for the owner: answer there and remove $LABEL_BLOCKED."
    jq -c -n --argjson issue "$number" --arg comment "$comment" '{issue: $issue, comment: $comment}'
}

# shell_word <text>: the text as one word of the shell, in single quotes.
shell_word() {
    local s="${1//\'/\'\\\'\'}"
    printf "'%s'" "$s"
}

cmd_autopilot_automation() {
    local template="$DRIVER_KIT/templates/orca-autopilot.txt"
    [ "$#" -eq 0 ] || die "usage: agent-queue autopilot automation"
    [ -f "$template" ] && [ -r "$template" ] || die "$template is missing or unreadable: the kit copy is incomplete."
    jq -Rjs --arg name "$(shell_word "$AQ_PROJECT: автопилот")" --arg trigger "$(shell_word "$DRIVER_TRIGGER")" \
        --arg main "$(shell_word "$AQ_MAIN")" \
        'gsub("\\{\\{name\\}\\}"; $name) | gsub("\\{\\{trigger\\}\\}"; $trigger) | gsub("\\{\\{main\\}\\}"; $main)' "$template"
}
