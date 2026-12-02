# Orca adapter

You are a session of the queue in an Orca terminal (SKILL.md, «Two sessions»): the starting session in the main checkout, or the task agent Orca started in the task's worktree; your id is `orca:$ORCA_TERMINAL_HANDLE`. Orca makes the task's worktree together with its agent, without a setup (`--setup skip`), and starts the agent at once — the agent runs the setup itself with `agent-queue worktree-setup`; Orca finds the issue's worktrees and the agents in them, shows the approved picture and runs the automation that starts the starting session. You start no Orca worker and no other agent — the starting session starts the one task agent, nothing more. Every command below takes `--json`; read ids and paths from Orca's answers, never guess them. When an `orca` command fails in a way this adapter does not name, load Orca's own rules: `orca skills get orca-cli` (read all of it; never pipe it through `head`). Keep your files — the points and the self-check, PR and comment bodies, Orca's answers — in your own directory `S`:

```bash
S="$("$HOME/.local/bin/agent-queue" config cache_dir)/issue-<N>/<start or agent>-<UTC time of your claim or start, e.g. 20261021T141900Z>" && mkdir -p -m 700 "$S" && echo "$S"
```

Run it in the main checkout `<M>`: `start-<time>` for the starting session, `agent-<time>` for the task agent. Create it once and write its literal path into later commands (shell variables do not survive between tool calls). Never write into another entry of `issue-<N>/`: other `start-*`, `agent-*` and `coord-*` directories, `salvage-*` and the older loose files belong to other sessions — read them, so a successor never overwrites history it has not read.

`<repo>` below is `repo` of the config (`owner/name`), `<base>` its `base_branch`, `<M>` the main checkout.

## Agents' state

Whether an agent works comes from Orca's agent status, never from a screen: `orca worktree ps --agent-wait --json` has a row for every worktree Orca knows (`.result.worktrees[]`, `path`, its Orca instance `worktreeInstanceId`) with its agents (`agents[]`, empty when none: `agentType`, `state`, `agentWait` — for a terminal, the verdict of `orca terminal show` —, `paneKey`, `displayName`). `state` is `working` while a turn runs, also while a command the agent put in the background runs — the setup of its worktree too; `blocked` or `waiting` while it is parked on a prompt only a human can answer; `done` a few seconds after the turn ends. Only `working` works: `blocked`, `waiting`, `done` and no row do not. A command that fails — a non-zero exit, `ok` not true, an answer that is not JSON, or an incomplete one: cut short (`truncated`: more rows than its page), leaving hosts out (`hostScope.omittedHostIds` not empty: their worktrees have no rows) or silent on the hosts it covers (no `hostScope`: Orca calls its coverage unverifiable) — is an error: never «not working», never «no agents». A block below that exits 1: run it again; failing again, Orca is broken — block (SKILL step 9) with its error.

## Live predecessor (SKILL step 1)

Task agents run in their worktrees («The issue's worktrees» below); in Orca terminals of the main checkout run the starting sessions. The agent terminals there other than yours:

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
- The agents of the issue's worktrees: «The issue's worktrees» below. Before `salvage` (SKILL step 1b, item 4) no agent may work in them: the task agent runs that block with `X="<W>"` and `T=500` until it exits 0 (exit 3: one still works when the call ends — a checkpoint; keep the 2-hour comment rule). One still working after 60 minutes: block (SKILL step 9) with «В `<worktree>` без координатора работает агент `<h>`: остановите его или напишите, что делать» (`<worktree>`: the last part of its `path`; `<h>`: its `agent` and `title`).

### The issue's worktrees

They are the worktrees of this clone (`git worktree list` of the main checkout, never the main checkout itself) that Orca links to the issue — `orca reference find` with the issue's full URL; the task's worktree is linked when it is created («Start the task agent») — and, for worktrees made before that link, those whose path ends in `agent-issue-<N>` or `agent-issue-<N>-<k>`. A worktree of another clone or project means nothing, also one linked to an issue with the same number (`--worktree issue:<N>` would match it: never use it). `X` is a worktree left out — the task agent's own, `X="<W>"`; the starting session leaves `X=""`. The block prints each of them with its Orca `instance` and its agents, then `writing: <n>` — how many agents work there; it waits up to `T` seconds (at most 500; `T=0` reads once) while one does. Exit 0: none works; 3: one still works; 1: an error, also a search Orca cut short (`truncated`):

```bash
M="$(git rev-parse --path-format=absolute --git-common-dir)" && M="$(dirname -- "$M")" || { echo "ERROR: git rev-parse failed"; exit 1; }; T=0; X=""
L="$(git -C "$M" worktree list --porcelain)" || { echo "ERROR: git worktree list failed"; exit 1; }
F="$(orca reference find "https://github.com/<repo>/issues/<N>" --json)" || { echo "ERROR: orca reference find failed: ${F:0:400}"; exit 1; }
I="$(jq -ec --arg l "$L" --arg x "$X" '($l | split("\n") | map(select(startswith("worktree ")) | .[9:]) | .[1:]) as $a
  | if .ok == true and .result.truncated != true and (.result.matches | type) == "array"
    then [(.result.matches[] | select(.workspace.archived != true) | .workspace.id | strings | split("::") | .[1:] | join("::") | select(IN($a[]))),
      ($a[] | select(test("/agent-issue-<N>(-[0-9]+)?$")))] | unique | map(select(. != $x)) else error("not ok or truncated") end' <<<"${F:-null}")" \
  || { echo "ERROR: orca reference find not ok, cut short or not JSON: ${F:0:400}"; exit 1; }
end=$((SECONDS + T)); while :; do
  r="$(orca worktree ps --agent-wait --json)" && o="$(jq -er --argjson i "$I" 'if .ok == true and .result.truncated != true
    and .result.hostScope.omittedHostIds == [] and (.result.worktrees | type) == "array"
    then [.result.worktrees[] | select(.path | IN($i[]))] as $w | ($i[] as $p | {path: $p,
      instance: ([$w[] | select(.path == $p) | .worktreeInstanceId | strings] | first // null),
      key: ([$w[] | select(.path == $p) | .identity.key | strings] | first // null),
      agents: [$w[] | select(.path == $p) | .agents[]? | {agent: .agentType, state, wait: .agentWait, title: (.displayName // .taskTitle), pane: .paneKey,
        handle: (.address // null)}]} | tojson),
      "writing: \([$w[] | .agents[]? | select(.state == "working")] | length)" else error("not ok or incomplete") end' <<<"${r:-null}")" \
    || { echo "ERROR: orca worktree ps failed or incomplete: ${r:0:400}"; exit 1; }
  [ "${o##*$'\n'}" != "writing: 0" ] && [ $((SECONDS + 15)) -le "$end" ] || break; sleep 15; done
printf '%s\n' "$o"; [ "${o##*$'\n'}" = "writing: 0" ] || exit 3
```

`instance` is null for a worktree Orca shows no instance of: no comment can name it, so it stays for the owner after its work is salvaged (SKILL step 1b, item 4.3). `key` is the identity key of that very instance (`wt2:<host>:<instance>`), the selector a removal of it takes (`--worktree identity:<key>`, «Clean up»): never the path, which another worktree may hold by then. An agent's `handle` is the handle of its terminal (`address` of Orca's row — for an agent in a terminal, that terminal's handle): `orca:<handle>` is its id, the id its claim, launch record or confirmation names.

## The setup of the task's worktree (SKILL steps 1 and 1b)

Orca makes the task's worktree with `--setup skip`: it runs no setup there, and starts the agent at once. The kit runs the setup itself, synchronously and with its exit code (the owner's decisions of 30.11.2026: option «б» — whether Orca would wait for a setup of its own before the agent starts depends on its effective configuration, and no public answer of Orca shows it —, and the command is the kit's own, apart from Orca). The command is the key `worktree_setup` of the project's `.agent-queue/config.json`: `{"run": "<command>"}`, or null — the project needs none. The key is required: without it the starting session takes no task, and `agent-queue doctor` shows `!!`. The kit runs `run` as it is — `bash -c` in the worktree, stdin from `/dev/null` — and reads neither `orca.yaml` nor the repository's settings in Orca for it: Orca keeps using `orca.yaml` for worktrees of its own.

- The starting session, before its claim: `(cd -- "<M>" && "$Q" worktree-setup --check)` — JSON `{check, setup}` (`setup` the command, null for `worktree_setup` null). Exit 0: claim (SKILL step 1); exit 4: the config has no key `worktree_setup` — claim nothing and end with the reason (`agent-queue doctor` names it too); exit 1: an error — run it again; failing again, end with the error.
- The task agent, after its points and picture and before any work (SKILL step 1b, item 3): `(cd -- "<M>" && "$Q" worktree-setup "<W>" "<S>/setup.log")` — the worktree must be at a commit of `origin/<base>` (fresh: before the task's own commits, or reset to `origin/<base>` for a new attempt). JSON `{worktree, setup, exit, timed_out, log}`; exit 0: it ended with 0 (or `worktree_setup` is null: nothing ran), 3: it failed (`exit` its code; 124 after 2 hours), 4: no key `worktree_setup`, or the worktree is not at a commit of `origin/<base>` (nothing ran), 1: an error — a log it cannot write among them (nothing ran).

## Start the task agent (SKILL step 1)

Orca makes the worktree from `origin/<base>`, named `agent-issue-<N>` (or `agent-issue-<N>-<k>` when the name is taken), linked to the issue (`--reference`, so that a successor finds it by the issue), with no parent (it is the task's, not this session's), runs no setup there (`--setup skip`: the agent runs it itself) and starts Claude at once in a terminal of it (`--surface terminal`) with the prompt that names the issue and you. Its answer comes back in seconds: `result.launch` — `outcome` (`kind` `terminal`, `handle` of the agent's terminal), `receipt`, `prompt` (`outcome` `handed-to-terminal`: the prompt rides the agent's start), `operationId` — and `result.worktree` (`path`, `instanceId`; missing when Orca could not show it: then `result.launch.worktreeId`, `<repoId>::<path>`). A lost answer is the error `agent_session_operation_unknown` with `error.data.operationId`: the same command with `--retry-launch <operationId>`, from the same directory, gives the outcome of that very launch — the same terminal and worktree, no second agent (seen with Orca 1.4.282). Run it in the main checkout, with `R=""` — or `R="<operationId>"` for a retry:

```bash
S="<S>"; R=""; P="Ты агент задачи #<N> очереди этого проекта, тебя запустил <owner>. Выполни навык agent-queue как агент задачи #<N>: сделай её сам, один, от начала до слияния."
e=0; w="$(orca worktree create --name agent-issue-<N> --base-branch origin/<base> --setup skip --reference "https://github.com/<repo>/issues/<N>" \
  --no-parent --agent claude --surface terminal --prompt "$P" ${R:+--retry-launch "$R"} --json)" || e=$?; printf '%s\n' "${w:-}" >"$S/launch${R:+-retry-$R}.json"
o="$(jq -sc --argjson e "$e" 'if length != 1 or (.[0] | type) != "object" then error("no answer") else .[0] end
  | if .ok == true and $e == 0 and .result.launch.outcome.kind == "terminal" and (.result.launch.outcome.handle | type) == "string"
      then {w: (.result.worktree.path // (.result.launch.worktreeId // "" | split("::") | .[1:] | join("::"))), h: .result.launch.outcome.handle,
        i: (.result.worktree.instanceId // .result.worktree.identity.instanceId // "")}
    elif .ok == false and .error.code == "agent_session_operation_unknown" and (.error.data.operationId | type) == "string" then {u: .error.data.operationId}
    elif .ok == false and (.error.code | type) == "string" and .error.code != "agent_session_operation_unknown" then {r: "\(.error.code): \(.error.message // "")"}
    else error("unexpected") end' <<<"${w:-}")" || { echo "ERROR: Orca's answer (exit $e) is no launch, no refusal and no lost answer: ${w:0:400}"; exit 1; }
if jq -e 'has("u")' <<<"$o" >/dev/null; then echo "LAUNCH UNKNOWN: $(jq -r .u <<<"$o")"; exit 3; fi
if jq -e 'has("r")' <<<"$o" >/dev/null; then echo "LAUNCH REFUSED: $(jq -r .r <<<"$o")"; exit 4; fi
W="$(jq -r .w <<<"$o")" && L="$(git worktree list --porcelain)" || { echo "ERROR: git worktree list failed"; exit 1; }
grep -qxF "worktree $W" <<<"$L" && [[ "$W" =~ /agent-issue-<N>(-[0-9]+)?$ ]] || { echo "ERROR: Orca started the agent in «$W», not in a worktree agent-issue-<N> of this clone: ${w:0:400}"; exit 1; }
I="$(jq -r .i <<<"$o")"; if [ -z "$I" ]; then r="$(orca worktree ps --json)" && I="$(jq -r --arg w "$W" '[.result.worktrees[]? | select(.path == $w) | .worktreeInstanceId | strings] | if length == 1 then .[0] else "" end' <<<"${r:-null}")" || I=""; fi
echo "AGENT=orca:$(jq -r .h <<<"$o")"; echo "W=$W"; echo "INSTANCE=$I"
```

Exit 0: `AGENT=orca:<handle>` — the task agent's id —, `W=<path>`, the task's worktree, and `INSTANCE=<instance>`, its Orca instance (empty when Orca shows none) — the starting session records them for its attempt (`"$Q" starter … launched <attempt> …`, SKILL step 1, items 4 and 5), and the agent takes the task over only for that record. Exit 3 `LAUNCH UNKNOWN: <operationId>`, exit 4 `LAUNCH REFUSED: <code>: <message>`, exit 1 `ERROR` — as SKILL step 1, item 5 says. The block never removes a worktree, and neither does the starting session: Orca may have made it and started the agent (`<S>/launch*.json` keeps every answer).

## Your worktree (SKILL step 1b)

The task agent runs in the task's worktree. Its path, its Orca instance — the instance names this very worktree, not an earlier one of the same name — and the identity key of that instance, which its removal names («Clean up»):

```bash
W="$(git rev-parse --show-toplevel)" && M="$(git rev-parse --path-format=absolute --git-common-dir)" && M="$(dirname -- "$M")" \
  && [ "$W" != "$M" ] && [[ "${W##*/}" =~ ^agent-issue-<N>(-[0-9]+)?$ ]] || { echo "ERROR: this is no worktree agent-issue-<N>: ${W:-git failed}"; exit 1; }
r="$(orca worktree ps --json)" && i="$(jq -er --arg w "$W" 'if .ok == true and (.result.worktrees | type) == "array" and .result.truncated != true
    then [.result.worktrees[] | select(.path == $w)] | if length == 1 and (.[0].worktreeInstanceId | type) == "string" and (.[0].identity.key | type) == "string"
      then "\(.[0].worktreeInstanceId)\t\(.[0].identity.key)" else error("not one") end
    else error("not ok") end' <<<"${r:-null}")" || { echo "ERROR: Orca shows no instance of $W: ${r:0:400}"; exit 1; }
echo "W=$W"; echo "INSTANCE=${i%%$'\t'*}"; echo "KEY=${i#*$'\t'}"
```

## Approved picture (SKILL steps 3 and 5)

Only for a task with the section «Утверждённая картина» in force (SKILL, «Rules»; `picture` of `"$Q" self-check <N>`): a public Orca artifact the owner approved before the task was enqueued. You only check and view it: you never change or remove it, merged or not — whether its link goes or stays the owner decides in Orca's artifacts panel. Orca's artifact commands run as `"$O"`, `O="${ORCA_CLI_COMMAND:-orca-ide}"` — never a bare `orca`: on Linux outside an Orca terminal that is GNOME's screen reader. `artifacts list` pages the artifacts of the owner's Orca account (`result.artifacts[]`: `artifact.slug` — the id —, `artifact.expiresAt`, `artifact.deletedAt`, `shareUrl` — the link; `result.nextCursor` while there is a next page, for `--cursor`).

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

### The picture opens (SKILL steps 1b and 3)

Right after the block above (exit 0), still before the setup of the worktree: the content of the approved publication must open — Orca's built-in browser opens the link, finds the picture's own file in Orca's frame page and loads it. `<link>` the link of the section; it runs as written with and without `set -euo pipefail` and closes its own tab, whatever happens:

```bash
O="${ORCA_CLI_COMMAND:-orca-ide}"; L="<link>"; P=""
done_tab() { [ -z "$P" ] || "$O" tab close --page "$P" --json >/dev/null 2>&1 || true; }
r="$("$O" tab create --url "$L" --json)" && P="$(jq -er 'if .ok == true then .result.browserPageId | strings else error("no page") end' <<<"${r:-null}")" \
  || { echo "ERROR: Orca's browser opened no tab: ${r:0:400}"; exit 1; }
r="$("$O" wait --page "$P" --load load --json)" && jq -e '.ok == true' <<<"${r:-null}" >/dev/null || { done_tab; echo "ERROR: the page of the link did not load: ${r:0:400}"; exit 1; }
r="$("$O" eval --page "$P" --expression "(document.querySelector('iframe') || {}).src || ''" --json)" \
  && F="$(jq -er 'if .ok == true then .result.result | strings else error("no answer") end' <<<"${r:-null}")" || { done_tab; echo "ERROR: Orca did not read the page: ${r:0:400}"; exit 1; }
[[ "$F" =~ ^https?:// ]] || { done_tab; echo "NOT OPENED: $L — the page of the link holds no picture (the publication is gone or closed)"; exit 4; }
if ! { r="$("$O" goto --page "$P" --url "$F" --json)" && jq -e '.ok == true' <<<"${r:-null}" >/dev/null \
  && r="$("$O" wait --page "$P" --load load --json)" && jq -e '.ok == true' <<<"${r:-null}" >/dev/null; }; then
  done_tab; echo "NOT OPENED: $L — the picture's own file did not load: ${r:0:200}"; exit 4; fi
r="$("$O" eval --page "$P" --expression 'JSON.stringify({status: (performance.getEntriesByType("navigation")[0] || {}).responseStatus || 0, text: document.body ? document.body.innerText.trim().length : 0})' --json)" \
  && v="$(jq -er 'if .ok == true then .result.result | fromjson | "\(.status) \(.text)" else error("no answer") end' <<<"${r:-null}")" \
  || { done_tab; echo "ERROR: Orca did not read the picture's file: ${r:0:400}"; exit 1; }
done_tab
case "$v" in
  "200 0") echo "NOT OPENED: $L — the picture's own file is empty"; exit 4 ;;
  "200 "*) echo "OPENS: $L — its own file loads (HTTP 200, ${v#200 } characters of text)"; exit 0 ;;
  *) echo "NOT OPENED: $L — the picture's own file answers HTTP ${v%% *}"; exit 4 ;;
esac
```

Exit 0 `OPENS` — the frame page holds the picture's file, and the file loads with HTTP 200 and text: go on. Exit 4 `NOT OPENED` — no picture in the frame page (a publication gone or closed), its file does not load, answers another status or is empty: block (SKILL step 3) with its line. Exit 1 `ERROR` — Orca's browser failed or did not answer: run it again; failing again, block (SKILL step 9) with the error. Seen with Orca 1.4.282 on a real publication: its file loads with status 200; a file the publication does not have answers 404, and the page of a link that has no publication holds no frame.

### How to open the link

The owner saw the picture at its link, as Orca shows it: Orca's frame page (a bar with the title, «Expires in …» and «Report») with the file of the picture in a sandboxed iframe of another origin. Reading the link without a browser (curl, a fetch tool) gives only the frame page, never the picture. Open it this way (SKILL steps 3 and 5), `<link>` the link of the section — the way checked on a real publication with Orca 1.4.261, by a Claude agent and by Codex:

```text
Open the approved picture in Orca's built-in browser: it shows the page the owner saw. Reading the link without a browser (curl, a fetch tool) gives only Orca's frame page, without the picture. The Orca CLI is O="${ORCA_CLI_COMMAND:-orca-ide}" (never a bare orca); run each command on its own:
1. "$O" tab create --url "<link>" --json — result.browserPageId is your page <P>; then "$O" wait --page <P> --load load --json.
2. "$O" screenshot --page <P> --json and look at the PNG it names: the picture as the owner saw it, inside Orca's frame. snapshot and exec read of this page show only the frame.
3. "$O" eval --page <P> --expression "document.querySelector('iframe').src" --json — result.result is the address of the picture's own file (the same bytes the frame shows); "$O" goto --page <P> --url "<that address>" --json opens it alone in your tab. Read it with "$O" exec --page <P> --command read --json or "$O" snapshot --page <P>, click through its states ("$O" click --page <P> --element <ref> --json), and look at it with "$O" screenshot --page <P> --json at the widths it shows: "$O" viewport --page <P> --width 390 --height 844 --mobile --json, "$O" viewport --page <P> --width 1440 --height 900 --json (a goto or reload resets it).
4. When done: "$O" tab close --page <P> --json. Never touch another tab.
If it does not open (an error of Orca, the page gone), block the task (SKILL step 9) with Orca's answer; never guess the picture.
```

## Clean up (SKILL steps 1b, 8 and 9)

Every removal names the very Orca instance it means — its identity key (`--worktree identity:<key>`: `key` of «The issue's worktrees», `KEY=` of «Your worktree») —, never the path: a path another worktree took meanwhile is never removed, and when the instance is gone Orca removes nothing (it answers that no worktree matches the selector). A predecessor's worktree that SKILL step 1b allows to go, in the main checkout:

```bash
x="$(orca worktree rm --worktree identity:<key> --run-hooks --json)"; e=$?; jq -ce --argjson e "$e" 'if (.ok | type) == "boolean" then {ok, exit: $e, err: .error} else error("no answer") end' <<<"${x:-null}" || echo "ERROR: orca worktree rm gave no answer (exit $e)"
```

It prints Orca's answer, or `ERROR` with what Orca said: the worktree is removed only on `ok` true with exit 0; run it again otherwise (a selector that matches nothing: the instance is gone — check «The issue's worktrees» again), then read `orca skills get orca-cli` on worktrees. `--force` only when it has uncommitted files — they are in the salvage. `--run-hooks` runs the `orca.yaml` archive hook of the project; `orca worktree rm` without it skips the hook.

Your own worktree — the task agent's `<W>` — goes last of all, and never from a terminal of its own: Orca refuses to remove a worktree from a terminal of that very worktree — `orca worktree rm` answers `caller_terminal_in_target_workspace` («would stop the terminal running it …: that terminal belongs to the workspace being removed … Nothing was removed.»; Orca 1.4.287, since 2.12.2026) —, and a process of its own (`setsid`) does not help: Orca takes the call for one of the agent's terminal. Orca's own advice is «Run the same command from a terminal in another workspace». So you ask Orca to open a terminal in the main checkout — `orca terminal create --worktree path:<M> --command "<command>; exit"` — and the removal, and all that follows it, runs there. Never hide your terminal from Orca's check (no `ORCA_TERMINAL_HANDLE` unset or changed). The command ends with `exit`: the terminal closes once it is over, after a success and after an error. Orca stops the terminals of the worktree it removes, this session among them: do nothing after the block. The command is typed into the login shell of that terminal: it holds only `bash -c '…'` and single-quoted absolute paths and ids, which every shell takes as they are — the block refuses a value with a single quote or a backslash, and a path that is not absolute.

At the end of a merged task (SKILL step 8) the terminal runs the kit's `finish` with the same arguments as before — your id (never the new terminal's), the issue, your worktree and the absolute path of `<S>/final.md` —, its answer into `<S>/finish.json`, a file the terminal's command creates first of all, before any check of `finish` and before its first stage is recorded. `finish` does the rest — for the agent that leads the merged task only, and only for the Orca instance its confirmation names, which Orca must still show at that path: Orca's removal of that instance (`--worktree identity:<its identity key>`) with the archive hook, the check that the worktree is gone (a lost answer of Orca is waited out: the host may finish the removal), then the config's `worktree_cleanup`, then the final comment `<S>/final.md` with their outcome in safe words (Orca's error code, exit codes, how many lines `report_if` found); Orca's answer — its message carries the archive hook's output — and the clean-up's output stay in a private `<S>/finish-diagnostics-<random>.log`, never on GitHub. Each stage it reached goes to `<S>/finish-state.json`; the same command run again goes on from there. When Orca does not confirm the terminal — it refuses, or it does not answer: an error of its connection reads as a refusal does, a terminal may still open after it, and `terminal create` has no retry by an operation id — the block waits up to a minute for `<S>/finish.json`: there, `finish` started, and it posts the outcome when it gets that far; not there, the block posts the final comment itself — `<S>/final.md` with «⚠»: Orca did not confirm the terminal of the main checkout, Orca's code when it named one, and the command that removes your instance. A terminal that opens later still runs `finish`: its outcome is a second comment then — rare, and both are true:

```bash
M="<M>"; S="<S>"; N="<N>"; A="<owner>"; W="<W>"; K="<KEY>"
for v in "$M" "$S" "$W" "$A" "$K"; do case "$v" in *\'* | *\\*) echo "ERROR: a quote or a backslash in «$v»: no command for the terminal"; exit 1 ;; esac; done
for v in "$M" "$S" "$W"; do case "$v" in /*) ;; *) echo "ERROR: «$v» is no absolute path"; exit 1 ;; esac; done
R="$(cat <<'EOF'
bash -c '{ cd -- "$1" && "$HOME/.local/bin/agent-queue" finish "$3" "$4" "$5" "$6"; } >"$2" 2>&1; echo "exit=$?" >>"$2"' _
EOF
)"
e=0; r="$(orca terminal create --worktree "path:$M" --title "agent-queue finish #$N" --command "$R '$M' '$S/finish.json' '$A' '$N' '$W' '$S/final.md'; exit" --json)" || e=$?
(umask 077 && printf '%s\n' "${r:-}" >"$S/terminal-create.json") || true
if [ "$e" = 0 ] && jq -e '.ok == true' <<<"${r:-null}" >/dev/null 2>&1; then echo "TERMINAL: a terminal of the main checkout finishes $W — do nothing more"; exit 0; fi
for _ in $(seq 60); do [ ! -e "$S/finish.json" ] || { echo "STARTED: Orca did not confirm the terminal (exit $e), but finish started in it and posts the outcome — do nothing more"; exit 0; }; sleep 1; done
c="$(jq -r 'if type == "object" then .error.code // "" else "" end | if type == "string" and test("^[a-z][a-z0-9_.-]{0,63}$") then " (`\(.)`)" else "" end' <<<"${r:-null}" 2>/dev/null)" || c=""
x="$(cd -- "$M" && "$HOME/.local/bin/agent-queue" config worktree_cleanup.run 2>/dev/null)" || x=""
{ cat -- "$S/final.md" && printf '\n⚠ worktree `%s` не удалена: Orca не подтвердила открытие терминала основного чекаута%s, и `finish` в нём за минуту не начался — удалите её в Orca (`orca worktree rm --worktree identity:%s --run-hooks`)%s.\n' \
  "${W##*/}" "$c" "$K" "$([ "$x" = null ] || echo "; очистка после удаления worktree не запускалась")"; } >"$S/final-unconfirmed.md" \
  && gh issue comment "$N" --repo <repo> --body-file "$S/final-unconfirmed.md" >/dev/null \
  && { echo "POSTED: Orca did not confirm the terminal (exit $e), finish did not start: the final comment with «⚠» is posted"; exit 0; }
echo "ERROR: the final comment with «⚠» is not posted — post $S/final-unconfirmed.md again (gh issue comment $N --repo <repo> --body-file …), never this block"; exit 1
```

`TERMINAL` and `STARTED` — the terminal runs `finish`, and Orca ends this session with your worktree: do nothing more. `POSTED` — the final comment is posted, your worktree stays for the owner: do nothing more. `ERROR` before Orca was asked (a value the terminal cannot take) — nothing was asked or posted: post `<S>/final.md` with that error yourself. `ERROR` after it — post the file it names, once (`gh issue comment <N> --repo <repo> --body-file <S>/final-unconfirmed.md`); never run the block again: a second terminal would run `finish` once more.

When you leave the task otherwise — not taken over (SKILL step 1b), blocked (SKILL step 9) — the terminal of the main checkout has Orca remove your instance with the archive hook (its answer and exit in `<S>/worktree-rm.json`), and only once Orca removed it, the config's `worktree_cleanup` when it has one (its output and exit in the private `<S>/cleanup.log`); no final comment — your comment of step 1b or the comment of the block is there already. You ask for the terminal and check and post nothing after it: a terminal that does not open, or a removal Orca refuses, leaves your worktree without a clean-up, with your instance named in the thread — the next takeover may remove it by its rules (SKILL step 1b):

```bash
M="<M>"; S="<S>"; N="<N>"; K="<KEY>"
for v in "$M" "$S" "$K"; do case "$v" in *\'* | *\\*) echo "ERROR: a quote or a backslash in «$v»: no command for the terminal"; exit 1 ;; esac; done
for v in "$M" "$S"; do case "$v" in /*) ;; *) echo "ERROR: «$v» is no absolute path"; exit 1 ;; esac; done
R="$(cat <<'EOF'
bash -c 'umask 077; cd -- "$1" || exit; orca worktree rm --worktree "identity:$3" --run-hooks --json >"$2" 2>&1; e=$?; echo "exit=$e" >>"$2"; [ "$e" = 0 ] || exit; x="$("$HOME/.local/bin/agent-queue" config worktree_cleanup.run 2>/dev/null)" || { echo "agent-queue config failed: no clean-up" >"$4"; echo "exit=1" >>"$4"; exit; }; [ "$x" != null ] || exit; bash -c "$x" </dev/null >"$4" 2>&1; echo "exit=$?" >>"$4"' _
EOF
)"
e=0; r="$(orca terminal create --worktree "path:$M" --title "agent-queue: worktree of #$N" --command "$R '$M' '$S/worktree-rm.json' '$K' '$S/cleanup.log'; exit" --json)" || e=$?
(umask 077 && printf '%s\n' "${r:-}" >"$S/terminal-create.json") || true
echo "ASKED: Orca was asked for a terminal of the main checkout that removes your worktree (exit $e) — do nothing more"
```

`<KEY>` is `KEY=` of «Your worktree»: Orca removes your very instance, or — when it is gone and another worktree holds the path — nothing. Orca's answer to the terminal lands in `<S>/terminal-create.json`; the answers of the terminal in `<S>/finish.json` (with `<S>/finish-state.json` and `<S>/finish-diagnostics-*.log`), or in `<S>/worktree-rm.json` and `<S>/cleanup.log`. A removal that failed leaves the worktree with your instance named in the thread: the next takeover removes it (SKILL step 1b); after a merge, `finish` names the failure in the final comment, with the command that removes that instance. `finish` that may not finish (exit 4: the task not merged, another owner, another instance at the path, a comment file that is one of its own files) removes and posts nothing — its reason is in `<S>/finish.json`. `finish` that stopped on an error (exit 1: GitHub did not take the final comment, a tool failed) keeps its stage: the same command, in the main checkout, goes on from it.

## Scheduler

An Orca automation starts a fresh session in the main checkout on the config's `automation.trigger` when the queue has work: the starting session, which claims the next task and starts its task agent (SKILL step 1). `agent-queue init` creates it with this command, from `templates/orca-automation.txt` with the project's values — disabled while the test recorder is missing, enabled by a repeated init once it is there — together with the driver's automation of the autopilot and the watchdog timer; `agent-queue doctor` checks it, its prompt too, and `agent-queue update-automations` brings an existing one to the template without changing whether it is enabled:

```bash
orca automations create --name "<automation.name>" --trigger "<automation.trigger>" --provider claude \
  --workspace path:<main checkout> --workspace-mode existing --fresh-session --enabled \
  --precheck '"$HOME/.local/bin/agent-queue" has-work' \
  --prompt "Ты запускаешь задачи очереди этого проекта. Выполни навык agent-queue: возьми следующую задачу из очереди и запусти её единственного агента задачи — дальше задачу ведёт он, сам и один."
```

Inspect with `orca automations list --json` and `orca automations runs --id <id> --json`, disable with `orca automations edit <id> --disabled`. `orca automations run <id>` skips the precheck and starts a paid session even on an empty queue; to start one now: `"$HOME/.local/bin/agent-queue" has-work && orca automations run <id>`.

The watchdog that notices a queue standing still is part of the kit: README of agent-queue-kit, «Сторож».
