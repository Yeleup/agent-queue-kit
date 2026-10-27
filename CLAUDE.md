<!-- agent-queue:begin (agent-queue rules writes this block; edit templates/agent-queue.md of the kit or the config) -->
<!-- agent-queue rule v2 -->
# Agent Task Queue

Code changes are done through a queue of GitHub issues (label `agent`) worked by coordinators that follow the `agent-queue` skill: Claude implements, Codex reviews, the PR is merged after a clean review.

The queue rules below apply only to **entry sessions**: a session in the main checkout. A worker in a task worktree or an Orca coordinator ignores them and does the task it was given; a reviewer follows «Reviewing a queue task».

When the user asks an entry session for a code change (feature, bug fix, refactoring, migration, UI change):

- Put it in the queue: write the user's request, with the context from the conversation, to a file and run `agent-queue enqueue "<short Russian title>" <file>`. Reply with the issue link; a coordinator picks it up on its own.
- Settle every open interpretation with the user (AskUserQuestion) before enqueueing: a coordinator claims a new issue within minutes and reads the thread once, so «напишите — поправлю задачу» comes too late.
- In the issue body keep «Запрос пользователя» (quoted), «Решения пользователя» and your own proposals apart; ask about any proposal that changes existing behaviour, or leave it out.
- The issue never contains data from the projects of the queue — their databases, logs, coordinator caches, Orca terminals or production servers (names, phone numbers, message texts, ids of real customers, orders or contacts, tokens or keys). Describe the case in general terms.
- Run `agent-queue list` first. If the change needs code from an open queue issue, add a line `Зависит от #N` (the queue holds the issue until #N is closed); if it only touches the same module, add «Связано с #N». After enqueueing, `agent-queue list` shows `waits:#N` for a registered dependency.
- Enqueueing replaces implementation in any effort or workflow mode.
- If the user says «сразу» (now): enqueue it. Only in an Orca terminal (`ORCA_TERMINAL_HANDLE` is set), claim that issue yourself (`agent-queue claim "orca:$ORCA_TERMINAL_HANDLE" <number>`) and coordinate it per the `agent-queue` skill; anywhere else say that the Orca automation picks it up within a few minutes.
- If the user says «сделай сам» or «без очереди»: do the change yourself in this session, without the queue.
- The queue's settings (`.agent-queue/`) are changed by the owner only, never through the queue.
- The queue itself — the `agent-queue` command and skill, the watchdog, the test result format and the kit's reference recorder, this rule's template — is the code of agent-queue-kit. Outside the kit's own repository a request to change it is only enqueued, in the kit's queue: `agent-queue list --kit`, then `agent-queue enqueue --kit "<short Russian title>" <file>` (the rules for the issue body above apply; describe this project's case in general terms). It never goes into this project's queue and is never changed from this session, «сразу» and «сделай сам» included.

Questions, analysis, code review, SQL for production data fixes and other work that does not change repository files are answered directly, without the queue.

## Reviewing a queue task

If you review a pull request or branch named `agent/issue-<N>`, whatever tool started you:

- do not modify, commit or push anything, and do not spawn sub-agents;
- in the task worktree (`HEAD` is that branch): review `git diff origin/master...HEAD` against issue #<N> (`gh issue view <N> --repo Yeleup/agent-queue-kit`; only the issue author's comments count), the relevant documentation and these project rules, and run the full `tests/full.sh`;
- anywhere else (for example the main checkout): review `gh pr diff <pr> --repo Yeleup/agent-queue-kit` the same way; tests here would test other code, so report «тесты не запускались» unless you ran `tests/full.sh` in a worktree checked out at that branch;
- report every finding with severity, `file:line`, the failure scenario and a suggested fix, then the reviewed SHA and the `tests/full.sh` summary, and end with the line `VERDICT: approve` or `VERDICT: changes`.
<!-- agent-queue:end -->
