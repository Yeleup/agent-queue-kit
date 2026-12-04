#!/usr/bin/env bash
# Check of the stand of the show of the first scenario of an MVP — `agent-queue autopilot first <E> stand|stop`
# (lib/autopilot-first.sh, docs/autopilot.md, «Показ первого сценария») — with the fake Orca CLI of tests/lib.sh as
# orca-ide and a small real stand (systemd-socket-activate with a bash handler) started by the commands of
# autopilot.app, as review-app-check starts it: no GitHub call (not even the user); the stand starts in the driver's
# worktree of #E at origin/<base> with the mark of the run, answers, then a profile of the run («agent-queue first-<E>
# …», isolated) and its tab at the stand's address (--split right); ready.json names the address, the tab, the
# profile, the Orca CLI, the empty directory of the screenshots and the commit; the stand is held until `stop`, which
# prints the result and answers 0; at the end `down` ran once in the worktree, no process of the stand remains, the
# address is silent, the tab of the run is closed and its profile deleted, the owner's tabs and profiles untouched;
# a second stand of the same MVP while one runs: exit 1, the first one goes on; a signal: exit 1, everything stopped;
# the stand failing — no autopilot.app (app), something at the address before up (port; up never runs), up failing
# (up), no answer within --wait (answer), down failing (stop) — exit 3 with the outcome «stand», its step and reason,
# nothing left, and `stop` prints that result and answers 3; Orca not answering or refusing the tab once the stand
# answered: exit 5, the outcome «browser», the stand stopped; no worktree, or one not at origin/<base>: exit 1, nothing
# started; `stop` with no stand and no result: exit 1.
#
#   bash tests/first-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d -p /tmp)"
# The stand a failed check may leave goes with the directory.
trap '{ cat "$T"/fake/stand-pids | xargs -r kill -9; [ -z "${HOLDER:-}" ] || kill -9 "$HOLDER"; } 2>/dev/null || true; rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
export HOME="$T/home" FAKE="$T/fake" AGENT_QUEUE_CACHE_DIR="$T/cache"
mkdir -p "$HOME" "$T/bin" "$FAKE"
# The caller's Orca terminal never reaches the checks.
unset ORCA_CLI_COMMAND

# answering <port>: something accepts a connection on 127.0.0.1:<port>.
answering() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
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

# --- the stand: systemd-socket-activate on 127.0.0.1, a bash handler per connection that answers 200 «Магазин <path>»
cat >"$T/stand-handler.sh" <<'EOF'
#!/usr/bin/env bash
IFS= read -r line || exit 0
while IFS= read -r header; do
    header="${header%$'\r'}"
    [ -n "$header" ] || break
done
out="Магазин"
printf 'HTTP/1.0 200 OK\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %s\r\n\r\n%s' "$(printf %s "$out" | wc -c)" "$out"
EOF
cat >"$T/stand-run.sh" <<'EOF'
#!/usr/bin/env bash
echo "$$" >>"$FAKE/stand-pids"
printf '%s\n%s\n' "${AGENT_QUEUE_REVIEW_STAND:-}" "$PWD" >"$FAKE/stand-env"
exec systemd-socket-activate -l "127.0.0.1:$1" --inetd -a bash "$STAND_HANDLER" </dev/null >/dev/null 2>&1
EOF
# The stand's commands, as $FAKE/stand-mode says: background (up returns, the server stays), fail (up fails), never (up
# returns, nothing answers); down logs itself and stops the server — unless $FAKE/down-mode says fail (exit 5).
cat >"$T/stand.sh" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    up)
        printf 'up %s\n' "$PWD" >>"$FAKE/updown"
        case "$(cat "$FAKE/stand-mode")" in
            background) bash "$STAND_RUN" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 & ;;
            fail) echo "stand: no docker here" >&2; exit 3 ;;
            never) ;;
        esac
        ;;
    down)
        printf 'down %s\n' "$PWD" >>"$FAKE/updown"
        [ "$(cat "$FAKE/down-mode" 2>/dev/null)" != fail ] || { echo "stand: cannot stop" >&2; exit 5; }
        [ ! -s "$FAKE/stand-pids" ] || xargs -r kill <"$FAKE/stand-pids" 2>/dev/null || true
        ;;
esac
EOF
chmod +x "$T/stand.sh"
export STAND_RUN="$T/stand-run.sh" STAND_HANDLER="$T/stand-handler.sh"

# --- gh: only the user may be asked (it never is); the Orca CLI: the fake of tests/lib.sh as orca-ide -----------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >>"$FAKE/gh-calls"
echo "fake gh: no GitHub in the stand of the show" >&2
exit 1
EOF
chmod +x "$T/bin/gh"
fake_orca "$T/bin/orca-ide"
cat >"$T/bin/orca" <<'EOF'
#!/usr/bin/env bash
echo "bare orca $*" >>"$FAKE/bare-orca"
exit 1
EOF
chmod +x "$T/bin/orca"
export PATH="$T/bin:$PATH"

OWNER_TABS='[{"browserPageId":"owner-1","profileId":"default","url":"https://example.org/"}]'
OWNER_PROFILES='[{"id":"owner-work","label":"Работа","scope":"isolated"}]'
mkdir -p "$FAKE/orca"
printf '%s\n' "$OWNER_TABS" >"$FAKE/orca/tabs"
printf '%s\n' "$OWNER_PROFILES" >"$FAKE/orca/profiles"
orca_left() {
    [ "$(jq -c 'map(del(.split))' "$FAKE/orca/tabs")" = "$(jq -c . <<<"$OWNER_TABS")" ] \
        && [ "$(jq -c . "$FAKE/orca/profiles")" = "$(jq -c . <<<"$OWNER_PROFILES")" ]
}
alive() {
    local pid
    [ -s "$1" ] || return 1
    while IFS= read -r pid; do kill -0 "$pid" 2>/dev/null && return 0; done <"$1"
    return 1
}
stand_answers() { answering "$(cat "$FAKE/port")"; }
marked_left() { grep -lsz "^AGENT_QUEUE_REVIEW_STAND=" /proc/[0-9]*/environ >/dev/null 2>&1; }
# all_gone: no process of the stand, the address silent, the tab and the profile of the run gone, no ready.json, no
# GitHub call and no bare orca.
all_gone() {
    ! alive "$FAKE/stand-pids" && ! stand_answers && ! marked_left && orca_left && [ ! -e "$DIR/ready.json" ] \
        && [ ! -e "$FAKE/gh-calls" ] && [ ! -e "$FAKE/bare-orca" ]
}

P="$T/shop"
config() { # config [<app JSON>]: the config of the project, with the stand of the acceptance unless the argument is null
    jq -n --argjson app "${1:-null}" '{version: 1, project: "shop", repo: "acme/shop", tests: {full: "make test"},
        data_rule: "No real data.", automation: {name: "shop: очередь агентов", trigger: "*/5 * * * *"}}
        + (if $app == null then {} else {autopilot: {app: $app}} end)'
}
app() { jq -cn --arg stand "$T/stand.sh" --arg port "$(cat "$FAKE/port")" '{up: "bash \($stand) up", url: "http://127.0.0.1:\($port)/", down: "bash \($stand) down"}'; }
# fresh <stand mode>: a new port, the stand in the config (committed and pushed: the worktree is at origin), the logs
# reset, the driver's worktree of #41 made anew.
fresh() {
    free_port >"$FAKE/port"
    printf '%s\n' "$1" >"$FAKE/stand-mode"
    rm -f "$FAKE/updown" "$FAKE/stand-pids" "$FAKE/stand-env" "$FAKE/down-mode" "$FAKE/orca-status" "$FAKE/orca-fail" \
        "$FAKE/orca/calls" "$FAKE/gh-calls"
    config "$(app)" >"$P/.agent-queue/config.json"
    git -C "$P" commit -qam "stand" && git -C "$P" push -q origin master
    (cd "$P" && bash "$AQ" autopilot worktree 41 >/dev/null 2>&1)
}
new_project "$P" "$(config)"
cd "$P"
DIR="$T/cache/autopilot/first-41"
TREE="$T/cache/autopilot/acceptance-41"
# holder [<args>...]: `autopilot first 41 stand` in the background, its exit code to $T/holder-code when it ends.
holder() {
    rm -f "$T/holder-code"
    (
        code=0
        bash "$AQ" autopilot first 41 stand "$@" >"$T/holder-out" 2>"$T/holder-err" || code=$?
        echo "$code" >"$T/holder-code"
    ) &
    HOLDER=$!
}
# ready: until ready.json or the end of the holder, at most 30 s.
ready() {
    for _ in $(seq 300); do
        [ ! -e "$DIR/ready.json" ] && [ ! -e "$T/holder-code" ] || return 0
        sleep 0.1
    done
    return 1
}
# ended: the holder's exit code once it ended (at most 30 s).
ended() {
    for _ in $(seq 300); do
        [ ! -e "$T/holder-code" ] || { cat "$T/holder-code"; return 0; }
        sleep 0.1
    done
    echo none
}

echo "# a stand of the show: started in the driver's worktree, a tab of its own, held until stop"
fresh background
holder --wait 20
ready
check "ready.json is there (holder: $(cat "$T/holder-err" 2>/dev/null | tail -n 1))" [ -s "$DIR/ready.json" ]
READY="$(cat "$DIR/ready.json" 2>/dev/null || echo '{}')"
same "http://127.0.0.1:$(cat "$FAKE/port")/ $T/bin/orca-ide $DIR/shots $(git rev-parse origin/master)" \
    "$(jq -r '"\(.url) \(.orca) \(.shots) \(.sha)"' <<<"$READY")" "ready.json: the address, the Orca CLI, the shots, the commit of origin/master"
check "the stand answers, started in the worktree with the mark of the run" \
    eval 'stand_answers && [ "$(sed -n 2p "$FAKE/stand-env")" = "$TREE" ] && [[ "$(sed -n 1p "$FAKE/stand-env")" =~ ^[0-9a-f]{32}$ ]]'
check "the tab of the run at the stand, in the profile of the run, beside the terminal" \
    eval 'jq -e --arg page "$(jq -r .page <<<"$READY")" --arg profile "$(jq -r .profile <<<"$READY")" --arg url "$(jq -r .url <<<"$READY")" \
        "any(.[]; .browserPageId == \$page and .profileId == \$profile and .url == \$url and .split == \"right\")" "$FAKE/orca/tabs" >/dev/null'
check "the profile of the run: isolated, labelled «agent-queue first-41 …»" \
    eval 'jq -e "any(.[]; (.label | startswith(\"agent-queue first-41 \")) and .scope == \"isolated\")" "$FAKE/orca/profiles" >/dev/null'
check "the directory of the screenshots is empty, only its owner reads it" \
    eval '[ -d "$DIR/shots" ] && [ -z "$(ls -A "$DIR/shots")" ] && [ "$(stat -c %a "$DIR/shots")" = 700 ]'
CODE=0
bash "$AQ" autopilot first 41 stand --wait 20 >/dev/null 2>"$T/second-err" || CODE=$?
check "a second stand of #41 while one runs: exit 1, the first one goes on" \
    eval '[ "$CODE" = 1 ] && contains "$(cat "$T/second-err")" "another stand of the show of #41" && stand_answers && [ -s "$DIR/ready.json" ]'
sleep 1.5
check "held: the stand still answers after a while" stand_answers
run_aq autopilot first 41 stop --wait 60
same '0 {"outcome":"stopped","by":"stop"}' "$CODE $OUT" "stop: the result, exit 0 (${ERR:+$(tail -n 1 <<<"$ERR")})"
same 0 "$(ended)" "the stand ended with exit 0"
same "up $TREE|down $TREE" "$(paste -sd '|' "$FAKE/updown")" "up and down once, in the driver's worktree"
check "nothing is left: no stand, the address silent, the tab and the profile of the run gone, no GitHub call" all_gone
run_aq autopilot first 41 stop
same "0 stopped" "$CODE $(jq -r .outcome <<<"$OUT")" "stop again: the result of the stand that ended"

echo "# a signal stops everything"
fresh background
holder --wait 20
ready
pkill -TERM -f "lib/autopilot-first.sh stand 41" || true
same 1 "$(ended)" "TERM: exit 1"
same error "$(jq -r .outcome "$DIR/result.json")" "… the outcome «error»"
check "… down ran, nothing left" eval 'grep -q "^down " "$FAKE/updown" && all_gone'

echo "# the stand fails: exit 3, the step and the reason, nothing left"
fresh fail
run_aq autopilot first 41 stand --wait 20
same "3 stand up" "$CODE $(jq -r '"\(.outcome) \(.step)"' "$DIR/result.json")" "up fails: exit 3, step up"
check "… the reason names autopilot.app.up, down ran, nothing left" \
    eval 'contains "$(jq -r .reason "$DIR/result.json")" "autopilot.app.up" && grep -q "^down " "$FAKE/updown" && all_gone'
run_aq autopilot first 41 stop
same "3 up" "$CODE $(jq -r .step <<<"$OUT")" "stop after it: its result, exit 3"
fresh never
run_aq autopilot first 41 stand --wait 2
same "3 answer" "$CODE $(jq -r .step "$DIR/result.json")" "no answer within --wait: exit 3, step answer"
check "… nothing left" all_gone
fresh background
bash "$STAND_RUN" "$(cat "$FAKE/port")" </dev/null >/dev/null 2>&1 &
for _ in $(seq 100); do stand_answers && break; sleep 0.1; done
run_aq autopilot first 41 stand --wait 20
same "3 port" "$CODE $(jq -r .step "$DIR/result.json")" "something answers before up: exit 3, step port"
check "… up never ran" [ ! -e "$FAKE/updown" ]
xargs -r kill <"$FAKE/stand-pids" 2>/dev/null || true
for _ in $(seq 100); do stand_answers || break; sleep 0.1; done
fresh background
printf 'fail\n' >"$FAKE/down-mode"
holder --wait 20
ready
run_aq autopilot first 41 stop --wait 60
same "3 stop" "$CODE $(jq -r .step <<<"$OUT")" "down fails: stop answers 3, step stop"
same 3 "$(ended)" "… the stand ended with exit 3"
check "… the processes of the stand stopped by their mark, the tab and the profile gone" eval '! alive "$FAKE/stand-pids" && ! stand_answers && orca_left'
fresh background
config >"$P/.agent-queue/config.json"
git commit -qam "no stand" && git push -q origin master
(cd "$P" && bash "$AQ" autopilot worktree 41 >/dev/null 2>&1)
run_aq autopilot first 41 stand --wait 20
same "3 app" "$CODE $(jq -r .step "$DIR/result.json")" "no autopilot.app: exit 3, step app"

echo "# Orca does not open the browser: exit 5, the stand stopped"
fresh background
printf 'down\n' >"$FAKE/orca-status"
run_aq autopilot first 41 stand --wait 20
same "5 browser" "$CODE $(jq -r .outcome "$DIR/result.json")" "Orca not answering: exit 5, the outcome «browser»"
check "… the reason names Orca, down ran, nothing left" \
    eval 'contains "$(jq -r .reason "$DIR/result.json")" "Orca" && grep -q "^down " "$FAKE/updown" && all_gone'
fresh background
printf 'tab create|browser_host_unavailable\n' >"$FAKE/orca-fail"
run_aq autopilot first 41 stand --wait 20
same "5 browser" "$CODE $(jq -r .outcome "$DIR/result.json")" "Orca refuses the tab: exit 5"
check "… down ran, the profile of the run deleted" eval 'grep -q "^down " "$FAKE/updown" && all_gone'

echo "# the worktree: missing, or not at origin/<base>"
fresh background
(cd "$P" && bash "$AQ" autopilot worktree 41 --remove >/dev/null 2>&1)
run_aq autopilot first 41 stand --wait 20
check "no worktree: exit 1, autopilot worktree named, nothing started" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "agent-queue autopilot worktree 41" && [ ! -e "$FAKE/updown" ]'
(cd "$P" && bash "$AQ" autopilot worktree 41 >/dev/null 2>&1)
printf 'more\n' >>"$P/README.md"
git commit -qam "more" && git push -q origin master
run_aq autopilot first 41 stand --wait 20
check "the worktree behind origin/master: exit 1, nothing started" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "not at origin/master" && [ ! -e "$FAKE/updown" ]'
rm -rf "$DIR"
run_aq autopilot first 41 stop
same 1 "$CODE" "stop with no stand and no result: exit 1"
run_aq autopilot first 41 stand --minutes 0
same 1 "$CODE" "--minutes 0: a usage error"
run_aq autopilot first 41 stop --minutes 5
same 1 "$CODE" "stop --minutes: a usage error"
check "no GitHub call in any of them" [ ! -e "$FAKE/gh-calls" ]

finish
