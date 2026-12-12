# 0009. Grow the world west (homestead) instead of a new area scene
Date: 2026-12-12    Status: accepted
## Context
More fields, trees and a village needed room. The sketch map (1920x1080) was
full near your house, and a separate "village" scene would stop the day/night
world while you are there (the same problem as interiors, decision 0007).
## Decision
Extend the outdoor world to the west of the shop: `GameConfig.WORLD_RECT` is
now x -1440..1920. The new ground is the sketch background mirrored, so the
road and horizon meet exactly at x = 0. Camera limits and the walk area use
WORLD_RECT / WALK_AREA. Your land (fields, village) is on your side of the map,
the neighbor's camp on his.
## Consequences
No positions in the original map changed. Some coordinates are now negative.
Walking from the village to the neighbor is long (~2000 px), which makes
helpers worth having. Interiors stay at x 2400+ (still outside WORLD_RECT).
