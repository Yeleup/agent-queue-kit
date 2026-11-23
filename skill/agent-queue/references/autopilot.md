# Autopilot of an MVP (coordinator)

A task of an MVP plan has the line `MVP: #E` in its body; #E is the project's «MVP» issue. While #E is open and has the label `agent:autopilot`, the owner has handed the MVP to the autopilot: where SKILL step 9 would block the task, you decide yourself — with Claude Fable 5.1 — or hand the task over to splitting. Everything else in SKILL.md stays as it is. The whole autopilot: `docs/autopilot.md` of agent-queue-kit.

## Is the task under the autopilot?

```bash
Q="$HOME/.local/bin/agent-queue"; "$Q" autopilot task <N>
```

It prints `{issue, mvp, autopilot, reason, part_of, attempts, packages, packages_in_task, owner_only, takeovers, returns, history}` and changes nothing:

| Field | Meaning |
|---|---|
| `autopilot` | true: the task is under the autopilot now; false: normal mode, `reason` says why |
| `mvp` | `<E>`, the MVP issue named by the line `MVP: #E` (null without one) |
| `part_of` | `<P>` when the task is a part of the split task #P (its line `Часть #P`), otherwise null |
| `attempts` | how many new attempts the task had (comments «🤖 Новая попытка» of the owner) |
| `packages` | the packages the task's section «Пакеты» names |
| `packages_in_task` | a package may be installed in the task: the task is under the autopilot and the project's worktrees install their own dependencies (`worktree_dependencies: own` in the config) |
| `owner_only` | the list «Только владелец» of #E |
| `takeovers` | how many times a coordinator took the task over after a silent one (comments «🤖 Предыдущий координатор молчал … задачу забрал …» of the owner, written by `claim`) |
| `returns` | `attempts` + `takeovers`: how many times the task was started anew (a deferral for agent limits and the claim after it are not returns) |
| `history` | each new attempt and takeover, oldest first: `{kind: attempt\|takeover, at, by, text}` — `by` the coordinator, `text` the first line of the comment |

Run it right before every decision below, never from an earlier answer: the owner switches the autopilot off by removing the label from #E, and that holds for tasks in progress too. `autopilot` false → SKILL.md as written (block). The command failed (exit ≠ 0) → run it once more; failed again → block as written and name the error in the comment.

## Looping: a task split once or started anew twice

The autopilot takes a task apart at most this far: a task that was already split (`part_of` not null) or started anew twice (`returns` ≥ 2) is not decided by the autopilot any more. Right before every decision below that replaces a block — Fable on a question, a package or the review, a new attempt, a split — when `returns` ≥ 2: block instead (SKILL step 9), with the history of attempts in the comment — for each entry of `history` its date (`at`), its coordinator (`by`) and its reason (`text`). A part where the table says split: block, as below, also with the history. A deferral for exhausted agent limits stays as it is: it is no failure of the task. `"$Q" autopilot split` refuses both (exit 4).

## What replaces a block

| SKILL would block on | Under the autopilot |
|---|---|
| a question the issue and docs cannot answer (step 2, a worker's question), a choice of technology they do not fix included | Fable decides (`question`, below). A question about keys, payment, accounts, access or deploy, or about an item of `owner_only` → block |
| a new or updated package (step 2, a worker's report) | `packages_in_task` true: a package in `packages` is installed in the task; another one — Fable decides (`package`). `packages_in_task` false → block |
| review still `changes` after round 6 (step 5: rounds 1–3, Fable, rounds 4–6, as in every task) | split |
| 3 failed attempts of the same step of the work (an implementer that cannot make the tests pass or keeps failing the same check) | split |
| a rebase conflict the implementer cannot resolve (steps 3 and 6) | `returns` ≥ 2 → block (looping); `attempts` 0 → a new attempt from a fresh `origin/<base>`; otherwise → split |
| exhausted agent limits (a worker, or its start, stops on the agent's usage limit) | defer |
| an update of the main checkout that stays `pending`, a change to `.agent-queue/`, `bad-merge`, `merge` refused with `config` or `pr`, a failure of the infrastructure (Orca, GitHub, Codex asking for an update, a worker that never starts for another reason) | block, as now: the owner's settings and infrastructure; splitting would not help |

- A choice of technology the plan did not fix (SKILL step 2 — what a screen or a part of the application is built on: an installed package, another installed one, or the project's own code; whether a stock part of an installed package is kept, replaced or removed) is a `question` for Fable like any other, never settled by you: the question names the options, what the ТЗ, the plan and `decisions.md` say of it and the packages the project's package files show. The task texts get Fable's decision as `decide` logged it, never a choice of your own. Found by a review — in any round, rounds 4–6 included, and whatever its verdict — it is a `question` of its own first (SKILL step 4), with the limits of every `question` — the `owner_only` rule, looping —, never a part of the `review` decision, which covers only the findings left (SKILL step 5).
- Splitting happens once. A part of a split task (`part_of` not null) is never split again: where the table says split, block it instead, with «Часть разделённой задачи #<P> снова не дошла до мержа: <reason>» and the history of attempts (looping, above).
- Blocking or splitting one task does not stop the MVP: the tasks that depend on it wait (their line `Зависит от`), the others go on.
- Never merge without the approving review file of Codex: `merge` refuses anyway.
- No data that `data_rule` forbids in a decision, the log or a comment: describe cases in general terms, invented names and numbers only.

## Asking Fable

Only you ask Fable, never a worker, as SKILL step 5 says («Fable on the review»: the Agent tool with `model: fable`, `effort: max` and `subagent_type: general-purpose`, a new sub-agent, never a fork of this session). Under the autopilot Fable decides questions and packages too, and every time — on the review as well — it gets the MVP besides the task.

Save its inputs in `S` and name the files in the prompt (shell variables do not survive between tool calls):

```bash
gh issue view <N> --repo <repo> --json author,title,body,comments --jq '.author.login as $a | {title, body, comments: [.comments[] | select(.author.login == $a) | {createdAt, body}]}' > <S>/fable-task.json
gh issue view <E> --repo <repo> --json author,title,body --jq '{author: .author.login, title, body}' > <S>/fable-mvp.json
gh api "repos/<repo>/issues/<E>/comments?per_page=100" --paginate --jq '.[] | select(.user.login == "<author of #E>" and (.body | startswith("🤖 Решение по #"))) | {created_at, body}' > <S>/fable-log.jsonl
```

The prompt: «You decide for the owner of this project, who handed this MVP to the autopilot.» Then the question, precisely: what is unclear, what the issue, the docs and the decision log already say, the options you see; the paths of the three files; `data_rule`; «You may read the files of the repository in `<M>` (the spec, the plan and the mock-up are in `docs/mvp/`); change nothing — no file edits, no commands that change git, GitHub or the system — and publish nothing. Answer in Russian: **Решение:** — what to do; **Обоснование:** — why, in a few sentences. If the question is about keys, payment, accounts, access or deploy, or about an item of «Только владелец», answer only «Только владелец: <why>».» On the review the question is that of SKILL step 5 — the findings round 3 left, per finding «исправить — и как» or «не исправлять — и почему» — with its files besides the three: `fable-diff.patch`, `review-r1.md` … `review-r3.md` and the implementer's answers.

Then:

1. Write the decision into `<S>/decision-<k>.md` — three parts, each at the start of a line, in Russian, without data that `data_rule` forbids:
   ```markdown
   **Вопрос:** <the question>
   **Решение:** <Fable's decision>
   **Обоснование:** <Fable's reasoning>
   ```
2. After the ownership check: `"$Q" autopilot decide <N> <question|package|review> <S>/decision-<k>.md`. It posts the same comment «🤖 Решение по #<N>: <kind>» into the decision log (#E) and into the task, each once (a re-run posts nothing twice).
   - exit 0 → act on the decision;
   - exit 4 → the autopilot was switched off meanwhile: a question or a package → block, and put Fable's answer into the comment as a proposal; the review → `"$Q" review-decision <N> <S>/decision-<k>.md`, as in every task (SKILL step 5), then rounds 4–6;
   - another exit → run it again; failed again → block with the error.
3. Fable answers «Только владелец», its run fails, or Fable cannot be asked (no such model or option here) → block as SKILL step 9, with «Fable не отвечал: <причина>» in the comment when it did not answer.

## Packages

- `packages_in_task` true: in the implementer task (step 3) the constraint «never change dependencies» becomes «install only these packages with the project's package manager: <packages>, and those the coordinator adds later; commit the manifest and the lock file with the change; any other dependency change — stop and report the need». Updating the main checkout after the merge is the `after_merge` steps of the config, as for any merge.
- A package that is not in `packages` (named in the issue's discussion, or in a worker's report): ask Fable (`package`) with the package, why it is needed and the alternatives. Install → `decide`, then tell the implementer it may install it. Do not install → `decide`, then tell the implementer the decided alternative.
- `packages_in_task` false → as SKILL step 2: block.

## Review after round 3 (step 5)

The rounds are those of SKILL step 5, in every task: rounds 1–3 → Fable → rounds 4–6 (`review-r4` … `review-r6`). The autopilot changes three things only, and `autopilot task`, run right before each, decides them:

1. Before Fable is asked: `returns` ≥ 2 → block with the history of attempts (looping, above), as before — Fable is not asked. A task without the autopilot asks Fable whatever its returns.
2. Fable's decision: `autopilot` true → Fable gets the three files of «Asking Fable» besides those of step 5, and the decision goes into the decision log and the task: `"$Q" autopilot decide <N> review <S>/decision-<k>.md` (the file of step 5: «Раунд 3:» — round 3's reviewed SHA and the time Fable was asked; «Вопрос:» — the findings left after round 3; «Решение:» — per finding; «Обоснование:»). `autopilot` false, or exit 4 of `decide` → `"$Q" review-decision`, as in every task.
3. The end: still not `approve` after round 6 → `autopilot` true: split (a part → block); false: block (step 9), as in every task.

The autopilot switched off or on between rounds changes neither the rounds nor Fable: a count has one Fable and rounds 4–6 in either mode, and Fable asked in one mode is not asked again in the other.

## Rebase conflict

The implementer cannot resolve a rebase conflict (step 3's rebase onto the recorder, step 6.3):

- `returns` ≥ 2 → block with the history of attempts (looping, above).
- `attempts` ≥ 1 → split (a part → block).
- `attempts` 0 → one new attempt of the same task:
  1. Release the merge lock if you hold it. Save the old branch: `git -C <M> fetch -q origin <branch> && git -C <M> bundle create <S>/attempt-<k>.bundle refs/remotes/origin/<branch>`.
  2. `gh issue comment <N> --repo <repo> --body "🤖 Новая попытка (<owner>): конфликт ребейза в <files> исполнитель не разрешил — задача делается заново от свежего origin/<base>. Прежняя ветка: <old SHA>, сохранена в <S>/attempt-<k>.bundle."` The comment starts with «🤖 Новая попытка»: `attempts` counts these.
  3. Release the workers and remove the worktree (adapter): the work is on the branch and in the bundle.
  4. A new implementer in a new worktree (step 3) gets the original task text and: «New attempt: the previous one (`<old SHA>`; `git fetch <S>/attempt-<k>.bundle` and `git diff origin/<base>...FETCH_HEAD`) conflicted with `<base>` in <files>. Implement the issue anew on the current `origin/<base>`, reuse what still fits, and push with `git push --force-with-lease=refs/heads/<branch>:<old SHA> origin HEAD:<branch>`.»
  5. The review rounds count anew (rounds 1–3, then Fable as above). Before the new attempt's round 1, move the earlier attempt's `review-r*` files into `<S>/attempt-<k>/`, next to its bundle: a round's number names the files of the current attempt only.

## Exhausted agent limits

1. Release the merge lock if you hold it. Have the implementer push its last work if it still can; release the workers (adapter). Leave the worktrees: the next coordinator's takeover (SKILL step 1) salvages what was not pushed.
2. Last, after the ownership check: `"$Q" autopilot defer <N>`. It posts «🤖 Отложено до <UTC time>» (an hour ahead) and drops `agent:in-progress`; until then `claim` and `has-work` leave the task, so the automation does not start coordinators for it in vain. Exit 4 (the autopilot was switched off) → block as written. End: after `defer` you act on the task no more.

## Handing over to splitting

Like SKILL step 9, with `autopilot split` instead of `block`:

1. Make sure the implementer's last work is pushed to `<branch>`; release the merge lock if you hold it.
2. Release the workers (adapter). Do **not** remove the task's worktrees: the driver of the autopilot salvages their work.
3. Last, after the ownership check: `"$Q" autopilot split <N> -` with the reason on stdin, in Russian: which of the three (review not approved after Fable and rounds 4–6; a rebase conflict again after the new attempt; 3 failed attempts of <step>), what is done (branch, last tested and reviewed SHA, PR), what is left (the remaining findings, the conflicted files or the failing step) and the worktree paths. The command posts «🤖 Отдано на деление …» with it and sets `agent:split` instead of `agent:in-progress`. Exit 4 — the autopilot was switched off, the task is a part, or it was started anew twice (`returns` ≥ 2) → block (step 9) instead, the last two with the history of attempts. End: after `split` you act on the task no more.

The driver of the autopilot ([autopilot-driver.md](autopilot-driver.md)) takes it from there: it salvages the work of the worktrees, has Fable split the task into 2–3 parts (new queue tasks with the line `Часть #<N>`, your reason and the branch as their material), makes the tasks that waited for #N wait for the parts, closes the draft PR unmerged and the task, and removes its worktrees.

## Blocking under the autopilot

A block (the cases above, and the fallbacks) is SKILL step 9 as written; its comment also says why the autopilot did not decide: «Автопилот: только владелец (<item>)», «Автопилот: Fable не отвечал: <причина>», «Автопилот: часть #<P> разделённой задачи», «Автопилот: задачу дважды начинали заново» or the other reason. A part and a task started anew twice also get the history of attempts: one line per entry of `history` — «<at> — <by>: <text>».
