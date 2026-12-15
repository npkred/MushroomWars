# v0.12 swarm brief: "A deeper game"

(File name says v11 because the groundwork markers are tagged `v0.11`; the release is 0.12.0.)

The owner asked for a massive update that makes this an in-depth game. Seven streams build
it in parallel, each in its own git worktree; the lead merges, translates and writes the docs.

Read this file, then `CLAUDE.md`, then `docs/swarm/BRIEF_v10.md` sections "Shared rules",
"Screen and world space" and "Streams and file ownership" (the rules there still hold:
ownership, surgical edits, files nobody edits, art by Python tools, text through `tr()`,
tests, notes). Read `docs/ARCHITECTURE.md` for the systems you touch.

**The game in one breath:** a run is 12 days (70 s) and 12 nights (50 s). By day you farm,
sell, build, fish, forage; at night raid waves hit your village while you fight the blue
neighbor. v0.11 added a walkable south meadow (y 960..1490) that is still empty of things to
do, and switched perk cards off. Depth = systems that feed each other and give the player
decisions, not more random pickups. Everything must pay off inside the day/night rhythm.

**Work style (the owner's usage is limited):** build the complete feature, but the simplest
version that is really in the game and really matters. One screenshot pass to check the look,
one full gate run (`tools/run_checks.sh`) before you finish. Commit work in progress to your
worktree branch often (every finished piece), so nothing is lost if you are stopped. Do not
`git push`. No new sound files (existing sounds only, through cues). Art from your own
`tools/render_v11_<stream>.py` (reuse the SDF renderer helpers of an existing `render_v10_*.py`),
2x in an `hd/` folder shown at 0.5; UI icons may be drawn in code (see `perk_icon.gd`).

## Groundwork already in the code (contracts; don't break them)
- **The bag**: `GameState.add_item(id, n)`, `take_item(id, n) -> bool`, `get_item_count(id)`,
  `get_items()`, `has_items({id: n})`, `take_items({id: n}) -> bool`; signal
  `Events.items_changed(id, count)`. Saved in extras `"bag"`. Reading never creates it.
  Coins, flowers and wood stay their own counters (`GameState.coins`, `flowers`, `wood`).
- **Items**: `ItemCatalog.get_item(id)` / `get_name(id)` / `all()`. You list YOUR items in
  `data/items/items_<stream>.gd` (`const ITEMS`), one dictionary each:
  `{"id": &"stone", "name": "Stone", "desc": "...", "icon": "res://...png", "kind": &"material", "price": 2}`.
  Kinds: `material`, `food`, `gear`, `gift`, `product`, `tool`.
- **Calendar**: `GameState.get_season()` = `&"spring"`, `&"summer"`, `&"autumn"`, `&"winter"`
  (3 days each; `GameConfig.SEASON_DAYS`, `SEASONS`). Anyone may read it.
- **Saved state**: `GameState.get_extra(&"<stream>")` (lowercase stream name), as in v0.10.
  UI must peek (`GameState.extras.get("<stream>")`) without creating it: `02_v10_core` checks
  that a new game leaves `extras` empty. Do NOT bump `SAVE_VERSION`.
- **Stat bonuses**: `Arcade.set_state_mods(&"<stream>_<what>", {...})` (read `arcade.gd`
  "Stat modifiers (CONTRACT)" for the format and the stat names; TOWN's trinkets are an
  example). Never add math to scene scripts. A new stat name = `Arcade.modify(base, &"name")`
  inside a derived stat under your GameState marker.
- **Scene slots** (each a scene you own: add a script, children, anything):
  `Main/Season` (`scenes/season/season_director.tscn`), `Main/Skills` (`scenes/skills/skills_director.tscn`),
  `Main/Craft` (`scenes/craft/craft_director.tscn`), `Main/Gear` (`scenes/gear/gear_director.tscn`),
  `Main/Folk` (`scenes/folk/folk_director.tscn`); world slots with `y_sort_enabled` (children at
  world positions): `Overworld/YSort/Wild` (`scenes/wild/wild_area.tscn`), `Overworld/YSort/Ranch`
  (`scenes/ranch/ranch_area.tscn`), `Overworld/YSort/CraftYard` (`scenes/craft/craft_yard.tscn`),
  `Overworld/YSort/FolkPlaces` (`scenes/folk/folk_places.tscn`).
- **Input actions**: `open_bag` (I, GEAR), `open_skills` (L, SKILL), `open_journal` (N, FOLK).
  Rebindable; prompt tokens `[I]`, `[L]`, `[N]` go through `Controls.fill_prompt()`. No pad
  buttons yet (say so in your notes; menus must still work with a pad once open).
- **Markers** (add only below YOUR `v0.11 [STREAM]` marker): `data/game_config.gd`,
  `scripts/autoload/game_state.gd`, `scripts/autoload/events.gd`, `audio.gd` `CUE_SOUNDS`,
  `upgrade_catalog.gd` and `building_catalog.gd` `PATHS`.
- Tests: `tests/sections/<NN>_<stream>.gd`, `func run(t)`: GEAR=26, SEASON=32, RANCH=33,
  CRAFT=37, FOLK=46, SKILL=52, WILD=74. Shots: `tests/shots/v11_<stream>.gd`. Groundwork test:
  `02_v11_core.gd` (keep it passing). Notes for the lead: `docs/swarm/v11-<stream>.md`
  (what you built, numbers, signals you added, surgical edits, what you left out, known issues).
- **Scripted runs** (`Arcade.paused` is true in every test): anything on a timer or random
  (weather, creatures, daily visits, drops) is OFF unless your own `enabled_override` is set,
  so the old tests behave as before. The tutorial tests (`64_onboarding`) must still pass.
- Perk cards are off (`GameConfig.PERK_CARDS`). Do not add perks.

## Names other streams call (cross-stream contracts; use exactly these)

Item ids (the stream that lists it in its items file; anyone may give or take them):

| Stream | Items |
|---|---|
| WILD | `stone`, `ore`, `crystal`, `fiber`, `bug_shell` (materials) |
| RANCH | `honey`, `snail_silk`, `beetle_milk`, `ladybug_egg` (products) |
| CRAFT | `fish`, `berry`, `herb` (food materials; CRAFT makes fishing and foraging also give them), `meal_stew`, `meal_pie`, `meal_tea`, `meal_feast` (food), `fertilizer`, `bandage`, `bomb`, `scarecrow_kit` (tools), plus whatever else its recipes make |
| GEAR | every gear piece `gear_<name>` (kind `gear`); these four are crafted by CRAFT and MUST exist: `gear_wood_shield`, `gear_ore_blade`, `gear_shell_armor`, `gear_crystal_charm` |
| FOLK | gift-only items if it needs any (`gift_<name>`) |

| What | Who provides | Who uses |
|---|---|---|
| `Events.progress_made.emit(&"<kind>", n)` with the kinds below | every stream | SKILL (skill xp, goals) |
| `Medals.bump("<stat>")` with the stats below (safe for unknown names) | every stream | SKILL writes the medals |
| `GameState.get_weather() -> StringName` (`clear`, `rain`, `storm`, `heat`, `snow`, `fog`), `Events.weather_changed(kind)`, `Events.season_changed(season)` | SEASON (under its markers) | others guard with `GameState.has_method("get_weather")` |
| `GameState.get_skill_level(&"<skill>") -> int` (skills: `farming`, `combat`, `woodcraft`, `fishing`, `mining`, `cooking`, `husbandry`, `charm`) | SKILL | others guard with `has_method` |
| group `gift_target` + method `receive_gift(item_id) -> bool` on a named villager | FOLK | anyone |
| group `workstation` (things you craft at) | CRAFT | SKILL/FOLK may look for them |
| `Events.nav_changed` after adding/removing solids | WILD, RANCH, CRAFT | Nav |

| Stream | `progress_made` kinds | `Medals.bump` stats |
|---|---|---|
| SEASON | `weather_day` (a day of bad weather survived) | `seasons_seen`, `storms_survived` |
| CRAFT | `craft`, `cook`, `eat` | `items_crafted`, `meals_cooked` |
| WILD | `mine`, `creature`, `explore` | `rocks_mined`, `creatures_beaten`, `mine_depth`, `relics_found` |
| GEAR | `equip`, `loot` | `gear_found`, `rare_gear_found` |
| FOLK | `gift`, `friend`, `story` | `gifts_given`, `friends_made`, `story_chapters` |
| RANCH | `ranch` (a product collected), `pet` | `products_collected`, `animals_owned` |
| SKILL | | `skill_levels` |

## Screen and world space
HUD: nobody edits `hud.gd`; your widget is your own Control on your own CanvasLayer 3, hidden
while a menu is open and while the tutorial runs. Regions (1920x1080 UI space):
- SEASON: season + weather chip, x 1100..1340, y 20..70 (right of the clock).
- CRAFT: active meal buff chip, x 20..320, y 700..760.
- Everything else: full-screen `GameMenu`s on layer 5 (see `scenes/town/` boards for the
  pattern: pause-free, Esc closes, focus on open), `Events.show_message`, banners, float text.

World (overworld x -1440..1920; village band y 500..890; road about y 860..900; south meadow
y 960..1490; `tools/render_terrain.py` already painted bare clearings at (-1150, 1420),
(-420, 1150), (560, 1440), (1560, 1180), a trail across y ~1290 and footpaths down from the
road at x -900, 120, 1180). Trees `Tree9..24` stand in the meadow (see `overworld.tscn`).
Take a screenshot to check your spot is free and reachable. If a tree or prop is in your way
tell the lead in your notes (nobody edits `overworld.tscn` or the prop layout).
- WILD: the east half of the meadow (x 300..1900, y 960..1490): mine entrance at the clearing
  (1560, 1180), ruins at the clearing (560, 1440). Its underground room at x 8000 (rooms are
  areas in the same world: decision 0007; use the `Interior` + `Door` pattern like TOWN did).
- RANCH: the west meadow (x -1400..-250, y 960..1490), pen at the clearing (-1150, 1420) or (-420, 1150).
- CRAFT: the yard south of the road by your house, around (330, 990), about 220 x 90.
- FOLK: homes/spots for its named folk inside the village band wherever free; the festival
  ground in the meadow around (120, 1150).
- SEASON: the whole screen (tint, particles), no world objects except puddles/snow decor.

## Streams

### SEASON — seasons and weather that change how you play
- Each season (3 days) changes the look (ground/foliage tint through a `CanvasModulate`-safe
  way: check `WorldMood`, `ScreenFx`, `NightGlow`; falling leaves, snow, pollen particles) and
  the rules: flower kinds grow faster or slower by season (table in GameConfig per
  `FlowerCatalog` kind), market prices lean by season, winter is harsh (slow growth, short days
  feel: keep the day length, change the light), spring is generous.
- Weather rolls each dawn from the season's table and is forecast one day ahead (the fortune
  teller / the chip): `rain` waters every outdoor crop spot and refills the can, `storm` = rain
  + lightning that can strike (a tell, then damage to whoever stands there, raiders included),
  `heat` dries spots faster, `snow` slows everyone outdoors a little and freezes the pond,
  `fog` shortens sight (enemies get close before you see them: a dark vignette, turrets shorter range).
- Night raids know the weather (e.g. storm nights: fewer but tougher, through WaveDirector's
  numbers in ONE surgical place).
- HUD chip (season icon, day in season, today's weather, tomorrow's forecast).
- Owns: `scenes/season/**`, `tools/render_v11_season.py`. Surgical: one line in a growth /
  drying derived stat, `get_flower_price()` (one factor), WaveDirector (one hook).

### SKILL — you get better at what you do (replaces perk cards) + medals + goals
- Eight skills: `farming`, `combat`, `woodcraft`, `fishing`, `mining`, `cooking`, `husbandry`,
  `charm`. Each has levels 1..10 and earns xp from what the player actually does: listen to
  existing `Events` (harvest, watering, KOs, chops, fish, builds, sales...) and to
  `progress_made` kinds in the table (mine, craft, cook, ranch, gift...). No other stream calls you.
- Every level gives a small fixed bonus (state mods), and levels 3, 6, 10 unlock a named
  "technique" the player CHOOSES between two (a real decision, kept for the run; examples:
  farming 3 = "Green Thumb" golden-flower chance OR "Bulk Sower" plant a whole field with one
  hold; combat 6 = "Second Wind" heal on KO OR "Heavy Hands" knockback). About 24 choices total;
  implement each for real through mods or small hooks in your own files (`PerkEffects` is the
  pattern for special effects; you may reuse its effects).
- Skills screen on `open_skills` (L): 8 bars, level, next unlock, chosen techniques, pending
  choices. A skill-up shows a callout; a pending choice shows a small pulsing chip you make.
- Saved per run in extras `"skill"`. `GameState.get_skill_level()`.
- Content: about 25 new medals for every `Medals.bump` stat in the table (reuse icon names or
  `make_medal_art.py`), daily goals for the new `progress_made` kinds (only offered when the
  thing exists: see `Progress._is_available()`), fix "Perk Hoarder" (make it a skill medal),
  update the count tests (`50_arcade`, `60_meta`).
- Owns: `scenes/skills/**`, `data/skills/**`, `data/medals/**`, `data/goals/**`,
  `tools/make_medal_art.py`. Surgical: `progress.gd` availability arms, count lines in tests.

### CRAFT — materials become things: workbench, cooking pot, recipes
- A yard with a **workbench** and a **cooking pot** (interactables in your world slot, group
  `workstation`). E opens a recipe menu (`GameMenu`): what you can make, what it needs
  (bag items, wood, coins, flowers), craft one / craft max.
- About 22 recipes with real uses: **meals** (eat from the bag menu or a quick key in your
  menu: a timed buff through state mods; one meal buff at a time; shown in your HUD chip),
  **fertilizer** (use on a field: faster growth or +yield for the day), **bandage** (heal),
  **bomb** (a throwable using `Events.explosion`), **scarecrow kit** (place by a field: thieves
  and tramplers avoid it for a day: check RAID's code), arrows in bulk, wall/trap parts cheaper,
  the four `gear_*` pieces in the items table (the recipe consumes materials and calls
  `GameState.add_item(&"gear_...")`; GEAR does the rest), a **seed press** (flowers -> seeds of
  a chosen kind) and a few upgrades of the stations themselves (unlock tiers of recipes).
- Make fishing and foraging ALSO give `fish` / `berry` / `herb` items (surgical in `scenes/day/`).
- Using an item: `Craft.use_item(id) -> bool` on your director for the usable ones, and tell
  GEAR's bag screen through group `item_user` + method `use_item(id) -> bool`,
  `can_use_item(id) -> bool` (GEAR's screen calls every node in that group).
- Owns: `scenes/craft/**`, `data/recipes/**`, `data/items/items_craft.gd`, `tools/render_v11_craft.py`.

### WILD — the meadow is alive: mining, creatures, a mine with floors, ruins
- **Mineable rocks and ore veins** in the east meadow (hold E with any weapon; a pickaxe
  upgrade in the shop makes it faster): `stone`, `ore`, rare `crystal`; they respawn after days.
  **Fiber plants** to cut for `fiber`.
- **Creatures** by day and night in the meadow: at least 4 kinds with different behaviour
  (a timid one that flees and drops `fiber`, a beetle that charges (`bug_shell`), a slug that
  heads for your crops and eats them unless stopped, a night stalker that only appears in the
  dark and hits hard). They use `Nav`, `HealthComponent`, the `Combat` hit rules (make them
  hittable by day: group `any_time_target` is for guns; check `Combat.try_hit` and add ONE
  surgical arm for group `wild_creature`), drop items, give score/xp like other KOs.
- **The mine**: an entrance in the meadow leading to an underground room (x 8000) with 5
  floors of increasing danger (one room re-dressed per floor is fine: seeded rocks, veins and
  creatures; stairs down appear when the floor is cleared or the stairs rock is found; the
  deepest floor reached is saved). Time keeps running outside: staying down at dusk is a risk.
  A boss-ish guardian on floor 5 with a guaranteed `crystal` hoard and a relic.
- **Ruins**: a small site with 3 buried relics over a run (dig spots that change each day);
  relics are items worth a lot or wanted by FOLK (`relic_<name>` in your items file).
- Owns: `scenes/wild/**`, `data/items/items_wild.gd`, `tools/render_v11_wild.py`, one shop
  upgrade (`data/upgrades/wild_pickaxe.tres`). Surgical: `Combat` (one arm), nothing else.

### GEAR — a bag, equipment slots, loot with rarity
- **Bag screen** on `open_bag` (I): a grid of everything in the bag (icons from the item
  catalog, counts, description, sell price, "use" for usable items via group `item_user`,
  "sell" at any time for half price or full price at the shop: keep it simple), and the
  **equipment** panel: 4 slots (`head`, `body`, `hand`, `charm`).
- **Gear pieces** (about 24 across the slots, rarities common / rare / epic / legendary, each
  with 1 to 3 stat lines and the legendary ones with a unique effect): data in
  `data/gear/gear_catalog.gd`, listed as items (`gear_<name>`, kind `gear`). Equipped gear
  applies through state mods (`gear_head`, ...). A piece shows on the player (a small overlay
  sprite on the cap/body is enough: check `CharacterLook`; do not break it).
- **Loot**: raiders, the neighbor, bosses, loot goblin, supply crates and WILD creatures (via
  group `wild_creature` + their `gone`/KO signal if present; guard it) can drop gear: a glowing
  pickup with a rarity colour beam; drop chances and rarity weights by night number and
  difficulty in GameConfig. Bosses drop a guaranteed rare+. Off in scripted runs unless
  `drop_chance_override`.
- **Upgrading**: at the tinkerer (TOWN owns him: add ONE entry point surgically) or in the bag:
  spend `ore`/`crystal` + coins to raise a piece +1..+3; salvage unwanted gear into `ore`.
- Saved in extras `"gear"` (equipped ids, upgrade levels). Co-op buddy: no gear (note it).
- Owns: `scenes/gear/**`, `data/gear/**`, `data/items/items_gear.gd`, `tools/render_v11_gear.py`.
  Surgical: one line each where the droppers die (prefer listening to existing `Events` KO signals).

### FOLK — named villagers, friendship, requests, the feud's story, a seasonal festival
- **Six named folk** with a face/colour of their own (reuse the villager renderer with new
  palettes/hats: find the tool), a home spot, a daily routine (2 or 3 places by time of day
  through `Nav`), likes and dislikes. Talk (E): a line that depends on friendship, season,
  weather (guarded), last night's result. Dialogue is short, funny, in character.
- **Friendship** 0..5 hearts each: talking once a day, gifts from the bag (`receive_gift`;
  loved / liked / neutral / disliked items: use the item ids in the table above and flowers),
  finished requests. Each heart level pays something real and different per person (a discount,
  a daily gift, a helper at night who fights beside you, a recipe hint, a unique gear piece
  via `GameState.add_item` if the id exists, a permanent stat mod).
- **Requests**: each folk asks for things over the run (bring 3 `honey`, KO 5 creatures, plant
  a field of moonbells...). TOWN already has a quest board: read `scenes/town/` and make yours
  personal requests in the journal, not a second board.
- **The feud's story**: 6 short chapters unlocked by run progress and friendship (why the
  blue neighbor hates you; told through folk dialogue, letters in the mailbox by your house,
  and one meeting with a blue-side villager who secretly trades with you). The last chapter
  changes the Final Night a little (an ally or a taunt) — keep it safe: text + one small effect.
- **Festival**: on the last day of each season a festival at the meadow ground by day: a
  decorated square, folk gather, one small contest that fits (biggest harvest of the day, a
  fishing count, a target shoot using `Main/Fun`'s range if easy) with a prize.
- **Journal** on `open_journal` (N): folk (hearts, likes found so far), requests, story chapters.
- Owns: `scenes/folk/**`, `data/folk/**`, `data/items/items_folk.gd`, `tools/render_v11_folk.py`.

### RANCH — animals that make things, in the west meadow
- A **pen** you build (a `BuildingData` on your own spot in the west meadow, or bought at a
  sign there: your call, but saved and nav-solid) and **animals** you buy and name: bees
  (a hive: `honey`, more next to blooming fields), snails (`snail_silk`), dairy beetles
  (`beetle_milk`), ladybugs (`ladybug_egg`). Each kind has a need (feed: flowers / `fiber` /
  `berry`; pet daily; shelter in bad weather: guard `get_weather`) and a mood 0..100 that
  sets how much and how good the product is. Collect products with E each morning.
- Animals wander inside the pen (small sprites with 2 or 3 frames from your tool, y-sorted),
  react to petting (hearts), sleep at night. Night raids can scare or steal them unless a
  fence level or a guard dog-like "watch beetle" protects them (one clear rule, one warning).
- Products sell for good coins (a second economy beside flowers) and feed CRAFT's recipes.
- A ranch upgrade track in the shop (bigger pen, auto-feeder, better breeds) through
  `UpgradeData` under your marker; animals can have one baby per run stage if happy.
- Villagers with the right day job can tend animals if easy (optional; read `v08-jobs`).
- Saved in extras `"ranch"`. Off-timer behaviour in scripted runs behind `enabled_override`.
- Owns: `scenes/ranch/**`, `data/ranch/**`, `data/items/items_ranch.gd`,
  `data/upgrades/ranch_*.tres`, `tools/render_v11_ranch.py`.
