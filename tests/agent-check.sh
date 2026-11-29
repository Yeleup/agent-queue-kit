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
# there, and salvage saves the commit it never pushed and its uncommitted change.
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
# worktree create --name <n> … --json: a real worktree of the main checkout at $FAKE_WS/<n> (Orca's own branch), its
# id in the answer; worktree rm --worktree path:<p> … --json: removes it; worktree ps: a row for every worktree, no agent
# working; reference find: no link; terminal list: no other agent terminal. Anything else — starting an agent or a
# worker among it — is an error of this fake and stays in the log.
cat >"$T/bin/orca" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$ORCA_STATE/calls"
case "$1 ${2:-}" in
    "worktree create")
        name="" i=3
        while [ "$i" -le "$#" ]; do [ "${!i}" != --name ] || { j=$((i + 1)); name="${!j}"; }; i=$((i + 1)); done
        path="$FAKE_WS/$name"
        git -C "$FAKE_MAIN" fetch -q origin master
        git -C "$FAKE_MAIN" worktree add -q -b "orca/$name" "$path" origin/master || { echo '{"ok":false,"error":{"code":"create_failed"}}'; exit 1; }
        jq -nc --arg id "repo-1::$path" --arg name "$name" '{id: "1", ok: true, result: {worktree: {id: $id, name: $name}, setup: {state: "succeeded"}}}' ;;
    "worktree rm")
        path=""
        for a in "$@"; do case "$a" in path:*) path="${a#path:}" ;; esac; done
        git -C "$FAKE_MAIN" worktree remove --force "$path" && echo '{"ok":true,"result":{"removed":true}}' ;;
    "worktree ps")
        git -C "$FAKE_MAIN" worktree list --porcelain | sed -n 's/^worktree //p' | jq -R '{path: ., agents: []}' | jq -sc \
            '{ok: true, result: {hostScope: {hostIds: ["local"], omittedHostIds: []}, truncated: false, worktrees: .}}' ;;
    "reference find") echo '{"ok":true,"result":{"truncated":false,"matches":[]}}' ;;
    "terminal list") echo '{"ok":true,"result":{"terminals":[]}}' ;;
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
check "Orca was asked to make and remove the worktree only: no agent, no worker, no Run ($(paste -sd ';' "$ORCA_STATE/calls"))" \
    eval '[ "$(cut -d" " -f1,2 "$ORCA_STATE/calls" | sort -u | paste -sd ";")" = "worktree create;worktree rm" ] && not grep -qE "orchestration|--agent( |=|$)|agent launch|--prompt" "$ORCA_STATE/calls"'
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

finish
