# Save system

**File:** `user://savegame.json` (plain JSON, so you can open it in a text editor to debug).

| OS | Real location |
|----|---------------|
| Windows | `%APPDATA%\Godot\app_userdata\Mushroom Wars\savegame.json` |
| macOS | `~/Library/Application Support/Godot/app_userdata/Mushroom Wars/savegame.json` |
| Linux | `~/.local/share/godot/app_userdata/Mushroom Wars/savegame.json` |

(In Godot: **Project > Open User Data Folder**.)

## When it saves
- Automatically at **every dawn** (after the house repairs)
- **F5** in game
- Pause menu: **Save & Quit to Title**
- Closing the window during play

## What's in it
```json
{
  "version": 3,
  "saved_at": "2026-12-11T05:30:00",
  "game_state": { "coins": 40, "flowers": 0, "day_number": 3,
                  "upgrade_levels": { "house_walls": 2 },
                  "owned_weapons": ["fists", "sword"], "equipped_weapon": "sword" },
  "time": { "phase": 0, "time_left": 120.0 },
  "nodes": {
    "red_house":   { "hp": 240, "destroyed": false },
    "blue_house":  { "hp": 230, "destroyed": false },
    "farm_plot_1":    { "spots": [ { "stage": 3, "progress": 4.2, "water": 12.0 }, ... 8 entries ] },
    "blue_farm_plot": { "spots": [ ... ] }
  }
}
```
Not saved on purpose: character positions and the neighbor's AI state. On load
everyone starts at their spawn point (outdoors). Opened chests and naps are not
saved either: they reset with the next phase anyway.

## Version history
| Version | Change | Migration |
|---------|--------|-----------|
| 1 | v0.1.0 format | - |
| 3 | Weapons: `owned_weapons`, `equipped_weapon` in `game_state` | Adds `["fists"]` / `"fists"` |
| 2 | Farm plots became 8 spots with water; neighbor plot added | v1 `farm_plot_1 {stage, progress}` is copied to all 8 spots (unwatered) |

## Changing the format safely
1. Bump `GameConfig.SAVE_VERSION`.
2. In `SaveManager._migrate()`, convert older dictionaries to the new shape.
3. **Never rename** an upgrade or weapon `id` or a node `save_id`; old saves would lose that data.
