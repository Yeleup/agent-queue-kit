// `orca plugin test`: «Готовность к работе ИИ» (task #125; one project, task #132) — the verdict of the agent of the
// check of one project as the plugin reads and keeps it (plugin/readiness.ts): «Компьютер», «MCP-серверы» and «Проект»
// — ✓, ⚠ or ✗ with reasons of at most 200 characters each, without values of .env and data of the projects, each reason
// of the project with its kind and its source —, the row of another project refused; a verdict by project on this
// computer: a new check replaces only its project's, the verdict of 0.3.8–0.3.9 — one for the computer — split by
// project; a project with ✗ takes on this computer only its tasks labelled agent:readiness (plugin/take.ts), a project
// with ⚠ or ✓ or not checked works as before; the merge of a task agent:readiness fixes the reasons «проект» — ✗ and ⚠,
// not a ⚠ «так задумано» — and never those «компьютер» nor the rows «Компьютер» and «MCP-серверы»; without the command
// of the full tests in the base branch a project with code takes only its tasks agent:readiness, an empty one takes its
// tasks one at a time for the whole project, and its first task prepares it. GitHub and Orca are stand-ins
// (plugin/fixtures/github.ts, plugin/fixtures/orca.ts); the projects, issues and reasons are invented.
import { assert, test } from 'orca/testing'
import { configOf, fakeGit, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { fakeOrca } from './fixtures/orca.ts'
import { LABEL_ACTIVE, LABEL_QUEUED, mayTakeNew, type GhIssue } from './queue.ts'
import {
  LABEL_READINESS,
  PREPARING_SETTLE_MS,
  READINESS_KEY,
  REASON_MAX,
  fixReadiness,
  fixedBad,
  fixedByMerge,
  holding,
  lastFixedBad,
  parseVerdict,
  preparingBy,
  preparingTask,
  projectMark,
  projectReady,
  readVerdict,
  readVerdicts,
  updateVerdict,
  verdictOf,
  verdictReady,
  verdictsOf,
  type QueueProject,
  type Verdict
} from './readiness.ts'
import { oldVerdict } from './fixtures/readiness.ts'
import { Runs, runKey, type Run } from './take.ts'
import { join } from 'node:path'

const SHOP: QueueProject = { id: 'p1', name: 'my-shop', path: '/work/my-shop' }
const CRM: QueueProject = { id: 'p2', name: 'crm', path: '/work/crm' }
const AT = Date.parse('2026-12-15T09:32:00Z')
const ok = { mark: '✓', reasons: ['git, gh, Claude Code, Docker — на месте'] }

/** A reason of exactly `n` characters (Cyrillic: one character each). */
const long = (n: number) => 'тесты рабочего места пошли бы в базу основной копии; '.repeat(10).slice(0, n)

/** The plugin's storage as the verdicts use it. */
function storeOf(initial: Record<string, unknown> = {}) {
  const map = new Map<string, unknown>(Object.entries(initial))
  return { map, get: async (k: string) => map.get(k) ?? null, set: async (k: string, v: unknown) => void map.set(k, JSON.parse(JSON.stringify(v))) }
}

test('a verdict of the agent of one project: «Компьютер», «MCP-серверы», «Проект» — kept with its time and the project', () => {
  const parsed = parseVerdict(
    {
      computer: { mark: '✗', reasons: ['Docker не отвечает: в основной копии есть файл Compose'] },
      mcp: { mark: '⚠', reasons: ['figma не подключается в проекте'] },
      project: {
        project: '/work/my-shop/',
        mark: '✗',
        reasons: [
          { mark: '✗', text: 'Docker не отвечает', source: 'компьютер' },
          { mark: '✗', text: '  нет подготовки\nрабочего места ', source: 'проект' },
          { mark: '⚠', text: 'Boost смотрит в основную копию', source: 'проект', intended: true }
        ]
      }
    },
    SHOP,
    AT,
    'linux'
  )
  assert.ok('verdict' in parsed, JSON.stringify(parsed))
  const v = parsed.verdict
  assert.equal(v.at, AT)
  assert.deepEqual(v.computer, { mark: 'bad', reasons: ['Docker не отвечает: в основной копии есть файл Compose'] })
  assert.deepEqual(v.mcp, { mark: 'warn', reasons: ['figma не подключается в проекте'] })
  assert.deepEqual([v.project.projectId, v.project.name, v.project.path, projectMark(v.project), projectReady(v.project)], ['p1', 'my-shop', '/work/my-shop', 'bad', false])
  assert.deepEqual(v.project.reasons, [
    { mark: 'bad', text: 'Docker не отвечает', source: 'computer' },
    { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' },
    { mark: 'warn', text: 'Boost смотрит в основную копию', source: 'project', intended: true }
  ])
  // ✗ holds the tasks of my-shop; the card is not folded.
  assert.equal(holding(v).length, 2)
  assert.deepEqual(holding(null), [])
  assert.equal(verdictReady(v), false)
  // ✓ everywhere, ⚠ only «так задумано» in «Проект»: ready, the card folds; a ⚠ of «MCP-серверы» does not fold it.
  const ready: Verdict = { ...v, computer: { mark: 'ok', reasons: ['…'] }, mcp: { mark: 'ok', reasons: ['…'] }, project: { ...v.project, reasons: [v.project.reasons[2]] } }
  assert.equal(verdictReady(ready), true)
  assert.equal(verdictReady({ ...ready, mcp: { mark: 'warn', reasons: ['…'] } }), false)
  assert.equal(verdictReady({ ...ready, project: { ...ready.project, reasons: [{ mark: 'warn', text: 'нет task-rules.md', source: 'project' }] } }), false)
  // The name of the project is enough too; a row without `project` is this project's.
  for (const named of ['my-shop', undefined]) {
    const again = parseVerdict({ computer: ok, mcp: ok, project: { ...(named ? { project: named } : {}), mark: '✓', reasons: [] } }, SHOP, AT, 'linux')
    assert.ok('verdict' in again, JSON.stringify(again))
  }
  // What the storage holds reads back as it was; anything else is no verdict.
  assert.deepEqual(verdictOf(JSON.parse(JSON.stringify(v))), v)
  for (const other of [null, 1, 'x', {}, { ...v, computer: null }, { ...v, project: { projectId: 'p1' } }, { ...v, project: undefined }]) assert.equal(verdictOf(other), null)
})

test('each reason at most 200 characters, the limit per reason; a reason of exactly 200 passes', () => {
  const two = parseVerdict(
    { computer: ok, mcp: ok, project: { mark: '✗', reasons: [{ mark: '✗', text: long(REASON_MAX), source: 'проект' }, { mark: '⚠', text: long(REASON_MAX), source: 'проект' }] } },
    SHOP,
    AT,
    'linux'
  )
  assert.ok('verdict' in two, JSON.stringify(two))
  assert.deepEqual(two.verdict.project.reasons.map((r) => [...r.text].length), [200, 200])
  const over = parseVerdict(
    { computer: { mark: '✓', reasons: [long(REASON_MAX + 1)] }, mcp: ok, project: { mark: '⚠', reasons: [{ mark: '⚠', text: long(201), source: 'проект' }] } },
    SHOP,
    AT,
    'linux'
  )
  assert.ok('problems' in over)
  assert.ok(over.problems.some((p) => p.startsWith('computer.reasons[0]: причина длиннее 200 знаков (201)')), over.problems.join('\n'))
  assert.ok(over.problems.some((p) => p.startsWith('project.reasons[0].text: причина длиннее 200 знаков (201)')), over.problems.join('\n'))
})

test('#132: the row of another project is refused with the reason — `project` naming it, a list `projects` of 0.3.8–0.3.9 — and so are marks, sources, «так задумано» and data in a reason', () => {
  const other = parseVerdict({ computer: ok, mcp: ok, project: { project: 'crm', mark: '✓', reasons: [] } }, SHOP, AT, 'linux')
  assert.ok('problems' in other)
  assert.deepEqual(other.problems, ['project.project: «crm» — строка другого проекта: проверка только проекта my-shop (/work/my-shop), строки других проектов в итог не пишутся'])
  const list = parseVerdict(
    { computer: ok, mcp: ok, project: { mark: '✓', reasons: [] }, projects: [{ project: '/work/my-shop', mark: '✓', reasons: [] }, { project: '/work/crm', mark: '✓', reasons: [] }] },
    SHOP,
    AT,
    'linux'
  )
  assert.ok('problems' in list)
  assert.deepEqual(list.problems, ['projects: строки других проектов (/work/crm) — проверка только проекта my-shop: строки других проектов в итог не пишутся'])
  const own = parseVerdict({ computer: ok, mcp: ok, projects: [{ project: 'my-shop', mark: '✓', reasons: [] }] }, SHOP, AT, 'linux')
  assert.ok('problems' in own)
  assert.ok(own.problems.includes('projects: итог — только проекта my-shop: его строка — project, а не список projects'), own.problems.join('\n'))
  const bad = parseVerdict(
    {
      computer: { mark: 'ok?', reasons: [] },
      mcp: { mark: '⚠', reasons: ['DB_PASSWORD=секрет в .env'] },
      project: { mark: '✓', reasons: [{ mark: '✗', text: 'нет подготовки', source: 'сервер' }, { mark: '✗', text: 'пишет на admin@example.test', source: 'проект', intended: true }] }
    },
    SHOP,
    AT,
    'linux'
  )
  assert.ok('problems' in bad)
  const text = bad.problems.join('\n')
  for (const part of [
    'computer.mark: отметка — «✓», «⚠» или «✗»',
    'computer.reasons: одна или несколько причин',
    'mcp.reasons[0]: в причине значение переменной (.env)',
    'project.reasons[0].source: источник причины — «проект» или «компьютер»',
    'project.reasons[1].intended: «так задумано» бывает только у ⚠',
    'project.reasons[1].text: в причине адрес почты',
    'project.mark: строка «Проект» — ✗, пока у неё есть причина ✗'
  ])
    assert.ok(text.includes(part), `${part}\n---\n${text}`)
  const more = parseVerdict(
    { computer: { mark: '✓', reasons: ['gh вошёл: ghp_abcdefghij1234567890'] }, mcp: { mark: '✓', reasons: ['позвонить +7 701 123 45 67'] }, project: { mark: '⚠', reasons: [] } },
    SHOP,
    AT,
    'linux'
  )
  assert.ok('problems' in more)
  const again = more.problems.join('\n')
  for (const part of ['computer.reasons[0]: в причине токен или ключ', 'mcp.reasons[0]: в причине номер телефона', 'project.mark: ⚠ — нужна хотя бы одна причина ⚠'])
    assert.ok(again.includes(part), `${part}\n---\n${again}`)
  assert.ok('problems' in parseVerdict(null, SHOP, AT, 'linux'))
  assert.ok('problems' in parseVerdict({ computer: ok, mcp: ok }, SHOP, AT, 'linux'))
})

/** A parsed verdict of `project` with the reasons of its row. */
function checked(project: QueueProject, reasons: { mark: string; text: string; source: string; intended?: boolean }[], at = AT): Verdict {
  const mark = reasons.some((r) => r.mark === '✗') ? '✗' : reasons.some((r) => r.mark === '⚠') ? '⚠' : '✓'
  const parsed = parseVerdict({ computer: ok, mcp: ok, project: { mark, reasons } }, project, at, 'linux')
  if (!('verdict' in parsed)) throw new Error(parsed.problems.join('\n'))
  return parsed.verdict
}

test('#132: each project its own verdict on this computer — two checks one after another keep both, a new check replaces only its project\'s; two writes at once lose none', async () => {
  const store = storeOf()
  const shop = checked(SHOP, [{ mark: '✗', text: 'нет подготовки рабочего места', source: 'проект' }])
  const crm = checked(CRM, [], AT + 60_000)
  await updateVerdict(store, 'p1', () => shop)
  await updateVerdict(store, 'p2', () => crm)
  assert.deepEqual(await readVerdicts(store), { p1: shop, p2: crm })
  assert.deepEqual(store.map.get(READINESS_KEY), { version: 2, projects: { p1: shop, p2: crm } })
  // A new check of my-shop: crm stays as it was.
  const again = checked(SHOP, [], AT + 120_000)
  await updateVerdict(store, 'p1', () => again)
  assert.deepEqual(await readVerdict(store, 'p1'), again)
  assert.deepEqual(await readVerdict(store, 'p2'), crm)
  assert.equal(await readVerdict(store, 'p9'), null)
  // Two writes at once (a check of crm, a merge in my-shop): both kept.
  const later = checked(CRM, [{ mark: '⚠', text: 'нет task-rules.md', source: 'проект' }], AT + 180_000)
  await Promise.all([updateVerdict(store, 'p2', () => later), updateVerdict(store, 'p1', (v) => (v ? { ...v, preparing: { number: 47, at: AT } } : undefined))])
  assert.deepEqual(await readVerdict(store, 'p2'), later)
  assert.deepEqual((await readVerdict(store, 'p1'))?.preparing, { number: 47, at: AT })
  // A value of another shape is no verdict; a project entry under another id is left out.
  assert.deepEqual(verdictsOf({ version: 2, projects: { p2: shop } }), {})
  assert.deepEqual(verdictsOf(null), {})
})

test('#132: the verdict of 0.3.8–0.3.9 — one for the computer — is split on the first read: each project its row with «Компьютер», «MCP-серверы» and the time; the next write keeps it split', async () => {
  const old = oldVerdict(AT) as { computer: unknown; mcp: unknown; projects: unknown[] }
  const split = verdictsOf(old)
  assert.deepEqual(Object.keys(split).sort(), ['p1', 'p2', 'p3'])
  for (const v of Object.values(split)) {
    assert.equal(v.at, AT)
    assert.deepEqual(v.computer, old.computer)
    assert.deepEqual(v.mcp, old.mcp)
  }
  assert.deepEqual(split.p1.project, old.projects[0])
  assert.deepEqual(split.p2.project, old.projects[1])
  // A write of one project keeps the others, now split.
  const store = storeOf({ [READINESS_KEY]: old })
  await updateVerdict(store, 'p2', () => checked(CRM, [], AT + 60_000))
  const kept = store.map.get(READINESS_KEY) as { version: number; projects: Record<string, Verdict> }
  assert.equal(kept.version, 2)
  assert.deepEqual(Object.keys(kept.projects).sort(), ['p1', 'p2', 'p3'])
  assert.deepEqual(kept.projects.p1, split.p1)
  // A change that changes nothing still splits it.
  const other = storeOf({ [READINESS_KEY]: old })
  assert.equal(await fixReadiness(other, 'p9', 41, AT + 60_000), false)
  assert.equal((other.map.get(READINESS_KEY) as { version: number }).version, 2)
})

test('#132: the merge of a task agent:readiness fixes the reasons «проект» after the check — ✗ and ⚠ —, never a ⚠ «так задумано», those «компьютер», the rows «Компьютер» and «MCP-серверы»; «✗ снят» only when it fixed a ✗', async () => {
  const verdict: Verdict = {
    at: AT,
    computer: { mark: 'bad', reasons: ['Docker не отвечает'] },
    mcp: { mark: 'warn', reasons: ['figma не подключается'] },
    project: {
      projectId: 'p1',
      name: 'my-shop',
      path: '/work/my-shop',
      reasons: [
        { mark: 'bad', text: 'Docker не отвечает', source: 'computer' },
        { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' },
        { mark: 'warn', text: 'нет task-rules.md', source: 'project' },
        { mark: 'warn', text: 'Boost смотрит в основную копию', source: 'project', intended: true }
      ]
    }
  }
  // A merge before the check: the check saw what it changed.
  assert.equal(fixedByMerge(verdict, 41, AT - 60_000), null)
  const fixed = fixedByMerge(verdict, 41, AT + 3600_000)!
  assert.deepEqual(fixed.project.reasons, [
    { mark: 'bad', text: 'Docker не отвечает', source: 'computer' },
    { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project', fixedBy: 41, fixedAt: AT + 3600_000 },
    { mark: 'warn', text: 'нет task-rules.md', source: 'project', fixedBy: 41, fixedAt: AT + 3600_000 },
    { mark: 'warn', text: 'Boost смотрит в основную копию', source: 'project', intended: true }
  ])
  assert.deepEqual([fixed.computer, fixed.mcp], [verdict.computer, verdict.mcp])
  // Still ✗ by its computer: its ordinary tasks wait.
  assert.equal(projectMark(fixed.project), 'bad')
  assert.deepEqual(holding(fixed).map((r) => r.text), ['Docker не отвечает'])
  assert.equal(fixedBad(fixed, 41), true)
  assert.deepEqual(lastFixedBad(fixed), { number: 41, at: AT + 3600_000 })
  // Nothing more to fix: no change.
  assert.equal(fixedByMerge(fixed, 42, AT + 7200_000), null)
  // Only a ⚠ fixed: no «✗ снят».
  const warn = fixedByMerge({ ...verdict, project: { ...verdict.project, reasons: [verdict.project.reasons[2]] } }, 43, AT + 60_000)!
  assert.equal(projectMark(warn.project), 'ok')
  assert.equal(fixedBad(warn, 43), false)
  assert.equal(lastFixedBad(warn), null)
  // In the storage: once; another project is not touched.
  const crm = checked(CRM, [{ mark: '✗', text: 'нет подготовки', source: 'проект' }])
  const store = storeOf({ [READINESS_KEY]: { version: 2, projects: { p1: verdict, p2: crm } } })
  assert.equal(await fixReadiness(store, 'p1', 41, AT + 3600_000), true)
  assert.equal(await fixReadiness(store, 'p1', 41, AT + 3600_000), false)
  assert.deepEqual(await readVerdict(store, 'p1'), fixed)
  assert.deepEqual(await readVerdict(store, 'p2'), crm)
  assert.equal(await fixReadiness(storeOf(), 'p1', 41, AT), false)
})

test('#132: the task of the preparation the card names — the open task agent:readiness of the queue, or the one the check enqueued until the queue lists it', async () => {
  const v = checked(SHOP, [{ mark: '✗', text: 'нет подготовки', source: 'проект' }])
  assert.equal(preparingTask([48, 47], AT, v), 47)
  assert.equal(preparingTask([], AT, v), null)
  assert.equal(preparingTask(null, null, v), null)
  const store = storeOf({ [READINESS_KEY]: { version: 2, projects: { p1: { ...v, awaiting: { terminalId: 't', workspaceId: 'w', since: AT } } } } })
  assert.equal(await preparingBy(store, 'p1', 47, AT + 1000), true)
  const enqueued = (await readVerdict(store, 'p1'))!
  assert.equal(enqueued.awaiting, undefined)
  assert.deepEqual(enqueued.preparing, { number: 47, at: AT + 1000 })
  // Not listed yet by a read made a moment later; a read well after it without the task: closed — the button returns.
  assert.equal(preparingTask([], AT + 2000, enqueued), 47)
  assert.equal(preparingTask(null, null, enqueued), 47)
  assert.equal(preparingTask([], AT + 1000 + PREPARING_SETTLE_MS, enqueued), null)
  assert.equal(await preparingBy(store, 'p9', 47, AT), false)
})

// --- the taking of tasks -----------------------------------------------------------------------------------------------

const MAIN = '/work/my-shop'
const PROJECT = { id: 'p1', name: 'my-shop', path: MAIN }
const NOW = Date.parse('2026-12-15T10:30:00Z')
const BODY = 'Кнопка.\n\n## Готово, когда\n\n- Есть кнопка.\n'
const taskFile = (n: number) => join(MAIN, '.git', 'agent-queue', `issue-${n}`, 'task.md')

function github(issues: GhIssue[], config = configOf('plugin')): FakeGitHub {
  const gh = fakeGitHub({ files: { [`${MAIN}/.agent-queue/config.json`]: config } })
  gh.git = fakeGit({ [MAIN]: config })
  gh.issues = issues
  return gh
}

function computer(gh: FakeGitHub, storage = new Map<string, unknown>()) {
  const o = fakeOrca({ storage })
  const runs = new Runs(o.orca, gh.sys, {
    now: () => NOW,
    fetch: async () => ({ status: 404, text: async () => '' }),
    changed: () => undefined,
    wait: async () => undefined
  })
  o.branch = (projectId, name) => runs.branchFor(projectId, name)
  o.launchHook = (event) => runs.launches.apply(event)
  return { o, runs, storage }
}

const readOf = (gh: FakeGitHub) => ({ issues: gh.issues.filter((i) => !gh.closed.has(i.number)), states: {} as Record<number, string>, login: gh.login, at: NOW })
/** The worker's read of the queue as GitHub answered it then: a copy, the label changes after it not in it. */
const listed = (gh: FakeGitHub): ReturnType<typeof readOf> => JSON.parse(JSON.stringify(readOf(gh)))
const round = (c: ReturnType<typeof computer>, gh: FakeGitHub, read = readOf(gh)) => c.runs.round(PROJECT, read, () => mayTakeNew(gh.sys, c.o.orca.storage, PROJECT, NOW))
const labels = (gh: FakeGitHub, n: number) => gh.issues.find((i) => i.number === n)!.labels.map((l) => l.name).sort()
const stored = (...verdicts: Verdict[]) => new Map<string, unknown>([[READINESS_KEY, { version: 2, projects: Object.fromEntries(verdicts.map((v) => [v.project.projectId, v])) }]])

/** The verdict the agent saves through queue.readiness, with my-shop's reasons (by default none). */
function verdict(reasons: { mark: string; text: string; source: string }[], at = NOW - 3600_000, project: QueueProject = PROJECT): Verdict {
  return checked(project, reasons, at)
}

test('a project with ✗ on this computer takes only its tasks agent:readiness here, the next by number; ⚠, ✓, no check and the ✗ of another project take as before', async () => {
  const issues = () => [issue(44, 'Письмо о доставке', [LABEL_QUEUED], { body: BODY }), issue(47, 'Рабочее место для ИИ', [LABEL_QUEUED, LABEL_READINESS], { body: BODY })]
  // ✗: #44 waits, #47 agent:readiness is taken.
  let gh = github(issues())
  let c = computer(gh, stored(verdict([{ mark: '✗', text: 'нет подготовки рабочего места', source: 'проект' }])))
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED])
  assert.deepEqual(labels(gh, 47), [LABEL_QUEUED, LABEL_ACTIVE, LABEL_READINESS].sort())
  assert.deepEqual(c.o.callsOf('workspace.create').map((p) => p.name), ['agent-issue-47'])
  // Nothing else is taken while the ✗ stands, under any limit.
  assert.equal(await round(c, gh), false)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED])
  // No check here, ✓, a ⚠, a ✗ of crm only — the queue as before: #44 first by its number.
  for (const storage of [new Map<string, unknown>(), stored(verdict([])), stored(verdict([{ mark: '⚠', text: 'нет task-rules.md', source: 'проект' }])), stored(verdict([{ mark: '✗', text: 'нет подготовки', source: 'проект' }], NOW, CRM))]) {
    gh = github(issues())
    c = computer(gh, storage)
    assert.equal(await round(c, gh), true)
    assert.deepEqual(labels(gh, 44), [LABEL_QUEUED, LABEL_ACTIVE].sort(), JSON.stringify([...storage]))
  }
})

test('two reasons ✗ — «проект» and «компьютер»: the merge of the task agent:readiness fixes only the first, ordinary tasks wait until a new check where Docker answers', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [LABEL_QUEUED], { body: BODY })])
  const c = computer(
    gh,
    stored(
      verdict([
        { mark: '✗', text: 'Docker не отвечает', source: 'компьютер' },
        { mark: '✗', text: 'нет подготовки рабочего места', source: 'проект' }
      ])
    )
  )
  assert.equal(await round(c, gh), false)
  // Task #47 agent:readiness merged (on this computer or another: both fix the verdict the same way, plugin/deliver.ts
  // and plugin/worker.ts).
  const store = { get: async (k: string) => c.storage.get(k) ?? null, set: async (k: string, v: unknown) => void c.storage.set(k, v) }
  assert.equal(await fixReadiness(store, 'p1', 47, NOW - 60_000), true)
  const after = (await readVerdict(store, 'p1'))!
  assert.deepEqual(after.project.reasons.map((r) => [r.text, r.source, r.fixedBy ?? null]), [
    ['Docker не отвечает', 'computer', null],
    ['нет подготовки рабочего места', 'project', 47]
  ])
  // Docker still «not answering» for this computer: #44 waits.
  assert.equal(await round(c, gh), false)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED])
  // A new check, Docker answers: the new verdict replaces the old one, and #44 is taken — no restart of Orca.
  for (const [k, v] of stored(verdict([], NOW))) c.storage.set(k, v)
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED, LABEL_ACTIVE].sort())
})

test('#132: no command of the full tests in the base branch — no computer takes the ordinary tasks of a project with code, its task agent:readiness goes on; the command written — as before', async () => {
  const noCommand = configOf('plugin', { tests: { full: '' } })
  const issues = () => [issue(44, 'Письмо о доставке', [LABEL_QUEUED], { body: BODY }), issue(45, 'Скидка', [LABEL_QUEUED], { body: BODY })]
  let gh = github(issues(), noCommand)
  let c = computer(gh)
  assert.equal(await round(c, gh), false)
  assert.deepEqual([labels(gh, 44), labels(gh, 45)], [[LABEL_QUEUED], [LABEL_QUEUED]])
  assert.equal(c.o.callsOf('workspace.create').length, 0)
  // Its task «Рабочее место для ИИ» is taken, whatever its number.
  gh = github([...issues(), issue(47, 'Рабочее место для ИИ', [LABEL_QUEUED, LABEL_READINESS], { body: BODY })], noCommand)
  c = computer(gh)
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 47), [LABEL_QUEUED, LABEL_ACTIVE, LABEL_READINESS].sort())
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED])
  // Merged with the command: the base branch names it, the ordinary tasks go as before.
  gh.git!.baseConfig[MAIN] = configOf('plugin')
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED, LABEL_ACTIVE].sort())
})

test('#132: an empty project without the command — two computers, one list of two free tasks: exactly one starts, the one that lost reads the queue again; the second waits on both while the first is in progress; ✗ «проект» does not hold it; its assignment prepares the project; merged with the command — «Задач одновременно» as before', async () => {
  const empty = configOf('plugin', { tests: undefined, plugin: { queue: 'plugin', agent: 'claude', max_in_progress: 2, github_language: 'ru' } })
  const gh = github([issue(44, 'Каталог товаров', [LABEL_QUEUED], { body: BODY }), issue(45, 'Корзина', [LABEL_QUEUED], { body: BODY })], empty)
  gh.git!.baseFiles[MAIN] = ['README.md', '.agent-queue/config.json']
  // A ✗ «проект» of an old check: it holds no first task of an empty project; a ✗ of the computer would.
  const held = verdict([{ mark: '✗', text: 'нет подготовки рабочего места', source: 'проект' }])
  const one = computer(gh, stored(held))
  const two = computer(gh, stored(held))
  const list = listed(gh)
  // Both read the queue before either took a task.
  const taken = await Promise.all([round(one, gh, list), round(two, gh, list)])
  // Each says to read the queue again: the one that took a task, and the one whose claim lost — it never takes #45 from the old list.
  assert.deepEqual(taken, [true, true])
  assert.equal(one.o.callsOf('workspace.create').length + two.o.callsOf('workspace.create').length, 1)
  assert.deepEqual([...one.o.callsOf('workspace.create'), ...two.o.callsOf('workspace.create')].map((p) => p.name), ['agent-issue-44'])
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED, LABEL_ACTIVE].sort())
  assert.deepEqual(labels(gh, 45), [LABEL_QUEUED])
  // Read again: #44 in progress — #45 waits on both computers.
  assert.deepEqual(await Promise.all([round(one, gh), round(two, gh)]), [false, false])
  assert.deepEqual(labels(gh, 45), [LABEL_QUEUED])
  // The run and the assignment of the first task: it prepares the project.
  const winner = one.o.callsOf('workspace.create').length === 1 ? one : two
  const run = (await winner.runs.get('p1', 44)) as Run
  assert.equal(run.prepares, true)
  const task = gh.files[taskFile(44)]
  assert.ok(task.includes('## The first task of an empty project: the workspace for AI, the tests and their command'), task)
  assert.ok(task.includes('put the command that runs them into `tests.full` of `.agent-queue/config.json`'), task)
  assert.ok(task.includes('`.agent-queue/task-rules.md` included'), task)
  assert.ok(task.includes('ask the person in this terminal — never choose it yourself'), task)
  assert.deepEqual(winner.storage.get(runKey('p1', 44)) !== undefined, true)
  // A ✗ of this computer holds it, as any task.
  const gh2 = github([issue(44, 'Каталог товаров', [LABEL_QUEUED], { body: BODY })], empty)
  gh2.git!.baseFiles[MAIN] = ['README.md']
  const docker = computer(gh2, stored(verdict([{ mark: '✗', text: 'Docker не отвечает', source: 'компьютер' }])))
  assert.equal(await round(docker, gh2), false)
  assert.deepEqual(labels(gh2, 44), [LABEL_QUEUED])
  // #44 merged with the command: the base branch names it — two at a time, as «Задач одновременно» says.
  gh.closed.add(44)
  gh.git!.baseConfig[MAIN] = configOf('plugin', { plugin: { queue: 'plugin', agent: 'claude', max_in_progress: 2, github_language: 'ru' } })
  gh.issues.push(issue(46, 'Оплата', [LABEL_QUEUED], { body: BODY }))
  const fresh = computer(gh)
  assert.equal(await round(fresh, gh), true)
  assert.equal(await round(fresh, gh), true)
  assert.deepEqual([labels(gh, 45), labels(gh, 46)], [
    [LABEL_QUEUED, LABEL_ACTIVE].sort(),
    [LABEL_QUEUED, LABEL_ACTIVE].sort()
  ])
  const second = (await fresh.runs.get('p1', 45)) as Run
  assert.equal(second.prepares, undefined)
})
