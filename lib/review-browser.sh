# shellcheck shell=bash
# shellcheck disable=SC2034 # the variables are read by the scripts that source this file
# The base of the Codex runs that view pages in Orca's built-in browser: `agent-queue review-doc --pages` and `--dir`
# (lib/review-doc.sh) and `agent-queue review-app` (lib/review-app.sh). A run checks that Orca answers, makes a browser
# profile of its own (empty: no cookies or storage of the owner) and opens its tab in Orca's window, beside the calling
# terminal; Codex drives that tab with the Orca CLI from its shell, in a sandbox that reads everything, writes only the
# directory of the screenshots and has the network — the Orca CLI reaches Orca through its socket, which `-s read-only`
# refuses. A run counts only when Codex opened what it had to view — with a command of the Orca CLI run on its own, in
# a tab of the run, whose own answer says ok —, and at the end — also on an error or a signal — the command closes every
# tab of the run, never one that was open before it, and then deletes its profile. Each script defines die and its own
# traps before it sources this file.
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
#   orca_run <args...>             the Orca CLI with the arguments: its answer on stdout, its stderr to ORCA_LOG, stopped
#                                  after 60 s (status 124)
#   orca_error <stdout>            the reason in an answer of the Orca CLI (stdout): the code and message of its JSON
#                                  error, otherwise its first lines or those of ORCA_LOG
#   orca_answer <stdout> <filter> [<jq option>...]
#                                  the jq filter on the answer of the Orca CLI (stdout), printed raw; status 0 only when
#                                  the stdout is exactly one JSON object and the filter gives neither false nor null
#   orca_ready                     Orca answers and has its desktop window (orca status), or die with the reason
#   browser_open <label> <url>     BEFORE := the tabs open in Orca, PROFILE := a new browser profile of the run labelled
#                                  <label>, PAGE := its tab at <url>, or die
#   browser_close [<events>]       closes the tabs of the run, then deletes its profile; once
#   browser_prompt <what>          the part of the prompt on Orca's browser (stdout): <what> is viewed there, with which
#                                  CLI, tab and commands, and what counts as viewing
#   sandbox_settings <array> <dir> appends to the array <array> the -c settings of the sandbox of a browser run
#   checkout_state <checkout> <file>
#                                  HEAD and `git status --porcelain` of the checkout, written to <file>, or die
#   orca_calls <events> <prefix>...
#                                  one line per Orca command in the events of `codex exec --json`: «viewed» for a goto
#                                  in a tab of the run or a tab create of its profile, to one of the prefixes, run on its
#                                  own and answered ok; «other» otherwise
#   orca_pages <events>            the page ids made by the tab create commands of those events run on their own and
#                                  answered ok

# The permissions profile of the Codex runs with the browser (sandbox_settings), and the run's browser: the Orca CLI,
# the profile and the tab (browser_open), the label of the profile and whether Orca may have made it without saying so
# (PROFILE_PENDING), and the tabs open before the run (BEFORE), which the cleanup never closes. ORCA_LOG: a file of the
# run's temporary directory, set by the script, for what the Orca CLI says on stderr — its answers with --json, errors
# too, come on stdout.
SANDBOX_PROFILE=agent_queue_review
ORCA=""
PROFILE=""
PROFILE_LABEL=""
PROFILE_PENDING=""
PAGE=""
BEFORE=""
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

# orca_answer <stdout> <filter> [<jq option>...]: the jq <filter> on the answer of the Orca CLI (its stdout with
# --json), its output printed raw; status 0 only when the stdout is exactly one JSON object and the filter gives a value
# that is neither false nor null. The stdout is read as a whole (slurp), so that the filter always runs: on an input
# without any JSON value jq 1.6 runs no filter, and `jq -e` then answers 0 — no answer, several values or no JSON at all
# are never an answer.
orca_answer() {
    local out="$1" filter="$2"
    shift 2
    jq -rse "$@" "if length == 1 and (.[0] | type) == \"object\" then .[0] | ($filter) else error(\"no answer\") end" \
        <<<"$out" 2>/dev/null
}

# orca_ready: Orca answers (`orca status`: the runtime reachable) and has its desktop window, which hosts the browser;
# otherwise the reason and exit 1, before the run starts anything.
orca_ready() {
    local out window state code=0
    out="$(orca_run status --json)" || code=$?
    [ "$code" != 124 ] || die "the Orca CLI $ORCA did not answer within 60 s (orca status): the review views the pages in Orca's built-in browser — open the Orca app."
    [ "$code" = 0 ] || die "the Orca CLI $ORCA failed (exit $code): $(orca_error "$out") — the review views the pages in Orca's built-in browser: open the Orca app."
    if ! orca_answer "$out" '.ok == true and .result.runtime.reachable == true' >/dev/null; then
        state="$(orca_answer "$out" 'def shown: if . == null then "?" else tostring end;
            "app running: \(.result.app.running | shown), runtime: \(.result.runtime.state | shown)"')" || state="$(orca_error "$out")"
        die "Orca does not answer (orca status: $state): open the Orca app — the review views the pages in its built-in browser."
    fi
    window="$(orca_answer "$out" '.result.app.desktopWindowStatus // "available"')" || window=""
    [ "$window" = available ] \
        || die "Orca has no desktop window (orca status: desktopWindowStatus ${window:-unreadable}): its built-in browser needs the Orca app open on this computer."
}

# browser_open <label> <url>: BEFORE := the page ids of the tabs open in Orca before this run, which the cleanup never
# closes; PROFILE := a new isolated browser profile of this run labelled <label> (unique to the run); PAGE := its tab at
# <url>, opened in Orca's window in a pane beside the calling terminal (where the owner sees it, and Orca draws it).
# Orca refusing any of them — browser_host_unavailable: the desktop that hosts the browser is away — is exit 1 with its
# reason. A profile Orca may have made without saying so stays pending (PROFILE_PENDING), and the cleanup looks for it
# by its label: no answer, none within 60 s, a signal while it answers, an answer that is not one JSON object, and an
# error of the way to Orca, which says nothing of what Orca did — the CLI's runtime_timeout, runtime_unavailable (Orca
# closed the connection before it answered) and invalid_runtime_response. Only one answer that says ok with the id of
# the profile, or one that says no for another reason, tells what Orca did.
browser_open() {
    local out code=0 late=""
    out="$(orca_run tab list --worktree all --json)" || die "Orca could not list the tabs of its browser: $(orca_error "$out")."
    # Its list of tabs, empty or not.
    BEFORE="$(orca_answer "$out" 'if .ok == true and (.result.tabs | type) == "array"
        then [.result.tabs[] | .browserPageId | strings] | join("\n") else error("no list of tabs") end')" \
        || die "Orca listed no tabs of its browser (tab list): $(orca_error "$out")."
    PROFILE_LABEL="$1"
    PROFILE_PENDING=yes
    out="$(orca_run tab profile create --label "$1" --scope isolated --json)" || code=$?
    PROFILE="$(orca_answer "$out" 'if .ok == true and (.result.profile.id | type) == "string" then .result.profile.id
        else error("no profile") end')" || PROFILE=""
    # What Orca did: it made the profile, or it refused it.
    if [ -n "$PROFILE" ] || orca_answer "$out" '.ok == false and ((.error.code // "") as $code
        | any("runtime_timeout", "runtime_unavailable", "invalid_runtime_response"; . == $code) | not)' >/dev/null; then
        PROFILE_PENDING=""
    fi
    if [ "$code" != 0 ] || [ -z "$PROFILE" ]; then
        [ "$code" != 124 ] || late=", no answer within 60 s"
        [ -z "$PROFILE_PENDING" ] \
            || die "Orca did not confirm the browser profile of this run (tab profile create$late): $(orca_error "$out"). A profile «$1» Orca may have made all the same is looked up by that label and deleted."
        die "Orca could not create the browser profile of this run: $(orca_error "$out")."
    fi
    out="$(orca_run tab create --url "$2" --profile "$PROFILE" --split right --json)" \
        || die "Orca could not open the tab of this run in its browser: $(orca_error "$out")."
    PAGE="$(orca_answer "$out" 'if .ok == true and (.result.browserPageId | type) == "string" then .result.browserPageId
        else error("no tab") end')" || PAGE=""
    [ -n "$PAGE" ] || die "Orca opened no tab (tab create): $(orca_error "$out")."
}

# browser_close [<events>]: closes every tab of this run — its own tab, the tabs Codex made with a tab create run on its
# own (orca_pages of the events) and the tabs of its profile, wherever they are; never a tab open before the run — and
# then deletes the profile; run once. The tabs go first: a profile deleted with a tab still open hands the tab over to
# the owner's default profile. A tab of the profile Orca does not close keeps the profile, and so do tabs Orca does not
# list (no answer, or none that reads as one list), and the command says so on stderr. A pending profile is the one with
# the label of the run, if Orca made it; when Orca cannot list its profiles, the command names the label on stderr.
# Nothing of this changes the exit code.
# shellcheck disable=SC2329 # run by the cleanup of the scripts
browser_close() {
    local events="${1:-}" profiles="$PROFILE" pending="$PROFILE_PENDING" pages="" list page left out profile
    PROFILE=""
    PROFILE_PENDING=""
    if [ -z "$profiles" ] && [ -n "$pending" ]; then
        # One answer, ok, with its list of profiles; no answer at all is no list.
        if ! out="$(orca_run tab profile list --json)" \
            || ! profiles="$(orca_answer "$out" 'if .ok == true and (.result.profiles | type) == "array"
                then [.result.profiles[] | select(.label == $name) | .id | strings] | join("\n")
                else error("no list of profiles") end' --arg name "$PROFILE_LABEL")"; then
            printf '[agent-queue] WARNING: Orca may have kept the browser profile «%s» of this review: it did not confirm making it, and its profiles could not be listed (%s) — delete it in Orca.\n' \
                "$PROFILE_LABEL" "$(orca_error "$out")" >&2
            return 0
        fi
    fi
    [ -n "$profiles" ] || return 0
    [ -z "$PAGE" ] || pages="$PAGE"$'\n'
    if [ -n "$events" ] && [ -s "$events" ]; then
        pages+="$(orca_pages "$events" 2>/dev/null)"$'\n' || true
    fi
    # The tabs of the profile, from one ok answer with its list; none when Orca does not list them.
    list="$(orca_run tab list --worktree all --json)" || list=""
    pages+="$(orca_answer "$list" 'if .ok == true and (.result.tabs | type) == "array"
        then ($profiles | split("\n")) as $ids
            | [.result.tabs[] | select(.profileId as $id | any($ids[]; . == $id)) | .browserPageId | strings] | join("\n")
        else error("no list of tabs") end' --arg profiles "$profiles")" || true
    while IFS= read -r page; do
        [ -n "$page" ] || continue
        # A tab open before the run is none of its tabs, whatever names it.
        if [ "$page" != "$PAGE" ] && grep -qxF -- "$page" <<<"$BEFORE"; then
            continue
        fi
        # A tab closed already answers browser_tab_not_found.
        orca_run tab close --page "$page" --json >/dev/null || true
    done < <(printf '%s\n' "$pages" | sort -u)
    while IFS= read -r profile; do
        [ -n "$profile" ] || continue
        # The tabs still open in the profile, from one ok answer with its list; no list — «?» — keeps the profile.
        left="?"
        if list="$(orca_run tab list --worktree all --json)"; then
            left="$(orca_answer "$list" 'if .ok == true and (.result.tabs | type) == "array"
                then [.result.tabs[] | select(.profileId == $profile) | .browserPageId // "?"] | join(" ")
                else error("no list of tabs") end' --arg profile "$profile")" || left="?"
        fi
        if [ -n "$left" ]; then
            printf '[agent-queue] WARNING: tabs of the browser profile of this review are still open in Orca (%s): close them there; the profile %s stays until then.\n' \
                "${left/#\?/they could not be listed}" "$profile" >&2
        elif ! out="$(orca_run tab profile delete --profile "$profile" --json)" \
            || ! orca_answer "$out" '.ok == true and .result.deleted == true' >/dev/null; then
            printf '[agent-queue] WARNING: Orca did not delete the browser profile %s of this review: %s\n' "$profile" "$(orca_error "$out")" >&2
        fi
    done <<<"$profiles"
}

# browser_prompt <what>: the part of the prompt on Orca's browser — <what> is viewed in it, with the Orca CLI ORCA, in
# the tab PAGE of the profile PROFILE, by which commands, how a command must be run to count as viewing (orca_calls),
# and what Codex never does with Orca.
browser_prompt() {
    local o p
    o="$(printf '%q' "$ORCA")"
    p="--page $PAGE"
    cat <<EOF
You view $1 in Orca's built-in browser — the browser of the Orca app on this computer — with the Orca CLI $o. This run
has a browser profile of its own, empty (no cookies or storage of the owner), and its own tab, which the command opened
in Orca's window: page $PAGE. Use no other browser: not a browser tool of your own, not the owner's Chrome, not
claude.ai, not computer use. Run each Orca command as a shell command of its own, the executable first: never in a
pipe, after && or ;, in a loop, a subshell or a script, never through echo, and with no redirection but 2>&1. Write the
executable, the page id and the URL out in full, no shell variable, and give $p (in a tab you opened yourself: its own
page id) and --json. The command counts a goto or a tab create as viewing only when it ran so and its own answer says
"ok": true; a command that fails says why:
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
# the index of the checkout is not written. A failure of git is exit 1: HEAD reads as «(no commit)» only on a branch
# that has no commit yet — rev-parse answers 1, HEAD names a branch, and no such ref exists.
checkout_state() {
    local status head code=0 ref refs
    status="$(git -C "$1" --no-optional-locks status --porcelain --untracked-files=normal)" \
        || die "cannot read the checkout $1 (git status)."
    head="$(git -C "$1" rev-parse -q --verify 'HEAD^{commit}')" || code=$?
    if [ "$code" != 0 ] || [ -z "$head" ]; then
        if [ "$code" != 1 ] || ! ref="$(git -C "$1" symbolic-ref -q HEAD)" \
            || ! refs="$(git -C "$1" for-each-ref --format='%(refname)' -- "$ref")" || [ -n "$refs" ]; then
            die "cannot read HEAD of the checkout $1 (git rev-parse, exit $code)."
        fi
        head="(no commit)"
    fi
    printf 'HEAD %s\n%s\n' "$head" "$status" >"$2" || die "cannot write $2."
}

# ORCA_COMMANDS: the jq definitions of orca_calls and orca_pages — what a shell command of Codex did with the Orca CLI
# $exe, read only from a command that cannot mean anything else.
#   esc, runs_orca   a text as a regular expression that matches it as it is; a command line that names the CLI as a
#                    word (its path or its name), however it quotes it
#   words            the words of a command line as the shell reads them, quotes and backslashes resolved; null when it
#                    is not one simple command: an unquoted | & ; < > ( ) $ ` or line break, a word that begins with #, a
#                    quote left open
#   command_words    the words of the command an event ran: the command line of a shell wrapper of Codex
#                    (`bash -lc '<line>'`, `/bin/zsh -c …`; the line quoted as one word or not), or the event's own
#                    words; a trailing 2>&1 or 2>/dev/null aside
#   call             {path, flags} of a command that runs the CLI ($exe or its name) first and alone, its flags read as
#                    the CLI reads them (--name=value; --name and the next word for a flag that takes a value; a flag
#                    given twice: null); null otherwise
#   answer           the JSON answer of the CLI in the output of the command: the whole output, or its lines from the
#                    first that opens an object to the last that closes one (a warning on stderr around it); null
#   items            each shell command of the events (item.completed of type command_execution) that names the CLI,
#                    with its call and its answer; a line that is no event is skipped
#   succeeded        a call that ended with exit code 0 and whose answer says ok
#   created          the page id a succeeded tab create made
#   under($prefix)   a URL under the prefix: a prefix that ends with / begins it; another one is all of it or is
#                    followed by /, ? or #; and the path after the prefix has no .. segment, which would lead out of
#                    it — %2e for a dot and \ for a / count too, as the browser reads a file:// URL
ORCA_COMMANDS=""
read -r -d '' ORCA_COMMANDS <<'JQ' || true
def esc: gsub("(?<c>[\\\\.^$|?*+()\\[\\]{}/-])"; "\\\(.c)");
def runs_orca: test("(^|[\\s\\\\\"'(;&|=])(" + ($exe | esc) + "|" + ($exe | split("/") | last | esc) + ")([\\\\\"'\\s;&|)]|$)");
def words:
    reduce (explode[] | [.] | implode) as $c ({w: [], cur: null, q: "", esc: "", bad: false};
        if .bad then .
        elif .esc == "out" then .esc = "" | (if $c == "\n" then . else .cur = ((.cur // "") + $c) end)
        elif .esc == "dq" then .esc = ""
            | .cur += (if $c == "\n" then "" elif ($c | test("^[$`\"\\\\]$")) then $c else "\\" + $c end)
        elif .q == "'" then (if $c == "'" then .q = "" else .cur += $c end)
        elif .q == "\"" then
            (if $c == "\"" then .q = "" elif $c == "\\" then .esc = "dq" elif $c == "$" or $c == "`" then .bad = true
             else .cur += $c end)
        elif $c == "'" or $c == "\"" then .q = $c | .cur = (.cur // "")
        elif $c == "\\" then .esc = "out"
        elif $c == " " or $c == "\t" then (if .cur == null then . else .w += [.cur] | .cur = null end)
        elif ($c == "#" and .cur == null) or ($c | test("^[|&;<>()$`\n]$")) then .bad = true
        else .cur = ((.cur // "") + $c) end)
    | if .bad or .q != "" or .esc != "" then null elif .cur == null then .w else .w + [.cur] end;
def bare: sub("^\\s+"; "") | sub("\\s+$"; "") | sub("\\s+2>(&1|/dev/null)$"; "");
def command_words:
    (bare | words) as $w
    | if $w == null then null
      elif ($w | length) >= 3 and ($w[0] | split("/") | last | test("^(ba|da|k|z)?sh$")) and ($w[1] | test("^-[a-z]*c[a-z]*$"))
        then (if ($w | length) == 3 then ($w[2] | bare | words) else $w[2:] end)
      else $w end;
def call:
    command_words as $w
    | if $w == null or ($w | length) < 2 or ($w[0] != $exe and $w[0] != ($exe | split("/") | last)) then null
      else reduce $w[1:][] as $word ({path: [], flags: {}, want: null, bad: false};
            if .bad then .
            elif .want != null then
                .want as $k | (if .flags | has($k) then .bad = true else .flags[$k] = $word | .want = null end)
            elif ($word | startswith("--")) then
                ($word[2:] | split("=")) as $parts
                | if ($parts | length) > 1 then
                    $parts[0] as $k | (if .flags | has($k) then .bad = true else .flags[$k] = ($parts[1:] | join("=")) end)
                  elif any(["page", "url", "profile", "split", "worktree", "expect-url", "pairing-code", "environment"][];
                        . == $parts[0]) then .want = $parts[0]
                  else $parts[0] as $k | (if .flags | has($k) then .bad = true else .flags[$k] = true end) end
            else .path += [$word] end)
        | if .bad or .want != null then null else {path, flags} end
      end;
def answer:
    (try fromjson catch null) as $all
    | if ($all | type) == "object" then $all
      else split("\n") as $lines
        | ([$lines | to_entries[] | select(.value | test("^\\s*\\{")) | .key] | first) as $from
        | ([$lines | to_entries[] | select(.value | test("\\}\\s*$")) | .key] | last) as $to
        | if $from == null or $to == null or $to < $from then null
          else ($lines[$from:$to + 1] | join("\n") | try fromjson catch null) | if type == "object" then . else null end end
      end;
def items:
    ($exe | split("/") | last) as $name
    | [inputs | try fromjson catch null | objects | select(.type == "item.completed") | .item | objects
        | select(.type == "command_execution" and (.command | type) == "string" and (.command | contains($name)))
        | . + {call: (.command | call)} | select(.call != null or (.command | runs_orca))
        | . + {answer: (.aggregated_output | if type == "string" then answer else null end)}];
def succeeded: .status == "completed" and .exit_code == 0 and .call != null and .answer.ok == true;
def created: select(succeeded and .call.path == ["tab", "create"]) | .answer.result.browserPageId | strings;
def under($prefix): type == "string" and startswith($prefix)
    and (($prefix | endswith("/")) or . == $prefix or (.[($prefix | length):] | test("^[/?#]")))
    and (.[($prefix | length):] | sub("[?#].*$"; "") | test("(^|[/\\\\])(\\.|%2[eE]){2}([/\\\\]|$)") | not);
JQ

# orca_calls <events> <prefix>...: for each Orca command of the events, «viewed» when it is a goto with --page of a tab
# of the run (PAGE, or a tab a tab create of the profile PROFILE made) or a tab create with --profile PROFILE, its --url
# under one of the prefixes, run on its own, ended with exit code 0 and answered ok; «other» otherwise. A pipe, && or ;,
# echo, a goto without --page, a tab of another profile, a URL that leaves the prefix by .., an answer that says no:
# never «viewed».
orca_calls() {
    local events="$1"
    shift
    jq -Rrn --arg exe "$ORCA" --arg page "$PAGE" --arg profile "$PROFILE" "$ORCA_COMMANDS"'
        items as $items
        | ([$page] + [$items[] | select(.call.flags.profile == $profile) | created]) as $tabs
        | $items[]
        | .call.flags.url as $url
        | if succeeded and any($ARGS.positional[]; . as $prefix | $url | under($prefix))
              and ((.call.path == ["goto"] and (.call.flags.page as $id | any($tabs[]; . == $id)))
                  or (.call.path == ["tab", "create"] and .call.flags.profile == $profile
                      and (.answer.result.browserPageId | type) == "string"))
            then "viewed" else "other" end' --args "$@" <"$events"
}

# orca_pages <events>: the page id each tab create of the events made — run on its own, ended with exit code 0, its
# answer ok —, one per line; the ids in any other output (a tab list, a combined command) are no tabs of the run.
orca_pages() {
    jq -Rrn --arg exe "$ORCA" "$ORCA_COMMANDS"' items[] | created' <"$1"
}
