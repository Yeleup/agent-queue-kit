// Invented findings and results of trials, for the tests: nothing here is of a real check.
import { LINES } from './lines.mjs'

export const trialOf = (bad: number[] = [], more: object = {}) => ({
  orca: '1.4.330',
  plugin: 'v0.3.15',
  version: '0.3.15',
  commit: 'c0',
  at: '2026-12-24T05:40:00.000Z',
  lines: LINES.map((l: { title: string }, i: number) => ({ n: i + 1, title: l.title, ok: !bad.includes(i + 1), why: bad.includes(i + 1) ? 'факта нет' : 'факт есть' })),
  tests: { ok: true, passed: 545, all: 545, why: null },
  ...more
})

export const broken = (more: object = {}) => ({
  key: 'workspace-stays',
  title: 'Рабочее место не убирается после слияния',
  lines: [8],
  was: 'задача влита, а её папка остаётся',
  will: 'плагин подтверждает удаление сам, папка уходит',
  cause: 'новая Orca ждёт подтверждения удаления',
  fact: 'Orca 1.4.330, docs/reference/plugin-host-api.md: удаление рабочего места просит подтверждения',
  files: ['plugin/deliver.ts'],
  touches: [],
  done: ['После слияния папки и ветки задачи нет, подтверждения никто не нажимал.'],
  ...more
})

export const idea = (more: object = {}) => ({
  key: 'phone',
  title: '«Ждёт тебя» на телефоне',
  was: 'вопрос агента виден только в панели на компьютере',
  will: 'вопрос приходит и в приложение Orca на телефоне',
  fact: 'Orca 1.4.330 отдаёт уведомления плагинов в приложение',
  done: ['Вопрос агента приходит уведомлением в приложение Orca.'],
  ...more
})

export const second = () =>
  idea({ key: 'why-stopped', title: 'Причина остановки агента', was: 'в панели: «агент остановился»', will: 'в панели: «кончился лимит, продолжит в 15:00»', done: ['В панели видна причина остановки и время продолжения.'] })
