# v0.10 DAY: fishing pond, foraging, new perks / medals / goals

Stream notes for the lead. Built in a hurry on the owner's request ("finish fast"): the
simplest version of each item that works and is tested. Cuts are listed at the end.

## What exists

### The fishing pond (`scenes/day/pond/`)
- `scenes/day/day_activities.tscn` (the DAY slot, `Overworld/YSort/DayActivities`) now has
  the script `day_activities.gd` and the child `Pond` at **(880, 560)**, the place the brief
  suggested (not moved). It is free there: only decor props stood on it. The way around
  it stays open on the south side (the test checks that (880, 640), (730, 590) and
  (1030, 590) are not solid); the 12 px lane north of it (y 500..512) is closed.
- `pond.gd`: water sprite flat on the ground (z -10), 9 swaying cattail clumps, a solid
  `Body` on physics layer 4 (bit 8): an ellipse 216 x 96 px minus the dock (40 x 36 px
  notch on the south side), so you can walk out on the planks. Emits `Events.nav_changed`
  once the footprint exists. Decor props inside the water are hidden at runtime (hidden,
  not freed: the prop count test still holds). Group `pond`, `get_center()`.
- `fishing.gd` (`Pond/FishingSpot`, an interactable, group `fishing_spot`): stand on the
  dock (`FISH_REACH` 46 px), press or hold E.
  CAST 0.7 s -> WAIT 3.2..6.4 s (`GameState.get_fish_bite_wait()`) -> BITE: the timing bar
  (`fishing_meter.gd`, canvas layer 3, bottom centre) with a marker sweeping to and fro;
  a fresh press of E strikes. In the zone = caught, in its gold middle (32%) = a BIG one
  (x1.5 coins), outside or after 3.2 s = it got away -> REEL 0.6 s. One catch: 4.5..10.9 s.
- 7 things can bite (`GameConfig.FISH_KINDS`, weights): Minnow 3 coins, Perch 5, Carp 9,
  Pike 16, Golden Koi 40, Old Boot 1, Sunken Treasure 30. Rarer = narrower zone, faster
  marker. Pay grows 8% per day. A catch pays at once: coins, coin burst, float text, cue.
- By day only ("The fish don't bite at night"). Walking away (30 px), a knock-out or
  nightfall brings the line in. Inert while the tutorial runs. Player 1 only.
- Saved: only the catch log, `GameState.get_extra(&"day")["fish_log"] = {kind: count}`.

### Foraging (`scenes/day/forage/forage_spot.gd`, placed by `day_activities.gd`)
- At dawn 6..8 spots appear inside `GameConfig.FORAGE_AREA` on open grass
  (`Terrain.is_open_grass`), with nothing solid, no character and nothing usable within
  34 px, at least 170 px apart. Kinds: berries (4 coins, 5 HP), herbs (2 coins, 15 HP),
  acorns (1 coin, 3 wood), truffle (25 coins, rare, at most 1 a day). No mushrooms.
- E picks a spot (0.3 s). Healing only when hurt. Coins grow 8% per day.
- Saved for the current day in `GameState.get_extra(&"day")`: `"forage_day": int`,
  `"forage": [[kind, x, y, picked], ...]`. A loaded game shows the same spots; unpicked
  ones stay through the night and go at the next dawn.
- None while the tutorial runs (they appear when it ends). Off in scripted runs
  (`Arcade.paused`) unless `forage_enabled_override = 1`; `forage_seed_override` pins the
  layout. Group `day_activities`.

### Upgrades (shop, hero tab; registered under my marker in `upgrade_catalog.gd`)
- `day_fishing_rod` "Lucky Rod" (3 levels, 30 coins x1.8): bites 10% sooner and catches
  pay 10% more per level.
- `day_basket` "Forage Basket" (3 levels, 25 coins x1.8): forage spots give 25% more per
  level. Neither has an icon (the shop shows its generic star).

### Catalogs
- Perks: 14 new (51 total), 3 of them special (effects in `perk_effects.gd`).
- Medals: 24 new (90 total), 18 new badge PNGs. `tools/make_medal_art.py` got 6 new
  emblems (fish, boot, basket, drop, trap, snail), copies of the v0.7 emblems (it can now
  redraw every badge; checked: existing badges come out identical) and `--missing`.
- Daily goals: 6 new kinds.

### Art
`python3 tools/render_v10_day.py` (about 15 s, deterministic) writes
`assets/sprites/day/hd/`: `pond.png`, `reeds_a.png`, `reeds_b.png`, `bobber.png`,
`forage_berries.png`, `forage_herbs.png`, `forage_acorns.png`, `forage_truffle.png`
(2x, shown at 0.5; PNG centre = the spot it stands on). `--preview DIR` writes a sheet.
The dock's place is in both `pond.gd` (`DOCK_RECT`) and the tool (`DOCK_*`): keep in sync.

### Tests and shots
- `tests/sections/34_day.gd`: 70 checks (pond, fishing, numbers, foraging, tutorial and
  night, perk effects, catalog coverage).
- `tests/shots/v10_day.gd`: 8 pictures (pond, line out, timing bar, BIG catch, forage
  kinds, a dawn roll, a pick, the pond at night).

## Contract names

### Provided by DAY
| Kind | Name | Where |
| --- | --- | --- |
| `Medals.bump` | `fish_caught`, `big_fish` | `fishing.gd`, per real fish (not boot / treasure) |
| `Medals.bump` | `forage_found` | `forage_spot.gd` |
| `progress_made` | `&"fish"`, `&"forage"` | same places, amount 1 |
| `Arcade.modify` | `fish_bite_time`, `forage_reward` | `GameState.get_fish_bite_wait()`, `get_forage_reward()` |
| my own extras | stats `boots_caught`, `treasures_caught`, `truffles_found`, `fish_kinds` (record_best); modifier `fish_zone` | not in the brief's table |

### New signals (rows for `docs/ARCHITECTURE.md`)
| Signal | Emitted by | Meaning |
| --- | --- | --- |
| `fish_caught(kind, coins, big, world_position)` | `fishing.gd` | something was landed (also a boot or the treasure) |
| `fishing_changed(phase)` | `fishing.gd` | `&"cast"`, `&"wait"`, `&"bite"`, `&"catch"`, `&"miss"`, `&"idle"` |
| `forage_picked(kind, world_position, by)` | `forage_spot.gd` | a forage spot was picked by `by` |
| `forage_rolled(count)` | `day_activities.gd` | today's spots were placed |

### New cues (`audio.gd` `CUE_SOUNDS`, existing sounds only)
`fish_plop` (water), `fish_bite` (boing), `fish_catch` (coin), `fish_big` (golden),
`fish_miss` (fun_fail), `fish_junk` (splat), `fish_treasure` (crate_open), `forage_pick`
(harvest), `forage_truffle` (shine). Own sounds would be nice: a plop, a reel, a splash.

### New `GameState` functions (under my marker)
`get_fish_bite_wait(roll)`, `get_fish_coins(kind, big, day)`, `get_fish_zone(kind)`,
`get_fish_meter_speed(kind)`, `get_forage_reward(kind, day) -> {coins, wood, heal}`.

## Which catalog entry depends on which name

Check after the merge: an entry whose name nobody reports is dead (a perk that does
nothing, a medal or goal that can never be finished).

### Perks -> `Arcade.modify` name
| Perk | Name | Stream | What I assumed |
| --- | --- | --- | --- |
| `bottomless_can` | `can_capacity` | FARM | adds 4 pours per stack (max 3) |
| `rain_dance` | `sprinkler_speed` | FARM | x1.3, higher = faster |
| `smelly_bait` | `fish_bite_time` | DAY | x0.75 seconds |
| `truffle_nose` | `forage_reward` | DAY | x1.3 |
| `steady_hands` | `fish_zone` | DAY (own name) | x1.35 zone width |
| `hoarder` | `chest_capacity` | HOME | adds 20 flowers per stack |
| `nasty_surprise` | `trap_damage` | ARMS | x1.3 |
| `deep_quiver` | `arrow_capacity` | ARMS | adds 6 arrows per stack |
| `town_darling` | `quest_reward` | TOWN | x1.25 |
| `fish_fry`, `golden_hook` | `Events.fish_caught` | DAY | special perks |
| `pack_rat` | `Events.forage_picked` | DAY | special perk |
| `early_bird`, `heavy_hitter` | old stats only | - | - |

Perk cards have no "do you have this feature" filter: a trap perk can be offered before
the player owns a trap.

### Medals -> `Medals.bump` stat
| Medal | Stat | Stream |
| --- | --- | --- |
| `rare_flowers_50` | `rare_flowers` (50) | FARM |
| `well_25` | `well_refills` (25) | FARM |
| `sprinkler_200` | `sprinkler_waters` (200) | FARM |
| `first_fish`, `fish_50` | `fish_caught` (1, 50) | DAY |
| `big_fish_10` | `big_fish` (10) | DAY |
| `forage_10`, `forage_150` | `forage_found` (10, 150) | DAY |
| `fish_kinds`, `treasure`, `old_boots`, `truffles_5` | `fish_kinds`, `treasures_caught`, `boots_caught`, `truffles_found` | DAY (own) |
| `furniture_8` | `furniture_bought` (8) | HOME |
| `chest_200` | `chest_flowers_stored` (200) | HOME |
| `thieves_20` | `thieves_stopped` (20) | RAID |
| `wreck_15` | `blue_buildings_wrecked` (15) | RAID |
| `ambush_3` | `ambushes_won` (3) | RIVAL |
| `new_bosses_3` | `new_bosses_beaten` (3) | RIVAL |
| `traps_50` | `traps_sprung` (50) | ARMS |
| `walls_30` | `walls_placed` (30) | ARMS |
| `snail_25` | `snail_kos` (25) | ARMS |
| `arrows_200` | `arrows_crafted` (200) | ARMS |
| `quests_15` | `quests_done` (15) | TOWN |
| `town_buys_10` | `town_purchases` (10) | TOWN |

### Daily goals -> `progress_made` kind
| Goal | Kind | Stream | From day, `needs` |
| --- | --- | --- | --- |
| "Catch %d fish at the pond" | `fish` | DAY | day 2 |
| "Forage %d wild plants" | `forage` | DAY | day 2 |
| "Finish a quest for the town" | `quest` | TOWN | day 3, `quests` |
| "Stop %d flower thieves" (night) | `defend_field` | RAID | day 2, `minions` |
| "Catch %d enemies in your traps" (night) | `trap` | ARMS | day 3, `traps` |
| "Wreck %d of his buildings" (night) | `wreck_blue` | RAID | day 3, `blue_village` |

## Merge steps for the lead

1. `tests/sections/50_arcade.gd`: besides the count lines I changed ONE more line, the
   known-stats check (`... or stat in catalog.V10_STATS`). The new modifier names are in
   `PerkCatalog.V10_STATS`, because `Arcade.STATS` is in `arcade.gd` (not mine). Either
   keep it, or add the 9 names to `Arcade.STATS` and put the old line back.
2. `Progress._is_available()` does not know the `needs` values `quests`, `traps` and
   `blue_village` (unknown = available). So the `quest`, `trap` and `wreck_blue` goals can
   come up from day 3 even if the player has no quest board, no trap, or nothing to
   wreck. Add three arms there (TOWN, ARMS, RAID know the conditions).
3. Co-op: add `"forage_spot.gd"` to `Buddy.USABLE_SCRIPTS` (`scenes/coop/buddy/buddy.gd`)
   so player 2 can pick forage spots. Fishing is player 1 only.
4. Run `python3 tools/i18n.py extract` etc.: new strings in the perks, medals, goals,
   upgrades, `fishing.gd`, `fishing_meter.gd`, `forage_spot.gd`, `perk_effects.gd`.
5. Optional: rerun the prop layout with the pond as a blocker (now the props in the water
   are hidden at runtime), and paint a wet bank into the terrain mask.
6. Nav: the pond is one more solid on layer 4. The dock notch is a small pocket where a
   character without path finding can get caught for a moment.
7. `sprinkler_speed`: I read FARM's code as "higher = faster". If it turns out to be a
   time, change `rain_dance` to x0.77.
8. Split screen: the timing bar sits bottom centre of the whole screen.
9. `make_medal_art.py`: run with `--missing` after adding badges.
10. Test order trap (found by the gate, not a DAY bug): `NightGlow.canvas_tint()`
    (`scenes/buildings/common/night_glow.gd`) does not look for the `CanvasModulate` again
    for 30 frames after a lookup, also when the scene was changed in between. A test
    section that ends within 30 frames of nightfall makes the next section start with a
    WHITE tint, and `40_vs` ("same area: no tint correction") fails. `34_day` now waits 40
    frames at its end. Other new sections that end at night may need the same, or reset
    `_tint_retry_frame` when the cached node is gone.

## Cut (the owner asked for speed)

- The pond does not refill FARM's watering can and is not in the `water_source` group.
- No night art (no glow, no moon glints), no water shader, no jumping fish.
- No pictures of the fish, boot or treasure, no rod sprite: the rod and line are
  `Line2D`s, a catch shows as float text + coin burst.
- No "something special" forage find besides the truffle. Forage spots do not sparkle:
  among the meadow decor they can be easy to miss (worth a twinkle later).
- No icons for the two upgrades; the new perks reuse existing perk icons.
- Fishing for player 2.
- Only one screenshot pass. Seen there and left alone: the blue house's HP bar is drawn
  just under the end of the dock.
- Kept although on the "cut first" list, because they were done and tested when the
  message came: the boot and the treasure (with their two medals) and the six new medal
  emblems.
