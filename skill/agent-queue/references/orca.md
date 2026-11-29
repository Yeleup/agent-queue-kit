# Orca adapter

You are the one agent of the task (SKILL.md), a Claude session in an Orca terminal; your id is `orca:$ORCA_TERMINAL_HANDLE`. You start no Orca worker and no other agent: Orca gives you the task's worktree, finds the issue's worktrees and the agents in them, shows the approved picture and runs the automation that starts you. Every command below takes `--json`; read ids and paths from Orca's answers, never guess them. When an `orca` command fails in a way this adapter does not name, load Orca's own rules: `orca skills get orca-cli` (read all of it; never pipe it through `head`). Keep your files — the points and the self-check, PR and comment bodies, Orca's answers — in your own directory `S`:

```bash
S="$("$HOME/.local/bin/agent-queue" config cache_dir)/issue-<N>/agent-<UTC time of your claim, e.g. 20261021T141900Z>" && mkdir -p -m 700 "$S" && echo "$S"
```

Run it in the main checkout `<M>`. Create it once and write its literal path into later commands (shell variables do not survive between tool calls). Never write into another entry of `issue-<N>/`: other `agent-*` and `coord-*` directories, `salvage-*` and the older loose files belong to a predecessor — read them, so a successor never overwrites history it has not read.

`<repo>` below is `repo` of the config (`owner/name`), `<base>` its `base_branch`, `<M>` the main checkout.

## Agents' state

Whether an agent works comes from Orca's agent status, never from a screen: `orca worktree ps --agent-wait --json` has a row for every worktree Orca knows (`.result.worktrees[]`, `path`) with its agents (`agents[]`, empty when none: `agentType`, `state`, `agentWait` — for a terminal, the verdict of `orca terminal show` —, `paneKey`, `displayName`). `state` is `working` while a turn runs, also while a command the agent put in the background runs; `blocked` or `waiting` while it is parked on a prompt only a human can answer; `done` a few seconds after the turn ends. Only `working` works: `blocked`, `waiting`, `done` and no row do not. A command that fails — a non-zero exit, `ok` not true, an answer that is not JSON, or an incomplete one: cut short (`truncated`: more rows than its page), leaving hosts out (`hostScope.omittedHostIds` not empty: their worktrees have no rows) or silent on the hosts it covers (no `hostScope`: Orca calls its coverage unverifiable) — is an error: never «not working», never «no agents». A block below that exits 1: run it again; failing again, Orca is broken — block (SKILL step 9) with its error.

## Live predecessor (SKILL step 1)

The agents of the queue run in Orca terminals of the main checkout — the automation starts them there, and a session that takes a task «сразу» is one too. The agent terminals there other than yours:

```bash
M="$(git rev-parse --path-format=absolute --git-common-dir)" && M="$(dirname -- "$M")" || { echo "ERROR: git rev-parse failed"; exit 1; }
t="$(orca terminal list --json)" && jq -e '.ok == true and (.result.terminals | type) == "array"' <<<"${t:-null}" >/dev/null \
  || { echo "ERROR: orca terminal list failed: ${t:0:400}"; exit 1; }
jq -c --arg m "$M" --arg me "$ORCA_TERMINAL_HANDLE" '.result.terminals[] | select(.handle != $me and .agentIdentity != null and .worktreePath == $m)
  | {handle, agent: .agentIdentity, pane: "\(.tabId):\(.leafId)", title}' <<<"$t" || exit 1
```

- A terminal there is an agent of this issue when its handle is in `events` of `"$Q" owner`, or when its output names the issue — this prints how many of its lines do: `t="$(orca terminal read --terminal <h> --limit 2000 --json)" && jq -er 'if .ok == true and (.result.terminal.tail | type) == "array" then [.result.terminal.tail[] | strings | select(test("agent[-/]issue-<N>([^0-9]|$)|Issue (<repo>)?#<N>:"))] | length else error("not ok") end' <<<"${t:-null}" || echo "ERROR: orca terminal read failed: ${t:0:400}"` (`ERROR` never means it does not: run it again). After an Orca restart a resumed agent has a new handle: the one in its claim may be gone while it lives on under another — its output still names the issue. Titles are generic; they do not name the issue.
- Working or idle of a Claude terminal in the main checkout: `orca terminal wait --terminal <h> --for tui-idle --timeout-ms 5000 --json` gives `ok:true` when idle, error `timeout` while it works, `terminal_handle_stale` when it is gone.
- The predecessor is alive only while an agent of this issue works. An idle one — finished, or resumed after a restart and never woken — is not: should it wake up, its ownership check stops it.
- The agents of the issue's worktrees: «The issue's worktrees» below. Before `salvage` (SKILL step 1, takeover 1) no agent may work in them: run that block with `T=500` until it exits 0 (exit 3: one still works when the call ends — a checkpoint; keep the 2-hour comment rule). One still working after 60 minutes: block (SKILL step 9) with «В `<worktree>` без координатора работает агент `<h>`: остановите его или напишите, что делать» (`<worktree>`: the last part of its `path`; `<h>`: its `agent` and `title`).

### The issue's worktrees

They are the worktrees of this clone (`git worktree list` of the main checkout, never the main checkout itself) that Orca links to the issue — `orca reference find` with the issue's full URL; the task's worktree is linked when it is created («Task worktree») — and, for worktrees made before that link, those whose path ends in `agent-issue-<N>` or `agent-issue-<N>-<k>`. A worktree of another clone or project means nothing, also one linked to an issue with the same number (`--worktree issue:<N>` would match it: never use it). The block prints each of them with its agents, then `writing: <n>` — how many agents work there; it waits up to `T` seconds (at most 500; `T=0` reads once) while one does. Exit 0: none works; 3: one still works; 1: an error, also a search Orca cut short (`truncated`):

```bash
M="$(git rev-parse --path-format=absolute --git-common-dir)" && M="$(dirname -- "$M")" || { echo "ERROR: git rev-parse failed"; exit 1; }; T=0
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
      "writing: \([$w[] | .agents[]? | select(.state == "working")] | length)" else error("not ok or incomplete") end' <<<"${r:-null}")" \
    || { echo "ERROR: orca worktree ps failed or incomplete: ${r:0:400}"; exit 1; }
  [ "${o##*$'\n'}" != "writing: 0" ] && [ $((SECONDS + 15)) -le "$end" ] || break; sleep 15; done
printf '%s\n' "$o"; [ "${o##*$'\n'}" = "writing: 0" ] || exit 3
```


## Task worktree (SKILL step 3)

Orca creates the worktree: from `origin/<base>`, named `agent-issue-<N>`, with the project's `orca.yaml` setup run before you work there (what it prepares is in `task-rules.md`), linked to the issue (`--reference`, so that a successor finds it by the issue) and with no parent (it is the task's, not this session's). Run it in the main checkout:

```bash
S="<S>"; e=0; w="$(orca worktree create --name agent-issue-<N> --base-branch origin/<base> --setup run \
  --reference "https://github.com/<repo>/issues/<N>" --no-parent --json)" || e=$?; printf '%s\n' "${w:-}" > "$S/worktree.json"
[ "$e" = 0 ] || { echo "ERROR: orca worktree create failed (exit $e): ${w:0:400}"; exit 1; }
L="$(git worktree list --porcelain)" || { echo "ERROR: git worktree list failed"; exit 1; }
W="$(jq -er --arg l "$L" 'if .ok == true then ($l | split("\n") | map(select(startswith("worktree ")) | .[9:]) | .[1:]) as $a
    | [.result | .. | strings | (if test("::/") then split("::") | .[1:] | join("::") else . end)
      | select(test("/agent-issue-<N>(-[0-9]+)?$") and IN($a[]))] | unique
    | if length == 1 then .[0] else error("no single worktree of this clone in the answer") end else error("not ok") end' <<<"${w:-null}")" \
  || { echo "ERROR: orca worktree create gave no worktree of this clone: ${w:0:400}"; exit 1; }
x="$(jq -r 'if (.result.setup | type) == "object" then "Orca did not run the setup (it handed it back)"
    elif (.result.warning // "" | tostring | test("\\S")) then "Orca warned: \(.result.warning | tostring)" else "" end' <<<"$w")" \
  || { echo "ERROR: jq failed on Orca's answer"; exit 1; }
[ -z "$x" ] || { echo "SETUP NOT RUN: $W — $x"; exit 4; }
echo "W=$W"
```

`W=<path>` — the task's worktree `<W>` (Orca may add a suffix to the name, `agent-issue-<N>-2`: always take the path from this answer); go on to its setup, below. Exit 4 `SETUP NOT RUN` — the worktree is there, but Orca did not run the project's setup in it or warned about it: remove it (`orca worktree rm --worktree path:<W> --run-hooks --json`) and run the block again. Exit 1 `ERROR` — Orca's exit, an answer without `ok` or without one worktree of this clone; read Orca's answer in `<S>/worktree.json`: a worktree it left is removed the same way before you run the block again. At most 3 attempts, then block (SKILL step 9) with Orca's answer.

### Setup of the worktree

Orca runs the `orca.yaml` setup of the new worktree in a terminal of that worktree and returns before it ends. No work is done in `<W>` before the setup ended with exit 0 — Orca's own test of a setup (`orca terminal wait --for exit`: `result.wait.exitCode`). The block waits for it up to `T` seconds (at most 500): exit 0 `SETUP DONE` — ended with 0, or the project's `orca.yaml` has no setup; 3 `SETUP RUNNING` — still running when the call ends: a checkpoint, run it again (keep the 2-hour comment rule); 4 `SETUP FAILED` — a non-zero exit, no setup terminal or more than one in `<W>`, or a terminal gone before Orca reported its exit (unconfirmed): remove the worktree and start again from «Task worktree» (the same 3 attempts); 1 — an error of Orca or of jq: run it again; failing again, block (SKILL step 9). Still running after 60 minutes: block with «Подготовка worktree `<W>` (orca.yaml setup) идёт больше часа».

```bash
W="<W>"; T=500
grep -qE '^[[:space:]]+setup:' "$W/orca.yaml" 2>/dev/null || { echo "SETUP DONE: $W — orca.yaml has no setup"; exit 0; }
t="$(orca terminal list --worktree "path:$W" --json)" || { echo "ERROR: orca terminal list failed: ${t:0:400}"; exit 1; }
H="$(jq -er --arg w "$W" 'if .ok == true and (.result.terminals | type) == "array"
    then [.result.terminals[] | select(.worktreePath == $w and .agentIdentity == null) | .handle | strings] | if length == 1 then .[0] else "none: \(length)" end
    else error("not ok") end' <<<"${t:-null}")" || { echo "ERROR: orca terminal list gave no list: ${t:0:400}"; exit 1; }
[[ "$H" != none:* ]] || { echo "SETUP FAILED: $W — ${H#none: } terminals of the setup in it, not one"; exit 4; }
end=$((SECONDS + T)); while :; do
  r="$(orca terminal wait --terminal "$H" --for exit --timeout-ms 30000 --json)"; e=$?
  s="$(jq -er --argjson e "$e" 'if .ok == true and $e == 0 and .result.wait.satisfied == true and (.result.wait.exitCode | type) == "number" then "exit \(.result.wait.exitCode)"
      elif .ok == false and .error.code == "timeout" then "running"
      elif .ok == false and (.error.code | IN("terminal_handle_stale", "terminal_gone", "terminal_not_found")) then "gone (\(.error.code))"
      else error("not ok or incomplete") end' <<<"${r:-null}")" || { echo "ERROR: orca terminal wait failed or incomplete (exit $e): ${r:0:400}"; exit 1; }
  [ "$s" = running ] && [ $((SECONDS + 30)) -le "$end" ] || break; done
case "$s" in
  "exit 0") echo "SETUP DONE: $W"; exit 0 ;;
  running) echo "SETUP RUNNING: $W"; exit 3 ;;
  *) echo "SETUP FAILED: $W — $s"; exit 4 ;;
esac
```

Then enter the worktree: the EnterWorktree tool of Claude Code with `path` `<W>` — it moves this session's working directory into `<W>`, so that your edits and commands are the worktree's. Without that tool (or when it refuses), stay where you are and run every command of the task as `cd -- "<W>" && …` and edit its files by their absolute paths under `<W>`. Either way the queue commands run in `<M>` (SKILL, Rules).

## Approved mock-up (SKILL steps 3 and 5)

An agent that loaded the skill of an earlier kit version (entry rule v7) looks for this heading: the section «Утверждённый макет» is checked by the block of «Approved picture» below, unchanged, and «How to open the link» there is the way to open it.

## Approved picture (SKILL steps 3 and 5)

Only for a task with the section «Утверждённая картина» in force — or «Утверждённый макет» of a task enqueued by the entry rule v7, checked the same way (SKILL, «Rules»; `picture` of `"$Q" self-check <N>`): a public Orca artifact the owner approved before the task was enqueued. You only check and view it: you never change or remove it, merged or not — whether its link goes or stays the owner decides in Orca's artifacts panel. Orca's artifact commands run as `"$O"`, `O="${ORCA_CLI_COMMAND:-orca-ide}"` — never a bare `orca`: on Linux outside an Orca terminal that is GNOME's screen reader. `artifacts list` pages the artifacts of the owner's Orca account (`result.artifacts[]`: `artifact.slug` — the id —, `artifact.expiresAt`, `artifact.deletedAt`, `shareUrl` — the link; `result.nextCursor` while there is a next page, for `--cursor`).

The block — before step 3 and before the self-check (step 5); `<id>` and `<link>` from the section (`id` and `link` of `picture`). It runs as written with and without `set -euo pipefail`: every answer of Orca and every jq is checked on its own, and an answer counts only as exactly one JSON object of the expected shape (jq 1.6 reads an answer of blanks as no value at all):

```bash
O="${ORCA_CLI_COMMAND:-orca-ide}"; ID="<id>"; L="<link>"; f=""; c=""; n=0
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
case "$s" in
  present*) echo "PRESENT: $ID — $s"; exit 0 ;;
  *) echo "NOT AVAILABLE: $ID — $s"; exit 4 ;;
esac
```

Exit 0 `PRESENT` — the artifact of the id has the task's link and its link has not expired (`expiresAt` a real date, later than now to the fraction of a second, or none): go on. Exit 4 `NOT AVAILABLE` — no artifact of the account has the id, the artifact of the id has another link, or its link has expired: block (SKILL step 3). Exit 1 `ERROR` — Orca failed or did not answer with exactly one list (a page that fails is never the end of the list), a jq failed, or an expiry that is no date: run it again; failing again, block (SKILL step 9) with the error.

### How to open the link

The owner saw the mock-up (or the picture) at its link, as Orca shows it: Orca's frame page (a bar with the title, «Expires in …» and «Report») with the file of the mock-up in a sandboxed iframe of another origin. Reading the link without a browser (curl, a fetch tool) gives only the frame page, never the mock-up. Open it this way (SKILL steps 3 and 5), `<link>` the link of the section, and for a section «Утверждённая картина» every «mock-up» read as «picture», and «your report» as the comment that blocks the task (SKILL step 9) — the way checked on a real publication with Orca 1.4.261, by a Claude agent and by Codex:

```text
Open the approved mock-up in Orca's built-in browser: it shows the page the owner saw. Reading the link without a browser (curl, a fetch tool) gives only Orca's frame page, without the mock-up. The Orca CLI is O="${ORCA_CLI_COMMAND:-orca-ide}" (never a bare orca); run each command on its own:
1. "$O" tab create --url "<link>" --json — result.browserPageId is your page <P>; then "$O" wait --page <P> --load load --json.
2. "$O" screenshot --page <P> --json and look at the PNG it names: the mock-up as the owner saw it, inside Orca's frame. snapshot and exec read of this page show only the frame.
3. "$O" eval --page <P> --expression "document.querySelector('iframe').src" --json — result.result is the address of the mock-up's own file (the same bytes the frame shows); "$O" goto --page <P> --url "<that address>" --json opens it alone in your tab. Read it with "$O" exec --page <P> --command read --json or "$O" snapshot --page <P>, click through its states ("$O" click --page <P> --element <ref> --json), and look at it with "$O" screenshot --page <P> --json at the widths it shows: "$O" viewport --page <P> --width 390 --height 844 --mobile --json, "$O" viewport --page <P> --width 1440 --height 900 --json (a goto or reload resets it).
4. When done: "$O" tab close --page <P> --json. Never touch another tab.
If it does not open (an error of Orca, the page gone), say so in your report with Orca's answer; never guess the mock-up.
```

## Clean up (SKILL step 8, and step 9 when blocking)

Leave the worktree first: the ExitWorktree tool with `action` `keep` (Orca removes it, with its archive hook — never ExitWorktree's `remove`); without EnterWorktree there is nothing to leave. Then, in the main checkout:

```bash
x="$(orca worktree rm --worktree path:<W> --run-hooks --json)"; e=$?; jq -ce --argjson e "$e" 'if (.ok | type) == "boolean" then {ok, exit: $e, err: .error} else error("no answer") end' <<<"${x:-null}" || echo "ERROR: orca worktree rm gave no answer (exit $e)"
```

It prints Orca's answer, or `ERROR` with what Orca said: the worktree is removed only on `ok` true with exit 0; run it again otherwise, then read `orca skills get orca-cli` on worktrees. Then `worktree_cleanup` of the config (SKILL step 8). Remove a predecessor's worktree by its path the same way, only after `"$Q" salvage` succeeded and SKILL step 1 verified it or found nothing to keep, plus `--force` when it has uncommitted files — they are in the salvage. `--run-hooks` runs the `orca.yaml` archive hook of the project; `orca worktree rm` without it skips the hook.

## Scheduler

An Orca automation starts a fresh agent session in the main checkout on the config's `automation.trigger` when the queue has work. `agent-queue init` creates it with this command, from `templates/orca-automation.txt` with the project's values — disabled while the test recorder is missing, enabled by a repeated init once it is there — together with the driver's automation of the autopilot and the watchdog timer; `agent-queue doctor` checks it, its prompt too, and `agent-queue update-automations` brings an existing one to the template without changing whether it is enabled:

```bash
orca automations create --name "<automation.name>" --trigger "<automation.trigger>" --provider claude \
  --workspace path:<main checkout> --workspace-mode existing --fresh-session --enabled \
  --precheck '"$HOME/.local/bin/agent-queue" has-work' \
  --prompt "Ты агент очереди задач этого проекта. Выполни навык agent-queue: возьми следующую задачу из очереди и сделай её сам, от захвата до слияния, один — без исполнителей и ревьюеров."
```

The session claims the next task and does it as this skill says, in a worktree Orca makes for it («Task worktree»). Inspect with `orca automations list --json` and `orca automations runs --id <id> --json`, disable with `orca automations edit <id> --disabled`. `orca automations run <id>` skips the precheck and starts a paid session even on an empty queue; to start one now: `"$HOME/.local/bin/agent-queue" has-work && orca automations run <id>`.

The watchdog that notices a queue standing still is part of the kit: README of agent-queue-kit, «Сторож».
