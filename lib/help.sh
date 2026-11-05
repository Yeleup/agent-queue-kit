# shellcheck shell=bash
# The help of each command of agent-queue, `agent-queue <command> -h|--help`: what the owner or an entry session reads
# before running a command, in Russian like usage() of bin/agent-queue. bin/agent-queue sources this file only for a
# help request, before any tool, config, git or GitHub call, so the help works in any directory and changes nothing.
#
#   aq_help <command>   the command's help on stdout; status 3, nothing printed, for a command without one
#
# bin/agent-queue asks only for the help of a command of its dispatch and takes any status but 0 (3 included: an older or
# broken copy of this file) for an error: a help request never runs the command.
#
# Each help is short: the synopsis, the arguments, the exit codes that matter, what the command changes; the details
# stay in the headers of the scripts and README.md. The help of a queue command starts with its synopsis from the header
# of lib/queue.sh word for word (tests/help-check.sh compares them): a change of the arguments there changes it here.

aq_help() {
    case "$1" in
        setup-labels)
            cat <<'EOF'
agent-queue setup-labels

Создаёт метки очереди agent, agent:in-progress и agent:blocked в репозитории проекта (repo конфига) или обновляет
их цвет и описание.

Код 0 — метки готовы, 1 — ошибка.
Меняет: метки репозитория на GitHub.
EOF
            ;;
        enqueue)
            cat <<'EOF'
agent-queue enqueue <title> [body-file|-]
agent-queue enqueue --kit <title> [body-file|-]

Ставит задачу в очередь: создаёт issue с меткой agent (и метки очереди, если их нет) и печатает его URL.

  <title>     заголовок задачи
  body-file   файл с описанием задачи; «-» — описание из stdin; без него описание пустое
  --kit       очередь самого кита (проект agent-queue-kit из ~/.config/agent-queue-kit/projects) из любого
              каталога; файл описания ищется от текущего каталога

Зависимость — строка описания, которая начинается со слов «Зависит от» (или «Depends on»):
  Зависит от #12
  Зависит от #12, #15
  Depends on #12
Пока открыта хоть одна из этих задач (issue или PR этого репозитория), задачу не берут в работу, а
agent-queue list показывает её с waits:#12 (waits:#12? — такого номера в репозитории нет: задача ждёт, пока строку
не исправят). Разметка Markdown в начале строки (список, флажок, цитата, **…**) не мешает, ссылка …/issues/12 тоже
считается; «Не зависит от #12» — не зависимость. «Связано с #12» — только пометка, задачу не держит.

Код 0 — задача создана, 1 — ошибка.
Меняет: GitHub — новый issue, метки очереди, если их не было.
EOF
            ;;
        enqueue-plan)
            cat <<'EOF'
agent-queue enqueue-plan [--mvp <E> [--driver]] [--autopilot] <plan-file>

Ставит план MVP в очередь одним вызовом (автопилот MVP, docs/autopilot.md кита). Сначала задача «MVP» — открытый
issue «MVP: <title>» с меткой agent:mvp и без метки agent (координаторы её не берут): ссылка на docs/mvp/ базовой
ветки, критерии приёмки MVP, список «только владелец», чек-лист задач по этапам, пределы автопилота, журнал решений
(комментарии «🤖 Решение по #N»). Потом задачи плана в порядке зависимостей — обычные задачи очереди (метка agent) со
строкой «MVP: #E» и строкой «Зависит от #N, #M» с настоящими номерами. Печатает JSON:
  {"mvp": 41, "mvp_created": true, "autopilot": true, "tasks": {"auth": 42, "orders-list": 43},
   "created": ["auth", "orders-list"], "existing": []}
created — ключи задач, созданных сейчас, existing — ключи задач, которые уже были.

  <plan-file>   JSON-файл плана во временном каталоге, не в репозитории
  --autopilot   новой задаче «MVP» ещё и метку agent:autopilot: автопилот включён (снять метку — выключить)
  --mvp <E>     не создавать задачу «MVP», а добавить задачи к открытой задаче «MVP» #E: строка «MVP: #E», чек-лист
                #E дописывается по этапам, пределы #E не меняются; в файле только tasks (и part_of); зависимость может
                назвать и ключ задачи #E. Без --autopilot
  --driver      только с --mvp: ставит драйвер автопилота (autopilot divide, autopilot acceptance … fixes) —
                под блокировкой команды, до того как что-то создано, и снова прямо перед каждой записью (метки,
                каждая задача, чек-лист) она читает #E и задачу part_of ещё раз: #E открыта, на ней agent:autopilot
                и нет agent:blocked, задача part_of открыта, на ней agent:split и нет agent:blocked; иначе код 5 —
                дальше ничего не создаётся и не меняется, созданное до остановки остаётся (stderr его называет), та
                же команда позже доставит остальное по тем же ключам. Владелец и сессия --driver не передают

Файл плана (поля без «необязательно» обязательны, других полей нет):
  title        название MVP, одна строка
  acceptance   критерии приёмки MVP текстом — по ним идёт приёмка
  owner_only   список строк: что делает только владелец — аккаунты, ключи, оплата, домен, доступы внешних сервисов
  limits       необязательно: {"in_progress": 3, "per_day": 20, "total": N} — задач MVP в работе одновременно, взятых
               за сутки, всего (с частями после деления и исправлениями после приёмки); по умолчанию 3, 20 и число
               задач плана × 1,5 с округлением вверх
  tasks        задачи, каждая:
    key          ключ: строчные латинские буквы и цифры, дефис между ними, до 40 символов (auth, orders-list)
    title        заголовок задачи по-русски, одна строка
    what         что сделать — всё нужное из ТЗ и макета, а не «см. ТЗ»
    acceptance   критерии приёмки задачи, проверяемые тестом: список строк
    packages     необязательно: пакеты менеджера пакетов, которые задача ставит; другой пакет — только по решению
                 Fable, записанному в журнал задачи «MVP»
    depends_on   необязательно: ключи задач, от которых она зависит
    stage        номер этапа MVP
  part_of      необязательно, только с --mvp: номер задачи #N этого MVP, которую разделил драйвер автопилота, — все
               задачи файла её части: в описании каждой сразу после «MVP: #E» строка «Часть #N». #N — задача #E и сама
               не часть (часть второй раз не делится); ключ файла, который уже называет другую задачу #E, — отказ
Пример — в docs/autopilot.md. В текстах задач нет строк «Зависит от #N», «MVP: #N» и «Часть #N», нигде в плане — маркеров
«<!-- agent-queue:…»: их пишет команда. Данные с прода в план не попадают, как в любую задачу очереди (data_rule
конфига): команда содержимое не проверяет.

До создания чего-либо команда проверяет весь план: поля, ключи уникальны, каждая зависимость есть в плане (с --mvp —
или среди задач #E), циклов нет, описания не длиннее 60000 символов — и описание существующей задачи «MVP» с новыми
пунктами чек-листа тоже. Повторный запуск того же файла после сбоя доставляет только недостающее и ничего не ставит
дважды: задачу «MVP» находит по названию плана, задачи — по ключу в описании, закрытые тоже; читает для этого все
issues владельца до последней страницы, а не поиск GitHub и не список с пределом.

Предел total: пока на задаче «MVP» #E стоит agent:autopilot, команда не даёт MVP больше задач, чем total в её блоке
«Пределы автопилота» (число читается из #E сейчас): задачи #E — пункты её чек-листа, и «ещё не в очереди» тоже, — плюс
ключи файла, которых у #E ещё нет; больше total — отказ (код 4), ничего не создано. Повторный запуск без новых ключей
не отклоняется никогда; без agent:autopilot задачи добавляются как раньше.

Код 0 — все задачи плана в очереди; 4 — план или #E отклонены проверкой (и сверх предела total), ничего не создано
(причины в stderr); 5 — с --driver: автопилот #E выключен или #E, задача part_of заблокированы, деление отменено —
дальше ничего не создано, созданное до остановки остаётся; 1 — ошибка (сбой gh, git или jq, файл не читается): часть
могла быть создана — повторите ту же команду.
Меняет: GitHub — задачу «MVP» (новую или чек-лист #E), задачи плана, метки agent:mvp и agent:autopilot (и метки
очереди), если их не было.
EOF
            ;;
        list)
            cat <<'EOF'
agent-queue list
agent-queue list --kit

Открытые задачи очереди (ваши issues с метками agent, agent:in-progress, agent:blocked): номер, метки, waits:#N —
открытые задачи, от которых она зависит (строка «Зависит от #N» в описании, agent-queue enqueue --help),
deferred:<время> — задача отложена автопилотом до этого времени (UTC), held:<предел> — новую задачу MVP держит
предел её задачи «MVP» под автопилотом (held:in_progress, held:per_day, оба через запятую; held:limits — блок
пределов не читается), время обновления, заголовок. --kit — очередь самого кита из любого каталога.

Код 0, ошибка — 1.
Ничего не меняет.
EOF
            ;;
        has-work)
            cat <<'EOF'
agent-queue has-work

Есть ли работа координатору: задача, которую можно взять, или брошенное незавершённое обновление основного
чекаута (agent-queue sync-open). Так спрашивают проверка автоматизации и сторож. Задача с меткой agent:split
(отдана на деление) и задача, отложенная автопилотом («🤖 Отложено до <время>», agent-queue autopilot --help), до
этого времени работой не считаются; новая задача MVP под автопилотом — тоже, пока её держит предел задачи «MVP»
(in_progress, per_day или нечитаемый блок пределов: agent-queue autopilot limits <E>). Задачи без строки «MVP: #E»
читаются как раньше, без лишних запросов.

Код 0 — работа есть, 1 — нет, 2 — очередь не прочитана (сбой gh или jq).
Ничего не меняет.
EOF
            ;;
        claim)
            cat <<'EOF'
agent-queue claim <owner> [issue]

Берёт в работу самую старую задачу, которую можно взять, или задачу issue: метка agent:in-progress и
🤖-комментарий «Взял в работу (<owner>)». Брошенную задачу — в работе, но без ваших комментариев дольше N часов
(AGENT_QUEUE_STALE_HOURS, по умолчанию 3) — тоже берёт, перехватом: 🤖-комментарий «Предыдущий координатор молчал
больше N ч — задачу забрал <owner> и продолжает» и stale: true. Печатает JSON {number, url, branch, resumed,
stale}; resumed — ветка agent/issue-<номер> уже есть на origin.

  <owner>   кто берёт, например orca:<терминал координатора>
  issue     номер задачи; её берут, только если она открыта, ваша, с меткой agent, не заблокирована, не отдана на
            деление (agent:split), не в работе (или брошена, как выше), не отложена (последний ваш комментарий
            «🤖 Отложено до <время>» называет время, которое ещё не наступило), не ждёт открытую задачу, от которой
            зависит, и её не держит предел MVP

Новую задачу MVP под автопилотом (строка «MVP: #E», на #E метки agent:mvp и agent:autopilot) не берут, пока #E держит
её: задач #E в работе не меньше in_progress, взятых за последние 24 часа (ваш комментарий «🤖 Взял в работу (…»,
закрытые задачи тоже) не меньше per_day, или блок «Пределы автопилота» в #E не читается. Числа читаются из #E под
блокировкой захвата, через REST, а не поиск GitHub. Брошенную задачу MVP перехватывают и тогда: это не новая задача.

Код 0 — задача взята, 3 — брать нечего (без issue), 1 — ошибка (в том числе issue взять нельзя — сообщение называет
предел).
Меняет: метку и комментарий задачи на GitHub, <cache_dir>/last-claim.
EOF
            ;;
        owner)
            cat <<'EOF'
agent-queue owner <issue> [wait-seconds]

Кто ведёт задачу по её 🤖-комментариям: JSON {owner, pending, previous, blocked, split, in_progress, events}. Пока
новый захват не подтверждён и не отменён (pending), ждёт до wait-seconds секунд (по умолчанию не ждёт). blocked —
задачу ждёт не координатор: метка agent:blocked (человек) или agent:split (драйвер автопилота); split — только
agent:split.

Код 0, ошибка — 1.
Ничего не меняет.
EOF
            ;;
        salvage)
            cat <<'EOF'
agent-queue salvage <issue>

Сохраняет работу из worktree задачи перед перехватом — незакоммиченные изменения (changes.patch), неотслеживаемые
файлы (untracked.tar), коммиты, которых нет на origin (commits.bundle) — в <cache_dir>/issue-<issue>/salvage-<время>/
и печатает JSON (подробно — в начале lib/queue.sh, cmd_salvage).

Код 0 — сохранено (и когда worktree нет), другой — ошибка.
Меняет: файлы в <cache_dir> и ссылки origin/* (git fetch); worktree, ветки и GitHub не трогает.
EOF
            ;;
        block)
            cat <<'EOF'
agent-queue block <issue> <reason-file|->

Возвращает задачу человеку: комментарий из файла (из stdin при «-») и метка agent:blocked вместо
agent:in-progress. Вернуть в очередь: ответить в issue и снять метку agent:blocked.

Код 0, ошибка — 1.
Меняет: комментарий и метки задачи на GitHub.
EOF
            ;;
        release)
            cat <<'EOF'
agent-queue release <issue>

Снимает с задачи метку agent:in-progress (после влития или когда координатор тихо отказался от задачи).

Код 0, ошибка — 1.
Меняет: метку задачи на GitHub.
EOF
            ;;
        merge-lock)
            cat <<'EOF'
agent-queue merge-lock acquire <owner> [wait-seconds]
agent-queue merge-lock release <owner>

Блокировка мержа репозитория (файл agent-merge.lock в общем каталоге git клона).
  acquire   взять или продлить для <owner>; занята другим — ждать до wait-seconds секунд (по умолчанию 540);
            не продлённую 60 минут (AGENT_QUEUE_MERGE_LOCK_STALE_MINUTES) снимает
  release   отпустить; свободна — ничего не делает, занята другим — ошибка

Код 0; 2 — acquire: занята другим и после ожидания; 1 — ошибка.
Меняет: файл блокировки мержа.
EOF
            ;;
        review-check)
            cat <<'EOF'
agent-queue review-check <file> <expected SHA> [issue]

Проверяет review.json ревьюера (формат — шаг 4 навыка agent-queue) для коммита <expected SHA> (40 hex) и задачи
issue и печатает вердикт: approve, changes или head-mismatch <SHA HEAD>.

Код 0 — вердикт напечатан, 3 — файла нет, 4 — файл не прошёл проверку (причины в stderr), 1 — ошибка.
Ничего не меняет.
EOF
            ;;
        test-result)
            cat <<'EOF'
agent-queue test-result <SHA>

Последний полный зелёный прогон полной команды тестов (tests.full конфига) для коммита <SHA> (40 hex): JSON файла
итога из <cache_dir>/test-results/<SHA>/ с полем file.

Код 0; 4 — такого прогона нет (найденные прогоны — в stderr); 1 — ошибка.
Ничего не меняет.
EOF
            ;;
        merge)
            cat <<'EOF'
agent-queue merge <owner> <issue> <tested SHA> <review.json> <pr-body-file>

Шаг 6.5 навыка agent-queue: проверки, влитие PR ветки agent/issue-<issue> на коммите <tested SHA> с описанием из
<pr-body-file>, удаление ветки, закрытие задачи. <owner> должен держать блокировку мержа. Печатает JSON
{issue, pr, outcome, …}.

Код 0 — влито и закрыто; 4 — проверка отказала, ничего не влито; 5 — PR влит не так, нужен человек; другой —
ошибка (повторить merge).
Меняет: PR, ветку и задачу на GitHub.
EOF
            ;;
        sync-main)
            cat <<'EOF'
agent-queue sync-main [<owner>]

Перематывает основной чекаут на origin/<base> только fast-forward, когда это безопасно, и печатает JSON {action,
branch, old, new, …, steps, notes}. С <owner> — держателем блокировки мержа — записывает обновление в
<cache_dir>/last-sync.json и перечисляет шаги after_merge конфига; незавершённое прошлое обновление доводит первым.

Код 0; 1 — ошибка, в том числе когда <owner> не держит блокировку мержа.
Меняет: основной чекаут (git fetch, fast-forward), с <owner> — last-sync.json.
EOF
            ;;
        after-merge-done)
            cat <<'EOF'
agent-queue after-merge-done <owner> <target SHA> [--failed <i>...]

Закрывает запись обновления основного чекаута до <target SHA>, когда шаги after_merge выполнены; номера упавших
шагов (--failed) остаются в записи. <owner> должен держать блокировку мержа.

Код 0; 1 — ошибка или чужое либо позднее подтверждение (запись не меняется).
Меняет: <cache_dir>/last-sync.json.
EOF
            ;;
        sync-open)
            cat <<'EOF'
agent-queue sync-open

Открытое (незавершённое) обновление основного чекаута: JSON {record, abandoned}; abandoned — блокировку мержа
никто не держит, обновление брошено.

Код 0 — такое есть, 3 — нет, 1 — ошибка (в том числе битый журнал).
Ничего не меняет.
EOF
            ;;
        install)
            cat <<'EOF'
agent-queue install

Ставит включённую версию кита (bin/activate): ссылки ~/.local/bin/agent-queue и навыков Claude Code
~/.claude/skills/agent-queue (координатор) и ~/.claude/skills/agent-queue-start (старт MVP нового проекта) на
~/.local/share/agent-queue-kit/current, юниты сторожа в ~/.config/systemd/user (daemon-reload, если они
изменились). Повтор ничего не меняет; на месте ссылки не ссылка — отказ, её не перезаписывает.

Код 0, ошибка — 1.
Меняет: эти ссылки и юниты.
EOF
            ;;
        init)
            cat <<'EOF'
agent-queue init

Подключает проект к очереди: в основном чекауте на базовой ветке создаёт недостающее — .agent-queue/config.json
и task-rules.md из шаблонов, метки очереди, строку в ~/.config/agent-queue-kit/projects — и печатает остальные шаги
для владельца. Файлы владельца не перезаписывает, ничего не коммитит.

Код 0, ошибка — 1.
Меняет: эти файлы и метки репозитория на GitHub.
EOF
            ;;
        doctor)
            cat <<'EOF'
agent-queue doctor [--all]

Проверяет кит и проект текущего каталога: строка на проверку — «ок», «!!» (исправить) или «--» (не относится).
Автопилот MVP: каждая открытая задача «MVP», её метка agent:autopilot, пределы и счётчики (agent-queue autopilot
limits; «!!» — блок пределов не читается под автопилотом или ответ не прочитан) и, пока у одной из них стоит метка,
автоматизация драйвера «<project>: автопилот»; без открытой задачи «MVP» — одна строка «--». --all — все проекты из
~/.config/agent-queue-kit/projects.

Код 0 — всё в порядке, 4 — есть что исправить, 1 — ошибка.
Ничего не меняет.
EOF
            ;;
        rules)
            cat <<'EOF'
agent-queue rules [--check]

Правило входа проекта из templates/agent-queue.md кита и конфига. При entry_rule boost печатает его (владелец кладёт
его в .ai/guidelines/agent-queue.md и пересобирает Boost), при files пишет блок agent-queue в CLAUDE.md и AGENTS.md.
--check — только сравнивает.

Код 0 — готово или везде совпадает; 4 (--check) — где-то отличается; 1 — ошибка.
Меняет: без --check при entry_rule files — CLAUDE.md и AGENTS.md проекта.
EOF
            ;;
        review-doc)
            cat <<'EOF'
agent-queue review-doc --request <file> [--changed <file>] [--previous <file> [--answers <file>]]
                       [--output <file>] [--timeout <seconds>] <document> [image...]
agent-queue review-doc --request <file> --pages <dir> [те же опции] [<document> [image...]]
agent-queue review-doc --request <file> --dir <folder> [те же опции] [<document> [image...]]

Ревью Codex документа перед показом владельцу (правило входа): плана, спецификации, макета или схемы. Отдельный
запуск Codex с чистым контекстом — codex exec -s read-only --ephemeral в основном чекауте проекта (и из worktree):
он сверяет документ с запросом и решениями владельца, кодом и документацией, ищет пропущенные шаги и неясные
формулировки, на картинках — наложения и нечитаемые подписи. Модель и усилие — из настроек Codex. Конфиг не нужен.

  <document>           документ текстом: markdown, текст или HTML (документ Claude Docs — выгруженный в markdown);
                       с --pages и --dir необязателен (с --dir — например, файл плана для enqueue-plan)
  image                картинки схем, как они отрисовались (png, jpg, jpeg, gif, webp), по порядку
  --request <file>     обязательно: запрос и решения владельца дословно; свою оценку документа не передавать
  --pages <dir>        макет — холст Claude Design или страница-артефакт: каталог, куда Artifact read (paths,
                       out_dir) выгрузил файлы артефакта, весь (project/canvas.json, project/*.dc.html и
                       artifact-type/ холста или index.html страницы), вне чекаутов репозитория. Codex сам смотрит
                       каждый экран в отдельном headless-браузере этого запуска на локальной копии (127.0.0.1):
                       кликает по состояниям, смотрит ширину 390; скриншоты вручную не нужны
  --dir <folder>       ТЗ и макет файлами проекта, например docs/mvp/ (навык agent-queue-start): документ — все .md
                       папки (всё дерево, и в maket/ тоже, по порядку путей), экраны — макет maket/; Codex смотрит
                       их в том же браузере, что с --pages. maket/ — утверждённый холст Design, который навык старта
                       копирует туда целиком (maket/project/canvas.json, его экраны .dc.html и
                       maket/artifact-type/dc-runtime.js): экраны — по canvas.json, каждый своего размера, рантайм
                       рядом с ними — support.js, как с --pages; файлы самого типа в maket/artifact-type/ — не
                       документ. Или HTML-макет MVP, начатого раньше: экраны — все .html в maket/ (index.html первым),
                       каждый на 1440 и 390. Папка может лежать в чекауте или worktree: команда копирует её
                       и ничего туда не пишет. Нужны maket/ хотя бы с одним экраном и хотя бы один .md, иначе
                       отказ: без просмотра макета approve не бывает. Не вместе с --pages
  --changed <file>     документ уже проверяли и потом поправили: изменённые разделы и схемы (список или diff), с
                       --pages — и изменённые экраны, с --dir — изменённые файлы и экраны (например, git diff папки
                       от прошлого ревью); Codex проверяет только их, остальное — контекст
  --previous <file>    отчёт прошлого раунда: Codex заново проверяет его замечания
  --answers <file>     ответ автора на каждое замечание (исправлено или почему нет); только с --previous
  --output <file>      отчёт ещё и в этот файл; он должен быть вне чекаутов репозитория
  --timeout <seconds>  предел запуска Codex, по умолчанию 540 — меньше 10 минут вызова инструмента Claude Code;
                       0 — без предела (запуск в фоне)

Запуск идёт минуты: давайте вызову не меньше 10 минут (Claude Code: Bash timeout 600000).

С --pages и --dir нужны ещё npx, python3 и jq: локальный сервер кита (python3 lib/review-doc-server.py) отдаёт
файлы копии только на 127.0.0.1, по символьным ссылкам не ходит и каталоги не показывает; связь, по которой 300 с
ничего не идёт, он закрывает. Браузер — npx -y @playwright/mcp@<закреплённая версия> --headless --isolated, только в этом
запуске (ключи -c, настройки Codex не меняются), без запуска своего кода в странице и без загрузки файлов. Все
запросы браузера идут через локальный сервер как через прокси, и тот пропускает только локальную копию и шрифты и
CDN страниц по https: запрос на другой хост или порт, перенаправление и WebSocket туда получают отказ, WebRTC —
без UDP. Холсту рядом с экранами кладётся рантайм типа (artifact-type/dc-runtime.js) как support.js. TMPDIR — не
длиннее 46 символов: в нём сокет браузера.

Код 0 — VERDICT: approve, 4 — VERDICT: changes (отчёт в stdout); 1 — Codex не проверил (причина в stderr, stdout
пуст): нет codex, входного файла нет, он не читается, пуст или не текст, --output или TMPDIR внутри чекаута
репозитория, Codex упал или не уложился в предел, у отчёта последняя строка — не строка вердикта. С --pages ещё:
нет npx, python3 или jq, каталога нет, он пуст, внутри чекаута, в нём симлинк или нечитаемый файл, это не холст и
не страница-артефакт, у холста нет artifact-type/dc-runtime.js или экранов, TMPDIR слишком длинный, каталог
изменился во время копирования (в копии не файл и не каталог), локальная копия не поднялась, Codex ни разу не
открыл в браузере локальную копию (браузер не запустился или им не пользовались) — тогда 1 при любом вердикте
отчёта. С --dir — те же причины, кроме «внутри чекаута», и ещё: нет maket/, в нём нет экрана (у холста — ни доски
в canvas.json, ни .dc.html; у HTML-макета — ни одного .html), у холста в maket/ нет artifact-type/dc-runtime.js
или его project/canvas.json — не объект с boards, в папке нет .md (кроме файлов типа в maket/artifact-type/), .md
(и в maket/) пуст или не текст, --dir вместе с --pages.
Меняет: только файл --output; подсказку, копии картинок, копию --pages или --dir и отчёт держит во временном
каталоге в TMPDIR (без него — /tmp) и удаляет, сервер и браузер останавливает — и при ошибке, пределе или
сигнале. TMPDIR должен быть вне чекаутов репозитория (с учётом симлинков), иначе команда ничего не пишет. Каталог
--pages и папка --dir не меняются.
EOF
            ;;
        review-app)
            cat <<'EOF'
agent-queue review-app --request <file> [--output <file>] [--timeout <seconds>] [--wait <seconds>] <checkout>

Приёмка MVP Codex в браузере — шаг драйвера автопилота «приёмка <n>» (docs/autopilot.md кита, «Приёмка»). Стенд —
ключ autopilot.app конфига: up поднимает его в <checkout>, по адресу url он отвечает, down останавливает. Codex
(codex exec -s read-only в <checkout>) пользуется приложением на стенде, как его пользователи, в своём браузере —
тот же, что у review-doc --pages: сеть только к стенду (по 127.0.0.1 и localhost на его порту), к локальной копии
макета и к шрифтам и CDN, остальное получает отказ, — проходит каждый критерий и сравнивает экраны с макетом.

  <checkout>           чекаут приложения на принимаемой версии — worktree драйвера (agent-queue autopilot worktree
                       <E>): в нём поднимается стенд; из его docs/mvp/ — ТЗ tz.md и макет maket/: утверждённый холст
                       (maket/project/canvas.json с экранами .dc.html и maket/artifact-type/dc-runtime.js; экраны — по
                       canvas.json, рантайм рядом с ними — support.js, как у review-doc --dir) или HTML-макет MVP,
                       начатого раньше (хотя бы один .html, index.html первым)
  --request <file>     обязателен: критерии приёмки и «Только владелец» задачи «MVP» (request у agent-queue
                       autopilot acceptance <E>)
  --output <file>      отчёт ещё и в файл, вне чекаутов репозитория
  --timeout <seconds>  предел работы Codex, по умолчанию 1800 (0 — без предела); вся команда идёт дольше вызова
                       инструмента, драйвер запускает её в фоне
  --wait <seconds>     сколько ждать, пока стенд ответит по адресу после up, по умолчанию 300

До up по адресу никто не должен отвечать — иначе отказ, ничего не поднято. Процессы стенда несут метку запуска в
окружении. Отчёт: каждый критерий — прошёл или нет, каждая ошибка — важность, где, как повторить, что ждут ТЗ и
макет, и в конце ошибки задачами.

Код 0 — VERDICT: approve, 4 — VERDICT: changes (отчёт в stdout и в --output); 1 — приёмка не состоялась (причина в
stderr, stdout пуст): нет autopilot.app в конфиге, нет codex, npx, python3 или jq, входного файла или чекаута нет,
нет docs/mvp/tz.md или экрана в docs/mvp/maket/, в maket/ симлинк или нечитаемый файл, у холста в maket/ нет
artifact-type/dc-runtime.js или его canvas.json — не объект с boards, --output или TMPDIR внутри
чекаута, TMPDIR длиннее 46 символов, по адресу уже кто-то отвечает, up завершился с ненулевым кодом до остановки
стенда (и после того, как адрес ответил) или стенд не ответил за --wait, Codex упал, не уложился в --timeout или
остановлен сигналом, Codex ни разу не открыл стенд в браузере (при любом вердикте), нет отчёта или вердикта, стенд
не остановился.
Меняет: только файл --output и то, что делает сам стенд. При любом выходе — успехе, ошибке, пределе, сигнале —
выполняет down, останавливает процессы стенда по метке, сервер и браузер и удаляет временный каталог; после
успеха стенд по адресу больше не отвечает.
EOF
            ;;
        watchdog)
            cat <<'EOF'
agent-queue watchdog <main checkout>

Одна проверка сторожа очереди проекта (README кита, «Сторож»): уведомление на рабочем столе, когда очередь стоит,
а для задачи «MVP» под автопилотом — когда MVP стоит (6 часов ни одной задачи в работе и ни одного мержа PR задачи
MVP), достигнут предел или задача «MVP» закрыта или заблокирована.
Его запускает таймер systemd agent-queue-watchdog@<путь>.timer каждые 5 минут.

Код 0, другой — ошибка.
Меняет: только журнал и состояние сторожа в <cache_dir>/watchdog; GitHub и Orca только читает.
EOF
            ;;
        config)
            cat <<'EOF'
agent-queue config [<key>]

Конфиг проекта (.agent-queue/config.json) с подставленными значениями по умолчанию, раскрытой «~» и заменённым
<main> — JSON; с ключом через точку (например tests.full) — только это значение.

Код 0, ошибка — 1.
Ничего не меняет.
EOF
            ;;
        autopilot)
            cat <<'EOF'
agent-queue autopilot task <issue>
agent-queue autopilot decide <issue> <question|package|review> <body-file|->
agent-queue autopilot split <issue> <reason-file|->
agent-queue autopilot defer <issue> [minutes]
agent-queue autopilot limits <mvp-issue>
agent-queue autopilot has-work
agent-queue autopilot state [<mvp-issue>]
agent-queue autopilot lease acquire|release <owner> <mvp-issue>
agent-queue autopilot step start|end <owner> <mvp-issue> <step> [text-file|-]
agent-queue autopilot parts <issue> <answer-file|->
agent-queue autopilot divide <issue>
agent-queue autopilot summary <mvp-issue>
agent-queue autopilot block <issue> <reason-file|->
agent-queue autopilot automation
agent-queue autopilot worktree <mvp-issue> [--remove]
agent-queue autopilot acceptance <mvp-issue> [fixes|ready|stop <text-file|->]
agent-queue autopilot accept <mvp-issue>
agent-queue autopilot resume <mvp-issue>

Команды координатора под автопилотом MVP (docs/autopilot.md кита, «Координатор под автопилотом») и драйвера
автопилота («Драйвер»). Задача под автопилотом, когда в её описании строка «MVP: #E», а #E — ваша открытая задача
«MVP» с метками agent:mvp и agent:autopilot; снятая метка выключает автопилот и для задач в работе.

Координатор:
  task      состояние задачи сейчас, JSON {issue, mvp, autopilot, reason, part_of, attempts, packages,
            packages_in_task, owner_only, takeovers, returns, history}: autopilot и почему нет (reason); part_of —
            номер из строки «Часть #N» (часть разделённой задачи); attempts — ваши комментарии «🤖 Новая попытка» в
            задаче; packages — пакеты раздела «Пакеты»; packages_in_task — пакет можно ставить в задаче (автопилот и
            worktree_dependencies «own» в конфиге); owner_only — список «Только владелец» задачи «MVP»; takeovers —
            перехваты после молчавшего координатора («🤖 Предыдущий координатор молчал …»); returns — attempts +
            takeovers, сколько раз задачу начинали заново; history — каждая из них {kind, at, by, text}. Ничего не
            меняет
  decide    решение Fable: комментарий «🤖 Решение по #<issue>: <вопрос|пакет|ревью>» с текстом из файла (из stdin
            при «-»; части **Вопрос:**, **Решение:** и **Обоснование:**, каждая с начала строки) в журнал решений
            (задача «MVP») и в задачу; где такой комментарий уже есть, второй раз не пишет. JSON {issue, mvp,
            posted, present}
  split     отдать задачу на деление: комментарий «🤖 Отдано на деление …» с причиной из файла и метка agent:split
            (создаётся при первой надобности) вместо agent:in-progress; делит драйвер автопилота. Часть
            разделённой задачи и задача, которую дважды начинали заново (returns ≥ 2), не отдаются (их блокируют
            для владельца с историей попыток). JSON {issue, mvp}
  defer     кончились лимиты агентов: комментарий «🤖 Отложено до <время UTC>» (через minutes минут, по
            умолчанию 60, не больше 1440) и снять agent:in-progress; до этого времени claim и has-work задачу не
            берут. JSON {issue, mvp, until}
  limits    пределы задачи «MVP» <mvp-issue> из её блока «Пределы автопилота» и счётчики сейчас, JSON {mvp, title,
            state, created_at, autopilot, reason, blocked, limits, problem, counts, tasks_in_progress, tasks_taken,
            last_closed, last_merged, reached, held}: limits — {in_progress, per_day, total} (null и problem — блок
            не читается); counts — задач MVP в работе, взятых за 24 часа, всего (пункты чек-листа); last_closed —
            последнее закрытие задачи MVP за 24 часа, last_merged — последний мерж её PR (ветка agent/issue-<N> в
            базовую) за 24 часа: закрытие без мержа — не мерж; reached — какие пределы достигнуты; held — что держит
            новые задачи MVP (пусто без автопилота; limits — блок не читается). Ничего не меняет

Драйвер (автоматизация Orca «<project>: автопилот», раз в 30 минут; ход — references/autopilot-driver.md навыка):
  has-work  проверка автоматизации драйвера: код 0 — у открытой задачи «MVP» с agent:mvp и agent:autopilot (без
            agent:blocked и без свежей аренды другого драйвера) есть дело — незаконченный шаг, задача с agent:split,
            сводка или приёмка; 1 — дела нет (без такой задачи — одно чтение GitHub); 2 — GitHub или jq не
            прочитались, никогда не «дела нет»
  state     что знает драйвер о задаче «MVP», JSON {mvp, title, autopilot, reason, blocked, lease, unfinished, split,
            summary, tasks, acceptance, work}: lease — {owner, minutes, fresh}; unfinished — шаги с отметкой начала
            без отметки конца {step, by, at, kind, issue}; split — открытые задачи MVP с agent:split, без
            agent:blocked {issue, part_of}; summary — {due, last, next}; tasks — {count, open, not_queued, all_closed}; acceptance — {due,
            step}; work — что из этого дело для драйвера. Без номера — массив по всем таким задачам «MVP». Ничего не
            меняет
  lease     аренда задачи «MVP» драйвером <owner> (orca:$ORCA_TERMINAL_HANDLE): файл в общем каталоге git, как
            блокировка мержа; acquire берёт или продлевает её, при свежей чужой аренде (продлена меньше 90 минут
            назад) — код 2 сразу, без ожидания; аренду старше 90 минут ломает; release отпускает свою
  step      продлить аренду и написать в задачу «MVP» отметку «🤖 Драйвер: начат шаг «<step>» (<owner>).» или
            «… закончен шаг …» (с текстом из файла); шаг — «деление #<N>», «сводка» или «приёмка <n>». Повтор той
            же отметки не пишет. JSON {mvp, step, mark, posted}; код 2 — аренда у другого драйвера, 4 — start, а
            задача «MVP» не под автопилотом или заблокирована, или end без начатого шага: ничего не написано
  parts     проверить ответ Fable — план частей задачи #N с agent:split ({"reasoning", "tasks": 2–3 задачи файла
            плана без key; depends_on — ключи закрытых задач MVP и тех, от которых зависит #N, или номера других
            частей 1–3}) — и сохранить его один раз в каталоге кэша (ключи split-<N>-<k>, part_of, строка о
            материале). JSON {issue, mvp, file, saved, keys}; сохранённый план не заменяется. Код 4 — #N нельзя
            делить сейчас: закрыта, без agent:split или с agent:blocked, часть, её задача «MVP» не под автопилотом
            или заблокирована; 5 — ответ отклонён (причины в stderr), ничего не сохранено
  divide    разделить #N по сохранённому плану, каждый шаг один раз и по порядку: части (enqueue-plan --mvp
            --driver с part_of), решение «🤖 Решение по #N: деление» в журнал и в #N, строки «Зависит от»
            зависевших от #N задач (вместо #N — все части, остальное как было), открытый PR #N закрыт без мержа
            (ветка остаётся), #N закрыта со ссылками на части; перед каждой записью #N и #E читаются заново. JSON
            {issue, mvp, parts, decision, dependents, prs, closed, already_closed}; #N уже закрыта своим делением —
            её части, ничего не меняется (already_closed true). Код 3 — плана нет у задачи, которую можно делить
            сейчас (спросить Fable, затем parts); 4 — #N нельзя делить (как у parts; закрыта не делением), в том
            числе перед следующей записью: сделанное (и созданные части) остаётся, дальше ничего не меняется,
            следующий divide доделает остальное без повторов; 5 — задача «MVP» не
            принимает части (предел total, её чек-лист; причины в stderr): ничего не создано
  summary   сводка в задаче «MVP», когда пора — через 24 часа после прошлой (первая — через 24 часа после создания
            задачи «MVP»): влито за 24 часа, в работе, на делении, заблокировано с вопросом, решения Fable за 24
            часа, сколько осталось по этапам, пределы. JSON {mvp, posted, last, next}; не пора — posted false;
            код 4 — задача «MVP» не под автопилотом или заблокирована (читается ещё раз прямо перед записью)
  block     отдать владельцу задачу «MVP» или задачу MVP: причина комментарием (один раз), метка agent:blocked,
            agent:split и agent:in-progress снимаются. JSON {issue, comment}; код 4 — это ни то ни другое
  automation  команда создания автоматизации драйвера «<project>: автопилот» для этого проекта: раз в 30 минут,
            claude, основной чекаут, свежая сессия, проверка «agent-queue autopilot has-work»

Приёмка MVP (шаг драйвера «приёмка <n>», когда закрыты все задачи MVP; docs/autopilot.md, «Приёмка»):
  worktree  свой worktree драйвера <cache_dir>/autopilot/acceptance-<E>: прежний удаляется, новый — на только что
            полученном origin/<base> (без ветки), в нём выполняется autopilot.app.setup конфига. JSON {mvp, path,
            sha}; --remove — удалить его, JSON {mvp, path, removed}. GitHub не читает
  acceptance  без подкоманды — где приёмка #E, JSON {mvp, title, autopilot, reason, blocked, step, tasks,
            all_closed, open, started, ended, rounds, failed, round, outcome, exhausted, saved, app, request}:
            step — «приёмка <n>» по числу задач; failed — раунды этого цикла (после последнего «готов» или «не
            прошла за 2 раунда»); outcome — что этому шагу уже написано (fixes, ready, stopped); exhausted — оба
            раунда использованы, не прошла — остановка; request — критерии для review-app. Ничего не меняет.
            fixes <ответ> — приёмка не прошла: задачи драйвера ({"summary", "tasks": 1–10 задач файла плана без
            key; depends_on — номера других задач ответа}) проверяются и сохраняются один раз (ключи
            accept-<n>-<k>), ставятся (enqueue-plan --mvp --driver), комментарий «🤖 Приёмка MVP не прошла: раунд
            <r> из 2 …» — один раз. ready <текст> — прошла: «🤖 MVP готов к вашей приёмке …» с итогом и стендом
            из autopilot.app (<main> в командах — "$M", блок сам задаёт M — основной чекаут), затем
            agent:blocked. stop <остаток> — не прошла за 2 раунда: «🤖 Приёмка MVP не прошла за 2 раунда …», затем
            agent:blocked. Каждая — только при начатом и не законченном шаге и #E под автопилотом без
            agent:blocked (#E читается заново перед каждой записью); повтор ничего не удваивает: ready или stop,
            чей комментарий уже есть (драйвер упал до метки), текст не читает (- </dev/null) и ставит только
            agent:blocked — пока задач после него не добавили
  accept    приёмка владельца: нужен «🤖 MVP готов к вашей приёмке» шага с нынешним числом задач и ни одной
            открытой задачи MVP; под блокировкой enqueue-plan снимает agent:autopilot и agent:blocked, пишет
            «🤖 MVP принят владельцем …» и закрывает задачу «MVP», перед комментарием и закрытием заново читая #E и
            её задачи. JSON {mvp, step, accepted, already, labels_removed, comment, closed}; повтор после успеха —
            already true, ничего не меняет
  resume    после замечаний владельца, поставленных задачами (enqueue-plan --mvp <E>): снять agent:blocked с #E,
            автопилот продолжает. JSON {mvp, unblocked}; код 4 — #E не под автопилотом или новых задач после
            последнего «готов» или «не прошла за 2 раунда» нет

Код 0; 4 — decide, split, defer: задача не под автопилотом (split — или это часть, или returns ≥ 2), ничего не
изменено; коды драйвера — выше; acceptance fixes|ready|stop — 4: шаг не идёт, #E не под автопилотом или
заблокирована, у шага уже другой итог, fixes после двух раундов, stop до них, ready при открытой задаче, ready
или stop с готовым комментарием после добавленных задач — дальше ничего не меняется; 5 — fixes: ответ отклонён
(ничего не сохранено) или задача «MVP» не приняла задачи (total, её чек-лист; ничего не создано); accept — 4: нет
«готов» этого шага, есть открытая задача, это не задача «MVP», она закрыта не accept, или задачу добавили либо
открыли посреди приёмки (STOPPED: сделанное остаётся, задача «MVP» не закрыта); 1 — ошибка (сбой gh, git или jq — никогда не «не под автопилотом», «дела нет» или «свободно»;
limits — и нет такого issue).
Меняет: decide, split, defer — комментарии и метки задачи (decide — и задачи «MVP»), метку agent:split; step,
summary, block, divide, acceptance fixes|ready|stop, accept, resume — комментарии, метки, задачи и PR на GitHub;
lease — файл аренды; parts — файл плана в кэше; acceptance fixes — и файл задач приёмки; worktree — worktree
драйвера (git); task, limits, has-work, state, automation, acceptance без подкоманды — ничего.
EOF
            ;;
        version)
            cat <<'EOF'
agent-queue version

Версия кита (коммит), которую запускает эта команда, и её каталог.

Код 0.
Ничего не меняет.
EOF
            ;;
        *) return 3 ;;
    esac
}
