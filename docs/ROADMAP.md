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

## v0.2.0: farming and camera (DONE)
- [x] Buildings are solid (footprint collision), neighbor detours around them
- [x] Neighbor has his own (mirrored, blue) farm and tends it by day
- [x] Steal the neighbor's blooming flowers at night
- [x] 2x zoomed camera following the player, fullscreen by default (F11)
- [x] Plant one seed at a time (8 spots per plot)
- [x] Watering: plants only grow while watered
- [x] Save format v2 with migration from v1
- [x] OpenToonz art pipeline guide

## v0.3.0: weapons and interiors (DONE)
- [x] Sword (melee) and bow (arrows), bought in a new Weapons shop tab, Q to switch
- [x] Shop interior with a shopkeeper and counter
- [x] Player house interior (bed heals), neighbor house interior at night (loot chest)
- [x] Doors with fade, camera locked to rooms
- [x] Save format v3

## v0.4.0: homestead, village and helpers (DONE)
- [x] More farm plots (More Farmland upgrade, FOR SALE signs)
- [x] Watering feel: meters, info tag, pour animation, top-ups, hold E, Big Watering Can
- [x] Daytime activity: chop trees for wood
- [x] Village: build lots, build menu, 4 buildings
- [x] Mushroom helpers (farmhand, woodcutter, guard) and the neighbor's minions
- [x] Save format v4

## v0.5.0: look and feel (DONE)
- [x] Sound effects and music (Audio autoload, synthesized by `tools/make_sounds.py`)
- [x] Walk waddle, idle breathing, shadows, dodge roll, afterimages
- [x] Damage numbers, crits, knockback, screen shake, hit-stop, particles
- [x] Animated sky, sun/moon, clouds, hills, grass, butterflies, fireflies, lamp posts, lantern
- [x] New HUD (icons, chips, bars, day clock, goals, combo, banners, night report), new fonts + theme
- [x] Daily goals, golden flowers, night stars, blood moon
- [x] Title screen with sunset sky and bouncing logo
- [x] Save format v5

## v0.5.x: polish leftovers
- [ ] Damaged house sprites (cracks as HP drops)
- [ ] Real walk/attack frames from OpenToonz (replace the code waddle)
- [ ] Settings menu: music/SFX volume sliders
- [ ] Achievements screen from `Progress.records`

## v0.6: more to do
- [ ] Upgrade huts (faster helpers, 2 helpers per hut), sprinkler building
- [ ] Fishing pond or foraging as a second daytime activity
- [ ] Minions steal your flowers / trample fields; you raid his camp
- [ ] Neighbor gets weapons too (sword by night 3, bow by night 5?)
- [ ] Neighbor follows you indoors / ambushes you in his house
- [ ] Decorate your house (buy furniture), storage chest for flowers
- [ ] Different flower types
- [ ] Neighbor tramples your flowers at night (`GameConfig` toggle)
- [ ] Watering can with limited water + a well to refill it
- [ ] Higher-res art (2x) so the zoomed camera looks crisp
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
- The neighbor has no real pathfinding: he walks straight and detours upward
  when blocked. Fine around single buildings, but could jam in tight spaces.
- Sprites are sketch resolution, so they're a bit soft at 2x zoom.
- Leaving mid-night and loading puts everyone back at spawn (outside, even if you saved indoors).
- Weapon, furniture and interior art is generated placeholder art (`tools/make_placeholder_art.py`).
- Helpers use the same cheap steering as the neighbor, so they can get stuck
  for a moment between huts.
- Tree, hut, stall, tool and helper art is generated placeholder art.
- No arrow ammo yet: the bow is balanced by its long cooldown and lower damage.
- Sounds and music are synthesized placeholders; swap in real recordings any time
  (same file names in `assets/audio/`).
- Up to 16 lights can touch one thing (Compatibility renderer); adding many more
  lamp posts close together would make some of them not light the ground.
