#!/usr/bin/env python3
"""Pre-rendered art for the v0.10 TOWN stream (the town behind the sign).

Same look as tools/render_buildings.py, whose ray marcher, light rig, materials and
shape helpers this tool imports: every sprite is ray-marched from signed distance
fields (2x world size, shown at scale 0.5, bottom-centre anchor, one sun from the
upper left). Deterministic (fixed seeds).

Sprites (assets/sprites/town/hd/):
  town_sign(.png, _shadow, _glow)      the town gate at the east edge of the overworld (the
                                       TownSign node: 20_buildings checks for /hd/town_sign.png)
  market_board, quest_board            the two notice boards in the street
  tinker_stall                         the tinkerer's cart
  fortune_tent (+ _glow)               the fortune teller's tent with her crystal ball
  home_sign                            the way back out ("HOME" arrow)
  house_amber / house_green / house_teal   town houses (only used inside the backdrop)
  town_street.png                      the whole street: sky, hills, far roofs, the three
                                       houses, hedges and the cobbled ground (2560 x 1080,
                                       a 1280 x 540 room)
  each sprite also gets "<name>_shadow.png" (centred on the node origin, GroundShadow).

Run from the repo root:
    python3 tools/render_v10_town.py              # everything (~2 min)
    python3 tools/render_v10_town.py gate board   # only names containing these
    python3 tools/render_v10_town.py street       # only recomposite the backdrop
    python3 tools/render_v10_town.py --preview    # also writes a contact sheet
                                                  # (PREVIEW_OUT=<png> to choose where)
RENDER_WORKERS=<n> sets the number of processes (default 3).
"""
from __future__ import annotations

import math
import os
import sys
import time

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage as ndi

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_buildings as rb  # noqa: E402
from render_buildings import (  # noqa: E402
    F32, Prim, U, Sub, Bound, Cam, Mat, CapMat, BoardMat, StoneMat, MetalMat, GlassMat, NoiseMat,
    EmissiveMat, LeafMat, col, mix, smoothstep, fbm, vnoise, voronoi, sd_box, sd_sphere, sd_cyl, sd_cone,
    sd_capsule, sd_torus, sd_ellipsoid, smax, extrude, arch2d, cap_sdf, rot_x, rot_y, rot_z,
    bsphere, bbox, text_mask, sample2d, render, new_scene, HOUSE_TILT)

ROOT = rb.ROOT
OUT = os.path.join(ROOT, "assets/sprites/town/hd")
TERRAIN = os.path.join(ROOT, "assets/sprites/terrain")
PROPS = os.path.join(ROOT, "assets/sprites/environment/hd/props")
FONT_PATH = rb.FONT_PATH

## Node origin = this many 2x px below the world origin (the middle of the footprint).
BASE_OFF = 14

## The street room (world px; the backdrop is drawn at 2x). Keep in sync with
## scenes/town/town_area.gd (ROOM_SIZE, HOUSE_XS, HOUSE_BASE_Y).
ROOM_W, ROOM_H = 1280, 540
HOUSE_BASE_Y = 268
HOUSES = (("house_amber", 196), ("house_green", 664), ("house_teal", 1126))


# =============================================================================
# Materials
# =============================================================================

class ImageMat(Mat):
    """A painted picture (h, w, 3 float array) on the local x/y plane of a flat shape.
    lit < 1 mixes in the unlit picture (a view through an opening shines by itself)."""
    bump = 0.35

    def __init__(self, img, rect, spec=0.1, shin=14.0, lit=1.0, seed=7):
        super().__init__(spec=spec, shin=shin)
        self.img = np.asarray(img, F32)
        self.rect = rect
        self.lit = lit
        self.seed = seed

    def _rgb(self, lx, ly):
        x0, y0, x1, y1 = self.rect
        u = (lx - x0) / (x1 - x0)
        v = (y1 - ly) / (y1 - y0)
        u = np.clip(u, 0.001, 0.999)
        v = np.clip(v, 0.001, 0.999)
        return np.stack([sample2d(self.img[..., i], u, v) for i in range(3)], -1)

    def height(self, lx, ly, lz, prim):
        return fbm(lx * 0.25, ly * 0.25, lz * 0.25, 2, self.seed) * 0.5

    def surface(self, c):
        rgb = self._rgb(c.lx, c.ly)
        out = dict(alb=rgb * F32(self.lit), spec=np.full(c.n, self.spec, F32), shin=np.full(c.n, self.shin, F32))
        if self.lit < 1.0:
            out["unlit"] = rgb * F32(1.0 - self.lit)
        return out


class StarClothMat(Mat):
    """Tent cloth: deep colour with scattered gold stars and soft folds."""
    bump = 0.8

    def __init__(self, a, b, star="#f6cf5a", seed=5, freq=0.045, fold=14.0):
        super().__init__(spec=0.08, shin=12.0)
        self.a, self.b, self.star = col(a), col(b), col(star)
        self.seed = seed
        self.f = freq
        self.fold = fold

    def _fold(self, lx, lz):
        ang = np.arctan2(lx, lz)
        return np.sin(ang * self.fold)

    def height(self, lx, ly, lz, prim):
        return self._fold(lx, lz) * 1.6

    def surface(self, c):
        t = fbm(c.lx * 0.03, c.ly * 0.03, c.lz * 0.03, 3, self.seed)
        fold = self._fold(c.lx, c.lz)
        alb = mix(self.a, self.b, smoothstep(0.3, 0.7, t)) * (0.9 + 0.1 * fold)[:, None]
        f1, _, cid, _ = voronoi(c.lx * self.f, c.ly * self.f, c.lz * self.f, self.seed + 3)
        star = smoothstep(0.17, 0.11, f1) * (cid > 0.45)
        alb = mix(alb, self.star, star)
        return dict(alb=alb, spec=np.full(c.n, self.spec, F32) + 0.4 * star, shin=np.full(c.n, 18.0, F32))


def font(size):
    return ImageFont.truetype(FONT_PATH, size)


def to_f(img):
    return np.asarray(img.convert("RGB"), F32) / 255.0


# =============================================================================
# Painted pictures (posters, the view through the gate)
# =============================================================================

def paint_gate_view(w=368, h=420):
    """What you see through the gate: a sunny lane running up to little town roofs."""
    ss = 2
    im = Image.new("RGB", (w * ss, h * ss), (150, 200, 240))
    d = ImageDraw.Draw(im)
    W, H = im.size
    for y in range(H):
        t = y / H
        sky = (int(120 + 90 * t), int(182 + 50 * t), int(238 + 6 * t))
        d.line((0, y, W, y), fill=sky)
    # far hills
    hz = 0.60
    d.ellipse((-W * 0.3, H * (hz - 0.20), W * 0.7, H * (hz + 0.30)), fill=(126, 178, 120))
    d.ellipse((W * 0.35, H * (hz - 0.16), W * 1.4, H * (hz + 0.34)), fill=(108, 164, 104))
    # meadow (lighter toward the horizon)
    for y in range(int(H * hz), H):
        t = (y - H * hz) / (H * (1 - hz))
        d.line((0, y, W, y), fill=(int(128 - 34 * t), int(186 - 30 * t), int(92 - 34 * t)))
    # the lane (widens toward the viewer)
    d.polygon([(W * 0.46, H * hz), (W * 0.56, H * hz), (W * 0.94, H), (W * 0.06, H)], fill=(212, 196, 158))
    for i in range(7):
        y = H * (hz + 0.035 + 0.055 * i)
        half = W * (0.055 + 0.058 * i)
        d.line((W * 0.5 - half, y, W * 0.5 + half, y), fill=(182, 166, 132), width=3 * ss)
    # little mushroom houses on the horizon
    for cx, cap, s in ((0.20, (226, 165, 30), 1.0), (0.51, (206, 60, 50), 1.2), (0.80, (40, 150, 140), 0.95)):
        x = W * cx
        base = H * (hz + 0.012)
        sw, sh_ = W * 0.05 * s, H * 0.062 * s
        d.rectangle((x - sw, base - sh_, x + sw, base), fill=(232, 214, 176))
        d.rectangle((x - sw * 0.3, base - sh_ * 0.6, x + sw * 0.3, base), fill=(110, 72, 44))
        d.pieslice((x - sw * 2.3, base - sh_ * 2.5, x + sw * 2.3, base - sh_ * 0.1), 180, 360, fill=cap)
        for k in (-1.1, 0.0, 1.0):
            r = 4.5 * ss
            cy = base - sh_ * 1.75 + abs(k) * 7 * ss
            d.ellipse((x + sw * k - r, cy - r, x + sw * k + r, cy + r), fill=(246, 236, 208))
    im = im.filter(ImageFilter.GaussianBlur(1.6 * ss)).resize((w, h), Image.LANCZOS)
    return to_f(im)


def _paper(d, box, tilt_px=0, fill=(240, 230, 200)):
    x0, y0, x1, y1 = box
    d.polygon([(x0, y0 + tilt_px), (x1, y0 - tilt_px), (x1, y1 - tilt_px), (x0, y1 + tilt_px)], fill=fill, outline=(120, 96, 60))


def paint_market(w=312, h=224):
    """The market board: MARKET, a price chart going up, a flower and coins."""
    ss = 2
    W, H = w * ss, h * ss
    im = Image.new("RGB", (W, H), (58, 92, 64))
    d = ImageDraw.Draw(im)
    for i in range(0, W, 26 * ss):
        d.line((i, 0, i, H), fill=(52, 84, 58), width=2 * ss)
    d.rectangle((0, 0, W, 58 * ss), fill=(196, 62, 40))
    f = font(44 * ss)
    tw = d.textlength("MARKET", font=f)
    d.text(((W - tw) / 2, 4 * ss), "MARKET", font=f, fill=(250, 238, 200))
    # chart paper
    _paper(d, (14 * ss, 70 * ss, 200 * ss, 212 * ss), 2 * ss)
    pts = [(28, 190), (58, 170), (84, 180), (112, 140), (140, 150), (182, 96)]
    d.line([(x * ss, y * ss) for x, y in pts], fill=(200, 48, 40), width=7 * ss, joint="curve")
    for x, y in pts:
        d.ellipse(((x - 6) * ss, (y - 6) * ss, (x + 6) * ss, (y + 6) * ss), fill=(150, 30, 26))
    d.line((28 * ss, 200 * ss, 190 * ss, 200 * ss), fill=(90, 70, 50), width=3 * ss)
    d.line((28 * ss, 86 * ss, 28 * ss, 200 * ss), fill=(90, 70, 50), width=3 * ss)
    # flower + coin note
    _paper(d, (214 * ss, 74 * ss, 298 * ss, 208 * ss), -2 * ss, fill=(246, 238, 214))
    cx, cy = 256 * ss, 112 * ss
    for i in range(6):
        a = i * math.pi / 3
        px, py = cx + math.cos(a) * 17 * ss, cy + math.sin(a) * 17 * ss
        d.ellipse((px - 12 * ss, py - 12 * ss, px + 12 * ss, py + 12 * ss), fill=(226, 50, 44))
    d.ellipse((cx - 10 * ss, cy - 10 * ss, cx + 10 * ss, cy + 10 * ss), fill=(250, 206, 60))
    for i, yy in enumerate((158, 176, 194)):
        d.ellipse((232 * ss, (yy - 9) * ss, 280 * ss, (yy + 9) * ss), fill=(240, 190, 50), outline=(150, 104, 20), width=2 * ss)
    im = im.filter(ImageFilter.GaussianBlur(0.6 * ss)).resize((w, h), Image.LANCZOS)
    return to_f(im)


def paint_quests(w=312, h=224):
    """The quest board: QUESTS and pinned notes."""
    ss = 2
    W, H = w * ss, h * ss
    im = Image.new("RGB", (W, H), (150, 108, 66))
    d = ImageDraw.Draw(im)
    rng = np.random.default_rng(77)
    for _ in range(900):
        x, y = rng.integers(0, W), rng.integers(0, H)
        r = rng.integers(2, 5) * ss
        c = int(rng.integers(-14, 14))
        d.ellipse((x - r, y - r, x + r, y + r), fill=(150 + c, 108 + c, 66 + c))
    d.rectangle((0, 0, W, 58 * ss), fill=(64, 78, 150))
    f = font(44 * ss)
    tw = d.textlength("QUESTS", font=f)
    d.text(((W - tw) / 2, 4 * ss), "QUESTS", font=f, fill=(250, 238, 200))
    notes = (((16, 72, 104, 206), 3, (244, 234, 204), (200, 40, 40)),
             ((114, 68, 204, 150), -3, (250, 240, 190), (40, 90, 200)),
             ((214, 78, 298, 210), 2, (238, 232, 214), (40, 150, 70)),
             ((120, 158, 200, 214), 2, (246, 226, 196), (220, 160, 30)))
    for i, (box, tilt, fill, pin) in enumerate(notes):
        b = tuple(v * ss for v in box)
        _paper(d, b, tilt * ss, fill)
        x0, y0, x1, y1 = b
        for k in range(int((y1 - y0) / (20 * ss)) - 1):
            yy = y0 + (26 + 20 * k) * ss
            d.line((x0 + 10 * ss, yy, x1 - (10 + 12 * ((k + i) % 3)) * ss, yy), fill=(120, 104, 84), width=3 * ss)
        cx = (x0 + x1) / 2
        d.ellipse((cx - 7 * ss, y0 + 2 * ss, cx + 7 * ss, y0 + 16 * ss), fill=pin, outline=(40, 24, 16), width=ss)
    fb = font(60 * ss)
    d.text((240 * ss, 128 * ss), "!", font=fb, fill=(200, 40, 40))
    im = im.filter(ImageFilter.GaussianBlur(0.6 * ss)).resize((w, h), Image.LANCZOS)
    return to_f(im)


# =============================================================================
# The gate (overworld, east edge)
# =============================================================================

def _lantern(pos, M, iron, glow="#ffc070"):
    bracket = Prim(lambda x, y, z: np.minimum(sd_box(x, y + 2, z - 9, 2.0, 2.0, 11.0), sd_box(x, y - 2, z - 1, 5.0, 8.0, 2.0)),
                   iron, pos=pos, M=M)
    frame = Prim(lambda x, y, z: smax(sd_box(x, y + 14, z - 20, 8.0, 10.0, 8.0, 1.0),
                                      -np.minimum(sd_box(x, y + 14, z - 20, 6.0, 8.0, 10.0), sd_box(x, y + 14, z - 20, 10.0, 8.0, 6.0)), 0.5),
                 iron, pos=pos, M=M)
    roof = Prim(lambda x, y, z: sd_cone(x, y + 1, z - 20, 4.0, 11.0, 2.0), iron, pos=pos, M=M)
    glass = Prim(lambda x, y, z: sd_box(x, y + 14, z - 20, 6.5, 8.0, 6.5), GlassMat(glow=glow, tint="#5a4630", glow_amt=1.5), pos=pos, M=M)
    return Bound(U(bracket, frame, roof, glass), bsphere(pos[0], pos[1] - 10, pos[2] + 15, 44))


def build_gate():
    new_scene()
    seed = 1010
    stone = StoneMat(freq=0.07, seed=seed, moss=0.5, colors=("#a29a8c", "#8f897e", "#b3aa99", "#7d776d"))
    beam = BoardMat(colors=("#8a5a33", "#7b4f2c", "#96643a"), width=12.0, axis=0, seed=seed + 1)
    cap_mat = CapMat("#e0a01c", "#f4c84a", "#a8680e", "#f6ecd0", seed=seed + 2, spot_freq=0.03, spot_size=0.33,
                     spot_keep=0.2, height_span=84.0)
    iron = MetalMat(color="#2d2a2a", seed=seed + 4)
    px_ = 112.0
    parts = []
    for sx in (-1.0, 1.0):
        parts.append(Prim(lambda x, y, z: sd_box(x, y - 96, z, 22.0, 96.0, 19.0, 4.0), stone, pos=(sx * px_, 0, 0)))
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 28.0, 6.0, 25.0, 2.5), stone, pos=(sx * px_, 8.0, 0)))
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 27.0, 5.0, 24.0, 2.0), stone, pos=(sx * px_, 190.0, 0)))
        lpos = (sx * px_, 150.0, 20.0)
        parts.append(_lantern(lpos, None, iron))
    lintel = Prim(lambda x, y, z: sd_box(x, y, z, 150.0, 11.0, 13.0, 3.0), beam, pos=(0, 206.0, 0))
    ends = Prim(lambda x, y, z: np.minimum(sd_box(x - 150, y, z, 4.0, 15.0, 16.0, 2.0), sd_box(x + 150, y, z, 4.0, 15.0, 16.0, 2.0)),
                beam, pos=(0, 206.0, 0))
    cap = Prim(cap_sdf(178.0, 76.0, 30.0, 12.0, rz=54.0, round_=6.0), cap_mat, pos=(0, 230.0, -4.0))
    # the view through the gate (a painted lane): self-lit so it reads as "somewhere else"
    view = Prim(lambda x, y, z: sd_box(x, y - 100, z, 92.0, 100.0, 1.5), ImageMat(paint_gate_view(), (-92.0, 0.0, 92.0, 200.0), lit=0.3),
                pos=(0, 0, -8.0))
    # TOWN board on two chains
    tm = text_mask("TOWN", size=150, pad=12)
    sign_mat = BoardMat(colors=("#f0dfb5", "#e8d4a6", "#f4e6c4"), width=17.0, axis=0, seed=seed + 8, grain=0.5,
                        text_mask=tm, text_col="#a31616", text_rect=(-62.0, -19.0, 62.0, 19.0))
    sy0 = 158.0
    sz0 = 27.0
    sign = Prim(lambda x, y, z: sd_box(x, y, z, 72.0, 25.0, 3.5, 2.0), sign_mat, pos=(0, sy0, sz0))
    sign_frame = Prim(lambda x, y, z: smax(sd_box(x, y, z, 76.0, 29.0, 4.5, 2.5), -sd_box(x, y, z, 71.0, 24.0, 8.0), 1.0),
                      beam, pos=(0, sy0, sz0))
    chains = Prim(lambda x, y, z: np.minimum(sd_capsule(x, y, z, (-58, 27, 0), (-58, 42, -14), 2.0),
                                             sd_capsule(x, y, z, (58, 27, 0), (58, 42, -14), 2.0)), iron, pos=(0, sy0, sz0))
    # flower tubs at the pillar feet
    tubs = []
    tub_mat = BoardMat(colors=("#9b6a3a", "#8a5c30"), width=7.0, axis=1, seed=seed + 12)
    for i, (sx, fcol) in enumerate(((-1.0, ("#e8322a", "#ff6a3a")), (1.0, ("#f2c230", "#ffe066")))):
        tx, tz = sx * (px_ + 4.0), 34.0
        tub = Prim(lambda x, y, z: sd_cyl(x, y - 11, z, 15.0, 11.0, 2.0), tub_mat, pos=(tx, 0, tz))
        rng = np.random.default_rng(seed + 30 + i)
        heads = [(rng.uniform(-10, 10), rng.uniform(26, 34), rng.uniform(-8, 8)) for _ in range(7)]
        fl = Prim(lambda x, y, z, heads=heads: np.min(np.stack([sd_sphere(x - a, y - b, z - c, 5.5) for a, b, c in heads]), axis=0),
                  NoiseMat(fcol[0], fcol[1], freq=0.4, spec=0.3, shin=20.0), pos=(tx, 0, tz))
        lv = Prim(lambda x, y, z: sd_ellipsoid(x, y - 23, z, 15.0, 6.0, 13.0), LeafMat(freq=0.4, seed=seed + 20 + i), pos=(tx, 0, tz))
        tubs.append(Bound(U(tub, fl, lv), bsphere(tx, 18, tz, 40)))
    return U(*parts, lintel, ends, cap, view, sign, sign_frame, chains, *tubs)


def render_gate():
    W, H = 400, 400
    cam = Cam(W, H, (W / 2, H - BASE_OFF - 10), tilt=HOUSE_TILT)
    res = render(build_gate(), cam, bounds=(-200, 200, -5, 330, -80, 80), shadow_pad=(330, 170),
                 shadow_center=(0.0, BASE_OFF + 10))
    return res, cam


# =============================================================================
# Notice boards (market, quests)
# =============================================================================

def build_board(kind):
    new_scene()
    seed = 1100 if kind == "market" else 1150
    post = BoardMat(colors=("#7a5232", "#6b4628"), width=7.0, axis=1, seed=seed, grain=1.2)
    frame_mat = BoardMat(colors=("#8a5a33", "#7b4f2c"), width=9.0, axis=0, seed=seed + 1)
    roof_cols = ("#b5482e", "#a53e28", "#c2573a") if kind == "market" else ("#3f5aa8", "#36509a", "#4b68b8")
    roof_mat = BoardMat(colors=roof_cols, width=16.0, axis=1, seed=seed + 2, grain=0.6)
    picture = paint_market() if kind == "market" else paint_quests()
    posts = [Prim(lambda x, y, z: sd_box(x, y - 92, z, 7.0, 92.0, 6.5, 2.0), post, pos=(sx * 84.0, 0, 0)) for sx in (-1.0, 1.0)]
    cy = 104.0
    panel = Prim(lambda x, y, z: sd_box(x, y, z, 78.0, 56.0, 3.0, 1.5), ImageMat(picture, (-78.0, -56.0, 78.0, 56.0), seed=seed + 3),
                 pos=(0, cy, 6.0))
    frame = Prim(lambda x, y, z: smax(sd_box(x, y, z, 84.0, 62.0, 5.0, 2.5), -sd_box(x, y, z, 77.0, 55.0, 9.0), 1.0),
                 frame_mat, pos=(0, cy, 6.0))
    back = Prim(lambda x, y, z: sd_box(x, y, z, 80.0, 58.0, 2.0), frame_mat, pos=(0, cy, 1.0))
    # a little plank roof leaning toward the viewer
    roof = Prim(lambda x, y, z: sd_box(x, y, z, 104.0, 4.0, 26.0, 2.0), roof_mat, pos=(0, 186.0, 6.0), M=rot_x(0.42))
    ridge = Prim(lambda x, y, z: sd_box(x, y, z, 106.0, 4.5, 4.5, 2.0), frame_mat, pos=(0, 197.0, -17.0))
    # grass tufts + a stone at the feet
    stone = Prim(lambda x, y, z: sd_ellipsoid(x, y - 5, z, 15.0, 9.0, 10.0), StoneMat(freq=0.1, seed=seed + 5, moss=0.7), pos=(-92.0, 0, 14.0))
    return U(*posts, back, panel, frame, roof, ridge, stone)


def render_board(kind):
    W, H = 280, 270
    cam = Cam(W, H, (W / 2, H - BASE_OFF), tilt=HOUSE_TILT)
    res = render(build_board(kind), cam, bounds=(-130, 130, -5, 240, -50, 50), shadow_pad=(240, 120),
                 shadow_center=(0.0, BASE_OFF))
    return res, cam


# =============================================================================
# The tinkerer's cart
# =============================================================================

def _gear(r, teeth, thick):
    def f(x, y, z):
        ang = np.arctan2(y, x)
        rr = np.sqrt(x * x + y * y)
        tooth = smoothstep(-0.25, 0.25, np.sin(ang * teeth)) * 4.5
        d2 = np.maximum(rr - (r + tooth), -(rr - r * 0.34))
        return extrude(d2 * 0.8, z, thick, 0.6)
    return f


def build_tinker():
    new_scene()
    seed = 1200
    wood = BoardMat(colors=("#a8713c", "#9a6634", "#b47c44"), width=14.0, axis=1, seed=seed)
    top_wood = BoardMat(colors=("#c08a50", "#b47c44"), width=12.0, axis=0, seed=seed + 1)
    post_mat = BoardMat(colors=("#6f4a2c", "#614024"), width=6.0, axis=1, seed=seed + 2)
    cloth = NoiseMat("#1f8f8a", "#2aa39c", freq=0.05, bump=0.5, bump_freq=0.3, stripes=(18.0, ("#1c8882", "#f3e8d2")))
    brass = MetalMat(color="#c79a3a", rust="#5d6b3a", rust_amt=0.2, spec=1.0, shin=50.0, seed=seed + 5)
    iron = MetalMat(color="#3a3c42", rust="#6b3a1f", rust_amt=0.3, seed=seed + 6)
    steel = MetalMat(color="#9aa0a8", rust="#6b4a2f", rust_amt=0.15, spec=1.0, shin=60.0, seed=seed + 7)
    counter = Prim(lambda x, y, z: sd_box(x, y - 40, z, 112.0, 30.0, 24.0, 2.0), wood)
    top = Prim(lambda x, y, z: sd_box(x, y - 74, z, 120.0, 4.5, 30.0, 2.0), top_wood)
    # cart wheels (it rolled here) + a shaft
    wheel_mat = BoardMat(colors=("#5d3d22", "#52351d"), width=6.0, axis=0, seed=seed + 8)

    def wheel(x, y, z):
        rr = np.sqrt(x * x + y * y)
        rim = np.abs(rr - 25.0) - 4.5
        ang = np.arctan2(y, x)
        spoke = np.abs(np.sin(ang * 4.0)) * rr - 2.6
        d2 = np.minimum(rim, np.maximum(spoke, rr - 25.0))
        d2 = np.minimum(d2, rr - 6.5)
        return extrude(d2 * 0.8, z, 3.5, 0.8)
    wheels = [Prim(wheel, wheel_mat, pos=(sx * 84.0, 27.0, 27.5)) for sx in (-1.0, 1.0)]
    posts = []
    for px in (-106.0, 106.0):
        for pz in (-20.0, 22.0):
            hgt = 186.0 if pz < 0 else 164.0
            posts.append(Prim(lambda x, y, z, hgt=hgt: sd_capsule(x, y, z, (0, 0, 0), (0, hgt, 0), 4.0), post_mat, pos=(px, 0, pz)))

    def awning(x, y, z):
        t = (z + 34.0) / 84.0
        yy = 190.0 - 24.0 * t
        d = np.abs(y - yy) - 2.4
        d = np.maximum(d, np.maximum(np.abs(x) - 132.0, np.maximum(-34.0 - z, z - 50.0)))
        return d * 0.95
    aw = Prim(awning, cloth)

    def valance(x, y, z):
        sc = np.abs(((x + 132.0) % 22.0) - 11.0)
        bottom = 152.0 - (11.0 - sc) * 0.9
        d2 = np.maximum(np.maximum(y - 167.0, bottom - y), np.abs(x) - 132.0)
        return extrude(d2, z - 50.0, 1.6, 0.5)
    val = Prim(valance, cloth)
    # on the counter: a big brass gear, a toolbox, a potion, a hammer, a small gear
    gear = Prim(_gear(22.0, 10, 3.5), brass, pos=(-70.0, 108.0, -4.0), M=rot_x(-0.25))
    gear2 = Prim(_gear(12.0, 8, 3.0), steel, pos=(-36.0, 94.0, 6.0), M=rot_x(-0.3) @ rot_z(0.4))
    box_mat = BoardMat(colors=("#c0392b", "#a93226"), width=40.0, axis=0, seed=seed + 9, grain=0.3)
    toolbox = Prim(lambda x, y, z: sd_box(x, y, z, 26.0, 13.0, 14.0, 2.0), box_mat, pos=(16.0, 92.0, -2.0))
    handle = Prim(lambda x, y, z: sd_torus(x, z, y * 1.0, 10.0, 2.2), iron, pos=(16.0, 106.0, -2.0), M=rot_x(math.pi / 2))
    latch = Prim(lambda x, y, z: sd_box(x, y, z, 4.0, 4.0, 1.5, 0.5), brass, pos=(16.0, 94.0, 12.5))
    bottle = Prim(lambda x, y, z: np.minimum(sd_sphere(x, y, z, 12.0), sd_cyl(x, y - 15, z, 4.0, 6.0, 1.0)),
                  NoiseMat("#3fbf58", "#7be08a", freq=0.2, spec=0.9, shin=50.0, bump=0.1), pos=(72.0, 91.0, 2.0))
    cork = Prim(lambda x, y, z: sd_cyl(x, y, z, 4.5, 3.5, 1.0), NoiseMat("#b08a5a", "#8c6a40", freq=0.5), pos=(72.0, 114.0, 2.0))
    hammer = U(Prim(lambda x, y, z: sd_capsule(x, y, z, (-16, 0, 0), (16, 0, 0), 2.4), post_mat, pos=(42.0, 82.0, 16.0), M=rot_y(0.5)),
               Prim(lambda x, y, z: sd_box(x, y, z, 5.0, 5.0, 9.0, 1.2), iron, pos=(56.0, 83.0, 8.5), M=rot_y(0.5)))
    tm = text_mask("TINKER", size=120, pad=10)
    sign = Prim(lambda x, y, z: sd_box(x, y, z, 62.0, 15.0, 2.5, 1.5),
                BoardMat(colors=("#2c3440", "#323b48"), width=40.0, axis=0, seed=seed + 4, grain=0.3, text_mask=tm,
                         text_col="#f6cf5a", text_rect=(-54.0, -11.0, 54.0, 11.0)), pos=(0, 46.0, 25.5))
    # a crate of scrap next to the cart
    crate_mat = BoardMat(colors=("#d9a86a", "#cf9a5a"), width=9.0, axis=0, seed=seed + 3)
    crate = Prim(lambda x, y, z: smax(sd_box(x, y, z, 20.0, 15.0, 16.0, 1.5), -sd_box(x, y - 6, z, 17.0, 13.0, 13.0), 1.0),
                 crate_mat, pos=(140.0, 15.0, 30.0))
    scrap = U(Prim(_gear(11.0, 8, 2.6), iron, pos=(134.0, 34.0, 30.0), M=rot_x(-0.5) @ rot_z(0.3)),
              Prim(lambda x, y, z: sd_capsule(x, y, z, (0, 0, 0), (10, 22, -4), 2.6), steel, pos=(142.0, 26.0, 28.0)),
              Prim(lambda x, y, z: sd_sphere(x, y, z, 7.0), brass, pos=(150.0, 32.0, 34.0)))
    return U(counter, top, *wheels, *posts, aw, val, gear, gear2, toolbox, handle, latch, bottle, cork, hammer, sign, crate, scrap)


def render_tinker():
    W, H = 360, 330
    cam = Cam(W, H, (W / 2, H - BASE_OFF - 4), tilt=HOUSE_TILT)
    res = render(build_tinker(), cam, bounds=(-175, 175, -5, 225, -60, 70), shadow_pad=(330, 180),
                 shadow_center=(0.0, BASE_OFF + 4))
    return res, cam


# =============================================================================
# The fortune teller's tent
# =============================================================================

def build_tent():
    new_scene()
    seed = 1300
    cloth = StarClothMat("#5a2c8c", "#6d38a6", seed=seed, fold=16.0)
    roof_cloth = StarClothMat("#44207a", "#55298e", seed=seed + 1, freq=0.05, fold=12.0)
    gold = MetalMat(color="#d9aa3c", rust="#8a6a22", rust_amt=0.15, spec=1.0, shin=50.0, seed=seed + 2)
    dark = Mat(color="#160c22", spec=0.0)
    wood = BoardMat(colors=("#6f4a2c", "#614024"), width=7.0, axis=1, seed=seed + 3)
    R, WH = 92.0, 118.0
    wall = Prim(lambda x, y, z: sd_cyl(x, y - WH / 2, z, R, WH / 2, 3.0), cloth)
    opening = Prim(lambda x, y, z: extrude(arch2d(x, y, 30.0, 62.0), z - R, 34.0), dark)
    body = Sub(wall, opening)
    # door flaps pulled aside
    flap_mat = NoiseMat("#c9a23a", "#e0bb52", freq=0.08, bump=0.6, bump_freq=0.3)
    flaps = Prim(lambda x, y, z: np.minimum(sd_capsule(x, y, z, (-31, 92, 0), (-36, 8, 3), 5.0),
                                            sd_capsule(x, y, z, (31, 92, 0), (36, 8, 3), 5.0)), flap_mat, pos=(0, 0, R - 2.0))
    roof = Prim(lambda x, y, z: sd_cone(x, y, z, 62.0, R + 16.0, 5.0) * 0.9, roof_cloth, pos=(0, WH + 60.0, 0))
    # scalloped gold trim under the roof
    def trim_f(x, y, z):
        rr = np.sqrt(x * x + z * z)
        ang = np.arctan2(x, z)
        sc = np.abs(np.sin(ang * 9.0))
        d = np.maximum(np.abs(rr - (R + 15.0)) - 2.2, np.maximum(y - 3.0, -(y + 9.0 + 7.0 * sc)))
        return d * 0.7
    trim = Prim(trim_f, flap_mat, pos=(0, WH + 2.0, 0))
    finial = Prim(lambda x, y, z: np.minimum(sd_sphere(x, y, z, 8.0), sd_capsule(x, y, z, (0, 0, 0), (0, 26, 0), 1.8)), gold,
                  pos=(0, WH + 124.0, 0))
    moon = Prim(lambda x, y, z: extrude(np.maximum(np.sqrt(x * x + y * y) - 11.0, -(np.sqrt((x - 6.0) ** 2 + (y - 2.0) ** 2) - 9.5)), z, 1.6, 0.5),
                gold, pos=(0, WH + 160.0, 0))
    # a round table with the crystal ball, right of the door
    tx, tz = 74.0, R - 6.0
    table = Prim(lambda x, y, z: sd_cyl(x, y - 22, z, 22.0, 22.0, 2.0),
                 NoiseMat("#2c7a86", "#38929c", freq=0.06, bump=0.5, stripes=None), pos=(tx, 0, tz))
    stand = Prim(lambda x, y, z: sd_cone(x, y, z, 5.0, 10.0, 6.0), gold, pos=(tx, 49.0, tz))
    ball = Prim(lambda x, y, z: sd_sphere(x, y, z, 15.0), EmissiveMat("#bff3ff", "#6fd8ff", 1.5), pos=(tx, 66.0, tz))
    shine = Prim(lambda x, y, z: sd_sphere(x, y, z, 3.6), EmissiveMat("#ffffff", "#ffffff", 0.6), pos=(tx - 6.0, 73.0, tz + 12.0))
    # sign post with a hanging eye plaque, left of the door
    sx_, sz_ = -84.0, R + 2.0
    post = Prim(lambda x, y, z: sd_box(x, y - 60, z, 4.5, 60.0, 4.5, 1.5), wood, pos=(sx_, 0, sz_))
    arm = Prim(lambda x, y, z: sd_box(x + 14, y, z, 18.0, 3.0, 3.0, 1.0), wood, pos=(sx_, 112.0, sz_))
    eye = Image.new("L", (160, 160), 0)
    ed = ImageDraw.Draw(eye)
    ed.ellipse((16, 46, 144, 114), fill=150)
    ed.ellipse((56, 56, 104, 104), fill=255)
    ed.ellipse((70, 70, 90, 90), fill=0)
    eye = np.asarray(eye.filter(ImageFilter.GaussianBlur(1.2)), F32) / 255.0
    plaque = Prim(lambda x, y, z: sd_cyl(x, z, y, 17.0, 2.2, 1.0), rb.DecalMat("#2a1848", "#f6cf5a", eye, 17.0, fg2="#f4ead2"),
                  pos=(sx_ - 22.0, 88.0, sz_))
    chain = Prim(lambda x, y, z: sd_capsule(x, y, z, (0, 0, 0), (0, 8, 0), 1.4), gold, pos=(sx_ - 22.0, 103.0, sz_))
    return U(body, flaps, roof, trim, finial, moon, table, stand, ball, shine, post, arm, plaque, chain)


def render_tent():
    W, H = 320, 400
    cam = Cam(W, H, (W / 2, H - BASE_OFF - 32), tilt=HOUSE_TILT)
    res = render(build_tent(), cam, bounds=(-150, 150, -5, 330, -130, 130), shadow_pad=(320, 200),
                 shadow_center=(0.0, BASE_OFF + 32))
    return res, cam


# =============================================================================
# The way home (an arrow sign pointing left)
# =============================================================================

def build_home_sign():
    new_scene()
    seed = 1404
    post_mat = BoardMat(colors=("#7a5232", "#6b4628"), width=7.0, axis=1, seed=seed, grain=1.2)
    tm = text_mask("HOME", size=150, pad=10)
    board_mat = BoardMat(colors=("#d9a55a", "#cf9a4f", "#e0b068"), width=22.0, axis=0, seed=seed + 1,
                         text_mask=tm, text_col="#2a170a", text_rect=(-62.0, -20.0, 86.0, 20.0), nails=None)
    post = Prim(lambda px, py, pz: sd_box(px, py - 84, pz, 9.0, 84.0, 8.0, 2.0), post_mat, pos=(26.0, 0, 0))
    cap_ = Prim(lambda x, y, z: sd_cone(x, y - 172, z, 6.0, 12.0, 3.0), post_mat, pos=(26.0, 0, 0))

    def arrow(x, y, z):
        x = -x
        body = np.maximum(np.abs(y) - 30.0, np.maximum(-x - 100.0, x - 72.0))
        tip = np.maximum(np.abs(y) - (30.0 + 22.0) * np.clip((118.0 - x) / 46.0, 0, 1), np.maximum(72.0 - x, x - 118.0))
        tip = np.maximum(tip, (np.abs(y) * 46.0 / 52.0) - (118.0 - x))
        return extrude(np.minimum(body, tip), z, 5.0, 1.5)
    board = Prim(arrow, board_mat, pos=(0.0, 120.0, 10.0), M=rot_z(-0.04))
    nails = Prim(lambda x, y, z: np.minimum(sd_sphere(x - 26, y - 132, z - 15.5, 2.6), sd_sphere(x - 26, y - 108, z - 15.5, 2.6)),
                 MetalMat(seed=seed + 3))
    return U(post, cap_, board, nails)


def render_home_sign():
    W, H = 340, 300
    cam = Cam(W, H, (W / 2, H - 4), tilt=HOUSE_TILT)
    res = render(build_home_sign(), cam, bounds=(-160, 160, -5, 220, -40, 40), shadow_pad=(260, 140), shadow_center=(0.0, 4.0))
    return res, cam


# =============================================================================
# Town houses (the mushroom house of render_buildings.py in town colours)
# =============================================================================

HOUSE_STYLES = {
    "house_amber": dict(
        cap=("#e0a01c", "#f4c84a", "#a8680e", "#f6ecd0"), spot_keep=0.2,
        planks=("#d8b078", "#c99e66", "#e2bf8a", "#b88c56"), stain=None,
        door=("#3f6b8a", "#365e7a", "#4a7a9a"), glow="#ffb35c", frame_stone=("#a29a8c", "#8f897e", "#b3aa99", "#7d776d"),
        metal="#2d2a2a", seed=1501),
    "house_green": dict(
        cap=("#3c9a3a", "#5cba52", "#22661f", "#f3ecc6"), spot_keep=0.24,
        planks=("#cfa06a", "#bf9058", "#dab27c", "#aa7e48"), stain=None,
        door=("#7a3a2c", "#6b3024", "#884434"), glow="#ffb35c", frame_stone=("#9a9a8c", "#87897e", "#abaa99", "#75776d"),
        metal="#2d2a2a", seed=1502),
    "house_teal": dict(
        cap=("#1f9a96", "#3cbcb4", "#11625e", "#f0f0dc"), spot_keep=0.16,
        planks=("#d6a870", "#c6965e", "#e0b884", "#b4864e"), stain=None,
        door=("#6b4226", "#5d3920", "#774a2b"), glow="#ffb35c", frame_stone=("#a29a8c", "#8f897e", "#b3aa99", "#7d776d"),
        metal="#2d2a2a", seed=1503),
}


def render_town_house(name):
    style = HOUSE_STYLES[name]
    old = rb._house_style
    rb._house_style = lambda team: style
    try:
        return rb.render_house("red", 0)
    finally:
        rb._house_style = old


# =============================================================================
# The street backdrop
# =============================================================================

def _tile(name, w, h, ox=0, oy=0):
    """A terrain texture tiled over (h, w): rgb float, height float."""
    t = np.asarray(Image.open(os.path.join(TERRAIN, name + ".png")).convert("RGBA"), F32) / 255.0
    th, tw = t.shape[:2]
    yy = (np.arange(h) + oy) % th
    xx = (np.arange(w) + ox) % tw
    out = t[yy][:, xx]
    return out[..., :3], out[..., 3]


def _grid_noise(w, h, scale, seed, octaves=3):
    yy, xx = np.mgrid[0:h, 0:w].astype(F32)
    return fbm(xx / scale, yy / scale, np.zeros_like(xx), octaves, seed)


def _paste(canvas, img, cx, bottom):
    """Alpha-composite `img` with its bottom-centre at (cx, bottom)."""
    canvas.alpha_composite(img, (int(round(cx - img.width / 2)), int(round(bottom - img.height))))


def _paste_centred(canvas, img, cx, cy):
    x, y = int(round(cx - img.width / 2)), int(round(cy - img.height / 2))
    # clip to the canvas (alpha_composite needs the source inside)
    sx0, sy0 = max(0, -x), max(0, -y)
    sx1, sy1 = min(img.width, canvas.width - x), min(img.height, canvas.height - y)
    if sx1 <= sx0 or sy1 <= sy0:
        return
    canvas.alpha_composite(img.crop((sx0, sy0, sx1, sy1)), (x + sx0, y + sy0))


def _hazed(img, amount, tint=(196, 222, 236)):
    a = np.asarray(img, F32)
    a[..., :3] = a[..., :3] * (1 - amount) + np.array(tint, F32) * amount
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def _lerp(a, b, t):
    """Plain lerp for image arrays (rb.mix() adds an axis to t: that is for point lists)."""
    return np.asarray(a, F32) * (1 - t) + np.asarray(b, F32) * t


def render_street():
    W, H = ROOM_W * 2, ROOM_H * 2
    ground_y = 444                      # 2x px: where the meadow starts
    rng = np.random.default_rng(2024)
    yy, xx = np.mgrid[0:H, 0:W].astype(F32)

    # --- sky ----------------------------------------------------------------------------
    t = np.clip(yy / (ground_y + 40.0), 0, 1)[..., None]
    sky = _lerp(np.array([0.36, 0.63, 0.93], F32), np.array([0.80, 0.91, 0.96], F32), t ** 0.8)
    clouds = fbm(xx / 420.0, yy / 150.0, np.zeros_like(xx), 4, 31)
    cl = smoothstep(0.56, 0.74, clouds) * smoothstep(ground_y - 20.0, 60.0, yy)
    sky = _lerp(sky, np.array([1.0, 1.0, 0.98], F32), (cl * 0.85)[..., None])
    rgb = sky.copy()

    # --- far hills ------------------------------------------------------------------------
    for base, amp, scale, colr, seed in ((300.0, 70.0, 520.0, (0.58, 0.74, 0.70), 41), (352.0, 50.0, 340.0, (0.44, 0.66, 0.46), 42),
                                         (396.0, 34.0, 240.0, (0.36, 0.60, 0.30), 43)):
        ridge = base + (fbm(xx[0] / scale, np.zeros(W, F32), np.zeros(W, F32), 4, seed) - 0.5) * amp * 2.0
        m = smoothstep(-1.5, 1.5, yy - ridge[None, :])
        shade = 0.9 + 0.2 * fbm(xx / 60.0, yy / 30.0, np.zeros_like(xx), 3, seed + 10)
        rgb = _lerp(rgb, np.array(colr, F32)[None, None, :] * shade[..., None], m[..., None])

    # --- ground: cobbled street with grass verges, a dirt road leaving to the left ---------
    grass, gh = _tile("grass", W, H, 120, 300)
    cobble, ch = _tile("cobble", W, H, 40, 0)
    dirt, dh = _tile("dirt", W, H, 300, 500)
    macro = _grid_noise(W, H, 520.0, 51)
    wob = (_grid_noise(W, H, 150.0, 52) - 0.5) * 70.0 + (_grid_noise(W, H, 40.0, 53, 2) - 0.5) * 22.0
    top_edge = 528.0 + wob                              # behind it: the verge under the houses
    bottom_edge = 1046.0 + wob * 0.6
    w_cobble = smoothstep(-16.0, 16.0, yy - top_edge) * smoothstep(16.0, -16.0, yy - bottom_edge)
    # height blend (stones poke through the grass edge)
    hb = np.clip((w_cobble * 1.6 + ch * 0.8) - ((1 - w_cobble) * 1.6 + gh * 0.8) + 0.5, 0, 1)
    hb = smoothstep(0.3, 0.7, hb)
    g_rgb = grass * (np.array([0.84, 0.94, 0.82], F32) + (np.array([1.08, 1.05, 0.86], F32) - np.array([0.84, 0.94, 0.82], F32)) * macro[..., None])
    c_rgb = cobble * (0.92 + 0.16 * macro[..., None])
    ground = _lerp(g_rgb, c_rgb, hb[..., None])
    # a worn lane down the middle (lighter, flatter stones) and mossy patches off it
    lane = np.exp(-((yy - (790.0 + wob * 0.5)) / 120.0) ** 2)
    ground = _lerp(ground, ground * np.array([1.10, 1.08, 1.02], F32), (lane * hb * 0.6)[..., None])
    moss_n = _grid_noise(W, H, 210.0, 54)
    moss = smoothstep(0.56, 0.72, moss_n) * (1 - lane) * hb * smoothstep(0.62, 0.3, ch)
    ground = _lerp(ground, g_rgb * 0.9, (moss * 0.85)[..., None])
    # the road home: packed dirt over the cobbles toward the left edge
    road_c = 800.0 + (_grid_noise(W, H, 260.0, 55) - 0.5) * 90.0
    road_hw = 150.0 + (_grid_noise(W, H, 90.0, 56, 2) - 0.5) * 60.0
    w_dirt = smoothstep(470.0, 120.0, xx + wob * 2.4) * smoothstep(road_hw + 24.0, road_hw - 24.0, np.abs(yy - road_c)) * hb
    db = smoothstep(0.3, 0.7, np.clip(w_dirt * 1.5 + dh * 0.7 - ch * 0.6, 0, 1))
    ground = _lerp(ground, dirt * 0.95, db[..., None])
    # a soft AO line where the edge of the cobbles meets the grass, and distance shading
    edge_ao = np.exp(-((yy - top_edge) / 26.0) ** 2) * 0.22
    ground = ground * (1 - edge_ao)[..., None]
    depth = np.clip((yy - ground_y) / (H - ground_y), 0, 1)
    ground = ground * (0.9 + 0.14 * depth)[..., None]
    gm = smoothstep(-2.0, 2.0, yy - (ground_y + (fbm(xx[0] / 200.0, np.zeros(W, F32), np.zeros(W, F32), 3, 44) - 0.5)[None, :] * 14.0))
    rgb = _lerp(rgb, ground, gm[..., None])
    # haze toward the horizon over the far meadow
    haze = smoothstep(ground_y + 70.0, ground_y - 10.0, yy) * gm * 0.35
    rgb = _lerp(rgb, np.array([0.80, 0.90, 0.92], F32), haze[..., None])

    canvas = Image.fromarray(np.clip(rgb * 255 + 0.5, 0, 255).astype(np.uint8)).convert("RGBA")

    # --- far roofs on the hill line (small, hazed) ------------------------------------------
    names = [n for n, _ in HOUSES]
    far = ((420, 452, 0.34, 0, False), (812, 446, 0.30, 1, True), (1010, 458, 0.38, 2, False), (1640, 450, 0.33, 0, True),
           (1930, 458, 0.36, 1, False), (2440, 452, 0.34, 2, True), (40, 458, 0.36, 1, False))
    for cx, bottom, s, k, flip in far:
        im = Image.open(os.path.join(OUT, names[k] + ".png")).convert("RGBA")
        im = im.resize((int(im.width * s), int(im.height * s)), Image.LANCZOS)
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        _paste(canvas, _hazed(im, 0.42), cx, bottom)

    # --- hedges, fences and clutter along the back of the street (behind the walk area) ------
    def prop(name, cx, cy, flip=False, s=1.0):
        im = Image.open(os.path.join(PROPS, name + ".png")).convert("RGBA")
        if s != 1.0:
            im = im.resize((int(im.width * s), int(im.height * s)), Image.LANCZOS)
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        _paste_centred(canvas, im, cx, cy)

    base = HOUSE_BASE_Y * 2
    hx = [x * 2 for _, x in HOUSES]
    # a hedge line between the houses (drawn before them)
    xs = list(range(-20, W + 60, 92))
    for i, x in enumerate(xs):
        if any(abs(x - h) < 150 for h in hx):
            continue
        prop(("bush_1", "bush_2", "bush_flower", "bush_1", "bush_berry")[i % 5], x + rng.integers(-8, 8), base - 30 + rng.integers(-5, 5),
             flip=bool(i % 2), s=1.1)
    for i, x in enumerate(range(60, W, 380)):
        if any(abs(x - h) < 230 for h in hx):
            continue
        prop("fence_1" if i % 2 else "fence_2", x, base - 2)

    # --- the three town houses ---------------------------------------------------------------
    for name, x in HOUSES:
        sh = Image.open(os.path.join(OUT, name + "_shadow.png")).convert("RGBA")
        _paste_centred(canvas, sh, x * 2, base)
    for name, x in HOUSES:
        im = Image.open(os.path.join(OUT, name + ".png")).convert("RGBA")
        _paste(canvas, im, x * 2, base)

    # --- clutter in front of the houses' sides (still behind the walk area) -----------------
    for name, cx, cy, flip in (("barrel", hx[0] + 190, base + 6, False), ("crate_stack", hx[0] - 200, base + 2, False),
                               ("flower_pot", hx[1] - 176, base + 14, False), ("flower_pot", hx[1] + 176, base + 14, True),
                               ("hay_bale", hx[2] + 196, base + 6, False), ("sack", hx[2] - 190, base + 16, True),
                               ("flowers_poppy", 1010, base + 20, False), ("flowers_daisy", 1790, base + 22, True),
                               ("grass_2", 60, 1056, False), ("grass_1", 880, 1062, True), ("flowers_bell", 1500, 1060, False),
                               ("grass_3", 2100, 1058, False), ("rock_2", 2480, 1050, True), ("pebbles", 1240, 1054, False)):
        prop(name, cx, cy, flip)
    return canvas.convert("RGB")


# =============================================================================
# Jobs
# =============================================================================

def _task(name):
    t0 = time.time()
    if name == "town_sign":
        res, cam = render_gate()
    elif name in ("market_board", "quest_board"):
        res, cam = render_board(name.split("_")[0])
    elif name == "tinker_stall":
        res, cam = render_tinker()
    elif name == "fortune_tent":
        res, cam = render_tent()
    elif name == "home_sign":
        res, cam = render_home_sign()
    elif name in HOUSE_STYLES:
        res, cam = render_town_house(name)
    else:
        raise ValueError(name)
    paths = rb.write_building(res, OUT, name, glow=name in ("town_sign", "fortune_tent"))
    return "%-14s %5.1fs  %s" % (name, time.time() - t0, ", ".join(os.path.relpath(p, ROOT) for p in paths))


SPRITES = ["town_sign", "market_board", "quest_board", "tinker_stall", "fortune_tent", "home_sign",
           "house_amber", "house_green", "house_teal"]


def contact_sheet(path):
    files = [f for f in sorted(os.listdir(OUT)) if f.endswith(".png") and "_shadow" not in f and "street" not in f]
    ims = [Image.open(os.path.join(OUT, f)).convert("RGBA") for f in files]
    w = sum(i.width for i in ims) + 20 * (len(ims) + 1)
    h = max(i.height for i in ims) + 40
    sheet = Image.new("RGBA", (w, h), (92, 150, 70, 255))
    x = 20
    for im in ims:
        sheet.alpha_composite(im, (x, h - 20 - im.height))
        x += im.width + 20
    sheet.save(path)
    return path


def main(argv):
    preview = "--preview" in argv
    want = [a for a in argv if not a.startswith("--")]
    os.makedirs(OUT, exist_ok=True)
    jobs = [n for n in SPRITES if not want or any(w in n for w in want)]
    t0 = time.time()
    if jobs:
        workers = int(os.environ.get("RENDER_WORKERS", "3"))
        if workers > 1 and len(jobs) > 1:
            import multiprocessing as mp
            with mp.get_context("fork").Pool(workers) as pool:
                for line in pool.imap_unordered(_task, jobs):
                    print(line, flush=True)
        else:
            for j in jobs:
                print(_task(j), flush=True)
    if not want or any("street" in w for w in want):
        t1 = time.time()
        rb.save(render_street(), os.path.join(OUT, "town_street.png"))
        print("%-14s %5.1fs  assets/sprites/town/hd/town_street.png" % ("town_street", time.time() - t1), flush=True)
    if preview:
        print("preview:", contact_sheet(os.environ.get("PREVIEW_OUT", os.path.join(ROOT, "tools", "_town_preview.png"))))
    print("done in %.1fs" % (time.time() - t0))


if __name__ == "__main__":
    main(sys.argv[1:])
