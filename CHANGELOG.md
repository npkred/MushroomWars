# Changelog

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/),
versions follow `application/config/version` in `project.godot`.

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
