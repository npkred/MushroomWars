# A3: farm, items and interiors (v0.6 swarm notes)

Everything here is pre-rendered by **`tools/render_props.py`**, a small numpy
"deferred renderer": analytic primitives (ellipsoids, tubes along 3D polylines,
bevelled slabs, height fields, parametric surfaces) are splatted into a G-buffer
(depth, normal, albedo, spec, metal, translucency...) at 2-4x supersampling, then
lit with the brief's rig: warm key from the upper left, sky fill, ground bounce,
SSAO, screen-space contact shadows, Blinn-Phong spec, Fresnel env reflections
(metals get a contrasty sky/ground env), rim light and back-light translucency
for leaves and petals, then downsampled, outlined (#120A06-ish) and saved at 2x.
Deterministic (fixed seeds); a full run takes about 2 minutes:

    python3 tools/render_props.py                 # everything
    python3 tools/render_props.py soil plants     # groups: soil plants items furniture rooms

The rooms group also prints the positions of the room overlays (`layout ...`),
which are copied into the interior scenes (see "Interiors").

## Farm
- `assets/sprites/farm/hd/soil.png` + `soil_mirrored.png` (444x238): the raised
  bed: four tilled rows (capsule beds smooth-unioned into one plot), clods
  (Worley cells), crumbs, pebbles, straw, ~380 grass blades around the edge,
  contact shadow. The blue plot gets its own mirrored *render* instead of
  `flip_h`, so the light still comes from the upper left. Shown at scale 0.5 with
  offset (-222, -214) (bottom-centre anchor of the old 198x95 frame + 12px pad).
- Per spot (`CropSpot` children, all scale 0.5, anchored at the spot centre):
  - `Hill`: `hill_dry.png` (48x28): the planting mound, shown while planted.
  - `Wet`: `wet_<i>.png` / `wet_mirrored_<i>.png` (88x56): a feathered crop of
    the *wet* soil render around spot i (darker, saturated, broad sheen, little
    puddles in the furrows) + the wet hill. Its alpha follows the water meter
    (`WET_ALPHA_LOW..WET_ALPHA_FULL`, eased), so watered soil visibly darkens and
    dries out again. Lined up per spot index, so **`SPOT_CENTERS` now lives in 3
    places**: `farm_plot.gd`, `tools/extract_sprites_from_sketch.py` and `render_props.py`.
  - `PlantSprite`: `plant_<red|blue>_<stage 1..5>_<variant 0..2>.png` (80x100,
    anchor (40, 90)): 1 seeds in a dibbled hole, 2 sprout with cotyledons,
    3 leafy rosette, 4 buds, 5 three open flowers (cupped petals with veins,
    translucency, stamens). `plant_gold_5_<v>.png`: metallic gold bloom with
    glints for golden flowers (the sparkle fx node stays on top). The variant
    is picked from the spot index + plot position (`PLANT_VARIANTS = 3`).
- `crop_spot.gd`: visuals only. Kept every gameplay path, save field, signal,
  hold-E, sway, tag, meter, highlight, the golden `coin_burst` emit. New
  helpers for tests: `get_plant_colour()`, `looks_wet()`, static
  `get_plant_texture()` (cached). The old wet circle in `_draw()` is gone.
- `farm_plot.gd/.tscn`: HD soil texture (mirrored one for the blue plot, no
  `flip_h`), `Spots.y_sort_enabled = true` so tall blooms overlap correctly.
  Extra fields (Field2..5) reuse the same scene, so they get it all.
- The old `crops_*_atlas.png` and `farm_plot_empty.png` are no longer referenced by the
  farm scenes (kept on disk; the lead can delete them).

## Items
Same sizes and pivots as the old placeholders, so `player.gd` maths still fits:
- `weapons/hd/sword.png` 120x40 (pommel x 6, grip 9..27, guard x 31, blade to
  x 117, centre line y 20), `bow.png` 60x120 (string at x ~11, grip x ~46),
  `arrow.png` 100x24 (tip right).
- Icons 128x128 (diagonal, with a soft drop shadow): `sword_icon.png`,
  `bow_icon.png`, `fists_icon.png`. The HUD/shop TextureRects keep aspect.
- Tools (pointing right, grip at the left): `tools/hd/watering_can.png` 90x64,
  `axe.png` 100x48, `spear.png` 140x24, `club.png` 90x36.
- `data/weapons/{sword,bow,fists}.tres`: only the `held_texture`/`icon` ext
  resources now point at the HD files.

## Furniture (`furniture/hd/`, same 3/4 lighting)
`bed_red.png` / `bed_blue.png` 420x250 (patchwork quilts; the blue one has
stars), `table.png` (bread, vase of poppies, mug) / `table_blue.png` (map with
a red X, dagger, candle) 300x210, `chest_closed.png` / `chest_open.png` 180x150
(heap of coins), `counter.png` **620x270** (taller than the old 210: offset is
now (-310, -270); scale, seed jar, coins, poppies, cash register; the middle
stays clear for the shopkeeper), `plant_pot.png` **140x200** (offset
(-70, -200)), new `barrel.png` 120x150 and `seed_sack.png` 110x110.

## Interiors
- Backgrounds `interiors/hd/{house_red,house_blue,shop}.png` (1920x1080, scale
  0.5): gill ceiling, beam with iron brackets, wallpaper (red: little mushroom
  motif; blue: pinstripes + damp stains + cobwebs; shop: log planks), chair
  rail, wainscot, baseboard, plank floor (per-row plank lengths, grain, tone
  variation, nails, worn path), AO in the corners, vignette, exit gap with a
  threshold at the bottom centre. Wall props are rendered with the same rig and
  cast soft shadows onto the wall: round windows with curtains (day view baked
  in), shelves with glass jars / potted flowers / seed packets / trophies,
  fireplace (stone, logs, embers, mantel decor), pendulum clock, painting,
  bookcase, corkboard of the neighbor's evil plans, WANTED poster of you, hanging
  SHOP sign, lanterns, weapon rack (sword, bow, shield with price tags), rugs
  (braided, target, runner), WELCOME mat.
- Time of day (new, `interior.gd`, every node optional, found by name):
  - `NightShade`: ColorRect with a multiply material, z 40, white by day,
    `NIGHT_SHADE` at full darkness (from `TimeManager.get_darkness()`).
  - `WindowNight`: night view (stars + moon) in the window glass, alpha = darkness.
  - `Sunbeam`: additive light shaft + window-shaped patch on the floor, fades out at night.
  - `Fire`: 8-frame flame strip (`fire_strip.png`; the neighbor gets evil green
    `fire_strip_green.png`), `FIRE_FPS`.
  - `Glow*` sprites (fire, shop lanterns): additive `glow.png`, z 41 (above the
    shade, so the fire lights the room and you), flicker, `GLOW_DAY..GLOW_NIGHT`.
  - Main keeps the room's CanvasModulate at `INTERIOR_TINT`; the darkening is
    done by the room itself, so `main.gd` (A4) needs no change.
- Scenes: furniture switched to HD (offsets above), Barrel + SeedSacks
  (StaticBody2D, layer 8) added to the shop clear of the counter, door and walk
  lanes. Walk rects, EntrySpawn, ExitDoor, collisions unchanged.
- `scenes/interiors/props/loot_chest.gd`: CLOSED/OPEN preload the HD chest.

## Tests and screenshots
- `tests/sections/30_farm.gd` (41 checks): soil textures (mirrored for blue),
  each stage shows its own picture, empty spot hides plant + hill, variants
  differ, golden bloom shows gold + sparkles, wet soil shows + is darker
  (measured from the textures) + dries out, blue plants on the blue plot,
  extra fields share the art, each room has its HD background, a valid walk
  rect, darkens at night (shade, night window, no sunbeam) and is bright by day,
  fire animates, HD furniture/chest, counter anchor, weapon icons 128x128 and
  held textures HD + same size.
- `tests/shots/a3_farm.gd -- <outdir> [hud]`: 17 shots (plot stages, watered vs
  dry, golden, fields 2-5, blue plot, watering, chop, sword idle/swing, bow,
  HUD weapon card, shop, red house day/night, blue house night, chest open,
  night farm).

## For the lead (merge notes)
1. **Tools still use the old placeholder art** because the preloads live in
   files I don't own. Same sizes and pivots, so it is a path swap only:
   - `scenes/characters/player/player.gd` lines 32-33 (`TOOL_TEXTURES`):
     `res://assets/sprites/tools/watering_can.png` -> `.../tools/hd/watering_can.png`,
     `.../tools/axe.png` -> `.../tools/hd/axe.png`.
   - `scenes/characters/helper/helper.gd` lines 27-30 (`TOOLS`, B3 owns it):
     watering_can, axe, spear, club -> `res://assets/sprites/tools/hd/*.png`.
   - `scenes/combat/arrow/arrow.tscn` line 4 (not in any stream's list):
     `res://assets/sprites/weapons/arrow.png` -> `res://assets/sprites/weapons/hd/arrow.png`.
2. `scenes/interiors/shop_interior.tscn`: A1 edits the Shopkeeper node in the
   same file. I did not touch the Shopkeeper lines, but both of us add
   ext_resources at the top: expect a small conflict in the header
   (`load_steps` + ext_resource lines); keep both sides.
3. Docs to merge: CLAUDE.md gotcha "SPOT_CENTERS exists in BOTH farm_plot.gd and
   the extraction tool" -> also `tools/render_props.py`. ARCHITECTURE: CropSpot
   now has `Hill` / `Wet` sprites and per-stage textures (no atlas region);
   Interior has optional NightShade/WindowNight/Sunbeam/Fire/Glow* dressing.
4. No save-format change, no new signals, no new GameConfig numbers (only
   visual constants in `crop_spot.gd` / `interior.gd`).
5. Unused after merge (can be deleted later): `assets/sprites/farm/crops_*_atlas.png`,
   `farm/farm_plot_empty.png`, `assets/sprites/interiors/*.png` (non-hd), old furniture
   PNGs, `weapons/sword.png|bow.png|fists_icon.png` once the arrow/tool paths move.
