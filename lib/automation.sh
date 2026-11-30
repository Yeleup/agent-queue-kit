# shellcheck shell=bash
# The Orca automations of a project, made from the kit's templates: templates/orca-automation.txt for the coordinators of
# the queue (name and schedule from `automation` of the config), templates/orca-autopilot.txt for the driver of the
# autopilot of an MVP («<project>: автопилот», every 30 minutes). This is the one place a template is filled: the command
# `agent-queue autopilot automation` prints, the arguments `agent-queue init` gives the Orca CLI and the settings init and
# `agent-queue doctor` compare an existing automation with all come from the same filled text, so they cannot drift
# apart. Sourced by lib/setup.sh and lib/autopilot.sh, after lib/config.sh (aq_shell_quote).
#
#   AQ_DRIVER_TRIGGER                     the schedule of the driver's automation
#   aq_driver_name <project>              the name of the driver's automation
#   aq_fill <template> <key=value>...     the template with every {{key}} replaced by its value as written, in one pass (a
#                                         value is never read as a placeholder); a placeholder without a value fails
#   aq_automation_text <kit> coordinators|driver <main> <name> <trigger>
#                                         the command that creates that automation of the project whose main checkout is
#                                         <main>: its template filled, each value one single-quoted word of a POSIX shell
#   aq_shell_words <array> <text>         the words of <text> read as one simple command of a POSIX shell, into the array
#                                         named <array> (below)
#   aq_automation_words <array> <kit> coordinators|driver <main> <name> <trigger>
#                                         the words of that command — orca automations create … — into the array
#   aq_automation_settings <word>...      what of those words an automation of `orca automations list --json` shows, one
#                                         JSON line {name, trigger, provider, path, workspace_mode, fresh, enabled,
#                                         precheck, prompt}; status 1 for words that are not orca automations create …
#   aq_automation_problems <automation> <settings> <where>
#                                         how an automation of `orca automations list --json` differs from the settings —
#                                         its schedule, precheck, workspace mode, fresh session, working directory, agent
#                                         (agentId: the template's provider) and prompt (AQ_PREVIOUS_PROMPT: the
#                                         coordinators' one of kit versions before rule v10 is named as such); an
#                                         automation whose agent or prompt Orca does not show is named as not checked,
#                                         never taken for one like the template; in doctor's words joined by «; », nothing when it does
#                                         not; whether it is enabled is the caller's. <where> says where the expected
#                                         schedule comes from («в конфиге», «в шаблоне»)
#   aq_automation_edit_args <array> <settings>
#                                         the arguments of `orca automations edit <id> …` that give an existing automation
#                                         these settings — schedule, agent, working directory and mode, fresh session,
#                                         precheck and prompt — and never --enabled or --disabled: whether it runs stays
#                                         the owner's (agent-queue update-automations); status 1, the array empty, when
#                                         a value is missing or a jq fails

# shellcheck disable=SC2034 # read by the scripts that source this file
AQ_DRIVER_TRIGGER='*/30 * * * *'
# The prompt of the coordinators' automation of kit versions before rule v10 (a coordinator with an implementer and a
# Codex reviewer). An agent of v10 started with it still follows the skill of one agent (SKILL.md, the top); doctor names
# it, and agent-queue update-automations replaces it.
AQ_PREVIOUS_PROMPT='Ты координатор очереди агентов. Выполни навык agent-queue для следующего issue из очереди.'

aq_driver_name() { printf '%s: автопилот\n' "$1"; }

aq_fill() {
    local template="$1" pair values='{}'
    shift
    for pair in "$@"; do
        values="$(jq -c --arg k "${pair%%=*}" --arg v "${pair#*=}" '. + {($k): $v}' <<<"$values")" || return 1
    done
    jq -Rjs --argjson v "$values" '
        ([match("\\{\\{([a-z_.]+)\\}\\}"; "g").captures[0].string] - ($v | keys)) as $missing
        | if ($missing | length) > 0 then error("no value for {{\($missing | unique | join("}}, {{"))}}") else . end
        | gsub("\\{\\{(?<key>[a-z_.]+)\\}\\}"; $v[.key])' "$template"
}

aq_automation_text() {
    local kit="$1" kind="$2" main="$3" name="$4" trigger="$5"
    case "$kind" in
        coordinators)
            aq_fill "$kit/templates/orca-automation.txt" "automation.name=$(aq_shell_quote "$name")" \
                "automation.trigger=$(aq_shell_quote "$trigger")" "main=$(aq_shell_quote "$main")"
            ;;
        driver)
            aq_fill "$kit/templates/orca-autopilot.txt" "name=$(aq_shell_quote "$name")" "trigger=$(aq_shell_quote "$trigger")" \
                "main=$(aq_shell_quote "$main")"
            ;;
        *) return 1 ;;
    esac
}

# The words of a filled template, as a shell would split it, never by eval: blanks and line continuations (\ at the end
# of a line) separate words; '…' quotes anything but '; "…" quotes anything but $ and ` (\ escapes $ ` " \ and a line
# break there); \ outside quotes escapes the character after it. Outside quotes a word may hold letters, digits, the
# characters _ . / : @ % + = , - and characters beyond ASCII; any other — $ ` ; & | < > ( ) { } [ ] * ? ~ # ! and the
# like — and an unclosed quote fail with status 1 and the array empty: such a text is not run at all.
aq_shell_words() {
    local -n _aq_words="$1"
    local _aq_text="$2" _aq_word="" _aq_have=no _aq_i=0 _aq_c _aq_n _aq_rest _aq_len="${#2}"
    _aq_words=()
    while [ "$_aq_i" -lt "$_aq_len" ]; do
        _aq_c="${_aq_text:_aq_i:1}"
        case "$_aq_c" in
            ' ' | $'\t' | $'\n')
                if [ "$_aq_have" = yes ]; then
                    _aq_words+=("$_aq_word")
                    _aq_word="" _aq_have=no
                fi
                _aq_i=$((_aq_i + 1))
                ;;
            \\)
                if [ $((_aq_i + 1)) -ge "$_aq_len" ]; then
                    _aq_words=()
                    return 1
                fi
                _aq_c="${_aq_text:_aq_i+1:1}"
                if [ "$_aq_c" != $'\n' ]; then
                    _aq_word+="$_aq_c"
                    _aq_have=yes
                fi
                _aq_i=$((_aq_i + 2))
                ;;
            \')
                _aq_rest="${_aq_text:_aq_i+1}"
                if [[ "$_aq_rest" != *\'* ]]; then
                    _aq_words=()
                    return 1
                fi
                _aq_rest="${_aq_rest%%\'*}"
                _aq_word+="$_aq_rest"
                _aq_have=yes
                _aq_i=$((_aq_i + ${#_aq_rest} + 2))
                ;;
            \")
                _aq_have=yes
                _aq_i=$((_aq_i + 1))
                while :; do
                    if [ "$_aq_i" -ge "$_aq_len" ]; then
                        _aq_words=()
                        return 1
                    fi
                    _aq_c="${_aq_text:_aq_i:1}"
                    case "$_aq_c" in
                        \")
                            _aq_i=$((_aq_i + 1))
                            break
                            ;;
                        \\)
                            _aq_n="${_aq_text:_aq_i+1:1}"
                            case "$_aq_n" in
                                \$ | \` | \" | \\)
                                    _aq_word+="$_aq_n"
                                    _aq_i=$((_aq_i + 2))
                                    ;;
                                $'\n') _aq_i=$((_aq_i + 2)) ;;
                                *)
                                    _aq_word+=\\
                                    _aq_i=$((_aq_i + 1))
                                    ;;
                            esac
                            ;;
                        \$ | \`)
                            _aq_words=()
                            return 1
                            ;;
                        *)
                            _aq_word+="$_aq_c"
                            _aq_i=$((_aq_i + 1))
                            ;;
                    esac
                done
                ;;
            [[:alnum:]_./:@%+=,-])
                _aq_word+="$_aq_c"
                _aq_have=yes
                _aq_i=$((_aq_i + 1))
                ;;
            *)
                if [[ "$_aq_c" == [[:ascii:]] ]]; then
                    _aq_words=()
                    return 1
                fi
                _aq_word+="$_aq_c"
                _aq_have=yes
                _aq_i=$((_aq_i + 1))
                ;;
        esac
    done
    [ "$_aq_have" = no ] || _aq_words+=("$_aq_word")
}

aq_automation_words() {
    local _aq_target="$1" _aq_command
    shift
    _aq_command="$(aq_automation_text "$@")" || return 1
    aq_shell_words "$_aq_target" "$_aq_command"
}

aq_automation_settings() {
    local -a w=("$@")
    local i=3 name="" trigger="" provider="" workspace="" mode="" precheck="" prompt="" fresh=null enabled=null
    [ "${#w[@]}" -ge 3 ] && [ "${w[0]}" = orca ] && [ "${w[1]}" = automations ] && [ "${w[2]}" = create ] || return 1
    while [ "$i" -lt "${#w[@]}" ]; do
        case "${w[i]}" in
            --name | --trigger | --provider | --workspace | --workspace-mode | --precheck | --prompt)
                [ $((i + 1)) -lt "${#w[@]}" ] || return 1
                case "${w[i]}" in
                    --name) name="${w[i + 1]}" ;;
                    --trigger) trigger="${w[i + 1]}" ;;
                    --provider) provider="${w[i + 1]}" ;;
                    --workspace) workspace="${w[i + 1]}" ;;
                    --workspace-mode) mode="${w[i + 1]}" ;;
                    --precheck) precheck="${w[i + 1]}" ;;
                    --prompt) prompt="${w[i + 1]}" ;;
                esac
                i=$((i + 2))
                continue
                ;;
            --fresh-session) fresh=true ;;
            --reuse-session) fresh=false ;;
            --enabled) enabled=true ;;
            --disabled) enabled=false ;;
        esac
        i=$((i + 1))
    done
    jq -nc --arg name "$name" --arg trigger "$trigger" --arg provider "$provider" --arg workspace "$workspace" --arg mode "$mode" \
        --argjson fresh "$fresh" --argjson enabled "$enabled" --arg precheck "$precheck" --arg prompt "$prompt" '
        {name: $name, trigger: $trigger, provider: $provider, path: ($workspace | ltrimstr("path:")), workspace_mode: $mode,
         fresh: $fresh, enabled: $enabled, precheck: $precheck, prompt: $prompt}'
}

# The precheck of the template names $HOME as written; Orca may show it so or expanded. Prompts are compared with their
# blanks collapsed (Orca may wrap or trim a prompt); a missing or invalid agentId or prompt is a difference, never a match.
aq_automation_problems() {
    jq -r --argjson s "$2" --arg where "$3" --arg home "$HOME" --arg previous "$AQ_PREVIOUS_PROMPT" '
        def same: gsub("\\s+"; " ") | ltrimstr(" ") | rtrimstr(" ");
        [ (if (.rrule // "" | gsub("\\s+"; " ")) == ($s.trigger | gsub("\\s+"; " ")) then empty
           else "расписание \(.rrule), \($where) \($s.trigger)" end),
          (if (.precheck.command // "") as $c | $c == $s.precheck or $c == ($s.precheck | sub("\\$HOME"; $home)) then empty
           else "проверка «\(.precheck.command // "нет")»" end),
          (if .workspaceMode == $s.workspace_mode then empty else "workspace-mode \(.workspaceMode)" end),
          (if $s.fresh == null or .reuseSession == ($s.fresh | not) then empty
           elif $s.fresh then "не fresh-session" else "fresh-session" end),
          (if (.runContext.path // (.workspaceId // "" | sub("^[^:]*::"; ""))) == $s.path then empty
           else "рабочая папка \(.runContext.path // .workspaceId)" end),
          (if (.agentId | type) != "string" then "агент не показан Orca (не проверен)"
           elif .agentId == $s.provider then empty else "агент \(.agentId), в шаблоне \($s.provider)" end),
          (if (.prompt | type) != "string" then "промпт не показан Orca (не проверен)"
           elif (.prompt | same) == ($s.prompt | same) then empty
           elif (.prompt | same) == ($previous | same) then "промпт прежней версии кита (координатор с исполнителем и ревьюером)"
           else "промпт не по шаблону" end)
        ] | join("; ")' <<<"$1"
}

# Every value is read by an assignment of its own and checked before the array is filled: the caller runs this under
# `||` (errexit does not hold there), so a jq that fails must return 1 here, never leave an empty value or an option
# out (a missing --fresh-session would edit the automation without it).
aq_automation_edit_args() {
    local -n _aq_edit="$1"
    local _aq_s="$2" _aq_v _aq_trigger _aq_provider _aq_path _aq_mode _aq_fresh _aq_precheck _aq_prompt
    _aq_edit=()
    for _aq_v in trigger provider path workspace_mode precheck prompt; do
        jq -e --arg k "$_aq_v" '.[$k] | type == "string" and length > 0' >/dev/null <<<"$_aq_s" || return 1
    done
    _aq_trigger="$(jq -r .trigger <<<"$_aq_s")" || return 1
    _aq_provider="$(jq -r .provider <<<"$_aq_s")" || return 1
    _aq_path="$(jq -r .path <<<"$_aq_s")" || return 1
    _aq_mode="$(jq -r .workspace_mode <<<"$_aq_s")" || return 1
    _aq_fresh="$(jq -r .fresh <<<"$_aq_s")" || return 1
    _aq_precheck="$(jq -r .precheck <<<"$_aq_s")" || return 1
    _aq_prompt="$(jq -r .prompt <<<"$_aq_s")" || return 1
    for _aq_v in "$_aq_trigger" "$_aq_provider" "$_aq_path" "$_aq_mode" "$_aq_precheck" "$_aq_prompt"; do
        [ -n "$_aq_v" ] || return 1
    done
    _aq_edit=(--trigger "$_aq_trigger" --provider "$_aq_provider" --workspace "path:$_aq_path" --workspace-mode "$_aq_mode")
    case "$_aq_fresh" in
        true) _aq_edit+=(--fresh-session) ;;
        false) _aq_edit+=(--reuse-session) ;;
        *) _aq_edit=(); return 1 ;;
    esac
    _aq_edit+=(--precheck "$_aq_precheck" --prompt "$_aq_prompt")
}
