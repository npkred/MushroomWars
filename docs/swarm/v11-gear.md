# v0.12 swarm: GEAR (a bag, equipment slots, loot with rarity)

Branch notes for the lead. Everything below is in and tested (`tests/sections/26_gear.gd`,
shots `tests/shots/v11_gear.gd`).

## What is in
- **Gear catalog** `data/gear/gear_catalog.gd` (`GearCatalog`): 24 pieces, 6 per slot (`head`, `body`,
  `hand`, `charm`), per slot 2 common, 2 rare, 1 epic, 1 legendary; 1 to 3 stat lines each
  (`mods` = `{stat: [add, mult]}`), legendaries have an `effect`. `data/items/items_gear.gd`
  lists the same array as its `ITEMS`, so every piece is a bag item (`gear_<name>`, kind `gear`).
  The four crafted ids exist and never drop: `gear_wood_shield` (hand, common),
  `gear_ore_blade` (hand, rare), `gear_shell_armor` (body, rare), `gear_crystal_charm` (charm, epic).
- **Equipment** (`Main/Gear`, `GearDirector`, group `gear_director`): `equip(id)` takes the piece out of the
  bag, `unequip(slot)` puts it back. Worn bonuses are Arcade states `gear_head`, `gear_body`, `gear_hand`,
  `gear_charm` (+ `gear_moon` at night for Moonfang); `apply()` runs at start, after a load, at dawn and dusk
  and after every change. Saved in extras `"gear"`: `{"equipped": {slot: id}, "levels": {id: 0..3}}`
  (reading never creates it: `GameState.get_equipped()`, `get_gear_level()`).
- **New stat `armor`**: `GameState.get_gear_armor()` = `Arcade.modify(0, &"armor")`, capped at
  `GEAR_ARMOR_CAP` (0.6). Other streams may add `armor` to their own state mods.
- **Legendary effects** (numbers in GameConfig): Sporeking Crown heals 4 HP per knock-out, Bramble Mail
  bursts thorns around you when hit (`Combat.blast`, 14 damage, 110 px, every 3 s at most; night only like
  every blast), Moonfang x1.3 damage at night, Lucky Clover +3 coins per knock-out.
- **Loot**: `Events.enemy_knocked_out` (kinds `minion`, `raider`, `neighbor`, `boss`, `goblin`; an emitter
  in group `wild_creature` counts as `creature` whatever kind it sends) and the `crate_open` cue may drop a
  `GearPickup` (`scenes/gear/gear_pickup.gd`: pops out, bobs under a beam in the rarity colour, flies to you
  inside the magnet radius, gone after 60 s). Chances `GEAR_DROP_CHANCE` (minion 5 %, raider 7 %, neighbor
  30 %, boss 100 %, goblin 60 %, creature 6 %, crate 25 %); at most 3 drops a night from ordinary enemies.
  Rarity weights 72 / 22 / 5 / 1 on night 1, shifting by -3 / +1.5 / +1 / +0.5 per night; the non-common
  weights x 0.8 / 1 / 1.3 / 1.6 by difficulty; bosses and the goblin drop rare or better.
  **Off in scripted runs** unless `GearDirector.drop_chance_override` (= `GameState.gear_drop_chance_override`) >= 0.
- **Upgrading** +1..+3 (each level +25 % of the piece's bonuses; the level belongs to the piece's id):
  ore 2 / 4 / 6, crystal 0 / 1 / 2, coins 30 / 70 / 140 x 1 / 1.5 / 2.2 / 3 by rarity. At the tinkerer coins
  x0.7. **Salvage**: a bag copy becomes 1 / 2 / 4 / 8 ore (+1 per level).
- **Bag screen** (`scenes/gear/bag_screen.gd`, a `GameMenu` on layer 5, `open_bag` = I, also closes it):
  the four slots + the summed bonuses, a grid of everything in the bag (gear first by rarity; an id with no
  catalog entry shows its id and a plain sack icon), a detail panel with WEAR / TAKE OFF / UPGRADE /
  SALVAGE / SELL / SELL ALL / USE. USE appears when a node in group `item_user` answers
  `can_use_item(id)` true, and calls its `use_item(id)`. Selling pays half the item's `price`, the full
  price while the player stands in the shop room.
- **Worn look** (`scenes/gear/gear_look.gd`): a `GearLook` child of the player's `Sprite2D` with the icon of
  the head piece on the cap, the body piece on the stem and the charm at his side. `CharacterLook` is not
  touched. Hidden while knocked out and while rolling. The hand piece is not shown.
- **Art**: `tools/render_v11_gear.py` (Pillow, flat icons, deterministic) -> `assets/sprites/gear/hd/*.png`
  (24 pieces + `unknown_item.png`).

## Names for others
- `GameState`: `get_equipped(slot)`, `get_gear_level(id)`, `get_gear_mods(id, level = -1)`, `get_gear_armor()`,
  `get_gear_drop_chance(kind)`, `get_gear_rarity_weights(night, min_rarity)`, `get_gear_upgrade_cost(id, forge)`,
  `get_gear_salvage_ore(id)`, `get_item_sell_price(id, at_shop)`, var `gear_drop_chance_override`.
- Signals (events.gd, GEAR marker): `gear_changed(slot)`, `gear_dropped(item_id, world_position, rarity)`,
  `gear_picked_up(item_id, rarity)`, `open_bag_requested(forge)`. Add them to the ARCHITECTURE table.
- `Events.progress_made`: `equip` (a piece put on), `loot` (a piece picked up).
  `Medals.bump`: `gear_found`, `rare_gear_found` (rare or better).
- Cues (audio.gd, existing sounds): `gear_drop`, `gear_drop_rare`, `gear_pickup`, `gear_equip`,
  `gear_upgrade`, `gear_salvage`, `gear_thorns`.
- Giving a piece: `GameState.add_item(&"gear_...")`; the player wears it from the bag.
- `GearDirector.spawn_pickup(id, pos)` drops a chosen piece (FOLK / WILD rewards can use it:
  `get_tree().call_group("gear_director", "spawn_pickup", id, pos)`).

## Surgical edits
- `scenes/town/ui/town_board.gd` `_build_tinker()`: one button "UPGRADE GEAR" (`buttons["Forge"]`) that closes
  the board and emits `Events.open_bag_requested(true)`. Nothing else outside my markers and files.
- No edits where droppers die: everything listens to existing events.

## For the lead at merge
- **`ItemCatalog.get_name(id)` can fail at run time** ("Invalid call to function 'get_name' in base
  'GDScript'. Expected 0 argument(s)"): a script class also has `Resource.get_name()`, and some call sites
  resolve to that one. It happened in `bag_screen.gd`; I call `GearCatalog.item_name(id)` instead (same
  text). Other streams that call `ItemCatalog.get_name()` may hit it: consider renaming it
  (`ItemCatalog.name_of`) in the groundwork.
- Translations: new strings are in `gear_catalog.gd` (names, descriptions, `EFFECT_TEXT`, `STAT_INFO`
  captions: translated through `TranslationServer.translate()`), GameConfig (`GEAR_RARITY_NAMES`,
  `GEAR_SLOT_NAMES`), `bag_screen.gd`, `gear_director.gd`. Run `tools/i18n.py extract`; check that it picks up
  the catalog's `"name"` / `"desc"` keys.
- No pad button opens the bag yet (`open_bag` has only the key); once open the menu works with a pad
  (focus on open, B closes, focus follows the grid).
- Medals / goals for `gear_found`, `rare_gear_found`, `equip`, `loot` are SKILL's.
- WILD: creatures must emit `Events.enemy_knocked_out(self, pos, kind)` and be in group `wild_creature`
  to drop gear; if they only have their own `gone` signal nothing drops.
- CRAFT's `ore` / `crystal` are WILD's items: until WILD is merged the upgrade costs show the ids as names.

## Left out / known issues
- Co-op buddy: no gear (one bag, one set, on player 1). Versus: the piloted neighbor has none either.
- Armor is applied right AFTER a hit lands (the director heals the share back on `Events.player_hurt`),
  because `player.gd` is not mine: the damage number shows the full hit, and a hit that knocks you out is
  not softened. One line in `Player.take_damage()` (`amount -= roundi(amount * GameState.get_gear_armor())`)
  would make it exact; then remove the heal in `GearDirector._on_player_hurt`.
- Pickups on the ground are not saved (a mid-night save loses them).
- An upgrade level belongs to the piece's id, not to one copy: two Lucky Pebbles share it. Selling or
  salvaging the last copy forgets the level.
- No FOLK-only unique piece: any of the 24 ids can be given with `add_item`.
- The body piece on the player is small (the stem is mostly face); a hat reads best.
- Selling in the bag is not counted as `sell` progress (flowers only, as before).
