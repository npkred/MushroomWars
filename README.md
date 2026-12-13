# Mushroom Wars

> Farm by day. Fight by night.

![title](docs/screenshots/01_title.jpg)

You are a **red mushroom**. Next door lives an **evil blue mushroom**.
During the **day** you grow flowers and sell them at the shop for coins, then
spend those coins on upgrades for your **house**, your **farm** and yourself.
At **night** the neighbor comes to wreck your house. Defend it, and raid
his house for bonus coins. Chop wood, buy more fields and build a village of
**mushroom helpers** that farm, chop and guard for you, while the neighbor
hires minions of his own. Every morning brings new **goals**, every night ends
with a **star report**, some flowers bloom **golden**, and every 5th night
is a **blood moon**, when the neighbor hulks out into the boss **MEGA BLUE**.

Since v0.6 it plays like an old Flash/Miniclip game: everything scores points
times a **multiplier** you have to keep hot, **XP** fills levels, every level-up
lets you pick **1 of 3 perk cards** (37 perks), enemies fly off spinning when you
knock them out, coins fly into your counter, enemies drop **power-ups** at night,
**40 medals** pop up as you play, and a **results screen** with your high score
waits at game over. Every sprite is **pre-rendered 3D** art, and every mushroom
has a smug rage-comic "troll" face (original drawings, not the Trollface image).

Since v0.7 it's **mushroom villages at war**: days (70 s) and nights (50 s) are
shorter and the money comes faster. Your house is the **Town Hall** (5 levels).
Each level unlocks new buildings, lots and guns. Build homes for **villagers**
who pay tax, an **Armory** that arms them as a night militia, and **defenses**:
Spore Turret, Spike Barricade, Puffball Mortar, Tesla Shroom. At night the blue
village sends **raid waves** (grunts, gunners, bombers, shield bearers). Fight
them with **six guns**: pistol, shotgun, SMG, rifle, rocket launcher, minigun.
They have mouse aim, reloads, recoil and screen shake. By day, catch **supply drops**, chase
the **loot goblin** and beat your record at the **Target Range**. The shop,
build menu and new Town Hall menu are card-based and pause the game.

Since v0.8 the neighbor fights like a **rival**: he dodge-rolls your shots,
chains combos, lunges, lobs spore bombs and enrages, and you pick the
**difficulty** (EASY / NORMAL / HARD / BRUTAL, in Settings). Your **villagers
help you work**: by day they farm your fields and chop trees, near you first. Set
how many do each job in the Town Hall menu (**T**).

Built with **Godot 4.7** (GDScript, GL Compatibility renderer).

| **v0.7: your village by day** | **The Town Hall and its defenses** |
|---|---|
| ![village](docs/screenshots/22_v07_village_day.jpg) | ![town hall](docs/screenshots/23_v07_town_hall_defenses.jpg) |
| **Night raid: the minigun** | **Rocket into the crowd** |
| ![night raid](docs/screenshots/24_v07_night_raid_minigun.jpg) | ![rocket](docs/screenshots/25_v07_rocket.jpg) |
| **The gun shop** | **The Town Hall menu** |
| ![gun shop](docs/screenshots/26_v07_shop_guns.jpg) | ![town menu](docs/screenshots/27_v07_town_menu.jpg) |
| **Build a defense** | **Loot goblin** |
| ![build defense](docs/screenshots/28_v07_build_defense.jpg) | ![goblin](docs/screenshots/29_v07_loot_goblin.jpg) |

| **v0.8: the neighbor lunges (watch the lane)** | **His spore bomb: get out of the ring** |
|---|---|
| ![lunge](docs/screenshots/30_v08_lunge.jpg) | ![spore bomb](docs/screenshots/31_v08_spore_bomb.jpg) |
| **Villagers help on your field** | **DAY JOBS in the Town Hall menu** |
| ![villagers farming](docs/screenshots/32_v08_villagers_farming.jpg) | ![day jobs](docs/screenshots/33_v08_day_jobs.jpg) |

Earlier versions:

| **Day: plant, water, harvest** | **The neighbor's farm** |
|---|---|
| ![day](docs/screenshots/02_day_farming.jpg) | ![neighbor farm](docs/screenshots/02b_neighbor_farm.jpg) |
| **Night: the neighbor attacks** | **Shop** |
| ![night](docs/screenshots/03_night_neighbor_attacks.jpg) | ![shop](docs/screenshots/04_shop.jpg) |
| **Bow and arrows** | **Inside the shop** |
| ![bow](docs/screenshots/06_bow_arrow.jpg) | ![shop interior](docs/screenshots/07_shop_interior.jpg) |
| **Your house** | **Neighbor's house (night only)** |
| ![your house](docs/screenshots/08_red_house_interior.jpg) | ![neighbor house](docs/screenshots/09_blue_house_interior_night.jpg) |
| **Watering: meters, info tag, hold E** | **Your village and helpers** |
| ![watering](docs/screenshots/10_watering.jpg) | ![village](docs/screenshots/11_village.jpg) |
| **Build menu** | **Night: his minions raid you** |
| ![build menu](docs/screenshots/12_build_menu.jpg) | ![minions](docs/screenshots/13_night_minions.jpg) |
| **Golden flowers + daily goals** | **Blood moon** |
| ![golden](docs/screenshots/14_golden_flowers_goal.jpg) | ![blood moon](docs/screenshots/15_blood_moon_banner.jpg) |
| **Crits and combos** | **Night report** |
| ![combo](docs/screenshots/16_crits_combo.jpg) | ![report](docs/screenshots/17_night_report.jpg) |

| **MEGA BLUE: dodge the shockwave** | **Level up: pick a perk** |
| ![mega blue](docs/screenshots/18_mega_blue_shockwave.jpg) | ![perk cards](docs/screenshots/19_perk_cards.jpg) |
| **Medals** | **The whole valley by day** |
| ![medals](docs/screenshots/20_medals.jpg) | ![wide day](docs/screenshots/21_wide_day.jpg) |

*Screenshots 22-29 are from v0.7.0 (`tests/shots/v07_tour.gd`, `u1_ui.gd`, `f1_fun.gd`), the
rest from v0.6.0. More (per feature) come from the scripts in `tests/shots/` (see the header of each file).*

---

## Quick start

1. Install [Godot 4.7](https://godotengine.org/download) (4.7.2 or newer, the standard build, not .NET).
2. Open Godot, click **Import**, and select this folder's `project.godot`.
3. Press **F5** (Run Project).

## Controls

| Key | Action |
|-----|--------|
| WASD / Arrow keys | Move |
| E | Interact: plant, water, harvest, chop trees, build, buy fields, enter/leave buildings, talk to the shopkeeper, nap, loot, read sign, steal (night). **Hold E** to keep going |
| Space / J / left mouse | Attack: swing or shoot (night only; also the loot goblin and the Target Range by day). Hold to keep firing automatic guns |
| Mouse | Aim guns (with a little aim assist); without the mouse you shoot where you face |
| R | Reload (guns also reload by themselves when empty) |
| 1-6 | Pick a gun: pistol, shotgun, SMG, rifle, rocket launcher, minigun (press again: back to the last weapon) |
| Q | Cycle through all your weapons (fists / sword / bow / guns) |
| T | Town Hall menu (village level, unlocks, upgrade buildings). E on a built building upgrades it |
| Shift / K | Dodge roll (you can't be hit while rolling) |
| M | Mute / unmute sound |
| F5 (in game) | Quick save |
| F11 | Toggle fullscreen (the game starts fullscreen) |
| Esc | Pause menu (medals, how to play, save & quit) / close shop, medals, how to play |
| 1 2 3 (4) / mouse | **Level up!** pick a perk card. Arrows / A-D + Enter / Space / E also work once you highlight a card with the keyboard |
| Any key / click | Skip the score tally on the results screen |
| F9 | *Debug builds only:* skip to next day/night phase |

## Where is everything?

| I want to... | Look in |
|--------------|---------|
| Understand the game idea | [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md) |
| See how the code fits together | [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) |
| Change a number (HP, prices, day length) | [`data/game_config.gd`](data/game_config.gd) + [`docs/BALANCING.md`](docs/BALANCING.md) |
| Add/edit an upgrade | [`data/upgrades/`](data/upgrades/) + [`docs/HOW_TO.md`](docs/HOW_TO.md) |
| Add/edit a weapon | [`data/weapons/`](data/weapons/) + [`docs/HOW_TO.md`](docs/HOW_TO.md) |
| Add a village building / helper | [`data/buildings/`](data/buildings/) + [`docs/HOW_TO.md`](docs/HOW_TO.md) |
| Add a room / door | [`scenes/interiors/`](scenes/interiors/) + [`docs/HOW_TO.md`](docs/HOW_TO.md) |
| Add/edit a perk | [`data/perks/perk_catalog.gd`](data/perks/perk_catalog.gd) (+ `perk_effects.gd` for special ones) |
| Add/edit a medal | [`data/medals/medal_catalog.gd`](data/medals/medal_catalog.gd), then `python3 tools/make_medal_art.py` |
| Change score, XP, perk, power-up or boss numbers | [`data/game_config.gd`](data/game_config.gd) (v0.6 sections) + [`docs/BALANCING.md`](docs/BALANCING.md) |
| Change guns, waves, village levels, defenses, supply drops | [`data/game_config.gd`](data/game_config.gd) (v0.7 sections), [`data/weapons/`](data/weapons/), [`data/buildings/`](data/buildings/) + [`docs/BALANCING.md`](docs/BALANCING.md) |
| Add a gun / defense / raider kind / building level | [`docs/HOW_TO.md`](docs/HOW_TO.md) |
| Replace or add art | [`docs/ART_AND_ASSETS.md`](docs/ART_AND_ASSETS.md) (rendered by the Python tools in [`tools/`](tools/)) |
| Draw new art in OpenToonz | [`docs/OPENTOONZ_PIPELINE.md`](docs/OPENTOONZ_PIPELINE.md) |
| Know how saving works | [`docs/SAVE_SYSTEM.md`](docs/SAVE_SYSTEM.md) |
| Build a playable .exe | [`docs/BUILD_AND_EXPORT.md`](docs/BUILD_AND_EXPORT.md) |
| See what's next | [`docs/ROADMAP.md`](docs/ROADMAP.md) |
| See what changed | [`CHANGELOG.md`](CHANGELOG.md) and [`docs/DEVLOG.md`](docs/DEVLOG.md) |
| Remember why we did something | [`docs/decisions/`](docs/decisions/) |

## Folder layout

```
MushroomWars/
├── project.godot          Godot project settings (autoloads, input map, window)
├── art_source/            Raw art: OpenToonz scenes + PNG exports (Godot ignores this folder)
├── assets/                Final art, audio, fonts used by the game
│   ├── sprites/{characters,buildings,farm,environment,weapons,furniture,interiors,village,tools}/hd/   v0.6/v0.7 rendered art (2x)
│   ├── sprites/{terrain,mayhem,ui/medals,ui/icons,fx}/
│   ├── shaders/           terrain, overworld sky, grass, sway, vignette
│   ├── audio/{music,sfx}/
│   └── fonts/
├── data/                  Game data: tuning numbers, upgrades, weapons, buildings, goals, perks, medals
├── scenes/                Every scene, with its script right next to it
│   ├── main/              Play session root (world + HUD + overlays + menus), ScreenFx
│   ├── world/             The overworld map, atmosphere/ (terrain, sky, mood), decor/ (grass, props), door/, tree/, lamp_post/
│   ├── interiors/         Rooms (shop, both houses) + props/ (shopkeeper, bed, chest)
│   ├── combat/            arrow/
│   ├── village/           build_site/ (lots + huts), blue_camp/ (the neighbor's minions)
│   ├── characters/        player/ (red), neighbor/ (blue), helper/ (both teams' helpers)
│   ├── buildings/         house/, shop/, town_sign/, common/ (HD art helpers, shadows, night glow)
│   ├── farm/              farm_plot/ (soil + spots), crop_spot/ (one plant)
│   ├── mayhem/            KO launches, coin flights, power-ups, MEGA BLUE boss
│   └── ui/                hud/, arcade/ (score, XP, perk cards), meta/ (medals, results, menus), shop_menu/, build_menu/, title_screen/
├── scripts/               Code shared by many scenes
│   ├── autoload/          Global singletons (Events, GameState, TimeManager, SaveManager, DisplaySettings, Progress, Arcade, Medals, Audio)
│   ├── components/        Reusable nodes (HealthComponent, CharacterLook, BodyAnimator, ShakeCamera, NightLight)
│   └── utils/             Helpers (Fx juice, Combat hit rules)
├── tests/                 Smoke test, sections/ (one test file per system), shots/ (screenshot scripts)
├── docs/                  All design + technical notes (Godot ignores this folder); docs/swarm/ = v0.6 + v0.7 build notes
├── reference/             Original sketch video + frames (Godot ignores this folder)
└── tools/                 Art renderers, sound generator, sprite extraction, checks (Godot ignores this folder)
```

## Run the checks

```bash
GODOT=/path/to/godot tools/run_checks.sh
```

Boots the game looking for script errors, then runs the headless smoke test
(`tests/smoke_test.gd`, which also runs every `tests/sections/*.gd`). Ends with
`All checks passed`. Run it alone: every run of the project shares the same
`user://` folder (save, medals, high score).

Regenerate the art or sounds with the tools in `tools/` (`render_*.py`,
`make_medal_art.py`, `make_sounds.py`; Python 3 with numpy, scipy and Pillow), see
[`docs/ART_AND_ASSETS.md`](docs/ART_AND_ASSETS.md).

## Keeping track (so nothing gets forgotten)

- **`CLAUDE.md`**: one-page project memory. Read it first in any new session.
- **`docs/DEVLOG.md`**: add a line every session.
- **`CHANGELOG.md`**: what changed in each version.
- **`docs/decisions/`**: why big choices were made.
- **`docs/ROADMAP.md`**: what's next and known issues.
- **Save file**: the game itself autosaves every dawn (`docs/SAVE_SYSTEM.md`).
