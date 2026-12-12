// The panel `queue` of the Agent Queue plugin: a components panel in Orca's right sidebar (orca-plugin.json). In this
// first version it says that no project is connected, in the language of the setting `language` (plugin/i18n.ts); it
// follows the person changing that setting in Settings while the panel is open.
import { atom, EmptyState, Heading, read, set, settings, Skeleton, Stack, type PanelContext } from 'orca'
import { DEFAULT_LANGUAGE, LANGUAGE_SETTING, languageOf, texts, type Language } from './i18n.ts'

/** The language of the setting; null until it is read. */
const language = atom<Language | null>(null)

/** Reads the setting; the default when Orca does not answer, so the panel never stays a placeholder. */
async function readLanguage(): Promise<void> {
  try {
    set(language, languageOf(await settings.get(LANGUAGE_SETTING)))
  } catch {
    set(language, DEFAULT_LANGUAGE)
  }
}

export function setup(ctx: PanelContext): void {
  ctx.subscriptions.push(
    settings.onDidChange(({ key }) => {
      if (key === LANGUAGE_SETTING) void readLanguage()
    })
  )
  void readLanguage()
}

export default function Panel() {
  const now = read(language)
  if (now === null) return <Skeleton shape="text" lines={2} label="Agent Queue" />
  const text = texts(now)
  return (
    <Stack gap="md">
      <Heading level={2}>Agent Queue</Heading>
      <EmptyState icon="layers" title={text.notConnected} description={text.notConnectedHint} />
    </Stack>
  )
}
