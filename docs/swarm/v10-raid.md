# v0.10 RAID stream: they come for your fields; you wreck his village

Brief: `docs/swarm/BRIEF_v10.md`, section "RAID". Test section `tests/sections/73_raid.gd`
(`SMOKE_ONLY=73_raid`, 53 checks), shots `tests/shots/v10_raid.gd` (16 pictures).
Built as the simplest version that works and is tested (owner's "finish fast" rule): the
cuts are listed at the end.

## What exists

- **Field thieves** (`scenes/raid/raid_director.gd` on `Main/Raid`, `thief_job.gd`). From
  night 2, `GameState.get_field_thief_count()` of his minions leave his door
  (`RAID_THIEF_HOME`), one every 6 s (first one 7 s after dusk, none in the last 12 s, only
  while a plant is left and his house stands). A thief is a `summoned` blue minion `Helper`
  (groups `enemy` + `minion` + `field_thief`, so guards / turrets / villagers shoot it like
  any enemy) with a `ThiefJob` in `Helper.night_job`: go to a bloom, bend over it 1.1 s (the
  tell), `CropSpot.steal_bloom()`, after 2 blooms carry the sack home (slower) and vanish:
  the flowers are lost. Every 3rd thief is a stomper (hops 0.75 s on a plant, then
  `trample()`, 3 plants). A thief who finds no blooms tramples instead. One thief per spot.
  He carries a sack (tool sprite); a little bundle bobs over his head once it is full.
- **Knock one out**: he drops what he carries as a `FlowerBundle` pickup
  (`flower_bundle.gd`, magnet + pickup like power-ups, 20 s, also for the co-op buddy):
  `GameState.add_flowers()`. Stopping counts: medal stat, goal, +300 score.
- **One warning per night** (the first thief or field raider): `Events.field_raid_warned`,
  a callout ("FLOWER THIEVES!" / "YOUR FIELDS!") and one `Events.show_message`.
- **Field raiders**: from night 3 a share of every raid wave (25 %, at most 2, only
  `grunt` / `shield`) gets a `FieldRaidJob` in `Raider.field_job`: he walks to your fields,
  stomps 3 plants (the wind-up glow is the tell), then raids as usual. He drops it at once
  when he is hurt, when you (or the buddy) come within 100 px, or when nothing grows. He
  stays a normal raider of his wave: the WaveDirector's counts and its `gone` rule are
  untouched.
- **His huts and his sentry can be wrecked** (`scenes/village/blue_camp/blue_building.gd`,
  class `BlueBuilding`, on `Hut1..7` and `Lv2Sentry`). Health by his village level and the
  difficulty, damage shader + smoke + fire + HP bar like your own buildings. Only at night
  (rules stay in `Combat`: group `blue_building`). At 0 HP: ruin art, no longer solid,
  coins + wood + score, "WRECKED!", `Events.nav_changed`. It stands again at the 2nd dawn
  after the night it fell (a ruin for one whole day and night); dents are repaired at dawn.
  Every hut that fell on an earlier night and is still down takes 1 raider out of tonight's
  waves (max 3; from the biggest wave, never a wave's last raider, a grunt first).
- **Spore Sentry** (`blue_sentry.gd`, class `BlueSentry extends BlueBuilding`, node
  `Lv2Sentry` at (1392, 800), from blue village Lv 2): spots you in his village (0.8 s),
  aims with a laser for 0.9 s (locked for the last 0.25 s: roll then), fires 2 blue bullets
  (`Raider.fire_blue_bullet`, weapon id `blue_spore_sentry`), waits 2.2 s. Range 240 px, and
  only targets east of x 1270, so you can still rob his farm plot in peace.
- **Art by his village level** (`tools/render_v10_raid.py`, ~30 s): `hut_blue_lv2..5`
  (+ `_glow`, `_shadow`), `hut_blue_ruin`, `blue_sentry` (+ glow / shadow),
  `blue_sentry_ruin` in `assets/sprites/village/hd/`; `thief_sack`, `thief_sack_full`,
  `flower_bundle` in `assets/sprites/raid/hd/`. Lv 1 keeps `hut_blue.png`
  (`BlueBuilding.get_art_path()` falls back to lower levels). No layout rerun needed:
  `prop_scatter` blocks props around `Hut*` / `Lv*` children at run time.
- **Tips** (once per run, only while the director is on): the first time you stand near his
  buildings at night, and the first time the sentry aims at you.

Off in scripted runs: `RaidDirector.is_enabled()` is false while `Arcade.paused` unless
`enabled_override = 1` (also `timing_scale`, `start_night(n)`, `spawn_thief(stomper, at)`).
The sentry asks the same switch (`BlueSentry.armed_override`). Wrecking huts works in tests
without the director (plain `take_damage`).

## Contract names

Used exactly as in the brief: `CropSpot.steal_bloom()` / `trample()`,
`Medals.bump("thieves_stopped")` (minion thieves only), `Medals.bump("blue_buildings_wrecked")`,
`Events.progress_made.emit(&"defend_field", 1)` (a thief or a field raider knocked out on the
job), `Events.progress_made.emit(&"wreck_blue", 1)`, `Events.nav_changed` (a hut or the sentry
wrecked, rebuilt, or newly built), `Events.show_message`, `Events.callout`,
`Events.enemy_knocked_out`, `Events.crop_trampled`, `GameState.get_extra(&"raid")`.

## Numbers

All in `data/game_config.gd` under the RAID marker (`RAID_*`); the math in `GameState` under
the RAID marker: `get_field_thief_count(night)`, `get_field_thief_max_hp()`,
`get_field_raider_count(night, wave_size)`, `get_blue_building_max_hp(kind, level)`,
`get_blue_wreck_coins / _wood / _score(kind)`, `get_blue_sentry_damage()`, `get_blue_wrecks()`,
`get_blue_building_damage()`, `is_blue_building_down(id, before_tonight)`,
`wreck_blue_building(id, kind)`, `get_raid_wave_cut(night)`.
Thieves: night 2 = 1, +1 every 3 nights, max 4; EASY -1, HARD / BRUTAL +1; grudge "Angry Mobs"
scales them like the waves. Hut 110 HP (+35 per level), sentry 90 (+30); wreck = 18 / 22 coins
(+4 per level, through `_ko_reward`), 5 / 4 wood, 600 / 700 score. Sentry bullet 5 damage
(+1 per night, enemy damage multiplier).

## Save fields

No `SAVE_VERSION` change. In `GameState.get_extra(&"raid")`:
- `"down"`: building id (node name under BlueCamp) -> `{"until": day, "night": day, "kind"}`
- `"hp"`: building id -> HP left tonight (cleared at dawn)
- `"tips"`: tip ids already shown
Thieves and bundles are not saved (like other summoned minions): after a load mid-night
the thieves already sent are gone and the rest still come.

## New signals (rows for the table in ARCHITECTURE.md)

| Signal | Emitted by | Meaning |
|---|---|---|
| `field_raid_warned(night, thieves)` | RaidDirector | the one warning of the night |
| `field_thief_stopped(world_position, flowers)` | RaidDirector | a thief / field raider knocked out on the job |
| `field_loot_lost(amount)` | RaidDirector | flowers carried home, gone at dawn, or a bundle that faded |
| `field_loot_recovered(amount, world_position)` | FlowerBundle | a dropped bundle picked up |
| `blue_building_health_changed(building_id, current, maximum)` | BlueBuilding | one of his buildings was hit |
| `blue_building_wrecked(building_id, kind, world_position)` | BlueBuilding | it fell |
| `blue_building_rebuilt(building_id, kind)` | BlueBuilding | it stands again |

## Sound cues (all mapped to existing files in `audio.gd` `CUE_SOUNDS`)

`raid_thief_warning` (goblin_laugh), `raid_thief_pick` (harvest), `raid_stomp` (splat),
`raid_bundle_drop` (boing), `raid_bundle_pickup` (shine), `raid_loot_lost` (fun_fail),
`blue_building_wreck` (building_wreck), `blue_building_rebuilt` (building_repair),
`blue_sentry_aim` (minigun_spin). The sentry's shot uses the raider gun sound.
Wished for: a sneaky thief snicker, a bloom being ripped out, a sack thump, a sentry
charge-up and its own "pew", a mushroom hut collapsing.

## Gotchas

- `Hut1..7` and `Lv2Sentry` node names are save keys now (`"down"`, `"hp"`): never rename.
- `BlueBuilding` builds its own missing child nodes; the hut `Body` is on layer 4 while it
  stands and on no layer as a ruin. Decor bodies (tower, fence) are in group `blue_building`
  only so that BLUE bullets pass them; they have no `take_damage`.
- The sentry's bullets are children of `BlueCamp` (y-sorted), not of `YSort`.
- If FARM gives `crop_stolen` / `crop_trampled` their own sounds, my `raid_thief_pick` /
  `raid_stomp` cues play on top: drop one of the two at the merge.
- `steal_bloom()` returns flowers, not blooms: a thief with 2 blooms carries 4 flowers at
  the current yield.
- Blue village Lv 5 needs day 13, so its art only shows in endless play.

## Cuts (left out on purpose, "finish fast")

- Only ONE blue defense kind (the Spore Sentry). The watchtower stays plain decor: not a
  second shooter, not wreckable. No walls or traps.
- No staged rebuild: a ruin simply stands again at the 2nd dawn (no scaffold art, no minion
  hammering on it, no half-built stage). The rebuild time does not depend on his level.
- One loot kind (the flower bundle). Wreck loot is only coins + wood + score.
- A wrecked hut does not take away its minion; it only makes the next raid smaller.
- Hut footprints stay the Lv 1 size at every level (the bigger art overlaps a little).
- Explosions (`Combat.blast`) do not hurt his buildings, only direct hits and bullets.
- Thieves are not saved mid-night; no thief-specific face or outfit (a minion + sack).
- No night-report line and no HUD counter for stolen / recovered flowers (the director
  keeps the numbers: `sent`, `stopped`, `flowers_lost`, `flowers_recovered`, `plants_stomped`).
- The fire on a burning blue hut is as dim at night as on your own buildings (same code).

## Merge steps for the lead

1. One line outside my file list: `scripts/utils/combat.gd`, `can_hit()` got
   `or body.is_in_group("blue_building")`. Needed, hit rules live there.
2. Surgical hooks (each one `var` + one call, nothing in the steering functions):
   `helper.gd` (`night_job`, first lines of `_raid()`), `raider.gd` (`field_job`, in
   `_physics_process` after the knockback block), `wave_director.gd` (`RaidRules.weaken_plan`
   in `start_night()`, `RaidRules.brief_raider` in `spawn_raider()`).
3. `ThiefJob` and `FieldRaidJob` call `_move_to(target, speed, stop_distance) -> bool` and
   `_face(point)` of Helper / Raider: if PATH changed those signatures, adapt the three
   `_move_to` calls (`thief_job.gd` x2, `field_raid_job.gd` x1).
4. Run `python3 tools/i18n.py extract` (new strings; `DISPLAY_NAMES` has `# i18n-text`).
5. Add the signal rows above to `docs/ARCHITECTURE.md`; CHANGELOG / DEVLOG lines.
6. `Lv2Sentry` is a new solid spot at (1392, 800): rerun the prop layout only if a baked
   prop sits there (run-time blocking already covers scattered props).
