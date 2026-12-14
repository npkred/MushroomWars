#!/usr/bin/env bash
# Export the game into builds/ (git-ignored) with the presets in export_presets.cfg.
#
#   GODOT=/path/to/godot tools/export_builds.sh                 # every preset
#   GODOT=/path/to/godot tools/export_builds.sh Linux "Web Demo" # just these
#   ZIP=1 GODOT=... tools/export_builds.sh                      # + one zip per build
#   DEBUG=1 GODOT=... tools/export_builds.sh "Linux Playtest"   # debug templates
#   INSTALL_TEMPLATES=1 GODOT=... tools/export_builds.sh         # download them first
#
# File names come from GameConfig.GAME_TITLE (spaces dropped) + the preset, e.g.
# builds/demo-linux/ShroomFeudDemo.x86_64, builds/web/index.html. Presets:
#   Windows, Linux, macOS, Web                 the full game
#   Windows Demo, Linux Demo, macOS Demo, Web Demo   custom feature "demo" (ends after night 3)
#   Windows Playtest, Linux Playtest           custom feature "playtest" (playtest log + F8 box)
# Needs the export templates of the SAME Godot version (4.7.2.stable):
# Editor > Manage Export Templates, or INSTALL_TEMPLATES=1 (downloads ~1.3 GB once).
# See docs/BUILD_AND_EXPORT.md.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"

title="$(sed -n 's/^const GAME_TITLE := "\(.*\)"$/\1/p' data/game_config.gd | head -1)"
name="$(printf '%s' "${title:-Game}" | tr -cd '[:alnum:]')"
version="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot | head -1)"
godot_version="$("$GODOT" --version 2>/dev/null | head -1 | sed -E 's/^([0-9]+\.[0-9]+(\.[0-9]+)?\.[a-z0-9]+).*/\1/')"

# Where Godot looks for templates (the editor's data folder on each OS).
case "$(uname -s)" in
	Darwin) data_dir="$HOME/Library/Application Support/Godot" ;;
	MINGW*|MSYS*|CYGWIN*) data_dir="${APPDATA:-$HOME/AppData/Roaming}/Godot" ;;
	*) data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/godot" ;;
esac
templates="$data_dir/export_templates/$godot_version"
if [[ "${INSTALL_TEMPLATES:-0}" == "1" && ! -f "$templates/version.txt" ]]; then
	tag="${godot_version%.*}-${godot_version##*.}"  # 4.7.2.stable -> 4.7.2-stable
	url="https://github.com/godotengine/godot/releases/download/$tag/Godot_v${tag}_export_templates.tpz"
	echo "== Downloading export templates $tag (~1.3 GB)"
	tmp="$(mktemp -d)"
	curl -fL --retry 3 -o "$tmp/templates.tpz" "$url"
	mkdir -p "$templates"
	unzip -o -j -q -d "$templates" "$tmp/templates.tpz" 'templates/*'
	rm -rf "$tmp"
fi
if [[ ! -f "$templates/version.txt" ]]; then
	echo "No export templates for Godot $godot_version in $templates"
	echo "Install them (Editor > Manage Export Templates) or rerun with INSTALL_TEMPLATES=1."
	exit 1
fi

# Preset names (in file order) when none are given.
presets=("$@")
if [[ ${#presets[@]} -eq 0 ]]; then
	while IFS= read -r line; do
		presets+=("$line")
	done < <(sed -n 's/^name="\(.*\)"$/\1/p' export_presets.cfg)
fi

# builds/ must never be imported by Godot (an exported web build holds PNGs).
mkdir -p builds
touch builds/.gdignore

echo "== Importing assets"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

mode="--export-release"
[[ "${DEBUG:-0}" == "1" ]] && mode="--export-debug"
failed=0
for preset in "${presets[@]}"; do
	# platform + custom features of this preset
	block="$(awk -v n="name=\"$preset\"" '$0==n{f=1} f&&/^\[preset\.[0-9]+\.options\]/{exit} f' export_presets.cfg)"
	platform="$(printf '%s\n' "$block" | sed -n 's/^platform="\(.*\)"$/\1/p')"
	features="$(printf '%s\n' "$block" | sed -n 's/^custom_features="\(.*\)"$/\1/p')"
	if [[ -z "$platform" ]]; then
		echo "!! no preset called \"$preset\" in export_presets.cfg"; failed=1; continue
	fi
	suffix=""; prefix=""
	[[ ",$features," == *",demo,"* ]] && suffix="Demo" && prefix="demo-"
	[[ ",$features," == *",playtest,"* ]] && suffix="Playtest" && prefix="playtest-"
	case "$platform" in
		"Windows Desktop") dir="builds/${prefix}windows"; out="$dir/$name$suffix.exe" ;;
		"Linux") dir="builds/${prefix}linux"; out="$dir/$name$suffix.x86_64" ;;
		"macOS") dir="builds/${prefix}macos"; out="$dir/$name$suffix.zip" ;;
		"Web") dir="builds/${prefix}web"; out="$dir/index.html" ;;
		*) echo "!! unknown platform $platform"; failed=1; continue ;;
	esac
	rm -rf "$dir"
	mkdir -p "$dir"
	echo "== $preset -> $out"
	log="$dir/export.log"
	if "$GODOT" --headless --path . "$mode" "$preset" "$out" >"$log" 2>&1 && [[ -s "$out" ]]; then
		grep -E "^(ERROR|WARNING)" "$log" | sort -u | head -5 || true
		rm -f "$log"
		du -sh "$dir" | sed 's/^/   /'
		if [[ "${ZIP:-0}" == "1" ]]; then
			zip_name="builds/${name}${suffix}-${version}-${dir#builds/}.zip"
			rm -f "$zip_name"
			(cd "$dir" && zip -q -r "../../$zip_name" .)
			echo "   zipped: $zip_name"
		fi
	else
		echo "!! export failed (log: $log)"
		tail -20 "$log"
		failed=1
	fi
done
exit $failed
