#!/usr/bin/env python3
"""Art of the v0.12 WILD stream: rocks and veins, fiber plants, the mine entrance, the
ruins, dig spots, the things inside the mine, the meadow creatures, the mine room and the
item icons.

    python3 tools/render_v11_wild.py                # everything (a few minutes)
    python3 tools/render_v11_wild.py rock icon      # only names that start with these
    python3 tools/render_v11_wild.py --preview DIR  # also writes DIR/wild_sheet.png

Same pre-rendered 3D look as the buildings and props: this file only builds scenes and
hands them to the ray-marcher in tools/render_buildings.py. Deterministic (fixed seeds).
Output (2x art, shown at scale 0.5): assets/sprites/wild/hd/

    rock_stone, rock_ore, rock_crystal, rock_rubble, fiber_plant, fiber_cut,
    mine_entrance, ruin_pillar_a, ruin_pillar_b, ruin_slab, dig_mound, dig_hole,
    mine_stairs, mine_ladder, mine_cart,
    creature_puff, creature_beetle, creature_slug, creature_stalker, creature_guardian
        (PNG centre = the spot it stands on, ground shadow baked in)
    icon_<item>.png   128 x 128 item icons (no ground)
    mine_room.png     1920 x 1080: the cave (wall band on top, the floor below), painted
                      with noise, not ray-marched. The walk area starts 250 world px down.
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

OUT = os.path.join(ROOT, "assets/sprites/wild/hd")
F32 = np.float32


def _spheres(items):
    return rb._blob_union(items, lambda x, y, z, a, b, c_, r: rb.sd_sphere(x - a, y - b, z - c_, r))


def _spikes(items):
    """items: (base xyz, tip xyz, base radius)."""
    return rb._blob_union(items, lambda x, y, z, a, b, r: rb.sd_capsule_taper(x, y, z, a, b, r, r * 0.12))


def _lump(rx, ry, rz, seed, amp=5.0, y0=None):
    y0 = ry * 0.55 if y0 is None else y0

    def f(x, y, z):
        d = rb.sd_ellipsoid(x, y - y0, z, rx, ry, rz)
        return d + (rb.fbm(x * 0.05, y * 0.05, z * 0.05, 3, seed) - 0.5) * amp * 2 \
            + (rb.vnoise(x * 0.15, y * 0.15, z * 0.15, seed + 1) - 0.5) * amp * 0.5
    return f


CRYSTAL = dict(color="#b98cff", spec=0.95, shin=70.0)
CRYSTAL_SPIKES = [((-14, 18, 6), (-34, 78, 2), 10.0), ((4, 20, 2), (8, 104, -2), 13.0), ((20, 16, 8), (44, 66, 6), 9.0),
                  ((-2, 14, 16), (-12, 52, 22), 7.0), ((14, 12, 18), (26, 44, 24), 6.0)]


def build_rock_stone():
    rb.new_scene()
    mat = rb.RockMat("#9a968e", "#726e67", seed=901, moss=0.3)
    a = rb.Prim(_lump(44, 34, 32, 901), mat)
    b = rb.Prim(_lump(26, 20, 22, 905), mat, pos=(34, 0, 12))
    return rb.Inter(rb.U(a, b), rb.Prim(lambda x, y, z: -y - 2.0, mat))


def build_rock_ore():
    rb.new_scene()
    mat = rb.RockMat("#7d6f66", "#584c46", seed=911, moss=0.1)
    rock = rb.Prim(_lump(46, 36, 32, 911), mat)
    nug = [(-22, 34, 22, 9), (6, 46, 20, 11), (26, 26, 24, 8), (-6, 18, 30, 7), (-32, 16, 18, 6), (20, 50, 6, 7), (-12, 56, 4, 6)]
    ore = rb.Prim(_spheres(nug), rb.MetalMat(color="#e08a3c", rust="#8a4a1c", rust_amt=0.2, spec=0.9, shin=50.0, seed=912))
    return rb.Inter(rb.U(rock, ore), rb.Prim(lambda x, y, z: -y - 2.0, mat))


def build_rock_crystal():
    rb.new_scene()
    mat = rb.RockMat("#6d6a78", "#4a4756", seed=921, moss=0.0)
    rock = rb.Prim(_lump(44, 20, 30, 921, amp=4.0), mat)
    cr = rb.Prim(_spikes(CRYSTAL_SPIKES), rb.Mat(**CRYSTAL))
    return rb.Inter(rb.U(rock, cr), rb.Prim(lambda x, y, z: -y - 2.0, mat))


def build_fiber(n, h):
    return rb.prop_grass(931, n=n, h=h, base="#6f7a30", tip="#f0deaa", heads=h > 30, spread=17.0)


def build_mine_entrance():
    rb.new_scene()
    mat = rb.RockMat("#8a857c", "#625d55", seed=941, moss=0.55)
    dark = rb.Mat(color="#07050a", spec=0.0)
    wood = rb.NoiseMat("#8a5c34", "#5e3b1e", freq=0.12, seed=942, bump=0.6, bump_freq=0.5)
    mound = rb.Prim(_lump(170, 130, 96, 941, amp=9.0, y0=40.0), mat)
    side = rb.Prim(_lump(70, 50, 50, 943, amp=6.0), mat, pos=(150, 0, 30))
    hole = rb.Prim(lambda x, y, z: rb.extrude(rb.arch2d(x, y, 44.0, 62.0), z - 70.0, 70.0), dark)
    posts = [((-52, 0, 100), (-50, 96, 100)), ((52, 0, 100), (50, 96, 100)), ((-64, 100, 100), (64, 100, 100))]
    frame = rb.Prim(rb._blob_union(posts, lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 9.0)), wood)
    lamp = rb.Prim(lambda x, y, z: rb.sd_sphere(x, y, z, 8.0), rb.EmissiveMat("#ffe08a", "#ffb347", 1.0), pos=(0, 88, 108))
    body = rb.Sub(rb.U(mound, side), hole)
    return rb.Inter(rb.U(body, frame, lamp), rb.Prim(lambda x, y, z: -y - 2.0, mat))


def build_pillar(kind):
    rb.new_scene()
    st = rb.StoneMat(colors=("#b9b3a4", "#a49e90", "#c9c2b0", "#8f8a80"), freq=0.05, seed=951, moss=0.55)
    parts = []
    if kind == "a":
        parts.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 30, 8, 24, 2.0), st, pos=(0, 8, 0)))
        shaft = rb.Prim(lambda x, y, z: rb.sd_cyl(x, y, z, 19 + 1.6 * np.cos(np.arctan2(z, x) * 10.0), 58, 2.0), st, pos=(0, 72, 0))
        cut = rb.Prim(lambda x, y, z: y - 118.0 - x * 0.45 + (rb.vnoise(x * 0.2, y * 0.2, z * 0.2, 5) - 0.5) * 10.0, st)
        parts.append(rb.Inter(shaft, cut))
    elif kind == "b":
        parts.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 28, 7, 22, 2.0), st, pos=(-10, 7, 0)))
        parts.append(rb.Prim(lambda x, y, z: rb.sd_cyl(x, y, z, 18, 16, 2.0), st, pos=(-10, 28, 0)))
        parts.append(rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (18, 16, 22), (62, 16, 14), 16.0), st))
    else:
        parts.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 62, 22, 12, 3.0)
                             + (rb.vnoise(x * 0.12, y * 0.12, z * 0.12, 9) - 0.5) * 5.0, st, pos=(0, 20, 0)))
        parts.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 24, 14, 12, 3.0), st, pos=(-34, 54, 0)))
        parts.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 16, 9, 10, 3.0), st, pos=(58, 8, 22)))
    return rb.Inter(rb.U(*parts), rb.Prim(lambda x, y, z: -y - 2.0, st))


def build_dig(hole):
    rb.new_scene()
    dirt = rb.NoiseMat("#8a6844", "#5e4630", freq=0.08, seed=961, bump=1.0, bump_freq=0.3, bump_amt=2.4)
    crumbs = [(-30, 3.5, 12, 4.0), (28, 3.5, 13, 3.4), (34, 3.5, -5, 3.0), (-35, 3.5, -4, 3.2), (-6, 3.5, 21, 2.8)]
    crumb = rb.Prim(_spheres(crumbs), dirt)
    if hole:
        ring = rb.Prim(lambda x, y, z: rb.sd_torus(x, y, z * 1.3, 30.0, 8.0)
                       + (rb.fbm(x * 0.1, y * 0.1, z * 0.1, 2, 6) - 0.5) * 4.0, dirt)
        pit = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 29.0, 2.5, 22.0), rb.Mat(color="#120b08", spec=0.0))
        return rb.Inter(rb.U(ring, pit, crumb), rb.Prim(lambda x, y, z: -y, dirt))
    mound = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 36.0, 12.0, 25.0)
                    + (rb.fbm(x * 0.1, y * 0.1, z * 0.1, 2, 6) - 0.5) * 5.0, dirt)
    mark = rb.Mat(color="#e8dcc0", spec=0.1)
    cross = rb.Prim(rb._blob_union([((-9, 13, 4), (9, 13, 12)), ((9, 13, 4), (-9, 13, 12))],
                                   lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 2.2)), mark)
    return rb.Inter(rb.U(mound, crumb, cross), rb.Prim(lambda x, y, z: -y, dirt))


def build_stairs():
    rb.new_scene()
    st = rb.StoneMat(colors=("#8d8a83", "#7b776f", "#9d968a", "#6f6c69"), freq=0.09, seed=971, moss=0.0)
    ring = rb.Prim(lambda x, y, z: rb.sd_torus(x, y, z * 1.25, 46.0, 9.0), st)
    pit = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 45.0, 2.5, 36.0), rb.Mat(color="#0a0709", spec=0.0))
    steps = [rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 16, 2.0, 5.0, 1.0), rb.Mat(color=c, spec=0.05), pos=(0, 3.0, zz))
             for zz, c in ((-18, "#3a3836"), (-4, "#5a5753"), (10, "#807c76"))]
    return rb.Inter(rb.U(ring, pit, *steps), rb.Prim(lambda x, y, z: -y, st))


def build_ladder():
    rb.new_scene()
    wood = rb.NoiseMat("#a8743e", "#7a5028", freq=0.12, seed=981, bump=0.6, bump_freq=0.5)
    bars = [((-16, 0, 0), (-16, 150, -20)), ((16, 0, 0), (16, 150, -20))]
    for k in range(6):
        y = 18 + k * 24
        bars.append(((-16, y, -y * 0.133), (16, y, -y * 0.133)))
    return rb.Prim(rb._blob_union(bars, lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 4.2)), wood)


def build_cart():
    rb.new_scene()
    wood = rb.NoiseMat("#8a5c34", "#5e3b1e", freq=0.12, seed=991, bump=0.6, bump_freq=0.5)
    iron = rb.MetalMat(color="#3a3838", rust_amt=0.3, seed=992)
    box = rb.Sub(rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 40, 20, 24, 3.0), wood, pos=(0, 36, 0)),
                 rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 34, 20, 18, 2.0), wood, pos=(0, 46, 0)))
    wheels = [(-26, 12, 24), (26, 12, 24), (-26, 12, -24), (26, 12, -24)]
    wheel = rb.Prim(rb._blob_union(wheels, lambda x, y, z, a, b, c_: rb.sd_ellipsoid(x - a, y - b, z - c_, 12, 12, 5)), iron)
    load = rb.Prim(_spheres([(-16, 54, 0, 13), (8, 58, 4, 14), (22, 52, -6, 10)]), rb.RockMat("#7d6f66", "#584c46", seed=993, moss=0.0))
    gold = rb.Prim(_spheres([(-4, 66, 10, 6), (16, 66, 8, 5), (-20, 62, 10, 5)]),
                   rb.MetalMat(color="#e08a3c", rust_amt=0.1, spec=0.9, shin=50.0, seed=994))
    return rb.U(box, wheel, load, gold)


def _eyes(xs, y, z, r, pupil="#140a0a", white="#fbf8f0", look=0.0):
    w = rb.Prim(_spheres([(x, y, z, r) for x in xs]), rb.Mat(color=white, spec=0.6, shin=40.0))
    p = rb.Prim(_spheres([(x + look, y - r * 0.1, z + r * 0.72, r * 0.5) for x in xs]), rb.Mat(color=pupil, spec=0.8, shin=60.0))
    return [w, p]


def build_puff():
    rb.new_scene()
    fur = rb.NoiseMat("#fff2d0", "#e6c98c", freq=0.3, seed=1001, bump=1.2, bump_freq=0.9, bump_amt=2.2)
    wing = rb.NoiseMat("#f7b7d0", "#d987b0", freq=0.08, seed=1002, bump=0.2, spec=0.3)
    body = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 24, 22, 20), fur, pos=(0, 34, 0))
    wings = rb.Prim(rb._blob_union([(-34, 50, -6), (34, 50, -6)],
                                   lambda x, y, z, a, b, c_: rb.sd_ellipsoid(x - a, y - b, z - c_, 22, 26, 4)), wing)
    ant = rb.Prim(rb._blob_union([((-8, 52, 6), (-16, 74, 8)), ((8, 52, 6), (16, 74, 8))],
                                 lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 1.8)), rb.Mat(color="#6a4a2a"))
    feet = rb.Prim(_spheres([(-10, 8, 6, 6), (10, 8, 6, 6)]), rb.Mat(color="#b98a52"))
    return rb.U(body, wings, ant, feet, *_eyes((-9, 9), 38, 16, 7.0))


def build_beetle():
    rb.new_scene()
    shell = rb.Mat(color="#1f6b6a", spec=0.9, shin=60.0)
    dark = rb.Mat(color="#1a1418", spec=0.5, shin=30.0)
    body = rb.Prim(lambda x, y, z: np.maximum(rb.sd_ellipsoid(x, y, z, 34, 26, 28), -(np.abs(x) - 1.2)), shell, pos=(0, 30, -4))
    under = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 30, 16, 26), dark, pos=(0, 22, -2))
    head = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 17, 14, 14), dark, pos=(0, 24, 24))
    horn = rb.Prim(lambda x, y, z: rb.sd_capsule_taper(x, y, z, (0, 30, 30), (0, 62, 46), 6.0, 1.5), rb.Mat(color="#d8c8a0", spec=0.6))
    legs = [((s * 24, 20, zz), (s * 44, 2, zz + 6)) for s in (-1, 1) for zz in (-14, 4, 20)]
    leg = rb.Prim(rb._blob_union(legs, lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 3.4)), dark)
    return rb.U(body, under, head, horn, leg, *_eyes((-9, 9), 28, 33, 5.0, white="#ffd84a"))


def build_slug():
    rb.new_scene()
    skin = rb.NoiseMat("#b6d94a", "#7da62c", freq=0.12, seed=1021, bump=0.5, bump_freq=0.5, spec=0.7, shin=40.0)
    body = rb.Prim(lambda x, y, z: rb.smin(rb.sd_capsule(x, y, z, (-30, 12, 0), (16, 14, 4), 13.0),
                                           rb.sd_sphere(x - 26, y - 26, z - 8, 13.0), 10.0), skin)
    stalks = rb.Prim(rb._blob_union([((20, 34, 10), (16, 54, 12)), ((32, 34, 10), (38, 54, 12))],
                                    lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 2.6)), skin)
    eyes = _eyes((16, 38), 57, 12, 6.0)
    spots = rb.Prim(_spheres([(-20, 23, 4, 4), (-6, 25, 6, 3.4), (-32, 20, 2, 3)]), rb.Mat(color="#4f7a1a", spec=0.5))
    return rb.Inter(rb.U(body, stalks, spots, *eyes), rb.Prim(lambda x, y, z: -y, skin))


def build_stalker():
    rb.new_scene()
    hide = rb.NoiseMat("#3a2450", "#1c1028", freq=0.1, seed=1031, bump=0.9, bump_freq=0.4, spec=0.35, shin=24.0)
    body = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 26, 34, 22), hide, pos=(0, 42, 0))
    spikes = []
    for k in range(9):
        a = math.pi * (0.08 + 0.84 * k / 8.0)
        spikes.append(((math.cos(a) * 18, 46 + math.sin(a) * 24, -6), (math.cos(a) * 44, 52 + math.sin(a) * 52, -12), 6.5))
    spike = rb.Prim(_spikes(spikes), hide)
    claws = [((s * 20, 40, 8), (s * 40, 18, 22), 6.0) for s in (-1, 1)]
    claw = rb.Prim(_spikes(claws), rb.Mat(color="#d9d2e6", spec=0.7))
    legs = rb.Prim(_spheres([(-12, 8, 4, 8), (12, 8, 4, 8)]), hide)
    eye = rb.Prim(_spheres([(-10, 52, 18, 5.5), (10, 52, 18, 5.5)]), rb.EmissiveMat("#ff5a4a", "#ff2a1a", 1.3))
    mouth = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 12, 3.5, 4), rb.Mat(color="#f4ecd8", spec=0.4), pos=(0, 36, 20))
    return rb.U(body, spike, claw, legs, eye, mouth)


def build_guardian():
    rb.new_scene()
    mat = rb.RockMat("#7a7684", "#4e4a5a", seed=1041, moss=0.25)
    body = rb.Prim(_lump(70, 62, 52, 1041, amp=7.0, y0=78.0), mat)
    head = rb.Prim(_lump(38, 30, 32, 1043, amp=4.0, y0=0.0), mat, pos=(0, 150, 10))
    arms = rb.Prim(rb._blob_union([(-92, 70, 14), (92, 70, 14)],
                                  lambda x, y, z, a, b, c_: rb.sd_ellipsoid(x - a, y - b, z - c_, 30, 46, 28)
                                  + (rb.fbm(x * 0.05, y * 0.05, z * 0.05, 3, 7) - 0.5) * 10.0), mat)
    feet = rb.Prim(rb._blob_union([(-36, 14, 10), (36, 14, 10)],
                                  lambda x, y, z, a, b, c_: rb.sd_ellipsoid(x - a, y - b, z - c_, 30, 18, 30)), mat)
    spikes = [((-30, 130, -20), (-62, 208, -30), 13.0), ((0, 140, -26), (6, 232, -36), 16.0), ((32, 130, -20), (70, 200, -30), 12.0),
              ((-70, 100, -10), (-112, 150, -16), 9.0), ((70, 100, -10), (114, 146, -16), 9.0)]
    cr = rb.Prim(_spikes(spikes), rb.Mat(**CRYSTAL))
    eye = rb.Prim(_spheres([(-14, 154, 38, 7.0), (14, 154, 38, 7.0)]), rb.EmissiveMat("#8af4ff", "#3ad0ff", 1.3))
    return rb.U(body, head, arms, feet, cr, eye)


# --- icons -----------------------------------------------------------------------------

def icon_stone():
    rb.new_scene()
    return rb.Prim(_lump(40, 32, 30, 1101, amp=4.0, y0=0.0), rb.RockMat("#a39f97", "#77736c", seed=1101, moss=0.0))


def icon_ore():
    rb.new_scene()
    rock = rb.Prim(_lump(38, 30, 28, 1111, amp=4.0, y0=0.0), rb.RockMat("#7d6f66", "#584c46", seed=1111, moss=0.0))
    nug = rb.Prim(_spheres([(-16, 8, 22, 10), (10, 14, 22, 12), (22, -8, 22, 8), (-6, -14, 24, 8)]),
                  rb.MetalMat(color="#e08a3c", rust_amt=0.15, spec=0.9, shin=50.0, seed=1112))
    return rb.U(rock, nug)


def icon_crystal():
    rb.new_scene()
    sp = [((-10, -34, 0), (-30, 30, 0), 13.0), ((6, -36, 0), (10, 48, 0), 16.0), ((20, -34, 0), (40, 16, 0), 11.0)]
    return rb.Prim(_spikes(sp), rb.Mat(**CRYSTAL))


def icon_fiber():
    rb.new_scene()
    straw = rb.NoiseMat("#ecd9a0", "#c2a862", freq=0.2, seed=1131, bump=0.5, bump_freq=0.8)
    rods = [((-40 + 0.3 * k, -18 + k * 5.0, k % 3 * 3.0), (40 - 0.2 * k, -14 + k * 5.2, k % 2 * 4.0)) for k in range(8)]
    bundle = rb.Prim(rb._blob_union(rods, lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 4.2)), straw)
    tie = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 5, 24, 12, 3.0), rb.Mat(color="#b8452e", spec=0.2), pos=(0, 1, 2))
    return rb.U(bundle, tie)


def icon_shell():
    rb.new_scene()
    shell = rb.Mat(color="#1f6b6a", spec=0.9, shin=60.0)
    return rb.Prim(lambda x, y, z: np.maximum(np.maximum(rb.sd_ellipsoid(x, y, z, 42, 34, 26), -(np.abs(x) - 1.6)),
                                              -rb.sd_ellipsoid(x, y + 30, z, 44, 22, 40)), shell, pos=(0, 4, 0))


def icon_idol():
    rb.new_scene()
    gold = rb.MetalMat(color="#e8b43a", rust="#8a6a1c", rust_amt=0.15, spec=0.9, shin=50.0, seed=1151)
    body = rb.Prim(lambda x, y, z: rb.smin(rb.sd_capsule_taper(x, y, z, (0, -36, 0), (0, 4, 0), 22.0, 13.0),
                                           rb.sd_sphere(x, y - 24, z, 19.0), 5.0), gold)
    cap = rb.Prim(lambda x, y, z: np.maximum(rb.sd_ellipsoid(x, y - 30, z, 30, 18, 26), -(y - 28)), gold)
    eyes = rb.Prim(_spheres([(-7, 22, 17, 3.6), (7, 22, 17, 3.6)]), rb.Mat(color="#3ad0a0", spec=0.9, shin=60.0))
    return rb.U(body, cap, eyes)


def icon_tablet():
    rb.new_scene()
    st = rb.NoiseMat("#b9b09a", "#8f8672", freq=0.08, seed=1161, bump=0.8, bump_freq=0.3)
    slab = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 34, 42, 7, 5.0)
                   + (rb.vnoise(x * 0.12, y * 0.12, z * 0.12, 4) - 0.5) * 3.0, st)
    marks = []
    for row in range(4):
        y = 24 - row * 16
        marks.append(((-20, y, 8), (-4 + row * 3, y, 8)))
        marks.append(((6 + row * 2, y, 8), (20, y - 4, 8)))
    glyph = rb.Prim(rb._blob_union(marks, lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 2.6)), rb.Mat(color="#3a3428"))
    return rb.U(slab, glyph)


def icon_mask():
    rb.new_scene()
    wood = rb.NoiseMat("#c8743a", "#8e4a20", freq=0.1, seed=1171, bump=0.5, bump_freq=0.5, spec=0.3)
    face = rb.Prim(lambda x, y, z: np.maximum(rb.sd_ellipsoid(x, y, z, 34, 44, 14),
                                              -_spheres([(-13, 10, 12, 8.5), (13, 10, 12, 8.5)])(x, y, z)), wood)
    mouth = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 14, 4, 4, 2.0), rb.Mat(color="#f4ecd8"), pos=(0, -20, 11))
    paint = rb.Prim(rb._blob_union([((-22, 32, 9), (22, 32, 9)), ((0, 2, 13), (0, -8, 13))],
                                   lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 3.0)), rb.Mat(color="#3ac0d0", spec=0.4))
    return rb.U(face, mouth, paint)


def icon_crown():
    rb.new_scene()
    gold = rb.MetalMat(color="#f0c040", rust="#8a6a1c", rust_amt=0.1, spec=0.95, shin=60.0, seed=1181)
    band = rb.Prim(lambda x, y, z: rb.sd_torus(x, y * 0.45, z, 32.0, 7.0), gold, pos=(0, -20, 0))
    tips = []
    for k in range(7):
        a = 2 * math.pi * k / 7.0 + 0.2
        tips.append(((math.cos(a) * 32, -14, math.sin(a) * 32), (math.cos(a) * 36, 30, math.sin(a) * 36), 7.0))
    spikes = rb.Prim(_spikes(tips), gold)
    gem = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 8, 9, 6), rb.Mat(**CRYSTAL), pos=(0, -18, 36))
    return rb.U(band, spikes, gem)


def icon_pickaxe():
    rb.new_scene()
    wood = rb.NoiseMat("#a8743e", "#7a5028", freq=0.12, seed=1191, bump=0.6, bump_freq=0.5)
    iron = rb.MetalMat(color="#8a8e96", rust_amt=0.1, spec=0.9, shin=50.0, seed=1192)
    handle = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (-30, -40, 0), (22, 30, 0), 5.0), wood)
    head = rb.Prim(_spikes([((22, 30, 0), (-22, 46, 0), 8.0), ((22, 30, 0), (50, -6, 0), 8.0)]), iron)
    return rb.U(handle, head)


# --- rendering -------------------------------------------------------------------------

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
    W = H = 128
    cam = rb.Cam(W, H, (W / 2, H / 2), tilt=rb.HOUSE_TILT)
    res = rb.render(scene, cam, bounds=(-70, 70, -70, 70, -70, 70), ground=False, ground_shadow=False, outline=2.4, ink=0.45)
    img = rb.crop_centered(Image.fromarray(res.rgba), margin=2)
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    canvas.alpha_composite(img, ((W - img.width) // 2, (H - img.height) // 2))
    return canvas


def render_room():
    """The cave: 1920 x 1080. Wall band (rock face with strata) down to y = 470, then the floor."""
    W, H = 1920, 1080
    yy, xx = np.mgrid[0:H, 0:W].astype(F32)
    x, y = xx.ravel(), yy.ravel()
    zero = np.zeros_like(x)
    edge = 452.0 + (rb.fbm(x * 0.006, zero, zero, 3, 77) - 0.5) * 60.0
    wall = y < edge
    n1 = rb.fbm(x * 0.008, y * 0.02, zero, 4, 21)
    n2 = rb.vnoise(x * 0.05, y * 0.05, zero, 22)
    wcol = rb.mix(rb.col("#3a3440"), rb.col("#5c5460"), n1)
    wcol = wcol * (0.8 + 0.3 * n2)[:, None]
    depth = np.clip(y / np.maximum(edge, 1.0), 0, 1)
    wcol = wcol * (0.35 + 0.75 * depth)[:, None]
    f1 = rb.fbm(x * 0.006, y * 0.012, zero, 4, 31)
    f2 = rb.vnoise(x * 0.07, y * 0.12, zero, 32)
    fcol = rb.mix(rb.col("#6a5a4c"), rb.col("#8c7a66"), f1)
    fcol = fcol * (0.86 + 0.22 * f2)[:, None]
    peb = rb.smoothstep(0.8, 0.9, rb.vnoise(x * 0.11, y * 0.2, zero, 33))
    fcol = rb.mix(fcol, rb.col("#a89c8c"), peb * 0.5)
    ao = rb.smoothstep(0.0, 90.0, y - edge)
    fcol = fcol * (0.45 + 0.55 * ao)[:, None]
    vig = 1.0 - 0.35 * (np.abs(x / W - 0.5) * 2.0) ** 2.2
    bottom = 1.0 - 0.3 * rb.smoothstep(H - 120.0, H, y)
    rgb = np.where(wall[:, None], wcol, fcol) * (vig * bottom)[:, None]
    lip = np.abs(y - edge) < 3.0
    rgb = np.where(lip[:, None], rb.col("#141016"), rgb)
    out = np.concatenate([np.clip(rgb, 0, 1), np.ones((len(x), 1), F32)], axis=1)
    return Image.fromarray((out.reshape(H, W, 4) * 255).astype(np.uint8))


JOBS = {
    "rock_stone": lambda: _small(build_rock_stone(), 190, 130),
    "rock_ore": lambda: _small(build_rock_ore(), 170, 130),
    "rock_crystal": lambda: _small(build_rock_crystal(), 170, 160),
    "rock_rubble": lambda: _small(rb.prop_pebbles(909), 110, 60),
    "fiber_plant": lambda: _small(build_fiber(24, 78.0), 130, 150),
    "fiber_cut": lambda: _small(build_fiber(10, 16.0), 110, 60),
    "mine_entrance": lambda: _small(build_mine_entrance(), 520, 330, base=70),
    "ruin_pillar_a": lambda: _small(build_pillar("a"), 130, 210),
    "ruin_pillar_b": lambda: _small(build_pillar("b"), 210, 120, base=30),
    "ruin_slab": lambda: _small(build_pillar("c"), 220, 140, base=30),
    "dig_mound": lambda: _small(build_dig(False), 130, 90, base=30),
    "dig_hole": lambda: _small(build_dig(True), 130, 90, base=30, ground_shadow=True),
    "mine_stairs": lambda: _small(build_stairs(), 170, 110, base=44),
    "mine_ladder": lambda: _small(build_ladder(), 100, 220),
    "mine_cart": lambda: _small(build_cart(), 170, 140, base=30),
    "creature_puff": lambda: _small(build_puff(), 160, 130),
    "creature_beetle": lambda: _small(build_beetle(), 160, 130, base=26),
    "creature_slug": lambda: _small(build_slug(), 150, 110, base=20),
    "creature_stalker": lambda: _small(build_stalker(), 170, 180),
    "creature_guardian": lambda: _small(build_guardian(), 330, 330, base=36),
    "icon_stone": lambda: _icon(icon_stone()),
    "icon_ore": lambda: _icon(icon_ore()),
    "icon_crystal": lambda: _icon(icon_crystal()),
    "icon_fiber": lambda: _icon(icon_fiber()),
    "icon_bug_shell": lambda: _icon(icon_shell()),
    "icon_relic_idol": lambda: _icon(icon_idol()),
    "icon_relic_tablet": lambda: _icon(icon_tablet()),
    "icon_relic_mask": lambda: _icon(icon_mask()),
    "icon_relic_crown": lambda: _icon(icon_crown()),
    "icon_pickaxe": lambda: _icon(icon_pickaxe()),
    "mine_room": render_room,
}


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
    os.makedirs(OUT, exist_ok=True)
    with Pool(min(len(names), os.cpu_count() or 2)) as pool:
        done = pool.map(_job, names, chunksize=1)
    written = []
    for name, arr in done:
        written.append(rb.save(Image.fromarray(arr), os.path.join(OUT, name + ".png")))
        print("wrote", os.path.relpath(written[-1], ROOT), arr.shape[1], "x", arr.shape[0])
    if preview:
        os.makedirs(preview, exist_ok=True)
        thumbs = [Image.open(p).convert("RGBA") for p in written if not p.endswith("mine_room.png")]
        rows, row, x = [], [], 12
        for t in thumbs:
            if x + t.width > 1800 and row:
                rows.append(row)
                row, x = [], 12
            row.append(t)
            x += t.width + 12
        rows.append(row)
        h = sum(max(t.height for t in r) + 12 for r in rows) + 12
        sheet = Image.new("RGBA", (1820, h), (104, 160, 80, 255))
        y = 12
        for r in rows:
            x = 12
            rh = max(t.height for t in r)
            for t in r:
                sheet.alpha_composite(t, (x, y + rh - t.height))
                x += t.width + 12
            y += rh + 12
        sheet.save(os.path.join(preview, "wild_sheet.png"))
        print("preview:", os.path.join(preview, "wild_sheet.png"))


if __name__ == "__main__":
    main()
