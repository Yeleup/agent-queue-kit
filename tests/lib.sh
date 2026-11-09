# shellcheck shell=bash
# Shared helpers of the kit's check scripts: results, a throw-away project with a config, and runs of the command.
#
#   check <name> <command...>          ok when the command succeeds (quiet, not and contains help to write one)
#   same <expected> <actual> <name>    ok when both are equal
#   run_aq <args...>                   bin/agent-queue in the current directory; sets OUT, ERR, CODE
#   new_project <dir> [<config json>]  a git repository with an `origin` and the config (none for an empty argument)
#   fake_orca <file>                   writes there a fake Orca CLI of the built-in browser (state in $FAKE/orca)
#   jq_v16 <file>                      writes there a jq that reads an input without any JSON value as jq 1.6 does
#   finish                             the summary line; exit 1 when a check failed

KIT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
AQ="$KIT_ROOT/bin/agent-queue"
PASSED=0
FAILED=0

ok() {
    PASSED=$((PASSED + 1))
    printf 'ok   %s\n' "$*"
}
bad() {
    FAILED=$((FAILED + 1))
    printf 'FAIL %s\n' "$*"
}
check() {
    local name="$1"
    shift
    if "$@"; then ok "$name"; else bad "$name"; fi
}
same() {
    if [ "$1" = "$2" ]; then
        ok "$3"
    else
        bad "$3 (expected «$1», got «$2»)"
    fi
}
contains() { [[ "$1" == *"$2"* ]]; }
quiet() { "$@" >/dev/null; }
not() { ! "$@"; }

# Read by the scripts that source this file.
# shellcheck disable=SC2034
OUT="" ERR="" CODE=0
# shellcheck disable=SC2034
run_aq() {
    local out err
    out="$(mktemp)"
    err="$(mktemp)"
    CODE=0
    bash "$AQ" "$@" >"$out" 2>"$err" || CODE=$?
    OUT="$(cat "$out")"
    ERR="$(cat "$err")"
    rm -f "$out" "$err"
}

# The caller's queue, recorder and make settings never reach the checks: each one sets what it needs.
unset "${!AGENT_QUEUE_@}" "${!TEST_RESULT_@}" MAKEFLAGS MFLAGS MAKEOVERRIDES MAKELEVEL test_args JS_TEST_FILES
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=check GIT_AUTHOR_EMAIL=check@example.com
export GIT_COMMITTER_NAME=check GIT_COMMITTER_EMAIL=check@example.com

new_project() {
    local dir="$1" config="${2-}"
    git init -q -b master --bare "$dir.origin.git"
    git init -q -b master "$dir"
    git -C "$dir" remote add origin "$dir.origin.git"
    printf 'project\n' >"$dir/README.md"
    if [ -n "$config" ]; then
        mkdir -p "$dir/.agent-queue"
        printf '%s\n' "$config" >"$dir/.agent-queue/config.json"
    fi
    git -C "$dir" add -A
    git -C "$dir" commit -q -m init
    git -C "$dir" push -q origin master
}

# fake_orca <file>: writes to <file> (executable) a fake Orca CLI of Orca's built-in browser, for the checks of
# review-doc and review-app. It keeps what Orca keeps of its browser — the tabs ($FAKE/orca/tabs: page id, profile, URL,
# --split) and the profiles ($FAKE/orca/profiles) —, logs each call (its path and arguments) to $FAKE/orca/calls and
# answers with --json as Orca does: tab create, goto (with --page: that tab, browser_tab_not_found for a tab it does
# not have; without it: the worktree's current tab, answered ok), tab list, tab close (browser_tab_not_found for a tab
# it does not have), tab profile list (the default profile and the others), create and delete (a profile deleted with a
# tab still open hands the tab to the default profile), status as $FAKE/orca-status says (ok, down, headless, denied,
# not-ready: the launcher's words on stderr only); $FAKE/orca-fail «<words>|<code>[|<status>]» fails a call whose
# arguments hold a word that begins with <words>, with that error code and exit status (1 by default);
# $FAKE/orca-lost «<words>|drop» does such a call and then loses its answer (nothing on stdout, exit 1), «<words>|empty»
# does it and answers nothing (exit 0), «<words>|transport <code>» does it and answers as the CLI does when the way to
# Orca fails after the request (its JSON error with that code, such as runtime_timeout; exit 1), «<words>|twice» does it
# and prints its answer twice, «<words>|slow <seconds>» answers it that much later; with $FAKE/orca-noise every call
# also writes a warning to stderr, as Electron may; any other command answers ok.
fake_orca() {
    cat >"$1" <<'EOF'
#!/usr/bin/env bash
# Fake Orca CLI: keeps what Orca keeps of its browser — the tabs ($FAKE/orca/tabs: page id, profile, URL) and the
# profiles ($FAKE/orca/profiles) —, logs each call (its path and arguments) to $FAKE/orca/calls and answers with --json
# as Orca does (see fake_orca in tests/lib.sh); $FAKE/orca-fail, $FAKE/orca-lost and $FAKE/orca-noise change that.
set -euo pipefail
S="$FAKE/orca"
mkdir -p "$S"
printf '%s %s\n' "$0" "$*" >>"$S/calls"
[ ! -e "$FAKE/orca-noise" ] || echo "(node:4242) Warning: a warning on stderr" >&2
[ -s "$S/tabs" ] || echo '[]' >"$S/tabs"
[ -s "$S/profiles" ] || echo '[]' >"$S/profiles"
ARGS=("$@")
# value <option>: the value of --<option>, status 1 without it.
value() {
    local prev="" arg
    for arg in "${ARGS[@]}"; do
        if [ "$prev" = "--$1" ]; then
            printf '%s\n' "$arg"
            return 0
        fi
        prev="$arg"
    done
    return 1
}
# fail <code> <message> [<status>]: the error answer of the Orca CLI, exit status 1 by default.
fail() {
    jq -n --arg code "$1" --arg message "$2" '{id: "fake", ok: false, error: {code: $code, message: $message}}'
    exit "${3:-1}"
}
ok() { jq '{id: "fake", ok: true, result: .}'; }
next() {
    local n
    n=$(($(cat "$S/next" 2>/dev/null || echo 0) + 1))
    echo "$n" >"$S/next"
    echo "$n"
}
# keep <file> <jq program> [<jq args>...]: the state file through the program.
keep() {
    local file="$1"
    shift
    jq "$@" "$S/$file" >"$S/$file.new" && mv "$S/$file.new" "$S/$file"
}
has_tab() { jq -se --arg id "$1" 'length == 1 and any(.[0][]; .browserPageId == $id)' "$S/tabs" >/dev/null; }
if [ -s "$FAKE/orca-fail" ]; then
    IFS='|' read -r words code status <"$FAKE/orca-fail"
    case " $*" in *" $words"*) fail "$code" "fake Orca refuses $words" "${status:-1}" ;; esac
fi
# answer: what Orca does for the call, and its answer.
answer() {
    case "$1 ${2:-} ${3:-}" in
        "status "*)
            case "$(cat "$FAKE/orca-status" 2>/dev/null || echo ok)" in
                ok) jq -n '{id: "local-status", ok: true, result: {target: {kind: "local"}, app: {running: true, pid: 4242,
                        desktopWindowStatus: "available"}, runtime: {state: "ready", reachable: true, runtimeId: "fake"}}}' ;;
                down) jq -n '{id: "local-status", ok: true, result: {target: {kind: "local"}, app: {running: false, pid: null},
                        runtime: {state: "not_running", reachable: false, runtimeId: null}}}' ;;
                headless) jq -n '{id: "local-status", ok: true, result: {target: {kind: "local"}, app: {running: true, pid: 4242,
                        desktopWindowStatus: "unavailable"}, runtime: {state: "ready", reachable: true, runtimeId: "fake"}}}' ;;
                denied) fail runtime_access_denied "Permission denied connecting to Orca (EPERM)." ;;
                not-ready)
                    echo "Orca CLI is not ready; reopen Orca or register the CLI again." >&2
                    exit 1
                    ;;
            esac
            ;;
        "tab profile list") jq '{profiles: ([{id: "default", label: "Default", scope: "default"}] + .)}' "$S/profiles" | ok ;;
        "tab profile create")
            id="profile-$(next)"
            keep profiles --arg id "$id" --arg name "$(value label)" --arg scope "$(value scope)" \
                '. + [{id: $id, label: $name, scope: $scope}]'
            jq -n --arg id "$id" --arg name "$(value label)" '{profile: {id: $id, scope: "isolated", label: $name}}' | ok
            ;;
        "tab profile delete")
            id="$(value profile)"
            if jq -se --arg id "$id" 'length == 1 and any(.[0][]; .id == $id)' "$S/profiles" >/dev/null; then
                keep profiles --arg id "$id" 'map(select(.id != $id))'
                keep tabs --arg id "$id" 'map(if .profileId == $id then .profileId = "default" else . end)'
                jq -n --arg id "$id" '{deleted: true, profileId: $id}' | ok
            else
                jq -n --arg id "$id" '{deleted: false, profileId: $id}' | ok
            fi
            ;;
        "tab create "*)
            id="page-$(next)"
            url="$(value url)" || url="about:blank"
            profile="$(value profile)" || profile="default"
            keep tabs --arg id "$id" --arg url "$url" --arg profile "$profile" --arg split "$(value split || true)" \
                '. + [{browserPageId: $id, profileId: $profile, url: $url, split: $split}]'
            jq -n --arg id "$id" '{browserPageId: $id}' | ok
            ;;
        "tab list "*) jq '{tabs: map(del(.split))}' "$S/tabs" | ok ;;
        "tab close "*)
            id="$(value page)" || id=""
            has_tab "$id" || fail browser_tab_not_found "Browser tab $id not found"
            keep tabs --arg id "$id" 'map(select(.browserPageId != $id))'
            jq -n '{closed: true}' | ok
            ;;
        "goto "*)
            # Without --page Orca drives the worktree's current tab, whichever it is.
            if id="$(value page)"; then
                has_tab "$id" || fail browser_tab_not_found "Browser tab $id not found"
                keep tabs --arg id "$id" --arg url "$(value url)" 'map(if .browserPageId == $id then .url = $url else . end)'
            fi
            jq -n --arg url "$(value url)" '{url: $url, title: "fake"}' | ok
            ;;
        *) jq -n '{}' | ok ;;
    esac
}
lost=""
if [ -s "$FAKE/orca-lost" ]; then
    IFS='|' read -r words lost <"$FAKE/orca-lost"
    case " $*" in *" $words"*) ;; *) lost="" ;; esac
fi
code=0
out="$(answer "$@")" || code=$?
case "$lost" in
    drop)
        echo "fake Orca: the connection closed before the answer" >&2
        exit 1
        ;;
    empty) exit 0 ;;
    "transport "*) fail "${lost#transport }" "fake Orca: the request went out, its answer did not come back." ;;
    twice) [ -z "$out" ] || printf '%s\n' "$out" ;;
    "slow "*) sleep "${lost#slow }" ;;
esac
[ -z "$out" ] || printf '%s\n' "$out"
exit "$code"
EOF
    chmod +x "$1"
}

# jq_v16 <file>: writes to <file> (executable) a jq that reads an input without any JSON value as jq 1.6 does — the
# oldest jq the kit supports: no filter runs, and with -e (--exit-status) the status is 0, where a newer jq answers 4.
# It is the jq of PATH when it is written, and it always runs it: only its answer 4 (no result) to -e, on an input that
# held no value — nothing but whitespace, with -R (raw input) nothing at all; not with -n or -s — becomes 0. Every
# other answer stays the jq of PATH's: an error of the options, of the program or of a file (2, 3), a value read raw,
# a result. So the checks hold on any jq for what jq 1.6 reads otherwise.
jq_v16() {
    local real
    real="$(command -v jq)" || return 1
    printf '#!/usr/bin/env bash\nREAL=%q\n' "$real" >"$1"
    cat >>"$1" <<'EOF'
# jq as jq 1.6 reads an input without any JSON value (see jq_v16 in tests/lib.sh).
exit_status=no read_input=yes raw=no filter=no i=0
args=("$@")
files=()
while [ "$i" -lt "${#args[@]}" ]; do
    arg="${args[$i]}"
    case "$arg" in
        --arg | --argjson | --slurpfile | --rawfile)
            i=$((i + 3))
            continue
            ;;
        --indent | -L)
            i=$((i + 2))
            continue
            ;;
        -f | --from-file)
            filter=yes
            i=$((i + 2))
            continue
            ;;
        --args | --jsonargs) break ;;
        --exit-status) exit_status=yes ;;
        --null-input | --slurp) read_input=no ;;
        --raw-input) raw=yes ;;
        --*) ;;
        -*)
            case "$arg" in *e*) exit_status=yes ;; esac
            case "$arg" in *[ns]*) read_input=no ;; esac
            case "$arg" in *R*) raw=yes ;; esac
            ;;
        *)
            # The filter, then the input files.
            if [ "$filter" = no ]; then filter=yes; else files+=("$arg"); fi
            ;;
    esac
    i=$((i + 1))
done
# Without -e, or with -n or -s, jq 1.6 answers as the jq of PATH does.
[ "$exit_status" = yes ] && [ "$read_input" = yes ] || exec "$REAL" "$@"
# The jq of PATH runs first, on the same input: the files, otherwise standard input, kept to look at.
status=0
if [ "${#files[@]}" -gt 0 ]; then
    "$REAL" "$@" || status=$?
    [ "$status" = 4 ] || exit "$status"
    input="$(cat -- "${files[@]}" 2>/dev/null && printf x)" || exit "$status"
else
    input="$(cat && printf x)"
    "$REAL" "$@" < <(printf '%s' "${input%x}") || status=$?
    [ "$status" = 4 ] || exit "$status"
fi
input="${input%x}"
# No result (4) from an input without any value: jq 1.6 ran no filter there and answered 0.
if [ "$raw" = yes ]; then
    [ -n "$input" ] || exit 0
else
    [ -n "${input//[[:space:]]/}" ] || exit 0
fi
exit "$status"
EOF
    chmod +x "$1"
}

finish() {
    printf '%s passed, %s failed\n' "$PASSED" "$FAILED"
    [ "$FAILED" -eq 0 ]
}
