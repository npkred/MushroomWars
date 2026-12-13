# 0015. Villages, guns and raid waves: the village level gates everything
Date: 2026-12-13    Status: accepted

## Context
The user asked for v0.7: "make the game progression faster. Add more fun shit to do.
Also upgrade the menus and shop ui. I would like for days and nights to be shorter.
I also want to make it more like small mushroom villages rather than single man
operations. Maybe we can do a upgrade your base style game where you also get to
fight. Add guns and make it badass."

Until v0.6 the player was one mushroom with a few helpers, the night was one
neighbor (plus minions) walking at the house, and the only ranged weapon was the bow.
The loop was slow: 2 min days, 75 s nights, 10 s growth stages, cheap rewards. A base
builder with guns touches almost every system, so it was built like v0.6: one
groundwork commit by the lead, then seven streams in parallel (decision 0013).

## Decision
- **Faster loop, set in the groundwork.** Days 70 s, nights 50 s, growth 5 s per stage,
  water lasts 10 s, flowers sell for 5, start with 60 coins, bigger KO / raid / chest
  rewards, cheaper early upgrades (lower cost multipliers), quicker XP, shorter respawns.
  Numbers in `data/game_config.gd`, reasons in `docs/BALANCING.md`.
- **The red house is the Town Hall, its level is the village level (1-5).** One number
  gates guns (`WeaponData.unlock_village_level`), buildings
  (`BuildingData.unlock_village_level`), lots (`BuildSite.unlock_level`) and building
  levels (a building can't outgrow the Town Hall). All checks live in
  `GameState.get_*_problem()`, which return "" or the reason the UI shows. That gives
  "something new to unlock every day or two" from one table.
- **Guns are weapon data, not a new system.** `WeaponData.Kind.GUN` with magazine,
  reload, pellets, spread, pierce, explosion, recoil, spin-up and a rig (grip, muzzle,
  eject written by `tools/render_guns.py`). Damage goes through
  `GameState.get_gun_damage()` (Muscles +10% per level for guns, Arcade stats).
- **One `Bullet` scene for both teams.** Player guns, armed villagers, turrets, raider
  gunners and the neighbor's blaster all call `Bullet.spawn(..., team)`. A bullet
  ray-casts each physics frame at feet level (drawn 26 px higher), with a fat lane so
  y-sorted targets are hittable; the team picks the mask. Hit rules stay in `Combat`
  (`try_hit`, plus `try_hit_red` for the blue side and `try_hit_defense`).
- **Raid waves have one owner**: `WaveDirector` at `Main/Waves` plans 2-4 waves per
  night from the night number, the blue village level and the blood moon, spawns
  `Raider`s at the east edge and pays wave/all-waves bonuses. The neighbor and his
  minions keep their own AI on top.
- **Buildings got levels and HP; defenses are buildings.** Turrets, barricades,
  mortars and Tesla Shrooms are `BuildingData` with `lot_kind = &"defense"`, built on
  dedicated `DefenseSite*` lots, with a `scene_path` scene that extends `DefenseBase`.
  Village and defense lots share `BuildSite`, the build menu, levels, HP, wrecking
  and the free repair at dawn.
- **Day targets for guns**: guns only hurt `enemy` at night, but anything in the new
  `any_time_target` group (crates, the loot goblin, range targets) can be shot by day.
- **Sounds are cues.** Gameplay emits `Events.gun_fired(id, pos, team)` and
  `Events.sfx_cue(kind, pos)`; `audio.gd` maps them (`GUN_SOUNDS`, `CUE_SOUNDS`).
  Explosions are one event, `Events.explosion`, drawn by `GunWorldFx`.
- **Player-only feel**: screen shake, hit-stop and `player_hit_landed` (score, combo)
  only when `Combat.is_player(attacker)`, so turrets and villagers firing all night
  don't shake the screen or farm score.
- Save format v7 adds only `village_level` and `building_levels`. Villagers, raiders,
  building HP, ammo and wave progress are rebuilt, not saved.

## Consequences
- Seven branches merged with two conflicts, both in append-only places
  (`BuildingCatalog.PATHS`, new functions at the end of `combat.gd`), fixed by keeping
  both sides. The lead's integration fixed a few cross-stream bugs (hotbar keys, a
  doubled KO sound, `Fx.float_text` scale order, gun damage shown in the UI, a test that
  waited frames instead of seconds).
- Adding a gun, defense, raider kind, building level or lot is mostly data plus a
  renderer entry (`docs/HOW_TO.md`).
- More things fight at night: the smoke test grew to several minutes (timeout 420 s;
  `SMOKE_ONLY=<part of a file name>` runs only matching sections), and waves/fun pause under `Arcade.paused` in tests.
- Open after the merge (in `docs/ROADMAP.md`): gun-shot detection in `Progress` /
  `Medals` / Target Range compares the player's feet with the muzzle, some explosions
  are drawn twice, defense-KO credit for medals, and a real balance pass with waves.
