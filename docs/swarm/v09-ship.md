# v0.9 SHIP: demo, playtests, release, store page, trailer pipeline

Stream notes for the lead (see `BRIEF_v09.md` > SHIP).

## What was built
| Part | Files |
|--|--|
| Demo gate + "Thanks for playing" screen | `scenes/ship/demo_gate.gd` (`Main/Demo`, `class_name DemoGate`), `scenes/ship/demo_end_screen.gd` (`DemoEndScreen`) |
| Playtest log + F8 feedback box | `scripts/autoload/playtest.gd` (`Playtest`), `scenes/ship/feedback_box.gd` |
| Playtest report | `tools/playtest_report.py` |
| Export presets + build script | `export_presets.cfg`, `tools/export_builds.sh` |
| Trailer pipeline | `tests/shots/v09_trailer.gd`, `tools/make_trailer.sh`, `tools/trailer_cut.py` |
| Store screenshots | `tests/shots/v09_store_shots.gd` -> `marketing/screenshots/` |
| Ship shots (demo screen, F8 box, 1080p + Deck) | `tests/shots/v09_ship.gd` |
| Store kit | `marketing/STORE_PAGE.md`, `PRESS_KIT.md`, `LAUNCH_PLAN.md`, `marketing/.gdignore` |
| Docs | `docs/BUILD_AND_EXPORT.md` (rewritten), this file |
| Tests | `tests/sections/90_ship.gd` |
| Markers | `data/game_config.gd` `[SHIP]`, `scripts/autoload/events.gd` `[SHIP]` (game_state `[SHIP]` unused) |
| `.gitignore` | appended: trailer footage/cuts, `*.avi`, `/override.cfg` |

**Price recommendation: US$7.99 with a 20% launch discount** (reasoning in
`marketing/LAUNCH_PLAN.md` section 5).

## Demo gate (`Main/Demo`)
- `is_demo()` = `OS.has_feature("demo")`, or `demo_override` (-1 = ask the build, 0 = no,
  1 = yes; tests/shots). Full game: the node only starts/ends playtest sessions.
- On `day_started(day)` with `day > GameConfig.DEMO_LAST_NIGHT` (3): waits
  `DEMO_END_DELAY_SEC` (2.5 s, `Fx.node_timer`, so the dawn autosave, banners and night
  report run first), then `end_demo()`: a `CanvasLayer` "DemoEndLayer" (layer **8**,
  `PROCESS_MODE_ALWAYS`) added to Main as its last child, the tree pauses, the screen
  shows, `Events.demo_ended(nights)` fires. Idempotent.
- **Resume**: loading a demo save that is already past night 3 (`TimeManager.resuming`)
  shows the screen at once. The save itself is the normal save (same user folder
  `ShroomFeud`), so **the full game continues a demo save** with no conversion.
- The screen: title, "You reached the end of the <GAME_TITLE> demo", 6 stat tiles
  (nights, score, KOs, Town Hall level, villagers, best combo) + medals, 4 "in the full
  game" lines (the first reads `RUN_NIGHTS` softly: fallback 10 if RUN's constant isn't
  there), "your progress is saved" note, buttons **WISHLIST** (only when
  `Platform.has_store_page()`; calls `Platform.open_store_page()` and logs a note),
  **TITLE** (unpause, `TimeManager.stop()`, title scene), **QUIT** (hidden on web).
  Keyboard + gamepad focus (first button grabs focus; `ui_*` actions pass), all other
  keys/buttons are swallowed (no pause/town/shop under it); F8 and F11 still work.
- The demo ends before the first blood moon (night 5): MEGA BLUE stays a full-game
  surprise. Change `DEMO_LAST_NIGHT` if Next Fest players should see him.

## Playtest log (`Playtest` autoload)
- `enabled = should_enable()`: debug builds or feature `playtest`, and never in scripted
  (`-s`) runs. Tests turn it on by hand and point `log_dir` at their own folder.
- `Main/Demo._ready()` calls `Playtest.begin_session()`; `_exit_tree()` calls
  `end_session(reason)` ("left_world", upgraded to "game_over"/"demo_end"); the window
  close request ends with "closed_window"; app exit "quit". One file per session:
  `user://playtest/run_<date>-<rand>.json`, rewritten every `PLAYTEST_AUTOSAVE_SEC` (30 s
  of unpaused play), at every phase change and at the end (a crash keeps the last write).
- Per session: build (debug/demo/playtest/os/locale/window/steam), anonymous tester id
  (`tester_id.txt`: random, no names or hardware ids), new/continue, start day/phase,
  `GameState.session_mode`, difficulty (+name), grudge (soft-read: `grudge_level` or
  `grudge` on GameState, 0 if neither), phases, purchases (kind, id, level, coins/wood
  spent in the same frame, phase), deaths (phase, cause, position), waves, F8 feedback,
  game over, demo end, menu counts/time by kind, totals, end block (reason, day, phase,
  time left, position, interior, coins, wood, village level, score, level), a timeline of
  notes (max `PLAYTEST_MAX_TIMELINE`).
- Per day/night: coins/wood earned + spent, purchases, damage taken, your KOs, enemy KOs
  by kind (`raider_<kind>`, `minion`, `neighbor`, `mega_blue`, `goblin`), Town Hall damage
  / lowest / HP at dawn, buildings wrecked, waves started/cleared, stars (from the night
  report), menu time, `progress_made` counters.
- Death cause (`guess_cause()`): a blue explosion within its radius in the last
  `PLAYTEST_BLAST_MEMORY_SEC` -> `spore_bomb` (if his last tactic was the bomb) or
  `explosion`; else the nearest `enemy` within `PLAYTEST_CAUSE_RADIUS` (`describe_enemy`).
- **F8** (raw key, no input action; works paused): the feedback box (CanvasLayer 30,
  pauses the tree and restores the old pause state): fun 1-5 ("Boring".."Great!") + a
  note. Ctrl+Enter sends, Esc/B cancels, empty note without a score is refused. Saved as
  `feedback_<date>-<rand>.json` with context (screen, day, phase, time left, coins, Town
  Hall level, position) and appended to the session.
- Signals listened to: `game_loaded`, `day_started`, `night_started`, `coins_changed`,
  `wood_changed`, `upgrade_purchased`, `weapon_purchased`, `building_built`,
  `building_upgraded`, `village_level_changed`, `player_hurt`, `player_knocked_out`,
  `enemy_knocked_out`, `house_health_changed`, `house_destroyed`, `building_wrecked`,
  `wave_started`, `wave_cleared`, `all_waves_cleared`, `night_report_ready`,
  `progress_made`, `menu_visibility_changed`, `open_*_requested`, `game_over`,
  `medal_unlocked`, `level_up`, `perk_chosen`, `boss_spawned`, `boss_defeated`,
  `explosion`, `neighbor_tactic`, `session_mode_changed`, `local_player_joined/left`,
  `demo_ended`. No gameplay script calls Playtest.
- `tools/playtest_report.py [folders/files] [-o report.md] [--json summary.json]`: no
  args = this computer's folder (from `project.godot` `custom_user_dir_name`).

## Exports
- `export_presets.cfg`: Windows, Linux, macOS, Web; `* Demo` (feature `demo`) for all four;
  Windows/Linux `* Playtest` (feature `playtest`). Details in `docs/BUILD_AND_EXPORT.md`.
- `tools/export_builds.sh` exports into `builds/` (names from `GAME_TITLE`), `ZIP=1`,
  `DEBUG=1`, `INSTALL_TEMPLATES=1` (downloads the 4.7.2 templates).
- **Real exports done here** (4.7.2 templates, in a scratch copy of the project):
  Linux 109 MB, Linux Demo 109 MB (boots headless without errors), Web Demo 77 MB (+ zip
  for itch.io), Linux Playtest, Windows 143 MB (with a temporary icon.ico standing in for
  ID's), macOS universal 96 MB zip (with the ETC2/ASTC setting below). The worktree itself
  can't export Windows (no `icon.ico` yet) or macOS (setting missing) until the merge.

## Trailer, clips, GIFs, screenshots
- `tools/make_trailer.sh`: temporary `override.cfg` (1920x1080 window; the project's
  1280x720 `window_*_override` would win otherwise; removed by a trap, git-ignored),
  Movie Maker at a fixed 30 fps (`--write-movie`, MJPEG AVI + PCM audio), xvfb when there
  is no display, opengl3. Then `tools/trailer_cut.py` (`--cut-only` re-cuts).
- `v09_trailer.gd` grows a late-game village (Town Hall 5, every gun, 11 buildings, day
  jobs), mutes the Music bus (the cut lays the soundtrack), pins randomness, hides the
  HUD/arcade panels per beat, the `MetaOverlay` and `Tutorial` layers always; writes
  `marks.json` (beat -> movie frames, title strings from GameConfig) and a PNG per beat.
  It backs up and restores the real save. Beats: title_card (logo + tagline drawn by the
  game's `TitleLogo`), day_village, day_farm, day_build, day_shop, dusk, night_minigun,
  night_rocket, duel_bomb, ko_launch, raid, mega_blue, victory, end_card ("WISHLIST NOW").
- `trailer_cut.py` tables: `TRAILER` (order/in/length/caption; cold open on the rocket
  with no music, then the logo with the music), `TRAILER_MUSIC` (day -> siege -> boss ->
  menu loops from `assets/audio/music/`), `CLIPS` (3 vertical 1080x1920 clips: blurred
  background, 1200x1080 crop, red/blue title words, caption, "Wishlist now on Steam"),
  `GIFS` (616 px store GIFs). Captions: LilitaOne via ffmpeg drawtext. Audio: game SFX
  + music, loudnorm -14 LUFS.
- `v09_store_shots.gd` (extends the trailer script): 10 curated 1920x1080 PNGs, grabbed on
  signals (the explosion, the knock-out, the bomb throw, the slam wind-up).
- Draft outputs from this worktree (old faces, pre-merge) are NOT committed: see the
  final report for where they are. **Re-record after the merge** (ID's faces/logo, RUN's
  victory): `GODOT=<godot> tools/make_trailer.sh`, then the store shots.

## Numbers (`GameConfig`, `[SHIP]` marker)
`DEMO_LAST_NIGHT 3`, `DEMO_END_DELAY_SEC 2.5`, `PLAYTEST_DIR "user://playtest"`,
`PLAYTEST_LOG_VERSION 1`, `PLAYTEST_AUTOSAVE_SEC 30`, `PLAYTEST_MAX_TIMELINE 600`,
`PLAYTEST_CAUSE_RADIUS 360`, `PLAYTEST_BLAST_MEMORY_SEC 0.6`.

## New signal (`Events`, `[SHIP]` marker) - ARCHITECTURE table row
| Signal | Emitted by | Listened by |
|--|--|--|
| `demo_ended(nights: int)` | `Main/Demo` (`DemoGate.end_demo()`) when a demo build shows its end screen | `Playtest` |

No new settings, save fields, input actions or autoloads (`Playtest` was registered by
the groundwork). Canvas layers: **8** demo end screen, **30** F8 feedback box (above the
door fade): add them to the CLAUDE.md canvas-layer line.

## Merge notes for the lead
1. **`project.godot`**: add `textures/vram_compression/import_etc2_astc=true` under
   `[rendering]` (macOS universal/arm64 exports refuse to run without it; I may not edit
   project.godot). Then re-import once.
2. **ID's `assets/branding/icon.ico`** is referenced by the Windows presets
   (`application/icon`, `console_wrapper_icon`): without it the Windows exports fail with
   "Invalid icon path".
3. **RUN**: optional hook `Main/Run.trailer_victory()` (async; shows the "HE MOVED OUT!"
   victory as if the run was won) is used by the trailer's victory beat when present;
   otherwise the beat is the MEGA BLUE knock-out. The demo screen reads `RUN_NIGHTS`
   softly; Playtest reads the grudge softly (`grudge_level` / `grudge`). If RUN's title
   screen has a demo ribbon, it and this screen agree on "the demo" wording.
4. **ONB**: the trailer/store shots hide the `Tutorial` and `MetaOverlay` layers and set
   `HUD.visible`. If the HUD reveal hides chips in a fresh game, make sure a world set up
   like `v09_trailer.gd` (day 4, everything bought) shows the whole HUD in the "full"
   beats (dusk, night wave, MEGA BLUE) before re-recording, or call its "reveal all".
5. **PAD**: the demo end screen uses `BouncyButton`s with focus neighbors; PAD's focus
   style/prompts apply if they are theme- or class-based. F8 stays a raw key (exclude it
   from rebinding).
6. `marketing/.gdignore` is created by both ID and SHIP (empty; keep one).
7. New tools not in the ownership table: `tools/export_builds.sh`, `tools/trailer_cut.py`.
8. Docs for the lead: CHANGELOG/DEVLOG lines (demo build, playtest kit, export presets,
   store kit, trailer pipeline), README "Building" pointer to `docs/BUILD_AND_EXPORT.md`,
   CLAUDE.md gotchas: "`Main/Demo` owns the playtest session: begin in `_ready`, end in
   `_exit_tree`"; "F8 = playtest feedback (debug / `playtest` builds)"; "`override.cfg` is
   only ever the trailer's temporary file".
9. After the merge: `GODOT=<godot> tools/make_trailer.sh` (needs ffmpeg; 13-28 min to
   record here under xvfb, ~1.1 GB raw AVI, then a few minutes to cut), the store shots, `tools/export_builds.sh` with `ZIP=1`, and play the Web Demo
   in a browser once.

## What's left for the user (also in `marketing/LAUNCH_PLAN.md` section 0)
Trademark search + final name; Steamworks account, US$100 fee, app id
(`GameConfig.STEAM_APP_ID`) and `STORE_URL`; content survey; real playtesters (send them
`* Playtest` builds, collect the `playtest` folders); posting the clips; Apple Developer
account only for notarized macOS builds outside Steam; release date.

## Gotchas
- The demo end screen swallows input: never open other menus from code while it's up.
- `Playtest.begin_session()` consumes a pending "continue" flag even when disabled, so a
  later enabled session doesn't inherit a stale one.
- Movie Maker records the window size, not `root.size`: that's what the temporary
  `override.cfg` is for. `--fixed-fps 30` makes recording smooth on any machine.
- Shots/trailer runs share `user://` like every scripted run: run them alone (or with
  their own `XDG_DATA_HOME` on Linux).
