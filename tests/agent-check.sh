#!/usr/bin/env bash
# Check of one agent per task (rule v10, #54), end to end with a fake gh and a fake Orca CLI: the commands of the skill
# agent-queue and of its Orca adapter, run as written, take a task from the claim to the merge in one session — the
# start block, claim, the ownership check, the points of the task (self-check), the task's worktree made by Orca
# (`orca worktree create`, the adapter's block), the code committed and pushed there, the full test run recorded, the
# self-check and its section of the PR body, the merge lock, merge, sync-main, after-merge-done and the removal of the
# worktree — and Orca is never asked to start an agent or a worker (no `orchestration`, no `--agent`, no `agent
# launch`), codex never runs and no review file is written: the PR merges by the full run and the self-check. A task
# without points stops before any work (self-check exit 4, blocked, no worktree made). A silent agent is taken over
# after 3 hours: the issue's worktrees found by the adapter's block (the one Orca made for the task), no agent writing
# there, and salvage saves the commit it never pushed and its uncommitted change. The setup of a worktree runs as Orca
# 1.4.282 runs it without an agent: the adapter's block waits for its end and prints its output; a failed setup blocks.
#
#   bash tests/agent-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
unset "${!AGENT_QUEUE_@}" "${!TEST_RESULT_@}" ORCA_CLI_COMMAND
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
    # The setup of a worktree: a second, a line of output, and the failure of make when the test asks for it.
    printf '%s\n' 'scripts:' '  setup: |' '    echo "setup of ${PWD##*/}"' '    sleep 1' \
        '    [ ! -e "$ORCA_STATE/setup-fails" ] || { echo "make: *** [bootstrap] Error 2"; exit 2; }' '  archive: |' '    true' >orca.yaml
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
# --- fake Orca CLI: what the adapter asks of Orca, every call logged to $ORCA_STATE/calls ---------------------------
# As Orca 1.4.282 answers without an agent (seen on throwaway worktrees of the kit's repository; host and ids invented):
# worktree create --name <n> --setup run … --json: a real worktree of the main checkout at $FAKE_WS/<n> (Orca's own
# branch), its id in the answer, no setup receipt, `warnings` []; when its orca.yaml has a setup, the script
# <git dir of the worktree>/orca/setup-runner.sh (#!/usr/bin/env bash, set -e, the setup) written before the answer, and
# after it, in the background, a terminal with paneTitle Setup opened a moment later, into which `bash <script>` is
# typed and run for real — its output and then the prompt in that terminal's stream; an ordinary shell beside it always.
# The Setup terminal is a shell that stays open: status running, no exit code; terminal wait --for exit only times out.
# worktree rm --worktree path:<p> … --json: removes it; worktree ps: a row for every worktree, no agent working;
# reference find: no link; terminal list: the terminals of the worktrees (of one with --worktree path:<p>), no agent
# terminal of the main checkout; terminal read --terminal <h>: the stream of that terminal. Anything else — starting an
# agent or a worker among it — is an error of this fake and stays in the log.
cat >"$T/bin/orca" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$ORCA_STATE/calls"
prompt() { printf 'dev@box:~/ws/%s$' "$1"; }
row() { # row <name> <shell|setup>
    jq -nc --arg n "$1" --arg k "$2" --arg p "$(cat "$ORCA_STATE/wt_$1")" '{handle: "term_\($k)_\($n)", ptyId: "repo-1::\($p)@@\($k)",
        worktreeId: "repo-1::\($p)", worktreePath: $p, tabId: "tab-\($k)-\($n)", leafId: "leaf-\($k)-\($n)", title: "dev@box: ~/ws/\($n)",
        connected: true, writable: true, orphaned: false, preview: "", executionHostId: "local"} + (if $k == "setup" then {paneTitle: "Setup"} else {} end)'
}
case "$1 ${2:-}" in
    "worktree create")
        name="" setup="" i=3
        while [ "$i" -le "$#" ]; do
            j=$((i + 1))
            case "${!i}" in --name) name="${!j}" ;; --setup) setup="${!j}" ;; esac
            i=$((i + 1))
        done
        path="$FAKE_WS/$name"
        git -C "$FAKE_MAIN" fetch -q origin master
        git -C "$FAKE_MAIN" worktree add -q -B "orca/$name" "$path" origin/master || { echo '{"ok":false,"error":{"code":"create_failed"}}'; exit 1; }
        printf '%s\n' "$path" >"$ORCA_STATE/wt_$name"
        script="$(awk '/^  setup: \|$/ { f = 1; next } f && /^  [^ ]/ { exit } f { sub(/^    /, ""); print }' "$path/orca.yaml" 2>/dev/null)"
        if [ "$setup" = run ] && [ -n "$script" ]; then
            runner="$(git -C "$path" rev-parse --absolute-git-dir)/orca/setup-runner.sh"
            mkdir -p "${runner%/*}"
            printf '#!/usr/bin/env bash\nset -e\n%s\n' "$script" >"$runner"
            out="$ORCA_STATE/stream_setup_$name"
            (
                sleep 0.5
                touch "$ORCA_STATE/pane_setup_$name"
                printf '%s bash %s\n' "$(prompt "$name")" "$runner" >>"$out"
                cd "$path" && bash "$runner" >>"$out" 2>&1
                printf '%s\n' "$(prompt "$name")" >>"$out"
            ) </dev/null >/dev/null 2>&1 &
        fi
        jq -nc --arg id "repo-1::$path" --arg name "$name" --arg p "$path" '{id: "1", ok: true, result: {worktree: {id: $id, name: $name,
            path: $p, branch: "refs/heads/orca/\($name)", baseRef: "origin/master", linkedIssue: null}, lineage: null, workspaceLineage: null, warnings: []}}' ;;
    "worktree rm")
        path=""
        for a in "$@"; do case "$a" in path:*) path="${a#path:}" ;; esac; done
        git -C "$FAKE_MAIN" worktree remove --force "$path" && echo '{"ok":true,"result":{"removed":true}}' ;;
    "worktree ps")
        git -C "$FAKE_MAIN" worktree list --porcelain | sed -n 's/^worktree //p' | jq -R '{path: ., agents: []}' | jq -sc \
            '{ok: true, result: {hostScope: {hostIds: ["local"], omittedHostIds: []}, truncated: false, worktrees: .}}' ;;
    "reference find") echo '{"ok":true,"result":{"truncated":false,"matches":[]}}' ;;
    "terminal list")
        wt=""
        for a in "$@"; do case "$a" in path:*) wt="${a#path:}" ;; esac; done
        for f in "$ORCA_STATE"/wt_*; do
            [ -f "$f" ] && [ -d "$(cat "$f")" ] && { [ -z "$wt" ] || [ "$(cat "$f")" = "$wt" ]; } || continue
            n="${f##*/wt_}"
            row "$n" shell
            [ ! -e "$ORCA_STATE/pane_setup_$n" ] || row "$n" setup
        done | jq -sc '{ok: true, result: {terminals: ., hostScope: {hostIds: ["local"], omittedHostIds: []}, totalCount: length, truncated: false}}' ;;
    "terminal read")
        h="$4" n="${4#term_*_}"
        [ -f "$ORCA_STATE/wt_$n" ] || { echo '{"ok":false,"error":{"code":"terminal_not_found"}}'; exit 1; }
        case "$h" in term_setup_*) [ -e "$ORCA_STATE/pane_setup_$n" ] || { echo '{"ok":false,"error":{"code":"terminal_not_found"}}'; exit 1; }
            lines="$(cat "$ORCA_STATE/stream_setup_$n" 2>/dev/null)" ;; *) lines="$(prompt "$n")" ;; esac
        jq -Rsc --arg h "$h" 'split("\n") | map(select(. != "")) | {ok: true, result: {terminal: {handle: $h, status: "running", tail: .,
            truncated: false, limited: false, nextCursor: "\(length)", source: "stream"}}}' <<<"$lines" ;;
    "terminal wait") echo '{"ok":false,"error":{"code":"timeout","message":"timeout"}}'; exit 1 ;;
    *) echo "{\"ok\":false,\"error\":{\"code\":\"not_in_this_fake\",\"message\":\"$*\"}}"; exit 1 ;;
esac
EOF
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$ORCA_STATE/codex-calls"\nexit 1\n' >"$T/bin/codex"
chmod +x "$T/bin/gh" "$T/bin/orca" "$T/bin/codex"
export PATH="$T/bin:$PATH" FAKE_ORIGIN="$T/origin.git" FAKE_MAIN="$M" FAKE_WS="$T/ws"

# issue <number> <title> <body> [<created, ISO>]: a queued task of the owner.
issue() {
    jq --argjson n "$1" --arg t "$2" --arg b "$3" --arg at "${4:-2026-11-29T08:00:00Z}" \
        '. + [{number: $n, title: $t, state: "OPEN", createdAt: $at, author: {login: "owner"}, labels: [{name: "agent"}], body: $b, comments: []}]' \
        "$GH_STATE/issues.json" >"$GH_STATE/i.tmp" 2>/dev/null || echo "[]" | jq --argjson n "$1" --arg t "$2" --arg b "$3" --arg at "${4:-2026-11-29T08:00:00Z}" \
        '. + [{number: $n, title: $t, state: "OPEN", createdAt: $at, author: {login: "owner"}, labels: [{name: "agent"}], body: $b, comments: []}]' >"$GH_STATE/i.tmp"
    mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
}
labels_of() { jq -r --argjson n "$1" '.[] | select(.number == $n) | [.labels[].name] | sort | join(",")' "$GH_STATE/issues.json"; }
# block_of <text>: the first ```bash block of the skill or the adapter (file $2) holding the text, de-indented.
block_of() {
    awk -v want="$1" '/^ *```bash$/ { f = 1; match($0, /^ */); ind = RLENGTH; body = ""; next }
        f && /^ *```$/ { f = 0; if (index(body, want)) { printf "%s", body; exit } next }
        f { body = body substr($0, ind + 1) "\n" }' "$2"
}
# q <command...>: the installed command in the main checkout, as the skill runs it: (cd -- "<M>" && "$Q" …).
Q="$HOME/.local/bin/agent-queue"
q() { (cd -- "$M" && "$Q" "$@"); }
ME="orca:term_agent"

echo "# one session from the claim to the merge: no implementer, no reviewer (#54)"
issue 1 "Строка 2" "$(printf '## Запрос пользователя\n\n> Поменять строку 2.\n\n## Готово, когда\n\n- Строка 2 говорит «line two»\n- Полные тесты зелёные\n')"
START="$(block_of 'Q="$HOME/.local/bin/agent-queue"' "$SKILL")"
check "SKILL.md has its Start block" contains "$START" 'test -f "$M/.agent-queue/config.json"'
OUT="$(cd "$M" && bash -c "$START" 2>&1)" && CODE=0 || CODE=$?
check "Start, as written: the main checkout and the project's config (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(head -n 1 <<<"$OUT")" = "$M" ] && [ "$(sed 1d <<<"$OUT" | jq -r .repo)" = acme/shop ]'
CLAIM="$(q claim "$ME")"
same "1 agent/issue-1 false agent,agent:in-progress" "$(jq -r '"\(.number) \(.branch) \(.stale)"' <<<"$CLAIM") $(labels_of 1)" "claim: the task, in progress"
same "$ME false" "$(q owner 1 | jq -r '"\(.owner) \(.pending)"')" "the ownership check: this session leads it"
S_BLOCK="$(block_of 'issue-<N>/agent-' "$ADAPTER")"
S_RUN="${S_BLOCK//<N>/1}"
S="$(cd "$M" && bash -c "${S_RUN//<UTC time of your claim, e.g. 20261021T141900Z>/20261129T090000Z}")"
check "the adapter's block makes the directory S in the cache of the project ($S)" eval '[ "$S" = "$T/cache/issue-1/agent-20261129T090000Z" ] && [ -d "$S" ]'
q self-check 1 >"$S/points.json"
same '["Строка 2 говорит «line two»","Полные тесты зелёные"]' "$(jq -c '[.points[].text]' "$S/points.json")" "step 2: the points of the task, before any work"
WT_BLOCK="$(block_of 'orca worktree create --name agent-issue-<N>' "$ADAPTER")"
WT_BLOCK="${WT_BLOCK//<N>/1}" WT_BLOCK="${WT_BLOCK//<repo>/acme/shop}" WT_BLOCK="${WT_BLOCK//<base>/master}" WT_BLOCK="${WT_BLOCK//<S>/$S}"
OUT="$(cd "$M" && bash -c "$WT_BLOCK" 2>&1)" && CODE=0 || CODE=$?
W="${OUT#W=}"
check "step 3: Orca makes the task's worktree agent-issue-1 from origin/master (exit $CODE: $OUT)" eval '[ "$CODE" = 0 ] && [ "$W" = "$FAKE_WS/agent-issue-1" ] && [ -d "$W" ]'
SETUP_BLOCK="$(block_of 'W="<W>"; T=500' "$ADAPTER")"
check "the adapter has the block «Setup of the worktree»" contains "$SETUP_BLOCK" 'R="$G/orca/setup-runner.sh"'
OUT="$(cd "$M" && bash -c "${SETUP_BLOCK//<W>/$W}" 2>&1)" && CODE=0 || CODE=$?
check "step 3: no work before Orca's setup of the worktree ended — its Setup terminal beside the shell, its output for the agent to read (exit $CODE: ${OUT//$'\n'/ | })" \
    eval '[ "$CODE" = 0 ] && [ "$(head -n 1 <<<"$OUT")" = "SETUP ENDED: $W — Orca reports no exit code; read the output of its Setup terminal after the start:" ] && [ "$(sed -n 2p <<<"$OUT")" = "setup of agent-issue-1" ] && not contains "$OUT" "Error"'
check "… and the setup really ended before: no process runs its script" not pgrep -f "$(git -C "$W" rev-parse --absolute-git-dir)/orca/setup-runner.sh"
# Step 4 in the worktree: the code, a commit, the push, the draft PR, the full run.
(cd -- "$W" && printf 'line 1\nline two\n' >app.txt && git commit -qam "fix: строка 2" && git push -q origin HEAD:agent/issue-1)
printf '## Зачем\n\nСтрока 2.\n\nCloses #1\n' >"$S/pr-body.md"
gh pr create --repo acme/shop --draft --base master --head agent/issue-1 --title "Строка 2" --body-file "$S/pr-body.md" >/dev/null
SHA="$(git -C "$W" rev-parse HEAD)"
(cd -- "$W" && eval "$(jq -r .tests.full "$M/.agent-queue/config.json")") >/dev/null 2>&1
same "$SHA" "$(q test-result "$SHA" | jq -r .sha)" "step 4: the full run of the commit is recorded (test-result)"
# Step 5: the self-check.
q self-check 1 >"$S/self-check.json"
jq --arg sha "$SHA" '.sha = $sha | .points[0] += {met: true, evidence: "команда: grep «line two» app.txt"} | .points[1] += {met: true, evidence: "тест: run-tests.sh, 3 passed"}' \
    "$S/self-check.json" >"$S/sc.tmp" && mv "$S/sc.tmp" "$S/self-check.json"
q self-check 1 "$S/self-check.json" >"$S/self-check.md"
check "step 5: the section «Самопроверка» for the PR body" eval 'grep -qx "## Самопроверка" "$S/self-check.md" && grep -qxF "✓ Строка 2 говорит «line two»" "$S/self-check.md"'
printf '## Зачем\n\nСтрока 2.\n\n## Проверка\n\n%s\n\n%s\n\nCloses #1\n' "$SHA" "$(cat "$S/self-check.md")" >"$S/pr-body.md"
# Step 6: the merge, serialised.
q merge-lock acquire "$ME" 2>/dev/null
MERGE_LINE="$(grep -F '"$Q" merge "<owner>" <N> <tested SHA> <S>/self-check.json <S>/pr-body.md' "$SKILL" | sed 's/^ *//')"
check "SKILL.md step 6 has the merge line of the self-check" [ -n "$MERGE_LINE" ]
MERGE_LINE="${MERGE_LINE//<owner>/$ME}" MERGE_LINE="${MERGE_LINE//<N>/1}" MERGE_LINE="${MERGE_LINE//<tested SHA>/$SHA}"
MERGE_LINE="${MERGE_LINE//<S>/$S}" MERGE_LINE="${MERGE_LINE//<M>/$M}"
OUT="$(bash -c "$MERGE_LINE" 2>/dev/null)"
check "step 6, as written: merged by the full run and the self-check — no review file (${OUT//$'\n'/ })" \
    eval 'contains "$OUT" "merge-exit=0" && [ "$(head -n 1 <<<"$OUT" | jq -r ".outcome + \" \" + .tested_sha")" = "merged $SHA" ]'
check "the PR merged with the section «Самопроверка» in its body, the issue closed" \
    eval '[ "$(jq -r ".[0].state" "$GH_STATE/prs.json")" = MERGED ] && jq -r ".[0].body" "$GH_STATE/prs.json" | grep -qx "## Самопроверка" && [ "$(jq -r ".[] | select(.number == 1) | .state" "$GH_STATE/issues.json")" = CLOSED ]'
# Step 7: the main checkout.
SYNC="$(q sync-main "$ME" 2>/dev/null)"
same pulled "$(jq -r .action <<<"$SYNC")" "step 7: sync-main fast-forwards the main checkout"
q after-merge-done "$ME" "$(jq -r .new <<<"$SYNC")" 2>/dev/null
q merge-lock release "$ME" 2>/dev/null
same "line two" "$(sed -n 2p "$M/app.txt")" "… the main checkout has the change"
# Step 8: the worktree removed by Orca.
RM_CMD="$(grep -F 'x="$(orca worktree rm --worktree path:<W> --run-hooks --json)"' "$ADAPTER" | sed "s|<W>|$W|")"
OUT="$(cd "$M" && bash -c "$RM_CMD")"
check "step 8: Orca removes the task's worktree ($OUT)" eval '[ "$(jq -r .ok <<<"$OUT")" = true ] && [ ! -d "$W" ]'
q release 1 2>/dev/null
check "Orca was asked to make the worktree, show the terminals of its setup and remove it only: no agent, no worker, no Run ($(paste -sd ';' "$ORCA_STATE/calls"))" \
    eval '[ "$(cut -d" " -f1,2 "$ORCA_STATE/calls" | sort -u | paste -sd ";")" = "terminal list;terminal read;worktree create;worktree rm" ] && not grep -qE "orchestration|--agent( |=|$)|agent launch|--prompt" "$ORCA_STATE/calls"'
check "codex never ran" [ ! -e "$ORCA_STATE/codex-calls" ]
check "no review file anywhere in the cache" eval '[ -z "$(find "$T/cache" -name "review*" -print -quit)" ]'

echo "# a task without points stops before any work (#54)"
issue 2 "Без пунктов" "$(printf '## Запрос пользователя\n\n> Сделать красиво.\n')"
: >"$ORCA_STATE/calls"
q claim "$ME" 2 >/dev/null
CODE=0
q self-check 2 >"$T/points-2.json" 2>"$T/err" || CODE=$?
check "step 2: self-check of a task without «Готово, когда» exits 4 (exit $CODE: $(head -n 1 "$T/err"))" [ "$CODE" = 4 ]
BLOCK_TEXT="$(grep -oE '«🤖 В задаче нет раздела «Готово, когда» \(у задачи MVP — «Критерии приёмки»\): без пунктов самопроверки задачу не веду\. [^»]*»' "$SKILL" | sed 's/^«//; s/»$//')"
check "SKILL.md names the block of a task without points" contains "$BLOCK_TEXT" "без пунктов самопроверки задачу не веду"
printf '%s\n' "$BLOCK_TEXT" | q block 2 - >/dev/null 2>&1
same "agent,agent:blocked" "$(labels_of 2)" "… blocked with the question to the owner"
check "… and nothing of the task was done: no worktree asked of Orca" [ ! -s "$ORCA_STATE/calls" ]

echo "# a silent agent taken over after 3 hours: the work of its worktree salvaged (#54)"
issue 3 "Строка 1" "$(printf '## Готово, когда\n\n- Строка 1 говорит «line one»\n')"
: >"$ORCA_STATE/calls"
q claim "orca:term_gone" 3 >/dev/null
WT3="${WT_BLOCK//agent-issue-1/agent-issue-3}"
WT3="${WT3//issues\/1/issues\/3}"
OUT="$(cd "$M" && bash -c "$WT3" 2>&1)"
W3="${OUT#W=}"
(cd -- "$W3" && printf 'line one\nline 2\n' >app.txt && git commit -qam "fix: строка 1" && echo draft >notes.txt && printf 'more\n' >>app.txt)
# shellcheck disable=SC2034 # read by the check below (eval)
LOST="$(git -C "$W3" rev-parse HEAD)"
# Three hours of silence: the claim comment is older than that.
jq --argjson n 3 'map(if .number == $n then .comments |= map(.createdAt = "2026-01-01T00:00:00Z") else . end)' "$GH_STATE/issues.json" >"$GH_STATE/i.tmp"
mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
TAKE="$(q claim "$ME" 3)"
same "3 true" "$(jq -r '"\(.number) \(.stale)"' <<<"$TAKE")" "a new agent claims the silent task (stale)"
same "true orca:term_gone" "$(q owner 3 | jq -r '"\(.pending) \(.previous)"')" "… its predecessor is pending to be confirmed gone"
LIVE="$(block_of 'orca terminal list --json' "$ADAPTER")"
OUT="$(cd "$M" && ORCA_TERMINAL_HANDLE=term_agent bash -c "${LIVE//<repo>/acme/shop}" 2>&1)" && CODE=0 || CODE=$?
check "no agent terminal of the main checkout works on it (exit $CODE: $OUT)" eval '[ "$CODE" = 0 ] && [ -z "$OUT" ]'
ISSUE_BLOCK="$(block_of 'orca reference find' "$ADAPTER")"
ISSUE_BLOCK="${ISSUE_BLOCK//<N>/3}" ISSUE_BLOCK="${ISSUE_BLOCK//<repo>/acme/shop}"
OUT="$(cd "$M" && bash -c "$ISSUE_BLOCK" 2>&1)" && CODE=0 || CODE=$?
check "the issue's worktrees: the one Orca made for the task, nobody writing there (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(grep "^{" <<<"$OUT" | jq -r .path)" = "$W3" ] && [ "$(tail -n 1 <<<"$OUT")" = "writing: 0" ]'
# shellcheck disable=SC2034 # read by the check below (eval)
SALV="$(q salvage 3)"
check "salvage saves the commit the agent never pushed and its uncommitted work, from that worktree" \
    eval '[ "$(jq -r ".worktrees[0].path" <<<"$SALV")" = "$W3" ] && [ "$(jq -r ".worktrees[0].ahead" <<<"$SALV")" = 1 ] && [ "$(jq -r ".worktrees[0].commits[0].sha" <<<"$SALV")" = "$LOST" ] && [ "$(jq -c ".worktrees[0].changed" <<<"$SALV")" = "[\"app.txt\"]" ] && [ "$(jq -c ".worktrees[0].untracked" <<<"$SALV")" = "[\"notes.txt\"]" ] && [ -s "$(jq -r ".worktrees[0].saved.bundle" <<<"$SALV")" ] && [ -s "$(jq -r ".worktrees[0].saved.patch" <<<"$SALV")" ]'
check "… still without any agent or worker of Orca" not grep -qE "orchestration|--agent( |=|$)|agent launch" "$ORCA_STATE/calls"

echo "# a setup that failed: Orca gives no exit code, the agent reads the error in its output and blocks (#54, review 2)"
: >"$ORCA_STATE/calls"
issue 4 "Строка 1 снова" "$(printf '## Готово, когда\n\n- Строка 1 короче\n')"
q claim "$ME" 4 >/dev/null
touch "$ORCA_STATE/setup-fails"
WT4="${WT_BLOCK//agent-issue-1/agent-issue-4}" WT4="${WT4//issues\/1/issues\/4}"
OUT="$(cd "$M" && bash -c "$WT4" 2>&1)"
W4="${OUT#W=}"
OUT="$(cd "$M" && bash -c "${SETUP_BLOCK//<W>/$W4}" 2>&1)" && CODE=0 || CODE=$?
rm -f "$ORCA_STATE/setup-fails"
check "a setup that failed: SETUP ENDED with make's error in its output — no exit code from Orca, the setup's own words (exit $CODE: ${OUT//$'\n'/ | })" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "SETUP ENDED: $W4" && contains "$OUT" "make: *** [bootstrap] Error 2"'
check "… Orca was never asked to wait for the Setup terminal to exit, and nothing removed the worktree" \
    eval 'not grep -qE "^(terminal wait|worktree rm)" "$ORCA_STATE/calls" && [ -d "$W4" ]'
# Step 9: nothing to commit; the setup ended, so its worktree goes as in step 8; the block with the setup's output.
(cd "$M" && bash -c "${RM_CMD//$W/$W4}") >/dev/null
printf '%s\n' "Подготовка worktree упала: make: *** [bootstrap] Error 2. Ответьте в комментарии и снимите метку \`agent:blocked\` — задача вернётся в очередь" | q block 4 - >/dev/null 2>&1
same "agent,agent:blocked" "$(labels_of 4)" "… blocked with the setup's output, nothing done in the worktree"
check "… no commit of the task on origin" not git --git-dir="$T/origin.git" rev-parse -q --verify refs/heads/agent/issue-4
check "… the worktree removed by Orca after the block's end of the setup" [ ! -d "$W4" ]
q release 4 2>/dev/null || true

echo "# a point of the self-check not met in a task of an MVP under the autopilot: the owner's question, no Fable (#54, review 1)"
: >"$ORCA_STATE/calls"
# The MVP issue #10 (agent:mvp, agent:autopilot, no label agent) and its task #11 as enqueue-plan writes it, taken by this
# session (claimed and in progress: the limits of the MVP are not this check's).
jq '. + [{number: 10, title: "MVP: магазин", state: "OPEN", createdAt: "2026-11-29T07:00:00Z", author: {login: "owner"},
        labels: [{name: "agent:mvp"}, {name: "agent:autopilot"}], body: "Задача «MVP».\n\n## Только владелец\n\nНичего.\n", comments: []},
    {number: 11, title: "Форма имени", state: "OPEN", createdAt: "2026-11-29T07:10:00Z", author: {login: "owner"},
        labels: [{name: "agent"}, {name: "agent:in-progress"}],
        body: "<!-- agent-queue:mvp-task mvp=10 key=name stage=1 -->\nMVP: #10\n\n## Что сделать\n\nФорма имени.\n\n## Критерии приёмки\n\n- Тест: форма сохраняет имя\n- Тест: пустое имя — ошибка под полем\n\n## Пакеты\n\nНовых пакетов задача не ставит.\n",
        comments: [{author: {login: "owner"}, body: "🤖 Взял в работу (orca:term_agent). Ветка: `agent/issue-11`.", createdAt: "2026-11-29T08:00:00Z"}]}]' \
    "$GH_STATE/issues.json" >"$GH_STATE/i.tmp" && mv "$GH_STATE/i.tmp" "$GH_STATE/issues.json"
q self-check 11 >"$T/points-11.json"
same '"Критерии приёмки" 2' "$(jq -c '.section, (.points | length)' "$T/points-11.json" | paste -sd ' ')" "the points of a task of the MVP plan: its «Критерии приёмки»"
WT11="${WT_BLOCK//agent-issue-1/agent-issue-11}" WT11="${WT11//issues\/1/issues\/11}"
OUT="$(cd "$M" && bash -c "$WT11" 2>&1)"
W11="${OUT#W=}"
(cd "$M" && bash -c "${SETUP_BLOCK//<W>/$W11}") >/dev/null
(cd -- "$W11" && printf 'name form\n' >form.txt && git add form.txt && git commit -qm "feat: форма имени" && git push -q origin HEAD:agent/issue-11)
SHA11="$(git -C "$W11" rev-parse HEAD)"
(cd -- "$W11" && eval "$(jq -r .tests.full "$M/.agent-queue/config.json")") >/dev/null 2>&1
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
# SKILL step 9 as written: the work pushed (it is), the worktree removed, then the block with the question.
(cd "$M" && bash -c "${RM_CMD//$W/$W11}") >/dev/null
printf '🤖 Пункт самопроверки не выполнен на %s: «Тест: пустое имя — ошибка под полем» — ошибки под полем нет: форма её не показывает. Как показывать ошибку пустого имени? %s.\n\nОтветьте в комментарии и снимите метку `agent:blocked` — задача вернётся в очередь.\n' \
    "$SHA11" "$BLOCK_REASON" | q block 11 - >/dev/null 2>&1
same "agent,agent:blocked" "$(labels_of 11)" "… the task blocked for the owner: agent:blocked, not in progress, no agent:split"
check "… with the question to the owner and the reason of the autopilot" \
    eval 'jq -r ".[] | select(.number == 11) | .comments[-1].body" "$GH_STATE/issues.json" | grep -qF "Как показывать ошибку пустого имени?" && jq -r ".[] | select(.number == 11) | .comments[-1].body" "$GH_STATE/issues.json" | grep -qF "Автопилот: пункт самопроверки не выполнен — решает владелец"'
check "… no decision of Fable in the task or in the MVP's log, no hand-over to splitting" \
    eval '! { jq -r ".[] | select(.number == 10 or .number == 11) | .comments[].body" "$GH_STATE/issues.json" | grep -qE "^🤖 (Решение по|Отдано на деление)"; } && not grep -q "agent:split" "$GH_STATE/calls.log"'
printf '## Зачем\n\nФорма.\n\nCloses #11\n' >"$T/pr-11.md"
gh pr create --repo acme/shop --draft --base master --head agent/issue-11 --title "Форма имени" --body-file "$T/pr-11.md" >/dev/null
q merge-lock acquire "$ME" 2>/dev/null
CODE=0
OUT="$(q merge "$ME" 11 "$SHA11" "$T/sc-11.json" "$T/pr-11.md" 2>/dev/null)" || CODE=$?
q merge-lock release "$ME" 2>/dev/null
check "… and merge refuses that self-check: nothing merged (exit $CODE: $(jq -r .check <<<"$OUT" 2>/dev/null))" \
    eval '[ "$CODE" = 4 ] && [ "$(jq -r .check <<<"$OUT")" = self-check ] && [ "$(jq -r ".[] | select(.headRefName == \"agent/issue-11\") | .state" "$GH_STATE/prs.json")" = OPEN ]'
check "… without any agent or worker of Orca" not grep -qE "orchestration|--agent( |=|$)|agent launch|--prompt" "$ORCA_STATE/calls"

finish
