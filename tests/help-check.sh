#!/usr/bin/env bash
# Check of `agent-queue <command> -h|--help`: every command prints its own help on stdout, exits 0 and does nothing
# else — no gh, orca, systemctl, notify-send or docker call, no lock, link, label, config or cache file — with -h or
# --help in any position, in a project and outside any git checkout; the help of enqueue says how a dependency is given;
# the help of each queue command names its synopsis from the header of lib/queue.sh word for word, so the two cannot
# drift apart silently; only an argument equal to -h or --help counts (a title such as --help-me and a body on stdin
# stay what they are); a kit copy without lib/help.sh answers with an error, never with the command itself.
#
#   bash tests/help-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake" AGENT_QUEUE_PROJECTS="$T/home/.config/agent-queue-kit/projects"
mkdir -p "$HOME" "$T/bin" "$FAKE" "$T/elsewhere"

# --- fakes: every call is logged to $FAKE/calls ----------------------------------------------------------------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh: no labels yet; issue create keeps its title and body in $FAKE/created-title and $FAKE/created-body.
set -euo pipefail
printf 'gh %s\n' "$*" >>"$FAKE/calls"
args=() repo="" title="" body=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        -R) repo="$2"; shift 2 ;;
        --title) title="$2"; shift 2 ;;
        --body-file) body="$2"; shift 2 ;;
        --jq | --json | --search | --label | --color | --description) shift 2 ;;
        *) args+=("$1"); shift ;;
    esac
done
case "${args[0]:-} ${args[1]:-}" in
    "api user") echo owner ;;
    "label list" | "label create") ;;
    "issue create")
        printf '%s\n' "$title" >"$FAKE/created-title"
        cp "$body" "$FAKE/created-body"
        echo "https://github.com/$repo/issues/7" ;;
    *) echo "fake gh: unexpected ${args[*]}" >&2; exit 99 ;;
esac
EOF
for tool in orca systemctl notify-send docker; do
    printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >>"$FAKE/calls"\n' "$tool" >"$T/bin/$tool"
done
chmod +x "$T/bin"/*
export PATH="$T/bin:$PATH"

# --- the world: a project, the kit's own queue in the projects file, an activated kit, a repository without a config --
config() {
    jq -n --arg p "$1" --arg r "$2" '{version: 1, project: $p, repo: $r, tests: {full: "make test"}, data_rule: "No real data.",
        automation: {name: "\($p): очередь агентов", trigger: "*/5 * * * *"}}'
}
S="$T/shop"
new_project "$S" "$(config shop acme/shop)"
KQ="$T/agent-queue-kit"
new_project "$KQ" "$(config agent-queue-kit acme/agent-queue-kit)"
mkdir -p "$(dirname "$AGENT_QUEUE_PROJECTS")" "$HOME/.local/share/agent-queue-kit"
printf '%s\n' "$KQ" >"$AGENT_QUEUE_PROJECTS"
# What install would link and copy if it ran: the kit under test as the activated version.
ln -s "$KIT_ROOT" "$HOME/.local/share/agent-queue-kit/current"
FRESH="$T/fresh"
new_project "$FRESH" ""
printf 'Тело задачи\n' >"$T/body.md"
printf '{}\n' >"$T/review.json"
SHA=0123456789abcdef0123456789abcdef01234567

# Every command of bin/agent-queue: the queue commands of its dispatch (read as tests/skill-check.sh reads them), the
# others by name.
mapfile -t QUEUE_COMMANDS < <(sed -n '/^    setup-labels | enqueue/,/)$/p' "$AQ" | tr -d '|\\)' | tr -s ' \n' '\n' | sed '/^$/d')
COMMANDS=("${QUEUE_COMMANDS[@]}" watchdog install init doctor rules config version)
check "the queue commands of bin/agent-queue are read (${#QUEUE_COMMANDS[@]})" [ "${#QUEUE_COMMANDS[@]}" -ge 16 ]

# The state of the whole world: paths, types, sizes and times of every file under $T (the clones' git dirs, the cache,
# HOME with its links and the projects file, the fake call log).
snapshot() { find "$T" -printf '%p %y %s %T@\n' | sort; }
BEFORE="$(snapshot)"

echo "# <command> --help in the project: exit 0, the help on stdout, nothing on stderr"
cd "$S"
declare -A HELP
for cmd in "${COMMANDS[@]}"; do
    run_aq "$cmd" --help
    HELP[$cmd]="$OUT"
    check "$cmd --help: exit 0, the help of $cmd on stdout, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
        eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [[ "$(head -n 1 <<<"$OUT")" == "agent-queue $cmd"* ]] && [ "$(wc -l <<<"$OUT")" -ge 3 ]'
done

# help_is <command> <args...>: the run prints exactly the help of <command> (as <command> --help in the project did).
help_is() {
    local cmd="$1"
    shift
    run_aq "$@"
    check "$* (in ${PWD/#"$T"/T}): exit 0, the help of $cmd, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
        eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ -n "$OUT" ] && [ "$OUT" = "${HELP[$cmd]}" ]'
}

echo "# -h, and -h or --help after other arguments"
for cmd in "${COMMANDS[@]}"; do
    help_is "$cmd" "$cmd" -h
done
help_is enqueue enqueue --kit --help
help_is enqueue enqueue --kit -h
help_is enqueue enqueue "Заголовок" --help
help_is enqueue enqueue "Заголовок" "$T/body.md" -h
help_is enqueue enqueue --kit "Заголовок" "$T/body.md" --help
help_is list list --kit --help
help_is claim claim someone --help
help_is claim claim someone 5 -h
help_is owner owner 5 --help
help_is salvage salvage 5 -h
help_is block block 5 --help
help_is block block 5 - -h
help_is release release 5 --help
help_is merge-lock merge-lock acquire --help
help_is merge-lock merge-lock acquire someone --help
help_is merge-lock merge-lock acquire someone 60 -h
help_is merge-lock merge-lock release someone --help
help_is review-check review-check "$T/review.json" "$SHA" --help
help_is test-result test-result "$SHA" -h
help_is merge merge someone 5 "$SHA" "$T/review.json" "$T/body.md" --help
help_is sync-main sync-main someone --help
help_is after-merge-done after-merge-done someone "$SHA" --failed 1 --help
help_is doctor doctor --all --help
help_is rules rules --check --help
help_is watchdog watchdog "$S" --help
help_is config config tests.full --help

echo "# a repository without a config (init's place) and outside any git checkout"
cd "$FRESH"
help_is init init --help
help_is init init -h
cd "$T/elsewhere"
for cmd in "${COMMANDS[@]}"; do
    help_is "$cmd" "$cmd" --help
done
help_is enqueue enqueue --kit "Заголовок" -h
help_is merge-lock merge-lock acquire someone --help
cd "$S"

check "no gh, orca, systemctl, notify-send or docker call$( [ ! -f "$FAKE/calls" ] || printf ': %s' "$(head -n 1 "$FAKE/calls")")" \
    [ ! -e "$FAKE/calls" ]
AFTER="$(snapshot)"
changed="$(diff <(printf '%s\n' "$BEFORE") <(printf '%s\n' "$AFTER") | grep '^[<>]' | head -n 3 || true)"
check "nothing created or changed anywhere: no lock, link, label, config or cache file${changed:+: ${changed//$'\n'/; }}" [ -z "$changed" ]

echo "# a kit copy without lib/help.sh: an error, never the command itself"
mkdir -p "$T/partial-kit"
cp -r "$KIT_ROOT/bin" "$KIT_ROOT/lib" "$T/partial-kit/"
rm "$T/partial-kit/lib/help.sh"
CODE=0
bash "$T/partial-kit/bin/agent-queue" claim someone --help >"$T/out" 2>"$T/err" || CODE=$?
check "claim someone --help without lib/help.sh: exit 1, says so, no gh call, no claim lock (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && grep -q "lib/help.sh is missing" "$T/err" && [ ! -s "$T/out" ] && [ ! -e "$FAKE/calls" ] && [ ! -e "$S/.git/agent-queue.lock" ]'

echo "# the help of enqueue says how a dependency is given"
for want in "agent-queue enqueue --kit <title> [body-file|-]" "Зависит от #" "Depends on #" "waits:#" "Связано с #" "stdin"; do
    check "the help of enqueue names «$want»" contains "${HELP[enqueue]}" "$want"
done

echo "# the help of each queue command names its synopsis from the header of lib/queue.sh"
mapfile -t SYNOPSES < <(sed -n '1,/^set -euo pipefail/p' "$KIT_ROOT/lib/queue.sh" | sed -nE '/^#   [a-z]/{s/^#   //; s/ {2,}.*$//; p}')
check "the synopses of the header are read (${#SYNOPSES[@]})" [ "${#SYNOPSES[@]}" -ge "${#QUEUE_COMMANDS[@]}" ]
for synopsis in "${SYNOPSES[@]}"; do
    cmd="${synopsis%% *}"
    check "the help of $cmd has the line «agent-queue $synopsis»" grep -qxF -- "agent-queue $synopsis" <<<"${HELP[$cmd]:-}"
done
for cmd in "${QUEUE_COMMANDS[@]}"; do
    found=no
    for synopsis in "${SYNOPSES[@]}"; do [ "${synopsis%% *}" != "$cmd" ] || found=yes; done
    check "the header of lib/queue.sh documents $cmd" [ "$found" = yes ]
done

echo "# the top-level help points at the help of a command"
run_aq --help
check "agent-queue --help: exit 0, names «agent-queue <команда> --help»" eval '[ "$CODE" = 0 ] && contains "$OUT" "agent-queue <команда> --help"'
run_aq no-such-command --help
check "an unknown command with --help: still an error (exit $CODE)" eval '[ "$CODE" = 1 ] && contains "$ERR" "unknown command"'

echo "# only an argument equal to -h or --help asks for help"
run_aq enqueue --help-me "$T/body.md"
check "enqueue --help-me <file>: --help-me is the title, the issue is created (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$FAKE/created-title")" = --help-me ] && grep -q "^gh issue create" "$FAKE/calls"'
rm -f "$FAKE/created-title" "$FAKE/created-body"
printf -- '--help\n-h\n' >"$T/stdin-body"
CODE=0
bash "$AQ" enqueue "Заголовок" - <"$T/stdin-body" >/dev/null 2>"$T/err" || CODE=$?
check "enqueue <title> - with --help and -h on stdin: they are the body, the issue is created (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$FAKE/created-title")" = Заголовок ] && cmp -s "$T/stdin-body" "$FAKE/created-body"'

finish
