# 0004. v0.1 art is cut directly from the sketch video
Date: 2026-12-11    Status: replaced by 0014 (v0.6 pre-rendered art)
## Context
The only art so far is the 5-frame concept video.
## Decision
Extract sprites with `tools/extract_sprites_from_sketch.py`, keeping the exact
positions from the video so the game looks like the sketch.
## Consequences
Instant, faithful look. Sprites are small (the mushrooms are ~60 px), so
higher-res redraws will be needed eventually. Re-run the tool if the sketch changes.
