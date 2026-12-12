# 0010. One Helper class for both teams; the neighbor hires to match you
Date: 2026-12-12    Status: accepted
## Context
The player wanted mushroom helpers and to slowly automate a village, and the
enemy should be able to hire helpers too.
## Decision
- Buildings are data (`BuildingData`, `data/buildings/`); `GameState.village`
  maps build lot -> building and is the only thing saved. Helpers are spawned
  from it (BuildSite) and are not saved themselves.
- One `Helper` class with a `team` and a `job` (FARMER, WOODCUTTER, GUARD,
  MINION). The neighbor's minions are the same class on the BLUE team, in the
  `enemy` group, so every existing attack (melee, arrows, guards) works on them.
- He hires at dawn: `GameState.get_neighbor_helper_count()` = one per helper of
  yours, at least one every 3 days, max 3. Minions are re-hired from that
  formula after loading.
## Consequences
Automation has a cost: each helper you hire gives him a minion the next night,
so guards matter. Adding a job = one enum value + one branch in Helper.
Helpers use the neighbor's cheap steering (no pathfinding) to keep it simple.
