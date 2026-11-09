# shellcheck shell=bash
# shellcheck disable=SC2034 # the variables are read by the scripts that source this file
# The base of the Codex runs that view pages in Orca's built-in browser: `agent-queue review-doc --pages` and `--dir`
# (lib/review-doc.sh) and `agent-queue review-app` (lib/review-app.sh). A run checks that Orca answers, makes a browser
# profile of its own (empty: no cookies or storage of the owner) and opens its tab in Orca's window, beside the calling
# terminal; Codex drives that tab with the Orca CLI from its shell, in a sandbox that reads everything, writes only the
# directory of the screenshots and has the network — the Orca CLI reaches Orca through its socket, which `-s read-only`
# refuses. A run counts only when Codex opened what it had to view, and at the end — also on an error or a signal — the
# command closes every tab of the run and then deletes its profile. Each script defines die and its own traps before it
# sources this file.
#
#   check_text <what> <file>       a readable, non-empty text file (no NUL byte), or die
#   review_checkouts <main>        TREES := every checkout of the clone (the main one and its worktrees), canonical
#   checkout_of <canonical path>   the checkout the path lies in (stdout), status 1 when it lies in none
#   marked <mark>                  the ids of the processes whose environment has the entry <mark>, equal to it as a whole
#   stop_marked <mark>             TERM, then KILL, every such process (a process group it leads too) and wait for them
#   answers <port> [<host> [<path>]]
#                                  an HTTP server answers HEAD <path> (/ by default) on <host> (127.0.0.1) and <port>
#   toml_string <text>             a TOML string for codex -c
#   file_url <absolute path>       its file:// URL, each name percent-encoded
#   orca_cli                       ORCA := the Orca CLI — ORCA_CLI_COMMAND when it is set, otherwise orca-ide, never a
#                                  bare orca —, as an absolute path, or die
#   orca_ready                     Orca answers and has its desktop window (orca status), or die with the reason
#   browser_open <label> <url>     PROFILE := a new browser profile of the run, PAGE := its tab at <url>, or die
#   browser_close [<events>]       closes the tabs of the run, then deletes its profile; once
#   sandbox_settings <array> <dir> appends to the array <array> the -c settings of the sandbox of a browser run
#   checkout_state <checkout> <file>
#                                  HEAD and `git status --porcelain` of the checkout, written to <file>
#   orca_calls <events> <prefix>...
#                                  one line per Orca command in the events of `codex exec --json`: «viewed» for a
#                                  completed `goto --url` or `tab create --url` to one of the prefixes, «other» otherwise
#   orca_pages <events>            the page ids the completed `tab create` commands of those events printed

# The permissions profile of the Codex runs with the browser (sandbox_settings), and the run's browser: the Orca CLI,
# the profile and the tab (browser_open). ORCA_LOG: a file of the run's temporary directory, set by the script, for what
# the Orca CLI says on stderr — its answers with --json, errors too, come on stdout.
SANDBOX_PROFILE=agent_queue_review
ORCA=""
PROFILE=""
PAGE=""
ORCA_LOG=""

# check_text <what> <file>: a readable, non-empty text file (no NUL byte), or the reason and exit 1.
check_text() {
    local what="$1" file="$2" size text
    [ -e "$file" ] || die "$what $file does not exist."
    [ -f "$file" ] || die "$what $file is not a file."
    [ -r "$file" ] || die "$what $file cannot be read."
    [ -s "$file" ] || die "$what $file is empty."
    size="$(wc -c <"$file")" || die "cannot read $what $file."
    text="$(tr -d '\000' <"$file" | wc -c)" || die "cannot read $what $file."
    [ "$size" = "$text" ] || die "$what $file is not a text file (it has NUL bytes)."
}

# review_checkouts <main>: TREES := the checkouts of the clone (the main one and its worktrees), canonical — symlinks
# and `..` resolved —, so that a path into one counts as inside whatever way it is written.
TREES=()
review_checkouts() {
    local trees line tree
    trees="$(git -C "$1" worktree list --porcelain)" || die "cannot list the checkouts of $1."
    TREES=()
    while IFS= read -r line; do
        [[ "$line" == "worktree "* ]] || continue
        tree="$(realpath -m -- "${line#worktree }")" || die "cannot resolve the checkout ${line#worktree }."
        TREES+=("${tree%/}")
    done < <(printf '%s\n' "$trees")
}
# checkout_of <canonical path>: the checkout the path lies in (stdout), status 1 when it lies in none.
checkout_of() {
    local tree
    for tree in "${TREES[@]}"; do
        case "$1/" in
            "$tree/"*)
                printf '%s\n' "${tree:-/}"
                return 0
                ;;
        esac
    done
    return 1
}

# marked <mark>: the ids of the processes whose environment has <mark>, an entry equal to it as a whole. A mark is the
# name and a hex token of the run, never a path: grep takes each line of a pattern for a pattern of its own.
# shellcheck disable=SC2329 # run by the cleanup of review-app
marked() {
    grep -lzxF -- "$1" /proc/[0-9]*/environ 2>/dev/null | sed -n 's|^/proc/\([0-9]*\)/environ$|\1|p' || true
}
# stop_marked <mark>: TERM, then KILL, every process with the mark — the processes of a stand, whatever started them; a
# process that leads a process group of its own takes its whole group along, never this command's — and waits for them.
# shellcheck disable=SC2329 # run by the cleanup of review-app
stop_marked() {
    local signal pids pid group own
    own="$(ps -o pgid= -p "$$" 2>/dev/null | tr -d ' ')" || own=""
    for signal in TERM KILL; do
        pids="$(marked "$1")"
        [ -n "$pids" ] || return 0
        for pid in $pids; do
            group="$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d ' ')" || group=""
            if [ "$group" = "$pid" ] && [ "$group" != "$own" ]; then
                kill "-$signal" -- "-$group" 2>/dev/null || true
            fi
            kill "-$signal" "$pid" 2>/dev/null || true
        done
        for _ in $(seq 50); do
            [ -n "$(marked "$1")" ] || return 0
            sleep 0.1
        done
    done
}

# answers <port> [<host> [<path>]]: an HTTP server answers a request on <host>:<port> (127.0.0.1 by default) — any
# status line counts.
answers() {
    local reply host="${2:-127.0.0.1}" path="${3:-/}"
    reply="$({ exec 3<>"/dev/tcp/$host/$1" && printf 'HEAD %s HTTP/1.0\r\n\r\n' "$path" >&3 && timeout 5 head -n 1 <&3; } 2>/dev/null)" \
        || return 1
    [[ "$reply" == HTTP/* ]]
}

# toml_string <text>: a TOML value for codex -c (a JSON string is a TOML basic string).
toml_string() { jq -n --arg text "$1" '$text'; }

# file_url <absolute path>: file:// and the path, each name percent-encoded (a space, Cyrillic).
file_url() { jq -rn --arg path "$1" '"file://" + ($path | split("/") | map(@uri) | join("/"))'; }

# orca_cli: ORCA := the Orca CLI as an absolute path — ORCA_CLI_COMMAND when it is set (Orca sets it in its terminals),
# otherwise orca-ide. Never a bare `orca`: on Linux outside an Orca terminal that is GNOME's screen reader.
orca_cli() {
    local cli="${ORCA_CLI_COMMAND:-orca-ide}" found
    found="$(command -v -- "$cli")" || die "the Orca CLI $cli is missing (ORCA_CLI_COMMAND, otherwise orca-ide): the review views the pages in Orca's built-in browser — install Orca and register its CLI."
    [[ "$found" == /* ]] || found="$PWD/$found"
    ORCA="$found"
}

# orca_run <args...>: the Orca CLI, its stderr to ORCA_LOG, stopped after 60 s should Orca hang.
orca_run() { timeout 60 "$ORCA" "$@" 2>"${ORCA_LOG:-/dev/null}"; }

# orca_error <stdout>: the reason in an answer of the Orca CLI — the code and message of its JSON error, otherwise the
# first lines of its stdout or of its stderr (ORCA_LOG).
orca_error() {
    local reason
    reason="$(jq -rs 'map(objects | .error | objects | "\(.code // "error"): \(.message // "")") | first // empty' <<<"$1" 2>/dev/null)" \
        || reason=""
    [ -n "$reason" ] || reason="$(head -n 3 <<<"$1" | paste -sd ' ' -)"
    [ -n "$reason" ] || [ -z "$ORCA_LOG" ] || reason="$(head -n 3 -- "$ORCA_LOG" 2>/dev/null | paste -sd ' ' -)"
    printf '%s\n' "${reason:-no answer}"
}

# orca_ready: Orca answers (`orca status`: the runtime reachable) and has its desktop window, which hosts the browser;
# otherwise the reason and exit 1, before the run starts anything.
orca_ready() {
    local out window code=0
    out="$(orca_run status --json)" || code=$?
    [ "$code" != 124 ] || die "the Orca CLI $ORCA did not answer within 60 s (orca status): the review views the pages in Orca's built-in browser — open the Orca app."
    [ "$code" = 0 ] || die "the Orca CLI $ORCA failed (exit $code): $(orca_error "$out") — the review views the pages in Orca's built-in browser: open the Orca app."
    jq -e '.ok == true and .result.runtime.reachable == true' >/dev/null 2>&1 <<<"$out" \
        || die "Orca does not answer (orca status: $(jq -r 'def shown: if . == null then "?" else tostring end; "app running: \(.result.app.running | shown), runtime: \(.result.runtime.state | shown)"' <<<"$out" 2>/dev/null || orca_error "$out")): open the Orca app — the review views the pages in its built-in browser."
    window="$(jq -r '.result.app.desktopWindowStatus // "available"' <<<"$out" 2>/dev/null)" || window=""
    [ "$window" = available ] \
        || die "Orca has no desktop window (orca status: desktopWindowStatus ${window:-unreadable}): its built-in browser needs the Orca app open on this computer."
}

# browser_open <label> <url>: PROFILE := a new isolated browser profile of this run, PAGE := its tab at <url>, opened in
# Orca's window in a pane beside the calling terminal (where the owner sees it, and Orca draws it). Orca refusing
# either — browser_host_unavailable: the desktop that hosts the browser is away — is exit 1 with its reason; the cleanup
# deletes a profile already made.
browser_open() {
    local out
    out="$(orca_run tab profile create --label "$1" --scope isolated --json)" \
        || die "Orca could not create the browser profile of this run: $(orca_error "$out")."
    PROFILE="$(jq -r '.result.profile.id // empty' <<<"$out" 2>/dev/null)" || PROFILE=""
    [ -n "$PROFILE" ] || die "Orca created no browser profile (tab profile create): $(orca_error "$out")."
    out="$(orca_run tab create --url "$2" --profile "$PROFILE" --split right --json)" \
        || die "Orca could not open the tab of this run in its browser: $(orca_error "$out")."
    PAGE="$(jq -r '.result.browserPageId // empty' <<<"$out" 2>/dev/null)" || PAGE=""
    [ -n "$PAGE" ] || die "Orca opened no tab (tab create): $(orca_error "$out")."
}

# browser_close [<events>]: closes every tab of this run — the tabs of its profile, wherever they are, its own tab and
# the tabs the completed `tab create` commands in the events of Codex printed — and then deletes the profile; run once.
# The tabs go first: a profile deleted with a tab still open hands the tab over to the owner's default profile. A tab of
# the profile Orca does not close keeps the profile, and the command says so on stderr; nothing of this changes the
# exit code.
# shellcheck disable=SC2329 # run by the cleanup of the scripts
browser_close() {
    local events="${1:-}" pages="" list page left out
    [ -n "$PROFILE" ] || return 0
    [ -z "$PAGE" ] || pages="$PAGE"$'\n'
    if [ -n "$events" ] && [ -s "$events" ]; then
        pages+="$(orca_pages "$events" 2>/dev/null)"$'\n' || true
    fi
    list="$(orca_run tab list --worktree all --json)" || list=""
    pages+="$(jq -r --arg profile "$PROFILE" '.result.tabs[]? | select(.profileId == $profile) | .browserPageId' <<<"$list" 2>/dev/null)" \
        || true
    while IFS= read -r page; do
        [ -n "$page" ] || continue
        # A tab closed already answers browser_tab_not_found.
        orca_run tab close --page "$page" --json >/dev/null || true
    done < <(printf '%s\n' "$pages" | sort -u)
    left="?"
    if list="$(orca_run tab list --worktree all --json)"; then
        left="$(jq -r --arg profile "$PROFILE" '[.result.tabs[] | select(.profileId == $profile) | .browserPageId] | join(" ")' <<<"$list" 2>/dev/null)" \
            || left="?"
    fi
    if [ -n "$left" ]; then
        printf '[agent-queue] WARNING: tabs of the browser profile of this review are still open in Orca (%s): close them there; the profile %s stays until then.\n' \
            "${left/#\?/they could not be listed}" "$PROFILE" >&2
    elif ! out="$(orca_run tab profile delete --profile "$PROFILE" --json)" \
        || ! jq -e '.result.deleted == true' >/dev/null 2>&1 <<<"$out"; then
        printf '[agent-queue] WARNING: Orca did not delete the browser profile %s of this review: %s\n' "$PROFILE" "$(orca_error "$out")" >&2
    fi
    PROFILE=""
}

# browser_prompt <what>: the part of the prompt on Orca's browser — <what> is viewed in it, with the Orca CLI ORCA, in
# the tab PAGE of the profile PROFILE, by which commands, and what Codex never does with Orca.
browser_prompt() {
    local o p
    o="$(printf '%q' "$ORCA")"
    p="--page $PAGE"
    cat <<EOF
You view $1 in Orca's built-in browser — the browser of the Orca app on this computer — with the Orca CLI $o. This run
has a browser profile of its own, empty (no cookies or storage of the owner), and its own tab, which the command opened
in Orca's window: page $PAGE. Use no other browser: not a browser tool of your own, not the owner's Chrome, not
claude.ai, not computer use. Run each Orca command as a shell command of its own, with the executable and the URL written
out in full and with $p (in a tab you opened yourself: its own page id); a command that fails says why:
- $o goto $p --url <URL> --json — open a page in the tab;
- $o snapshot $p — read it: its text, and its controls with refs such as @e3 (--interactive: the controls only);
- $o click $p --element @e3 --json, $o fill $p --element @e4 --value <text> --json, and hover, select, check,
  keypress --key Enter, scroll --direction down --amount 800 the same way — use the page; each action reports what it
  changed;
- $o viewport $p --width 390 --height 844 --mobile --json — the phone width; --width 1440 --height 900 the desktop
  one. A page load (goto, reload, a link) resets it: set it again after each;
- $o screenshot $p --json — a picture of what the tab shows, saved to the file it names (full-screenshot: the whole
  page): look at that file (view_image). Orca draws a tab only while it is on screen: when a screenshot fails with
  «did not draw a frame», check the layout with $o eval $p --expression '<JavaScript>' --json instead — the boxes of
  the elements, text that overflows or is cut off, elements that overlap — and say in the report which screens you
  checked without a picture;
- $o console $p --json and $o network $p --json — the errors and the requests of the page; $o wait $p --load load
  --json — wait for a load.
A second tab only to see two pages side by side: $o tab create --url <URL> --profile $PROFILE --split right --json, then
its browserPageId as --page. Never touch another tab or profile, never close a tab or the profile — the command closes
them when you are done —, and run no other Orca command (no worktree, terminal, orchestration or artifact command).
EOF
}

# sandbox_settings <array> <dir>: appends to the array named <array> the -c settings of the sandbox of a Codex run with
# the browser — the permissions profile agent_queue_review: everything readable and nothing writable, as `-s
# read-only`, but with the network, without which the Orca CLI cannot reach Orca (`-s read-only` refuses its socket:
# runtime_access_denied), and <dir> writable, where the Orca CLI saves its screenshots (ORCA_BROWSER_SCREENSHOT_TMPDIR in
# the environment of Codex's commands). No -s with it: codex refuses both.
sandbox_settings() {
    local -n settings_out="$1"
    local dir="$2" profile="permissions.$SANDBOX_PROFILE"
    settings_out+=(-c "default_permissions=\"$SANDBOX_PROFILE\"" -c "$profile.extends=\":read-only\""
        -c "$profile.network.enabled=true" -c "$profile.filesystem={$(toml_string "$dir")=\"write\"}"
        -c "shell_environment_policy.set.ORCA_BROWSER_SCREENSHOT_TMPDIR=$(toml_string "$dir")")
}

# checkout_state <checkout> <file>: HEAD and `git status --porcelain` of the checkout, written to <file>; taken right
# before and right after Codex, as in the review of code: Codex leaves `-s read-only` for the browser. No optional lock:
# the index of the checkout is not written.
checkout_state() {
    local status head
    status="$(git -C "$1" --no-optional-locks status --porcelain --untracked-files=normal)" \
        || die "cannot read the checkout $1 (git status)."
    head="$(git -C "$1" rev-parse -q --verify 'HEAD^{commit}')" || head="(no commit)"
    printf 'HEAD %s\n%s\n' "$head" "$status" >"$2" || die "cannot write $2."
}

# ORCA_COMMANDS: the jq definitions of orca_calls and orca_pages. items: each shell command of the events of `codex exec
# --json` (item.completed of type command_execution) that names the Orca CLI $exe as a word — its path, or its name —,
# however the command quotes it. opens($prefix): the command is a `goto` or `tab create` whose --url begins with
# $prefix; a prefix that does not end with / ends where the URL's path, query or fragment begins. esc: a text as a
# regular expression that matches it as it is.
ORCA_COMMANDS=""
read -r -d '' ORCA_COMMANDS <<'JQ' || true
def esc: gsub("(?<c>[\\\\.^$|?*+()\\[\\]{}/-])"; "\\\(.c)");
def runs_orca: test("(^|[\\s\\\\\"'(;&|=])(" + ($exe | esc) + "|" + ($exe | split("/") | last | esc) + ")([\\\\\"'\\s;&|)]|$)");
def items: fromjson? | select(type == "object" and .type == "item.completed") | .item | objects
    | select(.type == "command_execution" and (.command | type) == "string" and (.command | runs_orca));
def opens($prefix): test("(^|[\\s\\\\\"';&|(])(goto|tab\\s+create)\\s(.*\\s)?--url[\\s=]+[\\\\\"']*" + ($prefix | esc)
    + (if ($prefix | endswith("/")) then "" else "(?=[/?#\\\\\"'\\s;&|)]|$)" end));
JQ

# orca_calls <events> <prefix>...: for each Orca command of the events, «viewed» when it completed with exit code 0 and
# opens one of the prefixes, «other» otherwise; a line that is no event is skipped.
orca_calls() {
    local events="$1"
    shift
    jq -Rr --arg exe "$ORCA" "$ORCA_COMMANDS"'
        items | if .status == "completed" and .exit_code == 0 and (.command as $c | any($ARGS.positional[]; . as $p | $c | opens($p)))
            then "viewed" else "other" end' --args "$@" <"$events"
}

# orca_pages <events>: the page id each completed `tab create` of the events printed (its JSON answer), one per line.
orca_pages() {
    jq -Rr --arg exe "$ORCA" "$ORCA_COMMANDS"'
        items | select(.status == "completed" and (.command | test("tab\\s+create")))
        | (.aggregated_output // "") | strings | scan("\"browserPageId\"\\s*:\\s*\"([^\"]+)\"") | .[0]' <"$1"
}
