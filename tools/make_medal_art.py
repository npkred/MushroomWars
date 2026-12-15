#!/usr/bin/env python3
"""Render the medal badges: embossed metal medallions, pre-rendered 3D look.

    python3 tools/make_medal_art.py            # every badge the catalog uses
    python3 tools/make_medal_art.py --missing  # only badges that have no PNG yet (new medals)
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


# --- v0.7 emblems (guns, crates, the goblin, the range, turrets, waves, the village): the
# same drawings as in tools/render_fun.py (which still injects its own copies), so this
# tool alone can redraw every badge. ---

def icon_gun(d):
    d.rounded_rectangle([70, 150, 420, 250], radius=24, fill=255)          # slide
    d.rectangle([420, 172, 470, 228], fill=215)                            # muzzle
    d.line([(96, 176), (400, 176)], fill=0, width=10)
    for x in range(300, 400, 26):
        d.line([(x, 200), (x + 12, 236)], fill=150, width=9)               # grip lines on slide
    d.polygon([(90, 250), (210, 250), (176, 440), (60, 440)], fill=230)    # grip
    d.line([(100, 290), (170, 290)], fill=150, width=10)
    d.ellipse([196, 236, 300, 330], fill=200)                              # trigger guard
    d.ellipse([220, 256, 276, 310], fill=0)
    d.line([(244, 256), (236, 292)], fill=255, width=14)                   # trigger


def icon_crate(d):
    d.rounded_rectangle([80, 120, 432, 452], radius=18, fill=215)
    d.rounded_rectangle([110, 150, 402, 422], radius=8, fill=170)
    for y in (240, 332):
        d.line([(110, y), (402, y)], fill=0, width=10)
    d.line([(120, 410), (392, 162)], fill=235, width=46)
    for x, y in ((80, 120), (432, 120), (80, 452), (432, 452)):
        d.rectangle([x - 34, y - 34, x + 34, y + 34], fill=255)
    # parachute dome on top
    d.chord([140, 20, 372, 170], 180, 360, fill=255)
    for x in (180, 256, 332):
        d.line([(x, 96), (256 + (x - 256) * 0.4, 128)], fill=0, width=8)


def icon_goblin(d):
    d.chord([50, 40, 462, 380], 180, 360, fill=255)                       # cap
    for x, y, r in ((150, 120, 30), (300, 90, 26), (390, 170, 24)):
        d.ellipse([x - r, y - r, x + r, y + r], fill=200)
    d.rounded_rectangle([110, 206, 402, 470], radius=90, fill=225)        # face
    d.rounded_rectangle([96, 226, 416, 330], radius=44, fill=80)          # bandit mask
    for x0 in (142, 274):                                                 # big eyes + shine
        d.ellipse([x0, 236, x0 + 96, 320], fill=255)
        d.ellipse([x0 + 40, 258, x0 + 86, 310], fill=30)
        d.ellipse([x0 + 46, 264, x0 + 62, 280], fill=255)
    d.rectangle([142, 236, 238, 262], fill=80)                            # sly lids
    d.rectangle([274, 236, 370, 256], fill=80)
    d.line([(146, 212), (236, 222)], fill=30, width=24)                   # brows, one cocked
    d.line([(278, 214), (366, 186)], fill=30, width=24)
    d.polygon([(186, 372), (352, 344), (326, 414), (232, 422)], fill=0)   # lopsided grin
    d.polygon([(196, 374), (344, 350), (338, 372), (202, 392)], fill=255)
    d.polygon([(292, 358), (320, 354), (318, 378), (292, 382)], fill=170)  # gold tooth


def icon_target(d):
    for i, v in enumerate((255, 120, 255, 120, 255)):
        r = 226 - i * 46
        d.ellipse([256 - r, 256 - r, 256 + r, 256 + r], fill=v)
    d.line([(256, 256), (470, 42)], fill=0, width=34)
    d.line([(256, 256), (470, 42)], fill=235, width=18)
    d.polygon([(470, 42), (400, 52), (460, 112)], fill=235)


def icon_turret(d):
    d.polygon([(110, 462), (402, 462), (360, 330), (152, 330)], fill=215)   # base
    d.line([(132, 400), (380, 400)], fill=0, width=10)
    d.chord([140, 200, 372, 420], 180, 360, fill=255)                     # dome
    d.rounded_rectangle([300, 230, 486, 282], radius=20, fill=235)        # barrel
    d.rectangle([470, 222, 492, 290], fill=200)
    d.ellipse([200, 246, 244, 290], fill=120)


def icon_waves(d):
    for i, y in enumerate((150, 270, 390)):
        pts = []
        for k in range(41):
            x = 40 + k * 432 / 40
            pts.append((x, y - 48 * math.sin(k / 40 * math.pi * 2.5 + i * 0.8)))
        d.line(pts, fill=255 - i * 40, width=56, joint="curve")


def icon_castle(d):
    d.rectangle([110, 190, 402, 470], fill=215)
    for x in range(110, 402, 74):
        d.rectangle([x, 140, x + 40, 200], fill=215)
    d.rectangle([200, 60, 312, 200], fill=255)
    for x in range(200, 312, 44):
        d.rectangle([x, 30, x + 24, 70], fill=255)
    d.rounded_rectangle([212, 340, 300, 470], radius=44, fill=60)
    d.ellipse([234, 100, 278, 150], fill=90)
    d.polygon([(256, 30), (256, -40), (330, -10)], fill=235)


# --- v0.10 emblems (fishing, foraging, water, traps, the guard snail) ---------------

def icon_fish(d):
    d.polygon([(168, 256), (44, 140), (78, 256), (44, 372)], fill=220)    # tail
    d.polygon([(214, 172), (300, 84), (350, 172)], fill=210)             # back fin
    d.polygon([(236, 344), (292, 424), (322, 340)], fill=210)            # belly fin
    d.ellipse([120, 146, 452, 366], fill=255)                            # body
    d.arc([300, 176, 392, 336], 105, 255, fill=0, width=11)              # gill
    for x, y in ((196, 226), (250, 256), (196, 290), (254, 200), (254, 312), (150, 256)):
        d.arc([x - 26, y - 26, x + 26, y + 26], -66, 66, fill=150, width=9)   # scales
    d.ellipse([376, 210, 420, 254], fill=0)                              # eye
    d.ellipse([388, 220, 406, 238], fill=255)
    d.line([(424, 290), (448, 278)], fill=0, width=9)                    # mouth


def icon_boot(d):
    d.rounded_rectangle([150, 52, 300, 380], radius=30, fill=235)        # shaft
    d.rounded_rectangle([150, 286, 440, 420], radius=62, fill=255)       # foot
    d.rounded_rectangle([132, 404, 452, 452], radius=16, fill=200)       # sole
    d.rectangle([132, 430, 236, 476], fill=200)                          # heel
    d.line([(150, 112), (300, 112)], fill=0, width=11)                   # cuff
    for y in (170, 218, 266):                                            # laces
        d.line([(232, y), (300, y + 16)], fill=110, width=11)
    d.ellipse([330, 318, 398, 386], fill=0)                              # a hole in the toe
    d.ellipse([344, 332, 384, 372], fill=150)
    for x, y, r in ((372, 150, 26), (420, 216, 18), (350, 228, 14)):     # dripping
        d.polygon([(x, y - r * 1.9), (x - r * 0.8, y - r * 0.3), (x + r * 0.8, y - r * 0.3)], fill=225)
        d.ellipse([x - r, y - r, x + r, y + r], fill=225)


def icon_basket(d):
    d.arc([118, 44, 394, 420], 180, 360, fill=225, width=34)             # handle
    for x, y, r in ((190, 232, 46), (268, 206, 52), (338, 238, 42), (240, 250, 40)):
        d.ellipse([x - r, y - r, x + r, y + r], fill=255)                # berries
        d.ellipse([x - r * 0.45, y - r * 0.6, x - r * 0.05, y - r * 0.2], fill=200)
    d.polygon([(96, 268), (416, 268), (372, 462), (140, 462)], fill=215)  # basket
    for y in (330, 380, 430):                                            # weave
        d.line([(112 + (y - 268) * 0.22, y), (400 - (y - 268) * 0.22, y)], fill=110, width=10)
    for x in (160, 208, 256, 304, 352):
        d.line([(x, 292), (256 + (x - 256) * 0.78, 456)], fill=110, width=10)
    d.rounded_rectangle([78, 244, 434, 294], radius=24, fill=245)         # rim


def icon_drop(d):
    d.polygon([(256, 30), (118, 310), (394, 310)], fill=255)
    d.ellipse([106, 186, 406, 486], fill=255)
    d.arc([156, 240, 356, 440], 95, 185, fill=150, width=26)             # shine
    d.ellipse([292, 250, 330, 288], fill=200)


def icon_trap(d):
    for sx in (70, 442):                                                 # springs at both ends
        d.line([(sx, 150), (sx, 370)], fill=205, width=30)
        d.ellipse([sx - 46, 210, sx + 46, 302], fill=215)
        d.ellipse([sx - 17, 239, sx + 17, 273], fill=0)
    d.rounded_rectangle([56, 92, 456, 170], radius=32, fill=235)         # upper jaw
    d.rounded_rectangle([56, 342, 456, 420], radius=32, fill=235)        # lower jaw
    for i in range(5):                                                   # teeth that mesh
        x = 108 + i * 74
        d.polygon([(x - 38, 162), (x + 38, 162), (x, 296)], fill=255)
    for i in range(4):
        x = 145 + i * 74
        d.polygon([(x - 38, 350), (x + 38, 350), (x, 216)], fill=255)


def icon_snail(d):
    d.rounded_rectangle([40, 372, 470, 452], radius=40, fill=220)        # foot
    d.rounded_rectangle([372, 236, 462, 440], radius=44, fill=220)       # neck + head
    for x0, x1, y1 in ((398, 372, 138), (438, 462, 150)):                # eye stalks
        d.line([(x0, 250), (x1, y1)], fill=220, width=24)
        d.ellipse([x1 - 26, y1 - 26, x1 + 26, y1 + 26], fill=255)
        d.ellipse([x1 - 8, y1 - 10, x1 + 10, y1 + 8], fill=0)
    d.arc([392, 318, 446, 372], 20, 160, fill=0, width=9)                # smile
    d.ellipse([56, 96, 380, 420], fill=255)                              # shell
    pts = []
    for k in range(0, 811, 10):                                          # spiral groove
        a = math.radians(k + 20)
        r = 134 - k * 0.15
        pts.append((218 + r * math.cos(a), 262 + r * math.sin(a)))
    d.line(pts, fill=0, width=13, joint="curve")


def icon_pickaxe(d):
    """v0.12: mining."""
    d.line([(150, 440), (360, 150)], fill=215, width=40)                  # handle
    d.ellipse([128, 418, 172, 462], fill=215)
    d.arc([70, 40, 520, 490], 190, 292, fill=255, width=58)              # head (a curved pick)
    d.polygon([(64, 300), (118, 250), (132, 330)], fill=255)             # left point
    d.polygon([(420, 34), (486, 70), (408, 96)], fill=255)               # right point
    d.rounded_rectangle([318, 110, 398, 190], radius=16, fill=235)       # socket
    d.line([(336, 128), (380, 172)], fill=110, width=10)


def icon_pot(d):
    """v0.12: cooking."""
    for x in (190, 256, 322):                                            # steam
        d.arc([x - 36, 40, x + 36, 112], 90, 270, fill=215, width=18)
        d.arc([x - 36, 112, x + 36, 184], 270, 90, fill=215, width=18)
    d.rounded_rectangle([44, 250, 120, 300], radius=22, fill=215)        # handles
    d.rounded_rectangle([392, 250, 468, 300], radius=22, fill=215)
    d.pieslice([96, 40, 416, 470], 0, 180, fill=255)                     # bowl
    d.rectangle([96, 226, 416, 258], fill=255)
    d.rounded_rectangle([76, 196, 436, 250], radius=24, fill=240)        # rim
    d.line([(120, 300), (392, 300)], fill=120, width=12)
    d.arc([150, 250, 362, 440], 30, 150, fill=160, width=12)


def icon_bug(d):
    """v0.12: meadow creatures."""
    for y0, y1 in ((190, 120), (270, 270), (350, 420)):                  # legs
        d.line([(170, y0), (62, y1)], fill=210, width=22)
        d.line([(342, y0), (450, y1)], fill=210, width=22)
    d.line([(214, 110), (160, 36)], fill=210, width=16)                  # feelers
    d.line([(298, 110), (352, 36)], fill=210, width=16)
    d.ellipse([176, 70, 336, 200], fill=235)                             # head
    d.ellipse([128, 150, 384, 460], fill=255)                            # shell
    d.line([(256, 160), (256, 456)], fill=0, width=12)
    for x, y, r in ((196, 250, 26), (316, 250, 26), (206, 350, 22), (306, 350, 22)):
        d.ellipse([x - r, y - r, x + r, y + r], fill=130)
    d.ellipse([212, 112, 238, 138], fill=0)
    d.ellipse([274, 112, 300, 138], fill=0)


def icon_gift(d):
    """v0.12: gifts for the folk."""
    d.ellipse([130, 44, 262, 170], fill=235)                             # bow
    d.ellipse([250, 44, 382, 170], fill=235)
    d.ellipse([172, 80, 228, 136], fill=0)
    d.ellipse([284, 80, 340, 136], fill=0)
    d.rounded_rectangle([70, 150, 442, 240], radius=18, fill=255)        # lid
    d.rounded_rectangle([96, 240, 416, 462], radius=18, fill=225)        # box
    d.rectangle([224, 150, 288, 462], fill=150)                          # ribbon
    d.line([(96, 246), (416, 246)], fill=0, width=10)
    d.ellipse([222, 108, 290, 176], fill=255)                            # knot


def icon_paw(d):
    """v0.12: ranch animals."""
    for x, y, rx, ry in ((120, 210, 46, 60), (208, 124, 48, 64), (304, 124, 48, 64), (392, 210, 46, 60)):
        d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=255)            # toes
    d.ellipse([146, 236, 366, 440], fill=255)                            # pad
    d.ellipse([120, 320, 250, 460], fill=255)
    d.ellipse([262, 320, 392, 460], fill=255)
    d.arc([196, 300, 316, 400], 200, 340, fill=170, width=14)


def icon_book(d):
    """v0.12: skills and story."""
    d.polygon([(256, 120), (60, 84), (60, 404), (256, 440)], fill=255)   # left page
    d.polygon([(256, 120), (452, 84), (452, 404), (256, 440)], fill=235)  # right page
    d.line([(256, 120), (256, 440)], fill=0, width=12)
    for y in (180, 236, 292, 348):
        d.line([(100, y - 22), (222, y)], fill=140, width=11)
        d.line([(290, y), (412, y - 22)], fill=140, width=11)
    d.polygon([(40, 110), (60, 84), (60, 404), (256, 440), (452, 404), (452, 84), (472, 110), (472, 440),
               (256, 478), (40, 440)], fill=200)                         # cover
    d.polygon([(256, 132), (72, 98), (72, 396), (256, 430)], fill=255)
    d.polygon([(256, 132), (440, 98), (440, 396), (256, 430)], fill=240)
    d.line([(256, 132), (256, 430)], fill=0, width=10)
    for y in (190, 246, 302, 358):
        d.line([(104, y - 22), (224, y)], fill=140, width=11)
        d.line([(288, y), (408, y - 22)], fill=140, width=11)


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
    if "--missing" in sys.argv:
        pairs = [(t, i) for t, i in pairs if not os.path.exists(os.path.join(OUT, f"{t}_{i}.png"))]
    images = []
    for tier, icon in pairs:
        if icon not in ICONS:
            print("warning: no icon drawing for", icon, "(using star)")
        img = render(tier, icon)
        img.save(os.path.join(OUT, f"{tier}_{icon}.png"), optimize=True)
        images.append(img)
        print("wrote", f"{tier}_{icon}.png")
    if "--sheet" in sys.argv and images:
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
