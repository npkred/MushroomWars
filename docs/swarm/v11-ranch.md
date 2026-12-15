# v0.12 swarm notes: RANCH

Animals that make things, in the west meadow. A second economy beside flowers, and the
source of `honey`, `snail_silk`, `beetle_milk`, `ladybug_egg` for CRAFT / FOLK.

## What is in
- **The sign** at the pen spot (always there, `[E] Animal pen for sale` / `[E] Ranch`): opens the
  `RanchMenu` (a `GameMenu` on layer 5). Inert while the tutorial runs.
- **The pen**: bought in the menu (70 coins + 10 wood). Centre (-520, 1140), 300 x 124 px, a
  gate gap of 52 px in the middle of the south rail. Rails are solid (physics layer 4, value 8;
  `Events.nav_changed`), one back sprite (back + side rails) and one front sprite per fence
  level, decor props inside are hidden. Inside: the feed trough, the shed (pen level 1+), one
  hive per bee colony; outside: the kennel and the watch beetle.
- **Animals** (bought in the menu, each with a name you can change with RENAME; price +25% per
  animal of the same kind you own):

  | Kind | Cost | Product (sell price) | Favourite treat |
  |---|---|---|---|
  | Bee Hive | 50 | `honey` (12), +1 per 6 blooming flowers on your fields, at most +2 | 3 flowers |
  | Ladybug | 70 | `ladybug_egg` (14) | 1 `herb` |
  | Silk Snail | 90 | `snail_silk` (16) | 1 `fiber` |
  | Dairy Beetle | 130 | `beetle_milk` (22) | 1 `berry` |

- **Mood 0..100** (starts at 55) decides the morning: below 30 nothing, 30+ one product, 65+ two,
  90+ three (an animal holds at most 4 until you collect).
  - Every dawn: ate a portion from the trough +10, hungry -18; not petted yesterday -6; bad
    weather (`rain`, `storm`, `snow`, `heat`) without a shed -15.
  - At once: petting +12 (once a day, E on the animal), its favourite treat +15 or 3 flowers
    as a snack +8 (once a day, E again after petting).
  - A rustler in the pen: -25 for everybody.
- **The trough** holds 8 portions (hold E at it, or FILL in the menu). A portion is 1 `fiber`,
  1 `berry`, 1 `herb` (the first you carry) or 2 flowers, so the ranch works without the other
  streams.
- **Collecting**: E on an animal with a bubble over it. Items go to the bag;
  `Events.progress_made(&"ranch", n)`, `Medals.bump("products_collected", n)`, score + xp.
  Petting: `progress_made(&"pet", 1)`. Buying / a birth: `Medals.bump("animals_owned")`.
- **Selling**: SELL in the ranch menu pays `GameState.get_ranch_product_price()` for every ranch
  product in the bag (the item "price" for GEAR's bag screen is the same number).
- **Babies**: a grown animal at mood 85+ has one baby per season if the pen has room (one birth
  per dawn). A baby is small, gives nothing for one dawn, then is a normal animal.
- **The night, one rule**: from night 2, one rustler (a blue minion with a sack, from the west
  edge) comes each night for an animal **unless the pen is guarded**: the watch beetle (120
  coins at the sign) or fence level 2. One warning (callout + message) when he appears. He
  rattles the gate for 5 s (10 s with fence level 1), scares everybody, grabs the last animal
  that is not a hive (only hives: he empties them) and carries it back west, slower. Knock him
  out: the animal is back. He gets home: it is gone. Dawn before he is home: it is back.
  With a watch beetle a message says he chased one away.
- **Shop upgrades** (FARM category): `ranch_pen` (2 levels: +2 animals each, level 1 = the shed),
  `ranch_fence` (2 levels), `ranch_feeder` (the trough fills 4 portions every dawn),
  `ranch_breeds` (3 levels: products counted as +10 mood each).
- Animals wander inside the fence (two walk frames), show name + mood while you stand by them,
  sleep at night (sleep frame; you can still collect).

## Files
- `scenes/ranch/ranch_area.tscn` + `ranch_area.gd` (`RanchArea`, group `ranch_area`: builds the
  world from the state, dawn, the rustler), `ranch_animal.gd` (`RanchAnimal`, group
  `ranch_animal`), `ranch_station.gd` (sign, trough), `ranch_watch.gd`, `ranch_menu.gd`,
  `rustler_job.gd` (a `night_job` for a summoned `Helper`, like RAID's `ThiefJob`).
- `data/ranch/ranch_catalog.gd` (`RanchCatalog`: looks and names), `data/items/items_ranch.gd`,
  `data/upgrades/ranch_*.tres`.
- `tools/render_v11_ranch.py` -> `assets/sprites/ranch/hd/` (28 PNGs, about 5 s).
- `tests/sections/33_ranch.gd` (100 check lines), `tests/shots/v11_ranch.gd` (7 shots).

## Contract names
- Items (mine): `honey`, `snail_silk`, `beetle_milk`, `ladybug_egg` (kind `product`).
- Items I take if you have them: `fiber`, `berry`, `herb` (feed, treats).
- `progress_made` kinds: `ranch`, `pet`. `Medals.bump`: `products_collected`, `animals_owned`.
- `GameState.get_weather()` is only called behind `has_method` (`is_ranch_bad_weather()`).
- State mods other streams may set (`Arcade.set_state_mods`): `ranch_mood` (good mood changes),
  `ranch_yield` (products of a morning), `ranch_price`, `ranch_capacity`. Example for SKILL's
  husbandry: `{&"ranch_mood": [0.0, 1.1]}`.

## Markers used
- `GameConfig` (`RANCH_*`), `GameState` (the whole "RANCH" block: reads, purchases, `ranch_dawn()`),
  `Events` (`ranch_changed`, `ranch_product_collected(item, amount, pos)`,
  `ranch_animal_petted(kind, pos)`, `ranch_rustler_warned(night)`,
  `ranch_animal_rustled(kind, saved)`), `audio.gd` `CUE_SOUNDS` (11 cues `ranch_*`, existing
  sounds), `upgrade_catalog.gd` `PATHS`.
- Saved in extras `"ranch"`: `pen`, `feed`, `watch`, `next_id`, `animals` (see the comment at the
  top of the GameState block). No `SAVE_VERSION` bump. Reading never creates it.

## Surgical edits (outside my files)
- `data/upgrades/upgrade_catalog.gd`: **the groundwork put the v0.11 markers AFTER the `]` that
  closes `PATHS`**, so paths added under a marker were outside the array (a parse error that
  stops GameState from loading). I moved the `]` below the last v0.11 marker. Every stream
  that adds an upgrade will have made the same fix: expect a (trivial) merge conflict there.
  `building_catalog.gd` has the same misplaced `]`; I did not touch it (no building of mine).

## For the lead at the merge
- **`ItemCatalog.get_name(id)` does not work**: called on the class, GDScript resolves it to
  `Resource.get_name()` of the script ("Expected 0 argument(s)"). I use my own
  `RanchCatalog.item_name(id)`. Rename the groundwork function (e.g. `item_name`) or tell the
  other streams.
- Scripted runs: only the rustler is behind `RanchArea.enabled_override` (-1 auto = off while
  `Arcade.paused`, 0, 1; `timing_scale` shrinks his delays). The dawn step is deterministic and
  does nothing without a pen, so old tests are unchanged.
- Text: new strings need `tools/i18n.py extract` + translations (menu, prompts, messages, the
  four upgrade names / descriptions, item names, animal names in `GameConfig.RANCH_NAMES` are
  NOT translated on purpose).
- Docs to write: a `CLAUDE.md` line (extras `"ranch"`, `RanchArea.enabled_override`, the pen is
  built from code at `GameConfig.RANCH_PEN_CENTER`: rerun nothing), the `Events` table in
  `ARCHITECTURE.md` (5 signals above), CHANGELOG / DEVLOG.
- The pen spot: the painted clearing at (-420, 1150) is small and a tree (trunk about
  (-645, 1384)) hangs over the ground south-west of it, a solid rock sits at about
  (-460, 1282). The pen stands at (-520, 1140) (x -670..-370, y 1078..1202): the clearing is
  inside its east half, nothing solid in the way (the test checks it). FOLK's festival ground
  (120, 1150) and CRAFT's yard are far away. If WILD or FOLK put something west of x -250
  between y 1050 and 1260, look at it together with `tests/shots/v11_ranch.gd`.
- `tools/render_terrain.py mask` was not rerun (no bare ground under the pen; it looks fine on
  grass).

## Left out
- Villagers with a day job tending the animals (the brief's optional point).
- No HUD widget (the brief gives RANCH no HUD region): the morning message, the bubbles over the
  animals and the menu carry the information.
- The rustler is not saved: after a mid-night load no rustler comes that night and an animal
  that was being carried is back in the pen.
- The trough and the shed are not solid; the sign has a small footprint.
- The co-op buddy can pet / collect / feed (same `interact(player)`), but only player 1 gets
  score. No pad button opens the menu directly: it opens from the sign (E / the pad's interact
  button) and is fully usable with a pad once open (focus on open, released on close).
- "Better breeds" is a number (extra mood), not new looks.

## Sounds wished for
A soft animal chirp for petting, a jar clink for collecting, a gate rattle, a bark-like click
for the watch beetle. (Now: `boing`, `harvest`, `impact_wood`, `raider_warcry`.)
