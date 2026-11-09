#!/usr/bin/env bash
# Check of `agent-queue review-app` (lib/review-app.sh) with a fake codex and a fake Orca CLI (tests/lib.sh) first in
# PATH and a small real stand (systemd-socket-activate with a bash handler, no python3) started by the commands of
# autopilot.app: Orca is asked before anything starts; the stand starts
# in the given checkout with the mark of the run and answers before codex starts; the command makes a profile of the run
# («agent-queue review-app …») and opens its tab (about:blank, --split right); codex gets exec --json --ephemeral -C
# <checkout> -o <report>, no -s, the -c settings of the sandbox of review-doc --pages (agent_queue_review: read-only,
# the network on, only the screenshots writable) and a prompt with the Orca CLI (ORCA_CLI_COMMAND at a path with a
# space too: one tool, found and used), the tab and the profile, the stand's address, the criteria of the request, the
# screens of docs/mvp/maket/ as file:// URLs of a copy (index.html first) and docs/mvp/tz.md verbatim; codex (playing
# Codex in Orca's browser) opens the stand with goto and the screens of the copy, and the stand answers it; exit 0 and 4
# with the report on stdout and in --output only after an Orca command that opened the stand (127.0.0.1 or localhost
# on its port) — a goto in a tab of the run, run on its own, with exit code 0 and an answer that says ok —, exit 1 when
# codex opened only the screens of the mock-up, ran no Orca command, or opened the stand only by a goto piped through
# head while Orca refused it, one written out by echo or one without --page; and when the checkout changed while codex
# ran (what the stand writes there, ignored by git, is no change) or git failed on it (reading HEAD or git status,
# before codex or after it); a command of codex that made a tab and listed the owner's leaves the owner's tabs alone; a
# profile Orca made but whose answer was lost, or was the CLI's timeout of the way to Orca, is found by the label of the
# run and deleted (exit 1, the stand stopped) — the jq of the check reads an input without any JSON value as jq 1.6 does
# (jq_v16 of tests/lib.sh); after success, changes, an error, --timeout and a signal: `down` ran once in the checkout,
# no process of the stand remains (a stand that keeps its command in the foreground and ignores `down`, too), the
# address answers no more, every tab of the run is closed and its profile deleted, the owner's tabs and profiles are
# untouched, and the temporary directory is empty; refusals before anything starts — no autopilot.app in the config, no
# request, no checkout, no tz.md, no screen, a symbolic link in maket/, --output or a TMPDIR inside a checkout,
# something answering at the address already (`up` never runs), no Orca CLI, Orca not answering —; Orca refusing the
# tab once the stand answered (browser_host_unavailable): exit 1, `down` ran, the profile deleted; `up` failing or the
# stand never answering within --wait: exit 1, `down` ran, nothing left; `up` failing after the stand answered — at
# once, or while codex runs —: exit 1, nothing on stdout or in --output, `down` ran, nothing left; `down` failing after
# the review: exit 1, the report not used; the command itself needs neither python3 nor npx.
#
#   bash tests/review-app-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d -p /tmp)"
# The stand a failed check may leave goes with the directory.
trap '{ cat "$T"/fake/*-pids | xargs -r kill -9; } 2>/dev/null || true; rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
export HOME="$T/home" FAKE="$T/fake"
mkdir -p "$HOME" "$T/bin" "$FAKE" "$T/in" "$T/tmp" "$T/elsewhere"
# The caller's Orca terminal never reaches the checks.
unset ORCA_CLI_COMMAND

# answering <port>: something accepts a connection on 127.0.0.1:<port>.
answering() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
# free_port: a port nobody listens on now.
free_port() {
    local port
    for _ in $(seq 100); do
        port=$((20000 + RANDOM % 40000))
        answering "$port" || {
            echo "$port"
            return 0
        }
    done
    return 1
}

# --- the stand: systemd-socket-activate (of systemd, as systemd-escape of the setup tools) on 127.0.0.1, a bash handler
# per connection — GET answers «Магазин <path>», POST echoes its body, HEAD the head only; every request line goes to
# $FAKE/stand-requests and, as an app writes its logs, to var/requests.log of its working directory — the checkout,
# where git ignores var/ ---------------------------------------------------------------------------------------------
cat >"$T/stand-handler.sh" <<'EOF'
#!/usr/bin/env bash
IFS= read -r line || exit 0
line="${line%$'\r'}"
method="${line%% *}"
rest="${line#* }"
path="${rest%% *}"
length=0 host=""
while IFS= read -r header; do
    header="${header%$'\r'}"
    [ -n "$header" ] || break
    case "${header,,}" in
        content-length:*) length="${header#*: }" ;;
        host:*) host="${header#*: }" ;;
    esac
done
body=""
[ "$length" -le 0 ] || body="$(head -c "$length")"
printf '%s %s %s\n' "$method" "$path" "$host" | tee -a "$FAKE/stand-requests" >>var/requests.log
case "$method" in
    GET) out="Магазин $path" ;;
    POST) out="echo $body" ;;
    *) out="" ;;
esac
printf 'HTTP/1.0 200 OK\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %s\r\n\r\n' "$(printf %s "$out" | wc -c)"
[ "$method" = HEAD ] || printf '%s' "$out"
EOF
# stand-run.sh <port>: the stand in the foreground — its process id and environment kept, then the listener.
cat >"$T/stand-run.sh" <<'EOF'
#!/usr/bin/env bash
echo "$$" >>"$FAKE/stand-pids"
printf '%s\n%s\n' "${AGENT_QUEUE_REVIEW_STAND:-}" "$PWD" >"$FAKE/stand-env"
mkdir -p var
exec systemd-socket-activate -l "127.0.0.1:$1" --inetd -a -E FAKE bash "$STAND_HANDLER" </dev/null >/dev/null 2>&1
EOF
# The stand's commands, as $FAKE/stand-mode says: background (up returns, the server stays), foreground (up is the
# server), fail (up fails), never (up returns, nothing answers), answer-fail (up starts the server, waits until it
# answers, then fails), late-fail (up starts the server, then fails once codex has started — $FAKE/up-exited says so);
# down logs itself and stops the server it started — unless $FAKE/down-mode says ignore (it does nothing) or fail
# (exit 5).
cat >"$T/stand.sh" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    up)
        printf 'up %s\n' "$PWD" >>"$FAKE/updown"
        case "$(cat "$FAKE/stand-mode")" in
            background) bash "$STAND_RUN" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 & ;;
            foreground) exec bash "$STAND_RUN" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 ;;
            fail) echo "stand: no docker here" >&2; exit 3 ;;
            never) ;;
            answer-fail | late-fail)
                bash "$STAND_RUN" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 &
                for _ in $(seq 100); do
                    (exec 3<>"/dev/tcp/127.0.0.1/$(cat "$FAKE/port")") 2>/dev/null && break
                    sleep 0.1
                done
                if [ "$(cat "$FAKE/stand-mode")" = late-fail ]; then
                    for _ in $(seq 200); do
                        [ ! -e "$FAKE/codex-started" ] || break
                        sleep 0.1
                    done
                    touch "$FAKE/up-exited"
                fi
                echo "stand: migrations failed" >&2
                exit 7
                ;;
        esac
        ;;
    down)
        printf 'down %s\n' "$PWD" >>"$FAKE/updown"
        case "$(cat "$FAKE/down-mode" 2>/dev/null)" in
            ignore) ;;
            fail) echo "stand: cannot stop" >&2; exit 5 ;;
            *) [ ! -s "$FAKE/stand-pids" ] || xargs -r kill <"$FAKE/stand-pids" 2>/dev/null || true ;;
        esac
        ;;
esac
EOF
chmod +x "$T/stand.sh"
export STAND_RUN="$T/stand-run.sh" STAND_HANDLER="$T/stand-handler.sh"

# --- the fake codex ---------------------------------------------------------------------------------------------------
cat >"$T/bin/codex" <<'EOF'
#!/usr/bin/env bash
# Fake codex: keeps its arguments, its stdin, its parent's command line and the tabs and profiles of the fake Orca when
# it starts, and plays Codex in Orca's browser as $FAKE/mode says, with the Orca CLI, the tab, the profile and the stand
# the prompt names: browse — the stand opened with goto (and asked for a page, as the browser would: its answer in
# $FAKE/got), then every screen of THE MOCK-UP at its file:// URL; maket-only — the screens only; silent-browser — no
# Orca command; changes — as browse, a report of changes; write — as browse, then a file written into the checkout;
# hang — as browse, then it sleeps; piped, echo and no-page — as browse, but the stand opened by a goto piped through
# head, written out by echo, or run without --page; combined — as browse, then a tab create of the stand and a tab list
# in one command; browse-git-fail — as browse, then git fails on the checkout as $FAKE/git-fail-after says. Each Orca
# command is printed as codex exec --json prints a shell command — `/bin/bash -lc '<command>'` — (and kept in
# $FAKE/events), its output in $FAKE/last-output. With $FAKE/wait-up it first waits until the stand's up has failed
# ($FAKE/up-exited, stand mode late-fail).
set -euo pipefail
echo call >>"$FAKE/calls"
touch "$FAKE/codex-started"
if [ -e "$FAKE/wait-up" ]; then
    for _ in $(seq 100); do
        [ ! -e "$FAKE/up-exited" ] || break
        sleep 0.1
    done
    sleep 0.5
fi
# run <command>: the command in bash, as Codex runs a shell command, and its event (item.completed, command_execution).
run() {
    local output code=0 q="'"
    output="$(bash -c "$1" 2>&1)" || code=$?
    printf '%s\n' "$output" >"$FAKE/last-output"
    jq -nc --arg command "/bin/bash -lc $q${1//$q/$q\\$q$q}$q" --arg output "$output" --argjson code "$code" '{type: "item.completed",
        item: {id: "item_1", type: "command_execution", command: $command, aggregated_output: $output, exit_code: $code,
        status: (if $code == 0 then "completed" else "failed" end)}}' | tee -a "$FAKE/events"
}
printf '%s\n' "$@" >"$FAKE/args"
tr '\0' ' ' <"/proc/$PPID/cmdline" >"$FAKE/parent"
cat >"$FAKE/stdin"
out="" prev="" checkout=""
for arg in "$@"; do
    case "$prev" in
        -o) out="$arg" ;;
        -C) checkout="$arg" ;;
    esac
    prev="$arg"
done
for state in tabs profiles; do
    cp "$FAKE/orca/$state" "$FAKE/during-$state" 2>/dev/null || echo '[]' >"$FAKE/during-$state"
done
ORCA="$(sed -n 's/^.* with the Orca CLI \(.*\)\. This run$/\1/p' "$FAKE/stdin" | head -n 1)"
PAGE="$(sed -n "s/^.* Orca's window: page \([^ ]*\)\. Use no other browser:.*$/\1/p" "$FAKE/stdin" | head -n 1)"
PROFILE="$(sed -n 's/^.* tab create --url <URL> --profile \([^ ]*\) --split right --json.*$/\1/p' "$FAKE/stdin" | head -n 1)"
STAND="$(sed -n 's/^The stand: \([^ ]*\) — .*$/\1/p' "$FAKE/stdin" | head -n 1)"
mode="$(cat "$FAKE/mode")"
rm -f "$FAKE/events" "$FAKE/got"
echo '{"type":"thread.started","thread_id":"t1"}'
if [ "$mode" != maket-only ] && [ "$mode" != silent-browser ]; then
    case "$mode" in
        piped) run "$ORCA goto --page $PAGE --url ${STAND%/}/catalog --json | head -n 5" ;;
        echo) run "echo $ORCA goto --page $PAGE --url ${STAND%/}/catalog --json" ;;
        no-page) run "$ORCA goto --url ${STAND%/}/catalog --json" ;;
        *) run "$ORCA goto --page $PAGE --url ${STAND%/}/catalog --json" ;;
    esac
    port="${STAND##*:}"
    port="${port%%/*}"
    { exec 3<>"/dev/tcp/127.0.0.1/$port" && printf 'GET /catalog HTTP/1.0\r\nHost: %s\r\n\r\n' "${STAND#http://}" >&3 \
        && timeout 5 cat <&3; } >"$FAKE/got" 2>/dev/null || true
fi
if [ "$mode" != silent-browser ]; then
    while IFS= read -r url; do
        run "$ORCA goto --page $PAGE --url $url --json"
    done < <(sed -n '/^===== BEGIN THE MOCK-UP =====$/,/^===== END THE MOCK-UP =====$/p' "$FAKE/stdin" | grep -oE 'file://[^ ]+')
fi
[ "$mode" != combined ] \
    || run "$ORCA tab create --url ${STAND%/}/catalog --profile $PROFILE --split right --json && $ORCA tab list --worktree all --json"
case "$mode" in
    browse | maket-only | silent-browser | piped | echo | no-page | combined) printf 'К1.1: прошёл.\n\nVERDICT: approve\n' >"$out" ;;
    browse-git-fail)
        printf '%s\n' "$(cat "$FAKE/git-fail-after")" >"$FAKE/git-fail"
        printf 'К1.1: прошёл.\n\nVERDICT: approve\n' >"$out"
        ;;
    write)
        printf 'stray\n' >"$checkout/stray.txt"
        printf 'К1.1: прошёл.\n\nVERDICT: approve\n' >"$out"
        ;;
    changes) printf 'К1.2: не прошёл — корзина пуста после добавления.\n\nVERDICT: changes\n' >"$out" ;;
    hang)
        echo "$$" >"$FAKE/pid"
        exec sleep 60
        ;;
esac
EOF
chmod +x "$T/bin/codex"
# The Orca CLI: the fake of tests/lib.sh as orca-ide; the bare orca first in PATH must never run.
fake_orca "$T/bin/orca-ide"
cat >"$T/bin/orca" <<'EOF'
#!/usr/bin/env bash
echo "bare orca $*" >>"$FAKE/bare-orca"
exit 1
EOF
chmod +x "$T/bin/orca"
# git: the real one, failing as $FAKE/git-fail says — head: reading HEAD (rev-parse … HEAD^{commit}), status: git status
# —, as git fails on a broken repository.
REAL_GIT="$(command -v git)"
export REAL_GIT
cat >"$T/bin/git" <<'EOF'
#!/usr/bin/env bash
case "$(cat "$FAKE/git-fail" 2>/dev/null) $* " in
    "head "*" HEAD^{commit} "*)
        echo "fatal: unable to read HEAD (fake)" >&2
        exit 128
        ;;
    "status "*" status "*)
        echo "fatal: index file corrupt (fake)" >&2
        exit 128
        ;;
esac
exec "$REAL_GIT" "$@"
EOF
chmod +x "$T/bin/git"
# jq: the jq of PATH, but an input without any JSON value read as jq 1.6 reads it (tests/lib.sh).
jq_v16 "$T/bin/jq"
export PATH="$T/bin:$PATH" TMPDIR="$T/tmp"
mode() { printf '%s\n' "$1" >"$FAKE/mode"; }
calls() { if [ -f "$FAKE/calls" ]; then wc -l <"$FAKE/calls"; else echo 0; fi; }
tmp_clean() { [ -z "$(ls -A "$T/tmp")" ]; }
# alive <pids file>: a process of the file still runs.
alive() {
    local pid
    [ -s "$1" ] || return 1
    while IFS= read -r pid; do kill -0 "$pid" 2>/dev/null && return 0; done <"$1"
    return 1
}
# stand_answers: something answers at the stand's port.
stand_answers() { answering "$(cat "$FAKE/port")"; }
# path_without <dir> <tool>...: a directory of links to every command PATH finds but the tools named, for PATH=<dir>.
path_without() {
    local dir="$1" d f name links
    shift
    mkdir "$dir"
    IFS=: read -ra dirs <<<"$PATH"
    for d in "${dirs[@]}"; do
        [ -d "$d" ] || continue
        links=()
        for f in "$d"/*; do
            name="${f##*/}"
            [ -x "$f" ] && [ ! -d "$f" ] && [ ! -e "$dir/$name" ] && [ ! -L "$dir/$name" ] || continue
            contains " $* " " $name " || links+=("$f")
        done
        [ "${#links[@]}" = 0 ] || ln -s -t "$dir" -- "${links[@]}" 2>/dev/null || true
    done
}
# marked_left <name>: a process whose environment has the variable <name> (the stand's mark).
marked_left() { grep -lsz "^$1=" /proc/[0-9]*/environ >/dev/null 2>&1; }
# The owner's tabs and profiles in the fake Orca, which no run may touch.
OWNER_TABS='[{"browserPageId":"owner-1","profileId":"default","url":"https://example.org/"}]'
OWNER_PROFILES='[{"id":"owner-work","label":"Работа","scope":"isolated"}]'
mkdir -p "$FAKE/orca"
printf '%s\n' "$OWNER_TABS" >"$FAKE/orca/tabs"
printf '%s\n' "$OWNER_PROFILES" >"$FAKE/orca/profiles"
# orca_left: the fake Orca holds the owner's tabs and profiles only.
orca_left() {
    [ "$(jq -c 'map(del(.split))' "$FAKE/orca/tabs")" = "$(jq -c . <<<"$OWNER_TABS")" ] \
        && [ "$(jq -c . "$FAKE/orca/profiles")" = "$(jq -c . <<<"$OWNER_PROFILES")" ]
}
# all_gone: no process of the stand, the stand silent, every tab of the run closed and its profile deleted, the
# temporary directory empty, the bare orca never run.
all_gone() {
    ! alive "$FAKE/stand-pids" && ! stand_answers && tmp_clean && ! marked_left AGENT_QUEUE_REVIEW_STAND && orca_left \
        && [ ! -e "$FAKE/bare-orca" ]
}
# fresh <stand mode> [<host>]: a new port, the stand's address in the config (127.0.0.1 by default), its logs reset.
fresh() {
    free_port >"$FAKE/port"
    printf '%s\n' "$1" >"$FAKE/stand-mode"
    rm -f "$FAKE/updown" "$FAKE/stand-requests" "$FAKE/stand-pids" "$FAKE/stand-env" "$FAKE/down-mode" "$FAKE/got" \
        "$FAKE/codex-started" "$FAKE/wait-up" "$FAKE/up-exited" "$FAKE/orca-status" "$FAKE/orca-fail" "$FAKE/orca/calls" \
        "$FAKE/events" "$FAKE/during-tabs" "$FAKE/during-profiles" "$FAKE/orca-lost" "$FAKE/last-output" "$FAKE/git-fail" \
        "$FAKE/git-fail-after"
    [ ! -d "$P/.agent-queue" ] || set_stand "http://${2:-127.0.0.1}:$(cat "$FAKE/port")/"
}

# --- the world: a project whose config names the stand, the checkout under acceptance --------------------------------
P="$T/shop"
config() {
    jq -n --arg up "$1" --arg url "$2" --arg down "$3" '{version: 1, project: "shop", repo: "acme/shop", tests: {full: "make test"},
        data_rule: "No real data.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"},
        autopilot: {app: {up: $up, url: $url, down: $down}}}'
}
fresh background
new_project "$P" "$(config "bash $T/stand.sh up" "http://127.0.0.1:$(cat "$FAKE/port")/" "bash $T/stand.sh down")"
set_stand() { # set_stand <url> [<up> [<down>]]: the stand of the config (committed: the main checkout stays clean)
    config "${2:-bash $T/stand.sh up}" "$1" "${3:-bash $T/stand.sh down}" >"$P/.agent-queue/config.json"
    git -C "$P" commit -qam "stand" || true
}
mkdir -p "$P/docs/mvp/maket/экраны"
printf '# ТЗ: Магазин цветов\n\nФ1. Каталог. К1.1 Тест: покупатель видит букеты → список.\n' >"$P/docs/mvp/tz.md"
printf '# План\n' >"$P/docs/mvp/plan.md"
printf '<html><body>Каталог</body></html>\n' >"$P/docs/mvp/maket/index.html"
printf '<html><body>Корзина</body></html>\n' >"$P/docs/mvp/maket/экраны/корзина заказа.html"
# What the stand writes into the checkout, git ignores: its logs in var/.
printf '/var/\n' >"$P/.gitignore"
git -C "$P" add -A
git -C "$P" commit -qm "docs/mvp"
git -C "$P" push -q origin master
W="$T/accept-41"
git -C "$P" worktree add -q --detach "$W" master
printf '## Критерии приёмки MVP\n\nПокупатель выбирает букет и оформляет заказ.\n\n## Только владелец\n\n- Ключи оплаты\n' >"$T/in/request.md"
set_stand "http://127.0.0.1:$(cat "$FAKE/port")/"

echo "# approve: the stand in the checkout, Codex in Orca's browser, everything stopped and closed"
cd "$P"
mode browse
run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/report.md" "$W"
check "exit 0, the report on stdout and in --output (exit $CODE${ERR:+, stderr: $(head -n 3 <<<"$ERR" | tr '\n' ' ')})" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "К1.1: прошёл.\n\nVERDICT: approve")" ] && [ "$(cat "$T/elsewhere/report.md")" = "$OUT" ]'
same "up $W|down $W" "$(paste -sd '|' "$FAKE/updown")" "up and then down ran once each, in the checkout"
check "the stand carried the mark of the run in its environment and ran in the checkout" \
    eval '[[ "$(head -n 1 "$FAKE/stand-env")" =~ ^[0-9a-f]{32}$ ]] && [ "$(sed -n 2p "$FAKE/stand-env")" = "$W" ]'
RUN="$(dirname "$(awk 'p == "-o" { print } { p = $0 }' "$FAKE/args")")"
same "exec --json --ephemeral -C $W -o $RUN/report.md" "$(head -n 7 "$FAKE/args" | paste -sd ' ')" \
    "codex exec --json, ephemeral, in the checkout under acceptance, no -s"
same "$(printf '%s\n' 'default_permissions="agent_queue_review"' 'permissions.agent_queue_review.extends=":read-only"' \
    'permissions.agent_queue_review.network.enabled=true' "permissions.agent_queue_review.filesystem={\"$RUN/shots\"=\"write\"}" \
    "shell_environment_policy.set.ORCA_BROWSER_SCREENSHOT_TMPDIR=\"$RUN/shots\"" -- -)" "$(tail -n +8 "$FAKE/args" | awk 'p == "-c" || $0 == "--" || $0 == "-" { print } { p = $0 }')" \
    "the -c settings: the sandbox of review-doc --pages and nothing else, then the prompt on stdin"
check "the -c settings come as pairs, nothing between them" eval '[ "$(tail -n +8 "$FAKE/args" | grep -cx -- -c)" = 5 ] && [ "$(wc -l <"$FAKE/args")" = 19 ]'
check "codex runs under timeout 1800 by default: $(cat "$FAKE/parent")" contains "$(cat "$FAKE/parent")" "timeout --kill-after=10 1800 codex exec "
check "Orca was asked before up, then its tabs listed (the owner's, never closed), then the profile and the tab of the run made: $(sed -n "s|^$T/bin/orca-ide ||p" "$FAKE/orca/calls" | head -n 4 | paste -sd '|')" \
    eval '[ "$(sed -n "s|^$T/bin/orca-ide ||p" "$FAKE/orca/calls" | head -n 4 | sed -E "s/(label agent-queue review-app) tmp\.[^ ]+/\1 <run>/; s/--profile profile-[0-9]+/--profile <profile>/")" = "$(printf "%s\n" "status --json" "tab list --worktree all --json" "tab profile create --label agent-queue review-app <run> --scope isolated --json" "tab create --url about:blank --profile <profile> --split right --json")" ]'
PAGE_ID="$(jq -r '.[] | select(.browserPageId | startswith("page-")) | .browserPageId' "$FAKE/during-tabs" | head -n 1)"
PROFILE_ID="$(jq -r '.[] | select(.browserPageId | startswith("page-")) | .profileId' "$FAKE/during-tabs" | head -n 1)"
check "while codex ran: the tab of the run, in its profile «agent-queue review-app ${RUN##*/}»" \
    eval 'jq -se --arg id "$PROFILE_ID" --arg name "agent-queue review-app ${RUN##*/}" "length == 1 and any(.[0][]; .id == \$id and .label == \$name)" "$FAKE/during-profiles" >/dev/null'
PORT="$(cat "$FAKE/port")"
SCREEN_URL="file://$RUN/folder/maket/$(jq -rn '"экраны/корзина заказа.html" | split("/") | map(@uri) | join("/")')"
PROMPT_TEXT="$(cat "$FAKE/stdin")"
for want in "$(cat "$T/in/request.md")" "$(cat "$P/docs/mvp/tz.md")" "The stand: http://127.0.0.1:$PORT/" "нужен владелец" \
    "with the Orca CLI $T/bin/orca-ide. This run" "in Orca's window: page $PAGE_ID." "--profile $PROFILE_ID --split right" \
    "$T/bin/orca-ide goto --page $PAGE_ID --url <URL> --json" "open it with goto at its address" \
    "1. maket/index.html — file://$RUN/folder/maket/index.html" "2. maket/экраны/корзина заказа.html — $SCREEN_URL" \
    "at its file:// URL" "at the width 1440 and at the phone width 390" "never approve what you have" \
    "$(printf 'VERDICT: approve\n')" "$(printf 'VERDICT: changes\n')" "the failures as tasks a developer can take" \
    "change nothing" "do not start another review" \
    "Run each Orca command as a shell command of its own, the executable first: never in a" \
    "The command counts a goto or a tab create as viewing only when it ran so and its own answer says"; do
    check "the prompt has «$(head -n 1 <<<"$want")»" contains "$PROMPT_TEXT" "$want"
done
for absent in "# План" "MCP" "headless" "browser_navigate" "Blocked by agent-queue"; do
    check "the prompt has no «$absent»" not contains "$PROMPT_TEXT" "$absent"
done
check "codex opened the stand with goto in the tab of the run, and the stand answered it: $(head -c 60 "$FAKE/got" 2>/dev/null | tr '\r\n' '  ')" \
    eval 'grep -q "goto --page $PAGE_ID --url http://127.0.0.1:$PORT/catalog" "$FAKE/events" && contains "$(cat "$FAKE/got")" "Магазин /catalog"'
check "codex opened the screens of the copy at their file:// URLs" \
    eval 'grep -qF "goto --page $PAGE_ID --url $SCREEN_URL" "$FAKE/events" && grep -qF "goto --page $PAGE_ID --url file://$RUN/folder/maket/index.html" "$FAKE/events"'
check "the stand wrote into the checkout what git ignores (var/requests.log), and that is no change" \
    eval '[ -s "$W/var/requests.log" ] && [ -z "$(git -C "$W" status --porcelain --untracked-files=all)" ]'
check "nothing is left: no stand, the stand silent, every tab of the run closed and its profile deleted, the owner's untouched, the temporary directory empty" all_gone
check "the checkout is unchanged" eval '[ -z "$(git -C "$W" status --porcelain --untracked-files=all)" ]'

echo "# changes: exit 4; a stand that stays in the foreground and ignores down is stopped by its mark"
fresh foreground
printf 'ignore\n' >"$FAKE/down-mode"
mode changes
run_aq review-app --request "$T/in/request.md" "$W"
check "exit 4, the report on stdout (exit $CODE${ERR:+, stderr: $(head -n 2 <<<"$ERR" | tr '\n' ' ')})" \
    eval '[ "$CODE" = 4 ] && contains "$OUT" "VERDICT: changes" && contains "$OUT" "корзина пуста"'
check "down ran once; the stand that ignored it is gone all the same; everything closed" eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'

echo "# the stand at localhost: the same, under its other name"
fresh background localhost
mode browse
run_aq review-app --request "$T/in/request.md" "$W"
check "localhost: exit 0, the stand opened under its name (exit $CODE${ERR:+, $(head -n 1 <<<"$ERR")})" \
    eval '[ "$CODE" = 0 ] && grep -q "goto --page page-[0-9]* --url http://localhost:$(cat "$FAKE/port")/catalog" "$FAKE/events"'
check "localhost: nothing left" all_gone

echo "# the Orca CLI at a path with a space (ORCA_CLI_COMMAND): one tool, found and used"
mkdir -p "$T/orca cli"
SPACED="$T/orca cli/orca"
cp "$T/bin/orca-ide" "$SPACED"
fresh background
mode browse
ORCA_CLI_COMMAND="$SPACED" run_aq review-app --request "$T/in/request.md" "$W"
check "the path with a space is found: no «missing tools», exit 0, the stand opened through it (exit $CODE${ERR:+, $(head -n 1 <<<"$ERR" | cut -c 1-160)})" \
    eval '[ "$CODE" = 0 ] && not contains "$ERR" "missing tools" && grep -q "^$SPACED goto --page page-[0-9]* --url http://127.0.0.1:$(cat "$FAKE/port")/catalog" "$FAKE/orca/calls" && [ "$(grep -vc "^$SPACED " "$FAKE/orca/calls")" = 0 ]'
check "the path with a space: nothing left" all_gone

echo "# the app not used: no Orca command opened the stand, or none at all"
# The stand opened only by a goto piped through head while Orca refuses it (browser_host_unavailable, the pipe ends
# with 0), written out by echo, or run without --page: no command that counts.
for case in "maket-only|no command of the Orca CLI opened the stand (2 Orca commands, none a goto --url http://127.0.0.1:" \
    "silent-browser|ran no command of the Orca CLI $T/bin/orca-ide: it did not use Orca's browser" \
    "piped|no command of the Orca CLI opened the stand (3 Orca commands" "echo|no command of the Orca CLI opened the stand (3 Orca commands" \
    "no-page|no command of the Orca CLI opened the stand (3 Orca commands"; do
    fresh background
    mode "${case%%|*}"
    [ "${case%%|*}" != piped ] || printf 'goto|browser_host_unavailable\n' >"$FAKE/orca-fail"
    run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/not-used.md" "$W"
    check "${case%%|*}: exit 1 whatever the verdict, nothing on stdout or in --output (exit $CODE: $(head -n 1 <<<"$ERR" | cut -c 1-160))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/not-used.md" ] && contains "$ERR" "${case#*|}"'
    check "${case%%|*}: down ran, nothing left" eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'
done

echo "# a command of codex that also lists the tabs does not make the owner's tabs those of the run"
fresh background
mode combined
run_aq review-app --request "$T/in/request.md" "$W"
check "exit 0: the goto of the stand run on its own counts (exit $CODE${ERR:+: $(head -n 1 <<<"$ERR" | cut -c 1-160)})" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "VERDICT: approve" && grep -q "owner-1" "$FAKE/last-output"'
check "the owner's tab was never closed; the tab of the combined command, in the profile of the run, closed with it" \
    eval 'not grep -qE "tab close --page owner-" "$FAKE/orca/calls" && all_gone'

echo "# git failing on the checkout — when the stand answered or after codex — is exit 1, the acceptance not used"
for case in "head:cannot read HEAD of the checkout $W (git rev-parse, exit 128)" "status:cannot read the checkout $W (git status)"; do
    fresh background
    mode browse
    before="$(calls)"
    printf '%s\n' "${case%%:*}" >"$FAKE/git-fail"
    run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/git.md" "$W"
    rm -f "$FAKE/git-fail"
    check "git ${case%%:*} failing before codex: exit 1, «${case#*:}», codex not run (exit $CODE: $(grep ERROR <<<"$ERR" | head -n 1 | cut -c 1-160))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/git.md" ] && contains "$ERR" "${case#*:}" && [ "$(calls)" = "$before" ]'
    check "git ${case%%:*} failing before codex: down ran, nothing left" eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'
done
for case in "head:cannot read HEAD of the checkout $W (git rev-parse, exit 128)" "status:cannot read the checkout $W (git status)"; do
    fresh background
    mode browse-git-fail
    printf '%s\n' "${case%%:*}" >"$FAKE/git-fail-after"
    run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/git.md" "$W"
    rm -f "$FAKE/git-fail"
    check "git ${case%%:*} failing after codex: exit 1, «${case#*:}», the acceptance not used (exit $CODE: $(grep ERROR <<<"$ERR" | head -n 1 | cut -c 1-160))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/git.md" ] && contains "$ERR" "${case#*:}"'
    check "git ${case%%:*} failing after codex: down ran, nothing left" eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'
done

echo "# a profile Orca made without saying so: found by the label of the run and deleted, the stand stopped"
# The answer to tab profile create lost (nothing, exit 1) — the jq of this check reads it as jq 1.6 does —, and the
# timeout of the way to Orca the CLI answers then, which says nothing of what Orca did.
for case in "drop:lost" "transport runtime_timeout:runtime_timeout"; do
    fresh background
    mode browse
    printf 'profile create|%s\n' "${case%%:*}" >"$FAKE/orca-lost"
    before="$(calls)"
    run_aq review-app --request "$T/in/request.md" "$W"
    check "the answer ${case#*:}: exit 1, «did not confirm the browser profile», codex not run (exit $CODE: $(head -n 1 <<<"$ERR" | cut -c 1-160))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "Orca did not confirm the browser profile of this run (tab profile create)" && [ "$(calls)" = "$before" ]'
    check "the answer ${case#*:}: the profile of the run deleted, down ran, nothing left" \
        eval 'grep -q "tab profile list --json" "$FAKE/orca/calls" && grep -q "tab profile delete --profile profile-" "$FAKE/orca/calls" && [ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'
done

echo "# the checkout changed while codex ran: the acceptance is not used"
fresh background
mode write
run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/changed.md" "$W"
check "exit 1, nothing on stdout or in --output, the change named (exit $CODE: $(head -n 2 <<<"$ERR" | tr '\n' ' '))" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/changed.md" ] && contains "$ERR" "the checkout $W changed while Codex ran" && contains "$ERR" "?? stray.txt"'
check "down ran, nothing left" eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'
rm -f "$W/stray.txt"

echo "# the time limit and a signal stop codex and the stand and close the tabs"
fresh foreground
mode hang
rm -f "$FAKE/pid"
started=$SECONDS
run_aq review-app --request "$T/in/request.md" --timeout 1 "$W"
check "--timeout 1: exit 1 within seconds, the limit named (exit $CODE after $((SECONDS - started)) s: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && [ $((SECONDS - started)) -lt 30 ] && contains "$ERR" "did not finish within 1 s"'
check "--timeout 1: codex stopped, down ran, nothing left" eval '! kill -0 "$(cat "$FAKE/pid")" 2>/dev/null && grep -q "^down " "$FAKE/updown" && all_gone'
fresh background
rm -f "$FAKE/pid"
bash "$AQ" review-app --request "$T/in/request.md" "$W" >"$T/signal.out" 2>"$T/signal.err" &
aq=$!
for _ in $(seq 150); do
    [ ! -s "$FAKE/pid" ] || break
    sleep 0.1
done
CODE=0
kill -TERM "$aq"
wait "$aq" || CODE=$?
check "a signal: exit 1, interrupted (exit $CODE: $(head -n 1 "$T/signal.err"))" eval '[ "$CODE" = 1 ] && contains "$(cat "$T/signal.err")" "interrupted"'
check "a signal: codex stopped, down ran, nothing left" eval '! kill -0 "$(cat "$FAKE/pid")" 2>/dev/null && grep -q "^down " "$FAKE/updown" && all_gone'

echo "# the stand does not start: up fails, or nothing answers within --wait"
fresh fail
mode browse
before="$(calls)"
run_aq review-app --request "$T/in/request.md" "$W"
check "up fails: exit 1, its code and output named, codex not run (exit $CODE: $(head -n 2 <<<"$ERR" | tr '\n' ' '))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "autopilot.app.up) failed (exit 3)" && contains "$ERR" "no docker here" && [ "$(calls)" = "$before" ]'
check "up fails: down ran all the same, no profile made, nothing left" \
    eval 'grep -q "^down " "$FAKE/updown" && not grep -q "tab profile create" "$FAKE/orca/calls" && all_gone'
fresh never
started=$SECONDS
run_aq review-app --request "$T/in/request.md" --wait 2 "$W"
check "nothing answers within --wait 2: exit 1, the address named, codex not run (exit $CODE after $((SECONDS - started)) s: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "did not answer at http://127.0.0.1:$(cat "$FAKE/port")/ within 2 s" && [ "$(calls)" = "$before" ] && [ $((SECONDS - started)) -lt 20 ]'
check "--wait: down ran, nothing left" eval 'grep -q "^down " "$FAKE/updown" && all_gone'

echo "# up fails after the stand answered — at once, or while codex runs: exit 1, the review not used"
for case in answer-fail late-fail; do
    fresh "$case"
    [ "$case" != late-fail ] || touch "$FAKE/wait-up"
    mode browse
    run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/up-failed.md" "$W"
    check "$case: exit 1, the code and output of up named, nothing on stdout or in --output (exit $CODE: $(head -n 2 <<<"$ERR" | tr '\n' ' '))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/up-failed.md" ] && contains "$ERR" "autopilot.app.up) failed (exit 7)" && contains "$ERR" "migrations failed"'
    check "$case: down ran once, nothing left" eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && all_gone'
done
check "late-fail: codex ran before up failed — the check after codex caught it" [ -e "$FAKE/codex-started" ]

echo "# Orca not answering: refused before up; Orca refusing the tab once the stand answered: down, the profile deleted"
fresh background
mode browse
printf 'down\n' >"$FAKE/orca-status"
before="$(calls)"
run_aq review-app --request "$T/in/request.md" "$W"
check "Orca not running: exit 1, the reason named, nothing started — no up, no codex (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "Orca does not answer" && [ ! -e "$FAKE/updown" ] && [ "$(calls)" = "$before" ] && all_gone'
fresh background
printf 'tab create|browser_host_unavailable\n' >"$FAKE/orca-fail"
run_aq review-app --request "$T/in/request.md" "$W"
check "no tab (browser_host_unavailable): exit 1, the reason named, codex not run (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "Orca could not open the tab of this run in its browser: browser_host_unavailable" && [ "$(calls)" = "$before" ]'
check "no tab: the stand stopped (down ran), the profile made before deleted, nothing left" \
    eval '[ "$(grep -c "^down " "$FAKE/updown")" = 1 ] && grep -q "tab profile delete" "$FAKE/orca/calls" && all_gone'

echo "# something answers at the address already: refused before up"
fresh background
before="$(calls)"
bash "$T/stand-run.sh" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 &
squatter=$!
for _ in $(seq 50); do stand_answers && break; sleep 0.1; done
run_aq review-app --request "$T/in/request.md" "$W"
check "the address is taken: exit 1, nothing started — up, down and codex never ran, no profile (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "answers at http://127.0.0.1:$(cat "$FAKE/port")/ already" && [ ! -e "$FAKE/updown" ] && [ "$(calls)" = "$before" ] && tmp_clean && orca_left'
# The command itself needs neither python3 nor npx: without them it gets as far as the address.
path_without "$T/nopy" python3 npx node
CODE=0
PATH="$T/nopy" bash "$AQ" review-app --request "$T/in/request.md" "$W" >/dev/null 2>"$T/nopy.err" || CODE=$?
check "no python3 or npx in PATH: the command runs as far as the address taken, no tool missing (exit $CODE: $(head -n 1 "$T/nopy.err"))" \
    eval '[ "$CODE" = 1 ] && contains "$(cat "$T/nopy.err")" "answers at http://127.0.0.1:$(cat "$FAKE/port")/ already" && not contains "$(cat "$T/nopy.err")" "missing tools"'
check "the process that held the address is not touched" kill -0 "$squatter"
kill "$squatter"
wait "$squatter" 2>/dev/null || true

echo "# down fails after the review: the report is not used"
fresh background
printf 'fail\n' >"$FAKE/down-mode"
mode browse
run_aq review-app --request "$T/in/request.md" --output "$T/elsewhere/down.md" "$W"
check "down fails: exit 1, nothing on stdout or in --output, the failure named (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && [ ! -e "$T/elsewhere/down.md" ] && contains "$ERR" "autopilot.app.down) failed" && contains "$ERR" "cannot stop"'
check "down fails: the stand's processes are stopped by their mark, nothing left" all_gone

echo "# refusals before anything starts"
fresh background
mode browse
# shellcheck disable=SC2034 # read by the eval in refused
before="$(calls)"
: >"$T/in/empty.md"
# refused <name> <expected in stderr> <args...>: exit 1, nothing started or written, Orca not asked for a tab.
refused() {
    local name="$1" want="$2"
    shift 2
    run_aq "$@"
    check "$name: exit 1, «$want», nothing started (exit $CODE: $(head -n 1 <<<"$ERR"))" \
        eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "$want" && [ ! -e "$FAKE/updown" ] && [ "$(calls)" = "$before" ] && tmp_clean && orca_left'
}
refused "no request" "--request <file>" review-app "$W"
refused "an empty request" "is empty" review-app --request "$T/in/empty.md" "$W"
refused "no checkout" "no checkout" review-app --request "$T/in/request.md"
refused "two checkouts" "one checkout expected" review-app --request "$T/in/request.md" "$W" "$P"
refused "a missing checkout" "does not exist" review-app --request "$T/in/request.md" "$T/nowhere"
refused "an unknown option" "unknown option --pages" review-app --request "$T/in/request.md" --pages "$T" "$W"
refused "--wait 0" "--wait: a number of seconds above 0" review-app --request "$T/in/request.md" --wait 0 "$W"
mkdir -p "$T/bare/docs/mvp/maket"
printf '<html></html>\n' >"$T/bare/docs/mvp/maket/index.html"
refused "no tz.md" "the specification $T/bare/docs/mvp/tz.md does not exist" review-app --request "$T/in/request.md" "$T/bare"
printf '# ТЗ\n' >"$T/bare/docs/mvp/tz.md"
rm "$T/bare/docs/mvp/maket/index.html"
printf 'x\n' >"$T/bare/docs/mvp/maket/notes.htm"
refused "no .html screen" "no screen in docs/mvp/maket/" review-app --request "$T/in/request.md" "$T/bare"
printf '<html></html>\n' >"$T/bare/docs/mvp/maket/index.html"
ln -s /etc/hostname "$T/bare/docs/mvp/maket/link.html"
refused "a symbolic link in maket/" "neither a file nor a directory" review-app --request "$T/in/request.md" "$T/bare"
rm "$T/bare/docs/mvp/maket/link.html"
refused "--output inside a checkout" "is inside the checkout" review-app --request "$T/in/request.md" --output "$W/report.md" "$W"
check "none of these asked Orca anything" eval '[ ! -s "$FAKE/orca/calls" ]'
mkdir -p "$P/tmp-inside"
TMPDIR="$P/tmp-inside" run_aq review-app --request "$T/in/request.md" "$W"
check "TMPDIR inside a checkout: exit 1, nothing started (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "(TMPDIR) is inside the checkout" && [ ! -e "$FAKE/updown" ] && [ -z "$(ls -A "$P/tmp-inside")" ]'
rmdir "$P/tmp-inside"
LONG="$T/elsewhere/a-directory-name-that-made-the-path-too-long-for-the-old-browser"
mkdir -p "$LONG"
fresh background
mode browse
TMPDIR="$LONG" run_aq review-app --request "$T/in/request.md" "$W"
check "a long TMPDIR is fine now: exit 0, nothing left there, the stand stopped, everything closed (exit $CODE: $(head -n 1 <<<"$ERR"))" \
    eval '[ "$CODE" = 0 ] && [ -z "$(ls -A "$LONG")" ] && all_gone'
rmdir "$LONG"
fresh background
# shellcheck disable=SC2034 # read by the eval in refused
before="$(calls)"
jq 'del(.autopilot)' "$P/.agent-queue/config.json" >"$T/config.json" && mv "$T/config.json" "$P/.agent-queue/config.json"
refused "no autopilot.app in the config" "has no autopilot.app" review-app --request "$T/in/request.md" "$W"
set_stand "http://127.0.0.1:$(cat "$FAKE/port")/"
path_without "$T/noorca" orca-ide
CODE=0
PATH="$T/noorca" bash "$AQ" review-app --request "$T/in/request.md" "$W" >/dev/null 2>"$T/noorca.err" || CODE=$?
check "no Orca CLI (orca-ide) in PATH: exit 1 before anything, the bare orca not taken for it (exit $CODE: $(cat "$T/noorca.err"))" \
    eval '[ "$CODE" = 1 ] && contains "$(cat "$T/noorca.err")" "missing tools: orca-ide" && [ ! -e "$FAKE/updown" ] && [ ! -e "$FAKE/bare-orca" ]'
check "the main checkout and the checkout under acceptance stay clean" \
    eval '[ -z "$(git -C "$P" status --porcelain --untracked-files=all)" ] && [ -z "$(git -C "$W" status --porcelain --untracked-files=all)" ]'

finish
