# Mushroom Wars

> Farm by day. Fight by night.

You are a **red mushroom**. Next door lives an **evil blue mushroom**.
During the **day** you grow flowers and sell them at the shop for coins, then
spend those coins on upgrades for your **house**, your **farm** and yourself.
At **night** the neighbor comes to wreck your house. Defend it, and raid
his house for bonus coins.

Built with **Godot 4.5** (GDScript, GL Compatibility renderer).

| Day: farming | Night: the neighbor attacks |
|---|---|
| ![day](docs/screenshots/02_day_farming.png) | ![night](docs/screenshots/03_night_neighbor_attacks.png) |
| ![title](docs/screenshots/01_title.png) | ![shop](docs/screenshots/04_shop.png) |

---

## Quick start

1. Install [Godot 4.5](https://godotengine.org/download) (the standard build, not .NET).
2. Open Godot, click **Import**, and select this folder's `project.godot`.
3. Press **F5** (Run Project).

## Controls

| Key | Action |
|-----|--------|
| WASD / Arrow keys | Move |
| E | Interact (plant, harvest, open shop, read sign) |
| Space / J | Attack (does damage at night) |
| F5 (in game) | Quick save |
| Esc | Pause / close shop |
| F9 | *Debug builds only:* skip to next day/night phase |

## Where is everything?

| I want to... | Look in |
|--------------|---------|
| Understand the game idea | [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md) |
| See how the code fits together | [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) |
| Change a number (HP, prices, day length) | [`data/game_config.gd`](data/game_config.gd) + [`docs/BALANCING.md`](docs/BALANCING.md) |
| Add/edit an upgrade | [`data/upgrades/`](data/upgrades/) + [`docs/HOW_TO.md`](docs/HOW_TO.md) |
| Replace or add art | [`docs/ART_AND_ASSETS.md`](docs/ART_AND_ASSETS.md) |
| Know how saving works | [`docs/SAVE_SYSTEM.md`](docs/SAVE_SYSTEM.md) |
| Build a playable .exe | [`docs/BUILD_AND_EXPORT.md`](docs/BUILD_AND_EXPORT.md) |
| See what's next | [`docs/ROADMAP.md`](docs/ROADMAP.md) |
| See what changed | [`CHANGELOG.md`](CHANGELOG.md) and [`docs/DEVLOG.md`](docs/DEVLOG.md) |
| Remember why we did something | [`docs/decisions/`](docs/decisions/) |

## Folder layout

```
MushroomWars/
├── project.godot          Godot project settings (autoloads, input map, window)
├── assets/                Final art, audio, fonts used by the game
│   ├── sprites/{characters,buildings,farm,environment,ui}/
│   ├── audio/{music,sfx}/
│   └── fonts/
├── data/                  Game data: tuning numbers + upgrade definitions
├── scenes/                Every scene, with its script right next to it
│   ├── main/              Play session root (world + HUD + menus)
│   ├── world/             The overworld map
│   ├── characters/        player/ (red) and neighbor/ (blue)
│   ├── buildings/         house/, shop/, town_sign/
│   ├── farm/              farm_plot/
│   └── ui/                hud/, shop_menu/, title_screen/, game_theme.tres
├── scripts/               Code shared by many scenes
│   ├── autoload/          Global singletons (Events, GameState, TimeManager, SaveManager)
│   ├── components/        Reusable nodes (HealthComponent)
│   └── utils/             Helpers (Fx tweens)
├── tests/                 Headless smoke test
├── docs/                  All design + technical notes (Godot ignores this folder)
├── reference/             Original sketch video + frames (Godot ignores this folder)
└── tools/                 Helper scripts, e.g. sprite extraction (Godot ignores this folder)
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
