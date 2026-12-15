# v0.10 SAVE stream notes

Built fast on the owner's request (simplest version that works and is tested). The cuts
are listed below. The full reference is `docs/SAVE_SYSTEM.md`.

## What exists
- **Three save slots.** Slot 1 = `user://savegame.json` (`GameConfig.SAVE_PATH`, so old saves
  and `tests/shots/v09_trailer.gd`'s backup keep working), slots 2 and 3 =
  `user://savegame_2.json` / `_3.json`. `SaveManager.current_slot`; `save_game()`,
  `load_game()`, `has_save()`, `peek_save()`, `patch_run()`, `delete_save()` mean the current
  slot (the last four also take a slot). Dawn autosave, F5, Save & Quit, window close and
  `patch_run` therefore follow the slot without changes in `hud.gd` / `main.gd` / the run code.
- **Last slot remembered** in `settings.cfg` (`[save] slot`), read at start. An empty current
  slot falls back to the slot saved last (`use_best_slot()`).
- **Title screen**: CONTINUE loads the current slot (the second line names the slot when
  several are in use). The button under it is now **SAVE SLOTS** (same node,
  `NewGameButton` / `new_game_button`): a card per slot with CONTINUE / NEW RUN / DELETE
  (`SaveSlotsPanel`). DELETE and NEW RUN over a saved run ask first. Mouse, keyboard, pad.
- **Mid-game saves (format 11)**: the player's place (also indoors) and HP, the neighbor's
  place and HP, MEGA BLUE's HP + rage + summons done (+ `boss_kind` when the brain has that
  property), the wave number + beaten waves, HP / wrecked of every lot (buildings and
  defenses). Both houses were saved already (checked in the test).
- **Two-pass node loading** in SaveManager: `load_data()` before the resumed phase signal,
  optional `load_data_late()` right after every listener handled it. No change in `main.gd`.
- **`tools/run_checks.sh`**: private throw-away user folder by default on Linux
  (`XDG_DATA_HOME` = `mktemp -d`, removed at exit); an explicit `XDG_DATA_HOME` is used as it
  is and kept. `SMOKE_ONLY` passes through. The log file is kept only when a check fails.

## Save fields (version 11)
| Node (`save_id`) | Fields | Pass |
|------|--------|------|
| `player` | `pos`, `room` (path from the player's parent, "" = outdoors), `hp`, `max_hp`, `ko` | early |
| `neighbor` | `pos`, `hp`, `max_hp`, `ko`, `boss_beaten_night`, `boss` {`enraged`, `summons_done`, `pending_summons`, `kind`?} | early (`boss_beaten_night`, `saved_boss_kind`) + late (the rest) |
| `waves` | `night`, `wave`, `cleared`, `active` (only at night with a plan) | late |
| `site_<lot name>` | `hp`, `max_hp`, `wrecked` (only when hurt or wrecked) | early |

`peek_save()` got `slot`, `strikes`, `endless`, `at_night`, `saved_at` on top of the old keys.
Migration 10 -> 11 only stamps the version (a node without data starts the old way).
New numbers (under the `[SAVE]` marker in `game_config.gd`): `SAVE_SLOTS`, `SAVE_SLOT_PATH`,
`SAVE_WAVE_RESUME_DELAY_SEC`, `SAVE_POSITION_MARGIN`. No new signals, sounds or GameState vars.

## Files
- Mine: `scripts/autoload/save_manager.gd`, `tools/run_checks.sh`, `docs/SAVE_SYSTEM.md`,
  `scenes/ui/title_screen/save_slots_panel.gd` (new), `tests/sections/04_save.gd` (new),
  `tests/shots/v10_save.gd` (new), `docs/HOW_TO.md` ("Run the checks").
- Surgical: `scenes/ui/title_screen/title_screen.gd` (slot refresh, `open_slots()`, slot
  handlers, `start_new_run()`), `data/game_config.gd` (marker block + `SAVE_VERSION` 11).
- Appended blocks at the END of other streams' files (marker
  `# --- v0.10 [SAVE] mid-game saves ...`): `player.gd`, `neighbor.gd`, `boss_brain.gd`,
  `wave_director.gd`, `build_site.gd`. Each block has `save_id`, an `_enter_tree()` that joins
  the `saveable` group, and `save_data()` / `load_data()` / `load_data_late()`. No line above
  the block was touched.

## Cuts (not built)
- Single raiders are not restored: the wave that was running starts over in full after
  2.5 s. Waves before it count as beaten (no coins for them).
- The neighbor's knock-out wait and AI state are not saved (knocked out = he starts from
  home, full HP). His rage is not restored quietly: it fires again (with its effects) when
  the restored HP is below the rage mark.
- MEGA BLUE's hulk-out intro plays again after a load; his summoned minions are gone.
- Ammo / magazines, player 2's place, raider HP: not saved.
- No slot copy, no fancy card art (text cards in the title's button style).
- `run_checks.sh` on macOS / Windows: no private folder (see below).
- The quiet load does not tell `RedVillage` / the HUD about wrecked lots by event; the
  militia is still assigned correctly because lots load before the resumed night.

## macOS / Windows (not covered)
Godot 4.7.2 has no command-line option for the user folder and reads `XDG_DATA_HOME` only on
Linux/BSD (checked in the engine source: macOS uses `$HOME/Library/Application Support`,
Windows `%APPDATA%`). A private folder there would mean changing `HOME` / `APPDATA` for the
Godot process. Nothing of that could be run here, so the script only prints that the normal
user folder is used there. Linux was tested both ways (with and without `XDG_DATA_HOME`).

## Gotchas
- Scripted (`-s`) runs: always slot 1, no settings file, `use_best_slot()` does nothing
  (unless a test sets `SaveManager.settings_path`). Tests that write slots 2 / 3 must delete
  them again (`04_save.gd` does).
- `save_game()` leaves out nodes whose `save_data()` is `{}`.
- The wave restore only runs while the director is enabled: tests that want it must have the
  waves on when the world loads (`04_save.gd` un-pauses the Arcade for the load).
- A new run deletes its slot's old save at START (was: overwritten at the first autosave).
- `tests/shots/v10_save.gd` writes and deletes all three slots: give it its own
  `XDG_DATA_HOME`.

## For the lead at the merge
1. The appended blocks define `_enter_tree()` and `save_id` in `player.gd`, `neighbor.gd`,
   `wave_director.gd`, `build_site.gd`. If another stream added the same name, Godot reports a
   duplicate at once: merge the two bodies (mine is one line: `add_to_group("saveable")`).
2. RIVAL's `boss_kind`: stored and set back when `BossBrain` has that property (not testable
   in this branch: no `boss_kind` here). If the kind is chosen when the boss is created, read
   `Neighbor.saved_boss_kind` there (set by the early load, `&""` otherwise) so the same boss
   comes back; setting `boss_kind` after creation only helps if a setter re-applies the look.
   Boss max HP that differs per kind is handled (`hp_from_save` keeps the share).
3. RIVAL's indoor neighbor: a saved spot outside `WALK_AREA` sends him home. If he can be
   inside a room at save time, add his room to `Neighbor.save_data()` like the player's.
4. RAID / ARMS / TOWN things with HP of their own (blue buildings, free walls, traps, the
   snail): they need their own `save_data()` + `saveable` group; `SaveManager.hp_from_save()`
   and `load_data_late()` are there to use.
5. Text to translate (new keys): "SAVE SLOTS", "SLOT %d", "Slot %d", "EMPTY", "WON",
   "No run saved here yet.", "Day %d", "DELETE", "KEEP IT", "DELETE SLOT %d?",
   "NEW RUN IN SLOT %d?", "The run saved here is gone for good: %s". Run
   `python3 tools/i18n.py extract` and the usual steps.
6. Docs I did not touch: `CLAUDE.md` (golden rule 7 and the "shared user://" gotcha: the gate
   now has a private folder on Linux; status line: save format v11), `README.md`,
   `ARCHITECTURE.md` (SaveManager: slots, two passes), `docs/STEAM.md` (Auto-Cloud: add
   `savegame_2.json`, `savegame_3.json`), `CHANGELOG.md`, `DEVLOG.md`, `ROADMAP.md` (the three
   known issues: mid-night load, shared user folder, slots are done).
7. A pre-existing quirk I left alone: on a loaded night the market stall sells carried
   flowers again (`BuildSite._on_night_started` does not check `TimeManager.resuming`).
