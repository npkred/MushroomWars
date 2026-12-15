# How to... (recipes)

## Run the checks (do this before every commit)
```bash
GODOT=/path/to/godot tools/run_checks.sh
```
This boots the real game for 5 s (it fails on any script error) and runs `tests/smoke_test.gd`.
The full smoke test takes a few minutes (timeout 420 s). While working on one feature, run
only the matching sections: `SMOKE_ONLY=72_waves GODOT=/path/to/godot tools/run_checks.sh`
(any part of a file name in `tests/sections/`, several with commas). Always run the whole
thing before a commit.

The checks use a private, throw-away user folder (v0.10, Linux): saves, settings and records
of a test run never touch your own, and two checkouts can test at the same time. To keep the
files, pick the folder yourself: `XDG_DATA_HOME=/some/folder GODOT=... tools/run_checks.sh`.
Running the smoke test by hand uses your real user folder unless you do the same:
`XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . -s res://tests/smoke_test.gd`.
On macOS and Windows there is no private folder yet (run the checks alone); see
`docs/SAVE_SYSTEM.md`.

## Take screenshots without playing
```bash
godot --path . -s res://tests/screenshot_tour.gd -- /some/output/folder
```

## Change a gameplay number
Edit `data/game_config.gd`. Write the reason in `docs/BALANCING.md`.

## Make the game harder or easier (v0.8)
- Players: Settings > DIFFICULTY (EASY / NORMAL / HARD / BRUTAL).
- Tuning a level: the per-difficulty arrays `[EASY, NORMAL, HARD, BRUTAL]` in the `[DUEL]`
  section of `data/game_config.gd` (`DIFFICULTY_*_MULT`, `DUEL_DODGE_CHANCE`, `DUEL_COMBO_HITS`,
  `DUEL_LUNGE_COOLDOWN`, `DUEL_BOMB_FROM_NIGHT`...). The neighbor's base stats are the
  `NEIGHBOR_*` constants near the top.

## Change what villagers do by day (v0.8)
Day-job numbers are in the `[JOBS]` section of `data/game_config.gd`. A new job: add it to
`GameState.VILLAGER_JOBS`, a row to `JOB_ROWS` in `town_menu.gd`, a tool to
`Villager.TOOL_TEXTURES`, and a `_find_*` + action branch in `villager.gd` (`_job_tick`, `_work`).

## Add an upgrade
1. In Godot: FileSystem, right-click `data/upgrades/` > **New Resource** > `UpgradeData`.
   Or copy an existing `.tres` file.
2. Fill in `id` (unique, never rename later: it's in save files), name,
   description, category, costs, `value_per_level`.
3. Add its path to `PATHS` in `data/upgrades/upgrade_catalog.gd`.
4. Make it do something: add or extend a function in the
   **Derived stats** section of `scripts/autoload/game_state.gd`, e.g.
   `return BASE + int(get_upgrade_value(&"my_new_id"))`, and use that function where it matters.
5. Add it to the table in `docs/GAME_DESIGN.md`. Run the checks.

## Add a weapon
1. Copy `data/weapons/sword.tres` (melee) or `bow.tres` (ranged) and change `id`
   (unique, never rename: it's in save files), name, description, damage,
   cooldown, `reach` (melee radius / arrow range), `projectile_speed`, cost.
2. Give it art: `held_texture` (drawn pointing **right**, handle on the left) and an `icon`.
3. Add its path to `PATHS` in `data/weapons/weapon_catalog.gd` (order = Q cycle order and shop order).
4. It shows up in the shop's MELEE tab automatically. Add it to `docs/GAME_DESIGN.md`
   and `docs/BALANCING.md`, run the checks.

## Add a gun
1. Copy a gun in `data/weapons/` (`pistol.tres` for a semi-auto, `smg.tres` automatic,
   `shotgun.tres` pellets, `rifle.tres` pierce, `rocket.tres` explosion, `minigun.tres`
   spin-up). Keep `kind = 2` (GUN) and `category = &"gun"`. Change `id` (save key, never
   rename), name, description, `cost`, `unlock_village_level`, `damage` (per bullet or
   pellet), `cooldown`, `reach` (range), `projectile_speed`, `magazine`, `reload_sec`,
   `automatic`, `pellets`, `spread_deg`, `pierce`, `explosion_radius`, `recoil`, `shake`,
   `spin_up_sec`, `move_speed_mult`, `knockback`, `flash` / `flash_scale`, `casing`,
   `bullet_kind` (`&"bullet"`, `&"pellet"`, `&"rocket"`, look in `bullet.gd`).
2. Art: add a model function to `GUNS` in `tools/render_guns.py` (it returns the rig) and
   run `python3 tools/render_guns.py`. It writes `assets/sprites/weapons/hd/guns/<id>.png`
   + `<id>_icon.png` **and** the `grip` / `muzzle` / `eject` points into your `.tres`.
   Point `held_texture` / `icon` at the two PNGs.
3. Add its path to `WeaponCatalog.PATHS`. For a number key, add the id to
   `WeaponCatalog.SLOTS` and a `weapon_N` action in `project.godot` (only 1-6 exist).
4. Sound: a `GUN_SOUNDS` row in `scripts/autoload/audio.gd` (otherwise the id is
   guessed by keyword, e.g. "shot", "mini", "rifle"). The player emits
   `Events.gun_fired(id, muzzle, team)`; never call `Audio` from gun code.
5. Damage goes through `GameState.get_gun_damage()` (Muscles +10%/level, perks). Add a
   row to the gun tables in `docs/GAME_DESIGN.md` and `docs/BALANCING.md`.

## Add a room (interior) with a door
1. Copy `scenes/interiors/red_house_interior.tscn`. The root uses `interior.gd`:
   set `display_name`, `room_size` and `walk_rect`. Keep the `EntrySpawn` marker
   and the `ExitDoor` (a `Door` with `is_exit` on).
2. Background: a 1920x1080 PNG (2x) with scale 0.5, z_index -50.
   Furniture: sprites anchored bottom-centre + a small footprint `StaticBody2D` on layer 4.
3. In `overworld.tscn`, instance it under `YSort` **far right of the map** (next free
   x: 6600, rooms are 1400 apart) and add a `Marker2D` under `Markers` where the exit
   should drop you; point the room's `exit_marker` at it.
4. Add a `Door` (`scenes/world/door/door.tscn`) outside at the building's door, with
   `interior` pointing at the room. `access` limits it to day or night.

## Add a village building
1. Copy a `.tres` in `data/buildings/` (e.g. `guard_hut.tres`) and change `id` (unique,
   never rename: it is in save files), name, description, `coin_cost`, `wood_cost`,
   `job` (0 none, 1 farmer, 2 woodcutter, 3 guard), `max_count`, `texture` (2x art,
   bottom-centre) and `footprint`. v0.7 fields: `category` (build-menu group: `work`,
   `home`, `economy`, `defense`, `fun`), `lot_kind` (`village` or `defense`),
   `unlock_village_level`, `max_hp` / `hp_per_level`, `housing` (beds per level) and the
   per-level arrays (see "Add a building level").
2. Add its path to `PATHS` in `data/buildings/building_catalog.gd` (order = build-menu
   order; saves use the id, so the order can change). It appears in the build menu.
3. Art: add it to `tools/render_village.py` and rerun it (or draw the PNG yourself, see
   `docs/ART_AND_ASSETS.md`).
4. A brand-new behaviour needs a new `GameConfig.HelperJob` value and a branch in
   `Helper._physics_process()`; a building without a helper reacts in `BuildSite`
   (see the market stall), or gets its own scene through `scene_path` (see the Target
   Range: the root may implement `setup(site)` and `set_level(level)`).
5. Update `docs/GAME_DESIGN.md` + `BALANCING.md`.

## Add a building level
1. In the building's `.tres`: raise `max_level` and add one entry to `level_coin_costs`
   and `level_wood_costs` (index = level - 1 of the level you upgrade **from**, so
   these arrays have `max_level - 1` entries).
2. Extend the per-level arrays you use (`workers_per_level`, `work_speed_per_level`,
   `gun_per_level`, `militia_per_level`, `dawn_income_per_level`; index = level - 1, a
   level past the end uses the last entry). HP grows by `hp_per_level` by itself.
3. Art: village buildings look for `<texture name>_lv<N>.png` next to the base texture
   (`tools/render_village.py`), defenses for `hd/<id>_l<N>.png` (`tools/render_defenses.py`).
   A missing file falls back to the base art.
4. Defenses: add a value to every array of the building in `GameConfig.DEFENSE_STATS`
   (read with `GameState.get_defense_stat(id, stat, level)`).
5. A building can never be a higher level than the Town Hall, so level 6 needs a
   Town Hall level 6 too: `GameConfig.VILLAGE_MAX_LEVEL`, one more entry in
   `VILLAGE_LEVEL_COINS` / `_WOOD`, `TOWN_HALL_HOUSING`, `TAX_PER_VILLAGER`,
   `BLUE_MINION_CAP`, `BLUE_VILLAGERS`, the Town Hall art (`house_red_lv6`, render_village.py)
   and the unlock list in the town menu. All gating checks live in
   `GameState.get_*_problem()` (`get_build_problem`, `get_building_upgrade_problem`,
   `get_village_upgrade_problem`, `get_weapon_lock_problem`): use those, don't re-check.

## Add a defense
1. Copy `data/buildings/spore_turret.tres`: `category = &"defense"`,
   `lot_kind = &"defense"` (only `DefenseSite*` lots take it), a new `id`, costs,
   `unlock_village_level`, `max_level` + level costs, HP, and `scene_path` to its scene.
2. Scene: copy `scenes/village/defenses/spore_turret.tscn`. The root script
   `extends DefenseBase` (`defense.gd`): override `_setup()` / `_apply_level()` (set
   `ring_radius` there) and do the work in `_physics_process` while `is_active()` (night,
   lot not wrecked). Leave `_process` to the base class (range ring, pips, smoke). Find
   targets with `find_target(range)`, read numbers with `stat(&"range")`, hit with
   `Combat.try_hit_defense(...)` or a `Bullet.spawn(..., Team.RED)`; for a blast call
   `DefenseBase.explode(parent, at, radius, damage, knockback, self)`.
3. Numbers: a new entry in `GameConfig.DEFENSE_STATS` (one value per level). Damage
   stats that perks should scale go in `DEFENSE_DAMAGE_STATS`.
4. Art: a new entry in `tools/render_defenses.py`, rerun it (`hd/<id>.png`, `_l2`, `_l3`).
5. Add its path to the end of `BuildingCatalog.PATHS` (the defenses block).
6. Sound: emit `Events.gun_fired(&"my_gun", pos, Team.RED)` (add a `GUN_SOUNDS` row) or
   `Events.sfx_cue(&"my_cue", pos)` (add a `CUE_SOUNDS` row; unknown cues print a warning).
7. Docs: defenses tables in `GAME_DESIGN.md` and `BALANCING.md`.

## Add a raider kind
1. Numbers in `data/game_config.gd`: one entry for the new kind in each of
   `RAIDER_UNLOCK_NIGHT`, `RAIDER_WEIGHT`, `RAIDER_MAX_PER_WAVE`, `RAIDER_HP`,
   `RAIDER_HP_PER_NIGHT`, `RAIDER_DAMAGE`, `RAIDER_DAMAGE_PER_NIGHT`, `RAIDER_SPEED`,
   `RAIDER_KO_COINS` and `RAIDER_DISPLAY_SCALE`.
2. Art: add a sheet to `tools/render_raiders.py` (`raider_<kind>`, same frame layout as
   the other characters) and run `python3 tools/render_raiders.py --only raider_<kind>`.
3. `scenes/characters/raider/raider.gd`: add the kind to `KINDS` and `SHEETS`, and its
   behaviour to the `match kind:` blocks (copy the closest kind). Raiders leave with
   `vanish()`, never `queue_free()` (the WaveDirector counts them).
4. `scenes/waves/wave_director.gd`: a line for `KIND_TIPS` (the "NEW!" tip on its
   first night) and a spawn order in `KIND_ORDER`.
5. Sounds via `Events.sfx_cue` + a `CUE_SOUNDS` row. Docs: raider tables in
   `GAME_DESIGN.md` and `BALANCING.md`.

## Add a tree, a build lot or a field
- Tree: instance `scenes/world/tree/wood_tree.tscn` under `Overworld/YSort` with a new
  name (`Tree9`...). The name is its save key: never rename it later.
- Build lot: instance `scenes/village/build_site/build_site.tscn` under `YSort`
  (`VillageSite9`... or `DefenseSite5`...). Same rule: the name is the save key. Set
  `lot_kind` (`village` / `defense`) and `unlock_level` (Town Hall level that opens it).
  Then rerun `python3 tools/render_terrain.py mask` and `python3 tools/render_buildings.py --layout`.
- Field: instance `farm_plot.tscn` under `Overworld/Ground`, set a new `save_id` and
  `unlock_level`, and raise `max_level` of `data/upgrades/farm_more_fields.tres`.

## Make something work with "hold E"
Give the interactable `can_repeat_interact() -> bool` (true while there is more to do)
and optionally `get_interact_priority() -> int` (0 = pick me first). For an action
animation call `player.play_action(kind, position, seconds)` from `interact()`.

## Change the zoom
`GameConfig.CAMERA_ZOOM` (2.0 = twice as big). The camera is limited to `GameConfig.WORLD_RECT`.

## Add more planting spots
Add a centre to `SPOT_CENTERS` in **both** `scenes/farm/farm_plot/farm_plot.gd` and
`tools/extract_sprites_from_sketch.py`, rerun the tool (it rebuilds the crop atlases),
and run the checks. Old saves keep working (missing spots load as empty).

## Make something solid
Add a `StaticBody2D` with a `CollisionShape2D` covering only its **footprint**,
on physics layer 4 (buildings, value 8). See `shop.tscn` (`Footprint`).

## Add a new interactable (chest, well, NPC...)
1. New scene: root `Area2D`, `collision_layer = 16` (interactables), plus a `CollisionShape2D`.
2. Script: `add_to_group("interactable")` in `_ready`, and implement
   `get_interact_prompt() -> String` and `interact(player) -> void`.
3. Optional: `set_highlighted(on: bool)` to show it's the one E will use (see CropSpot).
4. Drop it into `Overworld/YSort` (or into a room). Examples: `scenes/interiors/props/`.

## Make something saveable
1. `add_to_group("saveable")`, give it an exported, unique `save_id: String`.
2. Implement `save_data() -> Dictionary` and `load_data(data: Dictionary)`.
3. If you change the format of an existing save, bump `GameConfig.SAVE_VERSION`
   and convert old data in `SaveManager._migrate()`.

## Add a signal
Add it to `scripts/autoload/events.gd` **and** the table in `docs/ARCHITECTURE.md`.

## Add a sound
Put a `.wav` (or `.ogg`) in `assets/audio/sfx/` and call `Audio.play(&"name")`
(name = file name without extension; optional volume, pitch, pitch jitter). Most
sounds are triggered from `Events` inside `scripts/autoload/audio.gd`, so
gameplay code rarely needs to know about audio. Since v0.7 gameplay code names a
moment instead: `Events.sfx_cue.emit(&"my_cue", pos)` (or `Events.gun_fired` for shots)
and audio.gd maps it in `CUE_SOUNDS` / `GUN_SOUNDS`. Music: `assets/audio/music/`,
`Audio.play_music(&"day")`. To regenerate the placeholder sounds:
`python3 tools/make_sounds.py` (needs numpy + scipy). If a sound is too loud,
add it to `TRIM` in audio.gd instead of editing the file.

## Add a daily goal
Add a template to `DAY_GOALS` or `NIGHT_GOALS` in `data/goals/goal_catalog.gd`.
Its `kind` must be something the game reports with
`Events.progress_made.emit(&"kind", amount)` (list at the top of that file).

## Add juice to something
`Fx.burst(parent, pos, &"hit")` (presets in `Fx.BURSTS`), `Fx.damage_number()`,
`Fx.float_text()`, `Fx.shake(0.3)`, `Fx.hit_stop(0.04)`, `Fx.hit_flash(sprite)`,
`Fx.pop(node)`. Give a character a shadow + waddle by adding a `BodyAnimator`
child (target = its sprite). A light that comes on at night: `NightLight`.
A big boom: `Events.explosion.emit(pos, radius, team)` (GunWorldFx draws the fireball,
light, scorch and shake; don't draw a second one yourself). Screen shake and hit-stop
only for the player's own hits: check `Combat.is_player(attacker)`.

## Replace art
See `docs/ART_AND_ASSETS.md`.

## Reset your save while testing
Title screen > New Game (the old save is overwritten at the next dawn), or delete
`savegame.json` from the user folder (see `docs/SAVE_SYSTEM.md`).
