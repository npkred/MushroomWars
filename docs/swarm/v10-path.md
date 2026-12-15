# v0.10 PATH stream: real pathfinding, terrain tiles, old art

Branch `worktree-agent-a5c0063e7c4b151c1`, on top of the groundwork commit `5f792cf`.
Built in "finish fast" mode: the simplest version of each item that works and is tested.
The cuts are listed below.

## What exists

### 1. `Nav` (`scripts/autoload/nav.gd`)
- One `AStarGrid2D` over `GameConfig.WALK_AREA`: 207 x 25 cells of 16 px (`NAV_CELL`).
- Built from whatever solid footprints exist on physics layer 4 (`collision_layer` bit 8) at
  rebuild time: one `intersect_shape` query, no fixed list. Upright boxes are exact; circles,
  convex / concave polygons and turned boxes use their outline; other shapes their bounds.
  Each solid is grown by a walker's feet circle (`NAV_AGENT_RADIUS` 12, `NAV_AGENT_LIFT` 8)
  and every cell it touches is taken.
- Breakable blockers are passable at a cost (`NAV_BREAKABLE_WEIGHT` 12 per cell) instead of
  closing the way. A solid is breakable when its body or a parent (up to 3 levels) is in the
  group `nav_breakable`, or has `is_nav_breakable()` returning true, or is a build lot whose
  building is in `NAV_BREAKABLE_BUILDINGS` (today: `&"barricade"`).
- Rebuilds: requested by `Events.nav_changed`, `building_built`, `building_wrecked`,
  `building_repaired` and `Nav.request_rebuild()`; run 2 physics frames later
  (`NAV_REBUILD_DELAY_FRAMES`: the physics space needs a step to know new bodies), at most once
  a frame. A poll every 0.5 s (`NAV_POLL_SEC`) does the same query and only rebuilds when the
  footprints changed: it catches solids that switch their layer without a signal (camp huts,
  trees, the barricade's own wreck code). Paths are only searched again when the grid changed.
- Rooms (interiors at x 2400 / 3800 / 5200, the town at x 6600): no grid. East of
  `NAV_OVERWORLD_END_X` (2160) `next_point()` answers `to` and `is_walkable()` is true.

Contract (names and meanings kept): `next_point(from, to)`, `is_walkable(pos)`,
`nearest_walkable(pos)`, `request_rebuild()`.
Added: `next_point_for(walker, to)` (the same answer, with a cached path per walker: what the
steering functions call), `find_path(from, to)`, `get_version()`, `debug_grid()`, the signal
`rebuilt`, the counters `last_rebuild_usec` and `searches`.

### 2. Walkers
Only the body of the steering function changed in each file; signatures, speeds, clamps, the
raider's ENTER -> FIGHT switch and its own separation are as before:
`Neighbor._move_toward()` (MEGA BLUE walks through it too), `Helper._move_to()` (helpers and
minions), `Raider._move_to()`, `Villager._move_to()`. Each asks
`Nav.next_point_for(self, target)` and walks toward the answer.

Per walker Nav keeps a plan: a straight line while the line is clear (checked again every
12 frames), else an A* path that is followed with look-ahead (skips to the furthest of the next
12 points in a clear straight line, every 5 frames). A path is searched again only when the grid
changed, the target moved more than 20% of the remaining distance, or the walker is stuck.
Searches are limited per physics frame (`NAV_SEARCH_BUDGET`); a walker over the budget keeps its
old way for a frame. A walker that makes no progress first gets a new search, then slides along
its blocker for 0.6 s (this replaces the old "detour upward" code). Pressing a breakable wall on
the path does not count as stuck: the attacker stays at the wall.

### 3. Terrain tiles (`scenes/world/atmosphere/terrain.gd`)
At runtime the ground is 16 sprites (8 x 2 tiles of 210 x 190 mask texels = 420 x 380 world px,
`GameConfig.TERRAIN_TILE`): the `Terrain` node shows the first tile, child sprites the others,
all with the same texture and material and a region each. The shader is unchanged (it works in
world space and reads the mask with the full-texture UV). A light now counts toward the
16-lights-per-item limit of the tiles it touches only.

### 4. Old art
30 PNGs and 2 shaders deleted in their own commit, with their `.import` / `.uid` files. Proof:
no script, scene, resource, `project.godot` or test names their path, their file name outside
`hd/`, or their resource uid; the Python tools only write some of them and never read one. The
list is in `docs/ART_AND_ASSETS.md` ("Deleted in v0.10"). After the delete: `--import` clean,
the gate passes. Kept: `environment/overworld_background.png` and `_west.png`
(`make_placeholder_art.py` reads them) and everything in `reference/`.

## Files
- `scripts/autoload/nav.gd` (rewritten), `data/game_config.gd` (constants below the PATH marker).
- `scenes/characters/neighbor/neighbor.gd`, `scenes/characters/helper/helper.gd`,
  `scenes/characters/raider/raider.gd`, `scenes/village/villager/villager.gd`: steering body only.
- `scenes/world/atmosphere/terrain.gd` (`_make_tiles()`).
- `tests/sections/11_path.gd`, `tests/shots/v10_path.gd`, `docs/ART_AND_ASSETS.md` (old-art part).
- No new signal, no save change, no change to `project.godot` or any scene file.

## Numbers
Benchmark: headless, `--fixed-fps 60`, 1500 frames of a night with 12 lots built (3 barricades),
20 raiders kept alive walking in from the east, plus minions and villagers (34 walkers).
Wall time per frame, no rendering. The machine was shared with other streams, so runs differ
by about 0.2 ms.

| | mean | p95 | runs |
|---|---|---|---|
| before (`5f792cf`) | 1.41 to 1.71 ms (about 1.6) | 2.6 to 4.6 ms | 7 |
| after | 1.81 to 2.39 ms (about 2.0) | 3.3 to 6.1 ms | 5 |

So the headless frame got about 0.4 ms slower in this benchmark. What I know about it:
- Nav itself takes 0.08 ms per physics frame (5.2 usec per `next_point_for` call, about 15 calls
  a frame; 151 path searches in 1500 frames, 2.0 ms in total; 6600 line checks).
- With Nav switched off in the same build (`next_point_for` returns `to` at once) the frame is
  not faster (1.92 and 2.32 ms), so the rest is not path computation.
- The old code with only the terrain tiles added measured 1.67 and 1.80 ms.
- I did not trace the rest (cut). With real paths more raiders reach their targets and fight,
  which is the likely part; the benchmark does not prove it.
- Worst rebuild (query + all cells + apply, village built, about 60 solids): 0.46 to 0.50 ms.
  The poll that finds nothing changed does only the query and a hash.
- Terrain, same views before and after (1920 x 1080, frame-counted): by day and on a night with
  no lot built the mean pixel difference is 0.00 to 0.09 of 255, the same as two runs of the old
  code (0.00 to 0.13: butterflies, particles). With all 12 lots lit (22 lights) the ground tiles
  near the village are brighter (mean of a tile +2.8 to +4.4 of 255, none darker): the lights
  the single sprite dropped are now drawn.

## Tests
- `tests/sections/11_path.gd`: grid from the footprints, `is_walkable` / `nearest_walkable` /
  `next_point` / `find_path`, rooms answer `to`; the neighbor, a helper and a raider walk around
  the red house; a raider and a helper go through a gap in a new wall (rebuild on
  `Events.nav_changed`, one rebuild for many requests); a solid wall across the whole area (path
  ends on the near side); a `nav_breakable` wall (path goes through it, the raider ends up at the
  wall and walks on when it is gone); a round solid; a hut built and a barricade wrecked.
- `tests/shots/v10_path.gd`: the grid (red solid, orange breakable) and five paths over the
  world, and the lit village at night.

## Cut (not built)
- Separation between walkers: only raiders have it (their own old code). Helpers, minions and
  villagers can still stand on the same spot.
- Rooms have no grid (straight lines inside, as before).
- No second grid for MEGA BLUE's bigger body: he walks the normal grid and relies on sliding
  and the stuck handling.
- No helper that tells a walker which wall it is pressing (`blocker_ahead`): a walker's own
  slide collision gives the collider.
- No area-aware clamp for the neighbor: `_move_toward()` still clamps to `WALK_AREA`.
- The stateless `next_point(from, to)` is not budgeted (it has a 256-entry path cache instead).
- The measurements above are one benchmark and one screenshot comparison, no tooling kept.
- The now unused `_detour*` variables and `DETOUR_SEC` constants stay in the four walker
  scripts (outside the function bodies I was allowed to change).

## Gotchas
- New solid anywhere: put it on physics layer 4 and emit `Events.nav_changed`. Nothing else.
  Without the signal the poll finds it within 0.5 s.
- Walls and other blockers that attackers should break through: group `nav_breakable` (on the
  body or up to 3 parents) or `is_nav_breakable()`.
- A rebuild is never in the frame of the request: tests wait 3 physics frames after changing
  solids before asking Nav (`await t.physics_frame`), also after `t.new_game()`.
- By day the WaveDirector sends raiders home with `collision_mask = 0`: a test that walks a
  raider by day sets the mask back to 9.
- Rerunning `make_placeholder_art.py` or `extract_sprites_from_sketch.py` brings deleted art back.
- `tools/render_terrain.py` line 835 still names the deleted `sky.gdshader` in a comment.

## Found, not fixed (not my file)
`scenes/village/defenses/spore_turret.gd` line 107: `_target_ok(target, ...)` takes a typed
`Node2D`. When the turret's target is freed in the same frame (a bomber that blows up), the call
is a SCRIPT ERROR every physics frame and the turret stops for the rest of the night
(`target = null` is never reached). It was in the code before; it shows now because raiders
reach the defenses (498 errors in one benchmark run with a turret built). Fix: check
`is_instance_valid(target)` first. `mortar.gd` holds a typed `target` the same way.

## Merge
1. The four walker scripts: if RIVAL, RAID, ARMS or SAVE changed the same function, keep the
   `Nav.next_point_for(self, target)` body and put their change around it. The `_detour` code
   must not come back.
2. ARMS walls: join `nav_breakable`, emit `Events.nav_changed` when placed or removed.
   DAY's pond and RAID's huts need nothing but the layer and the signal.
3. Fix the turret line above (the gate fails on any SCRIPT ERROR).
4. Docs the lead owns: one line each in `CHANGELOG.md` and `docs/DEVLOG.md`; `CLAUDE.md` gotchas
   (the first two points of "Gotchas" above, and "the ground is tiles: children of `Terrain`");
   `ARCHITECTURE.md` (Nav, group `nav_breakable`).
5. After the merge run `--import` once (deleted art) and the gate.
