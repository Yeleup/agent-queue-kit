# shellcheck shell=bash
# shellcheck disable=SC2034 # the constants are read by the scripts that source this file
# The base of the Codex runs with a review browser of their own: `agent-queue review-doc --pages` and `--dir`
# (lib/review-doc.sh) and `agent-queue review-app` (lib/review-app.sh). Both serve a copy of the files on 127.0.0.1 with
# lib/review-doc-server.py, which is the browser's only way out (its proxy), start Codex with the MCP server
# agent_queue_browser declared whole with -c, count only a run that opened what it had to view, and stop every process
# of the browser — found by an entry of its environment — at the end, also on an error or a signal. Each script defines
# die and its own traps before it sources this file.
#
#   check_text <what> <file>       a readable, non-empty text file (no NUL byte), or die
#   review_checkouts <main>        TREES := every checkout of the clone (the main one and its worktrees), canonical
#   checkout_of <canonical path>   the checkout the path lies in (stdout), status 1 when it lies in none
#   marked <mark>                  the ids of the processes whose environment has the entry <mark>, equal to it as a whole
#   stop_marked <mark>             TERM, then KILL, every such process (a process group it leads too) and wait for them
#   answers <port> [<host> [<path>]]
#                                  an HTTP server answers HEAD <path> (/ by default) on <host> (127.0.0.1) and <port>
#   toml_string <text>, toml_array <text...>
#                                  TOML values for codex -c
#   browser_settings <array> <tmp> <allowed origins> <proxy> <token>
#                                  appends to the array <array> the -c settings of the MCP server agent_queue_browser
#   browser_calls <events> <origin>...
#                                  one line per MCP call of agent_queue_browser in the events of `codex exec --json`:
#                                  «viewed» for a completed browser_navigate to one of the origins, «other» otherwise

# The review browser: its MCP server name, the pinned package, the hosts a page may load besides the local copy (the
# fonts and CDNs of the artifact contract, https only), the switches that keep the browser on the local server as its
# proxy (WebRTC sends no UDP of its own and goes through the proxy, no QUIC, no host name resolved by the browser
# itself: the proxy resolves the allowed hosts), and the tools Codex gets.
BROWSER=agent_queue_browser
PLAYWRIGHT_MCP=@playwright/mcp@0.0.83
ORIGINS=(https://fonts.googleapis.com https://fonts.gstatic.com https://cdnjs.cloudflare.com https://cdn.jsdelivr.net
    https://unpkg.com https://cdn.tailwindcss.com https://code.jquery.com)
BROWSER_SWITCHES=(--webrtc-ip-handling-policy=disable_non_proxied_udp --disable-quic
    "--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1")
BROWSER_TOOLS=(browser_navigate browser_navigate_back browser_tabs browser_snapshot browser_take_screenshot
    browser_resize browser_click browser_hover browser_type browser_press_key browser_fill_form browser_select_option
    browser_drag browser_find browser_wait_for browser_handle_dialog browser_emulate_media browser_console_messages
    browser_network_requests browser_network_request browser_close)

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
# name and a hex token of the run, never a path: grep takes each line of a pattern for a pattern of its own, and a
# TMPDIR with a newline would make a line of it match another process's variable.
# shellcheck disable=SC2329 # run by the cleanup of the scripts
marked() {
    grep -lzxF -- "$1" /proc/[0-9]*/environ 2>/dev/null | sed -n 's|^/proc/\([0-9]*\)/environ$|\1|p' || true
}
# stop_marked <mark>: TERM, then KILL, every process with the mark — npx, the MCP server, the browser, which runs in a
# process group of its own (its whole group goes, never this command's), whatever started it; the processes of a stand
# alike — and waits for them.
# shellcheck disable=SC2329 # run by the cleanup of the scripts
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

# toml_string <text>, toml_array <text...>: TOML values for codex -c (a JSON string is a TOML basic string).
toml_string() { jq -n --arg text "$1" '$text'; }
toml_array() { jq -cn '$ARGS.positional' --args -- "$@"; }

# browser_settings <array> <tmp> <allowed origins> <proxy> <token>: the -c settings of the MCP server of the review
# browser — `npx -y <PLAYWRIGHT_MCP> --headless --isolated --allowed-origins <allowed> --proxy-server <proxy>
# --proxy-bypass '<-loopback>' --config <tmp>/browser/config.json --output-dir <tmp>/browser/output` in <tmp>/browser,
# with AGENT_QUEUE_REVIEW_BROWSER=<token> and TMPDIR=<tmp>/b in its environment, its tools approved for this run and only
# BROWSER_TOOLS — appended to the array named <array>. Writes the browser's config (BROWSER_SWITCHES).
browser_settings() {
    local -n settings_out="$1"
    local tmp="$2" allowed="$3" proxy="$4" token="$5" npx server="mcp_servers.$BROWSER"
    mkdir -p "$tmp/b" "$tmp/browser/output" || die "cannot create a directory in $tmp."
    npx="$(command -v npx)" || die "npx is missing."
    jq -n '{browser: {launchOptions: {args: $ARGS.positional}}}' --args -- "${BROWSER_SWITCHES[@]}" \
        >"$tmp/browser/config.json" || die "cannot write the config of the review browser."
    # Every request of the browser goes to the local server as its proxy, loopback ones too (<-loopback>); the switches
    # of BROWSER_SWITCHES come with the config.
    settings_out+=(-c "$server.command=$(toml_string "$npx")"
        -c "$server.args=$(toml_array -y "$PLAYWRIGHT_MCP" --headless --isolated --allowed-origins "$allowed" \
            --proxy-server "$proxy" --proxy-bypass "<-loopback>" --config "$tmp/browser/config.json" \
            --output-dir "$tmp/browser/output")"
        -c "$server.cwd=$(toml_string "$tmp/browser")"
        -c "$server.env={AGENT_QUEUE_REVIEW_BROWSER=$(toml_string "$token"),TMPDIR=$(toml_string "$tmp/b")}"
        -c "$server.startup_timeout_sec=120"
        -c "$server.default_tools_approval_mode=\"approve\""
        -c "$server.enabled_tools=$(toml_array "${BROWSER_TOOLS[@]}")")
}

# browser_calls <events> <origin>...: for each MCP call of the review browser in the events of `codex exec --json`
# (item.completed of type mcp_tool_call, server agent_queue_browser), «viewed» when it is a completed browser_navigate
# to one of the origins (the origin itself or a path under it), «other» otherwise; a line that is no event is skipped.
browser_calls() {
    local events="$1"
    shift
    jq -Rr --arg server "$BROWSER" --args '
        def local: . as $url | any($ARGS.positional[]; . as $o | $url == $o or ($url | startswith($o + "/")));
        def viewed: .tool == "browser_navigate" and .status == "completed"
            and ([.arguments | objects | .url | strings | select(local)] | length > 0);
        fromjson? | select(type == "object" and .type == "item.completed") | .item | objects
        | select(.type == "mcp_tool_call" and .server == $server)
        | if viewed then "viewed" else "other" end' "$@" <"$events"
}
