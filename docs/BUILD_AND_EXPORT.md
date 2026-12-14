# Building and exporting

## Play in the editor
Open `project.godot` in Godot 4.7 (4.7.2 or newer) and press F5.
Older editors (4.5, 4.6) will warn that the project was made with a newer version: don't open it with them.

## Export presets (`export_presets.cfg`, committed)
| Preset | Platform | Custom feature | Output (`tools/export_builds.sh`) |
|--|--|--|--|
| Windows | Windows Desktop, x86_64, pck embedded, icon `assets/branding/icon.ico` | - | `builds/windows/<Name>.exe` |
| Linux | Linux, x86_64, pck embedded | - | `builds/linux/<Name>.x86_64` |
| macOS | macOS, universal (Intel + Apple Silicon), ad-hoc signed | - | `builds/macos/<Name>.zip` (`.app` inside) |
| Web | Web (no threads: runs on itch.io without special headers) | - | `builds/web/index.html` (+ .pck/.wasm/.js) |
| Windows / Linux / macOS / Web **Demo** | same | `demo` | `builds/demo-<platform>/<Name>Demo...` |
| Windows / Linux **Playtest** | same | `playtest` | `builds/playtest-<platform>/<Name>Playtest...` |

`<Name>` = `GameConfig.GAME_TITLE` without spaces (e.g. `ShroomFeud`); the window title
and the macOS app name come from `project.godot` `config/name`. Every preset exports all
resources except `tests/`, `builds/` and `marketing/`, and compiles scripts to binary
tokens. The macOS bundle id is a placeholder (`com.example.mushroomgame`): set your own
reverse-domain id before shipping (Steam doesn't care, Apple notarization does).

- **Demo** (`OS.has_feature("demo")`): the game ends at the dawn after night
  `GameConfig.DEMO_LAST_NIGHT` (3) with a "Thanks for playing" screen (stats, WISHLIST if
  `GameConfig.STORE_URL` is set, title, quit). The save is the normal one in the same
  user folder (`ShroomFeud`), so the full game continues a demo save. Code:
  `scenes/ship/demo_gate.gd` (`Main/Demo`), `demo_end_screen.gd`.
- **Playtest** (`OS.has_feature("playtest")`, also every debug build): the `Playtest`
  autoload writes a JSON log per session and F8 opens the feedback box. See
  [Playtests](#playtests) below. Release builds of the full game and the demo log nothing.

## Make the builds
1. **Export templates** of the same version as the editor (4.7.2.stable, ~1.3 GB once):
   Editor > Manage Export Templates > Download and Install, or
   `INSTALL_TEMPLATES=1 GODOT=<godot> tools/export_builds.sh` (downloads the official
   `.tpz` from GitHub into the editor's data folder).
2. All presets:
   ```
   GODOT=/path/to/godot tools/export_builds.sh             # every preset
   GODOT=... tools/export_builds.sh Linux "Web Demo"         # some
   ZIP=1 GODOT=... tools/export_builds.sh                    # + builds/<Name>-<version>-<dir>.zip
   DEBUG=1 GODOT=... tools/export_builds.sh "Linux Playtest" # debug templates (F9 skip etc.)
   ```
   Or in the editor: Project > Export..., pick the preset, Export Project (untick
   "Export With Debug" for release builds).
3. `builds/` is git-ignored (and has a `.gdignore`, so Godot never imports a web build).

Measured with 4.7.2 (v0.9): Linux ~109 MB, Windows ~143 MB (pck embedded), macOS
universal zip ~96 MB, Web ~77 MB (pck ~40 MB). Each export takes seconds after the import.

### Platform notes
- **Windows**: the icon (`assets/branding/icon.ico`, 16..256 px, made by ID's tools) is
  written into the .exe by Godot itself (`application/modify_resources`; no rcedit
  needed). Unsigned .exe files trigger SmartScreen on direct downloads; Steam builds are
  fine. Code signing (an OV/EV certificate) is optional: `codesign/*` options.
- **macOS**: universal and arm64 builds need ETC2/ASTC textures, so `project.godot` needs
  `[rendering] textures/vram_compression/import_etc2_astc=true` (lead adds it at the
  v0.9 merge; without it the macOS presets fail with "Cannot export for universal or
  arm64 if ETC2 ASTC texture format is disabled"). Ad-hoc signing is enough for Steam
  (Steam downloads aren't quarantined). For itch.io/direct downloads: sign with a
  Developer ID and notarize (`codesign/*`, `notarization/*`, Apple Developer account),
  or players must right-click > Open the first time.
- **Linux**: one x86_64 binary with the pck inside; also what Steam Deck/Proton-free
  SteamOS runs. Mark it executable after unzipping (`chmod +x`).
- **Web**: no-threads build (works without COOP/COEP headers, i.e. on itch.io). Desktop
  texture formats only (phones are not a target). Audio starts after the first click
  (browser rule). Saves live in the browser's IndexedDB.

### itch.io (web demo + downloads)
1. `ZIP=1 GODOT=... tools/export_builds.sh "Web Demo" "Windows Demo" "Linux Demo" "macOS Demo"`
2. New project on itch.io: Kind of project **HTML**, upload
   `builds/<Name>Demo-<version>-demo-web.zip`, tick "This file will be played in the
   browser", viewport **1280x720** (or 1920x1080), tick **Fullscreen button**, *don't*
   tick SharedArrayBuffer support (not needed: no threads).
3. Upload the desktop demo zips as downloads (mark the platforms).
4. Cover image: `marketing/itch/` (ID's store art). Butler (`butler push`) automates
   later uploads: `butler push builds/demo-web <user>/<game>:web-demo`.

### Steam
Upload the Windows/Linux/macOS folders as depots with SteamPipe; the demo presets go to
the demo app id. GodotSteam, achievements, cloud paths and the Deck checklist:
`docs/STEAM.md` (PAD). The store page kit and the launch checklist: `marketing/`.

## Before every release
- [ ] `tools/run_checks.sh` passes
- [ ] Bump `application/config/version` in Project Settings (shown on the title screen,
      in playtest logs and in the zip names)
- [ ] Add a section to `CHANGELOG.md`
- [ ] Save format changed? Bump `GameConfig.SAVE_VERSION` + migration
- [ ] Play one full day + night by hand, in the **exported** build (release templates)
- [ ] Demo build: play to the dawn after night 3 -> thank-you screen; WISHLIST opens the
      store page once `GameConfig.STORE_URL` is set; the save continues in the full game
- [ ] `GameConfig.STEAM_APP_ID` / `STORE_URL` set for the store build
- [ ] Release builds don't write `playtest/` logs (only debug and `* Playtest` builds do)

## Renaming the game (checklist)
The name is a working title. To change it: `GameConfig.GAME_TITLE`, `GAME_TITLE_TOP`,
`GAME_TITLE_BOTTOM` (logo), `project.godot` `config/name` (window title, macOS app name).
Keep `config/custom_user_dir_name` unless you also migrate saves (`Boot` shows how). The
build file names follow `GAME_TITLE` by themselves; re-render store art and re-record the
trailer; search `marketing/` for the old name.

## Playtests
1. Give testers a `* Playtest` build (or a debug build). The `Playtest` autoload logs each
   session to `<user data>/ShroomFeud/playtest/run_<date>-<id>.json`:
   Windows `%APPDATA%\ShroomFeud\playtest`, Linux `~/.local/share/ShroomFeud/playtest`,
   macOS `~/Library/Application Support/ShroomFeud/playtest`.
   Logged: build, mode (solo/co-op/versus), difficulty, grudge, new/continue, per day and
   night: coins/wood earned and spent, purchases, damage taken, KOs (by enemy kind),
   your knock-outs + their cause, Town Hall damage/lowest/HP at dawn, waves, buildings
   wrecked, stars, menu time; all purchases with cost and phase; wave results; game over;
   where and how the session ended (quit, closed window, back to title, game over, demo
   end). An anonymous random tester id (`tester_id.txt`) tells testers apart; no names.
2. **F8** (any time, also paused) opens the feedback box: a fun score 1-5 + a note,
   saved as `feedback_<date>-<id>.json` next to the logs (with day, phase, screen,
   position) and added to the session log. Ctrl+Enter sends, Esc closes.
3. Collect the `playtest` folders and run
   `python3 tools/playtest_report.py <folders or files...> -o report.md` (no args = this
   computer's folder): overview, where sessions ended, economy per day/night, fights per
   night, what knocked players out, waves, purchases and first-buy timing, menu time,
   every F8 note, a table of sessions.
4. Scripted runs (tests, shots) never log unless a test turns `Playtest.enabled` on.

## Marketing assets
- **Trailer, clips, GIFs**: `tools/make_trailer.sh` records `tests/shots/v09_trailer.gd`
  with Movie Maker (1920x1080, 30 fps, under xvfb on a headless Linux box) into
  `marketing/trailer/raw/`, then `tools/trailer_cut.py` cuts `trailer_draft.mp4`, three
  vertical clips and three store GIFs (edit list, captions and music regions are tables
  at the top of `trailer_cut.py`; `--cut-only` re-cuts without recording). All
  git-ignored. Recording takes 10-25 min (about 4 frames per second on a laptop CPU).
- **Store screenshots**: `xvfb-run -a -s "-screen 0 1920x1080x24" <godot> --rendering-driver opengl3 --fixed-fps 30 --path . -s res://tests/shots/v09_store_shots.gd`
  writes 10 curated 1920x1080 JPGs (quality 95) to `marketing/screenshots/` (drop `xvfb-run ...` on
  a desktop).
- Store copy, press kit, launch plan: `marketing/STORE_PAGE.md`, `PRESS_KIT.md`,
  `LAUNCH_PLAN.md`. Capsules/key art: ID's `tools/render_store_art.py`.
