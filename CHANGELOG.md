# Changelog

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/),
versions follow `application/config/version` in `project.godot`.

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
