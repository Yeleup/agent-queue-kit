#!/usr/bin/env bash
# Check of `agent-queue salvage` (satu-plus #316, carried over into the kit) on throw-away repositories: what it saves
# from the worktrees of an issue (uncommitted changes, untracked files, commits found nowhere on origin), what it never
# saves (.env* files), and that the saved data restores the worktree.
#
#   bash tests/salvage-check.sh                  base branch master
#   CHECK_BASE=main bash tests/salvage-check.sh  base branch main
#
# Everything happens under a fresh temporary directory: a bare `origin`, a clone with the project's config and its
# worktrees. HOME and AGENT_QUEUE_CACHE_DIR point into the temporary directory, and the check fails if a salvage
# directory shows up in the real caches.
# bases: master main
set -euo pipefail
shopt -s inherit_errexit

KIT="$(cd "$(dirname "$0")/.." && pwd -P)"
QUEUE="$KIT/bin/agent-queue"
BASE="${CHECK_BASE:-master}"
REAL_HOME="$HOME"
T="$(mktemp -d "${TMPDIR:-/tmp}/salvage-check.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FAILS=0
PASSED=0
pass() { PASSED=$((PASSED + 1)); printf 'ok    %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*"; FAILS=$((FAILS + 1)); }
check() { local name="$1"; shift; if "$@"; then pass "$name"; else fail "$name"; fi; }

# Neutral git identity plus hostile diff settings: salvage must still write a patch `git apply` accepts.
# The caller's queue, recorder and make settings never reach the checks: each one sets what it needs.
unset "${!AGENT_QUEUE_@}" "${!TEST_RESULT_@}" MAKEFLAGS MFLAGS MAKEOVERRIDES MAKELEVEL test_args JS_TEST_FILES
export HOME="$T/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CEILING_DIRECTORIES="$T"
mkdir -p "$HOME"
git config --global user.name 'Check Bot'
git config --global user.email 'check@example.invalid'
git config --global init.defaultBranch "$BASE"
git config --global color.ui always
git config --global diff.noprefix true
git config --global advice.detachedHead false

real_salvage_dirs() {
    { find "$REAL_HOME/.cache/satu-coord" "$REAL_HOME/.cache/agent-queue-kit" -maxdepth 3 -type d -name 'salvage-*' 2>/dev/null || true; } | sort
}
REAL_BEFORE="$(real_salvage_dirs)"

# origin (bare) and the coordinator's clone, the way Orca lays them out.
git init -q --bare "$T/origin.git"
C="$T/clone"
git clone -q "$T/origin.git" "$C" 2>/dev/null
[ "$(git -C "$C" rev-parse --show-toplevel)" = "$C" ] || { echo "clone is not where expected" >&2; exit 1; }
# Like the project: .env is ignored, .env.local / .env.testing are not; .env.example is a tracked template.
printf '.env\nvendor/\nnode_modules/\n' >"$C/.gitignore"
printf 'APP_NAME=check\n' >"$C/.env.example"
printf 'line 1\nline 2\nline 3\n' >"$C/app.txt"
printf 'to be deleted\n' >"$C/old.txt"
printf '\x00\x01\x02binary\n' >"$C/logo.bin"
mkdir -p "$C/.agent-queue"
jq -n --arg base "$BASE" '{version: 1, project: "shop", repo: "acme/shop", base_branch: $base, tests: {full: "make test"},
    data_rule: "No real data in GitHub.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"}}' >"$C/.agent-queue/config.json"
git -C "$C" add -A && git -C "$C" commit -qm 'master: start'
git -C "$C" push -q origin "$BASE"

# Pushed task branch agent/issue-316 with one commit.
git -C "$C" switch -qc tmp-push
printf 'pushed\n' >"$C/pushed.txt"
git -C "$C" add pushed.txt && git -C "$C" commit -qm 'feat: pushed commit'
git -C "$C" push -q origin HEAD:agent/issue-316
git -C "$C" switch -q "$BASE" && git -C "$C" branch -qD tmp-push
# master moves on after the branch was cut.
printf 'master moved\n' >"$C/master2.txt"
git -C "$C" add master2.txt && git -C "$C" commit -qm 'master: later' && git -C "$C" push -q origin "$BASE"
git -C "$C" fetch -q origin

# The predecessor's worktree: on the pushed branch, plus an unpushed commit and uncommitted work.
W="$T/ws/agent-issue-316"
git -C "$C" worktree add -q -b Yeleup/agent-issue-316 "$W" origin/agent/issue-316
printf 'unpushed\n' >"$W/unpushed.txt"
git -C "$W" add unpushed.txt && git -C "$W" commit -qm 'feat: unpushed commit'
UNPUSHED="$(git -C "$W" rev-parse HEAD)"
printf 'line 1\nline 2 staged\nline 3\n' >"$W/app.txt" && git -C "$W" add app.txt   # staged change
printf 'line 1\nline 2 staged\nline 3 unstaged\n' >"$W/app.txt"                     # unstaged change on top
git -C "$W" rm -q old.txt                                                             # staged deletion
printf '\x00\x01\x02binary changed\xff\n' >"$W/logo.bin"                              # binary change
mkdir -p "$W/notes/deep" && printf 'draft\n' >"$W/notes/deep/new file.txt"           # untracked, sub-directory
printf 'SECRET_KEY=do-not-copy\n' >"$W/.env"                                          # ignored
mkdir -p "$W/vendor/pkg" && printf 'vendored\n' >"$W/vendor/pkg/lib.php"              # ignored
# .env files that .gitignore does not cover (synthetic values): never saved, only named in `skipped`.
printf 'SYNTHETIC_SECRET=local\n' >"$W/.env.local"
printf 'SYNTHETIC_SECRET=testing\n' >"$W/.env.testing"
printf 'SYNTHETIC_SECRET=nested\n' >"$W/notes/deep/.env.local"
mkdir -p "$W/config" && printf 'SYNTHETIC_SECRET=staged\n' >"$W/config/.env.staged" && git -C "$W" add config/.env.staged
printf 'APP_NAME=check\nSYNTHETIC_SECRET=template\n' >"$W/.env.example"               # tracked template, unstaged

# A clean second worktree of the issue (Orca's -2 suffix) and worktrees that must not match: other issues, and a
# worktree elsewhere whose branch name (not path) looks like the issue's.
git -C "$C" worktree add -q -b Yeleup/agent-issue-316-2 "$T/ws/agent-issue-316-2" "origin/$BASE"
git -C "$C" worktree add -q -b Yeleup/agent-issue-3160 "$T/ws/agent-issue-3160" "origin/$BASE"
git -C "$C" worktree add -q -b Yeleup/agent-issue-31 "$T/ws/agent-issue-31" "origin/$BASE"
git -C "$C" worktree add -q -b Yeleup/agent-issue-316x "$T/ws/agent-issue-316x" "origin/$BASE"
git -C "$C" worktree add -q -b Yeleup/agent-issue-316-7 "$T/ws/unrelated-owner-workspace" "origin/$BASE"

# Snapshot of a working tree: tracked and untracked (not ignored) files with their content hashes, plus HEAD.
# .env* paths are left out: salvage never carries them (checked separately below).
snapshot() {
    (cd "$1" && git rev-parse HEAD && git ls-files -co --exclude-standard -z -- . ':(exclude,glob)**/.env*' \
        | sort -z | xargs -0 sha256sum)
}
ORIGINAL="$(snapshot "$W")"

# --- 1. salvage of issue 316 -------------------------------------------------------------------------------
OUT="$T/out-316.json" ERR="$T/err-316.log"
status=0
(cd "$C" && AGENT_QUEUE_CACHE_DIR="$T/cache" bash "$QUEUE" salvage 316) >"$OUT" 2>"$ERR" || status=$?
echo "--- salvage 316: exit $status, stderr:"; cat "$ERR"
echo "--- salvage 316: stdout:"; jq . "$OUT"
check "exit 0" [ "$status" -eq 0 ]
check "stdout is exactly one JSON object" [ "$(jq -s 'length' "$OUT")" = 1 ]
check "two worktrees of #316, none of 3160 / 31 / 316x, not the one elsewhere on branch .../agent-issue-316-7" \
    [ "$(jq -c '[.worktrees[].path | split("/") | last]' "$OUT")" = '["agent-issue-316","agent-issue-316-2"]' ]
J() { jq -r "$1" "$OUT"; }
check "origin_branch is the pushed branch" [ "$(J .origin_branch)" = "$(git -C "$C" rev-parse origin/agent/issue-316)" ]
check "dir is under AGENT_QUEUE_CACHE_DIR/issue-316/salvage-*" \
    bash -c '[[ "$1" == "$2"/issue-316/salvage-* ]] && [ -d "$1" ]' _ "$(J .dir)" "$(cd "$T/cache" && pwd -P)"
check "salvage.json saved next to the data" cmp -s <(jq -S . "$OUT") <(jq -S . "$(J .dir)/salvage.json")
check "head is the unpushed commit" [ "$(J '.worktrees[0].head')" = "$UNPUSHED" ]
check "local_branch" [ "$(J '.worktrees[0].local_branch')" = Yeleup/agent-issue-316 ]
check "base is origin/agent/issue-316" [ "$(J '.worktrees[0].base')" = origin/agent/issue-316 ]
check "relation ahead, 1 commit ahead, 0 behind" [ "$(J '.worktrees[0] | "\(.relation) \(.ahead) \(.behind)"')" = "ahead 1 0" ]
check "commit subject listed" [ "$(J '.worktrees[0].commits | map(.subject) | join(",")')" = "feat: unpushed commit" ]
check "changed = app.txt, logo.bin, old.txt" [ "$(J '.worktrees[0].changed | sort | join(",")')" = "app.txt,logo.bin,old.txt" ]
check "untracked = notes/deep/new file.txt only" [ "$(J '.worktrees[0].untracked | join(",")')" = "notes/deep/new file.txt" ]
check "skipped = every .env* change: tracked template, staged new, untracked at the root and nested (not the ignored .env)" \
    [ "$(J '.worktrees[0].skipped | sort | join(",")')" = ".env.example,.env.local,.env.testing,config/.env.staged,notes/deep/.env.local" ]
check "patch, tar and bundle saved" bash -c 'for f in "$@"; do [ -s "$f" ] || exit 1; done' _ \
    "$(J '.worktrees[0].saved.patch')" "$(J '.worktrees[0].saved.untracked')" "$(J '.worktrees[0].saved.bundle')"
check "tar holds no .env* and no vendor/" bash -c '! tar -tf "$1" | grep -qE "(^|/)\.env|vendor/"' _ "$(J '.worktrees[0].saved.untracked')"
check "patch touches no .env* path" bash -c '! grep -E "^diff --git " "$1" | grep -qE "/\.env"' _ "$(J '.worktrees[0].saved.patch')"
check "no .env content anywhere in the salvage (SECRET_KEY, SYNTHETIC_SECRET)" \
    bash -c '! grep -rqsaE "SECRET_KEY|SYNTHETIC_SECRET" "$1"' _ "$(J .dir)"
check "clean -2 worktree: nothing saved" \
    [ "$(J '.worktrees[1] | "\(.relation) \(.ahead) \(.changed|length) \(.untracked|length) \(.skipped|length) \(.saved.patch) \(.saved.untracked) \(.saved.bundle)"')" = "behind 0 0 0 0 null null null" ]
check "saved files are private (dir 700, files 600)" bash -c \
    '[ "$(stat -c %a "$1")" = 700 ] && ! find "$1" -type f ! -perm 600 | grep -q .' _ "$(J .dir)"
check "bundle verifies" git -C "$C" bundle verify -q "$(J '.worktrees[0].saved.bundle')"

# --- 2. restore from the saved data only ------------------------------------------------------------------
PATCH="$(J '.worktrees[0].saved.patch')" TARBALL="$(J '.worktrees[0].saved.untracked')" BUNDLE="$(J '.worktrees[0].saved.bundle')"
git -C "$C" worktree remove --force "$W"
git -C "$C" worktree remove --force "$T/ws/agent-issue-316-2"
git -C "$C" branch -qD Yeleup/agent-issue-316 Yeleup/agent-issue-316-2
git -C "$C" reflog expire --expire=now --all && git -C "$C" gc -q --prune=now
check "the unpushed commit is gone from the clone" bash -c '! git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null' _ "$C" "$UNPUSHED"
R="$T/ws/agent-issue-316-3"
git -C "$C" worktree add -q -b Yeleup/agent-issue-316-3 "$R" "origin/$BASE"
git -C "$R" fetch -q "$BUNDLE" HEAD
git -C "$R" reset -q --hard FETCH_HEAD
git -C "$R" apply --3way "$PATCH" 2>/dev/null
tar -xkf "$TARBALL" -C "$R"
RESTORED="$(snapshot "$R")"
if [ "$RESTORED" = "$ORIGINAL" ]; then pass "restored tree equals the original (HEAD, tracked and untracked files)"; else
    fail "restored tree differs"; diff <(echo "$ORIGINAL") <(echo "$RESTORED") || true; fi
check "restored worktree has no .env, .env.local, .env.testing, nested or staged .env file" \
    bash -c 'for f in .env .env.local .env.testing notes/deep/.env.local config/.env.staged; do [ ! -e "$1/$f" ] || exit 1; done' _ "$R"
check "restored .env.example is the committed template (its change is only named in skipped)" git -C "$R" diff --quiet HEAD -- .env.example

# SKILL.md step 1.5, verbatim apart from the placeholders: the salvaged SHAs neither on the branch nor patch-equivalent.
gate() { # <salvage.json> <worktree path> <branch>
    (cd "$C" && git fetch -q origin && for sha in $(jq -r --arg p "$2" '.worktrees[] | select(.path == $p) | .commits[].sha' "$1"); do
        git merge-base --is-ancestor "$sha" origin/"$3" || git cherry origin/"$3" "$sha" "$sha^" | grep -qx -- "- $sha" || echo "$sha"; done)
}
check "commit gate before the push: prints the unpushed commit" [ "$(gate "$(J .dir)/salvage.json" "$(J '.worktrees[0].path')" agent/issue-316)" = "$UNPUSHED" ]
git -C "$R" push -q origin HEAD:agent/issue-316
check "commit gate after the takeover push (reset to the predecessor's HEAD): prints nothing" \
    [ -z "$(gate "$(J .dir)/salvage.json" "$(J '.worktrees[0].path')" agent/issue-316)" ]
git -C "$C" worktree remove --force "$R"

# --- 3. no worktrees: empty array, exit 0, nothing written --------------------------------------------------
status=0
(cd "$C" && AGENT_QUEUE_CACHE_DIR="$T/cache" bash "$QUEUE" salvage 999) >"$T/out-999.json" 2>"$T/err-999.log" || status=$?
echo "--- salvage 999: exit $status: $(cat "$T/out-999.json")"
check "no worktrees: exit 0, worktrees [], dir null, origin_branch null" \
    [ "$status:$(jq -c '[.worktrees, .dir, .origin_branch]' "$T/out-999.json")" = '0:[[],null,null]' ]
check "no worktrees: no directory created" [ ! -e "$T/cache/issue-999" ]

# --- 4. a tracking ref of a branch deleted on origin must not hide unpushed work ----------------------------
W7="$T/ws/agent-issue-317"
git -C "$C" worktree add -q -b Yeleup/agent-issue-317 "$W7" "origin/$BASE"
printf 'work\n' >"$W7/w317.txt" && git -C "$W7" add w317.txt && git -C "$W7" commit -qm 'feat: 317 work'
git -C "$W7" push -q origin HEAD:agent/issue-317
git clone -q "$T/origin.git" "$T/other" 2>/dev/null && git -C "$T/other" push -q origin --delete agent/issue-317
check "stale tracking ref present before salvage" git -C "$C" rev-parse -q --verify --no-revs refs/remotes/origin/agent/issue-317
status=0
(cd "$W7" && bash "$QUEUE" salvage 317) >"$T/out-317.json" 2>"$T/err-317.log" || status=$?
echo "--- salvage 317 (default cache root under HOME): exit $status: $(jq -c '{origin_branch, dir, w: [.worktrees[] | {relation, ahead, base}]}' "$T/out-317.json")"
check "deleted branch: base origin/$BASE, 1 commit ahead (not 0)" \
    [ "$status:$(jq -c '[.origin_branch, .worktrees[0].base, .worktrees[0].ahead]' "$T/out-317.json")" = "0:[null,\"origin/$BASE\",1]" ]
check "stale tracking ref removed" bash -c '! git -C "$1" rev-parse -q --verify refs/remotes/origin/agent/issue-317' _ "$C"
check "default cache root is \$HOME/.cache/agent-queue-kit/<project>" bash -c '[[ "$1" == "$2"/.cache/agent-queue-kit/shop/issue-317/salvage-* ]]' _ \
    "$(jq -r .dir "$T/out-317.json")" "$(cd "$HOME" && pwd -P)"

# --- 5. diverged: the predecessor rewrote what it had pushed; carrying its commit over needs conflict resolution ---
W8="$T/ws/agent-issue-318"
git -C "$C" worktree add -q -b Yeleup/agent-issue-318 "$W8" "origin/$BASE"
printf 'v1\n' >"$W8/w318.txt" && git -C "$W8" add w318.txt && git -C "$W8" commit -qm 'feat: 318 v1'
git -C "$W8" push -q origin HEAD:agent/issue-318
git -C "$W8" reset -q --hard "origin/$BASE"
printf 'v2\n' >"$W8/w318.txt" && git -C "$W8" add w318.txt && git -C "$W8" commit -qm 'feat: 318 v2'
status=0
(cd "$C" && AGENT_QUEUE_CACHE_DIR="$T/cache" bash "$QUEUE" salvage 318) >"$T/out-318.json" 2>"$T/err-318.log" || status=$?
echo "--- salvage 318: exit $status: $(jq -c '[.worktrees[] | {relation, ahead, behind, commits: [.commits[].subject]}]' "$T/out-318.json")"
check "diverged: relation diverged, 1 ahead, 1 behind" \
    [ "$status:$(jq -c '[.worktrees[0].relation, .worktrees[0].ahead, .worktrees[0].behind]' "$T/out-318.json")" = '0:["diverged",1,1]' ]
# The SKILL.md takeover for this case: the branch has a commit P lacks, so the new implementer starts from
# origin/<branch> and cherry-picks the salvaged commits `git cherry` marks `+`. This pick needs conflict resolution,
# so the new commit is not patch-equivalent: the gate prints the old SHA until the report maps it to the new one.
P8="$(jq -r '.worktrees[0].head' "$T/out-318.json")"
SJ8="$(jq -r .dir "$T/out-318.json")/salvage.json" PATH8="$(jq -r '.worktrees[0].path' "$T/out-318.json")"
OLD8="$(jq -r '.worktrees[0].commits[0].sha' "$T/out-318.json")"
check "commit gate before the takeover: prints the predecessor's commit" [ "$(gate "$SJ8" "$PATH8" agent/issue-318)" = "$OLD8" ]
N8="$T/ws/agent-issue-318-2"
git -C "$C" worktree add -q -b Yeleup/agent-issue-318-2 "$N8" "origin/$BASE"
git -C "$N8" fetch -q origin
if git -C "$N8" merge-base --is-ancestor origin/agent/issue-318 "$P8"; then git -C "$N8" reset -q --hard "$P8"; else
    git -C "$N8" reset -q --hard origin/agent/issue-318
    for sha in $(jq -r '.worktrees[0].commits[].sha' "$T/out-318.json"); do
        if git -C "$N8" cherry origin/agent/issue-318 "$P8" | grep -q "^+ $sha"; then
            git -C "$N8" -c core.editor=true cherry-pick -X theirs "$sha" >/dev/null 2>&1
        fi
    done
fi
git -C "$N8" push -q origin HEAD:agent/issue-318
NEW8="$(git -C "$N8" rev-parse HEAD)"
check "diverged takeover: the commit that was on origin stays" \
    git -C "$C" merge-base --is-ancestor "$(jq -r '.origin_branch' "$T/out-318.json")" origin/agent/issue-318
check "conflict-resolved pick: the gate still prints the old SHA (the report must map it or name it dropped)" \
    [ "$(gate "$SJ8" "$PATH8" agent/issue-318)" = "$OLD8" ]
check "the mapped new SHA is on the branch (the coordinator's check of '<old SHA> → <new SHA>')" \
    git -C "$C" merge-base --is-ancestor "$NEW8" origin/agent/issue-318

# --- 5b. same subjects: another pushed commit must not stand in for the predecessor's ----------------------------
Q0="$T/ws/pushed-320"
git -C "$C" worktree add -q -b pushed-320 "$Q0" "origin/$BASE"
printf 'other\n' >"$Q0/other.txt" && git -C "$Q0" add other.txt && git -C "$Q0" commit -qm 'fix: handle retry'
git -C "$Q0" push -q origin HEAD:agent/issue-320
W20="$T/ws/agent-issue-320"
git -C "$C" worktree add -q -b Yeleup/agent-issue-320 "$W20" "origin/$BASE"
printf 'essential\n' >"$W20/essential.txt" && git -C "$W20" add essential.txt && git -C "$W20" commit -qm 'fix: handle retry'
printf 'essential 2\n' >"$W20/essential2.txt" && git -C "$W20" add essential2.txt && git -C "$W20" commit -qm 'fix: handle retry'
status=0
(cd "$C" && AGENT_QUEUE_CACHE_DIR="$T/cache" bash "$QUEUE" salvage 320) >"$T/out-320.json" 2>"$T/err-320.log" || status=$?
echo "--- salvage 320: exit $status: $(jq -c '[.worktrees[] | {relation, ahead, behind, commits: [.commits[].subject]}]' "$T/out-320.json")"
SJ20="$(jq -r .dir "$T/out-320.json")/salvage.json" PATH20="$(jq -r '.worktrees[0].path' "$T/out-320.json")"
mapfile -t OLD20 < <(jq -r '.worktrees[0].commits[].sha' "$T/out-320.json")
check "same subjects: diverged, 2 ahead" [ "$status:$(jq -c '[.worktrees[0].relation, .worktrees[0].ahead]' "$T/out-320.json")" = '0:["diverged",2]' ]
SUBJECTS="$(cd "$C" && git log --format=%s "origin/$BASE..origin/agent/issue-320" \
    | grep -Fxvf - <(jq -r '.worktrees[0].commits[].subject' "$SJ20") || true)"
check "the round-1 subject check misses both commits (prints nothing): why it is gone" [ -z "$SUBJECTS" ]
check "commit gate prints both predecessor SHAs" [ "$(gate "$SJ20" "$PATH20" agent/issue-320 | paste -sd,)" = "${OLD20[0]},${OLD20[1]}" ]
N20="$T/ws/agent-issue-320-2"
git -C "$C" worktree add -q -b Yeleup/agent-issue-320-2 "$N20" origin/agent/issue-320
git -C "$N20" cherry-pick "${OLD20[0]}" >/dev/null && git -C "$N20" push -q origin HEAD:agent/issue-320
check "only the first carried over: the gate prints the second" [ "$(gate "$SJ20" "$PATH20" agent/issue-320)" = "${OLD20[1]}" ]
git -C "$N20" cherry-pick "${OLD20[1]}" >/dev/null && git -C "$N20" push -q origin HEAD:agent/issue-320
check "both carried over (clean picks are patch-equivalent): the gate prints nothing" [ -z "$(gate "$SJ20" "$PATH20" agent/issue-320)" ]

# --- 5c. worktrees whose directory is gone (prunable), detached or on a branch, and a present detached one -------
mk319() { # <name> <branch|-> <subject>: a worktree of issue 319 with one unpushed commit
    local w="$T/ws/$1"
    if [ "$2" = - ]; then git -C "$C" worktree add -q --detach "$w" "origin/$BASE"; else git -C "$C" worktree add -q -b "$2" "$w" "origin/$BASE"; fi
    printf '%s\n' "$3" >"$w/$1.txt" && git -C "$w" add "$1.txt" && git -C "$w" commit -qm "$3"
}
mk319 agent-issue-319 - 'feat: 319 detached, directory gone'
mk319 agent-issue-319-2 Yeleup/agent-issue-319-2 'feat: 319 on a branch, directory gone'
mk319 agent-issue-319-3 - 'feat: 319 detached, present'
rm -rf "$T/ws/agent-issue-319" "$T/ws/agent-issue-319-2"
local_refs() { git -C "$C" for-each-ref --format='%(refname) %(objectname)' | { grep -v '^refs/remotes/origin/' || true; }; }
REFS_BEFORE="$(local_refs)"
status=0
(cd "$C" && AGENT_QUEUE_CACHE_DIR="$T/cache" bash "$QUEUE" salvage 319) >"$T/out-319.json" 2>"$T/err-319.log" || status=$?
echo "--- salvage 319: exit $status: $(jq -c '[.worktrees[] | {w: (.path | split("/") | last), missing, local_branch, ahead, bundle: (.saved.bundle != null)}]' "$T/out-319.json")"
check "gone/detached: exit 0; missing, ahead and a bundle for each" \
    [ "$status:$(jq -c '[.worktrees[] | [.missing, .ahead, (.saved.bundle != null)]]' "$T/out-319.json")" = '0:[[true,1,true],[true,1,true],[false,1,true]]' ]
check "local_branch: null when detached" [ "$(jq -c '[.worktrees[].local_branch]' "$T/out-319.json")" = '[null,"Yeleup/agent-issue-319-2",null]' ]
check "no ref added to the clone, no throw-away repository left in the salvage" \
    bash -c '[ "$1" = "$2" ] && [ -z "$(find "$3" -name "*.repo")" ]' _ "$REFS_BEFORE" "$(local_refs)" "$(jq -r .dir "$T/out-319.json")"
mapfile -t SHAS319 < <(jq -r '.worktrees[].head' "$T/out-319.json")
mapfile -t BUNDLES319 < <(jq -r '.worktrees[].saved.bundle' "$T/out-319.json")
git -C "$C" worktree remove --force "$T/ws/agent-issue-319-3"
git -C "$C" worktree prune && git -C "$C" branch -qD Yeleup/agent-issue-319-2
git -C "$C" reflog expire --expire=now --all && git -C "$C" gc -q --prune=now
has_commits() { local s; for s in "${SHAS319[@]}"; do git -C "$C" cat-file -e "$s^{commit}" 2>/dev/null || return 1; done; }
has_none() { local s; for s in "${SHAS319[@]}"; do ! git -C "$C" cat-file -e "$s^{commit}" 2>/dev/null || return 1; done; }
check "after worktree prune and gc the three commits are gone from the clone" has_none
for b in "${BUNDLES319[@]}"; do git -C "$C" bundle verify -q "$b" >/dev/null 2>&1 && git -C "$C" fetch -q "$b" HEAD; done
check "each bundle verifies and brings its commit back" has_commits

# --- 5d. commits that cannot be bundled: non-zero exit, nothing on stdout ----------------------------------------
# The worktree's directory is gone and a blob of its unpushed commit is lost: everything up to `git bundle create`
# works (commits are intact), the bundle cannot be written.
W21="$T/ws/agent-issue-321"
git -C "$C" worktree add -q --detach "$W21" "origin/$BASE"
printf 'lost\n' >"$W21/lost.txt" && git -C "$W21" add lost.txt && git -C "$W21" commit -qm 'feat: 321 blob lost'
LOST="$(git -C "$W21" rev-parse HEAD:lost.txt)"
rm -rf "$W21" && rm -f "$C/.git/objects/${LOST:0:2}/${LOST:2}"
status=0
(cd "$C" && AGENT_QUEUE_CACHE_DIR="$T/cache" bash "$QUEUE" salvage 321) >"$T/out-321.json" 2>"$T/err-321.log" || status=$?
echo "--- salvage 321 (a blob of the unpushed commit deleted): exit $status, stderr:"; cat "$T/err-321.log"
check "commits cannot be bundled: non-zero exit, empty stdout" bash -c '[ "$1" -ne 0 ] && [ ! -s "$2" ]' _ "$status" "$T/out-321.json"
check "the failed bundle left no throw-away repository behind" [ -z "$(find "$T/cache/issue-321" -name '*.repo')" ]
git -C "$C" worktree prune

# --- 5e. only an uncommitted template change: the worktree is not «nothing to keep» until the report accounts for it ---
W22="$T/ws/agent-issue-322"
git -C "$C" worktree add -q -b Yeleup/agent-issue-322 "$W22" "origin/$BASE"
printf 'APP_NAME=check\nNEW_SETTING=\n' >"$W22/.env.example"
status=0
(cd "$C" && AGENT_QUEUE_CACHE_DIR="$T/cache" bash "$QUEUE" salvage 322) >"$T/out-322.json" 2>"$T/err-322.log" || status=$?
echo "--- salvage 322: exit $status: $(jq -c '.worktrees[] | {ahead, commits, changed, untracked, skipped, saved: (.saved | del(.dir))}' "$T/out-322.json")"
check "template only: nothing saved, the path is in skipped" [ "$status:$(jq -c '.worktrees[0] | [.ahead, .changed, .untracked, .skipped, .saved.patch, .saved.untracked, .saved.bundle]' "$T/out-322.json")" = '0:[0,[],[],[".env.example"],null,null,null]' ]
# SKILL.md step 1.4: «nothing to keep» = ahead 0 and changed, untracked, skipped empty.
check "template only: not «nothing to keep» (SKILL.md step 1.4), so the worktree stays" \
    [ "$(jq '.worktrees[0] | .ahead == 0 and (.changed + .untracked + .skipped | length) == 0' "$T/out-322.json")" = false ]
N22="$T/ws/agent-issue-322-2"
git -C "$C" worktree add -q -b Yeleup/agent-issue-322-2 "$N22" "origin/$BASE"
git -C "$N22" push -q origin HEAD:agent/issue-322 && git -C "$C" fetch -q origin   # the takeover's push «at once»
carried() { git -C "$C" log --oneline "origin/$BASE..origin/agent/issue-322" -- .env.example; }   # SKILL.md step 1.5
check "after the first push the commit gate is empty, but no commit carries .env.example yet" \
    bash -c '[ -z "$1" ] && [ -z "$2" ]' _ "$(gate "$(jq -r .dir "$T/out-322.json")/salvage.json" "$(jq -r '.worktrees[0].path' "$T/out-322.json")" agent/issue-322)" "$(carried)"
cp "$W22/.env.example" "$N22/.env.example" && git -C "$N22" commit -qam 'chore: carry the template change' \
    && git -C "$N22" push -q origin HEAD:agent/issue-322 && git -C "$C" fetch -q origin
check "after the implementer carried it over, the coordinator's check shows the commit" [ -n "$(carried)" ]

# --- 6. origin unreachable: fail loudly, print nothing ------------------------------------------------------
git -C "$C" remote set-url origin "$T/missing.git"
status=0
(cd "$C" && AGENT_QUEUE_CACHE_DIR="$T/cache" bash "$QUEUE" salvage 316) >"$T/out-bad.json" 2>"$T/err-bad.log" || status=$?
echo "--- salvage with origin unreachable: exit $status, stderr: $(cat "$T/err-bad.log")"
check "origin unreachable: exit 1, empty stdout" [ "$status:$(wc -c <"$T/out-bad.json")" = "1:0" ]
git -C "$C" remote set-url origin "$T/origin.git"

check "invalid issue number: exit 1" bash -c '! (cd "$1" && bash "$2" salvage abc) 2>/dev/null' _ "$C" "$QUEUE"

check "real caches untouched (no new salvage-* there)" [ "$(real_salvage_dirs)" = "$REAL_BEFORE" ]

echo
if [ "$FAILS" -eq 0 ]; then echo "$PASSED passed, 0 failed (base $BASE)"; else echo "$PASSED passed, $FAILS failed (base $BASE)"; exit 1; fi
