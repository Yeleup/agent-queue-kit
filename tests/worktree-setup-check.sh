#!/usr/bin/env bash
# Check of `agent-queue worktree-setup` (#54): Orca makes the task's worktree with --setup skip, and the kit runs the
# setup itself, synchronously, with its exit code (the owner's fallback «б» of 30.11.2026). Its command is the kit's own
# (the owner's answer of 30.11.2026, option «в»): the key worktree_setup of .agent-queue/config.json — {"run":
# "<command>"}, run as it is in the worktree, or null, the project needs no setup. The key is required: without it
# --check (the starting session, before its claim) and the run refuse with exit 4. The kit reads neither orca.yaml nor
# Orca's settings for it and repeats no rule of Orca: no `orca` call at all, no set -e, no ORCA_* of its own.
#
# Also: a failed setup (loud, silent, too long) is exit 3 with its code; the worktree must be at a commit of
# origin/<base>; a log that cannot be opened is an error before anything runs, and so is a failing jq — never «setup
# failed», «no key» or «no setup» (review round 1, finding 10); a key of a wrong shape is an error of the config.
#
#   bash tests/worktree-setup-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
unset ORCA_ROOT_PATH ORCA_WORKTREE_PATH ORCA_TERMINAL_HANDLE
export HOME="$T/home" FAKE="$T/fake"
mkdir -p "$HOME" "$T/bin" "$FAKE"
REAL_JQ="$(command -v jq)"
export REAL_JQ

# Fake Orca CLI: logs every call to $FAKE/calls and refuses it — the setup of a task's worktree asks Orca for nothing.
cat >"$T/bin/orca" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE/calls"
echo '{"ok":false,"error":{"code":"not_in_this_fake"}}'
exit 1
EOF
# jq that fails, as a broken tool would, when $FAKE/jq-fails names a text of its program; the real jq otherwise.
cat >"$T/bin/jq" <<'EOF'
#!/usr/bin/env bash
if [ -s "$FAKE/jq-fails" ]; then
    for a in "$@"; do [[ "$a" != *"$(cat "$FAKE/jq-fails")"* ]] || { echo "jq: error (fake): out of memory" >&2; exit 5; }; done
fi
exec "$REAL_JQ" "$@"
EOF
chmod +x "$T/bin/orca" "$T/bin/jq"
export PATH="$T/bin:$PATH"

M="$T/shop"
CONFIG="$(jq -n --arg c "$T/cache" '{version: 1, project: "shop", repo: "acme/shop", base_branch: "master", cache_dir: $c,
    tests: {full: "true", recorder: "rec.sh"}, data_rule: "Invented data only.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"}}')"
new_project "$M" "$CONFIG"
# orca.yaml with a setup of its own, for Orca's own worktrees: the kit never runs it for a task's worktree.
printf '%s\n' 'scripts:' '  setup: |' '    touch from-orca-yaml' '  archive: |' '    true' >"$M/orca.yaml"
printf 'prepared\nmain-seen\nran\nslept\nfrom-orca-yaml\n' >"$M/.gitignore"
git -C "$M" add -A && git -C "$M" commit -qm "orca.yaml" && git -C "$M" push -q origin master
L="$T/logs"
mkdir -p "$L"

# setup_key <JSON or «missing»>: the key worktree_setup of the main checkout's config (the kit reads the file there).
setup_key() {
    if [ "$1" = missing ]; then
        jq 'del(.worktree_setup)' <<<"$CONFIG" >"$M/.agent-queue/config.json"
    else
        jq --argjson v "$1" '.worktree_setup = $v' <<<"$CONFIG" >"$M/.agent-queue/config.json"
    fi
}
# fresh <name>: a worktree of the main checkout at origin/master (as Orca makes one with --setup skip): sets W.
fresh() {
    W="$T/ws/$1"
    git -C "$M" fetch -q origin master
    git -C "$M" worktree add -q --detach "$W" origin/master
}
# setup_run <log name> [env...]: `agent-queue worktree-setup <W> <log>` in the main checkout.
setup_run() {
    local log="$L/$1"
    shift
    : >"$FAKE/calls"
    (cd "$M" && env "$@" bash "$AQ" worktree-setup "$W" "$log" >"$T/out" 2>"$T/err") && CODE=0 || CODE=$?
    OUT="$(cat "$T/out")" ERR="$(cat "$T/err")"
}
check_run() {
    : >"$FAKE/calls"
    (cd "$M" && bash "$AQ" worktree-setup --check >"$T/out" 2>"$T/err") && CODE=0 || CODE=$?
    OUT="$(cat "$T/out")" ERR="$(cat "$T/err")"
}
# fields <JSON> <key>...: the values of the keys, joined by one blank.
fields() {
    local json="$1"
    shift
    jq -r '. as $d | [$ARGS.positional[] | . as $k | $d | .[$k] | tostring] | join(" ")' --args "$@" <<<"$json" 2>/dev/null
}

echo "# the key worktree_setup: its command run by the kit as it is, in the worktree, synchronously, with its exit code"
setup_key '{"run": "echo \"setup of ${PWD##*/}\"; sleep 1; printf \"%s\\n\" \"$PWD\" >prepared; echo <main> >main-seen; env | grep -c \"^ORCA_ROOT_PATH=\\|^ORCA_WORKTREE_PATH=\" >orca-env || true"}'
check_run
check "--check: the command of the config, exit 0 ($CODE: $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -r .check <<<"$OUT")" = true ] && contains "$(jq -r .setup <<<"$OUT")" "echo \"setup of"'
check "--check asked Orca nothing (no orca repo show, no setting of Orca)" [ ! -s "$FAKE/calls" ]
fresh agent-issue-7
setup_run ok.log
check "run: exit 0, its answer names the worktree, the command, exit 0 ($CODE: $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(fields "$OUT" worktree exit timed_out log)" = "$W 0 false $L/ok.log" ] && contains "$(jq -r .setup <<<"$OUT")" "setup of"'
check "… it ran in the worktree, with <main> replaced by the main checkout, as every command of the config" \
    eval '[ "$(cat "$W/prepared")" = "$W" ] && [ "$(cat "$W/main-seen")" = "$M" ]'
check "… as it is: no ORCA_* variable of the kit's own (it repeats no rule of Orca's runner)" [ "$(cat "$W/orca-env")" = 0 ]
check "… its output went to the log" grep -qx "setup of agent-issue-7" "$L/ok.log"
check "… and it was over when the command returned (synchronous): nothing runs on" not pgrep -f "setup of"
check "… orca.yaml's own setup never ran, Orca never asked" eval '[ ! -e "$W/from-orca-yaml" ] && [ ! -s "$FAKE/calls" ]'

echo "# a command that fails — loud, silent, too long — is exit 3 with its code; the log keeps its output"
setup_key '{"run": "echo \"make: *** [bootstrap] Error 2\" >&2; exit 2"}'
fresh agent-issue-8
setup_run loud.log
check "loud failure: exit 3, its code 2 in the answer, its output in the log ($CODE: $ERR)" \
    eval '[ "$CODE" = 3 ] && [ "$(jq -r .exit <<<"$OUT")" = 2 ] && grep -qF "Error 2" "$L/loud.log" && contains "$ERR" "failed (exit 2)"'
setup_key '{"run": "exit 3"}'
fresh agent-issue-9
setup_run silent.log
check "a silent exit 3 — no output at all — is a failure too: exit 3, its code 3 ($CODE)" eval '[ "$CODE" = 3 ] && [ "$(jq -r .exit <<<"$OUT")" = 3 ]'
setup_key '{"run": "false\ntouch prepared"}'
fresh agent-issue-10
setup_run lines.log
check "a command of several lines runs as it is — no set -e of the kit's own: its last line decides, exit 0 ($CODE)" \
    eval '[ "$CODE" = 0 ] && [ -e "$W/prepared" ]'
setup_key '{"run": "sleep 30; touch slept"}'
fresh agent-issue-11
setup_run slow.log AGENT_QUEUE_SETUP_TIMEOUT_SECONDS=1
check "a command longer than its time: stopped, exit 3, code 124, timed_out ($CODE: $OUT)" \
    eval '[ "$CODE" = 3 ] && [ "$(fields "$OUT" exit timed_out)" = "124 true" ] && [ ! -e "$W/slept" ]'

echo "# the command as it is, to its last byte: its trailing line breaks too (#54; review round 1 of ba46118, finding 10)"
# A final «\» before the last line break continues the line in bash; without that line break it is a «\» of its own.
setup_key '{"run": "printf \"%s|\" a b \\\n"}'
check_run
check "--check prints the command byte for byte, its trailing line break included ($CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -j .setup <<<"$OUT" | od -An -c | tr -s " ")" = "$(jq -j .worktree_setup.run "$M/.agent-queue/config.json" | od -An -c | tr -s " ")" ]'
fresh agent-issue-21
setup_run trailing.log
check "run: the final «\\» + line break continues the line, as in the command written — «a|b|», not «a|b|\\|» ($CODE: $(cat "$L/trailing.log"))" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$L/trailing.log")" = "a|b|" ]'
setup_key '{"run": "echo one >>ran\n\n\n"}'
fresh agent-issue-22
setup_run newlines.log
check "a command ending in several line breaks runs, its text intact in the answer ($CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$W/ran")" = one ] && [ "$(jq -j .setup <<<"$OUT" | od -An -c | tr -d " \n")" = "echoone>>ran\\n\\n\\n" ]'

echo "# worktree_setup null: the project needs no setup — nothing runs, exit 0"
setup_key null
check_run
check "--check: setup null, exit 0 ($CODE: $OUT)" eval '[ "$CODE" = 0 ] && [ "$(fields "$OUT" check setup)" = "true null" ]'
fresh agent-issue-12
setup_run none.log
check "run: exit 0, setup null, the log says so, nothing ran — orca.yaml's setup neither ($CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(fields "$OUT" setup exit)" = "null 0" ] && grep -q "worktree_setup is null" "$L/none.log" && [ ! -e "$W/from-orca-yaml" ] && [ ! -s "$FAKE/calls" ]'

echo "# no key worktree_setup: refused, nothing runs — the owner adds it (it is required)"
setup_key missing
check_run
check "--check: exit 4, the reason names the key and what to add ($CODE: ${ERR:0:200})" \
    eval '[ "$CODE" = 4 ] && [ -z "$OUT" ] && contains "$ERR" "no key worktree_setup" && contains "$ERR" "{\"run\": \"<the setup command of a task worktree>\"} or null"'
fresh agent-issue-13
setup_run missing.log
check "run: exit 4, nothing ran, no log written ($CODE)" eval '[ "$CODE" = 4 ] && [ ! -e "$L/missing.log" ] && [ ! -e "$W/from-orca-yaml" ] && [ ! -s "$FAKE/calls" ]'
CODE=0
(cd "$M" && bash "$AQ" config base_branch >/dev/null 2>"$T/err") || CODE=$?
check "… the config without the key still reads for every other command (exit $CODE)" [ "$CODE" = 0 ]

echo "# a key of a wrong shape is an error of the config: exit 1, nothing runs"
fresh agent-issue-14
for bad in '"make setup"' '{}' '{"run": ""}' '{"run": 5}' '[]' 'true'; do
    setup_key "$bad"
    check_run
    check "worktree_setup $bad: --check exit 1, the config names the key ($CODE: ${ERR:0:160})" \
        eval '[ "$CODE" = 1 ] && contains "$ERR" "worktree_setup"'
    setup_run "bad.log"
    check "worktree_setup $bad: run exit 1, nothing ran ($CODE)" eval '[ "$CODE" = 1 ] && [ ! -e "$L/bad.log" ]'
done

echo "# the log is opened before anything runs: one that cannot be written is an error, never «setup failed» (finding 10)"
setup_key '{"run": "touch prepared"}'
fresh agent-issue-15
mkdir -p "$L/dir.log"
setup_run dir.log
check "a log that is a directory: exit 1, the command never ran ($CODE: ${ERR:0:160})" \
    eval '[ "$CODE" = 1 ] && [ ! -e "$W/prepared" ] && contains "$ERR" "Cannot write the log"'

echo "# a failing jq is an error, never «no key» or «no setup» (finding 10)"
fresh agent-issue-16
printf '%s' 'then "missing"' >"$FAKE/jq-fails"
check_run
check "--check with jq failing on the key: exit 1, not 4 ($CODE: ${ERR:0:160})" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
setup_run jqfail.log
check "run with jq failing on the key: exit 1, nothing ran ($CODE)" eval '[ "$CODE" = 1 ] && [ ! -e "$W/prepared" ]'
printf '%s' '{worktree: $w, setup: $x' >"$FAKE/jq-fails"
setup_run jqfail2.log
check "run with jq failing on its answer after the command: exit 1 — an error, never «passed» or «failed» ($CODE: $OUT)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
: >"$FAKE/jq-fails"

echo "# only a fresh state of the task's worktree, at a commit of origin/<base>; never the main checkout or another directory"
fresh agent-issue-20
(cd "$W" && echo task >task.txt && git add task.txt && git commit -qm "task work")
setup_run ahead.log
check "a worktree with commits of its own (not at origin/master): exit 4, nothing ran ($CODE: ${ERR:0:160})" \
    eval '[ "$CODE" = 4 ] && [ ! -e "$W/prepared" ] && contains "$ERR" "not at a commit of origin/master"'
git -C "$W" reset -q --hard origin/master
setup_run reset.log
check "… reset to origin/master (a new attempt under the autopilot): exit 0, it ran ($CODE)" eval '[ "$CODE" = 0 ] && [ -e "$W/prepared" ]'
W="$M"
setup_run main.log
check "the main checkout: an error, exit 1, nothing ran ($CODE)" eval '[ "$CODE" = 1 ] && [ ! -e "$M/prepared" ] && contains "$ERR" "is the main checkout"'
W="$T/elsewhere" && mkdir -p "$W"
setup_run elsewhere.log
check "a directory that is no worktree of this clone: an error, exit 1 ($CODE)" eval '[ "$CODE" = 1 ] && contains "$ERR" "is no worktree of this clone"'

echo "# the kit reads no orca.yaml and no setting of Orca for the setup any more (the owner's answer of 30.11.2026)"
mapfile -t READS < <(grep -nE 'repo show|orca\.yaml|commandSourcePolicy|ORCA_WORKTREE_PATH|ORCA_ROOT_PATH' "$KIT_ROOT/lib/queue.sh" | grep -vE '^[0-9]+:[[:space:]]*#' || true)
check "the code of lib/queue.sh reads no orca.yaml, asks no orca repo show and sets none of Orca's setup variables${READS[0]:+: ${READS[0]}}" [ "${#READS[@]}" = 0 ]
check "lib/worktree-setup.sh (the kit's reader of orca.yaml) is gone" [ ! -e "$KIT_ROOT/lib/worktree-setup.sh" ]
check "doctor reads no orca.yaml for the setup and asks Orca for no setting (no repo show)" \
    eval 'not grep -qE "repo show|aq_effective_setup|scripts\.setup" "$KIT_ROOT/lib/setup.sh"'

finish
