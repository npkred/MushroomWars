# v0.10 HOME: furniture, comfort, the flower chest

Built in "finish fast" mode (owner's call, mid-build): the simplest version that works
and is tested. The cuts are listed below.

## What exists
- **Furniture catalog** in the red house: a table with a mail-order book (`[E] Furniture
  catalog`) opens a popup with 10 pieces. Every piece has ONE fixed spot in the room:
  buy = it stands there, sell = it is gone (half the price back: press an owned card once,
  it asks "SELL FOR n?", press again). Costs are coins, three pieces also cost wood.
- **Starters**: the jar shelf, clock, landscape painting, braided rug and potted plant that
  used to be painted into the room (or a fixed node) are now pieces that always stand
  there (not sold, comfort 0). The room background is new (`house_red_home.png`, the old
  room without them); the old table node is gone, the catalog table stands at the wall.
- **Comfort** = the sum over the pieces you bought (max 17). ONE bonus: +2 max health per
  point, inside `GameState.get_player_max_hp()`. It also sets the chest's size.
- **Flower chest** next to the bed (`[E] Flower chest (n/cap)`): a popup with STORE ALL /
  STORE 10 / TAKE 10 / TAKE ALL. Holds 30 + 5 per comfort point, through
  `Arcade.modify(base, &"chest_capacity")`. The chest stands open while it holds flowers.
  Stored flowers are not sold by the shop (it sells the bag); they wait for a better price.
- Both popups are `GameMenu`s: pause the game, focus on open, release on close, D-pad /
  arrows / mouse, `Events.menu_visibility_changed`. Shut while the tutorial runs.

## Files
- `data/furniture/furniture_catalog.gd` (`FurnitureCatalog`): the pieces, one per line.
- `scenes/home/home_layout.gd` (`HomeLayout`): the room grid -> pixels, and
  `check_catalog()` (all fixed spots fit together; run by the test).
- `scenes/home/furniture_piece.gd` (`FurniturePiece`): sprite, solid body (layer 4), glow.
- `scenes/home/home_room.gd` (`HomeRoom`, node `Home` in the room, group `home_room`):
  `sync()` shows what you own; `open_catalog()`, `open_chest()`, `is_usable()`.
- `scenes/home/catalog_table.gd`, `flower_chest.gd`: the two interactables (fixtures).
- `scenes/home/furniture_menu.gd` (`FurnitureMenu`), `chest_menu.gd` (`ChestMenu`).
- `scenes/interiors/red_house_interior.tscn`: new background, `Table` and `Plant` nodes
  removed, node `Home` added. `Bed`, `EntrySpawn`, `ExitDoor`, `WindowNight`, `Sunbeam`,
  `Fire`, `GlowFire`, `NightShade` are unchanged.
- `tools/render_v10_home.py`: all the art (`assets/sprites/home/hd/*.png`,
  `assets/sprites/interiors/hd/house_red_home.png`). `python3 tools/render_v10_home.py`.
- `tests/sections/36_home.gd`, `tests/shots/v10_home.gd`.

## Markers and surgical edits
- `GameConfig` `HOME_*`: grid (15 x 6 cells of 60 x 45 at (30, 250); wall row of 30 cells),
  fixture and keep-clear cells, `HOME_COMFORT_HP_PER_POINT` 2, `HOME_CHEST_BASE_CAPACITY` 30,
  `HOME_CHEST_CAPACITY_PER_COMFORT` 5, `HOME_CHEST_STEP` 10, `HOME_SELL_REFUND` 0.5.
- `GameState` (HOME marker): `owns_furniture`, `get_furniture_problem` ("" = OK),
  `buy_furniture`, `get_furniture_sell_price`, `sell_furniture`, `get_home_comfort`,
  `get_comfort_max_hp`, `get_chest_capacity`, `get_chest_flowers`, `store_flowers`,
  `take_flowers`. **The one surgical line**: `get_player_max_hp()` adds
  `get_comfort_max_hp()` to the base before `Arcade.modify(..., &"max_hp")`.
- `Events`: `furniture_bought(furniture_id)`, `home_changed` (add both to the table in
  `docs/ARCHITECTURE.md`).
- `audio.gd` `CUE_SOUNDS`: `furniture_delivered` (crate_land), `furniture_sold` (poof),
  `chest_store` (harvest), `chest_take` (plant).
- `interior.gd` is NOT touched.

## Contract names
- Used: `Medals.bump("furniture_bought")`, `Medals.bump("chest_flowers_stored", n)`,
  `Arcade.modify(base, &"chest_capacity")`, `Events.nav_changed` (a solid piece appears or
  goes), `Events.stats_changed` (comfort changed: the player re-reads max health).
- Provided: the GameState functions above, group `home_room`.

## Save fields (`GameState.get_extra(&"home")`, no version bump)
- `"owned"`: array of bought piece ids (strings). Missing = nothing bought.
- `"chest"`: flowers in the chest. Missing = 0.

## Cut (not built, or built and removed)
- Free placing and moving furniture (a grid cursor "decorate" mode). Spots are fixed.
- The trophy shelf that shows your medals, and the wall lantern. Their pictures exist
  (`trophy_shelf.png`, `wall_lantern.png`) but they are not in the catalog: the wall has
  room for one more piece only (the portrait).
- Player 2 can't open the catalog or the chest (they are not in `Buddy.USABLE_SCRIPTS`,
  not my file); the popups are player 1's, like the shop.
- No own co-op or versus test; no night-only or daily extras; no upgrade for the chest
  (its size comes from comfort and the `chest_capacity` modifier only).

## Gotchas
- Spots are data: change `spot` / `size` in the catalog and `36_home` tells you what
  collides (`HomeLayout.check_catalog()`).
- Somebody standing where a bought solid piece appears is moved in front of it.
- Selling shrinks the chest; flowers above the new size stay until you take them out.
- Wall art carries its own wall shadow (24 px pad right and bottom, `WALL_ART_PAD`).
- `house_red.png` and `furniture/hd/table.png` are no longer used by the red house.

## Sounds wished for
A soft wooden "thunk" for a delivery, a lid creak + rustle for the chest, a page flip for
opening the catalog.

## For the lead at the merge
1. Keep my `red_house_interior.tscn` whole (nobody else owns it).
2. `game_state.gd`: the HOME marker block plus the one line in `get_player_max_hp()`.
3. Add `furniture_bought`, `home_changed` to the signal table in `docs/ARCHITECTURE.md`.
4. Run `python3 tools/i18n.py extract`: new strings are in `data/furniture/` and
   `scenes/home/`.
5. DAY: medals for `furniture_bought` / `chest_flowers_stored` and a `chest_capacity`
   perk are theirs to write; the counters and the modifier are already called.
6. Optional: add `catalog_table.gd` / `flower_chest.gd` to `Buddy.USABLE_SCRIPTS` if
   player 2 should open them.

## Checks run
- `SMOKE_ONLY=36_home`: passed. `SMOKE_ONLY=40_world,66_pad`: passed.
- Screenshots (`tests/shots/v10_home.gd`), one pass, looked at: the furnished room by day
  and at night, the catalog, the chest menu. Nothing broken; nothing was changed after it.
  Known and left as it is: the catalog's second row of cards needs scrolling (the focus
  scrolls it into view), and the right corner of the room is crowded when you own
  everything (flower stand, plant, gramophone, stove).
- Full gate `GODOT=<4.7.2> tools/run_checks.sh`, once, at the end: `ALL SMOKE TESTS PASSED`,
  `== All checks passed` (1528 checks ok, no FAIL, no SCRIPT ERROR).
