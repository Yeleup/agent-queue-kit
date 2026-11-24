#!/usr/bin/env bash
# Check of bin/release (prepare, publish, withdraw, growth) on a throw-away repository of the kit with its own bare
# `origin`, in a fake HOME with a fake gh (issue titles, pull requests), a fake Orca CLI orca-ide (release-entry: the
# entry of the folder's HEAD, as Orca prints it) and a bare `orca` first in PATH that must never run. The tests that
# prepare and publish run are replaced by AGENT_QUEUE_RELEASE_TEST_CMD (a script that records where it ran and fails on
# the scenario's word: the full suite would run this check inside itself); the tool check of publish's copy
# (tests/tools.sh) is not. GitHub's merges are git merges with GitHub's subjects. Every refusal is checked to have
# changed nothing: no branch, tag or catalog on origin, no pull request, the working copy as it was. TMPDIR is inside
# the check's directory, so the test logs bin/release keeps after red tests go with it.
#
#   bash tests/release-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake" TMPDIR="$T/tmp"
export AGENT_QUEUE_RELEASE_TEST_CMD='bash "$FAKE/tests.sh"'
# The caller's Orca terminal never reaches the check: the Orca CLI is the fake orca-ide here.
unset ORCA_CLI_COMMAND ORCA_ENVIRONMENT ORCA_PAIRING_CODE
mkdir -p "$HOME" "$T/bin" "$FAKE/issues" "$TMPDIR"

# --- fakes -----------------------------------------------------------------------------------------------------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh. issue view <N> --repo <r> --json title --jq .title: $FAKE/issues/<N> (missing: exit 1). pr create: the
# repository, base, head and title as one line of $FAKE/prs, the body in $FAKE/pr-body-<n>, the URL of PR <n>; with
# $FAKE/pr-fail it fails.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/gh.calls"
args=() repo="" base="" head="" title="" body=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        --repo) repo="$2"; shift 2 ;;
        --base) base="$2"; shift 2 ;;
        --head) head="$2"; shift 2 ;;
        --title) title="$2"; shift 2 ;;
        --body-file) body="$2"; shift 2 ;;
        --json | --jq) shift 2 ;;
        *) args+=("$1"); shift ;;
    esac
done
case "${args[0]} ${args[1]}" in
    "issue view")
        [ -f "$FAKE/issues/${args[2]}" ] || { echo "GraphQL: Could not resolve to an issue" >&2; exit 1; }
        cat "$FAKE/issues/${args[2]}" ;;
    "pr create")
        [ ! -f "$FAKE/pr-fail" ] || { echo "HTTP 502" >&2; exit 1; }
        printf '%s|%s|%s|%s\n' "$repo" "$base" "$head" "$title" >>"$FAKE/prs"
        n="$(wc -l <"$FAKE/prs")"
        cp "$body" "$FAKE/pr-body-$n"
        echo "https://github.com/$repo/pull/$n" ;;
    *) echo "fake gh: unexpected ${args[*]}" >&2; exit 99 ;;
esac
EOF
cat >"$T/bin/orca-ide" <<'EOF'
#!/usr/bin/env bash
# Fake Orca CLI: plugin release-entry <dir> --json prints the release entry of the folder's HEAD as Orca does
# ({ok, result: {path, pluginKey, entry}}); every call is a line of $FAKE/orca.calls, the HEAD of the folder a line of
# $FAKE/orca.heads; with $FAKE/orca-fail it answers plugin_invalid with exit 2.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/orca.calls"
[ "${1:-} ${2:-} ${4:-}" = "plugin release-entry --json" ] || { echo "fake orca-ide: unexpected $*" >&2; exit 99; }
dir="$3"
head="$(git -C "$dir" rev-parse HEAD)"
printf '%s\n' "$head" >>"$FAKE/orca.heads"
[ ! -f "$FAKE/orca-fail" ] || { echo '{"ok":false,"error":{"code":"plugin_invalid","message":"broken manifest"}}'; exit 2; }
hash="$(git -C "$dir" ls-tree -r HEAD | sha256sum | cut -d' ' -f1)"
jq -n --slurpfile m "$dir/orca-plugin.json" --arg c "$head" --arg h "$hash" --arg p "$dir" '$m[0] as $m
    | {ok: true, result: {path: $p, pluginKey: "local.\($m.id)", entry: {version: $m.version, commit: $c, contentHash: $h,
       execution: $m.execution, minimumOrca: ($m.engines.orca | ltrimstr(">=")), name: $m.name}}}'
EOF
# A bare orca is GNOME's screen reader on Linux: it must never run.
printf '#!/usr/bin/env bash\ntouch "$FAKE/bare-orca"\nexit 1\n' >"$T/bin/orca"
# The tests of prepare and publish: where they ran (directory, VERSION, HEAD) as a line of $FAKE/tests.calls; red with
# $FAKE/tests-red.
cat >"$FAKE/tests.sh" <<'EOF'
printf '%s %s %s\n' "$PWD" "$(cat VERSION 2>/dev/null || echo -)" "$(git rev-parse HEAD 2>/dev/null || echo -)" >>"$FAKE/tests.calls"
[ ! -f "$FAKE/tests-red" ] || { echo "FAIL a red check"; exit 1; }
echo "all checks passed"
EOF
chmod +x "$T/bin/gh" "$T/bin/orca-ide" "$T/bin/orca"
export PATH="$T/bin:$PATH"

# --- the kit as a repository with an origin ---------------------------------------------------------------------------
KW="$T/kit"
ORIGIN="$T/kit-origin.git"
git init -q -b master --bare "$ORIGIN"
git init -q -b master "$KW"
# The files of the kit under test: from git when it is a working copy, as they are in an activated copy (no .git).
if [ -e "$KIT_ROOT/.git" ]; then
    (cd "$KIT_ROOT" && git ls-files -z --cached --others --exclude-standard | xargs -0 cp --parents -t "$KW")
else
    (cd "$KIT_ROOT" && find . -type f -not -path './.git/*' -print0 | xargs -0 cp --parents -t "$KW")
fi
printf '%s\n' '$Format:%H$' >"$KW/VERSION"
jq '.repo = "acme/agent-queue-kit"' "$KIT_ROOT/.agent-queue/config.json" >"$KW/.agent-queue/config.json"
# The manifest of the first release also holds a setting and a command with a built-in action, so that the growth of
# both can be checked against a published release.
jq '.contributes.settings = [{key: "interval", title: "Интервал проверки", type: "integer", default: 5}]
    | .contributes.commands += [{id: "kit.tasks", title: "Задачи", action: "view.tasks"}]' \
    "$KIT_ROOT/orca-plugin.json" >"$KW/orca-plugin.json"
git -C "$KW" add -A
git -C "$KW" commit -q -m "kit"
git -C "$KW" remote add origin "$ORIGIN"
git -C "$KW" push -q origin master
# The origin refuses every push while $FAKE/reject-push is there (pre-receive: all refs of the push or none).
printf '#!/usr/bin/env bash\n[ ! -f %q ] || { echo "rejected by the fake origin" >&2; exit 1; }\n' "$FAKE/reject-push" \
    >"$ORIGIN/hooks/pre-receive"
chmod +x "$ORIGIN/hooks/pre-receive"

# queue_merge <issue> <pr> [<branch>]: a pull request of <branch> (agent/issue-<issue>) merged as GitHub merges it.
queue_merge() {
    local branch="${3:-agent/issue-$1}"
    git -C "$KW" switch -q -c "$branch"
    printf '%s\n' "$branch" >>"$KW/work.txt"
    git -C "$KW" add work.txt
    git -C "$KW" commit -q -m "work of $branch"
    git -C "$KW" switch -q master
    git -C "$KW" merge -q --no-ff -m "Merge pull request #$2 from acme/$branch" "$branch"
    git -C "$KW" branch -q -D "$branch"
    git -C "$KW" push -q origin master
}
# merge_release <version> <pr>: the release pull request merged on GitHub, master of the checkout synced.
merge_release() {
    git -C "$KW" fetch -q origin
    git -C "$KW" merge -q --no-ff -m "Merge pull request #$2 from acme/release/v$1" "origin/release/v$1"
    git -C "$KW" push -q origin master
}
# on_master <commit message> <jq filter>: orca-plugin.json changed by the filter, committed on master and pushed.
on_master() {
    jq "$2" "$KW/orca-plugin.json" >"$T/manifest" && mv "$T/manifest" "$KW/orca-plugin.json"
    git -C "$KW" commit -q -am "$1"
    git -C "$KW" push -q origin master
}
undo_master() {
    git -C "$KW" revert --no-edit HEAD >/dev/null
    git -C "$KW" push -q origin master
}
release() {
    CODE=0
    OUT="$(bash "$KW/bin/release" "$@" 2>"$T/err")" || CODE=$?
    ERR="$(cat "$T/err")"
}
ref() { git --git-dir="$ORIGIN" rev-parse -q --verify "$1" 2>/dev/null || echo none; }
catalog() { git --git-dir="$ORIGIN" show "catalog:orca-catalog.json"; }
count() { if [ -f "$1" ]; then wc -l <"$1" | tr -d ' '; else echo 0; fi; }
# state: what a refusal must leave as it was — origin's refs, the pull requests, the runs of the tests and of Orca, the
# checkout's HEAD, branch and status.
state() {
    printf '%s\n' "$(git --git-dir="$ORIGIN" for-each-ref --format='%(refname) %(objectname)')" \
        "prs $(count "$FAKE/prs") tests $(count "$FAKE/tests.calls") orca $(count "$FAKE/orca.calls")" \
        "$(git -C "$KW" rev-parse HEAD) $(git -C "$KW" symbolic-ref -q --short HEAD || echo detached)" \
        "$(git -C "$KW" status --porcelain --untracked-files=all)"
}
# refused <name> <word of the message> [<code>]: exit 4 (or <code>), the message names it, nothing changed since BEFORE.
refused() {
    same "${3:-4}" "$CODE" "$1: exit ${3:-4} ($ERR)"
    check "… the message says «$2»" contains "$ERR" "$2"
    same "$BEFORE" "$(state)" "… nothing changed: origin, pull requests, tests, the checkout"
}

for n in 5 7 9 11; do printf 'Задача номер %s\n' "$n" >"$FAKE/issues/$n"; done
queue_merge 5 11
queue_merge 12 13 feature/not-a-queue-task
queue_merge 7 14
queue_merge 5 15
MASTER0="$(git -C "$KW" rev-parse HEAD)"

echo "# growth: Orca's rule of consent (plugin-update-access-growth.ts of Orca v1.4.271)"
B="$T/base.json"
jq -n '{manifestVersion: 2, execution: "trusted-worker", id: "k", name: "k", version: "1.0.0", engines: {orca: ">=1.4.259"},
        main: "w.ts", capabilities: [{kind: "storage:own"}, {kind: "workspace:read"}],
        contributes: {panels: [{id: "kit", title: "Кит", entry: "p.tsx", ui: "components"}],
          commands: [{id: "kit.open", title: "Открыть"}, {id: "kit.tasks", title: "Задачи", action: "view.tasks"}],
          statusBarItems: [{id: "kit", text: "кит", command: "kit.open"}],
          settings: [{key: "interval", title: "Интервал", type: "integer", default: 5}],
          customEditors: [{id: "ed", title: "Ed", entry: "e.html", extensions: [".kq"]}],
          themes: [{id: "t", title: "T", path: "t.json"}]}}' >"$B"
# growth_case <name> <jq filter over the base> <expected growth: capabilities|execution|contributions, or «none»>
growth_case() {
    jq "$2" "$B" >"$T/next.json"
    release growth "$B" "$T/next.json"
    if [ "$3" = none ]; then
        same "0 false" "$CODE $(jq -r .grows <<<"$OUT")" "growth: $1 — no growth ($OUT)"
    else
        same "4 true $3" "$CODE $(jq -r '.grows, ([.capabilities[], (.execution // empty), .contributions[]] | join(","))' <<<"$OUT" | paste -sd' ')" \
            "growth: $1 — grows: $3"
    fi
}
growth_case "the same manifest" '.' none
growth_case "another version, name and description" '.version = "2.0.0" | .name = "x" | .description = "y"' none
growth_case "capabilities reordered and repeated" '.capabilities = [{kind: "workspace:read"}, {kind: "storage:own"}, {kind: "storage:own"}]' none
growth_case "a capability fewer" '.capabilities = [{kind: "storage:own"}]' none
growth_case "a new capability" '.capabilities += [{kind: "terminal:read"}, {kind: "terminal:read"}]' "terminal:read"
growth_case "a lower execution profile" '.execution = "sandboxed-ui"' none
growth_case "a panel's title, icon and entry under the same id" \
    '.contributes.panels[0] |= (.title = "Новый" | .icon = "package" | .entry = "q.tsx")' none
growth_case "a new panel id" '.contributes.panels[0].id = "kit2"' panels
growth_case "a command's title" '.contributes.commands[1].title = "Все задачи"' none
growth_case "when: global written out" '.contributes.commands[0].when = "global"' none
growth_case "a command's action" '.contributes.commands[1].action = "sidebar.right.toggle"' commands
growth_case "a command's when" '.contributes.commands[0].when = "workspace"' commands
growth_case "a command's replaces" '.contributes.commands[0].replaces = "view.tasks"' commands
growth_case "a status bar item's keys in another order" '.contributes.statusBarItems = [{command: "kit.open", text: "кит", id: "kit"}]' none
growth_case "a status bar item's text" '.contributes.statusBarItems[0].text = "кит 1.0"' statusBarItems
growth_case "a status bar item's new icon" '.contributes.statusBarItems[0].icon = "package"' statusBarItems
growth_case "a setting's title" '.contributes.settings[0].title = "Интервал, минут"' settings
growth_case "a setting's default written as 5.0" '.contributes.settings[0].default = 5.0' none
growth_case "an event" '.contributes.events = [{on: "workspace.created"}]' events
growth_case "a hook" '.contributes.hooks = [{event: "terminal.send"}]' hooks
growth_case "a keybinding" '.contributes.keybindings = [{command: "kit.open", key: "Mod+Shift+K"}]' keybindings
growth_case "a vm recipe (Orca reads its file: always growth here)" '.contributes.vmRecipes = [{path: "r.json"}]' vmRecipes
growth_case "an editor's extension in another case" '.contributes.customEditors[0].extensions = [".KQ"]' none
growth_case "an editor's new extension" '.contributes.customEditors[0].extensions += [".kq2"]' customEditors
growth_case "an editor offered only as an option" '.contributes.customEditors[0].priority = "option"' none
growth_case "an editor's content kind" '.contributes.customEditors[0].contentKind = "bytes"' customEditors
growth_case "a theme (data)" '.contributes.themes += [{id: "t2", title: "T2", path: "t2.json"}]' none
growth_case "all at once" '.capabilities += [{kind: "agent:launch"}] | .contributes.panels += [{id: "p2", title: "P2", entry: "p2.tsx"}] | .contributes.settings[0].title = "x"' \
    "agent:launch,panels,settings"
jq '.execution = "sandboxed-ui"' "$B" >"$T/lower.json"
release growth "$T/lower.json" "$B"
same "4 trusted-worker" "$CODE $(jq -r .execution <<<"$OUT")" "growth: a higher execution profile"
jq '.manifestVersion = 1' "$B" >"$T/v1.json"
release growth "$T/v1.json" "$B"
check "growth: a format 1 manifest is an error, never «no growth» (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'

echo "# prepare: refusals before anything is made"
echo "a local edit" >>"$KW/README.md"
BEFORE="$(state)"
release prepare 0.2.0
refused "prepare on a master with an uncommitted change" "незакоммиченные"
git -C "$KW" checkout -q -- README.md
touch "$KW/untracked.txt"
BEFORE="$(state)"
release prepare 0.2.0
refused "prepare with an untracked file" "неотслеживаемые"
rm "$KW/untracked.txt"
git -C "$KW" commit -q --allow-empty -m "local only"
BEFORE="$(state)"
release prepare 0.2.0
refused "prepare on a master ahead of origin" "не совпадает с origin/master"
git -C "$KW" reset -q --hard "$MASTER0"
git -C "$KW" switch -q -c other
BEFORE="$(state)"
release prepare 0.2.0
refused "prepare on another branch" "не на master"
git -C "$KW" switch -q master
git -C "$KW" branch -q -D other
git -C "$KW" worktree add -q --detach "$T/wt"
CODE=0
bash "$T/wt/bin/release" prepare 0.2.0 >/dev/null 2>"$T/err" || CODE=$?
same 4 "$CODE" "prepare in a worktree, not the main checkout: refused ($(cat "$T/err"))"
git -C "$KW" worktree remove --force "$T/wt"
BEFORE="$(state)"
release prepare 0.1.0
refused "prepare of the version master has" "не выше версии master (0.1.0)"
release prepare 0.0.9
refused "prepare of a lower version" "не выше версии master"
release prepare 1.0
refused "prepare of a version that is not x.y.z" "x.y.z" 1
release prepare 0.2.0-beta
refused "prepare of a pre-release version" "x.y.z" 1
touch "$FAKE/tests-red"
TESTS_BEFORE="$(count "$FAKE/tests.calls")"
release prepare 0.2.0
same 4 "$CODE" "prepare with red tests: exit 4 ($ERR)"
check "… the message says the tests failed" contains "$ERR" "тесты master не прошли"
same "$((TESTS_BEFORE + 1)) $KW" "$(count "$FAKE/tests.calls") $(tail -n 1 "$FAKE/tests.calls" | cut -d' ' -f1)" \
    "… the tests ran once, in the checkout itself"
same "none 0" "$(ref refs/heads/release/v0.2.0) $(count "$FAKE/prs")" "… no branch release/v0.2.0 on origin, no pull request"
rm "$FAKE/tests-red"
BEFORE="$(state)"
release withdraw 0.2.0
refused "withdraw before any publish" "нет ветки catalog"

mv "$FAKE/issues/7" "$FAKE/issue-7.away"
BEFORE="$(state)"
release prepare 0.2.0
refused "prepare when gh cannot name a task's title: an error before the tests" "#7" 1
mv "$FAKE/issue-7.away" "$FAKE/issues/7"

echo "# prepare: the first release"
release prepare 0.2.0
same 0 "$CODE" "prepare 0.2.0: exit 0 ($ERR)"
REL="$(ref refs/heads/release/v0.2.0)"
same "$MASTER0" "$(git -C "$KW" rev-parse "$REL^")" "the release commit sits on master"
same "agent-queue-kit: выпуск 0.2.0" "$(git -C "$KW" log -1 --format=%s "$REL")" "… its message"
same $'CHANGES.md\norca-plugin.json' "$(git -C "$KW" diff --name-only "$MASTER0" "$REL")" "… it changes only CHANGES.md and orca-plugin.json"
same '1 1 -  "version": "0.1.0",|+  "version": "0.2.0",' \
    "$(git -C "$KW" diff --numstat "$MASTER0" "$REL" -- orca-plugin.json | cut -f1,2 | tr '\t' ' ') $(git -C "$KW" diff -U0 "$MASTER0" "$REL" -- orca-plugin.json | grep '^[-+] ' | paste -sd'|')" \
    "… the manifest: only its version line, the rest as it was written"
git -C "$KW" show "$REL:CHANGES.md" >"$T/changes"
same "## 0.2.0 — $(date -u +%Y-%m-%d)" "$(grep '^## ' "$T/changes")" "… CHANGES.md: the section of 0.2.0, dated"
same $'- Задача номер 5 (#5)\n- Задача номер 7 (#7)' "$(grep '^- ' "$T/changes")" \
    "… the queue tasks merged since the beginning, in merge order, each once; other merges are not tasks"
check "… the header of CHANGES.md stays on top" eval '[ "$(head -n 1 "$T/changes")" = "# Что нового в agent-queue-kit" ]'
same "acme/agent-queue-kit|master|release/v0.2.0|agent-queue-kit: выпуск 0.2.0" "$(tail -n 1 "$FAKE/prs")" \
    "the pull request: release/v0.2.0 into master of the repository of the config"
check "… its body: what is new and «first release»" \
    eval 'grep -qF -- "- Задача номер 7 (#7)" "$FAKE/pr-body-1" && grep -q "Первый выпуск" "$FAKE/pr-body-1"'
check "… the result names the pull request" contains "$OUT" "https://github.com/acme/agent-queue-kit/pull/1"
same "$MASTER0 master " "$(git -C "$KW" rev-parse HEAD) $(git -C "$KW" symbolic-ref --short HEAD) $(git -C "$KW" status --porcelain --untracked-files=all)" \
    "the checkout is untouched: master, the same HEAD, clean"
check "… and no local branch release/v0.2.0" not git -C "$KW" rev-parse -q --verify refs/heads/release/v0.2.0
BEFORE="$(state)"
release prepare 0.2.0
refused "prepare again while release/v0.2.0 is on origin" "release/v0.2.0 уже есть"
touch "$FAKE/pr-fail"
release prepare 0.2.1
same 1 "$CODE" "prepare when gh pr create fails: an error ($ERR)"
same "none" "$(ref refs/heads/release/v0.2.1)" "… the branch it pushed is removed again"
rm "$FAKE/pr-fail"

echo "# publish: only the merged release commit"
BEFORE="$(state)"
release publish
refused "publish before the release is merged" "не выпуск"
merge_release 0.2.0 16
R1="$(git -C "$KW" rev-parse HEAD)"
queue_merge 9 17
same "0.2.0" "$(jq -r .version "$KW/orca-plugin.json")" "master moved on after the release commit, still 0.2.0"
touch "$FAKE/tests-red"
BEFORE="$(state)"
TESTS_BEFORE="$(count "$FAKE/tests.calls")"
release publish
same 4 "$CODE" "publish with red tests of the release commit: exit 4 ($ERR)"
check "… the message says the tests failed" contains "$ERR" "тесты коммита выпуска"
read -r tested_dir tested_version tested_head <<<"$(tail -n 1 "$FAKE/tests.calls")"
same "$((TESTS_BEFORE + 1)) $R1 -" "$(count "$FAKE/tests.calls") $tested_version $tested_head" \
    "… the tests ran once, in a git archive copy of the release commit (VERSION filled in, no .git)"
check "… not in the checkout ($tested_dir)" eval '[ "$tested_dir" != "$KW" ]'
same "none none 0" "$(ref refs/tags/v0.2.0) $(ref refs/heads/catalog) $(count "$FAKE/orca.calls")" \
    "… no tag, no catalog, Orca not asked"
rm "$FAKE/tests-red"
touch "$FAKE/reject-push"
release publish
same 1 "$CODE" "publish when origin refuses the push: an error ($ERR)"
same "none none" "$(ref refs/tags/v0.2.0) $(ref refs/heads/catalog)" "… neither the tag nor the catalog (one atomic push)"
rm "$FAKE/reject-push"
release publish
same 0 "$CODE" "publish: exit 0 ($ERR)"
same "$R1" "$(ref 'refs/tags/v0.2.0^{commit}')" "the tag v0.2.0 is the merged release commit, not master's tip"
same "$R1" "$(tail -n 1 "$FAKE/orca.heads")" "orca-ide release-entry read a folder checked out at the release commit"
catalog >"$T/catalog.json"
same '2 agent-queue-kit acme 1 acme.agent-queue-kit git catalog' \
    "$(jq -r '[.catalogVersion, .name, .owner, (.plugins | length), .plugins[0].id, .plugins[0].source.kind, .plugins[0].source.ref] | join(" ")' "$T/catalog.json")" \
    "the catalog: format 2, the owner of the repository, one plugin <owner in lower case>.agent-queue-kit, ref catalog"
same "$(git -C "$KW" remote get-url origin)" "$(jq -r '.plugins[0].source.url' "$T/catalog.json")" "… its source is origin's URL"
same "0.2.0 $R1" "$(jq -r '.plugins[0].releases | map("\(.version) \(.commit)") | join(",")' "$T/catalog.json")" \
    "… one release: 0.2.0 of the release commit"
same "$(git -C "$KW" ls-tree -r "$R1" | sha256sum | cut -d' ' -f1)" "$(jq -r '.plugins[0].releases[0].contentHash' "$T/catalog.json")" \
    "… the entry is Orca's release-entry of that commit"
same "orca-catalog.json" "$(git --git-dir="$ORIGIN" ls-tree --name-only catalog)" "the branch catalog holds only orca-catalog.json"
check "a bare orca never ran" not test -e "$FAKE/bare-orca"
BEFORE="$(state)"
release publish
refused "publish again" "уже опубликован"

echo "# prepare: growth of consent against the published release"
TESTS_BEFORE="$(count "$FAKE/tests.calls")"
on_master "a setting renamed" '.contributes.settings[0].title = "Интервал, минут"'
BEFORE="$(state)"
release prepare 0.3.0
refused "prepare with a changed setting" "settings"
check "… it names the release compared and the flag" eval 'contains "$ERR" "выпуск 0.2.0" && contains "$ERR" "--new-access"'
undo_master
on_master "an action changed" '(.contributes.commands[] | select(.id == "kit.tasks") | .action) = "sidebar.right.toggle"'
BEFORE="$(state)"
release prepare 0.3.0
refused "prepare with a changed command action" "commands"
undo_master
on_master "a status bar text changed" '.contributes.statusBarItems[0].text = "кит!"'
BEFORE="$(state)"
release prepare 0.3.0
refused "prepare with a changed status bar entry" "statusBarItems"
same "$TESTS_BEFORE" "$(count "$FAKE/tests.calls")" "… the consent check comes before the tests"
undo_master
on_master "a panel retitled" '.contributes.panels[0].title = "Кит агентов"'
release prepare 0.3.0
same 0 "$CODE" "prepare with a new panel title under the same id: no growth, prepared ($ERR)"
check "… its pull request says the access does not grow" grep -q "Доступ не растёт" "$FAKE/pr-body-$(count "$FAKE/prs")"
git -C "$KW" show "$(ref refs/heads/release/v0.3.0):CHANGES.md" >"$T/changes"
same $'## 0.3.0\n## 0.2.0' "$(grep '^## ' "$T/changes" | cut -d' ' -f1,2)" "CHANGES.md: the new section on top of the previous one"
same $'- Задача номер 9 (#9)\n- Задача номер 5 (#5)\n- Задача номер 7 (#7)' "$(grep '^- ' "$T/changes")" \
    "… with only the task merged since the previous release"
merge_release 0.3.0 18
R2="$(git -C "$KW" rev-parse HEAD)"
BEFORE="$(state)"
release prepare 0.4.0
refused "prepare while master's release 0.3.0 is merged but not published" "не опубликован"
release publish
same 0 "$CODE" "publish 0.3.0 ($ERR)"
same "0.3.0 0.2.0" "$(catalog | jq -r '.plugins[0].releases | map(.version) | join(" ")')" "the catalog lists the newest release first"
on_master "a capability more" '.capabilities += [{kind: "terminal:read"}]'
BEFORE="$(state)"
release prepare 0.4.0
refused "prepare with a new capability" "terminal:read"
release prepare 0.4.0 --new-access
same 0 "$CODE" "prepare --new-access with that growth: prepared ($ERR)"
check "… the pull request names the growth" \
    eval 'grep -q "просит больше доступа" "$FAKE/pr-body-$(count "$FAKE/prs")" && grep -q "terminal:read" "$FAKE/pr-body-$(count "$FAKE/prs")"'
check "… and so does the result" contains "$OUT" "terminal:read"

echo "# withdraw"
release withdraw 0.3.0
same 0 "$CODE" "withdraw 0.3.0 ($ERR)"
same "0.2.0" "$(catalog | jq -r '.plugins[0].releases | map(.version) | join(" ")')" "… the catalog lists 0.2.0 only"
same "$R2" "$(ref 'refs/tags/v0.3.0^{commit}')" "… its tag stays"
BEFORE="$(state)"
release withdraw 0.3.0
refused "withdraw of a release not in the catalog" "нет выпуска 0.3.0"
BEFORE="$(state)"
release publish
refused "publish of a withdrawn version" "отозван"
release withdraw 0.2.0
same "0 []" "$CODE $(catalog | jq -c .plugins)" "withdraw of the last release removes the plugin's entry"

finish
