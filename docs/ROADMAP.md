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
- [x] Settings menu: master/music/SFX volume sliders, mute, fullscreen (v0.7, Esc > Settings)
- [ ] Delete the old art that v0.6 replaced (list in `docs/ART_AND_ASSETS.md`) and the dead `Helper.TEXTURES`
- [x] Remove the minion `ko` sound call in `helper.gd` (done in the v0.7 integration)
- [ ] New README screenshots (v0.7 look)
- [ ] Balance pass: perk stacking, boss difficulty on night 5, score from farming vs fighting
- [ ] Perk cards with a gamepad

## v0.7.0: "Mushroom villages at war" (DONE, swarm build)
- [x] Faster loop: 70 s days, 50 s nights, cheaper and quicker everything (decision 0015)
- [x] Six guns (pistol, shotgun, SMG, rifle, rocket launcher, minigun) with ammo, reloads,
      recoil, mouse aim, hotbar 1-6, shared `Bullet` scene for both teams
- [x] Night raid waves (`WaveDirector`): grunt, gunner, bomber and shield raiders; the
      neighbor shoots from night 3
- [x] Town Hall / village levels 1-5 that gate guns, buildings, lots and building levels
- [x] Villagers (homes, chat bubbles, tax at dawn), Armory militia, building levels 1-3,
      building HP / wrecked buildings, 2 more village lots
- [x] The blue village grows (huts, minions, decor, villagers)
- [x] Defenses on 4 defense lots: Spore Turret, Spike Barricade, Puffball Mortar, Tesla Shroom
- [x] Supply drops, loot goblin, Target Range, new goals, 17 new medals (57)
- [x] Town menu, shop tabs, build menu cards, HUD weapon card + wave badge, settings panel
- [x] Gun, raider, village, defense and wave sounds + siege music
- [x] Save format v7

## v0.7.x: fixes and balance (from the swarm notes)
- [x] Gun-shot detection in goals, medals and the Target Range (`Combat.is_player_shot()`)
- [x] Bomber / dropped-bomb explosions drawn twice (`GunWorldFx.own_blast()`)
- [x] Defense KOs for medals (`Raider.last_attacker`, `DefenseBase`)
- [x] Night waves grow with the blue village level (the director calls `get_blue_village_level()`)
- [ ] Raider bullets: `ShotGlow` on top of `bullet.gd`'s BLUE look (kept on purpose for now:
      enemy bullets should be easy to see; revisit if it looks muddy)
- [ ] The blue village level only re-syncs at dawn/load (upgrading your Town Hall shows next dawn)
- [ ] Build menu: show the `DefenseRangePreview` ring while hovering a defense card
- [ ] A `defense_damage` perk card (the stat hook in `get_defense_stat()` is ready)
- [ ] Decide: should Target Range hits give score/XP (they emit `player_hit_landed` now)?
- [ ] Shield raiders: an impact sound/spark on the shield surface
- [ ] Loot goblin in `CharacterLook.CHARACTERS`; 7 new medal icons in `make_medal_art.py`
- [ ] Balance pass with real waves: wave sizes vs defenses, gun prices vs income, tax, minigun
- [x] Bump `config/version` in `project.godot` to 0.7.0

## v0.8.0: "a tougher rival, a working village" (DONE)
- [x] Difficulty setting EASY / NORMAL / HARD / BRUTAL (global, settings panel)
- [x] The neighbor duels: dodge roll, combos, lunge, strafe, spore bomb, gun lead, rage; tougher stats
- [x] Villagers help you work: day jobs (farm / wood / free), DAY JOBS panel in the Town Hall menu
- [x] Save format v8 (villager jobs)

## v0.8.x: balance and polish
- [ ] Balance pass from real play: 30% dodge on NORMAL vs slow guns, lunge damage, bomb cooldown
- [ ] The neighbor dodges arrows too (the bow emits no `gun_fired`)
- [ ] Changing the difficulty mid-night rescales enemies already alive
- [ ] Villager jobs: a "sell flowers" job at the shop, a "water only" farmer, a whistle to call helpers
- [ ] A HUD hint the first time villagers start working ("Your villagers help on the farm! T to set jobs")

## v0.9.0: "Ready for the store" (DONE, swarm build)
- [x] Working title "Shroom Feud", one place for the name, fixed user folder, old files moved over
- [x] Our own face style (no meme faces), Buddy sheet, new logo, icon, splash, Steam/itch store art
- [x] A run with an ending: 12 nights / Final Night / three strikes, endless after a win
- [x] Legacy points + 15 unlocks between runs, grudge levels 0-10
- [x] Local co-op (Buddy) and versus (player 2 drives the neighbor), split screen, shared keyboard
- [x] Guided tutorial, HUD reveal, banner/toast/message queues, first-time hints, how-to-play tabs
- [x] Full gamepad play, button glyphs, key rebinding, rumble, Steam Deck pass
- [x] Steam via GodotSteam (achievements, leaderboard, rich presence), optional
- [x] Demo build, export presets, opt-in playtest log, store/press texts, launch plan, trailer kit
- [x] Languages: English, Spanish, Brazilian Portuguese, French, German, Italian
- [x] Save format v9 (the run)

## v0.9.x: before the store page goes live (owner + polish)
- [ ] Owner: trademark search for the final name (then rerun `tools/render_store_art.py`)
- [ ] Owner: Steamworks fee + app id (`GameConfig.STEAM_APP_ID`), upload achievements, store page
- [ ] Owner: real playtesters (send the playtest build, collect logs with `tools/playtest_report.py`)
- [ ] Owner: post clips (the trailer kit cuts them), Next Fest demo
- [ ] Owner: content survey, price (US$7.99 suggested, 20% launch discount) and release date
      (`marketing/LAUNCH_PLAN.md`); an Apple Developer account only for notarized macOS builds outside Steam
- [ ] Balance from playtest logs: run length (~30 min?), legacy prices, grudge modifiers
- [ ] Grudge ideas that need other files: +1 perk choice, fewer dawn repairs, a faster MEGA BLUE
- [ ] Two players: player 1's HUD spans both halves (move P1 bars into the left half); score pops,
      coin flyers and positional sound follow player 1's view; MEGA BLUE for a versus player 2
- [ ] Translations: native-speaker review of es / pt_BR / fr / de / it (machine-quality first pass, checked
      with screenshots in de and fr). Plurals are whole strings (one/many); languages with more plural
      forms would need Godot's plural API. Painted art keeps English words (FOR SALE / SHOP signs,
      TARGET RANGE booth).
- [ ] Brighter dawn fireworks (cosmetic unlock)

## v0.10.0: "More to do, more to defend" (DONE, swarm build)
- [x] Sprinkler building
- [x] Fishing pond and foraging as second daytime activities
- [x] Minions steal your flowers / trample fields; you raid his village (his huts, his sentry)
- [x] Raiders go for your fields too
- [x] Neighbor follows you indoors / ambushes you in his house
- [x] Neighbor tramples your flowers at night (`GameConfig.NEIGHBOR_TRAMPLES_FLOWERS`)
- [x] Neighbor learns: buys his own upgrades with "his" coins
- [x] More bosses: a new MEGA BLUE move every blood moon, MEGA MOLD
- [x] Decorate your house (furniture catalog), storage chest for flowers
- [x] Different flower types (marigold, sunflower, thornrose, moonbell)
- [x] Watering can with limited water + a well to refill it
- [x] More defenses: spike traps, mines, a guard snail, walls you place freely (build mode)
- [x] Arrow ammo for the bow
- [x] More perks and medals (51 perks, 90 medals)
- [x] Bigger blue-camp buildings that follow his village level
- [x] TOWN area behind the sign: market, quests, tinkerer, fortune teller
- [x] Multiple save slots (3)
- [x] Real pathfinding for the neighbor, MEGA BLUE, helpers, raiders and villagers (`Nav`)
- [x] Mid-night saves restore places, health, the boss and the running wave (save format v11)
- [x] Tests in a private user folder (`tools/run_checks.sh`, Linux)
- [x] Terrain in tiles (lamps no longer share one 16-light limit); old v0.1-v0.5 art deleted

## v0.10.x: what the fast build left out (from the stream notes, `docs/swarm/v10-*.md`)
- [ ] Balance pass by play: every v0.10 number is a first guess (can size, fish pay, quest
      rewards, trap prices, thief counts, hut health, bow)
- [ ] Furniture: free placing / moving, the trophy shelf that shows medals, the wall lantern
- [ ] Sticky trap, slime trail and upgrades for the snail, repairing pieces with E
- [ ] Raiders that choose to walk around a wall; walls are a strong decoy now
- [ ] More blue defenses (the watchtower is decor), staged rebuild art, a night-report line for
      stolen flowers
- [ ] A place to look up what the neighbor bought (the data is there: `GameState.get_rival_purchases()`);
      a third boss move, a move of MEGA MOLD's own
- [ ] Player 2: catalog, chest, town boards, build mode, fishing, a quiver for the buddy
- [ ] Mid-night load: restore single raiders, the neighbor's knock-out wait, ammo, player 2
- [ ] Path grids inside rooms; separation for helpers and villagers; find the 0.4 ms per frame
      the headless benchmark lost
- [ ] Private test folder on macOS / Windows (the engine reads `XDG_DATA_HOME` only on Linux/BSD)
- [ ] Perk cards and goals that know which features you have (a trap perk can come up early)
- [ ] The tutorial does not teach the can, the well, seeds or build mode (one hint each)
- [ ] Own sounds for the new things (every cue is mapped to an existing sound; wish lists in the notes)
- [ ] Translations of the v0.10 text: machine first pass like v0.9, needs a native review

## Later
- [ ] Online play (Steam Remote Play Together covers it for now; real netcode means rewriting
      how the game keeps its state)
- [ ] Real recorded sounds and music (same file names in `assets/audio/`, then
      `tools/make_sounds.py --report`)

## Known issues
- Sounds and music are synthesized; swap in real recordings any time.
- Indoors nobody path-finds (rooms have no grid): walkers go straight.
- A mid-night load restarts the running wave in full; MEGA BLUE's intro replays.
- Bare `godot -s` runs still share `user://`; `tools/run_checks.sh` isolates itself on Linux only.
- The pond's dock notch is a small pocket where a walker can hang for a moment.
