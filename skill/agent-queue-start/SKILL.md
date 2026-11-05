---
name: agent-queue-start
description: "MVP start of a new project of the agent queue (agent-queue-kit), in Orca: asks the owner block by block, writes the specification (ТЗ, screens in words), after its «утверждаю» the design (a board page docs/mvp/maket/index.html) and the plan — files in docs/mvp/ on the branch mvp/spec in its own worktree; has Codex review every version and shows the owner the reviewed one as an Orca artifact; after «утверждаю» to the design and «да» to the launch question (the owner is needed five times in all) puts the plan into the queue with `agent-queue enqueue-plan`, with the autopilot or without. Use when the owner runs /agent-queue-start or asks to start a project's MVP, write its ТЗ and design, or launch it without stops — in a Claude session in Orca, in the main checkout of a project with .agent-queue/config.json. Not for coordinators, workers or reviewers, not for a project with an open «MVP» issue, and not for changes to an MVP already started (those are tasks of that MVP)."
---

# Agent queue: start of an MVP

The owner prepares a new project (stack, `agent-queue init`, the test recorder, the queue automation, the watchdog) and runs `/agent-queue-start` in a Claude session in Orca. This skill takes the owner from there to an approved specification (ТЗ), design and MVP plan — files in `docs/mvp/` that Claude and Codex both read — and ends with one question: launch the MVP without stops? The ТЗ comes first, its screens in words; once the owner approves it, the design: one self-contained board page `docs/mvp/maket/index.html`, every screen and state a labelled frame, as on a Figma board. Codex reviews every version, and the owner is shown the version the last review saw as an Orca artifact — a public link to the file, taken down after the launch question. The owner is needed five times in all: to prepare the project, to approve the ТЗ («ТЗ: утверждаю»), to approve the design («Дизайн: утверждаю»), to say «да» to the plan (the launch question), and to accept the MVP at the end.

How the whole autopilot works, the plan file and the «MVP» issue: `docs/autopilot.md` of the kit (path below).

## Rules

- **Nothing goes into the queue and no application code is written before the owner's «Да» or «В обычную очередь» to the launch question (step 7).** Until then the skill only asks, writes the files of `docs/mvp/` in its own worktree, commits them there, has Codex review them and shows them to the owner as Orca artifacts. No `enqueue`, `enqueue-plan` or issue, no push.
- **The main checkout stays clean.** Every file is written in the skill's worktree `W` on the branch `mvp/spec`, outside the main checkout; in `W` only `docs/mvp/` changes. `docs/mvp/` reaches the base branch only through the first task of the plan (a queue task with a Codex review), never through a commit or push to the base branch. The one exception is step 8, on the owner's explicit «да».
- **`.agent-queue/` is the owner's**: the skill reads `task-rules.md` and writes it only in step 8, on the owner's «да» in this conversation.
- **No production data.** `docs/mvp/` goes to GitHub and into every task of the MVP, and every showing is a public link: `data_rule` of the config holds for it as for any issue — real names, phone numbers, message texts, ids, tokens and keys never go in; examples use invented names and numbers. When the owner pastes real data, describe the case in general terms.
- **The links stay out of the repository.** An Orca artifact link opens the document for anyone who has it: the skill gives it to the owner in the chat, never writes it into `docs/mvp/`, an issue or a commit, and takes it down after the launch question (step 7). Only the committed version the last Codex review saw is published (step 4).
- **The owner's words verbatim.** Every answer, comment and decision of the owner goes into `docs/mvp/decisions.md` as written, with the date and the question it answers; documents never put words in the owner's mouth.
- Talk to the owner in Russian; the documents are in Russian (the templates are).
- Shell variables do not survive between tool calls: set `M`, `Q`, `K`, `W`, `R` and `O` in every command that uses them.

## 1. Checks

```bash
M="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"; Q="$HOME/.local/bin/agent-queue"
test -f "$M/.agent-queue/config.json" && "$Q" config && test "$(git rev-parse --show-toplevel)" = "$M"
```

No config: this is not a project of the queue — tell the owner (`agent-queue init`, README of the kit) and stop. Not in the main checkout: tell the owner to run `/agent-queue-start` in the main checkout `$M` and stop. Keep from `"$Q" config`: `repo` (`<repo>`), `base_branch` (`<base>`), `cache_dir` (`<cache>`), `tests.full`, `data_rule`. Every `gh` command names `--repo <repo>`.

Orca: the start runs in Orca, since every showing is an Orca artifact. `O` is the Orca executable — `ORCA_CLI_COMMAND` when it is set (Orca sets it in its terminals), otherwise `orca-ide`; never a bare `orca`: on Linux outside an Orca terminal that is GNOME's screen reader.

```bash
O="${ORCA_CLI_COMMAND:-orca-ide}"
if out="$("$O" artifacts list --json 2>&1)"; then echo "Orca: ok"; else printf 'Orca FAILED: %s\n' "$out"; fi
```

`Orca: ok` — go on; the list itself is not needed, so it is not printed. The publish setting is not checked here: `list` is never gated by it, and no command checks it without publishing — the first `share` meets its refusal (step 4). `Orca FAILED:` naming `sharing_unavailable_on_host`: a headless Orca server, with no Orca account to publish from — tell the owner to run `/agent-queue-start` from the Orca desktop app, and stop. Any other `Orca FAILED:` (no such command, Orca not running, no Orca account signed in): show the owner the error, tell them that the start runs in the Orca desktop app signed in to their Orca account, and stop.

1. `"$Q" doctor`. Exit 0: go on. Exit 4: show the owner the lines with «!!» — the project is not ready (README of the kit, «Установка»; the steps `agent-queue init` printed) — and stop. Any other exit: an error, stop.
2. `gh issue list --repo <repo> --label agent:mvp --state open --json number,title,url`. An issue there: the MVP has started already — tell the owner its link and stop: changes to it are tasks of that MVP (`agent-queue enqueue-plan --mvp <E>`, `docs/autopilot.md`), not a new start. A failing `gh` is an error, never «no MVP»: stop.
3. The kit: `K="$("$Q" version | cut -d' ' -f2-)"` — its `templates/mvp/` (the templates of `tz.md`, `plan.md`, `decisions.md`) and `docs/autopilot.md` (read the sections the plan file, the «MVP» issue and what the autopilot does in this version: a section marked «Заполнит задача N» is not there yet).
4. `git -C "$M" fetch -q origin <base>`, then `git -C "$M" ls-tree -d origin/<base> docs/mvp`: the base branch already has `docs/mvp/` (the documents of an earlier MVP) → AskUserQuestion: start from them (the worktree of step 2 starts from `origin/<base>` and has them; the questions cover only what they leave open) or stop. Their screens go into «Экраны» of `tz.md` in words (step 3); their `maket/` is only the source of the board of step 5, which replaces it.
5. Read `$M/.agent-queue/task-rules.md`. When it links documents of a specification or a mock-up — a Claude document (`claude.ai/…`), a Google document, a Figma file, a file named as a ТЗ or a mock-up — AskUserQuestion: «Перенести их в docs/mvp/ и продолжить» or «Начать новые». Moving them: read each (a Claude document with its docs tools, a file as it is; what the session cannot open, the owner exports to a file), put its content into `tz.md` in the template's sections and its screens into «Экраны» of `tz.md` in words (step 3), and write «Перенесено из <ссылка>» into `decisions.md`; a Figma file or another mock-up is the source of the step «Дизайн» (step 5) — its screens are drawn on the board again, never kept as they are. Then ask only what they leave open. `task-rules.md` itself stays as it is (step 8 offers the new line).

## 2. The worktree and the questions

```bash
W="<cache>/mvp-spec"; R="<cache>/mvp-start"
```

`W` is the skill's worktree on the branch `mvp/spec`, `R` its directory for the review inputs, the reports, the plan file and `$R/shared` — the files of `docs/mvp/` published as Orca artifacts (step 4); both outside every checkout. `<cache>` inside `$M` (a `cache_dir` pointing into the repository): tell the owner and stop.

- `git -C "$M" worktree list --porcelain` names `W`, or the branch `mvp/spec` exists (`git -C "$M" rev-parse -q --verify refs/heads/mvp/spec`, or `origin/mvp/spec` after `git -C "$M" fetch -q origin`): an earlier start was interrupted. Read `decisions.md` and `git -C "$M" log --oneline origin/<base>..mvp/spec` (`origin/mvp/spec` when only it is left), tell the owner where it stopped, and AskUserQuestion: continue from it, or start again. Again: first take down the links of the earlier start (the block of step 7, item 2), then `git -C "$M" worktree remove --force "$W"` and `git -C "$M" branch -D mvp/spec` — all only after the owner chose it, since they drop that work; a pushed `origin/mvp/spec` is the owner's to delete. Continue: `git -C "$M" worktree add "$W" mvp/spec` when there is no worktree yet, and go on from the step where it stopped; a file `$R/shared` names is shown again by `update`, at the link the owner already has.
- New: `git -C "$M" worktree add --no-track -b mvp/spec "$W" origin/<base>` (no upstream: a bare `git push` must never reach `<base>`), `mkdir -p "$W/docs/mvp" "$R"`, `cp -n "$K/templates/mvp/tz.md" "$K/templates/mvp/decisions.md" "$W/docs/mvp/"` (`-n`: documents already there stay). No `maket/` yet: the design comes in step 5, the plan in step 6.
- Every round ends with a commit in `W` — `git -C "$W" add docs/mvp && git -C "$W" commit -q -m "<по-русски: что изменилось — показ N, раунд k>"` — so the review sees, and the owner is shown, a commit. Nothing is pushed before step 7.

The questions, block by block, one AskUserQuestion call per block (up to 4 questions, each with 2–4 concrete answers the session proposes from what it knows — the project's README, stack and code, the earlier answers — so the owner picks one or writes their own under «Other»; ask again when an answer leaves the MVP unclear; never fill a gap with a guess):

1. цель и проблема; пользователи и роли; главные сценарии;
2. данные (что хранится) и интеграции;
3. что входит в MVP и что нет; сроки, платформы, языки интерфейса;
4. список «только владелец»: аккаунты, ключи, оплата, домен, доступы внешних сервисов — что делает или даёт только владелец и какой функции MVP это нужно.

After each block: the questions and the answers verbatim, with the date, into «Решения владельца» of `decisions.md`; commit.

## 3. The specification

`docs/mvp/tz.md` from the template, every section filled from the answers:

- the blocks of step 2: goal and problem, users and roles, main scenarios, data, integrations, platforms, languages and deadlines;
- «Экраны» — every screen in words, under its title: what is on it, its states — with data, empty, loading, error, and the others the ТЗ needs — and its transitions (which control leads to which screen). The main scenarios and the functions name the screens by these titles. An MVP without screens (an API, a bot): a part per main scenario with its requests and answers or messages. No HTML and no mock-up here: the design is drawn from this section once the owner approved the ТЗ (step 5);
- «Функции и критерии приёмки»: each function `Ф<n>` with its screens (their titles in «Экраны») and its criteria `К<n>.<m>`, each a check an automated test makes — «Тест: <действие> → <результат>», errors and empty states too. The task «Приёмочные тесты MVP» writes one e2e test per criterion, so a criterion no test can check is no criterion: rewrite it;
- «Решения владельца» — the owner's decisions verbatim; «Вне MVP»; «Только владелец» — each item with the function that waits for it.

No design of the code beyond what the owner decided: the stack is the project's (its README and package files).

## 4. Codex review, showing, «ТЗ: утверждаю»

Before every showing Codex reviews what is shown — the entry rule's «Codex review of a document for the user»: its rounds, its timeout, the Fable step and the summary, as written there. A showing is every time the owner is shown something to decide on: the ТЗ (this step), the design (step 5), the plan (step 7). The showings are numbered `n` = 1, 2, … across the start, the rounds `k` per showing; in `R`: `s<n>-r<k>.md` the report, `s<n>-r<k>-answers.md` your answers, `s<n>-r<k>.diff` the changes.

- `$R/request.md`: the «Решения владельца» part of `decisions.md`, verbatim — the owner's words only, never your own assessment.
- Commit first: a round reviews a commit of `W`, with nothing uncommitted in `docs/mvp/`; note its SHA (`git -C "$W" rev-parse HEAD`) — the showing publishes exactly that commit (below). The ТЗ is reviewed as a document: `review-doc --dir` refuses a folder without the design, which comes only in step 5. Round 1 of a showing, in a Bash call with `timeout: 600000` (`TMPDIR=/tmp` in every review of the skill: the review browser of steps 5 and 6 keeps a socket there, and a long TMPDIR is refused):
  ```bash
  TMPDIR=/tmp "$Q" review-doc --request "$R/request.md" "$W/docs/mvp/tz.md" --output "$R/s<n>-r1.md"
  ```
  Showing 2 and later start with `--changed` of the changes since the commit shown last (`git -C "$W" diff <that commit> HEAD -- docs/mvp >"$R/s<n>-r1.diff"`).
- Exit 4 (`VERDICT: changes`): fix the findings in the files, answer each finding (fixed — how, or why not) in `$R/s<n>-r<k>-answers.md` and in «Ответы на замечания ревью» of `decisions.md`, commit, and review again with `--changed "$R/s<n>-r<k+1>.diff"` (the diff since the commit of round k), `--previous "$R/s<n>-r<k>.md" --answers "$R/s<n>-r<k>-answers.md"`.
- After the third `VERDICT: changes` of a showing ask Claude Fable 5.1 with effort `max`, once: a new sub-agent (Agent tool with `model: fable` and `effort: max`), never a fork of this session. It gets the paths of `$R/request.md`, of what Codex reviewed — `tz.md`, or the folder `$W/docs/mvp` and the plan file; read only: it changes nothing —, every Codex report and your answers — never your own assessment; for every finding it answers «fix it — and how» or «do not fix — and why». Rounds 4–6 go as 1–3, first per Fable's answer; when Codex repeats a finding Fable answered, the answer to it gives Fable's reasoning itself. Fable is not asked again in this showing.
- Exit 1: read the reason. Your own cause (a symbolic link or an empty `.md` in the folder, a long TMPDIR) — fix it and run again. Otherwise the showing goes with «Codex не проверял: <причина>», never silently without the review.

### The showing: an Orca artifact

The owner is shown the file itself, published by Orca: `tz.md` and `plan.md` as Markdown artifacts, `maket/index.html` as an HTML artifact. Only the commit the last review saw is published, with no edit between that review and the publishing; the owner's answer refers to that commit. The first showing of a file shares it, every later one updates the same path, so the link stays the same. In one Bash call, `<file>` the file under `docs/mvp/` — `tz.md`, `maket/index.html` or `plan.md` — and `<commit>` the SHA of the commit the last review of this showing saw, as noted (when Codex could not review, the commit it was run on), never `HEAD`:

```bash
W="<cache>/mvp-spec"; R="<cache>/mvp-start"; O="${ORCA_CLI_COMMAND:-orca-ide}"; F="<file>"; C="<commit>"
seen=1
[ ! -e "$R/shared" ] || { grep -qxF -- "$F" "$R/shared"; seen=$?; }
if ! head="$(git -C "$W" rev-parse --verify HEAD)" || ! dirty="$(git -C "$W" status --porcelain -- docs/mvp)"; then
    echo "ERROR: git failed in $W: nothing published"
elif ! [[ "$C" =~ ^[0-9a-f]{7,64}$ ]] || ! reviewed="$(git -C "$W" rev-parse --verify -q "$C^{commit}")" \
    || [ "$head" != "$reviewed" ] || [ -n "$dirty" ]; then
    echo "NOT REVIEWED: docs/mvp/ is not the commit $C of the last review: nothing published"
elif [ "$seen" -gt 1 ]; then
    echo "ERROR: $R/shared not read: nothing published"
elif [ "$seen" = 0 ]; then
    if "$O" artifacts update "$W/docs/mvp/$F" --json; then echo "updated: docs/mvp/$F"; else echo "FAILED: update of docs/mvp/$F"; fi
elif ! "$O" artifacts share "$W/docs/mvp/$F" --json; then
    echo "FAILED: share of docs/mvp/$F"
elif ! printf '%s\n' "$F" >>"$R/shared"; then
    echo "ERROR: docs/mvp/$F shared, but not written into $R/shared: its next showing is an update"
else
    echo "shared: docs/mvp/$F"
fi
```

- `shared:` or `updated:` — the JSON above it names the public link: give it to the owner in the chat. An update keeps the link the owner already has.
- `NOT REVIEWED:` — `docs/mvp/` changed after that review (or `<commit>` is not the commit it saw): nothing goes out unreviewed. Commit the change, review it (the next round), then run the block with that round's commit.
- `FAILED:` — the JSON above it names the reason:
  - `artifact_sharing_disabled`: publishing is off in this Orca, and only the owner turns it on — tell them to enable Settings → Artifacts → «Allow publishing public artifact links» and wait for their word; then run the block once more. Never retry it in a loop.
  - `sharing_unavailable_on_host`: a headless Orca server — tell the owner to run the start from the Orca desktop app, and stop; it continues from here (step 2).
  - the file is too large for the CLI (the error names an upload page in the browser): make the page smaller — drawings as inline SVG or CSS, no embedded photos —, review it again and publish that round's commit. Never upload it past the CLI: `update` and `unshare` find only what `share` recorded.
  - an update that finds no record of the path (it was shared from another Orca profile, or the record is gone): remove its line from `$R/shared` and run the block again — it shares the file anew; tell the owner that the old link stays public until they delete it in Orca's artifacts panel.
  - anything else: tell the owner the error, and stop.
- `ERROR:` — tell the owner the error, and stop.

With the link, in the chat: the summary of the entry rule (in which round Codex approved, what was fixed, whether Fable was asked and what it decided; without approval after the last round: the findings left and why, Fable's position — the owner decides, as the entry rule says). The link never goes into `docs/mvp/`: an interrupted start shows the same files again by `update` (step 2).

The owner answers in the chat: an Orca artifact takes no comments from here. Every comment: verbatim into `decisions.md`, an edit of the file, a commit, a review (the next showing), the artifact updated by the block. Then AskUserQuestion: «ТЗ: утверждаю?» — «Утверждаю» or «Есть правки». «Утверждаю»: the word verbatim, with the date, the question and the commit shown, into `decisions.md`, the status line of `tz.md` «утверждено владельцем <дата>», commit, step 5.

## 5. The design

Only after «ТЗ: утверждаю»: the screens of «Экраны» drawn on one board page, as on a Figma board — `docs/mvp/maket/index.html`, the only file of `maket/`. The page is what Codex reviews, what the owner is shown (an Orca HTML artifact) and approves, and what the plan, the implementers, the task reviews and the acceptance of the MVP read.

- `maket/` holds `index.html` only: the files of an earlier mock-up there go first (`git -C "$W" rm -rq --ignore-unmatch -- docs/mvp/maket`).
- Self-contained: CSS, scripts and pictures inside the page (drawings as inline SVG or CSS, no embedded photos) — Orca publishes the one file, and a relative link of it loads nothing. Anything external only from the hosts the review browser lets through (fonts.googleapis.com, fonts.gstatic.com, cdnjs.cloudflare.com, cdn.jsdelivr.net, unpkg.com, cdn.tailwindcss.com, code.jquery.com) — the review blocks every other host, and a frame that does not load is a finding.
- A frame per screen and state of «Экраны» — with data, empty, loading, error and the others it names —, each at the phone width 390 and at the desktop width 1440, labelled with the title of the screen, the state and the width.
- The transitions between the frames clickable, as «Экраны» names them: a control leads to its target frame (a link to the frame's anchor).
- Every screen of «Экраны» on the board, and every frame named in the ТЗ.
- The texts in the interface languages of the ТЗ, invented data (`data_rule`: the link is public).
- The board reads at both widths Codex views it at, 1440 and 390: on a narrow window a frame wider than the window scrolls in its own box or is scaled to fit, never cut off.

An MVP without screens (an API, a bot): a frame per main scenario with its requests and answers or messages. A Figma file or another mock-up moved in step 1 is the source of the board: its screens are drawn on it again, never kept as they are.

Codex reviews the folder as in step 4, with `--dir`: it reads the `.md` files of the folder and views `maket/index.html` at 1440 and 390 in a browser of its own. Round 1 of a showing, in a Bash call with `timeout: 600000`:

```bash
TMPDIR=/tmp "$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp" --changed "$R/s<n>-r1.diff" --output "$R/s<n>-r1.md"
```

The first design review's `--changed` says that `maket/index.html` is new and the ТЗ was approved by the owner; a later showing's is the diff since the commit shown last. The rounds, Fable after the third `VERDICT: changes` and the summary as in step 4. Then the showing of step 4 with `<file>` `maket/index.html`, the owner's comments as there, and AskUserQuestion: «Дизайн: утверждаю?» — «Утверждаю» or «Есть правки». «Утверждаю»: the answer verbatim, with the date, the question and the commit shown, into `decisions.md`, commit, step 6.

A later change of `tz.md` needs «ТЗ: утверждаю» again (step 4), and then the design is checked against it: its review as above, with `--changed` the diff of `tz.md` since the version approved. A board that needs changes then — and any later change of `maket/index.html` — needs «Дизайн: утверждаю» again.

## 6. The plan

Two files with the same tasks: the plan file `$R/plan.json` for `enqueue-plan` (the format: `docs/autopilot.md` of the kit, «Файл плана»; never in the repository) and `docs/mvp/plan.md` from the template, every task with all its fields as in the plan file. Change them together, always.

- A task is one PR that one implementer does in one go and Codex reviews at once: split anything bigger.
- `what` holds everything the task needs from the ТЗ and the design — screens, fields, rules, texts, errors — not «см. ТЗ»; it names the functions (`Ф<n>`) and the screens as frames of the design: `maket/index.html` and the title of the frame. `acceptance`: the checks, «Тест: …» each. `packages`: the packages the task installs, by the project's package managers. `depends_on`, `stage`.
- The texts have no line «Зависит от #N» or «MVP: #N» and nothing has `<!-- agent-queue:`: the command writes them and refuses a plan with them. `data_rule` holds here too.
- The first task: key `mvp-docs`, title «Утверждённые документы MVP», stage 1, no `depends_on`. `what`: carry `docs/mvp/` from the commit `<SHA>` of the branch `mvp/spec` on `origin` into `<base>` as it is (`git rm -rq --ignore-unmatch docs/mvp && git checkout <SHA> -- docs/mvp`: a file of an earlier `docs/mvp/` the approved version lacks goes too), change nothing in it and nothing outside it. `acceptance`: `git diff --exit-code <SHA> HEAD -- docs/mvp` prints nothing; the branch changes no file outside `docs/mvp/`. `<SHA>` is the commit of `W` the review of the plan saw — set it after every commit.
- Every other task depends on `mvp-docs`.
- The last task: key `acceptance-tests`, title «Приёмочные тесты MVP», in the last stage, `depends_on` every other key. `what`: one e2e test per criterion of the ТЗ (`К<n>.<m>`), the criterion's number in the test's name. `acceptance`: a test for every criterion, all of them green in the full `<tests.full>`.
- `title`: the name of the MVP (the title of `tz.md`); `acceptance`: the MVP's criteria — the functions and criteria of the ТЗ in short; `owner_only`: the items of «Только владелец»; `limits`: only when the owner decided numbers, otherwise the defaults (3 in progress, 20 a day, the plan × 1,5 in all).

Codex reviews the plan as in step 4, the folder (the ТЗ, the design in `maket/`) and the plan file as the document that goes with it: `TMPDIR=/tmp "$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp" "$R/plan.json" --changed … --output …`; the first plan review's `--changed` says that `plan.md` and the plan file are new and the ТЗ and the design were approved by the owner. The plan has no «утверждаю» of its own: the answer to the launch question approves it.

## 7. The launch question

First show the plan: the showing of step 4 with `<file>` `plan.md`, a Markdown artifact; the links of the ТЗ and the design stay as the owner has them. Then AskUserQuestion «Запустить MVP без остановки?», the summary in the question itself: the number of tasks and stages (the first «Утверждённые документы MVP», the last «Приёмочные тесты MVP»); the limits; when the autopilot calls the owner — the items of «Только владелец» and which tasks wait for them, the acceptance at the end, and what else `docs/autopilot.md` names for this version. The options:

- «Да» — the plan with the autopilot;
- «В обычную очередь» — the same plan without it: the tasks' questions go to the owner as in any queue;
- «Правки» — back to step 6;
- «Нет» — nothing is enqueued.

«Да» and «В обычную очередь»:

1. The answer verbatim into `decisions.md`, commit; `git -C "$W" status --porcelain` is empty. That commit adds only the owner's answer to what the plan review saw: set `<SHA>` of `mvp-docs` in the plan file to `git -C "$W" rev-parse HEAD`.
2. Take the links down: after the answer to the launch question and before the worktree goes — Orca finds an artifact by the path of its file. In one Bash call:
   ```bash
   W="<cache>/mvp-spec"; R="<cache>/mvp-start"; O="${ORCA_CLI_COMMAND:-orca-ide}"
   if [ ! -e "$R/shared" ]; then echo "nothing published"
   elif ! mapfile -t shared <"$R/shared"; then echo "ERROR: $R/shared not read: nothing taken down"
   else
       left=()
       for f in "${shared[@]}"; do "$O" artifacts unshare "$W/docs/mvp/$f" --json || left+=("$f"); done
       if [ "${#left[@]}" -gt 0 ]; then printf '%s\n' "${left[@]}" >"$R/shared"; echo "STILL PUBLIC: ${left[*]}"
       elif rm -f -- "$R/shared"; then echo "taken down: ${shared[*]}"
       else echo "ERROR: taken down: ${shared[*]}, but $R/shared not removed"; fi
   fi
   ```
   `STILL PUBLIC:` — tell the owner which links are still open: they can delete them in Orca's artifacts panel. `ERROR:` — tell the owner the error and the links it left open. The files stay in `docs/mvp/` either way.
3. `git -C "$W" push origin mvp/spec`, never forced. Refused (the branch on `origin` has other commits): stop and tell the owner.
4. In `$M`: `"$Q" enqueue-plan --autopilot "$R/plan.json"` for «Да», `"$Q" enqueue-plan "$R/plan.json"` for «В обычную очередь».
   - Exit 0: the JSON names the «MVP» issue (`mvp`) and the tasks — give the owner `https://github.com/<repo>/issues/<mvp>` and the number of tasks created.
   - Exit 4: refused, nothing created (`REFUSED: …` on stderr): fix the plan file and `plan.md` together, commit, review the change (step 6), push, show the plan again (step 4: it is shared anew), and ask the launch question again.
   - Exit 1: run the same command once more — it delivers only what is missing and creates nothing twice. Failing again: tell the owner the error and the command; keep `W` — the start continues from here (step 2).
5. `git -C "$M" worktree remove "$W"`. The branch `mvp/spec` stays: the first task carries `docs/mvp/` from it. `R` stays as the record of the reviews.

«Нет»: nothing is enqueued or pushed. The answer into `decisions.md`, commit, the links taken down (item 2), then `git -C "$M" worktree remove "$W"`; the branch `mvp/spec` keeps every round. Tell the owner: `/agent-queue-start` continues from it (the showings are shared anew), `git branch -D mvp/spec` drops it.

After the launch the implementers, the task reviews and the acceptance read `docs/mvp/` from their worktrees, once `mvp-docs` is merged. A change of the ТЗ after the start is a task of the same MVP (`agent-queue enqueue-plan --mvp <E>`), never a new start.

## 8. The line for task-rules.md

After a launch, offer the line for `.agent-queue/task-rules.md` as text:

```
- MVP: ТЗ — docs/mvp/tz.md, план — docs/mvp/plan.md, макет — docs/mvp/maket/, решения владельца — docs/mvp/decisions.md. Задача со строкой «MVP: #<E>» читает их перед работой.
```

AskUserQuestion: «Записать эту строку в .agent-queue/task-rules.md?» — «Да: записать, закоммитить и запушить в <base>» or «Нет: добавлю сам». Only on «Да», in one Bash call, under the merge lock, so that no coordinator updates the main checkout meanwhile. Every read of the checkout is checked on its own exit code before anything is compared: a failing git is an error, never a clean checkout or a matching commit, and nothing is written after it.

```bash
M="<main checkout>"; Q="$HOME/.local/bin/agent-queue"; B="<base>"; F=.agent-queue/task-rules.md
cd "$M" || exit 1
"$Q" merge-lock acquire agent-queue-start 60 || exit
status=0
error() { printf 'ERROR: %s\n' "$*" >&2; status=1; }
if ! git -C "$M" fetch -q origin "$B"; then error "git fetch origin $B failed: nothing written"
elif ! branch="$(git -C "$M" branch --show-current)"; then error "git branch --show-current failed: nothing written"
elif ! dirty="$(git -C "$M" status --porcelain)"; then error "git status failed: nothing written"
elif ! head="$(git -C "$M" rev-parse --verify HEAD)"; then error "git rev-parse HEAD failed: nothing written"
elif ! base="$(git -C "$M" rev-parse --verify "origin/$B")"; then error "git rev-parse origin/$B failed: nothing written"
elif ! tracked="$(git -C "$M" ls-tree --name-only "$head" -- "$F")"; then error "git ls-tree failed: nothing written"
elif [ "$branch" != "$B" ] || [ -n "$dirty" ] || [ "$head" != "$base" ] || [ "$tracked" != "$F" ]; then status=2
elif ! last="$(tail -c 1 -- "$F")" || ! { { [ -z "$last" ] || printf '\n'; } && printf '%s\n' '<the line>'; } >>"$F" \
    || ! git -C "$M" commit -q -m "<по-русски: task-rules — ссылка на docs/mvp/ (решение владельца)>" -- "$F" \
    || ! git -C "$M" push -q origin "HEAD:$B"; then
    if git -C "$M" reset -q --hard "$head"; then error "$F not written or not pushed: the change is undone"
    else error "$F not written or not pushed, and git reset --hard $head failed: the main checkout needs the owner"; fi
fi
"$Q" merge-lock release agent-queue-start || error "merge-lock release agent-queue-start failed"
echo "status=$status"
exit "$status"
```

- `status=0`: written, committed and pushed.
- `status=2`: checked, and the main checkout is not on `<base>`, not clean, not at `origin/<base>`, or `task-rules.md` is not a file of `<base>` — nothing written: give the owner the line to add by hand.
- `status=1`: an error, its reason on stderr — git failed while the checkout was read (nothing written), the write, commit or push failed (the change undone: the checkout is back at the checked commit), or `merge-lock release` failed. Tell the owner the error and give the line as text. When the reset failed too, say so first: the main checkout holds a change or a commit no one pushed, and only the owner resolves it.
- No `status=` line: `merge-lock acquire` did not take the lock — exit 2, a coordinator is merging: run the block again in a minute; exit 1, an error: tell the owner and give the line.

Every other file of `.agent-queue/` stays the owner's.

## At the end

Tell the owner what is where: the «MVP» issue (or that nothing was enqueued), the branch `mvp/spec` and whether it is pushed, the design in `docs/mvp/maket/index.html`, the Orca links taken down (or which are still open, to delete in Orca's artifacts panel), `R` with the reviews, what is left to the owner (the items of «Только владелец», the line of step 8 when it was not written).
