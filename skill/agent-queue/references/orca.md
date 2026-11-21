# Orca adapter

Roles: **implementer — Claude**, **reviewer — Codex**. Coordinator id: `orca:$ORCA_TERMINAL_HANDLE`.

You are an Orca orchestration coordinator. After a successful `claim`, load Orca's compact rules and follow them: `orca skills get orchestration` (about 200 lines — read all of it; never pipe it through `head`, never load `--full`). When a worker-start fails, a worker looks stuck or a release is uncertain, load `orca skills get orchestration --reference recovery-and-cleanup`. Every command below takes `--json`; read ids from the receipts, never guess them. Keep receipts, task texts, PR and comment bodies and worker report files in your own directory `S`; write every task text into a file there first and pass it with `--spec-file "$S/<file>"`:

```bash
S="$("$HOME/.local/bin/agent-queue" config cache_dir)/issue-<N>/coord-<UTC time of your claim, e.g. 20261021T141900Z>"; mkdir -p -m 700 "$S"; echo "$S"
```

Create it once and write its literal path into later commands (shell variables do not survive between tool calls). Workers write their reports there too: it is outside their worktree and survives a reboot. Never write into another entry of `issue-<N>/`: other `coord-*` directories, `salvage-*` and the older loose files belong to a predecessor — read them, so a successor never overwrites history it has not read.

`<repo>` below is `repo` of the config (`owner/name`), `<base>` its `base_branch`.

## Run

```bash
orca status --json
orca orchestration run-create --objective "Issue <repo>#<N>: <title>" --json
```

## Agents' state

Workers are chats or terminals, as the owner's Orca setting for new agent tabs says (`mode` of the start receipt: `structured` — a chat, handle `structworker_…`; `terminal` — a `term_…` of `orca terminal list`). A chat is not in `orca terminal list` and has no screen, and `orca terminal wait` refuses it (`terminal_unsupported_for_agent_session`). So the state of a worker — Claude or Codex, chat or terminal — comes from Orca's agent status: `orca worktree ps --agent-wait --json` has a row for every worktree Orca knows (`.result.worktrees[]`, `path`) with its agents (`agents[]`, empty when none: `agentType`, `state`, `agentWait` — for a terminal, the verdict of `orca terminal show` —, `paneKey`, `displayName`). `state` is `working` while a turn runs, also while a command the agent put in the background runs; `blocked` or `waiting` while it is parked on a prompt only a human can answer; `done` a few seconds after the turn ends; `worker-release` removes the row. Only `working` works: `blocked`, `waiting`, `done` and no row do not. `worker-show` liveness (a chat reads `unverifiable: missing_status` all the time) and a worker's screen are no state. A command that fails — a non-zero exit, `ok` not true, an answer that is not JSON, or an incomplete one: cut short (`truncated`: more rows than its page), leaving hosts out (`hostScope.omittedHostIds` not empty: their worktrees have no rows) or silent on the hosts it covers (no `hostScope`: Orca calls its coverage unverifiable) — is an error: never «not working», never «no agents». A state block (below and in «The issue's worktrees») that exits 1: run it again; failing again, Orca is broken — block (SKILL step 9) with its error.

A worker of this task is the agent of its worktree with its `agentType` — `claude` the implementer, `codex` the reviewer: you run one of each in a task worktree, and one a hand-off left there counts too (any `working` row means `working`: the error is a longer wait, never a second start). Its state, waiting up to `T` seconds while it works (at most 500; `T=0` reads once) — exit 0 `not working: …`, 3 `working`, 1 an error:

```bash
P="<path of W>"; A="<codex or claude>"; T=0
end=$((SECONDS + T)); while :; do
  r="$(orca worktree ps --agent-wait --json)" && s="$(jq -er --arg p "$P" --arg a "$A" 'if .ok == true and .result.truncated != true and .result.hostScope.omittedHostIds == []
    and (.result.worktrees | type) == "array" then [.result.worktrees[] | select(.path == $p) | .agents[]? | select(.agentType == $a)]
    | if any(.state == "working") then "working" elif length == 0 then "not working: no row"
      else "not working: " + (map(.state + (if .agentWait then " \(.agentWait | tojson)" else "" end)) | join(", ")) end
    else error("not ok or incomplete") end' <<<"${r:-null}")" || { echo "ERROR: orca worktree ps failed or incomplete: ${r:0:400}"; exit 1; }
  [ "$s" = working ] && [ $((SECONDS + 10)) -le "$end" ] || break; sleep 10; done
echo "$s"; [ "$s" != working ] || exit 3
```

## Live predecessor (SKILL step 1)

Agent terminals other than yours in the main checkout — the coordinators of the queue run there — and the issue's Runs:

```bash
M="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
t="$(orca terminal list --json)" && jq -e '.ok == true and (.result.terminals | type) == "array"' <<<"${t:-null}" >/dev/null \
  || { echo "ERROR: orca terminal list failed: ${t:0:400}"; exit 1; }
jq -c --arg m "$M" --arg me "$ORCA_TERMINAL_HANDLE" '.result.terminals[] | select(.handle != $me and .agentIdentity != null and .worktreePath == $m)
  | {handle, agent: .agentIdentity, pane: "\(.tabId):\(.leafId)", title}' <<<"$t" || exit 1
c=""; while :; do r="$(orca orchestration run-list --limit 100 ${c:+--cursor "$c"} --full --json)" || exit $?
  jq -e '.ok == true and (.result.runs | type) == "array"' <<<"$r" >/dev/null || exit 1
  jq -c '.result.runs[] | select(.objective | startswith("Issue <repo>#<N>:") or startswith("Issue #<N>:")) | {id, objective, coordinator_handle, created_at}' <<<"$r" || exit 1
  c="$(jq -r '.result.nextCursor // empty' <<<"$r")"; [ -n "$c" ] || break; done
```

`run-list` pages, newest first: the loop follows `nextCursor` to the end, so an old Run of a resumed issue is found too. Every page in Orca's full view (`--full`): its short view gives a Run only `id` and `objective`, cut to 160 characters — no `coordinator_handle`, no `created_at`. A non-zero exit means a page failed, not that the list ended: run it again, and never confirm a takeover from an incomplete search.

- The agents of the issue's worktrees: «The issue's worktrees» below.
- `run-list` holds the Runs of every project. A Run `Issue <repo>#<N>:` is this issue's (the title after it may have changed). A Run `Issue #<N>:` comes from a project copy of the queue before its switch to the kit, and any project's issue #<N> has that objective: it is this issue's only when its task specs link this repository's issue: `l="$(orca orchestration task-list --run <run> --full --json)" && jq -c 'if .ok == true and (.result.tasks | type) == "array" then .result.tasks[] | {task_title, status, spec, result} else error("not ok") end' <<<"${l:-null}" || echo "ERROR: orca orchestration task-list failed: ${l:0:400}"` (`--full`: Orca's short view gives a task only `id`, `status` and `title`, no `spec` or `result`; the review report of round k is also in the spec of the next «Fix» task; `ERROR` is no empty list: run it again).
- A terminal there is a coordinator of this issue when its handle is in `events` of `"$Q" owner` or is the `coordinator_handle` of one of these Runs, or when its output names the issue — this prints how many of its lines do: `t="$(orca terminal read --terminal <h> --limit 2000 --json)" && jq -er 'if .ok == true and (.result.terminal.tail | type) == "array" then [.result.terminal.tail[] | strings | select(test("agent[-/]issue-<N>([^0-9]|$)|Issue (<repo>)?#<N>:"))] | length else error("not ok") end' <<<"${t:-null}" || echo "ERROR: orca terminal read failed: ${t:0:400}"` (`ERROR` never means it does not: run it again). After an Orca restart a resumed coordinator has a new handle: the one in its claim may be gone while it lives on under another. Titles are generic; they do not name the issue.
- Working or idle of a terminal in the main checkout — Claude: `orca terminal wait --terminal <h> --for tui-idle --timeout-ms 5000 --json` gives `ok:true` when idle, error `timeout` while it works, `terminal_handle_stale` when it is gone. Another agent there (Codex): the `state` of its row in `orca worktree ps --agent-wait --json` — under the row of the main checkout, the agent whose `paneKey` is its `pane` («Agents' state»).
- The predecessor is alive only while a coordinator of this issue works. An idle one — finished, or resumed after a restart and never woken — is not: should it wake up, its ownership check stops it. Run and Dispatch state proves nothing either way: after a restart the old Run's mailbox is `consumer_fenced` and its workers `identity_unproven`.
- Before `salvage` (SKILL step 1, takeover 1) no agent but Codex may work in the issue's worktrees: run the block of «The issue's worktrees» with `T=500` until it exits 0 (exit 3: one still works when the call ends — a checkpoint; keep the 2-hour comment rule). One still working after 60 minutes: block (SKILL step 9) with «В `<worktree>` без координатора работает агент `<h>`: остановите его или напишите, что делать» (`<worktree>`: the last part of its `path`; `<h>`: its `agent` and `title`). Codex agents there are reviewers: read-only, they do not hold the takeover.
- Release the predecessor's workers (takeover 2): `worker-release --dispatch <dispatchId> --json` for every row of `orca orchestration worker-list --run <its run> --json` whose `terminalState` is not `released`; a release that answers `retained` with `reason` `identity_unproven` after a restart is bookkeeping (the reason is in the release's answer: `worker-list` has none, in either view).

### The issue's worktrees

They are the worktrees of this clone (`git worktree list` of the main checkout, never the main checkout itself) that Orca links to the issue — `orca reference find` with the issue's full URL; the implementer's worktree is linked at its start (step 3) — and, for worktrees made before that link, those whose path ends in `agent-issue-<N>` or `agent-issue-<N>-<k>`. A worktree of another clone or project means nothing, also one linked to an issue with the same number (`--worktree issue:<N>` would match it: never use it). The block prints each of them with its agents, then `writing: <n>` — how many agents other than Codex work there; it waits up to `T` seconds (at most 500; `T=0` reads once) while one does. Exit 0: none works; 3: one still works; 1: an error, also a search Orca cut short (`truncated`):

```bash
M="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"; T=0
L="$(git -C "$M" worktree list --porcelain)" || { echo "ERROR: git worktree list failed"; exit 1; }
F="$(orca reference find "https://github.com/<repo>/issues/<N>" --json)" || { echo "ERROR: orca reference find failed: ${F:0:400}"; exit 1; }
I="$(jq -ec --arg l "$L" '($l | split("\n") | map(select(startswith("worktree ")) | .[9:]) | .[1:]) as $a
  | if .ok == true and .result.truncated != true and (.result.matches | type) == "array"
    then [(.result.matches[] | select(.workspace.archived != true) | .workspace.id | strings | split("::") | .[1:] | join("::") | select(IN($a[]))),
      ($a[] | select(test("/agent-issue-<N>(-[0-9]+)?$")))] | unique else error("not ok or truncated") end' <<<"${F:-null}")" \
  || { echo "ERROR: orca reference find not ok, cut short or not JSON: ${F:0:400}"; exit 1; }
end=$((SECONDS + T)); while :; do
  r="$(orca worktree ps --agent-wait --json)" && o="$(jq -er --argjson i "$I" 'if .ok == true and .result.truncated != true
    and .result.hostScope.omittedHostIds == [] and (.result.worktrees | type) == "array"
    then [.result.worktrees[] | select(.path | IN($i[]))] as $w | ($i[] as $p | {path: $p, agents: [$w[] | select(.path == $p) | .agents[]?
      | {agent: .agentType, state, wait: .agentWait, title: (.displayName // .taskTitle), pane: .paneKey}]} | tojson),
      "writing: \([$w[] | .agents[]? | select(.agentType != "codex" and .state == "working")] | length)" else error("not ok or incomplete") end' <<<"${r:-null}")" \
    || { echo "ERROR: orca worktree ps failed or incomplete: ${r:0:400}"; exit 1; }
  [ "${o##*$'\n'}" != "writing: 0" ] && [ $((SECONDS + 15)) -le "$end" ] || break; sleep 15; done
printf '%s\n' "$o"; [ "${o##*$'\n'}" = "writing: 0" ] || exit 3
```

## Implementer (SKILL step 3)

Every start goes through one projection of its receipt; write it once, before the first start:

```bash
cat > "$S/start.jq" <<'JQ'
first(inputs) // null
| {ok, err: (.error | if . then {code, message: .message[0:400], next: .data.nextSteps} else null end)}
+ ((.result // {}) | {state, failedStage, lastError, recovery, runId, taskId, dispatchId, stage, turnStart, queued, keptOpen,
    mode: (.mode | if type == "object" then .mode else . end), setup: .setup.state,
    W: (.workspace // first(.effects[]? | select(.kind == "worktree") | .id) // null),
    H: (.terminal // first(.effects[]? | select(.kind == "terminal" and .role == "agent") | .id) // null),
    residual: .residualResources})
| .start = (if .err.code == "not_kept_open" then "not-kept-open" elif (.ok | type) != "boolean" then "unknown"
    elif .state == "ready" then (if .ok == true and $e == 0 then "started" elif .ok == true and .keptOpen != true then "not-kept-open" else "unknown" end)
    elif .state == "outcome_unknown" then (if .turnStart == "unobserved" or .stage == "turn_start_unobserved"
      or (.ok == true and .turnStart == null and .stage == null) then "typed-in" else "unknown" end)
    elif .state == "failed" then "failed" elif .err.code == "runtime_timeout" then "timeout" elif .ok == false and .state == null then "rejected" else "unknown" end)
JQ
```

```bash
orca orchestration worker-start --spec-file "$S/task-implement.md" --task-title "Implement #<N>" --worktree new-top-level --base-branch origin/<base> \
  --name agent-issue-<N> --agent claude --setup run --keep-open --timeout-ms 300000 --full --json > "$S/w1.json"; e=$?; echo "worker-start-exit=$e"
jq -nc --argjson e "$e" -f "$S/start.jq" "$S/w1.json"
```

Every start — implementer, reviewer, follow-ups, hand-offs, retries — writes its receipt like this and runs the projection in the same call. `--full` gives the stages, the effects and `turnStart`; Orca's short view lacks them, and the projection reads both views. `start` says what happened:

- `started` — `worker-start-exit=0` and `state` `ready`: go on.
- `typed-in` — `state` `outcome_unknown` and the turn not seen starting (`turnStart` `unobserved` or `stage` `turn_start_unobserved`, exit 1; the short view has neither field: `ok` true there, exit 0): the task is in. Never resend it and never abandon it: wait (below); when nothing comes, «A worker that never started». When Orca also printed `error: not_kept_open: …` (its `keptOpen` is not true), run the command that line names, as for `not-kept-open`.
- `not-kept-open` — `state` `ready` with exit 1 and no `keptOpen` (or `err.code` `not_kept_open`): the worker started, but `--keep-open` did not take, and Orca says so on stderr only: `error: not_kept_open: <D> started but was not kept open (<why>). Run orca orchestration <command> --dispatch <D>.` Never start it again: run the command that line names (`worker-keep-open`, `worker-show` or `worker-read`, with `--json`), then go on as for `started`.
- `failed` — a failed attempt, below.
- `rejected` — `ok:false` and no `state`, refused before any attempt: read `err.code` and follow `err.next`; fix the arguments — it is not a failed attempt.
- `timeout` — `runtime_timeout`: the start may have happened; repeat only with the `--retry-request` it names, never as a new start.
- `unknown` — anything else, also a start whose outcome Orca does not know at another stage (`outcome_unknown` that is not `typed-in`), an empty receipt or one without `ok` (no projection at all — a receipt that is not JSON — is the same): the start may have happened, so never start again blind; load the recovery reference and read `orca orchestration worker-list --run <run id> --json`.

- Keep: task id, dispatch id `D1`, worktree id `W`, agent handle `H1`. `W` is `<repo-id>::<absolute path>`: pass it whole as `--worktree id:<W>`; the path is `${W#*::}`. Orca may add a suffix to the name (`agent-issue-17-2`), so always take the path from the receipt. Other paths: worker-list `.result.workers[]`, and `.result.counts` only with `--full` (Orca's short view has no `counts`); terminal tail `.result.terminal.tail[]`.
- After every start of an implementer with `--agent` (step 3, a retry, a hand-off) that is `started` or `typed-in`, link its worktree to the issue, so that Orca finds it by the issue («The issue's worktrees»); a link already there stays as it is:
  ```bash
  a="$(orca reference add "https://github.com/<repo>/issues/<N>" --worktree "id:<W>" --json)"; e=$?
  jq -ce --argjson e "$e" 'if (.ok | type) == "boolean" then {ok, exit: $e, err: .error} else error("no answer") end' <<<"${a:-null}" \
    || echo "ERROR: orca reference add gave no answer (exit $e)"
  ```
  `ok` not true, or `ERROR`: run it once more. Failing again, it does not stop the task: write «worktree не привязан к issue в Orca: <err.code>» into the progress comment and go on — a successor still finds the worktree by its path.
- `new-top-level --base-branch origin/<base>` creates a fresh worktree from `origin/<base>` and runs the `orca.yaml` setup of the project before the agent starts (what it prepares is in `task-rules.md`). Never place a worker with `--worktree current`: that is the coordinator's own checkout.
- A failed start: read `failedStage` / `residual` and follow the recovery-and-cleanup reference. Take `W0` from the failed receipt and release its terminal (`worker-release --dispatch <D>`). If its setup succeeded, retry into it: `orca orchestration worker-start --task <task id> --retry-of <D> --worktree id:<W0> --agent claude --keep-open --full --json` (existing worktrees never rerun setup, and creation flags are rejected there). If setup failed, `orca worktree rm --worktree id:<W0> --run-hooks --json` first, then retry with `--worktree new-top-level --base-branch origin/<base> --name agent-issue-<N> --setup run` in place of `--worktree id:<W0>`. Every worktree a failed start left behind is removed in the clean-up. At most 3 attempts per task, then block.

## Waiting

Run `worker-start` and the wait in separate tool calls. The standard wait — keepalive lines go to stderr (into `$S/check.err`), errors come as JSON on stdout; exit 0 only for a successful answer of Orca:

```bash
m="$(orca orchestration check --wait --types "worker_done,escalation,question" --timeout-ms 540000 --full --json 2>"$S/check.err")"; e=$?
jq -ce --argjson e "$e" 'if (.ok | type) == "boolean" and (.ok == false or (.result.messages | type) == "array") then {ok, exit: $e, err: .error,
  timedOut: .result.timedOut, m: [.result.messages[]? | {id, type, from: (.from_handle // .from), subject, body, p: (.payload | if type == "string" then (fromjson? // .) else . end)}]}
  else error("no answer") end' <<<"${m:-null}" || { echo "ERROR: orca orchestration check gave no answer (exit $e): $(tail -n 3 "$S/check.err")"; exit 1; }
[ "$e" = 0 ] && [ "$(jq -r .ok <<<"$m")" = true ] || exit 1
```

- `--full` keeps every message whole (`payload` a string, sender `from_handle`): Orca 1.4.250's short view drops the `payload`, and then a message's dispatch cannot be told (the block also reads a short view's `payload` object and `from`, as Orca 1.4.254 prints them). A check marks the messages it returns as handled: nothing is acked.
- Exit 0: Orca's messages, or none (`timedOut` true). A timeout is a checkpoint, not a failure: wait again. Keep `--timeout-ms` ≤ 540000 (a shell call is limited to 10 minutes). Never use a bare `sleep`.
- Exit 1 is never a checkpoint: `err.code` names the error, or «gave no answer» with the end of Orca's stderr (no JSON at all — `orca` itself failed). Messages it printed all the same were delivered: act on them. An error other than the two below: run the wait again; failing again, block (SKILL step 9) with it.
- `consumer_fenced` or `terminal_handle_stale` from a wait means Orca restarted under you: you were resumed. Run the ownership check (SKILL «Rules») first; only if you still lead the task, `orca orchestration run-use --id <run> --json` and wait again. Workers of the old Run may be gone (`failed` with `terminal_missing`): see «A worker that is gone» below.
- A `worker_done` belongs to the dispatch you wait for when `p.dispatchId` equals it; `p.outcome` must be `succeeded`.
- An `escalation` with `p.stopReason` `finished`: the worker ended a turn without its report. Read its state («Agents' state», `T=60`: the state lags a few seconds behind the turn). `working` — a command it put in the background still runs: keep waiting, its report follows. Not working — one follow-up on its terminal: finish the task and send the report.
- A reviewer `worker_done` (`p.dispatchId` is `D2`): run `review-check` on its `review-r<k>.json` first (SKILL step 4); exit 0 makes it the reviewer's own report. Only when the file is missing (exit 3): with a verdict in the text (`approve`, `changes` or `head-mismatch`) it is the reviewer's own report; without one it is the review only when it names the expected HEAD SHA and the summary of `<tests.full>`. A report with neither a file nor a verdict nor both markers may come from a sub-agent of Codex: read the reviewer's state at once («Agents' state», `A=codex`, `T=60`). Keep waiting while it is `working`, and read it again after every wait that times out; the reviewer's own report then arrives with the subject `Rejected worker_done: …` and `p._orcaLifecycleRejection.code == "dispatch_capability_invalid"`, and the text after `Original body:` is the review. Not working: send one follow-up on `H2` asking for the full report.
- A `Rejected worker_done` for a dispatch whose report you already accepted is a duplicate: act on nothing.
- To re-read a report you already received: the block above with `orca orchestration check --all --types worker_done --json` in place of its `check --wait …` (mailbox history; it marks nothing; its `payload` is an object and its sender `from`, which the block reads too). `worker-read` text blocks do not hold the findings — do not rely on them.
- A worker `question` you can answer from the issue or docs: `orca orchestration reply --id <message_id> --body "<answer>" --json`. One you cannot → block (SKILL step 9; a task under the autopilot of an MVP goes through references/autopilot.md first — Fable may answer it).
- Every worker that may get a next round starts with `--keep-open` (step 3, the reviewer, a hand-off, a retry): Orca keeps its chat or terminal until `worker-release` in the clean-up. Without it Orca closes the worker about 2 minutes after its report, and a follow-up is refused (`session_caller_not_live`). A follow-up with `--terminal` keeps it open.
- Never type into a worker terminal (it becomes `user_takeover` and leaves Orca's control).

## Reviewer (SKILL step 4)

```bash
orca orchestration worker-start --spec-file "$S/task-review-r<k>.md" --task-title "Review #<N> r<k>" \
  --worktree id:<W> --agent codex --keep-open --full --json > "$S/r<k>.json"; e=$?; echo "worker-start-exit=$e"
jq -nc --argjson e "$e" -f "$S/start.jq" "$S/r<k>.json"
```

Keep dispatch `D2` and handle `H2`. The reviewer writes `$S/review-r<k>.md` and `$S/review-r<k>.json` (SKILL step 4); a follow-up for a missing or corrected `review-r<k>.json` goes to `H2` as below and is not a round. Codex runs with its sandbox disabled, so read-only is only a request: check `git -C <path> status --porcelain` and `HEAD` after every review.

### A worker that never started

- After a Codex worker-start, and after any start that is `typed-in`, the first wait uses `--timeout-ms 180000`.
- On timeout, with no message from that worker, run this block on the receipt that started it (it starts and stops nothing; it reads the receipt as if the start exited 0: every `ready` one, `not-kept-open` too, is a start Orca saw):

  ```bash
  R="$S/<receipt>.json"; A="<codex or claude>"
  j="$(jq -nc --argjson e 0 -f "$S/start.jq" "$R")" && k="$(jq -r .start <<<"$j")" || { echo "ERROR: $R is no receipt of worker-start"; exit 1; }
  [ "$k" != started ] || { echo "WAIT: Orca saw its turn start"; exit 0; }
  P="$(jq -r '.W // "" | split("::") | .[1:] | join("::")' <<<"$j")" D="$(jq -r '.dispatchId // empty' <<<"$j")" H="$(jq -r '.H // empty' <<<"$j")"
  r="$(orca worktree ps --agent-wait --json)" && s="$(jq -er --arg p "$P" --arg a "$A" 'if .ok == true and .result.truncated != true and .result.hostScope.omittedHostIds == []
      and (.result.worktrees | type) == "array" then [.result.worktrees[] | select(.path == $p) | .agents[]? | select(.agentType == $a)]
      | if any(.state == "working") then "working" elif length == 0 then "not working: no row"
        else "not working: " + (map(.state + (if .agentWait then " \(.agentWait | tojson)" else "" end)) | join(", ")) end
      else error("not ok or incomplete") end' <<<"${r:-null}")" || { echo "ERROR: orca worktree ps failed or incomplete: ${r:0:400}"; exit 1; }
  [ "$s" != working ] || { echo "WAIT: it works now"; exit 0; }
  if [ "$k" = typed-in ] && [[ "$H" == term_* ]]; then
    v="$(orca terminal read --terminal "$H" --screen --json)"; e=$?
    g="$(jq -er --argjson e "$e" 'if .ok == true and $e == 0 and (.result.terminal.tail | type) == "array" then .result.terminal.source // "no source"
        elif .ok == false and (.error.code | IN("terminal_handle_stale", "terminal_gone", "terminal_not_found")) then "gone (\(.error.code))"
        else error("not ok or incomplete") end' <<<"${v:-null}")" || { echo "ERROR: orca terminal read failed or incomplete (exit $e): ${v:0:400}"; exit 1; }
    t="$(jq -r 'select(.ok == true) | .result.terminal.tail[]' <<<"$v" | tail -n 15)"; s="$s; its terminal: $g"
    if [ "$g" = screen ] && grep -qF '[Pasted Content' <<<"$t" && grep -qF 'tab to queue message' <<<"$t" && ! grep -qF 'Working (' <<<"$t"; then
      echo "RETRY: the task sits unsubmitted in the input of $H"; exit 4; fi
  fi
  if [ -n "$D" ]; then w="$(orca orchestration worker-show --dispatch "$D" --json)"; e=$?
    jq -ce --argjson e "$e" 'if .ok == true and $e == 0 and (.result.state | type) == "string" then .result
      elif .ok == false and .error.code == "dispatch_not_found" then {gone: .error.code, message: .error.message} else error("not ok or incomplete") end' <<<"${w:-null}" \
      || { echo "ERROR: orca orchestration worker-show failed or incomplete (exit $e): ${w:0:400}"; exit 1; }
  else jq -r '.err.message // empty' <<<"$j"; fi
  echo "RECOVER: Orca took the task and has not seen it start ($s): never resend it"; exit 3
  ```

  - exit 0 `WAIT` — Orca saw its turn start, or it works now: wait again with the normal timeout.
  - exit 3 `RECOVER` — Orca took the task in and has not seen it start (`typed-in`), or its receipt says no more (`unknown`, an answer naming `not_kept_open` alone); `done`, `waiting`, `blocked` or no row prove nothing more — a turn that ended, a prompt for a human. Never resend it and never count it as a failed attempt. The block printed Orca's view of the dispatch (`worker-show`: its `state`, `stage`, `liveness`, `terminalState` and `next`, Orca's own next step for it; without a dispatch in the receipt, its error message, which names it) and what it found gone: the worker's terminal (`its terminal: gone (terminal_handle_stale)`, also `terminal_gone` or `terminal_not_found`) or the dispatch itself (`{"gone":"dispatch_not_found",…}`). Load the recovery reference and do what it says for that dispatch — a worker Orca reports gone goes to «A terminal that no longer takes a task» —, then wait again with the normal timeout.
  - exit 4 `RETRY` — only a `typed-in` worker in a terminal (its handle a `term_…`; a chat has no screen) whose screen, as Orca rendered it (`source` `screen`; accumulated output is no proof), proves its task sits unsubmitted in the input — `[Pasted Content …]` with `tab to queue message` and no `Working (` line, so no agent ever got it: `orca orchestration worker-stop --dispatch <D> --json`, and only when it answers `ok` true (otherwise an error, as exit 1), `orca orchestration worker-start --task <its task id> --retry-of <D> --worktree id:<W> --agent <codex or claude> --keep-open --full --json > "$S/<receipt>.json"` and the projection. The spec is reused, the new handle comes from the receipt, and this counts toward the 3 attempts.
  - exit 1 — an error of `ps`, of the screen read or of `worker-show` (a non-zero exit, no answer, `ok` not true, an answer without its fields), never a proof and never a `RECOVER`: «Agents' state».
- A worker-start that fails at `agent_readiness` with «agent-update-prompt» means Codex wants to update itself: block with «Codex ждёт обновления: обновите его (codex update) и снимите метку».
- Never wait for a worker with `orca terminal wait`, and never take its state from its screen (but for the proof of `RETRY` above) or from `worker-show` liveness: «Agents' state» says whether it works.

## Follow-ups to the same agent (fixes, rebase, re-review)

```bash
orca orchestration worker-start --spec-file "$S/task-fix-r<k>.md" --task-title "Fix #<N> r<k>" \
  --terminal <H1> --worktree id:<W> --full --json > "$S/f<k>.json"; e=$?; echo "worker-start-exit=$e"; jq -nc --argjson e "$e" -f "$S/start.jq" "$S/f<k>.json"
orca orchestration worker-start --spec-file "$S/task-review-r<k+1>.md" --task-title "Review #<N> r<k+1>" \
  --terminal <H2> --worktree id:<W> --full --json > "$S/r<k+1>.json"; e=$?; echo "worker-start-exit=$e"; jq -nc --argjson e "$e" -f "$S/start.jq" "$S/r<k+1>.json"
```

`--terminal` reuses the agent with its conversation — a kept-open worker stays kept open; `--worktree` must name `W` (`current` would mean the coordinator's checkout). `--model` / `--effort` cannot be combined with `--terminal`.

### A terminal that no longer takes a task

Orca may refuse a follow-up to a worker whose agent is alive — `agent_unconfigured` after the first task of a terminal is common in real runs —, the terminal may be gone, or its chat closed (`session_caller_not_live`: Orca closes a worker started without `--keep-open` about 2 minutes after its report, and a chat can be closed by hand). Then the same role continues with a new agent in the same worktree; this is not a failed attempt and not a new round:

```bash
orca orchestration worker-start --spec-file "$S/task-handoff-r<k>.md" --task-title "Fix #<N> r<k> (new terminal)" \
  --worktree id:<W> --agent claude --keep-open --full --json > "$S/<receipt>.json"; e=$?; echo "worker-start-exit=$e"; jq -nc --argjson e "$e" -f "$S/start.jq" "$S/<receipt>.json"
```

The hand-off text gives everything the old conversation held: the original task text, every report of the role so far (`impl-r*.md` or `review-r*.md`), the reviewer findings and answers, the tested and reviewed SHAs, and the current request; plus «You continue another agent's work in this worktree: read `git status` and `git log origin/<base>..HEAD` before anything else». Post `🤖 … (терминал прежнего исполнителя не принял задачу — продолжает новый агент в той же worktree)` and keep the new handle as `H1` (`H2` for a Codex reviewer, `--agent codex`).

### A worker that is gone

After an Orca or machine restart the implementer may be gone (`terminal_missing`, `terminal_handle_stale` for `H1`), possibly with work it never committed. Before a new implementer starts in the same worktree, save that work: `"$Q" salvage <N>` (it writes the uncommitted changes, untracked files and unpushed commits of the issue's worktrees under `<cache>/issue-<N>/salvage-<time>/` and removes nothing). The new implementer starts as above with the hand-off text and «the uncommitted changes in this worktree are an unverified draft of the previous agent: check and test them, commit what is right, drop the rest; the salvage copy is in `<dir>`». Post one comment with the salvage directory and what the worktree held (names only).

## Approved mock-up (SKILL steps 3, 4 and 7)

Only for a task with the section «Утверждённый макет» (SKILL, «Rules for the coordinator»): a public Orca artifact the owner approved before the task was enqueued. Orca's artifact commands run as `"$O"`, `O="${ORCA_CLI_COMMAND:-orca-ide}"` — never a bare `orca`: on Linux outside an Orca terminal that is GNOME's screen reader. `artifacts list` pages the artifacts of the owner's Orca account (`result.artifacts[]`: `artifact.slug` — the id —, `artifact.expiresAt`, `artifact.deletedAt`, `shareUrl` — the link; `result.nextCursor` while there is a next page, for `--cursor`). `artifacts delete <id>` deletes any artifact of the account — no file, no edit token needed —, so the block deletes only the artifact whose id **and** link are the task's.

The block — `A=check` before step 3 and before every review round, `A=delete` right after the merge (SKILL step 7); `<id>` and `<link>` from the section (`- id:`, `- Ссылка:`). It runs as written with and without `set -euo pipefail`: every answer of Orca and every jq is checked on its own, and an answer counts only as exactly one JSON object of the expected shape (jq 1.6 reads an answer of blanks as no value at all):

```bash
O="${ORCA_CLI_COMMAND:-orca-ide}"; A="<check or delete>"; ID="<id>"; L="<link>"; f=""; c=""; n=0
case "$A" in check | delete) ;; *) echo "ERROR: A is neither check nor delete"; exit 1 ;; esac
while :; do
  n=$((n + 1)); [ "$n" -le 100 ] || { echo "ERROR: Orca's list of artifacts gave more than 100 pages"; exit 1; }
  e=0; r="$("$O" artifacts list ${c:+--cursor "$c"} --json)" || e=$?
  [ "$e" = 0 ] || { echo "ERROR: Orca's list of artifacts failed (exit $e): ${r:0:400}"; exit 1; }
  p="$(jq -sce --arg id "$ID" 'if length == 1 and (.[0] | type) == "object" and .[0].ok == true and (.[0].result.artifacts | type) == "array"
    then .[0].result | {c: (.nextCursor | if . == null then "" elif type == "string" and . != "" then . else error("cursor") end),
      a: [.artifacts[] | select(.artifact.slug == $id and .artifact.deletedAt == null)]} else error("no list") end' <<<"$r")" \
    || { echo "ERROR: Orca's list of artifacts is not one answer with a list: ${r:0:400}"; exit 1; }
  a="$(jq -c '.a[]' <<<"$p")" && c="$(jq -r '.c' <<<"$p")" || { echo "ERROR: jq failed on a page of artifacts"; exit 1; }
  f+="$a"$'\n'; [ -n "$c" ] || break; done
s="$(jq -rse --arg l "$L" 'def instant: if type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\\.[0-9]+)?Z$")
    then (.[0:19] + "Z") as $s | ($s | fromdateiso8601) as $t | if ($t | todate) == $s
      then $t + (.[19:] | rtrimstr("Z") | if . == "" then 0 else "0" + . | tonumber end) else error("no date") end
    else error("no date") end;
  if length == 0 then "missing: no artifact of the Orca account has this id"
  elif any(.[]; .shareUrl == $l) | not then "other link: the artifact of this id has another link than the task names"
  else (first(.[] | select(.shareUrl == $l)) | .artifact.expiresAt) as $x | if $x == null then "present: no expiry"
    elif ($x | instant) > now then "present: expires \($x)" else "expired: its link expired \($x)" end end' <<<"$f")" \
  || { echo "ERROR: the artifact $ID cannot be read (an expiry that is no date, or jq failed)"; exit 1; }
case "$A:$s" in
  check:present*) echo "PRESENT: $ID — $s"; exit 0 ;;
  check:*) echo "NOT AVAILABLE: $ID — $s"; exit 4 ;;
  delete:missing* | delete:other*) echo "NOT DELETED: $ID — $s"; exit 4 ;;
esac
e=0; d="$("$O" artifacts delete "$ID" --json)" || e=$?
k="$(jq -sre 'if length == 1 and (.[0] | type) == "object" and .[0].ok == true and .[0].result.deleted == true then "deleted"
  elif length == 1 and (.[0] | type) == "object" and .[0].ok == false then "refused" else "unconfirmed" end' <<<"$d")" || k=unconfirmed
case "$e:$k" in
  0:deleted) echo "DELETED: $ID"; exit 0 ;;
  *:refused) echo "NOT DELETED: $ID — Orca refused the delete (exit $e): ${d:0:400}"; exit 2 ;;
  *) echo "ERROR: Orca's delete of $ID is not confirmed (exit $e): ${d:0:400}"; exit 1 ;;
esac
```

- `A=check`: exit 0 `PRESENT` — the artifact of the id has the task's link and its link has not expired (`expiresAt` a real date, later than now to the fraction of a second, or none): go on. Exit 4 `NOT AVAILABLE` — no artifact of the account has the id, the artifact of the id has another link, or its link has expired: block (SKILL step 3). Exit 1 `ERROR` — Orca failed or did not answer with exactly one list (a page that fails is never the end of the list), a jq failed, or an expiry that is no date: run it again; failing again, block (SKILL step 9) with the error.
- `A=delete`: exit 0 `DELETED` — Orca confirmed it (`ok` true, `deleted` true, exit 0). Exit 4 `NOT DELETED` — no artifact of the account has the id, or it has another link: nothing is deleted. Exit 2 `NOT DELETED` — Orca refused the delete (one answer with `ok` false). Exit 1 `ERROR` — the list failed as above, or Orca's delete gave no confirmation (no answer, not one JSON object, `ok` true without `deleted`, a non-zero exit): run it once more; failing again, as exit 2. Anything but `DELETED` deletes nothing more, never undoes the merge and blocks nothing (SKILL step 7).

### How to open the link

The owner saw the mock-up at its link, as Orca shows it: Orca's frame page (a bar with the title, «Expires in …» and «Report») with the file of the mock-up in a sandboxed iframe of another origin. Reading the link without a browser (curl, a fetch tool) gives only the frame page, never the mock-up. Copy this text into both task texts (SKILL steps 3 and 4), `<link>` replaced by the link of the section — the way checked on a real publication with Orca 1.4.261, by a Claude implementer and by Codex:

```text
Open the approved mock-up in Orca's built-in browser: it shows the page the owner saw. Reading the link without a browser (curl, a fetch tool) gives only Orca's frame page, without the mock-up. The Orca CLI is O="${ORCA_CLI_COMMAND:-orca-ide}" (never a bare orca); run each command on its own:
1. "$O" tab create --url "<link>" --json — result.browserPageId is your page <P>; then "$O" wait --page <P> --load load --json.
2. "$O" screenshot --page <P> --json and look at the PNG it names: the mock-up as the owner saw it, inside Orca's frame. snapshot and exec read of this page show only the frame.
3. "$O" eval --page <P> --expression "document.querySelector('iframe').src" --json — result.result is the address of the mock-up's own file (the same bytes the frame shows); "$O" goto --page <P> --url "<that address>" --json opens it alone in your tab. Read it with "$O" exec --page <P> --command read --json or "$O" snapshot --page <P>, click through its states ("$O" click --page <P> --element <ref> --json), and look at it with "$O" screenshot --page <P> --json at the widths it shows: "$O" viewport --page <P> --width 390 --height 844 --mobile --json, "$O" viewport --page <P> --width 1440 --height 900 --json (a goto or reload resets it).
4. When done: "$O" tab close --page <P> --json. Never touch another tab.
If it does not open (an error of Orca, the page gone), say so in your report with Orca's answer; never guess the mock-up.
```

## Clean up (SKILL step 8, and step 9 when blocking)

Every worker was kept open: release the latest dispatch of each — the implementer's and the reviewer's, and of a worker a hand-off replaced (a release of an earlier dispatch of the same worker answers `retained`: bookkeeping):

```bash
x="$(orca orchestration worker-release --dispatch <latest implementer dispatch> --json)" && jq -ce 'if (.ok | type) == "boolean" then {ok, r: .result} else error("no answer") end' <<<"${x:-null}" || echo "ERROR: orca orchestration worker-release failed: ${x:0:400}"
x="$(orca orchestration worker-release --dispatch <latest reviewer dispatch> --json)" && jq -ce 'if (.ok | type) == "boolean" then {ok, r: .result} else error("no answer") end' <<<"${x:-null}" || echo "ERROR: orca orchestration worker-release failed: ${x:0:400}"
n="$(orca orchestration worker-list --run <run id> --terminal-state reclaimable --json)" && jq -r 'if .ok == true and (.result.workers | type) == "array" then .result.workers | length else "ERROR" end' <<<"${n:-null}" || echo ERROR   # must print 0
x="$(orca worktree rm --worktree id:<W> --run-hooks --json)"; e=$?; jq -ce --argjson e "$e" 'if (.ok | type) == "boolean" then {ok, exit: $e, err: .error} else error("no answer") end' <<<"${x:-null}" || echo "ERROR: orca worktree rm gave no answer (exit $e)"
```

Each line prints Orca's answer, or `ERROR` with what Orca said: a release is done only on `ok` true, the count must print `0` (`ERROR` is never read as «0»), and the worktree is removed only on `ok` true with exit 0; run a line that does not do so again, then follow the recovery reference. Then `worktree_cleanup` of the config (SKILL step 8). Remove every worktree a failed start left behind the same way (`orca worktree rm --worktree id:<W0> --run-hooks`), and a predecessor's by its path, only after `"$Q" salvage` succeeded and SKILL step 1 verified it or found nothing to keep (`orca worktree rm --worktree path:<path> --run-hooks --json`, plus `--force` when it has uncommitted files — they are in the salvage). Workers Orca keeps `retained` with `user_requested`, `external_terminal` or `user_takeover` (the `reason` of a release's answer; `worker-list` shows only their `terminalState`) are expected bookkeeping once the worktree is removed; do not act on them. `--run-hooks` runs the `orca.yaml` archive hook of the project; `orca worktree rm` without it skips the hook.

## Scheduler

An Orca automation starts a fresh coordinator in the main checkout on the config's `automation.trigger` when the queue has work. `agent-queue init` creates it with this command, from `templates/orca-automation.txt` with the project's values — disabled while the test recorder is missing, enabled by a repeated init once it is there — together with the driver's automation of the autopilot and the watchdog timer; `agent-queue doctor` checks it:

```bash
orca automations create --name "<automation.name>" --trigger "<automation.trigger>" --provider claude \
  --workspace path:<main checkout> --workspace-mode existing --fresh-session --enabled \
  --precheck '"$HOME/.local/bin/agent-queue" has-work' \
  --prompt "Ты координатор очереди агентов. Выполни навык agent-queue для следующего issue из очереди."
```

Inspect with `orca automations list --json` and `orca automations runs --id <id> --json`, disable with `orca automations edit <id> --disabled`. `orca automations run <id>` skips the precheck and starts a paid coordinator even on an empty queue; to start one now: `"$HOME/.local/bin/agent-queue" has-work && orca automations run <id>`.

The watchdog that notices a queue standing still is part of the kit: README of agent-queue-kit, «Сторож».
