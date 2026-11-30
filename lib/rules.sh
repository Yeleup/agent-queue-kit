#!/usr/bin/env bash
# agent-queue rules [--check]: the entry rule of the project — what an entry session does with a request for a change
# (enqueue it, or take it «сразу» and start its one task agent) — built from templates/agent-queue.md and the
# project's config ({{tests.full}}, {{base_branch}}, {{data_rule}}, {{repo}}). Run through bin/agent-queue, which passes
# the config in AQ_*.
#
# entry_rule boost (a project with Laravel Boost): the rule is the file .ai/guidelines/agent-queue.md, which Boost
#   renders into CLAUDE.md and AGENTS.md («=== .ai/agent-queue rules ===»). `rules` prints it (the owner writes it into
#   that file and runs boost:update with the project's own command); `rules --check` compares it with that file and with
#   both renderings.
# entry_rule files: the rule lives in CLAUDE.md and AGENTS.md of the project between «<!-- agent-queue:begin -->» and
#   «<!-- agent-queue:end -->», as server-kit keeps its rule. `rules` writes or replaces only that block (the files are
#   created when missing, the text around the block is kept); `rules --check` compares the blocks.
#
# The comparison ignores whitespace. Exit 0: done or the same everywhere; 4 (--check): something differs, each place
# named on stdout; 1: an error (message on stderr). -h or --help never reaches this script: bin/agent-queue prints the
# help (lib/help.sh) and runs nothing.
set -euo pipefail
shopt -s inherit_errexit

die() {
    printf '[agent-queue] ERROR: %s\n' "$*" >&2
    exit 1
}
[ -n "${AQ_RESOLVED:-}" ] || die "Run through agent-queue rules: it reads the project's config."
KIT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd -P)"
TEMPLATE="$KIT/templates/agent-queue.md"
MAIN="$AQ_MAIN"
MODE="$(jq -r .entry_rule <<<"$AQ_RESOLVED")"
BEGIN='<!-- agent-queue:begin (agent-queue rules writes this block; edit templates/agent-queue.md of the kit or the config) -->'
END='<!-- agent-queue:end -->'

CHECK=no
case "${1:-}" in
    '') ;;
    --check) CHECK=yes ;;
    *) die "usage: agent-queue rules [--check]" ;;
esac
[ "$#" -le 1 ] || die "usage: agent-queue rules [--check]"

# The rule of this project. The template may hold only the placeholders this kit fills (anything else is an error: a
# template newer than the code, or a typo); they are replaced in one pass, so a value is inserted as written — braces in
# data_rule included — and never read as a placeholder itself.
render() {
    local unknown rule
    unknown="$(jq -Rrs '[match("\\{\\{[^}]*\\}\\}"; "g").string] - ["{{tests.full}}", "{{base_branch}}", "{{data_rule}}", "{{repo}}"] | unique | join(" ")' \
        "$TEMPLATE")" || die "Cannot read $TEMPLATE."
    [ -z "$unknown" ] || die "$TEMPLATE has placeholders this kit does not fill: $unknown."
    rule="$(jq -Rrs --argjson c "$AQ_RESOLVED" '
        gsub("\\{\\{(?<key>tests\\.full|base_branch|data_rule|repo)\\}\\}";
            if .key == "tests.full" then $c.tests.full elif .key == "base_branch" then $c.base_branch
            elif .key == "repo" then $c.repo else $c.data_rule end)' \
        "$TEMPLATE")" || die "Cannot read $TEMPLATE."
    printf '%s\n' "$rule"
}

normalized() { tr -d '[:space:]'; }

# The text between the markers in file $1 (without them), nothing when there is no block. Line ends CR LF count as LF
# (an editor may convert the file). Markers that are not exactly one begin followed by one end are an error, so that a
# broken block is never taken for a missing one and nothing around it is lost.
files_block() {
    local file="$1" markers
    [ -f "$file" ] || return 0
    [ -r "$file" ] || die "Cannot read $file."
    markers="$(awk -v b="$BEGIN" -v e="$END" '{ sub(/\r$/, "") } $0 == b { printf "b" } $0 == e { printf "e" }' "$file")"
    [ -n "$markers" ] || return 0
    [ "$markers" = be ] || die "$file has the markers of the agent-queue block out of order or more than once ($markers): fix it by hand."
    awk -v b="$BEGIN" -v e="$END" '{ sub(/\r$/, "") } $0 == b { f = 1; next } $0 == e { exit } f' "$file"
}

# The contents of file $1, nothing when it does not exist; a file that cannot be read is an error, never «missing».
read_file() {
    [ -e "$1" ] || return 0
    cat "$1" || die "Cannot read $1."
}

# same_text <expected> <actual>: equal apart from whitespace, and the actual one not empty.
same_text() {
    [ -n "$(normalized <<<"$2")" ] && [ "$(normalized <<<"$1")" = "$(normalized <<<"$2")" ]
}

RULE="$(render)"
differs=0
report() {
    if same_text "$RULE" "$2"; then
        printf 'ок        %s\n' "$1"
    else
        printf 'отличается %s\n' "$1"
        differs=1
    fi
}

# Every text is read into a variable first: a failed read ends the command (exit 1), it never compares as «different».
if [ "$MODE" = boost ]; then
    if [ "$CHECK" = no ]; then
        printf '%s\n' "$RULE"
        exit 0
    fi
    text="$(read_file "$MAIN/.ai/guidelines/agent-queue.md")"
    report .ai/guidelines/agent-queue.md "$text"
    for file in CLAUDE.md AGENTS.md; do
        text="$(read_file "$MAIN/$file")"
        text="$(awk '{ sub(/\r$/, "") } $0 == "=== .ai/agent-queue rules ===" { f = 1; next } f && (/^=== / || /^<\/laravel-boost-guidelines>/) { exit } f' <<<"$text")"
        report "$file (сборка Boost)" "$text"
    done
    [ "$differs" = 0 ] || exit 4
    exit 0
fi

if [ "$CHECK" = yes ]; then
    for file in CLAUDE.md AGENTS.md; do
        text="$(files_block "$MAIN/$file")"
        report "$file" "$text"
    done
    [ "$differs" = 0 ] || exit 4
    exit 0
fi

# write_block FILE: the block replaced in place, or appended after a blank line; the rest of the file stays as it is.
write_block() {
    local file="$1" old tmp block
    old="$(files_block "$file")"
    if [ -n "$old" ] && same_text "$RULE" "$old"; then
        printf 'без изменений %s\n' "${file#"$MAIN"/}"
        return 0
    fi
    block="$(printf '%s\n%s\n%s' "$BEGIN" "$RULE" "$END")"
    tmp="$(mktemp "$file.agent-queue.XXXXXXXX")"
    if [ -n "$old" ] || [ -n "$(awk -v b="$BEGIN" '{ sub(/\r$/, "") } $0 == b { print "b" }' "$file" 2>/dev/null)" ]; then
        # ENVIRON, not -v: awk would read backslashes in the rule as escapes.
        BLOCK="$block" awk -v b="$BEGIN" -v e="$END" '
            { line = $0; sub(/\r$/, "", line) } line == b { print ENVIRON["BLOCK"]; skip = 1; next } skip && line == e { skip = 0; next } !skip' "$file" >"$tmp"
    elif [ -s "$file" ]; then
        { cat "$file"; [ -z "$(tail -c 1 "$file")" ] || printf '\n'; printf '\n%s\n' "$block"; } >"$tmp"
    else
        printf '%s\n' "$block" >"$tmp"
    fi
    [ ! -e "$file" ] || chmod --reference="$file" "$tmp"
    mv -f "$tmp" "$file"
    printf 'записано  %s\n' "${file#"$MAIN"/}"
}
for file in CLAUDE.md AGENTS.md; do
    write_block "$MAIN/$file"
done
