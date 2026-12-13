# Changelog

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/),
versions follow `application/config/version` in `project.godot`.

## [0.6.0] - 2026-12-13
"Hyper-detailed, troll-faced, Miniclip-addictive." Built by 8 parallel streams (notes in `docs/swarm/`, decision 0013).
### Added
- **Pre-rendered 3D characters** (`tools/render_characters.py`): the player, the neighbor, your helpers, his minions and the shopkeeper are ray-marched, lit and textured mushrooms with idle, walk, wind-up, strike, hurt, KO and roll frames (2x art, shown at 0.5). Every one has a rage-comic "troll" face that changes with what it does: smug, rage, pain, KO. The faces are original drawings in the rage-comic style, not the copyrighted Trollface image. A new `CharacterLook` component picks frame + face by watching the character, so the character scripts didn't change.
- **Pre-rendered buildings and decor** (`tools/render_buildings.py`): both houses with cracked, wrecked and ruin looks that follow their HP, shop, town sign, 3 tree kinds + stump, huts, market stall, build lot, lamp posts, FOR SALE sign. Soft ground shadows under everything and glowing windows at night (`BuildingArt`, `GroundShadow`, `NightGlow`). 655 decor props (rocks, bushes, ferns, fences, logs, wild and glowing mushrooms, flower patches, barrels, crates) placed off roads, plots, doors and walk lanes; foliage sways.
- **Farm, items and rooms** (`tools/render_props.py`): raised soil beds with tilled rows, wet soil that darkens with the water meter and dries out again, plants for every stage in 3 variants (red, blue, golden), HD sword/bow/arrow/icons and tools, furniture, chest, and all three interiors redrawn. Rooms now follow the time of day: darker at night, a night view in the window, a sunbeam by day, an animated fire, glowing lanterns.
- **Realistic ground and sky** (`tools/render_terrain.py`): tileable grass, a dirt road with wheel ruts, a cobbled village street and packed soil under plots, lots and doors, blended by a splat mask in one shader (`terrain.gdshader`, decision 0014). New sky: lit cumulus, cirrus, god rays at dusk and dawn, mountains, forested hills, a tree line, stars, the milky way and a detailed moon. About 10,000 grass tufts with little flowers. Colour grading + glow per time of day (day, dusk/dawn, night, blood moon) and warm light rays at dusk (`WorldMood`, `ScreenFx`).
- **Arcade layer** (new `Arcade` autoload): score for everything you do, a x1..x8 multiplier you have to keep hot, XP and levels, and a **LEVEL UP!** screen where you pick 1 of 3 perk cards (mouse or 1-4). 37 perks in 4 rarities (common, rare, epic, legendary), 20 with special effects (Kaboom Spores, Zap Cap, Vampire Cap, Sprinkler Hat, Rage Quit...). Big comic callouts ("SPLAT!", "OWNED!", "U MAD?", "PROBLEM?"), floating score pops, an XP bar and a global high score.
- **Medals** (new `Medals` autoload): 40 medals in bronze, silver, gold and platinum (8 secret), "MEDAL GET!" toasts and a medals screen with progress bars. Badge art from `tools/make_medal_art.py`.
- **New menus**: Miniclip-style title screen (bouncing logo, big PLAY / CONTINUE, MEDALS, HOW TO PLAY, a records plaque, the two HD rivals and the HD houses on the in-game sky and terrain, menu music), a how-to-play page, a restyled pause menu (stats, tips, medals) and a **results screen** at game over (score tally, high score, medals this run, "SO CLOSE!" medals, PLAY AGAIN / NEW GAME / TITLE).
- **Mayhem**: knocked-out enemies fly off spinning and bounce, coins fly from the world into your coin counter, slow-mo + white flash on big KOs. **Power-ups** drop at night and fly to you: Rage Shroom (frenzy), Spore Bomb (blast), Speedy Spores, Heal Cap.
- **MEGA BLUE**: on blood-moon nights the neighbor hulks out into a boss with a health bar, a telegraphed ground slam (dodge-roll through the shockwave), a charge (he gets dazed if he rams a building), minion summons and an enrage phase.
- **Audio**: punchier sound effects for everything (71 files), four music loops (day, night, boss, menu), a mixer (buses, limiter, ducking, voice stealing) and a volume API (`Audio.set_volume()`, saved in `user://settings.cfg`). Sounds for every new event, the Mayhem cues (`Events.mayhem_cue` -> `MAYHEM_SOUNDS` in `audio.gd`) and a rising tally per row on the results screen.
- `Arcade.modify(base, stat)`: every derived stat in `GameState` now goes through perks and timed buffs.
- New `Events` signals: `score_changed`, `score_popped`, `xp_changed`, `level_up`, `perk_choice_requested`, `perk_chosen`, `stats_changed`, `callout`, `buff_changed`, `game_results_ready`, `medal_unlocked`, `enemy_knocked_out`, `coin_burst`, `powerup_collected`, `boss_spawned`, `boss_health_changed`, `boss_defeated`, `mayhem_cue`.
- `Fx.node_timer()`, `Fx.slow_mo()`, `Fx.flash()`, `Fx.ground_ring()`, new burst kinds; `Combat.blast()` and `Combat.can_hit()`.
- Tests are split into sections (`tests/sections/*.gd`, run by the smoke test; 488 checks) and per-stream screenshot scripts (`tests/shots/*.gd`).
### Changed
- Save format v6 (`arcade`: score, XP, level, perks); older saves migrate. Medals, the high score and audio volumes live in global files, not in the save.
- The overworld no longer draws the sketch background: `Overworld/Terrain` replaces `Background` / `BackgroundWest`. The title screen uses the same sky and terrain.
- Weapon and tool pivots moved down to hand height so they don't cover the new faces.
- Player tools, helper tools, arrows and the FOR SALE sign use the HD art.
- Boss HP, move damage and reward are GameState derived stats (`get_boss_max_hp()`, `get_boss_move_damage()`, `get_boss_reward()`).
- The world tint comes from `WorldMood.tint()` (`GameConfig.GRADE_*`); the old `DAY_TINT` / `NIGHT_TINT` / `DUSK_TINT` / `BLOOD_MOON_TINT` are gone.
- Props also skip anything that isn't open grass (`Terrain.is_open_grass()`).
- Hit-stop and slow-mo share one time-scale owner, so time can't get stuck slowed. `Fx.afterimage()` keeps sprite-sheet frames.
- Neighbor KOs sound through `enemy_knocked_out` (no more double KO sound).
- Esc doesn't pause while perk cards are up; the old game-over panel stays hidden when the results screen is there.
- On a blood-moon nightfall the boss bar and the "MEGA BLUE!" callout wait for the night banner (`GameConfig.BOSS_INTRO_UI_DELAY_SEC`), so the intro no longer piles up.
- README screenshots are JPEGs (13 MB instead of 72 MB) and show v0.6.
### Fixed
- "ObjectDB instances leaked" warning at exit: respawn waits (player, neighbor, helpers) use `Fx.node_timer()` instead of `get_tree().create_timer()`, `CharacterLook` drops its frame cache when the last look leaves the tree, and `Terrain` drops its cached mask image.

## [0.5.0] - 2026-12-13
### Added
- **A living world**: animated sky shader (gradient, sun and moon crossing the sky, stars, drifting clouds, two parallax hill layers, sunset glow), ground shader (grass patches, gravel, cloud shadows), ~3400 swaying grass tufts and little flowers, swaying trees, butterflies, pollen by day and fireflies at night.
- **Lights at night**: lantern around the player, glowing house windows (warm for you, violet for him), shop light, hut lights, 6 lamp posts, glowing minion camp. Dusk tint between day and night; a vignette that deepens at night.
- **Juice**: particle bursts (hits, crits, dust, leaves, wood chips, petals, water, coins, sparkles), damage numbers, screen shake, a few frames of hit-stop, hit flashes, walk waddle/bob, idle breathing, drop shadows, footstep dust, "Timber!" tree falls, KO poofs.
- **Dodge roll** (Shift / K) with invincibility frames and afterimages. "DODGED!" when you roll through a hit.
- **Enemy wind-ups**: the neighbor and his minions lean back and glow before they hit, so you can react. A crit interrupts a wind-up.
- **Crits** (15%, double damage, big knockback) and **knockback** on every hit.
- **Combo counter**: chain hits within 2.5 s; every 5 hits pays 2 coins.
- **Golden flowers**: 12% of your blooms glow gold and pay +15 coins when harvested.
- **Daily goals** (new `Progress` autoload, `data/goals/goal_catalog.gd`): 2 day goals + 1 night goal each morning, coins for each, a sweep bonus for all three.
- **Night report** at dawn: up to 3 stars (survived / house held / fought back), each pays coins; stats and best combo.
- **Blood moon** every 5th night: red sky, enemies tougher and harder-hitting, all fight rewards doubled.
- **Sound and music** (new `Audio` autoload): ~27 synthesized sound effects and a looping day and night theme (`tools/make_sounds.py`). **M** mutes (remembered in `user://settings.cfg`).
- **New HUD**: icon chips for coins/flowers/wood/helpers that roll and bump, health bars with damage trails and a low-HP throb, a day/night clock dome, goals panel, combo counter, toasts, big DAY/NIGHT/BLOOD MOON banners, prompt pill, weapon card.
- **New look for every menu**: Lilita One + Fredoka fonts, chunky buttons, shadowed panels (`game_theme.tres`).
- **Title screen**: sunset sky, firefly motes, bouncing two-colour logo, the two rivals hopping, save summary, fade into the game, music.
- Reusable components: `BodyAnimator`, `ShakeCamera`, `NightLight`; `Fx` rewritten (bursts, numbers, shake, hit-stop).
- Smoke test: golden flowers, goals + sweep bonus, crits, knockback, combo coins, dodge i-frames, night report, wake-up heal, blood moon, save v5 round-trip, no double dawn repair on load. Screenshot tour: golden flowers, blood moon, crits/combo, night report.
### Changed
- You wake up at full health every morning.
- Save format v5 (`progress`: goals + records; `golden` per crop spot); older saves migrate.
- Night tint is bluer; the backgrounds have their flat sky cut out.
- Raid, KO and chest rewards go through `GameState` (`get_raid_reward()` etc.) so the blood moon can double them.
### Fixed
- Loading a save no longer repeats the dawn (house repair, autosave): `TimeManager.resuming` is true while `begin()` re-emits the phase signal.

## [0.4.0] - 2026-12-12
### Added
- **Homestead**: the world now continues west of the shop (x -1440..0, mirrored sketch background) with room for fields, trees and a village.
- **More fields**: 4 extra fields, bought in order with the new **More Farmland** upgrade (shop Farm tab, or E on a field's FOR SALE sign).
- **Better watering**: water meter under every growing plant when you're near; an info tag (stage, growth, water) over the plant you're aiming at; a pour animation with the watering can; top up water before it runs out; **hold E** to plant/water/harvest everything in reach (E now prefers plants that need something).
- **Big Watering Can** upgrade: watering also splashes thirsty plants nearby.
- **Trees and wood**: chop trees with E (4 chops = 4 wood), they grow back the next morning. Wood shows in the HUD.
- **Village**: 6 build lots. Build menu with Woodcutter Hut, Farmhand Hut, Guard Hut (each brings a **mushroom helper**) and a Market Stall (sell flowers there; it sells leftovers at dusk).
- **Helpers**: farmhands farm your fields (paying for seeds), woodcutters chop trees, guards defend your house at night. Workers sleep in their huts at night.
- **The neighbor hires too**: at dawn he hires one blue minion per helper you have (and one every 3 days anyway, max 3). Minions farm his plot by day and raid your house at night; you and your guards can knock them out (+3 coins).
- HUD: wood and "Helpers you vs him". `Fx.float_text()` for "+4 wood" pop-ups.
- Smoke test: fields, watering feel, hold-E, splash, trees, village, every helper job, minions, village save/load. Screenshot tour: watering, village, build menu, night minions.
### Changed
- The neighbor turns on a guard that hits him.
- Interactables can be preferred with `get_interact_priority()` and repeated with `can_repeat_interact()`.
- `GameConfig.WORLD_SIZE` became `WORLD_RECT`; `WALK_AREA` covers the new land (and a bit more grass at the top).
- HUD labels shortened to fit the new counters.
- Save format v4 (wood, village); older saves migrate.

## [0.3.0] - 2026-12-11
### Added
- Weapons: **Fists** (start), **Sword** (30 coins, 20 dmg, wider reach) and **Bow** (45 coins, 12 dmg, arrows fly 560 px and stop at buildings). Data-driven (`data/weapons/*.tres`, `WeaponCatalog`).
- New "Weapons" tab in the shop (buy / equip), **Q** cycles owned weapons, HUD shows the equipped weapon and its damage.
- The weapon is drawn in the mushroom's hand, aims where you last walked, sword swing + bow recoil.
- **Interiors**: walk into the shop (shopkeeper behind the counter opens the shop menu), your house (bed: nap heals to full once per day/night) and, at night only, sneak into the neighbor's house (chest with coins once per night).
- `Door` + `Interior` scenes, fade-to-black travel, camera locked to the room, warmer light indoors.
- `tools/make_placeholder_art.py`: generates the placeholder weapon, furniture and interior art.
- Smoke test: weapons, arrows, doors, bed, chest. Screenshot tour: weapons + 3 interiors.
### Changed
- The shop is entered by its door instead of opening the menu outside (open by day only).
- Mushroom Muscles upgrade: +5 damage to every weapon.
- Melee hits use a direct physics query (no more AttackArea node); attacks run in the physics step.
- Save format v3 (owned + equipped weapons); older saves migrate automatically.

## [0.2.0] - 2026-12-11
### Added
- Watering: plants only grow while watered (one watering = 20 s of growth). Thirsty plants show a water drop; wet soil is darker.
- Farm plots split into 8 spots planted **one seed at a time**; the nearest spot is highlighted.
- The blue neighbor has his own mirrored farm with blue flowers and tends it by day (new FARM AI state).
- Steal the neighbor's blooming flowers at night.
- Camera2D following the player at 2x zoom; the game starts fullscreen, F11 toggles.
- `DisplaySettings` autoload, `toggle_fullscreen` input action.
- `docs/OPENTOONZ_PIPELINE.md` and the `art_source/` folder for new art.
- Smoke test covers collision, camera, per-spot planting, watering, neighbor farming, stealing and the v1 save migration.
### Changed
- Buildings are solid (footprint collision); the neighbor detours around them.
- Attacking is night-only for both the neighbor and his house.
- Economy: seed 1 coin per spot, 2 flowers per spot; Bigger Harvest is now +25% chance of an extra flower (max 4).
- Save format v2 (old saves migrate automatically).
- Sprite extraction tool also builds per-spot crop atlases (red + blue); whole-plot stage frames moved to `reference/farm_plot_stages/`.

## [0.1.0] - 2026-12-11
### Added
- Overworld built from the original sketch (shop, farm, red and blue houses, town sign, road).
- Red mushroom player: 8-way movement, interact, melee attack, knock-out + respawn.
- Blue mushroom neighbor AI that attacks at night, chases, defends, retreats, and scales per night.
- Farm plot with 6 visual stages (empty + 5 frames from the sketch), daylight-only growth.
- Shop menu: sell flowers, 7 upgrades across House / Farm / Mushroom tabs.
- Day/night cycle (120 s / 75 s) with dusk/dawn colour fade.
- Raids: flatten the blue house for coins; it rebuilds stronger each dawn.
- Game over when your house falls, with reload of the last autosave.
- JSON save system with versioning; autosave at dawn, F5, save & quit, on window close.
- Title screen, pause menu, HUD.
- Docs folder, project memory (`CLAUDE.md`), smoke test, screenshot tour, check script, sprite extraction tool.
