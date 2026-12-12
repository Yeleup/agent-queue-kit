// `orca plugin test` (tests/plugin.sh runs it): the line «Проверить запуском» types into a terminal for each shell, the
// shell told by its prompt, and the outcome read from the mark the shell prints — never from the echo of the typed line.
import { assert, test } from 'orca/testing'
import { checkLine, outcomeOf, quotePath, shellOf } from './check.ts'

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
