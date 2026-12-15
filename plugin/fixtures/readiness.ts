// Verdicts of «Готовность к работе ИИ» (task #125) for the panel's tests and scenarios (plugin/panel.test.tsx,
// plugin/panel.check.ts): one of three projects — my-shop ✗ by its setup and by Docker of the computer, crm ⚠ «так
// задумано», bot ✓ —, the same with every row ✓ or ⚠ «так задумано», and a loaded one — 12 projects, a name of exactly
// 60 characters, projects with two reasons of exactly 200 characters, ✗ «· компьютер» on three, seven ready. The projects and reasons are invented. Orca never loads
// this file: no entry of orca-plugin.json imports it.
import type { Reason, Verdict } from '../readiness.ts'

/** The name of exactly 60 characters. */
export const LONG_NAME = 'a-very-long-invented-project-name-to-check-the-panel-width-x'

/** A reason of exactly 200 characters, starting with `seed`. */
export function reason200(seed: string): string {
  return `${seed}: ${'тесты рабочего места пошли бы в базу основной копии, а не в свою; '.repeat(5)}`.slice(0, 200)
}

const DOCKER: Reason = { mark: 'bad', text: 'Docker не отвечает', source: 'computer' }

/** my-shop ✗ by its setup and by Docker, crm ⚠ «так задумано», bot ✓. */
export function heldVerdict(at: number): Verdict {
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

/** The same three projects, every row ✓ or ⚠ «так задумано»: the card folds. */
export function readyVerdict(at: number): Verdict {
  const v = heldVerdict(at)
  return {
    ...v,
    computer: { mark: 'ok', reasons: ['git, gh, Claude Code, Docker — на месте'] },
    mcp: { mark: 'ok', reasons: ['все подключаются'] },
    projects: v.projects.map((p) => ({ ...p, reasons: p.reasons.filter((r) => r.intended === true) }))
  }
}

/** 12 projects: 4 ✗ (three of them by the computer), 1 ⚠ «так задумано», 7 ✓; my-shop (p1, the project of the panel)
 *  ✗ by two reasons of 200 characters, the name of 60 characters ✗ by Docker and two reasons of 200 characters. */
export function loadedVerdict(at: number): Verdict {
  const names = ['my-shop', LONG_NAME, 'bot', 'tools', 'blog', 'api', 'docs', 'mobile', 'landing', 'admin', 'reports', 'chat']
  const reasons: Reason[][] = [
    [
      { mark: 'bad', text: reason200('подготовка'), source: 'project' },
      { mark: 'bad', text: reason200('базы'), source: 'project' }
    ],
    [DOCKER, { mark: 'bad', text: reason200('тесты'), source: 'project' }, { mark: 'warn', text: reason200('MCP'), source: 'project' }],
    [DOCKER],
    [DOCKER],
    [{ mark: 'warn', text: 'Boost смотрит в основную копию', source: 'project', intended: true }]
  ]
  return {
    at,
    computer: { mark: 'bad', reasons: ['Docker не отвечает: мешает трём проектам'] },
    mcp: { mark: 'ok', reasons: ['все подключаются'] },
    projects: names.map((name, i) => ({ projectId: `p${i + 1}`, name, path: `/work/${name}`, reasons: reasons[i] ?? [] }))
  }
}
