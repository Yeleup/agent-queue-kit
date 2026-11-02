#!/usr/bin/env bash
# agent-queue install | init | doctor [--all] — setting up the kit and a project, and checking both. Run through
# bin/agent-queue (it sets PATH and passes AQ_KIT, the kit this command runs from). None of them needs a project's
# config to start; init creates one, doctor reports a missing one. -h or --help never reaches this script:
# bin/agent-queue prints the command's help (lib/help.sh) and runs nothing.
#
#   install        links ~/.local/bin/agent-queue → current/bin/agent-queue and each skill of SKILLS,
#                  ~/.claude/skills/<skill> → current/skill/<skill>, of the activated version (bin/activate): the
#                  coordinator skill agent-queue and the start skill agent-queue-start; copies the watchdog units into
#                  ~/.config/systemd/user/ (daemon-reload when they changed). The global CLAUDE.md and AGENTS.md are not
#                  touched. A repeat changes nothing. Exit 0 or 1.
#   init           in the main checkout of a project, on its base branch: creates what is missing and never overwrites
#                  the owner's files — .agent-queue/config.json and task-rules.md from the templates (repo and
#                  base_branch from gh and git), the labels, the path in ~/.config/agent-queue-kit/projects — then prints
#                  the commands for the owner. It commits nothing and creates nothing in Orca or systemd; a repeat
#                  finishes an interrupted run. Exit 0 or 1.
#   doctor [--all] changes nothing; one line per check: «ок», «!!» (to fix) or «--» (not applicable). --all: every project
#                  of the projects file, one line «ещё на своей копии» for a project without a config. Exit 0: all is
#                  well, 4: something to fix, 1: an error.
#
# Environment for tests: AGENT_QUEUE_KIT_HOME (~/.local/share/agent-queue-kit), AGENT_QUEUE_PROJECTS (the projects file).
set -euo pipefail
shopt -s inherit_errexit

KIT="${AQ_KIT:?run through agent-queue}"
# shellcheck source=lib/config.sh
. "$KIT/lib/config.sh"
KIT_HOME="${AGENT_QUEUE_KIT_HOME:-$HOME/.local/share/agent-queue-kit}"
PROJECTS="${AGENT_QUEUE_PROJECTS:-$HOME/.config/agent-queue-kit/projects}"
BIN_LINK="$HOME/.local/bin/agent-queue"
SKILL_DIR="$HOME/.claude/skills"
# The skills install links: the coordinator's and the start skill of a new project's MVP (docs/autopilot.md).
SKILLS=(agent-queue agent-queue-start)
UNIT_DIR="$HOME/.config/systemd/user"
UNITS=(agent-queue-watchdog@.service agent-queue-watchdog@.timer)
LABELS=(agent agent:in-progress agent:blocked)
PRECHECK='"$HOME/.local/bin/agent-queue" has-work'

die() {
    printf '[agent-queue] ERROR: %s\n' "$*" >&2
    exit 1
}
tilde() { printf '%s' "${1/#"$HOME"/\~}"; }

# --- install ---------------------------------------------------------------------------------------------------------

# link <link> <target>: the link points at target; a link elsewhere is replaced, anything else at <link> is refused.
link() {
    local path="$1" target="$2"
    if [ -L "$path" ] && [ "$(readlink "$path")" = "$target" ]; then
        printf 'уже стоит  %s → %s\n' "$(tilde "$path")" "$(tilde "$target")"
        return 0
    fi
    [ ! -e "$path" ] || [ -L "$path" ] || die "$path exists and is not a link: move it away, agent-queue install does not overwrite it."
    mkdir -p "$(dirname "$path")"
    ln -sfn "$target" "$path.agent-queue.tmp"
    mv -T "$path.agent-queue.tmp" "$path"
    printf 'поставлено %s → %s\n' "$(tilde "$path")" "$(tilde "$target")"
}

cmd_install() {
    local current="$KIT_HOME/current" unit skill changed=0 pending="$UNIT_DIR/.agent-queue-reload-pending"
    [ -L "$current" ] && [ -x "$current/bin/agent-queue" ] \
        || die "No activated version in $KIT_HOME: run bin/activate from the kit's working copy first."
    link "$BIN_LINK" "$current/bin/agent-queue"
    for skill in "${SKILLS[@]}"; do
        link "$SKILL_DIR/$skill" "$current/skill/$skill"
    done
    mkdir -p "$UNIT_DIR"
    for unit in "${UNITS[@]}"; do
        if cmp -s "$current/watchdog/$unit" "$UNIT_DIR/$unit"; then
            printf 'уже стоит  %s\n' "$(tilde "$UNIT_DIR/$unit")"
        else
            cp "$current/watchdog/$unit" "$UNIT_DIR/$unit.agent-queue.tmp"
            mv -f "$UNIT_DIR/$unit.agent-queue.tmp" "$UNIT_DIR/$unit"
            printf 'поставлено %s\n' "$(tilde "$UNIT_DIR/$unit")"
            changed=1
        fi
    done
    # A reload that failed is remembered (the marker file) and tried again by the next install, even with the same units.
    if [ "$changed" = 1 ] || [ -e "$pending" ]; then
        if systemctl --user daemon-reload 2>/dev/null; then
            rm -f "$pending"
            echo "systemd    daemon-reload"
        else
            : >"$pending"
            die "systemctl --user daemon-reload failed: run agent-queue install again in the graphical session (or the reload by hand)."
        fi
    fi
}

# --- init ------------------------------------------------------------------------------------------------------------

project_name() { basename "$1" | tr 'A-Z_. ' 'a-z---' | tr -cd 'a-z0-9-' | sed 's/^-*//'; }

# exists <path>: a file, a directory or a link (a dangling one too) is there.
exists() { [ -e "$1" ] || [ -L "$1" ]; }

# publish <temporary file> <path>: the file appears at <path> only if nothing is there (a hard link: atomic create if
# absent). Status 1 when something got there first — the owner's file is never overwritten.
publish() {
    # -T: a directory (or a link to one) at <path> makes this fail too, instead of a link put inside it.
    if ln -T -- "$1" "$2" 2>/dev/null; then
        rm -f "$1"
        return 0
    fi
    rm -f "$1"
    exists "$2" || die "Cannot create $2."
    return 1
}

# fill <template> <key=value>...: the template with {{key}} replaced by value, in one pass (a value is inserted as
# written, never read as a placeholder); a placeholder without a value is an error.
fill() {
    local template="$1" pair values='{}'
    shift
    for pair in "$@"; do
        values="$(jq -c --arg k "${pair%%=*}" --arg v "${pair#*=}" '. + {($k): $v}' <<<"$values")"
    done
    jq -Rjs --argjson v "$values" '
        ([match("\\{\\{([a-z_.]+)\\}\\}"; "g").captures[0].string] - ($v | keys)) as $missing
        | if ($missing | length) > 0 then error("no value for {{\($missing | unique | join("}}, {{"))}}") else . end
        | gsub("\\{\\{(?<key>[a-z_.]+)\\}\\}"; $v[.key])' "$template"
}

cmd_init() {
    local main top branch base repo project config rules labels_ok tmp listed
    main="$(aq_find_main)" || die "agent-queue init runs in the main checkout of a project."
    top="$(git rev-parse --show-toplevel)"
    [ "$top" = "$main" ] || die "agent-queue init runs in the main checkout ($main), not in a worktree."
    branch="$(git -C "$main" branch --show-current)"
    config="$main/.agent-queue/config.json"
    rules="$main/.agent-queue/task-rules.md"
    if exists "$config"; then
        base="$(jq -r '.base_branch // "master"' "$config")" || die "Cannot read $config."
    else
        base="$(git -C "$main" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
        base="${base#origin/}"
        if [ -z "$base" ]; then
            base="$(cd "$main" && gh repo view --json defaultBranchRef --jq .defaultBranchRef.name)" || die "Cannot tell the base branch."
        fi
    fi
    [ "$branch" = "$base" ] || die "agent-queue init runs on the base branch $base, the main checkout is on ${branch:-a detached HEAD}."
    # The projects file is read line by line with surrounding blanks dropped: a path it would read differently is refused.
    case "$main" in
        *$'\n'* | *$'\r'* | [[:space:]]* | *[[:space:]]) die "The path of the main checkout «$main» begins or ends with a blank or has a line break: the projects file cannot hold it." ;;
    esac
    mkdir -p "$main/.agent-queue"
    if exists "$config"; then
        printf 'уже было   .agent-queue/config.json\n'
    else
        # The repository from the checkout's own origin; gh only when the URL is not GitHub's (GH_REPO is unset anyway).
        repo="$(aq_origin_repo "$main")" || repo="$(cd "$main" && gh repo view --json nameWithOwner --jq .nameWithOwner)" \
            || die "Cannot tell the GitHub repository of $main."
        project="$(project_name "$main")"
        [ -n "$project" ] || die "Cannot make a project name of $(basename "$main")."
        tmp="$(mktemp "$main/.agent-queue/.config.XXXXXXXX")"
        jq --arg project "$project" --arg repo "$repo" --arg base "$base" '
            .project = "{{project}}" | .repo = "{{repo}}" | .base_branch = "{{base_branch}}" | .automation.name = "{{project}}: очередь агентов"
            | (.. | strings) |= (gsub("\\{\\{project\\}\\}"; $project) | gsub("\\{\\{repo\\}\\}"; $repo) | gsub("\\{\\{base_branch\\}\\}"; $base))' \
            "$KIT/templates/config.json" >"$tmp"
        if publish "$tmp" "$config"; then
            printf 'создано    .agent-queue/config.json   (repo %s, base %s — проверьте tests, data_rule, automation)\n' "$repo" "$base"
        else
            printf 'уже было   .agent-queue/config.json (появился, пока init спрашивал GitHub)\n'
        fi
    fi
    repo="$(jq -r .repo "$config")" || die "Cannot read $config."
    if exists "$rules"; then
        printf 'уже было   .agent-queue/task-rules.md\n'
    else
        tmp="$(mktemp "$main/.agent-queue/.task-rules.XXXXXXXX")"
        fill "$KIT/templates/task-rules.md" "project=$(jq -r .project "$config")" "tests.full=$(jq -r .tests.full "$config")" >"$tmp" \
            || die "Cannot fill $KIT/templates/task-rules.md."
        if publish "$tmp" "$rules"; then
            printf 'создано    .agent-queue/task-rules.md (заполните правила проекта)\n'
        else
            printf 'уже было   .agent-queue/task-rules.md\n'
        fi
    fi
    labels_ok=0
    if (cd "$main" && "$KIT/bin/agent-queue" setup-labels) 2>/dev/null; then
        labels_ok=1
        printf 'метки      %s — готовы\n' "${LABELS[*]}"
    else
        printf 'метки      не созданы (gh): повторите agent-queue init\n'
    fi
    mkdir -p "$(dirname "$PROJECTS")"
    listed="$(aq_projects "$PROJECTS")"
    if grep -qxF -- "$(realpath -m -- "$main")" <<<"$listed"; then
        printf 'список     %s — уже был %s\n' "$(tilde "$PROJECTS")" "$main"
    else
        # A last line without its line end gets one first: the new path never joins it.
        if [ -s "$PROJECTS" ] && [ -n "$(tail -c 1 "$PROJECTS")" ]; then printf '\n' >>"$PROJECTS"; fi
        printf '%s\n' "$main" >>"$PROJECTS"
        printf 'список     %s — добавлен %s\n' "$(tilde "$PROJECTS")" "$main"
    fi
    printf '\nДальше вручную:\n'
    printf '  1. запись итога тестов: %s и её вызов в tests.full (docs/test-result.md кита) — без неё задачи не вливаются\n' \
        "$(jq -r '.tests.recorder // "docker/test-result.sh"' "$config")"
    if [ "$(cd "$main" && "$KIT/bin/agent-queue" config entry_rule)" = boost ]; then
        printf '  2. правило входа:  agent-queue rules > .ai/guidelines/agent-queue.md  и boost:update командой проекта\n'
    else
        printf '  2. правило входа:  agent-queue rules  (пишет блок в CLAUDE.md и AGENTS.md)\n'
    fi
    printf '  3. закоммитить запись итога, .agent-queue/ и правило; проверить запись: полный прогон tests.full на закоммиченном\n'
    printf '     дереве, затем agent-queue test-result <SHA> — должен найти зелёный прогон\n'
    printf '  4. %s\n' "$(fill "$KIT/templates/orca-automation.txt" "automation.name=$(aq_shell_quote "$(jq -r .automation.name "$config")")" \
        "automation.trigger=$(aq_shell_quote "$(jq -r .automation.trigger "$config")")" "main=$(aq_shell_quote "$main")" \
        | sed '2,$s/^/     /')"
    printf '  5. systemctl --user enable --now "agent-queue-watchdog@$(systemd-escape --path %s).timer"\n' "$(aq_shell_quote "$main")"
    printf '  6. agent-queue doctor\n'
    [ "$labels_ok" = 1 ] || exit 1
}

# --- doctor ----------------------------------------------------------------------------------------------------------

PROBLEMS=0
ok() { printf '  ок   %s\n' "$*"; }
bad() {
    printf '  !!   %s\n' "$*"
    PROBLEMS=1
}
na() { printf '  --   %s\n' "$*"; }

doctor_kit() {
    local current version skill wrong=()
    current="$KIT_HOME/current"
    if [ ! -L "$current" ] || [ ! -x "$current/bin/agent-queue" ]; then
        bad "кит: нет активной версии в $(tilde "$KIT_HOME") — bin/activate из рабочей копии кита"
        return 0
    fi
    version="$(readlink "$current")"
    version="${version##*/}"
    if [ "$(readlink "$BIN_LINK" 2>/dev/null)" != "$current/bin/agent-queue" ] || [ ! -x "$BIN_LINK" ]; then
        wrong+=("команда $(tilde "$BIN_LINK")")
    fi
    for skill in "${SKILLS[@]}"; do
        if [ "$(readlink "$SKILL_DIR/$skill" 2>/dev/null)" != "$current/skill/$skill" ] || [ ! -f "$SKILL_DIR/$skill/SKILL.md" ]; then
            wrong+=("навык $skill")
        fi
    done
    if [ "${#wrong[@]}" = 0 ]; then
        ok "кит: активна версия ${version:0:12}, команда и навыки ${SKILLS[*]} установлены"
    else
        bad "кит: активна версия ${version:0:12}, но не указывают на неё или не на месте: $(printf '%s, ' "${wrong[@]}" | sed 's/, $//') — agent-queue install"
    fi
}

# orca_hooks <orca.yaml>: «archive setup» when the top-level mapping scripts has both keys with a value (inline, or a
# block scalar with at least one more-indented line); otherwise the keys it has, space-separated. A small reader of
# this shape, not of YAML: an empty, null or ~ value, a key nested deeper or outside scripts does not count.
orca_hooks() {
    awk '
        function indent(s) { match(s, /^ */); return RLENGTH }
        /^[[:space:]]*(#|$)/ { next }
        /^[^[:space:]]/ { in_scripts = ($0 ~ /^scripts:[[:space:]]*(#.*)?$/); child = -1; pending = ""; next }
        !in_scripts { next }
        {
            n = indent($0)
            if (pending != "" && n > pending_indent) { have[pending] = 1; pending = ""; next }
            pending = ""
            if (child < 0) child = n
            if (n != child) next
            if (match($0, /^ *(setup|archive):/)) {
                key = $0; sub(/^ */, "", key); sub(/:.*/, "", key)
                value = $0; sub(/^[^:]*:[[:space:]]*/, "", value); sub(/[[:space:]]+#.*$/, "", value); sub(/^#.*$/, "", value); sub(/[[:space:]]+$/, "", value)
                if (value ~ /^[|>][-+0-9]*$/) { pending = key; pending_indent = n }
                else if (value != "" && value != "~" && value != "null" && value != "\"\"" && value != "'"''"'") have[key] = 1
            }
        }
        END { out = ""; if (have["archive"]) out = "archive"; if (have["setup"]) out = out (out == "" ? "" : " ") "setup"; print out }' "$1"
}

# doctor_project <main>: the checks of one project; its config is read here.
doctor_project() {
    local main="$1" resolved repo name escaped auto label labels status latest version rule_out warnings seen recorder open
    printf '%s  %s\n' "$(basename "$main")" "$main"
    if [ ! -f "$main/.agent-queue/config.json" ]; then
        if [ -f "$main/.ai/skills/implement-review/queue.sh" ]; then na "ещё на своей копии очереди"; else bad "нет .agent-queue/config.json — agent-queue init"; fi
        return 0
    fi
    [ "${DOCTOR_KIT_DONE:-no}" = yes ] || doctor_kit
    if ! resolved="$(aq_config_resolve "$main" 2>/dev/null)"; then
        bad ".agent-queue/config.json не разобран: $(aq_config_check "$main/.agent-queue/config.json" | head -n 3 | tr '\n' ';')"
        return 0
    fi
    repo="$(jq -r .repo <<<"$resolved")"
    if labels="$(timeout 30 gh label list -R "$repo" --limit 200 --json name --jq '.[].name' 2>/dev/null)"; then
        seen="$(aq_origin_repo "$main" || (cd "$main" && timeout 30 gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null) || true)"
        status=ok
        [ "${seen,,}" = "${repo,,}" ] || status=repo
        for label in "${LABELS[@]}"; do grep -qxF -- "$label" <<<"$labels" || status="$status label:$label"; done
        if [ "$status" = ok ]; then ok "gh: $repo, метки ${LABELS[*]}"; else bad "gh: $repo — ${status} (repo: origin чекаута — «${seen:-ничего}»; метки: agent-queue setup-labels)"; fi
    else
        bad "gh: метки $repo не прочитаны (gh auth status)"
    fi
    warnings="$(aq_config_warnings "$main/.agent-queue/config.json" | tr '\n' ' ' || true)"
    if [ -s "$main/.agent-queue/task-rules.md" ] && [ -z "$warnings" ]; then
        ok ".agent-queue/config.json разобран, task-rules.md есть"
    elif [ -n "$warnings" ]; then
        bad ".agent-queue/config.json: неизвестные ключи ${warnings% } (не используются)"
    else
        bad ".agent-queue/task-rules.md нет или пуст"
    fi
    if rule_out="$(cd "$main" && "$KIT/bin/agent-queue" rules --check 2>&1)"; then
        ok "правило входа совпадает с шаблоном ($(jq -r .entry_rule <<<"$resolved"))"
    else
        bad "правило входа отличается: $(grep '^отличается' <<<"$rule_out" | sed 's/^отличается *//' | paste -sd, - | sed 's/,/, /g') — agent-queue rules"
    fi
    if [ -f "$main/orca.yaml" ] && [ "$(orca_hooks "$main/orca.yaml")" = "archive setup" ]; then
        ok "orca.yaml: setup и archive"
    else
        bad "orca.yaml: нет scripts.setup или scripts.archive (подготовка и удаление worktree)"
    fi
    name="$(jq -r .automation.name <<<"$resolved")"
    if auto="$(timeout 20 orca automations list --json 2>/dev/null | jq -c --arg n "$name" '[.result.automations[]? | select(.name == $n)] | first // empty')"; then
        if [ -z "$auto" ]; then
            bad "автоматизация «$name» не найдена — команду печатает agent-queue init"
        else
            status="$(jq -r --arg trigger "$(jq -r .automation.trigger <<<"$resolved")" --arg main "$main" --arg pre "$PRECHECK" --arg home "$HOME" '
                [ (if .enabled == true then empty else "выключена" end),
                  (if (.rrule // "" | gsub("\\s+"; " ")) == ($trigger | gsub("\\s+"; " ")) then empty else "расписание \(.rrule), в конфиге \($trigger)" end),
                  (if (.precheck.command // "") as $c | $c == $pre or $c == ($pre | sub("\\$HOME"; $home)) then empty else "проверка «\(.precheck.command // "нет")»" end),
                  (if .workspaceMode == "existing" then empty else "workspace-mode \(.workspaceMode)" end),
                  (if .reuseSession == false then empty else "не fresh-session" end),
                  (if (.runContext.path // (.workspaceId // "" | sub("^[^:]*::"; ""))) == $main then empty else "рабочая папка \(.runContext.path // .workspaceId)" end)
                ] | join("; ")' <<<"$auto")"
            if [ -z "$status" ]; then
                ok "автоматизация «$name»: включена, $(jq -r .rrule <<<"$auto"), проверка — ~/.local/bin/agent-queue has-work"
            else
                bad "автоматизация «$name»: $status"
            fi
        fi
    else
        bad "автоматизации Orca не прочитаны (orca automations list)"
    fi
    escaped="$(systemd-escape --path "$main" 2>/dev/null || true)"
    if [ -n "$escaped" ] && systemctl --user is-active --quiet "agent-queue-watchdog@$escaped.timer" 2>/dev/null; then
        ok "сторож: таймер agent-queue-watchdog@… активен"
    else
        bad "сторож: таймер agent-queue-watchdog@… не активен — systemctl --user enable --now \"agent-queue-watchdog@\$(systemd-escape --path $(aq_shell_quote "$main")).timer\""
    fi
    latest="$(find "$(jq -r .test_results_dir <<<"$resolved")" -name '*.json' -type f -printf '%T@ %p\n' 2>/dev/null | sort -n | tail -n 1 | cut -d' ' -f2- || true)"
    if [ -z "$latest" ]; then
        bad "итог тестов: в $(tilde "$(jq -r .test_results_dir <<<"$resolved")") ещё нет ни одного — запись не проверена: полный прогон $(jq -r .tests.full <<<"$resolved") на закоммиченном дереве, затем agent-queue test-result <SHA>"
    elif version="$(jq -r '.version // empty' "$latest" 2>/dev/null)" && { [ "$version" = 2 ] || [ "$version" = 3 ]; }; then
        ok "итог тестов: последний файл в $(tilde "$(jq -r .test_results_dir <<<"$resolved")") — версия $version"
    else
        bad "итог тестов: последний файл $(tilde "$latest") не версии 2 или 3 — запись итога по docs/test-result.md кита"
    fi
    status=0
    open="$(cd "$main" && "$KIT/bin/agent-queue" sync-open 2>/dev/null)" || status=$?
    case "$status" in
        0) bad "обновление основного чекаута до $(jq -r '.record.target[0:12]' <<<"$open") не завершено$([ "$(jq -r .abandoned <<<"$open")" = true ] && echo " и его никто не ведёт: координатор доведёт его до захвата задачи (agent-queue sync-open)" || echo ": идёт шаг 7 координатора")" ;;
        3) ;;
        *) bad "журнал обновлений основного чекаута не прочитан (agent-queue sync-open, код $status): посмотрите <cache_dir>/last-sync.json" ;;
    esac
    recorder="$(jq -r .tests.recorder <<<"$resolved")"
    if [ -f "$main/$recorder" ]; then
        ok "запись итога тестов: $recorder есть"
    else
        bad "запись итога тестов: нет $recorder — без неё ни одна задача не вольётся (docs/test-result.md кита)"
    fi
    if [ -f "$main/.ai/skills/implement-review/queue.sh" ]; then
        if grep -q '\.local/bin/agent-queue' "$main/.ai/skills/implement-review/queue.sh"; then
            bad "прослойка .ai/skills/implement-review/queue.sh на месте: удалить по чек-листу этапа 2"
        else
            bad "полная копия старой очереди в .ai/skills/implement-review рядом с конфигом кита: удалить при переходе"
        fi
    fi
}

cmd_doctor() {
    local main projects
    if [ "${1:-}" = --all ]; then
        [ -f "$PROJECTS" ] || die "No $PROJECTS: agent-queue init adds projects to it."
        # The kit once, whatever the projects: a list of projects still on their own copies says nothing about it.
        # The list is read first: a list that cannot be read is an error, never «no projects».
        projects="$(aq_projects "$PROJECTS")" || die "Cannot read $PROJECTS."
        printf 'кит  %s\n' "$(tilde "$KIT_HOME")"
        doctor_kit
        DOCTOR_KIT_DONE=yes
        while IFS= read -r main; do
            [ -n "$main" ] || continue
            doctor_project "$main"
        done <<<"$projects"
    elif [ -z "${1:-}" ]; then
        main="$(aq_find_main)" || die "agent-queue doctor runs in a checkout of a project, or with --all."
        doctor_project "$main"
    else
        die "usage: agent-queue doctor [--all]"
    fi
    [ "$PROBLEMS" = 0 ] || exit 4
}

case "${1:-}" in
    install) cmd_install ;;
    init) cmd_init ;;
    doctor) cmd_doctor "${2:-}" ;;
    *) die "usage: agent-queue install | init | doctor [--all]" ;;
esac
