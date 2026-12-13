// `orca plugin test`: the rule of the queue in the files of a project (plugin/rulefile.ts) — the short block of the
// plugin, word for word as the approved picture of task #94 shows it, between the markers in CLAUDE.md and AGENTS.md,
// or for a project with Laravel Boost in the guideline file and in Boost's frame of both files; the begin markers of
// earlier versions recognised, the text around the block kept; the full copy of the rule (v1) found where it is left;
// a project the kit leads told apart; broken markers refused. Names and texts are invented.
import { assert, test } from 'orca/testing'
import { KIT_BLOCK, project } from './fixtures/world.ts'
import { readProject } from './projectdir.ts'
import { RULE_MARK, SHORT_MARK, SHORT_RULE, ruleText } from './rule.ts'
import {
  BEGIN,
  BOOST_SECTION,
  END,
  GUIDELINE,
  KIT_BEGIN,
  boostSection,
  fileBlock,
  kitRule,
  ledByKit,
  oldCopies,
  ruleEdits,
  ruleFiles,
  ruleTexts,
  withBoostSection
} from './rulefile.ts'
import { QueueError } from './run.ts'

/** The block «Станет» of the section «Правило в проектах» of the approved picture, as it is there. */
const PICTURE_BLOCK = `<!-- agent-queue:begin (the Orca plugin Agent Queue writes this block) -->
<!-- agent-queue plugin rule v2 -->
# Agent Task Queue

Code changes of this project go through its queue of agent tasks, led by the Orca plugin «Agent Queue». When the user asks for a code change (feature, bug fix, refactoring, migration, UI change), call \`queue.rule\` — a tool of the plugin's MCP server \`agent-queue\` — with \`project\`, the absolute path of this checkout, and follow the rule it returns.

Without the tools of \`agent-queue\` in this session, put nothing into the queue in another way: tell the user that the queue works in a session started by Orca with the plugin «Agent Queue» on. «Сделай сам» or «без очереди»: the change is made in this session, without the queue.

The agent of a queue task follows its task, not this rule.
<!-- agent-queue:end -->`

const FRAMED = '# Project\n\n<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost text.\n</laravel-boost-guidelines>\n'

test('the short block is the one of the picture, word for word, with its markers', () => {
  assert.equal(`${BEGIN}\n${SHORT_RULE}\n${END}`, PICTURE_BLOCK)
  assert.equal(SHORT_RULE.split('\n')[0], SHORT_MARK)
  // The block sends Claude to the server; the whole rule (v1) stays the answer of `queue.rule`.
  assert.ok(!SHORT_RULE.includes(RULE_MARK))
})

test('files: the short block appended after the text of each file, a missing file created; the same block again changes nothing', () => {
  const edits = ruleEdits('files', SHORT_RULE, { 'CLAUDE.md': '# My project\n\nOwn notes.\n', 'AGENTS.md': null })
  assert.deepEqual(edits, [
    { file: 'CLAUDE.md', text: `# My project\n\nOwn notes.\n\n${PICTURE_BLOCK}\n` },
    { file: 'AGENTS.md', text: `${PICTURE_BLOCK}\n` }
  ])
  assert.deepEqual(ruleEdits('files', SHORT_RULE, { 'CLAUDE.md': edits[0].text, 'AGENTS.md': edits[1].text }), [])
})

test('files: a block under the kit\'s begin marker (the kit\'s rule, or the full copy of the plugin before 0.2.0) is replaced in place', () => {
  const kit = `# Top\n\n${KIT_BEGIN}\n<!-- agent-queue rule v12 -->\nthe kit's rule\n${END}\n\n## Bottom\n`
  const copy = `# Top\n\n${KIT_BEGIN}\n${RULE_MARK}\nthe full copy\n${END}\n\n## Bottom\n`
  const edits = ruleEdits('files', SHORT_RULE, { 'CLAUDE.md': kit, 'AGENTS.md': copy })
  assert.deepEqual(edits.map((e) => e.file), ['CLAUDE.md', 'AGENTS.md'])
  for (const e of edits) assert.equal(e.text, `# Top\n\n${PICTURE_BLOCK}\n\n## Bottom\n`)
  // Any begin marker of the block is read as one: the block of a file is the text between it and the end marker.
  assert.equal(fileBlock(copy, 'AGENTS.md'), `${RULE_MARK}\nthe full copy`)
  assert.equal(fileBlock(`${BEGIN}\nx\n${END}\n`, 'CLAUDE.md'), 'x')
})

test('boost: the guideline file holds the block\'s text, and the section inside Boost\'s frame of CLAUDE.md and AGENTS.md', () => {
  const edits = ruleEdits('boost', SHORT_RULE, { [GUIDELINE]: null, 'CLAUDE.md': FRAMED, 'AGENTS.md': null })
  assert.deepEqual(edits.map((e) => e.file), [GUIDELINE, 'CLAUDE.md', 'AGENTS.md'])
  assert.equal(edits[0].text, `${SHORT_RULE}\n`)
  assert.ok(edits[1].text.includes(`Boost text.\n${BOOST_SECTION}\n\n${SHORT_MARK}`))
  assert.ok(edits[1].text.endsWith('</laravel-boost-guidelines>\n'))
  assert.ok(edits[2].text.startsWith(`<laravel-boost-guidelines>\n${BOOST_SECTION}\n\n${SHORT_MARK}`))
  const texts = { [GUIDELINE]: edits[0].text, 'CLAUDE.md': edits[1].text, 'AGENTS.md': edits[2].text }
  assert.deepEqual(ruleEdits('boost', SHORT_RULE, texts), [])
  assert.equal(boostSection(edits[1].text)?.trim(), SHORT_RULE)
  assert.deepEqual(ruleFiles('boost'), [GUIDELINE, 'CLAUDE.md', 'AGENTS.md'])
  assert.deepEqual(ruleFiles('files'), ['CLAUDE.md', 'AGENTS.md'])
})

test('the full copy of the rule (v1) is found in each file that holds it, and only there', () => {
  const copy = (before: string) => `${before}${KIT_BEGIN}\n${RULE_MARK}\n# Agent Task Queue\n\nThe full rule.\n${END}\n`
  assert.deepEqual(oldCopies('files', { 'CLAUDE.md': copy('# Notes\n\n'), 'AGENTS.md': copy('') }), ['CLAUDE.md', 'AGENTS.md'])
  assert.deepEqual(oldCopies('files', { 'CLAUDE.md': copy(''), 'AGENTS.md': `${PICTURE_BLOCK}\n` }), ['CLAUDE.md'])
  assert.deepEqual(oldCopies('files', { 'CLAUDE.md': `${PICTURE_BLOCK}\n`, 'AGENTS.md': null }), [])
  assert.deepEqual(oldCopies('files', { 'CLAUDE.md': `${KIT_BLOCK}\n`, 'AGENTS.md': '# Notes\n' }), [])
  // Boost: the guideline itself, and the section of each file.
  const rule = `${RULE_MARK}\n# Agent Task Queue\n\nThe full rule.`
  const framed = withBoostSection(FRAMED, rule)
  assert.deepEqual(oldCopies('boost', { [GUIDELINE]: `${rule}\n`, 'CLAUDE.md': framed, 'AGENTS.md': FRAMED }), [GUIDELINE, 'CLAUDE.md'])
  assert.deepEqual(oldCopies('boost', { [GUIDELINE]: `${SHORT_RULE}\n`, 'CLAUDE.md': withBoostSection(FRAMED, SHORT_RULE), 'AGENTS.md': null }), [])
  assert.throws(() => oldCopies('files', { 'CLAUDE.md': `${BEGIN}\nno end marker\n`, 'AGENTS.md': null }), (e: unknown) => e instanceof QueueError && /метки блока agent-queue/.test((e as Error).message))
})

test('the texts of the rule files of a main checkout: each file of the entry rule, null when missing', async () => {
  const p = await project({ files: { 'CLAUDE.md': '# Notes\n' } })
  try {
    assert.deepEqual(await ruleTexts(p.main, 'files'), { 'CLAUDE.md': '# Notes\n', 'AGENTS.md': null })
    assert.deepEqual(await ruleTexts(p.main, 'boost'), { [GUIDELINE]: null, 'CLAUDE.md': '# Notes\n', 'AGENTS.md': null })
  } finally {
    await p.remove()
  }
})

test('a project the kit leads — the kit\'s rule in its files, or no mark of the plugin in its config — is told apart; broken markers are refused', async () => {
  const kit = await project({ files: { 'CLAUDE.md': `# Project\n\n${KIT_BLOCK}\n` } })
  const plugged = await project({ files: { 'CLAUDE.md': `# Project\n\n${PICTURE_BLOCK}\n` } })
  const unmarked = await project({ config: { repo: 'example-owner/old-shop' } })
  const broken = await project({ files: { 'CLAUDE.md': `${BEGIN}\nno end marker\n` } })
  try {
    const kitProject = (await readProject(kit.main))!
    assert.deepEqual([await kitRule(kitProject), await ledByKit(kitProject)], [true, true])
    const pluggedProject = (await readProject(plugged.main))!
    assert.deepEqual([await kitRule(pluggedProject), await ledByKit(pluggedProject)], [false, false])
    assert.equal(await ledByKit((await readProject(unmarked.main))!), true)
    await assert.rejects(async () => kitRule((await readProject(broken.main))!), (e) => e instanceof QueueError && /метки блока agent-queue/.test(e.message))
    // The whole rule `queue.rule` gives starts with its own mark, not the short block's.
    assert.equal(ruleText(pluggedProject).split('\n')[0], RULE_MARK)
  } finally {
    await kit.remove()
    await plugged.remove()
    await unmarked.remove()
    await broken.remove()
  }
})
