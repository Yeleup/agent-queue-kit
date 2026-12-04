---
name: agent-queue-start
description: "MVP start of a new project of the agent queue (agent-queue-kit), in Orca: starts from the owner's own story of the product, shows 2–3 clickable variants of the main scenario (a page docs/mvp/maket/index.html) as an Orca artifact without review, then the chosen one with a short plan for «Макет и план: утверждаю»; then writes the specification (ТЗ) and the detailed plan for the agents — files in docs/mvp/ on the branch mvp/spec in its worktree —, has Codex check them against the approved mock-up and short plan (2 rounds at most), and after «да» to the launch question puts the plan into the queue with `agent-queue enqueue-plan`, with the autopilot or without. Use when the owner runs /agent-queue-start or asks to start a project's MVP or launch it without stops — in a Claude session in Orca, in the main checkout of a project with .agent-queue/config.json. Not for the agents of queue tasks, not for a project with an open «MVP» issue, and not for changes to an MVP already started (those are tasks of that MVP)."
---

# Agent queue: start of an MVP

The owner prepares a new project (stack, `agent-queue init` — it creates the Orca automations of the queue and enables the watchdog —, the test recorder) and runs `/agent-queue-start` in a Claude session in Orca; what a launch with the autopilot needs beyond that — the stand of the acceptance (`autopilot.app` of the config) and the driver's automation — the skill sees to itself at the launch question (step 7). This skill starts from the owner's own story of the product, not from questions with answers the session proposes — the direction is the owner's —, and shows the owner pictures, not long texts: first 2–3 clickable variants of the main scenario, then the variant the owner chose, with a short plan. Once the owner approves both («Макет и план: утверждаю»), it writes the specification (ТЗ) and the detailed plan of the MVP for the agents — files in `docs/mvp/` that Claude and Codex both read; the owner is not asked to approve them —, has Codex check them against the approved mock-up and short plan, and ends with one question: launch the MVP without stops? Every showing is an Orca artifact — a public link to a committed file, shown without a Codex review and taken down after the launch question. The owner is needed to prepare the project, to tell the story, to choose a variant, to approve the mock-up and the short plan («Макет и план: утверждаю»), to say «да» to the launch question, and to accept the MVP at the end.

How the whole autopilot works, the plan file and the «MVP» issue: `docs/autopilot.md` of the kit (path below).

## Rules

- **Nothing goes into the queue and no application code is written before the owner's «Да» or «В обычную очередь» to the launch question (step 7).** Until then the skill only asks, writes the files of `docs/mvp/` in its own worktree, commits them there, shows the mock-up and the short plan to the owner as Orca artifacts, has Codex review the ТЗ and the plan and, for the launch question, checks a stand of the acceptance in a worktree of the check (step 7). No `enqueue`, `enqueue-plan` or issue, no push.
- **The main checkout stays clean.** Every file is written in the skill's worktree `W` on the branch `mvp/spec`, outside the main checkout; in `W` only `docs/mvp/` changes. `docs/mvp/` reaches the base branch only through the first task of the plan (a queue task), never through a commit or push to the base branch. The exceptions are the stand's key of step 7 and the line of step 8, each on the owner's explicit «Да» or «да».
- **`.agent-queue/` is the owner's**: the skill reads `task-rules.md` and writes it only in step 8, on the owner's «да» in this conversation; of `config.json` it writes only the key `autopilot.app` — the stand its check passed, none the owner wrote — in step 7, item 5, after the owner's «Да» to the launch question.
- **No production data.** `docs/mvp/` goes to GitHub and into every task of the MVP, and every showing is a public link: `data_rule` of the config holds for it as for any issue — real names, phone numbers, message texts, ids, tokens and keys never go in; examples use invented names and numbers. When the owner pastes real data, describe the case in general terms.
- **Screenshots are a sample.** The owner may send screenshots of a product with a similar solution (step 2): the session looks at them and draws the mock-up anew. A screenshot itself goes neither into a page that is shown nor into `docs/mvp/`, and its data are never copied.
- **The links stay out of the repository.** An Orca artifact link opens the document for anyone who has it: the skill gives it to the owner in the chat, never writes it into `docs/mvp/`, an issue or a commit, and takes it down after the launch question (step 7). Only a committed version is published, byte for byte (the showing, step 3).
- **The owner's words verbatim.** Every answer, comment and decision of the owner — the story first — goes into `docs/mvp/decisions.md` as written, with the date and the question it answers; documents never put words in the owner's mouth. When the owner answers an advice of the session — in the questions or in the conversation before them —, that question is the advice with its substance: what exactly it proposed and what it promised (for a package: which screens, panels, tables and forms it gives), never shortened to its name.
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

- Exit 0, `Orca: ok`: go on; the list itself is not needed, so it is not printed. The publish setting is not checked here: `list` is never gated by it, and no command checks it without publishing — the first showing meets its refusal (step 3).
- Exit 1, `Orca FAILED` under Orca's answer: naming `sharing_unavailable_on_host` — a headless Orca server, with no Orca account to publish from: tell the owner to run `/agent-queue-start` from the Orca desktop app, and stop. Anything else (no such command, Orca not running, no Orca account signed in): show the owner the error, tell them that the start runs in the Orca desktop app signed in to their Orca account, and stop.

1. `"$Q" doctor`. Exit 0: go on. Exit 4: show the owner the lines with «!!» — the project is not ready (README of the kit, «Установка»; the steps `agent-queue init` printed) — and stop. Any other exit: an error, stop.
2. `gh issue list --repo <repo> --label agent:mvp --state open --json number,title,url`. An issue there: the MVP has started already — tell the owner its link and stop: changes to it are tasks of that MVP (`agent-queue enqueue-plan --mvp <E>`, `docs/autopilot.md`), not a new start. A failing `gh` is an error, never «no MVP»: stop.
3. The kit: `K="$("$Q" version | cut -d' ' -f2-)"` — its `templates/mvp/` (the templates of `decisions.md`, `short-plan.md`, `tz.md`, `plan.md`) and `docs/autopilot.md` (read the sections the plan file, the «MVP» issue and what the autopilot does in this version: a section marked «Заполнит задача N» is not there yet).
4. `git -C "$M" fetch -q origin <base>`, then `git -C "$M" ls-tree -d origin/<base> docs/mvp`: the base branch already has `docs/mvp/` (the documents of an earlier MVP) → AskUserQuestion: start from them (the worktree of step 2 starts from `origin/<base>` and has them; the story and the questions cover only what they leave open) or stop. They are a source of the variants of step 3, as the materials of item 5: the mock-up of step 3 replaces their `maket/`, and the short plan, the ТЗ and the plan of steps 4 and 5 replace theirs.
5. Read `$M/.agent-queue/task-rules.md`. When it links documents of a specification or a mock-up — a Claude document (`claude.ai/…`), a Google document, a Figma file, a file named as a ТЗ or a mock-up — AskUserQuestion: «Перенести их в docs/mvp/ и продолжить» or «Начать новые». Moving them: read each (a Claude document with its docs tools, a file as it is; what the session cannot open, the owner exports to a file) and write «Перенесено из <ссылка>» into `decisions.md` once the worktree is there (step 2). What they say of the product and their screens are the source of the variants of the mock-up (step 3) — a Figma file or another mock-up is drawn on the page again, never kept as it is — and later of the ТЗ (step 5), as far as the approved mock-up goes. Then ask only what they leave open. `task-rules.md` itself stays as it is (step 8 offers the new line).

## 2. The worktree and the owner's story

```bash
W="<cache>/mvp-spec"; R="<cache>/mvp-start"
```

`W` is the skill's worktree on the branch `mvp/spec`, `R` its directory for the review inputs, the reports, the plan file and `sharing/` — the marks of the shares the skill started (step 3); both outside every checkout. Which files are published, Orca itself records, by their paths. `<cache>` inside `$M` (a `cache_dir` pointing into the repository): tell the owner and stop.

- `git -C "$M" worktree list --porcelain` names `W`, or the branch `mvp/spec` exists (`git -C "$M" rev-parse -q --verify refs/heads/mvp/spec`, or `origin/mvp/spec` after `git -C "$M" fetch -q origin`): an earlier start was interrupted. Read `decisions.md` and `git -C "$M" log --oneline origin/<base>..mvp/spec` (`origin/mvp/spec` when only it is left), tell the owner where it stopped, and AskUserQuestion: continue from it, or start again. Again: first take down the links of the earlier start (the block of step 7, item 2 — it needs the paths and `R` only, so it works without `W` too; what it reports, the owner hears before anything is removed), then `git -C "$M" worktree remove --force "$W"` and `git -C "$M" branch -D mvp/spec` — all only after the owner chose it, since they drop that work; a pushed `origin/mvp/spec` is the owner's to delete. Continue: `git -C "$M" worktree add "$W" mvp/spec` when there is no worktree yet, and go on from the step where it stopped; a file shown before is shown again at the link the owner already has (the showing block updates what Orca has a record of). A start an earlier version of this skill began — with a ТЗ or a board the owner approved before the mock-up — goes on with this order: its ТЗ and board are the materials of step 1, the variants of step 3 come next.
- New: `git -C "$M" worktree add --no-track -b mvp/spec "$W" origin/<base>` (no upstream: a bare `git push` must never reach `<base>`), `mkdir -p "$W/docs/mvp" "$R"`, `cp -n "$K/templates/mvp/decisions.md" "$W/docs/mvp/"` (`-n`: a document already there stays). The mock-up comes in step 3, the short plan in step 4, the ТЗ and the plan in step 5.
- Every version ends with a commit in `W` — `git -C "$W" add docs/mvp && git -C "$W" commit -q -m "<по-русски: что изменилось — показ N или ревью m, раунд k>"` — so the owner is shown, and the review sees, a commit. Nothing is pushed before step 7.

**The owner's story** comes first, before any mock-up: one plain message in the chat — no AskUserQuestion, no answers of the session to pick from. Ask the owner to tell in their own words how they use the product — «открыл → вижу → нажал → получил», step by step, for each kind of user —, which sites or apps are like it, and, if they like, to send screenshots of a product with a similar solution (a sample only: Rules). Then ask back only what is unclear in the story — shortly, in the chat, in the owner's terms; never questions with answers the session invents, which would set the direction instead of the owner. No blocks of questions with the session's answers come before the mock-up.

What the owner alone gives beyond the story — accounts, keys, payment, domain, accesses of external services, each with what of the MVP needs it — and what the plan needs and the story leaves unclear, the session asks shortly, only what is missing: when it meets the gap, at the latest with the short plan (step 4).

The story, every answer and every remark of the owner: verbatim, with the date and the question, into «Решения владельца» of `decisions.md` — a screenshot as the owner's words about it, never the picture —; commit.

**The interface technology.** Before the variants of step 3 read the project's package files — `composer.json`, `package.json` and the other manifests of its package managers — and its README, looking for an installed UI framework or admin-panel package: one that brings ready screens, panels, tables or forms of its own look (an admin panel such as Filament, Nova or react-admin; a component kit such as Vuetify or MUI). Check every candidate by the dependencies and the code before asking anything: it counts only as a dependency of the application itself, not only of a build tool, the tests or an internal preview page. Only a package that passes this check makes the session ask — after the story, before the mock-up, in an AskUserQuestion call of its own, as the start always did — what the screens of the MVP are built on. The options come from those packages and say what each gives and how the mock-up looks, for example «Экраны на <пакет>: <что он даёт — панель, таблицы, формы, вход>; макет — в его стандартном виде» and «Свои страницы проекта (<шаблоны или фреймворк страниц из файлов пакетов>); макет — свой вид». A question takes 2–4 answers: up to three such packages — an option for each and one for the project's own pages; more — the question names them all in its text, its options are three of them and the project's own pages, and the owner picks any other named one under «Other». An answer of the owner's own under «Other» — for example the package's tables and forms with the project's own navigation — is kept as it is. The answer, verbatim in `decisions.md` as every answer, fixes the technology of the mock-up (step 3), the ТЗ and the plan (step 5). A project without such a package gets no such question: the stack is the project's, as before.

In a project with such a package (checked as above), a fork of the interface technology the session notices later — while drawing the mock-up or writing the ТЗ or the plan: whether a stock panel or screen of the installed package stays, which of its parts the screens use — is the owner's as well: ask it (AskUserQuestion), its answer verbatim into `decisions.md` and into the documents as above. Never settle it yourself, and never leave it to the implementer of a task. Any other gap, in any project, goes to the owner as a short question: never a guess.

## 3. The variants of the mock-up

From the story, the answers and the materials of step 1 (the screenshots as a sample): 2–3 variants of the main scenario, noticeably different in the scenario — the order of its steps, what the user does on which screen — and in the look, on one page `docs/mvp/maket/index.html`, the only file of `maket/`. The page is what the owner is shown (an Orca HTML artifact) and chooses from; after the choice it holds only the chosen variant — the mock-up the owner approves (step 4) and the ТЗ, the plan, the agents of its tasks and the acceptance of the MVP read.

- `maket/` holds `index.html` only: the files of an earlier mock-up there go first (`git -C "$W" rm -rq --ignore-unmatch -- docs/mvp/maket`).
- Each variant: its 3–5 main screens — those of the main scenario —, each at the phone width 390 and at the desktop width 1440, labelled with the variant, the title of the screen and the width; at the top of the variant one line on how it differs from the others.
- The transitions between the screens clickable: a control leads to its target screen (a link to the frame's anchor), so that the owner goes through the main scenario in each variant.
- Self-contained: CSS, scripts and pictures inside the page (drawings as inline SVG or CSS, no embedded photos) — Orca publishes the one file, and a relative link of it loads nothing. Anything external only over https from the font and CDN hosts of the design (fonts.googleapis.com, fonts.gstatic.com, cdnjs.cloudflare.com, cdn.jsdelivr.net, unpkg.com, cdn.tailwindcss.com, code.jquery.com), never another host: the review's browser lets the page load anything, so this list is the page's own rule, and a frame that does not load is a finding.
- No frames of errors, empty screens, loading and the other rare states: they go into the ТЗ as text for the agents (step 5).
- Each screen as the interface technology of step 2 decides it: the look the owner chose wherever the owner chose one — for the parts the package builds too, such as a setting of its menu —, and what the owner left to an installed UI framework or admin-panel package in its stock look, as the package shows it out of the box, so that the mock-up shows what the package gives; the variants then differ in the scenario and in what the package leaves open. Without that answer (no such package), a look of their own, as before.
- The texts in the interface languages of the story, invented data (`data_rule`: the link is public).
- The page reads at both widths, 1440 and 390: on a narrow window a frame wider than the window scrolls in its own box or is scaled to fit, never cut off.

An MVP without screens (an API, a bot): each variant shows the course of the main scenario as its requests and answers or messages, a frame per step. The materials moved in step 1 (documents, a Figma file, a mock-up) and an earlier `docs/mvp/` are the source of the variants: their screens are drawn on the page again, never kept as they are.

Commit, and show the page — the block below with `<file>` `maket/index.html` and `<commit>` that commit; no Codex review comes before it. With the link, in the chat: one line per variant, how it differs. Then AskUserQuestion «Какой вариант берём?» — an option per variant, by its name on the page with how it differs, and «Взять из разных», when the owner wants parts of several (what from which: under «Other» or in the chat). The answer verbatim into `decisions.md`, with the date, the question — the variants with their substance — and the commit shown.

Then the page keeps one variant: the chosen one, or the one made of the parts the owner named — the others go. Commit, and show it by the block: an update, the same link. Every remark of the owner on it: verbatim into `decisions.md`, an edit of that one variant, a commit, the block again — a new version at the same link, without review. Then step 4.

### The showing: an Orca artifact

The owner is shown the file itself, published by Orca: `maket/index.html` as an HTML artifact, `short-plan.md` as a Markdown artifact. No Codex review comes before a showing; what goes out is a commit of `W`, byte for byte, with no edit between that commit and the publishing: the owner's answer refers to that commit. Orca records a shared file by its path: a showing updates the artifact Orca has a record of, and shares the file only when Orca has none — so the link stays the same. A share makes the public artifact first and records the path after it: one cut off in between leaves a public link Orca has no record of — the next share of the path finishes it, at the same link with no second artifact, but `unshare` does not see it. So before a share the block marks it as started (`$R/sharing/<file>`, the write checked), and the take-down (step 7) counts a marked file without Orca's record as unconfirmed, never as not published. In one Bash call, `<file>` the file under `docs/mvp/` — `maket/index.html` or `short-plan.md` — and `<commit>` the SHA of the commit of the version shown, as noted right after that commit (`git -C "$W" rev-parse HEAD`), never `HEAD`:

```bash
W="<cache>/mvp-spec"; R="<cache>/mvp-start"; O="${ORCA_CLI_COMMAND:-orca-ide}"; F="<file>"; C="<commit>"
P="docs/mvp/$F"; K="$R/sharing/${F//\//_}"
# committed: 0 — what goes out is the commit C of the version shown: HEAD is C, docs/mvp/ holds nothing beside it
# (untracked and ignored files too, whatever the git settings), and P is a regular file of C whose bytes on disk are
# its blob's as they are — no clean filter or line-end conversion of .gitattributes between them, as Orca reads the
# file itself; 4 — it is not; 1 — git failed.
committed() {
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
committed; r=$?
if [ "$r" = 1 ]; then echo "ERROR: git failed in $W: nothing published"; exit 1; fi
if [ "$r" != 0 ]; then echo "NOT COMMITTED: $P is not the file of $C, the commit to show: nothing published"; exit 4; fi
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
- Exit 4, `NOT COMMITTED:` — nothing goes out but the commit noted: `HEAD` is not `<commit>`; or `docs/mvp/` holds a file beside the commit (`git -C "$W" status --porcelain --untracked-files=all --ignored -- docs/mvp` names it: untracked, changed, or one the project's `.gitignore` drops — such a file goes in with `git -C "$W" add -f`); or the file is not a regular file of the commit with the very bytes on disk — an edit after the commit, also one a filter or a line-end conversion of the project's `.gitattributes` hides from git (`git -C "$W" cat-file blob <commit>:docs/mvp/<file> | cmp - "$W/docs/mvp/<file>"` names the first difference). Commit the change, then run the block with that commit. A project that converts the files of `docs/mvp/` on every checkout, so that the bytes on disk are never the commit's: tell the owner — the showing cannot publish the committed bytes there.
- Exit 2, `FAILED:` — Orca's error above it names the reason:
  - `artifact_sharing_disabled`: publishing is off in this Orca, and only the owner turns it on — tell them to enable Settings → Artifacts → «Allow publishing public artifact links» and wait for their word; then run the block once more. Never retry it in a loop.
  - `sharing_unavailable_on_host`: a headless Orca server — tell the owner to run the start from the Orca desktop app, and stop; it continues from here (step 2).
  - the file is too large for the CLI (the error names an upload page in the browser): make the page smaller — drawings as inline SVG or CSS, no embedded photos —, commit, and publish that commit. Never upload it past the CLI: Orca keeps the record of what its `share` published only.
  - an update that finds the artifact gone (the owner deleted it in Orca's artifacts panel): `"$O" artifacts unshare "$W/docs/mvp/<file>" --json` drops Orca's stale record of the path; then run the block again — it shares the file anew.
  - a share cut off (Orca stopped or the connection broke during it): its mark stays; run the block once more — Orca's next share of the path finishes the one cut off, at the same link with no second artifact. Failing again: tell the owner the error, and stop; until a share of the file is finished, the take-down names it unconfirmed.
  - anything else: tell the owner the error, and stop.
- Exit 1, `ERROR:` — git failed, or the mark could not be written: nothing published; tell the owner the error, and stop.

With the link, in the chat: what this version shows — for a later version, the list of its changes. The link never goes into `docs/mvp/`: an interrupted start shows the same files again by `update` (step 2).

The owner answers in the chat: an Orca artifact takes no comments from here. Every remark: verbatim into `decisions.md`, an edit of the file, a commit, the artifact updated by the block — no review.

## 4. The mock-up and the short plan: «Макет и план: утверждаю»

With the chosen mock-up, the short plan: `docs/mvp/short-plan.md` from the template (`cp -n "$K/templates/mvp/short-plan.md" "$W/docs/mvp/"`), short and in plain words — the tasks of the MVP, a line each; the first scenario: the main scenario that works end to end first, and its tasks; what the owner will see after it, by the screens of the mock-up; what is needed from the owner (the items of «Только владелец», step 2). No task, screen or scenario the mock-up lacks. Before it, ask shortly what is still missing for the plan (step 2).

Commit, and show it — the block of step 3 with `<file>` `short-plan.md` and that commit; no Codex review. The mock-up's link stays as the owner has it. Then AskUserQuestion «Макет и план: утверждаю?» — «Утверждаю» or «Есть правки». Remarks: verbatim into `decisions.md`, an edit of the mock-up or the short plan, a commit, the block again for each changed file (the list of the changes in the chat), and the question again. «Утверждаю»: the answer verbatim, with the date, the question and the commit shown, into `decisions.md`, commit, step 5.

A later change of what the owner sees — on the mock-up or in the short plan —, by a fix of the review (step 6) or by the owner's «Правки» to the launch question (step 7), needs «Макет и план: утверждаю» again before the launch question: show the new version with the list of its changes (the block, the same links) and ask again.

## 5. The ТЗ and the plan, for the agents

Only after «Макет и план: утверждаю». The ТЗ and the detailed plan are for the agents of the tasks and for the acceptance, not for the owner: the owner is not asked to approve them, and they are not shown. They follow the approved mock-up and short plan: neither adds a screen or a scenario the mock-up lacks.

### The specification

`docs/mvp/tz.md` from the template (`cp -n "$K/templates/mvp/tz.md" "$W/docs/mvp/"`), every section filled from the story, the answers, the approved mock-up and the short plan:

- goal and problem, users and roles, the main scenarios — those of the mock-up —, data, integrations, platforms, languages and deadlines; the interface technology, when step 2 asked about it — the owner's answer — in «Платформы, языки и сроки» of `tz.md`;
- «Экраны» — every screen of the mock-up, under its title on the page: what is on it and its transitions, and in words the states the mock-up does not draw — errors, empty, loading and the other rare ones — for the agents to build. A screen the mock-up lacks is no screen of the MVP. An MVP without screens: its scenarios with their requests and answers or messages, as the mock-up shows them;
- «Функции и критерии приёмки»: each function `Ф<n>` with its screens (their titles in «Экраны») and its criteria `К<n>.<m>`, each a check an automated test makes — «Тест: <действие> → <результат>» —, only of the main scenarios of the mock-up. The rare cases — failures of external APIs, request limits, retention periods — are no criteria of acceptance and need no scenario of the stand: how the app handles them, the function says in words, for the agents. The task «Приёмочные тесты MVP» writes one e2e test per criterion, so a criterion no test can check is no criterion: rewrite it;
- «Решения владельца» — the owner's decisions verbatim; «Вне MVP»; «Только владелец» — each item with the function that waits for it.

No design of the code beyond what the owner decided: the stack is the project's (its README and package files). What the screens are built on is the owner's answer of step 2 when there was one, never the session's choice and never left open.

### The plan

Two files with the same tasks: the plan file `$R/plan.json` for `enqueue-plan` (the format: `docs/autopilot.md` of the kit, «Файл плана»; never in the repository) and `docs/mvp/plan.md` from the template (`cp -n "$K/templates/mvp/plan.md" "$W/docs/mvp/"`), every task with all its fields as in the plan file. Change them together, always. The tasks are those of the short plan, in detail — one bigger than a PR split —, with the first and the last below.

- A task is one PR that one agent does in one go, checked by its full tests and its self-check against its `acceptance`: split anything bigger.
- `what` holds everything the task needs from the ТЗ and the mock-up — screens, fields, rules, texts, errors — not «см. ТЗ»; it names the functions (`Ф<n>`) and the screens as frames of the mock-up: `maket/index.html` and the title of the frame. `acceptance`: the checks, «Тест: …» each — of the main scenarios of the mock-up, as the criteria of the ТЗ. `packages`: the packages the task installs, by the project's package managers. `depends_on`, `stage`.
- The interface technology, when the ТЗ names it (step 2): the `what` of every task with screens names it as the owner decided — what its screens and their parts are built on, and what of the installed package stays or goes when the owner said so —, never leaves it to the implementer; «Сводка» of `plan.md` names it too. A fork of it the owner has not decided is asked first (step 2), never written into the plan as the session's own choice.
- The texts have no line «Зависит от #N» or «MVP: #N» and nothing has `<!-- agent-queue:`: the command writes them and refuses a plan with them. `data_rule` holds here too.
- The first task: key `mvp-docs`, title «Утверждённые документы MVP», stage 1, no `depends_on`. `what`: carry `docs/mvp/` from the commit `<SHA>` of the branch `mvp/spec` on `origin` into `<base>` as it is (`git rm -rq --ignore-unmatch docs/mvp && git checkout <SHA> -- docs/mvp`: a file of an earlier `docs/mvp/` the approved version lacks goes too), change nothing in it and nothing outside it. `acceptance`: `git diff --exit-code <SHA> HEAD -- docs/mvp` prints nothing; the branch changes no file outside `docs/mvp/`. `<SHA>` is the last commit of `W` — set it after every commit (step 7, item 1 sets it last).
- Every other task depends on `mvp-docs`.
- The last task: key `acceptance-tests`, title «Приёмочные тесты MVP», in the last stage, `depends_on` every other key. `what`: one e2e test per criterion of the ТЗ (`К<n>.<m>`), the criterion's number in the test's name. `acceptance`: a test for every criterion, all of them green in the full `<tests.full>`.
- The first scenario of the short plan (its section «Первый сценарий»): the plan marks it, so that the autopilot stops once after it and shows it to the owner (`docs/autopilot.md` of the kit, «Показ первого сценария»). Every task of it and every task it waits for, directly or through others — `mvp-docs` too —, gets `"first_scenario": true`; one of them, the task after which the main scenario works whole and that depends, directly or through others, on every other of them, gets `"first_scenario": "end"` instead. A task of the first scenario depends on tasks of it only; `acceptance-tests` and at least one other task stay outside it. `plan.md` names it too: «Первый сценарий: <its keys>, конец — `<end key>`» in «Сводка». `enqueue-plan` refuses marks that break these rules (exit 4, its reasons on stderr): fix the plan. A plan whose first scenario cannot be marked so — the short plan names none — goes without the marks, and the question says there is no stop.
- `title`: the name of the MVP (the title of `tz.md`); `acceptance`: the MVP's criteria — the functions and criteria of the ТЗ in short; `owner_only`: the items of «Только владелец»; `limits`: only when the owner decided numbers, otherwise the defaults (3 in progress, 20 a day, the plan × 1,5 in all).

## 6. Codex review

Codex checks the ТЗ and the plan against the approved mock-up and short plan. It is the start's only review, and a short one: at most 2 rounds, and no step with Fable in this skill. The reviews are numbered `m` = 1, 2, … across the start (another one after the owner's «Правки» changed the ТЗ or the plan, step 7), the rounds `k` = 1, 2 per review; in `R`: `review<m>-r<k>.md` the report, `review<m>-r<k>-answers.md` your answers, `review<m>-r<k>.diff` what changed.

- `$R/request.md`: the «Решения владельца» part of `decisions.md`, verbatim — the owner's words only, never your own assessment.
- Commit first: a round reviews a commit of `W`, with nothing uncommitted in `docs/mvp/`. Codex reads the `.md` files of the folder — the ТЗ, the plan, the short plan, `decisions.md` — and views `maket/index.html` at 1440 and 390 in Orca's built-in browser, with the plan file as the document that goes with them. Round 1, in a Bash call with `timeout: 600000`:
  ```bash
  "$Q" review-doc --request "$R/request.md" --dir "$W/docs/mvp" "$R/plan.json" --changed "$R/review<m>-r1.diff" --output "$R/review<m>-r1.md"
  ```
  The `--changed` of round 1 says what to check: `maket/index.html` and `short-plan.md` are approved by the owner («Макет и план: утверждаю», the commit); `tz.md`, `plan.md` and the plan file are new — in a later review, the diff since the version the last review saw —: check them against the approved mock-up and short plan — no screen or scenario the mock-up lacks, criteria only of its main scenarios, every task of the short plan in the plan.
- Exit 0 (`VERDICT: approve`): step 7.
- Exit 4 (`VERDICT: changes`) of round 1: fix the findings in the files, answer each (fixed — how, or why not) in `$R/review<m>-r1-answers.md` and in «Ответы на замечания ревью» of `decisions.md`, commit, and review again with `--changed "$R/review<m>-r2.diff"` (the diff since the commit of round 1), `--previous "$R/review<m>-r1.md" --answers "$R/review<m>-r1-answers.md"`.
- Exit 4 of round 2: no third round. Answer each finding left the same way — what you would fix and how, or why not — in «Ответы на замечания ревью» of `decisions.md`; the owner decides in the launch question (step 7), which names them.
- A fix that changes what the owner sees on the mock-up or in the short plan: «Макет и план: утверждаю» again (step 4), with the list of its changes, before the launch question.
- Exit 1: read the reason. Your own cause (a symbolic link or an empty `.md` in the folder) — fix it and run again. Otherwise the launch question says «Codex не проверял: <причина>», never silently without the review.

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

The short plan is in front of the owner: its link as the owner has it — after a change, its showing again (step 4). Then AskUserQuestion «Запустить MVP под автопилотом?», the summary in the question itself: the short plan in short — the number of tasks and stages (the first «Утверждённые документы MVP», the last «Приёмочные тесты MVP») and the first scenario —; the findings the review left after its second round, each with your answer, or «Codex не проверял: <причина>», when there are any; the limits; when the autopilot calls the owner — first the one stop after the first scenario, in these words: «Одна остановка — после первого сценария: когда он работает целиком, автопилот поднимет стенд, пришлёт 1–2 скриншота и ссылку в задачу «MVP», остальные задачи ждут вашего ответа в сессии проекта («ок» или правки; после правок второй остановки нет)» (without the marks: «Остановки после первого сценария нет»), then the items of «Только владелец» and which tasks wait for them, the acceptance at the end, and what else `docs/autopilot.md` names for this version; the stand of the acceptance — its commands, `url` and the check, the owner's key, or why there is none — and the driver's automation, as above. The owner decides. The options:

- «Да» — the plan with the autopilot;
- «В обычную очередь» — the same plan without it: the tasks' questions go to the owner as in any queue;
- «Правки» — the owner's edits, verbatim into `decisions.md`: an edit of the mock-up or the short plan goes to «Макет и план: утверждаю» again (step 4); the ТЗ and the plan follow the edits (step 5) and are reviewed (step 6); then this question again;
- «Нет» — nothing is enqueued.

«Да» and «В обычную очередь»:

1. The answer verbatim into `decisions.md`, commit; `git -C "$W" status --porcelain` is empty. That commit adds only the owner's answer to the version the owner decided on: set `<SHA>` of `mvp-docs` in the plan file to `git -C "$W" rev-parse HEAD`.
2. Take the links down: after the answer to the launch question and before the worktree goes. Orca finds an artifact by the path of its file, so every path of a showing is taken down, whatever was published — `tz.md` and `plan.md` too: an earlier version of this skill showed them, and a start it began may have shared them; a file Orca has no record of counts as not published only when no share of it was started — its mark (step 3) is not there, and `$R/sharing` can be read. In one Bash call:
   ```bash
   W="<cache>/mvp-spec"; R="<cache>/mvp-start"; O="${ORCA_CLI_COMMAND:-orca-ide}"; S="$R/sharing"; open=0 unsure=0 error=0
   # No mark proves that no share was started only when S can be searched, or is missing from a searchable R.
   if [ -d "$R" ] && [ -x "$R" ] && { [ ! -e "$S" ] || { [ -d "$S" ] && [ -x "$S" ]; }; }; then known=1; else known=0; fi
   for F in maket/index.html short-plan.md tz.md plan.md; do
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
   - Exit 4: refused, nothing created (`REFUSED: …` on stderr): fix the plan file and `plan.md` together, commit, review the change (step 6), push, and ask the launch question again — a change the owner sees on the mock-up or in the short plan goes to «Макет и план: утверждаю» first (step 4: its link was taken down, so it is shared anew).
   - Exit 1: run the same command once more — it delivers only what is missing and creates nothing twice. Failing again: tell the owner the error and the command; keep `W` — the start continues from here (step 2).
7. `git -C "$M" worktree remove "$W"`. The branch `mvp/spec` stays: the first task carries `docs/mvp/` from it. `R` stays as the record of the reviews.

«Нет»: nothing is enqueued or pushed. The answer into `decisions.md`, commit, the links taken down (item 2), then `git -C "$M" worktree remove "$W"`; the branch `mvp/spec` keeps every version. Tell the owner: `/agent-queue-start` continues from it (the showings are shared anew), `git branch -D mvp/spec` drops it.

After the launch the agents of the tasks and the acceptance read `docs/mvp/` from their worktrees, once `mvp-docs` is merged. A change of the ТЗ after the start is a task of the same MVP (`agent-queue enqueue-plan --mvp <E>`), never a new start.

## 8. The line for task-rules.md

After a launch, offer the line for `.agent-queue/task-rules.md` as text:

```
- MVP: макет — docs/mvp/maket/, короткий план — docs/mvp/short-plan.md, ТЗ — docs/mvp/tz.md, план — docs/mvp/plan.md, решения владельца — docs/mvp/decisions.md. Задача со строкой «MVP: #<E>» читает их перед работой.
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

Tell the owner what is where: the «MVP» issue (or that nothing was enqueued), the branch `mvp/spec` and whether it is pushed, the mock-up in `docs/mvp/maket/index.html` and the short plan in `docs/mvp/short-plan.md`, the Orca links taken down (or which are still open or unconfirmed, to check and delete in Orca's artifacts panel), `R` with the reviews, the stand of the acceptance (written into the config, the key given as text, or why there is none) and the driver's automation (created, or what keeps the autopilot from starting), what is left to the owner (the items of «Только владелец», the key `autopilot.app` and the line of step 8 when they were not written).
