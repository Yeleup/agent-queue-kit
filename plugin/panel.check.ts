// `orca plugin check` renders the panel once per scenario, each with the worker on a fresh host (tests/plugin.sh reads
// what each one drew): the default language, and each language of the setting `language`.
import { defineCheck } from 'orca/testing'

export default defineCheck({
  default: {},
  ru: { settings: { language: 'ru' } },
  en: { settings: { language: 'en' } }
})
