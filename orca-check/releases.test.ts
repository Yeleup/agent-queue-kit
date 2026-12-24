import { assert, test } from 'orca/testing'
import { compareVersions, filesOf, sumOf, versionOf, versionsOf } from './releases.mjs'

const release = (tag: string, more: object = {}) => ({ tag_name: tag, assets: Object.values(filesOf('x64')).map((name) => ({ name, state: 'uploaded' })), ...more })

test('releases of Orca: the desktop app only, newest first, by numbers and not by letters', () => {
  const list = [
    release('v1.4.99'),
    release('v1.4.330'),
    release('mobile-v2.0.0'),
    release('v1.5.0', { prerelease: true }),
    release('v1.6.0', { draft: true }),
    release('v1.4.331', { assets: [{ name: 'orca-linux.AppImage', state: 'uploaded' }] }), // its sums are not up yet
    release('v1.4.332', { assets: Object.values(filesOf('x64')).map((name) => ({ name, state: 'starter' })) })
  ]
  assert.deepEqual(versionsOf(list), ['1.4.330', '1.4.99'])
  assert.deepEqual(versionsOf([]), [])
  assert.ok(compareVersions('1.4.100', '1.4.99') > 0)
  assert.equal(compareVersions('1.4.9', '1.4.9'), 0)
  assert.equal(versionOf('v1.4.321'), '1.4.321')
  assert.equal(versionOf('1.4.321-rc.1'), null)
})

test('the sum of the AppImage is the one of its own entry in latest-linux.yml', () => {
  const yml = ['version: 1.4.330', 'files:', '  - url: orca-linux.deb', '    sha512: DEB==', '    size: 1', '  - url: orca-linux.AppImage', '    sha512: APP+/a==', '    size: 2', 'path: orca-linux.AppImage', 'sha512: TOP=='].join('\n')
  assert.equal(sumOf(yml, 'orca-linux.AppImage'), 'APP+/a==')
  assert.equal(sumOf(yml.replace(/\n/g, '\r\n'), 'orca-linux.deb'), 'DEB==')
  assert.equal(sumOf(yml, 'orca-macos.zip'), null)
  assert.equal(sumOf('files:\n  - url: orca-linux.AppImage\n    size: 2\n', 'orca-linux.AppImage'), null)
})
