# 0001. Godot 4.5 + GDScript, GL Compatibility renderer
Date: 2026-12-11    Status: accepted (engine version replaced by 0016: Godot 4.7)
## Context
A small 2D hand-drawn game that should run on most PCs, and maybe the web later.
## Decision
Godot 4.5, GDScript only, "GL Compatibility" renderer, 1920x1080 base resolution
with `canvas_items` stretch (window opens at 1280x720).
## Consequences
Runs on older GPUs and exports to the Web. No C# needed. Art is drawn at
1080p, so it scales down cleanly.
