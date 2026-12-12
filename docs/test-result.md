# Итог тестов: формат версии 3

Очередь вливает коммит только с полным зелёным прогоном полной команды тестов (`tests.full` конфига) на этом коммите.
Итог пишет сама команда тестов, а не тот, кто её запускал: агент задачи только пересказывает его,
а `agent-queue test-result <SHA>`, `agent-queue self-check` и `agent-queue merge` читают файл.

## Где лежит

`<cache_dir>/test-results/<SHA>/<UTC начала>-<случайное>.json`, файл на каждый прогон. Поздний прогон никогда не
заменяет ранний: отфильтрованный или упавший прогон на том же SHA оставляет прежний полный зелёный на месте.
`AGENT_QUEUE_CACHE_DIR` переносит каталог так же, как `cache_dir` очереди. `agent-queue doctor` проверяет, что последний
файл — версии 2 или 3.

## Поля

| Поле | Что |
|---|---|
| `version` | `3` |
| `sha`, `head_after` | HEAD в начале и в конце прогона (40 hex) |
| `worktree` | абсолютный путь чекаута, где шли тесты |
| `test_args`, `filtered` | аргументы прогона; `filtered` — они не `TEST_RESULT_FULL_ARGS` (по умолчанию `--compact`) |
| `clean_before`, `clean_after` | `git status --porcelain --untracked-files=normal` был пуст |
| `clean` | `clean_before`, `clean_after` и `head_after` = `sha` |
| `js` | `{files, all_files, complete}`: сколько JS-файлов получил node, сколько их в наборе проекта, совпадают ли списки |
| `required` | шаги, без которых прогон не полный (`TEST_RESULT_STEPS`, по умолчанию `["php"]`) |
| `steps` | каждый шаг, который шёл, в порядке первого запуска: `{name, exit, summary}`. `summary`: у `js` — «tests N, pass N, fail N» из node --test, у `php` — строка Pest «Tests: …», у другого шага — последняя непустая строка его stdout; `null` — не нашлась |
| `exit` | код прогона: код упавшего шага, 0 — все прошли |
| `full` | `!filtered && clean`, шёл хотя бы один шаг, `required` не пуст и каждый из него шёл, `js.complete`, и при `js.all_files > 0` у шага `js` есть `summary` |
| `green` | `full && exit == 0`, у каждого шага код 0 и `summary` не `null` |
| `started_at`, `finished_at` | UTC, ISO 8601 |

`agent-queue test-result` и `merge` не верят одним `full` и `green` файла версии 3: прогон засчитывается, только когда
`required` не пуст, каждый шаг из него есть в `steps` и у всех шагов код 0.

Очередь засчитывает и файлы версии 2 — их пишут копии записи, сделанные до версии 3 (satu-plus, sala): там вместо
`required` и `steps` объекты `js` `{…, ran, exit, summary}` и `php` `{ran, exit, summary}`, а полным прогон считается при
шаге `php`. Копию версии 2 можно заменить нынешним `reference/test-result.sh` без правки команды тестов: значения по
умолчанию у переменных те же, что были зашиты в версии 2.

## Как подключить к своей команде тестов

1. Скопировать `reference/test-result.sh` кита в проект — по умолчанию в `docker/test-result.sh`; другой путь
   записать в `tests.recorder` конфига. Скрипт нужен только bash, git и coreutils.
2. Звать его из полной команды тестов вокруг её шагов: `start` перед первым шагом, `step <run> <имя> <команда…>` для
   каждого шага, `finish <run> <код>` в конце. `<run>` — временный каталог одного прогона, его называет команда тестов.
   Имя шага — `js` (node --test), `php` (Pest) или своё `[a-z][a-z0-9-]*`; шаг с другим именем идёт без записи
   (строка предупреждения).
3. Переменные окружения записи: `TEST_RESULT_ARGS` — аргументы прогона (`test_args`), `TEST_RESULT_FULL_ARGS` — аргументы
   полного прогона (по умолчанию `--compact`), `TEST_RESULT_STEPS` — шаги полного прогона через пробелы или переводы строк
   (не задана — `php`; задана без единого шага, даже пустой, или с именем, которым шаг быть не может, — прогон не
   полный), `TEST_RESULT_JS_GLOB` — весь JS-набор проекта относительно корня (по умолчанию `tests/JavaScript/*.test.mjs`;
   набор берётся из самого чекаута, а не из списка, который команда отдаёт node, — так урезанный список виден). Проект без
   JS-тестов `TEST_RESULT_JS_GLOB` не задаёт.

Запись — побочный эффект: что бы в ней ни сломалось, тесты идут и выходят с тем же кодом, а `finish` печатает не
больше одной строки предупреждения. Опции оболочки, которые команда тестов экспортировала (`SHELLOPTS`), шаг получает
такими же, как без записи. Пустой `TEST_RESULT_DIR` — ничего не пишется.

Пример `Makefile` для проекта `shop` с JS-тестами на node и PHP-тестами на Pest (его же прогоняет
`tests/test-result-check.sh` кита):

<!-- tested: tests/test-result-check.sh -->
```make
# agent-queue-kit: every `make test` records its result for the agent queue (docs/test-result.md in the kit).
# AGENT_QUEUE_CACHE_DIR moves it like the queue's cache_dir (the recorder reads a leading ~ as the home directory).
TEST_RESULT_DIR ?= $(or $(AGENT_QUEUE_CACHE_DIR),$(HOME)/.cache/agent-queue-kit/shop)/test-results
TEST_RESULT = bash docker/test-result.sh
test_args ?= --compact
JS_TEST_FILES ?= $(wildcard tests/JavaScript/*.test.mjs)
# A recorded step writes into a pipe: in a terminal ($$tty set) its reporter and colours are asked for explicitly,
# so that the output is the same with and without recording.
JS_TEST = env $${tty:+FORCE_COLOR=1} node --test $${tty:+--test-reporter=spec} $(JS_TEST_FILES)
PHP_TEST = php artisan test $${tty:+--colors=always} $(test_args)

.PHONY: test
test: export TEST_RESULT_ARGS = $(test_args)
test:
	@tty=; [ ! -t 1 ] || tty=1; \
	run=; [ -z "$(TEST_RESULT_DIR)" ] || run="$$(mktemp -u -t test-run.XXXXXXXX)"; status=0; \
	[ -z "$$run" ] || $(TEST_RESULT) start "$$run" "$(TEST_RESULT_DIR)" $(JS_TEST_FILES); \
	if [ -n "$(strip $(JS_TEST_FILES))" ]; then \
	    if [ -n "$$run" ]; then $(TEST_RESULT) step "$$run" js $(JS_TEST); else $(JS_TEST); fi || status=$$?; \
	fi; \
	if [ "$$status" -eq 0 ]; then \
	    if [ -n "$$run" ]; then $(TEST_RESULT) step "$$run" php $(PHP_TEST); else $(PHP_TEST); fi || status=$$?; \
	fi; \
	[ -z "$$run" ] || $(TEST_RESULT) finish "$$run" "$$status"; \
	exit "$$status"
```

- Каталог итогов в `TEST_RESULT_DIR` совпадает с `<cache_dir>/test-results` конфига проекта; запись принимает только
  абсолютный путь (или `~/…`), относительный пачкал бы чекаут.
- В терминале шаг с записью пишет в канал, а не в терминал: свой репортёр и цвета он просит явно, как в примере
  (`--test-reporter=spec` и `FORCE_COLOR=1` у node, `--colors=always` у Pest), — тогда вывод тот же, что и без записи.
- В полном прогоне `test_args` — `--compact`: любой другой (`--filter=…`) делает прогон отфильтрованным.
- Команда, которая гоняет тесты в контейнере, зовёт `step` на хосте вокруг `docker compose run …`: запись видит чекаут
  и git хоста. Так сделано в `make test-worktree` satu-plus (`Makefile`, `docker/test-result.sh`).

## Проект не на PHP

Шаги называются как удобно, а `TEST_RESULT_STEPS` перечисляет обязательные. Так записывает свои проверки сам кит
(`tests/full.sh`, `tests.full` его очереди): два шага — `kit` (`tests/run.sh`, проверки bash-кита) и `plugin`
(`tests/plugin.sh`, тесты плагина Orca с её CLI, с #74), полный прогон — без аргументов и с обоими шагами, итог — в
`<cache_dir>/test-results` из `agent-queue config test_results_dir`. Упавший шаг не останавливает следующий; код
прогона — код первого упавшего:

```bash
run="$(mktemp -u -t kit-test-run.XXXXXXXX)"
status=0
failed() { [ "$status" -ne 0 ] || status="$1"; }
bash reference/test-result.sh start "$run" "$TEST_RESULT_DIR"
bash reference/test-result.sh step "$run" kit bash tests/run.sh "$@" || failed $?
bash reference/test-result.sh step "$run" plugin bash tests/plugin.sh || failed $?
TEST_RESULT_STEPS="kit plugin" TEST_RESULT_FULL_ARGS="" TEST_RESULT_ARGS="$*" bash reference/test-result.sh finish "$run" "$status"
exit "$status"
```

С аргументами (`tests/full.sh <слово>…`) прогон отфильтрованный: шаг `plugin` идёт, только когда его имя содержит
слово, как `tests/run.sh` выбирает сценарии. Без записи итога (`TEST_RESULT_DIR=` или чекаут без конфига очереди) шаги
те же и код выхода тот же.

`TEST_RESULT_STEPS`, `TEST_RESULT_FULL_ARGS` и `TEST_RESULT_ARGS` читает только `finish`. Кит задаёт их одному этому вызову:
экспортированные, они дошли бы до его сценариев, которые сами гоняют запись. Сводка такого шага — последняя непустая
строка его вывода («все проверки прошли», у `plugin` — «N passed, 0 failed»): шаг без вывода зелёным не бывает.

## Ветка старше записи

Коммит, в котором ещё нет файла `tests.recorder`, итог не запишет, сколько ни запускай. `agent-queue test-result` в
этом случае подсказывает в stderr ребейз на `origin/<base_branch>`; навык отправляет такую ветку на ребейз, а не на
повторный прогон.
