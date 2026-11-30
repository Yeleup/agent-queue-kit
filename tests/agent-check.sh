#!/usr/bin/env bash
# Check of one agent per task (rule v10, #54; the owner's fallback «б» of 30.11.2026), end to end with a fake gh and a
# fake Orca CLI: the commands of the skill agent-queue and of its Orca adapter, run as written. The starting session —
# the run of the automation in the main checkout — checks that the kit reads the setup of a task's worktree
# (`agent-queue worktree-setup --check`), claims the task, checks that no agent of it works and that the task is still
# its own, and starts its one task agent: Orca makes the task's worktree with the agent, without a setup of its own
# (`orca worktree create … --setup skip --agent claude --surface terminal --prompt …`), and starts the agent at once.
# The task agent, in that worktree, takes the task over (`agent-queue confirm`, under the lock of claim: its
# confirmation names its worktree's Orca instance), runs the setup of its worktree itself (`agent-queue worktree-setup`,
# synchronously, with its exit code), reads the points (self-check), commits and pushes, runs the full tests, checks
# every point, merges by the full run and the self-check, updates the main checkout and hands the end to the kit
# (`agent-queue finish`: Orca removes its worktree, then worktree_cleanup, then the final comment). Orca is never asked
# for a worker or another agent, codex never runs and no review file is written.
#
# The fake Orca models what probes of the real Orca 1.4.282 showed (throwaway worktrees aq-probe-54-* of the kit's
# repository, removed after): the answer of `create --agent` comes in seconds; with --setup skip Orca runs no setup and
# starts the agent at once; a lost answer is agent_session_operation_unknown with error.data.operationId, and the same
# command with --retry-launch gives that launch's answer — the same terminal and worktree instance, no new worktree or
# agent (probe 6b, and Orca's CLI code); worktree ps rows carry worktreeInstanceId; `repo show` gives the repository's
# hook settings; `worktree rm --run-hooks` runs the archive hook and may refuse.
#
# Scenarios: one task from the claim to the merge by one agent, its worktree removed before the clean-up and the final
# comment; a task without points stopped before any work; a setup that fails (loud or silent) stops the task agent
# before any work, with its code; an orca.yaml the kit cannot read — the starting session claims nothing; an orca.yaml
# Orca cannot parse beside a setup of the repository's own setting — the agent runs that setup, synchronously (review
# round 1); a lost launch answer retried by its operation id, one agent; two starting sessions give one agent (the
# second finds nothing, a stale one finds the agent working); a silent agent taken over after 3 hours — its worktree's
# work salvaged and carried by the new agent, its worktree removed because its instance is named; a worktree of an
# earlier kit version with an unpushed commit and changed files, its instance named nowhere — the takeover salvages
# and carries its work and keeps the worktree, never blocking before salvage (review round 1); an agent that cannot
# take the task over; the hand-over held between its read and its comment while the owner releases the task and
# another session claims it — the claim waits for the lock and comes after (review round 1); an archive hook that
# refuses the removal — the owner sees it in the final comment, no clean-up (review round 1); a point of the self-check
# not met under the autopilot blocks for the owner.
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
    # worktree_cleanup: what is left of the task worktrees when it runs, and a line report_if names.
    jq -n --arg cache "$T/cache" --arg ws "$T/ws" '{version: 1, project: "shop", repo: "acme/shop", base_branch: "master",
        cache_dir: $cache, tests: {full: "TEST_RESULT_DIR=\($cache)/test-results bash run-tests.sh", recorder: "rec.sh"},
        data_rule: "Invented data only.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"},
        worktree_cleanup: {run: "ls -1 \($ws) >>\($cache)/cleanup-saw; echo ---- >>\($cache)/cleanup-saw; echo \"stale network: shop_old\"",
            report_if: "^stale network", hint: "Сети удаляются командой make prune."}}' >.agent-queue/config.json
    printf '# Правила задач\n\nТесты — только run-tests.sh.\n' >.agent-queue/task-rules.md
    # The setup of a worktree: a line of output, a second, the mark «prepared» in the worktree, and — when the test
    # asks — the failure of make (exit 2) or a silent exit 3. The task agent runs it (agent-queue worktree-setup).
    printf '%s\n' 'scripts:' '  setup: |' '    echo "setup of ${PWD##*/}"' '    sleep 1' \
        '    [ ! -e "$ORCA_STATE/setup-fails" ] || { echo "make: *** [bootstrap] Error 2"; exit 2; }' \
        '    [ ! -e "$ORCA_STATE/setup-silent" ] || exit 3' '    echo "$ORCA_WORKTREE_PATH" >prepared' '  archive: |' '    true' >orca.yaml
    printf 'prepared\n' >.gitignore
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
# worktree create --name <n> … --setup skip --agent claude --surface terminal --prompt <p> [--retry-launch <op>] --json:
# a real worktree of the main checkout at $FAKE_WS/<n> (or <n>-2, … when the name is taken), its instance inst-<k>; the
# answer at once, in the shape of Orca 1.4.282 (ids invented). With --setup skip Orca runs no setup and starts the
# agent at once — $ORCA_STATE/started_<n>: its handle and prompt; any other --setup would have Orca run its own setup
# beside the agent ($ORCA_STATE/orca-setup_<n>: never expected). The answer is kept under its operation id:
# --retry-launch <op> prints it again and makes nothing. $ORCA_STATE/lose-answer: Orca launches, but the caller gets
# agent_session_operation_unknown with the operation id (once). worktree ps: a row per worktree of the main checkout
# with worktreeInstanceId (inst-old-<name> for one Orca did not make here) and the agent once started (state from
# state_<n>: working, done). reference find: the worktrees made with that --reference. terminal list: no agent
# terminal in the main checkout. repo show: $ORCA_STATE/repo.json, by default the repository's setting without a setup
# of its own. worktree rm --worktree path:<p>: removes it; $ORCA_STATE/archive-fails: its archive hook fails and the
# worktree stays. Anything else — an agent launch, a worker — is an error of this fake and stays in the log.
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
        if [ -e "$S/archive-fails" ]; then
            echo '{"id":"1","ok":false,"error":{"code":"archive_hook_failed","message":"Archive hook exited with code 2\nmake: *** [archive] Error 2"}}'
            exit 1
        fi
        git -C "$FAKE_MAIN" worktree remove --force "$path" || { echo '{"ok":false,"error":{"code":"remove_failed"}}'; exit 1; }
        n="${path##*/}"
        rm -f "$S/started_$n" "$S/state_$n"
        echo '{"ok":true,"result":{"removed":true}}' ;;
    "worktree ps")
        git -C "$FAKE_MAIN" worktree list --porcelain | sed -n 's/^worktree //p' | while IFS= read -r p; do
            n="${p##*/}" st=""
            [ ! -f "$S/started_$n" ] || st="$(cat "$S/state_$n" 2>/dev/null || true)"
            jq -nc --arg p "$p" --arg i "$(cat "$S/inst_$n" 2>/dev/null || echo "inst-old-$n")" --arg st "$st" '{path: $p, worktreeInstanceId: $i,
                agents: (if $st == "" then [] else [{agentType: "claude", state: $st, agentWait: null, paneKey: "tab:leaf", displayName: "Claude"}] end)}'
        done | jq -sc '{ok: true, result: {hostScope: {hostIds: ["local"], omittedHostIds: []}, truncated: false, worktrees: .}}' ;;
    "reference find")
        for f in "$S"/ref_*; do
            [ -f "$f" ] && [ "$(cat "$f")" = "$3" ] || continue
            p="$(cat "$S/wt_${f##*/ref_}")"
            [ ! -d "$p" ] || jq -nc --arg p "$p" '{workspace: {id: ("repo-1::" + $p), archived: false}}'
        done | jq -sc '{ok: true, result: {truncated: false, matches: .}}' ;;
    "terminal list") echo '{"ok":true,"result":{"terminals":[],"hostScope":{"hostIds":["local"],"omittedHostIds":[]},"truncated":false}}' ;;
    "repo show")
        if [ -f "$S/repo.json" ]; then cat "$S/repo.json"
        else echo '{"ok":true,"result":{"repo":{"id":"repo-1","hookSettings":{"mode":"auto","setupAgentStartupPolicy":"start-immediately","scripts":{"setup":"","archive":""}}}}}'; fi ;;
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

# skill_code <start>: the inline code of SKILL.md that starts with the text, up to its closing backtick.
skill_code() { grep -oP -- "\Q$1\E[^\`]*" "$SKILL" | head -n 1; }
# skill_quote <start>: the comment text of SKILL.md in «…» that starts with the text (nested «» kept), without its marks.
skill_quote() { grep -oP -- "«\Q$1\E(?:[^«»]|«[^«»]*»)*»" "$SKILL" | head -n 1 | sed 's/^«//; s/»$//'; }

START_BLOCK="$(block_of 'Q="$HOME/.local/bin/agent-queue"' "$SKILL")"
LAUNCH_BLOCK="$(fill "$(block_of 'orca worktree create --name agent-issue-<N>' "$ADAPTER")" "<repo>=acme/shop" "<base>=master")"
ISSUE_BLOCK="$(fill "$(block_of 'orca reference find' "$ADAPTER")" "<repo>=acme/shop")"
LIVE_BLOCK="$(fill "$(block_of 'orca terminal list --json' "$ADAPTER")" "<repo>=acme/shop")"
YOURS_BLOCK="$(block_of 'echo "INSTANCE=$i"' "$ADAPTER")"
S_BLOCK="$(block_of 'issue-<N>/<start or agent>-' "$ADAPTER")"
OWN_RM="$(grep -F 'setsid -f bash -c' "$ADAPTER" | grep -F 'orca worktree rm')"
FINISH_LINE="$(grep -F 'setsid -f bash -c' "$ADAPTER" | grep -F ' finish ')"
RM_LINE="$(grep -F 'x="$(orca worktree rm --worktree path:<W> --run-hooks --json)"' "$ADAPTER")"
SETUP_CHECK="$(skill_code '(cd -- "<M>" && "$Q" worktree-setup --check)')"
SETUP_RUN="$(skill_code '(cd -- "<M>" && "$Q" worktree-setup "<W>" "<S>/setup.log")')"
CONFIRM_CMD="$(skill_code '(cd -- "<M>" && "$Q" confirm "<owner>" <N> "<starter>" "<name>" "<instance>")')"
LAUNCH_COMMENT="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Запустил агента задачи')"
CONFIRM_STARTER="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Перехват подтверждён (<owner>): предыдущий')"
CANCEL="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Повторный захват ошибочный')"
NOT_MINE="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Задачу ведёт <its owner> — по задаче ничего не делаю (<owner>); моя worktree')"
NO_RIGHT="$(skill_cmd 'gh issue comment <N> --repo <repo> --body "🤖 Задачу ведёт <its owner> — по задаче ничего не делаю (<owner>)')"
SETUP_FAILED="$(skill_quote '🤖 Подготовка worktree `<name>` не прошла')"
# How many comments of the thread name an Orca instance (SKILL step 1b, item 4.3: only such a worktree may go).
# shellcheck disable=SC2034 # read by the checks below (eval)
NAMED="gh issue view <N> --repo <repo> --json comments --jq '[.comments[].body | select(contains(\"<instance>\"))] | length'"
for what in START_BLOCK LAUNCH_BLOCK ISSUE_BLOCK LIVE_BLOCK YOURS_BLOCK S_BLOCK OWN_RM FINISH_LINE RM_LINE SETUP_CHECK SETUP_RUN CONFIRM_CMD \
    LAUNCH_COMMENT CONFIRM_STARTER CANCEL NOT_MINE NO_RIGHT SETUP_FAILED; do
    check "the skill and the adapter hold what this check runs: $what" [ -n "${!what}" ]
done

# starter <id> [<issue>] [claimed]: the starting session (SKILL step 1, the commands as written) in the main checkout —
# with «claimed», of an issue it claimed already (from item 3 on). It sets STARTED (the issue), AGENT, W and INSTANCE
# on a launch; REASON otherwise («setup (…)», «empty», «cancelled», «no right», «launch: …»).
starter() {
    local me="$1" want="${2:-}" out code claim n owner r="" s block
    STARTED="" AGENT="" W="" INSTANCE="" REASON=""
    code=0
    out="$(cd "$M" && bash -c "$(fill "$SETUP_CHECK" "<M>=$M" '"$Q"=~/.local/bin/agent-queue')" 2>&1)" || code=$?
    [ "$code" = 0 ] || { REASON="setup ($code): $out"; return 0; }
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
    out="$(cd "$M" && bash -c "$(fill "$ISSUE_BLOCK" "<N>=$n")" 2>&1)" || code=$?
    if [ "$code" = 3 ]; then
        (cd "$M" && bash -c "$(fill "$CANCEL" "<N>=$n" "<repo>=acme/shop" "<owner>=$me" "<it>=$(jq -r .previous <<<"$owner")")") >/dev/null
        REASON="cancelled"
        return 0
    fi
    [ "$code" = 0 ] || { REASON="issue's worktrees ($code): $out"; return 0; }
    [ "$(jq -r .pending <<<"$owner")" != true ] || (cd "$M" && bash -c "$(fill "$CONFIRM_STARTER" "<N>=$n" "<repo>=acme/shop" "<owner>=$me")") >/dev/null
    # The right to start, right before the start (item 4).
    owner="$(q owner "$n")"
    if [ "$(jq -r '"\(.owner) \(.pending) \(.blocked) \(.in_progress)"' <<<"$owner")" != "$me false false true" ]; then
        (cd "$M" && bash -c "$(fill "$NO_RIGHT" "<N>=$n" "<repo>=acme/shop" "<its owner>=$(jq -r .owner <<<"$owner")" "<owner>=$me")") >/dev/null
        REASON="no right"
        return 0
    fi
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
    STARTED="$n" AGENT="$(sed -n 's/^AGENT=//p' <<<"$out")" W="$(sed -n 's/^W=//p' <<<"$out")" INSTANCE="$(sed -n 's/^INSTANCE=//p' <<<"$out")"
    (cd "$M" && bash -c "$(fill "$LAUNCH_COMMENT" "<N>=$n" "<repo>=acme/shop" "<owner>=$me" "<handle>=${AGENT#orca:}" "<name>=${W##*/}" "<instance>=$INSTANCE" "<base>=master")") >/dev/null
}
# started <worktree>: the agent Orca started in it, as JSON {handle, prompt, path}.
started() { cat "$ORCA_STATE/started_${1##*/}"; }
# agent_take <worktree> <handle> <issue> <starter>: the task agent's step 1b as written, items 1 to 3; sets SA (its
# directory S), INST and TOOK: true, «setup …» (its setup failed or could not be read: blocked, its empty worktree
# removed), or the comment it left when the task was not its own.
agent_take() {
    local w="$1" h="$2" n="$3" starter="$4" out code
    out="$(cd "$w" && ORCA_TERMINAL_HANDLE="$h" bash -c "$START_BLOCK" 2>&1)"
    [ "$(head -n 1 <<<"$out")" = "$M" ] || { TOOK="start: $out"; return 0; }
    out="$(cd "$w" && ORCA_TERMINAL_HANDLE="$h" bash -c "$(fill "$YOURS_BLOCK" "<N>=$n")" 2>&1)"
    INST="$(sed -n 's/^INSTANCE=//p' <<<"$out")"
    [ "$(sed -n 's/^W=//p' <<<"$out")" = "$w" ] && [ -n "$INST" ] || { TOOK="your worktree: $out"; return 0; }
    SA="$(cd "$M" && bash -c "$(fill "$S_BLOCK" "<N>=$n" "<start or agent>-<UTC time of your claim or start, e.g. 20261021T141900Z>=agent-$h")")"
    code=0
    out="$(bash -c "$(fill "$CONFIRM_CMD" "<M>=$M" '"$Q"=~/.local/bin/agent-queue' "<owner>=orca:$h" "<N>=$n" "<starter>=$starter" "<name>=${w##*/}" "<instance>=$INST")" 2>"$T/confirm.err")" || code=$?
    if [ "$code" = 4 ]; then
        (cd "$M" && bash -c "$(fill "$NOT_MINE" "<N>=$n" "<repo>=acme/shop" "<its owner>=$(jq -r .owner <<<"$out")" "<owner>=orca:$h" "<name>=${w##*/}" "<instance>=$INST")") >/dev/null
        own_rm "$w" "$SA"
        TOOK="$(last_comment "$n")"
        return 0
    fi
    [ "$code" = 0 ] || { TOOK="confirm ($code): $(cat "$T/confirm.err")"; return 0; }
    code=0
    SETUP_OUT="$(bash -c "$(fill "$SETUP_RUN" "<M>=$M" '"$Q"=~/.local/bin/agent-queue' "<W>=$w" "<S>=$SA")" 2>"$T/setup.err")" || code=$?
    case "$code" in
        0) TOOK=true ;;
        3 | 4)
            fill "$SETUP_FAILED" "<name>=${w##*/}" "<exit>=$(jq -r '.exit // "—"' <<<"${SETUP_OUT:-null}" 2>/dev/null)" \
                "<source>=$(jq -r '.source // "—"' <<<"${SETUP_OUT:-null}" 2>/dev/null)" "<S>=$SA" | q block "$n" - >/dev/null 2>&1
            own_rm "$w" "$SA"
            TOOK="setup ($code)"
            ;;
        *) TOOK="setup error ($code): $(cat "$T/setup.err")" ;;
    esac
}
# own_rm <worktree> <S>: the task agent's last action when it leaves without a merge, as written — its own worktree
# handed to Orca; waits for Orca.
own_rm() {
    (cd "$1" && bash -c "$(fill "$OWN_RM" "<M>=$M" "<W>=$1" "<S>=$2")") >/dev/null
    wait_file "$2/worktree-rm.json" && for _ in $(seq 100); do grep -q '^exit=' "$2/worktree-rm.json" && break; sleep 0.1; done
}
# finish_task <worktree> <S> <owner> <issue>: the task agent's last action after a merge, as written — the kit's
# finish in a process of its own; waits for it.
finish_task() {
    (cd "$1" && bash -c "$(fill "$FINISH_LINE" "<M>=$M" "<W>=$1" "<S>=$2" "<owner>=$3" "<N>=$4")") >/dev/null
    wait_file "$2/finish.json" && for _ in $(seq 200); do grep -q '^exit=' "$2/finish.json" && break; sleep 0.1; done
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

echo "# one task from the claim to the merge by one agent: the starting session starts it, it does the rest (#54)"
issue 1 "Строка 2" "$(printf '## Запрос пользователя\n\n> Поменять строку 2.\n\n## Готово, когда\n\n- Строка 2 говорит «line two»\n- Полные тесты зелёные\n')"
starter orca:term_start
check "the starting session: the setup read, #1 claimed, its task agent started in agent-issue-1 (${REASON:-ok})" \
    eval '[ "$STARTED" = 1 ] && [ "$AGENT" = orca:term_task_1 ] && [ "$W" = "$FAKE_WS/agent-issue-1" ] && [ "$INSTANCE" = inst-0001 ]'
check "… Orca asked once, for the worktree with Claude in a terminal, the prompt of #1 and no setup of its own — no worker, no agent of its own, no retry" \
    eval '[ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 1 ] && grep -q "^worktree create --name agent-issue-1 --base-branch origin/master --setup skip --reference https://github.com/acme/shop/issues/1 --no-parent --agent claude --surface terminal --prompt " "$ORCA_STATE/calls" && not grep -qE "orchestration|agent launch|--retry-launch" "$ORCA_STATE/calls" && [ ! -e "$ORCA_STATE/orca-setup_agent-issue-1" ]'
check "… its comment names the agent, the worktree and its Orca instance, and it ends: the last comment" \
    eval 'last_comment 1 | grep -qF "🤖 Запустил агента задачи orca:term_task_1 (orca:term_start): worktree \`agent-issue-1\` (Orca inst-0001) от origin/master. Подготовку worktree он запускает сам, задачу дальше ведёт он."'
# shellcheck disable=SC2034 # read by the checks below (eval)
LAUNCH_1="$(started "$W")"
check "Orca started the agent at once, with the prompt naming #1 and the starting session; no setup ran yet" \
    eval '[ "$(jq -r .prompt <<<"$LAUNCH_1")" = "Ты агент задачи #1 очереди этого проекта, тебя запустил orca:term_start. Выполни навык agent-queue как агент задачи #1: сделай её сам, один, от начала до слияния." ] && [ ! -e "$W/prepared" ]'
H1="term_task_1"
: >"$ORCA_STATE/calls"
agent_take "$W" "$H1" 1 orca:term_start
check "the task agent takes the task over from the starting session (confirm): its confirmation names its worktree's instance ($TOOK)" \
    eval '[ "$TOOK" = true ] && [ "$(q owner 1 | jq -r "\"\(.owner) \(.pending)\"")" = "orca:$H1 false" ] && comments_of 1 | grep -qxF "🤖 Перехват подтверждён (orca:$H1): агент задачи, запустил orca:term_start; worktree \`agent-issue-1\` (Orca $INST)."'
check "… then it ran the setup of its worktree itself, synchronously, before any work: orca.yaml's setup, exit 0, in the worktree ($SETUP_OUT)" \
    eval '[ "$(fields "$SETUP_OUT" source exit)" = "orca.yaml 0" ] && [ "$(cat "$W/prepared")" = "$W" ] && grep -qx "setup of agent-issue-1" "$SA/setup.log"'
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
printf '🤖 Влито: PR #100, самопроверка 2 из 2.\n' >"$SA/final.md"
q release 1 2>/dev/null
finish_task "$W" "$SA" "orca:$H1" 1
check "step 8, last: the kit's finish — Orca removed the agent's worktree with its archive hook, exit 0 ($(tail -n 1 "$SA/finish.json"))" \
    eval '[ ! -d "$W" ] && grep -qx "exit=0" "$SA/finish.json" && grep -q "^worktree rm --worktree path:$W --run-hooks --json" "$ORCA_STATE/calls" && [ "$(fields "$(head -n 1 "$SA/finish.json")" removed cleanup.ran)" = "true true" ]'
check "… worktree_cleanup ran after the removal: it no longer saw agent-issue-1 (README: «after the worktree is removed»)" \
    eval '[ -s "$T/cache/cleanup-saw" ] && not grep -qx agent-issue-1 "$T/cache/cleanup-saw"'
check "… then the final comment: the agent's text, the worktree removed, the clean-up's report_if line with its hint" \
    eval 'last_comment 1 | grep -qF "🤖 Влито: PR #100" && last_comment 1 | grep -qxF "worktree \`agent-issue-1\` удалена." && last_comment 1 | grep -qxF "stale network: shop_old" && last_comment 1 | grep -qxF "Сети удаляются командой make prune."'
check "from the claim to the merge Orca was asked for no worker and no other agent — one worktree with its agent, its removal" \
    eval 'not grep -qE "orchestration|agent launch|--agent( |$)" "$ORCA_STATE/calls"'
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

echo "# a setup that fails — loud or silent — stops the task agent before any work, with its code (#54, fallback «б»)"
for kind in fails silent; do
    n=3; [ "$kind" = fails ] || n=4
    issue "$n" "Строка $n" "$(printf '## Готово, когда\n\n- Строка %s изменена\n' "$n")"
    touch "$ORCA_STATE/setup-$kind"
    : >"$ORCA_STATE/calls"
    starter orca:term_start
    WF="$W" HF="$(started "$W" | jq -r .handle)"
    agent_take "$WF" "$HF" "$n" orca:term_start
    rm -f "$ORCA_STATE/setup-$kind"
    want=2; [ "$kind" = fails ] || want=3
    check "setup-$kind: the agent's setup ended with exit $want — worktree-setup exit 3, the agent blocked the task ($TOOK)" \
        eval '[ "$TOOK" = "setup (3)" ] && [ "$(jq -r .exit <<<"$SETUP_OUT")" = "$want" ] && [ "$(labels_of "$n")" = "agent,agent:blocked" ]'
    check "setup-$kind: the block names the worktree and the code of its setup, nothing of the task done" \
        eval 'last_comment "$n" | grep -qF "🤖 Подготовка worktree \`${WF##*/}\` не прошла (код $want; orca.yaml): в неподготовленной worktree задачу не веду." && not git --git-dir="$T/origin.git" rev-parse -q --verify "refs/heads/agent/issue-$n"'
    check "setup-$kind: its empty worktree removed, no second agent started, Orca ran no setup" \
        eval '[ ! -d "$WF" ] && [ "$(grep -c "^worktree create" "$ORCA_STATE/calls")" = 1 ] && [ ! -e "$ORCA_STATE/orca-setup_${WF##*/}" ]'
done

echo "# an orca.yaml the kit cannot read: the starting session claims nothing (#54)"
issue 6 "Строка 6" "$(printf '## Готово, когда\n\n- Строка 6 изменена\n')"
cp "$M/orca.yaml" "$T/orca.yaml.good"
(cd "$M" && printf '%s\n' 'scripts:' '  setup: "make bootstrap"' >orca.yaml && git commit -qam "setup в кавычках" && git push -q origin master)
: >"$ORCA_STATE/calls"
starter orca:term_start
check "worktree-setup --check exit 4 with the line and the reason: nothing claimed, nothing started (${REASON:0:160})" \
    eval 'contains "$REASON" "setup (4):" && contains "$REASON" "orca.yaml, line 2: a quoted or special value of setup" && [ "$(labels_of 6)" = agent ] && not grep -q "^worktree create" "$ORCA_STATE/calls"'

echo "# an orca.yaml Orca cannot parse beside a setup of the repository's own setting: the agent runs that setup (#54, review round 1)"
(cd "$M" && printf '%s\n' 'scripts: {setup: [unclosed' >orca.yaml && git commit -qam "сломанный orca.yaml" && git push -q origin master)
jq -n '{ok: true, result: {repo: {id: "repo-1", hookSettings: {mode: "auto", setupAgentStartupPolicy: "start-immediately",
    scripts: {setup: "sleep 1; echo \"$ORCA_WORKTREE_PATH\" >local-prepared", archive: ""}}}}}' >"$ORCA_STATE/repo.json"
: >"$ORCA_STATE/calls"
starter orca:term_start 6
W6="$W" H6="$(started "$W" | jq -r .handle 2>/dev/null)"
check "the starting session reads the setting's setup (orca.yaml not needed: local-only), claims #6 and starts its agent (${REASON:-ok})" [ "$STARTED" = 6 ]
agent_take "$W6" "$H6" 6 orca:term_start
check "the agent ran the setup of the repository's setting in its worktree and waited for it: exit 0 before any work ($TOOK; $SETUP_OUT)" \
    eval '[ "$TOOK" = true ] && [ "$(fields "$SETUP_OUT" source policy exit)" = "orca local-only 0" ] && [ "$(cat "$W6/local-prepared")" = "$W6" ]'
rm -f "$ORCA_STATE/repo.json"
(cd "$M" && cp "$T/orca.yaml.good" orca.yaml && git commit -qam "orca.yaml снова" && git push -q origin master)
q block 6 - <<<"🤖 проверка закончена" >/dev/null 2>&1
own_rm "$W6" "$SA"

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
# shellcheck disable=SC2034 # read by the checks below (eval)
SALV="$(q salvage 5)"
check "salvage saves the commit the silent agent never pushed and its uncommitted work, from its worktree" \
    eval '[ "$(jq -r --arg p "$W5" ".worktrees[] | select(.path == \$p) | .ahead" <<<"$SALV")" = 1 ] && [ "$(jq -r --arg p "$W5" ".worktrees[] | select(.path == \$p) | .commits[0].sha" <<<"$SALV")" = "$LOST" ] && [ "$(jq -c --arg p "$W5" ".worktrees[] | select(.path == \$p) | .changed" <<<"$SALV")" = "[\"app.txt\"]" ] && [ "$(jq -c --arg p "$W5" ".worktrees[] | select(.path == \$p) | .untracked" <<<"$SALV")" = "[\"notes.txt\"]" ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
INST5="$(grep "^{" <<<"$OUT" | jq -r .instance)"
check "its instance is named in the thread (the launch comment and the silent agent's own confirmation): its worktree may go once the work is carried" \
    eval '[ "$(cd "$M" && bash -c "$(fill "$NAMED" "<N>=5" "<repo>=acme/shop" "<instance>=$INST5")")" -ge 1 ]'
# SKILL step 3, «Takeover»: the branch has no commit the old head lacks — reset to it, push.
(cd -- "$W52" && git fetch -q origin && git reset -q --hard "$LOST" && git push -q origin HEAD:agent/issue-5)
check "the work carried: the branch on origin holds the commit the silent agent never pushed" git --git-dir="$T/origin.git" merge-base --is-ancestor "$LOST" refs/heads/agent/issue-5
OUT="$(cd "$M" && bash -c "$(fill "$RM_LINE" "<W>=$W5" "--run-hooks --json=--run-hooks --force --json")" 2>&1)"
check "then its worktree removed by Orca ($OUT)" eval '[ ! -d "$W5" ]'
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

echo "# a launched agent that cannot take the task: it changes nothing, says so and removes its own empty worktree (#54)"
issue 7 "Строка 7" "$(printf '## Готово, когда\n\n- Строка 7 изменена\n')"
starter orca:term_start 7
check "the starting session started the agent of #7 (${REASON:-ok})" [ "$STARTED" = 7 ]
W7="$W" H7="$(started "$W" | jq -r .handle)"
gh issue edit 7 --repo acme/shop --add-label agent:blocked >/dev/null
# shellcheck disable=SC2034 # read by the checks below (eval)
LABELS7="$(labels_of 7)"
: >"$ORCA_STATE/calls"
agent_take "$W7" "$H7" 7 orca:term_start
check "the owner blocked #7 right after the launch: confirm exit 4, the agent leads nothing, says so naming its worktree, and its worktree is gone (${TOOK:0:90})" \
    eval '[ "$TOOK" != true ] && contains "$TOOK" "по задаче ничего не делаю (orca:$H7); моя worktree \`agent-issue-7\` (Orca $INST) пустая — удаляю её." && [ ! -d "$W7" ]'
check "… no label changed, no branch pushed, no setup ran, the owner still the starting session" \
    eval '[ "$(labels_of 7)" = "$LABELS7" ] && not git --git-dir="$T/origin.git" rev-parse -q --verify refs/heads/agent/issue-7 && [ "$(q owner 7 | jq -r .owner)" = orca:term_start ] && not has_comment 7 "Перехват подтверждён (orca:$H7)"'

echo "# the hand-over is confirmed under the lock of claim: no claim between its read and its comment (#54, review round 1)"
issue 13 "Строка 13" "$(printf '## Готово, когда\n\n- Строка 13 изменена\n')"
q claim orca:term_s13 13 >/dev/null 2>&1
rm -f "$GH_STATE/paused" "$GH_STATE/go"
touch "$GH_STATE/pause-view"
(c=0; q confirm orca:term_a13 13 orca:term_s13 agent-issue-13 inst-a13 >"$T/confirm13.out" 2>&1 || c=$?; echo "$c" >"$T/confirm13.code") &
wait_file "$GH_STATE/paused"
check "the confirmation read the thread (the starting session leads #13) and stopped before its comment" [ -e "$GH_STATE/paused" ]
# Meanwhile the owner releases #13 and another starting session claims it.
gh issue edit 13 --repo acme/shop --remove-label agent:in-progress >/dev/null
(c=0; q claim orca:term_b13 13 >"$T/claim13.out" 2>&1 || c=$?; echo "$c" >"$T/claim13.code") &
sleep 2
check "… the second claim waits for the lock: no comment of it yet" eval '[ ! -e "$T/claim13.code" ] && not has_comment 13 "orca:term_b13"'
touch "$GH_STATE/go"
wait_file "$T/confirm13.code" && wait_file "$T/claim13.code"
wait
check "the confirmation came first, then the claim: the comments in that order (confirm exit $(cat "$T/confirm13.code"), claim exit $(cat "$T/claim13.code"))" \
    eval '[ "$(cat "$T/confirm13.code")" = 0 ] && [ "$(cat "$T/claim13.code")" = 0 ] && [ "$(comments_of 13 | grep -nE "Перехват подтверждён \(orca:term_a13\)|Взял в работу \(orca:term_b13\)" | cut -d: -f1 | paste -sd " " | awk "{ print (\$1 < \$2) }")" = 1 ]'
check "… so the newest claim leads: the agent of the first starter sees another owner at its next ownership check, never two leaders" \
    eval '[ "$(fields "$(q owner 13)" owner pending)" = "orca:term_b13 true" ]'
issue 14 "Строка 14" "$(printf '## Готово, когда\n\n- Строка 14 изменена\n')"
q claim orca:term_s14 14 >/dev/null 2>&1
q release 14 2>/dev/null
CODE=0
OUT="$(q confirm orca:term_a14 14 orca:term_s14 agent-issue-14 inst-a14 2>/dev/null)" || CODE=$?
check "a task released after its claim (not in progress): confirm exit 4, nothing posted ($CODE: $OUT)" \
    eval '[ "$CODE" = 4 ] && [ "$(fields "$OUT" confirmed in_progress)" = "false false" ] && not has_comment 14 "Перехват подтверждён"'

echo "# an archive hook that refuses the removal: the owner sees it in the final comment, no clean-up (#54, review round 1)"
issue 15 "Строка 15" "$(printf '## Готово, когда\n\n- Строка 15 изменена\n')"
starter orca:term_start 15
W15="$W" H15="$(started "$W" | jq -r .handle)"
agent_take "$W15" "$H15" 15 orca:term_start
touch "$ORCA_STATE/archive-fails"
SAW_BEFORE="$(wc -l <"$T/cache/cleanup-saw")"
printf '🤖 Влито: PR #115.\n' >"$SA/final.md"
q release 15 2>/dev/null
finish_task "$W15" "$SA" "orca:$H15" 15
rm -f "$ORCA_STATE/archive-fails"
check "finish: Orca refused (its archive hook failed), the worktree stays, finish still exit 0 ($(head -n 1 "$SA/finish.json"))" \
    eval '[ -d "$W15" ] && grep -qx "exit=0" "$SA/finish.json" && [ "$(fields "$(head -n 1 "$SA/finish.json")" removed cleanup.ran)" = "false false" ]'
check "… the clean-up did not run: the worktree was not removed" [ "$(wc -l <"$T/cache/cleanup-saw")" = "$SAW_BEFORE" ]
check "… the owner sees the refusal in the final comment, with the way to remove it" \
    eval 'last_comment 15 | grep -qF "🤖 Влито: PR #115." && last_comment 15 | grep -qF "⚠ worktree \`agent-issue-15\` не удалена: Orca ответила «archive_hook_failed: Archive hook exited with code 2»" && last_comment 15 | grep -qF "очистка после удаления worktree не запускалась"'
(cd "$M" && bash -c "$(fill "$RM_LINE" "<W>=$W15")") >/dev/null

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
