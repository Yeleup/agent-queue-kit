// The panel `queue` of the Agent Queue plugin: a components panel in Orca's right sidebar (orca-plugin.json), in the
// language of the setting `language` (plugin/i18n.ts), following its changes while it is open.
//
// On top the project picker: the git projects of Orca on this computer, the focused workspace's first. A project without
// .agent-queue/config.json gets the form «Проект ещё не подключён» (screen A1 of the picture) with what the worker found
// filled in; «Подключить проект» writes the config, commits and pushes it and creates the labels (plugin/project.ts).
// A connected project — by the plugin, or of the bash kit — shows that it is connected, and «Настройки очереди» opens
// the same form with its values, saved the same way. Its queue (screen A2) comes with the next task of the set.
//
// Under the heading, warnings about the MCP server of the plugin: that it did not start on this computer, and every
// project where the rule of the queue went as a file instead (plugin/fallback.ts keeps them in the plugin's storage,
// plugin/status.ts, which this panel reads and follows).
import {
  Badge,
  Box,
  Button,
  Callout,
  Code,
  Collapsible,
  Field,
  Heading,
  IconButton,
  Input,
  Link,
  RadioGroup,
  Row,
  Select,
  Skeleton,
  Spinner,
  Stack,
  Text,
  Textarea,
  EmptyState,
  atom,
  plugin,
  read,
  set,
  settings,
  type PanelContext
} from 'orca'
import type { FormValues } from './config.ts'
import { DEFAULT_LANGUAGE, LANGUAGE_SETTING, fill, languageOf, texts, type Language, type Texts } from './i18n.ts'
import './protocol.ts'
import type { CheckState, ProjectRef, ProjectState, SaveAnswer, SaveError, Source } from './protocol.ts'
import { STATUS_KEY, type McpStatus } from './status.ts'

/** The language of the setting; null until it is read. */
const language = atom<Language | null>(null)
/** The projects of Orca; null until read. */
const projects = atom<ProjectRef[] | null>(null)
/** The project picked, remembered between runs of the panel. */
const picked = atom<string | null>('picked-project', null, { persist: 'plugin' })
/** What the form shows for the picked project; null while it is read. */
const project = atom<ProjectState | null>(null)
/** The last error of a request to the worker. */
const failure = atom<string | null>(null)
/** The values of the form now, and those it showed first (null for a project not connected yet). */
const values = atom<FormValues | null>(null)
const before = atom<FormValues | null>(null)
/** The form of a connected project is open. */
const editing = atom(false)
const saving = atom(false)
const outcome = atom<{ answer: SaveAnswer; base: string; fresh: boolean } | null>(null)
const check = atom<CheckState | null>(null)
/** The state of the MCP server that the worker keeps in storage; null before the worker wrote one. */
const mcp = atom<McpStatus | null>(STATUS_KEY, null, { persist: 'storage' })

const errorText = (error: unknown): string => {
  const e = error as { code?: string; message?: string }
  return [e.code, e.message].filter(Boolean).join(': ') || String(error)
}

/** Reads the setting; the default when Orca does not answer, so the panel never stays a placeholder. */
async function readLanguage(): Promise<void> {
  try {
    set(language, languageOf(await settings.get(LANGUAGE_SETTING)))
  } catch {
    set(language, DEFAULT_LANGUAGE)
  }
}

async function loadProject(id: string): Promise<void> {
  set(project, null)
  set(values, null)
  set(before, null)
  set(editing, false)
  set(outcome, null)
  set(check, null)
  set(failure, null)
  try {
    const state = await plugin.request('queue.project', { projectId: id }, { timeoutMs: 60_000 })
    set(project, state)
    set(values, state.values)
    set(before, state.status === 'none' ? null : state.values)
    const last = await plugin.request('queue.checkState', { projectId: id })
    set(check, last)
  } catch (error) {
    set(failure, errorText(error))
  }
}

async function loadProjects(): Promise<void> {
  set(failure, null)
  try {
    const answer = await plugin.request('queue.projects', {}, { timeoutMs: 30_000 })
    set(projects, answer.projects)
    const keep = answer.projects.some((p) => p.id === read(picked)) ? read(picked) : answer.current
    set(picked, keep)
    if (keep) await loadProject(keep)
  } catch (error) {
    set(projects, [])
    set(failure, errorText(error))
  }
}

export function setup(ctx: PanelContext): void {
  ctx.subscriptions.push(
    settings.onDidChange(({ key }) => {
      if (key === LANGUAGE_SETTING) void readLanguage()
    }),
    plugin.on('queue.check.changed', (state) => {
      if (state.projectId === read(picked)) set(check, state)
    })
  )
  void readLanguage()
  void loadProjects()
}

function change<K extends keyof FormValues>(key: K, value: FormValues[K]): void {
  const now = read(values)
  if (now) set(values, { ...now, [key]: value })
}

async function runCheck(): Promise<void> {
  const id = read(picked)
  const now = read(values)
  if (!id || !now || now.testsFull.trim() === '') return
  try {
    set(check, await plugin.request('queue.check', { projectId: id, command: now.testsFull }, { timeoutMs: 60_000 }))
  } catch (error) {
    set(check, { projectId: id, command: now.testsFull, state: 'unknown', detail: errorText(error), startedAt: Date.now(), endedAt: Date.now() })
  }
}

async function submit(): Promise<void> {
  const id = read(picked)
  const now = read(values)
  const state = read(project)
  if (!id || !now || !state || read(saving)) return
  const shown = read(before)
  const base = shown ? shown.baseBranch : now.baseBranch
  set(saving, true)
  set(outcome, null)
  try {
    const answer = await plugin.request('queue.save', { projectId: id, before: shown, values: now }, { timeoutMs: 120_000 })
    if (answer.ok) {
      const fresh = await plugin.request('queue.project', { projectId: id }, { timeoutMs: 60_000 })
      set(project, fresh)
      set(values, fresh.values)
      set(before, fresh.values)
      set(editing, false)
    }
    set(outcome, { answer, base, fresh: shown === null })
  } catch (error) {
    set(outcome, { answer: { ok: false, error: { code: 'request', detail: errorText(error) } }, base, fresh: shown === null })
  } finally {
    set(saving, false)
  }
}

function sourceText(t: Texts, source: Source): string {
  if (source === 'git') return t.fromGit
  if (source === 'gh') return t.fromGh
  if (source === 'config') return t.fromConfig
  if (source === 'none') return t.notFound
  return fill(t.foundIn, { source })
}

function SourceBadge({ t, source }: { t: Texts; source: Source }) {
  if (source === 'none') return <Badge tone="warning">{t.notFound}</Badge>
  return <Badge tone="success">{`✓ ${sourceText(t, source)}`}</Badge>
}

function errorOf(t: Texts, error: SaveError): string {
  switch (error.code) {
    case 'gh-missing':
      return `${t.ghMissing}. ${t.ghMissingHint}`
    case 'gh-auth':
      return `${t.ghAuth}${error.detail ? ` (${error.detail})` : ''}. ${t.ghAuthHint}`
    case 'not-on-base':
      return fill(t.errNotOnBase, { branch: error.branch || 'HEAD', base: error.base })
    case 'diverged':
      return fill(t.errDiverged, { base: error.base, ahead: error.ahead, behind: error.behind })
    case 'ahead':
      return fill(t.errAhead, { base: error.base, ahead: error.ahead })
    case 'no-remote-branch':
      return fill(t.errNoRemoteBranch, { base: error.base })
    case 'exists':
      return t.errExists
    case 'vanished':
      return t.errVanished
    case 'invalid':
      return `${t.errInvalid} ${error.problems.join('; ')}`
    case 'no-repo':
      return fill(t.errNoRepo, { detail: error.detail })
    case 'project-name':
      return fill(t.errProjectName, { detail: error.detail })
    case 'push':
      return fill(t.errPush, { detail: error.detail })
    case 'labels':
      return fill(t.errLabels, { detail: error.detail })
    case 'request':
      return fill(t.errRequest, { detail: error.detail })
    default:
      return fill(t.errGit, { detail: error.detail })
  }
}

function Outcome({ t }: { t: Texts }) {
  const now = read(outcome)
  if (!now) return null
  const { answer } = now
  if (!answer.ok)
    return (
      <Callout tone="danger" title={t.errorTitle} icon="error">
        <Text>{errorOf(t, answer.error)}</Text>
      </Callout>
    )
  const done = answer.commit
    ? fill(now.fresh ? t.savedConnect : t.savedEdit, { commit: answer.commit.slice(0, 7), base: now.base })
    : t.savedNothing
  return (
    <Callout tone="success" title={done} icon="check">
      {answer.labelsCreated.length > 0 ? <Text>{fill(t.labelsCreated, { labels: answer.labelsCreated.join(', ') })}</Text> : null}
    </Callout>
  )
}

function CheckStatus({ t }: { t: Texts }) {
  const state = read(check)
  const now = read(values)
  if (!state) return null
  const other = now && state.command !== now.testsFull ? ` · ${fill(t.checkOther, { command: state.command })}` : ''
  if (state.state === 'running') return <Spinner label={t.checkRunning + other} />
  if (state.state === 'passed') return <Badge tone="success">{t.checkPassed + other}</Badge>
  if (state.state === 'failed') return <Badge tone="danger">{t.checkFailed + other}</Badge>
  return <Badge tone="warning">{fill(t.checkUnknown, { detail: state.detail ?? '?' }) + other}</Badge>
}

function Setup({ t, state }: { t: Texts; state: ProjectState }) {
  const s = state.setup
  if (s.kind === 'orca')
    return (
      <Field label={t.setup} description={t.setupOrcaHint}>
        <Row gap="sm" align="center" justify="between">
          <Text>{t.setupOrca}</Text>
          <Badge tone="success">✓ Orca</Badge>
        </Row>
        <Code block>{s.script}</Code>
      </Field>
    )
  if (s.kind === 'orca-none')
    return (
      <Field label={t.setup} description={t.setupOrcaHint}>
        <Row gap="sm" align="center" justify="between">
          <Text muted>{t.setupOrcaNone}</Text>
          <Badge tone="neutral">Orca</Badge>
        </Row>
      </Field>
    )
  return (
    <Field label={t.setup} description={t.setupKitHint}>
      {s.kind === 'kit-run' ? (
        <Stack gap="xs">
          <Text>{t.setupKit}</Text>
          <Code block>{s.command}</Code>
        </Stack>
      ) : (
        <Text tone={s.kind === 'kit-missing' ? 'warning' : 'neutral'}>{s.kind === 'kit-none' ? t.setupKitNone : t.setupKitMissing}</Text>
      )}
    </Field>
  )
}

function Form({ t, state, form }: { t: Texts; state: ProjectState; form: FormValues }) {
  const fresh = state.status === 'none'
  const shown = read(before)
  const base = shown ? shown.baseBranch : form.baseBranch
  const agent = state.agents.find((a) => a.id === form.agent)
  const busy = read(saving)
  const testsEmpty = form.testsFull.trim() === ''
  const maxValue = form.maxInProgress === null ? 'none' : String(form.maxInProgress)
  const maxOptions = [
    ...['1', '2', '3'].map((n) => ({ value: n, label: n })),
    ...(form.maxInProgress !== null && form.maxInProgress > 3 ? [{ value: maxValue, label: maxValue }] : []),
    { value: 'none', label: t.noLimit }
  ]
  return (
    <Stack gap="md">
      {fresh ? (
        <Callout tone="accent" title={t.formTitle}>
          <Text>{t.formHint}</Text>
        </Callout>
      ) : (
        <Heading level={3}>{t.editTitle}</Heading>
      )}
      {state.status === 'invalid' ? (
        <Callout tone="danger" title={t.invalidTitle} icon="warning">
          <Stack gap="xs">
            {state.problems.map((p) => (
              <Text key={p}>{p}</Text>
            ))}
          </Stack>
        </Callout>
      ) : null}
      {state.gh.ok ? null : (
        <Callout tone="warning" title={state.gh.problem === 'missing' ? t.ghMissing : t.ghAuth} icon="warning">
          <Text>{state.gh.problem === 'missing' ? t.ghMissingHint : t.ghAuthHint}</Text>
        </Callout>
      )}
      <Field label={t.baseBranch}>
        <Row gap="sm" align="center">
          <Box grow>
            <Input label={t.baseBranch} labelHidden value={form.baseBranch} onChange={(v) => change('baseBranch', v)} />
          </Box>
          <SourceBadge t={t} source={state.sources.baseBranch} />
        </Row>
      </Field>
      <Field label={t.testsFull} error={testsEmpty ? t.testsMissing : undefined}>
        <Row gap="sm" align="center">
          <Box grow>
            <Input label={t.testsFull} labelHidden value={form.testsFull} invalid={testsEmpty} onChange={(v) => change('testsFull', v)} />
          </Box>
          <SourceBadge t={t} source={state.sources.testsFull} />
        </Row>
        <Row gap="sm" align="center">
          {testsEmpty ? <Text muted>{t.checkRun}</Text> : <Link onPress={() => runCheck()}>{t.checkRun}</Link>}
          <CheckStatus t={t} />
        </Row>
      </Field>
      <Setup t={t} state={state} />
      <Field label={t.agent}>
        <Row gap="sm" align="center">
          <Box grow>
            <Select
              label={t.agent}
              labelHidden
              value={form.agent}
              options={state.agents.map((a) => ({ value: a.id, label: a.label }))}
              onChange={(v) => change('agent', v)}
            />
          </Box>
          <Badge tone={agent?.installed ? 'neutral' : 'warning'}>{agent?.installed ? t.installed : t.notInstalled}</Badge>
        </Row>
      </Field>
      <RadioGroup
        label={t.maxInProgress}
        orientation="horizontal"
        value={maxValue}
        options={maxOptions}
        onChange={(v) => change('maxInProgress', v === 'none' ? null : Number(v))}
      />
      <Collapsible title={t.more} description={t.moreHint} defaultOpen={false}>
        <Stack gap="md">
          <Textarea
            label={t.afterMerge}
            value={form.afterMerge}
            rows={3}
            placeholder="make migrate"
            onChange={(v) => change('afterMerge', v)}
          />
          <Text muted size="sm">
            {t.afterMergeHint}
          </Text>
          {state.fixedSteps.length > 0 ? (
            <Stack gap="xs">
              <Text muted size="sm">
                {t.fixedSteps}
              </Text>
              {state.fixedSteps.map((s) => (
                <Code key={String(s.index)} block>
                  {s.text}
                </Code>
              ))}
            </Stack>
          ) : null}
          <Textarea label={t.dataRule} value={form.dataRule} rows={4} onChange={(v) => change('dataRule', v)} />
          <RadioGroup
            label={t.githubLanguage}
            orientation="horizontal"
            value={form.githubLanguage}
            options={[
              { value: 'ru', label: t.languageRu },
              { value: 'en', label: t.languageEn }
            ]}
            onChange={(v) => change('githubLanguage', v === 'en' ? 'en' : 'ru')}
          />
        </Stack>
      </Collapsible>
      <Outcome t={t} />
      <Row gap="sm" align="center">
        <Button
          variant="solid"
          tone="accent"
          icon={busy ? undefined : 'check'}
          disabled={busy || testsEmpty || !state.gh.ok}
          onPress={() => submit()}
        >
          {busy ? t.saving : fresh ? t.connect : t.save}
        </Button>
        {!fresh ? (
          <Button variant="ghost" disabled={busy} onPress={() => cancel()}>
            {t.cancel}
          </Button>
        ) : null}
      </Row>
      <Text muted size="sm">
        {fill(t.saveHint, { base: base || '…' })}
      </Text>
    </Stack>
  )
}

function cancel(): void {
  set(values, read(before))
  set(editing, false)
}

function Connected({ t, state }: { t: Texts; state: ProjectState }) {
  const kit = state.status === 'kit'
  return (
    <Stack gap="md">
      <Callout tone={kit ? 'neutral' : 'success'} title={kit ? t.kitTitle : t.connectedTitle} icon={kit ? 'info' : 'check'}>
        <Text>{kit ? t.kitHint : t.connectedHint}</Text>
      </Callout>
      <Outcome t={t} />
      <Button variant="outline" icon="settings" onPress={() => set(editing, true)}>
        {t.editSettings}
      </Button>
    </Stack>
  )
}

function Body({ t }: { t: Texts }) {
  const list = read(projects)
  const state = read(project)
  const form = read(values)
  const error = read(failure)
  if (error)
    return (
      <Callout tone="danger" title={t.loadFailed} icon="error">
        <Stack gap="sm">
          <Text>{fill(t.errRequest, { detail: error })}</Text>
          <Button variant="outline" icon="refresh" onPress={() => loadProjects()}>
            {t.reload}
          </Button>
        </Stack>
      </Callout>
    )
  if (list === null) return <Skeleton shape="text" lines={4} label="Agent Queue" />
  if (list.length === 0) return <EmptyState icon="layers" title={t.notConnected} description={t.notConnectedHint} />
  if (!state || !form) return <Skeleton shape="text" lines={6} label="Agent Queue" />
  if (state.status === 'none' || state.status === 'invalid' || read(editing)) return <Form t={t} state={state} form={form} />
  return <Connected t={t} state={state} />
}

/** The warnings about the MCP server: none while it works and no project got the rule as a file. */
function McpWarnings({ status, t }: { status: McpStatus | null; t: Texts }) {
  if (status === null || typeof status !== 'object') return null
  const failed = status.server?.state === 'failed'
  const fallbacks = Array.isArray(status.fallbacks) ? status.fallbacks : []
  if (!failed && fallbacks.length === 0) return null
  return (
    <Stack gap="sm">
      {failed ? (
        <Callout tone="warning" icon="warning" title={t.serverFailed}>
          <Text>{status.server.reason ?? ''}</Text>
          <Text muted>{t.serverFailedHint}</Text>
        </Callout>
      ) : null}
      {fallbacks.map((fallback) => (
        <Callout tone="warning" icon="file-text" title={`${t.ruleAsFile}: ${fallback.name}`}>
          <Text>{`${fallback.kind === 'server' ? t.becauseServer : t.becauseConnect}${fallback.detail ? `: ${fallback.detail}` : ''}`}</Text>
          <Text muted>
            {fallback.error
              ? `${t.notWritten} ${fallback.error}`
              : fallback.files.length > 0
                ? `${t.filesWritten} ${fallback.files.join(', ')}`
                : t.filesSame}
          </Text>
          <Text muted size="xs">
            {fallback.project}
          </Text>
        </Callout>
      ))}
    </Stack>
  )
}

export default function Panel() {
  const now = read(language)
  if (now === null) return <Skeleton shape="text" lines={2} label="Agent Queue" />
  const t = texts(now)
  const list = read(projects)
  const id = read(picked)
  return (
    <Stack gap="md">
      <Row gap="sm" align="center" justify="between">
        <Heading level={2}>Agent Queue</Heading>
        {list && list.length > 0 ? (
          <Row gap="xs" align="center">
            <Select
              label={t.project}
              labelHidden
              value={id ?? undefined}
              options={list.map((p) => ({ value: p.id, label: p.name }))}
              onChange={(v) => {
                set(picked, v)
                void loadProject(v)
              }}
            />
            <IconButton icon="refresh" label={t.reload} tooltip={t.reload} variant="ghost" size="sm" onPress={() => loadProjects()} />
          </Row>
        ) : null}
      </Row>
      <McpWarnings status={read(mcp)} t={t} />
      <Body t={t} />
    </Stack>
  )
}
