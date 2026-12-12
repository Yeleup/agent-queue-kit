// `orca plugin test` (tests/plugin.sh runs it): the languages and their texts. That the setting `language` of
// orca-plugin.json offers exactly LANGUAGES with DEFAULT_LANGUAGE as its default, tests/plugin.sh checks.
import { assert, test } from 'orca/testing'
import { DEFAULT_LANGUAGE, LANGUAGES, languageOf, texts } from './i18n.ts'

test('Russian and English, Russian by default', () => {
  assert.deepEqual([...LANGUAGES], ['ru', 'en'])
  assert.equal(DEFAULT_LANGUAGE, 'ru')
})

test('a setting value names its language; anything else is the default', () => {
  assert.equal(languageOf('ru'), 'ru')
  assert.equal(languageOf('en'), 'en')
  for (const other of [undefined, null, '', 'EN', 'de', 1, true, {}]) assert.equal(languageOf(other), 'ru')
})

test('every language has every text, none empty, and the texts differ between the languages', () => {
  const keys = Object.keys(texts('ru')).sort()
  for (const language of LANGUAGES) {
    const own = texts(language)
    assert.deepEqual(Object.keys(own).sort(), keys)
    for (const key of keys) assert.ok(String(own[key as keyof typeof own]).trim() !== '', `${language}.${key} is empty`)
  }
  for (const key of keys) {
    const k = key as keyof ReturnType<typeof texts>
    assert.notEqual(texts('ru')[k], texts('en')[k], `${key} is the same in both languages`)
  }
})
