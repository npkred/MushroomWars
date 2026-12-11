# Dev log

Short dated notes: what you did, what you learned, what's next. Newest on top.
This is the memory of the project; write in it every session, even a single line.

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
