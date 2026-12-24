#!/bin/sh
# The full tests of the trial project: every trial recorded the rule, the answer and the word after the lost connection.
fail=0
for d in trials/*/; do
  [ -d "$d" ] || continue
  for f in rule.txt answer.txt after.txt; do
    [ -s "$d$f" ] || { echo "$d$f: missing or empty" >&2; fail=1; }
  done
  cmp -s "$d"answer.txt "$d"after.txt || { echo "$d: answer.txt and after.txt differ" >&2; fail=1; }
done
[ "$fail" = 0 ] && echo "all trials are whole"
exit "$fail"
