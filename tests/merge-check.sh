#!/usr/bin/env bash
# Check of review-check, test-result, self-check and merge (satu-plus #317 and #323, carried over into the kit), on
# throw-away repositories only: a failing git in merge (the commit check of verify_merged, the base check of an open PR)
# is an error of the command (exit 1, nothing on stdout), not bad-merge or a refusal; a fake `git` first in PATH
# (fail_git) fails the one targeted invocation; «origin/<base> does not contain the tested SHA» only after a complete
# read of its history. Kit additions: the refusal `config` (.agent-queue/ changed by the branch); rule v10 (#54): merge
# takes the agent's self-check instead of a review file — the points of the task now («Готово, когда», for a task of an
# MVP plan «Критерии приёмки»), each met and with evidence, at the tested SHA (an old SHA after a rebase refused), the
# comparison with exactly the approved picture in force (another publication, another section or other screens of the
# same one refused; a picture cancelled by «без картины» needs none), the same list in the section «Самопроверка» of
# the PR body (a difference refused) — and `self-check` itself: the points of a task, a task without any (exit 4), the
# check of a file and the section of the PR body in the format the owner approved. The sections are read in the simple
# format the owner fixed on 30.11.2026: a heading «## <title>» at the start of a line outside code and HTML, points as a
# plain list without code blocks and HTML, the picture section without them, «без картины» only as a comment of just
# these words, the heading «## Самопроверка» of the PR body only at the top level; anything else is refused with the
# section and the line (exit 4 of self-check, refusal self-check of merge) — the cases of reviews 1 to 3 of #54 among them.
#
#   bash tests/merge-check.sh                  base branch master, tests.full «make test-worktree» (satu-plus)
#   CHECK_BASE=main bash tests/merge-check.sh  base branch main, tests.full «make test»
#   AQ_COMPARE_QUEUE=<old queue.sh> bash tests/merge-check.sh
#                                              also: the refusals and the review-check and test-result answers are the
#                                              same as those of an old project copy of queue.sh (base master only)
#
# Everything happens in a temporary directory: a bare `origin` with its own <base> and agent/issue-42, a clone that the
# kit runs in (its config committed on <base>), a fake `gh` first in PATH (it records its calls and answers from state
# files; `pr merge` really merges into the bare origin), HOME and AGENT_QUEUE_CACHE_DIR inside the temporary directory.
# Test runs are recorded with the kit's reference/test-result.sh. The real gh and the real caches are never touched.
# bases: master main
set -euo pipefail
shopt -s inherit_errexit

KIT="$(cd "$(dirname "$0")/.." && pwd -P)"
AQ="$KIT/bin/agent-queue"
RECORDER_SH="$KIT/reference/test-result.sh"
BASE="${CHECK_BASE:-master}"
if [ "$BASE" = master ]; then TESTS_FULL="make test-worktree"; else TESTS_FULL="make test"; fi
OLDQ="${AQ_COMPARE_QUEUE:+$(realpath "$AQ_COMPARE_QUEUE")}"
# The project's config, committed on <base> by new_world; CONFIG_EDIT is a jq filter over it for one world.
CONFIG_EDIT="."
config() {
    jq -n --arg base "$BASE" --arg full "$TESTS_FULL" '{version: 1, project: "shop", repo: "acme/shop", base_branch: $base,
        tests: {full: $full}, data_rule: "No real data in GitHub.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"}}' \
        | jq "$CONFIG_EDIT"
}

T="$(mktemp -d)"
readonly T
# Search permission first: a case that denies an objects/<xx> directory may stop before it restores it.
trap 'chmod -R u+rwX "$T" 2>/dev/null || true; rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home"
# The caller's queue, recorder and make settings never reach the checks: each one sets what it needs.
unset "${!AGENT_QUEUE_@}" "${!TEST_RESULT_@}" MAKEFLAGS MFLAGS MAKEOVERRIDES MAKELEVEL test_args JS_TEST_FILES
export HOME="$T/home" AGENT_QUEUE_CACHE_DIR="$T/cache" AGENT_QUEUE_CLOSE_WAIT_SECONDS=0 GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=check GIT_AUTHOR_EMAIL=check@example.com GIT_COMMITTER_NAME=check GIT_COMMITTER_EMAIL=check@example.com
export PATH="$T/bin:$PATH"
RESULTS="$AGENT_QUEUE_CACHE_DIR/test-results"
REAL_JQ="$(command -v jq)"
# fail_jq <path> [<suffix pattern>]: a jq first in PATH that fails like a broken jq (exit 127) when it is to read the
# file <path> (or a file <path><suffix pattern>) and is the real one otherwise; new_world removes it.
fail_jq() {
    printf '#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in %q%s) echo "jq: broken" >&2; exit 127 ;; esac; done\nexec %q "$@"\n' \
        "$1" "${2:-}" "$REAL_JQ" >"$T/bin/jq"
    chmod +x "$T/bin/jq"
}
REAL_GIT="$(command -v git)"
GIT_FAIL_LOG="$T/git-fail.log"
# fail_git <arguments> [<suffix pattern> [<arguments> <suffix pattern>]...]: a git first in PATH that fails like a
# broken git (fatal message, exit 128) when its arguments are any of the <arguments> (followed by its <suffix pattern>),
# records each such call in GIT_FAIL_LOG, and is the real one otherwise; no_fail_git and new_world remove it.
fail_git() {
    local patterns=""
    : >"$GIT_FAIL_LOG"
    while [ "$#" -gt 0 ]; do
        patterns+="${patterns:+|}$(printf '%q%s' "$1" "${2:-}")"
        shift
        [ "$#" -eq 0 ] || shift
    done
    printf '#!/usr/bin/env bash\ncase "$*" in %s) printf "%%s\\n" "$*" >>%q; echo "fatal: injected failure of git $*" >&2; exit 128 ;; esac\nexec %q "$@"\n' \
        "$patterns" "$GIT_FAIL_LOG" "$REAL_GIT" >"$T/bin/git"
    chmod +x "$T/bin/git"
}
no_fail_git() { rm -f "$T/bin/git"; }
# fail_jq_program <glob>: a jq first in PATH that fails like a broken jq (exit 5) when one of its arguments matches the
# glob — a program of one call — and is the real one otherwise; rm -f "$T/bin/jq" removes it.
fail_jq_program() {
    printf '#!/usr/bin/env bash
for a in "$@"; do case "$a" in %s) echo "jq: broken" >&2; exit 5 ;; esac; done
exec %q "$@"
' "$1" "$REAL_JQ" >"$T/bin/jq"
    chmod +x "$T/bin/jq"
}
git_fail_hits() { if [ -f "$GIT_FAIL_LOG" ]; then wc -l <"$GIT_FAIL_LOG"; else echo 0; fi; }

PASSED=0
FAILED=0
ok() { PASSED=$((PASSED + 1)); printf 'ok   %s\n' "$*"; }
bad() { FAILED=$((FAILED + 1)); printf 'FAIL %s\n' "$*"; }
not() { ! "$@"; }
contains() { [[ "$1" == *"$2"* ]]; }
# same <want> <got> <name>: the values are equal.
same() { if [ "$1" = "$2" ]; then ok "$3"; else bad "$3 — want «$1», got «$2»"; fi; }
quiet() { "$@" >/dev/null; }
# check <name> <condition...>: the condition is a command.
check() {
    local name="$1"
    shift
    if "$@"; then ok "$name"; else bad "$name"; fi
}

# ---------------------------------------------------------------------------------------------------------------------
# Fake gh. State in $FAKE_GH_DIR: pr.json (one PR of the branch), issue.state, issue-body.md and issue-comments.json (the
# thread `issue view` shows: the body and the comments, {author: {login}, body} each, the issue's author «owner»),
# calls.log, comments.log;
# FAKE_GH_AUTOCLOSE=1 closes the issue on merge (as `Closes #N` does), FAKE_GH_FAIL=<subcommand> fails it with exit 4,
# FAKE_GH_PUSH_AFTER_MERGE=1 pushes an untested commit onto the branch right after the merge (someone kept working),
# FAKE_GH_RETARGET=<subcommand> changes the PR's base to develop just before that subcommand acts (someone retargets
# the PR meanwhile). `pr merge` merges into the PR's base as it is then, like GitHub.
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
S="$FAKE_GH_DIR"
printf '%s\n' "$*" >>"$S/calls.log"
jq_expr="" args=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        --jq) jq_expr="$2"; shift 2 ;;
        -R) shift 2 ;;
        *) args+=("$1"); shift ;;
    esac
done
sub="${args[0]:-} ${args[1]:-}"
if [ -n "${FAKE_GH_FAIL:-}" ] && [ "$sub" = "$FAKE_GH_FAIL" ]; then echo "fake gh: $sub failed" >&2; exit 4; fi
if [ -n "${FAKE_GH_STEAL_AT:-}" ] && [ "$sub" = "$FAKE_GH_STEAL_AT" ]; then printf 'orca:thief\n' >"$FAKE_LOCK"; fi
# FAKE_GH_STEAL_MERGED / FAKE_GH_SYNC_MERGED: the same at a `pr view` of a PR that is MERGED already (after the merge).
if [ "$sub" = "pr view" ] && [ "$(jq -r .state "$S/pr.json")" = MERGED ]; then
    [ -z "${FAKE_GH_STEAL_MERGED:-}" ] || printf 'orca:thief\n' >"$FAKE_LOCK"
    [ -z "${FAKE_GH_SYNC_MERGED:-}" ] || jq -nc '{old: ("a" * 40), target: ("b" * 40), completed: false, planned: true, owner: "orca:thief", steps: [], notes: []}' >"$FAKE_SYNC"
fi
if [ -n "${FAKE_GH_SYNC_AT:-}" ] && [ "$sub" = "$FAKE_GH_SYNC_AT" ]; then
    jq -nc '{old: ("a" * 40), target: ("b" * 40), completed: false, planned: true, owner: "orca:thief", steps: [], notes: []}' >"$FAKE_SYNC"
fi
if [ -n "${FAKE_GH_RETARGET:-}" ] && [ "$sub" = "$FAKE_GH_RETARGET" ]; then
    jq -c '.baseRefName = "develop"' "$S/pr.json" >"$S/pr.tmp" && mv "$S/pr.tmp" "$S/pr.json"
fi
# FAKE_GH_COMMENT_AT=<subcommand>: just before it acts, the issue author posts the comment of $FAKE_GH_COMMENT_FILE
# (a new picture section, a cancellation — while merge runs); FAKE_GH_PRBODY_AT=<subcommand>: the PR body becomes
# $FAKE_GH_PRBODY_FILE (someone edits the PR after merge set it).
if [ -n "${FAKE_GH_COMMENT_AT:-}" ] && [ "$sub" = "$FAKE_GH_COMMENT_AT" ]; then
    jq -c --rawfile b "$FAKE_GH_COMMENT_FILE" '. + [{author: {login: "owner"}, body: $b}]' "$S/issue-comments.json" >"$S/c.tmp" \
        && mv "$S/c.tmp" "$S/issue-comments.json"
fi
# FAKE_GH_PRBODY_AT=<subcommand>#<k>: the PR body becomes $FAKE_GH_PRBODY_FILE just before the k-th read of the thread
# (`issue view … --json author,body,comments`) — someone edits the PR while merge reads the task, after its last own edit.
if [[ "${FAKE_GH_PRBODY_AT:-}" == "issue view#"* ]] && [ "$sub" = "issue view" ] \
    && [ "$(grep -c -- '--json author,body,comments' "$S/calls.log")" = "${FAKE_GH_PRBODY_AT##*#}" ]; then
    cp "$FAKE_GH_PRBODY_FILE" "$S/pr-body.md"
fi
# FAKE_GH_SCFILE_AT=<subcommand>: just before it acts, the file $FAKE_GH_SCFILE becomes $FAKE_GH_SCFILE_FROM — the agent's
# self-check file replaced while merge runs.
if [ -n "${FAKE_GH_SCFILE_AT:-}" ] && [ "$sub" = "$FAKE_GH_SCFILE_AT" ]; then cp "$FAKE_GH_SCFILE_FROM" "$FAKE_GH_SCFILE"; fi
out() { if [ -n "$jq_expr" ]; then jq -r "$jq_expr"; else cat; fi; }
opt() { local i; for ((i = 0; i < ${#args[@]}; i++)); do [ "${args[$i]}" != "$1" ] || { echo "${args[$((i + 1))]}"; return 0; }; done; return 1; }
# FAKE_GH_FAIL_STATE=1: `issue view --json state` (merge's wait for `Closes #N`) fails with exit 4, the thread reads on.
if [ -n "${FAKE_GH_FAIL_STATE:-}" ] && [ "$sub" = "issue view" ] && [ "$(opt --json || true)" = state ]; then echo "fake gh: issue view failed" >&2; exit 4; fi
# The PR with headRefOid from the bare origin while it is open (GitHub follows the branch), frozen once merged.
pr() {
    local head
    if [ "$(jq -r .state "$S/pr.json")" = OPEN ]; then
        head="$(git --git-dir="$FAKE_ORIGIN" rev-parse -q --verify "refs/heads/$(jq -r .headRefName "$S/pr.json")" || true)"
        jq -c --arg head "$head" '.headRefOid = $head' "$S/pr.json"
    else
        jq -c . "$S/pr.json"
    fi
}
case "$sub" in
    "repo view") echo '{"nameWithOwner":"acme/shop"}' | out ;;
    "api user") echo '{"login":"owner"}' | out ;;
    "pr list")
        [ "$(opt --head)" = "$(jq -r .headRefName "$S/pr.json")" ] && pr | jq -c '[.]' | out || echo '[]' | out ;;
    "pr view")
        if [ -f "$S/pr-body.md" ]; then pr | jq -c --rawfile body "$S/pr-body.md" '.body = $body' | out; else pr | out; fi ;;
    "pr edit") cp "$(opt --body-file)" "$S/pr-body.md" ;;
    "pr ready")
        jq -c '.isDraft = false' "$S/pr.json" >"$S/pr.tmp" && mv "$S/pr.tmp" "$S/pr.json"
        [ "${FAKE_GH_PRBODY_AT:-}" != "pr ready" ] || cp "$FAKE_GH_PRBODY_FILE" "$S/pr-body.md" ;;
    "pr merge")
        head="$(pr | jq -r .headRefOid)"
        want="$(opt --match-head-commit)"
        [ "$head" = "$want" ] || { echo "fake gh: head is $head, not $want" >&2; exit 1; }
        [ "$(jq -r .state "$S/pr.json")" = OPEN ] || { echo "fake gh: PR is not open" >&2; exit 1; }
        base_ref="refs/heads/$(jq -r .baseRefName "$S/pr.json")"
        master="$(git --git-dir="$FAKE_ORIGIN" rev-parse "$base_ref")"
        tree="$(git --git-dir="$FAKE_ORIGIN" merge-tree --write-tree "$master" "$head")"
        commit="$(git --git-dir="$FAKE_ORIGIN" commit-tree "$tree" -p "$master" -p "$head" -m "Merge pull request #$(jq -r .number "$S/pr.json")")"
        git --git-dir="$FAKE_ORIGIN" update-ref "$base_ref" "$commit" "$master"
        jq -c --arg head "$head" --arg commit "$commit" '.state = "MERGED" | .headRefOid = $head | .mergeCommit = {oid: $commit}' \
            "$S/pr.json" >"$S/pr.tmp" && mv "$S/pr.tmp" "$S/pr.json"
        [ "${FAKE_GH_AUTOCLOSE:-0}" != 1 ] || echo CLOSED >"$S/issue.state"
        if [ "${FAKE_GH_PUSH_AFTER_MERGE:-0}" = 1 ]; then
            late="$(git --git-dir="$FAKE_ORIGIN" commit-tree "$head^{tree}" -p "$head" -m "late work")"
            git --git-dir="$FAKE_ORIGIN" update-ref "refs/heads/$(jq -r .headRefName "$S/pr.json")" "$late"
            echo "$late" >"$S/late.sha"
        fi
        ;;
    "issue view") jq -nc --arg state "$(cat "$S/issue.state")" --rawfile body "$S/issue-body.md" --slurpfile comments "$S/issue-comments.json" \
        '{state: $state, author: {login: "owner"}, body: $body, comments: $comments[0]}' | out ;;
    "issue close") echo CLOSED >"$S/issue.state"; opt --comment >>"$S/comments.log" ;;
    *) echo "fake gh: unsupported: ${args[*]}" >&2; exit 2 ;;
esac
EOF
chmod +x "$T/bin/gh"

# ---------------------------------------------------------------------------------------------------------------------
# A world: bare origin, clone C (queue.sh runs there), runner R (make test-worktree runs there), gh state.
# master M0: app.txt (lines 1..30), other.txt, docs/changelog.md; agent/issue-42 = M0 + one commit that changes
# app.txt line 15 and adds a changelog entry. Sets W, C, R, M0, B (the branch commit). PR #7 is an open draft.
N=42
BR=agent/issue-42
# The task #42 as its author wrote it: its points (rule v8: every task has «Готово, когда»).
TASK_BODY='## Запрос пользователя

> Поменять строку 15 и записать это в журнал.

## Готово, когда

- Строка 15 изменена веткой задачи
- В журнале изменений есть запись задачи 42 (тест)

## Не делаем

- Другие строки
'
# A picture section of a task (invented link and id), as the entry rule v8 writes it.
picture_section() {
    printf '## %s\n\nУтверждена владельцем.\n\n- Ссылка: https://share.example.invalid/a/%s\n- id: %s\n- Срок: 2027-01-01T00:00:00.000Z\n- Показывает для этой задачи: %s\n' \
        "${4:-Утверждённая картина}" "$1" "$1" "$2${3:+ $3}"
}
OWNER_ID="orca:me"
world=0
new_world() {
    no_fail_git
    world=$((world + 1))
    W="$T/w$world"
    mkdir -p "$W/gh"
    git init -q --bare -b "$BASE" "$W/origin.git"
    git init -q -b "$BASE" "$W/seed"
    (
        cd "$W/seed"
        seq -f 'line %g' 1 30 >app.txt
        echo other >other.txt
        mkdir -p docs
        printf '# Changelog\n\n- old entry\n' >docs/changelog.md
        mkdir -p .agent-queue
        config >.agent-queue/config.json
        git add -A && git commit -qm M0
        git remote add origin "$W/origin.git" && git push -q origin "$BASE"
        git checkout -qb "$BR"
        sed -i 's/^line 15$/line 15 changed by the branch/' app.txt
        printf '# Changelog\n\n- issue 42 entry\n- old entry\n' >docs/changelog.md
        git commit -qam "feat: issue 42"
        git push -q origin "$BR"
    )
    M0="$(git -C "$W/seed" rev-parse "$BASE")"
    B="$(git -C "$W/seed" rev-parse "$BR")"
    git --git-dir="$W/origin.git" update-ref refs/heads/develop "$M0"
    git clone -q "$W/origin.git" "$W/clone"
    git clone -q "$W/origin.git" "$W/runner"
    C="$W/clone"
    R="$W/runner"
    export FAKE_GH_DIR="$W/gh" FAKE_ORIGIN="$W/origin.git"
    jq -nc --arg br "$BR" --arg base "$BASE" '{number: 7, state: "OPEN", isDraft: true, headRefName: $br, baseRefName: $base, mergeCommit: null}' >"$W/gh/pr.json"
    echo OPEN >"$W/gh/issue.state"
    : >"$W/gh/calls.log"
    : >"$W/gh/comments.log"
    printf '## Зачем\n\nПроверка.\n\nCloses #%s\n' "$N" >"$W/body.md"
    printf '%s' "$TASK_BODY" >"$W/gh/issue-body.md"
    echo '[]' >"$W/gh/issue-comments.json"
    unset FAKE_GH_AUTOCLOSE FAKE_GH_FAIL FAKE_GH_FAIL_STATE FAKE_GH_PUSH_AFTER_MERGE FAKE_GH_RETARGET FAKE_GH_STEAL_AT FAKE_GH_SYNC_AT FAKE_GH_STEAL_MERGED FAKE_GH_SYNC_MERGED
    export FAKE_LOCK="$W/clone/.git/agent-merge.lock" FAKE_SYNC="$AGENT_QUEUE_CACHE_DIR/last-sync.json"
    rm -f "$AGENT_QUEUE_CACHE_DIR/last-sync.json"
    rm -f "$T/bin/jq" "$T/bin/git" "$GIT_FAIL_LOG"
}

# lock <holder>: write the merge lock of the clone as queue.sh does (empty: free).
lock() {
    if [ -n "$1" ]; then printf '%s\n' "$1" >"$C/.git/agent-merge.lock"; else rm -f "$C/.git/agent-merge.lock"; fi
}

# review <file> <verdict> <reviewed SHA> [findings JSON] [extra JSON]
review() {
    jq -n --argjson issue "$N" --arg verdict "$2" --arg sha "$3" --argjson findings "${4:-[]}" --argjson extra "${5:-{\}}" \
        '{issue: $issue, round: 1, reviewed_sha: $sha, verdict: $verdict, findings: $findings, tests: "see the result file"} + $extra' >"$1"
}

# comment <body>: a comment of the issue's author in the thread `issue view` shows (after the earlier ones).
comment() {
    jq --arg b "$1" --arg who "${2:-owner}" '. + [{author: {login: $who}, body: $b}]' "$W/gh/issue-comments.json" >"$W/gh/c.tmp" \
        && mv "$W/gh/c.tmp" "$W/gh/issue-comments.json"
}
# self_check <args...>: run `agent-queue self-check` in the clone; sets OUT, ERR, CODE.
self_check() {
    CODE=0
    OUT="$(cd "$C" && bash "$AQ" self-check "$@" 2>"$W/err")" || CODE=$?
    ERR="$(cat "$W/err")"
}
# selfcheck <file> <sha> [jq filter]: the agent's self-check of #42 at <sha>: the points `self-check 42` prints for the
# task now, each met with evidence, the comparison with the picture in force when there is one; the filter changes it.
selfcheck() {
    local code=0
    (cd "$C" && bash "$AQ" self-check "$N") >"$1.points" 2>"$W/err" || code=$?
    [ "$code" = 0 ] || { bad "setup: self-check $N printed no points (exit $code): $(cat "$W/err")"; return 0; }
    jq --arg sha "$2" '.sha = $sha | .points |= map(.met = true | .evidence = "тест AppTest::line_15")
        | if .picture == null then . else .picture.met = true | .picture.evidence = "просмотр: экран и состояния как на картине" end' \
        "$1.points" | jq "${3:-.}" >"$1"
}
# pr_body <self-check file>: $W/body.md with the section «Самопроверка» `self-check 42 <file>` prints for it.
pr_body() {
    local code=0 section
    section="$(cd "$C" && bash "$AQ" self-check "$N" "$1" 2>"$W/err")" || code=$?
    [ "$code" = 0 ] || { bad "setup: self-check $N $1 did not pass (exit $code): $(cat "$W/err")"; return 0; }
    printf '## Зачем\n\nПроверка.\n\n%s\n\nCloses #%s\n' "$section" "$N" >"$W/body.md"
}

# record <sha> <test_args> <php exit> [dirty]: one make test-worktree run of <sha> through the real writer
# (docker/test-result.sh, the same calls as the Makefile's recipes), in the runner checkout, with fake test commands.
record() {
    local sha="$1" args="$2" php_exit="$3" dirty="${4:-}" run status=0
    git -C "$R" fetch -q origin
    git -C "$R" checkout -q --detach "$sha"
    git -C "$R" clean -qfd
    [ -z "$dirty" ] || touch "$R/untracked.txt"
    run="$(mktemp -u -t check-run.XXXXXXXX)"
    (
        cd "$R"
        export TEST_RESULT_ARGS="$args"
        bash "$RECORDER_SH" start "$run" "$RESULTS"
        bash "$RECORDER_SH" step "$run" js printf '# tests 2\n# pass 2\n# fail 0\n' >/dev/null
        bash "$RECORDER_SH" step "$run" php sh -c "printf '  Tests:    3 passed (5 assertions)\n'; exit $php_exit" >/dev/null \
            || status=$?
        bash "$RECORDER_SH" finish "$run" "$status"
    )
    rm -f "$R/untracked.txt"
}

# record_v2 <sha> [<php exit>]: a run file of format 2 for <sha>, as the copy of the recorder in a project writes it
# (full, and green with <php exit> 0, the default).
record_v2() {
    local sha="$1" php_exit="${2:-0}"
    mkdir -p "$RESULTS/$sha"
    jq -n --arg sha "$sha" --arg wt "$R" --argjson e "$php_exit" '{version: 2, sha: $sha, head_after: $sha, worktree: $wt,
        test_args: "--compact", filtered: false, clean_before: true, clean_after: true, clean: true,
        js: {files: 2, all_files: 2, complete: true, ran: true, exit: 0, summary: "tests 2, pass 2, fail 0"},
        php: {ran: true, exit: $e, summary: "Tests: 3 passed (5 assertions)"}, exit: $e, full: true, green: ($e == 0),
        started_at: "2026-10-21T00:00:00Z", finished_at: "2026-10-21T00:01:00Z"}' >"$RESULTS/$sha/v2-$php_exit.json"
}

# merge <args...>: run queue.sh merge in the clone; sets OUT, ERR, CODE.
merge() {
    CODE=0
    OUT="$(cd "$C" && bash "$AQ" merge "$@" 2>"$W/err")" || CODE=$?
    ERR="$(cat "$W/err")"
}
# The fields of the merge answer.
field() { jq -r "$1" <<<"$OUT" 2>/dev/null; }
merge_calls() { grep -c '^pr merge' "$W/gh/calls.log" || true; }
origin_master() { git --git-dir="$W/origin.git" rev-parse "refs/heads/$BASE"; }

# A refusal: exit 4, outcome refused with the check, no gh pr merge call, origin/master and the PR untouched.
expect_refused() {
    local name="$1" want="$2" before="$3"
    if [ "$CODE" = 4 ] && [ "$(field .outcome)" = refused ] && [ "$(field .check)" = "$want" ] \
        && [ "$(merge_calls)" = 0 ] && [ "$(origin_master)" = "$before" ] && [ "$(jq -r .state "$W/gh/pr.json")" = OPEN ] \
        && ! grep -q '^pr edit\|^pr ready' "$W/gh/calls.log"; then
        ok "merge refuses: $name (check $want: $(field .reason))"
    else
        bad "merge refuses: $name — exit $CODE, out: $OUT, err: $ERR, pr merge calls: $(merge_calls)"
    fi
}

# ---------------------------------------------------------------------------------------------------------------------
echo "== review-check"
new_world
OTHER="$(printf 'f%.0s' {1..40})"
rc() {
    CODE=0
    OUT="$(cd "$C" && bash "$AQ" review-check "$@" 2>"$W/err")" || CODE=$?
    ERR="$(cat "$W/err")"
}
expect_rc() {
    local name="$1" code="$2" out="$3"
    if [ "$CODE" = "$code" ] && [ "$OUT" = "$out" ]; then ok "review-check: $name (exit $code${ERR:+, stderr: $(tr '\n' ' ' <<<"$ERR")})"
    else bad "review-check: $name — exit $CODE (want $code), out '$OUT' (want '$out'), err: $ERR"; fi
}
review "$W/r.json" approve "$B" '[{"severity":"minor","file":"app.txt","line":15,"summary":"wording"}]'
rc "$W/r.json" "$B" "$N"; expect_rc "valid approve (minor finding)" 0 approve
review "$W/r.json" changes "$B" '[{"severity":"major","file":"app.txt","line":15,"summary":"wrong value"}]'
rc "$W/r.json" "$B" "$N"; expect_rc "changes" 0 changes
review "$W/r.json" head-mismatch "$B" '[]' "{\"head\":\"$OTHER\"}"
rc "$W/r.json" "$B" "$N"; expect_rc "head-mismatch" 0 "head-mismatch $OTHER"
review "$W/r.json" approve "$OTHER"
rc "$W/r.json" "$B" "$N"; expect_rc "foreign SHA" 4 ""
review "$W/r.json" approve "${B:0:12}"
rc "$W/r.json" "$B" "$N"; expect_rc "short SHA" 4 ""
review "$W/r.json" lgtm "$B"
rc "$W/r.json" "$B" "$N"; expect_rc "bad verdict" 4 ""
printf '{"issue": 42, "verdict": "approve",' >"$W/r.json"
rc "$W/r.json" "$B" "$N"; expect_rc "malformed JSON" 4 ""
review "$W/r.json" approve "$B" '[{"severity":"major","file":"app.txt","line":15,"summary":"bug"}]'
rc "$W/r.json" "$B" "$N"; expect_rc "approve with a major finding" 4 ""
review "$W/r.json" changes "$B" '[]'
rc "$W/r.json" "$B" "$N"; expect_rc "changes without findings" 4 ""
review "$W/r.json" head-mismatch "$B"
rc "$W/r.json" "$B" "$N"; expect_rc "head-mismatch without head" 4 ""
review "$W/r.json" approve "$B" '[{"severity":"blocker","file":"app.txt","line":0,"summary":""}]'
rc "$W/r.json" "$B" "$N"; expect_rc "bad finding fields" 4 ""
review "$W/r.json" approve "$B"
rc "$W/r.json" "$B" 43; expect_rc "another issue" 4 ""
rc "$W/r.json" "$B"; expect_rc "issue not given: any issue" 0 approve
printf '%s\n%s\n' "$(cat "$W/r.json")" "$(cat "$W/r.json")" >"$W/r2.json"
rc "$W/r2.json" "$B" "$N"; expect_rc "two JSON values" 4 ""
rc "$W/missing.json" "$B" "$N"; expect_rc "no file" 3 ""
rc "$W/r.json" "${B:0:12}" "$N"; expect_rc "bad expected SHA argument" 1 ""
# Finding 6 of round 1: a failing jq or an unreadable file is an error of the command (exit 1), not an invalid review.
review "$W/r.json" approve "$B"
fail_jq "$W/r.json"
rc "$W/r.json" "$B" "$N"; expect_rc "a failing jq is an error, not an invalid file" 1 ""
rm -f "$T/bin/jq"
chmod 000 "$W/r.json"
rc "$W/r.json" "$B" "$N"; expect_rc "an unreadable file is an error, not an invalid file" 1 ""
chmod 644 "$W/r.json"
rc "$W/r.json" "$B" "$N"; expect_rc "the same file readable again: approve" 0 approve

# ---------------------------------------------------------------------------------------------------------------------
echo "== test-result"
tr_run() {
    CODE=0
    OUT="$(cd "$C" && bash "$AQ" test-result "$@" 2>"$W/err")" || CODE=$?
    ERR="$(cat "$W/err")"
}
tr_run "$B"
check "test-result: no runs → exit 4" [ "$CODE" = 4 -a -z "$OUT" ]
record "$B" --compact 0
record "$B" "--compact --filter=Foo" 0
record "$B" --compact 1
tr_run "$B"
check "test-result: a full green run survives later filtered and failed runs (3 files)" \
    [ "$CODE" = 0 -a "$(jq -r '.full and .green' <<<"$OUT")" = true -a "$(find "$RESULTS/$B" -name '*.json' | wc -l)" = 3 ]
check "test-result: summaries from the writer" \
    [ "$(jq -r '[.steps[].summary] | join(" | ")' <<<"$OUT")" = "tests 2, pass 2, fail 0 | Tests: 3 passed (5 assertions)" ]
check "test-result: the writer's format is version 3" [ "$(jq -r .version <<<"$OUT")" = 3 ]
# #52: the reviewer runs no tests; its review-r<k>.json gives the summary of the implementer's run from test-result
# (the result file and its step summaries, not a run of its own) in `tests` — review-check takes it, and so does the
# path of that file alone; a merge with such a review is checked in «merge: success» below (`review` writes a text).
TR_SUMMARY="$(jq -r '"test-result \(.sha): \(.file) — " + ([.steps[].summary] | join(" | "))' <<<"$OUT")"
TR_FILE="$(jq -r .file <<<"$OUT")"
check "test-result: the summary names the result file of the run (#52)" [ -f "$TR_FILE" ]
review "$W/r.json" approve "$B" '[]' "$(jq -nc --arg t "$TR_SUMMARY" '{tests: $t}')"
rc "$W/r.json" "$B" "$N"; expect_rc "tests is the summary of test-result, not of the reviewer's run (#52)" 0 approve
review "$W/r.json" changes "$B" "[{\"severity\":\"critical\",\"file\":null,\"line\":null,\"summary\":\"нет прогона тестов на $B\"}]" \
    "$(jq -nc --arg t "test-result $B: exit 4 — нет прогона тестов на $B" '{tests: $t}')"
rc "$W/r.json" "$B" "$N"; expect_rc "no full green run: a critical finding without file and line, changes (#52)" 0 changes
# test-result failed twice for the reviewer: its «test-result error: …» is a valid file (the coordinator reads
# test-result itself, then the reviewer replaces that summary in both files — SKILL step 4).
review "$W/r.json" approve "$B" '[]' '{"tests": "test-result error: exit 1: [agent-queue] ERROR: cannot read the cache"}'
rc "$W/r.json" "$B" "$N"; expect_rc "a summary «test-result error: …» is a valid file, its verdict as written (#52)" 0 approve
review "$W/r.json" approve "$B" '[]' "$(jq -nc --arg t "$TR_FILE" '{tests: $t}')"
rc "$W/r.json" "$B" "$N"; expect_rc "tests is the path of the result file from test-result (#52)" 0 approve
# Version 1 called a run with a narrowed JS collection full: such a file does not count.
mkdir -p "$RESULTS/$M0"
jq -n --arg sha "$M0" '{version: 1, sha: $sha, filtered: false, clean: true, full: true, green: true, exit: 0,
    js: {files: 1, ran: true, exit: 0, summary: "tests 1, pass 1, fail 0"}, php: {ran: true, exit: 0, summary: "Tests: 1 passed"},
    finished_at: "2026-10-21T00:00:00Z"}' >"$RESULTS/$M0/old.json"
tr_run "$M0"
check "test-result: a full green file of format version 1 does not count (exit $CODE: $(tr '\n' ' ' <<<"$ERR"))" \
    [ "$CODE" = 4 -a -z "$OUT" -a "$(grep -c 'format version 1' <<<"$ERR")" = 1 ]
# Format 2: what the project copies of the recorder made before format 3 still write.
record_v2 "$M0"
tr_run "$M0"
check "test-result: a full green file of format version 2 counts (exit $CODE)" [ "$CODE" = 0 -a "$(jq -r .version <<<"$OUT")" = 2 ]
fail_jq "$RESULTS/$B/" '*.json'
tr_run "$B"
rm -f "$T/bin/jq"
check "test-result: a failing jq is an error (exit $CODE), not «no run»" [ "$CODE" = 1 -a -z "$OUT" ]

# ---------------------------------------------------------------------------------------------------------------------
echo "== self-check: the points of the task and the check of a self-check file (#54)"
new_world
self_check "$N"
check "self-check <issue>: exit 0, the points of «Готово, когда» in order, nothing met yet, no picture (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -c "[.issue, .sha, .section, [.points[].text], [.points[].met], .picture]" <<<"$OUT")" = "[42,null,\"Готово, когда\",[\"Строка 15 изменена веткой задачи\",\"В журнале изменений есть запись задачи 42 (тест)\"],[null,null],null]" ]'
check "self-check <issue>: the points come from the thread of the issue (gh issue view with author, body and comments)" \
    grep -q "^issue view $N -R acme/shop --json author,body,comments" "$W/gh/calls.log"
# A task of an MVP plan: its points are «Критерии приёмки» (enqueue-plan writes them from `acceptance`).
printf '<!-- agent-queue:mvp-task mvp=5 key=a stage=1 -->\nMVP: #5\n\n## Что сделать\n\nФорма.\n\n## Критерии приёмки\n\n- Тест: форма сохраняет имя\n- Тест: пустое имя —\n  ошибка под полем\n\n## Пакеты\n\nНовых пакетов задача не ставит.\n' >"$W/gh/issue-body.md"
self_check "$N"
check "self-check of a task of an MVP plan: «Критерии приёмки», a point over two lines kept as its two lines (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -r .section <<<"$OUT")" = "Критерии приёмки" ] && [ "$(jq -r ".points[0].text" <<<"$OUT")" = "Тест: форма сохраняет имя" ] && [ "$(jq -r ".points[1].text" <<<"$OUT")" = "$(printf "Тест: пустое имя —\nошибка под полем")" ] && [ "$(jq ".points | length" <<<"$OUT")" = 2 ]'
# A task with neither section stops before any work: exit 4, nothing on stdout.
printf '## Запрос пользователя\n\n> Поменять строку 15.\n\n## Не делаем\n\n- Другие строки\n' >"$W/gh/issue-body.md"
self_check "$N"
check "self-check of a task without «Готово, когда» and «Критерии приёмки»: exit 4, nothing on stdout, the owner asked to add one (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ -z "$OUT" ] && contains "$ERR" "has no points to check" && contains "$ERR" "nothing of the task is done before that"'
printf '## Готово, когда\n\nПока без пунктов.\n' >"$W/gh/issue-body.md"
self_check "$N"
check "self-check of a task whose «Готово, когда» has no list: exit 4 (exit $CODE)" [ "$CODE" = 4 -a -z "$OUT" ]
# The owner adds the points in a comment; a comment of someone else and a 🤖 comment count for nothing.
comment "$(printf '## Готово, когда\n\n- Пункт чужого\n')" stranger
comment "$(printf '🤖 Цитата:\n\n## Готово, когда\n\n- Пункт агента\n')"
self_check "$N"
check "a «Готово, когда» of another author or of a 🤖 comment is no point (exit $CODE)" [ "$CODE" = 4 ]
comment "$(printf 'Добавил пункты.\n\n## Готово, когда\n\n1. Первый пункт\n2. [x] Второй пункт\n')"
self_check "$N"
check "the owner's comment with «Готово, когда»: its numbered points, a checkbox dropped (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -c "[.points[].text]" <<<"$OUT")" = "[\"Первый пункт\",\"Второй пункт\"]" ]'
self_check abc
check "self-check of a bad issue number: an error (exit $CODE)" [ "$CODE" = 1 -a -z "$OUT" ]
# The simple format (the owner's decision of 30.11.2026, #54): what it holds is read; anything else is refused with the
# section and the line — exit 4, nothing on stdout, «cannot be read for sure» and the reason on stderr — never guessed.
# refused <name> <reason>: the last self_check refused the thread for the reason.
refused() {
    # shellcheck disable=SC2034 # read by the check below (eval)
    SAID="$2"
    check "$1: exit 4, nothing on stdout, the reason «$2» named — never points guessed (exit $CODE: $(head -n 2 <<<"$ERR" | tr '\n' ' '))" \
        eval '[ "$CODE" = 4 ] && [ -z "$OUT" ] && contains "$ERR" "cannot be read for sure" && contains "$ERR" "$SAID"'
}
# A task as the entry rule writes it, with invented content, shaped like #54 itself: numbered «Что сделать» with bold
# and inline code, long points of «Готово, когда» with inline code, the picture section with a paragraph and its list.
printf '%s\n' '## Запрос пользователя' '' '> Сделать отчёт по складу.' '' '## Решения пользователя' '' '- Отчёт строит одна сессия: `report build` и **проверка**.' \
    '' '## Что сделать' '' '1. **Отчёт.** Команда `report build --day` пишет файл; раздел `## Готово, когда` задачи — пункты.' '2. Справка `report --help` — под новый порядок.' \
    '' '## Не делаем' '' '- Отчёт по кассе.' '' '## Готово, когда' '' '- Команда `report build` пишет отчёт за день (тест `ReportTest::day`).' \
    '- Отчёт без строк печатает «пусто»: проверено' '  тестом `ReportTest::empty` и вручную.' '- Справка `report --help` называет `--day`.' '' \
    '## Утверждённая картина' '' 'Утверждена владельцем 01.12.2026.' '' '- Ссылка: https://share.example.invalid/a/rep0001' '- id: rep0001' \
    '- Срок: 2027-01-01T00:00:00.000Z' '- Показывает для этой задачи: раздел «Отчёт» — экран «День» в состояниях «пусто» и «есть строки».' >"$W/gh/issue-body.md"
echo '[]' >"$W/gh/issue-comments.json"
self_check "$N"
check "a task shaped like #54 (invented content): its three points, a wrapped point as its two lines, the picture in force (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq ".points | length" <<<"$OUT")" = 3 ] && [ "$(jq -r ".points[1].text" <<<"$OUT")" = "$(printf "Отчёт без строк печатает «пусто»: проверено\nтестом \`ReportTest::empty\` и вручную.")" ] && [ "$(jq -r ".picture.id" <<<"$OUT")" = rep0001 ]'
printf '## Готово, когда\n\n- Пункт\n  продолжение без пустой строки\n    - вложенный пункт\n\n* второй\n+ [ ] третий\n1) четвёртый\n' >"$W/gh/issue-body.md"
self_check "$N"
same '["Пункт\nпродолжение без пустой строки\n- вложенный пункт","второй","третий","четвёртый"]' "$(jq -c '[.points[].text]' <<<"$OUT" 2>&1)" \
    "the list forms of the format: continuation and nested lines of a point, blank lines between points, -, *, +, 1), a checkbox dropped"
# Former findings of reviews 1-3, now refusals. Each body: <body>|<reason>|<name>.
for case in '## Что сделать\n\nПример для другой задачи:\n\n```markdown\n## Готово, когда\n\n- Пункт из примера\n```\n\n## Готово, когда\n\n- Пункт|is inside a code block|a heading of the task inside a code block elsewhere in the body (R1-1)' \
    'Заметка.\n<!--\n## Готово, когда\n\n- Скрытый пункт\n-->\n\n## Готово, когда\n\n- Пункт|is inside an HTML comment|a heading of the task in an HTML comment (R1-1)' \
    '  ## Готово, когда\n\n- Пункт|is not a line «## <title>» at the start of the line|a heading indented by 2 spaces (R1-1)' \
    '    ## Готово, когда\n\n- Пункт|is not a line «## <title>» at the start of the line|a heading indented by 4 spaces' \
    '### Готово, когда\n\n- Пункт|is not a line «## <title>» at the start of the line|a heading of level 3' \
    '- ## Готово, когда\n\n- Пункт|is not a line «## <title>» at the start of the line|a heading in a list item' \
    'Готово, когда\n-------------\n\n- Пункт|is underlined on the next line|a heading underlined on the next line' \
    '## Готово, когда\n\n   - Пункт с отступом|text that is not a point|a point indented after a blank line (R1-1)' \
    '## Готово, когда\n\n- Пункт\n\nПримечание после списка.|text that is not a point|a paragraph after the list' \
    '## Готово, когда\n\n- Нужен отчёт\n  ```text\n  пример\n- Нужны тесты|a code block|an unclosed fence inside a point (R3-5)' \
    '## Готово, когда\n\n- Команда печатает ровно:\n  ```\n  state: loading\n  ```\n- Второй пункт|a code block|a fenced block under a point (R2-5, R3-7)' \
    '## Готово, когда\n\n- Команда печатает ровно\n\n```\nпервая\n\nвторая\n```|a code block|a fenced block after the list (R3-7)' \
    '## Готово, когда\n\n- Отчёт готов <!-- проверить вручную -->\n- Второй|HTML (a tag or a comment)|an HTML comment after the text of a point (R3-5)' \
    '<div>\n## Готово, когда\n\n- Пункт|is inside HTML|a <div> line right above the heading «Готово, когда» (R2)' \
    'Текст.\n\n<img src="x.png">\n## Готово, когда\n\n- Пункт|is inside HTML|a lone tag after a blank line right above the heading (R2)' \
    'Текст.\n<b>Важно</b>: пункты ниже.\n## Готово, когда\n\n- Пункт|is inside HTML|a line starting with a tag right above the heading (R2)' \
    '## Готово, когда\n\n<details>\n- Пункт в HTML\n</details>\n\n- Пункт|HTML (a tag or a comment)|an HTML block inside the section (R2)' \
    '## Готово, когда\n\n> - Пункт в цитате|a quote|a point in a quote'; do
    IFS='|' read -r body said name <<<"$case"
    printf '%b\n' "$body" >"$W/gh/issue-body.md"
    self_check "$N"
    refused "$name" "$said"
done
printf '%b\n' '## Готово, когда\n\n- Нужен отчёт\n  ```text\n  пример\n- Нужны тесты' >"$W/gh/issue-body.md"
self_check "$N"
check "a refusal names the section and its line in the body (R3-5)" contains "$ERR" "the issue body, section «Готово, когда», line 4: «\`\`\`text» — a code block"
printf '<div>Заметка</div>\n\n## Готово, когда\n\n- Пункт\n' >"$W/gh/issue-body.md"
self_check "$N"
check "HTML with a blank line before the heading, outside the section: read as usual (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -c "[.points[].text]" <<<"$OUT")" = "[\"Пункт\"]" ]'
# A newer section in a form outside the format makes the whole thread refused, whatever an older one says.
printf '%s' "$TASK_BODY" >"$W/gh/issue-body.md"
comment "$(printf 'Уточняю:\n\n### Готово, когда\n\n- Другой пункт\n')"
self_check "$N"
refused "a newer «Готово, когда» of level 3 in a comment of the owner" "is not a line «## <title>» at the start of the line"
echo '[]' >"$W/gh/issue-comments.json"
# Bodies of enqueue-plan: the marker of the first line is outside the sections, inline code is text; a criterion that is
# HTML is refused (R3-5).
eval "$(sed -n "/^PLAN_JQ='/,/^'\$/p" "$KIT/lib/queue.sh")"
# plan_body <acceptance...>: the body enqueue-plan writes for a task of MVP #5 with these criteria.
plan_body() { jq -rn --args "$PLAN_JQ"'{key: "tpl", stage: 1, what: "Шаблон письма.", acceptance: $ARGS.positional} | task_body(5; []; null)' "$@"; }
plan_body 'Шаблон выводит `<!-- marker` буквально' 'Тест: письмо уходит' >"$W/gh/issue-body.md"
self_check "$N"
same '"Критерии приёмки" ["Шаблон выводит `<!-- marker` буквально","Тест: письмо уходит"]' "$(jq -c '.section, [.points[].text]' <<<"$OUT" 2>&1 | paste -sd ' ')" \
    "a criterion of enqueue-plan with «<!-- marker» in inline code: both criteria, the literal code kept"
plan_body 'Шаблон выводит `<!-- marker -->` буквально' 'Тест: письмо уходит' >"$W/gh/issue-body.md"
self_check "$N"
same '["Шаблон выводит `<!-- marker -->` буквально","Тест: письмо уходит"]' "$(jq -c '[.points[].text]' <<<"$OUT" 2>&1)" \
    "a closed «<!-- marker -->» in inline code stays in the criterion, character for character"
plan_body '<!-- заметка -->' 'Тест: письмо уходит' >"$W/gh/issue-body.md"
self_check "$N"
refused "a criterion of enqueue-plan that is an HTML comment (R3-5)" "HTML (a tag or a comment)"
# A jq that fails on the question «has the task points?» or on the summary of the run is an error, never «no points» or
# a passed check.
printf '%s' "$TASK_BODY" >"$W/gh/issue-body.md"
echo '[]' >"$W/gh/issue-comments.json"
fail_jq_program '*has_points'
self_check "$N"
rm -f "$T/bin/jq"
check "a failing jq on «has the task points?»: exit 1, nothing on stdout — never exit 4 «no points» (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && not contains "$ERR" "has no points"'

# The file: checked against the task now and the recorded run of its SHA; the section of the PR body printed.
new_world
selfcheck "$W/sc.json" "$B"
self_check "$N" "$W/sc.json"
check "self-check <issue> <file> without a full green run of its SHA: exit 4, the run named (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ -z "$OUT" ] && contains "$ERR" "no full green make test" && contains "$ERR" "the self-check comes after the full tests of the same commit"'
record "$B" --compact 0
self_check "$N" "$W/sc.json"
WANT_SECTION="$(printf '## Самопроверка\n\n```text\nЗадача #42, коммит %s, пункты «Готово, когда»: 2 из 2\n✓ Строка 15 изменена веткой задачи\n  тест AppTest::line_15\n✓ В журнале изменений есть запись задачи 42 (тест)\n  тест AppTest::line_15\n\nПолный прогон: js: tests 2, pass 2, fail 0; php: Tests: 3 passed (5 assertions) на %s\n```' "${B:0:7}" "${B:0:7}")"
check "self-check <issue> <file>: exit 0 and the section «Самопроверка» in the approved format — the task, the commit, k of k points, each «✓ point» with how it was checked, the full run (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$WANT_SECTION" ]'
[ "$OUT" = "$WANT_SECTION" ] || printf '    got:\n%s\n    want:\n%s\n' "$OUT" "$WANT_SECTION"
jq '.points[0].met = false | .points[0].evidence = "не получилось"' "$W/sc.json" >"$W/sc2.json"
self_check "$N" "$W/sc2.json"
check "a point not met: exit 4, the point named — the agent blocks the task with a question (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ -z "$OUT" ] && contains "$ERR" "points[0]: not met (met must be true) — a point not met or not checkable blocks the task"'
jq '.points[1].evidence = ""' "$W/sc.json" >"$W/sc2.json"
self_check "$N" "$W/sc2.json"
check "a point without evidence: exit 4 (exit $CODE)" eval '[ "$CODE" = 4 ] && contains "$ERR" "points[1]: no evidence"'
jq '.sha = "abc"' "$W/sc.json" >"$W/sc2.json"
self_check "$N" "$W/sc2.json"
check "a short SHA: exit 4 (exit $CODE)" eval '[ "$CODE" = 4 ] && contains "$ERR" "sha: the full 40-hex SHA"'
fail_jq_program '*"\(.name): \(.summary)"*'
self_check "$N" "$W/sc.json"
rm -f "$T/bin/jq"
check "a failing jq on the summary of the run: exit 1, no section printed (exit $CODE)" [ "$CODE" = 1 -a -z "$OUT" ]
jq '.points[0].text = "Строка 15 изменена  веткой задачи"' "$W/sc.json" >"$W/sc2.json"
self_check "$N" "$W/sc2.json"
check "a point whose text differs in its blanks only: exit 4 — texts compare character for character (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && contains "$ERR" "points[0]: the text is not point 1 of the task, character for character"'
self_check "$N" "$W/missing.json"
check "a self-check file that does not exist: an error (exit $CODE)" [ "$CODE" = 1 -a -z "$OUT" ]
# self-check reads the file once, into its snapshot in TMPDIR (review round 1 of ba46118, finding 11): jq fails on that.
mkdir -p "$W/sc-tmp"
fail_jq "$W/sc-tmp/" '*'
TMPDIR="$W/sc-tmp" self_check "$N" "$W/sc.json"
rm -f "$T/bin/jq"
check "a failing jq on the file: an error (exit $CODE), not «invalid»" [ "$CODE" = 1 -a -z "$OUT" ]
export FAKE_GH_FAIL="issue view"
self_check "$N"
unset FAKE_GH_FAIL
check "a failing gh: an error (exit $CODE), never «no points»" [ "$CODE" = 1 -a -z "$OUT" ]

# ---------------------------------------------------------------------------------------------------------------------
echo "== merge: refusals"
# Every refusal world is the success setup of the fast path with one thing wrong.
ready_world() {
    new_world
    lock "$OWNER_ID"
    record "$B" --compact 0
    selfcheck "$W/self-check.json" "$B"
    pr_body "$W/self-check.json"
}

ready_world; lock ""
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "lock is free" lock "$M0"
ready_world; lock "orca:other"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "lock held by another coordinator" lock "$M0"
check "merge: a foreign lock stays as it is" [ "$(cat "$C/.git/agent-merge.lock")" = orca:other ]

ready_world
merge "$OWNER_ID" "$N" "$M0" "$W/self-check.json" "$W/body.md"; expect_refused "tested SHA is not origin/<branch>" branch "$M0"

ready_world
(cd "$W/seed" && git checkout -q "$BASE" && echo more >>other.txt && git commit -qam M1 && git push -q origin "$BASE")
M1="$(origin_master)"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "outdated base" base "$M1"

# The self-check (rule v10, #54): of this task at the tested SHA, every point of the task now met and with evidence, the
# same list in the PR body.
ready_world; rm -f "$W/self-check.json"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "no self-check file" self-check "$M0"
check "merge: no review file is asked for (#54)" not grep -q 'review' <<<"$(field .reason)"
ready_world; selfcheck "$W/self-check.json" "$B" '.issue = 43'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a self-check of another issue" self-check "$M0"
ready_world; selfcheck "$W/self-check.json" "$B" '.points[1].met = false'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a point not met" self-check "$M0"
check "merge: the refusal names the point not met ($(field .reason))" grep -q 'points\[1\]: not met' <<<"$(field .reason)"
ready_world; selfcheck "$W/self-check.json" "$B" 'del(.points[1])'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a point of the task left out" self-check "$M0"
ready_world; selfcheck "$W/self-check.json" "$B" '.points[0].text = "Строка 15 изменена"'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a point reworded" self-check "$M0"
ready_world; selfcheck "$W/self-check.json" "$B" '.points |= reverse'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the points in another order" self-check "$M0"
ready_world; selfcheck "$W/self-check.json" "$B" '.points[0].evidence = "  "'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a point without evidence" self-check "$M0"
ready_world; selfcheck "$W/self-check.json" "$B" '.points += [{text: "Лишний пункт", met: true, evidence: "тест X"}]'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a point the task does not have" self-check "$M0"
ready_world; selfcheck "$W/self-check.json" "$B" '.section = "Критерии приёмки"'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "another section of the task" self-check "$M0"
ready_world; printf '{"issue": 42, "sha":' >"$W/self-check.json"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a self-check file that is not JSON" self-check "$M0"
# The owner changes the points after the self-check: the self-check is of the task as it was.
ready_world
sed -i 's/^- В журнале изменений есть запись задачи 42 (тест)$/&\n- Строка 16 не тронута/' "$W/gh/issue-body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a point added to the task after the self-check" self-check "$M0"
ready_world
comment "$(printf 'Уточняю.\n\n## Готово, когда\n\n- Строка 15 изменена веткой задачи\n')"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a newer «Готово, когда» of the owner's comment replaces the body's" self-check "$M0"
# The PR body holds the list of the file.
ready_world; printf '## Зачем\n\nПроверка.\n\nCloses #%s\n' "$N" >"$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a PR body without the section «Самопроверка»" self-check "$M0"
ready_world; sed -i 's/тест AppTest::line_15/тест AppTest::other/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the list in the PR body differs from the file (evidence)" self-check "$M0"
check "merge: the refusal names the line that differs ($(field .reason))" grep -q 'тест AppTest::other' <<<"$(field .reason)"
ready_world; sed -i '/^✓ В журнале/,+1d' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a point missing from the list in the PR body" self-check "$M0"
ready_world; awk '{ print } /^Closes/ { print "" }' "$W/body.md" >"$W/b.tmp"; grep -A 12 '^## Самопроверка' "$W/body.md" >>"$W/b.tmp"; mv "$W/b.tmp" "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "two sections «Самопроверка» in the PR body" self-check "$M0"
ready_world; sed -i 's/^✓ Строка 15/✗ Строка 15/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a point marked not met in the PR body" self-check "$M0"
# The section must be seen (review 1 of #54): not in an HTML comment, not inside another code block, one block, no
# other list item in it or beside it.
ready_world; awk '/^## Самопроверка$/ { print "<!--" } { print } /^Closes/ { print "-->" }' "$W/body.md" >"$W/b.tmp"; mv "$W/b.tmp" "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the section «Самопроверка» hidden in an HTML comment" self-check "$M0"
check "merge: the refusal says the heading is inside an HTML comment ($(field .reason))" contains "$(field .reason)" "is inside an HTML comment"
ready_world; { echo '## Зачем'; echo; echo '`````md'; sed -n '/^## Самопроверка$/,$p' "$W/body.md"; echo '`````'; } >"$W/b.tmp"; mv "$W/b.tmp" "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the section «Самопроверка» inside another code block" self-check "$M0"
ready_world; sed -i 's/^  тест AppTest::line_15$/&\n- лишний пункт другого вида/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "an extra line «- …» inside the block of the list" self-check "$M0"
ready_world; sed -i 's/^Closes #/- ✓ ещё пункт вне списка\n&/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a point beside the block of the list" self-check "$M0"
ready_world; sed -i 's/^Closes #/<!-- hidden -->\n&/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "an HTML comment in the section" self-check "$M0"
# Review 2 of #54: an HTML comment in the code block of the list is its text, not a comment; a heading in an HTML block
# is no heading.
ready_world; selfcheck "$W/self-check.json" "$B" '.points[0].evidence = "проверил, что в теле первой строкой стоит `<!-- agent-queue:mvp-task … -->`"'
pr_body "$W/self-check.json"
check "the PR list holds the evidence with its literal «<!-- … -->»" grep -qF '  проверил, что в теле первой строкой стоит `<!-- agent-queue:mvp-task … -->`' "$W/body.md"
export FAKE_GH_AUTOCLOSE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: the exact section of self-check with «<!-- … -->» in its evidence → merged (exit $CODE: $(field .outcome) $(field .reason))" [ "$CODE" = 0 -a "$(field .outcome)" = merged ]
unset FAKE_GH_AUTOCLOSE
ready_world; sed -i 's/^## Самопроверка$/<div>\n&/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the heading «Самопроверка» swallowed by an HTML block (<div> right above it)" self-check "$M0"
check "merge: the refusal says the heading is inside HTML ($(field .reason))" contains "$(field .reason)" "is inside HTML"
# R3-8: a heading «Самопроверка» hidden in an HTML comment of a list item — not at the top level, refused.
ready_world; sed -i 's/^## Самопроверка$/- <!--\n  ## Самопроверка <!-- -->/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the heading «Самопроверка» inside an HTML comment of a list item (R3-8)" self-check "$M0"
check "merge: the refusal names the heading not at the top level ($(field .reason))" contains "$(field .reason)" "it is the line «## Самопроверка» at the start of the line"
ready_world; sed -i 's/^## Самопроверка$/- ## Самопроверка -->/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the heading «Самопроверка» in a list item with «-->» on its line (R3-8)" self-check "$M0"
ready_world; sed -i 's/^## Самопроверка$/  ## Самопроверка/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the heading «Самопроверка» indented" self-check "$M0"
ready_world; sed -i 's/^## Самопроверка$/> ## Самопроверка/' "$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the heading «Самопроверка» in a quote" self-check "$M0"

ready_world; rm -rf "${RESULTS:?}/$B"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "no test result" tests "$M0"
ready_world; rm -rf "${RESULTS:?}/$B"; record "$B" "--compact --filter=Foo" 0
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "only a filtered run" tests "$M0"
ready_world; rm -rf "${RESULTS:?}/$B"; record "$B" --compact 0 dirty
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "only a dirty run" tests "$M0"
ready_world; rm -rf "${RESULTS:?}/$B"; record "$B" --compact 1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "only a failed run" tests "$M0"

# rebase <master change> <branch change on top of the new master>: master gets commit M1 (the first command, run in
# the seed on master), the branch is rebuilt on it as T (the second, on a branch from M1) and force-pushed; T has a
# full green run, the self-check stays the one of B. Sets M1 and TS.
rebase() {
    (cd "$W/seed" && git checkout -q "$BASE" && eval "$1" && git commit -qam M1 && git push -q origin "$BASE")
    M1="$(origin_master)"
    (cd "$W/seed" && git checkout -q -B "$BR" "$M1" && eval "$2" && git commit -qam "feat: issue 42" && git push -qf origin "$BR")
    TS="$(git -C "$W/seed" rev-parse "$BR")"
    record "$TS" --compact 0
}
# After a rebase the self-check of the old SHA is refused, however the change looks: the full run and the self-check of
# the new commit decide (there is no review of a conflict resolution any more).
ready_world
rebase "echo more >>other.txt" \
    "sed -i 's/^line 15\$/line 15 changed by the branch/' app.txt && printf '# Changelog\n\n- issue 42 entry\n- old entry\n' >docs/changelog.md"
merge "$OWNER_ID" "$N" "$TS" "$W/self-check.json" "$W/body.md"; expect_refused "a clean rebase with the self-check of the old SHA" self-check "$M1"
check "merge: the refusal says to run the tests and the self-check again ($(field .reason))" \
    grep -q "is not the tested SHA $TS: after a new commit or a rebase run the full tests and the self-check again" <<<"$(field .reason)"
ready_world
rebase "echo more >>other.txt" \
    "sed -i 's/^line 15\$/line 15 changed differently/' app.txt && printf '# Changelog\n\n- issue 42 entry\n- old entry\n' >docs/changelog.md"
merge "$OWNER_ID" "$N" "$TS" "$W/self-check.json" "$W/body.md"; expect_refused "a rebase that changed app.txt, the self-check of the old SHA" self-check "$M1"
selfcheck "$W/self-check.json" "$TS"
merge "$OWNER_ID" "$N" "$TS" "$W/self-check.json" "$W/body.md"; expect_refused "the self-check of the new SHA, but the PR body lists the old commit" self-check "$M1"

ready_world
export FAKE_GH_FAIL="pr list"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
unset FAKE_GH_FAIL
check "merge: a gh failure with gh's exit 4 exits 1, not «refused» (exit $CODE)" [ "$CODE" = 1 -a -z "$OUT" -a "$(merge_calls)" = 0 ]

# Finding 6 of round 1 in merge: a failing jq on the self-check file is an error, nothing merged. merge reads the file
# once, into its snapshot in TMPDIR (finding 8 of review round 1 of the new count): jq fails on that.
ready_world
mkdir -p "$W/tmp"
fail_jq "$W/tmp/" '*'
TMPDIR="$W/tmp" merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
rm -f "$T/bin/jq"
check "merge: a failing jq on the self-check file exits 1, not «refused self-check» (exit $CODE)" \
    [ "$CODE" = 1 -a -z "$OUT" -a "$(merge_calls)" = 0 -a "$(origin_master)" = "$M0" ]

# The approved picture in force (rule v8): the comparison names its section whole — link, id and what it shows for the
# task —, and merge compares it with the section the task has now.
# picture_world <section...>: a ready world whose task has the picture section(s) (picture_section) in its body.
picture_world() {
    new_world
    printf '%s\n%s' "$TASK_BODY" "$*" >"$W/gh/issue-body.md"
    lock "$OWNER_ID"
    record "$B" --compact 0
    selfcheck "$W/self-check.json" "$B"
    pr_body "$W/self-check.json"
}
SHOWS="раздел «Задача 42» — экран «Строки» в состояниях «пусто» и «изменено»."
picture_world "$(picture_section pic000001 "$SHOWS")"
check "self-check of a task with a picture: the section in force with its link, id and expiry" \
    eval '[ "$(jq -c "[.picture.heading, .picture.link, .picture.id, .picture.expiry]" "$W/self-check.json.points")" = "[\"Утверждённая картина\",\"https://share.example.invalid/a/pic000001\",\"pic000001\",\"2027-01-01T00:00:00.000Z\"]" ]'
check "the PR section names the comparison with the picture: its link, id and what it shows, and how it was viewed" \
    eval '[ "$(grep -A3 -F "✓ сверено с картиной:" "$W/body.md")" = "$(printf "%s\n" "✓ сверено с картиной: https://share.example.invalid/a/pic000001 (id pic000001)" "  Утверждена владельцем." "  Показывает для этой задачи: $SHOWS" "  просмотр: экран и состояния как на картине")" ]'
export FAKE_GH_AUTOCLOSE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: a task with a picture, the self-check compared with its section → merged (exit $CODE: $(field .outcome))" [ "$CODE" = 0 -a "$(field .outcome)" = merged ]
unset FAKE_GH_AUTOCLOSE
picture_world "$(picture_section pic000001 "$SHOWS")"
selfcheck "$W/self-check.json" "$B" '.picture = null'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a task with a picture, the self-check without the comparison" self-check "$M0"
picture_world "$(picture_section pic000001 "$SHOWS")"
selfcheck "$W/self-check.json" "$B" '.picture.met = false'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the comparison with the picture not met" self-check "$M0"
picture_world "$(picture_section pic000001 "$SHOWS")"
selfcheck "$W/self-check.json" "$B" '.picture.evidence = null'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the comparison with the picture without evidence" self-check "$M0"
# The owner shows the picture again after the self-check: another publication in a comment — the newest counts.
picture_world "$(picture_section pic000001 "$SHOWS")"
comment "$(printf 'Показал заново.\n\n%s' "$(picture_section pic000002 "$SHOWS")")"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the comparison with another publication than the picture in force" self-check "$M0"
check "merge: the refusal names both publications ($(field .reason))" eval 'contains "$(field .reason)" "pic000001" && contains "$(field .reason)" "pic000002"'
selfcheck "$W/self-check.json" "$B"; pr_body "$W/self-check.json"
export FAKE_GH_AUTOCLOSE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: compared again with the new publication → merged (exit $CODE: $(field .outcome))" [ "$CODE" = 0 -a "$(field .outcome)" = merged ]
unset FAKE_GH_AUTOCLOSE
# The same publication, another section, screens or states of it.
picture_world "$(picture_section pic000001 "$SHOWS")"
comment "$(picture_section pic000001 "раздел «Задача 42» — экран «Итоги» в состоянии «пусто».")"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the same publication, another section and screens of it" self-check "$M0"
check "merge: the refusal says it is another section ($(field .reason))" contains "$(field .reason)" "another section, other screens or states"
picture_world "$(picture_section pic000001 "$SHOWS")"
selfcheck "$W/self-check.json" "$B" '.picture.section |= sub("«изменено»"; "«удалено»")'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the comparison names other states than the section" self-check "$M0"
# «без картины» of the owner cancels it: no comparison needed — and one made is no comparison of the task's picture.
picture_world "$(picture_section pic000001 "$SHOWS")"
comment "без картины"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the picture cancelled by «без картины», the self-check still compares with it" self-check "$M0"
selfcheck "$W/self-check.json" "$B"
check "self-check of a task whose picture is cancelled: no picture" [ "$(jq -c .picture "$W/self-check.json")" = null ]
pr_body "$W/self-check.json"
export FAKE_GH_AUTOCLOSE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: a picture cancelled by «без картины», the self-check without the comparison → merged (exit $CODE: $(field .outcome))" [ "$CODE" = 0 -a "$(field .outcome)" = merged ]
unset FAKE_GH_AUTOCLOSE
# A 🤖 comment that quotes «без картины», or one of someone else, cancels nothing; a newer section after the
# cancellation counts again.
picture_world "$(picture_section pic000001 "$SHOWS")"
comment "🤖 Утверждённой картины нет в Orca: … или ответьте «без картины»"
comment "без картины" stranger
selfcheck "$W/self-check.json" "$B"
check "a 🤖 comment or another author's «без картины» cancels nothing" [ "$(jq -r .picture.id "$W/self-check.json")" = pic000001 ]
comment "без картины"
comment "$(picture_section pic000003 "$SHOWS")"
selfcheck "$W/self-check.json" "$B"
check "a section posted after «без картины» is in force again" [ "$(jq -r .picture.id "$W/self-check.json")" = pic000003 ]
# A task of rule v7: «Утверждённый макет», cancelled only by «без макета».
picture_world "$(picture_section mock00001 "экраны «Строки»: пусто и изменено." "" "Утверждённый макет")"
check "a «Утверждённый макет» is the picture of the task, named as a mock-up in the PR" \
    eval '[ "$(jq -r .picture.heading "$W/self-check.json")" = "Утверждённый макет" ] && grep -q "^✓ сверено с макетом: https://share.example.invalid/a/mock00001 (id mock00001)" "$W/body.md"'
comment "без картины"
selfcheck "$W/self-check.json" "$B"
check "«без картины» does not cancel a «Утверждённый макет»" [ "$(jq -r .picture.id "$W/self-check.json")" = mock00001 ]
comment "Без макета."
selfcheck "$W/self-check.json" "$B"
check "«без макета» cancels it" [ "$(jq -c .picture "$W/self-check.json")" = null ]
# Only a comment of just these words cancels (the owner's decision of 30.11.2026): letter case free, blanks around them
# and between them, at most a full stop after them — never a comment that says more, a negation, a quote or code.
picture_world "$(picture_section pic000001 "$SHOWS")"
comment "Без картины не делайте."
comment "> без картины"
comment "Вы предлагали «без картины» — нет, картина остаётся."
comment "Не без картины."
comment "$(printf 'Пример ответа:\n\n```\nбез картины\n```\n')"
selfcheck "$W/self-check.json" "$B"
check "a negation, a quote, a sentence naming «без картины» or one in a code block cancels nothing" [ "$(jq -r .picture.id "$W/self-check.json")" = pic000001 ]
comment "«Без картины», продолжайте"
comment "Делайте без картины."
comment "без картины!"
selfcheck "$W/self-check.json" "$B"
check "«Без картины», продолжайте; «Делайте без картины.»; «без картины!» — more than the words: nothing cancelled" [ "$(jq -r .picture.id "$W/self-check.json")" = pic000001 ]
comment "$(printf '\n  БЕЗ   КАРТИНЫ.  \n')"
selfcheck "$W/self-check.json" "$B"
check "«БЕЗ   КАРТИНЫ.» alone in the comment, blanks around it: cancelled" [ "$(jq -c .picture "$W/self-check.json")" = null ]
picture_world "$(picture_section mock00002 "экраны «Строки»." "" "Утверждённый макет")"
comment "Без макета не надо, делайте по нему."
selfcheck "$W/self-check.json" "$B"
check "«Без макета не надо …» cancels no mock-up" [ "$(jq -r .picture.id "$W/self-check.json")" = mock00002 ]
# Reviews 2 and 3 of #54: an indented code block, a paragraph that goes on after the words on its next line (R3-6: also
# with «2. …», which GitHub shows in the same paragraph), a list item — no comment of just the words: nothing cancelled.
for w in картины макета; do
    if [ "$w" = картины ]; then picture_world "$(picture_section pic000001 "$SHOWS")"; id=pic000001
    else picture_world "$(picture_section mock00003 "экраны «Строки»." "" "Утверждённый макет")"; id=mock00003; fi
    comment "$(printf 'Пример ответа:\n\n    без %s\n' "$w")"
    comment "$(printf 'Без %s\nне начинайте.\n' "$w")"
    comment "$(printf 'Без %s\n2. не начинайте работу\n' "$w")"
    comment "$(printf 'Делайте\n- без %s\n' "$w")"
    comment "$(printf 'Хорошо.\n\nДелайте\nбез %s.\n' "$w")"
    selfcheck "$W/self-check.json" "$B"
    check "«без $w» in an indented code block, followed on its next line («не начинайте», «2. не начинайте работу», R3-6), in a list item or after «Делайте»: nothing cancelled" \
        [ "$(jq -r .picture.id "$W/self-check.json")" = "$id" ]
    comment "без $w"
    selfcheck "$W/self-check.json" "$B"
    check "«без $w» alone: cancelled" [ "$(jq -c .picture "$W/self-check.json")" = null ]
done
# A picture section in a code block or an HTML comment of a later comment: refused, never read as «no newer section».
picture_world "$(picture_section pic000001 "$SHOWS")"
comment "$(printf 'Образец:\n\n```\n%s\n```\n' "$(picture_section pic000009 "другое")")"
self_check "$N"
check "a picture section in a code block of a later comment: exit 4, «is inside a code block» (exit $CODE)" eval '[ "$CODE" = 4 ] && contains "$ERR" "the heading «Утверждённая картина» is inside a code block"'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a picture section in a code block of a later comment" self-check "$M0"
picture_world "$(picture_section pic000001 "$SHOWS")"
comment "$(printf 'Скрыто:\n\n<!--\n%s\n-->\n' "$(picture_section pic000008 "другое")")"
self_check "$N"
check "a picture section in an HTML comment of a later comment: exit 4, «is inside an HTML comment» (exit $CODE)" eval '[ "$CODE" = 4 ] && contains "$ERR" "the heading «Утверждённая картина» is inside an HTML comment"'
# The section of the picture compares line for line: the same words on other lines are another section.
picture_world "$(picture_section pic000001 "$SHOWS")"
selfcheck "$W/self-check.json" "$B" '.picture.section |= sub("\n- Ссылка"; " - Ссылка")'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the picture section with its lines joined" self-check "$M0"
check "self-check keeps the picture section line by line" eval '[ "$(jq -r .picture.section "$W/self-check.json.points" | wc -l)" -ge 5 ]'
# Reviews 2 and 3 of #54 (R2-5, R3-7): a code block in the picture section, fenced or indented, and a fenced block under
# a point are refused — merge refuses a self-check made before they came.
picture_world "$(picture_section pic000001 "$SHOWS")"
printf '\nСостояние экрана:\n\n```yaml\nstate: empty\n```\n' >>"$W/gh/issue-body.md"
self_check "$N"
check "a fenced block in the picture section: exit 4, the section and the line named (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && contains "$ERR" "section «Утверждённая картина», line" && contains "$ERR" "a code block: the section of the picture is text without code blocks"'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a fenced block added to the picture section after the self-check" self-check "$M0"
check "merge: the refusal names the code block ($(field .reason))" contains "$(field .reason)" "a code block"
picture_world "$(picture_section pic000001 "$SHOWS")"
printf '\nСостояние экрана:\n\n    state: empty\n' >>"$W/gh/issue-body.md"
self_check "$N"
check "a line indented by 4 after a blank line in the picture section (an indented code block): exit 4 (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && contains "$ERR" "indented by 4 or more right after a blank line"'
ready_world
printf '## Готово, когда\n\n- Команда печатает ровно:\n  ```\n  state: loading\n  ```\n- Второй пункт\n' >"$W/gh/issue-body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a fenced block under a point (R3-7)" self-check "$M0"
check "merge: the refusal names the code block of the point ($(field .reason))" contains "$(field .reason)" "a code block: a point is plain text"

# Review round 1 of #54, finding 5: the picture section names its publication unambiguously — one link, one id, at
# most one expiry, and what it shows for the task. Otherwise self-check refuses it (the owner rewrites it) and merge
# refuses every self-check of it.
# bare_picture <lines...>: a section «Утверждённая картина» with these lines (printf %b each).
bare_picture() { printf '## Утверждённая картина\n\n'; printf '%b\n' "$@"; }
for case in "no id|no line «id: …»|Утверждена владельцем.|- Ссылка: https://share.example.invalid/a/pic000001|- Показывает для этой задачи: $SHOWS" \
    "no link|no line «Ссылка: …»|- id: pic000001|- Показывает для этой задачи: $SHOWS" \
    "an empty id|the line «id:» is empty|- Ссылка: https://share.example.invalid/a/pic000001|- id:|- Показывает для этой задачи: $SHOWS" \
    "two links|2 lines «Ссылка: …», one expected|- Ссылка: https://share.example.invalid/a/pic000001|- Ссылка: https://share.example.invalid/a/pic000002|- id: pic000001|- Показывает для этой задачи: $SHOWS" \
    "no description|no text of what the picture shows for this task|- Ссылка: https://share.example.invalid/a/pic000001|- id: pic000001|- Срок: 2027-01-01T00:00:00.000Z" \
    "an empty section|no line «Ссылка: …»|"; do
    IFS='|' read -r name want rest <<<"$case"
    IFS='|' read -r -a lines <<<"$rest"
    # The world's self-check was made by a complete section; the task now has the incomplete one.
    picture_world "$(picture_section pic000001 "$SHOWS")"
    printf '%s\n%s' "$TASK_BODY" "$(bare_picture "${lines[@]+"${lines[@]}"}")" >"$W/gh/issue-body.md"
    self_check "$N"
    check "self-check of a picture section with $name: exit 4, «$want» (exit $CODE: $(grep -m 1 "section «Утверждённая картина»" <<<"$ERR" | cut -c1-160))" \
        eval '[ "$CODE" = 4 ] && contains "$ERR" "section «Утверждённая картина»: $want"'
    # The skeleton an agent would have filled in anyway: its picture as the section in force, met, with evidence.
    jq --arg sha "$B" --rawfile body "$W/gh/issue-body.md" '.sha = $sha
        | .picture = {heading: "Утверждённая картина", section: ($body | split("## Утверждённая картина\n") | last | sub("^\\n+"; "") | sub("\\n+$"; "")),
            link: null, id: null, expiry: null, met: true, evidence: "просмотр"}' "$W/self-check.json" >"$W/sc-bare.json"
    merge "$OWNER_ID" "$N" "$B" "$W/sc-bare.json" "$W/body.md"; expect_refused "a picture section with $name, a self-check that compares with it" self-check "$M0"
done

# Finding 6: the picture section is compared with its lines as they are — two blanks at the end of a line (a line break
# in Markdown) make another section.
picture_world "$(picture_section pic000001 "$SHOWS")"
sed -i "s/^- Показывает для этой задачи: .*/&  /" "$W/gh/issue-body.md"
self_check "$N"
check "self-check keeps the blanks at the end of a line of the picture section" \
    eval '[ "$CODE" = 0 ] && jq -r .picture.section <<<"$OUT" | grep -qF "$SHOWS  "'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a picture section whose line gained two blanks at its end" self-check "$M0"
check "merge: the refusal says it is another section ($(field .reason))" contains "$(field .reason)" "another section, other screens or states"

# Finding 7: merge reads the task and the PR body again under the merge mutex, right before gh pr merge — a change
# posted while it ran (after its first check, at the same SHA) is refused, nothing merged.
# expect_late_refused <name>: refused by self-check after the PR body was set — nothing merged, master as it was.
expect_late_refused() {
    if [ "$CODE" = 4 ] && [ "$(field .outcome)" = refused ] && [ "$(field .check)" = self-check ] && [ "$(merge_calls)" = 0 ] \
        && [ "$(origin_master)" = "$M0" ] && [ "$(jq -r .state "$W/gh/pr.json")" = OPEN ] && grep -q '^pr ready' "$W/gh/calls.log"; then
        ok "merge refuses at the merge itself: $1 ($(field .reason))"
    else
        bad "merge refuses at the merge itself: $1 — exit $CODE, out: $OUT, err: $ERR, pr merge calls: $(merge_calls)"
    fi
}
picture_world "$(picture_section pic000001 "$SHOWS")"
picture_section pic000002 "$SHOWS" >"$W/late-comment.md"
export FAKE_GH_COMMENT_AT="pr ready" FAKE_GH_COMMENT_FILE="$W/late-comment.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_late_refused "a new picture section posted while merge ran"
check "merge: the refusal says the task changed meanwhile, with the new publication ($(field .reason))" \
    eval 'contains "$(field .reason)" "the task changed while merge ran" && contains "$(field .reason)" "pic000002"'
picture_world "$(picture_section pic000001 "$SHOWS")"
printf 'без картины\n' >"$W/late-comment.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_late_refused "the picture cancelled («без картины») while merge ran"
ready_world
printf '## Готово, когда\n\n- Новый пункт владельца\n' >"$W/late-comment.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_late_refused "the points of the task replaced while merge ran"
unset FAKE_GH_COMMENT_AT FAKE_GH_COMMENT_FILE
ready_world
printf '## Зачем\n\nПроверка.\n\nCloses #%s\n' "$N" >"$W/edited-body.md"
export FAKE_GH_PRBODY_AT="pr ready" FAKE_GH_PRBODY_FILE="$W/edited-body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_late_refused "the section «Самопроверка» edited out of the PR after merge set it"
check "merge: the refusal names the PR section ($(field .reason))" contains "$(field .reason)" "the section «Самопроверка» of PR #7 changed while merge ran"
unset FAKE_GH_PRBODY_AT FAKE_GH_PRBODY_FILE

# Review round 1 of the new count, finding 8: the last check reads the task first and the PR last, both against one
# snapshot of the self-check file. A PR edited while merge reads the task again — after its own edit of the PR — is
# seen; a self-check file replaced after merge read it changes nothing: the snapshot it checked is what the PR states.
ready_world
printf '## Зачем\n\nПроверка.\n\nCloses #%s\n' "$N" >"$W/edited-body.md"
export FAKE_GH_PRBODY_AT="issue view#2" FAKE_GH_PRBODY_FILE="$W/edited-body.md"
: >"$W/gh/calls.log"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_late_refused "the PR edited while merge read the task again (the PR is read last)"
check "merge: read the task, then the PR, in the last check ($(grep -E -- '--json author,body,comments|^pr view' "$W/gh/calls.log" | tail -n 2 | cut -d' ' -f1,2 | paste -sd '|'))" \
    eval '[ "$(grep -E -- "--json author,body,comments|^pr view" "$W/gh/calls.log" | tail -n 2 | cut -d" " -f1,2 | paste -sd "|")" = "issue view|pr view" ]'
unset FAKE_GH_PRBODY_AT FAKE_GH_PRBODY_FILE
ready_world
cp "$W/body.md" "$W/body-a.md"
selfcheck "$W/self-check-b.json" "$B" '.points[0].met = false | .points[0].evidence = "не выполнен: заменён после чтения"'
export FAKE_GH_SCFILE_AT="pr edit" FAKE_GH_SCFILE="$W/self-check.json" FAKE_GH_SCFILE_FROM="$W/self-check-b.json" FAKE_GH_AUTOCLOSE=1
mkdir -p "$W/tmp"
TMPDIR="$W/tmp" merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
unset FAKE_GH_SCFILE_AT FAKE_GH_SCFILE FAKE_GH_SCFILE_FROM FAKE_GH_AUTOCLOSE
check "the self-check file replaced after merge read it: merge checks and states one snapshot — merged with the PR section of the file it read (exit $CODE: $(field .outcome) $(field .reason))" \
    eval '[ "$CODE" = 0 ] && [ "$(field .outcome)" = merged ] && cmp -s "$W/body-a.md" "$W/gh/pr-body.md" && grep -qF "тест AppTest::line_15" "$W/gh/pr-body.md" && not grep -qF "заменён после чтения" "$W/gh/pr-body.md"'
check "… the replaced file was never read: the file now says «not met», the merged PR does not" grep -qF "заменён после чтения" "$W/self-check.json"
check "… merge left no snapshot behind in its temporary directory" eval '[ -d "$W/tmp" ] && [ -z "$(ls -A "$W/tmp")" ]'
# Review round 1 of ba46118, finding 11: self-check <file> checks, reads the SHA of and prints one snapshot of the file —
# a file replaced between its check and the read of the run prints nothing of the replaced one.
ready_world
selfcheck "$W/self-check-b.json" "$B" '.points[0].met = false | .points[0].evidence = "не выполнен: заменён после проверки"'
printf '#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in *"sort_by(.finished_at) | last // empty"*) cp %q %q ;; esac; done\nexec %q "$@"\n' \
    "$W/self-check-b.json" "$W/self-check.json" "$REAL_JQ" >"$T/bin/jq"
chmod +x "$T/bin/jq"
mkdir -p "$W/tmp"
CODE=0
OUT="$(cd "$C" && TMPDIR="$W/tmp" bash "$AQ" self-check "$N" "$W/self-check.json" 2>"$W/err")" || CODE=$?
rm -f "$T/bin/jq"
check "self-check <file>, the file replaced while it read the run of the tests: it prints the section of the file it checked — every point met, nothing of the replaced file (exit $CODE: $(head -c 200 "$W/err"))" \
    eval '[ "$CODE" = 0 ] && grep -qF "тест AppTest::line_15" <<<"$OUT" && not grep -qF "заменён после проверки" <<<"$OUT"'
check "… the file is the replaced one now (the command never read it again), and no snapshot is left behind" \
    eval 'grep -qF "заменён после проверки" "$W/self-check.json" && [ -z "$(ls -A "$W/tmp")" ]'

# Finding 8: the section self-check printed passes merge as it is, also with an evidence of several lines that holds a
# line «## Самопроверка» and a code fence — they are inside its own block; a heading-like line outside it is refused.
ready_world
selfcheck "$W/self-check.json" "$B" '.points[0].evidence = "просмотр: заголовок PR\n## Самопроверка\n```\nвывод команды\n```"'
pr_body "$W/self-check.json"
check "the section self-check printed holds the evidence of several lines inside its block" \
    eval '[ "$(grep -c "Самопроверка" "$W/body.md")" = 2 ] && grep -qxF "## Самопроверка" "$W/body.md"'
export FAKE_GH_AUTOCLOSE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: the self-check's own section with that evidence → merged (exit $CODE: $(field .outcome) $(field .reason))" [ "$CODE" = 0 -a "$(field .outcome)" = merged ]
unset FAKE_GH_AUTOCLOSE
ready_world
selfcheck "$W/self-check.json" "$B" '.points[0].evidence = "просмотр: заголовок PR\n## Самопроверка"'
pr_body "$W/self-check.json"
printf '\n- ## Самопроверка\n' >>"$W/body.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a heading-like «Самопроверка» in a list item outside the section's block" self-check "$M0"


# Findings 4 of round 1 and 1 of round 2: a merge counts only when GitHub shows the PR MERGED into master at the tested
# SHA and origin/master holds it — for a PR merged earlier and for this call's own merge. Otherwise outcome bad-merge,
# exit 5 (something was merged: not «refused»), and the branch, the issue and master stay as they are.
# expect_bad_merge <name> <pr merge calls>
expect_bad_merge() {
    local name="$1" calls="$2"
    if [ "$CODE" = 5 ] && [ "$(field .outcome)" = bad-merge ] && [ "$(field .check)" = merged ] && [ "$(merge_calls)" = "$calls" ] \
        && [ "$(origin_master)" = "$M0" ] && git --git-dir="$W/origin.git" rev-parse -q --verify "refs/heads/$BR" >/dev/null \
        && [ "$(field .branch_deleted)" = false ] && [ "$(cat "$W/gh/issue.state")" = OPEN ] && [ "$(field .issue_closed)" = false ] \
        && ! grep -q '^issue close' "$W/gh/calls.log" && [ ! -s "$W/gh/comments.log" ]; then
        ok "merge: $name → bad-merge, exit 5, branch and issue kept ($(field .reason))"
    else
        bad "merge: $name — exit $CODE, out: $OUT, err: $ERR"
    fi
}
# merged_pr <base> <head> <merge commit>: the PR as GitHub shows it after an earlier merge.
merged_pr() {
    jq --arg base "$1" --arg head "$2" --arg mc "$3" '.state = "MERGED" | .baseRefName = $base | .headRefOid = $head | .mergeCommit = {oid: $mc}' \
        "$W/gh/pr.json" >"$W/gh/pr.tmp" && mv "$W/gh/pr.tmp" "$W/gh/pr.json"
}
ready_world
dev_merge="$(git --git-dir="$W/origin.git" commit-tree "$B^{tree}" -p "$M0" -p "$B" -m "Merge into develop")"
git --git-dir="$W/origin.git" update-ref refs/heads/develop "$dev_merge"
merged_pr develop "$B" "$dev_merge"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_bad_merge "a PR MERGED earlier into develop" 0
ready_world
merged_pr "$BASE" "$B" "$B"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_bad_merge "a PR MERGED earlier into master that origin/master does not hold" 0
ready_world
merged_pr "$BASE" "$M0" "$M0"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_bad_merge "a PR MERGED earlier at another head" 0

# Round 2: the PR is retargeted to develop after merge read it. During `gh pr ready`: the check right before the merge
# refuses, nothing is merged anywhere. During `gh pr merge` (GitHub merges into develop): verify_merged stops the call
# before the cleanup, and a repeat says the same.
ready_world; export FAKE_GH_RETARGET="pr ready"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
if [ "$CODE" = 4 ] && [ "$(field .outcome)" = refused ] && [ "$(field .check)" = pr ] && [ "$(merge_calls)" = 0 ] \
    && [ "$(origin_master)" = "$M0" ] && [ "$(git --git-dir="$W/origin.git" rev-parse refs/heads/develop)" = "$M0" ] \
    && git --git-dir="$W/origin.git" rev-parse -q --verify "refs/heads/$BR" >/dev/null && [ "$(cat "$W/gh/issue.state")" = OPEN ]; then
    ok "merge refuses: PR retargeted to develop before the merge, nothing merged (check pr: $(field .reason))"
else
    bad "merge refuses: PR retargeted to develop before the merge — exit $CODE, out: $OUT, err: $ERR"
fi
ready_world; export FAKE_GH_RETARGET="pr merge"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_bad_merge "PR retargeted to develop at the merge itself" 1
check "merge: the bad-merge answer names develop's merge commit ($(field .merge_commit))" \
    [ "$(field .merge_commit)" = "$(git --git-dir="$W/origin.git" rev-parse refs/heads/develop)" -a "$(field .merge_commit)" != "$M0" ]
unset FAKE_GH_RETARGET
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_bad_merge "repeat after the merge into develop" 1

# ---------------------------------------------------------------------------------------------------------------------
echo "== merge: a failing git is an error, not an answer (#323)"
# expect_git_error <name> <pr merge calls>: exit 1, nothing on stdout, git's exit code named on stderr, the fake git
# was hit, the branch still on origin at the tested SHA, the issue open and without a comment.
expect_git_error() {
    local name="$1" calls="$2"
    if [ "$CODE" = 1 ] && [ -z "$OUT" ] && grep -q 'ERROR: .*(exit 128)' <<<"$ERR" && [ "$(git_fail_hits)" -ge 1 ] \
        && [ "$(merge_calls)" = "$calls" ] && [ "$(git --git-dir="$W/origin.git" rev-parse -q --verify "refs/heads/$BR" || true)" = "$B" ] \
        && [ "$(cat "$W/gh/issue.state")" = OPEN ] && ! grep -q '^issue close' "$W/gh/calls.log" && [ ! -s "$W/gh/comments.log" ]; then
        ok "merge: $name → exit 1, stdout empty, branch and issue kept ($(grep -m1 'ERROR' <<<"$ERR"))"
    else
        bad "merge: $name — exit $CODE (want 1), out: $OUT, err: $ERR, fake git hits: $(git_fail_hits), pr merge calls: $(merge_calls)"
    fi
}
# earlier_merge_world: a ready world whose PR an earlier call merged into master at B; origin/master holds it.
earlier_merge_world() {
    ready_world
    earlier="$(git --git-dir="$W/origin.git" commit-tree "$B^{tree}" -p "$M0" -p "$B" -m "Merge pull request #7")"
    git --git-dir="$W/origin.git" update-ref "refs/heads/$BASE" "$earlier" "$M0"
    merged_pr "$BASE" "$B" "$earlier"
}

# The commit check of verify_merged in each version: master looks the tested SHA up (cat-file -e SHA^{commit}), round 1
# too (cat-file -e SHA), round 2 reads origin/master's whole history (rev-list).
fail_commit_check() { fail_git "cat-file -e $B" '*' "rev-list refs/remotes/origin/$BASE" '*'; }

# Case A, first call: this call merges, then the commit check of verify_merged fails (whatever its form). Not
# bad-merge: the same call again finishes the merge.
ready_world
fail_commit_check
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
no_fail_git
expect_git_error "A: the commit check of verify_merged fails after this call's merge" 1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: A, the same call again with a working git → already-merged, branch deleted, issue closed (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .outcome)" = already-merged -a "$(field .branch_deleted)" = true -a "$(field .issue_closed)" = true \
      -a "$(merge_calls)" = 1 ]

# Case A, repeat: the PR is MERGED by an earlier call, the commit check of verify_merged fails.
earlier_merge_world
fail_commit_check
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
no_fail_git
expect_git_error "A: the commit check of verify_merged fails on a repeat after MERGED" 0
check "merge: A, origin/master untouched by the failed repeat" [ "$(origin_master)" = "$earlier" ]
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: A, the repeat again with a working git → already-merged (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .outcome)" = already-merged -a "$(field .branch_deleted)" = true -a "$(merge_calls)" = 0 ]

# Case A3 (round 2; round 1's type check `cat-file -t` is gone): the tested SHA is not in origin/master's history, but
# asking whether the clone is shallow fails. X is a commit of the seed only, as in A2 below.
ready_world
X="$(git -C "$W/seed" commit-tree "$B^{tree}" -p "$B" -m "never pushed")"
merged_pr "$BASE" "$X" "$X"
fail_git "rev-parse --is-shallow-repository"
merge "$OWNER_ID" "$N" "$X" "$W/self-check.json" "$W/body.md"
no_fail_git
expect_git_error "A3: the shallow check of verify_merged fails for a tested SHA that is not in the history" 0

# Case A5 (round 2, the reviewer's scenario, real git): the PR is MERGED by an earlier call and origin/master holds the
# tested commit, but the clone cannot read it — its objects/<xx> directory is not searchable (chmod 000). `cat-file -e`
# says 1 there, as for a missing object; the history of origin/master cannot be read. The clone's
# origin/agent/issue-42 is gone (a cleanup that stopped half-way), so the fetch itself does not need the object.
earlier_merge_world
git -C "$C" fetch -q origin "+refs/heads/$BASE:refs/remotes/origin/$BASE"
git -C "$C" update-ref -d "refs/remotes/origin/$BR"
shard="$C/.git/objects/${B:0:2}"
check "setup A5: the tested commit is a loose object of the clone" test -f "$shard/${B:2}"
chmod 000 "$shard"
status=0
git -C "$C" cat-file -e "$B" 2>/dev/null || status=$?
check "setup A5: real git says 1 to cat-file -e of the unreadable commit (exit $status)" [ "$status" = 1 ]
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
chmod 755 "$shard"
if [ "$CODE" = 1 ] && [ -z "$OUT" ] && grep -q "ERROR: git rev-list origin/$BASE failed (exit 128)" <<<"$ERR" \
    && grep -q 'Permission denied' <<<"$ERR" && [ "$(merge_calls)" = 0 ] && [ "$(origin_master)" = "$earlier" ] \
    && [ "$(git --git-dir="$W/origin.git" rev-parse -q --verify "refs/heads/$BR" || true)" = "$B" ] \
    && [ "$(cat "$W/gh/issue.state")" = OPEN ] && ! grep -q '^issue close' "$W/gh/calls.log" && [ ! -s "$W/gh/comments.log" ]; then
    ok "merge: A5: an unreadable objects/<xx> directory on a repeat after MERGED → exit 1, stdout empty, branch and issue kept ($(grep -m1 'ERROR' <<<"$ERR"))"
else
    bad "merge: A5: an unreadable objects/<xx> directory — exit $CODE (want 1), out: $OUT, err: $ERR, pr merge calls: $(merge_calls)"
fi
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: A5, the repeat again with the directory readable → already-merged (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .outcome)" = already-merged -a "$(field .branch_deleted)" = true -a "$(merge_calls)" = 0 ]

# Case A6 (round 2): a shallow clone whose depth ends at the merge commit — origin/master's history it can read stops
# there, the tested commit (its parent) is beyond it. Not bad-merge: an error; after --unshallow the repeat finishes.
earlier_merge_world
git -C "$C" fetch -q --depth=1 origin "+refs/heads/$BASE:refs/remotes/origin/$BASE"
check "setup A6: the clone is shallow, the tested commit is here but beyond the depth" \
    [ "$(git -C "$C" rev-parse --is-shallow-repository)" = true -a "$(git -C "$C" cat-file -t "$B")" = commit ]
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
if [ "$CODE" = 1 ] && [ -z "$OUT" ] && grep -q 'ERROR: This clone is shallow' <<<"$ERR" && [ "$(merge_calls)" = 0 ] \
    && [ "$(git --git-dir="$W/origin.git" rev-parse -q --verify "refs/heads/$BR" || true)" = "$B" ] \
    && [ "$(cat "$W/gh/issue.state")" = OPEN ] && ! grep -q '^issue close' "$W/gh/calls.log"; then
    ok "merge: A6: a shallow clone that cannot show the tested commit → exit 1, stdout empty, branch and issue kept ($(grep -m1 'ERROR' <<<"$ERR"))"
else
    bad "merge: A6: a shallow clone that cannot show the tested commit — exit $CODE (want 1), out: $OUT, err: $ERR"
fi
git -C "$C" fetch -q --unshallow origin
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: A6, the repeat after --unshallow → already-merged (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .outcome)" = already-merged -a "$(field .branch_deleted)" = true -a "$(merge_calls)" = 0 ]
# Case A7 (round 2): a shallow clone that holds the tested commit within its depth merges as before.
earlier_merge_world
git -C "$C" fetch -q --depth=2 origin "+refs/heads/$BASE:refs/remotes/origin/$BASE"
check "setup A7: the clone is shallow" [ "$(git -C "$C" rev-parse --is-shallow-repository)" = true ]
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: A7: a shallow clone with the tested commit within its depth → already-merged (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .outcome)" = already-merged -a "$(field .branch_deleted)" = true -a "$(merge_calls)" = 0 ]

# Case A2: the tested commit really is absent — still bad-merge, exit 5. X is a commit of the seed only: never pushed,
# so no fetch of the clone brings it.
ready_world
X="$(git -C "$W/seed" commit-tree "$B^{tree}" -p "$B" -m "never pushed")"
check "setup: the commit X is in no ref of origin and not in the clone" not git -C "$C" cat-file -e "$X"
merged_pr "$BASE" "$X" "$X"
merge "$OWNER_ID" "$N" "$X" "$W/self-check.json" "$W/body.md"; expect_bad_merge "A2: a PR MERGED earlier at a tested SHA the clone does not have" 0
# Case A4: the tested SHA is here, but as a tree, not a commit — bad-merge, exit 5, as before.
ready_world
TREE="$(git -C "$C" rev-parse "$B^{tree}")"
merged_pr "$BASE" "$TREE" "$M0"
merge "$OWNER_ID" "$N" "$TREE" "$W/self-check.json" "$W/body.md"; expect_bad_merge "A4: a PR MERGED earlier at a tested SHA that is a tree here" 0

# Case B: the base check of an open PR fails — exit 1, nothing merged. «Not an ancestor» (git's exit 1) is still the
# refusal `base`, exit 4: «merge refuses: outdated base» above.
ready_world
fail_git "merge-base --is-ancestor refs/remotes/origin/$BASE $B"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
no_fail_git
if [ "$CODE" = 1 ] && [ -z "$OUT" ] && grep -q 'ERROR: git merge-base failed (exit 128)' <<<"$ERR" && [ "$(git_fail_hits)" -ge 1 ] \
    && [ "$(merge_calls)" = 0 ] && [ "$(origin_master)" = "$M0" ] && [ "$(jq -r .state "$W/gh/pr.json")" = OPEN ] \
    && ! grep -q '^pr edit\|^pr ready' "$W/gh/calls.log"; then
    ok "merge: B: the base check fails → exit 1, stdout empty, nothing merged ($(grep -m1 'ERROR' <<<"$ERR"))"
else
    bad "merge: B: the base check fails — exit $CODE (want 1), out: $OUT, err: $ERR, fake git hits: $(git_fail_hits), pr merge calls: $(merge_calls)"
fi
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: B, the same call again with a working git → merged (exit $CODE: $OUT)" [ "$CODE" = 0 -a "$(field .outcome)" = merged ]

# ---------------------------------------------------------------------------------------------------------------------
echo "== merge: success and repeats"
# merged <name> <tested> <rebase>: exit 0, outcome merged, origin/master is a merge of the tested commit, the PR merged
# at it with the body from the file and out of draft, the branch deleted.
expect_merged() {
    local name="$1" tested="$2" rebase="$3" master
    master="$(origin_master)"
    if [ "$CODE" = 0 ] && [ "$(field .outcome)" = merged ] && [ "$(field .rebase)" = "$rebase" ] \
        && [ "$(field .merge_commit)" = "$master" ] && [ "$(git --git-dir="$W/origin.git" rev-parse "$master^2")" = "$tested" ] \
        && grep -qx "pr merge 7 -R acme/shop --merge --match-head-commit $tested" "$W/gh/calls.log" \
        && cmp -s "$W/body.md" "$W/gh/pr-body.md" && [ "$(jq -r .isDraft "$W/gh/pr.json")" = false ] \
        && ! git --git-dir="$W/origin.git" rev-parse -q --verify "refs/heads/$BR" >/dev/null \
        && [ "$(field .branch_deleted)" = true ]; then
        ok "merge: $name ($OUT)"
    else
        bad "merge: $name — exit $CODE, out: $OUT, err: $ERR"
    fi
}

ready_world; export FAKE_GH_AUTOCLOSE=1
touch -d '-50 minutes' "$C/.git/agent-merge.lock"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_merged "fast path" "$B" false
check "merge: issue closed by Closes #N, no comment of its own" \
    [ "$(field .issue_closed)" = false -a "$(cat "$W/gh/issue.state")" = CLOSED -a ! -s "$W/gh/comments.log" ]
check "merge: the lease of the caller's lock is renewed, the lock kept" \
    [ -n "$(find "$C/.git/agent-merge.lock" -mmin -1)" -a "$(cat "$C/.git/agent-merge.lock")" = "$OWNER_ID" ]
calls_before="$(merge_calls)"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: repeat after MERGED, branch gone, issue closed → already-merged, nothing more (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .outcome)" = already-merged -a "$(field .branch_deleted)" = false \
      -a "$(field .issue_closed)" = false -a "$(merge_calls)" = "$calls_before" -a ! -s "$W/gh/comments.log" ]

ready_world
rebase "sed -i 's/^line 13\$/line 13 changed on master/' app.txt && { seq -f 'top %g' 1 5; cat app.txt; } >app.new && mv app.new app.txt" \
    "sed -i 's/^line 15\$/line 15 changed by the branch/' app.txt && printf '# Changelog\n\n- issue 42 entry\n- old entry\n' >docs/changelog.md"
check "setup: after the rebase app.txt's hunk moved and its context changed" \
    [ "$(git -C "$W/seed" diff -U0 "$M1" "$TS" -- app.txt | grep '^@@')" != "$(git -C "$W/seed" diff -U0 "$M0" "$B" -- app.txt | grep '^@@')" ]
selfcheck "$W/self-check.json" "$TS"; pr_body "$W/self-check.json"
merge "$OWNER_ID" "$N" "$TS" "$W/self-check.json" "$W/body.md"; expect_merged "a rebase, then the full run and the self-check of the new SHA" "$TS" false

ready_world
rebase "printf '# Changelog\n\n- master entry\n- old entry\n' >docs/changelog.md" \
    "sed -i 's/^line 15\$/line 15 changed by the branch/' app.txt && printf '# Changelog\n\n- issue 42 entry\n- master entry\n- old entry\n' >docs/changelog.md"
selfcheck "$W/self-check.json" "$TS"; pr_body "$W/self-check.json"
merge "$OWNER_ID" "$N" "$TS" "$W/self-check.json" "$W/body.md"; expect_merged "a rebase with a conflict in docs/changelog.md resolved, the self-check of the new SHA" "$TS" false

# Renames: rebase_world <branch commands> <master commands>: the branch becomes M0 + one commit made by the first
# commands, master gets M1 from the second, the branch is rebased onto it with git rebase (no conflicts); the result TS
# has a full green run and the self-check of TS.
rebase_world() {
    ready_world
    (cd "$W/seed" && git checkout -q "$BR" && git reset -q --hard "$M0" && eval "$1" && git add -A && git commit -qm "feat: issue 42" \
        && git push -qf origin "$BR")
    B="$(git -C "$W/seed" rev-parse "$BR")"
    git -C "$C" fetch -q origin
    (cd "$W/seed" && git checkout -q "$BASE" && eval "$2" && git add -A && git commit -qm M1 && git push -q origin "$BASE")
    M1="$(origin_master)"
    (cd "$W/seed" && git checkout -q "$BR" && git rebase -q "$BASE" && git push -qf origin "$BR")
    TS="$(git -C "$W/seed" rev-parse "$BR")"
    record "$TS" --compact 0
    selfcheck "$W/self-check.json" "$TS"
    pr_body "$W/self-check.json"
}
rebase_world "git mv app.txt renamed.txt" "sed -i 's/^line 5\$/line 5 from master/' app.txt"
check "setup: the rebase carried master's edit into renamed.txt" grep -qx 'line 5 from master' "$W/seed/renamed.txt"
merge "$OWNER_ID" "$N" "$TS" "$W/self-check.json" "$W/body.md"; expect_merged "clean rebase of a rename over master's edit of the file" "$TS" false
rebase_world "sed -i 's/^line 15\$/line 15 changed by the branch/' app.txt" "git mv app.txt moved.txt"
merge "$OWNER_ID" "$N" "$TS" "$W/self-check.json" "$W/body.md"; expect_merged "master renamed the file the branch changes: no review round, the self-check of the new SHA" "$TS" false

# Partial success: the merge and the branch deletion happen, then gh fails; the repeat closes the issue itself.
ready_world
export FAKE_GH_FAIL_STATE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
unset FAKE_GH_FAIL_STATE
check "merge: gh failure after the merge → exit 1, PR merged, branch deleted (exit $CODE)" \
    [ "$CODE" = 1 -a "$(jq -r .state "$W/gh/pr.json")" = MERGED -a "$(cat "$W/gh/issue.state")" = OPEN ]
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
mc="$(jq -r .mergeCommit.oid "$W/gh/pr.json")"
check "merge: repeat after MERGED, branch already deleted, issue open → closed with a 🤖 comment (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .outcome)" = already-merged -a "$(field .branch_deleted)" = false -a "$(field .issue_closed)" = true \
      -a "$(cat "$W/gh/issue.state")" = CLOSED -a "$(merge_calls)" = 1 ]
check "merge: the comment names the PR and the merge commit: $(cat "$W/gh/comments.log")" \
    grep -q "^🤖 .*PR #7.*$mc" "$W/gh/comments.log"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: third call, issue already closed → nothing more (exit $CODE)" \
    [ "$CODE" = 0 -a "$(field .issue_closed)" = false -a "$(wc -l <"$W/gh/comments.log")" = 1 -a "$(merge_calls)" = 1 ]
lock "orca:other"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: a repeat still needs the caller's lock (exit $CODE)" [ "$CODE" = 4 -a "$(field .check)" = lock ]

# Finding 3 of round 1: the branch is deleted only while it is the tested SHA. First call: a commit lands on the branch
# right after the merge; repeat: the branch was recreated at an untested descendant after the deletion.
remote_branch() { git --git-dir="$W/origin.git" rev-parse -q --verify "refs/heads/$BR" || true; }
ready_world; export FAKE_GH_AUTOCLOSE=1 FAKE_GH_PUSH_AFTER_MERGE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
late="$(cat "$W/gh/late.sha" 2>/dev/null || true)"
check "merge: a branch that moved during the merge is kept and named (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .outcome)" = merged -a "$(field .branch_deleted)" = false -a -n "$late" \
      -a "$(field .branch_moved)" = "$late" -a "$(remote_branch)" = "$late" ]
ready_world; export FAKE_GH_AUTOCLOSE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
newer="$(git --git-dir="$W/origin.git" commit-tree "$B^{tree}" -p "$B" -m "new untested work")"
git --git-dir="$W/origin.git" update-ref "refs/heads/$BR" "$newer"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: repeat after MERGED keeps a branch recreated at an untested commit (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .outcome)" = already-merged -a "$(field .branch_deleted)" = false \
      -a "$(field .branch_moved)" = "$newer" -a "$(remote_branch)" = "$newer" ]
git --git-dir="$W/origin.git" update-ref "refs/heads/$BR" "$B"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: repeat after MERGED deletes the branch back at the tested SHA (exit $CODE: $OUT)" \
    [ "$CODE" = 0 -a "$(field .branch_deleted)" = true -a "$(field .branch_moved)" = null -a -z "$(remote_branch)" ]


# ---------------------------------------------------------------------------------------------------------------------
echo "== merge: the queue's settings are the owner's (refusal config)"
# config_world <commands>: a ready world whose branch is rebuilt on <base> with one more commit made by the commands;
# it has a full green run and its self-check. Sets B.
config_world() {
    ready_world
    (cd "$W/seed" && git checkout -q "$BR" && eval "$1" && git add -A && git commit -qm "feat: issue 42 settings" && git push -q origin "$BR")
    B="$(git -C "$W/seed" rev-parse "$BR")"
    record "$B" --compact 0
    selfcheck "$W/self-check.json" "$B"
    pr_body "$W/self-check.json"
}
config_world "jq '.tests.full = \"true\"' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the branch changes .agent-queue/config.json" config "$M0"
check "merge: the refusal names the file ($(field .reason))" grep -q '.agent-queue/config.json' <<<"$(field .reason)"
check "merge: nothing changed in GitHub before the refusal" not grep -q '^pr edit\|^pr ready\|^issue close\|^issue comment' "$W/gh/calls.log"
config_world "echo rules >.agent-queue/task-rules.md"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the branch adds .agent-queue/task-rules.md" config "$M0"
config_world "git mv .agent-queue/config.json config.json"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the branch moves the config out of .agent-queue/" config "$M0"
config_world "mkdir -p .AGENT-QUEUE && echo '{}' >.AGENT-QUEUE/config.json"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "the branch adds .AGENT-QUEUE/ (a case alias)" config "$M0"
config_world "git init -q .agent-queue/module && git -C .agent-queue/module commit -q --allow-empty -m module && git add .agent-queue/module 2>/dev/null"
git -C "$C" config diff.ignoreSubmodules all
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "a gitlink under .agent-queue/ with diff.ignoreSubmodules=all" config "$M0"
config_world "jq '.tests.full = \"true\"' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json"
git -C "$C" config diff.relative true
mkdir -p "$C/sub"
CODE=0
OUT="$(cd "$C/sub" && bash "$AQ" merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md" 2>"$W/err")" || CODE=$?
ERR="$(cat "$W/err")"
expect_refused "from a subdirectory with diff.relative=true" config "$M0"
config_world "jq '.tests.full = \"true\"' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json"
CODE=0
OUT="$(cd "$C" && GIT_LITERAL_PATHSPECS=1 bash "$AQ" merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md" 2>"$W/err")" || CODE=$?
ERR="$(cat "$W/err")"
expect_refused "with GIT_LITERAL_PATHSPECS=1 inherited" config "$M0"
config_world "mkdir -p docs/agent-queue && echo x >docs/agent-queue/notes.md && echo y >.agent-queue.md"
export FAKE_GH_AUTOCLOSE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: paths that only look alike (.agent-queue.md, docs/agent-queue/) merge (exit $CODE: $(field .outcome))" \
    [ "$CODE" = 0 -a "$(field .outcome)" = merged ]
unset FAKE_GH_AUTOCLOSE
config_world "jq '.tests.full = \"true\"' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json"
fail_git "--no-literal-pathspecs diff --name-only --no-renames --no-relative --ignore-submodules=none --no-ext-diff --no-textconv refs/remotes/origin/$BASE...$B" '*'
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
no_fail_git
check "merge: a failing git diff in the config check exits 1, not a refusal (exit $CODE)" \
    [ "$CODE" = 1 -a -z "$OUT" -a "$(merge_calls)" = 0 -a "$(git_fail_hits)" -ge 1 ]
# A PR merged already finishes as before, whatever it changed: the check guards only a merge this call would make.
config_world "jq '.tests.full = \"true\"' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json"
earlier="$(git --git-dir="$W/origin.git" commit-tree "$B^{tree}" -p "$M0" -p "$B" -m "Merge pull request #7")"
git --git-dir="$W/origin.git" update-ref "refs/heads/$BASE" "$earlier" "$M0"
merged_pr "$BASE" "$B" "$earlier"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: a PR MERGED earlier that changed .agent-queue/ → already-merged (exit $CODE: $(field .outcome))" \
    [ "$CODE" = 0 -a "$(field .outcome)" = already-merged ]

# ---------------------------------------------------------------------------------------------------------------------
echo "== merge: an open update of the main checkout, an unreadable lock (kit, #323 follow-ups)"
# sync_record <completed>: last-sync.json as sync-main <owner> leaves it.
sync_record() {
    mkdir -p "$AGENT_QUEUE_CACHE_DIR"
    jq -nc --arg t "$M0" --argjson closed "$1" '{old: $t, target: $t, completed: $closed, planned: true, owner: "orca:me", steps: [], notes: []}' \
        >"$AGENT_QUEUE_CACHE_DIR/last-sync.json"
}
ready_world
sync_record false
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_refused "an open update of the main checkout" pending "$M0"
check "merge: the refusal says what to run ($(field .reason))" grep -q 'sync-main <owner>' <<<"$(field .reason)"
check "merge: nothing in GitHub was read for the PR before the refusal" not grep -q '^pr ' "$W/gh/calls.log"
sync_record true
export FAKE_GH_AUTOCLOSE=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"; expect_merged "the update closed: merged" "$B" false
unset FAKE_GH_AUTOCLOSE
ready_world
printf 'broken' >"$AGENT_QUEUE_CACHE_DIR/last-sync.json"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: a broken last-sync.json is an error (exit $CODE), not «no record»" [ "$CODE" = 1 -a -z "$OUT" -a "$(merge_calls)" = 0 ]
: >"$AGENT_QUEUE_CACHE_DIR/last-sync.json"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: an empty last-sync.json is an error (exit $CODE), not «no record»" [ "$CODE" = 1 -a -z "$OUT" -a "$(merge_calls)" = 0 ]

ready_world
chmod 000 "$C/.git/agent-merge.lock"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
check "merge: an unreadable merge lock is an error (exit $CODE), not a free or foreign lock" [ "$CODE" = 1 -a -z "$OUT" -a "$(merge_calls)" = 0 ]
CODE=0
(cd "$C" && bash "$AQ" merge-lock acquire "orca:other" 0) >/dev/null 2>&1 || CODE=$?
check "merge-lock acquire: an unreadable lock is never taken (exit $CODE)" [ "$CODE" = 1 ]
CODE=0
(cd "$C" && bash "$AQ" merge-lock release "$OWNER_ID") >/dev/null 2>&1 || CODE=$?
check "merge-lock release: an unreadable lock is an error (exit $CODE)" [ "$CODE" = 1 ]
chmod 644 "$C/.git/agent-merge.lock"
check "the lock file is still there and names its owner" [ "$(cat "$C/.git/agent-merge.lock")" = "$OWNER_ID" ]

echo "== merge: the lease broken or an update opened while merge checked (fencing of the GitHub changes)"
ready_world
export FAKE_GH_STEAL_AT="pr list"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
unset FAKE_GH_STEAL_AT
expect_refused "another coordinator took the lock after the first check" lock "$M0"
check "merge: the refusal names the thief ($(field .reason))" grep -q "orca:thief" <<<"$(field .reason)"
ready_world
export FAKE_GH_SYNC_AT="pr list"
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
unset FAKE_GH_SYNC_AT
expect_refused "an update of the main checkout opened after the first check" pending "$M0"
# After the merge: the clean-up (branch, issue) is fenced too — for this call's merge and for an earlier one.
ready_world
export FAKE_GH_STEAL_MERGED=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
unset FAKE_GH_STEAL_MERGED
check "merge: the lease lost right after the merge — exit 1, the branch and the issue left to the new holder (exit $CODE)" \
    [ "$CODE" = 1 -a -z "$OUT" -a "$(merge_calls)" = 1 -a "$(cat "$W/gh/issue.state")" = OPEN ] && \
    git --git-dir="$W/origin.git" rev-parse -q --verify "refs/heads/$BR" >/dev/null
earlier_merge_world
export FAKE_GH_SYNC_MERGED=1
merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
unset FAKE_GH_SYNC_MERGED
check "merge: an already-merged repeat while an update gets opened — exit 1, nothing cleaned up (exit $CODE)" \
    [ "$CODE" = 1 -a -z "$OUT" -a "$(cat "$W/gh/issue.state")" = OPEN ] && \
    git --git-dir="$W/origin.git" rev-parse -q --verify "refs/heads/$BR" >/dev/null

# ---------------------------------------------------------------------------------------------------------------------
echo "== startup: a failing jq while lib/queue.sh reads the config's lists"
ready_world
mkdir -p "$T/jqfail"
printf '#!/bin/sh\ncase "$*" in *".cache_dir + "*) echo "jq: injected" >&2; exit 4 ;; esac\nexec %q "$@"\n' "$REAL_JQ" >"$T/jqfail/jq"
chmod +x "$T/jqfail/jq"
CODE=0
(cd "$C" && PATH="$T/jqfail:$PATH" bash "$AQ" has-work) >/dev/null 2>&1 || CODE=$?
check "has-work: exit 2, not «nothing to claim» (exit $CODE)" [ "$CODE" = 2 ]
CODE=0
OUT="$(cd "$C" && PATH="$T/jqfail:$PATH" bash "$AQ" merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md" 2>/dev/null)" || CODE=$?
check "merge: exit 1 and nothing on stdout, not a refusal code without its JSON (exit $CODE)" [ "$CODE" = 1 -a -z "$OUT" -a "$(merge_calls)" = 0 ]
# The same for another value of the config (exit 3 or 2 are answers of claim and merge-lock).
for code in 3 2; do
    printf '#!/bin/sh\ncase "$*" in *".tests.recorder + "*) echo "jq: injected" >&2; exit %s ;; esac\nexec %q "$@"\n' "$code" "$REAL_JQ" >"$T/jqfail/jq"
    CODE=0
    (cd "$C" && PATH="$T/jqfail:$PATH" bash "$AQ" claim "$OWNER_ID") >/dev/null 2>&1 || CODE=$?
    check "claim: a jq failing with $code while reading the config exits 1, not «queue empty» (exit $CODE)" [ "$CODE" = 1 ]
    CODE=0
    (cd "$C" && PATH="$T/jqfail:$PATH" bash "$AQ" merge-lock acquire "orca:other" 0) >/dev/null 2>&1 || CODE=$?
    check "merge-lock acquire: a jq failing with $code exits 1, not «held by someone else» (exit $CODE)" [ "$CODE" = 1 ]
    CODE=0
    (cd "$C" && PATH="$T/jqfail:$PATH" bash "$AQ" has-work) >/dev/null 2>&1 || CODE=$?
    check "has-work: a jq failing with $code exits 2 (exit $CODE)" [ "$CODE" = 2 ]
done

echo "== startup: gh api user fails before the command (init_github under the startup trap)"
ready_world
for code in 2 3 4; do
    cat >"$T/jqfail/gh" <<EOF
#!/bin/sh
case "\$*" in "api user"*) echo "gh: injected" >&2; exit $code ;; esac
exec "$T/bin/gh" "\$@"
EOF
    chmod +x "$T/jqfail/gh"
    rm -f "$T/jqfail/jq"
    CODE=0
    (cd "$C" && PATH="$T/jqfail:$PATH" bash "$AQ" claim "$OWNER_ID") >/dev/null 2>&1 || CODE=$?
    check "claim: gh api user failing with $code exits 1 (exit $CODE)" [ "$CODE" = 1 ]
    CODE=0
    (cd "$C" && PATH="$T/jqfail:$PATH" bash "$AQ" has-work) >/dev/null 2>&1 || CODE=$?
    check "has-work: gh api user failing with $code exits 2 (exit $CODE)" [ "$CODE" = 2 ]
    CODE=0
    (cd "$C" && PATH="$T/jqfail:$PATH" bash "$AQ" has-work) >/dev/null 2>/dev/full || CODE=$?
    check "has-work: the same with stderr full (the diagnostic fails too) exits 2 (exit $CODE)" [ "$CODE" = 2 ]
    CODE=0
    OUT="$(cd "$C" && PATH="$T/jqfail:$PATH" bash "$AQ" merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md" 2>/dev/null)" || CODE=$?
    check "merge: gh api user failing with $code exits 1, nothing merged (exit $CODE)" [ "$CODE" = 1 -a -z "$OUT" -a "$(merge_calls)" = 0 ]
done
rm -f "$T/jqfail/gh"

# ---------------------------------------------------------------------------------------------------------------------
if [ -n "$OLDQ" ] && [ "$BASE" = master ]; then
    echo "== the same answers as the project copy $OLDQ"
    # same_answer <name> <command...>: the kit and the old copy, in the same world, give the same stdout and exit code.
    same_answer() {
        local name="$1" new_code=0 old_code=0
        shift
        (cd "$C" && bash "$AQ" "$@") >"$W/new.out" 2>/dev/null || new_code=$?
        (cd "$C" && bash "$OLDQ" "$@") >"$W/old.out" 2>/dev/null || old_code=$?
        if cmp -s "$W/new.out" "$W/old.out" && [ "$new_code" = "$old_code" ]; then
            ok "same answer: $name (exit $new_code, $(wc -c <"$W/new.out") bytes)"
        else
            bad "same answer: $name — kit exit $new_code: $(cat "$W/new.out"); old exit $old_code: $(cat "$W/old.out")"
        fi
    }
    # The old copies read format 2 only: every run of this block is a file of format 2.
    compare_world() {
        ready_world
        rm -rf "${RESULTS:?}"
        record_v2 "$B"
        review "$W/review.json" approve "$B"
    }
    compare_world
    same_answer "review-check approve" review-check "$W/review.json" "$B" "$N"
    same_answer "review-check of another SHA" review-check "$W/review.json" "$M0" "$N"
    same_answer "review-check without a file" review-check "$W/none.json" "$B" "$N"
    same_answer "test-result of a green run" test-result "$B"
    same_answer "test-result without runs" test-result "$M0"
    lock ""
    same_answer "merge with a free lock" merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
    lock "$OWNER_ID"
    same_answer "merge of a SHA that is not the branch" merge "$OWNER_ID" "$N" "$M0" "$W/self-check.json" "$W/body.md"
    rm -rf "${RESULTS:?}/$B"
    # The old copy takes a review file where the kit takes the self-check (rule v10): no refusal past the base compares.
    compare_world
    (cd "$W/seed" && git checkout -q "$BASE" && echo more >>other.txt && git commit -qam M1 && git push -q origin "$BASE")
    same_answer "merge on an outdated base" merge "$OWNER_ID" "$N" "$B" "$W/self-check.json" "$W/body.md"
fi

echo
echo "$PASSED passed, $FAILED failed (base $BASE)"
[ "$FAILED" -eq 0 ]
