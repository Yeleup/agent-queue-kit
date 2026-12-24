#!/bin/sh
# Waits until the trial has cut the connection: it sees .trial/paused, cuts, and leaves .trial/resume.
mkdir -p .trial
: > .trial/paused
i=0
while [ ! -e .trial/resume ]; do
  i=$((i + 1))
  [ "$i" -lt 100 ] || { echo "the trial did not answer" >&2; exit 1; }
  sleep 1
done
echo "go on with the next step"
