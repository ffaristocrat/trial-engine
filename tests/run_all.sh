#!/bin/sh
# Runs every test, and fails if one fails, breaks off with a script error, or never reports.
# The mouse test opens a window; leave the mouse alone while it runs, or skip it with --no-window.
cd "$(dirname "$0")/.." || exit 1
bad=0
run() {
	name=$1
	shift
	out=$("$@" 2>&1)
	code=$?
	line=$(printf '%s\n' "$out" | grep -E 'passed|^OK|all passed' | tail -1)
	if [ $code -ne 0 ] || [ -z "$line" ] || printf '%s\n' "$out" | grep -q 'SCRIPT ERROR'; then
		bad=1
		echo "FAILED  $name"
		printf '%s\n' "$out" | grep -E -A3 'FAILED|SCRIPT ERROR|^ERROR' | head -30
	else
		echo "ok      $name: $line"
	fi
}
for test in engine school trial minigame release debug feel_tests; do
	run $test godot --headless --path . --fixed-fps 60 -s tests/${test}_check.gd
done
run editor godot --headless --path . -s tests/editor_check.gd
run names python3 tests/check_names_test.py
[ "$1" = "--no-window" ] || run mouse godot --path . -s tests/mouse_check.gd
exit $bad
