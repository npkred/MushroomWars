#!/usr/bin/env python3
"""Render the medal badges: embossed metal medallions, pre-rendered 3D look.

    python3 tools/make_medal_art.py            # every badge the catalog uses
    python3 tools/make_medal_art.py --sheet    # also writes a contact sheet to /tmp

Reads data/medals/medal_catalog.gd and renders one PNG per (tier, icon) pair it
uses: assets/sprites/ui/medals/<tier>_<icon>.png (192x192, shown at 96 px or less).

How a badge is made (all analytic, deterministic):
  * a height field: a rounded rim (shape per tier: bronze plain, silver milled,
    gold scalloped, platinum on a star plate), a recessed enamel field and the
    icon embossed on it (PIL mask -> distance-transform bevel)
  * normals from the height field, lit with the game's sun: key light from the
    upper left (-0.45, -0.75, 0.5) warm white, cool sky fill from above, a subtle
    rim light from the back right; metal gets a fake environment reflection +
    tight speculars, enamel a glossy clear-coat highlight
  * cavity ambient occlusion, brushed-metal noise, thin near-black outline
    (#120A06), soft drop shadow, a glint on gold and platinum.
Needs: Python 3, numpy, scipy, pillow.
"""
import math
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CATALOG = os.path.join(ROOT, "data/medals/medal_catalog.gd")
OUT = os.path.join(ROOT, "assets/sprites/ui/medals")

SIZE = 192          # final PNG size
SS = 2              # supersampling
N = SIZE * SS       # render size
C = N / 2.0
R0 = N * 0.385      # medal radius
RIM_W = N * 0.075   # width of the raised rim
ICON_BOX = N * 0.50 # icon fits in this square
OUTLINE = (18 / 255, 10 / 255, 6 / 255)

LIGHT = np.array([-0.45, -0.75, 0.5])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
LIGHT_COL = np.array([1.0, 0.96, 0.88])
SKY_COL = np.array([0.55, 0.65, 0.85])

TIERS = {
    "bronze": {"metal": (0.86, 0.50, 0.24), "enamel": (0.06, 0.30, 0.27), "shine": 30.0},
    "silver": {"metal": (0.80, 0.83, 0.88), "enamel": (0.10, 0.22, 0.52), "shine": 60.0},
    "gold": {"metal": (1.00, 0.74, 0.20), "enamel": (0.62, 0.06, 0.08), "shine": 70.0},
    "platinum": {"metal": (0.84, 0.91, 0.98), "enamel": (0.24, 0.10, 0.50), "shine": 90.0},
}

# --- Icons: PIL masks on a 512 canvas (255 = full height, lower = recessed, 0 = groove) ---

M = 512


def _canvas():
    img = Image.new("L", (M, M), 0)
    return img, ImageDraw.Draw(img)


def _rot(points, deg, cx=256, cy=256):
    a = math.radians(deg)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca) for x, y in points]


def _star_points(n, r_out, r_in, cx=256, cy=256, start=-90):
    pts = []
    for i in range(n * 2):
        r = r_out if i % 2 == 0 else r_in
        a = math.radians(start + i * 180.0 / n)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def icon_flower(d):
    for i in range(5):
        a = math.radians(-90 + i * 72)
        x, y = 256 + 118 * math.cos(a), 256 + 118 * math.sin(a)
        d.ellipse([x - 92, y - 92, x + 92, y + 92], fill=200)
    d.ellipse([256 - 96, 256 - 96, 256 + 96, 256 + 96], fill=0)
    d.ellipse([256 - 80, 256 - 80, 256 + 80, 256 + 80], fill=255)
    for i in range(5):  # grooves between petals
        a = math.radians(-54 + i * 72)
        d.line([(256 + 90 * math.cos(a), 256 + 90 * math.sin(a)), (256 + 240 * math.cos(a), 256 + 240 * math.sin(a))], fill=0, width=12)
    for x, y in [(230, 236), (282, 236), (256, 284), (230, 276), (282, 276)]:
        d.ellipse([x - 9, y - 9, x + 9, y + 9], fill=190)


def icon_sun(d):
    d.polygon(_star_points(12, 245, 150), fill=200)
    d.ellipse([256 - 150, 256 - 150, 256 + 150, 256 + 150], fill=0)
    d.ellipse([256 - 132, 256 - 132, 256 + 132, 256 + 132], fill=255)
    # a little flower face in the sun: it's a golden FLOWER
    for i in range(8):
        a = math.radians(i * 45)
        x, y = 256 + 70 * math.cos(a), 256 + 70 * math.sin(a)
        d.ellipse([x - 34, y - 34, x + 34, y + 34], fill=215)
    d.ellipse([256 - 40, 256 - 40, 256 + 40, 256 + 40], fill=255)


def icon_tree(d):
    d.rectangle([226, 360, 286, 470], fill=210)
    for i, (w, top, bot) in enumerate([(130, 40, 200), (170, 120, 300), (210, 210, 390)]):
        d.polygon([(256, top), (256 - w, bot), (256 + w, bot)], fill=255 - i * 10)
    d.line([(150, 300), (362, 300)], fill=0, width=12)
    d.line([(110, 390), (402, 390)], fill=0, width=12)


def icon_coins(d):
    for i in range(3):
        y = 400 - i * 78
        d.rounded_rectangle([96, y - 66, 416, y + 30], radius=46, fill=215)
        d.line([(110, y + 6), (402, y + 6)], fill=0, width=10)
    d.ellipse([96, 98, 416, 214], fill=0)
    d.ellipse([106, 104, 406, 206], fill=255)
    d.ellipse([170, 126, 342, 186], fill=0)
    d.ellipse([180, 132, 332, 180], fill=235)


def icon_check(d):
    d.line([(96, 270), (210, 384), (420, 140)], fill=255, width=96, joint="curve")
    for x, y in [(96, 270), (420, 140), (210, 384)]:
        d.ellipse([x - 48, y - 48, x + 48, y + 48], fill=255)


def icon_boom(d):
    pts = []
    radii = [250, 150, 230, 140, 255, 150, 220, 135, 245, 150, 235, 140, 250, 145, 225, 150]
    for i, r in enumerate(radii):
        a = math.radians(-90 + i * 360 / len(radii) + (7 if i % 3 == 0 else 0))
        pts.append((256 + r * math.cos(a), 256 + r * math.sin(a)))
    d.polygon(pts, fill=200)
    inner = [(256 + (x - 256) * 0.55, 256 + (y - 256) * 0.55) for x, y in pts]
    d.polygon([(256 + (x - 256) * 0.62, 256 + (y - 256) * 0.62) for x, y in pts], fill=0)
    d.polygon(inner, fill=255)


def icon_bolt(d):
    d.polygon([(300, 20), (110, 290), (240, 290), (190, 492), (402, 200), (268, 200), (330, 20)], fill=255)


def icon_dodge(d):
    d.ellipse([230, 120, 470, 360], fill=255)
    d.arc([262, 152, 438, 328], 200, 520, fill=0, width=14)
    d.ellipse([328, 218, 372, 262], fill=0)
    for i, (x0, y) in enumerate([(40, 160), (10, 240), (60, 320)]):
        d.rounded_rectangle([x0, y - 22, 210, y + 22], radius=22, fill=215)
    d.polygon([(60, 400), (300, 380), (440, 420), (300, 440)], fill=180)


def icon_house(d):
    d.rounded_rectangle([150, 250, 362, 470], radius=20, fill=215)
    d.chord([40, 40, 472, 420], 180, 360, fill=255)
    d.line([(52, 232), (460, 232)], fill=0, width=12)
    for x, y, r in [(150, 150, 34), (256, 100, 30), (360, 150, 34), (210, 200, 20), (310, 200, 20)]:
        d.ellipse([x - r, y - r, x + r, y + r], fill=170)
    d.rounded_rectangle([212, 330, 300, 470], radius=40, fill=90)
    d.ellipse([276, 396, 292, 412], fill=200)


def icon_crown(d):
    d.polygon([(60, 390), (40, 150), (160, 260), (256, 90), (352, 260), (472, 150), (452, 390)], fill=255)
    d.rounded_rectangle([60, 380, 452, 460], radius=18, fill=215)
    d.line([(64, 384), (448, 384)], fill=0, width=12)
    for x, y in [(40, 140), (256, 76), (472, 140)]:
        d.ellipse([x - 34, y - 34, x + 34, y + 34], fill=235)
    for x in (150, 256, 362):
        d.ellipse([x - 22, 400, x + 22, 444], fill=150)


def icon_shield(d):
    pts = [(256, 30), (456, 100), (440, 300), (256, 486), (72, 300), (56, 100)]
    d.polygon(pts, fill=200)
    inner = [(256 + (x - 256) * 0.78, 262 + (y - 262) * 0.78) for x, y in pts]
    d.polygon([(256 + (x - 256) * 0.84, 262 + (y - 262) * 0.84) for x, y in pts], fill=0)
    d.polygon(inner, fill=255)
    d.polygon(_star_points(5, 90, 38, 256, 250), fill=170)


def icon_sword(d):
    blade = [(222, 330), (222, 80), (256, 10), (290, 80), (290, 330)]
    guard = [(140, 320), (372, 320), (372, 374), (140, 374)]
    grip = [(230, 374), (282, 374), (282, 452), (230, 452)]
    for poly, fill in [(blade, 255), (guard, 220), (grip, 180)]:
        d.polygon(_rot(poly, 45, 256, 256), fill=fill)
    d.line(_rot([(256, 60), (256, 320)], 45), fill=200, width=8)
    x, y = _rot([(256, 476)], 45)[0]
    d.ellipse([x - 36, y - 36, x + 36, y + 36], fill=230)


def icon_moon(d):
    d.ellipse([40, 40, 472, 472], fill=255)
    d.ellipse([160, -10, 560, 390], fill=0)
    for x, y, r in [(150, 330, 30), (110, 220, 18), (230, 420, 20)]:
        d.ellipse([x - r, y - r, x + r, y + r], fill=190)


def icon_bloodmoon(d):
    d.ellipse([56, 30, 456, 430], fill=255)
    for x, y, r in [(180, 160, 46), (320, 260, 56), (200, 320, 28), (330, 120, 24)]:
        d.ellipse([x - r, y - r, x + r, y + r], fill=185)
    for x, h in [(150, 470), (256, 500), (360, 460)]:
        d.ellipse([x - 30, h - 70, x + 30, h - 10], fill=235)
        d.polygon([(x - 28, h - 46), (x, 380), (x + 28, h - 46)], fill=235)


def icon_star(d):
    d.polygon(_star_points(5, 250, 105, 256, 270), fill=255)
    d.polygon(_star_points(5, 150, 64, 256, 270), fill=0)
    d.polygon(_star_points(5, 136, 56, 256, 270), fill=215)


def icon_cards(d):
    back = [(110, 90), (330, 90), (330, 420), (110, 420)]
    d.polygon(_rot(back, -14, 220, 255), fill=180)
    front = _rot([(190, 80), (410, 80), (410, 420), (190, 420)], 12, 300, 250)
    d.polygon([(x, y) for x, y in _rot([(176, 66), (424, 66), (424, 434), (176, 434)], 12, 300, 250)], fill=0)
    d.polygon(front, fill=255)
    d.polygon(_star_points(5, 70, 30, 300, 250), fill=170)


def icon_trophy(d):
    d.chord([96, -40, 416, 300], 0, 180, fill=255)
    d.rectangle([96, 40, 416, 130], fill=255)
    d.arc([10, 60, 150, 230], 90, 300, fill=230, width=34)
    d.arc([362, 60, 502, 230], 240, 450, fill=230, width=34)
    d.rectangle([226, 280, 286, 380], fill=215)
    d.rounded_rectangle([140, 380, 372, 470], radius=16, fill=235)
    d.line([(150, 410), (362, 410)], fill=0, width=10)
    d.polygon(_star_points(5, 60, 26, 256, 140), fill=180)


def icon_mushroom(d):
    d.rounded_rectangle([176, 250, 336, 470], radius=60, fill=215)
    d.chord([40, 40, 472, 400], 180, 360, fill=255)
    d.line([(52, 222), (460, 222)], fill=0, width=12)
    for x, y, r in [(150, 140, 40), (270, 92, 34), (370, 160, 38)]:
        d.ellipse([x - r, y - r, x + r, y + r], fill=170)
    for x in (222, 290):
        d.ellipse([x - 14, 300, x + 14, 336], fill=110)
    d.arc([206, 320, 306, 400], 20, 160, fill=110, width=12)


def icon_hammer(d):
    handle = [(236, 200), (276, 200), (276, 490), (236, 490)]
    head = [(120, 90), (392, 90), (392, 200), (120, 200)]
    d.polygon(_rot(handle, -35, 256, 256), fill=200)
    d.polygon(_rot(head, -35, 256, 256), fill=255)
    d.line(_rot([(150, 190), (362, 190)], -35, 256, 256), fill=0, width=10)
    d.polygon(_rot([(392, 110), (440, 120), (440, 170), (392, 180)], -35, 256, 256), fill=225)


def _face(d, level=255):
    d.ellipse([40, 40, 472, 472], fill=level)


def icon_troll(d):
    """'Faceplant' (medal id trolled; the icon id stays): a knocked-out mushroom face,
    X eyes, a wobbly mouth with the tongue out and a bump on the head."""
    _face(d)
    for cx in (178, 334):                                        # X eyes
        d.line([(cx - 44, 166), (cx + 44, 254)], fill=0, width=30)
        d.line([(cx - 44, 254), (cx + 44, 166)], fill=0, width=30)
    pts = [(150 + k * 5.3, 350 + 16 * math.sin(k / 40 * math.pi * 3)) for k in range(41)]
    d.line(pts, fill=0, width=20, joint="curve")                 # wobbly mouth
    d.chord([262, 330, 336, 430], 0, 180, fill=150)               # tongue
    d.line([(299, 352), (299, 400)], fill=90, width=8)
    d.ellipse([300, 10, 420, 110], fill=235)                     # bump
    d.ellipse([330, 30, 370, 64], fill=255)


def icon_rage(d):
    """'Seeing Stars' (medal id u_mad; the icon id stays): a dizzy face, spiral eyes,
    little stars circling the head."""
    _face(d, 225)
    for cx, cy in ((178, 220), (334, 220)):                      # spiral eyes
        pts = []
        for k in range(90):
            a = k / 89 * 2.3 * 2 * math.pi
            r = 6 + 54 * k / 89
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
        d.line(pts, fill=0, width=14, joint="curve")
    d.ellipse([222, 320, 290, 400], fill=60)                     # little "o" mouth
    d.ellipse([238, 336, 274, 384], fill=140)
    for x, y, r in ((90, 70, 52), (256, 28, 40), (422, 70, 52)):  # circling stars
        d.polygon(_star_points(5, r, r * 0.45, x, y + r * 0.2), fill=255)


def icon_door(d):
    # an open door (frame + door swung toward you) with an EXIT arrow
    d.rectangle([60, 120, 300, 490], fill=150)
    d.pieslice([60, 20, 300, 230], 180, 360, fill=150)
    d.rectangle([84, 140, 276, 490], fill=60)
    d.pieslice([84, 44, 276, 236], 180, 360, fill=60)
    d.polygon([(84, 140), (210, 90), (210, 470), (84, 490)], fill=255)
    d.line([(150, 120), (150, 476)], fill=0, width=10)
    d.ellipse([176, 280, 204, 308], fill=190)
    d.polygon([(290, 230), (390, 230), (390, 170), (500, 280), (390, 390), (390, 330), (290, 330)], fill=235)


def icon_cursor(d):
    d.polygon(_rot([(170, 70), (170, 400), (250, 330), (310, 460), (360, 436), (302, 312), (400, 300)], -6), fill=255)
    for (x0, y0, x1, y1) in [(120, 60, 60, 20), (130, 120, 50, 120), (170, 30, 160, -20)]:
        d.line([(x0, y0), (x1, y1)], fill=220, width=26)


def icon_hourglass(d):
    d.rounded_rectangle([96, 30, 416, 90], radius=20, fill=230)
    d.rounded_rectangle([96, 422, 416, 482], radius=20, fill=230)
    d.polygon([(130, 90), (382, 90), (276, 256), (382, 422), (130, 422), (236, 256)], fill=255)
    d.polygon([(190, 130), (322, 130), (256, 230)], fill=160)
    d.polygon([(256, 300), (330, 410), (182, 410)], fill=185)


def icon_sack(d):
    d.ellipse([70, 160, 442, 490], fill=255)
    d.polygon([(190, 180), (322, 180), (380, 60), (300, 100), (256, 40), (212, 100), (132, 60)], fill=230)
    d.rounded_rectangle([170, 160, 342, 200], radius=16, fill=190)
    d.ellipse([186, 260, 326, 400], fill=0)
    d.ellipse([196, 270, 316, 390], fill=215)
    d.arc([226, 296, 290, 364], 60, 300, fill=120, width=16)


def icon_heart(d):
    d.ellipse([40, 70, 270, 300], fill=255)
    d.ellipse([242, 70, 472, 300], fill=255)
    d.polygon([(52, 220), (460, 220), (256, 470)], fill=255)
    d.ellipse([110, 120, 180, 170], fill=225)


def icon_eye(d):
    lens, ld = _canvas()
    ld.ellipse([20, 120, 492, 560], fill=255)
    a = np.array(lens) > 0
    lens2, ld2 = _canvas()
    ld2.ellipse([20, -48, 492, 392], fill=255)
    a &= np.array(lens2) > 0
    arr = np.array(d._image)
    arr[a] = 200
    d._image.paste(Image.fromarray(arr))
    d.ellipse([166, 166, 346, 346], fill=0)
    d.ellipse([178, 178, 334, 334], fill=255)
    d.ellipse([222, 222, 290, 290], fill=120)
    d.ellipse([270, 200, 300, 230], fill=255)


def icon_gem(d):
    top = [(130, 100), (382, 100), (470, 200), (42, 200)]
    d.polygon(top, fill=235)
    d.polygon([(42, 200), (470, 200), (256, 470)], fill=255)
    for line in [[(42, 200), (470, 200)], [(170, 100), (140, 200), (256, 470)], [(342, 100), (372, 200), (256, 470)], [(256, 100), (200, 200)], [(256, 100), (312, 200)]]:
        d.line(line, fill=0, width=10)


ICONS = {name[5:]: fn for name, fn in globals().items() if name.startswith("icon_")}


def icon_mask(name):
    img, d = _canvas()
    ICONS.get(name, icon_star)(d)
    return np.asarray(img, dtype=np.float32) / 255.0


# --- Rendering ----------------------------------------------------------------------

yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
DX, DY = xx - C + 0.5, yy - C + 0.5
DIST = np.sqrt(DX * DX + DY * DY)
THETA = np.arctan2(DY, DX)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def rim_radius(tier):
    if tier == "silver":   # milled coin edge
        return R0 - N * 0.012 * smoothstep(0.55, 1.0, np.cos(THETA * 28))
    if tier == "gold":     # scalloped
        return R0 * (0.985 + 0.03 * np.abs(np.cos(THETA * 8)) ** 0.6)
    if tier == "platinum":
        return R0 * 0.93
    return np.full_like(DIST, R0)


def star_plate():
    frac = (THETA / (2 * math.pi) * 12 + 0.25) % 1.0
    t = 1.0 - np.abs(2 * frac - 1)
    r_star = R0 * 0.86 + (R0 * 1.16 - R0 * 0.86) * t ** 1.6
    ridge = 1.0 - np.abs(2 * frac - 1)  # facets: high along each point
    return r_star, ridge


def render(tier, icon):
    info = TIERS[tier]
    metal = np.array(info["metal"])
    enamel = np.array(info["enamel"])
    r_rim = rim_radius(tier)

    # Height field.
    inner_r = r_rim - RIM_W
    disc = np.clip(r_rim - DIST + 0.5, 0, 1)
    t = np.clip((DIST - inner_r) / RIM_W, 0, 1)
    rim_h = np.sqrt(np.clip(1 - (2 * t - 1) ** 2, 0, 1)) * (DIST >= inner_r)
    h = rim_h * 0.55 + 0.32 * disc
    field = (DIST < inner_r - 1).astype(np.float32)
    h += field * (1 - (DIST / R0) ** 2) * 0.05  # slight dome in the field

    # Icon, centred in the field.
    mask = icon_mask(icon)
    size = int(ICON_BOX)
    m_img = Image.fromarray((mask * 255).astype(np.uint8)).resize((size, size), Image.LANCZOS)
    level = np.zeros((N, N), np.float32)
    o = int(C - size / 2)
    level[o:o + size, o:o + size] = np.asarray(m_img, np.float32) / 255.0
    solid = level > 0.05
    dist_in = ndimage.distance_transform_edt(solid)
    bevel = np.sin(np.clip(dist_in / (N * 0.02), 0, 1) * math.pi / 2)
    icon_h = ndimage.gaussian_filter(level, 1.6 * SS) * bevel
    h += icon_h * 0.42 * field

    alpha = disc.copy()
    plate = np.zeros_like(DIST)
    if tier == "platinum":
        r_star, ridge = star_plate()
        plate_a = np.clip(r_star - DIST + 0.5, 0, 1)
        plate_h = np.clip((r_star - DIST) / (N * 0.05), 0, 1) * (0.12 + 0.18 * ridge)
        plate = plate_a * (1 - disc)
        h = np.maximum(h, plate_h * plate_a)
        alpha = np.maximum(alpha, plate_a)

    h = ndimage.gaussian_filter(h, 0.6 * SS)
    gy, gx = np.gradient(h * N * 0.09)
    nrm = np.dstack([-gx, -gy, np.ones_like(h)])
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)

    # Lighting.
    ndl = np.clip(nrm @ LIGHT, 0, 1)
    half = LIGHT + np.array([0, 0, 1.0])
    half /= np.linalg.norm(half)
    ndh = np.clip(nrm @ half, 0, 1)
    sky = np.clip(-nrm[..., 1] * 0.7 + 0.3, 0, 1)
    rim_light = np.clip(nrm[..., 0], 0, 1) ** 2 * (1 - nrm[..., 2])
    # Reflection vector y: up-facing reflections see the bright sky, down-facing the dark ground.
    refl_y = 2 * nrm[..., 2] * nrm[..., 1]
    env = 0.55 + 0.75 * smoothstep(0.7, -0.5, refl_y)

    cavity = ndimage.gaussian_filter(h, 6 * SS) - h
    ao = np.clip(1.0 - cavity * 3.2, 0.45, 1.0)

    rng = np.random.default_rng(7)
    brushed = ndimage.gaussian_filter(rng.standard_normal((N, N)).astype(np.float32), (0.6 * SS, 0.6 * SS))
    ring_noise = np.sin(DIST * 1.7 + brushed * 1.5) * 0.025

    metal_col = metal[None, None, :] * (0.22 + 0.62 * ndl[..., None]) * env[..., None]
    metal_col += metal[None, None, :] * SKY_COL * 0.35 * sky[..., None]
    metal_col += (LIGHT_COL * 0.9)[None, None, :] * (ndh ** info["shine"])[..., None]
    metal_col += metal[None, None, :] * 0.35 * (ndh ** 6)[..., None]
    metal_col *= (1 + ring_noise)[..., None]
    if tier == "platinum":  # faint iridescent sheen
        hue = (nrm[..., 0] * 1.6 + nrm[..., 1] * 0.8)[..., None]
        sheen = 0.5 + 0.5 * np.dstack([np.cos(hue[..., 0] * 3), np.cos(hue[..., 0] * 3 + 2.1), np.cos(hue[..., 0] * 3 + 4.2)])
        metal_col = metal_col * (0.88 + 0.16 * sheen)

    enamel_col = enamel[None, None, :] * (0.45 + 0.65 * ndl[..., None]) + enamel * SKY_COL * 0.25 * sky[..., None]
    # Clear-coat: a soft window reflection in the upper left of the field.
    gloss_d = np.sqrt(((DX + R0 * 0.28) / (R0 * 0.42)) ** 2 + ((DY + R0 * 0.32) / (R0 * 0.22)) ** 2)
    enamel_col += (0.35 * smoothstep(1.0, 0.4, gloss_d))[..., None]
    enamel_col += (LIGHT_COL * 0.7)[None, None, :] * (ndh ** 120)[..., None]

    is_enamel = field * (1 - smoothstep(0.08, 0.2, icon_h))
    col = metal_col * (1 - is_enamel[..., None]) + enamel_col * is_enamel[..., None]
    col += (np.array([1.0, 0.95, 0.9]) * 0.25)[None, None, :] * rim_light[..., None]
    col *= ao[..., None]

    # Thin dark outline around the silhouette, then a soft drop shadow.
    sil = alpha > 0.5
    outline_px = 2.5 * SS
    out_dist = ndimage.distance_transform_edt(~sil)
    outline_a = np.clip(outline_px + 0.5 - out_dist, 0, 1)
    inner_dist = ndimage.distance_transform_edt(sil)
    edge_dark = np.clip(1.5 * SS - inner_dist, 0, 1) * 0.7
    col = col * (1 - edge_dark[..., None]) + np.array(OUTLINE)[None, None, :] * edge_dark[..., None]
    total_a = np.maximum(alpha, outline_a)
    col = col * alpha[..., None] + np.array(OUTLINE)[None, None, :] * (total_a - alpha)[..., None]

    shadow = ndimage.shift(total_a, (5 * SS, 3 * SS), order=1)
    shadow = ndimage.gaussian_filter(shadow, 4 * SS) * 0.4
    out_a = total_a + shadow * (1 - total_a)
    out_rgb = np.where(out_a[..., None] > 1e-4, col * total_a[..., None] / np.maximum(out_a, 1e-4)[..., None], 0)

    if tier in ("gold", "platinum"):
        gx0, gy0 = C - R0 * 0.62, C - R0 * 0.62
        gdx, gdy = (xx - gx0) / (N * 0.012), (yy - gy0) / (N * 0.012)
        glint = np.exp(-(gdx ** 2) * 0.05 - gdy ** 2 * 3) + np.exp(-(gdy ** 2) * 0.05 - gdx ** 2 * 3)
        glint = np.clip(glint * np.exp(-(gdx ** 2 + gdy ** 2) * 0.004), 0, 1)
        out_rgb = out_rgb + glint[..., None] * 0.9
        out_a = np.maximum(out_a, glint * 0.9)

    rgba = np.dstack([np.clip(out_rgb, 0, 1), np.clip(out_a, 0, 1)])
    # Premultiplied downsample (box filter) for clean edges.
    pm = rgba.copy()
    pm[..., :3] *= pm[..., 3:4]
    pm = pm.reshape(SIZE, SS, SIZE, SS, 4).mean(axis=(1, 3))
    a = pm[..., 3:4]
    pm[..., :3] = np.where(a > 1e-4, pm[..., :3] / np.maximum(a, 1e-4), 0)
    return Image.fromarray((np.clip(pm, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def catalog_pairs():
    pairs = []
    with open(CATALOG, encoding="utf-8") as f:
        for line in f:
            m = re.search(r'"tier":\s*&"(\w+)",\s*"icon":\s*&"(\w+)"', line)
            if m and (m.group(1), m.group(2)) not in pairs:
                pairs.append((m.group(1), m.group(2)))
    return pairs


def main():
    os.makedirs(OUT, exist_ok=True)
    pairs = catalog_pairs()
    images = []
    for tier, icon in pairs:
        if icon not in ICONS:
            print("warning: no icon drawing for", icon, "(using star)")
        img = render(tier, icon)
        img.save(os.path.join(OUT, f"{tier}_{icon}.png"), optimize=True)
        images.append(img)
        print("wrote", f"{tier}_{icon}.png")
    if "--sheet" in sys.argv:
        cols = 8
        rows = (len(images) + cols - 1) // cols
        sheet = Image.new("RGBA", (cols * SIZE, rows * SIZE), (60, 50, 44, 255))
        for i, img in enumerate(images):
            sheet.alpha_composite(img, ((i % cols) * SIZE, (i // cols) * SIZE))
        path = sys.argv[sys.argv.index("--sheet") + 1] if len(sys.argv) > sys.argv.index("--sheet") + 1 else "/tmp/medal_sheet.png"
        sheet.save(path)
        print("sheet:", path)


if __name__ == "__main__":
    main()
