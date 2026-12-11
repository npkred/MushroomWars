# Changelog

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/),
versions follow `application/config/version` in `project.godot`.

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
