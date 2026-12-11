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

## Change the zoom
`GameConfig.CAMERA_ZOOM` (2.0 = twice as big). The camera is limited to the 1920x1080 world.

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
4. Drop it into `Overworld/YSort`.

## Make something saveable
1. `add_to_group("saveable")`, give it an exported, unique `save_id: String`.
2. Implement `save_data() -> Dictionary` and `load_data(data: Dictionary)`.
3. If you change the format of an existing save, bump `GameConfig.SAVE_VERSION`
   and convert old data in `SaveManager._migrate()`.

## Add a signal
Add it to `scripts/autoload/events.gd` **and** the table in `docs/ARCHITECTURE.md`.

## Add a sound
Put `.ogg`/`.wav` in `assets/audio/sfx/` or `music/`. Add an `AudioStreamPlayer`
where it's needed, or build an `Audio` autoload (see ROADMAP). Free hooks:
`Events.player_knocked_out`, `neighbor_knocked_out`, `upgrade_purchased`...

## Replace art
See `docs/ART_AND_ASSETS.md`.

## Reset your save while testing
Title screen > New Game (the old save is overwritten at the next dawn), or delete
`savegame.json` from the user folder (see `docs/SAVE_SYSTEM.md`).
