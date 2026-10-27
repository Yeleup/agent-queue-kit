#!/usr/bin/env bash
# The full test command of the kit's own agent queue (tests.full of .agent-queue/config.json): tests/run.sh with its
# result recorded by reference/test-result.sh (format 3, docs/test-result.md), since the queue merges a commit only with
# a full green run of it.
#
#   tests/full.sh              every check, recorded as a full run
#   tests/full.sh <word>...    only the scripts whose names contain a word (as tests/run.sh), recorded as filtered
#
# The result goes to <cache_dir>/test-results of the project of this checkout (bin/agent-queue config;
# AGENT_QUEUE_CACHE_DIR moves it). TEST_RESULT_DIR names another directory, an empty one records nothing; so does a
# checkout without the queue's config.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
# The caller's recorder settings are not this run's (TEST_RESULT_DIR aside): the record below has the kit's own, and
# tests/run.sh clears them for the checks.
unset TEST_RESULT_ARGS TEST_RESULT_FULL_ARGS TEST_RESULT_STEPS TEST_RESULT_JS_GLOB
if [ -z "${TEST_RESULT_DIR+set}" ]; then
    TEST_RESULT_DIR="$(bash bin/agent-queue config test_results_dir 2>/dev/null)" || TEST_RESULT_DIR=""
fi
[ -n "$TEST_RESULT_DIR" ] || exec bash tests/run.sh "$@"
run="$(mktemp -u -t kit-test-run.XXXXXXXX)"
status=0
bash reference/test-result.sh start "$run" "$TEST_RESULT_DIR"
bash reference/test-result.sh step "$run" kit bash tests/run.sh "$@" || status=$?
# Only finish reads these: in the environment of the step they would reach the checks, which run the recorder themselves.
TEST_RESULT_STEPS=kit TEST_RESULT_FULL_ARGS="" TEST_RESULT_ARGS="$*" bash reference/test-result.sh finish "$run" "$status"
exit "$status"
