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
# paths) and nothing is left in the repository, the main checkout or the temporary directory.
#
#   bash tests/review-doc-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
# Canonical: the command makes its temporary directory in the canonical TMPDIR.
T="$(cd "$T" && pwd -P)"
export HOME="$T/home" FAKE="$T/fake"
mkdir -p "$HOME" "$T/bin" "$FAKE" "$T/in" "$T/tmp" "$T/elsewhere"

# --- the fake codex --------------------------------------------------------------------------------------------------
cat >"$T/bin/codex" <<'EOF'
#!/usr/bin/env bash
# Fake codex: keeps its arguments (one per line), its parent's command line (timeout), its stdin, the attached images
# (in order) and the `git status` of each checkout listed in $FAKE/trees while it runs in $FAKE, counts its calls in
# $FAKE/calls and answers as $FAKE/mode says.
set -euo pipefail
echo call >>"$FAKE/calls"
status=""
while IFS= read -r tree; do
    status+="$(git -C "$tree" status --porcelain --untracked-files=all --ignored)"
done <"$FAKE/trees"
printf '%s' "$status" >"$FAKE/status"
printf '%s\n' "$@" >"$FAKE/args"
tr '\0' ' ' <"/proc/$PPID/cmdline" >"$FAKE/parent"
cat >"$FAKE/stdin"
rm -rf "$FAKE/images"
mkdir "$FAKE/images"
out="" prev="" n=0
for arg in "$@"; do
    case "$prev" in
        -o) out="$arg" ;;
        -i)
            n=$((n + 1))
            cp "$arg" "$FAKE/images/$n"
            ;;
    esac
    prev="$arg"
done
echo "codex: reading the repository" >&2
case "$(cat "$FAKE/mode")" in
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
export PATH="$T/bin:$PATH" TMPDIR="$T/tmp"
mode() { printf '%s\n' "$1" >"$FAKE/mode"; }
calls() { if [ -f "$FAKE/calls" ]; then wc -l <"$FAKE/calls"; else echo 0; fi; }
PROMPT_TEXT=""
prompt() { PROMPT_TEXT="$(cat "$FAKE/stdin")"; }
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

echo "# nothing left in the repository"
for tree in "$P" "$T/wt"; do
    left="$(git -C "$tree" status --porcelain --untracked-files=all --ignored)"
    check "${tree#"$T"/}: clean${left:+: $(head -n 1 <<<"$left")}" [ -z "$left" ]
done
check "the temporary directory is empty" tmp_clean

finish
