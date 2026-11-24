#!/usr/bin/env bash
# Check of bin/release (prepare, verify, publish, withdraw, growth) on a throw-away repository of the kit with its own
# bare `origin`, reached by an SSH URL that the check's git config (`url.<bare>.insteadOf`, in the fake HOME) rewrites
# to the bare repository, so that the catalog names a source Orca accepts. Fakes: gh (issue titles; pull requests kept
# in $FAKE/prs.json — create, list with the head commit as GitHub reports it, edit, and the merges the check makes with
# GitHub's merge subjects), a bare `orca` first in PATH that must never run, and wrappers of git and jq that fail one
# call on the check's word (git: the words of its arguments, jq: its filter). The Orca CLI orca-ide is a wrapper that
# records each call and then runs the real Orca CLI (ORCA_CLI_COMMAND, otherwise orca-ide: a missing one fails the
# check, naming it) with a HOME of its own: `orca plugin release-entry` and `orca plugin validate` are Orca's own,
# offline, never reaching the Orca app. The tests that prepare and publish run are replaced by
# AGENT_QUEUE_RELEASE_TEST_CMD (a script that records where it ran and fails on the check's word: the full suite would
# run this check inside itself); the tool check of publish's copy (tests/tools.sh) is not. Every refusal is checked to
# have changed nothing: no branch, tag or catalog on origin, no pull request, the working copy as it was. TMPDIR is
# inside the check's directory, so the test logs bin/release keeps after red tests go with it.
#
#   bash tests/release-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

cli="${ORCA_CLI_COMMAND:-orca-ide}"
if ! REAL_ORCA="$(command -v -- "$cli")"; then
    bad "the Orca CLI $cli is missing (ORCA_CLI_COMMAND, otherwise orca-ide): its release-entry and validate check the releases"
    finish || exit 1
fi
REAL_GIT="$(command -v git)"
REAL_JQ="$(command -v jq)"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake" TMPDIR="$T/tmp"
export AGENT_QUEUE_RELEASE_TEST_CMD='bash "$FAKE/tests.sh"'
# The caller's Orca terminal never reaches the check: the Orca CLI is the wrapper orca-ide here.
unset ORCA_CLI_COMMAND ORCA_ENVIRONMENT ORCA_PAIRING_CODE
mkdir -p "$HOME" "$T/bin" "$FAKE/issues" "$TMPDIR" "$T/orca-home"
ORIGIN="$T/kit-origin.git"
export ORIGIN_GIT="$ORIGIN"
ORIGIN_URL="git@github.com:acme/agent-queue-kit.git"

# --- fakes -----------------------------------------------------------------------------------------------------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh. issue view <N>: $FAKE/issues/<N> (missing: exit 1). Pull requests in $FAKE/prs.json: pr create (one open per
# head, like GitHub; $FAKE/pr-fail fails it; the body in $FAKE/pr-body-<n>), pr list --head --state open|merged
# (headRefOid of an open one — the branch on origin now; of a merged one — at its merge), pr edit <url> --body-file
# (the body replaced, a line in $FAKE/pr-edits; $FAKE/pr-edit-fail fails it). --jq applies to the JSON answer.
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE/gh.calls"
store="$FAKE/prs.json"
[ -f "$store" ] || echo '[]' >"$store"
args=() repo="" base="" head="" title="" body="" state=open jq_expr=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        --repo) repo="$2"; shift 2 ;;
        --base) base="$2"; shift 2 ;;
        --head) head="$2"; shift 2 ;;
        --title) title="$2"; shift 2 ;;
        --body-file) body="$2"; shift 2 ;;
        --state) state="$2"; shift 2 ;;
        --jq) jq_expr="$2"; shift 2 ;;
        --json) shift 2 ;;
        *) args+=("$1"); shift ;;
    esac
done
out() { if [ -n "$jq_expr" ]; then jq -r "$jq_expr"; else cat; fi; }
case "${args[0]} ${args[1]}" in
    "issue view")
        [ -f "$FAKE/issues/${args[2]}" ] || { echo "GraphQL: Could not resolve to an issue" >&2; exit 1; }
        cat "$FAKE/issues/${args[2]}" ;;
    "pr create")
        [ ! -f "$FAKE/pr-fail" ] || { echo "HTTP 502" >&2; exit 1; }
        if jq -e --arg h "$head" 'any(.[]; .head == $h and .state == "OPEN")' "$store" >/dev/null; then
            echo "a pull request for branch \"$head\" already exists" >&2; exit 1
        fi
        n=$(($(jq length "$store") + 1))
        url="https://github.com/$repo/pull/$n"
        jq --argjson n "$n" --arg url "$url" --arg repo "$repo" --arg base "$base" --arg head "$head" --arg title "$title" \
            '. + [{number: $n, url: $url, repo: $repo, baseRefName: $base, head: $head, title: $title, state: "OPEN",
                   headRefOid: null, mergeCommit: null}]' "$store" >"$store.new" && mv "$store.new" "$store"
        cp "$body" "$FAKE/pr-body-$n"
        echo "$url" ;;
    "pr list")
        jq -c --arg h "$head" --arg r "$repo" --arg s "${state^^}" '[.[] | select(.head == $h and .repo == $r and .state == $s)]' \
            "$store" >"$FAKE/pr-list"
        tip="$(git --git-dir="$ORIGIN_GIT" rev-parse -q --verify "refs/heads/$head" || true)"
        jq -c --arg tip "$tip" 'map(if .state == "OPEN" then .headRefOid = (if $tip == "" then null else $tip end) else . end)' \
            "$FAKE/pr-list" | out ;;
    "pr edit")
        [ ! -f "$FAKE/pr-edit-fail" ] || { echo "HTTP 502" >&2; exit 1; }
        n="$(jq -r --arg u "${args[2]}" 'first(.[] | select(.url == $u and .state == "OPEN") | .number) // empty' "$store")"
        [ -n "$n" ] || { echo "no open pull request ${args[2]}" >&2; exit 1; }
        cp "$body" "$FAKE/pr-body-$n"
        echo "$n" >>"$FAKE/pr-edits"
        echo "${args[2]}" ;;
    *) echo "fake gh: unexpected ${args[*]}" >&2; exit 99 ;;
esac
EOF
# The Orca CLI: each call a line of $FAKE/orca.calls (release-entry: the HEAD of the folder in $FAKE/orca.heads), then
# the real CLI with a HOME of its own; with $FAKE/orca-fail holding a subcommand, that subcommand fails as Orca fails.
{
    printf '#!/usr/bin/env bash\nset -euo pipefail\nREAL_ORCA=%q\nORCA_HOME=%q\n' "$REAL_ORCA" "$T/orca-home"
    cat <<'EOF'
printf '%s\n' "$*" >>"$FAKE/orca.calls"
[ "${1:-} ${2:-}" != "plugin release-entry" ] || git -C "$3" rev-parse HEAD >>"$FAKE/orca.heads"
if [ -f "$FAKE/orca-fail" ] && [ "${2:-}" = "$(cat "$FAKE/orca-fail")" ]; then
    echo '{"ok":false,"error":{"code":"plugin_invalid","message":"broken by the check"}}'
    exit 2
fi
exec env HOME="$ORCA_HOME" XDG_CONFIG_HOME="$ORCA_HOME/config" XDG_DATA_HOME="$ORCA_HOME/data" \
    XDG_CACHE_HOME="$ORCA_HOME/cache" XDG_STATE_HOME="$ORCA_HOME/state" timeout 300 "$REAL_ORCA" "$@"
EOF
} >"$T/bin/orca-ide"
# git and jq: the real ones, but one call fails on the check's word — git (exit 128) when its arguments hold the words
# of $FAKE/git-fail, jq (exit 2) when one of its arguments is the filter in $FAKE/jq-fail or holds the text in
# $FAKE/jq-part-fail.
printf '#!/usr/bin/env bash\nif [ -f "$FAKE/git-fail" ] && [[ " $* " == *" $(cat "$FAKE/git-fail") "* ]]; then echo "fatal: failed by the check" >&2; exit 128; fi\nexec %q "$@"\n' \
    "$REAL_GIT" >"$T/bin/git"
printf '#!/usr/bin/env bash\nif [ -f "$FAKE/jq-fail" ]; then for a in "$@"; do [ "$a" != "$(cat "$FAKE/jq-fail")" ] || { echo "jq: error: failed by the check" >&2; exit 2; }; done; fi\nif [ -f "$FAKE/jq-part-fail" ]; then for a in "$@"; do [[ "$a" != *"$(cat "$FAKE/jq-part-fail")"* ]] || { echo "jq: error: failed by the check" >&2; exit 2; }; done; fi\nexec %q "$@"\n' \
    "$REAL_JQ" >"$T/bin/jq"
# A bare orca is GNOME's screen reader on Linux: it must never run.
printf '#!/usr/bin/env bash\ntouch "$FAKE/bare-orca"\nexit 1\n' >"$T/bin/orca"
# The tests of prepare and publish: where they ran (directory, VERSION, HEAD) as a line of $FAKE/tests.calls; red with
# $FAKE/tests-red.
cat >"$FAKE/tests.sh" <<'EOF'
printf '%s %s %s\n' "$PWD" "$(cat VERSION 2>/dev/null || echo -)" "$(git rev-parse HEAD 2>/dev/null || echo -)" >>"$FAKE/tests.calls"
[ ! -f "$FAKE/tests-red" ] || { echo "FAIL a red check"; exit 1; }
echo "all checks passed"
EOF
chmod +x "$T/bin/gh" "$T/bin/orca-ide" "$T/bin/orca" "$T/bin/git" "$T/bin/jq"
export PATH="$T/bin:$PATH"

# --- the kit as a repository with an origin ---------------------------------------------------------------------------
KW="$T/kit"
git init -q -b master --bare "$ORIGIN"
git config --global --add url."$ORIGIN".insteadOf "$ORIGIN_URL"
git init -q -b master "$KW"
# The files of the kit under test: from git when it is a working copy, as they are in an activated copy (no .git).
if [ -e "$KIT_ROOT/.git" ]; then
    (cd "$KIT_ROOT" && "$REAL_GIT" ls-files -z --cached --others --exclude-standard | xargs -0 cp --parents -t "$KW")
else
    (cd "$KIT_ROOT" && find . -type f -not -path './.git/*' -print0 | xargs -0 cp --parents -t "$KW")
fi
printf '%s\n' '$Format:%H$' >"$KW/VERSION"
jq '.repo = "acme/agent-queue-kit"' "$KIT_ROOT/.agent-queue/config.json" >"$KW/.agent-queue/config.json"
# The manifest of the first release also holds a setting, a command with a built-in action and a VM recipe, so that the
# growth of each can be checked against a published release (the recipe by its files in both commits).
jq '.contributes.settings = [{key: "interval", title: "Интервал проверки", type: "integer", default: 5}]
    | .contributes.commands += [{id: "kit.tasks", title: "Задачи", action: "view.tasks"}]
    | .contributes.vmRecipes = [{path: "recipes/dev-vm.json"}]' \
    "$KIT_ROOT/orca-plugin.json" >"$KW/orca-plugin.json"
mkdir -p "$KW/recipes"
jq -n '{schemaVersion: 1, id: "dev-vm", name: "Dev VM", create: "make vm"}' >"$KW/recipes/dev-vm.json"
git -C "$KW" add -A
git -C "$KW" commit -q -m "kit"
git -C "$KW" remote add origin "$ORIGIN_URL"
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
# merge_release <version>: the open pull request of release/v<version> merged on GitHub with a merge commit (whatever
# its base is now), master of the checkout synced; MERGED := the merge commit.
MERGED=""
merge_release() {
    local n head
    git -C "$KW" fetch -q origin
    head="$(git -C "$KW" rev-parse "origin/release/v$1")"
    n="$(jq -r --arg h "release/v$1" 'first(.[] | select(.head == $h and .state == "OPEN") | .number)' "$FAKE/prs.json")"
    git -C "$KW" merge -q --no-ff -m "Merge pull request #$n from acme/release/v$1" "origin/release/v$1"
    git -C "$KW" push -q origin master
    MERGED="$(git -C "$KW" rev-parse HEAD)"
    jq --argjson n "$n" --arg head "$head" --arg merge "$MERGED" \
        'map(if .number == $n then .state = "MERGED" | .headRefOid = $head | .mergeCommit = {oid: $merge} else . end)' \
        "$FAKE/prs.json" >"$FAKE/prs.new" && mv "$FAKE/prs.new" "$FAKE/prs.json"
}
# on_master <commit message> <jq filter> [<file>]: orca-plugin.json (or <file>) changed by the filter, committed on
# master and pushed.
on_master() {
    local file="$KW/${3:-orca-plugin.json}"
    jq "$2" "$file" >"$T/manifest" && mv "$T/manifest" "$file"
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
# failing <git|jq|jq-part> <word> <release args...>: bin/release with that one call failing.
failing() {
    printf '%s' "$2" >"$FAKE/$1-fail"
    shift 2
    release "$@"
    rm -f "$FAKE/git-fail" "$FAKE/jq-fail" "$FAKE/jq-part-fail"
}
ref() { git --git-dir="$ORIGIN" rev-parse -q --verify "$1" 2>/dev/null || echo none; }
catalog() { git --git-dir="$ORIGIN" show "catalog:orca-catalog.json"; }
count() { if [ -f "$1" ]; then wc -l <"$1" | tr -d ' '; else echo 0; fi; }
prs() { jq -r --arg h "$1" '[.[] | select(.head == $h) | "\(.number):\(.state)"] | join(" ")' "$FAKE/prs.json" 2>/dev/null || true; }
last_body() { cat "$FAKE/pr-body-$(jq length "$FAKE/prs.json")"; }
# state: what a refusal must leave as it was — origin's refs, the pull requests and their edits, the runs of the tests
# and of Orca, the checkout's HEAD, branch and status.
state() {
    printf '%s\n' "$(git --git-dir="$ORIGIN" for-each-ref --format='%(refname) %(objectname)')" \
        "prs $(md5sum <"$FAKE/prs.json" 2>/dev/null || echo none) edits $(count "$FAKE/pr-edits")" \
        "tests $(count "$FAKE/tests.calls") orca $(count "$FAKE/orca.calls")" \
        "$(git -C "$KW" rev-parse HEAD) $(git -C "$KW" symbolic-ref -q --short HEAD || echo detached)" \
        "$(git -C "$KW" status --porcelain --untracked-files=all)"
}
# refused <name> <word of the message> [<code>]: exit 4 (or <code>), the message names it, nothing changed since BEFORE.
refused() {
    same "${3:-4}" "$CODE" "$1: exit ${3:-4} ($ERR)"
    check "… the message says «$2»" contains "$ERR" "$2"
    same "$BEFORE" "$(state)" "… nothing changed: origin, pull requests, tests, Orca, the checkout"
}
echo '[]' >"$FAKE/prs.json"

for n in 5 7 9 11 13; do printf 'Задача номер %s\n' "$n" >"$FAKE/issues/$n"; done
queue_merge 5 11
queue_merge 12 13 feature/not-a-queue-task
queue_merge 7 14
queue_merge 5 15
MASTER0="$(git -C "$KW" rev-parse HEAD)"

echo "# growth: Orca's rule of consent (plugin-update-access-growth.ts of Orca v1.4.271)"
mkdir -p "$T/g/base" "$T/g/next"
B="$T/g/base/orca-plugin.json"
jq -n '{manifestVersion: 2, execution: "trusted-worker", id: "k", name: "k", version: "1.0.0", engines: {orca: ">=1.4.259"},
        main: "w.ts", capabilities: [{kind: "storage:own"}, {kind: "workspace:read"}],
        contributes: {panels: [{id: "kit", title: "Кит", entry: "p.tsx", ui: "components"}],
          commands: [{id: "kit.open", title: "Открыть"}, {id: "kit.tasks", title: "Задачи", action: "view.tasks"}],
          statusBarItems: [{id: "kit", text: "кит 1", tooltip: "Кит агентов", command: "kit.open"}],
          settings: [{key: "interval", title: "Интервал проверки", description: "Минуты между проверками", type: "integer",
                      default: 5, enum: [5, 10], enumLabels: ["пять минут", "десять минут"]}],
          keybindings: [{command: "kit.open", key: "Mod+Shift+K"}],
          vmRecipes: [{path: "recipes/vm.json"}],
          customEditors: [{id: "ed", title: "Ed", entry: "e.html", extensions: [".kq"]}],
          themes: [{id: "t", title: "T", path: "t.json"}]}}' >"$B"
mkdir -p "$T/g/base/recipes"
jq -n '{schemaVersion: 1, id: "dev-vm", name: "Dev VM", checkoutMode: "orca-worktree", create: "make vm", suspend: "make stop",
        resume: "make start", destroy: "none"}' >"$T/g/base/recipes/vm.json"
# growth_case <name> <jq filter over the base> <expected growth, or «none»> [<jq filter over the base's recipe>]: the
# next manifest (and its recipe file, beside it) against the base.
growth_case() {
    rm -rf "$T/g/next"
    mkdir -p "$T/g/next/recipes"
    jq "$2" "$B" >"$T/g/next/orca-plugin.json"
    jq "${4:-.}" "$T/g/base/recipes/vm.json" >"$T/g/next/recipes/vm.json"
    release growth "$B" "$T/g/next/orca-plugin.json"
    if [ "$3" = none ]; then
        same "0 false" "$CODE $(jq -r .grows <<<"$OUT")" "growth: $1 — no growth ($OUT $ERR)"
    else
        same "4 true $3" "$CODE $(jq -r '.grows, ([.capabilities[], (.execution // empty), .contributions[]] | join(","))' <<<"$OUT" | paste -sd' ')" \
            "growth: $1 — grows: $3"
    fi
}
growth_case "the same manifest and recipe" '.' none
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
growth_case "a status bar item's keys in another order" \
    '.contributes.statusBarItems = [{command: "kit.open", tooltip: "Кит агентов", text: "кит 1", id: "kit"}]' none
growth_case "a status bar item's text" '.contributes.statusBarItems[0].text = "кит 1.0"' statusBarItems
growth_case "a status bar text with a line break for its space (Orca: one space)" '.contributes.statusBarItems[0].text = "кит\n1"' none
growth_case "a status bar text with tabs and a vertical tab for its space" '.contributes.statusBarItems[0].text = "кит\t\u000b1"' none
growth_case "a status bar tooltip with a zero-width space and a bidi mark (Orca strips them)" \
    '.contributes.statusBarItems[0].tooltip = ("Кит" + ([8203] | implode) + " агентов" + ([8238] | implode))' none
growth_case "a status bar text with two spaces (Orca keeps them)" '.contributes.statusBarItems[0].text = "кит  1"' statusBarItems
growth_case "a status bar text with a zero-width joiner (Orca keeps it)" '.contributes.statusBarItems[0].text = ("кит" + ([8205] | implode) + "1")' statusBarItems
growth_case "a status bar text with NEL for its space (a line break for Orca: one space)" \
    '.contributes.statusBarItems[0].text = ("кит" + ([133] | implode) + "1")' none
growth_case "a status bar text with U+180E (a format character: removed) before its space" \
    '.contributes.statusBarItems[0].text = ("кит" + ([6158] | implode) + " 1")' none
growth_case "a status bar text with a no-break space for its space (Orca keeps it)" \
    '.contributes.statusBarItems[0].text = ("кит" + ([160] | implode) + "1")' statusBarItems
growth_case "a status bar item's new icon" '.contributes.statusBarItems[0].icon = "package"' statusBarItems
growth_case "a setting's title" '.contributes.settings[0].title = "Интервал, минут"' settings
growth_case "a setting's description with CR LF for its space (one run of breaks: one space)" \
    '.contributes.settings[0].description = "Минуты\r\nмежду проверками"' none
growth_case "a setting's title with a line break for its space" '.contributes.settings[0].title = "Интервал\nпроверки"' none
growth_case "a setting's enum label with a line break for its space" '.contributes.settings[0].enumLabels[0] = "пять\nминут"' none
growth_case "a setting's enum label" '.contributes.settings[0].enumLabels[0] = "5 минут"' settings
growth_case "a setting's default written as 5.0" '.contributes.settings[0].default = 5.0' none
growth_case "an event" '.contributes.events = [{on: "workspace.created"}]' events
growth_case "a hook" '.contributes.hooks = [{event: "terminal.send"}]' hooks
growth_case "a keybinding written in lower case with spaces (Orca: Mod+Shift+K)" '.contributes.keybindings[0].key = " mod + shift + k "' none
growth_case "a keybinding with its modifiers in another order and an alias" '.contributes.keybindings[0].key = "Shift+CmdOrCtrl+K"' none
growth_case "a keybinding with another modifier" '.contributes.keybindings[0].key = "Ctrl+Shift+K"' keybindings
growth_case "a keybinding with another key" '.contributes.keybindings[0].key = "Mod+Shift+L"' keybindings
growth_case "a recipe command after an ideographic space and a BOM character (trim removes them)" '.' none \
    '.create = (([12288, 65279] | implode) + "make vm")'
growth_case "a recipe command after NEL (U+0085: JavaScript's trim keeps it, so Orca sees another command)" '.' vmRecipes \
    '.create = (([133] | implode) + "make vm")'
growth_case "a recipe command after a line separator (U+2028: trimmed)" '.' none '.create = (([8232] | implode) + "make vm")'
growth_case "a recipe path written with a backslash (a separator for Orca)" '.contributes.vmRecipes[0].path = "recipes\\vm.json"' none
growth_case "a recipe path with a backslash to a file that is not there" '.contributes.vmRecipes[0].path = "recipes\\none.json"' vmRecipes
growth_case "a recipe whose name is 64 emoji (128 UTF-16 units: valid)" '.' none '.name = ([range(64)] | map(128512) | implode)'
growth_case "a recipe whose name is 65 emoji (130 UTF-16 units: Orca refuses it, every recipe new)" '.' vmRecipes \
    '.name = ([range(65)] | map(128512) | implode)'
growth_case "a recipe whose name, description and whitespace around its commands changed" '.' none \
    '.name = "Другая VM" | .description = "описание" | .create = "  make vm\n"'
growth_case "a recipe moved to another file, unchanged" '.contributes.vmRecipes[0].path = "recipes/vm.json"' none
growth_case "a recipe's create command" '.' vmRecipes '.create = "make vm2"'
growth_case "a recipe's checkout mode" '.' vmRecipes '.checkoutMode = "provisioned-root"'
growth_case "a recipe whose destroy none became a command" '.' vmRecipes '.destroy = "make rm"'
growth_case "a recipe file that cannot be read (Orca: every recipe new)" '.contributes.vmRecipes[0].path = "recipes/missing.json"' vmRecipes
growth_case "a recipe file Orca refuses (an unknown key)" '.' vmRecipes '.extra = 1'
growth_case "a recipe outside the plugin's directory" '.contributes.vmRecipes[0].path = "../base/recipes/vm.json"' vmRecipes
growth_case "a second recipe" '.contributes.vmRecipes += [{path: "recipes/vm.json"}]' none
growth_case "an editor's extension in another case" '.contributes.customEditors[0].extensions = [".KQ"]' none
# growth_pair <name> <old manifest filter> <old recipe filter> <new manifest filter> <new recipe filter> <expected>: two
# manifests made from the base, each with its recipe beside it.
growth_pair() {
    local side
    for side in old new; do
        rm -rf "$T/g/$side"
        mkdir -p "$T/g/$side/recipes"
    done
    jq "$2" "$B" >"$T/g/old/orca-plugin.json"
    jq "$3" "$T/g/base/recipes/vm.json" >"$T/g/old/recipes/vm.json"
    jq "$4" "$B" >"$T/g/new/orca-plugin.json"
    jq "$5" "$T/g/base/recipes/vm.json" >"$T/g/new/recipes/vm.json"
    release growth "$T/g/old/orca-plugin.json" "$T/g/new/orca-plugin.json"
    if [ "$6" = none ]; then
        same "0 false" "$CODE $(jq -r .grows <<<"$OUT")" "growth: $1 — no growth ($OUT $ERR)"
    else
        same "4 true $6" "$CODE $(jq -r '.grows, ([.capabilities[], (.execution // empty), .contributions[]] | join(","))' <<<"$OUT" | paste -sd' ')" \
            "growth: $1 — grows: $6"
    fi
}
growth_pair "keys Mod+I and Mod+ı (toUpperCase of a dotless i is I)" '.contributes.keybindings[0].key = "Mod+I"' . \
    '.contributes.keybindings[0].key = ("Mod+" + ([305] | implode))' . none
growth_pair "keys Mod+Space and Mod+ſpace (toUpperCase of a long s is S)" '.contributes.keybindings[0].key = "Mod+Space"' . \
    '.contributes.keybindings[0].key = ("Mod+" + ([383] | implode) + "pace")' . none
growth_pair "keys Mod+I and Mod+J" '.contributes.keybindings[0].key = "Mod+I"' . '.contributes.keybindings[0].key = "Mod+J"' . keybindings
growth_pair "keys with ideographic spaces around the parts (trimmed)" . . \
    '.contributes.keybindings[0].key = ([12288] | implode) + "Mod+Shift" + ([12288] | implode) + "+K"' . none
growth_pair "editor names Ä.demo and ä.demo (toLowerCase)" '.contributes.customEditors[0].extensions = ["Ä.demo"]' . \
    '.contributes.customEditors[0].extensions = ["ä.demo"]' . none
growth_pair "editor names İ.x and i̇.x (toLowerCase of a dotted capital I is two code points)" \
    '.contributes.customEditors[0].extensions = [([105, 775] | implode) + ".x"]' . \
    '.contributes.customEditors[0].extensions = [([304] | implode) + ".x"]' . none
growth_pair "editor names ä.demo and ö.demo" '.contributes.customEditors[0].extensions = ["ä.demo"]' . \
    '.contributes.customEditors[0].extensions = ["ö.demo"]' . customEditors
growth_pair "editor names σ.demo and Σ.demo — compared as written (Final_Sigma): a growth Orca does not see, the cautious side" \
    '.contributes.customEditors[0].extensions = ["σ.demo"]' . '.contributes.customEditors[0].extensions = ["Σ.demo"]' . customEditors
growth_pair "the same recipe whose id ends in a line break on both sides (Orca refuses both: every recipe new)" \
    . '.id = "dev-vm\n"' . '.id = "dev-vm\n"' vmRecipes
# growth_raw <name> <recipe text> <expected>: the base manifest with a recipe file of exactly that text.
growth_raw() {
    rm -rf "$T/g/next"
    mkdir -p "$T/g/next/recipes"
    cp "$B" "$T/g/next/orca-plugin.json"
    printf '%s' "$2" >"$T/g/next/recipes/vm.json"
    release growth "$B" "$T/g/next/orca-plugin.json"
    if [ "$3" = none ]; then
        same "0 false" "$CODE $(jq -r .grows <<<"$OUT")" "growth: $1 — no growth ($OUT $ERR)"
    else
        same "4 true $3" "$CODE $(jq -r '.grows, ([.capabilities[], (.execution // empty), .contributions[]] | join(","))' <<<"$OUT" | paste -sd' ')" \
            "growth: $1 — grows: $3"
    fi
}
RECIPE_TEXT="$(jq -c . "$T/g/base/recipes/vm.json")"
growth_raw "the recipe as compact JSON (the same recipe)" "$RECIPE_TEXT" none
growth_raw "the recipe with \\u escapes for plain letters (JSON.parse reads them)" "${RECIPE_TEXT/\"Dev VM\"/\"\\u0044ev VM\"}" none
growth_raw "the recipe with schemaVersion 01 (JSON.parse refuses it, jq alone reads 1)" "${RECIPE_TEXT/\"schemaVersion\":1/\"schemaVersion\":01}" vmRecipes
growth_raw "the recipe after a BOM (JSON.parse refuses it)" "$(printf '\357\273\277')$RECIPE_TEXT" vmRecipes
growth_raw "the recipe with a NaN description (JSON.parse refuses it)" "${RECIPE_TEXT%\}},\"description\":NaN}" vmRecipes
growth_raw "the recipe written twice (JSON.parse refuses two values)" "$RECIPE_TEXT$RECIPE_TEXT" vmRecipes
growth_raw "the recipe with a surrogate pair escape in its name — unreadable here, the cautious side" \
    "${RECIPE_TEXT/\"Dev VM\"/\"Dev VM $(printf '\\u%s\\u%s' d83d de00)\"}" vmRecipes
growth_case "an editor's new extension" '.contributes.customEditors[0].extensions += [".kq2"]' customEditors
growth_case "an editor offered only as an option" '.contributes.customEditors[0].priority = "option"' none
growth_case "an editor's content kind" '.contributes.customEditors[0].contentKind = "bytes"' customEditors
growth_case "a theme (data)" '.contributes.themes += [{id: "t2", title: "T2", path: "t2.json"}]' none
growth_case "all at once" '.capabilities += [{kind: "agent:launch"}] | .contributes.panels += [{id: "p2", title: "P2", entry: "p2.tsx"}] | .contributes.settings[0].title = "x"' \
    "agent:launch,panels,settings"
jq '.execution = "sandboxed-ui"' "$B" >"$T/g/base/lower.json"
release growth "$T/g/base/lower.json" "$B"
same "4 trusted-worker" "$CODE $(jq -r .execution <<<"$OUT")" "growth: a higher execution profile"
jq '.manifestVersion = 1' "$B" >"$T/g/base/v1.json"
release growth "$T/g/base/v1.json" "$B"
check "growth: a format 1 manifest is an error, never «no growth» (exit $CODE)" eval '[ "$CODE" = 1 ] && [ -z "$OUT" ]'
jq '.contributes.statusBarItems[0].text = "кит!"' "$B" >"$T/g/base/grown.json"
failing jq '.grows' growth "$B" "$T/g/base/grown.json"
check "growth: a jq that fails reading the result is an error, never «no growth», and prints no result (exit $CODE: $OUT)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "итог сверки согласия" && [ -z "$OUT" ]'
growth_case "the base again (the next recipe is the base's)" '.' none
failing jq-part 'def command:' growth "$B" "$T/g/next/orca-plugin.json"
check "growth: a jq that fails reading a recipe is an error, never «unreadable» (exit $CODE: $OUT)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "jq не прочитал рецепт" && [ -z "$OUT" ]'
# The manifests as JSON.parse reads them.
{ printf '\357\273\277'; cat "$B"; } >"$T/g/next/orca-plugin.json"
release growth "$B" "$T/g/next/orca-plugin.json"
check "growth: a manifest after a BOM is not JSON for JSON.parse: an error (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "JSON.parse" && [ -z "$OUT" ]'
jq . "$B" | sed 's/"manifestVersion": 2/"manifestVersion": 02/' >"$T/g/next/orca-plugin.json"
release growth "$B" "$T/g/next/orca-plugin.json"
check "growth: a manifest with 02 is not JSON for JSON.parse (jq alone reads 2): an error (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "JSON.parse" && [ -z "$OUT" ]'
jq '.description = "XSURROGATEX"' "$B" | sed 's/XSURROGATEX/a lone \\ud800/' >"$T/g/next/orca-plugin.json"
release growth "$B" "$T/g/next/orca-plugin.json"
same '4 true [] ["new: \\uD800-\\uDFFF"]' "$CODE $(jq -r .grows <<<"$OUT") $(jq -c .contributions <<<"$OUT") $(jq -c .uncertain <<<"$OUT")" \
    "growth: a manifest with a \\uD800 escape (JavaScript keeps a lone surrogate, jq cannot): uncertain, counted as growth"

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
# A failing git is an error, never «clean», «on master» or «no branch».
for word in "status --porcelain" "symbolic-ref" "for-each-ref" "rev-list --first-parent"; do
    failing git "$word" prepare 0.2.0
    refused "prepare when git $word fails: an error" "ошибка" 1
done
touch "$FAKE/tests-red"
TESTS_BEFORE="$(count "$FAKE/tests.calls")"
release prepare 0.2.0
same 4 "$CODE" "prepare with red tests: exit 4 ($ERR)"
check "… the message says the tests failed" contains "$ERR" "тесты master не прошли"
same "$((TESTS_BEFORE + 1)) $KW" "$(count "$FAKE/tests.calls") $(tail -n 1 "$FAKE/tests.calls" | cut -d' ' -f1)" \
    "… the tests ran once, in the checkout itself"
same "none " "$(ref refs/heads/release/v0.2.0) $(prs release/v0.2.0)" "… no branch release/v0.2.0 on origin, no pull request"
rm "$FAKE/tests-red"
BEFORE="$(state)"
release withdraw 0.2.0
refused "withdraw before any publish" "нет ветки catalog"
mv "$FAKE/issues/7" "$FAKE/issue-7.away"
BEFORE="$(state)"
release prepare 0.2.0
refused "prepare when gh cannot name a task's title: an error before the tests" "#7" 1
mv "$FAKE/issue-7.away" "$FAKE/issues/7"

echo "# prepare and verify: the first release"
release prepare 0.2.0
same 0 "$CODE" "prepare 0.2.0: exit 0 ($ERR)"
REL="$(ref refs/heads/release/v0.2.0)"
same "$MASTER0" "$(git -C "$KW" rev-parse "$REL^")" "the release commit sits on master"
same $'agent-queue-kit: выпуск 0.2.0\n\nRelease-Access: first' "$(git -C "$KW" log -1 --format=%B "$REL")" \
    "… its message: the subject and Release-Access first"
same $'CHANGES.md\norca-plugin.json' "$(git -C "$KW" diff --name-only "$MASTER0" "$REL")" "… it changes only CHANGES.md and orca-plugin.json"
same '1 1 -  "version": "0.1.0",|+  "version": "0.2.0",' \
    "$(git -C "$KW" diff --numstat "$MASTER0" "$REL" -- orca-plugin.json | cut -f1,2 | tr '\t' ' ') $(git -C "$KW" diff -U0 "$MASTER0" "$REL" -- orca-plugin.json | grep '^[-+] ' | paste -sd'|')" \
    "… the manifest: only its version line, the rest as it was written"
git -C "$KW" show "$REL:CHANGES.md" >"$T/changes"
same "## 0.2.0 — $(date -u +%Y-%m-%d)" "$(grep '^## ' "$T/changes")" "… CHANGES.md: the section of 0.2.0, dated"
same $'- Задача номер 5 (#5)\n- Задача номер 7 (#7)' "$(grep '^- ' "$T/changes")" \
    "… the queue tasks merged since the beginning, in merge order, each once; other merges are not tasks"
check "… the header of CHANGES.md stays on top" eval '[ "$(head -n 1 "$T/changes")" = "# Что нового в agent-queue-kit" ]'
same '1 acme/agent-queue-kit master release/v0.2.0 agent-queue-kit: выпуск 0.2.0 OPEN' \
    "$(jq -r '.[0] | "\(.number) \(.repo) \(.baseRefName) \(.head) \(.title) \(.state)"' "$FAKE/prs.json")" \
    "the pull request: release/v0.2.0 into master of the repository of the config"
check "… its body: what is new, «first release», verify and the merge command with the release commit" \
    eval 'grep -qF -- "- Задача номер 7 (#7)" "$FAKE/pr-body-1" && grep -q "Первый выпуск" "$FAKE/pr-body-1" && grep -qF "bin/release verify 0.2.0" "$FAKE/pr-body-1" && grep -qF -- "--match-head-commit $REL" "$FAKE/pr-body-1"'
check "… the result names the pull request" contains "$OUT" "https://github.com/acme/agent-queue-kit/pull/1"
same "$MASTER0 master " "$(git -C "$KW" rev-parse HEAD) $(git -C "$KW" symbolic-ref --short HEAD) $(git -C "$KW" status --porcelain --untracked-files=all)" \
    "the checkout is untouched: master, the same HEAD, clean"
check "… and no local branch release/v0.2.0" not git -C "$KW" rev-parse -q --verify refs/heads/release/v0.2.0
BEFORE="$(state)"
TESTS_BEFORE="$(count "$FAKE/tests.calls")"
release verify 0.2.0
same 0 "$CODE" "verify 0.2.0 before the merge: exit 0 ($ERR)"
check "… it names the merge command with the release commit" contains "$OUT" "--merge --match-head-commit $REL"
same "$BEFORE" "$(state)" "… and changes nothing"
release prepare 0.2.0
same 0 "$CODE" "prepare 0.2.0 again on the same master: exit 0 ($ERR)"
check "… already prepared: the branch as it was, the description of its pull request refreshed, no tests" \
    eval 'contains "$OUT" "уже подготовлен" && [ "$(ref refs/heads/release/v0.2.0)" = "$REL" ] && [ "$(count "$FAKE/pr-edits")" = 1 ] && [ "$(count "$FAKE/tests.calls")" = "$TESTS_BEFORE" ]'
touch "$FAKE/pr-fail"
release prepare 0.2.1
same 1 "$CODE" "prepare when gh pr create fails: an error ($ERR)"
same "none" "$(ref refs/heads/release/v0.2.1)" "… the branch it pushed is removed again"
rm "$FAKE/pr-fail"

echo "# publish: only the merge of the release pull request, with what prepare checked"
BEFORE="$(state)"
release publish
refused "publish before the release is merged" "нет влитого PR выпуска 0.1.0"
# A commit on master that looks like a release commit, without a pull request: not a release.
git -C "$KW" fetch -q origin
git -C "$KW" merge -q --ff-only "origin/release/v0.2.0"
git -C "$KW" push -q origin master
BEFORE="$(state)"
release publish
refused "publish of a release commit pushed to master without its merge" "нет влитого PR выпуска 0.2.0"
git -C "$KW" reset -q --hard "$MASTER0"
git -C "$KW" push -q -f origin master
# A merge commit of the release commit that is not the merge of its pull request.
git -C "$KW" merge -q --no-ff -m "Merge branch release/v0.2.0" "origin/release/v0.2.0"
git -C "$KW" push -q origin master
BEFORE="$(state)"
release publish
refused "publish of a merge no pull request made" "не merge-коммит влитого PR"
git -C "$KW" reset -q --hard "$MASTER0"
git -C "$KW" push -q -f origin master
merge_release 0.2.0
R1="$MERGED"
queue_merge 9 17
same "0.2.0" "$(jq -r .version "$KW/orca-plugin.json")" "master moved on after the release merge, still 0.2.0"
BEFORE="$(state)"
failing git "rev-list --first-parent" publish
refused "publish when git cannot list the first parents: an error, never «the end of the history»" "ошибка" 1
touch "$FAKE/tests-red"
TESTS_BEFORE="$(count "$FAKE/tests.calls")"
release publish
same 4 "$CODE" "publish with red tests of the release commit: exit 4 ($ERR)"
check "… the message says the tests failed" contains "$ERR" "тесты коммита выпуска"
read -r tested_dir tested_version tested_head <<<"$(tail -n 1 "$FAKE/tests.calls")"
same "$((TESTS_BEFORE + 1)) $R1 -" "$(count "$FAKE/tests.calls") $tested_version $tested_head" \
    "… the tests ran once, in a git archive copy of the release merge (VERSION filled in, no .git)"
check "… not in the checkout ($tested_dir)" eval '[ "$tested_dir" != "$KW" ]'
same "none none 0" "$(ref refs/tags/v0.2.0) $(ref refs/heads/catalog) $(count "$FAKE/orca.calls")" \
    "… no tag, no catalog, Orca not asked"
rm "$FAKE/tests-red"
touch "$FAKE/reject-push"
release publish
same 1 "$CODE" "publish when origin refuses the push: an error ($ERR)"
same "none none" "$(ref refs/tags/v0.2.0) $(ref refs/heads/catalog)" "… neither the tag nor the catalog (one atomic push)"
rm "$FAKE/reject-push"
echo release-entry >"$FAKE/orca-fail"
release publish
same "1 none none" "$CODE $(ref refs/tags/v0.2.0) $(ref refs/heads/catalog)" "publish when orca plugin release-entry fails: an error, nothing pushed"
rm "$FAKE/orca-fail"
release publish
same 0 "$CODE" "publish: exit 0 ($ERR)"
same "$R1" "$(ref 'refs/tags/v0.2.0^{commit}')" "the tag v0.2.0 is the merge of the release pull request, not master's tip"
same "$R1" "$(tail -n 1 "$FAKE/orca.heads")" \
    "Orca's release-entry read a folder checked out at the release merge"
check "Orca's validate checked the new catalog before the push" grep -q '^plugin validate .*orca-catalog.json --json$' "$FAKE/orca.calls"
catalog >"$T/catalog.json"
same "2 agent-queue-kit acme 1 acme.agent-queue-kit git $ORIGIN_URL catalog" \
    "$(jq -r '[.catalogVersion, .name, .owner, (.plugins | length), .plugins[0].id, .plugins[0].source.kind, .plugins[0].source.url, .plugins[0].source.ref] | join(" ")' "$T/catalog.json")" \
    "the catalog: format 2, the owner of the repository, one plugin <owner in lower case>.agent-queue-kit, origin's URL as written, ref catalog"
same "0.2.0 $R1 trusted-worker" "$(jq -r '.plugins[0].releases | map("\(.version) \(.commit) \(.execution)") | join(",")' "$T/catalog.json")" \
    "… one release: 0.2.0 of the release merge, Orca's entry"
check "… its content hash is Orca's (64 hex digits)" eval '[[ "$(jq -r ".plugins[0].releases[0].contentHash" "$T/catalog.json")" =~ ^[0-9a-f]{64}$ ]]'
same "orca-catalog.json" "$(git --git-dir="$ORIGIN" ls-tree --name-only catalog)" "the branch catalog holds only orca-catalog.json"
check "a bare orca never ran" not test -e "$FAKE/bare-orca"
BEFORE="$(state)"
release publish
refused "publish again" "уже опубликован"
failing jq 'any(.plugins[] | select(.id == $id) | .releases[]; .version == $v)' publish
refused "publish again when jq fails looking the release up in the catalog: an error, never «not listed»" "jq не прочитал" 1

echo "# prepare: growth of consent against the published release"
TESTS_BEFORE="$(count "$FAKE/tests.calls")"
on_master "a setting renamed" '.contributes.settings[0].title = "Интервал, минут"'
BEFORE="$(state)"
release prepare 0.3.0
refused "prepare with a changed setting" "settings"
check "… it names the release compared and the flag" eval 'contains "$ERR" "против 0.2.0" && contains "$ERR" "--new-access"'
failing jq '.grows' prepare 0.3.0
refused "prepare when jq fails reading the consent check: an error before the tests, no branch, no pull request" "итог сверки согласия" 1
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
on_master "a recipe's command changed" '.create = "make vm2"' recipes/dev-vm.json
BEFORE="$(state)"
release prepare 0.3.0
refused "prepare with a changed VM recipe command (read from the files of both commits)" "vmRecipes"
undo_master
on_master "a recipe command after NEL" '.create = (([133] | implode) + "make vm")' recipes/dev-vm.json
BEFORE="$(state)"
release prepare 0.3.0
refused "prepare with a recipe command after NEL (U+0085 is not trimmed: another command for Orca)" "vmRecipes"
undo_master
on_master "a recipe renamed" '.name = "Dev VM, Linux" | .description = "Машина разработки"' recipes/dev-vm.json
on_master "a panel retitled" '.contributes.panels[0].title = "Кит агентов"'
release prepare 0.3.0
same 0 "$CODE" "prepare with a new panel title under the same id and a renamed VM recipe: no growth, prepared ($ERR)"
check "… its pull request says the access does not grow" eval 'last_body | grep -q "Доступ не растёт"'
REL3="$(ref refs/heads/release/v0.3.0)"
same "Release-Access: same" "$(git -C "$KW" log -1 --format=%b "$REL3" | grep Release-Access)" "… Release-Access same"

echo "# the base moved after prepare: verify and publish refuse, prepare again"
queue_merge 11 19
on_master "a capability more on master" '.capabilities += [{kind: "terminal:read"}]'
BEFORE="$(state)"
release verify 0.3.0
refused "verify after master moved" "база ушла"
merge_release 0.3.0
# shellcheck disable=SC2034 # read by the eval in check
STALE="$MERGED"
same "0.3.0" "$(jq -r .version "$KW/orca-plugin.json")" "the release pull request got merged anyway, with terminal:read and task #11 from master"
BEFORE="$(state)"
release publish
refused "publish of a release merged onto a base that moved after prepare" "база ушла после prepare"
release prepare 0.4.0
refused "prepare of the next version while 0.3.0 is merged stale" "bin/release prepare 0.3.0"
release prepare 0.3.0
refused "prepare 0.3.0 again: terminal:read grows consent" "terminal:read"
release prepare 0.3.0 --new-access
same 0 "$CODE" "prepare 0.3.0 again with --new-access: prepared on the current master ($ERR)"
REL3="$(ref refs/heads/release/v0.3.0)"
same "$(git -C "$KW" rev-parse HEAD)" "$(git -C "$KW" rev-parse "$REL3^")" "… the new release commit sits on master's tip"
same "CHANGES.md" "$(git -C "$KW" diff --name-only HEAD "$REL3")" "… it changes only CHANGES.md (the version is 0.3.0 already)"
git -C "$KW" show "$REL3:CHANGES.md" >"$T/changes"
same $'## 0.3.0\n## 0.2.0' "$(grep '^## ' "$T/changes" | cut -d' ' -f1,2)" "… one section of 0.3.0, on top of 0.2.0"
same $'- Задача номер 9 (#9)\n- Задача номер 11 (#11)\n- Задача номер 5 (#5)\n- Задача номер 7 (#7)' "$(grep '^- ' "$T/changes")" \
    "… with the task merged in the window (#11)"
same "Release-Access: new" "$(git -C "$KW" log -1 --format=%b "$REL3" | grep Release-Access)" "… Release-Access new"
same "2:MERGED 3:OPEN" "$(prs release/v0.3.0)" "… a new pull request (the merged one cannot be reopened)"
check "… its body names the growth" eval 'last_body | grep -q "terminal:read"'
release verify 0.3.0
same 0 "$CODE" "verify the prepared-again 0.3.0 ($ERR)"
merge_release 0.3.0
R3="$MERGED"
release publish
same 0 "$CODE" "publish 0.3.0 ($ERR)"
same "$R3" "$(ref 'refs/tags/v0.3.0^{commit}')" "… the tag is the merge of the prepared-again release, not the stale merge"
check "… not the stale one" eval '[ "$R3" != "$STALE" ]'
same "0.3.0 0.2.0" "$(catalog | jq -r '.plugins[0].releases | map(.version) | join(" ")')" "the catalog lists the newest release first"

echo "# a pull request whose base moves before the merge: prepare renews it"
release prepare 0.4.0
same 0 "$CODE" "prepare 0.4.0 ($ERR)"
# shellcheck disable=SC2034 # read by the eval in check
OLD4="$(ref refs/heads/release/v0.4.0)"
queue_merge 13 21
BEFORE="$(state)"
release verify 0.4.0
refused "verify after a task got merged" "база ушла"
EDITS_BEFORE="$(count "$FAKE/pr-edits")"
release prepare 0.4.0
same 0 "$CODE" "prepare 0.4.0 again: renewed on the current master ($ERR)"
NEW4="$(ref refs/heads/release/v0.4.0)"
same "$(git -C "$KW" rev-parse HEAD)" "$(git -C "$KW" rev-parse "$NEW4^")" "… the branch now sits on master's tip"
check "… it replaced the old release commit" eval '[ "$NEW4" != "$OLD4" ]'
same "$((EDITS_BEFORE + 1)) 4:OPEN" "$(count "$FAKE/pr-edits") $(prs release/v0.4.0)" "… the same pull request, its description replaced"
same $'- Задача номер 13 (#13)' "$(git -C "$KW" show "$NEW4:CHANGES.md" | sed -n '/^## 0.4.0/,/^## 0.3.0/p' | grep '^- ')" \
    "… its task list has the task merged meanwhile"
release verify 0.4.0
same 0 "$CODE" "verify the renewed 0.4.0 ($ERR)"
TESTS_BEFORE="$(count "$FAKE/tests.calls")"
release prepare 0.4.0
same "0 $NEW4 $TESTS_BEFORE" "$CODE $(ref refs/heads/release/v0.4.0) $(count "$FAKE/tests.calls")" \
    "prepare 0.4.0 again on the same master, nothing changed: the same release commit, no tests ($ERR)"
# The open pull request of the branch retargeted to another base: a refusal before anything changes.
jq 'map(if .head == "release/v0.4.0" and .state == "OPEN" then .baseRefName = "develop" else . end)' "$FAKE/prs.json" >"$FAKE/prs.new"
mv "$FAKE/prs.new" "$FAKE/prs.json"
BEFORE="$(state)"
release prepare 0.4.0
refused "prepare with the open pull request of the branch retargeted to another base" "открыт PR не в master"
jq 'map(if .head == "release/v0.4.0" and .state == "OPEN" then .baseRefName = "master" else . end)' "$FAKE/prs.json" >"$FAKE/prs.new"
mv "$FAKE/prs.new" "$FAKE/prs.json"
# The previous release withdrawn before the merge: the catalog offers 0.2.0 again, over which terminal:read grows.
release withdraw 0.3.0
same 0 "$CODE" "withdraw 0.3.0 while 0.4.0 waits for its merge ($ERR)"
BEFORE="$(state)"
release verify 0.4.0
refused "verify after 0.3.0 was withdrawn: the release grows over 0.2.0 and says Release-Access same" "без --new-access"
release prepare 0.4.0
refused "prepare 0.4.0 without --new-access then" "terminal:read"
EDITS_BEFORE="$(count "$FAKE/pr-edits")"
release prepare 0.4.0 --new-access
same 0 "$CODE" "prepare 0.4.0 --new-access: the release commit made again on the same master ($ERR)"
NEW4B="$(ref refs/heads/release/v0.4.0)"
check "… a new release commit, not the old one with only a new description" eval '[ "$NEW4B" != "$NEW4" ]'
same "$(git -C "$KW" rev-parse "$NEW4^") Release-Access: new" \
    "$(git -C "$KW" rev-parse "$NEW4B^") $(git -C "$KW" log -1 --format=%b "$NEW4B" | grep Release-Access)" "… on the same base, Release-Access new"
same "$((EDITS_BEFORE + 1)) 4:OPEN" "$(count "$FAKE/pr-edits") $(prs release/v0.4.0)" "… the same pull request, its head and description updated"
release verify 0.4.0
same 0 "$CODE" "verify the made-again 0.4.0 ($ERR)"
NEW4="$NEW4B"
# A commit added to the release branch by hand: not a release commit any more.
git -C "$KW" fetch -q origin
git -C "$KW" switch -q -c edit "origin/release/v0.4.0"
echo "edit" >>"$KW/CHANGES.md"
git -C "$KW" commit -q -am "a hand edit"
git -C "$KW" push -q origin HEAD:release/v0.4.0
git -C "$KW" switch -q master
git -C "$KW" branch -q -D edit
BEFORE="$(state)"
release verify 0.4.0
refused "verify of a release branch edited by hand" "не коммит выпуска"
release prepare 0.4.0
refused "prepare over a release branch edited by hand" "не коммит выпуска"
git -C "$KW" push -q -f origin "$NEW4:refs/heads/release/v0.4.0"
merge_release 0.4.0

echo "# publish: the catalog's source and Orca's check of the catalog"
git -C "$KW" remote set-url origin "$ORIGIN"
BEFORE="$(state)"
release publish
refused "publish with origin a local path" "не HTTPS и не SSH"
git config --global --add url."$ORIGIN".insteadOf "https://bot:secret-token@github.com/acme/agent-queue-kit.git"
git -C "$KW" remote set-url origin "https://bot:secret-token@github.com/acme/agent-queue-kit.git"
BEFORE="$(state)"
release publish
refused "publish with credentials in origin's URL" "учётные данные"
check "… the credentials are not printed" not contains "$ERR$OUT" "secret-token"
git -C "$KW" remote set-url origin "$ORIGIN_URL"
CATALOG_GOOD="$(ref refs/heads/catalog)"
# catalog_edit <jq filter>: the good catalog of origin changed by hand.
catalog_edit() {
    local blob tree
    blob="$(git --git-dir="$ORIGIN" show "$CATALOG_GOOD:orca-catalog.json" | jq "$1" | git --git-dir="$ORIGIN" hash-object -w --stdin)"
    tree="$(printf '100644 blob %s\torca-catalog.json\n' "$blob" | git --git-dir="$ORIGIN" mktree)"
    git --git-dir="$ORIGIN" update-ref refs/heads/catalog "$(git --git-dir="$ORIGIN" commit-tree "$tree" -p "$CATALOG_GOOD" -m edit)"
}
catalog_edit '.plugins[0].source.ref = "main"'
BEFORE="$(state)"
release publish
refused "publish when the catalog's entry has another ref" "поправьте каталог вручную"
catalog_edit '.plugins[0].source.url = "git@github.com:other/agent-queue-kit.git"'
BEFORE="$(state)"
release publish
refused "publish when the catalog's entry names another repository" "другой репозиторий"
git --git-dir="$ORIGIN" update-ref refs/heads/catalog "$CATALOG_GOOD"
BEFORE="$(state)"
failing jq 'type == "object" and .kind == "git" and .ref == $ref and (has("path") | not) and (.url | type) == "string"' publish
refused "publish when jq fails checking the source of the catalog's entry: an error, never «fix the catalog»" "jq не прочитал источник" 1
catalog_edit '.owner = "bad owner!"'
REFS_BEFORE="$(git --git-dir="$ORIGIN" for-each-ref --format='%(refname) %(objectname)')"
release publish
same 4 "$CODE" "publish when Orca refuses the new catalog: exit 4 ($ERR)"
check "… Orca's reason is named" contains "$ERR" "owner"
same "$REFS_BEFORE" "$(git --git-dir="$ORIGIN" for-each-ref --format='%(refname) %(objectname)')" "… origin's refs unchanged"
git --git-dir="$ORIGIN" update-ref refs/heads/catalog "$CATALOG_GOOD"
REFS_BEFORE="$(git --git-dir="$ORIGIN" for-each-ref --format='%(refname) %(objectname)')"
failing jq 'if .ok == true and .result.valid == true and .result.kind == "catalog" then "valid" else "other" end' publish
check "publish when jq fails reading Orca's answer about the catalog: an error, never «Orca refuses it» (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "jq не прочитал ответ orca plugin validate"'
same "$REFS_BEFORE" "$(git --git-dir="$ORIGIN" for-each-ref --format='%(refname) %(objectname)')" "… origin's refs unchanged"
git config --global --add url."$ORIGIN".insteadOf "git@github.com:ACME/Agent-Queue-Kit"
git -C "$KW" remote set-url origin "git@github.com:ACME/Agent-Queue-Kit"
release publish
same 0 "$CODE" "publish 0.4.0, origin written in another spelling of the same repository ($ERR)"
same "0.4.0 0.2.0" "$(catalog | jq -r '.plugins[0].releases | map(.version) | join(" ")')" "… the catalog lists 0.4.0 and 0.2.0 (0.3.0 withdrawn), newest first"
same "$ORIGIN_URL" "$(catalog | jq -r '.plugins[0].source.url')" "… the entry keeps its source"
git -C "$KW" remote set-url origin "$ORIGIN_URL"

echo "# withdraw"
release withdraw 0.4.0
same 0 "$CODE" "withdraw 0.4.0 ($ERR)"
same "0.2.0" "$(catalog | jq -r '.plugins[0].releases | map(.version) | join(" ")')" "… the catalog lists 0.2.0"
check "… its tag stays" test "$(ref 'refs/tags/v0.4.0^{commit}')" != none
BEFORE="$(state)"
release withdraw 0.4.0
refused "withdraw of a release not in the catalog" "нет выпуска 0.4.0"
release publish
refused "publish of a withdrawn version" "отозван"
release withdraw 0.2.0
same "0 []" "$CODE $(catalog | jq -c .plugins)" "withdraw of the last release removes the plugin's entry; Orca accepts the empty catalog"

finish
