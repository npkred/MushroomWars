# v0.12 WILD: the meadow is alive (mining, creatures, the mine, the ruins)

Stream notes for the lead. Branch: the WILD worktree branch. Everything lives in the slot
`Overworld/YSort/Wild` (`scenes/wild/wild_area.tscn` + `wild_area.gd`), which builds the
rest in code.

## What is in

### Mining and cutting (`scenes/wild/wild_node.gd`, class `WildNode`)
- 18 things in the east meadow (`GameConfig.WILD_MEADOW_NODES`): 7 rocks, 4 ore veins, 1 crystal
  cluster, 6 fiber reeds. Hold E (any weapon in hand; the swing uses the axe action). The last
  swing breaks it and puts the loot in the bag.
- Numbers per kind in `GameConfig.WILD_NODE_KINDS`:

  | kind | swings | gives | bonus | back after |
  |---|---|---|---|---|
  | `stone` (Rock) | 4 | 2-3 `stone` | 15% +1 `ore` | 2 days |
  | `ore` (Ore vein) | 6 | 1-2 `ore` | +1 `stone` always, 8% +1 `crystal` | 3 days |
  | `crystal` (Crystal cluster) | 8 | 1 `crystal` | 50% +1 `stone` | 4 days |
  | `fiber` (Fiber reeds) | 2 | 2-3 `fiber` | | 1 day |

- Rocks are solid (layer 4) until mined; mining and respawning emit `Events.nav_changed`.
- They glint now and then while the player is near, because the meadow is full of decor rocks.
- Shop upgrade **Pickaxe** (`data/upgrades/wild_pickaxe.tres`, PLAYER tab, 3 levels, 35 coins x1.9):
  swings = base / (1 + 0.35 x level) (level 3: 4 -> 2, 6 -> 3, 8 -> 4); at level 3 every rock
  gives +1 of its main item.
- Derived stats (GameState, WILD marker): `get_mine_swings(kind)`, `get_mine_yield(kind, roll)`.
  New `Arcade.modify` names for SKILL / GEAR / meals to use: **`mine_speed`** (a multiplier on
  the swing divisor) and **`mine_yield`** (adds / multiplies the main item).

### Creatures (`scenes/wild/wild_creature.gd`, class `WildCreature`)
One script, five kinds (`GameConfig.WILD_CREATURES`):

| kind | HP | damage | what it does | drops |
|---|---|---|---|---|
| `puff` Puffmoth | 14 | 0 | wanders, runs from you (130 px) | 1-2 `fiber` |
| `beetle` Horn Beetle | 40 | 9 | sees you (170 px), 0.6 s tell, charges 0.7 s in a line, rests 1.3 s | 1 `bug_shell` |
| `slug` Crop Slug | 30 | 0 | crawls to your nearest plant (through `Nav`), eats it after 2.6 s (`CropSpot.trample(self)`; a thornrose pricks it), goes for the next | 1-2 `fiber`, 0-1 `bug_shell` |
| `stalker` Night Stalker | 70 | 18 | night / deep mine only; hunts inside 420 px, bites after a 0.35 s tell | 1-2 `bug_shell`, 0-1 `ore` |
| `guardian` Crystal Guardian | 420 | 24 | mine floor 5: ground slam (ring tell 0.8 s, radius 100), the beetle's rush every 6 s | 5 `crystal`, 3 `ore` (+ the Crystal Crown, once a run) |

- HP +8% and damage +5% a day, +25% / +15% per mine floor below the first, times the difficulty
  (`GameState.get_creature_hp / _damage(kind, mine_floor)`); KO coins through `_ko_reward`.
- Hittable at any time of day by everything: they join `wild_creature` AND
  `Combat.ANY_TIME_GROUP`, so **no arm in `Combat` was needed** (fists, sword, arrows, bullets,
  rockets, thorns all work; the aim assist sees them). They hurt your side with
  `Combat.try_hit_red`. They are not in the `enemy` group: guards and turrets ignore them, the
  WaveDirector never counts them.
- A KO: drops go straight into the bag (float text), coins, `Events.enemy_knocked_out(self, pos,
  &"creature")` (score as a minion, ragdoll, KO sound, the `kos` medal stat), `Events.creature_beaten`,
  progress `creature`, `Medals.bump("creatures_beaten")`, node signals `beaten(creature)` then
  `gone(creature, pos)`. `vanish()` only emits `gone`. **GEAR**: listen to
  `Events.creature_beaten(kind, pos)` or to `enemy_knocked_out` with kind `&"creature"` for drops.
- In the meadow (WildArea): 3-4 puffmoths and 1-3 beetles from dawn, 1-3 slugs 18 s into the day
  from day 2 (one "A slug is eating your flowers!" line a day), 1-3 stalkers at dusk from night 2.
  Dawn clears the lot and spawns the new day's set. Not saved (a load spawns the phase's set again).
- **Off in scripted runs** (`Arcade.paused`) unless `WildArea.enabled_override = true`; never on
  the tutorial's guided day. `WildArea.spawn_creature(kind, world_pos)` works regardless (tests, other streams).

### The mine (`scenes/wild/mine/mine_room.gd`, class `MineRoom` extends `Interior`)
- Entrance at the east clearing `(1560, 1180)` (group `mine_entrance`); the room at
  `GameConfig.WILD_MINE_ORIGIN = (8000, 0)`, 960 x 540. Open day and night (not in the tutorial).
- 5 floors (`GameConfig.WILD_MINE_FLOORS`), one room re-dressed per floor:

  | floor | rocks | ore | crystal | creatures |
  |---|---|---|---|---|
  | 1 | 5 | 2 | | 1 beetle |
  | 2 | 5 | 3 | | 2 beetles |
  | 3 | 4 | 4 | 1 | 2 beetles, 1 stalker |
  | 4 | 3 | 5 | 1 | 2 beetles, 2 stalkers |
  | 5 | 2 | 3 | 3 | the Crystal Guardian (afterwards 2 stalkers) |

- Stairs down appear when the floor's creatures are all beaten OR when you mine the one rock that
  hides them (seeded; the prompt does not tell). The ladder is a plain exit `Door` (co-op buddy and
  P2 follow as through any door). From floor 1 a cart rides to the deepest floor reached this run.
- A floor's layout is seeded by day + floor: the same if you come back the same day, mined rocks
  stay mined and a cleared floor stays empty; everything is new at dawn.
- Time keeps running outside. Nobody walks you out at dusk; you get one line ("Night has fallen up
  top..."). A KO in the mine respawns you at home as usual.
- A new depth record: `Medals.bump("mine_depth")`, progress `explore`, score, `Events.mine_floor_entered(n, true)`.
- The guardian: guaranteed 5 `crystal` + 3 `ore` + `relic_crown` (once a run), `relics_found`, a banner.

### The ruins (`scenes/wild/ruins/`, classes `WildRuins`, `DigSpot`)
- At the clearing `(560, 1440)`: four broken pillars (small solids) and 3 dig spots a day out of 8
  places (seeded by the day). Hold E, 3 digs.
- Three relics over a run: `relic_idol` from day 2, `relic_tablet` from day 5, `relic_mask` from
  day 9 (each waits under one of that day's spots until dug). Other spots: 1-2 stone, 6-14 coins,
  1 ore or 1-2 fiber. Each opened spot emits progress `explore`.
- A relic: `Medals.bump("relics_found")`, `Events.relic_found`, a banner, score.

### Items (`data/items/items_wild.gd`)
`stone` (2), `ore` (6), `crystal` (20), `fiber` (2), `bug_shell` (8) (kind `material`);
`relic_idol` (70), `relic_tablet` (90), `relic_mask` (120), `relic_crown` (250) (kind `gift`: worth a
lot when sold, and FOLK may want them). Icons 128 x 128 in `assets/sprites/wild/hd/icon_*.png`.

## Contract names used / provided
- Items: exactly the brief's `stone`, `ore`, `crystal`, `fiber`, `bug_shell`, plus `relic_*`.
- `progress_made`: `mine` (a rock / vein / crystal mined out), `creature` (a KO), `explore` (a new
  mine depth, a dig spot opened, the guardian's relic).
- `Medals.bump`: `rocks_mined`, `creatures_beaten`, `mine_depth` (+1 per new deepest floor, so 5 =
  the bottom), `relics_found` (4 possible in a run).
- Group `wild_creature` (+ `any_time_target`); also `wild_area`, `wild_node`, `mine_room`,
  `mine_entrance`, `wild_ruins`, `dig_spot`.
- `Events.nav_changed` when a rock breaks or comes back.

## New signals (Events, WILD marker)
`wild_node_mined(kind, world_position)`, `creature_beaten(kind, world_position)`,
`mine_floor_entered(floor_number, deepest)`, `relic_found(item_id, world_position)`.
(Add them to the table in `docs/ARCHITECTURE.md`.)

## Saved state: extras `"wild"` (no SAVE_VERSION bump)
`GameState.peek_wild()` reads without creating it (a new game has no `"wild"` entry).
- `nodes`: {node name (`Node0`..): day mined} for the meadow (erased when it is back).
- `mine`: {`day`, `mined`: {floor: [rock index]}, `cleared`: [floor]} (only today's counts).
- `deepest` (int), `guardian` (bool), `relics` (found at the ruins, 0..3).
- `dig`: {`day`, `dug`: [spot index]}.
`Node0..17` under `Wild` are save keys: reorder `WILD_MEADOW_NODES` only by appending.

## Sound cues (CUE_SOUNDS, existing sounds)
`mine_break` (debris), `fiber_cut` (harvest), `creature_tell` (boing), `creature_charge` (dodge),
`creature_bite` (impact_flesh), `creature_hurt` (splat), `stalker_arrive` (raider_spawn),
`guardian_wake` (boss_roar), `guardian_slam` (slam), `mine_stairs` (debris), `mine_descend`
(impact_ground), `relic_found` (shine), `dig` (impact_ground), `slug_munch` (splat). Swings play
the existing `chop` / `harvest` / `plant` through `player.play_action`.
Wished for: a pickaxe "tink", a crystal chime, a beetle buzz, a stalker hiss, cave ambience.

## Art (`tools/render_v11_wild.py`, about 20 s, deterministic)
`assets/sprites/wild/hd/`: rock_stone, rock_ore, rock_crystal, rock_rubble, fiber_plant, fiber_cut,
mine_entrance, ruin_pillar_a/b, ruin_slab, dig_mound, dig_hole, mine_stairs, mine_ladder, mine_cart,
creature_puff / beetle / slug / stalker / guardian (one frame each; hop, squash, shake and flip are
code), 10 icons, mine_room (1920 x 1080, painted with noise). PNG centre = the spot a thing stands
on (shadow baked in), like the forage plants.

## Files
- `scenes/wild/`: `wild_area.tscn/.gd`, `wild_node.gd`, `wild_creature.gd`, `wild_use.gd`,
  `mine/mine_room.gd`, `ruins/wild_ruins.gd`, `ruins/dig_spot.gd`.
- `data/items/items_wild.gd`, `data/upgrades/wild_pickaxe.tres`, `tools/render_v11_wild.py`,
  `assets/sprites/wild/hd/*`, `tests/sections/74_wild.gd`, `tests/shots/v11_wild.gd`.
- Markers: `game_config.gd` (WILD_*), `game_state.gd` (peek_wild, get_mine_*, get_creature_*),
  `events.gd` (4 signals), `audio.gd` (14 cues), `upgrade_catalog.gd` (one path).

## Surgical edits
- **None in `Combat`** (the brief allowed one arm; the two groups made it unnecessary).
- **`data/upgrades/upgrade_catalog.gd`: the groundwork put the v0.11 markers AFTER the closing `]`
  of `PATHS`**, so a path "below the marker" was outside the array (a parse error). I moved the `]`
  below the last v0.11 marker (RANCH's). RANCH must have hit the same thing: expect a small conflict
  there at the merge; the right result is all v0.11 markers and paths inside the array.
  (`building_catalog.gd` may have the same shape; WILD adds no building, I did not touch it.)

## For the lead at the merge
1. **`ItemCatalog.get_name(id)` cannot be called**: a static `get_name` on a `class_name` script
   collides with `Object.get_name()` ("Expected 0 argument(s)" at run time). WILD's scripts use
   their own `WildNode.item_name(id)`. Rename the catalog's function (e.g. `name_of`) and tell the
   other streams, or they hit the same error the first time a name is shown.
2. `upgrade_catalog.gd` (above).
3. Props: the decor layout was made before these things existed. A bush stands right in front of
   the mine door and bushes / a tree crowd the ruins (see `tests/shots/v11_wild.gd` shots 04, 05).
   Rerun the prop layout (`python3 tools/render_buildings.py --layout`) once every stream's solids
   are in, so decor keeps off the entrance `(1560, 1180)` +-130 x 60, the ruins `(560, 1440)`
   +-200 x 90 and the `WILD_MEADOW_NODES` spots. Nothing blocks walking (decor is not solid).
4. Text: new English strings in the files above (prompts, messages, banners, item names and
   descriptions, the upgrade): run `tools/i18n.py extract` and translate.
5. Docs: ARCHITECTURE signal table (4 signals), CLAUDE.md gotchas worth a line: creatures are
   `wild_creature` + `any_time_target`, not `enemy`; `Wild/Node*` names are save keys; meadow
   creatures are off in scripted runs unless `WildArea.enabled_override`; the mine is an `Interior`
   at x 8000.
6. Count tests: the shop now has one more PLAYER upgrade (the gate passed here, so nothing counts
   upgrades by hand today).
7. SKILL: goals / medals for `mine`, `creature`, `explore`, `rocks_mined`, `creatures_beaten`,
   `mine_depth` (max 5 per run), `relics_found` (max 4 per run); stat names `mine_speed`, `mine_yield`.

## Left out / known issues
- No pad button or HUD widget was needed (everything is E + prompts + messages).
- Creatures have one art frame (animated by code), no separate hurt / KO frames.
- Drops go straight into the bag instead of lying on the ground as pickups.
- Co-op buddy / P2: can use the ladder and gets hit by creatures (group `buddy`), but P2's E on
  rocks was not tried by hand; WildNode takes any `player` argument like the trees do.
- The neighbor never follows you into the mine (RIVAL's `FOLLOW_ROOMS` list): on purpose.
- Mine creatures keep standing on their floor after you climb out until the floor is dressed
  again (they have nobody in range; a handful of idle nodes).
- A slug only warns once a day and villagers / guards do not react to it (not in `enemy`).
- Balance is by numbers, not by play: creature HP / damage, relic prices and ore amounts are first guesses.
