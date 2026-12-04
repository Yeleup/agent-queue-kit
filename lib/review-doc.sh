#!/usr/bin/env bash
# agent-queue review-doc: a Codex review of a document — a plan, specification, mock-up or diagram — before an entry
# session shows it to the owner for a decision (the entry rule, templates/agent-queue.md). Run through bin/agent-queue,
# which checks the tools (git, codex, timeout; with --pages or --dir also jq and the Orca CLI — ORCA_CLI_COMMAND when it
# is set, otherwise orca-ide) and passes the main checkout of the project of the current directory in AQ_MAIN (from a
# worktree as well); no config is read.
#
#   agent-queue review-doc --request <file> [--changed <file>] [--previous <file> [--answers <file>]]
#                          [--output <file>] [--timeout <seconds>] <document> [image...]
#   agent-queue review-doc --request <file> --pages <dir> [the options above] [<document> [image...]]
#   agent-queue review-doc --request <file> --dir <folder> [the options above] [<document> [image...]]
#
#   <document>            the document as text: markdown, plain text or HTML (a Claude Docs document exported to
#                         markdown); options and files may come in any order, `--` ends the options; optional with
#                         --pages and --dir, which then review the document that goes with the mock-up or the folder
#                         too (with --dir, for example, the plan file made from the folder's plan; with --pages, for
#                         example, the draft of a queue task whose picture the page is, after the owner's «Утверждаю»:
#                         a document whose first line is `Раздел картины: «<heading>»` makes the prompt one of the draft
#                         against the picture the owner has already approved — compare the page's section of that task,
#                         the one the line names, with the draft, its «Готово, когда» points both ways, and never ask
#                         for a screen, state or scenario the picture does not show —; another document with --pages
#                         gets the review of a mock-up, which asks for that first line when the document is a draft)
#   image...              the document's diagrams as they rendered: png, jpg, jpeg, gif or webp, attached in this order
#   --request <file>      required: the owner's request and decisions, quoted verbatim; the author's own assessment of
#                         the document is never passed to Codex
#   --pages <dir>         a mock-up that Codex reviews in Orca's built-in browser: the files of an artifact as
#                         `Artifact read` with paths and out_dir saves them, the whole artifact directory — a Design
#                         canvas (project/canvas.json, its .dc.html screens, artifact-type/dc-runtime.js) or a page
#                         artifact (index.html). It must lie outside every checkout of the clone, like --output, and
#                         hold only readable files and directories (no symbolic link)
#   --dir <folder>        the documents of an MVP and its mock-up as files of the project, such as docs/mvp/ of the
#                         worktree of the start skill (skill/agent-queue-start): every .md file of the folder — the whole
#                         tree, maket/ too, in the order of their paths — is the document, and every .html file under
#                         maket/ is a screen, which Codex views and clicks through in Orca's browser, as with --pages, at
#                         the width 1440 and at the phone width 390. Unlike --pages the folder may lie inside a checkout
#                         of the clone, the main one or a worktree: it is copied, and nothing is written into it. It
#                         must have maket/ with at least one screen and at least one .md file, each a non-empty text
#                         file, and hold only readable files and directories (no symbolic link); a folder without a
#                         screen is refused, never reviewed without the browser. Not with --pages
#   --changed <file>      a review of a document already reviewed and then edited: the changed sections and diagrams
#                         (a list or a diff), with --pages the changed screens too, with --dir the changed files and
#                         screens (such as git diff of the folder since the last review); Codex checks only them and
#                         reads the rest as context
#   --previous <file>     the report of the previous round: Codex checks each of its findings again
#   --answers <file>      the author's answer to each previous finding (fixed, or why not); only with --previous
#   --output <file>       the report is also written to <file>, which must lie outside every checkout of the clone
#   --timeout <seconds>   the time limit of the Codex run, 540 by default — under the 10 minutes a Claude Code tool call
#                         may last, so that the command, not the tool, stops a run that is too long and says so; 0 for
#                         none (a run in the background)
#
# Codex runs as `codex exec -s read-only --ephemeral -C <main checkout> -o <report> -i <image>... -- -` with the prompt
# on stdin: a fresh run with a clean context that reads the project's code and documentation and writes nothing. Its
# model, reasoning effort and profile are the user's Codex config. The images are attached as copies named 1.<ext>,
# 2.<ext>, … (codex splits an -i value at commas); the prompt names the original files in the same order. The prompt
# asks for contradictions with the owner's decisions, discrepancies with the code and documentation, missing steps,
# unclear wording and, on the images, overlapping elements and unreadable labels; every finding with its severity; the
# last line exactly «VERDICT: approve» or «VERDICT: changes». The draft of a queue task with --pages (<document> above)
# is reviewed against its approved picture instead: the discrepancies between the draft and the picture's section of
# the task, the owner's decisions, the code and documentation, unclear wording and points no one could check; no new
# screen, state or scenario, and the picture's look is no finding; approve when nothing must be fixed before the task is
# enqueued.
#
# With --pages the directory is copied into the temporary directory (the author's directory is never changed) and the
# copy is checked again: only files and directories. In a canvas project/ and every directory of it with a .dc.html
# screen get the type's runtime artifact-type/dc-runtime.js as support.js, the name the screens load; a support.js of
# the export is replaced, since the canvas serves the runtime there, and the prompt says so.
# Codex views the copy in Orca's built-in browser (lib/review-browser.sh), as file:// URLs: before the copy is made the
# Orca CLI must answer — `orca status`: the runtime reachable, the desktop window there —, then the command lists the
# tabs open in Orca (`tab list --worktree all`: none of them is ever closed by this run), makes a browser profile of
# this run (`tab profile create --label "agent-queue review-doc <token>" --scope isolated`: empty, no cookies or storage
# of the owner) and opens its tab in Orca's window, beside the calling terminal (`tab create --url about:blank --profile
# <profile> --split right`); Orca refusing any of them (browser_host_unavailable) is exit 1, and a profile Orca may
# have made without confirming it (no answer, none within 60 s, a signal, an answer that is not one JSON object, or an
# error of the way to Orca: runtime_timeout, runtime_unavailable, invalid_runtime_response) is looked up by its label
# at the end. codex runs as `codex exec --json --ephemeral -C <main checkout> -o <report> -c <the sandbox> -i
# <image>... -- -`: the sandbox is the permissions profile agent_queue_review, declared whole with -c (nothing is
# written into the user's Codex config) — everything readable and nothing writable, as `-s read-only`, but with the
# network, without which the Orca CLI cannot reach Orca (`-s read-only` refuses its socket), and the directory
# <temporary>/shots writable, where the Orca CLI saves screenshots (ORCA_BROWSER_SCREENSHOT_TMPDIR of Codex's
# commands). The prompt names the Orca CLI (an absolute path), the tab and the profile, the commands Codex drives the
# tab with (goto, snapshot, click, fill, viewport — again after each page load —, screenshot, eval, console, network,
# always with --page; a second tab only with the profile of the run), how to run them so that they count (each on its
# own, with --json), lists the screens with their file:// URLs — a canvas: from project/canvas.json in its order (file,
# title, size, page, expand) and its notes; a page artifact: index.html at 1440 and 390 — and asks Codex to view and
# click through each, a screen it could not view being a high finding. A run is exit 1, whatever its verdict, when its
# events (item.completed of type command_execution) hold no Orca command that viewed the copy: a `goto --url <copy>…`
# (no .. segment out of it) with --page of a tab of the run (its own, or one a `tab create --profile <profile>` of Codex
# made) or a `tab create --url <copy>… --profile <profile>`, run on its own — the CLI first, no pipe, &&, ; or other
# command around it, no redirection but a trailing 2>&1 or 2>/dev/null —, ended with exit code 0 and answered (--json)
# "ok": true. So is a run after which HEAD or `git status --porcelain` of the main checkout differ from before it —
# Codex left `-s read-only` for the browser, and the review of a checkout that changed is not used —, and one where git
# cannot read them (only a branch with no commit yet reads as no HEAD).
#
# --dir works as --pages on a copy of the folder, with the same browser, sandbox and checks. The prompt lists the
# screens — maket/index.html first, then the other .html files under maket/ in the order of their paths — with their
# file:// URLs, each to be viewed at 1440 and 390, and holds every .md file of the folder, those under maket/ too (the
# copy's, checked again), as THE FOLDER'S FILE <path>; the copy is named for the other files.
#
# Exit 0: VERDICT: approve, 4: VERDICT: changes — the report on stdout (and in --output). 1: an error, the reason on
# stderr and nothing on stdout — a usage error, an input file missing, unreadable, empty or not a text file (an image:
# not one of the formats above), --output or TMPDIR inside a checkout of the clone (nothing written, codex not run),
# codex failing, stopped at the time limit or interrupted, no report, or a report whose last non-blank line is not
# exactly one of the two verdict lines (blanks around it aside). With --pages also, before codex runs: the directory
# missing, not a directory, unreadable, empty, inside a checkout of the clone, with an entry that is neither a readable
# file nor a directory, neither a canvas nor a page artifact, a canvas without artifact-type/dc-runtime.js, with a
# project/canvas.json that is not a JSON object with boards or without a screen; the directory changed while it was
# copied (the copy has an entry that is neither a file nor a directory); no Orca CLI, Orca not answering or without its
# desktop window, Orca not listing its tabs or refusing the profile or the tab of the run (browser_host_unavailable),
# git failing on the main checkout; and after it: no Orca command that viewed the copy (above), the main checkout
# changed while codex ran or git failing on it. With --dir likewise: the folder missing, not a directory, unreadable,
# given with --pages, with an entry that is neither a readable file nor a directory, without maket/, without a .html
# file under it or without a .md file, a .md file (maket/ too) empty or not text, changed while it was copied, Orca not
# there or refusing, git failing, no Orca command that viewed the copy, the main checkout changed.
# -h or --help never reaches this script: bin/agent-queue prints the help (lib/help.sh) and runs nothing.
#
# Changes nothing but the --output file, and with --pages and --dir what Orca keeps of the run until its end (a profile
# and its tabs): the prompt, the image copies, the copy of --pages or --dir, the report, codex's log and its screenshots
# live in a temporary directory made in TMPDIR (/tmp when unset), which must lie outside every checkout of the clone,
# symlinks and `..` resolved. At the end — also when the command fails or is stopped; a signal stops codex first — every
# tab of the run is closed — its own tab, those Codex made with a `tab create` run on its own, those of its profile;
# never a tab open before the run —, then its profile is deleted (a profile Orca did not confirm: the one with the label
# of the run; when Orca cannot list its profiles, the label is named on stderr), and the directory is removed. The
# folder of --dir and the directory of --pages are never changed.
set -euo pipefail
shopt -s inherit_errexit

die() {
    printf '[agent-queue] ERROR: %s\n' "$*" >&2
    exit 1
}
[ -n "${AQ_MAIN:-}" ] || die "Run through agent-queue review-doc: it finds the main checkout."

# Orca's browser of --pages and --dir — the Orca CLI, the profile and the tab of the run, the sandbox of Codex, the
# check of its events — and the helpers it shares with review-app: lib/review-browser.sh.
LIB="$(readlink -f -- "${BASH_SOURCE[0]}")" || die "cannot resolve ${BASH_SOURCE[0]}."
LIB="${LIB%/*}"
[ -f "$LIB/review-browser.sh" ] && [ -r "$LIB/review-browser.sh" ] \
    || die "$LIB/review-browser.sh is missing or unreadable: the kit copy is incomplete."
# shellcheck source=lib/review-browser.sh
. "$LIB/review-browser.sh" || die "cannot read $LIB/review-browser.sh."

USAGE="usage: agent-queue review-doc --request <file> [--pages <dir> | --dir <folder>] [--changed <file>] [--previous <file> [--answers <file>]] [--output <file>] [--timeout <seconds>] <document> [image...] (with --pages or --dir the document is optional)"
declare -A OPT=()
DOCUMENT=""
IMAGES=()
options=yes
while [ "$#" -gt 0 ]; do
    if [ "$options" = yes ]; then
        case "$1" in
            --)
                options=no
                shift
                continue
                ;;
            --request | --pages | --dir | --changed | --previous | --answers | --output | --timeout)
                [ "$#" -ge 2 ] && [ -n "$2" ] || die "$1 needs a value. $USAGE"
                [ -z "${OPT[$1]+set}" ] || die "$1 is given twice."
                OPT[$1]="$2"
                shift 2
                continue
                ;;
            -?*) die "unknown option $1. $USAGE" ;;
        esac
    fi
    [ -n "$1" ] || die "an empty file name. $USAGE"
    if [ -z "$DOCUMENT" ]; then
        DOCUMENT="$1"
    else
        IMAGES+=("$1")
    fi
    shift
done
REQUEST="${OPT[--request]:-}"
PAGES="${OPT[--pages]:-}"
DIR="${OPT[--dir]:-}"
CHANGED="${OPT[--changed]:-}"
PREVIOUS="${OPT[--previous]:-}"
ANSWERS="${OPT[--answers]:-}"
OUTPUT="${OPT[--output]:-}"
LIMIT="${OPT[--timeout]:-540}"
[ -z "$PAGES" ] || [ -z "$DIR" ] \
    || die "--pages and --dir do not go together: --pages is an exported artifact, --dir a folder of the project. $USAGE"
[ -n "$DOCUMENT" ] || [ -n "$PAGES" ] || [ -n "$DIR" ] || die "no document. $USAGE"
# BROWSE: Orca's browser is needed — a mock-up of --pages or of --dir.
BROWSE=""
[ -z "$PAGES$DIR" ] || BROWSE=yes
[ -n "$REQUEST" ] || die "--request <file> with the owner's request and decisions, quoted verbatim, is required. $USAGE"
[ -z "$ANSWERS" ] || [ -n "$PREVIOUS" ] || die "--answers needs --previous: they answer the findings of the previous report."
[[ "$LIMIT" =~ ^[0-9]{1,6}$ ]] || die "--timeout: a number of seconds expected, got «$LIMIT»."
LIMIT=$((10#$LIMIT))

# check_image <file>: a readable, non-empty image in a format codex attaches; prints its extension in lower case.
check_image() {
    local file="$1" name ext
    [ -e "$file" ] || die "the image $file does not exist."
    [ -f "$file" ] || die "the image $file is not a file."
    [ -r "$file" ] || die "the image $file cannot be read."
    [ -s "$file" ] || die "the image $file is empty."
    name="$(basename -- "$file")"
    ext="${name##*.}"
    ext="${ext,,}"
    [ "$ext" != "${name,,}" ] || ext=""
    case "$ext" in
        png | jpg | jpeg | gif | webp) printf '%s\n' "$ext" ;;
        *) die "the image $file is not png, jpg, jpeg, gif or webp: render the diagram to one of them." ;;
    esac
}

[ -z "$DOCUMENT" ] || check_text "the document" "$DOCUMENT"
check_text "the request file" "$REQUEST"
[ -z "$CHANGED" ] || check_text "the --changed file" "$CHANGED"
[ -z "$PREVIOUS" ] || check_text "the previous report" "$PREVIOUS"
[ -z "$ANSWERS" ] || check_text "the answers file" "$ANSWERS"
EXTENSIONS=()
for image in "${IMAGES[@]}"; do
    ext="$(check_image "$image")" || exit 1
    EXTENSIONS+=("$ext")
done

# PICTURE: the review of the draft of a queue task against its picture the owner has already approved (the entry rule's
# «Picture of a task»: the picture is shown without review, and Codex compares the task's text with it only after
# «Утверждаю») — --pages with a document whose first line names the picture's section of the task, `Раздел картины:
# «<heading>»` (a CR at its end, a UTF-8 byte order mark before it and blanks after it aside).
PICTURE=""
if [ -n "$PAGES" ] && [ -n "$DOCUMENT" ]; then
    first="$(head -n 1 -- "$DOCUMENT")" || die "cannot read the document $DOCUMENT."
    first="${first%$'\r'}"
    first="${first#$'\357\273\277'}"
    picture_line='^Раздел картины: «.+»[[:space:]]*$'
    [[ ! "$first" =~ $picture_line ]] || PICTURE=yes
fi

# The command creates nothing in any checkout of the clone (the main one and its worktrees), neither the --output report
# nor its temporary files, which stay there for the whole Codex run; both are checked before a file is written. The
# checkouts and the paths are compared canonical, so a symlink or `..` into a checkout counts as inside.
review_checkouts "$AQ_MAIN"
if [ -n "$OUTPUT" ]; then
    [ ! -d "$OUTPUT" ] || die "--output $OUTPUT is a directory."
    [ -d "$(dirname -- "$OUTPUT")" ] || die "--output: the directory of $OUTPUT does not exist."
    real_output="$(realpath -m -- "$OUTPUT")" || die "cannot resolve --output $OUTPUT."
    if tree="$(checkout_of "$real_output")"; then
        die "--output $OUTPUT is inside the checkout $tree: write the report to a temporary directory, not into the repository."
    fi
fi

# --pages: the files of an artifact, outside the checkouts, only readable files and directories; KIND is canvas or page.
# --dir: a folder of the project, anywhere, only readable files and directories, with maket/ and its screens and a .md
# file anywhere in it; KIND is folder.
KIND=""
if [ -n "$DIR" ]; then
    [ -e "$DIR" ] || die "the --dir folder $DIR does not exist."
    [ -d "$DIR" ] || die "--dir $DIR is not a directory: pass the folder of the documents and the mock-up, such as docs/mvp."
    [ -r "$DIR" ] && [ -x "$DIR" ] || die "the --dir folder $DIR cannot be read."
    real_dir="$(realpath -e -- "$DIR")" || die "cannot resolve --dir $DIR."
    odd="$(find "$real_dir" -mindepth 1 ! -type f ! -type d -print -quit 2>/dev/null)" \
        || die "the --dir folder $DIR cannot be read."
    [ -z "$odd" ] || die "--dir $DIR has ${odd#"$real_dir"/}, which is neither a file nor a directory (a symbolic link?): put the file itself into the folder."
    unreadable="$(find "$real_dir" \( ! -readable -o -type d ! -executable \) -print -quit 2>/dev/null)" \
        || die "the --dir folder $DIR cannot be read."
    [ -z "$unreadable" ] || die "--dir $DIR has ${unreadable#"$real_dir"/}, which cannot be read."
    [ -d "$real_dir/maket" ] \
        || die "--dir $DIR has no maket/: the mock-up is part of the review, and a folder whose mock-up nobody viewed is never approved."
    screen="$(cd "$real_dir/maket" && find . -type f -name '*.html' -print -quit)" || die "the --dir folder $DIR cannot be read."
    [ -n "$screen" ] \
        || die "--dir $DIR has no screen: no .html file under maket/, and a folder whose mock-up nobody viewed is never approved."
    doc="$(cd "$real_dir" && find . -type f -name '*.md' -print -quit)" || die "the --dir folder $DIR cannot be read."
    [ -n "$doc" ] || die "--dir $DIR has no document: no .md file in it (pass the folder of the documents and the mock-up, such as docs/mvp)."
    KIND=folder
fi
if [ -n "$PAGES" ]; then
    [ -e "$PAGES" ] || die "the --pages directory $PAGES does not exist."
    [ -d "$PAGES" ] || die "--pages $PAGES is not a directory: pass the directory the artifact's files were saved to."
    [ -r "$PAGES" ] && [ -x "$PAGES" ] || die "the --pages directory $PAGES cannot be read."
    real_pages="$(realpath -e -- "$PAGES")" || die "cannot resolve --pages $PAGES."
    if tree="$(checkout_of "$real_pages")"; then
        die "--pages $PAGES is inside the checkout $tree: export the artifact to a temporary directory, not into the repository."
    fi
    first="$(find "$real_pages" -mindepth 1 -print -quit 2>/dev/null)" || die "the --pages directory $PAGES cannot be read."
    [ -n "$first" ] || die "the --pages directory $PAGES is empty: export the artifact's files into it."
    odd="$(find "$real_pages" -mindepth 1 ! -type f ! -type d -print -quit 2>/dev/null)" \
        || die "the --pages directory $PAGES cannot be read."
    [ -z "$odd" ] || die "--pages $PAGES has ${odd#"$real_pages"/}, which is neither a file nor a directory (a symbolic link?): export the artifact's files themselves."
    unreadable="$(find "$real_pages" \( ! -readable -o -type d ! -executable \) -print -quit 2>/dev/null)" \
        || die "the --pages directory $PAGES cannot be read."
    [ -z "$unreadable" ] || die "--pages $PAGES has ${unreadable#"$real_pages"/}, which cannot be read."
    if [ -f "$real_pages/project/canvas.json" ]; then
        KIND=canvas
        [ -f "$real_pages/artifact-type/dc-runtime.js" ] \
            || die "--pages $PAGES is a Design canvas (project/canvas.json) without artifact-type/dc-runtime.js, the runtime its screens load: export the whole artifact directory."
        jq -e 'type == "object" and (.boards | type) == "object"' "$real_pages/project/canvas.json" >/dev/null 2>&1 \
            || die "project/canvas.json of --pages $PAGES is not a canvas index (a JSON object with boards)."
    elif [ -f "$real_pages/index.html" ]; then
        KIND=page
    else
        die "--pages $PAGES is neither a Design canvas (project/canvas.json) nor a page artifact (index.html): pass the directory the artifact's files were saved to, the whole of it."
    fi
fi

# The temporary directory is made in the canonical TMPDIR, so codex gets absolute paths.
base="${TMPDIR:-/tmp}"
real_base="$(realpath -e -- "$base" 2>/dev/null)" || die "the temporary directory $base (TMPDIR) does not exist."
if tree="$(checkout_of "$real_base")"; then
    die "the temporary directory $base (TMPDIR) is inside the checkout $tree: set TMPDIR to a directory outside the repository."
fi
[[ "$real_base" != *,* ]] || die "the temporary directory $real_base has a comma, which codex reads as a list of images: set TMPDIR to another directory."
# --pages and --dir: the Orca CLI is there.
[ -z "$BROWSE" ] || orca_cli

TMP="$(mktemp -d -p "$real_base")" || die "cannot create a temporary directory in $real_base."
# The tabs and the profile of the run (browser_open) go before the temporary directory, which holds the events that
# name the tabs Codex opened.
# shellcheck disable=SC2329 # run by the trap below
cleanup() {
    browser_close "$TMP/events.jsonl" || true
    rm -rf -- "$TMP"
}
trap cleanup EXIT
# A signal stops codex first — timeout, the only background job, passes it on to codex's process group — and the tabs,
# the profile and the temporary directory go after it.
# shellcheck disable=SC2329 # run by the trap below
interrupted() {
    local pids
    trap - HUP INT TERM
    pids="$(jobs -p)"
    if [ -n "$pids" ]; then
        # shellcheck disable=SC2086 # one process id per word
        kill -TERM $pids 2>/dev/null || true
        wait 2>/dev/null || true
    fi
    die "interrupted: the Codex review did not finish."
}
trap interrupted HUP INT TERM
# --pages and --dir: Orca answers, with its desktop window, before the copy is made.
if [ -n "$BROWSE" ]; then
    ORCA_LOG="$TMP/orca.log"
    orca_ready
fi

PROMPT="$TMP/prompt.md"
COPIES=()
for i in "${!IMAGES[@]}"; do
    COPIES+=("$TMP/$((i + 1)).${EXTENSIONS[$i]}")
    cp -- "${IMAGES[$i]}" "${COPIES[$i]}" || die "cannot copy the image ${IMAGES[$i]}."
done

# The copy of --pages or --dir and the runtime of a canvas as support.js; SCREENS lists the screens for the prompt, DOCS
# the .md files of --dir (their paths in the copy). ORIGIN is the file:// URL of the copy, which Codex opens in Orca's
# browser; SHOTS the directory where the Orca CLI saves Codex's screenshots, the only one its sandbox may write.
COPY="$TMP/pages"
[ -z "$DIR" ] || COPY="$TMP/folder"
SCREENS="$TMP/screens.md"
ORIGIN=""
SHOTS="$TMP/shots"
REPLACED=()
DOCS=()
# check_copied <shown name> <file>: a .md file of the copy of --dir, a part of the prompt: not empty, no NUL byte.
check_copied() {
    local size text
    [ -s "$2" ] || die "the document $1 of --dir is empty."
    size="$(wc -c <"$2")" || die "cannot read the copy of $1."
    text="$(tr -d '\000' <"$2" | wc -c)" || die "cannot read the copy of $1."
    [ "$size" = "$text" ] || die "the document $1 of --dir is not a text file (it has NUL bytes)."
}
if [ -n "$PAGES" ]; then
    cp -R -- "$real_pages" "$COPY" || die "cannot copy --pages $PAGES."
    # The copy is checked again before anything reads or writes through it: the export may have changed since the checks
    # above, and cp -R copies a symbolic link as a link.
    odd="$(find "$COPY" -mindepth 1 ! -type f ! -type d -print -quit 2>/dev/null)" \
        || die "cannot read the copy of --pages $PAGES."
    [ -z "$odd" ] || die "--pages $PAGES changed while it was copied: ${odd#"$COPY"/} is neither a file nor a directory (a symbolic link?)."
    chmod -R u+rwX -- "$COPY" || die "cannot copy --pages $PAGES."
    if [ "$KIND" = canvas ]; then
        mapfile -d '' dirs < <(find "$COPY/project" -type f -name '*.dc.html' -printf '%h\0' | sort -zu) \
            || die "cannot read the copy of --pages."
        for dir in "$COPY/project" "${dirs[@]}"; do
            if [ -e "$dir/support.js" ] && ! cmp -s -- "$dir/support.js" "$COPY/artifact-type/dc-runtime.js"; then
                REPLACED+=("${dir#"$COPY"/}/support.js")
            fi
            cp -f -- "$COPY/artifact-type/dc-runtime.js" "$dir/support.js" || die "cannot put the runtime in $dir."
        done
    fi
elif [ -n "$DIR" ]; then
    # The folder may lie in a checkout: only its copy, outside every checkout, is read from here on — by this command,
    # Orca's browser and Codex.
    cp -R -- "$real_dir" "$COPY" || die "cannot copy --dir $DIR."
    odd="$(find "$COPY" -mindepth 1 ! -type f ! -type d -print -quit 2>/dev/null)" || die "cannot read the copy of --dir $DIR."
    [ -z "$odd" ] || die "--dir $DIR changed while it was copied: ${odd#"$COPY"/} is neither a file nor a directory (a symbolic link?)."
    chmod -R u+rwX -- "$COPY" || die "cannot copy --dir $DIR."
    # The documents — every .md file of the folder, those under maket/ too — in the order of their paths (bytes, as for
    # the screens), each checked again in the copy.
    (cd "$COPY" && find . -type f -name '*.md' -printf '%P\0') >"$TMP/documents" || die "cannot read the copy of --dir $DIR."
    LC_ALL=C sort -z -o "$TMP/documents" "$TMP/documents" || die "cannot read the copy of --dir $DIR."
    mapfile -d '' DOCS <"$TMP/documents" || die "cannot read the copy of --dir $DIR."
    [ "${#DOCS[@]}" -gt 0 ] || die "--dir $DIR changed while it was copied: no .md file in the copy."
    for doc in "${DOCS[@]}"; do
        check_copied "$DIR/$doc" "$COPY/$doc"
    done
fi
if [ -n "$BROWSE" ]; then
    ORIGIN="$(file_url "$COPY")" || die "cannot make the file:// URL of $COPY."
    mkdir -m 700 "$SHOTS" || die "cannot create $SHOTS."

    if [ "$KIND" = canvas ]; then
        # The screens: those of order, then the other boards, then the .dc.html files the index does not list (outside
        # project/ds/, as the canvas shows them); each with its title, size, page and expand, and its URL.
        files="$(cd "$COPY/project" && find . -type f -name '*.dc.html' ! -path './ds/*' -printf '%P\0' | sort -z \
            | jq -Rsc 'split("\u0000") | map(select(length > 0))')" || die "cannot read the copy of --pages."
        jq -r --arg base "$ORIGIN/project/" --argjson files "$files" '
            def line: tostring | gsub("[\r\n]+"; " ");
            def url($file): $base + ($file | split("/") | map(@uri) | join("/"));
            (if (.pages | type) == "array" then .pages else [] end) as $pages
            | def page($id): ($id // ($pages[0].id // null)) as $id
                | if $id == null then null
                  else ($pages | map(select(type == "object" and .id == $id)) | .[0]) as $p
                    | "page «\(($p.name // $id) | line)»" end;
            .boards as $boards
            | ((if (.order | type) == "array" then .order else [] end) + ($boards | keys_unsorted) + $files
                | map(select(type == "string"))
                | reduce .[] as $file ([]; if any(.[]; . == $file) then . else . + [$file] end)) as $screens
            | if ($screens | length) == 0 then error("no screen") else . end
            | "A Design canvas «\((.title // "") | line)», \($screens | length) screens in the order of project/canvas.json (back to front):",
              ($screens | to_entries[] | .key as $n | .value as $file | $boards[$file] as $board
                | [ "\($n + 1). \($file)",
                    ( if ($board | type) == "object" then
                        ([ ("«\($board.title | line)»" | select($board.title != null)),
                           ("\($board.w)×\($board.h)" | select($board.w != null and $board.h != null)),
                           page($board.page),
                           ("expand: fill (a page: \($board.w) wide, as tall as it grows)" | select($board.expand == "fill")),
                           ("interactive" | select($board.is_interactive == true)) ]
                         | map(select(. != null)) | join(", "))
                      else "not in project/canvas.json (the canvas shows it anyway; its size is the $preview of its data-props)" end ),
                    ( if any($files[]; . == $file) then url($file)
                      else "no such file in the copy: \(url($file)) does not load" end ) ]
                | map(select(. != "")) | join(" — ")),
              "",
              "The notes of the canvas:",
              ( [ (if (.notes | type) == "object" then .notes[] elif (.notes | type) == "array" then .notes[] else empty end)
                  | select(type == "object" and (.text | type) == "string" and (.text | length) > 0)
                  | "- " + ([ (if .kind == null then "sticky" elif .kind == "title1" then "title" else (.kind | line) end),
                              page(.page) ] | map(select(. != null)) | join(", "))
                    + ": " + (.text | gsub("\r"; "") | gsub("\n"; "\n  ")) ]
                | if length == 0 then "(none)" else .[] end )
        ' "$COPY/project/canvas.json" >"$SCREENS" 2>/dev/null \
            || die "project/canvas.json of --pages $PAGES has no screen: no board in it and no .dc.html file under project/."
    elif [ "$KIND" = page ]; then
        printf 'A page artifact: index.html at %s/index.html — view it at the width 1440 and at the phone width 390.\n' \
            "$ORIGIN" >"$SCREENS"
    else
        # The screens of the folder: maket/index.html first, then the other .html files under maket/ by their paths.
        (cd "$COPY/maket" 2>/dev/null && find . -type f -name '*.html' -printf '%P\0') >"$TMP/screens" \
            || die "--dir $DIR changed while it was copied: no maket/ in the copy."
        jq -Rrs --arg base "$ORIGIN/maket/" '
            def line: gsub("[\r\n]+"; " ");
            def url($file): $base + ($file | split("/") | map(@uri) | join("/"));
            split("\u0000") | map(select(length > 0)) | sort as $files
            | (($files | map(select(. == "index.html"))) + ($files | map(select(. != "index.html")))) as $screens
            | if ($screens | length) == 0 then error("no screen") else . end
            | "The mock-up maket/ of the folder, \($screens | length) screens (maket/index.html first, then by their paths); view each at the width 1440 and at the phone width 390:",
              ($screens | to_entries[] | "\(.key + 1). maket/\(.value | line) — \(url(.value))")
        ' "$TMP/screens" >"$SCREENS" 2>/dev/null \
            || die "--dir $DIR changed while it was copied: no .html file under maket/ in the copy."
    fi
fi

# The profile and the tab of this run in Orca's browser, which the prompt names; the cleanup closes and deletes them.
[ -z "$BROWSE" ] || browser_open "agent-queue review-doc ${TMP##*/}" about:blank

# section <title> <file>: the file between BEGIN and END lines, appended to the prompt; status 1 when it cannot be read
# (the callers' `|| die` turns errexit off here, hence the chain).
section() {
    {
        printf '\n===== BEGIN %s =====\n' "$1" \
            && cat -- "$2" \
            && { [ -z "$(tail -c 1 -- "$2")" ] || printf '\n'; } \
            && printf '===== END %s =====\n' "$1"
    } >>"$PROMPT"
}

if [ -z "$BROWSE" ]; then
    cat >"$PROMPT" <<'EOF'
Review a document before it is shown to the owner of this project for a decision: a plan, specification, mock-up or
diagram. You are a separate reviewer with a clean context; this review is your whole task. The working directory is the
main checkout of the project, read-only: read its code and documentation to check the document against them, and
change nothing. The rules of the repository's AGENTS.md for entry sessions (the queue for changes, the review of
documents) are not for you: do not enqueue anything and do not start another review.

Look for:
- contradictions with the owner's request and decisions, quoted verbatim below: they bind the document;
- discrepancies with the code and documentation of this repository;
- missing steps;
- unclear or ambiguous wording;
- on the diagram images: overlapping elements and unreadable labels.
EOF
elif [ -n "$PAGES" ]; then
    {
        if [ -n "$PICTURE" ]; then
            cat <<'EOF'
Review the draft text of a queue task against its picture, which the owner of this project has already approved (the
entry rule's «Picture of a task»: the owner sees the picture without a review, and this review comes after the owner's
«Утверждаю», before the task is enqueued). THE DOCUMENT below is the draft; the approved picture is the screens of an
artifact, which you view in Orca's browser. You are a separate reviewer with a clean context; this review is your whole
task. The working directory is the main checkout of the project, read-only: read its code and documentation to check
the draft against them, and change nothing. The rules of the repository's AGENTS.md for entry sessions (the queue for
changes, the review of documents) are not for you: do not enqueue anything and do not start another review.
EOF
            printf '\n'
            browser_prompt "the approved picture, the screens of the artifact"
            cat <<'EOF'
The screens are files of the copy of the artifact, opened as file:// URLs. For each screen of THE SCREENS below:
- open it with goto at its URL and look at it (screenshot, snapshot);
- find the section of this task — the one the draft's first line names — and click through what it shows: its steps,
  its variants and the main scenario of each, its screens and states;
- view it at its size (viewport), and also at the phone width 390 when the section shows screens at that width;
- compare what the section shows with the draft and with its source in the copy below.
A screen you have to review and could not open or view is a finding of severity high, and then your verdict is
changes: never approve a draft against a picture you have not viewed.
EOF
        else
            cat <<'EOF'
Review a mock-up before it is shown to the owner of this project for a decision: the screens of an artifact, which you
view in Orca's browser, and the document that goes with it when there is one. You are a separate reviewer with a clean
context; this review is your whole task. The working directory is the main checkout of the project, read-only: read its
code and documentation to check the mock-up against them, and change nothing. The rules of the repository's AGENTS.md
for entry sessions (the queue for changes, the review of documents) are not for you: do not enqueue anything and do not
start another review.
EOF
            printf '\n'
            browser_prompt "the mock-up itself, the screens of the artifact"
            cat <<'EOF'
The screens are files of the copy of the artifact, opened as file:// URLs. For each screen of THE SCREENS below:
- open it with goto at its URL and look at it (screenshot, snapshot);
- click through its states and transitions: buttons, tabs, menus, fields, links to other screens;
- view it at its size (viewport), and every page — a screen with expand: fill, a page artifact, any screen whose
  layout adapts — also at the phone width 390;
- compare it with the neighbouring screens and with its source in the copy below.
A screen you have to review and could not open or view is a finding of severity high, and then your verdict is
changes: never approve a screen you have not viewed.
EOF
        fi
        printf '\nThe copy of the artifact'"'"'s files is in %s: read them as the sources of the screens, and\n' "$COPY"
        printf 'change nothing there.\n'
        if [ "$KIND" = canvas ]; then
            cat <<'EOF'
In it project/canvas.json is the canvas: its boards, order, pages and notes. The screens are its .dc.html files;
support.js next to them is the Design type's runtime artifact-type/dc-runtime.js under the name the screens load.
artifact-type/reference/ is the reference of the Design type (format.md: the format of the screens). A link between
screens whose href starts with / is relative to the canvas root, project/: as a file:// URL it points at the root of
the file system and loads nothing — open that screen at its URL under project/ of the copy; the link that does not load
is not a finding.
EOF
            if [ "${#REPLACED[@]}" -gt 0 ]; then
                printf 'The export had its own %s, which the runtime replaced, as the canvas serves the runtime there.\n' \
                    "${REPLACED[*]}"
            fi
        fi
        cat <<'EOF'
URLs that start with /_blob/ are files uploaded to the artifact, which the copy does not have: an image or font that
does not load from /_blob/ is not a finding; name the screens that use them.
EOF
        if [ -n "$PICTURE" ]; then
            cat <<'EOF'

Look for:
- discrepancies between the draft and the picture's section of this task: the scope, the steps, the screens and states,
  «Не делаем» and the «Готово, когда» points both ways — a point missing on one side or said otherwise there is a
  finding. That task's section is the one the draft's first line names; on a page of several tasks, a draft whose first
  line names none of its sections is a finding;
- contradictions of the draft with the owner's request and decisions, quoted verbatim below: they bind the draft;
- discrepancies of the draft with the code and documentation of this repository;
- unclear or ambiguous wording of the draft, and «Готово, когда» points that no one could check;
- in the browser: screens and files of the copy that do not load (a file missing from the artifact).
The owner has approved the picture as it is. Never ask for a screen, state or scenario it does not show — neither on the
picture nor in the draft. A screen or scenario that the draft has and the picture does not show is a finding whose fix
takes it out of the draft, never one that adds it to the picture; errors, empty screens and rare states belong in the
draft as a list, not on the picture as frames, and are no finding there. The look of the picture — its layout, colours
and invented data — is no finding. When the fix of a finding changes what the picture shows, say so in the finding: the
owner then approves a new version of the picture.
EOF
        else
            cat <<'EOF'

Look for:
- contradictions with the owner's request and decisions, quoted verbatim below: they bind the mock-up;
- discrepancies with the code and documentation of this repository;
- missing screens, states and steps;
- unclear or ambiguous wording;
- in the browser: overlapping or clipped elements, unreadable labels, a layout that breaks at the phone width, controls
  and transitions that do nothing or lead to the wrong screen, screens and files that do not load (a file of the copy
  that does not load is a file missing from the artifact), errors in the console;
- on the diagram images of the document: overlapping elements and unreadable labels.
EOF
        fi
        if [ -n "$DOCUMENT" ] && [ -z "$PICTURE" ]; then
            cat <<'EOF'
When THE DOCUMENT is the draft text of a queue task and the page is its picture (the entry rule's «Picture of a task»),
the draft's first line must name the picture's section of that task as its heading reads on the page — `Раздел картины:
«<heading>»` —: a draft without that line is a finding of severity high, as only that line makes this review the
comparison of the draft with its approved picture.
EOF
        fi
    } >"$PROMPT"
else
    {
        cat <<'EOF'
Review the documents of an MVP and its mock-up before they are shown to the owner of this project for a decision: the
.md files of a folder (such as the specification, the plan and the owner's decisions) and the screens of its mock-up
maket/, which you view in Orca's browser. You are a separate reviewer with a clean context; this review is your whole task.
The working directory is the main checkout of the project, read-only: read its code and documentation to check the
documents and the mock-up against them, and change nothing. The rules of the repository's AGENTS.md for entry sessions
(the queue for changes, the review of documents) are not for you: do not enqueue anything and do not start another
review.

The .md files of the folder, those under maket/ too, are below, in the order of their paths, each between the lines
BEGIN THE FOLDER'S FILE <path> and END THE FOLDER'S FILE <path>: together they are the document. THE DOCUMENT, when
there is one, goes with them (such as the plan file made from the folder's plan): it must agree with them.
EOF
        printf '\n'
        browser_prompt "the mock-up itself, the screens of maket/"
        cat <<'EOF'
The screens are files of the copy of the folder, opened as file:// URLs. For each screen of THE SCREENS below:
- open it with goto at its URL and look at it (screenshot, snapshot);
- click through its states and transitions: buttons, tabs, menus, fields, links to other screens;
- view it at the width 1440 and at the phone width 390 (viewport);
- compare it with the neighbouring screens, with what the documents say about it and with its source in the copy below.
A screen you have to review and could not open or view is a finding of severity high, and then your verdict is
changes: never approve a screen you have not viewed.
EOF
        printf '\nThe copy of the folder is in %s: its .md files are the documents below, maket/ holds the screens and\n' "$COPY"
        printf 'their sources, and the other files are there for the documents that name them. Read them, and change nothing\n'
        printf 'there.\n'
        cat <<'EOF'

Look for:
- contradictions with the owner's request and decisions, quoted verbatim below: they bind the documents and the
  mock-up;
- discrepancies with the code and documentation of this repository;
- discrepancies between the documents, and between the documents and the mock-up: a screen, state or transition no
  document describes, a function or scenario without its screen;
- missing screens, states and steps;
- requirements and acceptance criteria that no test could check;
- unclear or ambiguous wording;
- in the browser: overlapping or clipped elements, unreadable labels, a layout that breaks at the phone width, controls
  and transitions that do nothing or lead to the wrong screen, screens and files that do not load (a file of the copy
  that does not load is a file missing from the folder), errors in the console;
- on the diagram images of the document: overlapping elements and unreadable labels.
EOF
    } >"$PROMPT"
fi
if [ "${#IMAGES[@]}" -gt 0 ]; then
    printf '\nThe attached images are the diagrams of the document as they rendered, in this order:\n' >>"$PROMPT"
    for i in "${!IMAGES[@]}"; do
        printf '%s. %s\n' "$((i + 1))" "$(basename -- "${IMAGES[$i]}")" >>"$PROMPT"
    done
elif [ -n "$DOCUMENT" ]; then
    printf '\nNo images of diagrams are attached.\n' >>"$PROMPT"
fi
if [ -n "$CHANGED" ] && [ -z "$BROWSE" ]; then
    cat >>"$PROMPT" <<'EOF'

The document was reviewed before and then edited. Review only the changed sections and diagrams named in CHANGED
SECTIONS AND DIAGRAMS; read the rest of the document as context and report a problem there only when a change makes it
wrong.
EOF
elif [ -n "$CHANGED" ] && [ -n "$PICTURE" ]; then
    cat >>"$PROMPT" <<'EOF'

The draft was reviewed before and then edited — and the picture too, when the owner has approved a new version of it
since. Review only the changes named in CHANGED SCREENS, SECTIONS AND DIAGRAMS, every changed screen in the browser;
view the other screens and read the rest as context, and report a problem there only when a change makes it wrong.
EOF
elif [ -n "$CHANGED" ] && [ -n "$PAGES" ]; then
    cat >>"$PROMPT" <<'EOF'

The mock-up was reviewed before and then edited. Review only the changed screens, sections and diagrams named in
CHANGED SCREENS, SECTIONS AND DIAGRAMS, every changed screen in the browser; view the other screens and read the rest
as context, and report a problem there only when a change makes it wrong.
EOF
elif [ -n "$CHANGED" ]; then
    cat >>"$PROMPT" <<'EOF'

The folder was reviewed before and then edited. Review only the changed files, sections and screens named in CHANGED
FILES, SECTIONS AND SCREENS (a list or a diff of the folder), every changed screen in the browser; view the other
screens and read the rest as context, and report a problem there only when a change makes it wrong.
EOF
fi
if [ -n "$PREVIOUS" ] && [ -n "$ANSWERS" ]; then
    cat >>"$PROMPT" <<'EOF'

THE PREVIOUS REPORT holds the findings of the previous round and THE AUTHOR'S ANSWERS the author's answer to each.
Check every previous finding: report it again, with its severity, when it is not fixed and the answer does not justify
leaving it as it is.
EOF
elif [ -n "$PREVIOUS" ]; then
    cat >>"$PROMPT" <<'EOF'

THE PREVIOUS REPORT holds the findings of the previous round. Check every one of them: report it again, with its
severity, when it is not fixed.
EOF
fi
if [ -z "$BROWSE" ]; then
    cat >>"$PROMPT" <<'EOF'

Report every finding with its severity (high, medium or low), where it is (the section or the image), the problem and a
suggested fix. Write in the language of the document. The last line of your answer is exactly
VERDICT: approve
when nothing must be fixed before the owner sees the document, and otherwise exactly
VERDICT: changes
as plain text, without any other mark.
EOF
elif [ -n "$PICTURE" ]; then
    cat >>"$PROMPT" <<'EOF'

Report every finding with its severity (high, medium or low), where it is (the section of the draft, the screen and its
state), the problem and a suggested fix. Write in the language of the owner's request. The last line of your answer is
exactly
VERDICT: approve
when nothing must be fixed before the task is enqueued, and otherwise exactly
VERDICT: changes
as plain text, without any other mark.
EOF
elif [ -n "$PAGES" ]; then
    cat >>"$PROMPT" <<'EOF'

Report every finding with its severity (high, medium or low), where it is (the screen and its state, the section or the
image), the problem and a suggested fix. Write in the language of the owner's request. The last line of your answer is
exactly
VERDICT: approve
when nothing must be fixed before the owner sees the mock-up, and otherwise exactly
VERDICT: changes
as plain text, without any other mark.
EOF
else
    cat >>"$PROMPT" <<'EOF'

Report every finding with its severity (high, medium or low), where it is (the file and its section, the screen and its
state, or the image), the problem and a suggested fix. Write in the language of the owner's request. The last line of
your answer is exactly
VERDICT: approve
when nothing must be fixed before the owner sees the documents and the mock-up, and otherwise exactly
VERDICT: changes
as plain text, without any other mark.
EOF
fi
section "THE OWNER'S REQUEST AND DECISIONS (verbatim)" "$REQUEST" || die "cannot read the request file $REQUEST."
[ -z "$BROWSE" ] || section "THE SCREENS" "$SCREENS" || die "cannot read the list of the screens."
for doc in "${DOCS[@]}"; do
    section "THE FOLDER'S FILE ${doc//$'\n'/ }" "$COPY/$doc" || die "cannot read the copy of $DIR/$doc."
done
[ -z "$DOCUMENT" ] || section "THE DOCUMENT ($(basename -- "$DOCUMENT"))" "$DOCUMENT" || die "cannot read the document $DOCUMENT."
if [ -n "$CHANGED" ] && [ -z "$BROWSE" ]; then
    section "CHANGED SECTIONS AND DIAGRAMS" "$CHANGED" || die "cannot read the --changed file $CHANGED."
elif [ -n "$CHANGED" ] && [ -n "$PAGES" ]; then
    section "CHANGED SCREENS, SECTIONS AND DIAGRAMS" "$CHANGED" || die "cannot read the --changed file $CHANGED."
elif [ -n "$CHANGED" ]; then
    section "CHANGED FILES, SECTIONS AND SCREENS" "$CHANGED" || die "cannot read the --changed file $CHANGED."
fi
[ -z "$PREVIOUS" ] || section "THE PREVIOUS REPORT" "$PREVIOUS" || die "cannot read the previous report $PREVIOUS."
[ -z "$ANSWERS" ] || section "THE AUTHOR'S ANSWERS" "$ANSWERS" || die "cannot read the answers file $ANSWERS."

# `--` before the prompt `-`: codex's -i takes any number of values and would take `-` for one more image. With --pages
# and --dir: the events on stdout (--json) and the sandbox of the browser — read-only but for the screenshots, with the
# network the Orca CLI needs —, and the state of the main checkout, compared once codex is done.
args=(exec -s read-only --ephemeral -C "$AQ_MAIN" -o "$TMP/report.md")
if [ -n "$BROWSE" ]; then
    args=(exec --json --ephemeral -C "$AQ_MAIN" -o "$TMP/report.md")
    sandbox_settings args "$SHOTS"
    checkout_state "$AQ_MAIN" "$TMP/checkout.before"
fi
for copy in "${COPIES[@]}"; do
    args+=(-i "$copy")
done
args+=(-- -)
# In the background with wait, so that a signal reaches the trap above while codex runs. With --pages and --dir its
# stdout is the stream of events (--json).
SECONDS=0
if [ -z "$BROWSE" ]; then
    timeout --kill-after=10 "$LIMIT" codex "${args[@]}" <"$PROMPT" >"$TMP/codex.log" 2>&1 &
else
    timeout --kill-after=10 "$LIMIT" codex "${args[@]}" <"$PROMPT" >"$TMP/events.jsonl" 2>"$TMP/codex.log" &
fi
status=0
wait "$!" || status=$?

if [ "$status" -ne 0 ]; then
    if [ "$status" = 124 ] || { [ "$status" = 137 ] && [ "$LIMIT" -gt 0 ] && [ "$SECONDS" -ge "$LIMIT" ]; }; then
        reason="Codex did not finish within $LIMIT s (--timeout) and was stopped."
    elif [ "$status" -ge 125 ] && [ "$status" -le 127 ]; then
        reason="codex could not be started (exit $status)."
    else
        reason="codex failed (exit $status)."
    fi
    printf '[agent-queue] ERROR: %s\n' "$reason" >&2
    log="$TMP/codex.log"
    [ -s "$log" ] || [ -z "$BROWSE" ] || log="$TMP/events.jsonl"
    if [ -s "$log" ]; then
        printf '[agent-queue] the last lines of its output:\n' >&2
        tail -n 20 "$log" | sed 's/^/[agent-queue]   | /' >&2
    fi
    exit 1
fi
# --pages and --dir: no approve without viewing. The events must hold an Orca command that viewed the copy — a goto in a
# tab of the run or a tab create of its profile, run on its own, with exit code 0 and an answer that says ok
# (orca_calls); a report without one does not count, whatever its verdict. Nor does one after which the main checkout
# is not as it was: Codex left `-s read-only` for the browser.
if [ -n "$BROWSE" ]; then
    calls="$(orca_calls "$TMP/events.jsonl" "$ORIGIN/" "file://$COPY/")" || die "cannot read the events of the Codex run."
    viewed="$(grep -c '^viewed$' <<<"$calls" || true)"
    others="$(grep -c '^other$' <<<"$calls" || true)"
    if [ "$viewed" = 0 ]; then
        if [ "$others" = 0 ]; then
            reason="Codex ran no command of the Orca CLI $ORCA: it did not use Orca's browser, so the mock-up was not viewed and the review does not count."
        else
            reason="no command of the Orca CLI opened the copy ($others Orca commands, none a goto --url $ORIGIN/… in a tab of this run or a tab create --url $ORIGIN/… --profile $PROFILE, run on its own — no pipe, &&, ; or echo — with exit code 0 and an answer that says ok): the mock-up was not viewed and the review does not count."
        fi
        printf '[agent-queue] ERROR: %s\n' "$reason" >&2
        if [ -s "$TMP/report.md" ]; then
            printf '[agent-queue] the last lines of its report:\n' >&2
            tail -n 20 "$TMP/report.md" | sed 's/^/[agent-queue]   | /' >&2
        fi
        exit 1
    fi
    checkout_state "$AQ_MAIN" "$TMP/checkout.after"
    if ! cmp -s -- "$TMP/checkout.before" "$TMP/checkout.after"; then
        printf '[agent-queue] ERROR: the main checkout %s changed while Codex ran (HEAD or git status — also when something else changed it, such as an update of the main checkout): the review is not used; run it again.\n' "$AQ_MAIN" >&2
        diff -- "$TMP/checkout.before" "$TMP/checkout.after" | sed -n 's/^\([<>]\) /\1 /p' | head -n 10 | sed 's/^/[agent-queue]   | /' >&2 || true
        exit 1
    fi
fi
[ -s "$TMP/report.md" ] || die "Codex finished without a report (no last message)."
verdict="$(awk '{ sub(/\r$/, "") } NF { line = $0 } END { gsub(/^[ \t]+|[ \t]+$/, "", line); print line }' "$TMP/report.md")" \
    || die "cannot read the report of Codex."
case "$verdict" in
    "VERDICT: approve") code=0 ;;
    "VERDICT: changes") code=4 ;;
    *) die "the report of Codex does not end with the line «VERDICT: approve» or «VERDICT: changes»; its last line: «${verdict:0:200}»." ;;
esac
if [ -n "$OUTPUT" ]; then
    cp -- "$TMP/report.md" "$OUTPUT" || die "cannot write the report to $OUTPUT."
fi
cat -- "$TMP/report.md" || die "cannot print the report."
exit "$code"
