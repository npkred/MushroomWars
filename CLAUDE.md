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
6. World is `GameConfig.WORLD_RECT` (x -1440..1920, y 0..1080); the sketch part is x 0..1920. Every world sprite is anchored at its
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
- v0.4.0: world extended west (homestead), 4 buyable fields, watering feedback + hold E,
  trees/wood, village build lots, helpers (farmhand/woodcutter/guard) and the neighbor's
  minions. Save format v4.
- v0.5.0: look and feel. Sky/ground/grass shaders, night lights, particles, sounds + music
  (`Audio`), new HUD/theme/fonts/title, dodge roll, wind-ups, crits, knockback, combos,
  golden flowers, daily goals + night stars + blood moon (`Progress`). Save format v5.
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
- `TimeManager.begin()` DOES re-emit day_started/night_started (new game and load), with
  `TimeManager.resuming == true` meanwhile. Dawn-only effects (autosave, house repair,
  wake-up heal, new goals, night report, banners, stinger) must check `resuming`.
- Commit the `*.gd.uid` and `*.import` files Godot creates (they keep references stable);
  never commit `.godot/`.
- Interiors are rooms in the SAME world at x 2400/3800/5200 (decision 0007), not separate
  scenes. Doors emit `Events.travel_requested`; Main fades and calls `player.enter_area()`,
  which sets camera limits + walk rect. Exits drop you at `Overworld/Markers/*`.
- Attacks are queued by input and performed in `_physics_process`; hit rules live only in
  `Combat.try_hit()` (night only, `enemy`/`blue_house` groups).
- Weapon/furniture/interior art is placeholder from `tools/make_placeholder_art.py`
  (2x, shown at scale 0.5). Rerunning it overwrites those PNGs.
- `Tree*` and `VillageSite*` node names are save keys (tree_<name>, GameState.village):
  never rename them. Extra fields use `unlock_level` + `save_id` farm_plot_2..5.
- Shapes defined as sub_resources in a .tscn are shared by all instances; set
  `resource_local_to_scene = true` if a script changes them (BuildSite footprint).
- Farm/chop actions make the player busy (`is_busy()`); attacks wait for it to end.
- Helpers are spawned at runtime (BuildSite / BlueCamp), not saved; they come back from
  `GameState.village` and `GameState.get_neighbor_helper_count()`.
- Scripts run with `-s` (tests) compile before autoloads exist: no `Player`/`House`/etc.
  type hints in `tests/`. Don't `preload()` `UpgradeData` `.tres` in consts (decision 0003).
- `Fx` is autoload-free on purpose (tests set `Fx.hit_stop_enabled = false`). Tests also pin
  randomness: `GameState.crit_chance_override`, `golden_chance_override`, `Progress.paused`.
- `Audio` turns itself off when headless (the dummy driver leaks a playback at exit).
  Play sounds from `audio.gd` reacting to `Events`, not from gameplay scripts.
- Hit flashes use `self_modulate`; `modulate` is for states (destroyed, wind-up glow).
  `Fx.pop()` keeps the base scale in meta `base_scale`.
- Max 16 PointLight2D can touch one canvas item (Compatibility renderer): keep lights few.
- World text is drawn at 2x font size + scale 0.5 so it's crisp under the 2x camera.
- Sounds come from `tools/make_sounds.py` (numpy + scipy); new art PNGs from
  `make_placeholder_art.py` (it only appends new files; old ones stay byte-identical).
