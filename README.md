# agent-queue-kit

Общая очередь агентов для проектов владельца: задачи — issues GitHub с меткой `agent`, координатор (навык
`agent-queue`) берёт задачу, Claude реализует, Codex ревьюит, PR вливается после чистого ревью без человека.
Кит держит логику очереди в одном месте, а в проекте остаются только его настройки в `.agent-queue/`.

- Команда `agent-queue` находит проект по текущему каталогу (основной чекаут — родитель
  `git rev-parse --git-common-dir`, в том числе из worktree) и читает `<основной чекаут>/.agent-queue/config.json`.
  Своё расположение для поиска проекта кит не использует.
- Конфиг — данные: кит читает его через `jq` и ничего из него не исполняет. Команды `after_merge` и
  `worktree_cleanup` выполняет координатор, поэтому `.agent-queue/` меняет только владелец.
- Блокировки, метки и тексты 🤖-комментариев совпадают со старыми копиями `queue.sh` в проектах: проекты, ещё не
  переведённые на кит, работают как раньше, а `bin/activate` учитывает и их очереди. В переведённом проекте старой
  полной копии быть не должно: перед переходом координаторы со старым навыком останавливаются (чек-лист остановки),
  полная копия заменяется прослойкой, которая зовёт кит (`doctor` отмечает и прослойку, и полную копию). Журнал
  обновлений основного чекаута (`last-sync.json`) понимает только кит.

Источник переноса: `satu-plus@f4aca810fe3f4dc04794fb741a9679b5a598cc4c` (`.ai/skills/implement-review`,
`docker/test-result.sh`, проверочные сценарии #316, #317, #318 и #323 из `~/.cache/satu-coord`). Полная история
satu-plus не переносится.

## Установка

```bash
git clone git@github.com:Yeleup/agent-queue-kit.git ~/PhpstormProjects/Projects/noticeup/agent-queue-kit
cd ~/PhpstormProjects/Projects/noticeup/agent-queue-kit
bin/activate                                   # проверенная копия коммита в ~/.local/share/agent-queue-kit/<sha>
~/.local/share/agent-queue-kit/current/bin/agent-queue install   # команда, навык, юниты сторожа
```

`bin/activate [<sha>]` включает коммит (по умолчанию HEAD) только из чистой рабочей копии и только если он есть на
`origin`: `git archive` коммита, `tests/run.sh` в этой копии, затем барьер не дольше 30 секунд по всем проектам из
`~/.config/agent-queue-kit/projects` — блокировка захвата каждого клона, ни одной задачи `agent:in-progress`, свободная
блокировка мержа. Иначе отказ (код 4) и ничего не переключается. `bin/activate --rollback` возвращает прошлую версию,
`--status` показывает версии. Переключение атомарное (`current`, `previous` — ссылки), после него `install` обновляет
ссылки и юниты. Координатор, уже взявший задачу, доводит её со старым текстом навыка и новыми командами: команды между
версиями совместимы, несовместимое изменение проходит как переход проекта (автоматизации выключены).

Новый проект: `agent-queue init` в основном чекауте на базовой ветке создаёт `.agent-queue/config.json` и
`task-rules.md` из шаблонов, метки и строку в списке проектов, ничего не коммитит и печатает остальные шаги (правило
входа, автоматизация, сторож). `agent-queue doctor` проверяет кит и проект, ничего не меняя; `doctor --all` — все
проекты списка, ещё не переведённые — одной строкой.

## Решения владельца

Приняты 22.10.2026 (план — документ «agent-queue-kit: план и макет»):

- название `agent-queue-kit`, команда и навык `agent-queue` (навык с другим именем, чем проектный
  `implement-review`, не перекрывает его в непереведённых проектах);
- кит дорабатывается как server-kit, но с обязательным ревью Codex перед push;
- репозиторий `Yeleup/agent-queue-kit` приватный.

Приняты 27.10.2026:

- у кита своя очередь, как у проектов (раздел «Как дорабатывать»): Claude делает, Codex ревьюит, PR вливается сам;
  новую версию включает `bin/activate` отдельно от влития;
- сессия проекта (satu-plus, sala и другие) изменение самой очереди только ставит задачей в очередь кита
  (`agent-queue enqueue --kit`), а не делает сама и не ставит в очередь проекта — так говорит правило входа (v2).

## Команды

| Команда | Что |
|---|---|
| `agent-queue <команда очереди>` | `setup-labels`, `enqueue`, `list`, `has-work`, `claim`, `owner`, `salvage`, `block`, `release`, `merge-lock`, `review-check`, `test-result`, `merge`, `sync-main` — аргументы, коды и вывод как у `queue.sh` satu-plus (описание каждой — в начале `lib/queue.sh`) |
| `agent-queue enqueue --kit <title> [file\|-]`, `list --kit` | то же в очереди самого кита из любого каталога: кит — проект списка `~/.config/agent-queue-kit/projects` с `project` `agent-queue-kit`; файл задачи ищется от текущего каталога |
| `agent-queue sync-main <owner>` | под блокировкой мержа `<owner>`: fast-forward основного чекаута, запись `last-sync.json`, в ответе — шаги `after_merge` (`steps`) и заметки (`notes`); незавершённое прошлое обновление доводится первым |
| `agent-queue after-merge-done <owner> <SHA> [--failed <i>…]` | закрыть запись обновления после шагов; номера упавших шагов остаются в записи |
| `agent-queue sync-open` | открытое обновление основного чекаута: `{record, abandoned}` (код 0), нет такого — код 3, ошибка (в том числе битый журнал) — код 1; брошенное (`abandoned`) `has-work` считает работой |
| `agent-queue install` | ссылки `~/.local/bin/agent-queue` и `~/.claude/skills/agent-queue` на активную версию, юниты сторожа; повтор ничего не меняет |
| `agent-queue init` | подключить проект (раздел «Установка») |
| `agent-queue doctor [--all]` | строки `ок` / `!!` / `--`: кит, gh и метки, конфиг, правило входа, `orca.yaml`, автоматизация, сторож, итог тестов и его запись (`tests.recorder`), незавершённое обновление основного чекаута, старая копия очереди; код 4 — есть что исправить |
| `agent-queue rules [--check]` | правило входа проекта из `templates/agent-queue.md` и конфига: при `entry_rule: boost` печатает его (владелец кладёт в `.ai/guidelines/agent-queue.md` и пересобирает Boost командой проекта), при `files` пишет блок в `CLAUDE.md` и `AGENTS.md`; `--check` — только сравнение, код 4 при расхождении |
| `agent-queue watchdog <основной чекаут>` | одна проверка сторожа этого проекта (раздел «Сторож»); проект — из аргумента |
| `agent-queue config [<ключ>]` | конфиг проекта с подставленными значениями по умолчанию (JSON); `config tests.full` — одно значение |
| `agent-queue version` | версия кита, которую запускает команда, и её каталог |

`merge` вдобавок отказывает (код 4) задаче, ветка которой меняет `.agent-queue/` (`check: config`: настройки очереди
меняет только владелец), и любой задаче, пока открыта запись прошлого обновления основного чекаута (`check: pending`:
сначала `sync-main <owner>`, его шаги и `after-merge-done`). Сбой git в этих и прежних проверках — ошибка (код 1), а не
ответ: нечитаемый файл блокировки не считается свободным, сбой fast-forward в `sync-main` — не `diverged`. Репозиторий команды очереди берут из `repo` конфига, а не из `gh repo view`.

Нужны bash 4.4 и jq 1.6 или новее. Ошибка до начала команды (не чекаут, нет или неверный конфиг, нет инструмента — `git`, `gh`,
`jq`, `flock`, `tar`, команда очереди не запустилась):
код 1, у `has-work` — код 2 (его код 1 значит «брать нечего», а 2 проверка автоматизации и сторож читают как
«очередь не прочитана»).

## Настройки проекта: `.agent-queue/config.json`

Нет обязательного ключа или тип не тот — ошибка любой команды очереди; неизвестный ключ — предупреждение в stderr
каждой команды.

| Ключ | Тип | Обязательный | По умолчанию | Кто читает |
|---|---|---|---|---|
| `version` | `1` | да | — | все |
| `project` | `[a-z0-9][a-z0-9-]*` | да | — | сторож, уведомления, каталог кэша |
| `repo` | `owner/name` | да | — | все команды GitHub, цель Run |
| `base_branch` | ветка | нет | `master` | `merge`, `sync-main`, `salvage`, навык, правило входа |
| `cache_dir` | путь | нет | `~/.cache/agent-queue-kit/<project>` | файлы координатора, `salvage`, итоги тестов (`<cache_dir>/test-results`) |
| `history_dirs` | список путей | нет | `[]` | шаг 2 навыка: старые каталоги отчётов, только чтение |
| `tests.full` | команда | да | — | задания исполнителю и ревьюеру, правило входа |
| `tests.filtered` | команда с `<Name>` | нет | — | подсказка в задании |
| `tests.recorder` | путь в репозитории | нет | `docker/test-result.sh` | «ветка старше записи итога → ребейз» |
| `data_rule` | текст | да | — | правило входа и задания: какие данные нельзя выносить в GitHub |
| `worktree_cleanup` | `{run, report_if?, hint?}` | нет | — | шаг 8 навыка |
| `rebase_ignore` | список путей | нет | `["docs/changelog.md"]` | `merge`, шаг 6 |
| `automation` | `{name, trigger}` | да | — | навык, сторож |
| `after_merge` | список шагов | нет | `[]` | `sync-main` |
| `entry_rule` | `boost` или `files` | нет | `boost`, если в проекте есть `boost.json` | правило входа |

- `~` — домашний каталог. `<main>` в командах (`tests`, `after_merge`, `worktree_cleanup`) заменяется путём основного
  чекаута в одинарных кавычках оболочки, поэтому пробелы и кавычки в пути безопасны. Команды `after_merge` и
  `worktree_cleanup` выполняются в основном чекауте, команды `tests` — в worktree задачи (исполнитель и ревьюер
  проверяют свой коммит).
- Имена, пути, ветки и шаблоны — одна строка без управляющих символов; `data_rule`, `note`, `hint` и команды могут
  занимать несколько строк. Символ NUL не допускается нигде в файле, и в неизвестных ключах тоже; неизвестные ключи
  в разобранный конфиг не попадают.
- Основной чекаут — родитель каталога `.git`: голый репозиторий и `.git`, вынесенный из чекаута, не поддерживаются.
  Переменные `GIT_DIR`, `GIT_WORK_TREE` и похожие кит сбрасывает: проект решает текущий каталог.
- Шаг `after_merge`: `{"run": [команды], "if_changed"?: [пути], "if_running"?: "<контейнер>"}` или
  `{"note": "<текст>", "if_changed"?: [пути]}`. Пути — как у `git diff --name-only <old> <new> -- <пути>`;
  `if_running` выполнен, когда среди имён `docker ps --format '{{.Names}}'` есть `<контейнер>` буква в букву (сбой
  `docker ps` — ошибка, шаги не планируются); при двух условиях нужны оба.
- `worktree_cleanup.run` — команда очистки после удаления worktree; ненулевой код — предупреждение в итоговом
  комментарии (команда, код, последние 5 строк). `report_if` — регулярное выражение: совпавшие строки и при успехе
  идут в комментарий вместе с `hint`.
- Переменные окружения важнее конфига: `AGENT_QUEUE_CACHE_DIR` (абсолютный путь или `~/…`; и `cache_dir`, и итоги тестов),
  `AGENT_QUEUE_STALE_HOURS`, `AGENT_QUEUE_MERGE_LOCK_STALE_MINUTES`, `AGENT_QUEUE_CLOSE_WAIT_SECONDS`.

## Навык и правило входа

Навык координатора — `skill/agent-queue/SKILL.md` с адаптером Orca `references/orca.md`; `agent-queue install` ставит
его пользовательским навыком Claude Code (`~/.claude/skills/agent-queue`). Навык работает только там, где в основном
чекауте есть `.agent-queue/config.json`: все значения проекта он берёт из `agent-queue config`, правила для заданий
исполнителю и ревьюеру — из `.agent-queue/task-rules.md` (вставляет его в задания целиком). Имя навыка отличается от
проектного `implement-review`, поэтому непереведённые проекты кит не задевает.

Правило входной сессии и ревьюера остаётся в проекте, а не в глобальном `~/.claude/CLAUDE.md`: его видят Claude и
Codex, в том числе те, кто читает только репозиторий, а значения у проектов разные. Первая строка правила —
`<!-- agent-queue rule v<N> -->`. С v2 правило отправляет просьбу изменить саму очередь (команду, навык, сторож, формат
итога, шаблон правила) в очередь кита (`agent-queue enqueue --kit`): в проекте её не делают, даже «сразу» или «сделай сам».

| Шаблон | Что |
|---|---|
| `templates/config.json` | начальный конфиг для `agent-queue init` (`project`, `repo`, `base_branch` подставляются) |
| `templates/task-rules.md` | заготовка правил проекта для заданий |
| `templates/agent-queue.md` | правило входа с `{{tests.full}}`, `{{base_branch}}`, `{{data_rule}}`, `{{repo}}` |
| `templates/orca-automation.txt` | команда создания автоматизации, её печатает `init` |

## Сторож

`agent-queue watchdog <основной чекаут>` замечает очередь, которая стоит, и показывает уведомление на рабочем столе
(`notify-send --app-name "<project>: очередь"`). Запускает его systemd-таймер пользователя каждые 5 минут, в минуты
2, 7, 12, …; экземпляр юнита — путь основного чекаута. Сторож только читает GitHub (`agent-queue has-work`, `gh`) и Orca
(`orca status`, `orca automations list` и `runs`): задачи, метки, автоматизации и координаторов он не трогает. Ставит
его владелец (или сессия по его просьбе), координаторы и исполнители — никогда.

Захват, сделанный между двумя проверками (`claim` пишет `<cache_dir>/last-claim`), тоже начинает отсчёт `claimable`
заново, даже если задача к следующей проверке уже закрыта. Одно уведомление на условие (на задачу для `stale-<N>`), пока оно держится; когда условие проходит, оно снимается, и
повтор снова уведомляет:

| Ключ | Условие |
|---|---|
| `claimable` | `has-work` отвечает «есть работа» 20 минут, и за это время ни одну задачу не взяли: автоматизация не запускает координаторов или они падают до `claim`. Отсчёт заново после каждого захвата и после возвращения Orca. Порог один на все проекты: он покрывает расписания `*/5` и `*/10`. |
| `orca-unreachable` | `orca status --json` → `.result.runtime.reachable` не `true` (или команда упала), а в очереди есть доступная задача или задача в работе. |
| `automation` | последний запуск автоматизации `automation.name` — `skipped_unavailable`, `dispatch_failed`, `skipped_needs_interactive_auth`, упавшая проверка (код 2 — `has-work` не прочитал GitHub; другой код, тайм-аут или ошибка запуска) или неизвестный статус; или автоматизации нет. |
| `stale-<N>` | задача #N в работе (не заблокирована), автор не писал в ней 2,5 ч: близок перехват через 3 ч (`AGENT_QUEUE_STALE_HOURS`). |
| `github` | GitHub не прочитан 3 проверки подряд. Сбой чтения никогда не считается пустой очередью: остальные условия держат своё состояние и отсчёты. |
| `sync-open` | обновление основного чекаута (`last-sync.json`) открыто 20 минут, и его никто не ведёт (`agent-queue sync-open`: блокировка мержа свободна или просрочена) — координатор умер на шагах после влития. `has-work` считает такое обновление работой, навык доводит его до захвата задачи. |

Поставить (после `agent-queue install`, который копирует юниты в `~/.config/systemd/user/`):

```bash
systemctl --user enable --now "agent-queue-watchdog@$(systemd-escape --path <основной чекаут>).timer"
```

Проверить и прочитать журнал:

```bash
systemctl --user list-timers 'agent-queue-watchdog@*'
systemctl --user start "agent-queue-watchdog@$(systemd-escape --path <основной чекаут>).service"   # одна проверка сейчас
tail -n 20 <cache_dir>/watchdog/watchdog.log
journalctl --user -u 'agent-queue-watchdog@*' -n 20
```

Каждая проверка пишет строку `проверка: orca=… доступная задача=… в работе=… автоматизация=…`; уведомление добавляет
`уведомление <ключ>: <заголовок> — <текст>`, снятое условие — `снято <ключ>`, сбой чтения — `ОШИБКА: …`. Рядом с журналом
(`<cache_dir>/watchdog/`): `active/<ключ>` — уведомлено и держится (удалить — уведомит снова на следующей проверке),
`claimable-since`, `in-progress`, `github-failures` — счётчики, `github.err` — stderr последнего чтения GitHub,
`watchdog.log.1` — прошлый журнал (ротация на 1 МБ). Переменные: `WATCHDOG_STATE_DIR`, `WATCHDOG_AUTOMATION_NAME`,
`WATCHDOG_NOW` (для тестов).

- Таймер работает, пока запущен менеджер пользователя (владелец вошёл в систему). `notify-send` нужен
  `DBUS_SESSION_BUS_ADDRESS` графической сессии в `systemctl --user show-environment`; если его нет —
  `dbus-update-activation-environment --systemd DBUS_SESSION_BUS_ADDRESS DISPLAY WAYLAND_DISPLAY` в сессии.
- Снять: `systemctl --user disable --now "agent-queue-watchdog@$(systemd-escape --path <основной чекаут>).timer"`.

## Где что лежит

| Где | Что |
|---|---|
| `bin/activate` | включение проверенной версии и откат |
| `lib/setup.sh` | `install`, `init`, `doctor` |
| `~/.local/share/agent-queue-kit/` | версии `<sha>/`, ссылки `current` и `previous`, `.activate.lock` |
| `~/.config/agent-queue-kit/projects` | основные чекауты проектов очереди, по одному на строку (`#` — комментарий) |
| `bin/agent-queue` | вход: поиск проекта, конфиг, PATH, проверка инструментов |
| `lib/config.sh` | чтение и проверка `config.json` через `jq` |
| `lib/queue.sh` | команды очереди (перенесённый `queue.sh` satu-plus) |
| `reference/test-result.sh` | эталонная запись итога тестов (формат версии 3); ею же пишет итог очередь кита |
| `<cache_dir>/last-sync.json` | последнее обновление основного чекаута: `{old, target, completed, planned, owner, started_at, steps, notes, failed, finished_at}` |
| `<cache_dir>/last-claim` | время последнего `claim` (для сторожа) |
| `skill/agent-queue/` | навык координатора и адаптер Orca |
| `templates/` | шаблоны для `init` и `rules` |
| `lib/rules.sh` | `agent-queue rules` |
| `watchdog/` | `watchdog.sh` и шаблоны юнитов `agent-queue-watchdog@.service`, `.timer` |
| `<cache_dir>/watchdog/` | журнал и состояние сторожа проекта |
| `docs/test-result.md` | формат итога и как подключить запись к своей команде тестов (пример `Makefile`) |
| `tests/` | `run.sh` — все проверки, `full.sh` — они же с записью итога (`tests.full` очереди кита), `shellcheck.sh`, сценарии по командам |
| `.agent-queue/`, `orca.yaml`, `CLAUDE.md`, `AGENTS.md` | очередь самого кита: конфиг и правила заданий, подготовка worktree Orca, правило входа (`entry_rule: files`) |
| `VERSION` | коммит, из которого собрана копия (`git archive` подставляет его сам) |

## Как дорабатывать

Ошибка в ките останавливает очереди всех проектов сразу, поэтому изменение без ревью Codex в `master` не попадает.

Обычный путь — очередь кита: сессия в основном чекауте кита ставит задачу (`agent-queue enqueue`, правило входа в
`CLAUDE.md`), сессия проекта — `agent-queue enqueue --kit`. Автоматизация Orca «agent-queue-kit: очередь агентов» берёт
задачу: Claude делает в worktree, `tests/full.sh` записывает итог, Codex ревьюит, PR вливается после чистого ревью.
Влитое ещё не работает: координаторы всех проектов запускают включённую версию. Включает её `bin/activate` в основном
чекауте кита, потом `~/.local/share/agent-queue-kit/current/bin/agent-queue install`; это делает владелец или сессия
после approve Codex (заметка `after_merge` напоминает в итоговом комментарии задачи).

Без очереди («сделай сам» в сессии кита, или пока очередь кита не работает):

1. Правка в репозитории кита.
2. `tests/run.sh` зелёный.
3. Ревью диффа Codex на чтение:
   ```bash
   codex exec -s read-only --ephemeral -C ~/PhpstormProjects/Projects/noticeup/agent-queue-kit -o <файл> - <<'EOF'
   Review the range <base SHA>..<HEAD SHA> of this repository: <что проверить>.
   Report every finding with severity, file:line, the failure scenario and a fix.
   The last line is exactly «VERDICT: approve» or «VERDICT: changes».
   EOF
   ```
   Замечания исправляются, ревью повторяется на новом SHA, пока не approve.
4. Коммит с «ревью Codex: approve, раунд k» в сообщении, push в `master`.

Просьба изменить очередь, высказанная в сессии проекта, ставится задачей в очередь кита (`agent-queue enqueue --kit`), а не
делается в проекте и не ставится в очередь проекта.

## Проверка

```bash
tests/run.sh            # shellcheck и все сценарии
tests/run.sh config     # только сценарии, в имени которых есть слово
tests/full.sh           # то же с записью итога в кэш очереди кита (полная команда тестов её заданий)
AQ_COMPARE_QUEUE=~/PhpstormProjects/Projects/noticeup/satu-plus/.ai/skills/implement-review/queue.sh \
    bash tests/merge-check.sh   # вдобавок: отказы merge, review-check и test-result отвечают как старая копия
```

Сценарии с строкой `# bases: master main` в начале (`merge-check`, `salvage-check`) идут дважды: с базовой веткой
`master` и командой тестов `make test-worktree`, как у satu-plus, и с `main` и `make test`.

Сценарии работают во временном каталоге: свои `origin`, клон, поддельные `gh`, `orca`, `docker` и `notify-send`,
`HOME` там же. Настоящие GitHub, Orca и кэш координаторов не трогаются.
