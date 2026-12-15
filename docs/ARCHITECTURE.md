# Architecture

How the code is put together. If you add a system, signal or folder, update this file.

## Principles
1. **Data and logic are separated.** Numbers: `data/game_config.gd`. Upgrades: `data/upgrades/*.tres`. Weapons (melee, bow, guns): `data/weapons/*.tres`. Village buildings and defenses: `data/buildings/*.tres` (per-level defense numbers: `GameConfig.DEFENSE_STATS`). Perks: `data/perks/perk_catalog.gd`. Medals: `data/medals/medal_catalog.gd`. Goals: `data/goals/goal_catalog.gd`. Power-ups: `scenes/mayhem/powerups/powerup_catalog.gd`.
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
6. **Sounds are cues** (v0.7). Gameplay emits a fact (`gun_fired`, `explosion`,
   `wave_started`...) or `Events.sfx_cue(kind, pos)`; `audio.gd` maps it to a sound
   (`GUN_SOUNDS`, `CUE_SOUNDS`). Gameplay scripts never call `Audio.play()` with a new name.
7. **Explosions are events** (v0.7). Whoever blows something up hurts things itself
   and emits `Events.explosion(pos, radius, team)`; `GunWorldFx` draws the fireball.

## Autoloads (global singletons), in load order
| Name | File | Job |
|------|------|-----|
| `Boot` | `scripts/autoload/boot.gd` | v0.9: first autoload. Copies the old "Mushroom Wars" user files into the fixed `ShroomFeud` folder once (`user://migrated.cfg`) |
| `Events` | `scripts/autoload/events.gd` | Signal bus |
| `Loc` | `scripts/autoload/loc.gd` | v0.9: languages. Finds `assets/i18n/*.json`, picks the best match for the OS locale (or `GAME_LANG`), `set_language()`, saves it in settings.cfg `[general] language` |
| `GameState` | `scripts/autoload/game_state.gd` | Coins, flowers, wood, day, upgrade levels, weapons, village, derived stats |
| `TimeManager` | `scripts/autoload/time_manager.gd` | Day/night phase + timer |
| `SaveManager` | `scripts/autoload/save_manager.gd` | JSON save/load, autosave at dawn, migrations |
| `DisplaySettings` | `scripts/autoload/display_settings.gd` | Fullscreen by default, F11 toggles |
| `Progress` | `scripts/autoload/progress.gd` | Daily goals (v0.7: also crates, goblin, range, build, Town Hall, gun hits/KOs, waves), combo counter, records, night report (stars) |
| `Arcade` | `scripts/autoload/arcade.gd` | Score + multiplier, XP + levels, perks, timed buffs, callouts, global high score, the **stat-modifier registry**. Child node `PerkEffects` runs the special perks |
| `Medals` | `scripts/autoload/medals.gd` | 90 medals tracked from `Events`, lifetime counters, global `user://medals.json` |
| `Audio` | `scripts/autoload/audio.gd` | Mixer (Master > Music, SFX buses incl. `SFX_L` / `SFX_R` / `SFX_FAR*` for positional sound, limiter, ducking, 32 voices with per-sound rules, round-robin takes), every sound reaction to `Events` + `sfx_cue`, music (boss > siege > night > day), volume API, mute (M). Off when headless (`Audio.simulate` runs the bookkeeping for tests) |
| `Controls` | `scripts/autoload/controls.gd` | v0.9: who plays with which device. Pad events added to the actions at runtime, `p2_*` actions, `get_move(player)`, `is_pressed(player, a)`, `prompt()` / `glyph()` / `fill_prompt()` (button hints), rebinding (settings.cfg `[controls]`), rumble, pad menu navigation (`_tick_nav`), joining player 2 |
| `Legacy` | `scripts/autoload/legacy.gd` | v0.9: meta progression between runs in `user://legacy.json`: legacy points (`pay_run()`), unlocks (`GameConfig.LEGACY_UNLOCKS`), grudge ladder. `persist` off in scripted runs |
| `Platform` | `scripts/autoload/platform.gd` | v0.9: Steam glue through GodotSteam ONLY if it is installed and `GameConfig.STEAM_APP_ID` is set: achievements (= medals), leaderboard, rich presence, overlay pause, `is_steam_deck()`. See `docs/STEAM.md` |
| `Playtest` | `scripts/autoload/playtest.gd` | v0.9: playtest logs (`user://playtest/run_<stamp>.json`, debug and "playtest" builds only) and the F8 feedback box. `tools/playtest_report.py` sums the logs up |
| `Nav` | `scripts/autoload/nav.gd` | v0.10: path finding. One `AStarGrid2D` (16 px cells) over `GameConfig.WALK_AREA`, built from the layer-4 footprints that exist, rebuilt (deferred, once a frame at most) on `Events.nav_changed` / `building_built` / `building_wrecked` / `building_repaired`. `next_point_for(walker, to)` (cached path per walker, stuck handling), `next_point`, `find_path`, `is_walkable`, `nearest_walkable`, `request_rebuild`, signal `rebuilt`. Breakable blockers (group `nav_breakable`, barricade lots) cost 12x instead of closing the way. Rooms have no grid. |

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
- v0.7 stats (any name works with `modify()`, these are read by GameState): `magazine`,
  `reload` (guns; the supply crate's `&"ammo_crate"` buff uses them), `defense_damage`
  (every defense's damage), `crate_coins`, `goblin_coins`. No perk uses the last three yet.

## Global classes (`class_name`)
| Class | File | Kind |
|-------|------|------|
| `GameConfig` | `data/game_config.gd` | Constants + `Team`, `HelperJob` enums. v0.6 and v0.7 numbers sit in per-stream sections (`# --- v0.6 [B1 ARCADE]`, `# --- v0.7 [G1 GUNS]` ...) |
| `UpgradeData` | `data/upgrades/upgrade_data.gd` | Resource: one upgrade |
| `UpgradeCatalog` | `data/upgrades/upgrade_catalog.gd` | List of all upgrades (lazy-loaded) |
| `WeaponData` | `data/weapons/weapon_data.gd` | Resource: one weapon (`Kind` MELEE / RANGED / GUN). Gun fields: `category`, `unlock_village_level`, `magazine`, `reload_sec`, `automatic`, `pellets`, `spread_deg`, `pierce`, `explosion_radius`, `recoil`, `shake`, `spin_up_sec`, `move_speed_mult`, `bullet_kind`, `knockback`, rig `grip` / `muzzle` / `eject` (written by `render_guns.py`), `casing`, `flash` |
| `WeaponCatalog` | `data/weapons/weapon_catalog.gd` | List of all weapons (lazy-loaded), `STARTING_WEAPON`, `SLOTS` (guns on keys 1-6), `get_slot_weapon()`, `get_slot_of()` |
| `BuildingData` | `data/buildings/building_data.gd` | Resource: one village building or defense: costs, helper `job`, art, `category` (work / home / economy / defense / fun), `lot_kind` (village / defense), `unlock_village_level`, `max_level` + `level_coin_costs` / `level_wood_costs`, `max_hp` + `hp_per_level`, `housing`, `scene_path`, per-level arrays (`workers_per_level`, `work_speed_per_level`, `gun_per_level`, `militia_per_level`, `dawn_income_per_level`; read with `BuildingData.at_level()`) |
| `BuildingCatalog` | `data/buildings/building_catalog.gd` | List of all buildings (lazy-loaded); defenses and the Target Range are appended at the end |
| `PerkCatalog` | `data/perks/perk_catalog.gd` | 51 perks (id, name, text, rarity, max stacks, icon, mods, special) |
| `PerkEffects` | `data/perks/perk_effects.gd` | Child of Arcade: special perks (spore blasts, chain sparks, lifesteal, sprinkler aura...) as an Events listener |
| `MedalCatalog` | `data/medals/medal_catalog.gd` | 90 medals (tier, icon, stat + target, secret), tier colours and points |
| `WoodTree` | `scenes/world/tree/wood_tree.gd` | Choppable tree, regrows at dawn (saveable, key = node name); HD look picked from the name |
| `BuildSite` | `scenes/village/build_site/build_site.gd` | A lot (`VillageSite*` / `DefenseSite*`): `lot_kind`, `unlock_level`, `accepts(data)`, `is_unlocked()`. Shows the building's per-level art (`<tex>_lv<N>`, `_ruin`), owns its HP (`take_damage`, `is_wrecked()`, dawn repair), the solid footprint `body`, the damage shader / smoke / fire / HP bar, `LevelPips`, its helpers (`GameState.get_hut_workers()`). Instances `BuildingData.scene_path` as child `BuildingScene` and calls `setup(site)` / `set_level(level)` |
| `Helper` | `scenes/characters/helper/helper.gd` | Mushroom helper, `team` + `job` (FARMER, WOODCUTTER, GUARD, MINION); `summoned` for the boss's temporary minions; `set_gear(speed, gun)` (hut level: faster workers, armed guards) |
| `Combat` | `scripts/utils/combat.gd` | The one place that decides if a hit counts. Your side: `ATTACK_MASK`, `try_hit()`, `can_hit()`, `can_hit_now()` (night, or `ANY_TIME_GROUP`), `blast()` (area, night only), `try_hit_feel()` (bullets: caller picks shake/hit-stop), `blast_all()` (rockets: + any-time targets + the thing hit), `try_hit_defense()` (no shake, no hit-stop, no score). Blue side: `ENEMY_ATTACK_MASK`, `RED_GROUPS`, `is_red_target()`, `try_hit_red()`. `target_of(collider)` = the node that takes damage; `is_player(attacker)` gates shake, hit-stop and `player_hit_landed` |
| `Arrow` | `scenes/combat/arrow/arrow.gd` | Flying arrow (Area2D), stops at the first enemy or building |
| `Door` | `scenes/world/door/door.gd` | Interactable that sends the player in/out (`Access` ALWAYS / DAY_ONLY / NIGHT_ONLY) |
| `Interior` | `scenes/interiors/interior.gd` | A room: size, walk rect, `EntrySpawn`, exit marker. Optional time-of-day dressing found by name: `NightShade`, `WindowNight`, `Sunbeam`, `Fire`, `Glow*` |
| `HealthComponent` | `scripts/components/health_component.gd` | HP node |
| `CharacterLook` | `scripts/components/character_look.gd` | Child of every mushroom: picks the sprite-sheet frame + face by polling the parent (moving? attacking? hurt? KO? `_windup`?). Owns the sprite's texture/offset/scale. `force_pose()`, `set_character(CharacterLook.BOSS)` |
| `Fx` | `scripts/utils/fx.gd` | Juice: hit flash, pop, bursts, damage numbers, float text, shake, hit-stop, `slow_mo()`, `flash()`, `ground_ring()`, `node_timer()`. Autoload-free (tests use it) |
| `Bullet` | `scenes/combat/bullet/bullet.gd` | v0.7: one bullet / pellet / slug / rocket for every shooter. `Bullet.spawn(parent, shooter, from, dir, damage, team, opts)` (opts: `speed, range, crit, pierce, explosion_radius, knockback, kind, weapon_id, muzzle_px, radius`). See "Bullets" below |
| `GunFx` | `scenes/combat/fx/gun_fx.gd` | Static gun effects: `muzzle_flash()`, `impact()`, `smoke_puff()`, `explosion()`, materials `ADD` / `UNSHADED`, own random stream. Autoload-free |
| `GunWorldFx` | `scenes/combat/fx/gun_world_fx.gd` | One per world (`GunWorldFx.ensure(ysort)`, group `gun_world_fx`): draws a `GunFx.explosion()` for EVERY `Events.explosion`; pooled shell casings (`eject()`); clears `GunFx` caches on exit |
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
| `Player` | `scenes/characters/player/player.gd` | Red mushroom. v0.7 gun system: magazines per gun (`_mags`), `reload()`, `refill_ammo()`, `select_slot(1..6)`, mouse aim + aim assist, recoil, camera kick; `has_gun_out()`, `get_ammo()`, `get_reload_progress()`, `get_muzzle_position()`, `is_menu_open()`, `is_mouse_over_ui()`. `process_priority = 10` (adds gun kick after ShakeCamera) |
| `Neighbor` | `scenes/characters/neighbor/neighbor.gd` | Blue mushroom AI; `is_boss()`, `boss` (the BossBrain or null); a blaster from night 3 (`has_gun()`, `is_aiming_gun()`) |
| `House` | `scenes/buildings/house/house.gd` | Both houses (`team` export); loads the `hd/` art + damage looks itself. The red one is the Town Hall: `house_red_lv<N>` art by village level, `get_art_level()` |
| `FarmPlot` | `scenes/farm/farm_plot/farm_plot.gd` | Soil + 8 CropSpots; `team`, `mirrored` exports |
| `CropSpot` | `scenes/farm/crop_spot/crop_spot.gd` | One planting spot: stage, growth, water. Sprites `Hill`, `Wet` (alpha = water), `PlantPivot/PlantSprite` (per-stage HD texture) |

### v0.7 classes
| Class | File | Kind |
|-------|------|------|
| `WaveDirector` | `scenes/waves/wave_director.gd` | `Main/Waves`: plans tonight's waves (`make_plan()`, seeded by night + wave), runs them (`wave_started` / `wave_cleared` / `all_waves_cleared`, pays the bonuses), caps raiders alive, sends them home at dawn. `enabled_override` (-1 auto = off while `Arcade.paused`), `timing_scale` for tests |
| `Raider` | `scenes/characters/raider/raider.gd` | One raider scene, `setup(kind, wave)` before `add_child`: grunt / gunner / bomber / shield. `vanish()` (never `queue_free()` one directly), `flee()`, `Raider.fire_blue_bullet()` (also the neighbor's gun), `Raider.blast_red_side()`. FX in `raider/fx/` (aim laser, shot glow, fuse spark, bomb blast, dropped bomb) |
| `RedVillage` | `scenes/village/red_village/red_village.gd` | `Overworld/YSort/RedVillage`: spawns one `Villager` per bed, names/looks, chat scheduler, cheers, tax at dawn (`collect_tax()`), Armory militia (`_assign_militia()`), emits `population_changed(RED, ...)`. v0.8: `GameState.fit_villager_jobs()` + `_assign_jobs()` (first slots farm, next chop), `get_workers(job)`, `jobs_enabled()` / `jobs_enabled_override` |
| `Villager` | `scenes/village/villager/villager.gd` | A villager (either team): wander, idle, chat (`say()`), cheer, home, sleep, militia, KO. Collision layer 0 by day (never a target). v0.8: red villagers have a day `job` (`&"farm"` / `&"wood"` / `&""` free, `set_job()`), state `WORK`: plant / water / harvest your spots (`CropSpot.work_as_helper()`) or chop trees, preferring work near the player; tool in the `GunSprite` slot |
| `VillageGun` | `scenes/village/villager/village_gun.gd` | Gun of an armed villager or guard (`GameConfig.VILLAGER_GUNS`): `fire()` = `Bullet.spawn(.., RED)` + `gun_fired` |
| `VillageLines` | `scenes/village/villager/village_lines.gd` | Villager names and all their lines |
| `LevelPips` | `scenes/village/build_site/level_pips.gd` | Level stars at a building's feet |
| `DefenseBase` | `scenes/village/defenses/defense.gd` | Base of every defense scene: `setup(site)` / `set_level()`, `is_active()` (night, not wrecked), `find_target()`, `predict()`, `stat()`, `DefenseBase.explode()`, range ring + level pips, base art per level, wreck/repair reactions |
| `SporeTurret`, `SpikeBarricade`, `PuffballMortar`, `TeslaShroom` | `scenes/village/defenses/*.gd` | The four defenses |
| `DefenseShot`, `MortarShell` | `scenes/village/defenses/` | Turret tracer (ray on the enemy layer only) and the lobbed mortar shell (arc, ground marker, whistle) |
| `DefenseRangePreview` | `scenes/village/defenses/range_preview.gd` | `show_on(site, id)`, `clear(site)`, `range_of(id, level)`: a range ring on an empty lot |
| `DefenseArt` | `scenes/village/defenses/defense_art.gd` | **Generated** by `render_defenses.py`: frame counts, offsets, muzzle positions |
| `GameMenu`, `ItemCard`, `MenuTab`, `ArtStage`, `UiFx`, `UiKit` | `scenes/ui/common/` | v0.7 menu kit: full-screen menu base (layer 5, pauses the tree, emits `menu_visibility_changed`, `close()` is instant), the big illustrated card (driven by a spec dict), tabs, building stage, flying coins/confetti, fonts/colours/drawing helpers (`UiKit.cue(kind)` = `sfx_cue`) |
| `WeaponCard`, `WaveBadge` | `scenes/ui/hud/widgets/` | HUD weapon card + 1-6 hotbar; wave indicator under the clock |
| `SettingsPanel` | `scenes/ui/meta/settings_panel.gd` | Volume sliders, sound on/off, fullscreen (`SettingsPanel.create()`, `closed`) |

### v0.8 classes
| Class | File | What it is |
|-------|------|-----------|
| `NeighborDuel` | `scenes/characters/neighbor/neighbor_duel.gd` | The `Duel` child of the Neighbor: dodge roll (i-frames: `is_evading()`), combos, lunge, strafe, spore bomb, gun lead, rage. `physics_step()` drives his body while a move runs. Off as MEGA BLUE, by day and on EASY |
| `SporeBomb` | `scenes/characters/neighbor/spore_bomb.gd` | His lobbed bomb: arc, ground ring during the fuse, `Events.explosion(..., Team.BLUE)` + `blast_red_side()` through `Combat.try_hit_red` |

### v0.9 classes
| Class | File | What it is |
|-------|------|-----------|
| `Buddy` | `scenes/coop/buddy/buddy.gd` | Co-op player 2: a second red mushroom (yellow-orange cap) driven by `Controls` (player 2). Melee + guns, dodge, farming, downed / respawn (`local_player_downed` / `_respawned`), `p2_health_changed` |
| `NameTag` | `scenes/coop/name_tag.gd` | "P1" / "P2" pill over a character's head in a 2-player game |
| `SplitScreen` | `scenes/coop/split_screen/split_screen.gd` | Two-player split screen: a `SubViewport` sharing the world for player 2's camera, shown on the right half (CanvasLayer 1, `split_view.gdshader`) |
| `P2Banner`, `P2Hud` | `scenes/coop/ui/` | The join flow messages (layer 19) and player 2's HUD panel (bottom-right, layer 3; versus score) |
| `NeighborPilot` | `scenes/coop/versus/neighbor_pilot.gd` | Versus: player 2 drives the blue neighbor (a child of the Neighbor; `Neighbor.is_piloted()` turns his AI tricks off) |
| `RunBadge` | `scenes/run/run_badge.gd` | The run badge under the day clock: night N / 12, strikes, FINAL NIGHT, VICTORY / ENDLESS |
| `DawnFireworks` | `scenes/run/dawn_fireworks.gd` | Legacy cosmetic: rockets over the Town Hall at dawn |
| `LegacyScreen`, `NewRunPanel` | `scenes/ui/legacy/` | Title screen: legacy points + unlock shop + record; the NEW RUN panel (grudge level, unlock picks, mode: solo / co-op / versus) |
| `HudReveal` | `scenes/ui/hud/hud_reveal.gd` | Hides HUD parts in a new game and shows them one at a time as the tutorial reaches them |
| `Onboarding` | `scenes/ui/tutorial/onboarding.gd` | Static: tutorial / hint settings in settings.cfg `[onboarding]` (never in the save) |
| `TutorialBubble`, `TutorialPointer` | `scenes/ui/tutorial/` | The coach bubble (tutorial steps and first-time hints) and the bouncing arrow + highlight at the target |
| `ButtonGlyph`, `PromptBar` | `scenes/ui/common/` | The picture of an action's button on the current device (keycap, mouse, pad); a row of button hints for menu footers |
| `DemoGate`, `DemoEndScreen` | `scenes/ship/` | `Main/Demo`: ends the demo build after `DEMO_LAST_NIGHT` (`demo_ended`) with the wishlist screen (layer 8), and owns the playtest session hooks |

### v0.9 scene scripts (no `class_name`)
| Script | What |
|--------|------|
| `scenes/run/run_director.gd` | `Main/Run`: the run. Strikes when the Town Hall falls (3 = game over), the Final Night (12 by default), victory (`set_run_won()`, `Legacy.pay_run()`, then `Events.run_won` -> MetaOverlay), endless after a win, legacy cosmetics. `trailer_victory()` for the trailer only |
| `scenes/coop/local_players.gd` | `Main/Players`: player 2. Join / leave (`Controls`), spawns the Buddy (co-op) or the NeighborPilot (versus), the split screen, P2 HUD, versus score |
| `scenes/ui/tutorial/tutorial.gd` | `Main/Tutorial`: the guided first day + night (steps, bubble, pointer, HUD reveal), first-time hints later on, skip |
| `scenes/ship/feedback_box.gd` | The F8 playtest feedback box (CanvasLayer 30, owned by `Playtest`) |

### v0.7 scene scripts (no `class_name`)
| Script | What |
|--------|------|
| `scenes/fun/fun_director.gd` | `Main/Fun` (saveable, `save_id` "fun"): plans the day's supply drops and the loot goblin, keeps the Target Range record. Auto events off while `Arcade.paused` unless an override is set |
| `scenes/fun/supply_drop/supply_crate.gd`, `plane_shadow.gd` | The falling / landed crate (any-time target once landed) and the plane's shadow |
| `scenes/fun/loot_goblin/loot_goblin.gd` | The loot goblin (any-time target, KO kind `&"goblin"`) |
| `scenes/fun/target_range/target_range.gd`, `range_target.gd`, `range_bull.gd` | The Target Range building scene (`setup(site)`, `set_level()`), its pop-up targets and bullseye centres |
| `scenes/fun/common/interact_proxy.gd` | An Area2D that forwards E to its owner (crate, range); uses `interact_priority` (Area2D already has `priority`) |
| `scenes/ui/town_menu/town_menu.gd` | `Main/TownMenu` (layer 5): Town Hall level + upgrade, unlock list, villagers, DAY JOBS (v0.8: - / + farmers and woodcutters, free count), buildings. Opens on `open_town_menu_requested` and T |
| `scenes/buildings/town_hall/town_hall_board.gd` | `Overworld/YSort/TownHallBoard`: E opens the town menu |
| `scenes/village/blue_camp/blue_camp.gd` | `BlueCamp` (rewritten): blue village level, huts Hut1..7, `Lv2Banner` ... `Lv5Totem` decor, minions, blue villagers, `blue_village_level_changed`, `population_changed(BLUE, ...)` |
| `scenes/combat/gun/gun_overlay.gd`, `gun_cursor.gd` | The player's reload bar + aim-assist marker; the crosshair mouse cursor (off when headless) |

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
├── Boot / Events / Loc / GameState / TimeManager / SaveManager / DisplaySettings / Progress / Arcade / Medals / Audio
│   / Controls / Legacy / Platform / Playtest   (autoloads)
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
    │       ├── Shop (Door), RedHouse (= Town Hall), BlueHouse, TownSign   (solid footprints, HD sprite + GroundShadow + NightGlow)
    │       ├── RedHouseDoor, BlueHouseDoor                 (Door areas at the house doors)
    │       ├── Player
    │       │   ├── BodyAnimator (shadow, waddle), Sprite2D + CharacterLook, Lantern (NightLight)
    │       │   ├── WeaponPivot/WeaponSprite (+ MuzzleFlash), WeaponPivot/MuzzleLight, AttackFx
    │       │   ├── GunOverlay (reload bar, aim-assist marker), GunCursor (crosshair)
    │       │   ├── (MayhemBuff_<id>)  power-up looks, added at runtime
    │       │   └── Camera2D  ShakeCamera, zoom GameConfig.CAMERA_ZOOM, limits = current area
    │       ├── LampPost1..6         NightLight on a post (lights come on at dusk)
    │       ├── Neighbor             Sprite2D + CharacterLook; (BossBrain + BossRig on blood-moon nights)
    │       ├── Tree1..Tree8         WoodTree (saveable as tree_<name>)
    │       ├── VillageSite1..8      BuildSite, lot_kind village (7: Town Hall Lv 2, 8: Lv 3). Key in GameState.village = node name
    │       ├── DefenseSite1..4      BuildSite, lot_kind defense (3: Lv 2, 4: Lv 4)
    │       │   └── (BuildingScene)  BuildingData.scene_path: a defense or the Target Range
    │       ├── TownHallBoard        E opens the town menu
    │       ├── RedVillage           your villagers (spawned at runtime from GameState)
    │       ├── BlueCamp             Hut1..7 (one per minion), Lv2Banner, Lv2Campfire, Lv3Tower, Lv4Fence, Lv5Totem, blue villagers
    │       ├── (Helper nodes)       spawned at runtime by BuildSites, BlueCamp and the boss
    │       ├── (GunWorldFx)         created by the player: explosions + shell casings
    │       ├── (Bullets, Raiders, crates, the loot goblin)   spawned by guns, Main/Waves, Main/Fun
    │       ├── (KO ragdolls, power-ups, shockwaves)   spawned by Mayhem
    │       ├── ShopInterior       (Interior at x 2400) counter, Shopkeeper (CharacterLook), ExitDoor
    │       ├── RedHouseInterior   (x 3800) Bed, table, ExitDoor
    │       └── BlueHouseInterior  (x 5200) Chest, bed, table, ExitDoor
    │   └── Markers           ShopOutside, RedHouseOutside, BlueHouseOutside (where exits drop you)
    ├── NightTint             CanvasModulate (world only, UI unaffected): WorldMood.tint()
    ├── ScreenFx              CanvasLayer 2, vignette + WorldEnvironment "Grading" (glow, saturation, contrast)
    ├── HUD                   CanvasLayer 3 (process_mode ALWAYS: pause/game over); pause popups on layer 7
    ├── Mayhem                Node2D (MayhemDirector); its UI on CanvasLayer 7 ("MayhemUI")
    ├── Waves                 Node2D (WaveDirector, scenes/waves/wave_director.tscn): night raid waves
    ├── Fun                   Node2D (fun_director.gd, scenes/fun/fun_director.tscn): supply drops, loot goblin, range record (saveable "fun")
    ├── ArcadeOverlay         CanvasLayer 4 (process_mode ALWAYS): score, XP bar, pops, callouts, perk cards
    ├── MetaOverlay           CanvasLayer 6 (process_mode ALWAYS): medal toasts, results screen
    ├── ShopMenu              CanvasLayer 5 (GameMenu, process_mode ALWAYS, pauses the tree; UI built in code)
    ├── BuildMenu             CanvasLayer 5 (GameMenu, pauses the tree; UI built in code)
    ├── TownMenu              CanvasLayer 5 (GameMenu, pauses the tree; UI built in code)
    ├── Run                   Node (run_director.gd, scenes/run/run_director.tscn): strikes, Final Night, victory; RunBadge on CanvasLayer 3
    ├── Players               Node (local_players.gd): player 2 (Buddy or NeighborPilot), SplitScreen (layer 1), P2Hud (layer 3), P2Banner (layer 19)
    ├── Tutorial              Node (tutorial.gd): guided first day/night + hints; bubble/pointer on CanvasLayer 6
    ├── Demo                  Node (DemoGate): demo ending (DemoEndScreen, layer 8) + playtest session hooks
    └── DoorFade              CanvasLayer 20, black ColorRect for door transitions
```
Interiors are rooms in the same world, far right of the map (decision 0007): the
overworld keeps simulating while you are inside. Arrows and bullets are added next to
their shooter in YSort; raiders run in from x 1975 (just past the east edge).

Flow: `title_screen.tscn` (main scene in project settings) -> Play / Continue / New Game -> `main.tscn`.
Game over -> results screen -> PLAY AGAIN (reload the last save) / NEW GAME / TITLE.
v0.9: NEW GAME (and PLAY without a save) opens the NEW RUN panel first (grudge, unlocks, solo / co-op /
versus): `GameState.prepare_run()` + `session_mode`, consumed by the next `reset()`. A won run shows the
VICTORY results (KEEP GOING = endless, NEW RUN, TITLE).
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
| `weapon_purchased(id)` | GameState; supply crate (free gun) | HUD, ShopMenu, Medals, Audio |
| `wood_changed(amount)` | GameState | HUD, BuildMenu |
| `open_build_menu_requested(site_id)` | BuildSite (E on any unlocked lot: empty = build cards, built = upgrade panel) | BuildMenu, DefenseBase (range ring while its menu is open) |
| `building_built(site_id, building_id)` | GameState.build() | BuildSite (show building, spawn helper), RedVillage, TownMenu, Progress, Medals, DefenseRangePreview, Audio |
| `helper_hired(team, job)` | BuildSite, BlueCamp, BossBrain (summons) | HUD (helper counts), Medals |
| `weapon_equipped(id)` | GameState | Player (sprite), HUD, ShopMenu |
| `travel_requested(destination, interior)` | Door | Main (fade + `player.enter_area`) |
| `area_changed(interior)` | Player | Main (indoor tint), HUD (room name), Atmosphere (sky hidden indoors). `interior` null = outside |
| `game_over(reason)` | Main | HUD, MetaOverlay, Mayhem, Arcade (results), Medals, Audio |
| `game_saved` / `game_loaded` | SaveManager | Arcade (writes records) |
| `progress_made(kind, amount)` | CropSpot, GameState (sell, wood), Player (dodge), Neighbor/Helper (KOs, `boss_ko`); v0.7: Raider (`raider_ko`), WaveDirector (`wave_cleared`, `all_waves_cleared`), Main/Fun (`crate`, `goblin`, `range_score`, `range_oops`), Progress (`gun_ko`) | Progress (goals), Arcade (score/XP), Medals, PerkEffects |
| `player_hit_landed(target, damage, crit)` | Combat (`_apply_hit`, only when `Combat.is_player(attacker)`: villagers, guards and turrets don't count) | Progress (combo, crit/raid/gun goals), Arcade, Medals, PerkEffects, Audio |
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
| `enemy_knocked_out(enemy, world_position, kind)` | Neighbor, Helper, Raider, loot goblin. kind `neighbor` / `minion` / `boss` / `raider` / `goblin` | Arcade, Medals, Mayhem (ragdoll, drops), MetaOverlay, PerkEffects, Progress (gun KOs), HUD WaveBadge (raiders left), Audio |
| `coin_burst(world_position, amount)` | Neighbor, Helper, House (raid), LootChest, CropSpot (golden), PerkEffects; v0.7: Raider, WaveDirector, RedVillage (tax), Main/Fun (crates), loot goblin, Target Range. Visual only | Mayhem (coin flights), Audio |
| `powerup_collected(powerup_id)` | Mayhem | Arcade, Audio |
| `boss_spawned(boss)` | BossBrain | Mayhem (boss bar), Audio (boss music) |
| `boss_health_changed(current, maximum)` | BossBrain | Mayhem (boss bar), Audio |
| `boss_defeated` | Neighbor (boss KO) | Arcade, Medals, Mayhem, Audio |
| `mayhem_cue(kind, world_position)` | Mayhem, KoRagdoll, Powerup, BossBrain. Kinds: `ko_launch, ko_bounce, ko_poof, coin_land, powerup_drop, powerup_expire, spore_bomb, boss_hulk, boss_step, boss_swipe, slam_windup, slam, charge_windup, charge, boss_dazed, summon, enrage, boss_ko` | Audio (`MAYHEM_SOUNDS`) |
| **v0.7** | | |
| `gun_fired(weapon_id, world_position, team)` | Player (`pistol` ... `minigun`, at the muzzle), VillageGun (`pistol` / `smg` / `rifle`), SporeTurret (`turret_mg`, `turret_cannon`), PuffballMortar (`mortar`), `Raider.fire_blue_bullet` (`raider_gun`, `neighbor_gun`; team BLUE) | Audio (`GUN_SOUNDS`), Progress (gun goals), Medals (defense KOs), loot goblin (dodges), Target Range (shot count) |
| `bullet_impact(world_position, surface)` | Bullet, DefenseShot. Surfaces `flesh`, `wood`, `ground`, `shield` | Audio, Raider (counts blocks near its shield) |
| `explosion(world_position, radius, team)` | Bullet (rockets), `DefenseBase.explode()` (mortar, turret cannon), Raider (bomber), dropped bomb | GunWorldFx (draws every one), Audio (3 sizes + debris) |
| `ammo_changed(weapon_id, in_magazine, magazine_size, reloading)` | Player (non-guns: `(id, 0, 0, false)`) | HUD WeaponCard, Audio (low-ammo ticks, empty ping) |
| `reload_started(weapon_id, seconds)` / `reload_finished(weapon_id)` | Player | HUD WeaponCard (reload bar), Audio |
| `village_level_changed(level, upgraded)` | GameState: `upgrade_village()` (true), `emit_all()` on new game / load (false = state sync, don't celebrate) | House (Town Hall art), BuildSite (lots unlock), RedVillage, HUD (chip), ShopMenu, BuildMenu, TownMenu, WaveDirector, Progress, Medals, Audio |
| `building_upgraded(site_id, level)` | GameState.upgrade_building() | BuildSite (art, helpers, `set_level`), RedVillage (cheer), Progress, Medals, Audio |
| `building_health_changed(site_id, current, maximum)` | BuildSite | HUD ("under attack!"), BuildMenu, DefenseBase (barricade thorns, art), Audio |
| `building_wrecked(site_id)` / `building_repaired(site_id)` | BuildSite (wrecked at 0 HP / repaired at dawn) | HUD (alert), RedVillage, DefenseBase, Audio |
| `population_changed(team, count, capacity)` | RedVillage (RED), BlueCamp (BLUE) | HUD (population chip), TownMenu |
| `difficulty_changed(difficulty)` (v0.8) | `GameState.set_difficulty()` | SettingsPanel (difficulty row) |
| `player_swing_started(world_position, direction, reach)` (v0.8) | Player `_melee_attack()`, before the hit is checked | NeighborDuel (dodge a swing) |
| `neighbor_tactic(kind, world_position)` (v0.8) | NeighborDuel, SporeBomb. Kinds `dodge, combo, lunge_windup, lunge, strafe, bomb_throw, bomb_blast, rage` | Tests (effects and sounds go through `sfx_cue` `neighbor_*`) |
| `villager_jobs_changed(farmers, woodcutters)` (v0.8) | GameState (`set_villager_job_count()`, `fit_villager_jobs()`, `emit_all()`) | RedVillage (hands out the jobs), TownMenu (DAY JOBS rows) |
| `blue_village_level_changed(level)` | BlueCamp (on load and when it grows) | WaveDirector (wave size), TownMenu, Audio |
| `open_town_menu_requested` | TownHallBoard | TownMenu |
| `wave_started(wave, total, enemy_count)` / `wave_cleared(wave, total)` / `all_waves_cleared(night, bonus)` | WaveDirector | HUD WaveBadge, RedVillage (cheer), Progress, Medals, Audio (siege music, horn, fanfare) |
| `fun_event_started(kind, world_position)` / `fun_event_ended(kind, success)` | Main/Fun, supply crate, loot goblin, Target Range. Kinds `supply_drop`, `loot_goblin`, `target_range` | Audio, Medals (goblin escapes) |
| `menu_visibility_changed(menu_open)` | GameMenu (shop, build, town menus), HUD (pause) | Player (no firing while open), DefenseBase / DefenseRangePreview (rings), Audio (music low-pass) |
| `sfx_cue(kind, world_position)` | Every v0.7 stream. Kinds: G1 `dry_fire, shell_drop, minigun_spin, weapon_swap`; G2 `raider_warcry, bomber_fuse, raider_spawn, wave_horn`; V1 `villager_chatter, villager_cheer, hammer, tax_collected, village_upgrade`; V2 `mortar_whistle, turret_build, barricade_hit, tesla_zap`; F1 `plane_flyby, crate_land, crate_open, goblin_laugh, goblin_coin, target_pop, target_hit, range_start, range_end`; U1 `ui_open, ui_close, ui_tab, ui_buy, ui_deny, ui_upgrade` | Audio (`CUE_SOUNDS`; an unknown kind prints once and stays silent) |
| **v0.9** | | |
| `session_mode_changed(mode)` | GameState (`&"solo"`, `&"coop"`, `&"versus"`) | Main/Players, Playtest |
| `local_player_joined(player, device)` / `local_player_left(player)` | Controls (join / leave, pad unplugged) | Main/Players, Playtest |
| `input_device_changed(player, is_pad)` | Controls (the player's last input switched between pad and keyboard/mouse) | ButtonGlyph, PromptBar, HUD, WeaponCard, HowToPlay, TitleScreen, Tutorial (hint text) |
| `controls_changed` | Controls (a key was rebound / reset) | ButtonGlyph, PromptBar, SettingsPanel, TitleScreen, WeaponCard |
| `run_changed` / `run_strike(strikes, night)` / `run_endless_started` | GameState (run state) | RunBadge |
| `run_won(how)` | Main/Run (after the victory delay; the tree is paused) | MetaOverlay (VICTORY results) |
| `legacy_changed(points)` | Legacy | TitleScreen, LegacyScreen |
| `local_player_downed(player)` / `local_player_respawned(player)` | Buddy | tests |
| `p2_health_changed(current, maximum)` | Buddy | P2Hud |
| `versus_score_changed(p1, p2)` | Main/Players | P2Hud |
| `split_screen_changed(on)` | Main/Players | tests |
| `tutorial_step_changed(step, index, total)` / `tutorial_finished(skipped)` / `first_hint_shown(id)` | Main/Tutorial | HUD (hides the controls hint during the tutorial), tests |
| `hud_reveal_started` / `hud_reveal_requested(part)` / `hud_part_revealed(part)` | Main/Tutorial / HudReveal | HudReveal |
| `banner_requested(title, subtitle, color)` | anyone with a big banner | HUD (one banner queue; the HUD's own day/night banners use it too) |
| `onboarding_setting_changed(enabled)` | SettingsPanel | Main/Tutorial |
| `demo_ended(nights)` | DemoGate | Playtest |
| `language_changed(code)` | `Loc.set_language()` | (Labels and Buttons re-translate themselves; hand-drawn text calls `tr()` every draw) |
| **v0.10** | | |
| `nav_changed` | whoever adds / removes something solid (ArmsField walls, the pond, blue huts) | Nav (rebuild) |
| `crop_trampled(pos, team)` / `crop_stolen(pos, team, amount)` | CropSpot (`trample()`, `steal_bloom()`) | Raid, Audio |
| `can_water_changed(water, capacity)` / `seed_selected(kind)` / `sprinkler_watered(site_id, count)` | GameState, FarmWorks, Sprinkler | FarmHud, Audio |
| `fish_caught(kind, coins, big, pos)` / `fishing_changed(phase)` / `forage_picked(kind, pos, by)` / `forage_rolled(count)` | DayActivities (pond, forage spots) | fishing bar, Medals, Audio |
| `furniture_bought(id)` / `home_changed` | GameState (HOME) | the red house room, its menus |
| `build_mode_changed(active)` / `arms_piece_placed(kind, pos)` / `arms_piece_removed(kind, pos)` / `trap_sprung(kind, pos)` | ArmsBuildMode, ArmsField, traps | build bar, Audio |
| `quests_changed` / `quest_completed(text, reward)` / `town_purchase(id)` / `town_changed` | TownDirector | quest tracker, town boards, Audio |
| `rival_upgrade_bought(upgrade_id, level)` / `rival_scheme(kind, pos)` | Main/Rival (dawn purchase), NeighborSchemes (trample, door, ambush, snack) | HUD messages, Audio |
| `field_raid_warned` / `field_thief_stopped` / `field_loot_lost` / `field_loot_recovered` | Main/Raid, thief jobs | HUD messages, Audio |
| `blue_building_health_changed` / `blue_building_wrecked` / `blue_building_rebuilt` | BlueBuilding (his huts, the sentry) | Main/Raid, Audio |
| `items_changed(id, count)` (v0.12) | GameState (the bag) | bag screen, craft menu, skills |
| `weather_changed(kind)` / `season_changed(season)` / `lightning_warned(pos, r)` / `lightning_struck(pos, r)` | Main/Season | season chip, fx, Audio, folk talk, ranch |
| `skill_xp_gained` / `skill_level_up(skill, level)` / `technique_chosen` / `skills_changed` | Main/Skills | skills screen, chip, Audio |
| `recipe_crafted(id, n)` / `item_used(id)` / `meal_changed(id, sec)` / `craft_station_upgraded` | Main/Craft | craft menu, meal chip, skills, Audio |
| `wild_node_mined` / `creature_beaten(kind, pos)` / `mine_floor_entered(floor, deepest)` / `relic_found` | Overworld/YSort/Wild | skills, goals, Audio |
| `gear_changed(slot)` / `gear_dropped` / `gear_picked_up` / `open_bag_requested(forge)` | Main/Gear, tinkerer board | bag screen, worn look, Audio |
| `folk_changed` / `folk_friendship_changed` / `folk_gift_given` / `folk_request_done` / `folk_story_unlocked` / `folk_letter_arrived` / `festival_started` / `festival_ended` | Main/Folk | journal, talk menu, mailbox, Audio |
| `ranch_changed` / `ranch_product_collected` / `ranch_animal_petted` / `ranch_rustler_warned` / `ranch_animal_rustled` | Overworld/YSort/Ranch | ranch menu, skills, Audio |

Note: `TimeManager.begin()` (new game / load) DOES emit `day_started` / `night_started`
for the current phase, with `TimeManager.resuming == true` while it does. Anything that
should only happen at a REAL dawn/dusk (autosave, repairs, healing, goals, banners,
stingers, records, night results for medals) checks `TimeManager.resuming` first.

## Groups
| Group | Members | Why |
|-------|---------|-----|
| `player` | Player | Find the player from anywhere |
| `enemy` | Neighbor (also as MEGA BLUE), his minions, raiders | Player attacks, arrows, bullets, blasts and defenses hit these (`Combat.try_hit*`) |
| `red_house` / `blue_house` | House (by team) | AI targets, attack rules |
| `interactable` | Door (Shop, house doors, exits), CropSpot, ForSaleSign, WoodTree, BuildSite, TownSign, TownHallBoard, Shopkeeper, Bed, Chest, InteractProxy (supply crate, Target Range). Optional: `get_interact_priority()` (lower wins), `can_repeat_interact()` (hold E) | Player's E key. Needs `interact(player)` + `get_interact_prompt()`; optional `set_highlighted(on)` |
| `saveable` | House x2, FarmPlot x6, WoodTree x8, Main/Fun (`fun`) | SaveManager. Needs `save_id`, `save_data()`, `load_data()` |
| `red_plot` / `blue_plot` | FarmPlot (by team) | Neighbor + helpers find fields (check `is_unlocked()`); tests |
| `tree` | WoodTree | Woodcutters find trees |
| `build_site` | BuildSite | Helper name index |
| `red_helper` | your Helpers; at night also Armory militia (villagers) | Minions, raiders and the neighbor can target them; HUD count |
| `minion` | the neighbor's Helpers (also in `enemy`) | HUD count; guards and you hit them |
| `blue_camp` | BlueCamp | tests |
| `any_time_target` (`Combat.ANY_TIME_GROUP`) | loot goblin, landed supply crates, Target Range pop-ups while up | Your side can hit them by DAY too (`can_hit_now()`); RED bullets fly through other enemies by day |
| `red_building` | BuildSite with a building that isn't wrecked (defenses included) | Raiders' targets; `Combat.try_hit_red()` can hurt it |
| `red_defense` | nobody yet (in `Combat.RED_GROUPS` for a separately hittable defense part) | Raiders and Medals look for it; defenses are hit through their lot (`red_building`) |
| `raider` | Raider (also in `enemy`) | Raiders keep apart from each other (`_separation()`), tests |
| `raider_shield` | a shield raider's StaticBody2D shield (enemy layer, no `take_damage`) | Bullets stop at it ("BLOCKED!") |
| `villager`, `red_villager` / `blue_villager` | Villager | RedVillage / BlueCamp, tests. Never `enemy` |
| `red_village` | RedVillage | Find the village from anywhere |
| `town_hall_board` | TownHallBoard | Prop scatter keeps props off it, tests |
| `gun_world_fx` | GunWorldFx | `GunWorldFx.ensure()` finds the one per world |
| `fun_director`, `supply_crate`, `loot_goblin`, `range_target` | Main/Fun, crates, the goblin, range pop-ups | Find them from tests and the director |
| `mayhem` | MayhemDirector | Find the director from anywhere (`spore_blast()`, `drop()`) |
| `screen_flash` | MayhemDirector | `Fx.flash()` |
| `powerup` | Power-up pickups | tests |
| `terrain` | Terrain | GrassField (mask), tests |
| `meta_overlay`, `results_screen_host` | MetaOverlay | HUD hides its old game-over panel when a results host exists |
| `shake_camera` | the player's Camera2D | `Fx.shake()` |
| `local_players` | Main/Players | Find player 2's owner from anywhere |
| `buddy` | Buddy (co-op player 2) | Find player 2's character, tests |
| `tutorial` | Main/Tutorial | HUD, HudReveal, tests |
| `water_source` | the well (v0.10) | where the can refills |
| `nav_breakable` | ArmsField walls (v0.10) | Nav: passable at a high cost |
| `arms_field`, `arms_piece`, `arms_wall`, `arms_trap`, `guard_snail`, `arms_quiver` | build-mode pieces, the snail, the quiver (v0.10) | build mode, tests; walls, traps and the snail are also `red_defense` |
| `blue_building` | his working huts and the sentry (v0.10) | `Combat.can_hit()`, goals |
| `home_room` | the red house's Home node (v0.10) | menus, tests |
| `rival_director` | Main/Rival (v0.10) | tests, shots |

Prop scatter also reads `red_plot`, `blue_plot`, `red_house`, `blue_house`, `tree`,
`build_site`, `interactable` and `blue_camp` to skip props that would land on them.

## Physics layers
| # | Name | On it | Notes |
|---|------|-------|-------|
| 1 | world | (nothing yet) | For future walls/fences |
| 2 | player | Player, your Helpers | Mask: world + buildings |
| 3 | enemy | Neighbor, his minions, raiders (mask 0 while running in from outside `WALK_AREA`), a shield raider's shield body, the loot goblin, landed supply crates, Target Range pop-ups while up | Mask: world + buildings. Melee query, arrows, RED bullets and `DefenseShot` mask this |
| 4 | buildings | House footprints, Shop/Footprint, TownSign/Post, furniture, tree trunks, built lots (huts, homes, defenses; a wrecked barricade drops to 0 = walk through the rubble), BlueCamp huts + Lv3Tower/Lv4Fence, solid props (boulders, logs; only outside `WALK_AREA`), shop barrel + seed sacks | Solid. Melee, arrows and bullets of both teams mask this (arrows and bullets stop here) |
| 5 | interactables | Doors, CropSpots, ForSaleSigns, trees, build lots, TownSign, TownHallBoard, InteractProxy (crate, range), Shopkeeper, Bed, Chest | Player InteractArea masks this |

v0.7 exceptions: villagers are on layer 0 by day and asleep (never targets); Armory
militia switch to layer 2 at night (blue villagers never fight). The Target Range moves
its lot's footprint to layer 1 (world): it still blocks walking, but shots fly over the counter.

### Bullets (v0.7)
- A `Bullet` is a Node2D, not a physics body. Each physics frame it ray-casts from its last
  position to the new one at **feet level** (the line melee and arrows use) and is drawn
  `BULLET_DRAW_HEIGHT` (26 px) higher, so fast bullets can't skip thin bodies.
- **RED** (your side: player, villagers): mask `Combat.ATTACK_MASK` (enemy + buildings).
  Hits go through `Combat.try_hit_feel()` (night only; by day they pass through enemies and
  only hit any-time targets) and stop at buildings. **BLUE** (raiders, the neighbor): mask
  `Combat.ENEMY_ATTACK_MASK` (player/helpers + buildings), hits through `Combat.try_hit_red()`,
  and they fly through blue buildings.
- "Fat" lanes: when the centre line misses, two side rays `GUN_BULLET_RADIUS` (10 px; BLUE
  `GUN_ENEMY_BULLET_RADIUS` 5 px) either side still catch a character, never a building.
- `pierce` passes through that many characters (rifle); `explosion_radius > 0` blows up on
  impact (`Combat.blast_all()` + `Events.explosion`).
- The shooter may be freed while its bullets fly (`_source()` returns null then): raiders use
  `vanish()` and stay alive 1.6 s more for that reason.
- Only the player's own shots shake / hit-stop (`_hit_feel()`); muzzle flash, recoil, kick
  and ammo live in `player.gd`.
- Defenses don't use `Bullet`: `DefenseShot` rays on the enemy layer only (it never stops at
  your own buildings) and hits through `Combat.try_hit_defense()`. Mortar shells don't
  collide at all: they land and `DefenseBase.explode()`.

Building collision is only the **footprint** (base) of each building, so you
bump into walls but can walk behind a cap. The neighbor steers upward for
0.6 s when blocked (`Neighbor.DETOUR_SEC`): a cheap way around, no pathfinding.

## Input actions
`move_left/right/up/down` (WASD + arrows), `interact` (E), `attack` (Space, J, left mouse), `switch_weapon` (Q),
`dodge` (Shift, K), `pause` (Esc), `quick_save` (F5), `toggle_fullscreen` (F11), `toggle_mute` (M),
`debug_skip_phase` (F9, debug builds only). v0.7: `reload` (R), `weapon_1`..`weapon_6` (1-6,
the guns in `WeaponCatalog.SLOTS`), `open_town` (T).
v0.9: `weapon_prev` (pad LB), `ui_tab_prev` / `ui_tab_next` (Q / E, pad LB / RB), and every player-1 action
again as `p2_<action>` for player 2 (no events until a pad joins). Gamepad events are added to the actions at
runtime by `Controls` (`PAD_LAYOUT`), never in project.godot; pads reach `ui_*` directions only through
`Controls._tick_nav` (key-like repeat). Rebound keys are kept in settings.cfg `[controls]`.
v0.10: `build_mode` (B, pad L3) and `cycle_seed` (G, pad R3); both rebindable, with prompt tokens.
F8 = playtest feedback box (playtest builds only).
Guns aim at the mouse while it moved in the last `GUN_MOUSE_AIM_SEC`, else along the walk
direction (+ aim assist). The shop reads Q/E for its tabs while it is open.
Perk cards read keys directly (no actions): 1-4 or the mouse pick a card; arrows / A-D +
Enter / Space / E work once you used the keyboard to highlight one.

## Canvas layers
| Layer | What |
|-------|------|
| -1 | Sky (Atmosphere's SkyLayer) |
| 0 | The world (tinted by NightTint) |
| 1 | Player 2's half of the split screen (SplitScreen, v0.9) |
| 2 | ScreenFx vignette. The grading `WorldEnvironment` touches layers up to here, never the UI |
| 3 | HUD, RunBadge, P2Hud; v0.10: FarmHud (water gauge, seed chip), quest tracker, build-mode bar, fishing bar (each made by its slot scene) |
| 4 | ArcadeOverlay (score, XP bar, pops, callouts, perk cards) |
| 5 | ShopMenu, BuildMenu, TownMenu (all `GameMenu`s); v0.10: town boards, furniture catalog, flower chest |
| 6 | MetaOverlay (medal toasts, results screen), Tutorial (bubble, pointer) |
| 7 | Pause-menu popups (medals, how to play, settings) from the HUD; MayhemUI (coin flyers, boss bar, screen flash) |
| 8 | DemoEndScreen (demo builds) |
| 19 | P2Banner (join messages) |
| 20 | DoorFade |
| 30 | F8 feedback box (Playtest) |

## Global files (`user://`, not in the save)
| File | Owner | What | Tests |
|------|-------|------|-------|
| `savegame.json` | SaveManager | The run (see SAVE_SYSTEM.md) | Shared: run checks alone |
| `medals.json` | Medals | `{"version", "unlocked": {id: unix time}, "stats": {...}}` | `Medals.persist = false` |
| `arcade_records.json` | Arcade | `{"high_score", "best_level", "best_day"}`; the title reads it | `Arcade.persist` is off in scripted (`-s`) runs |
| `settings.cfg` | Audio, GameState (v0.8), Loc, Controls, Onboarding, DisplaySettings (v0.9) | `[audio] muted, master_volume, music_volume, sfx_volume`; `[gameplay] difficulty` (0-3, `GameConfig.Difficulty`); v0.9: `[general] language`, `[controls]` keys_<action>, aim_assist, vibration, `[tutorial]` + `[hints]` (onboarding) | `Audio.settings_path` can point elsewhere; scripted runs never read or write the difficulty or the language |
| `legacy.json` | Legacy (v0.9) | `{"points", "unlocked", "grudge_unlocked", record...}` | `Legacy.persist` is off in scripted runs |
| `playtest/run_<stamp>.json` | Playtest (v0.9) | One log per session (debug / playtest builds) | Off in scripted runs |
| `migrated.cfg` | Boot (v0.9) | Remembers that the old "Mushroom Wars" files were copied once | - |

All runs of the project share these (fixed folder `custom_user_dir_name = "ShroomFeud"`), including parallel
test runs in other worktrees.

## Tests
- `tools/run_checks.sh`: boots the real game (fails on any SCRIPT ERROR), then runs
  `tests/smoke_test.gd`.
- The smoke test ends by running every `tests/sections/*.gd` in name order. A section is
  a `RefCounted` with `func run(t) -> void` (`t` = the runner: `t.check()`, `t.new_game()`,
  `t.wait_frames()`, `t.wait_sec()`, `t.root`...). Sections: `00_core_modifiers`,
  `10_characters`, `20_buildings`, `30_farm`, `40_world`, `50_arcade`, `60_meta`,
  `70_mayhem`, `80_audio`. Same rules as the smoke test: no autoload class names,
  get autoloads with `t.root.get_node("Name")`.
  v0.7 sections: `01_v07_core` (groundwork contracts), `12_guns`, `22_village`,
  `24_defenses`, `62_ui`, `72_waves`, `75_fun`, `82_audio_v07`.
  v0.8 sections: `14_neighbor_duel`, `23_villager_jobs`.
  v0.9 sections: `02_v09_core` (groundwork contracts), `03_loc`, `05_id`, `30_run`, `40_vs`,
  `64_onboarding`, `66_pad`, `90_ship`.
  v0.10 sections: `02_v10_core` (groundwork contracts), `04_save`, `11_path`, `25_arms`, `31_farm_v10`,
  `15_rival`, `34_day`, `36_home`, `45_town`, `73_raid`.
  The difficulty is NORMAL in scripted runs, and the neighbor's dodge chance is 0 while
  `Arcade.paused` unless `GameState.neighbor_dodge_chance_override >= 0`.
- `SMOKE_ONLY=<part of a file name>` (env var) runs only the matching sections, e.g.
  `SMOKE_ONLY=72_waves`. The whole suite has a 420 s timeout.
- `t.new_game()` gives a pinned run: no random crits / golden flowers, `Progress` and
  `Arcade` paused (no score, no perk cards, no random power-up drops). Because `Arcade.paused`
  is on, raid waves and the day's fun events are OFF unless a test turns them on
  (`Main/Waves.enabled_override = 1`, `Main/Fun` overrides such as `drop_count_override`).
  Villagers don't take day jobs either (`RedVillage.jobs_enabled_override = 1` turns them on).
- Game time runs at headless speed: wait with `t.wait_sec()` for anything physics-driven
  (bullets move per physics frame), not `t.wait_frames()`. Menus pause the tree: inside a
  menu wait with `wait_frames()` / `wait_sec()` (SceneTree timers), not node timers.
- Screenshots: `tests/screenshot_tour.gd` (whole game) and `tests/shots/<stream>.gd`
  (one per v0.6 - v0.9 stream; run with xvfb, see the header of each file; under xvfb the
  game runs at a few fps, so the v0.7 scripts wait in game time).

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
- `Fx.float_text()` sets `global_position` BEFORE `scale` (Godot 4.5+ places the scaled
  transform's origin); do the same in any world label you scale.
- v0.7 guns: the muzzle light and one PointLight2D per explosion (0.5 s) are the only new
  lights; defenses glow with unshaded/additive sprites + `NightGlow`, no lights. Casings are
  pooled sprites, particles are CPU, few and short.
- Hit feel by attacker: only `Combat.is_player(attacker)` hits shake, hit-stop and emit
  `player_hit_landed`; automatic guns shake less and never hit-stop (`GUN_HIT_STOP_SEC` is
  for semi-autos only).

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
- v0.7: defense ranges are **ground distances** (y counts 1/`DEFENSE_GROUND_SQUASH` = 1/0.6, the
  range ring is an ellipse that flat; `DefenseBase.ground_dist()`). Raiders spawn at
  `RAIDER_SPAWN_X` 1975 (east of the world) and enter `WALK_AREA` with collisions off.
  The red side is west (village x -1440..0, Town Hall (462, 842), defense lots around it),
  the blue side east (blue house, farm, `BlueCamp` x ~1700-1850).
