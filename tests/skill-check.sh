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
# «ТЗ: утверждаю», the design — one board page maket/index.html, the only file of maket/, loading only from the hosts
# the review browser lets through — reviewed with --dir, «Дизайн: утверждаю», the plan naming its frames: five times the
# owner, no Claude page, Artifact read or Claude Design; every showing is an Orca artifact run by "$O"
# (ORCA_CLI_COMMAND, else orca-ide), and its Bash blocks, run as written with fake Orca CLIs first in PATH (one that
# keeps the records of shared paths as Orca does: a share always makes a new artifact, an update or unshare needs the
# path's record), exit with the codes the skill names: step 1 lists the artifacts («ok» and not the list; a headless
# Orca server and no Orca CLI at all — a PATH without any real Orca — exit 1, the bare orca never run); the showing
# publishes only the file of the commit the last review saw, byte for byte (an edit after it, one git status hides, an
# untracked or ignored file in docs/mvp/, a symbolic link, HEAD or another name in place of the SHA: exit 4, nothing
# published; a failing git exit 1), updates what Orca has a record of and shares only what it has none of, so a showing
# again after an interrupted one makes no second artifact (Orca's refusals artifact_sharing_disabled and
# sharing_unavailable_on_host and a failing share: exit 2); the take-down, right after the answer to the launch question
# and before the push, enqueue-plan and the removal of the worktree, unshares all three paths, also without the worktree
# (one still public named, exit 2); the Bash block
# of its step 8, run as written with the kit's merge-lock and a git that fails where told, writes, commits and pushes
# the line only from a main checkout it read without an error (a failing fetch, branch, status, rev-parse or ls-tree:
# exit 1, nothing written, no commit, push or reset, the lock released), refuses a checkout off the base branch, dirty
# or ahead (exit 2), undoes a failed commit or push and says when the undo failed too, and waits for a held lock; the
# entry rule (v5) renders for the three projects of the design without a placeholder or an old path to queue.sh,
# names the start skill and /agent-queue-start, offers it in one line in a new project (no docs/mvp/ in the main
# checkout, never an issue labelled agent, open or closed, by a gh call naming the project's repository) and starts it
# only on the owner's «да», offers nothing when the check fails, and has a Codex session advise Claude instead (and
# docs/autopilot.md, «Правило входа», is filled with the same), runs `autopilot accept` on the owner's «принимаю» and
# enqueues the owner's remarks to a ready MVP with enqueue-plan --mvp and `autopilot resume` (section «Acceptance of an
# MVP», after «Start of an MVP»); the driver's reference runs the acceptance (worktree, the full tests, review-app, ready,
# fixes or stop) and docs/autopilot.md fills «Приёмка»; it sends documents for the owner to `agent-queue
# review-doc` with options its help knows (artifact pages and Design canvases as the whole exported artifact with
# --pages, no screenshots by hand; after round 3 Claude Fable 5.1 with effort max is asked once and the same session
# runs rounds 4–6, a Codex session goes to the user), the kit's own
# CLAUDE.md and AGENTS.md hold the rule rendered with the kit's config, rules --check compares, the files mode writes
# only its own block and a repeat changes nothing, the setup hook of the kit's own orca.yaml names a missing tool, and
# the run-list loop of the adapter, as written there, finds the Runs of this repository only and never reads a failed
# page as the end.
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
    eval '[ "$(printf "%s\n" "${named[@]}" | grep -cxE "doctor|config|version|review-doc|enqueue-plan|merge-lock")" = 6 ]'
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
    'TMPDIR=/tmp "$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp"' 'timeout: 600000' \
    'ask Claude Fable 5.1 with effort `max`, once' 'Agent tool with `model: fable` and `effort: max`), never a fork of this session' \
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
    'TMPDIR=/tmp "$Q" review-doc --request "$R/request.md" "$W/docs/mvp/tz.md" --output "$R/s<n>-r1.md"' \
    "the screens of «Экраны» drawn on one board page, as on a Figma board — \`docs/mvp/maket/index.html\`, the only file of \`maket/\`." \
    '`maket/` holds `index.html` only: the files of an earlier mock-up there go first (`git -C "$W" rm -rq --ignore-unmatch -- docs/mvp/maket`).' \
    "Self-contained: CSS, scripts and pictures inside the page" \
    "each at the phone width 390 and at the desktop width 1440, labelled with the title of the screen, the state and the width" \
    "The transitions between the frames clickable" "Every screen of «Экраны» on the board, and every frame named in the ТЗ." \
    "invented data (\`data_rule\`: the link is public)" "The board reads at both widths Codex views it at, 1440 and 390" \
    "An MVP without screens (an API, a bot): a frame per main scenario with its requests and answers or messages." \
    'TMPDIR=/tmp "$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp" --changed "$R/s<n>-r1.diff" --output "$R/s<n>-r1.md"' \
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
SKILL_HOSTS="$(grep -oE 'the hosts the review browser lets through \([^)]*\)' "$START" | head -n 1 | sed -E 's/.*\((.*)\)/\1/' | tr -d ' ' | tr ',' '\n' | sort | paste -sd ' ')"
# shellcheck disable=SC2034 # read by the check below (eval)
REVIEW_HOSTS="$(sed -n '/^ORIGINS=(/,/)/p' "$KIT_ROOT/lib/review-browser.sh" | grep -oE 'https://[a-z0-9.-]+' | sed 's|^https://||' | sort | paste -sd ' ')"
check "the design loads only from the hosts the review browser lets through, the list of lib/review-browser.sh ($SKILL_HOSTS)" \
    eval '[ -n "$SKILL_HOSTS" ] && [ "$SKILL_HOSTS" = "$REVIEW_HOSTS" ]'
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

echo "# the start skill: every showing an Orca artifact, run by the Orca executable"
for want in "\`O\` is the Orca executable — \`ORCA_CLI_COMMAND\` when it is set (Orca sets it in its terminals), otherwise \`orca-ide\`; never a bare \`orca\`: on Linux outside an Orca terminal that is GNOME's screen reader." \
    "the first showing meets its refusal (step 4)" \
    "Exit 1, \`Orca FAILED\` under Orca's answer: naming \`sharing_unavailable_on_host\` — a headless Orca server, with no Orca account to publish from: tell the owner to run \`/agent-queue-start\` from the Orca desktop app, and stop." \
    "Only the commit the last review saw is published, with no edit between that review and the publishing; the owner's answer refers to that commit." \
    "Orca records a shared file by its path: a showing updates the artifact Orca has a record of, and shares the file only when Orca has none — so the link stays the same, and a showing repeated after an interruption makes no second artifact." \
    "Exit 0, \`updated:\` or \`shared:\` — Orca's JSON above it names the public link (\`result.shareUrl\`)" \
    "Exit 4, \`NOT REVIEWED:\` — nothing goes out unreviewed" "such a file goes in with \`git -C \"\$W\" add -f\`" \
    "Exit 2, \`FAILED:\` — Orca's error above it names the reason" "Exit 1, \`ERROR:\` — git failed" \
    "\`artifact_sharing_disabled\`: publishing is off in this Orca, and only the owner turns it on — tell them to enable Settings → Artifacts → «Allow publishing public artifact links» and wait for their word; then run the block once more. Never retry it in a loop." \
    "\`sharing_unavailable_on_host\`: a headless Orca server — tell the owner to run the start from the Orca desktop app, and stop" \
    "an update that finds the artifact gone (the owner deleted it in Orca's artifacts panel)" \
    "the skill gives it to the owner in the chat, never writes it into \`docs/mvp/\`, an issue or a commit" \
    "Take the links down: after the answer to the launch question and before the worktree goes. Orca finds an artifact by the path of its file, so every path of a showing is taken down, whatever was published." \
    "Exit 2: tell the owner which links are \`STILL PUBLIC\` (Orca's error above each): they can delete them in Orca's artifacts panel" \
    'Again: first take down the links of the earlier start (the block of step 7, item 2 — it needs the paths only, so it works without `W` too), then `git -C "$M" worktree remove --force "$W"`' \
    'commit, the links taken down (item 2), then `git -C "$M" worktree remove "$W"`' \
    "2. Take the links down: after the answer to the launch question" '3. `git -C "$W" push origin mvp/spec`, never forced.'; do
    check "the start skill says «$want»" grep -qF -- "$want" "$START"
done
check "no record of the shared files of its own: Orca's record of the path decides" not grep -qF 'R/shared' "$START"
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

echo "# the start skill: its Orca blocks run as written, with fake Orca CLIs"
# block_with <text>: the first ```bash block of the start skill holding the text, de-indented.
block_with() {
    awk -v want="$1" '/^ *```bash$/ { f = 1; match($0, /^ */); ind = RLENGTH; body = ""; next }
        f && /^ *```$/ { f = 0; if (index(body, want)) { printf "%s", body; exit } next }
        f { body = body substr($0, ind + 1) "\n" }' "$START"
}
OB="$T/orca"
mkdir -p "$OB/bin" "$OB/shim" "$OB/bare" "$OB/tools" "$OB/state/records" "$OB/state/content"
echo 0 >"$OB/state/created"
# A fake Orca CLI answering `artifacts … --json` as Orca does (its CLI handlers and artifact service): it logs «<its
# path>: <arguments>» to FAKE_ORCA_CALLS and keeps in FAKE_ORCA_STATE the record of every shared path, as Orca keeps it
# in its profile — a share always makes a new artifact and points the path at it, an update or unshare needs the
# path's record («This file has not been shared from the active Orca profile.»), an unshare never reads the file; what
# a share or update published goes to content/<slug>. Arguments matching the glob FAKE_ORCA_FAIL fail with the code
# FAKE_ORCA_CODE before anything changes. Errors are printed as the CLI prints them: indented JSON on stdout, exit 1.
cat >"$OB/fake-orca" <<'STUB'
#!/usr/bin/env bash
printf '%s: %s\n' "$0" "$*" >>"$FAKE_ORCA_CALLS"
fail() { printf '{\n  "id": "local",\n  "ok": false,\n  "error": {\n    "code": "%s",\n    "message": "%s"\n  }\n}\n' "$1" "$2"; exit 1; }
# published <slug> <file>: the file kept as what the artifact shows, and the JSON of a share or update.
published() {
    cp -- "$2" "$FAKE_ORCA_STATE/content/$1"
    printf '{\n  "id": "local",\n  "ok": true,\n  "result": {\n    "artifact": {\n      "slug": "%s"\n    },\n    "shareUrl": "https://artifacts.example.invalid/%s"\n  }\n}\n' "$1" "$1"
}
# the pattern is a glob, unquoted
if [ -n "${FAKE_ORCA_FAIL:-}" ] && [[ "$*" == $FAKE_ORCA_FAIL ]]; then fail "${FAKE_ORCA_CODE:-runtime_error}" "Refused on purpose."; fi
record="$FAKE_ORCA_STATE/records/$(printf '%s' "${3:-}" | md5sum | cut -d' ' -f1)"
case "$1 ${2:-}" in
    "artifacts list") echo '{"id":"local","ok":true,"result":{"artifacts":[],"nextCursor":null}}' ;;
    "artifacts share")
        [ -f "$3" ] || fail invalid_argument "Artifact file was not found or is not a file."
        n=$(($(cat "$FAKE_ORCA_STATE/created") + 1))
        echo "$n" >"$FAKE_ORCA_STATE/created"
        echo "a$n" >"$record"
        published "a$n" "$3" ;;
    "artifacts update")
        [ -f "$3" ] || fail invalid_argument "Artifact file was not found or is not a file."
        [ -f "$record" ] || fail runtime_error "This file has not been shared from the active Orca profile."
        published "$(cat "$record")" "$3" ;;
    "artifacts unshare")
        [ -f "$record" ] || fail runtime_error "This file has not been shared from the active Orca profile."
        rm -- "$record"
        echo '{"id":"local","ok":true,"result":{"deleted":true}}' ;;
    *) fail invalid_argument "Unknown command." ;;
esac
STUB
# GNOME's screen reader, where a bare `orca` lands outside an Orca terminal: it must never run.
printf '#!/bin/sh\nprintf "%%s: %%s\\n" "$0" "$*" >>"$FAKE_ORCA_CALLS"\nexit 1\n' >"$OB/bare/orca"
chmod +x "$OB/fake-orca" "$OB/bare/orca"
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
    OUT="$(env -u ORCA_CLI_COMMAND -u FAKE_ORCA_FAIL -u FAKE_ORCA_CODE PATH="${ORCA_PATH:-$OB/bin:/usr/local/bin:/usr/bin:/bin}" \
        FAKE_ORCA_CALLS="$OB/calls" FAKE_ORCA_STATE="$OB/state" GIT_CEILING_DIRECTORIES="$T" "$@" bash -c "$block" 2>&1)" || CODE=$?
    CALLS="$(cat "$OB/calls")"
    SAID="$(printf '%s | %s' "$CALLS" "$OUT" | tr '\n' ' ')"
}
# records: how many paths Orca has a record of; created: how many artifacts it made in all.
records() { find "$OB/state/records" -type f | wc -l; }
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
check "step 4 has the showing block" eval 'contains "$SHOW_BLOCK" "W=\"<cache>/mvp-spec\"; $O_LINE; F=\"<file>\"; C=\"<commit>\"; P=\"docs/mvp/\$F\""'
SC="$T/start-cache" SW="$T/start-cache/mvp-spec"
mkdir -p "$SW/docs/mvp"
git init -q -b mvp/spec "$SW"
printf '# ТЗ MVP: Запись в кофейню\n\nСтатус: черновик\n' >"$SW/docs/mvp/tz.md"
git -C "$SW" add docs
git -C "$SW" commit -q -m "ТЗ — показ 1, раунд 1"
# show <file> <commit> [<cache>]: the showing block filled for them.
show() { local b="${SHOW_BLOCK//<cache>/${3:-$SC}}"; b="${b//<file>/$1}"; printf '%s' "${b//<commit>/$2}"; }
# reviewed_as <slug> <commit> <file>: what Orca published under the slug is the file of the commit, byte for byte.
reviewed_as() { cmp -s "$OB/state/content/$1" <(git -C "$SW" show "$2:docs/mvp/$3"); }
R1="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show tz.md "$R1")" ORCA_CLI_COMMAND="$SHIM"
check "the first showing of tz.md: exit 0, an update Orca has no record for, then a share; the link in the output; the reviewed file published ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$(printf "%s\n" "$SHIM: artifacts update $SW/docs/mvp/tz.md --json" "$SHIM: artifacts share $SW/docs/mvp/tz.md --json")" ] && contains "$OUT" "\"shareUrl\": \"https://artifacts.example.invalid/a1\"" && [ "$(tail -n 1 <<<"$OUT")" = "shared: docs/mvp/tz.md" ] && reviewed_as a1 "$R1" tz.md'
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
for commit in HEAD "<commit>" mvp/spec; do
    orca_run "$(show tz.md "$commit")" ORCA_CLI_COMMAND="$SHIM"
    check "«$commit» in place of the SHA the review saw: exit 4, nothing published ($CODE: $SAID)" eval '[ "$CODE" = 4 ] && [ -z "$CALLS" ]'
done
R2="$(git -C "$SW" rev-parse HEAD)"
orca_run "$(show tz.md "${R2:0:12}")" ORCA_CLI_COMMAND="$SHIM"
check "the edit reviewed (a short SHA of its commit): exit 0, updated at the same link, the new version published ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/tz.md --json" ] && [ "$(tail -n 1 <<<"$OUT")" = "updated: docs/mvp/tz.md" ] && reviewed_as a1 "$R2" tz.md'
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
check "the page added with git add -f and reviewed: exit 0, shared, the reviewed page published ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(tail -n 1 <<<"$OUT")" = "shared: docs/mvp/maket/index.html" ] && reviewed_as a2 "$R4" maket/index.html'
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
check "publishing off in Orca: exit 2, «FAILED» under Orca's error naming artifact_sharing_disabled, no share tried ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && contains "$OUT" "\"code\": \"artifact_sharing_disabled\"" && [ "$(tail -n 1 <<<"$OUT")" = "FAILED: update of docs/mvp/tz.md" ] && [ "$CALLS" = "$SHIM: artifacts update $SW/docs/mvp/tz.md --json" ]'
orca_run "$(show tz.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts update *" FAKE_ORCA_CODE=sharing_unavailable_on_host
check "a headless Orca server: exit 2, Orca's error names sharing_unavailable_on_host ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && contains "$OUT" "\"code\": \"sharing_unavailable_on_host\""'
orca_run "$(show plan.md "$R5")" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts share *" FAKE_ORCA_CODE=runtime_error
check "a share that fails: exit 2, «FAILED: share of …», no artifact made ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && [ "$(tail -n 1 <<<"$OUT")" = "FAILED: share of docs/mvp/plan.md" ] && [ "$(created)" = 2 ]'
# A showing interrupted after Orca shared the plan and before the session saw the link: a showing again keeps that link.
FAKE_ORCA_CALLS="$OB/calls" FAKE_ORCA_STATE="$OB/state" "$OB/fake-orca" artifacts share "$SW/docs/mvp/plan.md" --json >/dev/null
orca_run "$(show plan.md "$R5")"
check "a showing again after an interrupted one, outside an Orca terminal: exit 0, orca-ide updates the plan's artifact, no second artifact, the bare orca never run ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$CALLS" = "$OB/bin/orca-ide: artifacts update $SW/docs/mvp/plan.md --json" ] && contains "$OUT" "artifacts.example.invalid/a3" && [ "$(created)" = 3 ] && reviewed_as a3 "$R5" plan.md'
mkdir -p "$T/no-git/mvp-spec/docs/mvp"
printf '# ТЗ\n' >"$T/no-git/mvp-spec/docs/mvp/tz.md"
orca_run "$(show tz.md "$R1" "$T/no-git")" ORCA_CLI_COMMAND="$SHIM"
check "a failing git: exit 1, «ERROR», nothing published ($CODE: $SAID)" \
    eval '[ "$CODE" = 1 ] && [ "$(tail -n 1 <<<"$OUT")" = "ERROR: git failed in $T/no-git/mvp-spec: nothing published" ] && [ -z "$CALLS" ]'

# Taking the links down: the block of step 7, item 2 — Orca has records of tz.md, maket/index.html and plan.md now.
DOWN_BLOCK="$(block_with '"$O" artifacts unshare')"
check "step 7 has the block that takes the links down" contains "$DOWN_BLOCK" "$O_LINE"
DOWN_BLOCK="${DOWN_BLOCK//<cache>/$SC}"
check "Orca has records of the three files of the showings" [ "$(records)" = 3 ]
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM" FAKE_ORCA_FAIL="artifacts unshare *maket/index.html *"
check "an unshare that fails: exit 2, «STILL PUBLIC» under Orca's error, the other two taken down ($CODE: $SAID)" \
    eval '[ "$CODE" = 2 ] && [ "$(grep -v "^ \|^[{}]" <<<"$OUT")" = "$(printf "%s\n" "taken down: docs/mvp/tz.md" "STILL PUBLIC: docs/mvp/maket/index.html" "taken down: docs/mvp/plan.md")" ] && [ "$(records)" = 1 ]'
mv "$SW" "$SW.gone"
orca_run "$DOWN_BLOCK"
check "again without the worktree, outside an Orca terminal: exit 0, orca-ide takes the design down, the two others were not published any more ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$OUT" = "$(printf "%s\n" "not published: docs/mvp/tz.md" "taken down: docs/mvp/maket/index.html" "not published: docs/mvp/plan.md")" ] && [ "$(records)" = 0 ] && [ "$(grep -c "^$OB/bin/orca-ide: artifacts unshare " <<<"$CALLS")" = 3 ]'
mv "$SW.gone" "$SW"
orca_run "$DOWN_BLOCK" ORCA_CLI_COMMAND="$SHIM"
check "nothing published: exit 0, every path «not published» ($CODE: $SAID)" \
    eval '[ "$CODE" = 0 ] && [ "$(grep -c "^not published: " <<<"$OUT")" = 3 ]'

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
    'The one exception: under the autopilot you ask Claude Fable 5.1 with effort `max` yourself' \
    '«Стоит метка `agent:split` — …»' '`agent:blocked`, or `agent:split` when `split` is true'; do
    check "SKILL.md says «$want»" grep -qF -- "$want" "$SKILL"
done
for want in 'Use the Agent tool with `model: fable`, `effort: max` and `subagent_type: general-purpose`: a new sub-agent, never a fork of this session.' \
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
for want in 'Agent tool with `model: fable`, `effort: max` and `subagent_type: general-purpose`: a new sub-agent, never a fork of this session' \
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
    check "$name: starts with the version line" [ "$(head -n 1 <<<"$rule")" = "<!-- agent-queue rule v5 -->" ]
    check "$name: names agent-queue enqueue" contains "$rule" '`agent-queue enqueue "<short Russian title>" <file>`'
    check "$name: sends a change of the queue itself to the kit's queue" \
        eval 'contains "$rule" "\`agent-queue enqueue --kit \"<short Russian title>\" <file>\`" && contains "$rule" "\`agent-queue list --kit\`"'
done
check "satu-plus: tests.full, base and data_rule with & substituted as written" \
    eval 'contains "$SATU_RULE" "run the full \`make test-worktree\`" && contains "$SATU_RULE" "origin/master...HEAD" && contains "$SATU_RULE" "customer data & more. Describe"'
check "sala: make test and origin/main" eval 'contains "$SALA_RULE" "run the full \`make test\`" && contains "$SALA_RULE" "origin/main...HEAD"'
check "the reviewer's gh calls name the project's repository" eval 'contains "$SALA_RULE" "gh issue view <N> --repo Yeleup/sala" && contains "$SALA_RULE" "gh pr diff <pr> --repo Yeleup/sala"'
check "esepteu: a backslash in data_rule stays as written" contains "$ESEP_RULE" 'phone numbers \ keys).'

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

echo "# the entry rule: a Codex review of documents for the user (v3), mock-ups in a browser and Fable after round 3 (v4)"
for want in "## Codex review of a document for the user" \
    "a Claude Docs document, an artifact page, a Claude Design canvas, a file with a plan, specification, mock-up or diagram — Codex reviews it, synchronously in this session, not through an issue, a PR or the queue" \
    "A short plan of a few points in the chat answer goes without review." \
    'Run `agent-queue review-doc`' 'never assemble `codex exec` yourself' \
    "always a separate Codex run with a clean context, also when a Codex session wrote the document" \
    "a temporary directory, never into the repository" "exported to markdown and its diagrams to images" \
    "quoted verbatim" "never your own assessment of the document" 'Bash `timeout: 600000`' \
    "Codex checks only them, the rest is context" \
    "At most 3 rounds, then Fable's answer (next point) and at most 3 more; Codex reviews every round the same way." \
    'After the third `VERDICT: changes` ask Claude Fable 5.1 with effort `max`, once, about the remaining findings' \
    'in Claude Code a new sub-agent (Agent tool with `model: fable` and `effort: max`), never a fork of this session.' \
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
    "An artifact page or a Claude Design canvas Codex views and clicks through itself, in a browser of its own" \
    "save the files of the whole artifact — not only the changed ones, a screen missing from them answers 404 — to a temporary directory" \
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
check "the sections in order: the start of an MVP, its acceptance, the review of documents, «Reviewing a queue task»" \
    eval '[ "$(grep -n "^## " <<<"$SALA_RULE" | cut -d: -f2- | paste -sd "|" -)" = "## Start of an MVP|## Acceptance of an MVP|## Codex review of a document for the user|## Reviewing a queue task" ]'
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

echo "# the kit's own CLAUDE.md and AGENTS.md hold the rule rendered with the kit's config"
K="$T/kit-copy"
new_project "$K" "$(cat "$KIT_ROOT/.agent-queue/config.json")"
cp "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" "$K/"
cd "$K"
run_aq rules --check
check "rules --check in a copy of the kit's CLAUDE.md, AGENTS.md and config: exit 0, both ок (exit $CODE: $OUT $ERR)" \
    eval '[ "$CODE" = 0 ] && [ "$(grep -c "^ок" <<<"$OUT")" = 2 ]'
check "the kit's rule is v5" eval 'grep -qx "<!-- agent-queue rule v5 -->" "$KIT_ROOT/CLAUDE.md" && grep -qx "<!-- agent-queue rule v5 -->" "$KIT_ROOT/AGENTS.md"'
check "the kit's CLAUDE.md and AGENTS.md offer the start skill by a check of the kit's own repository" \
    eval '[ "$(grep -lF "\`gh issue list --repo Yeleup/agent-queue-kit --label agent --state all --limit 1 --json number --jq length\` prints \`0\`" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ] &&
        [ "$(grep -lF "\`/agent-queue-start\` starts it in any project" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ]'
check "the kit's CLAUDE.md and AGENTS.md ask Fable after round 3 and allow 6 rounds" \
    eval '[ "$(grep -lF "After the third \`VERDICT: changes\` ask Claude Fable 5.1 with effort \`max\`, once" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ] &&
        [ "$(grep -lF "Not approved after round 6" "$KIT_ROOT/CLAUDE.md" "$KIT_ROOT/AGENTS.md" | wc -l)" = 2 ]'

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
    eval 'contains "$(cat CLAUDE.md)" "run the full \`make check\`" && contains "$(cat CLAUDE.md)" "Keep this." && contains "$(cat CLAUDE.md)" "After the block." && [ "$(grep -c "agent-queue:begin" CLAUDE.md)" = 1 ]'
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
for tool in bash git gh jq flock tar make script systemd-escape docker; do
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
cat >"$T/bin/orca" <<'STUB'
#!/usr/bin/env bash
case " $* " in
    *" --cursor "*)
        case "${PAGE2:-}" in
            error) echo '{"ok":false,"error":{"code":"runtime_timeout"}}'; exit 1 ;;
            empty) echo '{"ok":true,"result":{}}' ;;
            *) echo '{"ok":true,"result":{"runs":[{"objective":"Issue #955: from a project copy","id":"run_old","coordinator_handle":"term_old","created_at":"2026-01-01T00:00:00Z"},{"objective":"Issue acme/other#955: other","id":"run_other_repo","coordinator_handle":"t","created_at":"2026-01-01T00:00:00Z"}],"nextCursor":null}}' ;;
        esac ;;
    *) echo '{"ok":true,"result":{"runs":[{"objective":"Issue acme/shop#955: retitled","id":"run_kit","coordinator_handle":"term_kit","created_at":"2026-01-03T00:00:00Z"},{"objective":"Issue acme/shop#9550: other","id":"run_9550","coordinator_handle":"t","created_at":"2026-01-02T00:00:00Z"}],"nextCursor":"page-2"}}' ;;
esac
STUB
chmod 700 "$T/bin/orca"
loop() { PATH="$T/bin:$PATH" PAGE2="$1" bash -c "$LOOP" >"$T/loop.out" 2>"$T/loop.err"; }
status=0; loop ok || status=$?
same "0 run_kit,run_old" "$status $(jq -rs 'map(.id) | join(",")' "$T/loop.out")" \
    "the loop finds this repository's Run and the old one of a project copy, not #9550 or another repository's"
status=0; loop error || status=$?
check "a failing page 2 exits non-zero (not the end of the list)" [ "$status" -ne 0 ]
status=0; loop empty || status=$?
check "page 2 without runs exits non-zero" [ "$status" -ne 0 ]

finish
