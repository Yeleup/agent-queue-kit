#!/usr/bin/env bash
# Check of `agent-queue <command> -h|--help`: every command of the dispatch prints its own help on stdout, exits 0 and
# does nothing else — no gh, git, flock, orca (the Orca CLI shim in ~/.config/orca/linux-orca-cli-shim, which the kit
# runs, or one on PATH), systemctl, notify-send, docker or codex call, no lock, link, label, config or cache file — with
# -h or --help in any position, in a project and outside any git checkout; the help of enqueue says
# how a dependency is given, the help of enqueue-plan its options, the fields of a plan and its exit codes, the help of
# install both skills it links, of autopilot its subcommands (limits too) and the comments they write, of list and claim
# the holds of the limits of an MVP, of enqueue-plan the limit total, of review-doc each of its
# options (--dir too) and Orca's browser it views mock-ups in (no npx, python3 or headless browser any more), of
# review-app its options, the stand, Orca's browser and its codes, of autopilot the subcommands of the acceptance, the
# check of the driver's automation (automation --check) and the stand check of the start skill (stand check|save), of
# self-check the points, the picture in force, the simple format of the sections (30.11.2026) and its section of the
# PR body, of merge the self-check instead of a
# review file, of doctor and update-automations the update of an automation that keeps its switch (#54); no help and
# not `agent-queue help` names the commands, steps and label of the code review and the split removed by #55
# (review-check is an unknown command now, part_of a refused field of a plan); the help of
# each queue command names its synopsis from the header of lib/queue.sh word for word,
# so the two cannot drift apart silently; only an argument equal to -h or --help counts (a title such as --help-me and a
# body on stdin stay what they are). A help that cannot be printed — no lib/help.sh, no help for the command in it, a
# print that fails (with status 3 as well) — is an error, exit 1 (2 for has-work), never the command itself; help and an
# unknown command keep their answers.
#
#   bash tests/help-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" FAKE="$T/fake" AGENT_QUEUE_PROJECTS="$T/home/.config/agent-queue-kit/projects"
mkdir -p "$HOME" "$T/bin" "$FAKE" "$T/elsewhere"

# --- fakes: every call is logged to $FAKE/calls ----------------------------------------------------------------------
cat >"$T/bin/gh" <<'EOF'
#!/usr/bin/env bash
# Fake gh: no labels yet; issue create keeps its title and body in $FAKE/created-title and $FAKE/created-body.
set -euo pipefail
printf 'gh %s\n' "$*" >>"$FAKE/calls"
args=() repo="" title="" body=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        -R) repo="$2"; shift 2 ;;
        --title) title="$2"; shift 2 ;;
        --body-file) body="$2"; shift 2 ;;
        --jq | --json | --search | --label | --color | --description) shift 2 ;;
        *) args+=("$1"); shift ;;
    esac
done
case "${args[0]:-} ${args[1]:-}" in
    "api user") echo owner ;;
    "label list" | "label create") ;;
    "issue create")
        printf '%s\n' "$title" >"$FAKE/created-title"
        cp "$body" "$FAKE/created-body"
        echo "https://github.com/$repo/issues/7" ;;
    *) echo "fake gh: unexpected ${args[*]}" >&2; exit 99 ;;
esac
EOF
for tool in orca systemctl notify-send docker codex; do
    printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >>"$FAKE/calls"\n' "$tool" >"$T/bin/$tool"
done
# The Orca CLI the kit runs (lib/setup.sh, the watchdog) is the shim Orca puts into ~/.config/orca/linux-orca-cli-shim,
# never an `orca` on PATH: the same logging fake there, so that a help running Orca is seen too.
SHIM="$HOME/.config/orca/linux-orca-cli-shim/orca"
mkdir -p "$(dirname "$SHIM")"
cp "$T/bin/orca" "$SHIM"
chmod +x "$T/bin"/* "$SHIM"
export PATH="$T/bin:$PATH"

# --- the world: a project, the kit's own queue in the projects file, an activated kit, a repository without a config --
config() {
    jq -n --arg p "$1" --arg r "$2" '{version: 1, project: $p, repo: $r, tests: {full: "make test"}, data_rule: "No real data.",
        automation: {name: "\($p): очередь агентов", trigger: "*/5 * * * *"}}'
}
S="$T/shop"
new_project "$S" "$(config shop acme/shop)"
KQ="$T/agent-queue-kit"
new_project "$KQ" "$(config agent-queue-kit acme/agent-queue-kit)"
mkdir -p "$(dirname "$AGENT_QUEUE_PROJECTS")" "$HOME/.local/share/agent-queue-kit"
printf '%s\n' "$KQ" >"$AGENT_QUEUE_PROJECTS"
# What install would link and copy if it ran: the kit under test as the activated version.
ln -s "$KIT_ROOT" "$HOME/.local/share/agent-queue-kit/current"
FRESH="$T/fresh"
new_project "$FRESH" ""
printf 'Тело задачи\n' >"$T/body.md"
printf '{}\n' >"$T/review.json"
SHA=0123456789abcdef0123456789abcdef01234567
# Kit copies whose help cannot be printed: one without lib/help.sh, one whose lib/help.sh knows list only (an older or
# broken copy).
for copy in no-help old-help; do
    mkdir -p "$T/$copy"
    cp -r "$KIT_ROOT/bin" "$KIT_ROOT/lib" "$T/$copy/"
done
rm "$T/no-help/lib/help.sh"
cat >"$T/old-help/lib/help.sh" <<'EOF'
# shellcheck shell=bash
aq_help() {
    case "$1" in
        list) echo "agent-queue list" ;;
        *) return 3 ;;
    esac
}
EOF

# Spies, first in PATH from here on: git and flock log the call to $FAKE/calls and run the real one.
mkdir -p "$T/spy"
for tool in git flock; do
    printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >>"$FAKE/calls"\nexec %q "$@"\n' "$tool" "$(command -v "$tool")" >"$T/spy/$tool"
done
chmod +x "$T/spy"/*
export PATH="$T/spy:$PATH"

# Every command of bin/agent-queue: the patterns of its dispatch (`case "$COMMAND" in` at the top level), help aside; the
# queue commands as tests/skill-check.sh reads them.
mapfile -t QUEUE_COMMANDS < <(sed -n '/^    setup-labels | enqueue/,/)$/p' "$AQ" | tr -d '|\\)' | tr -s ' \n' '\n' | sed '/^$/d')
mapfile -t COMMANDS < <(sed -n '/^case "\$COMMAND" in$/,/^esac$/p' "$AQ" | sed -z 's/\\\n */ /g' \
    | sed -nE 's/^    ([^ ][^)]*)\).*$/\1/p' | tr '|' '\n' | tr -d " '" | sed '/^$/d' | grep -vxE 'help|-h|--help|\*')
missing=""
for cmd in "${QUEUE_COMMANDS[@]}" watchdog install init update-automations doctor rules review-doc review-app config version; do
    contains " ${COMMANDS[*]} " " $cmd " || missing+=" $cmd"
done
check "the commands of bin/agent-queue are read (${#QUEUE_COMMANDS[@]} of the queue, ${#COMMANDS[@]} in all)${missing:+, missing:$missing}" \
    eval '[ "${#QUEUE_COMMANDS[@]}" -ge 16 ] && [ -z "$missing" ]'

# The state of the whole world: paths, types, sizes and times of every file under $T (the clones' git dirs, the cache,
# HOME with its links and the projects file, the kit copies, the call log).
snapshot() { find "$T" -printf '%p %y %s %T@\n' | sort; }
BEFORE="$(snapshot)"

# untouched <what>: since the last untouched, no call of a fake or a spy, and nothing created or changed under $T.
untouched() {
    local changed
    check "$1: no gh, git, flock, orca, systemctl, notify-send, docker or codex call$( [ ! -f "$FAKE/calls" ] || printf ': %s' "$(head -n 1 "$FAKE/calls")")" \
        [ ! -e "$FAKE/calls" ]
    changed="$(diff <(printf '%s\n' "$BEFORE") <(snapshot) | grep '^[<>]' | head -n 3 || true)"
    check "$1: nothing created or changed anywhere: no lock, link, label, config or cache file${changed:+: ${changed//$'\n'/; }}" [ -z "$changed" ]
    rm -f "$FAKE/calls"
    BEFORE="$(snapshot)"
}

# help_fails <kit> <cat> <args...>: <args> to the bin/agent-queue of <kit>, with cat replaced by the exported shell
# function <cat> unless it is empty: a help that cannot be printed is an error naming lib/help.sh — exit 1, 2 for
# has-work — and nothing on stdout.
help_fails() {
    local kit="$1" broken_cat="$2" want=1 name out err
    shift 2
    [ "$1" != has-work ] || want=2
    [ "$1" != autopilot ] || [ "${2:-}" != has-work ] || want=2
    name="${kit#"$T"/}"
    [ "$kit" != "$KIT_ROOT" ] || name=kit
    out="$(mktemp)"
    err="$(mktemp)"
    CODE=0
    env ${broken_cat:+"BASH_FUNC_cat%%=$broken_cat"} bash "$kit/bin/agent-queue" "$@" >"$out" 2>"$err" </dev/null || CODE=$?
    OUT="$(cat "$out")"
    ERR="$(cat "$err")"
    rm -f "$out" "$err"
    check "$* ($name${broken_cat:+, cat $broken_cat}): exit $want, an error naming lib/help.sh, nothing on stdout (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
        eval '[ "$CODE" = "$want" ] && [ -z "$OUT" ] && contains "$ERR" lib/help.sh'
}

echo "# <command> --help in the project: exit 0, the help on stdout, nothing on stderr"
cd "$S"
declare -A HELP
for cmd in "${COMMANDS[@]}"; do
    run_aq "$cmd" --help
    HELP[$cmd]="$OUT"
    check "$cmd --help: exit 0, the help of $cmd on stdout, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
        eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [[ "$(head -n 1 <<<"$OUT")" == "agent-queue $cmd"* ]] && [ "$(wc -l <<<"$OUT")" -ge 3 ]'
done

# help_is <command> <args...>: the run prints exactly the help of <command> (as <command> --help in the project did).
help_is() {
    local cmd="$1"
    shift
    run_aq "$@"
    check "$* (in ${PWD/#"$T"/T}): exit 0, the help of $cmd, nothing on stderr (exit $CODE${ERR:+, stderr: $(head -n 1 <<<"$ERR")})" \
        eval '[ "$CODE" = 0 ] && [ -z "$ERR" ] && [ -n "$OUT" ] && [ "$OUT" = "${HELP[$cmd]}" ]'
}

echo "# -h, and -h or --help after other arguments"
for cmd in "${COMMANDS[@]}"; do
    help_is "$cmd" "$cmd" -h
done
help_is enqueue enqueue --kit --help
help_is enqueue enqueue --kit -h
help_is enqueue enqueue "Заголовок" --help
help_is enqueue enqueue "Заголовок" "$T/body.md" -h
help_is enqueue enqueue --kit "Заголовок" "$T/body.md" --help
help_is enqueue-plan enqueue-plan "$T/body.md" --help
help_is enqueue-plan enqueue-plan --mvp 5 "$T/body.md" -h
help_is enqueue-plan enqueue-plan --autopilot --help "$T/body.md"
help_is list list --kit --help
help_is claim claim someone --help
help_is claim claim someone 5 -h
help_is owner owner 5 --help
help_is salvage salvage 5 -h
help_is block block 5 --help
help_is block block 5 - -h
help_is release release 5 --help
help_is merge-lock merge-lock acquire --help
help_is merge-lock merge-lock acquire someone --help
help_is merge-lock merge-lock acquire someone 60 -h
help_is merge-lock merge-lock release someone --help
help_is test-result test-result "$SHA" -h
help_is self-check self-check 5 --help
help_is self-check self-check 5 "$T/body.md" -h
help_is merge merge someone 5 "$SHA" "$T/self-check.json" "$T/body.md" --help
help_is sync-main sync-main someone --help
help_is after-merge-done after-merge-done someone "$SHA" --failed 1 --help
help_is doctor doctor --all --help
help_is rules rules --check --help
help_is watchdog watchdog "$S" --help
help_is review-doc review-doc --request "$T/body.md" "$T/body.md" --help
help_is review-doc review-doc "$T/body.md" "$T/review.json" -h
help_is review-doc review-doc --timeout 5 --help
help_is review-doc review-doc --pages "$T/elsewhere" --request "$T/body.md" -h
help_is review-app review-app --request "$T/body.md" "$T/elsewhere" --help
help_is review-app review-app "$T/elsewhere" --wait 5 -h
help_is config config tests.full --help
help_is autopilot autopilot task 5 --help
help_is autopilot autopilot decide 5 package "$T/body.md" -h
help_is autopilot autopilot defer 5 30 -h
help_is autopilot autopilot limits 5 --help
help_is autopilot autopilot has-work --help
help_is autopilot autopilot state 5 -h
help_is autopilot autopilot lease acquire someone 5 --help
help_is autopilot autopilot step start someone 5 сводка -h
help_is autopilot autopilot summary 5 --help
help_is autopilot autopilot block 5 - -h
help_is autopilot autopilot automation --help
help_is autopilot autopilot automation --check -h
help_is autopilot autopilot worktree 5 --remove --help
help_is autopilot autopilot stand check "$T/body.md" --wait 5 --help
help_is autopilot autopilot stand save "$T/body.md" -h
help_is autopilot autopilot acceptance 5 fixes - -h
help_is autopilot autopilot accept 5 --help
help_is autopilot autopilot resume 5 -h

echo "# a repository without a config (init's place) and outside any git checkout"
cd "$FRESH"
help_is init init --help
help_is init init -h
help_is update-automations update-automations --help
help_is update-automations update-automations -h
cd "$T/elsewhere"
for cmd in "${COMMANDS[@]}"; do
    help_is "$cmd" "$cmd" --help
done
help_is enqueue enqueue --kit "Заголовок" -h
help_is merge-lock merge-lock acquire someone --help
help_is review-doc review-doc --request "$T/body.md" "$T/body.md" -h
help_is review-app review-app --request "$T/body.md" "$T/elsewhere" --help
cd "$S"

echo "# help and an unknown command keep their answers"
run_aq --help
check "agent-queue --help: exit 0, names «agent-queue <команда> --help»" eval '[ "$CODE" = 0 ] && contains "$OUT" "agent-queue <команда> --help"'
# shellcheck disable=SC2034 # read by the checks below (eval)
USAGE="$OUT"
run_aq help --help
check "agent-queue help --help: the same help (exit $CODE)" eval '[ "$CODE" = 0 ] && [ "$OUT" = "$USAGE" ]'
run_aq no-such-command --help
check "an unknown command with --help: still an error (exit $CODE)" eval '[ "$CODE" = 1 ] && contains "$ERR" "unknown command"'
run_aq review-check "$T/review.json" "$SHA" --help
check "review-check (#55 removed it) is an unknown command, with --help too (exit $CODE)" \
    eval '[ "$CODE" = 1 ] && [ -z "$OUT" ] && contains "$ERR" "unknown command '"'"'review-check'"'"'"'
untouched "the help of every command"

echo "# the help cannot be printed (cat fails, with status 3 too): an error, never the command itself"
for cmd in "${COMMANDS[@]}"; do
    help_fails "$KIT_ROOT" '() { return 3; }' "$cmd" --help
done
help_fails "$KIT_ROOT" '() { return 3; }' enqueue --kit -h
help_fails "$KIT_ROOT" '() { return 3; }' enqueue "Заголовок" - --help
help_fails "$KIT_ROOT" '() { return 3; }' claim someone 5 --help
help_fails "$KIT_ROOT" '() { return 3; }' merge-lock acquire someone -h
help_fails "$KIT_ROOT" '() { return 1; }' has-work --help
help_fails "$KIT_ROOT" '() { return 1; }' autopilot has-work --help
help_fails "$KIT_ROOT" '() { return 1; }' version -h
untouched "a help that cannot be printed"

echo "# kit copies whose help cannot be printed: no lib/help.sh, or one without the command (status 3)"
for cmd in "${COMMANDS[@]}"; do
    help_fails "$T/no-help" '' "$cmd" --help
    [ "$cmd" = list ] || help_fails "$T/old-help" '' "$cmd" --help
done
help_fails "$T/no-help" '' claim someone --help
help_fails "$T/old-help" '' claim someone 5 -h
help_fails "$T/old-help" '' enqueue --kit --help
help_fails "$T/old-help" '' merge-lock acquire someone --help
help_fails "$T/old-help" '' has-work -h
help_fails "$T/old-help" '' autopilot has-work -h
AQ="$T/no-help/bin/agent-queue" run_aq claim someone --help
check "no lib/help.sh: the error says so (exit $CODE)" contains "$ERR" "lib/help.sh is missing"
AQ="$T/old-help/bin/agent-queue" run_aq list --help
check "the copy's help of list still answers (exit $CODE)" eval '[ "$CODE" = 0 ] && [ "$OUT" = "agent-queue list" ]'
for copy in no-help old-help; do
    AQ="$T/$copy/bin/agent-queue" run_aq help --help
    check "$copy: help --help is the usual help (exit $CODE)" eval '[ "$CODE" = 0 ] && [ "$OUT" = "$USAGE" ]'
    AQ="$T/$copy/bin/agent-queue" run_aq no-such-command --help
    check "$copy: an unknown command with --help is still that error (exit $CODE)" eval '[ "$CODE" = 1 ] && contains "$ERR" "unknown command"'
done
untouched "kit copies whose help cannot be printed"

echo "# the help of enqueue says how a dependency is given"
for want in "agent-queue enqueue --kit <title> [body-file|-]" "Зависит от #" "Depends on #" "waits:#" "Связано с #" "stdin"; do
    check "the help of enqueue names «$want»" contains "${HELP[enqueue]}" "$want"
done

echo "# the help of enqueue-plan names its options, the fields of the plan and its exit codes"
for want in --mvp --autopilot agent:mvp agent:autopilot "MVP: #E" "Зависит от #N, #M" owner_only limits depends_on packages \
    stage "Код 0" "4 — план или #E отклонены" data_rule docs/autopilot.md --driver "5 — с --driver" "созданное до остановки остаётся" \
    "autopilot acceptance … fixes — задачи раунда приёмки" "Другое поле — отказ (код 4), с --mvp и --driver тоже; так и part_of"; do
    check "the help of enqueue-plan names «$want»" contains "${HELP[enqueue-plan]}" "$want"
done
for gone in "Часть #N" "agent:split" "autopilot divide" "задача part_of"; do
    check "the help of enqueue-plan no longer names «$gone» (#55)" not contains "${HELP[enqueue-plan]}" "$gone"
done

echo "# the help of self-check, merge, doctor and update-automations: one agent, merged by its tests and self-check (#54)"
for want in "agent-queue self-check <issue> [<file>]" "«Готово, когда»" "«Критерии приёмки»" "«без картины» / «без макета»" \
    "met: true и evidence" "«Самопроверка»" "Код 0; 4 — у задачи нет пунктов" "нет полного зелёного прогона этого"; do
    check "the help of self-check names «$want»" contains "${HELP[self-check]}" "$want"
done
for want in "Разделы читаются в простом формате (решение владельца 30.11.2026): заголовок — строка «## <название>» с начала" \
    "в пунктах и в разделе" "картины нет блоков кода и HTML. Всё другое — отказ с разделом и строкой (код 4, «cannot be read for sure»)." \
    "комментарий автора из одних"; do
    check "the help of self-check names the simple format: «$want»" contains "${HELP[self-check]}" "$want"
done
for want in "<self-check file>" "agent-queue self-check" "check self-check" "сверка с действующим разделом картины" \
    "заголовок — строка «## Самопроверка» с начала строки, вне списков, цитат, блоков кода и HTML"; do
    check "the help of merge names «$want»" contains "${HELP[merge]}" "$want"
done
check "the help of merge no longer names a review file" not contains "${HELP[merge]}" "review"
check "the help of doctor names the command that updates an automation" contains "${HELP[doctor]}" "agent-queue update-automations"
check "the help of doctor names the key worktree_setup of the setup of a task's worktree (#54, the owner's answer of 30.11.2026)" \
    contains "${HELP[doctor]}" "Подготовка worktree задачи: ключ worktree_setup конфига — его команда
или null (не нужна); ключа нет — «!!», и сессия запуска задач не берёт."
check "the help of doctor no longer asks for the setup policy of orca.yaml" not contains "${HELP[doctor]}" "setupAgentStartupPolicy"
for want in "команда worktree_setup.run из .agent-queue/config.json" "не читает для этого ни orca.yaml, ни
настройки Orca" "ключа нет — отказ (код 4)" "сначала открывает <log> (не записать — ошибка, ничего не запущено)"; do
    check "the help of worktree-setup names «$want»" contains "${HELP[worktree-setup]}" "$want"
done
for want in "только для запуска, который <starter> записал для попытки своего нынешнего захвата" "AGENT_QUEUE_CONFIRM_WAIT_SECONDS (300)" \
    "Подтверждение этого же запуска, уже записанное (повтор после потерянного ответа), — успех"; do
    check "the help of confirm names «$want»" contains "${HELP[confirm]}" "$want"
done
for want in "takeover  «🤖 Перехват подтверждён (<owner>): предыдущий координатор не работает»" "<it> — previous или связан с ним комментарием" \
    "attempt   «🤖 Запускаю агента задачи (<owner>): попытка <id>.» — право на один запуск агента задачи" "пока она открыта, claim задачу" \
    "запись, которой ждёт confirm" "failed    исход попытки <attempt> без известного запущенного агента" \
    "никогда — задачу, которую взяли другая сессия или агент задачи"; do
    check "the help of starter names «$want»" contains "${HELP[starter]}" "$want"
done
for want in "Право закончить (иначе код 4, ничего не удалено и не написано)" "orca worktree rm --worktree identity:<ключ этого экземпляра> --run-hooks" \
    "проверяется на report_if" "finish-diagnostics-<случайное>.log рядом с <comment-file>" "закрытой записи finish-state.json" \
    "Повтор с теми же аргументами продолжает с записанного этапа" "jq, не применивший report_if, — тоже код 1"; do
    check "the help of finish names «$want»" contains "${HELP[finish]}" "$want"
done
for want in "без --enabled и --disabled" "включена ли автоматизация, остаётся как было" "промпт" "создаёт agent-queue init, а не эта команда"; do
    check "the help of update-automations names «$want»" contains "${HELP[update-automations]}" "$want"
done

echo "# the help of install names both skills it links"
for want in "skills/agent-queue (агент задачи)" "skills/agent-queue-start (старт MVP нового проекта)"; do
    check "the help of install names «$want»" contains "${HELP[install]}" "$want"
done

echo "# the help of autopilot names its subcommands, the answers and the comments they write"
for want in "agent-queue autopilot task <issue>" "agent-queue autopilot decide <issue> <question|package> <body-file|->" \
    "agent-queue autopilot defer <issue> [minutes]" "MVP: #E" \
    agent:autopilot "🤖 Решение по #<issue>" "🤖 Отложено до" \
    worktree_dependencies "**Обоснование:**" "4 — decide, defer" "agent-queue autopilot limits <mvp-issue>" \
    takeovers "returns —" tasks_taken last_merged "закрытие без мержа — не мерж" "held"; do
    check "the help of autopilot names «$want»" contains "${HELP[autopilot]}" "$want"
done
echo "# the help of autopilot names the driver's subcommands, their codes and the comments they write"
for want in "«<project>: автопилот»" "references/autopilot-driver.md" "🤖 Драйвер: начат шаг «<step>» (<owner>)." \
    "шаг — «сводка» или «приёмка <n>»" "код 2 сразу, без ожидания" "2 — GitHub или jq не" "через 24 часа после прошлой" \
    "отметка другого шага — деления" "не шаг этого драйвера и дела не даёт"; do
    check "the help of autopilot names «$want»" contains "${HELP[autopilot]}" "$want"
done
# #55: the code review and the split are gone from the kit — no synopsis, subcommand, kind of decision, label, field or
# step of them in the help of autopilot.
for gone in "agent-queue autopilot split" "agent-queue autopilot parts" "agent-queue autopilot divide" "  split " "  parts " \
    "  divide " "question|package|review" "вопрос|пакет|ревью" agent:split part_of "Часть #N" "🤖 Отдано на деление" \
    "«деление #<N>»" "🤖 Решение по #N: деление" "split-<N>-<k>" already_closed "На делении" "на делении"; do
    check "the help of autopilot no longer names «$gone» (#55)" not contains "${HELP[autopilot]}" "$gone"
done
for want in held:in_progress held:per_day held:limits; do
    check "the help of list names «$want»" contains "${HELP[list]}" "$want"
done
for want in in_progress per_day "«Пределы автопилота»" REST; do
    check "the help of claim names «$want»" contains "${HELP[claim]}" "$want"
done
check "the help of enqueue-plan names the limit total" contains "${HELP[enqueue-plan]}" "Предел total: пока на задаче «MVP» #E стоит agent:autopilot"
check "the help of claim names «🤖 Отложено до»" contains "${HELP[claim]}" "🤖 Отложено до"
check "the help of has-work names «🤖 Отложено до»" contains "${HELP[has-work]}" "🤖 Отложено до"
check "the help of owner names its fields, no split (#55)" contains "${HELP[owner]}" "{owner, pending, previous, blocked, in_progress, events}"
# No help of any command, and not `agent-queue help`, names a command, a step or the label of the code review and the
# split #55 removed.
for cmd in "${COMMANDS[@]}"; do
    for gone in review-check "autopilot split" "autopilot parts" "autopilot divide" agent:split "decide … review" "«деление #"; do
        check "the help of $cmd no longer names «$gone» (#55)" not contains "${HELP[$cmd]}" "$gone"
    done
done
for gone in review-check "autopilot split" "parts" "divide" agent:split "question|package|review"; do
    check "agent-queue help no longer names «$gone» (#55)" not contains "$USAGE" "$gone"
done

echo "# the help of review-doc names each of its options"
for want in "agent-queue review-doc --request <file>" --changed --previous --answers --output --timeout "VERDICT: approve" \
    "VERDICT: changes" "timeout 600000" "agent-queue review-doc --request <file> --pages <dir>" "  --pages <dir>  " \
    "во встроенном браузере Orca на копии файлов (file://)" "ширину 390" "скриншоты вручную не нужны" \
    "С --pages и --dir нужны ещё jq и Orca" "ORCA_CLI_COMMAND" "иначе orca-ide, никогда не голый orca" "orca status" \
    "свой профиль браузера" "всегда с --page" "только пока вкладка на экране" "browser_host_unavailable" \
    "из -s read-only orca до Orca не" "сверяет основной чекаут (HEAD и git status)" \
    "основной чекаут изменился, пока работал Codex" "goto --url или tab create --url к копии, как выше" \
    "вкладки запуска закрывает, а потом удаляет его профиль Orca" "Просмотром считается только goto во вкладке запуска" \
    "не в конвейере, не после && или ;, не через echo" 'с кодом 0 и ответом (--json) "ok": true' \
    "запоминает открытые вкладки Orca (их она не закрывает" "Orca не показала свои вкладки" "git не прочитал его (HEAD или git status)" \
    "находит по метке запуска" \
    "agent-queue review-doc --request <file> --dir <folder>" "  --dir <folder>  " "все .md" "все .html в maket/" \
    "на 1440 и 390" "ничего туда не пишет" "без просмотра макета approve не бывает"; do
    check "the help of review-doc names «$want»" contains "${HELP[review-doc]}" "$want"
done
for gone in npx python3 headless 127.0.0.1 "46 символов" "локальный сервер"; do
    check "the help of review-doc no longer names «$gone»" not contains "${HELP[review-doc]}" "$gone"
done

echo "# the help of review-app names its options, the stand and its exit codes"
for want in "agent-queue review-app --request <file> [--output <file>] [--timeout <seconds>] [--wait <seconds>] <checkout>" \
    autopilot.app "  --request <file>  " "  --output <file>  " "  --timeout <seconds>  " "  --wait <seconds>  " "docs/mvp/" \
    "tz.md" "VERDICT: approve" "VERDICT: changes" "по адресу уже кто-то отвечает" "Codex ни разу не открыл стенд" \
    "выполняет down" "по 127.0.0.1 и localhost" "во встроенном браузере Orca" "ORCA_CLI_COMMAND, иначе orca-ide" \
    "не дала профиль или вкладку" "чекаут изменился, пока работал Codex" "закрывает вкладки запуска, удаляет его профиль Orca" \
    "тот же счёт просмотра (отдельная команда goto во вкладке запуска, с кодом 0 и ответом ok)" \
    "git не прочитал чекаут (HEAD или git status)" "вкладки, открытые до запуска, не закрывает никогда" \
    "находит по метке запуска"; do
    check "the help of review-app names «$want»" contains "${HELP[review-app]}" "$want"
done
for gone in npx python3 headless "46 символов"; do
    check "the help of review-app no longer names «$gone»" not contains "${HELP[review-app]}" "$gone"
done

echo "# the help of autopilot names the subcommands of the acceptance"
for want in "agent-queue autopilot worktree <mvp-issue> [--remove]" "agent-queue autopilot acceptance <mvp-issue> [fixes|ready|stop <text-file|->]" \
    "agent-queue autopilot accept <mvp-issue>" "agent-queue autopilot resume <mvp-issue>" "accept-<n>-<k>" \
    "🤖 Приёмка MVP не прошла: раунд" "🤖 MVP готов к вашей приёмке" "🤖 MVP принят владельцем" "не прошла за 2 раунда" \
    "autopilot.app.setup" "already true"; do
    check "the help of autopilot names «$want»" contains "${HELP[autopilot]}" "$want"
done

echo "# the help of autopilot names the check of the driver's automation and the stand check of the start skill"
for want in "agent-queue autopilot automation [--check]" "{name, state, id, problems}" "disabled или missing — код 4" \
    "agent-queue autopilot stand check <app-file> [--wait <seconds>]" "agent-queue autopilot stand save <app-file>" \
    "<cache_dir>/autopilot/stand-check" "{passed: true, url, sha, answered_after}" "{passed: false, step, reason}" \
    "(step: app, port," "setup, up, answer, down, stop, remove;" "<cache_dir>/autopilot/stand-passed.json" \
    "(стенд последней прошедшей проверки, и" "2 — блокировку мержа держит координатор" \
    "stand save — .agent-queue/config.json: коммит и push в <base>"; do
    check "the help of autopilot names «$want»" contains "${HELP[autopilot]}" "$want"
done

echo "# the help of each queue command names its synopsis from the header of lib/queue.sh (and of lib/autopilot.sh)"
mapfile -t SYNOPSES < <(sed -n '1,/^set -euo pipefail/p' "$KIT_ROOT/lib/queue.sh" | sed -nE '/^#   [a-z]/{s/^#   //; s/ {2,}.*$//; p}')
check "the synopses of the header are read (${#SYNOPSES[@]})" [ "${#SYNOPSES[@]}" -ge "${#QUEUE_COMMANDS[@]}" ]
# The driver's subcommands of autopilot: the header of lib/autopilot.sh, up to its first line that is no comment.
mapfile -t DRIVER_SYNOPSES < <(sed -n '1,/^[^#]/p' "$KIT_ROOT/lib/autopilot.sh" | sed -nE '/^#   [a-z]/{s/^#   //; s/ {2,}.*$//; p}')
check "the driver's synopses of lib/autopilot.sh are read (${#DRIVER_SYNOPSES[@]})" [ "${#DRIVER_SYNOPSES[@]}" -ge 9 ]
for synopsis in "${DRIVER_SYNOPSES[@]}"; do
    check "the driver's synopsis «$synopsis» is a subcommand of autopilot" [ "${synopsis%% *}" = autopilot ]
done
SYNOPSES+=("${DRIVER_SYNOPSES[@]}")
check "the help of claim names the open launch attempt (#54, review round 1 of ba46118, finding 1)" \
    contains "${HELP[claim]}" "Задачу, у которой идёт запуск агента задачи"
for synopsis in "${SYNOPSES[@]}"; do
    cmd="${synopsis%% *}"
    check "the help of $cmd has the line «agent-queue $synopsis»" grep -qxF -- "agent-queue $synopsis" <<<"${HELP[$cmd]:-}"
done
for cmd in "${QUEUE_COMMANDS[@]}"; do
    found=no
    for synopsis in "${SYNOPSES[@]}"; do [ "${synopsis%% *}" != "$cmd" ] || found=yes; done
    check "the header of lib/queue.sh documents $cmd" [ "$found" = yes ]
done

echo "# only an argument equal to -h or --help asks for help"
run_aq enqueue --help-me "$T/body.md"
check "enqueue --help-me <file>: --help-me is the title, the issue is created (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$FAKE/created-title")" = --help-me ] && grep -q "^gh issue create" "$FAKE/calls"'
rm -f "$FAKE/created-title" "$FAKE/created-body"
printf -- '--help\n-h\n' >"$T/stdin-body"
CODE=0
bash "$AQ" enqueue "Заголовок" - <"$T/stdin-body" >/dev/null 2>"$T/err" || CODE=$?
check "enqueue <title> - with --help and -h on stdin: they are the body, the issue is created (exit $CODE)" \
    eval '[ "$CODE" = 0 ] && [ "$(cat "$FAKE/created-title")" = Заголовок ] && cmp -s "$T/stdin-body" "$FAKE/created-body"'

finish
