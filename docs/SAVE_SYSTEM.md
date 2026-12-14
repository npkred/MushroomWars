# Save system

**File:** `user://savegame.json` (plain JSON, so you can open it in a text editor to debug).

| OS | Real location |
|----|---------------|
| Windows | `%APPDATA%\ShroomFeud\savegame.json` |
| macOS | `~/Library/Application Support/ShroomFeud/savegame.json` |
| Linux | `~/.local/share/ShroomFeud/savegame.json` |

(In Godot: **Project > Open User Data Folder**.) v0.9 uses a fixed folder name
(`application/config/custom_user_dir_name = "ShroomFeud"`), so a rename never moves the
save. Up to v0.8 the files sat in `<data>/godot/app_userdata/Mushroom Wars/`: the `Boot`
autoload copies the json / cfg files from there once (never over newer ones) and writes
`user://migrated.cfg`.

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
  "version": 9,
  "saved_at": "2026-12-13T05:30:00",
  "game_state": { "coins": 40, "flowers": 0, "wood": 12, "day_number": 3,
                  "village": { "VillageSite1": "farmhand_hut", "VillageSite4": "market_stall",
                               "DefenseSite1": "spore_turret" },
                  "village_level": 2,
                  "building_levels": { "VillageSite1": 2 },
                  "villager_jobs": { "farm": 2, "wood": 1, "population": 4 },
                  "upgrade_levels": { "house_walls": 2 },
                  "owned_weapons": ["fists", "sword", "pistol"], "equipped_weapon": "pistol" },
  "time": { "phase": 0, "time_left": 70.0 },
  "progress": { "goals": [ { "kind": "water", "text": "Water 10 plants", "target": 10, "count": 3,
                              "reward": 6, "best": false, "night": false, "done": false }, ... ],
                "swept": false,
                "records": { "best_combo": 14, "golden_flowers": 3, "nights_survived": 2 } },
  "arcade": { "score": 18250, "xp": 40, "level": 4, "perks": ["thicc_stem", "angry_spores", "zoomies"],
              "kos": 3, "pending_perks": 0, "record_at_start": 52000, "best_multiplier": 3.4 },
  "nodes": {
    "red_house":   { "hp": 240, "destroyed": false },
    "blue_house":  { "hp": 230, "destroyed": false },
    "farm_plot_1":    { "spots": [ { "stage": 3, "progress": 4.2, "water": 12.0, "golden": false }, ... 8 entries ] },
    "blue_farm_plot": { "spots": [ ... ] },
    "farm_plot_2": { "spots": [ ... ] },          (extra fields: farm_plot_2..5)
    "tree_Tree4": { "chops": 0, "felled_on_day": 3 },
    "fun": { "range_best": 340, "range_day": 3, "range_rounds_today": 1 }
  }
}
```
Not saved on purpose: character positions, the neighbor's AI state, the current
combo and the night-report tally (a save mid-night scores the night from the load on). On load
everyone starts at their spawn point (outdoors). Helpers are not saved: they
move back into their huts (from `village`), and his minions are re-hired from the formula. Opened chests and naps are not
saved either: they reset with the next phase anyway.
Also not saved (v0.6): the multiplier (a loaded run starts at x1), timed buffs (power-ups),
power-ups lying around, and MEGA BLUE's state (loading a blood-moon night brings him back
fresh). Perk effects that depend on a condition (Berserker) are recomputed.
Not saved (v0.7), rebuilt from `game_state` on load instead:
- `village_level` and `building_levels` are saved; everything that follows from them is not:
  villagers (`RedVillage` refills every bed), hut workers, militia, the blue village level
  (`GameState.get_blue_village_level()` from the day and your level), his huts and villagers.
- Building HP and wrecks: every lot loads at full HP (like a dawn repair).
- Ammo: every gun loads with a full magazine.
- Raid waves: loading a night save plans tonight's waves again from wave 1, spread over the
  night time that is left. Raiders, bullets, casings are gone.
- Supply crates and the loot goblin: a crate dropped before the save is gone; on a mid-day load
  the day's events that are already past are marked done, so nothing fires twice.
- Medals' new lifetime counters (gun KOs, waves, goblins, crates...) live in `user://medals.json`.
Not saved (v0.8): which villager has which job (`RedVillage` hands the saved numbers out by bed
slot again), and what a worker was doing (a claimed spot or tree is free again after a load).
`villager_jobs.population` is the population the numbers were fitted to: when the village has
grown since, the newcomers get a job (`GameState.fit_villager_jobs()`).

Run (v0.9): the top-level `"run"` section holds `grudge`, `nights` (the run's length),
`strikes`, `strike_nights`, `won`, `won_by`, `endless`, `legacy` (the snapshot of the legacy
unlocks the run started with), `bosses` (MEGA BLUEs beaten) and `legacy_paid` (the points
already paid out, so PLAY AGAIN can never pay the same nights twice).
`SaveManager.patch_run(keys)` rewrites just that section of the file at a win or payout.
`peek_save()` also returns `grudge`, `nights` and `won` for the title's CONTINUE line. A run
saved at its victory dawn loads as endless. The session mode (solo / co-op / versus) and
player 2 are not saved.

## Global files (v0.6, not in the save)
Some things belong to the player, not to one run. They live in their own files next to
the save, survive New Game, and are never migrated with `SAVE_VERSION`.

| File | Owner | Contents | Written |
|------|-------|----------|---------|
| `user://medals.json` | `Medals` | `{"version": 1, "unlocked": {id: unix time}, "stats": {lifetime counters}}` | On unlock, at most every 12 s when counters changed, at game over, on quit |
| `user://arcade_records.json` | `Arcade` | `{"high_score", "best_level", "best_day"}` (the title screen reads it) | At dawn (not when resuming), on save, at game over, on window close |
| `user://settings.cfg` | `Audio`, `GameState` (v0.8), `Onboarding`, `Controls`, `Loc` (v0.9) | `[audio] muted, master_volume, music_volume, sfx_volume`; `[gameplay] difficulty`; `[tutorial] enabled, done, step`; `[hints] <id>`; `[controls] keys_<action>, aim_assist, vibration`; `[general] language` | When you change a setting (each owner loads the file first, so the other sections survive) |
| `user://legacy.json` | `Legacy` (v0.9) | `{"version": 1, "points", "earned_total", "unlocked": [ids], "cosmetics_off": [ids], "grudge_unlocked", "best_grudge_won", "runs", "wins", "last_grudge"}` | When points are paid (win, game over) and when you buy or switch an unlock |
| `user://migrated.cfg` | `Boot` (v0.9) | when the old "Mushroom Wars" files were copied over | Once |

Tests and screenshot scripts keep their hands off these: `Arcade.persist` and `Legacy.persist`
turn themselves off in scripted (`-s`) runs (so do `Onboarding`, `Controls` and `Loc` unless a
test points them at its own file), the smoke test sets `Medals.persist = false`, and the audio test points
`Audio.settings_path` at a temporary file. Booting the real game (`tools/run_checks.sh`) does write
them. All runs of the project share `user://` (same folder name), so parallel test runs in
different worktrees clobber each other's save: run the checks alone.

## Version history
| Version | Change | Migration |
|---------|--------|-----------|
| 1 | v0.1.0 format | - |
| 9 | `run` section (grudge, run length, strikes, win, endless, legacy snapshot, payout) | Grudge 0, no strikes, no legacy, not won; `nights = max(RUN_NIGHTS, day reached - 1 + RUN_MIGRATION_MIN_NIGHTS_LEFT)`, so an old save already past night 12 still has its Final Night ahead |
| 8 | `villager_jobs` in `game_state`: how many villagers farm / chop wood by day, and the population that was fitted to | None to convert: a save without `villager_jobs` gives every villager a job (even split, farm first) in `GameState.from_save_dict()` |
| 7 | `village_level` (Town Hall level, 1-5) and `building_levels` (site id -> level) in `game_state`; node `fun` (Target Range record: `range_best`, `range_day`, `range_rounds_today`; missing keys = defaults, so it needed no bump itself) | Adds `village_level: 1` and `building_levels: {}` (old villages start at Town Hall Lv 1 with every building at Lv 1) |
| 6 | `arcade` (score, XP, level, perks, KOs, pending perk picks, high score at run start, best multiplier) | Adds an empty `arcade` (old runs start at level 1, score 0) |
| 5 | `progress` (daily goals, records); `golden` per crop spot | Adds an empty `progress` (goals are rolled fresh); missing `golden` = false |
| 4 | Village: `wood`, `village` (site -> building) in `game_state`; extra fields + trees as nodes | Adds `0` / `{}`; missing fields and trees load as new |
| 3 | Weapons: `owned_weapons`, `equipped_weapon` in `game_state` | Adds `["fists"]` / `"fists"` |
| 2 | Farm plots became 8 spots with water; neighbor plot added | v1 `farm_plot_1 {stage, progress}` is copied to all 8 spots (unwatered) |

## Changing the format safely
1. Bump `GameConfig.SAVE_VERSION`.
2. In `SaveManager._migrate()`, convert older dictionaries to the new shape.
3. **Never rename** an upgrade, weapon (gun) or building `id`, a node `save_id`, or a
   `Tree*` / `VillageSite*` / `DefenseSite*` node (their names are their save keys); old saves
   would lose that data. `GameState.from_save_dict()` drops buildings whose id no longer exists
   and levels of lots that have no building.
