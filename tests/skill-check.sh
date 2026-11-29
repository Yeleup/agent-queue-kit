#!/usr/bin/env bash
# Check of the skills, the Orca adapter, the templates and `agent-queue rules`: no project of the owner is baked into
# them (no master, make test-worktree or satu outside the placeholders), every queue command the skill names exists; a
# task under the autopilot of an MVP goes to references/autopilot.md before every block (Fable with effort max asked by
# the coordinator only, as a new sub-agent; a part never split again; a task started anew twice — new attempts and
# takeovers, the comments lib/queue.sh counts — blocked with the history of its attempts; worktrees kept for the
# driver); the start skill agent-queue-start says when to use it, runs only commands of bin/agent-queue with options
# their help knows (review-doc of the ТЗ as a document and --dir, enqueue-plan with and without --autopilot), names the
# repository in every gh call, holds the rules of its issue (nothing enqueued before «да», the worktree of mvp/spec, the
# question blocks, the review with Fable, the first and the last task, the four answers of the launch question, the
# task-rules line under the merge lock) and pushes only mvp/spec and that line, and its templates templates/mvp/ exist
# with the sections it names; the ТЗ with its screens in words comes first and no HTML mock-up before the design, then
# «ТЗ: утверждаю», the design — one board page maket/index.html, the only file of maket/, loading only from the font and
# CDN hosts of its own rule — reviewed with --dir, «Дизайн: утверждаю», the plan naming its frames: five times the
# owner, no Claude page, Artifact read or Claude Design; every showing is an Orca artifact run by "$O"
# (ORCA_CLI_COMMAND, else orca-ide), and its Bash blocks, run as written with fake Orca CLIs first in PATH (one that
# keeps what Orca keeps: a share stores the create intent of the path, makes the public artifact — one per intent — and
# records the path only then, a share of a path whose intent is left finishes it, an update or unshare needs the path's
# record), exit with the codes the skill names: step 1 lists the artifacts («ok» and not the list; a headless Orca
# server and no Orca CLI at all — a PATH without any real Orca — exit 1, the bare orca never run); the showing publishes
# only the file of the commit the last review saw, byte for byte (an edit after it, one git status hides, one a clean
# filter or a line-end conversion of .gitattributes hides from git altogether, an untracked or ignored file in
# docs/mvp/, a symbolic link, HEAD or another name in place of the SHA: exit 4, nothing published; a failing git, also
# one failing only where the SHA is resolved: exit 1), updates what Orca has a record of and shares only what it has
# none of, marking the share as started first (a mark it cannot write: exit 1, no share), so a showing again after an
# interrupted one makes no second artifact (Orca's refusals artifact_sharing_disabled and sharing_unavailable_on_host
# and a failing share: exit 2); the take-down, right after the answer to the launch question and before the push,
# enqueue-plan and the removal of the worktree, unshares all three paths, also without the worktree (one still public
# named, exit 2), and calls a file Orca has no record of «UNCONFIRMED», never «not published», when a share of it was
# cut off between the public artifact and the record or its mark cannot be read (exit 3); the Bash block
# of its step 8, run as written with the kit's merge-lock and a git that fails where told, writes, commits and pushes
# the line only from a main checkout it read without an error (a failing fetch, branch, status, rev-parse or ls-tree:
# exit 1, nothing written, no commit, push or reset, the lock released), refuses a checkout off the base branch, dirty
# or ahead (exit 2), undoes a failed commit or push and says when the undo failed too, and waits for a held lock; step 7
# reads the owner's autopilot.app, checks a stand it picked (autopilot stand check, in a Bash block of its own run in the
# background) and reads the driver's automation (autopilot automation --check) before the launch question, and after
# «Да» and the push runs init and that check, writes the stand (autopilot stand save), then enqueue-plan --autopilot —
# nothing enqueued without the driver, the launch going on without the stand's key; the
# entry rule renders for the three projects of the design without a placeholder or an old path to queue.sh,
# has every task of enqueue and enqueue --kit enqueued only after the owner's «Утверждаю» to its picture (section
# «Picture of a task», no «Mock-up of a design task» left: «без картины» and «покажи картину», «сразу» included, never
# «сделай сам», «без очереди», the owner's remarks to an MVP — said in «Acceptance of an MVP» too — or the start skill;
# «было → станет», a scheme of the steps or the screens at 390 and 1440, «Не делаем», «Готово, когда», the decisions
# apart from the proposals; a self-contained page with invented data in a directory of its own, several related tasks
# on one page each with its own «Утверждаю»; the section «Готово, когда» required in every issue body, with a picture
# and without one; reviewed with review-doc --request --pages and the draft of the issue body, shown by "$O" artifacts
# share and update, never a bare orca, «Картина: утверждаю?», a failed publishing named, the section «Утверждённая
# картина» in the issue, an old «Утверждённый макет» treated as an approved picture, the approved publication never
# changed and never deleted by the kit — its link stays until the owner deletes it),
# names the start skill and /agent-queue-start, offers it in one line in a new project (no docs/mvp/ in the main
# checkout, never an issue labelled agent, open or closed, by a gh call naming the project's repository) and starts it
# only on the owner's «да», offers nothing when the check fails, and has a Codex session advise Claude instead (and
# docs/autopilot.md, «Правило входа», is filled with the same), runs `autopilot accept` on the owner's «принимаю» and
# enqueues the owner's remarks to a ready MVP with enqueue-plan --mvp and `autopilot resume` (section «Acceptance of an
# MVP», after «Start of an MVP»); the driver's reference runs the acceptance (worktree, the full tests, review-app, ready,
# fixes or stop) and docs/autopilot.md fills «Приёмка»; it sends documents for the owner to `agent-queue
# review-doc` with options its help knows (artifact pages and Design canvases as the whole exported artifact with
# --pages, viewed in Orca's built-in browser, no screenshots by hand; after round 3 the strongest Claude model with effort
# max — currently Fable, `model: fable` without a version — is asked once and the same session
# runs rounds 4–6, a Codex session goes to the user), the kit's own
# CLAUDE.md and AGENTS.md hold the rule rendered with the kit's config, rules --check compares, the files mode writes
# only its own block and a repeat changes nothing, the setup hook of the kit's own orca.yaml names a missing tool, and
# the run-list loop of the adapter, as written there, finds the Runs of this repository only, with their
# coordinator_handle, created_at and whole objective — Orca's full view on every page, which a fake run-list gives only
# to --full (Orca 1.4.254: its short view has a Run's id and objective, cut to 160 characters) —, and never reads a
# failed page as the end. The adapter's other blocks, run as written with a fake orca first in PATH answering in the
# shapes of Orca 1.4.250 — run-list, task-list and worker-list as Orca 1.4.254 does: whole with --full, in its short
# view without it —, take a worker's state and the agents of the issue's worktrees from `orca worktree ps` (working,
# done, parked on a prompt, no row; a failing or unreadable answer is an error, never «not working»), find the issue's
# worktrees by Orca's link to the issue among the worktrees of this clone — never the main checkout, another clone or an
# archived one — and by their path, wait while an agent other than Codex works there, list the agent terminals of the
# main checkout but one's own and the issue's Run whose coordinator_handle is one of them, count the lines of one that
# name the issue, list the tasks of an old Run with their spec and result (task-list --full), classify the receipts of
# worker-start in Orca's full and short views (a turn not seen starting: wait, never resend; not kept open —
# a ready receipt with exit 1, Orca's not_kept_open on stderr only; an outcome Orca does not know; failed; refused; a
# timeout), decide for a worker that never started (a task Orca took in is never sent twice, whatever ps says of it; a
# start not kept open is one Orca saw; a retry only when the rendered screen of a worker in a terminal shows a task
# typed in unsubmitted; a terminal or a dispatch Orca reports gone leads to its recovery; the block starts and stops
# nothing), read the wait's messages with their payload, a string or an object, and take as errors every answer of Orca
# a decision rests on that fails, is missing or incomplete — the wait, ps leaving a host out or silent on the hosts it
# covers, the screen read and worker-show of a worker that never started (never a proof, never a recovery), the tasks of
# a Run, the lines of a terminal, the release of the workers, the count of reclaimable ones and the removal of the
# worktree; and the adapter reads no worker's screen but in that one proof, has no worker-retain, --spec of a text,
# --ack or tui-idle on a worker, stops and restarts a worker only after a failed start or on that proof, starts every
# worker that gets a next round with --keep-open and the full receipt, asks run-list and task-list for Orca's full view
# and reads the counts of worker-list only with it (the count of reclaimable workers reads its short view). For a task
# with the section «Утверждённая картина» (v8) — or «Утверждённый макет» of a task of v7, the newest section of either
# name counting — the coordinator checks the artifact before step 3 and before every review round (blocked when it is
# gone, has another link or expired: a picture asking to show the picture again or to answer «без картины», a mock-up
# with the message of v7 unchanged), carries the section and the way to open its link into both task texts (a picture:
# its steps, screens, «Не делаем» and «Готово, когда»; a mock-up: the texts of v7), the reviewer comparing by the rules
# of the issue, and never deletes it — merged or not: Start and steps 6 and 7 hold nothing of the picture or the
# mock-up, step 8 names it «not deleted» in the final comment, and neither the rule, the skill nor the adapter runs
# artifacts delete or keeps a marker <cache>/mockups/. The adapter's block, run as written —
# plainly and under set -euo pipefail — with a fake orca-ide (and ORCA_CLI_COMMAND) first in PATH and a bare orca that
# must never run, pages artifacts list by --cursor, finds the artifact by its id and link, tells an expired link to the
# fraction of a second, one with no expiry and a deleted one, runs nothing but artifacts list, and takes every failing,
# missing or incomplete answer of Orca — a page, an answer of blanks as jq 1.6 reads it, a jq that fails, an expiry that
# is no real date, a list without end — as an error (exit 1), never as «missing» or «present». The interface technology:
# the start skill asks about it in block 3 only where the package files show an installed UI framework or admin-panel
# package (a project without one gets no such question), asks a fork it notices later too, and fixes the answer in the
# ТЗ, the board (the package's stock look) and the plan (every task with screens, its «Сводка») — the templates have
# its lines —, and logs an advice the owner answered with its substance; the coordinator never settles a choice of
# technology the docs do not fix — it blocks with a question (Fable and the MVP's log under the autopilot) and writes no
# choice of its own into a task text, the implementer asks and the reviewer reports it —, said in docs/autopilot.md
# and README too. The start skill asks only about a package its dependencies and code confirm, keeps the options within
# the 2–4 answers of a question (past three packages the question names them all, any other picked under «Other»),
# keeps an answer of the owner's own, asks a later fork only in a project with such a package, and draws the look the
# owner chose — on the package's parts too — and the stock look only where the owner left it to the package; a choice
# of technology covers a choice between installed packages and leaves a detail within the way of building to the
# implementer, the reviewer reports it as major, and step 4 sends such a finding of any review — whatever its verdict
# or severity — to step 9 first (Fable's `question` in any round under the autopilot; its `review` decision covers
# only the findings left, none left — no `review` decision).
#
#   bash tests/skill-check.sh
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"
mkdir -p "$HOME" "$T/bin"
SKILL="$KIT_ROOT/skill/agent-queue/SKILL.md"
ADAPTER="$KIT_ROOT/skill/agent-queue/references/orca.md"

echo "# nothing of one project in the skill, the adapter and the templates"
for word in master make\ test-worktree satu implement-review .ai/skills sala esepteu; do
    hits="$(grep -rnF -- "$word" "$KIT_ROOT/skill" "$KIT_ROOT/templates" || true)"
    check "no «$word»${hits:+: $(head -n 1 <<<"$hits")}" [ -z "$hits" ]
done
check "the skill is called agent-queue" grep -qx 'name: agent-queue' "$SKILL"
check "the skill stops without a config" grep -q 'No `$M/.agent-queue/config.json`: this is not a project of the queue' "$SKILL"

echo "# every command the skill and the adapter name exists"
mapfile -t named < <(grep -ohE '"\$Q" [a-z-]+' "$SKILL" "$ADAPTER" | awk '{ print $2 }' | sort -u)
known=" $(sed -n '/^    setup-labels | enqueue/,/)$/p' "$KIT_ROOT/bin/agent-queue" | tr -d '|\\)' | tr -s ' \n' ' ') config "
for cmd in "${named[@]}"; do
    check "\"\$Q\" $cmd is a command of bin/agent-queue" contains "$known" " $cmd "
done
no_repo="$(grep -hoE '`gh (issue|pr) [a-z]+[^`]*`' "$SKILL" "$ADAPTER" "$KIT_ROOT/templates/agent-queue.md" | grep -v -- '--repo' || true)"
check "every direct gh issue / gh pr call names the repository${no_repo:+: $(head -n 1 <<<"$no_repo")}" [ -z "$no_repo" ]
check "the skill names after-merge-done and sync-main <owner>" eval 'grep -q "\"\$Q\" after-merge-done" "$SKILL" && grep -q "\"\$Q\" sync-main \"<owner>\"" "$SKILL"'

echo "# the start skill agent-queue-start and its templates"
START="$KIT_ROOT/skill/agent-queue-start/SKILL.md"
check "the start skill is called agent-queue-start" grep -qx 'name: agent-queue-start' "$START"
START_DESCRIPTION="$(sed -n 's/^description: //p' "$START")"
check "its description fits the 1024 characters of a skill's frontmatter (${#START_DESCRIPTION})" \
    eval '[ "${#START_DESCRIPTION}" -gt 100 ] && [ "${#START_DESCRIPTION}" -le 1024 ]'
for want in "/agent-queue-start" "main checkout" ".agent-queue/config.json" "docs/mvp/" "mvp/spec" "enqueue-plan" "Not for coordinators" \
    "in Orca" "as an Orca artifact" "docs/mvp/maket/index.html" "«утверждаю» to the design" "the owner is needed five times"; do
    check "its description says when to use it: «$want»" contains "$START_DESCRIPTION" "$want"
done
# Every command of bin/agent-queue: its dispatch, as tests/help-check.sh reads it.
mapfile -t ALL_COMMANDS < <(sed -n '/^case "\$COMMAND" in$/,/^esac$/p' "$AQ" | sed -z 's/\\\n */ /g' \
    | sed -nE 's/^    ([^ ][^)]*)\).*$/\1/p' | tr '|' '\n' | tr -d " '" | sed '/^$/d' | grep -vxE 'help|-h|--help|\*')
mapfile -t named < <(grep -ohE '"\$Q" [a-z-]+' "$START" | awk '{ print $2 }' | sort -u)
check "the start skill names the commands it runs (${named[*]})" \
    eval '[ "$(printf "%s\n" "${named[@]}" | grep -cxE "doctor|config|version|review-doc|enqueue-plan|merge-lock|init|autopilot")" = 8 ]'
for cmd in "${named[@]}"; do
    check "\"\$Q\" $cmd is a command of bin/agent-queue" contains " ${ALL_COMMANDS[*]} " " $cmd "
done
START_REVIEW_HELP="$(bash "$AQ" review-doc --help)"
mapfile -t START_OPTIONS < <(grep -oE '"\$Q" review-doc [^`]*' "$START" | grep -oE -- '--[a-z]+' | sort -u)
check "the start skill runs review-doc with --dir (${START_OPTIONS[*]})" contains " ${START_OPTIONS[*]} " " --dir "
for option in "${START_OPTIONS[@]}"; do
    check "the option $option of the start skill's review-doc is in its help" grep -qE -- "^ +$option " <<<"$START_REVIEW_HELP"
done
# shellcheck disable=SC2034 # read by the check below (eval)
PLAN_HELP="$(bash "$AQ" enqueue-plan --help)"
check "the start skill launches with enqueue-plan --autopilot and without it, both in the help" \
    eval 'grep -qF "\"\$Q\" enqueue-plan --autopilot \"\$R/plan.json\"" "$START" && grep -qF "\"\$Q\" enqueue-plan \"\$R/plan.json\"" "$START" && contains "$PLAN_HELP" "  --autopilot "'
no_repo="$(grep -hoE '`gh (issue|pr) [a-z]+[^`]*`' "$START" | grep -v -- '--repo' || true)"
check "every gh issue / gh pr call of the start skill names the repository${no_repo:+: $(head -n 1 <<<"$no_repo")}" [ -z "$no_repo" ]
for want in "Nothing goes into the queue and no application code is written before the owner's «Да» or «В обычную очередь»" \
    "The main checkout stays clean." "git -C \"\$M\" worktree add --no-track -b mvp/spec \"\$W\" origin/<base>" \
    'W="<cache>/mvp-spec"' "AskUserQuestion" "цель и проблема; пользователи и роли; главные сценарии;" \
    "данные (что хранится) и интеграции;" "что входит в MVP и что нет; сроки, платформы, языки интерфейса;" \
    "список «только владелец»: аккаунты, ключи, оплата, домен, доступы внешних сервисов" \
    '"$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp"' 'timeout: 600000' \
    'ask the strongest Claude model with effort `max`, once — currently Fable:' 'Agent tool with `model: fable` and `effort: max`), never a fork of this session' \
    'never a fork of this session; a name without a version means the latest Fable model.' \
    "«Codex не проверял: <причина>»" "«Утверждаю»" "«Утверждённые документы MVP»" "«Приёмочные тесты MVP»" \
    'key `mvp-docs`' 'key `acceptance-tests`' "Every other task depends on \`mvp-docs\`." "«Запустить MVP без остановки?»" \
    "«Да» — the plan with the autopilot;" "«В обычную очередь» — the same plan without it" "«Правки» — back to step 6;" \
    "«Нет» — nothing is enqueued." 'git -C "$W" push origin mvp/spec' 'git -C "$M" worktree remove "$W"' \
    "Only on «Да», in one Bash call, under the merge lock" "no production data" "data_rule"; do
    check "the start skill says «$want»" grep -qiF -- "$want" "$START"
done
check "the start skill pushes twice: mvp/spec at the launch and the line of step 8 to the base branch" \
    eval '[ "$(grep -oE "git -C \"[$][A-Z]\" push [^\`|;]*" "$START" | sed "s/ *$//" | paste -sd "|" -)" = "git -C \"\$W\" push origin mvp/spec|git -C \"\$M\" push -q origin \"HEAD:\$B\"" ]'
MVP_TEMPLATES="$KIT_ROOT/templates/mvp"
for template in tz.md plan.md decisions.md; do
    check "templates/mvp/$template exists, the start skill names it, no {{placeholder}} (nothing fills them)" \
        eval '[ -s "$MVP_TEMPLATES/$template" ] && grep -qF "templates/mvp/$template" "$START" "$MVP_TEMPLATES/$template" && not grep -qF "{{" "$MVP_TEMPLATES/$template"'
done
for want in "tz.md|## Функции и критерии приёмки" "tz.md|## Решения владельца" "tz.md|## Вне MVP" "tz.md|## Только владелец" \
    "tz.md|Статус: черновик" "tz.md|- К1.1. Тест: " "decisions.md|## Решения владельца" "decisions.md|## Ответы на замечания ревью" \
    "plan.md|### \`mvp-docs\` — Утверждённые документы MVP" "plan.md|### \`acceptance-tests\` — Приёмочные тесты MVP"; do
    check "templates/mvp/${want%%|*} has «${want#*|}»" grep -qF -- "${want#*|}" "$MVP_TEMPLATES/${want%%|*}"
done
for section in "Функции и критерии приёмки" "Решения владельца" "Вне MVP" "Только владелец" "Ответы на замечания ревью" \
    "Экраны"; do
    check "the section «$section» the start skill names is a heading of a template" \
        eval 'grep -qF "«$section»" "$START" && grep -qxF "## $section" "$MVP_TEMPLATES/tz.md" "$MVP_TEMPLATES/decisions.md"'
done
# «<section>» of `<template>`: every section the skill names in a template is a heading of that template.
mapfile -t NAMED_SECTIONS < <(grep -oE '«[^»]+» of `(tz|plan|decisions)\.md`' "$START" | sort -u)
check "the start skill names sections of its templates (${#NAMED_SECTIONS[*]}: ${NAMED_SECTIONS[*]})" [ "${#NAMED_SECTIONS[@]}" -ge 3 ]
for named in "${NAMED_SECTIONS[@]}"; do
    section="${named#«}"
    section="${section%%»*}"
    template="${named%\`}"
    template="${template##*\`}"
    check "$named: templates/mvp/$template has the heading «## $section»" grep -qxF -- "## $section" "$MVP_TEMPLATES/$template"
done
check "«Файл плана», which the start skill names, is a section of docs/autopilot.md" \
    eval 'grep -qF "«Файл плана»" "$START" && grep -qx "### Файл плана" "$KIT_ROOT/docs/autopilot.md"'

echo "# the start skill: the ТЗ with its screens in words first, then the design — two «утверждаю»"
# The lines of the steps and of the two questions, in the order the owner meets them.
line_of() { grep -nF -- "$1" "$START" | head -n 1 | cut -d: -f1; }
STEPS="$(line_of "## 3. The specification") $(line_of "«ТЗ: утверждаю?»") $(line_of "## 5. The design") $(line_of "«Дизайн: утверждаю?»") $(line_of "## 6. The plan") $(line_of "«Запустить MVP без остановки?»")"
check "the ТЗ, «ТЗ: утверждаю?», the design, «Дизайн: утверждаю?», the plan, the launch question — in this order (lines $STEPS)" \
    eval '[ "$(wc -w <<<"$STEPS")" = 6 ] && [ "$(tr " " "\n" <<<"$STEPS" | sort -n | paste -sd " ")" = "$STEPS" ]'
check "no single «утверждаю» of the ТЗ and the mock-up together any more" not grep -qF "«ТЗ и макет: утверждаю?»" "$START"
for want in "The owner is needed five times in all: to prepare the project, to approve the ТЗ («ТЗ: утверждаю»), to approve the design («Дизайн: утверждаю»), to say «да» to the plan (the launch question), and to accept the MVP at the end." \
    "«Экраны» — every screen in words, under its title: what is on it, its states — with data, empty, loading, error" \
    "The main scenarios and the functions name the screens by these titles." \
    "No HTML and no mock-up here: the design is drawn from this section once the owner approved the ТЗ (step 5)" \
    '"$Q" review-doc --request "$R/request.md" "$W/docs/mvp/tz.md" --output "$R/s<n>-r1.md"' \
    "the screens of «Экраны» drawn on one board page, as on a Figma board — \`docs/mvp/maket/index.html\`, the only file of \`maket/\`." \
    '`maket/` holds `index.html` only: the files of an earlier mock-up there go first (`git -C "$W" rm -rq --ignore-unmatch -- docs/mvp/maket`).' \
    "Self-contained: CSS, scripts and pictures inside the page" \
    "each at the phone width 390 and at the desktop width 1440, labelled with the title of the screen, the state and the width" \
    "The transitions between the frames clickable" "Every screen of «Экраны» on the board, and every frame named in the ТЗ." \
    "invented data (\`data_rule\`: the link is public)" "The board reads at both widths Codex views it at, 1440 and 390" \
    "An MVP without screens (an API, a bot): a frame per main scenario with its requests and answers or messages." \
    '"$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp" --changed "$R/s<n>-r1.diff" --output "$R/s<n>-r1.md"' \
    'A later change of `tz.md` needs «ТЗ: утверждаю» again (step 4), and then the design is checked against it' \
    "any later change of \`maket/index.html\` — needs «Дизайн: утверждаю» again" \
    "the screens as frames of the design: \`maket/index.html\` and the title of the frame" \
    "a Figma file or another mock-up is the source of the step «Дизайн» (step 5)"; do
    check "the start skill says «$want»" grep -qF -- "$want" "$START"
done
# shellcheck disable=SC2034 # read by the checks below (eval)
STEP2="$(awk '/^## 2\. / { f = 1 } /^## 3\. / { f = 0 } f' "$START")" STEP3="$(awk '/^## 3\. / { f = 1 } /^## 4\. / { f = 0 } f' "$START")"
# shellcheck disable=SC2034
STEP4="$(awk '/^## 4\. / { f = 1 } /^## 5\. / { f = 0 } f' "$START")"
check "no HTML mock-up before the design: step 2 makes no maket/, step 3 names none, step 4 reviews the ТЗ as a document" \
    eval 'contains "$STEP2" "mkdir -p \"\$W/docs/mvp\" \"\$R\"" && not contains "$STEP2" "docs/mvp/maket" && not contains "$STEP3" "maket/" &&
        contains "$STEP4" "review-doc --request \"\$R/request.md\" \"\$W/docs/mvp/tz.md\"" && not grep -qE "\"\\\$Q\" review-doc [^\`]*--dir" <<<"$STEP4"'
others="$(grep -ohE 'maket/[^ `"»),;:]+' "$START" "$MVP_TEMPLATES"/*.md | grep -vx 'maket/index.html' || true)"
check "maket/ is one page: the skill and the templates name no file of maket/ but index.html${others:+: $(head -n 1 <<<"$others")}" [ -z "$others" ]
html="$(grep -ohE '[^ `(]*\.html' "$START" "$MVP_TEMPLATES"/*.md | grep -vxE 'index\.html|(.*/)?maket/index\.html' || true)"
check "no other .html page of a mock-up in the skill and the templates${html:+: $(head -n 1 <<<"$html")}" [ -z "$html" ]
SKILL_HOSTS="$(grep -oE 'the font and CDN hosts of the design \([^)]*\)' "$START" | head -n 1 | sed -E 's/.*\((.*)\)/\1/' | tr -d ' ' | tr ',' '\n' | LC_ALL=C sort | paste -sd ' ')"
# The hosts the design may load from: those the review browser of the kit let through before Orca's browser took its
# place (its allow-list is gone, the board keeps it as its own rule).
check "the design loads only from the font and CDN hosts of its own rule, over https ($SKILL_HOSTS)" \
    eval '[ "$SKILL_HOSTS" = "cdn.jsdelivr.net cdn.tailwindcss.com cdnjs.cloudflare.com code.jquery.com fonts.googleapis.com fonts.gstatic.com unpkg.com" ] && grep -qF "Anything external only over https from the font and CDN hosts of the design" "$START"'
for gone in "TMPDIR=/tmp" "keeps a socket" "the review browser lets through" "the review blocks every other host" "in a browser of its own"; do
    check "the start skill no longer says «$gone»: Orca's browser has no socket of the kit's own and no allow-list" not grep -qF -- "$gone" "$START"
done
for gone in "Claude Design" "Artifact read" "Claude page" "canvas" "Artifact tool"; do
    check "the start skill names no «$gone»" not grep -qiF -- "$gone" "$START"
done
check "no Artifact tool of Claude in the start skill: «Artifact» only as Orca's «Settings → Artifacts»" \
    eval '[ -z "$(grep -oE "\bArtifact\b" "$START")" ]'
for want in "tz.md|## Экраны" "tz.md|- Состояния: с данными — <…>; пусто — <…>; загрузка — <…>; ошибка — <…>" \
    "tz.md|- Переходы: <элемент> → «<экран>»." "tz.md|Экраны: «<экран>». Функции: Ф<n>." "tz.md|доска \`maket/index.html\`" \
    "plan.md|Кадры дизайна: \`maket/index.html\` «<название кадра>»." "decisions.md|«утверждаю» ТЗ или дизайну"; do
    check "templates/mvp/${want%%|*} has «${want#*|}»" grep -qF -- "${want#*|}" "$MVP_TEMPLATES/${want%%|*}"
done
check "templates/mvp/tz.md has no section «Макет» of HTML pages" not grep -qx "## Макет" "$MVP_TEMPLATES/tz.md"
check "templates/mvp/ hold no link: the links of Orca artifacts are public and never go into docs/mvp/" \
    not grep -qiE "https?://" "$MVP_TEMPLATES/tz.md" "$MVP_TEMPLATES/plan.md" "$MVP_TEMPLATES/decisions.md"

echo "# the interface technology: the start skill asks and fixes it, the coordinator never chooses it"
# A section of a file: the lines from the heading that matches $2 up to the next heading that matches $3.
section_of() { awk -v from="$2" -v to="$3" '$0 ~ from { f = 1; print; next } f && $0 ~ to { exit } f' "$1"; }
# The same, as one line: the lines of a wrapped Russian paragraph joined, runs of blanks as one.
flat_of() { section_of "$@" | tr '\n' ' ' | tr -s ' '; }
STEP5="$(section_of "$START" '^## 5\. ' '^## ')" STEP6="$(section_of "$START" '^## 6\. ' '^## ')"
START_RULES="$(section_of "$START" '^## Rules$' '^## ')"
# Block 3 of the questions names the interface technology; the paragraph after the blocks says when and how it is asked.
for want in "3. что входит в MVP и что нет; сроки, платформы, языки интерфейса; технология интерфейса — только в проекте, где уже стоит UI-фреймворк или пакет админ-панели (below);" \
    "**The interface technology.** Before block 3 read the project's package files — \`composer.json\`, \`package.json\` and the other manifests of its package managers — and its README, looking for an installed UI framework or admin-panel package: one that brings ready screens, panels, tables or forms of its own look" \
    "Check every candidate by the dependencies and the code before asking anything: it counts only as a dependency of the application itself, not only of a build tool, the tests or an internal preview page." \
    "Only a package that passes this check makes block 3 ask what the screens of the MVP are built on. The options come from those packages and say what each gives and how the board of step 5 looks" \
    "«Экраны на <пакет>: <что он даёт — панель, таблицы, формы, вход>; доска — в его стандартном виде»" \
    "«Свои страницы проекта (<шаблоны или фреймворк страниц из файлов пакетов>); доска — свой вид»" \
    "A question takes 2–4 answers: up to three such packages — an option for each and one for the project's own pages; more — the question names them all in its text, its options are three of them and the project's own pages, and the owner picks any other named one under «Other»." \
    "When block 3 already has four questions, this one goes in an AskUserQuestion call of its own right after it." \
    "An answer of the owner's own under «Other» — for example the package's tables and forms with the project's own navigation — is kept as it is." \
    "The answer, verbatim in \`decisions.md\` as every answer, fixes the technology of the ТЗ (step 3), the board (step 5) and the plan (step 6)." \
    "A project without such a package gets no such question: the stack is the project's, as before." \
    "In a project with such a package (checked as above), a fork of the interface technology the session notices later — while writing the ТЗ, the design or the plan" \
    "is the owner's as well: ask it (AskUserQuestion), its answer verbatim into \`decisions.md\` and into the documents as above. Never settle it yourself, and never leave it to the implementer of a task." \
    "Any other gap, in any project, goes to the owner as the questions above say: never a guess."; do
    check "the start skill's step 2 says «$want»" contains "$STEP2" "$want"
done
# The limit the options keep is the one of every question of step 2, with no follow-up question; only a package the
# check confirmed is asked about, never a doubt.
check "the options keep the 2–4 answers of every question of step 2" contains "$STEP2" "each with 2–4 concrete answers the session proposes"
for gone in "In doubt whether a package is one of these, ask." "several such packages — an option for each" \
    "or one the dependencies and the code leave in doubt" "a follow-up question offers the packages" "first their kinds"; do
    check "the start skill's step 2 no longer says «$gone»" not contains "$STEP2" "$gone"
done
check "the question comes in step 2 with block 3, before the ТЗ: no other step asks it anew" \
    eval '[ "$(grep -cF "**The interface technology.**" "$START")" = 1 ] && not contains "$STEP3$STEP5$STEP6" "makes block 3 ask"'
for want in "the interface technology, when step 2 asked about it — the owner's answer — in «Платформы, языки и сроки» of \`tz.md\`;" \
    "No design of the code beyond what the owner decided: the stack is the project's (its README and package files). What the screens are built on is the owner's answer of step 2 when there was one, never the session's choice and never left open."; do
    check "the start skill's step 3 (the ТЗ) says «$want»" contains "$STEP3" "$want"
done
# The board follows the owner's answer: the look the owner chose, on the package's parts too; the stock look only where
# the owner left it to the package.
for want in "- Each screen as the ТЗ decides its interface technology (step 2): the look the owner chose wherever the owner chose one — for the parts the package builds too, such as a setting of its menu —, and what the owner left to an installed UI framework or admin-panel package in its stock look, as the package shows it out of the box, so that the board shows what the package gives." \
    "Without that answer (no such package), a look of their own, as before."; do
    check "the start skill's step 5 (the design) says «$want»" contains "$STEP5" "$want"
done
for gone in "screens on an installed UI framework or admin-panel package drawn in its stock look — its layout, navigation" \
    "what the owner's answer puts on an installed UI framework or admin-panel package — the whole screen, or only its parts"; do
    check "the start skill's step 5 no longer draws in the stock look what the owner set otherwise: «$gone»" not contains "$STEP5" "$gone"
done
for want in "- The interface technology, when the ТЗ names it (step 2): the \`what\` of every task with screens names it as the owner decided — what its screens and their parts are built on" \
    "never leaves it to the implementer; «Сводка» of \`plan.md\` names it too." \
    "A fork of it the owner has not decided is asked first (step 2), never written into the plan as the session's own choice."; do
    check "the start skill's step 6 (the plan) says «$want»" contains "$STEP6" "$want"
done
check "the rule «The owner's words verbatim» records an advice the owner answered with its substance, never its name alone" \
    contains "$START_RULES" "When the owner answers an advice of the session — in the questions or in the conversation before them —, that question is the advice with its substance: what exactly it proposed and what it promised (for a package: which screens, panels, tables and forms it gives), never shortened to its name."
# The templates have the line in the section the skill names.
TZ_PLATFORMS="$(section_of "$MVP_TEMPLATES/tz.md" '^## Платформы, языки и сроки$' '^## ')"
PLAN_SUMMARY="$(section_of "$MVP_TEMPLATES/plan.md" '^## Сводка$' '^## ')"
# shellcheck disable=SC2034 # read by the check below (eval)
PLAN_TASK="$(section_of "$MVP_TEMPLATES/plan.md" '^### `<ключ>`' '^##')"
check "templates/mvp/tz.md: «Платформы, языки и сроки» has the line of the interface technology, only where such a package is installed" \
    contains "$TZ_PLATFORMS" "- Технология интерфейса: <только когда в проекте уже стоит UI-фреймворк или пакет админ-панели — ответ владельца:"
check "templates/mvp/tz.md: without such a package the ТЗ has no such line" contains "$TZ_PLATFORMS" "без такого пакета строки"
check "templates/mvp/plan.md: «Сводка» names the interface technology of the ТЗ" \
    contains "$PLAN_SUMMARY" "- Технология интерфейса: <из ТЗ, как решил владелец, — на чём строятся экраны; когда ТЗ её не называет, строки нет>."
check "templates/mvp/plan.md: a task's «Что сделать» names the interface technology after its frames" \
    eval 'contains "$PLAN_TASK" "Кадры дизайна: \`maket/index.html\` «<название кадра>».
  Технология интерфейса: <у задачи с экранами — из ТЗ, как решил владелец; когда ТЗ её не называет, строки нет>."'
check "templates/mvp/decisions.md: the question of an entry keeps the substance of an advice the owner answered" \
    eval 'grep -qF "совет сессии, на который ответил владелец, — с сутью: что именно он предлагал и что обещал, а не" "$MVP_TEMPLATES/decisions.md" && grep -qF "одно название;" "$MVP_TEMPLATES/decisions.md"'
# The coordinator: a choice of technology the docs do not fix is a question (step 2), never its own — a choice
# between installed packages too; a detail within the way of building fixed is the implementer's.
COORD2="$(section_of "$SKILL" '^### 2\. ' '^### ')" COORD3="$(section_of "$SKILL" '^### 3\. ' '^### ')"
COORD4="$(section_of "$SKILL" '^### 4\. ' '^### ')"
# shellcheck disable=SC2034 # read by the check below (eval)
COORD5="$(section_of "$SKILL" '^### 5\. ' '^### ')"
COORD9="$(section_of "$SKILL" '^### 9\. ' '^### ')"
for want in "- **A choice of technology is never yours.** A choice of technology is what a screen or a part of the application is built on — an installed framework or package, another installed one, or the project's own code — and whether a stock part of an installed package (its panel, a screen) is kept, replaced or removed" \
    "for example, which of two installed packages a new section is built on, an installed UI framework or admin-panel package or the project's own pages, whether the package's stock panel goes." \
    "A detail within the way of building that is already fixed — such as the setting of a filter of a stock table — is the implementer's." \
    "When the task needs a choice of technology that the issue and the docs — for a task of an MVP also \`docs/mvp/\`: the ТЗ, the plan and \`decisions.md\` — do not fix, it is such an ambiguity." \
    "Do not settle it yourself, however clear the answer looks: block (step 9) with the question and the options the project offers" \
    "under the autopilot Fable decides it (\`question\`, [references/autopilot.md](references/autopilot.md)) and the decision goes into the MVP's log." \
    "The same for such a question of a worker or such a finding of a review." \
    "Never write a choice of technology of your own into a task text (steps 3 and 4): only what the issue, the docs or a recorded answer — the issue author's comment, or «🤖 Решение по #<N>» — fixed."; do
    check "SKILL.md step 2 says «$want»" contains "$COORD2" "$want"
done
check "SKILL.md step 2 no longer limits the choice to an installed package against the project's own code" \
    not contains "$COORD2" "A choice between an installed framework or package and the project's own code"
check "SKILL.md step 2: the choice of technology right after the rule of ambiguities, as one of them" \
    eval 'grep -A1 -F "If the task is ambiguous in a way the docs do not settle, block (step 9) with a precise question instead of guessing." <<<"$COORD2" | grep -qF -- "- **A choice of technology is never yours.**"'
for want in "- **Change** — the concrete result, derived from the issue and the docs; a choice of technology only as they or a recorded answer fixed it (step 2), never your own." \
    "  - a choice of technology this task text does not fix — what a screen or a part of the application is built on (an installed package, another installed one, or the project's own code), whether a stock part of an installed package is kept, replaced or removed: ask the coordinator with the options, never choose yourself; a detail within the way of building this text fixes is yours;"; do
    check "SKILL.md step 3 (the implementer task) says «$want»" contains "$COORD3" "$want"
done
# #52: the reviewer runs no tests and reads the implementer's run with test-result (no full green run: critical and
# changes), checks the places of use of every changed name; the coordinator takes the summary of test-result as the
# marker of a report without a verdict, the adapter does not wait for a reviewer's run.
# shellcheck disable=SC1003 # the texts quote the rule's own '\'' as written
for want in "Only you send the final report: exactly once, when the review is done (except the head-mismatch stop below).»" \
    "Check by the diff that the new and changed tests prove the task's behaviour and would fail without the change; a shortcoming there is an ordinary finding.»;" \
    "the reviewed SHA; the summary of \`test-result <SHA>\` (its \`file\` and the summaries of its steps, its exit 4, or its \`test-result error: …\`); the names checked for places of use;" \
    '"tests": "<the summary of test-result <SHA>: its result file <cache>/test-results/<SHA>/….json and step summaries>"}' \
    "a place of use the change makes disagree is a finding (the places-of-use item above).»" \
    "A report without one is the review only when it names the expected HEAD SHA and has the summary of the tests — of \`test-result <SHA>\`, or of a run of \`<tests.full>\` (a reviewer started under an earlier version of this skill);" \
    '«Do not run any tests — neither the full `<tests.full>` nor a filtered run, whatever the project rules say of tests (they are the implementer'\''s): the implementer'\''s run of this commit is recorded under `<cache>/test-results/<SHA>/` by the run itself.' \
    'Read it in the project'\''s main checkout, never in this worktree, in a subshell, so that this shell stays in this worktree: `(m="$(git rev-parse --path-format=absolute --git-common-dir)" && cd -- "$(dirname -- "$m")" && ~/.local/bin/agent-queue test-result <SHA>)` (git'\''s common directory without its last part is the main checkout; a failed `git rev-parse` stops the command before `test-result`, with its own non-zero exit; the command picks the project by its directory and only reads the cache).' \
    'Every attempt the same way: exit 0 — its summary is the summary of the tests; exit 4 — no full green run of <SHA>: a `critical` finding «нет прогона тестов на <SHA>» (file and line null) and the verdict `changes`; another non-zero exit — an error of the command, not of the change and no finding: run it once more, and when the retry also ends with an exit other than 0 and 4, write `test-result error: exit <code>: <the end of its stderr>` as the summary of the tests (in the report and in `tests` of the JSON) and give the verdict on the rest.' \
    'A review whose summary of the tests is `test-result error: …` (in the report or in `tests` of its file): before acting on its verdict run `"$Q" test-result <expected SHA>` yourself and make both files of the round agree with it — by the same reviewer (same terminal), as corrected files, not a round:' \
    'as corrected files, not a round: the reviewer replaces the summary `test-result error: …` with your result in `review-r<k>.md` and in `tests` of `review-r<k>.json`, so that neither file says `test-result error` any more.' \
    'Exit 0: that summary in its place, and the verdict stays. Exit 4: `test-result <SHA>: exit 4 — нет прогона тестов на <SHA>` in its place, the `critical` finding «нет прогона тестов на <SHA>» (file and line null) added and the verdict `changes`, in both files.' \
    'Then classify the corrected file again (`review-check`); a pair of files that still says `test-result error` goes back to the reviewer the same way. Go on by the corrected verdict — on exit 4 `changes`, with the critical finding to the implementer (step 5). Another non-zero exit: run it once more (its exit classified the same way), then block (step 9) with the error — an error of the command is never a finding and never «no run».' \
    '- «Places of use: for every changed name visible from outside — a function, command, option, config key, field of a JSON answer, exit code, label, text of a 🤖 comment or another text that is searched for or parsed somewhere — find every place in the whole tree of <SHA> that uses or parses it, from the root of this worktree and with the name as a literal pattern, `(r="$(git rev-parse --show-toplevel)" && git -C "$r" grep -n -F -e <name> <SHA> --)` (a failed `git rev-parse` stops it before the search) with `<name>` one shell word in single quotes, every `'\''` in it as `'\''\'\'''\''` (`'\''"$Q" test-result'\''`, `'\''the owner'\''\'\'''\''s answer'\''`), so that the shell hands it to git exactly as written (calls, tests, README and docs, the skill and its references, templates, other scripts), and check that it agrees with the change.'; do
    check "SKILL.md step 4 (#52) says «$want»" contains "$COORD4" "$want"
done
for gone in '`cd <M> &&' '(cd -- "<M>"' '(cd -- "$(dirname "$(git' 'git -C "$(git rev-parse --show-toplevel)"' 'with `<M>` the path of `$M`' '-e "<name>"' 'and sets the verdict `changes` in both files. Then classify' 'the reviewer writes that summary into' 'failing again, write' "name it in the report as a \`critical\` finding too" "after \`<tests.full>\` has finished" "- run the full \`<tests.full>\`" "the summary lines of \`<tests.full>\`" "path of your run's result file"; do
    check "SKILL.md step 4 (#52) no longer says «$gone»" not contains "$COORD4" "$gone"
done
check "the adapter: a reviewer's report without a verdict is the review with the summary of test-result or of a run of <tests.full>, no run of its own to wait for (#52)" \
    contains "$(cat "$ADAPTER")" 'without one it is the review only when it names the expected HEAD SHA and the summary of the tests — of `test-result <SHA>` or of a run of `<tests.full>` (a reviewer started under an earlier version of the skill); a reviewer now runs no tests, so never wait for a run of its own. A summary `test-result error: …`: before its verdict, SKILL step 4 — your own `test-result`, then corrected files from the same reviewer (`H2`), not a round, your result in place of `test-result error: …` in both files: its summary on exit 0; on exit 4 its exit 4, the `critical` finding and `changes`; neither corrected file says `test-result error` any more.'
COORD6="$(section_of "$SKILL" '^### 6\. ' '^### ')"
check "SKILL.md step 6.2: the fast path compares the branch with reviewed_sha of the approving review, not a SHA the review tested (#52)" \
    contains "$COORD6" "equals \`reviewed_sha\` of the accepted approving review, that is the tested SHA (\`merge\` checks its full green run): go to 5."
check "SKILL.md step 6 no longer speaks of the SHA the approving review tested (#52)" not contains "$COORD6" "the SHA the approving review tested"
check "SKILL.md step 4: the reviewer reports a choice of technology the docs do not fix as a major finding, a detail within the way of building not" \
    contains "$COORD4" "- «A choice of technology the change makes that the issue and the docs do not fix — what a screen or a part of the application is built on (an installed package, another installed one, or the project's own code), whether a stock part of an installed package is kept, replaced or removed — is a \`major\` finding, whatever this task text says of it: only the owner can settle it, so name it with the options. A detail within the way of building the issue and the docs fix is no such finding.»;"
# Step 4: whatever the verdict or severity, such a finding goes to step 9 (a question) before anything else is done with
# the review — never to the implementer as a fix, never past an approve to the merge; step 5 is as before.
for want in "A choice of technology in a review: before anything else is done with an accepted review — \`approve\` or \`changes\`, whatever the severity — every finding that is a choice of technology the issue, the docs and the recorded answers do not fix (step 2) goes to step 9 first, never to the implementer as a fix and never past an \`approve\` to the merge" \
    "in normal mode the task blocks, its comment naming the round's other findings too; under the autopilot Fable decides it as a \`question\` of its own, in any round ([references/autopilot.md](references/autopilot.md))." \
    "Once it is decided, the implementer gets the decision with the round's other findings (step 5), and the next round reviews the change against it." \
    "A finding that the change departs from a choice already fixed is an ordinary finding."; do
    check "SKILL.md step 4 says «$want»" contains "$COORD4" "$want"
done
check "SKILL.md step 4: the rule comes after the verdict is accepted, before step 5" \
    eval '[[ "$COORD4" == *"Only after an accepted verdict check that the worktree is unchanged"*"A choice of technology in a review: before anything else is done with an accepted review"* ]]'
check "SKILL.md step 5 gives the findings to the implementer as before: the choice of technology left step 4 already" \
    eval 'contains "$COORD5" "On \`changes\`, give all findings to the **same** implementer (it keeps its context;" && not contains "$COORD5" "first take out every finding"'
check "SKILL.md step 9 blocks on a choice of technology the docs do not fix" \
    contains "$COORD9" "Use when: a question the issue and docs cannot answer (a choice of technology they do not fix too, step 2);"
for want in "| a question the issue and docs cannot answer (step 2, a worker's question), a choice of technology they do not fix included | Fable decides (\`question\`, below)." \
    "- A choice of technology the plan did not fix (SKILL step 2 — what a screen or a part of the application is built on: an installed package, another installed one, or the project's own code; whether a stock part of an installed package is kept, replaced or removed) is a \`question\` for Fable like any other, never settled by you" \
    "The task texts get Fable's decision as \`decide\` logged it, never a choice of your own." \
    "Found by a review — in any round, rounds 4–6 included, and whatever its verdict — it is a \`question\` of its own first (SKILL step 4), with the limits of every \`question\` — the \`owner_only\` rule, looping —, never a part of the \`review\` decision, which covers only the findings left: «Fable is not asked again» below is about \`review\` only." \
    "a finding that is a choice of technology the docs do not fix is not one of them: it went to Fable as a \`question\` first (SKILL step 4). No finding left: Fable is not asked about the review and there is no \`review\` decision — skip 2, and rounds 4–6 review the change against the recorded \`question\`." \
    "Fable is not asked again, not even about new findings of rounds 4–6. That is the \`review\` decision: a choice of technology found in these rounds is a \`question\` of its own (above)."; do
    check "references/autopilot.md says «$want»" grep -qF -- "$want" "$KIT_ROOT/skill/agent-queue/references/autopilot.md"
done
# docs/autopilot.md and README say the same (their paragraphs wrapped: read as one line).
DOCS_START="$(flat_of "$KIT_ROOT/docs/autopilot.md" '^## Навык старта$' '^## ')"
DOCS_COORD="$(flat_of "$KIT_ROOT/docs/autopilot.md" '^## Координатор под автопилотом$' '^## ')"
for want in "UI-фреймворк или пакет админ-панели — с готовыми экранами, панелями, таблицами или формами своего вида" \
    "сессия сначала проверяет его по зависимостям и коду: считается только зависимость самого приложения, а не только сборки, тестов или внутренней страницы предпросмотра." \
    "Только для пакета, прошедшего проверку, в третьем блоке ещё вопрос о технологии интерфейса: на чём строятся экраны MVP." \
    "В вопросе 2–4 ответа: до трёх пакетов — вариант на каждый и свои страницы; больше — текст вопроса называет все, варианты — три из них и свои страницы, любой другой названный пакет владелец выбирает через «Other»" \
    "Свой ответ владельца (например, таблицы и формы пакета при своей навигации проекта) остаётся как есть." \
    "Без такого пакета вопроса нет," "закрепляет технологию в ТЗ, на доске и в плане." \
    "В проекте с таким пакетом развилку технологии, которую сессия заметила позже" "любой другой пробел в любом проекте — обычным вопросом, никогда не догадкой." \
    "каждый экран — по решению владельца в ТЗ: вид, который выбрал владелец, — везде, где он его выбрал, и у частей, которые строит пакет (например, настройка его меню), а то, что владелец оставил установленному UI-фреймворку или пакету админ-панели, — в стандартном виде пакета" \
    "называет её, как решил владелец, а сводка плана — тоже; исполнителю выбор не оставляется." \
    "Совет сессии, на который владелец ответил, записывается с сутью"; do
    check "docs/autopilot.md, «Навык старта», says «$want»" contains "$DOCS_START" "$want"
done
for want in "на каком из двух установленных пакетов делать новый раздел" \
    "координатор не делает сам и своего выбора в задания исполнителю и ревьюеру не пишет (шаг 2 навыка): это вопрос, как другие неясности." \
    "Подробность внутри уже закреплённого способа (например, настройка фильтра стандартной таблицы) — дело исполнителя." \
    "Под автопилотом такой выбор решает Fable с записью в журнал #E, без автопилота задача блокируется вопросом владельцу." \
    "Такое замечание — при любом вердикте и любой важности — координатор раньше всего остального отдаёт на вопрос (шаг 4 навыка), а не исполнителю на правку и не на мерж после \`approve\`" \
    "разбор ревью — только об остальных замечаниях, а не осталось ни одного — разбора нет, раунды 4–6 сверяют изменения с решением по вопросу)"; do
    check "docs/autopilot.md, «Координатор под автопилотом», says «$want»" contains "$DOCS_COORD" "$want"
done
README_FLAT="$(tr '\n' ' ' <"$KIT_ROOT/README.md" | tr -s ' ')"
for want in "Приняты 23.11.2026 (#37, технология интерфейса" "проверенный по зависимостям и коду), навык спрашивает, на чём строить экраны" \
    "доска (вид, который выбрал владелец, — и у частей пакета; то, что он оставил пакету, — в стандартном виде пакета)" \
    "на каком из двух пакетов делать новый раздел" "подробность внутри закреплённого способа (настройка фильтра стандартной таблицы) — дело исполнителя" \
    "Своего выбора координатор в задания не пишет" "ревьюер пишет его замечанием \`major\`, и такое замечание при любом вердикте идёт не исполнителю на правку и не на мерж, а сначала вопросом (шаг 4 навыка)"; do
    check "README says «$want»" contains "$README_FLAT" "$want"
done

echo "# the start skill: every showing an Orca artifact, run by the Orca executable"
for want in "\`O\` is the Orca executable — \`ORCA_CLI_COMMAND\` when it is set (Orca sets it in its terminals), otherwise \`orca-ide\`; never a bare \`orca\`: on Linux outside an Orca terminal that is GNOME's screen reader." \
    "the first showing meets its refusal (step 4)" \
    "Exit 1, \`Orca FAILED\` under Orca's answer: naming \`sharing_unavailable_on_host\` — a headless Orca server, with no Orca account to publish from: tell the owner to run \`/agent-queue-start\` from the Orca desktop app, and stop." \
    "Only the commit the last review saw is published, byte for byte, with no edit between that review and the publishing; the owner's answer refers to that commit." \
    "Orca records a shared file by its path: a showing updates the artifact Orca has a record of, and shares the file only when Orca has none — so the link stays the same." \
    "A share makes the public artifact first and records the path after it: one cut off in between leaves a public link Orca has no record of — the next share of the path finishes it, at the same link with no second artifact, but \`unshare\` does not see it." \
    "So before a share the block marks it as started (\`\$R/sharing/<file>\`, the write checked), and the take-down (step 7) counts a marked file without Orca's record as unconfirmed, never as not published." \
    "also one a filter or a line-end conversion of the project's \`.gitattributes\` hides from git" \
    "a share cut off (Orca stopped or the connection broke during it): its mark stays; run the block once more — Orca's next share of the path finishes the one cut off, at the same link with no second artifact." \
    "Exit 1, \`ERROR:\` — git failed, or the mark could not be written: nothing published" \
    "Exit 0, \`updated:\` or \`shared:\` — Orca's JSON above it names the public link (\`result.shareUrl\`)" \
    "Exit 4, \`NOT REVIEWED:\` — nothing goes out unreviewed" "such a file goes in with \`git -C \"\$W\" add -f\`" \
    "Exit 2, \`FAILED:\` — Orca's error above it names the reason" "Exit 1, \`ERROR:\` — git failed" \
    "\`artifact_sharing_disabled\`: publishing is off in this Orca, and only the owner turns it on — tell them to enable Settings → Artifacts → «Allow publishing public artifact links» and wait for their word; then run the block once more. Never retry it in a loop." \
    "\`sharing_unavailable_on_host\`: a headless Orca server — tell the owner to run the start from the Orca desktop app, and stop" \
    "an update that finds the artifact gone (the owner deleted it in Orca's artifacts panel)" \
    "the skill gives it to the owner in the chat, never writes it into \`docs/mvp/\`, an issue or a commit" \
    "Take the links down: after the answer to the launch question and before the worktree goes. Orca finds an artifact by the path of its file, so every path of a showing is taken down, whatever was published; a file Orca has no record of counts as not published only when no share of it was started — its mark (step 4) is not there, and \`\$R/sharing\` can be read." \
    "Several outcomes at once: the exit is the first of 2, 3 and 1 that applies — act on every line. Whatever it reports, go on with item 3" \
    "Exit 0: none of the start's links is open: each file \`taken down:\`, or \`not published:\` — Orca has no record of it, and no share of it was started." \
    "Exit 2, \`STILL PUBLIC:\` under Orca's error: tell the owner which links are still open — they can delete them in Orca's artifacts panel" \
    "Exit 3, \`UNCONFIRMED:\` — Orca has no record of that file, but a share of it was started and cut off between the public link and Orca's record of it (or the marks cannot be read): its link may be public. Tell the owner to look for the file in Orca's artifacts panel" \
    "The mark stays until the owner says it is gone, or was never there: then \`rm -f -- \"\$R/sharing/<mark>\"\`" \
    "Exit 1, \`ERROR:\` — a link taken down, but its mark not removed" \
    'Again: first take down the links of the earlier start (the block of step 7, item 2 — it needs the paths and `R` only, so it works without `W` too; what it reports, the owner hears before anything is removed), then `git -C "$M" worktree remove --force "$W"`' \
    'commit, the links taken down (item 2), then `git -C "$M" worktree remove "$W"`' \
    "2. Take the links down: after the answer to the launch question" '3. `git -C "$W" push origin mvp/spec`, never forced.'; do
    check "the start skill says «$want»" grep -qF -- "$want" "$START"
done
check "no list of the shared files of its own: Orca's record of the path decides, R keeps only the marks of shares started" not grep -qF 'R/shared' "$START"
mapfile -t ORCA_CALLS < <(grep -oE '[^ (`]+ artifacts (share|update|unshare|list|delete)' "$START")
check "the start skill runs artifacts list, share, update and unshare, each as \"\$O\" (${ORCA_CALLS[*]})" \
    eval '[ -z "$(printf "%s\n" "${ORCA_CALLS[@]}" | grep -v "^\"\$O\" artifacts ")" ] && [ "$(printf "%s\n" "${ORCA_CALLS[@]}" | sed "s/.* //" | sort -u | paste -sd " ")" = "list share unshare update" ]'
bare="$(grep -nE '(^|[^-a-zA-Z_./])orca ' "$START" || true)"
check "no bare orca command in the start skill${bare:+: $(head -n 1 <<<"$bare")}" [ -z "$bare" ]
# The ```bash blocks of the start skill, de-indented, each followed by a line «@@END@@».
blocks() {
    awk '/^ *```bash$/ { f = 1; match($0, /^ */); ind = RLENGTH; next } f && /^ *```$/ { f = 0; print "@@END@@"; next }
        f { print substr($0, ind + 1) }' "$START"
}
O_LINE='O="${ORCA_CLI_COMMAND:-orca-ide}"'
using=0 missing=0 block=""
while IFS= read -r line; do
    if [ "$line" != "@@END@@" ]; then block+="$line"$'\n'; continue; fi
    if contains "$block" '"$O"'; then
        using=$((using + 1))
        contains "$block" "$O_LINE" || missing=$((missing + 1))
    fi
    block=""
done < <(blocks)
check "every Bash block that runs \"\$O\" sets $O_LINE itself ($using blocks, $missing without)" eval '[ "$using" = 3 ] && [ "$missing" = 0 ]'
check "both refusals of publishing named: sharing_unavailable_on_host in the checks and at the showing, artifact_sharing_disabled at the showing" \
    eval 'contains "$(awk "/^## 1\\. /{f=1} /^## 2\\. /{f=0} f" "$START")" sharing_unavailable_on_host && contains "$STEP4" sharing_unavailable_on_host && contains "$STEP4" artifact_sharing_disabled'
# shellcheck disable=SC2034 # read by the checks below (eval)
STEP7="$(awk '/^## 7\. / { f = 1 } /^## 8\. / { f = 0 } f' "$START")"
# lines_of <text>: the numbers of the lines of step 7 that hold the text.
lines_of() { { grep -nF -- "$1" <<<"$STEP7" || true; } | cut -d: -f1 | paste -sd ' '; }
DOWN_LINES="$(lines_of 'Take the links down' | cut -d' ' -f1) $(lines_of '"$O" artifacts unshare' | cut -d' ' -f1)"
ASK_LINE="$(lines_of "«Запустить MVP без остановки?»" | cut -d' ' -f1)"
REMOVE_LINES="$(lines_of 'git -C "$M" worktree remove "$W"')"
PUSH_LINE="$(lines_of 'git -C "$W" push origin mvp/spec' | cut -d' ' -f1)" ENQUEUE_LINE="$(lines_of '"$Q" enqueue-plan --autopilot' | cut -d' ' -f1)"
# after <a> <b>...: every line number after the first is greater than it.
after() { local first="$1" n; shift; [ "$#" -gt 0 ] || return 1; for n in "$@"; do [ "$first" -lt "$n" ] || return 1; done; }
# shellcheck disable=SC2086 # the lists of line numbers are split on purpose
check "the links taken down right after the launch question, before the push, enqueue-plan and each removal of the worktree (question $ASK_LINE, take-down $DOWN_LINES, push $PUSH_LINE, enqueue-plan $ENQUEUE_LINE, removals $REMOVE_LINES)" \
    eval '[ "$(wc -w <<<"$ASK_LINE $DOWN_LINES $PUSH_LINE $ENQUEUE_LINE")" = 5 ] && after $ASK_LINE $DOWN_LINES && after ${DOWN_LINES##* } $PUSH_LINE $ENQUEUE_LINE $REMOVE_LINES'

echo "# the start skill: the stand of the acceptance and the driver's automation of a launch with the autopilot"
# Before the question: the stand checked (or the owner's key read) and the driver's automation read; after «Да» and the
# push: init and the check of the driver, then the stand written, then enqueue-plan --autopilot.
STAND_CONFIG_LINE="$(lines_of '"$Q" config autopilot.app' | cut -d' ' -f1)"
STAND_CHECK_LINE="$(lines_of '"$Q" autopilot stand check "$R/stand.json"' | cut -d' ' -f1)"
DRIVER_LINES="$(lines_of '"$Q" autopilot automation --check')"
INIT_LINE="$(lines_of '"$Q" init' | cut -d' ' -f1)"
SAVE_LINE="$(lines_of '"$Q" autopilot stand save "$R/stand.json"' | cut -d' ' -f1)"
# shellcheck disable=SC2086 # the lists of line numbers are split on purpose
check "before the question: the owner's key read, the stand checked, the driver's automation read (key $STAND_CONFIG_LINE, check $STAND_CHECK_LINE, driver $DRIVER_LINES, question $ASK_LINE)" \
    eval '[ "$(wc -w <<<"$STAND_CONFIG_LINE $STAND_CHECK_LINE $DRIVER_LINES")" = 4 ] && after $STAND_CONFIG_LINE $STAND_CHECK_LINE && after ${DRIVER_LINES%% *} $ASK_LINE && after $STAND_CHECK_LINE $ASK_LINE'
# shellcheck disable=SC2086 # the lists of line numbers are split on purpose
check "after «Да» and the push: init, the check of the driver, the stand written, then enqueue-plan --autopilot (push $PUSH_LINE, init $INIT_LINE, check ${DRIVER_LINES##* }, save $SAVE_LINE, enqueue-plan $ENQUEUE_LINE)" \
    eval '[ "$(wc -w <<<"$INIT_LINE $SAVE_LINE")" = 2 ] && after $PUSH_LINE $INIT_LINE && [ "$INIT_LINE" = "${DRIVER_LINES##* }" ] && after $INIT_LINE $SAVE_LINE && after $SAVE_LINE $ENQUEUE_LINE'
# The ```bash block of the start skill that runs the stand check.
# shellcheck disable=SC2034 # read by the check below (eval)
STAND_BLOCK="$(awk '/^ *```bash$/ { f = 1; body = ""; next } f && /^ *```$/ { f = 0; if (body ~ /autopilot stand check/) { print body; exit } next }
    f { body = body $0 "\n" }' "$START")"
check "the stand check runs in a Bash block of its own, which sets M, Q and R and runs it in the main checkout" \
    eval 'contains "$STAND_BLOCK" "M=\"<main checkout>\"; Q=\"\$HOME/.local/bin/agent-queue\"; R=\"<cache>/mvp-start\"" && contains "$STAND_BLOCK" "cd \"\$M\" && \"\$Q\" autopilot stand check \"\$R/stand.json\""'
AUTOPILOT_HELP="$(bash "$AQ" autopilot --help)"
for synopsis in "agent-queue autopilot automation [--check]" "agent-queue autopilot stand check <app-file> [--wait <seconds>]" \
    "agent-queue autopilot stand save <app-file>"; do
    check "the help of autopilot has «$synopsis», as the start skill runs it" grep -qxF -- "$synopsis" <<<"$AUTOPILOT_HELP"
done
for want in 'the stand of the acceptance (`autopilot.app` of the config) and the driver'"'"'s automation — the skill sees to itself at the launch question (step 7)' \
    'checks a stand of the acceptance in a worktree of the check (step 7)' \
    'of `config.json` it writes only the key `autopilot.app` — the stand its check passed, none the owner wrote — in step 7, item 5, after the owner'"'"'s «Да» to the launch question.' \
    '`"$Q" config autopilot.app`: not `null` — the owner'"'"'s key: its `url` goes into the summary, nothing more.' \
    'Check it, in a Bash call run in the background (`run_in_background: true`' \
    'never the port of the owner'"'"'s stack or of another checkout of the project' \
    '`up` makes the data ready first — migrations, seed — and only then starts the app' \
    'what the stand writes into the worktree is ignored by git' \
    'and check it again, three times at most.' \
    '«Да» launches without it, as before — the driver blocks the «MVP» issue at the acceptance until the owner adds the key.' \
    'Exit 4, `state` `missing` (a project connected before `agent-queue init` created it): the summary says that «Да» creates it' \
    'Exit 4, `state` `disabled`: the owner turned it off, and only the owner turns it on' \
    'the stand of the acceptance — its commands, `url` and the check, the owner'"'"'s key, or why there is none — and the driver'"'"'s automation' \
    '4. «Да» only — the driver: in `$M`, `"$Q" init` (it creates only what is missing — the driver'"'"'s automation among them —, never enables an automation the owner disabled and commits nothing' \
    'Exit 4 or 1: nothing is enqueued — the autopilot is not launched without its driver.' \
    'and keep `W`: the start continues from here (step 2). Once the owner has fixed it, run this item again.' \
    'When the owner answers «В обычную очередь» instead: that answer verbatim into `decisions.md`, commit and `<SHA>` as in item 1, the push of item 3, then item 6 without `--autopilot`.' \
    '5. «Да» only, when the stand check passed (exit 0 above) and the config has no `autopilot.app`' \
    'Exit 2: a coordinator holds the merge lock — run it again in a minute.' \
    'tell the owner and give the key as text to add by hand' \
    'The launch goes on either way: without the key the driver blocks the «MVP» issue at the acceptance until the owner adds it.'; do
    check "the start skill says «$want»" grep -qF -- "$want" "$START"
done
check "the stand check and the driver are for «Да» only: «В обычную очередь» needs neither" \
    grep -qF '«В обычную очередь» needs neither.' "$START"

echo "# the start skill: its Orca blocks run as written, with fake Orca CLIs"
# block_with <text>: the first ```bash block of the start skill holding the text, de-indented.
block_with() {
    awk -v want="$1" '/^ *```bash$/ { f = 1; match($0, /^ */); ind = RLENGTH; body = ""; next }
        f && /^ *```$/ { f = 0; if (index(body, want)) { printf "%s", body; exit } next }
        f { body = body substr($0, ind + 1) "\n" }' "$START"
}
OB="$T/orca"
mkdir -p "$OB/bin" "$OB/shim" "$OB/bare" "$OB/tools" "$OB/gitfail"
mkdir -p "$OB/state/records" "$OB/state/intents" "$OB/state/server" "$OB/state/artifacts"
echo 0 >"$OB/state/created"
# A fake Orca CLI answering `artifacts … --json` as Orca does (its CLI handlers and artifact service): it logs «<its
# path>: <arguments>» to FAKE_ORCA_CALLS and keeps in FAKE_ORCA_STATE what Orca and its service keep. A share goes in
# Orca's stages: the create intent of the path (intents/), the public artifact — the service makes one per intent's
# idempotency key (server/, artifacts/<slug> holds what it shows) —, then the path's record (records/), then the intent
# goes; a share of a path whose intent is left resumes it, so no second artifact. FAKE_ORCA_CRASH=after-create stops
# Orca between the public artifact and the record. An update or unshare needs the path's record — only the record, not
# an intent («This file has not been shared from the active Orca profile.»); an unshare never reads the file. Arguments
# matching the glob FAKE_ORCA_FAIL fail with the code FAKE_ORCA_CODE before anything changes. Errors as the CLI prints
# them: indented JSON on stdout, exit 1.
cat >"$OB/fake-orca" <<'STUB'
#!/usr/bin/env bash
printf '%s: %s\n' "$0" "$*" >>"$FAKE_ORCA_CALLS"
S="$FAKE_ORCA_STATE"
fail() { printf '{\n  "id": "local",\n  "ok": false,\n  "error": {\n    "code": "%s",\n    "message": "%s"\n  }\n}\n' "$1" "$2"; exit 1; }
# shown <slug>: the JSON of a share or update.
shown() { printf '{\n  "id": "local",\n  "ok": true,\n  "result": {\n    "artifact": {\n      "slug": "%s"\n    },\n    "shareUrl": "https://artifacts.example.invalid/%s"\n  }\n}\n' "$1" "$1"; }
# the pattern is a glob, unquoted
if [ -n "${FAKE_ORCA_FAIL:-}" ] && [[ "$*" == $FAKE_ORCA_FAIL ]]; then fail "${FAKE_ORCA_CODE:-runtime_error}" "Refused on purpose."; fi
key="$(printf '%s' "${3:-}" | md5sum | cut -d' ' -f1)"
record="$S/records/$key" intent="$S/intents/$key"
case "$1 ${2:-}" in
    "artifacts list") echo '{"id":"local","ok":true,"result":{"artifacts":[],"nextCursor":null}}' ;;
    "artifacts share")
        [ -f "$3" ] || fail invalid_argument "Artifact file was not found or is not a file."
        [ -f "$intent" ] || echo "idem-$key-$(cat "$S/created")" >"$intent"
        idem="$(cat "$intent")"
        if [ -f "$S/server/$idem" ]; then
            slug="$(cat "$S/server/$idem")"
        else
            n=$(($(cat "$S/created") + 1))
            echo "$n" >"$S/created"
            slug="a$n"
            echo "$slug" >"$S/server/$idem"
        fi
        cp -- "$3" "$S/artifacts/$slug"
        [ "${FAKE_ORCA_CRASH:-}" != after-create ] || fail runtime_unavailable "Orca stopped before it answered."
        echo "$slug" >"$record"
        rm -- "$intent"
        shown "$slug" ;;
    "artifacts update")
        [ -f "$3" ] || fail invalid_argument "Artifact file was not found or is not a file."
        [ -f "$record" ] || fail runtime_error "This file has not been shared from the active Orca profile."
        cp -- "$3" "$S/artifacts/$(cat "$record")"
        shown "$(cat "$record")" ;;
    "artifacts unshare")
        [ -f "$record" ] || fail runtime_error "This file has not been shared from the active Orca profile."
        rm -f -- "$S/artifacts/$(cat "$record")"
        rm -- "$record"
        echo '{"id":"local","ok":true,"result":{"deleted":true}}' ;;
    *) fail invalid_argument "Unknown command." ;;
esac
STUB
# GNOME's screen reader, where a bare `orca` lands outside an Orca terminal: it must never run.
printf '#!/bin/sh\nprintf "%%s: %%s\\n" "$0" "$*" >>"$FAKE_ORCA_CALLS"\nexit 1\n' >"$OB/bare/orca"
# A git that fails (exit 128) on the calls whose arguments match the glob FAKE_GIT_FAIL, the real one otherwise.
cat >"$OB/gitfail/git" <<STUB
#!/usr/bin/env bash
# the pattern is a glob, unquoted
if [ -n "\${FAKE_GIT_FAIL:-}" ] && [[ "\$*" == \$FAKE_GIT_FAIL ]]; then echo "fatal: broken on purpose" >&2; exit 128; fi
exec "$(command -v git)" "\$@"
STUB
chmod +x "$OB/fake-orca" "$OB/bare/orca" "$OB/gitfail/git"
cp "$OB/fake-orca" "$OB/shim/orca"
cp "$OB/fake-orca" "$OB/bin/orca-ide"
cp "$OB/bare/orca" "$OB/bin/orca"
ln -s "$(command -v bash)" "$OB/tools/bash"
# orca_run <block> [<variable>=<value>...]: the block as a Claude Code Bash call runs it (bash -c, no errexit), the fake
# Orca CLIs of $OB/bin first in PATH (ORCA_PATH replaces the whole PATH) and no ORCA_CLI_COMMAND unless given; OUT
# (stdout and stderr), CODE, CALLS (the calls of every Orca CLI) and SAID: the calls and the output on one line, for the
# names of the checks.
orca_run() {
    local block="$1"
    shift
    : >"$OB/calls"
    CODE=0
    OUT="$(env -u ORCA_CLI_COMMAND -u FAKE_ORCA_FAIL -u FAKE_ORCA_CODE -u FAKE_ORCA_CRASH -u FAKE_GIT_FAIL \
        PATH="${ORCA_PATH:-$OB/bin:/usr/local/bin:/usr/bin:/bin}" FAKE_ORCA_CALLS="$OB/calls" FAKE_ORCA_STATE="$OB/state" \
        GIT_CEILING_DIRECTORIES="$T" "$@" bash -c "$block" 2>&1)" || CODE=$?
    CALLS="$(cat "$OB/calls")"
    SAID="$(printf '%s | %s' "$CALLS" "$OUT" | tr '\n' ' ')"
}
# records, public: how many paths Orca has a record of, how many artifacts are public; created: how many it made.
records() { find "$OB/state/records" -type f | wc -l; }
public() { find "$OB/state/artifacts" -type f | wc -l; }
created() { cat "$OB/state/created"; }
SHIM="$OB/shim/orca"
LIST_BLOCK="$(block_with '"$O" artifacts list --json')"
check "step 1 has the block that lists the artifacts" contains "$LIST_BLOCK" "$O_LINE"
orca_run "$LIST_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "step 1 in an Orca terminal: ORCA_CLI_COMMAND lists the artifacts — exit 0, «Orca: ok» and not the list, no other Orca CLI run ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "Orca: ok" ] && [ "$CALLS" = "$SHIM: artifacts list --json" ]'
orca_run "$LIST_BLOCK"
check "step 1 without ORCA_CLI_COMMAND: orca-ide lists them — exit 0, the bare orca first in PATH never runs ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "Orca: ok" ] && [ "$CALLS" = "$OB/bin/orca-ide: artifacts list --json" ]'
orca_run "$LIST_BLOCK" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts list*" FAKE_ORCA_CODE=sharing_unavailable_on_host
check "step 1 on a headless Orca server: exit 1, Orca's error naming sharing_unavailable_on_host, then «Orca FAILED» ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "\"code\": \"sharing_unavailable_on_host\"" && [ "$(tail -n 1 <<<"$OUT")" = "Orca FAILED" ]'
# No Orca CLI at all: a PATH of the fake bare orca and bash only, so that no real Orca on the machine is ever reached.
ORCA_PATH="$OB/bare:$OB/tools" orca_run "$LIST_BLOCK"
check "step 1 with no Orca CLI: exit 1, «Orca FAILED», and the bare orca is not run in its place ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "orca-ide: command not found" && [ "$(tail -n 1 <<<"$OUT")" = "Orca FAILED" ] && [ -z "$CALLS" ]'

# The showing: the block of step 4, its placeholders filled, in a worktree of mvp/spec with docs/mvp/ committed.
SHOW_BLOCK="$(block_with '"$O" artifacts share')"
check "step 4 has the showing block" eval 'contains "$SHOW_BLOCK" "W=\"<cache>/mvp-spec\"; R=\"<cache>/mvp-start\"; $O_LINE; F=\"<file>\"; C=\"<commit>\""'
SC="$T/start-cache" SW="$T/start-cache/mvp-spec" SR="$T/start-cache/mvp-start"
mkdir -p "$SW/docs/mvp" "$SR"
git init -q -b mvp/spec "$SW"
printf '# ТЗ MVP: Запись в кофейню\n\nСтатус: черновик\n' >"$SW/docs/mvp/tz.md"
git -C "$SW" add docs
git -C "$SW" commit -q -m "ТЗ — показ 1, раунд 1"
# show <file> <commit> [<cache>]: the showing block filled for them.
show() { local b="${SHOW_BLOCK//<cache>/${3:-$SC}}"; b="${b//<file>/$1}"; printf '%s' "${b//<commit>/$2}"; }
# reviewed_as <slug> <commit> <file>: the public artifact shows the file of the commit, byte for byte.
reviewed_as() { cmp -s "$OB/state/artifacts/$1" <(git -C "$SW" show "$2:docs/mvp/$3"); }
# marks: the names of the marks of shares started, on one line.
marks() { if [ -d "$SR/sharing" ]; then find "$SR/sharing" -mindepth 1 -maxdepth 1 -printf '%f\n' | LC_ALL=C sort | paste -sd ' '; fi; }
R1="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show tz.md "$R1")" ORCA_CLI_COMMAND="$SHIM"
check "the first showing of tz.md: exit 0, an update Orca has no record for, then a share, marked as started first; the link in the output; the reviewed file public ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$(printf "%s\n" "$SHIM: artifacts update $SW/docs/mvp/tz.md --json" "$SHIM: artifacts share $SW/docs/mvp/tz.md --json")" ] && contains "$OUT" "\"shareUrl\": \"https://artifacts.example.invalid/a1\"" && [ "$(tail -n 1 <<<"$OUT")" = "shared: docs/mvp/tz.md" ] && [ "$(marks)" = tz.md ] && reviewed_as a1 "$R1" tz.md'
orca_run "$(show tz.md "$R1")" ORCA_CLI_COMMAND="$SHIM"
check "the next showing of tz.md: exit 0, an update of the same artifact, no second one ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/tz.md --json" ] && contains "$OUT" "artifacts.example.invalid/a1" && [ "$(tail -n 1 <<<"$OUT")" = "updated: docs/mvp/tz.md" ] && [ "$(created)" = 1 ]'
printf '\nПравка после ревью.\n' >>"$SW/docs/mvp/tz.md"
orca_run "$(show tz.md "$R1")" ORCA_CLI_COMMAND="$SHIM"
check "an edit after the review, not committed: exit 4, «NOT REVIEWED», nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && contains "$OUT" "NOT REVIEWED: docs/mvp/tz.md is not the file of $R1, the commit of the last review: nothing published" && [ -z "$CALLS" ]'
git -C "$SW" commit -q -am "правка без ревью"
orca_run "$(show tz.md "$R1")" ORCA_CLI_COMMAND="$SHIM"
check "an edit after the review, committed: exit 4, nothing published ($CODE: $SAID)" eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ]'
# Names git cannot resolve to a commit (exit 1 of rev-parse --verify -q): a review refusal, not an error of git.
for commit in HEAD "<commit>" mvp/spec deadbeefdeadbeef "$(git -C "$SW" rev-parse "HEAD^{tree}")"; do
    orca_run "$(show tz.md "$commit")" ORCA_CLI_COMMAND="$SHIM"
    check "«$commit» in place of the SHA of the commit the review saw: exit 4, nothing published ($CODE: $SAID)" eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ]'
done
R2="$(git -C "$SW" rev-parse HEAD)"
# A git that fails (exit 128) only where the block resolves the SHA of the review, every other git call as usual.
ORCA_PATH="$OB/gitfail:$OB/bin:/usr/local/bin:/usr/bin:/bin" orca_run "$(show tz.md "$R2")" ORCA_CLI_COMMAND="$SHIM" \
    FAKE_GIT_FAIL="-C $SW rev-parse --verify -q $R2^{commit}"
check "git failing only on the resolution of the reviewed SHA: exit 1, «ERROR», never «NOT REVIEWED», nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "broken on purpose" && [ "$(tail -n 1 <<<"$OUT")" = "ERROR: git failed in $SW: nothing published" ] && not contains "$OUT" "NOT REVIEWED" && [ -z "$CALLS" ]'
orca_run "$(show tz.md "${R2:0:12}")" ORCA_CLI_COMMAND="$SHIM"
check "the edit reviewed (a short SHA of its commit): exit 0, updated at the same link, the new version public ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/tz.md --json" ] && [ "$(tail -n 1 <<<"$OUT")" = "updated: docs/mvp/tz.md" ] && reviewed_as a1 "$R2" tz.md'
# What git compares passes the project's .gitattributes, what Orca publishes is the bytes of the file. A clean filter
# that drops the lines «# local: …» on their way into git hides such a line added after the review: git add (as every
# round commits) has nothing to commit, git status is clean, and git's hash of the file is the reviewed blob.
printf 'docs/mvp/*.md filter=droplocal\n' >"$SW/.gitattributes"
git -C "$SW" config filter.droplocal.clean "sed '/^# local:/d'"
git -C "$SW" config filter.droplocal.smudge cat
git -C "$SW" add .gitattributes
git -C "$SW" commit -q -m "фильтр проекта"
RF="$(git -C "$SW" rev-parse HEAD)"
printf '# local: строка, которую ревью не видело\n' >>"$SW/docs/mvp/tz.md"
git -C "$SW" add docs/mvp
# hidden_from_git <commit>: git status of docs/mvp/ is clean and git's hash of tz.md through the project's attributes
# is its blob in the commit — every check of git that applies them passes.
hidden_from_git() {
    [ -z "$(git -C "$SW" status --porcelain --untracked-files=all --ignored -- docs/mvp)" ] &&
        [ "$(git -C "$SW" hash-object -- docs/mvp/tz.md)" = "$(git -C "$SW" rev-parse "$1:docs/mvp/tz.md")" ]
}
orca_run "$(show tz.md "$RF")" ORCA_CLI_COMMAND="$SHIM"
check "an edit after the review that a clean filter hides from git: exit 4, neither update nor share ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && hidden_from_git "$RF" && not cmp -s "$SW/docs/mvp/tz.md" <(git -C "$SW" show "$RF:docs/mvp/tz.md")'
# The reviewed bytes back, then git add as every round does (git status counts a file of another size changed until
# git add records it): with the same filter, the reviewed file is shown.
git -C "$SW" cat-file blob "$RF:docs/mvp/tz.md" >"$SW/docs/mvp/tz.md"
git -C "$SW" add docs/mvp
orca_run "$(show tz.md "$RF")" ORCA_CLI_COMMAND="$SHIM"
check "the reviewed bytes on disk again, the filter still on: exit 0, updated, the reviewed file public ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(tail -n 1 <<<"$OUT")" = "updated: docs/mvp/tz.md" ] && reviewed_as a1 "$RF" tz.md'
# Line ends: with the attribute text git keeps LF, so the file written again with CRLF after the review is no change
# to git.
git -C "$SW" config --remove-section filter.droplocal
printf 'docs/mvp/*.md text\n' >"$SW/.gitattributes"
git -C "$SW" add .gitattributes
git -C "$SW" commit -q -m "атрибуты проекта"
RE="$(git -C "$SW" rev-parse HEAD)"
sed -i 's/$/\r/' "$SW/docs/mvp/tz.md"
git -C "$SW" add docs/mvp 2>/dev/null
orca_run "$(show tz.md "$RE")" ORCA_CLI_COMMAND="$SHIM"
check "line ends changed after the review, which the attribute text hides from git (CRLF on disk, LF in the blob): exit 4, neither update nor share ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && hidden_from_git "$RE" && not cmp -s "$SW/docs/mvp/tz.md" <(git -C "$SW" show "$RE:docs/mvp/tz.md")'
git -C "$SW" cat-file blob "$RE:docs/mvp/tz.md" >"$SW/docs/mvp/tz.md"
git -C "$SW" rm -q .gitattributes
git -C "$SW" add docs/mvp
git -C "$SW" commit -q -m "без атрибутов"
# The design in a project that ignores *.html: `git add docs/mvp` leaves the page out, the review read it from the disk.
printf '*.html\n' >"$SW/.gitignore"
mkdir -p "$SW/docs/mvp/maket"
printf '<!doctype html><title>Доска: Запись в кофейню</title>\n' >"$SW/docs/mvp/maket/index.html"
printf '\nЭкраны: «Запись».\n' >>"$SW/docs/mvp/tz.md"
git -C "$SW" add .gitignore docs/mvp
git -C "$SW" commit -q -m "дизайн — показ 3, раунд 1"
R3="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show maket/index.html "$R3")" ORCA_CLI_COMMAND="$SHIM"
check "a design page the project ignores, so not in the reviewed commit: exit 4, nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && [ "$(git -C "$SW" status --porcelain --untracked-files=all --ignored -- docs/mvp)" = "!! docs/mvp/maket/index.html" ]'
orca_run "$(show tz.md "$R3")" ORCA_CLI_COMMAND="$SHIM"
check "tz.md of that commit either: exit 4 — the review read a file of docs/mvp/ the commit lacks ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ]'
git -C "$SW" add -f docs/mvp/maket/index.html
git -C "$SW" commit -q -m "дизайн — показ 3, раунд 2"
R4="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show maket/index.html "$R4")" ORCA_CLI_COMMAND="$SHIM"
check "the page added with git add -f and reviewed: exit 0, shared and marked, the reviewed page public ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(tail -n 1 <<<"$OUT")" = "shared: docs/mvp/maket/index.html" ] && reviewed_as a2 "$R4" maket/index.html && [ "$(marks)" = "maket_index.html tz.md" ]'
git -C "$SW" update-index --assume-unchanged docs/mvp/maket/index.html
printf '<!doctype html><title>Доска, правка после ревью</title>\n' >"$SW/docs/mvp/maket/index.html"
orca_run "$(show maket/index.html "$R4")" ORCA_CLI_COMMAND="$SHIM"
check "an edit after the review that git status does not show (assume-unchanged): exit 4, nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && [ -z "$(git -C "$SW" status --porcelain -- docs/mvp)" ]'
git -C "$SW" update-index --no-assume-unchanged docs/mvp/maket/index.html
git -C "$SW" checkout -q -- docs/mvp/maket/index.html
git -C "$SW" config status.showUntrackedFiles no
printf 'черновик\n' >"$SW/docs/mvp/notes.md"
orca_run "$(show tz.md "$R4")" ORCA_CLI_COMMAND="$SHIM"
check "an untracked file git status hides (status.showUntrackedFiles=no): exit 4, nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && [ -z "$(git -C "$SW" status --porcelain -- docs/mvp)" ]'
rm "$SW/docs/mvp/notes.md"
git -C "$SW" config --unset status.showUntrackedFiles
ln -s tz.md "$SW/docs/mvp/plan.md"
git -C "$SW" add docs/mvp/plan.md
git -C "$SW" commit -q -m "план — ссылка"
orca_run "$(show plan.md "$(git -C "$SW" rev-parse HEAD)")" ORCA_CLI_COMMAND="$SHIM"
check "a symbolic link committed in place of the file: exit 4, nothing published ($CODE: $SAID)" eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ]'
git -C "$SW" rm -q docs/mvp/plan.md
printf '# План MVP: Запись в кофейню\n' >"$SW/docs/mvp/plan.md"
git -C "$SW" add docs/mvp/plan.md
git -C "$SW" commit -q -m "план — показ 4, раунд 1"
R5="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show tz.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts update *" FAKE_ORCA_CODE=artifact_sharing_disabled
check "publishing off in Orca (its update meets the setting before the record): exit 2, «FAILED» under Orca's error naming artifact_sharing_disabled, no share tried ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && contains "$OUT" "\"code\": \"artifact_sharing_disabled\"" && [ "$(tail -n 1 <<<"$OUT")" = "FAILED: update of docs/mvp/tz.md" ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/tz.md --json" ]'
orca_run "$(show tz.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts update *" FAKE_ORCA_CODE=sharing_unavailable_on_host
check "a headless Orca server: exit 2, Orca's error names sharing_unavailable_on_host ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && contains "$OUT" "\"code\": \"sharing_unavailable_on_host\""'
orca_run "$(show plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts share *" FAKE_ORCA_CODE=runtime_error
check "a share that fails: exit 2, «FAILED: share of …», no artifact made; its mark stays, as the block cannot tell what a failed share left ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && [ "$(tail -n 1 <<<"$OUT")" = "FAILED: share of docs/mvp/plan.md" ] && [ "$(created)" = 2 ] && [ "$(marks)" = "maket_index.html plan.md tz.md" ]'
# Orca stops between the public artifact and the record of its path: the artifact is public, Orca has no record of it.
orca_run "$(show plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_CRASH=after-create
check "a share cut off after Orca made the public artifact, before it recorded the path: exit 2, the artifact public with no record, the mark kept ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && [ "$(tail -n 1 <<<"$OUT")" = "FAILED: share of docs/mvp/plan.md" ] && [ "$(created)" = 3 ] && [ "$(public)" = 3 ] && [ "$(records)" = 2 ] && [ "$(marks)" = "maket_index.html plan.md tz.md" ]'

# Taking the links down: the block of step 7, item 2 — right after that cut-off share, no showing in between.
DOWN_BLOCK="$(block_with '"$O" artifacts unshare')"
check "step 7 has the block that takes the links down" contains "$DOWN_BLOCK" "$O_LINE"
DOWN_BLOCK="${DOWN_BLOCK//<cache>/$SC}"
# shellcheck disable=SC2034 # read by the checks below (eval)
UNCONFIRMED_PLAN="UNCONFIRMED: docs/mvp/plan.md — a share of it was started and Orca has no record of it: its link may be public"
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "the take-down right after the cut-off share: exit 3 — tz.md and the design taken down and their marks gone, the plan «UNCONFIRMED» with its mark kept, never «not published» ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$OUT" = "$(printf "%s\n" "taken down: docs/mvp/tz.md" "taken down: docs/mvp/maket/index.html" "$UNCONFIRMED_PLAN")" ] && [ "$(public)" = 1 ] && [ "$(records)" = 0 ] && [ "$(marks)" = plan.md ]'
# «Again» of step 2 takes the links of the earlier start down before its worktree goes: the block needs the paths and R.
mv "$SW" "$SW.gone"
orca_run "$DOWN_BLOCK"
mv "$SW.gone" "$SW"
check "the take-down again without the worktree, outside an Orca terminal: exit 3 — orca-ide unshares all three paths, tz.md and the design not published any more, the plan still «UNCONFIRMED» ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$OUT" = "$(printf "%s\n" "not published: docs/mvp/tz.md" "not published: docs/mvp/maket/index.html" "$UNCONFIRMED_PLAN")" ] && [ "$(grep -c "^$OB/bin/orca-ide: artifacts unshare " <<<"$CALLS")" = 3 ] && [ "$(public)" = 1 ] && [ "$(marks)" = plan.md ]'
orca_run "$(show plan.md "$R5")"
check "a showing of the plan again, outside an Orca terminal: exit 0, orca-ide's share finishes the one cut off — the same artifact, no second ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$(printf "%s\n" "$OB/bin/orca-ide: artifacts update $SW/docs/mvp/plan.md --json" "$OB/bin/orca-ide: artifacts share $SW/docs/mvp/plan.md --json")" ] && contains "$OUT" "artifacts.example.invalid/a3" && [ "$(created)" = 3 ] && [ "$(public)" = 1 ] && reviewed_as a3 "$R5" plan.md'
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "the take-down then: exit 0 — the plan taken down, the two others not published any more, nothing public, no mark left ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "not published: docs/mvp/tz.md" "not published: docs/mvp/maket/index.html" "taken down: docs/mvp/plan.md")" ] && [ "$(public)" = 0 ] && [ -z "$(marks)" ]'
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "a take-down with nothing published: exit 0, every path «not published» ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "not published: docs/mvp/tz.md" "not published: docs/mvp/maket/index.html" "not published: docs/mvp/plan.md")" ]'
# Several outcomes at once, without the worktree: tz.md shared, the design shared and its unshare failing, a share of
# the plan cut off before Orca made anything (only its mark).
orca_run "$(show tz.md "$R5")" ORCA_CLI_COMMAND="$SHIM"
orca_run "$(show maket/index.html "$R5")" ORCA_CLI_COMMAND="$SHIM"
check "tz.md and the design shared again: two records, two public, two marks" \
    eval '[ "$(records)" = 2 ] && [ "$(public)" = 2 ] && [ "$(marks)" = "maket_index.html tz.md" ]'
mkdir -p "$SR/sharing"
: >"$SR/sharing/plan.md"
mv "$SW" "$SW.gone"
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts unshare *maket/index.html *"
mv "$SW.gone" "$SW"
check "several outcomes, without the worktree: exit 2 before 3 — tz.md taken down by its path, «STILL PUBLIC» under Orca's error for the design, the plan «UNCONFIRMED» ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && [ "$(grep -v "^ \|^[{}]" <<<"$OUT")" = "$(printf "%s\n" "taken down: docs/mvp/tz.md" "STILL PUBLIC: docs/mvp/maket/index.html" "$UNCONFIRMED_PLAN")" ] && contains "$OUT" "Refused on purpose." && [ "$(public)" = 1 ] && [ "$(marks)" = "maket_index.html plan.md" ]'
# The owner found no artifact of the plan in the panel: its mark goes, as the skill says.
rm -f -- "$SR/sharing/plan.md"
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "the take-down once more: exit 0, the design taken down ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "not published: docs/mvp/tz.md" "taken down: docs/mvp/maket/index.html" "not published: docs/mvp/plan.md")" ] && [ "$(public)" = 0 ] && [ -z "$(marks)" ]'
if [ "$(id -u)" != 0 ]; then
    # Marks that cannot be read (no search permission on R/sharing): a path without Orca's record proves nothing.
    chmod a-x "$SR/sharing"
    orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
    chmod u+x "$SR/sharing"
    check "a take-down that cannot read the marks: exit 3, every path without Orca's record «UNCONFIRMED», none «not published» ($CODE: $SAID)" \
        eval '[ "$CODE" = 3 ] && [ "$(grep -cxF "UNCONFIRMED: docs/mvp/plan.md — Orca has no record of it, and $SR/sharing cannot be read to tell if a share of it was started" <<<"$OUT")" = 1 ] && [ "$(grep -c "^UNCONFIRMED: docs/mvp/" <<<"$OUT")" = 3 ] && not contains "$OUT" "not published"'
    chmod a-w "$SR/sharing"
    orca_run "$(show tz.md "$R5")" ORCA_CLI_COMMAND="$SHIM"
    chmod u+w "$SR/sharing"
    check "a mark that cannot be written: exit 1, «ERROR», the update tried and no share ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && [ "$(tail -n 1 <<<"$OUT")" = "ERROR: $SR/sharing/tz.md not written: nothing published" ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/tz.md --json" ] && [ "$(public)" = 0 ] && [ -z "$(marks)" ]'
    orca_run "$(show tz.md "$R5")" ORCA_CLI_COMMAND="$SHIM"
    chmod a-w "$SR/sharing"
    orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
    chmod u+w "$SR/sharing"
    check "a mark the take-down cannot remove: exit 1, the link taken down all the same, «ERROR» names the mark ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && [ "$(grep -v "^rm: " <<<"$OUT")" = "$(printf "%s\n" "taken down: docs/mvp/tz.md" "ERROR: $SR/sharing/tz.md not removed" "not published: docs/mvp/maket/index.html" "not published: docs/mvp/plan.md")" ] && [ "$(public)" = 0 ] && [ "$(marks)" = tz.md ]'
    orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
    check "the next take-down names that file «UNCONFIRMED» until its mark goes: exit 3 ($CODE: $SAID)" \
        eval '[ "$CODE" = 3 ] && contains "$OUT" "UNCONFIRMED: docs/mvp/tz.md — a share of it was started and Orca has no record of it"'
    rm -f -- "$SR/sharing/tz.md"
fi
mkdir -p "$T/no-git/mvp-spec/docs/mvp" "$T/no-git/mvp-start"
printf '# ТЗ\n' >"$T/no-git/mvp-spec/docs/mvp/tz.md"
orca_run "$(show tz.md "$R1" "$T/no-git")" ORCA_CLI_COMMAND="$SHIM"
check "a failing git: exit 1, «ERROR», nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && [ "$(tail -n 1 <<<"$OUT")" = "ERROR: git failed in $T/no-git/mvp-spec: nothing published" ] && [ -z "$CALLS" ]'

echo "# the start skill, step 8: the task-rules line only from a main checkout read without an error"
# The Bash block of step 8 as the skill gives it, the placeholders filled; it runs as a Claude Code Bash call does (bash
# -c, no errexit) with the kit's own merge-lock ($HOME/.local/bin/agent-queue is this copy) and a git that fails —
# nothing on stdout, exit 128 — for the calls whose arguments match a pattern of STEP8_FAIL (one per line).
STEP8="$(awk '/^## 8\. / { s = 1 } s && /^```bash$/ { f = 1; next } f && /^```$/ { exit } f { print }' "$START")"
check "step 8 has its Bash block" contains "$STEP8" "merge-lock acquire agent-queue-start 60"
S8="$T/step8"
mkdir -p "$S8/bin" "$HOME/.local/bin"
ln -s "$AQ" "$HOME/.local/bin/agent-queue"
REAL_GIT="$(command -v git)"
cat >"$S8/bin/git" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$S8/calls"
while IFS= read -r pattern; do
    # the pattern is a glob, unquoted
    if [ -n "\$pattern" ] && [[ "\$*" == \$pattern ]]; then
        echo "fatal: broken on purpose" >&2
        exit 128
    fi
done <<<"\${STEP8_FAIL:-}"
exec "$REAL_GIT" "\$@"
STUB
printf '#!/bin/sh\necho "gh is not for this check" >&2\nexit 1\n' >"$S8/bin/gh"
chmod +x "$S8/bin/git" "$S8/bin/gh"
M8="$S8/shop"
new_project "$M8" '{"version": 1, "project": "shop", "repo": "acme/shop", "tests": {"full": "make test"},
    "data_rule": "No real data.", "automation": {"name": "shop: очередь агентов", "trigger": "*/5 * * * *"}}'
printf '# Правила проекта\n\n- Тесты: make test.' >"$M8/.agent-queue/task-rules.md"
git -C "$M8" add -A
git -C "$M8" commit -q -m "task-rules"
git -C "$M8" push -q origin master
RULES_BEFORE="$(cat "$M8/.agent-queue/task-rules.md"; echo .)"
HEAD8="$(git -C "$M8" rev-parse HEAD)"
LINE8="- MVP: ТЗ — docs/mvp/tz.md, план — docs/mvp/plan.md."
STEP8="${STEP8//<main checkout>/$M8}"
STEP8="${STEP8//<base>/master}"
STEP8="${STEP8//<the line>/$LINE8}"
STEP8="${STEP8//<по-русски: task-rules — ссылка на docs\/mvp\/ (решение владельца)>/task-rules: ссылка на docs/mvp/}"
check "every placeholder of the block is filled" \
    eval 'not contains "$STEP8" "<main checkout>" && not contains "$STEP8" "<base>" && not contains "$STEP8" "<the line>" && not contains "$STEP8" "<по-русски"'
# step8 <fail patterns> [<block>]: the block from the test's own directory; OUT, ERR, CODE and the git calls in $S8/calls.
step8() {
    : >"$S8/calls"
    CODE=0
    (cd "$S8" && STEP8_FAIL="$1" PATH="$S8/bin:$PATH" bash -c "${2:-$STEP8}") >"$S8/out" 2>"$S8/err" || CODE=$?
    OUT="$(cat "$S8/out")"
    ERR="$(cat "$S8/err")"
}
# untouched: task-rules.md, HEAD, origin's base and the checkout as they were; the merge lock released.
untouched() {
    [ "$(cat "$M8/.agent-queue/task-rules.md"; echo .)" = "$RULES_BEFORE" ] && [ "$(git -C "$M8" rev-parse HEAD)" = "$HEAD8" ] \
        && [ "$(git -C "$M8.origin.git" rev-parse master)" = "$HEAD8" ] && [ -z "$(git -C "$M8" status --porcelain)" ] \
        && [ ! -e "$M8/.git/agent-merge.lock" ]
}
# wrote: a commit, push or reset of the main checkout among the git calls.
wrote() { grep -qE "^-C $M8 (commit|push|reset)( |$)" "$S8/calls"; }
for case in "fetch|-C $M8 fetch *|git fetch origin master failed" \
    "branch|-C $M8 branch --show-current|git branch --show-current failed" \
    "status|-C $M8 status --porcelain|git status failed" \
    "rev-parse HEAD|-C $M8 rev-parse --verify HEAD|git rev-parse HEAD failed" \
    "rev-parse origin|-C $M8 rev-parse --verify origin/master|git rev-parse origin/master failed" \
    "ls-tree|-C $M8 ls-tree *|git ls-tree failed"; do
    IFS='|' read -r name pattern want <<<"$case"
    step8 "$pattern"
    check "a failing $name: exit 1, «$want: nothing written», nothing written, no commit, push or reset, the lock released (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 1 ] && [ "$OUT" = status=1 ] && contains "$ERR" "$want: nothing written" && contains "$ERR" "broken on purpose" && untouched && not wrote'
done
step8 "-C $M8 commit *"
check "a failing commit: exit 1, the line undone by the reset, nothing pushed, the lock released (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ "$OUT" = status=1 ] && contains "$ERR" "not written or not pushed: the change is undone" && grep -qx -- "-C $M8 reset -q --hard $HEAD8" "$S8/calls" && untouched'
step8 "-C $M8 push *"
check "a failing push: exit 1, the commit undone, origin unchanged, the lock released (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ "$OUT" = status=1 ] && contains "$ERR" "not written or not pushed: the change is undone" && grep -qx -- "-C $M8 reset -q --hard $HEAD8" "$S8/calls" && untouched'
step8 "$(printf '%s\n' "-C $M8 push *" "-C $M8 reset *")"
check "a failing push and reset: exit 1, the owner is needed, the lock released (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 1 ] && [ "$OUT" = status=1 ] && contains "$ERR" "git reset --hard $HEAD8 failed: the main checkout needs the owner" && [ ! -e "$M8/.git/agent-merge.lock" ] && [ "$(git -C "$M8.origin.git" rev-parse master)" = "$HEAD8" ]'
git -C "$M8" reset -q --hard "$HEAD8"
# refused <what>: exit 2 and status=2, no error, no commit, push or reset, the lock released.
refused8() {
    check "$1: exit 2, nothing written, no commit, push or reset, the lock released (exit $CODE: $ERR)" \
        eval '[ "$CODE" = 2 ] && [ "$OUT" = status=2 ] && not contains "$ERR" ERROR && not wrote && [ ! -e "$M8/.git/agent-merge.lock" ]'
}
printf 'draft\n' >"$M8/notes.txt"
step8 ""
refused8 "an untracked file"
check "the untracked file is all that differs" eval '[ "$(git -C "$M8" status --porcelain)" = "?? notes.txt" ]'
rm "$M8/notes.txt"
git -C "$M8" checkout -q -b other
step8 ""
refused8 "a checkout off the base branch"
git -C "$M8" checkout -q master
git -C "$M8" branch -q -D other
git -C "$M8" commit -q --allow-empty -m "local"
step8 ""
refused8 "a checkout ahead of origin"
git -C "$M8" reset -q --hard "$HEAD8"
printf 'orca:term_other\n' >"$M8/.git/agent-merge.lock"
step8 "" "${STEP8/merge-lock acquire agent-queue-start 60/merge-lock acquire agent-queue-start 0}"
check "the merge lock held by a coordinator: exit 2, no status line, nothing fetched or written, the lock stays (exit $CODE: $ERR)" \
    eval '[ "$CODE" = 2 ] && [ -z "$OUT" ] && not grep -q " fetch " "$S8/calls" && not wrote && [ "$(cat "$M8/.git/agent-merge.lock")" = orca:term_other ]'
rm "$M8/.git/agent-merge.lock"
check "everything as it was before the successful run" untouched
step8 ""
check "a clean checkout at origin: exit 0, status=0 (exit $CODE: $ERR)" eval '[ "$CODE" = 0 ] && [ "$OUT" = status=0 ]'
same "$(printf '# Правила проекта\n\n- Тесты: make test.\n%s\n.' "$LINE8")" "$(cat "$M8/.agent-queue/task-rules.md"; echo .)" \
    "the line is appended after a line break the file lacked"
check "one commit of task-rules.md only, pushed to origin's base; the checkout clean, the lock released" \
    eval '[ "$(git -C "$M8" rev-parse HEAD^)" = "$HEAD8" ] && [ "$(git -C "$M8" diff --name-only HEAD^ HEAD)" = .agent-queue/task-rules.md ] && [ "$(git -C "$M8" log -1 --format=%s)" = "task-rules: ссылка на docs/mvp/" ] && [ "$(git -C "$M8.origin.git" rev-parse master)" = "$(git -C "$M8" rev-parse HEAD)" ] && [ -z "$(git -C "$M8" status --porcelain)" ] && [ ! -e "$M8/.git/agent-merge.lock" ]'

echo "# the autopilot of an MVP: SKILL.md hands every block of such a task to references/autopilot.md first"
AUTOPILOT="$KIT_ROOT/skill/agent-queue/references/autopilot.md"
check "references/autopilot.md exists" [ -f "$AUTOPILOT" ]
for want in '**Autopilot first.** When the issue body has a line `MVP: #E`, run `"$Q" autopilot task <N>` right before blocking' \
    'The one exception: under the autopilot you ask the strongest Claude model with effort `max` yourself — currently Fable, the Agent tool with `model: fable`; a name without a version means the latest Fable model' \
    '«Стоит метка `agent:split` — …»' '`agent:blocked`, or `agent:split` when `split` is true'; do
    check "SKILL.md says «$want»" grep -qF -- "$want" "$SKILL"
done
for want in 'Use the Agent tool with `model: fable`, `effort: max` and `subagent_type: general-purpose`: a new sub-agent, never a fork of this session; a name without a version means the latest Fable model.' \
    'you decide yourself — with the strongest Claude model with effort `max`, currently Fable («Asking Fable» below) — or hand the task over to splitting.' \
    'The Agent tool sets the effort only when instructions ask for it — this skill asks; it is the one exception to «Do not override the models, effort or roles configured in the orchestrator».' \
    'Only you ask Fable, never a worker.' '«Fable не отвечал: <причина>»' 'Run it right before every decision below, never from an earlier answer' \
    'Splitting happens once.' 'Do **not** remove the task'"'"'s worktrees' 'Never merge without the approving review file of Codex' \
    '"$Q" autopilot decide <N> <question|package|review>' '"$Q" autopilot split <N> -' '"$Q" autopilot defer <N>' \
    'Fable is not asked again, not even about new findings of rounds 4–6.' '`attempts` 0 → one new attempt of the same task' \
    'about an item of `owner_only` → block' '## Looping: a task split once or started anew twice' \
    'when `returns` ≥ 2: block instead (SKILL step 9), with the history of attempts in the comment' \
    '- `returns` ≥ 2 → block with the history of attempts (looping, above).' \
    'A deferral for exhausted agent limits stays as it is: it is no failure of the task.'; do
    check "references/autopilot.md says «$want»" grep -qF -- "$want" "$AUTOPILOT"
done
# The takeover comment the coordinator's claim writes is the one `autopilot task` counts as a return.
TAKEOVER='🤖 Предыдущий координатор молчал'
check "claim writes «$TAKEOVER …» and autopilot task counts the comments that start with it" \
    eval 'grep -qF -- "--body \"$TAKEOVER больше" "$KIT_ROOT/lib/queue.sh" && grep -qF -- "startswith(\\\"$TAKEOVER\\\")" "$KIT_ROOT/lib/queue.sh"'
# Step 5: the normal mode keeps its extra minor/nit round 4; under the autopilot Fable comes right after round 3 and the
# rounds after it are 4–6, one sequence in SKILL.md, the reference and docs/autopilot.md.
STEP5="$(awk '/^### 5\. Fix loop/{on=1; next} /^### 6\./{on=0} on' "$SKILL")"
for want in '- Normal mode (`autopilot` false, or no such line): if round 3 leaves only minor/nit findings, run one more fix round and a review of `git diff <last reviewed SHA>..HEAD` only (round 4); block (step 9)' \
    '- Under the autopilot (`autopilot` true): no extra minor/nit round. Right after round 3, whatever the severity of its findings, ask Fable once about them, then rounds 4, 5 and 6 (`review-r4` … `review-r6`) run like rounds 1–3' \
    'When round 3 is not `approve` and the issue body has a line `MVP: #E`, run `"$Q" autopilot task <N>` first'; do
    check "SKILL.md step 5 says «$want»" contains "$STEP5" "$want"
done
check "SKILL.md step 5 no longer runs the extra round before Fable under the autopilot" \
    not contains "$STEP5" "(under the autopilot: Fable and rounds 4–6 instead"
for want in '## Review after round 3 (step 5)' 'One sequence: rounds 1–3 → Fable → rounds 4–6 → split. The extra minor/nit round 4 of the normal mode' \
    'Round 3 is not `approve` — critical, major or only minor/nit findings — and `autopilot task` says true: ask Fable now, once per attempt of the task.' \
    'Rounds 4, 5 and 6 run like rounds 1–3'; do
    check "references/autopilot.md says «$want»" grep -qF -- "$want" "$AUTOPILOT"
done
check "references/autopilot.md no longer asks Fable «where step 5 would block» (after the extra round)" \
    not grep -qF 'Where step 5 would block' "$AUTOPILOT"
check "docs/autopilot.md: Fable right after round 3, then rounds 4–6, no extra minor/nit round" \
    eval 'grep -qF "Порядок один: раунды 1–3, сразу после" "$KIT_ROOT/docs/autopilot.md" \
        && grep -qF "Дополнительного четвёртого раунда по minor/nit, как в обычном режиме, нет." "$KIT_ROOT/docs/autopilot.md"'
# The comments the reference makes the coordinator write are the ones lib/queue.sh reads.
NEW_ATTEMPT='🤖 Новая попытка'
check "the reference makes the coordinator write «$NEW_ATTEMPT (<owner>): …»" grep -qF -- "--body \"$NEW_ATTEMPT (<owner>): " "$AUTOPILOT"
check "autopilot task counts the comments that start with «$NEW_ATTEMPT»" grep -qF -- "startswith(\\\"$NEW_ATTEMPT\\\")" "$KIT_ROOT/lib/queue.sh"
mapfile -t named < <(grep -ohE '"\$Q" autopilot [a-z]+' "$SKILL" "$AUTOPILOT" | awk '{ print $3 }' | sort -u)
AUTOPILOT_HELP="$(bash "$AQ" autopilot --help)"
check "the skill names the autopilot subcommands (${named[*]})" [ "${#named[@]}" = 4 ]
for sub in "${named[@]}"; do
    check "autopilot $sub is in agent-queue autopilot --help" grep -q "^agent-queue autopilot $sub " <<<"$AUTOPILOT_HELP"
done

echo "# the driver of the autopilot: its reference, its automation, the commands it names"
DRIVER="$KIT_ROOT/skill/agent-queue/references/autopilot-driver.md"
check "references/autopilot-driver.md exists" [ -f "$DRIVER" ]
check "SKILL.md sends the driver to its reference, not to the coordinator's procedure" \
    grep -qF 'does not follow this procedure: it follows [references/autopilot-driver.md](references/autopilot-driver.md)' "$SKILL"
check "the coordinator's reference says what the driver does after the hand-over" grep -qF '[autopilot-driver.md](autopilot-driver.md)' "$AUTOPILOT"
TEMPLATE="$KIT_ROOT/templates/orca-autopilot.txt"
# shellcheck disable=SC2088 # the prompt names the path as text, for the session that reads it
check "the automation template names the driver's reference in its prompt" grep -qF '~/.claude/skills/agent-queue/references/autopilot-driver.md' "$TEMPLATE"
for want in '--name {{name}} --trigger {{trigger}} --provider claude' '--workspace path:{{main}} --workspace-mode existing --fresh-session --enabled' \
    "--precheck '\"\$HOME/.local/bin/agent-queue\" autopilot has-work'"; do
    check "the automation template has «$want»" grep -qF -- "$want" "$TEMPLATE"
done
mapfile -t named < <(grep -ohE '"\$Q" [a-z-]+' "$DRIVER" | awk '{ print $2 }' | sort -u)
for cmd in "${named[@]}"; do
    check "the driver's \"\$Q\" $cmd is a command of bin/agent-queue" contains " ${ALL_COMMANDS[*]} " " $cmd "
done
mapfile -t named < <(grep -ohE '"\$Q" autopilot [a-z-]+' "$DRIVER" | awk '{ print $3 }' | sort -u)
check "the driver names its subcommands (${named[*]})" [ "${#named[@]}" -ge 7 ]
for sub in "${named[@]}"; do
    check "the driver's autopilot $sub is in agent-queue autopilot --help" grep -q "^agent-queue autopilot $sub\( \|$\)" <<<"$AUTOPILOT_HELP"
done
no_repo="$(grep -hoE '^gh (issue|pr) [a-z]+.*' "$DRIVER" | grep -v -- '--repo' || true)"
check "every gh issue / gh pr call of the driver names the repository${no_repo:+: $(head -n 1 <<<"$no_repo")}" [ -z "$no_repo" ]
for want in 'Only you ask the strongest Claude model with effort `max` — currently Fable.' \
    'Agent tool with `model: fable`, `effort: max` and `subagent_type: general-purpose`: a new sub-agent, never a fork of this session; a name without a version means the latest Fable model' \
    '"$Q" autopilot lease acquire <me> <E>' '"$Q" autopilot lease release <me> <E>' 'exit 2 means another driver holds a fresh lease — stop at once' \
    'right before and right after every long call — Fable above all' 'Without `agent:autopilot` the driver splits and enqueues nothing' \
    '"$Q" salvage <N>' '"$Q" autopilot divide <N>' '"$Q" autopilot parts <N>' 'Fable не отвечал: <причина>' \
    'A malformed plan never blocks the MVP and is never retried a third time' 'orca worktree rm --worktree path:<path> --run-hooks --json' \
    '#N is a part of the split task #P and is never split again' '"$Q" autopilot block <E> -' \
    'You never write, commit, push or merge code' \
    '`"$Q" autopilot divide <N>` first, never Fable' 'and never ask Fable for it' 'Exit 4 → as exit 4 of c' \
    '`autopilot` false or `blocked` true → stop here and change nothing more'; do
    check "the driver's reference says «$want»" grep -qF -- "$want" "$DRIVER"
done
check "docs/autopilot.md, «Драйвер»: filled (no stub of task 6), with the lease, the marks, the split and the summary" \
    eval 'not grep -qF "Заполнит задача 6" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Аренда" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Отметки шагов" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Деление" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Сводка" "$KIT_ROOT/docs/autopilot.md"'
check "README: the seven tasks of the autopilot are ready, the sixth is the driver, the seventh the acceptance" \
    eval 'grep -qF "готовы все семь" "$KIT_ROOT/README.md" && grep -qF "Шестая — драйвер" "$KIT_ROOT/README.md" && grep -qF "Седьмая — приёмка" "$KIT_ROOT/README.md"'
echo "# the acceptance in the driver's reference and in docs/autopilot.md"
for want in '"$Q" autopilot acceptance <E> > "$S/acceptance.json"' '"$Q" autopilot worktree <E> > "$S/worktree.json"' \
    '"$Q" review-app --request "$S/request.md" --output "$S/review-app.md" <W>' '"$Q" autopilot worktree <E> --remove' \
    '"$Q" autopilot acceptance <E> ready -' '"$Q" autopilot acceptance <E> fixes "$S/fixes.json"' '"$Q" autopilot acceptance <E> stop -' \
    '<tests.full>' 'run_in_background' 'never `step start` of another number' 'no `key` (the command names them `accept-<n>-<k>`)' \
    'at most 2 rounds between two outcomes for the owner' 'agent-queue autopilot resume <E>'; do
    check "the driver's reference says «$want»" grep -qF -- "$want" "$DRIVER"
done
check "the driver's reference no longer hands the MVP over without the Codex acceptance" not grep -qF 'Task 7 of the autopilot' "$DRIVER"
check "docs/autopilot.md: «Приёмка» filled — no stub of task 7 left, the stand, review-app, the rounds, accept, the remarks" \
    eval 'not grep -qiE "заполнит задача|задача 7|задачи 7" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Стенд: \`autopilot.app\`" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### \`agent-queue review-app\`" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Раунды" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Приёмка владельца: \`agent-queue autopilot accept <E>\`" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Замечания владельца" "$KIT_ROOT/docs/autopilot.md"'

echo "# the entry rule for the three projects of the design"
# config <project> <repo> <base> <tests.full> <data_rule>
config() {
    jq -n --arg p "$1" --arg r "$2" --arg b "$3" --arg t "$4" --arg d "$5" '{version: 1, project: $p, repo: $r, base_branch: $b,
        tests: {full: $t}, data_rule: $d, automation: {name: "\($p): очередь агентов", trigger: "*/5 * * * *"}}'
}
render_for() {
    local dir="$T/$1"
    new_project "$dir" "$(config "$1" "$2" "$3" "$4" "$5")"
    touch "$dir/boost.json"
    (cd "$dir" && bash "$AQ" rules)
}
# shellcheck disable=SC2034 # read through ${!name} below and in eval
SATU_RULE="$(render_for satu-plus Yeleup/satu-plus master "make test-worktree" "The local database is a copy of real customer data & more.")"
# shellcheck disable=SC2034
SALA_RULE="$(render_for sala Yeleup/sala main "make test" "The repository is private, and the ban on real data still holds.")"
ESEP_RULE="$(render_for esepteu Yeleup/eseply master "make test" 'The repository is public: no real data (names, phone numbers \ keys).')"
for name in SATU_RULE SALA_RULE ESEP_RULE; do
    rule="${!name}"
    check "$name: no placeholder left" not contains "$rule" "{{"
    check "$name: no old path to queue.sh" not contains "$rule" "implement-review"
    check "$name: starts with the version line" [ "$(head -n 1 <<<"$rule")" = "<!-- agent-queue rule v9 -->" ]
    check "$name: names agent-queue enqueue" contains "$rule" '`agent-queue enqueue "<short Russian title>" <file>`'
    check "$name: sends a change of the queue itself to the kit's queue" \
        eval 'contains "$rule" "\`agent-queue enqueue --kit \"<short Russian title>\" <file>\`" && contains "$rule" "\`agent-queue list --kit\`"'
done
check "satu-plus: tests.full, base and data_rule with & substituted as written" \
    eval 'contains "$SATU_RULE" "neither the full \`make test-worktree\` nor a filtered run" && contains "$SATU_RULE" "no full green run of \`make test-worktree\` at that SHA" && contains "$SATU_RULE" "origin/master...HEAD" && contains "$SATU_RULE" "customer data & more. Describe"'
check "sala: make test and origin/main" eval 'contains "$SALA_RULE" "neither the full \`make test\` nor a filtered run" && contains "$SALA_RULE" "origin/main...HEAD"'
check "the reviewer's gh calls name the project's repository" eval 'contains "$SALA_RULE" "gh issue view <N> --repo Yeleup/sala" && contains "$SALA_RULE" "gh pr view <pr> --repo Yeleup/sala --json baseRefOid,headRefOid"'
check "esepteu: a backslash in data_rule stays as written" contains "$ESEP_RULE" 'phone numbers \ keys).'

echo "# the entry rule: the reviewer of a queue task runs no tests, reads test-result, checks places of use (v9, #52)"
review_section() { awk '/^## Reviewing a queue task$/ { f = 1; next } /^## / { f = 0 } f' <<<"$1"; }
SALA_REVIEW="$(review_section "$SALA_RULE")"
check "the rule has the section «Reviewing a queue task»" [ -n "$SALA_REVIEW" ]
# shellcheck disable=SC1003 # the texts quote the rule's own '\'' as written
for want in '- do not modify, commit or push anything, do not spawn sub-agents, and run no tests — neither the full `make test` nor a filtered run: the implementer'\''s run records itself;' \
    '- in the commands below write the root `<root>` and a name `<name>` each as one shell word in single quotes, every `'\''` in it as `'\''\'\'''\''` (`'\''my shop'\''\'\'''\''s main'\''`, `'\''"$Q" test-result'\''`): the shell then hands it to git exactly as written, `$`, quotes and spaces included; the SHAs and `<pr>` go in as they are;' \
    '- in the task worktree (`HEAD` is that branch): the root `<root>` is the worktree and the reviewed SHA `<SHA>` is `HEAD`;' \
    '- anywhere else (for example the main checkout): the root `<root>` is this project'\''s main checkout; first pin both SHAs with one call, `gh pr view <pr> --repo Yeleup/sala --json baseRefOid,headRefOid --jq '\''.baseRefOid + " " + .headRefOid'\''` (`<base SHA> <SHA>`, the reviewed SHA is the head), fetch them by SHA, `git -C <root> fetch -q origin <base SHA> <SHA>` (it changes no file of the checkout), and review `git -C <root> diff <base SHA>...<SHA>` the same way, never the files of the checkout or a later head; when the PR'\''s head has moved by the end of the review, start again at the new head;' \
    '- read the tests of the reviewed SHA in this project'\''s main checkout, from the task worktree too (never in the worktree), in a subshell, so that the shell stays where it was: `(m="$(git -C <root> rev-parse --path-format=absolute --git-common-dir)" && cd -- "$(dirname -- "$m")" && agent-queue test-result <SHA>)` — git'\''s common directory without its last part is the main checkout, for the worktree and for the main checkout alike, and a failed `git rev-parse` stops the command before `test-result`, with its own non-zero exit; the command picks the project by its directory and reads only the queue'\''s record of runs, never the code of the checkout.' \
    'Every attempt the same way: exit 0 — its summary is the summary of the tests; exit 4 — no full green run of `make test` at that SHA: a `critical` finding «нет прогона тестов на <SHA>» and the verdict `changes`; another non-zero exit — an error of the command, never a finding: run it once more, and when the retry also ends with an exit other than 0 and 4, name its exit code and stderr in the report instead of the summary.' \
    'Check by the diff that the new and changed tests prove the task'\''s behaviour and would fail without the change — a shortcoming there is an ordinary finding;' \
    'find every place in the whole tree of the reviewed SHA that uses or parses it, from the root and with the name as a literal pattern, `git -C <root> grep -n -F -e <name> <SHA> --` (calls, tests, README and docs, the skill and its references, templates, other scripts), and check that it agrees with the change; a place that disagrees is a finding even when the branch does not change its file;' \
    'then the reviewed SHA, the summary of `test-result` (or its error) and the names checked for places of use, and end with the line `VERDICT: approve` or `VERDICT: changes`.'; do
    check "«Reviewing a queue task» says «$want»" contains "$SALA_REVIEW" "$want"
done
for gone in "run the full" "тесты не запускались" "the \`make test\` summary" "so the same anywhere" "review \`gh pr diff" 'git fetch origin main' '`cd` there first' \
    '(cd -- "<root>"' 'git -C "<root>"' '-e "<name>"' '(cd -- "$(dirname "$(git'; do
    check "«Reviewing a queue task» no longer says «$gone»" not contains "$SALA_REVIEW" "$gone"
done

echo "# the reviewer's commands of the rule and of SKILL step 4 run as written (#52)"
# A base branch named «tag»; a main checkout cloned before the PR's head was published and a task worktree, both at
# paths with a space, an apostrophe, a quote and a dollar; calls from a subdirectory; names with a leading dash, a
# quote, a dollar and an apostrophe. The commands are taken from the rendered rule and the skill as written, and their
# placeholders filled the way the rule says: <root> and <name> one shell word in single quotes, every ' as '\''.
TAG_RULE="$(render_for tagged Yeleup/tagged tag "make test" "No real data.")"
TAG_REVIEW="$(review_section "$TAG_RULE")"
# rule_cmd <start> <text>: the first command in backquotes of <text> that begins with <start>, as written.
rule_cmd() { local rest="${2#*\`"$1"}"; [ "$rest" != "$2" ] || return 1; printf '%s%s' "$1" "${rest%%\`*}"; }
# cmd_of <start> <text>: that command, or `false` when <text> has none (each one is checked below, so a missing command
# fails its own check and every check that runs it, and never stops the script).
cmd_of() { rule_cmd "$1" "$2" || printf 'false'; }
# sq <text>: <text> as one shell word in single quotes, every ' in it as '\'' — the rule's own quoting.
sq() { printf "'%s'" "${1//\'/\'\\\'\'}"; }
RV="$T/review-cmds"
mkdir -p "$RV"
git init -q --bare -b tag "$RV/origin.git"
git clone -q "$RV/origin.git" "$RV/work" 2>/dev/null
(
    cd "$RV/work"
    git config user.email t@example.invalid && git config user.name t
    mkdir docs && printf '%s\n' 'use --body-file here' '"$Q" test-result <SHA>' >lib.sh && printf 'docs\n' >docs/a.md
    git add . && git commit -qm base && git push -q origin HEAD:tag
)
# The main checkout knows only the base: the PR's head is published after it was cloned.
ROOT="$RV/my shop's \"\$x\" main"
git clone -q "$RV/origin.git" "$ROOT" 2>/dev/null
(
    cd "$RV/work"
    git checkout -qb agent/issue-7 && printf '%s\n' 'call --body-file' "\"\$Q\" test-result again; it's \"\$Q\"" >>lib.sh
    git commit -qam change && git push -q origin agent/issue-7
)
RB="$(git -C "$RV/work" rev-parse tag)"
RH="$(git -C "$RV/work" rev-parse agent/issue-7)"
ROOT_P="$(cd "$ROOT" && pwd -P)"
mkdir -p "$RV/bin"
cat >"$RV/bin/gh" <<GH
#!/usr/bin/env bash
[ "\$*" = "pr view 7 --repo Yeleup/tagged --json baseRefOid,headRefOid --jq .baseRefOid + \" \" + .headRefOid" ] || { echo "gh: unexpected \$*" >&2; exit 9; }
echo "$RB $RH"
GH
# The fake agent-queue prints the directory it runs in and its arguments, and keeps them in a list of its calls.
cat >"$RV/bin/agent-queue" <<AQF
#!/usr/bin/env bash
printf '%s|%s\n' "\$(pwd -P)" "\$*" | tee -a "$RV/agent-queue.calls"
AQF
chmod +x "$RV/bin/gh" "$RV/bin/agent-queue"
# fill <command> <root> [<name>]: the placeholders of <command> replaced, <root> and <name> quoted as the rule says.
fill() {
    local c="$1" root name
    root="$(sq "$2")" name="$(sq "${3:-}")"
    c="${c//<root>/$root}"; c="${c//<base SHA>/$RB}"; c="${c//<SHA>/$RH}"; c="${c//<pr>/7}"
    printf '%s' "${c//<name>/$name}"
}
# run_in <directory> <command>: <command> in a shell of its own in <directory>, the fakes first in PATH.
run_in() { (cd "$1" && PATH="$RV/bin:$PATH" bash -c "$2"); }
PIN="$(cmd_of "gh pr view <pr>" "$TAG_REVIEW")"
FETCH="$(cmd_of 'git -C <root> fetch' "$TAG_REVIEW")"
DIFF="$(cmd_of 'git -C <root> diff' "$TAG_REVIEW")"
GREP="$(cmd_of 'git -C <root> grep' "$TAG_REVIEW")"
TR="$(cmd_of '(m="$(git -C <root> rev-parse' "$TAG_REVIEW")"
SKILL_GREP="$(cmd_of '(r="$(git rev-parse --show-toplevel)" && git -C "$r" grep' "$COORD4")"
SKILL_TR="$(cmd_of '(m="$(git rev-parse' "$COORD4")"
for cmd in PIN FETCH DIFF GREP TR SKILL_GREP SKILL_TR; do
    check "the command $cmd is in the text, in backquotes" [ "${!cmd}" != false ]
done
same "$RB $RH" "$(run_in "$ROOT/docs" "$(fill "$PIN" "$ROOT")" 2>&1)" "the rule pins the base and head SHAs with one gh pr view"
check "before the rule's fetch the main checkout has not got the PR's head" not git -C "$ROOT" cat-file -e "$RH^{commit}" 2>/dev/null
check "the rule's fetch by SHA works with a base named tag, from a subdirectory of a path with a space, an apostrophe, a quote and a dollar" \
    run_in "$ROOT/docs" "$(fill "$FETCH" "$ROOT")"
check "the rule's fetch by SHA got the PR's head into the main checkout" git -C "$ROOT" cat-file -e "$RH^{commit}"
same " lib.sh | 2 ++" "$(run_in "$ROOT/docs" "$(fill "$DIFF" "$ROOT") --stat" | head -n 1)" "the rule's diff of the two pinned SHAs shows the change"
# The task worktree, at the head, beside the main checkout (its branch fetched by name: the checks of the rule's fetch
# are above).
WT="$RV/wt it's \"\$y\""
git -C "$ROOT" fetch -q origin agent/issue-7
git -C "$ROOT" worktree add -q --detach "$WT" "$RH"
for item in "--body-file|2" '"$Q" test-result|2' "it's \"\$Q\"|1"; do
    name="${item%|*}" lines="${item##*|}"
    same "$lines" "$(run_in "$ROOT/docs" "$(fill "$GREP" "$ROOT" "$name")" | grep -c '^[0-9a-f]*:lib.sh:')" \
        "the rule's search outside the worktree finds every line of «$name» in the whole tree, from a subdirectory"
    same "$lines" "$(run_in "$WT/docs" "$(fill "$GREP" "$WT" "$name")" | grep -c '^[0-9a-f]*:lib.sh:')" \
        "the rule's search in the task worktree finds every line of «$name»"
    same "$lines" "$(run_in "$WT/docs" "$(fill "$SKILL_GREP" "$WT" "$name")" | grep -c '^[0-9a-f]*:lib.sh:')" \
        "SKILL step 4: the search from a subdirectory of the worktree finds every line of «$name»"
done
# test-result: git in one directory, test-result in another — always the main checkout, the caller's shell unchanged.
same "$ROOT_P|test-result $RH"$'\n'"$WT/docs" "$(run_in "$WT/docs" "$(fill "$TR" "$WT"); pwd")" \
    "the rule's test-result from the task worktree runs in the main checkout and leaves the shell where it was"
same "$ROOT_P|test-result $RH"$'\n'"$ROOT/docs" "$(run_in "$ROOT/docs" "$(fill "$TR" "$ROOT"); pwd")" \
    "the rule's test-result outside the worktree runs in the main checkout and leaves the shell where it was"
# A home of its own: $HOME/.local/bin/agent-queue of this script is a link to the kit (above), never overwritten.
mkdir -p "$RV/home/.local/bin" && cp "$RV/bin/agent-queue" "$RV/home/.local/bin/agent-queue"
same "$ROOT_P|test-result $RH"$'\n'"$WT/docs" \
    "$( (cd "$WT/docs" && HOME="$RV/home" bash -c "$(fill "$SKILL_TR" "$WT"); pwd") )" \
    "SKILL step 4: test-result from a subdirectory of the worktree runs in the main checkout, in a subshell — the reviewer's shell stays in the worktree"
# git fails: the shell is not in a checkout (nor is the rule's <root>), so git rev-parse exits non-zero — the command
# stops there: neither test-result nor git grep runs (never in the current directory or in «git -C ""»), and its exit
# is git's own, neither 0 nor the 4 of «no run». A git that keeps a list of its calls is first in PATH.
NOGIT="$RV/not a checkout"
mkdir -p "$NOGIT" "$RV/git-log"
cat >"$RV/git-log/git" <<GITF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$RV/git.calls"
exec $(printf '%q' "$(command -v git)") "\$@"
GITF
chmod +x "$RV/git-log/git"
# when_git_fails <command>: <command> in NOGIT — no repository there or above it —, its exit code on stdout.
when_git_fails() {
    local code=0
    : >"$RV/agent-queue.calls"
    : >"$RV/git.calls"
    (cd "$NOGIT" && GIT_CEILING_DIRECTORIES="$RV" HOME="$RV/home" PATH="$RV/git-log:$RV/bin:$PATH" bash -c "$1") \
        >/dev/null 2>&1 || code=$?
    printf '%s' "$code"
}
# only_rev_parse: every call of git was a rev-parse (never a grep, fetch or anything after it).
only_rev_parse() { [ -s "$RV/git.calls" ] && not grep -qv -e '^rev-parse ' -e '^-C .* rev-parse ' "$RV/git.calls"; }
for cmd in TR SKILL_TR; do
    code="$(when_git_fails "$(fill "${!cmd}" "$NOGIT")")"
    check "$cmd: a failed git rev-parse stops the command before test-result (exit $code, neither 0 nor 4)" \
        eval '[ "$code" != 0 ] && [ "$code" != 4 ] && [ ! -s "$RV/agent-queue.calls" ] && only_rev_parse'
done
code="$(when_git_fails "$(fill "$SKILL_GREP" "$NOGIT" --body-file)")"
check "SKILL_GREP: a failed git rev-parse stops the command before git grep (exit $code)" \
    eval '[ "$code" != 0 ] && only_rev_parse'

echo "# the entry rule: the start skill and a new project (v5)"
start_section() { awk '/^## Start of an MVP$/ { f = 1; next } /^## / { f = 0 } f' <<<"$1"; }
SALA_START="$(start_section "$SALA_RULE")"
check "the rule has the section «Start of an MVP»" [ -n "$SALA_START" ]
for want in "The start skill \`agent-queue-start\` takes a new project to its MVP: it asks the owner questions, writes the specification (ТЗ), the plan and the mock-up as files in \`docs/mvp/\`, and after the owner's «да» puts the plan into the queue." \
    "\`/agent-queue-start\` starts it in any project, whenever the owner runs it: the skill makes its own checks." \
    "It exists in Claude only." \
    "A new project — «без ТЗ и задач» — has no \`docs/mvp/\` in the main checkout and has never had a queue task" \
    "(no issue labelled \`agent\`, open or closed)" \
    "An entry session checks it once, before its first answer; it runs \`gh\` only when \`docs/mvp/\` is missing." \
    "In a new project add one line to that answer offering the start skill, and start the skill only on the owner's «да»." \
    "The line never replaces the answer to the owner's request." \
    "Only that \`0\` makes a project new." \
    "A failed check (\`gh\` exits non-zero: no network, no auth) is not «no tasks»: offer nothing; you may say that the check failed." \
    "A Codex session has no start skill: in a new project, instead of the offer, and whenever the owner asks for \`/agent-queue-start\` or the start of an MVP, it advises in one line to open the project in Claude for the start skill."; do
    check "the start section says «$want»" contains "$SALA_START" "$want"
done
check "the new-project check reads every issue labelled agent, open or closed, of the project's own repository" \
    eval 'contains "$SALA_START" "\`gh issue list --repo Yeleup/sala --label agent --state all --limit 1 --json number --jq length\` prints \`0\`" &&
        contains "$(start_section "$SATU_RULE")" "\`gh issue list --repo Yeleup/satu-plus --label agent --state all --limit 1 --json number --jq length\` prints \`0\`"'
check "the start section is the same in the three projects but for the repository" \
    eval '[ "$(start_section "$SATU_RULE" | sed "s|Yeleup/satu-plus|<repo>|g")" = "$(sed "s|Yeleup/sala|<repo>|g" <<<"$SALA_START")" ] &&
        [ "$(start_section "$ESEP_RULE" | sed "s|Yeleup/eseply|<repo>|g")" = "$(sed "s|Yeleup/sala|<repo>|g" <<<"$SALA_START")" ]'
check "the skill the rule offers is the start skill of the kit, run by /agent-queue-start" \
    eval 'grep -qx "name: agent-queue-start" "$START" && contains "$START_DESCRIPTION" "/agent-queue-start"'
# shellcheck disable=SC2034 # read by the check below (eval)
AUTOPILOT_RULE="$(awk '/^## Правило входа$/ { f = 1; next } /^## / { f = 0 } f' "$KIT_ROOT/docs/autopilot.md")"
check "docs/autopilot.md, «Правило входа»: filled (no stub of task 3), the same check and the Codex advice" \
    eval 'not contains "$AUTOPILOT_RULE" "Заполнит задача 3" && contains "$AUTOPILOT_RULE" "gh issue list --repo <repo> --label agent --state all --limit 1 --json number --jq length" &&
        contains "$AUTOPILOT_RULE" "/agent-queue-start" && contains "$AUTOPILOT_RULE" "советует открыть проект в Claude"'

echo "# the entry rule: a Codex review of documents for the user (v3), mock-ups in a browser and Fable after round 3 (v4), Orca's browser (v6)"
for want in "## Codex review of a document for the user" \
    "a Claude Docs document, an artifact page, a Claude Design canvas, a file with a plan, specification, mock-up or diagram — Codex reviews it, synchronously in this session, not through an issue, a PR or the queue" \
    "A short plan of a few points in the chat answer goes without review." \
    'Run `agent-queue review-doc`' 'never assemble `codex exec` yourself' \
    "always a separate Codex run with a clean context, also when a Codex session wrote the document" \
    "a temporary directory, never into the repository" "exported to markdown and its diagrams to images" \
    "quoted verbatim" "never your own assessment of the document" 'Bash `timeout: 600000`' \
    "Codex checks only them, the rest is context" \
    "At most 3 rounds, then Fable's answer (next point) and at most 3 more; Codex reviews every round the same way." \
    'After the third `VERDICT: changes` ask the strongest Claude model with effort `max`, once, about the remaining findings. Currently that is Fable:' \
    'in Claude Code a new sub-agent (Agent tool with `model: fable` and `effort: max`), never a fork of this session; a name without a version means the latest Fable model.' \
    'It gets the `--request` file, the document and the other inputs Codex got (the markdown export, the images, the `--pages` directory), every Codex report and your answers to the findings — never your own assessment of the document.' \
    "For every finding it answers «fix it — and how» or «do not fix — and why»; it changes and publishes nothing." \
    "This session runs rounds 4–6 like rounds 1–3: first per Fable's answer, then on its own." \
    "When Codex repeats a finding Fable answered, your answer to it (\`--answers\`) gives Fable's reasoning itself: Codex sees only the files \`agent-queue review-doc\` passes." \
    "Fable is not asked again, not even about new findings of rounds 4–6." \
    "A Codex session cannot ask Fable: after round 3 the user decides" \
    "The same when Fable cannot be asked or its run fails, with the note «Fable не отвечал: <причина>» in the summary." \
    "in which round Codex approved, what was fixed, whether Fable was asked and what it decided" \
    "Not approved after round 6 (round 3 without Fable): what was fixed, which findings remain and why you disagree, and Fable's position on the findings it answered; the user decides." \
    "«Codex не проверял: <причина>», never silently without review" \
    "An artifact page or a Claude Design canvas Codex views and clicks through itself, in Orca's built-in browser" \
    "save the files of the whole artifact — not only the changed ones: a screen missing from them does not load — to a temporary directory" \
    '(`Artifact read` with `paths`, every file of its `files` listing, and `out_dir`)' \
    'pass that directory as `--pages <dir>`, with the document that goes with it, if any' \
    "No screenshots by hand; Claude Docs diagrams stay images." 'On a next round `--changed <file>` names the changed screens too.'; do
    check "the rule says «$want»" contains "$SALA_RULE" "$want"
done
for gone in "At most 3 rounds." "Not approved after round 3:"; do
    check "the rule no longer says «$gone»: the review goes on after round 3" not contains "$SALA_RULE" "$gone"
done
review_section() { awk '/^## Codex review of a document/ { f = 1 } /^## Reviewing/ { f = 0 } f' <<<"$1"; }
check "the review section is the same in the three projects" \
    eval '[ "$(review_section "$SATU_RULE")" = "$(review_section "$SALA_RULE")" ] && [ "$(review_section "$ESEP_RULE")" = "$(review_section "$SALA_RULE")" ]'
check "the sections in order: the picture of a task, the start of an MVP, its acceptance, the review of documents, «Reviewing a queue task»" \
    eval '[ "$(grep -n "^## " <<<"$SALA_RULE" | cut -d: -f2- | paste -sd "|" -)" = "## Picture of a task|## Start of an MVP|## Acceptance of an MVP|## Codex review of a document for the user|## Reviewing a queue task" ]'
acceptance_section() { awk '/^## Acceptance of an MVP/ { f = 1; next } /^## / { f = 0 } f' <<<"$1"; }
ACCEPT_RULE="$(acceptance_section "$SALA_RULE")"
for want in "«принимаю»" 'run `agent-queue autopilot accept <E>`' "Exit 4: tell the owner why" "never issues of \`agent-queue enqueue\`" \
    'run `agent-queue enqueue-plan --mvp <E> <file>`, then `agent-queue autopilot resume <E>`' "«🤖 MVP готов к вашей приёмке»" \
    "«🤖 Приёмка MVP не прошла за 2 раунда»" "raise \`total\`" "--label agent:mvp --state open"; do
    check "the acceptance section of the rule says «$want»" contains "$ACCEPT_RULE" "$want"
done
ACCEPT_HELP="$(bash "$AQ" autopilot --help)"
for sub in accept resume; do
    check "the rule's autopilot $sub is in agent-queue autopilot --help" grep -q "^agent-queue autopilot $sub " <<<"$ACCEPT_HELP"
done
check "the kit's CLAUDE.md and AGENTS.md hold the acceptance section with the kit's repository" \
    eval '[ "$(grep -lF "gh issue list --repo Yeleup/agent-queue-kit --label agent:mvp --state open" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ]'
REVIEW_HELP="$(bash "$AQ" review-doc --help)"
mapfile -t RULE_OPTIONS < <(awk '/^## Codex review of a document/ { f = 1; next } /^## / { f = 0 } f' <<<"$SALA_RULE" \
    | grep -oE -- '--[a-z]+' | grep -vx -- --help | sort -u)
check "the review section names options of review-doc (${#RULE_OPTIONS[*]}: ${RULE_OPTIONS[*]})" [ "${#RULE_OPTIONS[@]}" -ge 5 ]
for option in "${RULE_OPTIONS[@]}"; do
    check "the option $option of the rule is in agent-queue review-doc --help" grep -qE -- "^ +$option " <<<"$REVIEW_HELP"
done

echo "# the entry rule: the picture of every task, approved by the owner as an Orca artifact before enqueue (v8)"
picture_section() { awk '/^## Picture of a task$/ { f = 1; next } /^## / { f = 0 } f' <<<"$1"; }
PICTURE_RULE="$(picture_section "$SALA_RULE")"
check "the rule has the section «Picture of a task»" [ -n "$PICTURE_RULE" ]
check "the rule has no section «Mock-up of a design task» and no mock-up only for a task about the design any more" \
    eval 'not contains "$SALA_RULE" "## Mock-up of a design task" && not contains "$SALA_RULE" "A task about the design is enqueued only after" && not contains "$SALA_RULE" "«без макета» (the task is enqueued without one)" && not contains "$SALA_RULE" "Макет: утверждаю?"'
for want in "- Every task is enqueued only after the user approved its picture: «Picture of a task» below." \
    "- Every issue body of \`agent-queue enqueue\` and \`agent-queue enqueue --kit\` has a section \`## Готово, когда\`: checkable points, the same as on the picture — also for a task without one («без картины»)." \
    "If the user says «сразу» (now): enqueue it once its picture is approved."; do
    check "the rule's first section says «$want»" contains "$SALA_RULE" "$want"
done
for want in "Every task an entry session enqueues — with \`agent-queue enqueue\` or \`agent-queue enqueue --kit\` — is enqueued only after the user approved its picture" \
    "The user may always say «без картины» (the task is enqueued without one; its section \`## Готово, когда\` stays)." \
    "Where: before \`agent-queue enqueue\` and \`agent-queue enqueue --kit\`, «сразу» included." \
    "Not with «сделай сам» or «без очереди»: the session makes the change as before — «покажи картину» there gets the picture made, reviewed and shown as below up to «Утверждаю», and nothing is enqueued." \
    "Never for the user's remarks to an MVP (\`agent-queue enqueue-plan --mvp\`, «Acceptance of an MVP») and never in the start skill \`agent-queue-start\`: an MVP has its own design board and plan." \
    "What it shows: what changes for the user — «было → станет»; for a change without screens, a scheme of the steps (who or what does what, in which order); for a change of screens, the mock-up of the screens and states the request changes, each at the widths 390 and 1440" \
    "«Не делаем»; «Готово, когда» — checkable points; the user's decisions and, apart from them, the session's own proposals." \
    "Invented data only — the link is public: nothing from the databases, logs, coordinator caches or production servers of the projects, no screenshots of the running app." \
    "a temporary directory of its own for each picture, outside every checkout (\`mktemp -d\`), holding only the page \`<dir>/index.html\`" \
    "The page is self-contained — its CSS and images inside the file" "Orca publishes that one file, never files beside it" \
    "and stays within the upload limit of the Orca CLI." \
    "Several related tasks may share one page: each task a section of its own, with its own «Готово, когда» and its own «Утверждаю»; a change to one of them after another one's «Утверждаю» is a new, separate publication, never an \`update\` of the approved one." \
    "The text of the task matches the picture: its section \`## Готово, когда\` holds the same points as the picture (on a shared page, as the task's own section)." \
    "The section is required in every task of \`agent-queue enqueue\` and \`agent-queue enqueue --kit\`, with a picture and without one («без картины»): the agent checks its work by it." \
    "Codex reviews it as «Codex review of a document for the user» says, with \`agent-queue review-doc --request <file> --pages <dir> <draft>\`" \
    "the \`--request\` file with the user's request and decisions quoted verbatim, the picture's directory as it is (no \`Artifact read\` export: the file is local already) and the draft of the issue body as the document: Codex checks the picture against the user's request and against the draft." \
    "The user is shown the version the last review saw, unchanged, with the summary of the review." \
    "Showing: \`$O_LINE\`, never a bare \`orca\` (on Linux outside an Orca terminal that is GNOME's screen reader)." \
    'The first version: `"$O" artifacts share <dir>/index.html --json`' \
    "Orca's answer gives the link (\`result.shareUrl\`), the artifact id (\`result.artifact.slug\`) and the link's expiry (\`result.artifact.expiresAt\`, when not null)." \
    'A next version of the same picture: `"$O" artifacts update <dir>/index.html --json` — the same path keeps the link; an update moves the expiry, so take it from that answer.' \
    "Give the user the link and its expiry, if any, then AskUserQuestion «Картина: утверждаю?» with «Утверждаю» and «Есть правки» — on a shared page, a question for each task. Remarks: a new version, its review, a new showing." \
    "Publishing fails — \`artifact_sharing_disabled\` (publishing is off: only the user turns it on, Orca Settings → Artifacts), Orca does not answer, any other error of \`artifacts\`: tell the user the reason and enqueue nothing until the user says «без картины» or removes the cause." \
    "After «Утверждаю»: \`agent-queue enqueue\` (\`agent-queue enqueue --kit\`) with a section \`## Утверждённая картина\` in the issue body — \`- Ссылка: <link>\`, \`- id: <id>\`, \`- Срок: <expiry>\` (only when there is one) and what the picture shows for this task: its section of the page, the screens and states." \
    "The approved publication never changes again, no \`update\` of it: the implementer and the reviewer see the very version the user approved; another version is another picture and another «Утверждаю»." \
    "The kit never deletes the approved picture, merged or not: its link stays until the user deletes it in Orca's artifacts panel (the id is in the task) — Orca itself closes it at its expiry (\`- Срок:\`, 30 days after the last \`share\` or \`update\`)." \
    "A coordinator that finds the approved picture gone or expired blocks the task (\`agent:blocked\`): show it again as above and post its new section \`## Утверждённая картина\` as a comment of that issue" \
    "(\`gh issue comment <N> --repo Yeleup/sala --body-file <file>\`, for a task of \`agent-queue enqueue --kit\` \`--repo\` of the repository in its link — the kit's; the newest section counts), or the user answers «без картины» there; then the label comes off." \
    "With the draft as the document, \`review-doc\` itself asks Codex to compare the picture's section of this task with it, the «Готово, когда» points both ways; the draft's first line names that section as its heading reads on the page (\`Раздел картины: «<heading>»\`), so that on a shared page Codex compares the right one." \
    "For a task of \`agent-queue enqueue --kit\` from another project, run \`review-doc\` in the kit's main checkout — the path in \`~/.config/agent-queue-kit/projects\` whose \`.agent-queue/config.json\` names the project \`agent-queue-kit\` (\`cd\` there, the inputs by absolute paths): Codex checks against the code of the repository it runs in." \
    "A task enqueued before v8 may carry a section \`## Утверждённый макет\` (rule v7: the mock-up of a design task): the coordinator treats it as an approved picture"; do
    check "the picture section says «$want»" contains "$PICTURE_RULE" "$want"
done
check "the acceptance section says that the owner's remarks to an MVP get no picture, as the «as above» there does not" \
    contains "$ACCEPT_RULE" "never issues of \`agent-queue enqueue\`, and get no picture («Picture of a task» is not for an MVP). Settle them with the owner as above"
mapfile -t RULE_ORCA < <(grep -oE '[^ (`]+ artifacts (share|update|unshare|list|delete)' <<<"$SALA_RULE")
check "the rule runs artifacts share and update only, each as \"\$O\" (${RULE_ORCA[*]})" \
    eval '[ -z "$(printf "%s\n" "${RULE_ORCA[@]}" | grep -v "^\"\$O\" artifacts ")" ] && [ "$(printf "%s\n" "${RULE_ORCA[@]}" | sed "s/.* //" | sort -u | paste -sd " ")" = "share update" ]'
check "«сделай сам» and «без очереди» with «покажи картину»: the picture shown, nothing enqueued, the link left to the owner (no unshare by the session)" \
    eval 'contains "$PICTURE_RULE" "«покажи картину» there gets the picture made, reviewed and shown as below up to «Утверждаю», and nothing is enqueued." && not contains "$PICTURE_RULE" "takes the link down"'
check "the kit never deletes the approved picture: no coordinator deletes it after the merge, the user alone deletes its link in Orca's artifacts panel" \
    eval 'not contains "$SALA_RULE" "deletes the artifact" && not contains "$SALA_RULE" "right after the merge" && not contains "$SALA_RULE" "mockups/" &&
        contains "$PICTURE_RULE" "its link stays until the user deletes it in Orca'"'"'s artifacts panel"'
bare="$(grep -nE '(^|[^-a-zA-Z_./])orca ' <<<"$SALA_RULE" || true)"
check "no bare orca command in the rule${bare:+: $(head -n 1 <<<"$bare")}" [ -z "$bare" ]
check "the picture section is the same in the three projects but for the repository" \
    eval '[ "$(picture_section "$SATU_RULE" | sed "s|Yeleup/satu-plus|<repo>|g")" = "$(sed "s|Yeleup/sala|<repo>|g" <<<"$PICTURE_RULE")" ] &&
        [ "$(picture_section "$ESEP_RULE" | sed "s|Yeleup/eseply|<repo>|g")" = "$(sed "s|Yeleup/sala|<repo>|g" <<<"$PICTURE_RULE")" ]'
mapfile -t PICTURE_OPTIONS < <(grep -oE -- '--[a-z]+' <<<"$PICTURE_RULE" | grep -vx -- --json | grep -vx -- --repo | grep -vx -- --body | grep -vx -- --kit | grep -vx -- --mvp | sort -u)
check "the picture section names the options --request and --pages of review-doc (${PICTURE_OPTIONS[*]})" \
    eval '[ "$(printf "%s\n" "${PICTURE_OPTIONS[@]}" | paste -sd " ")" = "--pages --request" ]'
for option in "${PICTURE_OPTIONS[@]}"; do
    check "the option $option of the picture section is in agent-queue review-doc --help" grep -qE -- "^ +$option " <<<"$REVIEW_HELP"
done
check "review-doc takes --pages together with a document (the draft of the issue body)" \
    grep -qF 'agent-queue review-doc --request <file> --pages <dir> [те же опции] [<document> [image...]]' <<<"$REVIEW_HELP"
check "the kit's CLAUDE.md and AGENTS.md hold the picture section with the kit's repository" \
    eval '[ "$(grep -lxF "## Picture of a task" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ] &&
        [ "$(grep -lF "gh issue comment <N> --repo Yeleup/agent-queue-kit --body-file <file>" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ] &&
        [ "$(grep -lF "## Mock-up of a design task" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 0 ]'

echo "# the kit's own CLAUDE.md and AGENTS.md hold the rule rendered with the kit's config"
K="$T/kit-copy"
new_project "$K" "$(cat "$KIT_ROOT/.agent-queue/config.json")"
cp "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" "$K/"
cd "$K"
run_aq rules --check
check "rules --check in a copy of the kit's CLAUDE.md, AGENTS.md and config: exit 0, both ок (exit $CODE: $OUT $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(grep -c "^ок" <<<"$OUT")" = 2 ]'
check "the kit's rule is v9" eval 'grep -qx "<!-- agent-queue rule v9 -->" "$KIT_ROOT/CLAUDE.md" && grep -qx "<!-- agent-queue rule v9 -->" "$KIT_ROOT/AGENTS.md"'
check "the kit's CLAUDE.md and AGENTS.md offer the start skill by a check of the kit's own repository" \
    eval '[ "$(grep -lF "\`gh issue list --repo Yeleup/agent-queue-kit --label agent --state all --limit 1 --json number --jq length\` prints \`0\`" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ] &&
        [ "$(grep -lF "\`/agent-queue-start\` starts it in any project" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ]'
check "the kit's CLAUDE.md and AGENTS.md ask Fable after round 3 and allow 6 rounds" \
    eval '[ "$(grep -lF "After the third \`VERDICT: changes\` ask the strongest Claude model with effort \`max\`, once, about the remaining findings. Currently that is Fable:" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ] &&
        [ "$(grep -lF "Not approved after round 6" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ]'

echo "# no version of Fable in the kit's rules, skills, lib and docs: the strongest Claude model, currently Fable (23.11.2026)"
# The one dated record of docs/autopilot.md: what the check of 02.11.2026 saw that day, not a rule.
FABLE_RECORD='`subagent_type: general-purpose`; подагент в тот день ответил как `claude-fable-5-1`.'
# A version of Fable: a number after the name as a whole word, in any case, with nothing between («Fable5») or only
# whitespace and punctuation — a line break included, and any ASCII punctuation mark —, also with a «v» or «version»
# before the number: «Fable 5.1», «Use Fable 6.», «claude-fable-5-1», «fable_6», «Fable (v5.1)», «Fable/5.1», «Fable,
# 5.1», «Fable: 5.1», «Fable [5.1](notes.md)», «Fable version 5», «Claude Fable» at the end of a line and «5.1» on the
# next. Counts are not told from versions: «Ask Fable 3 questions» is a finding too, so the kit's texts never write a
# number right after «Fable». «Fable's» and «fable-task» are none, nor the two service fragments below.
FABLE_VERSION='[^[:alnum:]]fable[[:punct:][:space:]]*((v|version)[[:punct:][:space:]]*)?[0-9]'
# The two service fragments cut out before the search, exactly as written: the label of the driver's daily summary
# «**Решения Fable:** 2» (a count after it) and the expression of the pattern `Fable [0-9]+(\.[0-9]+)*` in lib/queue.sh
# that knows an earlier kit's decision. Each is replaced by the byte \001 — no letter, digit, punctuation or
# whitespace —, not removed: it ends a run on both sides, so the text around it is never glued together («Fable.
# **Решения Fable:** 2» is no finding, «`legacyFable [0-9]+`**Fable 5.1**» is one), and line breaks stay where they were.
FABLE_SERVICE_LABEL='Решения Fable:'
FABLE_SERVICE_PATTERN='Fable [0-9]+'
# Unicode marks are matched as their UTF-8 bytes and the search runs in the C locale, so it is the same in any locale
# and awk: every Unicode White_Space character beyond ASCII — next line U+0085, no-break U+00A0, U+1680, U+2000–U+200A,
# line and paragraph separators U+2028, U+2029, narrow no-break U+202F, U+205F, ideographic U+3000 — becomes « »,
# dashes and the minus sign (U+2010–U+2015, U+2212) «-», quotes («», “”„, ‘’) «"», and zero-width characters (U+200B–
# U+200D, U+2060, U+FEFF) are dropped; any other non-ASCII character ends the run like a letter.
FABLE_SPACES=$'\302\205|\302\240|\341\232\200|\342\200\200|\342\200\201|\342\200\202|\342\200\203|\342\200\204'
FABLE_SPACES+=$'|\342\200\205|\342\200\206|\342\200\207|\342\200\210|\342\200\211|\342\200\212|\342\200\250'
FABLE_SPACES+=$'|\342\200\251|\342\200\257|\342\201\237|\343\200\200'
FABLE_DASHES=$'\342\200\220|\342\200\221|\342\200\222|\342\200\223|\342\200\224|\342\200\225|\342\210\222'
FABLE_QUOTES=$'\302\253|\302\273|\342\200\234|\342\200\235|\342\200\236|\342\200\230|\342\200\231'
FABLE_ZERO_WIDTH=$'\342\200\213|\342\200\214|\342\200\215|\342\201\240|\357\273\277'
# fable_versions <file>: «<file>:<line>:<text>» for every line where a version of Fable (FABLE_VERSION) starts. Markdown
# marks are dropped first — «`», «*», «~», and «_» at the edge of a word («`Fable` 5.1», «**Fable** 5.1», «_Fable_
# 5.1») —, then the whole file is searched at once, so a version after a line break is found as well. The two service
# fragments are cut out first; in docs/autopilot.md the dated record is dropped too.
fable_versions() {
    local record=""
    [ "$1" != "$KIT_ROOT/docs/autopilot.md" ] || record="$FABLE_RECORD"
    LC_ALL=C awk -v record="$record" '{ print (record != "" && $0 == record ? "" : $0) }' "$1" \
        | LC_ALL=C sed -E 's/[`*~]//g; s/(^|[^[:alnum:]_])_+/\1/g; s/_+([^[:alnum:]_]|$)/\1/g' \
        | LC_ALL=C awk -v re="$FABLE_VERSION" -v spaces="$FABLE_SPACES" -v dashes="$FABLE_DASHES" \
            -v quotes="$FABLE_QUOTES" -v zero="$FABLE_ZERO_WIDTH" -v label="$FABLE_SERVICE_LABEL" \
            -v pattern="$FABLE_SERVICE_PATTERN" -v name="${1#"$KIT_ROOT/"}" '
            # cut <s> <fragment>: <s> with every occurrence of the fixed string <fragment> replaced by the byte \001.
            function cut(s, f,   i, out) {
                out = ""
                while ((i = index(s, f)) > 0) { out = out substr(s, 1, i - 1) "\001"; s = substr(s, i + length(f)) }
                return out s
            }
            { line[NR] = $0; text = text "\n" $0 }
            END {
                gsub(zero, "", text); gsub(spaces, " ", text); gsub(dashes, "-", text); gsub(quotes, "\"", text)
                text = cut(cut(text, label), pattern); low = tolower(text "\n"); done = 0; last = 0
                while (match(substr(low, done + 1), re)) {
                    head = substr(low, 1, done + RSTART); n = gsub(/\n/, "", head)
                    if (n != last) print name ":" n ":" line[n]
                    last = n; done += RSTART + RLENGTH - 1
                }
            }'
}
printf '%s\n' 'ask Claude Fable 5.1 with effort max' 'Fable5 here' 'the id claude-fable-5-1' 'Fable v5' 'FABLE (5.2)' \
    'model fable_6' 'Ask Claude `Fable` 5.1 with effort max.' '**Fable** 5.3 and _Fable_ 5.4' 'the full name Claude Fable 6 decides' \
    'Use Fable 6.' $'a tab: Fable\t5.1' 'Ask Claude Fable 3 questions about the plan.' 'Ask Fable 3 questions about the plan.' \
    'Fable version 5, ~~Fable~~ 5 and Fable-v5.1' $'no-break: Fable\302\2405.1, narrow: Fable\342\200\2575.2' $'zero width: Fable\342\200\2135' \
    'a line that ends with Claude Fable' '5.1 on the next line' 'a comment that ends with Fable' '#   (5.3) indented' \
    '- a list item: Claude Fable' '  5 continues it' 'a line that ends with Fable' '3. the next list item' \
    'Fable/5.1, Fable@5 and fable=6' 'Fable, 5.1' $'an em dash: Fable \342\200\224 5.1' $'\302\253Fable\302\273 5.1 in quotes' \
    'the model (Claude Fable) 5.1' 'Fable; v. 6' 'Use Claude Fable: 5.1.' 'Use Claude Fable [5.1](release-notes.md).' \
    'Fable: 3 rounds, then 4–6' $'next line: Fable\302\2055.1' $'ogham: Fable\341\232\2005.1' $'line separator: Fable\342\200\2505.1' \
    $'paragraph separator: Fable\342\200\2515.1' >"$T/fable-forms.md"
fable_all="1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 19 21 23 25 26 27 28 29 30 31 32 33 34 35 36 37"
same "$fable_all" "$(fable_versions "$T/fable-forms.md" | cut -d: -f2 | paste -sd ' ')" \
    "the check finds a number right after «Fable», a count too: at the end of a sentence, after a tab, a no-break space or any other Unicode space, after any punctuation («:» and «[» too), a dash or quotes, Markdown around the name, a line broken after it"
same "$fable_all" "$(LC_ALL=C fable_versions "$T/fable-forms.md" | cut -d: -f2 | paste -sd ' ')" \
    "… the same in the C locale"
printf '%s\n' "Fable's answer (next point)" 'Agent tool with `model: fable` and `effort: max`' \
    '**Решения Fable:** 2 — по #43 (вопрос), по #44 (деление).' 'Решил Claude Fable (effort max). Журнал решений — задача «MVP» #41.' \
    'a name without a version means the latest Fable model.' 'files `fable-task-<N>.json` and `fable-diff.patch`' \
    'the review asks Fable' 'and then decides.' 'unfable5 is not the name' 'test("^Решил Claude Fable [0-9]+(\\.[0-9]+)*$")' \
    'сейчас это Fable (решение от 23.11.2026)' $'Fable\342\200\231s 2 answers' "$FABLE_RECORD" >"$T/fable-names.md"
same "13" "$(fable_versions "$T/fable-names.md" | cut -d: -f2 | paste -sd ' ')" \
    "no finding for the name without a number after it, as the kit writes it (the two service fragments — the label of the daily summary, the pattern of lib/queue.sh —, a word after the bracket, an apostrophe); the dated record counts outside docs/autopilot.md"
printf '%s\n' '**Решения Fable:** 2 — по #43 (вопрос).' 'the pattern `legacyFable [0-9]+`**Fable 5.1**' \
    '`labelРешения Fable:`**Fable 5.2**' 'test("^Решил Claude Fable [0-9]+(\\.[0-9]+)*$")' \
    '**Решения Fable:** 2, по решению Fable 5.3' >"$T/fable-service-found.md"
same "2 3 5" "$(fable_versions "$T/fable-service-found.md" | cut -d: -f2 | paste -sd ' ')" \
    "a version right next to a service fragment is found (the fragment is never glued to the word before it), and so is the version of another «Fable» after the label on the same line; the lines of the findings are right"
printf '%s\n' 'Модель для разбора — Fable. **Решения Fable:** 2 — по #43 (вопрос).' 'Claude Fable: `Fable [0-9]+` (2 forms)' \
    >"$T/fable-service-count.md"
same "" "$(fable_versions "$T/fable-service-count.md")" \
    "no finding for the summary count after an earlier «Fable» on the same line, nor for a number after the pattern of lib/queue.sh there (the fragment is never glued to the text after it)"
check "docs/autopilot.md keeps the dated record of the check of 02.11.2026 once, a record, not a rule" \
    eval '[ "$(grep -cxF -- "$FABLE_RECORD" "$KIT_ROOT/docs/autopilot.md")" = 1 ] && grep -qF "Запись о проверке, а не правило: доступность проверена 02.11.2026" "$KIT_ROOT/docs/autopilot.md"'
mapfile -t fable_files < <(find "$KIT_ROOT/templates" "$KIT_ROOT/skill" "$KIT_ROOT/lib" "$KIT_ROOT/docs" "$KIT_ROOT/bin" -type f | sort)
fable_files+=("$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md")
check "the check reads the rule template, the skills, lib, bin and docs (${#fable_files[@]} files)" \
    eval '[ "${#fable_files[@]}" -ge 20 ] && printf "%s\n" "${fable_files[@]}" | grep -qxF "$KIT_ROOT/templates/agent-queue.md" &&
        printf "%s\n" "${fable_files[@]}" | grep -qxF "$KIT_ROOT/skill/agent-queue-start/SKILL.md" &&
        printf "%s\n" "${fable_files[@]}" | grep -qxF "$KIT_ROOT/skill/agent-queue/references/autopilot-driver.md" &&
        printf "%s\n" "${fable_files[@]}" | grep -qxF "$KIT_ROOT/lib/queue.sh" && printf "%s\n" "${fable_files[@]}" | grep -qxF "$KIT_ROOT/docs/autopilot.md"'
fable_found=""
for f in "${fable_files[@]}"; do
    fable_found+="$(fable_versions "$f")"$'\n'
done
fable_found="$(grep -v '^$' <<<"$fable_found" || true)"
check "no version of Fable is written in the rule template, the kit's CLAUDE.md and AGENTS.md, the skills, lib, bin and docs${fable_found:+: $(head -n 1 <<<"$fable_found")}" \
    [ -z "$fable_found" ]

echo "# rules --check, boost"
P="$T/satu-plus"
cd "$P"
run_aq rules --check
check "nothing written yet: exit 4, the guideline named" eval '[ "$CODE" = 4 ] && contains "$OUT" "отличается .ai/guidelines/agent-queue.md"'
mkdir -p .ai/guidelines
bash "$AQ" rules >.ai/guidelines/agent-queue.md
boost_file() {
    printf '<laravel-boost-guidelines>\n=== foundation rules ===\n\nx\n\n=== .ai/agent-queue rules ===\n\n%s\n\n=== other rules ===\n\ny\n</laravel-boost-guidelines>\n' "$1" >"$2"
}
boost_file "$(cat .ai/guidelines/agent-queue.md)" CLAUDE.md
boost_file "$(sed 's/  */   /g' .ai/guidelines/agent-queue.md)" AGENTS.md
run_aq rules --check
check "the guideline and both renderings (one with other spaces): exit 0" eval '[ "$CODE" = 0 ] && [ "$(grep -c "^ок" <<<"$OUT")" = 3 ]'
sed -i 's/$/\r/' CLAUDE.md
run_aq rules --check
check "a rendering with CR LF line ends: still the same (exit $CODE)" [ "$CODE" = 0 ]
boost_file "$(sed 's/Codex reviews/Codex reviews twice/' .ai/guidelines/agent-queue.md)" AGENTS.md
run_aq rules --check
check "a stale rendering in AGENTS.md: exit 4, only it named" \
    eval '[ "$CODE" = 4 ] && contains "$OUT" "отличается AGENTS.md" && [ "$(grep -c "^отличается" <<<"$OUT")" = 1 ]'
printf '<laravel-boost-guidelines>\n=== foundation rules ===\nx\n</laravel-boost-guidelines>\n' >AGENTS.md
run_aq rules --check
check "no section in AGENTS.md: exit 4" eval '[ "$CODE" = 4 ] && contains "$OUT" "отличается AGENTS.md"'
run_aq rules --write
same 1 "$CODE" "an unknown argument: exit 1"

echo "# rules, files"
P="$T/files"
new_project "$P" "$(config files acme/files master "make test" "No real data." | jq '.entry_rule = "files"')"
cd "$P"
printf '# Project rules\n\nKeep this.\n' >CLAUDE.md
run_aq rules
check "files: both files written" eval '[ "$CODE" = 0 ] && contains "$OUT" "записано  CLAUDE.md" && contains "$OUT" "записано  AGENTS.md"'
check "files: the text before the block kept" eval '[ "$(head -n 3 CLAUDE.md)" = "$(printf "# Project rules\n\nKeep this.")" ]'
printf '\nAfter the block.\n' >>CLAUDE.md
first="$(cat CLAUDE.md)"
run_aq rules
same "без изменений CLAUDE.md|$first" "$(head -n 1 <<<"$OUT")|$(cat CLAUDE.md)" "files: a repeat changes nothing"
run_aq rules --check
check "files: --check after writing: exit 0" [ "$CODE" = 0 ]
jq '.tests.full = "make check"' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json
run_aq rules --check
check "files: another tests.full: --check exits 4" [ "$CODE" = 4 ]
run_aq rules
check "files: rewritten, the text around kept" \
    eval 'contains "$(cat CLAUDE.md)" "neither the full \`make check\` nor a filtered run" && contains "$(cat CLAUDE.md)" "Keep this." && contains "$(cat CLAUDE.md)" "After the block." && [ "$(grep -c "agent-queue:begin" CLAUDE.md)" = 1 ]'
sed -i '/agent-queue:end/d' AGENTS.md
cp AGENTS.md "$T/agents.half"
run_aq rules
check "files: a begin without an end is an error, the file untouched" \
    eval '[ "$CODE" = 1 ] && contains "$ERR" "out of order or more than once (b)" && cmp -s AGENTS.md "$T/agents.half"'

echo "# rules: markers, CR LF, values with braces, failed reads"
cd "$P"
cp CLAUDE.md "$T/claude.before"
{ printf '%s\n' '<!-- agent-queue:end -->' 'between'; printf '%s\n' '<!-- agent-queue:begin (agent-queue rules writes this block; edit templates/agent-queue.md of the kit or the config) -->'; printf 'tail\n'; } >AGENTS.md
cp AGENTS.md "$T/agents.reversed"
run_aq rules
check "reversed markers: exit 1, the file byte for byte as it was" eval '[ "$CODE" = 1 ] && cmp -s AGENTS.md "$T/agents.reversed" && contains "$ERR" "out of order"'
run_aq rules --check
same 1 "$CODE" "reversed markers: --check is an error (1), not «different» (4)"
rm AGENTS.md
bash "$AQ" rules >/dev/null
sed -i 's/$/\r/' CLAUDE.md
run_aq rules
check "CR LF line ends: the block is found, nothing appended" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "без изменений CLAUDE.md" && [ "$(grep -c "agent-queue:begin" CLAUDE.md)" = 1 ]'
jq '.data_rule = "Write {{customer_name}} and {{tests.full}} as placeholders."' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json
run_aq rules
check "a value with braces is inserted as written, not read as a placeholder" \
    eval '[ "$CODE" = 0 ] && contains "$(cat AGENTS.md)" "Write {{customer_name}} and {{tests.full}} as placeholders. Describe"'
chmod 000 AGENTS.md
run_aq rules --check
chmod 644 AGENTS.md
same 1 "$CODE" "an unreadable AGENTS.md: --check is an error (1)"
P2="$T/satu-plus"
cd "$P2"
chmod 000 .ai/guidelines/agent-queue.md
run_aq rules --check
chmod 644 .ai/guidelines/agent-queue.md
same 1 "$CODE" "boost: an unreadable guideline is an error (1), not «different»"

echo "# the kit's own orca.yaml: setup names a missing tool"
SETUP="$(awk '/^  setup: \|$/ { f = 1; next } f && /^  [^ ]/ { exit } f { sub(/^    /, ""); print }' "$KIT_ROOT/orca.yaml")"
check "orca.yaml has a setup script" contains "$SETUP" "command -v"
mkdir -p "$T/tools"
for tool in bash git gh jq flock tar make script systemd-escape systemd-socket-activate docker; do
    printf '#!/bin/sh\n' >"$T/tools/$tool"
    chmod +x "$T/tools/$tool"
done
CODE=0
PATH="$T/tools" "$BASH" -c "$SETUP" >/dev/null 2>"$T/setup.err" || CODE=$?
check "setup with every tool: exit 0 (exit $CODE: $(cat "$T/setup.err"))" [ "$CODE" = 0 ]
rm "$T/tools/make" "$T/tools/docker"
CODE=0
PATH="$T/tools" "$BASH" -c "$SETUP" >/dev/null 2>"$T/setup.err" || CODE=$?
check "setup without make, shellcheck and docker: exit 1, both named" \
    eval '[ "$CODE" = 1 ] && grep -q "missing tools: make shellcheck-or-docker" "$T/setup.err"'

echo "# the run-list loop of the adapter"
LOOP="$(awk '/^c=""; while :;/ { f = 1 } f { print } f && /; done$/ { exit }' "$ADAPTER" | sed 's|<repo>|acme/shop|g; s/<N>/955/g')"
check "run-list loop found in orca.md" [ -n "$LOOP" ]
# Orca's short view — what the CLI of Orca 1.4.254 prints without --full — of an answer of run-list, task-list or
# worker-list written in its full view ($key: RUNS, TASKS, LIST), for the fake orca CLIs below. A Run keeps its id and
# its objective on one line, cut to 160 characters (no coordinator_handle, no created_at); a task its id, status and
# title (no spec, no result); a worker its dispatch, task, state, liveness, terminal, terminalState, workspace and host
# (no counts). An answer that is not ok, or has no such list, goes out as it is.
cat >"$T/bin/short-view.jq" <<'JQ'
def line: gsub("\\s+"; " ") | ltrimstr(" ") | rtrimstr(" ") | if length > 160 then (.[0:159] | rtrimstr(" ")) + "…" else . end;
def present: with_entries(select(.value != null));
if type != "object" then .
elif .ok != true then .
elif $key == "RUNS" and (.result.runs | type) == "array" then
    {ok, result: ({runs: [.result.runs[] | {id, objective: (.objective | if type == "string" then line else . end)}
        + (if .legacy == true then {legacy: true} else {} end)]} + (if .result.nextCursor then {nextCursor: .result.nextCursor} else {} end))}
elif $key == "TASKS" and (.result.tasks | type) == "array" then
    {ok, result: ({tasks: [.result.tasks[] | {id, status, title: (.display_name // .task_title // ((.spec // "")[0:60])),
        deps: (if .deps != null and .deps != "[]" then .deps else null end), parentId: .parent_id, dispatchId: .dispatch_id,
        assignee: .assignee_handle} | present], runId: .result.runId} + (if .result.legacyReadOnly == true then {legacyReadOnly: true} else {} end))}
elif $key == "LIST" and (.result.workers | type) == "array" then
    {ok, result: ({workers: [.result.workers[] | {dispatchId, taskId, state: .workerState, liveness: .projection.liveness.verdict,
        terminal: .agentTerminalHandle, terminalState, workspace: (.projection.workspace.id // .resource.worktreeId),
        host: .projection.host.id} | present], scope: .result.scope}
        + (if .result.page.hasMore == true and .result.page.nextCursor then {nextCursor: .result.page.nextCursor} else {} end))}
else . end
JQ
# run_row <id> <objective> <coordinator_handle> <created_at>: a Run of `orca orchestration run-list --full --json` in
# Orca 1.4.254's full view (ids invented).
run_row() {
    jq -nc --arg id "$1" --arg objective "$2" --arg handle "$3" --arg at "$4" '{consumer_generation: 1, coordinator_handle: $handle,
        created_at: $at, id: $id, legacy: false, objective: $objective, updated_at: $at}'
}
# A Run whose objective is longer than the 160 characters of the short view.
LONG_OBJECTIVE="Issue acme/shop#955: retitled: a reminder an hour before the visit, moving and cancelling a booking from the reminder, the client's booking history on the card and the day's bookings exported"
jq -nc --argjson runs "[$(run_row run_kit "$LONG_OBJECTIVE" term_kit 2026-01-03T00:00:00Z),$(run_row run_9550 "Issue acme/shop#9550: other" term_9550 2026-01-02T00:00:00Z)]" \
    '{id: "44444444-0000-4000-8000-000000000001", ok: true, result: {runs: $runs, nextCursor: "page-2"}}' >"$T/bin/runs-1.json"
jq -nc --argjson runs "[$(run_row run_old "Issue #955: from a project copy" term_old 2026-01-01T00:00:00Z),$(run_row run_other_repo "Issue acme/other#955: other" term_other_repo 2026-01-01T00:00:00Z)]" \
    '{id: "44444444-0000-4000-8000-000000000002", ok: true, result: {runs: $runs, nextCursor: null}}' >"$T/bin/runs-2.json"
cat >"$T/bin/orca" <<'STUB'
#!/usr/bin/env bash
# orca orchestration run-list as Orca 1.4.254 answers it: runs-1.json, then for --cursor runs-2.json (PAGE2: error or
# empty in its place), whole with --full and in Orca's short view (short-view.jq) without it; each call logged to
# LOOP_CALLS.
printf '%s\n' "$*" >>"$LOOP_CALLS"
page="${0%/*}/runs-1.json"
case " $* " in
    *" --cursor "*)
        case "${PAGE2:-}" in
            error) echo '{"ok":false,"error":{"code":"runtime_timeout"}}'; exit 1 ;;
            empty) echo '{"ok":true,"result":{}}'; exit 0 ;;
        esac
        page="${0%/*}/runs-2.json" ;;
esac
case " $* " in
    *" --full "*) cat -- "$page" ;;
    *) jq -c --arg key RUNS -f "${0%/*}/short-view.jq" "$page" ;;
esac
STUB
chmod 700 "$T/bin/orca"
# loop <page 2> [<block>]: the loop (or <block>) with the fake run-list; status, loop.out and loop.calls.
loop() { : >"$T/loop.calls"; PATH="$T/bin:$PATH" PAGE2="$1" LOOP_CALLS="$T/loop.calls" bash -c "${2:-$LOOP}" >"$T/loop.out" 2>"$T/loop.err"; }
# runs_found: each Run the loop printed as «<id> <coordinator_handle> <created_at>», on one line.
runs_found() { jq -rs 'map("\(.id) \(.coordinator_handle) \(.created_at)") | join(",")' "$T/loop.out"; }
status=0; loop ok || status=$?
same "0 run_kit term_kit 2026-01-03T00:00:00Z,run_old term_old 2026-01-01T00:00:00Z" "$status $(runs_found)" \
    "the loop finds this repository's Run and the old one of a project copy, not #9550 or another repository's — each with its coordinator_handle and created_at, which only Orca's full view has"
same "$LONG_OBJECTIVE" "$(jq -rs '.[0].objective' "$T/loop.out")" \
    "a Run's objective is printed whole, not cut to the 160 characters of Orca's short view (${#LONG_OBJECTIVE} characters)"
same "$(printf '%s\n' "orchestration run-list --limit 100 --full --json" "orchestration run-list --limit 100 --cursor page-2 --full --json")" \
    "$(cat "$T/loop.calls")" "the loop asks for Orca's full view on every page, the second one by the cursor of the first"
status=0; loop ok "${LOOP/ --full --json/ --json}" || status=$?
same "0 run_kit null null,run_old null null" "$status $(runs_found)" \
    "the same loop without --full gets Orca's short view: the Runs, but no coordinator_handle or created_at — the checks above fail without it"
status=0; loop error || status=$?
check "a failing page 2 exits non-zero (not the end of the list)" [ "$status" -ne 0 ]
status=0; loop empty || status=$?
check "page 2 without runs exits non-zero" [ "$status" -ne 0 ]

echo "# the adapter takes the agents' state from Orca: no screen of a worker, specs in files, workers kept open"
# The adapter's text with every line that continues (a trailing backslash) joined to the next one.
ADAPTER_TEXT="$(sed -e ':a' -e '/\\$/{N;s/\\\n */ /;ba' -e '}' "$ADAPTER")"
for gone in worker-retain "esc to interrupt" "check --ack" '--spec "' "--spec '"; do
    check "the adapter has no «$gone»" not grep -qF -- "$gone" "$ADAPTER"
done
check "the wait's checkpoint is a timeout, never an empty answer or result" not grep -qiE 'empty (answer|result) is a checkpoint' "$ADAPTER"
spec="$(grep -rnE -- '--spec[ =]' "$KIT_ROOT/skill" || true)"
check "no skill passes a spec as a text, only as a file (--spec-file)${spec:+: $(head -n 1 <<<"$spec")}" [ -z "$spec" ]
mapfile -t IDLE < <(grep -n 'tui-idle' "$ADAPTER")
check "tui-idle only for a Claude terminal in the main checkout, never for a worker (${#IDLE[*]} lines)" \
    eval '[ "${#IDLE[@]}" = 1 ] && contains "${IDLE[0]}" "Working or idle of a terminal in the main checkout — Claude: \`orca terminal wait --terminal <h> --for tui-idle"'
mapfile -t SCREEN < <(grep -n -- '--screen' "$ADAPTER")
# shellcheck disable=SC2034 # read by the check below (eval)
SCREEN_GUARD="$(sed -n "$((${SCREEN[0]%%:*} - 1))p" "$ADAPTER" 2>/dev/null)"
check "a screen read only in the block of a worker that never started, only for a task typed in to a terminal (a term_… handle) (${#SCREEN[*]} lines)" \
    eval '[ "${#SCREEN[@]}" = 1 ] && [ "$SCREEN_GUARD" = "  if [ \"\$k\" = typed-in ] && [[ \"\$H\" == term_* ]]; then" ]'
mapfile -t STOP < <(grep -n -- 'worker-stop' "$ADAPTER")
check "a worker is stopped and started again only on the proof of a terminal's screen (exit 4 RETRY) (${#STOP[*]} lines)" \
    eval '[ "${#STOP[@]}" = 1 ] && contains "${STOP[0]}" "exit 4 \`RETRY\` — only a \`typed-in\` worker in a terminal"'
mapfile -t RETRIES < <(grep -n -- '--retry-of' "$ADAPTER")
check "a retry (--retry-of) only after a failed start or that proof (${#RETRIES[*]} lines)" \
    eval '[ "${#RETRIES[@]}" = 2 ] && contains "${RETRIES[0]}" "- A failed start: read \`failedStage\`" && contains "${RETRIES[1]}" "exit 4 \`RETRY\`"'
mapfile -t STARTS < <(grep -oE 'orchestration worker-start [^`]*' <<<"$ADAPTER_TEXT")
check "the adapter starts workers in 7 places: the implementer and its retry, the reviewer, the retry of one never started, two follow-ups, the hand-off (${#STARTS[*]})" \
    [ "${#STARTS[@]}" = 7 ]
for start in "${STARTS[@]}"; do
    check "the full receipt, a spec file or the task of a retry, and --keep-open unless it reuses a kept-open worker: ${start:0:110}…" \
        eval 'contains "$start" " --full --json" && { contains "$start" " --spec-file \"\$S/task-" || contains "$start" " --task <"; } && { contains "$start" " --keep-open " || contains "$start" " --terminal <"; }'
done
check "the wait reads Orca's full view of the messages" grep -qE 'orchestration check --wait [^`]* --full --json' "$ADAPTER"
for cmd in run-list task-list; do
    # shellcheck disable=SC2034 # read by the check below (eval)
    calls="$(grep -oE "orca orchestration $cmd --[^\`)]*" "$ADAPTER" || true)"
    check "every $cmd of the adapter asks for Orca's full view (--full): its short view lacks the fields the adapter reads" \
        eval '[ -n "$calls" ] && not grep -qv -- " --full " <<<"$calls"'
done
# shellcheck disable=SC2034 # read by the check below (eval)
counts="$(grep -F '.result.counts' "$ADAPTER" || true)"
check "the adapter reads .result.counts of worker-list only with --full: Orca's short view has no counts" \
    eval '[ -n "$counts" ] && not grep -qvF "only with \`--full\`" <<<"$counts"'
for want in 'orca worktree ps --agent-wait --json' 'orca reference find "https://github.com/<repo>/issues/<N>" --json' \
    'orca reference add "https://github.com/<repo>/issues/<N>" --worktree "id:<W>" --json' \
    'Only `working` works: `blocked`, `waiting`, `done` and no row do not.' 'never «not working», never «no agents»' \
    '`session_caller_not_live`' 'Never resend it and never abandon it' '`--worktree issue:<N>` would match it: never use it' \
    'Never resend it and never count it as a failed attempt.' 'Exit 1 is never a checkpoint' \
    'leaving hosts out (`hostScope.omittedHostIds` not empty: their worktrees have no rows)' \
    'silent on the hosts it covers (no `hostScope`: Orca calls its coverage unverifiable)' \
    'A timeout is a checkpoint, not a failure: wait again.' \
    '«В `<worktree>` без координатора работает агент `<h>`: остановите его или напишите, что делать»' \
    'whose `terminalState` is not `released`; a release that answers `retained` with `reason` `identity_unproven` after a restart is bookkeeping' \
    'it does not stop the task: write «worktree не привязан к issue в Orca: <err.code>» into the progress comment'; do
    check "the adapter says «$want»" grep -qF -- "$want" "$ADAPTER"
done

echo "# the adapter's blocks, run as written with a fake orca"
AD="$(cd "$T" && pwd -P)/adapter"
AA="$AD/answers"
mkdir -p "$AD/bin" "$AD/s" "$AD/no-git" "$AA"
# A fake orca answering as Orca 1.4.250 does: it logs its arguments to FAKE_CALLS and answers a command with the file
# FAKE_<KEY> — or, when that is a directory, with its files 1, 2, … in turn, the last one again — and the exit code
# FAKE_<KEY>_CODE (0 by default), after FAKE_<KEY>_ERR on stderr. Keys: PS worktree ps, FIND reference find, ADD
# reference add, START worker-start, CHECK check, TERMS terminal list, RUNS run-list, SHOW worker-show, READ terminal
# read, LIST worker-list, TASKS task-list, RM worktree rm, RELEASE worker-release. Answers of run-list, task-list and
# worker-list are written in Orca 1.4.254's full view: a call with --full gets them whole, one without it Orca's short
# view of them (short-view.jq).
cat >"$AD/bin/orca" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_CALLS"
case "$1 ${2:-}" in
    "worktree ps") key=PS ;;
    "reference find") key=FIND ;;
    "reference add") key=ADD ;;
    "orchestration worker-start") key=START ;;
    "orchestration check") key=CHECK ;;
    "terminal list") key=TERMS ;;
    "orchestration run-list") key=RUNS ;;
    "orchestration worker-show") key=SHOW ;;
    "terminal read") key=READ ;;
    "orchestration worker-list") key=LIST ;;
    "orchestration task-list") key=TASKS ;;
    "worktree rm") key=RM ;;
    "orchestration worker-release") key=RELEASE ;;
    *) printf '{"ok":false,"error":{"code":"invalid_argument","message":"not in this fake: %s"}}\n' "$1 ${2:-}"; exit 1 ;;
esac
answer="FAKE_$key" code="FAKE_${key}_CODE" err="FAKE_${key}_ERR"
src="${!answer:-}"
if [ -d "$src" ]; then
    n=$(($(cat "$src/n" 2>/dev/null || echo 0) + 1))
    echo "$n" >"$src/n"
    [ -f "$src/$n" ] || n="$(find "$src" -name '[0-9]*' -printf '%f\n' | sort -n | tail -n 1)"
    src="$src/$n"
fi
full=no
case " $* " in *" --full "*) full=yes ;; esac
if [ -n "$src" ]; then
    case "$key/$full" in
        RUNS/no | TASKS/no | LIST/no)
            # Orca's short view of the answer; one that is not JSON goes out as it is.
            if view="$(jq -c --arg key "$key" -f "${0%/*}/short-view.jq" "$src" 2>/dev/null)" && [ -n "$view" ]; then
                printf '%s\n' "$view"
            else
                cat -- "$src"
            fi ;;
        *) cat -- "$src" ;;
    esac
fi
[ -z "${!err:-}" ] || printf '%s\n' "${!err}" >&2
exit "${!code:-0}"
STUB
cp "$T/bin/short-view.jq" "$AD/bin/short-view.jq"
# A sleep that returns at once: a poll goes on without waiting, and the calls show each pause.
printf '#!/bin/sh\nprintf "sleep %%s\\n" "$*" >>"$FAKE_CALLS"\n' >"$AD/bin/sleep"
chmod +x "$AD/bin/orca" "$AD/bin/sleep"
# adapter_block <text>: the first ```bash block of the adapter holding the text, de-indented.
adapter_block() {
    awk -v want="$1" '/^ *```bash$/ { f = 1; match($0, /^ */); ind = RLENGTH; body = ""; next }
        f && /^ *```$/ { f = 0; if (index(body, want)) { printf "%s", body; exit } next }
        f { body = body substr($0, ind + 1) "\n" }' "$ADAPTER"
}
# adapter_run <dir> <block> [<variable>=<value>...]: the block run in <dir> as a Claude Code Bash call runs it (bash -c,
# no errexit), the fake orca and sleep first in PATH; OUT (stdout and stderr), CODE, CALLS (the calls of orca and sleep)
# and SAID (OUT on one line, for the names of the checks).
adapter_run() {
    local dir="$1" block="$2"
    shift 2
    : >"$AD/calls"
    CODE=0
    OUT="$(cd "$dir" && env FAKE_CALLS="$AD/calls" GIT_CEILING_DIRECTORIES="$T" PATH="$AD/bin:$PATH" "$@" bash -c "$block" 2>&1)" || CODE=$?
    CALLS="$(cat "$AD/calls")"
    SAID="$(tr '\n' ' ' <<<"$OUT")"
}
# ps_answer <file> <path>[|<agentType>:<state>[:<agentWait verdict>]]...: an answer of `orca worktree ps --agent-wait
# --json` in Orca 1.4.250's shape (ids invented): a row for every worktree Orca knows, a chat agent row per agent.
ps_answer() {
    local out="$1"
    shift
    jq -n '{id: "11111111-0000-4000-8000-000000000001", ok: true, result: {hostScope: {hostIds: ["local"], omittedHostIds: []},
        totalCount: ($ARGS.positional | length), truncated: false, worktrees: [$ARGS.positional[] | split("|") as $f | {
        path: $f[0], worktreeId: ("repo-1::" + $f[0]), repoId: "repo-1", linkedIssue: null, displayName: ($f[0] | split("/") | last),
        isMainWorktree: false, agents: [$f[1:] | to_entries[] | (.value | split(":")) as $a | {
            paneKey: "structured-agent-session-1111111\(.key)-2222-3333-4444-555555555555:aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
            parentPaneKey: "99999999-0000-4000-8000-000000000001:88888888-0000-4000-8000-000000000001", state: $a[1],
            agentType: $a[0], stateStartedAt: 1793963519267, agentWait: (if $a[2] then {verdict: $a[2]} else null end),
            mainAgent: {state: $a[1], stateStartedAt: 1793963519267}, structuredHostOwned: true, subagentObservation: "live",
            children: [], taskTitle: "Review #955 r1", displayName: "Review #955 r1"}]}]}}' --args "$@" >"$out"
}
# find_answer <file> <truncated: true or false> <path>[|archived]...: an answer of `orca reference find <issue URL> --json`
# in Orca 1.4.250's shape (ids invented): a match per path.
find_answer() {
    local out="$1" truncated="$2"
    shift 2
    jq -n --argjson t "$truncated" '{id: "11111111-0000-4000-8000-000000000002", ok: true, result: {kind: "reference_matches",
        query: "https://github.com/acme/shop/issues/955", scope: {source: "stored-metadata", includeArchived: false}, truncated: $t,
        matches: [$ARGS.positional[] | split("|") as $f | {
            reference: {provider: "github", type: "issue", number: 955, url: "https://github.com/acme/shop/issues/955",
                key: "[\"github\",\"issue\",\"github.com\",\"/acme/shop/issues/955\"]"},
            workspace: {id: ("repo-1::" + $f[0]), name: ($f[0] | split("/") | last), repo: "shop", kind: "worktree",
                archived: ($f[1] == "archived"), hostId: "local"},
            agents: [{agent: "codex", paneKey: "structured-agent-session-11111111-2222-3333-4444-555555555555:aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
                sessionId: "11111111-2222-3333-4444-555555555555", liveness: "live",
                mailbox: "orca_session_id:11111111-2222-3333-4444-555555555555", linked: false}]}]}}' --args "$@" >"$out"
}
# The main checkout of a project and its worktrees: two of issue 955 by their path, two that only look like it, one
# linked to the issue whatever its name, one archived.
AM="$AD/shop"
WT="$AD/ws"
new_project "$AM" ""
for name in agent-issue-955 agent-issue-955-2 agent-issue-9550 agent-issue-955-probe feature-x archived-955; do
    git -C "$AM" worktree add -q -b "wt-$name" "$WT/$name"
done
W955="$WT/agent-issue-955"
printf '%s\n' '{"id":"local","ok":false,"error":{"code":"runtime_unavailable","message":"Orca is not running."}}' >"$AA/down.json"
printf 'Orca is starting\n' >"$AA/not-json.txt"
printf '%s\n' '{"id":"local","ok":true,"result":{"rows":[]}}' >"$AA/no-list.json"
# A page of ps Orca cut short: the row of the worktree a block asks about is not on it.
ps_answer "$AA/ps-cut.json" "$WT/feature-x"
jq '.result.totalCount = 60 | .result.truncated = true' "$AA/ps-cut.json" >"$AA/ps-cut.tmp" && mv "$AA/ps-cut.tmp" "$AA/ps-cut.json"
# An answer of ps that leaves a host out: not cut short, but the rows of that host's worktrees are missing.
ps_answer "$AA/ps-omitted.json" "$WT/feature-x"
jq '.result.hostScope.omittedHostIds = ["build-box"]' "$AA/ps-omitted.json" >"$AA/ps-omitted.tmp" && mv "$AA/ps-omitted.tmp" "$AA/ps-omitted.json"
# An answer of ps that does not say which hosts it covers (no hostScope): Orca's CLI calls that coverage unverifiable.
ps_answer "$AA/ps-unscoped.json" "$WT/feature-x"
jq 'del(.result.hostScope)' "$AA/ps-unscoped.json" >"$AA/ps-unscoped.tmp" && mv "$AA/ps-unscoped.tmp" "$AA/ps-unscoped.json"

echo "# the adapter: the state of a worker from orca worktree ps"
STATE_BLOCK="$(adapter_block 'A="<codex or claude>"')"
check "«Agents' state» has the block of a worker's state" contains "$STATE_BLOCK" 'r="$(orca worktree ps --agent-wait --json)"'
# state <answer of ps> <agentType> <T> [<variable>=<value>...]: the block for that worker of agent-issue-955.
state() {
    local answer="$1" agent="$2" wait="$3" block
    shift 3
    block="${STATE_BLOCK/P=\"<path of W>\"/P=\"$W955\"}"
    block="${block/A=\"<codex or claude>\"/A=\"$agent\"}"
    block="${block/; T=0/; T=$wait}"
    adapter_run "$AD" "$block" FAKE_PS="$answer" "$@"
}
ps_answer "$AA/codex-working.json" "$W955|claude:done|codex:working"
state "$AA/codex-working.json" codex 0
check "a chat Codex working: «working», exit 3, one read ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$OUT" = working ] && [ "$CALLS" = "worktree ps --agent-wait --json" ]'
state "$AA/codex-working.json" claude 0
check "the implementer of the same worktree done: «not working: done», exit 0 ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "not working: done" ]'
ps_answer "$AA/codex-done.json" "$W955|codex:done|claude:working"
state "$AA/codex-done.json" codex 0
check "a chat Codex done: «not working: done», exit 0 ($CODE: $SAID)" eval '[ "$CODE" = 0 ] && [ "$OUT" = "not working: done" ]'
state "$AA/codex-done.json" claude 0
check "the implementer working: «working», exit 3 ($CODE: $SAID)" eval '[ "$CODE" = 3 ] && [ "$OUT" = working ]'
ps_answer "$AA/codex-elsewhere.json" "$W955|claude:working" "$WT/agent-issue-9550|codex:working" "$WT/agent-issue-955-2|codex:working"
state "$AA/codex-elsewhere.json" codex 0
check "no Codex row in its worktree — those working in agent-issue-9550 and agent-issue-955-2 are not it: «not working: no row», exit 0 ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "not working: no row" ]'
ps_answer "$AA/other-row.json" "$WT/feature-x|codex:working"
state "$AA/other-row.json" codex 0
check "no row of its worktree at all: «not working: no row», exit 0 ($CODE: $SAID)" eval '[ "$CODE" = 0 ] && [ "$OUT" = "not working: no row" ]'
ps_answer "$AA/parked.json" "$W955|codex:waiting:approval|claude:blocked"
state "$AA/parked.json" codex 0
check "a Codex waiting on a prompt only a human can answer: not working, with its agentWait, exit 0 ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "not working: waiting {\"verdict\":\"approval\"}" ]'
state "$AA/parked.json" claude 0
check "a Claude blocked: «not working: blocked», exit 0 ($CODE: $SAID)" eval '[ "$CODE" = 0 ] && [ "$OUT" = "not working: blocked" ]'
ps_answer "$AA/two-codex.json" "$W955|codex:done|codex:working"
state "$AA/two-codex.json" codex 0
check "an old Codex a hand-off left, done, and the new one working: «working», exit 3 ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$OUT" = working ]'
for case in "$AA/down.json|1|ps failing (exit 1, ok:false)" "$AA/down.json|0|ps answering ok:false with exit 0" \
    "$AA/not-json.txt|0|ps answering no JSON" "$AA/no-list.json|0|ps answering without worktrees" "|1|ps failing with no answer" \
    "|0|ps answering nothing with exit 0" \
    "$AA/ps-cut.json|0|a page of ps Orca cut short (truncated), without the worktree's row" \
    "$AA/ps-omitted.json|0|an answer of ps that leaves a host out (omittedHostIds), without the worktree's row" \
    "$AA/ps-unscoped.json|0|an answer of ps silent on the hosts it covers (no hostScope), without the worktree's row"; do
    IFS='|' read -r answer code name <<<"$case"
    state "$answer" codex 0 FAKE_PS_CODE="$code"
    check "$name: an error, exit 1, never «not working» ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca worktree ps failed" && not contains "$OUT" "not working"'
done
mkdir -p "$AA/poll"
cp "$AA/codex-working.json" "$AA/poll/1"
cp "$AA/codex-working.json" "$AA/poll/2"
cp "$AA/codex-done.json" "$AA/poll/3"
state "$AA/poll" codex 60
check "T=60 while Codex works: it reads again every 10 seconds until it is done — «not working: done», exit 0, three reads, two pauses ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "not working: done" ] && [ "$(grep -c "^worktree ps" <<<"$CALLS")" = 3 ] && [ "$(grep -cx "sleep 10" <<<"$CALLS")" = 2 ]'
state "$AA/codex-working.json" codex 5
check "T=5, shorter than a pause: one read and no pause — «working», exit 3 ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$OUT" = working ] && [ "$CALLS" = "worktree ps --agent-wait --json" ]'

echo "# the adapter: the issue's worktrees by Orca's link and by their path, with their agents"
ISSUE_BLOCK="$(adapter_block 'orca reference find')"
check "«The issue's worktrees» has its block" eval 'contains "$ISSUE_BLOCK" "; T=0" && contains "$ISSUE_BLOCK" "orca worktree ps --agent-wait --json"'
ISSUE_BLOCK="${ISSUE_BLOCK//<repo>/acme/shop}"
# issue_run <N> <answer of reference find> <answer of ps> <T> [<variable>=<value>...]: the block for issue <N>, run in the
# main checkout.
issue_run() {
    local number="$1" find="$2" ps="$3" wait="$4" block
    shift 4
    block="${ISSUE_BLOCK//<N>/$number}"
    block="${block/; T=0/; T=$wait}"
    adapter_run "$AM" "$block" FAKE_FIND="$find" FAKE_PS="$ps" "$@"
}
# printed: the paths of the worktrees the block printed, on one line.
printed() { { grep '^{' <<<"$OUT" || true; } | jq -r .path | paste -sd ' '; }
find_answer "$AA/find.json" false "$W955" "$WT/feature-x" "/srv/other-clone/agent-issue-955" "$WT/archived-955|archived" "$AM"
ps_answer "$AA/issue-writing.json" "$AM|claude:working" "$W955|claude:done|codex:working" "$WT/agent-issue-955-2|claude:working" \
    "$WT/agent-issue-9550|claude:working" "$WT/agent-issue-955-probe|claude:working" "$WT/archived-955|claude:working" "$WT/feature-x"
issue_run 955 "$AA/find.json" "$AA/issue-writing.json" 0
check "the issue's worktrees: linked in this clone (agent-issue-955, feature-x) and unlinked by path (agent-issue-955-2); not agent-issue-9550, agent-issue-955-probe, the archived one, another clone's or the main checkout ($CODE: $(printed))" \
    eval '[ "$(printed)" = "$W955 $WT/agent-issue-955-2 $WT/feature-x" ]'
check "a Claude working in agent-issue-955-2: «writing: 1», exit 3 — the Codex working beside a Claude done and the agents of other worktrees do not count ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$(tail -n 1 <<<"$OUT")" = "writing: 1" ] && [ "$(grep "^{" <<<"$OUT" | head -n 1 | jq -c "[.agents[] | .agent + \":\" + .state]")" = "[\"claude:done\",\"codex:working\"]" ]'
check "one search by the issue's full URL, one read of ps" \
    eval '[ "$CALLS" = "$(printf "%s\n" "reference find https://github.com/acme/shop/issues/955 --json" "worktree ps --agent-wait --json")" ]'
ps_answer "$AA/issue-idle.json" "$AM|claude:working" "$W955|claude:done|codex:working" "$WT/agent-issue-955-2|claude:waiting:approval" \
    "$WT/agent-issue-9550|claude:working" "$WT/feature-x|claude:blocked"
issue_run 955 "$AA/find.json" "$AA/issue-idle.json" 0
check "no agent but Codex working there — done, waiting and blocked do not write: «writing: 0», exit 0 ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(tail -n 1 <<<"$OUT")" = "writing: 0" ] && [ "$(printed)" = "$W955 $WT/agent-issue-955-2 $WT/feature-x" ]'
mkdir -p "$AA/issue-poll"
cp "$AA/issue-writing.json" "$AA/issue-poll/1"
cp "$AA/issue-writing.json" "$AA/issue-poll/2"
cp "$AA/issue-idle.json" "$AA/issue-poll/3"
issue_run 955 "$AA/find.json" "$AA/issue-poll" 500
check "T=500 before a takeover's salvage: one search, then ps every 15 seconds until no agent but Codex works — exit 0, three reads, two pauses ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(tail -n 1 <<<"$OUT")" = "writing: 0" ] && [ "$(grep -c "^reference find" <<<"$CALLS")" = 1 ] && [ "$(grep -c "^worktree ps" <<<"$CALLS")" = 3 ] && [ "$(grep -cx "sleep 15" <<<"$CALLS")" = 2 ]'
find_answer "$AA/find-none.json" false
issue_run 956 "$AA/find-none.json" "$AA/issue-writing.json" 0
check "an issue with no worktree, linked or by path: only «writing: 0», exit 0 ($CODE: $SAID)" eval '[ "$CODE" = 0 ] && [ "$OUT" = "writing: 0" ]'
find_answer "$AA/find-truncated.json" true "$W955"
for case in "$AA/down.json|1|reference find failing" "$AA/down.json|0|reference find answering ok:false" \
    "$AA/not-json.txt|0|reference find answering no JSON" "$AA/find-truncated.json|0|a search Orca cut short (truncated)" \
    "|0|reference find answering nothing with exit 0"; do
    IFS='|' read -r answer code name <<<"$case"
    issue_run 955 "$answer" "$AA/issue-idle.json" 0 FAKE_FIND_CODE="$code"
    check "$name: an error, exit 1, no «writing:», ps not read ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca reference find" && not contains "$OUT" "writing:" && not contains "$CALLS" "worktree ps"'
done
for case in "$AA/down.json|1|ps failing" "$AA/no-list.json|0|ps answering without worktrees" \
    "$AA/ps-cut.json|0|a page of ps Orca cut short (truncated)" "$AA/ps-omitted.json|0|an answer of ps that leaves a host out (omittedHostIds)" \
    "$AA/ps-unscoped.json|0|an answer of ps silent on the hosts it covers (no hostScope)" "|0|ps answering nothing with exit 0"; do
    IFS='|' read -r answer code name <<<"$case"
    issue_run 955 "$AA/find.json" "$answer" 0 FAKE_PS_CODE="$code"
    check "$name: an error, exit 1, no «writing:» ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca worktree ps failed" && not contains "$OUT" "writing:"'
done
adapter_run "$AD/no-git" "${ISSUE_BLOCK//<N>/955}" FAKE_FIND="$AA/find.json" FAKE_PS="$AA/issue-idle.json"
check "outside a checkout git fails: an error, exit 1, nothing asked of Orca ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: git worktree list failed" && [ -z "$CALLS" ]'

echo "# the adapter: the agent terminals of the main checkout"
LIVE_BLOCK="$(adapter_block 'orca terminal list --json')"
LIVE_BLOCK="${LIVE_BLOCK//<repo>/acme/shop}"
LIVE_BLOCK="${LIVE_BLOCK//<N>/955}"
cat >"$AA/terms.json" <<JSON
{"id":"local","ok":true,"result":{"terminals":[
 {"handle":"term_me","agentIdentity":"claude","worktreePath":"$AM","tabId":"tab-1","leafId":"leaf-1","title":"Claude Code"},
 {"handle":"term_other","agentIdentity":"claude","worktreePath":"$AM","tabId":"tab-2","leafId":"leaf-2","title":"Claude Code"},
 {"handle":"term_shell","agentIdentity":null,"worktreePath":"$AM","tabId":"tab-3","leafId":"leaf-3","title":"bash"},
 {"handle":"term_worker","agentIdentity":"claude","worktreePath":"$W955","tabId":"tab-4","leafId":"leaf-4","title":"Claude Code"}]}}
JSON
# The issue's Run, as Orca's full view has it: its coordinator is the terminal term_other of the main checkout.
jq -nc --argjson run "$(run_row run_kit "Issue acme/shop#955: Запись в кофейню" term_other 2026-11-06T09:00:00Z)" \
    '{id: "44444444-0000-4000-8000-000000000003", ok: true, result: {runs: [$run], nextCursor: null}}' >"$AA/runs.json"
adapter_run "$AM" "$LIVE_BLOCK" ORCA_TERMINAL_HANDLE=term_me FAKE_TERMS="$AA/terms.json" FAKE_RUNS="$AA/runs.json"
check "the agent terminals of the main checkout but one's own, with their pane, then the issue's Run with its coordinator_handle — term_other there is its coordinator; no worktree's terminal ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "{\"handle\":\"term_other\",\"agent\":\"claude\",\"pane\":\"tab-2:leaf-2\",\"title\":\"Claude Code\"}" "{\"id\":\"run_kit\",\"objective\":\"Issue acme/shop#955: Запись в кофейню\",\"coordinator_handle\":\"term_other\",\"created_at\":\"2026-11-06T09:00:00Z\"}")" ]'
check "the Runs in Orca's full view: run-list with --full (${CALLS//$'\n'/; })" \
    eval '[ "$(grep "run-list" <<<"$CALLS")" = "orchestration run-list --limit 100 --full --json" ]'
for case in "$AA/down.json|1|terminal list failing" "$AA/down.json|0|terminal list answering ok:false" \
    "$AA/not-json.txt|0|terminal list answering no JSON" "|0|terminal list answering nothing with exit 0"; do
    IFS='|' read -r answer code name <<<"$case"
    adapter_run "$AM" "$LIVE_BLOCK" ORCA_TERMINAL_HANDLE=term_me FAKE_TERMS="$answer" FAKE_TERMS_CODE="$code" FAKE_RUNS="$AA/runs.json"
    check "$name: an error, exit 1, before the Runs — never «no coordinator there» ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca terminal list failed" && not contains "$OUT" "run_kit" && not contains "$CALLS" "run-list"'
done
# Whether a terminal there names the issue: the command of «Live predecessor», as written, prints how many of its lines do.
NAMES_CMD="$({ grep -oE '`t="\$\(orca terminal read --terminal <h> --limit 2000 --json\)"[^`]*`' "$ADAPTER" || true; } | tr -d '`' | sed 's|<repo>|acme/shop|g; s/<N>/955/g; s/<h>/term_other/g')"
check "«Live predecessor» reads the output of a terminal there with Orca's answer checked" contains "$NAMES_CMD" '<<<"${t:-null}"'
printf '%s\n' '{"id":"local","ok":true,"result":{"terminal":{"handle":"term_other","tail":["› git switch -c agent/issue-955","Issue acme/shop#955: Запись в кофейню","Claude Code"]}}}' >"$AA/names.json"
printf '%s\n' '{"id":"local","ok":true,"result":{"terminal":{"handle":"term_other","tail":["› git switch -c agent/issue-9550","Issue acme/shop#9551: Другая","Issue acme/other#955: Чужой проект"]}}}' >"$AA/names-other.json"
printf '%s\n' '{"id":"local","ok":true,"result":{"terminal":{"handle":"term_other"}}}' >"$AA/names-no-tail.json"
for case in "names.json|0|2|its lines naming the issue (agent/issue-955 and Issue acme/shop#955:)" \
    "names-other.json|0|0|lines of #9550, #9551 and another repository's #955 only"; do
    IFS='|' read -r answer code want name <<<"$case"
    adapter_run "$AM" "$NAMES_CMD" FAKE_READ="$AA/$answer" FAKE_READ_CODE="$code"
    check "a terminal there with $name: prints $want, exit 0 ($CODE: $SAID)" eval '[ "$CODE" = 0 ] && [ "$OUT" = "$want" ] && [ "$CALLS" = "terminal read --terminal term_other --limit 2000 --json" ]'
done
for case in "down.json|1|terminal read failing" "down.json|0|terminal read answering ok:false" "|1|terminal read failing with no answer" \
    "|0|terminal read answering nothing" "not-json.txt|0|terminal read answering no JSON" "names-no-tail.json|0|terminal read answering ok true without its lines" \
    "names.json|1|the lines naming the issue, printed by a read that exits 1"; do
    IFS='|' read -r answer code name <<<"$case"
    adapter_run "$AM" "$NAMES_CMD" FAKE_READ="${answer:+$AA/$answer}" FAKE_READ_CODE="$code"
    check "$name: «ERROR», never a count — a failed read never says the terminal does not name the issue ($CODE: $SAID)" \
        eval 'contains "$OUT" "ERROR: orca terminal read failed" && not grep -qxE "[0-9]+" <<<"$OUT"'
done
# The tasks of a Run «Issue #<N>:» (whether their specs link this repository's issue), as «Live predecessor» lists them.
TASKS_CMD="$({ grep -oE '`l="\$\(orca orchestration task-list --run <run> [^`]*`' "$ADAPTER" || true; } | tr -d '`' | sed 's/<run>/run_old/g')"
check "«Live predecessor» lists the tasks of an old Run with Orca's answer checked" contains "$TASKS_CMD" '<<<"${l:-null}"'
# task_row <id> <task_title> <status> <spec> <result or nothing>: a task of `orca orchestration task-list --run <run>
# --full --json` in Orca 1.4.254's full view (ids invented).
task_row() {
    jq -nc --arg id "$1" --arg title "$2" --arg status "$3" --arg spec "$4" --arg result "$5" '{
        completed_at: (if $status == "completed" then "2026-01-01T02:00:00Z" else null end), created_at: "2026-01-01T00:00:00Z",
        created_by_pane_key: "tab-9:leaf-9", created_by_process_incarnation: "pty:4242", created_by_run_generation: 1,
        created_by_terminal_handle: "term_old", deps: "[]", display_name: null, id: $id, parent_id: null,
        result: (if $result == "" then null else $result end), run_id: "run_old", spec: $spec, status: $status, task_title: $title}'
}
SPEC_1="Implement https://github.com/acme/shop/issues/955: a reminder an hour before the visit."
SPEC_2="Fix the findings of review r1 of https://github.com/acme/shop/issues/955 (report: VERDICT: changes)."
jq -nc --argjson tasks "[$(task_row task_1 "Implement #955" completed "$SPEC_1" "done: 3 commits"),$(task_row task_2 "Fix #955 r1" dispatched "$SPEC_2" "")]" \
    '{id: "44444444-0000-4000-8000-000000000004", ok: true, result: {count: ($tasks | length), legacyReadOnly: false, runId: "run_old", tasks: $tasks}}' >"$AA/tasks.json"
jq -nc '{id: "44444444-0000-4000-8000-000000000005", ok: true, result: {count: 0, legacyReadOnly: false, runId: "run_old", tasks: []}}' >"$AA/tasks-none.json"
# tasks_read: each task the command printed as «<task_title>|<status>|<result>|<spec>», on one line.
tasks_read() { jq -rs 'map("\(.task_title)|\(.status)|\(.result)|\(.spec)") | join(";")' <<<"$OUT" 2>&1; }
adapter_run "$AM" "$TASKS_CMD" FAKE_TASKS="$AA/tasks.json"
same "0|orchestration task-list --run run_old --full --json|Implement #955|completed|done: 3 commits|$SPEC_1;Fix #955 r1|dispatched|null|$SPEC_2" \
    "$CODE|$CALLS|$(tasks_read)" "a Run's tasks in Orca's full view (--full): each with its title, status, result and spec, exit 0"
adapter_run "$AM" "${TASKS_CMD/ --full --json/ --json}" FAKE_TASKS="$AA/tasks.json"
same "0|null|completed|null|null;null|dispatched|null|null" "$CODE|$(tasks_read)" \
    "the same command without --full gets Orca's short view: each task's status, but no title, spec or result — the check above fails without it"
adapter_run "$AM" "$TASKS_CMD" FAKE_TASKS="$AA/tasks-none.json"
check "a Run without tasks: nothing printed, exit 0 ($CODE: $SAID)" eval '[ "$CODE" = 0 ] && [ -z "$OUT" ]'
for case in "down.json|1|task-list failing" "down.json|0|task-list answering ok:false" "|1|task-list failing with no answer" \
    "|0|task-list answering nothing" "not-json.txt|0|task-list answering no JSON" "tasks.json|1|the tasks, printed by a task-list that exits 1"; do
    IFS='|' read -r answer code name <<<"$case"
    adapter_run "$AM" "$TASKS_CMD" FAKE_TASKS="${answer:+$AA/$answer}" FAKE_TASKS_CODE="$code"
    check "$name: «ERROR», never an empty list of tasks ($CODE: $SAID)" contains "$OUT" "ERROR: orca orchestration task-list failed"
done

echo "# the adapter: worker-start receipts in Orca's full and short views"
H_CHAT="structworker_33333333-4444-5555-6666-777777777777" H_TERM="term_44444444-5555-6666-7777-888888888888"
# receipt <name>: a receipt of worker-start from stdin (ids invented), @W@ the worktree id, @H@ the handle of a chat
# agent, @T@ the handle of an agent in a terminal.
receipt() {
    local j
    j="$(cat)"
    j="${j//@W@/repo-1::$W955}"
    j="${j//@T@/$H_TERM}"
    printf '%s\n' "${j//@H@/$H_CHAT}" >"$AA/$1.json"
}
receipt full-ready <<'JSON'
{"id":"22222222-0000-4000-8000-000000000001","ok":true,"result":{"state":"ready","runId":"run_0a1b2c3d","taskId":"task_4e5f6a7b","dispatchId":"ctx_8c9d0e1f","stage":"input_accepted","turnStart":"observed",
 "setup":{"requested":"not_applicable","effective":"not_applicable","source":"existing_worktree","hookFound":false,"startupPolicy":"start-immediately","state":"not_applicable"},
 "launch":{"requested":{"agent":"codex","model":null,"effort":null},"effective":{"agent":"codex","model":null,"effort":null}},
 "mode":{"mode":"structured","preferred":"structured","reason":"user_default","detail":"Started a structured chat session worker, the default for new agent tabs in your settings."},
 "timeoutMs":60000,
 "effects":[{"kind":"worktree","action":"reused","id":"@W@"},{"kind":"setup","action":"not_applicable","state":"not_applicable"},{"kind":"terminal","role":"agent","action":"created","id":"@H@","surface":"background"},{"kind":"dispatch_input","role":"agent","id":"@H@","state":"accepted"}],
 "residualResources":[],"next":"Orca wakes you when workers report; end your turn when you're done.","run":{"id":"run_0a1b2c3d","objective":"Issue acme/shop#955: Запись в кофейню","created":false},"mutation":{"requestId":"req_5a6b7c8d","replayed":false},"keptOpen":true}}
JSON
receipt short-ready <<'JSON'
{"ok":true,"result":{"dispatchId":"ctx_8c9d0e1f","taskId":"task_4e5f6a7b","runId":"run_0a1b2c3d","state":"ready","agent":"codex","mode":"structured","terminal":"@H@","workspace":"@W@","keptOpen":true,"next":"Orca wakes you when workers report; end your turn when you're done."}}
JSON
receipt full-unobserved <<'JSON'
{"id":"22222222-0000-4000-8000-000000000003","ok":true,"result":{"state":"outcome_unknown","runId":"run_0a1b2c3d","taskId":"task_4e5f6a7b","dispatchId":"ctx_8c9d0e1f","stage":"dispatch_input","turnStart":"unobserved",
 "mode":{"mode":"structured","preferred":"structured","reason":"user_default"},
 "effects":[{"kind":"worktree","action":"reused","id":"@W@"},{"kind":"terminal","role":"agent","action":"created","id":"@H@","surface":"background"},{"kind":"dispatch_input","role":"agent","id":"@H@","state":"accepted"}],
 "residualResources":[],"keptOpen":true}}
JSON
receipt full-stage-unobserved <<'JSON'
{"id":"22222222-0000-4000-8000-000000000004","ok":true,"result":{"state":"outcome_unknown","runId":"run_0a1b2c3d","taskId":"task_4e5f6a7b","dispatchId":"ctx_8c9d0e1f","stage":"turn_start_unobserved",
 "effects":[{"kind":"worktree","action":"reused","id":"@W@"},{"kind":"terminal","role":"agent","action":"created","id":"@H@","surface":"background"}],"residualResources":[],"keptOpen":true}}
JSON
receipt short-unobserved <<'JSON'
{"ok":true,"result":{"dispatchId":"ctx_8c9d0e1f","taskId":"task_4e5f6a7b","runId":"run_0a1b2c3d","state":"outcome_unknown","agent":"claude","mode":"structured","terminal":"@H@","workspace":"@W@","keptOpen":true,"next":"Task typed in but the worker hasn't been seen starting; don't resend or abandon it. End your turn; Orca wakes you when it reports. If nothing arrives, run orca orchestration worker-show --dispatch ctx_8c9d0e1f."}}
JSON
receipt full-failed <<'JSON'
{"id":"22222222-0000-4000-8000-000000000006","ok":true,"result":{"state":"failed","runId":"run_0a1b2c3d","taskId":"task_4e5f6a7b","dispatchId":"ctx_8c9d0e1f","stage":"agent_readiness","failedStage":"agent_readiness","lastError":"agent-update-prompt",
 "setup":{"requested":"run","effective":"run","source":"new_worktree","hookFound":true,"startupPolicy":"start-immediately","state":"succeeded"},
 "effects":[{"kind":"worktree","action":"created","id":"@W@"},{"kind":"setup","action":"ran","state":"succeeded"},{"kind":"terminal","role":"agent","action":"created","id":"@H@","surface":"background"}],
 "residualResources":[{"kind":"terminal","id":"@H@"}],"recovery":["orca orchestration worker-release --dispatch ctx_8c9d0e1f --json"]}}
JSON
receipt rejected <<'JSON'
{"id":"22222222-0000-4000-8000-000000000007","ok":false,"error":{"code":"invalid_argument","message":"Creation flags (--name, --repo, --base-branch, --display-name, --comment, --setup) are rejected for current/existing worktrees.","data":{"nextSteps":["Drop the creation flags for --worktree id:<W>."]}}}
JSON
receipt timeout <<'JSON'
{"id":"22222222-0000-4000-8000-000000000008","ok":false,"error":{"code":"runtime_timeout","message":"Orca did not answer in time; the start may have happened.","data":{"nextSteps":["Repeat with --retry-request req_5a6b7c8d."]}}}
JSON
# not_kept_open in the JSON of an answer: Orca 1.4.250 prints it on stderr only (below), but an answer that names it is
# read the same way, never as a refusal.
receipt not-kept-open-json <<'JSON'
{"id":"22222222-0000-4000-8000-000000000009","ok":false,"error":{"code":"not_kept_open","message":"ctx_8c9d0e1f started but was not kept open (released). Run orca orchestration worker-keep-open --dispatch ctx_8c9d0e1f."}}
JSON
receipt short-follow-up <<'JSON'
{"ok":true,"result":{"followUpOf":"ctx_8c9d0e1f","dispatchId":"ctx_2b3c4d5e","taskId":"task_6f7a8b9c","runId":"run_0a1b2c3d","state":"ready","agent":"codex","terminal":"@H@","workspace":"@W@","keptOpen":true,"queued":true,"next":"Orca wakes you when workers report; end your turn when you're done."}}
JSON
printf 'Orca crashed\n' >"$AA/garbage.json"
# A start --keep-open did not keep open, as Orca 1.4.250 reports it (its worker-start handler): the receipt of the start
# itself, without keptOpen, exit 1, and the line «error: not_kept_open: …» on stderr only. A turn not seen starting that
# was not kept open either answers the same way, its exit 1 for both.
jq -c 'del(.result.keptOpen)' "$AA/full-ready.json" >"$AA/not-kept-open.json"
jq -c 'del(.result.keptOpen)' "$AA/short-ready.json" >"$AA/short-not-kept-open.json"
jq -c 'del(.result.keptOpen)' "$AA/full-unobserved.json" >"$AA/unobserved-not-kept-open.json"
NOT_KEPT="error: not_kept_open: ctx_8c9d0e1f started but was not kept open (released). Run orca orchestration worker-keep-open --dispatch ctx_8c9d0e1f."
# A start whose outcome Orca does not know, other than a turn it did not see start (start_outcome_unknown in Orca's short
# view): the full view names another stage and no turnStart, the short one answers ok:false.
receipt full-outcome-unknown <<'JSON'
{"id":"22222222-0000-4000-8000-000000000010","ok":true,"result":{"state":"outcome_unknown","runId":"run_0a1b2c3d","taskId":"task_4e5f6a7b","dispatchId":"ctx_8c9d0e1f","stage":"agent_launch","failedStage":"agent_launch","lastError":"The agent did not answer in time.",
 "mode":{"mode":"terminal","preferred":"terminal","reason":"user_default"},
 "effects":[{"kind":"worktree","action":"reused","id":"@W@"},{"kind":"terminal","role":"agent","action":"created","id":"@T@","surface":"background"}],"residualResources":[{"kind":"terminal","id":"@T@"}]}}
JSON
receipt short-outcome-unknown <<'JSON'
{"ok":false,"result":{"dispatchId":"ctx_8c9d0e1f","taskId":"task_4e5f6a7b","runId":"run_0a1b2c3d","state":"outcome_unknown","agent":"codex","mode":"terminal","terminal":"@T@","workspace":"@W@","failedStage":"agent_launch","lastError":"The agent did not answer in time.","next":"Run orca orchestration worker-show --dispatch ctx_8c9d0e1f."}}
JSON
# fill <block>: the placeholders of a start block, for issue 955, round 1.
fill() {
    local b="${1//<N>/955}"
    b="${b//<base>/master}"
    b="${b//<k+1>/2}"
    b="${b//<k>/1}"
    b="${b//<W>/repo-1::$W955}"
    b="${b//<H1>/$H_CHAT}"
    b="${b//<H2>/$H_CHAT}"
    printf '%s' "${b//<receipt>/handoff-1}"
}
# start_run <block> <receipt> <exit code> [<stderr>]: the start block with that receipt of the fake, that line on its
# stderr; PROJ is the projection it printed.
start_run() {
    adapter_run "$AD" "$1" S="$AD/s" FAKE_START="$AA/$2.json" FAKE_START_CODE="$3" FAKE_START_ERR="${4:-}"
    PROJ="$({ grep '^{' <<<"$OUT" || true; } | tail -n 1)"
}
JQ_BLOCK="$(adapter_block 'cat > "$S/start.jq"')"
check "step 3 writes the projection of every receipt once, into S/start.jq" contains "$JQ_BLOCK" "<<'JQ'"
adapter_run "$AD" "$JQ_BLOCK" S="$AD/s"
check "the projection written, a jq program that runs — an empty receipt is «unknown», never «rejected» ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -nc --argjson e 1 -f "$AD/s/start.jq" </dev/null | jq -r .start)" = unknown ]'
IMPL_BLOCK="$(fill "$(adapter_block '--task-title "Implement #<N>"')")"
start_run "$IMPL_BLOCK" full-ready 0
check "the implementer's start as written: its task from a file, kept open, the full view, the receipt in S ($CODE: $CALLS)" \
    eval '[ "$CALLS" = "orchestration worker-start --spec-file $AD/s/task-implement.md --task-title Implement #955 --worktree new-top-level --base-branch origin/master --name agent-issue-955 --agent claude --setup run --keep-open --timeout-ms 300000 --full --json" ] && [ -s "$AD/s/w1.json" ]'
same "worker-start-exit=0|started|repo-1::$W955|$H_CHAT|true|structured|observed" \
    "$(grep -m 1 '^worker-start-exit=' <<<"$OUT")|$(jq -r '[.start, .W, .H, .keptOpen, .mode, .turnStart] | map(tostring) | join("|")' <<<"$PROJ")" \
    "a full receipt, ready: «started», W and H from its effects, kept open, a chat"
start_run "$IMPL_BLOCK" short-ready 0
same "started|repo-1::$W955|$H_CHAT|structured" "$(jq -r '[.start, .W, .H, .mode] | join("|")' <<<"$PROJ")" \
    "a short receipt, ready: «started», W and H from workspace and terminal"
for case in "full-unobserved|1|a full receipt of a turn not seen starting (turnStart unobserved), exit 1" \
    "full-stage-unobserved|1|a full receipt at the stage turn_start_unobserved, exit 1" \
    "short-unobserved|0|a short receipt of a turn not seen starting, exit 0"; do
    IFS='|' read -r name code what <<<"$case"
    start_run "$IMPL_BLOCK" "$name" "$code"
    same "typed-in|repo-1::$W955|$H_CHAT" "$(jq -r '[.start, .W, .H] | join("|")' <<<"$PROJ")" \
        "$what: «typed-in» — wait, never resend — and not a failed start"
done
start_run "$IMPL_BLOCK" unobserved-not-kept-open 1 "$NOT_KEPT"
same "typed-in|null" "$(jq -r '[.start, .keptOpen] | map(tostring) | join("|")' <<<"$PROJ")" \
    "a turn not seen starting that --keep-open did not keep open either: «typed-in», keptOpen null"
for case in "full-outcome-unknown|a full receipt of a start whose outcome Orca does not know (another stage, no turnStart)" \
    "short-outcome-unknown|a short receipt of a start whose outcome Orca does not know (ok:false)"; do
    IFS='|' read -r name what <<<"$case"
    start_run "$IMPL_BLOCK" "$name" 1
    same "unknown|repo-1::$W955|$H_TERM" "$(jq -r '[.start, .W, .H] | join("|")' <<<"$PROJ")" \
        "$what: «unknown» — never «typed-in», never «rejected»"
done
start_run "$IMPL_BLOCK" full-failed 1
same "failed|agent_readiness|succeeded|repo-1::$W955" "$(jq -r '[.start, .failedStage, .setup, .W] | join("|")' <<<"$PROJ")" \
    "a failed start: «failed» with its failedStage, its setup and W0"
for case in "rejected|rejected|invalid_argument" "timeout|timeout|runtime_timeout" "not-kept-open-json|not-kept-open|not_kept_open"; do
    IFS='|' read -r name want code <<<"$case"
    start_run "$IMPL_BLOCK" "$name" 1
    same "$want|$code|false" "$(jq -r '[.start, .err.code, .ok] | map(tostring) | join("|")' <<<"$PROJ")" "ok:false with $code: «$want»"
done
for name in not-kept-open short-not-kept-open; do
    start_run "$IMPL_BLOCK" "$name" 1 "$NOT_KEPT"
    same "worker-start-exit=1|not-kept-open|repo-1::$W955|$H_CHAT|null" \
        "$(grep -m 1 '^worker-start-exit=' <<<"$OUT")|$(jq -r '[.start, .W, .H, .keptOpen] | map(tostring) | join("|")' <<<"$PROJ")" \
        "$name: ready, without keptOpen, exit 1 — Orca's not_kept_open is on stderr only: «not-kept-open» with W and H, never «unknown» or «rejected»"
    check "$name: Orca's line that names what to run stays in the output of the start ($SAID)" contains "$OUT" "$NOT_KEPT"
done
start_run "$IMPL_BLOCK" full-ready 1
same unknown "$(jq -r .start <<<"$PROJ")" "a ready receipt that says it was kept open, with a non-zero exit: «unknown», never «started»"
start_run "$IMPL_BLOCK" garbage 1
check "a receipt that is not JSON: no projection and a non-zero exit, never «started» ($CODE: $SAID)" \
    eval '[ "$CODE" != 0 ] && [ -z "$PROJ" ] && contains "$OUT" "worker-start-exit=1"'
: >"$AA/empty.json"
start_run "$IMPL_BLOCK" empty 1
same "worker-start-exit=1|unknown" "$(grep -m 1 '^worker-start-exit=' <<<"$OUT")|$(jq -r .start <<<"$PROJ")" \
    "orca printing no receipt at all: «unknown» — the start may have happened — never «rejected», never a new start"
REVIEW_BLOCK="$(fill "$(adapter_block '--task-title "Review #<N> r<k>"')")"
start_run "$REVIEW_BLOCK" full-ready 0
check "the reviewer's start as written: Codex in W, its task from a file, kept open, the full view; «started» ($CODE: $CALLS)" \
    eval '[ "$CALLS" = "orchestration worker-start --spec-file $AD/s/task-review-r1.md --task-title Review #955 r1 --worktree id:repo-1::$W955 --agent codex --keep-open --full --json" ] && [ "$(jq -r .start <<<"$PROJ")" = started ] && [ -s "$AD/s/r1.json" ]'
FOLLOW_BLOCK="$(fill "$(adapter_block '--task-title "Fix #<N> r<k>"')")"
start_run "$FOLLOW_BLOCK" short-follow-up 0
check "the follow-ups as written: the same agent by --terminal in W, no --keep-open (it stays kept open), both «started», the re-review queued ($CODE: $SAID)" \
    eval '[ "$(grep -cF -- "--terminal $H_CHAT --worktree id:repo-1::$W955 --full --json" <<<"$CALLS")" = 2 ] && not contains "$CALLS" "--keep-open" && [ "$(grep "^{" <<<"$OUT" | jq -r "[.start, .queued] | map(tostring) | join(\" \")" | paste -sd ,)" = "started true,started true" ]'
HANDOFF_BLOCK="$(fill "$(adapter_block '(new terminal)')")"
start_run "$HANDOFF_BLOCK" full-ready 0
check "the hand-off as written: a new Claude in W, its task from a file, kept open; «started» ($CODE: $CALLS)" \
    eval '[ "$CALLS" = "orchestration worker-start --spec-file $AD/s/task-handoff-r1.md --task-title Fix #955 r1 (new terminal) --worktree id:repo-1::$W955 --agent claude --keep-open --full --json" ] && [ "$(jq -r .start <<<"$PROJ")" = started ] && [ -s "$AD/s/handoff-1.json" ]'
LINK_BLOCK="$(fill "$(adapter_block 'orca reference add')")"
LINK_BLOCK="${LINK_BLOCK//<repo>/acme/shop}"
cat >"$AA/add.json" <<JSON
{"id":"local","ok":true,"result":{"worktree":{"id":"repo-1::$W955","path":"$W955","isMainWorktree":false,"displayName":"agent-issue-955","linkedIssue":955,"linkedItems":[{"provider":"github","type":"issue","number":955,"url":"https://github.com/acme/shop/issues/955"}],"isArchived":false,"kind":"worktree","name":"agent-issue-955","repo":"shop"},"references":[{"provider":"github","type":"issue","number":955,"url":"https://github.com/acme/shop/issues/955","key":"[\"github\",\"issue\",\"github.com\",\"/acme/shop/issues/955\"]","selected":true}],"changes":[{"key":"[\"github\",\"issue\",\"github.com\",\"/acme/shop/issues/955\"]","operation":"add","changed":true}]}}
JSON
adapter_run "$AD" "$LINK_BLOCK" FAKE_ADD="$AA/add.json"
check "the implementer's worktree linked to the issue: its full URL, the worktree W, «ok» true ($CODE: $SAID)" \
    eval '[ "$CALLS" = "reference add https://github.com/acme/shop/issues/955 --worktree id:repo-1::$W955 --json" ] && [ "$OUT" = "{\"ok\":true,\"exit\":0,\"err\":null}" ]'
adapter_run "$AD" "$LINK_BLOCK" FAKE_ADD="$AA/down.json" FAKE_ADD_CODE=1
check "a link that fails shows «ok» false and the error ($CODE: $SAID)" \
    eval '[ "$(jq -r "[.ok, .exit, .err.code] | map(tostring) | join(\" \")" <<<"$OUT")" = "false 1 runtime_unavailable" ]'
for code in 1 0; do
    adapter_run "$AD" "$LINK_BLOCK" FAKE_ADD="" FAKE_ADD_CODE="$code"
    check "a link whose orca call gives no answer (exit $code): «ERROR … no answer», never silence ($CODE: $SAID)" \
        [ "$(grep -v '^jq: ' <<<"$OUT")" = "ERROR: orca reference add gave no answer (exit $code)" ]
done

echo "# the adapter: a worker that never started — a task Orca took in is never sent twice"
receipt terminal-unobserved <<'JSON'
{"id":"22222222-0000-4000-8000-000000000012","ok":true,"result":{"state":"outcome_unknown","runId":"run_0a1b2c3d","taskId":"task_4e5f6a7b","dispatchId":"ctx_8c9d0e1f","stage":"turn_start_unobserved","turnStart":"unobserved",
 "mode":{"mode":"terminal","preferred":"terminal","reason":"user_default","detail":"Started @T@, the default for new agent tabs in your settings."},
 "effects":[{"kind":"worktree","action":"reused","id":"@W@"},{"kind":"terminal","role":"agent","action":"created","id":"@T@","surface":"background"},{"kind":"dispatch_input","role":"agent","id":"@T@","state":"accepted"}],
 "residualResources":[],"keptOpen":true}}
JSON
receipt chat-follow-up-unobserved <<'JSON'
{"ok":true,"result":{"followUpOf":"ctx_8c9d0e1f","dispatchId":"ctx_2b3c4d5e","taskId":"task_6f7a8b9c","runId":"run_0a1b2c3d","state":"outcome_unknown","agent":"codex","mode":"terminal","modeDetail":"--terminal names the chat orca_session_id:55555555-0000-4000-8000-000000000001; its task goes to that chat and no agent is launched.","terminal":"@H@","workspace":"@W@","keptOpen":true,"next":"Task typed in but the worker hasn't been seen starting; don't resend or abandon it."}}
JSON
# The same starts not kept open, in a terminal: one Orca saw start, one typed in.
sed "s/$H_CHAT/$H_TERM/g" "$AA/not-kept-open.json" >"$AA/not-kept-open-terminal.json"
jq -c 'del(.result.keptOpen)' "$AA/terminal-unobserved.json" >"$AA/terminal-unobserved-not-kept-open.json"
# Orca's own view of a dispatch, `worker-show --json` without --full (its fields as the CLI's agent view prints them).
cat >"$AA/show.json" <<'JSON'
{"ok":true,"result":{"dispatchId":"ctx_8c9d0e1f","taskId":"task_4e5f6a7b","runId":"run_0a1b2c3d","state":"start_unknown","stage":"turn_start_unobserved","liveness":"unverifiable","terminal":"structworker_33333333-4444-5555-6666-777777777777","terminalState":"retained","next":"orca orchestration worker-read --dispatch ctx_8c9d0e1f"}}
JSON
# Rendered screens (source screen) of a worker in a terminal: the task pasted and never submitted, and one at work.
cat >"$AA/screen-pasted.json" <<JSON
{"id":"local","ok":true,"result":{"terminal":{"handle":"$H_TERM","status":"running","source":"screen","tail":["OpenAI Codex","","› [Pasted Content 2048 chars]","","  tab to queue message                     100% context left"]}}}
JSON
cat >"$AA/screen-working.json" <<JSON
{"id":"local","ok":true,"result":{"terminal":{"handle":"$H_TERM","status":"running","source":"screen","tail":["• Working (14s)","","› [Pasted Content 2048 chars]","  tab to queue message"]}}}
JSON
NEVER_BLOCK="$(adapter_block 'RETRY: the task sits unsubmitted')"
check "«A worker that never started» has its block" contains "$NEVER_BLOCK" 'j="$(jq -nc --argjson e 0 -f "$S/start.jq" "$R")"'
# never_run <receipt> <agentType> <answer of ps> [<variable>=<value>...]: the block on that receipt, copied into S; the
# screen the fake shows is one of a task pasted and never submitted unless FAKE_READ says otherwise.
never_run() {
    local receipt="$1" agent="$2" ps="$3" block
    shift 3
    cp "$AA/$receipt.json" "$AD/s/$receipt.json"
    block="${NEVER_BLOCK//<receipt>/$receipt}"
    block="${block/A=\"<codex or claude>\"/A=\"$agent\"}"
    adapter_run "$AD" "$block" S="$AD/s" FAKE_PS="$ps" FAKE_SHOW="$AA/show.json" FAKE_READ="$AA/screen-pasted.json" "$@"
}
# resent: the block started or stopped a worker itself.
resent() { grep -qE '^orchestration worker-(start|stop)' <<<"$CALLS"; }
never_run full-ready codex "$AA/codex-done.json"
check "a receipt that saw the turn start: exit 0 WAIT, nothing asked of Orca ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "WAIT: Orca saw its turn start" ] && [ -z "$CALLS" ]'
never_run full-unobserved codex "$AA/codex-working.json"
check "typed in, then working: exit 0 WAIT — it started late; one read of ps ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "WAIT: it works now" ] && [ "$CALLS" = "worktree ps --agent-wait --json" ]'
for case in "full-unobserved|codex|codex-done|not working: done" "full-unobserved|codex|parked|not working: waiting {\"verdict\":\"approval\"}" \
    "full-unobserved|claude|parked|not working: blocked" "full-unobserved|codex|other-row|not working: no row" \
    "short-unobserved|codex|codex-done|not working: done"; do
    IFS='|' read -r name agent ps state <<<"$case"
    never_run "$name" "$agent" "$AA/$ps.json"
    check "typed in ($name), then «$state» after the timeout: exit 3 RECOVER — worker-show of the dispatch, no screen, never a second start ($CODE: $SAID)" \
        eval '[ "$CODE" = 3 ] && [ "$(tail -n 1 <<<"$OUT")" = "RECOVER: Orca took the task and has not seen it start ($state): never resend it" ] && grep -qx "orchestration worker-show --dispatch ctx_8c9d0e1f --json" <<<"$CALLS" && not grep -q "^terminal read" <<<"$CALLS" && not resent'
done
for receipt in not-kept-open not-kept-open-terminal; do
    never_run "$receipt" codex "$AA/codex-done.json"
    check "$receipt: ready, only not kept open — Orca saw its turn start: exit 0 WAIT, nothing asked of Orca, no screen even of a terminal ($CODE: $SAID)" \
        eval '[ "$CODE" = 0 ] && [ "$OUT" = "WAIT: Orca saw its turn start" ] && [ -z "$CALLS" ]'
done
never_run not-kept-open-json codex "$AA/codex-done.json"
check "an answer naming not_kept_open in its JSON, the error alone: exit 3 RECOVER with the message naming the dispatch, never a second start ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && contains "$OUT" "ctx_8c9d0e1f started but was not kept open (released)" && not contains "$CALLS" "worker-show" && not resent'
never_run unobserved-not-kept-open codex "$AA/codex-done.json"
check "typed in and not kept open either, then done: exit 3 RECOVER, worker-show of the dispatch, never a second start ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && grep -qx "orchestration worker-show --dispatch ctx_8c9d0e1f --json" <<<"$CALLS" && not resent'
never_run full-outcome-unknown codex "$AA/codex-done.json"
check "a start whose outcome Orca does not know, in a terminal whose screen shows the task pasted: no screen read, exit 3 RECOVER — the screen is a proof only for a task typed in ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && grep -qx "orchestration worker-show --dispatch ctx_8c9d0e1f --json" <<<"$CALLS" && not grep -q "^terminal read" <<<"$CALLS" && not resent'
never_run chat-follow-up-unobserved codex "$AA/codex-done.json"
check "a chat's follow-up whose receipt says mode terminal (--terminal names the chat): no screen read, exit 3 RECOVER ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && grep -qx "orchestration worker-show --dispatch ctx_2b3c4d5e --json" <<<"$CALLS" && not grep -q "^terminal read" <<<"$CALLS" && not resent'
for case in "terminal-unobserved|other-row" "terminal-unobserved|codex-done" "terminal-unobserved-not-kept-open|codex-done"; do
    IFS='|' read -r receipt ps <<<"$case"
    never_run "$receipt" codex "$AA/$ps.json"
    check "a worker in a terminal, typed in ($receipt), $ps in ps, its screen showing the task pasted and never submitted: exit 4 RETRY — the block itself starts and stops nothing ($CODE: $SAID)" \
        eval '[ "$CODE" = 4 ] && [ "$OUT" = "RETRY: the task sits unsubmitted in the input of $H_TERM" ] && grep -qx "terminal read --terminal $H_TERM --screen --json" <<<"$CALLS" && not resent'
done
never_run terminal-unobserved codex "$AA/codex-done.json" FAKE_READ="$AA/screen-working.json"
check "a worker in a terminal whose screen shows it work: no proof, exit 3 RECOVER, never a second start ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && contains "$CALLS" "terminal read" && not resent'
never_run terminal-unobserved codex "$AA/codex-working.json"
check "a worker in a terminal working in ps: exit 0 WAIT, its screen not read ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "WAIT: it works now" ] && not contains "$CALLS" "terminal read"'
for case in "down|1|ps failing" "ps-omitted|0|an answer of ps that leaves a host out" "ps-cut|0|a page of ps Orca cut short" \
    "ps-unscoped|0|an answer of ps silent on the hosts it covers" "|0|ps answering nothing with exit 0"; do
    IFS='|' read -r ps code name <<<"$case"
    never_run full-unobserved codex "${ps:+$AA/$ps.json}" FAKE_PS_CODE="$code"
    check "$name: exit 1, an error — no RECOVER, no worker-show, never a second start ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca worktree ps failed or incomplete" && not contains "$CALLS" "worker-show" && not resent'
done
never_run garbage codex "$AA/codex-done.json"
check "a receipt that is not JSON: exit 1, nothing asked of Orca ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && [ -z "$CALLS" ]'
# Orca's answers about a worker that vanished: its terminal gone (as Orca's CLI names a stale terminal) and its dispatch
# unknown to Orca — RECOVER naming it, never RETRY; a terminal read that is no rendered screen proves nothing.
printf '%s\n' '{"id":"local","ok":false,"error":{"code":"terminal_handle_stale","message":"The terminal handle is stale."}}' >"$AA/read-gone.json"
jq -c '.result.terminal.source = "screen-unavailable"' "$AA/screen-pasted.json" >"$AA/screen-unavailable.json"
printf '%s\n' '{"ok":false,"error":{"code":"dispatch_not_found","message":"Worker Dispatch ctx_8c9d0e1f was not found."}}' >"$AA/show-gone.json"
never_run terminal-unobserved codex "$AA/other-row.json" FAKE_READ="$AA/read-gone.json" FAKE_READ_CODE=1
check "a worker in a terminal Orca reports gone (terminal_handle_stale): exit 3 RECOVER naming it, Orca's view of the dispatch, never RETRY ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$(tail -n 1 <<<"$OUT")" = "RECOVER: Orca took the task and has not seen it start (not working: no row; its terminal: gone (terminal_handle_stale)): never resend it" ] && grep -qx "orchestration worker-show --dispatch ctx_8c9d0e1f --json" <<<"$CALLS" && contains "$OUT" "\"state\":\"start_unknown\"" && not resent'
never_run terminal-unobserved codex "$AA/codex-done.json" FAKE_READ="$AA/screen-unavailable.json"
check "a terminal read that is no rendered screen (screen-unavailable), the task pasted in its tail: no proof — exit 3 RECOVER, never RETRY ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && contains "$(tail -n 1 <<<"$OUT")" "; its terminal: screen-unavailable)" && not resent'
never_run full-unobserved codex "$AA/codex-done.json" FAKE_SHOW="$AA/show-gone.json" FAKE_SHOW_CODE=1
check "a dispatch Orca does not know (dispatch_not_found): exit 3 RECOVER with Orca's answer, never a second start ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && contains "$OUT" "{\"gone\":\"dispatch_not_found\"" && not resent'
# Failures of the screen read and of worker-show: exit 1 with Orca's answer — never a proof for RETRY, never a RECOVER.
printf '%s\n' "{\"id\":\"local\",\"ok\":true,\"result\":{\"terminal\":{\"handle\":\"$H_TERM\",\"status\":\"running\",\"source\":\"screen\"}}}" >"$AA/read-no-tail.json"
printf '%s\n' '{"ok":true,"result":{"dispatchId":"ctx_8c9d0e1f","taskId":"task_4e5f6a7b"}}' >"$AA/show-no-state.json"
for case in "screen-pasted.json|1|the screen of the task pasted, printed by a terminal read that exits 1" \
    "down.json|1|terminal read failing (exit 1, ok:false)" "down.json|0|terminal read answering ok:false with exit 0" \
    "|1|terminal read failing with no answer" "|0|terminal read answering nothing with exit 0" \
    "not-json.txt|0|terminal read answering no JSON" "read-no-tail.json|0|terminal read answering ok true without the screen's lines"; do
    IFS='|' read -r answer code name <<<"$case"
    never_run terminal-unobserved codex "$AA/codex-done.json" FAKE_READ="${answer:+$AA/$answer}" FAKE_READ_CODE="$code"
    check "$name: exit 1, an error — never RETRY, no RECOVER, no worker-show ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca terminal read failed or incomplete" && not contains "$OUT" "RETRY:" && not contains "$OUT" "RECOVER:" && not contains "$CALLS" "worker-show" && not resent'
done
for case in "show.json|1|Orca's view of the dispatch, printed by a worker-show that exits 1" \
    "down.json|1|worker-show failing (exit 1, ok:false)" "down.json|0|worker-show answering ok:false with exit 0" \
    "|1|worker-show failing with no answer" "|0|worker-show answering nothing with exit 0" \
    "not-json.txt|0|worker-show answering no JSON" "show-no-state.json|0|worker-show answering ok true without the worker's state"; do
    IFS='|' read -r answer code name <<<"$case"
    never_run full-unobserved codex "$AA/codex-done.json" FAKE_SHOW="${answer:+$AA/$answer}" FAKE_SHOW_CODE="$code"
    check "$name: exit 1, an error — no RECOVER, never a second start ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca orchestration worker-show failed or incomplete" && not contains "$OUT" "RECOVER:" && not resent'
done

echo "# the adapter: the clean-up releases the workers, counts the reclaimable ones and removes the worktree"
RELEASE_CMD="$({ grep -F 'x="$(orca orchestration worker-release --dispatch <latest implementer dispatch> --json)"' "$ADAPTER" || true; } | sed 's/<latest implementer dispatch>/ctx_8c9d0e1f/')"
check "the clean-up releases a worker with Orca's answer checked" contains "$RELEASE_CMD" '<<<"${x:-null}" || echo "ERROR: orca orchestration worker-release failed'
printf '%s\n' '{"id":"local","ok":true,"result":{"dispatchId":"ctx_8c9d0e1f","state":"released"}}' >"$AA/release.json"
adapter_run "$AD" "$RELEASE_CMD" FAKE_RELEASE="$AA/release.json"
check "a worker released: Orca's answer, «ok» true, exit 0 ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "{\"ok\":true,\"r\":{\"dispatchId\":\"ctx_8c9d0e1f\",\"state\":\"released\"}}" ] && [ "$CALLS" = "orchestration worker-release --dispatch ctx_8c9d0e1f --json" ]'
for case in "down.json|1|a release that fails (exit 1, ok:false)" "|1|a release with no answer, exit 1" "|0|a release with no answer, exit 0" \
    "not-json.txt|0|a release answering no JSON" "release.json|1|a release printed by a call that exits 1"; do
    IFS='|' read -r answer code name <<<"$case"
    adapter_run "$AD" "$RELEASE_CMD" FAKE_RELEASE="${answer:+$AA/$answer}" FAKE_RELEASE_CODE="$code"
    check "$name: «ERROR», never silence or a release taken for done ($CODE: $SAID)" \
        eval 'contains "$OUT" "ERROR: orca orchestration worker-release failed" && not grep -q "^{\"ok\":true" <<<"$OUT"'
done
COUNT_CMD="$(grep -F -- '--terminal-state reclaimable' "$ADAPTER" | sed 's/<run id>/run_0a1b2c3d/')"
check "the clean-up counts the reclaimable workers of the Run" contains "$COUNT_CMD" "orca orchestration worker-list --run run_0a1b2c3d --terminal-state reclaimable --json"
# list_answer <file> <n>: an answer of `orca orchestration worker-list --run <run> --terminal-state reclaimable --full
# --json` in Orca 1.4.254's full view (ids invented): <n> workers whose terminal is reclaimable, and their counts.
list_answer() {
    jq -nc --argjson n "$2" --arg w "repo-1::$W955" '{id: "55555555-0000-4000-8000-000000000001", ok: true, result: {
        counts: (if $n > 0 then {reclaimable: $n} else {} end), page: {limit: 100, total: $n, hasMore: false, nextCursor: null},
        scope: {run: "run_0a1b2c3d", source: "flag"}, workers: [range($n) | {
            agentTerminalHandle: "structworker_6666666\(.)-7777-8888-9999-000000000000", dispatchId: "ctx_7d8e9f0\(.)",
            dispatchStatus: "completed", projection: {liveness: {verdict: "exited"}, host: {id: "local"}, workspace: {id: $w}},
            resource: {worktreeId: $w, ownershipState: "owned", releaseState: "not_requested"}, runId: "run_0a1b2c3d",
            taskId: "task_5f6a7b8\(.)", terminalState: "reclaimable", workerState: "completed"}]}}' >"$1"
}
list_answer "$AA/list-0.json" 0
list_answer "$AA/list-2.json" 2
adapter_run "$AD" "orca orchestration worker-list --run run_0a1b2c3d --terminal-state reclaimable --json" FAKE_LIST="$AA/list-2.json"
same 'null 2 ["dispatchId","host","liveness","state","taskId","terminal","terminalState","workspace"]' \
    "$(jq -c '.result.counts, (.result.workers | length), (.result.workers[0] | keys)' <<<"$OUT" 2>&1 | paste -sd ' ')" \
    "the fake answers worker-list without --full in Orca's short view: its workers, but no counts"
for case in "list-0.json|0|0" "list-2.json|0|2" "down.json|1|ERROR" "down.json|0|ERROR" "list-0.json|1|ERROR" "|1|ERROR" "|0|ERROR" \
    "not-json.txt|0|ERROR"; do
    IFS='|' read -r answer code want <<<"$case"
    adapter_run "$AD" "$COUNT_CMD" FAKE_LIST="${answer:+$AA/$answer}" FAKE_LIST_CODE="$code"
    same "$want" "$(grep -vE '^(jq: )?(error|parse error)' <<<"$OUT")" \
        "worker-list in Orca's short view (the count needs no --full) answering ${answer:-nothing} with exit $code: the count prints $want — an error or no answer is never «0»"
done
RM_CMD="$({ grep -F 'x="$(orca worktree rm --worktree id:<W> --run-hooks --json)"' "$ADAPTER" || true; } | sed "s|<W>|repo-1::$W955|")"
check "the clean-up removes the task worktree with Orca's answer and exit kept" contains "$RM_CMD" "e=\$?"
printf '%s\n' '{"id":"local","ok":true,"result":{"removed":true}}' >"$AA/rm.json"
adapter_run "$AD" "$RM_CMD" FAKE_RM="$AA/rm.json"
check "a worktree removed: «ok» true, exit 0, the worktree W named ($CODE: $SAID)" \
    eval '[ "$OUT" = "{\"ok\":true,\"exit\":0,\"err\":null}" ] && [ "$CALLS" = "worktree rm --worktree id:repo-1::$W955 --run-hooks --json" ]'
adapter_run "$AD" "$RM_CMD" FAKE_RM="$AA/down.json" FAKE_RM_CODE=1
check "a removal that fails shows «ok» false, its exit and the error ($CODE: $SAID)" \
    eval '[ "$(jq -r "[.ok, .exit, .err.code] | map(tostring) | join(\" \")" <<<"$OUT")" = "false 1 runtime_unavailable" ]'
for code in 1 0; do
    adapter_run "$AD" "$RM_CMD" FAKE_RM="" FAKE_RM_CODE="$code"
    check "a removal whose orca call gives no answer (exit $code): «ERROR … no answer», never silence ($CODE: $SAID)" \
        [ "$(grep -v '^jq: ' <<<"$OUT")" = "ERROR: orca worktree rm gave no answer (exit $code)" ]
done

echo "# the adapter: the wait reads Orca's full messages"
WAIT_CMD="$(adapter_block 'orca orchestration check --wait')"
check "the wait's block keeps the exit of orca and needs its answer" eval 'contains "$WAIT_CMD" "--full --json 2>\"\$S/check.err\")\"; e=\$?" && not contains "$WAIT_CMD" "orchestration reply"'
# wait_run <answer> [<exit code>]: the wait with that answer of the fake.
wait_run() { adapter_run "$AD" "$WAIT_CMD" S="$AD/s" FAKE_CHECK="${1:+$AA/$1.json}" FAKE_CHECK_CODE="${2:-0}" FAKE_CHECK_ERR="${3:-}"; }
cat >"$AA/check-done.json" <<'JSON'
{"id":"33333333-0000-4000-8000-000000000001","ok":true,"result":{"runId":"run_0a1b2c3d","deliveryId":"delivery_1a2b3c4d","messages":[{"id":"msg_5e6f7a8b","run_id":"run_0a1b2c3d","delivery_contract":"current_delivery","from_handle":"structworker_33333333-4444-5555-6666-777777777777","to_handle":"run:run_0a1b2c3d","subject":"Review #955 r1: changes","body":"Findings: …\nVERDICT: changes","type":"worker_done","priority":"normal","thread_id":null,"payload":"{\"taskId\":\"task_4e5f6a7b\",\"dispatchId\":\"ctx_8c9d0e1f\",\"outcome\":\"succeeded\"}","created_at":"2026-11-06T10:00:00.000Z","delivered_at":null}],"count":1,"replayed":false,"deliveryAcknowledged":true,"acknowledged":null,"timedOut":false,"cancelled":false,"connectionLost":false,"mutation":{"requestId":"req_9c0d1e2f","replayed":false}}}
JSON
cat >"$AA/check-escalation.json" <<'JSON'
{"id":"33333333-0000-4000-8000-000000000002","ok":true,"result":{"runId":"run_0a1b2c3d","deliveryId":"delivery_2b3c4d5e","messages":[{"id":"msg_6f7a8b9c","run_id":"run_0a1b2c3d","delivery_contract":"current_delivery","from_handle":"structworker_33333333-4444-5555-6666-777777777777","to_handle":"run:run_0a1b2c3d","subject":"Worker stopped without a report","body":"The worker ended its turn.","type":"escalation","priority":"normal","thread_id":null,"payload":"{\"taskId\":\"task_4e5f6a7b\",\"dispatchId\":\"ctx_8c9d0e1f\",\"handle\":\"structworker_33333333-4444-5555-6666-777777777777\",\"stopReason\":\"finished\"}","created_at":"2026-11-06T10:05:00.000Z","delivered_at":null}],"count":1,"replayed":false,"deliveryAcknowledged":true,"acknowledged":null,"timedOut":false,"cancelled":false,"connectionLost":false}}
JSON
cat >"$AA/check-timeout.json" <<'JSON'
{"id":"33333333-0000-4000-8000-000000000003","ok":true,"result":{"runId":"run_0a1b2c3d","deliveryId":null,"messages":[],"count":0,"replayed":false,"deliveryAcknowledged":false,"acknowledged":null,"timedOut":true,"cancelled":false,"connectionLost":false}}
JSON
cat >"$AA/check-fenced.json" <<'JSON'
{"id":"33333333-0000-4000-8000-000000000004","ok":false,"error":{"code":"consumer_fenced","message":"Another consumer took over the mailbox of this Run."}}
JSON
cat >"$AA/check-history.json" <<'JSON'
{"id":"33333333-0000-4000-8000-000000000005","ok":true,"result":{"messages":[{"id":"msg_5e6f7a8b","type":"worker_done","from":"structworker_33333333-4444-5555-6666-777777777777","subject":"Review #955 r1: changes","body":"VERDICT: changes","payload":{"taskId":"task_4e5f6a7b","dispatchId":"ctx_8c9d0e1f","outcome":"succeeded"}},{"id":"msg_7a8b9c0d","type":"worker_done","from":"structworker_33333333-4444-5555-6666-777777777777","subject":"Note","body":"…","payload":"not JSON"}]}}
JSON
wait_run check-done
check "a worker_done in the full view: exit 0, its type, sender, p.dispatchId and p.outcome read; the call asks for --full ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -r ".m[0] | [.type, .from, .p.dispatchId, .p.outcome] | join(\" \")" <<<"$OUT")" = "worker_done $H_CHAT ctx_8c9d0e1f succeeded" ] && [ "$(jq -r .timedOut <<<"$OUT")" = false ] && [ "$CALLS" = "orchestration check --wait --types worker_done,escalation,question --timeout-ms 540000 --full --json" ]'
wait_run check-escalation
check "an escalation: its p.stopReason and p.dispatchId read ($CODE: $SAID)" \
    eval '[ "$(jq -r ".m[0] | [.type, .p.stopReason, .p.dispatchId] | join(\" \")" <<<"$OUT")" = "escalation finished ctx_8c9d0e1f" ]'
wait_run check-timeout
check "a wait that timed out: exit 0, a checkpoint — timedOut true, no message ($CODE: $SAID)" eval '[ "$CODE" = 0 ] && [ "$(jq -c "[.ok, .timedOut, .m]" <<<"$OUT")" = "[true,true,[]]" ]'
wait_run check-fenced 1
check "consumer_fenced: exit 1, never a checkpoint, with ok false and the code for the branch of a restart ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && [ "$(jq -r "[.ok, .exit, .err.code] | map(tostring) | join(\" \")" <<<"$OUT")" = "false 1 consumer_fenced" ]'
wait_run "" 1 "orca: cannot reach the Orca runtime"
check "orca failing with no answer: exit 1, «gave no answer» with Orca's stderr — never an empty checkpoint ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && [ "$(grep -v "^jq: " <<<"$OUT")" = "ERROR: orca orchestration check gave no answer (exit 1): orca: cannot reach the Orca runtime" ]'
wait_run "" 0
check "no answer with exit 0: exit 1, «gave no answer» ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca orchestration check gave no answer (exit 0)"'
printf 'connection lost\n' >"$AA/check-garbage.json"
printf '%s\n' '{"id":"local","ok":true}' >"$AA/check-bare.json"
for case in "check-garbage|0|an answer that is not JSON" "check-bare|0|ok true without its messages"; do
    IFS='|' read -r answer code name <<<"$case"
    wait_run "$answer" "$code"
    check "$name: exit 1, «gave no answer», never a checkpoint ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca orchestration check gave no answer"'
done
wait_run check-done 1
check "a worker_done with a non-zero exit of orca: shown, but exit 1 ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && [ "$(jq -r .exit <<<"$OUT")" = 1 ]'
wait_run check-history
check "the mailbox history (check --all): a payload object and its sender read, a payload that is not JSON kept as text ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(jq -c "[.m[] | [.from, (if (.p | type) == \"object\" then .p.dispatchId else .p end)]]" <<<"$OUT")" = "[[\"$H_CHAT\",\"ctx_8c9d0e1f\"],[\"$H_CHAT\",\"not JSON\"]]" ]'


echo "# the coordinator: the approved picture of a task (v8) and the approved mock-up of v7 — checked, carried into both task texts, never deleted"
for want in '- **Approved picture.** A task whose thread has a section `## Утверждённая картина`' \
    "the entry rule (v8) writes it into the issue body after the owner's «Утверждаю» to the picture of the task: \`- Ссылка: <link>\`, \`- id: <id>\`, \`- Срок: <expiry>\` (when the link has one) and what the picture shows for the task (its section of the page, the screens and states)" \
    '— or a section `## Утверждённый макет`, which the entry rule v7 wrote after the owner'"'"'s «Утверждаю» to a mock-up of a design task (the same lines, with the screens and states it shows) — has a public Orca artifact the owner approved.' \
    'A newer section of either name in a comment of the issue author replaces the earlier one: the newest counts, with its name.' \
    'A later answer «без картины» of the issue author (for a section «Утверждённый макет»: «без макета») — the owner'"'"'s own comment, never a «🤖» comment that quotes these words — cancels the section: the task goes as one without it (no check, nothing of it in the task texts) until a newer section is posted.' \
    'Only for such a task: check that the artifact is there before step 3 and before every review round (step 4) — adapter, «Approved picture» — and carry the section into both task texts (steps 3 and 4).' \
    'A task without either section goes exactly as before; a task with `## Утверждённый макет` goes as before too, with the texts of the mock-up below.' \
    'Never `update` that artifact: the workers must see the version the owner approved.' \
    "Never delete it either, merged or not: whether its link goes or stays the owner decides in Orca's artifacts panel — the final comment names its id (step 8)." \
    '- The newest section «Утверждённая картина» or «Утверждённый макет» of the thread, when there is one (Rules, «Approved picture»): its name, link, id, expiry and what it shows.' \
    'A task with an approved picture (Rules): first check that it is there — the block of the adapter, «Approved picture», with the id and link of the section.' \
    'Exit 4 (`NOT AVAILABLE`: gone, another link or expired): block (step 9) with its line and, for a section «Утверждённая картина», «🤖 Утверждённой картины нет в Orca: <причина из строки>. Без неё задачу не веду: покажите картину заново и добавьте комментарием новый раздел «Утверждённая картина» (правило входа) или ответьте «без картины»» — without the picture nothing of the task is done;' \
    'for a section «Утверждённый макет», as before, «🤖 Утверждённого макета нет в Orca: <причина из строки>. Без него задачу не веду: покажите макет заново и добавьте комментарием новый раздел «Утверждённый макет» (правило входа) или ответьте «без макета»» — without the mock-up nothing of the task is done.' \
    'Exit 1: run it again; failing again, block (step 9) with the error.' \
    'The same check runs before every review round (step 4), and again when a worker reports that the picture or the mock-up does not open.' \
    '- **Approved picture** (only a task with the section) — the section: its link and what it shows; the text «How to open the link» of the adapter' \
    'for a section «Утверждённая картина», «Open the picture by the link and build what its part for this task shows: the steps («было → станет»), the screens and states when it has them — their layout, elements and interface texts (labels, buttons, headings) —, «Не делаем» and «Готово, когда».' \
    'Other tasks on the same page are not part of this task. Never change the picture or its publication.»' \
    'for a section «Утверждённый макет» (an **Approved mock-up**, as before) the section: its link and the screens and states; the same text «How to open the link»; and «Open the mock-up by the link and build the look of these screens and states by it — layout, elements and interface texts (labels, buttons, headings). Its data are invented: never copy them into the code or the fixtures. Frames of the current look («было») show the screens as they are now. Never change the mock-up or its publication.»' \
    'Before every round of a task with an approved picture, check it first, as in step 3.' \
    '- a task with an approved picture, as an item of its own: the section (its link and what it shows), the text «How to open the link» of the adapter' \
    'for a section «Утверждённая картина», «Open the picture by the link and compare it with the changes: what its part for this task shows — the steps («было → станет»), the screens and states with their layout, elements and interface texts (labels, buttons, headings), «Не делаем» and «Готово, когда» — a difference is a finding.' \
    'The invented data of the picture, frames of the current look («было») and other tasks on the same page are not compared.' \
    'for a section «Утверждённый макет», as before, the section (its link and the screens and states), the same text and «Open the mock-up by the link and compare it with the changes: the screens and states of the section, their layout, elements and interface texts (labels, buttons, headings) — a difference is a finding. The invented data of the mock-up and frames of the current look («было») are not compared. A difference the changes do not show is a question in the report, not a finding. This is a review of the changes, not a check of the running result in a browser.»;' \
    'an approved picture or mock-up gone, with another link or expired (step 3)'; do
    check "SKILL.md says «$want»" grep -qF -- "$want" "$SKILL"
done
# The block message of a gone or expired picture asks to show the picture again or to answer «без картины»; that of an
# old mock-up stays word for word as in v7 — each is a whole «…» of its own after its section name, in step 3.
STEP3_PART="$(awk 'index($0, "### 3. Implementer task") == 1 { f = 1 } f && index($0, "### 4. Review") == 1 { exit } f' "$SKILL")"
check "step 3: a gone or expired picture blocks asking to show the picture again or to answer «без картины»" \
    contains "$STEP3_PART" "for a section «Утверждённая картина», «🤖 Утверждённой картины нет в Orca: <причина из строки>. Без неё задачу не веду: покажите картину заново и добавьте комментарием новый раздел «Утверждённая картина» (правило входа) или ответьте «без картины»»"
check "step 3: a gone or expired mock-up of an old task blocks with the message of v7, unchanged" \
    contains "$STEP3_PART" "«🤖 Утверждённого макета нет в Orca: <причина из строки>. Без него задачу не веду: покажите макет заново и добавьте комментарием новый раздел «Утверждённый макет» (правило входа) или ответьте «без макета»»"
# skill_at <text>: the byte offset of the first place in SKILL.md that holds the text.
skill_at() { grep -boF -- "$1" "$SKILL" | head -n 1 | cut -d: -f1; }
CHECK3="$(skill_at 'first check that it is there — the block of the adapter')" TASK3="$(skill_at 'Write a self-contained task (English or Russian) with:')"
CHECK4="$(skill_at 'Before every round of a task with an approved picture, check it first')" TEXT4="$(skill_at 'Its task text must contain:')"
check "the picture is checked before the implementer's task (step 3: check at $CHECK3, task at $TASK3) and before the reviewer's (step 4: check at $CHECK4, its text at $TEXT4)" \
    eval 'after "$CHECK3" "$TASK3" && after "$CHECK4" "$TEXT4"'
# skill_part <from> <to>: SKILL.md from the line that starts with <from> up to the line that starts with <to>.
skill_part() { awk -v a="$1" -v z="$2" 'index($0, a) == 1 { f = 1 } f && index($0, z) == 1 { exit } f' "$SKILL"; }
START_PART="$(skill_part '## Start' '## Rules for the coordinator')"
MERGE_PART="$(skill_part '### 6. Merge' '### 8. Clean up and report')"
STEP8_PART="$(skill_part '### 8. Clean up and report' '### 9. Block')"
check "Start and steps 6 and 7 hold nothing of the picture or the mock-up — no deletion after the merge, no marker for a successor: they go for a task with the section as for any other (Start ${#START_PART}, steps 6 and 7 ${#MERGE_PART} bytes)" \
    eval '[ -n "$START_PART" ] && [ -n "$MERGE_PART" ] && not grep -qiE "mock-?ups?|макет|pictures?|картин|artifact" <<<"$START_PART$MERGE_PART"'
check "step 8: the final comment of a task with the section says that its picture (an old task: its mock-up) was not deleted, with its id, and that the owner decides in Orca's artifacts panel" \
    contains "$STEP8_PART" "review summary, for a task with an approved picture (Rules) the line «Картина не удалялась (id <id>): удалить или оставить — решает владелец в панели артефактов Orca» (for a section «Утверждённый макет», as before, «Макет не удалялся (id <id>): удалить или оставить — решает владелец в панели артефактов Orca»), «Не проверено»"
check "step 8 deletes no picture or mock-up and runs no Orca artifact command" not grep -qE "artifacts |Макет удалён|Картина удалена|удалите ссылку" <<<"$STEP8_PART"
mapfile -t KIT_DELETES < <(grep -nE 'artifacts (delete|unshare)|mockups/|pictures/' "$KIT_ROOT/templates/agent-queue.md" "$SKILL" "$ADAPTER" || true)
check "neither the rule's template, SKILL.md nor the adapter runs artifacts delete or unshare, or keeps a marker in <cache>/mockups/ or <cache>/pictures/${KIT_DELETES[0]:+: ${KIT_DELETES[0]}}" \
    [ "${#KIT_DELETES[@]}" = 0 ]
MOCKUP_ADAPTER="$(awk '/^## Approved picture/ { f = 1 } f && /^## Clean up/ { exit } f' "$ADAPTER")"
for want in "## Approved picture (SKILL steps 3 and 4)" \
    "Only for a task with the section «Утверждённая картина» — or «Утверждённый макет» of a task enqueued by the entry rule v7, checked the same way (SKILL, «Rules for the coordinator»): a public Orca artifact the owner approved before the task was enqueued." \
    "The coordinator only checks it: it never changes or removes it, merged or not — whether its link goes or stays the owner decides in Orca's artifacts panel." \
    "Orca's artifact commands run as \`\"\$O\"\`, \`$O_LINE\` — never a bare \`orca\`: on Linux outside an Orca terminal that is GNOME's screen reader." \
    "\`artifacts list\` pages the artifacts of the owner's Orca account (\`result.artifacts[]\`: \`artifact.slug\` — the id —, \`artifact.expiresAt\`, \`artifact.deletedAt\`, \`shareUrl\` — the link; \`result.nextCursor\` while there is a next page, for \`--cursor\`)." \
    "The block — before step 3 and before every review round; \`<id>\` and \`<link>\` from the section (\`- id:\`, \`- Ссылка:\`)." \
    "It runs as written with and without \`set -euo pipefail\`: every answer of Orca and every jq is checked on its own, and an answer counts only as exactly one JSON object of the expected shape" \
    "Exit 0 \`PRESENT\` — the artifact of the id has the task's link and its link has not expired (\`expiresAt\` a real date, later than now to the fraction of a second, or none): go on." \
    "Exit 4 \`NOT AVAILABLE\` — no artifact of the account has the id, the artifact of the id has another link, or its link has expired: block (SKILL step 3)." \
    "Exit 1 \`ERROR\` — Orca failed or did not answer with exactly one list (a page that fails is never the end of the list), a jq failed, or an expiry that is no date: run it again; failing again, block (SKILL step 9) with the error." \
    "### How to open the link" "Reading the link without a browser (curl, a fetch tool) gives only the frame page, never the mock-up." \
    "Copy this text into both task texts (SKILL steps 3 and 4), \`<link>\` replaced by the link of the section, and for a section «Утверждённая картина» every «mock-up» by «picture»" \
    "the way checked on a real publication with Orca 1.4.261, by a Claude implementer and by Codex" \
    "Open the approved mock-up in Orca's built-in browser: it shows the page the owner saw. Reading the link without a browser (curl, a fetch tool) gives only Orca's frame page, without the mock-up." \
    '1. "$O" tab create --url "<link>" --json — result.browserPageId is your page <P>; then "$O" wait --page <P> --load load --json.' \
    '2. "$O" screenshot --page <P> --json and look at the PNG it names: the mock-up as the owner saw it, inside Orca'"'"'s frame.' \
    '3. "$O" eval --page <P> --expression "document.querySelector('"'"'iframe'"'"').src" --json — result.result is the address of the mock-up'"'"'s own file' \
    '"$O" goto --page <P> --url "<that address>" --json opens it alone in your tab.' \
    '4. When done: "$O" tab close --page <P> --json. Never touch another tab.' \
    "If it does not open (an error of Orca, the page gone), say so in your report with Orca's answer; never guess the mock-up."; do
    check "the adapter's «Approved picture» says «$want»" contains "$MOCKUP_ADAPTER" "$want"
done
# A coordinator that loaded the SKILL.md of v7 reads the adapter as its step 3 says: the section «Approved mock-up» up
# to «Clean up», with only <link> replaced in the text it copies — it still finds the block and the text of v7 word for
# word (the text block as the kit of v7 had it, before #50), with no placeholder of its own.
# cksum of the text «How to open the link» of the kit before #50 (870446d), as the coordinator of v7 copies it.
# shellcheck disable=SC2034 # read by the check below (eval)
V7_OPEN_TEXT_CKSUM="1158200200 1443"
# shellcheck disable=SC2034 # read by the check below (eval)
OLD_ADAPTER="$(awk '/^## Approved mock-up/ { f = 1 } f && /^## Clean up/ { exit } f' "$ADAPTER")"
check "compatibility with the skill of v7: the adapter's «Approved mock-up» heading leads to the block and to «How to open the link», whose text is that of v7 word for word, no placeholder but <link> (and <ref> of a click)" \
    eval 'contains "$OLD_ADAPTER" "$O_LINE; ID=\"<id>\"; L=\"<link>\"" && contains "$OLD_ADAPTER" "### How to open the link" &&
        [ "$(grep -oE "<[a-z]+>" <<<"$(awk "/^\`\`\`text\$/ { f = 1; next } f && /^\`\`\`\$/ { exit } f" <<<"$OLD_ADAPTER")" | sort -u | paste -sd " ")" = "<link> <ref>" ] &&
        [ "$(awk "/^\`\`\`text\$/ { f = 1; next } f && /^\`\`\`\$/ { exit } f" <<<"$OLD_ADAPTER" | cksum)" = "$V7_OPEN_TEXT_CKSUM" ]'

bare="$(grep -nE '(^|[^-a-zA-Z_./])orca ' <<<"$MOCKUP_ADAPTER" || true)"
check "no bare orca command in «Approved picture»${bare:+: $(head -n 1 <<<"$bare")}" [ -z "$bare" ]
mapfile -t ADAPTER_ARTIFACTS < <(grep -oE '[^ (`]+ artifacts (share|update|unshare|list|delete)' "$ADAPTER")
check "the adapter runs artifacts list only, as \"\$O\" (${ADAPTER_ARTIFACTS[*]})" \
    eval '[ -z "$(printf "%s\n" "${ADAPTER_ARTIFACTS[@]}" | grep -v "^\"\$O\" artifacts ")" ] && [ "$(printf "%s\n" "${ADAPTER_ARTIFACTS[@]}" | sed "s/.* //" | sort -u | paste -sd " ")" = "list" ]'
check "SKILL.md runs no Orca artifact command itself: the adapter's block does" not grep -qE 'artifacts (share|update|unshare|list|delete)' "$SKILL"
# Every ```bash block of the adapter that runs "$O" binds it itself.
o_blocks=0 o_missing=0 o_block=""
while IFS= read -r line; do
    if [ "$line" != "@@END@@" ]; then o_block+="$line"$'\n'; continue; fi
    if contains "$o_block" '"$O"'; then o_blocks=$((o_blocks + 1)); contains "$o_block" "$O_LINE" || o_missing=$((o_missing + 1)); fi
    o_block=""
done < <(awk '/^ *```bash$/ { f = 1; match($0, /^ */); ind = RLENGTH; next } f && /^ *```$/ { f = 0; print "@@END@@"; next } f { print substr($0, ind + 1) }' "$ADAPTER")
check "every Bash block of the adapter that runs \"\$O\" sets $O_LINE itself ($o_blocks blocks, $o_missing without)" eval '[ "$o_blocks" = 1 ] && [ "$o_missing" = 0 ]'

echo "# the adapter's «Approved picture» block, run as written with a fake Orca CLI of artifacts list"
MOCK_BLOCK="$(adapter_block 'ID="<id>"; L="<link>"')"
check "«Approved picture» has its block" eval 'contains "$MOCK_BLOCK" "$O_LINE; ID=\"<id>\"; L=\"<link>\""'
MD="$AD/mockup"
mkdir -p "$MD/ide" "$MD/shim" "$MD/art" "$MD/jq" "$MD/jq16"
# A fake Orca CLI of `artifacts list`, as Orca 1.4.261 answers it: list without --cursor answers $FAKE_ART/first.json,
# list --cursor <c> answers $FAKE_ART/<c>.json; a file <name>.code beside an answer is its exit code (0 by default), no
# answer file: nothing on stdout, exit 1; any other command (artifacts delete among them) an error of Orca. Each call is
# logged as «<its path>: <arguments>» to FAKE_ART_CALLS.
cat >"$MD/ide/orca-ide" <<'STUB'
#!/usr/bin/env bash
printf '%s: %s\n' "$0" "$*" >>"$FAKE_ART_CALLS"
case "$1 ${2:-}" in
    "artifacts list")
        name=first
        case " $* " in *" --cursor "*) name="$(sed -E 's/.* --cursor ([^ ]+) .*/\1/' <<<" $* ")" ;; esac ;;
    *) printf '{"ok":false,"error":{"code":"invalid_argument","message":"not in this fake"}}\n'; exit 1 ;;
esac
[ -f "$FAKE_ART/$name.json" ] || exit 1
cat -- "$FAKE_ART/$name.json"
exit "$(cat -- "$FAKE_ART/$name.code" 2>/dev/null || echo 0)"
STUB
chmod +x "$MD/ide/orca-ide"
cp "$MD/ide/orca-ide" "$MD/shim/orca"
# A jq that runs the jq of PATH, but fails (exit 5, no output) when an argument holds FAKE_JQ_FAIL or is FAKE_JQ_ARG,
# and reads every «now» of its arguments as FAKE_NOW (seconds since the epoch) when that is set: a failure of each jq
# of the block on its own, and a fixed now for the expiry.
cat >"$MD/jq/jq" <<STUB
#!/usr/bin/env bash
args=()
for a in "\$@"; do
    if { [ -n "\${FAKE_JQ_FAIL:-}" ] && [[ "\$a" == *"\$FAKE_JQ_FAIL"* ]]; } || { [ -n "\${FAKE_JQ_ARG:-}" ] && [ "\$a" = "\$FAKE_JQ_ARG" ]; }; then
        echo "jq: failure injected" >&2; exit 5
    fi
    if [ -n "\${FAKE_NOW:-}" ]; then args+=("\${a//now/\$FAKE_NOW}"); else args+=("\$a"); fi
done
exec "$(command -v jq)" "\${args[@]}"
STUB
chmod +x "$MD/jq/jq"
jq_v16 "$MD/jq16/jq"
LINK="https://share.example.invalid/q/Kf3mPq8ZrT2w"
# art_row <slug> <expiresAt or null> [<shareUrl>] [<deletedAt>]: an artifact of `artifacts list --json` as Orca 1.4.261
# answers it (dates and ids invented).
art_row() {
    local x=null del=null
    [ "$2" = null ] || x="$(jq -n --arg x "$2" '$x')"
    [ -z "${4:-}" ] || del="$(jq -n --arg d "$4" '$d')"
    jq -nc --arg slug "$1" --argjson x "$x" --arg url "${3:-https://share.example.invalid/q/$1}" --argjson del "$del" \
        '{artifact: {version: 1, slug: $slug, title: null, originalFileName: "index.html", sourceContentType: "text/html",
            renderedContentType: "text/html", createdAt: "2026-11-01T09:00:00.000Z", updatedAt: "2026-11-01T09:00:00.000Z",
            expiresAt: $x, byteSize: 4096, deletedAt: $del}, shareUrl: $url}'
}
# art_page <name> <nextCursor or ""> <row>...: the answer file of a page.
art_page() {
    local name="$1" next="$2"
    shift 2
    jq -nc --arg next "$next" '{id: "66666666-0000-4000-8000-000000000001", ok: true,
        result: ({artifacts: [$ARGS.positional[] | fromjson]} + (if $next == "" then {} else {nextCursor: $next} end)),
        _meta: {runtimeId: "77777777-0000-4000-8000-000000000001"}}' --args "$@" >"$MD/art/$name.json"
    rm -f "$MD/art/$name.code"
}
art_reset() { rm -f "$MD/art/"*; }
# mock_run <A> <id> [<variable>=<value>...]: the block for A, the id and $LINK, run twice as a Claude Code Bash call runs
# it — plainly, and under set -euo pipefail with inherit_errexit —, with the fake orca-ide and the jq of $MD/jq (JQ_DIR
# replaces it) first in PATH, then the bare fake orca of the adapter (which must never run), and no ORCA_CLI_COMMAND
# unless given. CODE, OUT, ACALLS (the calls of the artifact CLIs) and BARE (the calls of the bare orca) of the plain run;
# a strict run that differs in any of them is counted in STRICT_DIFF.
STRICT_RUNS=0 STRICT_DIFF=""
mock_once() {
    local b="$1" pre="$2"
    shift 2
    : >"$MD/calls"
    : >"$AD/calls"
    CODE=0
    OUT="$(env -u ORCA_CLI_COMMAND PATH="$MD/ide:${JQ_DIR:-$MD/jq}:$AD/bin:$PATH" FAKE_ART="$MD/art" FAKE_ART_CALLS="$MD/calls" \
        FAKE_CALLS="$AD/calls" "$@" bash -c "$pre$b" 2>&1)" || CODE=$?
    ACALLS="$(sed "s|^$MD/||" "$MD/calls")"
    cat "$MD/calls" >>"$MD/all-calls"
    # shellcheck disable=SC2034 # read by the checks below (eval)
    BARE="$(cat "$AD/calls")"
}
mock_run() {
    local b="${MOCK_BLOCK/ID=\"<id>\"/ID=\"$1\"}" strict
    b="${b/L=\"<link>\"/L=\"$LINK\"}"
    shift
    mock_once "$b" 'set -euo pipefail; shopt -s inherit_errexit; ' "$@"
    strict="$CODE|$OUT|$ACALLS|$BARE"
    mock_once "$b" "" "$@"
    STRICT_RUNS=$((STRICT_RUNS + 1))
    [ "$strict" = "$CODE|$OUT|$ACALLS|$BARE" ] || STRICT_DIFF+="«${strict:0:80}» vs «$CODE|${OUT:0:60}»; "
    SAID="$(printf '%s | %s' "$ACALLS" "$OUT" | tr '\n' ' ')"
}
# shellcheck disable=SC2034 # read by the checks below (eval)
TWO_PAGES="$(printf '%s\n' "ide/orca-ide: artifacts list --json" "ide/orca-ide: artifacts list --cursor c2 --json")"
OTHER1="$(art_row Ab12Cd34Ef56 2026-12-30T08:00:00.000Z)" OTHER2="$(art_row Zz99Yy88Xx77 null)"
art_page first c2 "$OTHER1" "$OTHER2"
art_page c2 "" "$(art_row Kf3mPq8ZrT2w 2099-01-01T00:00:00.000Z "$LINK")"
mock_run Kf3mPq8ZrT2w
check "check: the approved mock-up on page 2, its link, not expired — exit 0 «PRESENT» with its expiry, both pages read and no other call of Orca, the bare orca never run ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "PRESENT: Kf3mPq8ZrT2w — present: expires 2099-01-01T00:00:00.000Z" ] && [ "$ACALLS" = "$TWO_PAGES" ] && [ -z "$BARE" ]'
mock_run Kf3mPq8ZrT2w ORCA_CLI_COMMAND="$MD/shim/orca"
check "check in an Orca terminal: ORCA_CLI_COMMAND runs, not orca-ide ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(cut -d: -f1 <<<"$ACALLS" | sort -u)" = "shim/orca" ] && [ -z "$BARE" ]'
art_page c2 "" "$(art_row Kf3mPq8ZrT2w null "$LINK")"
mock_run Kf3mPq8ZrT2w
check "check: a link with no expiry — exit 0 «PRESENT: … no expiry» ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "PRESENT: Kf3mPq8ZrT2w — present: no expiry" ]'
art_page c2 "" "$(art_row Kf3mPq8ZrT2w 2020-05-01T10:00:00.000Z "$LINK")"
mock_run Kf3mPq8ZrT2w
check "check: the link expired — exit 4 «NOT AVAILABLE … expired» ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ "$OUT" = "NOT AVAILABLE: Kf3mPq8ZrT2w — expired: its link expired 2020-05-01T10:00:00.000Z" ]'
# The expiry against a fixed now, to the fraction of a second: now is 0.1 s past a whole second S.
NOW_S=1795003200
NOW_AT="$(jq -rn --argjson s "$NOW_S" '$s | todate')" NEXT_AT="$(jq -rn --argjson s "$NOW_S" '$s + 1 | todate')"
for case in "${NOW_AT%Z}.900Z|0|present: expires|0.8 s after now, within the same second" "${NOW_AT%Z}.000Z|4|expired: its link expired|0.1 s before now, in the same second" \
    "${NEXT_AT%Z}.000Z|0|present: expires|in the next second, no fraction" "$NOW_AT|4|expired: its link expired|the whole second before now, no fraction"; do
    IFS='|' read -r at code want name <<<"$case"
    art_page c2 "" "$(art_row Kf3mPq8ZrT2w "$at" "$LINK")"
    mock_run Kf3mPq8ZrT2w FAKE_NOW="$NOW_S.1"
    check "check: an expiry $name (now $NOW_AT + 0.1 s, expiresAt $at) — exit $code «$want» ($CODE: $SAID)" \
        eval '[ "$CODE" = "$code" ] && contains "$OUT" "— $want $at"'
done
for at in 2099-99-99T00:00:00.000Z 2099-02-31T00:00:00.000Z 2099-01-01T24:00:00.000Z soon 2099-01-01 1798761600; do
    art_page c2 "" "$(art_row Kf3mPq8ZrT2w "$at" "$LINK")"
    mock_run Kf3mPq8ZrT2w
    check "check: an expiry that is no real date ($at) — exit 1 «ERROR», never «PRESENT» or «NOT AVAILABLE» ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: the artifact Kf3mPq8ZrT2w cannot be read" && not contains "$OUT" PRESENT && not contains "$OUT" AVAILABLE'
done
art_page c2 "" "$OTHER1"
mock_run Kf3mPq8ZrT2w
check "check: no artifact of the id on any page — exit 4 «NOT AVAILABLE … missing» ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && contains "$OUT" "NOT AVAILABLE: Kf3mPq8ZrT2w — missing: no artifact of the Orca account has this id" && [ "$ACALLS" = "$TWO_PAGES" ]'
art_page c2 "" "$(art_row Kf3mPq8ZrT2w 2099-01-01T00:00:00.000Z https://share.example.invalid/q/Other)"
mock_run Kf3mPq8ZrT2w
check "check: the id with another link — exit 4 «NOT AVAILABLE … other link» ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && contains "$OUT" "NOT AVAILABLE: Kf3mPq8ZrT2w — other link"'
art_page c2 "" "$(art_row Kf3mPq8ZrT2w 2099-01-01T00:00:00.000Z "$LINK" 2026-11-20T10:00:00.000Z)"
mock_run Kf3mPq8ZrT2w
check "check: the artifact marked deleted (deletedAt) — exit 4, missing ($CODE: $SAID)" eval '[ "$CODE" = 4 ] && contains "$OUT" "missing"'
art_page c2 "" "$(art_row Kf3mPq8ZrT2w 2099-01-01T00:00:00.000Z "$LINK")"
cp "$MD/art/c2.json" "$MD/art/c2.good"
printf '%s\n' '{"id":"local","ok":false,"error":{"code":"runtime_unavailable","message":"Orca is not running."}}' >"$MD/art/c2.json"
echo 1 >"$MD/art/c2.code"
mock_run Kf3mPq8ZrT2w
check "check: page 2 failing — exit 1 «ERROR», never «NOT AVAILABLE» (a failed page is not the end of the list) ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: Orca'"'"'s list of artifacts failed (exit 1)" && not contains "$OUT" "NOT AVAILABLE"'
for case in "|0|page 2 answering nothing with exit 0" '{"id":"local","ok":false,"error":{"code":"runtime_error"}}|0|page 2 answering ok:false with exit 0' \
    '{"id":"local","ok":true,"result":{}}|0|page 2 without its list of artifacts' 'Orca is starting|0|page 2 answering no JSON' \
    "$(jq -c . "$MD/art/c2.good") $(jq -c . "$MD/art/c2.good")|0|page 2 answering its list twice" \
    "$(jq -c '.result.nextCursor = 7' "$MD/art/c2.good")|0|page 2 with a cursor that is no string" \
    "$(jq -c . "$MD/art/c2.good")|1|page 2 answering its list with exit 1"; do
    IFS='|' read -r answer code name <<<"$case"
    printf '%s' "$answer" >"$MD/art/c2.json"
    echo "$code" >"$MD/art/c2.code"
    mock_run Kf3mPq8ZrT2w
    check "check: $name — exit 1 «ERROR», never «NOT AVAILABLE» or «PRESENT» ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: " && not contains "$OUT" "AVAILABLE" && not contains "$OUT" PRESENT'
done
rm -f "$MD/art/c2.json" "$MD/art/c2.code"
mock_run Kf3mPq8ZrT2w
check "check: Orca answering nothing for page 2 (exit 1) — exit 1 «ERROR» ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: "'
# jq 1.6 reads an answer of blanks as no value: with -e it exits 0 and runs no filter. The block must still call it an
# error — on the first page and on a next one.
cp "$MD/art/c2.good" "$MD/art/c2.json"
cp "$MD/art/first.json" "$MD/art/first.good"
printf '  \n\t\n' >"$MD/art/first.json"
JQ_DIR="$MD/jq16" mock_run Kf3mPq8ZrT2w
check "check with jq 1.6: page 1 of blanks, exit 0 — exit 1 «ERROR», never «NOT AVAILABLE» ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: Orca'"'"'s list of artifacts is not one answer with a list" && not contains "$OUT" AVAILABLE'
cp "$MD/art/first.good" "$MD/art/first.json"
printf '   \n' >"$MD/art/c2.json"
JQ_DIR="$MD/jq16" mock_run Kf3mPq8ZrT2w
check "check with jq 1.6: page 2 of blanks, exit 0 — exit 1 «ERROR», never «missing» ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: " && not contains "$OUT" missing && [ "$ACALLS" = "$TWO_PAGES" ]'
cp "$MD/art/c2.good" "$MD/art/c2.json"
JQ_DIR="$MD/jq16" mock_run Kf3mPq8ZrT2w
check "check with jq 1.6: the same pages with real answers — exit 0 «PRESENT» ($CODE: $SAID)" eval '[ "$CODE" = 0 ] && contains "$OUT" "PRESENT: Kf3mPq8ZrT2w"'
# Each jq of the block failing on its own: an error, never a verdict on the artifact.
for case in "FAKE_JQ_FAIL=artifact.slug|the page's answer" "FAKE_JQ_ARG=.a[]|the artifacts of a page" "FAKE_JQ_ARG=.c|the cursor of a page" \
    "FAKE_JQ_FAIL=def instant|the verdict on the artifact"; do
    IFS='|' read -r inject name <<<"$case"
    mock_run Kf3mPq8ZrT2w "$inject"
    check "check: the jq of $name failing ($inject) — exit 1 «ERROR», never «PRESENT» or «NOT AVAILABLE» ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: " && not contains "$OUT" PRESENT && not contains "$OUT" AVAILABLE'
done
art_page loop loop "$OTHER1"
cp "$MD/art/loop.json" "$MD/art/first.json"
mock_run Kf3mPq8ZrT2w
check "check: Orca handing out a next page without end — exit 1 after 100 pages, never an endless loop ($CODE: $(grep -c 'artifacts list' <<<"$ACALLS") calls)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: " && contains "$OUT" "more than 100 pages" && [ "$(grep -c "artifacts list" <<<"$ACALLS")" = 100 ]'
check "the block runs nothing but artifacts list — never artifacts delete, update or unshare — in all its runs ($(grep -c . "$MD/all-calls") calls of Orca)" \
    eval '[ -s "$MD/all-calls" ] && not grep -vE ": artifacts list (--cursor [^ ]+ )?--json$" "$MD/all-calls"'
check "every run of the block gives the same exit, output and Orca calls under set -euo pipefail with inherit_errexit ($STRICT_RUNS runs${STRICT_DIFF:+, differ: $STRICT_DIFF})" \
    eval '[ "$STRICT_RUNS" -ge 34 ] && [ -z "$STRICT_DIFF" ]'

finish
