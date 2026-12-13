# Architecture

How the code is put together. If you add a system, signal or folder, update this file.

## Principles
1. **Data and logic are separated.** Numbers: `data/game_config.gd`. Upgrades: `data/upgrades/*.tres`. Weapons: `data/weapons/*.tres`. Village buildings: `data/buildings/*.tres`. Perks: `data/perks/perk_catalog.gd`. Medals: `data/medals/medal_catalog.gd`. Power-ups: `scenes/mayhem/powerups/powerup_catalog.gd`.
2. **Scenes don't reach into each other.** They talk through the `Events` signal
   bus or through groups (`get_first_node_in_group("player")`).
3. **One place per concern.** Upgrade -> stat math only in `GameState`.
   Saving only in `SaveManager`. Clock only in `TimeManager`. Perks + buffs only
   in `Arcade` (`Arcade.modify()`), which `GameState` calls.
4. **Script next to scene.** `scenes/characters/player/player.tscn` + `player.gd`.
5. **Spectacle reacts, gameplay reports** (v0.6). Gameplay scripts emit facts
   (`enemy_knocked_out`, `coin_burst`, `progress_made`...). Score, medals, KO launches,
   power-up drops, perk effects and sounds are listeners (Arcade, Medals, Mayhem,
   PerkEffects, Audio); none of them is called from gameplay code.

## Autoloads (global singletons), in load order
| Name | File | Job |
|------|------|-----|
| `Events` | `scripts/autoload/events.gd` | Signal bus |
| `GameState` | `scripts/autoload/game_state.gd` | Coins, flowers, wood, day, upgrade levels, weapons, village, derived stats |
| `TimeManager` | `scripts/autoload/time_manager.gd` | Day/night phase + timer |
| `SaveManager` | `scripts/autoload/save_manager.gd` | JSON save/load, autosave at dawn, migrations |
| `DisplaySettings` | `scripts/autoload/display_settings.gd` | Fullscreen by default, F11 toggles |
| `Progress` | `scripts/autoload/progress.gd` | Daily goals, combo counter, records, night report (stars) |
| `Arcade` | `scripts/autoload/arcade.gd` | Score + multiplier, XP + levels, perks, timed buffs, callouts, global high score, the **stat-modifier registry**. Child node `PerkEffects` runs the special perks |
| `Medals` | `scripts/autoload/medals.gd` | 40 medals tracked from `Events`, lifetime counters, global `user://medals.json` |
| `Audio` | `scripts/autoload/audio.gd` | Mixer (Master > Music, SFX buses, limiter, ducking, voice stealing), every sound reaction to `Events`, music, volume API, mute (M). Off when headless |

## Stat modifiers (v0.6)
Every derived stat in `GameState` ends in `Arcade.modify(base, stat)`:
`(base + sum of adds) * product of mults` from picked perks, timed buffs and
state mods (e.g. Berserker below 40% HP).
- Stats: `damage, crit_chance, crit_damage, attack_cooldown, move_speed, max_hp,
  dodge_cooldown, knockback, growth, golden_chance, magnet_radius` (`Arcade.STATS`).
  Arcade-only stats: `score_gain, xp_gain, mult_gain` (`Arcade.ARCADE_STATS`).
- A perk's `mods` = `{stat: [add, mult]}`. Buffs: `Arcade.add_buff(id, mods, seconds)`
  (power-ups use `&"rage_shroom"`, `&"speedy_spores"`). `Arcade.set_state_mods(id, mods)`
  switches untimed mods on/off.
- When mods change, `Events.stats_changed` fires; the player re-reads max HP.
- New stat-changing things go through here, never straight into gameplay scripts.

## Global classes (`class_name`)
| Class | File | Kind |
|-------|------|------|
| `GameConfig` | `data/game_config.gd` | Constants + `Team`, `HelperJob` enums. v0.6 numbers sit in per-stream sections (`# --- v0.6 [B1 ARCADE]` ...) |
| `UpgradeData` | `data/upgrades/upgrade_data.gd` | Resource: one upgrade |
| `UpgradeCatalog` | `data/upgrades/upgrade_catalog.gd` | List of all upgrades (lazy-loaded) |
| `WeaponData` | `data/weapons/weapon_data.gd` | Resource: one weapon (`Kind` MELEE / RANGED) |
| `WeaponCatalog` | `data/weapons/weapon_catalog.gd` | List of all weapons (lazy-loaded), `STARTING_WEAPON` |
| `BuildingData` | `data/buildings/building_data.gd` | Resource: one village building (costs, helper `job`, art) |
| `BuildingCatalog` | `data/buildings/building_catalog.gd` | List of all buildings (lazy-loaded) |
| `PerkCatalog` | `data/perks/perk_catalog.gd` | 37 perks (id, name, text, rarity, max stacks, icon, mods, special) |
| `PerkEffects` | `data/perks/perk_effects.gd` | Child of Arcade: special perks (spore blasts, chain sparks, lifesteal, sprinkler aura...) as an Events listener |
| `MedalCatalog` | `data/medals/medal_catalog.gd` | 40 medals (tier, icon, stat + target, secret), tier colours and points |
| `WoodTree` | `scenes/world/tree/wood_tree.gd` | Choppable tree, regrows at dawn (saveable, key = node name); HD look picked from the name |
| `BuildSite` | `scenes/village/build_site/build_site.gd` | Village lot: build menu, then the building + its helper |
| `Helper` | `scenes/characters/helper/helper.gd` | Mushroom helper, `team` + `job` (FARMER, WOODCUTTER, GUARD, MINION); `summoned` for the boss's temporary minions |
| `Combat` | `scripts/utils/combat.gd` | `ATTACK_MASK`, `try_hit()`: the one place that decides if a hit counts. `can_hit()`, `blast()` (area hit, night only) |
| `Arrow` | `scenes/combat/arrow/arrow.gd` | Flying arrow (Area2D), stops at the first enemy or building |
| `Door` | `scenes/world/door/door.gd` | Interactable that sends the player in/out (`Access` ALWAYS / DAY_ONLY / NIGHT_ONLY) |
| `Interior` | `scenes/interiors/interior.gd` | A room: size, walk rect, `EntrySpawn`, exit marker. Optional time-of-day dressing found by name: `NightShade`, `WindowNight`, `Sunbeam`, `Fire`, `Glow*` |
| `HealthComponent` | `scripts/components/health_component.gd` | HP node |
| `CharacterLook` | `scripts/components/character_look.gd` | Child of every mushroom: picks the sprite-sheet frame + troll face by polling the parent (moving? attacking? hurt? KO? `_windup`?). Owns the sprite's texture/offset/scale. `force_pose()`, `set_character(CharacterLook.BOSS)` |
| `Fx` | `scripts/utils/fx.gd` | Juice: hit flash, pop, bursts, damage numbers, float text, shake, hit-stop, `slow_mo()`, `flash()`, `ground_ring()`, `node_timer()`. Autoload-free (tests use it) |
| `MayhemFx` | `scenes/mayhem/mayhem_fx.gd` | Helpers for Mayhem effects: `make_unshaded()`, `unlit()` |
| `BodyAnimator` | `scripts/components/body_animator.gd` | Child node: drop shadow, walk waddle/bob, idle breathing for a sprite |
| `ShakeCamera` | `scripts/components/shake_camera.gd` | Camera2D with trauma-based shake (`Fx.shake()` finds it by group `shake_camera`) |
| `NightLight` | `scripts/components/night_light.gd` | PointLight2D that fades in with darkness and flickers |
| `BuildingArt` | `scenes/buildings/common/building_art.gd` | Static: HD path / variant lookup, `place()` a sprite bottom-centre at 0.5, `place_glow()`, `place_shadow()` |
| `GroundShadow` | `scenes/buildings/common/ground_shadow.gd` | Sprite2D: soft contact shadow, z -3, lighter at night |
| `NightGlow` | `scenes/buildings/common/night_glow.gd` | Additive window/lamp glow that follows darkness; divides out the night `CanvasModulate` so it keeps its colour |
| `Atmosphere` | `scenes/world/atmosphere/atmosphere.gd` | Sky layer (`overworld_sky.gdshader`, CanvasLayer -1, hidden indoors), sky palette, pollen, fireflies, butterflies. `make_sky_material()` for other screens |
| `Terrain` | `scenes/world/atmosphere/terrain.gd` | The overworld ground: one Sprite2D with `terrain.gdshader` over the splat mask. Static queries `sample()`, `is_open_grass()` |
| `WorldMood` | `scenes/world/atmosphere/world_mood.gd` | Static: darkness, sunset, dawn, blood, world tint, sun/moon position. One place for "what does the light look like now" |
| `Butterfly` | `scenes/world/atmosphere/butterfly.gd` | Drawn butterfly that flutters around a home point |
| `GrassField` | `scenes/world/decor/grass_field.gd` | One mesh with ~10,000 swaying grass tufts + flowers, kept off road/soil by the terrain mask (mesh cached in a static) |
| `GoalCatalog` | `data/goals/goal_catalog.gd` | Daily goal templates, `make_goal()` |
| `ResourceChip`, `StatBar`, `DayClock`, `GoalsPanel`, `ComboCounter`, `NightReport` | `scenes/ui/hud/widgets/` | HUD widgets |
| `PerkIcon` | `scenes/ui/arcade/perk_icon.gd` | Vector icon for a perk (`icon` id), reusable anywhere |
| `BouncyButton`, `MetaStyle`, `MedalBadge`, `MedalToast`, `MedalsScreen`, `HowToPlay`, `ResultsScreen` | `scenes/ui/meta/` | Menu building blocks: wobbly buttons, palette/fonts/styles, medal badge, toast, medals grid, how-to-play page, results screen |
| `TitleLogo` | `scenes/ui/title_screen/title_logo.gd` | Bouncing title letters (poke them) |
| `Player` | `scenes/characters/player/player.gd` | Red mushroom |
| `Neighbor` | `scenes/characters/neighbor/neighbor.gd` | Blue mushroom AI; `is_boss()`, `boss` (the BossBrain or null) |
| `House` | `scenes/buildings/house/house.gd` | Both houses (`team` export); loads the `hd/` art + damage looks itself |
| `FarmPlot` | `scenes/farm/farm_plot/farm_plot.gd` | Soil + 8 CropSpots; `team`, `mirrored` exports |
| `CropSpot` | `scenes/farm/crop_spot/crop_spot.gd` | One planting spot: stage, growth, water. Sprites `Hill`, `Wet` (alpha = water), `PlantPivot/PlantSprite` (per-stage HD texture) |

### v0.6 scene scripts (no `class_name`)
| Script | What |
|--------|------|
| `scenes/ui/arcade/arcade_overlay.gd` | `Main/ArcadeOverlay` (layer 4): `score_panel.gd`, `xp_bar.gd`, `score_pops.gd`, `callout_layer.gd`, `perk_cards.gd`. Only listens to Events + reads Arcade; animates in real time |
| `scenes/ui/meta/meta_overlay.gd` | `Main/MetaOverlay` (layer 6): medal toasts and the results screen (waits 0.45 s for `game_results_ready`, else builds a fallback) |
| `scenes/mayhem/mayhem_director.gd` | `Main/Mayhem`: KO ragdolls, coin flights, power-up drops and effects, buff looks on the player, boss bar, screen flash. UI on its own CanvasLayer 7 |
| `scenes/mayhem/boss/boss_brain.gd` | MEGA BLUE: added to the Neighbor on blood-moon nights, takes over his physics, swaps his look (`BossRig/BossSprite`), runs swipe / slam / charge / summon / enrage. Numbers from GameState (`get_boss_*`) |
| `scenes/mayhem/powerups/powerup.gd` | A pickup: bobs, magnets in within `GameState.get_magnet_radius()`, fizzles out |
| `scenes/mayhem/fx/*.gd`, `scenes/mayhem/ui/boss_bar.gd` | KO ragdoll, coin flyer, player buff looks (`MayhemBuff_<id>`), spore blast, boss health bar |
| `scenes/main/screen_fx.gd` | `Main/ScreenFx` (layer 2): vignette (hurt pulse, blood rim, dusk rays) + the only `WorldEnvironment` (grading + glow, `get_grading_environment()`) |
| `scenes/world/decor/prop_scatter.gd` | `Overworld/YSort/Props`: 655 decor props from the generated `LAYOUT`; skips props on live blockers and on anything that isn't open grass |

## Scene tree at runtime
```
root
├── Events / GameState / TimeManager / SaveManager / DisplaySettings / Progress / Arcade / Medals / Audio   (autoloads)
│                                                     (Arcade has a PerkEffects child)
└── Main (scenes/main/main.tscn)                      main.gd: tint (WorldMood.tint()), game over, F5 save
    ├── Overworld (scenes/world/overworld.tscn)
    │   ├── Terrain           Sprite2D z -100, terrain.gdshader over terrain_mask.png (grass, road, cobbles, soil)
    │   ├── Atmosphere        SkyLayer (CanvasLayer -1, overworld_sky shader), pollen/fireflies, butterflies
    │   ├── GrassField        z -50, one mesh of swaying grass tufts and little flowers
    │   ├── Ground            z -10: things you walk ON
    │   │   ├── RedFarmPlot   (team RED, save_id farm_plot_1)
    │   │   │   ├── Soil      (HD soil bed; the blue plot uses a mirrored render, not flip_h)
    │   │   │   └── Spots/Spot0..7   CropSpot: Hill, Wet, PlantPivot/PlantSprite, Overlay
    │   │   ├── BlueFarmPlot  (team BLUE, mirrored, save_id blue_farm_plot)
    │   │   └── Field2..Field5 (RED, unlock_level 1..4, save_id farm_plot_2..5) + ForSaleSign
    │   └── YSort             y_sort_enabled: things you walk AROUND
    │       ├── Props                655 decor props (some solid, layer 4)
    │       ├── Shop (Door), RedHouse, BlueHouse, TownSign   (solid footprints, HD sprite + GroundShadow + NightGlow)
    │       ├── RedHouseDoor, BlueHouseDoor                 (Door areas at the house doors)
    │       ├── Player
    │       │   ├── BodyAnimator (shadow, waddle), Sprite2D + CharacterLook, Lantern (NightLight)
    │       │   ├── WeaponPivot/WeaponSprite, AttackFx
    │       │   ├── (MayhemBuff_<id>)  power-up looks, added at runtime
    │       │   └── Camera2D  ShakeCamera, zoom GameConfig.CAMERA_ZOOM, limits = current area
    │       ├── LampPost1..6         NightLight on a post (lights come on at dusk)
    │       ├── Neighbor             Sprite2D + CharacterLook; (BossBrain + BossRig on blood-moon nights)
    │       ├── Tree1..Tree8         WoodTree (saveable as tree_<name>)
    │       ├── VillageSite1..6      BuildSite (key in GameState.village = node name)
    │       ├── BlueCamp             Hut1..3 appear as the neighbor hires minions
    │       ├── (Helper nodes)       spawned at runtime by BuildSites, BlueCamp and the boss
    │       ├── (KO ragdolls, power-ups, shockwaves)   spawned by Mayhem
    │       ├── ShopInterior       (Interior at x 2400) counter, Shopkeeper (CharacterLook), ExitDoor
    │       ├── RedHouseInterior   (x 3800) Bed, table, ExitDoor
    │       └── BlueHouseInterior  (x 5200) Chest, bed, table, ExitDoor
    │   └── Markers           ShopOutside, RedHouseOutside, BlueHouseOutside (where exits drop you)
    ├── NightTint             CanvasModulate (world only, UI unaffected): WorldMood.tint()
    ├── ScreenFx              CanvasLayer 2, vignette + WorldEnvironment "Grading" (glow, saturation, contrast)
    ├── HUD                   CanvasLayer 3 (process_mode ALWAYS: pause/game over); pause popups on layer 7
    ├── Mayhem                Node2D (MayhemDirector); its UI on CanvasLayer 7 ("MayhemUI")
    ├── ArcadeOverlay         CanvasLayer 4 (process_mode ALWAYS): score, XP bar, pops, callouts, perk cards
    ├── MetaOverlay           CanvasLayer 6 (process_mode ALWAYS): medal toasts, results screen
    ├── ShopMenu              CanvasLayer 5 (process_mode ALWAYS, pauses the tree)
    ├── BuildMenu             CanvasLayer 5, made in code (pauses the tree)
    └── DoorFade              CanvasLayer 20, black ColorRect for door transitions
```
Interiors are rooms in the same world, far right of the map (decision 0007): the
overworld keeps simulating while you are inside. Arrows are added next to the player in YSort.

Flow: `title_screen.tscn` (main scene in project settings) -> Play / Continue / New Game -> `main.tscn`.
Game over -> results screen -> PLAY AGAIN (reload the last save) / NEW GAME / TITLE.
The title screen builds its backdrop in code: `Atmosphere.make_sky_material()` for the
sky and a Sprite2D with `terrain.gdshader` showing world x 0..1920 at 1:1.

## Signals on the bus (`Events`)
| Signal | Emitted by | Used by |
|--------|------------|---------|
| `coins_changed(amount)` | GameState | HUD, ShopMenu, Medals, Audio |
| `flowers_changed(amount)` | GameState | HUD, ShopMenu |
| `upgrade_purchased(id, level)` | GameState | House (walls) |
| `day_started(day)` | TimeManager (also from `begin()`, see note below) | House, Neighbor, Player (heal), HUD, SaveManager (autosave), Progress, Arcade, Medals, PerkEffects, Mayhem, Audio |
| `night_started(day)` | TimeManager | Neighbor (boss on blood moons), HUD, Medals |
| `phase_time_changed(left, length)` | TimeManager every frame | HUD clock bar |
| `player_health_changed(cur, max)` | Player | HUD, PerkEffects (Berserker) |
| `player_knocked_out` / `player_respawned` | Player | Arcade (multiplier reset), Medals, PerkEffects (Rage Quit), Audio |
| `house_health_changed(team, cur, max)` | House | HUD, Medals (flawless night) |
| `house_destroyed(team)` | House | Main (RED = game over), Progress, Arcade (raid), Medals, Audio |
| `neighbor_knocked_out` | Neighbor | (kept; listeners use `enemy_knocked_out`) |
| `show_message(text)` | anyone | HUD toast |
| `interact_prompt_changed(text)` | Player | HUD prompt |
| `open_shop_requested` | Shopkeeper (inside the shop) | ShopMenu, Medals |
| `weapon_purchased(id)` | GameState | HUD, ShopMenu, Medals |
| `wood_changed(amount)` | GameState | HUD, BuildMenu |
| `open_build_menu_requested(site_id)` | BuildSite (empty lot) | BuildMenu |
| `building_built(site_id, building_id)` | GameState.build() | BuildSite (show building, spawn helper), Medals |
| `helper_hired(team, job)` | BuildSite, BlueCamp, BossBrain (summons) | HUD (helper counts), Medals |
| `weapon_equipped(id)` | GameState | Player (sprite), HUD, ShopMenu |
| `travel_requested(destination, interior)` | Door | Main (fade + `player.enter_area`) |
| `area_changed(interior)` | Player | Main (indoor tint), HUD (room name), Atmosphere (sky hidden indoors). `interior` null = outside |
| `game_over(reason)` | Main | HUD, MetaOverlay, Mayhem, Arcade (results), Medals, Audio |
| `game_saved` / `game_loaded` | SaveManager | Arcade (writes records) |
| `progress_made(kind, amount)` | CropSpot, GameState (sell, wood), Player (dodge), Neighbor/Helper (KOs, `boss_ko`) | Progress (goals), Arcade (score/XP), Medals, PerkEffects |
| `player_hit_landed(target, damage, crit)` | Combat.try_hit (player's hits only) | Progress (combo, crit/raid goals), Arcade, Medals, PerkEffects, Audio |
| `player_hurt(amount)` | Player | ScreenFx (red pulse), Arcade (multiplier), ArcadeOverlay, Medals, PerkEffects, Audio |
| `player_dodged` | Player (hit during i-frames) | Medals, PerkEffects (Adrenaline), Audio |
| `combo_changed(count)` | Progress | HUD ComboCounter, Arcade, Medals, Audio (pitch) |
| `goals_changed` | Progress | HUD GoalsPanel |
| `goal_completed(text, reward)` | Progress | HUD toast, Arcade, ArcadeOverlay, Audio |
| `goals_swept(bonus)` | Progress | HUD toast, Arcade, Medals, Audio |
| `night_report_ready(report)` | Progress (at dawn) | HUD NightReport, Arcade (stars), ArcadeOverlay |
| `golden_flower_harvested(position, coins)` | CropSpot | Audio |
| **v0.6** | | |
| `score_changed(score, multiplier)` | Arcade | ArcadeOverlay, Medals, Audio |
| `score_popped(points, world_position, reason)` | Arcade | ArcadeOverlay (floating pops), Audio |
| `xp_changed(xp, xp_to_next, level)` | Arcade | ArcadeOverlay (XP bar) |
| `level_up(level)` | Arcade | ArcadeOverlay, Medals, Audio |
| `perk_choice_requested(choices)` | Arcade (ids of the cards on offer) | ArcadeOverlay (perk cards, pauses the tree), Audio |
| `perk_chosen(perk_id)` | Arcade.choose_perk() | Medals, PerkEffects, Audio |
| `stats_changed` | Arcade (perk picked, buff started/ended) | Player (re-reads max HP) |
| `callout(text, style)` | Arcade, Mayhem, BossBrain. Styles `hit`, `crit`, `ko`, `troll`, `epic` | ArcadeOverlay, Audio |
| `buff_changed(buff_id, seconds_left)` | Arcade.add_buff() (0 = ended) | Mayhem (player buff looks), Audio |
| `game_results_ready(results)` | Arcade (on `game_over`) | MetaOverlay (results screen), Audio |
| `medal_unlocked(medal_id)` | Medals | MetaOverlay (toast), Audio |
| `enemy_knocked_out(enemy, world_position, kind)` | Neighbor, Helper. kind `neighbor` / `minion` / `boss` | Arcade, Medals, Mayhem (ragdoll, drops), MetaOverlay, PerkEffects, Audio |
| `coin_burst(world_position, amount)` | Neighbor, Helper, House (raid), LootChest, CropSpot (golden), PerkEffects. Visual only | Mayhem (coin flights), Audio |
| `powerup_collected(powerup_id)` | Mayhem | Arcade, Audio |
| `boss_spawned(boss)` | BossBrain | Mayhem (boss bar), Audio (boss music) |
| `boss_health_changed(current, maximum)` | BossBrain | Mayhem (boss bar), Audio |
| `boss_defeated` | Neighbor (boss KO) | Arcade, Medals, Mayhem, Audio |
| `mayhem_cue(kind, world_position)` | Mayhem, KoRagdoll, Powerup, BossBrain. Kinds: `ko_launch, ko_bounce, ko_poof, coin_land, powerup_drop, powerup_expire, spore_bomb, boss_hulk, boss_step, boss_swipe, slam_windup, slam, charge_windup, charge, boss_dazed, summon, enrage, boss_ko` | Audio (`MAYHEM_SOUNDS`) |

Note: `TimeManager.begin()` (new game / load) DOES emit `day_started` / `night_started`
for the current phase, with `TimeManager.resuming == true` while it does. Anything that
should only happen at a REAL dawn/dusk (autosave, repairs, healing, goals, banners,
stingers, records, night results for medals) checks `TimeManager.resuming` first.

## Groups
| Group | Members | Why |
|-------|---------|-----|
| `player` | Player | Find the player from anywhere |
| `enemy` | Neighbor (also as MEGA BLUE), his minions | Player attacks + arrows + blasts hit these (`Combat.try_hit`) |
| `red_house` / `blue_house` | House (by team) | AI targets, attack rules |
| `interactable` | Door (Shop, house doors, exits), CropSpot, ForSaleSign, WoodTree, BuildSite, TownSign, Shopkeeper, Bed, Chest. Optional: `get_interact_priority()` (lower wins), `can_repeat_interact()` (hold E) | Player's E key. Needs `interact(player)` + `get_interact_prompt()`; optional `set_highlighted(on)` |
| `saveable` | House x2, FarmPlot x6, WoodTree x8 | SaveManager. Needs `save_id`, `save_data()`, `load_data()` |
| `red_plot` / `blue_plot` | FarmPlot (by team) | Neighbor + helpers find fields (check `is_unlocked()`); tests |
| `tree` | WoodTree | Woodcutters find trees |
| `build_site` | BuildSite | Helper name index |
| `red_helper` | your Helpers | Minions and the neighbor can target them; HUD count |
| `minion` | the neighbor's Helpers (also in `enemy`) | HUD count; guards and you hit them |
| `blue_camp` | BlueCamp | tests |
| `mayhem` | MayhemDirector | Find the director from anywhere (`spore_blast()`, `drop()`) |
| `screen_flash` | MayhemDirector | `Fx.flash()` |
| `powerup` | Power-up pickups | tests |
| `terrain` | Terrain | GrassField (mask), tests |
| `meta_overlay`, `results_screen_host` | MetaOverlay | HUD hides its old game-over panel when a results host exists |
| `shake_camera` | the player's Camera2D | `Fx.shake()` |

Prop scatter also reads `red_plot`, `blue_plot`, `red_house`, `blue_house`, `tree`,
`build_site`, `interactable` and `blue_camp` to skip props that would land on them.

## Physics layers
| # | Name | On it | Notes |
|---|------|-------|-------|
| 1 | world | (nothing yet) | For future walls/fences |
| 2 | player | Player, your Helpers | Mask: world + buildings |
| 3 | enemy | Neighbor, his minions | Mask: world + buildings. Melee query + arrows mask this |
| 4 | buildings | House footprints, Shop/Footprint, TownSign/Post, furniture, tree trunks, built huts, solid props (boulders, logs; only outside `WALK_AREA`), shop barrel + seed sacks | Solid. Melee + arrows mask this (raids; arrows stop here) |
| 5 | interactables | Doors, CropSpots, ForSaleSigns, trees, build lots, TownSign, Shopkeeper, Bed, Chest | Player InteractArea masks this |

Building collision is only the **footprint** (base) of each building, so you
bump into walls but can walk behind a cap. The neighbor steers upward for
0.6 s when blocked (`Neighbor.DETOUR_SEC`): a cheap way around, no pathfinding.

## Input actions
`move_left/right/up/down` (WASD + arrows), `interact` (E), `attack` (Space, J), `switch_weapon` (Q),
`dodge` (Shift, K), `pause` (Esc), `quick_save` (F5), `toggle_fullscreen` (F11), `toggle_mute` (M),
`debug_skip_phase` (F9, debug builds only).
Perk cards read keys directly (no actions): 1-4 or the mouse pick a card; arrows / A-D +
Enter / Space / E work once you used the keyboard to highlight one.

## Canvas layers
| Layer | What |
|-------|------|
| -1 | Sky (Atmosphere's SkyLayer) |
| 0 | The world (tinted by NightTint) |
| 2 | ScreenFx vignette. The grading `WorldEnvironment` touches layers up to here, never the UI |
| 3 | HUD |
| 4 | ArcadeOverlay (score, XP bar, pops, callouts, perk cards) |
| 5 | ShopMenu, BuildMenu |
| 6 | MetaOverlay (medal toasts, results screen) |
| 7 | Pause-menu popups (medals, how to play) from the HUD; MayhemUI (coin flyers, boss bar, screen flash) |
| 20 | DoorFade |

## Global files (`user://`, not in the save)
| File | Owner | What | Tests |
|------|-------|------|-------|
| `savegame.json` | SaveManager | The run (see SAVE_SYSTEM.md) | Shared: run checks alone |
| `medals.json` | Medals | `{"version", "unlocked": {id: unix time}, "stats": {...}}` | `Medals.persist = false` |
| `arcade_records.json` | Arcade | `{"high_score", "best_level", "best_day"}`; the title reads it | `Arcade.persist` is off in scripted (`-s`) runs |
| `settings.cfg` | Audio | `[audio] muted, master_volume, music_volume, sfx_volume` | `Audio.settings_path` can point elsewhere |

All runs of the project share these (same project name), including parallel test runs
in other worktrees.

## Tests
- `tools/run_checks.sh`: boots the real game (fails on any SCRIPT ERROR), then runs
  `tests/smoke_test.gd`.
- The smoke test ends by running every `tests/sections/*.gd` in name order. A section is
  a `RefCounted` with `func run(t) -> void` (`t` = the runner: `t.check()`, `t.new_game()`,
  `t.wait_frames()`, `t.wait_sec()`, `t.root`...). Sections: `00_core_modifiers`,
  `10_characters`, `20_buildings`, `30_farm`, `40_world`, `50_arcade`, `60_meta`,
  `70_mayhem`, `80_audio`. Same rules as the smoke test: no autoload class names,
  get autoloads with `t.root.get_node("Name")`.
- `t.new_game()` gives a pinned run: no random crits / golden flowers, `Progress` and
  `Arcade` paused (no score, no perk cards, no random power-up drops).
- Screenshots: `tests/screenshot_tour.gd` (whole game) and `tests/shots/<stream>.gd`
  (one per v0.6 stream; run with xvfb, see the header of each file).

## Juice conventions
- Hit flashes use `self_modulate`; `modulate` is reserved for states (wind-up glow, boss tint).
- `Fx.pop()` remembers the sprite's base scale in meta `base_scale` (helpers are drawn at 0.375 = 0.5 x 0.75).
- World text (damage numbers, tags) is drawn at 2x font size and scale 0.5, so it stays crisp under the 2x camera.
- Max 16 PointLight2D per canvas item in the Compatibility renderer: keep lights few and small.
  The Terrain is ONE canvas item under the whole overworld, so every lamp counts for it.
- Hit-stop and slow-mo share one time-scale owner in `Fx`; arcade/meta/mayhem UI animates in real time.
- Glowing effects use `MayhemFx.make_unshaded()` (skips the night tint and lights) + `MayhemFx.unlit()`.
  `NightGlow` instead divides out the night `CanvasModulate`.
- Waits owned by a node: `await Fx.node_timer(self, sec)` (pauses with the game, freed with
  the node), not `get_tree().create_timer()`.

## Coordinate conventions
- World = `GameConfig.WORLD_RECT` = x -1440..1920, y 0..1080. The sketch part is x 0..1920 (origin top-left of the sketch);
  the homestead west of the shop has negative x. The game starts fullscreen (window mode 3),
  stretch `canvas_items` + aspect `expand` (wider screens see a bit more world).
- The Camera2D on the Player zooms in 2x, so about 960x540 world pixels are visible at once.
- Every world sprite has its origin at the **bottom-centre** (`centered = false`,
  `offset = (-w/2, -h)`), so `position` = where it touches the ground and y-sort just works.
  HD art is drawn at 2x and shown at `scale = 0.5`.
- The terrain mask covers x -1440..1920, y 320..1080 at 2 world px per texel
  (`Terrain.MASK_ORIGIN` / `MASK_SCALE`, also in `tools/render_terrain.py`).
- Characters walk inside `GameConfig.WALK_AREA`; indoors, inside the room's `walk_rect` (`player.get_walk_rect()`).
- Attacks are queued by input and performed in `_physics_process` (safe for physics queries).
- Farm/chop actions call `Player.play_action()`: the player is busy for a moment (`is_busy()`), shows the tool, then the weapon again.
- Helper behaviour: `Helper._physics_process` switches on `job`. Workers claim their target (`claimed_by`) so two helpers never pick the same spot/tree.
