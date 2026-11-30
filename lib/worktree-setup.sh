#!/usr/bin/env bash
# The setup of a task's worktree, run by the kit itself (the owner's fallback «б» of 30.11.2026, #54): Orca makes the
# worktree with `--setup skip`, so it runs no setup there, and the task agent runs the project's setup synchronously
# with `agent-queue worktree-setup`, which gives its exit code. Sourced by lib/queue.sh (the command) and lib/setup.sh
# (doctor): both judge a project's setup by the same functions.
#
# Why not Orca's own wait (option «в»): whether Orca waits for the setup before it starts the agent is its effective
# configuration — orca.yaml parsed by Orca's own YAML reader together with the repository's setting, the trust of the
# setup's content and the setup runner it writes — and no public answer of the Orca CLI shows it (Orca 1.4.282: the
# RPC repo.hooks has no CLI command; `worktree create --agent` gives no setup receipt; a runner it cannot write, a setup
# whose content differs from the approved one, an orca.yaml it cannot parse beside a setup of the repository's setting
# only go to Orca's own log, and the agent then starts at once). So the kit asks Orca for no setup and runs it itself.
#
# Which setup: the one Orca's own rule (its effective hook configuration) would pick from public answers — the
# repository's setting in Orca (`orca repo show`: result.repo.hookSettings, its scripts.setup and commandSourcePolicy)
# and the project's orca.yaml (scripts.setup):
#   commandSourcePolicy local-only, run-both or shared-only — that one; none — local-only when the setting has a setup
#   of its own (not blank), shared-only otherwise;
#   local-only: the setting's setup; shared-only: orca.yaml's; run-both: orca.yaml's, then the setting's, joined by a
#   line break; each trimmed of blanks at both ends, a blank one counts as none.
# orca.yaml is read only when the rule needs it, and only in one simple form (aq_yaml_setup) — anything else is refused
# with the line and the reason (the owner rewrites it), never guessed. The setup runs as Orca's runner runs it:
# `bash` with `set -e`, in the worktree, with ORCA_ROOT_PATH (the main checkout) and ORCA_WORKTREE_PATH (the worktree).

# shellcheck disable=SC2034 # AQ_SETUP_* are read by the scripts that source this file
AQ_SETUP_SHARED="" AQ_SETUP_SCRIPT="" AQ_SETUP_SOURCE=none AQ_SETUP_POLICY="" AQ_SETUP_REASON=""

# The reader of orca.yaml's scripts.setup (aq_yaml_setup). It prints «none», «setup» and the lines of the script, or
# «refuse<TAB><line number><TAB><reason>». The simple form:
#   - a top-level line is «key:» or «key: value» at the start of the line, each key once; «scripts:» has nothing after
#     it but a comment, and its keys follow on the lines below, all at one indentation, each once;
#   - «setup:» is a literal block — «setup: |» (or |- or |+) and its lines below, indented deeper than «setup:», the
#     block's indentation the one of its first line; one line of plain text («setup: make bootstrap», no quote, no
#     « #» and no «: » in it); or empty, ~ or null — no setup;
#   - comments (lines starting with #) outside the block, blank lines; no tab in an indentation, no document markers
#     (--- or ...), no flow ({…}, […]), anchors, tags or quoted keys.
AQ_YAML_SETUP_AWK='
function ind(s) { match(s, /^ */); return RLENGTH }
function refuse(why) { printf "refuse\t%d\t%s\n", NR, why; failed = 1; exit }
BEGIN { mode = ""; in_scripts = 0; child = -1; setup = "none"; bn = 0 }
{
    line = $0
    if (mode == "block") {
        if (line ~ /^[ \t]*$/) { if (bind >= 0) blk[++bn] = ""; next }
        i = ind(line)
        if (bind < 0) {
            if (i > child) bind = i
            else mode = ""
        }
        if (mode == "block") {
            if (i >= bind) { blk[++bn] = substr(line, bind + 1); next }
            if (i > child) refuse("a line of the block of setup indented less than the first line of the block")
            mode = ""
        }
    }
    if (line ~ /^[ \t]*$/) next
    if (line ~ /^ *\t/) refuse("a tab in the indentation: indent with spaces")
    i = ind(line)
    if (mode == "skip") { if (i > skip_at) next; mode = "" }
    if (mode == "after") {
        if (i > child) refuse("the value of setup goes on, on a line below it: write the setup as a block «setup: |»")
        mode = ""
    }
    if (substr(line, i + 1, 1) == "#") next
    if (i == 0) {
        in_scripts = 0
        if (line ~ /^(---|\.\.\.)([ \t]|$)/) refuse("a YAML document marker: orca.yaml is one document without markers")
        if (line !~ /^[A-Za-z_][A-Za-z0-9_-]*:([ \t]|$)/) refuse("a top-level line that is not «key:» or «key: value»")
        key = line; sub(/:.*/, "", key)
        if (key in top) refuse("the key «" key "» a second time")
        top[key] = 1
        rest = substr(line, length(key) + 2)
        if (key == "scripts") {
            if (rest !~ /^[ \t]*(#.*)?$/) refuse("«scripts:» with a value on its own line: its keys go on the lines below it")
            in_scripts = 1; child = -1
            next
        }
        mode = "skip"; skip_at = 0
        next
    }
    if (!in_scripts) refuse("an indented line outside «scripts:»")
    if (child < 0) child = i
    if (i < child) refuse("the keys of «scripts:» at different indentations")
    if (i > child) refuse("an indented line under a key of «scripts:» that has no block")
    if (line !~ /^ *[A-Za-z_][A-Za-z0-9_-]*:([ \t]|$)/) refuse("a line of «scripts:» that is not «key:» or «key: value»")
    key = substr(line, i + 1); sub(/:.*/, "", key)
    if (key in sub_keys) refuse("the key «scripts." key "» a second time")
    sub_keys[key] = 1
    rest = substr(line, i + length(key) + 2); sub(/^[ \t]+/, "", rest)
    if (key != "setup") { mode = "skip"; skip_at = child; next }
    if (rest ~ /^\|[-+]?[ \t]*(#.*)?$/) { mode = "block"; bind = -1; setup = "setup"; next }
    if (rest ~ /^[|>]/) refuse("a block of setup other than «|», «|-» or «|+» (no folded «>», no indentation number)")
    if (rest ~ /^(#.*)?$/ || rest ~ /^(~|null|Null|NULL)[ \t]*$/) { mode = "after"; next }
    if (rest ~ /^["\047\[{&*!%@`]/) refuse("a quoted or special value of setup: write it as a block «setup: |»")
    if (rest ~ /[ \t]#/ || rest ~ /:[ \t]/ || rest ~ /:$/) refuse("« #» or «: » in the one-line value of setup: write it as a block «setup: |»")
    sub(/[ \t]+$/, "", rest)
    blk[++bn] = rest; setup = "setup"; mode = "after"
}
END {
    if (failed) exit
    print setup
    if (setup == "setup") for (k = 1; k <= bn; k++) print blk[k]
}'

# aq_trim <text>: the text without blanks (spaces, tabs, line breaks) at both ends, as Orca trims a setup.
aq_trim() {
    if [[ "$1" =~ ^[[:space:]]*(.*[^[:space:]])[[:space:]]*$ ]]; then
        printf '%s' "${BASH_REMATCH[1]}"
    fi
}

# aq_yaml_setup <orca.yaml text>: sets AQ_SETUP_SHARED to its scripts.setup (empty for none) and returns 0; returns 4
# with AQ_SETUP_REASON («orca.yaml, line <n>: <why>») when the text is not in the simple form; 1 when awk fails.
aq_yaml_setup() {
    local out head
    AQ_SETUP_SHARED="" AQ_SETUP_REASON=""
    out="$(printf '%s\n' "$1" | sed 's/\r$//' | awk "$AQ_YAML_SETUP_AWK")" || return 1
    head="${out%%$'\n'*}"
    case "$head" in
        none) ;;
        setup)
            AQ_SETUP_SHARED="${out#setup}"
            AQ_SETUP_SHARED="${AQ_SETUP_SHARED#$'\n'}"
            ;;
        refuse$'\t'*)
            head="${head#refuse$'\t'}"
            AQ_SETUP_REASON="orca.yaml, line ${head%%$'\t'*}: ${head#*$'\t'}"
            return 4
            ;;
        *) return 1 ;;
    esac
}

# aq_effective_setup <orca.yaml: yes|no> <its text> <answer of `orca repo show --json`>: the setup the kit runs, by
# Orca's rule above. Sets AQ_SETUP_SCRIPT (trimmed; empty when there is none), AQ_SETUP_SOURCE (orca.yaml, orca — the
# repository's setting in Orca —, orca.yaml+orca, or none) and AQ_SETUP_POLICY (the command source the rule took);
# returns 0. Returns 4 with AQ_SETUP_REASON when orca.yaml is needed and not in the simple form, or the setting's setup
# is no text; 1 when Orca's answer is no repository (not ok, not JSON) or a tool fails.
aq_effective_setup() {
    local present="$1" text="$2" answer="$3" fields local_setup policy shared status
    AQ_SETUP_SCRIPT="" AQ_SETUP_SOURCE=none AQ_SETUP_POLICY="" AQ_SETUP_REASON=""
    fields="$(jq -sc 'if length == 1 and (.[0] | type) == "object" and .[0].ok == true and (.[0].result.repo | type) == "object"
        then (.[0].result.repo.hookSettings // {}) | {setup: (.scripts.setup // ""), policy: (.commandSourcePolicy // "")}
        else error("no repository") end' <<<"${answer:-}" 2>/dev/null)" || return 1
    if ! jq -e '(.setup | type) == "string" and (.policy | type) == "string"' <<<"$fields" >/dev/null 2>&1; then
        AQ_SETUP_REASON="the setup of the repository's setting in Orca (orca repo show: hookSettings.scripts.setup) is no text"
        return 4
    fi
    local_setup="$(jq -j .setup <<<"$fields")" && policy="$(jq -r .policy <<<"$fields")" || return 1
    local_setup="$(aq_trim "${local_setup//$'\r\n'/$'\n'}")"
    case "$policy" in
        local-only | run-both | shared-only) ;;
        *) if [ -n "$local_setup" ]; then policy="local-only"; else policy="shared-only"; fi ;;
    esac
    AQ_SETUP_POLICY="$policy"
    shared=""
    if [ "$policy" != local-only ] && [ "$present" = yes ]; then
        status=0
        aq_yaml_setup "$text" || status=$?
        [ "$status" = 0 ] || return "$status"
        shared="$(aq_trim "$AQ_SETUP_SHARED")"
    fi
    case "$policy" in
        local-only) AQ_SETUP_SCRIPT="$local_setup"; [ -z "$local_setup" ] || AQ_SETUP_SOURCE=orca ;;
        shared-only) AQ_SETUP_SCRIPT="$shared"; [ -z "$shared" ] || AQ_SETUP_SOURCE=orca.yaml ;;
        run-both)
            if [ -n "$shared" ] && [ -n "$local_setup" ]; then
                AQ_SETUP_SCRIPT="$shared"$'\n'"$local_setup" AQ_SETUP_SOURCE=orca.yaml+orca
            elif [ -n "$shared" ]; then
                AQ_SETUP_SCRIPT="$shared" AQ_SETUP_SOURCE=orca.yaml
            elif [ -n "$local_setup" ]; then
                AQ_SETUP_SCRIPT="$local_setup" AQ_SETUP_SOURCE=orca
            fi
            ;;
    esac
    if [[ "$AQ_SETUP_SCRIPT" == '#!'* ]]; then
        AQ_SETUP_REASON="the setup ($AQ_SETUP_SOURCE) starts with «#!»: the kit runs its lines with bash and set -e, as Orca's runner does — remove that line"
        return 4
    fi
}

# aq_setup_source_text <source>: the source of a setup in words, for the owner.
aq_setup_source_text() {
    case "$1" in
        orca.yaml) echo "scripts.setup из orca.yaml" ;;
        orca) echo "подготовка из настройки репозитория в Orca" ;;
        orca.yaml+orca) echo "scripts.setup из orca.yaml и подготовка из настройки репозитория в Orca" ;;
        *) echo "подготовки нет" ;;
    esac
}
