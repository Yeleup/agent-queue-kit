// The worker of the agent-queue-kit plugin (orca-plugin.json `main`), run by Orca as a trusted worker that lives as
// long as the plugin is enabled (it has a status bar item).
//
// In this version it does one thing: the status bar item `kit` shows the kit version («кит 0.1.0»). The manifest's
// entries never change between releases (a changed entry is a new consent for every computer): the worker changes the
// item's text, tone and tooltip with statusBar.update instead. Pressing the item runs the command `kit.open`; the panel
// `kit` asks the worker for the version with plugin.request('kit.version').
import type { OrcaWorkerApi } from 'orca/worker'
import './protocol.ts'
import { readKitVersion, statusText, statusTooltip } from './version.ts'

export default async function activate(orca: OrcaWorkerApi): Promise<void> {
  const version = readKitVersion()
  orca.commands.register('kit.open', () => statusTooltip(version))
  orca.panels.handle('kit.version', () => ({ version }))
  try {
    await orca.host.call('statusBar.update', {
      id: 'kit',
      text: statusText(version),
      tooltip: statusTooltip(version)
    })
  } catch (error) {
    // A host without a status bar (a headless Orca server) refuses it; the worker goes on.
    orca.log(`statusBar.update failed: ${error instanceof Error ? error.message : String(error)}`)
  }
}
