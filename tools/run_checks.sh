#!/usr/bin/env bash
# Run every automatic check. Use before each commit.
#   GODOT=/path/to/godot tools/run_checks.sh
# Fails if the smoke test fails OR if any "SCRIPT ERROR" is printed while
# booting the real game (Godot keeps running after script errors, so we grep).
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LOG="$(mktemp)"

echo "== Looking for leftover merge-conflict markers"
# A conflict left in project.godot makes Godot list the folder as "Missing Project".
if git grep --untracked -nE '^(<<<<<<<|>>>>>>>)( |$)|^=======$' -- project.godot '*.gd' '*.tscn' '*.tres' '*.cfg' '*.gdshader' '*.import' 2>/dev/null; then
	echo "FAILED: merge-conflict markers in the files above (fix them before opening Godot)"
	exit 1
fi

echo "== Importing assets"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

echo "== Booting the real game for ~5 seconds"
"$GODOT" --headless --path . res://scenes/main/main.tscn --quit-after 300 >"$LOG" 2>&1 || true
if grep -E "SCRIPT ERROR|Parse Error|Compile Error" "$LOG"; then
	echo "FAILED: errors while running the game (full log: $LOG)"
	exit 1
fi

echo "== Smoke test"
"$GODOT" --headless --path . -s res://tests/smoke_test.gd 2>&1 | tee "$LOG"
if grep -E "SCRIPT ERROR|Parse Error|Compile Error" "$LOG"; then
	echo "FAILED: script errors during smoke test"
	exit 1
fi
grep -q "ALL SMOKE TESTS PASSED" "$LOG"
echo "== All checks passed"
