# v0.7 swarm brief: "Mushroom villages at war"

The user asked (v0.7): *"make the game progression faster. Add more fun shit to do.
Also upgrade the menus and shop ui. I would like for days and nights to be
shorter. I also want to make it more like small mushroom villages rather than
single man operations. Maybe we can do a upgrade your base style game where you
also get to fight. Add guns and make it badass."*

Seven streams build it in parallel, each in its own git worktree; then the lead
merges. Read this whole file first, then `CLAUDE.md` (project rules),
`docs/ARCHITECTURE.md`, and the v0.6 brief `docs/swarm/BRIEF.md` (its **"Technical
art rules"** section is still the art standard; the other v0.6 notes in
`docs/swarm/*.md` explain how the current systems work).

## The vision
- **Base builder + shooter.** By day you grow your mushroom VILLAGE (farm, chop,
  build, upgrade the Town Hall and buildings); by night the blue village attacks
  in **raid waves** and you defend with **guns**, turrets, walls and armed
  villagers, then raid back. Clash-of-Clans-ish base growth meets an old Miniclip
  top-down shooter.
- **Villages, not lone mushrooms.** Both sides have little villages full of
  mushroom villagers with names, jobs, chatter and different looks. Your house is
  the **Town Hall**: its level (the **village level**, 1..5) unlocks lots,
  buildings and guns. The blue neighbor's village grows too.
- **Badass guns.** Pistol, shotgun ("Boomstick"), SMG, rifle (pierces),
  rocket launcher ("Boom Tube"), minigun ("Shroom Shredder"). Mouse aim + click
  (hold for automatics), magazines + reloads (R), muzzle flash, tracers, shell
  casings, recoil, screen shake, impacts, explosions that launch mushrooms.
- **Fast and addictive.** Days 70 s, nights 50 s (already set), quicker growth,
  more coins, cheaper early upgrades, faster XP (already set in the groundwork;
  the lead does the final balance pass). Something new to unlock every day or two.
- **More fun stuff to do**: supply crates parachuting in, a loot goblin to chase
  and shoot for coins, a target range mini-game, new goals and medals.
- **Juicy menus.** Shop and build menus as big illustrated cards with stat bars,
  lock badges, buy animations; a Town Hall menu; settings with volume sliders.
- Faces stay original rage-comic-style grins (never the copyrighted Trollface).

## Groundwork already in the code (contracts; don't break them)
**Numbers** (`data/game_config.gd`): faster day/night/economy at the top; the
`v0.7 [CORE]` section (village levels: `VILLAGE_MAX_LEVEL`,
`VILLAGE_LEVEL_COINS/WOOD`, `TOWN_HALL_HP_PER_LEVEL`, `BUILDING_DAWN_REPAIR`,
`BULLET_*`); then one marker per stream. KO kinds `&"raider"` and `&"goblin"`
already have score/XP/multiplier entries.

**GameState** (`scripts/autoload/game_state.gd`):
- `village_level`, `is_village_maxed()`, `get_village_upgrade_cost() -> Vector2i(coins, wood)`,
  `get_village_upgrade_problem() -> String` ("" = OK), `upgrade_village()`.
  The Town Hall (red house) max HP grows with it.
- `building_levels` (site id -> level), `get_building_level(site_id)` (0 = empty lot),
  `get_building_upgrade_cost(site_id) -> Vector2i`, `get_building_upgrade_problem(site_id)`,
  `upgrade_building(site_id)`, `get_building_max_hp(site_id)`. A building can't
  outgrow the Town Hall level.
- `get_build_problem(id)` also checks `BuildingData.unlock_village_level`.
- `get_weapon_lock_problem(id)` ("Needs Town Hall Lv N"); `buy_weapon()` refuses locked guns.
- `get_magazine_size(weapon)`, `get_reload_sec(weapon)` (Arcade stats `&"magazine"`, `&"reload"`).
- Save format **v7** (`village_level`, `building_levels`, migration in SaveManager).
- "Derived stats" has one marker per stream near its end: add YOUR getters only
  under your marker (`# --- v0.7 [G1 GUNS] derived stats: add below ---`, ...).

**WeaponData** (`data/weapons/weapon_data.gd`): `Kind.GUN` plus `category`,
`unlock_village_level`, `magazine`, `reload_sec`, `automatic`, `pellets`,
`spread_deg`, `pierce`, `explosion_radius`, `recoil`, `shake`, `spin_up_sec`,
`move_speed_mult`, `bullet_kind`. Six guns exist: `data/weapons/{pistol,
shotgun,smg,rifle,rocket,minigun}.tres` (ids are save keys: never rename),
listed in `WeaponCatalog`, unlocking at village Lv 1/2/3/3/4/5. Their art paths
are fixed: `assets/sprites/weapons/hd/guns/<id>.png` (held, pointing right,
grip at the left edge, 2x) and `<id>_icon.png` (96x96). Right now those are
grey placeholder boxes; G1 renders the real ones **at the same paths**.

**BuildingData** (`data/buildings/building_data.gd`): `category` (&"work",
&"home", &"economy", &"defense", &"fun"), `lot_kind` (&"village"/&"defense"),
`unlock_village_level`, `max_level`, `level_coin_costs`, `level_wood_costs`,
`max_hp`, `hp_per_level`, `housing`, `scene_path` (a scene added on the lot when
built; its root may have `setup(site: BuildSite)` and `set_level(level: int)`).
New buildings = new `.tres` files + a line in `BuildingCatalog.PATHS`.

**BuildSite** (`scenes/village/build_site/build_site.gd`): `@export lot_kind`,
`@export unlock_level`, `is_unlocked()`, `accepts(data)`, `get_level()`,
`get_max_hp()`, `hp`, `is_wrecked()`, `take_damage(amount, attacker)` (wrecked at
0 HP until dawn: free repair), group `red_building` when built, instances
`scene_path` as child `BuildingScene` and calls `setup` / `set_level`.
Two provisional defense lots exist: `DefenseSite1` (610, 700), `DefenseSite2`
(790, 720) in `overworld.tscn` (V1 may move them / add more; node names are
save keys: never rename once added).

**Combat** (`scripts/utils/combat.gd`): `ATTACK_MASK` (your side hits layers
enemy 4 + buildings 8), `ENEMY_ATTACK_MASK` (blue side hits player/helpers 2 +
buildings 8), `ANY_TIME_GROUP` = `&"any_time_target"` (hittable by your side
by day too: goblin, practice targets, crates), `RED_GROUPS` (`player`,
`red_helper`, `red_house`, `red_building`, `red_defense`), `target_of(body)`
(a collider's damage-taking node: the body or its parent), `can_hit()`,
`can_hit_now()`, `try_hit(..., quiet)` (your side; night only unless any-time),
`is_red_target()`, `try_hit_red(body, damage, attacker, from, knockback)` (blue
side), `blast()`.

**Bullet** (`scenes/combat/bullet/bullet.gd`, `class_name Bullet`):
`Bullet.spawn(parent, shooter, from, dir, damage, team, opts)` with opts
`speed, range, crit, pierce, explosion_radius, knockback, kind, weapon_id`.
Ray-casts each physics frame at feet level, drawn `BULLET_DRAW_HEIGHT` higher;
RED bullets hurt the blue side (fly through enemies by day), BLUE bullets hurt
your side and fly through blue things; explosive ones blast. Emits
`bullet_impact` / `explosion`. **Everyone fires through this** (player, armed
villagers, turrets, raiders). G1 owns its look; keep `spawn()` stable.

**Player** (`player.gd`): a basic `_fire_gun()` exists (pellets + spread, no ammo).
G1 owns the player script now.

**Scene slots** (in `main.tscn`, each a scene file you own): `Main/Waves`
(`scenes/waves/wave_director.tscn`, G2), `Main/Fun` (`scenes/fun/fun_director.tscn`,
F1), `Main/TownMenu` (`scenes/ui/town_menu/town_menu.tscn`, CanvasLayer 5, U1).
Canvas layers: -1 sky, 0 world, 2 ScreenFx, 3 HUD, 4 arcade, 5 shop/build/town
menus, 6 meta, 7 pause popups + MayhemUI, 20 door fade.

**Input actions** (`project.godot`): `attack` (Space, J **and left mouse**),
`reload` (R), `weapon_1`..`weapon_6` (keys 1-6), `open_town` (T), plus the old ones
(`switch_weapon` Q, `dodge` Shift/K, `interact` E, `pause` Esc...).

**Events** (end of `scripts/autoload/events.gd`, "v0.7 contracts"):
`gun_fired(weapon_id, pos, team)`, `bullet_impact(pos, surface)`,
`explosion(pos, radius, team)`, `ammo_changed(weapon_id, in_mag, mag_size, reloading)`,
`reload_started(weapon_id, seconds)`, `reload_finished(weapon_id)`,
`village_level_changed(level, upgraded)` (upgraded=false is a state sync on new
game/load: don't celebrate), `building_upgraded(site_id, level)`,
`building_health_changed(site_id, cur, max)`, `building_wrecked(site_id)`,
`building_repaired(site_id)`, `population_changed(team, count, capacity)`,
`blue_village_level_changed(level)`, `open_town_menu_requested`,
`wave_started(wave, total, enemy_count)`, `wave_cleared(wave, total)`,
`all_waves_cleared(night, bonus)`, `fun_event_started(kind, pos)`,
`fun_event_ended(kind, success)`, `menu_visibility_changed(menu_open)`,
`sfx_cue(kind, pos)`.

### Sound cues (S1 makes a sound for each; others EMIT them, never `Audio.play` new names)
Gameplay scripts don't call `Audio.play()` for new sounds: emit the event or an
`Events.sfx_cue(kind, pos)` and S1 maps it in `audio.gd`. (UI scripts may keep
calling `Audio.play()` with sounds that already exist: `click`, `hover`, `buy`,
`coin`, `stamp`, `star`, `sweep`, `card_flip`...) Pre-agreed names:
- `gun_fired` weapon ids: `pistol shotgun smg rifle rocket minigun` (player and
  armed villagers), `raider_gun neighbor_gun` (G2), `turret_mg turret_cannon
  mortar` (V2). `bullet_impact` surfaces `flesh wood ground`. `explosion`.
  `reload_started` / `reload_finished`.
- `sfx_cue` kinds: G1 `dry_fire shell_drop minigun_spin weapon_swap`;
  G2 `raider_warcry bomber_fuse raider_spawn wave_horn`; V1 `villager_chatter
  villager_cheer hammer tax_collected village_upgrade`; V2 `mortar_whistle
  turret_build barricade_hit tesla_zap`; F1 `plane_flyby crate_land crate_open
  goblin_laugh goblin_coin target_pop target_hit range_start range_end`;
  U1 `ui_open ui_close ui_tab ui_buy ui_deny ui_upgrade`.
  Need another? Add it to your notes; S1 can't guess new names.
- Also hook: `wave_started` (war horn), `wave_cleared`, `all_waves_cleared`
  (fanfare), `village_level_changed` with upgraded=true (big fanfare),
  `building_upgraded`, `building_wrecked` (crash), `building_repaired`,
  `fun_event_started/ended`.

## Streams and file ownership
Only edit files you own. Need a change elsewhere? Use the contracts or write it
in your notes for the lead. Shared files have rules (below).

| Stream | What | Owns |
|---|---|---|
| **G1 Guns** | The player's guns, made badass: ammo per gun (magazines kept per gun while swapping; refilled at dawn), reload (R, auto-reload on empty), `ammo_changed` / `reload_*` events, **mouse aim** (aim at the mouse when it moved recently, else the last move direction; light aim-assist toward the nearest enemy in a cone for keyboard players), click/hold to fire (`automatic`), spin-up (minigun), recoil push + camera kick, screen shake, muzzle flash light + sprite, tracers, shell casings that bounce and fade, impact sparks/splinters, rocket trail + big explosion sprite, crosshair cursor while a gun is out, weapon slots 1-6 + Q cycling. Don't fire while a menu is open (`menu_visibility_changed`) or while the mouse is over UI. Render the 6 guns (pre-rendered 3D look, like the v0.6 weapons) + icons + fx sprites with a new `tools/render_guns.py`. Gun numbers: tune the `.tres` (damage/cooldown/etc.). Strength upgrade scaling for guns (per pellet!) in your GameState section. | `scenes/characters/player/player.gd` (+ the player `.tscn` gun nodes), `scenes/combat/**` (bullet, arrow, new fx scenes), `data/weapons/**`, `assets/sprites/weapons/**`, `tools/render_guns.py`, a crosshair cursor asset. |
| **G2 Waves** | Night = **raid waves**: `Main/Waves` decides tonight's waves (count grows with nights and his village level; blood moon = more), announces them (`wave_started`...), spawns **raiders** from the east edge / blue village: grunts (club), **gunners** (shoot slow, visible, dodge-able blue bullets via `Bullet.spawn(..., BLUE)`), **bombers** (run at buildings and explode, `try_hit_red` blast), maybe a shield-bearer. Raiders attack the nearest of: your villagers, buildings (`red_building`), defenses (`red_defense`), the Town Hall, you (aggro). KO kind `&"raider"` (`Events.enemy_knocked_out`), coins + power-up drops work through the existing systems. A wave-clear bonus. The **neighbor gets a gun** on later nights (`neighbor.gd`: e.g. from night 3 he shoots between melee attacks). The existing minions keep raiding as now (they're V1's). Raider art (blue variants: grunt/gunner/bomber, CharacterLook sheets like A1's, see `docs/swarm/a1-characters.md`) with a new `tools/render_raiders.py`. | `scenes/waves/**`, `scenes/characters/raider/**` (new), `scenes/characters/neighbor/neighbor.gd`, `tools/render_raiders.py`, `assets/sprites/characters/hd/raider_*`. |
| **V1 Village** | Both villages come alive. Town Hall = your house (name it so in prompts/labels you own; its interior and an outdoor **E at the house door area or a Town Hall sign** may open the town menu via `Events.open_town_menu_requested`). **Villagers**: new buildings like **Mushroom Home** (`housing`, villagers move in, wander, chat with speech bubbles, pay a little **tax at dawn**), job huts get **levels** (more workers / faster / armed guard gets a gun at Lv 2+: armed villagers fire `Bullet.spawn`), an **Armory/Barracks** that turns villagers into a **militia** at night (they grab guns and defend). More **lots** that open with the village level (more `VillageSite*` and `DefenseSite*`; `unlock_level` on each; you may extend the world WEST if you need room: then also redo the terrain mask/props with the A4/A2 tools and update `WORLD_RECT`/`WALK_AREA`). Building damage/wreck/repair looks. Villager look variety (cap shades, hats, sizes, a few new A1-style sheets). **The blue village** grows with days (`blue_village_level_changed`): more huts/minions (raise `NEIGHBOR_MAX_HELPERS` scaling), a bigger camp. `population_changed`. HP bars on damaged buildings. Market stall + other existing buildings keep working. | `scenes/village/**` (except defense scenes), `scenes/characters/helper/**`, `scenes/buildings/**`, `scenes/interiors/**`, `scenes/world/overworld.tscn` (**only you**), `scenes/world/decor/**`, `data/buildings/**` (non-defense, non-fun buildings), `tools/render_village.py` (new) and the existing `tools/render_buildings.py`, `tools/render_terrain.py`, `tools/render_characters.py`, `assets/sprites/{village,buildings,environment,terrain}/**`, character sheets for villagers. |
| **V2 Defenses** | Buildable defenses on `DefenseSite*` lots (`lot_kind = &"defense"`, category `&"defense"`): **Spore Turret** (machine gun, rotating head, Lv 1-3), **Cannon/Mortar** (lobbed shells with a ground marker, splash), **Barricade/Spike wall** (blocks raiders' path, takes hits), optional **Tesla Shroom** (chain zap). Each is a `BuildingData` `.tres` + `scene_path` scene with `setup(site)` / `set_level(level)`; fires at night at `enemy` group targets in range via `Bullet.spawn(..., RED)`; stops when its site `is_wrecked()`; group `red_defense` on something with `take_damage` if it can be hit separately (or rely on the site). Upgrades change stats (levels from `GameState.get_building_level`). Range ring preview when the player stands near at night (or in the build menu). Art: new `tools/render_defenses.py` (pre-rendered, base + rotating head as separate sprites). | `scenes/village/defenses/**` (new), `data/buildings/` defense `.tres` files only (+ their lines in `building_catalog.gd`: append at the end), `tools/render_defenses.py`, `assets/sprites/defenses/**`. |
| **U1 UI** | **Shop** redesign: big illustrated item cards (icon art, name, price, stat bars: damage / fire rate / range / magazine for guns), tabs with icons (Guns, Melee, Hero, Farm, Town), lock badges ("Town Hall Lv 3"), owned/equipped states, a satisfying buy animation (stamp, coin burst), keyboard + mouse. **Build menu** redesign: building cards by category, filtered by the lot (`site.accepts(data)`), costs coin + wood, locks; for a built building: an upgrade panel (level, next-level stats, cost, Upgrade button) + Sell/demolish optional. **Town menu** (`Main/TownMenu`, `open_town` key T + `open_town_menu_requested`): village level, upgrade cost and what the next level unlocks (lots, buildings, guns), population, buildings list. **HUD**: ammo + reload bar on the weapon card, weapon hotbar (1-6), wave indicator (under the day clock), village level + population chips, building damage alerts. **Pause menu + Settings** (volume sliders via `Audio.set_volume()`, fullscreen toggle), title screen menu polish, how-to-play updated (guns, waves, village). Emit `menu_visibility_changed` when any of your menus opens/closes. | `scenes/ui/**` (shop_menu, build_menu, town_menu, hud, meta, title_screen, arcade overlay only if needed), `scenes/ui/game_theme.tres`, `assets/sprites/ui/**`, a `tools/make_ui_art.py` if you need art. |
| **F1 Fun** | `Main/Fun` (day events): **supply drops** (a plane shadow flies over, a crate parachutes down at a random open spot, E or shoot to open: coins, wood, ammo refill, a power-up, rare: a free gun), the **loot goblin** (golden thief mushroom that appears some days, runs and dodges, drops coins on every hit, any-time target, KO kind `&"goblin"`, escapes after a while), the **Target Range** building (category `&"fun"`, village lot, `scene_path` scene: E starts a 20 s round of pop-up targets (any-time targets) by day; coins/score by hits, a best record), plus new **daily goals** (`data/goals/`) and **medals** (`data/medals/`, `scripts/autoload/medals.gd` tracking) for guns, waves, villages, fun. Optional: a "bounty" of the day. Art: new `tools/render_fun.py` (crate, parachute, goblin sheet, targets, range). | `scenes/fun/**`, `data/goals/**`, `data/medals/**`, `scripts/autoload/medals.gd`, `scripts/autoload/progress.gd`, the fun `.tres` files in `data/buildings/` (+ lines appended to `building_catalog.gd`), `tools/render_fun.py`, `assets/sprites/fun/**`. |
| **S1 Audio** | Badass gun sounds (each gun distinct: pistol crack, shotgun boom + pump, SMG rattle, rifle crack + echo, rocket whoosh + boom, minigun spin + buzz), reload clicks, dry fire, shell tinkles, impacts (flesh/wood/ground), explosions (big, layered), turret/mortar/tesla, wave war horn, raider war cries, bomber fuse, village fanfares, hammer, coins/tax, crate/parachute/plane, goblin giggle, target pops, UI open/close/tab/buy/deny/upgrade. A new **"siege" music loop** for nights with waves (and keep the boss theme). Voice limits so an SMG/minigun doesn't swamp the mix (round-robin, pitch variation, max voices per sound). Hook every v0.7 signal + cue listed above in `audio.gd`. | `tools/make_sounds.py`, `assets/audio/**`, `scripts/autoload/audio.gd`. |

### Shared files: rules
- `data/game_config.gd`: add numbers **only below your own v0.7 marker**. Don't
  edit other lines (exception: V1 may change `WORLD_RECT` / `WALK_AREA` /
  `NEIGHBOR_MAX_HELPERS` / `NEIGHBOR_HIRE_EVERY_DAYS` and the helper numbers;
  G2 the neighbor numbers). Note any such change.
- `scripts/autoload/game_state.gd`: add getters **only under your marker** in
  "Derived stats". No other edits (notes for the lead).
- `scripts/autoload/events.gd`: the v0.7 signals exist. If you really need one
  more, append it at the very end with a `## [stream]` comment, and note it.
- `scripts/utils/combat.gd`, `scripts/utils/fx.gd`, `scenes/combat/bullet/bullet.gd`:
  G1 owns bullet; combat/fx: **add new functions only** (any stream), don't change
  existing ones; note what you added.
- `data/buildings/building_catalog.gd`: V2 and F1 **append** their paths at the
  end of `PATHS` (V1 adds its lines above `market_stall` or anywhere above the end).
- `project.godot`: don't edit (input actions exist; ask in notes).
- `scenes/main/main.tscn` / `main.gd`: don't edit (use your slot).
- `tests/smoke_test.gd`, `tests/screenshot_tour.gd`: don't edit. Your tests go in
  `tests/sections/<NN>_<stream>.gd`: G1=12, V1=22, V2=24, U1=62, G2=72, F1=75, S1=82.
  Screenshot scripts in `tests/shots/<stream>.gd` (model: `tests/shots/*.gd`).
- Docs (`CHANGELOG`, `DEVLOG`, `ARCHITECTURE`, `CLAUDE.md`, README...): don't edit.
  Write `docs/swarm/v07-<stream>.md` (what you built, how it works, files,
  numbers, new signals/stats/cues, gotchas, what the lead must do on merge).

### World layout (for placing things)
World x -1440..1920, walkable y 500..890 (`WALK_AREA`). The red side is WEST:
homestead (x -1440..0: fields at x -440/-190, `VillageSite1..6` at x -1200/-960/-720,
y 650/835, trees), the shop (116, 827), your **Town Hall** = red house (462, 842).
The blue side is EAST: blue house (962, 861), blue farm (1165, 856), `BlueCamp`
huts and the town sign near x 1700-1850. A cobble road runs west-east around
y 760-830. Interiors are rooms far to the east (x 2400 / 3800 / 5200): nothing
outdoors may go past x ~2000. Raiders come from the east edge (x ~1900).

## Gameplay must keep working
- All tests must pass: `GODOT=<bin> tools/run_checks.sh` (also catches runtime
  SCRIPT ERRORs and leaks). Global `user://` files are shared between worktrees:
  if a run fails weirdly, rerun it.
- In tests, game time runs at headless speed: wait with `t.wait_sec()`, not
  frames, for anything physics-driven (bullets move per physics frame).
- Randomness must be pinnable in tests (`*_override` / `paused` patterns), and
  anything that pauses the tree must be off in tests (see `Arcade.offer_perks`).
- Waits owned by a node: `await Fx.node_timer(self, sec)`, never
  `get_tree().create_timer()` (leaks at exit). Drop static caches in `_exit_tree`.
- Day is for building/farming: only any-time targets take hits by day.

## How to work
1. You are in your own git worktree. First `git checkout -b swarm7/<stream>`
   (e.g. `swarm7/g1-guns`).
2. Godot binary: `GODOT=/tmp/claude-0/s/535982821226/scratchpad/Godot_v4.5.1-stable_linux.x86_64`.
   Import first: `$GODOT --headless --path . --import` (twice after adding resources).
3. Build, test, screenshot, look, iterate. Screenshots:
   `xvfb-run -a -s "-screen 0 1920x1080x24" $GODOT --rendering-driver opengl3 --path . -s res://tests/shots/<stream>.gd -- <outdir>`
   (outdir under `/tmp/claude-0/s/535982821226/scratchpad/v07/<stream>/`). LOOK at
   them (Read tool) and compare with `docs/screenshots/*.jpg`. Quality bar: it
   must look as good as v0.6 and feel great to play.
4. Finish with `tools/run_checks.sh` passing, notes in `docs/swarm/v07-<stream>.md`,
   and commits on your branch including generated `.import` and `.uid` files (never
   `.godot/`). End each commit message with:
   ```
   Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
   Claude-Session: https://claude.ai/code/session_01QTrwfQ2ssEY739VC8cWu6Y
   ```
   Don't push. Don't merge other branches.
5. Report back (short): branch, last commit, what you built, files, checks result,
   best screenshot paths, and anything the lead must do when merging.
