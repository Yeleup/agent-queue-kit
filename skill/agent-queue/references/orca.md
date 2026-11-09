# Orca adapter

Roles: **implementer — Claude**, **reviewer — Codex**. Coordinator id: `orca:$ORCA_TERMINAL_HANDLE`.

You are an Orca orchestration coordinator. After a successful `claim`, load Orca's compact rules and follow them: `orca skills get orchestration` (about 200 lines — read all of it; never pipe it through `head`, never load `--full`). When a worker-start fails, a worker looks stuck or a release is uncertain, load `orca skills get orchestration --reference recovery-and-cleanup`. Every command below takes `--json`; read ids from the receipts, never guess them. Keep receipts, task texts, PR and comment bodies and worker report files in your own directory `S` and pass texts with `--spec "$(cat "$S/<file>")"`:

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

## Live predecessor (SKILL step 1)

Agent terminals of this issue other than yours — in the main checkout and in the issue's worktrees of this clone — and the issue's Runs:

```bash
M="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
W="$(git -C "$M" worktree list --porcelain | sed -n 's/^worktree //p' | grep -E '/agent-issue-<N>(-[0-9]+)?$' | jq -Rsc 'split("\n") | map(select(. != ""))')"
orca terminal list --json | jq -c --arg m "$M" --arg me "$ORCA_TERMINAL_HANDLE" --argjson w "$W" \
  '.result.terminals[] | select(.handle != $me and .agentIdentity != null and (.worktreePath == $m or (.worktreePath | IN($w[]))))
   | {handle, agent: .agentIdentity, where: (if .worktreePath == $m then "main" else (.worktreePath | split("/") | last) end), title}'
c=""; while :; do r="$(orca orchestration run-list --limit 100 ${c:+--cursor "$c"} --json)" || exit $?
  jq -e '.ok == true and (.result.runs | type) == "array"' <<<"$r" >/dev/null || exit 1
  jq -c '.result.runs[] | select(.objective | startswith("Issue <repo>#<N>:") or startswith("Issue #<N>:")) | {id, objective, coordinator_handle, created_at}' <<<"$r" || exit 1
  c="$(jq -r '.result.nextCursor // empty' <<<"$r")"; [ -n "$c" ] || break; done
```

`run-list` pages, newest first: the loop follows `nextCursor` to the end, so an old Run of a resumed issue is found too. A non-zero exit means a page failed, not that the list ended: run it again, and never confirm a takeover from an incomplete search.

- Only worktrees of this clone count: `git worktree list --porcelain` of the main checkout, a path ending in `agent-issue-<N>` or `agent-issue-<N>-<k>`. A worktree of another project with the same issue number means nothing.
- `run-list` holds the Runs of every project. A Run `Issue <repo>#<N>:` is this issue's (the title after it may have changed). A Run `Issue #<N>:` comes from a project copy of the queue before its switch to the kit, and any project's issue #<N> has that objective: it is this issue's only when its task specs link this repository's issue: `orca orchestration task-list --run <run> --json | jq '.result.tasks[] | {task_title, status, spec, result}'` (the review report of round k is also in the spec of the next «Fix» task).
- A `main` terminal is a coordinator of this issue when its handle is in `events` of `"$Q" owner` or is the `coordinator_handle` of one of these Runs, or when its output names the issue: `orca terminal read --terminal <h> --limit 2000 --json | jq -r '.result.terminal.tail[]' | grep -E 'agent[-/]issue-<N>([^0-9]|$)|Issue (<repo>)?#<N>:'`. After an Orca restart a resumed coordinator has a new handle: the one in its claim may be gone while it lives on under another. Titles are generic; they do not name the issue.
- Working or idle — Claude: `orca terminal wait --terminal <h> --for tui-idle --timeout-ms 5000 --json` gives `ok:true` when idle, error `timeout` while it works, `terminal_handle_stale` when it is gone. Codex: `orca terminal read --terminal <h> --screen --json | jq -r '.result.terminal.tail[]' | grep -qE 'esc to interrupt|Working \(' && echo working || echo idle`.
- The predecessor is alive only while a coordinator of this issue works. An idle one — finished, or resumed after a restart and never woken — is not: should it wake up, its ownership check stops it. Run and Dispatch state proves nothing either way: after a restart the old Run's mailbox is `consumer_fenced` and its workers `identity_unproven`.
- Before `salvage` (SKILL step 1, takeover 1) every Claude terminal in the issue's worktrees must be idle: `orca terminal wait --terminal <h> --for tui-idle --timeout-ms 540000 --json` until `ok:true` (a timeout is a checkpoint; keep the 2-hour comment rule). One still working after 60 minutes: block (SKILL step 9) with «В `<worktree>` без координатора работает агент `<h>`: остановите его или напишите, что делать». Codex terminals there are reviewers: read-only, they do not hold the takeover.
- Release the predecessor's workers (takeover 2): `worker-release --dispatch <dispatchId> --json` for every row of `orca orchestration worker-list --run <its run> --json` that is not released; `retained` with `identity_unproven` after a restart is bookkeeping.

## Implementer (SKILL step 3)

```bash
orca orchestration worker-start --spec "<implementer task>" --task-title "Implement #<N>" \
  --worktree new-top-level --base-branch origin/<base> --name agent-issue-<N> --agent claude --setup run --timeout-ms 300000 --json > "$S/w1.json"; echo "worker-start-exit=$?"
jq -c '{ok, err: (.error | if . then {code, message: .message[0:400], next: .data.nextSteps} else null end)} + ((.result // {}) | {state, failedStage, lastError, recovery, runId, taskId, dispatchId, stage, turnStart, setup: .setup.state, W: (first(.effects[]? | select(.kind=="worktree") | .id) // null), H: (first(.effects[]? | select(.kind=="terminal" and .role=="agent") | .id) // null), residual: .residualResources})' "$S/w1.json"
```

Use this projection for every start (implementer, reviewer, follow-ups, retries). A start succeeded only when `worker-start-exit=0` and `state` is `ready`; `failed` and `outcome_unknown` also carry a `dispatchId`. `ok:false` means the call was rejected before any attempt: read `err.code` and follow `err.next`; fix the arguments — it is not a failed attempt. After `runtime_timeout` the start may have happened: repeat only with the `--retry-request` it names, never as a new start.

- Keep: task id, dispatch id `D1`, worktree id `W`, agent terminal handle `H1`. `W` is `<repo-id>::<absolute path>`: pass it whole as `--worktree id:<W>`; the path is `${W#*::}`. Orca may add a suffix to the name (`agent-issue-17-2`), so always take the path from the receipt. Other paths: worker-list `.result.workers[]` / `.result.counts`; terminal tail `.result.terminal.tail[]`.
- `new-top-level --base-branch origin/<base>` creates a fresh worktree from `origin/<base>` and runs the `orca.yaml` setup of the project before the agent starts (what it prepares is in `task-rules.md`). Never place a worker with `--worktree current`: that is the coordinator's own checkout.
- A failed start: read `failedStage` / `residual` and follow the recovery-and-cleanup reference. Take `W0` from the failed receipt and release its terminal (`worker-release --dispatch <D>`). If its setup succeeded, retry into it: `--task <task id> --retry-of <D> --worktree id:<W0> --agent claude` (existing worktrees never rerun setup, and creation flags are rejected there). If setup failed, `orca worktree rm --worktree id:<W0> --run-hooks --json` first, then retry with `new-top-level`. Every worktree a failed start left behind is removed in the clean-up. At most 3 attempts per task, then block.

## Waiting

Run `worker-start` and the wait in separate tool calls (or gate the wait with `d=$(jq -er 'select(.result.state == "ready") | .result.dispatchId' "$S/<receipt>.json") &&`). The standard wait — keepalive lines go to stderr, errors come as JSON on stdout:

```bash
orca orchestration check --wait --types "worker_done,escalation,question" --timeout-ms 540000 --json 2>/dev/null \
  | jq -c '{ok, err: .error, del: .result.deliveryId, timedOut: .result.timedOut, m: [.result.messages[]? | {id, type, from: .from_handle, subject, body, p: (.payload | fromjson? // .payload)}]}'
orca orchestration reply --id <message_id> --body "<answer>" --json   # questions you can answer from the issue/docs
orca orchestration check --ack <delivery_id> --json
```

- A timeout or empty result is a checkpoint, not a failure: wait again. Keep `--timeout-ms` ≤ 540000 (a shell call is limited to 10 minutes). Never use a bare `sleep`.
- `consumer_fenced` or `terminal_handle_stale` from a wait means Orca restarted under you: you were resumed. Run the ownership check (SKILL «Rules») first; only if you still lead the task, `orca orchestration run-use --id <run> --json` and wait again. Workers of the old Run may be gone (`failed` with `terminal_missing`): see «A worker that is gone» below.
- A `worker_done` belongs to the dispatch you wait for when `p.dispatchId` equals it; `p.outcome` must be `succeeded`.
- A reviewer `worker_done` (`p.dispatchId` is `D2`): run `review-check` on its `review-r<k>.json` first (SKILL step 4); exit 0 makes it the reviewer's own report. Only when the file is missing (exit 3): with a verdict in the text (`approve`, `changes` or `head-mismatch`) it is the reviewer's own report; without one it is the review only when it names the expected HEAD SHA and the summary of `<tests.full>`. A report with neither a file nor a verdict nor both markers may come from a sub-agent of Codex: check the reviewer at once in two separate tool calls, `orca terminal read --terminal <H2> --screen --json | jq -r '.result.terminal.tail[]' | grep -qE 'esc to interrupt|Working \(' && echo busy || echo idle` (the default stream read shows only fragments of Codex's status line). Keep waiting while either read says `busy`; the reviewer's own report then arrives with the subject `Rejected worker_done: …` and `p._orcaLifecycleRejection.code == "dispatch_capability_invalid"`, and the text after `Original body:` is the review. If Codex is idle, send one follow-up on `H2` asking for the full report.
- A `Rejected worker_done` for a dispatch whose report you already accepted is a duplicate: ack it, act on nothing.
- To re-read a report you already acked: `orca orchestration check --all --types worker_done --json` (mailbox history; it marks nothing read). `worker-read` text blocks do not hold the findings — do not rely on them.
- A worker question you cannot answer from the issue or docs → block (SKILL step 9; a task under the autopilot of an MVP goes through references/autopilot.md first — Fable may answer it).
- After an implementer or reviewer finishes, keep its terminal for the next round: `orca orchestration worker-retain --dispatch <id> --json`.
- Never type into a worker terminal (it becomes `user_takeover` and leaves Orca's control).

## Reviewer (SKILL step 4)

```bash
orca orchestration worker-start --spec "<read-only review task>" --task-title "Review #<N> r<k>" \
  --worktree id:<W> --agent codex --json > "$S/r1.json"; echo "worker-start-exit=$?"
```

Keep dispatch `D2` and terminal `H2`. The reviewer writes `$S/review-r<k>.md` and `$S/review-r<k>.json` (SKILL step 4); a follow-up for a missing or corrected `review-r<k>.json` goes to `H2` as below and is not a round. Codex runs with its sandbox disabled, so read-only is only a request: check `git -C <path> status --porcelain` and `HEAD` after every review.

### Codex reviewer that never started

- After a Codex worker-start, the first wait uses `--timeout-ms 180000`.
- On timeout: `orca terminal read --terminal <H2> --screen --json | jq -r '.result.terminal.tail[]' | tail -15`. `[Pasted Content …]` with `tab to queue message` and no `Working (` line proves the task was never submitted: `orca orchestration worker-stop --dispatch <D2> --json`, then `orca orchestration worker-start --task <review task id> --retry-of <D2> --worktree id:<W> --agent codex --json`. The spec is reused, the new terminal handle comes from the receipt, and this counts toward the 3 attempts. Otherwise wait again with the normal timeout.
- A worker-start that fails at `agent_readiness` with «agent-update-prompt» means Codex wants to update itself: block with «Codex ждёт обновления: обновите его (codex update) и снимите метку».
- Codex liveness normally reads `unverifiable: missing_status`: that is neither proof of work nor proof of a stall. Never use `terminal wait --for tui-idle` on Codex.

## Follow-ups to the same agent (fixes, rebase, re-review)

```bash
orca orchestration worker-start --spec "<findings / rebase instructions>" --task-title "Fix #<N> r<k>" \
  --terminal <H1> --worktree id:<W> --json
orca orchestration worker-start --spec "<re-review task>" --task-title "Review #<N> r<k+1>" \
  --terminal <H2> --worktree id:<W> --json
```

`--terminal` reuses the agent with its conversation; `--worktree` must name `W` (`current` would mean the coordinator's checkout). `--model` / `--effort` cannot be combined with `--terminal`.

### A terminal that no longer takes a task

Orca may refuse a follow-up to a terminal whose agent is alive — `agent_unconfigured` after the first task of a terminal is common in real runs — or the terminal may be gone. Then the same role continues with a new agent in the same worktree; this is not a failed attempt and not a new round:

```bash
orca orchestration worker-start --spec "$(cat "$S/<handoff>.md")" --task-title "Fix #<N> r<k> (new terminal)" \
  --worktree id:<W> --agent claude --json > "$S/<receipt>.json"; echo "worker-start-exit=$?"
```

The hand-off text gives everything the old conversation held: the original task text, every report of the role so far (`impl-r*.md` or `review-r*.md`), the reviewer findings and answers, the tested and reviewed SHAs, and the current request; plus «You continue another agent's work in this worktree: read `git status` and `git log origin/<base>..HEAD` before anything else». Post `🤖 … (терминал прежнего исполнителя не принял задачу — продолжает новый агент в той же worktree)` and keep the new handle as `H1` (`H2` for a Codex reviewer, `--agent codex`).

### A worker that is gone

After an Orca or machine restart the implementer may be gone (`terminal_missing`, `terminal_handle_stale` for `H1`), possibly with work it never committed. Before a new implementer starts in the same worktree, save that work: `"$Q" salvage <N>` (it writes the uncommitted changes, untracked files and unpushed commits of the issue's worktrees under `<cache>/issue-<N>/salvage-<time>/` and removes nothing). The new implementer starts as above with the hand-off text and «the uncommitted changes in this worktree are an unverified draft of the previous agent: check and test them, commit what is right, drop the rest; the salvage copy is in `<dir>`». Post one comment with the salvage directory and what the worktree held (names only).

## Clean up (SKILL step 8, and step 9 when blocking)

```bash
orca orchestration worker-release --dispatch <latest implementer dispatch> --json | jq -c '{ok, r: .result}'
orca orchestration worker-release --dispatch <latest reviewer dispatch> --json | jq -c '{ok, r: .result}'
orca orchestration worker-list --run <run id> --terminal-state reclaimable --json | jq '.result.workers | length'   # must print 0
orca worktree rm --worktree id:<W> --run-hooks --json | jq -c '{ok, err: .error}'
```

Then `worktree_cleanup` of the config (SKILL step 8). Remove every worktree a failed start left behind the same way (`orca worktree rm --worktree id:<W0> --run-hooks`), and a predecessor's by its path, only after `"$Q" salvage` succeeded and SKILL step 1 verified it or found nothing to keep (`orca worktree rm --worktree path:<path> --run-hooks --json`, plus `--force` when it has uncommitted files — they are in the salvage). Rows `retained` with `user_requested`, `external_terminal` or `user_takeover` are expected bookkeeping once the worktree is removed; do not act on them. `--run-hooks` runs the `orca.yaml` archive hook of the project; `orca worktree rm` without it skips the hook.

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
