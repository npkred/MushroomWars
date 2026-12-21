# Project memory for AI assistants (and humans)

Read this first in every new session. It exists so nothing important is forgotten
between sessions, builds or compiles.

## What this is
"Shroom Feud" (working title since v0.9; was "Mushroom Wars"; the name lives in `GameConfig.GAME_TITLE*`), a Godot 4.7
GDScript 2D game (moved up from 4.5 in v0.7.1, decision 0016). The player (red mushroom) farms flowers
by day, sells them at the shop, buys house/farm/player upgrades, and fights the
evil blue mushroom neighbor at night (defend own house + raid his).
Original concept art: `reference/mushroomgamesketchup.mp4` (1920x1080, 5 frames
showing the overworld and the flower-growing animation).

## Golden rules
1. **Numbers live in `data/game_config.gd`**, upgrade definitions in
   `data/upgrades/*.tres` (also registered in `upgrade_catalog.gd`). Never
   hard-code balance numbers inside scene scripts.
2. **Upgrade -> stat math lives only in `GameState` ("Derived stats" section).**
   Perks and timed buffs enter there through `Arcade.modify(base, stat)`.
3. **Cross-scene communication goes through the `Events` autoload** (signal bus).
   New signal? Add it to the table in `docs/ARCHITECTURE.md`.
4. **Anything that must persist** joins the `saveable` group and implements
   `save_id`, `save_data()`, `load_data()`. Format changes need
   `GameConfig.SAVE_VERSION` bumped + a migration in `SaveManager._migrate()`.
5. Scripts sit next to their scene (`scenes/<feature>/<thing>/<thing>.gd`).
   Shared code goes in `scripts/`.
6. World is `GameConfig.WORLD_RECT` (x -1440..1920, y 0..1620); the sketch part is x 0..1920, y 0..1080; below it is the south meadow (v0.11). Every world sprite is anchored at its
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
- v0.6.0: "swarm" build (8 parallel streams, notes in `docs/swarm/`, decision 0013).
  Pre-rendered 3D art with rage-comic troll faces, terrain/sky/grading, `Arcade` (score,
  multiplier, XP, perk cards, callouts, high score), `Medals`, new title/pause/results,
  KO launches, power-ups, MEGA BLUE boss, new sounds + 4 music loops. Save format v6.
- v0.7.0: "Mushroom villages at war" swarm (7 streams, notes `docs/swarm/v07-*.md`, decision 0015):
  faster loop (70 s days / 50 s nights), 6 guns (mouse aim, 1-6, R), night raid waves (`Main/Waves`),
  Town Hall = village level 1-5 (gates guns/buildings/lots/levels), villagers + tax, building
  levels + HP, defenses on `DefenseSite*` lots, blue village grows, supply drops, loot goblin,
  Target Range (`Main/Fun`), town menu + new shop/build/HUD/settings. Save format v7.
- v0.7.1: engine moved to Godot 4.7.2 (decision 0016); `project.godot` conflict fix.
- v0.8.0: harder neighbor (`NeighborDuel` child: dodge, combo, lunge, strafe, spore bomb, rage),
  EASY..BRUTAL difficulty (global, settings.cfg), villager day jobs + DAY JOBS panel. Save format v8.
  Notes `docs/swarm/v08-duel.md`, decision 0017.
- v0.9.0: "Ready for the store" swarm (6 streams, notes `docs/swarm/v09-*.md`, decision 0018): new name + own face
  style + store art, runs end (12 nights / 3 strikes) with legacy unlocks and grudge 0-10, local co-op / versus
  (split screen), guided tutorial + HUD reveal, gamepad + Steam (GodotSteam, optional), demo + export + trailer kit,
  languages (en es pt_BR fr de it). Save format v9.
- v0.10.0: "More to do, more to defend" swarm (9 streams, notes `docs/swarm/v10-*.md`, decision 0019): flower kinds,
  limited watering can + well, sprinkler, fishing + foraging, furniture + flower chest, the town (market, quests,
  tinkerer, fortune teller), build mode (walls, traps, mines) + guard snail + arrows, field thieves + wreckable blue
  huts, a neighbor who buys upgrades / tramples / follows you indoors / ambushes, boss moves + MEGA MOLD, 3 save slots +
  mid-night saves, grid pathfinding (`Nav`), terrain tiles. Save format v11.
- v0.11.0: deeper world (south meadow, walk area y 500..1490), about 3x the props, 16 more trees; perk cards off
  (`GameConfig.PERK_CARDS`): a level-up heals and pays coins.
- v0.12.0: "A deeper game" swarm (7 streams, notes `docs/swarm/v11-*.md`, decision 0020): item bag + `ItemCatalog`,
  seasons + weather, 8 skills with techniques, crafting + cooking, wild meadow (mining, creatures, a 5-floor mine,
  ruins), gear + loot, named folk (friendship, favours, story, festivals), ranch. Save format still v11.
- v0.13.0: calmer start: 150 s days / 60 s nights, v0.12 places open one per day (`Main/Guide`,
  `GameConfig.GUIDE_OPEN_DAY`), a NEXT hint chip, calm screen (`GameConfig.CALM_SCREEN`).
- v0.13.1: retune for the long day: growth + watering x`GameConfig.FARM_PACE` (real game only, via
  `GameState.get_farm_pace()`; tests keep the table seconds unless `farm_pace_override`), bigger waves.
- Art is rendered by the Python tools in `tools/` (`docs/ART_AND_ASSETS.md`, decision 0014);
  hand-made OpenToonz art can replace any file (`docs/OPENTOONZ_PIPELINE.md`).
- Next up: see `docs/ROADMAP.md` (v0.12.x: balance by play, pad buttons for the new menus; v0.10.x: balance by play and what the fast build left out; v0.9.x: playtests, store page).

## Gotchas
- `docs/`, `reference/`, `tools/` contain a `.gdignore` so Godot does not import them.
- Buildings are solid via FOOTPRINT shapes on layer 4 (characters mask 1+4 = 9).
  Movement is also clamped to `GameConfig.WALK_AREA`.
- Farm plots = HD soil sprite + 8 `CropSpot`s (`Hill`, `Wet`, per-stage plant textures). `SPOT_CENTERS`
  exists in farm_plot.gd, the extraction tool AND `tools/render_props.py`: keep them in sync.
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
- Art comes from the Python renderers (`tools/render_*.py`, `make_medal_art.py`; deterministic):
  change the tool and rerun it, never hand-edit the PNGs. 2x art in `hd/` folders, shown at 0.5.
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
  randomness: `GameState.crit_chance_override`, `golden_chance_override`, `Progress.paused`,
  `Arcade.paused` and `Mayhem.drop_chance_override` (the `Main/Mayhem` node).
- `Audio` turns itself off when headless (the dummy driver leaks a playback at exit).
  Play sounds from `audio.gd` reacting to `Events`, not from gameplay scripts.
- Hit flashes use `self_modulate`; `modulate` is for states (destroyed, wind-up glow).
  `Fx.pop()` keeps the base scale in meta `base_scale`.
- Max 16 PointLight2D can touch one canvas item (Compatibility renderer): keep lights few.
- World text is drawn at 2x font size + scale 0.5 so it's crisp under the 2x camera.
- Sounds come from `tools/make_sounds.py` (it also rewrites the `TRIM` table in `audio.gd`: don't
  edit that by hand). Fx/UI icon PNGs: `make_placeholder_art.py` (only appends new files).
- `CharacterLook` owns a character sprite's texture/offset/scale (one AtlasTexture per frame):
  never set `hframes` on characters. It polls `_windup`, `_attack_cooldown`, `is_knocked_out()`... by name.
- Ground = `Overworld/Terrain` (splat mask + `terrain.gdshader`). Moved plots/lots/doors/road? Rerun
  `python3 tools/render_terrain.py mask` and the prop layout (`python3 tools/render_buildings.py --layout`).
- `ScreenFx` owns the only `WorldEnvironment` (grading up to canvas layer 2, never the HUD).
- Perk cards pause the tree; scripted (`-s`) runs turn off `Arcade.persist` and
  `Arcade.offer_perks` automatically. Special perks live in `PerkEffects`, not in gameplay scripts.
- Global `user://` files (`medals.json`, `arcade_records.json`, `settings.cfg`, `legacy.json`) and the saves are
  shared by every bare `godot -s` run. `tools/run_checks.sh` makes its own throw-away user folder on Linux (v0.10);
  for anything else in parallel set your own `XDG_DATA_HOME`.
- Waits owned by a node: `await Fx.node_timer(self, sec)`, not `get_tree().create_timer()` (pending
  timers and static caches at exit = "ObjectDB instances leaked"; caches drop in `_exit_tree`).
  A node timer stops while the tree is paused: code that pauses it must not await one of its own.
- `tests/sections/80_audio.gd` fails on any `Audio.play(&"name")` literal with no sound file.
- New tests: `tests/sections/NN_name.gd` with `func run(t)` (run by the smoke test); shots in `tests/shots/`.
- MEGA BLUE = a `BossBrain` child on the Neighbor on blood-moon nights (not a scene); KO kind `&"boss"`.
- Glowing fx use `MayhemFx.make_unshaded()`; `NightGlow` divides out the night `CanvasModulate`.
- Canvas layers: -1 sky, 0 world, 1 P2 split view, 2 ScreenFx, 3 HUD/RunBadge/P2Hud, 4 arcade, 5 shop/build/TownMenu,
  6 meta + tutorial, 7 pause popups + settings + MayhemUI, 8 demo end, 19 P2 banner, 20 door fade, 30 F8 feedback box.
- `SMOKE_ONLY=<part of a section file name>` runs only matching test sections (full suite: minutes, timeout 420 s).
- Guns fire `Bullet.spawn(..., team)`: ray-cast at feet level, drawn 26 px higher, fat lanes; RED masks enemies + buildings, BLUE your side + buildings.
- Hit rules stay in `Combat`: `try_hit` (red side), `try_hit_red` (blue side), `try_hit_defense`. Shake/hit-stop/score only if `Combat.is_player()`.
- Guns only hurt at night, except nodes in the `any_time_target` group (crates, goblin, range targets).
- Village level gates guns/buildings/lots/levels: ask `GameState.get_*_problem()` ("" = OK), never re-check by hand.
- `DefenseSite*` names are save keys like `VillageSite*` (`village`, `building_levels`): never rename lots.
- Booms: `Events.explosion.emit(pos, radius, team)`; `GunWorldFx` draws the fireball/shake. Drawing your own blast? Call `GunWorldFx.own_blast(pos)` first.
- `gun_fired` comes from the muzzle, not the feet: `Combat.is_player_shot(tree, pos)` tells the player's shots apart.
- Gameplay sounds are named cues (`Events.sfx_cue`, `gun_fired`); a new cue needs a `CUE_SOUNDS`/`GUN_SOUNDS` row in audio.gd.
- `WaveDirector` / `FunDirector` are off while `Arcade.paused` (tests) unless `enabled_override` / their `*_override`s are set.
  Same for villager day jobs (`RedVillage.jobs_enabled_override`) and the neighbor's dodge (`GameState.neighbor_dodge_chance_override`).
- Difficulty (`GameState.difficulty`) is global (settings.cfg), never in the save; scripted runs pin NORMAL. Enemy numbers
  get it only through GameState (`_enemy_hp_multiplier()`, `_enemy_damage_multiplier()`, `_ko_reward()`).
- The neighbor's tricks live in `NeighborDuel` (child `Duel`); while he rolls `Combat.is_evading()` makes hits whiff.
- Engine is Godot 4.7.2: test with that binary. A Git conflict in `project.godot` makes Godot show "Missing
  Project"; `tools/run_checks.sh` fails on leftover conflict markers.
- Raiders leave with `vanish()` or a KO (both emit `gone` for the WaveDirector), never a bare `queue_free()`.
- `user://` is a fixed folder (`custom_user_dir_name = "ShroomFeud"`): renaming the game never moves saves. `Boot`
  (first autoload) copied the old "Mushroom Wars" files once (`user://migrated.cfg`).
- Text: the English string is the key. Wrap `%` templates in `tr()` (`TranslationServer.translate()` in static funcs),
  call `tr()` where text is drawn by hand; Labels/Buttons translate themselves. After text changes run
  `python3 tools/i18n.py extract`, then `missing <lang>` / `merge` / `check`. Language files: `assets/i18n/<code>.json`.
- Key hints are written with the DEFAULT keys ("[E] Plant", "press T") and shown through `Controls.fill_prompt()` (pad
  buttons / rebound keys). Pads reach `ui_*` directions only via `Controls._tick_nav`: never add pad events to them.
  New screens give focus on open and release it on close.
- Player 2 code asks `Controls` (`get_move(2)`, `is_pressed(2, a)`), polled per physics frame: tests press `p2_*`
  actions and wait PHYSICS frames. Versus: the neighbor's AI tricks are off while `Neighbor.is_piloted()`; no MEGA BLUE.
- Canvas-item shaders (4.7 compat): `COLOR` in `fragment()` already holds the texture; pass the vertex colour through
  a `varying` instead of `texture(TEXTURE, UV) * COLOR` (see `split_view.gdshader`).
- Runs: `GameState.prepare_run()` is consumed by the next `reset()` (tests always get a plain grudge-0 run); legacy
  "stat" unlocks are Arcade state mods; `Legacy.persist` is off in scripted runs. Final Night = `is_final_night()`.
- The tutorial and first-time hints are off in scripted runs unless `Tutorial.enabled_override` / `hints_override`.
  Big banners go through `Events.banner_requested` (one queue), not your own overlay.
- Logo / icon / splash / store art come from `tools/render_store_art.py` (reads the title from GameConfig; keep it in
  sync with `TitleLogo`): rerun it after a rename.
- `Main/Demo` (DemoGate) ends demo builds (`GameConfig.DEMO_LAST_NIGHT`, feature tag "demo") and owns the playtest session;
  F8 = playtest feedback (playtest/debug builds). `override.cfg` only ever exists while `tools/make_trailer.sh` records.
- v0.10 saved state per feature: `GameState.get_extra(&"farm")` (also `day`, `home`, `raid`, `arms`, `town`). It goes
  through JSON (numbers come back as floats; a missing key = the default). UI must read it without creating it
  (`TownDirector.peek()`): `02_v10_core` checks that a new game leaves `GameState.extras` empty.
- `Nav` (autoload) = one `AStarGrid2D` over `WALK_AREA`, built from whatever layer-4 footprints exist. Walkers call
  `Nav.next_point_for(self, target)` inside their steering function; add or remove something solid -> emit
  `Events.nav_changed`; breakable blockers join group `nav_breakable`. Rooms have no grid. Tests that change solids
  wait 3 physics frames before asking Nav.
- Save slots: `SaveManager.current_slot` (slot 1 = `GameConfig.SAVE_PATH`). Nodes load in two passes: `load_data()`,
  then an optional `load_data_late()` after the resumed phase signal. Save ids `player`, `neighbor`, `waves`,
  `site_<lot>`; `Hut1..7` and `Lv2Sentry` (blue camp) are save keys too: never rename them.
- Off in scripted runs (`Arcade.paused`) unless the override is set: the can's limit (`GameState.can_limit_override`),
  sprinklers (`sprinkler_enabled_override`), the market (`market_enabled_override`), forage spots
  (`DayActivities.forage_enabled_override`), field raids + the sentry (`Main/Raid.enabled_override`), the neighbor's
  purse / schemes / boss calendar (`GameState.is_rival_live()` is false in every `-s` run; `Main/Rival.enabled_override`,
  `GameState.rival_boss_kind_override`, `rival_boss_moves_override`).
- The neighbor's v0.10 schemes live in `NeighborSchemes` (child `Schemes`) and `Main/Rival`; a boss names itself with
  `BossBrain.boss_kind` (a setter: setting it later swaps look and moves; the save restores it).
- v0.10 HUD widgets are each feature's own CanvasLayer 3 (farm gauge, quest tracker, build bar, fishing bar), made by
  its slot scene; town boards, furniture catalog and chest are `GameMenu`s on layer 5. Nobody edits `hud.gd`.
- A test section that ends at night waits 40 frames at its end (`NightGlow.canvas_tint()` keeps its `CanvasModulate`
  for 30 frames, also across a scene change: `40_vs` fails otherwise).
- Flower kinds live in `FlowerCatalog`; a spot saves `kind` (missing = daisy). `CropSpot.steal_bloom(by)` returns the
  kind's yield and `trample(by)` a bool; a thornrose may refuse both: respect the result.
- Perk cards are off (`GameConfig.PERK_CARDS`); tests that want them set `Arcade.offer_perks = true` themselves.
- v0.12 items: `GameState.add_item/take_item/get_item_count` (extras `bag`); each stream lists items in
  `data/items/items_<stream>.gd`. Show names with `ItemCatalog.name_of(id)` (a static `get_name` clashes with Object).
- v0.12 saved state: extras `skill`, `craft`, `wild`, `gear`, `folk`, `ranch`, `bag`; weather is never saved (a pure
  function of the run seed and the day). UI peeks without creating (`GameState.peek_wild()` and friends).
- Off in scripted runs unless the override is set: seasons + weather (`GameState.season_enabled_override`, pin with
  `weather_override` / `forecast_override`; tests reset them), skills (`Main/Skills.enabled_override`), meadow
  creatures (`WildArea.enabled_override`), gear drops (`GearDirector.drop_chance_override`), the rustler
  (`RanchArea.enabled_override`), folk routines / post / festivals (`FolkDirector.enabled_override`).
- Wild creatures are in groups `wild_creature` + `any_time_target`, not `enemy` (guards and turrets ignore them).
  Crop eaters and thieves must skip spots in group `scarecrow_guarded`.
- Keys: I bag, L skills, N journal (`open_bag`, `open_skills`, `open_journal`); no pad buttons yet.
- `Main/Guide` hides + disables the `FolkPlaces` / `CraftYard` / `Wild` / `Ranch` slots until their day in the real
  game (never in scripted runs unless `Guide.enabled_override = 1`). `Arcade.calm` (real game only) mutes non-`epic`
  callouts, score pops and the combo counter: a moment that must show uses style `&"epic"`.
- Deleted old art comes back if you rerun `make_placeholder_art.py` or `extract_sprites_from_sketch.py`.
