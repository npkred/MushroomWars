# v0.10 TOWN: the town behind the sign

Stream notes for the lead. Built fast on the owner's request ("finish fast"): the core works
and is tested; the cuts are listed at the end.

## What exists
- **The gate** (`Overworld/YSort/TownSign`, same node, new art): by day `[E] Go to town` fades you
  into the town street; closed at night and while the tutorial runs
  (`TownDirector.get_entry_problem()`).
- **The town street** (`Overworld/YSort/TownArea`, `TownArea extends Interior`, a room at
  `GameConfig.TOWN_AREA_ORIGIN`, 1280 x 540): one painted backdrop (sky, hills, three houses,
  cobbles), the HOME sign on the left (a plain exit `Door` -> `Overworld/Markers/TownOutside`),
  four places you use with E, four townsfolk who stroll and chat (every third line is a true
  rumour about tomorrow's flower price).
- **Dusk**: a warning 12 s before, then the bell rings, an open town menu closes and you are
  walked out (door fade) to `TownOutside`. `TownDirector._process` also sends home any player
  found in town at night (checked every second), so nobody gets stuck.
- **Market board**: today's and tomorrow's flower price, what your flowers fetch on both days,
  SELL ALL (`GameState.sell_all_flowers()`). The price factor lives in GameState (below).
- **Quest board**: 3 offers every dawn (one day job, one night job, one anything; at most one
  delivery), 2 active at most. Counting quests listen to `Events.progress_made` from the
  moment you take them and pay by themselves wherever you are; deliveries (flowers, wood) are
  handed in at the board. Rewards: coins, wood, or a trinket. DROP gives a quest up.
- **Trinkets** (8): quest rewards with a small run-long bonus, one Arcade state
  (`&"town_trinkets"`), re-applied when the world starts.
- **Tinkerer** (one of each per day): Repair Kit (kept until the Town Hall is below 50%, then
  +35% HP), Hired Guard (a summoned red guard with a pistol and 2x HP for tonight), Sack of
  Fertilizer (growth x1.5 until dusk, an Arcade buff), Spicy Spore Stew (damage x1.2 for the night).
- **Fortune teller**: pay once a day; shows tonight and tomorrow night (blood moon / final
  night, raid waves and the biggest wave, his gun) straight from GameState, and whether
  flowers fetch more or less tomorrow.
- **Quest tracker** in the HUD (x 1590..1900, y 330..560, own CanvasLayer 3): active quests
  with bars, chips for the market day / kit / guard / stew / fertilizer. Hidden with nothing
  to show, while a menu is open, while the tutorial runs, with `Main/HUD` and at game over;
  fades while the combo counter is up.
- **Player 2**: the co-op buddy follows player 1 through the gate and out again by himself
  (`local_players.gd`, as with every door) and can use the HOME sign (a `Door`); boards and
  stalls are player 1's (they open menus). Versus: the piloted neighbor stays outside.

## How it works (files)
| File | What |
|---|---|
| `scenes/town/town_area.tscn/.gd` | the room (`class_name TownArea extends Interior`); builds places, folk, menu, tracker |
| `scenes/town/town_director.gd` | the rules (`TownDirector`, group `town_director`): quests, wares, fortune, dusk |
| `scenes/town/town_place.gd` | an E-place (`TownPlace`): sprite, shadow, glow, footprint, "!" on the quest board |
| `scenes/town/town_folk.gd`, `town_cap.gdshader` | townsfolk (villager sheets, recoloured caps) |
| `scenes/town/ui/town_board.gd` | the menu (`TownBoard extends GameMenu`, layer 5), one page per place |
| `scenes/town/ui/quest_tracker.gd` | the HUD tracker (`TownQuestTracker`) |
| `scenes/buildings/town_sign/town_sign.tscn/.gd` | the gate |
| `data/quests/quest_catalog.gd` | `QuestCatalog`: 18 quest templates, 8 trinkets, 4 wares |
| `tools/render_v10_town.py` | all art in `assets/sprites/town/hd/` (`python3 tools/render_v10_town.py [names] [--preview]`) |
| `tests/sections/45_town.gd`, `tests/shots/v10_town.gd` | 63 checks; 12 screenshots |

Shared files: only below my markers in `game_config.gd`, `game_state.gd`, `events.gd`,
`audio.gd` (`CUE_SOUNDS`), plus the one statement in `GameState.get_flower_price()`, now
wrapped in `get_market_price(...)`.

## The market (GameState, `[TOWN]` section)
- `get_market_factor(day = -1)`: one factor per day from `GameConfig.MARKET_FACTORS`
  ([factor, weight]: 0.6 / 0.8 / 1.0 / 1.2 / 1.4 / 1.8), worked out from the run's seed and the
  day, so tomorrow is known today. Day 1 is always 1.0; a poor day never follows a poor one.
- `get_flower_price()` = `get_market_price(normal price)`; `get_flower_price_on(day)` and
  `get_normal_flower_price()` for boards (HOME's chest can use them).
- **Scripted runs stay exact**: `is_market_active()` is false in every `-s` run and while
  `Arcade.paused`, so the factor is 1.0 there (stricter than the brief on purpose: tests that
  unpause Arcade and sell still get exact coins). Tests pin it with
  `GameState.market_factor_override` (>= 0 = that factor) or `market_enabled_override` (1 = on).

## Numbers
All in `data/game_config.gd` under `[TOWN]`: `TOWN_ROOM_SIZE`, `TOWN_WALK_RECT`, `TOWN_PLACES`,
`TOWN_CLOSING_WARN_SEC` 12, `TOWN_FOLK_*`, `MARKET_*`, `QUEST_OFFERS` 3, `QUEST_ACTIVE_MAX` 2,
`QUEST_TRINKET_*`, `QUEST_WOOD_*`, `QUEST_SCORE` 250, `TINKER_PRICES` (kit 45+8/day, guard
35+7, fertilizer 25+5, stew 30+6), `TINKER_*`, `FORTUNE_PRICE` 8 (+2/day). Quest targets and
rewards per template in `QuestCatalog.QUESTS`. Not playtested for balance.

## Save
No `SAVE_VERSION` bump. Everything is in `GameState.get_extra(&"town")`: `seed`, `offers`,
`offers_day`, `active`, `done`, `trinkets`, `bought`, `bought_day`, `kits`, `guard_night`,
`stew_night`, `fertilizer_day`, `fortune_day`, `seen_day`. Missing keys = defaults; numbers are
cast on read. The hired guard, the stew and the fertilizer come back from their day stamps on
`night_started` / `day_started` (also when `TimeManager.resuming`), so mid-day / mid-night
saves (SAVE stream) restore them.

## Contract names
- Provided: `Medals.bump("quests_done")`, `Medals.bump("town_purchases")` (wares and the
  fortune teller), `Events.progress_made.emit(&"quest", 1)` per finished quest,
  `Arcade.modify(base, &"quest_reward")` inside `GameState.get_quest_reward()` (coins and wood).
- Used: `progress_made` kinds `harvest, sell, plant, wood, golden, neighbor_ko, raider_ko,
  minion_ko, raid_damage, wave, steal` and the new `fish, forage` (DAY), `trap` (ARMS),
  `defend_field, wreck_blue` (RAID): counted 1 per event. A cut feature = delete its row in
  `QuestCatalog.QUESTS`.

## New signals (for the ARCHITECTURE table)
| Signal | When |
|---|---|
| `quests_changed` | offers rolled, a quest taken / dropped / counted / done |
| `quest_completed(text: String, reward: Dictionary)` | a quest was paid (`{"coins"}` / `{"wood"}` / `{"trinket"}`) |
| `town_purchase(id: StringName)` | bought in town (`repair_kit`, `guard`, `fertilizer`, `stew`, `fortune`) |
| `town_changed` | other town state changed (a ware used up, a trinket, a new day) |

Cues (existing sounds): `town_bell` (range_end), `town_bell_soft` (range_start), `quest_accept`
(stamp), `quest_done` (goal), `quest_drop` (card_flip), `town_buy` (tax_collected),
`town_fortune` (shine), `town_repair` (building_repair), `town_guard` (villager_cheer),
`town_chatter` (villager_chatter).
Sounds wished for: a real bell toll, a quest fanfare, a paper-and-stamp for taking a quest, a
fortune teller chime, a street ambience loop.

## Gotchas
- `TownDirector.peek()` reads the saved state without creating it; `state()` creates it. UI and
  signal handlers must read through `peek()` (`02_v10_core` checks that `reset()` leaves the
  extras empty, and `reset()` emits signals the tracker listens to).
- The room must stay an `Interior` (`Main` casts to it); the slot instance sets no
  `exit_marker`, `TownArea.get_exit_position()` finds `Overworld/Markers/TownOutside` itself.
- The backdrop is painted for `ROOM_W/ROOM_H/HOUSE_BASE_Y` in `tools/render_v10_town.py`:
  keep them in sync with `TOWN_ROOM_SIZE`. `house_*.png` are only inputs of the backdrop.
- The menu pauses the game, so the clock stops while a town menu is open; dusk cannot happen
  with a menu up (it is closed anyway).
- The menu page is rebuilt on every change; buttons are found by name (`TownBoard.buttons`).
- The gate's art is `assets/sprites/town/hd/town_sign.png` (+ `_shadow`, `_glow`): the old
  check in `tests/sections/20_buildings.gd` wants the `TownSign` sprite to end with
  `/hd/town_sign.png`, so the file keeps that name.
- Quest wood rewards go through `add_wood()` (daily goals count them; "chop wood" quests don't).

## Cut or left out (finish-fast rule)
- Fertilizer works on all your fields until dusk (not "one field"). One hired guard only.
- The fortune teller knows blood moons, the final night, waves and his gun; nothing yet about
  other streams' new night events (field raids, new bosses, ambushes).
- The houses in the street are part of the backdrop (not solid, no doors); no more stalls.
- Townsfolk: simple strolling and one-line chat, no schedules. No town ambience, no own sounds.
- Trinkets share one tinted gift icon (no art of their own).
- Dusk "walks you out" with the door fade, not a walking animation.
- The tutorial lock of the gate and the tracker's tutorial rule are not covered by a test.
- One screenshot pass only; no balance playtest; `tests/screenshot_tour.gd` has no town shots.
- No translations (the lead extracts): new strings are in `quest_catalog.gd` (texts, `who`,
  trinket and ware names), `town_folk.gd` (names, lines), `town_board.gd`, `quest_tracker.gd`,
  `town_director.gd`, `town_sign.gd`, `town_area.gd`, `town_area.tscn` (`[E] Go home`, `Town`).

## At the merge
1. Check `get_flower_price()` kept the `get_market_price(...)` wrap if another stream touched it.
2. Add the four signals to `docs/ARCHITECTURE.md`; CHANGELOG / DEVLOG / ROADMAP lines; a
   CLAUDE.md gotcha for `peek()` vs `state()` and for the market being off in scripted runs.
3. `python3 tools/i18n.py extract` and check it sees the strings held in the catalog's consts.
4. DAY: medals for `quests_done` / `town_purchases`, perks with `quest_reward`, goals with `quest`.
5. Canvas layers: `TownArea/TownBoard` 5, `TownArea/TownHud` 3 (add to the CLAUDE.md list).
6. The old `assets/sprites/environment/hd/town_sign*.png` is no longer used by the scene.
