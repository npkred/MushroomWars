# Shroom Feud

> Farm by day. Feud by night.

![Shroom Feud](marketing/steam/library_hero.png)

You are a **red mushroom**. Next door lives an **evil blue mushroom**, and this valley
isn't big enough for the two of you. By **day** you grow flowers, sell them, chop wood
and build up your **village**. By **night** he and his raiders come for your **Town Hall**:
hold the line with six guns, a sword, a dodge roll and your defenses, then raid him back.

**A run lasts 12 nights** (about half an hour). Survive the **Final Night** under the
blood moon, or flatten his house on three different nights, and the feud is won. Every
run, win or lose, pays **legacy points** for unlocks, and every win opens the next of
ten **grudge levels**. Play it **solo**, in **local co-op** (a second mushroom joins you)
or **versus** (your friend IS the neighbor), in split screen.

What's in it:
- **Farm and build**: plant, water, harvest, golden flowers, five flower kinds, a watering
  can you refill at the well, sprinklers, five fields, a Town Hall with 5 levels, villagers
  who pay tax and work your fields, huts, homes, an armory, a market, a target range, four
  defenses (turret, barricade, mortar, tesla shroom) and a **build mode** for walls, spike
  traps and mines anywhere on your side.
- **More to do by day**: fish at the pond, forage, take quests and watch flower prices in
  the **town** behind the sign, furnish your house and stash flowers in the chest.
- **Fight**: fists, sword, bow and six guns (pistol to minigun) with mouse or twin-stick
  aim; raid waves of grunts, gunners, bombers and shield bearers; thieves who go for your
  flowers; his huts and sentry to wreck in return; a guard snail; a neighbor who dodges,
  lunges, lobs spore bombs, buys his own upgrades, stomps your flowers and follows you
  indoors; **MEGA BLUE** (and MEGA MOLD) with a new move every blood moon.
- **Arcade spice**: score and multiplier, XP and 51 perk cards, KO launches, power-ups,
  supply drops, a loot goblin, daily goals, night stars and 90 medals. Three save slots.
- **Made to be picked up**: a guided first day and night, a HUD that grows with you, full
  **gamepad** support with matching button prompts, key rebinding, Steam Deck friendly,
  EASY to BRUTAL difficulty, and **6 languages** (English, Español, Português (Brasil),
  Français, Deutsch, Italiano).

Built with **Godot 4.7** (GDScript, GL Compatibility renderer). Every picture is
rendered by Python tools in `tools/`, every sound is synthesized by `tools/make_sounds.py`.
"Shroom Feud" is a working title (decision 0018).

| | |
|---|---|
| ![Your village by day](marketing/screenshots/01_village_day.jpg) | ![Farming and a golden bloom](marketing/screenshots/02_farm_golden.jpg) |
| **Day:** grow the village, put villagers to work | **Farm:** plant, water, harvest (golden blooms pay extra) |
| ![The mushroom shop](marketing/screenshots/04_gun_shop.jpg) | ![A night raid wave](marketing/screenshots/05_night_wave.jpg) |
| **Shop:** six guns, melee, hero, farm and town upgrades | **Night:** raid waves hit your defenses |
| ![Rocket blast](marketing/screenshots/06_rocket_blast.jpg) | ![Blood moon: MEGA BLUE](marketing/screenshots/10_mega_blue.jpg) |
| **Raid back:** blow up his side of the road | **Blood moon:** MEGA BLUE comes for you |

*v0.9 store screenshots (all 10 in `marketing/screenshots/`, made by `tests/shots/v09_store_shots.gd`,
staged with the trailer script).
Screenshots of v0.1 to v0.8 are kept in `docs/screenshots/` for the record; they show the
old name and the old faces. Per-feature look checks come from the scripts in `tests/shots/`.*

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
| Esc | Pause menu (medals, how to play, settings, player 2, save & quit) / close any menu |
| 1 2 3 (4) / mouse | **Level up!** pick a perk card. Arrows / A-D + Enter / Space / E also work once you highlight a card with the keyboard |
| Any key / click | Skip the score tally on the results screen |
| F8 | *Playtest and debug builds:* write a feedback note (it goes into the playtest log) |
| F9 | *Debug builds only:* skip to next day/night phase |

**Gamepad** (Xbox names; PlayStation and Switch pads work the same): left stick / D-pad move, right stick aims,
RT or X attack, A use (hold to repeat), B or LT dodge roll, Y reload, RB / LB next / previous weapon,
BACK Town Hall menu, START pause. In menus: D-pad / stick to move, A select, B back, LB / RB tabs.
**Player 2** joins with A / START on a second pad (or Enter on a shared keyboard: arrows, `.` attack, `/` roll).
Keys can be rebound in Settings > CONTROLS.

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
| Build a playable .exe (full, demo, playtest builds) | [`docs/BUILD_AND_EXPORT.md`](docs/BUILD_AND_EXPORT.md), `tools/export_builds.sh` |
| Translate or fix a translation | [`assets/i18n/`](assets/i18n/) + `python3 tools/i18n.py` (see the top of the file) |
| Steam (achievements, leaderboard, Deck) | [`docs/STEAM.md`](docs/STEAM.md) |
| Read the playtest logs | `python3 tools/playtest_report.py <folder>` |
| Store page, press kit, launch plan, trailer | [`marketing/`](marketing/), `tools/make_trailer.sh` |
| Change runs, legacy unlocks, grudge levels | [`data/game_config.gd`](data/game_config.gd) (v0.9 [RUN] section) + [`docs/swarm/v09-run.md`](docs/swarm/v09-run.md) |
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
│   ├── i18n/              Translations: <language>.json (English is the key)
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
│   ├── farm/              farm_plot/ (soil + spots), crop_spot/ (one plant), v0.10: well/, sprinkler/, farm HUD
│   ├── day/               v0.10: pond + fishing, forage spots
│   ├── home/              v0.10: furniture catalog, flower chest (the red house room)
│   ├── town/              v0.10: the town street, market / quest boards, tinkerer, fortune teller
│   ├── arms/              v0.10: build mode, walls, traps, mines, guard snail, quiver
│   ├── raid/              v0.10: field thieves, field raiders, flower bundles
│   ├── rival/             v0.10: the neighbor's purse and dawn purchases, indoor KO
│   ├── mayhem/            KO launches, coin flights, power-ups, MEGA BLUE boss
│   ├── run/               v0.9: the run (Final Night, strikes, victory), run badge, dawn fireworks
│   ├── coop/              v0.9: player 2 (buddy, versus pilot), split screen, P2 HUD
│   ├── ship/              v0.9: demo ending, F8 feedback box
│   └── ui/                hud/, arcade/, meta/ (medals, results, settings), legacy/, tutorial/, common/ (menu kit, button glyphs), shop_menu/, build_menu/, town_menu/, title_screen/
├── scripts/               Code shared by many scenes
│   ├── autoload/          Global singletons (Boot, Events, Loc, GameState, TimeManager, SaveManager, DisplaySettings, Progress, Arcade, Medals, Audio, Controls, Legacy, Platform, Playtest)
│   ├── components/        Reusable nodes (HealthComponent, CharacterLook, BodyAnimator, ShakeCamera, NightLight)
│   └── utils/             Helpers (Fx juice, Combat hit rules)
├── tests/                 Smoke test, sections/ (one test file per system), shots/ (screenshot scripts)
├── docs/                  All design + technical notes (Godot ignores this folder); docs/swarm/ = build notes per version
├── marketing/             Store page, press kit, launch plan, store art, screenshots (Godot ignores this folder)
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
`user://` folder (save, medals, high score, legacy, settings).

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
