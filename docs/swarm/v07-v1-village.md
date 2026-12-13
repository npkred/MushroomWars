# v0.7 stream V1: Village

Branch `swarm7/v1-village`. Both villages are alive now: your house is the
**Town Hall**, villagers move in, wander, chat, cheer, pay tax and (with an
Armory) take up guns at night. Job huts have levels, buildings get damaged,
wrecked and repaired, new lots open with the village level and the
neighbor's village grows with the days.

## What was built

### Town Hall (your house)
- `scenes/buildings/house/house.gd`: the red house picks `house_red_lv<N>.png`
  (+ `_dmg1`, `_dmg2`, `_glow`, `_shadow`) for `GameState.village_level`
  (falls back to lower levels; the ruin is shared). Lv 2 flag + banners, Lv 3
  left tower + gold trim, Lv 4 right tower + "TOWN HALL" sign, Lv 5 gold crown.
  Upgrading (`village_level_changed(level, true)`) bursts confetti + "Town Hall
  Lv N!" text. `get_art_level()` added. Editor/blue house unchanged.
- `scenes/buildings/town_hall/town_hall_board.tscn/.gd` (new): notice board at
  (612, 846) next to the hall. E emits `Events.open_town_menu_requested`
  (Main/TownMenu, U1). Prompt shows the level and villagers. Group
  `town_hall_board`.
- `RedHouseDoor` prompt is now "[E] Enter the Town Hall".

### Villagers
- `scenes/village/villager/villager.tscn/.gd` (`Villager`, CharacterBody2D,
  collision layer 0 by day: civilians are never targets). States WANDER, IDLE,
  CHAT, CHEER, HOME, SLEEP, MILITIA, KO. Speech bubbles (`say()`, crisp 2x text),
  `cheer()` hops with arms up, chats in pairs. At night civilians walk home and
  sleep (hidden, no collision).
- `scenes/village/red_village/red_village.gd` (`RedVillage`, node
  `Overworld/YSort/RedVillage`): spawns one villager per bed
  (`GameState.get_population()`), names (`VillageLines.RED_NAMES`) and looks
  `villager_red_1..6`, sizes from `VILLAGER_SCALE`. Newcomers walk in from the
  west edge with a "moved in" message. Emits
  `population_changed(RED, count, capacity)`. Chat scheduler (max
  `VILLAGER_MAX_BUBBLES` bubbles, only near the player), cheers on building /
  upgrade / Town Hall level / all waves cleared, a line when a building gets
  wrecked.
- **Tax at dawn** (`collect_tax()`, skipped while `TimeManager.resuming`):
  `GameState.get_dawn_tax()` = villagers x `TAX_PER_VILLAGER[level]` + building
  dawn income (market stall Lv 2/3). Coin burst, float text, message,
  `sfx_cue tax_collected`.
- `village_lines.gd` (`VillageLines`): names and all the funny lines.
- Character sheets: `tools/render_characters.py` got villagers (new face styles
  cheery/sleepy/toothy/elder/derp: original rage-comic grins, no Trollface;
  hats: straw, flower, top hat, beanie, helmet; windup = cheer pose, strike =
  aim pose). `assets/sprites/characters/hd/villager_red_1..6.png`,
  `villager_blue_1..3.png` (same 11-frame CharacterLook layout).
  Rerender: `python3 tools/render_characters.py --only villager_red_1 ...`.

### Buildings, levels, lots
- New `.tres`: `mushroom_home.tres` (housing 2 per level, 3 levels, category
  `&"home"`), `armory.tres` (max 1, unlock Town Hall Lv 2, village lot,
  category `&"defense"`, militia `[2, 4, 6]`, guns `[pistol, smg, rifle]`).
  Both in `building_catalog.gd` above `market_stall`.
- `BuildingData` new fields (+ `static at_level(values, level, fallback)`):
  `workers_per_level`, `work_speed_per_level`, `gun_per_level`,
  `militia_per_level`, `dawn_income_per_level`.
- Huts now have 3 levels: farmhand/woodcutter workers `[1, 2, 2]`, speed
  `[1, 1, 1.6]`; guard hut 160 HP (+80/level), workers `[1, 1, 2]`, guns
  `["", pistol, smg]`; market stall dawn income `[0, 12, 30]`.
- `scenes/village/build_site/build_site.gd` (rewritten, same API + more):
  level art `<tex>_lv<N>.png`, ruin `<tex>_ruin.png` when wrecked, damage
  shader (`building_damage.gdshader`: cracks + soot by HP), smoke below 66 %,
  fire below 33 %, small HP bar while damaged, `LevelPips` stars at the feet,
  confetti on upgrade. Wrecked = leaves `red_building`, helpers idle; repaired
  at dawn (`building_repaired`, `sfx_cue hammer`, "Repaired!"). E on a built
  building -> `open_build_menu_requested(site_id)` (market stall: E sells
  flowers when you carry some). Locked lots: message only.
- `_sync_helpers()` spawns `GameState.get_hut_workers()` helpers, re-syncs on
  upgrade and gives them `set_gear(speed, gun)`.
- **New lots** in `overworld.tscn` (save keys, never rename):
  `VillageSite7` (-1080, 540) unlock 2, `VillageSite8` (-840, 540) unlock 3,
  `DefenseSite3` (578, 592) unlock 2, `DefenseSite4` (285, 625) unlock 4.
  Locked: roped-off lot art with a "LV N" sign + padlock
  (`lot_locked_<N>.png`, `lot_defense_locked_<N>.png`); empty defense lots use
  `lot_defense.png` (stone pad with a shield). Unlocking during play shows the
  new art + "New lot!".

### Guns for villagers
- `scenes/village/villager/village_gun.gd` (`VillageGun`): numbers in
  `GameConfig.VILLAGER_GUNS` (pistol / smg burst / rifle). `fire()` ->
  `Bullet.spawn(parent, shooter, from, dir, dmg, Team.RED, {speed, range,
  knockback 60, kind &"bullet", weapon_id})` + `Events.gun_fired(id, from, RED)`.
  Gun art: `assets/sprites/weapons/hd/guns/<id>.png` (G1's), placed in hand.
- Guard Hut Lv 2+ guards (`helper.gd`, `_guard_with_gun`) keep their distance
  and shoot. Armory militia (`RedVillage._assign_militia()`) take posts
  `MILITIA_POSTS` around the Town Hall; anyone farther than
  `MILITIA_RALLY_DISTANCE` at nightfall comes out of the Town Hall door (the
  west village is far away and nights are short). Militia join `red_helper`
  (layer 2) at night, KO until dawn, leave the group at dawn.

### The blue village
- `scenes/village/blue_camp/blue_camp.gd/.tscn`: level =
  `GameState.get_blue_village_level()` (1 + (day - 1) / 3, never more than one
  level behind yours, max 5). Huts Hut1..Hut7 (shown per minion), decor
  `Lv2Banner`, `Lv2Campfire`, `Lv3Tower` (solid), `Lv4Fence` (solid),
  `Lv5Totem` appear per level. Minion target
  `GameState.get_blue_minion_target()` (one per red helper / one every
  `NEIGHBOR_HIRE_EVERY_DAYS`, capped by `BLUE_MINION_CAP[level]`; this replaces
  the old `NEIGHBOR_MAX_HELPERS` cap). Blue villagers (`villager_blue_1..3`,
  `BLUE_VILLAGERS[level]`) wander and chat by day, sleep at night (never
  targets). Emits `blue_village_level_changed(level)` (on load + when it
  grows; growth during play shows a message + `village_upgrade` cue).

### Art + tools
- `tools/render_village.py` (new, uses `render_buildings.py` as a library):
  hut/stall/home/armory levels + ruins, the Town Hall levels with damage, the
  board, locked/defense lots, blue decor. `python3 tools/render_village.py
  [--preview]` (deterministic, ~3 min on 4 cores).
- `tools/render_buildings.py --layout`: blockers now include `DefenseSite*`,
  `TownHallBoard` and the blue camp `Lv*` decor; layout regenerated.
  `prop_scatter.gd get_blockers()` too (runtime).
- `tools/render_terrain.py mask`: soil patch under `TownHallBoard`; mask
  regenerated (soil under the new village lots).

## Numbers (`data/game_config.gd`, V1 section)
`TOWN_HALL_HOUSING [2,2,3,3,4]`, `VILLAGER_MAX 22` (performance cap per
side), `TAX_PER_VILLAGER [2,2,3,3,4]`, `VILLAGER_GUNS`, `VILLAGER_GUN_AGGRO
300`, `VILLAGER_GUN_KEEP_AWAY 90`, `MILITIA_RALLY_DISTANCE 700`,
`MILITIA_POSTS`, `BLUE_VILLAGE_LEVEL_EVERY_DAYS 3`, `BLUE_MINION_CAP
[3..7]`, `BLUE_VILLAGERS [2..6]`, `BUILDING_SMOKE_BELOW 0.66`,
`BUILDING_FIRE_BELOW 0.33`. `WORLD_RECT` / `WALK_AREA` / `NEIGHBOR_*`
unchanged (no world extension needed).

## GameState getters (V1 marker)
`get_town_hall_housing`, `get_population_capacity`, `get_population`,
`get_tax_per_villager`, `get_building_dawn_income`, `get_dawn_tax`,
`get_hut_workers`, `get_hut_work_speed`, `get_building_gun`,
`get_militia_count`, `get_villager_gun`, `get_blue_village_level`,
`get_blue_minion_target`, `get_blue_villager_count`.

## Signals / cues
No new signals. Emits `population_changed`, `blue_village_level_changed`,
`building_health_changed`, `building_wrecked`, `building_repaired`,
`gun_fired(pistol|smg|rifle, pos, RED)`, `helper_hired`,
`open_town_menu_requested`, `open_build_menu_requested`, `coin_burst`.
`sfx_cue`: `villager_chatter` (max one per 3 s), `villager_cheer`, `hammer`,
`tax_collected`, `village_upgrade`.

## Tests + screenshots
- `tests/sections/22_village.gd`: board/town menu, homes add population,
  names/looks, tax at dawn, locked lots + unlock by level, hut levels
  (workers, speed, art, upgrade panel), guards with pistols, Armory militia,
  RED bullets hurt raiders, damage/wreck/repair, blue village growth +
  villagers + huts, save/load (levels, villagers, hut workers).
- `tests/shots/v1_village.gd`: red village Lv 1 + Lv 5 (wide/close), locked
  lots, Town Hall Lv 1..5, villager close-up, blue village Lv 1 + Lv 5,
  damaged/wrecked buildings, night militia.

## For the lead (merge notes)
1. **Juice from non-player bullets**: `Bullet._on_hit` -> `Combat.try_hit()`
   always does `Fx.shake` + `Fx.hit_stop` and emits `player_hit_landed`
   (score/combos). With militia and gun guards (and V2 turrets) that means
   constant hit-stop stutter and the player gets combo credit for villagers'
   hits. Suggest (G1/bullet.gd): when the shooter isn't the player, apply the
   hit without shake/hit-stop/`player_hit_landed` (e.g. a new
   `Combat.try_hit_ally()`).
2. **U1**: new building category `&"home"` (Mushroom Home); the Armory is
   category `&"defense"` but `lot_kind &"village"` (filter by
   `site.accepts(data)`). Locked lots: `site.is_unlocked()` /
   `site.unlock_level`; built buildings open the build menu (upgrade panel).
   Town menu numbers: `get_population()`, `get_population_capacity()`,
   `get_dawn_tax()`, `get_militia_count()`; next-level unlocks = build_site
   nodes with `unlock_level == village_level + 1`. The Town Hall board opens
   the town menu (it must unpause on close; the test closes `BuildMenu` /
   `TownMenu` via `close()` if they have one).
3. **G2**: armed militia and gun guards are in `red_helper` at night (targets
   with `take_damage`, `apply_knockback`, `note_hit`, `is_knocked_out`); sleeping
   civilians are hidden with collision layer 0. Blue villagers are group
   `villager`/`blue_villager`, never `enemy`.
4. **V2**: new `DefenseSite3` (unlock 2) and `DefenseSite4` (unlock 4).
5. **S1**: villagers fire a lot of `gun_fired` (6 rifles + guards): voice limits.
6. Villagers are not saved: rebuilt from `GameState` (`village`,
   `building_levels`, `village_level`). No save format change.
7. Docs to update on merge: ARCHITECTURE (RedVillage, Villager, VillageGun,
   TownHallBoard), ART_AND_ASSETS (`render_village.py`, villager sheets),
   CLAUDE.md gotcha: `VillageSite7/8`, `DefenseSite3/4`, `TownHallBoard`,
   `RedVillage` are node names in `overworld.tscn` (lots are save keys).
