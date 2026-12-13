# Art and assets

All current art was cut from the concept video `reference/mushroomgamesketchup.mp4`
by `tools/extract_sprites_from_sketch.py` (which also documents how).
**Making new art in OpenToonz:** see [`OPENTOONZ_PIPELINE.md`](OPENTOONZ_PIPELINE.md).
Raw art goes in `art_source/`, game-ready art in `assets/`.

> The camera zooms 2x, so these sketch-size sprites show slightly soft.
> Redrawing at 2x resolution (OpenToonz guide, option B) makes them crisp.

## Inventory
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
look exactly like the original frame. Spot centres: `SPOT_CENTERS` in both
`farm_plot.gd` and the tool.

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
- **Same size:** just overwrite the PNG. Done.
- **New size:** overwrite the PNG, then in the scene set the Sprite2D `offset` to
  `(-width/2, -height)`. The house does this automatically.
- Keep transparent backgrounds (PNG with alpha), thick black outlines, flat colours.

## Wanted next (art to-do)
- Walk cycles for both mushrooms (2-4 frames) -> switch `Sprite2D` to `AnimatedSprite2D`
- Attack pose / "spore puff" effect (currently a yellow star polygon)
- Damaged and destroyed versions of each house
- Upgraded house looks (walls, thorny fence)
- Real art for weapons, furniture, the 3 rooms and the shopkeeper (now placeholders)
- Arrow hit / sword slash effects
- Real trees, huts, market stall, helper mushrooms (walk + work animations), tools
- UI icons for coins, flowers, each upgrade (`UpgradeData.icon` is ready for them)
- A font (drop a `.ttf` in `assets/fonts/` and set it in `scenes/ui/game_theme.tres`)
