// Verdicts of «Готовность к работе ИИ» (task #125; one project per check since task #132) for the panel's tests and
// scenarios (plugin/panel.test.tsx, plugin/panel.check.ts) and the worker's: the verdict of one project as the worker
// keeps it — my-shop ✗ by its setup and by Docker of the computer; every row ✓ but a ⚠ «так задумано»; a loaded one —
// a name of exactly 60 characters (or 60 lowercase letters without a hyphen), «Компьютер» with 2 reasons, «Проект» with
// 5, one of exactly 200 characters —; the stored value of the verdicts by project, and the one verdict of the computer
// of 0.3.8–0.3.9; the titles of the tasks of a loaded queue (120 characters, with spaces and without); a project ✗ by
// a setup Orca skipped (task #138) — named with 100 letters without a break, «Проект» with 1 reason or with 5 of up to
// 200 characters. The projects, reasons and titles are invented. Orca never loads this file: no entry of orca-plugin.json imports it.
import { READINESS_KEY, type Reason, type Verdict } from '../readiness.ts'

/** The name of exactly 60 characters. */
export const LONG_NAME = 'a-very-long-invented-project-name-to-check-the-panel-width-x'
/** The name of exactly 60 lowercase latin letters, without a hyphen or a space: no place to break it. */
export const SOLID_NAME = 'averylonginventedprojectnamewithoutanybreakstocheckthepanelx'
/** The name of exactly 100 lowercase latin letters, without a hyphen or a space (task #138). */
export const HUNDRED_NAME = 'averylonginventedprojectnamewithoutanybreakstocheckthepanelwidthandhundredlettersinallnowtheendxyzqx'
/** A task title of exactly 120 characters, and one of 120 characters without a space. */
export const LONG_TITLE = 'Придуманная задача: выгрузка отчёта о продажах за выбранный период с группировкой по складам, менеджерам и видам оплаты.'
export const SOLID_TITLE = 'Придуманнаязадачаоченьдлинноеназваниебезпробеловчтобыпроверитьпереносстрокивпанелиочередиипроверитьчтоничегоневылезаетза'

/** A reason of exactly 200 characters, starting with `seed`. */
export function reason200(seed: string): string {
  return `${seed}: ${'тесты рабочего места пошли бы в базу основной копии, а не в свою; '.repeat(5)}`.slice(0, 200)
}

const DOCKER: Reason = { mark: 'bad', text: 'Docker не отвечает', source: 'computer' }

/** The project the verdicts are of: p1 my-shop by default. */
type Of = { projectId: string; name: string; path: string }
const SHOP: Of = { projectId: 'p1', name: 'my-shop', path: '/work/my-shop' }

/** my-shop ✗ by its setup and by Docker; «Компьютер» ✗, «MCP-серверы» ⚠. */
export function heldVerdict(at: number, of: Of = SHOP): Verdict {
  return {
    at,
    computer: { mark: 'bad', reasons: ['Docker не отвечает: в основной копии есть файл Compose'] },
    mcp: { mark: 'warn', reasons: ['context-tools (настройки пользователя) не подключается: нет входа'] },
    project: { ...of, reasons: [{ mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' }, DOCKER] }
  }
}

/** Every row ✓, the row «Проект» ⚠ «так задумано» only: the card folds. */
export function readyVerdict(at: number, of: Of = SHOP): Verdict {
  return {
    at,
    computer: { mark: 'ok', reasons: ['git, gh, Claude Code, Docker — на месте'] },
    mcp: { mark: 'ok', reasons: ['все подключаются'] },
    project: { ...of, reasons: [{ mark: 'warn', text: 'Boost смотрит в основную копию', source: 'project', intended: true }] }
  }
}

/** The loaded verdict: the project named `name` (LONG_NAME by default), «Компьютер» ✗ with 2 reasons, «MCP-серверы» ⚠,
 *  «Проект» ✗ with 5 reasons — one of exactly 200 characters, one «· компьютер». */
export function loadedVerdict(at: number, name: string = LONG_NAME): Verdict {
  return {
    at,
    computer: {
      mark: 'bad',
      reasons: ['Docker не отвечает: в основной копии есть файл Compose — запустите Docker и проверьте снова', 'Проверяющий из настроек проекта не найден: сверка картины не запустится']
    },
    mcp: { mark: 'warn', reasons: ['context-tools (настройки пользователя) не подключается в проекте: нет входа; задачам не мешает'] },
    project: {
      projectId: 'p1',
      name,
      path: `/work/${name}`,
      reasons: [
        DOCKER,
        { mark: 'bad', text: reason200('подготовка'), source: 'project' },
        { mark: 'bad', text: 'Orca здесь не запускает подготовку из orca.yaml', source: 'project' },
        { mark: 'warn', text: 'MCP-сервер рабочего места смотрит в основную копию', source: 'project' },
        { mark: 'warn', text: 'нет .agent-queue/task-rules.md', source: 'project' }
      ]
    }
  }
}

/** ✗ «Orca здесь не запускает подготовку» by a skip the plugin wrote down (task #138): task #12043, the source
 *  «компьютер». */
export const SKIP_REASON: Reason = {
  mark: 'bad',
  text: 'Orca здесь не запускает подготовку: пропустила её у задачи #12043 17.12.2026 09:41 (в orca.yaml она есть). Проверьте в настройках проекта в Orca, что подготовка запускается',
  source: 'computer'
}

/** The project `name` (HUNDRED_NAME by default) ✗ by the setup Orca skipped (task #138): «Компьютер» and «MCP-серверы» ✓,
 *  «Проект» with that reason alone, or with 5 — the four others of exactly 200 characters. */
export function skippedVerdict(at: number, reasons: 1 | 5, name: string = HUNDRED_NAME): Verdict {
  const more: Reason[] = [
    { mark: 'bad', text: reason200('подготовка'), source: 'project' },
    { mark: 'bad', text: reason200('база тестов'), source: 'project' },
    { mark: 'warn', text: reason200('MCP-сервер рабочего места'), source: 'project' },
    { mark: 'warn', text: reason200('правила агента задачи'), source: 'project' }
  ]
  return {
    at,
    computer: { mark: 'ok', reasons: ['git, gh, Claude Code, Docker — на месте'] },
    mcp: { mark: 'ok', reasons: ['все подключаются'] },
    project: { projectId: 'p1', name, path: `/work/${name}`, reasons: reasons === 1 ? [SKIP_REASON] : [SKIP_REASON, ...more] }
  }
}

/** Task #144: a project name of exactly 100 characters with spaces and hyphens. */
export const HUNDRED_SPACED_NAME = 'an invented project name with spaces and hyphens - to check how the panel wraps it, one hundred chrs'
/** Task #144: a line of a setup script of exactly 135 characters. */
export const LINE_135 = `docker compose run --rm --no-deps app php artisan migrate:fresh --seed --database=worktree_testing --env=testing --force ${'x'.repeat(135)}`.slice(0, 135)
/** Task #144: the setup script of the consent, 4 lines. */
export const SCRIPT_4 = ['composer install --no-interaction', 'npm ci', 'cp .env.testing .env', 'php artisan key:generate'].join('\n')
/** Task #144: the setup script of the consent, 14 lines — one of exactly 135 characters — with a command of defaultTabs, as
 *  the worker composes it (plugin/consent.ts, approvalText). */
export const SCRIPT_14 = [
  'set -e',
  'composer install --no-interaction --prefer-dist',
  'npm ci',
  'cp .env.testing .env',
  'php artisan key:generate',
  LINE_135,
  'npm run build',
  'php artisan storage:link',
  'php artisan config:clear',
  'php artisan route:cache',
  'echo "ready"',
  '',
  '# defaultTabs[1] Сервер',
  'php artisan serve --port=0'
].join('\n')

/** The value the worker keeps under READINESS_KEY: the verdicts by the id of their project. */
export function storedOf(...verdicts: Verdict[]): { version: 2; projects: Record<string, Verdict> } {
  return { version: 2, projects: Object.fromEntries(verdicts.map((v) => [v.project.projectId, v])) }
}

/** The storage of the plugin holding these verdicts, for mockHost (a copy). */
export function storageOf(...verdicts: Verdict[]): Record<string, never> {
  return { [READINESS_KEY]: JSON.parse(JSON.stringify(storedOf(...verdicts))) as never }
}

/** The one verdict of the computer of 0.3.8–0.3.9: my-shop ✗ (one reason of the project, one of the computer), crm ⚠
 *  «так задумано», bot ✓. */
export function oldVerdict(at: number): unknown {
  return {
    at,
    computer: { mark: 'bad', reasons: ['Docker не отвечает'] },
    mcp: { mark: 'warn', reasons: ['Boost в crm смотрит в основную копию — так задумано'] },
    projects: [
      { projectId: 'p1', name: 'my-shop', path: '/work/my-shop', reasons: [{ mark: 'bad', text: 'нет подготовки рабочего места', source: 'project' }, DOCKER] },
      { projectId: 'p2', name: 'crm', path: '/work/crm', reasons: [{ mark: 'warn', text: 'Boost смотрит в основную копию', source: 'project', intended: true }] },
      { projectId: 'p3', name: 'bot', path: '/work/bot', reasons: [] }
    ]
  }
}
