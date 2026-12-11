# Project memory for AI assistants (and humans)

Read this first in every new session. It exists so nothing important is forgotten
between sessions, builds or compiles.

## What this is
"Mushroom Wars", a Godot 4.5 GDScript 2D game. The player (red mushroom) farms flowers
by day, sells them at the shop, buys house/farm/player upgrades, and fights the
evil blue mushroom neighbor at night (defend own house + raid his).
Original concept art: `reference/mushroomgamesketchup.mp4` (1920x1080, 5 frames
showing the overworld and the flower-growing animation).

## Golden rules
1. **Numbers live in `data/game_config.gd`**, upgrade definitions in
   `data/upgrades/*.tres` (also registered in `upgrade_catalog.gd`). Never
   hard-code balance numbers inside scene scripts.
2. **Upgrade -> stat math lives only in `GameState` ("Derived stats" section).**
3. **Cross-scene communication goes through the `Events` autoload** (signal bus).
   New signal? Add it to the table in `docs/ARCHITECTURE.md`.
4. **Anything that must persist** joins the `saveable` group and implements
   `save_id`, `save_data()`, `load_data()`. Format changes need
   `GameConfig.SAVE_VERSION` bumped + a migration in `SaveManager._migrate()`.
5. Scripts sit next to their scene (`scenes/<feature>/<thing>/<thing>.gd`).
   Shared code goes in `scripts/`.
6. World is 1920x1080, origin top-left. Every world sprite is anchored at its
   **bottom-centre** (feet/stem), so y-sorting works. Positions came from
   `reference/sprite_positions.json`.
7. After any change: run the smoke test (`godot --headless --path . -s res://tests/smoke_test.gd`),
   then update `CHANGELOG.md` and add a line to `docs/DEVLOG.md`.
   Big design choice? Add a file in `docs/decisions/`.

## Status (keep this current)
- v0.1.0: playable core loop (farm -> sell -> upgrade -> night fight -> autosave at dawn).
- v0.2.0: per-spot planting + watering, neighbor's own farm (steal at night), solid
  buildings, 2x follow camera, fullscreen. Save format v2.
- v0.3.0: weapons (fists/sword/bow, data in `data/weapons/`), interiors (shop, both houses)
  with doors. Save format v3.
- New art comes from the user's OpenToonz work: follow `docs/OPENTOONZ_PIPELINE.md`
  (raw exports in `art_source/exports/`, game-ready in `assets/`).
- Next up: see `docs/ROADMAP.md`.

## Gotchas
- `docs/`, `reference/`, `tools/` contain a `.gdignore` so Godot does not import them.
- Buildings are solid via FOOTPRINT shapes on layer 4 (characters mask 1+4 = 9).
  Movement is also clamped to `GameConfig.WALK_AREA`.
- Farm plots = soil sprite + 8 `CropSpot`s; plant art comes from
  `crops_{red,blue}_atlas.png` (8 cols x 5 rows of full 198x95 frames). `SPOT_CENTERS`
  exists in BOTH farm_plot.gd and the extraction tool: keep them in sync.
- The game starts fullscreen; while developing, press F11 to get a window.
- `tools/run_checks.sh` is the real gate: it also catches runtime SCRIPT ERRORs the
  smoke test alone would miss.
- `house.gd` is a `@tool` script (so the sprite anchors correctly in the editor);
  gameplay code in it is guarded by `Engine.is_editor_hint()`.
- `TimeManager.begin()` does NOT emit day_started/night_started; those only fire on a real
  phase change. That way, loading a save doesn't repeat the dawn repairs.
- Commit the `*.gd.uid` and `*.import` files Godot creates (they keep references stable);
  never commit `.godot/`.
- Interiors are rooms in the SAME world at x 2400/3800/5200 (decision 0007), not separate
  scenes. Doors emit `Events.travel_requested`; Main fades and calls `player.enter_area()`,
  which sets camera limits + walk rect. Exits drop you at `Overworld/Markers/*`.
- Attacks are queued by input and performed in `_physics_process`; hit rules live only in
  `Combat.try_hit()` (night only, `enemy`/`blue_house` groups).
- Weapon/furniture/interior art is placeholder from `tools/make_placeholder_art.py`
  (2x, shown at scale 0.5). Rerunning it overwrites those PNGs.
- Scripts run with `-s` (tests) compile before autoloads exist: no `Player`/`House`/etc.
  type hints in `tests/`. Don't `preload()` `UpgradeData` `.tres` in consts (decision 0003).
