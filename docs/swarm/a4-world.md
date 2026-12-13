# Stream A4 World (v0.6): terrain, sky, grass, light

Branch `swarm/a4-world`. The overworld no longer draws the hand-drawn sketch
background: the ground is a shader-blended, tileable, pre-rendered terrain, the
sky is a full procedural landscape, the grass mesh is denser and more natural,
and every time of day has its own colour grading.

## What you see
- **Ground** (`Overworld/Terrain`): lush meadow grass (individual blades,
  clover, plantain/dandelion rosettes, daisies, buttercups, speedwell), a dirt
  road with two wheel ruts, a patchy grass crown and verges, a **cobbled street**
  through the village (x ~ -60..1080, ragged ends where the setts give way to
  dirt), packed soil aprons under farm plots, build lots, house/shop doors and
  the town sign, little foot paths from the doors to the road. Macro colour
  variation (sunny rises, damp dark hollows), slow cloud shadows, wind gusts
  brightening the grass, foreshortening + haze toward the horizon, a soft
  grassy lip and AO along road edges.
- **Sky** (`Atmosphere`, layer -1): gradient + sun glow, sun disc, two rows of
  lit cumulus (bright tops, flat grey bellies, silver linings near the sun),
  thin cirrus, god rays through cloud gaps at dusk/dawn, two ranges of blue
  mountains (sunlit faces, snow caps on the high peaks), forested hills and a
  near tree line (broadleaf crowns + conifers), horizon haze. Night: stars (2
  layers, twinkle), milky way, moon with maria, halo and ring, moonlit clouds.
  Blood moon: red moon + halo, crimson clouds, red land.
- **Grass tufts** (`Overworld/GrassField`, still ONE mesh draw): ~10k tufts of
  5-9 tapered blades, seed stalks, 640 small flowers with petals; clumpy,
  colour-varied, smaller toward the horizon, sway + flutter + gusts (same noise
  as the terrain shader), hazed into the horizon like the ground. Kept off the
  road / soil using the terrain mask and off the plots.
- **Light & grading**: `Main/NightTint` colour comes from `WorldMood.tint()`
  (warm day, golden dusk/dawn, moonlit blue night, red blood moon). ScreenFx
  creates a `WorldEnvironment` ("Grading") with saturation/contrast adjustment
  and glow per mood, plus warm light rays from the sun over the screen at
  dusk/dawn (vignette shader). Hurt pulse and blood-moon rim unchanged.

## How it works
- `tools/render_terrain.py` (numpy/scipy/PIL, deterministic, ~1 min):
  `python3 tools/render_terrain.py [mask grass dirt cobble soil clouds]`.
  - `mask`: from `overworld_ground*.png` (the sketch) + node positions parsed from
    `overworld.tscn` -> `assets/sprites/terrain/terrain_mask.png` (1680x380,
    2 world px per texel, covers x -1440..1920, y 320..1080).
    Channels: **R road, G across-the-road coordinate ((v+0.25)/1.5), B packed
    soil, A ground (0 = sky/above the meadow crest)**.
  - `grass`/`dirt`/`cobble`/`soil`: 1024x1024 tileable RGBA (alpha = height),
    painted at 2x density (512 world px per tile), with height-field lighting
    from the project light direction, cavity AO and short cast shadows.
  - `clouds`: `cloud_noise.png` 512x512 tileable (R billow, G detail, B wispy,
    A puffs), used by the sky, terrain macro variation and grass gusts.
- `assets/shaders/terrain.gdshader`: one pass over one Sprite2D (the mask
  texture scaled x2). Samples the 4 materials in WORLD space with anti-tiling
  (random tile offsets blended by height), height-blends them by the mask, adds
  ruts / cobble section / verges / AO / cloud shadows / haze. Its `light()`
  makes PointLight2D lamps light the ground (brighter on blade tips).
- `assets/shaders/overworld_sky.gdshader`: all of the sky is computed per pixel
  from its world position (`cam_rect`), so layers scroll with parallax. Cumulus
  = a smooth-min distance field of puffs per cloud cell (cheap early-outs);
  lighting = how fast the field is left stepping toward the light. Mountains =
  ridged 1D value noise (no seams in the face shading).
- `scenes/world/atmosphere/world_mood.gd` (`WorldMood`, static): darkness,
  sunset (golden hour 0..1), dawn?, blood (0..1), the world tint, sun and moon
  positions. One place for "what does the light look like now".
- `scenes/world/atmosphere/atmosphere.gd`: sky palette (`sky_colors()`,
  `horizon_color()` = also the ground haze), sky layer (only covers the screen
  above world y 470; hidden indoors), pollen/fireflies/butterflies as before.
- `scenes/world/atmosphere/terrain.gd` (`Terrain`, Sprite2D): feeds darkness +
  haze colour to the shader; static mask queries for other scripts.

## API other streams can use
- `Terrain.sample(world_pos) -> Color` (r road, g across road, b soil, a ground).
- `Terrain.is_open_grass(world_pos) -> bool` (no road, no soil, below the crest).
  **A2 prop scatter**: use this to keep props off the road and soil.
- `WorldMood.darkness() / sunset() / blood() / is_dawn() / tint() /
  sun_position(cam_rect) / moon_position(cam_rect)`.
- `Atmosphere.make_sky_material(darkness=0.28, sunset=0.95, sun_pos) -> ShaderMaterial`:
  the overworld sky for other screens (e.g. the title). Set `cam_rect` to pan.
- `ScreenFx.get_grading_environment()` (the WorldEnvironment's Environment).

## Numbers (`data/game_config.gd`, A4 section)
`GRADE_DAY_TINT`, `GRADE_DUSK_TINT`, `GRADE_NIGHT_TINT`, `GRADE_BLOOD_TINT`
(world tint), `GRADE_DAY/DUSK/NIGHT/BLOOD/INDOORS` = Vector4(saturation,
contrast, glow_intensity, glow_threshold). The old `DAY_TINT`, `NIGHT_TINT`,
`DUSK_TINT`, `BLOOD_MOON_TINT` constants are now **unused** (left in place
because they're outside my section; the lead may delete them).

## Files
New: `tools/render_terrain.py`, `assets/sprites/terrain/*` (+ `.import`),
`assets/shaders/terrain.gdshader`, `assets/shaders/overworld_sky.gdshader`,
`scenes/world/atmosphere/terrain.gd`, `scenes/world/atmosphere/world_mood.gd`,
`tests/sections/40_world.gd`, `tests/shots/a4_world.gd` (+ `.uid` files).
Changed: `assets/shaders/grass.gdshader`, `assets/shaders/vignette.gdshader`
(premultiplied alpha + dusk rays; same look when `rays` = 0, title still OK),
`scenes/world/atmosphere/atmosphere.gd`, `scenes/world/decor/grass_field.gd`,
`scenes/world/overworld.tscn` (Background/BackgroundWest nodes removed, Terrain
node added), `scenes/main/main.gd` (`_compute_tint()` -> `WorldMood.tint()`),
`scenes/main/screen_fx.gd`, `data/game_config.gd` (A4 section only).
Unchanged on purpose: `assets/shaders/sky.gdshader` and `ground.gdshader` (the
v0.5 ones; only the title screen uses them now), the sketch PNGs
`assets/sprites/environment/overworld_ground*.png` (title + mask source).

## Gotchas (for CLAUDE.md)
- The overworld ground is `Overworld/Terrain` + `terrain.gdshader`; the sketch
  background is no longer drawn. If farm plots, build lots, doors or the road
  move, re-run `python3 tools/render_terrain.py mask` (soil aprons + footpaths
  are baked into the mask from `overworld.tscn` positions). `MASK_ORIGIN` /
  `MASK_SCALE` exist in both `terrain.gd` and the tool: keep them in sync.
- Terrain textures need `mipmaps/generate=true` in their `.import` (set; Godot
  keeps it), or the far meadow shimmers.
- `ScreenFx` owns the only `WorldEnvironment` (canvas background mode,
  `background_canvas_max_layer = 2`): glow/grading touch the world, sky and
  screen fx but NOT the HUD (layer 3) or anything above. Don't add another
  WorldEnvironment to the main scene.
- `CanvasModulate` (NightTint) multiplies after the shaders; `Terrain` divides
  the tint out of the haze colour so the far meadow meets the sky seamlessly.
- `GrassField` caches its mesh in a static var (built once per run), so
  new games / tests don't rebuild it.
- Max 16 lights per canvas item still applies: the Terrain is ONE canvas item
  covering the whole overworld, so all lamps hit it.
- Cyan/light fringes around some house/plot sprites at night are edge bleed in
  the sketch-extracted sprites (A2/A3 art), not the terrain.

## Merge notes for the lead
- `overworld.tscn`: I removed `Background` and `BackgroundWest` (and their
  ext_resources) and added `Terrain`. Nothing in code referenced them (grep);
  if another branch adds a reference, point it at `Terrain`.
- Title screen (B2): it still uses the legacy `sky.gdshader` + `ground.gdshader`
  and looks exactly like v0.5. To get the new sky there:
  `%Sky.material = Atmosphere.make_sky_material()` and keep updating
  `cam_rect` (move `sun_pos` with it, it's in world coordinates).
- Docs to update: CHANGELOG/DEVLOG (terrain, sky, grass, grading), ARCHITECTURE
  (Terrain node, WorldMood, ScreenFx WorldEnvironment), CLAUDE.md gotchas
  above. A decision record would fit: "Overworld ground = pre-rendered
  tileable materials + splat-mask shader, not painted backgrounds".
- No new signals, no save changes, no project.godot changes.

## Tests / screenshots
- `tests/sections/40_world.gd`: terrain node + shader + textures + mask
  queries (road / meadow / horizon / soil under a plot), grass mesh built and
  dense, sky bright by day and dark at night, ground darkness, blue night tint
  applied to NightTint, grading env with glow, sky hidden indoors and back
  outdoors, `make_sky_material()`.
- Screenshots: `xvfb-run -a -s "-screen 0 1920x1080x24" $GODOT --rendering-driver opengl3 --path . -s res://tests/shots/a4_world.gd -- <outdir> [name filter]`
  (22 shots: wide day east/west, sky, road, homestead, houses, dusk, night,
  dawn, blood moon, HUD, interior).
