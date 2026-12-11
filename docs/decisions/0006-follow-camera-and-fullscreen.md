# 0006. 2x follow camera, fullscreen, world stays 1920x1080
Date: 2026-12-11    Status: accepted
## Context
The whole world on one screen made the ~60 px characters tiny and hard on the eyes.
## Decision
Keep the world in sketch coordinates (1920x1080) and add a Camera2D on the
player with zoom 2.0, limited to the world. Start fullscreen, F11 toggles,
stretch aspect `expand`.
## Consequences
No positions had to change. You no longer see both houses at once, so the
HUD's house HP readouts matter more. Art is upscaled 2x; for crisp results,
draw new art at 2x (see OPENTOONZ_PIPELINE.md option B).
