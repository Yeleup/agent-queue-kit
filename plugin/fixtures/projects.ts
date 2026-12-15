// Projects of Orca for the header of the panel (task #128: the version of the plugin next to «Agent Queue» holds other
// data) in plugin/panel.test.tsx and plugin/panel.check.ts: one project with a name of 7 characters, and twelve with the
// picked one named with exactly 60 characters. The names are invented. Orca never loads this file: no entry of
// orca-plugin.json imports it.
import type { ProjectChoice } from '../protocol.ts'
import { LONG_NAME } from './readiness.ts'

/** The name of 7 characters. */
export const SHORT_NAME = 'my-shop'

/** The one project, picked: p1 `my-shop`. */
export function oneProject(): ProjectChoice[] {
  return [{ id: 'p1', name: SHORT_NAME, path: `/work/${SHORT_NAME}`, connected: true }]
}

/** Twelve projects, the picked one p1 named with LONG_NAME (60 characters); the last three not connected. */
export function twelveProjects(): ProjectChoice[] {
  const names = [LONG_NAME, SHORT_NAME, 'bot', 'tools', 'blog', 'api', 'docs', 'mobile', 'landing', 'admin', 'reports', 'chat']
  return names.map((name, i) => ({ id: `p${i + 1}`, name, path: `/work/${name}`, connected: i < 9 }))
}
