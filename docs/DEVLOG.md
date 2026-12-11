# Dev log

Short dated notes: what you did, what you learned, what's next. Newest on top.
This is the memory of the project; write in it every session, even a single line.

## 2026-12-11: v0.2.0, farming rework + camera
- Per-spot farming: the plot's sketch frames were cut into 8 spots (one per
  half-furrow) by assigning each little plant blob to its nearest spot centre.
  Per-pixel splitting sliced flowers in half; grouping by dilated blobs merged
  everything into one spot. Small blobs whole + big blobs per pixel worked.
- Watering added (water = growth-seconds budget). Neighbor got a FARM state and his own mirrored blue plot.
- Buildings got footprint collisions. The neighbor needed a "detour upward when
  stuck" rule to get past his own house on the way to ours.
- 2x camera + fullscreen. Sketch-size art looks a little soft at 2x: redraw at 2x in OpenToonz later.
- Wrote docs/OPENTOONZ_PIPELINE.md for the user's art workflow.

## 2026-12-11: Project created
- Turned the sketch video (`reference/mushroomgamesketchup.mp4`) into game art:
  shop, both houses, both mushrooms, town sign, clean background, and the 5
  farm-plot frames as growth stages (+ a generated "empty soil" frame).
- Built the Godot 4.5 project: autoloads (Events, GameState, TimeManager,
  SaveManager), data-driven upgrades, player, neighbor AI, houses, farm, shop,
  HUD, title screen, save system.
- Lesson: don't `preload()` custom-script `.tres` files inside a `const` in a
  `class_name` script that autoloads use; they load as plain `Resource`.
  `UpgradeCatalog` uses lazy `load()` instead. (See decision 0003.)
- Lesson: a `-s` test script compiles before autoloads exist, so it can't name
  classes that use autoloads. Tests use untyped vars.
- Next: sounds and animations (ROADMAP v0.2).
