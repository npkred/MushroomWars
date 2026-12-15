# v0.10 RIVAL: a neighbor who learns, hunts you indoors, and brings new bosses

Tests: `tests/sections/15_rival.gd` (`SMOKE_ONLY=15_rival`). Screenshots:
`tests/shots/v10_rival.gd` (second argument `boss` = only the blood moon part).
Numbers: `data/game_config.gd`, block `[RIVAL]`. Math: `GameState`, block `[RIVAL]`.

## What exists

**His purse** (`GameState.get_extra(&"rival")`, saved with the game). He earns coins each
night: pocket money at nightfall, 2 per flower he picks on his own plot, 4 per flower his
side steals from you (`Events.crop_stolen`), 0.2 per HP of damage to you or your Town
Hall. Caps: 16 a night from damage, 36 a night in all (+3 per night). A knock-out at
night costs him 20% of the purse. At dawn (from day 2) he buys ONE upgrade (BRUTAL: two)
in a fixed order, starting after the last one he bought:

| id | name | per level | max | cost (+ step) |
|---|---|---|---|---|
| `toughness` | Thick Cap | +8% health | 4 | 30 (+14) |
| `strength` | Heavy Fists | +6% damage | 4 | 32 (+14) |
| `trick` | Flower Snack, then Twin Bombs | a new trick | 2 | 40 (+26) |
| `speed` | Quick Feet | +5% walk speed | 3 | 28 (+16) |
| `minions` | Hired Thugs | +1 thug at night | 2 | 44 (+30) |

The player is told 4 seconds after dawn: "The neighbor went shopping: Thick Cap (+8%
health)" (`Events.show_message`, cue `rival_bought`), and `Events.rival_upgrade_bought`
fires. Health, damage and speed go through the [DUEL] derived stats
(`get_neighbor_max_hp()`, `get_neighbor_damage()`, new `get_neighbor_speed()`), so
difficulty, grudge and blood moon multiply on top.

- *Flower Snack*: once per life, below 35% health, he stops and munches for 1.3 s (green
  tint, "MUNCH! MUNCH!"), then heals 25%. Any hit stops it.
- *Twin Bombs*: after a spore bomb his AI throws a second, quicker one that lands at
  least 110 px from the first. Each has its ring.
- *Hired Thugs*: summoned minions next to his home at nightfall (no respawn, gone at dawn).

**He tramples your flowers** (`GameConfig.NEIGHBOR_TRAMPLES_FLOWERS`, default on). From
night 2, NORMAL: one trip a night of up to 3 plants (EASY none, HARD 1 x 4, BRUTAL 2 x 5),
at 30% (and 65%) of the night, when he is not busy with you. A message warns you. At each
plant: a red ring on it and a hop (0.75 s, the tell), then `CropSpot.trample(him)`. Any
hit calls the whole trip off. A trip gives up after 22 s of walking (jammed).

**Indoors.** At night he follows you into `RedHouseInterior`, `ShopInterior` and
`BlueHouseInterior`: at once if he saw you go in (he was chasing you or stood within 340 px
of the door), else after 9 s (EASY 14, HARD 7, BRUTAL 5). He walks to the door and bangs
on it for 1.6 s first (the door slab rattles in the doorway, "BANG!", a message; his own
house 0.8 s), bursts in, fights with his melee, combos and dodge roll (no gun, bombs or
lunge in a room), and comes out 0.9 s after you leave. While a menu is open he waits at
the door. `Neighbor.current_interior` says where he is; `Neighbor.get_walk_rect()` is his
walk area. Indoors he moves with `NeighborSchemes._walk_in_room()` (it asks
`Nav.next_point()`), never with `_move_toward()`.

**The ambush.** From night 2, with 30% chance (HARD 40%, BRUTAL 50%, never EASY or a
blood moon) he slips into his own house at dusk and hides (he can't be hit). You are told
("...It's very quiet in there...") and his door's prompt changes. Nobody comes for 40% of
the night: he walks out and marches. Hit his house: he storms out. Go in: when you come
within 150 px of his hiding place (the table), loot the chest or wait 4.5 s, the table
rattles and eyes show for 0.9 s (the tell), then he pounces on the spot where you stood
(a ring marks it, 0.55 s). Knock him out in that fight: `Medals.bump("ambushes_won")`,
+20 coins on top of the KO reward.

**Bosses.** `BossBrain.boss_kind: StringName` (`&"mega_blue"`, `&"mega_mold"`; a setter:
setting it after `_ready`, as a loaded save does, swaps the look and the move set).
`BossBrain.extra_moves` holds the learned moves. Every blood moon after the first adds one
(`GameState.get_boss_extra_moves()`):
- **leap**: a ring follows you for 55% of the 1.1 s tell, then locks; he lands on it
  0.5 s later (15 damage x the boss rules, knockback).
- **barrage**: he leans back under "SPORE BARRAGE!" for 0.7 s, then lobs 4 spore bombs
  (the first at you, the rest around you), each with its own ring and fuse.

Every second blood moon (never the Final Night) the variant **MEGA MOLD** comes instead
(`GameState.get_boss_kind()`): own sheet `boss_mega_mold.png`, 15% slower on his feet,
20% less time between his moves, always knows the barrage. A plain 12-night run: night 5 MEGA BLUE,
night 10 MEGA MOLD (leap + barrage), night 12 MEGA BLUE with both moves. Beating a variant
or a MEGA BLUE with a learned move bumps `Medals.bump("new_bosses_beaten")`.

**Versus.** While `Neighbor.is_piloted()`: no scheme starts, a running one is cancelled,
no Twin Bombs, no snack. (No MEGA BLUE in versus was already the v0.9 rule.)

## Files

- `scenes/rival/rival_director.gd` + `.tscn` (`Main/Rival`, class `RivalDirector`, group
  `rival_director`): the purse income, the dawn shopping, WHEN a scheme starts, thugs.
- `scenes/characters/neighbor/neighbor_schemes.gd` (class `NeighborSchemes`, child
  "Schemes" of the Neighbor, made in code like "Duel"): HOW a scheme plays out.
  `Neighbor._physics_process` calls `schemes.physics_step(delta)` before its own state
  machine. API: `start_trample(spots)`, `follow_into(room, knock_sec)`,
  `start_lurk(room, wait_sec)`, `cancel()`, `is_busy()`, `is_hidden()`, `get_scheme_name()`.
- `scenes/rival/door_knock.gd`, `ambush_tell.gd`, `room_ko.gd`: the tells and the indoor KO.
- `scenes/mayhem/boss/boss_brain.gd`: kinds, leap, barrage (section "v0.10 [RIVAL]").
- `tools/render_characters.py`: one new entry `boss_mega_mold` (sheet rendered with
  `python3 tools/render_characters.py --only boss_mega_mold`).

## Contract names

Used: `CropSpot.trample(by)`, `Events.crop_stolen(pos, team, amount)`,
`Medals.bump("ambushes_won")`, `Medals.bump("new_bosses_beaten")`, `Nav.next_point()`.
Provided: `BossBrain.boss_kind`, `GameConfig.NEIGHBOR_TRAMPLES_FLOWERS`, and two signals
(they need a row in `docs/ARCHITECTURE.md`):

| signal | when |
|---|---|
| `Events.rival_upgrade_bought(upgrade_id: StringName, level: int)` | he bought one level at dawn |
| `Events.rival_scheme(kind: StringName, world_position: Vector2)` | a beat of a scheme: `trample_trip`, `trample_windup`, `trample`, `trample_over`, `door_knock`, `door_burst`, `door_leave`, `lurk`, `lurk_over`, `ambush_tell`, `ambush`, `ambush_won`, `snack_start`, `snack`, `twin_bomb`, `thugs`, `farm_harvest`, `purse_lost` |

Saved state, all in `get_extra(&"rival")`: `coins` (float), `levels` {id: level}, `last`
(id of the last purchase), `bought` [{day, id, level}], `income` {source: coins} of this
night, `income_night`, `last_income`. No `SAVE_VERSION` change. For a "what he bought"
list: `GameState.get_rival_purchases()`, `get_rival_upgrade_name(id, level)`,
`get_rival_upgrade_text(id, level)`, `get_rival_coins()`, `get_rival_last_income()`.

Tests, shots and the trailer: `Main/Rival` and the boss calendar only run in the real game
(`GameState.is_rival_live()`: not while `Arcade.paused`, and never in a scripted `-s` run,
so shot and trailer scripts that unpause the arcade layer play as before). A script that
wants them sets `RivalDirector.enabled_override = 1` (0 = off),
`GameState.rival_boss_kind_override` and `GameState.rival_boss_moves_override`. Also
`ambush_chance_override` and `announce_delay_override`. The calendar without those rules:
`GameState.get_boss_kind_for(night)`, `get_boss_extra_move_count_for(night)`.

## Cuts (asked to finish fast)

- **No place to look up his purchases.** Only the dawn message. The data is there (see
  above) for the night report or the Town Hall board.
- Bosses: two new moves (leap, barrage), not a third; MEGA MOLD has no move of his own
  (mold pools were dropped). The leap reuses the slam's ring script.
- Losing coins when you loot his chest: dropped.
- No glinting eyes at his door while he lurks: the message and the door prompt say it.
- No "HidingSpot" marker in `blue_house_interior.tscn`: the spot is
  `GameConfig.RIVAL_AMBUSH_HIDING_SPOT` (a marker of that name would be used if added).
  `interior.gd` and `blue_house_interior.tscn` are unchanged.
- No new sounds: every cue maps to an existing sound file (`CUE_SOUNDS` rows in audio.gd).
- Not tested by a section: the 9 s patience path, a neighbor loaded from a save inside a
  room (`NeighborSchemes._find_room()` covers it), co-op with a buddy indoors (he only
  follows player 1).

## Merge steps and things to know

1. Edits outside my folders: `data/game_config.gd`, `scripts/autoload/game_state.gd`,
   `events.gd`, `audio.gd` (all under the `[RIVAL]` markers), two one-line edits in the
   [DUEL] stats (`get_neighbor_max_hp()`, `get_neighbor_damage()`), and
   `scenes/world/door/door.gd` (`prompt_override`, 6 lines).
2. `neighbor.gd`: `_move_toward()` is untouched and my section sits before the gun
   section, away from the end of the file. `_speed()` now reads
   `GameState.get_neighbor_speed()`. Same for `boss_brain.gd` (section before "Summon").
3. HOME: he now enters the red house at night. If the house must stay safe, take
   `&"RedHouseInterior"` out of `RivalDirector.FOLLOW_ROOMS`.
4. Mayhem (not mine): `boss_bar.gd` writes "MEGA BLUE" itself, so `BossBrain.sync_bar_name()`
   patches the label for a variant. A name property on the bar would be cleaner.
   `ko_ragdoll.gd` and `powerup.gd` keep to the outdoor walk area: an indoor KO is shown by
   `room_ko.gd` and its drops are moved to the room's doorstep. The new `mayhem_cue` kinds
   (`leap_windup`, `leap`, `barrage_windup`, `barrage`) have no `MAYHEM_SOUNDS` row; their
   sounds come from `sfx_cue` rows.
5. Text: run `python3 tools/i18n.py extract`. New strings are in `rival_director.gd`,
   `neighbor_schemes.gd`, `neighbor.gd`, `boss_brain.gd` and, as data, in
   `GameConfig.RIVAL_UPGRADES` (name, text), `RIVAL_TRICK_NAMES`, `RIVAL_TRICK_TEXTS`,
   `RIVAL_BOSS_NAMES`, `RIVAL_BOSS_MOVE_TEXTS` (shown through `tr()`).
6. `docs/ARCHITECTURE.md`: the two signals above, `Main/Rival`, the "Schemes" child.
   `CLAUDE.md` gotchas worth a line: he can be in a room (`Neighbor.current_interior`);
   `Main/Rival` and the boss calendar are off while `Arcade.paused` and in every scripted
   run unless their overrides are set; `BossBrain.boss_kind`.
7. A v0.10 screenshot tour or trailer that should show his schemes or the new bosses has
   to switch them on (the overrides above): on their own they stay off there.
8. Balance to watch in playtests: his purse (about one upgrade a night at most) and the
   ambush chance.
