// `orca plugin test`: the line «Проверить запуском» types into a terminal for each shell, the
// shell told by its prompt, and the outcome read from the mark the shell prints — never from the echo of the typed line;
// and what is told of a terminal by its text and the list of its workspace's terminals (`look`, #155, #157).
import { assert, test } from 'orca/testing'
import { checkLine, look, outcomeOf, quotePath, shellOf, type CheckHost, type Listed } from './check.ts'

test('the line for a POSIX shell: <main> quoted, the mark by the exit code, joined from two pieces', () => {
  assert.equal(
    checkLine('make -C <main> test', "/home/o'neil/my shop", 'posix', 'aq-check-x1'),
    `make -C '/home/o'\\''neil/my shop' test && echo "aq-check-x1-"pass || echo "aq-check-x1-"fail`
  )
})

test('the line for PowerShell and for cmd', () => {
  assert.equal(
    checkLine('npm test --prefix <main>', "C:\\Users\\o'neil\\shop", 'powershell', 'aq-check-x1'),
    `npm test --prefix 'C:\\Users\\o''neil\\shop'; if ($?) { 'aq-check-x1-' + 'pass' } else { 'aq-check-x1-' + 'fail' }`
  )
  assert.equal(
    checkLine('composer test -d <main>', 'C:\\work\\my shop', 'cmd', 'aq-check-x1'),
    'composer test -d "C:\\work\\my shop" && echo aq-check-x1-^pass || echo aq-check-x1-^fail'
  )
  assert.equal(quotePath('/a b', 'posix'), "'/a b'")
})

test('the shell by the prompt: PowerShell, cmd, Git Bash on Windows; POSIX elsewhere', () => {
  assert.equal(shellOf(['Windows PowerShell', '', 'PS C:\\work\\shop>'], 'win32'), 'powershell')
  assert.equal(shellOf(['Microsoft Windows [Version 10]', 'C:\\work\\shop>'], 'win32'), 'cmd')
  assert.equal(shellOf(['owner@pc MINGW64 /c/work/shop (main)', '$ '], 'win32'), 'posix')
  assert.equal(shellOf([], 'win32'), 'powershell')
  assert.equal(shellOf(['PS C:\\x>'], 'linux'), 'posix')
})

test('the outcome is the mark on a line of its own; the typed line is not it', () => {
  const typed = `make test && echo "aq-check-x1-"pass || echo "aq-check-x1-"fail`
  assert.equal(outcomeOf(['$ ' + typed, 'running...'], 'aq-check-x1'), null)
  assert.equal(outcomeOf(['$ ' + typed, 'ok', 'aq-check-x1-pass', '$ '], 'aq-check-x1'), 'passed')
  assert.equal(outcomeOf(['$ ' + typed, 'FAIL', 'aq-check-x1-fail'], 'aq-check-x1'), 'failed')
  const ps = `PS C:\\shop> make test; if ($?) { 'aq-check-x1-' + 'pass' } else { 'aq-check-x1-' + 'fail' }`
  assert.equal(outcomeOf([ps], 'aq-check-x1'), null)
  assert.equal(outcomeOf([ps, 'aq-check-x1-fail', 'PS C:\\shop>'], 'aq-check-x1'), 'failed')
  const cmd = 'C:\\shop>make test && echo aq-check-x1-^pass || echo aq-check-x1-^fail'
  assert.equal(outcomeOf([cmd], 'aq-check-x1'), null)
  assert.equal(outcomeOf([cmd, 'aq-check-x1-pass '], 'aq-check-x1'), 'passed')
  // Another run's mark is not this one's.
  assert.equal(outcomeOf(['aq-check-zz-pass'], 'aq-check-x1'), null)
})

test('#157: `look` — a terminal the whole list does not have is closed whatever Orca keeps of its text, its last lines given; the outcome in them comes first; listed, or without a whole list, one with text is live', async () => {
  const seen = async (lines: string[] | null, listed: Listed) => {
    let asked = 0
    const host = {
      read: async () => {
        if (lines === null) throw Object.assign(new Error('no terminal has that id'), { code: 'invalid_params' })
        return { lines, truncated: false }
      }
    } as unknown as CheckHost
    const read = await look(host, 't1', async () => (asked++, listed), (l) => outcomeOf(l, 'aq-check-x1') !== null)
    return [read, asked]
  }
  const there: Listed = { terminals: [{ id: 't0' }, { id: 't1' }], complete: true }
  const gone: Listed = { terminals: [{ id: 't0' }], complete: true }
  const part: Listed = { terminals: [{ id: 't0' }], complete: false }
  const text = ['aq-check-x1-start', 'running the tests']
  const open = (lines: string[]) => ({ state: 'open', lines, truncated: false })
  const closed = (lines: string[], code: string | null = null) => ({ state: 'closed', code, lines, truncated: false })
  // Text: Orca 1.4.324 keeps it of a terminal that ended by itself.
  assert.deepEqual(await seen(text, there), [open(text), 1])
  assert.deepEqual(await seen(text, gone), [closed(text), 1])
  assert.deepEqual(await seen(text, part), [open(text), 1])
  // The outcome there: counted, the list not asked.
  for (const mark of ['pass', 'fail']) assert.deepEqual(await seen([...text, `aq-check-x1-${mark}`], gone), [open([...text, `aq-check-x1-${mark}`]), 0])
  // Nothing in it, or not read (#155).
  assert.deepEqual(await seen([], there), [open([]), 1])
  assert.deepEqual(await seen(['', ' '], gone), [closed(['', ' ']), 1])
  assert.deepEqual(await seen([], part), [{ state: 'unknown' }, 1])
  assert.deepEqual(await seen(null, gone), [closed([], 'invalid_params'), 1])
  assert.deepEqual(await seen(null, there), [{ state: 'unknown' }, 1])
})
