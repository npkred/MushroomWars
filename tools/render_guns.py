#!/usr/bin/env python3
"""Pre-rendered "3D" guns, gun icons and gun effects (v0.7, stream G1 Guns).

    python3 tools/render_guns.py                # everything
    python3 tools/render_guns.py guns fx         # only some groups (see GROUPS at the bottom)
    python3 tools/render_guns.py --preview DIR   # also writes contact sheets to DIR

Writes (all under assets/sprites/weapons/hd/):
  guns/<id>.png       held gun, pointing RIGHT, stock/grip at the left (2x art, shown at 0.5)
  guns/<id>_icon.png  96x96 shop/HUD icon
  guns/minigun_spin.png  4 frames of the minigun with its barrels turned (spin-up animation)
  fx/flash_small.png, flash_big.png, flash_rocket.png  muzzle flashes (3 frames each, pointing right,
                      the muzzle is at the left-centre of a frame)
  fx/casing.png, fx/shell.png        a brass casing and a red shotgun shell
  fx/rocket.png, fx/rocket_flame.png the rocket in flight (pointing right, centred) and its exhaust
  fx/explosion_fire.png, explosion_smoke.png  12 frames each (same canvas: the fire layer goes
                      over the smoke layer); the blast centre on the ground is EXPLOSION_ANCHOR
  fx/scorch.png      ground scorch decal (centred)
  fx/crosshair.png   the mouse cursor while a gun is out (hotspot = centre)

Each gun's rig (where the hand holds it, the muzzle and the ejection port, in texture px)
is written into data/weapons/<id>.tres (grip / muzzle / eject), so art and code stay in sync.

Uses the v0.6 deferred renderer from tools/render_props.py (same sun, outline and materials).
Deterministic: every random number comes from a fixed seed. Needs numpy, scipy, pillow.
"""
import math
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_props as rp  # noqa: E402
from render_props import (BRASS, STEEL, Canvas, Mat, Xf, fbm, lin, plank_grain,  # noqa: E402
                          smoothstep, worley)

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets/sprites/weapons/hd")
DATA = os.path.join(ROOT, "data/weapons")
PREVIEW_DIR = None


def save(img, rel):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, optimize=True)
    print("wrote", rel, img.size)
    return img


# =============================================================================
# Materials
# =============================================================================

GUNMETAL = Mat((92, 98, 112), spec=1.0, shin=55, metal=1.0)
BLUED = Mat((62, 70, 90), spec=1.1, shin=70, metal=1.0)
BLACK_POLY = Mat((46, 44, 48), spec=0.45, shin=34)
WALNUT = Mat((150, 90, 48), spec=0.5, shin=32, env=0.45)
CAP_RED = Mat((216, 32, 31), spec=0.6, shin=40, env=0.35)
CREAM = lin((246, 232, 202))
OLIVE = Mat((108, 122, 66), spec=0.35, shin=22, env=0.15)
OLIVE_DARK = Mat((80, 92, 50), spec=0.3, shin=20)
SHELL_RED = Mat((206, 40, 34), spec=0.7, shin=50, env=0.4)
RUBBER = Mat((54, 40, 34), spec=0.2, shin=14)
SPORE_GLASS = Mat((110, 230, 110), spec=1.6, shin=120, env=0.8, emit=(0.10, 0.55, 0.16))
LENS = Mat((70, 120, 210), spec=1.8, shin=140, env=1.0, emit=(0.03, 0.08, 0.22))
DARK = Mat((22, 20, 24), spec=0.2, shin=10)


# =============================================================================
# Gun builder: a Canvas + a placement transform (so icons can tilt the model)
# =============================================================================

def rbox(x0, y0, x1, y1, r, n=5):
    """Rounded rectangle polygon (local px)."""
    r = min(r, (x1 - x0) / 2, (y1 - y0) / 2)
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


class G:
    """Draws a gun model in local px (x right, y down, z toward the viewer)."""

    def __init__(self, c, xf):
        self.c, self.xf = c, xf

    def local(self, ctx):
        return self.xf.inv(ctx["X"], ctx["Y"])

    def R(self, v):
        return self.xf.r(v)

    def poly(self, pts, z0, h, mat, bevel=2.5, tex=None, profile="round", zfn=None, dome=0.0):
        xf = self.xf
        zf = None
        if zfn is not None:
            zf = lambda X, Y: zfn(*xf.inv(X, Y)) * xf.sc
        self.c.slab(xf.poly(pts), xf.r(z0), xf.r(h), mat, bevel=xf.r(bevel), tex=tex, profile=profile,
                    zfn=zf, dome=xf.r(dome))

    def box(self, x0, y0, x1, y1, r, z0, h, mat, **kw):
        self.poly(rbox(x0, y0, x1, y1, r), z0, h, mat, **kw)

    def tube(self, pts, r, mat, tex=None, flat=1.0):
        radii = [self.R(v) for v in r] if isinstance(r, (list, tuple)) else self.R(r)
        self.c.tube(self.xf.pts(pts), radii, mat, tex=tex, flat=flat)

    def ell(self, p, r, mat, tex=None, clip=None, rot=0.0):
        self.c.ellipsoid(self.xf.p(*p), (self.R(r[0]), self.R(r[1]), self.R(r[2])), mat, rot=self.xf.ang + rot,
                         tex=tex, clip=clip)

    def sph(self, p, r, mat, tex=None):
        self.c.sphere(self.xf.p(*p), self.R(r), mat, tex=tex)


# --- textures (patterns in LOCAL px so an icon shows the same details) -------------

def metal_tex(g, mat, seed=0, wear=0.35):
    """Brushed metal with lighter worn edges (slabs give ctx['dist'] = px from the edge)."""
    def tex(ctx):
        x, y = g.local(ctx)
        streak = fbm(x * 0.06, y * 2.2, 2, seed=seed) * 0.5 + 0.5
        grime = smoothstep(0.3, 0.85, fbm(x * 0.09, y * 0.09, 3, seed=seed + 4) * 0.5 + 0.5)
        col = mat.col * (0.9 + 0.16 * streak)[..., None] * (1 - 0.16 * grime)[..., None]
        if "dist" in ctx:
            edge = np.exp(-ctx["dist"] / max(g.R(1.3), 0.3))
            col = col * (1 + wear * edge)[..., None]
        return col
    return tex


def cap_tex(g, seed=0, scale=7.0, base=None):
    """Mushroom cap paint: red with irregular cream spots (like the player's cap)."""
    base = CAP_RED.col if base is None else base

    def tex(ctx):
        x, y = g.local(ctx)
        warp = fbm(x * 0.08, y * 0.08, 2, seed=seed + 2) * scale * 0.35
        d = worley(x + warp, y - warp, scale, seed=seed)
        spot = smoothstep(0.34, 0.27, d)
        n = fbm(x * 0.12, y * 0.12, 3, seed=seed + 9) * 0.5 + 0.5
        col = base * (0.88 + 0.2 * n)[..., None]
        return col * (1 - spot[..., None]) + CREAM * (0.95 + 0.08 * n)[..., None] * spot[..., None]
    return tex


def wood_tex(g, mat, seed=0):
    inner = plank_grain(mat.col, seed=seed, along_x=True, scale=1.0)

    def tex(ctx):
        x, y = g.local(ctx)
        return inner(dict(X=x, Y=y))
    return tex


def poly_tex(g, mat, seed=0, stipple=0.0):
    def tex(ctx):
        x, y = g.local(ctx)
        n = fbm(x * 0.5, y * 0.5, 2, seed=seed) * 0.5 + 0.5
        col = mat.col * (0.92 + 0.12 * n)[..., None]
        if stipple:
            dots = (fbm(x * 1.6, y * 1.6, 1, seed=seed + 3) > 0.25).astype(np.float32)
            col = col * (1 - stipple * dots)[..., None]
        return col
    return tex


def olive_tex(g, seed=0, stripes=None, text_band=None):
    """Army paint with chips; optional yellow/black hazard band (x0, x1) in local px."""
    def tex(ctx):
        x, y = g.local(ctx)
        n = fbm(x * 0.08, y * 0.08, 3, seed=seed) * 0.5 + 0.5
        col = OLIVE.col * (0.86 + 0.24 * n)[..., None]
        chip = fbm(x * 0.4, y * 0.4, 2, seed=seed + 5) > 0.55
        col = np.where(chip[..., None], col * 0.7 + lin((150, 150, 140)) * 0.3, col)
        if stripes is not None:
            x0, x1 = stripes
            band = (x > x0) & (x < x1)
            hz = (np.floor((x + y) / 5.0) % 2) == 0
            hcol = np.where(hz[..., None], lin((236, 186, 40)), lin((30, 26, 22)))
            col = np.where(band[..., None], hcol * (0.9 + 0.1 * n)[..., None], col)
        return col
    return tex


def ridge_zfn(x0, x1, period, depth):
    """Vertical grooves (serrations, pump ridges) between x0 and x1."""
    def z(x, y):
        inside = smoothstep(x0 - 0.5, x0 + 0.5, x) * smoothstep(x1 + 0.5, x1 - 0.5, x)
        return -depth * inside * (0.5 + 0.5 * np.cos(2 * math.pi * (x - x0) / period)) ** 3
    return z


def holes_zfn(centres, r, depth):
    def z(x, y):
        out = np.zeros_like(x)
        for cx, cy in centres:
            d = np.hypot(x - cx, y - cy)
            out = np.minimum(out, -depth * smoothstep(r + 0.4, r - 0.4, d))
        return out
    return z


# =============================================================================
# The six guns. Local px = output px of the held sprite (2x). Each returns its rig.
# =============================================================================

def model_pistol(c, xf):
    """Spore Pistol: chunky slide, red mushroom-cap grip with cream spots, glowing spore sight."""
    g = G(c, xf)
    bore = 15.5
    grip = [(19, 25), (45, 25), (43, 32), (40, 53), (36, 57), (19, 57), (14, 53), (18, 32)]
    g.poly(grip, 1.0, 7.0, CAP_RED, bevel=4.0, tex=cap_tex(g, 3, 7.5), dome=1.5)
    g.poly([(17, 25), (23, 25), (19, 55), (14, 53)], 2.0, 6.0, BLACK_POLY, bevel=2.0)  # backstrap
    g.box(16, 21, 84, 30, 3, 2.0, 6.5, BLACK_POLY, bevel=2.5, tex=poly_tex(g, BLACK_POLY, 2))
    g.tube([(45, 29, 5), (46, 38, 5), (53, 41, 5), (61, 38, 5), (63, 29, 5)], 1.9, BLACK_POLY)
    g.tube([(51.5, 28, 4), (52.5, 33, 4), (50.5, 37, 4)], 1.6, BRASS)
    g.box(13, 6, 90, 23, 3, 4.0, 7.5, GUNMETAL, bevel=3.0, tex=metal_tex(g, GUNMETAL, 1),
          zfn=ridge_zfn(16, 33, 3.4, 1.4))
    g.box(48, 9, 63, 14, 1.0, 11.4, 0.6, DARK, bevel=0.6)  # ejection port
    g.tube([(88, bore, 7), (96, bore, 7)], 4.4, BLUED)
    g.tube([(95.2, bore, 7.4), (96.4, bore, 7.4)], 2.2, DARK)
    g.box(15, 3, 22, 8, 1.2, 6.0, 4.5, BLACK_POLY, bevel=1.2)
    g.box(81, 3.5, 86, 8, 1.2, 6.0, 4.5, BLACK_POLY, bevel=1.2)
    g.sph((83.5, 5.0, 11.0), 1.4, SPORE_GLASS)
    g.ell((12.5, 10.5, 8.0), (4.2, 3.6, 3.2), CAP_RED, tex=cap_tex(g, 4, 3.0))  # hammer cap
    return dict(grip=(30, bore), muzzle=(97, bore), eject=(55, 9))


def model_shotgun(c, xf):
    """Boomstick: pump shotgun, walnut stock and pump, red shells on a side saddle."""
    g = G(c, xf)
    bore = 15.0
    stock = [(3, 15), (10, 11), (47, 11), (52, 20), (50, 31), (42, 36), (13, 48), (3, 48)]
    g.poly(stock, 1.0, 8.0, WALNUT, bevel=4.0, tex=wood_tex(g, WALNUT, 2), dome=1.5)
    g.poly([(0, 14), (5, 12), (6, 49), (1, 49)], 1.5, 7.5, RUBBER, bevel=2.0)
    g.poly([(44, 26), (58, 26), (54, 40), (46, 44), (40, 40)], 1.0, 7.0, WALNUT, bevel=3.0, tex=wood_tex(g, WALNUT, 3))
    g.box(44, 7, 80, 28, 3, 3.0, 8.0, GUNMETAL, bevel=3.0, tex=metal_tex(g, GUNMETAL, 5))
    g.box(60, 9, 74, 14, 1.0, 11.6, 0.6, DARK, bevel=0.6)  # ejection port
    g.tube([(58, 27, 6), (59, 36, 6), (65, 39, 6), (71, 36, 6), (72, 27, 6)], 1.9, GUNMETAL)
    g.tube([(64.5, 27, 5), (65.5, 32, 5), (63.5, 36, 5)], 1.6, BRASS)
    g.tube([(78, 23.5, 6), (152, 23.5, 6)], 4.2, BLUED)
    g.tube([(78, bore, 7), (167, bore, 7)], 4.8, BLUED)
    g.box(80, 8.6, 166, 10.4, 0.8, 9.5, 1.6, GUNMETAL, bevel=0.8)  # vent rib
    g.tube([(162, bore, 7.5), (169, bore, 7.5)], 5.6, GUNMETAL)
    g.sph((165, 8.8, 10.0), 1.8, BRASS)
    g.box(98, 15, 138, 31, 5.0, 4.0, 9.0, WALNUT, bevel=4.5, tex=wood_tex(g, WALNUT, 4),
          zfn=ridge_zfn(102, 134, 4.0, 1.6))
    for k in range(3):
        x = 50 + k * 8.5
        g.tube([(x, 11.5, 12.5), (x, 20.5, 12.5)], 3.3, SHELL_RED)
        g.tube([(x, 20.0, 13.0), (x, 24.0, 13.0)], 3.5, BRASS)
    return dict(grip=(52, bore), muzzle=(170, bore), eject=(67, 10))


def model_smg(c, xf):
    """Spore-Matic SMG: boxy receiver, perforated shroud, a red mushroom-cap drum magazine,
    a glowing green spore vial on the side."""
    g = G(c, xf)
    bore = 17.0
    g.tube([(4, 12, 3), (30, 13, 3)], 2.3, BLUED)
    g.tube([(4, 31, 3), (30, 26, 3)], 2.3, BLUED)
    g.box(0, 8, 7, 35, 2.5, 2.0, 5.5, RUBBER, bevel=2.0)
    grip = [(31, 26), (47, 26), (45, 33), (41, 58), (37, 61), (27, 61), (25, 57), (29, 33)]
    g.poly(grip, 1.0, 7.0, BLACK_POLY, bevel=3.5, tex=poly_tex(g, BLACK_POLY, 6, stipple=0.25))
    g.tube([(47, 27, 5), (48, 36, 5), (54, 39, 5), (60, 36, 5), (61, 27, 5)], 1.8, GUNMETAL)
    g.tube([(53.5, 26, 4), (54.5, 31, 4), (52.5, 35, 4)], 1.5, BRASS)
    g.box(26, 6, 101, 28, 4, 3.0, 9.0, GUNMETAL, bevel=3.5, tex=metal_tex(g, GUNMETAL, 7))
    g.box(30, 3, 96, 7, 1.5, 6.0, 5.0, BLACK_POLY, bevel=1.2, zfn=ridge_zfn(31, 95, 4.0, 1.2))  # top rail
    g.box(98, 9, 127, 25, 3, 4.0, 7.0, BLUED, bevel=2.5, tex=metal_tex(g, BLUED, 8),
          zfn=holes_zfn([(103.5, 17), (110.5, 17), (117.5, 17)], 2.4, 4.0))
    g.tube([(125, bore, 7), (134, bore, 7)], 3.6, BLUED)
    g.tube([(131, bore, 8), (138, bore, 8)], 4.8, GUNMETAL)
    g.tube([(66, 26, 6), (66, 36, 6)], 5.5, BLUED)
    g.ell((67, 48, 9), (18.5, 16.5, 9.5), CAP_RED, tex=cap_tex(g, 11, 6.5))
    g.ell((67, 48, 17), (5.0, 4.6, 2.6), GUNMETAL)
    g.tube([(51, 12.5, 13), (85, 12.5, 13)], 3.7, SPORE_GLASS)
    for x in (51, 85):
        g.tube([(x - 2, 12.5, 13), (x + 2, 12.5, 13)], 4.4, BRASS)
    g.sph((93, 8, 13.5), 2.4, CAP_RED)
    return dict(grip=(37, bore), muzzle=(138, bore), eject=(76, 7))


def model_rifle(c, xf):
    """Cap Rifle: long bolt rifle, walnut furniture, a scope with a blue lens glint and a
    red mushroom-cap bolt knob."""
    g = G(c, xf)
    bore = 23.5
    stock = [(3, 20), (12, 16), (66, 18), (68, 32), (60, 38), (42, 40), (13, 51), (3, 51)]
    g.poly(stock, 1.0, 8.0, WALNUT, bevel=4.0, tex=wood_tex(g, WALNUT, 12), dome=1.5)
    g.poly([(0, 18), (5, 17), (6, 52), (0, 52)], 1.5, 7.5, RUBBER, bevel=2.0)
    g.box(104, 22, 158, 32, 4, 2.0, 8.0, WALNUT, bevel=4.0, tex=wood_tex(g, WALNUT, 13))
    g.box(60, 16, 110, 32, 3, 3.0, 8.5, GUNMETAL, bevel=3.0, tex=metal_tex(g, GUNMETAL, 14))
    g.tube([(70, 31, 6), (71, 39, 6), (77, 42, 6), (83, 39, 6), (84, 31, 6)], 1.8, GUNMETAL)
    g.tube([(76.5, 31, 5), (77.5, 36, 5), (75.5, 39, 5)], 1.5, BRASS)
    g.tube([(108, bore, 7), (192, bore, 7)], 3.4, BLUED)
    g.tube([(188, bore, 7.5), (201, bore, 7.5)], 4.6, GUNMETAL)
    for x in (192, 196):
        g.box(x - 0.8, bore - 3.0, x + 0.8, bore + 3.0, 0.6, 12.4, 0.5, DARK, bevel=0.4)
    for x in (80, 112):
        g.box(x - 4, 9, x + 4, 18, 1.5, 4.0, 8.0, GUNMETAL, bevel=2.0)
        g.tube([(x - 3, 9, 13), (x + 3, 9, 13)], 6.0, BRASS)
    g.tube([(70, 9, 13), (124, 9, 13)], 4.6, BLACK_POLY)
    g.tube([(62, 9, 13), (72, 9, 13)], [6.2, 5.2], BLACK_POLY)
    g.tube([(118, 9, 13), (134, 9, 13)], [5.0, 7.4], BLACK_POLY)
    g.ell((134.5, 9, 15), (1.6, 6.6, 2.0), LENS)
    g.tube([(96, 1.5, 13), (96, 5, 13)], 3.0, GUNMETAL)
    g.tube([(86, 27, 12), (92, 35, 12)], 1.8, STEEL)
    g.ell((93.5, 37.5, 13.5), (4.2, 3.4, 3.0), CAP_RED, tex=cap_tex(g, 15, 3.0))
    return dict(grip=(66, bore), muzzle=(202, bore), eject=(98, 18))


def model_rocket(c, xf):
    """Boom Tube: army-green launcher with a hazard band, flared back, and a rocket whose
    warhead is a red mushroom cap with cream spots."""
    g = G(c, xf)
    bore = 30.0
    g.poly([(70, 40), (86, 40), (84, 67), (79, 70), (70, 70), (68, 66)], 1.0, 8.0, BLACK_POLY, bevel=3.5,
           tex=poly_tex(g, BLACK_POLY, 21, stipple=0.25))
    g.poly([(110, 40), (122, 40), (121, 63), (117, 66), (110, 66), (108, 63)], 1.0, 8.0, BLACK_POLY, bevel=3.5,
           tex=poly_tex(g, BLACK_POLY, 22, stipple=0.25))
    g.tube([(86, 41, 6), (88, 50, 6), (94, 53, 6), (100, 50, 6), (101, 41, 6)], 2.0, GUNMETAL)
    g.tube([(93.5, 41, 5), (94.5, 46, 5), (92.5, 50, 5)], 1.6, BRASS)
    g.tube([(4, bore, 8), (24, bore, 8)], [17.5, 13.5], OLIVE_DARK, tex=olive_tex(g, 23))
    g.tube([(22, bore, 8), (166, bore, 8)], 13.0, OLIVE, tex=olive_tex(g, 24, stripes=(34, 46)))
    g.tube([(56, bore, 8.4), (61, bore, 8.4)], 13.9, GUNMETAL)
    g.tube([(140, bore, 8.4), (145, bore, 8.4)], 13.9, GUNMETAL)
    g.tube([(160, bore, 8.4), (169, bore, 8.4)], 14.6, GUNMETAL)
    g.tube([(166, bore, 9), (174, bore, 9)], 9.5, OLIVE_DARK)
    g.ell((172, bore, 9), (16, 13.5, 12), CAP_RED, tex=cap_tex(g, 25, 6.0), clip=lambda ctx: ctx["u"] > -0.05)
    g.box(92, 6, 104, 17, 2, 4.0, 4.0, GUNMETAL, bevel=1.6)
    g.box(95, 8.5, 101, 14, 1.2, 8.2, 0.6, DARK, bevel=0.5)
    g.sph((60, 15.5, 16), 2.0, GUNMETAL)
    g.sph((142, 15.5, 16), 2.0, GUNMETAL)
    return dict(grip=(78, bore), muzzle=(188, bore), eject=(4, bore))


def model_minigun(c, xf, phase=0.0):
    """Shroom Shredder: six spinning barrels, a motor housing under a red mushroom-cap
    shroud, spade grips and a belt-fed ammo box."""
    g = G(c, xf)
    bore = 36.0
    g.box(48, 58, 92, 86, 3, 1.0, 9.0, OLIVE, bevel=3.0, tex=olive_tex(g, 31))
    g.box(52, 62, 88, 66, 1.0, 10.4, 0.6, OLIVE_DARK, bevel=0.5)
    for k in range(7):
        x = 86 + k * 1.7
        y = 60 - k * 3.2
        g.tube([(x - 1.6, y, 12), (x + 1.6, y, 12)], 2.1, BRASS)
    g.tube([(22, 22, 6), (22, 52, 6)], 3.8, BLACK_POLY, tex=poly_tex(g, BLACK_POLY, 32, stipple=0.2))
    g.tube([(22, 22, 6), (42, 24, 6)], 2.8, GUNMETAL)
    g.tube([(22, 52, 6), (42, 48, 6)], 2.8, GUNMETAL)
    g.sph((22, 31, 11), 2.4, CAP_RED)
    g.box(38, 16, 102, 58, 9, 2.0, 12.0, GUNMETAL, bevel=6.0, tex=metal_tex(g, GUNMETAL, 33), dome=3.0)
    g.box(44, 40, 96, 52, 3, 12.5, 2.0, BLUED, bevel=1.5, zfn=ridge_zfn(46, 94, 4.0, 1.4))
    g.ell((70, 21, 13), (36, 15, 12), CAP_RED, tex=cap_tex(g, 34, 7.0), clip=lambda ctx: ctx["v"] < 0.2)
    g.tube([(52, 12, 18), (56, 2, 18), (84, 2, 18), (88, 12, 18)], 2.6, BLACK_POLY)
    g.tube([(98, bore, 10), (104, bore, 10)], 12.0, GUNMETAL)
    # dark spindle behind the barrels: the gaps between them read as gaps
    g.tube([(100, bore, 8), (183, bore, 8)], 6.4, DARK)
    barrels = []
    for k in range(6):
        a = phase + k * math.pi / 3
        barrels.append((math.sin(a) * 8.6, bore + math.cos(a) * 8.6))
    for z, y in sorted(barrels):
        g.tube([(100, y, 10 + z), (184, y, 10 + z)], 2.5, STEEL)
        g.tube([(181, y, 10.4 + z), (185, y, 10.4 + z)], 2.9, GUNMETAL)
    for x in (126, 172):
        g.tube([(x, bore, 10), (x + 6, bore, 10)], 11.8, GUNMETAL)
    return dict(grip=(40, bore), muzzle=(186, bore), eject=(96, 58))


GUNS = {
    # id: (model, held size, icon tilt)
    "pistol": (model_pistol, (100, 60), -0.28),
    "shotgun": (model_shotgun, (172, 52), -0.38),
    "smg": (model_smg, (140, 64), -0.32),
    "rifle": (model_rifle, (204, 54), -0.42),
    "rocket": (model_rocket, (190, 72), -0.38),
    "minigun": (model_minigun, (188, 88), -0.34),
}


def render_gun(model, size, xf=None, ss=4, **kw):
    c = Canvas(size[0], size[1], ss=ss)
    rig = model(c, xf or Xf(), **kw)
    img = c.render(outline=2.0, inner=1.0, inner_alpha=0.55, shadow_len=10)
    return img, rig


def render_icon(model, size_local, tilt, size=96, pad=7, **kw):
    """Fit the whole gun, tilted a little (muzzle up), into a square icon."""
    w, h = size_local
    ca, sa = abs(math.cos(tilt)), abs(math.sin(tilt))
    bw, bh = w * ca + h * sa, w * sa + h * ca
    sc = (size - 2 * pad) / max(bw, bh)
    xf = Xf(0, 0, tilt, sc)
    ox, oy = xf.p(w / 2, h / 2)[:2]
    xf = Xf(size / 2 - ox, size / 2 - oy, tilt, sc)
    c = Canvas(size, size, ss=3)
    model(c, xf, **kw)
    c.shadow_blob(size / 2 + 4, size - pad * 0.8, size * 0.36, 4, alpha=0.25)
    return c.render(outline=2.5, inner=1.2, inner_alpha=0.5, shadow_len=14)


def write_rig(gun_id, rig):
    """Writes grip / muzzle / eject into data/weapons/<id>.tres."""
    path = os.path.join(DATA, gun_id + ".tres")
    with open(path) as f:
        text = f.read()
    for key in ("grip", "muzzle", "eject"):
        x, y = rig[key]
        line = "%s = Vector2(%g, %g)" % (key, round(x, 1), round(y, 1))
        if re.search(r"^%s = .*$" % key, text, flags=re.M):
            text = re.sub(r"^%s = .*$" % key, line, text, flags=re.M)
        else:
            text = text.rstrip("\n") + "\n" + line + "\n"
    with open(path, "w") as f:
        f.write(text)


def build_guns():
    sheet = []
    for gun_id, (model, size, tilt) in GUNS.items():
        img, rig = render_gun(model, size)
        save(img, "guns/%s.png" % gun_id)
        save(render_icon(model, size, tilt), "guns/%s_icon.png" % gun_id)
        write_rig(gun_id, rig)
        sheet.append(img)
    # minigun barrels turning: 4 frames over 1/4 of the 60 degree symmetry each
    w, h = GUNS["minigun"][1]
    strip = Image.new("RGBA", (w * 4, h))
    for k in range(4):
        img, _ = render_gun(model_minigun, (w, h), phase=k * math.pi / 12)
        strip.paste(img, (k * w, 0))
    save(strip, "guns/minigun_spin.png")
    if PREVIEW_DIR:
        preview_guns()


def preview_guns():
    """Contact sheet: each gun at 1x on grass-ish green and at 2x, with the icons."""
    tiles = []
    for gun_id in GUNS:
        img = Image.open(os.path.join(OUT, "guns/%s.png" % gun_id))
        icon = Image.open(os.path.join(OUT, "guns/%s_icon.png" % gun_id))
        tiles.append((img, icon))
    W = 900
    H = sum(max(i.height * 2, 100) + 16 for i, _ in tiles) + 16
    bg = Image.new("RGBA", (W, H), (88, 132, 70, 255))
    y = 16
    for img, icon in tiles:
        bg.alpha_composite(img.resize((img.width // 2, img.height // 2), Image.LANCZOS), (16, y))
        bg.alpha_composite(img, (130, y))
        big = img.resize((img.width * 2 // 1, img.height * 2 // 1), Image.NEAREST)
        if big.width + 360 < W:
            bg.alpha_composite(big, (360 - 20, y))
        bg.alpha_composite(icon, (W - 110, y))
        y += max(img.height * 2, 100) + 16
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    bg.save(os.path.join(PREVIEW_DIR, "guns_sheet.png"))


# =============================================================================
# Effects
# =============================================================================

def _grid(w, h, ss=1):
    ys = (np.arange(h * ss, dtype=np.float32) + 0.5) / ss
    xs = (np.arange(w * ss, dtype=np.float32) + 0.5) / ss
    return np.meshgrid(xs, ys)


def _to_img(rgb, a, ss=1):
    h, w = a.shape
    if ss > 1:
        H, W = h // ss, w // ss
        a2 = a.reshape(H, ss, W, ss).mean(axis=(1, 3))
        rgb2 = (rgb * a[..., None]).reshape(H, ss, W, ss, 3).mean(axis=(1, 3)) / np.maximum(a2[..., None], 1e-6)
        rgb, a = rgb2, a2
    arr = np.zeros(a.shape + (4,), np.float32)
    arr[..., :3] = np.clip(rgb, 0, 1)
    arr[..., 3] = np.clip(a, 0, 1)
    return Image.fromarray((arr * 255 + 0.5).astype(np.uint8), "RGBA")


def heat_ramp(t):
    """0..1 temperature -> sRGB-ish colour (dark red -> orange -> yellow -> white)."""
    stops = np.array([0.0, 0.25, 0.5, 0.75, 1.0], np.float32)
    cols = np.array([(0.55, 0.08, 0.02), (0.95, 0.30, 0.04), (1.0, 0.62, 0.12), (1.0, 0.88, 0.42), (1.0, 1.0, 0.9)],
                    np.float32)
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,), np.float32)
    for ch in range(3):
        out[..., ch] = np.interp(t, stops, cols[:, ch])
    return out


def flash_frame(w, h, seed, petals, spread, length, side_jets=0.0, ss=3):
    """A muzzle flash pointing right; the muzzle is at (2, h/2)."""
    X, Y = _grid(w, h, ss)
    rng = np.random.default_rng(seed)
    x = X - 2.0
    y = Y - h / 2.0
    field = np.zeros_like(X)
    # forward petals (teardrops)
    for k in range(petals):
        ang = (k / max(petals - 1, 1) - 0.5) * spread + rng.uniform(-0.08, 0.08)
        if petals == 1:
            ang = rng.uniform(-0.05, 0.05)
        L = length * rng.uniform(0.7, 1.0) * (1.0 - 0.35 * abs(ang) / max(spread, 1e-3))
        ca, sa = math.cos(ang), math.sin(ang)
        u = x * ca + y * sa
        v = -x * sa + y * ca
        t = np.clip(u / L, 0, 1)
        width = (h * 0.18) * np.sin(np.clip(t, 0, 1) * math.pi) ** 0.7 * (1 - 0.5 * t) + 0.6
        lobe = np.clip(1 - (v / width) ** 2, 0, 1) * (u > 0) * (u < L)
        field = np.maximum(field, lobe * (1 - t ** 2))
    # side jets (shotgun / rocket)
    if side_jets > 0:
        for sgn in (-1, 1):
            ang = sgn * 1.25 + rng.uniform(-0.1, 0.1)
            L = length * side_jets
            ca, sa = math.cos(ang), math.sin(ang)
            u = x * ca + y * sa
            v = -x * sa + y * ca
            t = np.clip(u / L, 0, 1)
            width = h * 0.08 * np.sin(t * math.pi) + 0.4
            lobe = np.clip(1 - (v / width) ** 2, 0, 1) * (u > 0) * (u < L)
            field = np.maximum(field, lobe * (1 - t) * 0.8)
    # hot core at the muzzle
    core = np.exp(-((x - length * 0.1) ** 2 / (length * 0.13) ** 2 + y ** 2 / (h * 0.16) ** 2))
    field = np.maximum(field, core)
    n = fbm(X * 0.15 + seed, Y * 0.15, 3, seed=seed) * 0.5 + 0.5
    field = field * (0.75 + 0.5 * n)
    a = smoothstep(0.08, 0.35, field)
    rgb = heat_ramp(0.25 + field * 0.9)
    return _to_img(rgb, a, ss)


def strip(frames):
    w, h = frames[0].size
    out = Image.new("RGBA", (w * len(frames), h))
    for k, f in enumerate(frames):
        out.paste(f, (k * w, 0))
    return out


def render_casing(shell=False):
    if shell:
        c = Canvas(22, 12, ss=4)
        c.tube([(3, 6, 3), (15, 6, 3)], 3.6, SHELL_RED)
        c.tube([(14, 6, 3.4), (19, 6, 3.4)], 3.9, BRASS)
        c.tube([(18.6, 6, 3.6), (19.6, 6, 3.6)], 4.3, BRASS)
    else:
        c = Canvas(16, 8, ss=4)
        c.tube([(3, 4, 2), (12, 4, 2)], 2.4, BRASS)
        c.tube([(11.5, 4, 2.2), (13, 4, 2.2)], 2.8, BRASS)
    return c.render(outline=1.2, inner=0.0, inner_alpha=0.0, shadow_len=4, ao=False)


def render_rocket():
    """The rocket in flight: pointing right, centred in a 64x28 canvas."""
    c = Canvas(64, 28, ss=4)
    xf = Xf()
    g = G(c, xf)
    cy = 14.0
    for sgn in (-1, 1):
        g.poly([(4, cy), (8, cy + sgn * 12), (18, cy + sgn * 12), (22, cy + sgn * 4), (22, cy)], 2.0, 3.0,
               OLIVE_DARK, bevel=1.5)
    g.tube([(6, cy, 4), (12, cy, 4)], [4.0, 5.0], GUNMETAL)
    g.tube([(10, cy, 5), (44, cy, 5)], 6.2, OLIVE, tex=olive_tex(g, 41, stripes=(30, 36)))
    g.tube([(42, cy, 5.2), (46, cy, 5.2)], 6.6, GUNMETAL)
    g.ell((46, cy, 6), (13, 9.0, 8.0), CAP_RED, tex=cap_tex(g, 42, 4.5), clip=lambda ctx: ctx["u"] > -0.05)
    return c.render(outline=1.6, inner=0.8, inner_alpha=0.5, shadow_len=6)


def render_rocket_flame():
    """Exhaust plume pointing LEFT; the nozzle is at the right-centre (x = w - 2)."""
    w, h = 56, 24
    X, Y = _grid(w, h, 3)
    x = (w - 2) - X
    y = Y - h / 2
    t = np.clip(x / (w - 4), 0, 1)
    width = h * 0.36 * (1 - t) ** 0.6 + 0.5
    lobe = np.clip(1 - (y / width) ** 2, 0, 1) * (x > 0)
    n = fbm(X * 0.2, Y * 0.3, 3, seed=43) * 0.5 + 0.5
    field = lobe * (1 - t) ** 1.2 * (0.8 + 0.4 * n)
    a = smoothstep(0.05, 0.3, field)
    return _to_img(heat_ramp(0.35 + field * 0.8), a, 3)


EXPLOSION_SIZE = 320
EXPLOSION_FRAMES = 12
EXPLOSION_ANCHOR = (160, 250)  # the blast centre on the ground, px in a frame (keep in sync with gun_fx.gd)


def _ease_out(x, p=2.2):
    x = min(max(x, 0.0), 1.0)
    return 1 - (1 - x) ** p


def _explosion_puffs():
    """The puffs of the blast: a fireball that rises into a mushroom-cloud cap, a stem
    that grows under it and a dust skirt that runs along the ground."""
    gx, gy = EXPLOSION_ANCHOR
    rng = np.random.default_rng(7)
    cap_y = gy - 158
    puffs = []
    for k in range(22):  # fireball -> cap
        a = rng.uniform(0, 2 * math.pi)
        rr = math.sqrt(rng.uniform(0.05, 1.0))
        ca = -math.pi * (k + rng.uniform(0.1, 0.9)) / 22  # spread over the dome
        cr = rng.uniform(0.45, 1.0)
        puffs.append(dict(
            kind="fire", born=0.0, seed=int(rng.integers(1000)),
            start=(gx + math.cos(a) * 16 * rr, gy - 22 + math.sin(a) * 12 * rr),
            burst=(math.cos(a) * rng.uniform(34, 70), math.sin(a) * rng.uniform(18, 40) - 18),
            end=(gx + math.cos(ca) * 70 * cr, cap_y + 16 + math.sin(ca) * 30 * cr + rng.uniform(-4, 6)),
            r0=rng.uniform(13, 20), r1=rng.uniform(27, 38), heat=rng.uniform(0.95, 1.2),
            cool=rng.uniform(0.3, 0.48), albedo=(0.25, 0.225, 0.21)))
    for k in range(6):  # hot core: fills the middle, rises into the cap centre
        a = 2 * math.pi * k / 6 + rng.uniform(-0.3, 0.3)
        puffs.append(dict(
            kind="fire", born=0.0, seed=int(rng.integers(1000)),
            start=(gx + math.cos(a) * 6, gy - 26 + math.sin(a) * 5),
            burst=(math.cos(a) * rng.uniform(8, 18), math.sin(a) * rng.uniform(6, 12) - 14),
            end=(gx + math.cos(a) * rng.uniform(10, 30), cap_y + 8 + math.sin(a) * 10),
            r0=rng.uniform(18, 24), r1=rng.uniform(34, 42), heat=rng.uniform(1.15, 1.35),
            cool=rng.uniform(0.42, 0.55), albedo=(0.3, 0.27, 0.25)))
    for k in range(10):  # stem
        h = (k + 0.5) / 10
        puffs.append(dict(
            kind="stem", born=0.1 + 0.16 * h, seed=int(rng.integers(1000)),
            start=(gx + rng.uniform(-5, 5), gy - 12), burst=(0.0, 0.0),
            end=(gx + rng.uniform(-6, 6) + 5 * math.sin(h * 6.0), gy - 16 - h * (gy - 16 - (cap_y + 26))),
            r0=7.0, r1=rng.uniform(15, 20) * (1.05 - 0.3 * h), heat=0.85, cool=0.22,
            albedo=(0.34, 0.31, 0.28)))
    for k in range(18):  # dust skirt
        side = -1 if k % 2 else 1
        puffs.append(dict(
            kind="skirt", born=0.0, seed=int(rng.integers(1000)),
            start=(gx + side * rng.uniform(0, 10), gy - 4),
            burst=(side * rng.uniform(15, 125), rng.uniform(-5, 8)), end=None,
            r0=9.0, r1=rng.uniform(20, 30), heat=0.35, cool=0.08, albedo=(0.5, 0.43, 0.33)))
    return puffs


def _puff_state(p, t):
    """(cx, cy, r, heat, alive) of a puff at time t (0..1)."""
    if t < p["born"]:
        return None
    tau = (t - p["born"]) / max(1e-3, 1 - p["born"])
    sx, sy = p["start"]
    bx, by = p["burst"]
    if p["kind"] == "fire":
        e1 = _ease_out(t / 0.22)
        px, py = sx + bx * e1, sy + by * e1
        rise = smoothstep(0.1, 0.8, t)
        ex, ey = p["end"]
        cx, cy = px + (ex - px) * rise, py + (ey - py) * rise
        r = p["r0"] + (p["r1"] - p["r0"]) * _ease_out(t / 0.35) + 6 * t
    elif p["kind"] == "stem":
        ex, ey = p["end"]
        e = _ease_out(tau / 0.7, 1.8)
        cx, cy = sx + (ex - sx) * e, sy + (ey - sy) * e
        r = p["r0"] + (p["r1"] - p["r0"]) * _ease_out(tau / 0.5)
    else:
        e = _ease_out(t / 0.55)
        cx, cy = sx + bx * e, sy + by * e
        r = p["r0"] + (p["r1"] - p["r0"]) * e
    heat = p["heat"] * max(0.0, 1 - tau / p["cool"]) ** 1.3
    return cx, cy, r, heat


def render_explosion():
    """Ground explosion: white flash, a fireball of noisy puffs that rises into a lit
    MUSHROOM CLOUD (cap + stem) with a dust skirt on the ground, then breaks up.
    Two strips: fire (emissive, unshaded in game) over smoke (lit, same canvas)."""
    S = EXPLOSION_SIZE
    N = EXPLOSION_FRAMES
    X, Y = _grid(S, S)
    gx, gy = EXPLOSION_ANCHOR
    puffs = _explosion_puffs()
    sun = np.array([-0.5, -0.8, 0.55], np.float32)
    sun /= np.linalg.norm(sun)
    fire_frames, smoke_frames = [], []
    for f in range(N):
        t = f / (N - 1)
        dens = np.zeros_like(X)
        hgt = np.zeros_like(X)
        temp = np.zeros_like(X)
        alb = np.zeros(X.shape + (3,), np.float32)
        albw = np.zeros_like(X) + 1e-4
        skirt = np.zeros_like(X)
        warp_x = fbm(X * 0.03 + 3.1, Y * 0.03 - 2.0 * t, 3, seed=11) * 10 * (0.6 + t)
        warp_y = fbm(X * 0.03 - 5.3, Y * 0.03 + 2.0 * t, 3, seed=12) * 10 * (0.6 + t)
        for p in puffs:
            st = _puff_state(p, t)
            if st is None:
                continue
            cx, cy, r, heat = st
            flat = 0.42 if p["kind"] == "skirt" else 1.0
            x0, x1 = int(max(0, cx - r * 1.6 - 14)), int(min(S, cx + r * 1.6 + 14))
            y0, y1 = int(max(0, cy - r * 1.6 * flat - 14)), int(min(S, cy + r * 1.6 * flat + 14))
            if x0 >= x1 or y0 >= y1:
                continue
            sl = (slice(y0, y1), slice(x0, x1))
            wx = X[sl] + warp_x[sl]
            wy = Y[sl] + warp_y[sl]
            bump = fbm(X[sl] * 0.09 + p["seed"], Y[sl] * 0.09 - t * 2.0, 2, seed=p["seed"]) * 0.22
            rr = r * (1 + bump)
            d2 = ((wx - cx) / rr) ** 2 + ((wy - cy) / (rr * flat)) ** 2
            q = np.clip(1 - d2, 0, 1)
            b = q ** 0.55
            if p["kind"] == "skirt":
                fade = (1 - t) ** 1.1 * min(1.0, t * 10)
                skirt[sl] = 1 - (1 - skirt[sl]) * (1 - b * fade)
                continue
            dens[sl] = 1 - (1 - dens[sl]) * (1 - b)
            hgt[sl] = np.maximum(hgt[sl], rr * np.sqrt(q) - (cy - gy) * 0.08)
            temp[sl] = np.maximum(temp[sl], b * heat * (0.55 + 0.65 * q))
            alb[sl] += np.array(p["albedo"], np.float32) * b[..., None]
            albw[sl] += b
        albedo = alb / albw[..., None]
        # shading of the smoke from its height field (puffy, lit from the top-left)
        hs = ndimage.gaussian_filter(hgt, 1.6)
        ny, nx = np.gradient(hs)
        n = np.stack([-nx, -ny, np.ones_like(nx) * 1.3], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        lam = np.clip(n @ sun, 0, 1)
        rim = smoothstep(0.0, 0.5, dens) * (1 - smoothstep(0.5, 1.0, dens))
        light = 0.3 + 1.35 * lam - 0.2 * rim
        smoke_rgb = albedo * light[..., None]
        glow = smoothstep(0.04, 0.3, temp)
        smoke_rgb = smoke_rgb + np.array([1.0, 0.42, 0.1], np.float32) * (glow * 0.55)[..., None]
        # breaking up: the thin parts go first, then holes open in the cloud
        brk = smoothstep(0.5, 1.0, t)
        holes = fbm(X * 0.045 + 9.0, Y * 0.045 - t * 1.5, 3, seed=21) * 0.5 + 0.5
        keep = smoothstep(brk * 0.75, brk * 0.75 + 0.28, dens * (0.55 + 0.6 * holes))
        a_all = smoothstep(0.04, 0.32, dens) * keep
        fire_amt = smoothstep(0.14, 0.42, temp)
        smoke_a = np.clip(a_all * (1 - 0.88 * fire_amt) * (1 - 0.55 * smoothstep(0.82, 1.0, t)), 0, 1)
        dust_rgb = np.array([0.55, 0.47, 0.36], np.float32) * (0.75 + 0.35 * smoothstep(0.0, 1.0, (gy - Y) / 20.0))[..., None]
        dust_a = np.clip(skirt * 0.9, 0, 1)
        s_a = smoke_a + dust_a * (1 - smoke_a)
        s_rgb = (smoke_rgb * smoke_a[..., None] + dust_rgb * (dust_a * (1 - smoke_a))[..., None]) / \
            np.maximum(s_a, 1e-4)[..., None]
        f_rgb = heat_ramp(temp * 0.78 + 0.04)
        f_a = smoothstep(0.04, 0.32, dens) * fire_amt
        if f <= 2:  # the first frames: a white-hot flash with spikes
            k = (1.0, 0.6, 0.22)[f]
            dx, dy = X - gx, (Y - gy + 24) * 1.2
            rr = np.hypot(dx, dy)
            ang = np.arctan2(dy, dx)
            spikes = 0.5 + 0.5 * np.cos(ang * 9 + 1.3) * np.cos(ang * 5 - 0.7)
            flash = np.clip(1 - rr / (52 + 84 * spikes * k + 36 * f), 0, 1) ** 1.25 * k
            f_rgb = f_rgb * (1 - flash[..., None]) + np.array([1, 1, 0.9]) * flash[..., None]
            f_a = np.maximum(f_a, flash)
        fire_frames.append(_to_img(f_rgb, f_a))
        smoke_frames.append(_to_img(s_rgb, s_a))
    return strip(fire_frames), strip(smoke_frames)


def render_scorch():
    w, h = 220, 104
    X, Y = _grid(w, h, 2)
    dx = (X - w / 2) / (w / 2)
    dy = (Y - h / 2) / (h / 2)
    r = np.hypot(dx, dy)
    ang = np.arctan2(dy, dx)
    n = fbm(X * 0.05, Y * 0.1, 4, seed=51) * 0.5 + 0.5
    streak = 0.5 + 0.5 * fbm(np.cos(ang) * 4 + 7, np.sin(ang) * 4, 3, seed=52)
    edge = 0.75 + 0.3 * n + 0.25 * streak
    a = smoothstep(edge, edge * 0.45, r) * 0.85
    a *= 0.75 + 0.25 * n
    rgb = np.stack([0.07 + 0.05 * n, 0.055 + 0.04 * n, 0.045 + 0.03 * n], -1)
    # embers glowing a little in the middle of the soot
    return _to_img(rgb, a, 2)


def render_crosshair(size=48):
    """Crisp cursor: broken ring + four ticks (white, dark outline), a red centre dot."""
    k = 4
    S = size * k
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = S / 2
    ink = (18, 10, 6, 255)
    white = (255, 250, 240, 255)
    red = (232, 46, 40, 255)

    def ring(col, w):
        r = 13.5 * k
        for a0 in (20, 110, 200, 290):
            d.arc([c - r, c - r, c + r, c + r], a0, a0 + 50, fill=col, width=int(w))

    def ticks(col, w):
        for ax, ay in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            d.line([(c + ax * 15 * k, c + ay * 15 * k), (c + ax * 22.5 * k, c + ay * 22.5 * k)], fill=col, width=int(w))

    ring(ink, 5.5 * k)
    ticks(ink, 5.0 * k)
    ring(white, 2.4 * k)
    ticks(white, 2.2 * k)
    d.ellipse([c - 3.6 * k, c - 3.6 * k, c + 3.6 * k, c + 3.6 * k], fill=ink)
    d.ellipse([c - 2.1 * k, c - 2.1 * k, c + 2.1 * k, c + 2.1 * k], fill=red)
    return img.resize((size, size), Image.LANCZOS)


def build_fx():
    save(strip([flash_frame(72, 40, 100 + k, petals=3, spread=0.5, length=58) for k in range(3)]),
         "fx/flash_small.png")
    save(strip([flash_frame(104, 72, 110 + k, petals=6, spread=1.1, length=88, side_jets=0.35) for k in range(3)]),
         "fx/flash_big.png")
    save(strip([flash_frame(104, 64, 120 + k, petals=4, spread=0.6, length=92, side_jets=0.5) for k in range(3)]),
         "fx/flash_rocket.png")
    save(render_casing(False), "fx/casing.png")
    save(render_casing(True), "fx/shell.png")
    save(render_rocket(), "fx/rocket.png")
    save(render_rocket_flame(), "fx/rocket_flame.png")
    fire, smoke = render_explosion()
    save(fire, "fx/explosion_fire.png")
    save(smoke, "fx/explosion_smoke.png")
    save(render_scorch(), "fx/scorch.png")
    save(render_crosshair(), "fx/crosshair.png")
    if PREVIEW_DIR:
        preview_fx(fire, smoke)


def preview_fx(fire, smoke):
    S = EXPLOSION_SIZE
    bg = Image.new("RGBA", (S * 6 + 20, S * 2 + 260), (88, 132, 70, 255))
    for k in range(EXPLOSION_FRAMES):
        frame = Image.new("RGBA", (S, S))
        frame.alpha_composite(smoke.crop((k * S, 0, (k + 1) * S, S)))
        frame.alpha_composite(fire.crop((k * S, 0, (k + 1) * S, S)))
        bg.alpha_composite(frame, ((k % 6) * S + 10, (k // 6) * S + 10))
    y = S * 2 + 20
    x = 10
    for name in ("flash_small", "flash_big", "flash_rocket", "casing", "shell", "rocket", "rocket_flame", "scorch",
                 "crosshair"):
        im = Image.open(os.path.join(OUT, "fx/%s.png" % name))
        bg.alpha_composite(im, (x, y))
        x += im.width + 14
        if x > bg.width - 240:
            x = 10
            y += 110
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    bg.save(os.path.join(PREVIEW_DIR, "fx_sheet.png"))


GROUPS = {
    "guns": build_guns,
    "fx": build_fx,
}

if __name__ == "__main__":
    argv = sys.argv[1:]
    if "--preview" in argv:
        i = argv.index("--preview")
        PREVIEW_DIR = argv[i + 1] if i + 1 < len(argv) else "/tmp/g1_preview"
        del argv[i:i + 2]
    np.seterr(invalid="ignore", divide="ignore", over="ignore")
    for name, fn in GROUPS.items():
        if not argv or name in argv:
            fn()
