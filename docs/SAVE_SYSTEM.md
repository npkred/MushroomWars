# Save system

**Files:** three save slots (v0.10), plain JSON, so you can open them in a text editor to debug.

| Slot | File |
|------|------|
| 1 | `user://savegame.json` (`GameConfig.SAVE_PATH`: the one file older versions wrote, so old saves are slot 1) |
| 2 | `user://savegame_2.json` (`GameConfig.SAVE_SLOT_PATH % 2`) |
| 3 | `user://savegame_3.json` |

| OS | Real location of `user://` |
|----|---------------|
| Windows | `%APPDATA%\ShroomFeud\` |
| macOS | `~/Library/Application Support/ShroomFeud/` |
| Linux | `~/.local/share/ShroomFeud/` (`$XDG_DATA_HOME/ShroomFeud/` when that variable is set) |

## Slots (v0.10)
- `SaveManager.current_slot` (1..`GameConfig.SAVE_SLOTS`) is the slot this session plays.
  `save_game()`, `load_game()`, `has_save()`, `peek_save()`, `patch_run()` and `delete_save()`
  mean that slot unless they are given one (`has_save(2)`, `peek_save(3)`, `delete_save(2)`).
  So the dawn autosave, F5, Save & Quit, the window-close save and the run's `patch_run`
  all go to the slot you are playing.
- `set_slot(n)` changes it and remembers it in `user://settings.cfg` (`[save] slot`). The
  game starts on the remembered slot. If that slot is empty while another one holds a run,
  the title screen switches to the slot saved last (`use_best_slot()`).
- Title screen: the big button is CONTINUE for the current slot (its second line names the
  slot when more than one is in use). **SAVE SLOTS** under it (the old NEW GAME button) opens
  a card per slot (`scenes/ui/title_screen/save_slots_panel.gd`): night / goal, day, grudge,
  coins, WON or EMPTY, with CONTINUE, NEW RUN and DELETE. DELETE and a NEW RUN over a saved
  run ask first (the question starts on KEEP IT). Mouse, keyboard and gamepad.
- A new run takes its slot at START and deletes that slot's old save right then (before
  v0.10 the old file stayed until the first autosave, so PLAY AGAIN after an early defeat
  loaded the run you had just replaced).
- Medals, records, legacy points and settings are shared by all slots (see "Global files").
- Scripted (`-s`) runs always start on slot 1 and never read or write the real settings
  file (a test points `SaveManager.settings_path` at its own file).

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
  "version": 11,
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
    "fun": { "range_best": 340, "range_day": 3, "range_rounds_today": 1 },
    "player":   { "pos": [2710.0, 640.0], "room": "ShopInterior", "hp": 73, "max_hp": 100, "ko": false },
    "neighbor": { "pos": [1500.0, 800.0], "hp": 610, "max_hp": 1200, "ko": false, "boss_beaten_night": -1,
                  "boss": { "enraged": false, "summons_done": 1, "pending_summons": 1, "kind": "..." } },
    "waves":    { "night": 5, "wave": 2, "cleared": [1], "active": true },
    "site_VillageSite1": { "hp": 55, "max_hp": 60, "wrecked": false },
    "site_DefenseSite2": { "hp": 0, "max_hp": 90, "wrecked": true }
  }
}
```
A node whose `save_data()` is `{}` is left out of the file (lots at full HP, the wave
director by day).

## Loading in the middle of a day or night (v0.10, format 11)
A save can be made at any moment (F5, Save & Quit, closing the window). Loading it puts
you back in that moment:

| What | Restored | Choice made |
|------|----------|-------------|
| Player | Position, the room (`room` = node path from the player's parent, "" = outdoors), HP | Knocked out when saved = you wake up at home with full HP. Ammo is not saved (full magazines). A room that no longer exists = start at home. |
| Neighbor | Position, HP | Knocked out when saved = he starts from home with full HP (his respawn wait is not saved). His AI state is not saved: he marches again from where he stands. A saved spot outside `WALK_AREA` (+ `SAVE_POSITION_MARGIN`) = he starts at home. His rage comes back by itself when the restored HP is below the rage mark. |
| MEGA BLUE | HP, rage, the summons already called, and his `kind` when the `BossBrain` has a `boss_kind` property | Boss HP only goes back onto a boss (and plain HP onto the plain neighbor). A boss beaten that night stays beaten (`boss_beaten_night`). His hulk-out intro plays again; summoned minions are gone. |
| Raid waves | The wave number and which waves are beaten | The wave that was running **starts over in full** `SAVE_WAVE_RESUME_DELAY_SEC` after the load (single raiders, their HP and places are not saved). Beaten waves stay beaten and do not pay again; waves before the restarted one count as beaten. An all-clear night stays quiet. |
| Buildings and defenses | HP and wrecked, per lot (`site_<lot name>`) | Quiet: no wreck / hit events, sounds or toasts on load. By day everything is repaired anyway (dawn repair), so only hurt or wrecked lots are written. If the maximum HP changed since the save (another difficulty), the same share of the new maximum is used (`SaveManager.hp_from_save()`). |
| Both houses | HP and destroyed (since v0.1) | Unchanged. |

How: node data is applied in **two passes**. `load_data()` runs in `Main._ready()` before
`TimeManager.begin()` announces the saved phase (what the phase handlers must already see:
crops, building and house HP, where the player stands). `load_data_late()` (optional) runs
right after every listener handled that resumed `day_started` / `night_started` (what those
handlers would overwrite: the neighbor's HP and place, MEGA BLUE, the wave). SaveManager
connects itself last to the phase signals for that one emit; `main.gd` did not change.

Still not saved on purpose: the neighbor's AI state, the current
combo and the night-report tally (a save mid-night scores the night from the load on).
Helpers are not saved: they
move back into their huts (from `village`), and his minions are re-hired from the formula. Opened chests and naps are not
saved either: they reset with the next phase anyway. Player 2 joins again next to player 1.
Also not saved (v0.6): the multiplier (a loaded run starts at x1), timed buffs (power-ups)
and power-ups lying around. Perk effects that depend on a condition (Berserker) are recomputed.
Not saved (v0.7), rebuilt from `game_state` on load instead:
- `village_level` and `building_levels` are saved; everything that follows from them is not:
  villagers (`RedVillage` refills every bed), hut workers, militia, the blue village level
  (`GameState.get_blue_village_level()` from the day and your level), his huts and villagers.
- Ammo: every gun loads with a full magazine.
- Raiders, bullets, casings are gone after a load (the running wave starts over, see above).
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
them.

## Tests use their own user folder (v0.10)
Every run of the project uses the same `user://` folder name, so two test runs at once (two
worktrees) used to overwrite each other's save. `tools/run_checks.sh` now gives each run a
private, throw-away user folder:
- **Linux**: it sets `XDG_DATA_HOME` to a fresh `mktemp -d` folder (under `$TMPDIR` or `/tmp`)
  and removes it when it ends, pass or fail. Your real saves are never touched.
- **Your own folder**: set `XDG_DATA_HOME` yourself and the script uses it as it is and never
  deletes it (`XDG_DATA_HOME=/some/folder GODOT=... tools/run_checks.sh`).
- **Running Godot by hand** (one section, a screenshot script): do the same yourself, e.g.
  `XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . -s res://tests/smoke_test.gd`.
- **macOS and Windows: not covered.** Godot has no command-line option for the user folder
  and reads `XDG_DATA_HOME` only on Linux/BSD. In the 4.7.2 source the folder comes from
  `$HOME/Library/Application Support` on macOS and from `%APPDATA%` on Windows, so a private
  folder there would mean changing `HOME` / `APPDATA` for the Godot process. That was not
  tried on those systems, so the script leaves them alone and says so: run the checks alone
  there.

## Version history
| Version | Change | Migration |
|---------|--------|-----------|
| 1 | v0.1.0 format | - |
| 11 | Mid-game node state: `nodes.player`, `nodes.neighbor` (+ `boss`), `nodes.waves`, `nodes.site_<lot>`; nodes may have `load_data_late()` | None to convert: a node without data starts the old way (at spawn, full HP, wave 1) |
| 10 | `game_state.extras`: one dictionary per feature (`GameState.get_extra()`) | Adds an empty `extras` |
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
   `Tree*` / `VillageSite*` / `DefenseSite*` node (their names are their save keys, also for
   the lots' HP: `site_<name>`) or a room (`*Interior`, the player's `room`); old saves
   would lose that data. `GameState.from_save_dict()` drops buildings whose id no longer exists
   and levels of lots that have no building.
