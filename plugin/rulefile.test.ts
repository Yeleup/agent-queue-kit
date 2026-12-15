// `orca plugin test`: the rule of the queue in the files of a project (plugin/rulefile.ts) — since 0.3.6 the plugin
// writes nothing there and only takes rules out (task #122). The files are built the way earlier versions wrote them
// (plugin/fixtures/rules.ts: the short block word for word as the approved picture of task #94 shows it, between the
// markers in CLAUDE.md and AGENTS.md, or for a project with Laravel Boost in the guideline file and in Boost's frame of
// both files). The begin markers of every version recognised; a project the kit leads told apart; broken markers
// refused. Where the plugin's rule lies (the short block or the old full copy, per file, never the kit's rule) and
// where the kit's; the files without the one or the other — the block and the blank line before it out, the rest of
// the file as it was, a file left with nothing deleted; for Boost the guideline deleted, the section out of the frame,
// the frame out when nothing else is in it. Names and texts are invented.
import { assert, test } from 'orca/testing'
import { BEGIN, KIT_BEGIN, SHORT_MARK, SHORT_RULE, withBlock, withBoostSection } from './fixtures/rules.ts'
import { KIT_BLOCK, project } from './fixtures/world.ts'
import { readProject } from './projectdir.ts'
import { RULE_MARK, ruleText } from './rule.ts'
import {
  BOOST_SECTION,
  END,
  GUIDELINE,
  boostSection,
  brokenFile,
  brokenMarks,
  fileBlock,
  kitRemovals,
  kitRule,
  kitRuleFiles,
  kitRuleIn,
  ledByKit,
  ruleBlocks,
  ruleFiles,
  ruleRemovals,
  ruleTexts,
  withoutBlock,
  withoutBoostSection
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

test('the short block earlier versions wrote is the one of the picture, word for word, with its markers', () => {
  assert.equal(`${BEGIN}\n${SHORT_RULE}\n${END}`, PICTURE_BLOCK)
  assert.equal(SHORT_RULE.split('\n')[0], SHORT_MARK)
  // The block sent Claude to the server; the whole rule (v1) stays the answer of `queue.rule`.
  assert.ok(!SHORT_RULE.includes(RULE_MARK))
  assert.deepEqual(ruleFiles('boost'), [GUIDELINE, 'CLAUDE.md', 'AGENTS.md'])
  assert.deepEqual(ruleFiles('files'), ['CLAUDE.md', 'AGENTS.md'])
})

test('any begin marker opens a block: the kit\'s, the plugin\'s, the full copy under the kit\'s marker', () => {
  const copy = `# Top\n\n${KIT_BEGIN}\n${RULE_MARK}\nthe full copy\n${END}\n\n## Bottom\n`
  assert.equal(fileBlock(copy, 'AGENTS.md'), `${RULE_MARK}\nthe full copy`)
  assert.equal(fileBlock(`${BEGIN}\nx\n${END}\n`, 'CLAUDE.md'), 'x')
  assert.equal(fileBlock(`${KIT_BLOCK}\n`, 'CLAUDE.md')?.split('\n')[0], '<!-- agent-queue rule v12 -->')
  assert.equal(fileBlock('# Notes\n', 'CLAUDE.md'), null)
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

// --- «Убрать правило» (task #106) and the kit's rule at the move (task #122) ------------------------------------------

/** The full copy of the plugin's rule (v1) under the kit's begin marker, as versions before 0.2.0 wrote it. */
const V1_BLOCK = `${KIT_BEGIN}\n${RULE_MARK}\n# Agent Task Queue\n\nThe full rule.\n${END}`
const NOTES = '# My project\n\nOwn notes.\n'

test('where the plugin\'s rule lies: the short block or the old copy, per file; never the kit\'s rule; no files — nothing', () => {
  assert.deepEqual(ruleBlocks('files', { 'CLAUDE.md': `${NOTES}\n${PICTURE_BLOCK}\n`, 'AGENTS.md': `${V1_BLOCK}\n` }), [
    { file: 'CLAUDE.md', kind: 'short' },
    { file: 'AGENTS.md', kind: 'old' }
  ])
  // The block only in one file.
  assert.deepEqual(ruleBlocks('files', { 'CLAUDE.md': NOTES, 'AGENTS.md': `${PICTURE_BLOCK}\n` }), [{ file: 'AGENTS.md', kind: 'short' }])
  // No files, or files without a block.
  assert.deepEqual(ruleBlocks('files', { 'CLAUDE.md': null, 'AGENTS.md': null }), [])
  assert.deepEqual(ruleBlocks('files', { 'CLAUDE.md': NOTES, 'AGENTS.md': null }), [])
  // The kit's rule is the kit's: not the plugin's block, and told apart for the callers.
  const kit = { 'CLAUDE.md': `${NOTES}\n${KIT_BLOCK}\n`, 'AGENTS.md': null }
  assert.deepEqual([ruleBlocks('files', kit), kitRuleIn('files', kit)], [[], true])
  assert.equal(kitRuleIn('files', { 'CLAUDE.md': `${PICTURE_BLOCK}\n`, 'AGENTS.md': `${V1_BLOCK}\n` }), false)
  // Boost: the guideline itself and the section of each file.
  const framed = withBoostSection(FRAMED, SHORT_RULE)
  assert.deepEqual(ruleBlocks('boost', { [GUIDELINE]: `${SHORT_RULE}\n`, 'CLAUDE.md': framed, 'AGENTS.md': FRAMED }), [
    { file: GUIDELINE, kind: 'short' },
    { file: 'CLAUDE.md', kind: 'short' }
  ])
  assert.deepEqual(ruleBlocks('boost', { [GUIDELINE]: null, 'CLAUDE.md': FRAMED, 'AGENTS.md': null }), [])
  const v1 = `${RULE_MARK}\n# Agent Task Queue\n\nThe full rule.`
  assert.deepEqual(ruleBlocks('boost', { [GUIDELINE]: `${v1}\n`, 'CLAUDE.md': withBoostSection(FRAMED, v1), 'AGENTS.md': null }), [
    { file: GUIDELINE, kind: 'old' },
    { file: 'CLAUDE.md', kind: 'old' }
  ])
  assert.equal(kitRuleIn('boost', { [GUIDELINE]: '<!-- agent-queue rule v12 -->\nThe rule of the kit.\n', 'CLAUDE.md': null, 'AGENTS.md': null }), true)
})

test('broken markers: the file and its markers, for the field; fine markers or none — null', () => {
  assert.equal(brokenMarks(`${BEGIN}\nno end marker\n`), 'b')
  assert.equal(brokenMarks(`${END}\n${BEGIN}\n`), 'eb')
  assert.equal(brokenMarks(`${PICTURE_BLOCK}\n${PICTURE_BLOCK}\n`), 'bebe')
  assert.equal(brokenMarks(`${PICTURE_BLOCK}\n`), null)
  assert.equal(brokenMarks(NOTES), null)
  assert.equal(brokenMarks(null), null)
  assert.deepEqual(brokenFile('files', { 'CLAUDE.md': NOTES, 'AGENTS.md': `${BEGIN}\nno end\n` }), { file: 'AGENTS.md', marks: 'b' })
  assert.equal(brokenFile('files', { 'CLAUDE.md': `${PICTURE_BLOCK}\n`, 'AGENTS.md': null }), null)
  // Boost's files have no markers of their own.
  assert.equal(brokenFile('boost', { [GUIDELINE]: null, 'CLAUDE.md': `${BEGIN}\n`, 'AGENTS.md': null }), null)
})

test('files: the block out — the text of the file as it was before the block; a file with nothing else goes', () => {
  // Appended by withBlock (a blank line before it): the file is back to what it was.
  assert.equal(withoutBlock(withBlock(NOTES, SHORT_RULE, 'CLAUDE.md'), 'CLAUDE.md'), NOTES)
  // Only the block (a file the move created): nothing is left — the file goes.
  assert.equal(withoutBlock(withBlock(null, SHORT_RULE, 'AGENTS.md'), 'AGENTS.md'), null)
  assert.equal(withoutBlock(`\n${PICTURE_BLOCK}\n\n`, 'AGENTS.md'), null)
  // In the middle: the text before and after it stays, one blank line between them.
  assert.equal(withoutBlock(`# Top\n\n${PICTURE_BLOCK}\n\n## Bottom\n`, 'CLAUDE.md'), '# Top\n\n## Bottom\n')
  // At the top of a file: the blank line after it goes with it.
  assert.equal(withoutBlock(`${PICTURE_BLOCK}\n\n## Bottom\n`, 'CLAUDE.md'), '## Bottom\n')
  // The old copy under the kit's begin marker goes the same way.
  assert.equal(withoutBlock(`${NOTES}\n${V1_BLOCK}\n`, 'CLAUDE.md'), NOTES)
  // Windows line ends: the markers are read, the rest of the file keeps its own.
  assert.equal(withoutBlock(`# Top\r\n\r\n${PICTURE_BLOCK.split('\n').join('\r\n')}\r\n`, 'CLAUDE.md'), '# Top\r\n')
  // No block, no file: nothing changes.
  assert.equal(withoutBlock(NOTES, 'CLAUDE.md'), NOTES)
  assert.equal(withoutBlock(null, 'CLAUDE.md'), null)
  assert.throws(() => withoutBlock(`${BEGIN}\nno end marker\n`, 'CLAUDE.md'), (e: unknown) => e instanceof QueueError && /CLAUDE\.md: метки блока agent-queue/.test((e as Error).message))
})

test('boost: the section out of Boost\'s frame; the frame out when nothing else is in it; a file with nothing else goes', () => {
  // Boost's own sections stay, as they were.
  assert.equal(withoutBoostSection(withBoostSection(FRAMED, SHORT_RULE)), FRAMED)
  // A section between two of Boost's: both of them stay.
  const between = '<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost.\n\n=== .ai/agent-queue rules ===\n\nThe rule.\n\n=== boost rules ===\n\nMore.\n</laravel-boost-guidelines>\n'
  assert.equal(withoutBoostSection(between), '<laravel-boost-guidelines>\n=== foundation rules ===\n\nBoost.\n\n=== boost rules ===\n\nMore.\n</laravel-boost-guidelines>\n')
  // A frame of its own after the text of the file: the frame goes, the text is as it was.
  assert.equal(withoutBoostSection(withBoostSection(NOTES, SHORT_RULE)), NOTES)
  // Only the frame with the section: the file goes.
  assert.equal(withoutBoostSection(withBoostSection(null, SHORT_RULE)), null)
  // No section: nothing changes.
  assert.equal(withoutBoostSection(FRAMED), FRAMED)
  assert.equal(withoutBoostSection(null), null)
})

test('the files without the plugin\'s rule: only those that hold it; files — the block out; boost — the guideline deleted, the section out', () => {
  const texts = { 'CLAUDE.md': `${NOTES}\n${PICTURE_BLOCK}\n`, 'AGENTS.md': `${PICTURE_BLOCK}\n` }
  assert.deepEqual(ruleRemovals('files', texts), [
    { file: 'CLAUDE.md', text: NOTES },
    { file: 'AGENTS.md', text: null }
  ])
  // The old copy, and the block in one file only.
  assert.deepEqual(ruleRemovals('files', { 'CLAUDE.md': NOTES, 'AGENTS.md': `${NOTES}\n${V1_BLOCK}\n` }), [{ file: 'AGENTS.md', text: NOTES }])
  // No files: nothing to change.
  assert.deepEqual(ruleRemovals('files', { 'CLAUDE.md': null, 'AGENTS.md': null }), [])
  // As earlier versions wrote the block: the files are back to what they were before it.
  assert.deepEqual(ruleRemovals('files', { 'CLAUDE.md': withBlock(NOTES, SHORT_RULE, 'CLAUDE.md'), 'AGENTS.md': withBlock(null, SHORT_RULE, 'AGENTS.md') }), [
    { file: 'CLAUDE.md', text: NOTES },
    { file: 'AGENTS.md', text: null }
  ])
  // The kit's rule is not the plugin's: not taken out here.
  assert.deepEqual(ruleRemovals('files', { 'CLAUDE.md': `${NOTES}\n${KIT_BLOCK}\n`, 'AGENTS.md': null }), [])
  const boost = { [GUIDELINE]: `${SHORT_RULE}\n`, 'CLAUDE.md': withBoostSection(FRAMED, SHORT_RULE), 'AGENTS.md': withBoostSection(null, SHORT_RULE) }
  assert.deepEqual(ruleRemovals('boost', boost), [
    { file: GUIDELINE, text: null },
    { file: 'CLAUDE.md', text: FRAMED },
    { file: 'AGENTS.md', text: null }
  ])
  assert.deepEqual(ruleRemovals('boost', { [GUIDELINE]: null, 'CLAUDE.md': FRAMED, 'AGENTS.md': null }), [])
})

test('the kit\'s rule: where it lies, per file; the files without it — the rest of each file as it was, nothing in its place', () => {
  const texts = { 'CLAUDE.md': `${NOTES}\n${KIT_BLOCK}\n`, 'AGENTS.md': `${KIT_BLOCK}\n` }
  assert.deepEqual(kitRuleFiles('files', texts), ['CLAUDE.md', 'AGENTS.md'])
  assert.deepEqual(kitRemovals('files', texts), [
    { file: 'CLAUDE.md', text: NOTES },
    { file: 'AGENTS.md', text: null }
  ])
  // In the middle of a file: the text before and after it stays, one blank line between them.
  assert.deepEqual(kitRemovals('files', { 'CLAUDE.md': `# Top\n\n${KIT_BLOCK}\n\n## Bottom\n`, 'AGENTS.md': null }), [{ file: 'CLAUDE.md', text: '# Top\n\n## Bottom\n' }])
  // Only in one file; the other with the plugin's block or the old copy — not the kit's: not touched.
  const one = { 'CLAUDE.md': `${NOTES}\n${KIT_BLOCK}\n`, 'AGENTS.md': `${PICTURE_BLOCK}\n` }
  assert.deepEqual([kitRuleFiles('files', one), kitRemovals('files', one)], [['CLAUDE.md'], [{ file: 'CLAUDE.md', text: NOTES }]])
  assert.deepEqual(kitRemovals('files', { 'CLAUDE.md': NOTES, 'AGENTS.md': `${V1_BLOCK}\n` }), [])
  // No kit's rule in the files, or no files: nothing to change.
  assert.deepEqual(kitRemovals('files', { 'CLAUDE.md': NOTES, 'AGENTS.md': null }), [])
  assert.deepEqual(kitRemovals('files', { 'CLAUDE.md': null, 'AGENTS.md': null }), [])
  // Boost: the guideline deleted, the section out of Boost's frame, a frame of its own out with it.
  const KIT = '<!-- agent-queue rule v12 -->\n# Agent Task Queue\n\nThe rule of the kit.'
  const boost = { [GUIDELINE]: `${KIT}\n`, 'CLAUDE.md': withBoostSection(FRAMED, KIT), 'AGENTS.md': withBoostSection(NOTES, KIT) }
  assert.deepEqual(kitRuleFiles('boost', boost), [GUIDELINE, 'CLAUDE.md', 'AGENTS.md'])
  assert.deepEqual(kitRemovals('boost', boost), [
    { file: GUIDELINE, text: null },
    { file: 'CLAUDE.md', text: FRAMED },
    { file: 'AGENTS.md', text: NOTES }
  ])
  // Boost not rendered yet: only the guideline holds it.
  assert.deepEqual(kitRemovals('boost', { [GUIDELINE]: `${KIT}\n`, 'CLAUDE.md': FRAMED, 'AGENTS.md': null }), [{ file: GUIDELINE, text: null }])
  assert.throws(() => kitRemovals('files', { 'CLAUDE.md': `${BEGIN}\nno end marker\n`, 'AGENTS.md': null }), (e: unknown) => e instanceof QueueError && /метки блока agent-queue/.test((e as Error).message))
})
