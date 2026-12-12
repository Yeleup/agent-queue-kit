#!/usr/bin/env bash
# Queue watchdog: a desktop notification (notify-send) when the agent queue of a project stands still. The systemd user
# timer agent-queue-watchdog@<escaped path of the main checkout>.timer runs it every 5 minutes through
# `agent-queue watchdog <main checkout>`, which reads the project's config and passes it in AQ_* variables (README.md,
# «Сторож»). It only reads GitHub (through agent-queue has-work and gh) and Orca: it never claims, labels or comments
# issues and never touches automations, coordinators or workers.
#
# Signals — one notification per condition (and per issue) while it holds; a condition that stops holding is
# cleared, so its next occurrence notifies again:
#   claimable          agent-queue has-work has answered yes for CLAIMABLE_MINUTES and no issue was claimed
#                      meanwhile: the automation does not start coordinators or they die before the claim
#   orca-unreachable   orca status: runtime.reachable is not true while the queue has claimable or in-progress
#                      issues
#   automation         the latest run of the queue automation failed (skipped_unavailable, dispatch_failed, a
#                      precheck that exited 2 because agent-queue could not read GitHub, crashed or timed out, …) or
#                      the automation is missing
#   stale-<N>          in-progress issue #N has had no comment by the issue author for 30 minutes less than the
#                      takeover threshold (AGENT_QUEUE_STALE_HOURS, as in lib/queue.sh)
#   github             GitHub could not be read for GITHUB_FAILURES checks in a row
#   sync-open          an update of the main checkout has been open and abandoned (agent-queue sync-open: no coordinator
#                      holds the merge lock) for CLAIMABLE_MINUTES: the coordinator that merged died in its after-merge
#                      steps and nobody has finished them
# and per MVP issue #E of the autopilot (an issue of the owner with agent:mvp and agent:autopilot, docs/autopilot.md,
# «Пределы и остановка»; its counts from `agent-queue autopilot limits <E>`):
#   autopilot-stalled-<E>  #E is open and not blocked, no task of #E is in progress and the pull request of none was
#                      merged for AUTOPILOT_STALL_HOURS (last_merged; a task closed without a merge does not count) —
#                      counted from #E's creation when none was
#   autopilot-limit-<E>    #E is open and not blocked and its limit per_day or total is reached
#   autopilot-done-<E>     #E is closed or has agent:blocked while it still has agent:autopilot (the owner's acceptance,
#                      `agent-queue autopilot accept`, removes the label before it closes #E, so it is silent; the show
#                      of the first scenario and a ready MVP — #E blocked for the owner's answer or acceptance — notify,
#                      and the text names both: the answer by `agent-queue autopilot resume` and accept)
#   autopilot-driver-<E>   #E is open (blocked or not) and the driver's automation «<project>: автопилот» is missing or
#                      disabled in `orca automations list` (read as `agent-queue doctor` reads it: the first automation
#                      of that name, enabled only when Orca says so): nobody runs the driver — no summary, no
#                      acceptance; the text names `agent-queue init` or `orca automations edit <id> --enabled`. A listing
#                      that was not read (Orca unreachable, its answer not ok or without a list) neither sets nor clears it
# A project without an issue labelled agent:autopilot gets none of them. A marker of an #E that lost its label is cleared.
# A project moved to the Orca plugin Agent Queue (plugin.queue «plugin» in the config of origin/<base>, read after a
# fetch; README.md, «Перевод проекта с кита») gets none of them: the plugin takes and follows its tasks itself, without
# the kit's automation and watchdog. Its check clears every condition and stops; a fetch or read that fails leaves the
# check to the conditions as before.
#
# A claim made between two checks (and finished before the next) still restarts the claimable countdown: claim writes
# <cache_dir>/last-claim.
# A failed GitHub read is never taken for an empty queue (agent-queue has-work: 0 work, 1 none, 2 failed): the queue
# conditions keep their state until GitHub answers again, and so do the autopilot conditions after a failed read of
# theirs (the listing, `agent-queue autopilot limits` or a value of its answer). While Orca is unreachable it has its
# own signal, and the claimable countdown waits for its return.
#
# State, the lock and the check log (watchdog.log, one line per check) live in WATCHDOG_STATE_DIR (default
# <cache_dir>/watchdog of the project). Other environment: WATCHDOG_AUTOMATION_NAME (default automation.name of the
# config), WATCHDOG_NOW (epoch seconds instead of the clock; for tests).
#
# Requires bash, git, gh (authenticated), jq, flock, timeout, notify-send; the Orca CLI for the Orca checks — the shim Orca
# puts into ~/.config/orca/linux-orca-cli-shim, never another `orca` (on Linux the system's one is GNOME's screen reader):
# without it Orca counts as unreachable.
set -euo pipefail
shopt -s inherit_errexit

[ -n "${AQ_RESOLVED:-}" ] || {
    echo "watchdog.sh runs through agent-queue watchdog <main checkout>: it reads the project's config." >&2
    exit 2
}
# The kit this script belongs to (the agent-queue next to it): its own location finds the kit, never the project.
KIT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd -P)"
QUEUE="$KIT/bin/agent-queue"
# The name of the driver's automation (aq_driver_name): the one place init, doctor and this script take it from.
# shellcheck source=lib/automation.sh
. "$KIT/lib/automation.sh"
PROJECT="$AQ_PROJECT"
REPO="$AQ_REPO"
MAIN_CHECKOUT="$AQ_MAIN"
STATE_DIR="${WATCHDOG_STATE_DIR:-$AQ_CACHE_DIR/watchdog}"
LOG_FILE="$STATE_DIR/watchdog.log"
AUTOMATION_NAME="${WATCHDOG_AUTOMATION_NAME:-$(jq -r .automation.name <<<"$AQ_RESOLVED")}"
NOW="${WATCHDOG_NOW:-$(date +%s)}"

LABEL_QUEUED=agent
LABEL_ACTIVE=agent:in-progress
LABEL_BLOCKED=agent:blocked
LABEL_MVP=agent:mvp
LABEL_AUTOPILOT=agent:autopilot
STALE_HOURS="${AGENT_QUEUE_STALE_HOURS:-3}"
# How long an MVP under the autopilot may go without a task in progress and without a merge.
AUTOPILOT_STALL_HOURS=6
STALE_WARN_SECONDS=$((STALE_HOURS * 3600 - 30 * 60))
# One threshold for every project: it covers an automation every 5 and every 10 minutes.
CLAIMABLE_MINUTES=20
GITHUB_FAILURES=3
LOG_MAX_BYTES=1048576

# PATH comes from agent-queue: the Orca CLI shim first (on a systemd user manager's PATH `orca` is the GNOME screen
# reader), ~/.local/bin (gh) appended.
export GH_NO_UPDATE_NOTIFIER=1 GH_PROMPT_DISABLED=1 NO_COLOR=1

log() {
    printf '%s %s\n' "$(date -d "@$NOW" '+%F %T%z')" "$*" >>"$LOG_FILE"
    printf '[watchdog] %s\n' "$*" >&2
}

# "2 ч 40 мин" / "16 мин" for a number of seconds.
duration() {
    local minutes=$(($1 / 60))
    if [ "$minutes" -ge 60 ]; then
        printf '%s ч %s мин\n' $((minutes / 60)) $((minutes % 60))
    else
        printf '%s мин\n' "$minutes"
    fi
}

# "#316, #318" for whitespace-separated issue numbers, "нет" for none.
numbers() {
    local out="" number
    for number in $1; do
        out="${out:+$out, }#$number"
    done
    printf '%s\n' "${out:-нет}"
}

# First error line of a captured stderr, at most 200 characters: gh's own message first, then agent-queue's ERROR
# line; agent-queue's notes and warnings ("[agent-queue] Issue #17 waits for #16.") are skipped.
error_line() {
    local line
    line="$({ grep -v -E '^[[:space:]]*$|^\[agent-queue\] ' "$1"; grep -E '^\[agent-queue\] ERROR: ' "$1"; } 2>/dev/null \
        | head -n1 | cut -c1-200 || true)"
    printf '%s\n' "${line:-без сообщения}"
}

notify() {
    notify-send --app-name="$PROJECT: очередь" --urgency=critical --icon=dialog-warning -- "$1" "$2"
}

# signal KEY HOLDS [TITLE BODY]: HOLDS is yes (notify once), no (clear) or unknown (keep the current state).
signal() {
    local key="$1" holds="$2" title="${3:-}" body="${4:-}" marker="$STATE_DIR/active/$1"
    case "$holds" in
        yes)
            [ ! -e "$marker" ] || return 0
            if notify "$title" "$body" 2>>"$LOG_FILE"; then
                printf '%s\t%s\n' "$NOW" "$title" >"$marker"
                log "уведомление $key: $title — $body"
            else
                log "ОШИБКА: notify-send не сработал для $key, повтор при следующей проверке"
            fi
            ;;
        no)
            [ -e "$marker" ] || return 0
            rm -f "$marker"
            log "снято $key"
            ;;
        unknown) ;;
    esac
}

ORCA_CLI="$HOME/.config/orca/linux-orca-cli-shim/orca"
ORCA_REACHABLE=no
check_orca() {
    local out
    if out="$(timeout 20 "$ORCA_CLI" status --json 2>/dev/null)" && jq -e '.result.runtime.reachable == true' >/dev/null 2>&1 <<<"$out"; then
        ORCA_REACHABLE=yes
    fi
}

# Queue state from GitHub. Only has-work's own answers count (0 work, 1 none): its exit 2 (a failed gh or jq),
# a timeout or any other code leave the queue unknown, and so does a failure of the reads after it.
QUEUE_KNOWN=no
HAS_WORK=unknown
IN_PROGRESS=""
ACTIVITY=""
GITHUB_ERROR=""
GH_OWNER=""
check_queue() {
    local err="$STATE_DIR/github.err" status=0 issues
    timeout 90 bash "$QUEUE" has-work >/dev/null 2>"$err" || status=$?
    case "$status" in
        0) HAS_WORK=yes ;;
        1) HAS_WORK=no ;;
    esac
    if [ "$HAS_WORK" = unknown ]; then
        GITHUB_ERROR="agent-queue has-work, код $status: $(error_line "$err")"
        return 0
    fi
    if ! GH_OWNER="$(timeout 30 gh api user --jq .login 2>"$err")" \
        || ! issues="$(timeout 30 gh issue list -R "$REPO" --state open --label "$LABEL_QUEUED" --author "$GH_OWNER" \
            --limit 1000 --json number,createdAt,author,comments,labels 2>"$err")"; then
        GITHUB_ERROR="gh: $(error_line "$err")"
        return 0
    fi
    # "<number>\t<seconds since the last comment by the issue author>" for every issue in progress, counted as
    # the queue's qstate counts activity (the author's comments or the issue creation).
    if ! ACTIVITY="$(jq -r --arg active "$LABEL_ACTIVE" --arg blocked "$LABEL_BLOCKED" --argjson now "$NOW" '
        .[] | [.labels[].name] as $names
        | select(($names | index($active)) and (($names | index($blocked)) | not))
        | .author.login as $author
        | ([.comments[]? | select(.author.login == $author) | .createdAt] + [.createdAt] | max | fromdateiso8601) as $active_at
        | "\(.number)\t\($now - $active_at)"' <<<"$issues" 2>"$err")"; then
        GITHUB_ERROR="непонятный ответ gh issue list: $(error_line "$err")"
        return 0
    fi
    IN_PROGRESS="$(cut -f1 <<<"$ACTIVITY" | sed '/^$/d' | sort -n)"
    QUEUE_KNOWN=yes
}

# The MVP issues of the autopilot: every issue of the owner with agent:mvp and agent:autopilot, open or closed, as lines
# "<number>\t<OPEN|CLOSED>\t<blocked: yes|no>\t<title>" in AUTOPILOT_MVPS, their numbers in AUTOPILOT_NUMBERS. A failed
# read leaves AUTOPILOT_KNOWN no: the autopilot conditions keep their state.
AUTOPILOT_KNOWN=no
AUTOPILOT_MVPS=""
AUTOPILOT_NUMBERS=""
check_autopilot() {
    local err="$STATE_DIR/autopilot.err" list line
    local -a mvps
    if { [ -n "$GH_OWNER" ] || GH_OWNER="$(timeout 30 gh api user --jq .login 2>"$err")"; } \
        && list="$(timeout 30 gh issue list -R "$REPO" --state all --label "$LABEL_AUTOPILOT" --author "$GH_OWNER" \
            --limit 100 --json number,title,state,labels 2>"$err")" \
        && AUTOPILOT_MVPS="$(jq -r --arg mvp "$LABEL_MVP" --arg autopilot "$LABEL_AUTOPILOT" --arg blocked "$LABEL_BLOCKED" '
            .[] | [.labels[].name] as $names | select(($names | index($mvp)) and ($names | index($autopilot)))
            | "\(.number)\t\(.state)\t\(if $names | index($blocked) then "yes" else "no" end)\t\(.title | gsub("[\t\n\r]"; " "))"' \
            <<<"$list" 2>"$err")"; then
        AUTOPILOT_KNOWN=yes
        mapfile -t mvps <<<"$AUTOPILOT_MVPS"
        for line in "${mvps[@]}"; do
            [ -z "$line" ] || AUTOPILOT_NUMBERS="$AUTOPILOT_NUMBERS ${line%%$'\t'*}"
        done
    else
        log "ОШИБКА: задачи «MVP» автопилота не прочитаны: $(error_line "$err")"
    fi
}

# The latest run of the automation by time, whatever the order of the page, as {number, status, problem, detail}.
# `problem` is null for a normal run — one that started or is about to, a missed tick, a precheck that answered
# "no work" (exit 1) — and otherwise {kind, text}: kind "precheck" for a precheck that failed (exit 2: agent-queue
# could not read the queue; another code: it crashed; a timeout or an error starting it), "run" for anything else
# (skipped_unavailable, dispatch_failed, skipped_needs_interactive_auth, a status this script does not know).
# `detail` is the run's error and the first error line of the precheck's stderr.
LATEST_RUN_JQ='
def problem:
    if .status == "skipped_precheck" then
        (if .precheckResult.exitCode == 1 and .precheckResult.timedOut != true and .precheckResult.error == null then null
         else {kind: "precheck", text: "\(.status) (код precheck \(.precheckResult.exitCode // "—")\(if .precheckResult.timedOut == true then ", тайм-аут" else "" end))"} end)
    elif (.status | IN("pending", "dispatching", "dispatched", "completed", "skipped_missed")) then null
    else {kind: "run", text: .status} end;
def detail:
    [(.error // empty),
        ((.precheckResult.stderr // "") | split("\n")
            | map(select(test("^\\s*$|^\\[agent-queue\\] ") | not)) + map(select(startswith("[agent-queue] ERROR: ")))
            | first // empty | .[0:200])]
    | map(sub("\\.+$"; "")) | join(": ");
(.result.runs // []) | sort_by(.createdAt, .runNumber) | last // empty
| {number: .runNumber, status, problem: problem, detail: detail}
'

AUTOMATION_ID=""
AUTOMATION_HOLDS=unknown
AUTOMATION_TITLE=""
AUTOMATION_BODY=""
AUTOMATION_SUMMARY="?"
# The driver's automation of the autopilot in the same listing: DRIVER_STATE enabled, disabled (DRIVER_ID its id) or
# missing — unknown while the listing is not read.
DRIVER_NAME="$(aq_driver_name "$PROJECT")"
DRIVER_STATE=unknown
DRIVER_ID=""
check_automation() {
    local list runs latest kind run repair driver
    [ "$ORCA_REACHABLE" = yes ] || return 0
    if ! list="$(timeout 20 "$ORCA_CLI" automations list --json 2>/dev/null)" || ! jq -e '.ok == true' >/dev/null 2>&1 <<<"$list"; then
        log "ОШИБКА: orca automations list не ответил"
        return 0
    fi
    # As doctor reads it: a listing with its list, the first automation of the name, enabled only when Orca says so.
    if driver="$(jq -r --arg name "$DRIVER_NAME" '.result.automations | if type != "array" then error("no list")
        else [.[] | select(.name == $name)] | first | if . == null then "missing"
            elif .enabled == true then "enabled" else "disabled\t\(.id // "")" end end' <<<"$list" 2>/dev/null)"; then
        DRIVER_STATE="${driver%%$'\t'*}"
        [ "$DRIVER_STATE" != disabled ] || DRIVER_ID="${driver#*$'\t'}"
    else
        log "ОШИБКА: в ответе orca automations list нет списка автоматизаций — автоматизация драйвера не прочитана"
    fi
    AUTOMATION_ID="$(jq -r --arg name "$AUTOMATION_NAME" \
        '[(.result.automations // [])[] | select(.name == $name)] | first | .id // empty' <<<"$list")"
    if [ -z "$AUTOMATION_ID" ]; then
        AUTOMATION_SUMMARY="не найдена"
        AUTOMATION_HOLDS=yes
        AUTOMATION_TITLE="Автоматизация очереди не найдена"
        AUTOMATION_BODY="В orca automations list нет «$AUTOMATION_NAME»: координаторы не запускаются. Её создаёт agent-queue init (повторите его в основном чекауте), проверка — agent-queue doctor."
        return 0
    fi
    if ! runs="$(timeout 20 "$ORCA_CLI" automations runs --id "$AUTOMATION_ID" --limit 10 --json 2>/dev/null)" \
        || ! jq -e '.ok == true' >/dev/null 2>&1 <<<"$runs"; then
        log "ОШИБКА: orca automations runs --id $AUTOMATION_ID не ответил"
        return 0
    fi
    latest="$(jq -c "$LATEST_RUN_JQ" <<<"$runs")"
    if [ -z "$latest" ]; then
        AUTOMATION_SUMMARY="запусков нет"
        AUTOMATION_HOLDS=no
        return 0
    fi
    kind="$(jq -r '.problem.kind // "none"' <<<"$latest")"
    run="$(jq -r '"№\(.number): \(.problem.text)\(if .detail != "" then " — \(.detail)" else "" end)"' <<<"$latest")"
    AUTOMATION_SUMMARY="$(jq -r '"№\(.number) \(.problem.text // .status)"' <<<"$latest")"
    repair="Подробности: orca automations runs --id $AUTOMATION_ID --json. Если Orca заново подключила проект: orca automations edit $AUTOMATION_ID --workspace path:$MAIN_CHECKOUT --workspace-mode existing --json"
    case "$kind" in
        none)
            AUTOMATION_HOLDS=no
            ;;
        precheck)
            AUTOMATION_HOLDS=yes
            AUTOMATION_TITLE="Автоматизация очереди: precheck падает"
            AUTOMATION_BODY="Последний запуск $run. Код 2 — agent-queue has-work не смог прочитать очередь (обычно GitHub: проверьте gh auth status; разовый сбой снимется следующим запуском), другой код или тайм-аут — сбой самого precheck (127 — нет команды agent-queue: agent-queue install). Проверка: agent-queue doctor. $repair"
            ;;
        *)
            AUTOMATION_HOLDS=yes
            AUTOMATION_TITLE="Автоматизация очереди не запускает координаторов"
            AUTOMATION_BODY="Последний запуск $run. $repair"
            ;;
    esac
}

# claimable: has-work has answered yes for CLAIMABLE_MINUTES, with no new claim (a number that became in
# progress since the previous check) and with Orca reachable all that time: the countdown starts again at the
# first check after a claim or after Orca's return.
evaluate_claimable() {
    local since_file="$STATE_DIR/claimable-since" snapshot="$STATE_DIR/in-progress" claimed="" number since
    [ "$QUEUE_KNOWN" = yes ] || return 0
    if [ -f "$snapshot" ]; then
        for number in $IN_PROGRESS; do
            grep -qx "$number" "$snapshot" || claimed="$claimed $number"
        done
    fi
    printf '%s\n' "$IN_PROGRESS" >"$snapshot"
    if [ "$HAS_WORK" != yes ] || [ "$ORCA_REACHABLE" != yes ]; then
        rm -f "$since_file"
        signal claimable no
        return 0
    fi
    # A claim recorded by claim itself after the countdown started counts too, though its issue may be gone already.
    local recorded=no last
    last="$(cat "$AQ_CACHE_DIR/last-claim" 2>/dev/null || echo 0)"
    if [ -f "$since_file" ] && [[ "$last" =~ ^[0-9]+$ ]] && [ "$last" -gt "$(cat "$since_file")" ]; then recorded=yes; fi
    if [ ! -f "$since_file" ] || [ -n "$claimed" ] || [ "$recorded" = yes ]; then
        [ -z "$claimed" ] || log "с прошлой проверки взяты в работу: $(numbers "$claimed") — отсчёт доступной задачи заново"
        [ "$recorded" = no ] || log "claim взял задачу после начала отсчёта (last-claim) — отсчёт доступной задачи заново"
        printf '%s\n' "$NOW" >"$since_file"
    fi
    since="$(cat "$since_file")"
    if [ $((NOW - since)) -ge $((CLAIMABLE_MINUTES * 60)) ]; then
        signal claimable yes "Очередь стоит: задачу никто не берёт" \
            "В очереди $PROJECT есть доступная задача уже $(duration $((NOW - since))), и за это время ни одну задачу не взяли в работу: автоматизация не запускает координаторов или они падают до claim. Проверьте: agent-queue doctor; agent-queue list; orca automations runs --id ${AUTOMATION_ID:-<id>} --json"
    else
        signal claimable no
    fi
}

evaluate_orca() {
    if [ "$ORCA_REACHABLE" = yes ]; then
        signal orca-unreachable no
    elif [ "$QUEUE_KNOWN" != yes ]; then
        signal orca-unreachable unknown
    elif [ "$HAS_WORK" = yes ] || [ -n "$IN_PROGRESS" ]; then
        signal orca-unreachable yes "Orca недоступна, а в очереди есть работа" \
            "orca status: runtime.reachable не true. Доступная задача: $([ "$HAS_WORK" = yes ] && echo есть || echo нет); в работе: $(numbers "$IN_PROGRESS"). Запустите Orca: без неё координаторы не стартуют и не продолжают задачи."
    else
        signal orca-unreachable no
    fi
}

evaluate_stale() {
    local number age marker held=" "
    [ "$QUEUE_KNOWN" = yes ] || return 0
    while IFS=$'\t' read -r number age; do
        [ -n "$number" ] && [ "$age" -ge "$STALE_WARN_SECONDS" ] || continue
        held="$held$number "
        if [ "$age" -ge $((STALE_HOURS * 3600)) ]; then
            signal "stale-$number" yes "Задачу #$number перехватит другой координатор" \
                "Координатор задачи #$number молчит $(duration "$age"): порог перехвата ${STALE_HOURS} ч пройден, следующий запуск автоматизации заберёт задачу. Проверьте его терминал в Orca."
        else
            signal "stale-$number" yes "Задачу #$number скоро перехватят" \
                "Координатор задачи #$number молчит $(duration "$age"); через $(duration $((STALE_HOURS * 3600 - age))) (порог ${STALE_HOURS} ч) задачу заберёт другой координатор. Проверьте его терминал в Orca."
        fi
    done <<<"$ACTIVITY"
    for marker in "$STATE_DIR"/active/stale-*; do
        [ -e "$marker" ] || continue
        number="${marker##*/stale-}"
        [[ "$held" == *" $number "* ]] || signal "stale-$number" no
    done
}

# sync-open: agent-queue sync-open says abandoned for CLAIMABLE_MINUTES (by the record file's age); exit 3 (none)
# clears it; anything else — an error, a broken record — leaves it as it is.
evaluate_sync() {
    local out status=0 age
    out="$(timeout 30 bash "$QUEUE" sync-open 2>/dev/null)" || status=$?
    case "$status" in
        3)
            signal sync-open no
            return 0
            ;;
        0) ;;
        *)
            signal sync-open unknown
            return 0
            ;;
    esac
    if [ "$(jq -r .abandoned <<<"$out" 2>/dev/null)" != true ]; then
        signal sync-open no
        return 0
    fi
    age=$((NOW - $(stat -c %Y "$AQ_CACHE_DIR/last-sync.json" 2>/dev/null || echo "$NOW")))
    if [ "$age" -ge $((CLAIMABLE_MINUTES * 60)) ]; then
        signal sync-open yes "Обновление основного чекаута не завершено" \
            "В $PROJECT открыто обновление основного чекаута до $(jq -r '.record.target[0:12]' <<<"$out") уже $(duration "$age"), и его никто не ведёт: координатор умер на шагах после влития. Автоматизация запустит координатора, навык доведёт обновление до захвата задачи; если этого нет — agent-queue sync-open и agent-queue doctor."
    else
        signal sync-open no
    fi
}

# The values of the two conditions of an open MVP issue, over the answer of `agent-queue autopilot limits <E>`, one per
# line and never empty («-» for none): the tasks in progress; since when nothing was merged (seconds since the epoch:
# the last merge of a task — last_merged, within the last 24 hours — or the creation of #E when there was none); which
# of the two it is («merge», «created»); whether the limits block is read («yes», «no»); what of per_day and total is
# reached, as the text of the notification; why the block is not read. A value missing or of another type is an error.
AUTOPILOT_FIELDS_JQ='
def count: if type == "number" and . >= 0 and . == floor then tostring else error("not a count: \(tojson)") end;
def epoch: if type == "string" then fromdateiso8601 | count else error("not a time: \(tojson)") end;
def text: if . == "" then "-" else gsub("[\r\n\t]"; " ") end;
(.counts.in_progress | count),
(if .last_merged != null then (.last_merged | epoch), "merge" else (.created_at | epoch), "created" end),
(if .limits == null then "no" else "yes" end),
(if .limits == null then "-"
 else [(if .reached | index("per_day") then "взято за сутки \(.counts.per_day | count) задач из \(.limits.per_day): новые задачи MVP не берутся, пока окно 24 ч не освободит место" else empty end),
       (if .reached | index("total") then "всего задач MVP \(.counts.total | count) из \(.limits.total): новые задачи в MVP не ставятся (enqueue-plan отказывает)" else empty end)]
      | join("; ") | text end),
(.problem // "" | text)'

# autopilot_unread <E> <what failed>: a read of the counts of the open #E failed — logged, and both of its conditions
# keep their state.
autopilot_unread() {
    log "ОШИБКА: пределы MVP #$1 не прочитаны ($2)"
    signal "autopilot-stalled-$1" unknown
    signal "autopilot-limit-$1" unknown
}

# autopilot-driver-<E> of the MVP issue #E <state> «<title>»: an open #E — blocked or not — needs the driver's automation
# enabled; a closed one clears it, a listing that was not read keeps it.
evaluate_driver() {
    local number="$1" state="$2" title="$3" key="autopilot-driver-$1"
    if [ "$state" != OPEN ]; then
        signal "$key" no
        return 0
    fi
    case "$DRIVER_STATE" in
        enabled) signal "$key" no ;;
        missing)
            signal "$key" yes "MVP #$number: нет автоматизации драйвера" \
                "У задачи «MVP» #$number «$title» стоит agent:autopilot, а автоматизации «$DRIVER_NAME» в orca automations list нет: драйвер автопилота никто не запускает — ни сводок, ни приёмки. Создать: agent-queue init в основном чекауте $MAIN_CHECKOUT (он создаёт только недостающее); проверка — agent-queue doctor."
            ;;
        disabled)
            signal "$key" yes "MVP #$number: автоматизация драйвера выключена" \
                "У задачи «MVP» #$number «$title» стоит agent:autopilot, а автоматизация «$DRIVER_NAME» выключена: драйвер автопилота не запускается — ни сводок, ни приёмки. Включить: orca automations edit ${DRIVER_ID:-<id>} --enabled --json (agent-queue init выключенную не включает); проверка — agent-queue doctor."
            ;;
        *) signal "$key" unknown ;;
    esac
}

# autopilot-stalled-<E>, autopilot-limit-<E>, autopilot-done-<E> and autopilot-driver-<E> for every MVP issue of the
# autopilot. The counts of an open one come from `agent-queue autopilot limits <E>`: the answer and every value of the
# two conditions are read first, each with its status checked, and only then signalled — any failed read keeps the state
# of both.
evaluate_autopilot() {
    local err="$STATE_DIR/autopilot.err" line number state blocked title out fields status what held=" " marker age
    local in_progress since since_kind limits_read limit_text problem
    local -a mvps values
    [ "$AUTOPILOT_KNOWN" = yes ] || return 0
    mapfile -t mvps <<<"$AUTOPILOT_MVPS"
    for line in "${mvps[@]}"; do
        [ -n "$line" ] || continue
        IFS=$'\t' read -r number state blocked title <<<"$line"
        held="$held$number "
        evaluate_driver "$number" "$state" "$title"
        if [ "$state" != OPEN ] || [ "$blocked" = yes ]; then
            if [ "$state" != OPEN ]; then what="закрыта"; else what="заблокирована (agent:blocked)"; fi
            signal "autopilot-done-$number" yes "MVP #$number: автопилот остановлен" \
                "Задача «MVP» #$number «$title» $what, а метка agent:autopilot на ней стоит: задачи MVP больше не идут под автопилотом. Посмотрите последние комментарии #$number: «🤖 Первый сценарий готов» — посмотрите стенд и скриншоты и ответьте в сессии Claude проекта («ок» — agent-queue autopilot resume $number; правки — задачами этого MVP); «🤖 MVP готов к вашей приёмке» — посмотрите стенд и примите MVP (agent-queue autopilot accept $number) или напишите замечания; продолжить — открыть задачу и снять agent:blocked, закончить — снять agent:autopilot."
            signal "autopilot-stalled-$number" no
            signal "autopilot-limit-$number" no
            continue
        fi
        signal "autopilot-done-$number" no
        status=0
        out="$(timeout 90 bash "$QUEUE" autopilot limits "$number" 2>"$err" </dev/null)" || status=$?
        if [ "$status" -ne 0 ]; then
            autopilot_unread "$number" "agent-queue autopilot limits $number, код $status: $(error_line "$err")"
            continue
        fi
        fields="$(jq -r "$AUTOPILOT_FIELDS_JQ" <<<"$out" 2>"$err")" || status=$?
        mapfile -t values <<<"$fields"
        if [ "$status" -ne 0 ] || [ "${#values[@]}" -ne 6 ]; then
            autopilot_unread "$number" "ответ agent-queue autopilot limits $number не разобран, jq код $status: $(error_line "$err")"
            continue
        fi
        in_progress="${values[0]}" since="${values[1]}" since_kind="${values[2]}" limits_read="${values[3]}"
        limit_text="${values[4]}" problem="${values[5]}"
        age=$((NOW - since))

        if [ "$in_progress" -eq 0 ] && [ "$age" -ge $((AUTOPILOT_STALL_HOURS * 3600)) ]; then
            if [ "$since_kind" = merge ]; then
                what="ни одной задачи в работе, а последний мерж задачи MVP был $(duration "$age") назад"
            elif [ "$age" -lt 86400 ]; then
                what="ни одной задачи в работе и ни одного мержа задачи MVP за $(duration "$age") с создания задачи «MVP»"
            else
                what="ни одной задачи в работе и ни одного мержа задачи MVP за последние сутки"
            fi
            signal "autopilot-stalled-$number" yes "MVP #$number: автопилот стоит" \
                "У MVP #$number «$title» $what (закрытие задачи без мержа не в счёт). Проверьте: agent-queue list (held:, agent:blocked, waits:), agent-queue autopilot limits $number, автоматизации очереди и драйвера."
        else
            signal "autopilot-stalled-$number" no
        fi
        if [ "$limits_read" != yes ]; then
            log "пределы MVP #$number не прочитаны: $problem"
            signal "autopilot-limit-$number" unknown
        elif [ "$limit_text" != - ]; then
            signal "autopilot-limit-$number" yes "MVP #$number: достигнут предел автопилота" \
                "$limit_text. MVP #$number «$title». Поднять предел — число в блоке «Пределы автопилота» задачи #$number; подробно — agent-queue autopilot limits $number."
        else
            signal "autopilot-limit-$number" no
        fi
    done
    for marker in "$STATE_DIR"/active/autopilot-*; do
        [ -e "$marker" ] || continue
        number="${marker##*-}"
        [[ "$held" == *" $number "* ]] || signal "${marker##*/}" no
    done
}

evaluate_github() {
    local counter="$STATE_DIR/github-failures" failures
    if [ "$QUEUE_KNOWN" = yes ]; then
        rm -f "$counter"
        signal github no
        return 0
    fi
    failures=$(($(cat "$counter" 2>/dev/null || echo 0) + 1))
    printf '%s\n' "$failures" >"$counter"
    log "ОШИБКА: очередь не прочитана из GitHub ($failures подряд), её состояние неизвестно: $GITHUB_ERROR"
    if [ "$failures" -ge "$GITHUB_FAILURES" ]; then
        signal github yes "Сторож не видит очередь: GitHub не отвечает" \
            "Очередь не удаётся прочитать из GitHub, проверок подряд: $failures ($GITHUB_ERROR). Состояние очереди неизвестно. Проверьте: gh auth status"
    fi
}

# Whether the project moved to the Orca plugin: the config of origin/<base> after a fetch says plugin.queue «plugin».
# A fetch or read that fails is «no»: the watchdog then checks as before.
moved_to_plugin() {
    local base config
    base="$(jq -r .base_branch <<<"$AQ_RESOLVED")" || return 1
    timeout 60 git fetch --quiet origin "+refs/heads/$base:refs/remotes/origin/$base" 2>/dev/null || return 1
    config="$(git show "refs/remotes/origin/$base:.agent-queue/config.json" 2>/dev/null)" || return 1
    jq -e '(.plugin | type) == "object" and .plugin.queue == "plugin"' >/dev/null 2>&1 <<<"$config"
}

main() {
    local marker
    mkdir -p "$STATE_DIR/active"
    exec 9>"$STATE_DIR/watchdog.lock"
    if ! flock -n 9; then
        log "предыдущая проверка ещё идёт, пропуск"
        return 0
    fi
    if [ -f "$LOG_FILE" ] && [ "$(stat -c %s "$LOG_FILE")" -gt "$LOG_MAX_BYTES" ]; then
        mv -f "$LOG_FILE" "$LOG_FILE.1"
    fi
    # agent-queue finds the project from the working directory.
    cd "$MAIN_CHECKOUT"

    if moved_to_plugin; then
        log "проект переведён на плагин Orca Agent Queue (plugin.queue «plugin» в конфиге origin): задачи ведёт плагин, сторож молчит"
        for marker in "$STATE_DIR"/active/*; do
            [ ! -e "$marker" ] || signal "${marker##*/}" no
        done
        return 0
    fi

    check_orca
    check_queue
    check_automation
    check_autopilot
    log "проверка: orca=$([ "$ORCA_REACHABLE" = yes ] && echo доступна || echo недоступна)" \
        "доступная задача=$(case "$HAS_WORK$QUEUE_KNOWN" in yesyes) echo есть ;; noyes) echo нет ;; *) echo '?' ;; esac)" \
        "в работе=$([ "$QUEUE_KNOWN" = yes ] && numbers "$IN_PROGRESS" || echo '?')" \
        "автоматизация=$AUTOMATION_SUMMARY" \
        "автопилот=$([ "$AUTOPILOT_KNOWN" = yes ] && numbers "$AUTOPILOT_NUMBERS" || echo '?')"

    evaluate_github
    evaluate_claimable
    evaluate_orca
    signal automation "$AUTOMATION_HOLDS" "$AUTOMATION_TITLE" "$AUTOMATION_BODY"
    evaluate_stale
    evaluate_sync
    evaluate_autopilot
}

main "$@"
