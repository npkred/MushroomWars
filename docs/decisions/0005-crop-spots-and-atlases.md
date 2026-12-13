# 0005. Farm plots are 8 CropSpots drawn from per-spot atlases
Date: 2026-12-11    Status: accepted; the atlas art is replaced by 0014 (per-stage HD plant sprites)
## Context
Planting should happen one seed at a time, but the only plant art is 5
whole-plot frames from the sketch.
## Decision
Split the plot into 8 spots (2 per furrow). The extraction tool assigns each
plant in each frame to its nearest spot and saves one atlas per colour
(8 columns x 5 stage rows, every cell the full 198x95 plot frame). A CropSpot
shows its cell lined up with the soil sprite. The blue farm uses a recoloured
atlas and is mirrored with `flip_h` (not negative scale, which physics shapes dislike).
## Consequences
The plot still looks exactly like the sketch when fully grown, with no new art
needed. Cells are mostly empty pixels (the atlas is 1584x475): fine for 2 atlases.
Adding spots means editing SPOT_CENTERS in two places and rerunning the tool.
