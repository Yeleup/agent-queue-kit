#!/usr/bin/env bash
# agent-queue review-doc: a Codex review of a document — a plan, specification, mock-up or diagram — before an entry
# session shows it to the owner for a decision (the entry rule, templates/agent-queue.md). Run through bin/agent-queue,
# which checks the tools (git, codex, timeout; with --pages or --dir also npx, python3 and jq) and passes the main
# checkout of the project of the current directory in AQ_MAIN (from a worktree as well); no config is read.
#
#   agent-queue review-doc --request <file> [--changed <file>] [--previous <file> [--answers <file>]]
#                          [--output <file>] [--timeout <seconds>] <document> [image...]
#   agent-queue review-doc --request <file> --pages <dir> [the options above] [<document> [image...]]
#   agent-queue review-doc --request <file> --dir <folder> [the options above] [<document> [image...]]
#
#   <document>            the document as text: markdown, plain text or HTML (a Claude Docs document exported to
#                         markdown); options and files may come in any order, `--` ends the options; optional with
#                         --pages and --dir, which then review the document that goes with the mock-up or the folder
#                         too (with --dir, for example, the plan file made from the folder's plan)
#   image...              the document's diagrams as they rendered: png, jpg, jpeg, gif or webp, attached in this order
#   --request <file>      required: the owner's request and decisions, quoted verbatim; the author's own assessment of
#                         the document is never passed to Codex
#   --pages <dir>         a mock-up that Codex reviews in a browser: the files of an artifact as `Artifact read` with
#                         paths and out_dir saves them, the whole artifact directory — a Design canvas
#                         (project/canvas.json, its .dc.html screens, artifact-type/dc-runtime.js) or a page artifact
#                         (index.html). It must lie outside every checkout of the clone, like --output, and hold only
#                         readable files and directories (no symbolic link)
#   --dir <folder>        the documents of an MVP and its mock-up as files of the project, such as docs/mvp/ of the
#                         worktree of the start skill (skill/agent-queue-start): every .md file of the folder — the whole
#                         tree, maket/ too, in the order of their paths — is the document, and every .html file under
#                         maket/ is a screen, which Codex views and clicks through in the review browser of --pages, at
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
# last line exactly «VERDICT: approve» or «VERDICT: changes».
#
# With --pages the directory is copied into the temporary directory (the author's directory is never changed) and the
# copy is checked again: only files and directories. In a canvas project/ and every directory of it with a .dc.html
# screen get the type's runtime artifact-type/dc-runtime.js as support.js, the name the screens load; a support.js of
# the export is replaced, since the canvas serves the runtime there, and the prompt says so.
# `python3 -I lib/review-doc-server.py` serves the files of the copy on 127.0.0.1 only, on a free port, never following
# a symbolic link and listing no directory, and is the browser's proxy: it lets through only the requests for the copy
# and a CONNECT (https, a WebSocket) to a host of ORIGINS below on port 443 — a request to another host or port of
# 127.0.0.1, a redirect to one and a WebSocket to one get 403 —, and drops a connection or tunnel through which nothing
# has moved for 300 s; Codex starts once it answers. Codex gets a browser of this run only, declared whole with
# -c (nothing is written into the user's Codex config; nothing else is overridden): the MCP server agent_queue_browser,
# `npx -y @playwright/mcp@0.0.83 --headless --isolated --allowed-origins <the local copy and the hosts of ORIGINS>
# --proxy-server <the local server> --proxy-bypass '<-loopback>' --config <temporary>/browser/config.json --output-dir
# <temporary>`, the config giving Chrome BROWSER_SWITCHES (WebRTC without UDP of its own, no QUIC, no host name resolved
# by the browser), started in the temporary directory with TMPDIR there — Chrome keeps a socket in it, so TMPDIR may
# have 46 characters at most —, its tools approved for this run only (default_tools_approval_mode approve) and only
# those of BROWSER_TOOLS: all of the pinned version but browser_run_code_unsafe, browser_evaluate, browser_file_upload
# and browser_drop (which drops local files as an upload does). Its processes carry AGENT_QUEUE_REVIEW_BROWSER=<a random
# hex token of the run> in their environment. codex runs with --json; the prompt lists the screens with their URLs — a
# canvas: from project/canvas.json in its order (file, title, size, page, expand) and its notes; a page artifact:
# index.html at 1440 and 390 — and asks Codex to view and click through each in that browser, a screen it could not
# view being a high finding. A run whose events (item.completed of type mcp_tool_call) hold no completed
# browser_navigate of agent_queue_browser to the local copy is exit 1, whatever its verdict: the browser did not start
# or Codex did not use it.
#
# --dir works as --pages on a copy of the folder, served whole by the same local server, with the same browser and the
# same check of the events. The prompt lists the screens — maket/index.html first, then the other .html files under
# maket/ in the order of their paths — with their URLs, each to be viewed at 1440 and 390, and holds every .md file of
# the folder, those under maket/ too (the copy's, checked again), as THE FOLDER'S FILE <path>; the copy is named for the
# other files.
#
# Exit 0: VERDICT: approve, 4: VERDICT: changes — the report on stdout (and in --output). 1: an error, the reason on
# stderr and nothing on stdout — a usage error, an input file missing, unreadable, empty or not a text file (an image:
# not one of the formats above), --output or TMPDIR inside a checkout of the clone (nothing written, codex not run),
# codex failing, stopped at the time limit or interrupted, no report, or a report whose last non-blank line is not
# exactly one of the two verdict lines (blanks around it aside). With --pages also, before codex runs: the directory
# missing, not a directory, unreadable, empty, inside a checkout of the clone, with an entry that is neither a readable
# file nor a directory, neither a canvas nor a page artifact, a canvas without artifact-type/dc-runtime.js, with a
# project/canvas.json that is not a JSON object with boards or without a screen; TMPDIR too long; the directory changed
# while it was copied (the copy has an entry that is neither a file nor a directory); the local server
# (lib/review-doc-server.py) missing or not answering; and after it: no completed browser_navigate to the local copy.
# With --dir likewise: the folder missing, not a directory, unreadable, given with --pages, with an entry that is
# neither a readable file nor a directory, without maket/, without a .html file under it or without a .md file, a .md
# file (maket/ too) empty or not text, TMPDIR too long, changed while it was copied, the server not answering, no
# completed browser_navigate to the local copy.
# -h or --help never reaches this script: bin/agent-queue prints the help (lib/help.sh) and runs nothing.
#
# Changes nothing but the --output file: the prompt, the image copies, the copy of --pages or --dir, the report and
# codex's log live in a temporary directory made in TMPDIR (/tmp when unset), which must lie outside every checkout of
# the clone, symlinks and `..` resolved. At the end — also when the command fails or is stopped; a signal stops codex
# first — the local server and every process of the browser (found by its environment) are stopped and the directory is
# removed. The folder of --dir and the directory of --pages are never changed.
set -euo pipefail
shopt -s inherit_errexit

die() {
    printf '[agent-queue] ERROR: %s\n' "$*" >&2
    exit 1
}
[ -n "${AQ_MAIN:-}" ] || die "Run through agent-queue review-doc: it finds the main checkout."

# The review browser of --pages: its MCP server name, the pinned package, the hosts a page may load besides the local
# copy (the fonts and CDNs of the artifact contract, https only), the switches that keep the browser on the local
# server as its proxy (WebRTC sends no UDP of its own and goes through the proxy, no QUIC, no host name resolved by the
# browser itself: the proxy resolves the allowed hosts), and the tools Codex gets.
BROWSER=agent_queue_browser
PLAYWRIGHT_MCP=@playwright/mcp@0.0.83
ORIGINS=(https://fonts.googleapis.com https://fonts.gstatic.com https://cdnjs.cloudflare.com https://cdn.jsdelivr.net
    https://unpkg.com https://cdn.tailwindcss.com https://code.jquery.com)
BROWSER_SWITCHES=(--webrtc-ip-handling-policy=disable_non_proxied_udp --disable-quic
    "--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1")
BROWSER_TOOLS=(browser_navigate browser_navigate_back browser_tabs browser_snapshot browser_take_screenshot
    browser_resize browser_click browser_hover browser_type browser_press_key browser_fill_form browser_select_option
    browser_drag browser_find browser_wait_for browser_handle_dialog browser_emulate_media browser_console_messages
    browser_network_requests browser_network_request browser_close)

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
# BROWSE: the review browser is needed — a mock-up of --pages or of --dir.
BROWSE=""
[ -z "$PAGES$DIR" ] || BROWSE=yes
[ -n "$REQUEST" ] || die "--request <file> with the owner's request and decisions, quoted verbatim, is required. $USAGE"
[ -z "$ANSWERS" ] || [ -n "$PREVIOUS" ] || die "--answers needs --previous: they answer the findings of the previous report."
[[ "$LIMIT" =~ ^[0-9]{1,6}$ ]] || die "--timeout: a number of seconds expected, got «$LIMIT»."
LIMIT=$((10#$LIMIT))

# check_text <what> <file>: a readable, non-empty text file (no NUL byte), or the reason and exit 1.
check_text() {
    local what="$1" file="$2" size text
    [ -e "$file" ] || die "$what $file does not exist."
    [ -f "$file" ] || die "$what $file is not a file."
    [ -r "$file" ] || die "$what $file cannot be read."
    [ -s "$file" ] || die "$what $file is empty."
    size="$(wc -c <"$file")" || die "cannot read $what $file."
    text="$(tr -d '\000' <"$file" | wc -c)" || die "cannot read $what $file."
    [ "$size" = "$text" ] || die "$what $file is not a text file (it has NUL bytes)."
}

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

# The command creates nothing in any checkout of the clone (the main one and its worktrees), neither the --output report
# nor its temporary files, which stay there for the whole Codex run; both are checked before a file is written. The
# checkouts and the paths are compared canonical, so a symlink or `..` into a checkout counts as inside.
trees="$(git -C "$AQ_MAIN" worktree list --porcelain)" || die "cannot list the checkouts of $AQ_MAIN."
TREES=()
while IFS= read -r line; do
    [[ "$line" == "worktree "* ]] || continue
    tree="$(realpath -m -- "${line#worktree }")" || die "cannot resolve the checkout ${line#worktree }."
    TREES+=("${tree%/}")
done < <(printf '%s\n' "$trees")
# checkout_of <canonical path>: the checkout the path lies in (stdout), status 1 when it lies in none.
checkout_of() {
    local tree
    for tree in "${TREES[@]}"; do
        case "$1/" in
            "$tree/"*)
                printf '%s\n' "${tree:-/}"
                return 0
                ;;
        esac
    done
    return 1
}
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
SERVER_PY=""
if [ -n "$BROWSE" ]; then
    SERVER_PY="$(readlink -f -- "${BASH_SOURCE[0]}")" || die "cannot resolve ${BASH_SOURCE[0]}."
    SERVER_PY="${SERVER_PY%/*}/review-doc-server.py"
    [ -f "$SERVER_PY" ] && [ -r "$SERVER_PY" ] \
        || die "$SERVER_PY, the local server of --pages and --dir, is missing or unreadable: the kit copy is incomplete."
fi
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
# The review browser's TMPDIR is <temporary directory>/b, where Chrome keeps the socket
# com.google.Chrome.XXXXXX/SingletonSocket (org.chromium.Chromium.XXXXXX for Chromium): with tmp.XXXXXXXXXX that is 61
# characters more than TMPDIR, and a socket path has 107 at most.
if [ -n "$BROWSE" ] && [ "${#real_base}" -gt 46 ]; then
    die "the temporary directory $real_base (TMPDIR) is too long for the review browser of --pages and --dir, which keeps a socket in it (46 characters at most): set TMPDIR to a shorter directory, such as /tmp."
fi

TMP="$(mktemp -d -p "$real_base")" || die "cannot create a temporary directory in $real_base."
# The local server of --pages, and the environment entry every process of the review browser carries.
SERVER=""
MARK=""
# marked: the ids of the processes whose environment has MARK, an entry equal to it as a whole. MARK is the name and a
# hex token of this run, never a path: grep takes each line of a pattern for a pattern of its own, and a TMPDIR with a
# newline would make a line of it match another process's variable.
# shellcheck disable=SC2329 # run by cleanup, the EXIT trap below
marked() {
    grep -lzxF -- "$MARK" /proc/[0-9]*/environ 2>/dev/null | sed -n 's|^/proc/\([0-9]*\)/environ$|\1|p' || true
}
# stop_browser: TERM, then KILL, every process of the review browser — npx, the MCP server, the browser, which runs in a
# process group of its own (its whole group goes, never this command's), whatever started it — and waits for them.
# shellcheck disable=SC2329 # run by cleanup, the EXIT trap below
stop_browser() {
    local signal pids pid group own
    own="$(ps -o pgid= -p "$$" 2>/dev/null | tr -d ' ')" || own=""
    for signal in TERM KILL; do
        pids="$(marked)"
        [ -n "$pids" ] || return 0
        for pid in $pids; do
            group="$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d ' ')" || group=""
            if [ "$group" = "$pid" ] && [ "$group" != "$own" ]; then
                kill "-$signal" -- "-$group" 2>/dev/null || true
            fi
            kill "-$signal" "$pid" 2>/dev/null || true
        done
        for _ in $(seq 50); do
            [ -n "$(marked)" ] || return 0
            sleep 0.1
        done
    done
}
# shellcheck disable=SC2329 # run by the trap below
cleanup() {
    if [ -n "$SERVER" ]; then
        kill "$SERVER" 2>/dev/null || true
        wait "$SERVER" 2>/dev/null || true
    fi
    [ -z "$MARK" ] || stop_browser || true
    rm -rf -- "$TMP"
}
trap cleanup EXIT
# A signal stops codex first — timeout, the only background job besides the local server, passes it on to codex's
# process group — and the server, the browser and the temporary directory go after it.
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

PROMPT="$TMP/prompt.md"
COPIES=()
for i in "${!IMAGES[@]}"; do
    COPIES+=("$TMP/$((i + 1)).${EXTENSIONS[$i]}")
    cp -- "${IMAGES[$i]}" "${COPIES[$i]}" || die "cannot copy the image ${IMAGES[$i]}."
done

# The copy of --pages or --dir, the runtime of a canvas as support.js, and the local server; SCREENS lists the screens
# for the prompt, DOCS the .md files of --dir (their paths in the copy). ORIGIN is the local copy's origin.
COPY="$TMP/pages"
[ -z "$DIR" ] || COPY="$TMP/folder"
SCREENS="$TMP/screens.md"
ORIGIN=""
REPLACED=()
DOCS=()
# answers <port>: the local server answers an HTTP request on 127.0.0.1:<port>.
answers() {
    local reply
    reply="$({ exec 3<>"/dev/tcp/127.0.0.1/$1" && printf 'HEAD / HTTP/1.0\r\n\r\n' >&3 && timeout 5 head -n 1 <&3; } 2>/dev/null)" \
        || return 1
    [[ "$reply" == HTTP/* ]]
}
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
    # the server, the browser and Codex.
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
    # The server is the browser's proxy too: it lets through only its own origin and a CONNECT to the hosts of ORIGINS.
    tunnels=("${ORIGINS[@]#https://}")
    python3 -I -u "$SERVER_PY" "$COPY" "${tunnels[@]/%/:443}" </dev/null >"$TMP/server.out" 2>"$TMP/server.log" &
    SERVER=$!
    port=""
    for _ in $(seq 100); do
        kill -0 "$SERVER" 2>/dev/null || break
        port="$(sed -n 's/^Serving HTTP on 127\.0\.0\.1 port \([0-9][0-9]*\)$/\1/p' "$TMP/server.out")"
        if [ -n "$port" ] && answers "$port"; then
            ORIGIN="http://127.0.0.1:$port"
            break
        fi
        sleep 0.1
    done
    if [ -z "$ORIGIN" ]; then
        printf '[agent-queue] ERROR: the local server of the copy of --%s (python3 %s) did not answer on 127.0.0.1.\n' \
            "$([ -n "$PAGES" ] && echo pages || echo dir)" "$SERVER_PY" >&2
        if [ -s "$TMP/server.log" ]; then
            tail -n 5 "$TMP/server.log" | sed 's/^/[agent-queue]   | /' >&2
        fi
        exit 1
    fi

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
                      else "no such file in the copy: \(url($file)) answers 404" end ) ]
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
        cat <<'EOF'
Review a mock-up before it is shown to the owner of this project for a decision: the screens of an artifact, which you
view in a browser, and the document that goes with it when there is one. You are a separate reviewer with a clean
context; this review is your whole task. The working directory is the main checkout of the project, read-only: read its
code and documentation to check the mock-up against them, and change nothing. The rules of the repository's AGENTS.md
for entry sessions (the queue for changes, the review of documents) are not for you: do not enqueue anything and do not
start another review.
EOF
        hosts="$(printf '%s, ' "${ORIGINS[@]#https://}")"
        printf '\nReview the mock-up itself in the browser of the MCP server %s: a separate headless browser of this\n' "$BROWSER"
        printf 'run with an empty profile. It reaches only the local copy of the artifact at %s/ and, over https,\n' "$ORIGIN"
        printf 'the fonts and CDNs pages load:\n%s.\n' "${hosts%, }"
        cat <<'EOF'
Every request of the browser goes through the local server, which lets nothing else through: a request to another
host or port, a redirect to one and a WebSocket to one fail (net::ERR_BLOCKED_BY_CLIENT,
net::ERR_TUNNEL_CONNECTION_FAILED or 403 «Blocked by agent-queue review-doc»), and WebRTC sends no UDP. An artifact may
load only from these hosts. Use no other browser: not the owner's Chrome, not claude.ai, not computer use. For each
screen of THE SCREENS below:
- open it with browser_navigate at its URL and look at it (browser_take_screenshot, browser_snapshot);
- click through its states and transitions: buttons, tabs, menus, fields, links to other screens;
- view it at its size (browser_resize), and every page — a screen with expand: fill, a page artifact, any screen whose
  layout adapts — also at the phone width 390;
- compare it with the neighbouring screens and with its source in the copy below.
A screen you have to review and could not open or view is a finding of severity high, and then your verdict is
changes: never approve a screen you have not viewed.
EOF
        printf '\nThe copy of the artifact'"'"'s files is in %s: read them as the sources of the screens, and\n' "$COPY"
        printf 'change nothing there.\n'
        if [ "$KIND" = canvas ]; then
            cat <<'EOF'
In it project/canvas.json is the canvas: its boards, order, pages and notes. The screens are its .dc.html files;
support.js next to them is the Design type's runtime artifact-type/dc-runtime.js under the name the screens load.
artifact-type/reference/ is the reference of the Design type (format.md: the format of the screens). A link between
screens whose href starts with / is relative to the canvas root, project/: open it under /project/ of the local copy,
the 404 at the server root is not a finding.
EOF
            if [ "${#REPLACED[@]}" -gt 0 ]; then
                printf 'The export had its own %s, which the runtime replaced, as the canvas serves the runtime there.\n' \
                    "${REPLACED[*]}"
            fi
        fi
        cat <<'EOF'
URLs that start with /_blob/ are files uploaded to the artifact, which the copy does not have: an image or font missing
from /_blob/ is not a finding; name the screens that use them.

Look for:
- contradictions with the owner's request and decisions, quoted verbatim below: they bind the mock-up;
- discrepancies with the code and documentation of this repository;
- missing screens, states and steps;
- unclear or ambiguous wording;
- in the browser: overlapping or clipped elements, unreadable labels, a layout that breaks at the phone width, controls
  and transitions that do nothing or lead to the wrong screen, screens and files that do not load (a 404 is a file
  missing from the artifact), errors in the console;
- on the diagram images of the document: overlapping elements and unreadable labels.
EOF
    } >"$PROMPT"
else
    {
        cat <<'EOF'
Review the documents of an MVP and its mock-up before they are shown to the owner of this project for a decision: the
.md files of a folder (such as the specification, the plan and the owner's decisions) and the screens of its mock-up
maket/, which you view in a browser. You are a separate reviewer with a clean context; this review is your whole task.
The working directory is the main checkout of the project, read-only: read its code and documentation to check the
documents and the mock-up against them, and change nothing. The rules of the repository's AGENTS.md for entry sessions
(the queue for changes, the review of documents) are not for you: do not enqueue anything and do not start another
review.

The .md files of the folder, those under maket/ too, are below, in the order of their paths, each between the lines
BEGIN THE FOLDER'S FILE <path> and END THE FOLDER'S FILE <path>: together they are the document. THE DOCUMENT, when
there is one, goes with them (such as the plan file made from the folder's plan): it must agree with them.
EOF
        hosts="$(printf '%s, ' "${ORIGINS[@]#https://}")"
        printf '\nReview the mock-up itself in the browser of the MCP server %s: a separate headless browser of this\n' "$BROWSER"
        printf 'run with an empty profile. It reaches only the local copy of the folder at %s/ and, over https,\n' "$ORIGIN"
        printf 'the fonts and CDNs pages load:\n%s.\n' "${hosts%, }"
        cat <<'EOF'
Every request of the browser goes through the local server, which lets nothing else through: a request to another
host or port, a redirect to one and a WebSocket to one fail (net::ERR_BLOCKED_BY_CLIENT,
net::ERR_TUNNEL_CONNECTION_FAILED or 403 «Blocked by agent-queue review-doc»), and WebRTC sends no UDP. A page of the
mock-up may load only from these hosts. Use no other browser: not the owner's Chrome, not claude.ai, not computer use.
For each screen of THE SCREENS below:
- open it with browser_navigate at its URL and look at it (browser_take_screenshot, browser_snapshot);
- click through its states and transitions: buttons, tabs, menus, fields, links to other screens;
- view it at the width 1440 and at the phone width 390 (browser_resize);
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
  and transitions that do nothing or lead to the wrong screen, screens and files that do not load (a 404 is a file
  missing from the folder), errors in the console;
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

# toml_string <text>, toml_array <text...>: TOML values for codex -c (a JSON string is a TOML basic string).
toml_string() { jq -n --arg text "$1" '$text'; }
toml_array() { jq -cn '$ARGS.positional' --args -- "$@"; }

# `--` before the prompt `-`: codex's -i takes any number of values and would take `-` for one more image.
args=(exec -s read-only --ephemeral -C "$AQ_MAIN" -o "$TMP/report.md")
if [ -n "$BROWSE" ]; then
    mkdir -p "$TMP/b" "$TMP/browser/output" || die "cannot create a directory in $TMP."
    npx="$(command -v npx)" || die "npx is missing."
    allowed="$ORIGIN"
    for origin in "${ORIGINS[@]}"; do
        allowed+=";$origin"
    done
    jq -n '{browser: {launchOptions: {args: $ARGS.positional}}}' --args -- "${BROWSER_SWITCHES[@]}" \
        >"$TMP/browser/config.json" || die "cannot write the config of the review browser."
    token="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')" || token=""
    [[ "$token" =~ ^[0-9a-f]{32}$ ]] || die "cannot make the marker of the review browser (od of /dev/urandom)."
    MARK="AGENT_QUEUE_REVIEW_BROWSER=$token"
    server="mcp_servers.$BROWSER"
    # Every request of the browser goes to the local server as its proxy, loopback ones too (<-loopback>); the switches
    # of BROWSER_SWITCHES come with the config.
    args=(exec --json -s read-only --ephemeral -C "$AQ_MAIN" -o "$TMP/report.md"
        -c "$server.command=$(toml_string "$npx")"
        -c "$server.args=$(toml_array -y "$PLAYWRIGHT_MCP" --headless --isolated --allowed-origins "$allowed" \
            --proxy-server "$ORIGIN" --proxy-bypass "<-loopback>" --config "$TMP/browser/config.json" \
            --output-dir "$TMP/browser/output")"
        -c "$server.cwd=$(toml_string "$TMP/browser")"
        -c "$server.env={AGENT_QUEUE_REVIEW_BROWSER=$(toml_string "$token"),TMPDIR=$(toml_string "$TMP/b")}"
        -c "$server.startup_timeout_sec=120"
        -c "$server.default_tools_approval_mode=\"approve\""
        -c "$server.enabled_tools=$(toml_array "${BROWSER_TOOLS[@]}")")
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
# --pages and --dir: no approve without viewing. The events must hold a completed browser_navigate of the review browser
# to the local copy; a report without one does not count, whatever its verdict.
if [ -n "$BROWSE" ]; then
    calls="$(jq -Rr --arg server "$BROWSER" --arg origin "$ORIGIN" '
        def local: . == $origin or startswith($origin + "/");
        def viewed: .tool == "browser_navigate" and .status == "completed"
            and ([.arguments | objects | .url | strings | select(local)] | length > 0);
        fromjson? | select(type == "object" and .type == "item.completed") | .item | objects
        | select(.type == "mcp_tool_call" and .server == $server)
        | if viewed then "viewed" else "other" end' "$TMP/events.jsonl")" || die "cannot read the events of the Codex run."
    viewed="$(grep -c '^viewed$' <<<"$calls" || true)"
    others="$(grep -c '^other$' <<<"$calls" || true)"
    if [ "$viewed" = 0 ]; then
        if [ "$others" = 0 ]; then
            reason="Codex made no call of the review browser $BROWSER: the browser did not start (npx -y $PLAYWRIGHT_MCP) or Codex did not use it, so the mock-up was not viewed and the review does not count."
        else
            reason="no call of the review browser $BROWSER opened the local copy ($others calls, none a completed browser_navigate to $ORIGIN/): the mock-up was not viewed and the review does not count."
        fi
        printf '[agent-queue] ERROR: %s\n' "$reason" >&2
        if [ -s "$TMP/report.md" ]; then
            printf '[agent-queue] the last lines of its report:\n' >&2
            tail -n 20 "$TMP/report.md" | sed 's/^/[agent-queue]   | /' >&2
        fi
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
