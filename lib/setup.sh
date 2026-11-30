#!/usr/bin/env bash
# agent-queue install | init | update-automations | doctor [--all] — setting up the kit and a project, and checking both. Run through
# bin/agent-queue (it sets PATH and passes AQ_KIT, the kit this command runs from, AQ_COMMAND_TOOLS, the tool lists of
# its commands, and AQ_ORCA_CLI, the Orca CLI their word <orca-cli> stands for). None of them needs a project's config to
# start; init creates one, doctor reports a missing one. -h or --help never reaches this script: bin/agent-queue prints
# the command's help (lib/help.sh) and runs nothing.
#
#   install        links ~/.local/bin/agent-queue → current/bin/agent-queue and each skill of SKILLS,
#                  ~/.claude/skills/<skill> → current/skill/<skill>, of the activated version (bin/activate): the
#                  skill agent-queue of the agent of a task and the start skill agent-queue-start; copies the watchdog units into
#                  ~/.config/systemd/user/ (daemon-reload when they changed). The global CLAUDE.md and AGENTS.md are not
#                  touched. A repeat changes nothing. Then «Не хватает:» — what the machine lacks (machine_missing): the
#                  tools of every command (the lists require_tools of bin/agent-queue checks), codex and claude on PATH,
#                  the login of gh (gh auth status), a reachable Orca (orca status); one line when nothing. Exit 0 or 1,
#                  whatever the machine lacks.
#   init           in the main checkout of a project, on its base branch: creates what is missing and never overwrites
#                  the owner's files — .agent-queue/config.json and task-rules.md from the templates (repo and
#                  base_branch from gh and git), the labels, the path in ~/.config/agent-queue-kit/projects —, then the
#                  Orca automations of the project and the watchdog timer, and prints the steps left to the owner. The
#                  automations come from their templates (lib/automation.sh): the coordinators' (`automation` of the
#                  config, templates/orca-automation.txt) and the driver's of the autopilot «<project>: автопилот»
#                  (templates/orca-autopilot.txt), created only after `orca status` finds Orca reachable and
#                  `orca automations list` has no automation of that name, and counted only once the listing shows them.
#                  A name Orca would store otherwise — blanks at its ends, which Orca trims — is never created (init
#                  would not find it by that name and would create one more on every repeat): named, and exit 1; the
#                  owner fixes automation.name of the config.
#                  The coordinators' one is created disabled while tests.recorder of the config is missing from the main
#                  checkout, with the mark <cache_dir>/automation-disabled-by-init ({"name", "id", "updatedAt"} from
#                  Orca's answer to that create); a later init enables it once the recorder is there — only that very
#                  one, and only while it is disabled and untouched since (its updatedAt unchanged). Any other
#                  automation of that name stays as it is: a disabled one is named with its enable command, settings
#                  that differ from the template are named as doctor names them (a warning, not a failure). The timer
#                  agent-queue-watchdog@<escaped main>.timer is enabled and started (systemctl --user enable --now) after
#                  the automations, from the units install copied; one enabled and active already is left alone. It
#                  commits nothing. What it could not do — the labels, Orca unreachable or without its CLI, a create or
#                  enable that failed or was not confirmed, a name with blanks at its ends, a mark jq cannot read,
#                  systemctl --user not working, no units — is named, the rest is done, and it exits 1; a repeat
#                  finishes it (a disabled automation it could not mark is the owner's to enable: the line names the
#                  command; a name with blanks at its ends the owner fixes first). Exit 0 or 1.
#   update-automations
#                  in a checkout of a project: its two automations in Orca — the queue's (`automation` of the config) and
#                  the driver's «<project>: автопилот» — brought to their templates by `orca automations edit <id>`: the
#                  schedule, the agent, the working directory and its mode, the fresh session, the precheck and the prompt
#                  (a kit version with another prompt: rule v10, one agent per task). Never --enabled or --disabled:
#                  whether an automation runs stays as the owner left it, and the listing after the edit must show the
#                  template's settings and the same enabled. One like its template is left alone; a missing one is named
#                  (init creates it). doctor names this command for an automation that differs from its template.
#                  Exit 0, or 1 when something was not done (named).
#   doctor [--all] changes nothing; one line per check: «ок», «!!» (to fix) or «--» (not applicable). --all: every project
#                  of the projects file, one line «ещё на своей копии» for a project without a config; the kit and the
#                  machine (what install names under «Не хватает:», a «!!» line each) once. The automations are
#                  compared with their templates as init creates them. The setup of a task's worktree (doctor_setup) is
#                  the key worktree_setup of the config, as `agent-queue worktree-setup --check` reads it: its command,
#                  null (no setup), or «!!» when it is missing. The autopilot of an MVP (doctor_autopilot): every
#                  open MVP issue, its label agent:autopilot, its limits and counts (`agent-queue autopilot limits`) and,
#                  while one has the label, the stand of the acceptance (autopilot.app of the config; jq failing on it is
#                  an error) and the driver's automation; a project without an open MVP issue gets one «--» line. Exit
#                  0: all is well, 4: something to fix, 1: an error.
#
# The Orca CLI is the shim Orca puts into ~/.config/orca/linux-orca-cli-shim, never another `orca` (GNOME's screen reader).
# Environment for tests: AGENT_QUEUE_KIT_HOME (~/.local/share/agent-queue-kit), AGENT_QUEUE_PROJECTS (the projects file).
set -euo pipefail
shopt -s inherit_errexit

KIT="${AQ_KIT:?run through agent-queue}"
# shellcheck source=lib/config.sh
. "$KIT/lib/config.sh"
# shellcheck source=lib/automation.sh
. "$KIT/lib/automation.sh"
KIT_HOME="${AGENT_QUEUE_KIT_HOME:-$HOME/.local/share/agent-queue-kit}"
PROJECTS="${AGENT_QUEUE_PROJECTS:-$HOME/.config/agent-queue-kit/projects}"
BIN_LINK="$HOME/.local/bin/agent-queue"
SKILL_DIR="$HOME/.claude/skills"
# The skills install links: the skill of the agent of a task and the start skill of a new project's MVP (docs/autopilot.md).
SKILLS=(agent-queue agent-queue-start)
UNIT_DIR="$HOME/.config/systemd/user"
UNITS=(agent-queue-watchdog@.service agent-queue-watchdog@.timer)
LABELS=(agent agent:in-progress agent:blocked)
# The Orca CLI: the shim Orca puts into ~/.config/orca/linux-orca-cli-shim (bin/agent-queue puts that directory first on
# PATH). No other `orca` is ever run: on Linux the system's one is GNOME's screen reader, which takes any arguments and
# starts speaking.
ORCA_CLI="$HOME/.config/orca/linux-orca-cli-shim/orca"
# The mark of the coordinators' automation init created disabled for a missing test recorder, in the project's cache_dir.
DISABLED_MARK=automation-disabled-by-init
# The agents of the queue, which no command of the kit runs itself — Orca starts claude, the one agent of each task
# (rule v10); Codex reviews documents for the owner and accepts an MVP (review-doc, review-app): «<tool>|<what needs it>».
AGENTS=("codex|ревью документов и приёмка MVP (review-doc, review-app)" "claude|агенты задач очереди (их запускает Orca)")

die() {
    printf '[agent-queue] ERROR: %s\n' "$*" >&2
    exit 1
}
tilde() { printf '%s' "${1/#"$HOME"/\~}"; }

# --- Orca and the machine (install, init, doctor) --------------------------------------------------------------------

# limited <seconds> <command...>: the command with a time limit (timeout), or as it is on a machine without timeout.
limited() {
    local seconds="$1"
    shift
    if command -v timeout >/dev/null 2>&1; then timeout "$seconds" "$@"; else "$@"; fi
}

# orca_call <seconds> <arguments...>: the Orca CLI with a time limit. Status 0 only when it exits 0 with JSON whose ok is
# true; ORCA_OUT holds its answer, ORCA_ERR the reason of a failure in one line — Orca's own message when it gives one.
ORCA_OUT=""
ORCA_ERR=""
orca_call() {
    local seconds="$1" status=0 err
    shift
    ORCA_OUT="" ORCA_ERR=""
    if [ ! -x "$ORCA_CLI" ]; then
        ORCA_ERR="нет CLI Orca $(tilde "$ORCA_CLI")"
        return 1
    fi
    err="$(mktemp)" || die "Cannot create a temporary file."
    ORCA_OUT="$(limited "$seconds" "$ORCA_CLI" "$@" 2>"$err")" || status=$?
    if [ "$status" = 0 ] && jq -e '.ok == true' >/dev/null 2>&1 <<<"$ORCA_OUT"; then
        rm -f "$err"
        return 0
    fi
    ORCA_ERR="$(jq -r '.error.message // empty | tostring' 2>/dev/null <<<"$ORCA_OUT" | head -n 1)" || ORCA_ERR=""
    [ -n "$ORCA_ERR" ] || ORCA_ERR="$(grep -m 1 -v '^[[:space:]]*$' "$err")" || ORCA_ERR=""
    rm -f "$err"
    [ "$status" != 124 ] || ORCA_ERR="Orca не ответила за $seconds с"
    [ -n "$ORCA_ERR" ] || ORCA_ERR="orca: код $status"
    ORCA_ERR="${ORCA_ERR:0:200}"
    return 1
}

# orca_list: `orca automations list --json` into ORCA_OUT; status 1 (ORCA_ERR) when it fails or has no list.
orca_list() {
    orca_call 20 automations list --json || return 1
    jq -e '.result.automations | type == "array"' >/dev/null 2>&1 <<<"$ORCA_OUT" && return 0
    ORCA_ERR="в ответе нет списка автоматизаций"
    return 1
}

# orca_state: «ok» when the Orca CLI is there and `orca status --json` finds the runtime reachable, «missing» without the
# CLI, «down» otherwise.
orca_state() {
    if [ ! -x "$ORCA_CLI" ]; then
        echo missing
    elif orca_call 20 status --json && [ "$(jq -r '.result.runtime.reachable' 2>/dev/null <<<"$ORCA_OUT")" = true ]; then
        echo ok
    else
        echo down
    fi
}

# automation_named <list> <name>: the first automation of that name in a listing (orca_list), one JSON line; nothing when
# there is none; status 1 when the listing cannot be read.
automation_named() {
    jq -c --arg n "$2" '[.result.automations[] | select(.name == $n)] | first // empty' <<<"$1"
}

# orca_keeps_name <name>: «yes» when Orca stores that name of an automation as it is, «no» when it would change it —
# Orca trims a name as JavaScript's trim() does (these characters dropped at either end; a name of nothing else becomes
# «Untitled automation»); status 1 when jq fails.
orca_keeps_name() {
    local out
    out="$(jq -rn --arg n "$1" '"[\u0009-\u000d \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]" as $c
        | if ($n | test("\\A" + $c) or test($c + "\\z")) then "no" else "yes" end' 2>/dev/null)" || return 1
    case "$out" in
        yes | no) printf '%s\n' "$out" ;;
        *) return 1 ;;
    esac
}

# automation_settings <kind> <main> <name> <trigger>: the settings of the template of that automation (coordinators |
# driver), as aq_automation_settings gives them. A template that cannot be read is a broken kit copy: an error.
automation_settings() {
    local -a words=()
    if ! aq_automation_words words "$KIT" "$@" || ! aq_automation_settings "${words[@]}"; then
        die "Cannot read the template of the $1 automation in $KIT/templates: the kit copy is broken."
    fi
}

# command_label <key>: the commands a key of the tool lists of bin/agent-queue stands for, as the owner reads them.
command_label() {
    case "$1" in
        queue) echo "команды очереди" ;;
        watchdog) echo "сторож (agent-queue watchdog)" ;;
        setup) echo "install, init, update-automations, doctor" ;;
        review-doc-browser) echo "review-doc --pages и --dir" ;;
        *) echo "$1" ;;
    esac
}

# machine_missing: what this machine lacks for the kit and the queue, one «<what><TAB><why>» line each, nothing when all
# is there: the tools of every command (the lists of bin/agent-queue in AQ_COMMAND_TOOLS — the lists its require_tools
# checks, never a list of its own; their word <orca-cli> is the Orca CLI AQ_ORCA_CLI, one tool whatever its path holds;
# a tool given as a path, such as the Orca CLI of ORCA_CLI_COMMAND, is named as a file that is not there), the agents
# codex and claude, the login of gh and a reachable Orca. install prints it under «Не хватает:», doctor as «!!» lines.
machine_missing() {
    local lists="${AQ_COMMAND_TOOLS:?run through agent-queue}" orca="${AQ_ORCA_CLI:?run through agent-queue}" key tools
    local tool agent
    local -A uses=()
    local -a order=()
    while read -r key tools; do
        [ -n "$key" ] || continue
        for tool in $tools; do
            [ "$tool" != "<orca-cli>" ] || tool="$orca"
            [ -n "${uses[$tool]+set}" ] || order+=("$tool")
            uses[$tool]+="${uses[$tool]:+, }$(command_label "$key")"
        done
    done <<<"$lists"
    for agent in "${AGENTS[@]}"; do
        tool="${agent%%|*}"
        [ -n "${uses[$tool]+set}" ] || order+=("$tool")
        uses[$tool]+="${uses[$tool]:+, }${agent#*|}"
    done
    for tool in "${order[@]}"; do
        command -v "$tool" >/dev/null 2>&1 && continue
        case "$tool" in
            */*) printf '%s\tнет такого исполняемого файла, нужен для: %s\n' "$(tilde "$tool")" "${uses[$tool]}" ;;
            *) printf '%s\tнет в PATH, нужен для: %s\n' "$tool" "${uses[$tool]}" ;;
        esac
    done
    if command -v gh >/dev/null 2>&1 && ! limited 30 gh auth status >/dev/null 2>&1; then
        printf 'gh auth status\tgh не вошёл в GitHub (или GitHub не ответил): gh auth login\n'
    fi
    case "$(orca_state)" in
        missing) printf 'Orca\tнет CLI Orca %s: установите и запустите приложение Orca\n' "$(tilde "$ORCA_CLI")" ;;
        down) printf 'Orca\tнедоступна (orca status): запустите приложение Orca\n' ;;
    esac
}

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
    local current="$KIT_HOME/current" unit skill changed=0 pending="$UNIT_DIR/.agent-queue-reload-pending" reloaded=yes
    local missing what why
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
            reloaded=no
        fi
    fi
    # What the machine lacks never changes the exit code: bin/activate reads it.
    missing="$(machine_missing)"
    if [ -z "$missing" ]; then
        printf '\nНе хватает: ничего — инструменты команд, вход gh, codex, claude и Orca на месте\n'
    else
        printf '\nНе хватает:\n'
        while IFS=$'\t' read -r what why; do printf '  %s — %s\n' "$what" "$why"; done <<<"$missing"
    fi
    [ "$reloaded" = yes ] \
        || die "systemctl --user daemon-reload failed: run agent-queue install again in the graphical session (or the reload by hand)."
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

# What init could not do (a line naming it each): init exits 1, and a repeat finishes it. INIT_WAITS: the name of the
# coordinators' automation that stays disabled until the test recorder is there, then a repeated init enables it;
# INIT_BY_HAND: the step left to the owner for one init created disabled but has no mark of, so never enables itself.
INIT_FAILED=0
INIT_WAITS=""
INIT_BY_HAND=""
not_done() {
    printf '%s\n' "$*"
    INIT_FAILED=1
}

# The mark of the coordinators' automation that init created disabled because the test recorder was missing:
# <cache_dir>/automation-disabled-by-init, {"name", "id", "updatedAt"} — the id and the time of the last change of that
# automation as Orca's answer to init's own create gives them. It is written only from that answer, after the create.
# Orca sets updatedAt on every change of an automation (orca automations edit, a switch in Orca's window); its scheduler
# moves it only for an enabled one, so a disabled automation nobody touches keeps the updatedAt of its create. A later
# init enables an automation only when the mark proves it is that one, untouched: the automation of that name has the
# mark's id, is disabled and still has the mark's updatedAt; then, the recorder there, it runs one `orca automations
# edit <id> --enabled --json` and drops the mark as soon as Orca accepted that. Every other disabled automation — one the
# owner made or switched on and off again (so the owner stops the queue), one without a mark — stays disabled and is
# named with that command. A mark that proves nothing (not a mark of this shape, another id, a changed or enabled
# automation, a create the listing does not show) is dropped; one jq fails to read or to compare is an error of init
# (exit 1): kept, and that automation is left as it is.
MARK_STATE=none
MARK_ID=""
MARK_UPDATED=""
# mark_load <file>: MARK_STATE none (no file), invalid (not a mark init writes) or valid — MARK_ID and MARK_UPDATED (a JSON
# number) set; status 1 only when jq fails on it.
mark_load() {
    local line
    MARK_STATE=none MARK_ID="" MARK_UPDATED=""
    exists "$1" || return 0
    line="$(jq -R -s -r '(try fromjson catch null) as $m
        | if ($m | type) == "object" and ($m.id | type) == "string" and ($m.id | test("^[^\\s]+$"))
             and ($m.updatedAt | type) == "number"
          then "valid \($m.id) \($m.updatedAt | tojson)" else "invalid" end' "$1" 2>/dev/null)" || return 1
    case "$line" in
        invalid) MARK_STATE=invalid ;;
        "valid "?*" "?*)
            MARK_STATE=valid
            read -r _ MARK_ID MARK_UPDATED <<<"$line"
            ;;
        *) return 1 ;;
    esac
}
# mark_write <file> <name> <id> <updatedAt>: the whole mark at once (a temporary file, then mv).
mark_write() {
    mkdir -p "$(dirname "$1")" 2>/dev/null \
        && jq -nc --arg name "$2" --arg id "$3" --argjson updated "$4" '{name: $name, id: $id, updatedAt: $updated}' >"$1.tmp" 2>/dev/null \
        && mv -f "$1.tmp" "$1"
}
# drop_mark <file>: the mark gone. One that cannot be removed proves nothing more than before: its id and updatedAt are
# compared every time.
drop_mark() { rm -f "$1" 2>/dev/null || true; }

# init_automation <kind> <main> <name> <trigger> <where> [<recorder> <mark>]: the automation <kind> of the project in Orca,
# from its template, never twice — on the listing in ORCA_LIST. An automation of that name stays as it is: only the one
# the mark <mark> proves init created disabled and nobody changed since is enabled, once the recorder <recorder> is
# there; its settings that differ from the template are named, as doctor names them, and change nothing else. A missing
# one is created — the coordinators' (with <recorder> and <mark>) disabled while the recorder is missing, marked from
# Orca's answer — and counts only once the listing shows it.
init_automation() {
    local kind="$1" main="$2" name="$3" trigger="$4" where="$5" recorder="${6:-}" mark="${7:-}"
    local settings auto id enabled problems claim=none i switched=0 created="" updated=null markless="" unmarked=no line kept
    local -a words=()
    if ! aq_automation_words words "$KIT" "$kind" "$main" "$name" "$trigger" || ! settings="$(aq_automation_settings "${words[@]}")"; then
        die "Cannot read the template of the $kind automation in $KIT/templates: the kit copy is broken."
    fi
    MARK_STATE=none
    if [ -n "$mark" ] && ! mark_load "$mark"; then
        not_done "orca       «$name» — не проверена: отметка $(tilde "$mark") не прочитана (jq) — она сохранена, автоматизация не тронута; повторите agent-queue init"
        return 0
    fi
    auto="$(automation_named "$ORCA_LIST" "$name")" || die "Cannot read the listing of the Orca automations (jq failed)."
    if [ -n "$auto" ]; then
        if ! id="$(jq -r '.id // ""' <<<"$auto")" || ! enabled="$(jq -r '.enabled == true' <<<"$auto")" \
            || ! problems="$(aq_automation_problems "$auto" "$settings" "$where")"; then
            die "Cannot read the automation «$name» (jq failed)."
        fi
        # Init's own: the automation of the mark's id, disabled, with the updatedAt of init's create — untouched since.
        if [ "$MARK_STATE" = valid ] && [ "$MARK_ID" = "$id" ]; then
            if ! claim="$(jq -r --argjson t "$MARK_UPDATED" 'if .enabled == false and .updatedAt == $t then "ours" else "changed" end' <<<"$auto")" \
                || { [ "$claim" != ours ] && [ "$claim" != changed ]; }; then
                not_done "orca       «$name» — не проверена: отметка $(tilde "$mark") не сверена с автоматизацией (jq) — она сохранена, автоматизация не тронута; повторите agent-queue init"
                return 0
            fi
        fi
        [ "$claim" = ours ] || [ "$MARK_STATE" = none ] || drop_mark "$mark"
        if [ "$enabled" = true ]; then
            printf 'orca       «%s» — уже есть\n' "$name"
        elif [ "$claim" = changed ]; then
            printf 'orca       «%s» — уже есть, выключена — init её не включает: её меняли после того, как init создал её выключенной; включить: orca automations edit %s --enabled --json\n' "$name" "$id"
        elif [ "$claim" = none ]; then
            printf 'orca       «%s» — уже есть, выключена — init её не включает; включить: orca automations edit %s --enabled --json\n' "$name" "$id"
        elif [ ! -f "$main/$recorder" ]; then
            printf 'orca       «%s» — уже есть, выключена до записи итога тестов %s (её создал выключенной init)\n' "$name" "$recorder"
            INIT_WAITS="$name"
        elif ! orca_call 30 automations edit "$id" --enabled --json; then
            not_done "orca       «$name» — не включена: $ORCA_ERR; повторите agent-queue init"
        else
            # Orca accepted the enable: init's right to it ends here, whatever the listing says next.
            drop_mark "$mark"
            if orca_list && [ "$(jq -r --arg id "$id" '[.result.automations[] | select(.id == $id)] | first | .enabled == true' <<<"$ORCA_OUT")" = true ]; then
                ORCA_LIST="$ORCA_OUT"
                printf 'orca       «%s» — включена: запись итога тестов %s есть (её создал выключенной init)\n' "$name" "$recorder"
            else
                not_done "orca       «$name» — включение не подтверждено: ${ORCA_ERR:-orca automations list не показывает её включённой} — проверьте orca automations list; init её больше не включает: orca automations edit $id --enabled --json"
            fi
        fi
        [ -z "$problems" ] || printf 'orca       «%s» — расходится с шаблоном: %s — init её не меняет; обновить: agent-queue update-automations\n' "$name" "$problems"
        return 0
    fi
    # No automation of that name. One Orca would store under another name (blanks at its ends: Orca trims them) is not
    # created — init would never find it by its name, and every repeat would create one more —: the owner fixes the
    # name.
    if ! kept="$(orca_keeps_name "$name")"; then
        not_done "orca       «$name» — не создана: имя не проверено (jq); повторите agent-queue init"
        return 0
    fi
    if [ "$kept" = no ]; then
        not_done "orca       «$name» — не создана: в имени пробелы по краям — Orca их обрезает, init не нашёл бы её по этому имени и создавал бы снова при каждом повторе; уберите их в $([ "$kind" = driver ] && echo project || echo automation.name) файла .agent-queue/config.json и повторите agent-queue init"
        return 0
    fi
    # A mark proves nothing here; a disabled create writes its own.
    [ "$MARK_STATE" = none ] || drop_mark "$mark"
    if [ "$kind" = coordinators ] && [ ! -f "$main/$recorder" ]; then
        for i in "${!words[@]}"; do
            if [ "${words[i]}" = --enabled ]; then
                words[i]=--disabled
                switched=$((switched + 1))
            fi
        done
        [ "$switched" = 1 ] || die "The template of the $kind automation has no single --enabled: the kit copy is broken."
    fi
    if ! orca_call 60 "${words[@]:1}" --json; then
        not_done "orca       «$name» — не создана: $ORCA_ERR; повторите agent-queue init"
        return 0
    fi
    # Orca's answer is the automation it made: its id, and the updatedAt the mark of one made disabled keeps.
    if ! created="$(jq -r '.result.automation.id | if type == "string" and test("^[^\\s]+$") then . else "" end' <<<"$ORCA_OUT")" \
        || ! updated="$(jq -c '.result.automation.updatedAt | if type == "number" then . else null end' <<<"$ORCA_OUT")"; then
        die "Cannot read Orca's answer to the create of «$name» (jq failed)."
    fi
    if [ "$switched" = 1 ]; then
        if [ -z "$created" ] || [ "$updated" = null ]; then
            markless="Orca не вернула её id или время изменения"
        elif ! mark_write "$mark" "$name" "$created" "$updated"; then
            markless="не записана отметка $(tilde "$mark")"
            unmarked=yes
        fi
    fi
    if ! orca_list; then
        not_done "orca       «$name» — создание не подтверждено: orca automations list не прочитан ($ORCA_ERR); повторите agent-queue init"
        return 0
    fi
    ORCA_LIST="$ORCA_OUT"
    # The listing confirms the automation of Orca's answer: by its id when the answer has one, by the name otherwise.
    if [ -n "$created" ]; then
        auto="$(jq -c --arg id "$created" --arg n "$name" '[.result.automations[] | select(.id == $id and .name == $n)] | first // empty' <<<"$ORCA_LIST")" \
            || die "Cannot read the listing of the Orca automations (jq failed)."
    else
        auto="$(automation_named "$ORCA_LIST" "$name")" || die "Cannot read the listing of the Orca automations (jq failed)."
    fi
    if [ -z "$auto" ]; then
        [ "$switched" = 0 ] || drop_mark "$mark"
        not_done "orca       «$name» — не создана: Orca ответила ok, но в orca automations list её нет; повторите agent-queue init"
    elif [ "$switched" = 0 ]; then
        printf 'orca       «%s» — создана, включена\n' "$name"
    elif [ -z "$markless" ]; then
        printf 'orca       «%s» — создана выключенной: нет записи итога тестов %s; после неё — agent-queue init ещё раз, он её включит\n' \
            "$name" "$recorder"
        INIT_WAITS="$name"
    else
        id="$(jq -r '.id // ""' <<<"$auto")" || die "Cannot read the automation «$name» (jq failed)."
        INIT_BY_HAND="orca automations edit $id --enabled --json: «$name» init создал выключенной, но сам её не включит"
        line="orca       «$name» — создана выключенной: нет записи итога тестов $recorder; init её не включит ($markless) — после записи итога: orca automations edit $id --enabled --json"
        # A mark that could not be written is a failure of init; an answer of Orca without the id or updatedAt is not.
        if [ "$unmarked" = yes ]; then not_done "$line"; else printf '%s\n' "$line"; fi
    fi
}

# init_automations <main>: both automations of the project — the coordinators' and the driver's of the autopilot.
init_automations() {
    local main="$1" resolved name trigger project recorder cache driver mark
    if ! resolved="$(aq_config_resolve "$main" 2>/dev/null)"; then
        not_done "orca       автоматизации не созданы и не проверены: .agent-queue/config.json не разобран — исправьте его (agent-queue doctor) и повторите agent-queue init"
        return 0
    fi
    if ! name="$(jq -r .automation.name <<<"$resolved")" || ! trigger="$(jq -r .automation.trigger <<<"$resolved")" \
        || ! project="$(jq -r .project <<<"$resolved")" || ! recorder="$(jq -r .tests.recorder <<<"$resolved")" \
        || ! cache="$(jq -r .cache_dir <<<"$resolved")"; then
        die "Cannot read the config of $main (jq failed)."
    fi
    driver="$(aq_driver_name "$project")"
    mark="$cache/$DISABLED_MARK"
    case "$(orca_state)" in
        missing)
            not_done "orca       автоматизации «$name» и «$driver» не созданы и не проверены: нет CLI Orca $(tilde "$ORCA_CLI") — установите и запустите приложение Orca, затем повторите agent-queue init"
            return 0
            ;;
        down)
            not_done "orca       автоматизации «$name» и «$driver» не созданы и не проверены: Orca недоступна (orca status) — запустите приложение Orca и повторите agent-queue init"
            return 0
            ;;
    esac
    if ! orca_list; then
        not_done "orca       автоматизации «$name» и «$driver» не созданы и не проверены: orca automations list не прочитан ($ORCA_ERR) — повторите agent-queue init"
        return 0
    fi
    ORCA_LIST="$ORCA_OUT"
    init_automation coordinators "$main" "$name" "$trigger" "в конфиге" "$recorder" "$mark"
    init_automation driver "$main" "$driver" "$AQ_DRIVER_TRIGGER" "в шаблоне"
}

# init_watchdog <main>: the watchdog timer of the project enabled and started; its units are installed by
# `agent-queue install`. A timer enabled and working already is left alone.
init_watchdog() {
    local main="$1" unit escaped err status=0
    for unit in "${UNITS[@]}"; do
        if [ ! -f "$UNIT_DIR/$unit" ]; then
            not_done "сторож     не включён: юнитов сторожа нет в $(tilde "$UNIT_DIR") — agent-queue install, затем agent-queue init ещё раз"
            return 0
        fi
    done
    if ! escaped="$(systemd-escape --path "$main" 2>/dev/null)" || [ -z "$escaped" ]; then
        not_done "сторож     не включён: systemd-escape --path не сработал; повторите agent-queue init"
        return 0
    fi
    unit="agent-queue-watchdog@$escaped.timer"
    if systemctl --user is-enabled --quiet "$unit" 2>/dev/null && systemctl --user is-active --quiet "$unit" 2>/dev/null; then
        printf 'сторож     %s — уже включён и работает\n' "$unit"
        return 0
    fi
    err="$(systemctl --user enable --now "$unit" 2>&1 >/dev/null)" || status=$?
    if [ "$status" != 0 ]; then
        not_done "сторож     $unit — не включён: systemctl --user enable --now не прошёл ($(head -n 1 <<<"${err:-код $status}")); повторите agent-queue init в графической сессии"
    elif ! systemctl --user is-active --quiet "$unit" 2>/dev/null; then
        not_done "сторож     $unit — включён, но не работает (systemctl --user is-active); повторите agent-queue init"
    else
        printf 'сторож     %s — включён\n' "$unit"
    fi
}

cmd_init() {
    local main top branch base repo project config rules labels_ok tmp listed step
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
            printf 'создано    .agent-queue/config.json   (repo %s, base %s — проверьте tests, data_rule, automation; добавьте worktree_setup — команду подготовки worktree задачи или null, init её не угадывает)\n' "$repo" "$base"
        else
            printf 'уже было   .agent-queue/config.json (появился, пока init спрашивал GitHub)\n'
        fi
    fi
    repo="$(jq -r .repo "$config")" || die "Cannot read $config."
    if exists "$rules"; then
        printf 'уже было   .agent-queue/task-rules.md\n'
    else
        tmp="$(mktemp "$main/.agent-queue/.task-rules.XXXXXXXX")"
        aq_fill "$KIT/templates/task-rules.md" "project=$(jq -r .project "$config")" "tests.full=$(jq -r .tests.full "$config")" >"$tmp" \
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
    init_automations "$main"
    init_watchdog "$main"
    printf '\nДальше вручную:\n'
    printf '  1. запись итога тестов: %s и её вызов в tests.full (docs/test-result.md кита) — без неё задачи не вливаются\n' \
        "$(jq -r '.tests.recorder // "docker/test-result.sh"' "$config")"
    if [ "$(cd "$main" && "$KIT/bin/agent-queue" config entry_rule)" = boost ]; then
        printf '  2. правило входа:  agent-queue rules > .ai/guidelines/agent-queue.md  и boost:update командой проекта\n'
    else
        printf '  2. правило входа:  agent-queue rules  (пишет блок в CLAUDE.md и AGENTS.md)\n'
    fi
    printf '  3. в .agent-queue/config.json — ключ worktree_setup: команда подготовки worktree задачи, {"run": "<команда>"}, или\n'
    printf '     null, если подготовка не нужна (init его не угадывает; без него задачи не берутся)\n'
    printf '  4. закоммитить запись итога, .agent-queue/ и правило; проверить запись: полный прогон tests.full на закоммиченном\n'
    printf '     дереве, затем agent-queue test-result <SHA> — должен найти зелёный прогон\n'
    step=5
    if [ -n "$INIT_WAITS" ]; then
        printf '  5. после записи итога — agent-queue init ещё раз: он включит автоматизацию «%s», созданную выключенной\n' "$INIT_WAITS"
        step=6
    elif [ -n "$INIT_BY_HAND" ]; then
        printf '  5. после записи итога — %s\n' "$INIT_BY_HAND"
        step=6
    fi
    printf '  %s. agent-queue doctor\n' "$step"
    [ "$labels_ok" = 1 ] && [ "$INIT_FAILED" = 0 ] || exit 1
}

# --- update-automations ----------------------------------------------------------------------------------------------

# update_command <main>: the command that updates the automations of the project in <main>, as doctor names it.
update_command() { printf '(cd %s && agent-queue update-automations)' "$(aq_shell_quote "$1")"; }

# update_automation <kind> <main> <name> <trigger> <where>: one automation of the project brought to its template — its
# schedule, agent, working directory and mode, fresh session, precheck and prompt — by `orca automations edit <id>`
# without --enabled or --disabled, so that whether it runs stays as the owner left it; then the listing must show it
# with the template's settings and the same enabled. One that is missing is named (agent-queue init creates it), one
# already like the template is left alone. A failure is named and counted (exit 1).
update_automation() {
    local kind="$1" main="$2" name="$3" trigger="$4" where="$5" settings auto id enabled problems after now
    local -a edit=()
    settings="$(automation_settings "$kind" "$main" "$name" "$trigger")"
    aq_automation_edit_args edit "$settings" || die "Cannot read the template of the $kind automation in $KIT/templates: the kit copy is broken."
    auto="$(automation_named "$ORCA_LIST" "$name")" || die "Cannot read the listing of the Orca automations (jq failed)."
    if [ -z "$auto" ]; then
        not_done "orca       «$name» — нет в Orca: её создаёт agent-queue init (повторите его в основном чекауте)"
        return 0
    fi
    if ! id="$(jq -r '.id // ""' <<<"$auto")" || ! enabled="$(jq -r '.enabled == true' <<<"$auto")" \
        || ! problems="$(aq_automation_problems "$auto" "$settings" "$where")"; then
        die "Cannot read the automation «$name» (jq failed)."
    fi
    if [ -z "$problems" ]; then
        printf 'orca       «%s» — уже по шаблону (%s)\n' "$name" "$([ "$enabled" = true ] && echo включена || echo выключена)"
        return 0
    fi
    if [ -z "$id" ]; then
        not_done "orca       «$name» — не обновлена: Orca не показала её id"
        return 0
    fi
    if ! orca_call 30 automations edit "$id" "${edit[@]}" --json; then
        not_done "orca       «$name» — не обновлена: $ORCA_ERR; повторите agent-queue update-automations"
        return 0
    fi
    if ! orca_list; then
        not_done "orca       «$name» — обновление не подтверждено: orca automations list не прочитан ($ORCA_ERR); повторите agent-queue update-automations"
        return 0
    fi
    ORCA_LIST="$ORCA_OUT"
    after="$(jq -c --arg id "$id" '[.result.automations[] | select(.id == $id)] | first // empty' <<<"$ORCA_LIST")" \
        || die "Cannot read the listing of the Orca automations (jq failed)."
    if [ -z "$after" ]; then
        not_done "orca       «$name» — обновление не подтверждено: в orca automations list нет её id $id"
        return 0
    fi
    if ! now="$(jq -r '.enabled == true' <<<"$after")" || ! after="$(aq_automation_problems "$after" "$settings" "$where")"; then
        die "Cannot read the automation «$name» (jq failed)."
    fi
    if [ -n "$after" ]; then
        not_done "orca       «$name» — обновление не подтверждено: после него — $after"
    elif [ "$now" != "$enabled" ]; then
        not_done "orca       «$name» — обновлена, но она теперь $([ "$now" = true ] && echo включена || echo выключена), а была $([ "$enabled" = true ] && echo включена || echo выключена): верните — orca automations edit $id $([ "$enabled" = true ] && echo --enabled || echo --disabled) --json"
    else
        printf 'orca       «%s» — обновлена по шаблону (было: %s); %s, как и была\n' "$name" "$problems" "$([ "$enabled" = true ] && echo включена || echo выключена)"
    fi
}

# update-automations: both automations of the project in the main checkout — the agents' of the queue and the driver's
# of the autopilot — brought to their templates (a kit version with a new prompt, rule v10). Exit 0: done or nothing to
# do; 1: something not done (named).
cmd_update_automations() {
    local main resolved name trigger project
    main="$(aq_find_main)" || die "agent-queue update-automations runs in a checkout of a project."
    resolved="$(aq_config_resolve "$main")" || die "Cannot read the config of $main (agent-queue doctor)."
    if ! name="$(jq -r .automation.name <<<"$resolved")" || ! trigger="$(jq -r .automation.trigger <<<"$resolved")" \
        || ! project="$(jq -r .project <<<"$resolved")"; then
        die "Cannot read the config of $main (jq failed)."
    fi
    case "$(orca_state)" in
        missing) die "Нет CLI Orca $(tilde "$ORCA_CLI"): установите и запустите приложение Orca." ;;
        down) die "Orca недоступна (orca status): запустите приложение Orca и повторите agent-queue update-automations." ;;
    esac
    orca_list || die "orca automations list не прочитан ($ORCA_ERR): повторите agent-queue update-automations."
    ORCA_LIST="$ORCA_OUT"
    update_automation coordinators "$main" "$name" "$trigger" "в конфиге"
    update_automation driver "$main" "$(aq_driver_name "$project")" "$AQ_DRIVER_TRIGGER" "в шаблоне"
    [ "$INIT_FAILED" = 0 ] || exit 1
}

# --- doctor ----------------------------------------------------------------------------------------------------------

# doctor_setup <resolved config>: the setup of a task's worktree — the key worktree_setup of the config (the owner's
# decision of 30.11.2026: the kit's own command, run by agent-queue worktree-setup; orca.yaml and Orca's settings are
# not read for it). Required: without it the starting session takes no task (worktree-setup --check). The command is
# shown as it is, its first line (the owner wrote it into the config).
doctor_setup() {
    local state run first
    if ! state="$(jq -r 'if has("worktree_setup") | not then "missing" elif .worktree_setup == null then "none" else "run" end' <<<"$1")" \
        || ! run="$(jq -r '.worktree_setup.run // ""' <<<"$1")"; then
        die "doctor could not read worktree_setup of the config (jq failed)."
    fi
    case "$state" in
        missing) bad "подготовка worktree задачи: в .agent-queue/config.json нет ключа worktree_setup — добавьте {\"run\": \"<команда подготовки>\"} или null (подготовка не нужна), закоммитьте и запушьте; без него сессия запуска задач не берёт" ;;
        none) ok "подготовка worktree задачи: worktree_setup null — не нужна" ;;
        run)
            first="${run%%$'\n'*}"
            [ "$first" = "$run" ] || first+=" …"
            ok "подготовка worktree задачи: worktree_setup.run — $first (её запускает агент задачи: agent-queue worktree-setup)"
            ;;
        *) die "doctor could not read worktree_setup of the config (jq gave «$state»)." ;;
    esac
}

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

# doctor_machine: what the machine lacks (machine_missing), a «!!» line each; one «ок» line when nothing.
doctor_machine() {
    local missing what why
    missing="$(machine_missing)"
    if [ -z "$missing" ]; then
        ok "машина: инструменты команд, вход gh, codex, claude и Orca на месте"
        return 0
    fi
    while IFS=$'\t' read -r what why; do bad "машина: $what — $why"; done <<<"$missing"
}

# orca_archive_hook <orca.yaml>: «archive» when the top-level mapping scripts has the key archive with a value (inline,
# or a block scalar with at least one more-indented line); nothing otherwise. A small reader of this shape, not of YAML:
# an empty, null or ~ value, a key nested deeper or outside scripts does not count. Only the archive hook: the setup of a
# task's worktree is the config's worktree_setup, never orca.yaml's (the owner's decision of 30.11.2026).
orca_archive_hook() {
    awk '
        function indent(s) { match(s, /^ */); return RLENGTH }
        /^[[:space:]]*(#|$)/ { next }
        /^[^[:space:]]/ { in_scripts = ($0 ~ /^scripts:[[:space:]]*(#.*)?$/); child = -1; pending = 0; next }
        !in_scripts { next }
        {
            n = indent($0)
            if (pending && n > pending_indent) { have = 1; pending = 0; next }
            pending = 0
            if (child < 0) child = n
            if (n != child) next
            if (match($0, /^ *archive:/)) {
                value = $0; sub(/^[^:]*:[[:space:]]*/, "", value); sub(/[[:space:]]+#.*$/, "", value); sub(/^#.*$/, "", value); sub(/[[:space:]]+$/, "", value)
                if (value ~ /^[|>][-+0-9]*$/) { pending = 1; pending_indent = n }
                else if (value != "" && value != "~" && value != "null" && value != "\"\"" && value != "'"''"'") have = 1
            }
        }
        END { if (have) print "archive" }' "$1"
}

# doctor_project <main>: the checks of one project; its config is read here.
doctor_project() {
    local main="$1" resolved repo name project escaped auto automations label labels status latest version rule_out
    local warnings seen recorder open stand settings problems enabled
    printf '%s  %s\n' "$(basename "$main")" "$main"
    if [ ! -f "$main/.agent-queue/config.json" ]; then
        if [ -f "$main/.ai/skills/implement-review/queue.sh" ]; then na "ещё на своей копии очереди"; else bad "нет .agent-queue/config.json — agent-queue init"; fi
        return 0
    fi
    if [ "${DOCTOR_KIT_DONE:-no}" != yes ]; then
        doctor_kit
        doctor_machine
    fi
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
    # The archive hook of orca.yaml: Orca runs it when it removes a task's worktree (--run-hooks). The setup of a task's
    # worktree is the config's worktree_setup (doctor_setup), not orca.yaml's.
    if [ -f "$main/orca.yaml" ] && [ "$(orca_archive_hook "$main/orca.yaml")" = archive ]; then
        ok "orca.yaml: archive (его запускает Orca при удалении worktree задачи)"
    else
        bad "orca.yaml: нет scripts.archive (его запускает Orca при удалении worktree задачи)"
    fi
    doctor_setup "$resolved"
    name="$(jq -r .automation.name <<<"$resolved")"
    automations=""
    if orca_list && automations="$ORCA_OUT" && auto="$(automation_named "$automations" "$name")"; then
        if [ -z "$auto" ]; then
            bad "автоматизация «$name» не найдена — её создаёт agent-queue init (повторите его)"
        else
            # The settings of the template, as init creates the automation (lib/automation.sh), the schedule from the config.
            settings="$(automation_settings coordinators "$main" "$name" "$(jq -r .automation.trigger <<<"$resolved")")"
            if ! problems="$(aq_automation_problems "$auto" "$settings" "в конфиге")" || ! enabled="$(jq -r '.enabled == true' <<<"$auto")"; then
                die "doctor could not read the automation «$name» (jq failed)."
            fi
            status=""
            [ "$enabled" = true ] || status="выключена"
            [ -z "$problems" ] || status="${status:+$status; }$problems — обновить: $(update_command "$main")"
            if [ -z "$status" ]; then
                ok "автоматизация «$name»: включена, $(jq -r .rrule <<<"$auto"), проверка — ~/.local/bin/agent-queue has-work"
            else
                bad "автоматизация «$name»: $status"
            fi
        fi
    else
        automations=""
        bad "автоматизации Orca не прочитаны (orca automations list)"
    fi
    project="$(jq -r .project <<<"$resolved")"
    # The stand of the acceptance in an assignment of its own: a failing jq is an error of doctor, never «ок» or «no
    # autopilot.app».
    stand="$(jq -r 'if .autopilot.app == null then "none" else "url\t\(.autopilot.app.url)" end' <<<"$resolved")" \
        || die "doctor could not read autopilot.app of $main/.agent-queue/config.json (jq failed)."
    doctor_autopilot "$main" "$repo" "$project" "$automations" "$stand"
    escaped="$(systemd-escape --path "$main" 2>/dev/null || true)"
    if [ -n "$escaped" ] && systemctl --user is-active --quiet "agent-queue-watchdog@$escaped.timer" 2>/dev/null; then
        ok "сторож: таймер agent-queue-watchdog@… активен"
    else
        bad "сторож: таймер agent-queue-watchdog@… не активен — его включает agent-queue init (повторите его; или systemctl --user enable --now \"agent-queue-watchdog@\$(systemd-escape --path $(aq_shell_quote "$main")).timer\")"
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
        0) bad "обновление основного чекаута до $(jq -r '.record.target[0:12]' <<<"$open") не завершено$([ "$(jq -r .abandoned <<<"$open")" = true ] && echo " и его никто не ведёт: агент очереди доведёт его до захвата задачи (agent-queue sync-open)" || echo ": идёт шаг 7 агента задачи")" ;;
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

# The line of the limits of an MVP issue over the answer of `agent-queue autopilot limits`: «ok<TAB><the limits and the
# counts>», or «broken<TAB><why the block is not read>». An answer without its limits or counts is an error.
DOCTOR_LIMITS_JQ='
def n: if . == null then "?" else tostring end;
def one_line: gsub("[\r\n\t]"; " ");
if .limits == null then "broken\t\(.problem // "без причины" | one_line)"
elif (.limits | type) != "object" or (.counts | type) != "object" or (.reached | type) != "array" then error("no limits or counts")
else "ok\t" + ("в работе \(.counts.in_progress | n) из \(.limits.in_progress), взято за сутки \(.counts.per_day | n) из \(.limits.per_day), всего задач \(.counts.total | n) из \(.limits.total)"
    + (if .reached == [] then "" else "; достигнуто: \(.reached | join(", "))" end) | one_line) end'

# doctor_autopilot <main> <repo> <project> <orca automations list JSON, empty when it was not read>: the lines of the
# autopilot of an MVP (docs/autopilot.md, «Пределы и остановка»). Every open MVP issue of the owner (label agent:mvp):
# its number and title, the label agent:autopilot, a label agent or a missing marker of enqueue-plan («!!»); its limits
# and counts from `agent-queue autopilot limits` («!!» for a limits block that cannot be read while the label is on);
# then, while an open MVP issue has the label, the stand of its acceptance (autopilot.app of the config, <stand>: «none»
# or «url<TAB><its url>», anything else an error of doctor; «!!» when there is none) and the driver's automation
# «<project>: автопилот» (agent-queue init creates it; `agent-queue autopilot automation` prints the same command) — «!!»
# when it is missing, disabled or its settings differ from its template. Without an open MVP issue one «--» line and
# nothing else; a failed read is «!!» naming it, never «no MVP issue».
doctor_autopilot() {
    local main="$1" repo="$2" project="$3" automations="$4" stand="$5" owner list rows line number title on agent marker status out
    local driver any=no auto summary settings problems enabled id
    driver="$(aq_driver_name "$project")"
    local -a mvps
    if ! owner="$(timeout 30 gh api user --jq .login 2>/dev/null)" \
        || ! list="$(timeout 30 gh issue list -R "$repo" --state open --label agent:mvp --author "$owner" --limit 100 \
            --json number,title,labels,body 2>/dev/null)" \
        || ! rows="$(jq -r '.[] | [.labels[]?.name] as $l | select($l | index("agent:mvp"))
            | [.number, (.title | gsub("[\t\n\r]"; " ")), ($l | index("agent:autopilot") != null), ($l | index("agent") != null),
               ((.body // "") | test("<!-- agent-queue:mvp plan=[0-9a-f]{16} -->") and test("<!-- agent-queue:checklist -->"))]
            | map(tostring) | join("\t")' <<<"$list" 2>/dev/null)"; then
        bad "автопилот: открытые задачи «MVP» не прочитаны (gh api user, gh issue list --label agent:mvp: gh auth status)"
        return 0
    fi
    if [ -z "$rows" ]; then
        na "автопилот: нет открытой задачи «MVP»"
        return 0
    fi
    mapfile -t mvps <<<"$rows"
    for line in "${mvps[@]}"; do
        IFS=$'\t' read -r number title on agent marker <<<"$line"
        [ "$on" = false ] || any=yes
        if [ "$agent" = true ]; then
            bad "автопилот: задача «MVP» #$number «$title» с меткой agent — агенты очереди возьмут её как задачу: снять метку agent"
        elif [ "$marker" = false ]; then
            bad "автопилот: задача «MVP» #$number «$title» без маркеров enqueue-plan (<!-- agent-queue:mvp plan=… --> и чек-листа)"
        else
            ok "автопилот: задача «MVP» #$number «$title» — $([ "$on" = true ] && echo "метка agent:autopilot стоит, автопилот включён" || echo "метки agent:autopilot нет, задачи идут обычной очередью")"
        fi
        # The answer, then its line read with its own status: a failure of either is «!!», never «ок» without numbers.
        status=0
        out="$(cd "$main" && timeout 90 "$KIT/bin/agent-queue" autopilot limits "$number" 2>/dev/null)" || status=$?
        if [ "$status" -ne 0 ]; then
            bad "автопилот #$number: пределы не прочитаны (agent-queue autopilot limits $number, код $status)"
            continue
        fi
        summary="$(jq -r "$DOCTOR_LIMITS_JQ" <<<"$out" 2>/dev/null)" || status=$?
        if [ "$status" -ne 0 ] || [[ "$summary" != ok$'\t'* && "$summary" != broken$'\t'* ]]; then
            bad "автопилот #$number: ответ agent-queue autopilot limits $number не прочитан (jq, код $status)"
        elif [ "${summary%%$'\t'*}" = broken ]; then
            if [ "$on" = true ]; then
                bad "автопилот #$number: блок «Пределы автопилота» не прочитан (${summary#*$'\t'}) — новые задачи MVP не берутся, пока владелец не исправит его в задаче #$number"
            else
                na "автопилот #$number: блок «Пределы автопилота» не прочитан (${summary#*$'\t'}); без метки agent:autopilot пределы не действуют"
            fi
        else
            ok "автопилот #$number: ${summary#*$'\t'}"
        fi
    done
    [[ "$stand" == none || "$stand" == url$'\t'?* ]] || die "doctor could not read autopilot.app of $main/.agent-queue/config.json (got «$stand»)."
    if [ "$any" = yes ]; then
        if [ "$stand" = none ]; then
            bad "автопилот: в конфиге нет autopilot.app — стенда приёмки: когда закроются все задачи MVP, драйвер заблокирует задачу «MVP», приёмка Codex не начнётся (ключ — README кита, «Настройки проекта»)"
        else
            ok "автопилот: стенд приёмки — autopilot.app конфига, адрес ${stand#url$'\t'}"
        fi
    fi
    if [ "$any" = no ]; then
        na "автоматизация драйвера «$driver»: ни у одной открытой задачи «MVP» нет agent:autopilot"
        return 0
    fi
    # Compared with the settings of its template, as init creates it (lib/automation.sh); a failed read is «!!», never
    # «включена».
    if [ -z "$automations" ] || ! auto="$(automation_named "$automations" "$driver" 2>/dev/null)"; then
        bad "автоматизация драйвера «$driver» не прочитана (orca automations list)"
    elif [ -z "$auto" ]; then
        bad "автоматизация драйвера «$driver» не найдена — без неё нет ни сводок, ни приёмки MVP; её создаёт agent-queue init (повторите его в основном чекауте)"
    elif ! settings="$(automation_settings driver "$main" "$driver" "$AQ_DRIVER_TRIGGER")" \
        || ! enabled="$(jq -r '.enabled == true' <<<"$auto" 2>/dev/null)" || ! id="$(jq -r '.id // ""' <<<"$auto" 2>/dev/null)" \
        || ! problems="$(aq_automation_problems "$auto" "$settings" "в шаблоне" 2>/dev/null)" || [[ "$enabled" != true && "$enabled" != false ]]; then
        bad "автоматизация драйвера «$driver» не прочитана (orca automations list)"
    elif [ "$enabled" != true ]; then
        bad "автоматизация драйвера «$driver» выключена — orca automations edit $id --enabled${problems:+; $problems — обновить: $(update_command "$main")}"
    elif [ -n "$problems" ]; then
        bad "автоматизация драйвера «$driver»: $problems — обновить: $(update_command "$main")"
    else
        ok "автоматизация драйвера «$driver»: включена"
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
        doctor_machine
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
    update-automations) [ "$#" -eq 1 ] || die "usage: agent-queue update-automations"; cmd_update_automations ;;
    doctor) cmd_doctor "${2:-}" ;;
    *) die "usage: agent-queue install | init | update-automations | doctor [--all]" ;;
esac
