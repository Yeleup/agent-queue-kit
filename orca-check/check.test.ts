import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { assert, test } from 'orca/testing'
import { bodyProblems } from '../plugin/github.ts'
import { pictureSectionOf } from '../plugin/review.ts'
import { readTask } from '../plugin/sections.ts'
import { main } from './check.mjs'
import { filesOf } from './releases.mjs'
import { broken, idea, second, trialOf } from './samples.ts'
import { readState } from './state.mjs'

const HOUR = 3600_000
const MIRROR = 'https://github.com/stablyai/orca-community-mirror.git'

/** GitHub, the owner's Orca and the trial, all invented: what each command would have asked outside. */
class Outside {
  now = Date.parse('2026-12-24T05:00:00Z')
  orca = ['1.4.330']
  installed: string | null = '0.3.15'
  silent = false
  open: { number: number; title: string }[] = []
  merged: Record<number, { oid: string; version: string }> = {}
  catalog = { ref: 'refs/tags/yeleup/agent-queue-kit/0.3.15', url: MIRROR }
  projects = ['agent-queue-kit', 'shop']
  result: object = trialOf()
  trials: { orca: string; plugin: string }[] = []
  notices: string[][] = []
  said: string[] = []
  constructor(readonly dir: string) {}

  run = async (file: string, args: string[]) => {
    const ok = (value: unknown) => ({ code: 0, stdout: typeof value === 'string' ? value : JSON.stringify(value), stderr: '' })
    const line = [file, ...args].join(' ')
    if (file === 'notify-send') return this.notices.push(args), ok('')
    if (this.silent) return { code: 1, stdout: '', stderr: 'error connecting to api.github.com' }
    if (line.includes('/releases?')) return ok(this.orca.map((v) => ({ tag_name: `v${v}`, assets: Object.values(filesOf(process.arch)).map((name) => ({ name, state: 'uploaded' })) })))
    if (line.includes('plugin list')) return ok({ ok: true, result: { plugins: this.installed ? [{ pluginKey: 'yeleup.agent-queue', version: this.installed }] : [] } })
    if (line.includes('repo list')) return ok({ ok: true, result: { repos: this.projects.map((displayName) => ({ displayName })) } })
    if (line.includes('orca-catalog.json')) return ok({ plugins: [{ id: 'yeleup.agent-queue', source: this.catalog }] })
    if (line.includes('issue list')) return ok(this.open)
    if (line.includes('issue view')) return ok(this.open.some((t) => t.number === Number(args[2])) ? 'OPEN\n' : 'CLOSED\n')
    if (line.includes('pr list')) {
      const m = this.merged[Number(/agent\/issue-([0-9]+)/.exec(line)?.[1])]
      return ok(m ? [{ mergeCommit: { oid: m.oid }, mergedAt: '2026-12-24T07:00:00Z' }] : [])
    }
    const commit = /orca-plugin\.json\?ref=(\S+)/.exec(line)?.[1]
    if (commit) return ok({ version: Object.values(this.merged).find((m) => m.oid === commit)?.version })
    throw new Error(`not expected: ${line}`)
  }

  async do(...args: string[]): Promise<{ code: number; text: string }> {
    const lines: string[] = []
    const deps = {
      run: this.run,
      cli: 'orca-ide',
      now: () => this.now,
      dir: this.dir,
      env: {},
      trial: async ({ orca, plugin, out }: { orca: string; plugin: string; out: string }) => {
        this.trials.push({ orca, plugin })
        if (this.result) await writeFile(out, JSON.stringify({ ...this.result, orca, plugin }))
      }
    }
    const code = await main(args, deps, (t: string) => lines.push(t))
    return { code, text: lines.join('\n') }
  }

  /** The steps up to `plan`, with these findings. */
  async findings(value: object) {
    const file = join(this.dir, 'findings.json')
    await writeFile(file, JSON.stringify(value))
    return this.do('plan', file)
  }
  merge(issue: number, oid: string, version: string) {
    this.open = this.open.filter((t) => t.number !== issue)
    this.merged[issue] = { oid, version }
  }
}

const scene = (name: string, play: (o: Outside) => Promise<void>) =>
  test(name, async () => {
    const dir = await mkdtemp(join(tmpdir(), 'orca-check-'))
    try {
      await play(new Outside(dir))
    } finally {
      await rm(dir, { recursive: true, force: true })
    }
  })

scene('all ✓ and nothing found: one answer «можно ставить», no page, no question, and the version is not checked again', async (o) => {
  assert.deepEqual(await o.do('reason'), { code: 0, text: 'вышла Orca 1.4.330 — агент проверяет' })
  await o.do('begin')
  assert.equal((await o.do('reason')).code, 1, 'one check at a time')
  assert.equal((await o.do('begin')).code, 1)
  assert.equal((await o.do('trial')).code, 0)
  assert.deepEqual(o.trials, [{ orca: '1.4.330', plugin: 'v0.3.15' }])
  assert.match((await o.findings({ broken: [], ideas: [] })).text, /страница не нужна/)
  const { text } = await o.do('answer')
  assert.match(text, /Вопросов нет/)
  assert.match(text, /● \*\*Orca 1\.4\.330: можно ставить\*\*\n\nПроба: 8 из 8\. Чинить и улучшать нечего\./)
  assert.match(text, /Проверено на плагине 0\.3\.15\./)
  assert.doesNotMatch(text, /Картина|AskUserQuestion|#[0-9]/)
  assert.deepEqual(o.notices, [], "Orca's own notification is the only one")
  o.now += 30 * 24 * HOUR
  assert.deepEqual(await o.do('reason'), { code: 1, text: 'нового нет — агент не запускался' })
})

scene('GitHub does not answer: nothing is changed, the next try is an hour later', async (o) => {
  o.silent = true
  const r = await o.do('reason')
  assert.equal(r.code, 2)
  assert.match(r.text, /GitHub не ответил|Orca не ответил/)
  o.silent = false
  assert.equal((await o.do('reason')).code, 0)
})

scene('a trial that did not come to its end: «не проверял», not counted, tried again', async (o) => {
  o.result = { version: '0.3.15', notTested: 'проба шла дольше часа' }
  await o.do('begin')
  const r = await o.do('trial')
  assert.equal(r.code, 2)
  assert.match(r.text, /Orca 1\.4\.330: не проверял\*\*\nПричина: проба шла дольше часа\. Попробую снова через час\./)
  const state = await readState(o.dir)
  assert.equal(state.tested, null)
  o.now += HOUR
  assert.equal((await o.do('reason')).code, 0)
  // Died without a word: the same.
  o.result = null as never
  await o.do('begin')
  assert.match((await o.do('trial')).text, /не проверял/)
})

scene('a breakage with a plain repair: in the queue at once, the answer names its number, the ideas are asked', async (o) => {
  o.result = trialOf([8])
  await o.do('begin')
  assert.equal((await o.do('trial')).code, 1)
  const plan = await o.findings({ broken: [broken()], ideas: [idea(), second()] })
  assert.match(plan.text, /queue\.enqueue с kit: true/)
  const body = await readFile(join(o.dir, 'repair.md'), 'utf8')
  assert.deepEqual(bodyProblems(body), [])
  // No answer before the repair is in the queue and the page is published.
  assert.equal((await o.do('answer')).code, 3)
  o.open = [{ number: 151, title: 'починка' }]
  const page = await o.do('enqueued', '151')
  assert.match(page.text, /pages/)
  assert.match((await o.do('answer')).text, /не опубликована/)
  await o.do('shown', 'https://share.example/a/1', 'id1', '2027-01-23T10:00:00Z')
  const { text } = await o.do('answer')
  assert.match(text, /Orca 1\.4\.330: пока не ставь\*\*\n\nПроба: 7 из 8\.\n\n\*\*Сломалось:\*\* Рабочее место не убирается после слияния — новая Orca ждёт подтверждения удаления\.\nУже чиню: задача #151\. Напишу, когда можно ставить\.\n\n\*\*Можно улучшить:\*\* 2 идеи\.\n\nКартина: https:\/\/share\.example\/a\/1/)
  assert.match(text, /1\. Улучшение 1 · «Ждёт тебя» на телефоне: утверждаю\?\n {2}2\. Улучшение 2 · Причина остановки агента: утверждаю\?/)
  assert.deepEqual(o.notices, [['-a', 'Orca', 'Orca 1.4.330: пока не ставь', 'Поломка уже чинится · 2 идеи ждут тебя']])
  // Waiting for the owner holds nobody.
  o.orca = ['1.4.331', '1.4.330']
  o.now += 25 * HOUR
  assert.equal((await o.do('reason')).code, 0)
})

scene('the only repair needs consent: the same answer with a question instead of a number', async (o) => {
  o.result = trialOf([8])
  await o.do('begin')
  await o.do('trial')
  const plan = await o.findings({ broken: [broken({ touches: ['access'] })], ideas: [] })
  assert.doesNotMatch(plan.text, /queue\.enqueue/)
  await o.do('shown', 'https://share.example/a/1', 'id1')
  const { text } = await o.do('answer')
  assert.match(text, /пока не ставь/)
  assert.match(text, /Проба: 7 из 8/)
  assert.match(text, /новая Orca ждёт подтверждения удаления\.\nПочинку пока не ставлю в очередь: починка меняет доступ плагина\. Нужно твоё слово\./)
  assert.match(text, /1\. Починка · Рабочее место не убирается после слияния: починка меняет доступ плагина, утверждаю\?/)
  assert.doesNotMatch(text, /#[0-9]|чиню|чинится/)
  assert.deepEqual(o.notices[0].slice(2), ['Orca 1.4.330: пока не ставь', '1 починка ждёт тебя'])
  assert.deepEqual((await readState(o.dir)).repairs, [])
  // Approved: the ordinary way; its merge then goes the way of every repair.
  const reply = await o.do('reply', '1.4.330', '1', 'approve')
  assert.match(reply.text, /Сначала queue\.review/)
  assert.deepEqual(bodyProblems(await readFile(join(o.dir, 'pages', '1.4.330', 'task-1-body.md'), 'utf8')), [])
  o.open = [{ number: 160, title: 'x' }]
  await o.do('queued', '1.4.330', '1', '160')
  o.merge(160, 'c9', '0.4.0')
  assert.match((await o.do('reason')).text, /починка #160 влита — проба на коммите слияния/)
})

scene('two breakages, the repair of one changes the access: only the other is in the queue, only it has a number', async (o) => {
  o.result = trialOf([2, 8])
  await o.do('begin')
  await o.do('trial')
  const plan = await o.findings({ broken: [broken({ key: 'setup', title: 'Подготовка не идёт', cause: 'Orca просит право', lines: [2], touches: ['access'] }), broken()], ideas: [] })
  assert.match(plan.text, /Нужно слово владельца: «Подготовка не идёт» — починка меняет доступ плагина/)
  const body = await readFile(join(o.dir, 'repair.md'), 'utf8')
  assert.match(body, /Рабочее место не убирается/)
  assert.doesNotMatch(body, /\*\*Подготовка не идёт\*\*/)
  await o.do('enqueued', '#151')
  await o.do('shown', 'https://share.example/a/1', 'id1')
  const { text } = await o.do('answer')
  assert.match(text, /- Рабочее место не убирается после слияния — [^\n]* Уже чиню: задача #151\./)
  assert.match(text, /- Подготовка не идёт — Orca просит право\. Нужно твоё слово: починка меняет доступ плагина\./)
  assert.equal(text.match(/#[0-9]+/g)?.length, 1)
  assert.match(text, /1\. Починка · Подготовка не идёт: починка меняет доступ плагина, утверждаю\?/)
  assert.deepEqual(o.notices[0].slice(2), ['Orca 1.4.330: пока не ставь', 'Поломка уже чинится · 1 починка ждёт тебя'])
  const html = await readFile(join(o.dir, 'pages', '1.4.330', 'index.html'), 'utf8')
  assert.equal(html.match(/уже чинится · #151/g)?.length, 1)
  assert.equal(html.match(/>ждёт твоего слова</g)?.length, 1)
  assert.deepEqual((await readState(o.dir)).repairs.map((r: { keys: string[] }) => r.keys), [['workspace-stays']])
})

/** A breakage told, its repair in the queue as #151 and merged as c1. */
async function repaired(o: Outside) {
  o.result = trialOf([8])
  await o.do('begin')
  await o.do('trial')
  await o.findings({ broken: [broken()], ideas: [] })
  await o.do('enqueued', '151')
  await o.do('shown', 'https://share.example/a/1', 'id1')
  await o.do('answer')
  o.merge(151, 'c1', '0.3.16')
  o.now += HOUR
}

scene('after the merge: the trial on its commit, the same Orca, the same day; 8 of 8 releases, «можно ставить» only once it stands', async (o) => {
  await repaired(o)
  o.orca = ['1.4.331', '1.4.330']
  assert.match((await o.do('reason')).text, /починка #151 влита — проба на коммите слияния/)
  await o.do('begin')
  assert.equal((await o.do('released', '0.3.16')).code, 3, 'no release before the trial')
  o.result = trialOf([], { version: '0.3.16' })
  assert.match((await o.do('trial')).text, /Дальше: выпуск 0\.3\.16/)
  assert.deepEqual(o.trials.at(-1), { orca: '1.4.330', plugin: 'c1' })
  assert.equal((await o.do('released', '0.3.17')).code, 3)
  const released = await o.do('released', '0.3.16')
  assert.equal(released.code, 0)
  assert.doesNotMatch(released.text, /можно ставить/)
  o.now += HOUR
  o.orca = ['1.4.330']
  assert.equal((await o.do('reason')).code, 1, 'the catalog does not give it yet')
  o.catalog = { ref: 'refs/tags/yeleup/agent-queue-kit/0.3.16', url: MIRROR }
  assert.match((await o.do('reason')).text, /обновить Orca владельца/)
  await o.do('begin')
  const early = await o.do('installed')
  assert.equal(early.code, 3)
  assert.match(early.text, /ещё не стоит/)
  o.installed = '0.3.16'
  const { text } = await o.do('installed')
  assert.match(text, /● \*\*Orca 1\.4\.330: можно ставить\*\*\n\nПочинка #151 влита, проба снова прошла: 8 из 8\./)
  assert.match(text, /Плагин 0\.3\.16 выпущен и уже стоит у тебя\.$/)
  assert.deepEqual((await readState(o.dir)).repairs, [])
  assert.equal((await o.do('reason')).code, 1)
})

scene('after the merge: not all 8 ✓ — no release, the answer still says «пока не ставь»', async (o) => {
  await repaired(o)
  await o.do('begin')
  assert.equal((await o.do('trial')).code, 1)
  assert.match((await o.do('released', '0.3.16')).text, /её не выпускают/)
  await o.findings({ broken: [broken()], ideas: [] })
  await o.do('enqueued', '153')
  await o.do('shown', 'https://share.example/a/2', 'id2')
  const { text } = await o.do('answer')
  assert.match(text, /пока не ставь\*\*\n\nПочинка #151 влита, но на Orca 1\.4\.330 плагин ещё не работает: версию не выпускаю\./)
  assert.equal((await o.do('reason')).code, 1, 'the same commit is not tried twice')
  o.merge(153, 'c2', '0.3.17')
  assert.match((await o.do('reason')).text, /починка #153 влита/)
})

scene('the access grew: the release waits for the word of the owner, and goes on after it', async (o) => {
  await repaired(o)
  await o.do('begin')
  o.result = trialOf()
  await o.do('trial')
  await o.do('asked')
  assert.equal((await o.do('reason')).code, 1)
  assert.equal((await o.do('released', '0.3.16')).code, 0)
  o.catalog = { ref: 'x/0.3.16', url: MIRROR }
  assert.match((await o.do('reason')).text, /обновить/)
})

scene('of two ideas one is approved, the other refused: only the first goes to the review and the queue; the refusal lasts', async (o) => {
  await o.do('begin')
  await o.do('trial')
  await o.findings({ broken: [], ideas: [idea(), second()] })
  await o.do('shown', 'https://share.example/a/1', 'id1', '2027-01-23T10:00:00Z')
  const { text } = await o.do('answer')
  assert.match(text, /Orca 1\.4\.330: можно ставить\*\*\n\nПроба: 8 из 8\. Чинить нечего\./)
  assert.deepEqual(o.notices[0].slice(2), ['Orca 1.4.330: можно ставить', '2 идеи ждут тебя'])

  const pages = join(o.dir, 'pages', '1.4.330')
  const html = await readFile(join(pages, 'index.html'), 'utf8')
  const no = await o.do('reply', '1.4.330', '2', 'refuse')
  assert.equal(no.text, '«Причина остановки агента» — не надо, больше не предложу')
  // A week later, in another session.
  o.now += 7 * 24 * HOUR
  assert.equal((await o.do('queued', '1.4.330', '1', '152')).code, 3, 'nothing is enqueued before «Утверждаю»')
  const yes = await o.do('reply', '1.4.330', '1', 'approve')
  assert.ok(yes.text.includes(`pages: ${pages}`))
  assert.ok(yes.text.indexOf('queue.review') < yes.text.indexOf('queue.enqueue'))
  assert.equal(await readFile(join(pages, 'index.html'), 'utf8'), html, 'the page the owner saw')

  const draft = await readFile(join(pages, 'task-1-draft.md'), 'utf8')
  const heading = pictureSectionOf(draft)
  assert.equal(heading, 'Улучшение 1 · «Ждёт тебя» на телефоне')
  const section = html.split('<details').find((d) => d.includes(`<h3>${heading}</h3>`)) as string
  const body = await readFile(join(pages, 'task-1-body.md'), 'utf8')
  assert.deepEqual(bodyProblems(body), [])
  const task = readTask(body)
  assert.deepEqual([task.picture?.link, task.picture?.id, task.picture?.expiry], ['https://share.example/a/1', 'id1', '2027-01-23T10:00:00Z'])
  assert.deepEqual([...section.matchAll(/<li>(.*?)<\/li>/g)].map((m) => m[1].replace(/<\/?code>/g, '`')), task.points, 'the points of its section are the points of the task')
  assert.doesNotMatch(body, /Причина остановки агента/)
  assert.equal(draft, `Раздел картины: «${heading}»\n\n${body}`)
  await assert.rejects(readFile(join(pages, 'task-2-draft.md')))
  assert.equal((await o.do('queued', '1.4.330', '1', '152')).text, '● В очереди: #152 «Ждёт тебя» на телефоне')

  // The next check: the refused one is not proposed, nor the one an open task has.
  o.open = [{ number: 152, title: 'Другое название' }]
  o.orca = ['1.4.331', '1.4.330']
  const begin = await o.do('begin')
  assert.match(begin.text, /Изменения Orca читай от 1\.4\.330 — прошлой проверенной — до 1\.4\.331/)
  assert.match(begin.text, /Владелец отказался \(не предлагать\): \n {2}why-stopped — Причина остановки агента/)
  await o.do('trial')
  const next = await o.findings({ broken: [], ideas: [idea(), second()] })
  assert.match(next.text, /Не предлагаю: «Причина остановки агента» — владелец отказался/)
  assert.match(next.text, /Не предлагаю: «Ждёт тебя» на телефоне — уже есть в открытой задаче #152/)
  assert.match((await o.do('answer')).text, /Вопросов нет/)
})

scene('a changed copy of the page is not what the owner approved: no draft', async (o) => {
  await o.do('begin')
  await o.do('trial')
  await o.findings({ broken: [], ideas: [idea()] })
  await o.do('shown', 'https://share.example/a/1', 'id1')
  await o.do('answer')
  await writeFile(join(o.dir, 'pages', '1.4.330', 'index.html'), '<!DOCTYPE html>')
  const r = await o.do('reply', '1.4.330', '1', 'approve')
  assert.equal(r.code, 3)
  assert.match(r.text, /изменена/)
})

scene('«Есть правки»: a new page with this question alone, the shown one stays as it is', async (o) => {
  await o.do('begin')
  await o.do('trial')
  await o.findings({ broken: [], ideas: [idea(), second()] })
  await o.do('shown', 'https://share.example/a/1', 'id1')
  await o.do('answer')
  const before = await readFile(join(o.dir, 'pages', '1.4.330', 'index.html'), 'utf8')
  await o.do('reply', '1.4.330', '2', 'changes')
  const file = join(o.dir, 'again.json')
  await writeFile(file, JSON.stringify({ ...second(), will: 'в панели: причина и кнопка' }))
  assert.match((await o.do('revise', '1.4.330', '2', file)).text, /Улучшение 1 · Причина остановки агента: утверждаю\?/)
  assert.equal(await readFile(join(o.dir, 'pages', '1.4.330', 'index.html'), 'utf8'), before)
  const html = await readFile(join(o.dir, 'pages', '1.4.330-2', 'index.html'), 'utf8')
  assert.match(html, /причина и кнопка/)
  assert.doesNotMatch(html, /на телефоне/)
  await o.do('published', '1.4.330-2', 'https://share.example/a/2', 'id2')
  await o.do('reply', '1.4.330-2', '1', 'approve')
  assert.match(await readFile(join(o.dir, 'pages', '1.4.330-2', 'task-1-body.md'), 'utf8'), /https:\/\/share\.example\/a\/2/)
})

scene('no plugin at the owner, no such command, a name of a project in the findings', async (o) => {
  o.installed = null
  assert.equal((await o.do('reason')).code, 1)
  assert.equal((await o.do('nothing')).code, 64)
  o.installed = '0.3.15'
  await o.do('begin')
  await o.do('trial')
  assert.match((await o.findings({ broken: [], ideas: [idea({ was: 'в shop вопрос не виден' })] })).text, /имя проекта «shop»/)
})
