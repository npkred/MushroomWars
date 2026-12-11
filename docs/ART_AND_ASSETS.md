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
- Night sky (stars, moon) instead of the colour tint
- UI icons for coins, flowers, each upgrade (`UpgradeData.icon` is ready for them)
- A font (drop a `.ttf` in `assets/fonts/` and set it in `scenes/ui/game_theme.tres`)
