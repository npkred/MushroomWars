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

## v0.6.0: "hyper-detailed, troll-faced, Miniclip-addictive" (DONE, swarm build)
- [x] Pre-rendered 3D art (2x) for every character, building, tree, prop, plant, item and room
- [x] Rage-comic troll faces with expressions; walk / attack / hurt / KO / roll frames (instead of OpenToonz)
- [x] Damaged house looks (cracked, wrecked, ruin) that follow HP
- [x] Realistic terrain (grass, road, cobbles, soil), new sky, denser grass, colour grading per time of day
- [x] Score, multiplier, XP, level-up perk cards, callouts, global high score
- [x] Medals (40) with toasts and a medals screen (instead of an achievements screen from `Progress.records`)
- [x] New title screen, how to play, pause menu, results screen
- [x] KO launches, coin flights, power-ups, MEGA BLUE boss on blood moons
- [x] New sounds, day/night/boss/menu music, mixer + volume API
- [x] Save format v6

## v0.6.x: polish leftovers
- [ ] Settings menu: music/SFX volume sliders (the `Audio.set_volume()` API is ready)
- [ ] Delete the old art that v0.6 replaced (list in `docs/ART_AND_ASSETS.md`) and the dead `Helper.TEXTURES`
- [ ] Remove the minion `ko` sound call in `helper.gd` (Audio already plays it from `enemy_knocked_out`)
- [ ] New README screenshots of the v0.6 look
- [ ] Balance pass: perk stacking, boss difficulty on night 5, score from farming vs fighting
- [ ] Perk cards with a gamepad

## v0.7: more to do
- [ ] Upgrade huts (faster helpers, 2 helpers per hut), sprinkler building
- [ ] Fishing pond or foraging as a second daytime activity
- [ ] Minions steal your flowers / trample fields; you raid his camp
- [ ] Neighbor gets weapons too (sword by night 3, bow by night 5?)
- [ ] Neighbor follows you indoors / ambushes you in his house
- [ ] Decorate your house (buy furniture), storage chest for flowers
- [ ] Different flower types
- [ ] Neighbor tramples your flowers at night (`GameConfig` toggle)
- [ ] Watering can with limited water + a well to refill it
- [ ] Defensive items: fences, traps, a guard snail?
- [ ] Neighbor learns: buys his own upgrades with "his" coins
- [ ] A win condition (survive N nights / neighbor moves out)
- [ ] More bosses, or a new boss move every blood moon
- [ ] More perks and medals (the catalogs are one line per entry)

## Later
- [ ] TOWN area behind the sign: more shops, quests
- [ ] Settings menu (volume, key rebinding, fullscreen)
- [ ] Gamepad support (add joypad events to the input map)
- [ ] Multiple save slots
- [ ] 2-player mode (one plays blue)?

## Known issues
- The neighbor has no real pathfinding: he walks straight and detours upward
  when blocked. Fine around single buildings, but could jam in tight spaces.
  MEGA BLUE walks with the same steering (`Neighbor._move_toward()`).
- Leaving mid-night and loading puts everyone back at spawn (outside, even if you saved indoors).
  Loading a blood-moon night brings MEGA BLUE back at full HP.
- Helpers use the same cheap steering as the neighbor, so they can get stuck
  for a moment between huts.
- No arrow ammo yet: the bow is balanced by its long cooldown and lower damage.
- Sounds and music are synthesized; swap in real recordings any time
  (same file names in `assets/audio/`, then rerun `tools/make_sounds.py --report`).
- Up to 16 lights can touch one thing (Compatibility renderer). The terrain is one
  thing under the whole overworld, so every lamp counts toward its 16.
- All runs of the project share `user://` (save, medals, records, settings): tests run
  in parallel worktrees clobber each other. Run `tools/run_checks.sh` alone.
- The old v0.1-v0.5 art is still on disk (unused); see `docs/ART_AND_ASSETS.md`.
