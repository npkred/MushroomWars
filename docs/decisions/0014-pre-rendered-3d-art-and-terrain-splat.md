# 0014. Pre-rendered "3D" art from offline renderers; terrain = tileable textures + splat mask
Date: 2026-12-13    Status: accepted (replaces 0004 for game art)

## Context
The art was cut from the sketch video (0004) or drawn by a placeholder script, at
sketch resolution: soft under the 2x camera and flat. The user asked for "hyper
realistic, extremely detailed" graphics with rage-comic "troll" faces. We have no
3D package, no artist and no asset downloads; Python with numpy, scipy and PIL is
available. The overworld ground was one painted 1920x1080 sketch (+ a mirrored copy
for the west), so it couldn't get more detailed without a bigger painting.

## Decision
- **Offline renderers in `tools/`**, one per stream: `render_characters.py`
  (ray-marched SDF mushrooms), `render_buildings.py` (SDF ray-marcher for buildings,
  trees, props), `render_props.py` (G-buffer "deferred renderer" for farm, items,
  furniture, rooms), `render_terrain.py`, `render_mayhem.py`, `make_medal_art.py`.
  Real normals and surface detail (pores, grain, bark, moss), soft shadows, ambient
  occlusion, sky fill, rim light, specular, a thin near-black outline: the late-90s
  "pre-rendered 3D" look, but every sprite keeps a clean silhouette.
- **One sun for all tools**: key light from the upper left, slightly in front
  (toward the light (-0.45, -0.75, 0.5)), warm; cool sky fill; subtle rim from the
  back right. Mirrored things get their own render (the blue soil bed), not `flip_h`.
- **2x art at scale 0.5**, in new `hd/` folders, bottom-centre anchors. Old PNGs were
  never overwritten, so a stream could switch over file by file.
- **Faces** are painted in face space and wrapped onto the rendered head: original
  rage-comic drawings (smug, rage, pain, KO), never the copyrighted Trollface image.
- **Deterministic and rerunnable**: fixed seeds, byte-identical output, each tool a
  minute or two. The PNGs are build output: change the tool, not the file.
- **Terrain**: instead of a painted background, four tileable 1024x1024 materials
  (grass, dirt, cobble, soil; alpha = height) plus a small splat mask
  (`terrain_mask.png`, 2 world px per texel: road, across-road coordinate, soil,
  ground). One Sprite2D draws the whole overworld with `terrain.gdshader`: it samples
  the materials in world space with anti-tiling, height-blends them by the mask and
  adds ruts, verges, AO, cloud shadows and haze. The mask is derived from the sketch's
  road plus node positions in `overworld.tscn` (soil under plots, lots and doors).
  The sky is procedural too (`overworld_sky.gdshader`).

## Consequences
- Crisp, detailed, consistent art with no external assets; anyone can tweak a
  recipe and rerun. Rendering is slow-ish (minutes, not seconds) but offline.
- Hand-made art (OpenToonz) can still replace any file by keeping its name, size
  and anchor; the next tool run would overwrite it, so drop that object from the tool.
- Layout changes have a step: moving plots, lots, doors or the road means rerunning
  `render_terrain.py mask` and `render_buildings.py --layout` (prop placement).
  `SPOT_CENTERS` now also lives in `render_props.py`.
- The terrain is one canvas item under the whole map: cheap (one draw), but every lamp
  counts toward its 16-light limit (Compatibility renderer). Its textures need mipmaps.
- The old sketch/placeholder PNGs and the v0.5 `sky`/`ground` shaders are unused now
  (listed in `docs/ART_AND_ASSETS.md`), kept until someone deletes them.
