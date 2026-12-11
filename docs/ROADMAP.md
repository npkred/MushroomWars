# Roadmap / to-do

Tick things off and move them to `CHANGELOG.md` when done.

## v0.1.0: core loop (DONE)
- [x] Overworld from the sketch: shop, farm, both houses, town sign
- [x] Farming with the 5-stage growth animation
- [x] Shop: sell flowers, 7 upgrades in 3 tabs
- [x] Day/night cycle with tint
- [x] Neighbor AI: march, attack house, chase player, defend own house, retreat
- [x] Raid the blue house, game over when yours falls
- [x] Save/load (autosave at dawn), title screen, pause
- [x] Smoke test + screenshot tour + check script

## v0.2: feel and feedback
- [ ] Sound effects and music (Audio autoload)
- [ ] Walk/attack animations
- [ ] Damage numbers, screen shake on big hits
- [ ] Damaged house sprites
- [ ] Night sky art, lantern light around the player (PointLight2D)
- [ ] Coin/flower icons in the HUD

## v0.3: more to do
- [ ] More farm plots (upgrade), and maybe different flower types
- [ ] Neighbor tramples your flowers at night (`GameConfig` toggle)
- [ ] Defensive items: fences, traps, a guard snail?
- [ ] Neighbor learns: buys his own upgrades with "his" coins
- [ ] A win condition (survive N nights / neighbor moves out)

## Later
- [ ] TOWN area behind the sign: more shops, quests
- [ ] Settings menu (volume, key rebinding, fullscreen)
- [ ] Gamepad support (add joypad events to the input map)
- [ ] Multiple save slots
- [ ] 2-player mode (one plays blue)?

## Known issues
- Characters walk through buildings (no collision on layer 1 yet).
- The neighbor walks in a straight line (no pathfinding; fine on one screen).
- Leaving mid-night and loading puts everyone back at spawn.
