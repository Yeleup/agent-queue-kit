// The panel `kit` of the agent-queue-kit plugin (a components panel). In this version it shows only the kit version,
// asked from the worker; the states of the kit on this computer come with the next versions of the plugin.
import { atom, plugin, read, set, Stack, Heading, Text, Skeleton, type PanelContext } from 'orca'
import './protocol.ts'

type Loaded = { state: 'loading' } | { state: 'ready'; version: string | null } | { state: 'failed'; reason: string }

const loaded = atom<Loaded>({ state: 'loading' })

export function setup(ctx: PanelContext): void {
  plugin
    .request('kit.version', undefined, { signal: ctx.signal })
    .then(({ version }) => set(loaded, { state: 'ready', version }))
    .catch((error: unknown) =>
      set(loaded, { state: 'failed', reason: error instanceof Error ? error.message : String(error) })
    )
}

export default function Panel() {
  const now = read(loaded)
  return (
    <Stack gap="sm">
      <Heading level={2}>agent-queue-kit</Heading>
      {now.state === 'loading' ? <Skeleton shape="text" label="Версия кита" /> : null}
      {now.state === 'ready' ? <Text>{now.version === null ? 'Версия неизвестна' : `Версия ${now.version}`}</Text> : null}
      {now.state === 'failed' ? <Text tone="danger">Версия не прочитана: {now.reason}</Text> : null}
    </Stack>
  )
}
