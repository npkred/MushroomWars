#!/usr/bin/env python3
"""Render the v0.7 menu/HUD icons: chunky pre-lit "3D sticker" icons.

    python3 tools/make_ui_art.py            # writes assets/sprites/ui/hd/*.png
    python3 tools/make_ui_art.py --sheet out.png   # also a contact sheet

Every icon is a stack of flat parts (PIL masks on a 4x canvas). Each part gets a
bevel from a distance transform, normals from that height field and the game's
sun (key light from the upper left, like tools/make_medal_art.py), a glossy
specular, then the whole icon gets a near-black ink outline and a soft drop
shadow. Deterministic (no randomness), so rerunning gives identical files.
Needs: Python 3, numpy, scipy, pillow.

Icons (all square, transparent):
  coin, wood, lock, villager, town, swords, ammo, gear,
  tab_guns, tab_melee, tab_hero, tab_farm, tab_town,
  up_* (one per shop upgrade: walls, thorns, fertilizer, harvest, quality,
  fields, watering, muscles, boots)
  v0.9 [PAD] button glyphs (GLYPHS, Controls.glyph()): pad_a/b/x/y, pad_lb/rb,
  pad_lt/rt, pad_start, pad_back, pad_dpad, pad_lstick, pad_rstick,
  key_cap (blank keycap, used as a nine-patch behind key names), mouse_left/right,
  tab_pad (gamepad icon for the settings CONTROLS tab).
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets/sprites/ui/hd")

SS = 4
INK = np.array([18, 10, 6]) / 255.0
LIGHT = np.array([-0.45, -0.75, 0.55])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
HALF = np.array([0.0, 0.0, 1.0]) + LIGHT
HALF = HALF / np.linalg.norm(HALF)


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255.0


class Icon:
    """A stack of parts on an N x N canvas (N = size * SS)."""

    def __init__(self, size):
        self.size = size
        self.n = size * SS
        self.color = np.zeros((self.n, self.n, 3))
        self.alpha = np.zeros((self.n, self.n))

    # Coordinates are given in a 100 x 100 design box.
    def p(self, v):
        return v * self.n / 100.0

    def pts(self, points):
        return [(self.p(x), self.p(y)) for x, y in points]

    def mask(self, fn):
        img = Image.new("L", (self.n, self.n), 0)
        fn(ImageDraw.Draw(img), self)
        return np.asarray(img, dtype=np.float64) / 255.0

    def part(self, fn, color, bevel=6.0, gloss=0.5, flat=False):
        """Adds a lit part. fn(draw, icon) draws the mask with icon.p()/pts()."""
        m = self.mask(fn)
        self.add(m, color, bevel, gloss, flat)
        return m

    def add(self, m, color, bevel=6.0, gloss=0.5, flat=False):
        col = rgb(color) if isinstance(color, str) else np.array(color)
        inside = m > 0.5
        if flat:
            shade = np.ones_like(m)[..., None] * col
        else:
            b = max(1.0, self.p(bevel))
            dist = ndimage.distance_transform_edt(inside)
            t = np.clip(dist / b, 0.0, 1.0)
            height = np.sqrt(1.0 - (1.0 - t) ** 2) * b
            height = ndimage.gaussian_filter(height, 1.2)
            gy, gx = np.gradient(height)
            normal = np.dstack([-gx, -gy, np.ones_like(height)])
            normal /= np.linalg.norm(normal, axis=2, keepdims=True)
            diffuse = np.clip(normal @ LIGHT, 0.0, 1.0)
            spec = np.clip(normal @ HALF, 0.0, 1.0) ** 40 * gloss
            # A soft top-left to bottom-right gradient makes big flat areas read as round.
            yy, xx = np.mgrid[0:self.n, 0:self.n] / self.n
            grad = 1.08 - 0.22 * (0.6 * yy + 0.4 * xx)
            shade = col * (0.42 + 0.7 * diffuse[..., None]) * grad[..., None] + spec[..., None]
            # Cavity: a darker line where the part meets the parts under it.
            edge = np.clip(1.0 - dist / max(1.0, self.p(1.6)), 0.0, 1.0) * 0.35
            shade = shade * (1.0 - edge[..., None])
        a = np.clip(m, 0.0, 1.0)
        self.color = self.color * (1.0 - a[..., None]) + np.clip(shade, 0.0, 1.0) * a[..., None]
        self.alpha = np.maximum(self.alpha, a)

    def highlight(self, fn, strength=0.55, blur=2.0):
        """A soft white gloss streak (screen-ish) on top of what is there."""
        m = self.mask(fn)
        m = ndimage.gaussian_filter(m, self.p(blur)) * strength
        m *= self.alpha
        self.color = self.color + (1.0 - self.color) * m[..., None]

    def save(self, name, outline=3.2, shadow=True):
        n = self.n
        a = self.alpha
        ring = ndimage.grey_dilation(a, footprint=_disk(int(self.p(outline) / 2.0)))
        col = self.color * a[..., None] + INK * (1.0 - a[..., None])
        alpha = np.maximum(a, ring)
        if shadow:
            sh = ndimage.shift(alpha, (self.p(3.5), self.p(1.0)), order=1)
            sh = ndimage.gaussian_filter(sh, self.p(2.2)) * 0.45
            out_a = alpha + sh * (1.0 - alpha)
            col = np.where(out_a[..., None] > 0, (col * alpha[..., None]) / np.maximum(out_a, 1e-6)[..., None], 0)
            alpha = out_a
        img = np.dstack([np.clip(col, 0, 1), np.clip(alpha, 0, 1)])
        im = Image.fromarray((img * 255).astype(np.uint8), "RGBA")
        # Premultiply before downsampling so dark fringes don't appear.
        im = _downsample(im, self.size)
        os.makedirs(OUT, exist_ok=True)
        path = os.path.join(OUT, name + ".png")
        im.save(path)
        return path


def _disk(r):
    r = max(1, r)
    y, x = np.ogrid[-r:r + 1, -r:r + 1]
    return x * x + y * y <= r * r


def _downsample(im, size):
    arr = np.asarray(im, dtype=np.float64) / 255.0
    a = arr[..., 3:4]
    pre = np.concatenate([arr[..., :3] * a, a], axis=2)
    pim = Image.fromarray((pre * 255).astype(np.uint8), "RGBA").resize((size, size), Image.LANCZOS)
    p = np.asarray(pim, dtype=np.float64) / 255.0
    a2 = p[..., 3:4]
    rgbv = np.where(a2 > 0, p[..., :3] / np.maximum(a2, 1e-6), 0)
    return Image.fromarray((np.clip(np.concatenate([rgbv, a2], axis=2), 0, 1) * 255).astype(np.uint8), "RGBA")


def _rot(points, deg, cx=50.0, cy=50.0):
    a = math.radians(deg)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca) for x, y in points]


def _ellipse(cx, cy, rx, ry):
    return lambda d, ic: d.ellipse([ic.p(cx - rx), ic.p(cy - ry), ic.p(cx + rx), ic.p(cy + ry)], fill=255)


def _rect(x0, y0, x1, y1, r=0.0):
    return lambda d, ic: d.rounded_rectangle([ic.p(x0), ic.p(y0), ic.p(x1), ic.p(y1)], radius=ic.p(r), fill=255)


def _poly(points):
    return lambda d, ic: d.polygon(ic.pts(points), fill=255)


# --- Icons ----------------------------------------------------------------------------

def coin(size=96):
    ic = Icon(size)
    ic.part(_ellipse(50, 50, 44, 44), "#d99a1c", bevel=9, gloss=0.9)
    ic.part(_ellipse(50, 50, 33, 33), "#f6c540", bevel=3, gloss=0.6)
    # Embossed mushroom: cap + stem.
    cap = lambda d, i: d.chord([i.p(28), i.p(26), i.p(72), i.p(66)], 180, 360, fill=255)
    ic.part(_rect(43, 44, 57, 70, 4), "#ffe08a", bevel=3, gloss=0.8)
    ic.part(cap, "#ffd257", bevel=4, gloss=0.9)
    ic.highlight(_ellipse(36, 28, 14, 7), 0.5, 1.5)
    return ic


def wood(size=96):
    ic = Icon(size)
    for y in (64, 40):
        x0 = 10 if y == 64 else 18
        ic.part(_rect(x0, y - 13, x0 + 62, y + 13, 12), "#8a5530", bevel=6, gloss=0.25)
        ic.part(_ellipse(x0 + 64, y, 11, 13), "#e9c48c", bevel=4, gloss=0.3)
        ic.part(lambda d, i, cx=x0 + 64, cy=y: d.ellipse([i.p(cx - 6), i.p(cy - 7.5), i.p(cx + 6), i.p(cy + 7.5)], outline=255, width=int(i.p(2))), "#a87442", bevel=1, gloss=0.0)
        ic.part(_rect(x0 + 10, y - 6, x0 + 46, y - 3, 1.5), "#6e3f20", bevel=1, gloss=0.0)
    return ic


def lock(size=128):
    ic = Icon(size)
    ic.part(lambda d, i: d.arc([i.p(27), i.p(8), i.p(73), i.p(62)], 180, 360, fill=255, width=int(i.p(10))), "#b9c2cf", bevel=5, gloss=1.0)
    ic.part(_rect(27, 33, 33, 50, 2), "#b9c2cf", bevel=3, gloss=1.0)
    ic.part(_rect(67, 33, 73, 50, 2), "#b9c2cf", bevel=3, gloss=1.0)
    ic.part(_rect(16, 42, 84, 92, 12), "#e6a520", bevel=8, gloss=0.9)
    ic.part(_ellipse(50, 61, 7, 7), "#2a1608", bevel=2, gloss=0.0)
    ic.part(_poly([(45, 63), (55, 63), (57, 80), (43, 80)]), "#2a1608", bevel=2, gloss=0.0)
    ic.highlight(_rect(22, 46, 60, 52, 3), 0.45, 1.2)
    return ic


def _mushroom_head(ic, cap_color, spots=True, face=True, bandana=None):
    cap = lambda d, i: d.chord([i.p(8), i.p(6), i.p(92), i.p(78)], 180, 360, fill=255)
    ic.part(_ellipse(50, 66, 26, 26), "#f1ddbc", bevel=8, gloss=0.3)
    ic.part(cap, cap_color, bevel=10, gloss=0.7)
    if spots:
        for cx, cy, r in ((30, 26, 7), (54, 18, 6), (72, 30, 6.5), (44, 34, 4)):
            ic.part(_ellipse(cx, cy, r, r * 0.8), "#fff4e4", bevel=2, gloss=0.4)
    if bandana:
        ic.part(_rect(24, 44, 76, 52, 3), bandana, bevel=2, gloss=0.4)
        ic.part(_poly([(74, 46), (92, 40), (90, 50), (74, 51)]), bandana, bevel=2, gloss=0.3)
    if face:
        # v0.9 face style: big white eyes, dark pupils glancing right with a shine,
        # thick brows, a small open smile (same look as the character renders).
        for ex in (40.5, 59.5):
            ic.part(_ellipse(ex, 62, 6.2, 7.4), "#fdfaf2", bevel=1.5, gloss=0.3)
            ic.part(_ellipse(ex + 1.6, 63, 3.6, 4.4), "#241208", bevel=1, gloss=0.0)
            ic.part(_ellipse(ex + 0.6, 61.4, 1.3, 1.3), "#ffffff", bevel=0.5, gloss=0.0)
        ic.part(_poly([(33, 52), (46, 50.5), (46.5, 53.5), (33.5, 55)]), "#241208", bevel=1, gloss=0.0)
        ic.part(_poly([(53.5, 50.5), (67, 51), (66.5, 54), (53, 53.5)]), "#241208", bevel=1, gloss=0.0)
        ic.part(lambda d, i: d.chord([i.p(42), i.p(70), i.p(60), i.p(84)], 0, 180, fill=255), "#6e1a1e", bevel=1, gloss=0.0)
        ic.part(lambda d, i: d.chord([i.p(44), i.p(71), i.p(58), i.p(77)], 0, 180, fill=255), "#ffffff", bevel=1, gloss=0.2)
    ic.highlight(_ellipse(32, 18, 14, 6), 0.5, 1.6)


def villager(size=96):
    ic = Icon(size)
    _mushroom_head(ic, "#e0353c")
    return ic


def town(size=96):
    ic = Icon(size)
    ic.part(_rect(48, 2, 52, 30, 1), "#5a3a22", bevel=1.5, gloss=0.2)
    ic.part(_poly([(52, 3), (72, 9), (52, 16)]), "#ffcf3a", bevel=2, gloss=0.5)
    ic.part(_rect(24, 50, 76, 94, 8), "#d9b88a", bevel=7, gloss=0.25)
    ic.part(lambda d, i: d.chord([i.p(4), i.p(14), i.p(96), i.p(86)], 180, 360, fill=255), "#e0353c", bevel=10, gloss=0.7)
    for cx, cy, r in ((26, 34, 6.5), (50, 24, 6), (74, 36, 6)):
        ic.part(_ellipse(cx, cy, r, r * 0.8), "#fff4e4", bevel=2, gloss=0.4)
    ic.part(lambda d, i: d.chord([i.p(40), i.p(62), i.p(60), i.p(94)], 180, 360, fill=255), "#6b3d1e", bevel=3, gloss=0.2)
    ic.part(_rect(40, 78, 60, 94, 0), "#6b3d1e", bevel=3, gloss=0.2)
    ic.highlight(_ellipse(30, 26, 14, 6), 0.45, 1.6)
    return ic


def _sword(ic, deg, blade="#dfe6ef", w=1.0):
    """A sword pointing up, rotated by deg; w widens it (blade, guard, grip)."""
    def sx(points):
        return _rot([(50 + (x - 50) * w, y) for x, y in points], deg)
    ic.part(_poly(sx([(47, 6), (53, 6), (53, 66), (50, 72), (47, 66)])), blade, bevel=3 * w, gloss=1.0)
    ic.part(_poly(sx([(50, 10), (52, 10), (52, 62), (50, 66)])), "#ffffff", bevel=1, gloss=0.6)
    ic.part(_poly(sx([(36, 66), (64, 66), (64, 72), (36, 72)])), "#e8b23a", bevel=2.5 * w, gloss=0.8)
    ic.part(_poly(sx([(47, 72), (53, 72), (53, 88), (47, 88)])), "#7a4826", bevel=2 * w, gloss=0.3)
    ic.part(_ellipse(*_rot([(50, 92)], deg)[0], 5 * w, 5 * w), "#e8b23a", bevel=2, gloss=0.8)


def swords(size=96):
    ic = Icon(size)
    _sword(ic, -40)
    _sword(ic, 40)
    return ic


def tab_melee(size=96):
    ic = Icon(size)
    _sword(ic, 38, w=1.9)
    return ic


def tab_guns(size=96):
    ic = Icon(size)
    body = "#3b4250"
    ic.part(_poly([(30, 58), (46, 58), (40, 92), (22, 92)]), "#6b3f22", bevel=4, gloss=0.3)  # grip
    ic.part(lambda d, i: d.arc([i.p(40), i.p(50), i.p(62), i.p(76)], 0, 180, fill=255, width=int(i.p(4))), body, bevel=2, gloss=0.6)
    ic.part(_rect(8, 32, 90, 50, 4), body, bevel=4, gloss=0.9)  # slide
    ic.part(_rect(14, 48, 70, 60, 3), "#2b303b", bevel=3, gloss=0.5)  # frame
    ic.part(_rect(84, 36, 96, 46, 2), "#262a33", bevel=2, gloss=0.6)  # muzzle
    ic.part(_rect(16, 26, 24, 33, 1), body, bevel=1.5, gloss=0.5)  # sight
    ic.part(_rect(40, 36, 80, 40, 1), "#e85a2a", bevel=1, gloss=0.6)  # stripe
    ic.highlight(_rect(12, 33, 80, 37, 2), 0.4, 1.0)
    return ic


def tab_hero(size=96):
    ic = Icon(size)
    _mushroom_head(ic, "#e0353c", spots=True, face=True, bandana="#262a33")
    return ic


def tab_farm(size=96):
    ic = Icon(size)
    ic.part(_rect(47, 40, 53, 94, 3), "#3f9a35", bevel=3, gloss=0.4)
    ic.part(_poly([(50, 76), (22, 62), (14, 70), (34, 80)]), "#56b847", bevel=3, gloss=0.4)
    ic.part(_poly([(50, 66), (80, 52), (88, 60), (66, 72)]), "#56b847", bevel=3, gloss=0.4)
    for k in range(6):
        a = math.radians(k * 60 - 90)
        ic.part(_ellipse(50 + 15 * math.cos(a), 30 + 15 * math.sin(a), 11, 11), "#f04a6a", bevel=4, gloss=0.6)
    ic.part(_ellipse(50, 30, 9, 9), "#ffd23a", bevel=4, gloss=0.8)
    return ic


def ammo(size=64):
    ic = Icon(size)
    ic.part(_rect(32, 40, 68, 92, 3), "#d8a03a", bevel=4, gloss=0.9)
    ic.part(lambda d, i: d.chord([i.p(32), i.p(6), i.p(68), i.p(70)], 180, 360, fill=255), "#c97a3a", bevel=5, gloss=0.8)
    ic.part(_rect(32, 38, 68, 42, 0), "#8a5a20", bevel=1, gloss=0.2)
    ic.part(_rect(29, 84, 71, 94, 2), "#b8862e", bevel=2, gloss=0.6)
    return ic


def gear(size=96):
    ic = Icon(size)
    teeth = []
    for k in range(16):
        a = math.radians(k * 22.5)
        r = 46 if k % 2 == 0 else 36
        for da in (-7, 7):
            aa = a + math.radians(da)
            teeth.append((50 + r * math.cos(aa), 50 + r * math.sin(aa)))
    ic.part(_poly(teeth), "#aab3c0", bevel=6, gloss=0.9)
    ic.part(_ellipse(50, 50, 14, 14), "#3b4250", bevel=4, gloss=0.3)
    return ic


# --- Shop upgrade icons (192 px, shown big on the shop cards) -------------------------

def up_walls(size=192):
    ic = Icon(size)
    ic.part(_poly([(50, 6), (88, 18), (84, 58), (50, 94), (16, 58), (12, 18)]), "#c9cfd8", bevel=7, gloss=1.0)
    ic.part(_poly([(50, 16), (78, 25), (75, 56), (50, 82), (25, 56), (22, 25)]), "#d23a3a", bevel=5, gloss=0.7)
    for row, y in enumerate((30, 44, 58)):
        off = 0 if row % 2 == 0 else 7
        for x in (30 + off, 44 + off, 58 + off):
            if 26 <= x <= 66:
                ic.part(_rect(x, y, x + 12, y + 10, 2), "#e9d2b0", bevel=2, gloss=0.3)
    ic.highlight(_poly([(20, 20), (48, 11), (46, 18), (22, 26)]), 0.55, 1.2)
    return ic


def up_thorns(size=192):
    ic = Icon(size)
    for x in (10, 30, 50, 70):
        ic.part(_poly([(x, 92), (x + 10, 30), (x + 20, 92)]), "#7c5a3a", bevel=4, gloss=0.4)
        ic.part(_poly([(x + 6, 52), (x + 10, 30), (x + 14, 52)]), "#d9d4c8", bevel=2, gloss=0.9)
    ic.part(_rect(4, 62, 96, 72, 3), "#5e3f24", bevel=3, gloss=0.3)
    for x in (16, 36, 56, 76):
        ic.part(_poly([(x, 62), (x + 6, 50), (x + 10, 62)]), "#3f9a35", bevel=2, gloss=0.5)
    return ic


def up_fertilizer(size=192):
    ic = Icon(size)
    ic.part(_poly([(22, 34), (78, 34), (86, 90), (14, 90)]), "#c79a5a", bevel=8, gloss=0.3)
    ic.part(_rect(26, 24, 74, 38, 5), "#a87842", bevel=4, gloss=0.3)
    ic.part(_ellipse(50, 66, 16, 16), "#f4e6c8", bevel=3, gloss=0.4)
    ic.part(_rect(48, 58, 52, 76, 1), "#3f9a35", bevel=1.5, gloss=0.4)
    ic.part(_poly([(50, 66), (38, 58), (36, 64), (46, 69)]), "#56b847", bevel=2, gloss=0.4)
    ic.part(_poly([(50, 62), (62, 54), (64, 60), (54, 65)]), "#56b847", bevel=2, gloss=0.4)
    for x, y in ((40, 16), (52, 10), (62, 18)):
        ic.part(_ellipse(x, y, 4, 4), "#8bd86a", bevel=2, gloss=0.6)
    return ic


def _flower(ic, cx, cy, r, petal, core="#ffd23a"):
    ic.part(_rect(cx - 2.5, cy, cx + 2.5, 96, 2), "#3f9a35", bevel=2, gloss=0.4)
    for k in range(6):
        a = math.radians(k * 60 - 90)
        ic.part(_ellipse(cx + r * math.cos(a), cy + r * math.sin(a), r * 0.75, r * 0.75), petal, bevel=3, gloss=0.6)
    ic.part(_ellipse(cx, cy, r * 0.6, r * 0.6), core, bevel=3, gloss=0.8)


def up_harvest(size=192):
    ic = Icon(size)
    _flower(ic, 30, 40, 13, "#f04a6a")
    _flower(ic, 70, 36, 13, "#f07ad0")
    _flower(ic, 50, 56, 14, "#ff6a4a")
    ic.part(_poly([(8, 76), (92, 76), (84, 96), (16, 96)]), "#b07a46", bevel=5, gloss=0.3)
    return ic


def up_quality(size=192):
    ic = Icon(size)
    _flower(ic, 42, 36, 18, "#f04a6a")
    # A coin in the lower right corner.
    ic.part(_ellipse(72, 72, 20, 20), "#d99a1c", bevel=6, gloss=0.9)
    ic.part(_ellipse(72, 72, 14, 14), "#f6c540", bevel=2, gloss=0.6)
    ic.part(_rect(70, 62, 74, 82, 1), "#ffe08a", bevel=1.5, gloss=0.8)
    ic.part(_rect(64, 70, 80, 74, 1), "#ffe08a", bevel=1.5, gloss=0.8)
    return ic


def up_fields(size=192):
    ic = Icon(size)
    ic.part(_poly([(4, 60), (50, 38), (96, 60), (50, 84)]), "#6b4426", bevel=6, gloss=0.2)
    for i in range(3):
        y = 50 + i * 10
        ic.part(_poly([(16 + i * 8, y + 6), (50 - i * 0, y - 6 + i * 2), (84 - i * 8, y + 6), (50, y + 14)]), "#7d5230", bevel=2, gloss=0.2)
    for x, y in ((30, 54), (50, 46), (70, 54), (40, 64), (60, 64), (50, 74)):
        ic.part(_rect(x - 1.5, y - 10, x + 1.5, y, 1), "#3f9a35", bevel=1, gloss=0.3)
        ic.part(_ellipse(x - 4, y - 10, 4, 2.5), "#56b847", bevel=1.5, gloss=0.4)
        ic.part(_ellipse(x + 4, y - 11, 4, 2.5), "#56b847", bevel=1.5, gloss=0.4)
    ic.part(_rect(76, 14, 80, 46, 1), "#7a4826", bevel=1.5, gloss=0.3)
    ic.part(_rect(62, 12, 94, 30, 3), "#f2e2c0", bevel=3, gloss=0.3)
    ic.part(_rect(66, 18, 90, 23, 1), "#d23a3a", bevel=1, gloss=0.3)
    return ic


def up_watering(size=192):
    ic = Icon(size)
    ic.part(_poly([(66, 52), (94, 22), (98, 28), (74, 62)]), "#3d8fb0", bevel=3, gloss=0.8)
    ic.part(_ellipse(95, 24, 6, 6), "#2d6f8c", bevel=2, gloss=0.6)
    ic.part(_rect(16, 40, 72, 90, 10), "#4aa8cc", bevel=8, gloss=0.9)
    ic.part(lambda d, i: d.arc([i.p(24), i.p(18), i.p(62), i.p(58)], 180, 360, fill=255, width=int(i.p(7))), "#2d6f8c", bevel=3, gloss=0.6)
    ic.part(_rect(16, 56, 72, 62, 0), "#2d6f8c", bevel=1.5, gloss=0.3)
    for x, y in ((90, 44), (96, 52), (86, 56)):
        ic.part(_ellipse(x, y, 3, 4), "#9fe0ff", bevel=2, gloss=0.9)
    ic.highlight(_rect(22, 44, 40, 84, 6), 0.35, 1.5)
    return ic


def up_muscles(size=192):
    ic = Icon(size)
    for x in (8, 76):
        ic.part(_rect(x, 26, x + 16, 74, 5), "#3b4250", bevel=4, gloss=0.9)
    for x in (22, 64):
        ic.part(_rect(x, 34, x + 14, 66, 4), "#d23a3a", bevel=4, gloss=0.8)
    ic.part(_rect(34, 44, 66, 56, 3), "#c9cfd8", bevel=3, gloss=1.0)
    ic.highlight(_rect(10, 30, 22, 40, 3), 0.4, 1.0)
    return ic


def up_boots(size=192):
    ic = Icon(size)
    ic.part(_poly([(24, 10), (56, 10), (58, 56), (88, 62), (94, 78), (90, 88), (18, 88), (20, 50)]), "#8a4b2a", bevel=8, gloss=0.5)
    ic.part(_rect(14, 82, 96, 94, 4), "#3a2414", bevel=4, gloss=0.4)
    ic.part(_rect(22, 10, 58, 22, 4), "#d23a3a", bevel=3, gloss=0.6)
    for y in (30, 40, 50):
        ic.part(_rect(30, y, 50, y + 3, 1), "#f2e2c0", bevel=1, gloss=0.4)
    ic.part(_poly([(4, 50), (16, 46), (16, 54)]), "#ffd23a", bevel=1.5, gloss=0.6)
    ic.part(_poly([(0, 66), (14, 62), (14, 70)]), "#ffd23a", bevel=1.5, gloss=0.6)
    ic.highlight(_rect(28, 14, 50, 18, 2), 0.5, 1.0)
    return ic


ICONS = {
    "coin": coin, "wood": wood, "lock": lock, "villager": villager, "town": town,
    "swords": swords, "ammo": ammo, "gear": gear,
    "tab_guns": tab_guns, "tab_melee": tab_melee, "tab_hero": tab_hero,
    "tab_farm": tab_farm, "tab_town": town,
    "up_walls": up_walls, "up_thorns": up_thorns, "up_fertilizer": up_fertilizer,
    "up_harvest": up_harvest, "up_quality": up_quality, "up_fields": up_fields,
    "up_watering": up_watering, "up_muscles": up_muscles, "up_boots": up_boots,
}


# --- v0.9 [PAD] button glyphs -----------------------------------------------------------
# Xbox-style names (the Steam Deck has the same A/B/X/Y layout). Letters use the
# game's title font (LilitaOne, read straight from the .woff2), so they match the UI.

FONT_PATH = os.path.join(ROOT, "assets/fonts/LilitaOne-Regular.woff2")
PAD_DARK = "#3b3f4a"
PAD_FACE = {"a": "#4cc04a", "b": "#e8453c", "x": "#3d8ef0", "y": "#f5c021"}


def _text_mask(ic, text, cx, cy, size):
    """Mask of `text` centred on (cx, cy) in design units, `size` = cap height-ish."""
    from PIL import ImageFont
    font = ImageFont.truetype(FONT_PATH, int(ic.p(size)))
    img = Image.new("L", (ic.n, ic.n), 0)
    d = ImageDraw.Draw(img)
    box = d.textbbox((0, 0), text, font=font)
    w, h = box[2] - box[0], box[3] - box[1]
    d.text((ic.p(cx) - w / 2.0 - box[0], ic.p(cy) - h / 2.0 - box[1]), text, font=font, fill=255)
    return np.asarray(img, dtype=np.float64) / 255.0


def _letter(ic, text, cx=50, cy=50, size=46, color="#ffffff"):
    m = _text_mask(ic, text, cx, cy, size)
    # A thin ink rim around the letter keeps it readable on any face colour.
    rim = ndimage.grey_dilation(m, footprint=_disk(max(1, int(ic.p(1.6)))))
    ic.add(rim, "#16100c", bevel=0.8, gloss=0.0, flat=True)
    ic.add(m, color, bevel=1.4, gloss=0.35)


def _face_button(key, size=96):
    ic = Icon(size)
    ic.part(_ellipse(50, 52, 44, 44), "#1d1a1f", bevel=3, gloss=0.2)
    ic.part(_ellipse(50, 49, 40, 40), PAD_FACE[key], bevel=9, gloss=0.6)
    ic.highlight(_ellipse(38, 30, 18, 9), 0.4, 2.0)
    _letter(ic, key.upper(), 50, 50, 50)
    return ic


def _bumper(text, size=96):
    ic = Icon(size)
    ic.part(_rect(4, 24, 96, 80, 22), "#1d1a1f", bevel=3, gloss=0.2)
    ic.part(_rect(8, 22, 92, 74, 20), PAD_DARK, bevel=7, gloss=0.5)
    ic.highlight(_rect(18, 27, 82, 34, 3), 0.3, 1.5)
    _letter(ic, text, 50, 49, 40)
    return ic


def _trigger(text, size=96):
    ic = Icon(size)
    ic.part(_rect(14, 6, 86, 94, 26), "#1d1a1f", bevel=3, gloss=0.2)
    ic.part(_rect(18, 4, 82, 88, 24), PAD_DARK, bevel=8, gloss=0.5)
    ic.highlight(_rect(27, 10, 73, 18, 4), 0.3, 1.5)
    _letter(ic, text, 50, 50, 40)
    return ic


def _round_dark(size=96):
    ic = Icon(size)
    ic.part(_ellipse(50, 52, 44, 44), "#1d1a1f", bevel=3, gloss=0.2)
    ic.part(_ellipse(50, 49, 40, 40), PAD_DARK, bevel=9, gloss=0.55)
    ic.highlight(_ellipse(38, 30, 18, 9), 0.3, 2.0)
    return ic


def pad_a(size=96):
    return _face_button("a", size)


def pad_b(size=96):
    return _face_button("b", size)


def pad_x(size=96):
    return _face_button("x", size)


def pad_y(size=96):
    return _face_button("y", size)


def pad_lb(size=96):
    return _bumper("LB", size)


def pad_rb(size=96):
    return _bumper("RB", size)


def pad_lt(size=96):
    return _trigger("LT", size)


def pad_rt(size=96):
    return _trigger("RT", size)


def pad_start(size=96):
    """Menu button (three lines)."""
    ic = _round_dark(size)
    for y in (36, 49, 62):
        ic.part(_rect(31, y - 4, 69, y + 4, 4), "#f4f1ea", bevel=1.5, gloss=0.3)
    return ic


def pad_back(size=96):
    """View button (two overlapping windows)."""
    ic = _round_dark(size)
    ic.part(_rect(27, 30, 59, 56, 5), "#f4f1ea", bevel=1.5, gloss=0.3)
    ic.part(_rect(33, 36, 53, 50, 2), PAD_DARK, bevel=1.0, gloss=0.2)
    ic.part(_rect(41, 42, 73, 68, 5), "#f4f1ea", bevel=1.5, gloss=0.3)
    return ic


def pad_dpad(size=96):
    ic = Icon(size)
    ic.part(_rect(33, 6, 67, 94, 8), "#1d1a1f", bevel=3, gloss=0.2)
    ic.part(_rect(6, 33, 94, 67, 8), "#1d1a1f", bevel=3, gloss=0.2)
    ic.part(_rect(36, 9, 64, 91, 6), PAD_DARK, bevel=5, gloss=0.5)
    ic.part(_rect(9, 36, 91, 64, 6), PAD_DARK, bevel=5, gloss=0.5)
    for pts in ([(50, 14), (41, 26), (59, 26)], [(50, 86), (41, 74), (59, 74)],
                [(14, 50), (26, 41), (26, 59)], [(86, 50), (74, 41), (74, 59)]):
        ic.part(_poly(pts), "#f4f1ea", bevel=1.0, gloss=0.2)
    return ic


def _stick(text, size=96):
    ic = Icon(size)
    ic.part(_ellipse(50, 54, 44, 40), "#1d1a1f", bevel=3, gloss=0.2)
    ic.part(_ellipse(50, 50, 40, 38), "#2a2d35", bevel=6, gloss=0.4)
    ic.part(_ellipse(50, 47, 29, 28), PAD_DARK, bevel=9, gloss=0.6)
    ic.highlight(_ellipse(42, 34, 13, 6), 0.35, 1.5)
    _letter(ic, text, 50, 48, 38)
    return ic


def pad_lstick(size=96):
    return _stick("L", size)


def pad_rstick(size=96):
    return _stick("R", size)


def key_cap(size=96):
    """A blank light keycap; Godot draws the key name on top (nine-patch)."""
    ic = Icon(size)
    ic.part(_rect(4, 8, 96, 96, 18), "#8a8172", bevel=3, gloss=0.2)
    ic.part(_rect(4, 4, 96, 88, 18), "#f2ece0", bevel=6, gloss=0.35)
    ic.highlight(_rect(14, 10, 86, 18, 4), 0.25, 1.5)
    return ic


def _mouse(button_left, size=96):
    ic = Icon(size)
    ic.part(_ellipse(50, 52, 32, 44), "#f2ece0", bevel=10, gloss=0.4)
    left, right = (_poly([(18, 14), (49, 6), (49, 46), (18, 46)]), _poly([(51, 6), (82, 14), (82, 46), (51, 46)]))
    mask = ic.mask(_ellipse(50, 52, 32, 44)) * ic.mask(left if button_left else right)
    ic.add(mask, "#f0b22a", bevel=4, gloss=0.5)
    ic.part(_rect(48.6, 8, 51.4, 46, 1), "#8a8172", bevel=0.5, gloss=0.0, flat=True)
    ic.part(_rect(18, 45, 82, 48, 1), "#8a8172", bevel=0.5, gloss=0.0, flat=True)
    return ic


def mouse_left(size=96):
    return _mouse(True, size)


def mouse_right(size=96):
    return _mouse(False, size)


def tab_pad(size=96):
    """A gamepad (settings CONTROLS tab)."""
    ic = Icon(size)
    body = lambda d, i: (d.rounded_rectangle([i.p(10), i.p(26), i.p(90), i.p(66)], radius=i.p(18), fill=255),
                         d.ellipse([i.p(6), i.p(38), i.p(42), i.p(86)], fill=255),
                         d.ellipse([i.p(58), i.p(38), i.p(94), i.p(86)], fill=255))
    ic.part(body, "#5b6070", bevel=9, gloss=0.5)
    ic.part(_ellipse(30, 48, 9, 9), "#2a2d35", bevel=3, gloss=0.4)
    ic.part(_rect(62, 41, 66, 55, 1), "#f4f1ea", bevel=1, gloss=0.2)
    ic.part(_rect(57, 46, 71, 50, 1), "#f4f1ea", bevel=1, gloss=0.2)
    for (x, y, c) in ((79, 42, "#f5c021"), (86, 50, "#e8453c"), (72, 50, "#3d8ef0"), (79, 58, "#4cc04a")):
        ic.part(_ellipse(x, y, 4.2, 4.2), c, bevel=1.5, gloss=0.6)
    ic.highlight(_rect(22, 30, 78, 36, 3), 0.3, 1.5)
    return ic


GLYPHS = {
    "tab_pad": tab_pad,
    "pad_a": pad_a, "pad_b": pad_b, "pad_x": pad_x, "pad_y": pad_y,
    "pad_lb": pad_lb, "pad_rb": pad_rb, "pad_lt": pad_lt, "pad_rt": pad_rt,
    "pad_start": pad_start, "pad_back": pad_back, "pad_dpad": pad_dpad,
    "pad_lstick": pad_lstick, "pad_rstick": pad_rstick,
    "key_cap": key_cap, "mouse_left": mouse_left, "mouse_right": mouse_right,
}


def main():
    paths = []
    for name, fn in {**ICONS, **GLYPHS}.items():
        paths.append(fn().save(name))
        print("wrote", os.path.relpath(paths[-1], ROOT))
    if "--sheet" in sys.argv:
        i = sys.argv.index("--sheet")
        out = sys.argv[i + 1] if i + 1 < len(sys.argv) else "ui_art_sheet.png"
        ims = [Image.open(p) for p in paths]
        sheet = Image.new("RGBA", (sum(i.width + 16 for i in ims) + 16, 224), (70, 52, 40, 255))
        x = 16
        for im in ims:
            sheet.alpha_composite(im, (x, 16))
            x += im.width + 16
        sheet.save(out)
        print("sheet:", out)


if __name__ == "__main__":
    main()
