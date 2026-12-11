#!/usr/bin/env python3
"""Draw stand-in art for weapons, interiors and furniture.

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


if __name__ == "__main__":
    sword(); bow(); arrow(); fist_icon()
    house_interior("red"); house_interior("blue"); shop_interior()
    bed("red"); bed("blue"); table(); chest(False); chest(True); counter(); plant_pot()
    shopkeeper()
