---
name: agent-queue-start
description: "MVP start of a new project of the agent queue (agent-queue-kit), in Orca: asks the owner block by block, writes the specification (ТЗ, screens in words), after its «утверждаю» the design (a board page docs/mvp/maket/index.html) and the plan — files in docs/mvp/ on the branch mvp/spec in its own worktree; has Codex review every version and shows the owner the reviewed one as an Orca artifact; after «утверждаю» to the design and «да» to the launch question (the owner is needed five times in all) puts the plan into the queue with `agent-queue enqueue-plan`, with the autopilot or without. Use when the owner runs /agent-queue-start or asks to start a project's MVP, write its ТЗ and design, or launch it without stops — in a Claude session in Orca, in the main checkout of a project with .agent-queue/config.json. Not for the agents of queue tasks, not for a project with an open «MVP» issue, and not for changes to an MVP already started (those are tasks of that MVP)."
---

# Agent queue: start of an MVP

The owner prepares a new project (stack, `agent-queue init` — it creates the Orca automations of the queue and enables the watchdog —, the test recorder) and runs `/agent-queue-start` in a Claude session in Orca; what a launch with the autopilot needs beyond that — the stand of the acceptance (`autopilot.app` of the config) and the driver's automation — the skill sees to itself at the launch question (step 7). This skill takes the owner from there to an approved specification (ТЗ), design and MVP plan — files in `docs/mvp/` that Claude and Codex both read — and ends with one question: launch the MVP without stops? The ТЗ comes first, its screens in words; once the owner approves it, the design: one self-contained board page `docs/mvp/maket/index.html`, every screen and state a labelled frame, as on a Figma board. Codex reviews every version, and the owner is shown the version the last review saw as an Orca artifact — a public link to the file, taken down after the launch question. The owner is needed five times in all: to prepare the project, to approve the ТЗ («ТЗ: утверждаю»), to approve the design («Дизайн: утверждаю»), to say «да» to the plan (the launch question), and to accept the MVP at the end.

How the whole autopilot works, the plan file and the «MVP» issue: `docs/autopilot.md` of the kit (path below).

## Rules

- **Nothing goes into the queue and no application code is written before the owner's «Да» or «В обычную очередь» to the launch question (step 7).** Until then the skill only asks, writes the files of `docs/mvp/` in its own worktree, commits them there, has Codex review them, shows them to the owner as Orca artifacts and, for the launch question, checks a stand of the acceptance in a worktree of the check (step 7). No `enqueue`, `enqueue-plan` or issue, no push.
- **The main checkout stays clean.** Every file is written in the skill's worktree `W` on the branch `mvp/spec`, outside the main checkout; in `W` only `docs/mvp/` changes. `docs/mvp/` reaches the base branch only through the first task of the plan (a queue task with a Codex review), never through a commit or push to the base branch. The exceptions are the stand's key of step 7 and the line of step 8, each on the owner's explicit «Да» or «да».
- **`.agent-queue/` is the owner's**: the skill reads `task-rules.md` and writes it only in step 8, on the owner's «да» in this conversation; of `config.json` it writes only the key `autopilot.app` — the stand its check passed, none the owner wrote — in step 7, item 5, after the owner's «Да» to the launch question.
- **No production data.** `docs/mvp/` goes to GitHub and into every task of the MVP, and every showing is a public link: `data_rule` of the config holds for it as for any issue — real names, phone numbers, message texts, ids, tokens and keys never go in; examples use invented names and numbers. When the owner pastes real data, describe the case in general terms.
- **The links stay out of the repository.** An Orca artifact link opens the document for anyone who has it: the skill gives it to the owner in the chat, never writes it into `docs/mvp/`, an issue or a commit, and takes it down after the launch question (step 7). Only the committed version the last Codex review saw is published (step 4).
- **The owner's words verbatim.** Every answer, comment and decision of the owner goes into `docs/mvp/decisions.md` as written, with the date and the question it answers; documents never put words in the owner's mouth. When the owner answers an advice of the session — in the questions or in the conversation before them —, that question is the advice with its substance: what exactly it proposed and what it promised (for a package: which screens, panels, tables and forms it gives), never shortened to its name.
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
if out="$("$O" artifacts list --json 2>&1)"; then echo "Orca: ok"; else printf '%s\nOrca FAILED\n' "$out"; exit 1; fi
```

- Exit 0, `Orca: ok`: go on; the list itself is not needed, so it is not printed. The publish setting is not checked here: `list` is never gated by it, and no command checks it without publishing — the first showing meets its refusal (step 4).
- Exit 1, `Orca FAILED` under Orca's answer: naming `sharing_unavailable_on_host` — a headless Orca server, with no Orca account to publish from: tell the owner to run `/agent-queue-start` from the Orca desktop app, and stop. Anything else (no such command, Orca not running, no Orca account signed in): show the owner the error, tell them that the start runs in the Orca desktop app signed in to their Orca account, and stop.

1. `"$Q" doctor`. Exit 0: go on. Exit 4: show the owner the lines with «!!» — the project is not ready (README of the kit, «Установка»; the steps `agent-queue init` printed) — and stop. Any other exit: an error, stop.
2. `gh issue list --repo <repo> --label agent:mvp --state open --json number,title,url`. An issue there: the MVP has started already — tell the owner its link and stop: changes to it are tasks of that MVP (`agent-queue enqueue-plan --mvp <E>`, `docs/autopilot.md`), not a new start. A failing `gh` is an error, never «no MVP»: stop.
3. The kit: `K="$("$Q" version | cut -d' ' -f2-)"` — its `templates/mvp/` (the templates of `tz.md`, `plan.md`, `decisions.md`) and `docs/autopilot.md` (read the sections the plan file, the «MVP» issue and what the autopilot does in this version: a section marked «Заполнит задача N» is not there yet).
4. `git -C "$M" fetch -q origin <base>`, then `git -C "$M" ls-tree -d origin/<base> docs/mvp`: the base branch already has `docs/mvp/` (the documents of an earlier MVP) → AskUserQuestion: start from them (the worktree of step 2 starts from `origin/<base>` and has them; the questions cover only what they leave open) or stop. Their screens go into «Экраны» of `tz.md` in words (step 3); their `maket/` is only the source of the board of step 5, which replaces it.
5. Read `$M/.agent-queue/task-rules.md`. When it links documents of a specification or a mock-up — a Claude document (`claude.ai/…`), a Google document, a Figma file, a file named as a ТЗ or a mock-up — AskUserQuestion: «Перенести их в docs/mvp/ и продолжить» or «Начать новые». Moving them: read each (a Claude document with its docs tools, a file as it is; what the session cannot open, the owner exports to a file), put its content into `tz.md` in the template's sections and its screens into «Экраны» of `tz.md` in words (step 3), and write «Перенесено из <ссылка>» into `decisions.md`; a Figma file or another mock-up is the source of the step «Дизайн» (step 5) — its screens are drawn on the board again, never kept as they are. Then ask only what they leave open. `task-rules.md` itself stays as it is (step 8 offers the new line).

## 2. The worktree and the questions

```bash
W="<cache>/mvp-spec"; R="<cache>/mvp-start"
```

`W` is the skill's worktree on the branch `mvp/spec`, `R` its directory for the review inputs, the reports, the plan file and `sharing/` — the marks of the shares the skill started (step 4); both outside every checkout. Which files are published, Orca itself records, by their paths. `<cache>` inside `$M` (a `cache_dir` pointing into the repository): tell the owner and stop.

- `git -C "$M" worktree list --porcelain` names `W`, or the branch `mvp/spec` exists (`git -C "$M" rev-parse -q --verify refs/heads/mvp/spec`, or `origin/mvp/spec` after `git -C "$M" fetch -q origin`): an earlier start was interrupted. Read `decisions.md` and `git -C "$M" log --oneline origin/<base>..mvp/spec` (`origin/mvp/spec` when only it is left), tell the owner where it stopped, and AskUserQuestion: continue from it, or start again. Again: first take down the links of the earlier start (the block of step 7, item 2 — it needs the paths and `R` only, so it works without `W` too; what it reports, the owner hears before anything is removed), then `git -C "$M" worktree remove --force "$W"` and `git -C "$M" branch -D mvp/spec` — all only after the owner chose it, since they drop that work; a pushed `origin/mvp/spec` is the owner's to delete. Continue: `git -C "$M" worktree add "$W" mvp/spec` when there is no worktree yet, and go on from the step where it stopped; a file shown before is shown again at the link the owner already has (the showing block updates what Orca has a record of).
- New: `git -C "$M" worktree add --no-track -b mvp/spec "$W" origin/<base>` (no upstream: a bare `git push` must never reach `<base>`), `mkdir -p "$W/docs/mvp" "$R"`, `cp -n "$K/templates/mvp/tz.md" "$K/templates/mvp/decisions.md" "$W/docs/mvp/"` (`-n`: documents already there stay). No `maket/` yet: the design comes in step 5, the plan in step 6.
- Every round ends with a commit in `W` — `git -C "$W" add docs/mvp && git -C "$W" commit -q -m "<по-русски: что изменилось — показ N, раунд k>"` — so the review sees, and the owner is shown, a commit. Nothing is pushed before step 7.

The questions, block by block, one AskUserQuestion call per block (up to 4 questions, each with 2–4 concrete answers the session proposes from what it knows — the project's README, stack and code, the earlier answers — so the owner picks one or writes their own under «Other»; ask again when an answer leaves the MVP unclear; never fill a gap with a guess):

1. цель и проблема; пользователи и роли; главные сценарии;
2. данные (что хранится) и интеграции;
3. что входит в MVP и что нет; сроки, платформы, языки интерфейса; технология интерфейса — только в проекте, где уже стоит UI-фреймворк или пакет админ-панели (below);
4. список «только владелец»: аккаунты, ключи, оплата, домен, доступы внешних сервисов — что делает или даёт только владелец и какой функции MVP это нужно.

After each block: the questions and the answers verbatim, with the date, into «Решения владельца» of `decisions.md`; commit.

**The interface technology.** Before block 3 read the project's package files — `composer.json`, `package.json` and the other manifests of its package managers — and its README, looking for an installed UI framework or admin-panel package: one that brings ready screens, panels, tables or forms of its own look (an admin panel such as Filament, Nova or react-admin; a component kit such as Vuetify or MUI). Check every candidate by the dependencies and the code before asking anything: it counts only as a dependency of the application itself, not only of a build tool, the tests or an internal preview page. Only a package that passes this check makes block 3 ask what the screens of the MVP are built on. The options come from those packages and say what each gives and how the board of step 5 looks, for example «Экраны на <пакет>: <что он даёт — панель, таблицы, формы, вход>; доска — в его стандартном виде» and «Свои страницы проекта (<шаблоны или фреймворк страниц из файлов пакетов>); доска — свой вид». A question takes 2–4 answers: up to three such packages — an option for each and one for the project's own pages; more — the question names them all in its text, its options are three of them and the project's own pages, and the owner picks any other named one under «Other». When block 3 already has four questions, this one goes in an AskUserQuestion call of its own right after it. An answer of the owner's own under «Other» — for example the package's tables and forms with the project's own navigation — is kept as it is. The answer, verbatim in `decisions.md` as every answer, fixes the technology of the ТЗ (step 3), the board (step 5) and the plan (step 6). A project without such a package gets no such question: the stack is the project's, as before.

In a project with such a package (checked as above), a fork of the interface technology the session notices later — while writing the ТЗ, the design or the plan: whether a stock panel or screen of the installed package stays, which of its parts the screens use — is the owner's as well: ask it (AskUserQuestion), its answer verbatim into `decisions.md` and into the documents as above. Never settle it yourself, and never leave it to the implementer of a task. Any other gap, in any project, goes to the owner as the questions above say: never a guess.

## 3. The specification

`docs/mvp/tz.md` from the template, every section filled from the answers:

- the blocks of step 2: goal and problem, users and roles, main scenarios, data, integrations, platforms, languages and deadlines; the interface technology, when step 2 asked about it — the owner's answer — in «Платформы, языки и сроки» of `tz.md`;
- «Экраны» — every screen in words, under its title: what is on it, its states — with data, empty, loading, error, and the others the ТЗ needs — and its transitions (which control leads to which screen). The main scenarios and the functions name the screens by these titles. An MVP without screens (an API, a bot): a part per main scenario with its requests and answers or messages. No HTML and no mock-up here: the design is drawn from this section once the owner approved the ТЗ (step 5);
- «Функции и критерии приёмки»: each function `Ф<n>` with its screens (their titles in «Экраны») and its criteria `К<n>.<m>`, each a check an automated test makes — «Тест: <действие> → <результат>», errors and empty states too. The task «Приёмочные тесты MVP» writes one e2e test per criterion, so a criterion no test can check is no criterion: rewrite it;
- «Решения владельца» — the owner's decisions verbatim; «Вне MVP»; «Только владелец» — each item with the function that waits for it.

No design of the code beyond what the owner decided: the stack is the project's (its README and package files). What the screens are built on is the owner's answer of step 2 when there was one, never the session's choice and never left open.

## 4. Codex review, showing, «ТЗ: утверждаю»

Before every showing Codex reviews what is shown — the entry rule's «Codex review of a document for the user»: its rounds, its timeout, the Fable step and the summary, as written there. A showing is every time the owner is shown something to decide on: the ТЗ (this step), the design (step 5), the plan (step 7). The showings are numbered `n` = 1, 2, … across the start, the rounds `k` per showing; in `R`: `s<n>-r<k>.md` the report, `s<n>-r<k>-answers.md` your answers, `s<n>-r<k>.diff` the changes.

- `$R/request.md`: the «Решения владельца» part of `decisions.md`, verbatim — the owner's words only, never your own assessment.
- Commit first: a round reviews a commit of `W`, with nothing uncommitted in `docs/mvp/`; note its SHA (`git -C "$W" rev-parse HEAD`) — the showing publishes exactly that commit (below). The ТЗ is reviewed as a document: `review-doc --dir` refuses a folder without the design, which comes only in step 5. Round 1 of a showing, in a Bash call with `timeout: 600000`:
  ```bash
  "$Q" review-doc --request "$R/request.md" "$W/docs/mvp/tz.md" --output "$R/s<n>-r1.md"
  ```
  Showing 2 and later start with `--changed` of the changes since the commit shown last (`git -C "$W" diff <that commit> HEAD -- docs/mvp >"$R/s<n>-r1.diff"`).
- Exit 4 (`VERDICT: changes`): fix the findings in the files, answer each finding (fixed — how, or why not) in `$R/s<n>-r<k>-answers.md` and in «Ответы на замечания ревью» of `decisions.md`, commit, and review again with `--changed "$R/s<n>-r<k+1>.diff"` (the diff since the commit of round k), `--previous "$R/s<n>-r<k>.md" --answers "$R/s<n>-r<k>-answers.md"`.
- After the third `VERDICT: changes` of a showing ask the strongest Claude model with effort `max`, once — currently Fable: a new sub-agent (Agent tool with `model: fable` and `effort: max`), never a fork of this session; a name without a version means the latest Fable model. It gets the paths of `$R/request.md`, of what Codex reviewed — `tz.md`, or the folder `$W/docs/mvp` and the plan file; read only: it changes nothing —, every Codex report and your answers — never your own assessment; for every finding it answers «fix it — and how» or «do not fix — and why». Rounds 4–6 go as 1–3, first per Fable's answer; when Codex repeats a finding Fable answered, the answer to it gives Fable's reasoning itself. Fable is not asked again in this showing.
- Exit 1: read the reason. Your own cause (a symbolic link or an empty `.md` in the folder) — fix it and run again. Otherwise the showing goes with «Codex не проверял: <причина>», never silently without the review.

### The showing: an Orca artifact

The owner is shown the file itself, published by Orca: `tz.md` and `plan.md` as Markdown artifacts, `maket/index.html` as an HTML artifact. Only the commit the last review saw is published, byte for byte, with no edit between that review and the publishing; the owner's answer refers to that commit. Orca records a shared file by its path: a showing updates the artifact Orca has a record of, and shares the file only when Orca has none — so the link stays the same. A share makes the public artifact first and records the path after it: one cut off in between leaves a public link Orca has no record of — the next share of the path finishes it, at the same link with no second artifact, but `unshare` does not see it. So before a share the block marks it as started (`$R/sharing/<file>`, the write checked), and the take-down (step 7) counts a marked file without Orca's record as unconfirmed, never as not published. In one Bash call, `<file>` the file under `docs/mvp/` — `tz.md`, `maket/index.html` or `plan.md` — and `<commit>` the SHA of the commit the last review of this showing saw, as noted (when Codex could not review, the commit it was run on), never `HEAD`:

```bash
W="<cache>/mvp-spec"; R="<cache>/mvp-start"; O="${ORCA_CLI_COMMAND:-orca-ide}"; F="<file>"; C="<commit>"
P="docs/mvp/$F"; K="$R/sharing/${F//\//_}"
# reviewed: 0 — what goes out is the commit C of the last review: HEAD is C, docs/mvp/ holds nothing beside it
# (untracked and ignored files too, whatever the git settings), and P is a regular file of C whose bytes on disk are
# its blob's as they are — no clean filter or line-end conversion of .gitattributes between them, as Orca reads the
# file itself; 4 — it is not; 1 — git failed.
reviewed() {
    local head others entry commit rc blob
    head="$(git -C "$W" rev-parse --verify HEAD)" || return 1
    others="$(git -C "$W" status --porcelain --untracked-files=all --ignored -- docs/mvp)" || return 1
    entry="$(git -C "$W" ls-tree "$head" -- "$P")" || return 1
    [[ "$C" =~ ^[0-9a-f]{7,64}$ ]] || return 4
    # exit 1: no commit of that name (unknown, ambiguous, not a commit); any other exit is a failure of git
    commit="$(git -C "$W" rev-parse --verify -q "$C^{commit}")"; rc=$?
    if [ "$rc" = 1 ]; then return 4; elif [ "$rc" != 0 ]; then return 1; fi
    [ "$commit" = "$head" ] && [ -z "$others" ] && [ -f "$W/$P" ] && [ ! -L "$W/$P" ] || return 4
    blob="$(git -C "$W" hash-object --no-filters -- "$P")" || return 1
    [ "$entry" = "100644 blob $blob"$'\t'"$P" ] || [ "$entry" = "100755 blob $blob"$'\t'"$P" ] || return 4
}
reviewed; r=$?
if [ "$r" = 1 ]; then echo "ERROR: git failed in $W: nothing published"; exit 1; fi
if [ "$r" != 0 ]; then echo "NOT REVIEWED: $P is not the file of $C, the commit of the last review: nothing published"; exit 4; fi
if out="$("$O" artifacts update "$W/$P" --json 2>&1)"; then printf '%s\nupdated: %s\n' "$out" "$P"; exit 0; fi
if ! grep -qF 'has not been shared from the active Orca profile' <<<"$out"; then
    printf '%s\nFAILED: update of %s\n' "$out" "$P"; exit 2
fi
# The mark of a share started: it stays until the take-down sees Orca take the link down.
if ! mkdir -p -- "$R/sharing" || ! : >"$K"; then echo "ERROR: $K not written: nothing published"; exit 1; fi
if out="$("$O" artifacts share "$W/$P" --json 2>&1)"; then printf '%s\nshared: %s\n' "$out" "$P"; exit 0; fi
printf '%s\nFAILED: share of %s\n' "$out" "$P"; exit 2
```

- Exit 0, `updated:` or `shared:` — Orca's JSON above it names the public link (`result.shareUrl`): give it to the owner in the chat. An update keeps the link the owner already has. A share of a file shown before (Orca has no record of its path any more — another Orca profile, or the record was dropped) makes a new link: tell the owner the old one may still be open, to delete in Orca's artifacts panel.
- Exit 4, `NOT REVIEWED:` — nothing goes out unreviewed: `HEAD` is not `<commit>`; or `docs/mvp/` holds a file beside the commit (`git -C "$W" status --porcelain --untracked-files=all --ignored -- docs/mvp` names it: untracked, changed, or one the project's `.gitignore` drops — such a file goes in with `git -C "$W" add -f`); or the file is not a regular file of the commit with the very bytes on disk — an edit after the review, also one a filter or a line-end conversion of the project's `.gitattributes` hides from git (`git -C "$W" cat-file blob <commit>:docs/mvp/<file> | cmp - "$W/docs/mvp/<file>"` names the first difference). Commit the change, review it (the next round), then run the block with that round's commit. A project that converts the files of `docs/mvp/` on every checkout, so that the bytes on disk are never the commit's: tell the owner — the showing cannot publish the reviewed bytes there.
- Exit 2, `FAILED:` — Orca's error above it names the reason:
  - `artifact_sharing_disabled`: publishing is off in this Orca, and only the owner turns it on — tell them to enable Settings → Artifacts → «Allow publishing public artifact links» and wait for their word; then run the block once more. Never retry it in a loop.
  - `sharing_unavailable_on_host`: a headless Orca server — tell the owner to run the start from the Orca desktop app, and stop; it continues from here (step 2).
  - the file is too large for the CLI (the error names an upload page in the browser): make the page smaller — drawings as inline SVG or CSS, no embedded photos —, review it again and publish that round's commit. Never upload it past the CLI: Orca keeps the record of what its `share` published only.
  - an update that finds the artifact gone (the owner deleted it in Orca's artifacts panel): `"$O" artifacts unshare "$W/docs/mvp/<file>" --json` drops Orca's stale record of the path; then run the block again — it shares the file anew.
  - a share cut off (Orca stopped or the connection broke during it): its mark stays; run the block once more — Orca's next share of the path finishes the one cut off, at the same link with no second artifact. Failing again: tell the owner the error, and stop; until a share of the file is finished, the take-down names it unconfirmed.
  - anything else: tell the owner the error, and stop.
- Exit 1, `ERROR:` — git failed, or the mark could not be written: nothing published; tell the owner the error, and stop.

With the link, in the chat: the summary of the entry rule (in which round Codex approved, what was fixed, whether Fable was asked and what it decided; without approval after the last round: the findings left and why, Fable's position — the owner decides, as the entry rule says). The link never goes into `docs/mvp/`: an interrupted start shows the same files again by `update` (step 2).

The owner answers in the chat: an Orca artifact takes no comments from here. Every comment: verbatim into `decisions.md`, an edit of the file, a commit, a review (the next showing), the artifact updated by the block. Then AskUserQuestion: «ТЗ: утверждаю?» — «Утверждаю» or «Есть правки». «Утверждаю»: the word verbatim, with the date, the question and the commit shown, into `decisions.md`, the status line of `tz.md` «утверждено владельцем <дата>», commit, step 5.

## 5. The design

Only after «ТЗ: утверждаю»: the screens of «Экраны» drawn on one board page, as on a Figma board — `docs/mvp/maket/index.html`, the only file of `maket/`. The page is what Codex reviews, what the owner is shown (an Orca HTML artifact) and approves, and what the plan, the agents of its tasks and the acceptance of the MVP read.

- `maket/` holds `index.html` only: the files of an earlier mock-up there go first (`git -C "$W" rm -rq --ignore-unmatch -- docs/mvp/maket`).
- Self-contained: CSS, scripts and pictures inside the page (drawings as inline SVG or CSS, no embedded photos) — Orca publishes the one file, and a relative link of it loads nothing. Anything external only over https from the font and CDN hosts of the design (fonts.googleapis.com, fonts.gstatic.com, cdnjs.cloudflare.com, cdn.jsdelivr.net, unpkg.com, cdn.tailwindcss.com, code.jquery.com), never another host: the review's browser lets the page load anything, so this list is the board's own rule, and a frame that does not load is a finding.
- A frame per screen and state of «Экраны» — with data, empty, loading, error and the others it names —, each at the phone width 390 and at the desktop width 1440, labelled with the title of the screen, the state and the width.
- The transitions between the frames clickable, as «Экраны» names them: a control leads to its target frame (a link to the frame's anchor).
- Every screen of «Экраны» on the board, and every frame named in the ТЗ.
- Each screen as the ТЗ decides its interface technology (step 2): the look the owner chose wherever the owner chose one — for the parts the package builds too, such as a setting of its menu —, and what the owner left to an installed UI framework or admin-panel package in its stock look, as the package shows it out of the box, so that the board shows what the package gives. Without that answer (no such package), a look of their own, as before.
- The texts in the interface languages of the ТЗ, invented data (`data_rule`: the link is public).
- The board reads at both widths Codex views it at, 1440 and 390: on a narrow window a frame wider than the window scrolls in its own box or is scaled to fit, never cut off.

An MVP without screens (an API, a bot): a frame per main scenario with its requests and answers or messages. A Figma file or another mock-up moved in step 1 is the source of the board: its screens are drawn on it again, never kept as they are.

Codex reviews the folder as in step 4, with `--dir`: it reads the `.md` files of the folder and views `maket/index.html` at 1440 and 390 in Orca's built-in browser. Round 1 of a showing, in a Bash call with `timeout: 600000`:

```bash
"$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp" --changed "$R/s<n>-r1.diff" --output "$R/s<n>-r1.md"
```

The first design review's `--changed` says that `maket/index.html` is new and the ТЗ was approved by the owner; a later showing's is the diff since the commit shown last. The rounds, Fable after the third `VERDICT: changes` and the summary as in step 4. Then the showing of step 4 with `<file>` `maket/index.html`, the owner's comments as there, and AskUserQuestion: «Дизайн: утверждаю?» — «Утверждаю» or «Есть правки». «Утверждаю»: the answer verbatim, with the date, the question and the commit shown, into `decisions.md`, commit, step 6.

A later change of `tz.md` needs «ТЗ: утверждаю» again (step 4), and then the design is checked against it: its review as above, with `--changed` the diff of `tz.md` since the version approved. A board that needs changes then — and any later change of `maket/index.html` — needs «Дизайн: утверждаю» again.

## 6. The plan

Two files with the same tasks: the plan file `$R/plan.json` for `enqueue-plan` (the format: `docs/autopilot.md` of the kit, «Файл плана»; never in the repository) and `docs/mvp/plan.md` from the template, every task with all its fields as in the plan file. Change them together, always.

- A task is one PR that one agent does in one go, checked by its full tests and its self-check against its `acceptance`: split anything bigger.
- `what` holds everything the task needs from the ТЗ and the design — screens, fields, rules, texts, errors — not «см. ТЗ»; it names the functions (`Ф<n>`) and the screens as frames of the design: `maket/index.html` and the title of the frame. `acceptance`: the checks, «Тест: …» each. `packages`: the packages the task installs, by the project's package managers. `depends_on`, `stage`.
- The interface technology, when the ТЗ names it (step 2): the `what` of every task with screens names it as the owner decided — what its screens and their parts are built on, and what of the installed package stays or goes when the owner said so —, never leaves it to the implementer; «Сводка» of `plan.md` names it too. A fork of it the owner has not decided is asked first (step 2), never written into the plan as the session's own choice.
- The texts have no line «Зависит от #N» or «MVP: #N» and nothing has `<!-- agent-queue:`: the command writes them and refuses a plan with them. `data_rule` holds here too.
- The first task: key `mvp-docs`, title «Утверждённые документы MVP», stage 1, no `depends_on`. `what`: carry `docs/mvp/` from the commit `<SHA>` of the branch `mvp/spec` on `origin` into `<base>` as it is (`git rm -rq --ignore-unmatch docs/mvp && git checkout <SHA> -- docs/mvp`: a file of an earlier `docs/mvp/` the approved version lacks goes too), change nothing in it and nothing outside it. `acceptance`: `git diff --exit-code <SHA> HEAD -- docs/mvp` prints nothing; the branch changes no file outside `docs/mvp/`. `<SHA>` is the commit of `W` the review of the plan saw — set it after every commit.
- Every other task depends on `mvp-docs`.
- The last task: key `acceptance-tests`, title «Приёмочные тесты MVP», in the last stage, `depends_on` every other key. `what`: one e2e test per criterion of the ТЗ (`К<n>.<m>`), the criterion's number in the test's name. `acceptance`: a test for every criterion, all of them green in the full `<tests.full>`.
- `title`: the name of the MVP (the title of `tz.md`); `acceptance`: the MVP's criteria — the functions and criteria of the ТЗ in short; `owner_only`: the items of «Только владелец»; `limits`: only when the owner decided numbers, otherwise the defaults (3 in progress, 20 a day, the plan × 1,5 in all).

Codex reviews the plan as in step 4, the folder (the ТЗ, the design in `maket/`) and the plan file as the document that goes with it: `"$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp" "$R/plan.json" --changed … --output …`; the first plan review's `--changed` says that `plan.md` and the plan file are new and the ТЗ and the design were approved by the owner. The plan has no «утверждаю» of its own: the answer to the launch question approves it.

## 7. The launch question

Before the question, what a launch with the autopilot needs beyond the queue: the stand of the acceptance and the driver's automation (`docs/autopilot.md` of the kit, «Стенд» and «Автоматизация драйвера»). The summary of the question names both; «В обычную очередь» needs neither.

### The stand of the acceptance

`"$Q" config autopilot.app`: not `null` — the owner's key: its `url` goes into the summary, nothing more. `null` — pick a stand for the project's stack and check it as the driver will run it at the acceptance:

- Read how the project runs — its README, `orca.yaml` (`setup`), Makefile, compose files, `.env.example`, package files — and write `$R/stand.json`: the key `autopilot.app` of the kit's README («Настройки проекта»), `{"setup": …, "up": …, "url": …, "down": …}`, `setup` optional, `<main>` in a command the main checkout.
  - `setup` prepares a new worktree at `origin/<base>` as `setup` of `orca.yaml` does — dependencies, its own `.env` —, gives the stand a fixed port of its own — never the port of the owner's stack or of another checkout of the project — and its own database, and builds the front-end assets: no dev server on a port of its own;
  - `setup` leaves no file of another user in the worktree: a command that writes into the worktree as another user — such as a front-end build in a container that runs as root — never goes into `setup`, and the front-end build goes into `setup` only when it runs as the queue's user. After `setup` the driver runs the project's full tests in that worktree as the queue's user, and the worktree of the acceptance is removed later without root: a file of another owner makes the tests fail (`EACCES`) and keeps the worktree from being removed. The check below does not catch it: it runs no tests, and the stand's `down` may take such files away before the worktree is removed;
  - `up` makes the data ready first — migrations, seed — and only then starts the app: the acceptance starts Codex as soon as the address answers. It may return at once (`docker compose up -d --wait`) or stay in the foreground (a dev server);
  - `url`: `http://127.0.0.1:<port>` or `http://localhost:<port>`, the address the app itself names (`APP_URL`);
  - `down` takes everything of the stand away — its processes, containers, volumes, images, databases —, also when the names of the worktree's compose project are its own;
  - what the stand writes into the worktree is ignored by git: an acceptance during which the checkout changed does not count.
- Check it, in a Bash call run in the background (`run_in_background: true`: it lasts as long as the project's setup), and read its output when it ends:
  ```bash
  M="<main checkout>"; Q="$HOME/.local/bin/agent-queue"; R="<cache>/mvp-start"
  cd "$M" && "$Q" autopilot stand check "$R/stand.json"
  ```
  It runs the stand as the driver does: nothing may answer at `url` before, nor after `setup`; a worktree of the check at a freshly fetched `origin/<base>`, `setup`, `up`, the address answers, `down`, the address silent, the worktree removed.
  - Exit 0, `{"passed": true, "url", "sha", "answered_after"}`: the stand works — its commands, its `url` and the check (on `origin/<base>` at `sha`, answered after `answered_after` s, stopped) go into the summary.
  - Exit 4, `{"passed": false, "step", "reason"}`, the last lines of the stand's output on stderr: fix the stand by the reason — another port for `port`, the step that is missing or fails for `setup`, `up` and `answer`, a `down` that takes everything away for `down`, `stop` and `remove` — and check it again, three times at most. Still failing, or exit 1 (an error, its reason on stderr): the summary says why there is no stand, and «Да» launches without it, as before — the driver blocks the «MVP» issue at the acceptance until the owner adds the key.
  - There is no app yet: the check proves the stack only; the data Codex logs in with at the acceptance (demo accounts of the roles) comes from the seed of the MVP's own tasks, which `up` runs.

### The driver's automation

`"$Q" autopilot automation --check` — «<project>: автопилот» in Orca, read as `agent-queue doctor` reads it:

- Exit 0, `state` `enabled`: nothing to add; `problems` not empty — name the settings that differ from the template.
- Exit 4, `state` `missing` (a project connected before `agent-queue init` created it): the summary says that «Да» creates it — item 4 below runs `agent-queue init`.
- Exit 4, `state` `disabled`: the owner turned it off, and only the owner turns it on — in Orca's automations, or `"$O" automations edit <id> --enabled --json` on the owner's word; the summary says so: while it is off, «Да» launches nothing.
- Exit 1: Orca could not be read — the summary names the reason; item 4 checks it again.

### The question

First show the plan: the showing of step 4 with `<file>` `plan.md`, a Markdown artifact; the links of the ТЗ and the design stay as the owner has them. Then AskUserQuestion «Запустить MVP без остановки?», the summary in the question itself: the number of tasks and stages (the first «Утверждённые документы MVP», the last «Приёмочные тесты MVP»); the limits; when the autopilot calls the owner — the items of «Только владелец» and which tasks wait for them, the acceptance at the end, and what else `docs/autopilot.md` names for this version; the stand of the acceptance — its commands, `url` and the check, the owner's key, or why there is none — and the driver's automation, as above. The options:

- «Да» — the plan with the autopilot;
- «В обычную очередь» — the same plan without it: the tasks' questions go to the owner as in any queue;
- «Правки» — back to step 6;
- «Нет» — nothing is enqueued.

«Да» and «В обычную очередь»:

1. The answer verbatim into `decisions.md`, commit; `git -C "$W" status --porcelain` is empty. That commit adds only the owner's answer to what the plan review saw: set `<SHA>` of `mvp-docs` in the plan file to `git -C "$W" rev-parse HEAD`.
2. Take the links down: after the answer to the launch question and before the worktree goes. Orca finds an artifact by the path of its file, so every path of a showing is taken down, whatever was published; a file Orca has no record of counts as not published only when no share of it was started — its mark (step 4) is not there, and `$R/sharing` can be read. In one Bash call:
   ```bash
   W="<cache>/mvp-spec"; R="<cache>/mvp-start"; O="${ORCA_CLI_COMMAND:-orca-ide}"; S="$R/sharing"; open=0 unsure=0 error=0
   # No mark proves that no share was started only when S can be searched, or is missing from a searchable R.
   if [ -d "$R" ] && [ -x "$R" ] && { [ ! -e "$S" ] || { [ -d "$S" ] && [ -x "$S" ]; }; }; then known=1; else known=0; fi
   for F in tz.md maket/index.html plan.md; do
       P="docs/mvp/$F"; K="$S/${F//\//_}"
       if out="$("$O" artifacts unshare "$W/$P" --json 2>&1)"; then
           echo "taken down: $P"
           rm -f -- "$K" || { echo "ERROR: $K not removed"; error=1; }
       elif ! grep -qF 'has not been shared from the active Orca profile' <<<"$out"; then
           printf '%s\nSTILL PUBLIC: %s\n' "$out" "$P"; open=1
       elif [ -e "$K" ]; then
           echo "UNCONFIRMED: $P — a share of it was started and Orca has no record of it: its link may be public"; unsure=1
       elif [ "$known" = 1 ]; then echo "not published: $P"
       else echo "UNCONFIRMED: $P — Orca has no record of it, and $S cannot be read to tell if a share of it was started"; unsure=1
       fi
   done
   if [ "$open" = 1 ]; then exit 2; elif [ "$unsure" = 1 ]; then exit 3; fi
   exit "$error"
   ```
   Several outcomes at once: the exit is the first of 2, 3 and 1 that applies — act on every line. Whatever it reports, go on with item 3: what is left, the owner deletes in Orca's artifacts panel; the files stay in `docs/mvp/` either way.
   - Exit 0: none of the start's links is open: each file `taken down:`, or `not published:` — Orca has no record of it, and no share of it was started.
   - Exit 2, `STILL PUBLIC:` under Orca's error: tell the owner which links are still open — they can delete them in Orca's artifacts panel; so too a link the owner saw for a file shared from another Orca profile.
   - Exit 3, `UNCONFIRMED:` — Orca has no record of that file, but a share of it was started and cut off between the public link and Orca's record of it (or the marks cannot be read): its link may be public. Tell the owner to look for the file in Orca's artifacts panel — it lists every artifact of their Orca account, under the file's name — and delete it there. The mark stays until the owner says it is gone, or was never there: then `rm -f -- "$R/sharing/<mark>"`, `<mark>` the file's path under `docs/mvp/` with `_` for `/`. A later showing of that file — the start continued or begun again — finishes the share cut off, and the next take-down takes its link down.
   - Exit 1, `ERROR:` — a link taken down, but its mark not removed: tell the owner; a later take-down names that file unconfirmed until the mark goes.
3. `git -C "$W" push origin mvp/spec`, never forced. Refused (the branch on `origin` has other commits): stop and tell the owner.
4. «Да» only — the driver: in `$M`, `"$Q" init` (it creates only what is missing — the driver's automation among them —, never enables an automation the owner disabled and commits nothing; its other lines are no business of the launch), then `"$Q" autopilot automation --check`:
   - Exit 0: item 5. `problems` not empty: tell the owner the settings that differ from the template; the driver runs all the same.
   - Exit 4 or 1: nothing is enqueued — the autopilot is not launched without its driver. Tell the owner what is wrong — `missing`: `init` did not create it — its output says why (its line about «<project>: автопилот», or its error); `disabled`: only the owner turns it on, `init` never does (above); exit 1: Orca's error — and keep `W`: the start continues from here (step 2). Once the owner has fixed it, run this item again. When the owner answers «В обычную очередь» instead: that answer verbatim into `decisions.md`, commit and `<SHA>` as in item 1, the push of item 3, then item 6 without `--autopilot`.
5. «Да» only, when the stand check passed (exit 0 above) and the config has no `autopilot.app`: in `$M`, `"$Q" autopilot stand save "$R/stand.json"` — under the merge lock it writes that stand as `autopilot.app` into `.agent-queue/config.json` of the main checkout, commits the config alone and pushes it to `<base>`; only the stand of the last check, and only when it passed; only from a main checkout on `<base>`, clean and at `origin/<base>`.
   - Exit 0: written, committed and pushed (`commit`).
   - Exit 2: an agent of the queue holds the merge lock — run it again in a minute.
   - Exit 4 (refused, nothing written; the reason on stderr) or 1 (an error: the change undone — or, said first, the reset failed too and the main checkout needs the owner): tell the owner and give the key as text to add by hand — `"autopilot": {"app": …}` with the content of `$R/stand.json`. The launch goes on either way: without the key the driver blocks the «MVP» issue at the acceptance until the owner adds it.
6. In `$M`: `"$Q" enqueue-plan --autopilot "$R/plan.json"` for «Да», `"$Q" enqueue-plan "$R/plan.json"` for «В обычную очередь».
   - Exit 0: the JSON names the «MVP» issue (`mvp`) and the tasks — give the owner `https://github.com/<repo>/issues/<mvp>` and the number of tasks created.
   - Exit 4: refused, nothing created (`REFUSED: …` on stderr): fix the plan file and `plan.md` together, commit, review the change (step 6), push, show the plan again (step 4: its link was taken down, so it is shared anew), and ask the launch question again.
   - Exit 1: run the same command once more — it delivers only what is missing and creates nothing twice. Failing again: tell the owner the error and the command; keep `W` — the start continues from here (step 2).
7. `git -C "$M" worktree remove "$W"`. The branch `mvp/spec` stays: the first task carries `docs/mvp/` from it. `R` stays as the record of the reviews.

«Нет»: nothing is enqueued or pushed. The answer into `decisions.md`, commit, the links taken down (item 2), then `git -C "$M" worktree remove "$W"`; the branch `mvp/spec` keeps every round. Tell the owner: `/agent-queue-start` continues from it (the showings are shared anew), `git branch -D mvp/spec` drops it.

After the launch the agents of the tasks and the acceptance read `docs/mvp/` from their worktrees, once `mvp-docs` is merged. A change of the ТЗ after the start is a task of the same MVP (`agent-queue enqueue-plan --mvp <E>`), never a new start.

## 8. The line for task-rules.md

After a launch, offer the line for `.agent-queue/task-rules.md` as text:

```
- MVP: ТЗ — docs/mvp/tz.md, план — docs/mvp/plan.md, макет — docs/mvp/maket/, решения владельца — docs/mvp/decisions.md. Задача со строкой «MVP: #<E>» читает их перед работой.
```

AskUserQuestion: «Записать эту строку в .agent-queue/task-rules.md?» — «Да: записать, закоммитить и запушить в <base>» or «Нет: добавлю сам». Only on «Да», in one Bash call, under the merge lock, so that no agent of the queue updates the main checkout meanwhile. Every read of the checkout is checked on its own exit code before anything is compared: a failing git is an error, never a clean checkout or a matching commit, and nothing is written after it.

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
- No `status=` line: `merge-lock acquire` did not take the lock — exit 2, an agent of the queue is merging: run the block again in a minute; exit 1, an error: tell the owner and give the line.

Every other file of `.agent-queue/` stays the owner's.

## At the end

Tell the owner what is where: the «MVP» issue (or that nothing was enqueued), the branch `mvp/spec` and whether it is pushed, the design in `docs/mvp/maket/index.html`, the Orca links taken down (or which are still open or unconfirmed, to check and delete in Orca's artifacts panel), `R` with the reviews, the stand of the acceptance (written into the config, the key given as text, or why there is none) and the driver's automation (created, or what keeps the autopilot from starting), what is left to the owner (the items of «Только владелец», the key `autopilot.app` and the line of step 8 when they were not written).
