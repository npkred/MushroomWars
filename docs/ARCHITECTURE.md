# Architecture

How the code is put together. If you add a system, signal or folder, update this file.

## Principles
1. **Data and logic are separated.** Numbers: `data/game_config.gd`. Upgrades: `data/upgrades/*.tres`. Weapons: `data/weapons/*.tres`. Village buildings: `data/buildings/*.tres`.
2. **Scenes don't reach into each other.** They talk through the `Events` signal
   bus or through groups (`get_first_node_in_group("player")`).
3. **One place per concern.** Upgrade -> stat math only in `GameState`.
   Saving only in `SaveManager`. Clock only in `TimeManager`.
4. **Script next to scene.** `scenes/characters/player/player.tscn` + `player.gd`.

## Autoloads (global singletons), in load order
| Name | File | Job |
|------|------|-----|
| `Events` | `scripts/autoload/events.gd` | Signal bus |
| `GameState` | `scripts/autoload/game_state.gd` | Coins, flowers, wood, day, upgrade levels, weapons, village, derived stats |
| `TimeManager` | `scripts/autoload/time_manager.gd` | Day/night phase + timer |
| `SaveManager` | `scripts/autoload/save_manager.gd` | JSON save/load, autosave at dawn, migrations |
| `DisplaySettings` | `scripts/autoload/display_settings.gd` | Fullscreen by default, F11 toggles |
| `Progress` | `scripts/autoload/progress.gd` | Daily goals, combo counter, records, night report (stars) |
| `Audio` | `scripts/autoload/audio.gd` | Sound effects (voice pool), crossfading music, mute (M). Off when headless |

## Global classes (`class_name`)
| Class | File | Kind |
|-------|------|------|
| `GameConfig` | `data/game_config.gd` | Constants + `Team`, `HelperJob` enums |
| `UpgradeData` | `data/upgrades/upgrade_data.gd` | Resource: one upgrade |
| `UpgradeCatalog` | `data/upgrades/upgrade_catalog.gd` | List of all upgrades (lazy-loaded) |
| `WeaponData` | `data/weapons/weapon_data.gd` | Resource: one weapon (`Kind` MELEE / RANGED) |
| `WeaponCatalog` | `data/weapons/weapon_catalog.gd` | List of all weapons (lazy-loaded), `STARTING_WEAPON` |
| `BuildingData` | `data/buildings/building_data.gd` | Resource: one village building (costs, helper `job`, art) |
| `BuildingCatalog` | `data/buildings/building_catalog.gd` | List of all buildings (lazy-loaded) |
| `WoodTree` | `scenes/world/tree/wood_tree.gd` | Choppable tree, regrows at dawn (saveable, key = node name) |
| `BuildSite` | `scenes/village/build_site/build_site.gd` | Village lot: build menu, then the building + its helper |
| `Helper` | `scenes/characters/helper/helper.gd` | Mushroom helper, `team` + `job` (FARMER, WOODCUTTER, GUARD, MINION) |
| `Combat` | `scripts/utils/combat.gd` | `ATTACK_MASK`, `try_hit()`: the one place that decides if a hit counts |
| `Arrow` | `scenes/combat/arrow/arrow.gd` | Flying arrow (Area2D), stops at the first enemy or building |
| `Door` | `scenes/world/door/door.gd` | Interactable that sends the player in/out (`Access` ALWAYS / DAY_ONLY / NIGHT_ONLY) |
| `Interior` | `scenes/interiors/interior.gd` | A room: size, walk rect, `EntrySpawn`, exit marker |
| `HealthComponent` | `scripts/components/health_component.gd` | HP node |
| `Fx` | `scripts/utils/fx.gd` | Juice: hit flash, pop, particle bursts, damage numbers, float text, screen shake, hit-stop. Autoload-free (tests use it) |
| `BodyAnimator` | `scripts/components/body_animator.gd` | Child node: drop shadow, walk waddle/bob, idle breathing for a sprite |
| `ShakeCamera` | `scripts/components/shake_camera.gd` | Camera2D with trauma-based shake (`Fx.shake()` finds it by group `shake_camera`) |
| `NightLight` | `scripts/components/night_light.gd` | PointLight2D that fades in with darkness and flickers |
| `Atmosphere` | `scenes/world/atmosphere/atmosphere.gd` | Sky shader layer, ground shader, pollen, fireflies, butterflies |
| `Butterfly` | `scenes/world/atmosphere/butterfly.gd` | Drawn butterfly that flutters around a home point |
| `GrassField` | `scenes/world/decor/grass_field.gd` | One mesh with ~3400 swaying grass tufts + flowers |
| `GoalCatalog` | `data/goals/goal_catalog.gd` | Daily goal templates, `make_goal()` |
| `ResourceChip`, `StatBar`, `DayClock`, `GoalsPanel`, `ComboCounter`, `NightReport` | `scenes/ui/hud/widgets/` | HUD widgets |
| `TitleLogo` | `scenes/ui/title_screen/title_logo.gd` | Bouncing title letters |
| `Player` | `scenes/characters/player/player.gd` | Red mushroom |
| `Neighbor` | `scenes/characters/neighbor/neighbor.gd` | Blue mushroom AI |
| `House` | `scenes/buildings/house/house.gd` | Both houses (`team` export) |
| `FarmPlot` | `scenes/farm/farm_plot/farm_plot.gd` | Soil + 8 CropSpots; `team`, `mirrored` exports |
| `CropSpot` | `scenes/farm/crop_spot/crop_spot.gd` | One planting spot: stage, growth, water |

## Scene tree at runtime
```
root
├── Events / GameState / TimeManager / SaveManager / DisplaySettings / Progress / Audio   (autoloads)
└── Main (scenes/main/main.tscn)                      main.gd: tint, game over, F5 save
    ├── Overworld (scenes/world/overworld.tscn)
    │   ├── Atmosphere        SkyLayer (CanvasLayer -1, sky shader), pollen/fireflies, butterflies
    │   ├── Background        Sprite2D, z -100 (the sketch, x 0..1920, sky cut out, ground shader)
    │   ├── BackgroundWest    Sprite2D, z -100 (mirrored sketch, x -1440..0: the homestead)
    │   ├── GrassField        z -50, one mesh of swaying grass tufts and little flowers
    │   ├── Ground            z -10: things you walk ON
    │   │   ├── RedFarmPlot   (team RED, save_id farm_plot_1)
    │   │   │   ├── Soil
    │   │   │   └── Spots/Spot0..7   CropSpot (wet patch z-10, plant z-9, overlay z-8)
    │   │   ├── BlueFarmPlot  (team BLUE, mirrored, save_id blue_farm_plot)
    │   │   └── Field2..Field5 (RED, unlock_level 1..4, save_id farm_plot_2..5) + ForSaleSign
    │   └── YSort             y_sort_enabled: things you walk AROUND
    │       ├── Shop (Door), RedHouse, BlueHouse, TownSign   (solid footprints)
    │       ├── RedHouseDoor, BlueHouseDoor                 (Door areas at the house doors)
    │       ├── Player
    │       │   ├── BodyAnimator (shadow, waddle), Lantern (NightLight)
    │       │   ├── WeaponPivot/WeaponSprite, AttackFx
    │       │   └── Camera2D  ShakeCamera, zoom GameConfig.CAMERA_ZOOM, limits = current area
    │       ├── LampPost1..6         NightLight on a post (lights come on at dusk)
    │       ├── Neighbor
    │       ├── Tree1..Tree8         WoodTree (saveable as tree_<name>)
    │       ├── VillageSite1..6      BuildSite (key in GameState.village = node name)
    │       ├── BlueCamp             Hut1..3 appear as the neighbor hires minions
    │       ├── (Helper nodes)       spawned at runtime by BuildSites and BlueCamp
    │       ├── ShopInterior       (Interior at x 2400) counter, Shopkeeper, ExitDoor
    │       ├── RedHouseInterior   (x 3800) Bed, table, ExitDoor
    │       └── BlueHouseInterior  (x 5200) Chest, bed, table, ExitDoor
    │   └── Markers           ShopOutside, RedHouseOutside, BlueHouseOutside (where exits drop you)
    ├── NightTint             CanvasModulate (world only, UI unaffected): day, dusk, night, blood moon
    ├── ScreenFx              CanvasLayer 2, vignette shader (darker at night, red pulse when hurt)
    ├── DoorFade              CanvasLayer 20, black ColorRect for door transitions
    ├── HUD                   CanvasLayer 3 (process_mode ALWAYS: pause/game over)
    ├── ShopMenu              CanvasLayer 5 (process_mode ALWAYS, pauses the tree)
    └── BuildMenu             CanvasLayer 5, made in code (pauses the tree)
```
Interiors are rooms in the same world, far right of the map (decision 0007): the
overworld keeps simulating while you are inside. Arrows are added next to the player in YSort.

Flow: `title_screen.tscn` (main scene in project settings) -> New Game / Continue -> `main.tscn`.

## Signals on the bus (`Events`)
| Signal | Emitted by | Used by |
|--------|------------|---------|
| `coins_changed(amount)` | GameState | HUD, ShopMenu |
| `flowers_changed(amount)` | GameState | HUD, ShopMenu |
| `upgrade_purchased(id, level)` | GameState | House (walls) |
| `day_started(day)` | TimeManager (also from `begin()`, see note below) | House, Neighbor, Player (heal), HUD, SaveManager (autosave), Progress, Audio |
| `night_started(day)` | TimeManager | Neighbor, HUD |
| `phase_time_changed(left, length)` | TimeManager every frame | HUD clock bar |
| `player_health_changed(cur, max)` | Player | HUD |
| `player_knocked_out` / `player_respawned` | Player | (free for sounds/effects) |
| `house_health_changed(team, cur, max)` | House | HUD |
| `house_destroyed(team)` | House | Main (RED = game over) |
| `neighbor_knocked_out` | Neighbor | (free for sounds/effects) |
| `show_message(text)` | anyone | HUD toast |
| `interact_prompt_changed(text)` | Player | HUD prompt |
| `open_shop_requested` | Shopkeeper (inside the shop) | ShopMenu |
| `weapon_purchased(id)` | GameState | HUD, ShopMenu |
| `wood_changed(amount)` | GameState | HUD, BuildMenu |
| `open_build_menu_requested(site_id)` | BuildSite (empty lot) | BuildMenu |
| `building_built(site_id, building_id)` | GameState.build() | BuildSite (show building, spawn helper) |
| `helper_hired(team, job)` | BuildSite, BlueCamp | HUD (helper counts) |
| `weapon_equipped(id)` | GameState | Player (sprite), HUD, ShopMenu |
| `travel_requested(destination, interior)` | Door | Main (fade + `player.enter_area`) |
| `area_changed(interior)` | Player | Main (indoor tint), HUD (room name). `interior` null = outside |
| `game_over(reason)` | Main | HUD |
| `game_saved` / `game_loaded` | SaveManager | (free) |
| `progress_made(kind, amount)` | CropSpot, GameState (sell, wood), Player (dodge), Neighbor/Helper (KOs) | Progress (goals) |
| `player_hit_landed(target, damage, crit)` | Combat.try_hit (player's hits only) | Progress (combo, crit/raid goals), Audio |
| `player_hurt(amount)` | Player | ScreenFx (red pulse), Audio |
| `player_dodged` | Player (hit during i-frames) | Audio |
| `combo_changed(count)` | Progress | HUD ComboCounter, Audio (pitch) |
| `goals_changed` | Progress | HUD GoalsPanel |
| `goal_completed(text, reward)` | Progress | HUD toast, Audio |
| `goals_swept(bonus)` | Progress | HUD toast, Audio |
| `night_report_ready(report)` | Progress (at dawn) | HUD NightReport |
| `golden_flower_harvested(position, coins)` | CropSpot | Audio |

Note: `TimeManager.begin()` (new game / load) DOES emit `day_started` / `night_started`
for the current phase, with `TimeManager.resuming == true` while it does. Anything that
should only happen at a REAL dawn/dusk (autosave, repairs, healing, goals, banners,
stingers) checks `TimeManager.resuming` first.

## Groups
| Group | Members | Why |
|-------|---------|-----|
| `player` | Player | Find the player from anywhere |
| `enemy` | Neighbor | Player attacks + arrows hit these (`Combat.try_hit`) |
| `red_house` / `blue_house` | House (by team) | AI targets, attack rules |
| `interactable` | Door (Shop, house doors, exits), CropSpot, ForSaleSign, WoodTree, BuildSite, TownSign, Shopkeeper, Bed, Chest. Optional: `get_interact_priority()` (lower wins), `can_repeat_interact()` (hold E) | Player's E key. Needs `interact(player)` + `get_interact_prompt()`; optional `set_highlighted(on)` |
| `saveable` | House x2, FarmPlot x6, WoodTree x8 | SaveManager. Needs `save_id`, `save_data()`, `load_data()` |
| `red_plot` / `blue_plot` | FarmPlot (by team) | Neighbor + helpers find fields (check `is_unlocked()`); tests |
| `tree` | WoodTree | Woodcutters find trees |
| `build_site` | BuildSite | Helper name index |
| `red_helper` | your Helpers | Minions and the neighbor can target them; HUD count |
| `minion` | the neighbor's Helpers (also in `enemy`) | HUD count; guards and you hit them |
| `blue_camp` | BlueCamp | tests |

## Physics layers
| # | Name | On it | Notes |
|---|------|-------|-------|
| 1 | world | (nothing yet) | For future walls/fences |
| 2 | player | Player, your Helpers | Mask: world + buildings |
| 3 | enemy | Neighbor, his minions | Mask: world + buildings. Melee query + arrows mask this |
| 4 | buildings | House footprints, Shop/Footprint, TownSign/Post, furniture, tree trunks, built huts | Solid. Melee + arrows mask this (raids; arrows stop here) |
| 5 | interactables | Doors, CropSpots, ForSaleSigns, trees, build lots, TownSign, Shopkeeper, Bed, Chest | Player InteractArea masks this |

Building collision is only the **footprint** (base) of each building, so you
bump into walls but can walk behind a cap. The neighbor steers upward for
0.6 s when blocked (`Neighbor.DETOUR_SEC`): a cheap way around, no pathfinding.

## Input actions
`move_left/right/up/down` (WASD + arrows), `interact` (E), `attack` (Space, J), `switch_weapon` (Q),
`dodge` (Shift, K), `pause` (Esc), `quick_save` (F5), `toggle_fullscreen` (F11), `toggle_mute` (M),
`debug_skip_phase` (F9, debug builds only).

## Canvas layers
| Layer | What |
|-------|------|
| -1 | Sky (Atmosphere's SkyLayer) |
| 0 | The world (tinted by NightTint) |
| 2 | ScreenFx vignette |
| 3 | HUD |
| 5 | ShopMenu, BuildMenu |
| 20 | DoorFade |

## Juice conventions
- Hit flashes use `self_modulate`; `modulate` is reserved for states (destroyed grey, wind-up glow).
- `Fx.pop()` remembers the sprite's base scale in meta `base_scale` (helpers are drawn at 0.75).
- World text (damage numbers, tags) is drawn at 2x font size and scale 0.5, so it stays crisp under the 2x camera.
- Max 16 PointLight2D per canvas item in the Compatibility renderer: keep lights few and small.

## Coordinate conventions
- World = `GameConfig.WORLD_RECT` = x -1440..1920, y 0..1080. The sketch part is x 0..1920 (origin top-left of the sketch);
  the homestead west of the shop has negative x. The game starts fullscreen (window mode 3),
  stretch `canvas_items` + aspect `expand` (wider screens see a bit more world).
- The Camera2D on the Player zooms in 2x, so about 960x540 world pixels are visible at once.
- Every world sprite has its origin at the **bottom-centre** (`centered = false`,
  `offset = (-w/2, -h)`), so `position` = where it touches the ground and y-sort just works.
- Characters walk inside `GameConfig.WALK_AREA`; indoors, inside the room's `walk_rect` (`player.get_walk_rect()`).
- Attacks are queued by input and performed in `_physics_process` (safe for physics queries).
- Farm/chop actions call `Player.play_action()`: the player is busy for a moment (`is_busy()`), shows the tool, then the weapon again.
- Helper behaviour: `Helper._physics_process` switches on `job`. Workers claim their target (`claimed_by`) so two helpers never pick the same spot/tree.
