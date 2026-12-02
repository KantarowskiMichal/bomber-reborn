#!/usr/bin/env bash
# Runs the unit tests headless.
#   ./tests/run_tests.sh           all tests
#   ./tests/run_tests.sh arena     only test files whose name contains "arena"
# Set GODOT=/path/to/godot if the binary isn't called "godot".
set -uo pipefail
cd "$(dirname "$0")/.."

output=$("${GODOT:-godot}" --headless --path . res://tests/test_runner.tscn -- "$@" 2>&1)
status=$?
echo "$output" | grep -v "^Godot Engine"

# A runtime error inside a test aborts that test function without failing an
# assertion, so treat any script error as a failure too.
if grep -q "SCRIPT ERROR" <<<"$output"; then
	echo "Script errors were reported - see above."
	exit 1
fi
exit $status
