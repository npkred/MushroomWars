# Reference material

Godot ignores this folder (`.gdignore`). Nothing here ships with the game.

| File | What |
|------|------|
| `mushroomgamesketchup.mp4` | Original concept sketch: overworld + flower growing animation (1920x1080, 5 frames, 24 fps) |
| `sketch_frames/frame_1..5.png` | Every frame of the video as PNG |
| `sprite_positions.json` | Where each object sits in the sketch (pixels; `center_x`/`bottom_y` = in-game anchor) |

To regenerate the game sprites from the video: `python3 tools/extract_sprites_from_sketch.py reference/mushroomgamesketchup.mp4`
