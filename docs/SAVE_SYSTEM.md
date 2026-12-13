# Save system

**File:** `user://savegame.json` (plain JSON, so you can open it in a text editor to debug).

| OS | Real location |
|----|---------------|
| Windows | `%APPDATA%\Godot\app_userdata\Mushroom Wars\savegame.json` |
| macOS | `~/Library/Application Support/Godot/app_userdata/Mushroom Wars/savegame.json` |
| Linux | `~/.local/share/godot/app_userdata/Mushroom Wars/savegame.json` |

(In Godot: **Project > Open User Data Folder**.)

## When it saves
- Automatically at **every dawn** (after the house repairs). Loading a save does
  NOT repeat the dawn: `TimeManager.begin()` re-emits `day_started` with
  `TimeManager.resuming = true`, and autosave/repairs/healing/goals skip it.
- **F5** in game
- Pause menu: **Save & Quit to Title**
- Closing the window during play

## What's in it
```json
{
  "version": 5,
  "saved_at": "2026-12-11T05:30:00",
  "game_state": { "coins": 40, "flowers": 0, "wood": 12, "day_number": 3,
                  "village": { "VillageSite1": "farmhand_hut", "VillageSite4": "market_stall" },
                  "upgrade_levels": { "house_walls": 2 },
                  "owned_weapons": ["fists", "sword"], "equipped_weapon": "sword" },
  "time": { "phase": 0, "time_left": 120.0 },
  "progress": { "goals": [ { "kind": "water", "text": "Water 10 plants", "target": 10, "count": 3,
                              "reward": 6, "best": false, "night": false, "done": false }, ... ],
                "swept": false,
                "records": { "best_combo": 14, "golden_flowers": 3, "nights_survived": 2 } },
  "nodes": {
    "red_house":   { "hp": 240, "destroyed": false },
    "blue_house":  { "hp": 230, "destroyed": false },
    "farm_plot_1":    { "spots": [ { "stage": 3, "progress": 4.2, "water": 12.0, "golden": false }, ... 8 entries ] },
    "blue_farm_plot": { "spots": [ ... ] },
    "farm_plot_2": { "spots": [ ... ] },          (extra fields: farm_plot_2..5)
    "tree_Tree4": { "chops": 0, "felled_on_day": 3 }
  }
}
```
Not saved on purpose: character positions, the neighbor's AI state, the current
combo and the night-report tally (a save mid-night scores the night from the load on). On load
everyone starts at their spawn point (outdoors). Helpers are not saved: they
move back into their huts (from `village`), and his minions are re-hired from the formula. Opened chests and naps are not
saved either: they reset with the next phase anyway.

## Version history
| Version | Change | Migration |
|---------|--------|-----------|
| 1 | v0.1.0 format | - |
| 5 | `progress` (daily goals, records); `golden` per crop spot | Adds an empty `progress` (goals are rolled fresh); missing `golden` = false |
| 4 | Village: `wood`, `village` (site -> building) in `game_state`; extra fields + trees as nodes | Adds `0` / `{}`; missing fields and trees load as new |
| 3 | Weapons: `owned_weapons`, `equipped_weapon` in `game_state` | Adds `["fists"]` / `"fists"` |
| 2 | Farm plots became 8 spots with water; neighbor plot added | v1 `farm_plot_1 {stage, progress}` is copied to all 8 spots (unwatered) |

## Changing the format safely
1. Bump `GameConfig.SAVE_VERSION`.
2. In `SaveManager._migrate()`, convert older dictionaries to the new shape.
3. **Never rename** an upgrade, weapon or building `id`, a node `save_id`, or a
   `Tree*` / `VillageSite*` node (their names are their save keys); old saves would lose that data.
