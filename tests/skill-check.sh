#!/usr/bin/env bash
# Check of the skills, the Orca adapter, the templates and `agent-queue rules`: no project of the owner is baked into
# them (no master, make test-worktree or satu outside the placeholders), every queue command the skill names exists; a
# task under the autopilot of an MVP goes to references/autopilot.md before every block (Fable with effort max asked by
# the coordinator only, as a new sub-agent; a part never split again; a task started anew twice — new attempts and
# takeovers, the comments lib/queue.sh counts — blocked with the history of its attempts; worktrees kept for the
# driver); the start skill
# agent-queue-start says when to use it, runs only commands of bin/agent-queue with options their help
# knows (review-doc of the ТЗ as a document, --pages, --dir, enqueue-plan with and without --autopilot), names the
# repository in every gh call, holds the rules of its issue (nothing enqueued before «да», the worktree of mvp/spec, the
# question blocks, the review with Fable, the first and the last task, the four answers of the launch question, the
# task-rules line under the merge lock) and pushes only mvp/spec and that line, and its templates templates/mvp/ exist
# with the sections it names; the ТЗ with its screens in words comes first and no HTML mock-up before the design (no
# maket/ in step 2, no .html of a mock-up in the skill or the templates), then «ТЗ: утверждаю», the design on a canvas
# artifact of the Design type (its address in «Холст» of decisions.md, its boards at 390 and 1440) reviewed with
# review-doc --pages of the whole export and the ТЗ, «Дизайн: утверждаю», the plan naming the boards — five times the
# owner, no «Claude Design»; the Bash block of «Дизайн: утверждаю», run as written, copies into docs/mvp/maket/ exactly
# the files of the last review when a fresh export is the same (an earlier HTML maket/ gone, the commit holding just
# them), copies nothing when the canvas changed after the review or the export is missing, says when the copy failed
# (the undo it names takes docs/mvp/ back to the commit), and the check it names finds a file the project ignores; the
# Bash block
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
for want in "/agent-queue-start" "main checkout" ".agent-queue/config.json" "docs/mvp/" "mvp/spec" "enqueue-plan" "Not for coordinators"; do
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
    "Экраны" "Дизайн" "Холст"; do
    check "the section «$section» the start skill names is a heading of a template" \
        eval 'grep -qF "«$section»" "$START" && grep -qxF "## $section" "$MVP_TEMPLATES/tz.md" "$MVP_TEMPLATES/decisions.md"'
done
check "«Файл плана», which the start skill names, is a section of docs/autopilot.md" \
    eval 'grep -qF "«Файл плана»" "$START" && grep -qx "### Файл плана" "$KIT_ROOT/docs/autopilot.md"'

echo "# the start skill: the ТЗ with its screens in words first, then the design on a canvas — two «утверждаю»"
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
    '`Artifact` with `action: "quickstart"` and `intent: "design"` names the Design type' \
    "Publish with that type's \`type_url\`, a \`title\` (the name of the MVP) and no files: that creates a private artifact" \
    'Write its address under «Холст» of `decisions.md` and commit, so an interrupted start continues the same canvas' \
    "each at the phone width 390 and at the desktop width 1440" "the transitions between the boards, clickable" \
    "every screen of «Экраны» on the canvas, and every board named in the ТЗ" \
    'An MVP without screens (an API, a bot): a board per main scenario with its requests and answers or messages.' \
    '`Artifact` with `action: "list"`, its `url` and `scope: "files"`, then `action: "read"` with the `url`, `paths` (every file of that list' \
    'TMPDIR=/tmp "$Q" review-doc --request "$R/request.md" --pages "$R/s<n>-r<k>-canvas" "$W/docs/mvp/tz.md" --output "$R/s<n>-r<k>.md"' \
    'The showing is the canvas itself' "exactly the files of Codex's last review — that round's \`--pages\` directory" \
    "first a fresh export of the artifact into \`\$R/s<n>-final-canvas\`" \
    'A later change of `tz.md` needs «ТЗ: утверждаю» again (step 4), and then the canvas is checked against it' \
    "any later change of the canvas — needs «Дизайн: утверждаю» again" \
    "the boards of the canvas: the file in \`maket/\` and the title of the board"; do
    check "the start skill says «$want»" grep -qF -- "$want" "$START"
done
check "the start skill names no separate product «Claude Design»" not grep -qF "Claude Design" "$START"
# shellcheck disable=SC2034 # read by the check below (eval)
BEFORE_DESIGN="$(sed -n '1,/^## 5\. The design$/p' "$START")"
check "no HTML mock-up before the design: step 2 makes no maket/, no screen of maket/ named before step 5" \
    eval 'contains "$BEFORE_DESIGN" "mkdir -p \"\$W/docs/mvp\" \"\$R\"" && not contains "$BEFORE_DESIGN" "docs/mvp/maket\"" && not grep -qE "maket/[^ \`]*\.html" <<<"$BEFORE_DESIGN"'
html="$(grep -oE '[^ `(]*\.html' "$START" "$MVP_TEMPLATES"/*.md | grep -v '\.dc\.html$' || true)"
check "no .html file of a mock-up in the skill and the templates, only the screens of a canvas${html:+: $(head -n 1 <<<"$html")}" [ -z "$html" ]
for want in "tz.md|## Экраны" "tz.md|- Состояния: с данными — <…>; пусто — <…>; загрузка — <…>; ошибка — <…>" \
    "tz.md|- Переходы: <элемент> → «<экран>»." "tz.md|Экраны: «<экран>». Функции: Ф<n>." "tz.md|## Дизайн" \
    "tz.md|- Холст: <ссылка на холст> — утверждён владельцем <ГГГГ-ММ-ДД>." "decisions.md|## Холст" \
    "plan.md|Доски холста: \`maket/project/<файл>.dc.html\` «<название доски>»."; do
    check "templates/mvp/${want%%|*} has «${want#*|}»" grep -qF -- "${want#*|}" "$MVP_TEMPLATES/${want%%|*}"
done
check "templates/mvp/tz.md has no section «Макет» of HTML pages" not grep -qx "## Макет" "$MVP_TEMPLATES/tz.md"

echo "# the start skill, «Дизайн: утверждаю»: exactly the files of the last review go into docs/mvp/maket/"
# The Bash block after «Дизайн: утверждаю?», the placeholders filled, run as a Claude Code Bash call does (bash -c, no
# errexit) in a worktree whose docs/mvp/ is committed with an earlier HTML mock-up in maket/.
DESIGN_BLOCK="$(awk '/«Дизайн: утверждаю\?»/ { s = 1 } s && /^ *```bash$/ { f = 1; next } f && /^ *```$/ { exit } f { sub(/^   /, ""); print }' "$START")"
check "the design approval has its Bash block" contains "$DESIGN_BLOCK" 'L="$R/s<n>-r<k>-canvas"; F="$R/s<n>-final-canvas"'
DC="$T/design-cache"
DESIGN_BLOCK="$(sed -e "s|<cache>|$DC|g" -e 's|<n>|3|g' -e 's|<k>|2|g' <<<"$DESIGN_BLOCK")"
DW="$DC/mvp-spec" DR="$DC/mvp-start"
mkdir -p "$DW/docs/mvp/maket" "$DR"
git init -q -b mvp/spec "$DW"
printf '# ТЗ MVP: Запись в кофейню\n' >"$DW/docs/mvp/tz.md"
printf '<!doctype html><title>Старый макет</title>\n' >"$DW/docs/mvp/maket/index.html"
printf '<!doctype html><title>Старый экран</title>\n' >"$DW/docs/mvp/maket/orders.html"
git -C "$DW" add docs
git -C "$DW" commit -q -m "docs/mvp"
# The export of the last round: an invented canvas, whole.
DL="$DR/s3-r2-canvas"
mkdir -p "$DL/project/flows" "$DL/artifact-type/reference"
printf '{"title": "Запись", "boards": {"Main.dc.html": {"w": 390, "h": 844, "title": "Главный"}}}\n' >"$DL/project/canvas.json"
printf '<x-dc>Главный</x-dc>\n' >"$DL/project/Main.dc.html"
printf '<x-dc>Оплата</x-dc>\n' >"$DL/project/flows/Pay.dc.html"
printf 'window.inventedRuntime = 2;\n' >"$DL/artifact-type/dc-runtime.js"
printf '# Format\n' >"$DL/artifact-type/reference/format.md"
# tree <dir>: the paths and contents of the files under it.
tree() { (cd "$1" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s %s\n' "$f" "$(md5sum <"$f")"; done); }
# shellcheck disable=SC2034 # read by the checks below (eval)
DL_TREE="$(tree "$DL")"
design() { bash -c "$DESIGN_BLOCK" 2>&1; }
cp -R "$DL" "$DR/s3-final-canvas"
DESIGN_OUT="$(design)"
same copied "$DESIGN_OUT" "the fresh export is the reviewed one: copied"
check "docs/mvp/maket/ holds exactly the files of the last review, the HTML pages of the earlier maket/ gone" \
    eval '[ "$(tree "$DW/docs/mvp/maket")" = "$DL_TREE" ] && [ ! -e "$DW/docs/mvp/maket/index.html" ] && [ ! -e "$DW/docs/mvp/maket/orders.html" ]'
check "the reviewed export is unchanged" eval '[ "$(tree "$DL")" = "$DL_TREE" ]'
git -C "$DW" add docs/mvp
git -C "$DW" commit -q -m "дизайн утверждён" || true
same "$(cd "$DL" && find . -type f | sed 's|^\./|docs/mvp/maket/|' | LC_ALL=C sort | paste -sd ' ')" \
    "$(git -C "$DW" ls-files docs/mvp/maket | LC_ALL=C sort | paste -sd ' ')" \
    "git add docs/mvp, as the skill commits: the commit holds the files of the canvas and none of the HTML pages"
check "nothing left uncommitted or ignored in docs/mvp/: git status --porcelain --ignored prints nothing" \
    eval '[ -z "$(git -C "$DW" status --porcelain --ignored -- docs/mvp)" ]'
# shellcheck disable=SC2034 # read by the checks below (eval)
COMMITTED_MAKET="$(tree "$DW/docs/mvp/maket")"
printf '<x-dc>Главный, после ревью</x-dc>\n' >"$DR/s3-final-canvas/project/Main.dc.html"
DESIGN_OUT="$(design)"
same "changed: $DR/s3-final.diff" "$DESIGN_OUT" "a canvas changed after the review: «changed», the diff named"
check "a changed canvas: nothing copied, the diff names the changed board" \
    eval '[ "$(tree "$DW/docs/mvp/maket")" = "$COMMITTED_MAKET" ] && grep -q "project/Main.dc.html" "$DR/s3-final.diff"'
rm -r "$DR/s3-final-canvas"
DESIGN_OUT="$(design)"
check "no fresh export: «ERROR: diff … failed: nothing copied», docs/mvp/maket/ untouched ($DESIGN_OUT)" \
    eval 'contains "$DESIGN_OUT" "ERROR: diff of $DL and $DR/s3-final-canvas failed: nothing copied" && [ "$(tree "$DW/docs/mvp/maket")" = "$COMMITTED_MAKET" ]'
if [ "$(id -u)" != 0 ]; then
    cp -R "$DL" "$DR/s3-final-canvas"
    chmod a-w "$DW/docs/mvp"
    DESIGN_OUT="$(design)"
    chmod u+w "$DW/docs/mvp"
    check "a copy that fails: «ERROR: the copy into docs/mvp/maket/ failed» ($DESIGN_OUT)" \
        contains "$DESIGN_OUT" "ERROR: the copy into docs/mvp/maket/ failed"
    git -C "$DW" checkout -- docs/mvp && git -C "$DW" clean -fdq -- docs/mvp
    check "the undo the skill names takes docs/mvp/ back to the last commit" \
        eval '[ "$(tree "$DW/docs/mvp/maket")" = "$COMMITTED_MAKET" ] && [ -z "$(git -C "$DW" status --porcelain --ignored -- docs/mvp)" ]'
fi
check "the skill names the undo and the check of an ignored file it relies on" \
    eval 'grep -qF "\`git -C \"\$W\" checkout -- docs/mvp && git -C \"\$W\" clean -fdq -- docs/mvp\` takes \`docs/mvp/\` back to the last commit" "$START" && grep -qF "\`git -C \"\$W\" status --porcelain --ignored -- docs/mvp\` prints nothing" "$START"'
printf '*.js\n' >"$DW/.gitignore"
git -C "$DW" add .gitignore
git -C "$DW" commit -q -m gitignore
git -C "$DW" rm -rq docs/mvp/maket
git -C "$DW" commit -q -m "без макета"
cp -R "$DL" "$DR/s3-final-canvas-2"
DESIGN_OUT="$(bash -c "${DESIGN_BLOCK//s3-final-canvas/s3-final-canvas-2}" 2>&1)"
git -C "$DW" add docs/mvp
git -C "$DW" commit -q -m "дизайн утверждён" || true
check "a project that ignores *.js: copied, and git status --porcelain --ignored names the runtime the commit lacks" \
    eval '[ "$DESIGN_OUT" = copied ] && [ "$(git -C "$DW" status --porcelain --ignored -- docs/mvp)" = "!! docs/mvp/maket/artifact-type/dc-runtime.js" ]'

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
