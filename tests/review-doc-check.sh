#!/usr/bin/env bash
# Check of `agent-queue review-doc` with a fake codex first in PATH. The arguments codex gets: exec, -s read-only,
# --ephemeral, -C <main checkout> (from a worktree too, with a space in the path), -o <report> in the temporary
# directory, one -i per image (a copy with the same bytes, in order, also for a name with a comma), `-- -`, and nothing
# that overrides the model, profile or config; it runs under timeout 540 by default, --timeout changes that. The prompt
# on stdin: the request and decisions and the document verbatim, what to look for, the image names, and the changed
# sections, the previous report and the answers only when given. Each exit code: 0 approve, 4 changes (the report on
# stdout and in --output), 1 — no codex, codex failing, stopped at the time limit or by a signal (codex stopped too),
# no report, a report whose last line is not a verdict line, a missing, unreadable, empty or binary input, an image of
# another format, a usage error, an --output or a TMPDIR inside a checkout (a symlink, `..` or a relative path into one
# too: nothing written there, codex not run) — with the reason on stderr and nothing on stdout. No project config is
# needed; both checkouts are clean while codex runs (a relative or symlinked TMPDIR outside them gives codex absolute
# paths) and nothing is left in the repository, the main checkout or the temporary directory. A review without --pages
# and --dir runs no Orca command and needs no Orca and no jq.
#
# --pages, with a fake Orca CLI (it keeps the tabs and profiles of Orca's browser as Orca does: a profile deleted with
# a tab still open hands the tab to the default profile) and codex playing Codex in Orca's browser — it reads the Orca
# CLI, the tab and the profile from the prompt and runs `goto`, `viewport` and `tab create` on the screens, printing
# each as the event of a shell command of `codex exec --json`: before anything is written the command asks `orca
# status`, then makes a profile of the run («agent-queue review-doc …», isolated) and opens its tab (about:blank, the
# profile, --split right), which are there while codex runs; codex gets exec --json --ephemeral -C <main checkout> -o
# <report>, no -s, and the -c settings of the sandbox — the permissions profile agent_queue_review extending :read-only,
# the network on, only the directory of the screenshots writable, ORCA_BROWSER_SCREENSHOT_TMPDIR set to it — and
# nothing else; the prompt names the Orca CLI as an absolute path (orca-ide from PATH — also when Orca's shim directory
# in HOME, which bin/agent-queue puts first on PATH, is there —, or ORCA_CLI_COMMAND when it is set, at a path with a
# space too: one tool, found and used with --pages and --dir, or named once and whole when it is missing; a bare orca
# first in PATH never runs), the tab and the profile, the Orca commands with --page, and the screens as
# file:// URLs of the copy (a canvas: support.js next to the screens is the runtime, a stale support.js of the export
# replaced, the screens of canvas.json in its order with their sizes, pages, expand and notes, a board without its file
# named as one that does not load; a page artifact: index.html at 1440 and 390), the document and images when given,
# and the changed screens; exit 0 and 4 only after an Orca command that opened the copy — a goto in a tab of the run or
# a tab create of its profile, run on its own (quoted, with --page=, a backslash, 2>&1 or 2>/dev/null, in the events
# as codex prints a command: its shell wrapper quoted as one word — as codex quotes it too, in single quotes with ' and
# \ in double-quoted chunks —, unquoted, or none), with exit code 0 and an answer that says ok —, exit 1 with the reason
# when codex ran no Orca command or none that opened the copy (a report saying VERDICT: approve too): a goto piped
# through head while Orca refuses it (browser_host_unavailable), one written out by echo, one without --page, one in a
# tab opened without the profile of the run, one answered ok: false with exit code 0, one to a URL that begins as one of
# the copy and leaves it by .. (as %2e%2E and ..\ too); and when the main checkout changed while codex ran (an
# untracked file, a commit), or git failed on it before codex or after it (reading HEAD, git status) — a main checkout
# without a commit is no failure; after success, an error, --timeout and a signal every tab of the run — its own,
# those codex opened with a tab create of its own in its profile and out of it, those of its profile — is closed, then
# its profile is deleted (not while Orca does not list its tabs: the command says so), the owner's tabs and profiles
# are untouched — also when a command of codex both made a tab and listed the owner's —, and the temporary directory is
# empty; Orca not answering (also a status answered with nothing at all), without its desktop window or refusing the
# connection, Orca not listing its tabs (an error, or no answer at all with exit code 0), and Orca refusing the profile
# or the tab (browser_host_unavailable): exit 1 with the reason, codex not run, no profile left, and no profile looked
# up after one answer that says no; a profile Orca made but whose answer was lost, was nothing at all with exit code 0,
# was the CLI's error of the way to Orca (runtime_timeout, runtime_unavailable, invalid_runtime_response) or came twice,
# or that it made while a signal came, is found by the label of the run and deleted (exit 1), and when Orca does not
# list its profiles either the command names it on stderr; a delete of the profile answered with nothing is named on
# stderr as not done. The jq of the check reads an input without any JSON value as jq 1.6 does (jq_v16 of
# tests/lib.sh): with -e it exits 0, so no such input passes for an answer on any jq; checked first itself — nothing,
# whitespace, empty files and -R on nothing give 0, while errors of the program (3), of --argjson, --from-file and an
# input file (2), a value read raw (an empty line: false, 1) and a result keep the jq's own answer. Refusals before
# codex runs — a missing, non-directory, empty or unrecognised --pages, a symbolic link or an unreadable file in it, a
# canvas without dc-runtime.js or with a bad canvas.json, --pages inside a checkout (symlink and `..` too) or twice, no
# Orca CLI or jq (also with --pages after other options; a file named --pages or -- as a value, or --pages after `--`,
# needs neither); an export that changes while it is copied is refused; the author's directory is never changed; a
# long TMPDIR is fine.
#
# --dir, with the same fakes: a folder of the project committed in the worktree (and one of the main checkout, through a
# symbolic link to it) is accepted and nothing is written into it — both checkouts stay clean while codex runs and the
# folder is unchanged —; codex views the copy of the folder in the temporary directory in the same browser and sandbox;
# the prompt lists the .html files under maket/ — index.html first, then by their paths, a name with a space and
# Cyrillic as its URL — at 1440 and 390, holds every .md file of the folder (the whole tree, those under maket/ too, in
# the order of their paths; a folder whose only .md files are under maket/ is reviewed too) and the document given with
# the folder, and with --changed, --previous and --answers their files and words; exit 0 and 4 only after an Orca
# command that opened the copy, exit 1 otherwise; refusals before codex runs — a missing or non-directory folder, no
# maket/ (maket/ itself passed too), no .html screen under it (.htm is none), no .md file in it, an empty or binary .md
# file (under maket/ too), a symbolic link in it (maket/ itself too), an unreadable file, --dir twice, --dir with
# --pages, no value, a folder changed while it is copied, no Orca CLI or jq (--dir after other arguments too).
#
#   bash tests/review-doc-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d -p /tmp)"
trap 'rm -rf "$T"' EXIT
# Canonical: the command makes its temporary directory in the canonical TMPDIR.
T="$(cd "$T" && pwd -P)"
export HOME="$T/home" FAKE="$T/fake"
mkdir -p "$HOME" "$T/bin" "$T/shim" "$FAKE" "$T/in" "$T/tmp" "$T/elsewhere"
# The caller's Orca terminal never reaches the checks: each one that wants ORCA_CLI_COMMAND sets it.
unset ORCA_CLI_COMMAND

# --- the fake codex --------------------------------------------------------------------------------------------------
cat >"$T/bin/codex" <<'EOF'
#!/usr/bin/env bash
# Fake codex: keeps its arguments (one per line), its parent's command line (timeout), its stdin, the attached images
# (in order), the `git status` of each checkout listed in $FAKE/trees, the tabs and profiles of the fake Orca and a copy
# of its run directory (the directory of -o) while it runs, counts its calls in $FAKE/calls and answers as $FAKE/mode
# says. The browse modes play Codex in Orca's browser: they read the Orca CLI, the tab and the profile from the prompt,
# run Orca commands on the screens of THE SCREENS and print each as codex exec --json prints a shell command (and keep
# those events in $FAKE/events); piped, echo, no-page, other-tab and gotos run commands that view nothing (with
# $FAKE/orca-fail: whose answer says no), quoted and tab-only ones that do, combined a goto and then a tab create and a
# tab list in one command.
set -euo pipefail
echo call >>"$FAKE/calls"
ARGS=("$@")
# shlex_quote <text>: the text as one word the way codex quotes the words of a command (shlex_join): in single quotes,
# and the characters single quotes cannot hold — ' and \ — in double-quoted chunks between them, \ escaped there.
shlex_quote() {
    local text="$1" out="" chunk="" kind="" c i
    for ((i = 0; i < ${#text}; i++)); do
        c="${text:i:1}"
        if [ "$c" = "'" ] || [ "$c" = '\' ]; then
            if [ "$kind" != double ]; then
                [ -z "$kind" ] || out+="'$chunk'"
                chunk=""
                kind=double
            fi
            if [ "$c" = '\' ]; then chunk+='\\'; else chunk+="$c"; fi
        else
            if [ "$kind" != single ]; then
                [ -z "$kind" ] || out+="\"$chunk\""
                chunk=""
                kind=single
            fi
            chunk+="$c"
        fi
    done
    case "$kind" in
        single) out+="'$chunk'" ;;
        double) out+="\"$chunk\"" ;;
    esac
    printf '%s\n' "$out"
}
# run <command>: the command in bash, as Codex runs a shell command, and its event (item.completed, command_execution):
# the command as `/bin/bash -lc '<command>'`, quoted as one word, or as $FAKE/event-format says — shlex: quoted as codex
# quotes it (shlex_quote), plain: the wrapper and the command unquoted, direct: the command alone. Its output (stdout
# and stderr) is kept in $FAKE/last-output too.
run() {
    local output code=0 command q="'"
    output="$(bash -c "$1" 2>&1)" || code=$?
    printf '%s\n' "$output" >"$FAKE/last-output"
    case "$(cat "$FAKE/event-format" 2>/dev/null)" in
        shlex) command="/bin/bash -lc $(shlex_quote "$1")" ;;
        plain) command="/bin/bash -lc $1" ;;
        direct) command="$1" ;;
        *) command="/bin/bash -lc $q${1//$q/$q\\$q$q}$q" ;;
    esac
    jq -nc --arg command "$command" --arg output "$output" --argjson code "$code" '{type: "item.completed",
        item: {id: "item_1", type: "command_execution", command: $command, aggregated_output: $output, exit_code: $code,
        status: (if $code == 0 then "completed" else "failed" end)}}' | tee -a "$FAKE/events"
}
# screens: the file:// URLs of THE SCREENS of the prompt.
screens() {
    sed -n '/^===== BEGIN THE SCREENS =====$/,/^===== END THE SCREENS =====$/p' "$FAKE/stdin" | grep -oE 'file://[^ ]+' || true
}
# browse: each screen opened in the tab of the run and viewed at 390, then a second tab of the run's profile and one
# without it, as a careless Codex might open: the command closes both.
browse() {
    local url first=""
    echo '{"type":"thread.started","thread_id":"t1"}'
    echo 'not an event'
    while IFS= read -r url; do
        [ -n "$first" ] || first="$url"
        run "$ORCA goto --page $PAGE --url $url --json"
        run "$ORCA viewport --page $PAGE --width 390 --height 844 --mobile --json"
    done < <(screens)
    run "$ORCA tab create --url $first --profile $PROFILE --split right --json"
    run "$ORCA tab create --url $first --json"
}
status=""
while IFS= read -r tree; do
    status+="$(git -C "$tree" status --porcelain --untracked-files=all --ignored)"
done <"$FAKE/trees"
printf '%s' "$status" >"$FAKE/status"
printf '%s\n' "$@" >"$FAKE/args"
tr '\0' ' ' <"/proc/$PPID/cmdline" >"$FAKE/parent"
cat >"$FAKE/stdin"
rm -rf "$FAKE/images" "$FAKE/run" "$FAKE/events"
mkdir "$FAKE/images"
out="" prev="" n=0 checkout=""
for arg in "$@"; do
    case "$prev" in
        -o) out="$arg" ;;
        -C) checkout="$arg" ;;
        -i)
            n=$((n + 1))
            cp "$arg" "$FAKE/images/$n"
            ;;
    esac
    prev="$arg"
done
cp -R "$(dirname "$out")" "$FAKE/run"
for state in tabs profiles; do
    cp "$FAKE/orca/$state" "$FAKE/during-$state" 2>/dev/null || echo '[]' >"$FAKE/during-$state"
done
# The Orca CLI, the tab and the profile, as the prompt names them.
ORCA="$(sed -n 's/^.* with the Orca CLI \(.*\)\. This run$/\1/p' "$FAKE/stdin" | head -n 1)"
PAGE="$(sed -n "s/^.* Orca's window: page \([^ ]*\)\. Use no other browser:.*$/\1/p" "$FAKE/stdin" | head -n 1)"
PROFILE="$(sed -n 's/^.* tab create --url <URL> --profile \([^ ]*\) --split right --json.*$/\1/p' "$FAKE/stdin" | head -n 1)"
echo "codex: reading the repository" >&2
case "$(cat "$FAKE/mode")" in
    browse)
        browse
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    browse-changes)
        browse
        printf '1. high: экран оплаты обрезан на 390.\n\nVERDICT: changes\n' >"$out"
        ;;
    browse-untracked)
        browse
        printf 'stray\n' >"$checkout/stray.txt"
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    browse-commit)
        browse
        git -C "$checkout" commit -q --allow-empty -m stray
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    browse-git-fail)
        # git fails on the checkout once codex is done (the fake git of the check).
        browse
        printf '%s\n' "$(cat "$FAKE/git-fail-after")" >"$FAKE/git-fail"
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    # Commands that view nothing, however they name a goto: through a pipe (whose end gives exit code 0 whatever Orca
    # answered), echo, a goto without --page (it drives whatever tab is current), a tab of no profile of the run, and
    # gotos whose answer says no.
    piped)
        while IFS= read -r url; do run "$ORCA goto --page $PAGE --url $url --json | head -n 5"; done < <(screens)
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    echo)
        while IFS= read -r url; do run "echo $ORCA goto --page $PAGE --url $url --json"; done < <(screens)
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    no-page)
        while IFS= read -r url; do run "$ORCA goto --url $url --json"; done < <(screens)
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    other-tab)
        run "$ORCA tab create --url about:blank --json"
        tab="$(jq -r '.result.browserPageId' "$FAKE/last-output")"
        while IFS= read -r url; do run "$ORCA goto --page $tab --url $url --json"; done < <(screens)
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    gotos)
        while IFS= read -r url; do run "$ORCA goto --page $PAGE --url $url --json"; done < <(screens)
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    # Gotos whose URL begins as one of the copy and leaves it: a .. segment, the same as %2e%2E, and ..\ (a file:// URL
    # reads \ as /).
    dotdot)
        first="$(screens | head -n 1)"
        run "$ORCA goto --page $PAGE --url ${first%/*}/../${first##*/} --json"
        run "$ORCA goto --page $PAGE --url ${first%/*}/%2e%2E/${first##*/} --json"
        run "$ORCA goto --page $PAGE --url '${first%/*}/..\\${first##*/}' --json"
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    browse-list-empty)
        # Once codex is done, Orca answers its tab list with nothing at all.
        browse
        printf 'tab list|empty\n' >"$FAKE/orca-lost"
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    # Commands that view: a goto quoted, with =, a backslash and 2>&1; a tab create of the profile of the run alone, its
    # stderr to /dev/null.
    quoted)
        while IFS= read -r url; do run "'$ORCA' goto --page=\"$PAGE\" --url '$url' \\--json 2>&1"; done < <(screens)
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    tab-only)
        run "$ORCA tab create --url $(screens | head -n 1) --profile $PROFILE --split right --json 2>/dev/null"
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    # A goto of its own, then a tab create in the profile of the run and a tab list in one command, whose output names
    # the owner's tabs too.
    combined)
        first="$(screens | head -n 1)"
        run "$ORCA goto --page $PAGE --url $first --json"
        run "$ORCA tab create --url $first --profile $PROFILE --split right --json && $ORCA tab list --worktree all --json"
        printf 'Экраны просмотрены.\n\nVERDICT: approve\n' >"$out"
        ;;
    no-browser) printf 'Браузера нет, смотрел исходники.\n\nVERDICT: approve\n' >"$out" ;;
    elsewhere)
        first="$(screens | head -n 1)"
        run "$ORCA goto --page $PAGE --url https://example.com/ --json"
        run "$ORCA snapshot --page $PAGE"
        run "$ORCA goto --page page-gone --url $first --json"
        run "true goto --page $PAGE --url $first"
        run "echo $ORCA goto --url"
        printf 'Смотрел в другом браузере.\n\nVERDICT: approve\n' >"$out"
        ;;
    browse-fail)
        browse
        echo "codex: stream disconnected" >&2
        exit 3
        ;;
    browse-hang)
        browse
        echo "$$" >"$FAKE/pid"
        exec sleep 60
        ;;
    approve) printf 'Замечаний нет.\n\nVERDICT: approve\n' >"$out" ;;
    changes) printf '1. high: шаг 2 противоречит решению 1.\n\nVERDICT: changes\n\n' >"$out" ;;
    crlf) printf 'Fine.\r\n  VERDICT: approve  \r\n\r\n' >"$out" ;;
    no-verdict) printf 'Looks fine.\n' >"$out" ;;
    marked) printf 'Fine.\n**VERDICT: approve**\n' >"$out" ;;
    not-last) printf 'VERDICT: approve\nOne more thought.\n' >"$out" ;;
    silent) ;;
    fail)
        echo "codex: stream disconnected" >&2
        exit 3
        ;;
    hang)
        echo "$$" >"$FAKE/pid"
        exec sleep 60
        ;;
esac
EOF
chmod +x "$T/bin/codex"
# --- git: the real one, failing as $FAKE/git-fail says — head: reading HEAD (rev-parse … HEAD^{commit}), status: git
# status —, as git fails on a broken repository ------------------------------------------------------------------------
REAL_GIT="$(command -v git)"
export REAL_GIT
cat >"$T/bin/git" <<'EOF'
#!/usr/bin/env bash
case "$(cat "$FAKE/git-fail" 2>/dev/null) $* " in
    "head "*" HEAD^{commit} "*)
        echo "fatal: unable to read HEAD (fake)" >&2
        exit 128
        ;;
    "status "*" status "*)
        echo "fatal: index file corrupt (fake)" >&2
        exit 128
        ;;
esac
exec "$REAL_GIT" "$@"
EOF
chmod +x "$T/bin/git"
# --- the fake Orca CLI (tests/lib.sh) --------------------------------------------------------------------------------
fake_orca "$T/fake-orca"
cp "$T/fake-orca" "$T/bin/orca-ide"
# What Orca sets as ORCA_CLI_COMMAND in its terminals: a shim named orca.
cp "$T/fake-orca" "$T/shim/orca"
# The bare orca — GNOME's screen reader outside an Orca terminal — first in PATH: it must never run.
cat >"$T/bin/orca" <<'EOF'
#!/usr/bin/env bash
echo "bare orca $*" >>"$FAKE/bare-orca"
exit 1
EOF
chmod +x "$T/bin/orca"
# --- jq: the jq of PATH, but an input without any JSON value read as jq 1.6 reads it (tests/lib.sh) -----------------
jq_v16 "$T/bin/jq"
export PATH="$T/bin:$PATH" TMPDIR="$T/tmp"
mode() { printf '%s\n' "$1" >"$FAKE/mode"; }
calls() { if [ -f "$FAKE/calls" ]; then wc -l <"$FAKE/calls"; else echo 0; fi; }
PROMPT_TEXT=""
prompt() { PROMPT_TEXT="$(cat "$FAKE/stdin" 2>/dev/null)" || PROMPT_TEXT=""; }
# The arguments of the last codex call, the -o value shown as <report> and each -i value as <image>.
shape() {
    awk 'p == "-o" { print "<report>"; p = ""; next } p == "-i" { print "<image>"; p = ""; next } { print; p = $0 }' "$FAKE/args" \
        | paste -sd ' ' -
}
# The values of an option in the last codex call, one per line.
values() { awk -v o="$1" 'p == o { print } { p = $0 }' "$FAKE/args"; }
tmp_clean() { [ -z "$(ls -A "$T/tmp")" ]; }
# Both checkouts were clean while the last codex call ran.
clean_during() { [ ! -s "$FAKE/status" ]; }
gone() { ! kill -0 "$1" 2>/dev/null; }
# The owner's tabs and profiles in the fake Orca: a tab of the default profile and one of a profile of the owner's own.
OWNER_TABS='[{"browserPageId":"owner-1","profileId":"default","url":"https://example.org/"},{"browserPageId":"owner-2","profileId":"owner-work","url":"https://example.org/work"}]'
OWNER_PROFILES='[{"id":"owner-work","label":"Работа","scope":"isolated"}]'
mkdir -p "$FAKE/orca"
printf '%s\n' "$OWNER_TABS" >"$FAKE/orca/tabs"
printf '%s\n' "$OWNER_PROFILES" >"$FAKE/orca/profiles"
# orca_left: the fake Orca holds the owner's tabs and profiles, and nothing else: every tab of the run is closed and its
# profile deleted.
orca_left() {
    [ "$(jq -c 'map(del(.split))' "$FAKE/orca/tabs")" = "$(jq -c . <<<"$OWNER_TABS")" ] \
        && [ "$(jq -c . "$FAKE/orca/profiles")" = "$(jq -c . <<<"$OWNER_PROFILES")" ]
}
# orca_calls_of <path>: the calls of the fake Orca made through that path, the arguments only, one per line.
orca_calls_of() { sed -n "s|^$1 ||p" "$FAKE/orca/calls" 2>/dev/null; }
no_bare_orca() { [ ! -e "$FAKE/bare-orca" ]; }

echo "# jq_v16: no result from an input without any JSON value is 0, as on jq 1.6; any other answer is the jq's own"
# jq16 <input, as printf %b reads it> <args...>: «<exit code>|<output, its lines joined by spaces>» of the jq of this
# check (jq_v16 over the jq of PATH). What each one expects is what jq 1.6 answers; the errors are those of any jq.
jq16() {
    local input="$1" out code=0
    shift
    out="$(printf '%b' "$input" | "$T/bin/jq" "$@" 2>/dev/null)" || code=$?
    printf '%s|%s\n' "$code" "$(paste -sd ' ' - <<<"$out")"
}
: >"$T/jq16-empty.json"
printf ' \n\t\n' >"$T/jq16-blank.json"
same "0|" "$(jq16 '' -e .)" "jq_v16: nothing on standard input, -e: no filter runs, exit 0"
same "0|" "$(jq16 ' \n\t\n' -e .ok)" "jq_v16: only whitespace on standard input, -e: exit 0"
same "0|" "$(jq16 '' -e . "$T/jq16-empty.json" "$T/jq16-blank.json")" "jq_v16: an empty and a blank input file, -e: exit 0"
same "0|" "$(jq16 '' -Re false)" "jq_v16: -R on nothing at all, -e: no line, no filter, exit 0"
same "1|false" "$(jq16 '\n' -Re false)" "jq_v16: -R on one empty line — a value —, -e false: exit 1 and false"
same "3|" "$(jq16 '' -e 'this is not jq(')" "jq_v16: a program that does not compile, on nothing: exit 3 kept"
same "2|" "$(jq16 '' --argjson x '{' -e .)" "jq_v16: a bad --argjson, on nothing: exit 2 kept"
same "2|" "$(jq16 '' -e --from-file "$T/jq16-missing.jq")" "jq_v16: a missing --from-file, on nothing: exit 2 kept"
same "2|" "$(jq16 '' -e . "$T/jq16-missing.json")" "jq_v16: a missing input file: exit 2 kept"
same "4|" "$(jq16 '{"a":1}\n' -e 'select(false)')" "jq_v16: a value and no result, -e: exit 4 kept"
same "1|true false" "$(jq16 '{"ok":true}\n{"ok":false}\n' -e .ok)" "jq_v16: two values, the last false, -e: exit 1, both printed"
same "0|0" "$(jq16 '' -se length)" "jq_v16: -s on nothing: the filter runs on [], exit 0"

# --- the world: a project without a queue config, its worktree, the inputs outside both ------------------------------
P="$T/main checkout"
new_project "$P" ""
MAIN="$(cd "$P" && pwd -P)"
git -C "$P" worktree add -q "$T/wt" -b feature
printf '%s\n' "$P" "$T/wt" >"$FAKE/trees"
printf '# План\n\nШаг 1: $HOME, `команда` и \\n остаются как есть.\nШаг 2: схема ниже.\n' >"$T/in/plan.md"
printf '> Хочу, чтобы план проверял Codex.\n\nРешения:\n1. Только чтение.\n' >"$T/in/request.md"
printf 'PNG first diagram' >"$T/in/flow.png"
printf 'JPEG second diagram' >"$T/in/Schema, v2.JPG"
printf '## Шаг 2\nСхема flow.png\n' >"$T/in/changed.md"
printf '1. high: шаг 2 противоречит решению 1.\n\nVERDICT: changes\n' >"$T/in/previous.md"
printf '1. Исправлено: шаг 2 переписан.\n' >"$T/in/answers.md"

echo "# approve: from the main checkout, two images"
cd "$P"
mode approve
run_aq review-doc --request "$T/in/request.md" "$T/in/plan.md" "$T/in/flow.png" "$T/in/Schema, v2.JPG"
check "exit 0, the report on stdout, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "Замечаний нет.\n\nVERDICT: approve")" ]'
same "exec -s read-only --ephemeral -C $MAIN -o <report> -i <image> -i <image> -- -" "$(shape)" \
    "codex exec read-only, ephemeral, in the main checkout, one -i per image, the prompt from stdin, no override"
check "the report and the images are files of the temporary directory" \
    eval '[ "$(values -o | grep -vc "^$T/tmp/")" = 0 ] && [ "$(values -i | grep -vc "^$T/tmp/")" = 0 ] && [ "$(values -i | grep -c ,)" = 0 ]'
check "the images are attached in order, byte for byte (a name with a comma and a space too)" \
    eval 'cmp -s "$FAKE/images/1" "$T/in/flow.png" && cmp -s "$FAKE/images/2" "$T/in/Schema, v2.JPG" && [ ! -e "$FAKE/images/3" ]'
check "codex runs under timeout 540 by default: $(cat "$FAKE/parent")" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 540 codex exec "
prompt
check "the prompt has the request and decisions verbatim" contains "$PROMPT_TEXT" "$(cat "$T/in/request.md")"
check "the prompt has the document verbatim (nothing expanded)" contains "$PROMPT_TEXT" "$(cat "$T/in/plan.md")"
check "the prompt names the images in order" contains "$PROMPT_TEXT" "$(printf '1. flow.png\n2. Schema, v2.JPG')"
for want in "contradictions with the owner's request and decisions" "discrepancies with the code and documentation" \
    "missing steps" "unclear or ambiguous wording" "overlapping elements and unreadable labels" "severity" \
    "change nothing" "do not start another review" "$(printf 'VERDICT: approve\n')" "$(printf 'VERDICT: changes\n')"; do
    check "the prompt asks for «${want//$'\n'/ }»" contains "$PROMPT_TEXT" "$want"
done
for absent in "CHANGED SECTIONS AND DIAGRAMS" "THE PREVIOUS REPORT" "THE AUTHOR'S ANSWERS" "No images"; do
    check "no «$absent» in a first review with images" not contains "$PROMPT_TEXT" "$absent"
done
check "both checkouts are clean while codex runs" clean_during
check "nothing left in the temporary directory" tmp_clean
check "a review of a document without --pages and --dir runs no Orca command: $(head -n 1 "$FAKE/orca/calls" 2>/dev/null)" \
    eval '[ ! -s "$FAKE/orca/calls" ] && not contains "$PROMPT_TEXT" "Orca"'

echo "# changes: a next round from a worktree, relative paths, options after the document"
cd "$T/wt"
mode changes
run_aq review-doc ../in/plan.md --request ../in/request.md --changed ../in/changed.md --previous ../in/previous.md \
    --answers ../in/answers.md --timeout 30
check "exit 4, the report on stdout (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 4 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "1. high: шаг 2 противоречит решению 1.\n\nVERDICT: changes")" ]'
same "exec -s read-only --ephemeral -C $MAIN -o <report> -- -" "$(shape)" "from a worktree: -C is the main checkout, no -i without images"
check "--timeout 30 is the time limit" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 30 codex exec "
prompt
for file in request plan changed previous answers; do
    check "the prompt has $file.md verbatim" contains "$PROMPT_TEXT" "$(cat "$T/in/$file.md")"
done
for want in "No images of diagrams are attached." "Review only the changed sections and diagrams" \
    "Check every previous finding" "the answer does not justify"; do
    check "the prompt says «$want»" contains "$PROMPT_TEXT" "$want"
done
check "from a worktree: both checkouts are clean while codex runs" clean_during
check "nothing left in the temporary directory" tmp_clean

echo "# --previous without --answers; a verdict line with CR LF and blanks"
mode crlf
run_aq review-doc --request ../in/request.md --previous ../in/previous.md ../in/plan.md
check "exit 0 (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" [ "$CODE" = 0 ]
prompt
check "the previous report is there, no answers" \
    eval 'contains "$PROMPT_TEXT" "$(cat "$T/in/previous.md")" && contains "$PROMPT_TEXT" "Check every one of them" && not contains "$PROMPT_TEXT" "THE AUTHOR'"'"'S ANSWERS" && not contains "$PROMPT_TEXT" "CHANGED SECTIONS AND DIAGRAMS"'

echo "# --output"
mode changes
printf 'old report\n' >"$T/elsewhere/review-1.md"
run_aq review-doc --output "$T/elsewhere/review-1.md" --request ../in/request.md ../in/plan.md
check "exit 4, the report on stdout and in --output, replacing the old file (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ "$(cat "$T/elsewhere/review-1.md")" = "$OUT" ] && contains "$OUT" "VERDICT: changes"'
ln -s "$T/wt" "$T/elsewhere/alias"
for inside in "$P/review.md" "$T/wt/review.md" "$T/elsewhere/../wt/./review.md" "$T/elsewhere/alias/review.md"; do
    before="$(calls)"
    run_aq review-doc --request ../in/request.md --output "$inside" ../in/plan.md
    check "--output ${inside#"$T"/} (inside a checkout): exit 1, nothing written, codex not run (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "is inside the checkout" && [ ! -e "$inside" ] && [ "$(calls)" = "$before" ]'
done

echo "# TMPDIR inside a checkout: refused before anything is written there"
# run_tmpdir <TMPDIR> <args...>: as run_aq, with TMPDIR set for the command only (its output kept outside both).
# shellcheck disable=SC2034 # OUT is read by the checks below (eval)
run_tmpdir() {
    local dir="$1"
    shift
    CODE=0
    TMPDIR="$dir" bash "$AQ" "$@" >"$T/run.out" 2>"$T/run.err" || CODE=$?
    OUT="$(cat "$T/run.out")"
    ERR="$(cat "$T/run.err")"
    rm -f "$T/run.out" "$T/run.err"
}
mkdir "$P/review-tmp" "$T/wt/review-tmp"
ln -s "$P/review-tmp" "$T/elsewhere/tmp-alias"
mode approve
for inside in "$P/review-tmp" "$T/wt/review-tmp" "$T/elsewhere/tmp-alias" "$T/elsewhere/../wt/review-tmp" review-tmp; do
    before="$(calls)"
    run_tmpdir "$inside" review-doc --request ../in/request.md ../in/plan.md
    left="$(find "$P/review-tmp" "$T/wt/review-tmp" -mindepth 1 | head -n 1)"
    check "TMPDIR=${inside#"$T"/} (inside a checkout): exit 1, nothing written, codex not run (exit $CODE: $ERR${left:+; left: $left})" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "(TMPDIR) is inside the checkout" && [ -z "$left" ] && [ "$(calls)" = "$before" ]'
done
rm -r "$P/review-tmp" "$T/wt/review-tmp"
ln -s "$T/tmp" "$T/elsewhere/tmp-link"
for outside in ../tmp "$T/elsewhere/tmp-link"; do
    run_tmpdir "$outside" review-doc --request ../in/request.md ../in/plan.md
    check "TMPDIR=${outside#"$T"/} (outside): exit 0 (exit $CODE${ERR:+: $ERR})" [ "$CODE" = 0 ]
    check "TMPDIR=${outside#"$T"/}: codex gets the report path in the canonical TMPDIR" \
        eval '[ "$(values -o | grep -c "^$T/tmp/tmp\.[^/]*/report\.md$")" = 1 ]'
    check "TMPDIR=${outside#"$T"/}: both checkouts are clean while codex runs, nothing left" eval 'clean_during && tmp_clean'
done

echo "# a report without a valid verdict line, no report, codex failing"
for case in "no-verdict|Looks fine." "marked|**VERDICT: approve**" "not-last|One more thought." "silent|without a report"; do
    mode "${case%%|*}"
    run_aq review-doc --request ../in/request.md ../in/plan.md --output "$T/elsewhere/bad.md"
    check "${case%%|*}: exit 1, nothing on stdout or in --output, the reason on stderr (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/bad.md" ] && contains "$ERR" "${case#*|}"'
    check "${case%%|*}: nothing left in the temporary directory" tmp_clean
done
mode fail
run_aq review-doc --request ../in/request.md ../in/plan.md
check "codex failing: exit 1, its code and last output on stderr (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "codex failed (exit 3)" && contains "$ERR" "stream disconnected"'
check "codex failing: nothing left in the temporary directory" tmp_clean

echo "# the time limit and a signal stop codex"
mode hang
rm -f "$FAKE/pid"
started=$SECONDS
run_aq review-doc --request ../in/request.md ../in/plan.md --timeout 1
check "--timeout 1: exit 1 within seconds, the limit named (exit $CODE after $((SECONDS - started)) s: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ $((SECONDS - started)) -lt 20 ] && contains "$ERR" "did not finish within 1 s"'
check "--timeout 1: codex is stopped, nothing left in the temporary directory" eval 'gone "$(cat "$FAKE/pid")" && tmp_clean'
rm -f "$FAKE/pid"
bash "$AQ" review-doc --request ../in/request.md ../in/plan.md >"$T/signal.out" 2>"$T/signal.err" &
aq=$!
for _ in $(seq 100); do
    [ ! -s "$FAKE/pid" ] || break
    sleep 0.1
done
CODE=0
kill -TERM "$aq"
wait "$aq" || CODE=$?
check "TERM while codex runs: exit 1, «interrupted», codex stopped, nothing left (exit $CODE: $(cat "$T/signal.err"))" \
    eval '[ "$CODE" = 1 ] && [ ! -s "$T/signal.out" ] && grep -q interrupted "$T/signal.err" && gone "$(cat "$FAKE/pid")" && tmp_clean'

echo "# no codex"
NO_CODEX=""
IFS=: read -ra dirs <<<"$PATH"
for dir in "${dirs[@]}"; do
    [ -n "$dir" ] && [ ! -e "$dir/codex" ] || continue
    NO_CODEX+="${NO_CODEX:+:}$dir"
done
before="$(calls)"
PATH="$NO_CODEX" run_aq review-doc --request ../in/request.md ../in/plan.md
check "no codex in PATH: exit 1, «missing tools: codex», never approve (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "missing tools: codex" && [ "$(calls)" = "$before" ] && tmp_clean'

echo "# a wrong input: exit 1, the reason on stderr, codex not run"
printf '' >"$T/in/empty.md"
printf 'a\0b\n' >"$T/in/binary.md"
printf 'secret' >"$T/in/unreadable.md"
chmod 000 "$T/in/unreadable.md"
printf '<svg/>' >"$T/in/flow.svg"
printf 'PNG' >"$T/in/diagram"
mode approve
# refused <what the error says> <args...>
refused() {
    local want="$1" before
    shift
    # shellcheck disable=SC2034 # read by the check below (eval)
    before="$(calls)"
    run_aq review-doc "$@"
    check "${*//$T\//}: exit 1, «$want» (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "$want" && [ "$(calls)" = "$before" ] && tmp_clean'
}
refused "--request <file> with the owner's request" ../in/plan.md
refused "the request file ../in/none.md does not exist" --request ../in/none.md ../in/plan.md
refused "the document ../in/none.md does not exist" --request ../in/request.md ../in/none.md
refused "the document ../in is not a file" --request ../in/request.md ../in
refused "is empty" --request ../in/request.md ../in/empty.md
refused "is not a text file" --request ../in/request.md ../in/binary.md
[ "$(id -u)" = 0 ] || refused "cannot be read" --request ../in/request.md ../in/unreadable.md
refused "the image ../in/none.png does not exist" --request ../in/request.md ../in/plan.md ../in/none.png
refused "is not png, jpg, jpeg, gif or webp" --request ../in/request.md ../in/plan.md ../in/flow.svg
refused "is not png, jpg, jpeg, gif or webp" --request ../in/request.md ../in/plan.md ../in/diagram
refused "the --changed file ../in/none.md does not exist" --request ../in/request.md --changed ../in/none.md ../in/plan.md
refused "--answers needs --previous" --request ../in/request.md --answers ../in/answers.md ../in/plan.md
refused "unknown option --model" --request ../in/request.md --model gpt ../in/plan.md
refused "no document" --request ../in/request.md
refused "--request is given twice" --request ../in/request.md --request ../in/request.md ../in/plan.md
refused "--request needs a value" ../in/plan.md --request
refused "--timeout: a number of seconds expected" --request ../in/request.md --timeout 5m ../in/plan.md
refused "the directory of $T/none/review.md does not exist" --request ../in/request.md --output "$T/none/review.md" ../in/plan.md
cd "$T/elsewhere"
refused "not in a git checkout" --request "$T/in/request.md" "$T/in/plan.md"
chmod 644 "$T/in/unreadable.md"

echo "# -- ends the options"
cd "$T/wt"
printf '# Черновик\n' >"$T/wt/--draft.md"
run_aq review-doc --request ../in/request.md -- --draft.md
check "-- --draft.md: the document, reviewed (exit $CODE: $ERR)" eval '[ "$CODE" = 0 ] && contains "$(cat "$FAKE/stdin")" "THE DOCUMENT (--draft.md)"'
rm "$T/wt/--draft.md"


# --- --pages: a mock-up reviewed in Orca's browser --------------------------------------------------------------------
# An invented canvas: two boards in order (one on the second page, a page that fills), a board without its file, a
# screen the index does not list, a component of a design system (not a screen), notes, a stale support.js of its own,
# the runtime and the reference of the type. An invented page artifact: index.html.
CANVAS="$T/in/canvas"
mkdir -p "$CANVAS/project/flows" "$CANVAS/project/ds/brand" "$CANVAS/artifact-type/reference"
printf 'window.inventedRuntime = 3;\n' >"$CANVAS/artifact-type/dc-runtime.js"
printf '# Format\n' >"$CANVAS/artifact-type/reference/format.md"
for screen in Main flows/Pay Extra ds/brand/Button; do
    printf '<!doctype html><script src="./support.js"></script><x-dc>%s</x-dc>\n' "$screen" >"$CANVAS/project/$screen.dc.html"
done
printf 'window.staleRuntime = 1;\n' >"$CANVAS/project/support.js"
cat >"$CANVAS/project/canvas.json" <<'EOF'
{"v": 3, "title": "Запись в кофейню", "pages": [{"id": "flow", "name": "Поток"}, {"id": "pay", "name": "Оплата"}],
 "boards": {"Main.dc.html": {"x": 0, "y": 0, "w": 390, "h": 844, "title": "Главный"},
            "flows/Pay.dc.html": {"x": 500, "y": 0, "w": 1440, "h": 900, "title": "Оплата", "page": "pay", "expand": "fill",
                                  "is_interactive": true},
            "Gone.dc.html": {"x": 0, "y": 1000, "w": 390, "h": 844, "title": "Удалённый"}},
 "order": ["flows/Pay.dc.html", "Main.dc.html", "Gone.dc.html"],
 "notes": {"n1": {"x": 0, "y": -300, "text": "Запись", "kind": "title1", "maxW": 1800},
           "n2": {"x": 0, "y": 900, "text": "Оплата картой\nили наличными", "page": "pay"},
           "n3": {"x": 5, "y": 5, "kind": "arrow"}}}
EOF
PAGE="$T/in/page"
mkdir -p "$PAGE"
printf '<!doctype html><title>Запись</title><button>10:00</button>\n' >"$PAGE/index.html"
# fingerprint <dir>: the paths, types, sizes, modes, times and contents of everything in it.
fingerprint() { (cd "$1" && find . -printf '%p %y %s %m %T@\n' | sort && find . -type f -exec md5sum {} + | sort); }
# shellcheck disable=SC2034 # read by the checks below (eval)
CANVAS_PRINT="$(fingerprint "$CANVAS")" PAGE_PRINT="$(fingerprint "$PAGE")"
# The arguments of the last codex call, -o shown as <report>, -c as <config>, -i as <image>.
pages_shape() {
    awk 'p == "-o" { print "<report>"; p = ""; next } p == "-c" { print "<config>"; p = ""; next }
        p == "-i" { print "<image>"; p = ""; next } { print; p = $0 }' "$FAKE/args" | paste -sd ' ' -
}
run_dir() { dirname "$(values -o)"; }
# The -c settings a run with the browser must get, for the run directory <run>: the sandbox and nothing else.
sandbox() {
    printf '%s\n' 'default_permissions="agent_queue_review"' 'permissions.agent_queue_review.extends=":read-only"' \
        'permissions.agent_queue_review.network.enabled=true' \
        "permissions.agent_queue_review.filesystem={\"$1/shots\"=\"write\"}" \
        "shell_environment_policy.set.ORCA_BROWSER_SCREENSHOT_TMPDIR=\"$1/shots\""
}
# url_path <file:// URL>: the path it names, percent-decoded.
url_path() { local p="${1#file://}"; printf '%b' "${p//%/\\x}"; }
# run_tab: the tab and the profile the run had while codex ran — «<page> <profile> <url> <split> <label>».
run_tab() {
    jq -r --slurpfile profiles "$FAKE/during-profiles" '.[] | select(.browserPageId | startswith("page-"))
        | . as $t | [.browserPageId, .profileId, .url, .split,
            ($profiles[0][] | select(.id == $t.profileId) | .label)] | join(" ")' "$FAKE/during-tabs" 2>/dev/null
}
# fresh: no trace of an earlier run of the fakes; the Orca of the owner only, git as it is.
fresh() {
    rm -f "$FAKE/pid" "$FAKE/stdin" "$FAKE/during-tabs" "$FAKE/during-profiles" "$FAKE/orca-status" "$FAKE/orca-fail" \
        "$FAKE/orca-lost" "$FAKE/orca/calls" "$FAKE/events" "$FAKE/last-output" "$FAKE/event-format" "$FAKE/git-fail" \
        "$FAKE/git-fail-after"
    rm -rf "$FAKE/run"
}
# owner_orca: the fake Orca back to the owner's tabs and profiles, after a scenario that left something there.
owner_orca() {
    printf '%s\n' "$OWNER_TABS" >"$FAKE/orca/tabs"
    printf '%s\n' "$OWNER_PROFILES" >"$FAKE/orca/profiles"
}
# The Orca commands codex ran, as the run printed them (their event lines), one per line.
codex_orca() { jq -r '.item.command' "$FAKE/events" 2>/dev/null | sed -n "s|^/bin/bash -lc '\(.*\)'$|\1|p"; }

echo "# --pages: a Design canvas, from the main checkout, no document"
cd "$P"
mode browse
fresh
run_aq review-doc --request "$T/in/request.md" --pages "$CANVAS"
check "exit 0, the report on stdout, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "Экраны просмотрены.\n\nVERDICT: approve")" ]'
RUN="$(run_dir)"
same "exec --json --ephemeral -C $MAIN -o <report> $(printf -- '-c <config> %.0s' 1 2 3 4 5)-- -" "$(pages_shape)" \
    "codex exec --json, ephemeral, in the main checkout, no -s, five -c, no -i without images"
same "$(sandbox "$RUN")" "$(values -c)" \
    "the -c settings: the permissions profile agent_queue_review — read-only, the network on, only the screenshots writable — and nothing else of the user's config"
check "the run directory is in the temporary directory: $RUN" eval '[[ "$RUN" == "$T/tmp/tmp."* ]]'
check "Orca was asked first (status), then its tabs listed (the owner's, never closed), then the profile and the tab of the run made: $(orca_calls_of "$T/bin/orca-ide" | head -n 4 | paste -sd '|')" \
    eval '[ "$(orca_calls_of "$T/bin/orca-ide" | head -n 4 | sed -E "s/(label agent-queue review-doc) tmp\.[^ ]+/\1 <run>/; s/--profile profile-[0-9]+/--profile <profile>/")" = "$(printf "%s\n" "status --json" "tab list --worktree all --json" "tab profile create --label agent-queue review-doc <run> --scope isolated --json" "tab create --url about:blank --profile <profile> --split right --json")" ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
read -r TAB_PAGE TAB_PROFILE TAB_URL TAB_SPLIT TAB_LABEL <<<"$(run_tab | head -n 1)" || true
check "while codex ran: the tab of the run, in its own profile «agent-queue review-doc ${RUN##*/}», about:blank, beside the terminal ($(run_tab | paste -sd ',' -))" \
    eval '[ "$(run_tab | wc -l)" = 1 ] && [[ "$TAB_PROFILE" == profile-* ]] && [ "$TAB_URL" = about:blank ] && [ "$TAB_SPLIT" = right ] && [ "$TAB_LABEL" = "agent-queue review-doc ${RUN##*/}" ]'
check "the profile's label names the command and the run" \
    eval 'jq -se --arg id "$TAB_PROFILE" --arg name "agent-queue review-doc ${RUN##*/}" "length == 1 and any(.[0][]; .id == \$id and .label == \$name and .scope == \"isolated\")" "$FAKE/during-profiles" >/dev/null'
prompt
for want in "with the Orca CLI $T/bin/orca-ide. This run" "in Orca's window: page $TAB_PAGE." \
    "$T/bin/orca-ide goto --page $TAB_PAGE --url <URL> --json" "$T/bin/orca-ide snapshot --page $TAB_PAGE" \
    "$T/bin/orca-ide viewport --page $TAB_PAGE --width 390 --height 844 --mobile --json" "set it again after each" \
    "$T/bin/orca-ide screenshot --page $TAB_PAGE --json" "«did not draw a frame»" "$T/bin/orca-ide eval --page $TAB_PAGE" \
    "say in the report which screens you" "tab create --url <URL> --profile $TAB_PROFILE --split right --json" \
    "never close a tab or the profile" "run no other Orca command" "not a browser tool of your own, not the owner's Chrome" \
    "Run each Orca command as a shell command of its own, the executable first: never in a" \
    "pipe, after && or ;, in a loop, a subshell or a script, never through echo, and with no redirection but 2>&1." \
    "executable, the page id and the URL out in full, no shell variable, and give --page $TAB_PAGE (in a tab you" \
    "The command counts a goto or a tab create as viewing only when it ran so and its own answer says" \
    "1. flows/Pay.dc.html — «Оплата», 1440×900, page «Оплата», expand: fill (a page: 1440 wide, as tall as it grows), interactive — file://$RUN/pages/project/flows/Pay.dc.html" \
    "2. Main.dc.html — «Главный», 390×844, page «Поток» — file://$RUN/pages/project/Main.dc.html" \
    "3. Gone.dc.html — «Удалённый», 390×844, page «Поток» — no such file in the copy: file://$RUN/pages/project/Gone.dc.html does not load" \
    "4. Extra.dc.html — not in project/canvas.json" "A Design canvas «Запись в кофейню», 4 screens in the order of project/canvas.json" \
    "$(printf 'The notes of the canvas:\n- title, page «Поток»: Запись\n- sticky, page «Оплата»: Оплата картой\n  или наличными\n===== END THE SCREENS =====')" \
    "open it with goto at its URL" "click through its states and transitions" "also at the phone width 390" \
    "compare it with the neighbouring screens" "could not open or view is a finding of severity high" \
    "never approve a screen you have not viewed" "The copy of the artifact's files is in $RUN/pages" "artifact-type/reference/" \
    "The export had its own project/support.js, which the runtime replaced" "/_blob/" \
    "whose href starts with / is relative to the canvas root, project/" \
    "contradictions with the owner's request and decisions" "$(cat "$T/in/request.md")" "$(printf 'VERDICT: approve\n')"; do
    check "the prompt says «${want//$'\n'/ | }»" contains "$PROMPT_TEXT" "$want"
done
check "the screens come in the order of canvas.json, then the boards and files it does not order; no component of ds/, no note without text" \
    eval '[ "$(sed -n "/BEGIN THE SCREENS/,/END THE SCREENS/p" <<<"$PROMPT_TEXT" | grep -oE "^[0-9]+\. [^ ]+" | paste -sd " " -)" = "1. flows/Pay.dc.html 2. Main.dc.html 3. Gone.dc.html 4. Extra.dc.html" ] && not contains "$PROMPT_TEXT" "Button.dc.html" && not contains "$PROMPT_TEXT" "arrow"'
for absent in "THE DOCUMENT" "No images" "CHANGED" "THE PREVIOUS REPORT" "127.0.0.1" "MCP" "headless" "browser_navigate"; do
    check "no «$absent» without a document, --changed and --previous, nor of the old browser" \
        eval 'contains "$PROMPT_TEXT" "BEGIN THE SCREENS" && not contains "$PROMPT_TEXT" "$absent"'
done
check "the screens are the files of the copy as exported, at their file:// URLs" \
    eval 'cmp -s "$FAKE/run/pages/project/Main.dc.html" "$CANVAS/project/Main.dc.html" && cmp -s "$FAKE/run/pages/project/flows/Pay.dc.html" "$CANVAS/project/flows/Pay.dc.html" && [ "$(url_path "file://$RUN/pages/project/Extra.dc.html")" = "$RUN/pages/project/Extra.dc.html" ] && [ -f "$FAKE/run/pages/project/Extra.dc.html" ] && [ ! -e "$FAKE/run/pages/project/Gone.dc.html" ]'
check "support.js next to the screens is the runtime (project/ and project/flows/), the stale one replaced" \
    eval 'cmp -s "$FAKE/run/pages/project/support.js" "$CANVAS/artifact-type/dc-runtime.js" && cmp -s "$FAKE/run/pages/project/flows/support.js" "$CANVAS/artifact-type/dc-runtime.js"'
check "the directory of the screenshots is there, empty, for this run only" eval '[ -d "$FAKE/run/shots" ] && [ -z "$(ls -A "$FAKE/run/shots")" ]'
check "codex opened each screen with goto in the tab of the run: $(codex_orca | grep -c ' goto ') goto" \
    eval '[ "$(codex_orca | grep -c " goto --page $TAB_PAGE --url file://$RUN/pages/project/")" = 4 ]'
check "both checkouts are clean while codex runs" clean_during
check "reviewed, and the canvas exported is unchanged" eval '[ "$CODE" = 0 ] && [ "$(fingerprint "$CANVAS")" = "$CANVAS_PRINT" ]'
check "after success: every tab of the run closed — its own, the one codex opened in its profile and the one without it —, then its profile deleted; the owner's tabs and profiles untouched" orca_left
check "the tabs went before the profile: $(orca_calls_of "$T/bin/orca-ide" | grep -E '^tab (close|profile delete)' | sed 's/ --json//' | paste -sd ',')" \
    eval '[ "$(orca_calls_of "$T/bin/orca-ide" | grep -E "^tab (close|profile delete)" | tail -n 1)" = "tab profile delete --profile $TAB_PROFILE --json" ] && [ "$(orca_calls_of "$T/bin/orca-ide" | grep -c "^tab close ")" = 3 ]'
check "the owner's tabs were never closed" not grep -qE 'tab close --page owner-' "$FAKE/orca/calls"
check "nothing left in the temporary directory; the bare orca never ran" eval 'tmp_clean && no_bare_orca'

echo "# --pages: a page artifact with its document, an image and a next round, from a worktree"
cd "$T/wt"
mode browse-changes
fresh
run_aq review-doc ../in/plan.md ../in/flow.png --pages ../in/page --request ../in/request.md --changed ../in/changed.md \
    --previous ../in/previous.md --answers ../in/answers.md --timeout 30
check "exit 4, the report on stdout (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 4 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "1. high: экран оплаты обрезан на 390.\n\nVERDICT: changes")" ]'
RUN="$(run_dir)"
same "exec --json --ephemeral -C $MAIN -o <report> $(printf -- '-c <config> %.0s' 1 2 3 4 5)-i <image> -- -" \
    "$(pages_shape)" "from a worktree: -C is the main checkout, the image after the -c settings"
check "the image is attached" cmp -s "$FAKE/images/1" "$T/in/flow.png"
check "--timeout 30 is the time limit" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 30 codex exec "
check "index.html is the file of the copy as exported" cmp -s "$FAKE/run/pages/index.html" "$PAGE/index.html"
prompt
for want in "A page artifact: index.html at file://$RUN/pages/index.html — view it at the width 1440 and at the phone width 390." \
    "THE DOCUMENT (plan.md)" "$(cat "$T/in/plan.md")" "1. flow.png" "CHANGED SCREENS, SECTIONS AND DIAGRAMS" \
    "Review only the changed screens, sections and diagrams" "every changed screen in the browser" \
    "$(cat "$T/in/changed.md")" "$(cat "$T/in/previous.md")" "$(cat "$T/in/answers.md")" "Check every previous finding"; do
    check "the prompt has «${want//$'\n'/ }»" contains "$PROMPT_TEXT" "$want"
done
# With a document whose first line names no section of a picture, the --pages prompt is the review of a mock-up before
# the owner sees it; it asks a draft of a queue task for that line — in the command's own text, before the quotation:
# between the markers of the request only the owner's words.
REQUEST_BLOCK="$(sed -n '/^===== BEGIN THE OWNER'"'"'S REQUEST AND DECISIONS (verbatim) =====$/,/^===== END THE OWNER'"'"'S REQUEST AND DECISIONS (verbatim) =====$/p' <<<"$PROMPT_TEXT" | sed '1d;$d')"
# shellcheck disable=SC2034 # read by the check below (eval)
DRAFT_LINE_ASK="When THE DOCUMENT is the draft text of a queue task and the page is its picture (the entry rule's «Picture of a task»),
the draft's first line must name the picture's section of that task as its heading reads on the page — \`Раздел картины:
«<heading>»\` —: a draft without that line is a finding of severity high, as only that line makes this review the
comparison of the draft with its approved picture."
check "--pages with a document that names no section: the review of a mock-up, which asks a draft for its first line, before the quotation of the request" \
    eval 'contains "$PROMPT_TEXT" "$DRAFT_LINE_ASK" && contains "$PROMPT_TEXT" "Review a mock-up before it is shown to the owner of this project for a decision" &&
        contains "$PROMPT_TEXT" "when nothing must be fixed before the owner sees the mock-up" && not contains "$PROMPT_TEXT" "has already approved" &&
        [ "$(grep -bF -- "the draft'"'"'s first line must name" <<<"$PROMPT_TEXT" | head -n 1 | cut -d: -f1)" -lt "$(grep -bF -- "===== BEGIN THE OWNER" <<<"$PROMPT_TEXT" | head -n 1 | cut -d: -f1)" ]'
check "between the markers of the request only the owner's words, as in the request file" [ "$REQUEST_BLOCK" = "$(cat "$T/in/request.md")" ]
check "no canvas words for a page artifact" \
    eval 'contains "$PROMPT_TEXT" "A page artifact:" && not contains "$PROMPT_TEXT" "canvas.json" && not contains "$PROMPT_TEXT" "support.js"'
check "from a worktree: both checkouts are clean while codex runs" clean_during
check "reviewed, and the page exported is unchanged" eval '[ "$CODE" = 4 ] && [ "$(fingerprint "$PAGE")" = "$PAGE_PRINT" ]'
check "after exit 4: every tab of the run closed, its profile deleted, nothing left" eval 'orca_left && tmp_clean'

echo "# --pages with the draft of a task on a shared page: the draft's first line names the chosen card; the picture is approved"
# Two cards, A and B, with the same first point; A has a second one. The draft of A misses it: only the first line,
# which names card A, tells it from a correct draft of B — the prompt carries that line and says it chooses the section.
# That line makes the prompt the short review after the owner's «Утверждаю» (the entry rule's «Picture of a task»): the
# draft against the picture the owner has approved, no new screen, state or scenario, the picture's look no finding.
mkdir -p "$T/in/shared"
printf '<!doctype html><title>Картина</title><section><h2>Задача A</h2><ul><li>Кнопка видна</li><li>Кнопка работает</li></ul></section><section><h2>Задача B</h2><ul><li>Кнопка видна</li></ul></section>\n' \
    >"$T/in/shared/index.html"
printf 'Раздел картины: «Задача A»\n\n## Готово, когда\n\n- Кнопка видна\n' >"$T/in/draft.md"
mode browse
fresh
run_aq review-doc --request ../in/request.md --pages ../in/shared ../in/draft.md
prompt
check "exit 0 (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR")})" [ "$CODE" = 0 ]
check "the prompt has the draft whole, its first line naming card A, as THE DOCUMENT" \
    eval 'contains "$PROMPT_TEXT" "THE DOCUMENT (draft.md)" && contains "$PROMPT_TEXT" "$(cat "$T/in/draft.md")"'
PICTURE_COMPARE="- discrepancies between the draft and the picture's section of this task: the scope, the steps, the screens and states,
  «Не делаем» and the «Готово, когда» points both ways — a point missing on one side or said otherwise there is a
  finding. That task's section is the one the draft's first line names; on a page of several tasks, a draft whose first
  line names none of its sections is a finding;"
PICTURE_NOTHING_NEW="The owner has approved the picture as it is. Never ask for a screen, state or scenario it does not show — neither on the
picture nor in the draft. A screen or scenario that the draft has and the picture does not show is a finding whose fix
takes it out of the draft, never one that adds it to the picture; errors, empty screens and rare states belong in the
draft as a list, not on the picture as frames, and are no finding there. The look of the picture — its layout, colours
and invented data — is no finding. When the fix of a finding changes what the picture shows, say so in the finding: the
owner then approves a new version of the picture."
for want in "Review the draft text of a queue task against its picture, which the owner of this project has already approved (the
entry rule's «Picture of a task»: the owner sees the picture without a review, and this review comes after the owner's
«Утверждаю», before the task is enqueued)." \
    "You view the approved picture, the screens of the artifact in Orca's built-in browser" \
    "find the section of this task — the one the draft's first line names — and click through what it shows: its steps,
  its variants and the main scenario of each, its screens and states;" \
    "never approve a draft against a picture you have not viewed." \
    "$PICTURE_COMPARE" "$PICTURE_NOTHING_NEW" \
    "- contradictions of the draft with the owner's request and decisions, quoted verbatim below: they bind the draft;" \
    "- discrepancies of the draft with the code and documentation of this repository;" \
    "- unclear or ambiguous wording of the draft, and «Готово, когда» points that no one could check;" \
    "$(printf 'VERDICT: approve\nwhen nothing must be fixed before the task is enqueued, and otherwise exactly\nVERDICT: changes')"; do
    check "the draft against its approved picture: the prompt says «${want//$'\n'/ }»" contains "$PROMPT_TEXT" "$want"
done
for gone in "Review a mock-up before it is shown" "before the owner sees the mock-up" "- missing screens, states and steps;" \
    "overlapping or clipped elements" "a layout that breaks at the phone width" "the draft's first line must name"; do
    check "the draft against its approved picture: no «$gone» of the review of a mock-up before it is shown" not contains "$PROMPT_TEXT" "$gone"
done
check "the comparison and «nothing new» stand before the quotation of the request" \
    eval '[ "$(grep -bF -- "Never ask for a screen, state or scenario" <<<"$PROMPT_TEXT" | head -n 1 | cut -d: -f1)" -lt "$(grep -bF -- "===== BEGIN THE OWNER" <<<"$PROMPT_TEXT" | head -n 1 | cut -d: -f1)" ]'
check "codex viewed the approved picture in the tab of the run" eval 'codex_orca | grep -q " goto --page .* --url file://.*/pages/index.html"'
check "everything of the run closed" eval 'orca_left && tmp_clean'

echo "# --pages, a next round of the draft against its approved picture: CR LF and a byte order mark, --changed and --previous"
printf '\357\273\277Раздел картины: «Задача A»  \r\n\r\n## Готово, когда\r\n\r\n- Кнопка видна\r\n- Кнопка работает\r\n' >"$T/in/draft-crlf.md"
printf -- '- Готово, когда: добавлен пункт «Кнопка работает»\n' >"$T/in/draft-changed.md"
mode browse
fresh
run_aq review-doc --request ../in/request.md --pages ../in/shared --changed ../in/draft-changed.md --previous ../in/previous.md \
    --answers ../in/answers.md ../in/draft-crlf.md
prompt
check "exit 0 (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR")})" [ "$CODE" = 0 ]
for want in "against its picture, which the owner of this project has already approved" "$PICTURE_NOTHING_NEW" \
    "The draft was reviewed before and then edited — and the picture too, when the owner has approved a new version of it
since. Review only the changes named in CHANGED SCREENS, SECTIONS AND DIAGRAMS, every changed screen in the browser;" \
    "$(cat "$T/in/draft-changed.md")" "$(cat "$T/in/previous.md")" "$(cat "$T/in/answers.md")" "Check every previous finding" \
    "when nothing must be fixed before the task is enqueued"; do
    check "a next round of the draft: the prompt says «${want//$'\n'/ }»" contains "$PROMPT_TEXT" "$want"
done
check "a next round of the draft: no «The mock-up was reviewed before»" not contains "$PROMPT_TEXT" "The mock-up was reviewed before"
check "everything of the run closed" eval 'orca_left && tmp_clean'

echo "# --pages with a draft whose section line is not its first line: the review of a mock-up, which asks for that line"
printf '## Готово, когда\n\nРаздел картины: «Задача A»\n\n- Кнопка видна\n' >"$T/in/draft-late.md"
mode browse
fresh
run_aq review-doc --request ../in/request.md --pages ../in/shared ../in/draft-late.md
prompt
check "exit 0 (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR")})" [ "$CODE" = 0 ]
check "a section line not first: the review of a mock-up before it is shown, which asks the draft for its first line" \
    eval 'contains "$PROMPT_TEXT" "Review a mock-up before it is shown" && contains "$PROMPT_TEXT" "$DRAFT_LINE_ASK" && not contains "$PROMPT_TEXT" "has already approved"'
check "everything of the run closed" eval 'orca_left && tmp_clean'

echo "# --pages in an Orca terminal: ORCA_CLI_COMMAND is the Orca CLI"
mode browse
fresh
ORCA_CLI_COMMAND="$T/shim/orca" run_aq review-doc --request ../in/request.md --pages ../in/page
prompt
check "--pages without a document: no comparison with a draft asked" \
    eval 'not contains "$PROMPT_TEXT" "the draft'"'"'s first line" && not contains "$PROMPT_TEXT" "has already approved"'
check "exit 0 (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR")})" [ "$CODE" = 0 ]
check "the prompt names ORCA_CLI_COMMAND as the Orca CLI" contains "$PROMPT_TEXT" "with the Orca CLI $T/shim/orca. This run"
check "every Orca call went through ORCA_CLI_COMMAND — the command's and codex's —, none through orca-ide or the bare orca" \
    eval '[ -s "$FAKE/orca/calls" ] && [ "$(grep -vc "^$T/shim/orca " "$FAKE/orca/calls")" = 0 ] && no_bare_orca'
check "codex's goto is the one of ORCA_CLI_COMMAND, and counted" eval 'codex_orca | grep -q "^$T/shim/orca goto --page "'
check "everything of the run closed" eval 'orca_left && tmp_clean'

echo "# --pages with Orca's shim in HOME, which bin/agent-queue puts first on PATH: without ORCA_CLI_COMMAND, orca-ide"
mkdir -p "$HOME/.config/orca/linux-orca-cli-shim"
cp "$T/fake-orca" "$HOME/.config/orca/linux-orca-cli-shim/orca"
mode browse
fresh
run_aq review-doc --request ../in/request.md --pages ../in/page
prompt
check "exit 0, the prompt names orca-ide as the Orca CLI, not the shim (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && contains "$PROMPT_TEXT" "with the Orca CLI $T/bin/orca-ide. This run"'
check "every Orca call went through orca-ide — the command's and codex's —, none through the shim or the bare orca" \
    eval '[ -s "$FAKE/orca/calls" ] && [ "$(grep -vc "^$T/bin/orca-ide " "$FAKE/orca/calls")" = 0 ] && no_bare_orca'
check "everything of the run closed" eval 'orca_left && tmp_clean'
rm -rf "$HOME/.config/orca"

echo "# --pages with the Orca CLI at a path with a space (ORCA_CLI_COMMAND): one tool — found and used, or named whole"
# SPACED: an executable fake Orca CLI in a directory whose name has a space; the prompt writes it shell-quoted.
mkdir -p "$T/orca cli"
SPACED="$T/orca cli/orca"
cp "$T/fake-orca" "$SPACED"
mode browse
fresh
ORCA_CLI_COMMAND="$SPACED" run_aq review-doc --request ../in/request.md --pages ../in/page
prompt
check "the path with a space is found: no «missing tools», exit 0, the prompt names it as the Orca CLI (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR" | cut -c 1-160)})" \
    eval '[ "$CODE" = 0 ] && not contains "$ERR" "missing tools" && contains "$PROMPT_TEXT" "with the Orca CLI $(printf %q "$SPACED"). This run"'
check "every Orca call went through it — the command's and codex's, codex's goto counted —, none through orca-ide or the bare orca" \
    eval '[ -s "$FAKE/orca/calls" ] && [ "$(grep -vc "^$SPACED " "$FAKE/orca/calls")" = 0 ] && grep -q "^$SPACED goto --page " "$FAKE/orca/calls" && no_bare_orca'
check "everything of the run closed" eval 'orca_left && tmp_clean'
fresh
before="$(calls)"
ORCA_CLI_COMMAND="$T/no orca/orca" run_aq review-doc --request ../in/request.md --pages ../in/page
check "a missing one at a path with a space: exit 1, named once and whole — «missing tools: $T/no orca/orca (this command needs: … jq $T/no orca/orca)» —, codex and Orca not run (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ "$ERR" = "[agent-queue] ERROR: missing tools: $T/no orca/orca (this command needs: git codex timeout jq $T/no orca/orca)." ] && [ "$(calls)" = "$before" ] && [ ! -s "$FAKE/orca/calls" ] && tmp_clean'

echo "# --pages: no approve without viewing"
for case in "no-browser|ran no command of the Orca CLI $T/bin/orca-ide: it did not use Orca's browser" \
    "elsewhere|no command of the Orca CLI opened the copy (4 Orca commands, none a goto --url file://$T/tmp/tmp."; do
    mode "${case%%|*}"
    fresh
    run_aq review-doc --request ../in/request.md --pages ../in/page --output "$T/elsewhere/unseen.md"
    check "${case%%|*}: exit 1, the reason on stderr, though the report says approve; nothing on stdout or in --output (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/unseen.md" ] && contains "$ERR" "${case#*|}" && contains "$ERR" "VERDICT: approve"'
    check "${case%%|*}: every tab of the run closed, its profile deleted, nothing left" eval 'orca_left && tmp_clean'
done

echo "# --pages: only a goto or tab create run on its own, in a tab of the run, whose answer says ok, is viewing"
# <mode>:<the line of $FAKE/orca-fail>: each goto piped through head while Orca refuses it (browser_host_unavailable —
# the pipe ends with 0), written out by echo, without --page, in a tab opened without the profile of the run, on its
# own while Orca answers no with exit code 0, and to a URL that begins as one of the copy and leaves it by ...
for case in "piped:goto|browser_host_unavailable" "echo:" "no-page:" "other-tab:" "gotos:goto|browser_host_unavailable|0" \
    "dotdot:"; do
    mode "${case%%:*}"
    fresh
    [ -z "${case#*:}" ] || printf '%s\n' "${case#*:}" >"$FAKE/orca-fail"
    run_aq review-doc --request ../in/request.md --pages ../in/page --output "$T/elsewhere/unseen.md"
    check "${case%%:*}: exit 1, «no command of the Orca CLI opened the copy», though the report says approve; nothing on stdout or in --output (exit $CODE: $(head -n 1 <<<"$ERR" | cut -c 1-160))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/unseen.md" ] && contains "$ERR" "no command of the Orca CLI opened the copy (" && contains "$ERR" "VERDICT: approve"'
    check "${case%%:*}: every tab of the run closed, also one codex opened itself, its profile deleted, the owner's untouched, nothing left" \
        eval 'orca_left && tmp_clean'
done
# The same in the events as codex may print them, and the commands that do count.
for case in "quoted:" "quoted:shlex" "quoted:plain" "tab-only:" "browse:shlex" "browse:plain" "browse:direct"; do
    mode "${case%%:*}"
    fresh
    format="${case#*:}"
    [ -z "$format" ] || printf '%s\n' "$format" >"$FAKE/event-format"
    run_aq review-doc --request ../in/request.md --pages ../in/page
    check "${case%%:*}${format:+, the events $format}: viewing — exit 0, the report on stdout, everything of the run closed (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR" | cut -c 1-160)})" \
        eval '[ "$CODE" = 0 ] && contains "$OUT" "VERDICT: approve" && orca_left && tmp_clean'
done
check "quoted, tab-only and the event formats: the bare orca never ran" no_bare_orca

echo "# --pages: a command of codex that also lists the tabs does not make the owner's tabs those of the run"
mode combined
fresh
run_aq review-doc --request ../in/request.md --pages ../in/page
check "exit 0: the goto run on its own counts (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR" | cut -c 1-160)})" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "VERDICT: approve"'
check "the output of tab create && tab list named the owner's tabs: $(grep -o 'owner-[0-9]' "$FAKE/last-output" | sort -u | paste -sd ' ')" \
    eval '[ "$(grep -o "owner-[0-9]" "$FAKE/last-output" | sort -u | paste -sd " ")" = "owner-1 owner-2" ]'
check "the owner's tabs were never closed; the tab of the combined command, in the profile of the run, closed with it, the profile deleted" \
    eval 'not grep -qE "tab close --page owner-" "$FAKE/orca/calls" && orca_left && tmp_clean'

echo "# --pages: the main checkout changed while codex ran — the review is not used"
for case in "browse-untracked|?? stray.txt" "browse-commit|HEAD "; do
    mode "${case%%|*}"
    fresh
    run_aq review-doc --request ../in/request.md --pages ../in/page --output "$T/elsewhere/changed.md"
    check "${case%%|*}: exit 1, nothing on stdout or in --output, the change named (exit $CODE: $(head -n 2 <<<"$ERR" | paste -sd ' '))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/changed.md" ] && contains "$ERR" "the main checkout $MAIN changed while Codex ran" && contains "$ERR" "${case#*|}"'
    check "${case%%|*}: every tab of the run closed, its profile deleted, nothing left" eval 'orca_left && tmp_clean'
done
rm -f "$P/stray.txt"
git -C "$P" reset -q --hard HEAD~1

echo "# --pages: Orca not there or refusing — exit 1 with the reason, codex not run"
mode browse
# orca_refused <name> <want> [<status> [<fail>]]: a run with the fake Orca answering status <status> and failing <fail>.
orca_refused() {
    local name="$1" want="$2" before
    fresh
    [ -z "${3:-}" ] || printf '%s\n' "$3" >"$FAKE/orca-status"
    [ -z "${4:-}" ] || printf '%s\n' "$4" >"$FAKE/orca-fail"
    before="$(calls)"
    run_aq review-doc --request ../in/request.md --pages ../in/page
    check "$name: exit 1, «$want», codex not run, no profile or tab left, nothing written (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "$want" && [ "$(calls)" = "$before" ] && orca_left && tmp_clean'
}
orca_refused "Orca not running" "Orca does not answer (orca status: app running: false, runtime: not_running)" down
orca_refused "Orca without its desktop window" "Orca has no desktop window (orca status: desktopWindowStatus unavailable)" headless
orca_refused "the connection to Orca refused" "runtime_access_denied: Permission denied connecting to Orca (EPERM)." denied
orca_refused "the Orca CLI not ready, its words on stderr only" "failed (exit 1): Orca CLI is not ready; reopen Orca or register the CLI again." not-ready
orca_refused "no profile" "Orca could not create the browser profile of this run: profile_error" ok "profile create|profile_error"
check "no profile, one answer that says no for a reason of Orca's own: no profile looked up by the label" \
    not grep -q "tab profile list" "$FAKE/orca/calls"
orca_refused "no tab: the browser host away" "Orca could not open the tab of this run in its browser: browser_host_unavailable" \
    ok "tab create|browser_host_unavailable"
check "no tab: the profile made before the refusal was deleted" \
    eval 'grep -q "tab profile create" "$FAKE/orca/calls" && grep -q "tab profile delete --profile profile-" "$FAKE/orca/calls"'
orca_refused "the tabs of Orca not listed before the run" "Orca could not list the tabs of its browser: runtime_error" \
    ok "tab list|runtime_error"
check "the tabs not listed: no profile made" not grep -q "tab profile create" "$FAKE/orca/calls"
# A list answered with nothing at all, exit code 0, is no list either.
fresh
printf 'tab list|empty\n' >"$FAKE/orca-lost"
before="$(calls)"
run_aq review-doc --request ../in/request.md --pages ../in/page
check "the tabs of Orca answered with nothing: exit 1, «Orca listed no tabs of its browser (tab list)», codex not run, no profile made, nothing left (exit $CODE: $(head -n 1 <<<"$ERR" | cut -c 1-160))" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "Orca listed no tabs of its browser (tab list)" && [ "$(calls)" = "$before" ] && not grep -q "tab profile create" "$FAKE/orca/calls" && orca_left && tmp_clean'
# Nor is a status answered with nothing at all an Orca that answers.
fresh
printf 'status|empty\n' >"$FAKE/orca-lost"
before="$(calls)"
run_aq review-doc --request ../in/request.md --pages ../in/page
check "orca status answered with nothing: exit 1, «Orca does not answer (orca status: no answer)», codex not run, no profile made (exit $CODE: $(head -n 1 <<<"$ERR" | cut -c 1-160))" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "Orca does not answer (orca status: no answer)" && [ "$(calls)" = "$before" ] && not grep -q "tab profile create" "$FAKE/orca/calls" && orca_left && tmp_clean'

echo "# --pages: a profile Orca made without saying so is found by the label of the run and deleted"
# <the line of $FAKE/orca-lost after «profile create|»>:<what the answer was>: lost (nothing, exit 1); nothing at all
# with exit 0, which jq 1.6 reads as no input — the jq of this check reads it so too —; the errors of the way to Orca
# the CLI answers when it got no answer (a timeout, Orca closing the connection before the answer, an answer it could
# not read), which say nothing of what Orca did; and the answer printed twice.
for case in "drop:lost" "empty:nothing, exit 0" "transport runtime_timeout:runtime_timeout" \
    "transport runtime_unavailable:runtime_unavailable" "transport invalid_runtime_response:invalid_runtime_response" \
    "twice:printed twice"; do
    mode browse
    fresh
    printf 'profile create|%s\n' "${case%%:*}" >"$FAKE/orca-lost"
    before="$(calls)"
    run_aq review-doc --request ../in/request.md --pages ../in/page
    check "the answer to tab profile create ${case#*:}: exit 1, «did not confirm the browser profile», codex not run (exit $CODE: $(head -n 1 <<<"$ERR" | cut -c 1-160))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "Orca did not confirm the browser profile of this run (tab profile create)" && [ "$(calls)" = "$before" ]'
    check "the answer ${case#*:}: the profiles listed, the one labelled «agent-queue review-doc tmp.…» deleted, nothing left: $(orca_calls_of "$T/bin/orca-ide" | grep '^tab profile' | sed -E 's/ tmp\.[^ ]+/ <run>/' | paste -sd '|')" \
        eval 'grep -q "tab profile list --json" "$FAKE/orca/calls" && grep -q "tab profile delete --profile profile-" "$FAKE/orca/calls" && orca_left && tmp_clean'
done
fresh
printf 'profile create|drop\n' >"$FAKE/orca-lost"
printf 'profile list|runtime_error\n' >"$FAKE/orca-fail"
run_aq review-doc --request ../in/request.md --pages ../in/page
check "the answer lost and the profiles not listed: exit 1 as before, the profile the run may have left named on stderr: $(grep WARNING <<<"$ERR" | cut -c 1-160)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "Orca may have kept the browser profile «agent-queue review-doc tmp." && contains "$ERR" "delete it in Orca" && tmp_clean'
check "only that profile was left — the one with the label of the run, no tab" \
    eval '[ "$(jq -r "map(select(.id != \"owner-work\") | .label) | join(\",\")" "$FAKE/orca/profiles")" = "$(grep -o "agent-queue review-doc tmp\.[A-Za-z0-9]*" <<<"$ERR" | head -n 1)" ]'
owner_orca
fresh
printf 'profile create|slow 2\n' >"$FAKE/orca-lost"
before="$(calls)"
bash "$AQ" review-doc --request ../in/request.md --pages ../in/page >"$T/signal.out" 2>"$T/signal.err" &
aq=$!
for _ in $(seq 100); do
    jq -se 'length == 1 and any(.[0][]; .label | startswith("agent-queue review-doc"))' "$FAKE/orca/profiles" >/dev/null 2>&1 && break
    sleep 0.1
done
CODE=0
kill -TERM "$aq" 2>/dev/null || true
wait "$aq" || CODE=$?
check "TERM while Orca makes the profile: exit 1, «interrupted», codex not run (exit $CODE: $(head -n 1 "$T/signal.err" | cut -c 1-160))" \
    eval '[ "$CODE" = 1 ] && [ ! -s "$T/signal.out" ] && grep -q interrupted "$T/signal.err" && [ "$(calls)" = "$before" ]'
check "TERM while Orca makes the profile: the profile found by its label and deleted, nothing left" \
    eval 'grep -q "tab profile delete --profile profile-" "$FAKE/orca/calls" && orca_left && tmp_clean'

echo "# --pages: git failing on the main checkout — before codex or after it — is exit 1, the review not used"
for case in "head:cannot read HEAD of the checkout $MAIN (git rev-parse, exit 128)" "status:cannot read the checkout $MAIN (git status)"; do
    mode browse
    fresh
    printf '%s\n' "${case%%:*}" >"$FAKE/git-fail"
    before="$(calls)"
    run_aq review-doc --request ../in/request.md --pages ../in/page --output "$T/elsewhere/git.md"
    rm -f "$FAKE/git-fail"
    check "git ${case%%:*} failing before codex: exit 1, «${case#*:}», codex not run, nothing left (exit $CODE: $(head -n 1 <<<"$ERR" | cut -c 1-160))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/git.md" ] && contains "$ERR" "${case#*:}" && [ "$(calls)" = "$before" ] && orca_left && tmp_clean'
done
for case in "head:cannot read HEAD of the checkout $MAIN (git rev-parse, exit 128)" "status:cannot read the checkout $MAIN (git status)"; do
    mode browse-git-fail
    fresh
    printf '%s\n' "${case%%:*}" >"$FAKE/git-fail-after"
    run_aq review-doc --request ../in/request.md --pages ../in/page --output "$T/elsewhere/git.md"
    rm -f "$FAKE/git-fail"
    check "git ${case%%:*} failing after codex: exit 1, «${case#*:}», the report not used (exit $CODE: $(head -n 1 <<<"$ERR" | cut -c 1-160))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/git.md" ] && contains "$ERR" "${case#*:}" && orca_left && tmp_clean'
done
# A repository without a commit: HEAD reads as «(no commit)» before and after, which is no error.
git init -q "$T/unborn"
cd "$T/unborn"
mode browse
fresh
run_aq review-doc --request ../in/request.md --pages ../in/page
check "a main checkout without a commit: exit 0 (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR" | cut -c 1-160)})" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "VERDICT: approve" && orca_left && tmp_clean'
cd "$T/wt"

echo "# --pages: warnings of the Orca CLI on stderr do not spoil its answers"
mode browse
fresh
touch "$FAKE/orca-noise"
run_aq review-doc --request ../in/request.md --pages ../in/page
check "every Orca call warns on stderr: exit 0 all the same, the run's tab and profile closed (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "VERDICT: approve" && not contains "$ERR" "Warning" && orca_left && tmp_clean'
rm -f "$FAKE/orca-noise"

echo "# --pages: codex failing, the time limit and a signal close the tabs and the profile of the run too"
mode browse-fail
fresh
run_aq review-doc --request ../in/request.md --pages ../in/canvas
check "codex failing: exit 1, its code and last output on stderr (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "codex failed (exit 3)" && contains "$ERR" "stream disconnected"'
check "after an error: every tab of the run closed, its profile deleted, nothing left" eval 'orca_left && tmp_clean'
mode browse-hang
fresh
started=$SECONDS
run_aq review-doc --request ../in/request.md --pages ../in/canvas --timeout 2
check "--timeout 2: exit 1 within seconds, the limit named (exit $CODE after $((SECONDS - started)) s: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && [ $((SECONDS - started)) -lt 30 ] && contains "$ERR" "did not finish within 2 s"'
check "after --timeout: codex stopped, every tab of the run closed — those codex opened too —, its profile deleted, nothing left" \
    eval '[ -s "$FAKE/pid" ] && gone "$(cat "$FAKE/pid")" && grep -q "^tab create --url file://" <(orca_calls_of "$T/bin/orca-ide") && orca_left && tmp_clean'
fresh
bash "$AQ" review-doc --request ../in/request.md --pages ../in/canvas >"$T/signal.out" 2>"$T/signal.err" &
aq=$!
for _ in $(seq 100); do
    [ ! -s "$FAKE/pid" ] || break
    sleep 0.1
done
CODE=0
kill -TERM "$aq" 2>/dev/null || true
wait "$aq" || CODE=$?
check "TERM while codex runs: exit 1, «interrupted» (exit $CODE: $(cat "$T/signal.err"))" \
    eval '[ "$CODE" = 1 ] && [ ! -s "$T/signal.out" ] && grep -q interrupted "$T/signal.err"'
check "after a signal: codex stopped, every tab of the run closed, its profile deleted, nothing left, the canvas unchanged" \
    eval '[ -s "$FAKE/pid" ] && gone "$(cat "$FAKE/pid")" && orca_left && tmp_clean && [ "$(fingerprint "$CANVAS")" = "$CANVAS_PRINT" ]'

echo "# --pages: a tab of the run Orca does not close keeps the profile, and the command says so"
mode browse
fresh
printf '%s\n' "tab close --page page-|tab_busy" >"$FAKE/orca-fail"
run_aq review-doc --request ../in/request.md --pages ../in/page
check "the review stands (exit $CODE), a warning names the tabs left open and the profile kept: $(grep WARNING <<<"$ERR" | head -n 1)" \
    eval '[ "$CODE" = 0 ] && contains "$ERR" "tabs of the browser profile of this review are still open in Orca" && contains "$OUT" "VERDICT: approve"'
check "the profile was not deleted with its tabs open (Orca would hand them to the owner's default profile)" \
    eval 'not grep -q "tab profile delete" "$FAKE/orca/calls" && [ "$(jq "[.[] | select(.profileId | startswith(\"profile-\"))] | length" "$FAKE/orca/tabs")" -ge 1 ]'
# The fake Orca back to the owner's: what this scenario left goes.
printf '%s\n' "$OWNER_TABS" >"$FAKE/orca/tabs"
printf '%s\n' "$OWNER_PROFILES" >"$FAKE/orca/profiles"
rm -f "$FAKE/orca-fail"
# Tabs Orca does not list once codex is done — an answer with nothing in it — keep the profile too: they may be open.
mode browse-list-empty
fresh
run_aq review-doc --request ../in/request.md --pages ../in/page
check "the tabs not listed at the end: the review stands (exit $CODE), a warning says the profile stays: $(grep WARNING <<<"$ERR" | head -n 1 | cut -c 1-160)" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "VERDICT: approve" && contains "$ERR" "still open in Orca (they could not be listed): close them there; the profile profile-"'
check "the tabs not listed at the end: the profile was not deleted" not grep -q "tab profile delete" "$FAKE/orca/calls"
owner_orca
rm -f "$FAKE/orca-lost"
# A delete answered with nothing at all is no deletion Orca confirmed: the command says so.
mode browse
fresh
printf 'profile delete|empty\n' >"$FAKE/orca-lost"
run_aq review-doc --request ../in/request.md --pages ../in/page
check "tab profile delete answered with nothing: the review stands (exit $CODE), a warning names the profile as not deleted: $(grep WARNING <<<"$ERR" | head -n 1 | cut -c 1-160)" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "VERDICT: approve" && contains "$ERR" "Orca did not delete the browser profile profile-" && contains "$ERR" "of this review: no answer"'
owner_orca
rm -f "$FAKE/orca-lost"

echo "# --pages: a wrong directory, codex not run"
mode browse
mkdir -p "$T/in/empty" "$T/in/notes/project" "$T/in/no-runtime/project" "$T/in/bad-index/project" "$T/in/blank/project" \
    "$T/in/blank/artifact-type" "$T/in/linked" "$T/in/locked"
printf 'notes\n' >"$T/in/notes/readme.txt"
printf '{"boards": {}}\n' >"$T/in/no-runtime/project/canvas.json"
cp -r "$CANVAS/artifact-type" "$T/in/bad-index/"
printf '[1, 2]\n' >"$T/in/bad-index/project/canvas.json"
cp "$CANVAS/artifact-type/dc-runtime.js" "$T/in/blank/artifact-type/"
printf '{"boards": {}, "order": []}\n' >"$T/in/blank/project/canvas.json"
cp "$PAGE/index.html" "$T/in/linked/"
ln -s "$T/in/request.md" "$T/in/linked/request.md"
cp "$PAGE/index.html" "$T/in/locked/"
printf 'secret' >"$T/in/locked/draft.html"
chmod 000 "$T/in/locked/draft.html"
fresh
refused "the --pages directory ../in/none does not exist" --request ../in/request.md --pages ../in/none
refused "--pages ../in/plan.md is not a directory" --request ../in/request.md --pages ../in/plan.md
refused "the --pages directory ../in/empty is empty" --request ../in/request.md --pages ../in/empty
refused "is neither a Design canvas (project/canvas.json) nor a page artifact (index.html)" --request ../in/request.md --pages ../in/notes
refused "without artifact-type/dc-runtime.js" --request ../in/request.md --pages ../in/no-runtime
refused "is not a canvas index" --request ../in/request.md --pages ../in/bad-index
[ "$(id -u)" = 0 ] || refused "has draft.html, which cannot be read" --request ../in/request.md --pages ../in/locked
chmod 644 "$T/in/locked/draft.html"
refused "has request.md, which is neither a file nor a directory" --request ../in/request.md --pages ../in/linked
refused "--pages is given twice" --request ../in/request.md --pages ../in/page --pages ../in/canvas
mkdir "$P/mock" "$T/wt/mock"
cp "$PAGE/index.html" "$P/mock/"
cp "$PAGE/index.html" "$T/wt/mock/"
ln -s "$P/mock" "$T/elsewhere/mock-alias"
for inside in "$P/mock" "$T/wt/mock" "$T/elsewhere/mock-alias" "$T/elsewhere/../wt/mock" mock; do
    refused "is inside the checkout" --request ../in/request.md --pages "$inside"
done
rm -r "$P/mock" "$T/wt/mock"
check "no refusal of the directory asked Orca anything" eval '[ ! -s "$FAKE/orca/calls" ] && orca_left'
# A canvas without a screen is found only once Orca answered: refused before the profile is made.
refused "has no screen" --request ../in/request.md --pages ../in/blank
check "a canvas without a screen: no profile made, nothing left in Orca" eval 'not grep -q "tab profile create" "$FAKE/orca/calls" && orca_left'

echo "# --pages: an export that changes while it is copied — a link in the copy — is refused, codex not run"
# cp of this scenario: the real one, then, when it has made the copy of --pages, a link out of the copy — as if the
# export had changed between the checks and the copy.
mkdir -p "$T/racing-cp"
cat >"$T/racing-cp/cp" <<EOF
#!/usr/bin/env bash
"$(command -v cp)" "\$@" || exit
case "\${*: -1}" in */pages | */folder) ln -s "$T/in/request.md" "\${*: -1}/late-link" ;; esac
EOF
chmod +x "$T/racing-cp/cp"
fresh
# shellcheck disable=SC2034 # read by the check below (eval)
before="$(calls)"
PATH="$T/racing-cp:$PATH" run_aq review-doc --request ../in/request.md --pages ../in/page
check "exit 1, «changed while it was copied: late-link», codex not run, nothing left (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "changed while it was copied: late-link is neither a file nor a directory" && [ "$(calls)" = "$before" ] && tmp_clean && orca_left'
check "the page exported is unchanged" eval '[ "$(fingerprint "$PAGE")" = "$PAGE_PRINT" ]'

echo "# --pages: a long TMPDIR is fine — no socket of a browser of the kit's own in it any more"
LONG="$T/elsewhere/a-temporary-directory-much-longer-than-forty-six-characters-of-old"
mkdir "$LONG"
mode browse
fresh
run_tmpdir "$LONG" review-doc --request ../in/request.md --pages ../in/page
check "TMPDIR of ${#LONG} characters with --pages: exit 0, the copy opened there, nothing left (exit $CODE${ERR:+: $ERR})" \
    eval '[ "$CODE" = 0 ] && grep -q "goto --page page-[0-9]* --url file://$LONG/tmp\." <(codex_orca) && [ -z "$(ls -A "$LONG")" ] && orca_left'

echo "# --pages needs the Orca CLI and jq; a review without it needs neither"
# path_without <dir> <tool>...: a directory of links to every command PATH finds but the tools named, for PATH=<dir>.
path_without() {
    local dir="$1" d f name links
    shift
    mkdir "$dir"
    IFS=: read -ra dirs <<<"$PATH"
    for d in "${dirs[@]}"; do
        [ -d "$d" ] || continue
        links=()
        for f in "$d"/*; do
            name="${f##*/}"
            [ -x "$f" ] && [ ! -d "$f" ] && [ ! -e "$dir/$name" ] && [ ! -L "$dir/$name" ] || continue
            contains " $* " " $name " || links+=("$f")
        done
        [ "${#links[@]}" = 0 ] || ln -s -t "$dir" -- "${links[@]}" 2>/dev/null || true
    done
}
fresh
for tool in orca-ide jq; do
    path_without "$T/path-no-$tool" "$tool"
    # shellcheck disable=SC2034 # read by the check below (eval)
    before="$(calls)"
    PATH="$T/path-no-$tool" run_aq review-doc --request ../in/request.md --pages ../in/page
    check "no $tool in PATH, --pages: exit 1, «missing tools: $tool», codex not run (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "missing tools: $tool" && [ "$(calls)" = "$before" ] && tmp_clean'
done
check "without orca-ide the bare orca in PATH is not taken for it" no_bare_orca
ORCA_CLI_COMMAND="$T/shim/none" run_aq review-doc --request ../in/request.md --pages ../in/page
check "ORCA_CLI_COMMAND naming nothing: exit 1, «missing tools: $T/shim/none», orca-ide not taken in its place (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "missing tools: $T/shim/none" && [ ! -s "$FAKE/orca/calls" ]'
path_without "$T/path-none" orca-ide orca jq
mode approve
PATH="$T/path-none" run_aq review-doc --request ../in/request.md ../in/plan.md
check "no Orca CLI and no jq in PATH, without --pages: exit 0 as before (exit $CODE${ERR:+: $ERR})" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "VERDICT: approve" && tmp_clean'
same "exec -s read-only --ephemeral -C $MAIN -o <report> -- -" "$(shape)" "without --pages: the same codex call as before, -s read-only"

echo "# --pages counts only as an option with its value, as the command reads the options"
# Files named as the options, in the worktree for the run (the request and the document are read from where the command
# starts).
printf '> Запрос из файла с именем --pages.\n' >"$T/wt/--pages"
printf '> Запрос из файла с именем --.\n' >"$T/wt/--"
mode approve
PATH="$T/path-none" run_aq review-doc --request --pages ../in/plan.md
check "--request --pages: a request file named --pages, no Orca CLI or jq — a review of the document, exit 0 (exit $CODE${ERR:+: $ERR})" \
    eval '[ "$CODE" = 0 ] && contains "$(cat "$FAKE/stdin")" "Запрос из файла с именем --pages." && [ "$(shape)" = "exec -s read-only --ephemeral -C $MAIN -o <report> -- -" ]'
PATH="$T/path-none" run_aq review-doc --request ../in/request.md -- --pages
check "-- --pages: a document named --pages after the options, no Orca CLI or jq — exit 0 (exit $CODE${ERR:+: $ERR})" \
    eval '[ "$CODE" = 0 ] && contains "$(cat "$FAKE/stdin")" "THE DOCUMENT (--pages)" && [ "$(shape)" = "exec -s read-only --ephemeral -C $MAIN -o <report> -- -" ]'
for options in "--request -- --pages ../in/page" "--pages ../in/page --request ../in/request.md" \
    "../in/plan.md --timeout 30 --pages ../in/page --request ../in/request.md" \
    "--request ../in/request.md --changed ../in/changed.md --pages ../in/page ../in/plan.md"; do
    read -ra words <<<"$options"
    # shellcheck disable=SC2034 # read by the check below (eval)
    before="$(calls)"
    PATH="$T/path-no-orca-ide" run_aq review-doc "${words[@]}"
    check "$options, no orca-ide: exit 1, «missing tools: orca-ide», codex not run (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "missing tools: orca-ide" && [ "$(calls)" = "$before" ] && tmp_clean'
done
rm "$T/wt/--pages" "$T/wt/--"

# --- --dir: the documents and the mock-up of a folder of the project ---------------------------------------------------
# An invented MVP folder, committed in the worktree: three .md files at the top, one deeper and two under maket/ (all of
# them the document), a stylesheet under maket/ (a source, no document), screens at two depths, one with a space and
# Cyrillic in its name.
FOLDER="$T/wt/docs/mvp"
mkdir -p "$FOLDER/maket/orders" "$FOLDER/notes"
printf '# ТЗ MVP: Запись в кофейню\n\n### Ф1. Запись\n\n- К1.1. Тест: гость выбирает время → запись создана.\n' >"$FOLDER/tz.md"
printf '# План MVP\n\n### mvp-docs — Утверждённые документы MVP\n' >"$FOLDER/plan.md"
printf '# Решения по MVP\n\n> Делаем запись без оплаты.\n' >"$FOLDER/decisions.md"
printf '# Заметки\n\nЭкраны по порядку.\n' >"$FOLDER/notes/screens.md"
printf '# Макет\n\nЭкраны открываются из index.html.\n' >"$FOLDER/maket/README.md"
printf '# Состояния экранов\n\n- Заказы: пусто, загрузка, ошибка.\n' >"$FOLDER/maket/states.md"
printf 'body { margin: 0 }\n' >"$FOLDER/maket/style.css"
printf '<!doctype html><title>Экраны</title><a href="orders/list.html">Заказы</a>\n' >"$FOLDER/maket/index.html"
printf '<!doctype html><title>Заказы</title><p>Пусто</p>\n' >"$FOLDER/maket/orders/list.html"
printf '<!doctype html><title>Ошибка оплаты</title>\n' >"$FOLDER/maket/Ошибка оплаты.html"
git -C "$T/wt" add docs
git -C "$T/wt" commit -q -m "docs/mvp"
# shellcheck disable=SC2034 # read by the checks below (eval)
FOLDER_PRINT="$(fingerprint "$FOLDER")"
printf '{"title": "Запись в кофейню", "tasks": [{"key": "mvp-docs"}]}\n' >"$T/in/plan.json"
# The URL path of the screen with a space and Cyrillic in its name.
ERROR_SCREEN="maket/$(jq -rn '"Ошибка оплаты.html" | @uri')"

echo "# --dir: a folder inside a worktree, from the worktree, with the plan file as its document"
cd "$T/wt"
mode browse
fresh
run_aq review-doc --request ../in/request.md --dir docs/mvp ../in/plan.json --output "$T/elsewhere/folder.md"
check "exit 0, the report on stdout and in --output, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "Экраны просмотрены.\n\nVERDICT: approve")" ] && [ "$(cat "$T/elsewhere/folder.md")" = "$OUT" ]'
RUN="$(run_dir)"
same "exec --json --ephemeral -C $MAIN -o <report> $(printf -- '-c <config> %.0s' 1 2 3 4 5)-- -" "$(pages_shape)" \
    "codex exec --json in the main checkout with the five -c of the sandbox, as with --pages"
same "$(sandbox "$RUN")" "$(values -c)" "the sandbox of --pages: read-only, the network on, only the screenshots writable"
read -r TAB_PAGE TAB_PROFILE _ <<<"$(run_tab | head -n 1)" || true
check "while codex ran: the tab of the run in its profile «agent-queue review-doc ${RUN##*/}»" \
    eval '[ "$(run_tab | wc -l)" = 1 ] && jq -se --arg id "$TAB_PROFILE" --arg name "agent-queue review-doc ${RUN##*/}" "length == 1 and any(.[0][]; .id == \$id and .label == \$name)" "$FAKE/during-profiles" >/dev/null'
check "the screens are the files of the copy of the folder, as they are in the folder" \
    eval 'cmp -s "$FAKE/run/folder/maket/index.html" "$FOLDER/maket/index.html" && cmp -s "$FAKE/run/folder/maket/orders/list.html" "$FOLDER/maket/orders/list.html" && cmp -s "$(url_path "file://$FAKE/run/folder/$ERROR_SCREEN")" "$FOLDER/maket/Ошибка оплаты.html"'
prompt
for want in "The mock-up maket/ of the folder, 3 screens (maket/index.html first, then by their paths); view each at the width 1440 and at the phone width 390:" \
    "1. maket/index.html — file://$RUN/folder/maket/index.html" "2. maket/orders/list.html — file://$RUN/folder/maket/orders/list.html" \
    "3. maket/Ошибка оплаты.html — file://$RUN/folder/$ERROR_SCREEN" \
    "with the Orca CLI $T/bin/orca-ide. This run" "in Orca's window: page $TAB_PAGE." \
    "$T/bin/orca-ide goto --page $TAB_PAGE --url <URL> --json" "--profile $TAB_PROFILE --split right" \
    "not a browser tool of your own, not the owner's Chrome" "open it with goto at its URL" \
    "click through its states and transitions" "view it at the width 1440 and at the phone width 390 (viewport)" \
    "could not open or view is a finding of severity high" "never approve a screen you have not viewed" \
    "The copy of the folder is in $RUN/folder" "a screen, state or transition no" "acceptance criteria that no test could check" \
    "contradictions with the owner's request and decisions" "$(cat "$T/in/request.md")" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE tz.md =====\n%s\n===== END THE FOLDER'"'"'S FILE tz.md =====' "$(cat "$FOLDER/tz.md")")" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE notes/screens.md =====\n%s\n===== END' "$(cat "$FOLDER/notes/screens.md")")" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE maket/README.md =====\n%s\n===== END THE FOLDER'"'"'S FILE maket/README.md =====' "$(cat "$FOLDER/maket/README.md")")" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE maket/states.md =====\n%s\n===== END THE FOLDER'"'"'S FILE maket/states.md =====' "$(cat "$FOLDER/maket/states.md")")" \
    "The .md files of the folder, those under maket/ too, are below" \
    "$(printf '===== BEGIN THE DOCUMENT (plan.json) =====\n%s\n===== END' "$(cat "$T/in/plan.json")")" \
    "No images of diagrams are attached." "$(printf 'VERDICT: approve\n')"; do
    check "the prompt says «${want//$'\n'/ | }»" contains "$PROMPT_TEXT" "$want"
done
same "decisions.md maket/README.md maket/states.md notes/screens.md plan.md tz.md" \
    "$(sed -n "s/^===== BEGIN THE FOLDER'S FILE \(.*\) =====$/\1/p" <<<"$PROMPT_TEXT" | paste -sd ' ' -)" \
    "every .md file of the folder, the whole tree, maket/ too, in the order of their paths"
check "no canvas or page artifact words, no CHANGED or previous report; the stylesheet under maket/ is no document" \
    eval 'not contains "$PROMPT_TEXT" "canvas.json" && not contains "$PROMPT_TEXT" "A page artifact" && not contains "$PROMPT_TEXT" "CHANGED" && not contains "$PROMPT_TEXT" "THE PREVIOUS REPORT" && not contains "$PROMPT_TEXT" "margin: 0" && not contains "$PROMPT_TEXT" "BEGIN THE FOLDER'"'"'S FILE maket/style.css"'
check "codex opened the three screens with goto in the tab of the run" \
    eval '[ "$(codex_orca | grep -c " goto --page $TAB_PAGE --url file://$RUN/folder/maket/")" = 3 ]'
check "both checkouts are clean while codex runs: nothing is written into the folder's worktree" clean_during
check "the folder is unchanged" eval '[ "$(fingerprint "$FOLDER")" = "$FOLDER_PRINT" ]'
check "after success: every tab of the run closed, its profile deleted, nothing left" eval 'orca_left && tmp_clean'

echo "# --dir: a next round from the main checkout, the folder by its absolute path"
cd "$P"
git -C "$T/wt" diff HEAD~1 HEAD -- docs/mvp/tz.md docs/mvp/maket/index.html >"$T/in/folder.diff"
mode browse-changes
fresh
run_aq review-doc --dir "$FOLDER" --request "$T/in/request.md" --changed "$T/in/folder.diff" --previous "$T/in/previous.md" \
    --answers "$T/in/answers.md" --timeout 30
check "exit 4, the report on stdout (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 4 ] && [ -z "$ERR" ] && [ "$OUT" = "$(printf "1. high: экран оплаты обрезан на 390.\n\nVERDICT: changes")" ]'
check "--timeout 30 is the time limit" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 30 codex exec "
prompt
for want in "CHANGED FILES, SECTIONS AND SCREENS" "Review only the changed files, sections and screens" \
    "every changed screen in the browser" "$(cat "$T/in/folder.diff")" "$(cat "$T/in/previous.md")" \
    "$(cat "$T/in/answers.md")" "Check every previous finding" "BEGIN THE FOLDER'S FILE plan.md"; do
    check "the prompt has «${want//$'\n'/ | }»" contains "$PROMPT_TEXT" "$want"
done
check "no extra document: no THE DOCUMENT section and no word on images" \
    eval 'not contains "$PROMPT_TEXT" "BEGIN THE DOCUMENT" && not contains "$PROMPT_TEXT" "No images"'
check "the folder's worktree and the main checkout stay clean, the folder unchanged" \
    eval 'clean_during && [ "$(fingerprint "$FOLDER")" = "$FOLDER_PRINT" ]'
check "after exit 4: every tab of the run closed, its profile deleted, nothing left" eval 'orca_left && tmp_clean'

echo "# --dir: a folder of the main checkout, through a symbolic link to it, from the worktree"
mkdir -p "$P/docs"
cp -R "$FOLDER" "$P/docs/mvp"
git -C "$P" add docs
git -C "$P" commit -q -m "docs/mvp"
ln -s "$P/docs/mvp" "$T/elsewhere/mvp-alias"
cd "$T/wt"
mode browse
fresh
run_aq review-doc --request ../in/request.md --dir "$T/elsewhere/mvp-alias"
check "exit 0, both checkouts clean while codex runs, everything closed (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && clean_during && cmp -s "$FAKE/run/folder/maket/index.html" "$P/docs/mvp/maket/index.html" && orca_left && tmp_clean'

echo "# --dir: no approve without viewing; the main checkout changed"
for case in "no-browser|ran no command of the Orca CLI $T/bin/orca-ide: it did not use Orca's browser" \
    "elsewhere|no command of the Orca CLI opened the copy (4 Orca commands" \
    "browse-untracked|the main checkout $MAIN changed while Codex ran"; do
    mode "${case%%|*}"
    fresh
    run_aq review-doc --request ../in/request.md --dir docs/mvp --output "$T/elsewhere/unseen-folder.md"
    check "${case%%|*}: exit 1, the reason on stderr, though the report says approve; nothing on stdout or in --output (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/unseen-folder.md" ] && contains "$ERR" "${case#*|}" && orca_left && tmp_clean'
done
rm -f "$P/stray.txt"

echo "# --dir with the Orca CLI at a path with a space (ORCA_CLI_COMMAND): found and used"
mode browse
fresh
ORCA_CLI_COMMAND="$SPACED" run_aq review-doc --request ../in/request.md --dir docs/mvp
check "--dir, the Orca CLI at a path with a space: no «missing tools», exit 0, every Orca call through it (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR" | cut -c 1-160)})" \
    eval '[ "$CODE" = 0 ] && not contains "$ERR" "missing tools" && [ -s "$FAKE/orca/calls" ] && [ "$(grep -vc "^$SPACED " "$FAKE/orca/calls")" = 0 ] && grep -q "^$SPACED goto --page " "$FAKE/orca/calls" && orca_left && tmp_clean'

echo "# --dir: a wrong folder, codex not run"
mode browse
# folder <name> <file>...: a folder under $T/in with the files named (the parent directories made), each with a line.
folder() {
    local dir="$T/in/$1" file
    shift
    for file in "$@"; do
        mkdir -p "$(dirname "$dir/$file")"
        printf 'line of %s\n' "$file" >"$dir/$file"
    done
}
folder no-maket tz.md
folder no-screen tz.md maket/notes.txt maket/index.htm
folder no-doc maket/index.html maket/notes.txt notes/readme.txt
folder empty-doc tz.md maket/index.html
: >"$T/in/empty-doc/tz.md"
folder binary-doc maket/index.html
printf 'a\0b\n' >"$T/in/binary-doc/tz.md"
folder empty-maket-doc tz.md maket/index.html maket/states.md
: >"$T/in/empty-maket-doc/maket/states.md"
folder binary-maket-doc tz.md maket/index.html maket/states.md
printf 'a\0b\n' >"$T/in/binary-maket-doc/maket/states.md"
folder linked-file tz.md maket/index.html
ln -s "$T/in/request.md" "$T/in/linked-file/maket/logo.png"
folder linked-maket tz.md
ln -s "$FOLDER/maket" "$T/in/linked-maket/maket"
folder locked-doc tz.md maket/index.html
chmod 000 "$T/in/locked-doc/tz.md"
fresh
refused "the --dir folder ../in/none does not exist" --request ../in/request.md --dir ../in/none
refused "--dir ../in/plan.md is not a directory" --request ../in/request.md --dir ../in/plan.md
refused "has no maket/: the mock-up is part of the review, and a folder whose mock-up nobody viewed is never approved" \
    --request ../in/request.md --dir ../in/no-maket
refused "has no screen: no .html file under maket/" --request ../in/request.md --dir ../in/no-screen
refused "has no document: no .md file in it" --request ../in/request.md --dir ../in/no-doc
refused "has no maket/" --request ../in/request.md --dir docs/mvp/maket
refused "has maket/logo.png, which is neither a file nor a directory (a symbolic link?)" --request ../in/request.md --dir ../in/linked-file
refused "has maket, which is neither a file nor a directory (a symbolic link?)" --request ../in/request.md --dir ../in/linked-maket
[ "$(id -u)" = 0 ] || refused "has tz.md, which cannot be read" --request ../in/request.md --dir ../in/locked-doc
chmod 644 "$T/in/locked-doc/tz.md"
refused "--dir is given twice" --request ../in/request.md --dir docs/mvp --dir docs/mvp
refused "--pages and --dir do not go together" --request ../in/request.md --dir docs/mvp --pages ../in/page
refused "--dir needs a value" --request ../in/request.md --dir
check "no refusal of the folder before the copy asked Orca anything" eval '[ ! -s "$FAKE/orca/calls" ] && orca_left'
# An empty or binary .md file is found in the copy, after Orca answered: refused before the profile is made.
refused "the document ../in/empty-doc/tz.md of --dir is empty" --request ../in/request.md --dir ../in/empty-doc
refused "the document ../in/binary-doc/tz.md of --dir is not a text file" --request ../in/request.md --dir ../in/binary-doc
refused "the document ../in/empty-maket-doc/maket/states.md of --dir is empty" --request ../in/request.md --dir ../in/empty-maket-doc
refused "the document ../in/binary-maket-doc/maket/states.md of --dir is not a text file" \
    --request ../in/request.md --dir ../in/binary-maket-doc
check "a .md file refused in the copy: no profile made, nothing left in Orca" eval 'not grep -q "tab profile create" "$FAKE/orca/calls" && orca_left'
check "the folder is unchanged" eval '[ "$(fingerprint "$FOLDER")" = "$FOLDER_PRINT" ]'

echo "# --dir: a folder whose only .md file is under maket/ is reviewed, that file the document"
folder maket-doc-only maket/index.html maket/states.md maket/style.css
fresh
run_aq review-doc --request ../in/request.md --dir ../in/maket-doc-only
check "exit 0 (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" eval '[ "$CODE" = 0 ] && [ -z "$ERR" ]'
prompt
same "maket/states.md" "$(sed -n "s/^===== BEGIN THE FOLDER'S FILE \(.*\) =====$/\1/p" <<<"$PROMPT_TEXT" | paste -sd ' ' -)" \
    "maket/states.md is the document, maket/style.css is none"
check "the prompt holds maket/states.md whole" contains "$PROMPT_TEXT" \
    "$(printf '===== BEGIN THE FOLDER'"'"'S FILE maket/states.md =====\nline of maket/states.md\n===== END THE FOLDER'"'"'S FILE maket/states.md =====')"
check "after success: every tab of the run closed, its profile deleted, nothing left" eval 'orca_left && tmp_clean'

echo "# --dir: a folder that changes while it is copied; the Orca CLI and jq needed"
fresh
# shellcheck disable=SC2034 # read by the check below (eval)
before="$(calls)"
PATH="$T/racing-cp:$PATH" run_aq review-doc --request ../in/request.md --dir docs/mvp
check "a link put into the copy: exit 1, «changed while it was copied: late-link», codex not run, nothing left (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "--dir docs/mvp changed while it was copied: late-link is neither a file nor a directory" && [ "$(calls)" = "$before" ] && tmp_clean && orca_left'
for tool in orca-ide jq; do
    PATH="$T/path-no-$tool" run_aq review-doc --request ../in/request.md --dir docs/mvp
    check "no $tool in PATH, --dir: exit 1, «missing tools: $tool», codex not run (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "missing tools: $tool" && [ "$(calls)" = "$before" ] && tmp_clean'
done
PATH="$T/path-no-orca-ide" run_aq review-doc docs/mvp/tz.md --timeout 30 --dir docs/mvp --request ../in/request.md
check "--dir after a document and other options, no orca-ide: exit 1, «missing tools: orca-ide» (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "missing tools: orca-ide" && [ "$(calls)" = "$before" ]'
check "the folder is unchanged" eval '[ "$(fingerprint "$FOLDER")" = "$FOLDER_PRINT" ]'

echo "# nothing left in the repository"
for tree in "$P" "$T/wt"; do
    left="$(git -C "$tree" status --porcelain --untracked-files=all --ignored)"
    check "${tree#"$T"/}: clean${left:+: $(head -n 1 <<<"$left")}" [ -z "$left" ]
done
check "the temporary directory is empty, Orca holds only the owner's tabs and profiles, the bare orca never ran" \
    eval 'tmp_clean && orca_left && no_bare_orca'

finish
