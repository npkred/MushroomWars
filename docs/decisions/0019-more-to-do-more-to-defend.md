# 0019: v0.10 "More to do, more to defend": one build for the whole idea list

Date: 2026-12-15. Status: accepted.

## Context
The owner pasted the roadmap's idea list, the "Later" list and the known issues as the order:
fifteen ideas, three "later" items, nine known issues. Later the owner asked for speed (usage
was running out).

## Decisions
1. **Nine streams on a contract-first groundwork commit** (FARM, DAY, HOME, RAID, RIVAL, ARMS,
   TOWN, SAVE, PATH; brief `docs/swarm/BRIEF_v10.md`). Same pattern as 0013 / 0015 / 0018.
2. **Not built**: online play (it means rewriting how the game keeps its state; Steam Remote
   Play Together covers two players) and real recorded sounds (nothing here can record).
3. **Flowers stay one counter.** Flower kinds differ in cost, time, thirst, yield and one twist;
   `GameState.flowers` stays the one sellable number, so the shop, goals, chest and market did
   not need a second currency.
4. **Per-feature saved state lives in `GameState.extras`** (`get_extra(&"farm")` ...), save
   format v10. Streams never bump `SAVE_VERSION`; only SAVE did (v11, the mid-night state).
   A missing key always means "default", so old saves need no per-feature migration.
5. **`Nav` is an autoload with a stub first.** The contract (`next_point`, `is_walkable`,
   `nearest_walkable`, `request_rebuild`, `Events.nav_changed`) shipped in the groundwork with
   straight-line answers, so eight streams could call it while PATH built the real grid.
6. **Shared files are edited only below per-stream markers; files with several editors get
   one rule each** (PATH: only the steering function body; SAVE: only append at the end; RAID /
   ARMS: new functions hooked in with one call). Result: nine merges, no conflict.
7. **No stream edits the HUD, the menus, `main.tscn` or `overworld.tscn`.** Each got a scene
   slot (`Overworld/YSort/FarmWorks`, `DayActivities`, `ArmsField`, `TownArea`, `Main/Raid`,
   `Main/Rival`) and builds its own HUD widget on its own CanvasLayer 3 in an allotted region.
8. **The town is a room in the same world** at x 6600 (decision 0007 again).
9. **"Simplest version that works" after the owner asked for speed**: one core list per stream,
   one screenshot pass, the gate once, work in progress committed after every step, and each
   stream merged, gated and pushed as it finished. Cuts are listed in each stream's notes and
   in ROADMAP "v0.10.x".

## Consequences
- Every v0.10 number is a first guess; nothing was balanced by play.
- Scripted runs stay deterministic because every timed or random extra is off while
  `Arcade.paused` unless its own override is set (list in `CLAUDE.md`).
- Sounds are existing files mapped to new cues.
