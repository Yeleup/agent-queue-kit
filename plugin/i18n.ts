// The languages of the Agent Queue plugin and its interface texts. The person picks the language in Orca's Settings, under
// the plugin (the setting `language` of orca-plugin.json: its enum and default are LANGUAGES and DEFAULT_LANGUAGE here,
// tests/plugin.sh checks that they agree); the panel and the worker read it with settings.get and follow its changes.

/** The key of the language setting in orca-plugin.json (`contributes.settings`). */
export const LANGUAGE_SETTING = 'language'

/** The languages of the interface, in the order of the setting's enum. */
export const LANGUAGES = ['ru', 'en'] as const

export type Language = (typeof LANGUAGES)[number]

/** The language while the person has not picked one: the setting's default. */
export const DEFAULT_LANGUAGE: Language = 'ru'

/** The language a setting value names; anything else (unset, unknown, not a string) is the default. */
export function languageOf(value: unknown): Language {
  return LANGUAGES.find((language) => language === value) ?? DEFAULT_LANGUAGE
}

/** Every text of the interface. */
export type Texts = {
  /** The title of the panel's empty state while no project is connected. */
  notConnected: string
  /** The line under it. */
  notConnectedHint: string
  /** The tooltip of the status bar item, whose press shows or hides Orca's right sidebar. */
  statusTooltip: string
}

const TEXTS: Record<Language, Texts> = {
  ru: {
    notConnected: 'Проект не подключён',
    notConnectedHint: 'Здесь появятся настройки очереди проекта и её задачи.',
    statusTooltip: 'Agent Queue: показать или скрыть правую панель'
  },
  en: {
    notConnected: 'Project not connected',
    notConnectedHint: "The project's queue settings and its tasks will appear here.",
    statusTooltip: 'Agent Queue: show or hide the right sidebar'
  }
}

/** The texts of a language. */
export function texts(language: Language): Texts {
  return TEXTS[language]
}
