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
is a **blood moon**.

Built with **Godot 4.5** (GDScript, GL Compatibility renderer).

| Day: plant, water, harvest | The neighbor's farm |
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

---

## Quick start

1. Install [Godot 4.5](https://godotengine.org/download) (the standard build, not .NET).
2. Open Godot, click **Import**, and select this folder's `project.godot`.
3. Press **F5** (Run Project).

## Controls

| Key | Action |
|-----|--------|
| WASD / Arrow keys | Move |
| E | Interact: plant, water, harvest, chop trees, build, buy fields, enter/leave buildings, talk to the shopkeeper, nap, loot, read sign, steal (night). **Hold E** to keep going |
| Space / J | Attack with your weapon (night only) |
| Shift / K | Dodge roll (you can't be hit while rolling) |
| M | Mute / unmute sound |
| Q | Switch weapon (fists / sword / bow) |
| F5 (in game) | Quick save |
| F11 | Toggle fullscreen (the game starts fullscreen) |
| Esc | Pause / close shop |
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
| Replace or add art | [`docs/ART_AND_ASSETS.md`](docs/ART_AND_ASSETS.md) |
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
│   ├── sprites/{characters,buildings,farm,environment,ui,weapons,furniture,interiors,village,tools}/
│   ├── audio/{music,sfx}/
│   └── fonts/
├── data/                  Game data: tuning numbers, upgrade, weapon + building definitions
├── scenes/                Every scene, with its script right next to it
│   ├── main/              Play session root (world + HUD + menus)
│   ├── world/             The overworld map, door/ (enter/leave buildings)
│   ├── interiors/         Rooms (shop, both houses) + props/ (shopkeeper, bed, chest)
│   ├── combat/            arrow/
│   ├── village/           build_site/ (lots + huts), blue_camp/ (the neighbor's minions)
│   ├── characters/        player/ (red), neighbor/ (blue), helper/ (both teams' helpers)
│   ├── buildings/         house/, shop/, town_sign/
│   ├── farm/              farm_plot/ (soil + spots), crop_spot/ (one plant)
│   └── ui/                hud/, shop_menu/, build_menu/, title_screen/, game_theme.tres
├── scripts/               Code shared by many scenes
│   ├── autoload/          Global singletons (Events, GameState, TimeManager, SaveManager, DisplaySettings)
│   ├── components/        Reusable nodes (HealthComponent)
│   └── utils/             Helpers (Fx tweens, Combat hit rules)
├── tests/                 Headless smoke test
├── docs/                  All design + technical notes (Godot ignores this folder)
├── reference/             Original sketch video + frames (Godot ignores this folder)
└── tools/                 Helper scripts: sprite extraction, placeholder art, checks (Godot ignores this folder)
```

## Run the checks

```bash
GODOT=/path/to/godot tools/run_checks.sh
```

Boots the game looking for script errors, then runs the headless smoke test
(`tests/smoke_test.gd`). Ends with `All checks passed`.

## Keeping track (so nothing gets forgotten)

- **`CLAUDE.md`**: one-page project memory. Read it first in any new session.
- **`docs/DEVLOG.md`**: add a line every session.
- **`CHANGELOG.md`**: what changed in each version.
- **`docs/decisions/`**: why big choices were made.
- **`docs/ROADMAP.md`**: what's next and known issues.
- **Save file**: the game itself autosaves every dawn (`docs/SAVE_SYSTEM.md`).
