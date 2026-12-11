#!/usr/bin/env python3
"""Cut game sprites out of the original sketch video.

How the v0.1 art in assets/sprites/ was made, so it can be redone when the
sketch is redrawn. Needs: ffmpeg, Python 3, numpy, scipy, pillow.

    python3 tools/extract_sprites_from_sketch.py reference/mushroomgamesketchup.mp4

Steps:
  1. ffmpeg dumps every frame (the video is 5 frames at 1920x1080).
  2. The flat grass/sky colours are keyed out, so each object gets transparency.
  3. Each object is cropped from a rough box (ROUGH_BOXES), keeping only its
     largest connected blob, cut off where the road starts.
  4. The farm plot is cropped from all 5 frames = the 5 growth stages.
     An "empty soil" stage is made by painting the seedlings soil-brown.
  5. The objects are painted out of frame 1 to make the clean background.
  6. Positions go to reference/sprite_positions.json (bottom-centre anchors).

If you redraw the sketch with things in new places, update ROUGH_BOXES
(x0, x1, y0, y1 in 1920x1080 pixels) and the manual TRIMS.
"""
import json
import os
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image
from scipy import ndimage

GRASS = np.array((95, 223, 96))
SKY = np.array((30, 222, 172))

# name -> (x0, x1, y0, y1) loose box around each object in the 1920x1080 frame
ROUGH_BOXES = {
    "shop": (40, 190, 520, 900),
    "red_mushroom": (225, 305, 620, 710),
    "house_red": (370, 570, 640, 900),
    "farm_plot": (220, 430, 730, 840),
    "house_blue": (860, 1060, 660, 920),
    "blue_mushroom": (1112, 1198, 660, 750),
    "town_sign": (1720, 1900, 750, 880),
}
# The farm plot and the red house touch in the drawing; these cut the
# overlap (local sprite pixels, [y0:y1, x0:x1] set transparent).
TRIMS = {
    "house_red": [(90, None, 0, 52)],
    "farm_plot": [(0, 28, 155, None), (0, None, 189, None)],
}
OUTPUT_DIRS = {
    "shop": "assets/sprites/buildings",
    "house_red": "assets/sprites/buildings",
    "house_blue": "assets/sprites/buildings",
    "red_mushroom": "assets/sprites/characters",
    "blue_mushroom": "assets/sprites/characters",
    "town_sign": "assets/sprites/environment",
    "farm_plot": "assets/sprites/farm",
}


def is_background(a):
    return (np.abs(a - GRASS).sum(-1) < 70) | (np.abs(a - SKY).sum(-1) < 70)


def find_road_top(im):
    h, w, _ = im.shape
    top = np.full(w, h)
    for x in range(w):
        for y in range(760, 1000):
            if im[y, x].sum() < 120 and any(abs(im[y + k, x] - 76).sum() < 20 for k in range(3, 15)):
                top[x] = y
                break
    # Mushroom stems look like road; a wide median ignores them.
    return ndimage.median_filter(top, size=151, mode="nearest")


def largest_blob(mask):
    lab, n = ndimage.label(ndimage.binary_dilation(mask, iterations=4))
    if n <= 1:
        return mask
    sizes = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
    return mask & (lab == int(np.argmax(sizes)) + 1)


def object_mask(frame, box, road_top, road_margin=0):
    x0, x1, y0, y1 = box
    m = ~is_background(frame[y0:y1, x0:x1])
    for xi in range(x1 - x0):
        m[max(0, road_top[x0 + xi] - y0 - road_margin):, xi] = False
    return largest_blob(m)


def tight_box(frame, box, road_top):
    ys, xs = np.nonzero(object_mask(frame, box, road_top, road_margin=2))
    return (box[0] + xs.min(), box[0] + xs.max() + 1, box[2] + ys.min(), box[2] + ys.max() + 1)


def cut(frame, box, road_top, trims):
    x0, x1, y0, y1 = box
    m = object_mask(frame, box, road_top)
    m = ndimage.binary_fill_holes(ndimage.binary_closing(m, iterations=2))
    rgba = np.dstack([frame[y0:y1, x0:x1].astype(np.uint8), (m * 255).astype(np.uint8)])
    for ty0, ty1, tx0, tx1 in trims:
        rgba[ty0:ty1, tx0:tx1, 3] = 0
    return rgba, rgba[..., 3] > 0


def main(video, root="."):
    tmp = tempfile.mkdtemp()
    subprocess.run(["ffmpeg", "-v", "error", "-i", video, os.path.join(tmp, "f_%03d.png")], check=True)
    files = sorted(f for f in os.listdir(tmp) if f.endswith(".png"))
    frames = [np.array(Image.open(os.path.join(tmp, f)).convert("RGB")).astype(int) for f in files]
    first = frames[0]
    road_top = find_road_top(first)
    background = first.copy()
    positions = {}

    for name, rough in ROUGH_BOXES.items():
        out_dir = os.path.join(root, OUTPUT_DIRS[name])
        os.makedirs(out_dir, exist_ok=True)
        trims = TRIMS.get(name, [])
        if name == "farm_plot":
            boxes = [tight_box(f, rough, road_top) for f in frames]
            box = (min(b[0] for b in boxes), max(b[1] for b in boxes), min(b[2] for b in boxes), max(b[3] for b in boxes))
            erase = None
            for i, f in enumerate(frames):
                rgba, m = cut(f, box, road_top, trims)
                Image.fromarray(rgba, "RGBA").save(os.path.join(out_dir, f"farm_plot_stage_{i}.png"))
                erase = m if erase is None else erase | m
                if i == 0:
                    empty = rgba.astype(int)
                    green = (empty[..., 1] > 150) & (empty[..., 0] < 160) & (empty[..., 3] > 0)
                    soil_px = empty[(empty[..., 3] > 0) & (empty[..., 0] > 100) & (empty[..., 0] < 180) & (empty[..., 1] < 130) & (empty[..., 1] > 70)]
                    empty[green, :3] = np.median(soil_px[:, :3], axis=0)
                    Image.fromarray(empty.astype(np.uint8), "RGBA").save(os.path.join(out_dir, "farm_plot_empty.png"))
        else:
            box = tight_box(first, rough, road_top)
            rgba, erase = cut(first, box, road_top, trims)
            Image.fromarray(rgba, "RGBA").save(os.path.join(out_dir, f"{name}.png"))

        x0, x1, y0, y1 = box
        erase = ndimage.binary_dilation(erase, iterations=3)
        for xi in range(x1 - x0):
            erase[max(0, road_top[x0 + xi] - y0 - 1):, xi] = False
        background[y0:y1, x0:x1][erase] = GRASS
        positions[name] = {"x": int(x0), "y": int(y0), "w": int(x1 - x0), "h": int(y1 - y0),
                           "center_x": int((x0 + x1) // 2), "bottom_y": int(y1)}

    Image.fromarray(background.astype(np.uint8)).save(
        os.path.join(root, "assets/sprites/environment/overworld_background.png"))
    with open(os.path.join(root, "reference/sprite_positions.json"), "w") as fh:
        json.dump(positions, fh, indent=2)
    print(json.dumps(positions, indent=2))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1])
