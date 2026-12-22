// The rule of the queue for Claude (the owner's decisions of 12.12.2026, 13.12.2026 and 15.12.2026: the rule comes from
// the plugin through its MCP server and changes with the plugin; since 0.3.6 the plugin writes no rule into the files
// of a project, task #122 — there a session whose MCP server did not start knows nothing of the queue, unless a block
// of an earlier version is left, which «Убрать правило» takes out, plugin/rulefile.ts):
//   - INSTRUCTIONS: the server's `instructions`, which every agent Orca launches gets when it connects: short, for every
//     project — it sends Claude and Codex to `queue.rule` in a project of the queue. Its first line, FIRST_LINE, is
//     the rule in itself (#145): Codex defers the tools of MCP servers and, before the first search of tools, shows the
//     model only the first line of a server's instructions, cut to 250 characters («Deferred tool namespaces»; seen on
//     Codex 0.179.0); Claude Code shows them all;
//   - ruleText(project, readiness): the whole rule of one project, which `queue.rule` gives — its main checkout and
//     repository at the top (#134), with the section «Рабочее место для ИИ» (task #125): the standard and the last
//     check of the project on this computer (one project per check since task #132).
// The kit's own repository holds the code of the queue: a request to change the queue itself goes into its queue.
import type { Project } from './projectdir.ts'
import { LABEL_READINESS, STANDARD, TASK_RULES, verdictLines, whenText, type Verdict } from './readiness.ts'

/** The first line of the plugin's whole rule (`queue.rule`); versions before 0.2.0 also wrote it into the files of
 *  projects as a full copy, which «Убрать правило» takes out. */
export const RULE_MARK = '<!-- agent-queue plugin rule v1 -->'

/** The repository of the queue's own code (orca-plugin.json `repository`): requests to change the queue go there. */
export const KIT_REPO = 'Yeleup/agent-queue-kit'

/** The name of the server, as orca-plugin.json `contributes.mcpServers` declares it. */
export const SERVER = 'agent-queue'

/** The most characters of the first line of a server's instructions that Codex shows whole (it cuts at 250, «...» included). */
export const FIRST_LINE_MAX = 247

/** The rule in one line, the only part of the instructions Codex sees before it searches its tools (#145). */
export const FIRST_LINE =
  'If the repo has .agent-queue/config.json: when the user asks to change code, even after a question, call queue.rule BEFORE any edit and follow it; if it is unavailable, say why, edit nothing. Exempt: «сделай сам», «без очереди», queue task agents.'

/** The most characters of a server's instructions Claude Code shows. */
export const INSTRUCTIONS_MAX = 2048

export const INSTRUCTIONS = [
  FIRST_LINE,
  'Agent Queue (an Orca plugin): the queue of agent tasks of the projects in this Orca — GitHub issues labelled `agent`, each done by one agent the plugin starts.',
  'A request for a code change (feature, bug fix, refactoring, migration, UI change) in a project whose main checkout has that file goes into the queue: call `queue.rule` with `project` — the absolute path of your working directory — and follow the rule it returns, with the tools of this server and never with bash commands of agent-queue-kit. Until the task is enqueued, change no code here. Questions are answered directly; in a project without that file nothing changes.',
  'In short: the picture of the task and the user\'s «Утверждаю», then `queue.review` (the reviewer of the project\'s settings, Codex by default, compares the text of the task with the approved picture), then `queue.enqueue`; every task has a section «## Готово, когда» with checkable points; «сразу» is an ordinary enqueue; «сделай сам» or «без очереди» — the change is made in this session, without the queue; no data of the project (customers, messages, tokens) ever goes into a task.',
  'A project the plugin has not connected yet is still led by the bash kit — `queue.rule` says so, and its CLAUDE.md or AGENTS.md holds the rule of agent-queue-kit («Agent Task Queue», commands `agent-queue …`): there, follow that rule instead.',
  'The agent of a queue task — a session the queue started for one issue, in the task\'s worktree — follows its task, not this rule; so does the reviewer `queue.review` starts: neither enqueues anything.'
].join('\n\n')

/** The tools of the server as the rule names them. */
const t = {
  list: '`queue.list`',
  listKit: '`queue.list` with `kit: true`',
  enqueue: '`queue.enqueue` with `title` (a short Russian title) and `body` (the issue body)',
  enqueueKit: '`queue.enqueue` with `kit: true`',
  enqueueShort: '`queue.enqueue`'
}

/** The last check of the project on this computer, as the section «Рабочее место для ИИ» says it. */
function checkLine(readiness: Verdict | null): string {
  if (readiness === null) return 'The last check of this project on this computer: none yet — the project works as before («🤖 Подготовить с ИИ» in the card «Готовность к работе ИИ» of the plugin\'s panel checks it).'
  return `The last check of this project on this computer (${whenText(readiness.at)}): ${verdictLines(readiness).join('; ')}.`
}

/** The rule of one project: the whole text `queue.rule` gives; `readiness` — the project's row of the last check of
 *  «Готовность к работе ИИ» on this computer, null when it was not checked here. */
export function ruleText(project: Project, readiness: Verdict | null = null): string {
  const lines: string[] = [
    RULE_MARK,
    '# Agent Task Queue (the Orca plugin Agent Queue)',
    '',
    // The project the rule is for, as `queue.rule` names it (#134: the text is the whole answer).
    `This project: the main checkout ${project.main}, the GitHub repository ${project.repo}; its queue is led by the plugin.`,
    ''
  ]
  lines.push(
    `Code changes of this project are done through a queue of GitHub issues of ${project.repo} (label \`agent\`), led by the Orca plugin «Agent Queue»: it takes each task in queue order, starts its one agent in a worktree of its own, runs the full tests (\`${project.testsFull || 'the project\'s full tests'}\`) on the agent's commit, checks the agent's self-check against the task's «Готово, когда» and merges the PR into \`${project.baseBranch}\`; there is no code review.`,
    '',
    'This rule applies only to **entry sessions**: a session in the project\'s main checkout that talks with the user. The agent of a queue task — the session the plugin starts in the task\'s worktree — follows its task instead.',
    '',
    'When the user asks an entry session for a code change (feature, bug fix, refactoring, migration, UI change):',
    '',
    `- Put it in the queue: ${t.enqueue}, with the user's request and the context from the conversation. Reply with the issue link; the plugin picks it up on its own. Never use bash commands of agent-queue-kit for it.`,
    '- Settle every open interpretation with the user (AskUserQuestion) before enqueueing: an agent takes a new issue within minutes and reads the thread once, so «напишите — поправлю задачу» comes too late.',
    '- In the issue body keep «Запрос пользователя» (quoted), «Решения пользователя» and your own proposals apart; ask about any proposal that changes existing behaviour, or leave it out.',
    '- Every task is enqueued only after the user approved its picture: «Picture of a task» below.',
    `- Every issue body has a section \`## Готово, когда\`: checkable points, the same as on the picture, and beyond them only the points the review's findings «не меняет вид» add («Picture of a task») — also for a task without one («без картины»): the agent of the task checks its work by them point by point (its self-check), and its PR is not merged without that. Write it in the simple format the agent reads: the heading \`## Готово, когда\` at the start of a line; each point a list item at the start of a line (\`- …\`), a long point going on in the next lines with no blank line between; no code block and no HTML in the section (inline code in backticks is text); after the list only the next heading — put «Зависит от» and «Связано с» lines above the section. \`queue.enqueue\` refuses a body the agent could not read for sure and names the line: fix it and enqueue again.`,
    `- ${project.dataRule} Describe the case in general terms.`,
    `- Run ${t.list} first. If the change needs code from an open queue issue, add a line \`Зависит от #N\` (several numbers: \`Зависит от #N, #M\`; each must be an issue or PR of ${project.repo} — \`queue.enqueue\` checks it): the queue holds the issue until #N is closed; if it only touches the same module, add «Связано с #N». After enqueueing, \`queue.list\` shows \`waits:#N\` for a registered dependency.`,
    '- Enqueueing replaces implementation in any effort or workflow mode.',
    '- If the user says «сразу» (now): enqueue it as usual, once its picture is approved and its text reviewed («Picture of a task»). The plugin hears the new issue and takes it without waiting for a schedule, in queue order — its dependencies, the project\'s queue switch and «Задач одновременно» —; there is no other priority. This session claims nothing and starts no agent: say that the task is enqueued and the plugin takes it.',
    '- If the user says «сделай сам» or «без очереди»: do the change yourself in this session, without the queue.',
    `- The queue's settings (\`.agent-queue/\`) are changed by the owner only — in the plugin's panel —, never through the queue; the exceptions: a task labelled \`${LABEL_READINESS}\` («Рабочее место для ИИ», below) may change \`${TASK_RULES}\`; while the config of the base branch names no command of the full tests (\`tests.full\`), that task and the first task of an empty project may write the command into \`tests.full\` of \`config.json\` — nothing else of it — and the first task may change \`${TASK_RULES}\` too. The rest of \`config.json\` and of \`.agent-queue/\` stays the owner's.`,
    `- The queue itself — the plugin Agent Queue, this rule and the tools of its server — is the code of agent-queue-kit (${KIT_REPO}). A request to change it is only enqueued, in the kit's queue: ${t.listKit}, then ${t.enqueueKit} (the rules for the issue body above apply; describe this project's case in general terms). It never goes into this project's queue and is never changed from this session, «сразу» and «сделай сам» included.`,
    '',
    'Questions, analysis, code review, SQL for production data fixes and other work that does not change repository files are answered directly, without the queue.',
    '',
    '## Рабочее место для ИИ',
    '',
    'The standard «Рабочее место для ИИ» — what a task «Рабочее место для ИИ» makes of a project (the plugin gives the same text to the agent of the check, `queue.readiness`):',
    '',
    ...STANDARD.map((line, i) => `${i + 1}. ${line}`),
    '',
    checkLine(readiness),
    '',
    `- If it is ✗: before you enqueue any other task, tell the user that the project is not ready for the work of AI on this computer — its tasks are not taken here, but those labelled \`${LABEL_READINESS}\` — and offer «🤖 Подготовить с ИИ» in the card «Готовность к работе ИИ» of the plugin's panel: its agent checks this computer and the project and shows at once one picture «Рабочее место для ИИ · <проект>» — what it changes on this computer and the task of the project —, for one «Утверждаю». Or make the task «Рабочее место для ИИ» yourself: by the standard above, only what the project lacks, with its picture and «Утверждаю» as any task, enqueued with \`readiness: true\`. An open task \`${LABEL_READINESS}\` of the project prepares it already: no second one. A ✗ «· компьютер» is a failure of this computer: only a new check of the project takes it away.`,
    `- No command of the full tests in the config of the base branch: no computer takes the project's ordinary tasks («ждёт команды тестов») — the task «Рабочее место для ИИ» writes the tests and their command. An empty project (no code in the base branch yet) needs no such task: its first task prepares the workspace, writes the tests and their command with the code, and its tasks go one at a time until then.`,
    '',
    '## Picture of a task',
    '',
    `Every task is enqueued only after the user approved its picture: a page that shows the task as the session understood it, so that the user sees before enqueueing whether the request was understood as meant. The user may always say «без картины» (the task is enqueued without one; its section \`## Готово, когда\` stays).`,
    '',
    `- The order: the user's story → the picture → its showing, without a review → the user's remarks, each a new version shown again without a review → «Утверждаю» → \`queue.review\`: a short review of the task's text against the approved picture by the reviewer of the project's settings (Codex by default) → the task in the queue (${t.enqueueShort}). The session that talks with the user makes the picture itself; the reviewer is a separate run of that agent, which the plugin starts.`,
    `- Where: before every ${t.enqueueShort}, «сразу» included. Not with «сделай сам» or «без очереди»: the session makes the change itself — «покажи картину» there gets the picture made and shown as below up to «Утверждаю», without a review, and nothing is enqueued.`,
    '- The user\'s story: before the picture of a task that adds a new screen, function or scenario, ask the user to tell it in their own words — what they open, see, press and get («открыл → вижу → нажал → получил») — and for examples: similar sites, apps, screenshots. Ask again only what is unclear: the variants of the picture come from the story, not from the session\'s questions. Screenshots the user sends are only a sample: the screens of the picture are drawn anew, and the screenshots themselves never go into the page.',
    '- What it shows: what changes for the user — «было → станет»; for a change without screens, a scheme of the steps (who or what does what, in which order); for a change of screens, the 3–5 main screens the request changes or adds (of each variant, when there are several), each at the widths 390 and 1440, the current look beside it where it helps, redrawn in markup and CSS after the project\'s current screens, so that it looks like the product, not a sketch; «Не делаем»; «Готово, когда» — checkable points; the user\'s decisions and, apart from them, the session\'s own proposals. Invented data only — the link is public: nothing from the databases, logs or production servers of the projects, no screenshots of the running app.',
    '- Short: errors, empty screens and rare states are no frames of the picture — they go into the text of the task as a list. A task that adds a new screen, function or scenario: the first showing has 2–3 variants, clearly different in scenario and look, and in each the main scenario goes by clicks, screen after screen, as the user will go it; the user picks one or says what to take from each, and the next version shows what was chosen — the version the user approves. A bug fix or a small change: one variant «было → станет».',
    '- The loaded frame: a screen with a list, a menu or text users write is shown at once, from the first showing, before «Утверждаю», also as a loaded frame at 390 and 1440 — the most data the code of the project allows: many items, the longest name (its limits, validations of fields, seed data, page sizes; without numbers in the code, an assumption named beside the frame), invented data as everywhere on the picture. It is no rare state: the user sees how the screen holds such data before approving it. Empty screens and errors are still no frames — a list in the text of the task, as above.',
    '- The page: a temporary directory of its own for each picture, outside every checkout (`mktemp -d`), holding only the page `<dir>/index.html`. The page is self-contained — its CSS and images inside the file (inline CSS and SVG, `data:` URIs): Orca publishes that one file, never files beside it. Several related tasks may share one page: each task a section of its own, with its own «Готово, когда» and its own «Утверждаю»; a change to one of them after another one\'s «Утверждаю» is a new, separate publication, never an `update` of the approved one.',
    '- The text of the task matches the picture: its section `## Готово, когда` holds the same points as the picture (on a shared page, as the task\'s own section), and beyond them only the points of the review\'s findings «не меняет вид» (below).',
    '- Showing, without a review before it: `O="${ORCA_CLI_COMMAND:-orca-ide}"`, never a bare `orca` (on Linux outside an Orca terminal that is GNOME\'s screen reader). The first version: `"$O" artifacts share <dir>/index.html --json`; Orca\'s answer gives the link (`result.shareUrl`), the artifact id (`result.artifact.slug`) and the link\'s expiry (`result.artifact.expiresAt`, when not null). A next version of the same picture before «Утверждаю»: `"$O" artifacts update <dir>/index.html --json` — the same path keeps the link; take the new expiry from that answer. Give the user the link and its expiry, if any, then AskUserQuestion «Картина: утверждаю?» with «Утверждаю» and «Есть правки» — on a shared page, a question for each task. Remarks: a new version and a new showing, without a review.',
    '- Publishing fails — `artifact_sharing_disabled` (publishing is off: only the user turns it on, Orca Settings → Artifacts), Orca does not answer, any other error of `artifacts`: tell the user the reason and enqueue nothing until the user says «без картины» or removes the cause.'
  )
  lines.push(
    '- Review, after «Утверждаю»: `queue.review` with `project`, `request` — the user\'s request and decisions, quoted verbatim —, `pages` — the directory of the approved version as it is (the one holding its `index.html`) — and `draft` — the draft of the issue body, whose first line names the picture\'s section of this task as its heading reads on the page (`Раздел картины: «<heading>»`). The plugin starts the reviewer of the project\'s settings («Сверяет задачу с картиной» of its form; Codex by default) with a clean context in this project, which answers three questions in order: 1) will the agent do what the picture shows — that section against the draft: the scope, «Не делаем» and the «Готово, когда» points both ways; 2) will the screens the picture shows hold other data — many items and few, the longest names and texts, the width 390 — with the numbers from the project\'s code (seed data, migrations, validations of fields, limits, page sizes), or else an assumption named in the finding; 3) will the change fit into the product — the neighbouring pages, the components the project already has, its current behaviour. It asks for no new screen, function or scenario, and look and taste are no finding; at most 5 findings, the important first, each with its kind beside its severity — «меняет вид» or «не меняет вид» — and only numbers and lengths of the code, never its data. The tool waits for its end and returns its report and the verdict: `approve`, `changes`, or «<проверяющий> не проверял: <причина>» (the answer names the reviewer: «Codex не проверял: …»).',
    '- `changes`: fix the findings by their kind. «меняет вид»: a new version of the picture with that frame and «Картина: утверждаю?» again, as any fix that changes what the picture shows (below). «не меняет вид»: a point of `## Готово, когда` in the draft, without a new version of the picture — for a check of the display the point names the data and the widths (for example «при 30 категориях на 390 и 1440 …»), for a component the project already has, the component itself and a check in the code that the change uses it.',
    '- A point of a check of the display is written so that the agent of the task, who does not follow this rule, finds everything in the point itself: check it on the built product, with test data of what volume (never production data), at which widths, and describe in the self-check how it was checked — for example «на собранном сайте с 30 тестовыми категориями, у одной название в 60 знаков, на 390 и 1440 …; в самопроверке — как проверено».',
    '- Then run `queue.review` again, with `previous` (the report of the round before) and `answers` (your answer to each finding: fixed, or why you disagree), and `changed` (what changed). At most 2 rounds. A fix that changes what the picture shows makes a new version: a directory of its own and a new, separate publication (`"$O" artifacts share`), with the list of its changes since the approved version at its top, shown as above with the question «Картина: утверждаю?» again; the approved publication never changes, no `update` of it. The next round compares the draft with the version approved last (`pages` of that version).',
    '- After the second `changes` the draft goes to the user with the findings that remain and your answer to each — how you would fix it, or why you disagree —; the user decides, and nothing is enqueued before that decision. «<проверяющий> не проверял: <причина>» (the reviewer not installed, its run failed or did not end): the task goes to the user with that note, never silently without review, and the user decides.',
    '- With the task the user gets a short summary: in which round the reviewer approved and what was fixed.'
  )
  lines.push(
    `- After «Утверждаю» and the review — approved, or the user's decision —: ${t.enqueueShort} with a section \`## Утверждённая картина\` in the issue body — \`- Ссылка: <link>\`, \`- id: <id>\`, \`- Срок: <expiry>\` (only when there is one), of the version the user approved last, and what the picture shows for this task: its section of the page, the screens and states —, as plain text and list items, without code blocks and HTML. The approved publication never changes again, no \`update\` of it: the agent of the task works by the very version the user approved and compares its result with it; another version is another picture and another «Утверждаю».`,
    `- The queue never deletes the approved picture, merged or not: its link stays until the user deletes it in Orca's artifacts panel (the id is in the task) — Orca itself closes it at its expiry (\`- Срок:\`, 30 days after the last \`share\` or \`update\`). The agent of a task that finds the approved picture gone or expired blocks the task (\`agent:blocked\`): show it again as above and post its new section \`## Утверждённая картина\` as a comment of that issue (\`gh issue comment <N> --repo ${project.repo} --body-file <file>\`; the newest section counts), or the user answers «без картины» there — a comment of just these words; then the label comes off.`
  )
  return lines.join('\n')
}
