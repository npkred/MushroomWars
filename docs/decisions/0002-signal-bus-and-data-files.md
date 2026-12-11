# 0002. Signal bus + central config + data-driven upgrades
Date: 2026-12-11    Status: accepted
## Context
We want to tweak balance often, and avoid "where was that number again?".
## Decision
- `Events` autoload = signal bus; scenes never hold references to unrelated scenes.
- All numbers in `data/game_config.gd`; upgrades are `UpgradeData` `.tres` files.
- Upgrade-to-stat math only in `GameState` (Derived stats).
## Consequences
Balancing = editing two places. Adding an upgrade needs no UI work (the shop builds
rows automatically). Slight cost: you must keep the signal table in ARCHITECTURE.md current.
