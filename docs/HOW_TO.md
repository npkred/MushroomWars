# How to... (recipes)

## Run the checks (do this before every commit)
```bash
GODOT=/path/to/godot tools/run_checks.sh
```
This boots the real game for 5 s (it fails on any script error) and runs `tests/smoke_test.gd`.

## Take screenshots without playing
```bash
godot --path . -s res://tests/screenshot_tour.gd -- /some/output/folder
```

## Change a gameplay number
Edit `data/game_config.gd`. Write the reason in `docs/BALANCING.md`.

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
4. It shows up in the shop's Weapons tab automatically. Add it to `docs/GAME_DESIGN.md`
   and `docs/BALANCING.md`, run the checks.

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
   bottom-centre) and `footprint`.
2. Add its path to `PATHS` in `data/buildings/building_catalog.gd`. It appears in the build menu.
3. A brand-new behaviour needs a new `GameConfig.HelperJob` value and a branch in
   `Helper._physics_process()`; a building without a helper reacts in `BuildSite`
   (see the market stall). Update `docs/GAME_DESIGN.md` + `BALANCING.md`.

## Add a tree, a build lot or a field
- Tree: instance `scenes/world/tree/wood_tree.tscn` under `Overworld/YSort` with a new
  name (`Tree9`...). The name is its save key: never rename it later.
- Build lot: instance `scenes/village/build_site/build_site.tscn` under `YSort`
  (`VillageSite7`...). Same rule: the name is the save key.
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
gameplay code rarely needs to know about audio. Music: `assets/audio/music/`,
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

## Replace art
See `docs/ART_AND_ASSETS.md`.

## Reset your save while testing
Title screen > New Game (the old save is overwritten at the next dawn), or delete
`savegame.json` from the user folder (see `docs/SAVE_SYSTEM.md`).
