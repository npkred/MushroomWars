# Making art in OpenToonz for Mushroom Wars

How to draw and export assets so they drop straight into the game (or so
Claude can turn them into game assets for you with no guessing).

## TL;DR
1. One scene for the whole world: **1920x1080 camera, 24 fps**, exactly like the sketch video.
2. **One asset per column** (house, player walk, plot, ...). Keep everything where it
   sits in the world, so positions carry over automatically.
3. Render **PNG sequences with alpha (transparent background)**, one asset at a time,
   into `art_source/exports/<asset_name>/`.
4. Commit them (or zip and upload them in the chat) and say "import the new art".
   Each one gets cropped, keeps its position, and is wired into the game.

## 1. Scene setup (do this once)
- **Xsheet > Scene Settings**: Frame rate **24**. Camera **1920x1080** (16:9).
- **Draw everything 2x bigger than the sketch if you can.** The game camera now
  zooms in 2x (`GameConfig.CAMERA_ZOOM`), so art drawn at sketch size gets
  stretched and looks soft. Option A (simplest): keep drawing at 1920x1080 sketch
  scale; it works but is slightly blurry. Option B (sharper): use a **3840x2160**
  camera and draw at double size. Tell Claude and the sprites get imported at 0.5 scale.
- Keep your current style: thick black outlines, flat fills, no gradients.
  Use one shared **Studio Palette** called `MushroomWars`:

| Name | Hex | Used for |
|------|-----|----------|
| Outline | `#000000` | all lines |
| Grass | `#5FDF60` | ground |
| Sky | `#1EDEAC` | sky |
| Road | `#4C4C4C` | road, stems |
| Red cap | `#C02C34` | your house, you, shop |
| Blue cap | `#0018E8` | neighbor's house, neighbor |
| Cap spots | `#A9C6BA` | mushroom spots |
| Door | `#686053` | doors |
| Wood / skin | `#C09420` | house walls, mushroom faces, sign |
| Soil | `#A2755E` | farm plots |

Using the exact same colours lets the tool key out the grass/sky automatically,
and recolour things (red flowers to blue ones, for example).

## 2. Columns (levels)
One column = one game asset. Suggested names (also the export folder names):

| Column / level | Frames | Notes |
|----------------|--------|-------|
| `background_sky`, `background_hills`, `background_grass`, `road` | 1 each | Separate layers allow parallax later |
| `shop`, `house_red`, `house_blue`, `town_sign` | 1 (+ damaged versions) | e.g. `house_red_damaged`, `house_red_destroyed` |
| `red_mushroom_idle` / `_walk` / `_attack` / `_hurt` | idle 2-4, walk 4-8, attack 3-5, hurt 2 | Draw facing **right**; the game flips for left |
| `blue_mushroom_*` | same set | |
| `farm_plot_soil` | 1 | Empty soil only |
| `farm_plot_stage_1..5` | 1 each | **Same position every frame** (that's why the sketch frames lined up perfectly) |
| `water_drop`, `spore_puff`, `coin`, `flower_icon` | 1-6 | Effects and UI icons |
| `sword`, `bow`, `arrow` | 1 each (+ `bow_drawn`) | Separate scene, draw **pointing right**, handle/grip at the left. 2x size: sword ~120x40, bow ~60x120 |
| `shop_interior`, `house_interior_red`, `house_interior_blue` | 1 each | Separate 1920x1080 scene per room (= 960x540 in game at 2x). Walls to ~y 460, floor below, door gap at the bottom centre. No furniture in it |
| `bed_red`, `bed_blue`, `table`, `counter`, `chest_closed`, `chest_open`, `plant_pot` | 1 each | Furniture, drawn at 2x inside the room scene so sizes match |
| `shopkeeper_idle` | 2-4 | Same size as the mushrooms |
| `tree`, `stump`, `tree_fall` | 1, 1, 4-6 | 2x size (~240x320); trunk base at the bottom centre |
| `hut_farmhand`, `hut_woodcutter`, `hut_guard`, `hut_blue`, `market_stall`, `build_site`, `field_sign` | 1 each | 2x size, ~300x300 for huts |
| `helper_red_*`, `helper_blue_*` (idle, walk, work) | like the mushrooms | Slightly smaller mushrooms (game shows them at 75%) |
| `watering_can`, `axe`, `spear`, `club` | 1 each | Pointing **right**, handle at the left, 2x size |

Rules that make import painless:
- **Don't move the camera** between frames or assets. Position = position in the world.
- Characters: draw the **feet on the same baseline** in every frame (onion skin
  helps), so walking doesn't jitter.
- Leave the grass/sky out of asset columns (transparent). If you do draw a
  background behind them, use the exact Grass/Sky colours above.

## 3. Exporting
**Render > Output Settings**:
- *Save in*: `.../MushroomWars/art_source/exports/<asset_name>/`
- *Name*: `<asset_name>` and *Format*: **PNG**. In Options, enable the **alpha
  channel** (32-bit / RGBA). Without it the background is not transparent.
- *Camera*: the 1920x1080 scene camera. *Shrink*: 1. *Frames*: only that asset's range.
- Hide (camera-stand toggle off) every column except the one you export, then **Render**.

Result: `art_source/exports/red_mushroom_walk/red_mushroom_walk.0001.png`, `.0002.png`, ...

*Alternative:* the **Spritesheet** output format, if your OpenToonz version has it,
packs frames into one sheet. PNG sequences are still preferred: they keep the
world position, which a trimmed sheet loses.

*Avoid* MP4 for final art. It works for sketches (that's how v0.1 was made), but
it has no transparency and compression smears the lines.

## 4. Getting it into the game
- **With Claude:** commit `art_source/exports/...` (or upload a zip) and ask
  "import the new art". Claude crops each asset the same way
  `tools/extract_sprites_from_sketch.py` does, keeps its world position
  (`reference/sprite_positions.json`), saves it to `assets/sprites/` and hooks it
  up in the scenes (AnimatedSprite2D for multi-frame assets).
- **By hand:** crop the PNG, put it in `assets/sprites/<category>/`, and set the
  Sprite2D `offset` to `(-width/2, -height)` (bottom-centre anchor, see ARCHITECTURE.md).
  For animations: Sprite2D -> **AnimatedSprite2D**, then add the frames in the SpriteFrames panel.

## Checklist for each new asset
- [ ] Drawn on the shared 1920x1080 (or 3840x2160) camera, in its world position
- [ ] Own column, named like the table above
- [ ] Palette colours used
- [ ] Rendered as a transparent PNG sequence into `art_source/exports/<name>/`
- [ ] Noted in `docs/ART_AND_ASSETS.md` ("Wanted next" -> inventory)
