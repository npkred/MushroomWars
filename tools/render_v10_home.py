#!/usr/bin/env python3
"""v0.10 HOME: furniture you buy for the red house, the catalog table, the flower chest
and the house background they stand in.

    python3 tools/render_v10_home.py              # everything
    python3 tools/render_v10_home.py floor wall   # groups: floor wall rugs fixtures room
    python3 tools/render_v10_home.py --preview=<folder>   # also a contact sheet (sheet.png) there

Uses the v0.6 numpy deferred renderer of tools/render_props.py (same light rig, same
materials, same outline), so the new pieces sit next to the old bed, table and chest.
Everything is drawn at 2x and shown at scale 0.5. Deterministic (fixed seeds).

Sizes and anchors are part of the contract with data/furniture/furniture_catalog.gd:
  * floor pieces: the feet stand FEET (10) px above the bottom edge (room for the shadow);
  * wall pieces: WALL_PAD (24) px of soft wall shadow on the right and bottom;
  * rugs: flat, centred.
The room background (interiors/hd/house_red_home.png) is the v0.6 red house WITHOUT the
jar shelf, clock, painting and rug: those are furniture pieces now (home/hd/*.png).
"""
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_props as rp  # noqa: E402
from render_props import (BRASS, DARK_STEEL, FLOWER_COLOURS, LEAF, STEEL, STEM, WOOD_DARK, Canvas, Mat,  # noqa: E402
                          bezier, book_row, box, coin_stack, fabric, face_front, face_top, fbm, flower,
                          flower_vase, ground_normals, jar, lin, mix, plank_grain, potted_flower, quilt_tex,
                          rect, ring_tube, smoothstep, stem, terracotta, trophy, turned_leg, wood_grain)

OUT_DIR = "home/hd"
FEET = 10        # floor pieces: px between the feet line and the bottom of the image
WALL_PAD = 24    # wall pieces: extra px right + bottom for the baked wall shadow
PREVIEW_DIR = ""  # set by --preview=<folder>
SHEET = []       # (name, image) for the contact sheet


def out(img, name):
    rp.save(img, f"{OUT_DIR}/{name}.png")
    SHEET.append((name, img))
    return img


def render(c, shadow_len=22, outline=2.5):
    return c.render(outline=outline, inner=1.2, inner_alpha=0.5, shadow_len=shadow_len)


def with_wall_shadow(img, dx=10, dy=12, blur=8, strength=0.38):
    """A wall prop on a padded canvas with the soft shadow it casts on the wall behind it
    (the v0.6 rooms baked that shadow into the background; movable pieces carry their own)."""
    w, h = img.size
    big = Image.new("RGBA", (w + WALL_PAD, h + WALL_PAD), (0, 0, 0, 0))
    a = np.zeros((h + WALL_PAD, w + WALL_PAD), np.float32)
    a[:h, :w] = np.asarray(img).astype(np.float32)[..., 3] / 255.0
    sh = ndimage.gaussian_filter(ndimage.shift(a, (dy, dx), order=1), blur) * strength
    arr = np.zeros((h + WALL_PAD, w + WALL_PAD, 4), np.float32)
    arr[..., :3] = np.array((0.10, 0.06, 0.04))
    arr[..., 3] = np.clip(sh, 0, 1)
    big.alpha_composite(Image.fromarray((arr * 255 + 0.5).astype(np.uint8), "RGBA"))
    big.alpha_composite(img)
    return big


def bulge(cx, half, depth):
    """Cylinder-like depth for a front face: deepest in the middle, 0 at cx +- half."""
    return lambda X, Y: depth * np.sqrt(np.clip(1 - ((X - cx) / half) ** 2, 0, 1))


# =============================================================================
# Floor pieces
# =============================================================================

def render_armchair():
    w, h = 230, 236
    c = Canvas(w, h, ss=3)
    base = h - FEET
    red = (186, 44, 46)
    cloth = Mat(red, spec=0.16, shin=12, trans=0.2)
    ctex = fabric(red, 3, 0.07)
    dark = fabric((150, 32, 38), 4, 0.07)
    wood = Mat((112, 70, 38), spec=0.45, shin=40, env=0.5)
    # feet
    for x in (34, 196):
        turned_leg(c, x, base - 24, base, 20, 8, wood, tex=wood_grain(wood, 1, 2))
    for x in (56, 174):
        turned_leg(c, x, base - 30, base - 12, 4, 6, wood.but(col=np.asarray(wood.col) * 0.6))
    # high back with a rounded top + deep buttons
    top = [(115 + math.cos(a) * 78, 66 - math.sin(a) * 40) for a in np.linspace(0, math.pi, 22)]
    back = [(193, base - 60)] + top + [(37, base - 60)]
    tuft = lambda X, Y: -2.2 * (np.exp(-(((X - 86) ** 2 + (Y - 84) ** 2) / 60.0)) + np.exp(-(((X - 144) ** 2 + (Y - 84) ** 2) / 60.0))
                                + np.exp(-(((X - 115) ** 2 + (Y - 112) ** 2) / 60.0)))
    face_front(c, back, 8, cloth, bevel=14, height=9, tex=ctex, zfn=tuft, dome=3.0)
    for bx, by in ((86, 84), (144, 84), (115, 112)):
        c.sphere((bx, by, 17.5), 3.2, Mat((120, 24, 30), spec=0.4))
    # seat: front panel + the cushion on top
    face_front(c, rect(48, base - 62, 182, base - 22), 24, cloth, bevel=5, height=3, tex=dark)
    face_top(c, rect(52, base - 88, 178, base - 56), base - 56, 27, cloth, bevel=9, height=5, tex=ctex)
    face_front(c, rect(52, base - 60, 178, base - 44), 30, cloth, bevel=7, height=5, tex=ctex, dome=1.5)
    # piping along the cushion's front edge
    c.tube([(56, base - 58, 36), (174, base - 58, 36)], 1.6, Mat((236, 214, 170), spec=0.2))
    # skirt board
    face_front(c, rect(26, base - 26, 204, base - 14), 26, wood, bevel=3, tex=plank_grain(wood.col, seed=5))
    # rolled arms: a side panel with a round roll on top
    for x0, x1 in ((16, 60), (170, 214)):
        cx = (x0 + x1) / 2
        face_front(c, rect(x0, base - 96, x1, base - 20), 30, cloth, bevel=8, height=5, tex=ctex, zfn=bulge(cx, 26, 4.0))
        c.ellipsoid((cx, base - 102, 33), (25, 21, 12), cloth, tex=ctex)
        # the spiral seam of the roll
        ring_tube(c, cx, base - 102, 12, 44.5, 1.2, Mat((120, 24, 30), spec=0.2), n=28)
        c.sphere((cx, base - 102, 46), 3.4, Mat((236, 214, 170), spec=0.3))
    # a little golden cushion with a button
    cush = fabric((238, 190, 78), 6, 0.09)
    c.ellipsoid((132, base - 86, 36), (30, 22, 9), Mat((238, 190, 78), spec=0.15, trans=0.2), rot=-0.18, tex=cush,
                bump=lambda ctx: (fbm(ctx["X"] * 0.07, ctx["Y"] * 0.1, 2, seed=3) * 1.2
                                  - 2.0 * np.exp(-(ctx["u"] ** 2 + ctx["v"] ** 2) / 0.02)) * ctx["w"])
    c.sphere((132, base - 86, 44.5), 2.6, Mat((150, 40, 44), spec=0.4))
    c.shadow_blob(115, base + 1, 104, 10, alpha=0.42)
    return render(c)


def render_floor_lamp():
    w, h = 110, 262
    c = Canvas(w, h, ss=3)
    base = h - FEET
    cx = w / 2
    brass = BRASS.but(col=(206, 156, 70))
    # foot: a stepped round base
    c.ellipsoid((cx, base - 5, 10), (30, 8, 8), brass)
    c.ellipsoid((cx, base - 11, 12), (18, 6, 8), brass)
    # pole with two turned collars
    c.tube([(cx, base - 12, 12), (cx, 84, 12)], 3.4, brass)
    for y in (base - 70, 120):
        c.ellipsoid((cx, y, 13), (6.5, 4.5, 6), brass)
    # shade: a glowing pleated cone
    y0, y1 = 22, 96
    shade = [(cx - 24, y0), (cx + 24, y0), (cx + 44, y1), (cx - 44, y1)]

    def shade_tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        t = (Y - y0) / (y1 - y0)
        half = 24 + 20 * t
        u = (X - cx) / half
        pleat = 0.82 + 0.18 * np.cos(np.arcsin(np.clip(u, -1, 1)) * 14.0)
        warm = mix(lin((255, 214, 150)), lin((236, 150, 84)), smoothstep(0.1, 1.0, np.abs(u)) * 0.7 + 0.3 * (1 - t))
        return warm * pleat[..., None]
    glow = Mat((250, 200, 130), spec=0.1, shin=10, trans=0.6, emit=lin((255, 190, 110)) * 0.55)
    c.slab(shade, 14, 1.5, glow, bevel=3, tex=shade_tex,
           zfn=lambda X, Y: 16.0 * np.sqrt(np.clip(1 - ((X - cx) / (26 + 20 * (Y - y0) / (y1 - y0))) ** 2, 0, 1)))
    trim = Mat((150, 40, 44), spec=0.2)
    c.tube([(cx - 44, y1, 16), (cx - 22, y1 + 3, 29), (cx, y1 + 4, 31), (cx + 22, y1 + 3, 29), (cx + 44, y1, 16)], 2.4, trim)
    c.tube([(cx - 24, y0, 16), (cx, y0 + 2, 30), (cx + 24, y0, 16)], 2.0, trim)
    c.sphere((cx, y0 - 5, 20), 4.5, brass)
    # pull chain
    c.tube([(cx + 14, y1 + 2, 30), (cx + 15, y1 + 26, 30)], 0.8, brass)
    c.sphere((cx + 15, y1 + 29, 30), 2.6, brass)
    c.shadow_blob(cx + 2, base + 1, 34, 7, alpha=0.4)
    return render(c, shadow_len=16)


def render_flower_stand():
    w, h = 124, 236
    c = Canvas(w, h, ss=3)
    base = h - FEET
    cx = w / 2
    wood = Mat((150, 98, 54), spec=0.5, shin=45, env=0.7)
    gt = wood_grain(wood, 1, 4)
    # three splayed feet + the turned column
    for dx, z in ((-34, 12), (34, 12), (4, 22)):
        c.tube([(cx, base - 34, 12), (cx + dx * 0.5, base - 16, z - 2), (cx + dx, base - 2, z)], [6, 5, 4], wood, tex=gt)
        c.sphere((cx + dx, base - 3, z), 4.5, wood)
    turned_leg(c, cx, 124, base - 30, 12, 9.5, wood, tex=gt)
    # round top (seen from above at the game's tilt) with a lace doily
    c.ellipsoid((cx, 118, 14), (50, 15, 6), wood, tex=lambda ctx: wood.col * (0.8 + 0.3 * (
        np.sin((np.hypot(ctx["u"], ctx["v"]) * 7 + fbm(ctx["X"] * 0.05, ctx["Y"] * 0.2, 2, seed=2)) * 3.0) * 0.5 + 0.5))[..., None])
    c.ellipsoid((cx, 114, 20.5), (32, 9, 0.8), Mat((248, 244, 236), spec=0.1, trans=0.3),
                tex=lambda ctx: lin((248, 244, 236)) * (0.84 + 0.16 * (np.cos(np.arctan2(ctx["v"], ctx["u"]) * 14) > 0))[..., None])
    rng = np.random.default_rng(31)
    # a fat blue-glazed vase with a bunch of poppies and a gold one
    glaze = Mat((60, 110, 170), spec=1.1, shin=70, env=1.0)
    c.ellipsoid((cx, 96, 24), (17, 20, 13), glaze, clip=lambda ctx: ctx["v"] > -0.8,
                tex=lambda ctx: mix(lin((60, 110, 170)), lin((236, 232, 220)), (np.abs(ctx["v"] - 0.1) < 0.12)[..., None] * 1.0))
    c.tube([(cx, 80, 24), (cx, 72, 24)], 8.5, glaze)
    c.ellipsoid((cx, 71, 26), (10, 3.4, 4), glaze)
    for k, (dx, top_y, col, r) in enumerate(((-26, 34, "red", 12.5), (-8, 16, "red", 13.5), (12, 28, "gold", 12.0), (28, 44, "red", 12.0))):
        top = (cx + dx, top_y, 30 + k)
        stem(c, bezier((cx + dx * 0.15, 72, 26), (cx + dx * 0.5, (72 + top_y) / 2, 28), top, 6), 1.5, 1.2)
        flower(c, top, (dx / 40.0, -0.55, 0.8), r, FLOWER_COLOURS[col], rng, golden=col == "gold")
    for dx, y, rot in ((-20, 58, 0.7), (22, 62, -0.6)):
        c.ellipsoid((cx + dx, y, 28), (13, 5, 2), LEAF.but(col=(70, 140, 60)), rot=rot)
    c.shadow_blob(cx + 2, base + 1, 44, 8, alpha=0.4)
    return render(c, shadow_len=18)


def render_pouf():
    w, h = 124, 104
    c = Canvas(w, h, ss=3)
    base = h - FEET
    cx = w / 2
    cols = [(52, 96, 190), (240, 206, 96), (236, 226, 200), (40, 70, 150), (214, 120, 60)]
    qtex = quilt_tex(cols, 20, 5, pattern="patch")
    cloth = Mat(cols[0], spec=0.16, shin=12, trans=0.2)
    body = lambda ctx: qtex(ctx) * (0.86 + 0.14 * ctx["w"])[..., None]
    c.ellipsoid((cx, base - 34, 8), (54, 36, 34), cloth, tex=body,
                bump=lambda ctx: (1.3 * np.abs(np.sin(ctx["X"] * math.pi / 20.0)) ** 0.5 + fbm(ctx["X"] * 0.06, ctx["Y"] * 0.1, 2, seed=4)) * ctx["w"])
    # the seam around the top and a big button
    top = [(cx + math.cos(a) * 40, base - 52 + math.sin(a) * 13, 30 + 8 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 40)]
    c.tube(top, 1.4, Mat((244, 232, 206), spec=0.2))
    c.ellipsoid((cx, base - 56, 38), (7, 4.5, 3), Mat((214, 60, 50), spec=0.5, shin=30))
    c.shadow_blob(cx + 2, base, 52, 8, alpha=0.42)
    return render(c, shadow_len=14)


def render_nightstand():
    w, h = 124, 204
    c = Canvas(w, h, ss=3)
    base = h - FEET
    wood = Mat((132, 84, 46), spec=0.45, shin=40, env=0.6)
    g = plank_grain(wood.col, seed=14)
    for x in (22, 102):
        turned_leg(c, x, base - 20, base, 16, 6.5, wood, tex=wood_grain(wood, 1, 3))
    y_top = 96
    box(c, 10, 114, y_top - 26, y_top, base - 16, 18, wood, top_tex=g, front_tex=plank_grain(wood.col, seed=15, along_x=False), bevel=3)
    # a drawer with a brass knob and an open shelf with two books
    face_front(c, rect(20, y_top + 10, 104, y_top + 40), 20.5, wood.but(col=np.asarray(wood.col) * 1.12), bevel=5, height=2.5, tex=g, dome=1.0)
    c.sphere((62, y_top + 25, 25), 4.2, BRASS)
    face_front(c, rect(20, y_top + 48, 104, base - 22), 16, wood.but(col=np.asarray(wood.col) * 0.4), bevel=1, height=0.5)
    rng = np.random.default_rng(8)
    book_row(c, 26, 78, base - 23, 18.5, rng, 30)
    # on top: a candle in a brass holder (lit), a tiny book
    c.ellipsoid((40, y_top - 12, 24), (17, 5.5, 3), BRASS)
    c.tube([(40, y_top - 14, 25), (40, y_top - 20, 25)], 7, BRASS)
    c.tube([(40, y_top - 20, 26), (40, y_top - 50, 26)], 5.5, Mat((240, 232, 214), spec=0.3, trans=0.5))
    c.ellipsoid((40, y_top - 59, 28), (3.2, 7.5, 3.2), Mat((255, 206, 110), emit=lin((255, 196, 90)) * 3.0))
    ring_tube(c, 60, y_top - 13, 5, 26, 1.4, BRASS, n=16)
    face_top(c, rect(70, y_top - 20, 104, y_top - 6), y_top - 6, 22, Mat((60, 110, 70), spec=0.3), bevel=2, height=4)
    face_front(c, rect(70, y_top - 7, 104, y_top - 2), 25, Mat((236, 228, 206), spec=0.1), bevel=1, height=0.6)
    c.shadow_blob(64, base + 1, 54, 8, alpha=0.42)
    return render(c, shadow_len=18)


def render_stove():
    w, h = 214, 306
    c = Canvas(w, h, ss=3)
    base = h - FEET
    cx = 100
    iron = Mat((62, 62, 70), spec=0.7, shin=28, metal=0.55, env=0.25)
    cast = lambda ctx: iron.col * (0.82 + 0.3 * (fbm(ctx["X"] * 0.22, ctx["Y"] * 0.22, 3, seed=6) * 0.5 + 0.5))[..., None]
    # stove pipe going up (behind the body), with a collar
    px = cx + 38
    c.tube([(px, 124, 6), (px, 6, 6)], 15, iron.but(col=(48, 48, 54)), tex=lambda ctx: lin((48, 48, 54)) * (0.8 + 0.25 * (np.abs(ctx["v"]) < 0.25))[..., None])
    c.tube([(px, 62, 7), (px, 54, 7)], 17.5, iron)
    # legs
    for x, z in ((cx - 54, 22), (cx + 54, 22), (cx, 30)):
        c.tube([(x * 0.9 + cx * 0.1, base - 38, z - 6), (x, base - 12, z), (x + (x - cx) * 0.12, base - 3, z)], [8, 6, 5], iron)
        c.ellipsoid((x + (x - cx) * 0.14, base - 3, z), (8, 4, 5), iron)
    # pot belly
    y0, y1 = 122, base - 30
    belly = []
    for t in np.linspace(0, 1, 16):
        half = 58 + 16 * math.sin(t * math.pi) ** 0.8
        belly.append((cx + half, y0 + (y1 - y0) * t))
    belly += [(2 * cx - x, y) for x, y in reversed(belly)]
    c.slab(belly, 10, 2, iron, bevel=5, tex=cast,
           zfn=lambda X, Y: 30.0 * np.sqrt(np.clip(1 - ((X - cx) / (60 + 16 * np.sin(np.clip((Y - y0) / (y1 - y0), 0, 1) * math.pi) ** 0.8)) ** 2, 0, 1)))
    for y in (y0 + 10, y1 - 12):
        half = 60 + 16 * math.sin((y - y0) / (y1 - y0) * math.pi) ** 0.8
        c.tube([(cx - half + dx, y, 12 + 30 * math.sqrt(max(0.0, 1 - ((dx - half) / half) ** 2))) for dx in np.linspace(0, 2 * half, 18)], 2.6, iron.but(col=(40, 40, 46)))
    # the fire door: frame, glowing mica windows, a handle
    dx0, dx1, dy0, dy1 = cx - 36, cx + 36, y0 + 34, y1 - 30
    c.slab(rect(dx0, dy0, dx1, dy1), 41, 3, iron.but(col=(44, 44, 50)), bevel=4, tex=cast)
    for k in range(3):
        for j in range(2):
            wx0 = dx0 + 9 + k * 20
            wy0 = dy0 + 9 + j * ((dy1 - dy0 - 18) / 2)
            hot = lin((255, 150, 50)) * (2.2 - 0.5 * j)
            c.slab(rect(wx0, wy0, wx0 + 14, wy0 + (dy1 - dy0 - 26) / 2), 44.5, 0.8, Mat((255, 150, 50), spec=0.6, emit=hot), bevel=2)
    c.tube([(dx1 + 2, (dy0 + dy1) / 2 - 8, 46), (dx1 + 8, (dy0 + dy1) / 2, 48), (dx1 + 2, (dy0 + dy1) / 2 + 8, 46)], 2.2, BRASS)
    # ash door below
    c.slab(rect(cx - 24, y1 - 22, cx + 24, y1 - 8), 38, 2, iron.but(col=(44, 44, 50)), bevel=3)
    c.sphere((cx, y1 - 15, 42), 3, BRASS)
    # top plate
    c.ellipsoid((cx, y0 - 2, 18), (70, 15, 14), iron, tex=cast)
    c.ellipsoid((cx - 20, y0 - 6, 31), (28, 7, 1.2), iron.but(col=(40, 40, 46)))
    # a copper kettle, steaming away
    copper = Mat((206, 118, 66), spec=1.2, shin=60, metal=1.0)
    kx, ky = cx - 20, y0 - 26
    c.ellipsoid((kx, ky, 36), (27, 20, 18), copper, clip=lambda ctx: ctx["v"] < 0.75)
    c.ellipsoid((kx, ky - 17, 38), (12, 4, 6), copper.but(col=(170, 92, 50)))
    c.sphere((kx, ky - 23, 38), 4, Mat((40, 30, 26), spec=0.4))
    c.tube([(kx - 24, ky - 2, 38), (kx - 38, ky - 12, 38), (kx - 44, ky - 22, 38)], [6, 4.5, 3.2], copper)
    c.tube([(kx - 14, ky - 14, 30), (kx - 8, ky - 38, 30), (kx + 10, ky - 38, 30), (kx + 16, ky - 14, 30)], 2.4, Mat((40, 30, 26), spec=0.4))
    c.shadow_blob(cx + 4, base, 84, 10, alpha=0.44)
    return render(c, shadow_len=24)


def render_gramophone():
    w, h = 150, 250
    c = Canvas(w, h, ss=3)
    base = h - FEET
    wood = Mat((104, 62, 34), spec=0.55, shin=50, env=0.7)
    g = plank_grain(wood.col, seed=22)
    # a slim side table
    for x, z, k in ((24, 16, 1.0), (106, 16, 1.0), (38, 2, 0.6), (92, 2, 0.6)):
        turned_leg(c, x, 158, base - (0 if k == 1.0 else 16), z, 6.5 * (0.8 + 0.2 * k), wood.but(col=np.asarray(wood.col) * k),
                   tex=wood_grain(wood, 1, 3) if k == 1.0 else None)
    box(c, 10, 120, 132, 152, 164, 18, wood, top_tex=g, front_tex=g, bevel=3)
    # the box with a crank
    lac = Mat((126, 44, 36), spec=0.8, shin=60, env=0.8)
    box(c, 30, 100, 112, 124, 146, 22, lac, top_tex=plank_grain(lac.col, seed=23), front_tex=plank_grain(lac.col, seed=24), bevel=3)
    c.tube([(100, 134, 24), (112, 134, 26), (112, 124, 26)], 1.8, BRASS)
    c.sphere((112, 122, 26), 3.4, Mat((30, 24, 22), spec=0.5))
    # record + arm
    c.ellipsoid((62, 116, 26.5), (27, 8.5, 1.2), Mat((26, 24, 28), spec=1.0, shin=80, env=0.9),
                tex=lambda ctx: lin((26, 24, 28)) * (0.7 + 0.6 * (np.sin(np.hypot(ctx["u"], ctx["v"]) * 40) > 0.3))[..., None])
    c.ellipsoid((62, 116, 28), (8, 2.6, 0.8), Mat((214, 60, 50), spec=0.4))
    # the horn: a brass trumpet opening toward the upper right
    horn = BRASS.but(col=(226, 172, 70))
    path = [(84, 112, 30), (90, 96, 32), (92, 78, 34), (100, 58, 38), (112, 42, 44)]
    c.tube(path, [3.0, 4.0, 7.0, 15.0, 30.0], horn)
    # the mouth: a dark throat with a bright rolled rim
    c.ellipsoid((117, 36, 62), (27, 31, 4), Mat((120, 70, 30), spec=0.6, metal=1.0), rot=0.5,
                tex=lambda ctx: mix(lin((70, 36, 16)), lin((226, 172, 70)), smoothstep(0.15, 1.0, np.hypot(ctx["u"], ctx["v"]))[..., None] ** 1.5))
    rim = [(117 + 27 * math.cos(a) * math.cos(0.5) - 31 * math.sin(a) * math.sin(0.5),
            36 + 27 * math.cos(a) * math.sin(0.5) + 31 * math.sin(a) * math.cos(0.5), 64) for a in np.linspace(0, 2 * math.pi, 44)]
    c.tube(rim, 2.4, horn)
    # petal ribs inside the horn
    for a in np.linspace(0, 2 * math.pi, 9)[:-1]:
        ex = 117 + 25 * math.cos(a) * math.cos(0.5) - 29 * math.sin(a) * math.sin(0.5)
        ey = 36 + 25 * math.cos(a) * math.sin(0.5) + 29 * math.sin(a) * math.cos(0.5)
        c.tube([(117, 36, 66), (ex, ey, 66)], 0.7, Mat((150, 100, 40), spec=0.4, metal=1.0))
    c.shadow_blob(68, base + 1, 62, 8, alpha=0.42)
    return render(c, shadow_len=18)


def render_tub():
    w, h = 246, 190
    c = Canvas(w, h, ss=3)
    base = h - FEET
    cx = w / 2
    wood = Mat((160, 106, 60), spec=0.35, shin=30)
    y0, y1 = 78, base - 2

    def staves(ctx):
        X, Y = ctx["X"], ctx["Y"]
        k = np.floor((X - 10) / 19.0)
        col = wood.col * (0.8 + 0.25 * ((k * 37) % 5) / 5.0)[..., None]
        gap = ((X - 10) % 19.0) < 1.4
        col = col * (0.88 + 0.2 * (fbm(X * 0.3, Y * 0.03, 3, seed=4) * 0.5 + 0.5))[..., None]
        return np.where(gap[..., None], col * 0.45, col)
    body = [(18, y0), (w - 18, y0), (w - 34, y1), (34, y1)]
    zb = lambda X, Y: 26.0 * np.sqrt(np.clip(1 - ((X - cx) / (cx - 14)) ** 2, 0, 1))
    c.slab(body, 10, 2, wood, bevel=4, zfn=zb, tex=staves)
    for y, inset in ((y0 + 16, 21), (y1 - 16, 31)):
        c.slab(rect(inset, y - 5, w - inset, y + 5), 10, 2.5, DARK_STEEL.but(col=(84, 84, 92)), bevel=2, zfn=lambda X, Y: zb(X, Y) + 1.2)
    # the rim (an ellipse seen from above) and the water
    c.ellipsoid((cx, y0, 12), (cx - 12, 24, 24), wood.but(col=(130, 84, 46)))
    c.ellipsoid((cx, y0 - 2, 22), (cx - 24, 17, 12), Mat((120, 180, 214), spec=1.2, shin=80, env=1.2))
    # foam: a pile of soap bubbles
    rng = np.random.default_rng(12)
    foam = Mat((250, 250, 255), spec=0.9, shin=50, env=0.5, trans=0.6)
    for k in range(70):
        a, r = rng.uniform(0, 2 * math.pi), math.sqrt(rng.uniform(0, 1))
        bx = cx + math.cos(a) * r * (cx - 36)
        by = y0 - 6 + math.sin(a) * r * 12 - (1 - r) * 16
        br = rng.uniform(6, 13) * (1.15 - 0.4 * r)
        c.sphere((bx, by, 30 + (1 - r) * 12 + rng.uniform(0, 3)), br, foam)
    for bx, by, br in ((40, 30, 7), (58, 14, 4.5), (204, 22, 6), (190, 44, 3.5)):
        c.sphere((bx, by, 40), br, Mat((214, 236, 250), spec=1.6, shin=120, env=1.6, trans=0.7))
    # the rubber duck
    duck = Mat((255, 206, 40), spec=0.8, shin=50, env=0.4)
    dx, dy = cx + 44, y0 - 26
    c.ellipsoid((dx, dy + 6, 52), (20, 13, 12), duck)
    c.ellipsoid((dx - 16, dy + 2, 50), (8, 6, 5), duck, rot=-0.5)
    c.sphere((dx + 10, dy - 10, 56), 10.5, duck)
    c.ellipsoid((dx + 21, dy - 8, 58), (7, 3.4, 4), Mat((240, 120, 30), spec=0.6))
    c.sphere((dx + 12, dy - 13, 66), 1.9, Mat((20, 16, 14), spec=1.0, shin=90))
    # a towel over the rim
    towel = quilt_tex([(214, 60, 50), (244, 236, 220)], 9, 1, pattern="none")
    face_front(c, [(30, y0 - 12), (76, y0 - 6), (74, y0 + 50), (32, y0 + 46)], 40, Mat((214, 60, 50), spec=0.1, trans=0.2), bevel=5, height=3,
               tex=towel, zfn=lambda X, Y: 1.8 * np.sin(X * 0.3))
    c.shadow_blob(cx + 3, base + 1, cx - 24, 10, alpha=0.44)
    return render(c, shadow_len=22)


# =============================================================================
# Rugs (flat on the floor)
# =============================================================================

def render_rug_sun(w=480, h=184, seed=9):
    """A sunflower rug: seed-brown middle, two rings of petals, a leaf-green border."""
    c = Canvas(w, h, ss=2)
    s = c.ss
    Hs, Ws = c.z.shape
    ys = (np.arange(Hs, dtype=np.float32) + 0.5) / s
    xs = (np.arange(Ws, dtype=np.float32) + 0.5) / s
    X, Y = np.meshgrid(xs, ys)
    u = (X - w / 2) / (w / 2 - 4)
    v = (Y - h / 2) / (h / 2 - 4)
    d = np.hypot(u, v)
    ang = np.arctan2(v, u)
    mask = d < 1
    fib = fbm(X * 0.5, Y * 0.5, 2, seed=seed) * 0.5 + 0.5
    alb = np.broadcast_to(lin((70, 130, 60)), X.shape + (3,)).copy()          # green border
    alb[d < 0.9] = lin((40, 96, 50))
    petal_out = 0.62 + 0.22 * np.abs(np.cos(ang * 9))
    alb[d < petal_out] = lin((250, 196, 50))
    petal_in = 0.46 + 0.16 * np.abs(np.cos(ang * 9 + math.pi / 2))
    alb[d < petal_in] = lin((255, 222, 110))
    alb[d < 0.34] = lin((110, 66, 34))
    seeds = (np.sin(d * 70 + ang * 6) > 0.55) & (d < 0.32)
    alb[seeds] = lin((70, 40, 22))
    alb[(d > 0.955)] = lin((236, 222, 190))                                   # fringe
    hgt = (1.4 + 0.5 * fib + 0.5 * (d < petal_out)) * smoothstep(1.0, 0.92, d)
    alb = alb * (0.84 + 0.22 * fib)[..., None] * (0.92 + 0.08 * np.sin(X * 2.4) * np.sin(Y * 2.4))[..., None]
    n = ground_normals(hgt, s)
    c.write((slice(None), slice(None)), mask, hgt.astype(np.float32), n.astype(np.float32), alb,
            Mat((200, 160, 50), spec=0.05, shin=8, trans=0.2), oid=2)
    sh = ndimage.gaussian_filter(ndimage.shift(mask.astype(np.float32), (2 * s, 2 * s), order=1), 3 * s)
    c.ground_shadow = np.clip(sh * 0.3, 0, 1)
    return c.render(outline=0.0, inner=0.0, shadows=False, ao=False)


# =============================================================================
# Wall pieces
# =============================================================================

def items_jars_home(c, rng, yb):
    jar(c, 36, yb, 16, 46, 15, (230, 150, 40))
    jar(c, 72, yb, 16, 36, 13, (180, 30, 40), lid=(90, 120, 60))
    book_row(c, 94, 150, yb, 14, rng, 50)
    jar(c, 174, yb, 16, 40, 14, (120, 170, 60), lid=(200, 170, 60))
    potted_flower(c, 208, yb, 16, "red", rng, 0.8)


MEDAL_STANDS = (30, 68, 172, 210)   # x of the four medal stands on the trophy shelf (2x px)


def items_trophy_home(c, rng, yb):
    # the big cup in the middle; the four little stands hold the medals (drawn in the game)
    gold = BRASS.but(col=(240, 190, 62))
    dark = WOOD_DARK.but(col=(92, 58, 32))
    x = 120
    face_front(c, rect(x - 17, yb - 9, x + 17, yb), 15, dark, bevel=2.5, height=2)
    c.tube([(x, yb - 9, 17), (x, yb - 22, 17)], [5.5, 3.2], gold)
    c.sphere((x, yb - 16, 18), 5.0, gold)
    cup = [(x - 19, yb - 52), (x + 19, yb - 52), (x + 15, yb - 34), (x + 6, yb - 23), (x - 6, yb - 23), (x - 15, yb - 34)]
    c.slab(cup, 12, 2, gold, bevel=3, zfn=lambda X, Y: 13.0 * np.sqrt(np.clip(1 - ((X - x) / 20.0) ** 2, 0, 1)))
    c.ellipsoid((x, yb - 52, 16), (19, 4.5, 9), gold.but(col=(150, 104, 30)))
    c.tube([(x - 19, yb - 52, 16), (x - 10, yb - 49.5, 24), (x, yb - 48.5, 26), (x + 10, yb - 49.5, 24), (x + 19, yb - 52, 16)], 1.6, gold)
    for e in (-1, 1):
        ring_tube(c, x + e * 21, yb - 40, 7, 16, 2.2, gold, n=22)
    # a star on the cup
    star = [(x + math.cos(a) * (6.5 if k % 2 == 0 else 2.8), yb - 39 + math.sin(a) * (6.5 if k % 2 == 0 else 2.8))
            for k, a in enumerate(np.linspace(-math.pi / 2, 1.5 * math.pi, 11)[:-1])]
    c.slab(star, 27, 0.8, Mat((255, 236, 150), spec=1.2, shin=60, metal=1.0), bevel=1.2)
    for sx in MEDAL_STANDS:
        face_front(c, rect(sx - 14, yb - 7, sx + 14, yb), 15, dark, bevel=2.5, height=2)
        face_top(c, rect(sx - 13, yb - 12, sx + 13, yb - 6), yb - 6, 15.5, Mat((150, 30, 34), spec=0.15), bevel=1.5, height=1)


def render_wall_lantern():
    w, h = 110, 176
    c = Canvas(w, h, ss=3)
    iron = DARK_STEEL.but(col=(70, 70, 78))
    # wall plate + a scrolled arm
    face_front(c, [(8, 18), (30, 10), (30, 92), (19, 104), (8, 92)], 4, iron, bevel=3, height=2.5)
    for y in (24, 84):
        c.sphere((19, y, 8), 2.6, STEEL)
    c.tube([(19, 70, 8), (40, 58, 12), (58, 40, 14), (72, 34, 14)], 3.0, iron)
    scroll = [(72 + 9 * math.cos(a) * (1 - a / 9.0), 25 + 9 * math.sin(a) * (1 - a / 9.0), 14) for a in np.linspace(math.pi / 2, math.pi / 2 + 5.0, 26)]
    c.tube(scroll, 2.2, iron)
    img = render(c, shadow_len=10, outline=2.2)
    ln = rp.prop_lantern(118)
    img.alpha_composite(ln, dest=(72 - ln.width // 2, 40))
    return img


def build_wall():
    out(with_wall_shadow(rp.prop_shelf(240, items_jars_home, seed=3)), "jar_shelf")
    out(with_wall_shadow(rp.prop_clock(40)), "clock")
    out(with_wall_shadow(rp.prop_painting(180, 136, "landscape", seed=4)), "painting_landscape")
    out(with_wall_shadow(rp.prop_painting(150, 190, "portrait", seed=7)), "portrait")
    out(with_wall_shadow(rp.prop_shelf(240, items_trophy_home, seed=21, wood_col=(120, 76, 42))), "trophy_shelf")
    out(with_wall_shadow(render_wall_lantern(), dx=8, dy=10, blur=7, strength=0.3), "wall_lantern")


def build_floor():
    out(render_armchair(), "armchair")
    out(render_floor_lamp(), "floor_lamp")
    out(render_flower_stand(), "flower_stand")
    out(render_pouf(), "pouf")
    out(render_nightstand(), "nightstand")
    out(render_stove(), "stove")
    out(render_gramophone(), "gramophone")
    out(render_tub(), "tub")


def build_rugs():
    out(rp.prop_rug("braided", 700, 270, seed=6), "rug_braided")
    out(render_rug_sun(), "rug_sun")


# =============================================================================
# Fixtures: the catalog table and the flower chest
# =============================================================================

def render_catalog_table():
    """The v0.6 table with the mail-order catalog open on it, a parcel and a mug."""
    w, h = 300, 210
    c = Canvas(w, h, ss=3)
    wood = Mat((150, 98, 54), spec=0.5, shin=45, env=0.7)
    gtex = plank_grain(wood.col, seed=11)
    for x in (56, 244):
        turned_leg(c, x, 100, 176, 2, 6.0, wood.but(col=np.asarray(wood.col) * 0.6))
    for x in (40, 260):
        turned_leg(c, x, 112, 202, 16, 8.5, wood, tex=wood_grain(wood, 1, 9))
    face_front(c, rect(30, 112, 270, 132), 12, wood.but(col=np.asarray(wood.col) * 0.85), bevel=2, tex=gtex)
    box(c, 8, 292, 64, 104, 118, 18, wood, top_tex=gtex, front_tex=gtex, bevel=3)
    # the catalog: a red cover under two open pages with pictures and price lines
    face_top(c, [(86, 66), (214, 66), (222, 100), (78, 100)], 100, 20.5, Mat((176, 36, 40), spec=0.3), bevel=2, height=2)
    paper = Mat((244, 236, 214), spec=0.08)

    def page_tex(side):
        def tex(ctx):
            X, Y = ctx["X"], ctx["Y"]
            col = np.broadcast_to(paper.col, X.shape + (3,)).copy() * (0.9 + 0.1 * (fbm(X * 0.1, Y * 0.1, 2, seed=3) * 0.5 + 0.5))[..., None]
            # two little pictures per page + grey text lines
            for k, pc in enumerate(((200, 50, 50), (60, 110, 170)) if side < 0 else ((240, 190, 60), (70, 140, 70))):
                px = 150 + side * (22 + k * 26)
                pic = (np.abs(X - px) < 9) & (np.abs(Y - 76) < 5.5)
                col[pic] = lin(pc)
            lines = (np.abs(((Y - 84) % 5.0) - 2.5) < 0.8) & (Y > 84) & (Y < 97) & (np.abs(X - (150 + side * 34)) < 26)
            col[lines] = col[lines] * 0.55
            # the fold in the middle is darker
            return col * (1 - 0.35 * np.exp(-np.abs(X - 150) / 5.0))[..., None]
        return tex
    curl = lambda X, Y: 2.2 * np.sin(np.clip(np.abs(X - 150) / 62.0, 0, 1) * math.pi) ** 0.7
    face_top(c, [(92, 68), (150, 68), (150, 98), (84, 98)], 98, 23, paper, bevel=1.2, height=0.8, tex=page_tex(-1), zfn=curl)
    face_top(c, [(150, 68), (208, 68), (216, 98), (150, 98)], 98, 23, paper, bevel=1.2, height=0.8, tex=page_tex(1), zfn=curl)
    # a red ribbon bookmark hanging over the front edge
    face_front(c, [(144, 98), (154, 98), (154, 116), (149, 111), (144, 116)], 27, Mat((214, 40, 44), spec=0.3), bevel=1, height=0.6)
    # a pencil
    c.tube([(226, 96, 24), (262, 82, 24)], 2.2, Mat((240, 190, 50), spec=0.5))
    c.tube([(262, 82, 24), (268, 79.6, 24)], [2.2, 0.4], Mat((226, 196, 150), spec=0.2))
    # a parcel tied with string, stamps on top
    card = Mat((196, 150, 96), spec=0.1)
    ptex = lambda ctx: card.col * (0.86 + 0.14 * (fbm(ctx["X"] * 0.3, ctx["Y"] * 0.08, 2, seed=5) * 0.5 + 0.5))[..., None]
    box(c, 22, 72, 62, 80, 100, 24, card, top_tex=ptex, front_tex=ptex, bevel=2)
    twine = Mat((236, 226, 196), spec=0.1)
    c.tube([(47, 62, 34), (47, 80, 40.5), (47, 100, 27)], 1.1, twine)
    c.tube([(22, 71, 37.5), (72, 71, 37.5)], 1.1, twine)
    c.tube([(22, 90, 26.5), (72, 90, 26.5)], 1.1, twine)
    face_top(c, rect(54, 64, 68, 73), 73, 37.5, Mat((200, 50, 50), spec=0.2), bevel=0.8, height=0.4)
    c.shadow_blob(150, 200, 140, 12, alpha=0.38)
    return render(c, shadow_len=24)


def render_flower_chest(open_):
    """Your flower chest: pale painted wood with brass corners and a poppy on the front.
    Open = flowers are in it (a heap of blooms)."""
    w, h = 190, 170
    c = Canvas(w, h, ss=3)
    base = h - FEET
    paint = Mat((226, 208, 170), spec=0.3, shin=30, env=0.3)
    pg = plank_grain(paint.col, seed=41, along_x=True)
    brass = BRASS.but(col=(220, 170, 76))
    y0 = base - 74
    # body
    face_front(c, rect(14, y0, 176, base), 20, paint, bevel=3, tex=pg)
    for y in (y0 + 24, y0 + 50):
        c.tube([(16, y, 22), (174, y, 22)], 0.8, paint.but(col=(150, 128, 96)))
    for x in (22, 168):
        face_front(c, rect(x - 9, y0, x + 9, base), 23, brass, bevel=2, height=1.5)
        for y in (y0 + 10, y0 + 36, y0 + 62):
            c.sphere((x, y, 25.5), 2.2, STEEL)
    face_front(c, rect(12, base - 10, 178, base), 23.5, Mat((150, 40, 44), spec=0.3), bevel=2, height=1.5)

    # the painted poppy on the front (flat, like folk art)
    def poppy(ctx):
        X, Y = ctx["X"], ctx["Y"]
        col = pg(ctx)
        ccx, ccy = 95, y0 + 34
        a = np.arctan2(Y - ccy, X - ccx)
        r = np.hypot(X - ccx, Y - ccy)
        col = np.where((r < 17 + 5 * np.cos(a * 5))[..., None], lin((206, 40, 44)), col)
        col = np.where((r < 6)[..., None], lin((250, 206, 70)), col)
        for sgn in (-1, 1):
            lf = (((X - ccx - sgn * 34) / 15.0) ** 2 + ((Y - ccy - 6 + sgn * (X - ccx - sgn * 34) * 0.25) / 5.5) ** 2) < 1
            col = np.where(lf[..., None], lin((70, 140, 70)), col)
        return col
    face_front(c, rect(40, y0 + 8, 150, y0 + 62), 22.2, paint, bevel=1.5, height=0.4, tex=poppy)
    rng = np.random.default_rng(17)
    if not open_:
        lid = lambda X, Y: 9.0 * np.sqrt(np.clip(1 - ((Y - (y0 - 18)) / 26.0) ** 2, 0, 1))
        face_front(c, rect(12, y0 - 42, 178, y0 + 4), 16, paint, bevel=3, tex=pg, zfn=lid)
        for x in (22, 168):
            face_front(c, rect(x - 9, y0 - 42, x + 9, y0 + 4), 19, brass, bevel=2, height=1.5, zfn=lid)
        face_front(c, rect(12, y0, 178, y0 + 6), 26, Mat((150, 40, 44), spec=0.3), bevel=1.5, height=1.5)
        face_front(c, [(84, y0 - 10), (106, y0 - 10), (106, y0 + 12), (95, y0 + 20), (84, y0 + 12)], 28, brass, bevel=2.5, height=2)
        c.sphere((95, y0 + 3, 31.5), 2.6, Mat((40, 28, 20), spec=0.2))
    else:
        inner = paint.but(col=(170, 150, 118))
        face_front(c, rect(14, y0 - 70, 176, y0 - 26), 6, inner, bevel=3, tex=plank_grain(inner.col, seed=43))
        for x in (22, 168):
            face_front(c, rect(x - 9, y0 - 70, x + 9, y0 - 26), 8, brass, bevel=2, height=1.5)
        face_top(c, rect(18, y0 - 26, 172, y0 + 2), y0 + 2, 14, Mat((60, 44, 30), spec=0.0), bevel=2, height=1)
        # leaves, then a heap of blooms
        for k in range(12):
            lx = rng.uniform(30, 160)
            c.ellipsoid((lx, y0 - 8 + rng.uniform(-6, 6), 22), (15, 6, 3), LEAF.but(col=(60, 130, 54)), rot=rng.uniform(-0.8, 0.8))
        spots = [(40, -14, "red"), (72, -22, "red"), (104, -26, "gold"), (136, -20, "red"), (158, -12, "blue"),
                 (56, -4, "blue"), (90, -8, "red"), (122, -6, "red"), (150, -2, "red"), (30, -2, "red")]
        for k, (fx, fy, colname) in enumerate(spots):
            flower(c, (fx, y0 + fy, 30 + k * 0.6), (rng.uniform(-0.25, 0.25), -0.45, 0.85), rng.uniform(13, 16),
                   FLOWER_COLOURS[colname], rng, golden=colname == "gold")
        face_front(c, rect(12, y0, 178, y0 + 6), 26, Mat((150, 40, 44), spec=0.3), bevel=1.5, height=1.5)
        face_front(c, [(84, y0 + 4), (106, y0 + 4), (106, y0 + 20), (95, y0 + 26), (84, y0 + 20)], 28, brass, bevel=2.5, height=2)
    c.shadow_blob(97, base + 1, 90, 9, alpha=0.42)
    return render(c, shadow_len=20)


def build_fixtures():
    out(render_catalog_table(), "catalog_table")
    out(render_flower_chest(False), "flower_chest_closed")
    out(render_flower_chest(True), "flower_chest_open")


# =============================================================================
# The room: the v0.6 red house without the pieces that became furniture
# =============================================================================

def build_room():
    """Same recipe as render_props.build_rooms() for the red house, minus the jar shelf,
    the clock, the painting and the rug. The window and fireplace stay where they were,
    so the v0.6 night-window / sunbeam / fire overlays still line up."""
    r = rp.Room("red")
    r.window(560, 262, 90, (190, 40, 46), seed=1)
    fp, _fire = rp.prop_fireplace("red")
    r.floor_shadow(800, 1120, rp.WALL_Y + 20, 26, 0.35)
    r.put(fp, 960 - fp.width // 2, rp.WALL_Y + 34 - fp.height, dx=14, dy=6, blur=10, strength=0.4)
    bc = rp.prop_bookcase(250, 330, seed=5)
    r.floor_shadow(1630, 1880, rp.WALL_Y + 8, 22, 0.35)
    r.put(bc, 1640, rp.WALL_Y + 12 - bc.height, dx=14, dy=4, blur=10, strength=0.4)
    mat = rp.prop_doormat(250, 70)
    r.put(mat, 960 - 125, 930, shadow=False)
    r.doorway()
    rp.save(r.canvas.convert("RGB").convert("RGBA"), "interiors/hd/house_red_home.png")


# =============================================================================
# Main
# =============================================================================

GROUPS = {"floor": build_floor, "wall": build_wall, "rugs": build_rugs, "fixtures": build_fixtures, "room": build_room}


def contact_sheet():
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    if not SHEET:
        return
    pad = 16
    row_w, rows, cur, cur_w = 1900, [], [], 0
    for name, img in SHEET:
        if cur and cur_w + img.width + pad > row_w:
            rows.append(cur)
            cur, cur_w = [], 0
        cur.append((name, img))
        cur_w += img.width + pad
    rows.append(cur)
    hh = sum(max(i.height for _, i in row) + pad for row in rows) + pad
    sheet = Image.new("RGBA", (row_w, hh), (172, 122, 78, 255))
    y = pad
    for row in rows:
        rh = max(i.height for _, i in row)
        x = pad
        for _name, img in row:
            sheet.alpha_composite(img, (x, y + rh - img.height))
            x += img.width + pad
        y += rh + pad
    sheet.save(os.path.join(PREVIEW_DIR, "sheet.png"))
    print("preview", os.path.join(PREVIEW_DIR, "sheet.png"))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    np.seterr(invalid="ignore")
    for name, fn in GROUPS.items():
        if not args or name in args:
            fn()
    for name, img in SHEET:
        print("size", name, img.size)
    for a in sys.argv[1:]:
        if a.startswith("--preview="):
            PREVIEW_DIR = a.split("=", 1)[1]
            contact_sheet()
