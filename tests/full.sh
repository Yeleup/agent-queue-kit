#!/usr/bin/env bash
# The full test command of the kit's own agent queue (tests.full of .agent-queue/config.json): two steps, `kit` —
# tests/run.sh, the checks of the bash kit — and `plugin` — tests/plugin.sh, the tests of the kit's Orca plugin with the
# Orca CLI —, their result recorded by reference/test-result.sh (format 3, docs/test-result.md), since the queue merges
# a commit only with a full green run of it. A full run needs both steps: either one failing fails the run (the exit
# code of the first failed step), whether the run is recorded or not.
#
#   tests/full.sh              every check and the plugin's tests, recorded as a full run
#   tests/full.sh <word>...    only the scripts whose names contain a word (as tests/run.sh) and the step plugin when its
#                              name contains one; recorded as filtered
#
# The result goes to <cache_dir>/test-results of the project of this checkout (bin/agent-queue config;
# AGENT_QUEUE_CACHE_DIR moves it). TEST_RESULT_DIR names another directory, an empty one records nothing; so does a
# checkout without the queue's config. tests/run.sh alone (bin/activate runs it in the copy of a version) never needs Orca.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
# The caller's recorder settings are not this run's (TEST_RESULT_DIR aside): the record below has the kit's own, and
# tests/run.sh clears them for the checks.
unset TEST_RESULT_ARGS TEST_RESULT_FULL_ARGS TEST_RESULT_STEPS TEST_RESULT_JS_GLOB
if [ -z "${TEST_RESULT_DIR+set}" ]; then
    TEST_RESULT_DIR="$(bash bin/agent-queue config test_results_dir 2>/dev/null)" || TEST_RESULT_DIR=""
fi
# The step plugin runs in a full run, and in a filtered one when its name contains a word, as tests/run.sh picks scripts.
plugin=yes
if [ "$#" -gt 0 ]; then
    plugin=no
    for word in "$@"; do [[ plugin != *"$word"* ]] || plugin=yes; done
fi
status=0
# failed <code>: keeps the code of the first failed step.
failed() { [ "$status" -ne 0 ] || status="$1"; }
if [ -z "$TEST_RESULT_DIR" ]; then
    bash tests/run.sh "$@" || failed $?
    if [ "$plugin" = yes ]; then bash tests/plugin.sh || failed $?; fi
    exit "$status"
fi
run="$(mktemp -u -t kit-test-run.XXXXXXXX)"
bash reference/test-result.sh start "$run" "$TEST_RESULT_DIR"
bash reference/test-result.sh step "$run" kit bash tests/run.sh "$@" || failed $?
if [ "$plugin" = yes ]; then bash reference/test-result.sh step "$run" plugin bash tests/plugin.sh || failed $?; fi
# Only finish reads these: in the environment of the steps they would reach the checks, which run the recorder themselves.
TEST_RESULT_STEPS="kit plugin" TEST_RESULT_FULL_ARGS="" TEST_RESULT_ARGS="$*" bash reference/test-result.sh finish "$run" "$status"
exit "$status"
