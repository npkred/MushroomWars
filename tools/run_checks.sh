#!/usr/bin/env bash
# Run every automatic check. Use before each commit.
#   GODOT=/path/to/godot tools/run_checks.sh
# Fails if the smoke test fails OR if any "SCRIPT ERROR" is printed while
# booting the real game (Godot keeps running after script errors, so we grep).
#
# User data (v0.10): the checks write saves, settings and records into user://. By
# default they get a private, throw-away user folder, so two checkouts can run their
# checks at the same time and your real saves are never touched. Set XDG_DATA_HOME
# yourself to pick the folder: it is then used as it is and never deleted.
#   XDG_DATA_HOME=/some/folder GODOT=... tools/run_checks.sh
# Linux only: that is the variable Godot reads there. On macOS and Windows the checks
# still use the normal user folder (run them alone); see docs/SAVE_SYSTEM.md.
# SMOKE_ONLY=<part of a section file name> is passed on to the smoke test.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LOG="$(mktemp)"
PRIVATE_DIR=""

cleanup() {
	local status=$?
	# The private user folder always goes; the log stays when something failed.
	if [ -n "$PRIVATE_DIR" ]; then
		rm -rf "$PRIVATE_DIR"
	fi
	if [ "$status" -eq 0 ]; then
		rm -f "$LOG"
	fi
}
trap cleanup EXIT

if [ -n "${XDG_DATA_HOME:-}" ]; then
	echo "== User data: XDG_DATA_HOME=$XDG_DATA_HOME (yours: kept afterwards)"
elif [ "$(uname -s)" = "Linux" ]; then
	PRIVATE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/shroomfeud-checks.XXXXXX")"
	export XDG_DATA_HOME="$PRIVATE_DIR"
	echo "== User data: a private folder for this run ($PRIVATE_DIR, removed afterwards)"
else
	echo "== User data: the normal user folder (no private folder on $(uname -s): run the checks alone)"
fi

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
if [ -n "$PRIVATE_DIR" ] && [ ! -d "$PRIVATE_DIR/ShroomFeud" ]; then
	echo "WARNING: the game did not use the private user folder: these checks share the normal one (run them alone)"
fi

echo "== Smoke test"
"$GODOT" --headless --path . -s res://tests/smoke_test.gd 2>&1 | tee "$LOG" || true
if grep -E "SCRIPT ERROR|Parse Error|Compile Error" "$LOG"; then
	echo "FAILED: script errors during smoke test (full log: $LOG)"
	exit 1
fi
if ! grep -q "ALL SMOKE TESTS PASSED" "$LOG"; then
	echo "FAILED: the smoke test did not pass (full log: $LOG)"
	exit 1
fi
echo "== All checks passed"
