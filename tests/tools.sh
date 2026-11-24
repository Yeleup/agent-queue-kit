#!/usr/bin/env bash
# The tools of this machine that the kit's checks (tests/run.sh) need: shellcheck through tests/shellcheck.sh (or docker
# for its image), make and script for tests/test-result-check.sh, systemd-socket-activate for the stand of
# tests/review-app-check.sh, the Orca CLI (ORCA_CLI_COMMAND, otherwise orca-ide; never a bare orca) for
# tests/plugin-check.sh — `orca plugin validate`, `check` and `test` of the kit's plugin, offline, with the Node Orca
# brings — and for tests/release-check.sh (`orca plugin release-entry` and `validate` of the releases it makes),
# systemd-escape, timeout, flock, tar, gh, jq and git for the commands they run; the rest — gh's answers, the Orca app
# and the answers of the other Orca commands, systemctl, notify-send, codex — the checks fake themselves. Prints each
# missing one on a line of its own, all of them at once, and exits 1; prints nothing and exits 0 when every one is
# there. bin/activate and bin/release publish run it in a prepared copy before its check.
#
#   bash tests/tools.sh
set -uo pipefail
missing=0
for tool in bash git gh jq flock tar make script systemd-escape systemd-socket-activate timeout; do
    command -v "$tool" >/dev/null 2>&1 && continue
    printf '%s\n' "$tool"
    missing=1
done
if ! command -v shellcheck >/dev/null 2>&1 && ! command -v docker >/dev/null 2>&1; then
    printf 'shellcheck or docker\n'
    missing=1
fi
orca="${ORCA_CLI_COMMAND:-orca-ide}"
if ! command -v -- "$orca" >/dev/null 2>&1; then
    printf '%s (the Orca CLI: ORCA_CLI_COMMAND, otherwise orca-ide)\n' "$orca"
    missing=1
fi
exit "$missing"
