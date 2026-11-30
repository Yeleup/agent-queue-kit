#!/usr/bin/env bash
# Check of `agent-queue worktree-setup` (#54, the owner's fallback «б» of 30.11.2026): Orca makes the task's worktree with
# --setup skip, and the kit runs the project's setup itself, synchronously, with its exit code. Which setup — Orca's own
# rule over public answers: the repository's setting in Orca (`orca repo show`: hookSettings.scripts.setup and
# commandSourcePolicy) and scripts.setup of orca.yaml, read only in its simple form; anything else refused with the line
# and the reason, never guessed. The setup runs as Orca's runner would: bash with set -e, in the worktree, with
# ORCA_ROOT_PATH and ORCA_WORKTREE_PATH, its output into the log, at most AGENT_QUEUE_SETUP_TIMEOUT_SECONDS.
#
# The cases of review round 1 of the new count: an orca.yaml Orca cannot parse beside a setup of the repository's own
# setting — Orca would still run that setup (local-only), and the kit does the same and waits for it; a setup runner
# that cannot be written — Orca only logs it and starts the agent at once, the kit stops with an error and runs nothing.
# Also: a failed setup (loud, silent, under set -e, too long) is exit 3 with its code; the worktree must be at a commit
# of origin/<base>; Orca failing or answering no repository is an error, never «no setup»; --check reads origin/<base>'s
# orca.yaml, not the main checkout's file.
#
#   bash tests/worktree-setup-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake"
mkdir -p "$HOME" "$T/bin" "$FAKE"

# Fake Orca CLI: `repo show --repo path:<M> --json` answers $FAKE/repo.json (nothing when it is missing) with exit
# $FAKE/repo.code (0); every call is logged to $FAKE/calls. Anything else is an error of this fake.
cat >"$T/bin/orca" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE/calls"
case "$1 ${2:-}" in
    "repo show") [ ! -f "$FAKE/repo.json" ] || cat "$FAKE/repo.json"; exit "$(cat "$FAKE/repo.code" 2>/dev/null || echo 0)" ;;
    *) echo '{"ok":false,"error":{"code":"not_in_this_fake"}}'; exit 1 ;;
esac
EOF
chmod +x "$T/bin/orca"
export PATH="$T/bin:$PATH"

M="$T/shop"
new_project "$M" "$(jq -n --arg c "$T/cache" '{version: 1, project: "shop", repo: "acme/shop", base_branch: "master", cache_dir: $c,
    tests: {full: "true", recorder: "rec.sh"}, data_rule: "Invented data only.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"}}')"
L="$T/logs"
mkdir -p "$L"

# repo <setup> [<commandSourcePolicy>]: the answer of `orca repo show --json` (Orca 1.4.282's keys, values invented).
repo() {
    jq -n --arg s "$1" --arg p "${2:-}" '{id: "1", ok: true, result: {repo: {id: "repo-1", path: "/srv/shop", kind: "git",
        hookSettings: ({mode: "auto", setupRunPolicy: "run-by-default", setupAgentStartupPolicy: "start-immediately", scripts: {setup: $s, archive: ""}}
            + (if $p == "" then {} else {commandSourcePolicy: $p} end))}}}' >"$FAKE/repo.json"
    echo 0 >"$FAKE/repo.code"
}
# base <orca.yaml or nothing>: origin/master with that orca.yaml (an empty argument: no file).
base() {
    if [ -n "$1" ]; then printf '%s' "$1" >"$M/orca.yaml" && git -C "$M" add orca.yaml; else git -C "$M" rm -q --ignore-unmatch orca.yaml; fi
    git -C "$M" commit -q --allow-empty -m base && git -C "$M" push -q origin master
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
# fields <JSON> <key>...: the values of the keys, joined by one blank.
fields() {
    local json="$1"
    shift
    jq -r '[$ARGS.positional[] as $k | input | .[$k] | tostring] | join(" ")' --args "$@" <<<"$(printf '%s\n' "$json"; for _ in "$@"; do printf '%s\n' "$json"; done)" 2>/dev/null
}
check_run() {
    : >"$FAKE/calls"
    (cd "$M" && bash "$AQ" worktree-setup --check >"$T/out" 2>"$T/err") && CODE=0 || CODE=$?
    OUT="$(cat "$T/out")" ERR="$(cat "$T/err")"
}

# The setup of the project: it writes what it saw into the worktree (prepared) and says so.
SETUP_OK="$(printf '%s\n' 'scripts:' '  setup: |' '    echo "setup of ${PWD##*/}"' '    # a comment line of the block is a line of the script' \
    '    printf "root=%s\nworktree=%s\npwd=%s\n" "$ORCA_ROOT_PATH" "$ORCA_WORKTREE_PATH" "$PWD" >prepared' '' '  archive: |' '    true' \
    'setupAgentStartupPolicy: start-immediately')"

echo "# the setup of orca.yaml, run by the kit in the worktree, synchronously, with its exit code"
base "$SETUP_OK"
repo ""
check_run
check "--check: the setup of orca.yaml of origin/master, exit 0 ($CODE: $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(fields "$OUT" check base source policy)" = "true origin/master orca.yaml shared-only" ] && [ "$(jq -r .setup <<<"$OUT" | head -n 1)" = "echo \"setup of \${PWD##*/}\"" ]'
check "--check asked Orca for the repository's setting by the main checkout's path" [ "$(cat "$FAKE/calls")" = "repo show --repo path:$M --json" ]
fresh agent-issue-7
setup_run ok.log
check "run: exit 0, its answer names the worktree, orca.yaml, exit 0 ($CODE: $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(fields "$OUT" worktree source exit timed_out log)" = "$W orca.yaml 0 false $L/ok.log" ]'
check "… it ran in the worktree, with ORCA_ROOT_PATH (the main checkout) and ORCA_WORKTREE_PATH (the worktree)" \
    eval '[ "$(cat "$W/prepared")" = "$(printf "root=%s\nworktree=%s\npwd=%s" "$M" "$W" "$W")" ]'
check "… its output went to the log" grep -qx "setup of agent-issue-7" "$L/ok.log"
check "… and it was over when the command returned (synchronous): nothing runs on" not pgrep -f "$L/ok.log.runner.sh"

echo "# a setup that fails — loud, silent, under set -e, too long — is exit 3 with its code; the log keeps its output"
base "$(printf '%s\n' 'scripts:' '  setup: |' '    echo "make: *** [bootstrap] Error 2" >&2' '    exit 2')"
fresh agent-issue-8
setup_run loud.log
check "loud failure: exit 3, its code 2 in the answer, its output in the log ($CODE: $ERR)" \
    eval '[ "$CODE" = 3 ] && [ "$(jq -r .exit <<<"$OUT")" = 2 ] && grep -qF "Error 2" "$L/loud.log" && contains "$ERR" "failed (exit 2)"'
base "$(printf '%s\n' 'scripts:' '  setup: |' '    exit 3')"
fresh agent-issue-9
setup_run silent.log
check "a silent exit 3 — no output at all — is a failure too: exit 3, its code 3 ($CODE)" eval '[ "$CODE" = 3 ] && [ "$(jq -r .exit <<<"$OUT")" = 3 ]'
base "$(printf '%s\n' 'scripts:' '  setup: |' '    false' '    touch after-false')"
fresh agent-issue-10
setup_run sete.log
check "set -e, as Orca's runner: a failing line stops the setup, exit 3 ($CODE), nothing after it ran" \
    eval '[ "$CODE" = 3 ] && [ "$(jq -r .exit <<<"$OUT")" = 1 ] && [ ! -e "$W/after-false" ]'
base "$(printf '%s\n' 'scripts:' '  setup: |' '    sleep 30' '    touch slept')"
fresh agent-issue-11
setup_run slow.log AGENT_QUEUE_SETUP_TIMEOUT_SECONDS=1
check "a setup longer than its time: stopped, exit 3, code 124, timed_out ($CODE: $OUT)" \
    eval '[ "$CODE" = 3 ] && [ "$(fields "$OUT" exit timed_out)" = "124 true" ] && [ ! -e "$W/slept" ]'

echo "# orca.yaml is read only in its simple form: anything else is refused with the line, nothing runs"
# refused <name> <orca.yaml, printf %b> <the reason after «orca.yaml, »>: --check refuses it with that line and reason.
refused() {
    REFUSED_WHY="orca.yaml, $3"
    base "$(printf '%b' "$2")"
    check_run
    check "--check, $1: exit 4, «$REFUSED_WHY…» ($CODE: ${ERR:0:200})" eval '[ "$CODE" = 4 ] && contains "$ERR" "$REFUSED_WHY"'
}
refused quoted 'scripts:\n  setup: "make bootstrap"\n' 'line 2: a quoted or special value of setup'
refused folded 'scripts:\n  setup: >\n    make\n' 'line 2: a block of setup other than'
refused tab 'scripts:\n\tsetup: make\n' 'line 2: a tab in the indentation'
refused flow 'scripts: {setup: make}\n' 'line 1: «scripts:» with a value on its own line'
refused twice 'scripts:\n  setup: |\n    make\n  setup: |\n    make again\n' 'line 4: the key «scripts.setup» a second time'
refused continued 'scripts:\n  setup: make\n    bootstrap\n' 'line 3: the value of setup goes on'
refused less 'scripts:\n  setup: |\n    make\n   bootstrap\n' 'line 4: a line of the block of setup indented less'
refused marker '---\nscripts:\n  setup: |\n    make\n' 'line 1: a YAML document marker'
refused comment 'scripts:\n  setup: make # bootstrap\n' 'line 2: « #» or «: » in the one-line value'
base "$(printf '%s\n' 'scripts:' '  setup: "touch prepared"')"
fresh agent-issue-12
setup_run refused.log
check "run with an unreadable orca.yaml: exit 4, nothing ran ($CODE: ${ERR:0:160})" eval '[ "$CODE" = 4 ] && [ ! -e "$W/prepared" ] && [ ! -e "$L/refused.log.runner.sh" ]'
base "$(printf '%s\n' 'scripts:' '  setup: |' '    #!/usr/bin/env bash' '    touch prepared')"
check_run
check "a setup that starts with «#!»: exit 4 — the kit runs its lines with bash and set -e, as Orca's runner does ($CODE)" \
    eval '[ "$CODE" = 4 ] && contains "$ERR" "starts with «#!»"'
base "$(printf '%s\n' 'worktree:' '  base: x' 'scripts:' '  archive: |' '    true' '  setup: make bootstrap' 'other: 1')"
check_run
check "a one-line plain setup among other keys: read ($CODE: $OUT)" eval '[ "$CODE" = 0 ] && [ "$(jq -r .setup <<<"$OUT")" = "make bootstrap" ]'
base "$(printf '%s\n' 'scripts:' '  archive: |' '    true' '  setup: ~')"
check_run
check "setup: ~ is no setup: source none ($CODE: $OUT)" eval '[ "$CODE" = 0 ] && [ "$(fields "$OUT" source setup)" = "none null" ]'

echo "# the repository's setting in Orca: Orca's rule, also beside an orca.yaml Orca cannot parse (review round 1)"
# An orca.yaml that is no YAML at all — Orca's reader gives up on it — and a setup in the repository's own setting:
# without commandSourcePolicy Orca runs that setup alone (local-only), and so does the kit, synchronously.
base "$(printf '%s\n' 'scripts: {setup: [unclosed' 'setupAgentStartupPolicy: wait-for-setup')"
repo 'echo local >>ran; printf "%s\n" "$ORCA_WORKTREE_PATH" >local-saw'
check_run
check "--check: the setting's setup, orca.yaml not even read (local-only) ($CODE: $OUT)" \
    eval '[ "$CODE" = 0 ] && [ "$(fields "$OUT" source policy)" = "orca local-only" ]'
fresh agent-issue-13
setup_run local.log
check "run: the setup of the repository's setting ran in the worktree before the command returned, exit 0 ($CODE: $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$W/ran")" = local ] && [ "$(cat "$W/local-saw")" = "$W" ] && [ "$(jq -r .source <<<"$OUT")" = orca ]'
repo 'echo local >>ran' run-both
check_run
check "the same orca.yaml with commandSourcePolicy run-both: orca.yaml is needed — exit 4, line 1 ($CODE: ${ERR:0:160})" \
    eval '[ "$CODE" = 4 ] && contains "$ERR" "orca.yaml, line 1:"'
repo 'echo local >>ran' shared-only
check_run
check "… and with shared-only: exit 4 as well ($CODE)" [ "$CODE" = 4 ]
base "$(printf '%s\n' 'scripts:' '  setup: |' '    echo shared >>ran')"
repo 'echo local >>ran' run-both
fresh agent-issue-14
setup_run both.log
check "run-both with a readable orca.yaml: orca.yaml's setup, then the setting's, in one run ($CODE: $OUT)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -r .source <<<"$OUT")" = orca.yaml+orca ] && [ "$(paste -sd " " "$W/ran")" = "shared local" ]'
repo 'echo local >>ran' shared-only
fresh agent-issue-15
setup_run shared.log
check "shared-only: orca.yaml's setup alone, the setting's not ($CODE)" eval '[ "$CODE" = 0 ] && [ "$(paste -sd " " "$W/ran")" = shared ]'
repo "$(printf 'echo crlf >>ran\r\necho done >>ran\r\n')"
fresh agent-issue-16
setup_run crlf.log
check "a setting's setup with CRLF line ends runs as Orca's runner runs it ($CODE: $(cat "$L/crlf.log"))" \
    eval '[ "$CODE" = 0 ] && [ "$(paste -sd " " "$W/ran")" = "crlf done" ]'
base ""
repo ""
check_run
check "no orca.yaml, no setup in the setting: source none, exit 0 ($CODE: $OUT)" eval '[ "$CODE" = 0 ] && [ "$(jq -r .source <<<"$OUT")" = none ]'
fresh agent-issue-17
setup_run none.log
check "run without any setup: exit 0, the log says so, nothing ran ($CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(fields "$OUT" source exit)" = "none 0" ] && grep -q "no setup" "$L/none.log"'

echo "# Orca failing or answering no repository is an error — never «no setup»"
base "$SETUP_OK"
fresh agent-issue-18
for case in "1|{\"ok\":false,\"error\":{\"code\":\"runtime_unavailable\",\"message\":\"Orca is not running.\"}}|Orca not running (exit 1)" \
    "0|{\"ok\":false,\"error\":{\"code\":\"repo_not_found\"}}|ok:false with exit 0" "0|not json|an answer that is no JSON" "0||no answer at all" \
    "0|{\"ok\":true,\"result\":{}}|ok:true without the repository" \
    "0|{\"ok\":true,\"result\":{\"repo\":{\"hookSettings\":{\"scripts\":{\"setup\":5}}}}}|a setting's setup that is no text"; do
    IFS='|' read -r code answer name <<<"$case"
    if [ -n "$answer" ]; then printf '%s\n' "$answer" >"$FAKE/repo.json"; else rm -f "$FAKE/repo.json"; fi
    echo "$code" >"$FAKE/repo.code"
    check_run
    want=1
    [ "$name" != "a setting's setup that is no text" ] || want=4
    check "--check, $name: exit $want, nothing claimed as «none» ($CODE: ${ERR:0:120})" eval '[ "$CODE" = "$want" ] && [ -z "$OUT" ]'
    setup_run "repo-$code.log"
    check "run, $name: exit $want, nothing ran ($CODE)" eval '[ "$CODE" = "$want" ] && [ ! -e "$W/prepared" ]'
done
repo ""

echo "# a setup runner the kit cannot write: an error, nothing runs (review round 1: Orca would only log it)"
fresh agent-issue-19
mkdir -p "$L/blocked.log.runner.sh"
setup_run blocked.log
check "the runner cannot be written: exit 1, the setup never ran ($CODE: ${ERR:0:160})" \
    eval '[ "$CODE" = 1 ] && [ ! -e "$W/prepared" ] && contains "$ERR" "Cannot write the setup runner"'

echo "# only a fresh worktree of the task, at a commit of origin/<base>; never the main checkout or another directory"
fresh agent-issue-20
(cd "$W" && echo task >task.txt && git add task.txt && git commit -qm "task work")
setup_run ahead.log
check "a worktree with commits of its own (not at origin/master): exit 4, nothing ran ($CODE: ${ERR:0:160})" \
    eval '[ "$CODE" = 4 ] && [ ! -e "$W/prepared" ] && contains "$ERR" "not at a commit of origin/master"'
W="$M"
setup_run main.log
check "the main checkout: an error, exit 1, nothing ran ($CODE)" eval '[ "$CODE" = 1 ] && [ ! -e "$M/prepared" ] && contains "$ERR" "is the main checkout"'
W="$T/elsewhere" && mkdir -p "$W"
setup_run elsewhere.log
check "a directory that is no worktree of this clone: an error, exit 1 ($CODE)" eval '[ "$CODE" = 1 ] && contains "$ERR" "is no worktree of this clone"'

echo "# --check reads orca.yaml of origin/<base>, not the main checkout's file"
base "$SETUP_OK"
printf '%s\n' 'scripts:' '  setup: "unreadable here"' >"$M/orca.yaml"
check_run
check "an unpushed orca.yaml of the main checkout does not count: origin/master's is read ($CODE)" [ "$CODE" = 0 ]
git -C "$M" checkout -q -- orca.yaml

finish
