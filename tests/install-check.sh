#!/usr/bin/env bash
# Check of install (the command, the skill of the agent of a task and the start skill; «Не хватает:» — what the machine lacks, read
# from the tool lists of bin/agent-queue, the Orca CLI of ORCA_CLI_COMMAND named as a file that is not there, one tool
# at a path with a space too: found, or named once and whole, by install and doctor),
# bin/activate (switch, rollback, status, the barrier over the projects — #55: an open issue with the label agent:split
# refuses an activation, named with its «MVP» issue, a closed one does not, --rollback does not check it —, the refusal
# of a non-link where install puts a link, every missing tool of the check of a copy named at once), init (the config, the labels, the projects file, the
# Orca automations of the queue's agents and of the driver from their templates, the watchdog timer, never twice, a
# partial failure finished by a repeat), doctor (a project without an open MVP issue: one «--» line of the autopilot;
# the machine; an automation with the prompt of a kit version before rule v10 named with the command that updates it)
# and update-automations (#54: the prompt and the settings of both automations brought to their templates by one
# `orca automations edit` each, never --enabled or --disabled — a disabled one stays disabled, an enabled one enabled;
# nothing edited when nothing differs; a failing edit, a missing automation, Orca down: exit 1), in a fake HOME with fake gh, orca (the shim Orca puts
# into ~/.config/orca/linux-orca-cli-shim), systemctl, systemd-escape, codex, claude, orca-ide (the Orca CLI of
# review-doc --pages | --dir and review-app, as the caller's ORCA_CLI_COMMAND is cleared) and notify-send. The kit is
# committed into a throw-away repository with its own `origin`, so that bin/activate archives and switches real
# commits; the check of a prepared copy is replaced by AGENT_QUEUE_ACTIVATE_TEST_CMD (the full suite would run this
# check inside itself), its tool check (tests/tools.sh) is not.
#
#   bash tests/install-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake" AGENT_QUEUE_ACTIVATE_TEST_CMD=true AGENT_QUEUE_BARRIER_SECONDS=30
# The caller's Orca terminal never reaches the check: the Orca CLI of the review commands is orca-ide here.
unset ORCA_CLI_COMMAND
mkdir -p "$HOME" "$T/bin" "$FAKE/inprogress"
KH="$HOME/.local/share/agent-queue-kit"
PROJECTS="$HOME/.config/agent-queue-kit/projects"

# --- fakes -----------------------------------------------------------------------------------------------------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh. repo view: $FAKE/repo-<dir name> or acme/<dir name>; issues in progress of a repository: $FAKE/inprogress/<owner>_<name>;
# its issues with the label agent:split (`issue list --label agent:split`, --state applied): $FAKE/split/<owner>_<name>, a
# JSON array of {number, state, body}; labels: $FAKE/labels (one per line); $FAKE/labels-fail makes label create fail;
# issue create: the repository and a copy of the body in $FAKE/created-repo and $FAKE/created-body; auth status: logged
# in unless $FAKE/gh-auth-fail.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/gh.calls"
jq_expr="" args=() repo="" label="" state=open
while [ "$#" -gt 0 ]; do
    case "$1" in
        --jq) jq_expr="$2"; shift 2 ;;
        -R) repo="$2"; shift 2 ;;
        --label) label="$2"; shift 2 ;;
        --state) state="$2"; shift 2 ;;
        *) args+=("$1"); shift ;;
    esac
done
out() { if [ -n "$jq_expr" ]; then jq -r "$jq_expr"; else cat; fi; }
case "${args[0]} ${args[1]}" in
    "repo view")
        dir="$(basename "$(git rev-parse --show-toplevel)")"
        name="$(cat "$FAKE/repo-$dir" 2>/dev/null || echo "acme/$dir")"
        jq -nc --arg n "$name" '{nameWithOwner: $n, defaultBranchRef: {name: "master"}}' | out ;;
    "api user") echo '{"login":"owner"}' | out ;;
    "issue list")
        if [ "$label" = agent:split ]; then
            f="$FAKE/split/${repo/\//_}"
            if [ -f "$f" ]; then
                jq -c --arg state "$state" '[.[] | select($state == "all" or (.state | ascii_downcase) == $state) | {number, body}]' "$f" | out
            else echo '[]' | out; fi
        else
            f="$FAKE/inprogress/${repo/\//_}"
            if [ -f "$f" ]; then jq -R '{number: tonumber}' "$f" | jq -s . | out; else echo '[]' | out; fi
        fi ;;
    "pr list") echo '[]' | out ;;
    "auth status") [ ! -f "$FAKE/gh-auth-fail" ] || { echo "You are not logged into any GitHub hosts." >&2; exit 1; } ;;
    "issue create")
        for ((i = 2; i < ${#args[@]}; i++)); do [ "${args[$i]}" != --body-file ] || cp "${args[$((i + 1))]}" "$FAKE/created-body"; done
        printf '%s\n' "$repo" >"$FAKE/created-repo"
        echo "https://github.com/$repo/issues/1" ;;
    "label list") touch "$FAKE/labels"; jq -R '{name: .}' "$FAKE/labels" | jq -s . | out ;;
    "label create")
        [ ! -f "$FAKE/labels-fail" ] || { echo "HTTP 502" >&2; exit 1; }
        grep -qxF -- "${args[2]}" "$FAKE/labels" 2>/dev/null || printf '%s\n' "${args[2]}" >>"$FAKE/labels" ;;
    *) echo "fake gh: unexpected ${args[*]}" >&2; exit 99 ;;
esac
EOF
# The Orca CLI is the shim Orca puts into ~/.config/orca/linux-orca-cli-shim: the kit runs no other `orca`.
SHIM="$HOME/.config/orca/linux-orca-cli-shim/orca"
mkdir -p "$(dirname "$SHIM")"
cat >"$SHIM" <<'EOF'
#!/usr/bin/env bash
# Fake Orca CLI. Every call: its arguments, shell-quoted, as one line of $FAKE/orca.calls. status: reachable unless
# $FAKE/orca-down. The automations live in $FAKE/automations.json, as `automations list --json` prints them (none at
# first); $FAKE/orca-list-fail makes the listing fail. create (only with --json) adds one in Orca's shape, id auto-<n>,
# createdAt and updatedAt the time of the create, its name trimmed as Orca trims it (JavaScript's trim(): blanks, tabs,
# no-break spaces… at its ends; nothing left — «Untitled automation»), and answers it; with $FAKE/orca-create-fail it
# answers Orca's error with the message in that file and exit 1, with $FAKE/orca-create-lost it answers ok and keeps
# nothing, with $FAKE/orca-create-notok it answers ok false with exit 0, with $FAKE/orca-create-no-updated it keeps and
# answers one without createdAt and updatedAt. edit <id> [--enabled|--disabled] [--trigger …] [--provider …]
# [--workspace path:…] [--workspace-mode …] [--fresh-session|--reuse-session] [--precheck …] [--prompt …] --json changes
# what it names, only that (without --enabled or --disabled it stays on or off), and, as Orca does on every change, sets
# its updatedAt to the time of the edit; with $FAKE/orca-edit-fail it answers Orca's error with the
# message in that file and exit 1, changing nothing; after an edit with $FAKE/orca-list-fail-after-edit the listing
# fails. The time is a clock of the fake: one millisecond more for every create and edit. Anything else (repo show among
# them: the kit reads no setting of Orca for the setup of a task's worktree) is an error of this fake.
set -euo pipefail
{ printf '%q ' "$@"; printf '\n'; } >>"$FAKE/orca.calls"
store="$FAKE/automations.json"
[ -f "$store" ] || echo '{"ok":true,"result":{"automations":[],"items":[],"orphanCount":0}}' >"$store"
error() { jq -nc --arg c "$1" --arg m "$2" '{ok: false, error: {code: $c, message: $m}}'; exit 1; }
tick() {
    local t
    t=$(($(cat "$FAKE/orca-clock" 2>/dev/null || echo 1767225600000) + 1))
    echo "$t" >"$FAKE/orca-clock"
    echo "$t"
}
case "${1:-} ${2:-}" in
    "status --json")
        if [ -f "$FAKE/orca-down" ]; then
            echo '{"ok":true,"result":{"runtime":{"state":"unavailable","reachable":false}}}'
        else
            echo '{"ok":true,"result":{"runtime":{"state":"ready","reachable":true}}}'
        fi ;;
    "automations list")
        [ "$*" = "automations list --json" ] || { echo "fake orca: unexpected $*" >&2; exit 99; }
        [ ! -f "$FAKE/orca-list-fail" ] || error runtime_unavailable "Orca is not running"
        cat "$store" ;;
    "automations create")
        shift 2
        name="" trigger="" provider="" workspace="" mode="" fresh=false on=true precheck="" prompt="" json=no
        while [ "$#" -gt 0 ]; do
            case "$1" in
                --name) name="$2"; shift 2 ;;
                --trigger) trigger="$2"; shift 2 ;;
                --provider) provider="$2"; shift 2 ;;
                --workspace) workspace="$2"; shift 2 ;;
                --workspace-mode) mode="$2"; shift 2 ;;
                --precheck) precheck="$2"; shift 2 ;;
                --prompt) prompt="$2"; shift 2 ;;
                --fresh-session) fresh=true; shift ;;
                --enabled) on=true; shift ;;
                --disabled) on=false; shift ;;
                --json) json=yes; shift ;;
                *) echo "fake orca: unexpected create argument $1" >&2; exit 99 ;;
            esac
        done
        [ "$json" = yes ] || { echo "fake orca: create without --json" >&2; exit 99; }
        [ ! -f "$FAKE/orca-create-fail" ] || error repo_not_found "$(cat "$FAKE/orca-create-fail")"
        if [ -f "$FAKE/orca-create-notok" ]; then
            echo '{"ok":false,"error":{"code":"invalid_argument","message":"Trigger is not supported"}}'
            exit 0
        fi
        n=$(($(cat "$FAKE/orca-ids" 2>/dev/null || echo 0) + 1))
        echo "$n" >"$FAKE/orca-ids"
        auto="$(jq -nc --arg id "auto-$n" --arg name "$name" --arg prompt "$prompt" --arg pre "$precheck" --arg agent "$provider" \
            --arg path "${workspace#path:}" --arg mode "$mode" --argjson fresh "$fresh" --arg rrule "$trigger" --argjson on "$on" \
            --argjson now "$(tick)" --argjson stamp "$([ -f "$FAKE/orca-create-no-updated" ] && echo false || echo true)" '
            "[\u0009-\u000d \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]" as $blank
            | {id: $id, name: ($name | sub("\\A" + $blank + "+"; "") | sub($blank + "+\\z"; "") | if . == "" then "Untitled automation" else . end),
             prompt: $prompt, precheck: {command: $pre, timeoutSeconds: 60}, agentId: $agent,
             runContext: {kind: "workspace-run", path: $path}, workspaceMode: $mode, workspaceId: "repo-1::\($path)",
             reuseSession: ($fresh | not), rrule: $rrule, enabled: $on}
            + (if $stamp then {createdAt: $now, updatedAt: $now} else {} end)')"
        if [ ! -f "$FAKE/orca-create-lost" ]; then
            jq --argjson a "$auto" '.result.automations += [$a]' "$store" >"$store.tmp"
            mv "$store.tmp" "$store"
        fi
        jq -nc --argjson a "$auto" '{ok: true, result: {automation: $a}}' ;;
    "automations edit")
        id="${3:-}" change='{}' json=no
        [ -n "$id" ] || { echo "fake orca: unexpected $*" >&2; exit 99; }
        shift 3
        while [ "$#" -gt 0 ]; do
            case "$1" in
                --enabled) change="$(jq -c '. + {enabled: true}' <<<"$change")"; shift ;;
                --disabled) change="$(jq -c '. + {enabled: false}' <<<"$change")"; shift ;;
                --fresh-session) change="$(jq -c '. + {reuseSession: false}' <<<"$change")"; shift ;;
                --reuse-session) change="$(jq -c '. + {reuseSession: true}' <<<"$change")"; shift ;;
                --trigger) change="$(jq -c --arg v "$2" '. + {rrule: $v}' <<<"$change")"; shift 2 ;;
                --provider) change="$(jq -c --arg v "$2" '. + {agentId: $v}' <<<"$change")"; shift 2 ;;
                --workspace) change="$(jq -c --arg v "${2#path:}" '. + {runContext: {kind: "workspace-run", path: $v}, workspaceId: "repo-1::\($v)"}' <<<"$change")"; shift 2 ;;
                --workspace-mode) change="$(jq -c --arg v "$2" '. + {workspaceMode: $v}' <<<"$change")"; shift 2 ;;
                --precheck) change="$(jq -c --arg v "$2" '. + {precheck: {command: $v, timeoutSeconds: 60}}' <<<"$change")"; shift 2 ;;
                --prompt) change="$(jq -c --arg v "$2" '. + {prompt: $v}' <<<"$change")"; shift 2 ;;
                --json) json=yes; shift ;;
                *) echo "fake orca: unexpected edit argument $1" >&2; exit 99 ;;
            esac
        done
        [ "$json" = yes ] && [ "$change" != '{}' ] || { echo "fake orca: unexpected edit" >&2; exit 99; }
        [ ! -f "$FAKE/orca-edit-fail" ] || error runtime_error "$(cat "$FAKE/orca-edit-fail")"
        jq -e --arg id "$id" '.result.automations | any(.id == $id)' "$store" >/dev/null || error not_found "No automation $id"
        jq --arg id "$id" --argjson c "$change" --argjson now "$(tick)" \
            '.result.automations |= map(if .id == $id then . + $c | (if has("updatedAt") then .updatedAt = $now else . end) else . end)' \
            "$store" >"$store.tmp"
        mv "$store.tmp" "$store"
        set -- automations edit "$id"
        if [ -f "$FAKE/orca-list-fail-after-edit" ]; then
            rm "$FAKE/orca-list-fail-after-edit"
            touch "$FAKE/orca-list-fail"
        fi
        jq -c --arg id "$3" '{ok: true, result: {automation: (.result.automations[] | select(.id == $id))}}' "$store" ;;
    *) echo "fake orca: unexpected $*" >&2; exit 99 ;;
esac
EOF
cat >"$T/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
# Fake systemctl --user. Every call: its arguments, shell-quoted, as one line of $FAKE/systemctl.calls. The enabled and the
# active units are the lines of $FAKE/enabled-units and $FAKE/active-units; enable --now adds a unit to both. With
# $FAKE/systemctl-down every call but daemon-reload fails, like a user manager that cannot be reached.
{ printf '%q ' "$@"; printf '\n'; } >>"$FAKE/systemctl.calls"
[ "$*" = "--user daemon-reload" ] && exit 0
[ ! -f "$FAKE/systemctl-down" ] || { echo "Failed to connect to bus: No medium found" >&2; exit 1; }
case "$1 $2 ${3:-}" in
    "--user is-active --quiet") grep -qxF -- "$4" "$FAKE/active-units" 2>/dev/null ;;
    "--user is-enabled --quiet") grep -qxF -- "$4" "$FAKE/enabled-units" 2>/dev/null ;;
    "--user enable --now")
        [ "$#" = 4 ] || { echo "fake systemctl: unexpected $*" >&2; exit 99; }
        grep -qxF -- "$4" "$FAKE/enabled-units" 2>/dev/null || printf '%s\n' "$4" >>"$FAKE/enabled-units"
        grep -qxF -- "$4" "$FAKE/active-units" 2>/dev/null || printf '%s\n' "$4" >>"$FAKE/active-units" ;;
    *) exit 0 ;;
esac
EOF
# Fake systemd-escape: --path <path> prints the path with / turned into -, its blanks, quotes and $ kept: a unit name
# passed on unquoted reaches systemctl as more than one argument.
cat >"$T/bin/systemd-escape" <<'EOF'
#!/usr/bin/env bash
[ "$#" = 2 ] && [ "$1" = --path ] || { echo "fake systemd-escape: unexpected $*" >&2; exit 99; }
path="${2#/}"
printf '%s\n' "${path//\//-}"
EOF
# The agents and the tools of the commands a machine may lack: here they are there.
for tool in codex claude orca-ide notify-send; do printf '#!/usr/bin/env bash\nexit 0\n' >"$T/bin/$tool"; done
chmod +x "$T/bin"/* "$SHIM"
export PATH="$T/bin:$PATH"

# The kit as a repository with an origin: a copy of the working tree of the kit under test.
KW="$T/kit"
git init -q -b master --bare "$T/kit-origin.git"
git init -q -b master "$KW"
# The files of the kit under test: from git when it is a working copy, as they are in an activated copy (no .git).
if [ -e "$KIT_ROOT/.git" ]; then
    (cd "$KIT_ROOT" && git ls-files -z --cached --others --exclude-standard | xargs -0 cp --parents -t "$KW")
else
    (cd "$KIT_ROOT" && find . -type f -not -path './.git/*' -print0 | xargs -0 cp --parents -t "$KW")
fi
printf '%s\n' '$Format:%H$' >"$KW/VERSION"
git -C "$KW" add -A
git -C "$KW" commit -q -m "kit"
git -C "$KW" remote add origin "$T/kit-origin.git"
git -C "$KW" push -q origin master
SHA1="$(git -C "$KW" rev-parse HEAD)"
# activate <args>: bin/activate of the kit's working copy; sets OUT, ERR, CODE.
activate() {
    CODE=0
    OUT="$(bash "$KW/bin/activate" "$@" 2>"$T/err")" || CODE=$?
    # shellcheck disable=SC2034 # read by the checks
    ERR="$(cat "$T/err")"
}
f() { jq -r "$1" <<<"$OUT"; }
current() { basename "$(readlink "$KH/current" 2>/dev/null || echo none)"; }

echo "# install and activate"
CODE=0
bash "$KW/bin/agent-queue" install >/dev/null 2>"$T/err" || CODE=$?
check "install before any activation: exit 1, says so" eval '[ "$CODE" = 1 ] && grep -q "No activated version" "$T/err"'
activate
same "0 activated $SHA1 $SHA1" "$CODE $(f .outcome) $(f .sha) $(current)" "activate HEAD: activated, current is the commit"
check "the version is a git archive of the commit, without .git, VERSION filled in" \
    eval '[ -x "$KH/$SHA1/bin/agent-queue" ] && [ ! -e "$KH/$SHA1/.git" ] && [ "$(cat "$KH/$SHA1/VERSION")" = "$SHA1" ]'
same "$KH/current/bin/agent-queue $KH/current/skill/agent-queue $KH/current/skill/agent-queue-start" \
    "$(readlink "$HOME/.local/bin/agent-queue") $(readlink "$HOME/.claude/skills/agent-queue") $(readlink "$HOME/.claude/skills/agent-queue-start")" \
    "the command, the coordinator skill and the start skill point through current"
check "the start skill is in place: its SKILL.md through the link" grep -qx 'name: agent-queue-start' "$HOME/.claude/skills/agent-queue-start/SKILL.md"
check "the watchdog units are copied, daemon-reload once" \
    eval '[ -f "$HOME/.config/systemd/user/agent-queue-watchdog@.service" ] && [ "$(grep -c daemon-reload "$FAKE/systemctl.calls")" = 1 ]'
AQI="$HOME/.local/bin/agent-queue"
same "$SHA1 $KH/$SHA1" "$("$AQI" version)" "the installed command runs the activated copy"
out="$("$AQI" install)"
check "install again: everything already there (the command, two skills, two units), no daemon-reload" \
    eval '[ "$(grep -c "^уже стоит" <<<"$out")" = 5 ] && contains "$out" "уже стоит  ~/.claude/skills/agent-queue-start → ~/.local/share/agent-queue-kit/current/skill/agent-queue-start" && [ "$(grep -c daemon-reload "$FAKE/systemctl.calls")" = 1 ]'
activate
same "0 unchanged null" "$CODE $(f .outcome) $(f .previous)" "the same commit again: unchanged, previous untouched"

echo "# refusals before the switch"
echo change >>"$KW/README.md"
git -C "$KW" commit -q -am "local only"
echo more >>"$KW/README.md"
activate
same "4 refused tree $SHA1" "$CODE $(f .outcome) $(f .check) $(current)" "another commit with uncommitted changes: refused, nothing switched"
git -C "$KW" checkout -q -- README.md
activate
same "4 refused origin $SHA1" "$CODE $(f .outcome) $(f .check) $(current)" "a commit not on origin: refused"
git init -q --bare "$T/fork.git"
git -C "$KW" remote add fork "$T/fork.git"
git -C "$KW" push -q fork HEAD:refs/heads/elsewhere
activate
same "4 refused origin" "$CODE $(f .outcome) $(f .check)" "a commit only on another remote: refused"
git -C "$KW" push -q origin HEAD:refs/heads/temporary
git -C "$KW" fetch -q origin
git --git-dir="$T/kit-origin.git" update-ref -d refs/heads/temporary
activate
same "4 refused origin" "$CODE $(f .outcome) $(f .check)" "a commit only on an origin branch deleted since (a stale tracking ref): refused"
git -C "$KW" remote remove fork
git -C "$KW" push -q origin master
SHA2="$(git -C "$KW" rev-parse HEAD)"
AGENT_QUEUE_ACTIVATE_TEST_CMD=false activate
same "4 refused tests $SHA1 no" "$CODE $(f .outcome) $(f .check) $(current) $([ -d "$KH/$SHA2" ] && echo yes || echo no)" \
    "the tests of the copy fail: refused, no version left in place"
activate
same "0 activated $SHA2 $SHA1" "$CODE $(f .outcome) $(current) $(f .previous)" "then green: activated, previous is the old one"
activate --rollback
same "0 rolled-back $SHA1 $SHA2" "$CODE $(f .outcome) $(current) $(f .previous)" "--rollback switches back"
activate --status
same "status $SHA1 $SHA2 2 null" "$(f .outcome) $(f .active) $(f .previous) $(f '.versions | length') $(f .check)" "--status, the same fields as every answer"
activate --frobnicate
same "1 error" "$CODE $(f .outcome)" "a wrong argument: an error with its JSON line"
mkdir -p "$T/nojq"
for tool in bash env readlink dirname cat git mkdir realpath sed tr; do ln -s "$(command -v "$tool")" "$T/nojq/$tool"; done
CODE=0
OUT="$(PATH="$T/nojq" bash "$KW/bin/activate" --status 2>/dev/null)" || CODE=$?
same "1 error" "$CODE $(jq -r .outcome <<<"$OUT")" "no jq: still one JSON line (a fixed one) and exit 1"
# A rollback interrupted after previous changed and before current did: both links on the same version, the intent left.
# (current is SHA1 here, previous SHA2: the rollback was going to SHA2.)
ln -sfn "$SHA1" "$KH/previous"
jq -nc --arg to "$SHA2" --arg from "$SHA1" '{op: "rollback", to: $to, from: $from}' >"$KH/.switch"
activate --status
same "$SHA1 $SHA1 $SHA2 yes" "$(f .active) $(f .previous) $(f .interrupted.to) $([ -e "$KH/.switch" ] && echo yes || echo no)" \
    "--status only shows the interrupted switch, it changes nothing"
new_project "$T/busy" '{"version": 1, "project": "busy", "repo": "acme/busy", "tests": {"full": "make test"},
    "data_rule": "No real data.", "automation": {"name": "busy: очередь агентов", "trigger": "*/5 * * * *"}}'
echo 9 >"$FAKE/inprogress/acme_busy"
printf '%s\n' "$T/busy" >"$T/projects.busy"
AGENT_QUEUE_PROJECTS="$T/projects.busy" activate --rollback
same "4 refused $SHA1 yes" "$CODE $(f .outcome) $(current) $([ -e "$KH/.switch" ] && echo yes || echo no)" \
    "finishing it needs the barrier: a project busy — refused, the intent kept, nothing switched"
rm "$FAKE/inprogress/acme_busy"
activate --rollback
same "0 rolled-back $SHA2 $SHA1 no" "$CODE $(f .outcome) $(current) $(f .previous) $([ -e "$KH/.switch" ] && echo yes || echo no)" \
    "a repeat of the interrupted rollback completes it — not a second rollback back"
# An activation interrupted before current changed: its repeat completes it, install included.
rm -f "$HOME/.local/bin/agent-queue"
jq -nc --arg to "$SHA1" --arg from "$SHA2" '{op: "activate", to: $to, from: $from}' >"$KH/.switch"
activate "$SHA1"
same "0 activated $SHA1 $SHA2" "$CODE $(f .outcome) $(current) $(f .previous)" "a repeat of the interrupted activation completes it"
check "and runs install (the command link is back)" test -L "$HOME/.local/bin/agent-queue"
chmod 500 "$HOME/.config/systemd/user"
rm -f "$HOME/.config/systemd/user/agent-queue-watchdog@.timer.agent-queue.tmp"
echo "unit change" >>"$KW/watchdog/agent-queue-watchdog@.timer"
git -C "$KW" commit -q -am "unit change"
git -C "$KW" push -q origin master
SHA3="$(git -C "$KW" rev-parse HEAD)"
activate
same "1 activated install $SHA3 yes" "$CODE $(f .outcome) $(f .check) $(current) $([ -e "$KH/.switch" ] && echo yes || echo no)" \
    "install fails after the switch: exit 1, the switch named, the intent kept"
activate --rollback
same "0 rolled-back $SHA1 no" "$CODE $(f .outcome) $(current) $([ -e "$KH/.switch" ] && echo yes || echo no)" \
    "--rollback goes back to the version before, without installing the failed one (the units dir is still read-only)"
chmod 700 "$HOME/.config/systemd/user"

echo "# the barrier over the projects"
A="$T/shop-a"
new_project "$A" '{"version": 1, "project": "shop-a", "repo": "acme/shop-a", "tests": {"full": "make test"},
    "data_rule": "No real data.", "automation": {"name": "shop-a: очередь агентов", "trigger": "*/5 * * * *"}}'
B="$T/old-b"
new_project "$B" ""
mkdir -p "$(dirname "$PROJECTS")"
# A comment, a blank line, a duplicate and no line end after the last entry: the readers take each project once.
printf '# the projects of the queue\n%s\n\n  %s  \n%s' "$A" "$B" "$A" >"$PROJECTS"
echo 5 >"$FAKE/inprogress/acme_shop-a"
activate "$SHA2"
same "4 refused projects $SHA1" "$CODE $(f .outcome) $(f .check) $(current)" "an issue in progress in a project: refused"
check "the barrier released every lock after the refusal" eval 'flock -n "$A/.git/agent-queue.lock" true && flock -n "$A/.git/agent-merge.mutex" true'
check "the reason names the project and the issue ($(f .reason))" contains "$(f .reason)" "shop-a: задача #5 agent:in-progress"
rm "$FAKE/inprogress/acme_shop-a"
echo 7 >"$FAKE/inprogress/acme_old-b"
activate "$SHA2"
same "4 refused" "$CODE $(f .outcome)" "a project still on its own copy is checked too (its repository from gh)"
rm "$FAKE/inprogress/acme_old-b"
# #55: a task handed over to splitting by a kit before #55 is divided by that version alone — an open one holds the
# activation, named with its «MVP» issue; what to do with it is the owner's (no hint per case).
mkdir -p "$FAKE/split"
SPLIT_BODY=$'<!-- agent-queue:mvp-task mvp=10 key=orders stage=2 -->\nMVP: #10\nЗависит от #9\n\n## Что сделать\n\nСписок заказов.'
jq -n --arg b "$SPLIT_BODY" '[{number: 12, state: "OPEN", body: $b}]' >"$FAKE/split/acme_shop-a"
: >"$FAKE/gh.calls"
activate "$SHA2"
same "4 refused projects $SHA1" "$CODE $(f .outcome) $(f .check) $(current)" "an open issue with agent:split in a project: the activation refused, nothing switched"
same "shop-a: задача #12 agent:split (деление прежней версии кита), её задача «MVP» — #10" "$(f .reason)" \
    "the reason names the project, the issue and its «MVP» issue, and no hint per case"
check "… the barrier released every lock after the refusal" eval 'flock -n "$A/.git/agent-queue.lock" true && flock -n "$A/.git/agent-merge.mutex" true'
check "… it asked for the open issues with agent:split only" grep -qxF 'issue list -R acme/shop-a --state open --label agent:split --limit 100 --json number,body' "$FAKE/gh.calls"
jq -n --arg b "$SPLIT_BODY" '[{number: 12, state: "OPEN", body: $b}, {number: 13, state: "OPEN", body: "Деление без строки задачи «MVP»."}]' >"$FAKE/split/acme_shop-a"
activate "$SHA2"
check "two open issues with agent:split: both named, one without a line «MVP: #E» as such ($(f .reason))" \
    eval '[ "$CODE" = 4 ] && contains "$(f .reason)" "задача #12 agent:split (деление прежней версии кита), её задача «MVP» — #10; задача #13 agent:split (деление прежней версии кита), её задача «MVP» — не названа (в описании нет строки «MVP: #E»)"'
jq -n --arg b "$SPLIT_BODY" '[{number: 12, state: "OPEN", body: $b}]' >"$FAKE/split/acme_old-b"
rm "$FAKE/split/acme_shop-a"
activate "$SHA2"
check "a project still on its own copy is checked too ($(f .reason))" eval '[ "$CODE" = 4 ] && contains "$(f .reason)" "old-b: задача #12 agent:split"'
rm "$FAKE/split/acme_old-b"
jq -n --arg b "$SPLIT_BODY" '[{number: 12, state: "CLOSED", body: $b}]' >"$FAKE/split/acme_shop-a"
activate "$SHA2"
same "0 activated $SHA2" "$CODE $(f .outcome) $(current)" "a closed issue with agent:split (a split task is closed with it) does not hold the activation"
jq -n --arg b "$SPLIT_BODY" '[{number: 12, state: "OPEN", body: $b}]' >"$FAKE/split/acme_shop-a"
activate --rollback
same "0 rolled-back $SHA1" "$CODE $(f .outcome) $(current)" "--rollback does not check agent:split: the way back is never held"
rm -rf "$FAKE/split"
printf 'orca:someone\n' >"$A/.git/agent-merge.lock"
activate "$SHA2"
check "a merge in progress: refused ($(f .reason))" eval '[ "$CODE" = 4 ] && contains "$(f .reason)" "идёт мерж"'
touch -d '-2 hours' "$A/.git/agent-merge.lock"
flock "$A/.git/agent-queue.lock" sleep 3 &
holder=$!
sleep 0.5
start="$(date +%s)"
activate "$SHA2"
elapsed=$(($(date +%s) - start))
wait "$holder"
same "0 activated $SHA2" "$CODE $(f .outcome) $(current)" "a stale merge lock does not count; a claim lock held for 3 s is waited for"
check "the switch waited for the claim lock (${elapsed} s)" [ "$elapsed" -ge 2 ]
flock "$B/.git/agent-queue.lock" sleep 8 &
holder=$!
sleep 0.5
AGENT_QUEUE_BARRIER_SECONDS=2 activate --rollback
wait "$holder"
same "4 refused barrier $SHA2" "$CODE $(f .outcome) $(f .check) $(current)" "a barrier longer than its limit: refused, nothing switched"
# A claim of an old project copy (its lock taken as queue.sh takes it) and one of the kit, both started while the barrier
# holds: they wait, and get the lock only after current has changed.
activate --rollback
same "0 rolled-back $SHA1" "$CODE $(f .outcome) $(current)" "back to the first version before the next switch"
rm -f "$KH/.barrier-held"
AGENT_QUEUE_ACTIVATE_PAUSE=3 bash "$KW/bin/activate" "$SHA2" >"$T/bg.out" 2>/dev/null &
activation=$!
for _ in $(seq 1 100); do [ -e "$KH/.barrier-held" ] && break; sleep 0.1; done
check "setup: the barrier holds" test -e "$KH/.barrier-held"
(cd "$A" && exec 8>"$(git rev-parse --path-format=absolute --git-common-dir)/agent-queue.lock" && flock -w 60 8 && basename "$(readlink "$KH/current")") >"$T/legacy.out" &
legacy=$!
(cd "$A" && status=0 && { "$AQI" claim "orca:me" >/dev/null 2>&1 || status=$?; } && echo "exit $status $(basename "$(readlink "$KH/current")")") >"$T/kitclaim.out" &
kitclaim=$!
wait "$activation" "$legacy" "$kitclaim" || true
same "activated $SHA2" "$(jq -r '"\(.outcome) \(.active)"' "$T/bg.out")" "the activation switched while both claims waited"
same "$SHA2" "$(cat "$T/legacy.out")" "the old queue.sh's claim got the lock only after the switch"
same "exit 3 $SHA2" "$(cat "$T/kitclaim.out")" "the kit's claim too (then «queue empty»)"
activate --rollback
same "0 rolled-back" "$CODE $(f .outcome)" "rolled back for the next checks"

echo "# init"
N="$T/new-shop"
git init -q -b master --bare "$N.origin.git"
git init -q -b master "$N"
git -C "$N" commit -q --allow-empty -m init
git -C "$N" remote add origin "$N.origin.git"
git -C "$N" push -q origin master
git -C "$N" remote set-head origin master
mkdir -p "$N/.agent-queue"
ln -s "$T/somewhere-else/config.json" "$N/.agent-queue/config.json"
CODE=0
OUT="$(cd "$N" && "$AQI" init 2>&1)" || CODE=$?
check "init with a dangling link where the config goes: the link is kept, not replaced" \
    eval '[ -L "$N/.agent-queue/config.json" ] && [ "$(readlink "$N/.agent-queue/config.json")" = "$T/somewhere-else/config.json" ] && [ "$CODE" != 0 ]'
rm "$N/.agent-queue/config.json"
# The repository comes from origin's URL: neither GH_REPO nor gh's own answer (made wrong here) can redirect it.
git -C "$N" remote set-url origin "git@github.com:acme/new-shop.git"
echo "acme/WRONG" >"$FAKE/repo-new-shop"
touch "$FAKE/labels-fail"
CODE=0
OUT="$(cd "$N" && GH_REPO=evil/other "$AQI" init 2>&1)" || CODE=$?
check "init with gh failing on labels: exit 1, the config created, it says the labels were not created" \
    eval '[ "$CODE" = 1 ] && [ -f "$N/.agent-queue/config.json" ] && contains "$OUT" "метки      не созданы"'
check "… the line of the created config asks for worktree_setup — init never guesses the setup command, nor writes the key (#54)" \
    eval 'contains "$OUT" "добавьте worktree_setup — команду подготовки worktree задачи или null, init её не угадывает" && [ "$(jq -r "has(\"worktree_setup\")" "$N/.agent-queue/config.json")" = false ]'
rm "$FAKE/labels-fail"
# shellcheck disable=SC2034 # read by the eval in check
config_before="$(cat "$N/.agent-queue/config.json")"
CODE=0
OUT="$(cd "$N" && "$AQI" init 2>&1)" || CODE=$?
check "init again: exit 0, the config kept as it was, the labels created" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$N/.agent-queue/config.json")" = "$config_before" ] && contains "$OUT" "уже было   .agent-queue/config.json" && contains "$OUT" "готовы"'
rm -f "$FAKE/repo-new-shop"
same "new-shop acme/new-shop master new-shop: очередь агентов" \
    "$(jq -r '"\(.project) \(.repo) \(.base_branch) \(.automation.name)"' "$N/.agent-queue/config.json")" "the config: project, repo and base from gh and git"
check "task-rules.md from the template, the project's name in it" grep -q '(new-shop)' "$N/.agent-queue/task-rules.md"
same 1 "$(grep -cxF "$N" "$PROJECTS")" "the project is in the projects file once"
check "the entry without a line end before it was not joined" grep -qxF -- "$A" "$PROJECTS"
check "«Дальше вручную» has only the owner's steps: no command creating an automation or enabling the timer, a repeated init for the automation created disabled, doctor last" \
    eval '! contains "$OUT" "orca automations create" && ! contains "$OUT" "systemctl --user enable" && contains "$OUT" "  5. после записи итога — agent-queue init ещё раз: он включит автоматизацию «new-shop: очередь агентов», созданную выключенной" && [ "$(tail -n 1 <<<"$OUT")" = "  6. agent-queue doctor" ]'
check "«Дальше вручную» names the key worktree_setup for the owner — init never guesses the setup command (#54)" \
    eval 'contains "$OUT" "  3. в .agent-queue/config.json — ключ worktree_setup: команда подготовки worktree задачи, {\"run\": \"<команда>\"}, или" && contains "$OUT" "(init его не угадывает; без него задачи не берутся)"'
check "init committed nothing" [ "$(git -C "$N" rev-list --count HEAD)" = 1 ]
git -C "$N" switch -q -c feature
CODE=0
(cd "$N" && "$AQI" init) >/dev/null 2>"$T/err" || CODE=$?
check "init off the base branch: exit 1" eval '[ "$CODE" = 1 ] && grep -q "on the base branch master" "$T/err"'
git -C "$N" switch -q master
SP="$T/spaced "
git init -q -b master "$SP"
git -C "$SP" commit -q --allow-empty -m init
CODE=0
(cd "$SP" && "$AQI" init) >/dev/null 2>"$T/err" || CODE=$?
check "init in a checkout whose path ends with a blank: refused, nothing registered" \
    eval '[ "$CODE" = 1 ] && grep -q "begins or ends with a blank" "$T/err" && [ ! -e "$SP/.agent-queue" ] && ! grep -q "spaced" "$PROJECTS"'
git -C "$N" worktree add -q "$T/new-shop-wt" -b wt
CODE=0
(cd "$T/new-shop-wt" && "$AQI" init) >/dev/null 2>"$T/err" || CODE=$?
check "init in a worktree: exit 1" eval '[ "$CODE" = 1 ] && grep -q "not in a worktree" "$T/err"'

echo "# init: the Orca automations and the watchdog timer"
# What init must give the Orca CLI, as the fake records it: the command of the template with the project's values, by
# hand — coord_args <name> <trigger> <main> <enabled|disabled>, driver_args <project> <main> — then --json.
PROMPT_COORD="Ты запускаешь задачи очереди этого проекта. Выполни навык agent-queue: возьми следующую задачу из очереди и запусти её единственного агента задачи — дальше задачу ведёт он, сам и один."
# The prompt of the coordinators' automation of kit versions before rule v10 (#54).
PROMPT_OLD="Ты координатор очереди агентов. Выполни навык agent-queue для следующего issue из очереди."
PROMPT_DRIVER="Ты драйвер автопилота MVP этого проекта. Прочитай ~/.claude/skills/agent-queue/references/autopilot-driver.md навыка agent-queue и сделай по нему один проход драйвера; шагов координатора из SKILL.md не выполняй."
coord_args() {
    printf '%q ' automations create --name "$1" --trigger "$2" --provider claude --workspace "path:$3" --workspace-mode existing \
        --fresh-session "--$4" --precheck '"$HOME/.local/bin/agent-queue" has-work' --prompt "$PROMPT_COORD"
}
driver_args() {
    printf '%q ' automations create --name "$1: автопилот" --trigger '*/30 * * * *' --provider claude --workspace "path:$2" \
        --workspace-mode existing --fresh-session --enabled --precheck '"$HOME/.local/bin/agent-queue" autopilot has-work' \
        --prompt "$PROMPT_DRIVER"
}
timer_args() { printf '%q ' --user enable --now "agent-queue-watchdog@$(systemd-escape --path "$1").timer"; }
# lines <file> <line>: how many lines of the file are exactly <line>.
lines() {
    local n
    n="$(grep -cxF -- "$2" "$1" 2>/dev/null)" || true
    echo "${n:-0}"
}
creates() { lines "$FAKE/orca.calls" "$1--json "; }
# enables: the calls enabling a unit (systemctl --user enable) since init_in.
enables() {
    local n
    n="$(grep -c '^--user enable ' "$FAKE/systemctl.calls" 2>/dev/null)" || true
    echo "${n:-0}"
}
# orca_calls [<verb>]: the calls of the Orca CLI's automations (create, edit, list) since init_in.
orca_calls() {
    local n
    n="$(grep -c "^automations ${1:-}" "$FAKE/orca.calls" 2>/dev/null)" || true
    echo "${n:-0}"
}
# auto <name> <jq filter>: the filter over the automations of that name in the fake Orca, as an array.
auto() {
    { cat "$FAKE/automations.json" 2>/dev/null || echo '{"result": {"automations": []}}'; } \
        | jq -r --arg n "$1" "[.result.automations[] | select(.name == \$n)] | $2"
}
# fresh_project <dir> <owner/name>: a main checkout on master, origin/HEAD known, origin's URL on GitHub.
fresh_project() {
    git init -q -b master --bare "$1.origin.git"
    git init -q -b master "$1"
    git -C "$1" commit -q --allow-empty -m init
    git -C "$1" remote add origin "$1.origin.git"
    git -C "$1" push -q origin master
    git -C "$1" remote set-head origin master
    git -C "$1" remote set-url origin "git@github.com:$2.git"
}
init_in() {
    : >"$FAKE/orca.calls"
    : >"$FAKE/systemctl.calls"
    CODE=0
    OUT="$(cd "$1" && "$AQI" init 2>&1)" || CODE=$?
}
said() { tail -n 12 <<<"$OUT" | tr '\n' '|'; }
# init_jq <dir>: init_in with a jq first in PATH that fails (exit 5) on a call whose arguments hold the text of
# $FAKE/jq-fail, and runs the real jq otherwise.
mkdir -p "$T/jqfail"
printf '#!/usr/bin/env bash\nif [ -f "$FAKE/jq-fail" ] && [[ "$*" == *"$(cat "$FAKE/jq-fail")"* ]]; then\n    echo "jq: error (fake)" >&2\n    exit 5\nfi\nexec %q "$@"\n' \
    "$(command -v jq)" >"$T/jqfail/jq"
chmod +x "$T/jqfail/jq"
init_jq() { PATH="$T/jqfail:$PATH" init_in "$1"; }
# mark_of <project>: the path of the mark init keeps for the coordinators' automation of that project.
mark_of() { printf '%s\n' "$HOME/.cache/agent-queue-kit/$1/automation-disabled-by-init"; }
has() { if [ -e "$1" ]; then echo yes; else echo no; fi; }

P="$T/shop-p"
fresh_project "$P" acme/shop-p
init_in "$P"
same 0 "$CODE" "fresh init without the test recorder: exit 0 ($(said))"
same "1 1 2" "$(creates "$(coord_args "shop-p: очередь агентов" "*/5 * * * *" "$P" disabled)") $(creates "$(driver_args shop-p "$P")") $(orca_calls create)" \
    "fresh init: both automations created once, with the arguments of their templates — the coordinators' disabled while the test recorder is missing"
same "false true" "$(auto "shop-p: очередь агентов" '.[0].enabled') $(auto "shop-p: автопилот" '.[0].enabled')" \
    "… in Orca: the coordinators' automation disabled, the driver's enabled"
check "fresh init names both automations and why the coordinators' one is disabled" \
    eval 'contains "$OUT" "orca       «shop-p: очередь агентов» — создана выключенной: нет записи итога тестов docker/test-result.sh" && contains "$OUT" "orca       «shop-p: автопилот» — создана, включена"'
same 1 "$(lines "$FAKE/systemctl.calls" "$(timer_args "$P")")" "fresh init: the watchdog timer of the project enabled and started, the unit one argument"
check "fresh init says the timer is on and keeps the repeated init in «Дальше вручную»" \
    eval 'contains "$OUT" "сторож     agent-queue-watchdog@$(systemd-escape --path "$P").timer — включён" && contains "$OUT" "agent-queue init ещё раз: он включит автоматизацию «shop-p: очередь агентов»"'
COORD_P="$(auto "shop-p: очередь агентов" '.[0].id')"

init_in "$P"
same "0 0 0" "$CODE $(orca_calls create) $(orca_calls edit)" "init again: exit 0, nothing created or changed in Orca ($(said))"
same 0 "$(enables)" "init again: the timer already on — not enabled again"
check "init again: both automations already there, the coordinators' still waiting for the recorder, the timer working" \
    eval 'contains "$OUT" "«shop-p: очередь агентов» — уже есть, выключена до записи итога тестов docker/test-result.sh (её создал выключенной init)" && contains "$OUT" "«shop-p: автопилот» — уже есть" && contains "$OUT" "— уже включён и работает"'

mkdir -p "$P/docker"
cp "$KIT_ROOT/reference/test-result.sh" "$P/docker/test-result.sh"
# Orca refuses the enable: exit 1 with its message, the automation still disabled and still init's own (the repeat below
# enables it).
printf 'Automation store is busy\n' >"$FAKE/orca-edit-fail"
init_in "$P"
same "1 0 1 false" "$CODE $(orca_calls create) $(lines "$FAKE/orca.calls" "$(printf '%q ' automations edit "$COORD_P" --enabled --json)") $(auto "shop-p: очередь агентов" '.[0].enabled')" \
    "the recorder in place, but Orca refuses the enable: exit 1, nothing created, the automation still disabled ($(said))"
check "… named with Orca's message and the repeat to run" \
    contains "$OUT" "orca       «shop-p: очередь агентов» — не включена: Automation store is busy; повторите agent-queue init"
rm "$FAKE/orca-edit-fail"
init_in "$P"
same "0 0 1 1" "$CODE $(orca_calls create) $(orca_calls edit) $(lines "$FAKE/orca.calls" "$(printf '%q ' automations edit "$COORD_P" --enabled --json)")" \
    "the recorder in place: init enables the automation it created disabled — one edit of that id, nothing created ($(said))"
same "true true" "$(auto "shop-p: очередь агентов" '.[0].enabled') $(auto "shop-p: автопилот" '.[0].enabled')" "… both automations enabled now"
check "… and says so, without the repeated init in «Дальше вручную»" \
    eval 'contains "$OUT" "«shop-p: очередь агентов» — включена: запись итога тестов docker/test-result.sh есть" && ! contains "$OUT" "agent-queue init ещё раз: он включит"'
init_in "$P"
same "0 0 0" "$CODE $(orca_calls create) $(orca_calls edit)" "init once more: nothing to do in Orca"

# The owner stops the queue and the autopilot by disabling the automations: init never undoes that.
"$SHIM" automations edit "$COORD_P" --disabled --json >/dev/null || true
"$SHIM" automations edit "$(auto "shop-p: автопилот" '.[0].id')" --disabled --json >/dev/null || true
init_in "$P"
same "0 0 0 false false" "$CODE $(orca_calls create) $(orca_calls edit) $(auto "shop-p: очередь агентов" '.[0].enabled') $(auto "shop-p: автопилот" '.[0].enabled')" \
    "automations the owner disabled: init leaves them disabled, exit 0 ($(said))"
check "… and names each with the command that enables it" \
    eval 'contains "$OUT" "«shop-p: очередь агентов» — уже есть, выключена — init её не включает; включить: orca automations edit $COORD_P --enabled" && contains "$OUT" "«shop-p: автопилот» — уже есть, выключена — init её не включает; включить: orca automations edit"'

# The mark is of that very automation: one the owner made by hand under the same name after deleting it is not enabled.
R="$T/shop-r"
fresh_project "$R" acme/shop-r
init_in "$R"
same "0 false" "$CODE $(auto "shop-r: очередь агентов" '.[0].enabled')" "another project without its recorder: created disabled"
jq --arg main "$R" '.result.automations |= (map(select(.name != "shop-r: очередь агентов")) + [{id: "hand-1", name: "shop-r: очередь агентов",
    prompt: "мой промпт", precheck: {command: "\"$HOME/.local/bin/agent-queue\" has-work", timeoutSeconds: 60}, agentId: "claude",
    runContext: {kind: "workspace-run", path: $main}, workspaceMode: "existing", workspaceId: "repo-1::\($main)", reuseSession: false,
    rrule: "*/5 * * * *", enabled: false}])' "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
mkdir -p "$R/docker"
cp "$KIT_ROOT/reference/test-result.sh" "$R/docker/test-result.sh"
init_in "$R"
same "0 0 false" "$CODE $(orca_calls edit) $(auto "shop-r: очередь агентов" '.[0].enabled')" \
    "the recorder in place, but the automation of that name is one made by hand since: not enabled ($(said))"
check "… named with its enable command" contains "$OUT" "«shop-r: очередь агентов» — уже есть, выключена — init её не включает; включить: orca automations edit hand-1 --enabled"

# Automations and a timer made by hand before the first init: nothing twice, nothing changed; settings that differ
# from the template are named, as doctor names them, and do not change the exit code.
H="$T/shop-h"
fresh_project "$H" acme/shop-h
mkdir -p "$H/docker"
cp "$KIT_ROOT/reference/test-result.sh" "$H/docker/test-result.sh"
jq --arg main "$H" '.result.automations += [{id: "hand-2", name: "shop-h: очередь агентов", prompt: "старый промпт",
    precheck: {command: "bash .ai/skills/implement-review/queue.sh has-work", timeoutSeconds: 60}, agentId: "claude",
    runContext: {kind: "workspace-run", path: $main}, workspaceMode: "existing", workspaceId: "repo-1::\($main)", reuseSession: false,
    rrule: "*/10 * * * *", enabled: true}]' "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
HAND_BEFORE="$(auto "shop-h: очередь агентов" .)"
printf 'agent-queue-watchdog@%s.timer\n' "$(systemd-escape --path "$H")" | tee -a "$FAKE/enabled-units" >>"$FAKE/active-units"
init_in "$H"
same "0 1 1 0" "$CODE $(orca_calls create) $(creates "$(driver_args shop-h "$H")") $(orca_calls edit)" \
    "a hand-made automation of that name: exit 0, only the missing driver's created ($(said))"
same "$HAND_BEFORE" "$(auto "shop-h: очередь агентов" .)" "… the hand-made one unchanged"
check "… its settings that differ from the template named, as doctor does" \
    contains "$OUT" "«shop-h: очередь агентов» — расходится с шаблоном: расписание */10 * * * *, в конфиге */5 * * * *; проверка «bash .ai/skills/implement-review/queue.sh has-work»; промпт не по шаблону — init её не меняет; обновить: agent-queue update-automations"
same "0 1" "$(enables) $(grep -c "уже включён и работает" <<<"$OUT")" \
    "a timer enabled by hand: not enabled again, said so"

# Orca not running: everything else done and named, exit 1; a repeat finishes it.
D="$T/shop-d"
fresh_project "$D" acme/shop-d
touch "$FAKE/orca-down"
init_in "$D"
same "1 0 1" "$CODE $(orca_calls) $(lines "$FAKE/systemctl.calls" "$(timer_args "$D")")" \
    "Orca unreachable: exit 1, no automation call, the timer enabled all the same ($(said))"
check "… the config, the labels and the projects file done, the automations named as not created" \
    eval '[ -f "$D/.agent-queue/config.json" ] && grep -qxF -- "$D" "$PROJECTS" && contains "$OUT" "готовы" && contains "$OUT" "orca       автоматизации «shop-d: очередь агентов» и «shop-d: автопилот» не созданы и не проверены: Orca недоступна (orca status) — запустите приложение Orca и повторите agent-queue init"'
rm "$FAKE/orca-down"
init_in "$D"
same "0 2" "$CODE $(orca_calls create)" "Orca back: a repeated init creates both, exit 0 ($(said))"

# Orca refuses the create (a main checkout it does not know): exit 1 with its message; a repeat finishes it.
F="$T/shop-f"
fresh_project "$F" acme/shop-f
printf 'No Orca repository contains %s\n' "$F" >"$FAKE/orca-create-fail"
init_in "$F"
same "1 2 0 1" "$CODE $(orca_calls create) $(auto "shop-f: очередь агентов" length) $(lines "$FAKE/systemctl.calls" "$(timer_args "$F")")" \
    "a create Orca refuses: exit 1, nothing kept, the timer enabled all the same ($(said))"
check "… Orca's message named" contains "$OUT" "«shop-f: очередь агентов» — не создана: No Orca repository contains $F"
rm "$FAKE/orca-create-fail"
touch "$FAKE/orca-create-notok"
init_in "$F"
same "1 2 0" "$CODE $(orca_calls create) $(auto "shop-f: очередь агентов" length)" "a create answered ok false with exit 0: not taken for a success, exit 1 ($(said))"
check "… Orca's message named" contains "$OUT" "«shop-f: очередь агентов» — не создана: Trigger is not supported"
rm "$FAKE/orca-create-notok"
touch "$FAKE/orca-create-lost"
init_in "$F"
same "1 0" "$CODE $(auto "shop-f: очередь агентов" length)" "a create answered ok that the listing does not show: exit 1 ($(said))"
check "… named as not confirmed" contains "$OUT" "«shop-f: очередь агентов» — не создана: Orca ответила ok, но в orca automations list её нет"
rm "$FAKE/orca-create-lost"
touch "$FAKE/orca-list-fail"
init_in "$F"
same "1 0" "$CODE $(orca_calls create)" "the automations cannot be listed: exit 1, nothing created (no duplicate risked)"
rm "$FAKE/orca-list-fail"
init_in "$F"
same "0 2" "$CODE $(orca_calls create)" "then a repeated init creates both ($(said))"

# A create Orca refused leaves no mark behind: one the owner then makes by hand under that name, disabled, stays disabled.
G="$T/shop-g"
fresh_project "$G" acme/shop-g
printf 'Orca is busy\n' >"$FAKE/orca-create-fail"
init_in "$G"
rm "$FAKE/orca-create-fail"
jq --arg main "$G" '.result.automations += [{id: "hand-3", name: "shop-g: очередь агентов", prompt: "мой промпт",
    precheck: {command: "\"$HOME/.local/bin/agent-queue\" has-work", timeoutSeconds: 60}, agentId: "claude",
    runContext: {kind: "workspace-run", path: $main}, workspaceMode: "existing", workspaceId: "repo-1::\($main)", reuseSession: false,
    rrule: "*/5 * * * *", enabled: false}]' "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
mkdir -p "$G/docker"
cp "$KIT_ROOT/reference/test-result.sh" "$G/docker/test-result.sh"
init_in "$G"
same "0 0 false" "$CODE $(orca_calls edit) $(auto "shop-g: очередь агентов" '.[0].enabled')" \
    "a refused create, then the owner's own disabled automation of that name and the recorder: not enabled ($(said))"

# A mark without an id (an earlier init wrote one before its create, and stopped there) proves nothing. The next init,
# the recorder there, creates the automation enabled and drops it; when the owner then disables that automation to
# stop the queue, init leaves it disabled.
K="$T/shop-k"
fresh_project "$K" acme/shop-k
touch "$FAKE/orca-down"
init_in "$K"
rm "$FAKE/orca-down"
MARK_K="$HOME/.cache/agent-queue-kit/shop-k/automation-disabled-by-init"
mkdir -p "$(dirname "$MARK_K")" "$K/docker"
printf '{"name":"shop-k: очередь агентов","id":null}\n' >"$MARK_K"
cp "$KIT_ROOT/reference/test-result.sh" "$K/docker/test-result.sh"
init_in "$K"
same "0 2 true no" "$CODE $(orca_calls create) $(auto "shop-k: очередь агентов" '.[0].enabled') $([ -e "$MARK_K" ] && echo yes || echo no)" \
    "a mark an init stopped before its create left, then the recorder: both automations created, the coordinators' enabled, the mark gone ($(said))"
"$SHIM" automations edit "$(auto "shop-k: очередь агентов" '.[0].id')" --disabled --json >/dev/null || true
init_in "$K"
same "0 0 false" "$CODE $(orca_calls edit) $(auto "shop-k: очередь агентов" '.[0].enabled')" \
    "… the owner disables it: init leaves it disabled ($(said))"
check "… and names it with the command that enables it" \
    contains "$OUT" "«shop-k: очередь агентов» — уже есть, выключена — init её не включает; включить: orca automations edit"

# The mark proves «init created it disabled and nobody touched it since»: the id and the updatedAt of Orca's answer to
# the create. The owner switches that automation on and off again between two inits — so the owner stops the queue —:
# its id still matches, its updatedAt no more, and init leaves it disabled.
M1="$T/shop-m1"
fresh_project "$M1" acme/shop-m1
init_in "$M1"
A_M1="$(auto "shop-m1: очередь агентов" '.[0].id')"
same "0 false $A_M1 $(auto "shop-m1: очередь агентов" '.[0].updatedAt')" \
    "$CODE $(auto "shop-m1: очередь агентов" '.[0].enabled') $(jq -r '"\(.id) \(.updatedAt)"' "$(mark_of shop-m1)" 2>/dev/null)" \
    "init without the recorder: created disabled, the mark holds its id and updatedAt from Orca's answer ($(said))"
"$SHIM" automations edit "$A_M1" --enabled --json >/dev/null
"$SHIM" automations edit "$A_M1" --disabled --json >/dev/null
mkdir -p "$M1/docker"
cp "$KIT_ROOT/reference/test-result.sh" "$M1/docker/test-result.sh"
init_in "$M1"
same "0 0 false no" "$CODE $(orca_calls edit) $(auto "shop-m1: очередь агентов" '.[0].enabled') $(has "$(mark_of shop-m1)")" \
    "the owner switched it on and off again, then the recorder: init does not enable it, the mark gone ($(said))"
check "… named, with why and the command that enables it" \
    contains "$OUT" "«shop-m1: очередь агентов» — уже есть, выключена — init её не включает: её меняли после того, как init создал её выключенной; включить: orca automations edit $A_M1 --enabled --json"

# Orca accepts init's enable, but the listing after it cannot be read: init's right to that automation ends with the
# accepted enable — when the owner then disables it, a later init leaves it disabled.
M2="$T/shop-m2"
fresh_project "$M2" acme/shop-m2
init_in "$M2"
A_M2="$(auto "shop-m2: очередь агентов" '.[0].id')"
mkdir -p "$M2/docker"
cp "$KIT_ROOT/reference/test-result.sh" "$M2/docker/test-result.sh"
touch "$FAKE/orca-list-fail-after-edit"
init_in "$M2"
rm -f "$FAKE/orca-list-fail" "$FAKE/orca-list-fail-after-edit"
same "1 1 true no" "$CODE $(orca_calls edit) $(auto "shop-m2: очередь агентов" '.[0].enabled') $(has "$(mark_of shop-m2)")" \
    "the recorder; Orca accepts the enable, the listing after it fails: exit 1, enabled, the mark already gone ($(said))"
check "… named as not confirmed, with the command" \
    contains "$OUT" "«shop-m2: очередь агентов» — включение не подтверждено: Orca is not running — проверьте orca automations list; init её больше не включает: orca automations edit $A_M2 --enabled --json"
"$SHIM" automations edit "$A_M2" --disabled --json >/dev/null
init_in "$M2"
same "0 0 false" "$CODE $(orca_calls edit) $(auto "shop-m2: очередь агентов" '.[0].enabled')" \
    "… then the owner disables it: a later init leaves it disabled ($(said))"

# A mark without a proven id claims nothing by name: the owner's own disabled automation of that name stays disabled,
# the recorder there or not.
HN="$T/shop-n"
fresh_project "$HN" acme/shop-n
touch "$FAKE/orca-down"
init_in "$HN"
rm "$FAKE/orca-down"
mkdir -p "$(dirname "$(mark_of shop-n)")" "$HN/docker"
printf '{"name":"shop-n: очередь агентов","id":null}\n' >"$(mark_of shop-n)"
jq --arg main "$HN" '.result.automations += [{id: "hand-4", name: "shop-n: очередь агентов", prompt: "мой промпт",
    precheck: {command: "\"$HOME/.local/bin/agent-queue\" has-work", timeoutSeconds: 60}, agentId: "claude",
    runContext: {kind: "workspace-run", path: $main}, workspaceMode: "existing", workspaceId: "repo-1::\($main)", reuseSession: false,
    rrule: "*/5 * * * *", enabled: false, createdAt: 1767225500000, updatedAt: 1767225500000}]' "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
cp "$KIT_ROOT/reference/test-result.sh" "$HN/docker/test-result.sh"
init_in "$HN"
same "0 0 false no" "$CODE $(orca_calls edit) $(auto "shop-n: очередь агентов" '.[0].enabled') $(has "$(mark_of shop-n)")" \
    "a mark without an id, the owner's own disabled automation of that name and the recorder: not enabled, the mark gone ($(said))"
check "… named with its enable command" \
    contains "$OUT" "«shop-n: очередь агентов» — уже есть, выключена — init её не включает; включить: orca automations edit hand-4 --enabled --json"

# jq failing on the mark — reading it, or comparing it with the automation — is an error of init, never «no mark»: exit
# 1, the mark kept as it was, the automation untouched, the rest done; the next init goes on from the mark.
PROJECTS_DONE=()
for step in "reading:automation-disabled-by-init" 'comparing:then "ours"'; do
    J="$T/shop-j-${step%%:*}"
    fresh_project "$J" "acme/shop-j-${step%%:*}"
    init_in "$J"
    jname="shop-j-${step%%:*}: очередь агентов"
    jmark="$(mark_of "shop-j-${step%%:*}")"
    jbefore="$(cat "$jmark" 2>/dev/null)"
    mkdir -p "$J/docker"
    cp "$KIT_ROOT/reference/test-result.sh" "$J/docker/test-result.sh"
    printf '%s' "${step#*:}" >"$FAKE/jq-fail"
    init_jq "$J"
    rm "$FAKE/jq-fail"
    same "1 0 false $jbefore" "$CODE $(orca_calls edit) $(auto "$jname" '.[0].enabled') $(cat "$jmark" 2>/dev/null)" \
        "jq fails ${step%%:*} the mark: exit 1, nothing enabled, the mark kept as it was ($(said))"
    check "… named, the driver's automation and the timer handled all the same" \
        eval 'contains "$OUT" "«$jname» — не проверена: отметка" && contains "$OUT" "«shop-j-${step%%:*}: автопилот» — уже есть" && contains "$OUT" "— уже включён и работает"'
    init_in "$J"
    same "0 1 true no" "$CODE $(orca_calls edit) $(auto "$jname" '.[0].enabled') $(has "$jmark")" \
        "… jq working again: the next init enables it and drops the mark ($(said))"
    PROJECTS_DONE+=("$J")
done

# An Orca whose answer to the create has no updatedAt: nothing could prove later that the automation is untouched —
# init creates it disabled without a mark and leaves enabling it to the owner, with the command.
V="$T/shop-v"
fresh_project "$V" acme/shop-v
touch "$FAKE/orca-create-no-updated"
init_in "$V"
rm "$FAKE/orca-create-no-updated"
# shellcheck disable=SC2034 # read by the eval in check
A_V="$(auto "shop-v: очередь агентов" '.[0].id')"
same "0 false no" "$CODE $(auto "shop-v: очередь агентов" '.[0].enabled') $(has "$(mark_of shop-v)")" \
    "Orca answers the create without updatedAt: created disabled, no mark, exit 0 ($(said))"
check "… the command named, also in «Дальше вручную» instead of the repeated init" \
    eval 'contains "$OUT" "init её не включит (Orca не вернула её id или время изменения) — после записи итога: orca automations edit $A_V --enabled --json" && contains "$OUT" "  5. после записи итога — orca automations edit $A_V --enabled --json" && ! contains "$OUT" "agent-queue init ещё раз"'
mkdir -p "$V/docker"
cp "$KIT_ROOT/reference/test-result.sh" "$V/docker/test-result.sh"
init_in "$V"
same "0 0 false" "$CODE $(orca_calls edit) $(auto "shop-v: очередь агентов" '.[0].enabled')" \
    "… the recorder there: init does not enable it ($(said))"

# A mark that cannot be written: exit 1, the automation created disabled, its enable command named.
W="$T/shop-w"
fresh_project "$W" acme/shop-w
mkdir -p "$(mark_of shop-w).tmp"
init_in "$W"
rmdir "$(mark_of shop-w).tmp"
A_W="$(auto "shop-w: очередь агентов" '.[0].id')"
same "1 false no" "$CODE $(auto "shop-w: очередь агентов" '.[0].enabled') $(has "$(mark_of shop-w)")" \
    "the mark cannot be written: exit 1, the automation created disabled, no mark ($(said))"
check "… named with the command that enables it" \
    contains "$OUT" "«shop-w: очередь агентов» — создана выключенной: нет записи итога тестов docker/test-result.sh; init её не включит (не записана отметка ~/.cache/agent-queue-kit/shop-w/automation-disabled-by-init) — после записи итога: orca automations edit $A_W --enabled --json"

# Orca stores an automation's name trimmed (JavaScript's trim(): blanks, no-break spaces… at its ends — tabs and line
# breaks the config refuses anyway; a name of nothing else becomes «Untitled automation»). automation.name with such
# characters at its ends is never created — init would not find it by that name and would create one more on every run
# —: exit 1 with the reason, the driver's automation and the timer done all the same; a repeat the same, never a second
# automation, none enabled by mistake.
for i in 0 1 2 3; do
    E="$T/shop-e$i"
    fresh_project "$E" "acme/shop-e$i"
    mkdir -p "$E/.agent-queue" "$E/docker"
    jq -n --argjson i "$i" '{version: 1, project: "shop-e\($i)", repo: "acme/shop-e\($i)", base_branch: "master",
        tests: {full: "make test"}, data_rule: "No real data.",
        automation: {name: (["shop-e\($i): очередь ", "  shop-e\($i): очередь", "shop-e\($i): очередь\u00a0", "   "][$i]),
            trigger: "*/5 * * * *"}}' >"$E/.agent-queue/config.json"
    cp "$KIT_ROOT/reference/test-result.sh" "$E/docker/test-result.sh"
    # shellcheck disable=SC2034 # read by the eval in check
    ename="$(jq -r .automation.name "$E/.agent-queue/config.json")"
    init_in "$E"
    first="$CODE $(orca_calls create)"
    check "automation.name $(jq -c .automation.name "$E/.agent-queue/config.json"): named with the reason, the timer done ($(said))" \
        eval 'contains "$OUT" "«$ename» — не создана: в имени пробелы по краям — Orca их обрезает" && contains "$OUT" "«shop-e$i: автопилот» — создана, включена" && contains "$OUT" "сторож     agent-queue-watchdog@"'
    init_in "$E"
    same "1 1 1 0 0 1" \
        "$first $CODE $(orca_calls create) $(jq --arg p "shop-e$i: очередь" '[.result.automations[] | select((.name | contains($p)) or .name == "Untitled automation")] | length' "$FAKE/automations.json") $(auto "shop-e$i: автопилот" length)" \
        "… init twice: exit 1 and only the driver's create, then exit 1 and none; no coordinators' automation in Orca, the driver once ($(said))"
    PROJECTS_DONE+=("$E")
done

# systemd: a user manager that cannot be reached, and units that are not installed.
S="$T/shop-s"
fresh_project "$S" acme/shop-s
touch "$FAKE/systemctl-down"
init_in "$S"
same "1 2" "$CODE $(orca_calls create)" "systemctl --user not working: exit 1, the automations created all the same ($(said))"
check "… the timer named as not enabled, with systemctl's message" \
    contains "$OUT" "сторож     agent-queue-watchdog@$(systemd-escape --path "$S").timer — не включён: systemctl --user enable --now не прошёл (Failed to connect to bus: No medium found)"
rm "$FAKE/systemctl-down"
mkdir -p "$T/units.away"
mv "$HOME/.config/systemd/user/agent-queue-watchdog@.service" "$HOME/.config/systemd/user/agent-queue-watchdog@.timer" "$T/units.away/"
init_in "$S"
same "1 0" "$CODE $(enables)" "the watchdog units not installed: exit 1, nothing enabled ($(said))"
check "… names agent-queue install" contains "$OUT" "сторож     не включён: юнитов сторожа нет в ~/.config/systemd/user — agent-queue install, затем agent-queue init ещё раз"
mv "$T/units.away"/* "$HOME/.config/systemd/user/"
init_in "$S"
same "0 1" "$CODE $(lines "$FAKE/systemctl.calls" "$(timer_args "$S")")" "the units back: a repeated init enables the timer, exit 0"

# No Orca CLI (Orca never started): nothing run but the shim — a bare `orca` on PATH is GNOME's screen reader.
mv "$SHIM" "$T/shim.away"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$FAKE/bare-orca"\n' >"$T/bin/orca"
chmod +x "$T/bin/orca"
init_in "$S"
same "1 no" "$CODE $([ -e "$FAKE/bare-orca" ] && echo yes || echo no)" "no Orca CLI: exit 1, and a bare orca on PATH is never run ($(said))"
check "… named, with what to do" \
    contains "$OUT" "orca       автоматизации «shop-s: очередь агентов» и «shop-s: автопилот» не созданы и не проверены: нет CLI Orca ~/.config/orca/linux-orca-cli-shim/orca — установите и запустите приложение Orca, затем повторите agent-queue init"
rm "$T/bin/orca"
mv "$T/shim.away" "$SHIM"

# A path and an automation name with blanks, quotes, $ and a backslash: one argument each, nothing expanded; the command
# `autopilot automation` prints is, read by a shell, exactly what init ran.
Q="$T/it's a \"q\" \$HOME \\ shop"
fresh_project "$Q" acme/quoted-shop
QNAME="it's \"q\" \$HOME \\ shop: очередь"
mkdir -p "$Q/.agent-queue" "$Q/docker"
jq -n --arg name "$QNAME" '{version: 1, project: "quoted-shop", repo: "acme/quoted-shop", base_branch: "master",
    tests: {full: "make test"}, data_rule: "No real data.", automation: {name: $name, trigger: "*/5 * * * *"}}' >"$Q/.agent-queue/config.json"
cp "$KIT_ROOT/reference/test-result.sh" "$Q/docker/test-result.sh"
init_in "$Q"
same "0 1 1 2" "$CODE $(creates "$(coord_args "$QNAME" "*/5 * * * *" "$Q" enabled)") $(creates "$(driver_args quoted-shop "$Q")") $(orca_calls create)" \
    "blanks, quotes, \$ and \\ in the path and the name: each one argument — the coordinators' enabled, the recorder being there ($(said))"
same 1 "$(lines "$FAKE/systemctl.calls" "$(timer_args "$Q")")" "… the timer's unit one argument"
OUT="$(cd "$Q" && "$AQI" autopilot automation)"
# shellcheck disable=SC2329 # orca is called by the printed command
printed="$(orca() { printf '%q ' "$@"; }; eval "$OUT")"
same "$(driver_args quoted-shop "$Q")" "$printed" "autopilot automation prints, as a shell command, exactly what init ran"
# The projects of this section leave the projects file: the checks below go over every project in it.
for p in "$P" "$R" "$H" "$D" "$F" "$G" "$K" "$M1" "$M2" "$HN" "${PROJECTS_DONE[@]}" "$V" "$W" "$S" "$Q"; do
    grep -vxF -- "$p" "$PROJECTS" >"$PROJECTS.tmp" || true
    mv "$PROJECTS.tmp" "$PROJECTS"
done

echo "# doctor"
cd "$N"
"$AQI" rules >/dev/null
printf 'scripts:\n  setup: |\n    make bootstrap\n  archive: |\n    make drop\n' >orca.yaml
# local_origin <command...>: the command with origin of new-shop at its local bare repository (it names GitHub otherwise).
local_origin() {
    local status=0
    git -C "$N" remote set-url origin "$N.origin.git"
    "$@" || status=$?
    git -C "$N" remote set-url origin "git@github.com:acme/new-shop.git"
    return "$status"
}
git add orca.yaml && git commit -qm "orca.yaml" && local_origin git push -q origin master
jq -n --arg main "$N" --arg pre '"$HOME/.local/bin/agent-queue" has-work' --arg prompt "$PROMPT_COORD" '{ok: true, result: {automations: [{name: "new-shop: очередь агентов",
    enabled: true, rrule: "*/5 * * * *", precheck: {command: $pre}, workspaceMode: "existing", reuseSession: false,
    runContext: {path: $main}, agentId: "claude", prompt: $prompt}]}}' >"$FAKE/automations.json"
printf 'agent-queue-watchdog@%s.timer\n' "$(systemd-escape --path "$N")" >"$FAKE/active-units"
mkdir -p "$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)"
echo '{"version": 2}' >"$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)/run.json"
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor without the test recorder: «!!», exit 4" eval '[ "$CODE" = 4 ] && contains "$OUT" "!!   запись итога тестов: нет docker/test-result.sh"'
mkdir -p docker
cp "$KIT_ROOT/reference/test-result.sh" docker/test-result.sh
# The config init wrote has no worktree_setup: init never guesses the setup command; doctor and the starting session
# name the missing key (the owner's answer of 30.11.2026: the key is required).
check "init's config has no key worktree_setup" eval '[ "$(jq -r "has(\"worktree_setup\")" .agent-queue/config.json)" = false ]'
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor without worktree_setup: exit 4, «!!» naming the key and what to add (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && grep -qxF "  !!   подготовка worktree задачи: в .agent-queue/config.json нет ключа worktree_setup — добавьте {\"run\": \"<команда подготовки>\"} или null (подготовка не нужна), закоммитьте и запушьте; без него сессия запуска задач не берёт" <<<"$OUT"'
CODE=0
# shellcheck disable=SC2034 # read by the check below (eval)
SAID="$("$AQI" worktree-setup --check 2>&1)" || CODE=$?
check "… and so does the starting session's worktree-setup --check: exit 4 ($CODE)" eval '[ "$CODE" = 4 ] && contains "$SAID" "no key worktree_setup"'
# The owner adds the key (the doctor reads the config of the main checkout as it is).
jq '.worktree_setup = {run: "make bootstrap"}' .agent-queue/config.json >"$T/config.tmp" && mv "$T/config.tmp" .agent-queue/config.json
: >"$FAKE/orca.calls"
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor on a healthy project: exit 0, no «!!» (exit $CODE)" eval '[ "$CODE" = 0 ] && ! grep -q "!!" <<<"$OUT"'
check "doctor asked Orca for no setting of the setup (no repo show)" not grep -q "repo show" "$FAKE/orca.calls"
echo '{"version": 3}' >"$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)/run3.json"
touch -d '+30 seconds' "$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)/run3.json"
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor takes a last result file of format 3 (exit $CODE)" eval '[ "$CODE" = 0 ] && contains "$OUT" "— версия 3"'
same 11 "$(grep -c '^  ок' <<<"$OUT")" "doctor: eleven checks ok (kit, machine, gh, config, rule, orca.yaml's archive, the setup of a task's worktree, automation, watchdog, test results, recorder)"
check "doctor: the setup of a task's worktree — the key worktree_setup of the config, its command shown (#54, the owner's answer of 30.11.2026)" \
    grep -qxF "  ок   подготовка worktree задачи: worktree_setup.run — make bootstrap (её запускает агент задачи: agent-queue worktree-setup)" <<<"$OUT"
check "doctor: orca.yaml checked for its archive hook only" grep -qxF "  ок   orca.yaml: archive (его запускает Orca при удалении worktree задачи)" <<<"$OUT"
check "doctor no longer asks for the line setupAgentStartupPolicy (the fallback «б» of 30.11.2026)" not grep -q "setupAgentStartupPolicy" <<<"$OUT"
check "doctor: the machine line — nothing missing" \
    grep -qxF "  ок   машина: инструменты команд, вход gh, codex, claude и Orca на месте" <<<"$OUT"
same "  --   автопилот: нет открытой задачи «MVP»" "$(grep -E 'автопилот|автоматизация драйвера' <<<"$OUT")" \
    "doctor: a project without an open MVP issue — one «--» line of the autopilot, no «!!» of it"
CODE=0
OUT="$(GH_REPO=evil/other "$AQI" doctor 2>&1)" || CODE=$?
check "doctor with GH_REPO pointing elsewhere: still healthy, the repository from origin (exit $CODE)" [ "$CODE" = 0 ]
check "doctor: the kit line names the command and both skills" \
    grep -q "^  ок   кит: активна версия [0-9a-f]\{12\}, команда и навыки agent-queue agent-queue-start установлены$" <<<"$OUT"

echo "# an automation of an earlier kit version (#54): doctor names it and the command; update-automations updates it, never its switch"
U="$T/shop-u"
fresh_project "$U" acme/shop-u
mkdir -p "$U/docker"
cp "$KIT_ROOT/reference/test-result.sh" "$U/docker/test-result.sh"
init_in "$U"
COORD_U="$(auto "shop-u: очередь агентов" '.[0].id')" DRIVER_U="$(auto "shop-u: автопилот" '.[0].id')"
same "true true" "$(auto "shop-u: очередь агентов" '.[0].enabled') $(auto "shop-u: автопилот" '.[0].enabled')" "setup: init made both automations, enabled"
# The coordinators' automation as a kit version before v10 made it, and disabled by the owner; the driver's with
# another schedule, enabled.
jq --arg id "$COORD_U" --arg old "$PROMPT_OLD" --arg d "$DRIVER_U" '.result.automations |= map(if .id == $id then .prompt = $old | .enabled = false
    elif .id == $d then .rrule = "*/10 * * * *" else . end)' "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
BEFORE_U="$(jq -c --arg id "$COORD_U" '.result.automations[] | select(.id == $id) | del(.prompt, .updatedAt)' "$FAKE/automations.json")"
CODE=0
OUT="$(cd "$U" && "$AQI" doctor 2>&1)" || CODE=$?
check "doctor names the automation with the prompt of an earlier version and the command that updates it (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && grep -qxF "  !!   автоматизация «shop-u: очередь агентов»: выключена; промпт прежней версии кита (координатор с исполнителем и ревьюером) — обновить: (cd '"'"'$U'"'"' && agent-queue update-automations)" <<<"$OUT"'
update_in() {
    : >"$FAKE/orca.calls"
    CODE=0
    OUT="$(cd "$1" && "$AQI" update-automations 2>&1)" || CODE=$?
}
update_in "$U"
same 0 "$CODE" "update-automations: exit 0 ($OUT)"
same "2 0" "$(orca_calls edit) $(grep -c -- '--enabled\|--disabled' "$FAKE/orca.calls" || true)" \
    "update-automations: one edit per automation that differs, never --enabled or --disabled"
same "$PROMPT_COORD false" "$(auto "shop-u: очередь агентов" '.[0].prompt') $(auto "shop-u: очередь агентов" '.[0].enabled')" \
    "… the agents' automation has the prompt of the template now, and is still disabled as the owner left it"
same "*/30 * * * * true" "$(auto "shop-u: автопилот" '.[0].rrule') $(auto "shop-u: автопилот" '.[0].enabled')" \
    "… the driver's has the template's schedule, and is still enabled"
same "$BEFORE_U" "$(jq -c --arg id "$COORD_U" '.result.automations[] | select(.id == $id) | del(.prompt, .updatedAt)' "$FAKE/automations.json")" \
    "… the agents' automation otherwise as it was: its id, name, schedule, precheck, workspace and switch"
check "update-automations names what it changed and that the switch stayed" \
    eval 'contains "$OUT" "orca       «shop-u: очередь агентов» — обновлена по шаблону (было: промпт прежней версии кита (координатор с исполнителем и ревьюером)); выключена, как и была" && contains "$OUT" "orca       «shop-u: автопилот» — обновлена по шаблону (было: расписание */10 * * * *, в шаблоне */30 * * * *); включена, как и была"'
CODE=0
OUT="$(cd "$U" && "$AQI" doctor 2>&1)" || CODE=$?
check "doctor after the update: the agents' automation only «выключена», no update command (exit $CODE)" \
    eval 'grep -qxF "  !!   автоматизация «shop-u: очередь агентов»: выключена" <<<"$OUT"'
update_in "$U"
check "update-automations again: nothing to do, no edit (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(orca_calls edit)" = 0 ] && contains "$OUT" "«shop-u: очередь агентов» — уже по шаблону (выключена)" && contains "$OUT" "«shop-u: автопилот» — уже по шаблону (включена)"'
# An enabled one stays enabled; a failing edit is named, exit 1; a missing one is init's.
jq --arg id "$COORD_U" --arg old "$PROMPT_OLD" '.result.automations |= map(if .id == $id then .prompt = $old | .enabled = true else . end)' \
    "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
echo "Orca is busy" >"$FAKE/orca-edit-fail"
update_in "$U"
rm "$FAKE/orca-edit-fail"
check "update-automations with a failing edit: exit 1, named, the automation unchanged (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "«shop-u: очередь агентов» — не обновлена: Orca is busy" && [ "$(auto "shop-u: очередь агентов" ".[0].prompt")" = "$PROMPT_OLD" ]'
update_in "$U"
same "0 $PROMPT_COORD true" "$CODE $(auto "shop-u: очередь агентов" '.[0].prompt') $(auto "shop-u: очередь агентов" '.[0].enabled')" \
    "update-automations of an enabled one: the new prompt, still enabled"
jq --arg d "$DRIVER_U" '.result.automations |= map(select(.id != $d))' "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
update_in "$U"
check "update-automations without the driver's automation: exit 1, init named, nothing created (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "«shop-u: автопилот» — нет в Orca: её создаёт agent-queue init" && [ "$(orca_calls create)" = 0 ]'
touch "$FAKE/orca-down"
update_in "$U"
rm "$FAKE/orca-down"
check "update-automations with Orca down: exit 1, nothing edited (exit $CODE)" eval '[ "$CODE" = 1 ] && [ "$(orca_calls edit)" = 0 ]'
CODE=0
(cd "$U" && "$AQI" update-automations extra) >/dev/null 2>&1 || CODE=$?
same 1 "$CODE" "update-automations with an argument: the usage, exit 1"
# Review round 1 of #54, finding 11: a jq that fails while the arguments of the edit are read (here the one of the
# fresh session) is an error — exit 1 and no edit, never an edit without --fresh-session.
jq --arg id "$COORD_U" --arg old "$PROMPT_OLD" '.result.automations |= map(if .id == $id then .prompt = $old else . end)' \
    "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
printf '%s' '-r .fresh' >"$FAKE/jq-fail"
: >"$FAKE/orca.calls"
CODE=0
OUT="$(cd "$U" && PATH="$T/jqfail:$PATH" "$AQI" update-automations 2>&1)" || CODE=$?
rm -f "$FAKE/jq-fail"
check "update-automations with jq failing on the template's fresh session: exit 1, no edit, the automation unchanged (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ "$(orca_calls edit)" = 0 ] && [ "$(auto "shop-u: очередь агентов" ".[0].prompt")" = "$PROMPT_OLD" ] && contains "$OUT" "Cannot read the template"'
update_in "$U"
# Another agent, or an agent or a prompt Orca does not show: never «like the template» (review 1 of #54).
jq --arg main "$U" --arg prompt "$PROMPT_COORD" '.result.automations += [{id: "auto-driver-u", name: "shop-u: автопилот", rrule: "*/30 * * * *",
    precheck: {command: "\"$HOME/.local/bin/agent-queue\" autopilot has-work", timeoutSeconds: 60}, agentId: "claude",
    prompt: "Ты драйвер автопилота MVP этого проекта. Прочитай ~/.claude/skills/agent-queue/references/autopilot-driver.md навыка agent-queue и сделай по нему один проход драйвера; шагов координатора из SKILL.md не выполняй.",
    runContext: {kind: "workspace-run", path: $main}, workspaceMode: "existing", workspaceId: "repo-1::\($main)", reuseSession: false, enabled: true}]
    | .result.automations |= map(if .name == "shop-u: очередь агентов" then .agentId = "codex" | .prompt = $prompt | .enabled = false else . end)' \
    "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
CODE=0
OUT="$(cd "$U" && "$AQI" doctor 2>&1)" || CODE=$?
check "doctor: the agents' automation with another agent (codex), the template's prompt otherwise — named, with the command (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && grep -qF "  !!   автоматизация «shop-u: очередь агентов»: выключена; агент codex, в шаблоне claude — обновить:" <<<"$OUT"'
update_in "$U"
same "0 claude false" "$CODE $(auto "shop-u: очередь агентов" '.[0].agentId') $(auto "shop-u: очередь агентов" '.[0].enabled')" \
    "update-automations: the agent brought back to claude, the automation still disabled ($OUT)"
check "… the edit named the agent of the template" grep -qF -- "--provider claude" "$FAKE/orca.calls"
jq '.result.automations |= map(if .name == "shop-u: очередь агентов" then del(.prompt) else . end)' "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
CODE=0
OUT="$(cd "$U" && "$AQI" doctor 2>&1)" || CODE=$?
check "doctor: an automation whose prompt Orca does not show is not taken for one like the template (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && grep -qF "промпт не показан Orca (не проверен)" <<<"$OUT"'
update_in "$U"
same "0 $PROMPT_COORD" "$CODE $(auto "shop-u: очередь агентов" '.[0].prompt')" "update-automations writes the prompt Orca did not show, and confirms it"
jq '.result.automations |= map(if .name == "shop-u: очередь агентов" then del(.agentId) else . end)' "$FAKE/automations.json" >"$FAKE/a.tmp"
mv "$FAKE/a.tmp" "$FAKE/automations.json"
OUT="$(cd "$U" && "$AQI" doctor 2>&1)" || true
check "doctor: an automation whose agent Orca does not show is not taken for one like the template" grep -qF "агент не показан Orca (не проверен)" <<<"$OUT"

echo "# the start skill: doctor names a missing or wrong link, install puts it back, a non-link is refused"
START="$HOME/.claude/skills/agent-queue-start"
rm "$START"
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor without the link of agent-queue-start: exit 4, «!!» naming that skill only (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && grep -q "^  !!   кит: .* не на месте: навык agent-queue-start — agent-queue install$" <<<"$OUT"'
ln -s "$KH/$SHA2/skill/agent-queue-start" "$START"
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor with the link to a version past current: exit 4, «!!» naming it (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && grep -q "^  !!   кит: .* не на месте: навык agent-queue-start — agent-queue install$" <<<"$OUT"'
out="$("$AQI" install)"
check "install points it through current again and says so" \
    eval '[ "$(readlink "$START")" = "$KH/current/skill/agent-queue-start" ] && contains "$out" "поставлено ~/.claude/skills/agent-queue-start → ~/.local/share/agent-queue-kit/current/skill/agent-queue-start"'
CODE=0
"$AQI" doctor >/dev/null 2>&1 || CODE=$?
same 0 "$CODE" "doctor after install: healthy again"
rm "$START"
mkdir "$START"
printf '# a skill of the owner\n' >"$START/SKILL.md"
CODE=0
"$AQI" install >/dev/null 2>"$T/err" || CODE=$?
check "install with a directory at ~/.claude/skills/agent-queue-start: exit 1, not overwritten (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && grep -q "agent-queue-start exists and is not a link" "$T/err" && [ "$(cat "$START/SKILL.md")" = "# a skill of the owner" ]'
before_switch="$(current)"
activate --rollback
same "4 refused install $before_switch" "$CODE $(f .outcome) $(f .check) $(current)" \
    "bin/activate refuses before the switch while that directory is there: install would refuse it"
check "the refusal names the path ($(f .reason))" contains "$(f .reason)" "agent-queue-start exists and is not a link"
rm -r "$START"
"$AQI" install >/dev/null
jq '.result.automations[0].enabled = false | .result.automations[0].precheck.command = "bash .ai/skills/implement-review/queue.sh has-work"' \
    "$FAKE/automations.json" >"$FAKE/a.tmp" && mv "$FAKE/a.tmp" "$FAKE/automations.json"
: >"$FAKE/active-units"
mkdir -p .ai/skills/implement-review
printf '#!/usr/bin/env bash\nexec "$HOME/.local/bin/agent-queue" "$@"\n' >.ai/skills/implement-review/queue.sh
echo '{"version": 1}' >"$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)/run2.json"
touch -d '+1 minute' "$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)/run2.json"
sed -i 's/Codex reviews/Codex reviews twice/' CLAUDE.md
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor on a broken project: exit 4" [ "$CODE" = 4 ]
for what in "выключена" "проверка «bash .ai/skills/implement-review/queue.sh has-work»" "сторож: таймер" "не версии 2" "прослойка" "правило входа отличается: CLAUDE.md"; do
    check "doctor names «$what»" contains "$OUT" "$what"
done
# The setup of a task's worktree (#54, the owner's answer of 30.11.2026): the key worktree_setup of the config — doctor
# shows it as the starting session's worktree-setup --check reads it; orca.yaml is checked for its archive hook only.
cp .agent-queue/config.json "$T/config.n"
jq '.worktree_setup = null' "$T/config.n" >.agent-queue/config.json
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: worktree_setup null — «ок», no setup needed" grep -qxF "  ок   подготовка worktree задачи: worktree_setup null — не нужна" <<<"$OUT"
jq '.worktree_setup = {run: "make deps\ncp .env.example .env"}' "$T/config.n" >.agent-queue/config.json
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: a command of several lines — its first line and «…»" \
    grep -qxF "  ок   подготовка worktree задачи: worktree_setup.run — make deps … (её запускает агент задачи: agent-queue worktree-setup)" <<<"$OUT"
jq '.worktree_setup = "make deps"' "$T/config.n" >.agent-queue/config.json
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: worktree_setup of a wrong shape — the config is not read, «!!» naming the key" contains "$OUT" "!!   .agent-queue/config.json не разобран: worktree_setup: an object"
jq 'del(.worktree_setup)' "$T/config.n" >.agent-queue/config.json
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: no key — «!!», as on a project init just set up" contains "$OUT" "!!   подготовка worktree задачи: в .agent-queue/config.json нет ключа worktree_setup"
cp "$T/config.n" .agent-queue/config.json
printf 'scripts:\n  setup: "make bootstrap"\n  archive: |\n    make drop\n' >orca.yaml
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: orca.yaml's setup is not the kit's — a setup Orca's own reader might refuse changes nothing: «ок» for orca.yaml and the setup" \
    eval 'grep -qxF "  ок   orca.yaml: archive (его запускает Orca при удалении worktree задачи)" <<<"$OUT" && grep -qF "  ок   подготовка worktree задачи: worktree_setup.run — make bootstrap" <<<"$OUT"'
printf 'scripts:\n  archive: |\n    make drop\n' >orca.yaml
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: an orca.yaml without a setup of its own — «ок»: the kit needs only its archive hook" grep -qxF "  ок   orca.yaml: archive (его запускает Orca при удалении worktree задачи)" <<<"$OUT"
printf 'scripts:\n  nested:\n    setup: x\n    archive: y\nother:\n  archive: z\n' >orca.yaml
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: archive outside scripts does not count" contains "$OUT" "!!   orca.yaml: нет scripts.archive"
printf 'scripts:\n  setup: make\n  archive: # TODO\nother: x\n' >orca.yaml
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: a comment-only archive hook does not count" contains "$OUT" "!!   orca.yaml: нет scripts.archive"
printf 'scripts:\n  setup: make\n  archive: ~ \n' >orca.yaml
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: a null archive hook does not count" contains "$OUT" "!!   orca.yaml: нет scripts.archive"
git checkout -q -- orca.yaml
chmod 000 "$PROJECTS"
CODE=0
"$AQI" doctor --all >/dev/null 2>&1 || CODE=$?
chmod 644 "$PROJECTS"
same 1 "$CODE" "doctor --all with a projects file it cannot read: an error, not «nothing to check»"
mkdir -p "$B/.ai/skills/implement-review"
echo "old" >"$B/.ai/skills/implement-review/queue.sh"
OUT="$("$AQI" doctor --all 2>&1)" || true
check "doctor --all: every project of the list, one still on its own copy shown as such" \
    eval 'contains "$OUT" "shop-a  $A" && contains "$OUT" "old-b  $B" && contains "$OUT" "ещё на своей копии" && contains "$OUT" "new-shop  $N"'
printf '%s\n' "$B" >"$T/only-old"
mv "$KH/current/skill/agent-queue/SKILL.md" "$T/SKILL.md.away"
CODE=0
OUT="$(AGENT_QUEUE_PROJECTS="$T/only-old" "$AQI" doctor --all 2>&1)" || CODE=$?
mv "$T/SKILL.md.away" "$KH/current/skill/agent-queue/SKILL.md"
check "doctor --all with only a project on its own copy still checks the kit: a skill without SKILL.md is «!!» (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && contains "$OUT" "!!   кит" && contains "$OUT" "ещё на своей копии"'

echo "# install and doctor: what the machine lacks"
REAL_TOOLS=(bash env readlink dirname basename mkdir ln mv cp cmp rm cat sed tr grep sort head tail cut paste wc uniq realpath
    mktemp date find chmod touch sleep tee xargs awk git jq timeout flock tar)
# machine <dir> [<tool>...]: a PATH of its own — links to the real tools above and to the fakes, the named ones left out —
# so that a tool left out is missing for real.
machine() {
    local dir="$1" tool
    shift
    rm -rf "$dir"
    mkdir -p "$dir"
    for tool in "${REAL_TOOLS[@]}"; do ln -s "$(command -v "$tool")" "$dir/$tool"; done
    for tool in gh systemctl systemd-escape codex claude orca-ide notify-send; do ln -s "$T/bin/$tool" "$dir/$tool"; done
    for tool in "$@"; do rm -f "$dir/$tool"; done
}
machine "$T/m"
CODE=0
OUT="$(PATH="$T/m" "$AQI" install 2>&1)" || CODE=$?
same "0 Не хватает: ничего — инструменты команд, вход gh, codex, claude и Orca на месте" "$CODE $(tail -n 1 <<<"$OUT")" \
    "install on a machine with everything: exit 0, one line saying nothing is missing"
machine "$T/m" notify-send claude
touch "$FAKE/gh-auth-fail" "$FAKE/orca-down"
CODE=0
OUT="$(PATH="$T/m" "$AQI" install 2>&1)" || CODE=$?
MISSING="$(sed -n '/^Не хватает:$/,$p' <<<"$OUT")"
same "0 5" "$CODE $(wc -l <<<"$MISSING")" "install on a machine that lacks four things: exit 0 all the same, «Не хватает:» and four lines ($MISSING)"
for want in "  notify-send — нет в PATH, нужен для: сторож (agent-queue watchdog)" \
    "  claude — нет в PATH, нужен для: агенты задач очереди (их запускает Orca)" \
    "  gh auth status — gh не вошёл в GitHub (или GitHub не ответил): gh auth login" \
    "  Orca — недоступна (orca status): запустите приложение Orca"; do
    check "install names «${want#  }»" grep -qxF -- "$want" <<<"$MISSING"
done
CODE=0
OUT="$(PATH="$T/m" "$AQI" doctor 2>&1)" || CODE=$?
check "doctor on that machine: exit 4, the same four as «!!» lines (exit $CODE)" \
    eval '[ "$CODE" = 4 ] && [ "$(grep -c "^  !!   машина: " <<<"$OUT")" = 4 ] && grep -qxF "  !!   машина: notify-send — нет в PATH, нужен для: сторож (agent-queue watchdog)" <<<"$OUT" && grep -qxF "  !!   машина: Orca — недоступна (orca status): запустите приложение Orca" <<<"$OUT"'
OUT="$(PATH="$T/m" "$AQI" doctor --all 2>&1)" || true
same 4 "$(grep -c "^  !!   машина: " <<<"$OUT")" "doctor --all: the machine once, whatever the projects ($(grep -c "^[^ ].*  /" <<<"$OUT") of them)"
rm "$FAKE/gh-auth-fail" "$FAKE/orca-down"
mv "$SHIM" "$T/shim.away"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$FAKE/bare-orca"\n' >"$T/m/orca"
chmod +x "$T/m/orca"
OUT="$(PATH="$T/m" "$AQI" install 2>&1)" || true
check "install without the Orca CLI: names it, and a bare orca on PATH is never run" \
    eval 'grep -qxF "  Orca — нет CLI Orca ~/.config/orca/linux-orca-cli-shim/orca: установите и запустите приложение Orca" <<<"$OUT" && [ ! -e "$FAKE/bare-orca" ]'
mv "$T/shim.away" "$SHIM"
# The Orca CLI of the review commands given as a path (ORCA_CLI_COMMAND, as in an Orca terminal) where there is none:
# named as that file, for the commands that need it — never as a tool missing from PATH.
OUT="$(PATH="$T/m" ORCA_CLI_COMMAND="$T/no-orca/orca" "$AQI" install 2>&1)" || true
check "install with ORCA_CLI_COMMAND naming a file that is not there: «$T/no-orca/orca — нет такого исполняемого файла», for review-app and review-doc --pages and --dir" \
    grep -qxF "  $T/no-orca/orca — нет такого исполняемого файла, нужен для: review-app, review-doc --pages и --dir" <<<"$OUT"
# The same at a path with a space — one tool from end to end, never split into words: an executable there is found, a
# missing one is named once, whole.
mkdir -p "$T/orca cli"
printf '#!/usr/bin/env bash\nexit 0\n' >"$T/orca cli/orca"
chmod +x "$T/orca cli/orca"
machine "$T/full"
CODE=0
OUT="$(PATH="$T/full" ORCA_CLI_COMMAND="$T/orca cli/orca" "$AQI" install 2>&1)" || CODE=$?
same "0 Не хватает: ничего — инструменты команд, вход gh, codex, claude и Orca на месте" "$CODE $(tail -n 1 <<<"$OUT")" \
    "install, ORCA_CLI_COMMAND an executable at a path with a space: nothing missing"
OUT="$(PATH="$T/full" ORCA_CLI_COMMAND="$T/orca cli/orca" "$AQI" doctor 2>&1)" || true
check "doctor, the same: no «машина» line ($(grep "^  !!   машина: " <<<"$OUT" | paste -sd '|' -))" \
    not grep -q "^  !!   машина: " <<<"$OUT"
OUT="$(PATH="$T/full" ORCA_CLI_COMMAND="$T/no orca/orca" "$AQI" install 2>&1)" || true
same "$(printf 'Не хватает:\n  %s — нет такого исполняемого файла, нужен для: review-app, review-doc --pages и --dir' "$T/no orca/orca")" \
    "$(sed -n '/^Не хватает:$/,$p' <<<"$OUT")" "install, ORCA_CLI_COMMAND a missing path with a space: one line, the whole path"
OUT="$(PATH="$T/full" ORCA_CLI_COMMAND="$T/no orca/orca" "$AQI" doctor 2>&1)" || true
same "  !!   машина: $T/no orca/orca — нет такого исполняемого файла, нужен для: review-app, review-doc --pages и --dir" \
    "$(grep "^  !!   машина: " <<<"$OUT")" "doctor, the same: one «машина» line, the whole path"

echo "# the tools of each command: one list, which the commands check and install names"
# On a machine with git and jq only of those tools, install names the others; with only bash, readlink and dirname every
# command stops at its tool check and names its whole list.
machine "$T/bare" gh flock tar timeout notify-send codex claude orca-ide
OUT="$(PATH="$T/bare" "$AQI" install 2>&1)" || true
REPORTED="$(sed -n 's/^  \([^ ]*\) — нет в PATH, нужен для: .*/\1/p' <<<"$OUT" | { grep -vx claude || true; } | sort -u)"
mkdir -p "$T/none"
for tool in bash readlink dirname; do ln -s "$(command -v "$tool")" "$T/none/$tool"; done
mapfile -t COMMANDS < <(sed -n '/^case "\$COMMAND" in$/,/^esac$/p' "$AQI" | sed -z 's/\\\n */ /g' \
    | sed -nE 's/^    ([^ ][^)]*)\).*$/\1/p' | tr '|' '\n' | tr -d " '" | sed '/^$/d' | grep -vxE 'help|-h|--help|\*')
NEEDED=""
read_lists=0
for cmd in "${COMMANDS[@]}" "review-doc --pages $T"; do
    read -ra args <<<"$cmd"
    [ "$cmd" != watchdog ] || args+=("$N")
    err="$(cd "$T" && PATH="$T/none" bash "$AQI" "${args[@]}" 2>&1 >/dev/null)" || true
    tools="$(sed -n 's/.*(this command needs: \(.*\))\.$/\1/p' <<<"$err")"
    [ -n "$tools" ] || continue
    read_lists=$((read_lists + 1))
    NEEDED+="$(tr ' ' '\n' <<<"$tools")"$'\n'
done
NEEDED="$(sed '/^$/d' <<<"$NEEDED" | { grep -vxE 'git|jq' || true; } | sort -u)"
check "the tool lists of $read_lists commands read (each but version, review-doc twice)" [ "$read_lists" -ge "${#COMMANDS[@]}" ]
same "$NEEDED" "$REPORTED" "install names exactly the tools the commands check (git and jq there)"

echo "# enqueue --kit"
KQ="$T/agent-queue-kit"
new_project "$KQ" '{"version": 1, "project": "agent-queue-kit", "repo": "acme/agent-queue-kit", "tests": {"full": "tests/full.sh"},
    "data_rule": "No real data.", "automation": {"name": "agent-queue-kit: очередь агентов", "trigger": "*/5 * * * *"}}'
mkdir -p "$T/elsewhere"
printf 'Запрос пользователя\n' >"$T/elsewhere/body.md"
CODE=0
(cd "$T/elsewhere" && "$AQI" enqueue --kit "Задача кита" body.md) >"$T/out" 2>"$T/err" || CODE=$?
check "enqueue --kit while the kit is not in the projects file: exit 1, says so, nothing created" \
    eval '[ "$CODE" = 1 ] && grep -q "the kit.s own queue is not connected" "$T/err" && [ ! -e "$FAKE/created-repo" ]'
# A worktree of another project, on a branch whose config names agent-queue-kit: its main checkout is that other project.
git -C "$N" worktree add -q "$T/new-shop-kit-wt" -b fake-kit
mkdir -p "$T/new-shop-kit-wt/.agent-queue"
jq '.project = "agent-queue-kit" | .repo = "acme/agent-queue-kit"' "$N/.agent-queue/config.json" >"$T/new-shop-kit-wt/.agent-queue/config.json.tmp"
mv "$T/new-shop-kit-wt/.agent-queue/config.json.tmp" "$T/new-shop-kit-wt/.agent-queue/config.json"
printf '%s\n' "$T/new-shop-kit-wt" >>"$PROJECTS"
CODE=0
(cd "$T/elsewhere" && "$AQI" enqueue --kit "Задача кита" body.md) >"$T/out" 2>"$T/err" || CODE=$?
check "enqueue --kit with only a worktree of another project listed (its files say agent-queue-kit): exit 1, nothing created" \
    eval '[ "$CODE" = 1 ] && grep -q "not connected" "$T/err" && [ ! -e "$FAKE/created-repo" ]'
printf '%s\n' "$KQ" >>"$PROJECTS"
CODE=0
(cd "$T/elsewhere" && "$AQI" enqueue --kit "Задача кита" body.md) >"$T/out" 2>"$T/err" || CODE=$?
check "enqueue --kit outside any checkout, a relative body file: the issue goes to the kit's repository (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$FAKE/created-repo")" = acme/agent-queue-kit ] && [ "$(cat "$FAKE/created-body")" = "Запрос пользователя" ]'
rm -f "$FAKE/created-repo" "$FAKE/created-body"
CODE=0
(cd "$N" && printf 'Из проекта\n' | "$AQI" enqueue --kit "Задача кита" -) >"$T/out" 2>"$T/err" || CODE=$?
check "enqueue --kit from another project, the body from stdin: the kit's repository, not the project's (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$FAKE/created-repo")" = acme/agent-queue-kit ] && [ "$(cat "$FAKE/created-body")" = "Из проекта" ]'
rm -f "$FAKE/created-repo"
CODE=0
(cd "$N" && "$AQI" enqueue --kit "Задача кита" no-such-file.md) >/dev/null 2>"$T/err" || CODE=$?
check "enqueue --kit with a body file that does not exist: exit 1, nothing created" eval '[ "$CODE" = 1 ] && [ ! -e "$FAKE/created-repo" ]'
CODE=0
(cd "$N" && "$AQI" claim --kit) >/dev/null 2>"$T/err" || CODE=$?
check "--kit with another command: exit 1" eval '[ "$CODE" = 1 ] && grep -q "only with enqueue and list" "$T/err"'
sed -i -e "\|^$KQ\$|d" -e "\|^$T/new-shop-kit-wt\$|d" "$PROJECTS"
git -C "$N" worktree remove --force "$T/new-shop-kit-wt"

echo "# install: a failed daemon-reload is tried again"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$FAKE/systemctl.calls"\n[ "$*" != "--user daemon-reload" ] || exit 1\n' >"$T/bin/systemctl"
echo "# changed" >>"$HOME/.config/systemd/user/agent-queue-watchdog@.timer"
CODE=0
"$AQI" install >/dev/null 2>&1 || CODE=$?
same 1 "$CODE" "daemon-reload fails: install exits 1"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$FAKE/systemctl.calls"\n' >"$T/bin/systemctl"
# shellcheck disable=SC2034 # read by the eval in check
before="$(grep -c daemon-reload "$FAKE/systemctl.calls")"
out="$("$AQI" install 2>&1)"
check "the next install reloads again although the units are in place" \
    eval '[ "$(grep -c daemon-reload "$FAKE/systemctl.calls")" = $((before + 1)) ] && contains "$out" "systemd    daemon-reload"'

echo "# bin/activate: every tool the check of a copy lacks, named at once"
# A machine without make, script, systemd-socket-activate, shellcheck and docker: tools of the check (tests/tools.sh),
# not of activate.
machine "$T/act"
echo "tools" >>"$KW/README.md"
git -C "$KW" commit -qam "tools"
git -C "$KW" push -q origin master
SHA5="$(git -C "$KW" rev-parse HEAD)"
before_switch="$(current)"
CODE=0
OUT="$(PATH="$T/act" bash "$KW/bin/activate" 2>"$T/err")" || CODE=$?
same "4 refused tests $before_switch no" "$CODE $(f .outcome) $(f .check) $(current) $([ -d "$KH/$SHA5" ] && echo yes || echo no)" \
    "tools of the check missing: refused before the check, nothing switched, no copy left"
for tool in make script systemd-socket-activate "shellcheck or docker"; do
    check "… the reason names «$tool» ($(f .reason))" contains "$(f .reason)" "$tool"
done

finish
