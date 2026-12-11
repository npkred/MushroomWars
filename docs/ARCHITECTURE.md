# Architecture

How the code is put together. If you add a system, signal or folder, update this file.

## Principles
1. **Data and logic are separated.** Numbers: `data/game_config.gd`. Upgrades: `data/upgrades/*.tres`.
2. **Scenes don't reach into each other.** They talk through the `Events` signal
   bus or through groups (`get_first_node_in_group("player")`).
3. **One place per concern.** Upgrade -> stat math only in `GameState`.
   Saving only in `SaveManager`. Clock only in `TimeManager`.
4. **Script next to scene.** `scenes/characters/player/player.tscn` + `player.gd`.

## Autoloads (global singletons), in load order
| Name | File | Job |
|------|------|-----|
| `Events` | `scripts/autoload/events.gd` | Signal bus |
| `GameState` | `scripts/autoload/game_state.gd` | Coins, flowers, day, upgrade levels, derived stats |
| `TimeManager` | `scripts/autoload/time_manager.gd` | Day/night phase + timer |
| `SaveManager` | `scripts/autoload/save_manager.gd` | JSON save/load, autosave at dawn |

## Global classes (`class_name`)
| Class | File | Kind |
|-------|------|------|
| `GameConfig` | `data/game_config.gd` | Constants + `Team` enum |
| `UpgradeData` | `data/upgrades/upgrade_data.gd` | Resource: one upgrade |
| `UpgradeCatalog` | `data/upgrades/upgrade_catalog.gd` | List of all upgrades (lazy-loaded) |
| `HealthComponent` | `scripts/components/health_component.gd` | HP node |
| `Fx` | `scripts/utils/fx.gd` | Tween helpers (hit flash, pop) |
| `Player` | `scenes/characters/player/player.gd` | Red mushroom |
| `Neighbor` | `scenes/characters/neighbor/neighbor.gd` | Blue mushroom AI |
| `House` | `scenes/buildings/house/house.gd` | Both houses (`team` export) |
| `FarmPlot` | `scenes/farm/farm_plot/farm_plot.gd` | Growing flowers |

## Scene tree at runtime
```
root
├── Events / GameState / TimeManager / SaveManager   (autoloads)
└── Main (scenes/main/main.tscn)                      main.gd: tint, game over, F5 save
    ├── Overworld (scenes/world/overworld.tscn)
    │   ├── Background        Sprite2D, z -100
    │   ├── Ground            z -10: things you walk ON
    │   │   └── FarmPlot
    │   └── YSort             y_sort_enabled: things you walk AROUND
    │       ├── Shop, RedHouse, BlueHouse, TownSign
    │       ├── Player
    │       └── Neighbor
    ├── NightTint             CanvasModulate (world only, UI unaffected)
    ├── HUD                   CanvasLayer 1 (process_mode ALWAYS: pause/game over)
    └── ShopMenu              CanvasLayer 5 (process_mode ALWAYS, pauses the tree)
```
Flow: `title_screen.tscn` (main scene in project settings) -> New Game / Continue -> `main.tscn`.

## Signals on the bus (`Events`)
| Signal | Emitted by | Used by |
|--------|------------|---------|
| `coins_changed(amount)` | GameState | HUD, ShopMenu |
| `flowers_changed(amount)` | GameState | HUD, ShopMenu |
| `upgrade_purchased(id, level)` | GameState | House (walls) |
| `day_started(day)` | TimeManager (real phase change only) | House, Neighbor, HUD, SaveManager (autosave) |
| `night_started(day)` | TimeManager | Neighbor, HUD |
| `phase_time_changed(left, length)` | TimeManager every frame | HUD clock bar |
| `player_health_changed(cur, max)` | Player | HUD |
| `player_knocked_out` / `player_respawned` | Player | (free for sounds/effects) |
| `house_health_changed(team, cur, max)` | House | HUD |
| `house_destroyed(team)` | House | Main (RED = game over) |
| `neighbor_knocked_out` | Neighbor | (free for sounds/effects) |
| `show_message(text)` | anyone | HUD toast |
| `interact_prompt_changed(text)` | Player | HUD prompt |
| `open_shop_requested` | Shop | ShopMenu |
| `game_over(reason)` | Main | HUD |
| `game_saved` / `game_loaded` | SaveManager | (free) |

## Groups
| Group | Members | Why |
|-------|---------|-----|
| `player` | Player | Find the player from anywhere |
| `enemy` | Neighbor | Player attacks hit these |
| `red_house` / `blue_house` | House (by team) | AI targets, attack rules |
| `interactable` | Shop, FarmPlot, TownSign | Player's E key. Needs `interact(player)` + `get_interact_prompt()` |
| `saveable` | House x2, FarmPlot | SaveManager. Needs `save_id`, `save_data()`, `load_data()` |

## Physics layers
| # | Name | On it | Notes |
|---|------|-------|-------|
| 1 | world | (nothing yet) | Characters' mask; add walls here later |
| 2 | player | Player | |
| 3 | enemy | Neighbor | Player AttackArea masks this |
| 4 | buildings | Houses | Player AttackArea masks this (raids) |
| 5 | interactables | Shop, FarmPlot, TownSign | Player InteractArea masks this |

## Input actions
`move_left/right/up/down` (WASD + arrows), `interact` (E), `attack` (Space, J),
`pause` (Esc), `quick_save` (F5), `debug_skip_phase` (F9, debug builds only).

## Coordinate conventions
- World = 1920x1080 pixels, origin top-left. Window opens at 1280x720 and scales (`canvas_items`).
- Every world sprite has its origin at the **bottom-centre** (`centered = false`,
  `offset = (-w/2, -h)`), so `position` = where it touches the ground and y-sort just works.
- Characters walk inside `GameConfig.WALK_AREA`.
