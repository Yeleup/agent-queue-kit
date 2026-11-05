# shellcheck shell=bash
# shellcheck disable=SC2034 # the constants are read by the scripts that source this file
# The base of the Codex runs with a review browser of their own: `agent-queue review-doc --pages` and `--dir`
# (lib/review-doc.sh) and `agent-queue review-app` (lib/review-app.sh). Both serve a copy of the files on 127.0.0.1 with
# lib/review-doc-server.py, which is the browser's only way out (its proxy), start Codex with the MCP server
# agent_queue_browser declared whole with -c, count only a run that opened what it had to view, and stop every process
# of the browser — found by an entry of its environment — at the end, also on an error or a signal. Each script defines
# die and its own traps before it sources this file.
#
# A mock-up they show Codex is a Design canvas — project/canvas.json, its screens project/**/*.dc.html (project/ds/
# holds the components of a design system, no screens), the type's runtime artifact-type/dc-runtime.js and its
# reference artifact-type/reference/, as `Artifact read` exports a canvas artifact —, or HTML pages: a page artifact
# (review-doc --pages) or the HTML mock-up maket/ of an MVP started before the canvas (index.html, a page per
# screen). A canvas is the artifact export of --pages, or maket/ of a folder of the project (review-doc --dir, the
# docs/mvp/ of review-app): the approved canvas the start skill copies there.
#
#   check_text <what> <file>       a readable, non-empty text file (no NUL byte), or die
#   canvas_check <dir> <what> <hint>
#                                  the canvas in <dir> can be served: its runtime is there and project/canvas.json is a
#                                  JSON object with boards, or die naming <what> (<hint>: how to get the runtime)
#   canvas_runtime <copy>          in a copy of a canvas the runtime as support.js in project/ and next to every screen,
#                                  the name the screens load; REPLACED := the support.js of the copy it replaced
#   canvas_screens <dir> <base> <index> [<intro>]
#                                  the screens of the canvas in <dir> for a prompt (stdout), in the order of
#                                  project/canvas.json, their URLs under <base>, and its notes; status 1: no screen
#   html_screens <dir> <base> <intro> <tail>
#                                  the .html screens of the HTML mock-up <dir> for a prompt (stdout), index.html first,
#                                  their URLs under <base>; status 1: no screen
#   maket_canvas_words <whose>     the words of a prompt on a canvas in maket/ of the local copy (stdout)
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

# canvas_check <dir> <what> <hint>: the Design canvas in <dir> (its project/canvas.json) can be served — the runtime its
# screens load, artifact-type/dc-runtime.js, is there, and project/canvas.json is a JSON object with boards —, or the
# reason, naming <what>, and exit 1; <hint> says how to get the runtime.
canvas_check() {
    [ -f "$1/artifact-type/dc-runtime.js" ] \
        || die "$2 is a Design canvas (project/canvas.json) without artifact-type/dc-runtime.js, the runtime its screens load: $3."
    jq -e 'type == "object" and (.boards | type) == "object"' "$1/project/canvas.json" >/dev/null 2>&1 \
        || die "project/canvas.json of $2 is not a canvas index (a JSON object with boards)."
}

# canvas_runtime <copy>: in <copy>, a copy of a canvas, the runtime artifact-type/dc-runtime.js as support.js in
# project/ and in every directory under it with a .dc.html file — the name the screens load; a support.js of the
# export is replaced, since the canvas serves the runtime there. REPLACED := the files it replaced that differed from
# the runtime, their paths relative to <copy>.
REPLACED=()
canvas_runtime() {
    local copy="$1" dir dirs=()
    mapfile -d '' dirs < <(find "$copy/project" -type f -name '*.dc.html' -printf '%h\0' | LC_ALL=C sort -zu) \
        || die "cannot read the copy of the canvas $copy."
    REPLACED=()
    for dir in "$copy/project" "${dirs[@]}"; do
        if [ -e "$dir/support.js" ] && ! cmp -s -- "$dir/support.js" "$copy/artifact-type/dc-runtime.js"; then
            REPLACED+=("${dir#"$copy"/}/support.js")
        fi
        cp -f -- "$copy/artifact-type/dc-runtime.js" "$dir/support.js" || die "cannot put the runtime in $dir."
    done
}

# canvas_screens <dir> <base> <index> [<intro>]: the screens of the canvas in <dir> for a prompt, on stdout. First the
# line «A Design canvas «<title>», <n> screens in the order of <index> (back to front):» (with <intro>: «<intro>: a
# Design canvas …»); then a line per screen — those of order, then the other boards, then the .dc.html files under
# project/ the index does not list, outside project/ds/, as the canvas shows them — with its title, size, page, expand
# and interactive and its URL under <base> (a board whose file is missing: it answers 404); then the notes of the
# canvas. Status 1 when the canvas has no screen or cannot be read.
canvas_screens() {
    local dir="$1" base="$2" index="$3" intro="${4:-}" files
    files="$(cd "$dir/project" && find . -type f -name '*.dc.html' ! -path './ds/*' -printf '%P\0' | LC_ALL=C sort -z \
        | jq -Rsc 'split("\u0000") | map(select(length > 0))')" || return 1
    jq -r --arg base "$base" --arg index "$index" --arg intro "$intro" --argjson files "$files" '
        def line: tostring | gsub("[\r\n]+"; " ");
        def url($file): $base + ($file | split("/") | map(@uri) | join("/"));
        (if (.pages | type) == "array" then .pages else [] end) as $pages
        | def page($id): ($id // ($pages[0].id // null)) as $id
            | if $id == null then null
              else ($pages | map(select(type == "object" and .id == $id)) | .[0]) as $p
                | "page «\(($p.name // $id) | line)»" end;
        .boards as $boards
        | ((if (.order | type) == "array" then .order else [] end) + ($boards | keys_unsorted) + $files
            | map(select(type == "string"))
            | reduce .[] as $file ([]; if any(.[]; . == $file) then . else . + [$file] end)) as $screens
        | if ($screens | length) == 0 then error("no screen") else . end
        | "\(if $intro == "" then "A" else $intro + ": a" end) Design canvas «\((.title // "") | line)», \($screens | length) screens in the order of \($index) (back to front):",
          ($screens | to_entries[] | .key as $n | .value as $file | $boards[$file] as $board
            | [ "\($n + 1). \($file)",
                ( if ($board | type) == "object" then
                    ([ ("«\($board.title | line)»" | select($board.title != null)),
                       ("\($board.w)×\($board.h)" | select($board.w != null and $board.h != null)),
                       page($board.page),
                       ("expand: fill (a page: \($board.w) wide, as tall as it grows)" | select($board.expand == "fill")),
                       ("interactive" | select($board.is_interactive == true)) ]
                     | map(select(. != null)) | join(", "))
                  else "not in \($index) (the canvas shows it anyway; its size is the $preview of its data-props)" end ),
                ( if any($files[]; . == $file) then url($file)
                  else "no such file in the copy: \(url($file)) answers 404" end ) ]
            | map(select(. != "")) | join(" — ")),
          "",
          "The notes of the canvas:",
          ( [ (if (.notes | type) == "object" then .notes[] elif (.notes | type) == "array" then .notes[] else empty end)
              | select(type == "object" and (.text | type) == "string" and (.text | length) > 0)
              | "- " + ([ (if .kind == null then "sticky" elif .kind == "title1" then "title" else (.kind | line) end),
                          page(.page) ] | map(select(. != null)) | join(", "))
                + ": " + (.text | gsub("\r"; "") | gsub("\n"; "\n  ")) ]
            | if length == 0 then "(none)" else .[] end )
    ' "$dir/project/canvas.json" 2>/dev/null
}

# html_screens <dir> <base> <intro> <tail>: the screens of the HTML mock-up <dir> — its .html files — for a prompt, on
# stdout: «<intro>, <n> screens (maket/index.html first, then by their paths)<tail>», then a line per screen,
# «<k>. maket/<path> — <its URL under <base>>», index.html first, then the others in the order of their paths. Status 1
# when it has no .html file or cannot be read.
html_screens() {
    (cd "$1" && find . -type f -name '*.html' -printf '%P\0') | jq -Rrs --arg base "$2" --arg intro "$3" --arg tail "$4" '
        def line: gsub("[\r\n]+"; " ");
        def url($file): $base + ($file | split("/") | map(@uri) | join("/"));
        split("\u0000") | map(select(length > 0)) | sort as $files
        | (($files | map(select(. == "index.html"))) + ($files | map(select(. != "index.html")))) as $screens
        | if ($screens | length) == 0 then error("no screen") else . end
        | "\($intro), \($screens | length) screens (maket/index.html first, then by their paths)\($tail)",
          ($screens | to_entries[] | "\(.key + 1). maket/\(.value | line) — \(url(.value))")
    ' 2>/dev/null
}

# maket_canvas_words <whose>: the words of a prompt on a Design canvas in maket/ of the local copy, on stdout; <whose>
# names the mock-up when the runtime replaced a support.js of its own (REPLACED of canvas_runtime on maket/ of the
# copy).
maket_canvas_words() {
    cat <<'WORDS'
The mock-up maket/ is a Design canvas: maket/project/canvas.json is the canvas — its boards, order, pages and notes —
and the screens are its .dc.html files; support.js next to them is the Design type's runtime
maket/artifact-type/dc-runtime.js under the name the screens load. maket/artifact-type/ holds the Design type's own
files, no document of the project: its reference/ (format.md: the format of the screens) says how a screen is made. A
link between screens whose href starts with / is relative to the canvas root, maket/project/: open it under
/maket/project/ of the local copy, the 404 at the server root is not a finding. URLs that start with /_blob/ are files
uploaded to the artifact, which the copy does not have: an image or font missing from /_blob/ is not a finding; name
the screens that use them.
WORDS
    if [ "${#REPLACED[@]}" -gt 0 ]; then
        printf '%s had its own %s, which the runtime replaced, as the canvas serves the runtime there.\n' "$1" \
            "${REPLACED[*]/#/maket/}"
    fi
}
