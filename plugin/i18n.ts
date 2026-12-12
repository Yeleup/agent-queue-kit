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
  /** The project picker, and a project of it without .agent-queue/config.json. */
  project: string
  notConnectedMark: string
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
  /** The plugin's terminals of a task: its full tests in its workspace, the steps after its merge in the main checkout. */
  testsTerminal: string
  testsBanner: string
  afterTerminal: string
  /** The notification after a merge, and what it adds. */
  notifyMerged: string
  notifySkipped: string
  notifyFailed: string
  notifyNotRemoved: string

  // gh.
  ghMissing: string
  ghMissingHint: string
  ghAuth: string
  ghAuthHint: string

  // A connected project.
  kitTitle: string
  kitHint: string
  // «Перевести на плагин» (a project of the kit, plugin/move.ts).
  moveButton: string
  moveChecking: string
  movePlanFailed: string
  moveMvp: string
  moveAutomationOff: string
  moveAutomationAlready: string
  moveAutomationNone: string
  moveRuleRemove: string
  moveRuleRemoveBoost: string
  moveRuleFile: string
  moveRuleFileBoost: string
  moveWhyServer: string
  moveWhyConnect: string
  moveWhyChecks: string
  moveSetupAdd: string
  moveSetupSame: string
  moveSetupNone: string
  moveSetupConflict: string
  moveSetupOrca: string
  moveSetupKit: string
  moveCommit: string
  moveRunning: string
  moveDone: string
  moveDoneNoCommit: string
  moveFailedTitle: string
  moveContinue: string
  movePendingTitle: string
  movePendingAutomation: string
  movePendingStopped: string
  moveStageAutomation: string
  moveStageCommit: string
  moveStagePush: string
  movePendingPush: string
  moveFinish: string
  errMoveAutomation: string
  errMoveAutomationCancelled: string
  errMoveDirty: string
  errMoveYaml: string
  errMoveChoice: string
  errMoveNotKit: string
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

  // The queue of a connected project (screen A2).
  queueEnabled: string
  queueFilter: string
  filterAll: string
  filterWaiting: string
  filterWorking: string
  filterQueued: string
  groupWaiting: string
  groupWorking: string
  groupQueued: string
  groupMerged: string
  agentAsks: string
  answer: string
  stepPicture: string
  stepTaken: string
  stepCode: string
  stepTests: string
  stepReview: string
  stepMerge: string
  stepOf: string
  next: string
  waitsFor: string
  deferredTill: string
  inQueue: string
  mergedAt: string
  isNew: string
  minutes: string
  hours: string
  days: string
  lessThanMinute: string
  queueEmpty: string
  queueEmptyHint: string
  groupEmpty: string
  queueFailed: string
  queueStale: string
  queueReadAt: string

  // The screen of a task (A3).
  openTask: string
  taskBack: string
  taskWorking: string
  taskWaiting: string
  taskQueued: string
  taskAgentBranch: string
  taskPicture: string
  taskNoPicture: string
  taskTaken: string
  taskTaking: string
  taskPreparing: string
  taskCodeDone: string
  taskCode: string
  taskTests: string
  /** «Полные тесты на 3f2a1c9»: the step with the commit tested. */
  taskTestsOn: string
  /** «идут 2 мин»: the tests going on. */
  taskTestsGoing: string
  taskReview: string
  taskMerge: string
  /** «PR #12»: the merge step with its pull request. */
  taskPr: string
  taskGoing: string
  /** The badge of a task this computer merged. */
  taskMerged: string
  /** «6 коммитов»: one, few (2–4, Russian), many. */
  commitsOne: string
  commitsFew: string
  commitsMany: string
  reportTitle: string
  reportNone: string
  reportStale: string
  /** The line of the report's block the plugin's own full run meets. */
  reportTests: string
  openAgent: string
  picture: string
  issue: string
  stop: string
  stopped: string
  stopFailed: string
  openFailed: string
  taskBlocked: string
  taskOther: string
  taskNotFound: string

  // «Ждёт тебя» (A4): the question, the answer, the notification.
  answerOpen: string
  asksAgent: string
  asksIssue: string
  askUnread: string
  yourAnswer: string
  answerSend: string
  answerHintChat: string
  answerHintRestart: string
  answerHintQueue: string
  answerOther: string
  answerMvp: string
  answerOnWay: string
  answerStageComment: string
  answerStageAgent: string
  answerStageLabels: string
  answerStuck: string
  answerFailed: string
  waitingNotice: string
  waitingNoticeBody: string

  // The status bar item.
  statusWorking: string
  statusWaitingOne: string
  statusWaitingMany: string
  statusProjects: string
  statusFailed: string
}

const TEXTS: Record<Language, Texts> = {
  ru: {
    notConnected: 'Проект не подключён',
    notConnectedHint: 'Здесь появятся настройки очереди проекта и её задачи.',
    statusTooltip: 'Agent Queue: показать или скрыть правую панель',
    project: 'Проект',
    notConnectedMark: '{name} · не подключён',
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
    testsTerminal: 'Тесты #{number} · плагин',
    testsBanner: 'agent-queue: полные тесты на {sha}',
    afterTerminal: 'После слияния #{number} · плагин',
    notifyMerged: '#{number} влито',
    notifySkipped: 'шаги после слияния пропущены: основная копия не на {base}, не чистая или разошлась',
    notifyFailed: 'упало шагов после слияния: {count}',
    notifyNotRemoved: 'рабочее место задачи не убрано',

    ghMissing: 'Нет gh',
    ghMissingHint: 'Поставьте GitHub CLI (cli.github.com) и выполните gh auth login в терминале, затем нажмите «Обновить».',
    ghAuth: 'gh не вошёл в GitHub',
    ghAuthHint: 'Выполните gh auth login в терминале, затем нажмите «Обновить».',

    kitTitle: 'Проект на ките',
    kitHint: 'Задачи этого проекта берёт bash-кит; здесь — его очередь. Настройки можно открыть и сохранить из панели. «Перевести на плагин» передаёт проект плагину: открытые задачи он доведёт сам.',
    moveButton: 'Перевести на плагин',
    moveChecking: 'Проверяю, что сделает перевод…',
    movePlanFailed: 'Не удалось проверить перевод: {detail}',
    moveMvp: 'Открыт MVP {issues}: его автопилот ведёт кит — переведите проект после приёмки MVP.',
    moveAutomationOff: 'Автоматизация «{name}» на этом компьютере выключится — Orca спросит разрешение.',
    moveAutomationAlready: 'Автоматизация «{name}» на этом компьютере уже выключена.',
    moveAutomationNone: 'Автоматизации «{name}» на этом компьютере нет — выключать нечего.',
    moveRuleRemove: 'Правило кита уйдёт из CLAUDE.md и AGENTS.md: правило очереди агенты получают от MCP-сервера плагина.',
    moveRuleRemoveBoost: 'Правило кита уйдёт: .ai/guidelines/agent-queue.md и его раздел в CLAUDE.md и AGENTS.md; правило очереди агенты получают от MCP-сервера плагина.',
    moveRuleFile: 'Вместо правила кита в CLAUDE.md и AGENTS.md встанет файловое правило плагина: {why}.',
    moveRuleFileBoost: 'Вместо правила кита в .ai/guidelines/agent-queue.md и в CLAUDE.md и AGENTS.md встанет файловое правило плагина: {why}.',
    moveWhyServer: 'MCP-сервер плагина не работает на этом компьютере',
    moveWhyConnect: 'Claude этого проекта ещё не подключался к нему на этом компьютере',
    moveWhyChecks: 'тесты этой версии плагина не зелёные на Linux, macOS и Windows ({detail})',
    moveSetupAdd: 'Подготовка worktree кита станет скриптом setup в orca.yaml:',
    moveSetupSame: 'В orca.yaml та же подготовка, что у кита.',
    moveSetupNone: 'У кита нет подготовки worktree — orca.yaml не меняется.',
    moveSetupConflict: 'Подготовка рабочего места: в orca.yaml не та, что у кита — выберите',
    moveSetupOrca: 'Оставить из orca.yaml',
    moveSetupKit: 'Взять из кита',
    moveCommit: 'Один коммит в {base}: признак перевода, правило и orca.yaml. Кит на всех компьютерах перестаёт брать задачи проекта, открытые задачи доводит плагин.',
    moveRunning: 'Перевожу на плагин…',
    moveDone: 'Проект переведён на плагин: коммит {commit} в {base}.',
    moveDoneNoCommit: 'Проект переведён на плагин.',
    moveFailedTitle: 'Перевод остановился',
    moveContinue: 'Продолжить перевод',
    movePendingTitle: 'Перевод с кита не доведён',
    movePendingAutomation: 'Автоматизация кита «{name}» на этом компьютере ещё включена.',
    movePendingStopped: 'Перевод на этом компьютере остановился на шаге «{stage}».',
    moveStageAutomation: 'выключение автоматизации кита',
    moveStageCommit: 'коммит перевода',
    moveStagePush: 'отправка коммита в origin',
    movePendingPush: 'Коммит перевода не отправлен в origin.',
    moveFinish: 'Довести перевод',
    errMoveAutomation: 'Orca не выключила автоматизацию кита ({reason}): перевод не начат. Нажмите ещё раз.',
    errMoveAutomationCancelled: 'Выключение автоматизации кита не разрешено: перевод не начат. Нажмите ещё раз и разрешите.',
    errMoveDirty: 'В основной копии незакоммиченные правки в {files}: закоммитьте или уберите их и нажмите ещё раз.',
    errMoveYaml: 'orca.yaml не изменить: {detail}',
    errMoveChoice: 'Выберите подготовку рабочего места.',
    errMoveNotKit: 'Проект не на ките.',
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
    notWritten: 'Не записано:',

    queueEnabled: 'очередь включена',
    queueFilter: 'Какие задачи показать',
    filterAll: 'Все',
    filterWaiting: 'Ждут {count}',
    filterWorking: 'В работе {count}',
    filterQueued: 'Очередь {count}',
    groupWaiting: 'Ждёт тебя',
    groupWorking: 'В работе',
    groupQueued: 'Очередь',
    groupMerged: 'Влито сегодня',
    agentAsks: 'агент спрашивает',
    answer: 'ответить',
    stepPicture: 'картина утверждена',
    stepTaken: 'взята',
    stepCode: 'пишет код',
    stepTests: 'тесты на коммите',
    stepReview: 'сверка',
    stepMerge: 'PR и слияние',
    stepOf: 'шаг {step} из {count}',
    next: 'следующая',
    waitsFor: 'ждёт {deps}',
    deferredTill: 'отложена до {time}',
    inQueue: 'в очереди',
    mergedAt: 'PR влит · {time}',
    isNew: 'новая',
    minutes: '{m} мин',
    hours: '{h} ч {m} мин',
    days: '{d} д {h} ч',
    lessThanMinute: 'меньше минуты',
    queueEmpty: 'Задач нет',
    queueEmptyHint: 'Задачи проекта появятся здесь, как только их поставят в очередь.',
    groupEmpty: 'Здесь пусто',
    queueFailed: 'Очередь не прочитана',
    queueStale: 'Список от {time}: обновить не вышло ({detail}).',
    queueReadAt: 'Обновлено в {time}',

    openTask: 'Шаги задачи',
    taskBack: 'Очередь {project}',
    taskWorking: 'в работе',
    taskWaiting: 'ждёт тебя',
    taskQueued: 'в очереди',
    taskAgentBranch: '{agent} · ветка {branch}',
    taskPicture: 'Картина утверждена',
    taskNoPicture: 'Без картины',
    taskTaken: 'Плагин взял задачу и создал рабочее место',
    taskTaking: 'берёт задачу',
    taskPreparing: 'Orca готовит рабочее место',
    taskCodeDone: 'Агент сделал код и отчёт самопроверки',
    taskCode: 'Агент делает код и отчёт самопроверки',
    taskTests: 'Полные тесты',
    taskTestsOn: 'Полные тесты на {sha}',
    taskTestsGoing: 'идут {time}',
    taskReview: 'Сверка с «Готово, когда»',
    taskMerge: 'PR и слияние',
    taskPr: 'PR #{pr}',
    taskGoing: 'идёт {time}',
    taskMerged: 'влито',
    commitsOne: '{count} коммит',
    commitsFew: '{count} коммита',
    commitsMany: '{count} коммитов',
    reportTitle: 'Готово, когда — по отчёту агента',
    reportNone: 'Агент ещё не сдал отчёт самопроверки.',
    reportStale: 'Отчёт о коммите {sha}: после него в ветке есть новые коммиты — агент пишет отчёт заново.',
    reportTests: 'Полные тесты зелёные',
    openAgent: 'Открыть агента',
    picture: 'Картина',
    issue: 'Issue',
    stop: 'Остановить',
    stopped: 'Остановлено: {who}, {time}',
    stopFailed: 'Не остановлено: {detail}',
    openFailed: 'Не открыто: {detail}',
    taskBlocked: 'Задача остановлена',
    taskOther: 'Задачу ведёт {owner}: шаги — по её комментариям в issue.',
    taskNotFound: 'Задачи #{number} нет среди открытых задач очереди.',

    answerOpen: 'Ответить на вопрос задачи',
    asksAgent: 'Агент спрашивает',
    asksIssue: 'Агент спрашивает в issue',
    askUnread: 'Вопрос агента не прочитан: он в чате агента — «Открыть агента».',
    yourAnswer: 'Твой ответ',
    answerSend: 'Ответить агенту',
    answerHintChat: 'Ответ уйдёт агенту в чат и комментарием в issue #{number}.',
    answerHintRestart: 'Ответ уйдёт комментарием в issue #{number}, а плагин снова запустит агента задачи и передаст ему ответ в чат.',
    answerHintQueue: 'Ответ уйдёт комментарием в issue #{number}, метка agent:blocked снимется — задача вернётся в очередь, и агент прочитает ответ в issue.',
    answerOther: 'Задачу ведёт {owner}: ответьте на том компьютере или в issue.',
    answerMvp: 'Это задача MVP: ответ на неё — в сессии Claude проекта.',
    answerOnWay: 'Ответ «{text}» в пути: {stage}. Плагин доведёт его сам; «Ответить агенту» — попробовать сейчас.',
    answerStageComment: 'комментарий в issue',
    answerStageAgent: 'записан в issue, агент его ещё не получил',
    answerStageLabels: 'агент получил, задача возвращается в работу',
    answerStuck: 'Ответ не дошёл: {detail}. Нажмите «Ответить агенту» ещё раз.',
    answerFailed: 'Не отправлено: {detail}',
    waitingNotice: '#{number} {title} ждёт твоего ответа',
    waitingNoticeBody: 'Проект {project}: ответ — в панели Agent Queue.',

    statusWorking: '{count} в работе',
    statusWaitingOne: '{count} ждёт тебя',
    statusWaitingMany: '{count} ждут тебя',
    statusProjects: 'Подключённых проектов: {projects}.',
    statusFailed: 'Очередь не прочитана: {projects}.'
  },
  en: {
    notConnected: 'Project not connected',
    notConnectedHint: "The project's queue settings and its tasks will appear here.",
    statusTooltip: 'Agent Queue: show or hide the right sidebar',
    project: 'Project',
    notConnectedMark: '{name} · not connected',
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
    testsTerminal: 'Tests #{number} · plugin',
    testsBanner: 'agent-queue: full tests at {sha}',
    afterTerminal: 'After merge #{number} · plugin',
    notifyMerged: '#{number} merged',
    notifySkipped: 'the steps after the merge skipped: the main checkout is not on {base}, not clean or diverged',
    notifyFailed: 'steps after the merge failed: {count}',
    notifyNotRemoved: 'the task workspace was not removed',

    ghMissing: 'No gh',
    ghMissingHint: 'Install the GitHub CLI (cli.github.com) and run gh auth login in a terminal, then press «Reload».',
    ghAuth: 'gh is not logged in to GitHub',
    ghAuthHint: 'Run gh auth login in a terminal, then press «Reload».',

    kitTitle: 'A project of the kit',
    kitHint: "The bash kit takes this project's tasks; this is its queue. The settings can be opened and saved from the panel. «Move to the plugin» hands the project to the plugin: it finishes the open tasks itself.",
    moveButton: 'Move to the plugin',
    moveChecking: 'Checking what the move will do…',
    movePlanFailed: 'The move could not be checked: {detail}',
    moveMvp: 'The MVP {issues} is open: its autopilot is the kit\'s — move the project after the MVP is accepted.',
    moveAutomationOff: 'The automation «{name}» on this computer will be switched off — Orca asks for permission.',
    moveAutomationAlready: 'The automation «{name}» on this computer is off already.',
    moveAutomationNone: 'No automation «{name}» on this computer — nothing to switch off.',
    moveRuleRemove: "The kit's rule leaves CLAUDE.md and AGENTS.md: the agents get the queue's rule from the plugin's MCP server.",
    moveRuleRemoveBoost: "The kit's rule leaves: .ai/guidelines/agent-queue.md and its section in CLAUDE.md and AGENTS.md; the agents get the queue's rule from the plugin's MCP server.",
    moveRuleFile: "The plugin's file rule takes the place of the kit's rule in CLAUDE.md and AGENTS.md: {why}.",
    moveRuleFileBoost: "The plugin's file rule takes the place of the kit's rule in .ai/guidelines/agent-queue.md and in CLAUDE.md and AGENTS.md: {why}.",
    moveWhyServer: "the plugin's MCP server does not run on this computer",
    moveWhyConnect: "no Claude of this project has connected to it on this computer yet",
    moveWhyChecks: 'the tests of this version of the plugin are not green on Linux, macOS and Windows ({detail})',
    moveSetupAdd: "The kit's worktree setup becomes the setup script of orca.yaml:",
    moveSetupSame: "orca.yaml has the kit's setup already.",
    moveSetupNone: 'The kit has no worktree setup — orca.yaml stays as it is.',
    moveSetupConflict: "Workspace setup: orca.yaml has another one than the kit — choose",
    moveSetupOrca: 'Keep the one of orca.yaml',
    moveSetupKit: "Take the kit's",
    moveCommit: "One commit to {base}: the mark of the move, the rule and orca.yaml. The kit stops taking the project's tasks on every computer; the plugin finishes the open ones.",
    moveRunning: 'Moving to the plugin…',
    moveDone: 'The project moved to the plugin: commit {commit} to {base}.',
    moveDoneNoCommit: 'The project moved to the plugin.',
    moveFailedTitle: 'The move stopped',
    moveContinue: 'Continue the move',
    movePendingTitle: 'The move from the kit is not finished',
    movePendingAutomation: "The kit's automation «{name}» on this computer is still on.",
    movePendingStopped: 'The move on this computer stopped at the step «{stage}».',
    moveStageAutomation: "switching the kit's automation off",
    moveStageCommit: 'the commit of the move',
    moveStagePush: 'the push of the commit to origin',
    movePendingPush: 'The commit of the move is not pushed to origin.',
    moveFinish: 'Finish the move',
    errMoveAutomation: "Orca did not switch the kit's automation off ({reason}): the move did not start. Press again.",
    errMoveAutomationCancelled: "Switching the kit's automation off was not allowed: the move did not start. Press again and allow it.",
    errMoveDirty: 'The main checkout has uncommitted changes in {files}: commit or drop them and press again.',
    errMoveYaml: 'orca.yaml cannot be changed: {detail}',
    errMoveChoice: 'Choose the workspace setup.',
    errMoveNotKit: 'The project is not on the kit.',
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
    notWritten: 'Not written:',

    queueEnabled: 'queue on',
    queueFilter: 'Which tasks to show',
    filterAll: 'All',
    filterWaiting: 'Waiting {count}',
    filterWorking: 'Working {count}',
    filterQueued: 'Queued {count}',
    groupWaiting: 'Waiting for you',
    groupWorking: 'In progress',
    groupQueued: 'Queue',
    groupMerged: 'Merged today',
    agentAsks: 'the agent asks',
    answer: 'answer',
    stepPicture: 'picture approved',
    stepTaken: 'taken',
    stepCode: 'writing code',
    stepTests: 'tests on the commit',
    stepReview: 'checking the report',
    stepMerge: 'PR and merge',
    stepOf: 'step {step} of {count}',
    next: 'next',
    waitsFor: 'waits for {deps}',
    deferredTill: 'deferred until {time}',
    inQueue: 'queued',
    mergedAt: 'PR merged · {time}',
    isNew: 'new',
    minutes: '{m} min',
    hours: '{h} h {m} min',
    days: '{d} d {h} h',
    lessThanMinute: 'under a minute',
    queueEmpty: 'No tasks',
    queueEmptyHint: "The project's tasks show here as soon as they are put into the queue.",
    groupEmpty: 'Nothing here',
    queueFailed: 'The queue was not read',
    queueStale: 'The list of {time}: it could not be read again ({detail}).',
    queueReadAt: 'Updated at {time}',

    openTask: 'Steps of the task',
    taskBack: 'Queue {project}',
    taskWorking: 'in progress',
    taskWaiting: 'waiting for you',
    taskQueued: 'queued',
    taskAgentBranch: '{agent} · branch {branch}',
    taskPicture: 'Picture approved',
    taskNoPicture: 'No picture',
    taskTaken: 'The plugin took the task and made the workspace',
    taskTaking: 'taking the task',
    taskPreparing: 'Orca prepares the workspace',
    taskCodeDone: 'The agent made the code and the self-check report',
    taskCode: 'The agent makes the code and the self-check report',
    taskTests: 'Full tests',
    taskTestsOn: 'Full tests at {sha}',
    taskTestsGoing: 'for {time}',
    taskReview: 'Check against «Готово, когда»',
    taskMerge: 'PR and merge',
    taskPr: 'pull request #{pr}',
    taskGoing: 'for {time}',
    taskMerged: 'merged',
    commitsOne: '{count} commit',
    commitsFew: '{count} commits',
    commitsMany: '{count} commits',
    reportTitle: 'Done when — by the agent’s report',
    reportNone: 'The agent has not handed in its self-check report yet.',
    reportStale: 'The report is of commit {sha}: the branch has newer commits — the agent writes it again.',
    reportTests: 'Full tests green',
    openAgent: 'Open the agent',
    picture: 'Picture',
    issue: 'Open the issue',
    stop: 'Stop',
    stopped: 'Stopped: {who}, {time}',
    stopFailed: 'Not stopped: {detail}',
    openFailed: 'Not opened: {detail}',
    taskBlocked: 'The task stopped',
    taskOther: '{owner} leads the task: its steps from its comments in the issue.',
    taskNotFound: 'Task #{number} is not among the open tasks of the queue.',

    answerOpen: "Answer the task's question",
    asksAgent: 'The agent asks',
    asksIssue: 'The agent asks in the issue',
    askUnread: "The agent's question was not read: it is in the agent's chat — «Open the agent».",
    yourAnswer: 'Your answer',
    answerSend: 'Answer the agent',
    answerHintChat: "The answer goes to the agent's chat and as a comment in issue #{number}.",
    answerHintRestart: "The answer goes as a comment in issue #{number}, and the plugin starts the task's agent again and gives it the answer in its chat.",
    answerHintQueue: 'The answer goes as a comment in issue #{number}, the label agent:blocked comes off — the task goes back to the queue, and its agent reads the answer in the issue.',
    answerOther: '{owner} leads the task: answer on that computer or in the issue.',
    answerMvp: 'This is a task of an MVP: it is answered in a Claude session of the project.',
    answerOnWay: 'The answer «{text}» is on its way: {stage}. The plugin takes it on itself; «Answer the agent» tries now.',
    answerStageComment: 'the comment in the issue',
    answerStageAgent: 'in the issue, not with the agent yet',
    answerStageLabels: 'the agent has it, the task goes back to work',
    answerStuck: 'The answer did not get through: {detail}. Press «Answer the agent» again.',
    answerFailed: 'Not sent: {detail}',
    waitingNotice: '#{number} {title} is waiting for your answer',
    waitingNoticeBody: 'Project {project}: answer in the Agent Queue panel.',

    statusWorking: '{count} working',
    statusWaitingOne: '{count} waiting for you',
    statusWaitingMany: '{count} waiting for you',
    statusProjects: 'Connected projects: {projects}.',
    statusFailed: 'Queue not read: {projects}.'
  }
}

/** The texts of a language. */
export function texts(language: Language): Texts {
  return TEXTS[language]
}

/** The text of the status bar item: how many tasks are in progress and how many wait for the owner. */
export function statusCounts(language: Language, working: number, waiting: number): string {
  const t = texts(language)
  const one = language === 'ru' ? waiting % 10 === 1 && waiting % 100 !== 11 : waiting === 1
  const waits = fill(one ? t.statusWaitingOne : t.statusWaitingMany, { count: waiting })
  return `${fill(t.statusWorking, { count: working })} · ${waits}`
}

/** «6 коммитов»: the number of commits with its word, as the language counts it. */
export function commitsText(language: Language, count: number): string {
  const t = texts(language)
  const n10 = count % 10
  const n100 = count % 100
  if (language === 'en') return fill(count === 1 ? t.commitsOne : t.commitsMany, { count })
  if (n10 === 1 && n100 !== 11) return fill(t.commitsOne, { count })
  if (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14)) return fill(t.commitsFew, { count })
  return fill(t.commitsMany, { count })
}

/** How long ago `since` was, at `now`, in minutes, hours and days. */
export function durationText(language: Language, since: number, now: number): string {
  const t = texts(language)
  const minutes = Math.max(0, Math.floor((now - since) / 60_000))
  if (minutes < 1) return t.lessThanMinute
  if (minutes < 60) return fill(t.minutes, { m: minutes })
  const hours = Math.floor(minutes / 60)
  if (hours < 24) return fill(t.hours, { h: hours, m: minutes % 60 })
  return fill(t.days, { d: Math.floor(hours / 24), h: hours % 24 })
}

/** A time of this computer's day, HH:MM. */
export function clockText(at: number): string {
  const d = new Date(at)
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

/** A text with each {name} replaced by its value. */
export function fill(text: string, values: Record<string, string | number>): string {
  return text.replace(/\{(\w+)\}/g, (all, name: string) => (name in values ? String(values[name]) : all))
}
