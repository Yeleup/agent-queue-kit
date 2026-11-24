#!/usr/bin/env bash
# Runs shellcheck on every script of the kit: the local shellcheck or the koalaman/shellcheck image, as in server-kit.
set -euo pipefail
cd "$(dirname "$0")/.."
shopt -s nullglob
files=(bin/agent-queue bin/activate bin/release lib/*.sh watchdog/*.sh reference/*.sh tests/*.sh)
existing=()
for file in "${files[@]}"; do
    [ ! -f "$file" ] || existing+=("$file")
done
if command -v shellcheck >/dev/null; then
    shellcheck -x -s bash "${existing[@]}"
else
    docker run --rm -v "$PWD:/mnt:ro" -w /mnt koalaman/shellcheck:stable -x -s bash "${existing[@]}"
fi
echo "shellcheck: ок (${#existing[@]} файлов)"
