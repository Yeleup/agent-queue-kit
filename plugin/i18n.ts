// The languages of the Agent Queue plugin and its interface texts. The person picks the language in Orca's Settings, under
// the plugin (the setting `language` of orca-plugin.json: its enum and default are LANGUAGES and DEFAULT_LANGUAGE here,
// tests/plugin.sh checks that they agree); the panel and the worker read it with settings.get and follow its changes.
// A text with {name} in it is filled by `fill`.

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
  /** The title of the panel's empty state while Orca has no git project on this computer. */
  notConnected: string
  /** The line under it. */
  notConnectedHint: string
  /** The tooltip of the status bar item, whose press shows or hides Orca's right sidebar. */
  statusTooltip: string
  /** The project picker. */
  project: string
  /** The panel could not read what it shows. */
  loadFailed: string
  reload: string

  // The form (screen A1 of the picture).
  formTitle: string
  formHint: string
  editTitle: string
  baseBranch: string
  testsFull: string
  checkRun: string
  setup: string
  agent: string
  maxInProgress: string
  noLimit: string
  more: string
  moreHint: string
  afterMerge: string
  afterMergeHint: string
  fixedSteps: string
  dataRule: string
  githubLanguage: string
  languageRu: string
  languageEn: string
  connect: string
  save: string
  cancel: string
  saving: string
  saveHint: string
  testsMissing: string

  // Where a value came from.
  fromGit: string
  fromGh: string
  foundIn: string
  fromConfig: string
  notFound: string
  installed: string
  notInstalled: string

  // The setup of a new worktree.
  setupOrca: string
  setupOrcaNone: string
  setupOrcaHint: string
  setupKit: string
  setupKitNone: string
  setupKitMissing: string
  setupKitHint: string

  // «Проверить запуском».
  checkRunning: string
  checkPassed: string
  checkFailed: string
  checkUnknown: string
  checkOther: string
  checkTerminal: string

  // gh.
  ghMissing: string
  ghMissingHint: string
  ghAuth: string
  ghAuthHint: string

  // A connected project.
  connectedTitle: string
  connectedHint: string
  kitTitle: string
  kitHint: string
  invalidTitle: string
  editSettings: string
  savedConnect: string
  savedEdit: string
  savedNothing: string
  labelsCreated: string

  // Why a save stopped.
  errorTitle: string
  errNotOnBase: string
  errDiverged: string
  errAhead: string
  errNoRemoteBranch: string
  errExists: string
  errVanished: string
  errInvalid: string
  errNoRepo: string
  errProjectName: string
  errGit: string
  errPush: string
  errLabels: string
  errRequest: string
  /** The title of the warning that the MCP server of the plugin did not start on this computer. */
  serverFailed: string
  /** The line under it: what the plugin does instead. */
  serverFailedHint: string
  /** The title of the warning that the rule of the queue went into a project as a file, before the project's name. */
  ruleAsFile: string
  /** Why: the MCP server did not start. */
  becauseServer: string
  /** Why: Claude, launched by Orca in the project, did not connect to the server in time. */
  becauseConnect: string
  /** Before the files written. */
  filesWritten: string
  /** The files held the rule already. */
  filesSame: string
  /** Before the reason the files could not be written. */
  notWritten: string
}

const TEXTS: Record<Language, Texts> = {
  ru: {
    notConnected: 'Проект не подключён',
    notConnectedHint: 'Здесь появятся настройки очереди проекта и её задачи.',
    statusTooltip: 'Agent Queue: показать или скрыть правую панель',
    project: 'Проект',
    loadFailed: 'Панель не прочитала проект',
    reload: 'Обновить',

    formTitle: 'Проект ещё не подключён',
    formHint: 'Я посмотрел репозиторий и заполнил всё, что нашёл. Проверь и нажми «Подключить».',
    editTitle: 'Настройки очереди',
    baseBranch: 'Базовая ветка',
    testsFull: 'Полные тесты',
    checkRun: 'Проверить запуском',
    setup: 'Подготовка нового worktree',
    agent: 'Кто делает задачи',
    maxInProgress: 'Задач одновременно',
    noLimit: 'без ограничения',
    more: 'Дополнительно',
    moreHint: 'после слияния · чего нельзя в задачах · язык',
    afterMerge: 'После слияния',
    afterMergeHint: 'Команды в основной копии после слияния задачи, по одной в строке.',
    fixedSteps: 'Шаги с условиями — как в файле, форма их не меняет:',
    dataRule: 'Чего нельзя писать в задачах',
    githubLanguage: 'Язык текстов в GitHub',
    languageRu: 'Русский',
    languageEn: 'Английский',
    connect: 'Подключить проект',
    save: 'Сохранить',
    cancel: 'Отмена',
    saving: 'Сохраняю…',
    saveHint: 'Сохранится в .agent-queue/config.json и уйдёт коммитом в {base}.',
    testsMissing: 'Команда тестов не найдена — впишите её, без неё подключить нельзя.',

    fromGit: 'из git',
    fromGh: 'из GitHub',
    foundIn: 'нашёл в {source}',
    fromConfig: 'из config.json',
    notFound: 'не нашёл',
    installed: 'установлен в Orca',
    notInstalled: 'не найден на компьютере',

    setupOrca: 'скрипт setup из orca.yaml',
    setupOrcaNone: 'в orca.yaml нет скрипта setup',
    setupOrcaHint: 'Orca запускает его сама, когда создаёт рабочее место.',
    setupKit: 'worktree_setup из config.json',
    setupKitNone: 'не нужна (worktree_setup: null)',
    setupKitMissing: 'не настроена: в config.json нет worktree_setup',
    setupKitHint: 'Проект на ките: подготовку запускает агент задачи. Форма её не меняет.',

    checkRunning: 'Идёт проверка…',
    checkPassed: 'Прошла',
    checkFailed: 'Не прошла',
    checkUnknown: 'Итог неизвестен ({detail})',
    checkOther: 'команда: {command}',
    checkTerminal: 'Agent Queue: проверка тестов',

    ghMissing: 'Нет gh',
    ghMissingHint: 'Поставьте GitHub CLI (cli.github.com) и выполните gh auth login в терминале, затем нажмите «Обновить».',
    ghAuth: 'gh не вошёл в GitHub',
    ghAuthHint: 'Выполните gh auth login в терминале, затем нажмите «Обновить».',

    connectedTitle: 'Проект подключён',
    connectedHint: 'Очередь проекта появится здесь. Настройки — в .agent-queue/config.json.',
    kitTitle: 'Проект на ките',
    kitHint: 'Очередь проекта ведёт bash-кит. Настройки можно открыть и сохранить из панели.',
    invalidTitle: 'config.json не проходит проверку кита',
    editSettings: 'Настройки очереди',
    savedConnect: 'Подключено: коммит {commit} в {base}.',
    savedEdit: 'Сохранено: коммит {commit} в {base}.',
    savedNothing: 'Изменений нет: файл уже такой.',
    labelsCreated: 'Созданы метки в GitHub: {labels}.',

    errorTitle: 'Не сохранено',
    errNotOnBase: 'Основная копия на ветке {branch}, а нужна {base}: переключите её на {base} и нажмите ещё раз.',
    errDiverged: 'Ветка {base} основной копии разошлась с origin/{base} (своих коммитов {ahead}, чужих {behind}): сведите их и нажмите ещё раз.',
    errAhead: 'Основная копия опережает origin/{base} своими коммитами ({ahead}): отправьте или уберите их и нажмите ещё раз.',
    errNoRemoteBranch: 'В origin нет ветки {base}: создайте её или выберите другую базовую ветку.',
    errExists: 'В проекте уже есть .agent-queue/config.json: нажмите «Обновить» — форма откроется с его значениями.',
    errVanished: '.agent-queue/config.json пропал из проекта: нажмите «Обновить».',
    errInvalid: 'Файл не прошёл бы проверку кита:',
    errNoRepo: 'Не понял, какой это репозиторий GitHub (gh repo view): {detail}',
    errProjectName: 'Из имени репозитория {detail} не получается имя проекта.',
    errGit: 'Ошибка git: {detail}',
    errPush: 'Коммит есть, но push не прошёл: {detail}. Нажмите ещё раз — второго коммита не будет.',
    errLabels: 'Метки в GitHub не созданы: {detail}. Нажмите ещё раз — коммит уже есть.',
    errRequest: 'Работник плагина не ответил: {detail}',
    serverFailed: 'MCP-сервер agent-queue не запустился',
    serverFailedHint: 'Правило очереди уходит файлом в CLAUDE.md и AGENTS.md подключённых проектов.',
    ruleAsFile: 'Правило очереди записано файлом',
    becauseServer: 'MCP-сервер не запустился',
    becauseConnect: 'агент Claude, запущенный Orca в проекте, не подключился к MCP-серверу за первые минуты',
    filesWritten: 'Записано, не закоммичено:',
    filesSame: 'Правило в файлах уже было.',
    notWritten: 'Не записано:'
  },
  en: {
    notConnected: 'Project not connected',
    notConnectedHint: "The project's queue settings and its tasks will appear here.",
    statusTooltip: 'Agent Queue: show or hide the right sidebar',
    project: 'Project',
    loadFailed: 'The panel could not read the project',
    reload: 'Reload',

    formTitle: 'The project is not connected yet',
    formHint: 'I looked at the repository and filled in everything I found. Check it and press «Connect».',
    editTitle: 'Queue settings',
    baseBranch: 'Base branch',
    testsFull: 'Full tests',
    checkRun: 'Check by running',
    setup: 'Setup of a new worktree',
    agent: 'Who does the tasks',
    maxInProgress: 'Tasks at a time',
    noLimit: 'no limit',
    more: 'More',
    moreHint: 'after merge · what never goes into tasks · language',
    afterMerge: 'After merge',
    afterMergeHint: 'Commands in the main checkout after a task is merged, one per line.',
    fixedSteps: 'Steps with conditions — as in the file, the form does not change them:',
    dataRule: 'What never goes into tasks',
    githubLanguage: 'Language of texts in GitHub',
    languageRu: 'Russian',
    languageEn: 'English',
    connect: 'Connect the project',
    save: 'Save',
    cancel: 'Cancel',
    saving: 'Saving…',
    saveHint: 'Saved to .agent-queue/config.json and committed to {base}.',
    testsMissing: 'No test command found — type it in; the project cannot be connected without it.',

    fromGit: 'from git',
    fromGh: 'from GitHub',
    foundIn: 'found in {source}',
    fromConfig: 'from config.json',
    notFound: 'not found',
    installed: 'installed in Orca',
    notInstalled: 'not found on this computer',

    setupOrca: 'the setup script of orca.yaml',
    setupOrcaNone: 'orca.yaml has no setup script',
    setupOrcaHint: 'Orca runs it itself when it creates a workspace.',
    setupKit: 'worktree_setup of config.json',
    setupKitNone: 'none needed (worktree_setup: null)',
    setupKitMissing: 'not set: config.json has no worktree_setup',
    setupKitHint: 'A project of the kit: the agent of a task runs the setup. The form does not change it.',

    checkRunning: 'Checking…',
    checkPassed: 'Passed',
    checkFailed: 'Failed',
    checkUnknown: 'Outcome unknown ({detail})',
    checkOther: 'command: {command}',
    checkTerminal: 'Agent Queue: test check',

    ghMissing: 'No gh',
    ghMissingHint: 'Install the GitHub CLI (cli.github.com) and run gh auth login in a terminal, then press «Reload».',
    ghAuth: 'gh is not logged in to GitHub',
    ghAuthHint: 'Run gh auth login in a terminal, then press «Reload».',

    connectedTitle: 'The project is connected',
    connectedHint: "The project's queue will appear here. Its settings are in .agent-queue/config.json.",
    kitTitle: 'A project of the kit',
    kitHint: 'The bash kit runs the queue of this project. Its settings can be opened and saved from the panel.',
    invalidTitle: 'config.json does not pass the check of the kit',
    editSettings: 'Queue settings',
    savedConnect: 'Connected: commit {commit} to {base}.',
    savedEdit: 'Saved: commit {commit} to {base}.',
    savedNothing: 'Nothing changed: the file says it already.',
    labelsCreated: 'Labels created in GitHub: {labels}.',

    errorTitle: 'Not saved',
    errNotOnBase: 'The main checkout is on {branch}, not on {base}: switch it to {base} and press again.',
    errDiverged: 'The branch {base} of the main checkout and origin/{base} diverged ({ahead} commits of its own, {behind} of origin): reconcile them and press again.',
    errAhead: 'The main checkout is ahead of origin/{base} with commits of its own ({ahead}): push or drop them and press again.',
    errNoRemoteBranch: 'origin has no branch {base}: create it or choose another base branch.',
    errExists: 'The project has a .agent-queue/config.json already: press «Reload» — the form opens with its values.',
    errVanished: '.agent-queue/config.json is gone from the project: press «Reload».',
    errInvalid: 'The file would not pass the check of the kit:',
    errNoRepo: 'Could not tell the GitHub repository (gh repo view): {detail}',
    errProjectName: 'The repository name {detail} gives no project name.',
    errGit: 'git failed: {detail}',
    errPush: 'The commit is made, but the push failed: {detail}. Press again — there will be no second commit.',
    errLabels: 'The labels were not created in GitHub: {detail}. Press again — the commit is there already.',
    errRequest: 'The worker of the plugin did not answer: {detail}',
    serverFailed: 'The MCP server agent-queue did not start',
    serverFailedHint: 'The rule of the queue goes as a file into CLAUDE.md and AGENTS.md of the connected projects.',
    ruleAsFile: 'The rule of the queue written as a file',
    becauseServer: 'the MCP server did not start',
    becauseConnect: 'Claude, launched by Orca in the project, did not connect to the MCP server within its first minutes',
    filesWritten: 'Written, not committed:',
    filesSame: 'The files held the rule already.',
    notWritten: 'Not written:'
  }
}

/** The texts of a language. */
export function texts(language: Language): Texts {
  return TEXTS[language]
}

/** A text with each {name} replaced by its value. */
export function fill(text: string, values: Record<string, string | number>): string {
  return text.replace(/\{(\w+)\}/g, (all, name: string) => (name in values ? String(values[name]) : all))
}
