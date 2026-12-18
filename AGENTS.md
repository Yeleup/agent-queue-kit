# agent-queue-kit

Плагин Orca «Agent Queue» — очередь агентов для проектов владельца: задачи — issues GitHub с меткой `agent`, каждую
делает один агент в своём рабочем месте Orca. Плагин работает на Linux, macOS и Windows.

## Что где

- `orca-plugin.json` — манифест: версия, доступ, панель, крючки, MCP-сервер.
- `plugin/` — код на TypeScript без сборки (Orca загружает `.ts` и `.tsx` как есть); `plugin/*.test.ts(x)` — тесты,
  `plugin/panel.check.ts` — сценарии панели, `plugin/fixtures/` — стенды тестов.
- `README.md` — всё поведение плагина, по-русски. Оглавление: `grep -n '^#' README.md`; роль каждого файла — раздел
  «Где что лежит».
- `.agent-queue/` — очередь самого репозитория (`config.json`, `task-rules.md`); меняет владелец.
- `orca.yaml` — подготовка рабочего места Orca этого репозитория.

## Проверка

Сборки нет. Тесты — только команды Orca в корне репозитория (раздел README «Проверка»):

- `orca-ide plugin check .` — плагин и панель во всех сценариях;
- `orca-ide plugin test .` — тесты.

В терминале Orca вместо `orca-ide` — `"$ORCA_CLI_COMMAND"`; голый `orca` — никогда (в Linux это экранный диктор
GNOME).

## Как дорабатывать

README, раздел «Как дорабатывать»; агент задачи очереди следует `.agent-queue/task-rules.md`. README и тексты для
владельца — по-русски, код и комментарии — по-английски.

`CLAUDE.md` (для Claude) и `AGENTS.md` (для Codex) — один текст: меняйте оба.
