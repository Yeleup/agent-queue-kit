// `orca plugin test`: the rule of the queue as a file (plugin/rulefile.ts) — what the plugin writes into a project when
// its MCP server does not reach Claude — goes where `agent-queue rules` of the kit puts its own: a block between the
// kit's markers in CLAUDE.md and AGENTS.md, or for a project with Laravel Boost the guideline file and the same section
// in Boost's frame of both files. The rest of each file stays; a project the kit leads and broken markers are refused.
import { assert, test } from 'orca/testing'
import { join } from 'node:path'
import { KIT_BLOCK, project, read } from './fixtures/world.ts'
import { readProject } from './projectdir.ts'
import { BEGIN, BOOST_SECTION, END, GUIDELINE, kitRule, writeRuleFiles } from './rulefile.ts'
import { RULE_MARK, ruleText } from './rule.ts'
import { QueueError } from './run.ts'

const FILE_RULE_PARTS = [
  RULE_MARK,
  'was not available',
  'call `queue.rule`',
  '`gh issue list --repo example-owner/example-shop --label agent --state open`',
  '`gh issue create --repo example-owner/example-shop --label agent',
  '«Codex не проверял: MCP-сервер недоступен»',
  '## Picture of a task',
  '«Утверждаю»',
  '## Готово, когда',
  '«сразу»',
  '«сделай сам»',
  'No customer data in issues.'
]

test('the file rule: the same order of the work, the list and the task through gh, no Codex review («Codex не проверял: MCP-сервер недоступен»)', async () => {
  const p = await project()
  try {
    const text = ruleText((await readProject(p.main))!, 'file')
    for (const part of FILE_RULE_PARTS) assert.ok(text.includes(part), `the file rule names ${part}`)
    assert.ok(!text.includes('`queue.review` with'), 'no review tool without the server')
  } finally {
    await p.remove()
  }
})

test('files: blocks between the kit\'s markers in CLAUDE.md and AGENTS.md, the rest of each file kept; the same rule again changes nothing', async () => {
  const p = await project({ files: { 'CLAUDE.md': '# My project\n\nOwn notes.\n' } })
  try {
    const proj = (await readProject(p.main))!
    assert.deepEqual(await writeRuleFiles(proj), { written: ['CLAUDE.md', 'AGENTS.md'], unchanged: [] })
    const claude = (await read(join(p.main, 'CLAUDE.md')))!
    assert.ok(claude.startsWith('# My project\n\nOwn notes.\n\n'))
    assert.ok(claude.includes(`${BEGIN}\n${RULE_MARK}\n`))
    assert.ok(claude.endsWith(`${END}\n`))
    const agents = (await read(join(p.main, 'AGENTS.md')))!
    assert.equal(agents, `${BEGIN}\n${ruleText(proj, 'file')}\n${END}\n`)
    assert.deepEqual(await writeRuleFiles(proj), { written: [], unchanged: ['CLAUDE.md', 'AGENTS.md'] })
    assert.equal(await read(join(p.main, 'CLAUDE.md')), claude)
    assert.equal(await kitRule(proj), false)
  } finally {
    await p.remove()
  }
})

test('files: an older block of the plugin is replaced in place, the text around it kept', async () => {
  const old = `# Top\n\n${BEGIN}\n${RULE_MARK}\nan older text\n${END}\n\n## Bottom\n`
  const p = await project({ files: { 'CLAUDE.md': old, 'AGENTS.md': old } })
  try {
    const proj = (await readProject(p.main))!
    assert.deepEqual((await writeRuleFiles(proj)).written, ['CLAUDE.md', 'AGENTS.md'])
    const text = (await read(join(p.main, 'CLAUDE.md')))!
    assert.equal(text, `# Top\n\n${BEGIN}\n${ruleText(proj, 'file')}\n${END}\n\n## Bottom\n`)
  } finally {
    await p.remove()
  }
})

test('boost: the guideline file, and the section inside Boost\'s frame of CLAUDE.md and AGENTS.md', async () => {
  const framed = '# Project\n\n<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost text.\n</laravel-boost-guidelines>\n'
  const p = await project({
    config: { repo: 'example-owner/example-shop', entry_rule: 'boost', plugin: { queue: 'plugin' } },
    files: { 'CLAUDE.md': framed }
  })
  try {
    const proj = (await readProject(p.main))!
    assert.deepEqual((await writeRuleFiles(proj)).written, [GUIDELINE, 'CLAUDE.md', 'AGENTS.md'])
    const rule = ruleText(proj, 'file')
    assert.equal(await read(join(p.main, GUIDELINE)), `${rule}\n`)
    const claude = (await read(join(p.main, 'CLAUDE.md')))!
    assert.ok(claude.includes(`Boost text.\n${BOOST_SECTION}\n\n${RULE_MARK}`))
    assert.ok(claude.endsWith('</laravel-boost-guidelines>\n'))
    const agents = (await read(join(p.main, 'AGENTS.md')))!
    assert.ok(agents.startsWith(`<laravel-boost-guidelines>\n${BOOST_SECTION}\n\n${RULE_MARK}`))
    assert.deepEqual((await writeRuleFiles(proj)).written, [])
  } finally {
    await p.remove()
  }
})

test('a project the bash kit leads — the kit\'s rule in its files, or no mark of the plugin in its config — is never written; broken markers are refused and the file stays as it was', async () => {
  const kit = await project({ files: { 'CLAUDE.md': `# Project\n\n${KIT_BLOCK}\n` } })
  const broken = await project({ files: { 'CLAUDE.md': `${BEGIN}\nno end marker\n`, 'AGENTS.md': '' } })
  try {
    const kitProject = (await readProject(kit.main))!
    assert.equal(await kitRule(kitProject), true)
    await assert.rejects(() => writeRuleFiles(kitProject), (e) => e instanceof QueueError && /ведёт bash-кит/.test(e.message))
    assert.equal(await read(join(kit.main, 'CLAUDE.md')), `# Project\n\n${KIT_BLOCK}\n`)
    assert.equal(await read(join(kit.main, 'AGENTS.md')), null)
    const unmarked = await project({ config: { repo: 'example-owner/old-shop' } })
    await assert.rejects(async () => writeRuleFiles((await readProject(unmarked.main))!), (e) => e instanceof QueueError && /ведёт bash-кит/.test(e.message))
    assert.equal(await read(join(unmarked.main, 'CLAUDE.md')), null)
    await unmarked.remove()
    const brokenProject = (await readProject(broken.main))!
    await assert.rejects(() => writeRuleFiles(brokenProject), (e) => e instanceof QueueError && /метки блока agent-queue/.test(e.message))
    assert.equal(await read(join(broken.main, 'CLAUDE.md')), `${BEGIN}\nno end marker\n`)
  } finally {
    await kit.remove()
    await broken.remove()
  }
})
