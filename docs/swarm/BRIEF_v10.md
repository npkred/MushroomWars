# v0.10 swarm brief: "More to do, more to defend"

The owner pasted the roadmap's whole idea list, the "Later" list and the known issues: that
is the order. Nine streams build it in parallel, each in its own git worktree; then the lead
merges, translates the new text, and writes the docs. Not in this build (the lead tells the
owner): true online play (Steam Remote Play Together covers it) and real recorded sounds.

Read this whole file, then `CLAUDE.md` (project rules and gotchas), `docs/ARCHITECTURE.md`,
and the notes of the systems you touch (`docs/swarm/*.md`: `BRIEF_v07.md` explains guns,
waves, villages, defenses; `v08-duel.md` the neighbor; `v09-*.md` runs, two players,
tutorial, pad). `BRIEF.md` (v0.6) "Technical art rules" is still the art standard.

**The game in one breath:** a run is 12 days (70 s) and 12 nights (50 s). By day you farm,
sell, build; at night raid waves hit your village while you fight the blue neighbor and raid
his side. Everything new must pay off inside that rhythm: quick to start, quick to finish,
readable at a glance. Numbers go in `GameConfig` under your marker.

## Groundwork already in the code (contracts; don't break them)
- **Save format v10: `GameState.extras`**. `GameState.get_extra(&"<stream>")` gives you a
  mutable Dictionary that is saved with the game and cleared by a new game. It goes through
  JSON: String keys, numbers, strings, bools, arrays, dictionaries; numbers come back as
  floats (cast when you read); a missing key must mean "default". Use it (or a `saveable`
  node with its own `save_id`) for everything you persist. Do NOT bump `SAVE_VERSION`
  (exception: SAVE).
- **`Nav` autoload** (`scripts/autoload/nav.gd`, PATH builds it): `next_point(from, to)`,
  `is_walkable(pos)`, `nearest_walkable(pos)`, `request_rebuild()`. Today it answers with
  straight lines, so you can call it now. **`Events.nav_changed`**: emit it when you add,
  move or remove something solid (a wall, a pond, a wrecked building).
- **Crop contract** (`CropSpot`, FARM's file): `trample(by = null) -> bool` kills whatever
  grows there; `steal_bloom(by = null) -> int` empties a bloom and returns the flowers taken.
  Signals `Events.crop_trampled(pos, team)` and `crop_stolen(pos, team, amount)`.
- **Flowers stay ONE counter.** `GameState.flowers` is the number of sellable flower units,
  `add_flowers()` / `sell_all_flowers()` / `get_flower_price()` stay as they are. Flower
  kinds differ in what they cost, need and yield, never in a second currency.
- **Scene slots** (each a scene you own; add a script, children, anything):
  `Overworld/YSort/FarmWorks` (`scenes/farm/farm_works.tscn`, FARM),
  `Overworld/YSort/DayActivities` (`scenes/day/day_activities.tscn`, DAY),
  `Overworld/YSort/ArmsField` (`scenes/arms/arms_field.tscn`, ARMS),
  `Overworld/YSort/TownArea` at `GameConfig.TOWN_AREA_ORIGIN` = (6600, 0)
  (`scenes/town/town_area.tscn`, TOWN), `Main/Raid` (`scenes/raid/raid_director.tscn`, RAID),
  `Main/Rival` (`scenes/rival/rival_director.tscn`, RIVAL). The YSort slots have
  `y_sort_enabled`: children at world positions sort with everything else.
  `Overworld/Markers/TownOutside` (1760, 884) is where you stand after leaving the town.
- **Input actions**: `build_mode` (B, pad: click the left stick; ARMS) and `cycle_seed`
  (G, pad: click the right stick; FARM). Both are rebindable and have prompt tokens
  (`"[B] Build"`, `"[G] Next seed"` go through `Controls.fill_prompt()`).
- **Markers** (add only below YOUR marker): `data/game_config.gd`
  (`# --- v0.10 [FARM] ...`), `scripts/autoload/game_state.gd` (vars and derived stats),
  `scripts/autoload/events.gd` (signals; also add the row to your notes, the lead updates
  the ARCHITECTURE table), `audio.gd` `CUE_SOUNDS` (existing sound files only),
  `building_catalog.gd` and `upgrade_catalog.gd` `PATHS`.
- Test sections: SAVE=04, PATH=11, RIVAL=15, ARMS=25, FARM=31, DAY=34, HOME=36, TOWN=45,
  RAID=73 (`tests/sections/<NN>_<stream>.gd`, `func run(t)`). Shots:
  `tests/shots/v10_<stream>.gd`. The groundwork test is `02_v10_core.gd` (keep it passing).

## Names other streams call (cross-stream contracts)
You build your side; the other side is written against the same names at the same time.
Use exactly these.

| What | Who provides | Who uses |
|---|---|---|
| `Medals.bump("<stat>")` with the stats in the table below | every stream | DAY writes the medals |
| `Events.progress_made.emit(&"<kind>", n)` with the kinds below | every stream | DAY writes daily goals, TOWN writes quests |
| `Arcade.modify(base, &"<stat>")` with the modifier names below, inside your derived stats | every stream | DAY writes the perks |
| `GameState.refill_watering_can() -> int`, `get_can_water()`, `get_can_capacity()` | FARM | DAY (the pond may refill the can; guard with `has_method`) |
| group `water_source` (nodes the can refills at) | FARM defines; the well joins it | DAY's pond may join |
| `Events.nav_changed` after placing / removing solids | ARMS, DAY (pond), RAID (wrecked huts) | PATH |
| `CropSpot.trample()` / `steal_bloom()` | FARM keeps them | RAID, RIVAL |
| `GameState.get_flower_price()` stays the one price | (exists) | TOWN may add a daily market factor inside it (one line calling its own function) |
| a boss exposes `boss_kind: StringName` on its `BossBrain` | RIVAL | SAVE (stores it with the HP) |

Stats to bump (lifetime counters; `Medals.bump` is safe to call for unknown names):

| Stream | `Medals.bump` stats | `progress_made` kinds | `Arcade.modify` names |
|---|---|---|---|
| FARM | `rare_flowers` (a non-daisy bloom harvested), `well_refills`, `sprinkler_waters` | (existing `plant`, `water`, `harvest`) | `can_capacity`, `sprinkler_speed` |
| DAY | `fish_caught`, `big_fish`, `forage_found` | `fish`, `forage` | `fish_bite_time`, `forage_reward` |
| HOME | `furniture_bought`, `chest_flowers_stored` | | `chest_capacity` |
| RAID | `thieves_stopped`, `blue_buildings_wrecked` | `defend_field`, `wreck_blue` | |
| RIVAL | `ambushes_won`, `new_bosses_beaten` | | |
| ARMS | `traps_sprung`, `walls_placed`, `snail_kos`, `arrows_crafted` | `trap` | `trap_damage`, `arrow_capacity` |
| TOWN | `quests_done`, `town_purchases` | `quest` | `quest_reward` |

## Screen and world space (so nothing overlaps)
HUD (1920x1080 UI space). Nobody edits `hud.gd`. Your widget is your own Control on your own
CanvasLayer (layer 3), made by your slot scene, hidden while a menu is open
(`Events.menu_visibility_changed`) and while the tutorial runs. Regions:
- FARM (water gauge, seed chip): x 20..320, y 770..860 (above the weapon slots).
- TOWN (quest tracker): x 1590..1900, y 330..560 (under the score panel).
- ARMS (build-mode bar): x 560..1360, y 860..930, only while build mode is on.
- DAY (fishing meter): around the player or x 760..1160, y 700..820, only while fishing.
- HOME, SAVE: popups / title screen only. RAID, RIVAL: `Events.show_message`, banners
  (`Events.banner_requested`), callouts. No new permanent HUD.

World (overworld x -1440..1920, walk area y 500..890; see `overworld.tscn` for what stands
where; take a screenshot to check your spot is free and reachable):
- FARM: the well near (40, 640), between the fields and the shop.
- DAY: the pond around (880, 560), about 230 x 110 (solid water); forage spots anywhere free.
- ARMS: free placement on the player's side (x < 1050), never on a footprint, door or lot.
- RAID: his village (x 1250..1880) and the way to your fields.
- TOWN: its own room at x 6600 (like the interiors at 2400 / 3800 / 5200, decision 0007).

## Streams and file ownership
Only edit files you own, your markers, and the surgical edits your section allows. A
"surgical edit" is a call or a few lines in a file someone else owns: put the real code in
your own file or your own function, touch as few existing lines as you can, never reformat.
Need more? Write it in your notes for the lead.

Files NOBODY edits: `project.godot`, `scenes/main/main.tscn`, `scenes/world/overworld.tscn`,
`scenes/ui/hud/**`, `scenes/ui/shop_menu/**`, `scenes/ui/build_menu/**`,
`scenes/ui/town_menu/**`, `scripts/autoload/loc.gd`, `assets/i18n/**`, `tools/i18n.py`,
`tools/make_sounds.py`, `tests/smoke_test.gd`, the docs listed under "Shared rules".

### FARM — flower kinds, a watering can that runs dry, the well, the sprinkler
- **Flower kinds** (4 to 5; the current flower stays the default "daisy" with its art and
  numbers). Each kind has its own seed cost, growing time, thirst, yield and one twist
  (examples: a fast cheap one; a slow one with a big yield; one that only grows at night;
  a thorny one that hurts whoever tramples or steals it, using the `by` argument). Data in
  `data/flowers/flower_catalog.gd`. The kind is saved per spot (a missing kind = daisy).
  Choosing the seed: `cycle_seed` + a small chip in your HUD region; new kinds unlock by
  village level or by an upgrade in the shop's FARM tab (an `UpgradeData` in the catalog
  shows up there by itself: check). Plant art per kind and stage from your own tool.
  Villagers and hut workers plant the kind you chose last on that field.
- **Watering can with limited water**: a number of pours, refilled at the **well** (a world
  object in your slot, hold E; group `water_source`). The existing watering-can upgrade
  should make the can bigger (keep what it does today too). Helpers and villagers are not
  limited. The can starts full, so the tutorial's first day works as before
  (`64_onboarding` must still pass). Show the water in your HUD region.
- **Sprinkler**: a building (`BuildingData`, village lot) that waters the nearest unlocked
  field's thirsty spots on a timer; levels widen its reach or speed. Small water-arc fx.
- Owns: `scenes/farm/**`, `data/flowers/**`, `data/upgrades/farm_*.tres` (+ new ones),
  `data/buildings/sprinkler.tres`, `tools/render_v10_farm.py`, new files under
  `assets/sprites/farm/`. Surgical: none needed beyond your markers.

### DAY — fishing, foraging, and the content catalogs (perks, medals, goals)
- **Fishing pond** (your slot): solid water with a reed edge and a little dock. By day, hold
  E to cast; a bite comes after a short wait; a timing bar decides the catch. 4 to 5 fish
  kinds by rarity plus the odd boot or treasure. A catch pays coins on the spot (like a
  golden flower: float text, coin burst). One catch takes 6 to 12 seconds. At night the fish
  don't bite. The pond may also refill FARM's can (see contracts).
- **Foraging**: 6 to 8 spots (berry bushes, herbs, acorns, a rare truffle; no mushrooms:
  mushrooms are people here) that appear each dawn at free places; E picks one: coins, wood,
  a little healing, rarely something special. Saved for the current day.
- **Content**: about 12 new perks (at least one for each `Arcade.modify` name in the table,
  the rest for existing stats), about 20 new medals (for every stat in the table; reuse the
  existing icon names, or add icons through `make_medal_art.py`), daily goals for the new
  `progress_made` kinds. You own the tests that count perks/medals (`50_arcade`, `60_meta`):
  update their numbers.
- Owns: `scenes/day/**`, `data/perks/**`, `data/medals/**`, `data/goals/**`,
  `tools/render_v10_day.py`, `tools/make_medal_art.py`, `tests/sections/50_arcade.gd` and
  `60_meta.gd` (count lines only).

### HOME — decorate your house, the storage chest
- **Furniture**: a catalog you open inside the red house (a mail-order book on a table).
  10 to 12 pieces (bed, rug, lamp, plant, trophy shelf, stove, armchair, painting...) placed
  on a simple grid or fixed spots in the room; move and remove them. A "comfort" score from
  what you own gives ONE small bonus (suggestion: wake-up healing / max health) through a
  derived stat. A trophy shelf can show medals you own.
- **Storage chest** in the house: put flowers in, take them out (they are safe there and
  can wait for a better price: TOWN's market changes the price daily). Capacity grows with
  comfort or an upgrade. Stored flowers live in `get_extra(&"home")`.
- Check what the house interior does today (`scenes/interiors/`), keep the door and the
  neighbor-free rule working, and keep the room readable.
- Owns: `scenes/home/**` (new), `scenes/interiors/red_house_interior.tscn`,
  `data/furniture/**`, `tools/render_v10_home.py`. Surgical: one line inside an existing
  derived stat in `GameState` for the comfort bonus; `scenes/interiors/interior.gd` only if
  the room needs a hook (RIVAL edits the same file for the blue house: keep it tiny).

### RAID — they come for your fields; you wreck his village
- **Minions steal and trample**: at night some of his minions sneak to your fields, pick
  blooms (`steal_bloom`) and carry them home (knock one out and he drops them: a pickup),
  or stomp growing plants (`trample`). Guards, turrets and villagers react as to any enemy.
  One clear warning per night (`Events.show_message`), numbers by night and difficulty.
- **Raiders go for fields too**: a raider kind (or a share of a wave) heads for the fields
  first. Keep the WaveDirector's counts and its `gone` rule intact.
- **You raid his village**: his huts and his defenses have health, can be wrecked at night
  for coins / wood / score, and a wrecked hut weakens tomorrow's raid a little. They are
  rebuilt over the next day(s). If his village has no defenses yet, give it one or two that
  shoot at you when you come close (with a tell; team BLUE bullets).
- **Art**: bigger, meaner blue-camp buildings that follow his village level (find the tool
  that renders them and extend it; the layout pass may need a rerun).
- Off while `Arcade.paused` unless your `enabled_override` is set (like WaveDirector).
- Owns: `scenes/raid/**`, `scenes/village/blue_camp/**`, the blue-camp part of the render
  tools. Surgical: `scenes/characters/helper/helper.gd` (minion targets),
  `scenes/characters/raider/raider.gd` and `scenes/waves/wave_director.gd` (field raiders).
  PATH rewrites the steering function in the same character files and SAVE appends save
  functions: put your code in new functions and call them from one place.

### RIVAL — a neighbor who learns, hunts you indoors, and brings new bosses
- **He buys his own upgrades**: he earns "his" coins each night (his farm, what his minions
  steal (`crop_stolen`), damage he deals) and spends them at dawn on a short list of
  upgrades (toughness, strength, speed, minions, a new trick). Tell the player what he
  bought (a banner or message at dawn, and a place to look it up, e.g. the night report or
  the Town Hall board text). Keep it fair: a cap per night; difficulty and grudge still
  multiply through `GameState`. State in `get_extra(&"rival")`.
- **He tramples your flowers at night**: `GameConfig.NEIGHBOR_TRAMPLES_FLOWERS` (a toggle,
  default on). A deliberate, readable act (a tell, a limit per night), not a side effect of
  walking.
- **Indoors**: today he never enters rooms. Let him follow you into your house and the shop
  (a short delay, the door shakes first), fight in there, and leave when you leave. In HIS
  house at night he may lie in wait (an ambush with a tell). Keep interiors fair: no raiders
  indoors, room to dodge.
- **More bosses**: MEGA BLUE gains a new move on every blood moon (a growing move set, each
  with a tell), and from the second blood moon a boss variant with its own look or theme may
  come instead. `BossBrain.boss_kind` names the kind. Bump `new_bosses_beaten`.
- Versus mode: everything AI-driven is off while `Neighbor.is_piloted()`.
- Owns: `scenes/rival/**`, `scenes/characters/neighbor/**`, `scenes/mayhem/boss/**`
  (the `BossBrain` and its fx), `scenes/interiors/blue_house_interior.tscn`,
  boss art through the existing character/mayhem render tools (boss sheets only).
  Surgical: `scenes/interiors/interior.gd`, `scenes/world/door/**` (let him through),
  the v0.8 [DUEL] derived stats in `GameState` (add his upgrades there). PATH rewrites
  `Neighbor._move_toward()`: don't change that function, call it.

### ARMS — traps, a guard snail, walls anywhere, arrows that run out
- **Build mode** (`build_mode`): a ghost of the piece follows you (or the mouse), green when
  it fits; attack/interact places it, cycle pieces with the weapon keys or Q, the same key
  or Esc leaves. Works by day and at night (slower at night?). Your HUD bar shows the piece,
  its cost and how many you may still place (a cap by village level:
  follow the `GameState.get_*_problem()` pattern).
- **Pieces**: a wall segment (wood, has health, raiders must break it or walk around),
  a spike trap (hurts and slows, a few uses), a sticky trap (holds), a bomb-shroom mine
  (`Events.explosion`, team RED). Pieces are saved (`get_extra(&"arms")`), repaired or
  removed with E, and solid ones emit `Events.nav_changed`.
- **Guard snail**: slow, very tough, bites raiders near your Town Hall and leaves a slime
  trail that slows enemies. Bought once (then upgraded), comes back at dawn if knocked out.
- **Arrow ammo**: the bow gets a quiver. Use the guns' ammo events (`Events.ammo_changed`)
  so the weapon panel shows it; R makes new arrows from wood. Rebalance the bow a little up,
  since it now runs out.
- Owns: `scenes/arms/**`, `scenes/village/defenses/**` (if you extend a turret),
  `data/weapons/bow.tres`, `tools/render_v10_arms.py`. Surgical: the bow's firing / reload
  path (`scenes/characters/player/**`, `scenes/combat/**`), raiders reacting to walls and
  traps (`raider.gd`: a call into your code; PATH and RAID edit the same file).

### TOWN — the town behind the sign, more shops, quests
- **The town**: the sign at the east edge becomes the way in (by day; at dusk a bell rings
  and you are walked back out). A street scene in its own room with 3 to 4 places:
  a **market board** (today's and tomorrow's flower price: a daily factor inside
  `get_flower_price()`, saved), a **quest board**, a **tinkerer** selling a few one-off
  helpers (examples: a repair kit for the house, a hired guard for tonight, fertilizer for
  one field), a **fortune teller** who tells tomorrow night (blood moon? how many waves?).
  A few townsfolk walking about.
- **Quests**: 2 to 3 on offer, one or two active; built from templates over
  `progress_made` kinds (see the table; also `harvest`, `sell`, `steal`, knock-outs) and
  deliveries (flowers, wood). Rewards: coins, wood, a trinket with a small run-long bonus.
  The tracker sits in your HUD region; state in `get_extra(&"town")`.
- A room like the interiors: read `scenes/interiors/interior.gd` and
  `player.enter_area()` and give your root the same interface (camera limits, walk rect).
  Check what happens to player 2 (`docs/swarm/v09-vs.md`).
- Owns: `scenes/town/**`, `scenes/buildings/town_sign/**`, `data/quests/**`,
  `tools/render_v10_town.py`, new art under `assets/sprites/town/`. Surgical: one line in
  `GameState.get_flower_price()`.

### SAVE — save slots, saves that remember the night, tests that don't share files
- **Three save slots**: slot 1 is today's `savegame.json` (old saves keep working);
  `SaveManager` knows the current slot; the title screen shows a card per slot (day, night
  goal, grudge, coins, won / empty) for Continue and New Run, with delete (ask first).
  The last slot is remembered in `settings.cfg`. Medals, records, legacy and settings stay
  shared. `tests/shots/v09_trailer.gd` backs up `GameConfig.SAVE_PATH`: keep that working.
- **Leaving mid-night and loading** must restore: where the player was (also indoors),
  the neighbor (place, health, knocked out or not), MEGA BLUE's health and kind, the wave
  number (restart the wave that was running with the raiders that were left, not wave 1),
  the health of every building, defense and both houses. Write down the choices you make
  in `docs/SAVE_SYSTEM.md`. You may bump `SAVE_VERSION` to 11 with a migration if the
  format needs it.
- **Tests get their own user folder**: `tools/run_checks.sh` (and the smoke test doc) run
  with a private user-data folder by default so two checkouts can test at once, while an
  explicit `XDG_DATA_HOME` is still respected. Cover Linux, macOS and Windows (Git Bash) as
  far as the engine allows; say what you could not cover.
- Owns: `scripts/autoload/save_manager.gd`, `tools/run_checks.sh`, `docs/SAVE_SYSTEM.md`,
  the save-slot UI (new files in `scenes/ui/title_screen/`). Surgical: the title screen
  and pause menu (where Continue / New Run / Save & Quit are wired), and `save_data()` /
  `load_data()` appended at the END of files other streams own (player, neighbor, boss,
  wave director, build sites, houses): append only.

### PATH — real pathfinding, lighter terrain, old art out
- **`Nav`**: a grid (`AStarGrid2D`) over the walk area built from the solid footprints
  (physics layer 4) and kept current (`Events.nav_changed`, buildings built / wrecked /
  repaired; rebuilt deferred, never more than once a frame). Rooms (interiors, the town at
  x 6600) are separate areas: inside one, path inside it; across two, answer `to`.
  Breakable blockers (walls, barricades): a path may go "through" them at a high cost so a
  walled-in target still gets attackers at the wall, not a pile at a corner.
- **Everyone walks with it**: `Neighbor._move_toward()` (MEGA BLUE uses it too), helpers and
  minions, raiders, villagers. Keep each one's public behaviour and speed; add a little
  separation so crowds don't stack. Spread path requests over frames: big nights have a
  hundred walkers, and the frame time must not get worse (measure, write the numbers down).
- **Terrain**: `scenes/world/atmosphere/terrain.gd` cuts the one big ground sprite into
  tiles at runtime (same shader, same look: compare screenshots) so a lamp only counts
  toward the 16-light limit of the tiles it touches.
- **Old art**: delete the unused v0.1 to v0.5 art listed in `docs/ART_AND_ASSETS.md` after
  proving nothing loads it (scripts, scenes, resources, tools, tests); update that section.
- Owns: `scripts/autoload/nav.gd`, `scenes/world/atmosphere/terrain.gd` (+ its shader),
  `docs/ART_AND_ASSETS.md` (the old-art part). Surgical: the steering function of
  `neighbor.gd`, `helper.gd`, `raider.gd`, `scenes/village/villager/villager.gd` (the
  function body that decides the direction, nothing else).

## Shared rules
- **Golden rules** in `CLAUDE.md` hold: numbers in `GameConfig` (your marker), stat math in
  GameState, cross-scene talk through `Events`, `Fx.node_timer` for waits (it stops while
  the tree is paused), hit rules in `Combat`, enemy numbers through `GameState`'s
  multipliers, art only through the Python tools (new art = your own `tools/render_v10_*.py`,
  which may import helpers from the existing tools; commit the PNGs and their `.import`
  files; 2x art in `hd/` folders shown at 0.5).
- **Sounds**: existing files only (`make_sounds.py` is frozen). Map your cues to existing
  sounds under your `CUE_SOUNDS` marker and list the sounds you wish for in your notes.
- **Text**: English strings are the keys. `tr()` rules as in `CLAUDE.md`; key hints with
  the default keys through `Controls.fill_prompt()`. Don't run `tools/i18n.py` and don't
  touch `assets/i18n/`: the lead extracts and translates after the merge.
- **Gamepad and two players**: everything you add must be usable with a pad (focus on open,
  release on close) and must not break co-op / versus (`40_vs`, `66_pad` keep passing).
- **Tutorial**: `64_onboarding` keeps passing; your new things stay out of the guided first
  day (hidden or inert while the tutorial runs).
- **Scripted runs** (tests, shots, the trailer) must stay deterministic: random or timed
  extras are off while `Arcade.paused` unless your own `*_override` turns them on.
- `tests/smoke_test.gd`, `tests/screenshot_tour.gd`: don't edit. Add your section file and
  a shots script; look at your screenshots before you call something done.
- Docs (`CHANGELOG`, `DEVLOG`, `ARCHITECTURE`, `README`, `CLAUDE.md`, `ROADMAP`): don't
  edit. Write `docs/swarm/v10-<stream>.md`: what you built, how it works, files, numbers,
  new signals / settings / save fields, gotchas, sounds wished for, and what the lead must
  do at the merge.
- **Testing**: Godot 4.7.2 binary:
  `/tmp/claude-0/s/535982821226/scratchpad/godot47/Godot_v4.7.2-stable_linux.x86_64`.
  Give every run your OWN user folder: `export
  XDG_DATA_HOME=/tmp/claude-0/s/535982821226/scratchpad/xdg_v10_<stream>`. First run in a
  new worktree: `<bin> --headless --path . --import` (once, a minute or two). Full gate:
  `GODOT=<bin> tools/run_checks.sh` (minutes; run it in the background and wait). One
  section: `SMOKE_ONLY=<part of the file name> <bin> --headless --path . -s
  res://tests/smoke_test.gd` (several: `31_farm,64_onb`). Shots: `xvfb-run -a -s "-screen 0
  1920x1080x24" <bin> --rendering-driver opengl3 --fixed-fps 30 --path . -s
  res://tests/shots/<x>.gd -- <outdir>` (output in your scratchpad folder). Never run
  `tools/make_trailer.sh` (it writes an `override.cfg`). Never edit a script while one of
  your Godot runs is using it.
- Commit in your worktree branch with clear messages (end each with the lines below); the
  lead merges. Don't push, don't open pull requests, don't touch other worktrees.
  ```
  Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_01QTrwfQ2ssEY739VC8cWu6Y
  ```
- When done: the full gate passes in your worktree, your notes are written, everything is
  committed, and your final message lists what you built, what you could not do, the
  contract names you provided or used, and the merge notes.
