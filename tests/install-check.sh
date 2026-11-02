#!/usr/bin/env bash
# Check of install (the command, the coordinator skill and the start skill), bin/activate (switch, rollback, status,
# the barrier over the projects, the refusal of a non-link where install puts a link), init and doctor (a project
# without an open MVP issue: one «--» line of the autopilot), in a fake HOME with fake gh, orca and systemctl. The kit is committed into a throw-away repository with its own `origin`, so
# that bin/activate archives and switches real commits; the check of a prepared copy is replaced by
# AGENT_QUEUE_ACTIVATE_TEST_CMD (the full suite would run this check inside itself).
#
#   bash tests/install-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake" AGENT_QUEUE_ACTIVATE_TEST_CMD=true AGENT_QUEUE_BARRIER_SECONDS=30
mkdir -p "$HOME" "$T/bin" "$FAKE/inprogress"
KH="$HOME/.local/share/agent-queue-kit"
PROJECTS="$HOME/.config/agent-queue-kit/projects"

# --- fakes -----------------------------------------------------------------------------------------------------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh. repo view: $FAKE/repo-<dir name> or acme/<dir name>; issues in progress of a repository: $FAKE/inprogress/<owner>_<name>;
# labels: $FAKE/labels (one per line); $FAKE/labels-fail makes label create fail; issue create: the repository and a copy of
# the body in $FAKE/created-repo and $FAKE/created-body.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/gh.calls"
jq_expr="" args=() repo=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        --jq) jq_expr="$2"; shift 2 ;;
        -R) repo="$2"; shift 2 ;;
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
        f="$FAKE/inprogress/${repo/\//_}"
        if [ -f "$f" ]; then jq -R '{number: tonumber}' "$f" | jq -s . | out; else echo '[]' | out; fi ;;
    "pr list") echo '[]' | out ;;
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
cat >"$T/bin/orca" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    "automations list --json") cat "$FAKE/automations.json" 2>/dev/null || echo '{"ok":true,"result":{"automations":[]}}' ;;
    *) echo "fake orca: unexpected $*" >&2; exit 99 ;;
esac
EOF
cat >"$T/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE/systemctl.calls"
case "$*" in
    "--user daemon-reload") exit 0 ;;
    "--user is-active --quiet "*) grep -qxF -- "${*: -1}" "$FAKE/active-units" 2>/dev/null ;;
    *) exit 0 ;;
esac
EOF
chmod +x "$T/bin/gh" "$T/bin/orca" "$T/bin/systemctl"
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
check "init prints the automation command with the project's values" \
    eval 'contains "$OUT" "orca automations create --name '"'"'new-shop: очередь агентов'"'"' --trigger '"'"'*/5 * * * *'"'"'" && contains "$OUT" "--workspace path:'"'"'$N'"'"'"'
check "init prints the watchdog command and doctor" eval 'contains "$OUT" "agent-queue-watchdog@" && contains "$OUT" "agent-queue doctor"'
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

echo "# doctor"
cd "$N"
"$AQI" rules >/dev/null
printf 'scripts:\n  setup: |\n    make bootstrap\n  archive: |\n    make drop\n' >orca.yaml
jq -n --arg main "$N" --arg pre '"$HOME/.local/bin/agent-queue" has-work' '{ok: true, result: {automations: [{name: "new-shop: очередь агентов",
    enabled: true, rrule: "*/5 * * * *", precheck: {command: $pre}, workspaceMode: "existing", reuseSession: false,
    runContext: {path: $main}}]}}' >"$FAKE/automations.json"
printf 'agent-queue-watchdog@%s.timer\n' "$(systemd-escape --path "$N")" >"$FAKE/active-units"
mkdir -p "$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)"
echo '{"version": 2}' >"$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)/run.json"
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor without the test recorder: «!!», exit 4" eval '[ "$CODE" = 4 ] && contains "$OUT" "!!   запись итога тестов: нет docker/test-result.sh"'
mkdir -p docker
cp "$KIT_ROOT/reference/test-result.sh" docker/test-result.sh
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor on a healthy project: exit 0, no «!!» (exit $CODE)" eval '[ "$CODE" = 0 ] && ! grep -q "!!" <<<"$OUT"'
echo '{"version": 3}' >"$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)/run3.json"
touch -d '+30 seconds' "$HOME/.cache/agent-queue-kit/new-shop/test-results/$(git rev-parse HEAD)/run3.json"
CODE=0
OUT="$("$AQI" doctor 2>&1)" || CODE=$?
check "doctor takes a last result file of format 3 (exit $CODE)" eval '[ "$CODE" = 0 ] && contains "$OUT" "— версия 3"'
same 9 "$(grep -c '^  ок' <<<"$OUT")" "doctor: nine checks ok (kit, gh, config, rule, orca.yaml, automation, watchdog, test results, recorder)"
same "  --   автопилот: нет открытой задачи «MVP»" "$(grep -E 'автопилот|автоматизация драйвера' <<<"$OUT")" \
    "doctor: a project without an open MVP issue — one «--» line of the autopilot, no «!!» of it"
CODE=0
OUT="$(GH_REPO=evil/other "$AQI" doctor 2>&1)" || CODE=$?
check "doctor with GH_REPO pointing elsewhere: still healthy, the repository from origin (exit $CODE)" [ "$CODE" = 0 ]
check "doctor: the kit line names the command and both skills" \
    grep -q "^  ок   кит: активна версия [0-9a-f]\{12\}, команда и навыки agent-queue agent-queue-start установлены$" <<<"$OUT"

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
printf 'scripts:\n  nested:\n    setup: x\n    archive: y\nother:\n  setup: z\n' >orca.yaml
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: setup and archive outside scripts do not count" contains "$OUT" "!!   orca.yaml"
printf 'scripts:\n  setup: # TODO\n  archive: "~ "\nother: x\n' >orca.yaml
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: a comment-only hook does not count" contains "$OUT" "!!   orca.yaml"
printf 'scripts:\n  setup: null \n  archive: ~ \n' >orca.yaml
OUT="$("$AQI" doctor 2>&1)" || true
check "doctor: a comment-only or null hook does not count" contains "$OUT" "!!   orca.yaml"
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

finish
