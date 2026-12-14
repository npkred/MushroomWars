#!/usr/bin/env bash
# Record the trailer footage with Godot's Movie Maker and cut it (v0.9 SHIP).
#
#   tools/make_trailer.sh                # record (10-25 min) + cut everything
#   tools/make_trailer.sh --cut-only     # re-cut the last recording (edit tools/trailer_cut.py)
#   tools/make_trailer.sh --record-only  # just record marketing/trailer/raw/raw.avi + marks.json
#   tools/make_trailer.sh --fast         # cut with a quick low-quality encode (preview)
#   GODOT=/path/to/godot tools/make_trailer.sh
#
# Output: marketing/trailer/ trailer_draft.mp4, clip_*.mp4 (vertical), gif_*.gif, frames/
# (all git-ignored; the raw .avi is ~1-2 GB). Staging: tests/shots/v09_trailer.gd. Edit:
# tools/trailer_cut.py. Title cards read GameConfig.GAME_TITLE / GAME_TAGLINE.
#
# How: a temporary override.cfg makes the window 1920x1080 (the project's 1280x720 test
# override would otherwise win), Movie Maker writes every frame at a fixed 30 fps (so the
# recording is smooth however slow the machine is), xvfb provides a display on headless
# Linux and opengl3 is the Compatibility renderer. The shoot keeps your real save (it
# backs it up and puts it back) and turns medals/records off like any scripted run.
# Needs: Godot 4.7.2, ffmpeg + ffprobe, python3; on a headless Linux box also xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
GODOT=${GODOT:-godot}
OUT=marketing/trailer
RAW=$OUT/raw
RECORD=1
CUT=1
CUT_ARGS=()
for arg in "$@"; do
	case "$arg" in
		--cut-only) RECORD=0 ;;
		--record-only) CUT=0 ;;
		--fast) CUT_ARGS+=(--fast) ;;
		-h|--help) sed -n '2,20p' "$0"; exit 0 ;;
		*) echo "unknown option: $arg" >&2; exit 2 ;;
	esac
done

for tool in ffmpeg ffprobe python3; do
	command -v "$tool" >/dev/null || { echo "missing: $tool" >&2; exit 1; }
done

if [ "$RECORD" = 1 ]; then
	command -v "$GODOT" >/dev/null || [ -x "$GODOT" ] || { echo "Godot not found (set GODOT=...)" >&2; exit 1; }
	if [ -e override.cfg ]; then
		echo "override.cfg already exists in the project root: move it away first" >&2
		exit 1
	fi
	mkdir -p "$RAW"
	rm -f "$RAW/raw.avi" "$RAW/marks.json" "$RAW"/beat_*.png
	trap 'rm -f "$ROOT/override.cfg"' EXIT
	cat > override.cfg <<'EOF'
; Temporary (tools/make_trailer.sh): record the trailer at 1920x1080. Delete if left over.
[display]
window/size/mode=0
window/size/window_width_override=1920
window/size/window_height_override=1080
[editor]
movie_writer/mjpeg_quality=0.95
EOF
	# Make sure imports are up to date (a fresh checkout has no .godot/ yet).
	"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
	RUNNER=()
	if [ "$(uname -s)" = Linux ] && [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
		command -v xvfb-run >/dev/null || { echo "no display: install xvfb (xvfb-run)" >&2; exit 1; }
		RUNNER=(xvfb-run -a -s "-screen 0 1920x1080x24")
	fi
	echo "Recording (Movie Maker, 30 fps, 1920x1080): this takes a while..."
	start=$(date +%s)
	${RUNNER[@]+"${RUNNER[@]}"} "$GODOT" --rendering-driver opengl3 --fixed-fps 30 \
		--write-movie "$ROOT/$RAW/raw.avi" --path . -s res://tests/shots/v09_trailer.gd -- "$ROOT/$RAW" \
		2>&1 | tee "$RAW/record.log" | grep -E "^beat |^marks|ERROR|never showed" || true
	rm -f override.cfg
	if [ ! -s "$RAW/marks.json" ]; then
		echo "Recording failed: no marks.json (see $RAW/record.log)" >&2
		exit 1
	fi
	if grep -q "SCRIPT ERROR" "$RAW/record.log"; then
		echo "Warning: script errors during the shoot (see $RAW/record.log)" >&2
	fi
	echo "Recorded $(du -h "$RAW/raw.avi" | cut -f1) in $(( $(date +%s) - start )) s"
fi

if [ "$CUT" = 1 ]; then
	python3 tools/trailer_cut.py "$RAW" "$OUT" ${CUT_ARGS[@]+"${CUT_ARGS[@]}"}
fi
