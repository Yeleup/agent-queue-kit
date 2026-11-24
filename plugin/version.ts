// The version of agent-queue-kit this plugin carries: the semver `version` of the orca-plugin.json beside this folder
// (the plugin's files are the whole kit). bin/release sets it in the release commit; `agent-queue version` prints it too.
import { readFileSync } from 'node:fs'

const MANIFEST = new URL('../orca-plugin.json', import.meta.url)

/** The `version` of the kit's orca-plugin.json, or null when the file cannot be read or has none. */
export function readKitVersion(manifest: URL = MANIFEST): string | null {
  try {
    const parsed: unknown = JSON.parse(readFileSync(manifest, 'utf8'))
    const version =
      typeof parsed === 'object' && parsed !== null && 'version' in parsed ? parsed.version : null
    return typeof version === 'string' && version !== '' ? version : null
  } catch {
    return null
  }
}

/** The text of the status bar item: «кит 1.7.0», or «кит» alone when the version is unknown. */
export function statusText(version: string | null): string {
  return version === null ? 'кит' : `кит ${version}`
}

/** The tooltip of the status bar item. */
export function statusTooltip(version: string | null): string {
  return version === null ? 'agent-queue-kit: версия неизвестна' : `agent-queue-kit ${version}`
}
