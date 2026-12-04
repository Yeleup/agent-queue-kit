#!/usr/bin/env bash
# Check of the skills, the Orca adapter, the templates and `agent-queue rules`: no project of the owner is baked into
# them (no master, make test-worktree or satu outside the placeholders), every queue command the skill names exists.
# The skill agent-queue is the procedure of one agent per task (rule v10, #54): a starting session in the main checkout
# claims the task and starts its one task agent in a worktree Orca makes with it, without a setup of its own (the
# owner's fallback «б» of 30.11.2026: the agent runs the setup itself, agent-queue worktree-setup), the task agent takes
# it over (agent-queue confirm) and does the rest from the claim to the merge — no Orca
# worker, implementer or Codex reviewer, no review rounds; queue commands run with the installed command in the main
# checkout, never bin/agent-queue of a worktree; the points of the task (`self-check <N>`) read before any work — a task
# without them blocked; the self-check of every point (a point not met blocked, under
# the autopilot too); the merge by the full run and the self-check (a self-check of the old SHA after a rebase refused,
# no review of a conflict resolution); an automation of an earlier version named and updated
# (update-automations). A task under the autopilot of an MVP goes to references/autopilot.md before every block (Fable
# with effort max asked by the agent only, as a new sub-agent, for a question or a package; a point of the self-check
# never; no review rounds, no hand-over to splitting; a task started anew twice — new attempts and takeovers, the
# comments lib/queue.sh counts — blocked with the history of its attempts). The start skill agent-queue-start: its
# rules, its questions, its showing by Orca artifacts and its Bash blocks run as written with fake Orca CLIs and a git
# that fails where told (step 1, the showing, the take-down, step 7 and step 8 — the task-rules line under the merge
# lock), the interface technology asked only where an installed UI framework or admin-panel package is confirmed, the
# stand's setup that leaves no file of another user in the worktree (so README and docs/autopilot.md say too). The
# entry rule renders for the three projects of the design without a placeholder or an old path to queue.sh; v10: one
# agent, merged by its tests and its self-check, no «Reviewing a queue task», «сразу» only for a Claude session in an
# Orca terminal, which claims the task and starts its one task agent, as the automation does; the picture of every task (v8) approved before enqueue; the start skill and a new project (v5), the
# acceptance of an MVP, the Codex review of documents; v11: the picture shown without a review — the user's story first,
# 2–3 clickable variants only for something new, a short picture —, approved, then a short Codex review of the task's
# text against it; at most 2 rounds of any review, no Fable; v12: the show of the first scenario of an MVP — the
# answer «ок» or remarks in the session, then autopilot resume, no second show. The kit's own CLAUDE.md and AGENTS.md
# hold the rule rendered with the kit's config; rules --check compares; the files mode writes only its own block. No
# version of Fable in the kit's texts. The adapter's blocks, run as written with a fake orca first in PATH answering in
# the shapes of Orca 1.4.250: the issue's worktrees by Orca's link and by their path with their agents (any agent
# working there holds a takeover; a failing or incomplete answer of Orca is an error, never «not working»), the agent
# terminals of the main checkout and the lines of one that name the issue, no setup policy of Orca any more (the kit
# runs the setup: its texts here, its command in worktree-setup-check), the start of the task agent with its worktree
# (--setup skip; answers in the shape of Orca 1.4.282, its instance, a lost answer retried by --retry-launch with the
# same command, nothing ever removed), the task agent's worktree and its Orca instance, the removal of another worktree
# and of the agent's own (a terminal of the main checkout Orca opens for it, #66: the removal and the clean-up there, or
# after a merge the kit's finish there; its command typed into a POSIX shell too); the
# approved picture of a task (v8) checked before any work and before the self-check,
# built and compared by the agent, never deleted; the block of «Approved picture», run as written with a fake Orca CLI of artifacts list,
# takes every failing, missing or incomplete answer of Orca as an error.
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
check "the skill stops without a config" grep -q 'No `<M>/.agent-queue/config.json`: this is not a project of the queue' "$SKILL"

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
for want in "/agent-queue-start" "main checkout" ".agent-queue/config.json" "docs/mvp/" "mvp/spec" "enqueue-plan" "Not for the agents of queue tasks" \
    "in Orca" "as an Orca artifact" "docs/mvp/maket/index.html" "the owner's own story" "2–3 clickable variants of the main scenario" \
    "without review" "«Макет и план: утверждаю»" "the detailed plan for the agents" "2 rounds at most"; do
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
    'W="<cache>/mvp-spec"' "AskUserQuestion" "«открыл → вижу → нажал → получил»" \
    "What the owner alone gives beyond the story — accounts, keys, payment, domain, accesses of external services" \
    "the session asks shortly, only what is missing: when it meets the gap, at the latest with the short plan (step 4)." \
    '"$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp"' 'timeout: 600000' \
    "«Codex не проверял: <причина>»" "«Утверждаю»" "«Утверждённые документы MVP»" "«Приёмочные тесты MVP»" \
    'key `mvp-docs`' 'key `acceptance-tests`' "Every other task depends on \`mvp-docs\`." "«Запустить MVP под автопилотом?»" \
    "«Да» — the plan with the autopilot;" "«В обычную очередь» — the same plan without it" \
    "«Правки» — the owner's edits, verbatim into \`decisions.md\`: an edit of the mock-up or the short plan goes to «Макет и план: утверждаю» again (step 4); the ТЗ and the plan follow the edits (step 5) and are reviewed (step 6); then this question again;" \
    "«Нет» — nothing is enqueued." 'git -C "$W" push origin mvp/spec' 'git -C "$M" worktree remove "$W"' \
    "Only on «Да», in one Bash call, under the merge lock" "no production data" "data_rule"; do
    check "the start skill says «$want»" grep -qiF -- "$want" "$START"
done
# #70: the plan marks the first scenario, the launch question names the one stop after it.
for want in 'gets `"first_scenario": true`' 'gets `"first_scenario": "end"` instead' '`mvp-docs` too' \
    '`acceptance-tests` and at least one other task stay outside it' '`enqueue-plan` refuses marks that break these rules' \
    "first the one stop after the first scenario, in these words: «Одна остановка — после первого сценария: когда он работает целиком, автопилот поднимет стенд, пришлёт 1–2 скриншота и ссылку в задачу «MVP», остальные задачи ждут вашего ответа в сессии проекта («ок» или правки; после правок второй остановки нет)»" \
    "(without the marks: «Остановки после первого сценария нет»)"; do
    check "the start skill marks the first scenario and names the stop: «$want»" grep -qF -- "$want" "$START"
done
check "templates/mvp/plan.md names the first scenario in «Сводка» and in each task" \
    eval 'grep -qF -- "- Первый сценарий: <ключи его задач, \`mvp-docs\` тоже>, конец" "$KIT_ROOT/templates/mvp/plan.md" && [ "$(grep -c "^- Первый сценарий: " "$KIT_ROOT/templates/mvp/plan.md")" = 3 ]'
check "the start skill pushes twice: mvp/spec at the launch and the line of step 8 to the base branch" \
    eval '[ "$(grep -oE "git -C \"[$][A-Z]\" push [^\`|;]*" "$START" | sed "s/ *$//" | paste -sd "|" -)" = "git -C \"\$W\" push origin mvp/spec|git -C \"\$M\" push -q origin \"HEAD:\$B\"" ]'
MVP_TEMPLATES="$KIT_ROOT/templates/mvp"
for template in tz.md plan.md decisions.md short-plan.md; do
    check "templates/mvp/$template exists, the start skill names it, no {{placeholder}} (nothing fills them)" \
        eval '[ -s "$MVP_TEMPLATES/$template" ] && grep -qF "templates/mvp/$template" "$START" "$MVP_TEMPLATES/$template" && not grep -qF "{{" "$MVP_TEMPLATES/$template"'
done
for want in "tz.md|## Функции и критерии приёмки" "tz.md|## Решения владельца" "tz.md|## Вне MVP" "tz.md|## Только владелец" \
    "tz.md|Для агентов: по макету и короткому плану, которые утвердил владелец." "tz.md|- К1.1. Тест: " \
    "decisions.md|## Решения владельца" "decisions.md|## Ответы на замечания ревью" \
    "plan.md|### \`mvp-docs\` — Утверждённые документы MVP" "plan.md|### \`acceptance-tests\` — Приёмочные тесты MVP" \
    "short-plan.md|## Задачи" "short-plan.md|## Первый сценарий" "short-plan.md|## Что вы увидите после него" \
    "short-plan.md|## Нужно от вас" "short-plan.md|Макет — \`maket/index.html\`."; do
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

echo "# the start skill: the owner's story, 2–3 variants without review, «Макет и план: утверждаю», then the ТЗ and the plan for the agents"
# The lines of the steps and of the questions, in the order the owner meets them.
line_of() { grep -nF -- "$1" "$START" | head -n 1 | cut -d: -f1; }
# A section of a file: the lines from the heading that matches $2 up to the next heading that matches $3.
section_of() { awk -v from="$2" -v to="$3" '$0 ~ from { f = 1; print; next } f && $0 ~ to { exit } f' "$1"; }
# The same, as one line: the lines of a wrapped Russian paragraph joined, runs of blanks as one.
flat_of() { section_of "$@" | tr '\n' ' ' | tr -s ' '; }
STEPS="$(line_of "## 2. The worktree and the owner's story") $(line_of "**The owner's story** comes first") $(line_of "**The interface technology.**") $(line_of "## 3. The variants of the mock-up") $(line_of "«Какой вариант берём?»") $(line_of "## 4. The mock-up and the short plan") $(line_of "«Макет и план: утверждаю?»") $(line_of "## 5. The ТЗ and the plan, for the agents") $(line_of "## 6. Codex review") $(line_of "«Запустить MVP под автопилотом?»")"
check "the story, the interface technology, the variants, the choice, the short plan, «Макет и план: утверждаю?», the ТЗ and the plan, the review, the launch question — in this order (lines $STEPS)" \
    eval '[ "$(wc -w <<<"$STEPS")" = 10 ] && [ "$(tr " " "\n" <<<"$STEPS" | sort -n | paste -sd " ")" = "$STEPS" ]'
# The old order — questions in blocks, the ТЗ approved, then the design approved, Fable after round 3 — is gone from the
# skill, the templates, docs/autopilot.md and README.
OLD_ORDER="$(grep -nE '«(ТЗ|Дизайн): утверждаю|утверждаю» (ТЗ|дизайну)|утвердить (ТЗ|дизайн)|ТЗ и макет: утверждаю|five times|пять раз|5 раз:' \
    "$START" "$MVP_TEMPLATES"/*.md "$KIT_ROOT/docs/autopilot.md" "$KIT_ROOT/README.md" || true)"
check "no old order «ТЗ: утверждаю» → the design in the start skill, templates/mvp/, docs/autopilot.md and README${OLD_ORDER:+: $(head -n 1 <<<"$OLD_ORDER")}" [ -z "$OLD_ORDER" ]
for gone in "block 3" "block by block" "one AskUserQuestion call per block" "the strongest Claude model" "«Дизайн»" "the board" "the design is drawn" \
    "model: fable" "effort: max"; do
    check "the start skill no longer says «$gone»" not grep -qF -- "$gone" "$START"
done
FABLE="$(grep -oF "Fable" "$START" | wc -l)"
check "the start skill names Fable once, to say it has no step with Fable ($FABLE)" \
    eval '[ "$FABLE" = 1 ] && grep -qF "at most 2 rounds, and no step with Fable in this skill." "$START"'
for want in "**The owner's story** comes first, before any mock-up: one plain message in the chat — no AskUserQuestion, no answers of the session to pick from." \
    "Ask the owner to tell in their own words how they use the product — «открыл → вижу → нажал → получил», step by step, for each kind of user —, which sites or apps are like it, and, if they like, to send screenshots of a product with a similar solution (a sample only: Rules)." \
    "Then ask back only what is unclear in the story" "No blocks of questions with the session's answers come before the mock-up." \
    "- **Screenshots are a sample.** The owner may send screenshots of a product with a similar solution (step 2): the session looks at them and draws the mock-up anew. A screenshot itself goes neither into a page that is shown nor into \`docs/mvp/\`" \
    "2–3 variants of the main scenario, noticeably different in the scenario — the order of its steps, what the user does on which screen — and in the look, on one page \`docs/mvp/maket/index.html\`, the only file of \`maket/\`." \
    "after the choice it holds only the chosen variant" \
    '`maket/` holds `index.html` only: the files of an earlier mock-up there go first (`git -C "$W" rm -rq --ignore-unmatch -- docs/mvp/maket`).' \
    "- Each variant: its 3–5 main screens — those of the main scenario —, each at the phone width 390 and at the desktop width 1440, labelled with the variant, the title of the screen and the width" \
    "- The transitions between the screens clickable: a control leads to its target screen (a link to the frame's anchor), so that the owner goes through the main scenario in each variant." \
    "Self-contained: CSS, scripts and pictures inside the page" \
    "- No frames of errors, empty screens, loading and the other rare states: they go into the ТЗ as text for the agents (step 5)." \
    "invented data (\`data_rule\`: the link is public)" "The page reads at both widths, 1440 and 390" \
    "An MVP without screens (an API, a bot): each variant shows the course of the main scenario as its requests and answers or messages, a frame per step." \
    "The materials moved in step 1 (documents, a Figma file, a mock-up) and an earlier \`docs/mvp/\` are the source of the variants: their screens are drawn on the page again, never kept as they are." \
    "Commit, and show the page — the block below with \`<file>\` \`maket/index.html\` and \`<commit>\` that commit; no Codex review comes before it." \
    "AskUserQuestion «Какой вариант берём?» — an option per variant" "«Взять из разных», when the owner wants parts of several" \
    "Every remark of the owner on it: verbatim into \`decisions.md\`, an edit of that one variant, a commit, the block again — a new version at the same link, without review." \
    "the short plan: \`docs/mvp/short-plan.md\` from the template" "the tasks of the MVP, a line each; the first scenario" "what the owner will see after it" \
    "the block of step 3 with \`<file>\` \`short-plan.md\` and that commit; no Codex review." \
    "Then AskUserQuestion «Макет и план: утверждаю?» — «Утверждаю» or «Есть правки»." \
    "A later change of what the owner sees — on the mock-up or in the short plan —, by a fix of the review (step 6) or by the owner's «Правки» to the launch question (step 7), needs «Макет и план: утверждаю» again before the launch question" \
    "Only after «Макет и план: утверждаю». The ТЗ and the detailed plan are for the agents of the tasks and for the acceptance, not for the owner: the owner is not asked to approve them, and they are not shown. They follow the approved mock-up and short plan: neither adds a screen or a scenario the mock-up lacks." \
    "«Экраны» — every screen of the mock-up, under its title on the page: what is on it and its transitions, and in words the states the mock-up does not draw — errors, empty, loading and the other rare ones — for the agents to build. A screen the mock-up lacks is no screen of the MVP." \
    "only of the main scenarios of the mock-up. The rare cases — failures of external APIs, request limits, retention periods — are no criteria of acceptance and need no scenario of the stand" \
    "the screens as frames of the mock-up: \`maket/index.html\` and the title of the frame" \
    "Codex checks the ТЗ and the plan against the approved mock-up and short plan. It is the start's only review, and a short one: at most 2 rounds, and no step with Fable in this skill." \
    '"$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp" "$R/plan.json" --changed "$R/review<m>-r1.diff" --output "$R/review<m>-r1.md"' \
    "- Exit 4 of round 2: no third round." "the owner decides in the launch question (step 7), which names them." \
    "- A fix that changes what the owner sees on the mock-up or in the short plan: «Макет и план: утверждаю» again (step 4), with the list of its changes, before the launch question." \
    "the findings the review left after its second round, each with your answer, or «Codex не проверял: <причина>», when there are any;" \
    "The short plan is in front of the owner" "The owner decides. The options:"; do
    check "the start skill says «$want»" grep -qF -- "$want" "$START"
done
# shellcheck disable=SC2034 # read by the checks below (eval)
STEP2="$(awk '/^## 2\. / { f = 1 } /^## 3\. / { f = 0 } f' "$START")" STEP3="$(awk '/^## 3\. / { f = 1 } /^## 4\. / { f = 0 } f' "$START")"
# shellcheck disable=SC2034
STEP4="$(awk '/^## 4\. / { f = 1 } /^## 5\. / { f = 0 } f' "$START")" STEP5="$(awk '/^## 5\. / { f = 1 } /^## 6\. / { f = 0 } f' "$START")"
# shellcheck disable=SC2034
STEP6="$(awk '/^## 6\. / { f = 1 } /^## 7\. / { f = 0 } f' "$START")"
check "the mock-up before the ТЗ: step 2 makes no maket/ and copies no tz.md, step 3 draws maket/index.html, the ТЗ and the plan come from their templates in step 5, the review with the folder and the plan file in step 6" \
    eval 'contains "$STEP2" "mkdir -p \"\$W/docs/mvp\" \"\$R\"" && not contains "$STEP2" "docs/mvp/maket" && not contains "$STEP2" "templates/mvp/tz.md" &&
        contains "$STEP3" "docs/mvp/maket/index.html" && contains "$STEP4" "cp -n \"\$K/templates/mvp/short-plan.md\" \"\$W/docs/mvp/\"" &&
        contains "$STEP5" "cp -n \"\$K/templates/mvp/tz.md\" \"\$W/docs/mvp/\"" && contains "$STEP5" "cp -n \"\$K/templates/mvp/plan.md\" \"\$W/docs/mvp/\"" &&
        contains "$STEP6" "review-doc --request \"\$R/request.md\" --dir \"\$W/docs/mvp\" \"\$R/plan.json\"" &&
        not grep -qE "\"\\\$Q\" review-doc" <<<"$STEP2$STEP3$STEP4$STEP5"'
check "no review-doc before a showing: steps 2–5 run none, the showing says none comes before it" \
    eval 'not contains "$STEP3$STEP4" "review-doc" && contains "$STEP3" "No Codex review comes before a showing"'
others="$(grep -ohE 'maket/[^ `"»),;:]+' "$START" "$MVP_TEMPLATES"/*.md | grep -vx 'maket/index.html' || true)"
check "maket/ is one page: the skill and the templates name no file of maket/ but index.html${others:+: $(head -n 1 <<<"$others")}" [ -z "$others" ]
html="$(grep -ohE '[^ `(]*\.html' "$START" "$MVP_TEMPLATES"/*.md | grep -vxE 'index\.html|(.*/)?maket/index\.html' || true)"
check "no other .html page of a mock-up in the skill and the templates${html:+: $(head -n 1 <<<"$html")}" [ -z "$html" ]
SKILL_HOSTS="$(grep -oE 'the font and CDN hosts of the design \([^)]*\)' "$START" | head -n 1 | sed -E 's/.*\((.*)\)/\1/' | tr -d ' ' | tr ',' '\n' | LC_ALL=C sort | paste -sd ' ')"
# The hosts the mock-up may load from: those the review browser of the kit let through before Orca's browser took its
# place (its allow-list is gone, the page keeps it as its own rule).
check "the mock-up loads only from the font and CDN hosts of its own rule, over https ($SKILL_HOSTS)" \
    eval '[ "$SKILL_HOSTS" = "cdn.jsdelivr.net cdn.tailwindcss.com cdnjs.cloudflare.com code.jquery.com fonts.googleapis.com fonts.gstatic.com unpkg.com" ] && grep -qF "Anything external only over https from the font and CDN hosts of the design" "$START"'
for gone in "TMPDIR=/tmp" "keeps a socket" "the review browser lets through" "the review blocks every other host" "in a browser of its own"; do
    check "the start skill no longer says «$gone»: Orca's browser has no socket of the kit's own and no allow-list" not grep -qF -- "$gone" "$START"
done
for gone in "Claude Design" "Artifact read" "Claude page" "canvas" "Artifact tool"; do
    check "the start skill names no «$gone»" not grep -qiF -- "$gone" "$START"
done
check "no Artifact tool of Claude in the start skill: «Artifact» only as Orca's «Settings → Artifacts»" \
    eval '[ -z "$(grep -oE "\bArtifact\b" "$START")" ]'
for want in "tz.md|## Экраны" "tz.md|- Состояния не на макете: пусто — <…>; загрузка — <…>; ошибка — <…>" \
    "tz.md|- Переходы: <элемент> → «<экран>»." "tz.md|Экраны: «<экран>». Функции: Ф<n>." \
    "tz.md|Каждый экран макета \`maket/index.html\` — под его названием на макете; экрана, которого нет на макете, в MVP нет." \
    "tz.md|Критерии приёмки — только по главным сценариям макета." "tz.md|Владельцу на утверждение ТЗ не выносится" \
    "plan.md|Кадры макета: \`maket/index.html\` «<название кадра>»." "plan.md|Критерии приёмки (только по главным сценариям макета, как в ТЗ):" \
    "decisions.md|«Макет и план: утверждаю»" "decisions.md|Ревью — не больше 2 раундов" \
    "short-plan.md|показывает владельцу артефактом Orca без ревью"; do
    check "templates/mvp/${want%%|*} has «${want#*|}»" grep -qF -- "${want#*|}" "$MVP_TEMPLATES/${want%%|*}"
done
check "templates/mvp/ name no Fable: the start skill has no step with Fable" not grep -qF "Fable" "$MVP_TEMPLATES/tz.md" "$MVP_TEMPLATES/plan.md" "$MVP_TEMPLATES/decisions.md" "$MVP_TEMPLATES/short-plan.md"
check "templates/mvp/tz.md has no section «Макет» of HTML pages" not grep -qx "## Макет" "$MVP_TEMPLATES/tz.md"
check "templates/mvp/ hold no link: the links of Orca artifacts are public and never go into docs/mvp/" \
    not grep -qiE "https?://" "$MVP_TEMPLATES/tz.md" "$MVP_TEMPLATES/plan.md" "$MVP_TEMPLATES/decisions.md" "$MVP_TEMPLATES/short-plan.md"
# docs/autopilot.md and README describe the same order (their paragraphs wrapped: read as one line).
DOCS_ORDER="$(flat_of "$KIT_ROOT/docs/autopilot.md" '^## Навык старта$' '^## ')"
for want in "Рассказ владельца — до любого макета, обычным сообщением в чате, без вопросов с вариантами сессии" \
    "Навык переспрашивает только непонятное; четырёх блоков вопросов с вариантами сессии до макета нет." \
    "2–3 варианта главного сценария, заметно разных сценарием и видом, на одной странице \`maket/index.html\`; в каждом 3–5 главных экранов на ширинах 390 и 1440 с кликабельными переходами" \
    "Показ — артефакт Orca (HTML), без ревью Codex. Владелец выбирает вариант или говорит, что взять из каждого; дальше на странице — один вариант, его правки — новой версией без ревью по той же ссылке." \
    "Вопрос «Макет и план: утверждаю?»" \
    "ТЗ и подробный план — после «Макет и план: утверждаю», для агентов: владельцу они на утверждение не выносятся и не показываются; ни ТЗ, ни план не добавляют экранов и сценариев, которых нет на макете." \
    "Критерии приёмки — в ТЗ и в плане — только по главным сценариям макета; редкие случаи (сбои внешних API, лимиты запросов, сроки хранения) в критерии приёмки не входят и сценариев стенда не требуют" \
    "Не больше 2 раундов, шага с Fable в навыке старта нет; после второго \`VERDICT: changes\` оставшиеся замечания с ответами автора идут владельцу в вопрос о запуске — решает он." \
    "Перенесённые материалы (документы, Figma, макеты) и прежние \`docs/mvp/\` базовой ветки — источник вариантов макета (п. 3)" \
    "У MVP без экранов (API, бот) варианты показывают ход главного сценария запросами и ответами или сообщениями." \
    "| \`short-plan.md\` | короткий план к выбранному варианту, простыми словами: задачи MVP по строке, первый сценарий и что владелец увидит после него"; do
    check "docs/autopilot.md, «Навык старта», says «$want»" contains "$DOCS_ORDER" "$want"
done
DOCS_HEAD="$(flat_of "$KIT_ROOT/docs/autopilot.md" '^# Автопилот MVP$' '^## План MVP')"
for want in "Автопилот доводит новый проект от утверждённых владельцем макета и короткого плана до готового MVP" \
    "Навык старта в сессии Claude в Orca начинает с рассказа владельца" "После «Макет и план: утверждаю» и «да» на вопрос о запуске" \
    "- Сначала макет, потом ТЗ (04.12.2026, #69):"; do
    check "docs/autopilot.md, its head, says «$want»" contains "$DOCS_HEAD" "$want"
done
README_ORDER="$(tr '\n' ' ' <"$KIT_ROOT/README.md" | tr -s ' ')"
for want in "Приняты 4.12.2026 (#69, старт MVP: сначала рассказ владельца и варианты макета, ТЗ — после и для агентов;" \
    "Навык начинает с рассказа владельца (как он пользуется продуктом, похожие продукты, скрины — только образец) и показывает 2–3 кликабельных варианта главного сценария" \
    "Режим для нового проекта: после утверждённых владельцем макета и короткого плана" \
    "| \`templates/mvp/\` | \`short-plan.md\`, \`tz.md\`, \`plan.md\`, \`decisions.md\`"; do
    check "README says «$want»" contains "$README_ORDER" "$want"
done

echo "# the interface technology: the start skill asks and fixes it, the coordinator never chooses it"
STEP2="$(section_of "$START" '^## 2\. ' '^## ')" STEP3="$(section_of "$START" '^## 3\. ' '^## [0-9]')"
STEP5="$(section_of "$START" '^## 5\. ' '^## ')"
SPEC5="$(section_of "$START" '^### The specification$' '^##')" PLAN5="$(section_of "$START" '^### The plan$' '^##')"
START_RULES="$(section_of "$START" '^## Rules$' '^## ')"
# The question of the interface technology stays, after the owner's story and before the mock-up.
for want in "**The interface technology.** Before the variants of step 3 read the project's package files — \`composer.json\`, \`package.json\` and the other manifests of its package managers — and its README, looking for an installed UI framework or admin-panel package: one that brings ready screens, panels, tables or forms of its own look" \
    "Check every candidate by the dependencies and the code before asking anything: it counts only as a dependency of the application itself, not only of a build tool, the tests or an internal preview page." \
    "Only a package that passes this check makes the session ask — after the story, before the mock-up, in an AskUserQuestion call of its own, as the start always did — what the screens of the MVP are built on. The options come from those packages and say what each gives and how the mock-up looks" \
    "«Экраны на <пакет>: <что он даёт — панель, таблицы, формы, вход>; макет — в его стандартном виде»" \
    "«Свои страницы проекта (<шаблоны или фреймворк страниц из файлов пакетов>); макет — свой вид»" \
    "A question takes 2–4 answers: up to three such packages — an option for each and one for the project's own pages; more — the question names them all in its text, its options are three of them and the project's own pages, and the owner picks any other named one under «Other»." \
    "An answer of the owner's own under «Other» — for example the package's tables and forms with the project's own navigation — is kept as it is." \
    "The answer, verbatim in \`decisions.md\` as every answer, fixes the technology of the mock-up (step 3), the ТЗ and the plan (step 5)." \
    "A project without such a package gets no such question: the stack is the project's, as before." \
    "In a project with such a package (checked as above), a fork of the interface technology the session notices later — while drawing the mock-up or writing the ТЗ or the plan" \
    "is the owner's as well: ask it (AskUserQuestion), its answer verbatim into \`decisions.md\` and into the documents as above. Never settle it yourself, and never leave it to the implementer of a task." \
    "Any other gap, in any project, goes to the owner as a short question: never a guess."; do
    check "the start skill's step 2 says «$want»" contains "$STEP2" "$want"
done
# Only a package the check confirmed is asked about, never a doubt.
for gone in "In doubt whether a package is one of these, ask." "several such packages — an option for each" \
    "or one the dependencies and the code leave in doubt" "a follow-up question offers the packages" "first their kinds"; do
    check "the start skill's step 2 no longer says «$gone»" not contains "$STEP2" "$gone"
done
TECH_LINE="$(grep -nF "**The interface technology.**" "$START" | cut -d: -f1)" STORY_LINE="$(grep -nF "**The owner's story** comes first" "$START" | cut -d: -f1)"
VARIANTS_LINE="$(grep -nx "## 3. The variants of the mock-up" "$START" | cut -d: -f1)"
check "the question comes once, in step 2, after the story and before the variants of the mock-up (lines $STORY_LINE, $TECH_LINE, $VARIANTS_LINE)" \
    eval '[ "$(grep -cF "**The interface technology.**" "$START")" = 1 ] && [ -n "$STORY_LINE" ] && [ -n "$VARIANTS_LINE" ] &&
        [ "$STORY_LINE" -lt "$TECH_LINE" ] && [ "$TECH_LINE" -lt "$VARIANTS_LINE" ]'
for want in "the interface technology, when step 2 asked about it — the owner's answer — in «Платформы, языки и сроки» of \`tz.md\`;" \
    "No design of the code beyond what the owner decided: the stack is the project's (its README and package files). What the screens are built on is the owner's answer of step 2 when there was one, never the session's choice and never left open."; do
    check "the start skill's step 5 (the ТЗ) says «$want»" contains "$SPEC5" "$want"
done
# The mock-up follows the owner's answer: the look the owner chose, on the package's parts too; the stock look only
# where the owner left it to the package.
for want in "- Each screen as the interface technology of step 2 decides it: the look the owner chose wherever the owner chose one — for the parts the package builds too, such as a setting of its menu —, and what the owner left to an installed UI framework or admin-panel package in its stock look, as the package shows it out of the box, so that the mock-up shows what the package gives;" \
    "Without that answer (no such package), a look of their own, as before."; do
    check "the start skill's step 3 (the mock-up) says «$want»" contains "$STEP3" "$want"
done
for gone in "screens on an installed UI framework or admin-panel package drawn in its stock look — its layout, navigation" \
    "what the owner's answer puts on an installed UI framework or admin-panel package — the whole screen, or only its parts"; do
    check "the start skill's step 3 no longer draws in the stock look what the owner set otherwise: «$gone»" not contains "$STEP3" "$gone"
done
for want in "- The interface technology, when the ТЗ names it (step 2): the \`what\` of every task with screens names it as the owner decided — what its screens and their parts are built on" \
    "never leaves it to the implementer; «Сводка» of \`plan.md\` names it too." \
    "A fork of it the owner has not decided is asked first (step 2), never written into the plan as the session's own choice."; do
    check "the start skill's step 5 (the plan) says «$want»" contains "$PLAN5" "$want"
done
check "steps 3 and 5 ask no question of the interface technology anew" not contains "$STEP3$STEP5" "makes the session ask"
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
    eval 'contains "$PLAN_TASK" "Кадры макета: \`maket/index.html\` «<название кадра>».
  Технология интерфейса: <у задачи с экранами — из ТЗ, как решил владелец; когда ТЗ её не называет, строки нет>."'
check "templates/mvp/decisions.md: the question of an entry keeps the substance of an advice the owner answered" \
    eval 'grep -qF "совет сессии, на который ответил владелец, — с сутью: что именно он предлагал и что обещал, а не" "$MVP_TEMPLATES/decisions.md" && grep -qF "одно название;" "$MVP_TEMPLATES/decisions.md"'
# The agent of a task: a choice of technology the docs do not fix is a question (step 2), never its own — a choice
# between installed packages too; a detail within the way of building fixed is its own.
COORD2="$(section_of "$SKILL" '^### 2\. ' '^### ')" COORD4="$(section_of "$SKILL" '^### 4\. ' '^### ')"
COORD5="$(section_of "$SKILL" '^### 5\. ' '^### ')" COORD6="$(section_of "$SKILL" '^### 6\. ' '^### ')"
COORD9="$(section_of "$SKILL" '^### 9\. ' '^### ')"
for want in "- **A choice of technology is never yours.** A choice of technology is what a screen or a part of the application is built on — an installed framework or package, another installed one, or the project's own code — and whether a stock part of an installed package (its panel, a screen) is kept, replaced or removed" \
    "for example, which of two installed packages a new section is built on, an installed UI framework or admin-panel package or the project's own pages, whether the package's stock panel goes." \
    "A detail within the way of building that is already fixed — such as the setting of a filter of a stock table — is yours." \
    "When the task needs a choice of technology that the issue and the docs — for a task of an MVP also \`docs/mvp/\`: the ТЗ, the plan and \`decisions.md\` — do not fix, it is such an ambiguity." \
    "Do not settle it yourself, however clear the answer looks: block (step 9) with the question and the options the project offers" \
    "under the autopilot Fable decides it (\`question\`, [references/autopilot.md](references/autopilot.md)) and the decision goes into the MVP's log." \
    "The same when you notice such a choice later, while you write the code." \
    "Build only on what the issue, the docs or a recorded answer — the issue author's comment, or «🤖 Решение по #<N>» — fixed."; do
    check "SKILL.md step 2 says «$want»" contains "$COORD2" "$want"
done
check "SKILL.md step 2: the choice of technology right after the rule of ambiguities, as one of them" \
    eval 'grep -A1 -F "If the task is ambiguous in a way the docs do not settle, block (step 9) with a precise question instead of guessing." <<<"$COORD2" | grep -qF -- "- **A choice of technology is never yours.**"'
check "SKILL.md step 4 (the code) builds a choice of technology only as the issue, the docs or a recorded answer fixed it" \
    contains "$COORD4" "- **Scope** — the concrete result, derived from the issue and the docs; a choice of technology only as they or a recorded answer fixed it (step 2), never your own."
check "SKILL.md step 9 blocks on a choice of technology the docs do not fix" \
    contains "$COORD9" "a question the issue and docs cannot answer (a choice of technology they do not fix too, step 2);"
for want in "| a question the issue and docs cannot answer (step 2, or one you meet while you write the code), a choice of technology they do not fix included | Fable decides (\`question\`, below)." \
    "- A choice of technology the plan did not fix (SKILL step 2 — what a screen or a part of the application is built on: an installed package, another installed one, or the project's own code; whether a stock part of an installed package is kept, replaced or removed) is a \`question\` for Fable like any other, never settled by you" \
    "You build by Fable's decision as \`decide\` logged it, never by a choice of your own; with the limits of every \`question\` — the \`owner_only\` rule, looping."; do
    check "references/autopilot.md says «$want»" grep -qF -- "$want" "$KIT_ROOT/skill/agent-queue/references/autopilot.md"
done

echo "# the skill of one agent per task (#54): claim to merge in one session, no implementer, no reviewer, the self-check"
for want in "One agent — a Claude session — does one issue from the claim to the merge" \
    "No other agent works on the task: no implementer, no reviewer, no review rounds." \
    "- **One agent does the task.** The task agent writes the code and the tests, runs them, checks its work and merges it itself. Never start another agent for the task — no Orca worker (\`orca orchestration worker-start\`), no implementer, no Codex or other reviewer, no sub-agent that writes code or reviews it. The one agent the starting session starts is the task agent (step 1)" \
    "- **Queue commands: the installed version, from the main checkout.**" \
    "runs as \`(cd -- \"<M>\" && \"\$Q\" <command> …)\`: \`\"\$Q\"\` is \`~/.local/bin/agent-queue\`, the activated version, never \`bin/agent-queue\` of a worktree; in the worktree you run only the task's code and tests. The same in a task of agent-queue-kit itself, whose worktree runs only its own \`tests/\`." \
    "Any other prompt — the automation's, an entry session's «сразу» — makes you the starting session: Start, then step 1; you start the one task agent and no implementer or reviewer." \
    "The task's worktree is made by Orca together with its agent (\`orca worktree create … --setup skip --agent claude\`): Orca runs no setup there and starts the agent at once. The agent runs the project's setup of its worktree itself — \`agent-queue worktree-setup\`: the command \`worktree_setup\` of the project's \`.agent-queue/config.json\`, synchronously, with its exit code — once it has taken the task over and checked its points and its picture, and does no work of the task before it ended with exit 0." \
    "and the setup's command is the kit's own, the key \`worktree_setup\` of the config, apart from Orca: the kit reads neither \`orca.yaml\` nor Orca's settings for it.)" \
    "- **The starting session** is a session in the main checkout: the run of the Orca automation «<project>: очередь агентов», or an entry session that takes a queued issue «сразу» (the entry rule: a Claude session in an Orca terminal claims it and starts its one task agent, as the automation does). It claims the issue, makes sure no agent of it works, starts the task agent — step 1 — and ends. It never works on the task." \
    "- **The task agent** is the session Orca starts in the task's worktree with the prompt «Ты агент задачи #<N> очереди этого проекта, тебя запустил <id>. …». It takes the task over from the session that started it, checks the task's points and picture and runs the setup of its worktree — step 1b — and does the task, steps 2 to 9, alone, from its worktree, from the claim to the merge."; do
    check "SKILL.md says «$want»" grep -qF -- "$want" "$SKILL"
done
mapfile -t STARTS < <(grep -nE 'orchestration (worker-start|run-create|check --wait)|--agent (codex|claude)|agent launch|review-check|review-r<k>|Codex reviews|Implement #|Review #' "$SKILL" "$ADAPTER" "$KIT_ROOT/skill/agent-queue/references/autopilot.md" \
    | grep -vF -e 'Never start another agent for the task' -e '(`orca worktree create … --setup skip --agent claude`)' -e '  --no-parent --agent claude --surface terminal --prompt "$P"' || true)
check "the skill, the adapter and the autopilot reference start no worker, implementer or reviewer and read no review — the one agent they start is the task agent, with its worktree${STARTS[0]:+: ${STARTS[0]}}" [ "${#STARTS[@]}" = 0 ]
check "the adapter starts exactly one agent, Claude, in one place: «Start the task agent»" \
    eval '[ "$(grep -c -- "--agent claude" "$ADAPTER")" = 1 ] && [ "$(grep -c -- "--agent " "$ADAPTER")" = 1 ]'
mapfile -t LOCAL_Q < <(grep -nE '(^|[^.])bin/agent-queue|"\$Q" [a-z-]+' "$SKILL" | grep -vE '\(cd -- "<M>" && "\$Q"|\(cd -- "\$M" && "\$Q" config\)|`"\$Q" config` prints|Q="\$HOME/.local/bin/agent-queue"|`"\$Q"` is `~/.local/bin/agent-queue`|never `bin/agent-queue`|^[0-9]+:"\$Q" [a-z-]+ |^[0-9]+:"\$Q" (claim|owner|salvage|block|release|merge-lock|test-result|self-check|merge|sync-main|after-merge-done|sync-open|enqueue|list|autopilot)|`"\$Q" self-check <N>`|`"\$Q" list`|`"\$Q" finish` checks that the task is merged' || true)
check "every queue command of SKILL.md runs as (cd -- \"<M>\" && \"\$Q\" …), never bin/agent-queue of a worktree${LOCAL_Q[0]:+: ${LOCAL_Q[0]}}" [ "${#LOCAL_Q[@]}" = 0 ]
STEP2_LINE="$(grep -nF '**The points of the task** — read in step 1b, item 3, before the setup of your worktree' "$SKILL" | cut -d: -f1)" STEP3_LINE="$(grep -nx '### 3. Your worktree' "$SKILL" | cut -d: -f1)"
check "the points of the task are read in step 1b, before the setup and any work in the worktree; step 2 says how (lines $STEP2_LINE, $STEP3_LINE)" \
    eval '[ -n "$STEP2_LINE" ] && [ -n "$STEP3_LINE" ] && [ "$STEP2_LINE" -lt "$STEP3_LINE" ]'
for want in '`(cd -- "<M>" && "$Q" self-check <N>) > <S>/points.json`' \
    "Exit 4: the task has no points — **before any other work** block (step 9) with «🤖 В задаче нет раздела «Готово, когда» (у задачи MVP — «Критерии приёмки»): без пунктов самопроверки задачу не веду." \
    "— always the owner's, under the autopilot too."; do
    check "SKILL.md step 2 says «$want»" contains "$COORD2" "$want"
done
for want in '1. `(cd -- "<M>" && "$Q" self-check <N>) > <S>/self-check.json`: the points and the picture in force of the task now' \
    "for every point \`met\` — \`true\` only when you checked it, and \`evidence\` — how: the test that proves it (\`тест <file>::<name>\`), the command and what it showed, or what you viewed." \
    "With a picture in force (\`picture\` not null): open it again as the adapter's «How to open the link» says, and compare the result with what its part for this task shows" \
    "Leave its \`heading\`, \`link\`, \`id\` and \`section\` as \`self-check\` printed them: the comparison names the section in force whole." \
    "A point not met, or one you cannot check (the task asks for what cannot be shown here, the point contradicts another or the code), is never written as met: block (step 9) with the point, what you did and found, and the exact question — under the autopilot too: a point not met is the owner's — Fable never decides it." \
    '4. `(cd -- "<M>" && "$Q" self-check <N> <S>/self-check.json) > <S>/self-check.md`.' \
    "printed the section «Самопроверка» of the PR body — every point and how it was checked, the comparison with the picture, the full run — in the format the owner approved." \
    "<the contents of <S>/self-check.md, unchanged: the section «## Самопроверка»>"; do
    check "SKILL.md step 5 (the self-check) says «$want»" contains "$COORD5" "$want"
done
check "the PR body template has no section «Ревью» any more" not grep -qx '## Ревью' "$SKILL"
for want in "equals the \`sha\` of your self-check, that is the tested SHA (\`merge\` checks its full green run): go to 4." \
    "and the self-check again at the new SHA (step 5: a self-check of the old SHA is refused); then start step 6 again. There is no review of a conflict resolution: the full run and the self-check of the new commit decide." \
    'Q="$HOME/.local/bin/agent-queue"; (cd -- "<M>" && "$Q" merge "<owner>" <N> <tested SHA> <S>/self-check.json <S>/pr-body.md); echo "merge-exit=$?"' \
    "\`self-check\` — the self-check is of another SHA (a commit or a rebase after it: the full run and the self-check again), a point or the picture in force changed in the task meanwhile (step 5 anew), or the PR body does not hold its list (step 4 here);"; do
    check "SKILL.md step 6 (the merge) says «$want»" contains "$COORD6" "$want"
done
for gone in "reviewer" "review round" "reviewed" "\`review\`"; do
    check "SKILL.md step 6 no longer says «$gone»" not contains "$COORD6" "$gone"
done
for want in "Use when: a setup of your worktree that failed, or a config without \`worktree_setup\` (step 1b); a task without points (steps 1b and 2);" "a point of the self-check not met or not checkable (step 5);" \
    "(a task without points and a point of the self-check not met are always blocked;"; do
    check "SKILL.md step 9 says «$want»" contains "$COORD9" "$want"
done
check "SKILL.md step 9 hands no task over to splitting" not contains "$COORD9" "splitting"

# docs/autopilot.md and README say the same (their paragraphs wrapped: read as one line).
DOCS_START="$(flat_of "$KIT_ROOT/docs/autopilot.md" '^## Навык старта$' '^## ')"
DOCS_COORD="$(flat_of "$KIT_ROOT/docs/autopilot.md" '^## Агент задачи под автопилотом$' '^## ')"
for want in "UI-фреймворк или пакет админ-панели — с готовыми экранами, панелями, таблицами или формами своего вида" \
    "сессия сначала проверяет его по зависимостям и коду: считается только зависимость самого приложения, а не только сборки, тестов или внутренней страницы предпросмотра." \
    "Только для пакета, прошедшего проверку, после рассказа и до макета — вопрос о технологии интерфейса, как и раньше: на чём строятся экраны MVP." \
    "В вопросе 2–4 ответа: до трёх пакетов — вариант на каждый и свои страницы; больше — текст вопроса называет все, варианты — три из них и свои страницы, любой другой названный пакет владелец выбирает через «Other»" \
    "Свой ответ владельца (например, таблицы и формы пакета при своей навигации проекта) остаётся как есть." \
    "Без такого пакета вопроса нет," "Ответ закрепляет технологию на макете, в ТЗ и в плане." \
    "В проекте с таким пакетом развилку технологии, которую сессия заметила позже" "любой другой пробел в любом проекте — коротким вопросом, никогда не догадкой." \
    "Каждый экран — по решению владельца о технологии: вид, который выбрал владелец, — везде, где он его выбрал, и у частей, которые строит пакет (например, настройка его меню), а то, что владелец оставил установленному UI-фреймворку или пакету админ-панели, — в стандартном виде пакета" \
    "называет её, как решил владелец, а сводка плана — тоже; исполнителю выбор не оставляется." \
    "Совет сессии, на который владелец ответил, записывается с сутью"; do
    check "docs/autopilot.md, «Навык старта», says «$want»" contains "$DOCS_START" "$want"
done
for want in "на каком из двух установленных пакетов делать новый раздел" \
    "агент не делает сам (шаг 2 навыка): это вопрос, как другие неясности." \
    "Подробность внутри уже закреплённого способа (например, настройка фильтра стандартной таблицы) — дело агента." \
    "Под автопилотом такой выбор решает Fable с записью в журнал #E, без автопилота задача блокируется вопросом владельцу; агент строит по записанному решению." \
    "Ревью кода под автопилотом нет, как и без него: ни раундов ревью, ни разбора ревью Fable, ни раунда после ребейза." \
    "3 неудачи одного шага и повторный конфликт ребейза после новой попытки — остановка для владельца." \
    "Приёмка MVP (Codex на стенде, \`review-app\`, потом владелец) не меняется."; do
    check "docs/autopilot.md, «Агент задачи под автопилотом», says «$want»" contains "$DOCS_COORD" "$want"
done
README_FLAT="$(tr '\n' ' ' <"$KIT_ROOT/README.md" | tr -s ' ')"
for want in "Приняты 23.11.2026 (#37, технология интерфейса" "проверенный по зависимостям и коду), навык спрашивает, на чём строить экраны" \
    "закрепляют макет (вид, который выбрал владелец, — и у частей пакета; то, что он оставил пакету, — в стандартном виде пакета)" \
    "на каком из двух пакетов делать новый раздел" "подробность внутри закреплённого способа (настройка фильтра стандартной таблицы) — дело агента" \
    "Своего выбора агент не делает, а спрашивает; под автопилотом MVP такой вопрос решает Fable (\`question\`) с записью в журнал MVP, и агент строит по записанному решению."; do
    check "README says «$want»" contains "$README_FLAT" "$want"
done

echo "# the start skill: every showing an Orca artifact, run by the Orca executable"
for want in "\`O\` is the Orca executable — \`ORCA_CLI_COMMAND\` when it is set (Orca sets it in its terminals), otherwise \`orca-ide\`; never a bare \`orca\`: on Linux outside an Orca terminal that is GNOME's screen reader." \
    "the first showing meets its refusal (step 3)" \
    "Exit 1, \`Orca FAILED\` under Orca's answer: naming \`sharing_unavailable_on_host\` — a headless Orca server, with no Orca account to publish from: tell the owner to run \`/agent-queue-start\` from the Orca desktop app, and stop." \
    "No Codex review comes before a showing; what goes out is a commit of \`W\`, byte for byte, with no edit between that commit and the publishing: the owner's answer refers to that commit." \
    "Orca records a shared file by its path: a showing updates the artifact Orca has a record of, and shares the file only when Orca has none — so the link stays the same." \
    "A share makes the public artifact first and records the path after it: one cut off in between leaves a public link Orca has no record of — the next share of the path finishes it, at the same link with no second artifact, but \`unshare\` does not see it." \
    "So before a share the block marks it as started (\`\$R/sharing/<file>\`, the write checked), and the take-down (step 7) counts a marked file without Orca's record as unconfirmed, never as not published." \
    "also one a filter or a line-end conversion of the project's \`.gitattributes\` hides from git" \
    "a share cut off (Orca stopped or the connection broke during it): its mark stays; run the block once more — Orca's next share of the path finishes the one cut off, at the same link with no second artifact." \
    "Exit 1, \`ERROR:\` — git failed, or the mark could not be written: nothing published" \
    "Exit 0, \`updated:\` or \`shared:\` — Orca's JSON above it names the public link (\`result.shareUrl\`)" \
    "Exit 4, \`NOT COMMITTED:\` — nothing goes out but the commit noted" "such a file goes in with \`git -C \"\$W\" add -f\`" \
    "Exit 2, \`FAILED:\` — Orca's error above it names the reason" "Exit 1, \`ERROR:\` — git failed" \
    "\`artifact_sharing_disabled\`: publishing is off in this Orca, and only the owner turns it on — tell them to enable Settings → Artifacts → «Allow publishing public artifact links» and wait for their word; then run the block once more. Never retry it in a loop." \
    "\`sharing_unavailable_on_host\`: a headless Orca server — tell the owner to run the start from the Orca desktop app, and stop" \
    "an update that finds the artifact gone (the owner deleted it in Orca's artifacts panel)" \
    "the skill gives it to the owner in the chat, never writes it into \`docs/mvp/\`, an issue or a commit" \
    "Take the links down: after the answer to the launch question and before the worktree goes. Orca finds an artifact by the path of its file, so every path of a showing is taken down, whatever was published — \`tz.md\` and \`plan.md\` too: an earlier version of this skill showed them, and a start it began may have shared them; a file Orca has no record of counts as not published only when no share of it was started — its mark (step 3) is not there, and \`\$R/sharing\` can be read." \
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
    eval 'contains "$(awk "/^## 1\\. /{f=1} /^## 2\\. /{f=0} f" "$START")" sharing_unavailable_on_host && contains "$STEP3" sharing_unavailable_on_host && contains "$STEP3" artifact_sharing_disabled'
# shellcheck disable=SC2034 # read by the checks below (eval)
STEP7="$(awk '/^## 7\. / { f = 1 } /^## 8\. / { f = 0 } f' "$START")"
# lines_of <text>: the numbers of the lines of step 7 that hold the text.
lines_of() { { grep -nF -- "$1" <<<"$STEP7" || true; } | cut -d: -f1 | paste -sd ' '; }
DOWN_LINES="$(lines_of 'Take the links down' | cut -d' ' -f1) $(lines_of '"$O" artifacts unshare' | cut -d' ' -f1)"
ASK_LINE="$(lines_of "«Запустить MVP под автопилотом?»" | cut -d' ' -f1)"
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
    'Exit 2: an agent of the queue holds the merge lock — run it again in a minute.' \
    'tell the owner and give the key as text to add by hand' \
    'The launch goes on either way: without the key the driver blocks the «MVP» issue at the acceptance until the owner adds it.'; do
    check "the start skill says «$want»" grep -qF -- "$want" "$START"
done
check "the stand check and the driver are for «Да» only: «В обычную очередь» needs neither" \
    grep -qF '«В обычную очередь» needs neither.' "$START"

echo "# the stand's setup leaves no file of another user in the worktree: the start skill, README, docs/autopilot.md"
# The driver runs the full tests after setup as the queue's user and removes the worktree of the acceptance without
# root; the kit checks no owner of a file, so the texts say it to the start skill and to the owner.
for want in '- `setup` leaves no file of another user in the worktree: a command that writes into the worktree as another user — such as a front-end build in a container that runs as root — never goes into `setup`, and the front-end build goes into `setup` only when it runs as the queue'"'"'s user.' \
    'After `setup` the driver runs the project'"'"'s full tests in that worktree as the queue'"'"'s user, and the worktree of the acceptance is removed later without root: a file of another owner makes the tests fail (`EACCES`) and keeps the worktree from being removed.'; do
    check "the start skill, in its rule for setup, says «$want»" contains "$(section_of "$START" '^### The stand of the acceptance$' '^###? ')" "$want"
done
SETUP_RULE="$(grep -n -- '- `setup` leaves no file of another user in the worktree' "$START" | cut -d: -f1 || true)"
BUILD_RULE="$(grep -n -- '- `setup` prepares a new worktree at `origin/<base>`' "$START" | cut -d: -f1 || true)"
check "the start skill: the rule on the user of setup comes right after the rule that setup builds the front-end assets (lines $BUILD_RULE, $SETUP_RULE)" \
    eval '[ -n "$BUILD_RULE" ] && [ "$SETUP_RULE" = "$((BUILD_RULE + 1))" ]'
NO_OTHER_USER='`setup` не должен оставлять в worktree файлов другого пользователя (например, root из контейнера, в котором собирается фронтенд): после него драйвер запускает полные тесты проекта от пользователя очереди, а worktree приёмки потом удаляется без прав root'
README_APP="$(section_of "$KIT_ROOT/README.md" '^## Настройки проекта' '^## ' | awk '/^- `autopilot.app` — / { f = 1 } f && /^- / && !/^- `autopilot.app` — / { exit } f' | tr '\n' ' ' | tr -s ' ')"
check "README, «Настройки проекта», autopilot.app: setup leaves no file of another user, and why" contains "$README_APP" "$NO_OTHER_USER"
DOCS_SETUP_ROW="$(section_of "$KIT_ROOT/docs/autopilot.md" '^### Стенд: `autopilot.app`$' '^###? ' | grep -- '^| `setup` | нет |' || true)"
check "docs/autopilot.md, «Стенд: autopilot.app», the row of setup: setup leaves no file of another user, and why" contains "$DOCS_SETUP_ROW" "$NO_OTHER_USER"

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

# The showing: the block of step 3, its placeholders filled, in a worktree of mvp/spec with docs/mvp/ committed.
SHOW_BLOCK="$(block_with '"$O" artifacts share')"
check "step 3 has the showing block" eval 'contains "$SHOW_BLOCK" "W=\"<cache>/mvp-spec\"; R=\"<cache>/mvp-start\"; $O_LINE; F=\"<file>\"; C=\"<commit>\""'
SC="$T/start-cache" SW="$T/start-cache/mvp-spec" SR="$T/start-cache/mvp-start"
mkdir -p "$SW/docs/mvp" "$SR"
git init -q -b mvp/spec "$SW"
printf '# Короткий план MVP: Запись в кофейню\n\n1. Запись на время.\n' >"$SW/docs/mvp/short-plan.md"
git -C "$SW" add docs
git -C "$SW" commit -q -m "короткий план — показ 1"
# show <file> <commit> [<cache>]: the showing block filled for them.
show() { local b="${SHOW_BLOCK//<cache>/${3:-$SC}}"; b="${b//<file>/$1}"; printf '%s' "${b//<commit>/$2}"; }
# shown_as <slug> <commit> <file>: the public artifact shows the file of the commit, byte for byte.
shown_as() { cmp -s "$OB/state/artifacts/$1" <(git -C "$SW" show "$2:docs/mvp/$3"); }
# marks: the names of the marks of shares started, on one line.
marks() { if [ -d "$SR/sharing" ]; then find "$SR/sharing" -mindepth 1 -maxdepth 1 -printf '%f\n' | LC_ALL=C sort | paste -sd ' '; fi; }
R1="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show short-plan.md "$R1")" ORCA_CLI_COMMAND="$SHIM"
check "the first showing of short-plan.md: exit 0, an update Orca has no record for, then a share, marked as started first; the link in the output; the committed file public ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$(printf "%s\n" "$SHIM: artifacts update $SW/docs/mvp/short-plan.md --json" "$SHIM: artifacts share $SW/docs/mvp/short-plan.md --json")" ] && contains "$OUT" "\"shareUrl\": \"https://artifacts.example.invalid/a1\"" && [ "$(tail -n 1 <<<"$OUT")" = "shared: docs/mvp/short-plan.md" ] && [ "$(marks)" = short-plan.md ] && shown_as a1 "$R1" short-plan.md'
orca_run "$(show short-plan.md "$R1")" ORCA_CLI_COMMAND="$SHIM"
check "the next showing of short-plan.md: exit 0, an update of the same artifact, no second one ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/short-plan.md --json" ] && contains "$OUT" "artifacts.example.invalid/a1" && [ "$(tail -n 1 <<<"$OUT")" = "updated: docs/mvp/short-plan.md" ] && [ "$(created)" = 1 ]'
printf '\nПравка после коммита.\n' >>"$SW/docs/mvp/short-plan.md"
orca_run "$(show short-plan.md "$R1")" ORCA_CLI_COMMAND="$SHIM"
check "an edit after the commit, not committed: exit 4, «NOT COMMITTED», nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && contains "$OUT" "NOT COMMITTED: docs/mvp/short-plan.md is not the file of $R1, the commit to show: nothing published" && [ -z "$CALLS" ]'
git -C "$SW" commit -q -am "правка"
orca_run "$(show short-plan.md "$R1")" ORCA_CLI_COMMAND="$SHIM"
check "the edit committed, the earlier commit named: exit 4, nothing published ($CODE: $SAID)" eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ]'
# Names git cannot resolve to a commit (exit 1 of rev-parse --verify -q): a refusal, not an error of git.
for commit in HEAD "<commit>" mvp/spec deadbeefdeadbeef "$(git -C "$SW" rev-parse "HEAD^{tree}")"; do
    orca_run "$(show short-plan.md "$commit")" ORCA_CLI_COMMAND="$SHIM"
    check "«$commit» in place of the SHA of the commit shown: exit 4, nothing published ($CODE: $SAID)" eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ]'
done
R2="$(git -C "$SW" rev-parse HEAD)"
# A git that fails (exit 128) only where the block resolves the SHA of the commit shown, every other git call as usual.
ORCA_PATH="$OB/gitfail:$OB/bin:/usr/local/bin:/usr/bin:/bin" orca_run "$(show short-plan.md "$R2")" ORCA_CLI_COMMAND="$SHIM" \
    FAKE_GIT_FAIL="-C $SW rev-parse --verify -q $R2^{commit}"
check "git failing only on the resolution of the SHA shown: exit 1, «ERROR», never «NOT COMMITTED», nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "broken on purpose" && [ "$(tail -n 1 <<<"$OUT")" = "ERROR: git failed in $SW: nothing published" ] && not contains "$OUT" "NOT COMMITTED" && [ -z "$CALLS" ]'
orca_run "$(show short-plan.md "${R2:0:12}")" ORCA_CLI_COMMAND="$SHIM"
check "the edit shown by a short SHA of its commit: exit 0, updated at the same link, the new version public ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/short-plan.md --json" ] && [ "$(tail -n 1 <<<"$OUT")" = "updated: docs/mvp/short-plan.md" ] && shown_as a1 "$R2" short-plan.md'
# What git compares passes the project's .gitattributes, what Orca publishes is the bytes of the file. A clean filter
# that drops the lines «# local: …» on their way into git hides such a line added after the commit: git add (as every
# version commits) has nothing to commit, git status is clean, and git's hash of the file is the committed blob.
printf 'docs/mvp/*.md filter=droplocal\n' >"$SW/.gitattributes"
git -C "$SW" config filter.droplocal.clean "sed '/^# local:/d'"
git -C "$SW" config filter.droplocal.smudge cat
git -C "$SW" add .gitattributes
git -C "$SW" commit -q -m "фильтр проекта"
RF="$(git -C "$SW" rev-parse HEAD)"
printf '# local: строка, которой нет в коммите\n' >>"$SW/docs/mvp/short-plan.md"
git -C "$SW" add docs/mvp
# hidden_from_git <commit>: git status of docs/mvp/ is clean and git's hash of short-plan.md through the project's attributes
# is its blob in the commit — every check of git that applies them passes.
hidden_from_git() {
    [ -z "$(git -C "$SW" status --porcelain --untracked-files=all --ignored -- docs/mvp)" ] &&
        [ "$(git -C "$SW" hash-object -- docs/mvp/short-plan.md)" = "$(git -C "$SW" rev-parse "$1:docs/mvp/short-plan.md")" ]
}
orca_run "$(show short-plan.md "$RF")" ORCA_CLI_COMMAND="$SHIM"
check "an edit after the commit that a clean filter hides from git: exit 4, neither update nor share ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && hidden_from_git "$RF" && not cmp -s "$SW/docs/mvp/short-plan.md" <(git -C "$SW" show "$RF:docs/mvp/short-plan.md")'
# The committed bytes back, then git add as every version does (git status counts a file of another size changed until
# git add records it): with the same filter, the committed file is shown.
git -C "$SW" cat-file blob "$RF:docs/mvp/short-plan.md" >"$SW/docs/mvp/short-plan.md"
git -C "$SW" add docs/mvp
orca_run "$(show short-plan.md "$RF")" ORCA_CLI_COMMAND="$SHIM"
check "the committed bytes on disk again, the filter still on: exit 0, updated, the committed file public ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(tail -n 1 <<<"$OUT")" = "updated: docs/mvp/short-plan.md" ] && shown_as a1 "$RF" short-plan.md'
# Line ends: with the attribute text git keeps LF, so the file written again with CRLF after the commit is no change
# to git.
git -C "$SW" config --remove-section filter.droplocal
printf 'docs/mvp/*.md text\n' >"$SW/.gitattributes"
git -C "$SW" add .gitattributes
git -C "$SW" commit -q -m "атрибуты проекта"
RE="$(git -C "$SW" rev-parse HEAD)"
sed -i 's/$/\r/' "$SW/docs/mvp/short-plan.md"
git -C "$SW" add docs/mvp 2>/dev/null
orca_run "$(show short-plan.md "$RE")" ORCA_CLI_COMMAND="$SHIM"
check "line ends changed after the commit, which the attribute text hides from git (CRLF on disk, LF in the blob): exit 4, neither update nor share ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && hidden_from_git "$RE" && not cmp -s "$SW/docs/mvp/short-plan.md" <(git -C "$SW" show "$RE:docs/mvp/short-plan.md")'
git -C "$SW" cat-file blob "$RE:docs/mvp/short-plan.md" >"$SW/docs/mvp/short-plan.md"
git -C "$SW" rm -q .gitattributes
git -C "$SW" add docs/mvp
git -C "$SW" commit -q -m "без атрибутов"
# The mock-up in a project that ignores *.html: `git add docs/mvp` leaves the page out, it is only on the disk.
printf '*.html\n' >"$SW/.gitignore"
mkdir -p "$SW/docs/mvp/maket"
printf '<!doctype html><title>Макет: Запись в кофейню</title>\n' >"$SW/docs/mvp/maket/index.html"
printf '\n2. Напоминание о записи.\n' >>"$SW/docs/mvp/short-plan.md"
git -C "$SW" add .gitignore docs/mvp
git -C "$SW" commit -q -m "макет — показ 3"
R3="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show maket/index.html "$R3")" ORCA_CLI_COMMAND="$SHIM"
check "a mock-up page the project ignores, so not in the commit shown: exit 4, nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && [ "$(git -C "$SW" status --porcelain --untracked-files=all --ignored -- docs/mvp)" = "!! docs/mvp/maket/index.html" ]'
orca_run "$(show short-plan.md "$R3")" ORCA_CLI_COMMAND="$SHIM"
check "short-plan.md of that commit either: exit 4 — docs/mvp/ holds a file the commit lacks ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ]'
git -C "$SW" add -f docs/mvp/maket/index.html
git -C "$SW" commit -q -m "макет — показ 3, git add -f"
R4="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show maket/index.html "$R4")" ORCA_CLI_COMMAND="$SHIM"
check "the page added with git add -f and committed: exit 0, shared and marked, the committed page public ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(tail -n 1 <<<"$OUT")" = "shared: docs/mvp/maket/index.html" ] && shown_as a2 "$R4" maket/index.html && [ "$(marks)" = "maket_index.html short-plan.md" ]'
git -C "$SW" update-index --assume-unchanged docs/mvp/maket/index.html
printf '<!doctype html><title>Макет, правка после коммита</title>\n' >"$SW/docs/mvp/maket/index.html"
orca_run "$(show maket/index.html "$R4")" ORCA_CLI_COMMAND="$SHIM"
check "an edit after the commit that git status does not show (assume-unchanged): exit 4, nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && [ -z "$(git -C "$SW" status --porcelain -- docs/mvp)" ]'
git -C "$SW" update-index --no-assume-unchanged docs/mvp/maket/index.html
git -C "$SW" checkout -q -- docs/mvp/maket/index.html
git -C "$SW" config status.showUntrackedFiles no
printf 'черновик\n' >"$SW/docs/mvp/notes.md"
orca_run "$(show short-plan.md "$R4")" ORCA_CLI_COMMAND="$SHIM"
check "an untracked file git status hides (status.showUntrackedFiles=no): exit 4, nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ] && [ -z "$(git -C "$SW" status --porcelain -- docs/mvp)" ]'
rm "$SW/docs/mvp/notes.md"
git -C "$SW" config --unset status.showUntrackedFiles
ln -s short-plan.md "$SW/docs/mvp/plan.md"
git -C "$SW" add docs/mvp/plan.md
git -C "$SW" commit -q -m "план — ссылка"
orca_run "$(show plan.md "$(git -C "$SW" rev-parse HEAD)")" ORCA_CLI_COMMAND="$SHIM"
check "a symbolic link committed in place of the file: exit 4, nothing published ($CODE: $SAID)" eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ]'
git -C "$SW" rm -q docs/mvp/plan.md
printf '# План MVP: Запись в кофейню\n' >"$SW/docs/mvp/plan.md"
git -C "$SW" add docs/mvp/plan.md
git -C "$SW" commit -q -m "план прежнего старта — показ 4"
R5="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show short-plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts update *" FAKE_ORCA_CODE=artifact_sharing_disabled
check "publishing off in Orca (its update meets the setting before the record): exit 2, «FAILED» under Orca's error naming artifact_sharing_disabled, no share tried ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && contains "$OUT" "\"code\": \"artifact_sharing_disabled\"" && [ "$(tail -n 1 <<<"$OUT")" = "FAILED: update of docs/mvp/short-plan.md" ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/short-plan.md --json" ]'
orca_run "$(show short-plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts update *" FAKE_ORCA_CODE=sharing_unavailable_on_host
check "a headless Orca server: exit 2, Orca's error names sharing_unavailable_on_host ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && contains "$OUT" "\"code\": \"sharing_unavailable_on_host\""'
orca_run "$(show plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts share *" FAKE_ORCA_CODE=runtime_error
check "a share that fails: exit 2, «FAILED: share of …», no artifact made; its mark stays, as the block cannot tell what a failed share left ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && [ "$(tail -n 1 <<<"$OUT")" = "FAILED: share of docs/mvp/plan.md" ] && [ "$(created)" = 2 ] && [ "$(marks)" = "maket_index.html plan.md short-plan.md" ]'
# Orca stops between the public artifact and the record of its path: the artifact is public, Orca has no record of it.
orca_run "$(show plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_CRASH=after-create
check "a share cut off after Orca made the public artifact, before it recorded the path: exit 2, the artifact public with no record, the mark kept ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && [ "$(tail -n 1 <<<"$OUT")" = "FAILED: share of docs/mvp/plan.md" ] && [ "$(created)" = 3 ] && [ "$(public)" = 3 ] && [ "$(records)" = 2 ] && [ "$(marks)" = "maket_index.html plan.md short-plan.md" ]'

# Taking the links down: the block of step 7, item 2 — right after that cut-off share, no showing in between.
DOWN_BLOCK="$(block_with '"$O" artifacts unshare')"
check "step 7 has the block that takes the links down" contains "$DOWN_BLOCK" "$O_LINE"
DOWN_BLOCK="${DOWN_BLOCK//<cache>/$SC}"
# shellcheck disable=SC2034 # read by the checks below (eval)
UNCONFIRMED_PLAN="UNCONFIRMED: docs/mvp/plan.md — a share of it was started and Orca has no record of it: its link may be public"
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "the take-down right after the cut-off share: exit 3 — the mock-up and the short plan taken down and their marks gone, tz.md not published, the plan «UNCONFIRMED» with its mark kept, never «not published» ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$OUT" = "$(printf "%s\n" "taken down: docs/mvp/maket/index.html" "taken down: docs/mvp/short-plan.md" "not published: docs/mvp/tz.md" "$UNCONFIRMED_PLAN")" ] && [ "$(public)" = 1 ] && [ "$(records)" = 0 ] && [ "$(marks)" = plan.md ]'
# «Again» of step 2 takes the links of the earlier start down before its worktree goes: the block needs the paths and R.
mv "$SW" "$SW.gone"
orca_run "$DOWN_BLOCK"
mv "$SW.gone" "$SW"
check "the take-down again without the worktree, outside an Orca terminal: exit 3 — orca-ide unshares all four paths, the mock-up and the short plan not published any more, the plan still «UNCONFIRMED» ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$OUT" = "$(printf "%s\n" "not published: docs/mvp/maket/index.html" "not published: docs/mvp/short-plan.md" "not published: docs/mvp/tz.md" "$UNCONFIRMED_PLAN")" ] && [ "$(grep -c "^$OB/bin/orca-ide: artifacts unshare " <<<"$CALLS")" = 4 ] && [ "$(public)" = 1 ] && [ "$(marks)" = plan.md ]'
orca_run "$(show plan.md "$R5")"
check "a showing of the plan again, outside an Orca terminal: exit 0, orca-ide's share finishes the one cut off — the same artifact, no second ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$(printf "%s\n" "$OB/bin/orca-ide: artifacts update $SW/docs/mvp/plan.md --json" "$OB/bin/orca-ide: artifacts share $SW/docs/mvp/plan.md --json")" ] && contains "$OUT" "artifacts.example.invalid/a3" && [ "$(created)" = 3 ] && [ "$(public)" = 1 ] && shown_as a3 "$R5" plan.md'
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "the take-down then: exit 0 — the plan taken down, the three others not published, nothing public, no mark left ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "not published: docs/mvp/maket/index.html" "not published: docs/mvp/short-plan.md" "not published: docs/mvp/tz.md" "taken down: docs/mvp/plan.md")" ] && [ "$(public)" = 0 ] && [ -z "$(marks)" ]'
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "a take-down with nothing published: exit 0, every path «not published» ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "not published: docs/mvp/maket/index.html" "not published: docs/mvp/short-plan.md" "not published: docs/mvp/tz.md" "not published: docs/mvp/plan.md")" ]'
# Several outcomes at once, without the worktree: the short plan shared, the mock-up shared and its unshare failing, a share of
# the plan cut off before Orca made anything (only its mark).
orca_run "$(show short-plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM"
orca_run "$(show maket/index.html "$R5")" ORCA_CLI_COMMAND="$SHIM"
check "the short plan and the mock-up shared again: two records, two public, two marks" \
    eval '[ "$(records)" = 2 ] && [ "$(public)" = 2 ] && [ "$(marks)" = "maket_index.html short-plan.md" ]'
mkdir -p "$SR/sharing"
: >"$SR/sharing/plan.md"
mv "$SW" "$SW.gone"
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts unshare *maket/index.html *"
mv "$SW.gone" "$SW"
check "several outcomes, without the worktree: exit 2 before 3 — «STILL PUBLIC» under Orca's error for the mock-up, the short plan taken down by its path, the plan «UNCONFIRMED» ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && [ "$(grep -v "^ \|^[{}]" <<<"$OUT")" = "$(printf "%s\n" "STILL PUBLIC: docs/mvp/maket/index.html" "taken down: docs/mvp/short-plan.md" "not published: docs/mvp/tz.md" "$UNCONFIRMED_PLAN")" ] && contains "$OUT" "Refused on purpose." && [ "$(public)" = 1 ] && [ "$(marks)" = "maket_index.html plan.md" ]'
# The owner found no artifact of the plan in the panel: its mark goes, as the skill says.
rm -f -- "$SR/sharing/plan.md"
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "the take-down once more: exit 0, the mock-up taken down ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "taken down: docs/mvp/maket/index.html" "not published: docs/mvp/short-plan.md" "not published: docs/mvp/tz.md" "not published: docs/mvp/plan.md")" ] && [ "$(public)" = 0 ] && [ -z "$(marks)" ]'
if [ "$(id -u)" != 0 ]; then
    # Marks that cannot be read (no search permission on R/sharing): a path without Orca's record proves nothing.
    chmod a-x "$SR/sharing"
    orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
    chmod u+x "$SR/sharing"
    check "a take-down that cannot read the marks: exit 3, every path without Orca's record «UNCONFIRMED», none «not published» ($CODE: $SAID)" \
        eval '[ "$CODE" = 3 ] && [ "$(grep -cxF "UNCONFIRMED: docs/mvp/plan.md — Orca has no record of it, and $SR/sharing cannot be read to tell if a share of it was started" <<<"$OUT")" = 1 ] && [ "$(grep -c "^UNCONFIRMED: docs/mvp/" <<<"$OUT")" = 4 ] && not contains "$OUT" "not published"'
    chmod a-w "$SR/sharing"
    orca_run "$(show short-plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM"
    chmod u+w "$SR/sharing"
    check "a mark that cannot be written: exit 1, «ERROR», the update tried and no share ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && [ "$(tail -n 1 <<<"$OUT")" = "ERROR: $SR/sharing/short-plan.md not written: nothing published" ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/short-plan.md --json" ] && [ "$(public)" = 0 ] && [ -z "$(marks)" ]'
    orca_run "$(show short-plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM"
    chmod a-w "$SR/sharing"
    orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
    chmod u+w "$SR/sharing"
    check "a mark the take-down cannot remove: exit 1, the link taken down all the same, «ERROR» names the mark ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && [ "$(grep -v "^rm: " <<<"$OUT")" = "$(printf "%s\n" "not published: docs/mvp/maket/index.html" "taken down: docs/mvp/short-plan.md" "ERROR: $SR/sharing/short-plan.md not removed" "not published: docs/mvp/tz.md" "not published: docs/mvp/plan.md")" ] && [ "$(public)" = 0 ] && [ "$(marks)" = short-plan.md ]'
    orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
    check "the next take-down names that file «UNCONFIRMED» until its mark goes: exit 3 ($CODE: $SAID)" \
        eval '[ "$CODE" = 3 ] && contains "$OUT" "UNCONFIRMED: docs/mvp/short-plan.md — a share of it was started and Orca has no record of it"'
    rm -f -- "$SR/sharing/short-plan.md"
fi
mkdir -p "$T/no-git/mvp-spec/docs/mvp" "$T/no-git/mvp-start"
printf '# Короткий план\n' >"$T/no-git/mvp-spec/docs/mvp/short-plan.md"
orca_run "$(show short-plan.md "$R1" "$T/no-git")" ORCA_CLI_COMMAND="$SHIM"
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
for want in '**Autopilot first.** When the issue body has a line `MVP: #E`, run `(cd -- "<M>" && "$Q" autopilot task <N>)` right before blocking' \
    'The one exception: under the autopilot you ask the strongest Claude model with effort `max` yourself — currently Fable, the Agent tool with `model: fable`; a name without a version means the latest Fable model' \
    '(or «Стоит метка `<label>` — …» with the label the issue has, `gh issue view <N> --repo <repo> --json labels`)' \
    '`blocked` true (the label `agent:blocked`: the task waits for the owner)'; do
    check "SKILL.md says «$want»" grep -qF -- "$want" "$SKILL"
done
for want in 'Use the Agent tool with `model: fable`, `effort: max` and `subagent_type: general-purpose`: a new sub-agent, never a fork of this session; a name without a version means the latest Fable model.' \
    'you decide yourself — with the strongest Claude model with effort `max`, currently Fable («Asking Fable» below) — where the table below says so' \
    'There is no code review under the autopilot either, and no task is handed over to splitting. Everything else in SKILL.md stays as it is.' \
    'The Agent tool sets the effort only when instructions ask for it — this skill asks; it is the one exception to «Do not override the models or effort configured in Orca».' \
    'Only you, the agent of the task, ask Fable.' 'Fable answers the question and changes nothing: it is a helper you ask, not a second agent of the task.' \
    '«Fable не отвечал: <причина>»' 'Run it right before every decision below, never from an earlier answer' \
    'Never merge without the self-check of the task: `merge` refuses anyway.' \
    '"$Q" autopilot decide <N> <question|package>' '"$Q" autopilot defer <N>' \
    '`attempts` 0 → one new attempt of the same task' '- `attempts` ≥ 1 → block: the conflict came back after the new attempt.' \
    'about an item of `owner_only` → block' '## Looping: a task started anew twice' \
    'when `returns` ≥ 2: block instead (SKILL step 9), with the history of attempts in the comment' \
    '- `returns` ≥ 2 → block with the history of attempts (looping, above).' \
    '| a task without points (step 2), a point of the self-check not met or not checkable (step 5) | block: the points of a task are the owner'"'"'s — Fable never decides them |' \
    '| 3 failed attempts of the same step of the work (the tests that do not pass, the same check that keeps failing) | block |' \
    '| a rebase conflict you cannot resolve (steps 4 and 6) | `returns` ≥ 2 → block (looping); `attempts` 0 → a new attempt from a fresh `origin/<base>`; otherwise → block |' \
    '`packages_in_task` true: a package in `packages` is installed in the task; another one — Fable decides (`package`). `packages_in_task` false → block' \
    'A deferral for exhausted agent limits stays as it is: it is no failure of the task.'; do
    check "references/autopilot.md says «$want»" grep -qF -- "$want" "$AUTOPILOT"
done
# The takeover comment the agent's claim writes is the one `autopilot task` counts as a return.
TAKEOVER='🤖 Предыдущий координатор молчал'
check "claim writes «$TAKEOVER …» and autopilot task counts the comments that start with it" \
    eval 'grep -qF -- "--body \"$TAKEOVER больше" "$KIT_ROOT/lib/queue.sh" && grep -qF -- "startswith(\\\"$TAKEOVER\\\")" "$KIT_ROOT/lib/queue.sh"'
# The comments the reference makes the agent write are the ones lib/queue.sh reads.
NEW_ATTEMPT='🤖 Новая попытка'
check "the reference makes the agent write «$NEW_ATTEMPT (<owner>): …»" grep -qF -- "--body \"$NEW_ATTEMPT (<owner>): " "$AUTOPILOT"
check "autopilot task counts the comments that start with «$NEW_ATTEMPT»" grep -qF -- "startswith(\\\"$NEW_ATTEMPT\\\")" "$KIT_ROOT/lib/queue.sh"
mapfile -t named < <(grep -ohE '"\$Q" autopilot [a-z]+' "$SKILL" "$AUTOPILOT" | awk '{ print $3 }' | sort -u)
AUTOPILOT_HELP="$(bash "$AQ" autopilot --help)"
check "the skill names the autopilot subcommands task, decide and defer only (${named[*]})" [ "${named[*]}" = "decide defer task" ]
for sub in "${named[@]}"; do
    check "autopilot $sub is in agent-queue autopilot --help" grep -q "^agent-queue autopilot $sub " <<<"$AUTOPILOT_HELP"
done

echo "# the texts name the procedure of one agent as the current one (#54, review 1)"
stale="$(grep -rnF -e '«Координатор под автопилотом»' -e 'Команды координатора под автопилотом' -e '(координатор под автопилотом)' "$KIT_ROOT/lib" "$KIT_ROOT/bin" "$KIT_ROOT/docs" "$KIT_ROOT/README.md" "$KIT_ROOT/skill" || true)"
check "no text sends to «Координатор под автопилотом» or calls the agent a coordinator under the autopilot${stale:+: $(head -n 1 <<<"$stale")}" [ -z "$stale" ]
AP_HELP="$(bash "$AQ" autopilot --help)"
for want in "Команды агента задачи под автопилотом MVP (docs/autopilot.md кита, «Агент задачи под автопилотом»)" \
    "Агент задачи (правило v10 — один агент на задачу):"; do
    check "the help of autopilot says «$want»" contains "$AP_HELP" "$want"
done

echo "# the driver of the autopilot: its reference, its automation, the commands it names"
DRIVER="$KIT_ROOT/skill/agent-queue/references/autopilot-driver.md"
check "references/autopilot-driver.md exists" [ -f "$DRIVER" ]
check "SKILL.md sends the driver to its reference, not to the coordinator's procedure" \
    grep -qF 'does not follow this procedure: it follows [references/autopilot-driver.md](references/autopilot-driver.md)' "$SKILL"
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
for want in '"$Q" autopilot lease acquire <me> <E>' '"$Q" autopilot lease release <me> <E>' 'exit 2 means another driver holds a fresh lease — stop at once' \
    'right before and right after every long call — the full tests and Codex of the acceptance above all' 'Without `agent:autopilot` the driver enqueues nothing.' \
    '"$Q" autopilot block <E> -' 'You never write, commit, push or merge code' \
    '`autopilot` false or `blocked` true → stop here and change nothing more' \
    'Steps are `сводка`, `первый сценарий` and `приёмка <n>`' \
    'Each mark is posted once; a resumed driver re-posts nothing.'; do
    check "the driver's reference says «$want»" grep -qF -- "$want" "$DRIVER"
done
# #70: the show of the first scenario in the driver's reference — the stand, 1–2 screenshots of the stand only, the
# comment and the block; the owner's answer is the session's, never the driver's.
for want in '## The show of the first scenario' '"$Q" autopilot first <E> > "$S/first.json"' '{ "$Q" autopilot first <E> stand; echo "exit=$?"; }' \
    'ORCA_BROWSER_SCREENSHOT_TMPDIR=<D>/shots "<O>" screenshot --page <page> --format jpeg --json' '"$Q" autopilot first <E> stop' \
    '"$Q" autopilot first <E> shown - --shot <D>/shots/<file> "<caption>"' '--no-shots' 'Only the stand'"'"'s data (the project'"'"'s seeds, invented)' \
    'You never read the owner'"'"'s comments and never resume yourself.' 'the show is due again' \
    '4. **The show of the first scenario**: `first_scenario.due` true'; do
    check "the driver's reference names the show of the first scenario: «$want»" grep -qF -- "$want" "$DRIVER"
done
check "docs/autopilot.md has the section «Показ первого сценария» and its texts" \
    eval 'grep -qx "## Показ первого сценария" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Тексты показа" "$KIT_ROOT/docs/autopilot.md"'
check "docs/autopilot.md, «Драйвер»: filled (no stub of task 6), with the lease, the marks and the summary" \
    eval 'not grep -qF "Заполнит задача 6" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Аренда" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Отметки шагов" "$KIT_ROOT/docs/autopilot.md" && grep -qx "### Сводка" "$KIT_ROOT/docs/autopilot.md"'
check "README: the seven tasks of the autopilot are ready, the sixth is the driver, the seventh the acceptance" \
    eval 'grep -qF "готовы все семь" "$KIT_ROOT/README.md" && grep -qF "Шестая — драйвер" "$KIT_ROOT/README.md" && grep -qF "Седьмая — приёмка" "$KIT_ROOT/README.md"'
echo "# the skill and its references name no kit version before #55 or rule v10 (#62): what they do is described as it is now"
for gone in 'Часть #' 'before #55' 'kit version'; do
    check "references/autopilot.md no longer says «$gone»" not grep -qF -- "$gone" "$AUTOPILOT"
done
for gone in 'деление #' 'before #55' 'kit version'; do
    check "references/autopilot-driver.md no longer says «$gone»" not grep -qF -- "$gone" "$DRIVER"
done
LIVE_PART="$(awk 'index($0, "## Live predecessor") == 1 { f = 1; next } f && index($0, "## ") == 1 { exit } f' "$ADAPTER")"
check "the adapter has its section «Live predecessor»" [ -n "$LIVE_PART" ]
for gone in 'rule v10' 'kit version'; do
    check "the adapter's «Live predecessor» no longer says «$gone»" not contains "$LIVE_PART" "$gone"
done
check "the adapter's «Live predecessor»: in the terminals of the main checkout run the starting sessions" \
    contains "$LIVE_PART" 'in Orca terminals of the main checkout run the starting sessions. The agent terminals there other than yours:'
for gone in 'rule v10' 'kit version' 'earlier kit'; do
    check "SKILL.md no longer says «$gone»" not grep -qF -- "$gone" "$SKILL"
done
README_SKILL="$(awk 'index($0, "## Навык и правило входа") == 1 { f = 1; next } f && index($0, "## ") == 1 { exit } f' "$KIT_ROOT/README.md")"
check "README has its section «Навык и правило входа»" [ -n "$README_SKILL" ]
check "README, «Навык и правило входа», calls no worktree one of an earlier kit version" not contains "$README_SKILL" "прежней версии кита"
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
    check "$name: starts with the version line" [ "$(head -n 1 <<<"$rule")" = "<!-- agent-queue rule v12 -->" ]
    check "$name: names agent-queue enqueue" contains "$rule" '`agent-queue enqueue "<short Russian title>" <file>`'
    check "$name: sends a change of the queue itself to the kit's queue" \
        eval 'contains "$rule" "\`agent-queue enqueue --kit \"<short Russian title>\" <file>\`" && contains "$rule" "\`agent-queue list --kit\`"'
done
check "satu-plus: data_rule with & substituted as written" contains "$SATU_RULE" "customer data & more. Describe"
check "the rule's gh calls name the project's repository" eval 'contains "$SALA_RULE" "gh issue comment <N> --repo Yeleup/sala --body-file <file>" && contains "$SALA_RULE" "gh issue list --repo Yeleup/sala --label agent --state all"'
check "esepteu: a backslash in data_rule stays as written" contains "$ESEP_RULE" 'phone numbers \ keys).'

echo "# the entry rule v10 (#54): one agent per task, merged by its tests and its self-check; no code review, no «Reviewing a queue task»"
for name in SATU_RULE SALA_RULE ESEP_RULE; do
    rule="${!name}"
    check "$name: no section «Reviewing a queue task» and no reviewer of a queue task" \
        eval 'not contains "$rule" "## Reviewing a queue task" && not contains "$rule" "a reviewer follows" && not contains "$rule" "Claude implements, Codex reviews"'
done
for want in 'Code changes are done through a queue of GitHub issues (label `agent`). One agent — a Claude session that follows the `agent-queue` skill — does each task from the claim to the merge, alone: the PR is merged when the full tests of its commit are green and the agent'"'"'s self-check has every point of the task'"'"'s «Готово, когда» met; there is no code review.' \
    'The sessions of a queue task — the session the Orca automation starts and an entry session that takes a task «сразу» (each does step 1 of the skill: it claims the task and starts its one agent), and that task agent in the task'"'"'s worktree — follow the `agent-queue` skill instead.' \
    'Reply with the issue link; the agent the Orca automation starts picks it up on its own.' \
    'the agent of the task checks its work by them point by point (its self-check), and its PR is not merged without that.' \
    '- If the user says «сразу» (now): enqueue it once its picture is approved and its text reviewed («Picture of a task»). Then, only in an Orca terminal (`ORCA_TERMINAL_HANDLE` is set), a Claude entry session does step 1 of the `agent-queue` skill for that issue, whole and in its order, as the Orca automation does: first `agent-queue worktree-setup --check` (without the key `worktree_setup` in `.agent-queue/config.json` it claims nothing and tells the user why), then the claim of that very issue (`agent-queue claim "orca:$ORCA_TERMINAL_HANDLE" <number>`), and the start of its one task agent: Orca makes the task'"'"'s worktree together with that agent, and that agent alone does the task, from the claim to the merge; this session does nothing of the task itself.' \
    'Write it in the simple format the agent reads: the heading `## Готово, когда` at the start of a line; each point a list item at the start of a line (`- …`), a long point going on in the next lines with no blank line between; no code block and no HTML in the section (inline code in backticks is text).' \
    'A Codex session claims nothing, and neither does a session outside an Orca terminal: it says that the task is enqueued and the Orca automation takes it in queue order.'; do
    check "the rule v10 says «$want»" contains "$SALA_RULE" "$want"
done
for gone in "coordinate it per the \`agent-queue\` skill" "a coordinator picks it up" "the implementer and the reviewer see"; do
    check "the rule v10 no longer says «$gone»" not contains "$SALA_RULE" "$gone"
done
check "the kit's CLAUDE.md and AGENTS.md hold the rule v12 without «Reviewing a queue task»" \
    eval '[ "$(grep -lxF "<!-- agent-queue rule v12 -->" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ] && [ "$(grep -lF "## Reviewing a queue task" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 0 ]'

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

echo "# the entry rule: a Codex review of documents for the user (v3), mock-ups in a browser (v4), Orca's browser (v6), at most 2 rounds and no Fable (v11)"
for want in "## Codex review of a document for the user" \
    "a Claude Docs document, an artifact page, a Claude Design canvas, a file with a plan, specification, mock-up or diagram — Codex reviews it, synchronously in this session, not through an issue, a PR or the queue" \
    "A short plan of a few points in the chat answer goes without review." \
    'Run `agent-queue review-doc`' 'never assemble `codex exec` yourself' \
    "always a separate Codex run with a clean context, also when a Codex session wrote the document" \
    "a temporary directory, never into the repository" "exported to markdown and its diagrams to images" \
    "quoted verbatim" "never your own assessment of the document" 'Bash `timeout: 600000`' \
    "Codex checks only them, the rest is context" \
    "At most 2 rounds; Codex reviews every round the same way." \
    "After the second \`VERDICT: changes\` the document goes to the user with the findings that remain and your answer to each — how you would fix it, or why you disagree —; the user decides." \
    "A task waits for that decision: nothing is enqueued before it." \
    "With the document the user gets a short summary: in which round Codex approved and what was fixed; without approval after round 2, the findings that remain with your answers, as above." \
    "The picture of a task is shown without review: Codex compares the task's text with it after the user's «Утверждаю» («Picture of a task»), in the rounds below." \
    "«Codex не проверял: <причина>», never silently without review" \
    "An artifact page or a Claude Design canvas Codex views and clicks through itself, in Orca's built-in browser" \
    "save the files of the whole artifact — not only the changed ones: a screen missing from them does not load — to a temporary directory" \
    '(`Artifact read` with `paths`, every file of its `files` listing, and `out_dir`)' \
    'pass that directory as `--pages <dir>`, with the document that goes with it, if any' \
    "No screenshots by hand; Claude Docs diagrams stay images." 'On a next round `--changed <file>` names the changed screens too.'; do
    check "the rule says «$want»" contains "$SALA_RULE" "$want"
done
review_section() { awk '/^## Codex review of a document/ { f = 1 } f' <<<"$1"; }
for gone in "At most 3 rounds" "round 3" "rounds 4–6" "round 6" "the third \`VERDICT: changes\`" "Fable" "fable" "strongest Claude model"; do
    check "the review section no longer says «$gone»: at most 2 rounds, no Fable (v11)" not contains "$(review_section "$SALA_RULE")" "$gone"
done
check "the rule names no Fable at all (v11)" not contains "$SALA_RULE" "Fable"
check "the review section is the same in the three projects" \
    eval '[ "$(review_section "$SATU_RULE")" = "$(review_section "$SALA_RULE")" ] && [ "$(review_section "$ESEP_RULE")" = "$(review_section "$SALA_RULE")" ]'
check "the sections in order: the picture of a task, the start of an MVP, its acceptance, the review of documents — no «Reviewing a queue task» (v10)" \
    eval '[ "$(grep -n "^## " <<<"$SALA_RULE" | cut -d: -f2- | paste -sd "|" -)" = "## Picture of a task|## Start of an MVP|## Acceptance of an MVP|## Codex review of a document for the user" ]'
acceptance_section() { awk '/^## Acceptance of an MVP/ { f = 1; next } /^## / { f = 0 } f' <<<"$1"; }
ACCEPT_RULE="$(acceptance_section "$SALA_RULE")"
for want in "«принимаю»" 'run `agent-queue autopilot accept <E>`' "Exit 4: tell the owner why" "never issues of \`agent-queue enqueue\`" \
    'run `agent-queue enqueue-plan --mvp <E> <file>`, then `agent-queue autopilot resume <E>`' "«🤖 MVP готов к вашей приёмке»" \
    "«🤖 Приёмка MVP не прошла за 2 раунда»" "raise \`total\`" "--label agent:mvp --state open"; do
    check "the acceptance section of the rule says «$want»" contains "$ACCEPT_RULE" "$want"
done
# v12 (#70): the one stop of the autopilot after the first scenario; the answer in the session, never in GitHub.
for want in "stops for the owner once on its way — after its first scenario —" "«🤖 Первый сценарий готов — посмотрите»" \
    "the link to 1–2 screenshots" "the tasks of #E outside the first scenario wait for the owner's answer" \
    "The answer comes in this session, never as a comment in GitHub: the driver does not read them." \
    "The owner says «ок» (or otherwise clearly approves what was shown): run \`agent-queue autopilot resume <E>\`" \
    "without another stop until the acceptance" "no second show after them"; do
    check "the acceptance section of the rule v12 names the show of the first scenario: «$want»" contains "$ACCEPT_RULE" "$want"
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
    "- Every issue body of \`agent-queue enqueue\` and \`agent-queue enqueue --kit\` has a section \`## Готово, когда\`: checkable points, the same as on the picture — also for a task without one («без картины»): the agent of the task checks its work by them point by point (its self-check), and its PR is not merged without that." \
    "If the user says «сразу» (now): enqueue it once its picture is approved and its text reviewed («Picture of a task»)."; do
    check "the rule's first section says «$want»" contains "$SALA_RULE" "$want"
done
for want in "Every task an entry session enqueues — with \`agent-queue enqueue\` or \`agent-queue enqueue --kit\` — is enqueued only after the user approved its picture" \
    "The user may always say «без картины» (the task is enqueued without one; its section \`## Готово, когда\` stays)." \
    "Where: before \`agent-queue enqueue\` and \`agent-queue enqueue --kit\`, «сразу» included." \
    "Not with «сделай сам» or «без очереди»: the session makes the change as before — «покажи картину» there gets the picture made and shown as below up to «Утверждаю», without a review (there is no task text to compare it with), and nothing is enqueued." \
    "Never for the user's remarks to an MVP (\`agent-queue enqueue-plan --mvp\`, «Acceptance of an MVP») and never in the start skill \`agent-queue-start\`: an MVP has its own design board and plan." \
    "What it shows: what changes for the user — «было → станет»; for a change without screens, a scheme of the steps (who or what does what, in which order); for a change of screens, the 3–5 main screens the request changes or adds (of each variant, when there are several), each at the widths 390 and 1440" \
    "«Не делаем»; «Готово, когда» — checkable points; the user's decisions and, apart from them, the session's own proposals." \
    "Invented data only — the link is public: nothing from the databases, logs, coordinator caches or production servers of the projects, no screenshots of the running app." \
    "a temporary directory of its own for each picture, outside every checkout (\`mktemp -d\`), holding only the page \`<dir>/index.html\`" \
    "The page is self-contained — its CSS and images inside the file" "Orca publishes that one file, never files beside it" \
    "and stays within the upload limit of the Orca CLI." \
    "Several related tasks may share one page: each task a section of its own, with its own «Готово, когда» and its own «Утверждаю»; a change to one of them after another one's «Утверждаю» is a new, separate publication, never an \`update\` of the approved one." \
    "The text of the task matches the picture: its section \`## Готово, когда\` holds the same points as the picture (on a shared page, as the task's own section)." \
    "The section is required in every task of \`agent-queue enqueue\` and \`agent-queue enqueue --kit\`, with a picture and without one («без картины»): the agent checks its work by it." \
    "- The order: the user's story → the picture → its showing, without a Codex review → the user's remarks, each a new version shown again without a review → «Утверждаю» → a short Codex review of the task's text against the approved picture → the task in the queue." \
    "The session that talks with the user — Claude or Codex — makes the picture itself; the reviewer is a separate Codex run." \
    "- The user's story: before the picture of a task that adds a new screen, function or scenario, ask the user to tell it in their own words — what they open, see, press and get («открыл → вижу → нажал → получил») — and for examples: similar sites, apps, screenshots." \
    "Ask again only what is unclear: the variants of the picture come from the story, not from the session's questions." \
    "Screenshots the user sends are only a sample: the screens of the picture are drawn anew, and the screenshots themselves never go into the page." \
    "- Short: errors, empty screens and rare states are no frames of the picture — they go into the text of the task as a list." \
    "A task that adds a new screen, function or scenario: the first showing has 2–3 variants, clearly different in scenario and look, and in each the main scenario goes by clicks, screen after screen, as the user will go it; the user picks one or says what to take from each, and the next version shows what was chosen — the version the user approves." \
    "A bug fix or a small change: one variant «было → станет» — there is nothing to choose from." \
    "- Review, after «Утверждаю»: Codex compares the draft of the issue body and its «Готово, когда» with the approved picture, as «Codex review of a document for the user» says — at most 2 rounds —, with \`agent-queue review-doc --request <file> --pages <dir> <draft>\`" \
    "the \`--request\` file with the user's request and decisions quoted verbatim, the directory of the approved version as it is (no \`Artifact read\` export: the file is local already) and the draft of the issue body as the document." \
    "- Fixes of the review go into the draft. A fix that changes what the picture shows makes a new version: a directory of its own and a new, separate publication (\`\"\$O\" artifacts share\`), with the list of its changes since the approved version at its top, shown as above with the question «Картина: утверждаю?» again; the approved publication never changes, no \`update\` of it." \
    "The next round compares the draft with the version approved last. After the second \`VERDICT: changes\` the user decides, as «Codex review of a document for the user» says: nothing is enqueued before that decision." \
    "- After «Утверждаю» and the review — approved, or the user's decision after its second round: \`agent-queue enqueue\`" \
    "\`- Срок: <expiry>\` (only when there is one), of the version the user approved last, and what the picture shows for this task" \
    "Showing, without a review before it: \`$O_LINE\`, never a bare \`orca\` (on Linux outside an Orca terminal that is GNOME's screen reader)." \
    'The first version: `"$O" artifacts share <dir>/index.html --json`' \
    "Orca's answer gives the link (\`result.shareUrl\`), the artifact id (\`result.artifact.slug\`) and the link's expiry (\`result.artifact.expiresAt\`, when not null)." \
    'A next version of the same picture before «Утверждаю»: `"$O" artifacts update <dir>/index.html --json` — the same path keeps the link; an update moves the expiry, so take it from that answer.' \
    "Give the user the link and its expiry, if any, then AskUserQuestion «Картина: утверждаю?» with «Утверждаю» and «Есть правки» — on a shared page, a question for each task. Remarks: a new version and a new showing, without a review." \
    "Publishing fails — \`artifact_sharing_disabled\` (publishing is off: only the user turns it on, Orca Settings → Artifacts), Orca does not answer, any other error of \`artifacts\`: tell the user the reason and enqueue nothing until the user says «без картины» or removes the cause." \
    "with a section \`## Утверждённая картина\` in the issue body — \`- Ссылка: <link>\`, \`- id: <id>\`," \
    "what the picture shows for this task: its section of the page, the screens and states —, as plain text and list items, without code blocks and HTML." \
    "The approved publication never changes again, no \`update\` of it: the agent of the task works by the very version the user approved and compares its result with it; another version is another picture and another «Утверждаю»." \
    "The kit never deletes the approved picture, merged or not: its link stays until the user deletes it in Orca's artifacts panel (the id is in the task) — Orca itself closes it at its expiry (\`- Срок:\`, 30 days after the last \`share\` or \`update\`)." \
    "The agent of a task that finds the approved picture gone or expired blocks the task (\`agent:blocked\`): show it again as above and post its new section \`## Утверждённая картина\` as a comment of that issue" \
    "(\`gh issue comment <N> --repo Yeleup/sala --body-file <file>\`, for a task of \`agent-queue enqueue --kit\` \`--repo\` of the repository in its link — the kit's; the newest section counts), or the user answers «без картины» there — a comment of just these words (letter case free, at most a full stop after them; anything more is no answer); then the label comes off." \
    "The draft's first line names the picture's section of this task as its heading reads on the page (\`Раздел картины: «<heading>»\`): with it \`review-doc\` itself asks Codex to compare that section with the draft — the scope, «Не делаем» and the «Готово, когда» points both ways, on a shared page the right section — and to add no screen, state or scenario the picture does not show." \
    "For a task of \`agent-queue enqueue --kit\` from another project, run \`review-doc\` in the kit's main checkout — the path in \`~/.config/agent-queue-kit/projects\` whose \`.agent-queue/config.json\` names the project \`agent-queue-kit\` (\`cd\` there, the inputs by absolute paths): Codex checks against the code of the repository it runs in."; do
    check "the picture section says «$want»" contains "$PICTURE_RULE" "$want"
done
check "the acceptance section says that the owner's remarks to an MVP get no picture, as the «as above» there does not" \
    contains "$ACCEPT_RULE" "never issues of \`agent-queue enqueue\`, and get no picture («Picture of a task» is not for an MVP). Settle them with the owner as above"
mapfile -t RULE_ORCA < <(grep -oE '[^ (`]+ artifacts (share|update|unshare|list|delete)' <<<"$SALA_RULE")
check "the rule runs artifacts share and update only, each as \"\$O\" (${RULE_ORCA[*]})" \
    eval '[ -z "$(printf "%s\n" "${RULE_ORCA[@]}" | grep -v "^\"\$O\" artifacts ")" ] && [ "$(printf "%s\n" "${RULE_ORCA[@]}" | sed "s/.* //" | sort -u | paste -sd " ")" = "share update" ]'
check "«сделай сам» and «без очереди» with «покажи картину»: the picture shown without a review, nothing enqueued, the link left to the owner (no unshare by the session)" \
    eval 'contains "$PICTURE_RULE" "«покажи картину» there gets the picture made and shown as below up to «Утверждаю», without a review (there is no task text to compare it with), and nothing is enqueued." && not contains "$PICTURE_RULE" "takes the link down"'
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
check "the kit's rule is v12" eval 'grep -qx "<!-- agent-queue rule v12 -->" "$KIT_ROOT/CLAUDE.md" && grep -qx "<!-- agent-queue rule v12 -->" "$KIT_ROOT/AGENTS.md"'
check "the kit's CLAUDE.md and AGENTS.md offer the start skill by a check of the kit's own repository" \
    eval '[ "$(grep -lF "\`gh issue list --repo Yeleup/agent-queue-kit --label agent --state all --limit 1 --json number --jq length\` prints \`0\`" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ] &&
        [ "$(grep -lF "\`/agent-queue-start\` starts it in any project" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ]'
check "the kit's CLAUDE.md and AGENTS.md allow at most 2 rounds of a review and ask no Fable" \
    eval '[ "$(grep -lF "At most 2 rounds; Codex reviews every round the same way." "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ] &&
        [ "$(grep -lF "Fable" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 0 ]'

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
jq '.data_rule = "Another rule of the data."' .agent-queue/config.json >c.tmp && mv c.tmp .agent-queue/config.json
run_aq rules --check
check "files: another data_rule: --check exits 4" [ "$CODE" = 4 ]
run_aq rules
check "files: rewritten, the text around kept" \
    eval 'contains "$(cat CLAUDE.md)" "Another rule of the data. Describe the case" && contains "$(cat CLAUDE.md)" "Keep this." && contains "$(cat CLAUDE.md)" "After the block." && [ "$(grep -c "agent-queue:begin" CLAUDE.md)" = 1 ]'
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

echo "# the adapter of one agent (#54): Orca makes the task's worktree, no worker, no Run"
for gone in worker-retain worker-start worker-release worker-list run-create run-list task-list "check --wait" "esc to interrupt" '--spec "' "--spec '" "--spec-file"; do
    check "the adapter has no «$gone»" not grep -qF -- "$gone" "$ADAPTER"
done
spec="$(grep -rnE -- '--spec[ =]' "$KIT_ROOT/skill" || true)"
check "no skill passes a spec as a text${spec:+: $(head -n 1 <<<"$spec")}" [ -z "$spec" ]
mapfile -t IDLE < <(grep -n 'tui-idle' "$ADAPTER")
check "tui-idle only for a Claude terminal in the main checkout (${#IDLE[*]} lines)" \
    eval '[ "${#IDLE[@]}" = 1 ] && contains "${IDLE[0]}" "Working or idle of a Claude terminal in the main checkout: \`orca terminal wait --terminal <h> --for tui-idle"'
check "the adapter reads no screen of a terminal" not grep -qF -- '--screen' "$ADAPTER"
for want in 'orca worktree ps --agent-wait --json' 'orca reference find "https://github.com/<repo>/issues/<N>" --json' \
    'Only `working` works: `blocked`, `waiting`, `done` and no row do not.' 'never «not working», never «no agents»' \
    '`--worktree issue:<N>` would match it: never use it' \
    'leaving hosts out (`hostScope.omittedHostIds` not empty: their worktrees have no rows)' \
    'silent on the hosts it covers (no `hostScope`: Orca calls its coverage unverifiable)' \
    '«В `<worktree>` без координатора работает агент `<h>`: остановите его или напишите, что делать»' \
    'You start no Orca worker and no other agent — the starting session starts the one task agent, nothing more.' \
    'Orca makes the task'"'"'s worktree together with its agent, without a setup (`--setup skip`), and starts the agent at once — the agent runs the setup itself with `agent-queue worktree-setup`' \
    'runs no setup there (`--setup skip`: the agent runs it itself) and starts Claude at once in a terminal of it (`--surface terminal`)' \
    'A lost answer is the error `agent_session_operation_unknown` with `error.data.operationId`: the same command with `--retry-launch <operationId>`, from the same directory, gives the outcome of that very launch — the same terminal and worktree, no second agent (seen with Orca 1.4.282).' \
    'The block never removes a worktree, and neither does the starting session: Orca may have made it and started the agent' \
    '`state` is `working` while a turn runs, also while a command the agent put in the background runs — the setup of its worktree too' \
    'Your own worktree — the task agent'"'"'s `<W>` — goes last of all' \
    'Your own worktree — the task agent'"'"'s `<W>` — goes last of all, and never from a terminal of its own: Orca refuses to remove a worktree from a terminal of that very worktree — `orca worktree rm` answers `caller_terminal_in_target_workspace`' \
    'and a process of its own (`setsid`) does not help: Orca takes the call for one of the agent'"'"'s terminal. Orca'"'"'s own advice is «Run the same command from a terminal in another workspace». So you ask Orca to open a terminal in the main checkout — `orca terminal create --worktree path:<M> --command "<command>; exit"` — and the removal, and all that follows it, runs there. Never hide your terminal from Orca'"'"'s check (no `ORCA_TERMINAL_HANDLE` unset or changed). The command ends with `exit`: the terminal closes once it is over, after a success and after an error.' \
    'At the end of a merged task (SKILL step 8) the terminal runs the kit'"'"'s `finish` with the same arguments as before — your id (never the new terminal'"'"'s), the issue, your worktree and the absolute path of `<S>/final.md` —, its answer into `<S>/finish.json`, a file the terminal'"'"'s command creates first of all, before any check of `finish` and before its first stage is recorded.' \
    '`finish` does the rest — for the agent that leads the merged task only, and only for the Orca instance its confirmation names, which Orca must still show at that path: Orca'"'"'s removal of that instance (`--worktree identity:<its identity key>`) with the archive hook, the check that the worktree is gone (a lost answer of Orca is waited out: the host may finish the removal), then the config'"'"'s `worktree_cleanup`, then the final comment `<S>/final.md` with their outcome in safe words' \
    'the block waits up to a minute for `<S>/finish.json`: there, `finish` started, and it posts the outcome when it gets that far; not there, the block posts the final comment itself — `<S>/final.md` with «⚠»: Orca did not confirm the terminal of the main checkout, Orca'"'"'s code when it named one, and the command that removes your instance.' \
    'no final comment — your comment of step 1b or the comment of the block is there already. You ask for the terminal and check and post nothing after it: a terminal that does not open, or a removal Orca refuses, leaves your worktree without a clean-up, with your instance named in the thread — the next takeover may remove it by its rules (SKILL step 1b)' \
    'Orca'"'"'s answer — its message carries the archive hook'"'"'s output — and the clean-up'"'"'s output stay in a private `<S>/finish-diagnostics-<random>.log`, never on GitHub. Each stage it reached goes to `<S>/finish-state.json`; the same command run again goes on from there' \
    '`finish` that stopped on an error (exit 1: GitHub did not take the final comment, a tool failed) keeps its stage: the same command, in the main checkout, goes on from it.' \
    'Every removal names the very Orca instance it means — its identity key (`--worktree identity:<key>`: `key` of «The issue'"'"'s worktrees», `KEY=` of «Your worktree») —, never the path' \
    '`agent-queue update-automations` brings an existing one to the template without changing whether it is enabled'; do
    check "the adapter says «$want»" grep -qF -- "$want" "$ADAPTER"
done
for gone in EnterWorktree ExitWorktree "Setup of the worktree" "SETUP DONE" "SETUP ENDED" "SETUP RUNNING" "SETUP UNCONFIRMED" "SETUP NOT RUN" setup-runner.sh paneTitle "ps -ww"; do
    check "the adapter no longer has «$gone» (the guess of the setup's end by its process and terminal, #54 decision of 30.11.2026)" not grep -qF -- "$gone" "$ADAPTER" "$SKILL"
done
check "the adapter's automation command is the template's (the prompt of one agent)" \
    eval 'grep -qF -- "$(sed -n "s/^  --prompt \"\(.*\)\"$/\1/p" "$KIT_ROOT/templates/orca-automation.txt")" "$ADAPTER"'

echo "# the adapter's blocks, run as written with a fake orca"
AD="$(cd "$T" && pwd -P)/adapter"
AA="$AD/answers"
mkdir -p "$AD/bin" "$AD/s" "$AD/no-git" "$AA"
# A fake orca answering as Orca 1.4.250 does (worktree create and the terminals of a new worktree as 1.4.282 does): it
# logs its arguments to FAKE_CALLS and answers a command with the file FAKE_<KEY> — or, when that is a directory, with its
# files 1, 2, … in turn, the last one again — and the exit code FAKE_<KEY>_CODE (0 by default), after FAKE_<KEY>_ERR on
# stderr. Keys: PS worktree ps, FIND reference find, ADD reference add, CREATE worktree create, TERMS terminal list, WAIT
# terminal wait, READ terminal read, RM worktree rm, REPO repo show, TCREATE terminal create.
cat >"$AD/bin/orca" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_CALLS"
case "$1 ${2:-}" in
    "worktree ps") key=PS ;;
    "reference find") key=FIND ;;
    "reference add") key=ADD ;;
    "worktree create") key=CREATE ;;
    "terminal list") key=TERMS ;;
    "terminal wait") key=WAIT ;;
    "terminal read") key=READ ;;
    "worktree rm") key=RM ;;
    "repo show") key=REPO ;;
    "terminal create") key=TCREATE ;;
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
[ -z "$src" ] || cat -- "$src"
[ -z "${!err:-}" ] || printf '%s\n' "${!err}" >&2
exit "${!code:-0}"
STUB
# A sleep that returns at once: a poll goes on without waiting, and the calls show each pause.
printf '#!/bin/sh\nprintf "sleep %%s\\n" "$*" >>"$FAKE_CALLS"\n' >"$AD/bin/sleep"
# A ps that lists the processes of FAKE_PROCS (a file, or a directory of files 1, 2, … in turn, the last one again) with
# the exit code FAKE_PROCS_CODE; the calls show each look.
cat >"$AD/bin/ps" <<'STUB'
#!/usr/bin/env bash
printf 'ps %s\n' "$*" >>"$FAKE_CALLS"
src="${FAKE_PROCS:-}"
if [ -d "$src" ]; then
    n=$(($(cat "$src/n" 2>/dev/null || echo 0) + 1))
    echo "$n" >"$src/n"
    [ -f "$src/$n" ] || n="$(find "$src" -name '[0-9]*' -printf '%f\n' | sort -n | tail -n 1)"
    src="$src/$n"
fi
[ -z "$src" ] || cat -- "$src"
exit "${FAKE_PROCS_CODE:-0}"
STUB
chmod +x "$AD/bin/orca" "$AD/bin/sleep" "$AD/bin/ps"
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
        path: $f[0], worktreeId: ("repo-1::" + $f[0]), worktreeInstanceId: ("inst-" + ($f[0] | split("/") | last)), repoId: "repo-1",
        identity: {key: ("wt2:local:inst-" + ($f[0] | split("/") | last)), executionHostId: "local", instanceId: ("inst-" + ($f[0] | split("/") | last))},
        linkedIssue: null, displayName: ($f[0] | split("/") | last),
        isMainWorktree: false, agents: [$f[1:] | to_entries[] | (.value | split(":")) as $a | {
            address: ("term_" + ($f[0] | split("/") | last) + "_\(.key)"),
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

echo "# the adapter: the issue's worktrees by Orca's link and by their path, with their agents"
ISSUE_BLOCK="$(adapter_block 'orca reference find')"
check "«The issue's worktrees» has its block" eval 'contains "$ISSUE_BLOCK" "; T=0; X=\"\"" && contains "$ISSUE_BLOCK" "orca worktree ps --agent-wait --json"'
ISSUE_BLOCK="${ISSUE_BLOCK//<repo>/acme/shop}"
# issue_run <N> <answer of reference find> <answer of ps> <T> [<variable>=<value>...]: the block for issue <N>, run in the
# main checkout.
issue_run() {
    local number="$1" find="$2" ps="$3" wait="$4" block x=""
    shift 4
    [[ "${1:-}" != X=* ]] || { x="${1#X=}"; shift; }
    block="${ISSUE_BLOCK//<N>/$number}"
    block="${block/; T=0; X=\"\"/; T=$wait; X=\"$x\"}"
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
check "a Codex working beside a Claude done in agent-issue-955 and a Claude working in agent-issue-955-2: «writing: 2», exit 3 — any agent working there counts (no reviewer any more), those of other worktrees do not ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$(tail -n 1 <<<"$OUT")" = "writing: 2" ] && [ "$(grep "^{" <<<"$OUT" | head -n 1 | jq -c "[.agents[] | .agent + \":\" + .state]")" = "[\"claude:done\",\"codex:working\"]" ]'
check "each worktree printed with its Orca instance (worktreeInstanceId of ps)" \
    eval '[ "$(grep "^{" <<<"$OUT" | jq -r .instance | paste -sd " ")" = "inst-agent-issue-955 inst-agent-issue-955-2 inst-feature-x" ]'
check "… with the identity key of that instance, the selector of its removal (#54; review round 1 of ba46118, finding 6)" \
    eval '[ "$(grep "^{" <<<"$OUT" | jq -r .key | paste -sd " ")" = "wt2:local:inst-agent-issue-955 wt2:local:inst-agent-issue-955-2 wt2:local:inst-feature-x" ]'
check "… and each agent with the handle of its terminal (address of ps), which a claim or a confirmation names (finding 2)" \
    eval '[ "$(grep "^{" <<<"$OUT" | head -n 1 | jq -c "[.agents[] | .handle]")" = "[\"term_agent-issue-955_0\",\"term_agent-issue-955_1\"]" ]'
check "one search by the issue's full URL, one read of ps" \
    eval '[ "$CALLS" = "$(printf "%s\n" "reference find https://github.com/acme/shop/issues/955 --json" "worktree ps --agent-wait --json")" ]'
ps_answer "$AA/issue-idle.json" "$AM|claude:working" "$W955|claude:done|codex:done" "$WT/agent-issue-955-2|claude:waiting:approval" \
    "$WT/agent-issue-9550|claude:working" "$WT/feature-x|claude:blocked"
issue_run 955 "$AA/find.json" "$AA/issue-idle.json" 0
check "no agent working there — done, waiting and blocked do not write: «writing: 0», exit 0 ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(tail -n 1 <<<"$OUT")" = "writing: 0" ] && [ "$(printed)" = "$W955 $WT/agent-issue-955-2 $WT/feature-x" ]'
issue_run 955 "$AA/find.json" "$AA/issue-idle.json" 0 X="$W955"
check "X — the task agent's own worktree — is left out of the list and of «writing:» (#54: its takeover of the predecessors' worktrees) ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(printed)" = "$WT/agent-issue-955-2 $WT/feature-x" ]'
mkdir -p "$AA/issue-poll"
cp "$AA/issue-writing.json" "$AA/issue-poll/1"
cp "$AA/issue-writing.json" "$AA/issue-poll/2"
cp "$AA/issue-idle.json" "$AA/issue-poll/3"
issue_run 955 "$AA/find.json" "$AA/issue-poll" 500
check "T=500 before a takeover's salvage: one search, then ps every 15 seconds until no agent works — exit 0, three reads, two pauses ($CODE: $SAID)" \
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
    eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: git rev-parse failed" && [ -z "$CALLS" ]'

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
adapter_run "$AM" "$LIVE_BLOCK" ORCA_TERMINAL_HANDLE=term_me FAKE_TERMS="$AA/terms.json"
check "the agent terminals of the main checkout but one's own, with their pane; no worktree's terminal, no Run asked for ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "{\"handle\":\"term_other\",\"agent\":\"claude\",\"pane\":\"tab-2:leaf-2\",\"title\":\"Claude Code\"}" ] && [ "$CALLS" = "terminal list --json" ]'
for case in "$AA/down.json|1|terminal list failing" "$AA/down.json|0|terminal list answering ok:false" \
    "$AA/not-json.txt|0|terminal list answering no JSON" "|0|terminal list answering nothing with exit 0"; do
    IFS='|' read -r answer code name <<<"$case"
    adapter_run "$AM" "$LIVE_BLOCK" ORCA_TERMINAL_HANDLE=term_me FAKE_TERMS="$answer" FAKE_TERMS_CODE="$code"
    check "$name: an error, exit 1 — never «no agent there» ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: orca terminal list failed"'
done
adapter_run "$AD/no-git" "$LIVE_BLOCK" ORCA_TERMINAL_HANDLE=term_me FAKE_TERMS="$AA/terms.json"
check "outside a checkout: git fails, an error, exit 1, Orca not asked ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: git rev-parse failed" && [ -z "$CALLS" ]'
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
echo "# the adapter: the starting session starts the task agent — Orca makes its worktree with it (#54, option «в» of 30.11.2026)"
LAUNCH_BLOCK="$(adapter_block 'orca worktree create --name agent-issue-<N>')"
check "«Start the task agent» has its block" eval 'contains "$LAUNCH_BLOCK" "--agent claude --surface terminal --prompt \"\$P\"" && contains "$LAUNCH_BLOCK" "S=\"<S>\"; R=\"\";"'
LAUNCH_BLOCK="${LAUNCH_BLOCK//<repo>/acme/shop}"
LAUNCH_BLOCK="${LAUNCH_BLOCK//<N>/955}"
LAUNCH_BLOCK="${LAUNCH_BLOCK//<base>/main}"
LAUNCH_BLOCK="${LAUNCH_BLOCK//<owner>/orca:term_start}"
LAUNCH_BLOCK="${LAUNCH_BLOCK//<S>/$AD/s}"
# launch_answer <file> <worktree path> [<jq filter>]: an answer of `orca worktree create … --agent claude --surface
# terminal --prompt … --json` in the shape Orca 1.4.282 gave on throwaway worktrees of the kit's repository (ids and
# handles invented): the worktree as `worktree show` shows it, and `launch` — a terminal agent, its handle, the prompt
# handed to its terminal, the operation id. It comes before the setup ends, the same for a setup that will fail.
launch_answer() {
    jq -n --arg p "$2" '{id: "11111111-0000-4000-8000-000000000010", ok: true, result: {
        worktree: {id: ("repo-1::" + $p), identity: {key: "wt2:local:inst-0001", executionHostId: "local", instanceId: "inst-0001"},
            instanceId: "inst-0001", repoId: "repo-1", hostId: "local", path: $p, head: "0000000000000000000000000000000000000001",
            branch: ("refs/heads/dev/" + ($p | split("/") | last)), displayName: ($p | split("/") | last), createdWithAgent: "claude",
            cliProvenance: {kind: "created-by-cli", startupAgent: "claude"}, baseRef: "origin/main", workspaceStatus: "in-progress"},
        lineage: null, workspaceLineage: null, crossStoreLineage: null,
        launch: {outcome: {kind: "terminal", handle: "term_task", paneKey: "tab-9:leaf-9"}, worktreeId: ("repo-1::" + $p),
            receipt: {mode: "terminal", preferred: "terminal", reason: "requested", detail: "Started a terminal agent, as requested."},
            prompt: {delivery: "submit", outcome: "handed-to-terminal"}, operationId: "1796000000000-aaaa"}}, _meta: {runtimeId: "r-1"}}' \
        | jq "${3:-.}" >"$1"
}
launch_answer "$AA/launch.json" "$W955"
rm -rf "$AD/s" && mkdir -p "$AD/s"
adapter_run "$AM" "$LAUNCH_BLOCK" FAKE_CREATE="$AA/launch.json"
check "the task agent started in agent-issue-955: «AGENT=orca:<handle>», «W=<path>» and «INSTANCE=<instance>», exit 0 ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "AGENT=orca:term_task" "W=$W955" "INSTANCE=inst-0001")" ]'
# shellcheck disable=SC2034 # read by the check below (eval)
PROMPT_955="Ты агент задачи #955 очереди этого проекта, тебя запустил orca:term_start. Выполни навык agent-queue как агент задачи #955: сделай её сам, один, от начала до слияния."
check "one create with the agent: agent-issue-955 from origin/main, no setup of Orca (the agent runs it), linked to the issue, no parent, Claude in a terminal with the prompt naming #955 and the starting session — no retry, nothing removed (${CALLS//$'\n'/; })" \
    eval '[ "$CALLS" = "worktree create --name agent-issue-955 --base-branch origin/main --setup skip --reference https://github.com/acme/shop/issues/955 --no-parent --agent claude --surface terminal --prompt $PROMPT_955 --json" ]'
check "Orca's answer kept in S (launch.json)" cmp -s "$AA/launch.json" "$AD/s/launch.json"
launch_answer "$AA/launch-noshow.json" "$W955" 'del(.result.worktree) | .result.lineage = null'
adapter_run "$AM" "$LAUNCH_BLOCK" FAKE_CREATE="$AA/launch-noshow.json"
check "an answer without the worktree (Orca could not show it): its path from launch.worktreeId ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(grep "^W=" <<<"$OUT")" = "W=$W955" ]'
launch_answer "$AA/launch-2.json" "$WT/agent-issue-955-2"
adapter_run "$AM" "$LAUNCH_BLOCK" FAKE_CREATE="$AA/launch-2.json"
check "a name Orca suffixed (agent-issue-955-2): its path from the answer ($CODE: $SAID)" eval '[ "$CODE" = 0 ] && [ "$(grep "^W=" <<<"$OUT")" = "W=$WT/agent-issue-955-2" ]'
# A lost answer (Orca 1.4.282 CLI: agent_session_operation_unknown with the operation id): never a fresh start — the
# same command with --retry-launch gives that launch's outcome.
jq -n '{id: "local", ok: false, error: {code: "agent_session_operation_unknown",
    message: "Orca could not confirm the launch outcome; the agent may already be running and the prompt may already be submitted.",
    data: {launchOutcome: "unknown", retrySafe: true, operationId: "1796000000000-aaaa", nextSteps: ["Re-issue the exact same command …"]}}, _meta: {runtimeId: null}}' >"$AA/launch-lost.json"
adapter_run "$AM" "$LAUNCH_BLOCK" FAKE_CREATE="$AA/launch-lost.json" FAKE_CREATE_CODE=1
check "a lost answer: «LAUNCH UNKNOWN: <operationId>», exit 3, no «AGENT=» ($CODE: $SAID)" \
    eval '[ "$CODE" = 3 ] && [ "$OUT" = "LAUNCH UNKNOWN: 1796000000000-aaaa" ]'
# shellcheck disable=SC2034 # read by the check below (eval)
FIRST_CALL="$CALLS"
adapter_run "$AM" "${LAUNCH_BLOCK/R=\"\";/R=\"1796000000000-aaaa\";}" FAKE_CREATE="$AA/launch.json"
check "the retry with R=<operationId>: the very same command plus --retry-launch <operationId>, and the launch it had made ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "${FIRST_CALL% --json} --retry-launch 1796000000000-aaaa --json" ] && [ "$(head -n 1 <<<"$OUT")" = "AGENT=orca:term_task" ]'
check "the retry's answer kept beside the first one" eval '[ -s "$AD/s/launch-retry-1796000000000-aaaa.json" ] && [ -s "$AD/s/launch.json" ]'
jq -n '{id: "local", ok: false, error: {code: "invalid_argument", message: "--setup must be one of: run, skip, inherit"}}' >"$AA/launch-refused.json"
for case in "launch-refused.json|1|a create Orca refused before starting anything (invalid_argument)" \
    "down.json|1|Orca not running (runtime_unavailable)" "down.json|0|an ok:false answer with exit 0"; do
    IFS='|' read -r answer code name <<<"$case"
    adapter_run "$AM" "$LAUNCH_BLOCK" FAKE_CREATE="$AA/$answer" FAKE_CREATE_CODE="$code"
    check "$name: «LAUNCH REFUSED: <code>: …», exit 4, no «AGENT=» ($CODE: $SAID)" \
        eval '[ "$CODE" = 4 ] && contains "$OUT" "LAUNCH REFUSED: " && not contains "$OUT" "AGENT="'
done
launch_answer "$AA/launch-chat.json" "$W955" '.result.launch.outcome = {kind: "structured", sessionId: "s-1"}'
launch_answer "$AA/launch-other.json" "/srv/other-clone/agent-issue-955"
launch_answer "$AA/launch-9550.json" "$WT/agent-issue-9550"
for case in "|1|a create with no answer" "not-json.txt|0|a create answering no JSON" "launch.json|1|an answer of a launch with exit 1" \
    "launch-chat.json|0|an agent started as a chat, not in a terminal (Orca's wait for the setup is the terminal's)" \
    "launch-other.json|0|an agent in a worktree of another clone" "launch-9550.json|0|an agent in a worktree of another issue (agent-issue-9550)"; do
    IFS='|' read -r answer code name <<<"$case"
    adapter_run "$AM" "$LAUNCH_BLOCK" FAKE_CREATE="${answer:+$AA/$answer}" FAKE_CREATE_CODE="$code"
    check "$name: an error, exit 1, no «AGENT=» ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: " && not contains "$OUT" "AGENT="'
done
check "the block never removes a worktree, whatever Orca answered" not grep -q "^worktree rm" "$AD/calls"
check "the skill and the adapter never ask Orca for an agent of an existing worktree (agent launch) or a worker — worker-start only in the rule that forbids it" \
    eval 'not grep -qF "orca agent launch" "$SKILL" "$ADAPTER" && [ "$(grep -c "orchestration worker-start" "$SKILL" "$ADAPTER" | paste -sd " ")" = "$SKILL:1 $ADAPTER:0" ]'

echo "# the adapter: the setup of the task's worktree runs the kit, not Orca — the config's worktree_setup (#54, the owner's answers of 30.11.2026)"
check "the adapter has no setup policy of Orca any more (no «Setup policy», no wait-for-setup, no SETUP POLICY)" \
    eval 'not grep -qE "Setup policy|wait-for-setup|SETUP POLICY|setupAgentStartupPolicy" "$ADAPTER" "$SKILL"'
check "the skill and the adapter no longer repeat Orca's rule of the setup (no commandSourcePolicy, no orca repo show, no ORCA_* of a runner)" \
    eval 'not grep -qE "commandSourcePolicy|repo show|ORCA_ROOT_PATH|ORCA_WORKTREE_PATH|local-only|run-both|shared-only" "$ADAPTER" "$SKILL" "$KIT_ROOT/skill/agent-queue/references/autopilot.md"'
for want in '## The setup of the task'"'"'s worktree (SKILL steps 1 and 1b)' \
    'Orca makes the task'"'"'s worktree with `--setup skip`: it runs no setup there, and starts the agent at once. The kit runs the setup itself, synchronously and with its exit code' \
    'The command is the key `worktree_setup` of the project'"'"'s `.agent-queue/config.json`: `{"run": "<command>"}`, or null — the project needs none. The key is required: without it the starting session takes no task, and `agent-queue doctor` shows `!!`.' \
    'The kit runs `run` as it is — `bash -c` in the worktree, stdin from `/dev/null` — and reads neither `orca.yaml` nor the repository'"'"'s settings in Orca for it: Orca keeps using `orca.yaml` for worktrees of its own.' \
    '- The starting session, before its claim: `(cd -- "<M>" && "$Q" worktree-setup --check)`' \
    'exit 4: the config has no key `worktree_setup` — claim nothing and end with the reason (`agent-queue doctor` names it too)' \
    '- The task agent, after its points and picture and before any work (SKILL step 1b, item 3): `(cd -- "<M>" && "$Q" worktree-setup "<W>" "<S>/setup.log")`'; do
    check "the adapter says «$want»" grep -qF -- "$want" "$ADAPTER"
done
for want in '1. **The setup of the task'"'"'s worktree**, before claiming anything: `(cd -- "<M>" && "$Q" worktree-setup --check)`' \
    'Exit 4: the config has no key `worktree_setup` (the reason on stderr): claim nothing and end with the reason' \
    '| `worktree_setup` | the setup of a task'"'"'s worktree (steps 1 and 1b): `{"run": <command>}`, or null — the project needs none; required: without the key no task is taken |' \
    '4. **The right to start — one attempt**, right before the start: `(cd -- "<M>" && "$Q" starter "<owner>" <N> attempt)`. Under the lock of `claim` it checks that you lead the task — your id, not `pending`, not `blocked`, `in_progress` — and that no other launch of it is open, and records the attempt «🤖 Запускаю агента задачи (<owner>): попытка <id>.»: until its outcome (item 5) no session claims the task, so no other launch can follow yours before Orca answered.' \
    'Exit 4 with `open` not null: another launch of the task has no outcome yet — wait 30 seconds and run item 3 again from 1 (an attempt older than 15 minutes no longer counts).' \
    '`claim` takes no task whose launch of a task agent is open — an attempt (item 4) without its outcome, younger than 15 minutes: no second launch before the first one'"'"'s outcome.' \
    '2. **Take it over:** `(cd -- "<M>" && "$Q" confirm "<owner>" <N> "<starter>" "<name>" "<instance>")`, in a tool call of its own with a timeout of 10 minutes. Under the lock of `claim` — no claim, block or release of the kit falls between its read and its comment — it reads the thread now and confirms only while `<starter>` leads the task' \
    'and only for the launch `<starter>` recorded for you — «🤖 Запустил агента задачи <owner> (<starter>): worktree `<name>` (Orca <instance>) …, попытка <id>.» for an attempt of its present claim (step 1, items 4 and 5): while `<starter>` leads and that record is not there yet, it waits for it, up to 5 minutes.' \
    'A confirmation of that very launch written already — an earlier `confirm` whose answer was lost — counts while you lead the task: nothing is written twice' \
    '3. **The points, the picture, then the setup of your worktree** — in this order, before any other work:' \
    '1. **The points:** `(cd -- "<M>" && "$Q" self-check <N>) > <S>/points.json`, as step 2, «The points of the task», says. Exit 4 (no points, or sections not in the simple format): block (step 9) with the text step 2 gives — the setup does not run, nothing of the task is done.' \
    '2. **The picture:** `picture` of `points.json` not null (Rules, «Approved picture») — the block of the adapter, «Approved picture», with its id and link: the publication is in Orca'"'"'s list, with that link, not expired. Exit 0: then the block of the adapter «The picture opens», with the link: Orca'"'"'s built-in browser opens the link, finds the picture'"'"'s own file in its frame and loads it — the content the owner approved must open.' \
    'Exit 4 of either (not in the list, another link, expired; or it does not open): block (step 9) as step 3 says, with its line; exit 1 twice: block with the error — all before the setup.' \
    '3. **The setup:** `(cd -- "<M>" && "$Q" worktree-setup "<W>" "<S>/setup.log")`' \
    'It runs, synchronously in `<W>`, the command `worktree_setup.run` of the config as it is' \
    '«🤖 Подготовка worktree `<name>` не прошла (код <exit>): в неподготовленной worktree задачу не веду. Команда — `worktree_setup.run` конфига, журнал — `<S>/setup.log` на машине очереди. Почините подготовку проекта и снимите метку `agent:blocked`.»' \
    'exit 4 — the config has no key `worktree_setup`, or `<W>` is not at a commit of `origin/<base>`: block (step 9) the same way, with its reason from stderr instead of the code' \
    'Last, hand the end to the kit in a terminal of the main checkout (adapter, «Clean up», your own worktree). Orca refuses to remove a worktree from a terminal of that very worktree — `caller_terminal_in_target_workspace`, also from a process of its own —, so you ask Orca to open a terminal in the main checkout, and `"$Q" finish` runs there with the same arguments — your id, the issue, your worktree and the absolute path of `<S>/final.md` —; the terminal closes once it is over, after a success and after an error.' \
    '`"$Q" finish` checks that the task is merged and that you lead it, and removes only the worktree your confirmation names, the very Orca instance (exit 4 otherwise: nothing removed)' \
    'Orca does not confirm the terminal (it refuses, or it does not answer): the adapter'"'"'s block waits up to a minute for `finish` to start in it — started, it posts nothing, `finish` posts the outcome when it gets that far; not started, it posts the final comment itself, `<S>/final.md` with «⚠»: Orca did not confirm the terminal of the main checkout, Orca'"'"'s code when it named one, and the command that removes your instance — your worktree then stays for the owner. Do nothing after the block: Orca ends this session with your worktree.' \
    'The raw output — Orca'"'"'s answer, which carries the archive hook'"'"'s output, and the clean-up'"'"'s — goes only to a private file `<S>/finish-diagnostics-<random>.log` of its own on this machine, never to GitHub (`data_rule`); `<S>/final.md` is read once, before anything is written, and is never one of these files.' \
    'Every stage it reached is recorded in `<S>/finish-state.json`: the same command run again (by the owner, or a session asked to) goes on from there — it never removes, cleans up or posts twice.'; do
    check "SKILL.md says «$want»" grep -qF -- "$want" "$SKILL"
done
# The order of step 1b (review round 1 of the new count, finding 4): the hand-over, then the points and the picture,
# then the setup, then the predecessors' worktrees.
L_TAKE="$(grep -nF "2. **Take it over:**" "$SKILL" | cut -d: -f1)" L_POINTS="$(grep -nF "1. **The points:**" "$SKILL" | cut -d: -f1)"
L_PICTURE="$(grep -nF "2. **The picture:**" "$SKILL" | cut -d: -f1)" L_SETUP="$(grep -nF "3. **The setup:**" "$SKILL" | cut -d: -f1)"
L_PRED="$(grep -nF "4. **The predecessors' worktrees.**" "$SKILL" | cut -d: -f1)"
check "SKILL.md step 1b: confirm ($L_TAKE), the points ($L_POINTS), the picture ($L_PICTURE), the setup ($L_SETUP), the predecessors' worktrees ($L_PRED) — in that order" \
    eval '[ -n "$L_TAKE" ] && [ "$L_TAKE" -lt "$L_POINTS" ] && [ "$L_POINTS" -lt "$L_PICTURE" ] && [ "$L_PICTURE" -lt "$L_SETUP" ] && [ "$L_SETUP" -lt "$L_PRED" ]'
check "SKILL.md: no worktree whose instance no comment names blocks a takeover before salvage any more (no «не начинал работу»)" \
    eval 'not grep -qF "не начинал работу" "$SKILL" && grep -qF "A worktree whose instance no comment names — one whose starter could not post its launch, for one — stays as it is, its work salvaged and carried all the same" "$SKILL"'

echo "# the starting session's writes go through the kit's starter, under the lock of claim (#54; review round 1, findings 2 and 3)"
for want in "Every write of yours that decides who leads the task or who may be started — the takeover, the cancellation, the attempt of a launch and its outcome, a block — goes through the kit's \`starter\` command (below), under the lock of \`claim\`, against the thread as it is at that moment, never against an answer of \`owner\` you read before" \
    '- an agent works (`working`) in a worktree whose instance a confirmation of `previous` names, and its terminal is that agent'"'"'s — `orca:<handle>` of the agent is `previous` —: it leads: `(cd -- "<M>" && "$Q" starter "<owner>" <N> cancel "<previous>" "<instance>")`, which checks that link again under the lock;' \
    '- an agent terminal of the main checkout works on it (item 1) and is `previous` — its id `orca:<handle>` is `previous`, or a comment links it to `previous` («(orca:<handle>, прежде <previous>)», what a session resumed under a new handle writes, Rules) — it leads' \
    'Any other agent terminal there — a starting session whose agent took the task over, one that only claimed it before `previous` — leads nothing: go on;' \
    '- an agent works in a worktree whose instance another comment names — a launch or its outcome whose agent has not taken the task over, a confirmation of another agent than `previous`, or a confirmation of `previous` while another terminal works there: by the thread it leads nothing' \
    'Never return the task to `previous` for it: wait for its definite outcome — the adapter'"'"'s block with `T=500` — and run item 3 again from 1.' \
    '4. Nobody leads, with `pending` true → `(cd -- "<M>" && "$Q" starter "<owner>" <N> takeover)`' \
    'record the launch — `(cd -- "<M>" && "$Q" starter "<owner>" <N> launched "<attempt>" "orca:<handle>" "<name>" "<instance>")`' \
    'Every way out of this item gives the attempt its outcome' \
    '— the record the task agent waits for before it takes the task over (step 1b): an agent no record names takes nothing over.' \
    'A block of the starting session after its attempt is only `(cd -- "<M>" && "$Q" starter "<owner>" <N> failed "<attempt>" -)` with its comment on stdin' \
    'it writes the attempt'"'"'s outcome «🤖 Запуск агента задачи не удался (<owner>), попытка <attempt>.» and blocks the task only while you lead it — exit 4: another session or the task agent leads it now, nothing blocked.' \
    'Before an attempt (item 3) a block is `(cd -- "<M>" && "$Q" starter "<owner>" <N> block -)`, the same way.'; do
    check "SKILL.md step 1 says «$want»" grep -qF -- "$want" "$SKILL"
done
mapfile -t DIRECT < <(grep -nE 'gh issue comment <N> --repo <repo> --body "🤖 (Перехват подтверждён|Повторный захват ошибочный|Запустил агента задачи)|"\$Q" block <N> -\)` with its comment' "$SKILL" || true)
check "SKILL.md: no direct comment of a takeover, a cancellation or a launch, no plain block of the starting session — all through starter${DIRECT[0]:+: ${DIRECT[0]}}" [ "${#DIRECT[@]}" = 0 ]

echo "# the autopilot: a new attempt runs the setup again for the new base (#54; review round 1, finding 5)"
for want in '`git -C "<W>" fetch -q origin && git -C "<W>" reset --hard origin/<base> && git -C "<W>" clean -ffdx`' \
    'Then the setup again, before any work: `(cd -- "<M>" && "$Q" worktree-setup "<W>" "<S>/setup-<k>.log")`' \
    'Never go on in a worktree whose setup did not end with exit 0 for this base.'; do
    check "references/autopilot.md says «$want»" grep -qF -- "$want" "$KIT_ROOT/skill/agent-queue/references/autopilot.md"
done
check "references/autopilot.md no longer keeps the old setup for a new attempt" not grep -qF "the setup you ran in \`<W>\` (SKILL step 1b) stays" "$KIT_ROOT/skill/agent-queue/references/autopilot.md"

echo "# the adapter: the task agent's worktree and its Orca instance (#54)"
YOURS_BLOCK="$(adapter_block 'echo "KEY=')"
check "«Your worktree» has its block" contains "$YOURS_BLOCK" 'orca worktree ps --json'
YOURS_BLOCK="${YOURS_BLOCK//<N>/955}"
ps_answer "$AA/ps-mine.json" "$AM" "$W955|claude:working" "$WT/agent-issue-955-2"
adapter_run "$W955" "$YOURS_BLOCK" FAKE_PS="$AA/ps-mine.json"
check "in agent-issue-955: its path, its Orca instance and the identity key of that instance, exit 0 ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "W=$W955" "INSTANCE=inst-agent-issue-955" "KEY=wt2:local:inst-agent-issue-955")" ] && [ "$CALLS" = "worktree ps --json" ]'
adapter_run "$AM" "$YOURS_BLOCK" FAKE_PS="$AA/ps-mine.json"
check "in the main checkout: an error, exit 1, Orca not asked ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: this is no worktree agent-issue-955" && [ -z "$CALLS" ]'
adapter_run "$WT/agent-issue-9550" "$YOURS_BLOCK" FAKE_PS="$AA/ps-mine.json"
check "in agent-issue-9550: an error, exit 1 ($CODE: $SAID)" [ "$CODE" = 1 ]
ps_answer "$AA/ps-none.json" "$AM"
for case in "down.json|1|ps failing" "not-json.txt|0|ps answering no JSON" "ps-cut.json|0|a page of ps cut short" "ps-none.json|0|ps without a row of this worktree"; do
    IFS='|' read -r answer code name <<<"$case"
    adapter_run "$W955" "$YOURS_BLOCK" FAKE_PS="$AA/$answer" FAKE_PS_CODE="$code"
    check "$name: an error, exit 1, no «INSTANCE=» ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && not contains "$OUT" "INSTANCE="'
done
jq '.result.worktrees |= map(del(.identity))' "$AA/ps-mine.json" >"$AA/ps-nokey.json"
adapter_run "$W955" "$YOURS_BLOCK" FAKE_PS="$AA/ps-nokey.json"
check "ps without the identity of the instance: an error, exit 1 — no removal without its key ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && not contains "$OUT" "KEY="'

echo "# the adapter: the clean-up removes the task's worktree with Orca's answer — the very instance, by its identity key (#54; review round 1 of ba46118, finding 6)"
check "no removal of the adapter names a path any more" not grep -qE 'worktree rm --worktree "?path:' "$ADAPTER" "$SKILL"
RM_CMD="$({ grep -F 'x="$(orca worktree rm --worktree identity:<key> --run-hooks --json)"' "$ADAPTER" || true; } | sed "s|<key>|wt2:local:inst-agent-issue-955|")"
check "the clean-up removes the task worktree with Orca's answer and exit kept" contains "$RM_CMD" "e=\$?"
printf '%s\n' '{"id":"local","ok":true,"result":{"removed":true}}' >"$AA/rm.json"
adapter_run "$AD" "$RM_CMD" FAKE_RM="$AA/rm.json"
check "a worktree removed: «ok» true, exit 0, the instance named by its identity key ($CODE: $SAID)" \
    eval '[ "$OUT" = "{\"ok\":true,\"exit\":0,\"err\":null}" ] && [ "$CALLS" = "worktree rm --worktree identity:wt2:local:inst-agent-issue-955 --run-hooks --json" ]'
adapter_run "$AD" "$RM_CMD" FAKE_RM="$AA/down.json" FAKE_RM_CODE=1
check "a removal that fails shows «ok» false, its exit and the error ($CODE: $SAID)" \
    eval '[ "$(jq -r "[.ok, .exit, .err.code] | map(tostring) | join(\" \")" <<<"$OUT")" = "false 1 runtime_unavailable" ]'
for code in 1 0; do
    adapter_run "$AD" "$RM_CMD" FAKE_RM="" FAKE_RM_CODE="$code"
    check "a removal whose orca call gives no answer (exit $code): «ERROR … no answer», never silence ($CODE: $SAID)" \
        [ "$(grep -v '^jq: ' <<<"$OUT")" = "ERROR: orca worktree rm gave no answer (exit $code)" ]
done

echo "# the adapter: the agent's own worktree goes through a terminal of the main checkout (#66)"
# Orca refuses to remove a worktree from a terminal of that very worktree (caller_terminal_in_target_workspace), also
# from a process of its own: the blocks ask Orca for a terminal of the main checkout that does it — after a merge the
# kit's finish, otherwise Orca's removal and the clean-up. agent-check runs both end to end with a fake Orca that
# refuses the old way; here: what the blocks ask of Orca, what they say, and their command typed into a shell.
SETSID_LINES="$(awk '/^ *```bash$/ { f = 1; next } /^ *```$/ { f = 0 } f' "$ADAPTER" | grep -c setsid || true)"
check "no block of the adapter hands the agent's own worktree to a process of its own (setsid) any more" [ "$SETSID_LINES" = 0 ]
FINISH_BLOCK="$(adapter_block 'finish "$3" "$4" "$5" "$6"')"
OWN_BLOCK="$(adapter_block "'\$S/worktree-rm.json' '\$K' '\$S/cleanup.log'; exit")"
check "the adapter has the block of step 8 and the block of steps 1b and 9" eval '[ -n "$FINISH_BLOCK" ] && [ -n "$OWN_BLOCK" ]'
# own_fill <block> [<placeholder>=<value>...]: the block with the values of agent-issue-955 (or the ones given).
own_fill() {
    local b="$1" pair
    shift
    for pair in "$@" "<M>=$AM" "<S>=$AD/s" "<N>=955" "<owner>=orca:term_agent" "<W>=$W955" "<KEY>=wt2:local:inst-agent-issue-955" \
        "<repo>=acme/shop"; do
        b="${b//"${pair%%=*}"/"${pair#*=}"}"
    done
    printf '%s' "$b"
}
# A fake agent-queue of the terminal's login shell, in its HOME: logs its calls; `config worktree_cleanup.run` prints
# FAKE_CLEANUP (null by default); finish prints where it runs and its arguments, exit FAKE_FINISH_CODE (0).
mkdir -p "$AD/home/.local/bin"
cat >"$AD/home/.local/bin/agent-queue" <<'STUB'
#!/usr/bin/env bash
printf 'agent-queue %s\n' "$*" >>"$FAKE_CALLS"
case "$1" in
    config) printf '%s\n' "${FAKE_CLEANUP:-null}" ;;
    finish) printf 'finish in %s:' "$PWD"; printf ' %s' "${@:2}"; printf '\n'; exit "${FAKE_FINISH_CODE:-0}" ;;
esac
STUB
chmod +x "$AD/home/.local/bin/agent-queue"
# typed <command> <shell> [<variable>=<value>...]: the command Orca types into the login shell of the new terminal, in the
# main checkout, with the fake orca and agent-queue; TYPED — what the shell printed (a line after the command shows
# whether the shell went on).
typed() {
    local cmd="$1" shell="$2"
    shift 2
    TYPED="$(cd "$AM" && env FAKE_CALLS="$AD/calls" HOME="$AD/home" PATH="$AD/bin:$PATH" ORCA_TERMINAL_HANDLE=term_main_7 "$@" \
        "$shell" -c "$cmd"$'\n''echo "the shell went on"' 2>&1)" || true
}
# the_command: the --command Orca was asked to run, from the calls of the fake orca.
the_command() { sed -n 's/^terminal create --worktree path:[^ ]* --title .* --command \(.*\) --json$/\1/p' "$AD/calls" | head -n 1; }
printf '%s\n' '{"id":"1","ok":true,"result":{"terminal":{"handle":"term_main_7","worktreePath":"'"$AM"'"}}}' >"$AA/tcreate.json"
printf '%s\n' '{"id":"1","ok":false,"error":{"code":"runtime_timeout","message":"Timed out waiting for the Orca runtime."}}' >"$AA/tcreate-lost.json"

FILLED="$(own_fill "$FINISH_BLOCK")"
rm -f "$AD/s/finish.json" "$AD/s/terminal-create.json"
adapter_run "$W955" "$FILLED" FAKE_TCREATE="$AA/tcreate.json" ORCA_TERMINAL_HANDLE=term_agent
# shellcheck disable=SC2034 # read by the checks below (eval)
WANT_TC="terminal create --worktree path:$AM --title agent-queue finish #955 --command bash -c '{ cd -- \"\$1\" && \"\$HOME/.local/bin/agent-queue\" finish \"\$3\" \"\$4\" \"\$5\" \"\$6\"; } >\"\$2\" 2>&1; echo \"exit=\$?\" >>\"\$2\"' _ '$AM' '$AD/s/finish.json' 'orca:term_agent' '955' '$W955' '$AD/s/final.md'; exit --json"
check "step 8: one terminal create in the main checkout, its command the kit's finish with the agent's arguments, then exit; Orca confirmed — «TERMINAL», exit 0, nothing more asked ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "TERMINAL: a terminal of the main checkout finishes $W955 — do nothing more" ] && [ "$CALLS" = "$WANT_TC" ]'
check "… Orca's answer kept privately in S (terminal-create.json)" \
    eval 'grep -qF term_main_7 "$AD/s/terminal-create.json" && [ "$(stat -c %a "$AD/s/terminal-create.json")" = 600 ]'
CMD8="$(the_command)"
for shell in bash sh; do
    rm -f "$AD/s/finish.json"
    : >"$AD/calls"
    typed "$CMD8" "$shell"
    check "step 8, its command typed into $shell in the main checkout: finish runs there with the agent's id (not the terminal's), the issue, the worktree and final.md, its answer and exit in finish.json, then the shell ends (${TYPED:-nothing})" \
        eval '[ -z "$TYPED" ] && [ "$(cat "$AD/s/finish.json")" = "$(printf "%s\n" "finish in $AM: orca:term_agent 955 $W955 $AD/s/final.md" "exit=0")" ] && [ "$(cat "$AD/calls")" = "agent-queue finish orca:term_agent 955 $W955 $AD/s/final.md" ]'
done
rm -f "$AD/s/finish.json"
typed "$CMD8" sh FAKE_FINISH_CODE=1
check "… finish failing: its exit in finish.json, and the shell ends after the error too (${TYPED:-nothing})" \
    eval '[ -z "$TYPED" ] && [ "$(tail -n 1 "$AD/s/finish.json")" = "exit=1" ]'
for bad in "<W>=$WT/agent-issue-955'x" '<S>=s' "<owner>=orca:term\\x"; do
    adapter_run "$W955" "$(own_fill "$FINISH_BLOCK" "$bad")" FAKE_TCREATE="$AA/tcreate.json"
    check "step 8 with ${bad%%=*} «${bad#*=}» (a quote, a backslash, a path that is not absolute): «ERROR», exit 1, Orca not asked ($CODE: $SAID)" \
        eval '[ "$CODE" = 1 ] && [[ "$OUT" == ERROR:* ]] && [ -z "$CALLS" ]'
done
printf '{}\n' >"$AD/s/finish.json"
adapter_run "$W955" "$FILLED" FAKE_TCREATE="$AA/tcreate-lost.json" FAKE_TCREATE_CODE=1
check "step 8, Orca did not confirm the terminal (runtime_timeout) but finish.json is there — finish started: «STARTED», exit 0, nothing posted, no wait ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "STARTED: Orca did not confirm the terminal (exit 1), but finish started in it" && [ "$(grep -c "" <<<"$CALLS")" = 1 ] && not grep -q "^gh \|^sleep" <<<"$CALLS"'
rm -f "$AD/s/finish.json"

FILLED="$(own_fill "$OWN_BLOCK")"
adapter_run "$W955" "$FILLED" FAKE_TCREATE="$AA/tcreate.json" ORCA_TERMINAL_HANDLE=term_agent
# shellcheck disable=SC2034 # read by the checks below (eval)
WANT_TC="terminal create --worktree path:$AM --title agent-queue: worktree of #955 --command bash -c 'umask 077; cd -- \"\$1\" || exit; orca worktree rm --worktree \"identity:\$3\" --run-hooks --json >\"\$2\" 2>&1; e=\$?; echo \"exit=\$e\" >>\"\$2\"; [ \"\$e\" = 0 ] || exit; x=\"\$(\"\$HOME/.local/bin/agent-queue\" config worktree_cleanup.run 2>/dev/null)\" || { echo \"agent-queue config failed: no clean-up\" >\"\$4\"; echo \"exit=1\" >>\"\$4\"; exit; }; [ \"\$x\" != null ] || exit; bash -c \"\$x\" </dev/null >\"\$4\" 2>&1; echo \"exit=\$?\" >>\"\$4\"' _ '$AM' '$AD/s/worktree-rm.json' 'wt2:local:inst-agent-issue-955' '$AD/s/cleanup.log'; exit --json"
check "steps 1b and 9: one terminal create in the main checkout, its command Orca's removal of the agent's instance by its key, then the clean-up, then exit; «ASKED», exit 0 ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "ASKED: Orca was asked for a terminal of the main checkout that removes your worktree (exit 0) — do nothing more" ] && [ "$CALLS" = "$WANT_TC" ]'
CMD9="$(the_command)"
adapter_run "$W955" "$FILLED" FAKE_TCREATE="$AA/tcreate-lost.json" FAKE_TCREATE_CODE=1
check "… Orca did not confirm the terminal: «ASKED» all the same, no wait, nothing posted — the agent checks nothing after asking ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && contains "$OUT" "ASKED: Orca was asked for a terminal of the main checkout that removes your worktree (exit 1)" && [ "$(grep -c "" <<<"$CALLS")" = 1 ]'
adapter_run "$W955" "$(own_fill "$OWN_BLOCK" "<KEY>=wt2:local:inst'x")" FAKE_TCREATE="$AA/tcreate.json"
check "… a key with a quote: «ERROR», exit 1, Orca not asked ($CODE: $SAID)" eval '[ "$CODE" = 1 ] && [[ "$OUT" == ERROR:* ]] && [ -z "$CALLS" ]'
printf '%s\n' '{"id":"1","ok":true,"result":{"removed":true}}' >"$AA/rm.json"
printf '%s\n' '{"id":"1","ok":false,"error":{"code":"worktree_archive_hook_failed","message":"Archive hook failed."}}' >"$AA/rm-refused.json"
for shell in bash sh; do
    rm -f "$AD/s/worktree-rm.json" "$AD/s/cleanup.log"
    : >"$AD/calls"
    # shellcheck disable=SC2016 # the clean-up's own command, run by bash -c in the terminal
    typed "$CMD9" "$shell" FAKE_RM="$AA/rm.json" FAKE_CLEANUP='echo "cleaned in $PWD"'
    check "steps 1b and 9, its command typed into $shell in the main checkout: Orca removes the instance by its key with its archive hook, then the clean-up runs there, both kept privately, then the shell ends (${TYPED:-nothing})" \
        eval '[ -z "$TYPED" ] && [ "$(cat "$AD/calls")" = "$(printf "%s\n" "worktree rm --worktree identity:wt2:local:inst-agent-issue-955 --run-hooks --json" "agent-queue config worktree_cleanup.run")" ] && grep -qx "exit=0" "$AD/s/worktree-rm.json" && [ "$(cat "$AD/s/cleanup.log")" = "$(printf "%s\n" "cleaned in $AM" "exit=0")" ] && [ "$(stat -c %a "$AD/s/worktree-rm.json") $(stat -c %a "$AD/s/cleanup.log")" = "600 600" ]'
done
rm -f "$AD/s/worktree-rm.json" "$AD/s/cleanup.log"
: >"$AD/calls"
typed "$CMD9" sh FAKE_RM="$AA/rm-refused.json" FAKE_RM_CODE=1 FAKE_CLEANUP='echo cleaned'
check "… Orca refuses the removal: its answer and exit 1 kept, no clean-up, the shell ends after the error too (${TYPED:-nothing})" \
    eval '[ -z "$TYPED" ] && grep -qF worktree_archive_hook_failed "$AD/s/worktree-rm.json" && grep -qx "exit=1" "$AD/s/worktree-rm.json" && [ ! -e "$AD/s/cleanup.log" ] && not grep -q "^agent-queue" "$AD/calls"'
rm -f "$AD/s/worktree-rm.json"
typed "$CMD9" sh FAKE_RM="$AA/rm.json"
check "… a config without worktree_cleanup (null): removed, no clean-up, the shell ends (${TYPED:-nothing})" \
    eval '[ -z "$TYPED" ] && grep -qx "exit=0" "$AD/s/worktree-rm.json" && [ ! -e "$AD/s/cleanup.log" ]'
rm -f "$AD/s/worktree-rm.json"

echo "# the agent: the approved picture of a task (v8) — checked, built, compared in the self-check, never deleted"
for want in '- **Approved picture.** A task whose thread has a section `## Утверждённая картина`' \
    "the entry rule (v8) writes it into the issue body after the owner's «Утверждаю» to the picture of the task: \`- Ссылка: <link>\`, \`- id: <id>\`, \`- Срок: <expiry>\` (when the link has one) and what the picture shows for the task (its section of the page, the screens and states) — has a public Orca artifact the owner approved." \
    'A newer section of that name in a comment of the issue author replaces the earlier one: the newest counts.' \
    'A later comment of the issue author that says just «без картины» — the whole comment, letter case free, with blanks around it and at most a full stop after it; never a «🤖» comment, and never a comment that says anything more — cancels the section: the task goes as one without it (no check, no comparison) until a newer section is posted.' \
    'Exit 4 with «cannot be read for sure» on stderr: the sections are not in the simple format (Rules, «The sections of a task») — block the same way with «🤖 Разделы задачи не читаются однозначно: <причины из stderr>. Перепишите их простым Markdown: заголовок — строка `## <название>` с начала строки, вне блоков кода и HTML; пункты «Готово, когда» и «Критерии приёмки» — обычный список (`- пункт`, продолжение — следующей строкой без пустой между ними), без блоков кода и HTML (код в обратных кавычках можно); раздел картины — без блоков кода и HTML. Затем снимите метку `agent:blocked`.»' \
    '- **The sections of a task** are read in one simple format, by `"$Q" self-check <N>`, and `merge` reads them the same way' \
    'Anything else is not guessed: `self-check` refuses it with the section and the line (exit 4, step 2), and the owner rewrites it.' \
    'The section in force is the one `"$Q" self-check <N>` prints as `picture` (null: none in force) — the kit reads the thread by this rule, and `merge` by the same one.' \
    'Only for such a task: check that the artifact is there before any work (step 3) and again before the self-check (step 5) — adapter, «Approved picture» —, build what it shows and compare your result with it (step 5).' \
    'Never `update` that artifact: you work by the version the owner approved.' \
    "Never delete it either, merged or not: whether its link goes or stays the owner decides in Orca's artifacts panel — the final comment names its id (step 8)." \
    'A task with an approved picture (Rules): first check that it is there — the block of the adapter, «Approved picture», with the id and link of the section, and that it opens (the adapter'"'"'s «The picture opens»); both run in step 1b, item 3, before the setup of your worktree.' \
    'Exit 4 (`NOT AVAILABLE`: gone, another link or expired): block (step 9) with its line and «🤖 Утверждённой картины нет в Orca: <причина из строки>. Без неё задачу не веду: покажите картину заново и добавьте комментарием новый раздел «Утверждённая картина» (правило входа) или ответьте «без картины»» — without the picture nothing of the task is done.' \
    'Exit 1: run it again; failing again, block (step 9) with the error.' \
    'The same check runs again before the self-check (step 5), and whenever the picture does not open.' \
    "Build what its part for this task shows: the steps («было → станет»), the screens and states when it has them — their layout, elements and interface texts (labels, buttons, headings) —, «Не делаем» and «Готово, когда». Its data are invented: never copy them into the code or the fixtures." \
    'Other tasks on the same page are not part of this task.' 'Never change the picture or its publication.' \
    'an approved picture gone, with another link, expired or not opening (steps 1b and 3)'; do
    check "SKILL.md says «$want»" grep -qF -- "$want" "$SKILL"
done
STEP3_PART="$(awk 'index($0, "### 3. Your worktree") == 1 { f = 1 } f && index($0, "### 4. Code and tests") == 1 { exit } f' "$SKILL")"
check "step 3: a gone or expired picture blocks asking to show the picture again or to answer «без картины»" \
    contains "$STEP3_PART" "«🤖 Утверждённой картины нет в Orca: <причина из строки>. Без неё задачу не веду: покажите картину заново и добавьте комментарием новый раздел «Утверждённая картина» (правило входа) или ответьте «без картины»»"
# skill_at <text>: the byte offset of the first place in SKILL.md that holds the text.
skill_at() { grep -boF -- "$1" "$SKILL" | head -n 1 | cut -d: -f1; }
# skill_part <from> <to>: SKILL.md from the line that starts with <from> up to the line that starts with <to>.
skill_part() { awk -v a="$1" -v z="$2" 'index($0, a) == 1 { f = 1 } f && index($0, z) == 1 { exit } f' "$SKILL"; }
CHECK3="$(skill_at 'first check that it is there — the block of the adapter')" WORK3="$(skill_at 'Your worktree `<W>` is the task'"'"'s: Orca made it from `origin/<base>`, and you ran its setup (step 1b) before any work.')"
CHECK5="$(skill_at 'check that it is there first, as in step 3')" FILE5="$(skill_at 'Fill the file in:')"
OPEN3="$(skill_at 'before any work, open the picture by its link as the adapter'"'"'s «How to open the link» says: the content of the approved publication must open')"
check "the picture is checked and opened before any work in the worktree (step 3: check at $CHECK3, opened at $OPEN3, work at $WORK3) and checked before the self-check is filled in (step 5: check at $CHECK5, file at $FILE5)" \
    eval 'after "$CHECK3" "$OPEN3" "$WORK3" && after "$OPEN3" "$WORK3" && after "$CHECK5" "$FILE5"'
# The starting session and the task agent (#54, the owner's fallback «б» of 30.11.2026): Orca makes the worktree with
# --setup skip and starts the agent at once, the agent runs the setup itself; a lost launch is retried by its
# operation id; a worktree whose instance no comment names is salvaged, never removed, and
# never blocks a takeover; the hand-over is confirmed under the lock of claim.
STEP1_PART="$(skill_part '### 1. Claim and start the task agent' '### 1b. ')"
STEP1B_PART="$(skill_part '### 1b. Take the task over' '### 2. ')"
for want in '1. **The setup of the task'"'"'s worktree**, before claiming anything' \
    'Its worktrees stay — those whose instance no comment names too, where Orca may still run its setup: the task agent salvages their work and carries it over (step 1b).' \
    '- an agent works in a worktree whose instance no comment names: go on (item 4); the task agent waits for it before it salvages that worktree (step 1b).' \
    'Exit 4 with `open` null: someone claimed the task after you, or a label holds it: start nothing' \
    'Orca makes the worktree `agent-issue-<N>` from `origin/<base>`, linked to the issue, runs no setup there (`--setup skip`) and starts the agent in it at once' \
    '«🤖 Запустил агента задачи orca:<handle> (<owner>): worktree `<name>` (Orca <instance>) от origin/<base>, попытка <attempt>. Подготовку worktree он запускает сам, задачу дальше ведёт он.»' \
    'Exit 3 `LAUNCH UNKNOWN: <operationId>`: Orca'"'"'s answer was lost — the agent may run already. Run the block again after 15 seconds with `R="<operationId>"` at its start: the same command with `--retry-launch`, which gives the outcome of that launch and never starts a second agent.' \
    'Never start it anew without `R`.' \
    'never a fresh start, never a removal: Orca may have made the worktree and started the agent.' \
    'A block of the starting session after its attempt is only `(cd -- "<M>" && "$Q" starter "<owner>" <N> failed "<attempt>" -)` with its comment' \
    '«сразу»: tell the user that the task agent orca:<handle> does the task in that worktree, and do nothing more of the task.'; do
    check "SKILL.md step 1 (the starting session) says «$want»" contains "$STEP1_PART" "$want"
done
check "SKILL.md step 1 no longer blocks on a worktree whose agent never started" \
    eval 'not contains "$STEP1_PART" "never started" && not contains "$STEP1_PART" "no comment of the thread names"'
for want in 'Orca started you in the task'"'"'s worktree at once, without a setup: you run it yourself (item 3) — after you took the task over and checked its points and picture, before any work of the task.' \
    'Then it posts «🤖 Перехват подтверждён (<owner>): агент задачи, запустил <starter>; worktree `<name>` (Orca <instance>).»' \
    'моя worktree \`<name>\` (Orca <instance>) пустая — удаляю её."`' \
    'Otherwise take their work over without losing it — every one of them, also one whose instance no comment names:' \
    '1. The adapter waits until no agent still writes in them (`T=500`).' \
    'A predecessor'"'"'s worktree is removed (adapter, «Clean up») only when a comment of the thread names its Orca `instance` — the launch comment of a starting session or the confirmation of a task agent: Orca made it without a setup of its own, so nothing of Orca runs there' \
    'A worktree whose instance no comment names — one whose starter could not post its launch, for one — stays as it is, its work salvaged and carried all the same: no comment shows that Orca made it without a setup of its own, so Orca may still run one there. The final comment names it for the owner.'; do
    check "SKILL.md step 1b (the task agent) says «$want»" contains "$STEP1B_PART" "$want"
done
check "SKILL.md no longer waits for the setup itself or reads its output" not grep -qE 'SETUP (DONE|ENDED|RUNNING|UNCONFIRMED|NOT RUN)|Setup of the worktree|EnterWorktree' "$SKILL"
check "SKILL.md no longer removes and re-creates a worktree whose setup was not confirmed" not grep -qF 'remove the worktree and create it again (at most 3 attempts)' "$SKILL"
for want in "4. Last, when \`<W>\` holds nothing that is not on \`origin\` — \`git -C \"<W>\" status --porcelain\` and \`git -C \"<W>\" log --oneline HEAD --not --remotes=origin\` print nothing —, remove your own worktree through a terminal of the main checkout (adapter, «Clean up», your own worktree: Orca refuses the removal from a terminal of that very worktree): Orca removes your instance with the project's archive hook, then the config's \`worktree_cleanup\` runs there, when it has one; no final comment — the comment of item 3 is there." \
    "You check and post nothing after asking for the terminal: a terminal that does not open, or a removal Orca refuses, leaves your worktree without a clean-up — the next takeover may remove it by its rules (step 1b). Orca ends this session with your worktree. Otherwise keep it: the next takeover salvages it." \
    "and remove your worktree as your last action — through a terminal of the main checkout, as step 9 does (adapter, «Clean up», your own worktree): nothing was done in it. End;"; do
    check "SKILL.md steps 8 and 9: «$want»" grep -qF -- "$want" "$SKILL"
done
check "step 3: a picture whose content does not open blocks before any work" \
    grep -qF "It does not open — an error of Orca, the page or its file gone — block (step 9) with Orca's answer, as for exit 4 above: nothing of the task is done without it." "$SKILL"
START_PART="$(skill_part '## Start' '## Rules')"
MERGE_PART="$(skill_part '### 7. Update the main checkout' '### 8. Clean up and report')"
STEP8_PART="$(skill_part '### 8. Clean up and report' '### 9. Block')"
check "Start and step 7 hold nothing of the picture — no deletion after the merge, no marker for a successor (Start ${#START_PART}, step 7 ${#MERGE_PART} bytes)" \
    eval '[ -n "$START_PART" ] && [ -n "$MERGE_PART" ] && not grep -qiE "mock-?ups?|макет|pictures?|картин|artifact" <<<"$START_PART$MERGE_PART"'
check "step 8: the final comment of a task with the section says that its picture was not deleted, with its id, and that the owner decides in Orca's artifacts panel" \
    contains "$STEP8_PART" "for a task with an approved picture (Rules) the line «Картина не удалялась (id <id>): удалить или оставить — решает владелец в панели артефактов Orca», «Не проверено»"
check "step 8 deletes no picture and runs no Orca artifact command" not grep -qE "artifacts |Картина удалена|удалите ссылку" <<<"$STEP8_PART"
mapfile -t KIT_DELETES < <(grep -nE 'artifacts (delete|unshare)|mockups/|pictures/' "$KIT_ROOT/templates/agent-queue.md" "$SKILL" "$ADAPTER" || true)
check "neither the rule's template, SKILL.md nor the adapter runs artifacts delete or unshare, or keeps a marker in <cache>/mockups/ or <cache>/pictures/${KIT_DELETES[0]:+: ${KIT_DELETES[0]}}" \
    [ "${#KIT_DELETES[@]}" = 0 ]
PICTURE_ADAPTER="$(awk '/^## Approved picture/ { f = 1 } f && /^## Clean up/ { exit } f' "$ADAPTER")"
for want in "## Approved picture (SKILL steps 3 and 5)" \
    "Only for a task with the section «Утверждённая картина» in force (SKILL, «Rules»; \`picture\` of \`\"\$Q\" self-check <N>\`): a public Orca artifact the owner approved before the task was enqueued." \
    "You only check and view it: you never change or remove it, merged or not — whether its link goes or stays the owner decides in Orca's artifacts panel." \
    "Orca's artifact commands run as \`\"\$O\"\`, \`$O_LINE\` — never a bare \`orca\`: on Linux outside an Orca terminal that is GNOME's screen reader." \
    "\`artifacts list\` pages the artifacts of the owner's Orca account (\`result.artifacts[]\`: \`artifact.slug\` — the id —, \`artifact.expiresAt\`, \`artifact.deletedAt\`, \`shareUrl\` — the link; \`result.nextCursor\` while there is a next page, for \`--cursor\`)." \
    "The block — before step 3 and before the self-check (step 5); \`<id>\` and \`<link>\` from the section (\`id\` and \`link\` of \`picture\`)." \
    "It runs as written with and without \`set -euo pipefail\`: every answer of Orca and every jq is checked on its own, and an answer counts only as exactly one JSON object of the expected shape" \
    "Exit 0 \`PRESENT\` — the artifact of the id has the task's link and its link has not expired (\`expiresAt\` a real date, later than now to the fraction of a second, or none): go on." \
    "Exit 4 \`NOT AVAILABLE\` — no artifact of the account has the id, the artifact of the id has another link, or its link has expired: block (SKILL step 3)." \
    "Exit 1 \`ERROR\` — Orca failed or did not answer with exactly one list (a page that fails is never the end of the list), a jq failed, or an expiry that is no date: run it again; failing again, block (SKILL step 9) with the error." \
    "### How to open the link" "Reading the link without a browser (curl, a fetch tool) gives only the frame page, never the picture." \
    "Open it this way (SKILL steps 3 and 5), \`<link>\` the link of the section" \
    "the way checked on a real publication with Orca 1.4.261, by a Claude agent and by Codex" \
    "Open the approved picture in Orca's built-in browser: it shows the page the owner saw. Reading the link without a browser (curl, a fetch tool) gives only Orca's frame page, without the picture." \
    '1. "$O" tab create --url "<link>" --json — result.browserPageId is your page <P>; then "$O" wait --page <P> --load load --json.' \
    '2. "$O" screenshot --page <P> --json and look at the PNG it names: the picture as the owner saw it, inside Orca'"'"'s frame.' \
    '3. "$O" eval --page <P> --expression "document.querySelector('"'"'iframe'"'"').src" --json — result.result is the address of the picture'"'"'s own file' \
    '"$O" goto --page <P> --url "<that address>" --json opens it alone in your tab.' \
    '4. When done: "$O" tab close --page <P> --json. Never touch another tab.' \
    "If it does not open (an error of Orca, the page gone), block the task (SKILL step 9) with Orca's answer; never guess the picture."; do
    check "the adapter's «Approved picture» says «$want»" contains "$PICTURE_ADAPTER" "$want"
done
check "the text «How to open the link» has no placeholder but <link> (and <ref> of a click)" \
    eval '[ "$(grep -oE "<[a-z]+>" <<<"$(awk "/^\`\`\`text\$/ { f = 1; next } f && /^\`\`\`\$/ { exit } f" <<<"$PICTURE_ADAPTER")" | sort -u | paste -sd " ")" = "<link> <ref>" ]'

bare="$(grep -nE '(^|[^-a-zA-Z_./])orca ' <<<"$PICTURE_ADAPTER" || true)"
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
check "every Bash block of the adapter that runs \"\$O\" sets $O_LINE itself ($o_blocks blocks, $o_missing without)" eval '[ "$o_blocks" = 2 ] && [ "$o_missing" = 0 ]'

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
check "check: the approved picture on page 2, its link, not expired — exit 0 «PRESENT» with its expiry, both pages read and no other call of Orca, the bare orca never run ($CODE: $SAID)" \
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

echo "# the adapter's «The picture opens» block, run as written with a fake browser of Orca (#54; review round 1 of ba46118, finding 3)"
OPENS_BLOCK="$(adapter_block 'echo "OPENS: $L')"
check "«The picture opens» has its block, and binds \"\$O\" itself" eval 'contains "$OPENS_BLOCK" "$O_LINE; L=\"<link>\"; P=\"\""'
BD="$AD/browser"
mkdir -p "$BD/bin"
# A fake browser of Orca 1.4.282 (the shapes a real publication gave, values invented): tab create answers a page (or,
# with FAKE_BR_TAB=fail, an error); wait and goto ok (goto, with FAKE_BR_GOTO=fail, ok false); eval of the frame's iframe
# gives FAKE_BR_SRC, eval of the loaded file gives {status, text} of FAKE_BR_FILE («<status> <characters>»); with
# FAKE_BR_EVAL=fail every eval answers ok false; tab close ok. Each call is logged to FAKE_BR_CALLS.
cat >"$BD/bin/orca-ide" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_BR_CALLS"
case "$1 ${2:-}" in
    "tab create") [ "${FAKE_BR_TAB:-}" != fail ] || { echo '{"ok":false,"error":{"code":"browser_unavailable"}}'; exit 1; }
        echo '{"ok":true,"result":{"browserPageId":"page-9"}}' ;;
    "wait --page" | "tab close") echo '{"ok":true,"result":{"state":"load"}}' ;;
    "goto --page") [ "${FAKE_BR_GOTO:-}" != fail ] || { echo '{"ok":false,"error":{"code":"navigation_failed"}}'; exit 1; }
        echo '{"ok":true,"result":{"url":"x","title":"t","effects":[]}}' ;;
    "eval --page")
        [ "${FAKE_BR_EVAL:-}" != fail ] || { echo '{"ok":false,"error":{"code":"eval_failed"}}'; exit 1; }
        case "$*" in
            *iframe*) jq -nc --arg s "${FAKE_BR_SRC:-}" '{ok: true, result: {origin: "o", result: $s}}' ;;
            *) IFS=': ' read -r st tx <<<"${FAKE_BR_FILE:-200 10}"; jq -nc --argjson s "$st" --argjson t "$tx" '{ok: true, result: {origin: "o", result: ({status: $s, text: $t} | tojson)}}' ;;
        esac ;;
    *) echo '{"ok":false,"error":{"code":"not_in_this_fake"}}'; exit 1 ;;
esac
STUB
chmod +x "$BD/bin/orca-ide"
# opens_run [<variable>=<value>...]: the block for the link of the section, run as written (bash -c, no errexit), and once
# more under set -euo pipefail with inherit_errexit: the same exit and output expected.
opens_run() {
    local strict
    : >"$BD/calls"
    CODE=0
    OUT="$(env ORCA_CLI_COMMAND="$BD/bin/orca-ide" FAKE_BR_CALLS="$BD/calls" "$@" bash -c "${OPENS_BLOCK//<link>/$LINK}" 2>&1)" || CODE=$?
    # shellcheck disable=SC2034 # read by the checks below (eval)
    BCALLS="$(cat "$BD/calls")"
    strict=0
    [ "$(env ORCA_CLI_COMMAND="$BD/bin/orca-ide" FAKE_BR_CALLS="$BD/strict-calls" "$@" bash -c "set -euo pipefail; shopt -s inherit_errexit; ${OPENS_BLOCK//<link>/$LINK}" 2>&1)" = "$OUT" ] || strict=1
    [ "$strict" = 0 ] || OUT="$OUT (differs under set -euo pipefail)"
}
opens_run FAKE_BR_SRC="https://share.example.invalid/files/picture.html" FAKE_BR_FILE="200:12931"
check "the picture's own file loads with HTTP 200 and text: exit 0 «OPENS» ($CODE: $OUT)" eval '[ "$CODE" = 0 ] && [ "$OUT" = "OPENS: $LINK — its own file loads (HTTP 200, 12931 characters of text)" ]'
check "… it opened the link, waited for it, read the frame's iframe, went to the file, waited, read it, and closed its tab — in this order" \
    eval '[ "$(cut -d" " -f1-2 <<<"$BCALLS" | paste -sd ",")" = "tab create,wait --page,eval --page,goto --page,wait --page,eval --page,tab close" ] && grep -qx -- "tab create --url $LINK --json" <<<"$BCALLS" && grep -qx -- "goto --page page-9 --url https://share.example.invalid/files/picture.html --json" <<<"$BCALLS"'
for case in "FAKE_BR_SRC=|holds no picture|the page of the link holds no frame of a picture (no publication there)" \
    "FAKE_BR_SRC=https://share.example.invalid/files/picture.html FAKE_BR_FILE=404:49|answers HTTP 404|its file answers 404" \
    "FAKE_BR_SRC=https://share.example.invalid/files/picture.html FAKE_BR_FILE=200:0|is empty|its file is empty" \
    "FAKE_BR_SRC=https://share.example.invalid/files/picture.html FAKE_BR_GOTO=fail|did not load|its file does not load"; do
    IFS='|' read -r vars said name <<<"$case"
    # shellcheck disable=SC2086 # the variables of the case
    opens_run $vars
    check "$name: exit 4 «NOT OPENED … $said», its tab closed ($CODE: $OUT)" \
        eval '[ "$CODE" = 4 ] && contains "$OUT" "NOT OPENED: $LINK" && contains "$OUT" "$said" && grep -qx -- "tab close --page page-9 --json" <<<"$BCALLS"'
done
opens_run FAKE_BR_TAB=fail
check "Orca's browser opens no tab: exit 1 «ERROR», never «NOT OPENED» or «OPENS» ($CODE: $OUT)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: " && not contains "$OUT" OPEN'
opens_run FAKE_BR_EVAL=fail
check "Orca does not read the page: exit 1 «ERROR», its tab closed ($CODE: $OUT)" \
    eval '[ "$CODE" = 1 ] && contains "$OUT" "ERROR: " && grep -qx -- "tab close --page page-9 --json" <<<"$BCALLS"'
for want in '### The picture opens (SKILL steps 1b and 3)' \
    'Right after the block above (exit 0), still before the setup of the worktree: the content of the approved publication must open'; do
    check "the adapter says «$want»" grep -qF -- "$want" "$ADAPTER"
done

finish
