#!/usr/bin/env bash
# Check of one agent per task (rule v10, #54; option «в» of the owner's decision of 30.11.2026), end to end with a fake
# gh and a fake Orca CLI: the commands of the skill agent-queue and of its Orca adapter, run as written. The starting
# session — the run of the automation in the main checkout — checks the setup policy, claims the task, checks that no
# agent of it works or waits, and starts its one task agent: Orca makes the task's worktree with the agent
# (`orca worktree create … --agent claude --surface terminal --prompt …`), runs the project's setup and starts the agent
# only when the setup ended with exit 0. The task agent, in that worktree, takes the task over (its confirmation names
# its worktree's Orca instance), reads the points (self-check), commits and pushes, runs the full tests, checks every
# point, merges by the full run and the self-check, updates the main checkout and removes its own worktree last. Orca is
# never asked for a worker or another agent, codex never runs and no review file is written.
#
# The fake Orca models what probes of the real Orca 1.4.282 showed (throwaway worktrees aq-probe-54-* of the kit's
# repository, removed after): the answer of `create --agent` comes in seconds, before the setup ends, the same for a
# setup that will fail (probes 1 to 3); with `setupAgentStartupPolicy: wait-for-setup` in orca.yaml the agent starts only
# after the setup ended with exit 0, a failed setup — loud or a silent `exit 3` — starts no agent (probes 1 to 3), and
# without the line the agent starts at once while the setup runs (probe 4); while the agent waits, worktree ps shows no
# agent of the worktree (probe 6); a lost answer is agent_session_operation_unknown with error.data.operationId, and the
# same command with --retry-launch gives that launch's answer — the same terminal and worktree instance, no new worktree
# or agent (probe 6b, and Orca's CLI code); worktree ps rows carry worktreeInstanceId.
#
# Scenarios: one task from the claim to the merge by one agent; a task without points stopped before any work; a setup
# that fails (loud or silent) starts no agent, and the next starting session blocks instead of starting another; a lost
# launch answer retried by its operation id, one agent; two starting sessions give one agent (the second finds nothing,
# a stale one finds the agent working); a silent agent taken over after 3 hours — its worktree's work salvaged and
# carried by the new agent, its worktree removed only because its instance is named; a project whose orca.yaml lacks the
# policy claims nothing; a point of the self-check not met under the autopilot blocks for the owner.
#
#   bash tests/agent-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
unset "${!AGENT_QUEUE_@}" "${!TEST_RESULT_@}" ORCA_CLI_COMMAND ORCA_TERMINAL_HANDLE
export HOME="$T/home" GIT_CONFIG_NOSYSTEM=1 GH_STATE="$T/gh" ORCA_STATE="$T/orca" AGENT_QUEUE_CLOSE_WAIT_SECONDS=0
export GIT_AUTHOR_NAME=agent GIT_AUTHOR_EMAIL=agent@example.com GIT_COMMITTER_NAME=agent GIT_COMMITTER_EMAIL=agent@example.com
mkdir -p "$HOME/.local/bin" "$T/bin" "$GH_STATE" "$ORCA_STATE" "$T/ws"
# The installed command, as the skill runs it: ~/.local/bin/agent-queue.
ln -s "$KIT_ROOT/bin/agent-queue" "$HOME/.local/bin/agent-queue"
SKILL="$KIT_ROOT/skill/agent-queue/SKILL.md"
ADAPTER="$KIT_ROOT/skill/agent-queue/references/orca.md"

# --- the project: a bare origin, its main checkout M with the config, the recorder and the full test command ---------
git init -q --bare -b master "$T/origin.git"
M="$T/shop"
git init -q -b master "$M"
(
    cd "$M"
    printf 'line 1\nline 2\n' >app.txt
    cp "$KIT_ROOT/reference/test-result.sh" rec.sh
    # The full test command of the project: one step «unit», recorded as the kit records its own (docs/test-result.md).
    cat >run-tests.sh <<'SH'
#!/usr/bin/env bash
run="$(mktemp -u -t shop-run.XXXXXXXX)"
status=0
bash rec.sh start "$run" "$TEST_RESULT_DIR"
bash rec.sh step "$run" unit bash -c 'grep -q . app.txt && echo "3 passed"' || status=$?
TEST_RESULT_STEPS=unit TEST_RESULT_FULL_ARGS="" TEST_RESULT_ARGS="" bash rec.sh finish "$run" "$status"
exit "$status"
SH
    mkdir -p .agent-queue
    jq -n --arg cache "$T/cache" '{version: 1, project: "shop", repo: "acme/shop", base_branch: "master",
        cache_dir: $cache, tests: {full: "TEST_RESULT_DIR=\($cache)/test-results bash run-tests.sh", recorder: "rec.sh"},
        data_rule: "Invented data only.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"}}' >.agent-queue/config.json
    printf '# Правила задач\n\nТесты — только run-tests.sh.\n' >.agent-queue/task-rules.md
    # The setup of a worktree: a line of output, a second, and — when the test asks — the failure of make (exit 2) or a
    # silent exit 3. Orca starts the task agent only after it ended with exit 0.
    printf '%s\n' 'scripts:' '  setup: |' '    echo "setup of ${PWD##*/}"' '    sleep 1' \
        '    [ ! -e "$ORCA_STATE/setup-fails" ] || { echo "make: *** [bootstrap] Error 2"; exit 2; }' \
        '    [ ! -e "$ORCA_STATE/setup-silent" ] || exit 3' '  archive: |' '    true' 'setupAgentStartupPolicy: wait-for-setup' >orca.yaml
    git add -A && git commit -qm init
    git remote add origin "$T/origin.git"
    git push -q origin master
)

# --- fake gh: issues and pull requests of acme/shop in $GH_STATE -------------------------------------------------
# issues.json: [{number, title, state, createdAt, author: {login}, labels: [{name}], body, comments: [{author, body,
# createdAt}]}]; prs.json: [{number, state, isDraft, headRefName, baseRefName, headRefOid, mergeCommit, body}]. Every
# call is logged to calls.log. `pr merge` merges into origin's master as GitHub does and closes the issue (Closes #N).
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
S="$GH_STATE"
printf '%s\n' "$*" >>"$S/calls.log"
[ -f "$S/issues.json" ] || echo '[]' >"$S/issues.json"
[ -f "$S/prs.json" ] || echo '[]' >"$S/prs.json"
jq_expr="" args=() state="" labels=() add=() remove=() author="" head="" body="" body_file="" title="" base="" match="" json=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        --jq) jq_expr="$2"; shift 2 ;;
        -R | --repo | --limit | --color | --description) shift 2 ;;
        --force | --paginate | --draft | --merge) shift ;;
        --state) state="$2"; shift 2 ;;
        --label) labels+=("$2"); shift 2 ;;
        --author) author="$2"; shift 2 ;;
        --add-label) add+=("$2"); shift 2 ;;
        --remove-label) remove+=("$2"); shift 2 ;;
        --head) head="$2"; shift 2 ;;
        --base) base="$2"; shift 2 ;;
        --title) title="$2"; shift 2 ;;
        --body) body="$2"; shift 2 ;;
        --body-file) body_file="$2"; shift 2 ;;
        --comment) body="$2"; shift 2 ;;
        --match-head-commit) match="$2"; shift 2 ;;
        --json) json="$2"; shift 2 ;;
        *) args+=("$1"); shift ;;
    esac
done
out() { if [ -n "$jq_expr" ]; then jq -r "$jq_expr"; else jq -c .; fi; }
now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
save() { jq "$@" "$S/issues.json" >"$S/i.tmp" && mv "$S/i.tmp" "$S/issues.json"; }
savepr() { jq "$@" "$S/prs.json" >"$S/p.tmp" && mv "$S/p.tmp" "$S/prs.json"; }
# The PR with headRefOid from origin while it is open (GitHub follows the branch).
pr_json() {
    local n="$1" ref sha
    ref="$(jq -r --argjson n "$n" '.[] | select(.number == $n) | .headRefName' "$S/prs.json")"
    sha="$(git --git-dir="$FAKE_ORIGIN" rev-parse -q --verify "refs/heads/$ref" || true)"
    jq -c --argjson n "$n" --arg sha "$sha" '.[] | select(.number == $n) | if .state == "OPEN" then .headRefOid = $sha else . end' "$S/prs.json"
}
# REST: repos/acme/shop/issues/<n> — the issue as the REST API shows it (user, lower-case state); …/comments — its
# comments (user, created_at), one page.
if [ "${args[0]:-}" = api ] && [[ "${args[1]:-}" =~ ^repos/acme/shop/issues/([0-9]+)(/comments.*)?$ ]]; then
    n="${BASH_REMATCH[1]}"
    jq -e --argjson n "$n" 'any(.[]; .number == $n)' "$S/issues.json" >/dev/null || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    if [ -n "${BASH_REMATCH[2]}" ]; then
        jq -c --argjson n "$n" '[.[] | select(.number == $n) | .comments[] | {user: {login: .author.login}, body, created_at: .createdAt}]' "$S/issues.json" | out
    else
        jq -c --argjson n "$n" '.[] | select(.number == $n) | {number, title, body, state: (.state | ascii_downcase), user: {login: .author.login}, labels}' "$S/issues.json" | out
    fi
    exit 0
fi
case "${args[0]:-} ${args[1]:-}" in
    "api user") echo '{"login":"owner"}' | out ;;
    "label create" | "label list") echo '[]' | out ;;
    "issue list")
        jq -c --arg state "${state:-open}" --arg author "$author" --argjson labels "$(printf '%s\n' "${labels[@]+"${labels[@]}"}" | jq -R . | jq -s 'map(select(. != ""))')" '
            [.[] | select($state == "all" or (.state | ascii_downcase) == $state)
                | select($author == "" or .author.login == $author)
                | select(. as $i | all($labels[]; . as $l | any($i.labels[]; .name == $l)))]' "$S/issues.json" | out ;;
    "issue view")
        n="${args[2]}"
        jq -e --argjson n "$n" 'any(.[]; .number == $n)' "$S/issues.json" >/dev/null || { echo "fake gh: no issue $n" >&2; exit 1; }
        jq -c --argjson n "$n" '.[] | select(.number == $n)' "$S/issues.json" | out ;;
    "issue edit")
        n="${args[2]}"
        save --argjson n "$n" --argjson add "$(printf '%s\n' "${add[@]+"${add[@]}"}" | jq -R . | jq -s 'map(select(. != ""))')" \
            --argjson remove "$(printf '%s\n' "${remove[@]+"${remove[@]}"}" | jq -R . | jq -s 'map(select(. != ""))')" '
            map(if .number == $n then .labels = ([.labels[] | select(.name as $l | $remove | index([$l]) | not)] + [$add[] | {name: .}] | unique_by(.name)) else . end)' ;;
    "issue comment" | "issue close")
        n="${args[2]}"
        [ -z "$body_file" ] || body="$(if [ "$body_file" = - ]; then cat; else cat -- "$body_file"; fi)"
        [ -z "$body" ] || save --argjson n "$n" --arg b "$body" --arg at "$(now)" \
            'map(if .number == $n then .comments += [{author: {login: "owner"}, body: $b, createdAt: $at}] else . end)'
        [ "${args[1]}" != close ] || save --argjson n "$n" 'map(if .number == $n then .state = "CLOSED" else . end)' ;;
    "pr list")
        jq -c --arg head "$head" '[.[] | select($head == "" or .headRefName == $head)]' "$S/prs.json" | out ;;
    "pr create")
        n=$((100 + $(jq length "$S/prs.json")))
        savepr --argjson n "$n" --arg head "$head" --arg base "$base" --arg title "$title" --rawfile body "$body_file" \
            '. + [{number: $n, state: "OPEN", isDraft: true, headRefName: $head, baseRefName: $base, title: $title, body: $body, mergeCommit: null}]'
        echo "https://github.com/acme/shop/pull/$n" ;;
    "pr view") pr_json "${args[2]}" | out ;;
    "pr edit") savepr --argjson n "${args[2]}" --rawfile body "$body_file" 'map(if .number == $n then .body = $body else . end)' ;;
    "pr ready") savepr --argjson n "${args[2]}" 'map(if .number == $n then .isDraft = false else . end)' ;;
    "pr merge")
        n="${args[2]}"
        p="$(pr_json "$n")"
        sha="$(jq -r .headRefOid <<<"$p")"
        [ "$sha" = "$match" ] || { echo "fake gh: head is $sha, not $match" >&2; exit 1; }
        master="$(git --git-dir="$FAKE_ORIGIN" rev-parse refs/heads/master)"
        tree="$(git --git-dir="$FAKE_ORIGIN" merge-tree --write-tree "$master" "$sha")"
        commit="$(git --git-dir="$FAKE_ORIGIN" commit-tree "$tree" -p "$master" -p "$sha" -m "Merge pull request #$n")"
        git --git-dir="$FAKE_ORIGIN" update-ref refs/heads/master "$commit" "$master"
        savepr --argjson n "$n" --arg sha "$sha" --arg c "$commit" 'map(if .number == $n then .state = "MERGED" | .headRefOid = $sha | .mergeCommit = {oid: $c} else . end)'
        issue="$(jq -r '.body | capture("Closes #(?<n>[0-9]+)").n // empty' <<<"$p")"
        [ -z "$issue" ] || save --argjson n "$issue" 'map(if .number == $n then .state = "CLOSED" else . end)' ;;
    *) echo "fake gh: unexpected ${args[*]}" >&2; exit 99 ;;
esac
EOF
# --- fake Orca CLI: what the skill and its adapter ask of Orca, every call logged to $ORCA_STATE/calls -------------
# worktree create --name <n> … --setup run --agent claude --surface terminal --prompt <p> [--retry-launch <op>] --json:
# a real worktree of the main checkout at $FAKE_WS/<n> (or <n>-2, … when the name is taken), its instance inst-<k>; the
# answer at once, in the shape of Orca 1.4.282 (ids invented), before the setup ends. In the background, as Orca does
# with an agent: the setup of the worktree's orca.yaml runs (set -e, in the worktree); with «setupAgentStartupPolicy:
# wait-for-setup» the agent starts — $ORCA_STATE/started_<n>: its handle and prompt — only when it ended with exit 0,
# and a failed one leaves «Setup failed (exit <code>); skipping agent startup…» instead; without the line the agent
# starts at once, beside the setup. The answer is kept under its operation id: --retry-launch <op> prints it again and
# makes nothing. $ORCA_STATE/lose-answer: Orca launches, but the caller gets agent_session_operation_unknown with the
# operation id (once). worktree ps: a row per worktree of the main checkout with worktreeInstanceId and the agent once
# started (state from state_<n>: working, done); none while it waits. reference find: the worktrees made with that
# --reference. terminal list: no agent terminal in the main checkout. repo show: Orca's default policy, no setup of
# its own. worktree rm --worktree path:<p>: removes it. Anything else — an agent launch, a worker — is an error of this
# fake and stays in the log.
cat >"$T/bin/orca" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$ORCA_STATE/calls"
S="$ORCA_STATE"
case "$1 ${2:-}" in
    "worktree create")
        name="" setup="" prompt="" retry="" ref="" i=3
        while [ "$i" -le "$#" ]; do
            j=$((i + 1))
            case "${!i}" in --name) name="${!j}" ;; --setup) setup="${!j}" ;; --prompt) prompt="${!j}" ;;
                --retry-launch) retry="${!j}" ;; --reference) ref="${!j}" ;; esac
            i=$((i + 1))
        done
        if [ -n "$retry" ]; then
            [ -f "$S/op_$retry" ] || { echo '{"id":"local","ok":false,"error":{"code":"agent_session_operation_unknown","message":"has no claim; its outcome is unknown"}}'; exit 1; }
            cat "$S/op_$retry"
            exit 0
        fi
        n="$name" k=1
        while [ -e "$FAKE_WS/$n" ]; do k=$((k + 1)); n="$name-$k"; done
        path="$FAKE_WS/$n"
        git -C "$FAKE_MAIN" fetch -q origin master
        git -C "$FAKE_MAIN" worktree add -q -B "orca/$n" "$path" origin/master || { echo '{"ok":false,"error":{"code":"create_failed"}}'; exit 1; }
        c=$(($(cat "$S/count" 2>/dev/null || echo 0) + 1))
        echo "$c" >"$S/count"
        printf '%s\n' "$path" >"$S/wt_$n"
        printf 'inst-%04d\n' "$c" >"$S/inst_$n"
        printf '%s\n' "$ref" >"$S/ref_$n"
        op="1796000000000-$(printf '%04d' "$c")" handle="term_task_$c"
        script="$(awk '/^  setup: \|$/ { f = 1; next } f && /^[^ ]|^  [^ ]/ { exit } f { sub(/^    /, ""); print }' "$path/orca.yaml" 2>/dev/null)"
        wait=no
        grep -qxE 'setupAgentStartupPolicy:[[:blank:]]+wait-for-setup[[:blank:]]*' "$path/orca.yaml" 2>/dev/null && wait=yes
        start() { jq -nc --arg h "$handle" --arg p "$prompt" --arg w "$path" '{handle: $h, prompt: $p, path: $w}' >"$S/started_$n" && echo working >"$S/state_$n"; }
        (
            if [ "$setup" = run ] && [ -n "$script" ]; then
                [ "$wait" = yes ] || start
                st=0
                (cd "$path" && bash -c "set -e
$script") >"$S/setup_out_$n" 2>&1 || st=$?
                if [ "$wait" = yes ] && [ "$st" = 0 ]; then start; fi
                [ "$wait" = no ] || [ "$st" = 0 ] || echo "Setup failed (exit $st); skipping agent startup. See the Setup terminal for details." >"$S/skipped_$n"
                echo "$st" >"$S/setup_exit_$n"
            else
                start
                echo 0 >"$S/setup_exit_$n"
            fi
        ) </dev/null >/dev/null 2>&1 &
        answer="$(jq -nc --arg p "$path" --arg n "$n" --arg i "$(cat "$S/inst_$n")" --arg h "$handle" --arg op "$op" '{id: "1", ok: true, result: {
            worktree: {id: ("repo-1::" + $p), identity: {key: ("wt2:local:" + $i), executionHostId: "local", instanceId: $i}, instanceId: $i,
                path: $p, branch: ("refs/heads/orca/" + $n), displayName: $n, createdWithAgent: "claude", baseRef: "origin/master"},
            lineage: null, workspaceLineage: null, crossStoreLineage: null,
            launch: {outcome: {kind: "terminal", handle: $h, paneKey: "tab-\($n):leaf-\($n)"}, worktreeId: ("repo-1::" + $p),
                receipt: {mode: "terminal", preferred: "terminal", reason: "requested", detail: "Started a terminal agent, as requested."},
                prompt: {delivery: "submit", outcome: "handed-to-terminal"}, operationId: $op}}}')"
        printf '%s\n' "$answer" >"$S/op_$op"
        if [ -e "$S/lose-answer" ]; then
            rm -f "$S/lose-answer"
            jq -nc --arg op "$op" '{id: "local", ok: false, error: {code: "agent_session_operation_unknown",
                message: "Orca could not confirm the launch outcome; the agent may already be running and the prompt may already be submitted.",
                data: {launchOutcome: "unknown", retrySafe: true, operationId: $op}}}'
            exit 1
        fi
        printf '%s\n' "$answer" ;;
    "worktree rm")
        path=""
        for a in "$@"; do case "$a" in path:*) path="${a#path:}" ;; esac; done
        git -C "$FAKE_MAIN" worktree remove --force "$path" || { echo '{"ok":false,"error":{"code":"remove_failed"}}'; exit 1; }
        n="${path##*/}"
        rm -f "$S/started_$n" "$S/state_$n"
        echo '{"ok":true,"result":{"removed":true}}' ;;
    "worktree ps")
        git -C "$FAKE_MAIN" worktree list --porcelain | sed -n 's/^worktree //p' | while IFS= read -r p; do
            n="${p##*/}" st=""
            [ ! -f "$S/started_$n" ] || st="$(cat "$S/state_$n" 2>/dev/null || true)"
            jq -nc --arg p "$p" --arg i "$(cat "$S/inst_$n" 2>/dev/null || echo inst-main)" --arg st "$st" '{path: $p, worktreeInstanceId: $i,
                agents: (if $st == "" then [] else [{agentType: "claude", state: $st, agentWait: null, paneKey: "tab:leaf", displayName: "Claude"}] end)}'
        done | jq -sc '{ok: true, result: {hostScope: {hostIds: ["local"], omittedHostIds: []}, truncated: false, worktrees: .}}' ;;
    "reference find")
        for f in "$S"/ref_*; do
            [ -f "$f" ] && [ "$(cat "$f")" = "$3" ] || continue
            p="$(cat "$S/wt_${f##*/ref_}")"
            [ ! -d "$p" ] || jq -nc --arg p "$p" '{workspace: {id: ("repo-1::" + $p), archived: false}}'
        done | jq -sc '{ok: true, result: {truncated: false, matches: .}}' ;;
    "terminal list") echo '{"ok":true,"result":{"terminals":[],"hostScope":{"hostIds":["local"],"omittedHostIds":[]},"truncated":false}}' ;;
    "repo show") echo '{"ok":true,"result":{"repo":{"id":"repo-1","hookSettings":{"mode":"auto","setupAgentStartupPolicy":"start-immediately","scripts":{"setup":"","archive":""}}}}}' ;;
    *) printf '{"ok":false,"error":{"code":"not_in_this_fake","message":"%s"}}\n' "$*"; exit 1 ;;
esac
EOF
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$ORCA_STATE/codex-calls"\nexit 1\n' >"$T/bin/codex"
chmod +x "$T/bin/gh" "$T/bin/orca" "$T/bin/codex"
export PATH="$T/bin:$PATH" FAKE_ORIGIN="$T/origin.git" FAKE_MAIN="$M" FAKE_WS="$T/ws"

# issue <number> <title> <body> [<created, ISO>]: a queued task of the owner.
issue() {
    [ -f "$GH_STATE/issues.json" ] || echo '[]' >"$GH_STATE/issues.json"
    jq --argjson n "$1" --arg t "$2" --arg b "$3" --arg at "${4:-2026-11-29T08:00:00Z}" \
        '. + [{number: $n, title: $t, state: "OPEN", createdAt: $at, author: {login: "owner"}, labels: [{name: "agent"}], body: $b, comments: []}]' \
        "$GH_STATE/issues.json" >"$GH_STATE/i.tmp"
    mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
}
labels_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | [.labels[].name] | sort | join(",")' "$GH_STATE/issues.json"; }
last_comment() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .comments[-1].body' "$GH_STATE/issues.json"; }
# silent <number>: three hours of silence — every comment of the issue older than that.
silent() {
    jq --argjson n "$1" 'map(if .number == $n then .comments |= map(.createdAt = "2026-01-01T00:00:00Z") else . end)' "$GH_STATE/issues.json" >"$GH_STATE/i.tmp"
    mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
}
# block_of <text> <file>: the first ```bash block of the file holding the text, de-indented.
block_of() {
    awk -v want="$1" '/^ *```bash$/ { f = 1; match($0, /^ */); ind = RLENGTH; body = ""; next }
        f && /^ *```$/ { f = 0; if (index(body, want)) { printf "%s", body; exit } next }
        f { body = body substr($0, ind + 1) "\n" }' "$2"
}
# skill_cmd <start>: the command of SKILL.md that starts with the text, up to its closing quote before the backtick.
skill_cmd() { grep -oP -- "\Q$1\E.*?\"(?=\`)" "$SKILL" | head -n 1; }
# fill <text> <placeholder>=<value>...: the text with its placeholders replaced.
fill() {
    local text="$1" kv
    shift
    for kv in "$@"; do text="${text//"${kv%%=*}"/"${kv#*=}"}"; done
    printf '%s' "$text"
}
# The installed command in the main checkout, as the skill runs it: (cd -- "<M>" && "$Q" …).
Q="$HOME/.local/bin/agent-queue"
q() { (cd -- "$M" && "$Q" "$@"); }
# wait_file <file>: until the fake Orca wrote it (its setup runs in the background), at most 20 s.
wait_file() { local _; for _ in $(seq 200); do [ -e "$1" ] && return 0; sleep 0.1; done; return 1; }

START_BLOCK="$(block_of 'Q="$HOME/.local/bin/agent-queue"' "$SKILL")"
POLICY_BLOCK="$(fill "$(block_of 'setupAgentStartupPolicy:[[:blank:]]+wait-for-setup' "$ADAPTER")" "<M>=$M" "<base>=master")"
LAUNCH_BLOCK="$(fill "$(block_of 'orca worktree create --name agent-issue-<N>' "$ADAPTER")" "<repo>=acme/shop" "<base>=master")"
ISSUE_BLOCK="$(fill "$(block_of 'orca reference find' "$ADAPTER")" "<repo>=acme/shop")"
LIVE_BLOCK="$(fill "$(block_of 'orca terminal list --json' "$ADAPTER")" "<repo>=acme/shop")"
YOURS_BLOCK="$(block_of 'echo "INSTANCE=$i"' "$ADAPTER")"
S_BLOCK="$(block_of 'issue-<N>/<start or agent>-' "$ADAPTER")"
OWN_RM="$(grep -F 'setsid -f bash -c' "$ADAPTER")"
RM_LINE="$(grep -F 'x="$(orca worktree rm --worktree path:<W> --run-hooks --json)"' "$ADAPTER")"
LAUNCH_COMMENT="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Запустил агента задачи')"
CONFIRM_STARTER="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Перехват подтверждён (<owner>): предыдущий')"
CANCEL="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Повторный захват ошибочный')"
CONFIRM_AGENT="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Перехват подтверждён (<owner>): агент задачи')"
NOT_MINE="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Задачу ведёт <its owner> — по задаче ничего не делаю (<owner>); моя worktree')"
NAMED="$(grep -oP "gh issue view <N> --repo <repo> --json comments --jq '[^']*'" "$SKILL" | head -n 1)"
NOT_STARTED="$(grep -oP '«🤖 Агент задачи в worktree [^»]*»' "$SKILL" | head -n 1 | sed 's/^«//; s/»$//')"
for what in START_BLOCK POLICY_BLOCK LAUNCH_BLOCK ISSUE_BLOCK LIVE_BLOCK YOURS_BLOCK S_BLOCK OWN_RM RM_LINE LAUNCH_COMMENT CONFIRM_STARTER CANCEL CONFIRM_AGENT NOT_MINE NAMED NOT_STARTED; do
    check "the skill and the adapter hold what this check runs: $what" [ -n "${!what}" ]
done

# starter <id> [<issue>] [claimed]: the starting session (SKILL step 1, the commands as written) in the main checkout —
# with «claimed», of an issue it claimed already (from item 3 on). It sets STARTED (the issue), AGENT and W on a launch;
# REASON otherwise («policy», «empty», «cancelled», «not-started», «launch: …»).
starter() {
    local me="$1" want="${2:-}" out code claim n owner rows row inst r="" s block
    STARTED="" AGENT="" W="" REASON=""
    code=0
    out="$(cd "$M" && ORCA_TERMINAL_HANDLE="${me#orca:}" bash -c "$POLICY_BLOCK" 2>&1)" || code=$?
    [ "$code" = 0 ] || { REASON="policy ($code): $out"; return 0; }
    code=0
    if [ "${3:-}" = claimed ]; then claim="{\"number\": $want}"
    else claim="$(q claim "$me" ${want:+"$want"} 2>"$T/claim.err")" || code=$?; fi
    [ "$code" != 3 ] || { REASON="empty"; return 0; }
    [ "$code" = 0 ] || { REASON="claim ($code): $(tail -n 1 "$T/claim.err")"; return 0; }
    n="$(jq -r .number <<<"$claim")"
    s="$(cd "$M" && bash -c "$(fill "$S_BLOCK" "<N>=$n" "<start or agent>-<UTC time of your claim or start, e.g. 20261021T141900Z>=start-$(date -u +%Y%m%dT%H%M%SZ)-$RANDOM")")"
    owner="$(q owner "$n")"
    if [ "$(jq -r .pending <<<"$owner")" = true ]; then
        out="$(cd "$M" && ORCA_TERMINAL_HANDLE="${me#orca:}" bash -c "$(fill "$LIVE_BLOCK" "<N>=$n")" 2>&1)"
        [ -z "$out" ] || { REASON="live terminal: $out"; return 0; }
    fi
    code=0
    rows="$(cd "$M" && bash -c "$(fill "$ISSUE_BLOCK" "<N>=$n")" 2>&1)" || code=$?
    if [ "$code" = 3 ]; then
        (cd "$M" && bash -c "$(fill "$CANCEL" "<N>=$n" "<repo>=acme/shop" "<owner>=$me" "<it>=$(jq -r .previous <<<"$owner")")") >/dev/null
        REASON="cancelled"
        return 0
    fi
    [ "$code" = 0 ] || { REASON="issue's worktrees ($code): $rows"; return 0; }
    while IFS= read -r row; do
        [ -n "$row" ] || continue
        inst="$(jq -r .instance <<<"$row")"
        if [ "$(cd "$M" && bash -c "$(fill "$NAMED" "<N>=$n" "<repo>=acme/shop" "<instance>=$inst")")" = 0 ]; then
            fill "$NOT_STARTED" "<name>=$(jq -r '.path | split("/") | last' <<<"$row")" "<path>=$(jq -r .path <<<"$row")" | q block "$n" - >/dev/null 2>&1
            REASON="not-started"
            return 0
        fi
    done < <(grep '^{' <<<"$rows")
    [ "$(jq -r .pending <<<"$owner")" != true ] || (cd "$M" && bash -c "$(fill "$CONFIRM_STARTER" "<N>=$n" "<repo>=acme/shop" "<owner>=$me")") >/dev/null
    for _ in 1 2 3 4; do
        code=0
        block="$(fill "$LAUNCH_BLOCK" "<N>=$n" "<owner>=$me" "<S>=$s")"
        out="$(cd "$M" && bash -c "${block/R=\"\";/R=\"$r\";}" 2>&1)" || code=$?
        case "$code" in
            0) break ;;
            3) r="${out#LAUNCH UNKNOWN: }" ;;
            *) REASON="launch ($code): $out"; return 0 ;;
        esac
    done
    [ "$code" = 0 ] || { REASON="launch unknown: $out"; return 0; }
    STARTED="$n" AGENT="$(sed -n 's/^AGENT=//p' <<<"$out")" W="$(sed -n 's/^W=//p' <<<"$out")"
    (cd "$M" && bash -c "$(fill "$LAUNCH_COMMENT" "<N>=$n" "<repo>=acme/shop" "<owner>=$me" "<handle>=${AGENT#orca:}" "<name>=${W##*/}" "<base>=master")") >/dev/null
}
# started <worktree>: the agent Orca started in it after its setup, as JSON {handle, prompt, path}; nothing when the
# setup failed (the agent never started). Waits for the end of the setup first.
started() {
    local n="${1##*/}"
    wait_file "$ORCA_STATE/setup_exit_$n" || { echo "the setup of $n never ended" >&2; return 1; }
    cat "$ORCA_STATE/started_$n" 2>/dev/null || true
}
# agent_take <worktree> <handle> <issue> <starter>: the task agent's step 1b as written; sets SA (its directory S),
# INST and TOOK (true, or the comment it left).
agent_take() {
    local w="$1" h="$2" n="$3" starter="$4" out owner
    out="$(cd "$w" && ORCA_TERMINAL_HANDLE="$h" bash -c "$START_BLOCK" 2>&1)"
    [ "$(head -n 1 <<<"$out")" = "$M" ] || { TOOK="start: $out"; return 0; }
    out="$(cd "$w" && ORCA_TERMINAL_HANDLE="$h" bash -c "$(fill "$YOURS_BLOCK" "<N>=$n")" 2>&1)"
    INST="$(sed -n 's/^INSTANCE=//p' <<<"$out")"
    [ "$(sed -n 's/^W=//p' <<<"$out")" = "$w" ] && [ -n "$INST" ] || { TOOK="your worktree: $out"; return 0; }
    SA="$(cd "$M" && bash -c "$(fill "$S_BLOCK" "<N>=$n" "<start or agent>-<UTC time of your claim or start, e.g. 20261021T141900Z>=agent-$h")")"
    owner="$(q owner "$n")"
    if [ "$(jq -r '"\(.blocked) \(.pending) \(.owner)"' <<<"$owner")" = "false false $starter" ]; then
        (cd "$M" && bash -c "$(fill "$CONFIRM_AGENT" "<N>=$n" "<repo>=acme/shop" "<owner>=orca:$h" "<starter>=$starter" "<name>=${w##*/}" "<instance>=$INST")") >/dev/null
        TOOK=true
    else
        (cd "$M" && bash -c "$(fill "$NOT_MINE" "<N>=$n" "<repo>=acme/shop" "<its owner>=$(jq -r .owner <<<"$owner")" "<owner>=orca:$h" "<name>=${w##*/}" "<instance>=$INST")") >/dev/null
        own_rm "$w" "$SA"
        TOOK="$(last_comment "$n")"
    fi
}
# own_rm <worktree> <S>: the task agent's last action, as written — its own worktree handed to Orca; waits for Orca.
own_rm() {
    (cd "$1" && bash -c "$(fill "$OWN_RM" "<M>=$M" "<W>=$1" "<S>=$2")") >/dev/null
    wait_file "$2/worktree-rm.json" && for _ in $(seq 100); do grep -q '^exit=' "$2/worktree-rm.json" && break; sleep 0.1; done
}
# work <worktree> <file> <content> <message>: the task's code in its worktree, committed and pushed to its branch.
work() { (cd -- "$1" && printf '%b' "$3" >"$2" && git add -A && git commit -qm "$4" && git push -q origin "HEAD:agent/issue-$5"); }
# full_run <worktree>: the full test command of the project, run in the worktree on the committed tree.
full_run() { (cd -- "$1" && eval "$(jq -r .tests.full "$M/.agent-queue/config.json")") >/dev/null 2>&1; }

echo "# one task from the claim to the merge by one agent: the starting session starts it, it does the rest (#54)"
issue 1 "Строка 2" "$(printf '## Запрос пользователя\n\n> Поменять строку 2.\n\n## Готово, когда\n\n- Строка 2 говорит «line two»\n- Полные тесты зелёные\n')"
starter orca:term_start
check "the starting session: setup policy ok, #1 claimed, its task agent started in agent-issue-1 (${REASON:-ok})" \
    eval '[ "$STARTED" = 1 ] && [ "$AGENT" = orca:term_task_1 ] && [ "$W" = "$FAKE_WS/agent-issue-1" ]'
check "… Orca asked once, for the worktree with Claude in a terminal and the prompt of #1 — no worker, no agent of its own, no retry" \
    eval '[ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 1 ] && grep -q "^worktree create --name agent-issue-1 --base-branch origin/master --setup run --reference https://github.com/acme/shop/issues/1 --no-parent --agent claude --surface terminal --prompt " "$ORCA_STATE/calls" && not grep -qE "orchestration|agent launch|--retry-launch" "$ORCA_STATE/calls"'
check "… its comment names the agent and the worktree, and it ends: the last comment" \
    eval 'last_comment 1 | grep -qF "🤖 Запустил агента задачи orca:term_task_1 (orca:term_start): worktree \`agent-issue-1\` от origin/master."'
# shellcheck disable=SC2034 # read by the check below (eval)
LAUNCH_1="$(started "$W")"
check "Orca started the agent only after the setup ended with exit 0, with the prompt naming #1 and the starting session" \
    eval '[ "$(cat "$ORCA_STATE/setup_exit_agent-issue-1")" = 0 ] && [ "$(jq -r .prompt <<<"$LAUNCH_1")" = "Ты агент задачи #1 очереди этого проекта, тебя запустил orca:term_start. Выполни навык agent-queue как агент задачи #1: сделай её сам, один, от начала до слияния." ]'
check "… the setup really ran in the worktree before" grep -qx "setup of agent-issue-1" "$ORCA_STATE/setup_out_agent-issue-1"
H1="term_task_1"
: >"$ORCA_STATE/calls"
agent_take "$W" "$H1" 1 orca:term_start
check "the task agent takes the task over from the starting session: its confirmation names its worktree's instance ($TOOK)" \
    eval '[ "$TOOK" = true ] && [ "$(q owner 1 | jq -r "\"\(.owner) \(.pending)\"")" = "orca:$H1 false" ] && last_comment 1 | grep -qF "worktree \`agent-issue-1\` (Orca $INST), подготовка кончилась."'
B1="$(fill "$ISSUE_BLOCK" "<N>=1")"
OUT="$(cd "$M" && bash -c "${B1/; T=0; X=\"\"/; T=0; X=\"$W\"}" 2>&1)"
check "no predecessor's worktree beside its own (X): nothing to salvage" [ "$OUT" = "writing: 0" ]
q self-check 1 >"$SA/points.json"
same '["Строка 2 говорит «line two»","Полные тесты зелёные"]' "$(jq -c '[.points[].text]' "$SA/points.json")" "step 2: the points of the task, before any work"
work "$W" app.txt 'line 1\nline two\n' "fix: строка 2" 1
printf '## Зачем\n\nСтрока 2.\n\nCloses #1\n' >"$SA/pr-body.md"
gh pr create --repo acme/shop --draft --base master --head agent/issue-1 --title "Строка 2" --body-file "$SA/pr-body.md" >/dev/null
SHA="$(git -C "$W" rev-parse HEAD)"
full_run "$W"
same "$SHA" "$(q test-result "$SHA" | jq -r .sha)" "step 4: the full run of the commit is recorded (test-result)"
q self-check 1 >"$SA/self-check.json"
jq --arg sha "$SHA" '.sha = $sha | .points[0] += {met: true, evidence: "команда: grep «line two» app.txt"} | .points[1] += {met: true, evidence: "тест: run-tests.sh, 3 passed"}' \
    "$SA/self-check.json" >"$SA/sc.tmp" && mv "$SA/sc.tmp" "$SA/self-check.json"
q self-check 1 "$SA/self-check.json" >"$SA/self-check.md"
check "step 5: the section «Самопроверка» for the PR body" eval 'grep -qx "## Самопроверка" "$SA/self-check.md" && grep -qxF "✓ Строка 2 говорит «line two»" "$SA/self-check.md"'
printf '## Зачем\n\nСтрока 2.\n\n## Проверка\n\n%s\n\n%s\n\nCloses #1\n' "$SHA" "$(cat "$SA/self-check.md")" >"$SA/pr-body.md"
q merge-lock acquire "orca:$H1" 2>/dev/null
MERGE_LINE="$(grep -F '"$Q" merge "<owner>" <N> <tested SHA> <S>/self-check.json <S>/pr-body.md' "$SKILL" | sed 's/^ *//')"
check "SKILL.md step 6 has the merge line of the self-check" [ -n "$MERGE_LINE" ]
OUT="$(bash -c "$(fill "$MERGE_LINE" "<owner>=orca:$H1" "<N>=1" "<tested SHA>=$SHA" "<S>=$SA" "<M>=$M")" 2>/dev/null)"
check "step 6, as written: merged by the full run and the self-check — no review file (${OUT//$'\n'/ })" \
    eval 'contains "$OUT" "merge-exit=0" && [ "$(head -n 1 <<<"$OUT" | jq -r ".outcome + \" \" + .tested_sha")" = "merged $SHA" ]'
check "the PR merged with the section «Самопроверка» in its body, the issue closed" \
    eval '[ "$(jq -r ".[0].state" "$GH_STATE/prs.json")" = MERGED ] && jq -r ".[0].body" "$GH_STATE/prs.json" | grep -qx "## Самопроверка" && [ "$(jq -r ".[] | select(.number == 1) | .state" "$GH_STATE/issues.json")" = CLOSED ]'
SYNC="$(q sync-main "orca:$H1" 2>/dev/null)"
same pulled "$(jq -r .action <<<"$SYNC")" "step 7: sync-main fast-forwards the main checkout"
q after-merge-done "orca:$H1" "$(jq -r .new <<<"$SYNC")" 2>/dev/null
q merge-lock release "orca:$H1" 2>/dev/null
same "line two" "$(sed -n 2p "$M/app.txt")" "… the main checkout has the change"
q release 1 2>/dev/null
own_rm "$W" "$SA"
check "step 8, last: the agent's own worktree removed by Orca, its answer kept" eval '[ ! -d "$W" ] && grep -qx "exit=0" "$SA/worktree-rm.json"'
check "from the claim to the merge Orca was asked for no worker and no other agent — one worktree with its agent, its removal" \
    eval 'not grep -qE "orchestration|agent launch|--agent( |$)" "$ORCA_STATE/calls" && grep -q "^worktree rm --worktree path:$W --run-hooks --json" "$ORCA_STATE/calls"'
check "codex never ran" [ ! -e "$ORCA_STATE/codex-calls" ]
check "no review file anywhere in the cache" eval '[ -z "$(find "$T/cache" -name "review*" -print -quit)" ]'

echo "# a task without points stops before any work (#54)"
issue 2 "Без пунктов" "$(printf '## Запрос пользователя\n\n> Сделать красиво.\n')"
starter orca:term_start
W2="$W" H2="$(started "$W2" | jq -r .handle)"
agent_take "$W2" "$H2" 2 orca:term_start
CODE=0
q self-check 2 >"$SA/points.json" 2>"$T/err" || CODE=$?
check "step 2: self-check of a task without «Готово, когда» exits 4 (exit $CODE: $(head -n 1 "$T/err"))" [ "$CODE" = 4 ]
BLOCK_TEXT="$(grep -oE '«🤖 В задаче нет раздела «Готово, когда» \(у задачи MVP — «Критерии приёмки»\): без пунктов самопроверки задачу не веду\. [^»]*»' "$SKILL" | sed 's/^«//; s/»$//')"
check "SKILL.md names the block of a task without points" contains "$BLOCK_TEXT" "без пунктов самопроверки задачу не веду"
printf '%s\n' "$BLOCK_TEXT" | q block 2 - >/dev/null 2>&1
own_rm "$W2" "$SA"
same "agent,agent:blocked" "$(labels_of 2)" "… blocked with the question to the owner, before any work"
check "… nothing of the task done: no branch on origin, the agent's worktree removed last" \
    eval 'not git --git-dir="$T/origin.git" rev-parse -q --verify refs/heads/agent/issue-2 && [ ! -d "$W2" ]'

echo "# a setup that fails — loud or silent — starts no agent; the next starting session blocks instead of starting another (#54)"
for kind in fails silent; do
    n=3; [ "$kind" = fails ] || n=4
    issue "$n" "Строка $n" "$(printf '## Готово, когда\n\n- Строка %s изменена\n' "$n")"
    touch "$ORCA_STATE/setup-$kind"
    : >"$ORCA_STATE/calls"
    starter orca:term_start
    WF="$W"
    # shellcheck disable=SC2034 # read by the check below (eval)
    LAUNCH_F="$(started "$WF")"
    rm -f "$ORCA_STATE/setup-$kind"
    check "setup-$kind: the launch answered at once, as for a good setup — but Orca started no agent (exit $(cat "$ORCA_STATE/setup_exit_${WF##*/}"): $(cat "$ORCA_STATE/skipped_${WF##*/}" 2>/dev/null))" \
        eval '[ "$STARTED" = "$n" ] && [ -z "$LAUNCH_F" ] && grep -q "^Setup failed (exit [0-9]*); skipping agent startup" "$ORCA_STATE/skipped_${WF##*/}"'
    check "setup-$kind: worktree ps shows no agent there — nobody works in an unprepared worktree, nothing claims for it" \
        eval '[ "$(orca worktree ps --agent-wait --json | jq --arg p "$WF" "[.result.worktrees[] | select(.path == \$p) | .agents[]] | length")" = 0 ] && [ "$(q owner "$n" | jq -r .owner)" = orca:term_start ]'
    silent "$n"
    : >"$ORCA_STATE/calls"
    starter orca:term_next
    check "setup-$kind, 3 hours later: the next starting session finds the worktree whose agent never started and blocks — no second agent, nothing removed ($REASON)" \
        eval '[ "$REASON" = not-started ] && [ "$(labels_of "$n")" = "agent,agent:blocked" ] && [ -d "$WF" ] && not grep -qE "^worktree (create|rm)" "$ORCA_STATE/calls"'
    check "setup-$kind: the block names the worktree and asks the owner to look at its setup" \
        eval 'last_comment "$n" | grep -qF "🤖 Агент задачи в worktree \`${WF##*/}\` не начинал работу: Orca запускает его только после подготовки worktree с кодом 0"'
    (cd "$M" && bash -c "$(fill "$RM_LINE" "<W>=$WF")") >/dev/null
done

echo "# a lost launch answer is retried by its operation id: the launch Orca made, one agent (#54)"
issue 5 "Строка 5" "$(printf '## Готово, когда\n\n- Строка 5 изменена\n')"
touch "$ORCA_STATE/lose-answer"
: >"$ORCA_STATE/calls"
starter orca:term_start
check "the starting session got «LAUNCH UNKNOWN», ran the block again with R=<operationId>, and got the agent Orca had started (${REASON:-ok}: $AGENT $W)" \
    eval '[ "$STARTED" = 5 ] && [ "$W" = "$FAKE_WS/agent-issue-5" ] && [ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 2 ] && [ "$(grep -c -- "--retry-launch 1796000000000-" "$ORCA_STATE/calls")" = 1 ]'
check "… the retry was the same command plus --retry-launch, never a fresh start: one worktree of #5, one agent" \
    eval '[ "$(grep "^worktree create" "$ORCA_STATE/calls" | sed -n 2p)" = "$(grep "^worktree create" "$ORCA_STATE/calls" | sed -n 1p | sed "s/ --json$//") --retry-launch $(sed -n "s/.*--retry-launch \([^ ]*\).*/\1/p" "$ORCA_STATE/calls") --json" ] && [ "$(find "$FAKE_WS" -maxdepth 1 -name "agent-issue-5*" | wc -l)" = 1 ] && [ -n "$(started "$W")" ]'
W5="$W"

echo "# two starting sessions give one agent of a task (#54)"
: >"$ORCA_STATE/calls"
starter orca:term_other
check "a second starting session 5 minutes later: #5 is taken — nothing to claim, nothing started (${REASON})" \
    eval '[ "$REASON" = empty ] && not grep -q "^worktree create" "$ORCA_STATE/calls"'
H5="$(started "$W5" | jq -r .handle)"
agent_take "$W5" "$H5" 5 orca:term_start
silent 5
starter orca:term_stale
check "a stale claim while the agent of #5 still works: «Повторный захват ошибочный», no second agent (${REASON})" \
    eval '[ "$REASON" = cancelled ] && [ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 0 ] && last_comment 5 | grep -qF "🤖 Повторный захват ошибочный (orca:term_stale): задачу ведёт orca:$H5"'
check "… the agent still leads it" eval '[ "$(q owner 5 | jq -r .owner)" = "orca:$H5" ]'

echo "# a silent agent taken over after 3 hours: its worktree's work salvaged by the new task agent (#54)"
work "$W5" app.txt 'line 1\nline 2\nline five\n' "feat: строка 5" 5
(cd -- "$W5" && printf 'line six\n' >>app.txt && git commit -qam "feat: строка 6" && echo draft >notes.txt && printf 'more\n' >>app.txt)
LOST="$(git -C "$W5" rev-parse HEAD)"
printf 'done\n' >"$ORCA_STATE/state_agent-issue-5"
silent 5
: >"$ORCA_STATE/calls"
starter orca:term_take
check "the starting session takes the silent task over and starts a new task agent in agent-issue-5-2 (${REASON:-ok})" \
    eval '[ "$STARTED" = 5 ] && [ "$W" = "$FAKE_WS/agent-issue-5-2" ] && last_comment 5 | grep -qF "🤖 Запустил агента задачи"'
W52="$W" H52="$(started "$W" | jq -r .handle)"
agent_take "$W52" "$H52" 5 orca:term_take
check "the new task agent leads #5 ($TOOK)" eval '[ "$TOOK" = true ] && [ "$(q owner 5 | jq -r .owner)" = "orca:$H52" ]'
B5="$(fill "$ISSUE_BLOCK" "<N>=5")"
OUT="$(cd "$M" && bash -c "${B5/; T=0; X=\"\"/; T=500; X=\"$W52\"}" 2>&1)" && CODE=0 || CODE=$?
check "its predecessor's worktree, nobody writing there, its instance printed (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(grep "^{" <<<"$OUT" | jq -r .path)" = "$W5" ] && [ "$(tail -n 1 <<<"$OUT")" = "writing: 0" ]'
# shellcheck disable=SC2034 # read by the check below (eval)
SALV="$(q salvage 5)"
check "salvage saves the commit the silent agent never pushed and its uncommitted work, from its worktree" \
    eval '[ "$(jq -r --arg p "$W5" ".worktrees[] | select(.path == \$p) | .ahead" <<<"$SALV")" = 1 ] && [ "$(jq -r --arg p "$W5" ".worktrees[] | select(.path == \$p) | .commits[0].sha" <<<"$SALV")" = "$LOST" ] && [ "$(jq -c --arg p "$W5" ".worktrees[] | select(.path == \$p) | .changed" <<<"$SALV")" = "[\"app.txt\"]" ] && [ "$(jq -c --arg p "$W5" ".worktrees[] | select(.path == \$p) | .untracked" <<<"$SALV")" = "[\"notes.txt\"]" ]'
# shellcheck disable=SC2034 # read by the check below (eval)
INST5="$(grep "^{" <<<"$OUT" | jq -r .instance)"
check "its instance is named in the thread (the silent agent's own confirmation): its worktree may go once the work is carried" \
    eval '[ "$(cd "$M" && bash -c "$(fill "$NAMED" "<N>=5" "<repo>=acme/shop" "<instance>=$INST5")")" = 1 ]'
# SKILL step 3, «Takeover»: the branch has no commit the old head lacks — reset to it, push.
(cd -- "$W52" && git fetch -q origin && git reset -q --hard "$LOST" && git push -q origin HEAD:agent/issue-5)
check "the work carried: the branch on origin holds the commit the silent agent never pushed" git --git-dir="$T/origin.git" merge-base --is-ancestor "$LOST" refs/heads/agent/issue-5
OUT="$(cd "$M" && bash -c "$(fill "$RM_LINE" "<W>=$W5" "--run-hooks --json=--run-hooks --force --json")" 2>&1)"
check "then its worktree removed by Orca ($OUT)" eval '[ ! -d "$W5" ]'
check "… still without any worker or other agent of Orca" not grep -qE "orchestration|agent launch" "$ORCA_STATE/calls"

echo "# a project whose orca.yaml lacks the setup policy: the starting session claims nothing (#54)"
issue 6 "Строка 6" "$(printf '## Готово, когда\n\n- Строка 6 изменена\n')"
(cd "$M" && sed -i '/^setupAgentStartupPolicy:/d' orca.yaml && git commit -qam "без политики" && git push -q origin master)
: >"$ORCA_STATE/calls"
starter orca:term_start
check "SETUP POLICY MISSING: nothing claimed, nothing started (${REASON:0:120})" \
    eval 'contains "$REASON" "policy (4): SETUP POLICY MISSING" && [ "$(labels_of 6)" = agent ] && not grep -q "^worktree create" "$ORCA_STATE/calls"'
(cd "$M" && printf 'setupAgentStartupPolicy: wait-for-setup\n' >>orca.yaml && git commit -qam "политика" && git push -q origin master)

echo "# a launched agent that cannot take the task: it changes nothing, says so and removes its own empty worktree (#54)"
issue 7 "Строка 7" "$(printf '## Готово, когда\n\n- Строка 7 изменена\n')"
starter orca:term_start 7
check "the starting session started the agent of #7 (${REASON:-ok})" [ "$STARTED" = 7 ]
W7="$W" H7="$(started "$W" | jq -r .handle)"
gh issue edit 7 --repo acme/shop --add-label agent:blocked >/dev/null
# shellcheck disable=SC2034 # read by the check below (eval)
LABELS7="$(labels_of 7)"
: >"$ORCA_STATE/calls"
agent_take "$W7" "$H7" 7 orca:term_start
check "the owner blocked #7 while its agent waited: the agent leads nothing, says so naming its worktree, and its worktree is gone (${TOOK:0:90})" \
    eval '[ "$TOOK" != true ] && contains "$TOOK" "по задаче ничего не делаю (orca:$H7); моя worktree \`agent-issue-7\` (Orca $INST) пустая — удаляю её." && [ ! -d "$W7" ]'
check "… no label changed, no branch pushed, the owner still the starting session" \
    eval '[ "$(labels_of 7)" = "$LABELS7" ] && not git --git-dir="$T/origin.git" rev-parse -q --verify refs/heads/agent/issue-7 && [ "$(q owner 7 | jq -r .owner)" = orca:term_start ]'

echo "# a point of the self-check not met in a task of an MVP under the autopilot: the owner's question, no Fable (#54, review 1)"
# The MVP issue #10 (agent:mvp, agent:autopilot, no label agent) and its task #11 as enqueue-plan writes it, claimed by
# the starting session already (in progress: the limits of the MVP are not this check's).
jq '. + [{number: 10, title: "MVP: магазин", state: "OPEN", createdAt: "2026-11-29T07:00:00Z", author: {login: "owner"},
        labels: [{name: "agent:mvp"}, {name: "agent:autopilot"}], comments: [],
        body: "Задача «MVP».\n\n## Только владелец\n\nНичего.\n\n## Пределы автопилота\n\n<!-- agent-queue:limits -->\n- `in_progress`: 2 — задач MVP в работе одновременно\n- `per_day`: 10 — задач MVP, взятых в работу за сутки\n- `total`: 10 — всего задач MVP\n<!-- /agent-queue:limits -->\n"},
    {number: 11, title: "Форма имени", state: "OPEN", createdAt: "2026-11-29T07:10:00Z", author: {login: "owner"},
        labels: [{name: "agent"}, {name: "agent:in-progress"}],
        body: "<!-- agent-queue:mvp-task mvp=10 key=name stage=1 -->\nMVP: #10\n\n## Что сделать\n\nФорма имени.\n\n## Критерии приёмки\n\n- Тест: форма сохраняет имя\n- Тест: пустое имя — ошибка под полем\n\n## Пакеты\n\nНовых пакетов задача не ставит.\n",
        comments: [{author: {login: "owner"}, body: "🤖 Взял в работу (orca:term_start). Ветка: `agent/issue-11`.", createdAt: "2026-11-29T08:00:00Z"}]}]' \
    "$GH_STATE/issues.json" >"$GH_STATE/i.tmp" && mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
: >"$ORCA_STATE/calls"
starter orca:term_start 11 claimed
check "the starting session starts the agent of #11 (${REASON:-ok})" [ "$STARTED" = 11 ]
W11="$W" H11="$(started "$W" | jq -r .handle)"
agent_take "$W11" "$H11" 11 orca:term_start
q self-check 11 >"$T/points-11.json"
same '"Критерии приёмки" 2' "$(jq -c '.section, (.points | length)' "$T/points-11.json" | paste -sd ' ')" "the points of a task of the MVP plan: its «Критерии приёмки»"
work "$W11" form.txt 'name form\n' "feat: форма имени" 11
SHA11="$(git -C "$W11" rev-parse HEAD)"
full_run "$W11"
jq --arg sha "$SHA11" '.sha = $sha | .points[0] += {met: true, evidence: "тест: run-tests.sh"} | .points[1] += {met: false, evidence: "ошибки под полем нет: форма её не показывает"}' \
    "$T/points-11.json" >"$T/sc-11.json"
CODE=0
q self-check 11 "$T/sc-11.json" >/dev/null 2>"$T/err" || CODE=$?
check "step 5: the point not met — self-check exits 4 and names it (exit $CODE)" eval '[ "$CODE" = 4 ] && grep -qF "points[1]: not met" "$T/err"'
AP="$(q autopilot task 11)"
same "true 10" "$(jq -r '"\(.autopilot) \(.mvp)"' <<<"$AP")" "step 9, «Autopilot first»: the task is under the autopilot of #10"
REF="$KIT_ROOT/skill/agent-queue/references/autopilot.md"
check "references/autopilot.md: a point of the self-check not met is blocked for the owner, Fable never decides it" \
    grep -qF '| a task without points (step 2), a point of the self-check not met or not checkable (step 5) | block: the points of a task are the owner'"'"'s — Fable never decides them |' "$REF"
BLOCK_REASON="$(grep -oF '«Автопилот: пункт самопроверки не выполнен — решает владелец»' "$REF" | sed 's/^«//; s/»$//')"
check "references/autopilot.md names the reason of the block" [ -n "$BLOCK_REASON" ]
printf '🤖 Пункт самопроверки не выполнен на %s: «Тест: пустое имя — ошибка под полем» — ошибки под полем нет: форма её не показывает. Как показывать ошибку пустого имени? %s.\n\nОтветьте в комментарии и снимите метку `agent:blocked` — задача вернётся в очередь.\n' \
    "$SHA11" "$BLOCK_REASON" | q block 11 - >/dev/null 2>&1
own_rm "$W11" "$SA"
same "agent,agent:blocked" "$(labels_of 11)" "… the task blocked for the owner: agent:blocked, not in progress, no agent:split"
check "… with the question to the owner and the reason of the autopilot" \
    eval 'last_comment 11 | grep -qF "Как показывать ошибку пустого имени?" && last_comment 11 | grep -qF "Автопилот: пункт самопроверки не выполнен — решает владелец"'
check "… no decision of Fable in the task or in the MVP's log, no hand-over to splitting" \
    eval '! { jq -r ".[] | select(.number == 10 or .number == 11) | .comments[].body" "$GH_STATE/issues.json" | grep -qE "^🤖 (Решение по|Отдано на деление)"; } && not grep -q "agent:split" "$GH_STATE/calls.log"'
printf '## Зачем\n\nФорма.\n\nCloses #11\n' >"$T/pr-11.md"
gh pr create --repo acme/shop --draft --base master --head agent/issue-11 --title "Форма имени" --body-file "$T/pr-11.md" >/dev/null
q merge-lock acquire "orca:$H11" 2>/dev/null
CODE=0
OUT="$(q merge "orca:$H11" 11 "$SHA11" "$T/sc-11.json" "$T/pr-11.md" 2>/dev/null)" || CODE=$?
q merge-lock release "orca:$H11" 2>/dev/null
check "… and merge refuses that self-check: nothing merged (exit $CODE: $(jq -r .check <<<"$OUT" 2>/dev/null))" \
    eval '[ "$CODE" = 4 ] && [ "$(jq -r .check <<<"$OUT")" = self-check ] && [ "$(jq -r ".[] | select(.headRefName == \"agent/issue-11\") | .state" "$GH_STATE/prs.json")" = OPEN ]'
check "… the agent's worktree removed only after the block, its work on the branch" eval '[ ! -d "$W11" ] && git --git-dir="$T/origin.git" rev-parse -q --verify refs/heads/agent/issue-11 >/dev/null'
check "… without any worker or other agent of Orca" not grep -qE "orchestration|agent launch" "$ORCA_STATE/calls"

finish
