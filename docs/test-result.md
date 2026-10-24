# Итог тестов: формат версии 2

Очередь вливает коммит только с полным зелёным прогоном полной команды тестов (`tests.full` конфига) на этом коммите.
Итог пишет сама команда тестов, а не тот, кто её запускал: исполнитель и ревьюер только пересказывают его в отчёте,
а `agent-queue test-result <SHA>` и `agent-queue merge` читают файл.

## Где лежит

`<cache_dir>/test-results/<SHA>/<UTC начала>-<случайное>.json`, файл на каждый прогон. Поздний прогон никогда не
заменяет ранний: отфильтрованный или упавший прогон на том же SHA оставляет прежний полный зелёный на месте.
`AGENT_QUEUE_CACHE_DIR` переносит каталог так же, как `cache_dir` очереди. `agent-queue doctor` проверяет, что последний
файл — версии 2.

## Поля

| Поле | Что |
|---|---|
| `version` | `2` |
| `sha`, `head_after` | HEAD в начале и в конце прогона (40 hex) |
| `worktree` | абсолютный путь чекаута, где шли тесты |
| `test_args`, `filtered` | аргументы прогона; `filtered` — они не `--compact` |
| `clean_before`, `clean_after` | `git status --porcelain --untracked-files=normal` был пуст |
| `clean` | `clean_before`, `clean_after` и `head_after` = `sha` |
| `js` | `{files, all_files, complete, ran, exit, summary}`: сколько JS-файлов получил node, сколько их в наборе проекта, совпадают ли списки, шёл ли шаг, его код и строка «tests N, pass N, fail N» |
| `php` | `{ran, exit, summary}`: шёл ли шаг, его код и строка Pest «Tests: …» |
| `exit` | код прогона: код упавшего шага, 0 — все прошли |
| `full` | `!filtered && clean && php.ran && js.complete && (js.all_files == 0 \|\| js.summary != null)` |
| `green` | `full && exit == 0`, каждый запущенный шаг с кодом 0 и `php.summary` не пуст |
| `started_at`, `finished_at` | UTC, ISO 8601 |

Формат рассчитан на PHP и JS. Для проекта не на PHP понадобится следующая версия формата со списком шагов — её делаем,
когда такой проект подключается.

## Как подключить к своей команде тестов

1. Скопировать `reference/test-result.sh` кита в проект — по умолчанию в `docker/test-result.sh`; другой путь
   записать в `tests.recorder` конфига. Скрипт нужен только bash, git и coreutils.
2. Звать его из полной команды тестов вокруг её шагов: `start` перед первым шагом, `step <run> js|php <команда…>` для
   каждого шага, `finish <run> <код>` в конце. `<run>` — временный каталог одного прогона, его называет команда тестов.
3. Переменные окружения записи: `TEST_RESULT_ARGS` — аргументы прогона (`test_args`), `TEST_RESULT_JS_GLOB` — весь
   JS-набор проекта относительно корня (по умолчанию `tests/JavaScript/*.test.mjs`; набор берётся из самого чекаута, а
   не из списка, который команда отдаёт node, — так урезанный список виден). Проект без JS-тестов ничего не задаёт.

Запись — побочный эффект: что бы в ней ни сломалось, тесты идут и выходят с тем же кодом, а `finish` печатает не
больше одной строки предупреждения. Пустой `TEST_RESULT_DIR` — ничего не пишется.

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

## Ветка старше записи

Коммит, в котором ещё нет файла `tests.recorder`, итог не запишет, сколько ни запускай. `agent-queue test-result` в
этом случае подсказывает в stderr ребейз на `origin/<base_branch>`; навык отправляет такую ветку на ребейз, а не на
повторный прогон.
