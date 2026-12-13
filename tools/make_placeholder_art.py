#!/usr/bin/env python3
"""Draw stand-in art for weapons, interiors, furniture, trees, village and tools.

    python3 tools/make_placeholder_art.py

Everything is drawn at 2x game resolution (sprites use scale 0.5 in Godot), so it
stays crisp under the 2x camera. Same style as the sketch: thick black wobbly
outlines and flat palette colours (docs/OPENTOONZ_PIPELINE.md).

These are PLACEHOLDERS. Replace any PNG with OpenToonz art of the same size and
anchor (listed in docs/ART_AND_ASSETS.md) and the game picks it up.
Needs: Python 3, numpy, pillow.
"""
import os
import random

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets/sprites")

# Palette (keep in sync with docs/OPENTOONZ_PIPELINE.md)
BLACK = (0, 0, 0, 255)
GRASS = (95, 223, 96, 255)
SKY = (30, 222, 172, 255)
RED_CAP = (192, 44, 52, 255)
BLUE_CAP = (0, 24, 232, 255)
SPOTS = (169, 198, 186, 255)
DOOR = (104, 96, 83, 255)
WOOD = (192, 148, 32, 255)
WOOD_DARK = (150, 112, 22, 255)
FLOOR = (140, 106, 69, 255)
FLOOR_DARK = (112, 82, 52, 255)
SOIL = (162, 117, 94, 255)
STEEL = (214, 222, 230, 255)
CLOTH = (237, 230, 214, 255)
GOLD = (240, 196, 60, 255)
LEAF = (70, 190, 70, 255)
POT = (196, 98, 60, 255)
STRING = (250, 250, 250, 255)
PURPLE_CAP = (142, 68, 173, 255)
LINE = 7  # outline width at 2x

rng = random.Random(7)  # fixed seed: rerunning gives identical files


def wobble(points, step=24, amount=1.6, closed=True):
    """Subdivide a polyline and jitter it so lines look hand drawn."""
    pts = list(points) + ([points[0]] if closed else [])
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(1, int(np.hypot(x1 - x0, y1 - y0) / step))
        for i in range(n):
            t = i / n
            out.append((x0 + (x1 - x0) * t + rng.uniform(-amount, amount),
                        y0 + (y1 - y0) * t + rng.uniform(-amount, amount)))
    if not closed:
        out.append(pts[-1])
    return out


def shape(d, points, fill, width=LINE, closed=True):
    pts = wobble(points, closed=closed)
    if closed and fill:
        d.polygon(pts, fill=fill)
    line = pts + [pts[0]] if closed else pts
    d.line(line, fill=BLACK, width=width, joint="curve")
    r = width / 2
    for x, y in line[:: max(1, len(line) // 40)]:
        d.ellipse((x - r, y - r, x + r, y + r), fill=BLACK)


def ellipse_pts(cx, cy, rx, ry, n=48, a0=0.0, a1=2 * np.pi):
    return [(cx + rx * np.cos(a), cy + ry * np.sin(a)) for a in np.linspace(a0, a1, n, endpoint=False)]


def rect_pts(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def canvas(w, h, color=(0, 0, 0, 0)):
    img = Image.new("RGBA", (w, h), color)
    return img, ImageDraw.Draw(img)


def save(img, rel):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print("wrote", rel, img.size)


# --- Weapons (drawn pointing RIGHT; the game rotates them toward the aim) -------

def sword():
    img, d = canvas(120, 40)
    shape(d, [(34, 14), (104, 14), (116, 20), (104, 26), (34, 26)], STEEL)  # blade
    d.line([(40, 20), (100, 20)], fill=(170, 180, 190, 255), width=3)
    shape(d, rect_pts(26, 4, 36, 36), GOLD)  # guard
    shape(d, rect_pts(6, 15, 27, 25), WOOD_DARK)  # handle
    shape(d, ellipse_pts(6, 20, 5, 5, 16), GOLD, width=5)
    save(img, "weapons/sword.png")


def bow():
    img, d = canvas(60, 120)
    arc = ellipse_pts(10, 60, 40, 54, 40, -np.pi / 2, np.pi / 2) + [(10, 114)]
    d.line(wobble(arc, closed=False), fill=BLACK, width=16, joint="curve")
    d.line(wobble(arc, closed=False), fill=(139, 90, 43, 255), width=8, joint="curve")
    d.line([(10, 8), (10, 112)], fill=STRING, width=3)
    shape(d, rect_pts(40, 50, 52, 70), WOOD_DARK, width=5)  # grip
    save(img, "weapons/bow.png")


def arrow():
    img, d = canvas(100, 24)
    d.line([(14, 12), (84, 12)], fill=BLACK, width=8)
    d.line([(14, 12), (84, 12)], fill=WOOD, width=4)
    shape(d, [(80, 4), (98, 12), (80, 20)], STEEL, width=5)
    shape(d, [(4, 4), (22, 12), (4, 20), (12, 12)], RED_CAP, width=4)
    save(img, "weapons/arrow.png")


def fist_icon():
    img, d = canvas(64, 64)
    shape(d, ellipse_pts(32, 34, 22, 18), WOOD)
    for x in (18, 28, 38):
        d.line([(x, 20), (x, 32)], fill=BLACK, width=4)
    save(img, "weapons/fists_icon.png")


# --- Interiors (960x540 rooms, drawn at 1920x1080) -----------------------------

W, H, WALL_H = 1920, 1080, 460


def room_base(cap, rug):
    img, d = canvas(W, H, FLOOR)
    # floor boards
    for i, y in enumerate(range(WALL_H + 70, H, 70)):
        d.line(wobble([(0, y), (W, y)], closed=False), fill=FLOOR_DARK, width=4)
        for x in range((i % 2) * 120, W, 240):
            d.line([(x, y - 70), (x, y)], fill=FLOOR_DARK, width=3)
    # back wall planks
    d.rectangle((0, 0, W, WALL_H), fill=WOOD)
    for x in range(0, W, 96):
        d.line(wobble([(x, 0), (x, WALL_H)], closed=False), fill=WOOD_DARK, width=5)
        d.line([(x + 30, 260), (x + 30, 300)], fill=WOOD_DARK, width=3)
    # mushroom-cap ceiling with spots
    ceiling = [(0, 0), (W, 0), (W, 120)] + [(x, 150 + 22 * np.sin(x / 140)) for x in range(W, -1, -60)] + [(0, 120)]
    shape(d, ceiling, cap, width=10)
    for cx in range(120, W, 330):
        shape(d, ellipse_pts(cx + rng.randint(-30, 30), 70 + rng.randint(-15, 15), 70, 32), SPOTS, width=6)
    # skirting line where wall meets floor
    d.line(wobble([(0, WALL_H), (W, WALL_H)], closed=False), fill=BLACK, width=10)
    # rug
    shape(d, ellipse_pts(W / 2, 800, 330, 130), rug, width=8)
    shape(d, ellipse_pts(W / 2, 800, 250, 92), tuple(min(255, c + 50) for c in rug[:3]) + (255,), width=5)
    # exit door gap at the bottom
    d.rectangle((W / 2 - 130, H - 60, W / 2 + 130, H), fill=(60, 45, 30, 255))
    shape(d, rect_pts(W / 2 - 130, H - 60, W / 2 + 130, H + 20), None, width=8, closed=True)
    return img, d


def window(d, cx, cy, r):
    shape(d, ellipse_pts(cx, cy, r, r), SKY, width=10)
    d.line([(cx - r, cy), (cx + r, cy)], fill=BLACK, width=8)
    d.line([(cx, cy - r), (cx, cy + r)], fill=BLACK, width=8)


def house_interior(team):
    cap, rug = (RED_CAP, RED_CAP) if team == "red" else (BLUE_CAP, BLUE_CAP)
    img, d = room_base(cap, rug)
    window(d, 1400, 290, 100)
    window(d, 520, 300, 80)
    save(img, f"interiors/house_interior_{team}.png")


def shop_interior():
    img, d = room_base(RED_CAP, PURPLE_CAP)
    for x0, x1 in ((120, 700), (1220, 1800)):
        for y in (250, 390):
            shape(d, rect_pts(x0, y, x1, y + 22), WOOD_DARK, width=6)
            for px in range(x0 + 40, x1 - 20, 110):
                shape(d, [(px - 22, y), (px + 22, y), (px + 16, y - 46), (px - 16, y - 46)], POT, width=5)
                for fx in (-14, 0, 14):
                    d.line([(px + fx, y - 46), (px + fx, y - 80)], fill=LEAF, width=5)
                    shape(d, ellipse_pts(px + fx, y - 84, 9, 9, 12), RED_CAP, width=4)
    # SHOP banner
    shape(d, rect_pts(800, 200, 1120, 290), CLOTH, width=8)
    for i, ch in enumerate("SHOP"):
        x = 840 + i * 64
        d.text((x, 212), ch, fill=BLACK, font_size=64)
    save(img, "interiors/shop_interior.png")


# --- Furniture (bottom-centre anchored in the game) ------------------------------

def bed(team):
    blanket = RED_CAP if team == "red" else BLUE_CAP
    img, d = canvas(420, 250)
    shape(d, rect_pts(10, 40, 70, 240), WOOD_DARK)  # headboard
    shape(d, rect_pts(20, 120, 410, 200), WOOD)  # frame
    shape(d, rect_pts(60, 90, 400, 140), CLOTH)  # mattress
    shape(d, rect_pts(160, 80, 405, 150), blanket)  # blanket
    shape(d, ellipse_pts(110, 98, 42, 22), CLOTH, width=6)  # pillow
    shape(d, rect_pts(28, 195, 50, 245), WOOD_DARK)  # legs
    shape(d, rect_pts(380, 195, 402, 245), WOOD_DARK)
    save(img, f"furniture/bed_{team}.png")


def table():
    img, d = canvas(300, 210)
    shape(d, rect_pts(30, 110, 52, 205), WOOD_DARK)
    shape(d, rect_pts(248, 110, 270, 205), WOOD_DARK)
    shape(d, rect_pts(8, 90, 292, 120), WOOD)
    shape(d, [(130, 90), (170, 90), (162, 50), (138, 50)], SPOTS, width=5)  # vase
    for fx, c in ((-14, RED_CAP), (0, GOLD), (14, RED_CAP)):
        d.line([(150 + fx, 52), (150 + fx * 1.4, 20)], fill=LEAF, width=5)
        shape(d, ellipse_pts(150 + fx * 1.4, 16, 10, 10, 12), c, width=4)
    save(img, "furniture/table.png")


def chest(open_):
    img, d = canvas(180, 150)
    shape(d, rect_pts(10, 60, 170, 145), WOOD)
    shape(d, rect_pts(10, 95, 170, 110), GOLD, width=5)
    if open_:
        shape(d, rect_pts(10, 8, 170, 60), WOOD_DARK)
        shape(d, rect_pts(22, 50, 158, 68), (40, 30, 20, 255), width=5)
        for x in (50, 80, 110, 135):
            shape(d, ellipse_pts(x, 58, 13, 8, 12), GOLD, width=4)
    else:
        shape(d, [(10, 60), (14, 30), (90, 16), (166, 30), (170, 60)], WOOD_DARK)
        shape(d, rect_pts(80, 50, 100, 75), GOLD, width=5)
    save(img, f"furniture/chest_{'open' if open_ else 'closed'}.png")


def counter():
    img, d = canvas(620, 210)
    shape(d, rect_pts(10, 40, 610, 205), WOOD)
    for x in range(60, 600, 140):
        shape(d, rect_pts(x, 80, x + 100, 180), WOOD_DARK, width=5)
    shape(d, rect_pts(0, 22, 620, 50), (214, 170, 60, 255))
    # coin pile on top
    for x in (470, 492, 514):
        shape(d, ellipse_pts(x, 18, 12, 7, 12), GOLD, width=4)
    save(img, "furniture/counter.png")


def plant_pot():
    img, d = canvas(110, 170)
    for ang in (-0.6, -0.2, 0.2, 0.6):
        tip = (55 + 70 * np.sin(ang), 80 - 70 * np.cos(ang))
        shape(d, [(55, 95), (tip[0] - 12, tip[1] + 10), tip, (tip[0] + 12, tip[1] + 10)], LEAF, width=5)
    shape(d, [(20, 95), (90, 95), (80, 165), (30, 165)], POT)
    save(img, "furniture/plant_pot.png")


def shopkeeper():
    src = np.array(Image.open(os.path.join(OUT, "characters/red_mushroom.png")).convert("RGBA")).astype(int)
    r, g, b = src[..., 0], src[..., 1], src[..., 2]
    red = (r > g + 50) & (r > b + 50)
    src[red, 0], src[red, 1], src[red, 2] = (r[red] * 0.74).astype(int), (g[red] * 1.0 + 24).astype(int), (b[red] + 125).clip(0, 255)
    save(Image.fromarray(src.astype(np.uint8), "RGBA"), "characters/shopkeeper.png")


# --- v0.4: homestead, trees, village, tools, helpers -----------------------------

LEAF_DARK = (44, 150, 62, 255)
BARK = (122, 84, 50, 255)
STEM = (237, 226, 200, 255)
STEEL_DARK = (150, 160, 172, 255)
CAN = (120, 170, 210, 255)
ORANGE_CAP = (232, 122, 40, 255)
HELPER_BLUE = (70, 130, 255, 255)
GREEN_CAP = (90, 170, 70, 255)
BROWN_CAP = (150, 95, 55, 255)
GREY_CAP = (140, 140, 150, 255)


def background_west():
    """The homestead west of the shop: the sketch background, mirrored, so the
    seam at x = 0 matches exactly (road and horizon line up)."""
    src = Image.open(os.path.join(OUT, "environment/overworld_background.png")).convert("RGBA")
    west = src.crop((0, 0, 1440, src.height)).transpose(Image.FLIP_LEFT_RIGHT)
    save(west, "environment/overworld_background_west.png")


def tree():
    img, d = canvas(240, 320)
    shape(d, [(100, 316), (104, 190), (136, 190), (140, 316)], BARK)  # trunk
    for (cx, cy, r) in ((120, 110, 92), (60, 150, 52), (180, 150, 52), (120, 60, 62)):
        shape(d, ellipse_pts(cx, cy, r, r * 0.9), LEAF_DARK)
    for (cx, cy, r) in ((100, 100, 22), (150, 70, 16), (165, 140, 18), (75, 150, 14)):
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=LEAF)
    save(img, "environment/tree.png")


def stump():
    img, d = canvas(120, 80)
    shape(d, [(26, 76), (30, 30), (90, 30), (94, 76)], BARK)
    shape(d, ellipse_pts(60, 30, 31, 12), (214, 176, 120, 255), width=5)
    d.arc((44, 22, 76, 38), 0, 360, fill=BARK, width=3)
    save(img, "environment/stump.png")


def text(d, xy, msg, size, fill=BLACK):
    from PIL import ImageFont
    font = ImageFont.load_default(size=size)
    d.text(xy, msg, font=font, fill=fill, anchor="mm")


def field_sign():
    img, d = canvas(150, 170)
    shape(d, rect_pts(68, 70, 82, 166), WOOD_DARK)  # post
    shape(d, rect_pts(8, 10, 142, 92), CLOTH)
    text(d, (75, 36), "FOR", 28)
    text(d, (75, 68), "SALE", 28, RED_CAP)
    save(img, "farm/field_sign.png")


def build_site():
    img, d = canvas(300, 150)
    shape(d, ellipse_pts(150, 95, 140, 48), SOIL)
    stakes = [(30, 95), (150, 52), (270, 95), (150, 138)]
    for i, (x, y) in enumerate(stakes):
        nx, ny = stakes[(i + 1) % 4]
        d.line([(x, y - 22), (nx, ny - 22)], fill=CLOTH, width=4)
    for x, y in stakes:
        shape(d, rect_pts(x - 6, y - 34, x + 6, y), WOOD_DARK, width=5)
    # little hammer
    shape(d, rect_pts(140, 82, 150, 118), WOOD, width=4)
    shape(d, rect_pts(126, 72, 166, 88), STEEL_DARK, width=4)
    save(img, "village/build_site.png")


def hut(name, cap, badge):
    img, d = canvas(300, 300)
    shape(d, rect_pts(92, 150, 208, 294), STEM)  # stem
    shape(d, [(126, 294), (126, 222), (150, 204), (174, 222), (174, 294)], DOOR)  # door
    d.ellipse((160, 252, 168, 260), fill=BLACK)
    cap_pts = ellipse_pts(150, 168, 146, 128, 40, np.pi, 2 * np.pi) + [(296, 168), (4, 168)]
    shape(d, cap_pts, cap)
    for (cx, cy, r) in ((70, 120, 16), (232, 118, 14), (110, 72, 12), (196, 70, 12)):
        shape(d, ellipse_pts(cx, cy, r, r * 0.8, 16), SPOTS, width=4)
    if badge:
        shape(d, ellipse_pts(150, 112, 32, 32, 24), CLOTH, width=5)
        badge(d, 150, 112)
    save(img, f"village/{name}.png")


def badge_flower(d, x, y):
    d.line([(x, y + 4), (x, y + 24)], fill=LEAF, width=5)
    for a in np.linspace(0, 2 * np.pi, 6, endpoint=False):
        px, py = x + 10 * np.cos(a), y - 4 + 10 * np.sin(a)
        d.ellipse((px - 7, py - 7, px + 7, py + 7), fill=RED_CAP, outline=BLACK, width=2)
    d.ellipse((x - 5, y - 9, x + 5, y + 1), fill=GOLD)


def badge_axe(d, x, y):
    d.line([(x - 14, y + 18), (x + 10, y - 16)], fill=BLACK, width=9)
    d.line([(x - 14, y + 18), (x + 10, y - 16)], fill=WOOD, width=5)
    shape(d, [(x + 2, y - 22), (x + 22, y - 14), (x + 14, y + 2), (x + 4, y - 8)], STEEL, width=4)


def badge_shield(d, x, y):
    shape(d, [(x - 18, y - 20), (x + 18, y - 20), (x + 18, y), (x, y + 22), (x - 18, y)], RED_CAP, width=4)
    d.line([(x, y - 16), (x, y + 14)], fill=GOLD, width=5)
    d.line([(x - 13, y - 6), (x + 13, y - 6)], fill=GOLD, width=5)


def market_stall():
    img, d = canvas(320, 280)
    shape(d, rect_pts(30, 70, 44, 270), WOOD_DARK)  # posts
    shape(d, rect_pts(276, 70, 290, 270), WOOD_DARK)
    shape(d, rect_pts(16, 170, 304, 272), WOOD)  # counter
    for x in range(44, 260, 68):
        shape(d, rect_pts(x, 196, x + 48, 252), WOOD_DARK, width=5)
    # awning: red/white stripes
    stripes = 6
    for i in range(stripes):
        x0 = 6 + i * 308 / stripes
        x1 = 6 + (i + 1) * 308 / stripes
        shape(d, [(x0, 20), (x1, 20), (x1, 80), (x0 + (x1 - x0) / 2, 96), (x0, 80)], RED_CAP if i % 2 == 0 else CLOTH, width=5)
    # flower pots on the counter
    for x in (70, 160, 250):
        shape(d, [(x - 18, 168), (x + 18, 168), (x + 13, 140), (x - 13, 140)], POT, width=4)
        for fx in (-8, 0, 8):
            d.line([(x + fx, 140), (x + fx * 1.5, 120)], fill=LEAF, width=4)
            d.ellipse((x + fx * 1.5 - 6, 108, x + fx * 1.5 + 6, 120), fill=RED_CAP, outline=BLACK, width=2)
    save(img, "village/market_stall.png")


# Tools are drawn pointing RIGHT with the handle on the left, like weapons.
def watering_can():
    img, d = canvas(90, 64)
    shape(d, [(52, 34), (84, 10), (88, 16), (60, 44)], CAN, width=5)  # spout
    shape(d, rect_pts(10, 22, 58, 60), CAN)  # body
    d.arc((2, 8, 40, 48), 90, 270, fill=BLACK, width=6)  # handle
    shape(d, ellipse_pts(86, 12, 6, 6, 12), STEEL_DARK, width=3)
    save(img, "tools/watering_can.png")


def axe():
    img, d = canvas(100, 48)
    shape(d, rect_pts(4, 20, 84, 28), WOOD)
    shape(d, [(64, 4), (92, 8), (96, 24), (92, 40), (64, 44), (72, 24)], STEEL)
    save(img, "tools/axe.png")


def spear():
    img, d = canvas(140, 24)
    shape(d, rect_pts(4, 9, 108, 15), WOOD)
    shape(d, [(104, 3), (136, 12), (104, 21)], STEEL, width=5)
    save(img, "tools/spear.png")


def club():
    img, d = canvas(90, 36)
    shape(d, [(4, 14), (40, 10), (86, 4), (88, 32), (40, 26), (4, 22)], BARK)
    save(img, "tools/club.png")


def recolour(src_rel, dst_rel, test, colour):
    src = np.array(Image.open(os.path.join(OUT, src_rel)).convert("RGBA")).astype(int)
    r, g, b = src[..., 0], src[..., 1], src[..., 2]
    mask = test(r, g, b)
    shade = (r + g + b)[mask] / max(1, (r + g + b)[mask].max())
    for c in range(3):
        src[mask, c] = (colour[c] * (0.55 + 0.45 * shade)).clip(0, 255).astype(int)
    save(Image.fromarray(src.astype(np.uint8), "RGBA"), dst_rel)


def helpers():
    recolour("characters/red_mushroom.png", "characters/helper_red.png",
             lambda r, g, b: (r > g + 50) & (r > b + 50), ORANGE_CAP)
    recolour("characters/blue_mushroom.png", "characters/helper_blue.png",
             lambda r, g, b: (b > r + 60) & (b > g + 60), HELPER_BLUE)


def wood_icon():
    img, d = canvas(64, 64)
    for y in (24, 44):
        shape(d, rect_pts(8, y - 9, 50, y + 9), BARK, width=5)
        shape(d, ellipse_pts(52, y, 8, 9, 16), (214, 176, 120, 255), width=4)
    save(img, "ui/wood_icon.png")


# --- v0.5: sky-less ground, HUD icons, particles, lamp post ---------------------

SKY_RGB = (30, 222, 172)


def ground_without_sky(src_rel, dst_rel):
    """The sketch background with its flat sky made transparent, so the animated
    sky shader (scenes/world/sky) shows through. Pixels near the sky colour fade
    out smoothly so the black horizon line stays crisp."""
    img = np.array(Image.open(os.path.join(OUT, src_rel)).convert("RGBA")).astype(float)
    diff = np.abs(img[..., :3] - np.array(SKY_RGB)).sum(axis=2)
    alpha = np.clip((diff - 40.0) / 60.0, 0.0, 1.0)
    # Only the top part of the picture is sky: never cut holes lower down.
    h = img.shape[0]
    alpha[int(h * 0.55):, :] = 1.0
    img[..., 3] = img[..., 3] * alpha
    save(Image.fromarray(img.astype(np.uint8), "RGBA"), dst_rel)


def icon(name, draw_fn, size=64):
    img, d = canvas(size, size)
    draw_fn(d)
    save(img, f"ui/icons/{name}.png")


def _coin(d):
    shape(d, ellipse_pts(32, 32, 26, 26), GOLD)
    shape(d, ellipse_pts(32, 32, 16, 16), (255, 222, 110, 255), width=4)
    d.line([(26, 22), (26, 42)], fill=(200, 150, 30, 255), width=5)


def _flower(d):
    d.line([(32, 40), (32, 62)], fill=LEAF, width=6)
    for a in np.linspace(0, 2 * np.pi, 6, endpoint=False):
        px, py = 32 + 14 * np.cos(a), 26 + 14 * np.sin(a)
        shape(d, ellipse_pts(px, py, 10, 10, 16), RED_CAP, width=4)
    shape(d, ellipse_pts(32, 26, 8, 8, 16), GOLD, width=4)


def _heart(d):
    pts = [(32, 58)] + ellipse_pts(20, 24, 14, 14, 20, np.pi * 0.75, np.pi * 2.0)[::-1][:0]
    pts = []
    for t in np.linspace(0, 2 * np.pi, 48, endpoint=False):
        x = 16 * np.sin(t) ** 3
        y = -(13 * np.cos(t) - 5 * np.cos(2 * t) - 2 * np.cos(3 * t) - np.cos(4 * t))
        pts.append((32 + x * 1.6, 30 + y * 1.6))
    shape(d, pts, (235, 60, 70, 255))
    d.ellipse((18, 18, 28, 26), fill=(255, 160, 160, 255))


def _house(d):
    shape(d, rect_pts(22, 34, 42, 60), STEM, width=5)
    shape(d, ellipse_pts(32, 36, 28, 24, 30, np.pi, 2 * np.pi) + [(60, 36), (4, 36)], RED_CAP)
    d.ellipse((14, 20, 22, 27), fill=SPOTS)
    d.ellipse((38, 16, 46, 23), fill=SPOTS)


def _blue_house(d):
    shape(d, rect_pts(22, 34, 42, 60), STEM, width=5)
    shape(d, ellipse_pts(32, 36, 28, 24, 30, np.pi, 2 * np.pi) + [(60, 36), (4, 36)], BLUE_CAP)
    d.ellipse((14, 20, 22, 27), fill=SPOTS)


def _sun(d):
    for a in np.linspace(0, 2 * np.pi, 10, endpoint=False):
        d.line([(32 + 18 * np.cos(a), 32 + 18 * np.sin(a)), (32 + 29 * np.cos(a), 32 + 29 * np.sin(a))], fill=BLACK, width=7)
        d.line([(32 + 18 * np.cos(a), 32 + 18 * np.sin(a)), (32 + 28 * np.cos(a), 32 + 28 * np.sin(a))], fill=GOLD, width=3)
    shape(d, ellipse_pts(32, 32, 16, 16), (255, 210, 60, 255))


def _moon(d):
    pass  # drawn with a mask in moon_icon()


def moon_icon():
    y, x = np.mgrid[0:64, 0:64]
    outer = np.hypot(x - 30, y - 32) < 24
    cut = np.hypot(x - 42, y - 24) < 20
    body = outer & ~cut
    border = np.zeros_like(body)
    for dy in range(-4, 5):
        for dx in range(-4, 5):
            if dx * dx + dy * dy <= 16:
                border |= np.roll(np.roll(body, dy, 0), dx, 1)
    arr = np.zeros((64, 64, 4), np.uint8)
    arr[border] = BLACK
    arr[body] = (240, 236, 200, 255)
    save(Image.fromarray(arr, "RGBA"), "ui/icons/moon.png")


def _star(d):
    pts = []
    for i in range(10):
        r = 28 if i % 2 == 0 else 12
        a = -np.pi / 2 + i * np.pi / 5
        pts.append((32 + r * np.cos(a), 34 + r * np.sin(a)))
    shape(d, pts, GOLD)


def _check(d):
    shape(d, ellipse_pts(32, 32, 26, 26), (90, 200, 90, 255))
    d.line([(20, 33), (29, 42), (45, 22)], fill=BLACK, width=10, joint="curve")
    d.line([(20, 33), (29, 42), (45, 22)], fill=(255, 255, 255, 255), width=5, joint="curve")


def _skull(d):
    shape(d, ellipse_pts(32, 28, 22, 20), CLOTH)
    shape(d, rect_pts(22, 40, 42, 56), CLOTH)
    d.ellipse((20, 22, 30, 32), fill=BLACK)
    d.ellipse((34, 22, 44, 32), fill=BLACK)
    for x in (27, 32, 37):
        d.line([(x, 46), (x, 56)], fill=BLACK, width=3)


def _gift(d):
    shape(d, rect_pts(10, 26, 54, 58), (90, 170, 230, 255))
    shape(d, rect_pts(6, 18, 58, 30), (110, 190, 245, 255))
    d.line([(32, 18), (32, 58)], fill=GOLD, width=8)
    shape(d, ellipse_pts(24, 14, 9, 6, 12), GOLD, width=4)
    shape(d, ellipse_pts(40, 14, 9, 6, 12), GOLD, width=4)


def particle_textures():
    def soft(size, name):
        y, x = np.mgrid[0:size, 0:size]
        r = np.hypot(x - size / 2 + 0.5, y - size / 2 + 0.5) / (size / 2)
        a = np.clip(1.0 - r, 0, 1) ** 1.6
        arr = np.zeros((size, size, 4), np.uint8)
        arr[..., :3] = 255
        arr[..., 3] = (a * 255).astype(np.uint8)
        save(Image.fromarray(arr, "RGBA"), f"fx/{name}.png")
    soft(64, "soft_circle")
    soft(256, "light")  # PointLight2D texture
    img, d = canvas(32, 32)
    d.ellipse((4, 4, 28, 28), fill=(255, 255, 255, 255))
    save(img, "fx/dot.png")
    img, d = canvas(40, 12)
    d.polygon([(0, 6), (20, 0), (40, 6), (20, 12)], fill=(255, 255, 255, 255))
    save(img, "fx/spark.png")
    img, d = canvas(28, 18)
    d.ellipse((1, 1, 27, 17), fill=(255, 255, 255, 255))
    d.line([(4, 9), (24, 9)], fill=(220, 220, 220, 255), width=2)
    save(img, "fx/petal.png")
    img, d = canvas(64, 64)
    for (cx, cy, r) in ((24, 36, 18), (40, 34, 20), (32, 24, 18), (20, 26, 12), (46, 44, 12)):
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255, 255))
    save(img, "fx/puff.png")
    img, d = canvas(32, 32)
    pts = []
    for i in range(8):
        r = 15 if i % 2 == 0 else 5
        a = -np.pi / 2 + i * np.pi / 4
        pts.append((16 + r * np.cos(a), 16 + r * np.sin(a)))
    d.polygon(pts, fill=(255, 255, 255, 255))
    save(img, "fx/twinkle.png")


def noise_texture(size=256):
    """Tileable smooth noise (R = big blobs, G = medium, B = fine grain).
    Shaders sample it with repeat for grass patches, cloud shadows and clouds."""
    rng = np.random.default_rng(77)
    out = np.zeros((size, size, 4), np.uint8)
    fy = np.fft.fftfreq(size)[:, None]
    fx = np.fft.fftfreq(size)[None, :]
    f = np.sqrt(fx * fx + fy * fy)
    for ch, cutoff in ((0, 0.02), (1, 0.06), (2, 0.25)):
        spectrum = np.fft.fft2(rng.normal(size=(size, size)))
        filt = np.exp(-(f / cutoff) ** 2)
        field = np.real(np.fft.ifft2(spectrum * filt))
        field = (field - field.min()) / (field.max() - field.min())
        out[..., ch] = (field * 255).astype(np.uint8)
    out[..., 3] = 255
    save(Image.fromarray(out, "RGBA"), "fx/noise.png")


def lamp_post():
    img, d = canvas(80, 240)
    shape(d, rect_pts(34, 60, 46, 236), (60, 50, 44, 255))
    shape(d, rect_pts(22, 226, 58, 238), (60, 50, 44, 255), width=5)
    shape(d, [(40, 60), (70, 52), (70, 60)], (60, 50, 44, 255), width=5)
    shape(d, rect_pts(56, 60, 76, 92), (255, 214, 110, 255), width=5)  # lantern glass
    shape(d, [(52, 60), (66, 48), (80, 60)], (60, 50, 44, 255), width=5)
    save(img, "environment/lamp_post.png")


if __name__ == "__main__":
    sword(); bow(); arrow(); fist_icon()
    house_interior("red"); house_interior("blue"); shop_interior()
    bed("red"); bed("blue"); table(); chest(False); chest(True); counter(); plant_pot()
    shopkeeper()
    # v0.4 (appended so the fixed random seed keeps the older files identical)
    background_west(); tree(); stump(); field_sign(); build_site()
    hut("hut_farmhand", GREEN_CAP, badge_flower); hut("hut_woodcutter", BROWN_CAP, badge_axe)
    hut("hut_guard", GREY_CAP, badge_shield); hut("hut_blue", BLUE_CAP, None)
    market_stall(); watering_can(); axe(); spear(); club(); helpers(); wood_icon()
    # v0.5
    ground_without_sky("environment/overworld_background.png", "environment/overworld_ground.png")
    ground_without_sky("environment/overworld_background_west.png", "environment/overworld_ground_west.png")
    for name, fn in (("coin", _coin), ("flower", _flower), ("heart", _heart), ("house", _house),
                     ("blue_house", _blue_house), ("sun", _sun), ("moon", _moon), ("star", _star),
                     ("check", _check), ("skull", _skull), ("gift", _gift)):
        icon(name, fn)
    particle_textures(); lamp_post(); moon_icon(); noise_texture()
