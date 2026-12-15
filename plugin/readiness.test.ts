// `orca plugin test`: «Готовность к работе ИИ» (task #125) — the verdict of the agent of the check as the plugin reads
// and keeps it (plugin/readiness.ts): ✓, ⚠ or ✗ with reasons of at most 200 characters each, without values of .env and
// data of the projects, each reason of a project with its kind and its source; a project with ✗ takes on this computer
// only its tasks labelled agent:readiness (plugin/take.ts), a project with ⚠ or ✓ or not checked works as before; the
// merge of a task agent:readiness fixes the reasons ✗ of the source «проект» only — a project with ✗ «Docker не
// отвечает · компьютер» and ✗ «нет подготовки» keeps its ordinary tasks waiting until a new check. GitHub and Orca are
// stand-ins (plugin/fixtures/github.ts, plugin/fixtures/orca.ts); the projects, issues and reasons are invented.
import { assert, test } from 'orca/testing'
import { configOf, fakeGit, fakeGitHub, issue, type FakeGitHub } from './fixtures/github.ts'
import { fakeOrca } from './fixtures/orca.ts'
import { LABEL_ACTIVE, LABEL_QUEUED, mayTakeNew, type GhIssue } from './queue.ts'
import {
  LABEL_READINESS,
  READINESS_KEY,
  REASON_MAX,
  allReady,
  fixReadiness,
  fixedByMerge,
  holding,
  parseVerdict,
  projectMark,
  projectReady,
  readVerdict,
  verdictOf,
  type QueueProject,
  type Verdict
} from './readiness.ts'
import { Runs } from './take.ts'

const SHOP: QueueProject = { id: 'p1', name: 'my-shop', path: '/work/my-shop' }
const CRM: QueueProject = { id: 'p2', name: 'crm', path: '/work/crm' }
const AT = Date.parse('2026-12-15T09:32:00Z')
const ok = { mark: '✓', reasons: ['git, gh, Claude Code, Docker — на месте'] }

/** A reason of exactly `n` characters (Cyrillic: one character each). */
const long = (n: number) => 'тесты рабочего места пошли бы в базу основной копии; '.repeat(10).slice(0, n)

test('a verdict of the agent: the computer, the MCP servers, a row for each project — kept with its time, in the order of the projects', () => {
  const parsed = parseVerdict(
    {
      computer: { mark: '✗', reasons: ['Docker не отвечает: мешает my-shop'] },
      mcp: { mark: '⚠', reasons: ['figma не подключается в crm'] },
      projects: [
        { project: 'crm', mark: '⚠', reasons: [{ mark: '⚠', text: 'Boost смотрит в основную копию', source: 'проект', intended: true }] },
        {
          project: '/work/my-shop/',
          mark: '✗',
          reasons: [
            { mark: '✗', text: 'Docker не отвечает', source: 'компьютер' },
            { mark: '✗', text: '  нет подготовки\nрабочего места ', source: 'проект' }
          ]
        }
      ]
    },
    [SHOP, CRM],
    AT,
    'linux'
  )
  assert.ok('verdict' in parsed, JSON.stringify(parsed))
  const v = parsed.verdict
  assert.equal(v.at, AT)
  assert.deepEqual(v.computer, { mark: 'bad', reasons: ['Docker не отвечает: мешает my-shop'] })
  assert.deepEqual(v.mcp, { mark: 'warn', reasons: ['figma не подключается в crm'] })
  assert.deepEqual(
    v.projects.map((p) => [p.projectId, p.name, p.path, projectMark(p), projectReady(p)]),
    [
      ['p1', 'my-shop', '/work/my-shop', 'bad', false],
      ['p2', 'crm', '/work/crm', 'warn', true]
    ]
  )
  assert.deepEqual(v.projects[0].reasons, [
    { mark: 'bad', text: 'Docker не отвечает', source: 'computer' },
    { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' }
  ])
  assert.deepEqual(v.projects[1].reasons, [{ mark: 'warn', text: 'Boost смотрит в основную копию', source: 'project', intended: true }])
  // ✗ holds the tasks of my-shop, the ⚠ «так задумано» of crm holds nothing; the computer is ✗: the card is not folded.
  assert.equal(holding(v, 'p1').length, 2)
  assert.deepEqual(holding(v, 'p2'), [])
  assert.deepEqual(holding(v, 'p9'), [])
  assert.deepEqual(holding(null, 'p1'), [])
  assert.equal(allReady(v), false)
  assert.equal(allReady({ ...v, computer: { mark: 'ok', reasons: ['…'] }, mcp: { mark: 'ok', reasons: ['…'] }, projects: [v.projects[1]] }), true)
  // What the storage holds reads back as it was; anything else is no verdict.
  assert.deepEqual(verdictOf(JSON.parse(JSON.stringify(v))), v)
  for (const other of [null, 1, 'x', {}, { ...v, computer: null }, { ...v, projects: [{ projectId: 'p1' }] }]) assert.equal(verdictOf(other), null)
})

test('each reason at most 200 characters, the limit per reason; a reason of exactly 200 passes', () => {
  const projects = [SHOP]
  const two = parseVerdict(
    { computer: ok, mcp: ok, projects: [{ project: SHOP.path, mark: '✗', reasons: [{ mark: '✗', text: long(REASON_MAX), source: 'проект' }, { mark: '⚠', text: long(REASON_MAX), source: 'проект' }] }] },
    projects,
    AT,
    'linux'
  )
  assert.ok('verdict' in two, JSON.stringify(two))
  assert.deepEqual(two.verdict.projects[0].reasons.map((r) => [...r.text].length), [200, 200])
  const over = parseVerdict(
    { computer: { mark: '✓', reasons: [long(REASON_MAX + 1)] }, mcp: ok, projects: [{ project: SHOP.path, mark: '✓', reasons: [{ mark: '⚠', text: long(201), source: 'проект' }] }] },
    projects,
    AT,
    'linux'
  )
  assert.ok('problems' in over)
  assert.ok(over.problems.some((p) => p.startsWith('computer.reasons[0]: причина длиннее 200 знаков (201)')), over.problems.join('\n'))
  assert.ok(over.problems.some((p) => p.startsWith('projects[0].reasons[0].text: причина длиннее 200 знаков (201)')), over.problems.join('\n'))
})

test('a verdict that is not one is refused with what to fix: marks, sources, «так задумано», a project missing or unknown, data in a reason', () => {
  const bad = parseVerdict(
    {
      computer: { mark: 'ok?', reasons: [] },
      mcp: { mark: '⚠', reasons: ['DB_PASSWORD=секрет в .env'] },
      projects: [
        { project: '/work/blog', mark: '✓', reasons: [] },
        { project: 'my-shop', mark: '✓', reasons: [{ mark: '✗', text: 'нет подготовки', source: 'сервер' }, { mark: '✗', text: 'пишет на admin@example.test', source: 'проект', intended: true }] }
      ]
    },
    [SHOP, CRM],
    AT,
    'linux'
  )
  assert.ok('problems' in bad)
  const text = bad.problems.join('\n')
  for (const part of [
    'computer.mark: отметка — «✓», «⚠» или «✗»',
    'computer.reasons: одна или несколько причин',
    'mcp.reasons[0]: в причине значение переменной (.env)',
    'projects[0].project: «/work/blog» — не проект очереди этой Orca',
    'projects[1].reasons[0].source: источник причины — «проект» или «компьютер»',
    'projects[1].reasons[1].intended: «так задумано» бывает только у ⚠',
    'projects[1].reasons[1].text: в причине адрес почты',
    'projects[1].mark: строка проекта — ✗, пока у него есть причина ✗',
    'projects: нет строк проектов очереди crm (/work/crm)'
  ])
    assert.ok(text.includes(part), `${part}\n---\n${text}`)
  // A token, a phone number; a ⚠ row without a ⚠ reason; the same project twice.
  const more = parseVerdict(
    {
      computer: { mark: '✓', reasons: ['gh вошёл: ghp_abcdefghij1234567890'] },
      mcp: { mark: '✓', reasons: ['позвонить +7 701 123 45 67'] },
      projects: [
        { project: 'my-shop', mark: '⚠', reasons: [] },
        { project: '/work/my-shop', mark: '✓', reasons: [] },
        { project: 'crm', mark: '✓', reasons: [] }
      ]
    },
    [SHOP, CRM],
    AT,
    'linux'
  )
  assert.ok('problems' in more)
  const again = more.problems.join('\n')
  for (const part of ['computer.reasons[0]: в причине токен или ключ', 'mcp.reasons[0]: в причине номер телефона', 'projects[0].mark: ⚠ — нужна хотя бы одна причина ⚠', 'projects[1].project: my-shop — вторая строка того же проекта'])
    assert.ok(again.includes(part), `${part}\n---\n${again}`)
  assert.ok('problems' in parseVerdict(null, [SHOP], AT, 'linux'))
})

test('the merge of a task agent:readiness fixes the reasons ✗ of the source «проект» after the check, never those «компьютер», never a ⚠', async () => {
  const verdict: Verdict = {
    at: AT,
    computer: { mark: 'bad', reasons: ['Docker не отвечает'] },
    mcp: { mark: 'ok', reasons: ['все подключаются'] },
    projects: [
      {
        projectId: 'p1',
        name: 'my-shop',
        path: '/work/my-shop',
        reasons: [
          { mark: 'bad', text: 'Docker не отвечает', source: 'computer' },
          { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' },
          { mark: 'warn', text: 'нет task-rules.md', source: 'project' }
        ]
      },
      { projectId: 'p2', name: 'crm', path: '/work/crm', reasons: [{ mark: 'bad', text: 'нет подготовки', source: 'project' }] }
    ]
  }
  // A merge before the check: the check saw what it changed.
  assert.equal(fixedByMerge(verdict, 'p1', 41, AT - 60_000), null)
  const fixed = fixedByMerge(verdict, 'p1', 41, AT + 3600_000)!
  assert.deepEqual(fixed.projects[0].reasons, [
    { mark: 'bad', text: 'Docker не отвечает', source: 'computer' },
    { mark: 'bad', text: 'нет подготовки рабочего места', source: 'project', fixedBy: 41, fixedAt: AT + 3600_000 },
    { mark: 'warn', text: 'нет task-rules.md', source: 'project' }
  ])
  // Still ✗ by its computer: its ordinary tasks wait. crm is not touched.
  assert.equal(projectMark(fixed.projects[0]), 'bad')
  assert.deepEqual(holding(fixed, 'p1').map((r) => r.text), ['Docker не отвечает'])
  assert.deepEqual(fixed.projects[1], verdict.projects[1])
  // Nothing more to fix: no change.
  assert.equal(fixedByMerge(fixed, 'p1', 42, AT + 7200_000), null)
  // In the storage: once.
  const store = new Map<string, unknown>([[READINESS_KEY, verdict]])
  const storage = { get: async (k: string) => store.get(k) ?? null, set: async (k: string, v: unknown) => void store.set(k, v) }
  assert.equal(await fixReadiness(storage, 'p1', 41, AT + 3600_000), true)
  assert.equal(await fixReadiness(storage, 'p1', 41, AT + 3600_000), false)
  assert.deepEqual(await readVerdict(storage), fixed)
  assert.equal(await fixReadiness({ get: async () => null, set: async () => undefined }, 'p1', 41, AT), false)
})

// --- the taking of tasks -----------------------------------------------------------------------------------------------

const MAIN = '/work/my-shop'
const PROJECT = { id: 'p1', name: 'my-shop', path: MAIN }
const NOW = Date.parse('2026-12-15T10:30:00Z')
const BODY = 'Кнопка.\n\n## Готово, когда\n\n- Есть кнопка.\n'

function github(issues: GhIssue[]): FakeGitHub {
  const config = configOf('plugin')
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
const round = (c: ReturnType<typeof computer>, gh: FakeGitHub) => c.runs.round(PROJECT, readOf(gh), () => mayTakeNew(gh.sys, c.o.orca.storage, PROJECT, NOW))
const labels = (gh: FakeGitHub, n: number) => gh.issues.find((i) => i.number === n)!.labels.map((l) => l.name).sort()

/** The verdict the agent saves through queue.readiness, with my-shop's reasons ✗ (by default none). */
function verdict(reasons: { mark: string; text: string; source: string }[], at = NOW - 3600_000): Verdict {
  const parsed = parseVerdict(
    { computer: ok, mcp: ok, projects: [{ project: MAIN, mark: reasons.length > 0 ? '✗' : '✓', reasons }] },
    [PROJECT],
    at,
    'linux'
  )
  if (!('verdict' in parsed)) throw new Error(parsed.problems.join('\n'))
  return parsed.verdict
}

test('a project with ✗ on this computer takes only its tasks agent:readiness here, the next by number; ⚠, ✓ and no check take as before', async () => {
  const issues = () => [issue(44, 'Письмо о доставке', [LABEL_QUEUED], { body: BODY }), issue(47, 'Рабочее место для ИИ', [LABEL_QUEUED, LABEL_READINESS], { body: BODY })]
  // ✗: #44 waits, #47 agent:readiness is taken.
  let gh = github(issues())
  let c = computer(gh, new Map<string, unknown>([[READINESS_KEY, verdict([{ mark: '✗', text: 'нет подготовки рабочего места', source: 'проект' }])]]))
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED])
  assert.deepEqual(labels(gh, 47), [LABEL_QUEUED, LABEL_ACTIVE, LABEL_READINESS].sort())
  assert.deepEqual(c.o.callsOf('workspace.create').map((p) => p.name), ['agent-issue-47'])
  // Nothing else is taken while the ✗ stands, under any limit.
  assert.equal(await round(c, gh), false)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED])
  // No check here, ✓, a ⚠ — the queue as before: #44 first by its number.
  for (const stored of [null, verdict([]), { ...verdict([]), projects: [{ ...verdict([]).projects[0], reasons: [{ mark: 'warn' as const, text: 'нет task-rules.md', source: 'project' as const }] }] }]) {
    gh = github(issues())
    c = computer(gh, new Map<string, unknown>(stored ? [[READINESS_KEY, stored]] : []))
    assert.equal(await round(c, gh), true)
    assert.deepEqual(labels(gh, 44), [LABEL_QUEUED, LABEL_ACTIVE].sort(), JSON.stringify(stored))
  }
  // The ✗ of another project holds nothing here.
  gh = github(issues())
  const other = verdict([{ mark: '✗', text: 'нет подготовки', source: 'проект' }])
  other.projects[0] = { ...other.projects[0], projectId: 'p9' }
  c = computer(gh, new Map<string, unknown>([[READINESS_KEY, other]]))
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED, LABEL_ACTIVE].sort())
})

test('two reasons ✗ — «проект» and «компьютер»: the merge of the task agent:readiness fixes only the first, ordinary tasks wait until a new check where Docker answers', async () => {
  const gh = github([issue(44, 'Письмо о доставке', [LABEL_QUEUED], { body: BODY })])
  const c = computer(
    gh,
    new Map<string, unknown>([
      [
        READINESS_KEY,
        verdict([
          { mark: '✗', text: 'Docker не отвечает', source: 'компьютер' },
          { mark: '✗', text: 'нет подготовки рабочего места', source: 'проект' }
        ])
      ]
    ])
  )
  assert.equal(await round(c, gh), false)
  // Task #47 agent:readiness merged (on this computer or another: both fix the verdict the same way, plugin/deliver.ts
  // and plugin/worker.ts).
  const store = { get: async (k: string) => c.storage.get(k) ?? null, set: async (k: string, v: unknown) => void c.storage.set(k, v) }
  assert.equal(await fixReadiness(store, 'p1', 47, NOW - 60_000), true)
  const after = (await readVerdict(store))!
  assert.deepEqual(after.projects[0].reasons.map((r) => [r.text, r.source, r.fixedBy ?? null]), [
    ['Docker не отвечает', 'computer', null],
    ['нет подготовки рабочего места', 'project', 47]
  ])
  // Docker still «not answering» for this computer: #44 waits.
  assert.equal(await round(c, gh), false)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED])
  // A new check, Docker answers: the new verdict replaces the old one, and #44 is taken — no restart of Orca.
  c.storage.set(READINESS_KEY, verdict([], NOW))
  assert.equal(await round(c, gh), true)
  assert.deepEqual(labels(gh, 44), [LABEL_QUEUED, LABEL_ACTIVE].sort())
})
