# v0.12 CRAFT stream: materials become things

## What is in
- **The craft yard** south of the road by your house (slot `Overworld/YSort/CraftYard`,
  `scenes/craft/craft_yard.gd`): a **workbench** at (272, 1004) and a **cooking pot** at
  (392, 1004). Both are `CraftStation`s: interactable (E), solid (layer-4 footprint 84x20 and
  46x18, `Events.nav_changed` once at start), group `workstation`, no prompt while the tutorial runs.
- **Recipes**: `data/recipes/recipe_catalog.gd` (`RecipeCatalog.RECIPES`, 23 of them, one
  dictionary each: station, tier, `needs` bag items, `wood` / `coins` / `flowers`, `makes`).
  - Pot: Fish Skewer, Forest Salad, Pond Stew, Bandage, Fertilizer, (tier 2) Petal Pie,
    Honey Tea, Honey Cake, (tier 3) Harvest Feast, + the two pot upgrades.
  - Bench: Arrow Bundle (fills the quiver), Scarecrow Kit, Seed Press (5 flowers -> Seed
    Pouch), Build Kit, `gear_wood_shield`, (tier 2) Bomb, `gear_ore_blade`,
    `gear_shell_armor`, (tier 3) `gear_crystal_charm`, Crate of Bombs, + the two bench upgrades.
  - Station tiers 1..3 gate recipes; the upgrades are recipes themselves ("Tool Rack",
    "Master Bench", "Bigger Pot", "Feast Kitchen": stone / ore / crystal / wood / coins).
- **The rules**: `scenes/craft/craft_director.gd` (`CraftDirector`, slot `Main/Craft`, groups
  `craft_director` and `item_user`): `get_problem(recipe_id)` ("" = OK), `max_count()`,
  `craft(recipe_id, count) -> int`, `use_item(id) -> bool`, `can_use_item(id) -> bool`,
  `get_use_problem(id)`, `is_usable(id)`, `get_meal()`, `get_meal_left()`.
- **The menu**: `CraftMenu` (`GameMenu`, layer 5, child of the director): recipe list (locked
  tiers grey), the picked recipe with have / need, CRAFT (COOK, BUILD), MAX xN, EAT / USE, and a
  row "IN YOUR BAG" with every usable item (one press = use one). Focus on open, released on
  close, the focused recipe is the picked one (pad).
- **Meals** (`GameConfig.CRAFT_MEALS`): one at a time, a timed buff as the Arcade state
  `craft_meal`, a heal at the first bite, the clock runs day and night (not while a menu pauses
  the game). A new meal replaces the old one. HUD chip (`scenes/craft/meal_chip.gd`, own layer 3,
  region x 20..320, y 700..760): icon, name, seconds, bar; "FERTILIZER: UNTIL DAWN" when only that works.
  | Meal | Seconds | Heal | Effect |
  |---|---|---|---|
  | Fish Skewer | 60 | 20 | reload x0.85, knockback x1.2 |
  | Forest Salad | 75 | 10 | move speed x1.12, dodge cooldown x0.85 |
  | Pond Stew | 100 | 30 | max HP +25 |
  | Petal Pie | 100 | 10 | growth x1.3, golden chance +0.05 |
  | Honey Tea | 100 | 10 | attack cooldown x0.85, dodge cooldown x0.75 |
  | Honey Cake | 110 | 15 | crit chance +0.15, damage x1.1 |
  | Harvest Feast | 130 | 50 | damage x1.25, max HP +40, move speed x1.1 |
  +5% duration per cooking level above 1 if `GameState.get_skill_level` exists (guarded).
- **Usable items**: Bandage (+40 HP, refused at full health), Fertilizer (by day: growth x1.5
  for every field until the next dawn, state `craft_fertilizer`), Bomb (thrown 170 px where you
  aim, 0.55 s flight, `Events.explosion` team RED + `Combat.blast_all`, damage 45 + 4 per night,
  radius 105; also `Combat.try_hit` on group `wild_creature`), Scarecrow Kit (stand within 190 px
  of the middle of one of your fields: that field's spots join group `scarecrow_guarded` until
  the next dawn: field thieves, field raiders and the neighbor's trample skip them), Seed Pouch
  (same reach: every empty spot of that field gets the selected seed for free), Build Kit (not
  "used": while one is in the bag the next wall / trap / mine you place pays its coins and wood back).
- **Fishing and foraging fill the bag** without touching `scenes/day/`: the director listens to
  `Events.fish_caught` (minnow / perch 1 `fish`, carp / pike 2, koi 3, boot / treasure 0) and
  `Events.forage_picked` (berries -> 2 `berry`, herbs -> 2 `herb`, truffle -> 1 `herb`).
- Items: `data/items/items_craft.gd` (16): `fish`, `berry`, `herb`, `meal_skewer`, `meal_salad`,
  `meal_stew`, `meal_pie`, `meal_tea`, `meal_cake`, `meal_feast`, `fertilizer`, `bandage`, `bomb`,
  `scarecrow_kit`, `seed_pouch`, `build_kit`.
- Art: `tools/render_v11_craft.py` -> `assets/sprites/craft/hd/` (workbench, cooking_pot,
  scarecrow; ray-marched) and `assets/sprites/craft/icons/` (20 flat 96 px icons, `unknown.png`
  = the plain icon for ids the catalog does not know).
- Tests: `tests/sections/37_craft.gd`; shots `tests/shots/v11_craft.gd`.

## Contract names
- Provided: group `workstation`, group `item_user` + `use_item(id)` / `can_use_item(id)`,
  `Events.progress_made` kinds `craft`, `cook`, `eat`; `Medals.bump` stats `items_crafted`,
  `meals_cooked`; `GameState.add_item(&"gear_wood_shield" / "gear_ore_blade" / "gear_shell_armor"
  / "gear_crystal_charm")`.
- Used (other streams' ids in recipes): `stone`, `ore`, `crystal`, `fiber`, `bug_shell` (WILD),
  `honey`, `snail_silk`, `beetle_milk`, `ladybug_egg` (RANCH). Until those catalogs are merged the
  menu shows the id and the plain icon.
- `GameState.get_skill_level(&"cooking")` (guarded with `has_method`).

## New signals (events.gd, CRAFT marker)
`recipe_crafted(recipe_id, count)`, `item_used(item_id)`, `meal_changed(item_id, seconds)`
(`&""` = wore off), `craft_station_upgraded(station, tier)`.

## GameState (CRAFT marker)
`get_craft_tier(station)`, `get_meal_sec(id)`, `get_meal_heal(id)`, `get_bandage_heal()`,
`get_craft_bomb_damage()`, `is_fertilized()`. No new stat names (meals use existing ones).

## Saved state (extras "craft"; no SAVE_VERSION bump)
`{"bench": tier, "pot": tier, "meal": id, "meal_left": sec, "fertilizer_day": day,
"scarecrows": [{"x", "y", "until"}]}`. Nothing is created until the player crafts an upgrade,
eats, fertilizes or plants a scarecrow. The director re-applies its Arcade states every frame
from the saved state, so load / reset / `Arcade.reset()` need no hook.

## Audio cues (CUE_SOUNDS, CRAFT marker; existing sounds)
`craft_done` (hammer), `cook_done` (goal), `craft_upgrade` (building_upgrade), `craft_eat`
(buff_on), `craft_bandage` (pu_heal), `craft_place` (build), `craft_throw` (swing),
`craft_meal_end` (buff_end). Wished for: a bubbling pot, a munch, a fuse hiss for the thrown bomb.

## Surgical edits (two lines, both marked `v0.11 [CRAFT]`)
- `scenes/raid/raid_rules.gd` `spot_has()`: a spot in group `scarecrow_guarded` is never a target.
- `scenes/characters/neighbor/neighbor_schemes.gd` `_spot_ok()`: the same for his trample.
- Nothing in `scenes/day/` (signals were enough).

## For the lead at the merge
- **`ItemCatalog.get_name(id)` cannot be called**: on the class it resolves to `Object.get_name()`
  ("Expected 0 arguments" at run time, a parse error from untyped code). I use my own
  `RecipeCatalog.item_name(id)`. Other streams calling `ItemCatalog.get_name` will hit this:
  rename it (e.g. `display_name`) in `item_catalog.gd`.
- Text: run `tools/i18n.py extract` (recipe names / descriptions, item names, problems,
  prompts "[E] Workbench", "[E] Cooking pot", menu labels).
- ARCHITECTURE: the four signals above; canvas layers (CraftMenu 5, meal chip 3).
- No pad button and no quick key for "use an item" (no new input action: `project.godot` is
  the lead's). Bombs and bandages in a fight go through GEAR's bag screen (group `item_user`)
  or the craft menu's bag row. A hot-bar key would be a good follow-up.
- SKILL: a medal for `items_crafted` and `meals_cooked`, goals for `craft` / `cook` / `eat`
  can use `get_tree().get_first_node_in_group("craft_director") != null` as "exists".
- If WILD's slug should respect scarecrows: skip spots in group `scarecrow_guarded`.

## Left out / known issues
- Fertilizer works on every field at once (not per field), growth only (no +yield).
- "Wall / trap parts cheaper" is the Build Kit refund (you still need the coins up front).
- "Seed press" gives a Seed Pouch that plants the selected kind on one field (the game has
  no seed inventory).
- Stations have one look for all tiers (the tier shows in the menu title).
- The scarecrow stands 16 px in front of its field (`CRAFT_SCARECROW_OFFSET`) and is not solid; the co-op buddy cannot use items (player 1 only).
- A bomb thrown from the menu flies after the menu closes (the menu pauses the game).
- Balance is by the numbers above, not by play.

## Gate
`tools/run_checks.sh` with Godot 4.7.2: exit 0, "All checks passed", 2159 ok lines, 0 failures.
After it one number changed (`CRAFT_SCARECROW_OFFSET`, where the scarecrow stands); sections
`37_craft`, `73_raid`, `02_v10_core`, `02_v11_core` were run again and pass (318 ok). The world spot:
the yard sits between `Tree` props south (about (330, 1090)) and east (about (480, 1000)) of it;
nothing had to move.
