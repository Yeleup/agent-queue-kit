#!/usr/bin/env bash
# Records one run of a project's full test command as a JSON file, so that the result of a run is written by the
# command itself rather than retold by whoever ran it: the agent queue merges a commit only with a full green run of it
# (agent-queue test-result, merge). The reference of agent-queue-kit: a project copies it (satu-plus keeps it as
# docker/test-result.sh, the config's tests.recorder) and calls it around its test steps, as docs/test-result.md shows:
#
#   start <run> <result-dir> [<js-file>...]   first test step of the run (<result-dir> absolute or ~/…): note HEAD,
#                                             whether the worktree is clean,
#                                             the time and the JavaScript test files the run gives node; a second
#                                             start of the same run keeps the first one's notes
#   step <run> js|php <command...>            run a test step: its stdout goes to the terminal and to
#                                             <run>/<step>.log, its exit code is the step's
#   finish <run> <exit>                       last: write the result file, remove <run>
#
# <run> is the run's scratch directory (start creates it; the caller names it once per run). Environment:
#   TEST_RESULT_ARGS      the run's test_args (filtered when they are not the default "--compact")
#   TEST_RESULT_JS_GLOB   the complete JavaScript collection, relative to the worktree root (default
#                         tests/JavaScript/*.test.mjs). It is not taken from the caller, whose file list an argument can
#                         narrow: start lists it in the worktree itself. A project without JavaScript tests matches nothing.
#
# Recording is a side effect: whatever fails here, the tests run and exit as they would without it. start and step never
# fail the run, finish always exits 0 and prints at most one warning line on stderr. Only bash, git and coreutils.
#
# Storage: one file per run, <result-dir>/<SHA>/<UTC start time>-<random>.json, never overwritten: a later filtered or
# failed run at the same SHA leaves an earlier full green one in place. Format (version 2):
#   sha, head_after           HEAD at the start and at the end (40 hex)
#   worktree                  absolute path of the checkout the tests ran in
#   test_args, filtered       the run's test_args; filtered: they are not the default "--compact"
#   clean_before, clean_after `git status --porcelain` (untracked files that are not ignored included) was empty
#   clean                     clean_before, clean_after and head_after = sha
#   js                        {files (given to node), all_files (JS_TEST_GLOB in the worktree), complete (the files
#                             given are exactly those), ran (the js step ran in this run), exit, summary: "tests N,
#                             pass N, fail N" from node --test, null when not found}
#   php                       {ran, exit, summary: Pest's "Tests: ..." line, null when not found}
#   exit                      exit code of the run: the failed step's, 0 when every step passed
#   full                      the whole suite ran on a clean tree: not filtered, clean, the PHP tests ran, the JS
#                             collection is complete and ran with a summary (or there are no JS test files)
#   green                     full, exit and the exit of every step that ran 0, PHP summary found
#   started_at, finished_at   UTC, ISO 8601
set -u

# The complete JavaScript collection, relative to the worktree root.
JS_TEST_GLOB="${TEST_RESULT_JS_GLOB:-tests/JavaScript/*.test.mjs}"

warn() { printf 'test-result: %s\n' "$*" >&2; }

# Writes value $3 of run $1 to the note file $2; get reads it back (empty when missing).
put() { printf '%s' "$3" >"$1/$2" 2>/dev/null; }
get() { cat "$1/$2" 2>/dev/null; }

# true when the worktree has no change and no untracked file that is not ignored; false also when git fails.
clean_state() {
    local status
    if status="$(git status --porcelain --untracked-files=normal 2>/dev/null)" && [ -z "$status" ]; then
        echo true
    else
        echo false
    fi
}

# A JSON string of $1 on one line: control characters dropped, quotes and backslashes escaped.
json_string() {
    local s
    s="$(printf '%s' "$1" | LC_ALL=C tr -d '\000-\037')"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    printf '"%s"' "$s"
}

# json_string, or null for an empty value.
json_text() {
    if [ -n "$1" ]; then json_string "$1"; else printf null; fi
}

# $1 when it is an exit code, null otherwise.
json_code() {
    if [[ "$1" =~ ^[0-9]+$ ]]; then printf '%s' "$1"; else printf null; fi
}

# The text of a log without terminal control: with a TTY, docker prints CR LF line ends, a NUL and colour sequences.
plain_log() {
    LC_ALL=C tr -d '\000\r' <"$1" 2>/dev/null | LC_ALL=C sed "s/$(printf '\033')\[[0-9;?]*[ -\/]*[@-~]//g"
}

# Pest's last "Tests: 1 failed, 300 passed (900 assertions)" line, spaces collapsed.
php_summary() {
    plain_log "$1" | LC_ALL=C grep -aE '^[[:space:]]*Tests:[[:space:]]' | tail -n 1 \
        | LC_ALL=C sed -e 's/^[[:space:]]*//' -e 's/[[:space:]][[:space:]]*/ /g' -e 's/ $//'
}

# "tests N, pass N, fail N" from the totals of node --test: "# tests N" (TAP reporter, the output is not a terminal)
# or "ℹ tests N" (spec reporter, a terminal); empty when any of them is missing.
js_summary() {
    local totals tests pass fail
    totals="$(plain_log "$1" | LC_ALL=C grep -aE '^(# |ℹ )(tests|pass|fail) [0-9]+$')"
    tests="$(printf '%s\n' "$totals" | sed -n 's/^.* tests \([0-9]*\)$/\1/p' | tail -n 1)"
    pass="$(printf '%s\n' "$totals" | sed -n 's/^.* pass \([0-9]*\)$/\1/p' | tail -n 1)"
    fail="$(printf '%s\n' "$totals" | sed -n 's/^.* fail \([0-9]*\)$/\1/p' | tail -n 1)"
    if [ -n "$tests" ] && [ -n "$pass" ] && [ -n "$fail" ]; then
        printf 'tests %s, pass %s, fail %s' "$tests" "$pass" "$fail"
    fi
}

utc_now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# Lines $@ sorted, without duplicates; nothing for no arguments.
sorted_lines() {
    [ "$#" -eq 0 ] || printf '%s\n' "$@" | LC_ALL=C sort -u
}

cmd_start() {
    local run="$1" dir="$2" sha
    local -a all
    shift 2
    [ ! -d "$run" ] || return 0
    # The result directory as the queue reads it: ~ is the home directory; a relative one would land in the checkout.
    # shellcheck disable=SC2088
    case "$dir" in
        '~') dir="$HOME" ;;
        '~/'*) dir="$HOME/${dir#\~/}" ;;
        /*) ;;
        *) return 0 ;;
    esac
    # A failure here only means no record: finish reports the missing directory.
    mkdir -m 700 "$run" 2>/dev/null || return 0
    sha="$(git rev-parse --verify -q HEAD 2>/dev/null)" || sha=""
    put "$run" dir "$dir"
    # The files this run gives node, and the whole collection as the glob lists it in the worktree.
    sorted_lines "$@" >"$run/js_files" 2>/dev/null
    mapfile -t all < <(shopt -s nullglob; for file in $JS_TEST_GLOB; do printf '%s\n' "$file"; done)
    sorted_lines "${all[@]}" >"$run/js_all_files" 2>/dev/null
    put "$run" sha "$sha"
    put "$run" clean_before "$(clean_state)"
    put "$run" started_at "$(utc_now)"
    put "$run" worktree "$(pwd -P)"
    return 0
}

cmd_step() {
    local run="$1" name="$2" status
    shift 2
    # Not recording (start could not create the directory): the step as it is.
    [ -d "$run" ] || exec "$@"
    # Only stdout is copied: the summaries are there, and stderr stays where it was.
    "$@" | tee -- "$run/$name.log"
    status="${PIPESTATUS[0]}"
    put "$run" "$name.exit" "$status"
    return "$status"
}

cmd_finish() {
    local run="$1" status="$2" dir sha head_after clean_before clean_after clean js_files js_all_files
    local js_complete=false js_ran=false js_exit="" js_text="" php_ran=false php_exit="" php_text="" filtered=true
    local full=false green=false started_at stamp args="${TEST_RESULT_ARGS-}" worktree target tmp json
    if [ ! -d "$run" ]; then
        warn "no result recorded: could not create $run."
        return 0
    fi
    dir="$(get "$run" dir)"
    sha="$(get "$run" sha)"
    clean_before="$(get "$run" clean_before)"
    js_files=""
    js_all_files=""
    if [ -f "$run/js_files" ] && [ -f "$run/js_all_files" ]; then
        js_files="$(grep -c '' "$run/js_files")"
        js_all_files="$(grep -c '' "$run/js_all_files")"
        ! cmp -s "$run/js_files" "$run/js_all_files" || js_complete=true
    fi
    started_at="$(get "$run" started_at)"
    worktree="$(get "$run" worktree)"
    if [ -f "$run/js.exit" ]; then
        js_ran=true js_exit="$(get "$run" js.exit)" js_text="$(js_summary "$run/js.log")"
    fi
    if [ -f "$run/php.exit" ]; then
        php_ran=true php_exit="$(get "$run" php.exit)" php_text="$(php_summary "$run/php.log")"
    fi
    rm -rf "$run"
    if [[ ! "$sha" =~ ^[0-9a-f]{40}$ ]] || [ -z "$dir" ] || [[ ! "$js_files" =~ ^[0-9]+$ ]] \
        || [[ ! "$js_all_files" =~ ^[0-9]+$ ]]; then
        warn "no result recorded: the start of the run was not noted in $run."
        return 0
    fi

    head_after="$(git rev-parse --verify -q HEAD 2>/dev/null)" || head_after=""
    clean_after="$(clean_state)"
    clean=false
    if [ "$clean_before" = true ] && [ "$clean_after" = true ] && [ "$head_after" = "$sha" ]; then clean=true; fi
    [ "$args" != --compact ] || filtered=false
    if [ "$filtered" = false ] && [ "$clean" = true ] && [ "$php_ran" = true ] && [ "$js_complete" = true ] \
        && { [ "$js_all_files" -eq 0 ] || [ -n "$js_text" ]; }; then
        full=true
    fi
    if [ "$full" = true ] && [ "$status" = 0 ] && [ "$php_exit" = 0 ] && [ -n "$php_text" ] \
        && { [ "$js_ran" = false ] || [ "$js_exit" = 0 ]; }; then
        green=true
    fi

    json="$(printf '{"version":2,"sha":"%s","head_after":%s,"worktree":%s,"test_args":%s,"filtered":%s,' \
        "$sha" "$(json_text "$head_after")" "$(json_text "$worktree")" "$(json_string "$args")" "$filtered")"
    json+="$(printf '"clean_before":%s,"clean_after":%s,"clean":%s,' "${clean_before:-false}" "$clean_after" "$clean")"
    json+="$(printf '"js":{"files":%s,"all_files":%s,"complete":%s,"ran":%s,"exit":%s,"summary":%s},' "$js_files" \
        "$js_all_files" "$js_complete" "$js_ran" "$(json_code "$js_exit")" "$(json_text "$js_text")")"
    json+="$(printf '"php":{"ran":%s,"exit":%s,"summary":%s},' "$php_ran" "$(json_code "$php_exit")" "$(json_text "$php_text")")"
    json+="$(printf '"exit":%s,"full":%s,"green":%s,"started_at":%s,"finished_at":"%s"}' \
        "$(json_code "$status")" "$full" "$green" "$(json_text "$started_at")" "$(utc_now)")"

    # Temporary name first, then a rename in the same directory: a reader never sees half a file.
    target="$dir/$sha"
    stamp="$(printf '%s' "$started_at" | tr -d ':-')"
    if mkdir -p "$target" 2>/dev/null && tmp="$(mktemp "$target/.run.XXXXXXXX" 2>/dev/null)"; then
        if printf '%s\n' "$json" >"$tmp" 2>/dev/null && mv -f "$tmp" "$target/${stamp:-run}-${tmp##*.}.json" 2>/dev/null; then
            return 0
        fi
        rm -f "$tmp" 2>/dev/null
    fi
    warn "no result recorded: cannot write to $target."
    return 0
}

command="${1:-}"
[ "$#" -eq 0 ] || shift
case "$command" in
    start) cmd_start "${1:-}" "${2:-}" "${@:3}" ;;
    step)
        [ "$#" -ge 3 ] || { warn "usage: test-result.sh step <run> <name> <command...>"; exit 2; }
        cmd_step "$@"
        ;;
    finish) cmd_finish "${1:-}" "${2:-}" ;;
    *)
        warn "usage: test-result.sh start|step|finish (see the header)"
        exit 2
        ;;
esac
