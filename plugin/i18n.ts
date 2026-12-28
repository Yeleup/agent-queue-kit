// The languages of the Agent Queue plugin and its interface texts. The person picks the language in Orca's Settings, under
// the plugin (the setting `language` of orca-plugin.json: its enum and default are LANGUAGES and DEFAULT_LANGUAGE here,
// plugin/manifest.test.ts checks that they agree); the panel and the worker read it with settings.get and follow its
// changes.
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
  /** Next to the heading «Agent Queue»: the version of the plugin (task #128). A no-break space between the word and
   *  the number keeps them on one line when it wraps under the heading. */
  version: string

  // The form (screen A1 of the picture).
  formTitle: string
  formHint: string
  editTitle: string
  baseBranch: string
  testsFull: string
  checkRun: string
  setup: string
  /** The groups of the form: «Агенты» and «Задачи». */
  groupAgents: string
  groupTasks: string
  /** «Делает задачи» and «Сверяет задачу с картиной · до постановки»: agent › model › effort. */
  agent: string
  review: string
  pickAgent: string
  pickModel: string
  pickEffort: string
  byDefault: string
  agentsHint: string
  maxInProgress: string
  noLimit: string
  more: string
  moreHint: string
  afterMerge: string
  afterMergeHint: string
  fixedSteps: string
  dataRule: string
  connect: string
  save: string
  cancel: string
  saving: string
  saveHint: string
  /** Under the empty field «Полные тесты» (task #132): the form connects or saves without the command. */
  testsEmptyConnect: string
  testsEmptySave: string
  testsEmptyPlaceholder: string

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
  moveAutomationOff: string
  moveAutomationAlready: string
  moveAutomationNone: string
  /** The line of the plan about the rule: the kit's rule out of {files}, nothing in its place; only when the files hold
   *  it. */
  moveRule: string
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
  // «Обновить правило» of versions before 0.3.6 (plugin/ruleupdate.ts): a commit of it left unpushed, which «Повторить»
  // sends — while it runs, done, refused; the refusals of any commit of the rule.
  ruleRunning: string
  ruleDone: string
  ruleDoneHint: string
  ruleFailedTitle: string
  ruleRetry: string
  errRuleNotPlugin: string
  errRulePush: string
  errRulePushDiverged: string
  // The field «Правило очереди в файлах проекта» in «Дополнительно» of the form (task #106; only while a block lies in
  // the files, task #122; plugin/ruleupdate.ts): the part of the hint of «Дополнительно»; the label; where the plugin's
  // block lies (the files, and what lies there) and its hint; broken markers; the confirmation of «Убрать правило»; the
  // button and what it does while it runs; the plaques after a press (done, refused) and over the queue — of «Записать
  // правило» too, for a commit of it an earlier version left unpushed; the refusals of the kit's rule and of broken
  // markers.
  moreHintRule: string
  ruleField: string
  ruleFieldShort: string
  ruleFieldOld: string
  ruleFieldHint: string
  ruleFieldBroken: string
  ruleRemoveButton: string
  ruleConfirmTitle: string
  ruleConfirmCommit: string
  ruleConfirmHint: string
  ruleConfirmRemove: string
  ruleRemoving: string
  ruleWriting: string
  ruleRemoved: string
  ruleRemovedHint: string
  ruleWritten: string
  ruleWrittenHint: string
  ruleRemoveFailedTitle: string
  ruleWriteFailedTitle: string
  errRuleKit: string
  errRuleBroken: string
  /** The last joint of a list of files: «a, b и c». */
  listAnd: string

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
  /** The title of the warning that the MCP server of the plugin did not start on this computer (its reason under it). */
  serverFailed: string

  // The queue of a connected project (screen A2).
  queueEnabled: string
  /** The switch «Очередь включена» switched off. */
  queueDisabled: string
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
  inQueue: string
  /** «вернулась с <computer>»: a task a computer gave back to the queue, its workspace not prepared there (task #108). */
  returnedFrom: string
  /** The card «На этом компьютере проект не подготовить» over the queue (task #108), its two buttons. */
  unpreparedTitle: string
  unpreparedText: string
  openSetup: string
  queueOnAgain: string
  /** «Готовность к работе ИИ» (task #125; the card of the project picked in the panel since task #132): the label of
   *  the project, the rows, the buttons, the line of a project with ✗, the wait for «Утверждаю», the task that prepares
   *  the project, a project without the command of the full tests and an empty one, the lines of their tasks. */
  readinessTitle: string
  readinessHere: string
  readinessFullName: string
  readinessNone: string
  readinessCheck: string
  readinessCheckAgain: string
  readinessCheckedBy: string
  readinessCheckedAt: string
  readinessAtToday: string
  readinessAtDay: string
  readinessComputer: string
  readinessMcp: string
  readinessProject: string
  readinessReady: string
  readinessFixedBad: string
  readinessOnComputer: string
  readinessIntended: string
  readinessFixed: string
  readinessRunning: string
  readinessFailed: string
  readinessHeld: string
  readinessAwaiting: string
  readinessPreparing: string
  readinessNoTests: string
  readinessNoTestsWhy: string
  readinessNoTestsHint: string
  readinessEmpty: string
  readinessEmptyOnly: string
  readinessEmptyNoCode: string
  readinessEmptyHint: string
  readinessWaits: string
  readinessWaitsTests: string
  readinessWaitsOne: string
  readinessFixedTask: string
  /** The consent to the setup of the project on this computer (task #144): the row of the card, its button, the
   *  question with the script, the folded card's time of the consent, the queue's wait for it. */
  setupApprove: string
  setupApproveWhy: string
  setupApproveButton: string
  setupUnread: string
  setupQuestion: string
  setupScriptLabel: string
  setupQuestionNote: string
  setupYes: string
  setupNotNow: string
  setupApprovedAt: string
  setupApproveFailed: string
  setupWaits: string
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
  /** The mark of a task whose agent was resumed without its model or effort (the hook of a launch does not run then). */
  resumedModel: string
  resumedEffort: string
  resumedBoth: string
  taskPicture: string
  taskNoPicture: string
  taskTaken: string
  taskTaking: string
  taskPreparing: string
  /** The step of Orca's setup (task #108): done, going on (its note), stopped with its exit code; «код 1» and the code
   *  of Orca's wait that ran out. */
  taskPrepared: string
  taskPreparingNote: string
  taskSetupFailed: string
  setupCode: string
  setupCodeTimeout: string
  /** The code step stopped: Claude Code waits on its first screen. */
  taskFirstScreen: string
  /** Orca skipped the setup (task #138): the step of the setup stopped, and the agent's step. */
  taskSetupSkipped: string
  taskAgentHalted: string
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
  /** The badge of a task the plugin stopped before its agent worked, and the card's text of each reason (task #108). */
  taskHalted: string
  haltSetup: string
  haltFirstScreen: string
  /** Orca skipped the setup orca.yaml asks for (task #138): the agent's terminal closed, or not. */
  haltSkipped: string
  haltSkippedOpen: string
  /** Task #144: Orca skipped the setup, not approved here — «Одобрить и продолжить»; approved, and Orca still skipped
   *  it; the workspace kept after the consent, and why. */
  haltConsent: string
  haltConsentOpen: string
  haltApproveContinue: string
  haltContinue: string
  haltSkippedApproved: string
  haltSkippedApprovedOpen: string
  haltKept: string
  haltKeptRetry: string
  keptChanged: string
  keptCommits: string
  keptUnknown: string
  keptLive: string
  keptFailed: string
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
  answerOnWay: string
  answerStageComment: string
  answerStageAgent: string
  answerStageLabels: string
  answerStuck: string
  answerFailed: string
  waitingNotice: string
  waitingNoticeBody: string

  // The agent stands while its task is in progress (task #142): the rows of the queue, the step, «Ждёт тебя».
  agentFailedRow: string
  stallCommandRow: string
  stallIdleRow: string
  stallErrorsRow: string
  wentOnHungRow: string
  wentOnLostRow: string
  wentOnHungStep: string
  wentOnLostStep: string
  stepErrorNote: string
  stepErrorNetwork: string
  stepErrorUnread: string
  stallCommandTitle: string
  stallIdleTitle: string
  stallErrorsTitle: string
  stallLastMessage: string
  stallCommandHangs: string
  stallCommandBefore: string
  stallErrorText: string
  stallUnread: string
  answerDraftCommand: string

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
    version: 'версия\u00a0{version}',

    formTitle: 'Проект ещё не подключён',
    formHint: 'Я посмотрел репозиторий и заполнил всё, что нашёл. Проверь и нажми «Подключить».',
    editTitle: 'Настройки очереди',
    baseBranch: 'Базовая ветка',
    testsFull: 'Полные тесты',
    checkRun: 'Проверить запуском',
    setup: 'Подготовка рабочего места',
    groupAgents: 'Агенты',
    groupTasks: 'Задачи',
    agent: 'Делает задачи',
    review: 'Сверяет задачу с картиной · до постановки',
    pickAgent: 'агент',
    pickModel: 'модель',
    pickEffort: 'effort',
    byDefault: 'по умолчанию',
    agentsHint: '«по умолчанию» — как в настройках самого агента (так работает сейчас).',
    maxInProgress: 'Задач одновременно',
    noLimit: 'без ограничения',
    more: 'Дополнительно',
    moreHint: 'после слияния · чего нельзя писать в задачах · подготовка рабочего места',
    afterMerge: 'После слияния',
    afterMergeHint: 'Команды в основной копии после слияния задачи, по одной в строке.',
    fixedSteps: 'Шаги с условиями — как в файле, форма их не меняет:',
    dataRule: 'Чего нельзя писать в задачах',
    connect: 'Подключить проект',
    save: 'Сохранить',
    cancel: 'Отмена',
    saving: 'Сохраняю…',
    saveHint: 'Сохранится в .agent-queue/config.json и уйдёт коммитом в {base}.',
    testsEmptyConnect: 'Без команды тестов задачи не берутся. После подключения её подготовит ИИ — кнопкой «Подготовить с ИИ», или впишете сами.',
    testsEmptySave: 'Без команды тестов задачи не берутся. После сохранения её подготовит ИИ — кнопкой «Подготовить с ИИ», или впишете сами.',
    testsEmptyPlaceholder: 'можно оставить пустым',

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
    moveAutomationOff: 'Автоматизация «{name}» на этом компьютере выключится — Orca спросит разрешение.',
    moveAutomationAlready: 'Автоматизация «{name}» на этом компьютере уже выключена.',
    moveAutomationNone: 'Автоматизации «{name}» на этом компьютере нет — выключать нечего.',
    moveRule: 'Правило кита уйдёт из {files}, вместо него ничего не встанет: правило очереди Claude берёт у плагина.',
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
    savedConnect: 'Подключено: коммит {commit} в {base} · новые задачи — {agent}',
    savedEdit: 'Сохранено: коммит {commit} в {base} · новые задачи — {agent}',
    savedNothing: 'Изменений нет: файл уже такой.',
    labelsCreated: 'Созданы метки в GitHub: {labels}.',
    ruleRunning: 'Обновляю правило…',
    ruleDone: 'Правило обновлено: коммит {commit} в {base}',
    ruleDoneHint: 'В {files} теперь короткий блок.',
    ruleFailedTitle: 'Правило не обновлено',
    ruleRetry: 'Повторить',
    errRuleNotPlugin: 'Проект не переведён на плагин: правило в его файлах ведёт кит.',
    moreHintRule: 'правило в файлах проекта',
    ruleField: 'Правило очереди в файлах проекта',
    ruleFieldShort: 'блок правила плагина',
    ruleFieldOld: 'полная копия правила плагина (старая)',
    ruleFieldHint: 'Блок больше не нужен: правило очереди Claude берёт у плагина. Уберите его одним коммитом.',
    ruleFieldBroken: '{file}: метки блока agent-queue не по порядку или не по одному разу ({marks}) — поправьте файл руками. Пока он не исправлен, «Убрать правило» недоступна.',
    ruleRemoveButton: 'Убрать правило',
    ruleConfirmTitle: 'Убрать правило из {files}?',
    ruleConfirmCommit: 'Сразу один коммит в {base} — «Сохранить» для этого не нужен.',
    ruleConfirmHint: 'Очередь работает дальше: агенты, которых запускает Orca с плагином, берут правило у плагина. Сессия без плагина про очередь не узнает.',
    ruleConfirmRemove: 'Убрать',
    ruleRemoving: 'Убираю правило…',
    ruleWriting: 'Записываю правило…',
    ruleRemoved: 'Правило убрано: коммит {commit} в {base}',
    ruleRemovedHint: 'В {files} блока плагина больше нет.',
    ruleWritten: 'Правило записано: коммит {commit} в {base}',
    ruleWrittenHint: 'В {files} снова короткий блок плагина.',
    ruleRemoveFailedTitle: 'Правило не убрано',
    ruleWriteFailedTitle: 'Правило не записано',
    errRuleKit: 'В файлах правила — правило кита: его ведёт кит, а не плагин. Файлы не изменены.',
    errRuleBroken: '{file}: метки блока agent-queue не по порядку или не по одному разу ({marks}) — поправьте файл руками и нажмите ещё раз. Файлы не изменены.',
    errRulePush: 'Push не прошёл ({detail}): коммит {commit} остался в основной копии неотправленным. «Повторить» отправит его же — второго коммита не будет.',
    errRulePushDiverged: 'Базовая ветка разошлась с origin: коммит {commit} не ложится на origin/{base}. Сведите {base} с origin/{base} руками и нажмите «Повторить».',
    listAnd: ' и ',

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

    queueEnabled: 'очередь включена',
    queueDisabled: 'очередь выключена',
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
    inQueue: 'в очереди',
    returnedFrom: 'вернулась с {machine}',
    unpreparedTitle: 'На этом компьютере проект не подготовить',
    unpreparedText:
      'Подготовка рабочего места задачи #{number} не прошла ({code}), а здесь подготовка {project} ещё ни разу не проходила. Задача вернулась в очередь, её возьмёт другой компьютер. Очередь проекта на этом компьютере выключена.',
    openSetup: 'Открыть терминал Setup',
    queueOnAgain: 'Включить очередь снова',
    readinessTitle: 'Готовность к работе ИИ',
    readinessHere: 'этот компьютер',
    readinessFullName: 'Полное название: {name}',
    readinessNone:
      'Ещё не проверялся. Агент проверит этот компьютер и проект {project} и сразу покажет картину: что исправит на компьютере и что сделает задача подготовки проекта. После вашего «Утверждаю» исправит и поставит задачу.',
    readinessCheck: '🤖 Подготовить с ИИ',
    readinessCheckAgain: 'Проверить снова',
    readinessCheckedBy: 'проверил агент · {time}',
    readinessCheckedAt: 'проверено {when}',
    readinessAtToday: 'в {time}',
    readinessAtDay: '{date} в {time}',
    readinessComputer: 'Компьютер',
    readinessMcp: 'MCP-серверы',
    readinessProject: 'Проект',
    readinessReady: '✓ {project} готов к работе ИИ',
    readinessFixedBad: '✗ снят задачей #{number} {when}',
    readinessOnComputer: 'компьютер',
    readinessIntended: 'так задумано',
    readinessFixed: 'исправлено задачей #{number} · {time}',
    readinessRunning: 'Агент проверки открыт в основной копии {project}: отвечайте на его вопросы там. Итог появится здесь.',
    readinessFailed: 'Агент проверки не запустился: {detail}',
    readinessHeld: 'Задачи {project} на этом компьютере не берутся, кроме задачи подготовки.',
    readinessAwaiting: 'Агент проверки показывает картину подготовки — ждёт вашего «Утверждаю».',
    readinessPreparing: 'Проект готовит задача #{number}',
    readinessNoTests: 'Нет команды тестов — задачи не берутся',
    readinessNoTestsWhy: 'без полных тестов плагин не вливает задачи',
    readinessNoTestsHint:
      'Агент проверит компьютер и проект и сразу покажет картину подготовки: тесты и их команда, рабочее место, CLAUDE.md и правила. Или впишите команду сами в «Настройках очереди».',
    readinessEmpty: 'Проект пустой',
    readinessEmptyOnly: 'в нём пока только {files} — готовить нечего',
    readinessEmptyNoCode: 'в нём пока нет кода — готовить нечего',
    readinessEmptyHint: 'Тесты и рабочее место подготовит первая задача вместе с кодом. Пока команды тестов нет, задачи берутся по одной.',
    readinessWaits: 'ждёт готовности проекта',
    readinessWaitsTests: 'ждёт команды тестов',
    readinessWaitsOne: 'ждёт: пока нет команды тестов, задачи берутся по одной',
    readinessFixedTask: '✗ {project} снят',
    setupApprove: 'Одобрите подготовку рабочего места',
    setupApproveWhy: 'Перед каждой задачей Orca выполняет на этом компьютере скрипт проекта. Нужно ваше согласие, один раз.',
    setupApproveButton: 'Одобрить подготовку',
    setupUnread: 'Скрипт подготовки из orca.yaml базовой ветки не прочитан ({why}): согласие спрошу, когда он прочитается.',
    setupQuestion: 'Выполнять этот скрипт на этом компьютере?',
    setupScriptLabel: 'Скрипт подготовки рабочего места',
    setupQuestionNote: 'Согласие действует и после изменений скрипта, как «Всегда доверять» в Orca.',
    setupYes: 'Одобрить',
    setupNotNow: 'Не сейчас',
    setupApprovedAt: 'подготовка одобрена {when}',
    setupApproveFailed: 'Согласие не дано: {detail}',
    setupWaits: 'ждёт одобрения подготовки',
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
    resumedModel: 'после возобновления — модель по умолчанию',
    resumedEffort: 'после возобновления — effort по умолчанию',
    resumedBoth: 'после возобновления — модель и effort по умолчанию',
    taskPicture: 'Картина утверждена',
    taskNoPicture: 'Без картины',
    taskTaken: 'Плагин взял задачу и создал рабочее место',
    taskTaking: 'берёт задачу',
    taskPreparing: 'Orca готовит рабочее место',
    taskPrepared: 'Orca подготовила рабочее место',
    taskPreparingNote: 'Агент начнёт после подготовки. Плагин ждёт и агента не трогает.',
    taskSetupFailed: 'Подготовка не прошла ({code}). Агент не запущен.',
    setupCode: 'код {code}',
    setupCodeTimeout: 'код {code}: Orca не дождалась её конца за 2 ч',
    taskFirstScreen: 'Claude Code ждёт ответа на своём первом экране.',
    taskSetupSkipped: 'пропущено',
    taskAgentHalted: 'агент остановлен',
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
    taskHalted: 'задача остановлена',
    haltSetup:
      'Подготовка рабочего места «{workspace}» не прошла ({code}), агента не запускал. Посмотрите терминал Setup в этом рабочем месте. Когда причина устранена, удалите рабочее место и снимите метку agent:blocked: плагин создаст новое, и Orca подготовит его заново.',
    haltFirstScreen:
      'Claude Code на этом компьютере запущен впервые и ждёт ответа на своём первом экране. Откройте терминал агента в рабочем месте «{workspace}», пройдите первый запуск и снимите метку agent:blocked: агент получит задачу в том же терминале.',
    haltSkipped:
      'Orca не запустила подготовку рабочего места «{workspace}»: в orca.yaml проекта она есть (setup, wait-for-setup), а агент стартовал без неё — его терминал закрыт. Проверьте в настройках проекта {project} в Orca, что подготовка запускается для новых рабочих мест. Потом удалите рабочее место и снимите метку agent:blocked: плагин создаст новое, и Orca подготовит его.',
    haltSkippedOpen:
      'Orca не запустила подготовку рабочего места «{workspace}»: в orca.yaml проекта она есть (setup, wait-for-setup), а агент стартовал без неё — его терминал закрыть не удалось: агент мог продолжить работу без подготовки, закройте его терминал сами. Проверьте в настройках проекта {project} в Orca, что подготовка запускается для новых рабочих мест. Потом удалите рабочее место и снимите метку agent:blocked: плагин создаст новое, и Orca подготовит его.',
    haltConsent:
      'Orca не подготовила рабочее место «{workspace}»: подготовка не одобрена на этом компьютере. Агент остановлен. Одобрите — плагин сам создаст новое рабочее место и запустит агента.',
    haltConsentOpen:
      'Orca не подготовила рабочее место «{workspace}»: подготовка не одобрена на этом компьютере. Терминал агента закрыть не удалось: агент мог продолжить работу без подготовки — закройте его терминал сами. Одобрите — плагин сам создаст новое рабочее место и запустит агента.',
    haltApproveContinue: 'Одобрить и продолжить',
    haltContinue: 'Продолжить',
    haltSkippedApproved:
      'Orca не запустила подготовку рабочего места «{workspace}», хотя она одобрена на этом компьютере и плагин просил её явно: агент стартовал без неё — его терминал закрыт. Проверьте в настройках проекта {project} в Orca запуск подготовки и источник команд. Потом удалите рабочее место и снимите метку agent:blocked: плагин создаст новое и запустит подготовку.',
    haltSkippedApprovedOpen:
      'Orca не запустила подготовку рабочего места «{workspace}», хотя она одобрена на этом компьютере и плагин просил её явно: агент стартовал без неё — его терминал закрыть не удалось, закройте его сами. Проверьте в настройках проекта {project} в Orca запуск подготовки и источник команд. Потом удалите рабочее место и снимите метку agent:blocked: плагин создаст новое и запустит подготовку.',
    haltKept:
      'Подготовка одобрена, но рабочее место «{workspace}» плагин не удалил: {why}. Удалите его сами, если работа в нём не нужна, и снимите метку agent:blocked или нажмите «Продолжить»: плагин создаст новое рабочее место с подготовкой и запустит агента.',
    haltKeptRetry:
      'Подготовка одобрена, но рабочее место «{workspace}» плагин не удалил: {why}. Нажмите «Продолжить» ещё раз или удалите его сами и снимите метку agent:blocked.',
    keptChanged: 'в нём есть изменения в файлах',
    keptCommits: 'в нём есть коммиты, которых не было при его создании',
    keptUnknown: 'не установить, с какого коммита оно создано',
    keptLive: 'в нём работает агент — он мог продолжить без подготовки, закройте его терминал',
    keptFailed: 'команда Orca его не удалила',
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
    answerOnWay: 'Ответ «{text}» в пути: {stage}. Плагин доведёт его сам; «Ответить агенту» — попробовать сейчас.',
    answerStageComment: 'комментарий в issue',
    answerStageAgent: 'записан в issue, агент его ещё не получил',
    answerStageLabels: 'агент получил, задача возвращается в работу',
    answerStuck: 'Ответ не дошёл: {detail}. Нажмите «Ответить агенту» ещё раз.',
    answerFailed: 'Не отправлено: {detail}',
    waitingNotice: '#{number} {title} ждёт твоего ответа',
    waitingNoticeBody: 'Проект {project}: ответ — в панели Agent Queue.',

    agentFailedRow: 'агент остановился с ошибкой {when} — плагин продолжит сам',
    stallCommandRow: 'агент ждёт фоновую команду больше часа',
    stallIdleRow: 'агент закончил ход без отчёта',
    stallErrorsRow: 'агент три раза остановился с ошибкой',
    wentOnHungRow: 'фоновая команда шла больше часа — плагин сам продолжил агента {when}',
    wentOnLostRow: 'фоновой команды больше нет — плагин сам продолжил агента {when}',
    wentOnHungStep: 'Фоновая команда шла больше часа после конца хода. {when} плагин сам продолжил агента. Зависнет снова — позовёт тебя.',
    wentOnLostStep: 'Фоновой команды больше нет: Orca или компьютер перезапускали. {when} плагин сам продолжил агента.',
    stepErrorNote: 'Остановился с ошибкой {when}: {why} Плагин продолжит тот же чат, когда появится интернет. Попытка {attempt} из {of}.',
    stepErrorNetwork: 'нет связи с сервером {agent}',
    stepErrorUnread: 'текст ошибки — в чате агента',
    stallCommandTitle: 'Агент больше часа ждёт фоновую команду',
    stallIdleTitle: 'Агент закончил ход без отчёта',
    stallErrorsTitle: 'Агент три раза остановился с ошибкой',
    stallLastMessage: 'Последнее сообщение агента: «{text}»',
    stallCommandHangs: 'Возможно, команда зависла.',
    stallCommandBefore: 'Плагин уже продолжал агента сам {when}.',
    stallErrorText: 'Текст ошибки: «{text}»',
    stallUnread: 'Сообщение агента не прочитано: оно в чате агента — «Открыть агента».',
    answerDraftCommand: 'Проверь фоновую команду: если зависла — останови её и продолжай задачу.',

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
    version: 'version\u00a0{version}',

    formTitle: 'The project is not connected yet',
    formHint: 'I looked at the repository and filled in everything I found. Check it and press «Connect».',
    editTitle: 'Queue settings',
    baseBranch: 'Base branch',
    testsFull: 'Full tests',
    checkRun: 'Check by running',
    setup: 'Workspace setup',
    groupAgents: 'Agents',
    groupTasks: 'Tasks',
    agent: 'Does the tasks',
    review: 'Compares a task with its picture · before it is enqueued',
    pickAgent: 'agent',
    pickModel: 'model',
    pickEffort: 'effort level',
    byDefault: 'default',
    agentsHint: '«default» — as in the settings of the agent itself (as it works now).',
    maxInProgress: 'Tasks at a time',
    noLimit: 'no limit',
    more: 'More',
    moreHint: 'after merge · what never goes into tasks · workspace setup',
    afterMerge: 'After merge',
    afterMergeHint: 'Commands in the main checkout after a task is merged, one per line.',
    fixedSteps: 'Steps with conditions — as in the file, the form does not change them:',
    dataRule: 'What never goes into tasks',
    connect: 'Connect the project',
    save: 'Save',
    cancel: 'Cancel',
    saving: 'Saving…',
    saveHint: 'Saved to .agent-queue/config.json and committed to {base}.',
    testsEmptyConnect: 'Without a test command no tasks are taken. After connecting, AI prepares it — with «Prepare with AI» —, or you type it in yourself.',
    testsEmptySave: 'Without a test command no tasks are taken. After saving, AI prepares it — with «Prepare with AI» —, or you type it in yourself.',
    testsEmptyPlaceholder: 'may stay empty',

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
    moveAutomationOff: 'The automation «{name}» on this computer will be switched off — Orca asks for permission.',
    moveAutomationAlready: 'The automation «{name}» on this computer is off already.',
    moveAutomationNone: 'No automation «{name}» on this computer — nothing to switch off.',
    moveRule: "The kit's rule leaves {files}, and nothing takes its place: Claude takes the rule of the queue from the plugin.",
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
    savedConnect: 'Connected: commit {commit} to {base} · new tasks — {agent}',
    savedEdit: 'Saved: commit {commit} to {base} · new tasks — {agent}',
    savedNothing: 'Nothing changed: the file says it already.',
    labelsCreated: 'Labels created in GitHub: {labels}.',
    ruleRunning: 'Updating the rule…',
    ruleDone: 'Rule updated: commit {commit} to {base}',
    ruleDoneHint: 'There is the short block in {files} now.',
    ruleFailedTitle: 'Rule not updated',
    ruleRetry: 'Retry',
    errRuleNotPlugin: 'The project is not moved to the plugin: the kit leads the rule in its files.',
    moreHintRule: 'the rule in the project files',
    ruleField: 'The rule of the queue in the project files',
    ruleFieldShort: "the block of the plugin's rule",
    ruleFieldOld: "the full copy of the plugin's rule (old)",
    ruleFieldHint: 'The block is no longer needed: Claude takes the rule of the queue from the plugin. Remove it with one commit.',
    ruleFieldBroken: '{file}: the markers of the agent-queue block are out of order or not once each ({marks}) — mend the file by hand. Until then «Remove the rule» is unavailable.',
    ruleRemoveButton: 'Remove the rule',
    ruleConfirmTitle: 'Remove the rule from {files}?',
    ruleConfirmCommit: 'One commit to {base} right away — no «Save» needed for it.',
    ruleConfirmHint: 'The queue goes on working: the agents Orca launches with the plugin take the rule from the plugin. A session without the plugin will not learn about the queue.',
    ruleConfirmRemove: 'Remove',
    ruleRemoving: 'Removing the rule…',
    ruleWriting: 'Writing the rule…',
    ruleRemoved: 'Rule removed: commit {commit} to {base}',
    ruleRemovedHint: "There is no block of the plugin in {files} any more.",
    ruleWritten: 'Rule written: commit {commit} to {base}',
    ruleWrittenHint: "There is the plugin's short block in {files} again.",
    ruleRemoveFailedTitle: 'Rule not removed',
    ruleWriteFailedTitle: 'Rule not written',
    errRuleKit: "The rule files hold the kit's rule: the kit leads it, not the plugin. The files are unchanged.",
    errRuleBroken: '{file}: the markers of the agent-queue block are out of order or not once each ({marks}) — mend the file by hand and press again. The files are unchanged.',
    errRulePush: 'The push failed ({detail}): the commit {commit} stays unpushed in the main checkout. «Retry» pushes that same commit — there will be no second one.',
    errRulePushDiverged: 'The base branch diverged from origin: the commit {commit} does not fit on origin/{base}. Reconcile {base} with origin/{base} by hand and press «Retry».',
    listAnd: ' and ',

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

    queueEnabled: 'queue on',
    queueDisabled: 'queue off',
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
    inQueue: 'queued',
    returnedFrom: 'returned from {machine}',
    unpreparedTitle: 'The project cannot be prepared on this computer',
    unpreparedText:
      'The setup of the workspace of task #{number} failed ({code}), and the setup of {project} has never passed here. The task went back to the queue: another computer will take it. The queue of the project is off on this computer.',
    openSetup: 'Open the Setup terminal',
    queueOnAgain: 'Switch the queue on again',
    readinessTitle: 'Readiness for AI work',
    readinessHere: 'this computer',
    readinessFullName: 'Full name: {name}',
    readinessNone:
      'Not checked yet. An agent checks this computer and the project {project} and at once shows a picture: what it fixes on the computer and what the task preparing the project does. After your «Утверждаю» it fixes them and enqueues the task.',
    readinessCheck: '🤖 Prepare with AI',
    readinessCheckAgain: 'Check again',
    readinessCheckedBy: 'checked by an agent · {time}',
    readinessCheckedAt: 'checked {when}',
    readinessAtToday: 'at {time}',
    readinessAtDay: 'on {date} at {time}',
    readinessComputer: 'Computer',
    readinessMcp: 'MCP servers',
    readinessProject: 'Project',
    readinessReady: '✓ {project} is ready for AI work',
    readinessFixedBad: '✗ removed by task #{number} {when}',
    readinessOnComputer: 'computer',
    readinessIntended: 'intended',
    readinessFixed: 'fixed by task #{number} · {time}',
    readinessRunning: 'The agent of the check is open in the main checkout of {project}: answer its questions there. The verdict will show here.',
    readinessFailed: 'The agent of the check did not start: {detail}',
    readinessHeld: 'Tasks of {project} are not taken on this computer, except the preparation task.',
    readinessAwaiting: 'The agent of the check shows the picture of the preparation — it waits for your «Утверждаю».',
    readinessPreparing: 'Task #{number} prepares the project',
    readinessNoTests: 'No test command — tasks are not taken',
    readinessNoTestsWhy: 'without the full tests the plugin merges no task',
    readinessNoTestsHint:
      'An agent checks the computer and the project and at once shows the picture of the preparation: the tests and their command, the workspace, CLAUDE.md and the rules. Or type the command in yourself in «Queue settings».',
    readinessEmpty: 'The project is empty',
    readinessEmptyOnly: 'it holds only {files} so far — nothing to prepare',
    readinessEmptyNoCode: 'no code in it yet — nothing to prepare',
    readinessEmptyHint: 'The first task prepares the tests and the workspace along with the code. Until there is a test command, tasks are taken one at a time.',
    readinessWaits: 'waits for the project to be ready',
    readinessWaitsTests: 'waits for a test command',
    readinessWaitsOne: 'waits: until there is a test command, tasks are taken one at a time',
    readinessFixedTask: '✗ of {project} removed',
    setupApprove: 'Approve the setup of the workspaces',
    setupApproveWhy: "Before every task Orca runs the project's script on this computer. It needs your consent, once.",
    setupApproveButton: 'Approve the setup',
    setupUnread: "The setup script of orca.yaml of the base branch was not read ({why}): the consent is asked once it is read.",
    setupQuestion: 'Run this script on this computer?',
    setupScriptLabel: 'The setup script of the workspaces',
    setupQuestionNote: 'The consent holds after changes of the script too, like «Always trust» in Orca.',
    setupYes: 'Approve',
    setupNotNow: 'Not now',
    setupApprovedAt: 'setup approved {when}',
    setupApproveFailed: 'No consent given: {detail}',
    setupWaits: 'waits for the setup to be approved',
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
    resumedModel: 'resumed — the default model',
    resumedEffort: 'resumed — the default effort',
    resumedBoth: 'resumed — the default model and effort',
    taskPicture: 'Picture approved',
    taskNoPicture: 'No picture',
    taskTaken: 'The plugin took the task and made the workspace',
    taskTaking: 'taking the task',
    taskPreparing: 'Orca prepares the workspace',
    taskPrepared: 'Orca prepared the workspace',
    taskPreparingNote: 'The agent starts after the setup. The plugin waits and leaves the agent alone.',
    taskSetupFailed: 'The setup failed ({code}). No agent started.',
    setupCode: 'exit {code}',
    setupCodeTimeout: 'exit {code}: Orca stopped waiting for it after 2 h',
    taskFirstScreen: 'Claude Code waits for an answer on its first screen.',
    taskSetupSkipped: 'skipped',
    taskAgentHalted: 'agent stopped',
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
    taskHalted: 'stopped',
    haltSetup:
      'The setup of the workspace «{workspace}» failed ({code}); no agent was started. Look at the Setup terminal of this workspace. Once the cause is fixed, remove the workspace and take the label agent:blocked off: the plugin makes a new one, and Orca prepares it anew.',
    haltFirstScreen:
      'Claude Code runs on this computer for the first time and waits for an answer on its first screen. Open the agent\'s terminal in the workspace «{workspace}», go through the first run and take the label agent:blocked off: the agent gets the task in the same terminal.',
    haltSkipped:
      'Orca did not run the setup of the workspace «{workspace}»: the project\'s orca.yaml has one (setup, wait-for-setup), yet the agent started without it — its terminal is closed. Check in the settings of the project {project} in Orca that the setup runs for new workspaces. Then remove the workspace and take the label agent:blocked off: the plugin makes a new one, and Orca prepares it.',
    haltSkippedOpen:
      'Orca did not run the setup of the workspace «{workspace}»: the project\'s orca.yaml has one (setup, wait-for-setup), yet the agent started without it — its terminal could not be closed: the agent may have gone on working without the setup, close its terminal yourself. Check in the settings of the project {project} in Orca that the setup runs for new workspaces. Then remove the workspace and take the label agent:blocked off: the plugin makes a new one, and Orca prepares it.',
    haltConsent:
      'Orca did not prepare the workspace «{workspace}»: the setup is not approved on this computer. The agent is stopped. Approve it — the plugin makes a new workspace and starts the agent itself.',
    haltConsentOpen:
      "Orca did not prepare the workspace «{workspace}»: the setup is not approved on this computer. The agent's terminal could not be closed: the agent may have gone on working without the setup — close its terminal yourself. Approve it — the plugin makes a new workspace and starts the agent itself.",
    haltApproveContinue: 'Approve and continue',
    haltContinue: 'Continue',
    haltSkippedApproved:
      'Orca did not run the setup of the workspace «{workspace}», though it is approved on this computer and the plugin asked for it explicitly: the agent started without it — its terminal is closed. Check the setup run and the command source in the settings of the project {project} in Orca. Then remove the workspace and take the label agent:blocked off: the plugin makes a new one and runs the setup.',
    haltSkippedApprovedOpen:
      'Orca did not run the setup of the workspace «{workspace}», though it is approved on this computer and the plugin asked for it explicitly: the agent started without it — its terminal could not be closed, close it yourself. Check the setup run and the command source in the settings of the project {project} in Orca. Then remove the workspace and take the label agent:blocked off: the plugin makes a new one and runs the setup.',
    haltKept:
      'The setup is approved, yet the plugin did not remove the workspace «{workspace}»: {why}. Remove it yourself if its work is not needed, and take the label agent:blocked off or press «Continue»: the plugin makes a new workspace with the setup and starts the agent.',
    haltKeptRetry:
      'The setup is approved, yet the plugin did not remove the workspace «{workspace}»: {why}. Press «Continue» again, or remove it yourself and take the label agent:blocked off.',
    keptChanged: 'it has changes in its files',
    keptCommits: 'it has commits it did not have when it was made',
    keptUnknown: 'the commit it was made on is not known',
    keptLive: 'an agent works in it — it may have gone on without the setup, close its terminal',
    keptFailed: "Orca's command did not remove it",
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
    answerOnWay: 'The answer «{text}» is on its way: {stage}. The plugin takes it on itself; «Answer the agent» tries now.',
    answerStageComment: 'the comment in the issue',
    answerStageAgent: 'in the issue, not with the agent yet',
    answerStageLabels: 'the agent has it, the task goes back to work',
    answerStuck: 'The answer did not get through: {detail}. Press «Answer the agent» again.',
    answerFailed: 'Not sent: {detail}',
    waitingNotice: '#{number} {title} is waiting for your answer',
    waitingNoticeBody: 'Project {project}: answer in the Agent Queue panel.',

    agentFailedRow: 'the agent stopped with an error {when} — the plugin goes on by itself',
    stallCommandRow: 'the agent waits for a background command over an hour',
    stallIdleRow: 'the agent ended its turn without a report',
    stallErrorsRow: 'the agent stopped with an error three times',
    wentOnHungRow: 'the background command ran over an hour — the plugin went on with the agent by itself {when}',
    wentOnLostRow: 'the background command is gone — the plugin went on with the agent by itself {when}',
    wentOnHungStep: 'The background command ran for over an hour after the end of the turn. {when} the plugin went on with the agent by itself. If it hangs again, the plugin calls you.',
    wentOnLostStep: 'The background command is gone: Orca or the computer was restarted. {when} the plugin went on with the agent by itself.',
    stepErrorNote: 'Stopped with an error {when}: {why} The plugin goes on with the same chat once the internet is back. Try {attempt} of {of}.',
    stepErrorNetwork: 'no connection to the {agent} server',
    stepErrorUnread: "the error is in the agent's chat",
    stallCommandTitle: 'The agent waits for a background command over an hour',
    stallIdleTitle: 'The agent ended its turn without a report',
    stallErrorsTitle: 'The agent stopped with an error three times',
    stallLastMessage: "The agent's last message: «{text}»",
    stallCommandHangs: 'The command may hang.',
    stallCommandBefore: 'The plugin already went on with the agent by itself {when}.',
    stallErrorText: 'The error: «{text}»',
    stallUnread: "The agent's message was not read: it is in the agent's chat — «Open the agent».",
    answerDraftCommand: 'Check the background command: if it hangs, stop it and go on with the task.',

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

/** When a check was made, on this computer's clock: «14:32» today, «14.12 14:32» another day. */
export function stampText(at: number, now: number): string {
  const d = new Date(at)
  const n = new Date(now)
  const day = `${String(d.getDate()).padStart(2, '0')}.${String(d.getMonth() + 1).padStart(2, '0')}`
  const same = d.getFullYear() === n.getFullYear() && d.getMonth() === n.getMonth() && d.getDate() === n.getDate()
  return same ? clockText(at) : `${day} ${clockText(at)}`
}

/** «в 14:32» today, «14.12 в 14:32» another day. */
export function whenCheckedText(language: Language, at: number, now: number): string {
  const t = texts(language)
  const d = new Date(at)
  const n = new Date(now)
  const same = d.getFullYear() === n.getFullYear() && d.getMonth() === n.getMonth() && d.getDate() === n.getDate()
  const date = `${String(d.getDate()).padStart(2, '0')}.${String(d.getMonth() + 1).padStart(2, '0')}`
  return same ? fill(t.readinessAtToday, { time: clockText(at) }) : fill(t.readinessAtDay, { date, time: clockText(at) })
}

/** A phrase as the start of a sentence: «В 14:32», «At 14:32». */
export function sentenceStart(text: string): string {
  return text.charAt(0).toUpperCase() + text.slice(1)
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

/** Files as a list in a sentence: «CLAUDE.md и AGENTS.md», «a, b и c». */
export function filesText(language: Language, files: readonly string[]): string {
  if (files.length <= 1) return files.join('')
  return `${files.slice(0, -1).join(', ')}${texts(language).listAnd}${files[files.length - 1]}`
}

/** A text with each {name} replaced by its value. */
export function fill(text: string, values: Record<string, string | number>): string {
  return text.replace(/\{(\w+)\}/g, (all, name: string) => (name in values ? String(values[name]) : all))
}
