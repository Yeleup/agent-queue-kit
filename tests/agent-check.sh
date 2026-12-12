#!/usr/bin/env bash
# Check of one agent per task (rule v10, #54; the owner's decisions of 30.11.2026), end to end with a fake gh and a fake
# Orca CLI: the commands of the skill agent-queue and of its Orca adapter, run as written. The starting session — the
# run of the automation in the main checkout — checks that the config names the setup of a task's worktree
# (`agent-queue worktree-setup --check`: the key worktree_setup), claims the task, checks that no agent of it works and
# that the task is still its own, starts its one task agent — Orca makes the task's worktree with the agent, without a
# setup of its own (`orca worktree create … --setup skip --agent claude --surface terminal --prompt …`) — and records
# the launch; every write of it that decides who leads the task goes through `agent-queue starter`, under the lock of
# claim, against the thread read then. The task agent, in that worktree, takes the task over (`agent-queue confirm`:
# only while its starter leads, only for the launch its starter recorded; its confirmation names its worktree's Orca
# instance), reads the points (self-check) — a task without points stops here, before any setup —, runs the setup of its
# worktree (`agent-queue worktree-setup`: the config's worktree_setup, synchronously, with its exit code), commits and
# pushes, runs the full tests, checks every point, merges by the full run and the self-check, updates the main checkout
# and hands the end to the kit (`agent-queue finish`: only its own confirmed Orca instance of a merged task; Orca removes
# it, then worktree_cleanup, then the final comment in safe words, the raw output kept local). Orca is never asked for a
# worker or another agent, codex never runs and no review file is written.
#
# The fake Orca models what probes of the real Orca 1.4.282 showed and its installed code says: the answer of `create
# --agent` comes in seconds; with --setup skip Orca runs no setup and starts the agent at once; a lost answer is
# agent_session_operation_unknown with error.data.operationId, and the same command with --retry-launch gives that
# launch's answer; worktree ps rows carry worktreeInstanceId and identity {key: wt2:<host>:<instance>}; `worktree rm
# --worktree identity:<key>` removes that very instance; with --run-hooks a failed archive hook is the error
# worktree_archive_hook_failed whose message carries the hook's output.
#
# Scenarios: one task from the claim to the merge by one agent; a task without points stopped before any setup (review
# round 1, finding 4); a setup that fails (loud or silent); a config without worktree_setup — the starting session claims
# nothing; a lost launch answer retried by its operation id; two starting sessions, and a stale claim while the agent
# that leads works — cancelled for it by its instance; a silent agent taken over after 3 hours; a worktree of an earlier
# kit version; an agent that cannot take the task over; the hand-over under the lock of claim, a release of the kit
# waiting for it; stale writes of a starting session refused; a claim between the right to start and the launch — one
# agent; a launched agent not yet confirmed while another session claims — waited for, never cancelled for (finding 3);
# a launch never recorded — the agent takes nothing; a block of a starting session after its agent confirmed — refused
# (finding 2); finish refused for an open task, another owner and a replaced instance, an archive hook that refuses with
# private output that stays local, a failing jq after the removal (findings 6, 7, 10, 11); a point of the self-check not
# met under the autopilot; a new attempt under the autopilot that runs the setup again for the new base (finding 5).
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
# confirm waits for the record of the launch in steps of a second here, at most 5 s (300 in the kit).
export AGENT_QUEUE_CONFIRM_STEP_SECONDS=1 AGENT_QUEUE_CONFIRM_WAIT_SECONDS=5
export GIT_AUTHOR_NAME=agent GIT_AUTHOR_EMAIL=agent@example.com GIT_COMMITTER_NAME=agent GIT_COMMITTER_EMAIL=agent@example.com
mkdir -p "$HOME/.local/bin" "$T/bin" "$GH_STATE" "$ORCA_STATE" "$T/ws"
# The installed command, as the skill runs it: ~/.local/bin/agent-queue.
ln -s "$KIT_ROOT/bin/agent-queue" "$HOME/.local/bin/agent-queue"
SKILL="$KIT_ROOT/skill/agent-queue/SKILL.md"
ADAPTER="$KIT_ROOT/skill/agent-queue/references/orca.md"
AUTOPILOT_REF="$KIT_ROOT/skill/agent-queue/references/autopilot.md"
REAL_JQ="$(command -v jq)"
export REAL_JQ

# --- the project: a bare origin, its main checkout M with the config, the recorder and the full test command ---------
git init -q --bare -b master "$T/origin.git"
M="$T/shop"
git init -q -b master "$M"
# The setup of a task's worktree, the key worktree_setup of the config (the owner's answer of 30.11.2026): a line of
# output, the worktree's name into $ORCA_STATE/setup-ran (who ran a setup, and where), a second, and — when the test
# asks — the failure of make (exit 2) or a silent exit 3; it copies config.example to config.local when the base has one
# and marks the worktree «prepared». The kit runs it as it is, in the worktree.
SETUP_CMD='echo "setup of ${PWD##*/}"; echo "${PWD##*/}" >>"$ORCA_STATE/setup-ran"; sleep 1
[ ! -e "$ORCA_STATE/setup-fails" ] || { echo "make: *** [bootstrap] Error 2"; exit 2; }
[ ! -e "$ORCA_STATE/setup-silent" ] || exit 3
[ ! -e config.example ] || cp config.example config.local
echo "$PWD" >prepared'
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
    # worktree_cleanup: what is left of the task worktrees when it runs, and a line report_if names — by a pattern of
    # jq's engine ((?i) is no ERE: grep -E would not find it).
    jq -n --arg cache "$T/cache" --arg ws "$T/ws" --arg setup "$SETUP_CMD" '{version: 1, project: "shop", repo: "acme/shop", base_branch: "master",
        cache_dir: $cache, tests: {full: "TEST_RESULT_DIR=\($cache)/test-results bash run-tests.sh", recorder: "rec.sh"},
        data_rule: "Invented data only.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"},
        worktree_setup: {run: $setup},
        worktree_cleanup: {run: "ls -1 \($ws) >>\($cache)/cleanup-saw; echo ---- >>\($cache)/cleanup-saw; echo \"stale network: shop_old\"",
            report_if: "(?i)^STALE network", hint: "Сети удаляются командой make prune."}}' >.agent-queue/config.json
    printf '# Правила задач\n\nТесты — только run-tests.sh.\n' >.agent-queue/task-rules.md
    # orca.yaml: the archive hook Orca runs when it removes a worktree, and a setup of its own for Orca's own worktrees,
    # which the kit never runs for a task (the mark «from-orca-yaml» never appears).
    printf '%s\n' 'scripts:' '  setup: |' '    touch from-orca-yaml' '  archive: |' '    true' >orca.yaml
    printf 'prepared\nconfig.local\nfrom-orca-yaml\n' >.gitignore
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
        view="$(jq -c --argjson n "$n" '.[] | select(.number == $n)' "$S/issues.json" | out)"
        # $S/pause-view: the next read of the ownership (author,labels,comments) is read, then held back — $S/paused —
        # until $S/go: its reader acts on what it read then, whatever happens meanwhile.
        if [ "$json" = author,labels,comments ] && [ -e "$S/pause-view" ]; then
            rm -f "$S/pause-view"
            touch "$S/paused"
            for _ in $(seq 200); do [ -e "$S/go" ] && break; sleep 0.1; done
        fi
        printf '%s\n' "$view" ;;
    "issue edit")
        n="${args[2]}"
        save --argjson n "$n" --argjson add "$(printf '%s\n' "${add[@]+"${add[@]}"}" | jq -R . | jq -s 'map(select(. != ""))')" \
            --argjson remove "$(printf '%s\n' "${remove[@]+"${remove[@]}"}" | jq -R . | jq -s 'map(select(. != ""))')" '
            map(if .number == $n then .labels = ([.labels[] | select(.name as $l | $remove | index([$l]) | not)] + [$add[] | {name: .}] | unique_by(.name)) else . end)' ;;
    "issue comment" | "issue close")
        n="${args[2]}"
        [ -z "$body_file" ] || body="$(if [ "$body_file" = - ]; then cat; else cat -- "$body_file"; fi)"
        # $S/comment-fails: the next comments that hold its text fail, nothing posted (a count of failures left in
        # $S/comment-fails-left, 1 by default); $S/comment-answer-lost: the next comment that holds its text is posted,
        # but its answer fails (once).
        if [ "${args[1]}" = comment ] && [ -s "$S/comment-fails" ] && [[ "$body" == *"$(cat "$S/comment-fails")"* ]]; then
            left="$(cat "$S/comment-fails-left" 2>/dev/null || echo 1)"
            if [ "$left" -gt 0 ]; then echo $((left - 1)) >"$S/comment-fails-left"; echo "fake gh: HTTP 502" >&2; exit 1; fi
        fi
        [ -z "$body" ] || save --argjson n "$n" --arg b "$body" --arg at "$(now)" \
            'map(if .number == $n then .comments += [{author: {login: "owner"}, body: $b, createdAt: $at}] else . end)'
        [ "${args[1]}" != close ] || save --argjson n "$n" 'map(if .number == $n then .state = "CLOSED" else . end)'
        if [ "${args[1]}" = comment ] && [ -s "$S/comment-answer-lost" ] && [[ "$body" == *"$(cat "$S/comment-answer-lost")"* ]]; then
            rm -f "$S/comment-answer-lost"; echo "fake gh: connection reset" >&2; exit 1
        fi ;;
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
# worktree create --name <n> … --setup skip --agent claude --surface terminal --prompt <p> [--retry-launch <op>] --json:
# a real worktree of the main checkout at $FAKE_WS/<n> (or <n>-2, … when the name is taken), its instance inst-<k>; the
# answer at once, in the shape of Orca 1.4.282 (ids invented). With --setup skip Orca runs no setup and starts the
# agent at once — $ORCA_STATE/started_<n>: its handle and prompt; any other --setup would have Orca run its own setup
# beside the agent ($ORCA_STATE/orca-setup_<n>: never expected). The answer is kept under its operation id:
# --retry-launch <op> prints it again and makes nothing. $ORCA_STATE/lose-answer: Orca launches, but the caller gets
# agent_session_operation_unknown with the operation id (once); $ORCA_STATE/lose-always: every answer is lost, a retry's
# too. worktree ps: a row per worktree of the main checkout with worktreeInstanceId and identity {key, executionHostId,
# instanceId} (inst-old-<name> for one Orca did not make here; $ORCA_STATE/inst_<name> holds the instance) and the agent
# once started (state from state_<n>: working, done). reference find: the worktrees made with that --reference. terminal
# list: the agent terminals of $ORCA_STATE/main-terminals.json (none without it); terminal wait --for tui-idle: a
# timeout for a terminal $ORCA_STATE/working-<handle> marks as working, ok otherwise. worktree rm --worktree
# identity:<key> | path:<p>: removes it — an identity key matches the instance it names, never another one at its path;
# $ORCA_STATE/archive-fails: its archive hook fails, Orca refuses with worktree_archive_hook_failed and a message that
# carries the hook's output (an invented private marker), and the worktree stays; $ORCA_STATE/rm-answer-lost: Orca
# removes it, but its caller gets no answer (exit 1). As Orca 1.4.287, it never removes a worktree for a call from a
# terminal of that worktree — the caller's terminal is ORCA_TERMINAL_HANDLE, also in a process of its own (setsid): the
# terminal of the agent Orca started there, or one terminal create opened there — and refuses with
# caller_terminal_in_target_workspace, nothing removed; every call's terminal goes to $ORCA_STATE/rm-callers. terminal
# create --worktree path:<p> [--title <t>] --command <c> --json: a terminal of that workspace (the main checkout or a
# worktree of it; another path: selector_not_found), its handle term_shell_<k>: the command is typed into its login
# shell — bash -c, in <p>, with ORCA_TERMINAL_HANDLE of the new terminal —, and the shell waits for more input after it:
# the terminal would stay open — the shell came back for more ($ORCA_STATE/terminal-open-<h>) — unless the command ended
# the shell; $ORCA_STATE/terminal-ended-<h> once this model is over; its output in terminal-out-<h>, the last handle in
# last-terminal.
# $ORCA_STATE/terminal-refused: Orca refuses (runtime_unavailable), no terminal; $ORCA_STATE/terminal-lost: the
# terminal opens, but its caller gets an error (runtime_timeout, exit 1), as a lost connection does. $ORCA_STATE/ps-gate:
# a worktree ps waits ($ORCA_STATE/ps-held) until the gate is gone — finish held before its first stage is recorded.
# Rows of worktree ps carry each agent's terminal handle in `address`, as Orca's do. Anything else — repo show, an agent
# launch, a worker — is an error of this fake and stays in the log.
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
        lost() {
            jq -nc --arg op "$1" '{id: "local", ok: false, error: {code: "agent_session_operation_unknown",
                message: "Orca could not confirm the launch outcome; the agent may already be running and the prompt may already be submitted.",
                data: {launchOutcome: "unknown", retrySafe: true, operationId: $op}}}'
            exit 1
        }
        if [ -n "$retry" ]; then
            [ ! -e "$S/lose-always" ] || lost "$retry"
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
        [ "$setup" = skip ] || echo "$setup" >"$S/orca-setup_$n"
        jq -nc --arg h "$handle" --arg p "$prompt" --arg w "$path" '{handle: $h, prompt: $p, path: $w}' >"$S/started_$n"
        echo working >"$S/state_$n"
        answer="$(jq -nc --arg p "$path" --arg n "$n" --arg i "$(cat "$S/inst_$n")" --arg h "$handle" --arg op "$op" '{id: "1", ok: true, result: {
            worktree: {id: ("repo-1::" + $p), identity: {key: ("wt2:local:" + $i), executionHostId: "local", instanceId: $i}, instanceId: $i,
                path: $p, branch: ("refs/heads/orca/" + $n), displayName: $n, createdWithAgent: "claude", baseRef: "origin/master"},
            lineage: null, workspaceLineage: null, crossStoreLineage: null,
            launch: {outcome: {kind: "terminal", handle: $h, paneKey: "tab-\($n):leaf-\($n)"}, worktreeId: ("repo-1::" + $p),
                receipt: {mode: "terminal", preferred: "terminal", reason: "requested", detail: "Started a terminal agent, as requested."},
                prompt: {delivery: "submit", outcome: "handed-to-terminal"}, operationId: $op}}}')"
        printf '%s\n' "$answer" >"$S/op_$op"
        [ ! -e "$S/lose-always" ] || lost "$op"
        if [ -e "$S/lose-answer" ]; then
            rm -f "$S/lose-answer"
            lost "$op"
        fi
        printf '%s\n' "$answer" ;;
    "worktree rm")
        path=""
        for a in "$@"; do
            case "$a" in
                path:*) path="${a#path:}" ;;
                identity:wt2:local:*)
                    for f in "$S"/inst_*; do
                        [ "$(cat "$f")" = "${a#identity:wt2:local:}" ] && path="$(git -C "$FAKE_MAIN" worktree list --porcelain | sed -n 's/^worktree //p' | grep -x ".*/${f##*/inst_}" || true)"
                    done ;;
            esac
        done
        [ -n "$path" ] || { echo '{"id":"1","ok":false,"error":{"code":"selector_not_found","message":"No worktree matches the selector."}}'; exit 1; }
        caller="${ORCA_TERMINAL_HANDLE:-}"
        printf '%s %s\n' "${caller:--}" "${path##*/}" >>"$S/rm-callers"
        if [ -n "$caller" ] && { { [ -f "$S/started_${path##*/}" ] && [ "$(jq -r .handle "$S/started_${path##*/}")" = "$caller" ]; } \
            || [ "$(cat "$S/terminal-path-$caller" 2>/dev/null)" = "$path" ]; }; then
            jq -nc --arg h "$caller" --arg p "$path" '{id: "1", ok: false, error: {code: "caller_terminal_in_target_workspace",
                message: ("orca worktree rm would stop the terminal running it (" + $h + "): that terminal belongs to the workspace being removed, " + $p + ". Nothing was removed."),
                data: {nextSteps: ["Run the same command from a terminal in another workspace."]}}}'
            exit 1
        fi
        if [ -e "$S/archive-fails" ]; then
            jq -nc --arg p "$path" '{id: "1", ok: false, error: {code: "worktree_archive_hook_failed",
                message: ("Archive hook failed for worktree: " + $p + " — exited 2. Nothing was stopped, deleted or deregistered. Fix the hook and retry, or delete anyway with an explicit waiver — \"Delete Anyway\" in the app, or --allow-failed-archive-hook on the CLI. make: *** [archive] Error 2: volume of client PRIVATE-MARKER-4471 is busy")}}'
            exit 1
        fi
        git -C "$FAKE_MAIN" worktree remove --force "$path" || { echo '{"ok":false,"error":{"code":"remove_failed"}}'; exit 1; }
        n="${path##*/}"
        rm -f "$S/started_$n" "$S/state_$n"
        echo "$n" >>"$S/removed"
        [ ! -e "$S/rm-answer-lost" ] || exit 1
        echo '{"ok":true,"result":{"removed":true}}' ;;
    "worktree ps")
        if [ -e "$S/ps-gate" ]; then
            touch "$S/ps-held"
            for _ in $(seq 300); do [ -e "$S/ps-gate" ] || break; sleep 0.1; done
        fi
        git -C "$FAKE_MAIN" worktree list --porcelain | sed -n 's/^worktree //p' | while IFS= read -r p; do
            n="${p##*/}" st="" h=""
            [ ! -f "$S/started_$n" ] || { st="$(cat "$S/state_$n" 2>/dev/null || true)"; h="$(jq -r .handle "$S/started_$n")"; }
            jq -nc --arg p "$p" --arg i "$(cat "$S/inst_$n" 2>/dev/null || echo "inst-old-$n")" --arg st "$st" --arg h "$h" '{path: $p, worktreeInstanceId: $i,
                identity: {key: ("wt2:local:" + $i), executionHostId: "local", instanceId: $i},
                agents: (if $st == "" then [] else [{agentType: "claude", state: $st, agentWait: null, paneKey: "tab:leaf", displayName: "Claude", address: $h}] end)}'
        done | jq -sc '{ok: true, result: {hostScope: {hostIds: ["local"], omittedHostIds: []}, truncated: false, worktrees: .}}' ;;
    "reference find")
        for f in "$S"/ref_*; do
            [ -f "$f" ] && [ "$(cat "$f")" = "$3" ] || continue
            p="$(cat "$S/wt_${f##*/ref_}")"
            [ ! -d "$p" ] || jq -nc --arg p "$p" '{workspace: {id: ("repo-1::" + $p), archived: false}}'
        done | jq -sc '{ok: true, result: {truncated: false, matches: .}}' ;;
    "terminal list")
        jq -nc --slurpfile t <(cat "$S/main-terminals.json" 2>/dev/null || echo '[]') '{ok: true, result: {terminals: $t[0], hostScope: {hostIds: ["local"], omittedHostIds: []}, truncated: false}}' ;;
    "terminal create")
        sel="" cmd="" i=3
        while [ "$i" -le "$#" ]; do
            j=$((i + 1))
            case "${!i}" in --worktree) sel="${!j}" ;; --command) cmd="${!j}" ;; esac
            i=$((i + 1))
        done
        [ ! -e "$S/terminal-refused" ] || { echo '{"id":"1","ok":false,"error":{"code":"runtime_unavailable","message":"Orca is not running."}}'; exit 1; }
        p="${sel#path:}"
        [ "$p" != "$sel" ] && git -C "$FAKE_MAIN" worktree list --porcelain | grep -qxF "worktree $p" \
            || { echo '{"id":"1","ok":false,"error":{"code":"selector_not_found","message":"No worktree matches the selector."}}'; exit 1; }
        k=$(($(cat "$S/terminal-count" 2>/dev/null || echo 0) + 1))
        echo "$k" >"$S/terminal-count"
        h="term_shell_$k"
        printf '%s\n' "$p" >"$S/terminal-path-$h"
        printf '%s\n' "$h" >"$S/last-terminal"
        (cd "$p" && export ORCA_TERMINAL_HANDLE="$h" && { bash -c "$cmd"$'\n'"touch '$S/terminal-open-$h'"; touch "$S/terminal-ended-$h"; }) </dev/null >"$S/terminal-out-$h" 2>&1 &
        [ ! -e "$S/terminal-lost" ] || { echo '{"id":"1","ok":false,"error":{"code":"runtime_timeout","message":"Timed out waiting for the Orca runtime."}}'; exit 1; }
        jq -nc --arg h "$h" --arg p "$p" '{id: "1", ok: true, result: {terminal: {handle: $h, worktreePath: $p}}}' ;;
    "terminal wait")
        h=""
        for a in "$@"; do [ "${prev:-}" != --terminal ] || h="$a"; prev="$a"; done
        if [ -e "$S/working-$h" ]; then echo '{"ok":false,"error":{"code":"timeout","message":"still working"}}'; exit 1; fi
        echo '{"ok":true,"result":{"idle":true}}' ;;
    *) printf '{"ok":false,"error":{"code":"not_in_this_fake","message":"%s"}}\n' "$*"; exit 1 ;;
esac
EOF
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$ORCA_STATE/codex-calls"\nexit 1\n' >"$T/bin/codex"
# Fake Orca CLI of the artifacts and the built-in browser (ORCA_CLI_COMMAND): artifacts list answers
# $ORCA_STATE/artifacts.json; tab create, wait, goto and tab close answer ok (logged to $ORCA_STATE/browser-calls); eval
# of the frame's iframe gives $ORCA_STATE/picture-src (no iframe when it is empty), eval of the loaded file's status
# and text gives $ORCA_STATE/picture-file («<status> <characters>»).
cat >"$T/bin/orca-ide" <<'EOF'
#!/usr/bin/env bash
S="$ORCA_STATE"
printf '%s\n' "$*" >>"$S/browser-calls"
case "$1 ${2:-}" in
    "artifacts list") cat "$S/artifacts.json" ;;
    "tab create") echo '{"ok":true,"result":{"browserPageId":"page-picture"}}' ;;
    "tab close" | "wait --page" | "goto --page") echo '{"ok":true,"result":{}}' ;;
    "eval --page")
        case "$*" in
            *iframe*) jq -nc --arg s "$(cat "$S/picture-src" 2>/dev/null)" '{ok: true, result: {origin: "x", result: $s}}' ;;
            *performance*) read -r st tx <"$S/picture-file"; jq -nc --argjson s "$st" --argjson t "$tx" '{ok: true, result: {origin: "x", result: ({status: $s, text: $t} | tojson)}}' ;;
            *) echo '{"ok":false,"error":{"code":"not_in_this_fake"}}'; exit 1 ;;
        esac ;;
    *) echo '{"ok":false,"error":{"code":"not_in_this_fake"}}'; exit 1 ;;
esac
EOF
# jq that fails, as a broken tool would, when $ORCA_STATE/jq-fails names a text of its program; the real jq otherwise.
cat >"$T/bin/jq" <<'EOF'
#!/usr/bin/env bash
if [ -s "$ORCA_STATE/jq-fails" ]; then
    for a in "$@"; do [[ "$a" != *"$(cat "$ORCA_STATE/jq-fails")"* ]] || { echo "jq: error (fake): out of memory" >&2; exit 5; }; done
fi
exec "$REAL_JQ" "$@"
EOF
chmod +x "$T/bin/gh" "$T/bin/orca" "$T/bin/orca-ide" "$T/bin/codex" "$T/bin/jq"
export PATH="$T/bin:$PATH" FAKE_ORIGIN="$T/origin.git" FAKE_MAIN="$M" FAKE_WS="$T/ws" ORCA_CLI_COMMAND="$T/bin/orca-ide"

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
comment_count() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .comments | length' "$GH_STATE/issues.json"; }
# silent <number>: three hours of silence — every comment of the issue older than that.
silent() {
    jq --argjson n "$1" 'map(if .number == $n then .comments |= map(.createdAt = "2026-01-01T00:00:00Z") else . end)' "$GH_STATE/issues.json" >"$GH_STATE/i.tmp"
    mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
}
# merged_by_hand <number>: the task merged and closed as GitHub would show it after `merge` (a MERGED PR of its branch).
merged_by_hand() {
    jq --argjson n "$1" 'map(if .number == $n then .state = "CLOSED" else . end)' "$GH_STATE/issues.json" >"$GH_STATE/i.tmp"
    mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
    [ -f "$GH_STATE/prs.json" ] || echo '[]' >"$GH_STATE/prs.json"
    jq --argjson n "$1" '. + [{number: (500 + $n), state: "MERGED", isDraft: false, headRefName: "agent/issue-\($n)", baseRefName: "master", body: "", mergeCommit: null}]' \
        "$GH_STATE/prs.json" >"$GH_STATE/p.tmp"
    mv "$GH_STATE/p.tmp" "$GH_STATE/prs.json"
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
# wait_file <file>: until it exists, at most 20 s.
wait_file() { local _; for _ in $(seq 200); do [ -e "$1" ] && return 0; sleep 0.1; done; return 1; }
# skill_code <start> [file]: the inline code of SKILL.md (or the file) that starts with the text, up to its closing backtick.
skill_code() { grep -oP -- "\Q$1\E[^\`]*" "${2:-$SKILL}" | head -n 1; }
# skill_quote <start>: the comment text of SKILL.md in «…» that starts with the text (nested «» kept), without its marks.
skill_quote() { grep -oP -- "«\Q$1\E(?:[^«»]|«[^«»]*»)*»" "$SKILL" | head -n 1 | sed 's/^«//; s/»$//'; }
# run_q <skill command> <placeholder>=<value>...: a queue command of the skill as written, the installed command for "$Q".
run_q() {
    local cmd="$1"
    shift
    bash -c "$(fill "$cmd" "<M>=$M" '"$Q"=~/.local/bin/agent-queue' "$@")"
}

START_BLOCK="$(block_of 'Q="$HOME/.local/bin/agent-queue"' "$SKILL")"
LAUNCH_BLOCK="$(fill "$(block_of 'orca worktree create --name agent-issue-<N>' "$ADAPTER")" "<repo>=acme/shop" "<base>=master")"
ISSUE_BLOCK="$(fill "$(block_of 'orca reference find' "$ADAPTER")" "<repo>=acme/shop")"
LIVE_BLOCK="$(fill "$(block_of 'orca terminal list --json' "$ADAPTER")" "<repo>=acme/shop")"
YOURS_BLOCK="$(block_of 'echo "KEY=' "$ADAPTER")"
S_BLOCK="$(block_of 'issue-<N>/<start or agent>-' "$ADAPTER")"
# The task agent's own worktree, its last action: blocks of the adapter that ask Orca for a terminal of the main checkout.
OWN_BLOCK="$(block_of "'\$S/worktree-rm.json' '\$K' '\$S/cleanup.log'; exit" "$ADAPTER")"
FINISH_BLOCK="$(block_of 'finish "$3" "$4" "$5" "$6"' "$ADAPTER")"
RM_LINE="$(grep -F 'x="$(orca worktree rm --worktree identity:<key> --run-hooks --json)"' "$ADAPTER")"
# shellcheck disable=SC2034 # read through ${!what}
PICTURE_BLOCK="$(block_of 'artifacts list ${c:+--cursor' "$ADAPTER")"
# shellcheck disable=SC2034 # read through ${!what}
OPENS_BLOCK="$(block_of 'echo "OPENS: $L' "$ADAPTER")"
SETUP_CHECK="$(skill_code '(cd -- "<M>" && "$Q" worktree-setup --check)')"
SETUP_RUN="$(skill_code '(cd -- "<M>" && "$Q" worktree-setup "<W>" "<S>/setup.log")')"
CONFIRM_CMD="$(skill_code '(cd -- "<M>" && "$Q" confirm "<owner>" <N> "<starter>" "<name>" "<instance>")')"
TAKEOVER="$(skill_code '(cd -- "<M>" && "$Q" starter "<owner>" <N> takeover)')"
CANCEL_TERM="$(skill_code '(cd -- "<M>" && "$Q" starter "<owner>" <N> cancel "orca:<handle>")')"
CANCEL_PREV="$(skill_code '(cd -- "<M>" && "$Q" starter "<owner>" <N> cancel "<previous>" "<instance>")')"
ATTEMPT="$(skill_code '(cd -- "<M>" && "$Q" starter "<owner>" <N> attempt)')"
LAUNCHED="$(skill_code '(cd -- "<M>" && "$Q" starter "<owner>" <N> launched "<attempt>" "orca:<handle>" "<name>" "<instance>")')"
LAUNCH_FAILED="$(skill_code '(cd -- "<M>" && "$Q" starter "<owner>" <N> failed "<attempt>" -)')"
# shellcheck disable=SC2034 # read through ${!what}
STARTER_BLOCK="$(skill_code '(cd -- "<M>" && "$Q" starter "<owner>" <N> block -)')"
POINTS_CMD="$(skill_code '(cd -- "<M>" && "$Q" self-check <N>) > <S>/points.json')"
NOT_MINE="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Задачу ведёт <its owner> — по задаче ничего не делаю (<owner>); моя worktree')"
NO_RIGHT="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Задачу ведёт <its owner> — по задаче ничего не делаю (<owner>)')"

SETUP_FAILED="$(skill_quote '🤖 Подготовка worktree `<name>` не прошла')"
NO_POINTS="$(skill_quote '🤖 В задаче нет раздела «Готово, когда»')"
NEW_ATTEMPT_RESET="$(skill_code 'git -C "<W>" fetch -q origin && git -C "<W>" reset --hard origin/<base>' "$AUTOPILOT_REF")"
NEW_ATTEMPT_SETUP="$(skill_code '(cd -- "<M>" && "$Q" worktree-setup "<W>" "<S>/setup-<k>.log")' "$AUTOPILOT_REF")"
for what in START_BLOCK LAUNCH_BLOCK ISSUE_BLOCK LIVE_BLOCK YOURS_BLOCK S_BLOCK OWN_BLOCK FINISH_BLOCK RM_LINE PICTURE_BLOCK OPENS_BLOCK \
    SETUP_CHECK SETUP_RUN CONFIRM_CMD TAKEOVER CANCEL_TERM CANCEL_PREV ATTEMPT LAUNCHED LAUNCH_FAILED STARTER_BLOCK POINTS_CMD NOT_MINE NO_RIGHT \
    SETUP_FAILED NO_POINTS NEW_ATTEMPT_RESET NEW_ATTEMPT_SETUP; do
    check "the skill and the adapter hold what this check runs: $what" [ -n "${!what}" ]
done
# How many comments of the thread name an Orca instance (SKILL step 1b, item 4.3: only such a worktree may go).
# shellcheck disable=SC2034 # read by the checks below (eval)
NAMED="gh issue view <N> --repo <repo> --json comments --jq '[.comments[].body | select(contains(\"<instance>\"))] | length'"

# confirmed_by <issue> <agent> <instance>: a confirmation of the agent in the thread names the instance (SKILL step 1,
# item 3.3: the thread says which agent an instance belongs to). named <issue> <instance>: any comment names it.
confirmed_by() {
    jq -e --argjson n "$1" --arg a "$2" --arg i "$3" 'any(.[] | select(.number == $n) | .comments[].body;
        startswith("🤖 Перехват подтверждён (" + $a + "): агент задачи, ") and contains("(Orca " + $i + ")"))' "$GH_STATE/issues.json" >/dev/null
}
named() { jq -e --argjson n "$1" --arg i "$2" 'any(.[] | select(.number == $n) | .comments[].body; contains("(Orca " + $i + ")") or contains("Orca " + $i + ")"))' "$GH_STATE/issues.json" >/dev/null; }
# linked_to <issue> <previous> <id>: a comment links the session <id> to <previous> («(<id>, прежде <previous>)»).
linked_to() { jq -e --argjson n "$1" --arg p "$2" --arg i "$3" 'any(.[] | select(.number == $n) | .comments[].body; contains("(" + $i + ", прежде " + $p + ")"))' "$GH_STATE/issues.json" >/dev/null; }

# starter <id> [<issue>] [claimed]: the starting session (SKILL step 1, the commands as written) in the main checkout —
# with «claimed», of an issue it claimed already (from item 3 on). It sets STARTED (the issue), AGENT, W, INSTANCE and
# ATT (its attempt) on a launch; REASON otherwise («setup (…)», «empty», «cancelled …», «no right», «not recorded»,
# «blocked …»). Item 3 decides by the thread — only `previous` leads: an agent terminal of the main checkout that is
# `previous` (or linked to it), or an agent working in a worktree whose instance the confirmation of `previous` names and
# whose terminal is `previous`'s — cancel for it; an agent whose instance another comment names is waited for
# ($T/waited-<n>), then item 3 again; one whose instance nothing names (an earlier kit version) does not stop the
# takeover. BEFORE_LAUNCH runs between the attempt and Orca's call, if set.
starter() {
    local me="$1" want="${2:-}" out code claim n owner r="" s block row inst prev wait_for tries=0 term h
    STARTED="" AGENT="" W="" INSTANCE="" REASON="" ATT=""
    code=0
    out="$(cd "$M" && run_q "$SETUP_CHECK" 2>&1)" || code=$?
    [ "$code" = 0 ] || { REASON="setup ($code): $out"; return 0; }
    code=0
    if [ "${3:-}" = claimed ]; then claim="{\"number\": $want}"
    else claim="$(q claim "$me" ${want:+"$want"} 2>"$T/claim.err")" || code=$?; fi
    [ "$code" != 3 ] || { REASON="empty"; return 0; }
    [ "$code" = 0 ] || { REASON="claim ($code): $(tail -n 1 "$T/claim.err")"; return 0; }
    n="$(jq -r .number <<<"$claim")"
    s="$(cd "$M" && bash -c "$(fill "$S_BLOCK" "<N>=$n" "<start or agent>-<UTC time of your claim or start, e.g. 20261021T141900Z>=start-$(date -u +%Y%m%dT%H%M%SZ)-$RANDOM")")"
    while :; do
        tries=$((tries + 1))
        [ "$tries" -le 8 ] || { REASON="still working"; return 0; }
        owner="$(q owner "$n")"
        prev="$(jq -r '.previous // ""' <<<"$owner")"
        wait_for=no
        if [ "$(jq -r .pending <<<"$owner")" = true ]; then
            out="$(cd "$M" && ORCA_TERMINAL_HANDLE="${me#orca:}" bash -c "$(fill "$LIVE_BLOCK" "<N>=$n")" 2>&1)"
            while IFS= read -r term; do
                [ -n "$term" ] || continue
                h="$(jq -r .handle <<<"$term")"
                # «of this issue» (its handle in events) and working (terminal wait: a timeout).
                jq -e --arg h "orca:$h" 'any(.events[]; .who == $h or .to == $h)' <<<"$owner" >/dev/null || continue
                ! (cd "$M" && orca terminal wait --terminal "$h" --for tui-idle --timeout-ms 5000 --json >/dev/null 2>&1) || continue
                if [ "orca:$h" = "$prev" ] || linked_to "$n" "$prev" "orca:$h"; then
                    code=0
                    (cd "$M" && run_q "$CANCEL_TERM" "<owner>=$me" "<N>=$n" "<handle>=$h") >/dev/null 2>&1 || code=$?
                    [ "$code" != 0 ] || { REASON="cancelled for orca:$h"; return 0; }
                    wait_for=again
                fi
            done <<<"$out"
        fi
        code=0
        out="$(cd "$M" && bash -c "$(fill "$ISSUE_BLOCK" "<N>=$n")" 2>&1)" || code=$?
        [ "$code" = 0 ] || [ "$code" = 3 ] || { REASON="issue's worktrees ($code): $out"; return 0; }
        while IFS= read -r row; do
            [ "$(jq -r '[.agents[] | select(.state == "working")] | length' <<<"$row")" != 0 ] || continue
            inst="$(jq -r '.instance // ""' <<<"$row")"
            if [ -n "$inst" ] && [ -n "$prev" ] && confirmed_by "$n" "$prev" "$inst" \
                && jq -e --arg p "$prev" 'any(.agents[]; .state == "working" and ("orca:" + (.handle // "")) == $p)' <<<"$row" >/dev/null; then
                code=0
                (cd "$M" && run_q "$CANCEL_PREV" "<owner>=$me" "<N>=$n" "<previous>=$prev" "<instance>=$inst") >/dev/null 2>&1 || code=$?
                [ "$code" != 0 ] || { REASON="cancelled for $prev"; return 0; }
                wait_for=again
            elif [ -n "$inst" ] && named "$n" "$inst"; then
                [ "$wait_for" = again ] || wait_for=yes
            fi
        done < <(grep '^{' <<<"$out")
        case "$wait_for" in
            yes)
                touch "$T/waited-$n"
                block="$(fill "$ISSUE_BLOCK" "<N>=$n")"
                block="${block/; T=0; X=\"\"/; T=500; X=\"\"}"
                (cd "$M" && bash -c "${block//sleep 15/sleep 1}") >/dev/null 2>&1 || true
                continue
                ;;
            again) continue ;;
        esac
        break
    done
    if [ "$(jq -r .pending <<<"$owner")" = true ]; then
        code=0
        (cd "$M" && run_q "$TAKEOVER" "<owner>=$me" "<N>=$n") >/dev/null 2>&1 || code=$?
        if [ "$code" != 0 ]; then
            owner="$(q owner "$n")"
            (cd "$M" && bash -c "$(fill "$NO_RIGHT" "<N>=$n" "<repo>=acme/shop" "<its owner>=$(jq -r .owner <<<"$owner")" "<owner>=$me")") >/dev/null
            REASON="no right (takeover $code)"
            return 0
        fi
    fi
    # Item 4: the right to start — one attempt, under the lock of claim.
    code=0
    out="$(cd "$M" && run_q "$ATTEMPT" "<owner>=$me" "<N>=$n" 2>/dev/null)" || code=$?
    if [ "$code" != 0 ]; then
        owner="$(q owner "$n")"
        (cd "$M" && bash -c "$(fill "$NO_RIGHT" "<N>=$n" "<repo>=acme/shop" "<its owner>=$(jq -r .owner <<<"$owner")" "<owner>=$me")") >/dev/null
        REASON="no right (attempt $code: $(jq -c .open <<<"$out" 2>/dev/null))"
        return 0
    fi
    ATT="$(jq -r .attempt <<<"$out")"
    [ -z "${BEFORE_LAUNCH:-}" ] || eval "$BEFORE_LAUNCH"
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
    if [ "$code" != 0 ]; then
        code=0
        printf '🤖 Orca не подтвердила запуск агента задачи (операция %s): ответ потерян. Ответьте в комментарии и снимите метку `agent:blocked` — задача вернётся в очередь.\n' "$r" \
            | (cd "$M" && run_q "$LAUNCH_FAILED" "<owner>=$me" "<N>=$n" "<attempt>=$ATT") >/dev/null 2>&1 || code=$?
        REASON="blocked ($code): launch unknown"
        return 0
    fi
    STARTED="$n" AGENT="$(sed -n 's/^AGENT=//p' <<<"$out")" W="$(sed -n 's/^W=//p' <<<"$out")" INSTANCE="$(sed -n 's/^INSTANCE=//p' <<<"$out")"
    code=0
    (cd "$M" && run_q "$LAUNCHED" "<owner>=$me" "<N>=$n" "<attempt>=$ATT" "<handle>=${AGENT#orca:}" "<name>=${W##*/}" "<instance>=$INSTANCE") >/dev/null 2>&1 || code=$?
    if [ "$code" = 4 ]; then
        REASON="not recorded"
    elif [ "$code" != 0 ]; then
        REASON="launched ($code)"
    fi
}
# started <worktree>: the agent Orca started in it, as JSON {handle, prompt, path}.
started() { cat "$ORCA_STATE/started_${1##*/}"; }
# agent_take <worktree> <handle> <issue> <starter>: the task agent's step 1b as written, items 1 to 3; sets SA (its
# directory S), INST and TOOK: true, «no points» (blocked before any setup, its empty worktree removed), «setup …» (its
# setup failed or the config has no key: blocked, its empty worktree removed), or the comment it left when the task was
# not its own.
agent_take() {
    local w="$1" h="$2" n="$3" starter="$4" out code
    out="$(cd "$w" && ORCA_TERMINAL_HANDLE="$h" bash -c "$START_BLOCK" 2>&1)"
    [ "$(head -n 1 <<<"$out")" = "$M" ] || { TOOK="start: $out"; return 0; }
    out="$(cd "$w" && ORCA_TERMINAL_HANDLE="$h" bash -c "$(fill "$YOURS_BLOCK" "<N>=$n")" 2>&1)"
    INST="$(sed -n 's/^INSTANCE=//p' <<<"$out")" KEY="$(sed -n 's/^KEY=//p' <<<"$out")"
    [ "$(sed -n 's/^W=//p' <<<"$out")" = "$w" ] && [ -n "$INST" ] && [ -n "$KEY" ] || { TOOK="your worktree: $out"; return 0; }
    SA="$(cd "$M" && bash -c "$(fill "$S_BLOCK" "<N>=$n" "<start or agent>-<UTC time of your claim or start, e.g. 20261021T141900Z>=agent-$h")")"
    code=0
    out="$(run_q "$CONFIRM_CMD" "<owner>=orca:$h" "<N>=$n" "<starter>=$starter" "<name>=${w##*/}" "<instance>=$INST" 2>"$T/confirm.err")" || code=$?
    if [ "$code" = 4 ]; then
        (cd "$M" && bash -c "$(fill "$NOT_MINE" "<N>=$n" "<repo>=acme/shop" "<its owner>=$(jq -r .owner <<<"$out")" "<owner>=orca:$h" "<name>=${w##*/}" "<instance>=$INST")") >/dev/null
        own_rm "$w" "$SA" "$KEY"
        TOOK="$(last_comment "$n")"
        return 0
    fi
    [ "$code" = 0 ] || { TOOK="confirm ($code): $(cat "$T/confirm.err")"; return 0; }
    # Item 3: the points, then the picture (none in these tasks), then the setup.
    code=0
    (cd "$M" && run_q "$POINTS_CMD" "<N>=$n" "<S>=$SA") 2>"$T/points.err" || code=$?
    if [ "$code" = 4 ]; then
        printf '%s\n' "$NO_POINTS" | q block "$n" - >/dev/null 2>&1
        own_rm "$w" "$SA" "$KEY"
        TOOK="no points"
        return 0
    fi
    [ "$code" = 0 ] || { TOOK="points ($code): $(cat "$T/points.err")"; return 0; }
    if [ "$(jq -r '.picture != null' "$SA/points.json")" = true ]; then
        # Item 3.2: the publication in Orca's list, then the picture opens — both before the setup.
        PICTURE_OUT="" code=0
        for what in PICTURE_BLOCK OPENS_BLOCK; do
            PICTURE_OUT="$(cd "$M" && bash -c "$(fill "${!what}" "<id>=$(jq -r .picture.id "$SA/points.json")" "<link>=$(jq -r .picture.link "$SA/points.json")")" 2>&1)" || code=$?
            [ "$code" = 0 ] || break
        done
        if [ "$code" != 0 ]; then
            printf '🤖 Утверждённая картина не открывается: %s. Без неё задачу не веду: покажите картину заново и добавьте комментарием новый раздел «Утверждённая картина» (правило входа) или ответьте «без картины».\n' "$PICTURE_OUT" | q block "$n" - >/dev/null 2>&1
            own_rm "$w" "$SA" "$KEY"
            TOOK="picture ($code)"
            return 0
        fi
    fi
    code=0
    SETUP_OUT="$(run_q "$SETUP_RUN" "<W>=$w" "<S>=$SA" 2>"$T/setup.err")" || code=$?
    case "$code" in
        0) TOOK=true ;;
        3 | 4)
            fill "$SETUP_FAILED" "<name>=${w##*/}" "<exit>=$(jq -r '.exit // "—"' <<<"${SETUP_OUT:-null}" 2>/dev/null)" "<S>=$SA" | q block "$n" - >/dev/null 2>&1
            own_rm "$w" "$SA" "$KEY"
            TOOK="setup ($code)"
            ;;
        *) TOOK="setup error ($code): $(cat "$T/setup.err")" ;;
    esac
}
# terminals: how many terminals Orca opened so far. term_end <count before>: when Orca opened a terminal since, wait
# until its shell is over (at most 20 s). term_closed <handle>: its command ended the shell — the terminal closed, the
# shell never came back for more input.
terminals() { cat "$ORCA_STATE/terminal-count" 2>/dev/null || echo 0; }
term_end() {
    local h _
    [ "$(terminals)" != "$1" ] || return 0
    h="$(cat "$ORCA_STATE/last-terminal")"
    for _ in $(seq 200); do [ -e "$ORCA_STATE/terminal-ended-$h" ] && break; sleep 0.1; done
}
term_closed() { [ -e "$ORCA_STATE/terminal-ended-$1" ] && [ ! -e "$ORCA_STATE/terminal-open-$1" ]; }
# own_rm <worktree> <S> <key> [<handle>]: the task agent's last action when it leaves without a merge, as written — the
# adapter's block, run in the agent's own terminal (ORCA_TERMINAL_HANDLE: <handle>, by default the agent Orca started in
# the worktree): Orca opens a terminal of the main checkout that removes the agent's instance (its identity key), then
# runs worktree_cleanup; waits for that terminal. ROUT — what the block printed.
own_rm() {
    local before n="${1##*/agent-issue-}"
    before="$(terminals)"
    rm -f "$2/worktree-rm.json" "$2/cleanup.log" "$2/terminal-create.json"
    ROUT="$(cd "$1" && ORCA_TERMINAL_HANDLE="${4:-$(started "$1" | jq -r .handle)}" bash -c "$(fill "$OWN_BLOCK" "<M>=$M" "<S>=$2" "<N>=${n%%-*}" "<KEY>=$3")" 2>&1)" || true
    term_end "$before"
}
# finish_task <worktree> <S> <owner> <issue>: the task agent's last action after a merge, as written — the adapter's
# block, run in the agent's own terminal (ORCA_TERMINAL_HANDLE of <owner>), from the worktree (from the main checkout once
# it is gone: a run again): Orca opens a terminal of the main checkout, the kit's finish runs there; waits for it and for
# that terminal. FOUT — what the block printed.
finish_task() {
    local from="$1" before
    [ -d "$from" ] || from="$M"
    before="$(terminals)"
    rm -f "$2/finish.json" "$2/terminal-create.json"
    FOUT="$(cd "$from" && ORCA_TERMINAL_HANDLE="${3#orca:}" bash -c "$(fill "$FINISH_BLOCK" "<M>=$M" "<W>=$1" "<S>=$2" "<owner>=$3" "<N>=$4" \
        "<KEY>=wt2:local:$(cat "$ORCA_STATE/inst_${1##*/}")" "<repo>=acme/shop")" 2>&1)" || true
    wait_file "$2/finish.json" && for _ in $(seq 200); do grep -q '^exit=' "$2/finish.json" && break; sleep 0.1; done
    term_end "$before"
}
# work <worktree> <file> <content> <message>: the task's code in its worktree, committed and pushed to its branch.
work() { (cd -- "$1" && printf '%b' "$3" >"$2" && git add -A && git commit -qm "$4" && git push -q origin "HEAD:agent/issue-$5"); }
# full_run <worktree>: the full test command of the project, run in the worktree on the committed tree.
full_run() { (cd -- "$1" && eval "$(jq -r .tests.full "$M/.agent-queue/config.json")") >/dev/null 2>&1; }
# fields <JSON> <path>...: the values at the dotted paths, as text, joined by one blank.
fields() {
    local json="$1"
    shift
    jq -r '. as $d | [$ARGS.positional[] | split(".") as $p | $d | getpath($p) | tostring] | join(" ")' --args "$@" <<<"$json"
}
# has_comment <issue> <text>: a comment of the issue holds the text.
has_comment() { comments_of "$1" | grep -qF -- "$2"; }
# comments_of <issue>: every comment of the issue, one per line (line breaks inside shown as ⏎).
comments_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | .comments[].body | gsub("\n"; "⏎")' "$GH_STATE/issues.json"; }
# cleanups: how many times worktree_cleanup ran (its separator lines in cleanup-saw).
cleanups() { { grep -c '^----$' "$T/cache/cleanup-saw" 2>/dev/null || true; } | head -n 1; }
# setup_ran <worktree>: the config's setup ran in it (its name in $ORCA_STATE/setup-ran).
setup_ran() { grep -qx "${1##*/}" "$ORCA_STATE/setup-ran" 2>/dev/null; }

echo "# one task from the claim to the merge by one agent: the starting session starts it, it does the rest (#54)"
issue 1 "Строка 2" "$(printf '## Запрос пользователя\n\n> Поменять строку 2.\n\n## Готово, когда\n\n- Строка 2 говорит «line two»\n- Полные тесты зелёные\n')"
starter orca:term_start
check "the starting session: the config's setup read, #1 claimed, its task agent started in agent-issue-1 (${REASON:-ok})" \
    eval '[ "$STARTED" = 1 ] && [ "$AGENT" = orca:term_task_1 ] && [ "$W" = "$FAKE_WS/agent-issue-1" ] && [ "$INSTANCE" = inst-0001 ] && [ -z "$REASON" ]'
check "… Orca asked once, for the worktree with Claude in a terminal, the prompt of #1 and no setup of its own — no worker, no agent of its own, no retry, no setting of Orca read" \
    eval '[ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 1 ] && grep -q "^worktree create --name agent-issue-1 --base-branch origin/master --setup skip --reference https://github.com/acme/shop/issues/1 --no-parent --agent claude --surface terminal --prompt " "$ORCA_STATE/calls" && not grep -qE "orchestration|agent launch|--retry-launch|repo show" "$ORCA_STATE/calls" && [ ! -e "$ORCA_STATE/orca-setup_agent-issue-1" ]'
check "… the kit recorded the attempt before Orca was asked (starter … attempt), then the launch for that attempt (starter … launched): the agent, the worktree and its Orca instance, and it ends — the last comment" \
    eval '[ "$(comments_of 1 | tail -n 2 | head -n 1)" = "🤖 Запускаю агента задачи (orca:term_start): попытка $ATT." ] && last_comment 1 | grep -qxF "🤖 Запустил агента задачи orca:term_task_1 (orca:term_start): worktree \`agent-issue-1\` (Orca inst-0001) от origin/master, попытка $ATT. Подготовку worktree он запускает сам, задачу дальше ведёт он."'
# shellcheck disable=SC2034 # read by the checks below (eval)
LAUNCH_1="$(started "$W")"
check "Orca started the agent at once, with the prompt naming #1 and the starting session; no setup ran yet" \
    eval '[ "$(jq -r .prompt <<<"$LAUNCH_1")" = "Ты агент задачи #1 очереди этого проекта, тебя запустил orca:term_start. Выполни навык agent-queue как агент задачи #1: сделай её сам, один, от начала до слияния." ] && [ ! -e "$W/prepared" ]'
H1="term_task_1"
: >"$ORCA_STATE/calls"
agent_take "$W" "$H1" 1 orca:term_start
check "the task agent takes the task over from the starting session for its recorded launch (confirm): its confirmation names its worktree's instance ($TOOK)" \
    eval '[ "$TOOK" = true ] && [ "$(q owner 1 | jq -r "\"\(.owner) \(.pending)\"")" = "orca:$H1 false" ] && comments_of 1 | grep -qxF "🤖 Перехват подтверждён (orca:$H1): агент задачи, запустил orca:term_start; worktree \`agent-issue-1\` (Orca $INST)."'
check "… read the points, then ran the setup of its worktree itself, synchronously: the config's worktree_setup, exit 0, in the worktree ($SETUP_OUT)" \
    eval '[ "$(jq -r .exit <<<"$SETUP_OUT")" = 0 ] && contains "$(jq -r .setup <<<"$SETUP_OUT")" "setup of" && [ "$(cat "$W/prepared")" = "$W" ] && grep -qx "setup of agent-issue-1" "$SA/setup.log" && [ -s "$SA/points.json" ]'
check "… orca.yaml's own setup never ran for the task, and Orca was asked for no setting of the setup" \
    eval '[ ! -e "$W/from-orca-yaml" ] && not grep -q "^repo show" "$ORCA_STATE/calls"'
B1="$(fill "$ISSUE_BLOCK" "<N>=1")"
OUT="$(cd "$M" && bash -c "${B1/; T=0; X=\"\"/; T=0; X=\"$W\"}" 2>&1)"
check "no predecessor's worktree beside its own (X): nothing to salvage" [ "$OUT" = "writing: 0" ]
same '["Строка 2 говорит «line two»","Полные тесты зелёные"]' "$(jq -c '[.points[].text]' "$SA/points.json")" "step 1b: the points of the task, before the setup"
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
printf '🤖 Влито: PR #100, самопроверка 2 из 2.\n' >"$SA/final.md"
q release 1 2>/dev/null
finish_task "$W" "$SA" "orca:$H1" 1
check "step 8, last: the kit's finish — Orca removed the agent's own confirmed instance by its identity, with its archive hook, exit 0 ($(tail -n 1 "$SA/finish.json"))" \
    eval '[ ! -d "$W" ] && grep -qx "exit=0" "$SA/finish.json" && grep -qx "worktree rm --worktree identity:wt2:local:inst-0001 --run-hooks --json" "$ORCA_STATE/calls" && [ "$(fields "$(head -n 1 "$SA/finish.json")" removed instance cleanup.ran cleanup.reported stage)" = "true inst-0001 true 1 commented" ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
TERM1="$(cat "$ORCA_STATE/last-terminal")" TC1="$(grep '^terminal create' "$ORCA_STATE/calls")"
# shellcheck disable=SC2034 # read by the checks below (eval)
WANT1="terminal create --worktree path:$M --title agent-queue finish #1 --command bash -c '{ cd -- \"\$1\" && \"\$HOME/.local/bin/agent-queue\" finish \"\$3\" \"\$4\" \"\$5\" \"\$6\"; } >\"\$2\" 2>&1; echo \"exit=\$?\" >>\"\$2\"' _ '$M' '$SA/finish.json' 'orca:$H1' '1' '$W' '$SA/final.md'; exit --json"
check "… asked from the agent's own terminal, Orca opened a terminal of the main checkout ($TERM1): one terminal create, its command the kit's finish with the agent's arguments — its id, the issue, its worktree, the absolute path of final.md —, then exit (#66; ${FOUT})" \
    eval '[ "$TC1" = "$WANT1" ] && contains "$FOUT" "TERMINAL: a terminal of the main checkout finishes $W"'
check "… Orca removed the worktree for a call from that terminal, never from the agent's own — no refusal caller_terminal_in_target_workspace" \
    eval '[ "$(grep -c " agent-issue-1$" "$ORCA_STATE/rm-callers")" = 1 ] && grep -qx "$TERM1 agent-issue-1" "$ORCA_STATE/rm-callers" && not grep -qF caller_terminal_in_target_workspace "$SA"/finish-diagnostics-*.log'
check "… and the terminal closed once its command was over: its command ended the shell (exit)" term_closed "$TERM1"
# shellcheck disable=SC2034 # read by the checks below (eval)
DIAG1="$(head -n 1 "$SA/finish.json" | jq -r .diagnostics)"
check "… every stage recorded in the private finish-state.json, its diagnostics in a file of its own, private (${DIAG1##*/})" \
    eval '[ "$(jq -r .stage "$SA/finish-state.json")" = commented ] && [[ "${DIAG1##*/}" =~ ^finish-diagnostics-.+\.log$ ]] && [ "$(stat -c %a "$DIAG1")" = 600 ] && [ "$(stat -c %a "$SA/finish-state.json")" = 600 ]'
check "… worktree_cleanup ran after the removal: it no longer saw agent-issue-1 (README: «after the worktree is removed»)" \
    eval '[ -s "$T/cache/cleanup-saw" ] && not grep -qx agent-issue-1 "$T/cache/cleanup-saw"'
check "… then the final comment: the agent's text, the worktree removed, report_if found a line by jq's (?i) — counted, with its hint, and its marker (finish <id>)" \
    eval 'last_comment 1 | grep -qF "🤖 Влито: PR #100" && last_comment 1 | grep -qxF "worktree \`agent-issue-1\` удалена." && last_comment 1 | grep -qF "то, что ищет \`worktree_cleanup.report_if\` конфига (строк: 1;" && last_comment 1 | grep -qxF "Сети удаляются командой make prune." && last_comment 1 | grep -qxF "(finish $(jq -r .id "$SA/finish-state.json"))"'
check "… the clean-up's own lines stay local: not in the comment, in the diagnostics file" \
    eval 'not has_comment 1 "stale network: shop_old" && grep -qxF "stale network: shop_old" "$DIAG1"'
# shellcheck disable=SC2034 # read by the checks below (eval)
COUNT1="$(comment_count 1)" CLEANUPS1="$(cleanups)"
finish_task "$W" "$SA" "orca:$H1" 1
check "finish run again after it ended: exit 0 from its record — no removal asked, no clean-up, no second comment (review round 1 of ba46118, finding 7)" \
    eval 'grep -qx "exit=0" "$SA/finish.json" && [ "$(comment_count 1)" = "$COUNT1" ] && [ "$(cleanups)" = "$CLEANUPS1" ] && [ "$(grep -c "^worktree rm" "$ORCA_STATE/calls")" = 1 ]'
check "from the claim to the merge Orca was asked for no worker and no other agent — one worktree with its agent, its removal" \
    eval 'not grep -qE "orchestration|agent launch|--agent( |$)" "$ORCA_STATE/calls"'
check "codex never ran" [ ! -e "$ORCA_STATE/codex-calls" ]
check "no review file anywhere in the cache" eval '[ -z "$(find "$T/cache" -name "review*" -print -quit)" ]'

echo "# a task without points stops before any setup (#54; review round 1, finding 4)"
issue 2 "Без пунктов" "$(printf '## Запрос пользователя\n\n> Сделать красиво.\n')"
starter orca:term_start 2
W2="$W" H2="$(started "$W2" | jq -r .handle)"
touch "$ORCA_STATE/setup-fails"
agent_take "$W2" "$H2" 2 orca:term_start
rm -f "$ORCA_STATE/setup-fails"
check "step 1b, item 3: self-check of a task without «Готово, когда» exits 4 — the agent blocks with the question, no setup (a setup that would fail) ran ($TOOK)" \
    eval '[ "$TOOK" = "no points" ] && not setup_ran "$W2" && [ ! -e "$W2/prepared" ]'
check "… blocked with the question to the owner (the text of step 2), not with a setup failure" \
    eval 'last_comment 2 | grep -qF "без пунктов самопроверки задачу не веду" && not has_comment 2 "Подготовка worktree"'
same "agent,agent:blocked" "$(labels_of 2)" "… agent:blocked, not in progress"
check "… nothing of the task done: no branch on origin, the agent's worktree removed last" \
    eval 'not git --git-dir="$T/origin.git" rev-parse -q --verify refs/heads/agent/issue-2 && [ ! -d "$W2" ]'
STEP1B_POINTS="$(grep -nF '1. **The points:**' "$SKILL" | cut -d: -f1)" STEP1B_SETUP="$(grep -nF '3. **The setup:**' "$SKILL" | cut -d: -f1)"
check "SKILL.md step 1b: the points (line $STEP1B_POINTS) before the setup (line $STEP1B_SETUP)" \
    eval '[ -n "$STEP1B_POINTS" ] && [ -n "$STEP1B_SETUP" ] && [ "$STEP1B_POINTS" -lt "$STEP1B_SETUP" ]'

echo "# a setup that fails — loud or silent — stops the task agent before any work, with its code (#54, fallback «б»)"
for kind in fails silent; do
    n=3; [ "$kind" = fails ] || n=4
    issue "$n" "Строка $n" "$(printf '## Готово, когда\n\n- Строка %s изменена\n' "$n")"
    touch "$ORCA_STATE/setup-$kind"
    : >"$ORCA_STATE/calls"
    starter orca:term_start "$n"
    WF="$W" HF="$(started "$W" | jq -r .handle)"
    # shellcheck disable=SC2034 # read by the checks below (eval)
    CLEANUPS_F="$(cleanups)"
    agent_take "$WF" "$HF" "$n" orca:term_start
    rm -f "$ORCA_STATE/setup-$kind"
    want=2; [ "$kind" = fails ] || want=3
    check "setup-$kind: the config's setup ended with exit $want — worktree-setup exit 3, the agent blocked the task ($TOOK)" \
        eval '[ "$TOOK" = "setup (3)" ] && [ "$(jq -r .exit <<<"$SETUP_OUT")" = "$want" ] && [ "$(labels_of "$n")" = "agent,agent:blocked" ]'
    check "setup-$kind: the block names the worktree and the code of its setup, nothing of the task done" \
        eval 'last_comment "$n" | grep -qF "🤖 Подготовка worktree \`${WF##*/}\` не прошла (код $want): в неподготовленной worktree задачу не веду." && not git --git-dir="$T/origin.git" rev-parse -q --verify "refs/heads/agent/issue-$n"'
    check "setup-$kind: its empty worktree removed, no second agent started, Orca ran no setup" \
        eval '[ ! -d "$WF" ] && [ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 1 ] && [ ! -e "$ORCA_STATE/orca-setup_${WF##*/}" ]'
    check "setup-$kind: blocked (step 9), the agent's worktree went through a terminal of the main checkout — removed for a call from it, then worktree_cleanup there, no comment after the block, the terminal closed (#66)" \
        eval 'grep -qx "$(cat "$ORCA_STATE/last-terminal") ${WF##*/}" "$ORCA_STATE/rm-callers" && [ "$(cleanups)" = "$((CLEANUPS_F + 1))" ] && grep -qx "exit=0" "$SA/cleanup.log" && last_comment "$n" | grep -qF "🤖 Подготовка worktree" && term_closed "$(cat "$ORCA_STATE/last-terminal")"'
done

echo "# a config without worktree_setup: the starting session claims nothing and names the reason (the owner's answer of 30.11.2026)"
issue 6 "Строка 6" "$(printf '## Готово, когда\n\n- Строка 6 изменена\n')"
cp "$M/.agent-queue/config.json" "$T/config.good"
jq 'del(.worktree_setup)' "$T/config.good" >"$M/.agent-queue/config.json"
: >"$ORCA_STATE/calls"
# shellcheck disable=SC2034 # read by the checks below (eval)
CALLS_BEFORE="$(wc -l <"$GH_STATE/calls.log")"
starter orca:term_start
check "worktree-setup --check exit 4 with the reason: nothing claimed, nothing started (${REASON:0:160})" \
    eval 'contains "$REASON" "setup (4):" && contains "$REASON" "no key worktree_setup" && [ "$(labels_of 6)" = agent ] && not grep -q "^worktree create" "$ORCA_STATE/calls"'
starter orca:term_start 6
check "«сразу» names the issue — the same: step 1 from its first item, no claim of #6 before the setup check (review round 1 of ba46118, finding 9; ${REASON:0:120})" \
    eval 'contains "$REASON" "setup (4):" && [ "$(labels_of 6)" = agent ] && not has_comment 6 "Взял в работу"'
check "… GitHub not even read for a claim: no issue edit, no comment" \
    eval '! { tail -n +"$((CALLS_BEFORE + 1))" "$GH_STATE/calls.log" | grep -qE "^issue (edit|comment)"; }'
cp "$T/config.good" "$M/.agent-queue/config.json"
q block 6 - <<<"🤖 проверка закончена" >/dev/null 2>&1

echo "# a lost launch answer is retried by its operation id: the launch Orca made, one agent (#54)"
issue 5 "Строка 5" "$(printf '## Готово, когда\n\n- Строка 5 изменена\n')"
touch "$ORCA_STATE/lose-answer"
: >"$ORCA_STATE/calls"
starter orca:term_start
check "the starting session got «LAUNCH UNKNOWN», ran the block again with R=<operationId>, and got the agent Orca had started (${REASON:-ok}: $AGENT $W)" \
    eval '[ "$STARTED" = 5 ] && [ -z "$REASON" ] && [ "$W" = "$FAKE_WS/agent-issue-5" ] && [ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 2 ] && [ "$(grep -c -- "--retry-launch 1796000000000-" "$ORCA_STATE/calls")" = 1 ]'
check "… the retry was the same command plus --retry-launch, never a fresh start: one worktree of #5, one agent" \
    eval '[ "$(grep "^worktree create" "$ORCA_STATE/calls" | sed -n 2p)" = "$(grep "^worktree create" "$ORCA_STATE/calls" | sed -n 1p | sed "s/ --json$//") --retry-launch $(sed -n "s/.*--retry-launch \([^ ]*\).*/\1/p" "$ORCA_STATE/calls") --json" ] && [ "$(find "$FAKE_WS" -maxdepth 1 -name "agent-issue-5*" | wc -l)" = 1 ] && [ -n "$(started "$W")" ]'
W5="$W"

echo "# two starting sessions give one agent of a task; a stale claim while the agent that leads works is cancelled for it (#54)"
: >"$ORCA_STATE/calls"
starter orca:term_other
check "a second starting session 5 minutes later: #5 is taken — nothing to claim, nothing started (${REASON})" \
    eval '[ "$REASON" = empty ] && not grep -q "^worktree create" "$ORCA_STATE/calls"'
H5="$(started "$W5" | jq -r .handle)"
agent_take "$W5" "$H5" 5 orca:term_start
# shellcheck disable=SC2034 # read by the checks below (eval)
INST5="$INST"
silent 5
starter orca:term_stale
check "a stale claim while the agent of #5 still works: its confirmation names its instance, its terminal is \`previous\` — «Повторный захват ошибочный» for it, no second agent (${REASON})" \
    eval '[ "$REASON" = "cancelled for orca:$H5" ] && [ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 0 ] && last_comment 5 | grep -qxF "🤖 Повторный захват ошибочный (orca:term_stale): задачу ведёт orca:$H5, его worktree — Orca $INST5"'
check "… the agent still leads it" eval '[ "$(q owner 5 | jq -r .owner)" = "orca:$H5" ]'

echo "# a silent agent taken over after 3 hours: its worktree's work salvaged by the new task agent (#54)"
work "$W5" app.txt 'line 1\nline 2\nline five\n' "feat: строка 5" 5
(cd -- "$W5" && printf 'line six\n' >>app.txt && git commit -qam "feat: строка 6" && echo draft >notes.txt && printf 'more\n' >>app.txt)
LOST="$(git -C "$W5" rev-parse HEAD)"
printf 'done\n' >"$ORCA_STATE/state_agent-issue-5"
silent 5
: >"$ORCA_STATE/calls"
starter orca:term_take
check "the starting session takes the silent task over (starter … takeover) and starts a new task agent in agent-issue-5-2 (${REASON:-ok})" \
    eval '[ "$STARTED" = 5 ] && [ "$W" = "$FAKE_WS/agent-issue-5-2" ] && has_comment 5 "🤖 Перехват подтверждён (orca:term_take): предыдущий координатор не работает" && last_comment 5 | grep -qF "🤖 Запустил агента задачи"'
W52="$W" H52="$(started "$W" | jq -r .handle)"
agent_take "$W52" "$H52" 5 orca:term_take
check "the new task agent leads #5 ($TOOK)" eval '[ "$TOOK" = true ] && [ "$(q owner 5 | jq -r .owner)" = "orca:$H52" ]'
B5="$(fill "$ISSUE_BLOCK" "<N>=5")"
OUT="$(cd "$M" && bash -c "${B5/; T=0; X=\"\"/; T=500; X=\"$W52\"}" 2>&1)" && CODE=0 || CODE=$?
check "its predecessor's worktree, nobody writing there, its instance printed (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(grep "^{" <<<"$OUT" | jq -r .path)" = "$W5" ] && [ "$(tail -n 1 <<<"$OUT")" = "writing: 0" ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
SALV="$(q salvage 5)"
check "salvage saves the commit the silent agent never pushed and its uncommitted work, from its worktree" \
    eval '[ "$(jq -r --arg p "$W5" ".worktrees[] | select(.path == \$p) | .ahead" <<<"$SALV")" = 1 ] && [ "$(jq -r --arg p "$W5" ".worktrees[] | select(.path == \$p) | .commits[0].sha" <<<"$SALV")" = "$LOST" ] && [ "$(jq -c --arg p "$W5" ".worktrees[] | select(.path == \$p) | .changed" <<<"$SALV")" = "[\"app.txt\"]" ] && [ "$(jq -c --arg p "$W5" ".worktrees[] | select(.path == \$p) | .untracked" <<<"$SALV")" = "[\"notes.txt\"]" ]'
check "its instance is named in the thread (the launch record and the silent agent's own confirmation): its worktree may go once the work is carried" \
    eval '[ "$(cd "$M" && bash -c "$(fill "$NAMED" "<N>=5" "<repo>=acme/shop" "<instance>=$INST5")")" -ge 1 ]'
# SKILL step 3, «Takeover»: the branch has no commit the old head lacks — reset to it, push.
(cd -- "$W52" && git fetch -q origin && git reset -q --hard "$LOST" && git push -q origin HEAD:agent/issue-5)
check "the work carried: the branch on origin holds the commit the silent agent never pushed" git --git-dir="$T/origin.git" merge-base --is-ancestor "$LOST" refs/heads/agent/issue-5
KEY5="$(grep "^{" <<<"$(cd "$M" && bash -c "${B5/; T=0; X=\"\"/; T=0; X=\"$W52\"}" 2>&1)" | jq -r --arg p "$W5" 'select(.path == $p) | .key')"
OUT="$(cd "$M" && bash -c "$(fill "$RM_LINE" "<key>=$KEY5" "--run-hooks --json=--run-hooks --force --json")" 2>&1)"
check "then its worktree removed by Orca, by the identity key of its instance ($OUT)" \
    eval '[ ! -d "$W5" ] && grep -q "^worktree rm --worktree identity:wt2:local:$INST5 --run-hooks --force --json" "$ORCA_STATE/calls"'
check "… still without any worker or other agent of Orca" not grep -qE "orchestration|agent launch" "$ORCA_STATE/calls"

echo "# a worktree of an earlier kit version with work, its instance named nowhere: salvaged and carried, kept for the owner (#54, review round 1)"
# #12 was led by a coordinator of rule v9: its worktree agent-issue-12 (made by Orca with its own setup, before this
# version) holds a commit never pushed and changed and untracked files; no comment names an Orca instance.
issue 12 "Строка 12" "$(printf '## Готово, когда\n\n- Строка 12 изменена\n')"
gh issue edit 12 --repo acme/shop --add-label agent:in-progress >/dev/null
gh issue comment 12 --repo acme/shop --body "🤖 Взял в работу (orca:term_old). Ветка: \`agent/issue-12\`." >/dev/null
WO="$FAKE_WS/agent-issue-12"
git -C "$M" fetch -q origin master && git -C "$M" worktree add -q -b agent/issue-12 "$WO" origin/master
(cd "$WO" && printf 'line 1\nline twelve\n' >app.txt && git commit -qam "feat: строка 12" && printf 'more\n' >>app.txt && echo draft >draft.txt)
OLD_HEAD="$(git -C "$WO" rev-parse HEAD)"
silent 12
: >"$ORCA_STATE/calls"
starter orca:term_take12
check "the starting session takes #12 over — no block before salvage for a worktree whose instance no comment names (${REASON:-ok})" \
    eval '[ "$STARTED" = 12 ] && [ "$W" = "$FAKE_WS/agent-issue-12-2" ] && [ "$(labels_of 12)" = "agent,agent:in-progress" ]'
W12="$W" H12="$(started "$W" | jq -r .handle)"
agent_take "$W12" "$H12" 12 orca:term_take12
check "the new task agent leads #12 and ran its own setup ($TOOK)" eval '[ "$TOOK" = true ] && [ -e "$W12/prepared" ]'
B12="$(fill "$ISSUE_BLOCK" "<N>=12")"
OUT="$(cd "$M" && bash -c "${B12/; T=0; X=\"\"/; T=0; X=\"$W12\"}" 2>&1)"
# shellcheck disable=SC2034 # read by the checks below (eval)
OLD_INST="$(grep "^{" <<<"$OUT" | jq -r 'select(.path == "'"$WO"'") | .instance')"
check "the old worktree is one of the issue's, its instance named by no comment of the thread" \
    eval '[ -n "$OLD_INST" ] && [ "$(cd "$M" && bash -c "$(fill "$NAMED" "<N>=12" "<repo>=acme/shop" "<instance>=$OLD_INST")")" = 0 ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
SALV12="$(q salvage 12)"
check "salvage saves its unpushed commit, its changed and its untracked file" \
    eval '[ "$(jq -r --arg p "$WO" ".worktrees[] | select(.path == \$p) | \"\(.ahead) \(.commits[0].sha) \(.changed | join(\",\")) \(.untracked | join(\",\"))\"" <<<"$SALV12")" = "1 $OLD_HEAD app.txt draft.txt" ]'
(cd -- "$W12" && git fetch -q origin && git reset -q --hard "$OLD_HEAD" && git push -q origin HEAD:agent/issue-12)
check "the work carried: the branch holds its commit" git --git-dir="$T/origin.git" merge-base --is-ancestor "$OLD_HEAD" refs/heads/agent/issue-12
check "… and the old worktree stays as it is, with its files — never removed while its instance is named nowhere" \
    eval '[ -d "$WO" ] && [ -f "$WO/draft.txt" ] && not grep -q "^worktree rm --worktree path:$WO" "$ORCA_STATE/calls"'
FINISH_CMD="$(sed -n 's/.*"$HOME\/.local\/bin\/agent-queue" \(finish\) .*/\1/p' <<<"$FINISH_BLOCK")"
check "the adapter's block runs the kit's finish" [ "$FINISH_CMD" = finish ]
printf '🤖 итог\n' >"$T/final-12.md"
CODE=0
# shellcheck disable=SC2034 # read by the checks below (eval)
COUNT12="$(comment_count 12)"
: >"$ORCA_STATE/calls"
q finish "orca:$H12" 12 "$W12" "$T/final-12.md" >"$T/finish12.out" 2>"$T/finish12.err" || CODE=$?
check "finish of a task still open — not merged: exit 4, nothing removed, nothing posted (finding 7; $CODE: $(tail -n 1 "$T/finish12.err"))" \
    eval '[ "$CODE" = 4 ] && [ -d "$W12" ] && not grep -q "^worktree rm" "$ORCA_STATE/calls" && [ "$(comment_count 12)" = "$COUNT12" ] && grep -qF "finish ends a merged task" "$T/finish12.err"'
printf '🤖 итог\n' >"$SA/final.md"
finish_task "$W12" "$SA" "orca:$H12" 12
# shellcheck disable=SC2034 # read by the checks below (eval)
TERM12="$(cat "$ORCA_STATE/last-terminal")"
check "… the same through the adapter's block: the terminal of the main checkout ran finish, exit 4 in finish.json, nothing removed, nothing posted ($(tail -n 1 "$SA/finish.json"); ${FOUT})" \
    eval 'grep -qx "exit=4" "$SA/finish.json" && grep -qF "finish ends a merged task" "$SA/finish.json" && [ -d "$W12" ] && not grep -q "^worktree rm" "$ORCA_STATE/calls" && [ "$(comment_count 12)" = "$COUNT12" ] && contains "$FOUT" "TERMINAL:"'
check "… and that terminal closed after the error too (#66)" term_closed "$TERM12"

echo "# a launched agent that cannot take the task: it changes nothing, says so and removes its own empty worktree (#54)"
issue 7 "Строка 7" "$(printf '## Готово, когда\n\n- Строка 7 изменена\n')"
starter orca:term_start 7
check "the starting session started the agent of #7 (${REASON:-ok})" eval '[ "$STARTED" = 7 ] && [ -z "$REASON" ]'
W7="$W" H7="$(started "$W" | jq -r .handle)"
gh issue edit 7 --repo acme/shop --add-label agent:blocked >/dev/null
# shellcheck disable=SC2034 # read by the checks below (eval)
LABELS7="$(labels_of 7)"
: >"$ORCA_STATE/calls"
: >"$ORCA_STATE/setup-ran"
# shellcheck disable=SC2034 # read by the checks below (eval)
CLEANUPS7="$(cleanups)"
agent_take "$W7" "$H7" 7 orca:term_start
check "the owner blocked #7 right after the launch: confirm exit 4 at once, the agent leads nothing, says so naming its worktree, and its worktree is gone (${TOOK:0:90})" \
    eval '[ "$TOOK" != true ] && contains "$TOOK" "по задаче ничего не делаю (orca:$H7); моя worktree \`agent-issue-7\` (Orca $INST) пустая — удаляю её." && [ ! -d "$W7" ]'
check "… no label changed, no branch pushed, no setup ran, the owner still the starting session" \
    eval '[ "$(labels_of 7)" = "$LABELS7" ] && not git --git-dir="$T/origin.git" rev-parse -q --verify refs/heads/agent/issue-7 && [ ! -s "$ORCA_STATE/setup-ran" ] && [ "$(q owner 7 | jq -r .owner)" = orca:term_start ] && not has_comment 7 "Перехват подтверждён (orca:$H7)"'
# shellcheck disable=SC2034 # read by the checks below (eval)
TERM7="$(cat "$ORCA_STATE/last-terminal")"
check "… removed through a terminal of the main checkout ($TERM7): Orca removed the agent's instance by its key with its archive hook, for a call from that terminal (#66; ${ROUT})" \
    eval 'grep -q "^terminal create --worktree path:$M --title agent-queue: worktree of #7 --command bash -c " "$ORCA_STATE/calls" && grep -qx "worktree rm --worktree identity:wt2:local:$INST --run-hooks --json" "$ORCA_STATE/calls" && grep -qx "$TERM7 agent-issue-7" "$ORCA_STATE/rm-callers" && grep -qx "exit=0" "$SA/worktree-rm.json" && contains "$ROUT" "ASKED: "'
check "… then worktree_cleanup ran there, once, its output only in the private cleanup.log; no final comment — the agent's own is the last" \
    eval '[ "$(cleanups)" = "$((CLEANUPS7 + 1))" ] && grep -qx "exit=0" "$SA/cleanup.log" && grep -qxF "stale network: shop_old" "$SA/cleanup.log" && contains "$(last_comment 7)" "пустая — удаляю её." && not has_comment 7 "stale network"'
check "… and the terminal closed once its command was over" term_closed "$TERM7"

echo "# the hand-over under the lock of claim: a release of the kit and a new claim wait for it (#54; review round 1, finding 2)"
issue 13 "Строка 13" "$(printf '## Готово, когда\n\n- Строка 13 изменена\n')"
q claim orca:term_s13 13 >/dev/null 2>&1
ATT13="$(q starter orca:term_s13 13 attempt 2>/dev/null | jq -r .attempt)"
q starter orca:term_s13 13 launched "$ATT13" orca:term_a13 agent-issue-13 inst-a13 >/dev/null 2>&1
rm -f "$GH_STATE/paused" "$GH_STATE/go"
touch "$GH_STATE/pause-view"
(c=0; q confirm orca:term_a13 13 orca:term_s13 agent-issue-13 inst-a13 >"$T/confirm13.out" 2>&1 || c=$?; echo "$c" >"$T/confirm13.code") &
wait_file "$GH_STATE/paused"
check "the confirmation read the thread (the starting session leads #13, its launch recorded) and stopped before its comment" [ -e "$GH_STATE/paused" ]
# Meanwhile the kit releases #13 (agent-queue release, as a session giving up would): its label change waits for the lock.
(c=0; q release 13 >/dev/null 2>&1 || c=$?; echo "$c" >"$T/release13.code") &
sleep 2
check "… the release of the kit waits for the lock: the label is still there" \
    eval '[ ! -e "$T/release13.code" ] && [ "$(labels_of 13)" = "agent,agent:in-progress" ]'
touch "$GH_STATE/go"
wait_file "$T/confirm13.code" && wait_file "$T/release13.code"
wait
check "the confirmation came first, under the label it had read; the release after it (confirm exit $(cat "$T/confirm13.code"), release exit $(cat "$T/release13.code"))" \
    eval '[ "$(cat "$T/confirm13.code")" = 0 ] && [ "$(cat "$T/release13.code")" = 0 ] && has_comment 13 "🤖 Перехват подтверждён (orca:term_a13)" && [ "$(labels_of 13)" = agent ]'
q claim orca:term_b13 13 >/dev/null 2>&1
check "… a claim after the release: it leads now, pending, and its \`previous\` is the confirmed agent — the next starting session finds that agent by its confirmation" \
    eval '[ "$(fields "$(q owner 13)" owner pending previous)" = "orca:term_b13 true orca:term_a13" ]'
issue 14 "Строка 14" "$(printf '## Готово, когда\n\n- Строка 14 изменена\n')"
q claim orca:term_s14 14 >/dev/null 2>&1
ATT14="$(q starter orca:term_s14 14 attempt 2>/dev/null | jq -r .attempt)"
q starter orca:term_s14 14 launched "$ATT14" orca:term_a14 agent-issue-14 inst-a14 >/dev/null 2>&1
q release 14 2>/dev/null
CODE=0
OUT="$(q confirm orca:term_a14 14 orca:term_s14 agent-issue-14 inst-a14 2>/dev/null)" || CODE=$?
check "a task released after its claim (not in progress): confirm exit 4, nothing posted ($CODE: $OUT)" \
    eval '[ "$CODE" = 4 ] && [ "$(fields "$OUT" confirmed in_progress)" = "false false" ] && not has_comment 14 "Перехват подтверждён"'

echo "# a confirmation whose answer was lost: confirm again succeeds, nothing written twice (#54; review round 1 of ba46118, finding 4)"
issue 30 "Строка 30" "$(printf '## Готово, когда\n\n- Строка 30 изменена\n')"
q claim orca:term_s30 30 >/dev/null 2>&1
ATT30="$(q starter orca:term_s30 30 attempt 2>/dev/null | jq -r .attempt)"
q starter orca:term_s30 30 launched "$ATT30" orca:term_a30 agent-issue-30 inst-3001 >/dev/null 2>&1
printf '%s' "Перехват подтверждён (orca:term_a30)" >"$GH_STATE/comment-answer-lost"
CODE=0
q confirm orca:term_a30 30 orca:term_s30 agent-issue-30 inst-3001 >/dev/null 2>&1 || CODE=$?
check "the confirmation is written, but GitHub's answer is lost: confirm exit 1 (an error, never «not yours»: $CODE)" \
    eval '[ "$CODE" = 1 ] && [ "$(comments_of 30 | grep -c "Перехват подтверждён (orca:term_a30)")" = 1 ]'
CODE=0
OUT="$(q confirm orca:term_a30 30 orca:term_s30 agent-issue-30 inst-3001 2>"$T/err")" || CODE=$?
check "… the same confirm again: exit 0, confirmed, the agent leads — and no second confirmation in the thread ($CODE: $(tail -n 1 "$T/err"))" \
    eval '[ "$CODE" = 0 ] && [ "$(fields "$OUT" confirmed owner)" = "true orca:term_a30" ] && [ "$(comments_of 30 | grep -c "Перехват подтверждён (orca:term_a30)")" = 1 ]'
CODE=0
q confirm orca:term_a30 30 orca:term_s30 agent-issue-30 inst-3999 >/dev/null 2>&1 || CODE=$?
check "… a confirm of another instance of the same agent is still refused ($CODE)" eval '[ "$CODE" = 4 ] && [ "$(comments_of 30 | grep -c "Перехват подтверждён")" = 1 ]'

echo "# a starting session acting on a stale answer of owner writes nothing that decides the owner (#54; finding 2)"
issue 16 "Строка 16" "$(printf '## Готово, когда\n\n- Строка 16 изменена\n')"
q claim orca:term_x16 16 >/dev/null 2>&1
silent 16
q claim orca:term_a16 16 >/dev/null 2>&1
STALE16="$(q owner 16)"
check "A took the silent task: its claim pending, previous the silent session" [ "$(fields "$STALE16" owner pending previous)" = "orca:term_a16 true orca:term_x16" ]
# Meanwhile the owner removes agent:in-progress, B claims #16 and confirms its takeover.
gh issue edit 16 --repo acme/shop --remove-label agent:in-progress >/dev/null
q claim orca:term_b16 16 >/dev/null 2>&1
CODE=0
q starter orca:term_b16 16 takeover >/dev/null 2>&1 || CODE=$?
check "B's takeover is written: its claim is the newest and pending (exit $CODE)" eval '[ "$CODE" = 0 ] && [ "$(fields "$(q owner 16)" owner pending)" = "orca:term_b16 false" ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
COUNT16="$(comment_count 16)"
for write in "takeover" "cancel orca:term_x16" "attempt" "launched 20261130T000000Z-0a0b0c0d orca:term_task_99 agent-issue-16 inst-9901"; do
    CODE=0
    # shellcheck disable=SC2086 # the words of the write
    OUT="$(q starter orca:term_a16 16 $write 2>/dev/null)" || CODE=$?
    check "A, by its stale snapshot, «starter … $write»: exit 4, nothing written (${OUT:0:80})" \
        eval '[ "$CODE" = 4 ] && [ "$(jq -r .done <<<"$OUT")" = false ] && [ "$(comment_count 16)" = "$COUNT16" ]'
done
CODE=0
printf '🤖 блок\n' | q starter orca:term_a16 16 block - >/dev/null 2>&1 || CODE=$?
check "A's block by the stale snapshot: exit 4, no label changed, B still leads ($CODE)" \
    eval '[ "$CODE" = 4 ] && [ "$(labels_of 16)" = "agent,agent:in-progress" ] && [ "$(q owner 16 | jq -r .owner)" = orca:term_b16 ]'

echo "# only the owner before a claim is given the task back: a working starting session is not, its agent that confirmed is (#54; review round 1 of ba46118, finding 2)"
issue 31 "Строка 31" "$(printf '## Готово, когда\n\n- Строка 31 изменена\n')"
starter orca:term_a31 31
W31="$W" H31="${AGENT#orca:}"
agent_take "$W31" "$H31" 31 orca:term_a31
check "A started the agent of #31, the agent confirmed: it leads ($TOOK)" eval '[ "$TOOK" = true ] && [ "$(q owner 31 | jq -r .owner)" = "orca:$H31" ]'
# A — the starting session — still works in its terminal of the main checkout; the owner releases #31 and B claims it.
jq -n --arg m "$M" '[{handle: "term_a31", agentIdentity: "claude", worktreePath: $m, tabId: "tab-a31", leafId: "leaf-a31", title: "Claude"}]' >"$ORCA_STATE/main-terminals.json"
touch "$ORCA_STATE/working-term_a31"
q release 31 2>/dev/null
q claim orca:term_b31 31 >/dev/null 2>&1
check "B's claim is pending; \`previous\` is the agent that confirmed, not the starting session" \
    eval '[ "$(fields "$(q owner 31)" owner pending previous)" = "orca:term_b31 true orca:$H31" ]'
CODE=0
OUT="$(q starter orca:term_b31 31 cancel orca:term_a31 2>/dev/null)" || CODE=$?
check "the kit refuses to give the task back to the working starting session A: it is not \`previous\` and no comment links it to it (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ "$(jq -r .done <<<"$OUT")" = false ] && not has_comment 31 "Повторный захват ошибочный"'
starter orca:term_b31 31 claimed
check "B's starting session, as written: the terminal of A leads nothing; the agent working in its worktree is \`previous\` by its terminal and its confirmation — the task back to it (${REASON})" \
    eval '[ "$REASON" = "cancelled for orca:$H31" ] && last_comment 31 | grep -qxF "🤖 Повторный захват ошибочный (orca:term_b31): задачу ведёт orca:$H31, его worktree — Orca $INST" && [ "$(q owner 31 | jq -r .owner)" = "orca:$H31" ]'
rm -f "$ORCA_STATE/main-terminals.json" "$ORCA_STATE/working-term_a31"
issue 32 "Строка 32" "$(printf '## Готово, когда\n\n- Строка 32 изменена\n')"
q claim orca:term_old32 32 >/dev/null 2>&1
gh issue comment 32 --repo acme/shop --body "🤖 Всё ещё в работе (orca:term_new32, прежде orca:term_old32): шаг 4" >/dev/null
silent 32
q claim orca:term_b32 32 >/dev/null 2>&1
CODE=0
q starter orca:term_b32 32 cancel orca:term_other32 >/dev/null 2>&1 || CODE=$?
check "a terminal neither \`previous\` nor linked to it: no cancellation for it ($CODE)" [ "$CODE" = 4 ]
CODE=0
q starter orca:term_b32 32 cancel orca:term_new32 >/dev/null 2>&1 || CODE=$?
check "… the session resumed under a new handle, linked to \`previous\` by its comment «(<new>, прежде <old>)»: the task back to it ($CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(q owner 32 | jq -r .owner)" = orca:term_new32 ]'

echo "# one launch at a time: no claim between the attempt and its outcome, and no second agent beside the first (#54; review round 1 of ba46118, finding 1)"
issue 17 "Строка 17" "$(printf '## Готово, когда\n\n- Строка 17 изменена\n')"
: >"$ORCA_STATE/calls"
# Between A's attempt and Orca's call, the kit releases #17 and B tries to claim it.
BEFORE_LAUNCH='q release 17 >/dev/null 2>&1; CODE17=0; q claim orca:term_b17 17 >/dev/null 2>"$T/claim17.err" || CODE17=$?'
CODE17=""
starter orca:term_a17 17
BEFORE_LAUNCH=""
check "B could not claim #17 while A's attempt had no outcome: claim exit 1 naming the attempt ($CODE17: $(tail -n 1 "$T/claim17.err"))" \
    eval '[ "$CODE17" = 1 ] && grep -qF "the launch of its task agent $ATT of orca:term_a17 has no outcome yet" "$T/claim17.err" && not has_comment 17 "Взял в работу (orca:term_b17)"'
check "A launched its agent, then its record was refused — the task is not in progress any more — and the kit wrote the attempt's outcome («not recorded»: ${REASON})" \
    eval '[ "$REASON" = "not recorded" ] && [ "$STARTED" = 17 ] && not has_comment 17 "Запустил агента задачи $AGENT" && last_comment 17 | grep -qxF "🤖 Запуск агента задачи не записан (orca:term_a17), попытка $ATT: задачу ведёт orca:term_a17, задача не в работе; агент $AGENT (worktree \`${W##*/}\`, Orca $INSTANCE) её не возьмёт."'
WX="$W" HX="${AGENT#orca:}"
agent_take "$WX" "$HX" 17 orca:term_a17
check "… A's agent: confirm exit 4 at once, it removes its empty worktree (${TOOK:0:90})" \
    eval '[ "$TOOK" != true ] && [ ! -d "$WX" ] && not has_comment 17 "Перехват подтверждён (orca:$HX)"'
starter orca:term_b17 17
check "B claims now — the attempt has its outcome —, nobody works, its own attempt and agent (${REASON:-ok})" \
    eval '[ -z "$REASON" ] && [ "$STARTED" = 17 ] && has_comment 17 "Запустил агента задачи $AGENT (orca:term_b17)"'
WY="$W" HY="${AGENT#orca:}"
agent_take "$WY" "$HY" 17 orca:term_b17
check "… B's agent takes it over: one agent leads #17, one confirmation in the thread ($TOOK)" \
    eval '[ "$TOOK" = true ] && [ "$(q owner 17 | jq -r .owner)" = "orca:$HY" ] && [ "$(comments_of 17 | grep -c "агент задачи, запустил")" = 1 ]'
# The actual launches of Orca for #17: two, one after the other — the second only once the first agent's worktree was gone.
grep -nE "^worktree (create --name agent-issue-17 |rm --worktree identity:wt2:local:)" "$ORCA_STATE/calls" >"$T/launches17"
check "Orca was asked to launch twice for #17, never while an agent of an earlier launch was there: create, its removal, create ($(cut -c1-40 "$T/launches17" | paste -sd '|'))" \
    eval '[ "$(grep -c "worktree create" "$T/launches17")" = 2 ] && [ "$(grep -nE "worktree (create|rm)" "$T/launches17" | cut -d: -f3 | cut -c1-15 | paste -sd " ")" = "worktree create worktree rm --w worktree create" ]'
# An attempt is tied to the claim it was made for: a late record of it after a newer claim of the same session is refused.
issue 24 "Строка 24" "$(printf '## Готово, когда\n\n- Строка 24 изменена\n')"
q claim orca:term_s24 24 >/dev/null 2>&1
ATT24="$(q starter orca:term_s24 24 attempt 2>/dev/null | jq -r .attempt)"
CODE=0
OUT="$(q starter orca:term_s24 24 attempt 2>/dev/null)" || CODE=$?
check "a second attempt while the first has no outcome: refused, the open one named ($CODE)" \
    eval '[ "$CODE" = 4 ] && [ "$(jq -r .open.id <<<"$OUT")" = "$ATT24" ]'
# The attempt outlives its 15 minutes without an outcome (its Orca call hung); the session claims #24 again later.
jq --arg a "$ATT24" 'map(if .number == 24 then .comments |= map(if (.body | contains($a)) then .createdAt = "2026-01-01T00:00:00Z" else . end) else . end)' \
    "$GH_STATE/issues.json" >"$GH_STATE/i.tmp" && mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
q release 24 2>/dev/null
CODE=0
q claim orca:term_s24 24 >/dev/null 2>&1 || CODE=$?
check "… an attempt older than 15 minutes holds the task no more: the claim again ($CODE)" [ "$CODE" = 0 ]
CODE=0
OUT="$(q starter orca:term_s24 24 launched "$ATT24" orca:term_a24 agent-issue-24 inst-2401 2>/dev/null)" || CODE=$?
check "… the late record of the old attempt after the newer claim: refused, written as its outcome «не записан» (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && not has_comment 24 "Запустил агента задачи orca:term_a24" && has_comment 24 "🤖 Запуск агента задачи не записан (orca:term_s24), попытка $ATT24"'
CODE=0
q confirm orca:term_a24 24 orca:term_s24 agent-issue-24 inst-2401 >/dev/null 2>&1 || CODE=$?
check "… and its agent never confirms ($CODE)" eval '[ "$CODE" = 4 ] && not has_comment 24 "Перехват подтверждён"'

echo "# a launched agent not yet confirmed while another session claims: waited for, never cancelled for (#54; finding 3)"
issue 18 "Строка 18" "$(printf '## Готово, когда\n\n- Строка 18 изменена\n')"
starter orca:term_a18 18
WA="$W" HA="${AGENT#orca:}"
check "A started its agent and recorded the launch, then ended; the agent has not confirmed yet (${REASON:-ok})" \
    eval '[ -z "$REASON" ] && [ "$STARTED" = 18 ] && has_comment 18 "Запустил агента задачи orca:$HA (orca:term_a18)"'
gh issue edit 18 --repo acme/shop --remove-label agent:in-progress >/dev/null
PS_BEFORE="$(grep -c '^worktree ps --agent-wait' "$ORCA_STATE/calls" || true)"
(starter orca:term_b18 18; printf '%s|%s|%s|%s\n' "$STARTED" "$AGENT" "$W" "$REASON" >"$T/b18.out") &
for _ in $(seq 200); do [ "$(grep -c '^worktree ps --agent-wait' "$ORCA_STATE/calls" || true)" -ge "$((PS_BEFORE + 2))" ] && break; sleep 0.1; done
check "B claimed: its claim pending, \`previous\` A — the starting session that has ended, not the agent working in A's worktree" \
    eval '[ "$(fields "$(q owner 18)" owner pending previous)" = "orca:term_b18 true orca:term_a18" ] && [ -e "$T/waited-18" ]'
agent_take "$WA" "$HA" 18 orca:term_a18
wait
# shellcheck disable=SC2034 # read by the checks below (eval)
IFS='|' read -r B18_STARTED B18_AGENT B18_W B18_REASON <"$T/b18.out"
check "A's agent: its confirm sees B's claim — exit 4, it removes its empty worktree (${TOOK:0:90})" \
    eval 'contains "$TOOK" "🤖 Задачу ведёт orca:term_b18 — по задаче ничего не делаю (orca:$HA)" && grep -qx "exit=0" "$SA/worktree-rm.json" && not has_comment 18 "Перехват подтверждён (orca:$HA)"'
check "B waited for that definite outcome and never returned the task to A: no «Повторный захват ошибочный», B took it over and started its own agent (${B18_REASON:-ok})" \
    eval '[ -z "$B18_REASON" ] && [ "$B18_STARTED" = 18 ] && not has_comment 18 "Повторный захват ошибочный" && has_comment 18 "Перехват подтверждён (orca:term_b18): предыдущий координатор не работает" && has_comment 18 "Запустил агента задачи $B18_AGENT (orca:term_b18)"'
agent_take "$B18_W" "${B18_AGENT#orca:}" 18 orca:term_b18
check "… and B's agent leads #18 ($TOOK)" eval '[ "$TOOK" = true ] && [ "$(q owner 18 | jq -r .owner)" = "$B18_AGENT" ]'

echo "# a launch never recorded: the agent takes nothing over; a block after the agent's confirmation is refused (#54; finding 2)"
issue 20 "Строка 20" "$(printf '## Готово, когда\n\n- Строка 20 изменена\n')"
touch "$ORCA_STATE/lose-always"
: >"$ORCA_STATE/calls"
starter orca:term_a20 20
rm -f "$ORCA_STATE/lose-always"
check "every answer of Orca lost: A blocks the task through starter … failed, while it still leads — the attempt's outcome first (${REASON})" \
    eval '[ "$REASON" = "blocked (0): launch unknown" ] && [ "$(labels_of 20)" = "agent,agent:blocked" ] && [ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 4 ] && has_comment 20 "🤖 Запуск агента задачи не удался (orca:term_a20), попытка $ATT."'
W20="$FAKE_WS/agent-issue-20" H20="$(started "$FAKE_WS/agent-issue-20" | jq -r .handle)"
agent_take "$W20" "$H20" 20 orca:term_a20
check "… the agent Orca did start: no record of its launch, the task blocked — confirm exit 4, it removes its worktree (${TOOK:0:90})" \
    eval '[ "$TOOK" != true ] && [ ! -d "$W20" ] && not has_comment 20 "Перехват подтверждён (orca:$H20)"'
issue 21 "Строка 21" "$(printf '## Готово, когда\n\n- Строка 21 изменена\n')"
starter orca:term_a21 21
W21="$W" H21="${AGENT#orca:}" ATT21="$ATT"
agent_take "$W21" "$H21" 21 orca:term_a21
check "the agent of #21 confirmed ($TOOK)" [ "$TOOK" = true ]
for how in "block -" "failed $ATT21 -"; do
    CODE=0
    # shellcheck disable=SC2086 # the words of the write
    printf '🤖 Orca не подтвердила запуск: ответ потерян.\n' | q starter orca:term_a21 21 $how >/dev/null 2>&1 || CODE=$?
    check "«starter … $how» of the starting session after its agent confirmed (an outcome it thought lost): exit 4 — no label changed, the agent leads ($CODE)" \
        eval '[ "$CODE" = 4 ] && [ "$(labels_of 21)" = "agent,agent:in-progress" ] && [ "$(q owner 21 | jq -r .owner)" = "orca:$H21" ] && not has_comment 21 "ответ потерян" && not has_comment 21 "не удался"'
done
issue 22 "Строка 22" "$(printf '## Готово, когда\n\n- Строка 22 изменена\n')"
q claim orca:term_s22 22 >/dev/null 2>&1
ATT22="$(q starter orca:term_s22 22 attempt 2>/dev/null | jq -r .attempt)"
q starter orca:term_s22 22 launched "$ATT22" orca:term_a22 agent-issue-22 inst-2201 >/dev/null 2>&1
CODE=0
OUT="$(q confirm orca:term_a22 22 orca:term_s22 agent-issue-22 inst-2299 2>"$T/err")" || CODE=$?
check "confirm for another instance than the launch recorded: it waits for its record, none comes — exit 4, nothing written ($CODE: $(tail -n 1 "$T/err"))" \
    eval '[ "$CODE" = 4 ] && [ "$(jq -r .confirmed <<<"$OUT")" = false ] && not has_comment 22 "Перехват подтверждён" && grep -qF "recorded no launch of orca:term_a22 in worktree agent-issue-22 (Orca inst-2299)" "$T/err"'
q release 22 2>/dev/null
q claim orca:term_s22 22 >/dev/null 2>&1
CODE=0
OUT="$(q confirm orca:term_a22 22 orca:term_s22 agent-issue-22 inst-2201 2>/dev/null)" || CODE=$?
check "a launch recorded for an earlier claim of the same session does not count for its newer claim: exit 4 ($CODE)" \
    eval '[ "$CODE" = 4 ] && not has_comment 22 "Перехват подтверждён"'
ATT22B="$(q starter orca:term_s22 22 attempt 2>/dev/null | jq -r .attempt)"
q starter orca:term_s22 22 launched "$ATT22B" orca:term_a22 agent-issue-22 inst-2202 >/dev/null 2>&1
CODE=0
OUT="$(q starter orca:term_s22 22 launched "$ATT22B" orca:term_a22 agent-issue-22 inst-2202 2>/dev/null)" || CODE=$?
check "the record of a launch repeated (an answer the starting session thought lost): exit 0, done, no second record ($CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -r .done <<<"$OUT")" = true ] && [ "$(comments_of 22 | grep -c "Запустил агента задачи.*попытка $ATT22B\\.")" = 1 ]'
CODE=0
q confirm orca:term_a22 22 orca:term_s22 agent-issue-22 inst-2202 >/dev/null 2>&1 || CODE=$?
check "… the launch recorded for an attempt of the newer claim does ($CODE)" eval '[ "$CODE" = 0 ] && has_comment 22 "Перехват подтверждён (orca:term_a22): агент задачи, запустил orca:term_s22; worktree \`agent-issue-22\` (Orca inst-2202)."'
CODE=0
q starter orca:term_s22 22 launched "$ATT22B" orca:term_a22 agent-issue-22 inst-2202 >/dev/null 2>&1 || CODE=$?
check "… its record repeated once more after the agent took the task over: still exit 0 — it is written —, no second record, the agent leads ($CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(comments_of 22 | grep -c "Запустил агента задачи.*попытка $ATT22B\\.")" = 1 ] && [ "$(q owner 22 | jq -r .owner)" = orca:term_a22 ]'
CODE=0
q starter orca:term_s22 22 launched "$ATT22B" orca:term_a22 agent-issue-22 inst-2209 >/dev/null 2>&1 || CODE=$?
check "… a record of the same attempt naming another instance: refused, nothing written ($CODE)" \
    eval '[ "$CODE" = 4 ] && not has_comment 22 "Orca inst-2209" && [ "$(q owner 22 | jq -r .owner)" = orca:term_a22 ]'

echo "# the task agent's own removal names its instance, never the path: a worktree that took its path stays (#54; review round 1 of ba46118, finding 6)"
issue 28 "Строка 28" "$(printf '## Готово, когда\n\n- Строка 28 изменена\n')"
starter orca:term_start 28
W28="$W" H28="${AGENT#orca:}"
gh issue edit 28 --repo acme/shop --add-label agent:blocked >/dev/null
# The agent read its instance and key, then — before its deferred removal ran — another instance took the path.
OUT="$(cd "$W28" && ORCA_TERMINAL_HANDLE="$H28" bash -c "$(fill "$YOURS_BLOCK" "<N>=28")" 2>&1)"
KEY28="$(sed -n 's/^KEY=//p' <<<"$OUT")"
check "«Your worktree» prints the identity key of the instance (KEY=$KEY28)" eval '[ "$KEY28" = "wt2:local:$(cat "$ORCA_STATE/inst_agent-issue-28")" ]'
printf 'inst-9998\n' >"$ORCA_STATE/inst_agent-issue-28"
SA28="$T/cache/issue-28/agent-own"
mkdir -p "$SA28"
own_rm "$W28" "$SA28" "$KEY28"
check "its removal, by that key, removes nothing: the worktree now at the path (another instance) stays ($(head -c 160 "$SA28/worktree-rm.json" | tr '\n' ' '))" \
    eval '[ -d "$W28" ] && grep -qF "selector_not_found" "$SA28/worktree-rm.json" && grep -qx "worktree rm --worktree identity:$KEY28 --run-hooks --json" "$ORCA_STATE/calls"'

echo "# finish: only for the agent that leads a merged task and its confirmed Orca instance; safe words on GitHub (findings 5-8 of the rounds)"
issue 15 "Строка 15" "$(printf '## Готово, когда\n\n- Строка 15 изменена\n')"
starter orca:term_start 15
W15="$W" H15="$(started "$W" | jq -r .handle)"
agent_take "$W15" "$H15" 15 orca:term_start
INST15="$INST"
q release 15 2>/dev/null
merged_by_hand 15
printf '🤖 Влито: PR #515.\n' >"$SA/final.md"
# shellcheck disable=SC2034 # read by the checks below (eval)
COUNT15="$(comment_count 15)"
: >"$ORCA_STATE/calls"
CODE=0
q finish orca:term_intruder 15 "$W15" "$SA/final.md" >/dev/null 2>"$T/err" || CODE=$?
check "another owner: exit 4, no worktree rm, nothing posted ($CODE: $(tail -n 1 "$T/err"))" \
    eval '[ "$CODE" = 4 ] && [ -d "$W15" ] && not grep -q "^worktree rm" "$ORCA_STATE/calls" && [ "$(comment_count 15)" = "$COUNT15" ] && [ ! -e "$SA/finish-state.json" ]'
printf 'inst-9999\n' >"$ORCA_STATE/inst_agent-issue-15"
CODE=0
q finish "orca:$H15" 15 "$W15" "$SA/final.md" >/dev/null 2>"$T/err" || CODE=$?
printf '%s\n' "$INST15" >"$ORCA_STATE/inst_agent-issue-15"
check "a replaced instance at the same path (Orca shows inst-9999, the agent confirmed $INST15): exit 4, no worktree rm, nothing posted ($CODE: $(tail -n 1 "$T/err"))" \
    eval '[ "$CODE" = 4 ] && [ -d "$W15" ] && not grep -q "^worktree rm" "$ORCA_STATE/calls" && [ "$(comment_count 15)" = "$COUNT15" ] && grep -qF "another worktree took its place" "$T/err"'
touch "$ORCA_STATE/archive-fails"
SAW_BEFORE="$(wc -l <"$T/cache/cleanup-saw")"
finish_task "$W15" "$SA" "orca:$H15" 15
rm -f "$ORCA_STATE/archive-fails"
# shellcheck disable=SC2034 # read by the checks below (eval)
DIAG15="$(head -n 1 "$SA/finish.json" | jq -r .diagnostics)"
check "Orca refused (worktree_archive_hook_failed, its message carrying the hook's output): the worktree stays, finish exit 0 ($(head -n 1 "$SA/finish.json"))" \
    eval '[ -d "$W15" ] && grep -qx "exit=0" "$SA/finish.json" && [ "$(fields "$(head -n 1 "$SA/finish.json")" removed orca cleanup.ran)" = "false refused worktree_archive_hook_failed false" ]'
check "… the clean-up did not run: the worktree was not removed" [ "$(wc -l <"$T/cache/cleanup-saw")" = "$SAW_BEFORE" ]
check "… the owner sees the refusal in the final comment by Orca's code and exit code, with the command that removes that very instance" \
    eval 'last_comment 15 | grep -qF "🤖 Влито: PR #515." && last_comment 15 | grep -qF "⚠ worktree \`agent-issue-15\` не удалена: Orca отказала (\`worktree_archive_hook_failed\`, код выхода 1) — удалите её в Orca (\`orca worktree rm --worktree identity:wt2:local:$INST15 --run-hooks\`)" && last_comment 15 | grep -qF "очистка после удаления worktree не запускалась" && ! { last_comment 15 | grep -qF "path:"; }'
check "… that removal was asked from the terminal of the main checkout, and the terminal closed after the refusal too (#66)" \
    eval 'grep -qx "$(cat "$ORCA_STATE/last-terminal") agent-issue-15" "$ORCA_STATE/rm-callers" && term_closed "$(cat "$ORCA_STATE/last-terminal")"'
check "… the hook's output — the invented private marker — never reached GitHub; it stays in the private diagnostics file (data_rule)" \
    eval 'not grep -qF "PRIVATE-MARKER-4471" "$GH_STATE/issues.json" && not grep -qF "PRIVATE-MARKER-4471" "$GH_STATE/calls.log" && grep -qF "PRIVATE-MARKER-4471" "$DIAG15" && [ "$(stat -c %a "$DIAG15")" = 600 ]'
# Review round 1 of ba46118, finding 5: the comment file is never a file finish writes — its diagnostics, its record.
# The record of the refusal above set aside first: each of these is a fresh finish of #15, whose worktree is still
# there — one that took such a file for the agent's text would post the hook's output.
mkdir -p "$SA/old" && mv "$SA/finish-state.json" "$SA/old/"
ln -s "$DIAG15" "$SA/final-link.md"
for comment in "$DIAG15" "$SA/final-link.md" "$SA/old/finish-state.json"; do
    CODE=0
    q finish "orca:$H15" 15 "$W15" "$comment" >/dev/null 2>"$T/err" || CODE=$?
    check "the comment file is ${comment##*/} — a file finish writes (or a link to it): exit 4, nothing removed or posted ($CODE, the hook's marker on GitHub $(grep -o PRIVATE-MARKER-4471 "$GH_STATE/issues.json" | grep -c .) times: $(tail -n 1 "$T/err" | cut -c1-90))" \
        eval '[ "$CODE" = 4 ] && [ -d "$W15" ] && [ "$(comment_count 15)" = "$((COUNT15 + 1))" ] && not grep -qF "PRIVATE-MARKER-4471" "$GH_STATE/issues.json" && [ ! -e "$SA/finish-state.json" ]'
done
# A fresh finish of #15 again (its record of the refusal set aside): jq fails on Orca's answer after the removal.
printf '%s' '"refused " + (.error.code' >"$ORCA_STATE/jq-fails"
# shellcheck disable=SC2034 # read by the checks below (eval)
CLEANUPS15="$(cleanups)"
finish_task "$W15" "$SA" "orca:$H15" 15
: >"$ORCA_STATE/jq-fails"
check "jq failing on Orca's answer after the removal: finish exit 1 — an error, never «no answer» with success — and the final comment still posted naming it, the stage kept (finding 10; $(tail -n 1 "$SA/finish.json"))" \
    eval 'grep -qx "exit=1" "$SA/finish.json" && last_comment 15 | grep -qF "🤖 Влито: PR #515." && last_comment 15 | grep -qF "⚠ finish не довёл конец задачи на этапе removing: jq failed on Orca'"'"'s answer to the removal" && [ "$(jq -r .stage "$SA/finish-state.json")" = removing ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
COUNT15B="$(comment_count 15)" RMS15="$(grep -c "^worktree rm" "$ORCA_STATE/calls")"
finish_task "$W15" "$SA" "orca:$H15" 15
check "… the same finish again: the worktree gone, Orca not asked again, the clean-up once, the outcome alone in one more comment — never the agent's text twice (review round 1 of ba46118, finding 7; $(tail -n 1 "$SA/finish.json"))" \
    eval 'grep -qx "exit=0" "$SA/finish.json" && [ "$(grep -c "^worktree rm" "$ORCA_STATE/calls")" = "$RMS15" ] && [ "$(cleanups)" = "$((CLEANUPS15 + 1))" ] && [ "$(comment_count 15)" = "$((COUNT15B + 1))" ] && last_comment 15 | grep -qF "🤖 Итог finish: worktree \`agent-issue-15\` удалена." && [ "$(comments_of 15 | grep -c "Влито: PR #515")" = 2 ]'

# merged_task <issue>: a task its agent took over and that is merged now (by hand, as GitHub shows it): sets WM, HM, SM.
merged_task() {
    issue "$1" "Строка $1" "$(printf '## Готово, когда\n\n- Строка %s изменена\n' "$1")"
    starter orca:term_start "$1"
    WM="$W" HM="${AGENT#orca:}"
    agent_take "$WM" "$HM" "$1" orca:term_start
    SM="$SA"
    q release "$1" 2>/dev/null
    merged_by_hand "$1"
    printf '🤖 Влито: PR #%s.\n' "$((500 + $1))" >"$SM/final.md"
}
echo "# finish after a lost answer of Orca or a failure of GitHub: it goes on, never repeating a stage (#54; review round 1 of ba46118, finding 7)"
merged_task 25
touch "$ORCA_STATE/rm-answer-lost"
CLEANUPS="$(cleanups)"
finish_task "$WM" "$SM" "orca:$HM" 25
rm -f "$ORCA_STATE/rm-answer-lost"
check "Orca removed the worktree, its answer lost: finish waits for the result, sees it gone, runs the clean-up once and posts the comment, exit 0 ($(head -n 1 "$SM/finish.json"))" \
    eval 'grep -qx "exit=0" "$SM/finish.json" && [ "$(fields "$(head -n 1 "$SM/finish.json")" removed orca stage)" = "true removed-after-no-answer commented" ] && [ "$(cleanups)" = "$((CLEANUPS + 1))" ] && last_comment 25 | grep -qxF "worktree \`agent-issue-25\` удалена." && [ "$(grep -c "^worktree rm --worktree identity:wt2:local:$INST" "$ORCA_STATE/calls")" = 1 ]'
merged_task 26
printf '%s' "Влито: PR #526." >"$GH_STATE/comment-fails"
echo 2 >"$GH_STATE/comment-fails-left"
# shellcheck disable=SC2034 # read by the checks below (eval)
CLEANUPS="$(cleanups)" COUNT26="$(comment_count 26)"
export AGENT_QUEUE_FINISH_POST_ATTEMPTS=2 AGENT_QUEUE_FINISH_POST_PAUSE_SECONDS=0
finish_task "$WM" "$SM" "orca:$HM" 26
unset AGENT_QUEUE_FINISH_POST_ATTEMPTS
check "GitHub refuses the final comment twice after the removal: finish exit 1, its record at «posting», nothing posted ($(tail -n 1 "$SM/finish.json"))" \
    eval 'grep -qx "exit=1" "$SM/finish.json" && [ "$(jq -r .stage "$SM/finish-state.json")" = posting ] && [ "$(comment_count 26)" = "$COUNT26" ] && [ ! -d "$WM" ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
RMS="$(grep -c "^worktree rm" "$ORCA_STATE/calls")"
finish_task "$WM" "$SM" "orca:$HM" 26
rm -f "$GH_STATE/comment-fails" "$GH_STATE/comment-fails-left"
check "… the same finish later (the worktree long gone): the comment once — no removal asked, no clean-up again (exit $(tail -n 1 "$SM/finish.json"))" \
    eval 'grep -qx "exit=0" "$SM/finish.json" && [ "$(comment_count 26)" = "$((COUNT26 + 1))" ] && last_comment 26 | grep -qF "🤖 Влито: PR #526." && [ "$(grep -c "^worktree rm" "$ORCA_STATE/calls")" = "$RMS" ] && [ "$(cleanups)" = "$((CLEANUPS + 1))" ]'
merged_task 27
printf '%s' "Влито: PR #527." >"$GH_STATE/comment-answer-lost"
# shellcheck disable=SC2034 # read by the checks below (eval)
COUNT27="$(comment_count 27)"
finish_task "$WM" "$SM" "orca:$HM" 27
check "the final comment posted but GitHub's answer lost: finish finds it by its line «(finish <id>)» and never posts it twice (exit $(tail -n 1 "$SM/finish.json"))" \
    eval 'grep -qx "exit=0" "$SM/finish.json" && [ "$(comment_count 27)" = "$((COUNT27 + 1))" ] && [ "$(comments_of 27 | grep -c "Влито: PR #527")" = 1 ]'
# An error after the removal posts the agent's text with the error; GitHub took that comment, but its answer was lost.
merged_task 36
printf '%s' '"refused " + (.error.code' >"$ORCA_STATE/jq-fails"
printf '%s' "finish не довёл конец задачи" >"$GH_STATE/comment-answer-lost"
finish_task "$WM" "$SM" "orca:$HM" 36
: >"$ORCA_STATE/jq-fails"
# shellcheck disable=SC2034 # read by the checks below (eval)
COUNT36="$(comment_count 36)"
check "an error after the removal: finish exit 1, its comment with the agent's text and «(finish <id>, ошибка)» reached GitHub though its answer was lost ($(tail -n 1 "$SM/finish.json"))" \
    eval 'grep -qx "exit=1" "$SM/finish.json" && last_comment 36 | grep -qF "🤖 Влито: PR #536." && last_comment 36 | grep -qE "^\(finish [0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}, ошибка\)$" && [ ! -e "$SM/finish-state.json.posted" ]'
finish_task "$WM" "$SM" "orca:$HM" 36
check "… the same finish again finds that comment by its line: the outcome alone in one more comment — the agent's text never twice (exit $(tail -n 1 "$SM/finish.json"))" \
    eval 'grep -qx "exit=0" "$SM/finish.json" && [ "$(comment_count 36)" = "$((COUNT36 + 1))" ] && last_comment 36 | grep -qF "🤖 Итог finish: worktree \`agent-issue-36\` удалена." && [ "$(comments_of 36 | grep -c "Влито: PR #536")" = 1 ]'
unset AGENT_QUEUE_FINISH_POST_PAUSE_SECONDS
merged_task 29
printf '%s' 'select(test($re))' >"$ORCA_STATE/jq-fails"
finish_task "$WM" "$SM" "orca:$HM" 29
: >"$ORCA_STATE/jq-fails"
check "jq failing on report_if: finish posts the comment with the warning, then exit 1 — never 0 (review round 1 of ba46118, finding 8; $(tail -n 1 "$SM/finish.json"))" \
    eval 'grep -qx "exit=1" "$SM/finish.json" && last_comment 29 | grep -qF "⚠ вывод очистки не проверен на \`worktree_cleanup.report_if\`: jq не применил шаблон." && [ "$(fields "$(head -n 1 "$SM/finish.json")" cleanup.report_error stage)" = "true commented" ]'

echo "# the agent's own worktree goes through a terminal of the main checkout: Orca refuses its removal from the worktree's own terminal (#66)"
# A sleep that returns at once (only where a check runs the block with it first in PATH): the minute of waiting for
# finish goes by at once, each pause logged.
mkdir -p "$T/fast"
printf '#!/bin/sh\nprintf "sleep %%s\\n" "$*" >>"$ORCA_STATE/fast-sleeps"\n' >"$T/fast/sleep"
chmod +x "$T/fast/sleep"
# finish_block <S> <issue> [PATH]: the step 8 block of the adapter for merged_task's WM and HM, as written, from the
# agent's own terminal; FOUT — what it printed.
finish_block() {
    rm -f "$1/finish.json" "$1/terminal-create.json"
    FOUT="$(cd "$WM" && PATH="${3:-$PATH}" ORCA_TERMINAL_HANDLE="$HM" bash -c "$(fill "$FINISH_BLOCK" "<M>=$M" "<W>=$WM" "<S>=$1" "<owner>=orca:$HM" "<N>=$2" \
        "<KEY>=wt2:local:$(cat "$ORCA_STATE/inst_${WM##*/}")" "<repo>=acme/shop")" 2>&1)" || true
}
merged_task 40
KEY40="wt2:local:$(cat "$ORCA_STATE/inst_${WM##*/}")"
OUT="$(cd "$WM" && ORCA_TERMINAL_HANDLE="$HM" setsid -w bash -c 'orca worktree rm --worktree "identity:$1" --run-hooks --json' _ "$KEY40" 2>&1)" || true
check "the old way — Orca asked from the agent's own terminal, in a process of its own (setsid) —: refused, caller_terminal_in_target_workspace, nothing removed (${OUT:0:120})" \
    eval '[ -d "$WM" ] && [ "$(jq -r .error.code <<<"$OUT")" = caller_terminal_in_target_workspace ] && [ "$(tail -n 1 "$ORCA_STATE/rm-callers")" = "$HM agent-issue-40" ]'
# Orca opens the terminal but its caller gets an error; finish starts there and is held before its first stage.
# shellcheck disable=SC2034 # read by the checks below (eval)
COUNT40="$(comment_count 40)"
BEFORE="$(terminals)"
rm -f "$ORCA_STATE/ps-held"
touch "$ORCA_STATE/terminal-lost" "$ORCA_STATE/ps-gate"
finish_block "$SM" 40
wait_file "$ORCA_STATE/ps-held"
check "Orca did not confirm the terminal (runtime_timeout), yet opened it: finish started there — its finish.json — and has not recorded its first stage; the block saw it and posts nothing (${FOUT})" \
    eval 'contains "$FOUT" "STARTED: Orca did not confirm the terminal (exit 1), but finish started in it" && [ -e "$SM/finish.json" ] && [ ! -e "$SM/finish-state.json" ] && [ "$(comment_count 40)" = "$COUNT40" ] && [ -d "$WM" ]'
rm -f "$ORCA_STATE/ps-gate" "$ORCA_STATE/terminal-lost"
for _ in $(seq 200); do grep -q '^exit=' "$SM/finish.json" 2>/dev/null && break; sleep 0.1; done
term_end "$BEFORE"
check "… finish went on after the agent's check, up to its comment: one final comment in the task, from finish — the worktree removed, the terminal closed ($(tail -n 1 "$SM/finish.json"))" \
    eval 'grep -qx "exit=0" "$SM/finish.json" && [ "$(comment_count 40)" = "$((COUNT40 + 1))" ] && last_comment 40 | grep -qF "🤖 Влито: PR #540." && last_comment 40 | grep -qxF "worktree \`agent-issue-40\` удалена." && last_comment 40 | grep -qE "^\(finish " && not has_comment 40 "Orca не подтвердила" && [ ! -d "$WM" ] && term_closed "$(cat "$ORCA_STATE/last-terminal")"'
# Orca refuses the terminal: finish never starts.
merged_task 41
# shellcheck disable=SC2034 # read by the checks below (eval)
KEY41="wt2:local:$(cat "$ORCA_STATE/inst_${WM##*/}")" COUNT41="$(comment_count 41)" CLEANUPS41="$(cleanups)" BEFORE="$(terminals)"
touch "$ORCA_STATE/terminal-refused"
: >"$ORCA_STATE/fast-sleeps"
finish_block "$SM" 41 "$T/fast:$PATH"
rm -f "$ORCA_STATE/terminal-refused"
check "Orca refused the terminal (runtime_unavailable), finish never started: the block waited a minute for it — 60 pauses of a second —, then posted the final comment itself (${FOUT})" \
    eval 'contains "$FOUT" "POSTED: Orca did not confirm the terminal (exit 1), finish did not start" && [ "$(grep -cx "sleep 1" "$ORCA_STATE/fast-sleeps")" = 60 ] && [ ! -e "$SM/finish.json" ] && [ "$(terminals)" = "$BEFORE" ] && [ "$(comment_count 41)" = "$((COUNT41 + 1))" ]'
check "… the agent's text with «⚠»: Orca did not confirm the terminal of the main checkout, its code, the command that removes the instance, the clean-up not run; the worktree stays, nothing removed or cleaned" \
    eval 'last_comment 41 | grep -qF "🤖 Влито: PR #541." && last_comment 41 | grep -qxF "⚠ worktree \`agent-issue-41\` не удалена: Orca не подтвердила открытие терминала основного чекаута (\`runtime_unavailable\`), и \`finish\` в нём за минуту не начался — удалите её в Orca (\`orca worktree rm --worktree identity:$KEY41 --run-hooks\`); очистка после удаления worktree не запускалась." && [ -d "$WM" ] && [ "$(cleanups)" = "$CLEANUPS41" ] && not grep -q " agent-issue-41$" "$ORCA_STATE/rm-callers"'
check "… Orca's answer kept privately beside the agent's files" eval 'grep -qF runtime_unavailable "$SM/terminal-create.json" && [ "$(stat -c %a "$SM/terminal-create.json")" = 600 ]'

echo "# … and the agent that leaves without a merge (step 9): the removal, then the clean-up, in that terminal; nothing posted (#66)"
issue 42 "Строка 42" "$(printf '## Готово, когда\n\n- Строка 42 изменена\n')"
starter orca:term_start 42
W42="$W" H42="${AGENT#orca:}"
agent_take "$W42" "$H42" 42 orca:term_start
SA42="$SA" KEY42="$KEY"
printf '🤖 Нужен ответ владельца. Ответьте в комментарии и снимите метку `agent:blocked` — задача вернётся в очередь.\n' | q block 42 - >/dev/null 2>&1
# shellcheck disable=SC2034 # read by the checks below (eval)
COUNT42="$(comment_count 42)" CLEANUPS42="$(cleanups)"
touch "$ORCA_STATE/archive-fails"
own_rm "$W42" "$SA42" "$KEY42"
rm -f "$ORCA_STATE/archive-fails"
check "blocked, Orca refuses the removal in the terminal of the main checkout (worktree_archive_hook_failed): the worktree stays without a clean-up, nothing posted, the terminal closed after the error (${ROUT})" \
    eval '[ "$TOOK" = true ] && [ -d "$W42" ] && grep -qF worktree_archive_hook_failed "$SA42/worktree-rm.json" && grep -qx "exit=1" "$SA42/worktree-rm.json" && [ ! -e "$SA42/cleanup.log" ] && [ "$(cleanups)" = "$CLEANUPS42" ] && [ "$(comment_count 42)" = "$COUNT42" ] && term_closed "$(cat "$ORCA_STATE/last-terminal")"'
BEFORE="$(terminals)"
touch "$ORCA_STATE/terminal-refused"
own_rm "$W42" "$SA42" "$KEY42"
rm -f "$ORCA_STATE/terminal-refused"
check "Orca refuses the terminal: the agent asked once and checks and posts nothing more — no terminal, no removal, no clean-up, the worktree stays for a takeover (${ROUT})" \
    eval 'contains "$ROUT" "ASKED: Orca was asked for a terminal of the main checkout that removes your worktree (exit 1)" && [ "$(terminals)" = "$BEFORE" ] && [ ! -e "$SA42/worktree-rm.json" ] && [ -d "$W42" ] && [ "$(cleanups)" = "$CLEANUPS42" ] && [ "$(comment_count 42)" = "$COUNT42" ]'
cp "$M/.agent-queue/config.json" "$T/config.good"
jq 'del(.worktree_cleanup)' "$T/config.good" >"$M/.agent-queue/config.json"
own_rm "$W42" "$SA42" "$KEY42"
cp "$T/config.good" "$M/.agent-queue/config.json"
check "a config without worktree_cleanup: the terminal removes the worktree for a call from it ($(cat "$SA42/worktree-rm.json" | tr '\n' ' ' | cut -c1-200))" \
    eval '[ ! -d "$W42" ] && grep -qx "exit=0" "$SA42/worktree-rm.json" && grep -qx "$(cat "$ORCA_STATE/last-terminal") agent-issue-42" "$ORCA_STATE/rm-callers"'
check "… runs no clean-up, posts nothing, and the terminal closes ($(cat "$SA42/cleanup.log" 2>/dev/null | tr '\n' ' ' | cut -c1-200))" \
    eval '[ ! -e "$SA42/cleanup.log" ] && [ "$(cleanups)" = "$CLEANUPS42" ] && [ "$(comment_count 42)" = "$COUNT42" ] && term_closed "$(cat "$ORCA_STATE/last-terminal")"'

echo "# a picture in the list whose content does not open stops the task before its setup (#54; review round 1 of ba46118, finding 3)"
PIC_SECTION='## Утверждённая картина

- Ссылка: https://share.example/a/pic33
- id: pic33
- Срок: 2099-01-01T00:00:00Z
- Показывает для этой задачи: раздел «Строка 33», экран формы и его состояния'
jq -n '{ok: true, result: {nextCursor: null, artifacts: [{shareUrl: "https://share.example/a/pic33", artifact: {slug: "pic33", expiresAt: "2099-01-01T00:00:00Z", deletedAt: null}},
    {shareUrl: "https://share.example/a/pic34", artifact: {slug: "pic34", expiresAt: "2099-01-01T00:00:00Z", deletedAt: null}}]}}' >"$ORCA_STATE/artifacts.json"
printf 'https://share.example/files/pic33.html\n' >"$ORCA_STATE/picture-src"
printf '404 49\n' >"$ORCA_STATE/picture-file"
issue 33 "Строка 33" "$(printf '## Готово, когда\n\n- Строка 33 изменена\n\n%s\n' "$PIC_SECTION")"
starter orca:term_start 33
: >"$ORCA_STATE/setup-ran" && : >"$ORCA_STATE/browser-calls"
agent_take "$W" "${AGENT#orca:}" 33 orca:term_start
check "the publication is in Orca's list with its link and not expired, but its own file answers 404: the agent blocks before the setup — the setup never ran ($TOOK)" \
    eval '[ "$TOOK" = "picture (4)" ] && [ ! -s "$ORCA_STATE/setup-ran" ] && [ "$(labels_of 33)" = "agent,agent:blocked" ] && last_comment 33 | grep -qF "NOT OPENED: https://share.example/a/pic33 — the picture'"'"'s own file answers HTTP 404"'
check "… the block opened the link, found the file in the frame, loaded it, and closed its tab" \
    eval 'grep -q "^tab create --url https://share.example/a/pic33 --json" "$ORCA_STATE/browser-calls" && grep -q "^goto --page page-picture --url https://share.example/files/pic33.html --json" "$ORCA_STATE/browser-calls" && grep -q "^tab close --page page-picture --json" "$ORCA_STATE/browser-calls"'
printf '200 1200\n' >"$ORCA_STATE/picture-file"
issue 34 "Строка 34" "$(printf '## Готово, когда\n\n- Строка 34 изменена\n\n%s\n' "${PIC_SECTION//pic33/pic34}")"
starter orca:term_start 34
: >"$ORCA_STATE/setup-ran"
agent_take "$W" "${AGENT#orca:}" 34 orca:term_start
check "… a picture whose file opens: the setup runs after it ($TOOK)" eval '[ "$TOOK" = true ] && setup_ran "$W"'
: >"$ORCA_STATE/picture-src"
issue 35 "Строка 35" "$(printf '## Готово, когда\n\n- Строка 35 изменена\n\n%s\n' "${PIC_SECTION//pic33/pic34}")"
starter orca:term_start 35
: >"$ORCA_STATE/setup-ran"
agent_take "$W" "${AGENT#orca:}" 35 orca:term_start
check "… a link whose page holds no picture any more: blocked before the setup too ($TOOK)" \
    eval '[ "$TOOK" = "picture (4)" ] && [ ! -s "$ORCA_STATE/setup-ran" ] && last_comment 35 | grep -qF "holds no picture"'

echo "# a point of the self-check not met in a task of an MVP under the autopilot: the owner's question, no Fable (#54, review 1)"
# The MVP issue #10 (agent:mvp, agent:autopilot, no label agent) and its task #11 as enqueue-plan writes it, claimed by
# the starting session already (in progress: the limits of the MVP are not this check's).
jq '. + [{number: 10, title: "MVP: магазин", state: "OPEN", createdAt: "2026-11-29T07:00:00Z", author: {login: "owner"},
        labels: [{name: "agent:mvp"}, {name: "agent:autopilot"}], comments: [],
        body: "Задача «MVP».\n\n## Только владелец\n\nНичего.\n\n## Пределы автопилота\n\n<!-- agent-queue:limits -->\n- `in_progress`: 3 — задач MVP в работе одновременно\n- `per_day`: 10 — задач MVP, взятых в работу за сутки\n- `total`: 10 — всего задач MVP\n<!-- /agent-queue:limits -->\n"},
    {number: 11, title: "Форма имени", state: "OPEN", createdAt: "2026-11-29T07:10:00Z", author: {login: "owner"},
        labels: [{name: "agent"}, {name: "agent:in-progress"}],
        body: "<!-- agent-queue:mvp-task mvp=10 key=name stage=1 -->\nMVP: #10\n\n## Что сделать\n\nФорма имени.\n\n## Критерии приёмки\n\n- Тест: форма сохраняет имя\n- Тест: пустое имя — ошибка под полем\n\n## Пакеты\n\nНовых пакетов задача не ставит.\n",
        comments: [{author: {login: "owner"}, body: "🤖 Взял в работу (orca:term_start). Ветка: `agent/issue-11`.", createdAt: "2026-11-29T08:00:00Z"}]}]' \
    "$GH_STATE/issues.json" >"$GH_STATE/i.tmp" && mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
: >"$ORCA_STATE/calls"
starter orca:term_start 11 claimed
check "the starting session starts the agent of #11 (${REASON:-ok})" eval '[ "$STARTED" = 11 ] && [ -z "$REASON" ]'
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
check "references/autopilot.md: a point of the self-check not met is blocked for the owner, Fable never decides it" \
    grep -qF '| a task without points (step 2), a point of the self-check not met or not checkable (step 5) | block: the points of a task are the owner'"'"'s — Fable never decides them |' "$AUTOPILOT_REF"
BLOCK_REASON="$(grep -oF '«Автопилот: пункт самопроверки не выполнен — решает владелец»' "$AUTOPILOT_REF" | sed 's/^«//; s/»$//')"
check "references/autopilot.md names the reason of the block" [ -n "$BLOCK_REASON" ]
printf '🤖 Пункт самопроверки не выполнен на %s: «Тест: пустое имя — ошибка под полем» — ошибки под полем нет: форма её не показывает. Как показывать ошибку пустого имени? %s.\n\nОтветьте в комментарии и снимите метку `agent:blocked` — задача вернётся в очередь.\n' \
    "$SHA11" "$BLOCK_REASON" | q block 11 - >/dev/null 2>&1
own_rm "$W11" "$SA" "$KEY"
same "agent,agent:blocked" "$(labels_of 11)" "… the task blocked for the owner: agent:blocked, not in progress"
check "… with the question to the owner and the reason of the autopilot" \
    eval 'last_comment 11 | grep -qF "Как показывать ошибку пустого имени?" && last_comment 11 | grep -qF "Автопилот: пункт самопроверки не выполнен — решает владелец"'
check "… no decision of Fable in the task or in the MVP's log" \
    eval '! { jq -r ".[] | select(.number == 10 or .number == 11) | .comments[].body" "$GH_STATE/issues.json" | grep -qE "^🤖 Решение по"; }'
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

echo "# a new attempt under the autopilot runs the setup again for the new base; a second conflict blocks (#54; finding 5)"
# origin/master gets config.example v1 — the setup copies it to config.local (ignored), as a test configuration.
(cd "$M" && git pull -q --ff-only origin master && printf 'db=v1\n' >config.example && git add config.example && git commit -qm "config v1" && git push -q origin master)
jq '. + [{number: 19, title: "Строка 2 снова", state: "OPEN", createdAt: "2026-11-29T07:20:00Z", author: {login: "owner"},
        labels: [{name: "agent"}, {name: "agent:in-progress"}],
        comments: [{author: {login: "owner"}, body: "🤖 Взял в работу (orca:term_start). Ветка: `agent/issue-19`.", createdAt: "2026-11-29T08:00:00Z"}],
        body: "<!-- agent-queue:mvp-task mvp=10 key=line stage=1 -->\nMVP: #10\n\n## Что сделать\n\nСтрока 2.\n\n## Критерии приёмки\n\n- Строка 2 говорит «line 2 v2»\n\n## Пакеты\n\nНовых пакетов задача не ставит.\n"}]' \
    "$GH_STATE/issues.json" >"$GH_STATE/i.tmp" && mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
starter orca:term_start 19 claimed
W19="$W" H19="$(started "$W" | jq -r .handle)"
agent_take "$W19" "$H19" 19 orca:term_start
check "the agent of #19 prepared its worktree for the base of v1 ($TOOK)" eval '[ "$TOOK" = true ] && [ "$(cat "$W19/config.local")" = "db=v1" ]'
S19="$SA"
work "$W19" app.txt 'line 1\nline 2 v2\n' "feat: строка 2" 19
OLD19="$(git -C "$W19" rev-parse HEAD)"
# Meanwhile the base moves: the same line otherwise (a conflict) and a new test configuration.
(cd "$M" && printf 'line 1\nline 2 from base\n' >app.txt && printf 'db=v2\n' >config.example && git commit -qam "base: строка 2, config v2" && git push -q origin master)
CODE=0
(cd "$W19" && git fetch -q origin && git rebase -q origin/master) >/dev/null 2>&1 || CODE=$?
check "step 6.3: the rebase conflicts ($CODE)" [ "$CODE" != 0 ]
git -C "$W19" rebase --abort
AP19="$(q autopilot task 19)"
check "an unresolved conflict under the autopilot with attempts 0: a new attempt ($(jq -c '{autopilot, attempts, returns}' <<<"$AP19"))" \
    eval '[ "$(fields "$AP19" autopilot attempts returns)" = "true 0 0" ]'
# references/autopilot.md, «Rebase conflict», items 1–3, as written.
git -C "$M" fetch -q origin agent/issue-19 && git -C "$M" bundle create -q "$S19/attempt-1.bundle" refs/remotes/origin/agent/issue-19
gh issue comment 19 --repo acme/shop --body "🤖 Новая попытка (orca:$H19): конфликт ребейза в app.txt не разрешён — задача делается заново от свежего origin/master. Прежняя ветка: $OLD19, сохранена в $S19/attempt-1.bundle." >/dev/null
bash -c "$(fill "$NEW_ATTEMPT_RESET" "<W>=$W19" "<base>=master")" >/dev/null 2>&1
check "item 3: the worktree as fresh as a new one — at origin/master, what the setup made gone (-x)" \
    eval '[ "$(git -C "$W19" rev-parse HEAD)" = "$(git -C "$M" rev-parse origin/master)" ] && [ ! -e "$W19/config.local" ] && [ ! -e "$W19/prepared" ]'
CODE=0
SETUP19="$(run_q "$NEW_ATTEMPT_SETUP" "<W>=$W19" "<S>=$S19" "<k>=1" 2>/dev/null)" || CODE=$?
check "… then the setup again, as written: exit 0, and the new base's configuration in the worktree, not the old one ($CODE: $SETUP19)" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$W19/config.local")" = "db=v2" ] && [ "$(grep -cx agent-issue-19 "$ORCA_STATE/setup-ran")" = 2 ]'
AP19="$(q autopilot task 19)"
check "a second unresolved conflict after the new attempt: attempts 1 — the reference blocks it (no third attempt)" \
    eval '[ "$(fields "$AP19" attempts)" = 1 ] && grep -qF -- "- \`attempts\` ≥ 1 → block: the conflict came back after the new attempt." "$AUTOPILOT_REF"'

echo "# a project moved to the Orca plugin (#81): the kit takes none of its tasks — the config of origin/master decides, after a fetch"
issue 60 "Строка 60" "$(printf '## Готово, когда\n\n- Строка 60 изменена\n')" 2026-11-29T07:00:00Z
issue 61 "Строка 61" "$(printf '## Готово, когда\n\n- Строка 61 изменена\n')" 2026-11-29T07:00:01Z
# Every other task of this check out of the way: only #60 and #61 are queued.
jq 'map(if .number != 60 and .number != 61 and .state == "OPEN" then .labels = [{name: "agent:blocked"}] else . end)' "$GH_STATE/issues.json" >"$GH_STATE/i.tmp"
mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
# move_on_origin: another computer pushes the move — plugin.queue «plugin» in the config of origin/master; this main
# checkout's own config stays the kit's (its main checkout is not pulled).
move_on_origin() {
    rm -rf "$T/mover"
    git clone -q "$T/origin.git" "$T/mover"
    (cd "$T/mover" && jq '.plugin = {queue: "plugin"}' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json \
        && git commit -qam "agent-queue: проект переведён на плагин Orca" && git push -q origin master)
}
CODE=0
q has-work >/dev/null 2>&1 || CODE=$?
same 0 "$CODE" "before the move: has-work finds #60"
move_on_origin
check "the main checkout still has the kit's config: the move is only on origin" \
    eval '[ "$(jq -r ".plugin.queue // \"none\"" "$M/.agent-queue/config.json")" = none ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
CALLS_BEFORE="$(wc -l <"$GH_STATE/calls.log")"
CODE=0
ERR60="$(q has-work 2>&1 >/dev/null)" || CODE=$?
check "has-work: no work (exit 1) and says why ($CODE: ${ERR60:0:120})" \
    eval '[ "$CODE" = 1 ] && contains "$ERR60" "moved to the Orca plugin Agent Queue"'
CODE=0
OUT60="$(q claim orca:term_kit 2>"$T/claim60.err")" || CODE=$?
check "claim: nothing taken, exit 3 as an empty queue ($CODE: $(tail -n 1 "$T/claim60.err" | cut -c1-120))" \
    eval '[ "$CODE" = 3 ] && [ -z "$OUT60" ] && grep -q "moved to the Orca plugin" "$T/claim60.err"'
CODE=0
q claim orca:term_kit 61 >/dev/null 2>"$T/claim61.err" || CODE=$?
same 3 "$CODE" "claim of a named task («сразу»): nothing taken either, exit 3"
check "… #60 and #61 untouched: only agent, no comment" \
    eval '[ "$(labels_of 60)" = agent ] && [ "$(labels_of 61)" = agent ] && [ "$(comment_count 60)" = 0 ] && [ "$(comment_count 61)" = 0 ]'
check "… and GitHub not even written: no issue edit, no comment" \
    eval '! { tail -n +"$((CALLS_BEFORE + 1))" "$GH_STATE/calls.log" | grep -qE "^issue (edit|comment)"; }'
# Back to the kit (the move reverted on origin), then a move pushed while a claim reads the queue — after its first
# read, before its label: the claim reads the config again right before the label, and takes nothing.
(cd "$T/mover" && git revert --no-edit HEAD >/dev/null && git push -q origin master)
mkdir -p "$T/gitwrap"
cat >"$T/gitwrap/git" <<'SH'
#!/usr/bin/env bash
# git, but the first `ls-remote` of the claim of #60 first pushes the move from the other computer.
if [ -e "$MOVE_ON_LS_REMOTE" ] && [ "${1:-}" = ls-remote ]; then
    rm -f "$MOVE_ON_LS_REMOTE"
    (cd "$MOVER" && jq '.plugin = {queue: "plugin"}' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json \
        && "$REAL_GIT" commit -qam "agent-queue: проект переведён на плагин Orca" && "$REAL_GIT" push -q origin master) >&2
fi
exec "$REAL_GIT" "$@"
SH
chmod +x "$T/gitwrap/git"
touch "$T/move-on-ls-remote"
CODE=0
# shellcheck disable=SC2034 # read by the checks below (eval)
OUT60="$(cd "$M" && REAL_GIT="$(command -v git)" MOVER="$T/mover" MOVE_ON_LS_REMOTE="$T/move-on-ls-remote" PATH="$T/gitwrap:$PATH" \
    "$Q" claim orca:term_kit 2>"$T/claim60.err")" || CODE=$?
check "a move pushed between the claim's read of the queue and its label: nothing taken, exit 3 ($CODE)" \
    eval '[ "$CODE" = 3 ] && [ -z "$OUT60" ] && [ ! -e "$T/move-on-ls-remote" ] && grep -q "moved to the Orca plugin" "$T/claim60.err"'
check "… #60 untouched: no agent:in-progress, no comment" eval '[ "$(labels_of 60)" = agent ] && [ "$(comment_count 60)" = 0 ]'
# A failed fetch is an error, never «not moved»: no task is taken on a guess.
git -C "$M" remote set-url origin "$T/nowhere.git"
CODE=0
q claim orca:term_kit >/dev/null 2>"$T/claim60.err" || CODE=$?
check "origin unreachable: claim exits 1 and names the fetch, nothing taken ($CODE)" \
    eval '[ "$CODE" = 1 ] && grep -q "git fetch origin master failed" "$T/claim60.err" && [ "$(labels_of 60)" = agent ]'
CODE=0
q has-work >/dev/null 2>&1 || CODE=$?
same 2 "$CODE" "… and has-work exits 2: the queue could not be read"
git -C "$M" remote set-url origin "$T/origin.git"

finish
