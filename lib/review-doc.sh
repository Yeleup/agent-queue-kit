#!/usr/bin/env bash
# agent-queue review-doc: a Codex review of a document — a plan, specification, mock-up or diagram — before an entry
# session shows it to the owner for a decision (the entry rule, templates/agent-queue.md). Run through bin/agent-queue,
# which checks the tools (git, codex, timeout) and passes the main checkout of the project of the current directory in
# AQ_MAIN (from a worktree as well); no config is read.
#
#   agent-queue review-doc --request <file> [--changed <file>] [--previous <file> [--answers <file>]]
#                          [--output <file>] [--timeout <seconds>] <document> [image...]
#
#   <document>            the document as text: markdown, plain text or HTML (a Claude Docs document exported to
#                         markdown); options and files may come in any order, `--` ends the options
#   image...              the document's diagrams as they rendered: png, jpg, jpeg, gif or webp, attached in this order
#   --request <file>      required: the owner's request and decisions, quoted verbatim; the author's own assessment of
#                         the document is never passed to Codex
#   --changed <file>      a review of a document already reviewed and then edited: the changed sections and diagrams
#                         (a list or a diff); Codex checks only them and reads the rest of the document as context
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
# Exit 0: VERDICT: approve, 4: VERDICT: changes — the report on stdout (and in --output). 1: an error, the reason on
# stderr and nothing on stdout — a usage error, an input file missing, unreadable, empty or not a text file (an image:
# not one of the formats above), --output or TMPDIR inside a checkout of the clone (nothing written, codex not run),
# codex failing, stopped at the time limit or interrupted, no report, or a report whose last non-blank line is not
# exactly one of the two verdict lines (blanks around it aside). -h or --help never reaches this script: bin/agent-queue
# prints the help (lib/help.sh) and runs nothing.
#
# Changes nothing but the --output file: the prompt, the image copies, the report and codex's log live in a temporary
# directory made in TMPDIR (/tmp when unset), which must lie outside every checkout of the clone, symlinks and `..`
# resolved; it is removed at the end, also when the command fails or is stopped; a signal stops codex first.
set -euo pipefail
shopt -s inherit_errexit

die() {
    printf '[agent-queue] ERROR: %s\n' "$*" >&2
    exit 1
}
[ -n "${AQ_MAIN:-}" ] || die "Run through agent-queue review-doc: it finds the main checkout."

USAGE="usage: agent-queue review-doc --request <file> [--changed <file>] [--previous <file> [--answers <file>]] [--output <file>] [--timeout <seconds>] <document> [image...]"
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
            --request | --changed | --previous | --answers | --output | --timeout)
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
[ -n "$DOCUMENT" ] || die "no document. $USAGE"
REQUEST="${OPT[--request]:-}"
CHANGED="${OPT[--changed]:-}"
PREVIOUS="${OPT[--previous]:-}"
ANSWERS="${OPT[--answers]:-}"
OUTPUT="${OPT[--output]:-}"
LIMIT="${OPT[--timeout]:-540}"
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

check_text "the document" "$DOCUMENT"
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
# The temporary directory is made in the canonical TMPDIR, so codex gets absolute paths.
base="${TMPDIR:-/tmp}"
real_base="$(realpath -e -- "$base" 2>/dev/null)" || die "the temporary directory $base (TMPDIR) does not exist."
if tree="$(checkout_of "$real_base")"; then
    die "the temporary directory $base (TMPDIR) is inside the checkout $tree: set TMPDIR to a directory outside the repository."
fi
[[ "$real_base" != *,* ]] || die "the temporary directory $real_base has a comma, which codex reads as a list of images: set TMPDIR to another directory."

TMP="$(mktemp -d -p "$real_base")" || die "cannot create a temporary directory in $real_base."
trap 'rm -rf -- "$TMP"' EXIT
# A signal stops codex first — timeout, the only background job, passes it on to codex's process group — and the
# temporary directory goes after it.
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
if [ "${#IMAGES[@]}" -gt 0 ]; then
    printf '\nThe attached images are the diagrams of the document as they rendered, in this order:\n' >>"$PROMPT"
    for i in "${!IMAGES[@]}"; do
        printf '%s. %s\n' "$((i + 1))" "$(basename -- "${IMAGES[$i]}")" >>"$PROMPT"
    done
else
    printf '\nNo images of diagrams are attached.\n' >>"$PROMPT"
fi
if [ -n "$CHANGED" ]; then
    cat >>"$PROMPT" <<'EOF'

The document was reviewed before and then edited. Review only the changed sections and diagrams named in CHANGED
SECTIONS AND DIAGRAMS; read the rest of the document as context and report a problem there only when a change makes it
wrong.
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
cat >>"$PROMPT" <<'EOF'

Report every finding with its severity (high, medium or low), where it is (the section or the image), the problem and a
suggested fix. Write in the language of the document. The last line of your answer is exactly
VERDICT: approve
when nothing must be fixed before the owner sees the document, and otherwise exactly
VERDICT: changes
as plain text, without any other mark.
EOF
section "THE OWNER'S REQUEST AND DECISIONS (verbatim)" "$REQUEST" || die "cannot read the request file $REQUEST."
section "THE DOCUMENT ($(basename -- "$DOCUMENT"))" "$DOCUMENT" || die "cannot read the document $DOCUMENT."
[ -z "$CHANGED" ] || section "CHANGED SECTIONS AND DIAGRAMS" "$CHANGED" || die "cannot read the --changed file $CHANGED."
[ -z "$PREVIOUS" ] || section "THE PREVIOUS REPORT" "$PREVIOUS" || die "cannot read the previous report $PREVIOUS."
[ -z "$ANSWERS" ] || section "THE AUTHOR'S ANSWERS" "$ANSWERS" || die "cannot read the answers file $ANSWERS."

# `--` before the prompt `-`: codex's -i takes any number of values and would take `-` for one more image.
args=(exec -s read-only --ephemeral -C "$AQ_MAIN" -o "$TMP/report.md")
for copy in "${COPIES[@]}"; do
    args+=(-i "$copy")
done
args+=(-- -)
# In the background with wait, so that a signal reaches the trap above while codex runs.
SECONDS=0
timeout --kill-after=10 "$LIMIT" codex "${args[@]}" <"$PROMPT" >"$TMP/codex.log" 2>&1 &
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
    if [ -s "$TMP/codex.log" ]; then
        printf '[agent-queue] the last lines of its output:\n' >&2
        tail -n 20 "$TMP/codex.log" | sed 's/^/[agent-queue]   | /' >&2
    fi
    exit 1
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
