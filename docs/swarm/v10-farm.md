# v0.10 FARM: flower kinds, the watering can + the well, the sprinkler

Stream notes for the lead. Built on the fast path (owner's "finish fast" instruction): the
simplest version of each item that works and is tested. Cuts are listed below.

## What exists
- **Flower kinds** (`data/flowers/flower_catalog.gd`, `FlowerCatalog`): the daisy (old art and
  numbers) + four new kinds. One line of logic per twist.

  | kind | seed | sec per stage (x4) | water lasts | yield | twist |
  |---|---|---|---|---|---|
  | daisy | 1 | 5 | 10 | 2 | the old flower |
  | marigold | 2 | 3 | 14 | 2 | quick: blooms on one watering |
  | sunflower | 4 | 8 | 11 | 5 | slow and thirsty, big harvest |
  | thornrose | 3 | 6 | 12 | 4 | thorns hurt whoever tramples / steals it |
  | moonbell | 3 | 6 | 30 | 4 | only grows (and drinks) at night, one watering |

- **Seed Catalog** (`data/upgrades/farm_seed_catalog.tres`, shop FARM tab, 4 levels, 20 coins
  x1.8): one new kind per level, in `FlowerCatalog.ORDER`. Buying a level selects the new kind.
- **Choosing the seed**: `cycle_seed` (G / right stick click) -> `FarmWorks.cycle_seed()` ->
  `GameState.cycle_seed()`. The plant prompt names the seed and its cost.
- **Watering can**: 12 pours (+6 per Big Watering Can level, which still splashes). One E on a
  plant = one pour (the splash is free). Empty: no watering, a message + cue. Helpers,
  villagers and sprinklers don't use it.
- **The well** (`scenes/farm/well/`, in the `FarmWorks` slot at `GameConfig.WELL_POSITION` =
  (-4, 652), left of the shop; the brief's (40, 640) is hidden by the shop's cap): hold E, 6 pours
  per pull (0.4 s). Groups `water_source` + `interactable`. Solid (layer 4, 46 x 16). A drop
  bobs over it while the can is low.
- **Farm HUD** (`scenes/farm/farm_hud.gd`, own CanvasLayer 3 made by `FarmWorks`): water gauge
  + seed chip (the chip only with 2+ kinds). Uses x 20..320, y 770..838 (the weapon slots reach
  y 834). Hidden while a menu is open, while the tutorial runs and while `Main/HUD` is hidden.
- **Sprinkler** (`data/buildings/sprinkler.tres`, village lot, village level 2, 60 coins + 15
  wood, levels 110/25 and 220/45, one per village; `scenes/farm/sprinkler/`): every 5 / 4 / 3 s
  it waters 2 / 3 / 4 thirsty spots on the nearest 1 / 2 / 5 unlocked fields. A pipe head shows
  up at each field it serves and throws a small arc of drops; the plant is watered when the
  arc lands. Wrecked = stops.
- **Helpers and villagers** plant the kind the player planted last on that field
  (`FarmPlot.seed_kind`, saved); the daisy if that kind is locked or the coins don't reach.
- Art: `python3 tools/render_v10_farm.py [plants|icons|well|sprinkler] [--preview DIR]` ->
  `assets/sprites/farm/` (plants per kind / stage / 3 variants, golden blooms, seed icons, the
  shop icon, the well, the sprinkler lv1-3 + ruin + shadows, the pipe head).

## Contract names
Provided:
- `GameState.refill_watering_can(max_pours := -1) -> int` (pours added), `get_can_water()`,
  `get_can_capacity()`; also `has_can_water()`, `is_can_low()`, `is_can_limited()`,
  `use_can_water()`.
- Group `water_source` (the well is in it).
- `CropSpot.trample(by = null) -> bool`, `steal_bloom(by = null) -> int`: as before, plus
  thorns when `by` is given. `steal_bloom()` returns the kind's yield (2..5, was always 2).
- `Medals.bump("rare_flowers")` (a non-daisy bloom harvested), `"well_refills"` (a can filled
  up at the well), `"sprinkler_waters"` (bumped by the number of plants).
- `Arcade.modify(..., &"can_capacity")` in `get_can_capacity()`, `&"sprinkler_speed"` in
  `get_sprinkler_interval()` (the interval is divided by it).
- Flower API: `GameState.get_unlocked_flowers()`, `get_flower_lock_problem(kind)` ("" = OK),
  `get_selected_seed()`, `select_seed(kind)`, `cycle_seed(step := 1)`, `get_seed_cost(kind := &"")`.
- Signals (rows for the ARCHITECTURE table):

  | signal | emitted by | meaning |
  |---|---|---|
  | `can_water_changed(water: int, capacity: int)` | GameState | the can's pours changed |
  | `seed_selected(kind: StringName)` | GameState | the seed planted next changed |
  | `sprinkler_watered(site_id: String, count: int)` | Sprinkler | a pulse sent water to `count` plants |

Used: `Combat.try_hit_defense()` (thorns), `Events.crop_trampled` / `crop_stolen` (unchanged),
`progress_made` kinds `plant` / `water` / `harvest` (unchanged), `Controls`, `ButtonGlyph`, `UiKit`.

## Numbers (all in `GameConfig` under the FARM marker, kinds in `FlowerCatalog.KINDS`)
`CAN_BASE_POURS 12`, `CAN_POURS_PER_LEVEL 6`, `CAN_LOW_FRACTION 0.25`, `WELL_PULL_POURS 6`,
`WELL_PULL_SEC 0.4`, `WELL_POSITION (-4, 652)`, `FLOWER_THORN_DAMAGE 18` (+3 per day),
`FLOWER_THORN_KNOCKBACK 150`, `SPRINKLER_INTERVAL_SEC [5, 4, 3]`, `SPRINKLER_SPOTS [2, 3, 4]`,
`SPRINKLER_FIELDS [1, 2, 5]`, `SPRINKLER_ARC_SEC 0.55`. First guesses, not play-tuned.

## Save (no `SAVE_VERSION` bump; missing = default)
- `GameState.get_extra(&"farm")`: `can_used` (pours used; missing = a full can), `seed` (the
  selected kind; missing = daisy), `told_low` (the first "almost empty" hint was shown).
- Crop spot: `kind` (written only for a non-daisy plant; missing = daisy).
- Farm plot: `seed` (the field's kind for helpers; missing = daisy).

## Gotchas
- Scripted runs (`Arcade.paused`) and the tutorial: the can never runs dry and sprinklers don't
  run by themselves. Tests switch them on with `GameState.can_limit_override = 1` and
  `GameState.sprinkler_enabled_override = 1` (-1 = auto, 0 = off); `Sprinkler.pulse()` can
  always be called by hand.
- Thorns go through `Combat`: night only, red plants from the "growing" stage, only when the
  caller passes `by`. If the hit knocks `by` out, `trample()` returns false / `steal_bloom()` 0
  and the plant stays.
- Growth still restarts `progress` at every stage (old behaviour), so a watering that should
  cover N stages needs a bit more than N x the stage time (Marigold: 14 for 12).
- The well removes the scattered props in a small box around it on its first frame (the prop
  layout does not know the well).
- Nozzle heads are children of `FarmWorks` at field + (0, -98), shown while a working
  sprinkler serves the field.
- `farm_watering_can.tres` has a new description (new i18n key).

## Cuts (fast path)
- Kinds unlock only by the Seed Catalog (no village-level gate).
- The neighbor's fields only grow daisies (blue art); no per-kind art for him.
- One sprinkler per village; "nearest fields" ignores the distance; no range ring.
- No new sounds: six cues mapped to existing files (list below).
- Player 2: shares the can and the selected seed; cannot use the well until the merge step
  below; only player 1's `cycle_seed` is read.
- No medals, perks or goals of my own (DAY's catalogs); stats and modifier names are in place.
- No extra tiers for the can, no well upgrades, no per-kind sell price, no shop preview per
  kind, kinds not shown in the DAY JOBS panel.
- No tutorial step for the can / well / seeds: only two first-time messages.
- One screenshot pass; no balance pass from play.

## Sounds wished for (cue -> stand-in today)
`can_empty` (hollow tin clank; `dry_fire`), `can_low` (drip; `ammo_low`), `can_full` (bucket
splash + rope creak; `shine`), `seed_pick` (paper bag rustle; `card_flip`), `sprinkler`
(tss-tss spray; `water`), `thorn_prick` (prick + yelp; `impact_flesh`).

## Merge steps for the lead
1. Marker blocks: `game_config.gd`, `game_state.gd`, `events.gd`, `audio.gd` `CUE_SOUNDS`,
   `upgrade_catalog.gd` and `building_catalog.gd` `PATHS`.
2. `scenes/coop/buddy/buddy.gd`: add `"well.gd"` to `USABLE_SCRIPTS` (player 2 refills).
3. ARCHITECTURE: the three signal rows above. CLAUDE.md: the first two gotchas above.
4. i18n: `python3 tools/i18n.py extract` + the languages (new prompts, messages, kind names,
   twists, the two upgrade descriptions, "Sprinkler").
5. DAY: perks for `can_capacity` / `sprinkler_speed`, medals for the three stats; the pond can
   call `GameState.refill_watering_can()` and join `water_source`.
6. RAID / RIVAL: pass the raider as `by` to `trample(by)` / `steal_bloom(by)` and respect the
   result (false / 0 = nothing taken, the raider may be knocked out).
7. PATH: the well is a solid from scene load (no `nav_changed` is emitted for it).
8. Tests: `tests/sections/31_farm_v10.gd`; shots `tests/shots/v10_farm.gd` (kinds sheet, field +
   HUD, HUD states, well, sprinkler lv1 / lv3 / ruin, nozzle, night).
