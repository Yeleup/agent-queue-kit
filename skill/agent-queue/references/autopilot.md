# Autopilot of an MVP (the agent of a task)

A task of an MVP plan has the line `MVP: #E` in its body; #E is the project's «MVP» issue. While #E is open and has the label `agent:autopilot`, the owner has handed the MVP to the autopilot: where SKILL step 9 would block the task, you decide yourself — with the strongest Claude model with effort `max`, currently Fable («Asking Fable» below) — where the table below says so; the rest is blocked for the owner as in SKILL.md. There is no code review under the autopilot either, and no task is handed over to splitting any more. Everything else in SKILL.md stays as it is. The whole autopilot: `docs/autopilot.md` of agent-queue-kit.

## Is the task under the autopilot?

```bash
Q="$HOME/.local/bin/agent-queue"; (cd -- "<M>" && "$Q" autopilot task <N>)
```

It prints `{issue, mvp, autopilot, reason, part_of, attempts, packages, packages_in_task, owner_only, takeovers, returns, history}` and changes nothing:

| Field | Meaning |
|---|---|
| `autopilot` | true: the task is under the autopilot now; false: normal mode, `reason` says why |
| `mvp` | `<E>`, the MVP issue named by the line `MVP: #E` (null without one) |
| `part_of` | `<P>` when the task is a part of a task split before rule v10 (its line `Часть #P`), otherwise null: such a part goes as any task of the MVP |
| `attempts` | how many new attempts the task had (comments «🤖 Новая попытка» of the owner) |
| `packages` | the packages the task's section «Пакеты» names |
| `packages_in_task` | a package may be installed in the task: the task is under the autopilot and the project's worktrees install their own dependencies (`worktree_dependencies: own` in the config) |
| `owner_only` | the list «Только владелец» of #E |
| `takeovers` | how many times an agent took the task over after a silent one (comments «🤖 Предыдущий координатор молчал … задачу забрал …» of the owner, written by `claim`) |
| `returns` | `attempts` + `takeovers`: how many times the task was started anew (a deferral for agent limits and the claim after it are not returns) |
| `history` | each new attempt and takeover, oldest first: `{kind: attempt\|takeover, at, by, text}` — `by` the agent, `text` the first line of the comment |

Run it right before every decision below, never from an earlier answer: the owner switches the autopilot off by removing the label from #E, and that holds for tasks in progress too. `autopilot` false → SKILL.md as written (block). The command failed (exit ≠ 0) → run it once more; failed again → block as written and name the error in the comment.

## Looping: a task started anew twice

The autopilot takes a task apart at most this far: a task started anew twice (`returns` ≥ 2) is not decided by the autopilot any more. Right before every decision below that replaces a block — Fable on a question or a package, a new attempt — when `returns` ≥ 2: block instead (SKILL step 9), with the history of attempts in the comment — for each entry of `history` its date (`at`), its agent (`by`) and its reason (`text`). A deferral for exhausted agent limits stays as it is: it is no failure of the task.

## What replaces a block

| SKILL would block on | Under the autopilot |
|---|---|
| a question the issue and docs cannot answer (step 2, or one you meet while you write the code), a choice of technology they do not fix included | Fable decides (`question`, below). A question about keys, payment, accounts, access or deploy, or about an item of `owner_only` → block |
| a new or updated package (step 2, or one the code turns out to need) | `packages_in_task` true: a package in `packages` is installed in the task; another one — Fable decides (`package`). `packages_in_task` false → block |
| a task without points (step 2), a point of the self-check not met or not checkable (step 5) | block: the points of a task are the owner's — Fable never decides them |
| 3 failed attempts of the same step of the work (the tests that do not pass, the same check that keeps failing) | block |
| a rebase conflict you cannot resolve (steps 4 and 6) | `returns` ≥ 2 → block (looping); `attempts` 0 → a new attempt from a fresh `origin/<base>`; otherwise → block |
| exhausted agent limits (your session, or a command of it, stops on the agent's usage limit) | defer |
| an update of the main checkout that stays `pending`, a change to `.agent-queue/`, `bad-merge`, `merge` refused with `config` or `pr`, a failure of the infrastructure (Orca, GitHub) | block, as now: the owner's settings and infrastructure |

- A choice of technology the plan did not fix (SKILL step 2 — what a screen or a part of the application is built on: an installed package, another installed one, or the project's own code; whether a stock part of an installed package is kept, replaced or removed) is a `question` for Fable like any other, never settled by you: the question names the options, what the ТЗ, the plan and `decisions.md` say of it and the packages the project's package files show. You build by Fable's decision as `decide` logged it, never by a choice of your own; with the limits of every `question` — the `owner_only` rule, looping.
- Blocking one task does not stop the MVP: the tasks that depend on it wait (their line `Зависит от`), the others go on.
- Never merge without the self-check of the task: `merge` refuses anyway.
- No data that `data_rule` forbids in a decision, the log or a comment: describe cases in general terms, invented names and numbers only.

## Asking Fable

Only you, the agent of the task, ask Fable. Use the Agent tool with `model: fable`, `effort: max` and `subagent_type: general-purpose`: a new sub-agent, never a fork of this session; a name without a version means the latest Fable model. The Agent tool sets the effort only when instructions ask for it — this skill asks; it is the one exception to «Do not override the models or effort configured in Orca». Fable answers the question and changes nothing: it is a helper you ask, not a second agent of the task.

Save its inputs in `S` and name the files in the prompt (shell variables do not survive between tool calls):

```bash
gh issue view <N> --repo <repo> --json author,title,body,comments --jq '.author.login as $a | {title, body, comments: [.comments[] | select(.author.login == $a) | {createdAt, body}]}' > <S>/fable-task.json
gh issue view <E> --repo <repo> --json author,title,body --jq '{author: .author.login, title, body}' > <S>/fable-mvp.json
gh api "repos/<repo>/issues/<E>/comments?per_page=100" --paginate --jq '.[] | select(.user.login == "<author of #E>" and (.body | startswith("🤖 Решение по #"))) | {created_at, body}' > <S>/fable-log.jsonl
```

The prompt: «You decide for the owner of this project, who handed this MVP to the autopilot.» Then the question, precisely: what is unclear, what the issue, the docs and the decision log already say, the options you see; the paths of the three files; `data_rule`; «You may read the files of the repository in `<M>` (the spec, the plan and the mock-up are in `docs/mvp/`); change nothing — no file edits, no commands that change git, GitHub or the system — and publish nothing. Answer in Russian: **Решение:** — what to do; **Обоснование:** — why, in a few sentences. If the question is about keys, payment, accounts, access or deploy, or about an item of «Только владелец», answer only «Только владелец: <why>».»

Then:

1. Write the decision into `<S>/decision-<k>.md` — three parts, each at the start of a line, in Russian, without data that `data_rule` forbids:
   ```markdown
   **Вопрос:** <the question>
   **Решение:** <Fable's decision>
   **Обоснование:** <Fable's reasoning>
   ```
2. After the ownership check: `(cd -- "<M>" && "$Q" autopilot decide <N> <question|package> <S>/decision-<k>.md)`. It posts the same comment «🤖 Решение по #<N>: <kind>» into the decision log (#E) and into the task, each once (a re-run posts nothing twice).
   - exit 0 → act on the decision;
   - exit 4 → the autopilot was switched off meanwhile: block, and put Fable's answer into the comment as a proposal;
   - another exit → run it again; failed again → block with the error.
3. Fable answers «Только владелец», its run fails, or Fable cannot be asked (no such model or option here) → block as SKILL step 9, with «Fable не отвечал: <причина>» in the comment when it did not answer.

## Packages

- `packages_in_task` true: the rule of SKILL step 4 «never change dependencies» becomes «install only these packages with the project's package manager: <packages>, and those Fable decides later; commit the manifest and the lock file with the change; any other dependency change — a `package` question first». Updating the main checkout after the merge is the `after_merge` steps of the config, as for any merge.
- A package that is not in `packages` (named in the issue's discussion, or one the code turns out to need): ask Fable (`package`) with the package, why it is needed and the alternatives. Install → `decide`, then install it. Do not install → `decide`, then build by the decided alternative.
- `packages_in_task` false → as SKILL step 2: block.

## Rebase conflict

You cannot resolve a rebase conflict (step 4's rebase onto the recorder, step 6.3):

- `returns` ≥ 2 → block with the history of attempts (looping, above).
- `attempts` ≥ 1 → block: the conflict came back after the new attempt.
- `attempts` 0 → one new attempt of the same task:
  1. Release the merge lock if you hold it. Save the old branch: `git -C <M> fetch -q origin <branch> && git -C <M> bundle create <S>/attempt-<k>.bundle refs/remotes/origin/<branch>`.
  2. `gh issue comment <N> --repo <repo> --body "🤖 Новая попытка (<owner>): конфликт ребейза в <files> не разрешён — задача делается заново от свежего origin/<base>. Прежняя ветка: <old SHA>, сохранена в <S>/attempt-<k>.bundle."` The comment starts with «🤖 Новая попытка»: `attempts` counts these.
  3. Start your worktree anew from the current `origin/<base>`, as fresh as the one Orca made: `git -C "<W>" fetch -q origin && git -C "<W>" reset --hard origin/<base> && git -C "<W>" clean -ffdx` — the work is on the branch and in the bundle; `-x` removes what the setup made too (ignored files: dependencies, `.env`, a test configuration), since the new base may need another. Then the setup again, before any work: `(cd -- "<M>" && "$Q" worktree-setup "<W>" "<S>/setup-<k>.log")`, as SKILL step 1b, item 3 — exit 0: go on; exit 3 or 4: block (SKILL step 9) with the text of step 1b and «Автопилот: подготовка worktree для новой попытки не прошла»; another exit: run it again, then block with the error. Never go on in a worktree whose setup did not end with exit 0 for this base.
  4. Implement the issue anew there, reuse what still fits of the old attempt (`git fetch <S>/attempt-<k>.bundle` and `git diff origin/<base>...FETCH_HEAD`), and push with `git push --force-with-lease=refs/heads/<branch>:<old SHA> origin HEAD:<branch>`. Then the full tests and the self-check of the new commit (SKILL steps 4 and 5), as for any commit.

## Exhausted agent limits

1. Release the merge lock if you hold it. Commit and push your last work if you still can. Keep your worktree — do not remove it: the next task agent's takeover (SKILL step 1b) salvages what was not pushed.
2. Last, after the ownership check: `(cd -- "<M>" && "$Q" autopilot defer <N>)`. It posts «🤖 Отложено до <UTC time>» (an hour ahead) and drops `agent:in-progress`; until then `claim` and `has-work` leave the task, so the automation does not start agents for it in vain. Exit 4 (the autopilot was switched off) → block as written. End: after `defer` you act on the task no more.

## A division started before rule v10

A task the coordinator of an earlier kit version handed over to splitting has the label `agent:split`; its division is the driver's ([autopilot-driver.md](autopilot-driver.md)), which finishes it as before: it salvages the work of the worktrees, has Fable split the task into 2–3 parts (new tasks of the MVP with the line `Часть #<N>`), makes the tasks that waited for #N wait for the parts, closes the draft PR unmerged and the task, and removes its worktrees. You never take such a task (`claim` and `has-work` leave it) and never hand a task over to splitting: there is no such step any more. The parts are tasks of the MVP like any other.

## Blocking under the autopilot

A block (the cases above, and the fallbacks) is SKILL step 9 as written; its comment also says why the autopilot did not decide: «Автопилот: только владелец (<item>)», «Автопилот: Fable не отвечал: <причина>», «Автопилот: пункт самопроверки не выполнен — решает владелец», «Автопилот: задачу дважды начинали заново», «Автопилот: конфликт ребейза после новой попытки» or the other reason. A task started anew twice also gets the history of attempts: one line per entry of `history` — «<at> — <by>: <text>».
