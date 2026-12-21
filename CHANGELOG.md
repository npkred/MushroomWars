# Changelog

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/),
versions follow `application/config/version` in `project.godot`.

## [0.13.1] - 2026-12-21
### Changed
- **Retuned for the 150 s day.** Flowers take twice as long to grow and stay watered twice as long (moonbells,
  which only grow at night, 1.2x): `GameConfig.FARM_PACE` / `FARM_PACE_NIGHT`, applied in
  `GameState.get_farm_pace()`. A day's harvest and income are back near the old level, so prices stay as they were.
- Sprinklers tick half as often (10 / 8 / 6 s), a fish bites after 4.5 to 9 s (was 3 to 6), meals last twice as long.
- Raid waves are about 15% bigger for the 60 s night (base 2.3, +0.7 per night, cap 11).
- Scripted runs keep the table's growth seconds (`farm_pace_override` to test the real pace).

## [0.13.0] - 2026-12-20
### Changed
- **Longer days.** A day is 150 s (was 70), a night 60 s (was 50).
- **One new thing per day.** The v0.12 places open in turn, each with one banner at its dawn: villagers and the
  mailbox on day 2, the crafting yard on day 3, the meadow's rocks, creatures and mine on day 4, the ranch on day 5
  (`GameConfig.GUIDE_OPEN_DAY`). Before its day a place is not in the world at all.
- **A "NEXT" hint** on the right of the screen with one suggested step at a time (12 steps, from selling flowers to
  building a pen); it moves on when you do the thing. Day only, hidden in menus and during the tutorial.
- **Calm screen** (`GameConfig.CALM_SCREEN`): no small callouts (CRIT!, SPLAT!, multiplier shouts), no score numbers
  over every action, no big combo counter. Combos still count and still pay their coin bonus. Level ups, bosses and
  a new high score still announce themselves.
### Known
- Growth, prices and raids are not retuned for the longer day: you can harvest about twice as much per day.

## [0.12.0] - 2026-12-15
"A deeper game": seven systems built in parallel (notes `docs/swarm/v11-*.md`, brief `docs/swarm/BRIEF_v11.md`,
decision 0020). No save format change (everything lives in `GameState.extras`).
### Added
- **The bag and items.** `GameState.add_item / take_item`, `ItemCatalog`; bag screen on **I**.
- **Seasons and weather.** 4 seasons of 3 days; growth and flower prices change by season. Daily weather with a
  forecast: rain waters the fields, storms bring lightning, heat dries, snow slows and freezes the pond, fog cuts sight.
  Night raids change with the weather. Season + weather chip on the HUD.
- **Skills (instead of perk cards).** 8 skills (farming, combat, woodcraft, fishing, mining, cooking, husbandry, charm),
  levels 1..10 earned by doing; a fixed bonus per level and a choice of 2 techniques at levels 3, 6 and 10 (48 in all).
  Skills screen on **L**. 29 new medals (119), 10 new daily goals.
- **Crafting and cooking.** A workbench and a cooking pot south of the road; 23 recipes: 7 meals (timed buffs),
  bandage, fertilizer, bombs, scarecrow kit, seed pouch, build kit, arrow bundles, 4 gear pieces, station upgrades.
  Fishing and foraging now also give fish, berries and herbs.
- **The wild meadow.** Rocks, ore veins, crystal and fiber to gather (pickaxe upgrade in the shop); 5 creature kinds
  (puffmoth, horn beetle, crop slug, night stalker, crystal guardian); a mine with 5 floors and a guardian; ruins
  with dig spots and 4 relics.
- **Gear and loot.** 4 slots (head, body, hand, charm), 24 pieces in 4 rarities, 4 legendary effects, an armor stat,
  drops from enemies, bosses, the goblin and crates, upgrade +1..+3 and salvage.
- **Folk and the feud's story.** 6 named villagers with routines, friendship hearts, gifts, 18 favours and different
  rewards per heart; a 6-chapter story through letters (mailbox), Granny, Sarge and a blue villager who trades in
  secret; a festival with a contest on the last day of each season. Journal on **N**.
- **The ranch.** A pen in the west meadow; bees, ladybugs, silk snails and dairy beetles with names and moods that
  make honey, eggs, silk and milk; feeding, petting, babies, a night rustler, 4 shop upgrades.
### Known
- No gamepad buttons open the bag, skills or journal yet (the menus work with a pad once open).
- Player 2 has no skills, gear or item use. Balance is by numbers, not by play.
- The ground does not change colour with the season (trees, light and particles do).

## [0.11.0] - 2026-12-15
### Changed
- **The world is deeper.** A walkable south meadow below the road: the world is now 1620 px tall (was 1080) and the
  walk area 990 px deep (was 390). 16 new trees to chop, a winding trail, three footpaths up to the road, clearings.
- **Much denser scenery.** 2055 props (was about 660): thickets of bushes, boulders and logs with undergrowth, and
  roughly twice the grass tufts, stalks and wild flowers. Boulders and logs in the meadow are solid; walkers path around them.
- **Perk cards are off.** A level-up now heals you to full and pays 3 coins x the new level. No pick-a-card screen.
  `GameConfig.PERK_CARDS = true` brings the old screen back; the perk code and catalog stay in the project.
### Known
- The "Perk Hoarder" medal cannot be earned while perk cards are off.

## [0.10.0] - 2026-12-15
"More to do, more to defend." The roadmap's idea list, its "Later" list and most known issues, built by nine parallel streams on a contract-first groundwork commit (brief `docs/swarm/BRIEF_v10.md`, notes `docs/swarm/v10-*.md`, decision 0019). Built as "the simplest version that works and is tested": every stream's notes list what was cut. Not in this build: online play and real recorded sounds.
### Added
- **Flower kinds** (`data/flowers/flower_catalog.gd`): the daisy plus **marigold** (quick), **sunflower** (big harvest), **thornrose** (pricks whoever steals or tramples it at night) and **moonbell** (grows only at night). The new **Seed Catalog** upgrade (shop, FARM tab, 4 levels) unlocks one kind per level; **[G]** / right stick click picks the seed, a chip on the HUD shows it. The kind is saved per spot.
- **Watering can that runs dry + the well**: 12 pours (+6 per Big Watering Can level), a water gauge on the HUD, refill at the **well** west of the shop (hold E). Helpers, villagers and sprinklers are not limited.
- **Sprinkler** building (village lot, village level 2, 3 levels): waters thirsty spots on the nearest fields on a timer.
- **Fishing pond** east of your fields: hold E on the dock by day, wait for the bite, hit the timing bar (the gold middle is a BIG catch, x1.5). Five fish, a boot and a treasure. **Foraging**: 6 to 8 spots each dawn (berries, herbs, acorns, a rare truffle) for coins, wood or a little health. Upgrades: Fishing Rod, Basket.
- **14 new perks (51), 24 new medals (90), 6 new daily goal kinds** for everything in this version.
- **Decorate your house**: a mail-order catalog on the table (10 pieces, each on its own spot; sell for half). Comfort adds max health (+2 per point). **Flower chest** next to the bed: flowers wait there for a better price (30 + 5 per comfort point).
- **The town behind the sign** (by day; a bell walks you out at dusk): a **market board** (the flower price changes every day; today's and tomorrow's price), a **quest board** (3 offers each dawn, 2 active; coins, wood or one of 8 trinkets with a run-long bonus), a **tinkerer** (repair kit, hired guard, fertilizer, spore stew) and a **fortune teller** (tonight and tomorrow night). A quest tracker sits under the score panel.
- **Build mode** (**[B]** / left stick click): place **log walls**, **spike traps** and **bomb-shroom mines** anywhere free on your side (6 / 9 / 12 / 16 / 20 pieces by village level; E picks a piece up again). **Guard snail** (upgrade, bought once): bites raiders near the Town Hall, back at dawn.
- **Arrows run out**: a 12-arrow quiver on the weapon card; R (or an empty bow) makes 4 arrows per wood. The bow hits harder and faster to make up for it.
- **They come for your fields**: from night 2 thieves pick blooms and carry them home (knock one out and he drops the bundle) or stomp plants; from night 3 a quarter of each wave stomps plants first. One warning per night.
- **Wreck his village**: his huts have health at night and pay coins, wood and score; a hut stands again at the second dawn, and every hut still down takes a raider out of the next night's waves (max 3). From his village level 2 a **Spore Sentry** shoots at you (laser tell first). His huts grow with his village level (new art for levels 2-5).
- **A neighbor who learns**: he earns his own coins each night (his farm, what his side steals, the damage he deals; capped) and buys one upgrade at dawn from day 2: Thick Cap, Heavy Fists, a trick (Flower Snack, then Twin Bombs), Quick Feet, Hired Thugs. You are told what he bought.
- **He tramples your flowers** (`GameConfig.NEIGHBOR_TRAMPLES_FLOWERS`, on by default): from night 2 one announced trip of up to 3 plants, with a red ring and a hop on each plant first; any hit calls it off.
- **He follows you indoors** at night (your house, the shop, his house): he bangs on the door first, fights in the room with melee only and leaves when you leave. Some nights he **lies in wait in his own house** (his door says so; the table rattles and eyes show before he pounces). Beating the ambush pays +20 coins.
- **Bosses grow**: every blood moon after the first teaches MEGA BLUE a move (the MEGA LEAP, then the SPORE BARRAGE, each with its tell), and every second blood moon (never the Final Night) **MEGA MOLD** comes instead: slower, but quicker between moves.
- **Three save slots**: SAVE SLOTS on the title shows a card per slot (night, day, grudge, coins, WON / EMPTY) with CONTINUE / NEW RUN / DELETE; the last slot is remembered.
- **Saves remember the night**: loading a save made mid-night restores where you were (also indoors) and your health, the neighbor, MEGA BLUE's health, the wave that was running and the health of every building and defense.
- **Real pathfinding** (`Nav` autoload): the neighbor, MEGA BLUE, helpers, minions, raiders and villagers route around buildings on a grid that follows what is built, wrecked or placed. Walls and barricades count as "expensive", so a walled-in target gets attackers at the wall.
- New `Events` signals, groups and test sections (`02_v10_core`, `04_save`, `11_path`, `25_arms`, `31_farm_v10`, `15_rival`, `34_day`, `36_home`, `45_town`, `73_raid`); look checks `tests/shots/v10_*.gd`.
### Changed
- Save format **v11** (v10 added `game_state.extras`, one dictionary per feature; v11 the mid-night state). Old saves load as before.
- The title's NEW GAME button is now SAVE SLOTS; starting a new run deletes that slot's old save at START.
- `tools/run_checks.sh` runs in a private, throw-away user folder on Linux (an explicit `XDG_DATA_HOME` is still used as is), so two checkouts can test at once.
- The ground is drawn as 16 tiles: a lamp only counts toward the 16-light limit of the tiles it touches.
- `CropSpot.steal_bloom()` returns the kind's yield (2 to 5); a thornrose can refuse.
- Bow: damage 12 -> 15, cooldown 0.7 -> 0.6 s, reach 560 -> 600.
- Player 2 (co-op) can use the well and pick forage spots.
### Fixed
- A turret or mortar whose target blew up (a bomber) threw a script error every frame and stopped for the night.
- Known issues closed: no real pathfinding (neighbor, helpers, raiders), mid-night loads putting everyone back at spawn with full health and wave 1, tests sharing `user://`, every lamp counting toward one light limit.
### Removed
- 30 unused v0.1-v0.5 pictures and 2 shaders (list in `docs/ART_AND_ASSETS.md`).
### Known limits
- Furniture has fixed spots (no free placing); player 2 cannot open the catalog, the chest, the town boards or build mode; the buddy's bow never runs out.
- A mid-night load restarts the running wave in full and replays MEGA BLUE's intro; ammo and player 2's place are not saved.
- His purchases are only announced at dawn (no screen to look them up); a neighbor saved while indoors starts from home.
- Rooms have no path grid (walkers go straight indoors). In a headless benchmark a big night costs about 0.4 ms more per frame than before; the cause was not found (path searches measure 0.08 ms).
- Numbers are first guesses: none of this was balanced by play.

## [0.9.0] - 2026-12-14
"Ready for the store." A contract-first groundwork commit, then six parallel streams (ID identity art, RUN runs + legacy, VS two players, ONB onboarding, PAD controller + Steam, SHIP demo + release kit; brief `docs/swarm/BRIEF_v09.md`, notes `docs/swarm/v09-*.md`), then the lead merge and five languages. Decision 0018.
### Added
- **A run with an ending** (`Main/Run`): a run lasts **12 nights**. Night 12 is the **Final Night** (blood moon, MEGA BLUE and one more raid wave); see its dawn and you win ("HE MOVED OUT!"). Flattening his house on **3 different nights** also wins ("3 STRIKES!"). Victory results with confetti and legacy points, then KEEP PLAYING (endless), NEW RUN or TITLE. A run badge under the day clock: NIGHT 4 / 12, grudge pill, strike houses, FINAL NIGHT warning, ENDLESS.
- **Legacy** (`Legacy` autoload, `user://legacy.json`, outside the save): every run pays legacy points (nights, KOs, strikes, MEGA BLUEs, a win bonus; x the difficulty's reward). The title's **LEGACY** screen sells **15 unlocks**: start bonuses (coins, wood, a pistol, a Mushroom Home, a perk pick, Town Hall Lv 2), small stat boosts, Town Hall rules, and cosmetics (golden / purple cap, dawn fireworks).
- **Grudge levels 0-10**: stacked rules for replay (thicker skulls, his blaster from night 1, cheaper flowers, extra waves, harder hits, stingy KOs, angrier mobs, MEGA MEGA BLUE, thin walls, a blood moon every 3rd night). Each win opens the next level. Difficulty (EASY..BRUTAL) stays the accessibility setting.
- **NEW RUN panel** (title PLAY / NEW GAME and the results screen): grudge level, the rules in play, the legacy bonuses, PLAYERS: SOLO / CO-OP / VERSUS.
- **Local two players** (`Main/Players`): **co-op** (player 2 is a second red mushroom, the Buddy: farms, chops, uses doors, fights, gets knocked down and gets back up) and **versus** (player 2 drives the blue neighbor at night and tries to flatten your Town Hall; both score points: KOs, wrecks, the Town Hall = "BLUE WINS!"). **Split screen** (left = player 1, right = player 2), P1/P2 name tags, a P2 panel. Join with A / START on a second pad (or Enter on a shared keyboard), leave from the pause menu's PLAYER 2 button; an unplugged pad pauses the game. Steam Remote Play Together works through this (remote players arrive as local pads).
- **Guided first day and night** (`Main/Tutorial`): 15 short steps (walk, plant, water, grow, harvest, sell, buy, dusk, attack, roll, defend, Town Hall, day jobs) driven by what you really do, with a coach bubble and a bouncing arrow. Skippable, switchable in Settings, never again after it ends. The **HUD grows** part by part as the tutorial reaches it. **First-time hints** for the big firsts (villagers start working, first gun, first blood moon, first perk card, a locked lot, a wrecked building). Banners, toasts and messages wait for each other instead of piling up. **How to play** has four tabs: BASICS, WIN THE FEUD, TWO PLAYERS, CONTROLS.
- **Gamepad for everything** (`Controls`): play, every menu (D-pad / stick focus with key-like repeat, A / B, LB / RB tabs), twin-stick aiming with its own aim assist, rumble. **Button prompts follow the device you use** (keyboard keys, mouse, Xbox / PlayStation / Switch pictures). **Key rebinding** in Settings. Reads well on a **Steam Deck** (1280x800).
- **Steam, optional** (`Platform`): through GodotSteam only when it is installed and `GameConfig.STEAM_APP_ID` is set (never a hard dependency): medals = achievements, run score leaderboard, rich presence, the overlay pauses. `docs/STEAM.md`, `tools/export_achievements.py`.
- **Demo build**: export feature "demo" ends after night 3 with a "Thanks for playing" screen (your run in numbers, what the full game adds, WISHLIST NOW); the village is saved for the full game.
- **Playtest kit** (`Playtest` autoload, debug and "playtest" builds only): one JSON log per session in `user://playtest/` (economy, purchases, damage, KOs and their causes, Town Hall HP, waves, menu time, how it ended), **F8** opens a feedback box (fun score + a line). `tools/playtest_report.py` sums a folder of logs up.
- **Release kit**: `export_presets.cfg` (Windows / Linux / macOS / web, full + demo + playtest), `tools/export_builds.sh`, `docs/BUILD_AND_EXPORT.md`; store page, press kit and launch plan texts in `marketing/` (price recommendation US$7.99, 20% launch discount); a scripted **trailer** (`tests/shots/v09_trailer.gd`, `tools/make_trailer.sh`, `tools/trailer_cut.py`) and 10 store screenshots (`tests/shots/v09_store_shots.gd` writes them as JPGs to `marketing/screenshots/`; the README shows six).
- **Languages**: English, Español, Português (Brasil), Français, Deutsch, Italiano (`assets/i18n/*.json`, `Loc` autoload). Picked from the system language on the first start, switchable in Settings (LANGUAGE), applied at once. `tools/i18n.py` (extract / status / missing / merge / prune / check / wrap).
- 9 new medals (66 in all): feud won, Final Night, three strikes, 5 wins, grudge 3 / 6 / 10, legacy unlocks, and a secret one.
- New `Events` signals (v0.9 rows in `docs/ARCHITECTURE.md`), new autoloads `Boot`, `Loc`, `Controls`, `Legacy`, `Platform`, `Playtest`, new `Main` slots `Run`, `Players`, `Tutorial`, `Demo`.
- Tests: sections `02_v09_core`, `03_loc`, `05_id`, `30_run`, `40_vs`, `64_onboarding`, `66_pad`, `90_ship`; look checks `tests/shots/v09_{id,run,vs,onb,pad,ship,store_shots,trailer}.gd`. `SMOKE_ONLY` takes several parts (`03_loc,62_ui`).
### Changed
- **New name: "Shroom Feud"** (working title; was "Mushroom Wars", which clashed with an existing game). Kept in one place (`GameConfig.GAME_TITLE*`). New logo, app icon, boot splash and store art (`tools/render_store_art.py`).
- **Our own face style**: the rage-comic grins are gone from every character, badge and icon. A parts library of eyes, brows and small mouths in the renderers; the brows carry the emotion. Meme catchphrases in callouts, results and sounds were replaced ("MEGA BONK!", "SOD OFF!", a new "nyah" taunt tune).
- User data moved to a fixed folder (`custom_user_dir_name = "ShroomFeud"`) so a future rename never moves saves; `Boot` copies the old "Mushroom Wars" files once.
- Save format **v9**: the run (nights, strikes, won, grudge, legacy snapshot, legacy paid). Older saves become a grudge-0 run without legacy bonuses; a save already far along gets a few nights more before its Final Night.
- Key hints are written with the default keys and shown with the real buttons (`Controls.fill_prompt()`).
### Fixed
- The build menu now marks buildings locked by the Town Hall level in every language (it looked for the English word "Needs"); shop and build lock badges read "TOWN HALL LV n" in the chosen language.
- Medal toasts move to the top-right corner while the results screen is up, so they don't cover its buttons.

## [0.8.0] - 2026-12-13
"A tougher rival, a working village." Two streams: DUEL (a background agent, notes in `docs/swarm/v08-duel.md`) and JOBS (lead). Decision 0017.
### Added
- **Difficulty setting** (Settings panel on the title screen and in the pause menu): EASY / NORMAL / HARD / BRUTAL. Enemy HP x0.8 / 1 / 1.25 / 1.5, enemy damage x0.75 / 1 / 1.2 / 1.4, KO and boss coins x0.8 / 1 / 1.25 / 1.5 (harder pays more), and it turns the neighbor's tricks up or off. Applies to the neighbor, his minions, raiders, MEGA BLUE, his gun and his spore bombs (blood moon stacks on top). A global setting in `user://settings.cfg` (`[gameplay] difficulty`), not in the save; scripted runs always play NORMAL. `Events.difficulty_changed`.
- **The neighbor fights like a duelist** (`scenes/characters/neighbor/neighbor_duel.gd`, a `Duel` child like MEGA BLUE's brain; every trick is telegraphed, none as MEGA BLUE):
  - **Dodge roll** out of your shots and swings (30% / 45% / 60% on NORMAL / HARD / BRUTAL, 1.6 s cooldown, i-frames: bullets fly through him, "DODGE!"). Never during his own wind-up, aim, lunge or throw: those are your openings.
  - **Combos**: 2 hits on NORMAL, 3 on HARD and BRUTAL, a short glow before each follow-up.
  - **Lunge**: at 90-230 px he crouches and glows, a lane appears on the ground, then he dashes to where you stood (1.25x damage, knockback) and stands still for 0.4 s after. A crit during the tell interrupts it.
  - **Strafe**: he zig-zags toward you while you hold a gun.
  - **Spore bomb** (from night 2; night 1 on BRUTAL): lobbed to where you're going, a ring fills during a 0.9 s fuse, then it blows up and hurts your side (you, militia, buildings) in 80 px.
  - **Gun from night 2** (was 3; EASY 3), aims faster on HARD / BRUTAL and leads a moving target (the laser shows where).
  - **Rage** below 40% HP (once per life, not on EASY): red tint, steam, "ENRAGED!", 1.2x speed, 0.75x cooldowns.
- **Villagers help you work** (day jobs): your villagers farm your fields (plant with your coins, water, harvest; flowers go to you) and chop trees (wood goes to you). Work close to you comes first, so they come and help where you are ("Need a hand, Mayor?"). They carry a watering can or an axe, rest between jobs, still chat, and go home at night. +15% work speed per Town Hall level above 1; slower than hut workers. Their work counts for daily goals and gives half score, like the hut workers.
- **Town Hall menu: DAY JOBS** panel: - / + for FARMERS and WOODCUTTERS, and how many villagers are FREE (they wander and chat). Newcomers get a job automatically (even split, farm first). `Events.villager_jobs_changed`.
- Tests: `tests/sections/14_neighbor_duel.gd`, `tests/sections/23_villager_jobs.gd`; look checks `tests/shots/v08_duel.gd`, `tests/shots/v08_jobs.gd`.
### Changed
- The neighbor is tougher: HP 60 -> 80 (+20 a night, was 15), damage 6 -> 7, speed 160 -> 172, attack cooldown 0.9 -> 0.8 s, notices you from 260 px (was 200), respawns after 7 s (was 9), pays 15 coins per KO (was 12). His minions join a fight from 200 px (was 160).
- Save format **v8**: `game_state.villager_jobs` (older saves give every villager a job).
- `Combat` skips a body that is dodge-rolling (`Combat.is_evading()` / `whiff()`); the player's melee swing emits `Events.player_swing_started` first. New `Events.neighbor_tactic(kind, pos)`.

## [0.7.1] - 2026-12-13
### Changed
- **Engine: Godot 4.7** (4.7.2 stable). `project.godot` is in the 4.7 format (saved by the 4.7 editor: `config/features` "4.7", `[animation]` compatibility key, one input event per line). The full gate passes on 4.7.2 and a re-import changes no asset files (decision 0016). Open the project with 4.7.2 or newer.
### Fixed
- `project.godot` had Git merge-conflict markers in the `attack` input action after a merge, so Godot listed the project as "Missing Project" and could not open it. The action keeps Space, J and the left mouse button.
- `tools/run_checks.sh` now fails first if a merge left conflict markers in `project.godot`, scripts, scenes or resources.

## [0.7.0] - 2026-12-13
"Mushroom villages at war." Built by a contract-first groundwork commit + 7 parallel streams (G1 guns, G2 waves, V1 village, V2 defenses, U1 UI, F1 fun, S1 audio; notes in `docs/swarm/v07-*.md`, decisions 0013 and 0015).
### Added
- **Guns** (six, `WeaponData.Kind.GUN`, `data/weapons/{pistol,shotgun,smg,rifle,rocket,minigun}.tres`): Spore Pistol (40 coins, Town Hall Lv 1), Boomstick shotgun (110, Lv 2, 7 pellets), Spore-Matic SMG (220, Lv 3, automatic), Cap Rifle (320, Lv 3, pierces 3), Boom Tube rocket launcher (480, Lv 4, 130 px blast), Shroom Shredder minigun (850, Lv 5, 0.55 s spin-up, slows you to 60%). Aim with the **mouse** (else along your walk direction with a light aim assist), **LMB / Space** fires, hold for automatics, **R** reloads (an empty gun reloads by itself and clicks dry), **1-6** pick the guns on fixed keys (`WeaponCatalog.SLOTS`), **Q** still cycles every weapon. Every gun keeps its own magazine while you swap; dawn and respawns refill them. Guns never fire while a menu is open or the click lands on UI.
- Gun feel: recoil push, camera kick + lean toward the mouse, shake, spread bloom, muzzle flash sprite + light, tracers, brass and shotgun shells that bounce and fade (`GunWorldFx`, pooled), sparks / splinters / dust per surface, rocket smoke trail, a 12-frame fireball with a rising **mushroom cloud**, scorch marks and a crosshair cursor. Art from the new `tools/render_guns.py` (guns, icons, minigun spin frames, flashes, casings, rocket, explosion sheets, crosshair).
- `Bullet` (`scenes/combat/bullet/`): one ray-cast bullet for everyone (player, armed villagers, raiders, the neighbor). RED bullets hurt the blue side, BLUE ones hurt yours; "fat" hit lanes (10 px, enemy bullets 5 px) so near misses on characters count; explosive bullets blast. `GunFx` (static effect helpers) and `GunWorldFx` (draws every `Events.explosion`, owns the casings).
- **Night raid waves** (`Main/Waves`, `WaveDirector`): every night the blue village attacks in 2-4 waves (2 + 1 every 2 nights, max 4) of 2-10 raiders (bigger with nights, waves, his village level and the blood moon, x1.3). A war horn and "WAVE n!" before each wave, at most 8 raiders alive at once (3 while MEGA BLUE stands), coins for each cleared wave (4 +2/night) and a "VILLAGE DEFENDED!" bonus for all of them (20 +8/night), both x2 under the blood moon. Raiders still alive at dawn run home.
- **Raiders** (`scenes/characters/raider/`, `Raider`, KO kind `&"raider"`): **grunts** with clubs (night 1), **gunners** that aim with a visible laser and fire slow, dodgeable blue bolts (night 2), **bombers** that run at your buildings and blow up, or drop a lit bomb that hurts the blue side if you knock them out first (night 3), **shield raiders** whose shield blocks bullets from the front until it breaks (night 4). They go for your villagers, buildings, defenses, the Town Hall and you when you come close; a kind's first night shows a tip. Art from the new `tools/render_raiders.py`.
- **The neighbor has a gun** from night 3: between melee attacks he stops, aims a laser and fires a 3-shot burst of blue bolts (not as MEGA BLUE).
- **Mushroom villages**: your house is now the **Town Hall**; its level is the **village level** (1-5: 120c+25w, 300c+60w, 600c+100w, 1000c+160w), which unlocks guns, buildings, lots and building levels, adds 120 house HP per level and changes the house art (flag, towers, gold trim, sign, crown). **T** or E on the new **Town Hall board** (next to the house) opens the town menu.
- **Villagers** (`Villager`, `RedVillage`): one per bed (Town Hall 2-4 beds + **Mushroom Homes**, 2 beds per level). They have names, 6 looks, sizes, wander, chat in speech bubbles, cheer at good news, sleep at night and **pay tax at dawn** (2-4 coins each by village level). The **Armory** (Town Hall Lv 2) arms 2 / 4 / 6 of them at night as **militia** with pistols / SMGs / rifles around the Town Hall.
- **Building levels**: every village building has 3 levels (Target Range 2) with new art per level, upgraded from its build menu; none can outgrow the Town Hall. Farmhand and woodcutter huts send 2 workers from Lv 2 and work 1.6x faster at Lv 3; the guard hut sends a second guard at Lv 3, and guards carry a pistol from Lv 2 and an SMG at Lv 3; the market stall pays 12 / 30 coins at dawn at Lv 2 / 3. Buildings take damage (cracks, soot, smoke, fire, small HP bar), get **wrecked** (ruin art, stop working) and are repaired for free at dawn.
- **New lots**: `VillageSite7` (Town Hall Lv 2), `VillageSite8` (Lv 3), defense lots `DefenseSite1..4` around the Town Hall (3 opens at Lv 2, 4 at Lv 4). Locked lots show a roped-off pad with a "LV n" sign.
- **The blue village grows**: his village level rises every 3 days (never more than one level behind yours), with more huts (up to 7), camp decor per level, more minions (`BLUE_MINION_CAP` 3..7, replaces `NEIGHBOR_MAX_HELPERS`) and unarmed blue villagers. Art from the new `tools/render_village.py`; villager sheets (6 red, 3 blue) from `tools/render_characters.py`.
- **Defenses** on defense lots (`scenes/village/defenses/`, `DefenseBase`), night only, 3 levels each: **Spore Turret** (Lv 1, machine-gun head that turns and fires bursts; Lv 3 adds a spore cannon shell), **Spike Barricade** (Lv 2, a solid wall that spikes and pricks back, passable rubble when wrecked), **Puffball Mortar** (Lv 3, lobbed shells with a ground marker and whistle, splash; Lv 3 fires twin shells), **Tesla Shroom** (Lv 4, chain lightning). Range rings near them at night and in the build menu (`DefenseRangePreview`), level pips. Their hits go through `Combat.try_hit_defense()` (no shake, no hit-stop, no score for you). Art from the new `tools/render_defenses.py`.
- **New menus**: a shared menu kit (`GameMenu`, `ItemCard`, `MenuTab`, `ArtStage`, `UiFx`, `UiKit`). The **shop** has big illustrated cards in tabs GUNS / MELEE / HERO / FARM / TOWN (Q/E or click) with stat bars (damage x pellets, rate, range, ammo), trait pills (AUTO, PIERCE, BOOM, SPIN-UP, HEAVY...), lock ribbons ("TOWN HALL LV 3"), owned / in-hand states, a SOLD! stamp, flying coins, shopkeeper quips and SELL ALL. The **build menu** shows cards per category for the lot's kind and an upgrade panel (NOW > NEXT, all levels, UPGRADE TO LV n) for built lots (**E on a built building** opens it). The **Town Hall menu** (`Main/TownMenu`) shows the hall, what the next level unlocks, the road after that, villagers, the blue village level and your buildings.
- **HUD**: a weapon card with ammo pips, a RELOADING bar and "PRESS R!", a 1-6 hotbar, a **wave badge** under the day clock (WAVE n / m, raiders left, CLEARED!), village level and population chips, "X WRECKED!" / "X is under attack!" alerts.
- **Settings panel** (pause menu and title): master / music / sound-effects sliders, sound on/off, fullscreen. Title: SETTINGS button and a "NEW! GUNS + TOWNS" starburst; how to play explains waves, guns and the town. Icons from the new `tools/make_ui_art.py` (coin, wood, lock, villager, tabs, one per upgrade...).
- **Supply drops** (`Main/Fun`): 1-2 a day a plane's shadow sweeps over and a crate parachutes onto open grass near you; open it with E or by shooting it: coins (18 +6/day), wood (6 +2/day), a power-up, an **ammo crate** (refill + magazines x1.5 and reloads x0.5 for 45 s) or, rarely, a free gun your Town Hall allows ("JACKPOT!" double coins if there is none left). Unopened crates vanish at dawn.
- **Loot goblin**: a golden thief mushroom shows up on day 2 and on 60% of later days, runs, dodge-dashes and taunts; every hit pays coins, catching him pays a jackpot (40 +10/day, KO kind `&"goblin"`); he escapes after 20 s or at dusk. An any-time target: hittable by day.
- **Target Range** (village building, Town Hall Lv 2, 90c+20w, max 1): E by day starts a 20 s round (25 s at Lv 2) of pop-up targets in two lanes: bullseyes, blue neighbor cut-outs, fast gold stars and a red friend you must not shoot; streaks raise a x2 / x3 multiplier. The first round of a day pays score x 0.15 coins (max 90), then 3 practice rounds; best score is saved.
- **Goals and medals**: new day goals (open a crate, catch the goblin, range score, build/upgrade, upgrade the Town Hall) and night goals (gun hits, gun KOs, clear waves, clear every wave). 17 new medals (57 in all, 2 more secret ones) for guns, defenses, waves, the village, crates, the goblin and the range, with new badge icons (rendered by `tools/render_fun.py`, which also draws the crate, parachute, plane shadow, goblin sheet, targets and the range booth).
- **Audio**: 108 new sound files (71 sounds, many with 2-6 takes) from `tools/make_sounds.py`: a distinct sound per gun (pistol crack, shotgun boom + pump, SMG rattle, rifle crack + echo, rocket whoosh, minigun buzz + spin/stop), reloads, dry fire, shell tinkles, flesh/wood/ground/shield impacts, three explosion sizes + debris, turret/cannon/mortar/tesla/barricade, war horn, raider cries, bomber fuse, village fanfares, hammer, tax, villager gibberish, plane/crate/goblin/targets, UI open/close/tab/buy/deny/upgrade. A new **"siege" music loop** for nights with waves (boss > siege > night > day). Mixer: 32 voices (was 24), round-robin takes, pitch jitter, volume compensation for automatic fire, positional sound (pan, quieter and muffled off-screen), smooth combat ducking, a duplicate guard, music muffled while a menu is open.
- **Faster loop** (groundwork): days 70 s (was 120), nights 50 s (75), twilight 6 s (8), growth 5 s per stage (10), water lasts 10 s (20), start with 60 coins (10), flowers sell for 5 (3), raid 60 coins (25), neighbor KO 12 (5), minion KO 6 (3), chest 25 +10/night (10 +5), golden flower 25 (15), goal sweep 30 +10/day (15 +5), night stars 10 +4/night (5 +2), trees 3 chops for 6 wood (4 for 4), respawns 3 s / neighbor 9 s / helpers 12 s (4 / 12 / 20), XP 60 x 1.25^level (100 x 1.35), cheaper upgrade curves and huts, sword 20 (30), bow 30 (45). Full table in `docs/BALANCING.md`.
- New `Events` signals: `gun_fired`, `bullet_impact`, `explosion`, `ammo_changed`, `reload_started`, `reload_finished`, `village_level_changed`, `building_upgraded`, `building_health_changed`, `building_wrecked`, `building_repaired`, `population_changed`, `blue_village_level_changed`, `open_town_menu_requested`, `wave_started`, `wave_cleared`, `all_waves_cleared`, `fun_event_started`, `fun_event_ended`, `menu_visibility_changed`, `sfx_cue`.
- New input actions: `attack` also on the left mouse button, `reload` (R), `weapon_1`..`weapon_6` (1-6), `open_town` (T).
- `Combat`: `try_hit_red()` (blue side hits yours), `ANY_TIME_GROUP` (`any_time_target`: hittable by day too), `target_of()`, `can_hit_now()`, `is_player()`, `try_hit_defense()`, `try_hit_feel()`, `blast_all()`. Arcade stats `magazine`, `reload`, `defense_damage`, `crate_coins`, `goblin_coins` (ready for perks).
- Tests: sections `01_v07_core`, `12_guns`, `22_village`, `24_defenses`, `62_ui`, `72_waves`, `75_fun`, `82_audio_v07`; screenshot scripts `tests/shots/{g1_guns,g2_waves,v1_village,v2_defenses,u1_ui,f1_fun}.gd`.
### Changed
- Save format v7 (`village_level`, `building_levels` in `game_state`; `Main/Fun` saves the range record as node `fun`); older saves migrate (village level 1, every building level 1).
- Mushroom Muscles adds +2% gun damage per strength point (+10% per level) to every bullet and pellet instead of +5 flat; `GameState.get_weapon_damage()` uses that formula for guns, so the shop and HUD show the real per-bullet damage.
- Only the player's own hits shake the screen, freeze frames and count as `player_hit_landed` (`Combat.is_player()`): villagers, guards and turrets hit a lot and no longer feed your combo, score or perks.
- The HUD weapon panel became the weapon card (`%WeaponCard`); the message toast moved down under the wave badge; the pause menu has a SETTINGS button and emits `menu_visibility_changed`.
- Huts and the market stall have HP, levels and dawn repair; E on a built lot opens its upgrade panel (the market stall still sells flowers when you carry some).
- The neighbor's minion cap grows with his village level (`BLUE_MINION_CAP`) instead of the fixed `NEIGHBOR_MAX_HELPERS`.
- Smoke test: suite timeout 120 s -> 420 s; `SMOKE_ONLY=<part of a section file name>` runs only the matching sections.
- The Town Hall starts with 300 HP (was 200): raiders now join the neighbor from night 1. If you stand still and don't fight, it still falls before dawn on night 1.
- The Town Hall menu shows the Town Hall as it looks at your level, and at max level a trophy wall of everything you unlocked (instead of an empty panel).
- New screenshot script `tests/shots/v07_tour.gd` (README shots 22-27).
### Fixed
- `Fx.float_text()` set the scale before the position, so every floating text ("+18 COINS", "Repaired!"...) landed about 120 px left of its spot.
- The HUD hotbar numbered weapons 1, 2, 3 in catalog order while keys 1-6 pick fixed guns: it now shows each gun's real key, and "Q" for melee weapons and the bow.
- Knocking out a blue minion played the KO sound twice (`helper.gd` called `Audio.play` on top of `enemy_knocked_out`).
- The loot-goblin test waited frames instead of seconds and could fail on a fast machine.
- The player's gun shots weren't recognized by gun goals, the gun medal, Target Range accuracy and the defense-KO medal: they looked for `gun_fired` at the player's feet, but the player fires it at the muzzle. New `Combat.is_player_shot()`.
- The defense-KO medal now asks raiders who hit them last (`Raider.last_attacker`) and counts turrets, mortars, Tesla Shrooms and barricades (`DefenseBase`).
- Night waves didn't grow with the blue village level (the wave director looked for a `blue_village_level` variable; it's `GameState.get_blue_village_level()`).
- Bomber and dropped-bomb explosions were drawn twice (their own cartoon blast plus the gun explosion): `GunWorldFx.own_blast()`.
- Villager speech bubbles: the game theme's thick label outline made the text smeary, and a two-line bubble grew down over its tail (the stray "√" in "pl√n?").
- Long gun names ("Shroom Shredder") ran into the ammo count on the HUD weapon card.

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
