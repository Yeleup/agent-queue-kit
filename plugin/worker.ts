// The worker of the Agent Queue plugin (orca-plugin.json `main`). Orca runs it as a trusted worker for as long as the
// plugin is enabled, because the plugin has a status bar item. In this first version it keeps the item's tooltip in the
// language of the setting `language` (plugin/i18n.ts): once at start and again whenever the person changes it in
// Settings. The item's text and icon come from the manifest; pressing it runs the declarative command `queue.sidebar`,
// which shows or hides Orca's right sidebar, where the panel `queue` lives.
import type { OrcaWorkerApi } from 'orca/worker'
import { DEFAULT_LANGUAGE, LANGUAGE_SETTING, languageOf, texts, type Language } from './i18n.ts'

/** The id of the status bar item in orca-plugin.json. */
export const STATUS_ITEM = 'queue'

const reason = (error: unknown): string => (error instanceof Error ? error.message : String(error))

/** The language of the setting; the default when Orca does not answer (the worker never stops for it). */
async function settingLanguage(orca: OrcaWorkerApi): Promise<Language> {
  try {
    return languageOf(await orca.settings.get(LANGUAGE_SETTING))
  } catch (error) {
    orca.log(`the setting ${LANGUAGE_SETTING} was not read: ${reason(error)}`)
    return DEFAULT_LANGUAGE
  }
}

/** Puts the tooltip of the status bar item in the language of the setting. Never rejects. */
export async function showStatus(orca: OrcaWorkerApi): Promise<void> {
  const language = await settingLanguage(orca)
  try {
    await orca.host.call('statusBar.update', { id: STATUS_ITEM, tooltip: texts(language).statusTooltip })
  } catch (error) {
    // A host without a status bar (an Orca server without the desktop app) refuses it; the worker goes on.
    orca.log(`statusBar.update failed: ${reason(error)}`)
  }
}

export default async function activate(orca: OrcaWorkerApi): Promise<void> {
  orca.settings.onDidChange(({ key }) => {
    if (key === LANGUAGE_SETTING) void showStatus(orca)
  })
  await showStatus(orca)
}
