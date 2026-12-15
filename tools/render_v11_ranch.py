#!/usr/bin/env python3
"""Art of the v0.12 RANCH stream: the pen, its fittings, the animals and their products.

    python3 tools/render_v11_ranch.py                # everything (about a minute)
    python3 tools/render_v11_ranch.py fence snail    # only jobs whose name starts like that
    python3 tools/render_v11_ranch.py --preview DIR  # also writes DIR/ranch_sheet.png

Same pre-rendered 3D look as the buildings and props: this file only builds scenes and hands
them to the ray-marcher in tools/render_buildings.py. Deterministic (fixed seeds).
Output (2x art, shown at scale 0.5): assets/sprites/ranch/hd/

    fence_back_0..2.png   the back rail + both side rails of the pen, per fence level.
                          FIXED canvas BACK_SIZE; the pen centre is pixel BACK_ANCHOR.
    fence_front_0..2.png  the front rail with the gate gap. FIXED canvas FRONT_SIZE; the
                          middle of the gate on the ground is pixel FRONT_ANCHOR.
    shed.png, hive.png, trough.png, trough_full.png, sign.png, kennel.png
                          fittings (PNG centre = the spot they stand on, shadow baked in)
    snail_a/b/sleep.png, beetle_*.png, ladybug_*.png, watch_a/b/sleep.png
                          animals, looking right (the game flips them); PNG centre = feet
    item_honey.png, item_snail_silk.png, item_beetle_milk.png, item_ladybug_egg.png
                          the products (bag icons and the "ready" bubble), centred

Numbers the game shares with this file (keep in sync with data/game_config.gd RANCH_PEN_HALF,
RANCH_GATE_HALF and scenes/ranch/ranch_pen.gd):
    the pen is 2 * 150 x 2 * 62 world px, the gate gap 2 * 26 world px wide.
Needs: Python 3, numpy, scipy, pillow.
"""
import math
import os
import sys
from multiprocessing import Pool

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
sys.path.insert(0, TOOLS)

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

import render_buildings as rb  # noqa: E402

OUT = os.path.join(ROOT, "assets/sprites/ranch/hd")
F32 = np.float32

TILT = rb.LOT_TILT
SIN = math.sin(math.radians(TILT))
HX = 300.0                 # pen half width (2x px) = 150 world px
HZ_SCREEN = 124.0          # pen half depth on screen (2x px) = 62 world px
HZ = HZ_SCREEN / SIN       # ... on the ground plane
GATE = 52.0                # gate half width (2x px) = 26 world px
BACK_SIZE = (680, 350)
BACK_ANCHOR = (340, 200)
FRONT_SIZE = (680, 110)
FRONT_ANCHOR = (340, 92)

WHITE = rb.Mat(color="#fbf7ee", spec=0.9, shin=60.0)
DARK = rb.Mat(color="#1c1820", spec=0.9, shin=60.0)


def P(f, mat, pos=(0, 0, 0), M=None):
    return rb.Prim(f, mat, pos=pos, M=M)


# -----------------------------------------------------------------------------
# The fence
# -----------------------------------------------------------------------------

def _fence_mats(level):
    if level == 0:
        return (rb.BoardMat(colors=("#8a6540", "#7a5836"), width=6.0, axis=1, seed=11, grain=1.3),
                rb.BoardMat(colors=("#a37a4c", "#93693f"), width=7.0, axis=0, seed=12, grain=1.3))
    if level == 1:
        return (rb.BoardMat(colors=("#6a4526", "#5a3a20"), width=6.0, axis=1, seed=21, grain=1.4),
                rb.BoardMat(colors=("#8a5e34", "#7a5230"), width=7.0, axis=0, seed=22, grain=1.3))
    return (rb.NoiseMat("#9a968e", "#6e6a66", freq=0.09, seed=31, bump=1.0, bump_freq=0.3, bump_amt=2.0, spec=0.12),
            rb.BoardMat(colors=("#6a4526", "#5a3a20"), width=7.0, axis=0, seed=32, grain=1.3))


def _post(x0, z0, level, mat, tall=0.0):
    h = (50.0, 62.0, 66.0)[level] + tall
    r = (5.5, 6.5, 8.5)[level]
    if level == 2:
        return P(lambda x, y, z: rb.sd_box(x, y - h / 2, z, r, h / 2, r, 2.5), mat, pos=(x0, 0, z0))
    return P(lambda x, y, z: np.maximum(rb.sd_box(x, y - h / 2, z, r, h / 2, r - 0.5, 1.2), (y - h) + np.abs(x) * 0.9),
             mat, pos=(x0, 0, z0))


def _rail_heights(level):
    return ((20.0, 38.0), (16.0, 32.0, 48.0), (16.0, 33.0, 50.0))[level]


def _rail_x(x0, x1, z0, level, mat):
    parts = []
    for i, y0 in enumerate(_rail_heights(level)):
        half = (x1 - x0) / 2.0
        parts.append(P(lambda x, y, z, half=half: rb.sd_box(x, y, z, half, 3.6, 2.6, 1.2), mat,
                       pos=((x0 + x1) / 2.0, y0, z0 + 4.0), M=rb.rot_z(0.006 * (1 if i % 2 else -1))))
    return parts


def _rail_z(x0, z0, z1, level, mat):
    parts = []
    for y0 in _rail_heights(level):
        half = (z1 - z0) / 2.0
        parts.append(P(lambda x, y, z, half=half: rb.sd_box(x, y, z, 2.6, 3.6, half, 1.2), mat, pos=(x0, y0, (z0 + z1) / 2.0)))
    return parts


def build_fence_back(level):
    rb.new_scene()
    post_m, rail_m = _fence_mats(level)
    parts = []
    n = 6
    for i in range(n + 1):
        parts.append(_post(-HX + 2.0 * HX * i / n, -HZ, level, post_m))
    parts += _rail_x(-HX, HX, -HZ, level, rail_m)
    for side in (-1.0, 1.0):
        for k in (1, 2):
            parts.append(_post(side * HX, -HZ + 2.0 * HZ * k / 3.0, level, post_m))
        parts += _rail_z(side * HX, -HZ, HZ, level, rail_m)
    return rb.U(*parts)


def build_fence_front(level):
    rb.new_scene()
    post_m, rail_m = _fence_mats(level)
    parts = []
    for side in (-1.0, 1.0):
        for k in range(3):
            parts.append(_post(side * (HX - (HX - GATE) * k / 2.0), 0.0, level, post_m, tall=12.0 if k == 2 else 0.0))
        parts += _rail_x(min(side * HX, side * GATE), max(side * HX, side * GATE), 0.0, level, rail_m)
        # a lantern-ish knob on each gate post
        parts.append(P(lambda x, y, z: rb.sd_sphere(x, y, z, 6.0), rb.Mat(color="#e0b050", spec=0.6, shin=30.0),
                       pos=(side * GATE, (50.0, 62.0, 66.0)[level] + 16.0, 0.0)))
    return rb.U(*parts)


def render_fence_back(level):
    W, H = BACK_SIZE
    cam = rb.Cam(W, H, BACK_ANCHOR, tilt=TILT)
    res = rb.render(build_fence_back(level), cam, bounds=(-HX - 20, HX + 20, -4, 90, -HZ - 20, HZ + 20), ground_shadow=False, ink=0.4)
    return Image.fromarray(res.rgba)


def render_fence_front(level):
    W, H = FRONT_SIZE
    cam = rb.Cam(W, H, FRONT_ANCHOR, tilt=TILT)
    res = rb.render(build_fence_front(level), cam, bounds=(-HX - 20, HX + 20, -4, 100, -20, 20), ground_shadow=False, ink=0.4)
    return Image.fromarray(res.rgba)


# -----------------------------------------------------------------------------
# Fittings
# -----------------------------------------------------------------------------

def build_shed():
    rb.new_scene()
    wood = rb.BoardMat(colors=("#7a5230", "#6a4526"), width=6.0, axis=1, seed=41, grain=1.3)
    straw = rb.NoiseMat("#e2c46a", "#b8923c", freq=0.12, seed=42, bump=1.2, bump_freq=0.8, bump_amt=2.2, stripes=None)
    hay = rb.NoiseMat("#ecd27c", "#c9a548", freq=0.2, seed=43, bump=1.2, bump_freq=0.9, bump_amt=2.5)
    parts = []
    for px in (-52.0, 52.0):
        for pz, h in ((-26.0, 78.0), (26.0, 58.0)):
            parts.append(P(lambda x, y, z, h=h: rb.sd_box(x, y - h / 2, z, 4.5, h / 2, 4.5, 1.0), wood, pos=(px, 0, pz)))
    # the sloped straw roof (high at the back) and the back wall
    parts.append(P(lambda x, y, z: rb.sd_box(x, y, z, 66.0, 6.0, 40.0, 4.0), straw, pos=(0, 72.0, 0), M=rb.rot_x(-0.36)))
    parts.append(P(lambda x, y, z: rb.sd_box(x, y - 34.0, z, 52.0, 34.0, 2.5, 1.0),
                   rb.BoardMat(colors=("#8a5e34", "#7a5230"), width=13.0, axis=0, seed=44, grain=1.2), pos=(0, 0, -27.0)))
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 40.0, 10.0, 18.0)
                   + (rb.fbm(x * 0.2, y * 0.2, z * 0.2, 2, 5) - 0.5) * 5.0, hay, pos=(0, 4.0, -4.0)))
    return rb.U(*parts)


def build_hive():
    rb.new_scene()
    wood = rb.BoardMat(colors=("#8a6540", "#7a5836"), width=6.0, axis=1, seed=51, grain=1.3)
    skep = rb.NoiseMat("#e8b84a", "#c88c24", freq=0.3, seed=52, bump=0.8, bump_freq=0.9, bump_amt=1.4, spec=0.2)
    parts = [P(lambda x, y, z: rb.sd_box(x, y, z, 24.0, 2.5, 18.0, 1.0), wood, pos=(0, 20.0, 0))]
    for sx in (-18.0, 18.0):
        for sz in (-12.0, 12.0):
            parts.append(P(lambda x, y, z: rb.sd_box(x, y - 10.0, z, 2.6, 10.0, 2.6, 0.8), wood, pos=(sx, 0, sz)))
    # the skep: stacked straw rings
    for i, (r, y0) in enumerate(((20.0, 29.0), (19.0, 39.0), (16.5, 48.0), (12.5, 56.0), (7.5, 62.0))):
        parts.append(P(lambda x, y, z, r=r: rb.sd_torus(x, y, z, r - 5.0, 6.0), skep, pos=(0, y0, 0)))
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 14.0, 20.0, 14.0), skep, pos=(0, 44.0, 0)))
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 5.0, 4.0, 3.0), DARK, pos=(0, 30.0, 18.5)))
    return rb.U(*parts)


def build_trough(full):
    rb.new_scene()
    wood = rb.BoardMat(colors=("#8a5e34", "#7a5230"), width=8.0, axis=0, seed=61, grain=1.3)
    parts = []
    outer = P(lambda x, y, z: rb.sd_box(x, y - 13.0, z, 40.0, 9.0, 13.0, 2.0), wood)
    inner = P(lambda x, y, z: rb.sd_box(x, y - 18.0, z, 36.0, 9.0, 9.5, 1.0), wood)
    parts.append(rb.Sub(outer, inner))
    for sx in (-30.0, 30.0):
        parts.append(P(lambda x, y, z: rb.sd_box(x, y - 3.0, z, 4.0, 4.0, 15.0, 1.0), wood, pos=(sx, 0, 0)))
    if full:
        feed = rb.NoiseMat("#a8c84a", "#e8a8c0", freq=0.35, seed=62, bump=1.2, bump_freq=1.0, bump_amt=2.4)
        parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 34.0, 6.5, 8.5)
                       + (rb.fbm(x * 0.3, y * 0.3, z * 0.3, 2, 9) - 0.5) * 4.0, feed, pos=(0, 20.0, 0)))
    return rb.U(*parts)


def build_sign():
    rb.new_scene()
    wood = rb.BoardMat(colors=("#7a5230", "#6a4526"), width=6.0, axis=1, seed=71, grain=1.3)
    board = rb.BoardMat(colors=("#d8b070", "#c89c58", "#e2bc80"), width=15.0, axis=1, seed=72, grain=1.1)
    parts = [P(lambda x, y, z: rb.sd_box(x, y - 44.0, z, 4.5, 44.0, 4.0, 1.0), wood),
             P(lambda x, y, z: rb.sd_box(x, y, z, 46.0, 17.0, 3.0, 2.0), board, pos=(0, 68.0, 4.0), M=rb.rot_z(-0.03))]
    return rb.U(*parts)


def build_kennel():
    rb.new_scene()
    wood = rb.BoardMat(colors=("#6a4a34", "#5a3e2a"), width=9.0, axis=0, seed=81, grain=1.3)
    roof = rb.NoiseMat("#b83a2c", "#8a2418", freq=0.12, seed=82, bump=0.8, bump_freq=0.5, spec=0.2)
    box = P(lambda x, y, z: rb.sd_box(x, y - 18.0, z, 26.0, 18.0, 20.0, 1.5), wood)
    parts = [box]
    for side in (-1.0, 1.0):
        parts.append(P(lambda x, y, z: rb.sd_box(x, y, z, 19.0, 3.0, 25.0, 1.5), roof, pos=(side * 14.0, 44.0, 0), M=rb.rot_z(-side * 0.62)))
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 11.0, 12.0, 2.0), DARK, pos=(0, 13.0, 19.6)))
    return rb.U(*parts)


# -----------------------------------------------------------------------------
# Animals (looking right). frame: "a", "b" (walk) or "sleep".
# -----------------------------------------------------------------------------

def _eyes(parts, x0, y0, z_gap, r, frame, angry=False):
    for side in (-1.0, 1.0):
        pos = (x0 - (side < 0) * 1.5, y0, side * z_gap + 1.5)
        if frame == "sleep":
            parts.append(P(lambda x, y, z, r=r: rb.sd_capsule(x, y, z, (0, 0, -r * 0.7), (0, 0, r * 0.7), 1.3), DARK,
                           pos=(pos[0] + r * 0.7, pos[1] - 1.0, pos[2])))
            continue
        parts.append(P(lambda x, y, z, r=r: rb.sd_sphere(x, y, z, r), WHITE, pos=pos))
        parts.append(P(lambda x, y, z, r=r: rb.sd_sphere(x, y, z, r * 0.5), DARK, pos=(pos[0] + r * 0.62, pos[1] - 0.3, pos[2] + r * 0.45)))
        if angry:
            parts.append(P(lambda x, y, z, r=r: rb.sd_capsule(x, y, z, (-r, r * 0.6, 0), (r, -r * 0.1, 0), 1.6), DARK,
                           pos=(pos[0] + 1.0, pos[1] + r * 0.9, pos[2] + 1.0)))


def _legs(parts, xs, zr, frame, mat, h=7.0):
    if frame == "sleep":
        return
    for i, lx in enumerate(xs):
        swing = (3.5 if (i % 2 == 0) == (frame == "a") else -3.5)
        for side in (-1.0, 1.0):
            parts.append(P(lambda x, y, z, lx=lx, swing=swing, side=side: rb.sd_capsule(
                x, y, z, (lx, h, side * (zr - 2.0)), (lx + swing * side, 0.5, side * (zr + 4.0)), 1.7), mat))


def build_snail(frame):
    rb.new_scene()
    skin = rb.NoiseMat("#f0dcb4", "#d2b888", freq=0.09, seed=101, bump=0.5, bump_freq=0.5, spec=0.3, shin=24.0)
    shell = rb.NoiseMat("#9ad0e8", "#5c9cc8", freq=0.14, seed=102, bump=0.5, bump_freq=0.4, spec=0.7, shin=40.0)
    swirl = rb.NoiseMat("#f4fbff", "#c8e4f4", freq=0.2, seed=103, bump=0.2, spec=0.7, shin=40.0)
    stretch = {"a": 0.0, "b": 3.0, "sleep": -6.0}[frame]
    parts = [P(lambda x, y, z: rb.sd_capsule_taper(x, y, z, (-22.0, 3.5, 0.0), (16.0 + stretch, 5.0, 0.0), 3.2, 5.6), skin)]
    if frame != "sleep":
        parts.append(P(lambda x, y, z: rb.sd_capsule_taper(x, y, z, (14.0 + stretch, 5.5, 0.0), (21.0 + stretch, 15.0, 0.0), 5.4, 5.6), skin))
        parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 7.0, 6.4, 6.2), skin, pos=(22.5 + stretch, 16.5, 0.0)))
        for side in (-1.0, 1.0):
            top = (24.0 + stretch + side * 3.5, 30.0 - side, side * 3.2)
            parts.append(P(lambda x, y, z, top=top, side=side: rb.sd_capsule(x, y, z, (22.0 + stretch, 20.0, side * 2.4), top, 1.4), skin))
            parts.append(P(lambda x, y, z: rb.sd_sphere(x, y, z, 3.5), WHITE, pos=top))
            parts.append(P(lambda x, y, z: rb.sd_sphere(x, y, z, 1.7), DARK, pos=(top[0] + 1.4, top[1], top[2] + 2.5)))
    cy = 17.0 if frame != "sleep" else 14.0
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 16.0, 15.0, 11.5), shell, pos=(-5.0, cy, 0.0)))
    parts.append(P(lambda x, y, z: rb.sd_torus(x, y, z, 6.5, 2.0), swirl, pos=(-5.0, cy, 10.6), M=rb.rot_x(math.pi / 2)))
    parts.append(P(lambda x, y, z: rb.sd_sphere(x, y, z, 2.6), swirl, pos=(-5.0, cy, 11.6)))
    return rb.U(*parts)


def build_beetle(frame):
    """The dairy beetle: round, cream with dark patches like a cow."""
    rb.new_scene()
    hide = rb.NoiseMat("#fffaf0", "#b89a84", freq=0.05, seed=207, bump=0.2, spec=0.5, shin=30.0, octaves=2)
    dark = rb.NoiseMat("#3a322c", "#241e1a", freq=0.2, seed=202, bump=0.3, spec=0.5, shin=30.0)
    pink = rb.Mat(color="#f2a8b0", spec=0.4)
    lift = {"a": 0.0, "b": 1.5, "sleep": -5.0}[frame]
    parts = []
    _legs(parts, (-12.0, 0.0, 12.0), 12.0, frame, dark, h=8.0)
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 22.0, 16.0, 16.0), hide, pos=(-3.0, 19.0 + lift, 0.0)))
    parts.append(P(lambda x, y, z: rb.sd_capsule(x, y, z, (-22.0, 1.0, 0), (14.0, 5.0, 0), 0.9), dark, pos=(0.0, 30.0 + lift, 0.0)))
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 9.5, 9.0, 10.0), dark, pos=(19.0, 15.0 + lift, 0.0)))
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 4.5, 3.6, 6.0), pink, pos=(26.5, 11.5 + lift, 0.0)))
    for side in (-1.0, 1.0):
        parts.append(P(lambda x, y, z, side=side: rb.sd_capsule(x, y, z, (20.0, 22.0, side * 4.0), (27.0, 31.0, side * 7.0), 1.3), dark,
                       pos=(0, lift, 0)))
        parts.append(P(lambda x, y, z: rb.sd_sphere(x, y, z, 2.2), pink, pos=(27.0, 31.0 + lift, side * 7.0)))
    _eyes(parts, 24.0, 19.0 + lift, 4.6, 3.6, frame)
    return rb.U(*parts)


def build_ladybug(frame):
    rb.new_scene()
    red = rb.NoiseMat("#e8362c", "#c21e1c", freq=0.08, seed=301, bump=0.2, spec=0.85, shin=60.0)
    dark = rb.Mat(color="#1e1a1e", spec=0.7, shin=40.0)
    lift = {"a": 0.0, "b": 1.2, "sleep": -3.5}[frame]
    parts = []
    _legs(parts, (-8.0, 0.0, 8.0), 9.0, frame, dark, h=6.0)
    cy = 12.0 + lift
    dome = P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 16.0, 13.0, 13.0), red, pos=(-2.0, cy, 0.0))
    parts.append(dome)
    for (ax, ay, az) in ((-8.0, 10.0, 7.0), (2.0, 11.5, 6.0), (-3.0, 5.0, 11.5), (-12.0, 4.0, 8.0), (6.0, 5.0, 10.0), (-4.0, 12.5, -3.0)):
        parts.append(P(lambda x, y, z: rb.sd_sphere(x, y, z, 3.3), dark, pos=(-2.0 + ax * 0.93, cy + ay * 0.88, az * 0.9)))
    parts.append(P(lambda x, y, z: rb.sd_capsule(x, y, z, (-17.0, 0, 0), (12.0, 0, 0), 0.8), dark, pos=(-2.0, cy + 12.6, 0.0)))
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 7.0, 7.0, 8.0), dark, pos=(14.0, 9.5 + lift, 0.0)))
    for side in (-1.0, 1.0):
        parts.append(P(lambda x, y, z, side=side: rb.sd_capsule(x, y, z, (15.0, 14.0, side * 3.0), (20.0, 21.0, side * 5.0), 1.0), dark,
                       pos=(0, lift, 0)))
    _eyes(parts, 18.0, 11.5 + lift, 3.6, 2.9, frame)
    return rb.U(*parts)


def build_watch(frame):
    """The watch beetle: a big dark stag beetle with a horn, a spiked collar and a scowl."""
    rb.new_scene()
    shell = rb.NoiseMat("#2c3a5a", "#161c30", freq=0.08, seed=401, bump=0.3, spec=0.9, shin=50.0)
    dark = rb.Mat(color="#16141c", spec=0.6, shin=30.0)
    collar = rb.Mat(color="#b8322a", spec=0.4)
    steel = rb.Mat(color="#d8dce4", spec=0.9, shin=60.0)
    lift = {"a": 0.0, "b": 1.5, "sleep": -5.0}[frame]
    parts = []
    _legs(parts, (-14.0, -2.0, 10.0), 13.0, frame, dark, h=9.0)
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 24.0, 15.0, 16.0), shell, pos=(-6.0, 18.0 + lift, 0.0)))
    parts.append(P(lambda x, y, z: rb.sd_capsule(x, y, z, (-24.0, 0, 0), (16.0, 0, 0), 0.9), dark, pos=(-6.0, 32.6 + lift, 0.0)))
    parts.append(P(lambda x, y, z: rb.sd_torus(x, y, z, 11.0, 2.8), collar, pos=(13.0, 17.0 + lift, 0.0), M=rb.rot_z(-math.pi / 2)))
    for a in (-1.0, 0.0, 1.0):
        parts.append(P(lambda x, y, z: rb.sd_cone(x, y, z, 5.0, 2.0, 0.2), steel,
                       pos=(13.0, 17.0 + lift + 12.0 * math.cos(a), 12.0 * math.sin(a)), M=rb.rot_x(a)))
    parts.append(P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 10.0, 9.5, 11.0), shell, pos=(22.0, 15.0 + lift, 0.0)))
    # the horn and two jaws
    parts.append(P(lambda x, y, z: rb.sd_capsule_taper(x, y, z, (26.0, 20.0, 0.0), (40.0, 34.0, 0.0), 3.4, 1.4), dark, pos=(0, lift, 0)))
    for side in (-1.0, 1.0):
        parts.append(P(lambda x, y, z, side=side: rb.sd_capsule_taper(x, y, z, (29.0, 10.0, side * 5.0), (39.0, 9.0, side * 2.5), 2.2, 1.0),
                       dark, pos=(0, lift, 0)))
    _eyes(parts, 28.0, 18.0 + lift, 5.0, 3.4, frame, angry=True)
    return rb.U(*parts)


# -----------------------------------------------------------------------------
# Products
# -----------------------------------------------------------------------------

def build_item(name):
    rb.new_scene()
    if name == "honey":
        glass = rb.NoiseMat("#f6b22a", "#d8860c", freq=0.05, seed=501, bump=0.1, spec=0.95, shin=70.0)
        lid = rb.NoiseMat("#f4ecd8", "#d8c8a4", freq=0.3, seed=502, bump=0.4)
        return rb.U(P(lambda x, y, z: rb.sd_cyl(x, y, z, 19.0, 17.0, 6.0), glass, pos=(0, -4.0, 0)),
                    P(lambda x, y, z: rb.sd_cyl(x, y, z, 17.0, 5.0, 2.0), lid, pos=(0, 17.0, 0)),
                    P(lambda x, y, z: rb.sd_torus(x, y, z, 15.5, 1.6), rb.Mat(color="#c8402c", spec=0.3), pos=(0, 12.0, 0)),
                    P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 8.0, 6.0, 2.0), rb.Mat(color="#fff6d8", spec=0.2), pos=(0, -4.0, 18.6)))
    if name == "snail_silk":
        thread = rb.NoiseMat("#eaf6ff", "#b8d8f0", freq=0.5, seed=511, bump=1.0, bump_freq=1.6, bump_amt=1.0, spec=0.8, shin=50.0)
        wood = rb.BoardMat(colors=("#b0844c", "#9a7040"), width=6.0, axis=0, seed=512)
        return rb.U(P(lambda x, y, z: rb.sd_cyl(x, y, z, 16.0, 13.0, 5.0), thread),
                    P(lambda x, y, z: rb.sd_cyl(x, y, z, 20.0, 2.5, 1.0), wood, pos=(0, 16.0, 0)),
                    P(lambda x, y, z: rb.sd_cyl(x, y, z, 20.0, 2.5, 1.0), wood, pos=(0, -16.0, 0)),
                    P(lambda x, y, z: rb.sd_capsule(x, y, z, (14.0, -6.0, 8.0), (26.0, -20.0, 10.0), 1.3), thread))
    if name == "beetle_milk":
        milk = rb.Mat(color="#fbfaf4", spec=0.9, shin=70.0)
        cap = rb.Mat(color="#4a8ad8", spec=0.5)
        return rb.U(P(lambda x, y, z: rb.sd_cyl(x, y, z, 14.0, 15.0, 5.0), milk, pos=(0, -7.0, 0)),
                    P(lambda x, y, z: rb.sd_capsule_taper(x, y, z, (0, 6.0, 0), (0, 19.0, 0), 12.0, 6.5), milk),
                    P(lambda x, y, z: rb.sd_cyl(x, y, z, 7.5, 3.0, 1.0), cap, pos=(0, 25.0, 0)),
                    P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 7.0, 6.0, 2.0), rb.Mat(color="#2c2622", spec=0.2), pos=(1.0, -7.0, 13.6)))
    egg = rb.NoiseMat("#fff4e0", "#f4dcc0", freq=0.1, seed=531, bump=0.1, spec=0.7, shin=50.0)
    red = rb.Mat(color="#e03a2c", spec=0.6)
    parts = [P(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 17.0, 22.0, 17.0), egg)]
    for (ax, ay) in ((-7.0, 8.0), (6.0, 2.0), (-3.0, -9.0), (9.0, -12.0), (4.0, 14.0), (-11.0, -3.0)):
        az = 17.0 * math.sqrt(max(0.05, 1.0 - (ax / 17.0) ** 2 - (ay / 22.0) ** 2))
        parts.append(P(lambda x, y, z: rb.sd_sphere(x, y, z, 3.6), red, pos=(ax, ay, az - 1.6)))
    return rb.U(*parts)


# -----------------------------------------------------------------------------
# Jobs
# -----------------------------------------------------------------------------

def _small(scene, W, H, base=14, outline=2.0, **kw):
    """A prop: PNG centred on the spot it stands on, ground shadow baked in."""
    cam = rb.Cam(W, H, (W / 2, H - base), tilt=rb.HOUSE_TILT)
    args = dict(bounds=(-W, W, -6, H * 1.3, -W, W), shadow_pad=(W // 2 + 50, 60), shadow_center=(0.0, 0.0),
                outline=outline, ink=0.4, ink_depth=8.0, contact_reach=26.0, shadow_strength=0.5)
    args.update(kw)
    res = rb.render(scene, cam, **args)
    img, _ = rb.bake_layers(res, cam)
    return img


def _icon(scene):
    W = H = 96
    cam = rb.Cam(W, H, (W / 2, H / 2), tilt=rb.HOUSE_TILT)
    res = rb.render(scene, cam, bounds=(-40, 40, -40, 40, -40, 40), ground=False, ground_shadow=False, outline=2.4, ink=0.4)
    return rb.crop_centered(Image.fromarray(res.rgba), margin=3)


JOBS = {
    "fence_back_0": lambda: render_fence_back(0),
    "fence_back_1": lambda: render_fence_back(1),
    "fence_back_2": lambda: render_fence_back(2),
    "fence_front_0": lambda: render_fence_front(0),
    "fence_front_1": lambda: render_fence_front(1),
    "fence_front_2": lambda: render_fence_front(2),
    "shed": lambda: _small(build_shed(), 220, 170, base=40),
    "hive": lambda: _small(build_hive(), 100, 120, base=24),
    "trough": lambda: _small(build_trough(False), 130, 80, base=24),
    "trough_full": lambda: _small(build_trough(True), 130, 80, base=24),
    "sign": lambda: _small(build_sign(), 140, 130, base=16),
    "kennel": lambda: _small(build_kennel(), 110, 110, base=30),
    "item_honey": lambda: _icon(build_item("honey")),
    "item_snail_silk": lambda: _icon(build_item("snail_silk")),
    "item_beetle_milk": lambda: _icon(build_item("beetle_milk")),
    "item_ladybug_egg": lambda: _icon(build_item("ladybug_egg")),
}
for _kind, _builder, _w, _h in (("snail", build_snail, 100, 80), ("beetle", build_beetle, 110, 84),
                                ("ladybug", build_ladybug, 90, 70), ("watch", build_watch, 124, 90)):
    for _frame in ("a", "b", "sleep"):
        JOBS["%s_%s" % (_kind, _frame)] = (lambda b=_builder, f=_frame, w=_w, h=_h: _small(b(f), w, h, base=18, outline=1.8))


def _job(name):
    return name, np.asarray(JOBS[name]())


def main():
    args = [a for a in sys.argv[1:]]
    preview = None
    if "--preview" in args:
        i = args.index("--preview")
        preview = args[i + 1]
        del args[i:i + 2]
    names = [n for n in JOBS if not args or any(n.startswith(a) for a in args)]
    with Pool(min(len(names), os.cpu_count() or 2)) as pool:
        done = pool.map(_job, names)
    written = []
    for name, arr in done:
        written.append(rb.save(Image.fromarray(arr), os.path.join(OUT, name + ".png")))
        print("wrote", os.path.relpath(written[-1], ROOT), arr.shape[1], "x", arr.shape[0])
    if preview:
        os.makedirs(preview, exist_ok=True)
        thumbs = [Image.open(p).convert("RGBA") for p in written]
        w = min(2400, sum(t.width + 12 for t in thumbs) + 12)
        rows, x, y, rh = [], 12, 12, 0
        for t in thumbs:
            if x + t.width + 12 > w:
                x, y, rh = 12, y + rh + 12, 0
            rows.append((t, x, y))
            x += t.width + 12
            rh = max(rh, t.height)
        sheet = Image.new("RGBA", (w, y + rh + 12), (104, 160, 80, 255))
        for t, tx, ty in rows:
            sheet.alpha_composite(t, (tx, ty))
        sheet.save(os.path.join(preview, "ranch_sheet.png"))
        print("preview:", os.path.join(preview, "ranch_sheet.png"))


if __name__ == "__main__":
    main()
