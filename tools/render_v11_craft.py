#!/usr/bin/env python3
"""Art of the v0.12 CRAFT stream: the craft yard and the item icons.

    python3 tools/render_v11_craft.py                # everything (about a minute)
    python3 tools/render_v11_craft.py workbench      # only some (workbench, cooking_pot, scarecrow, icons)
    python3 tools/render_v11_craft.py --preview DIR  # also writes DIR/craft_sheet.png

World art uses the ray-marcher in tools/render_buildings.py like every other prop (light from
the upper left, ink outline, baked ground shadow; 2x art shown at scale 0.5; PNG centre = the
spot the thing stands on): assets/sprites/craft/hd/workbench.png, cooking_pot.png, scarecrow.png.
Sizes the game shares with this file (scenes/craft/craft_yard.gd STATIONS): the workbench's
solid base is 84 x 20 world px, the pot's 46 x 18.

Item and recipe icons are flat 96 x 96 drawings (PIL): assets/sprites/craft/icons/<id>.png for
every item in data/items/items_craft.gd, plus arrows, upgrade_bench, upgrade_pot and unknown
(the plain icon the craft menu shows for an item id the catalog does not know).
Deterministic. Needs: Python 3, numpy, scipy, pillow.
"""
import math
import os
import sys
from multiprocessing import Pool

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
sys.path.insert(0, TOOLS)

import numpy as np  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402

import render_buildings as rb  # noqa: E402

OUT = os.path.join(ROOT, "assets/sprites/craft/hd")
ICONS = os.path.join(ROOT, "assets/sprites/craft/icons")


# --- World props ------------------------------------------------------------------------------

def build_workbench():
    rb.new_scene()
    top_m = rb.BoardMat(colors=("#b98a52", "#a87a46", "#c6985e"), width=14.0, axis=0, seed=11)
    leg_m = rb.NoiseMat("#7a5230", "#5c3c20", freq=0.12, seed=21, bump=0.6, bump_freq=0.5)
    iron = rb.MetalMat(color="#4a4a50", rust_amt=0.2, seed=5)
    top = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 84.0, 4.0, 24.0, 1.0), top_m, pos=(0, 50.0, 0))
    legs = [(-74.0, -18.0), (74.0, -18.0), (-74.0, 18.0), (74.0, 18.0)]
    leg = rb.Prim(rb._blob_union(legs, lambda x, y, z, a, b: rb.sd_box(x - a, y - 24.0, z - b, 5.0, 24.0, 5.0, 1.0)), leg_m)
    shelf = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 74.0, 2.0, 18.0, 0.5), top_m, pos=(0, 14.0, 0))
    back = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 84.0, 22.0, 2.5, 1.0), top_m, pos=(0, 76.0, -22.0))
    # On the bench: a vice, a hammer, a small crate; a saw on the back board.
    vice = rb.Prim(lambda x, y, z: np.minimum(rb.sd_box(x, y - 8.0, z, 9.0, 8.0, 7.0, 1.5),
                                              rb.sd_capsule(x, y, z, (-14.0, 9.0, 8.0), (14.0, 9.0, 8.0), 1.8)), iron, pos=(-56.0, 54.0, 6.0))
    handle = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (-18.0, 0.0, 0.0), (14.0, 0.0, 0.0), 2.6), leg_m, pos=(-6.0, 57.5, 8.0), M=rb.rot_y(0.5))
    head = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 5.0, 5.0, 10.0, 1.5), iron, pos=(8.0, 59.0, 0.5), M=rb.rot_y(0.5))
    crate = rb.prop_crate(31, 11.0, pos=(52.0, 54.0, 0.0), M=rb.rot_y(-0.25))
    saw = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 22.0, 6.0, 0.8, 0.3), rb.MetalMat(color="#b9bcc4", rust_amt=0.1, seed=9),
                  pos=(20.0, 80.0, -18.5), M=rb.rot_z(0.12))
    saw_grip = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 6.0, 8.0, 2.0, 2.0), leg_m, pos=(-6.0, 77.0, -18.0), M=rb.rot_z(0.12))
    pot = rb.Prim(lambda x, y, z: rb.sd_cyl(x, y - 7.0, z, 8.0, 7.0, 1.5), rb.NoiseMat("#b5533a", "#8f3d2a", freq=0.2, seed=3), pos=(-22.0, 16.0, 2.0))
    logs = rb.Prim(rb._blob_union([(20.0, 21.0), (36.0, 21.0), (28.0, 31.0)],
                                  lambda x, y, z, a, b: rb.sd_capsule(x, y, z, (a, b, -12.0), (a, b, 12.0), 6.0)), leg_m)
    return rb.U(top, leg, shelf, back, vice, handle, head, crate, saw, saw_grip, pot, logs)


def build_cooking_pot():
    rb.new_scene()
    iron = rb.MetalMat(color="#3a3a40", rust_amt=0.3, seed=7, spec=0.5)
    stone_m = rb.RockMat("#8f8b84", "#6a665f", seed=3, moss=0.2)
    wood_m = rb.NoiseMat("#7a5230", "#4a2f18", freq=0.12, seed=21, bump=0.6, bump_freq=0.5)
    stew_m = rb.NoiseMat("#c8822e", "#a65a1e", freq=0.12, seed=13, bump=0.3, spec=0.5, shin=40.0)
    ring = [(math.cos(a) * 44.0, math.sin(a) * 30.0, 9.0 + (i % 3)) for i, a in enumerate(np.linspace(0, math.tau, 11)[:-1])]
    stones = rb.Prim(rb._blob_union(ring, lambda x, y, z, a, b, r: rb.sd_ellipsoid(x - a, y - 4.0, z - b, r, r * 0.75, r)), stone_m)
    logs = rb.Prim(rb._blob_union([(-0.5,), (0.6,), (1.7,)],
                                  lambda x, y, z, a: rb.sd_capsule(x, y, z, (-26.0 * math.cos(a), 5.0, -18.0 * math.sin(a)),
                                                                   (26.0 * math.cos(a), 5.0, 18.0 * math.sin(a)), 5.0)), wood_m)
    flames = [(-12.0, 16.0, 16.0, 7.0), (8.0, 18.0, 18.0, 8.0), (20.0, 13.0, 10.0, 6.0), (-22.0, 12.0, 6.0, 5.0)]
    fire = rb.Prim(rb._blob_union(flames, lambda x, y, z, a, b, c_, r: rb.sd_ellipsoid(x - a, y - b, z - c_, r, r * 1.7, r)),
                   rb.EmissiveMat(color="#ffd27a", glow="#ff8a2a", amt=1.3))

    def bowl(x, y, z):
        d = rb.sd_ellipsoid(x, y, z, 36.0, 30.0, 36.0)
        return np.maximum(d, y - 16.0)
    body = rb.Prim(bowl, iron, pos=(0, 46.0, 0))
    rim = rb.Prim(lambda x, y, z: rb.sd_torus(x, y, z, 31.0, 3.6), iron, pos=(0, 62.0, 0))
    stew = rb.Prim(lambda x, y, z: rb.sd_cyl(x, y, z, 29.0, 1.5), stew_m, pos=(0, 63.5, 0))
    bits = rb.Prim(rb._blob_union([(-10.0, 4.0, 5.0), (9.0, -6.0, 4.0), (14.0, 9.0, 3.5), (-3.0, -12.0, 3.0)],
                                  lambda x, y, z, a, b, r: rb.sd_sphere(x - a, y - 65.0, z - b, r)),
                   rb.NoiseMat("#6aa84a", "#e0c060", freq=0.3, seed=17, bump=0.2))
    posts = rb.Prim(rb._blob_union([(-50.0,), (50.0,)], lambda x, y, z, a: rb.sd_capsule(x, y, z, (a, 0.0, 0.0), (a, 104.0, 0.0), 3.6)), wood_m)
    bar = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (-56.0, 102.0, 0.0), (56.0, 102.0, 0.0), 3.2), wood_m)
    chain = rb.Prim(lambda x, y, z: np.minimum(rb.sd_capsule(x, y, z, (-26.0, 64.0, 0.0), (0.0, 100.0, 0.0), 1.4),
                                               rb.sd_capsule(x, y, z, (26.0, 64.0, 0.0), (0.0, 100.0, 0.0), 1.4)), iron)
    ladle = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (16.0, 62.0, -6.0), (40.0, 90.0, -14.0), 2.0), wood_m)
    return rb.U(stones, logs, fire, body, rim, stew, bits, posts, bar, chain, ladle)


def build_scarecrow():
    rb.new_scene()
    wood_m = rb.NoiseMat("#7a5230", "#5c3c20", freq=0.12, seed=21, bump=0.6, bump_freq=0.5)
    burlap = rb.NoiseMat("#d8be8e", "#b89c6c", freq=0.15, seed=4, bump=1.0, bump_freq=0.9, bump_amt=1.0)
    shirt = rb.NoiseMat("#c8483a", "#a83428", freq=0.1, seed=6, bump=0.5, stripes=(9.0, ("#c8483a", "#e9d9b8")))
    straw = rb.NoiseMat("#e8c95a", "#c9a23a", freq=0.3, seed=8, bump=1.0, bump_freq=1.2, bump_amt=1.2)
    hat_m = rb.NoiseMat("#8a5a2c", "#6a421e", freq=0.2, seed=10, bump=0.8, bump_freq=0.8)
    ink = rb.Mat(color="#1c1410")
    pole = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (0.0, -2.0, 0.0), (0.0, 150.0, 0.0), 4.2), wood_m)
    arms = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (-56.0, 104.0, 0.0), (56.0, 108.0, 0.0), 3.6), wood_m)
    body = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 24.0, 34.0, 13.0), shirt, pos=(0.0, 86.0, 0.0))
    sleeves = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (-44.0, 104.5, 0.0), (44.0, 107.5, 0.0), 8.5), shirt)
    tufts = [(-56.0, 104.0, 0.0, 9.0), (56.0, 108.0, 0.0, 9.0), (-12.0, 50.0, 0.0, 9.0), (12.0, 50.0, 0.0, 9.0), (0.0, 124.0, 0.0, 12.0)]
    hay = rb.Prim(lambda x, y, z: rb._blob_union(tufts, lambda x, y, z, a, b, c_, r: rb.sd_sphere(x - a, y - b, z - c_, r))(x, y, z)
                  + (rb.fbm(x * 0.4, y * 0.4, z * 0.4, 2, 3) - 0.5) * 5.0, straw)
    head = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 19.0, 20.0, 17.0), burlap, pos=(0.0, 144.0, 0.0))
    eyes = rb.Prim(rb._blob_union([(-7.0,), (7.0,)], lambda x, y, z, a: rb.sd_sphere(x - a, y - 148.0, z - 15.5, 3.4)), ink)
    mouth = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (-7.0, 137.0, 15.0), (7.0, 138.5, 15.0), 1.6), ink)
    brim = rb.Prim(lambda x, y, z: rb.sd_cyl(x, y, z, 32.0, 1.8, 1.0), hat_m, pos=(0.0, 163.0, 0.0), M=rb.rot_z(0.1))
    crown = rb.Prim(lambda x, y, z: rb.sd_cone(x, y, z, 24.0, 17.0, 5.0), hat_m, pos=(0.0, 176.0, 0.0), M=rb.rot_z(0.1))
    return rb.U(pole, arms, body, sleeves, hay, head, eyes, mouth, brim, crown)


def _small(scene, W, H, base=14, outline=2.0, **kw):
    """A prop: PNG centred on the spot it stands on, ground shadow baked in."""
    cam = rb.Cam(W, H, (W / 2, H - base), tilt=rb.HOUSE_TILT)
    args = dict(bounds=(-W, W, -6, H * 1.3, -W, W), shadow_pad=(W // 2 + 50, 60), shadow_center=(0.0, 0.0),
                outline=outline, ink=0.4, ink_depth=8.0, contact_reach=26.0, shadow_strength=0.5)
    args.update(kw)
    res = rb.render(scene, cam, **args)
    img, _ = rb.bake_layers(res, cam)
    return img


# --- Icons (flat, 96 x 96, drawn at 4x and scaled down) -----------------------------------------

S = 4
INK = (28, 18, 14, 255)


def _canvas():
    img = Image.new("RGBA", (96 * S, 96 * S), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def _p(v):
    return [(x * S, y * S) for x, y in v]


def _ell(d, x0, y0, x1, y1, fill, w=3):
    d.ellipse([x0 * S, y0 * S, x1 * S, y1 * S], fill=fill, outline=INK, width=w * S)


def _poly(d, pts, fill, w=3):
    d.polygon(_p(pts), fill=fill)
    d.line(_p(pts + [pts[0]]), fill=INK, width=w * S, joint="curve")


def _line(d, pts, fill, w):
    d.line(_p(pts), fill=INK, width=(w + 5) * S, joint="curve")
    d.line(_p(pts), fill=fill, width=w * S, joint="curve")


def _rect(d, x0, y0, x1, y1, fill, r=6, w=3):
    d.rounded_rectangle([x0 * S, y0 * S, x1 * S, y1 * S], radius=r * S, fill=fill, outline=INK, width=w * S)


def _bowl(d, fill, food):
    _ell(d, 14, 30, 82, 62, food)
    d.pieslice([10 * S, 14 * S, 86 * S, 86 * S], 0, 180, fill=fill, outline=INK, width=3 * S)
    d.line(_p([(10, 50), (86, 50)]), fill=INK, width=3 * S)


def icon_fish(d):
    _poly(d, [(70, 48), (90, 30), (86, 48), (90, 66)], (90, 150, 200, 255))
    _ell(d, 10, 28, 76, 68, (120, 185, 225, 255))
    _ell(d, 22, 40, 31, 49, (255, 255, 255, 255), 2)
    d.arc([36 * S, 34 * S, 56 * S, 62 * S], -70, 70, fill=INK, width=3 * S)


def icon_berry(d):
    _line(d, [(48, 14), (40, 34)], (90, 150, 60, 255), 3)
    _line(d, [(48, 14), (60, 36)], (90, 150, 60, 255), 3)
    _ell(d, 14, 40, 50, 76, (214, 48, 78, 255))
    _ell(d, 44, 44, 82, 82, (190, 36, 66, 255))
    _ell(d, 34, 22, 64, 52, (232, 70, 96, 255))
    _poly(d, [(48, 14), (66, 8), (74, 20), (58, 22)], (110, 180, 70, 255))


def icon_herb(d):
    _line(d, [(48, 86), (48, 30)], (70, 140, 60, 255), 4)
    for (x, y, dx) in [(48, 30, 0), (48, 46, -22), (48, 46, 22), (48, 64, -20), (48, 64, 20)]:
        cx, cy = x + dx, y - (12 if dx == 0 else 8)
        _ell(d, cx - 13, cy - 11, cx + 13, cy + 11, (120, 200, 110, 255))


def icon_meal_skewer(d):
    _line(d, [(10, 84), (86, 12)], (190, 150, 100, 255), 3)
    for i, c in enumerate([(240, 150, 80, 255), (120, 185, 225, 255), (240, 150, 80, 255)]):
        cx, cy = 30 + i * 19, 66 - i * 18
        _ell(d, cx - 12, cy - 12, cx + 12, cy + 12, c)


def icon_meal_salad(d):
    _bowl(d, (215, 170, 110, 255), (120, 200, 110, 255))
    _ell(d, 28, 30, 44, 46, (214, 48, 78, 255), 2)
    _ell(d, 52, 28, 68, 44, (232, 70, 96, 255), 2)


def icon_meal_stew(d):
    _bowl(d, (120, 110, 120, 255), (200, 130, 50, 255))
    _ell(d, 30, 34, 44, 46, (120, 185, 225, 255), 2)
    _ell(d, 54, 36, 66, 46, (120, 200, 110, 255), 2)
    for x in (34, 48, 62):
        d.arc([(x - 5) * S, 6 * S, (x + 5) * S, 26 * S], 90, 270, fill=(255, 255, 255, 200), width=3 * S)


def icon_meal_pie(d):
    _poly(d, [(8, 56), (88, 56), (76, 80), (20, 80)], (200, 150, 90, 255))
    d.pieslice([8 * S, 22 * S, 88 * S, 90 * S], 180, 360, fill=(240, 196, 120, 255), outline=INK, width=3 * S)
    d.line(_p([(8, 56), (88, 56)]), fill=INK, width=3 * S)
    for x in (30, 48, 66):
        _line(d, [(x, 34), (x, 46)], (255, 130, 170, 255), 3)


def icon_meal_tea(d):
    d.arc([60 * S, 36 * S, 90 * S, 66 * S], -90, 90, fill=INK, width=6 * S)
    _poly(d, [(14, 30), (72, 30), (64, 80), (22, 80)], (240, 236, 226, 255))
    _ell(d, 14, 22, 72, 38, (224, 170, 60, 255))
    for x in (32, 52):
        d.arc([(x - 5) * S, 2 * S, (x + 5) * S, 20 * S], 90, 270, fill=(255, 255, 255, 200), width=3 * S)


def icon_meal_cake(d):
    _rect(d, 14, 44, 82, 82, (236, 190, 110, 255), 8)
    _rect(d, 14, 36, 82, 56, (255, 214, 90, 255), 8)
    _line(d, [(22, 60), (30, 68), (40, 60), (50, 68), (60, 60), (70, 68), (76, 62)], (255, 214, 90, 255), 3)
    _ell(d, 40, 18, 56, 34, (214, 48, 78, 255))


def icon_meal_feast(d):
    _ell(d, 6, 50, 90, 84, (236, 232, 222, 255))
    _ell(d, 20, 22, 66, 64, (200, 120, 60, 255))
    _line(d, [(62, 34), (82, 20)], (240, 236, 226, 255), 4)
    _ell(d, 56, 50, 76, 70, (120, 200, 110, 255), 2)
    _ell(d, 20, 54, 38, 72, (232, 70, 96, 255), 2)
    _poly(d, [(40, 8), (46, 16), (56, 16), (48, 22), (52, 32), (42, 26), (34, 32), (36, 22), (28, 16), (38, 16)], (255, 214, 90, 255), 2)


def icon_fertilizer(d):
    _poly(d, [(22, 34), (74, 34), (82, 86), (14, 86)], (200, 170, 120, 255))
    _poly(d, [(30, 20), (66, 20), (74, 34), (22, 34)], (180, 150, 100, 255))
    _line(d, [(28, 34), (68, 34)], (150, 90, 50, 255), 3)
    _line(d, [(48, 76), (48, 56)], (70, 140, 60, 255), 3)
    _ell(d, 48, 46, 66, 60, (120, 200, 110, 255), 2)
    _ell(d, 30, 46, 48, 60, (120, 200, 110, 255), 2)


def icon_bandage(d):
    _poly(d, [(12, 58), (58, 12), (84, 38), (38, 84)], (240, 226, 200, 255))
    _poly(d, [(34, 50), (50, 34), (62, 46), (46, 62)], (255, 255, 255, 255), 2)
    _line(d, [(48, 40), (48, 56)], (220, 60, 60, 255), 3)
    _line(d, [(40, 48), (56, 48)], (220, 60, 60, 255), 3)


def icon_bomb(d):
    _line(d, [(58, 30), (68, 16), (80, 14)], (190, 150, 100, 255), 3)
    _rect(d, 46, 22, 66, 36, (70, 70, 80, 255), 3)
    _ell(d, 12, 28, 80, 90, (50, 50, 62, 255))
    _ell(d, 26, 40, 42, 54, (130, 130, 150, 255), 0)
    _poly(d, [(80, 4), (84, 11), (92, 12), (86, 17), (88, 25), (80, 20), (73, 24), (75, 16), (70, 10), (77, 10)], (255, 200, 60, 255), 2)


def icon_scarecrow_kit(d):
    _line(d, [(48, 90), (48, 40)], (150, 100, 60, 255), 5)
    _line(d, [(16, 52), (80, 52)], (150, 100, 60, 255), 5)
    _poly(d, [(30, 46), (66, 46), (62, 74), (34, 74)], (200, 72, 58, 255))
    _ell(d, 32, 14, 64, 46, (216, 190, 142, 255))
    _poly(d, [(22, 22), (74, 22), (60, 6), (36, 6)], (138, 90, 44, 255))
    _ell(d, 39, 26, 45, 32, INK, 0)
    _ell(d, 51, 26, 57, 32, INK, 0)


def icon_seed_pouch(d):
    _poly(d, [(30, 30), (66, 30), (84, 78), (60, 90), (36, 90), (12, 78)], (200, 170, 120, 255))
    _poly(d, [(34, 12), (48, 18), (62, 12), (66, 30), (30, 30)], (216, 190, 142, 255))
    _line(d, [(28, 30), (68, 30)], (190, 60, 60, 255), 3)
    for (x, y) in [(40, 56), (54, 50), (50, 68), (36, 72), (62, 70)]:
        _ell(d, x - 5, y - 4, x + 5, y + 4, (110, 80, 50, 255), 2)


def icon_build_kit(d):
    _rect(d, 10, 40, 86, 84, (190, 80, 60, 255), 6)
    _rect(d, 34, 26, 62, 44, (0, 0, 0, 0), 6, 5)
    _rect(d, 10, 54, 86, 64, (150, 60, 46, 255), 0)
    _rect(d, 40, 50, 56, 68, (230, 200, 90, 255), 3)


def icon_arrows(d):
    for dx in (-18, 0, 18):
        _line(d, [(48 + dx, 86), (48 + dx, 26)], (190, 150, 100, 255), 3)
        _poly(d, [(48 + dx, 8), (58 + dx, 28), (38 + dx, 28)], (170, 174, 184, 255), 2)
        _poly(d, [(40 + dx, 74), (56 + dx, 74), (56 + dx, 90), (48 + dx, 84), (40 + dx, 90)], (220, 70, 60, 255), 2)
    _rect(d, 16, 46, 80, 58, (150, 100, 60, 255), 4)


def icon_upgrade_bench(d):
    _rect(d, 8, 44, 88, 58, (190, 140, 84, 255), 4)
    _rect(d, 16, 58, 28, 90, (130, 90, 52, 255), 3)
    _rect(d, 68, 58, 80, 90, (130, 90, 52, 255), 3)
    _line(d, [(30, 40), (56, 16)], (150, 100, 60, 255), 4)
    _rect(d, 48, 6, 72, 22, (120, 122, 134, 255), 4)
    _poly(d, [(76, 40), (84, 24), (92, 40), (88, 40), (88, 52), (80, 52), (80, 40)], (110, 230, 110, 255), 2)


def icon_upgrade_pot(d):
    d.pieslice([10 * S, 10 * S, 80 * S, 90 * S], 0, 180, fill=(70, 70, 80, 255), outline=INK, width=3 * S)
    _rect(d, 6, 44, 84, 56, (90, 90, 104, 255), 5)
    _ell(d, 20, 36, 70, 52, (200, 130, 50, 255))
    _poly(d, [(76, 30), (84, 12), (92, 30), (88, 30), (88, 42), (80, 42), (80, 30)], (110, 230, 110, 255), 2)


def icon_unknown(d):
    _rect(d, 14, 14, 82, 82, (130, 110, 90, 255), 12)
    d.arc([34 * S, 26 * S, 62 * S, 54 * S], 180, 450, fill=(255, 240, 210, 255), width=7 * S)
    d.line(_p([(48, 54), (48, 62)]), fill=(255, 240, 210, 255), width=7 * S)
    d.ellipse([44 * S, 68 * S, 52 * S, 76 * S], fill=(255, 240, 210, 255))


ICON_JOBS = {
    "fish": icon_fish, "berry": icon_berry, "herb": icon_herb, "meal_skewer": icon_meal_skewer,
    "meal_salad": icon_meal_salad, "meal_stew": icon_meal_stew, "meal_pie": icon_meal_pie, "meal_tea": icon_meal_tea,
    "meal_cake": icon_meal_cake, "meal_feast": icon_meal_feast, "fertilizer": icon_fertilizer, "bandage": icon_bandage,
    "bomb": icon_bomb, "scarecrow_kit": icon_scarecrow_kit, "seed_pouch": icon_seed_pouch, "build_kit": icon_build_kit,
    "arrows": icon_arrows, "upgrade_bench": icon_upgrade_bench, "upgrade_pot": icon_upgrade_pot, "unknown": icon_unknown,
}


def render_icons():
    written = []
    for name, fn in ICON_JOBS.items():
        img, d = _canvas()
        fn(d)
        written.append(rb.save(img.resize((96, 96), Image.LANCZOS), os.path.join(ICONS, name + ".png")))
    print("wrote", len(written), "icons in", os.path.relpath(ICONS, ROOT))
    return written


JOBS = {
    "workbench": lambda: _small(build_workbench(), 230, 170, base=40),
    "cooking_pot": lambda: _small(build_cooking_pot(), 170, 170, base=34),
    "scarecrow": lambda: _small(build_scarecrow(), 170, 220, base=20),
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
    written = []
    if not args or "icons" in args:
        written += render_icons()
    names = [n for n in JOBS if not args or any(n.startswith(a) for a in args)]
    if names:
        with Pool(min(len(names), os.cpu_count() or 2)) as pool:
            done = pool.map(_job, names)
        for name, arr in done:
            written.append(rb.save(Image.fromarray(arr), os.path.join(OUT, name + ".png")))
            print("wrote", os.path.relpath(written[-1], ROOT), arr.shape[1], "x", arr.shape[0])
    if preview:
        os.makedirs(preview, exist_ok=True)
        thumbs = [Image.open(p).convert("RGBA") for p in written]
        w = min(sum(t.width + 12 for t in thumbs) + 12, 1600)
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
        sheet.save(os.path.join(preview, "craft_sheet.png"))
        print("preview:", os.path.join(preview, "craft_sheet.png"))


if __name__ == "__main__":
    main()
