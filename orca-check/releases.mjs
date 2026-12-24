// The releases of Orca for its checker (README, «Проверка новой Orca»): which version is the newest, and what the trial
// downloads. Orca comes only from the releases of stablyai/orca, its AppImage checked by the sha512 of latest-linux.yml.
// Pure functions: the commands (orca-check/check.mjs, orca-check/probe.mjs) run gh, the tests give the answers themselves.

/** The repository whose releases the checker follows; nothing is ever written there. */
export const ORCA_REPO = 'stablyai/orca'

/** The newest releases, the mobile apps' among them. Not more: each lists some forty files, and fifty releases are four
 *  megabytes — ten seconds and more, while a precheck has a minute for everything. */
export const RELEASES = `repos/${ORCA_REPO}/releases?per_page=20`

/** The files of a release the trial needs, by the processor of this computer. */
export function filesOf(arch) {
  return arch === 'arm64' ? { app: 'orca-linux-arm64.AppImage', sums: 'latest-linux-arm64.yml' } : { app: 'orca-linux.AppImage', sums: 'latest-linux.yml' }
}

const VERSION = /^v?([0-9]+)\.([0-9]+)\.([0-9]+)$/

/** «1.4.321» of «v1.4.321» or «1.4.321»; null for anything else (the tags of the mobile apps, a pre-release suffix). */
export function versionOf(tag) {
  const m = VERSION.exec(tag.trim())
  return m ? `${Number(m[1])}.${Number(m[2])}.${Number(m[3])}` : null
}

/** Negative when a is older than b, positive when newer, by the numbers of the version. */
export function compareVersions(a, b) {
  const x = a.split('.').map(Number)
  const y = b.split('.').map(Number)
  for (let i = 0; i < 3; i++) if ((x[i] ?? 0) !== (y[i] ?? 0)) return (x[i] ?? 0) - (y[i] ?? 0)
  return 0
}

/** The versions of the desktop app that are out, of the releases GitHub lists — no draft, no pre-release, the files the trial needs uploaded —,
 *  newest first. */
export function versionsOf(releases, arch = 'x64') {
  const need = Object.values(filesOf(arch))
  const out = []
  for (const r of releases) {
    const v = versionOf(r.tag_name)
    if (v === null || r.draft === true || r.prerelease === true) continue
    const there = new Set((r.assets ?? []).filter((a) => a.state === undefined || a.state === 'uploaded').map((a) => a.name))
    if (need.every((name) => there.has(name)) && !out.includes(v)) out.push(v)
  }
  return out.sort((a, b) => compareVersions(b, a))
}

/** The sha512 (base64) latest-linux.yml gives for a file; null when it names no such file. */
export function sumOf(yml, file) {
  const lines = yml.split(/\r?\n/)
  for (let i = 0; i < lines.length; i++) {
    const url = /^\s*-\s*url:\s*(\S+)\s*$/.exec(lines[i])
    if (!url || url[1] !== file) continue
    for (let j = i + 1; j < lines.length && !/^\s*-\s/.test(lines[j]) && /^\s/.test(lines[j]); j++) {
      const sum = /^\s+sha512:\s*([A-Za-z0-9+/=]+)\s*$/.exec(lines[j])
      if (sum) return sum[1]
    }
  }
  return null
}
