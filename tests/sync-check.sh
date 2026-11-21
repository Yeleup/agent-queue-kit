#!/usr/bin/env bash
# Check of `agent-queue sync-main` and `after-merge-done`: the main checkout moves only by fast-forward — on <base> with
# a clean status its working tree, on another branch only the local <base> ref — and the JSON names what changed. With
# the owner of the merge lock the update is recorded in last-sync.json, the after_merge steps of the config come back
# (if_changed, if_running against a fake docker, notes), an interrupted update is finished by the next call, and
# after-merge-done closes the record only for its owner, its target and the main checkout at it. has-work counts an
# update left open, and a marker of an approved mock-up's deletion (<cache>/mockups/issue-<N>.json), as work only while
# nobody holds the merge lock; a marker directory or a lock it cannot read is exit 2, never «nothing».
#
#   bash tests/sync-check.sh                  base branch master
#   CHECK_BASE=main bash tests/sync-check.sh  base branch main
#
# A bare `origin`, a seed that pushes to it and the main checkout under test, all in a temporary directory.
# bases: master main
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" AGENT_QUEUE_CACHE_DIR="$T/cache"
mkdir -p "$HOME" "$T/bin"
BASE="${CHECK_BASE:-master}"
RECORD="$AGENT_QUEUE_CACHE_DIR/last-sync.json"
OWNER_ID="orca:me"
# The steps of the config: always, on a changed package.json, while a container runs, on both, and a note.
STEPS='[{"run": ["echo always", "make -C <main> reload"]},
    {"if_changed": ["package.json"], "run": ["npm --prefix <main> ci"]},
    {"if_running": "shop-app-1", "run": ["docker exec shop-app-1 php artisan queue:restart"]},
    {"if_changed": ["composer.lock"], "if_running": "shop-app-1", "run": ["composer install"]},
    {"if_changed": ["Dockerfile"], "note": "в основном checkout нужен `make build`"},
    {"if_running": "shop.app-1", "run": ["dotted container step"]}]'

# Fake docker: `docker ps --format {{.Names}}` lists the names in FAKE_RUNNING; FAKE_DOCKER_DOWN fails it.
cat >"$T/bin/docker" <<'EOF'
#!/usr/bin/env bash
[ -z "${FAKE_DOCKER_DOWN:-}" ] || { echo "Cannot connect to the Docker daemon" >&2; exit 1; }
[ "$*" = "ps --format {{.Names}}" ] || { echo "fake docker: unexpected $*" >&2; exit 99; }
for c in ${FAKE_RUNNING:-}; do echo "$c"; done
EOF
# Fake gh for has-work: an empty queue, the owner as the user; nothing ever reaches GitHub.
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
    "api user") echo owner ;;
    "issue list" | "pr list") if [[ "$*" == *from_entries* ]]; then echo '{}'; else echo '[]'; fi ;;
    *) echo "fake gh: unexpected $*" >&2; exit 99 ;;
esac
EOF
chmod +x "$T/bin/gh"
REAL_GIT="$(command -v git)"
REAL_JQ="$(command -v jq)"
# Fake jq, the real one unless $T/jq-has-fail exists: then the question whether a step has if_changed fails.
cat >"$T/bin/jq" <<EOF
#!/usr/bin/env bash
# (Only the planner's own question, the whole program; the config check asks the same inside a bigger program.)
if [ -f "$T/jq-has-fail" ] && [ "\$1" = 'has("if_changed")' ]; then echo "jq: injected" >&2; exit 5; fi
if [ -f "$T/jq-running-fail" ] && [ "\$1" = 'has("if_running")' ]; then echo "jq: injected" >&2; exit 5; fi
exec "$REAL_JQ" "\$@"
EOF
chmod +x "$T/bin/jq"
# Fake git, the real one unless a flag file exists: ff-fail fails the next `merge -q --ff-only`, diff-fail every
# `diff --name-only`, status-fail every `status --porcelain`; steal-on-fetch writes another owner into the merge lock of
# the main checkout at the next `fetch -q origin` (a lease broken while sync-main runs).
cat >"$T/bin/git" <<EOF
#!/usr/bin/env bash
if [ -f "$T/ff-fail" ] && [[ " \$* " == *" merge -q --ff-only "* ]]; then rm -f "$T/ff-fail"; echo "fatal: injected" >&2; exit 128; fi
if [ -f "$T/diff-fail" ] && [[ " \$* " == *" diff --name-only "* ]]; then echo "fatal: injected" >&2; exit 128; fi
if [ -f "$T/status-fail" ] && [[ " \$* " == *" status --porcelain"* ]]; then echo "fatal: injected" >&2; exit 128; fi
if [ -f "$T/steal-on-fetch" ] && [[ " \$* " == *" fetch -q origin "* ]]; then
    rm -f "$T/steal-on-fetch"
    printf 'orca:other\n' >"\$(cat "$T/steal-lock")"
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$T/bin/docker" "$T/bin/git"
export PATH="$T/bin:$PATH"

# world <base>: origin, a seed on <base> with the config committed, and the main checkout M cloned from origin.
world() {
    local base="$1"
    W="$T/w$((${W_COUNT:-0} + 1))"
    W_COUNT=$((${W_COUNT:-0} + 1))
    git init -q --bare -b "$base" "$W/origin.git"
    git init -q -b "$base" "$W/seed"
    mkdir -p "$W/seed/.agent-queue"
    jq -n --arg base "$base" --argjson steps "$STEPS" '{version: 1, project: "shop", repo: "acme/shop", base_branch: $base,
        tests: {full: "make test"}, data_rule: "No real data.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"},
        after_merge: $steps}' >"$W/seed/.agent-queue/config.json"
    echo one >"$W/seed/app.txt"
    git -C "$W/seed" add -A
    git -C "$W/seed" commit -q -m one
    git -C "$W/seed" remote add origin "$W/origin.git"
    git -C "$W/seed" push -q origin "HEAD:refs/heads/$base"
    git clone -q -b "$base" "$W/origin.git" "$W/main"
    M="$W/main"
    rm -f "$RECORD"
}
# push <commands>: the seed commits the change of the commands on its base and pushes it.
push() {
    (cd "$W/seed" && eval "$1" && git add -A && git commit -q -m change && git push -q origin HEAD)
}
sync() {
    CODE=0
    OUT="$(cd "$M" && bash "$AQ" sync-main "$@" 2>"$T/err")" || CODE=$?
}
# done_ <args>: after-merge-done in the main checkout; sets CODE.
done_() {
    CODE=0
    (cd "$M" && bash "$AQ" after-merge-done "$@") >/dev/null 2>"$T/err" || CODE=$?
}
lock() { printf '%s\n' "$1" >"$M/.git/agent-merge.lock"; }
runs() { jq -r '[.steps[].run] | join(" | ")' <<<"$OUT"; }
rec() { jq -r "$1" "$RECORD"; }
f() { jq -r "$1" <<<"$OUT"; }

echo "# pulled, up-to-date"
world "$BASE"
old="$(git -C "$M" rev-parse HEAD)"
push "mkdir -p database/migrations resources/js && echo m >database/migrations/2026_x.php && echo '{}' >package.json && echo j >resources/js/a.js"
new="$(git -C "$W/seed" rev-parse HEAD)"
sync
same "0 pulled $BASE $old $new" "$CODE $(f .action) $(f .branch) $(f .old) $(f .new)" "a clean main checkout on $BASE is fast-forwarded"
same '["database/migrations/2026_x.php"] false true true false' "$(f '.migrations | tojson') $(f .composer) $(f .npm) $(f .front) $(f .image)" \
    "the changed migrations and the npm and front flags"
same "$new" "$(git -C "$M" rev-parse HEAD)" "HEAD is the new commit"
sync
same "up-to-date $new $new" "$(f .action) $(f .old) $(f .new)" "nothing new: up-to-date"

echo "# dirty, ref-only, diverged"
push "echo two >app.txt"
touch "$M/untracked.txt"
sync
same "dirty $new" "$(f .action) $(git -C "$M" rev-parse HEAD)" "an untracked file: dirty, nothing moves"
rm "$M/untracked.txt"
git -C "$M" switch -q -c feature
sync
newer="$(git -C "$W/seed" rev-parse HEAD)"
same "ref-only feature $newer" "$(f .action) $(f .branch) $(git -C "$M" rev-parse "refs/heads/$BASE")" \
    "on another branch: only the local $BASE ref moves"
git -C "$M" switch -q "$BASE"
echo local >"$M/local.txt"
git -C "$M" add local.txt
git -C "$M" commit -q -m local
push "echo three >app.txt"
sync
same "diverged" "$(f .action)" "a local commit on $BASE: diverged"

echo "# a base branch called «tag», next to a tag of the same name"
world tag
git -C "$W/seed" tag -a tag -m "a tag called tag"
git -C "$W/seed" push -q origin refs/tags/tag
push "echo moved >app.txt"
new="$(git -C "$W/seed" rev-parse HEAD)"
git -C "$M" fetch -q --tags origin
sync
same "0 pulled $new" "$CODE $(f .action) $(git -C "$M" rev-parse refs/heads/tag)" "base «tag»: fast-forwarded as a branch"
git -C "$M" switch -q -c feature
push "echo again >app.txt"
new="$(git -C "$W/seed" rev-parse HEAD)"
sync
same "ref-only $new" "$(f .action) $(git -C "$M" rev-parse refs/heads/tag)" "base «tag», another branch checked out: ref-only"


echo "# with the owner of the merge lock: the record and the after_merge steps"
world "$BASE"
lock "$OWNER_ID"
old="$(git -C "$M" rev-parse HEAD)"
push "echo '{}' >package.json && echo m >Dockerfile"
target="$(git -C "$W/seed" rev-parse HEAD)"
sync "$OWNER_ID"
same "0 pulled" "$CODE $(f .action)" "sync-main <owner>: pulled"
same "echo always | make -C '$M' reload | npm --prefix '$M' ci" "$(runs)" \
    "steps: the unconditional ones and the one for the changed package.json, <main> replaced; the container ones not (nothing runs)"
same '[0,1,2]' "$(f '[.steps[].i] | tojson')" "steps are numbered for --failed"
same "$M" "$(f '.steps[0].cwd')" "every step runs in the main checkout"
same '["в основном checkout нужен `make build`"]' "$(f '.notes | tojson')" "the note for the changed Dockerfile"
same "false $old $target $OWNER_ID 3" "$(rec '"\(.completed) \(.old) \(.target) \(.owner) \(.steps | length)"')" \
    "last-sync.json holds the open update with its steps"
done_ "$OWNER_ID" "$target"
same "0 true []" "$CODE $(rec '"\(.completed) \(.failed | tojson)"')" "after-merge-done closes it"
done_ "$OWNER_ID" "$target"
same 1 "$CODE" "a late after-merge-done exits 1"
same true "$(rec .completed)" "and leaves the record as it is"

FAKE_RUNNING="shop-app-1" push "echo again >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
FAKE_RUNNING="shop-app-1" sync "$OWNER_ID"
same "echo always | make -C '$M' reload | docker exec shop-app-1 php artisan queue:restart" "$(runs)" \
    "if_running: the step of a running container; if_changed and if_running together need both"
done_ "$OWNER_ID" "$target"
push "echo '{\"x\":1}' >composer.lock"
target="$(git -C "$W/seed" rev-parse HEAD)"
FAKE_RUNNING="shop-app-1" sync "$OWNER_ID"
same "echo always | make -C '$M' reload | docker exec shop-app-1 php artisan queue:restart | composer install" "$(runs)" \
    "both conditions hold: the step comes"
done_ "$OWNER_ID" "$target" --failed 3 --failed 1
same '["make -C '"'$M'"' reload","composer install"]' "$(rec '[.failed[].run] | tojson')" "--failed keeps the failed steps in the record"
push "echo more >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
FAKE_DOCKER_DOWN=1 sync "$OWNER_ID"
same "1 false 0" "$CODE $(rec .completed) $(rec '.steps | length')" \
    "docker down: an error, the update recorded but not planned — no condition is guessed"
FAKE_RUNNING="shop-app-1" sync "$OWNER_ID"
check "docker back: the next sync-main plans it, the container step included" \
    eval '[ "$CODE" = 0 ] && [ "$(f .action)" = pulled ] && contains "$(runs)" "queue:restart" && contains "$(f .notes[0])" "продолжено"'
done_ "$OWNER_ID" "$target" --failed 7
same 1 "$CODE" "after-merge-done with a step that is not in the record exits 1"
done_ "orca:other" "$target"
same "1 false" "$CODE $(rec .completed)" "after-merge-done of another owner exits 1, the record stays open"
done_ "$OWNER_ID" "$old"
same "1 false" "$CODE $(rec .completed)" "after-merge-done of another target exits 1, the record stays open"
done_ "$OWNER_ID" "$target"
same "0 true" "$CODE $(rec .completed)" "the owner's own confirmation closes it"

FAKE_RUNNING="shop-app-1" push "echo dots >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
FAKE_RUNNING="shop-app-1" sync "$OWNER_ID"
check "a container named shop-app-1 does not satisfy if_running shop.app-1 (names compared literally)" not contains "$(runs)" "dotted"
done_ "$OWNER_ID" "$target"
push "echo dots2 >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
FAKE_RUNNING="shop.app-1" sync "$OWNER_ID"
check "the container shop.app-1 itself does" contains "$(runs)" "dotted container step"
done_ "$OWNER_ID" "$target"

echo "# sync-open: an open update, and whether anybody is finishing it"
push "echo so >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
sync "$OWNER_ID"
so() { CODE=0; OUT="$(cd "$M" && bash "$AQ" sync-open 2>/dev/null)" || CODE=$?; }
so
same "0 false $target" "$CODE $(f .abandoned) $(f .record.target)" "while the coordinator holds the merge lock: open, not abandoned"
rm -f "$M/.git/agent-merge.lock"
so
same "0 true" "$CODE $(f .abandoned)" "the merge lock gone: abandoned"
CODE=0
(cd "$M" && bash "$AQ" has-work) >/dev/null 2>&1 || CODE=$?
check "has-work answers «work» for an abandoned update, though gh has nothing to claim (exit $CODE)" [ "$CODE" = 0 ]
lock "$OWNER_ID"
touch -d '-2 hours' "$M/.git/agent-merge.lock"
so
same "0 true" "$CODE $(f .abandoned)" "a merge lock not renewed for 60 minutes: abandoned too"
lock "$OWNER_ID"
done_ "$OWNER_ID" "$target"
so
same 3 "$CODE" "closed: sync-open exits 3"

echo "# has-work and the marker of an approved mock-up's deletion (<cache>/mockups/issue-<N>.json)"
MK="$AGENT_QUEUE_CACHE_DIR/mockups"
hw() { CODE=0; (cd "$M" && bash "$AQ" has-work) >/dev/null 2>"$T/hw.err" || CODE=$?; }
hw
same 1 "$CODE" "no marker directory, nothing to claim: has-work answers 1, as before"
mkdir -p "$MK"
hw
same 1 "$CODE" "an empty marker directory: 1"
printf '{}\n' >"$MK/issue-77.json.broken"
printf '{}\n' >"$MK/issue-78.json.Ab12Cd"
mkdir "$MK/issue-79.json"
hw
same 1 "$CODE" "a marker set aside (.broken), one half-written (a temporary name) and a directory of a marker's name: 1"
printf '{"issue":77}\n' >"$MK/issue-77.json"
lock "$OWNER_ID"
hw
same 1 "$CODE" "a marker while a coordinator holds the merge lock (it is between its marker and its deletion): 1"
rm -f "$M/.git/agent-merge.lock"
hw
same 0 "$CODE" "a marker and nobody holding the merge lock: «work», though gh has nothing to claim"
lock "$OWNER_ID"
touch -d '-2 hours' "$M/.git/agent-merge.lock"
hw
same 0 "$CODE" "a marker and a merge lock not renewed for 60 minutes: «work» too"
rm -f "$M/.git/agent-merge.lock"
chmod 000 "$MK"
hw
chmod 700 "$MK"
check "a marker directory that cannot be read: has-work exits 2 and says so, never «nothing» (exit $CODE)" \
    eval '[ "$CODE" = 2 ] && grep -q "Cannot read $MK" "$T/hw.err"'
printf 'garbage\n' >"$M/.git/agent-merge.lock"
chmod 000 "$M/.git/agent-merge.lock"
hw
chmod 600 "$M/.git/agent-merge.lock"
rm -f "$M/.git/agent-merge.lock"
same 2 "$CODE" "a marker and a merge lock that cannot be read: has-work exits 2"
rm -rf "$MK"
printf 'not a directory\n' >"$MK"
hw
same 2 "$CODE" "a file where the marker directory belongs: has-work exits 2"
rm -f "$MK"
hw
same 1 "$CODE" "the marker gone: 1 again"
lock "$OWNER_ID"
cp "$RECORD" "$T/record.keep"
printf 'broken\n' >"$RECORD"
so
same 1 "$CODE" "a broken last-sync.json: sync-open exits 1 (an error), not 3 (none)"
cp "$T/record.keep" "$RECORD"

echo "# a planned update is finished with the recorded steps, never planned again"
FAKE_RUNNING="shop-app-1" push "echo stop >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
FAKE_RUNNING="shop-app-1" sync "$OWNER_ID"
check "planned while the container runs: its step is in the plan" contains "$(runs)" "queue:restart"
# The coordinator ran a step that stopped the container, then died; the next one finishes the update.
sync "$OWNER_ID"
check "the next sync-main returns the recorded steps, the container step included, though it no longer runs" \
    eval '[ "$CODE" = 0 ] && [ "$(f .action)" = pulled ] && contains "$(runs)" "queue:restart" && contains "$(f .notes[0])" "шаги из записи"'
done_ "$OWNER_ID" "$target"

echo "# without the update of the working tree there are no steps and no record"
push "echo dirty-case >app.txt"
touch "$M/untracked.txt"
before="$(cat "$RECORD")"
sync "$OWNER_ID"
same "dirty [] $before" "$(f .action) $(f '.steps | tojson') $(cat "$RECORD")" "dirty: no steps, the record untouched"
rm "$M/untracked.txt"
git -C "$M" switch -q -c feature
sync "$OWNER_ID"
same "ref-only [] $before" "$(f .action) $(f '.steps | tojson') $(cat "$RECORD")" "ref-only: no steps, the record untouched"
git -C "$M" switch -q "$BASE"
git -C "$M" branch -q -D feature
push "echo plain >app.txt"
sync
same "pulled [] [] $before" "$(f .action) $(f '.steps | tojson') $(f '.notes | tojson') $(cat "$RECORD")" \
    "without <owner>: pulled as before, no steps, no record"
lock "orca:other"
sync "$OWNER_ID"
same 1 "$CODE" "sync-main <owner> while another coordinator holds the merge lock exits 1"
lock "$OWNER_ID"

echo "# an update interrupted before and after the fast-forward"
old="$(git -C "$M" rev-parse HEAD)"
push "echo '{\"y\":2}' >package.json"
target="$(git -C "$W/seed" rev-parse HEAD)"
touch "$T/ff-fail"
sync "$OWNER_ID"
same "1 $old false $target" "$CODE $(git -C "$M" rev-parse HEAD) $(rec .completed) $(rec .target)" \
    "the fast-forward fails: exit 1 (not «diverged»), HEAD where it was, the intent recorded"
sync "$OWNER_ID"
check "the next sync-main finishes it: fast-forward, the steps, a note (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(f .action)" = pulled ] && [ "$(git -C "$M" rev-parse HEAD)" = "$target" ] && contains "$(runs)" "npm --prefix" && contains "$(f .notes[0])" "продолжено"'
sync "$OWNER_ID"
check "sync-main again before after-merge-done (the coordinator died after the fast-forward): the same steps" \
    eval '[ "$CODE" = 0 ] && [ "$(f .action)" = pulled ] && contains "$(runs)" "npm --prefix" && [ "$(rec .completed)" = false ]'
done_ "$OWNER_ID" "$target"
same "0 true" "$CODE $(rec .completed)" "then after-merge-done closes it"

echo "# an open update the next call cannot finish"
old="$(git -C "$M" rev-parse HEAD)"
push "echo held >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
sync "$OWNER_ID"
echo local >"$M/local.txt"
git -C "$M" add local.txt
git -C "$M" commit -q -m local
sync "$OWNER_ID"
check "HEAD is neither old nor target: pending, no steps, a note for the owner, the record kept" \
    eval '[ "$CODE" = 0 ] && [ "$(f .action)" = pending ] && [ "$(f ".steps | length")" = 0 ] && contains "$(f .notes[0])" "HEAD другой" && [ "$(rec .completed)" = false ]'
git -C "$M" reset -q --hard "$target"
touch "$M/untracked.txt"
sync "$OWNER_ID"
check "the main checkout is dirty: pending, no steps, the record kept" \
    eval '[ "$(f .action)" = pending ] && [ "$(f ".steps | length")" = 0 ] && contains "$(f .notes[0])" "не чистый" && [ "$(rec .completed)" = false ]'
rm "$M/untracked.txt"
done_ "$OWNER_ID" "$target"
same "0 true" "$CODE $(rec .completed)" "with the checkout back at target the owner closes it"
printf 'not json\n' >"$RECORD"
sync "$OWNER_ID"
same 1 "$CODE" "a broken last-sync.json is an error, not «no record»"
rm -f "$RECORD"

echo "# a failing git, a broken record, a lease broken meanwhile, no network: errors or a recovery, never a guess"
push "echo d >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
touch "$T/diff-fail"
sync "$OWNER_ID"
rm -f "$T/diff-fail"
same "1 false 0" "$CODE $(rec .completed) $(rec '.steps | length')" "git diff fails while planning: an error, the update stays open"
sync "$OWNER_ID"
same "0 pulled false" "$CODE $(f .action) $(rec .completed)" "git back: the next sync-main plans it"
done_ "$OWNER_ID" "$target"
push "echo s >app.txt"
before="$(cat "$RECORD")"
touch "$T/status-fail"
sync "$OWNER_ID"
rm -f "$T/status-fail"
same "1 $before" "$CODE $(cat "$RECORD")" "git status fails: an error, never «clean»; nothing recorded"
: >"$RECORD"
sync "$OWNER_ID"
same 1 "$CODE" "an empty last-sync.json is an error, not «no record»"
printf '%s\n' "$before" >"$RECORD"
printf '%s\n' "$M/.git/agent-merge.lock" >"$T/steal-lock"
touch "$T/steal-on-fetch"
old="$(git -C "$M" rev-parse HEAD)"
sync "$OWNER_ID"
same "1 $old $before" "$CODE $(git -C "$M" rev-parse HEAD) $(cat "$RECORD")" \
    "the lease broken while sync-main fetched: exit 1, the main checkout and the record untouched"
lock "$OWNER_ID"
sync "$OWNER_ID"
target="$(git -C "$M" rev-parse HEAD)"
same "0 pulled false" "$CODE $(f .action) $(rec .completed)" "with the lock back: pulled and recorded"
git -C "$M" remote set-url origin "$W/missing.git"
sync "$OWNER_ID"
check "origin unreachable with the update open: finished from the record, no fetch needed" \
    eval '[ "$CODE" = 0 ] && [ "$(f .action)" = pulled ] && contains "$(f .notes[0])" "продолжено"'
git -C "$M" remote set-url origin "$W/origin.git"
done_ "$OWNER_ID" "$target"
push "echo f >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
sync "$OWNER_ID"
git -C "$M" switch -q -c feature2
echo feature >"$M/feature.txt"
git -C "$M" add feature.txt
git -C "$M" commit -q -m feature
sync "$OWNER_ID"
same "pending $target $target" "$(f .action) $(f .new) $(f .old)" \
    "the update open, another branch checked out: pending; old and new are the local $BASE before and after, not that branch"
git -C "$M" switch -q "$BASE"
done_ "$OWNER_ID" "$target"

echo "# a step condition that cannot be read, a checkout made dirty by the fast-forward"
push "echo h >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
touch "$T/jq-has-fail"
sync "$OWNER_ID"
rm -f "$T/jq-has-fail"
same "error false false" "$([ "$CODE" != 0 ] && echo error || echo "$CODE") $(rec .completed) $(rec .planned)" \
    "jq fails on a step's condition: an error (exit $CODE), the update open and unplanned"
sync "$OWNER_ID"
same "0 pulled true" "$CODE $(f .action) $(rec .planned)" "jq back: planned"
done_ "$OWNER_ID" "$target"
push "echo h2 >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
touch "$T/jq-running-fail"
sync "$OWNER_ID"
rm -f "$T/jq-running-fail"
same "error false false" "$([ "$CODE" != 0 ] && echo error || echo "$CODE") $(rec .completed) $(rec .planned)" \
    "jq fails on whether a step has if_running: an error (exit $CODE), the update open and unplanned"
sync "$OWNER_ID"
done_ "$OWNER_ID" "$target"
same "0 true" "$CODE $(rec .completed)" "then planned and closed"
printf '#!/bin/sh\ntouch made-by-hook.txt\n' >"$M/.git/hooks/post-merge"
chmod +x "$M/.git/hooks/post-merge"
push "echo i >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
sync "$OWNER_ID"
check "the fast-forward leaves the checkout dirty: pending, nothing planned, a note for the owner (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(f .action)" = pending ] && [ "$(f ".steps | length")" = 0 ] && contains "$(f .notes[0])" "не решены" && [ "$(rec .planned)" = false ]'
done_ "$OWNER_ID" "$target"
same "1 false" "$CODE $(rec .completed)" "after-merge-done refuses an update whose steps were never planned"
rm -f "$M/.git/hooks/post-merge" "$M/made-by-hook.txt"
sync "$OWNER_ID"
same "0 pulled true" "$CODE $(f .action) $(rec .planned)" "the checkout clean again: the next sync-main plans it"
done_ "$OWNER_ID" "$target"
same "0 true" "$CODE $(rec .completed)" "and it closes"

echo "# without <owner>: never past an open update of the kit; a branch name with quotes"
push "echo legacy >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
sync "$OWNER_ID"
push "echo legacy2 >app.txt"
head_before="$(git -C "$M" rev-parse HEAD)"
sync
same "1 $head_before false" "$CODE $(git -C "$M" rev-parse HEAD) $(rec .completed)" \
    "sync-main without <owner> while the kit's update is open: exit 1, the checkout and the record untouched"
done_ "$OWNER_ID" "$target"
sync
same "0 pulled" "$CODE $(f .action)" "once closed, the old call works as before"
git -C "$M" switch -q -c 'feature/"ui"'
push "echo q >app.txt"
sync
check "a checked-out branch named feature/\"ui\": valid JSON naming it (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -r .branch <<<"$OUT")" = "feature/\"ui\"" ]'
git -C "$M" switch -q "$BASE"
git -C "$M" branch -q -D 'feature/"ui"'

echo "# without <owner>, the old precedence of dirty"
touch "$M/untracked.txt"
sync
same dirty "$(f .action)" "on $BASE, up to date but dirty: dirty"
echo local2 >"$M/local2.txt"
git -C "$M" add local2.txt
git -C "$M" commit -q -m local2
push "echo g >app.txt"
sync
same dirty "$(f .action)" "on $BASE, diverged and dirty: dirty"
rm "$M/untracked.txt"
git -C "$M" reset -q --hard "refs/remotes/origin/$BASE"

echo "# git failures are errors, not «diverged»"
push "echo wt >app.txt"
target="$(git -C "$W/seed" rev-parse HEAD)"
git -C "$M" switch -q -c feature
git -C "$M" worktree add -q "$W/other" "$BASE"
sync "$OWNER_ID"
same 1 "$CODE" "the local $BASE is checked out in another worktree: moving it fails, exit 1"
git -C "$M" worktree remove --force "$W/other"
sync "$OWNER_ID"
same "0 ref-only $target" "$CODE $(f .action) $(git -C "$M" rev-parse "refs/heads/$BASE")" "without it: ref-only"

finish
