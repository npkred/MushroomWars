#!/usr/bin/env python3
"""v0.11 GEAR: the icons of every gear piece (also worn on the player as a small overlay)
and the plain "unknown item" icon of the bag screen.

    python3 tools/render_v11_gear.py                 # everything -> assets/sprites/gear/hd/
    python3 tools/render_v11_gear.py --preview=<dir> # also a contact sheet (sheet.png) there

128 x 128 px (2x art, shown at 0.5 or smaller), drawn flat with Pillow at 4x and scaled down:
thick ink outline, one highlight, one shade, like the UI icons. Deterministic.
HEAD pieces sit with their brim on the bottom third so the same image can be put on the cap.
The names are the gear ids without "gear_" (data/gear/gear_catalog.gd).
"""
import math
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sprites", "gear", "hd")
S = 4          # supersampling
N = 128        # icon size
INK = (28, 16, 12, 255)
LW = 5         # outline width in icon px


def shade(c, k):
    """k > 0 lightens, k < 0 darkens."""
    if k >= 0:
        return tuple(int(v + (255 - v) * k) for v in c[:3]) + (255,)
    return tuple(int(v * (1 + k)) for v in c[:3]) + (255,)


class Icon:
    def __init__(self):
        self.img = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def _p(self, pts):
        return [(x * S, y * S) for x, y in pts]

    def poly(self, pts, fill, outline=True):
        self.d.polygon(self._p(pts), fill=fill)
        if outline:
            p = self._p(pts)
            self.d.line(p + [p[0], p[1]], fill=INK, width=LW * S, joint="curve")

    def ell(self, cx, cy, rx, ry, fill, outline=True):
        box = [(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S]
        self.d.ellipse(box, fill=fill, outline=INK if outline else None, width=LW * S if outline else 0)

    def rect(self, x0, y0, x1, y1, fill, r=6, outline=True):
        self.d.rounded_rectangle([x0 * S, y0 * S, x1 * S, y1 * S], radius=r * S, fill=fill,
                                 outline=INK if outline else None, width=LW * S if outline else 0)

    def line(self, pts, fill=INK, w=LW):
        self.d.line(self._p(pts), fill=fill, width=int(w * S), joint="curve")
        for x, y in pts:
            r = w / 2
            self.d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=fill)

    def arc(self, cx, cy, rx, ry, a0, a1, fill=INK, w=LW):
        self.d.arc([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], a0, a1, fill=fill, width=int(w * S))

    def shine(self, cx, cy, rx, ry, a=110):
        """A soft white highlight, blended over what is there (only where something is)."""
        top = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
        ImageDraw.Draw(top).ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], fill=(255, 255, 255, a))
        top.putalpha(Image.composite(top.getchannel("A"), Image.new("L", self.img.size, 0), self.img.getchannel("A")))
        self.img.alpha_composite(top)
        self.d = ImageDraw.Draw(self.img)

    def done(self):
        return self.img.resize((N, N), Image.LANCZOS)


def arc_pts(cx, cy, rx, ry, a0, a1, n=18):
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def dome(i, cx, base, rx, ry, col):
    """A half-ellipse hat body standing on the line y = base."""
    i.poly(arc_pts(cx, base, rx, ry, 180, 360), col)
    i.shine(cx - rx * 0.38, base - ry * 0.62, rx * 0.26, ry * 0.16)


# --- head ---------------------------------------------------------------------------------

def straw_hat():
    i = Icon()
    straw = (236, 200, 96, 255)
    i.ell(64, 92, 54, 16, shade(straw, -0.12))
    dome(i, 64, 90, 32, 44, straw)
    i.poly(arc_pts(64, 90, 32, 10, 0, 180) + [(32, 78), (96, 78)][::-1], (200, 60, 50, 255))
    for k in range(-2, 3):
        i.line([(64 + k * 11, 52), (64 + k * 13, 72)], shade(straw, -0.25), 2)
    return i.done()


def acorn_helmet():
    i = Icon()
    nut = (150, 98, 52, 255)
    dome(i, 64, 96, 44, 58, nut)
    for k in range(5):
        i.arc(64, 96, 44 - k * 3, 58 - k * 11, 190, 350, shade(nut, -0.3), 2)
    i.rect(18, 88, 110, 104, shade(nut, -0.25), 7)
    i.rect(58, 26, 70, 44, shade(nut, -0.4), 4)
    return i.done()


def miner_lamp():
    i = Icon()
    tin = (232, 180, 60, 255)
    dome(i, 64, 98, 46, 56, tin)
    i.rect(14, 90, 114, 106, shade(tin, -0.2), 7)
    i.ell(64, 66, 19, 19, (120, 124, 130, 255))
    i.ell(64, 66, 12, 12, (255, 246, 170, 255), outline=False)
    i.shine(60, 62, 5, 4, 220)
    return i.done()


def feather_cap():
    i = Icon()
    felt = (70, 150, 84, 255)
    i.poly([(14, 98), (40, 54), (78, 40), (112, 92), (118, 102), (60, 108)], felt)
    i.shine(52, 62, 12, 6)
    i.poly([(14, 98), (60, 96), (118, 102), (60, 110)], shade(felt, -0.25))
    i.poly([(74, 60), (96, 12), (108, 22), (92, 66)], (238, 86, 70, 255))
    i.line([(80, 60), (100, 20)], shade((238, 86, 70), -0.35), 2)
    return i.done()


def war_bucket():
    i = Icon()
    steel = (150, 160, 176, 255)
    i.poly([(26, 104), (34, 30), (94, 30), (102, 104)], steel)
    i.ell(64, 30, 30, 9, shade(steel, 0.25))
    i.rect(36, 62, 92, 76, (40, 30, 30, 255), 4)
    i.line([(40, 44), (44, 98)], shade(steel, 0.45), 4)
    i.arc(64, 34, 40, 34, 200, 340, INK, 4)
    for x in (34, 94):
        i.ell(x, 92, 4, 4, shade(steel, -0.35))
    return i.done()


def spore_crown():
    i = Icon()
    gold = (250, 196, 54, 255)
    i.poly([(18, 102), (14, 42), (38, 70), (64, 26), (90, 70), (114, 42), (110, 102)], gold)
    i.rect(16, 88, 112, 106, shade(gold, -0.18), 6)
    i.shine(40, 80, 8, 4)
    for x, y, c in ((64, 26, (232, 64, 58)), (14, 42, (90, 190, 250)), (114, 42, (90, 190, 250))):
        i.ell(x, y + 2, 9, 9, c + (255,))
        i.shine(x - 2, y - 1, 3, 2, 200)
    for x in (40, 64, 88):
        i.ell(x, 97, 5, 5, (255, 250, 236, 255), outline=False)
    return i.done()


# --- body ---------------------------------------------------------------------------------

def torso(i, col, wide=40):
    """A sleeveless jacket outline."""
    pts = [(64 - wide, 34), (46, 22), (64, 34), (82, 22), (64 + wide, 34), (64 + wide - 6, 60),
           (64 + wide - 8, 108), (64 - wide + 8, 108), (64 - wide + 6, 60)]
    i.poly(pts, col)
    i.shine(64 - wide * 0.45, 50, wide * 0.2, 9)


def patched_vest():
    i = Icon()
    cloth = (168, 120, 76, 255)
    torso(i, cloth)
    i.line([(64, 36), (64, 106)], shade(cloth, -0.4), 3)
    i.rect(34, 68, 54, 88, (216, 92, 70, 255), 3)
    i.rect(74, 50, 90, 64, (88, 150, 200, 255), 3)
    for y in (48, 64, 80, 96):
        i.ell(64, y, 3, 3, (250, 236, 200, 255), outline=False)
    return i.done()


def leaf_cloak():
    i = Icon()
    leaf = (92, 172, 70, 255)
    i.poly([(64, 16), (104, 44), (112, 92), (64, 114), (16, 92), (24, 44)], leaf)
    i.shine(46, 46, 12, 8)
    i.line([(64, 22), (64, 108)], shade(leaf, -0.4), 3)
    for y in (46, 64, 82):
        i.line([(64, y + 10), (92, y)], shade(leaf, -0.4), 2)
        i.line([(64, y + 10), (36, y)], shade(leaf, -0.4), 2)
    i.ell(64, 22, 8, 8, (250, 196, 54, 255))
    return i.done()


def shell_armor():
    i = Icon()
    shell = (92, 70, 120, 255)
    torso(i, shell, 42)
    for y in (48, 68, 88):
        i.arc(64, y - 16, 38, 26, 20, 160, shade(shell, 0.45), 4)
    i.line([(64, 36), (64, 106)], shade(shell, -0.45), 3)
    return i.done()


def padded_coat():
    i = Icon()
    wool = (206, 90, 78, 255)
    torso(i, wool, 44)
    for y in (50, 66, 82, 96):
        i.line([(30, y), (98, y)], shade(wool, -0.28), 2)
    for x in (42, 53, 75, 86):
        i.line([(x, 40), (x, 104)], shade(wool, -0.28), 2)
    i.line([(64, 44), (64, 106)], shade(wool, -0.45), 3)
    i.poly([(46, 22), (64, 44), (82, 22), (64, 34)], (250, 240, 220, 255))
    return i.done()


def beetle_plate():
    i = Icon()
    plate = (64, 120, 150, 255)
    i.poly([(18, 30), (64, 20), (110, 30), (104, 84), (64, 114), (24, 84)], plate)
    i.shine(42, 42, 14, 8)
    i.line([(64, 22), (64, 112)], shade(plate, -0.45), 4)
    i.poly([(18, 30), (40, 26), (30, 50)], shade(plate, 0.35))
    i.poly([(110, 30), (88, 26), (98, 50)], shade(plate, 0.35))
    for x, y in ((44, 66), (84, 66), (52, 88), (76, 88)):
        i.ell(x, y, 5, 5, (250, 210, 90, 255))
    return i.done()


def bramble_mail():
    i = Icon()
    vine = (58, 110, 60, 255)
    for a in range(0, 360, 30):
        x, y = 64 + 46 * math.cos(math.radians(a)), 66 + 46 * math.sin(math.radians(a))
        x2, y2 = 64 + 60 * math.cos(math.radians(a + 8)), 66 + 60 * math.sin(math.radians(a + 8))
        i.poly([(x - 6, y), (x2, y2), (x + 6, y + 3)], (226, 214, 170, 255))
    torso(i, vine, 40)
    for y in (52, 74, 96):
        i.arc(64, y, 34, 10, 0, 180, shade(vine, -0.45), 3)
    for x, y in ((44, 60), (80, 52), (58, 86), (86, 90)):
        i.ell(x, y, 6, 6, (226, 60, 90, 255))
    return i.done()


# --- hand ---------------------------------------------------------------------------------

def wood_shield():
    i = Icon()
    wood = (176, 122, 70, 255)
    i.ell(64, 64, 50, 50, wood)
    for x in (40, 64, 88):
        i.line([(x, 20 + abs(x - 64) * 0.5), (x, 108 - abs(x - 64) * 0.5)], shade(wood, -0.3), 2)
    i.arc(64, 64, 42, 42, 0, 360, (128, 134, 144, 255), 6)
    i.ell(64, 64, 13, 13, (150, 156, 166, 255))
    i.shine(60, 60, 5, 4, 180)
    return i.done()


def garden_gloves():
    i = Icon()
    glove = (96, 180, 84, 255)
    for dx in (0, 1):
        ox = 14 + dx * 46
        i.rect(ox + 6, 66, ox + 46, 114, (236, 200, 96, 255), 6)
        i.poly([(ox, 78), (ox + 2, 34), (ox + 14, 30), (ox + 16, 18), (ox + 28, 18), (ox + 30, 26),
                (ox + 42, 24), (ox + 52, 40), (ox + 50, 78)], glove)
        i.shine(ox + 16, 46, 7, 9)
    return i.done()


def ore_blade():
    i = Icon()
    ore = (156, 174, 196, 255)
    i.poly([(92, 12), (108, 20), (56, 92), (40, 80)], ore)
    i.line([(92, 20), (52, 82)], shade(ore, 0.55), 4)
    i.poly([(28, 76), (36, 66), (70, 96), (62, 106)], (110, 80, 50, 255))
    i.line([(44, 90), (24, 112)], INK, 14)
    i.line([(44, 90), (24, 112)], (150, 96, 56, 255), 7)
    return i.done()


def quick_grip():
    i = Icon()
    tape = (236, 132, 60, 255)
    i.line([(34, 104), (94, 24)], INK, 30)
    i.line([(34, 104), (94, 24)], (120, 88, 60, 255), 21)
    for t in (0.15, 0.4, 0.65, 0.9):
        x, y = 34 + 60 * t, 104 - 80 * t
        i.line([(x - 10, y - 7), (x + 10, y + 7)], tape, 8)
    i.poly([(94, 54), (116, 40), (104, 62), (120, 66), (92, 82), (100, 64)], (255, 226, 90, 255))
    return i.done()


def bandolier():
    i = Icon()
    hide = (124, 84, 54, 255)
    i.poly([(14, 34), (34, 16), (114, 94), (94, 112)], hide)
    for t in (0.14, 0.34, 0.54, 0.74):
        x, y = 24 + 80 * t, 25 + 78 * t
        i.poly([(x + 10, y - 16), (x + 22, y - 6), (x + 6, y + 14), (x - 6, y + 4)], (236, 190, 70, 255))
        i.ell(x + 16, y - 11, 6, 6, (206, 96, 60, 255))
    return i.done()


def moonfang():
    i = Icon()
    bone = (238, 240, 255, 255)
    i.ell(64, 62, 54, 54, (64, 54, 130, 255))
    i.poly(arc_pts(52, 64, 50, 50, -70, 70) + arc_pts(30, 64, 44, 40, 62, -62), bone)
    i.line([(88, 36), (98, 62), (88, 92)], (170, 190, 255, 255), 3)
    i.rect(30, 96, 62, 112, (110, 80, 160, 255), 5)
    i.ell(22, 22, 5, 5, (255, 250, 200, 255), outline=False)
    i.ell(106, 104, 4, 4, (255, 250, 200, 255), outline=False)
    return i.done()


# --- charm --------------------------------------------------------------------------------

def cord(i, col=(120, 80, 50, 255)):
    i.arc(64, 30, 30, 26, 180, 360, INK, 7)
    i.arc(64, 30, 30, 26, 180, 360, col, 3)


def lucky_pebble():
    i = Icon()
    cord(i)
    i.ell(64, 76, 38, 32, (150, 156, 150, 255))
    i.shine(50, 62, 12, 6)
    i.ell(64, 60, 9, 9, (40, 30, 30, 255))
    return i.done()


def bee_pin():
    i = Icon()
    i.ell(44, 44, 20, 14, (220, 240, 255, 255))
    i.ell(84, 44, 20, 14, (220, 240, 255, 255))
    i.ell(64, 70, 36, 28, (250, 200, 50, 255))
    for x in (50, 66, 82):
        i.line([(x, 46), (x, 94)], INK, 8)
    i.shine(46, 58, 6, 4, 150)
    i.line([(28, 104), (100, 104)], (170, 176, 186, 255), 4)
    return i.done()


def coin_magnet():
    i = Icon()
    red = (224, 64, 56, 255)
    i.poly(arc_pts(64, 56, 42, 42, 180, 360) + [(106, 104), (82, 104), (82, 56)] +
           arc_pts(64, 56, 18, 18, 360, 180) + [(46, 104), (22, 104)], red)
    i.rect(20, 88, 48, 108, (220, 224, 232, 255), 3)
    i.rect(80, 88, 108, 108, (220, 224, 232, 255), 3)
    i.shine(40, 34, 9, 5)
    i.ell(64, 96, 10, 10, (255, 206, 60, 255))
    return i.done()


def scholar_monocle():
    i = Icon()
    i.line([(88, 78), (110, 112)], (250, 196, 54, 255), 3)
    i.ell(58, 54, 40, 40, (250, 196, 54, 255))
    i.ell(58, 54, 29, 29, (170, 226, 250, 255))
    i.shine(48, 44, 9, 6, 200)
    return i.done()


def crystal_charm():
    i = Icon()
    cord(i, (90, 90, 120, 255))
    gem = (110, 220, 240, 255)
    i.poly([(64, 34), (92, 62), (64, 116), (36, 62)], gem)
    i.poly([(64, 34), (92, 62), (64, 70)], shade(gem, 0.45), outline=False)
    i.poly([(36, 62), (64, 70), (64, 116)], shade(gem, -0.22), outline=False)
    i.line([(36, 62), (64, 70), (92, 62)], INK, 2)
    i.line([(64, 70), (64, 114)], INK, 2)
    i.ell(100, 40, 4, 4, (255, 255, 255, 255), outline=False)
    return i.done()


def lucky_clover():
    i = Icon()
    green = (70, 190, 84, 255)
    i.line([(64, 68), (78, 116)], INK, 9)
    i.line([(64, 68), (78, 116)], shade(green, -0.3), 4)
    for a in (45, 135, 225, 315):
        x, y = 64 + 25 * math.cos(math.radians(a)), 58 + 25 * math.sin(math.radians(a))
        i.ell(x, y, 22, 22, green)
    for a in (45, 135, 225, 315):
        x, y = 64 + 22 * math.cos(math.radians(a)), 58 + 22 * math.sin(math.radians(a))
        i.shine(x - 4, y - 6, 7, 4, 120)
    i.ell(64, 58, 8, 8, (255, 220, 80, 255))
    return i.done()


def unknown_item():
    """A plain sack: any bag item without an icon of its own."""
    i = Icon()
    sack = (196, 160, 110, 255)
    i.poly([(46, 30), (82, 30), (76, 46), (104, 84), (96, 112), (32, 112), (24, 84), (52, 46)], sack)
    i.line([(48, 46), (80, 46)], (120, 80, 50, 255), 6)
    i.shine(46, 72, 8, 12)
    return i.done()


PIECES = [straw_hat, acorn_helmet, miner_lamp, feather_cap, war_bucket, spore_crown,
          patched_vest, leaf_cloak, shell_armor, padded_coat, beetle_plate, bramble_mail,
          wood_shield, garden_gloves, ore_blade, quick_grip, bandolier, moonfang,
          lucky_pebble, bee_pin, coin_magnet, scholar_monocle, crystal_charm, lucky_clover,
          unknown_item]


def main():
    os.makedirs(OUT, exist_ok=True)
    preview = ""
    for a in sys.argv[1:]:
        if a.startswith("--preview="):
            preview = a.split("=", 1)[1]
    sheet = Image.new("RGBA", (N * 6 + 70, N * 5 + 60), (60, 46, 40, 255))
    for k, fn in enumerate(PIECES):
        img = fn()
        img.save(os.path.join(OUT, fn.__name__ + ".png"))
        sheet.alpha_composite(img, (10 + (k % 6) * (N + 10), 10 + (k // 6) * (N + 10)))
    if preview:
        os.makedirs(preview, exist_ok=True)
        sheet.save(os.path.join(preview, "sheet.png"))
    print("rendered %d gear icons -> %s" % (len(PIECES), OUT))


if __name__ == "__main__":
    main()
