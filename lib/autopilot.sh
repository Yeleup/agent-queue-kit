# shellcheck shell=bash
# shellcheck disable=SC2154,SC2153 # REPO, BASE, CACHE_DIR, OWNER, the labels and the jq definitions are set by lib/queue.sh
# The driver of the autopilot of an MVP (docs/autopilot.md, «Драйвер»; one run of it: skill/agent-queue/references/
# autopilot-driver.md). The Orca automation «<project>: автопилот» (templates/orca-autopilot.txt; `agent-queue init`
# creates it, `autopilot automation` prints the same command) starts a driver in the main checkout every 30 minutes when
# `autopilot has-work` finds work for it. The driver holds the lease of the MVP issue, finishes the step a crashed
# driver left unfinished, splits the tasks handed over to splitting (agent:split), posts the daily summary and starts
# the acceptance step; it writes and merges no code. lib/queue.sh sources this file and dispatches `agent-queue autopilot
# <subcommand>` here; the helpers (issue_rest, comment_once, owner_issues, plan_jq, mvp_status, decision_text, …) are its.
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
#                                     posted) when start finds #E not under the autopilot or blocked, or end finds no
#                                     started step
#   autopilot parts <issue> <answer-file|->
#                                     check Fable's parts plan for the split of #N and save it once in the cache dir
#                                     (keys split-<N>-<k>, part_of <N>, a line on the material): JSON {issue, mvp, file,
#                                     saved, keys}; a plan saved already is kept, the answer is not read; exit 4 when #N
#                                     cannot be split now — it is closed, has no agent:split or has agent:blocked, is a
#                                     part, or its MVP issue is not under the autopilot or is blocked —, 5 when the
#                                     answer is refused (reasons on stderr); nothing saved then
#   autopilot divide <issue>          split #N by its saved parts plan, each step once and in this order: the parts
#                                     (enqueue-plan --mvp --driver with part_of), the decision «🤖 Решение по #N:
#                                     деление», the lines «Зависит от» of the tasks that depended on #N, its open pull
#                                     request closed unmerged, #N closed with links to the parts; #N and #E are read
#                                     again right before each of its writes (each part, the checklist, each comment, each
#                                     edit, each close). JSON {issue, mvp, parts, decision, dependents, prs, closed,
#                                     already_closed}; #N closed by an earlier divide: its parts, nothing changed. Exit 4
#                                     when #N cannot be split now (as for parts; closed by anyone but the driver too) —
#                                     found before a later write: what was written stays, nothing more is changed, and a
#                                     later divide does only the rest —; 3 when no
#                                     parts plan is saved for a task that can be split now; 5 when the MVP issue refuses
#                                     the parts (its limit total, its checklist; reasons on stderr): nothing changed by
#                                     that run
#   autopilot summary <mvp-issue>     post the daily summary «🤖 Сводка автопилота MVP #E …» when it is due — 24 hours
#                                     after the last one, or after #E was created: JSON {mvp, posted, last, next}; exit 4
#                                     when #E is not under the autopilot or is blocked (read again right before posting)
#   autopilot block <issue> <reason-file|->
#                                     hand an MVP issue or a task of an MVP over to the owner: the reason as a comment
#                                     (once), the label agent:blocked, agent:split and agent:in-progress removed; JSON
#                                     {issue, comment}; exit 4 for an issue that is neither
#   autopilot automation [--check]    print the command that creates the driver's automation «<project>: автопилот» —
#                                     the one `agent-queue init` runs (both fill the template in lib/automation.sh).
#                                     --check: that automation in Orca (`orca automations list` through the shim
#                                     ~/.config/orca/linux-orca-cli-shim/orca, as init and doctor read it): JSON {name,
#                                     state, id, problems} — state enabled (exit 0; problems: its settings that differ
#                                     from the template, in doctor's words, "" when none), disabled or missing (id
#                                     null; exit 4); exit 1 when Orca cannot be read. GitHub is not read
#   autopilot worktree <mvp-issue> [--remove]
#                                     the driver's worktree of the acceptance of #E, <cache_dir>/autopilot/
#                                     acceptance-<E>: one an earlier run left removed, a new one detached at a
#                                     freshly fetched origin/<base>, autopilot.app.setup of the config run in it;
#                                     JSON {mvp, path, sha}. --remove: removed (git worktree remove), JSON {mvp,
#                                     path, removed}. GitHub is not read
#   autopilot stand check <app-file> [--wait <seconds>]
#                                     check a stand of the acceptance before it goes into the config (the start skill,
#                                     step 7): <app-file> as autopilot.app holds it; a worktree of the check at a
#                                     freshly fetched origin/<base>, setup, nothing at the address yet, up, the
#                                     address answers, down, the address silent, the worktree removed, as the driver
#                                     runs it (lib/stand.sh) —
#                                     JSON {passed: true, url, sha, answered_after} (exit 0; kept for save), or
#                                     {passed: false, step, reason} (exit 4). lib/autopilot-stand.sh; GitHub is not
#                                     read
#   autopilot stand save <app-file>   the stand the last check passed written as autopilot.app of .agent-queue/
#                                     config.json in the main checkout — under the merge lock, committed alone and
#                                     pushed to <base>: JSON {saved, commit, url}; exit 4 refused (nothing written),
#                                     2 the merge lock held. lib/autopilot-stand.sh
#   autopilot acceptance <mvp-issue> [fixes|ready|stop <text-file|->]
#                                     the acceptance of #E (docs/autopilot.md, «Приёмка»). Without a subcommand:
#                                     where it stands, JSON {mvp, title, autopilot, reason, blocked, step, tasks,
#                                     all_closed, open, started, ended, running, rounds, failed, round, outcome,
#                                     exhausted, ready, saved, app, request}; changes nothing. fixes: the Codex
#                                     acceptance did not pass — the driver's tasks for what failed ({"summary",
#                                     "tasks": 1–10 tasks of a plan file without key}) checked and saved once (keys
#                                     accept-<n>-<k>), enqueued (enqueue-plan --mvp --driver), the round comment
#                                     «🤖 Приёмка MVP не прошла: раунд <r> из 2 …» posted once; JSON {mvp, step,
#                                     round, tasks, comment}. ready: it passed — «🤖 MVP готов к вашей приёмке …»
#                                     with the text and the stand of autopilot.app (<main> as "$M", set by the
#                                     block) posted once, then agent:blocked; JSON {mvp, step, comment, blocked}.
#                                     stop: it did not pass in 2 rounds — «🤖 Приёмка MVP не прошла за 2 раунда …»
#                                     with the remainder posted once, then agent:blocked; JSON {mvp, step, comment,
#                                     blocked}. ready or stop whose comment is there already (a driver that crashed
#                                     before the label) reads no text, posts nothing and sets agent:blocked — while
#                                     no task was added since. Each needs a step «приёмка <n>» started and not ended
#                                     and #E under the autopilot without agent:blocked, read again right before each
#                                     write: exit 4 otherwise (and when the step has another outcome already, fixes
#                                     after the 2 rounds, stop before them, ready with a task of #E open or added
#                                     since, ready or stop to finish with a task added since) — nothing more
#                                     changed; exit 5 when fixes refuses the answer (nothing saved) or #E refuses
#                                     the tasks (its limit total, its checklist; nothing created)
#   autopilot accept <mvp-issue>      the owner accepts the MVP: needs «🤖 MVP готов к вашей приёмке» of the step
#                                     of the current number of tasks and no open task of #E; under the lock of
#                                     enqueue-plan, agent:autopilot and agent:blocked removed, then «🤖 MVP принят
#                                     владельцем …» posted once, then #E closed — #E, its comments and the open
#                                     issues read again right before the comment and the close; JSON {mvp, step,
#                                     accepted, already, labels_removed, comment, closed}; #E closed by an earlier
#                                     accept: already, nothing changed; exit 4 when it may not be accepted (nothing
#                                     changed), or when a task of #E was added or opened before the comment or the
#                                     close (STOPPED: what was done stays, #E stays open)
#   autopilot resume <mvp-issue>      the autopilot goes on after the owner's remarks were enqueued: agent:blocked
#                                     removed from #E; JSON {mvp, unblocked}; exit 4 when #E is not under the
#                                     autopilot, or its last acceptance outcome (ready or stop) names the current
#                                     number of tasks — no task was added since
#
# Every command changes GitHub only under the conditions it names; a failure of gh, git or jq is an error (exit 1; 2 for
# has-work), never «no work», «not due», «free» or «refused»: the output of every gh, git or jq call is taken in an
# assignment of its own and checked before it goes further, never inside an argument of printf or jq or a here-string,
# where its failure would be lost. Texts that may be long (Fable's answer, a plan, a comment) reach jq through stdin or a
# file, never an argument (one takes at most 128 KiB). Formats of the marks, the summary and the comments:
# docs/autopilot.md, «Драйвер».

# How long a lease of the driver holds without being renewed: a Fable run with effort max lasts well below it. The
# driver renews it at every step and before and after every long call.
DRIVER_LEASE_MINUTES="${AGENT_QUEUE_AUTOPILOT_LEASE_MINUTES:-90}"
# The Codex acceptance of an MVP: at most so many rounds — a check whose failures became tasks — between two outcomes
# for the owner (ready or stop); at most so many tasks per round.
ACCEPT_ROUNDS=2
ACCEPT_TASKS_MAX=10
# The first words of the comments of the acceptance (docs/autopilot.md, «Тексты комментариев драйвера»).
ACCEPT_READY_PREFIX='🤖 MVP готов к вашей приёмке'
ACCEPT_DONE_PREFIX='🤖 MVP принят владельцем'
# The summary is due this long after the previous one (or after the MVP issue was created).
DRIVER_SUMMARY_SECONDS=86400
DRIVER_SUMMARY_PREFIX='🤖 Сводка автопилота'
# Fable splits a task into so many parts.
DRIVER_PARTS_MIN=2
DRIVER_PARTS_MAX=3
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
#   acceptance_marks the outcomes of the acceptance among the comments of an MVP issue: {kind: ready|round|stopped, n,
#                    round, at, i}
#   acceptance_state the answer of `autopilot acceptance` (but saved and app)
#   fixes_errors     what is wrong with the driver's answer for the tasks of a failed acceptance; fixes_plan — the
#                    answer as an enqueue-plan file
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
def acceptance_marks($owner):
    [.[] | select(.user == $owner) | . as $c | ((.body // "") | split("\n")[0] | sub("\r$"; ""))
        | ((capture("^🤖 MVP готов к вашей приёмке \\(шаг «приёмка (?<n>[0-9]+)»\\)") | {kind: "ready", n: (.n | tonumber), round: null}),
           (capture("^🤖 Приёмка MVP не прошла: раунд (?<r>[0-9]+) из [0-9]+ \\(шаг «приёмка (?<n>[0-9]+)»\\)")
            | {kind: "round", n: (.n | tonumber), round: (.r | tonumber)}),
           (capture("^🤖 Приёмка MVP не прошла за [0-9]+ раунд[а-я]* \\(шаг «приёмка (?<n>[0-9]+)»\\)") | {kind: "stopped", n: (.n | tonumber), round: null}))
        | . + {at: $c.created_at, i: $c.i}];
def mvp_reason($n; $owner; $labels):
    [.labels[]?.name] as $ml
    | if has("pull_request") then "#\($n) is a pull request, not an MVP issue"
      elif .user.login != $owner then "#\($n) was not opened by \($owner): not an MVP issue of the queue"
      elif ($ml | index($labels.mvp)) == null then "#\($n) has no label \($labels.mvp): not an MVP issue"
      elif .state != "open" then "the MVP issue #\($n) is closed"
      elif ($ml | index($labels.autopilot)) == null then "the MVP issue #\($n) has no label \($labels.autopilot): the autopilot is off"
      else null end;
# mvp_reason, or agent:blocked on #E: the driver changes nothing while the owner decides.
def driver_mvp_problem($n; $owner; $labels):
    mvp_reason($n; $owner; $labels)
    // (if ([.labels[]?.name] | index($labels.blocked)) != null
        then "the MVP issue #\($n) has \($labels.blocked): the driver waits for the owner" else null end);
# Over driver_task: why the driver may not split the task now, null when it may. $closed_ok: a task closed by the split
# itself (its closing comment) passes — divide reports such a split as finished.
def split_problem($closed_ok):
    if (.autopilot | not) then "\(.reason): the driver does not split #\(.issue)."
    elif .mvp_blocked then "the MVP issue #\(.mvp) has agent:blocked: the driver waits for the owner and splits nothing."
    elif .part_of != null then "#\(.issue) is a part of the split task #\(.part_of): a part is never split again — block it (agent-queue autopilot block), the owner decides."
    elif (.split | not) then "#\(.issue) has no label agent:split: it is not handed over to splitting."
    elif .open and .blocked then "#\(.issue) has agent:blocked: the owner decides about it, the driver does not split it."
    elif (.open | not) and ($closed_ok | not) then "#\(.issue) is closed: there is nothing to split."
    elif (.open | not) and (.closed_by_split | not) then "#\(.issue) was closed, and not by a split of the driver: there is nothing to split."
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
# Over [MVP issue #$n as `gh api` JSON, its comments, the open issues of the owner (REST_ISSUE_JQ)]: where its
# acceptance stands. The step is «приёмка <n>», <n> the tasks of #E now (its checklist items); started/ended — its
# latest mark; running — the acceptance step whose latest mark is a start (the latest such), null when none: the step
# the driver runs — the tasks of a round change <n>, never the step they belong to; failed — the round comments since
# the last outcome for the owner (ready or stopped), the rounds of this cycle; outcome — what was posted for the
# running step (the step of <n> when none runs) already; round — its round, or the round a failure now would be;
# exhausted — no outcome yet and the rounds of this cycle used up: a failure now is a stop; ready — «🤖 MVP готов к
# вашей приёмке» of the step of <n> is there; request — the criteria for review-app.
def acceptance_state($n; $owner; $labels; $rounds):
    .[0] as $m | (.[1] | numbered) as $comments | .[2] as $open
    | [$open[] | select(task_of($n; $owner))] as $tasks
    | (($m.body // "") | checklist_parse) as $c
    | (if $c == null then null else $c.items | map(.key) | unique | length end) as $count
    | (if $c == null then null else [$c.items[] | select(.number == null)] | length end) as $not_queued
    | ($c != null and $count > 0 and $not_queued == 0 and $tasks == []) as $all_closed
    | (if $count == null then null else "приёмка \($count)" end) as $step
    | ($comments | step_marks($owner)) as $marks
    | ([$marks[] | select(.step == $step)] | max_by(.i) | .kind // null) as $mark
    | ([$marks | unfinished_steps[] | select(.kind == "acceptance")] | last | .step // null) as $running
    | (if $running == null then $count else ($running | capture("(?<k>[0-9]+)$") | .k | tonumber) end) as $k
    | ($comments | acceptance_marks($owner)) as $am
    | ([$am[] | select(.kind == "ready" or .kind == "stopped") | .i] | max // -1) as $since
    | [$am[] | select(.kind == "round" and .i > $since)] as $failed
    | ([$am[] | select($k != null and .n == $k)] | last) as $this
    | ($m | mvp_reason($n; $owner; $labels)) as $reason
    | def text_of($name; $none): (($m.body | section($name)) // []) | join("\n") | sub("^\\s+"; "") | sub("\\s+$"; "")
        | if . == "" then $none else . end;
    {mvp: $n, title: $m.title, autopilot: ($reason == null), reason: $reason,
     blocked: (([$m.labels[]?.name] | index($labels.blocked)) != null),
     step: $step, tasks: $count, all_closed: $all_closed, open: ([$tasks[].number] | sort),
     started: ($mark == "start"), ended: ($mark == "end"), running: $running, rounds: $rounds,
     failed: [$failed[] | {round, step: "приёмка \(.n)", at}],
     outcome: (if $this == null then null elif $this.kind == "round" then "fixes" else $this.kind end),
     round: (if $this != null and $this.kind == "round" then $this.round else ($failed | length) + 1 end),
     exhausted: ($this == null and ($failed | length) >= $rounds),
     ready: any($am[]; .kind == "ready" and $count != null and .n == $count),
     request: ("# \($m.title) — задача «MVP» #\($n)\n\n## Критерии приёмки MVP\n\n"
        + text_of("Критерии приёмки MVP"; "(в задаче «MVP» нет раздела «Критерии приёмки MVP»)")
        + "\n\n## Только владелец\n\n" + text_of("Только владелец"; "Ничего.") + "\n")};
# Over the answer of the driver for the tasks of the failed acceptance «приёмка $n»: its problems, one string each.
def fixes_errors($n; $max):
    if type != "object" then ["the answer is not a JSON object {\"summary\": …, \"tasks\": […]}"]
    else
        [(keys_unsorted - ["summary", "tasks"])[] | "unknown field \(tojson) of the answer (only summary and tasks)"]
        + (if .summary | text_ok then [] else ["summary: what did not pass, as a non-empty text expected"] end)
        + (if (.summary | type) == "string" and (.summary | length) > 20000 then ["summary: at most 20000 characters"] else [] end)
        + [.summary | strings | marker_problem | "summary \(.)"]
        + (if (.tasks | type) == "array" and (.tasks | length) >= 1 and (.tasks | length) <= $max then []
           else ["tasks: 1 to \($max) tasks expected"] end)
        + [(.tasks | if type == "array" then . else [] end) as $t | $t | to_entries[] | .key as $i | .value
            | if type != "object" then "tasks[\($i)]: an object expected"
              else ((keys_unsorted - ["title", "what", "acceptance", "packages", "depends_on", "stage"])[]
                      | "tasks[\($i)]: unknown field \(tojson) (the command names the tasks itself: accept-\($n)-\($i + 1))"),
                   (if ((.depends_on // []) | type) != "array" then "tasks[\($i)]: depends_on: an array expected"
                    else (.depends_on // [])[]
                        | select(type != "number" or . != floor or . < 1 or . > ($t | length) or . == $i + 1)
                        | "tasks[\($i)]: depends_on: \(tojson) is not the number of another task of the answer (1 to \($t | length)): every other task of the MVP is closed"
                    end)
              end]
    end;
def fixes_plan($n; $stage):
    {tasks: [.tasks | to_entries[] | .key as $i | .value
        | {key: "accept-\($n)-\($i + 1)", title, what, acceptance}
          + (if has("packages") then {packages} else {} end)
          + (if has("depends_on") then {depends_on: (.depends_on | map("accept-\($n)-\(.)"))} else {} end)
          + {stage: (.stage // $stage)}]};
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

# driver_lease_file <E>: the lease file of #E in the git common dir (its mutex lies next to it, driver_mutex_file). A
# failing git is an error, never a lease file in «/» that reads as free.
driver_lease_file() {
    local dir
    dir="$(common_dir)" || die "Could not read the git common dir (git rev-parse failed): the lease of MVP #$1 is not read."
    [ -n "$dir" ] || die "git rev-parse printed no git common dir: the lease of MVP #$1 is not read."
    printf '%s/agent-autopilot-%s.lock\n' "$dir" "$1"
}
driver_mutex_file() { printf '%s/agent-autopilot.mutex\n' "${1%/*}"; }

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
    local owner="$1" mvp="$2" lock mutex holder mtime now
    lock="$(driver_lease_file "$mvp")"
    mutex="$(driver_mutex_file "$lock")"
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
    ) 7>"$mutex"
}

# driver_lease <owner> <E>: takes or renews the lease; exit 2 (an answer) while another driver holds it.
driver_lease() {
    local holder status=0 lock
    lock="$(driver_lease_file "$2")"
    holder="$(driver_lease_try "$1" "$2")" || status=$?
    case "$status" in
        0) ;;
        2)
            log "The lease of MVP #$2 is held by '$holder', renewed within $DRIVER_LEASE_MINUTES min: another driver runs — this one stops here."
            answer 2
            ;;
        3) die "Cannot read $lock: an unreadable lease is never taken for a free one." ;;
        *) die "Could not take the lease $lock (its mutex or the git common dir failed)." ;;
    esac
}

cmd_autopilot_lease() {
    local usage="usage: agent-queue autopilot lease acquire|release <owner> <mvp-issue>"
    local action="${1:-}" owner="${2:-}" mvp="${3:-}" lock mutex holder
    [ "$#" -eq 3 ] || die "$usage"
    driver_owner_ok "$owner"
    require_issue_number "$mvp"
    lock="$(driver_lease_file "$mvp")"
    mutex="$(driver_mutex_file "$lock")"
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
            ) 7>"$mutex"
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
    local listing numbers number json blocked lease fresh holder state work found=no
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
            holder="$(jq -r .owner <<<"$lease")"
            log "MVP #$number: a driver holds its lease ($holder) — no second one."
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

# driver_reason <E> <issue JSON>: why the driver may not act on #E — not an MVP issue under the autopilot, or blocked —,
# nothing when it may.
driver_reason() {
    local labels
    labels="$(limit_labels)"
    driver_jq -r --argjson n "$1" --arg owner "$OWNER" --argjson labels "$labels" 'driver_mvp_problem($n; $owner; $labels) // empty' <<<"$2"
}

# driver_require_mvp <E> <issue JSON>: refuses (exit 4, the reason on stderr) when #E is not under the autopilot or is
# blocked. In the shell of the command: the code is the answer.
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

# The first words of the comment with which divide closes a split task (docs/autopilot.md, «Тексты комментариев
# драйвера»): a closed task with it was closed by its split.
DRIVER_CLOSED_PREFIX='🤖 Задача разделена драйвером автопилота MVP #'

# driver_task <issue>: the issue as the driver sees it now — ap_state (no comments read) with {title, open, split (has
# agent:split), blocked (has agent:blocked), mvp_blocked (its MVP issue has agent:blocked), closed_by_split (closed,
# with the closing comment of divide; its comments are read only when it is closed), deps (the numbers of its
# dependency lines)}.
driver_task() {
    local number="$1" task mvp_ref mvp_json=null info open closed=false
    task="$(issue_rest "$number")"
    [ -n "$task" ] || die "#$number is not an issue of $REPO."
    mvp_ref="$(jq -r "$MVP_LINES_JQ"' mvp_ref // ""' <<<"$task")"
    if [ -n "$mvp_ref" ]; then
        mvp_json="$(issue_rest "$mvp_ref")"
        [ -n "$mvp_json" ] || mvp_json=null
    fi
    info="$(printf '%s\n' "$task" "$mvp_json" '[]' false \
        | driver_jq -c -s --arg owner "$OWNER" --arg mvp_label "$LABEL_MVP" --arg autopilot_label "$LABEL_AUTOPILOT" \
            '.[0] as $t | .[1] as $m | ap_state($owner; $mvp_label; $autopilot_label)
             + {title: $t.title, open: ($t.state == "open"), split: (([$t.labels[]?.name] | index($split)) != null),
                blocked: (([$t.labels[]?.name] | index($blocked)) != null),
                mvp_blocked: (($m // {}) | ([.labels[]?.name] | index($blocked)) != null), deps: ($t | deps)}')"
    open="$(jq -r .open <<<"$info")"
    if [ "$open" = false ] && [ -n "$mvp_ref" ]; then
        closed="$(gh api "repos/$REPO/issues/$number/comments?per_page=100" --paginate --jq '.[] | {user: .user.login, body}' \
            | jq -s --arg owner "$OWNER" --arg prefix "$DRIVER_CLOSED_PREFIX$mvp_ref на части:" \
                'any(.[]; .user == $owner and ((.body // "") | startswith($prefix)))')" \
            || die "Could not read the comments of #$number (gh api failed)."
    fi
    jq -c --argjson closed "$closed" '. + {closed_by_split: $closed}' <<<"$info"
}

# driver_task_require <driver_task JSON> <open|closed-ok> [<before what>]: refuses (exit 4) unless the driver may split
# the issue now (split_problem): handed over to splitting (agent:split, no agent:blocked) under the autopilot of an MVP
# issue that is not blocked, open (closed-ok: or closed by its split), no part of a split one. With <before what> —
# divide between its steps — the steps done stay. In the shell of the command.
driver_task_require() {
    local problem closed_ok=false
    [ "$2" != closed-ok ] || closed_ok=true
    problem="$(driver_jq -r --argjson closed_ok "$closed_ok" 'split_problem($closed_ok) // empty' <<<"$1")"
    [ -n "$problem" ] || return 0
    if [ -n "${3:-}" ]; then
        log "STOPPED before $3: $problem The steps done so far stay; nothing more is changed. Run autopilot divide again once the task can be split: it does only what is missing."
    else
        log "REFUSED: $problem Nothing was changed."
    fi
    answer 4
}

# divide_allowed <N> <before what>: divide reads #N and its MVP issue again right before each of its changes; the owner
# may have switched the autopilot off, blocked one of them or taken #N back meanwhile — then the run stops (exit 4).
divide_allowed() {
    local info
    info="$(driver_task "$1")"
    driver_task_require "$info" open "$2"
}

# divide_comment <N> <issue> <text> <before what> [decision]: divide_allowed, then the text as a comment of <issue>, once
# (comment_once, with «decision» for the decision of the split); COMMENTED := posted|present. Every comment of divide
# gets its own check. In the shell of the command.
COMMENTED=""
divide_comment() {
    local tmp
    divide_allowed "$1" "$4"
    tmp="$(mktemp)"
    printf '%s\n' "$3" >"$tmp"
    COMMENTED="$(comment_once "$2" "$tmp" "${5:-}")"
    rm -f "$tmp"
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
    local number="${1:-}" source="${2:-}" info mvp file answer raw parsed error others deps allowed known docs salvage
    local material plan problems task title wrapper dir tmp
    [ "$#" -eq 2 ] || die "$usage"
    require_issue_number "$number"
    info="$(driver_task "$number")"
    driver_task_require "$info" open
    mvp="$(jq -r .mvp <<<"$info")"
    file="$(driver_parts_file "$number")"
    if [ -f "$file" ]; then
        log "The parts plan of #$number is saved already ($file): it is kept, the new answer is not used."
        jq -c --arg file "$file" '{issue, mvp, file: $file, saved: false, keys: [.plan.tasks[].key]}' "$file"
        return 0
    fi
    ap_text answer "$source"
    # Parsed inside a try: invalid JSON is a refused answer, a failing jq an error. Through stdin: the answer may be
    # longer than one argument takes (128 KiB).
    raw="$(printf '%s' "$answer" | jq -c -R -s 'try {plan: fromjson} catch {error: (tostring | .[:300])}')"
    parsed="$(jq -r 'has("error")' <<<"$raw")"
    if [ "$parsed" != false ]; then
        error="$(jq -r .error <<<"$raw")"
        parts_refuse "the answer is not valid JSON: $error"
    fi
    answer="$(jq -c .plan <<<"$raw")"
    others="$(driver_tasks_of "$mvp")"
    # A part depends only on closed tasks of the MVP, on those #N depends on and on the other parts.
    deps="$(jq -c .deps <<<"$info")"
    allowed="$(jq -c --argjson deps "$deps" --argjson n "$number" \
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
    known="$(jq -c 'map(.key)' <<<"$others")"
    docs="$(mvp_docs_url)"
    problems="$(plan_jq -r --argjson with_mvp true --argjson mvp "$mvp" --argjson known "$known" \
        --argjson max "$BODY_MAX" --argjson in_progress "$MVP_IN_PROGRESS" --argjson per_day "$MVP_PER_DAY" --arg docs "$docs" \
        'plan_problems($with_mvp; $mvp; $known; $max; $in_progress; $per_day; $docs)' <<<"$plan")"
    [ -z "$problems" ] || parts_refuse "$problems"
    # #N read again for part_of as enqueue-plan checks it; a failed read is an error, never a refused answer.
    task="$(issue_rest "$number")"
    [ -n "$task" ] || die "#$number is not an issue of $REPO (any more): nothing was saved."
    problems="$(printf '%s\n' "$task" "$plan" "$others" | plan_jq -r -s --argjson n "$number" --argjson mvp "$mvp" \
        --arg owner "$OWNER" '.[0] as $t | .[1] as $plan | .[2] as $others | part_problem($t; $plan; $others; $n; $mvp; $owner)')"
    [ -z "$problems" ] || parts_refuse "$problems"
    title="$(jq -r .title <<<"$info")"
    wrapper="$(printf '%s\n' "$answer" "$plan" | jq -c -s --argjson issue "$number" --argjson mvp "$mvp" --arg title "$title" \
        --arg salvage "$salvage" \
        '{issue: $issue, mvp: $mvp, title: $title, reasoning: .[0].reasoning, salvage: ($salvage | select(. != "") // null), plan: .[1]}')"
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
    local number="${1:-}" info mvp closed others parts file saved saved_mvp plan branch mvp_json problem plan_file out
    local status=0 part_list links body text in_log decision waiting dependent current old new dependents=() text_file
    local prs pr closed_prs=() material task_open dependents_json prs_json
    [ "$#" -eq 1 ] || die "$usage"
    require_issue_number "$number"
    # First whether #N can be split now: a split the owner took back (agent:blocked, agent:split removed, #N closed) or
    # an MVP issue switched off or blocked is exit 4 — never «no plan», after which the driver would ask Fable again.
    info="$(driver_task "$number")"
    driver_task_require "$info" closed-ok
    mvp="$(jq -r .mvp <<<"$info")"
    closed="$(jq -r .closed_by_split <<<"$info")"
    if [ "$closed" = true ]; then
        # Closed by an earlier divide, which closes #N last: every step is done. Its parts come from the listing.
        others="$(driver_tasks_of "$mvp")"
        parts="$(jq -c --argjson n "$number" 'map(select(.part_of == $n) | {key, value: .number}) | from_entries' <<<"$others")"
        log "#$number was split and closed by an earlier run: nothing is changed."
        jq -c -n --argjson issue "$number" --argjson mvp "$mvp" --argjson parts "$parts" \
            '{issue: $issue, mvp: $mvp, parts: $parts, decision: {posted: [], present: []}, dependents: [], prs: [], closed: true,
              already_closed: true}'
        return 0
    fi
    file="$(driver_parts_file "$number")"
    if [ ! -f "$file" ]; then
        log "No parts plan of #$number is saved ($file): ask Fable, then agent-queue autopilot parts $number <answer>."
        answer 3
    fi
    saved="$(jq -c --argjson n "$number" 'if .issue == $n and (.mvp | type) == "number" and (.plan.tasks | type) == "array"
        and (.plan.part_of == $n) then . else error("not a parts plan of #\($n)") end' "$file")" \
        || die "$file is not a parts plan of #$number: remove it, and the next split asks Fable again."
    saved_mvp="$(jq -r .mvp <<<"$saved")"
    [ "$saved_mvp" = "$mvp" ] \
        || die "$file names MVP #$saved_mvp, #$number is a task of MVP #$mvp: remove the file, and the next split asks Fable again."
    plan="$(jq -c .plan <<<"$saved")"
    branch="$(branch_for "$number")"

    # 1. The limit total of #E, before anything is created (enqueue-plan refuses it with the same code as a broken plan).
    mvp_json="$(issue_rest "$mvp")"
    [ -n "$mvp_json" ] || die "#$mvp is not an issue of $REPO."
    others="$(driver_tasks_of "$mvp")"
    problem="$(printf '%s\n' "$mvp_json" "$plan" "$others" \
        | plan_jq -r -s --argjson n "$mvp" --arg label "$LABEL_AUTOPILOT" '.[1] as $plan | .[2] as $others | .[0] | total_problem($plan; $others; $n; $label)')"
    if [ -n "$problem" ]; then
        log "REFUSED: $problem"
        log "Nothing was created: #$number stays handed over to splitting until the owner raises total and removes $LABEL_BLOCKED from #$mvp."
        answer 5
    fi

    # 2. The parts, by enqueue-plan in a process of its own (its refusal is an exit code, not the end of this command).
    # --driver: under its lock, right before it creates anything, it reads #E and #N again — the owner may switch the
    # autopilot off while it waits for the lock.
    plan_file="$(mktemp)"
    printf '%s\n' "$plan" >"$plan_file"
    out="$("$BASH" "$0" enqueue-plan --mvp "$mvp" --driver "$plan_file")" || status=$?
    rm -f "$plan_file"
    case "$status" in
        0) ;;
        4)
            log "REFUSED: MVP #$mvp refuses the parts of #$number (the lines above): nothing was created; the owner fixes #$mvp."
            answer 5
            ;;
        5)
            log "STOPPED at the parts: #$number or MVP #$mvp may no longer be split by the driver (the lines above). The parts created so far stay; nothing more is changed. Run autopilot divide again once the task can be split: it creates only what is missing."
            answer 4
            ;;
        *) die "enqueue-plan --mvp $mvp failed (exit $status): run autopilot divide $number again, it creates only what is missing." ;;
    esac
    parts="$(jq -c '.tasks' <<<"$out")"
    part_list="$(jq -r '[.[]] | map("#\(.)") | join(", ")' <<<"$parts")"
    [ -n "$part_list" ] || die "enqueue-plan named no part of #$number."
    links="$(jq -r --argjson parts "$parts" '[.plan.tasks[] | "#\($parts[.key]) «\(.title)»"] | join(", ")' <<<"$saved")"

    # 3. Fable's split in the decision log and in #N — the same text on every run.
    body="$(jq -r --argjson n "$number" --arg links "$links" \
        '"**Вопрос:** как разделить задачу #\($n) «\(.title)», отданную на деление (комментарий «🤖 Отдано на деление» в ней)?\n"
         + "**Решение:** разделить на \(.plan.tasks | length) части, которые вместе заново покрывают весь её объём: \($links). Задача #\($n) закрывается, зависевшие от неё задачи ждут части.\n"
         + "**Обоснование:** \(.reasoning | sub("\\s+$"; ""))"' <<<"$saved")"
    text="$(decision_text "$number" "$mvp" деление "$body")"
    divide_comment "$number" "$mvp" "$text" "the decision «🤖 Решение по #$number: деление» in the log #$mvp" decision
    in_log="$COMMENTED"
    divide_comment "$number" "$number" "$text" "the decision «🤖 Решение по #$number: деление» in #$number" decision
    decision="$(decision_json "$number" "$mvp" "$in_log" "$COMMENTED")"

    # 4. The tasks that depended on #N wait for its parts (while #N is open they wait anyway).
    driver_open_load
    waiting="$(plan_jq -r --argjson n "$number" --argjson parts "$parts" --arg owner "$OWNER" \
        '[.[] | select((.pull_request | not) and .user.login == $owner and .number != $n and (.number as $x | [$parts[]] | index($x) == null))
         | select(deps | index($n) != null) | .number] | sort | .[]' <<<"$DRIVER_OPEN")"
    for dependent in $waiting; do
        current="$(issue_rest "$dependent")"
        [ -n "$current" ] || continue
        new="$(driver_jq -r --argjson n "$number" --arg parts "$part_list" 'deps_rewrite($n; $parts)' <<<"$current")" \
            || die "Could not rewrite the dependencies of #$dependent (jq failed)."
        old="$(jq -r '.body // ""' <<<"$current")"
        [ "$new" != "$old" ] || continue
        divide_allowed "$number" "the dependencies of #$dependent"
        printf '%s\n' "$new" | gh issue edit "$dependent" -R "$REPO" --body-file - >/dev/null
        dependents+=("$dependent")
        log "#$dependent now waits for the parts of #$number."
    done

    # 5. The pull request of #N: closed without a merge, its branch kept as the material of the parts.
    prs="$(gh pr list -R "$REPO" --head "$branch" --state open --json number --jq '.[].number')"
    for pr in $prs; do
        divide_allowed "$number" "the comment on pull request #$pr"
        text_file="$(mktemp)"
        printf '🤖 PR закрыт без мержа: задача #%s разделена драйвером автопилота MVP #%s на части %s. Ветка `%s` остаётся — материал частей.\n' \
            "$number" "$mvp" "$part_list" "$branch" >"$text_file"
        driver_pr_comment_once "$pr" "$text_file"
        rm -f "$text_file"
        divide_allowed "$number" "closing pull request #$pr"
        gh pr close "$pr" -R "$REPO" >/dev/null
        closed_prs+=("$pr")
        log "PR #$pr of #$number closed without a merge; $branch kept."
    done

    # 6. #N closed, last, with the links to its parts.
    material="$(jq -r 'if .salvage then " и сохранённая работа worktree — `issue-\(.issue)/\(.salvage)` в каталоге кэша очереди" else "" end' <<<"$saved")"
    text="$(printf '%s%s на части: %s. Задачи, которые от неё зависели, теперь ждут части. Сделанное здесь — материал частей, не основа: ветка `%s`%s.' \
        "$DRIVER_CLOSED_PREFIX" "$mvp" "$links" "$branch" "$material")"
    divide_comment "$number" "$number" "$text" "the closing comment of #$number"
    # #N and #E read again right before the close; a failed read is an error (driver_task), never «closed».
    info="$(driver_task "$number")"
    driver_task_require "$info" closed-ok "closing #$number"
    task_open="$(jq -r .open <<<"$info")"
    case "$task_open" in
        true)
            gh issue close "$number" -R "$REPO" --reason "not planned" >/dev/null
            log "#$number closed: split into $part_list."
            ;;
        false) ;;
        *) die "Could not read the state of #$number (got '$task_open'): run autopilot divide $number again." ;;
    esac

    dependents_json="$(printf '%s\n' "${dependents[@]}" | jq -sc 'map(select(. != null))')"
    prs_json="$(printf '%s\n' "${closed_prs[@]}" | jq -sc 'map(select(. != null))')"
    jq -c -n --argjson issue "$number" --argjson mvp "$mvp" --argjson parts "$parts" --argjson decision "$decision" \
        --argjson dependents "$dependents_json" --argjson prs "$prs_json" \
        '{issue: $issue, mvp: $mvp, parts: $parts, decision: {posted: $decision.posted, present: $decision.present},
          dependents: $dependents, prs: $prs, closed: true, already_closed: false}'
}

cmd_autopilot_summary() {
    local usage="usage: agent-queue autopilot summary <mvp-issue>"
    local mvp="${1:-}" json comments now due due_now next labels questions=() questions_json blocked number question
    local text tmp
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
    # Plain assignments: a failing jq stops the command, never reads as «not due».
    due_now="$(jq -r .due <<<"$due")"
    if [ "$due_now" != true ]; then
        next="$(jq -r .next <<<"$due")"
        log "The summary of MVP #$mvp is not due before $next: not posted."
        jq -c --argjson mvp "$mvp" '{mvp: $mvp, posted: false, last, next}' <<<"$due"
        return 0
    fi
    mvp_status "$mvp" full
    driver_open_load
    labels="$(limit_labels)"
    blocked="$(plan_jq -r --argjson n "$mvp" --arg owner "$OWNER" --arg b "$LABEL_BLOCKED" \
        '.[] | select(task_of($n; $owner) and ([.labels[]?.name] | index($b)) != null) | .number' <<<"$DRIVER_OPEN")"
    for number in $blocked; do
        # The question as its coordinator wrote it: the latest comment of the owner that is not a later note about the
        # label. Kept in JSON from the start: a comment may be longer than one argument of jq takes.
        question="$(gh api "repos/$REPO/issues/$number/comments?per_page=100" --paginate \
            --jq ".[] | select(.user.login == \"$OWNER\") | {body: (.body // \"\")}" \
            | jq -c -s --argjson n "$number" '{issue: $n, question: ([.[] | .body
                | select(startswith("🤖 Стоит метка") or startswith("🤖 Задачу ведёт") or startswith("🤖 Всё ещё в работе") | not)] | last // "")}')" \
            || die "Could not read the comments of #$number (gh api failed)."
        questions+=("$question")
    done
    questions_json="$(printf '%s\n' "${questions[@]}" | jq -c -s .)"
    text="$(printf '%s\n' "$json" "$comments" "$DRIVER_OPEN" "$MVP_STATUS" "$LIMITS_RECENT" "$LIMITS_ACTIVE" "$LIMITS_MERGES" "$questions_json" \
        | driver_jq -r -s --argjson n "$mvp" --arg owner "$OWNER" --argjson labels "$labels" --argjson now "$now" \
            --argjson max "$BODY_MAX" --arg prefix "$DRIVER_SUMMARY_PREFIX" 'summary_text($n; $owner; $labels; $now; $max; $prefix)')"
    # #E read again right before the post: the owner may have switched the autopilot off or blocked #E meanwhile.
    json="$(issue_rest "$mvp")"
    [ -n "$json" ] || die "#$mvp is not an issue of $REPO (any more): no summary posted."
    driver_require_mvp "$mvp" "$json"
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

# The command is the one `agent-queue init` runs: both fill the template in lib/automation.sh, never a copy of it.
cmd_autopilot_automation() {
    local template="$DRIVER_KIT/templates/orca-autopilot.txt" text
    case "$#:${1:-}" in
        0:) ;;
        1:--check) ;;
        *) die "usage: agent-queue autopilot automation [--check]" ;;
    esac
    [ -f "$template" ] && [ -r "$template" ] || die "$template is missing or unreadable: the kit copy is incomplete."
    # shellcheck source=lib/config.sh
    . "$DRIVER_KIT/lib/config.sh" || die "Cannot read $DRIVER_KIT/lib/config.sh: the kit copy is incomplete."
    # shellcheck source=lib/automation.sh
    . "$DRIVER_KIT/lib/automation.sh" || die "Cannot read $DRIVER_KIT/lib/automation.sh: the kit copy is incomplete."
    if [ "$#" -eq 1 ]; then
        driver_automation_check
        return 0
    fi
    text="$(aq_automation_text "$DRIVER_KIT" driver "$AQ_MAIN" "$(aq_driver_name "$AQ_PROJECT")" "$AQ_DRIVER_TRIGGER")" \
        || die "Cannot fill $template."
    printf '%s\n' "$text"
}

# The Orca CLI of the automations: the shim Orca puts into ~/.config/orca/linux-orca-cli-shim, as `agent-queue init`,
# `doctor` and the watchdog run it — never another `orca` (on Linux the system's one is GNOME's screen reader).
DRIVER_ORCA_CLI="$HOME/.config/orca/linux-orca-cli-shim/orca"

# driver_automation_check: the driver's automation «<project>: автопилот» in `orca automations list`, read as doctor
# reads it (the first automation of that name; enabled only when Orca says so; its settings compared with the template,
# as init creates it): the answer {name, state: enabled|disabled|missing, id, problems}, exit 0 when it is enabled, 4
# when it is disabled or missing; Orca not answering, its answer not ok or without a list, jq failing — an error.
driver_automation_check() {
    local name settings out err status=0 reason auto id enabled problems state
    local -a words=()
    name="$(aq_driver_name "$AQ_PROJECT")"
    if ! aq_automation_words words "$DRIVER_KIT" driver "$AQ_MAIN" "$name" "$AQ_DRIVER_TRIGGER" \
        || ! settings="$(aq_automation_settings "${words[@]}")"; then
        die "Cannot read the template of the driver's automation in $DRIVER_KIT/templates: the kit copy is broken."
    fi
    [ -x "$DRIVER_ORCA_CLI" ] \
        || die "No Orca CLI $DRIVER_ORCA_CLI: install and start the Orca app — the automation «$name» was not read."
    err="$(mktemp)"
    if command -v timeout >/dev/null 2>&1; then
        out="$(timeout 20 "$DRIVER_ORCA_CLI" automations list --json 2>"$err")" || status=$?
    else
        out="$("$DRIVER_ORCA_CLI" automations list --json 2>"$err")" || status=$?
    fi
    if [ "$status" != 0 ] || ! jq -e '.ok == true and (.result.automations | type) == "array"' >/dev/null 2>&1 <<<"$out"; then
        reason="$(jq -r '.error.message // empty | tostring' 2>/dev/null <<<"$out" | head -n 1)" || reason=""
        [ -n "$reason" ] || reason="$(grep -m 1 -v '^[[:space:]]*$' "$err")" || reason=""
        [ "$status" != 124 ] || reason="Orca did not answer within 20 s"
        [ -n "$reason" ] || reason="exit $status, no list of automations"
        rm -f "$err"
        die "orca automations list failed (${reason:0:200}): the automation «$name» was not read."
    fi
    rm -f "$err"
    auto="$(jq -c --arg n "$name" '[.result.automations[] | select(.name == $n)] | first // empty' <<<"$out")" \
        || die "Cannot read the listing of the Orca automations (jq failed)."
    if [ -z "$auto" ]; then
        jq -cn --arg name "$name" '{name: $name, state: "missing", id: null, problems: ""}'
        answer 4
    fi
    if ! id="$(jq -r '.id // ""' <<<"$auto")" || ! enabled="$(jq -r '.enabled == true' <<<"$auto")" \
        || ! problems="$(aq_automation_problems "$auto" "$settings" "в шаблоне")"; then
        die "Cannot read the automation «$name» (jq failed)."
    fi
    state=disabled
    [ "$enabled" != true ] || state=enabled
    jq -cn --arg name "$name" --arg state "$state" --arg id "$id" --arg problems "$problems" \
        '{name: $name, state: $state, id: $id, problems: $problems}'
    [ "$state" = enabled ] || answer 4
}

# The stand of the acceptance before it goes into the config: lib/autopilot-stand.sh, a script of its own — its traps
# stop the stand and remove its worktree at any exit, also on a signal.
cmd_autopilot_stand() {
    local script="$DRIVER_KIT/lib/autopilot-stand.sh"
    [ -f "$script" ] && [ -r "$script" ] || die "$script is missing or unreadable: the kit copy is incomplete."
    exec "$BASH" "$script" "$@"
}

# --- the acceptance of an MVP (docs/autopilot.md, «Приёмка») -----------------------------------------------------

# accept_worktree <E>: the driver's worktree of the acceptance of #E.
accept_worktree() { printf '%s/autopilot/acceptance-%s\n' "$CACHE_DIR" "$1"; }
# accept_fixes_file <E> <n>: the saved tasks of the failed acceptance «приёмка <n>» of #E (written once).
accept_fixes_file() { printf '%s/autopilot/acceptance-%s-%s.json\n' "$CACHE_DIR" "$1" "$2"; }

# accept_tree_remove <path>: the worktree at <path> removed (git worktree remove --force; a directory git does not know
# any more, rm -rf), then the worktrees of the clone pruned. Status 1, nothing hidden, when it cannot be removed.
accept_tree_remove() {
    local path="$1" listed
    listed="$(git -C "$AQ_MAIN" worktree list --porcelain)" || die "Could not list the worktrees of $AQ_MAIN (git failed)."
    if grep -qxF "worktree $path" <<<"$listed"; then
        git -C "$AQ_MAIN" worktree remove --force --force "$path" >&2 \
            || die "Could not remove the worktree $path (git worktree remove): remove it by hand — a stand left files there that this user cannot delete?"
    fi
    if [ -e "$path" ]; then
        rm -rf -- "$path" || die "Could not remove $path."
    fi
    git -C "$AQ_MAIN" worktree prune || die "git worktree prune failed in $AQ_MAIN."
}

cmd_autopilot_worktree() {
    local usage="usage: agent-queue autopilot worktree <mvp-issue> [--remove]"
    local mvp="${1:-}" path setup sha removed=false status=0
    [ "$#" -ge 1 ] && [ "$#" -le 2 ] || die "$usage"
    require_issue_number "$mvp"
    [ "$#" -eq 1 ] || [ "$2" = --remove ] || die "$usage"
    path="$(accept_worktree "$mvp")"
    if [ "${2:-}" = --remove ]; then
        [ ! -e "$path" ] || removed=true
        accept_tree_remove "$path"
        log "The worktree of the acceptance of MVP #$mvp is gone: $path."
        jq -cn --argjson mvp "$mvp" --arg path "$path" --argjson removed "$removed" '{mvp: $mvp, path: $path, removed: $removed}'
        return 0
    fi
    accept_tree_remove "$path"
    git -C "$AQ_MAIN" fetch -q origin "$BASE" >&2 || die "git fetch origin $BASE failed in $AQ_MAIN."
    mkdir -p "$(dirname "$path")"
    git -C "$AQ_MAIN" worktree add -q --detach "$path" "refs/remotes/origin/$BASE" >&2 \
        || die "Could not add the worktree $path at origin/$BASE."
    sha="$(git -C "$path" rev-parse HEAD)" || die "Could not read HEAD of $path."
    setup="$(jq -j '.autopilot.app.setup // empty' <<<"$AQ_RESOLVED")" || die "Could not read autopilot.app.setup of the config."
    if [ -n "$setup" ]; then
        log "Preparing $path: autopilot.app.setup."
        (cd "$path" && bash -c "$setup") </dev/null >&2 || status=$?
        [ "$status" -eq 0 ] \
            || die "autopilot.app.setup failed (exit $status) in $path: the worktree stays for a look; agent-queue autopilot worktree $mvp --remove removes it."
    fi
    log "The worktree of the acceptance of MVP #$mvp: $path at origin/$BASE ($sha)."
    jq -cn --argjson mvp "$mvp" --arg path "$path" --arg sha "$sha" '{mvp: $mvp, path: $path, sha: $sha}'
}

# accept_state <E> <issue JSON>: the answer of `autopilot acceptance <E>`. driver_open_load first, in the shell of the
# command.
accept_state() {
    local number="$1" json="$2" comments labels state file saved=null app
    comments="$(driver_comments "$number")"
    labels="$(limit_labels)"
    state="$(printf '%s\n' "$json" "$comments" "$DRIVER_OPEN" \
        | driver_jq -c -s --argjson n "$number" --arg owner "$OWNER" --argjson labels "$labels" --argjson rounds "$ACCEPT_ROUNDS" \
            'acceptance_state($n; $owner; $labels; $rounds)')"
    file="$(jq -r 'if .running != null then .running | capture("(?<k>[0-9]+)$").k elif .tasks == null then "" else .tasks end' <<<"$state")"
    if [ -n "$file" ]; then
        file="$(accept_fixes_file "$number" "$file")"
        if [ -f "$file" ]; then
            saved="$(jq -c --arg file "$file" '{file: $file, round, keys: [.plan.tasks[].key]}' "$file")" \
                || die "$file is not a saved plan of the acceptance: remove it, and the driver writes the tasks again."
        fi
    fi
    app="$(jq -c '.autopilot.app' <<<"$AQ_RESOLVED")"
    jq -c --argjson saved "$saved" --argjson app "$app" '. + {saved: $saved, app: $app}' <<<"$state"
}

# accept_require <state JSON> <what> <jq condition> <reason>: refuses (exit 4) the write <what> unless the condition
# holds over the state. In the shell of the command.
accept_require() {
    local ok
    ok="$(jq -r "if $3 then \"yes\" else \"no\" end" <<<"$1")"
    [ "$ok" = yes ] || {
        log "REFUSED: $2: $4 Nothing was changed."
        answer 4
    }
}

# accept_step_running <state JSON> <what>: a step «приёмка <n>» is started and not ended (the driver runs it), else exit
# 4; RUNNING := its <n>.
RUNNING=""
accept_step_running() {
    accept_require "$1" "$2" '.running != null' "no step «приёмка <n>» is running in #$(jq -r .mvp <<<"$1") (no start mark without its end): autopilot step start first."
    RUNNING="$(jq -r '.running | capture("(?<k>[0-9]+)$").k' <<<"$1")"
}

# accept_outcome_posted <E> <kind> <n>: «present» when the comment of the outcome <kind> (ready, round, stopped) of the
# step «приёмка <n>» is in #E, nothing otherwise.
accept_outcome_posted() {
    local comments
    comments="$(driver_comments "$1")"
    driver_jq -r --arg owner "$OWNER" --arg kind "$2" --argjson n "$3" \
        'numbered | acceptance_marks($owner) | if any(.[]; .kind == $kind and .n == $n) then "present" else empty end' <<<"$comments"
}

# accept_post <E> <kind> <n> <text> <before what>: #E read again (driver_require_mvp: under the autopilot, not blocked),
# then the text as a comment of #E unless the outcome <kind> of the step is there already; COMMENTED := posted|present.
# In the shell of the command.
accept_post() {
    local json present tmp
    json="$(issue_rest "$1")"
    [ -n "$json" ] || die "#$1 is not an issue of $REPO (any more): nothing more was changed."
    driver_require_mvp "$1" "$json"
    present="$(accept_outcome_posted "$1" "$2" "$3")"
    if [ -n "$present" ]; then
        COMMENTED=present
        return 0
    fi
    tmp="$(mktemp)"
    printf '%s\n' "$4" >"$tmp"
    gh issue comment "$1" -R "$REPO" --body-file "$tmp" >/dev/null
    rm -f "$tmp"
    COMMENTED=posted
}

# accept_block <E> <step>: #E read again; agent:blocked set unless it is there — exit 4 (STOPPED) when #E is no longer
# under the autopilot: the comment stays, the label is not set. In the shell of the command.
accept_block() {
    local json labels reason blocked present
    json="$(issue_rest "$1")"
    [ -n "$json" ] || die "#$1 is not an issue of $REPO (any more): agent:blocked is not set."
    labels="$(limit_labels)"
    reason="$(driver_jq -r --argjson n "$1" --arg owner "$OWNER" --argjson labels "$labels" 'mvp_reason($n; $owner; $labels) // empty' <<<"$json")"
    if [ -n "$reason" ]; then
        log "STOPPED before $LABEL_BLOCKED on #$1: $reason. The comment of the step «$2» stays; nothing more is changed."
        answer 4
    fi
    blocked="$(jq -r --arg b "$LABEL_BLOCKED" '[.labels[]?.name] | index($b) != null' <<<"$json")"
    [ "$blocked" = false ] || return 0
    present="$(label_present "$LABEL_BLOCKED")"
    [ -n "$present" ] || cmd_setup_labels
    gh issue edit "$1" -R "$REPO" --add-label "$LABEL_BLOCKED" >/dev/null
}

# accept_stand_text: the stand of the raw config, as lines of the ready comment — no local path goes to GitHub: <main>
# of a command is "$M", and a block with it starts with the line that sets M to the main checkout of the project from
# any of its checkouts (what <main> is in the config), so the owner runs the block as it is.
accept_stand_text() {
    local file app
    file="$(jq -r .config <<<"$AQ_RESOLVED")" || die "Could not read the path of the config."
    app="$(jq -c '.autopilot.app // empty' "$file")" || die "Could not read autopilot.app of $file."
    [ -n "$app" ] || return 0
    jq -r --arg base "$BASE" '
        def main: gsub("<main>"; "\"$M\"");
        def block($commands): "```bash",
            (if any($commands[]; test("<main>")) then "M=\"$(dirname \"$(git rev-parse --path-format=absolute --git-common-dir)\")\"  # основной чекаут проекта" else empty end),
            ($commands | map(main) | join("\n\n")), "```";
        "**Стенд** — в каталоге проекта на `origin/\($base)` (например, в основном чекауте после его обновления), адрес \(.url):",
        "", block([(.setup // empty), .up]), "", "Остановить:", "", block([.down])' <<<"$app"
}

cmd_autopilot_acceptance() {
    local usage="usage: agent-queue autopilot acceptance <mvp-issue> [fixes|ready|stop <text-file|->]"
    local mvp="${1:-}" action="${2:-}" source="${3:-}" json state
    [ "$#" -eq 1 ] || [ "$#" -eq 3 ] || die "$usage"
    require_issue_number "$mvp"
    case "$action" in
        '' | fixes | ready | stop) ;;
        *) die "$usage" ;;
    esac
    json="$(issue_rest "$mvp")"
    [ -n "$json" ] || die "#$mvp is not an issue of $REPO."
    if [ -z "$action" ]; then
        driver_open_load
        accept_state "$mvp" "$json"
        return 0
    fi
    "accept_$action" "$mvp" "$json" "$source"
}

# fixes_refuse <problems>: `autopilot acceptance … fixes` refuses the driver's answer (exit 5), each line on stderr; nothing
# is saved. In the shell of the command.
fixes_refuse() {
    local line
    while IFS= read -r line; do log "REFUSED: $line"; done <<<"$1"
    log "Nothing was saved or created: fix the answer by these reasons, then run autopilot acceptance fixes again."
    answer 5
}

# accept_fixes <E> <issue JSON> <answer-file|->: the round of a failed acceptance (cmd_autopilot_acceptance).
accept_fixes() {
    local mvp="$1" json="$2" source="$3" state n step answer raw parsed error problems stage plan known docs file dir tmp
    local wrapper saved plan_file out status=0 tasks list round text
    driver_require_mvp "$mvp" "$json"
    driver_open_load
    state="$(accept_state "$mvp" "$json")"
    accept_step_running "$state" "fixes"
    n="$RUNNING"
    step="приёмка $n"
    accept_require "$state" "fixes" '.outcome == null or .outcome == "fixes"' "the step «$step» has its outcome already ($(jq -r .outcome <<<"$state"))."
    file="$(accept_fixes_file "$mvp" "$n")"
    if [ -f "$file" ]; then
        log "The tasks of the step «$step» are saved already ($file): they are used, the answer is not read."
    else
        accept_require "$state" "fixes" '.exhausted | not' "the $ACCEPT_ROUNDS rounds of this acceptance are used: a failure now is a stop (autopilot acceptance $mvp stop), not another round."
        ap_text answer "$source"
        raw="$(printf '%s' "$answer" | jq -c -R -s 'try {plan: fromjson} catch {error: (tostring | .[:300])}')"
        parsed="$(jq -r 'has("error")' <<<"$raw")"
        if [ "$parsed" != false ]; then
            error="$(jq -r .error <<<"$raw")"
            fixes_refuse "the answer is not valid JSON: $error"
        fi
        answer="$(jq -c .plan <<<"$raw")"
        problems="$(driver_jq -r --argjson n "$n" --argjson max "$ACCEPT_TASKS_MAX" 'fixes_errors($n; $max)[]' <<<"$answer")"
        [ -z "$problems" ] || fixes_refuse "$problems"
        # The stage of a task without one: the last stage of the checklist of #E.
        stage="$(jq -r '.body // ""' <<<"$json" | driver_jq -R -s -r '[checklist_parse.items[]?.stage | numbers] | max // 1')"
        plan="$(driver_jq -c --argjson n "$n" --argjson stage "$stage" 'fixes_plan($n; $stage)' <<<"$answer")"
        known="$(driver_tasks_of "$mvp" | jq -c 'map(.key)')"
        docs="$(mvp_docs_url)"
        problems="$(plan_jq -r --argjson with_mvp true --argjson mvp "$mvp" --argjson known "$known" \
            --argjson max "$BODY_MAX" --argjson in_progress "$MVP_IN_PROGRESS" --argjson per_day "$MVP_PER_DAY" --arg docs "$docs" \
            'plan_problems($with_mvp; $mvp; $known; $max; $in_progress; $per_day; $docs)' <<<"$plan")"
        [ -z "$problems" ] || fixes_refuse "$problems"
        round="$(jq -r .round <<<"$state")"
        wrapper="$(printf '%s\n' "$answer" "$plan" | jq -c -s --argjson mvp "$mvp" --argjson n "$n" --argjson round "$round" \
            --argjson rounds "$ACCEPT_ROUNDS" '{mvp: $mvp, step: "приёмка \($n)", n: $n, round: $round, rounds: $rounds,
                summary: .[0].summary, plan: .[1]}')"
        # Written once: a link of a whole file, which fails when another run saved its tasks first (that one is kept).
        dir="$(dirname "$file")"
        (umask 077 && mkdir -p "$dir")
        tmp="$(mktemp "$dir/.acceptance-$mvp.XXXXXX")"
        printf '%s\n' "$wrapper" >"$tmp"
        if ln "$tmp" "$file" 2>/dev/null; then
            log "Saved the tasks of the step «$step»: $file."
        else
            [ -f "$file" ] || {
                rm -f "$tmp"
                die "Could not save $file."
            }
            log "Another run saved the tasks of the step «$step» meanwhile ($file): it is kept."
        fi
        rm -f "$tmp"
    fi
    saved="$(jq -c --argjson mvp "$mvp" --argjson n "$n" 'if .mvp == $mvp and .n == $n and (.plan.tasks | type) == "array"
        then . else error("not the tasks of the step") end' "$file")" \
        || die "$file is not the saved tasks of the step «$step» of #$mvp: remove it, and the driver writes them again."

    # The tasks, by enqueue-plan in a process of its own (its refusal is an exit code, not the end of this command);
    # --driver reads #E again under its lock and before each of its writes.
    plan_file="$(mktemp)"
    jq -c .plan <<<"$saved" >"$plan_file"
    out="$("$BASH" "$0" enqueue-plan --mvp "$mvp" --driver "$plan_file")" || status=$?
    rm -f "$plan_file"
    case "$status" in
        0) ;;
        4)
            log "REFUSED: MVP #$mvp refuses the tasks of the step «$step» (the lines above): nothing was created; the owner fixes #$mvp (raises total, mends its checklist)."
            answer 5
            ;;
        5)
            log "STOPPED at the tasks: MVP #$mvp may no longer take tasks from the driver (the lines above). The tasks created so far stay; nothing more is changed. Run the same command again once it may: it creates only what is missing."
            answer 4
            ;;
        *) die "enqueue-plan --mvp $mvp failed (exit $status): run autopilot acceptance $mvp fixes again, it creates only what is missing." ;;
    esac
    tasks="$(jq -c .tasks <<<"$out")"
    list="$(jq -r --argjson numbers "$tasks" '[.plan.tasks[] | "#\($numbers[.key]) «\(.title)»"] | join(", ")' <<<"$saved")"
    text="$(jq -r --arg list "$list" '"🤖 Приёмка MVP не прошла: раунд \(.round) из \(.rounds) (шаг «\(.step)»). Что не прошло, стало задачами этого MVP: \($list). Когда они закрыты, драйвер проведёт приёмку снова.\n\n\(.summary | sub("\\s+$"; ""))"' <<<"$saved")"
    round="$(jq -r .round <<<"$saved")"
    accept_post "$mvp" round "$n" "$text" "the round comment"
    log "The round $round of the acceptance of MVP #$mvp: $list."
    jq -cn --argjson mvp "$mvp" --arg step "$step" --argjson round "$round" --argjson tasks "$tasks" --arg comment "$COMMENTED" \
        '{mvp: $mvp, step: $step, round: $round, tasks: $tasks, comment: $comment}'
}

# accept_ready <E> <issue JSON> <text-file|->: the acceptance passed (cmd_autopilot_acceptance). Its comment posted
# already — a driver that crashed before agent:blocked —: the text is not read, the comment not posted again, the label
# set, while the tasks are those of the step (none added since: the owner did not have the MVP yet).
accept_ready() {
    local mvp="$1" json="$2" source="$3" state n step outcome summary stand text
    driver_require_mvp "$mvp" "$json"
    driver_open_load
    state="$(accept_state "$mvp" "$json")"
    accept_step_running "$state" "ready"
    n="$RUNNING"
    step="приёмка $n"
    accept_require "$state" "ready" '.outcome == null or .outcome == "ready"' "the step «$step» has its outcome already ($(jq -r .outcome <<<"$state"))."
    accept_require "$state" "ready" ".tasks == $n" "#$mvp has $(jq -r '.tasks // "?"' <<<"$state") tasks now, not the $n of the step «$step»: tasks were added since it started, the MVP is not ready."
    accept_require "$state" "ready" '.all_closed' "a task of #$mvp is open ($(jq -r '.open | map("#\(.)") | join(", ")' <<<"$state")): the MVP is not ready."
    outcome="$(jq -r '.outcome // ""' <<<"$state")"
    if [ "$outcome" = ready ]; then
        log "The ready comment of the step «$step» is in #$mvp already: the text is not read, only $LABEL_BLOCKED is set."
        COMMENTED=present
    else
        accept_require "$state" "ready" '.app != null' "the project's config has no autopilot.app: the owner gets no stand to look at."
        ap_text summary "$source"
        stand="$(accept_stand_text)"
        text="$(printf '%s (шаг «%s»): все задачи MVP закрыты, полные тесты на `origin/%s` и приёмка Codex в браузере на стенде прошли.\n\n%s\n\n%s\n\n**Принять:** `agent-queue autopilot accept %s` или «принимаю» в сессии этого проекта — метка `agent:autopilot` снимется, задача «MVP» закроется, дальше проект живёт обычной очередью.\n**Есть замечания:** напишите их комментарием здесь или в сессии — сессия поставит их задачами этого MVP (`agent-queue enqueue-plan --mvp %s`) и вернёт автопилот (`agent-queue autopilot resume %s`); после них снова приёмка Codex, затем ваша.' \
            "$ACCEPT_READY_PREFIX" "$step" "$BASE" "$summary" "$stand" "$mvp" "$mvp" "$mvp")"
        accept_post "$mvp" ready "$n" "$text" "the ready comment"
    fi
    accept_block "$mvp" "$step"
    log "MVP #$mvp is ready for the owner's acceptance: #$mvp blocked, it waits for agent-queue autopilot accept $mvp or the owner's remarks."
    jq -cn --argjson mvp "$mvp" --arg step "$step" --arg comment "$COMMENTED" '{mvp: $mvp, step: $step, comment: $comment, blocked: true}'
}

# accept_stop <E> <issue JSON> <text-file|->: the acceptance did not pass in its rounds (cmd_autopilot_acceptance). Its
# comment posted already: as for ready — the label set, nothing read or posted, while no task was added since.
accept_stop() {
    local mvp="$1" json="$2" source="$3" state n step outcome remainder text
    driver_require_mvp "$mvp" "$json"
    driver_open_load
    state="$(accept_state "$mvp" "$json")"
    accept_step_running "$state" "stop"
    n="$RUNNING"
    step="приёмка $n"
    accept_require "$state" "stop" '.outcome == "stopped" or (.outcome == null and .exhausted)' \
        "$(jq -r 'if .outcome != null then "the step «\(.step)» has its outcome already (\(.outcome))." else "only \(.failed | length) of the \(.rounds) rounds of this acceptance are used: a failure now is another round (autopilot acceptance \(.mvp) fixes)." end' <<<"$state")"
    outcome="$(jq -r '.outcome // ""' <<<"$state")"
    if [ "$outcome" = stopped ]; then
        accept_require "$state" "stop" ".tasks == $n" "#$mvp has $(jq -r '.tasks // "?"' <<<"$state") tasks now, not the $n of the step «$step»: tasks were added since its stop comment — the owner has it already, $LABEL_BLOCKED is not set again."
        log "The stop comment of the step «$step» is in #$mvp already: the text is not read, only $LABEL_BLOCKED is set."
        COMMENTED=present
    else
        ap_text remainder "$source"
        text="$(printf '🤖 Приёмка MVP не прошла за %s раунда (шаг «%s»): задача «MVP» ждёт владельца, новых задач автопилот не ставит.\n\n%s\n\nРешаете вы: поставьте исправления задачами этого MVP (`agent-queue enqueue-plan --mvp %s`) и верните автопилот (`agent-queue autopilot resume %s`) — после них снова приёмка Codex, ещё до %s раундов; или доведите MVP сами — снимите метку `agent:autopilot`.' \
            "$ACCEPT_ROUNDS" "$step" "$remainder" "$mvp" "$mvp" "$ACCEPT_ROUNDS")"
        accept_post "$mvp" stopped "$n" "$text" "the stop comment"
    fi
    accept_block "$mvp" "$step"
    log "The acceptance of MVP #$mvp did not pass in $ACCEPT_ROUNDS rounds: #$mvp blocked for the owner."
    jq -cn --argjson mvp "$mvp" --arg step "$step" --arg comment "$COMMENTED" '{mvp: $mvp, step: $step, comment: $comment, blocked: true}'
}

# accept_lock <E>: the lock of enqueue-plan (agent-enqueue-plan.lock in the git common dir), held by accept until it
# ends: a session of this clone that enqueues the owner's remarks (enqueue-plan --mvp <E>) waits until the accept is
# done, or the accept waits for it and then reads its tasks. In the shell of the command.
accept_lock() {
    local dir
    dir="$(common_dir)" || die "Could not read the git common dir (git rev-parse failed): the lock of enqueue-plan is not taken, nothing was changed."
    [ -n "$dir" ] || die "git rev-parse printed no git common dir: the lock of enqueue-plan is not taken, nothing was changed."
    exec 9>"$dir/agent-enqueue-plan.lock"
    flock -w 300 9 || die "Another enqueue-plan holds $dir/agent-enqueue-plan.lock: nothing was changed; run autopilot accept $1 again once it is done."
}

# accept_read <E>: #E, its comments and the open issues of the owner read now — never the snapshot of an earlier read
# (DRIVER_OPEN read again) — into ACCEPT_JSON (#E as `gh api` JSON), ACCEPT_COMMENTS and ACCEPT_STATE
# (acceptance_state). In the shell of the command.
ACCEPT_JSON=""
ACCEPT_COMMENTS=""
ACCEPT_STATE=""
accept_read() {
    local labels
    ACCEPT_JSON="$(issue_rest "$1")"
    [ -n "$ACCEPT_JSON" ] || die "#$1 is not an issue of $REPO."
    ACCEPT_COMMENTS="$(driver_comments "$1")"
    labels="$(limit_labels)"
    DRIVER_OPEN=""
    driver_open_load
    ACCEPT_STATE="$(printf '%s\n' "$ACCEPT_JSON" "$ACCEPT_COMMENTS" "$DRIVER_OPEN" \
        | driver_jq -c -s --argjson n "$1" --arg owner "$OWNER" --argjson labels "$labels" --argjson rounds "$ACCEPT_ROUNDS" \
            'acceptance_state($n; $owner; $labels; $rounds)')"
}

# accept_still <step> <before what> <done so far>: over ACCEPT_STATE of a fresh accept_read, right before a later write
# of accept — the MVP is still ready for the owner as it was when accept started: the same tasks (the step <step>), its
# «🤖 MVP готов к вашей приёмке», no task of #E open. STOPPED (exit 4) otherwise — a session elsewhere enqueued the
# owner's remarks meanwhile —: what accept wrote stays, nothing more is changed. In the shell of the command.
accept_still() {
    local problem mvp
    problem="$(jq -r --arg step "$1" 'if .step != $step then "#\(.mvp) has \(.tasks // "?") tasks now, not the tasks of the step «\($step)»: tasks were added since the MVP was ready"
        elif (.ready | not) then "#\(.mvp) has no «🤖 MVP готов к вашей приёмке» of the step «\($step)» now"
        elif .open != [] then "tasks of #\(.mvp) are open now (\(.open | map("#\(.)") | join(", ")))"
        else empty end' <<<"$ACCEPT_STATE")"
    [ -n "$problem" ] || return 0
    mvp="$(jq -r .mvp <<<"$ACCEPT_STATE")"
    log "STOPPED before $2: $problem. The MVP is not accepted and #$mvp is not closed; done before the stop and kept: $3. Nothing more is changed: without $LABEL_AUTOPILOT the new tasks go on in the ordinary queue — put the label back on #$mvp for the autopilot to lead them and run the acceptance again, then the owner accepts the MVP once it is ready."
    answer 4
}

cmd_autopilot_accept() {
    local usage="usage: agent-queue autopilot accept <mvp-issue>"
    local mvp="${1:-}" kind accepted n step ready open present label state tmp comment progress
    local -a remove=()
    local removed='[]'
    [ "$#" -eq 1 ] || die "$usage"
    require_issue_number "$mvp"
    accept_lock "$mvp"
    accept_read "$mvp"
    kind="$(jq -r --arg owner "$OWNER" --arg label "$LABEL_MVP" 'if has("pull_request") or .user.login != $owner
        or ([.labels[]?.name] | index($label)) == null then "none" elif .state == "open" then "open" else "closed" end' <<<"$ACCEPT_JSON")"
    if [ "$kind" = none ]; then
        log "REFUSED: #$mvp is not an MVP issue of $OWNER (an issue with the label $LABEL_MVP): nothing to accept. Nothing was changed."
        answer 4
    fi
    if [ "$kind" = closed ]; then
        accepted="$(jq -r --arg owner "$OWNER" --arg prefix "$ACCEPT_DONE_PREFIX" 'any(.[]; .user == $owner and ((.body // "") | startswith($prefix)))' <<<"$ACCEPT_COMMENTS")"
        if [ "$accepted" = true ]; then
            log "MVP #$mvp is accepted and closed already: nothing is changed."
            jq -cn --argjson mvp "$mvp" '{mvp: $mvp, step: null, accepted: true, already: true, labels_removed: [], comment: "present", closed: true}'
            return 0
        fi
        log "REFUSED: the MVP issue #$mvp is closed, and not by agent-queue autopilot accept: nothing to accept. Nothing was changed."
        answer 4
    fi
    n="$(jq -r '.tasks // "?"' <<<"$ACCEPT_STATE")"
    step="приёмка $n"
    ready="$(jq -r .ready <<<"$ACCEPT_STATE")"
    if [ "$ready" != true ]; then
        log "REFUSED: #$mvp has no «$ACCEPT_READY_PREFIX» of the step «$step» — the Codex acceptance of its current $n tasks has not passed (or tasks were added after it): it comes after the driver's acceptance. Nothing was changed."
        answer 4
    fi
    open="$(jq -r '.open | map("#\(.)") | join(", ")' <<<"$ACCEPT_STATE")"
    if [ -n "$open" ]; then
        log "REFUSED: tasks of #$mvp are open ($open): the MVP is accepted once they are closed and the Codex acceptance passed again. Nothing was changed."
        answer 4
    fi
    # agent:autopilot goes before #E is closed: the watchdog reads a closed #E with the label as a stopped autopilot.
    # The labels in an assignment of their own: a failing jq is an error before any write, never «no label to remove».
    present="$(jq -r --arg autopilot "$LABEL_AUTOPILOT" --arg blocked "$LABEL_BLOCKED" \
        '.labels[]?.name | select(. == $autopilot or . == $blocked)' <<<"$ACCEPT_JSON")"
    for label in $present; do
        remove+=(--remove-label "$label")
        removed="$(jq -c --arg l "$label" '. + [$l]' <<<"$removed")"
    done
    [ "${#remove[@]}" -eq 0 ] || gh issue edit "$mvp" -R "$REPO" "${remove[@]}" >/dev/null
    progress="$(jq -r 'if . == [] then "no label to remove" else "removed \(join(" and "))" end' <<<"$removed")"
    # #E read again right before the comment, and again right before the close: a task enqueued meanwhile stops it.
    accept_read "$mvp"
    accept_still "$step" "the accept comment" "$progress"
    tmp="$(mktemp)"
    printf '%s (`agent-queue autopilot accept`, шаг «%s»): метка `agent:autopilot` снята, задача «MVP» закрыта. Дальше проект живёт обычной очередью.\n' \
        "$ACCEPT_DONE_PREFIX" "$step" >"$tmp"
    comment="$(comment_once "$mvp" "$tmp")"
    rm -f "$tmp"
    accept_read "$mvp"
    state="$(jq -r .state <<<"$ACCEPT_JSON")"
    case "$state" in
        open)
            accept_still "$step" "the close of #$mvp" "$progress, the comment «$ACCEPT_DONE_PREFIX» $comment"
            gh issue close "$mvp" -R "$REPO" --reason completed >/dev/null
            ;;
        closed) ;;
        *) die "Could not read the state of #$mvp (got '$state'): run autopilot accept $mvp again." ;;
    esac
    log "MVP #$mvp accepted by the owner: $LABEL_AUTOPILOT removed, #$mvp closed; the project goes on with the ordinary queue."
    jq -cn --argjson mvp "$mvp" --arg step "$step" --argjson removed "$removed" --arg comment "$comment" \
        '{mvp: $mvp, step: $step, accepted: true, already: false, labels_removed: $removed, comment: $comment, closed: true}'
}

cmd_autopilot_resume() {
    local usage="usage: agent-queue autopilot resume <mvp-issue>"
    local mvp="${1:-}" json labels reason blocked comments last n
    [ "$#" -eq 1 ] || die "$usage"
    require_issue_number "$mvp"
    json="$(issue_rest "$mvp")"
    [ -n "$json" ] || die "#$mvp is not an issue of $REPO."
    labels="$(limit_labels)"
    reason="$(driver_jq -r --argjson n "$mvp" --arg owner "$OWNER" --argjson labels "$labels" 'mvp_reason($n; $owner; $labels) // empty' <<<"$json")"
    if [ -n "$reason" ]; then
        log "REFUSED: $reason: there is no autopilot to resume. Nothing was changed."
        answer 4
    fi
    blocked="$(jq -r --arg b "$LABEL_BLOCKED" '[.labels[]?.name] | index($b) != null' <<<"$json")"
    if [ "$blocked" != true ]; then
        log "#$mvp has no $LABEL_BLOCKED: the autopilot runs already, nothing is changed."
        jq -cn --argjson mvp "$mvp" '{mvp: $mvp, unblocked: false}'
        return 0
    fi
    comments="$(driver_comments "$mvp")"
    last="$(driver_jq -r --arg owner "$OWNER" 'numbered | acceptance_marks($owner) | map(select(.kind == "ready" or .kind == "stopped")) | last | .n // empty' <<<"$comments")"
    n="$(jq -r '.body // ""' <<<"$json" | driver_jq -R -s -r '(checklist_parse // {items: []}).items | map(.key) | unique | length')"
    if [ -n "$last" ] && [ "$last" = "$n" ]; then
        log "REFUSED: the last outcome of the acceptance of #$mvp is of its current $n tasks: no task was added since. Enqueue the owner's remarks first (agent-queue enqueue-plan --mvp $mvp <plan>), then resume. Nothing was changed."
        answer 4
    fi
    gh issue edit "$mvp" -R "$REPO" --remove-label "$LABEL_BLOCKED" >/dev/null
    log "#$mvp: $LABEL_BLOCKED removed — the autopilot goes on; the driver runs the acceptance again once the new tasks are closed."
    jq -cn --argjson mvp "$mvp" '{mvp: $mvp, unblocked: true}'
}
