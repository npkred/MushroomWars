# Art and assets

Since v0.6 almost all game art is **pre-rendered** by Python tools in `tools/`
(numpy, scipy, PIL): lit, textured "3D" sprites with a thin dark outline, and
expressive cartoon faces on the mushrooms (decision 0014; since v0.9 our own face style,
decision 0018). v0.7 added six more tools
(guns, raiders, village, defenses, fun, UI icons) built on the same renderers and sun. The older art (cut from
the sketch video, or placeholders) is listed further down; most of it is unused now.
**Making new art in OpenToonz:** see [`OPENTOONZ_PIPELINE.md`](OPENTOONZ_PIPELINE.md).
Raw art goes in `art_source/`, game-ready art in `assets/`.

## v0.6: the pre-rendered pipeline
### Rules for every rendered sprite
- **2x:** drawn at twice the world size and shown at `scale = 0.5` (the camera zooms 2x,
  so it is pixel-perfect at 1080p). New art goes in `hd/` folders (or a new folder);
  old PNGs were never overwritten.
- **Anchor:** bottom-centre = feet / base = the node origin (`centered = false`,
  `offset = (-w/2, -h)`). Exceptions are listed per tool below.
- **One sun:** key light from the upper left, a bit in front (direction toward the light
  (-0.45, -0.75, 0.5)), warm white (1.0, 0.96, 0.88); cool sky fill (0.55, 0.65, 0.85) at
  about 35%; a subtle rim light from the back right. Every tool uses the same rig.
- **Palette:** red cap #D8201F with cream spots, blue #2A5BE0, warm cream/tan stems,
  near-black outlines #120A06 (2-3 px at 2x).
- **Deterministic:** fixed seeds, byte-identical output on a rerun. Change the tool and
  rerun it; don't hand-edit the PNGs (the next run overwrites them). Each tool only
  writes its own output folder.
- After a run: `godot --headless --path . --import` (twice when there are new files),
  and commit the PNGs with their `.import` files.
- **Faces (v0.9):** our own cartoon style from a parts library in
  `tools/render_characters.py` (`# --- Face parts`): big eyes with slanted lids, thick
  brows that carry the emotion, small mouths (smirk, gritted, laugh, yell, frown...),
  extras (blush, freckles, mustache, sweat, vein). Painted as a 512 px decal in face space
  and wrapped onto the head. Sized for GAME scale (eyes ~0.27 x 0.34 of the face, mouths
  low): check new faces with `tests/shots/v09_id.gd`, not a big preview. No meme faces
  (the v0.6-v0.8 rage-comic grins are gone). Details: `docs/swarm/v09-id.md`.

### Tools
| Tool | Writes | Run | Time |
|------|--------|-----|------|
| `tools/render_characters.py` | `sprites/characters/hd/` | `python3 tools/render_characters.py [--only player ...] [--preview DIR] [--frames idle_a walk_0] [--jobs N]` | ~1 min |
| `tools/render_buildings.py` | `sprites/buildings/hd/`, `sprites/environment/hd/` (+ `props/`), `sprites/village/hd/`; with `--layout` the `LAYOUT` const in `scenes/world/decor/prop_scatter.gd` | `python3 tools/render_buildings.py [house shop tree_a ...] [--preview] [--layout]` | ~1 min |
| `tools/render_props.py` | `sprites/{farm,weapons,tools,furniture,interiors}/hd/` | `python3 tools/render_props.py [soil plants items furniture rooms]` (rooms also prints overlay positions for the interior scenes) | ~2 min |
| `tools/render_terrain.py` | `sprites/terrain/` | `python3 tools/render_terrain.py [mask grass dirt cobble soil clouds]` | ~1 min |
| `tools/render_mayhem.py` | `sprites/mayhem/` (power-ups, `rays.png`) | `python3 tools/render_mayhem.py` | < 1 s |
| `tools/make_medal_art.py` | `sprites/ui/medals/<tier>_<icon>.png` (192 px, one per tier/icon pair in `MedalCatalog`) | `python3 tools/make_medal_art.py [--sheet out.png]` | ~6 s |
| `tools/make_sounds.py` | `audio/sfx/*.wav`, `audio/music/{day,night,boss,menu,siege}.wav`; rewrites the `TRIM` table in `scripts/autoload/audio.gd` | `python3 tools/make_sounds.py [names...] [--report] [--sheet DIR]` | ~12 s |
| `tools/render_guns.py` (v0.7) | `sprites/weapons/hd/guns/` + `sprites/weapons/hd/fx/`; writes each gun's `grip` / `muzzle` / `eject` into `data/weapons/<id>.tres` | `python3 tools/render_guns.py [guns] [fx] [--preview DIR]` | ~10 s |
| `tools/render_raiders.py` (v0.7) | `sprites/characters/hd/raider_*.png` (imports `render_characters.py`) | `python3 tools/render_raiders.py [--only raider_grunt] [--frames idle_a windup] [--preview DIR]` | ~40 s |
| `tools/render_village.py` (v0.7) | `sprites/village/hd/` (hut/home/armory/stall levels + ruins, locked and defense lots, board, blue camp decor), `sprites/buildings/hd/house_red_lv<2..5>*` (imports `render_buildings.py`) | `python3 tools/render_village.py [home lot ...] [--preview]` (`RENDER_WORKERS=n`) | ~3-4 min |
| `tools/render_defenses.py` (v0.7) | `sprites/defenses/` + `sprites/defenses/hd/`; the generated block in `scenes/village/defenses/defense_art.gd` (full runs only) | `python3 tools/render_defenses.py [turret mortar ...] [--preview DIR]` | ~1-2 min |
| `tools/render_fun.py` (v0.7) | `sprites/fun/` + `sprites/fun/hd/`, `sprites/characters/hd/goblin.png`, the v0.7 medal badges in `sprites/ui/medals/` | `python3 tools/render_fun.py [goblin crate parachute target range plane medal] [--preview DIR]` | ~1-2 min |
| `tools/make_ui_art.py` (v0.7) | `sprites/ui/hd/*.png` (menu/HUD icons; v0.9 also the button glyphs `pad_*`, `key_cap`, `mouse_*`) | `python3 tools/make_ui_art.py [--sheet out.png]` | seconds |
| `tools/render_store_art.py` (v0.9) | `assets/branding/` (icon 1024 / 256 / `.ico`, boot splash, logo) + `marketing/steam/` (header, small, main, vertical, library capsules, library hero + logo, page background, community icon) + `marketing/itch/cover.png`. Reads the title from `GameConfig`; the logo matches `TitleLogo` | `python3 tools/render_store_art.py [logo icon splash header ...] [--cache DIR] [--preview DIR]` | ~5 min |
| `tools/export_achievements.py` (v0.9) | `marketing/steam/achievements/` (CSV + 64 px achieved / locked icons from the medal art) | `python3 tools/export_achievements.py` | seconds |

### Characters (`render_characters.py`)
Ray-marched SDF mushrooms: soft shadows, AO, glowing cap edges, bumpy cap with raised
spots, fibrous stem, rubbery limbs, ink outline. Recipes in the `CHARACTERS` dict,
expressions in `paint_face(style, expr)`.

| File | Size | Frames | Anchor in a frame |
|------|------|--------|-------------------|
| `player.png`, `neighbor.png`, `helper_red.png`, `helper_blue.png`, `shopkeeper.png` | 1760x144 | 11 of 160x144, one row | (80, 140) |
| `boss_mega_blue.png` | 3520x320 | 10 of 352x320 (no roll) | (176, 314) = `SHEET_FEET` in `boss_brain.gd` |
| `portrait_player.png`, `portrait_neighbor.png`, `portrait_player_strike.png`, `portrait_neighbor_windup.png` | 480x432 | single image for menus (the title uses the two idle ones; the strike/windup ones are spare) | (240, 420) |

v0.9 added `buddy.png` + `portrait_buddy.png` (co-op player 2: yellow-orange cap, freckles,
wide-eyed laugh; `&"buddy"` in `CharacterLook.CHARACTERS`).

v0.7 added villagers to this tool: `villager_red_1..6.png` and `villager_blue_1..3.png` (same
11-frame layout; new face styles cheery / sleepy / toothy / elder / derp; hats: straw, flower,
top hat, beanie, helmet; windup = cheer pose, strike = aim pose). Rerender one with
`python3 tools/render_characters.py --only villager_red_1`.

Frames: 0 idle_a, 1 idle_b (eyebrow waggle), 2-5 walk, 6 windup, 7 strike (boss: slam),
8 hurt, 9 KO, 10 roll. Faces: `smug` (idle/walk), `smug_b`, `rage` (windup/strike),
`pain` (hurt), `ko` (X / spiral eyes, wavy mouth), `roll`, `cheer`. Shown at scale 0.5 (helpers
0.375), offset (-80, -140). `CharacterLook` sets texture, offset and scale; don't set
`hframes` on a character sprite. The boss sheet already has the 2.2x size: don't scale it.

### Buildings, trees and decor (`render_buildings.py`)
- Houses: `house_{red,blue}.png` + `_dmg1` (cracked) + `_dmg2` (wrecked) + `_ruin`;
  `shop.png`. `house.gd` loads `hd/<same file name>` itself; `overworld.tscn` still
  points at the old texture.
- Environment: `town_sign`, `lamp_post`, `tree_{a,b,c}`, `stump`, `field_sign` (FOR SALE),
  `props/*.png` (34 props: rocks, boulders, pebbles, bushes, ferns, tall grass, wild and
  glowing mushrooms, logs, fences, flower patches, barrel, crates, sack, hay bale,
  bucket, flower pot, woodpile).
- Village: `hut_{farmhand,woodcutter,guard,blue}`, `market_stall`, `build_site`.
  `BuildSite` shows the `hd/` variant of `BuildingData.texture`.
- Layers per sprite: `<name>.png` (bottom-centre anchor), `<name>_shadow.png` (ground
  shadow, anchor = PNG centre, `GroundShadow`), `<name>_glow.png` (additive night glow,
  same canvas as the sprite, `NightGlow`). Props, stump and build lot have the shadow
  baked in and are anchored at their centre.
- `--layout` regenerates the 655 decor props from positions in `overworld.tscn` /
  `blue_camp.tscn` and the road in `overworld_ground*.png`. Rerun it when plots, doors,
  trees, lamps, lots or the road move.

### Farm, items, furniture, rooms (`render_props.py`)
A small deferred renderer (G-buffer of analytic primitives, then lighting, SSAO,
contact shadows, spec, leaf/petal translucency), 2-4x supersampled.
- Farm (`farm/hd/`): `soil.png` + `soil_mirrored.png` (444x238; the blue plot gets its own
  mirrored render so the light still comes from the left), `hill_dry.png`,
  `wet_<i>.png` / `wet_mirrored_<i>.png` per spot, `plant_<red|blue>_<stage 1..5>_<variant 0..2>.png`
  (80x100, anchor (40, 90)), `plant_gold_5_<v>.png`. The wet patches line up with the spot
  index, so `SPOT_CENTERS` is in `farm_plot.gd`, `tools/extract_sprites_from_sketch.py`
  AND `tools/render_props.py`.
- Weapons (`weapons/hd/`): `sword.png` 120x40, `bow.png` 60x120, `arrow.png` 100x24
  (same sizes and pivots as the placeholders), icons 128x128.
- Tools (`tools/hd/`): `watering_can`, `axe`, `spear`, `club`, pointing right, grip at the left.
- Furniture (`furniture/hd/`): beds, tables, chest open/closed, `counter.png` 620x270
  (offset (-310, -270)), `plant_pot.png` 140x200, `barrel.png`, `seed_sack.png`.
- Rooms (`interiors/hd/`): `house_red`, `house_blue`, `shop` backgrounds (1920x1080, scale 0.5)
  with the wall props baked in, plus night window, sunbeam, fire strips and glow.

### Terrain (`render_terrain.py`)
- `terrain_mask.png` (1680x380, 2 world px per texel, covers x -1440..1920, y 320..1080):
  **R** road, **G** across-the-road coordinate, **B** packed soil, **A** ground (0 = above the
  meadow crest). Built from the sketch's `overworld_ground*.png` plus node positions
  parsed from `overworld.tscn` (soil aprons under plots, lots and doors, footpaths).
  Rerun `python3 tools/render_terrain.py mask` when those move. `MASK_ORIGIN` /
  `MASK_SCALE` exist in the tool and in `terrain.gd`: keep them in sync.
- `grass.png`, `dirt.png`, `cobble.png`, `soil.png`: 1024x1024 tileable (alpha = height,
  512 world px per tile). `cloud_noise.png` 512x512 tileable (sky, cloud shadows, gusts).
  These need `mipmaps/generate=true` in their `.import` (already set) or the far meadow shimmers.
- `assets/shaders/terrain.gdshader` blends them by the mask in one pass, in world space,
  with anti-tiling. The sky is `overworld_sky.gdshader` (fully procedural).

### Guns and gun effects (`render_guns.py`, v0.7)
Built on `render_props.py`'s deferred renderer.
- `weapons/hd/guns/<id>.png`: the held gun, pointing right, stock/grip at the left edge, 2x
  (shown at 0.5). `<id>_icon.png`: 96x96 shop/HUD icon. `minigun_spin.png`: 4 frames with
  the barrels turned. Ids: `pistol shotgun smg rifle rocket minigun` (these paths are fixed
  by the `.tres` files; villagers' guns reuse them).
- `weapons/hd/fx/`: `flash_small`, `flash_big`, `flash_rocket` (3 frames each, muzzle at the
  left-centre of a frame), `casing`, `shell`, `rocket`, `rocket_flame`, `explosion_fire` +
  `explosion_smoke` (12 frames each, 3840x320 at 2x, same canvas: fire over smoke; blast
  centre = `EXPLOSION_ANCHOR` (160, 250), shared with `gun_fx.gd`), `scorch` (centred),
  `crosshair` (hotspot = centre).
- The tool writes each gun's rig (`grip`, `muzzle`, `eject` in texture px) into its `.tres`.

### Raiders (`render_raiders.py`, v0.7)
Imports A1's mushroom model, light rig, face painter and ray marcher and adds gear as SDF parts.
- `characters/hd/raider_{grunt,gunner,bomber,shield,shield_broken}.png`: one row of 10 frames
  of 160x144, feet at (80, 140) (no roll frame). Gunner: windup = aiming, strike = firing.
  Bomber: windup/strike = fuse about to blow.
- `characters/hd/raider_blaster.png` (96x48, grip at (22, 30); the neighbor's gun) and
  `raider_bomb.png` (64x64, bottom-centre; the dropped bomb).
- Faces: brute (unibrow, stubble, gap teeth), sniper (squint, scar), maniac (mismatched
  eyes, sweat), stoic (flat heavy brows, eye scar). Raider FX (laser, shot glow,
  fuse spark, bomb blast) are drawn in code (`scenes/characters/raider/fx/`).

### Village (`render_village.py`, v0.7)
Uses `render_buildings.py` as a library (buildings: bottom-centre + `_glow` + `_shadow`;
lots/props: shadow baked, centred).
- `village/hd/`: `mushroom_home`, `armory`, `hut_{farmhand,woodcutter,guard}`, `market_stall`
  each with `_lv2`, `_lv3`, `_ruin` (BuildSite picks `<texture>_lv<N>` / `_ruin` itself and
  falls back to lower levels); `lot_locked_<2..5>`, `lot_defense`, `lot_defense_locked_<2..5>`;
  `town_hall_board`; blue camp decor `blue_{banner,campfire,tower,fence,totem}`.
- `buildings/hd/house_red_lv<2..5>.png` (+ `_dmg1`, `_dmg2`): the Town Hall per village level
  (the ruin is shared). `house.gd` picks them by `GameState.village_level`.
- Damage on village buildings is a shader (`scenes/village/build_site/building_damage.gdshader`: cracks + soot by HP)
  plus smoke/fire particles, not extra PNGs.

### Defenses (`render_defenses.py`, v0.7)
Uses `render_buildings.py` (same SDF ray marcher and sun), camera tilt 30 degrees like the lots.
- `defenses/<id>.png`: 256 px menu portrait (`BuildingData.texture`).
- `defenses/hd/<id>.png`, `<id>_l2.png`, `<id>_l3.png`: the base per level as BuildSite shows
  it (bottom-centre) + `_shadow` (centred) + `_glow`. Barricade also `_dmg` per level and
  `barricade_wreck.png`.
- `defenses/hd/turret_head_l<N>.png` (24-frame azimuth sheets, + `_glow`), `mortar_tube_l<N>.png`
  (16 frames): frame k = 360 x k / N degrees (0 = right, N/4 = toward the viewer).
- fx: `muzzle_flash`, `mortar_shell`, `casing`, `spark_bolt`.
- A full run rewrites the generated constants in `scenes/village/defenses/defense_art.gd`
  (frame sizes, offsets, muzzle and orb positions): rerun after changing geometry.

### Fun (`render_fun.py`, v0.7)
Reuses `render_characters.py` (the goblin), `render_buildings.py` (props, booth) and
`make_medal_art.py` (badges).
- `fun/hd/`: `crate`, `crate_open`, `crate_lid` (+ `crate_shadow`), `parachute`, `plane_shadow`
  (centred, black + alpha), `target_{bullseye,blue,friend,gold}` + `_hit` (stick base =
  bottom-centre), `target_range` (+ `_shadow`, `_glow`, `_ledge`, `_counter`: same canvas).
  `fun/target_range.png`: 1x booth for menus.
- `characters/hd/goblin.png`: 11-frame CharacterLook sheet (`character = &"goblin"` is set in
  the goblin scene; it is not in `CharacterLook.CHARACTERS`).
- `ui/medals/<tier>_{gun,turret,waves,castle,goblin,crate,target}.png`: the v0.7 badges.
  `make_medal_art.py` doesn't know these icons: after rerunning it, run
  `python3 tools/render_fun.py medal`.

### UI icons (`make_ui_art.py`, v0.7)
Flat parts on a 4x canvas, bevelled from a distance field, lit by the game's sun, glossy,
ink outline + drop shadow; no randomness. `ui/hd/`: `coin`, `wood`, `lock`, `villager`, `town`,
`swords`, `ammo`, `gear`, `tab_{guns,melee,hero,farm,town}`, one `up_*` icon per shop upgrade
(`walls thorns fertilizer harvest quality fields watering muscles boots`; the shop maps
upgrade ids to them in `shop_menu.gd`).

### Medals, power-ups, sounds
- Medal badges (`ui/medals/`, 40 files): pre-lit metal (bronze plain rim, silver milled,
  gold scalloped, platinum star plate), enamel centre, embossed icon. Rerun after adding a
  medal with a new tier/icon pair.
- Power-ups (`mayhem/`): `powerup_{rage,heal,speedy,spore_bomb}.png` (2x, with faces) and `rays.png`.
- Sounds: 71 sfx files (69 sounds; `hit` has 3 takes) and 4 music loops of 28-35 s with a
  RIFF `smpl` loop chunk, all 22 kHz mono 16-bit, synthesized (formant singer, drums,
  brass, FM bells, a circular step sequencer so loops are seamless). Each sound has a
  loudness target; the tool measures every file and fails on clipping, NaNs, clicks or
  loop seams. Replace any file with a real recording of the same name.
- v0.7 sounds (section "v0.7 SFX (stream S1)" in the tool): 108 more sfx files (71 sounds,
  many with 2-6 takes `name_2.wav`... picked round-robin by `audio.gd`'s `VARIANTS`): one
  sound per gun id, reloads, impacts per surface, three explosion sizes + debris, defenses,
  waves, village, fun and UI cues. New music `siege.wav` (D minor, 152 BPM, 25.3 s seamless
  loop) for nights with waves. Existing files are unchanged by a full rerun. A new
  `sfx_cue` kind needs a row in `CUE_SOUNDS`, a new gun id one in `GUN_SOUNDS` (else a
  keyword guess).

## Old art (v0.1-v0.5)
### Still used
| File | By |
|------|----|
| `sprites/environment/overworld_ground.png`, `_west.png` | Source of the road for `render_terrain.py mask` and `render_buildings.py --layout`; tests |
| `sprites/buildings/house_red.png`, `house_blue.png` | Set in `overworld.tscn` (`house.gd` swaps in `hd/`); how-to-play page |
| `sprites/village/hut_{farmhand,woodcutter,guard}.png`, `market_stall.png` | `BuildingData.texture` (the lot shows the `hd/` variant) |
| `sprites/characters/red_mushroom.png`, `blue_mushroom.png` | How-to-play page; KO ragdoll fallback |
| `sprites/characters/helper_red.png`, `helper_blue.png` | HUD helper icon; `Helper._ready()` still assigns them (CharacterLook takes over next tick) |
| `sprites/ui/icons/*.png`, `ui/wood_icon.png`, `sprites/fx/*.png` | HUD, particles, lights (`make_placeholder_art.py`) |
| `assets/shaders/grass.gdshader`, `sway.gdshader`, `vignette.gdshader` | Grass tufts, trees, ScreenFx (grass + vignette reworked in v0.6) |

### Deleted in v0.10 (unused since v0.6)
Removed with their `.import` / `.uid` files (30 PNGs, 2 shaders) after a search for the path, the
file name and the resource uid: no script, scene, resource, `project.godot` or test names them, and
the Python tools only write some of them:
`buildings/shop.png`, `characters/shopkeeper.png`,
`environment/tree.png`, `stump.png`, `lamp_post.png`, `town_sign.png`,
`farm/crops_{red,blue}_atlas.png`, `farm_plot_empty.png`, `field_sign.png`,
`village/build_site.png`, `hut_blue.png`,
the non-`hd` `weapons/` (`sword`, `bow`, `arrow`, `fists_icon`), `tools/` (`watering_can`, `axe`, `spear`, `club`),
`furniture/` (`bed_red`, `bed_blue`, `table`, `chest_closed`, `chest_open`, `counter`, `plant_pot`) and
`interiors/` (`shop_interior`, `house_interior_red`, `house_interior_blue`) PNGs,
and the v0.5 shaders `assets/shaders/sky.gdshader` and `ground.gdshader`
(the sky is `overworld_sky.gdshader`, the ground `terrain.gdshader`).
Since v0.6 the game loads the pre-rendered `hd/` art instead.

Kept although the game does not load them: `environment/overworld_background.png` and
`overworld_background_west.png`. `make_placeholder_art.py` reads them to cut
`overworld_ground*.png` (still the source of the road mask), and the extraction tool writes the first.

Rerunning the old tools brings deleted files back (`make_placeholder_art.py` writes the non-`hd`
placeholders, `extract_sprites_from_sketch.py` the crop atlases and `farm_plot_empty.png`):
delete them again, nothing reads them.

The tables below are the history of that older art (files listed above as deleted are gone).

### Sketch art (v0.1)
| File | Size (px) | Used by | Anchor in world |
|------|-----------|---------|-----------------|
| `sprites/environment/overworld_background.png` | 1920x1080 | Overworld/Background | top-left (0,0) |
| `sprites/buildings/shop.png` | 108x281 | Shop | (116, 827) |
| `sprites/buildings/house_red.png` | 184x184 | RedHouse | (462, 842) |
| `sprites/buildings/house_blue.png` | 168x182 | BlueHouse | (962, 861) |
| `sprites/characters/red_mushroom.png` | 56x64 | Player | spawn (264, 696) |
| `sprites/characters/blue_mushroom.png` | 58x64 | Neighbor | home (1155, 736) |
| `sprites/environment/town_sign.png` | 150x104 | TownSign | (1811, 868) |
| `sprites/farm/farm_plot_empty.png` | 198x95 | FarmPlot/Soil (both plots; blue one flipped) | red (331, 825), blue (1165, 856) |
| `sprites/farm/crops_red_atlas.png` | 1584x475 | CropSpot plants, your plot | 8 columns = spots, 5 rows = seeded..blooming, each cell 198x95 |
| `sprites/farm/crops_blue_atlas.png` | 1584x475 | CropSpot plants, neighbor's plot | same, petals recoloured blue |

The atlases are cut from the 5 sketch frames (kept whole in `reference/farm_plot_stages/`):
each spot keeps only the plants nearest to it, so 8 spots at the same stage
look exactly like the original frame. Spot centres: `SPOT_CENTERS` in
`farm_plot.gd`, this tool and `tools/render_props.py`.

Anchor = the sprite's **bottom-centre** (see ARCHITECTURE.md). Exact boxes: `reference/sprite_positions.json`.

### Placeholder art (v0.3), made by `tools/make_placeholder_art.py`
Drawn at **2x** and shown with `scale = 0.5`, so it stays crisp with the 2x camera.
Rerun the tool to regenerate (fixed random seed, same result every time).
Replace with OpenToonz art by keeping the file names (and the 2x size, or fix the scale).

| File | Size (px, 2x) | Used by |
|------|---------------|---------|
| `sprites/weapons/sword.png` | 120x40 | Held sword. Pointing **right**, grip at the left |
| `sprites/weapons/bow.png` | 60x120 | Held bow, string on the left |
| `sprites/weapons/arrow.png` | 100x24 | Arrow in flight, pointing right |
| `sprites/weapons/fists_icon.png` | 64x64 | Shop/HUD icon for fists |
| `sprites/interiors/shop_interior.png` | 1920x1080 | ShopInterior background (room 960x540) |
| `sprites/interiors/house_interior_red.png`, `_blue.png` | 1920x1080 | House room backgrounds |
| `sprites/furniture/bed_red.png`, `bed_blue.png` | 420x250 | Beds |
| `sprites/furniture/table.png` | 300x210 | Tables |
| `sprites/furniture/chest_closed.png`, `chest_open.png` | 180x150 | Neighbor's loot chest |
| `sprites/furniture/counter.png` | 620x210 | Shop counter |
| `sprites/furniture/plant_pot.png` | 110x170 | Decoration |
| `sprites/characters/shopkeeper.png` | 56x64 (1x) | Purple recolour of the red mushroom |

Room backgrounds: wall down to y 460 (2x), floor below, exit gap at the bottom centre.

### Placeholder art (v0.4), same tool
| File | Size (px, 2x) | Used by |
|------|---------------|---------|
| `sprites/environment/overworld_background_west.png` | 1440x1080 (1x) | BackgroundWest: the sketch background mirrored, so the seam at x 0 matches |
| `sprites/environment/tree.png`, `stump.png` | 240x320, 120x80 | WoodTree (trunk base = anchor) |
| `sprites/farm/field_sign.png` | 150x170 | FOR SALE sign on locked fields |
| `sprites/village/build_site.png` | 300x150 | Empty build lot |
| `sprites/village/hut_farmhand.png`, `hut_woodcutter.png`, `hut_guard.png`, `hut_blue.png` | 300x300 | Huts (little mushroom houses with a badge) |
| `sprites/village/market_stall.png` | 320x280 | Market stall |
| `sprites/tools/watering_can.png`, `axe.png`, `spear.png`, `club.png` | 90x64, 100x48, 140x24, 90x36 | Player actions + helper tools, pointing right |
| `sprites/characters/helper_red.png`, `helper_blue.png` | 56x64 (1x) | Helpers (recoloured mushrooms, shown at scale 0.75) |
| `sprites/ui/wood_icon.png` | 64x64 | Wood icon (for the HUD later) |

### v0.5: look and feel
**Fonts** (`assets/fonts/`, SIL Open Font License, licence files next to them):
Lilita One (titles, numbers, buttons) and Fredoka SemiBold (body text, theme default).
From the `@fontsource` npm packages.

**Same tool (`make_placeholder_art.py`), new files** (older files are unchanged):
| File | Size (px) | Used by |
|------|-----------|---------|
| `sprites/environment/overworld_ground.png`, `overworld_ground_west.png` | 1920x1080, 1440x1080 | The backgrounds with the flat sky colour cut out (top part only), so the sky shader shows through |
| `sprites/environment/lamp_post.png` | 80x240 (2x) | LampPost |
| `sprites/ui/icons/*.png` (coin, flower, heart, house, blue_house, sun, moon, star, check, skull, gift) | 64x64 | HUD, night report, title |
| `sprites/fx/soft_circle.png`, `light.png` (256), `dot`, `spark`, `petal`, `puff`, `twinkle` | small | Particles (`Fx.BURSTS`), lights |
| `sprites/fx/noise.png` | 256x256 tileable | Shaders. R = big blobs, G = medium, B = fine |

**Shaders** (`assets/shaders/`): `sky` (gradient, sun/moon path, stars, clouds,
two hill layers, blood moon), `ground` (grass patches, gravel, cloud shadows),
`grass` (tuft sway), `sway` (tree sway), `vignette` (darkening, hurt pulse, blood rim).

**Sounds** (`assets/audio/sfx/*.wav`, `assets/audio/music/day.wav` + `night.wav`):
synthesized by `tools/make_sounds.py` (Python + numpy + scipy, ~6 s, fixed seed).
22 kHz mono 16-bit. Music loops seamlessly (the tail is folded into the start).
Replace any of them with real recordings using the same file name.

## Replacing a sprite
- **Rendered art:** change the tool (recipe, colours, light) and rerun it; a hand-edited
  PNG is overwritten by the next run.
- **Hand-made art** (e.g. OpenToonz): keep the file name, the 2x size and the anchor
  (bottom-centre, or the frame layout above for characters). Then it just works.
- **New size:** in the scene set the Sprite2D `offset` to `(-width/2, -height)` at
  `scale = 0.5`. Houses (`BuildingArt.place()`) and characters (`CharacterLook`) do this themselves.
- Keep transparent backgrounds (PNG with alpha) and a thin near-black outline.

## Wanted next (art to-do)
- Upgraded house looks for Sturdy Walls / Thorny Fence (the Town Hall levels have their own art since v0.7)
- Arrow hit / sword slash effects (still particles + a polygon flash)
- Bigger blue-camp buildings for his higher village levels (only decor changes now)
