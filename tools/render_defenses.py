#!/usr/bin/env python3
"""Pre-rendered base defenses for Mushroom Wars v0.7 (stream V2 Defenses).

Spore Turret (rotating machine-gun head, Lv 1-3), Puffball Mortar (rotating
tube, Lv 1-3), Spike Barricade (Lv 1-3, intact / damaged / wrecked) and the
Tesla Shroom (Lv 1-3), ray-marched with the SDF renderer, materials and light
rig of tools/render_buildings.py (imported, not copied: one sun for the whole
game). Mushroom-world flavour: red spotted cap armour, cream stems, wood + iron,
glowing spore tanks.

Everything is drawn at 2x world size (show it at scale 0.5). Camera tilt
TILT (30 deg, like the build lot). Outputs (assets/sprites/defenses/):
  * <id>.png                 menu portrait (BuildingData.texture), full defense, centred.
  * hd/<id>.png              Lv 1 BASE as BuildSite shows it (bottom-centre anchor =
                             node origin), + _shadow.png (centred) + _glow.png.
  * hd/<id>_l2.png, _l3.png  bases for Lv 2 / 3 (+ _shadow, _glow). Barricade: also
                             hd/barricade[_lN]_dmg.png and hd/barricade_wreck.png.
  * hd/turret_head_l<N>.png  head sheets: HEAD_FRAMES frames in one row, frame k =
                             barrel azimuth 360*k/N deg (0 = right, N/4 = toward
                             the viewer), + _glow sheets.
  * hd/mortar_tube_l<N>.png  tube sheets, MORTAR_FRAMES frames (same rule), + _glow.
  * hd/muzzle_flash.png, hd/mortar_shell.png, hd/casing.png, hd/spark_bolt.png: fx.
And the generated constants block in scenes/village/defenses/defense_art.gd
(frame sizes, sprite offsets, muzzle and orb positions): rerun after changing
any geometry here.

Deterministic (fixed seeds). Run from the repo root:
    python3 tools/render_defenses.py               # everything (~1-2 min, 4 processes)
    python3 tools/render_defenses.py turret mortar # only jobs whose name contains these
    python3 tools/render_defenses.py --preview DIR # also write contact sheets to DIR
RENDER_WORKERS=<n> sets the number of processes (default 4).
"""
from __future__ import annotations

import contextlib
import math
import os
import re
import sys
import time

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import render_buildings as rb  # noqa: E402  (A2's SDF renderer: one light rig for every sprite)
from render_buildings import (  # noqa: E402
    F32, col, mix, smoothstep, fbm, vnoise, voronoi, sd_sphere, sd_ellipsoid, sd_box, sd_cyl,
    sd_capsule, sd_capsule_taper, sd_torus, sd_cone, smin, smax, rot_x, rot_y, rot_z, length3,
    U, Sub, Bound, bsphere, Mat, CapMat, BoardMat, StoneMat, MetalMat, BarkMat, NoiseMat,
    EmissiveMat, MushStemMat, RingsMat, Cam, render, new_scene, save, crop_bottom_anchored,
    crop_centered, damage_masks, apply_damage, cap_sdf, stem_profile_sdf,
)

ROOT = os.path.dirname(TOOLS)
OUT = os.path.join(ROOT, "assets/sprites/defenses")
OUT_HD = os.path.join(OUT, "hd")
ART_GD = os.path.join(ROOT, "scenes/village/defenses/defense_art.gd")

TILT = 30.0
C_T, S_T = math.cos(math.radians(TILT)), math.sin(math.radians(TILT))
HEAD_FRAMES = 24
MORTAR_FRAMES = 16

# Geometry shared with the game (2x px). The node origin (BuildSite anchor) sits
# BASE_OFF px below the 3D origin's projection (the front edge of the base).
# Each defense is modelled in its own units and scaled up as a whole (SCALE).
TURRET_SCALE = 1.3
TURRET_BASE_OFF = 48
TURRET_PIVOT_Y = 50.0          # head pivot height (top of the turntable), model units
MORTAR_SCALE = 1.3
MORTAR_BASE_OFF = 48
MORTAR_PIVOT_Y = 20.0          # tube cradle pivot height, model units
MORTAR_ELEV = math.radians(52)
BARRICADE_SCALE = 1.15
BARRICADE_BASE_OFF = 26
TESLA_SCALE = 1.25
TESLA_BASE_OFF = 28

RED_CAP = ("#d8201f", "#e8483a", "#9d1414", "#f3e5c6")
TESLA_CAP = ("#6a3cc8", "#8a5ce8", "#3a1f7a", "#8ff6ff")


# =============================================================================
# Transform stack: build a part in its own frame, then rotate/move it as a whole
# =============================================================================

_XF = [(np.eye(3), np.zeros(3), 1.0)]


@contextlib.contextmanager
def xform(R=None, T=(0.0, 0.0, 0.0), scale=1.0):
    """world = T + R @ (scale * local), nested."""
    R0, T0, s0 = _XF[-1]
    R1 = R0 @ (np.eye(3) if R is None else np.asarray(R, np.float64))
    T1 = T0 + s0 * (R0 @ np.asarray(T, np.float64))
    _XF.append((R1, T1, s0 * scale))
    try:
        yield
    finally:
        _XF.pop()


class SPrim(rb.Prim):
    """A uniformly scaled primitive: the SDF and the material both see unscaled local
    coordinates, so textures (spots, planks, rivets) grow with the shape."""

    def __init__(self, f, mat, pos, M, s):
        super().__init__(f, mat, pos=pos, M=M)
        self.s = F32(s)

    def local(self, x, y, z):
        lx, ly, lz = super().local(x, y, z)
        return lx / self.s, ly / self.s, lz / self.s

    def d(self, x, y, z):
        return self.f(*self.local(x, y, z)) * self.s


def P(f, mat, pos=(0, 0, 0), M=None):
    """Prim placed through the current transform (world = T + R @ s * (pos + M @ local))."""
    R, T, sc = _XF[-1]
    wpos = T + sc * (R @ np.asarray(pos, np.float64))
    wM = R if M is None else R @ np.asarray(M, np.float64)
    if np.allclose(wM, np.eye(3)):
        wM = None
    if abs(sc - 1.0) < 1e-9:
        return rb.Prim(f, mat, pos=wpos, M=wM)
    return SPrim(f, mat, wpos, wM, sc)


def az_rot(a):
    """Rotation about the vertical axis that turns local +x into (cos a, 0, sin a)
    (sin a > 0 = toward the viewer = down on screen)."""
    return rot_y(-a)


def align_y(d):
    """Rotation that turns local +y into the unit vector d."""
    d = np.asarray(d, np.float64)
    d = d / np.linalg.norm(d)
    y = np.array([0.0, 1.0, 0.0])
    v = np.cross(y, d)
    c = float(np.dot(y, d))
    if np.linalg.norm(v) < 1e-9:
        return np.eye(3) if c > 0 else rot_x(math.pi)
    vx = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + vx + vx @ vx * (1.0 / (1.0 + c))


def along_x(f):
    """A y-axis primitive f(x,y,z) laid along +x."""
    return lambda x, y, z: f(-y, x, z)


# =============================================================================
# Materials
# =============================================================================

class PlateMat(Mat):
    """Riveted iron plates (local grid on x/y or around a vertical axis)."""
    bump = 0.8

    def __init__(self, color="#3b3836", rust="#7a4422", rust_amt=0.3, cell=(26.0, 22.0), seed=31,
                 radial=False, radius=40.0, spec=0.55, shin=34.0, rivet="#8a8478", paint=None):
        super().__init__(color=color, spec=spec, shin=shin)
        self.rust = col(rust)
        self.amt = rust_amt
        self.cw, self.ch = cell
        self.seed = seed
        self.radial = radial
        self.r = radius
        self.rivet = col(rivet)
        self.paint = None if paint is None else col(paint)

    def _uv(self, lx, ly, lz):
        if self.radial:
            return np.arctan2(lx, lz) * self.r, ly
        return lx, ly

    def _parts(self, lx, ly, lz):
        u, v = self._uv(lx, ly, lz)
        fu = (u / self.cw) % 1.0
        fv = (v / self.ch) % 1.0
        seam = np.minimum(np.minimum(fu, 1 - fu) * self.cw, np.minimum(fv, 1 - fv) * self.ch)
        ru = (np.abs(fu - 0.5) * self.cw)
        rv = np.minimum(fv, 1 - fv) * self.ch
        riv = smoothstep(2.6, 1.2, np.sqrt((np.minimum(ru, 999) - (self.cw * 0.5 - 4.0)) ** 2 + (rv - 4.0) ** 2))
        return seam, riv

    def height(self, lx, ly, lz, prim):
        seam, riv = self._parts(lx, ly, lz)
        return smoothstep(0.0, 1.6, seam) * 1.2 + riv * 1.4 + fbm(lx * 0.3, ly * 0.3, lz * 0.3, 2, self.seed) * 0.35

    def surface(self, c):
        seam, riv = self._parts(c.lx, c.ly, c.lz)
        base = self.color if self.paint is None else self.paint
        r = smoothstep(1 - self.amt, 1.0, fbm(c.lx * 0.09, c.ly * 0.09, c.lz * 0.09, 3, self.seed))
        streak = smoothstep(0.55, 0.9, vnoise(c.lx * 0.25, c.ly * 0.02, c.lz * 0.25, self.seed + 3)) * 0.5
        alb = mix(np.tile(base, (c.n, 1)), self.rust, np.clip(r + streak * self.amt, 0, 1))
        alb = alb * (0.88 + 0.2 * fbm(c.lx * 0.2, c.ly * 0.2, c.lz * 0.2, 2, self.seed + 5))[:, None]
        alb = alb * (0.55 + 0.45 * smoothstep(0.0, 1.4, seam))[:, None]
        alb = mix(alb, self.rivet, riv * 0.8)
        spec = np.full(c.n, self.spec, F32) * (1 - 0.7 * r) + riv * 0.4
        return dict(alb=alb, spec=spec, shin=np.full(c.n, self.shin, F32))


class JacketMat(MetalMat):
    """Perforated cooling jacket around a gun barrel (holes along local y)."""

    def __init__(self, color="#2c2a2a", seed=41, holes=6.0):
        super().__init__(color=color, rust_amt=0.15, spec=0.8, shin=48.0, seed=seed)
        self.holes = holes

    def _hole(self, lx, ly, lz):
        ang = np.arctan2(lx, lz)
        u = (ang / (2 * np.pi) * 8.0) % 1.0
        v = (ly / self.holes) % 1.0
        return smoothstep(0.32, 0.22, np.sqrt((u - 0.5) ** 2 * 1.6 + (v - 0.5) ** 2))

    def height(self, lx, ly, lz, prim):
        return -self._hole(lx, ly, lz) * 2.0

    def surface(self, c):
        d = super().surface(c)
        h = self._hole(c.lx, c.ly, c.lz)
        d["alb"] = mix(d["alb"], col("#080606"), h * 0.95)
        d["spec"] = d["spec"] * (1 - h)
        return d


class SporeTankMat(Mat):
    """Glass tank of glowing green spore goo: liquid below `level` (local y), bubbles,
    glare streaks. Emissive (night glow layer) + a little self light by day."""

    def __init__(self, level=10.0, goo="#7ee03a", deep="#2f7a1a", glow="#a6ff5a", seed=51, amt=1.0):
        super().__init__(color=goo)
        self.level = level
        self.goo = col(goo)
        self.deep = col(deep)
        self.glow = col(glow)
        self.seed = seed
        self.amt = amt

    def surface(self, c):
        liquid = smoothstep(self.level + 1.5, self.level - 1.5, c.ly)
        bub = smoothstep(0.78, 0.9, vnoise(c.lx * 0.35, c.ly * 0.35, c.lz * 0.35, self.seed))
        swirl = fbm(c.lx * 0.08, c.ly * 0.08, c.lz * 0.08, 3, self.seed + 1)
        goo = mix(self.deep, self.goo, smoothstep(0.25, 0.8, swirl))
        goo = mix(goo, col("#e8ffc0"), bub * 0.8)
        empty = mix(col("#1e2a26"), col("#4a6a62"), smoothstep(0.3, 0.8, swirl) * 0.5)
        alb = mix(empty, goo, liquid)
        d = (c.lx + c.ly * 0.6) * 0.12
        glare = smoothstep(0.3, 0.0, np.abs(np.sin(d) - 0.6)) * smoothstep(-0.5, 0.3, np.sin(d * 0.37 + 1.0))
        alb = mix(alb, col("#f2fff0"), glare * 0.55)
        em = (self.glow * self.amt)[None, :] * (liquid * (0.7 + 0.5 * swirl + bub))[:, None]
        return dict(alb=alb, spec=np.full(c.n, 1.3, F32), shin=np.full(c.n, 70.0, F32), emis=em,
                    unlit=(goo * 0.32) * liquid[:, None])


class BurlapMat(NoiseMat):
    """Sandbags: coarse weave + seams."""

    def __init__(self, a="#c8ae84", b="#9a8460", seed=61):
        super().__init__(a, b, freq=0.12, seed=seed, bump=1.0, bump_freq=0.9, bump_amt=1.0, spec=0.05, shin=8.0)

    def height(self, lx, ly, lz, prim):
        weave = (np.sin(lx * 1.9) * np.sin(ly * 1.9 + lz * 1.9)) * 0.35
        return super().height(lx, ly, lz, prim) + weave


class GlowMat(Mat):
    """Bright emissive surface (eye slits, coils, orbs): albedo + glow + unlit."""

    def __init__(self, color="#ffe27a", glow="#ffb020", amt=1.3, day=0.85, pulse=None, seed=71):
        super().__init__(color=color)
        self.g = col(glow)
        self.amt = amt
        self.day = day
        self.seed = seed

    def surface(self, c):
        n = fbm(c.lx * 0.2, c.ly * 0.2, c.lz * 0.2, 2, self.seed)
        alb = np.tile(self.color * 0.45, (c.n, 1)) * (0.8 + 0.4 * n)[:, None]
        return dict(alb=alb, spec=np.full(c.n, 0.6, F32), shin=np.full(c.n, 40.0, F32),
                    emis=np.tile(self.g * self.amt, (c.n, 1)) * (0.75 + 0.5 * n)[:, None],
                    unlit=np.tile(self.color * self.day, (c.n, 1)) * (0.8 + 0.3 * n)[:, None])


class OrbMat(Mat):
    """Glass ball with a crackling cyan core (Tesla)."""

    def __init__(self, core="#bffcff", rim="#3aa8ff", seed=81, amt=1.5):
        super().__init__(color=rim)
        self.core = col(core)
        self.rim = col(rim)
        self.seed = seed
        self.amt = amt

    def surface(self, c):
        facing = np.clip(c.nx * 0.0 + c.ny * 0.3 + c.nz * 0.95, 0, 1)
        arcs = smoothstep(0.06, 0.0, np.abs(fbm(c.lx * 0.18, c.ly * 0.18, c.lz * 0.18, 3, self.seed) - 0.5))
        alb = mix(self.rim * 0.5, self.core, facing ** 2 * 0.8)
        alb = mix(alb, col("#ffffff"), arcs * 0.9)
        em = mix(self.rim, self.core, facing) * (self.amt * (0.7 + 0.8 * arcs))[:, None]
        return dict(alb=alb, spec=np.full(c.n, 1.6, F32), shin=np.full(c.n, 90.0, F32), emis=em,
                    unlit=mix(self.rim, self.core, facing ** 2) * (0.55 + 0.4 * arcs)[:, None])


def iron(seed, color="#33302e", rust=0.3):
    return MetalMat(color=color, rust="#6b3a1f", rust_amt=rust, spec=0.7, shin=42.0, seed=seed)


def brass(seed):
    return MetalMat(color="#c79a3a", rust="#5d6b3a", rust_amt=0.15, spec=1.0, shin=60.0, seed=seed)


def copper(seed):
    return MetalMat(color="#c8703a", rust="#3a8a6a", rust_amt=0.25, spec=1.0, shin=55.0, seed=seed)


def red_cap(seed, span=40.0, freq=0.05, size=0.33, keep=0.2, gloss=0.6, damage=0):
    c = RED_CAP
    return CapMat(c[0], c[1], c[2], c[3], seed=seed, spot_freq=freq, spot_size=size, spot_keep=keep,
                  height_span=span, gloss=gloss, damage=damage)


def wood(seed, axis=1, width=8.0, colors=("#a8763e", "#9a6a36", "#b5824a"), damage=0):
    return BoardMat(colors=colors, width=width, axis=axis, seed=seed, damage=damage)


# =============================================================================
# Shared bits
# =============================================================================

def sandbag(pos, theta, mat, s=1.0):
    """One sandbag lying tangentially on a ring (theta = angle around, 0 = front)."""
    M = rot_y(theta)
    return P(lambda x, y, z: sd_box(x, y, z, 15.0 * s, 6.0 * s, 9.0 * s, 5.5 * s)
             + vnoise(x * 0.2, y * 0.2, z * 0.2, 7) * 1.2, mat, pos=pos, M=M)


def sandbag_ring(radius, y, n, mat, start=0.0, arc=2 * math.pi, s=1.0, skip_back=True):
    bags = []
    for i in range(n):
        th = start + arc * (i + 0.5) / n
        if skip_back and math.cos(th) < -0.55:
            continue
        bags.append(sandbag((radius * math.sin(th), y, radius * math.cos(th)), th, mat, s))
    return bags


def crate(pos, s, seed, M=None, shells=False):
    face = BoardMat(colors=("#c99a5a", "#bf8f50", "#d4a868"), width=s * 0.55, axis=0, seed=seed)
    frame_m = BoardMat(colors=("#7a5230", "#6c4a2c"), width=4.0, axis=1, seed=seed + 1)
    parts = [P(lambda x, y, z: sd_box(x, y - s * 0.7, z, s, s * 0.7, s * 0.8, 1.0), face, pos=pos, M=M)]

    def frame(x, y, z):
        yy = y - s * 0.7
        bx = np.maximum(np.abs(np.abs(x) - (s - 2.2)) - 2.2, np.maximum(np.abs(yy) - s * 0.7 - 0.5, np.abs(z) - s * 0.8 - 0.5))
        by = np.maximum(np.abs(np.abs(yy) - (s * 0.7 - 2.2)) - 2.2, np.maximum(np.abs(x) - s - 0.5, np.abs(z) - s * 0.8 - 0.5))
        return np.minimum(bx, by)
    parts.append(P(frame, frame_m, pos=pos, M=M))
    if shells:
        b = brass(seed + 3)
        tips = iron(seed + 4, "#46423e")
        for i in range(4):
            px = -s * 0.6 + i * s * 0.4
            parts.append(P(lambda x, y, z, px=px: sd_cyl(x - px, y - s * 1.4 - 4, z, 3.2, 5.0, 1.0), b, pos=pos, M=M))
            parts.append(P(lambda x, y, z, px=px: sd_sphere(x - px, y - s * 1.4 - 10, z, 3.0), tips, pos=pos, M=M))
    return parts


def spore_tank(pos, r, h, seed, level_frac=0.7, M=None):
    """Upright glass tank of spore goo with brass caps and a valve."""
    b = brass(seed)
    parts = [P(lambda x, y, z: sd_cyl(x, y - h / 2 - 3, z, r, h / 2, 2.0), SporeTankMat(level=h * level_frac + 3, seed=seed), pos=pos, M=M),
             P(lambda x, y, z: sd_cyl(x, y - 2.5, z, r + 2.0, 2.5, 1.0), b, pos=pos, M=M),
             P(lambda x, y, z: sd_cyl(x, y - h - 5.5, z, r + 2.0, 2.5, 1.0), b, pos=pos, M=M),
             P(lambda x, y, z: sd_cyl(x, y - h - 10, z, 2.2, 3.0, 0.6), b, pos=pos, M=M),
             P(lambda x, y, z: sd_torus(x, y - h - 13, z, 3.6, 1.2), iron(seed + 1), pos=pos, M=M)]
    for k in range(3):
        a = k * 2 * math.pi / 3 + 0.4
        parts.append(P(lambda x, y, z, a=a: sd_capsule(x, y, z, (r * math.sin(a), 4, r * math.cos(a)),
                                                         (r * math.sin(a), h + 4, r * math.cos(a)), 1.3), b, pos=pos, M=M))
    return parts


def muzzle_ring(x0, y, z, r, mat):
    """Brass ring around a barrel pointing +x, at x0."""
    return P(lambda px, py, pz: sd_torus(py - y, px - x0, pz - z, r, 1.6), mat)


# Bounding boxes only speed up the primary rays. Soft shadows and AO need true
# distances (a box distance makes penumbrae and contact shadows box-shaped), so
# the shadow/AO passes of the shared renderer run with the bounds switched off.
_EXACT = [0]  # nesting depth (the ground shadow calls the soft shadow)


class FastBound(Bound):
    def d(self, x, y, z):
        if _EXACT[0] > 0:
            return self.child.d(x, y, z)
        return super().d(x, y, z)


def _exact(fn):
    def wrapped(*a, **k):
        _EXACT[0] += 1
        try:
            return fn(*a, **k)
        finally:
            _EXACT[0] -= 1
    return wrapped


rb._soft_shadow = _exact(rb._soft_shadow)
rb._ao = _exact(rb._ao)
rb._ground_shadow = _exact(rb._ground_shadow)


def grouped(parts, bins=4, lo=(-220.0, -10.0, -200.0), hi=(220.0, 360.0, 200.0), step=8.0):
    """U(*parts), but sorted into `bins` slabs along x, each wrapped in a Bound with its
    bounding box: rays skip far-away groups (big speed-up for scenes with many parts).
    Each part's box comes from sampling its SDF on a grid (conservative: + one cell)."""
    parts = [p for p in parts if p is not None]
    if len(parts) < 8:
        return U(*parts)
    gx = np.arange(lo[0], hi[0] + step, step, dtype=F32)
    gy = np.arange(lo[1], hi[1] + step, step, dtype=F32)
    gz = np.arange(lo[2], hi[2] + step, step, dtype=F32)
    X, Y, Z = np.meshgrid(gx, gy, gz, indexing="ij")
    X, Y, Z = X.ravel(), Y.ravel(), Z.ravel()
    near = step * 0.9
    boxes = []
    for p in parts:
        d = p.d(X, Y, Z)
        m = d < near
        if not m.any():
            boxes.append(None)
            continue
        boxes.append((X[m].min() - step, X[m].max() + step, Y[m].min() - step, Y[m].max() + step, Z[m].min() - step, Z[m].max() + step))
    loose = [p for p, b in zip(parts, boxes) if b is None]
    items = sorted([(b, p) for p, b in zip(parts, boxes) if b is not None], key=lambda t: (t[0][0] + t[0][1]) / 2)
    groups = []
    n = len(items)
    for i in range(bins):
        chunk = items[i * n // bins:(i + 1) * n // bins]
        if not chunk:
            continue
        x0 = min(b[0] for b, _ in chunk)
        x1 = max(b[1] for b, _ in chunk)
        y0 = min(b[2] for b, _ in chunk)
        y1 = max(b[3] for b, _ in chunk)
        z0 = min(b[4] for b, _ in chunk)
        z1 = max(b[5] for b, _ in chunk)
        groups.append(FastBound(U(*[p for _, p in chunk]), rb.bbox(x0, x1, y0, y1, z0, z1), margin=4.0))
    return U(*(groups + loose))


# =============================================================================
# Spore Turret
# =============================================================================

def turret_base(level, head_proxy=False):
    with xform(scale=TURRET_SCALE):
        return _turret_base(level, head_proxy)


def _turret_base(level, head_proxy=False):
    seed = 1100 + level * 10
    parts = []
    bag = BurlapMat(seed=seed)
    ironm = iron(seed + 1)
    b = brass(seed + 2)
    if level == 1:
        stem = MushStemMat(seed=seed + 3, moss=16.0)
        parts.append(P(stem_profile_sdf(38.0, 35.0, 44.0, bulge=3.0), stem))
        parts.append(P(lambda x, y, z: sd_torus(x, y - 12, z, 39.5, 3.0), ironm))
        parts.append(P(lambda x, y, z: sd_torus(x, y - 38, z, 38.5, 3.0), ironm))
    else:
        plate = PlateMat(seed=seed + 3, radial=True, radius=38.0, cell=(30.0, 20.0), rust_amt=0.35 if level == 2 else 0.2,
                         paint=None if level == 2 else "#4a4440")
        parts.append(P(lambda x, y, z: sd_cyl(x, y - 22, z, 40.0, 22.0, 3.0), plate))
        parts.append(P(lambda x, y, z: sd_torus(x, y - 42, z, 39.0, 3.2), b if level == 3 else ironm))
        parts.append(P(lambda x, y, z: sd_torus(x, y - 4, z, 39.5, 3.0), ironm))
    # turntable
    parts.append(P(lambda x, y, z: sd_cyl(x, y - 46, z, 36.0, 3.0, 1.2), ironm))
    parts.append(P(lambda x, y, z: sd_torus(x, y - 49, z, 33.0, 2.4), b))
    # sandbags (and a stone foundation from Lv 3)
    if level == 3:
        parts.append(P(lambda x, y, z: sd_cyl(x, y - 6, z, 66.0, 6.0, 3.0), StoneMat(freq=0.09, seed=seed + 4, moss=0.3)))
        parts += sandbag_ring(57.0, 18.0, 12, bag)
        parts += sandbag_ring(53.0, 30.0, 11, bag, start=0.28)
    else:
        parts += sandbag_ring(56.0, 6.0, 12, bag)
        if level == 2:
            parts += sandbag_ring(52.0, 18.0, 11, bag, start=0.28)
    # side kit
    if level == 1:
        parts += crate((-58.0, 0.0, 26.0), 13.0, seed + 5, M=rot_y(0.5), shells=True)
    elif level == 2:
        parts += crate((-60.0, 0.0, 22.0), 13.0, seed + 5, M=rot_y(0.5), shells=True)
        parts += crate((60.0, 0.0, 18.0), 11.0, seed + 6, M=rot_y(-0.4))
    else:
        parts += spore_tank((-60.0, 12.0, 16.0), 12.0, 30.0, seed + 7)
        parts += crate((62.0, 12.0, 14.0), 11.0, seed + 6, M=rot_y(-0.4), shells=True)
        pipe = iron(seed + 8, "#2c2a28")
        parts.append(P(lambda x, y, z: sd_capsule(x, y, z, (-52, 40, 14), (-36, 40, 10), 2.6), pipe))
    if head_proxy:
        # A round stand-in for the (rotating) head so the ground shadow includes it.
        parts.append(P(lambda x, y, z: sd_ellipsoid(x, y - TURRET_PIVOT_Y - 20, z, 52.0, 32.0, 52.0), ironm))
    return grouped(parts, bins=3)


def turret_head(level, a):
    with xform(scale=TURRET_SCALE):
        return _turret_head(level, a)


def _turret_head(level, a):
    """Head at azimuth a (radians), pivot at (0, TURRET_PIVOT_Y, 0)."""
    seed = 1200 + level * 10
    parts = []
    ironm = iron(seed + 1, "#2e2b2a")
    dark = iron(seed + 2, "#1e1c1c", rust=0.1)
    b = brass(seed + 3)
    rx = (50.0, 54.0, 57.0)[level - 1]
    ry = (36.0, 38.0, 40.0)[level - 1]
    with xform(az_rot(a), (0.0, TURRET_PIVOT_Y, 0.0)):
        # collar + red spotted cap armour
        parts.append(P(lambda x, y, z: sd_cyl(x, y - 4, z, rx - 12.0, 5.0, 1.5), ironm))
        parts.append(P(cap_sdf(rx, ry, 10.0, 4.0, rz=rx * 0.95, round_=4.0), red_cap(seed, span=ry + 14, freq=0.04, size=0.38, keep=0.25), pos=(-2.0, 14.0, 0.0)))
        parts.append(P(lambda x, y, z: sd_torus(x + 2, y - 13, z / 0.95, rx - 1.5, 3.4), b if level >= 2 else ironm))
        if level >= 2:
            parts.append(P(lambda x, y, z: sd_torus(x + 2, y - 28, z / 0.95, rx * 0.84, 2.8), ironm))
        # visor plate with angry glowing eye slits, on the cap front above the barrel
        hy = 25.0
        xs = -2.0 + rx * math.sqrt(1 - (hy / ry) ** 2)
        tilt = math.atan2(hy / ry ** 2, (xs + 2.0) / rx ** 2)
        with xform(rot_z(tilt), (xs - 2.0, 14.0 + hy, 0.0)):
            parts.append(P(lambda x, y, z: sd_box(x, y, z, 4.0, 8.0, 21.0, 3.5), dark))
            for sz in (-1.0, 1.0):
                parts.append(P(lambda x, y, z: sd_box(x, y, z, 1.8, 2.3, 7.0, 1.2),
                               GlowMat("#fff0b0", "#ffb020", amt=1.5, day=0.85, seed=seed + 4),
                               pos=(3.8, 0.0, sz * 9.5), M=rot_x(sz * 0.5)))
        # barrels
        if level == 1:
            barrels = [(0.0, 22.0, 6.0, 108.0)]
        elif level == 2:
            barrels = [(-11.0, 22.0, 5.6, 112.0), (11.0, 22.0, 5.6, 112.0)]
        else:
            barrels = [(-24.0, 30.0, 5.4, 112.0), (24.0, 30.0, 5.4, 112.0)]
        for bz, by, br, bl in barrels:
            parts.append(P(along_x(lambda x, y, z, br=br, bl=bl: sd_cyl(x, y - (bl + 20) / 2, z, br, (bl - 20) / 2, 1.0)), ironm, pos=(0, by, bz)))
            parts.append(P(along_x(lambda x, y, z: sd_cyl(x, y - 62, z, br + 4.0, 20.0, 1.5)), JacketMat(seed=seed + 5), pos=(0, by, bz)))
            parts.append(P(along_x(lambda x, y, z, bl=bl: sd_cyl(x, y - bl + 3, z, br + 1.8, 4.0, 1.0)), dark, pos=(0, by, bz)))
            parts.append(muzzle_ring(bl - 9.0, by, bz, br + 1.0, b))
        if level == 3:
            # side pods for the MGs + a fat spore cannon in the middle
            for sz in (-1.0, 1.0):
                parts.append(P(lambda x, y, z: sd_box(x - 14, y - 30, z, 20.0, 10.0, 8.0, 3.5), PlateMat(seed=seed + 6, cell=(16, 12)), pos=(0, 0, sz * 24.0)))
            parts.append(P(along_x(lambda x, y, z: sd_cyl(x, y - 70, z, 10.5, 38.0, 2.0)), PlateMat(seed=seed + 7, radial=True, radius=10.0, cell=(10, 16), paint="#3e3a36"), pos=(0, 15.0, 0)))
            parts.append(P(along_x(lambda x, y, z: sd_cyl(x, y - 108, z, 13.0, 4.5, 1.5)), b, pos=(0, 15.0, 0)))
            parts.append(P(along_x(lambda x, y, z: sd_cyl(x, y - 112, z, 8.0, 1.2)), GlowMat("#c8ff7a", "#8aff3a", amt=1.0, day=0.4, seed=seed + 8), pos=(0, 15.0, 0)))
            parts += spore_tank((-rx * 0.8, 22.0, 0.0), 10.0, 24.0, seed + 9, M=rot_z(0.5))
        else:
            # ammo drum on the right side, belt feed into the gun
            dz = rx * 0.78
            parts.append(P(lambda x, y, z: sd_cyl(x, z, y, 16.0, 6.0, 2.0), b, pos=(-4.0, 28.0, dz), M=None))
            parts.append(P(lambda x, y, z: sd_cyl(x, z, y, 7.0, 7.0, 1.0), ironm, pos=(-4.0, 28.0, dz)))
            if level == 2:
                parts.append(P(lambda x, y, z: sd_cyl(x, z, y, 16.0, 6.0, 2.0), b, pos=(-4.0, 28.0, -dz)))
                parts += spore_tank((-rx * 0.85, 20.0, 0.0), 9.0, 20.0, seed + 9, M=rot_z(0.45))
    return grouped(parts)


def turret_full(level, a):
    return U(turret_base(level), turret_head(level, a))


# =============================================================================
# Puffball Mortar
# =============================================================================

def mortar_base(level, tube_proxy=False):
    with xform(scale=MORTAR_SCALE):
        return _mortar_base(level, tube_proxy)


def _mortar_base(level, tube_proxy=False):
    seed = 1500 + level * 10
    parts = []
    bag = BurlapMat(seed=seed)
    stone = StoneMat(freq=0.08, seed=seed + 1, moss=0.35)
    ironm = iron(seed + 2)
    # low ring wall (stone), open platform inside
    parts.append(P(lambda x, y, z: smax(sd_cyl(x, y - 11, z, 62.0, 11.0, 3.0), -sd_cyl(x, y - 16, z, 47.0, 12.0, 2.0), 2.0), stone))
    parts.append(P(lambda x, y, z: sd_cyl(x, y - 3, z, 48.0, 3.0, 1.0), wood(seed + 3, axis=0, width=10.0, colors=("#8a6038", "#7c5430", "#946a40"))))
    parts += sandbag_ring(60.0, 26.0, 13, bag)
    if level >= 2:
        parts.append(P(lambda x, y, z: sd_torus(x, y - 21, z, 62.5, 2.6), ironm))
        parts += crate((70.0, 0.0, 6.0), 12.0, seed + 4, M=rot_y(-0.35), shells=True)
    if level == 3:
        parts += spore_tank((-68.0, 0.0, 12.0), 11.0, 28.0, seed + 5)
        parts += sandbag_ring(57.0, 38.0, 12, bag, start=0.25)
    else:
        parts += crate((-70.0, 0.0, 10.0), 12.0, seed + 6, M=rot_y(0.4), shells=True)
    if tube_proxy:
        parts.append(P(lambda x, y, z: sd_ellipsoid(x, y - 46, z, 24.0, 40.0, 24.0), ironm))
    return grouped(parts)


def mortar_tube(level, a):
    with xform(scale=MORTAR_SCALE):
        return _mortar_tube(level, a)


def _mortar_tube(level, a):
    seed = 1600 + level * 10
    parts = []
    ironm = iron(seed + 1, "#2f2c2b")
    dark = iron(seed + 2, "#1c1a1a", rust=0.1)
    b = brass(seed + 3)
    r = (13.0, 14.5, 12.5)[level - 1]
    ln = (64.0, 70.0, 70.0)[level - 1]
    tubes = [0.0] if level < 3 else [-15.0, 15.0]
    with xform(az_rot(a), (0.0, MORTAR_PIVOT_Y, 0.0)):
        # turning base plate + cradle
        parts.append(P(lambda x, y, z: sd_cyl(x, y + 6, z, 30.0, 4.0, 1.5), PlateMat(seed=seed + 4, radial=True, radius=30.0, cell=(24.0, 12.0))))
        parts.append(P(lambda x, y, z: sd_cyl(x, y + 1, z, 22.0, 2.0, 1.0), b))
        for tz in tubes:
            for side in (-1.0, 1.0):
                parts.append(P(lambda x, y, z: sd_box(x, y - 9, z, 9.0, 11.0, 2.2, 1.0), ironm, pos=(-4.0, 0.0, tz + side * (r + 3.0))))
            # the tube: elevated toward +x, breech at the pivot
            with xform(rot_z(-(math.pi / 2 - MORTAR_ELEV)), (-6.0, 10.0, tz)):
                bore = Mat(color="#0e0b09", spec=0.0)
                parts.append(Sub(P(lambda x, y, z: sd_cone(x, y - ln * 0.5, z, ln * 0.5, r + 2.0, r), ironm),
                                 P(lambda x, y, z: sd_cyl(x, y - ln, z, r - 3.0, 12.0), bore), k=1.0))
                # (satin brass: a polished face blows out to white when it looks at you)
                rim = MetalMat(color="#b98c34", rust="#5d6b3a", rust_amt=0.25, spec=0.35, shin=18.0, seed=seed + 6)
                parts.append(Sub(P(lambda x, y, z: sd_cyl(x, y - ln - 2, z, r + 3.5, 5.0, 1.5), rim),
                                 P(lambda x, y, z: sd_cyl(x, y - ln - 4, z, r - 3.0, 8.0), bore), k=1.0))
                parts.append(P(lambda x, y, z: sd_torus(x, y - ln * 0.45, z, r + 2.0, 2.2), b))
                parts.append(P(lambda x, y, z: sd_sphere(x, y + 2, z, r + 3.0), dark))
                if level >= 2:
                    # red cap hood near the muzzle (mushroom flavour)
                    parts.append(P(cap_sdf(r + 9.0, 9.0, 3.0, 2.0, round_=2.0), red_cap(seed + 5, span=12.0, freq=0.12, size=0.36), pos=(0, ln * 0.7, 0)))
            # bipod from the tube's middle to the plate front
            mid = (-6.0 + math.cos(MORTAR_ELEV) * ln * 0.55, 10.0 + math.sin(MORTAR_ELEV) * ln * 0.55, tz)
            for side in (-1.0, 1.0):
                parts.append(P(lambda x, y, z, side=side, mid=mid: sd_capsule(x, y, z, mid, (mid[0] + 10.0, -4.0, tz + side * 14.0), 2.0), ironm))
    return grouped(parts)


# =============================================================================
# Spike Barricade
# =============================================================================

def barricade(level, dmg=0, wreck=False):
    with xform(scale=BARRICADE_SCALE):
        return _barricade(level, dmg, wreck)


def _barricade(level, dmg=0, wreck=False):
    seed = 1700 + level * 10 + dmg
    parts = []
    rng = np.random.default_rng(seed)
    log = BarkMat(seed=seed, moss=0.15)
    stake_wood = wood(seed + 1, axis=1, width=6.0, colors=("#b98a52", "#a87a46", "#c49660"), damage=dmg)
    plank = wood(seed + 2, axis=1, width=13.0, colors=("#8f6236", "#80582f", "#9c6c3c"), damage=dmg)
    spike = MetalMat(color="#8c9096", rust="#6b3a1f", rust_amt=0.2 if level == 2 else 0.1, spec=1.1, shin=70.0, seed=seed + 3)
    ironm = iron(seed + 4)
    rope = NoiseMat("#d8c89a", "#a8966a", freq=0.6, bump=0.6, bump_freq=1.2)
    bag = BurlapMat(seed=seed + 5)
    half = 112.0
    if wreck:
        # collapsed: scattered stakes, a broken log, spilled sandbags, scorch
        for i in range(9):
            x0 = rng.uniform(-half, half)
            z0 = rng.uniform(-14, 22)
            ang = rng.uniform(0, math.pi)
            ln = rng.uniform(22, 46)
            a_ = (x0 - math.cos(ang) * ln / 2, 5.0, z0 - math.sin(ang) * ln / 2)
            b_ = (x0 + math.cos(ang) * ln / 2, 5.0 + rng.uniform(0, 8), z0 + math.sin(ang) * ln / 2)
            parts.append(P(lambda x, y, z, a_=a_, b_=b_: sd_capsule(x, y, z, a_, b_, 4.5), stake_wood))
        parts.append(P(lambda x, y, z: sd_capsule(x, y, z, (-70, 8, -4), (-6, 8, 6), 8.0), log))
        parts.append(P(lambda x, y, z: sd_capsule(x, y, z, (10, 8, 2), (60, 14, -10), 8.0), log))
        for i in range(5):
            px = rng.uniform(-90, 90)
            parts.append(sandbag((px, 5.0, rng.uniform(4, 24)), rng.uniform(-0.6, 0.6), bag))
        if level >= 2:
            for i in range(4):
                parts.append(P(lambda x, y, z, i=i: sd_cone(x, y - 6, z, 7.0, 3.5, 0.4), spike,
                               pos=(rng.uniform(-90, 90), 3.0, rng.uniform(0, 26)), M=rot_z(rng.uniform(1.1, 2.0))))
        scorch = NoiseMat("#2a221c", "#3e3226", freq=0.05, bump=0.3)
        parts.append(P(lambda x, y, z: sd_ellipsoid(x, y, z, half * 0.95, 2.0, 34.0), scorch, pos=(0, -0.8, 6.0)))
        return grouped(parts)
    # back palisade of sharpened logs
    n_pl = 17
    pal_z = -16.0
    tip_wood = wood(seed + 12, axis=1, width=4.0, colors=("#d9b07a", "#cba068"), damage=dmg)
    for i in range(n_pl):
        px = -half + (i + 0.5) * (2 * half / n_pl)
        h = 64.0 + rng.uniform(-6, 8)
        snapped = dmg and rng.uniform() < 0.35
        if snapped:
            h *= rng.uniform(0.4, 0.62)
        tilt = rng.uniform(-0.06, 0.06)
        r = 6.6
        M = rot_z(tilt) @ rot_x(rng.uniform(-0.05, 0.05))
        parts.append(P(lambda x, y, z, h=h, r=r: sd_cyl(x, y - (h - 12.0) / 2, z, r, (h - 12.0) / 2, 1.0), log, pos=(px, 0.0, pal_z), M=M))
        if snapped:
            parts.append(P(lambda x, y, z, h=h, r=r: sd_cyl(x, y - (h - 12.0), z, r - 0.6, 1.2, 0.5) + vnoise(x * 0.6, z * 0.6, 0.0, 9) * 2.0,
                           RingsMat(r, seed + 20 + i), pos=(px, 0.0, pal_z), M=M))
        else:
            parts.append(P(lambda x, y, z, h=h, r=r: sd_cone(x, y - (h - 6.0), z, 6.0, r, 0.6), tip_wood, pos=(px, 0.0, pal_z), M=M))
            if level == 3:
                parts.append(P(lambda x, y, z, h=h: sd_cone(x, y - h - 4.0, z, 6.0, 2.6, 0.2), spike, pos=(px, 0.0, pal_z), M=M))
        if level >= 2:
            parts.append(P(lambda x, y, z: sd_torus(x, y - 30.0, z, r + 0.6, 1.3), ironm, pos=(px, 0.0, pal_z), M=M))
    # rails lashed across the palisade
    rail = wood(seed + 6, axis=0, width=6.0, damage=dmg)
    parts.append(P(along_x(lambda x, y, z: sd_cyl(x, y, z, 3.4, half + 2.0, 1.0)), rail, pos=(0, 18.0, pal_z + 7.5)))
    parts.append(P(along_x(lambda x, y, z: sd_cyl(x, y, z, 3.4, half + 2.0, 1.0)), rail, pos=(0, 40.0, pal_z + 7.5)))
    if level == 3:
        parts.append(P(lambda x, y, z: sd_box(x, y - 11, z, half + 8, 11.0, 9.0, 3.0), StoneMat(freq=0.1, seed=seed + 9, moss=0.3),
                       pos=(0, 0, pal_z + 4.0)))
    # front: a log beam on X-crossed sharpened stakes (cheval de frise) + forward spikes
    beam_y, beam_z = 24.0, 14.0
    parts.append(P(along_x(lambda x, y, z: sd_cyl(x, y, z, 8.5, half - 6.0, 2.0)), log, pos=(0, beam_y, beam_z)))
    parts.append(P(along_x(lambda x, y, z: sd_cyl(x, y - (half - 5.0), z, 7.5, 0.8)), RingsMat(7.5, seed + 7), pos=(0, beam_y, beam_z)))
    parts.append(P(along_x(lambda x, y, z: sd_cyl(x, y + (half - 5.0), z, 7.5, 0.8)), RingsMat(7.5, seed + 8), pos=(0, beam_y, beam_z)))
    n_x = 5
    lean = rot_x(0.3)  # tops lean toward the viewer (the attackers)
    tipm = spike if level >= 2 else tip_wood
    tl = 7.0 if level >= 2 else 6.0
    for i in range(n_x):
        px = -half + 20.0 + i * (2 * half - 40.0) / (n_x - 1)
        c0 = np.array([px, beam_y, beam_z])
        for sgn in (1.0, -1.0):
            broken = dmg and rng.uniform() < 0.4
            ln = 84.0 * (rng.uniform(0.45, 0.62) if broken else 1.0)
            d = lean @ np.array([sgn * math.sin(0.6), math.cos(0.6), 0.0])
            a_ = c0 - d * 34.0
            b_ = a_ + d * ln
            parts.append(P(lambda x, y, z, a_=tuple(a_), b_=tuple(b_): sd_capsule(x, y, z, a_, b_, 4.4), stake_wood))
            if not broken:
                parts.append(P(lambda x, y, z: sd_cone(x, y - tl, z, tl, 4.6, 0.3), tipm, pos=tuple(b_), M=align_y(d)))
        parts.append(P(lambda x, y, z: sd_torus(x, y, z, 6.2, 1.7), rope, pos=tuple(c0 + np.array([0, 0, 5.0])), M=rot_x(math.pi / 2 + 0.3)))
    # forward spikes between the crosses, pointing out and up at the attackers
    for i in range(n_x - 1):
        px = -half + 20.0 + (i + 0.5) * (2 * half - 40.0) / (n_x - 1)
        for k, (dy, ang) in enumerate(((4.0, 0.55), (-4.0, 0.2))):
            if dmg and rng.uniform() < 0.35:
                continue
            d = np.array([rng.uniform(-0.15, 0.15), math.sin(ang), math.cos(ang)])
            d /= np.linalg.norm(d)
            a_ = np.array([px + (k - 0.5) * 8.0, beam_y + dy, beam_z])
            b_ = a_ + d * 30.0
            parts.append(P(lambda x, y, z, a_=tuple(a_), b_=tuple(b_): sd_capsule(x, y, z, a_, b_, 3.4), stake_wood))
            parts.append(P(lambda x, y, z: sd_cone(x, y - tl * 0.8, z, tl * 0.8, 3.6, 0.3), tipm, pos=tuple(b_), M=align_y(d)))
    if level >= 2:
        for i in range(4):
            bx = -half + 26.0 + i * (2 * half - 52.0) / 3
            parts.append(P(lambda x, y, z, bx=bx: sd_torus(y - beam_y, x - bx, z - beam_z, 9.0, 1.5), ironm))
        for i in range(6):
            px = -half + 18.0 + i * (2 * half - 36.0) / 5
            if dmg and i in (1, 4):
                continue
            parts.append(sandbag((px, 6.0, 34.0), 0.0, bag, s=0.95))
    if level == 3:
        for sx in (-56.0, 56.0):
            parts.append(P(cap_sdf(24.0, 17.0, 4.0, 2.0, rz=9.0, round_=2.0), red_cap(seed + 10, span=17.0, freq=0.1, size=0.38),
                           pos=(sx, beam_y + 6.0, beam_z + 8.0), M=rot_x(1.2)))
            parts.append(P(lambda x, y, z: sd_sphere(x, y, z, 3.6), brass(seed + 11), pos=(sx, beam_y + 7.0, beam_z + 19.0)))
    if dmg:
        # a couple of blue raider bolts stuck in the wood
        for i in range(3):
            px = rng.uniform(-half * 0.8, half * 0.8)
            a_ = (px, rng.uniform(26, 48), pal_z + 6.0)
            b_ = (px + rng.uniform(10, 16), a_[1] + rng.uniform(-2, 3), pal_z + 24.0)
            parts.append(P(lambda x, y, z, a_=a_, b_=b_: sd_capsule(x, y, z, a_, b_, 1.2), wood(seed + 30, width=3.0)))
            parts.append(P(lambda x, y, z, b_=b_: sd_ellipsoid(x - b_[0], y - b_[1], z - b_[2], 2.6, 4.0, 1.0),
                           NoiseMat("#2a5be0", "#4a78ef", freq=0.3)))
    return grouped(parts)


# =============================================================================
# Tesla Shroom
# =============================================================================

def tesla(level):
    with xform(scale=TESLA_SCALE):
        scene, orb_y = _tesla(level)
    return scene, orb_y * TESLA_SCALE


def _tesla(level):
    seed = 1900 + level * 10
    parts = []
    stone = StoneMat(freq=0.09, seed=seed, moss=0.3)
    stem = MushStemMat(color="#efe2d0", dark="#c4b0a0", seed=seed + 1, moss=14.0)
    cop = copper(seed + 2)
    b = brass(seed + 3)
    ironm = iron(seed + 4)
    coil_glow = GlowMat("#9ff8ff", "#38c8ff", amt=1.1, day=0.25, seed=seed + 5)
    h = (118.0, 132.0, 146.0)[level - 1]
    capr = (40.0, 44.0, 48.0)[level - 1]
    # plinth
    parts.append(P(lambda x, y, z: sd_cyl(x, y - 7, z, 44.0, 7.0, 3.0), stone))
    parts.append(P(lambda x, y, z: sd_cyl(x, y - 16, z, 34.0, 3.0, 1.2), PlateMat(seed=seed + 6, radial=True, radius=34.0, cell=(26.0, 10.0))))
    # mushroom stem
    parts.append(P(stem_profile_sdf(20.0, 15.0, h, bulge=3.0), stem, pos=(0, 16.0, 0)))

    # copper coil (helix) around the stem
    turns = (5.0, 6.0, 7.0)[level - 1]
    y0, y1 = 30.0, 16.0 + h - 18.0

    def coil(x, y, z):
        pitch = (y1 - y0) / turns
        t = np.clip((y - y0) / (y1 - y0), 0, 1)
        rr = 22.0 - 5.0 * t
        ang = np.arctan2(z, x)
        along = y - y0 - ang / (2 * np.pi) * pitch
        along = ((along + pitch / 2) % pitch) - pitch / 2
        radial = np.sqrt(x * x + z * z) - rr
        d = np.sqrt(radial * radial + (along * 0.92) ** 2) - 3.0
        return np.maximum(d, np.maximum(y0 - y, y - y1))
    parts.append(P(coil, cop))
    parts.append(P(lambda x, y, z: sd_torus(x, y - y0, z, 22.5, 3.2), b))
    parts.append(P(lambda x, y, z: sd_torus(x, y - y1, z, 18.0, 3.0), b))
    # glowing cap with bright spots
    cy = 16.0 + h
    capm = CapMat(TESLA_CAP[0], TESLA_CAP[1], TESLA_CAP[2], TESLA_CAP[3], seed=seed + 7, spot_freq=0.07, spot_size=0.34,
                  spot_keep=0.15, height_span=30.0, gloss=0.8)
    parts.append(P(cap_sdf(capr, 26.0, 8.0, 4.0, round_=4.0), capm, pos=(0, cy, 0)))
    parts.append(P(lambda x, y, z: sd_torus(x, y - cy + 2, z, capr - 2.0, 2.4), coil_glow))
    # rod + orb
    orb_y = cy + 26.0 + (16.0, 18.0, 20.0)[level - 1]
    orb_r = (11.0, 12.5, 14.0)[level - 1]
    parts.append(P(lambda x, y, z: sd_cyl(x, y - (cy + 22.0 + orb_y) / 2, z, 3.2, (orb_y - cy - 22.0) / 2, 1.0), b))
    parts.append(P(lambda x, y, z: sd_sphere(x, y - orb_y, z, orb_r), OrbMat(seed=seed + 8)))
    parts.append(P(lambda x, y, z: sd_torus(x, y - orb_y + orb_r * 0.55, z, orb_r * 0.85, 1.8), b))
    if level == 3:
        parts.append(P(lambda x, y, z: sd_torus(x, (y - orb_y) * 0.7 + x * 0.25, z, orb_r + 9.0, 2.0), cop))
    # side lightning rods (Lv 2+) and capacitor jars
    rods = [] if level == 1 else ([(-1.0, 0.0)] if level == 2 else [(-1.0, 0.0), (1.0, 0.0)])
    rod_tips = []
    for sx, _ in rods:
        base = (sx * 30.0, 18.0, -6.0)
        tip = (sx * 40.0, 16.0 + h * 0.72, -10.0)
        parts.append(P(lambda x, y, z, base=base, tip=tip: sd_capsule(x, y, z, base, tip, 2.4), cop))
        parts.append(P(lambda x, y, z, tip=tip: sd_sphere(x - tip[0], y - tip[1] - 4, z - tip[2], 5.5), OrbMat(seed=seed + 9, amt=1.0)))
        rod_tips.append(tip)
    parts += spore_tank((34.0, 16.0, 18.0), 8.5, 20.0, seed + 10, level_frac=0.75)
    if level >= 2:
        parts += spore_tank((-34.0, 16.0, 20.0), 8.5, 20.0, seed + 11, level_frac=0.6)
    parts.append(P(lambda x, y, z: sd_capsule(x, y, z, (26, 40, 16), (16, 52, 8), 2.0), ironm))
    return grouped(parts, bins=3), orb_y


# =============================================================================
# Small fx sprites (2D, numpy/PIL)
# =============================================================================

def fx_muzzle_flash(size=96):
    """Star-shaped additive flash, pointing right (+x), centre at (size*0.3, size/2)."""
    W, H = size, size // 2 + 8
    yy, xx = np.mgrid[0:H, 0:W].astype(F32)
    cx, cy = W * 0.22, H / 2
    dx, dy = xx - cx, yy - cy
    r = np.sqrt(dx * dx + dy * dy) + 1e-6
    ang = np.arctan2(dy, dx)
    # forward cone + 4 side spikes
    fwd = np.exp(-(dy / (2.5 + dx.clip(0) * 0.18)) ** 2) * np.exp(-np.maximum(dx, 0) / (W * 0.42)) * (dx > -4)
    spikes = np.zeros_like(r)
    for a0, ln in ((0.9, 0.36), (-0.9, 0.36), (2.3, 0.16), (-2.3, 0.16), (0.42, 0.5), (-0.42, 0.5)):
        da = np.angle(np.exp(1j * (ang - a0)))
        spikes = np.maximum(spikes, np.exp(-(da / 0.08) ** 2) * np.exp(-r / (W * ln)))
    core = np.exp(-(r / (W * 0.07)) ** 2)
    a = np.clip(fwd * 1.1 + spikes * 0.9 + core * 1.2, 0, 1)
    hot = np.clip(core * 1.5 + fwd * 0.6, 0, 1)
    rgb = np.stack([np.ones_like(a), 0.72 + 0.28 * hot, 0.28 + 0.7 * hot], -1)
    img = np.zeros((H, W, 4), np.uint8)
    img[..., :3] = np.clip(rgb * 255, 0, 255).astype(np.uint8)
    img[..., 3] = np.clip(a * 255, 0, 255).astype(np.uint8)
    return Image.fromarray(img)


def fx_spark_bolt(w=128, h=32):
    """Soft glowing streak for lightning (Line2D texture: along x, glow across y)."""
    yy, xx = np.mgrid[0:h, 0:w].astype(F32)
    d = np.abs(yy - (h - 1) / 2) / (h / 2)
    a = np.exp(-(d / 0.18) ** 2) + 0.45 * np.exp(-(d / 0.55) ** 2)
    a = np.clip(a, 0, 1)
    core = np.exp(-(d / 0.12) ** 2)
    rgb = np.stack([0.55 + 0.45 * core, 0.9 + 0.1 * core, np.ones_like(core)], -1)
    img = np.zeros((h, w, 4), np.uint8)
    img[..., :3] = np.clip(rgb * 255, 0, 255).astype(np.uint8)
    img[..., 3] = np.clip(a * 255, 0, 255).astype(np.uint8)
    return Image.fromarray(img)


def render_shell():
    new_scene()
    ironm = iron(2001, "#2c2a2a", rust=0.2)
    parts = [P(lambda x, y, z: sd_ellipsoid(x, y, z, 9.0, 12.0, 9.0), ironm),
             P(lambda x, y, z: sd_torus(x, y + 1, z, 9.0, 1.6), red_cap(2002, span=10.0)),
             P(lambda x, y, z: sd_cyl(x, y - 13, z, 3.0, 2.0, 0.6), brass(2003)),
             P(lambda x, y, z: sd_sphere(x, y - 16.5, z, 2.4), GlowMat("#ffe080", "#ff9a20", amt=1.6, day=1.0))]
    cam = Cam(48, 56, (24, 30), tilt=TILT)
    res = render(U(*parts), cam, bounds=(-14, 14, -16, 22, -14, 14), ground=False, ground_shadow=False, outline=1.6)
    return Image.fromarray(res.rgba)


def render_casing():
    new_scene()
    parts = [P(along_x(lambda x, y, z: sd_cyl(x, y, z, 2.2, 5.5, 0.6)), brass(2010))]
    cam = Cam(20, 12, (10, 7), tilt=TILT)
    res = render(U(*parts), cam, bounds=(-8, 8, -4, 4, -4, 4), ground=False, ground_shadow=False, outline=1.0, ink=0.0)
    return Image.fromarray(res.rgba)


# =============================================================================
# Render jobs
# =============================================================================

def _project(cam, p):
    """3D point -> canvas pixel."""
    return cam.project(p[0], p[1], p[2])


def _base_render(scene_fn, proxy_fn, W, H, base_off, bounds, shadow_pad, **kw):
    """Renders a base (no shadow) + its ground shadow (with a proxy for moving parts)."""
    new_scene()
    cam = Cam(W, H, (W / 2, H - base_off), tilt=TILT)
    res = render(scene_fn(), cam, bounds=bounds, ground_shadow=False, **kw)
    new_scene()
    proxy = proxy_fn()
    Lw = cam.view_to_world(rb.KEY_DIR_VIEW)
    res.shadow = rb._ground_shadow(proxy, cam, Lw, shadow_pad, center=(0.0, base_off), strength=0.5, contact=0.7, reach=40.0,
                                   cast_falloff=120.0)
    return res, cam


def job_turret_base(level):
    return _base_render(lambda: turret_base(level), lambda: turret_base(level, head_proxy=True), 320, 220, TURRET_BASE_OFF,
                        (-130, 130, -4, 160, -120, 120), (260, 160))


def job_mortar_base(level):
    return _base_render(lambda: mortar_base(level), lambda: mortar_base(level, tube_proxy=True), 340, 200, MORTAR_BASE_OFF,
                        (-140, 140, -4, 120, -120, 120), (260, 160))


def job_barricade(level, dmg, wreck):
    new_scene()
    W, H = 320, 170
    cam = Cam(W, H, (W / 2, H - BARRICADE_BASE_OFF), tilt=TILT)
    res = render(barricade(level, dmg, wreck), cam, bounds=(-160, 160, -4, 120, -70, 70), shadow_pad=(240, 110),
                 shadow_center=(0.0, BARRICADE_BASE_OFF), shadow_strength=0.42, contact=0.6, contact_reach=36.0, cast_falloff=90.0)
    return res, cam


def job_tesla(level):
    new_scene()
    W, H = 240, 360
    cam = Cam(W, H, (W / 2, H - TESLA_BASE_OFF), tilt=TILT)
    scene, orb_y = tesla(level)
    res = render(scene, cam, bounds=(-90, 90, -4, 290, -80, 80), shadow_pad=(210, 150), shadow_center=(0.0, TESLA_BASE_OFF),
                 shadow_strength=0.42, contact=0.65, contact_reach=40.0, cast_falloff=110.0)
    res.orb = _project(cam, (0.0, orb_y, 0.0))
    return res, cam


def job_head(level, k):
    new_scene()
    W, H = 360, 280
    cam = Cam(W, H, (W / 2, H - TURRET_BASE_OFF), tilt=TILT)
    a = 2 * math.pi * k / HEAD_FRAMES
    res = render(turret_head(level, a), cam, bounds=(-170, 170, 30, 180, -170, 170), ground=False, ground_shadow=False)
    return res, cam


def job_tube(level, k):
    new_scene()
    W, H = 320, 240
    cam = Cam(W, H, (W / 2, H - MORTAR_BASE_OFF), tilt=TILT)
    a = 2 * math.pi * k / MORTAR_FRAMES
    res = render(mortar_tube(level, a), cam, bounds=(-140, 140, 0, 160, -140, 140), ground=False, ground_shadow=False)
    return res, cam


def job_icon(name):
    """Menu portrait: the whole defense (Lv 1), centred on a square canvas."""
    new_scene()
    if name == "spore_turret":
        W, H, off = 380, 380, 90
        cam = Cam(W, H, (W / 2, H - off), tilt=TILT)
        scene = turret_full(1, math.radians(28))
        b = (-170, 170, -4, 180, -150, 170)
    elif name == "mortar":
        W, H, off = 380, 380, 110
        cam = Cam(W, H, (W / 2, H - off), tilt=TILT)
        scene = U(mortar_base(1), mortar_tube(1, math.radians(20)))
        b = (-150, 150, -4, 170, -130, 130)
    elif name == "barricade":
        W, H, off = 380, 380, 130
        cam = Cam(W, H, (W / 2, H - off), tilt=TILT)
        scene = barricade(1)
        b = (-160, 160, -4, 120, -70, 70)
    else:
        W, H, off = 380, 380, 30
        cam = Cam(W, H, (W / 2, H - off), tilt=TILT)
        scene, _ = tesla(1)
        b = (-90, 90, -4, 290, -80, 80)
    res = render(scene, cam, bounds=b, shadow_pad=(220, 150), shadow_center=(0.0, 0.0), shadow_strength=0.4, contact=0.6)
    return res, cam


def _task(job):
    kind = job[0]
    t0 = time.time()
    if kind == "turret_base":
        res, cam = job_turret_base(job[1])
    elif kind == "mortar_base":
        res, cam = job_mortar_base(job[1])
    elif kind == "barricade":
        res, cam = job_barricade(*job[1:])
    elif kind == "tesla":
        res, cam = job_tesla(job[1])
    elif kind == "head":
        res, cam = job_head(*job[1:])
    elif kind == "tube":
        res, cam = job_tube(*job[1:])
    elif kind == "icon":
        res, cam = job_icon(job[1])
    else:
        raise ValueError(kind)
    out = dict(job=job, rgba=res.rgba, glow=res.glow, shadow=res.shadow, anchor=(cam.ax, cam.ay), size=(cam.w, cam.h),
               orb=getattr(res, "orb", None), secs=time.time() - t0)
    return out


def all_jobs():
    jobs = []
    for lv in (1, 2, 3):
        jobs.append(("turret_base", lv))
        jobs.append(("mortar_base", lv))
        jobs.append(("tesla", lv))
        jobs.append(("barricade", lv, 0, False))
        jobs.append(("barricade", lv, 1, False))
    jobs.append(("barricade", 1, 1, True))
    for name in ("spore_turret", "mortar", "barricade", "tesla_shroom"):
        jobs.append(("icon", name))
    for lv in (1, 2, 3):
        for k in range(HEAD_FRAMES):
            jobs.append(("head", lv, k))
        for k in range(MORTAR_FRAMES):
            jobs.append(("tube", lv, k))
    return jobs


def job_name(job):
    return "_".join(str(j) for j in job)


# =============================================================================
# Writing the files
# =============================================================================

def _img(a):
    return Image.fromarray(a) if a is not None else None


def write_base(r, name, glow=True):
    """Bottom-centre anchored sprite (canvas bottom = node origin) + centred shadow + glow."""
    img, box = crop_bottom_anchored(_img(r["rgba"]))
    paths = [save(img, os.path.join(OUT_HD, name + ".png"))]
    if glow and r["glow"] is not None:
        g, _ = crop_bottom_anchored(_img(r["glow"]), box=box)
        paths.append(save(g, os.path.join(OUT_HD, name + "_glow.png")))
    if r["shadow"] is not None:
        paths.append(save(crop_centered(_img(r["shadow"]), margin=2), os.path.join(OUT_HD, name + "_shadow.png")))
    return paths, box


def write_sheet(results, name, frames):
    """Frames in one row, all cropped to the union box. Returns (frame w, h, offset from the node origin)."""
    results = sorted(results, key=lambda r: r["job"][2])
    alpha = np.zeros_like(results[0]["rgba"][..., 3], np.int32)
    for r in results:
        alpha = np.maximum(alpha, r["rgba"][..., 3])
        if r["glow"] is not None:
            alpha = np.maximum(alpha, r["glow"][..., 3])
    ys, xs = np.nonzero(alpha > 2)
    m = 2
    x0, x1 = int(xs.min()) - m, int(xs.max()) + 1 + m
    y0, y1 = int(ys.min()) - m, int(ys.max()) + 1 + m
    fw, fh = x1 - x0, y1 - y0
    sheet = Image.new("RGBA", (fw * frames, fh), (0, 0, 0, 0))
    glow = Image.new("RGBA", (fw * frames, fh), (0, 0, 0, 0))
    has_glow = False
    for i, r in enumerate(results):
        sheet.alpha_composite(_img(r["rgba"]).crop((x0, y0, x1, y1)), (i * fw, 0))
        if r["glow"] is not None:
            has_glow = True
            glow.alpha_composite(_img(r["glow"]).crop((x0, y0, x1, y1)), (i * fw, 0))
    save(sheet, os.path.join(OUT_HD, name + ".png"))
    if has_glow:
        save(glow, os.path.join(OUT_HD, name + "_glow.png"))
    W, H = results[0]["size"]
    # node origin = canvas (W/2, H): the base sprites keep the canvas bottom row.
    return fw, fh, (x0 - W / 2, y0 - H)


def write_icon(r, name):
    """Square menu portrait, shadow baked in, transparent border."""
    base = rb.bake_shadow(r["rgba"], r["shadow"], _CamLike(r))
    a = np.array(base)[..., 3]
    ys, xs = np.nonzero(a > 2)
    box = (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)
    img = base.crop(box)
    side = max(img.width, img.height) + 12
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.alpha_composite(img, ((side - img.width) // 2, (side - img.height) // 2))
    sq = sq.resize((256, 256), Image.LANCZOS)
    return save(sq, os.path.join(OUT, name + ".png"))


class _CamLike:
    def __init__(self, r):
        self.ax, self.ay = r["anchor"]
        self.w, self.h = r["size"]


def head_muzzles(level):
    """Muzzle points (world px from the node origin) per barrel, per frame."""
    if level == 1:
        barrels = [(108.0, 22.0, 0.0)]
    elif level == 2:
        barrels = [(112.0, 22.0, -11.0), (112.0, 22.0, 11.0)]
    else:
        barrels = [(112.0, 30.0, -24.0), (112.0, 30.0, 24.0), (113.0, 15.0, 0.0)]  # MG, MG, cannon
    out = []
    for bx, by, bz in barrels:
        pts = []
        for k in range(HEAD_FRAMES):
            a = 2 * math.pi * k / HEAD_FRAMES
            R = az_rot(a)
            p = TURRET_SCALE * (R @ np.array([bx, by, bz]) + np.array([0.0, TURRET_PIVOT_Y, 0.0]))
            sx, sy = p[0], -(p[1] * C_T - p[2] * S_T) - TURRET_BASE_OFF
            pts.append((round(sx / 2, 1), round(sy / 2, 1)))
        out.append(pts)
    return out


def tube_muzzles(level):
    ln = (64.0, 70.0, 70.0)[level - 1]
    tubes = [0.0] if level < 3 else [-15.0, 15.0]
    out = []
    for tz in tubes:
        pts = []
        # muzzle centre in tube space: (0, ln + 4, 0) -> tilted frame -> pivot frame
        Rt = rot_z(-(math.pi / 2 - MORTAR_ELEV))
        local = Rt @ np.array([0.0, ln + 4.0, 0.0]) + np.array([-6.0, 10.0, tz])
        for k in range(MORTAR_FRAMES):
            a = 2 * math.pi * k / MORTAR_FRAMES
            p = MORTAR_SCALE * (az_rot(a) @ local + np.array([0.0, MORTAR_PIVOT_Y, 0.0]))
            sx, sy = p[0], -(p[1] * C_T - p[2] * S_T) - MORTAR_BASE_OFF
            pts.append((round(sx / 2, 1), round(sy / 2, 1)))
        out.append(pts)
    return out


def _v(p):
    return "Vector2(%g, %g)" % (p[0], p[1])


def write_art_gd(meta):
    lines = ["# BEGIN GENERATED (tools/render_defenses.py)",
             "const TILT_SIN := %.4f" % S_T,
             "const HEAD_FRAMES := %d" % HEAD_FRAMES,
             "const MORTAR_FRAMES := %d" % MORTAR_FRAMES]
    for key in ("HEAD", "TUBE"):
        items = meta.get(key, {})
        lines.append("## %s sheet per level: [frame size (texels), sprite offset (texels, scale 0.5)]." % key.lower())
        lines.append("const %s_SHEET := {" % key)
        for lv in sorted(items):
            fw, fh, off = items[lv]
            lines.append("\t%d: [Vector2i(%d, %d), %s]," % (lv, fw, fh, _v(off)))
        lines.append("}")
    lines.append("## Muzzle points per level -> per barrel -> per frame (world px from the node origin).")
    lines.append("## Turret Lv 3: barrels 0 and 1 are the machine guns, 2 is the cannon.")
    for key, fn in (("HEAD_MUZZLES", head_muzzles), ("TUBE_MUZZLES", tube_muzzles)):
        lines.append("const %s := {" % key)
        for lv in (1, 2, 3):
            lines.append("\t%d: [" % lv)
            for pts in fn(lv):
                lines.append("\t\t[" + ", ".join(_v(p) for p in pts) + "],")
            lines.append("\t],")
        lines.append("}")
    lines.append("## Tesla orb centre per level (world px from the node origin).")
    lines.append("const TESLA_ORB := {")
    for lv in sorted(meta.get("ORB", {})):
        lines.append("\t%d: %s," % (lv, _v(meta["ORB"][lv])))
    lines.append("}")
    lines.append("# END GENERATED")
    block = "\n".join(lines)
    with open(ART_GD, "r", encoding="utf-8") as f:
        src = f.read()
    new = re.sub(r"# BEGIN GENERATED.*?# END GENERATED", lambda m: block, src, flags=re.S)
    with open(ART_GD, "w", encoding="utf-8") as f:
        f.write(new)


def contact_sheet(paths, out):
    ims = [Image.open(p).convert("RGBA") for p in paths]
    W = 2000
    x = y = row_h = 0
    pos = []
    for im in ims:
        if x + im.width > W:
            x = 0
            y += row_h + 10
            row_h = 0
        pos.append((x, y))
        x += im.width + 10
        row_h = max(row_h, im.height)
    sheet = Image.new("RGBA", (W, y + row_h), (104, 150, 84, 255))
    for im, p in zip(ims, pos):
        sheet.alpha_composite(im, p)
    sheet.save(out)
    return out


def main(argv):
    preview = None
    if "--preview" in argv:
        i = argv.index("--preview")
        preview = argv[i + 1]
        argv = argv[:i] + argv[i + 2:]
    filters = [a for a in argv if not a.startswith("--")]
    jobs = [j for j in all_jobs() if not filters or any(f in job_name(j) for f in filters)]
    os.makedirs(OUT_HD, exist_ok=True)
    t0 = time.time()
    workers = int(os.environ.get("RENDER_WORKERS", "4"))
    results = []
    if workers > 1 and len(jobs) > 1:
        import multiprocessing as mp
        with mp.get_context("fork").Pool(workers) as pool:
            for r in pool.imap_unordered(_task, jobs, chunksize=1):
                results.append(r)
    else:
        results = [_task(j) for j in jobs]
    print("rendered %d jobs in %.1fs" % (len(results), time.time() - t0))
    written = []
    meta = {"HEAD": {}, "TUBE": {}, "ORB": {}}
    by_kind = {}
    for r in results:
        by_kind.setdefault(r["job"][0], []).append(r)
    for r in by_kind.get("turret_base", []):
        lv = r["job"][1]
        p, _ = write_base(r, "spore_turret" if lv == 1 else "spore_turret_l%d" % lv)
        written += p
    for r in by_kind.get("mortar_base", []):
        lv = r["job"][1]
        p, _ = write_base(r, "mortar" if lv == 1 else "mortar_l%d" % lv)
        written += p
    for r in by_kind.get("tesla", []):
        lv = r["job"][1]
        p, box = write_base(r, "tesla_shroom" if lv == 1 else "tesla_shroom_l%d" % lv)
        written += p
        W, H = r["size"]
        ox, oy = r["orb"]
        meta["ORB"][lv] = (round((ox - W / 2) / 2, 1), round((oy - H) / 2, 1))
    for r in by_kind.get("barricade", []):
        _, lv, dmg, wreck = r["job"]
        if wreck:
            name = "barricade_wreck"
        else:
            name = ("barricade" if lv == 1 else "barricade_l%d" % lv) + ("_dmg" if dmg else "")
        p, _ = write_base(r, name)
        written += p
    for r in by_kind.get("icon", []):
        written.append(write_icon(r, r["job"][1]))
    for kind, key, prefix, frames in (("head", "HEAD", "turret_head", HEAD_FRAMES), ("tube", "TUBE", "mortar_tube", MORTAR_FRAMES)):
        levels = {}
        for r in by_kind.get(kind, []):
            levels.setdefault(r["job"][1], []).append(r)
        for lv, rs in levels.items():
            if len(rs) != frames:
                print("skipping %s_l%d sheet (only %d frames rendered)" % (prefix, lv, len(rs)))
                continue
            meta[key][lv] = write_sheet(rs, "%s_l%d" % (prefix, lv), frames)
            written.append(os.path.join(OUT_HD, "%s_l%d.png" % (prefix, lv)))
    if not filters or any(f in "fx" for f in filters):
        written.append(save(fx_muzzle_flash(), os.path.join(OUT_HD, "muzzle_flash.png")))
        written.append(save(fx_spark_bolt(), os.path.join(OUT_HD, "spark_bolt.png")))
        new_scene()
        written.append(save(render_shell(), os.path.join(OUT_HD, "mortar_shell.png")))
        new_scene()
        written.append(save(render_casing(), os.path.join(OUT_HD, "casing.png")))
    if not filters:
        write_art_gd(meta)
        print("updated", os.path.relpath(ART_GD, ROOT))
    for r in sorted(results, key=lambda r: -r["secs"])[:5]:
        print("  slowest: %-26s %5.1fs" % (job_name(r["job"]), r["secs"]))
    print("wrote %d files" % len(written))
    if preview:
        os.makedirs(preview, exist_ok=True)
        mains = [p for p in written if p.endswith(".png") and not p.endswith("_shadow.png") and not p.endswith("_glow.png")]
        print("preview:", contact_sheet(mains, os.path.join(preview, "defenses_sheet.png")))


if __name__ == "__main__":
    main(sys.argv[1:])
