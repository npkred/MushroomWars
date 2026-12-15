#!/usr/bin/env python3
"""Pre-rendered "3D" buildings, trees and props for Mushroom Wars v0.6 (stream A2).

Every sprite is ray-marched from signed distance fields with numpy: real
normals, soft shadows from one sun, ambient occlusion, sky fill, rim light,
specular highlights and procedural surface detail (wood grain, plank nails,
bark, cap pores and bumpy spots, moss, stone). A thin near-black outline keeps
the silhouette readable at game size. Late-90s pre-rendered sprite style.

All art is drawn at 2x world size (show it at scale 0.5). Conventions:
  * building / prop "main" sprites: anchor (the node origin) = bottom-centre
    of the PNG, except props (see below).
  * "<name>_shadow.png": soft ground shadow (contact + cast), black with
    alpha, anchor = the CENTRE of the PNG (GroundShadow: centered, z_index -3).
  * "<name>_glow.png": additive light for windows/lanterns, same canvas and
    anchor as the main sprite (NightGlow fades it in at dusk).
  * props/<name>.png: the prop with its ground shadow baked in, anchor =
    CENTRE of the PNG (Sprite2D centered, scale 0.5).

Light (same for every sprite, see docs/swarm/BRIEF.md): key light from the
upper left, slightly in front (view space (-0.45, -0.75, 0.5) with y down),
warm white; cool sky fill from above; subtle rim light from the back right.

Deterministic (fixed seeds). Run from the repo root:
    python3 tools/render_buildings.py            # everything (~1-2 min)
    python3 tools/render_buildings.py house shop # only names containing these
    python3 tools/render_buildings.py --preview  # also writes a contact sheet
                                                 # (PREVIEW_OUT=<png> to choose where)
    python3 tools/render_buildings.py --layout   # regenerate the decor layout in
                                                 # scenes/world/decor/prop_scatter.gd
                                                 # (LAYOUT_PREVIEW=<png> for a debug map)
RENDER_WORKERS=<n> sets the number of processes (default 3).
Outputs: assets/sprites/buildings/hd, environment/hd (+ props/), village/hd.
Old (non-hd) PNGs are never touched.
"""
from __future__ import annotations

import math
import os
import sys
import time

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_BUILDINGS = os.path.join(ROOT, "assets/sprites/buildings/hd")
OUT_ENV = os.path.join(ROOT, "assets/sprites/environment/hd")
OUT_PROPS = os.path.join(ROOT, "assets/sprites/environment/hd/props")
OUT_VILLAGE = os.path.join(ROOT, "assets/sprites/village/hd")
FONT_PATH = os.path.join(ROOT, "assets/fonts/LilitaOne-Regular.woff2")

F32 = np.float32
OUTLINE_COL = np.array([0x12, 0x0A, 0x06], F32) / 255.0

# --- Light rig (view space: x right, y UP, z toward the viewer) -------------
KEY_DIR_VIEW = np.array([-0.45, 0.75, 0.5])
KEY_COL = np.array([1.0, 0.96, 0.88], F32)
SKY_COL = np.array([0.55, 0.65, 0.85], F32)
RIM_DIR_VIEW = np.array([0.75, 0.35, -0.55])
RIM_COL = np.array([0.85, 0.92, 1.0], F32)
BOUNCE_COL = np.array([0.42, 0.50, 0.26], F32)


def _norm(v):
    v = np.asarray(v, dtype=np.float64)
    return v / np.linalg.norm(v)


# =============================================================================
# Noise (deterministic integer hashing, vectorised)
# =============================================================================

_U = np.uint32


def _ihash(ix, iy, iz, seed):
    """uint32 avalanche hash of three integer lattice coordinates (wrapping arithmetic)."""
    with np.errstate(over="ignore"):
        h = (ix.astype(_U) * _U(0x8DA6B343)) ^ (iy.astype(_U) * _U(0xD8163841)) ^ (iz.astype(_U) * _U(0xCB1AB31F))
        h ^= _U((seed * 0x165667B1 + 0x27D4EB2F) & 0xFFFFFFFF)
        h ^= h >> _U(15)
        h *= _U(0x2C1B3C6D)
        h ^= h >> _U(12)
        h *= _U(0x297A2D39)
        h ^= h >> _U(15)
    return h


def hash01(ix, iy, iz, seed=0):
    return (_ihash(ix, iy, iz, seed) >> _U(8)).astype(F32) * F32(1.0 / 16777216.0)


def hash_scalar(*vals, seed=0):
    """Deterministic float in [0,1) from a few ints (for per-object variation)."""
    a = np.array([vals[0] if len(vals) > 0 else 0], np.int64)
    b = np.array([vals[1] if len(vals) > 1 else 0], np.int64)
    c = np.array([vals[2] if len(vals) > 2 else 0], np.int64)
    return float(hash01(a, b, c, seed)[0])


def vnoise(x, y, z, seed=0):
    """Smooth value noise in [0,1]."""
    xf = np.floor(x)
    yf = np.floor(y)
    zf = np.floor(z)
    fx = (x - xf).astype(F32)
    fy = (y - yf).astype(F32)
    fz = (z - zf).astype(F32)
    xi = xf.astype(np.int32)
    yi = yf.astype(np.int32)
    zi = zf.astype(np.int32)
    ux = fx * fx * (3 - 2 * fx)
    uy = fy * fy * (3 - 2 * fy)
    uz = fz * fz * (3 - 2 * fz)

    def h(a, b, c):
        return hash01(xi + a, yi + b, zi + c, seed)

    x00 = h(0, 0, 0) + (h(1, 0, 0) - h(0, 0, 0)) * ux
    x10 = h(0, 1, 0) + (h(1, 1, 0) - h(0, 1, 0)) * ux
    x01 = h(0, 0, 1) + (h(1, 0, 1) - h(0, 0, 1)) * ux
    x11 = h(0, 1, 1) + (h(1, 1, 1) - h(0, 1, 1)) * ux
    y0 = x00 + (x10 - x00) * uy
    y1 = x01 + (x11 - x01) * uy
    return y0 + (y1 - y0) * uz


def fbm(x, y, z, octaves=4, seed=0, lac=2.03, gain=0.5):
    total = 0.0
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        total = total + amp * vnoise(x, y, z, seed + o * 131)
        norm += amp
        amp *= gain
        x = x * lac + 17.3
        y = y * lac + 9.1
        z = z * lac + 3.7
    return (total / norm).astype(F32)


def voronoi(x, y, z, seed=0, jitter=0.9):
    """3D Worley noise: (F1, F2, cell id in [0,1), feature offset (dx,dy,dz))."""
    xf = np.floor(x)
    yf = np.floor(y)
    zf = np.floor(z)
    fx = (x - xf).astype(F32)
    fy = (y - yf).astype(F32)
    fz = (z - zf).astype(F32)
    xi = xf.astype(np.int32)
    yi = yf.astype(np.int32)
    zi = zf.astype(np.int32)
    n = np.shape(x)
    f1 = np.full(n, 9.0, F32)
    f2 = np.full(n, 9.0, F32)
    cid = np.zeros(n, F32)
    vx = np.zeros(n, F32)
    vy = np.zeros(n, F32)
    vz = np.zeros(n, F32)
    off = 0.5 * (1 - jitter)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                cx = xi + dx
                cy = yi + dy
                cz = zi + dz
                rx = dx + off + jitter * hash01(cx, cy, cz, seed) - fx
                ry = dy + off + jitter * hash01(cx, cy, cz, seed + 1) - fy
                rz = dz + off + jitter * hash01(cx, cy, cz, seed + 2) - fz
                d = rx * rx + ry * ry + rz * rz
                closer = d < f1
                f2 = np.where(closer, f1, np.minimum(f2, d))
                cid = np.where(closer, hash01(cx, cy, cz, seed + 3), cid)
                vx = np.where(closer, rx, vx)
                vy = np.where(closer, ry, vy)
                vz = np.where(closer, rz, vz)
                f1 = np.where(closer, d, f1)
    return np.sqrt(f1), np.sqrt(f2), cid, (vx, vy, vz)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    """Lerp colours: a,b (3,) or (n,3); t (n,)."""
    t = np.asarray(t, F32)[..., None]
    return np.asarray(a, F32) * (1 - t) + np.asarray(b, F32) * t


def col(hexstr):
    hexstr = hexstr.lstrip("#")
    return np.array([int(hexstr[i:i + 2], 16) for i in (0, 2, 4)], F32) / 255.0


# =============================================================================
# SDF primitives (local coordinates, y up, z toward the viewer)
# =============================================================================

def length3(x, y, z):
    return np.sqrt(x * x + y * y + z * z)


def sd_sphere(x, y, z, r):
    return length3(x, y, z) - r


def sd_ellipsoid(x, y, z, rx, ry, rz):
    k0 = np.sqrt((x / rx) ** 2 + (y / ry) ** 2 + (z / rz) ** 2)
    k1 = np.sqrt((x / (rx * rx)) ** 2 + (y / (ry * ry)) ** 2 + (z / (rz * rz)) ** 2)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)


def sd_box(x, y, z, bx, by, bz, r=0.0):
    qx = np.abs(x) - (bx - r)
    qy = np.abs(y) - (by - r)
    qz = np.abs(z) - (bz - r)
    out = length3(np.maximum(qx, 0), np.maximum(qy, 0), np.maximum(qz, 0))
    inside = np.minimum(np.maximum(qx, np.maximum(qy, qz)), 0)
    return out + inside - r


def sd_cyl(x, y, z, r, h, rr=0.0):
    """Vertical capped cylinder centred at the origin, half-height h, edge rounding rr."""
    dx = np.sqrt(x * x + z * z) - (r - rr)
    dy = np.abs(y) - (h - rr)
    return np.minimum(np.maximum(dx, dy), 0) + np.sqrt(np.maximum(dx, 0) ** 2 + np.maximum(dy, 0) ** 2) - rr


def sd_capsule(x, y, z, a, b, r):
    ax, ay, az = a
    bx, by, bz = b
    pax, pay, paz = x - ax, y - ay, z - az
    bax, bay, baz = bx - ax, by - ay, bz - az
    h = np.clip((pax * bax + pay * bay + paz * baz) / (bax * bax + bay * bay + baz * baz), 0, 1)
    return length3(pax - bax * h, pay - bay * h, paz - baz * h) - r


def sd_capsule_taper(x, y, z, a, b, ra, rb):
    """Round cone from a (radius ra) to b (radius rb); approximate (fine for stems)."""
    ax, ay, az = a
    bx, by, bz = b
    pax, pay, paz = x - ax, y - ay, z - az
    bax, bay, baz = bx - ax, by - ay, bz - az
    h = np.clip((pax * bax + pay * bay + paz * baz) / (bax * bax + bay * bay + baz * baz), 0, 1)
    return length3(pax - bax * h, pay - bay * h, paz - baz * h) - (ra + (rb - ra) * h)


def sd_torus(x, y, z, R, r):
    """Ring lying in the xz plane (axis = y)."""
    q = np.sqrt(x * x + z * z) - R
    return np.sqrt(q * q + y * y) - r


def sd_torus_front(x, y, z, R, r):
    """Ring standing in the xy plane, facing the viewer (axis = z)."""
    q = np.sqrt(x * x + y * y) - R
    return np.sqrt(q * q + z * z) - r


def sd_cone(x, y, z, h, r1, r2):
    """Capped cone along y from y=-h (radius r1) to y=+h (radius r2)."""
    qx = np.sqrt(x * x + z * z)
    qy = y
    k1x, k1y = r2, h
    k2x, k2y = r2 - r1, 2 * h
    cax = qx - np.minimum(qx, np.where(qy < 0, r1, r2))
    cay = np.abs(qy) - h
    t = np.clip(((k1x - qx) * k2x + (k1y - qy) * k2y) / (k2x * k2x + k2y * k2y), 0, 1)
    cbx = qx - k1x + k2x * t
    cby = qy - k1y + k2y * t
    s = np.where((cbx < 0) & (cay < 0), -1.0, 1.0)
    return s * np.sqrt(np.minimum(cax * cax + cay * cay, cbx * cbx + cby * cby))


def sd_ellipse2(r, y, a, b):
    """Approximate 2D ellipse distance (r, y plane)."""
    k0 = np.sqrt((r / a) ** 2 + (y / b) ** 2)
    k1 = np.sqrt((r / (a * a)) ** 2 + (y / (b * b)) ** 2)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def rot_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_z(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


# =============================================================================
# Scene graph
# =============================================================================

PRIMS: list = []


def new_scene():
    PRIMS.clear()


class Prim:
    """A leaf shape: f(local x, y, z) -> distance, with a material.
    pos/M place it in the world: world = pos + M @ local."""

    def __init__(self, f, mat, pos=(0, 0, 0), M=None, **kw):
        self.f = f
        self.mat = mat
        self.pos = np.asarray(pos, np.float64)
        self.M = None if M is None else np.asarray(M, np.float64)
        self.kw = kw
        self.id = len(PRIMS)
        PRIMS.append(self)

    def local(self, x, y, z):
        dx = x - F32(self.pos[0])
        dy = y - F32(self.pos[1])
        dz = z - F32(self.pos[2])
        if self.M is None:
            return dx, dy, dz
        M = self.M.astype(F32)
        return (M[0, 0] * dx + M[1, 0] * dy + M[2, 0] * dz,
                M[0, 1] * dx + M[1, 1] * dy + M[2, 1] * dz,
                M[0, 2] * dx + M[1, 2] * dy + M[2, 2] * dz)

    def d(self, x, y, z):
        return self.f(*self.local(x, y, z))

    def dm(self, x, y, z):
        d = self.d(x, y, z)
        return d, np.full(d.shape, self.id, np.int32)


class U:
    """Hard union."""

    def __init__(self, *children):
        self.ch = [c for c in children if c is not None]

    def d(self, x, y, z):
        d = self.ch[0].d(x, y, z)
        for c in self.ch[1:]:
            d = np.minimum(d, c.d(x, y, z))
        return d

    def dm(self, x, y, z):
        d, m = self.ch[0].dm(x, y, z)
        for c in self.ch[1:]:
            d2, m2 = c.dm(x, y, z)
            sel = d2 < d
            d = np.where(sel, d2, d)
            m = np.where(sel, m2, m)
        return d, m


class SU(U):
    """Smooth union (material of the closest child)."""

    def __init__(self, k, *children):
        super().__init__(*children)
        self.k = k

    def d(self, x, y, z):
        d = self.ch[0].d(x, y, z)
        for c in self.ch[1:]:
            d = smin(d, c.d(x, y, z), self.k)
        return d

    def dm(self, x, y, z):
        d, m = self.ch[0].dm(x, y, z)
        for c in self.ch[1:]:
            d2, m2 = c.dm(x, y, z)
            m = np.where(d2 < d, m2, m)
            d = smin(d, d2, self.k)
        return d, m


class Sub:
    """a minus b. The cut surface takes b's material (e.g. mushroom flesh)."""

    def __init__(self, a, b, k=0.0):
        self.a = a
        self.b = b
        self.k = k

    def d(self, x, y, z):
        if self.k > 0:
            return smax(self.a.d(x, y, z), -self.b.d(x, y, z), self.k)
        return np.maximum(self.a.d(x, y, z), -self.b.d(x, y, z))

    def dm(self, x, y, z):
        da, ma = self.a.dm(x, y, z)
        db, mb = self.b.dm(x, y, z)
        sel = -db > da
        if self.k > 0:
            d = smax(da, -db, self.k)
        else:
            d = np.maximum(da, -db)
        return d, np.where(sel, mb, ma)


class Inter:
    def __init__(self, a, b):
        self.a = a
        self.b = b

    def d(self, x, y, z):
        return np.maximum(self.a.d(x, y, z), self.b.d(x, y, z))

    def dm(self, x, y, z):
        da, ma = self.a.dm(x, y, z)
        db, _ = self.b.dm(x, y, z)
        return np.maximum(da, db), ma


class Bound:
    """Skip an expensive child far away: bound(x,y,z) must be <= true distance."""

    def __init__(self, child, bound, margin=6.0):
        self.child = child
        self.bound = bound
        self.margin = margin

    def d(self, x, y, z):
        b = self.bound(x, y, z)
        near = b < self.margin
        if not near.any():
            return b
        out = b.copy()
        out[near] = self.child.d(x[near], y[near], z[near])
        return out

    def dm(self, x, y, z):
        b = self.bound(x, y, z)
        near = b < self.margin
        out = b.copy()
        m = np.full(b.shape, -1, np.int32)
        if near.any():
            d2, m2 = self.child.dm(x[near], y[near], z[near])
            out[near] = d2
            m[near] = m2
        return out, m


class Displace:
    """Adds fn(world x,y,z) to the child's distance (bumpy silhouettes)."""

    def __init__(self, child, fn):
        self.child = child
        self.fn = fn

    def d(self, x, y, z):
        return self.child.d(x, y, z) + self.fn(x, y, z)

    def dm(self, x, y, z):
        d, m = self.child.dm(x, y, z)
        return d + self.fn(x, y, z), m


def bsphere(cx, cy, cz, r):
    return lambda x, y, z: length3(x - cx, y - cy, z - cz) - r


def bbox(x0, x1, y0, y1, z0, z1):
    cx, cy, cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
    hx, hy, hz = (x1 - x0) / 2, (y1 - y0) / 2, (z1 - z0) / 2
    return lambda x, y, z: sd_box(x - cx, y - cy, z - cz, hx, hy, hz)


# =============================================================================
# Materials
# =============================================================================

class Ctx:
    """Shading context for the hit points of one primitive."""

    def __init__(self, P, L, N, prim):
        self.x, self.y, self.z = P
        self.lx, self.ly, self.lz = L
        self.nx, self.ny, self.nz = N
        self.prim = prim
        self.n = len(self.x)
        self.kw = prim.kw


class Mat:
    """Base material: flat colour. Subclasses override surface() / height()."""
    color = col("#888888")
    spec = 0.1
    shin = 16.0
    bump = 0.0

    def __init__(self, color=None, spec=None, shin=None, bump=None, **kw):
        if color is not None:
            self.color = np.asarray(color, F32) if not isinstance(color, str) else col(color)
        if spec is not None:
            self.spec = spec
        if shin is not None:
            self.shin = shin
        if bump is not None:
            self.bump = bump
        self.kw = kw

    def height(self, lx, ly, lz, prim):
        return None

    def surface(self, c):
        return dict(alb=np.tile(self.color, (c.n, 1)), spec=np.full(c.n, self.spec, F32),
                    shin=np.full(c.n, self.shin, F32))


# =============================================================================
# Camera + renderer
# =============================================================================

class Cam:
    """Orthographic camera looking slightly down (tilt degrees).
    w, h: output size (2x pixels). anchor: output pixel where world (0,0,0) lands.
    World units = output pixels."""

    def __init__(self, w, h, anchor, tilt=24.0):
        self.w, self.h = w, h
        self.ax, self.ay = anchor
        th = math.radians(tilt)
        self.c, self.s = math.cos(th), math.sin(th)
        self.F = np.array([0.0, -self.s, -self.c])   # forward (into the screen)
        self.Uv = np.array([0.0, self.c, -self.s])   # screen up
        self.B = -self.F                             # toward the viewer
        self.R = np.array([1.0, 0.0, 0.0])

    def view_to_world(self, v):
        v = np.asarray(v, np.float64)
        return _norm(v[0] * self.R + v[1] * self.Uv + v[2] * self.B)

    def project(self, x, y, z):
        """World point -> output pixel (x, y)."""
        return self.ax + x, self.ay - (y * self.c - z * self.s)


class Result:
    pass


def _march(scene, ox, oy, oz, rd, t0, t1, steps, eps, relax):
    t = t0.copy()
    hit = np.zeros(len(ox), bool)
    act = np.nonzero(t1 > t0)[0]
    rdx, rdy, rdz = (F32(v) for v in rd)
    lastd = np.full(len(ox), 1e9, F32)
    for _ in range(steps):
        if len(act) == 0:
            break
        ta = t[act]
        d = scene.d(ox[act] + rdx * ta, oy[act] + rdy * ta, oz[act] + rdz * ta)
        t[act] = ta + d * relax
        lastd[act] = d
        h = d < eps
        esc = t[act] > t1[act]
        hit[act[h]] = True
        act = act[~(h | esc)]
    # Rays that ran out of steps but are very close: count as hits.
    if len(act):
        close = lastd[act] < eps * 6
        hit[act[close]] = True
    return t, hit


def _soft_shadow(scene, x, y, z, L, k=9.0, tmin=1.5, tmax=900.0, steps=56):
    n = len(x)
    res = np.ones(n, F32)
    t = np.full(n, tmin, F32)
    act = np.arange(n)
    lx, ly, lz = (F32(v) for v in L)
    for _ in range(steps):
        if len(act) == 0:
            break
        ta = t[act]
        h = scene.d(x[act] + lx * ta, y[act] + ly * ta, z[act] + lz * ta)
        res[act] = np.minimum(res[act], k * h / ta)
        t[act] = ta + np.clip(h, 0.6, 40.0)
        done = (res[act] < 0.01) | (t[act] > tmax)
        act = act[~done]
    res = np.clip(res, 0, 1)
    return res * res * (3 - 2 * res)


def _ao(scene, x, y, z, nx, ny, nz, ground=True, scale=1.0, strength=1.0):
    occ = np.zeros(len(x), F32)
    sca = 1.0
    for i in range(6):
        h = (2.0 + 9.0 * i) * scale
        px, py, pz = x + nx * h, y + ny * h, z + nz * h
        d = scene.d(px, py, pz)
        if ground:
            d = np.minimum(d, py + 0.0)
        occ += np.maximum(h - d, 0) * sca
        sca *= 0.72
    return np.clip(1.0 - strength * occ / (30.0 * scale), 0.0, 1.0)


def render(scene, cam, ss=2, steps=140, eps=0.18, relax=0.9, bounds=None,
           shadow_k=9.0, ground=True, ao_strength=1.0, ao_scale=1.0,
           outline=2.2, ink=0.55, ink_depth=14.0, ground_shadow=True, shadow_pad=None,
           exposure=1.0, sat=1.08, self_shadow=True, shadow_center=(0.0, 0.0), front_fill=0.16, cast_falloff=140.0,
           shadow_strength=0.46, contact=0.75, contact_reach=53.0):
    """Ray-march `scene` through `cam`. Returns a Result with .rgba (h,w,4 uint8),
    .glow (h,w,4 uint8 or None) and .shadow (centred shadow canvas, uint8 RGBA or None)."""
    W, H = cam.w * ss, cam.h * ss
    jj, ii = np.mgrid[0:H, 0:W].astype(F32)
    sx = ((ii + 0.5) / ss - cam.ax).ravel()
    sy = ((jj + 0.5) / ss - cam.ay).ravel()
    D = 3000.0
    c, s = cam.c, cam.s
    # origin = sx*R + (-sy)*Uv + D*B
    ox = sx.astype(F32)
    oy = (-sy * c + D * s).astype(F32)
    oz = (sy * s + D * c).astype(F32)
    rd = cam.F
    n = len(ox)
    # Slab test against the world bounds to start rays close to the object.
    if bounds is None:
        bounds = (-cam.w, cam.w, -40, cam.h * 1.6, -cam.w, cam.w)
    x0, x1, y0, y1, z0, z1 = bounds
    tmin = np.zeros(n, F32)
    tmax = np.full(n, 1e9, F32)
    for o, dcomp, lo, hi in ((ox, rd[0], x0, x1), (oy, rd[1], y0, y1), (oz, rd[2], z0, z1)):
        if abs(dcomp) < 1e-9:
            inside = (o >= lo) & (o <= hi)
            tmax = np.where(inside, tmax, -1.0).astype(F32)
            continue
        ta = (lo - o) / dcomp
        tb = (hi - o) / dcomp
        tmin = np.maximum(tmin, np.minimum(ta, tb)).astype(F32)
        tmax = np.minimum(tmax, np.maximum(ta, tb)).astype(F32)
    t, hit = _march(scene, ox, oy, oz, rd, tmin, tmax, steps, eps, relax)

    Lw = cam.view_to_world(KEY_DIR_VIEW)
    Rw = cam.view_to_world(RIM_DIR_VIEW)
    Bw = cam.B
    Hw = _norm(Lw + Bw)

    color = np.zeros((n, 3), F32)
    alpha = hit.astype(F32)
    emis = np.zeros((n, 3), F32)
    depth = np.where(hit, t, 1e9).astype(F32)
    hidx = np.nonzero(hit)[0]
    if len(hidx):
        px = ox[hidx] + F32(rd[0]) * t[hidx]
        py = oy[hidx] + F32(rd[1]) * t[hidx]
        pz = oz[hidx] + F32(rd[2]) * t[hidx]
        _, ids = scene.dm(px, py, pz)
        # Normals (tetrahedron technique).
        e = F32(0.3)
        nx = np.zeros(len(hidx), F32)
        ny = np.zeros(len(hidx), F32)
        nz = np.zeros(len(hidx), F32)
        for kx, ky, kz in ((1, -1, -1), (-1, -1, 1), (-1, 1, -1), (1, 1, 1)):
            dd = scene.d(px + e * kx, py + e * ky, pz + e * kz)
            nx += kx * dd
            ny += ky * dd
            nz += kz * dd
        ln = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-9
        nx, ny, nz = nx / ln, ny / ln, nz / ln
        # Faces pointing away from the camera (grazing hits): flip toward the viewer.
        alb = np.zeros((len(hidx), 3), F32)
        spec = np.zeros(len(hidx), F32)
        shin = np.full(len(hidx), 16.0, F32)
        em = np.zeros((len(hidx), 3), F32)
        unlit = np.zeros((len(hidx), 3), F32)
        aoext = np.ones(len(hidx), F32)
        order = np.argsort(ids, kind="stable")
        uniq, starts = np.unique(ids[order], return_index=True)
        ends = list(starts[1:]) + [len(order)]
        for pid, a, b in zip(uniq, starts, ends):
            sel = order[a:b]
            if pid < 0:
                alb[sel] = (1, 0, 1)
                continue
            prim = PRIMS[pid]
            mat = prim.mat
            P = (px[sel], py[sel], pz[sel])
            Lc = prim.local(*P)
            # Bump mapping from the material's height field (world-space gradient).
            if mat.bump:
                h0 = mat.height(*Lc, prim)
                if h0 is not None:
                    be = F32(0.6)
                    gx = (mat.height(*prim.local(P[0] + be, P[1], P[2]), prim) - h0) / be
                    gy = (mat.height(*prim.local(P[0], P[1] + be, P[2]), prim) - h0) / be
                    gz = (mat.height(*prim.local(P[0], P[1], P[2] + be), prim) - h0) / be
                    snx, sny, snz = nx[sel], ny[sel], nz[sel]
                    dot = gx * snx + gy * sny + gz * snz
                    k = F32(mat.bump)
                    bnx = snx - k * (gx - dot * snx)
                    bny = sny - k * (gy - dot * sny)
                    bnz = snz - k * (gz - dot * snz)
                    bl = np.sqrt(bnx * bnx + bny * bny + bnz * bnz) + 1e-9
                    nx[sel], ny[sel], nz[sel] = bnx / bl, bny / bl, bnz / bl
            cx = Ctx(P, Lc, (nx[sel], ny[sel], nz[sel]), prim)
            sf = mat.surface(cx)
            alb[sel] = sf["alb"]
            spec[sel] = sf.get("spec", 0.1)
            shin[sel] = sf.get("shin", 16.0)
            if "emis" in sf and sf["emis"] is not None:
                em[sel] = sf["emis"]
            if "ao" in sf:
                aoext[sel] = sf["ao"]
            if "unlit" in sf:
                unlit[sel] = sf["unlit"]
        # Lighting.
        off = F32(0.8)
        sx_, sy_, sz_ = px + nx * off, py + ny * off, pz + nz * off
        ndl = nx * F32(Lw[0]) + ny * F32(Lw[1]) + nz * F32(Lw[2])
        vis = np.zeros(len(hidx), F32)
        lit = ndl > -0.05
        if self_shadow and lit.any():
            vis[lit] = _soft_shadow(scene, sx_[lit], sy_[lit], sz_[lit], Lw, k=shadow_k)
        else:
            vis[lit] = 1.0
        ao = _ao(scene, sx_, sy_, sz_, nx, ny, nz, ground=ground, scale=ao_scale, strength=ao_strength) * aoext
        diff = np.clip(ndl, 0, 1) * vis
        sky = F32(0.46) * (0.6 + 0.4 * ny) * ao
        bounce = F32(0.16) * np.clip(0.35 - 0.65 * ny, 0, 1) * ao
        amb = F32(0.12) * ao
        ndb0 = np.clip(nx * F32(Bw[0]) + ny * F32(Bw[1]) + nz * F32(Bw[2]), 0, 1)
        front = F32(front_fill) * ndb0 * (0.5 + 0.5 * ao)
        light = (KEY_COL[None, :] * (diff * 1.04)[:, None] + SKY_COL[None, :] * sky[:, None]
                 + BOUNCE_COL[None, :] * bounce[:, None] + amb[:, None] + front[:, None])
        out = alb * light
        ndh = np.clip(nx * F32(Hw[0]) + ny * F32(Hw[1]) + nz * F32(Hw[2]), 0, 1)
        sp = spec * np.power(ndh, shin) * vis * (0.4 + 0.6 * ao)
        out += KEY_COL[None, :] * sp[:, None]
        ndb = np.clip(nx * F32(Bw[0]) + ny * F32(Bw[1]) + nz * F32(Bw[2]), 0, 1)
        rim = np.clip(nx * F32(Rw[0]) + ny * F32(Rw[1]) + nz * F32(Rw[2]), 0, 1) ** 1.5 * (1 - ndb) ** 2 * ao
        lum = alb.mean(axis=1)
        out += RIM_COL[None, :] * (F32(0.38) * rim * (0.35 + 0.65 * lum))[:, None]
        out = out * F32(exposure) + unlit
        # Gentle saturation boost + soft shoulder.
        g = out.mean(axis=1, keepdims=True)
        out = g + (out - g) * F32(sat)
        out = np.where(out > 0.85, 0.85 + (out - 0.85) / (1 + (out - 0.85) * 2.2), out)
        color[hidx] = np.clip(out, 0, 1)
        emis[hidx] = em

    res = Result()
    color = color.reshape(H, W, 3)
    alpha = alpha.reshape(H, W)
    depth = depth.reshape(H, W)
    emis = emis.reshape(H, W, 3)

    # Ink lines along depth discontinuities (cap rim over the wall, etc.).
    if ink > 0:
        dpad = np.pad(depth, 1, mode="edge")
        jump = np.zeros_like(depth)
        for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
            nb = dpad[1 + dy:1 + dy + H, 1 + dx:1 + dx + W]
            jump = np.maximum(jump, depth - nb)  # I'm behind my neighbour
        line = ((jump > ink_depth) & (alpha > 0)).astype(F32)
        line = ndi.gaussian_filter(line, 0.5 * ss) * 1.6
        line = np.clip(line, 0, 1) * ink
        color = color * (1 - line[..., None]) + OUTLINE_COL * line[..., None]

    # Outline around the silhouette.
    if outline > 0:
        inside = alpha > 0.5
        dist = ndi.distance_transform_edt(~inside)
        ol = np.clip(outline * ss + 0.5 - dist, 0, 1).astype(F32)
        ol = np.where(inside, 0, ol)
        a2 = alpha + ol * (1 - alpha)
        color = (color * alpha[..., None] + OUTLINE_COL * (ol * (1 - alpha))[..., None]) / np.maximum(a2, 1e-6)[..., None]
        alpha = a2

    res.rgba = _downsample_rgba(color, alpha, ss)
    res.alpha_ss = alpha
    # Glow (emissive) layer: the emissive surface + a soft halo.
    if emis.max() > 0.01:
        e = emis
        halo = np.stack([ndi.gaussian_filter(e[..., i], 7 * ss) for i in range(3)], -1) * 1.6
        halo2 = np.stack([ndi.gaussian_filter(e[..., i], 2.5 * ss) for i in range(3)], -1)
        g = np.clip(e * 0.9 + halo2 * 0.7 + halo * 0.9, 0, 4)
        ga = np.clip(g.max(axis=-1), 0, 1)
        gc = g / np.maximum(g.max(axis=-1, keepdims=True), 1e-6)
        res.glow = _downsample_rgba(gc, ga, ss, premul=True)
    else:
        res.glow = None
    # Ground shadow (contact AO + cast shadow), on a canvas centred on the anchor.
    res.shadow = None
    if ground_shadow:
        res.shadow = _ground_shadow(scene, cam, Lw, shadow_pad, center=shadow_center,
                                    strength=shadow_strength, contact=contact, reach=contact_reach,
                                    cast_falloff=cast_falloff)
    return res


def _downsample_rgba(color, alpha, ss, premul=True):
    H, W = alpha.shape
    h, w = H // ss, W // ss
    a = alpha[:h * ss, :w * ss]
    c = color[:h * ss, :w * ss]
    pa = a.reshape(h, ss, w, ss).mean(axis=(1, 3))
    pc = (c * a[..., None]).reshape(h, ss, w, ss, 3).mean(axis=(1, 3))
    rgb = pc / np.maximum(pa, 1e-6)[..., None]
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = np.clip(rgb * 255 + 0.5, 0, 255).astype(np.uint8)
    out[..., 3] = np.clip(pa * 255 + 0.5, 0, 255).astype(np.uint8)
    return out


def _ground_shadow(scene, cam, Lw, pad, ss=1, strength=0.62, contact=0.75, center=(0.0, 0.0), step=2, reach=53.0,
                   cast_falloff=140.0):
    """Soft shadow on the ground plane y=0, on a canvas centred on `center`
    (screen offset from the world origin, e.g. the node origin below a house).
    Computed every `step` pixels (it is soft anyway) and upsampled."""
    if pad is None:
        pad = (cam.w // 2 + 40, cam.h // 2 + 40)
    hw, hh = pad
    W, H = hw * 2, hh * 2
    gw, gh = W // step + 1, H // step + 1
    jj, ii = np.mgrid[0:gh, 0:gw].astype(F32)
    sx = (ii * step - hw + center[0]).ravel()
    sy = (jj * step - hh + center[1]).ravel()
    # Screen point -> ground point: sx = x, sy = z*sin  (y = 0).
    gx = sx.astype(F32)
    gz = (sy / cam.s).astype(F32)
    gy = np.zeros_like(gx)
    d0 = scene.d(gx, gy + 1.0, gz)
    near = d0 < 420.0
    a = np.zeros(len(gx), F32)
    idx = np.nonzero(near)[0]
    if len(idx):
        x, y, z = gx[idx], gy[idx] + 0.8, gz[idx]
        # The ground shadow uses a higher sun than the shading (shorter, tidier
        # shadows that don't run across the paths) and fades away from the object.
        Lg = _norm(np.array([Lw[0], Lw[1] * 1.8, Lw[2]], F32))
        vis = _soft_shadow(scene, x, y, z, Lg, k=4.0, tmin=1.0, steps=64)
        vis = 1 - (1 - vis) * np.exp(-np.maximum(d0[idx] - 2.0, 0) / cast_falloff)
        occ = np.zeros(len(idx), F32)
        sca = 1.0
        for i in range(6):
            h = reach * (0.057 + 0.189 * i)
            occ += np.maximum(h - scene.d(x, y + h, z), 0) * sca
            sca *= 0.7
        ao = np.clip(1 - occ / (reach * 0.64), 0, 1)
        a[idx] = np.clip((1 - vis) * strength + (1 - ao) * contact, 0, 0.72)
    a = a.reshape(gh, gw)
    a = ndi.zoom(a, step, order=1)[:H, :W]
    a = ndi.gaussian_filter(a, 1.5)
    # Never a hard edge at the canvas border.
    edge = 24.0
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    win = np.clip(np.minimum.reduce([xx, yy, a.shape[1] - 1 - xx, a.shape[0] - 1 - yy]) / edge, 0, 1)
    a = a * win
    out = np.zeros(a.shape + (4,), np.uint8)
    out[..., 0] = 10
    out[..., 1] = 8
    out[..., 2] = 16
    out[..., 3] = np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)
    return out


def bake_shadow(rgba, shadow, cam):
    """Props: composite the ground shadow under the sprite on a canvas centred on the anchor."""
    sh, sw = shadow.shape[:2]
    hw, hh = sw // 2, sh // 2
    # Sprite top-left relative to the anchor.
    tlx, tly = -cam.ax, -cam.ay
    need_w = int(max(hw, abs(tlx), abs(tlx + cam.w)) + 2)
    need_h = int(max(hh, abs(tly), abs(tly + cam.h)) + 2)
    W, H = need_w * 2, need_h * 2
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    canvas.alpha_composite(Image.fromarray(shadow), (need_w - hw, need_h - hh))
    canvas.alpha_composite(Image.fromarray(rgba), (int(round(need_w + tlx)), int(round(need_h + tly))))
    return canvas


def crop_centered(img: Image.Image, margin=2):
    """Trim transparent borders symmetrically so the anchor stays at the centre."""
    a = np.array(img)[..., 3]
    ys, xs = np.nonzero(a > 2)
    if len(xs) == 0:
        return img
    W, H = img.size
    cx, cy = W / 2, H / 2
    hw = int(math.ceil(max(cx - xs.min(), xs.max() + 1 - cx))) + margin
    hh = int(math.ceil(max(cy - ys.min(), ys.max() + 1 - cy))) + margin
    return img.crop((int(cx - hw), int(cy - hh), int(cx + hw), int(cy + hh)))


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if isinstance(img, np.ndarray):
        img = Image.fromarray(img)
    img.save(path, optimize=True)
    return path


# =============================================================================
# Material library
# =============================================================================

def damage_masks(x, y, z, level, seed=0, scale=1.0, grain=False):
    """Scorch (0..1) and crack (0..1) masks for damaged buildings. Cracks are thin,
    long, wiggly lines (iso-lines of warped noise) limited to a few zones; with
    grain=True they run along vertical wood grain."""
    n = np.shape(x)
    if level <= 0:
        return np.zeros(n, F32), np.zeros(n, F32)
    s = 0.012 / scale
    blot = fbm(x * s + 3.1, y * s, z * s, 4, seed + 900)
    thr = 0.60 if level == 1 else 0.50
    scorch = smoothstep(thr, thr + 0.12, blot)
    if level >= 3:
        scorch = np.maximum(scorch, 0.55 * smoothstep(0.3, 0.6, blot))
    # Cracks: edges of big Worley cells, jagged by a high-frequency warp, only inside
    # a few impact zones -> sparse, angular, branching cracks.
    ay = 0.35 if grain else 1.0
    f = 1.0 / (48.0 * scale)
    wx = (fbm(x * 0.16, y * 0.16, z * 0.16, 2, seed + 1) - 0.5) * 0.45
    wy = (fbm(x * 0.16 + 5.0, y * 0.16, z * 0.16, 2, seed + 2) - 0.5) * 0.45
    f1, f2, _, _ = voronoi(x * f + wx, y * f * ay + wy, z * f - wx, seed + 3)
    line = smoothstep(0.05, 0.0, f2 - f1)
    zone = fbm(x * 0.008 + 7.7, y * 0.008, z * 0.008, 3, seed + 55)
    zthr = 0.58 if level == 1 else 0.47
    crack = line * smoothstep(zthr, zthr + 0.06, zone)
    return scorch.astype(F32), crack.astype(F32)


def embers(c, scorch, level, seed):
    """Glowing ember specks inside heavy scorch marks (only shows in the night glow layer)."""
    if level < 2:
        return None
    sp = smoothstep(0.78, 0.9, vnoise(c.lx * 0.25, c.ly * 0.25, c.lz * 0.25, seed + 77)) * smoothstep(0.5, 0.9, scorch)
    return col("#ff6a1a")[None, :] * (sp * 1.2)[:, None]


def apply_damage(alb, spec, scorch, crack):
    soot = col("#1c1512")
    alb = mix(alb, soot, scorch * 0.85)
    alb = alb * (1 - 0.8 * crack[:, None])
    spec = spec * (1 - 0.8 * scorch) * (1 - crack)
    return alb, spec


class CapMat(Mat):
    """Mushroom cap: glossy, pores, lumpy, raised irregular spots."""
    bump = 1.0

    def __init__(self, base, top, rim, spot, spot_freq=0.02, spot_size=0.32, seed=1,
                 damage=0, spot_keep=0.22, gloss=0.5, height_span=150.0, scar=None, gill_y=None):
        super().__init__()
        self.gill_y = gill_y
        self.base, self.top, self.rim, self.spot = (col(c) if isinstance(c, str) else c for c in (base, top, rim, spot))
        self.f = spot_freq
        self.size = spot_size
        self.seed = seed
        self.damage = damage
        self.keep = spot_keep
        self.gloss = gloss
        self.hspan = height_span
        self.scar = col(scar) if scar else self.top * 0.6 + col("#f0d8c0") * 0.4

    def _spots(self, lx, ly, lz):
        f = self.f
        f1, _, cid, _ = voronoi(lx * f, ly * f * 1.1, lz * f, self.seed)
        r = self.size * (0.62 + 0.55 * cid)
        wob = (fbm(lx * 0.06, ly * 0.06, lz * 0.06, 2, self.seed + 5) - 0.5) * 0.22
        m = smoothstep(r + 0.035, r - 0.035, f1 + wob)
        self._dome = np.clip(1 - ((f1 + wob) / r) ** 2, 0, 1)
        active = (cid > self.keep).astype(F32)
        knocked = np.zeros_like(m)
        if self.damage >= 1:
            knocked = ((cid > self.keep) & (cid < self.keep + 0.12 * self.damage)).astype(F32)
            active = active * (1 - knocked)
        return m * active, m * knocked, cid

    def height(self, lx, ly, lz, prim):
        m, kn, _ = self._spots(lx, ly, lz)
        pores = -0.9 * smoothstep(0.72, 0.88, vnoise(lx * 0.55, ly * 0.55, lz * 0.55, self.seed + 9))
        lumps = fbm(lx * 0.025, ly * 0.025, lz * 0.025, 3, self.seed + 3) * 7.0
        h = m * 2.4 + self._dome * m * 3.0 - kn * 1.5 + pores * 0.5 * (1 - m) + lumps
        if self.damage:
            _, crack = damage_masks(lx, ly, lz, self.damage, self.seed)
            h = h - crack * 3.0
        return h

    def surface(self, c):
        m, kn, cid = self._spots(c.lx, c.ly, c.lz)
        t = np.clip(c.ly / self.hspan, 0, 1)
        alb = mix(self.rim, self.base, smoothstep(0.0, 0.35, t))
        alb = mix(alb, self.top, smoothstep(0.45, 1.0, t) * 0.8)
        mott = fbm(c.lx * 0.045, c.ly * 0.045, c.lz * 0.045, 3, self.seed + 11)
        alb = alb * (0.86 + 0.28 * mott)[:, None]
        freck = smoothstep(0.78, 0.9, vnoise(c.lx * 0.3, c.ly * 0.3, c.lz * 0.3, self.seed + 21))
        alb = alb * (1 - 0.22 * freck)[:, None]
        sp = self.spot * (0.9 + 0.16 * cid)[:, None]
        spn = fbm(c.lx * 0.12, c.ly * 0.12, c.lz * 0.12, 2, self.seed + 13)
        sp = sp * (0.9 + 0.15 * spn)[:, None]
        alb = mix(alb, sp, m)
        alb = mix(alb, self.scar, kn * 0.9)
        pores = smoothstep(0.72, 0.88, vnoise(c.lx * 0.55, c.ly * 0.55, c.lz * 0.55, self.seed + 9))
        alb = alb * (1 - 0.05 * pores * (1 - m))[:, None]
        if self.gill_y is not None:
            g = smoothstep(self.gill_y + 5.0, self.gill_y + 1.0, c.ly)
            ang = np.arctan2(c.lx, c.lz) * 46.0
            gl = 0.75 + 0.25 * np.sin(ang + vnoise(c.lx * 0.05, c.lz * 0.05, 0.0, self.seed) * 3.0)
            rr = np.sqrt(c.lx ** 2 + c.lz ** 2)
            gill_c = mix(col("#ead9b5"), col("#b89a74"), smoothstep(40.0, 10.0, rr))
            alb = mix(alb, gill_c * gl[:, None], g)
            m = m * (1 - g)
        # a soft darker halo hugging each spot (the cap skin bunches up around it)
        ring = smoothstep(0.0, 0.5, m) * smoothstep(1.0, 0.5, m)
        alb = alb * (1 - 0.18 * ring)[:, None]
        spec = (self.gloss * (1 - 0.55 * m) * (1 - 0.6 * pores)).astype(F32)
        shin = np.where(m > 0.5, 18.0, 46.0).astype(F32)
        em = None
        if self.damage:
            sc, cr = damage_masks(c.lx, c.ly, c.lz, self.damage, self.seed)
            alb, spec = apply_damage(alb, spec, sc, cr)
            em = embers(c, sc, self.damage, self.seed)
        return dict(alb=alb, spec=spec, shin=shin, emis=em)


class FleshMat(Mat):
    """Inside of a mushroom (bites out of a cap, broken stems)."""
    bump = 0.8

    def __init__(self, color="#e2cfa6", seed=3, scorch=0.0):
        super().__init__(color=color)
        self.seed = seed
        self.scorch = scorch

    def height(self, lx, ly, lz, prim):
        return fbm(lx * 0.25, ly * 0.08, lz * 0.25, 2, self.seed) * 2.0

    def surface(self, c):
        fib = fbm(c.lx * 0.3, c.ly * 0.05, c.lz * 0.3, 3, self.seed)
        alb = self.color * (0.82 + 0.25 * fib)[:, None]
        if self.scorch:
            s = smoothstep(0.45, 0.7, fbm(c.lx * 0.02, c.ly * 0.02, c.lz * 0.02, 3, self.seed + 4))
            alb = mix(alb, col("#2a2018"), s * self.scorch)
        return dict(alb=alb, spec=np.full(c.n, 0.08, F32), shin=np.full(c.n, 10.0, F32))


class PlankWallMat(Mat):
    """Vertical planks wrapped around a vertical axis (house stems)."""
    bump = 1.0

    def __init__(self, n_planks=18, colors=("#c98d45", "#b7793a", "#d39b55", "#a86c33"),
                 seed=4, nails=(18.0, 150.0), moss=40.0, damage=0, dark_inside=False,
                 nail_col="#2b2522", stain=None):
        super().__init__()
        self.np = n_planks
        self.cols = [col(c) for c in colors]
        self.seed = seed
        self.nails = nails
        self.moss = moss
        self.damage = damage
        self.inside = dark_inside
        self.nail_col = col(nail_col)
        self.stain = None if stain is None else col(stain)

    def _uv(self, lx, ly, lz):
        th = np.arctan2(lx, lz)
        u = (th / (2 * np.pi) + 0.5) * self.np
        pi = np.floor(u)
        fu = u - pi
        r = np.sqrt(lx * lx + lz * lz)
        pw = 2 * np.pi * np.maximum(r, 1) / self.np  # plank width in units
        return u, pi, fu, pw

    def height(self, lx, ly, lz, prim):
        u, pi, fu, pw = self._uv(lx, ly, lz)
        seam = smoothstep(0.0, 1.6 / pw, fu) * smoothstep(1.0, 1.0 - 1.6 / pw, fu)
        bulge = np.sin(np.pi * fu) * 1.0
        grain = vnoise(u * 7.0, ly * 0.035, pi * 3.3, self.seed) * 0.8
        knots = smoothstep(0.8, 0.95, vnoise(u * 2.0, ly * 0.02, pi, self.seed + 6)) * 1.2
        h = seam * 2.6 + bulge + grain - knots
        for ny in self.nails:
            dx = (fu - 0.5) * pw
            dd = np.sqrt(dx * dx + (ly - ny) ** 2)
            h = h + smoothstep(2.6, 0.5, dd) * 1.4
        if self.damage:
            _, cr = damage_masks(lx, ly, lz, self.damage, self.seed, grain=True)
            h = h - cr * 2.5
        return h

    def surface(self, c):
        u, pi, fu, pw = self._uv(c.lx, c.ly, c.lz)
        hsh = hash01(pi.astype(np.int64), np.zeros_like(pi, np.int64), np.zeros_like(pi, np.int64), self.seed)
        base = np.zeros((c.n, 3), F32)
        for i, cc in enumerate(self.cols):
            sel = (hsh * len(self.cols)).astype(int) == i
            base[sel] = cc
        streak = vnoise(u * 9.0, c.ly * 0.03, pi * 1.7, self.seed + 2)
        fine = vnoise(u * 30.0, c.ly * 0.12, pi, self.seed + 3)
        alb = base * (0.78 + 0.3 * streak + 0.1 * fine)[:, None]
        rings = np.sin((u * 5.0 + c.ly * 0.02 + streak * 4) * 6.0) * 0.5 + 0.5
        alb = alb * (0.93 + 0.08 * rings)[:, None]
        seam = smoothstep(0.0, 1.8 / pw, fu) * smoothstep(1.0, 1.0 - 1.8 / pw, fu)
        alb = alb * (0.35 + 0.65 * seam)[:, None]
        knots = smoothstep(0.8, 0.95, vnoise(u * 2.0, c.ly * 0.02, pi, self.seed + 6))
        alb = alb * (1 - 0.45 * knots)[:, None]
        nail = np.zeros(c.n, F32)
        for ny in self.nails:
            dx = (fu - 0.5) * pw
            dd = np.sqrt(dx * dx + (c.ly - ny) ** 2)
            nail = np.maximum(nail, smoothstep(2.8, 1.6, dd))
        alb = mix(alb, self.nail_col, nail)
        if self.stain is not None:
            alb = alb * self.stain[None, :] * 1.6
        spec = 0.08 + 0.5 * nail
        shin = 12.0 + 40.0 * nail
        if self.moss > 0:
            mn = fbm(c.lx * 0.05, c.ly * 0.05, c.lz * 0.05, 4, self.seed + 30)
            m = smoothstep(self.moss, 0.0, c.ly + (mn - 0.5) * 50.0) * smoothstep(0.35, 0.6, mn)
            moss_c = mix(col("#4f6b1f"), col("#7c9a2e"), fbm(c.lx * 0.2, c.ly * 0.2, c.lz * 0.2, 2, self.seed + 31))
            alb = mix(alb, moss_c, m * 0.92)
        if self.inside:
            alb = alb * 0.55
        em = None
        if self.damage:
            sc, cr = damage_masks(c.lx, c.ly, c.lz, self.damage, self.seed, grain=True)
            alb, spec = apply_damage(alb, spec, sc, cr)
            em = embers(c, sc, self.damage, self.seed)
        return dict(alb=alb, spec=np.asarray(spec, F32), shin=np.asarray(shin, F32), emis=em)


class BoardMat(Mat):
    """Planks running along local x (axis=0) or y (axis=1) on a flat/box shape."""
    bump = 0.9

    def __init__(self, colors=("#7a4a2a", "#6b3f22", "#84522e"), width=14.0, axis=1,
                 seed=8, gap=1.2, damage=0, grain=1.0, text_mask=None, text_col="#2a1608",
                 text_rect=None, paint=None, nails=None):
        super().__init__()
        self.cols = [col(c) for c in colors]
        self.w = width
        self.axis = axis
        self.seed = seed
        self.gap = gap
        self.damage = damage
        self.grain = grain
        self.text = text_mask
        self.text_col = col(text_col) if isinstance(text_col, str) else text_col
        self.text_rect = text_rect
        self.paint = paint
        self.nails = nails

    def _coords(self, lx, ly, lz):
        # across = coordinate across the boards, along = along the grain
        if self.axis == 1:
            return lx, ly
        return ly, lx

    def _text(self, lx, ly):
        if self.text is None:
            return None
        x0, y0, x1, y1 = self.text_rect  # local rect (x0 left, y0 bottom)
        u = (lx - x0) / (x1 - x0)
        v = (y1 - ly) / (y1 - y0)
        return sample2d(self.text, u, v)

    def height(self, lx, ly, lz, prim):
        a, l = self._coords(lx, ly, lz)
        u = a / self.w
        pi = np.floor(u)
        fu = u - pi
        g = self.gap / self.w
        seam = smoothstep(0.0, g, fu) * smoothstep(1.0, 1.0 - g, fu)
        grain = vnoise(u * 6.0, l * 0.04, pi * 2.1 + lz * 0.05, self.seed) * 0.9 * self.grain
        h = seam * 1.8 + grain
        t = self._text(lx, ly)
        if t is not None:
            h = h - t * 0.8
        if self.damage:
            _, cr = damage_masks(lx, ly, lz, self.damage, self.seed)
            h = h - cr * 2.0
        return h

    def surface(self, c):
        a, l = self._coords(c.lx, c.ly, c.lz)
        u = a / self.w
        pi = np.floor(u)
        fu = u - pi
        hsh = hash01(pi.astype(np.int64), np.zeros_like(pi, np.int64), np.full(pi.shape, 5, np.int64), self.seed)
        base = np.zeros((c.n, 3), F32)
        for i, cc in enumerate(self.cols):
            base[(hsh * len(self.cols)).astype(int) == i] = cc
        if self.paint is not None:
            base[:] = col(self.paint) if isinstance(self.paint, str) else self.paint
        streak = vnoise(u * 8.0, l * 0.035, pi * 1.3, self.seed + 1)
        alb = base * (0.8 + 0.3 * streak * self.grain + 0.15 * (1 - self.grain))[:, None]
        g = self.gap / self.w
        seam = smoothstep(0.0, g * 1.3, fu) * smoothstep(1.0, 1.0 - g * 1.3, fu)
        alb = alb * (0.4 + 0.6 * seam)[:, None]
        spec = np.full(c.n, 0.07, F32)
        shin = np.full(c.n, 12.0, F32)
        if self.nails:
            nail = np.zeros(c.n, F32)
            for nyv in self.nails:
                dd = np.sqrt(((fu - 0.5) * self.w) ** 2 + (l - nyv) ** 2)
                nail = np.maximum(nail, smoothstep(2.4, 1.4, dd))
            alb = mix(alb, col("#2b2522"), nail)
            spec = spec + 0.5 * nail
        t = self._text(c.lx, c.ly)
        if t is not None:
            alb = mix(alb, self.text_col, t)
        if self.damage:
            sc, cr = damage_masks(c.lx, c.ly, c.lz, self.damage, self.seed)
            alb, spec = apply_damage(alb, spec, sc, cr)
        return dict(alb=alb, spec=spec, shin=shin)


class StoneMat(Mat):
    """Cobbled stones with mortar (door frames, chimneys, steps, rocks)."""
    bump = 1.0

    def __init__(self, colors=("#8d8a83", "#7b776f", "#9d968a", "#6f6c69"), freq=0.07, seed=12,
                 mortar="#4a443d", moss=0.35, mortar_w=0.08, rough=1.0, damage=0):
        super().__init__()
        self.cols = [col(c) for c in colors]
        self.f = freq
        self.seed = seed
        self.mortar = col(mortar)
        self.moss = moss
        self.mw = mortar_w
        self.rough = rough
        self.damage = damage

    def height(self, lx, ly, lz, prim):
        f = self.f
        f1, f2, cid, _ = voronoi(lx * f, ly * f, lz * f, self.seed)
        e = f2 - f1
        h = smoothstep(0.0, self.mw * 2.5, e) * 3.0
        h = h + fbm(lx * 0.3, ly * 0.3, lz * 0.3, 2, self.seed + 1) * 1.2 * self.rough
        return h

    def surface(self, c):
        f = self.f
        f1, f2, cid, _ = voronoi(c.lx * f, c.ly * f, c.lz * f, self.seed)
        e = f2 - f1
        base = np.zeros((c.n, 3), F32)
        for i, cc in enumerate(self.cols):
            base[(cid * len(self.cols)).astype(int) % len(self.cols) == i] = cc
        speck = fbm(c.lx * 0.4, c.ly * 0.4, c.lz * 0.4, 3, self.seed + 2)
        alb = base * (0.8 + 0.35 * speck)[:, None]
        mortar = smoothstep(self.mw, 0.0, e)
        alb = mix(alb, self.mortar, mortar)
        spec = np.full(c.n, 0.12, F32) * (1 - mortar)
        if self.moss > 0:
            mn = fbm(c.lx * 0.06, c.ly * 0.06, c.lz * 0.06, 3, self.seed + 40)
            m = smoothstep(0.25, 0.75, c.ny) * smoothstep(1 - self.moss, 1 - self.moss + 0.2, mn)
            m = np.maximum(m, mortar * smoothstep(0.55, 0.7, mn) * 0.8)
            alb = mix(alb, mix(col("#4b6a1d"), col("#86a334"), speck), m)
        if self.damage:
            sc, cr = damage_masks(c.lx, c.ly, c.lz, self.damage, self.seed)
            alb, spec = apply_damage(alb, spec, sc, cr)
        return dict(alb=alb, spec=spec, shin=np.full(c.n, 14.0, F32))


class MetalMat(Mat):
    """Wrought iron / brass: glossy with a little rust or patina."""
    bump = 0.5

    def __init__(self, color="#2e2c2e", rust="#6b3a1f", rust_amt=0.25, spec=0.7, shin=42.0, seed=21):
        super().__init__(color=color, spec=spec, shin=shin)
        self.rust = col(rust)
        self.amt = rust_amt
        self.seed = seed

    def height(self, lx, ly, lz, prim):
        return fbm(lx * 0.4, ly * 0.4, lz * 0.4, 2, self.seed) * 0.6

    def surface(self, c):
        r = smoothstep(1 - self.amt, 1.0, fbm(c.lx * 0.12, c.ly * 0.12, c.lz * 0.12, 3, self.seed))
        alb = mix(np.tile(self.color, (c.n, 1)), self.rust, r)
        return dict(alb=alb, spec=np.full(c.n, self.spec, F32) * (1 - 0.7 * r), shin=np.full(c.n, self.shin, F32))


class GlassMat(Mat):
    """Window glass: dark teal with diagonal glare streaks by day; `glow` colour for the
    night overlay (emissive is only used for the glow layer)."""

    def __init__(self, glow="#ffb060", tint="#22364a", glow_amt=1.0, broken=False, seed=31):
        super().__init__(color=tint)
        self.glow = col(glow)
        self.amt = glow_amt
        self.broken = broken
        self.seed = seed

    def surface(self, c):
        d = (c.lx + c.ly) * 0.07
        streak = smoothstep(0.35, 0.0, np.abs(np.sin(d) - 0.55)) * smoothstep(-0.6, 0.2, np.sin(d * 0.5 + 1.0))
        warm = fbm(c.lx * 0.08, c.ly * 0.08, c.lz * 0.08, 2, self.seed)
        sky = np.clip(0.5 + 0.02 * c.ly, 0, 1)
        alb = mix(self.color, col("#5f86a8"), 0.35 * sky)
        alb = mix(alb, col("#8a6236"), 0.3 * warm * smoothstep(0.0, -12.0, c.ly))
        alb = mix(alb, col("#dbeefa"), streak * 0.7)
        em = (self.glow * self.amt)[None, :] * (0.8 + 0.3 * warm)[:, None]
        if self.broken:
            f1, f2, cid, _ = voronoi(c.lx * 0.08, c.ly * 0.08, c.lz * 0.08, self.seed)
            hole = (cid > 0.4).astype(F32)
            alb = mix(alb, col("#0a0806"), hole)
            alb = mix(alb, col("#f0f6ff"), smoothstep(0.08, 0.0, f2 - f1) * (1 - hole) * 0.8)
            em = em * (1 - 0.25 * hole)[:, None]
        return dict(alb=alb, spec=np.full(c.n, 1.4, F32), shin=np.full(c.n, 80.0, F32), emis=em,
                    unlit=(alb * 0.15))


class BarkMat(Mat):
    """Tree bark: deep vertical ridges, grey-brown with moss on the shady side."""
    bump = 1.2

    def __init__(self, colors=("#5b4330", "#6e533b", "#4a3626"), seed=41, moss=0.4, freq=1.0):
        super().__init__()
        self.cols = [col(c) for c in colors]
        self.seed = seed
        self.moss = moss
        self.fq = freq

    def _ridge(self, lx, ly, lz):
        th = np.arctan2(lx, lz)
        r = np.sqrt(lx * lx + lz * lz) + 1e-3
        u = th * r * 0.18 * self.fq
        n1 = vnoise(u + vnoise(lx * 0.02, ly * 0.03, lz * 0.02, self.seed + 1) * 3.0, ly * 0.025 * self.fq, 0.5, self.seed)
        ridge = 1 - np.abs(n1 * 2 - 1)
        return ridge, u

    def height(self, lx, ly, lz, prim):
        ridge, u = self._ridge(lx, ly, lz)
        fine = vnoise(lx * 0.5, ly * 0.5, lz * 0.5, self.seed + 3)
        return ridge * 3.5 + fine * 0.6

    def surface(self, c):
        ridge, u = self._ridge(c.lx, c.ly, c.lz)
        n2 = fbm(c.lx * 0.08, c.ly * 0.03, c.lz * 0.08, 3, self.seed + 5)
        alb = mix(self.cols[2], self.cols[1], ridge)
        alb = mix(alb, self.cols[0], n2 * 0.5)
        lich = smoothstep(0.72, 0.85, fbm(c.lx * 0.1, c.ly * 0.1, c.lz * 0.1, 3, self.seed + 7))
        alb = mix(alb, col("#9aa58a"), lich * 0.55)
        if self.moss:
            mn = fbm(c.lx * 0.05, c.ly * 0.05, c.lz * 0.05, 3, self.seed + 9)
            m = smoothstep(0.55 - self.moss * 0.4, 0.8, mn) * smoothstep(0.2, -0.6, c.nx) * (1 - ridge * 0.5)
            m = np.maximum(m, smoothstep(30.0, 0.0, c.ly) * smoothstep(0.45, 0.7, mn))
            alb = mix(alb, mix(col("#3f5a1a"), col("#7a9a30"), n2), np.clip(m, 0, 1) * 0.9)
        return dict(alb=alb, spec=np.full(c.n, 0.05, F32), shin=np.full(c.n, 8.0, F32))


class LeafMat(Mat):
    """Leaf clumps: lots of small leaves (Worley cells) each with its own tilt and shade;
    colour varied per clump (prim kw 'tone')."""
    bump = 1.0

    def __init__(self, dark="#2f5e1c", mid="#4f8a2a", light="#8cc043", seed=51, freq=0.11):
        super().__init__()
        self.dark, self.mid, self.light = col(dark), col(mid), col(light)
        self.seed = seed
        self.f = freq

    def height(self, lx, ly, lz, prim):
        f = self.f
        f1, f2, cid, (vx, vy, vz) = voronoi(lx * f, ly * f, lz * f, self.seed)
        dome = 1 - smoothstep(0.0, 0.7, f1)
        tilt = (vx * (cid - 0.5) + vy * (0.5 - cid)) * 2.0
        return dome * 3.2 + tilt * 1.2

    def surface(self, c):
        f = self.f
        f1, f2, cid, _ = voronoi(c.lx * f, c.ly * f, c.lz * f, self.seed)
        tone = c.kw.get("tone", 0.5) + (cid - 0.5) * 0.55
        alb = mix(self.dark, self.mid, smoothstep(0.0, 0.55, tone))
        alb = mix(alb, self.light, smoothstep(0.55, 1.05, tone) * 0.9)
        edge = smoothstep(0.07, 0.0, f2 - f1)
        alb = alb * (1 - 0.45 * edge)[:, None]
        big = fbm(c.x * 0.02, c.y * 0.02, c.z * 0.02, 3, self.seed + 3)
        alb = alb * (0.82 + 0.34 * big)[:, None]
        alb = mix(alb, col("#c2d860"), np.clip(c.ny, 0, 1) ** 2 * 0.22)
        spec = np.full(c.n, 0.28, F32) * (1 - edge)
        return dict(alb=alb, spec=spec, shin=np.full(c.n, 26.0, F32))


class NoiseMat(Mat):
    """Generic organic surface: two-colour fbm (dirt, cloth, moss, grass, flesh)."""

    def __init__(self, a, b, freq=0.05, seed=61, bump=0.6, bump_freq=0.2, spec=0.06, shin=10.0,
                 octaves=3, bump_amt=1.5, stripes=None):
        super().__init__(spec=spec, shin=shin, bump=bump)
        self.a, self.b = col(a), col(b)
        self.f = freq
        self.seed = seed
        self.bf = bump_freq
        self.oct = octaves
        self.ba = bump_amt
        self.stripes = stripes

    def height(self, lx, ly, lz, prim):
        return fbm(lx * self.bf, ly * self.bf, lz * self.bf, 2, self.seed + 1) * self.ba

    def surface(self, c):
        t = fbm(c.lx * self.f, c.ly * self.f, c.lz * self.f, self.oct, self.seed)
        alb = mix(self.a, self.b, smoothstep(0.25, 0.75, t))
        if self.stripes is not None:
            w, cols_ = self.stripes
            k = (np.floor(c.lx / w).astype(np.int64)) % len(cols_)
            sc = np.stack([col(x) for x in cols_])[k]
            alb = sc * (0.85 + 0.3 * t)[:, None]
        return dict(alb=alb, spec=np.full(c.n, self.spec, F32), shin=np.full(c.n, self.shin, F32))


class EmissiveMat(Mat):
    """A flame / glowing thing: bright albedo plus glow."""

    def __init__(self, color="#ffd27a", glow="#ffb347", amt=1.2):
        super().__init__(color=color)
        self.g = col(glow)
        self.amt = amt

    def surface(self, c):
        alb = np.tile(self.color * 0.5, (c.n, 1))
        return dict(alb=alb, spec=np.zeros(c.n, F32), shin=np.ones(c.n, F32),
                    emis=np.tile(self.g * self.amt, (c.n, 1)), unlit=np.tile(self.color * 0.75, (c.n, 1)))


def sample2d(img, u, v):
    """Bilinear sample of a 2D float array at normalised coords (0..1); 0 outside."""
    h, w = img.shape
    x = u * (w - 1)
    y = v * (h - 1)
    inside = (u >= 0) & (u <= 1) & (v >= 0) & (v <= 1)
    x = np.clip(x, 0, w - 1.001)
    y = np.clip(y, 0, h - 1.001)
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = (x - x0).astype(F32)
    fy = (y - y0).astype(F32)
    a = img[y0, x0] * (1 - fx) + img[y0, x0 + 1] * fx
    b = img[y0 + 1, x0] * (1 - fx) + img[y0 + 1, x0 + 1] * fx
    return np.where(inside, a * (1 - fy) + b * fy, 0).astype(F32)


def text_mask(text, size=120, pad=10, stroke=0, font=FONT_PATH):
    """White-on-black text (float 0..1), tightly cropped, for painted/carved signs."""
    f = ImageFont.truetype(font, size)
    tmp = Image.new("L", (size * (len(text) + 2), size * 2), 0)
    d = ImageDraw.Draw(tmp)
    d.text((pad, pad), text, font=f, fill=255, stroke_width=stroke, stroke_fill=255)
    bb = tmp.getbbox()
    im = tmp.crop((bb[0] - pad, bb[1] - pad, bb[2] + pad, bb[3] + pad))
    im = im.filter(ImageFilter.GaussianBlur(1.0))
    return np.asarray(im, F32) / 255.0


def icon_mask(kind, size=160):
    """Simple emblems for hut plaques: flower, axe, shield, skull, coin."""
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    s = size
    if kind == "flower":
        for i in range(6):
            a = i * math.pi / 3
            cx, cy = s / 2 + math.cos(a) * s * 0.22, s / 2 + math.sin(a) * s * 0.22
            d.ellipse((cx - s * 0.15, cy - s * 0.15, cx + s * 0.15, cy + s * 0.15), fill=170)
        d.ellipse((s * 0.36, s * 0.36, s * 0.64, s * 0.64), fill=255)
    elif kind == "axe":
        d.line((s * 0.3, s * 0.85, s * 0.68, s * 0.2), fill=150, width=int(s * 0.1))
        d.polygon([(s * 0.5, s * 0.18), (s * 0.82, s * 0.08), (s * 0.9, s * 0.42), (s * 0.66, s * 0.4)], fill=255)
    elif kind == "shield":
        d.polygon([(s * 0.2, s * 0.15), (s * 0.8, s * 0.15), (s * 0.8, s * 0.5), (s * 0.5, s * 0.9), (s * 0.2, s * 0.5)], fill=255)
        d.rectangle((s * 0.45, s * 0.25, s * 0.55, s * 0.72), fill=120)
        d.rectangle((s * 0.3, s * 0.38, s * 0.7, s * 0.48), fill=120)
    elif kind == "skull":
        d.ellipse((s * 0.2, s * 0.12, s * 0.8, s * 0.66), fill=255)
        d.rectangle((s * 0.32, s * 0.55, s * 0.68, s * 0.82), fill=255)
        d.ellipse((s * 0.3, s * 0.32, s * 0.46, s * 0.5), fill=0)
        d.ellipse((s * 0.54, s * 0.32, s * 0.7, s * 0.5), fill=0)
        d.polygon([(s * 0.5, s * 0.52), (s * 0.45, s * 0.62), (s * 0.55, s * 0.62)], fill=0)
        for i in range(3):
            x = s * (0.39 + i * 0.11)
            d.line((x, s * 0.68, x, s * 0.82), fill=0, width=int(s * 0.03))
    elif kind == "coin":
        d.ellipse((s * 0.12, s * 0.12, s * 0.88, s * 0.88), fill=255)
        d.ellipse((s * 0.24, s * 0.24, s * 0.76, s * 0.76), fill=160)
    im = im.filter(ImageFilter.GaussianBlur(1.2))
    return np.asarray(im, F32) / 255.0


class DecalMat(Mat):
    """Flat painted plaque: background colour + an emblem mask in a second colour."""
    bump = 0.6

    def __init__(self, bg, fg, mask, radius, fg2=None, seed=71):
        super().__init__(color=bg)
        self.fg = col(fg)
        self.fg2 = col(fg2) if fg2 else self.fg * 0.6
        self.mask = mask
        self.r = radius
        self.seed = seed

    def _m(self, lx, ly):
        u = lx / (2 * self.r) + 0.5
        v = 0.5 - ly / (2 * self.r)
        return sample2d(self.mask, u, v)

    def height(self, lx, ly, lz, prim):
        return self._m(lx, ly) * 1.2 + fbm(lx * 0.3, ly * 0.3, lz * 0.3, 2, self.seed) * 0.4

    def surface(self, c):
        m = self._m(c.lx, c.ly)
        alb = mix(self.color, self.fg2, smoothstep(0.3, 0.7, m))
        alb = mix(alb, self.fg, smoothstep(0.75, 0.95, m))
        wear = fbm(c.lx * 0.1, c.ly * 0.1, c.lz * 0.1, 3, self.seed)
        alb = alb * (0.85 + 0.25 * wear)[:, None]
        return dict(alb=alb, spec=np.full(c.n, 0.25, F32), shin=np.full(c.n, 24.0, F32))


# =============================================================================
# Shape helpers used by several assets
# =============================================================================

def arch2d(x, y, half_w, straight_h):
    """2D distance to an arch (rectangle 0..straight_h with a half-circle on top)."""
    rect = np.maximum(np.abs(x) - half_w, np.maximum(-y, y - straight_h))
    circ = np.sqrt(x * x + (y - straight_h) ** 2) - half_w
    return np.where(y > straight_h, circ, np.minimum(rect, np.maximum(circ, -1e9)))


def extrude(d2, z, half_depth, round_=0.0):
    w = np.abs(z) - half_depth
    return np.minimum(np.maximum(d2, w), 0) + np.sqrt(np.maximum(d2, 0) ** 2 + np.maximum(w, 0) ** 2) - round_


def on_wall(theta, radius, y, inset=0.0):
    """Position + rotation for something attached to a vertical round wall at angle theta
    (0 = facing the viewer). Local z points out of the wall."""
    r = radius - inset
    return (r * math.sin(theta), y, r * math.cos(theta)), rot_y(theta)


def cap_sdf(rx, ry_up, ry_lo, cut, rz=None, round_=8.0, droop=0.0):
    """Mushroom cap centred at the local origin (widest at y=0), cut flat at y=-cut."""
    rz = rx if rz is None else rz

    def f(x, y, z):
        yy = y + droop * (np.sqrt(x * x + z * z) / rx) ** 2
        d_up = sd_ellipsoid(x, yy, z, rx, ry_up, rz)
        d_lo = sd_ellipsoid(x, yy, z, rx, ry_lo, rz)
        d = np.where(yy > 0, d_up, d_lo)
        return smax(d, -cut - y, round_)
    return f


def stem_profile_sdf(r_bot, r_top, height, bulge=6.0, shell=None):
    def f(x, y, z):
        t = np.clip(y / height, 0, 1)
        r = r_bot + (r_top - r_bot) * t + bulge * np.sin(np.pi * t)
        d = (np.sqrt(x * x + z * z) - r) * 0.97
        d = np.maximum(d, np.maximum(-y, y - height))
        if shell is not None:
            d = np.maximum(d, -(d + shell))
        return d
    return f


# =============================================================================
# Mushroom houses (red = yours, blue = the neighbor's)
# =============================================================================

HOUSE_TILT = 20.0
HOUSE_BASE_OFF = 64        # node origin is 32 world px (64 here) below the stem centre
HOUSE_STEM = dict(r_bot=98.0, r_top=88.0, h=230.0)
HOUSE_CAP = dict(y=248.0, rx=186.0, ry_up=116.0, ry_lo=58.0, cut=28.0, rz=158.0)


def _house_style(team):
    if team == "red":
        return dict(
            cap=("#d8201f", "#e8483a", "#9d1414", "#f3e5c6"), spot_keep=0.18,
            planks=("#d39a52", "#c4864a", "#deae68", "#b27a3e"), stain=None,
            door=("#6b4226", "#5d3920", "#774a2b"), glow="#ffb35c", frame_stone=("#a29a8c", "#8f897e", "#b3aa99", "#7d776d"),
            metal="#2d2a2a", seed=101)
    return dict(
        cap=("#2a5be0", "#4a78ef", "#18379a", "#e4ecf4"), spot_keep=0.3,
        planks=("#94766a", "#84665c", "#a08074", "#765a50"), stain=None,
        door=("#3d2c35", "#33242c", "#47333d"), glow="#a77bff", frame_stone=("#7c7c88", "#6b6b78", "#8a8996", "#5f5e6b"),
        metal="#1f1d24", seed=202)


def build_house(team, dmg=0):
    """dmg: 0 intact, 1 damaged, 2 badly damaged."""
    new_scene()
    st = _house_style(team)
    seed = st["seed"]
    S = HOUSE_STEM
    C = HOUSE_CAP
    capc = st["cap"]
    cap_mat = CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed, damage=dmg, spot_keep=st["spot_keep"],
                     spot_freq=0.021, spot_size=0.34, height_span=C["ry_up"] + C["cut"])
    flesh = FleshMat(scorch=0.5 if dmg else 0.0)
    wall_mat = PlankWallMat(n_planks=20, colors=st["planks"], seed=seed + 1, damage=dmg,
                            nails=(20.0, 172.0), moss=46.0)
    stone = StoneMat(colors=st["frame_stone"], freq=0.085, seed=seed + 2, moss=0.45, damage=dmg)
    door_mat = BoardMat(colors=st["door"], width=13.0, axis=1, seed=seed + 3, damage=dmg)
    iron = MetalMat(color=st["metal"], rust_amt=0.3 if team == "red" else 0.15, seed=seed + 4)
    brass = MetalMat(color="#c79a3a", rust="#5d6b3a", rust_amt=0.15, spec=1.0, shin=60.0, seed=seed + 5)
    glass = GlassMat(glow=st["glow"], broken=(dmg >= 2), seed=seed + 6)
    frame_wood = BoardMat(colors=("#8a5a33", "#7b4f2c"), width=9.0, axis=0, seed=seed + 7, damage=dmg)

    # --- stem (hollow shell so damage holes show the dark inside)
    shell = Prim(stem_profile_sdf(S["r_bot"], S["r_top"], S["h"], shell=9.0), wall_mat)
    holes = []
    door_hw, door_sh = 33.0, 96.0
    holes.append(Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 1, door_sh), z - 100.0, 40.0), flesh))
    win_y = 150.0
    win_r = 21.0
    windows = []
    for i, th in enumerate((-0.74, 0.74)):
        pos, M = on_wall(th, S["r_bot"] - 4, win_y)
        holes.append(Prim(lambda x, y, z: sd_cyl(x, z, y, win_r - 1, 30.0), flesh, pos=pos, M=M))
        fpos, _ = on_wall(th, S["r_bot"] + 1.0, win_y)
        frame = Prim(lambda x, y, z: sd_torus_front(x, y, z, win_r + 2.0, 6.0), frame_wood, pos=fpos, M=M)
        gpos, _ = on_wall(th, S["r_bot"] - 6.0, win_y)
        gl = Prim(lambda x, y, z: sd_cyl(x, z, y, win_r + 1, 2.0), glass, pos=gpos, M=M)
        mull = Prim(lambda x, y, z: np.minimum(sd_box(x, y, z, 1.6, win_r, 1.8), sd_box(x, y, z, win_r, 1.6, 1.8)),
                    frame_wood, pos=on_wall(th, S["r_bot"] - 4.0, win_y)[0], M=M)
        sill = Prim(lambda x, y, z: sd_box(x, y, z, win_r + 8, 3.5, 6.0, 1.5), frame_wood,
                    pos=on_wall(th, S["r_bot"] + 3.0, win_y - win_r - 6)[0], M=M)
        windows.append(Bound(U(frame, gl, mull, sill), bsphere(*fpos, win_r + 20)))
    # damage holes (missing planks)
    if dmg >= 1:
        specs = [(-1.02, 56.0, 32.0, 22.0)]
        if dmg >= 2:
            specs += [(-1.2, 168.0, 22.0, 16.0), (0.8, 46.0, 28.0, 26.0), (1.1, 110.0, 30.0, 16.0)]
        for i, (th, y, h, w) in enumerate(specs):
            pos, M = on_wall(th, S["r_bot"], y)

            def hole_f(x, y, z, h=h, w=w, i=i):
                jag = (vnoise(x * 0.45, z * 0.1 + i * 7.0, 0.5, 300 + i) - 0.5) * 16.0
                return sd_box(x, y - jag * np.sign(y), z, w, h, 24.0, 1.0)
            holes.append(Prim(hole_f, wall_mat, pos=pos, M=M))
    stem = Sub(shell, U(*holes))

    # foundation stones ring
    found = Prim(lambda x, y, z: sd_torus(x, y * 1.4, z, S["r_bot"] + 4.0, 11.0) / 1.4, stone, pos=(0, 2.0, 0))

    # --- door
    door_z = S["r_bot"] - 5.0
    if dmg >= 2:
        door_M = rot_y(-0.5)
        hinge = np.array([-door_hw + 3, 0.0, door_z])
        door_pos = hinge + door_M @ np.array([door_hw - 3, 0.0, 0.0])
    else:
        door_M = None
        door_pos = np.array([0.0, 0.0, door_z])
    panel = Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 2.0, door_sh), z, 3.5, 0.8), door_mat,
                 pos=door_pos, M=door_M)
    straps = Prim(lambda x, y, z: np.minimum(sd_box(x + 6, y - 22, z - 4, door_hw - 12, 3.0, 1.4, 0.8),
                                             sd_box(x + 6, y - 92, z - 4, door_hw - 12, 3.0, 1.4, 0.8)),
                  iron, pos=door_pos, M=door_M)
    knob = Prim(lambda x, y, z: sd_sphere(x - 20, y - 58, z - 6.0, 4.2), brass, pos=door_pos, M=door_M)
    peep = Prim(lambda x, y, z: sd_torus_front(x, y - 104, z - 4.5, 7.5, 2.4), iron, pos=door_pos, M=door_M)
    peep_glass = Prim(lambda x, y, z: sd_box(x, y - 104, z - 2.5, 7.5, 7.5, 1.0), glass, pos=door_pos, M=door_M)
    door_parts = [panel, straps, knob, peep, peep_glass]
    if team == "blue":
        studs = []
        for sy_ in (40.0, 70.0):
            for sx_ in (-18.0, 0.0, 18.0):
                studs.append((sx_, sy_))
        door_parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_sphere(x - a, y - b, z - 4.5, 3.0) for a, b in studs]), axis=0),
                               iron, pos=door_pos, M=door_M))
    door = Bound(U(*door_parts), bbox(-door_hw - 40, door_hw + 40, -5, door_sh + door_hw + 10, door_z - 40, door_z + 30))
    # stone arch frame
    frame = Prim(lambda x, y, z: smax(extrude(np.abs(arch2d(x, y, door_hw + 6.0, door_sh)) - 7.0, z, 8.0, 1.5), -y, 2.0),
                 stone, pos=(0, 0, S["r_bot"] - 2.0))
    step1 = Prim(lambda x, y, z: sd_box(x, y, z, 46.0, 5.0, 15.0, 3.0), stone, pos=(0, 3.0, S["r_bot"] + 12.0))
    step2 = Prim(lambda x, y, z: sd_box(x, y, z, 30.0, 4.0, 10.0, 2.5), StoneMat(colors=st["frame_stone"], freq=0.12, seed=seed + 9, moss=0.6),
                 pos=(2.0, 2.0, S["r_bot"] + 34.0), M=rot_y(0.08))

    # --- cap
    cap = Prim(cap_sdf(C["rx"], C["ry_up"], C["ry_lo"], C["cut"], rz=C["rz"]), cap_mat, pos=(0, C["y"], 0))
    if dmg >= 1:
        bites = [Prim(lambda x, y, z: sd_sphere(x, y, z, 30.0), flesh, pos=(120.0, C["y"] - 20, 120.0))]
        if dmg >= 2:
            bites.append(Prim(lambda x, y, z: sd_sphere(x, y, z, 40.0), flesh, pos=(-150.0, C["y"] + 10, 80.0)))
            bites.append(Prim(lambda x, y, z: sd_sphere(x, y, z, 26.0), flesh, pos=(30.0, C["y"] - 10, 182.0)))
        cap = Sub(cap, U(*bites), k=3.0)

    # --- chimney
    chx, chz = (118.0, -40.0) if team == "red" else (-112.0, -44.0)
    ch_h = 0.0 if dmg >= 2 else 1.0
    ch_M = rot_z(-0.08 if team == "red" else 0.16)
    ch_top = 70.0 + 40.0 * ch_h
    chim_stone = StoneMat(colors=("#9a5a44", "#8a4c3a", "#a86a50", "#7a4232") if team == "red" else ("#5f6070", "#525363", "#6c6d7c", "#48495a"),
                          freq=0.11, seed=seed + 11, moss=0.3, mortar_w=0.12, damage=dmg)
    ch_base_y = C["y"] + 30.0
    chim = Prim(lambda x, y, z: sd_cyl(x, y - ch_top / 2, z, 15.0, ch_top / 2, 2.0), chim_stone, pos=(chx, ch_base_y, chz), M=ch_M)
    chim_lip = Prim(lambda x, y, z: sd_torus(x, y - ch_top, z, 15.0, 4.5), chim_stone, pos=(chx, ch_base_y, chz), M=ch_M)
    soot = Prim(lambda x, y, z: sd_cyl(x, y - ch_top - 1, z, 11.0, 3.0), Mat(color="#120c0a", spec=0.0), pos=(chx, ch_base_y, chz), M=ch_M)
    chimney = Bound(Sub(U(chim, chim_lip), soot), bsphere(chx, ch_base_y + ch_top / 2, chz, ch_top / 2 + 30))

    parts = [stem, found, door, frame, step1, step2, cap, chimney] + windows

    # --- team details
    if team == "red":
        # flower box under the left window + a lantern by the door
        pos, M = on_wall(-0.74, S["r_bot"] + 8.0, win_y - win_r - 16)
        box = Prim(lambda x, y, z: sd_box(x, y, z, 26.0, 7.0, 8.0, 1.5), BoardMat(colors=("#9b3b26", "#8a3320"), width=8.0, axis=0, seed=seed + 12), pos=pos, M=M)
        soil = Prim(lambda x, y, z: sd_box(x, y - 6.0, z, 23.0, 2.5, 6.0), NoiseMat("#3a2616", "#5a3c22", freq=0.3), pos=pos, M=M)
        fl = []
        for i in range(6):
            fx = -19 + i * 7.6 + (hash_scalar(i, seed=5) - 0.5) * 3
            fy = 12 + hash_scalar(i, seed=6) * 6
            fl.append((fx, fy, (hash_scalar(i, seed=7) - 0.5) * 6))
        flowers = Prim(lambda x, y, z: np.min(np.stack([sd_sphere(x - a, y - b, z - c, 4.6) for a, b, c in fl]), axis=0),
                       NoiseMat("#e8322a", "#ff6a3a", freq=0.4, spec=0.3, shin=20.0), pos=pos, M=M)
        leaves = Prim(lambda x, y, z: np.min(np.stack([sd_ellipsoid(x - a, y - b + 5, z - c, 5.0, 3.0, 4.0) for a, b, c in fl]), axis=0),
                      NoiseMat("#3c7a22", "#6aa63a", freq=0.4), pos=pos, M=M)
        parts.append(Bound(U(box, soil, flowers, leaves), bsphere(*pos, 50)))
        lpos, lM = on_wall(0.56, S["r_bot"] + 2.0, 104.0)
        bracket = Prim(lambda x, y, z: np.minimum(sd_box(x, y + 2, z - 9, 2.0, 2.0, 11.0), sd_box(x, y - 2, z - 1, 5.0, 8.0, 2.0)), iron, pos=lpos, M=lM)
        lant_frame = Prim(lambda x, y, z: smax(sd_box(x, y + 14, z - 20, 7.0, 9.0, 7.0, 1.0),
                                               -np.minimum(sd_box(x, y + 14, z - 20, 5.0, 7.0, 9.0), sd_box(x, y + 14, z - 20, 9.0, 7.0, 5.0)), 0.5),
                          iron, pos=lpos, M=lM)
        lant_roof = Prim(lambda x, y, z: sd_cone(x, y + 2, z - 20, 3.5, 10.0, 2.0), iron, pos=lpos, M=lM)
        lant_glass = Prim(lambda x, y, z: sd_box(x, y + 14, z - 20, 5.5, 7.0, 5.5), GlassMat(glow="#ffc070", tint="#5a4630", glow_amt=1.4), pos=lpos, M=lM)
        parts.append(Bound(U(bracket, lant_frame, lant_roof, lant_glass), bsphere(lpos[0], lpos[1] - 10, lpos[2] + 15, 40)))
    else:
        # sharpened stakes around the base + a skull plaque over the door
        stakes = []
        for i in range(9):
            th = -1.45 + i * (2.9 / 8)
            if abs(th) < 0.42:
                continue
            ln = 34 + hash_scalar(i, seed=11) * 14
            stakes.append((th, ln))
        stake_mat = BoardMat(colors=("#5a4636", "#4c3a2c"), width=6.0, axis=1, seed=seed + 13)
        sk = []
        for th, ln in stakes:
            pos, M = on_wall(th, S["r_bot"] + 12.0, ln / 2)
            sk.append(Prim(lambda x, y, z, ln=ln: sd_cone(x, y, z, ln / 2, 5.5, 0.8), stake_mat, pos=pos, M=M @ rot_x(0.35)))
        parts.append(U(*sk))
        ppos = (0.0, door_sh + door_hw + 22.0, S["r_bot"] - 4.0)
        plaque = Prim(lambda x, y, z: sd_cyl(x, z, y, 15.0, 2.5, 1.0), DecalMat("#d8d2c0", "#1a1414", icon_mask("skull"), 15.0, fg2="#5a5048"),
                      pos=ppos)
        parts.append(plaque)

    scene = U(*parts)
    return scene


def render_house(team, dmg):
    H, W = 520, 440
    cam = Cam(W, H, (W / 2, H - HOUSE_BASE_OFF), tilt=HOUSE_TILT)
    scene = build_house(team, dmg)
    res = render(scene, cam, bounds=(-200, 200, -10, 420, -200, 200), shadow_pad=(430, 300),
                 shadow_center=(0.0, HOUSE_BASE_OFF))
    return res, cam


def build_house_ruin(team):
    """Destroyed house: jagged stump of broken planks, the cap fallen on its side,
    planks, cap chunks and stones scattered around, everything scorched."""
    new_scene()
    st = _house_style(team)
    seed = st["seed"] + 50
    S = HOUSE_STEM
    C = HOUSE_CAP
    capc = st["cap"]
    cap_mat = CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed, damage=3, spot_keep=st["spot_keep"],
                     spot_freq=0.021, spot_size=0.34, height_span=C["ry_up"] + C["cut"])
    chunk_mat = CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed + 1, damage=2, spot_keep=st["spot_keep"],
                       spot_freq=0.05, spot_size=0.34, height_span=30.0)
    flesh = FleshMat(scorch=0.7)
    wall_mat = PlankWallMat(n_planks=20, colors=st["planks"], seed=seed + 2, damage=3, nails=(20.0,), moss=46.0)
    stone = StoneMat(colors=st["frame_stone"], freq=0.085, seed=seed + 3, moss=0.3, damage=2)
    board = BoardMat(colors=tuple("#%02x%02x%02x" % tuple(int(v * 255 * 0.72) for v in col(c_)) for c_ in st["planks"]),
                     width=30.0, axis=0, seed=seed + 4, damage=3)
    door_mat = BoardMat(colors=st["door"], width=13.0, axis=1, seed=seed + 5, damage=2)
    n_pl = 20

    def stump_f(x, y, z):
        th = np.arctan2(x, z)
        k = np.floor((th / (2 * np.pi) + 0.5) * n_pl)
        hh = 30.0 + 95.0 * hash01(k.astype(np.int32), np.zeros_like(k, np.int32), np.zeros_like(k, np.int32), seed + 9) ** 1.5
        hh = np.where(np.abs(th) < 0.42, 12.0, hh)  # the door gap
        base = stem_profile_sdf(S["r_bot"], S["r_top"], S["h"], shell=10.0)(x, y, z)
        return np.maximum(base, (y - hh) * 0.7)
    stump = Prim(stump_f, wall_mat)
    found = Prim(lambda x, y, z: sd_torus(x, y * 1.4, z, S["r_bot"] + 4.0, 11.0) / 1.4, stone, pos=(0, 2.0, 0))
    # fallen cap, slumped back against the stump: the gills face us
    capM = rot_z(0.2) @ rot_x(-0.62)
    cap_mat.gill_y = -C["cut"]
    cap = Prim(cap_sdf(C["rx"] * 0.92, C["ry_up"] * 0.85, C["ry_lo"], C["cut"], rz=C["rz"] * 0.92), cap_mat,
               pos=(14.0, 96.0, -70.0), M=capM)
    bites = U(Prim(lambda x, y, z: sd_sphere(x, y, z, 58.0), flesh, pos=(-165.0, 120.0, -40.0)),
              Prim(lambda x, y, z: sd_sphere(x, y, z, 40.0), flesh, pos=(120.0, 40.0, 40.0)),
              Prim(lambda x, y, z: sd_sphere(x, y, z, 34.0), flesh, pos=(-60.0, 200.0, -120.0)))
    cap = Sub(cap, bites, k=4.0)
    parts = [stump, found, cap]
    # debris planks lying around
    planks = [(-150, 12, 70, 0.4, 0.15, 46), (-120, 9, 120, -0.9, -0.1, 40), (130, 10, 110, 0.7, 0.08, 52),
              (175, 8, 40, -0.2, 0.05, 36), (-60, 7, 150, 1.3, 0.12, 30), (60, 18, 128, -0.5, 0.35, 38)]
    for i, (x0, y0, z0, ry, rz_, ln) in enumerate(planks):
        parts.append(Prim(lambda x, y, z, ln=ln: sd_box(x, y, z, ln, 4.0, 13.0, 1.5), board,
                          pos=(x0, y0, z0), M=rot_y(ry) @ rot_z(rz_)))
    # cap chunks: broken shards showing flesh on the break
    chunks = [(-175, 4, 20, 30, 16, 24), (150, 3, 150, 24, 13, 20), (-100, 2, 175, 18, 10, 16), (205, 3, -20, 26, 14, 20)]
    for i, (x0, y0, z0, a, b, c_) in enumerate(chunks):
        M = rot_y(i * 1.3 + 0.4) @ rot_z(0.3 * (i % 2) - 0.15)
        shard = Prim(lambda x, y, z, a=a, b=b, c_=c_: sd_ellipsoid(x, y, z, a, b, c_), chunk_mat, pos=(x0, y0, z0), M=M)
        cut = Prim(lambda x, y, z, a=a: sd_box(x - a * 0.9, y, z, a * 0.6, 40.0, 40.0), flesh, pos=(x0, y0, z0), M=M)
        parts.append(Sub(shard, cut))
    # the door, fallen flat in front
    parts.append(Prim(lambda x, y, z: extrude(arch2d(x, y + 60, 31.0, 96.0), z, 3.5, 0.8), door_mat,
                      pos=(-10.0, 5.0, 150.0), M=rot_y(0.25) @ rot_x(-1.45)))
    # stones from the door frame
    rng = np.random.default_rng(seed)
    for i in range(9):
        a = rng.uniform(-0.9, 0.9)
        r = rng.uniform(100, 165)
        parts.append(Prim(lambda x, y, z, s_=rng.uniform(7, 12): sd_ellipsoid(x, y, z, s_ * 1.3, s_, s_ * 1.1), stone,
                          pos=(r * math.sin(a), 4.0, r * math.cos(a)), M=rot_y(rng.uniform(0, 3))))
    scene = U(*parts)
    ground_cut = Prim(lambda x, y, z: -y, stone)
    return Inter(scene, ground_cut)


def render_house_ruin(team):
    H, W = 420, 500
    cam = Cam(W, H, (W / 2, H - HOUSE_BASE_OFF), tilt=HOUSE_TILT)
    scene = build_house_ruin(team)
    res = render(scene, cam, bounds=(-250, 250, -5, 330, -230, 230), shadow_pad=(430, 300),
                 shadow_center=(0.0, HOUSE_BASE_OFF), relax=0.75)
    return res, cam


# =============================================================================
# Shop (tall red bell cap, "SHOP" sign)
# =============================================================================

SHOP_BASE_OFF = 48  # footprint centre is 24 world px above the node origin


def build_shop():
    new_scene()
    seed = 303
    cap_mat = CapMat("#d8201f", "#ea4a3a", "#9a1515", "#f3e5c6", seed=seed, spot_freq=0.026, spot_size=0.34,
                     spot_keep=0.15, height_span=330.0)
    wall = PlankWallMat(n_planks=16, colors=("#d39a52", "#c4864a", "#deae68", "#b27a3e"), seed=seed + 1,
                        nails=(18.0, 200.0), moss=36.0)
    stone = StoneMat(freq=0.09, seed=seed + 2, moss=0.45, colors=("#a29a8c", "#8f897e", "#b3aa99", "#7d776d"))
    door_mat = BoardMat(colors=("#5b8a3a", "#4f7d33", "#669644"), width=12.0, axis=1, seed=seed + 3)
    iron = MetalMat(color="#2d2a2a", seed=seed + 4)
    brass = MetalMat(color="#c79a3a", rust="#5d6b3a", rust_amt=0.15, spec=1.0, shin=60.0, seed=seed + 5)
    glass = GlassMat(glow="#ffbe6a", seed=seed + 6)
    trim = BoardMat(colors=("#8a5a33", "#7b4f2c"), width=9.0, axis=0, seed=seed + 7)
    r_bot, r_top, h = 82.0, 72.0, 262.0
    stem = Prim(stem_profile_sdf(r_bot, r_top, h, bulge=5.0), wall)
    door_hw, door_sh = 30.0, 86.0
    door_hole = Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 1, door_sh), z - 90.0, 30.0), stone)
    stem = Sub(stem, door_hole)
    found = Prim(lambda x, y, z: sd_torus(x, y * 1.4, z, r_bot + 3.0, 10.0) / 1.4, stone, pos=(0, 2.0, 0))
    panel = Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 2.0, door_sh), z, 3.5, 0.8), door_mat, pos=(0, 0, r_bot - 6.0))
    knob = Prim(lambda x, y, z: sd_sphere(x - 18, y - 52, z - 5.5, 4.0), brass, pos=(0, 0, r_bot - 6.0))
    door_win = Prim(lambda x, y, z: sd_cyl(x, z, y - 92, 11.0, 1.5), glass, pos=(0, 0, r_bot - 3.5))
    door_win_f = Prim(lambda x, y, z: sd_torus_front(x, y - 92, z, 11.0, 2.4), brass, pos=(0, 0, r_bot - 3.0))
    frame = Prim(lambda x, y, z: smax(extrude(np.abs(arch2d(x, y, door_hw + 6.0, door_sh)) - 6.5, z, 7.0, 1.5), -y, 2.0),
                 stone, pos=(0, 0, r_bot - 2.0))
    step = Prim(lambda x, y, z: sd_box(x, y, z, 44.0, 5.0, 14.0, 3.0), stone, pos=(0, 3.0, r_bot + 10.0))
    # SHOP sign board on two chains below the cap
    tm = text_mask("SHOP", size=150, pad=12)
    sign_mat = BoardMat(colors=("#f0dfb5", "#e8d4a6", "#f4e6c4"), width=14.0, axis=0, seed=seed + 8, grain=0.5,
                        text_mask=tm, text_col="#a31616", text_rect=(-48.0, -15.0, 48.0, 15.0))
    sy0 = 182.0
    sign = Prim(lambda x, y, z: sd_box(x, y, z, 58.0, 22.0, 3.5, 2.0), sign_mat, pos=(0, sy0, r_bot + 10.0))
    sign_frame = Prim(lambda x, y, z: smax(sd_box(x, y, z, 62.0, 26.0, 4.5, 2.5), -sd_box(x, y, z, 57.0, 21.0, 8.0), 1.0),
                      trim, pos=(0, sy0, r_bot + 10.0))
    chains = Prim(lambda x, y, z: np.minimum(sd_capsule(x, y, z, (-46, 24, 0), (-40, 48, -10), 2.0),
                                             sd_capsule(x, y, z, (46, 24, 0), (40, 48, -10), 2.0)), iron, pos=(0, sy0, r_bot + 10.0))
    signg = Bound(U(sign, sign_frame, chains), bbox(-70, 70, sy0 - 32, sy0 + 60, r_bot - 20, r_bot + 25))
    # side window
    wins = []
    for th in (-0.95, 0.95):
        wpos, M = on_wall(th, r_bot - 1.0, 140.0)
        wf = Prim(lambda x, y, z: sd_torus_front(x, y, z, 17.0, 5.0), trim, pos=wpos, M=M)
        wg = Prim(lambda x, y, z: sd_cyl(x, z, y, 17.0, 3.0), glass, pos=on_wall(th, r_bot - 5.0, 140.0)[0], M=M)
        wm = Prim(lambda x, y, z: np.minimum(sd_box(x, y, z, 1.5, 16, 1.8), sd_box(x, y, z, 16, 1.5, 1.8)), trim,
                  pos=on_wall(th, r_bot - 3.0, 140.0)[0], M=M)
        wins.append(Bound(U(wf, wg, wm), bsphere(*wpos, 32)))
    # flower pots on both sides of the step
    pots = []
    pot_mat = NoiseMat("#b8643a", "#9c5030", freq=0.08, bump=0.4)
    soil = NoiseMat("#3a2616", "#5a3c22", freq=0.3)
    for i, (px_, fcol) in enumerate(((-56.0, ("#e8322a", "#ff6a3a")), (58.0, ("#3a68e8", "#6a9aff")))):
        pz = r_bot + 18.0
        pot = Prim(lambda x, y, z: sd_cone(x, y - 10, z, 10.0, 9.0, 12.0), pot_mat, pos=(px_, 0, pz))
        rim = Prim(lambda x, y, z: sd_torus(x, y - 20, z, 12.0, 2.6), pot_mat, pos=(px_, 0, pz))
        dirt = Prim(lambda x, y, z: sd_cyl(x, y - 19, z, 11.0, 1.5), soil, pos=(px_, 0, pz))
        fl = [(math.cos(a) * 6, 30 + 4 * math.sin(a * 3), math.sin(a) * 6) for a in np.linspace(0, 2 * np.pi, 6, endpoint=False)]
        flw = Prim(lambda x, y, z, fl=fl: np.min(np.stack([sd_sphere(x - a, y - b, z - c, 5.0) for a, b, c in fl]), axis=0),
                   NoiseMat(fcol[0], fcol[1], freq=0.4, spec=0.3, shin=20.0), pos=(px_, 0, pz))
        lv = Prim(lambda x, y, z: sd_ellipsoid(x, y - 24, z, 12.0, 6.0, 12.0), LeafMat(freq=0.4, seed=seed + 20 + i), pos=(px_, 0, pz))
        pots.append(Bound(U(pot, rim, dirt, flw, lv), bsphere(px_, 20, pz, 36)))
    # tall bell cap
    cy = 288.0
    cap = Prim(cap_sdf(118.0, 300.0, 54.0, 24.0, round_=8.0), cap_mat, pos=(0, cy, 0))
    # little lantern
    lpos, lM = on_wall(0.62, r_bot + 2.0, 108.0)
    bracket = Prim(lambda x, y, z: np.minimum(sd_box(x, y + 2, z - 9, 2.0, 2.0, 11.0), sd_box(x, y - 2, z - 1, 5.0, 8.0, 2.0)), iron, pos=lpos, M=lM)
    lant = Prim(lambda x, y, z: smax(sd_box(x, y + 14, z - 20, 7.0, 9.0, 7.0, 1.0),
                                     -np.minimum(sd_box(x, y + 14, z - 20, 5.0, 7.0, 9.0), sd_box(x, y + 14, z - 20, 9.0, 7.0, 5.0)), 0.5),
                iron, pos=lpos, M=lM)
    lroof = Prim(lambda x, y, z: sd_cone(x, y + 2, z - 20, 3.5, 10.0, 2.0), iron, pos=lpos, M=lM)
    lglass = Prim(lambda x, y, z: sd_box(x, y + 14, z - 20, 5.5, 7.0, 5.5), GlassMat(glow="#ffc070", tint="#5a4630", glow_amt=1.4), pos=lpos, M=lM)
    lantern = Bound(U(bracket, lant, lroof, lglass), bsphere(lpos[0], lpos[1] - 10, lpos[2] + 15, 40))
    return U(stem, found, panel, knob, door_win, door_win_f, frame, step, signg, cap, lantern, *wins, *pots)


def render_shop():
    H, W = 680, 300
    cam = Cam(W, H, (W / 2, H - SHOP_BASE_OFF), tilt=HOUSE_TILT)
    res = render(build_shop(), cam, bounds=(-140, 140, -5, 620, -140, 140), shadow_pad=(420, 260),
                 shadow_center=(0.0, SHOP_BASE_OFF))
    return res, cam


# =============================================================================
# Signs + lamp post
# =============================================================================

def _sign_post(x, h, mat, r=7.0):
    return Prim(lambda px, py, pz: sd_box(px, py - h / 2, pz, r, h / 2, r * 0.9, 2.0), mat, pos=(x, 0, 0))


def build_town_sign():
    new_scene()
    seed = 404
    post_mat = BoardMat(colors=("#7a5232", "#6b4628"), width=7.0, axis=1, seed=seed, grain=1.2)
    tm = text_mask("TOWN", size=150, pad=10)
    board_mat = BoardMat(colors=("#d9a55a", "#cf9a4f", "#e0b068"), width=22.0, axis=0, seed=seed + 1,
                         text_mask=tm, text_col="#2a170a", text_rect=(-82.0, -20.0, 62.0, 20.0), nails=None)
    post = _sign_post(-26.0, 168.0, post_mat, r=9.0)
    cap_ = Prim(lambda x, y, z: sd_cone(x, y - 172, z, 6.0, 12.0, 3.0), post_mat, pos=(-26.0, 0, 0))

    def arrow(x, y, z):
        body = np.maximum(np.abs(y) - 30.0, np.maximum(-x - 100.0, x - 72.0))
        tip = np.maximum(np.abs(y) - (30.0 + 22.0) * np.clip((118.0 - x) / 46.0, 0, 1), np.maximum(72.0 - x, x - 118.0))
        tip = np.maximum(tip, (np.abs(y) * 46.0 / 52.0) - (118.0 - x))
        d2 = np.minimum(body, tip)
        return extrude(d2, z, 5.0, 1.5)
    board = Prim(arrow, board_mat, pos=(0.0, 120.0, 10.0), M=rot_z(0.04))
    nails = Prim(lambda x, y, z: np.minimum(sd_sphere(x + 26, y - 132, z - 15.5, 2.6), sd_sphere(x + 26, y - 108, z - 15.5, 2.6)),
                 MetalMat(seed=seed + 3), pos=(0, 0, 0))
    rope = Prim(lambda x, y, z: sd_torus(x + 26, (y - 150) * 0.8, z, 10.5, 2.4), NoiseMat("#b99a63", "#8c7046", freq=0.6, bump=0.8, bump_freq=0.8),
                pos=(0, 0, 0))
    tuft = []
    return U(post, cap_, board, nails, rope, *tuft)


def render_town_sign():
    H, W = 300, 340
    cam = Cam(W, H, (W / 2, H - 4), tilt=HOUSE_TILT)
    res = render(build_town_sign(), cam, bounds=(-160, 160, -5, 220, -40, 40), shadow_pad=(260, 140), shadow_center=(0.0, 4.0))
    return res, cam


def build_field_sign():
    new_scene()
    seed = 505
    post_mat = BoardMat(colors=("#7a5232", "#6b4628"), width=7.0, axis=1, seed=seed, grain=1.2)
    t1 = text_mask("FOR", size=120, pad=8)
    t2 = text_mask("SALE", size=120, pad=8)
    tm = np.zeros((t1.shape[0] + t2.shape[0], max(t1.shape[1], t2.shape[1])), F32)
    tm[:t1.shape[0], (tm.shape[1] - t1.shape[1]) // 2:(tm.shape[1] - t1.shape[1]) // 2 + t1.shape[1]] = t1 * 0.5
    tm[t1.shape[0]:, (tm.shape[1] - t2.shape[1]) // 2:(tm.shape[1] - t2.shape[1]) // 2 + t2.shape[1]] = t2
    # 0.5 = dark "FOR", 1.0 = red "SALE": two colours from one mask
    class SaleMat(BoardMat):
        def surface(self, c):
            out = super().surface(c)
            t = self._text(c.lx, c.ly)
            red = smoothstep(0.7, 0.95, t)
            dark = smoothstep(0.25, 0.45, t) * (1 - red)
            out["alb"] = mix(mix(out["alb"], col("#231a14"), dark), col("#c41e1e"), red)
            return out
    board_mat = SaleMat(colors=("#f2ead8", "#e9dfc8", "#f6efe0"), width=20.0, axis=0, seed=seed + 1, grain=0.4,
                        text_mask=tm, text_col="#000000", text_rect=(-48.0, -34.0, 48.0, 34.0))
    board_mat.text = None  # handled in SaleMat via _text
    board_mat.text = tm
    post_l = _sign_post(-44.0, 150.0, post_mat, r=6.0)
    post_r = _sign_post(44.0, 150.0, post_mat, r=6.0)
    board = Prim(lambda x, y, z: sd_box(x, y, z, 64.0, 44.0, 4.0, 2.5), board_mat, pos=(0, 104.0, 7.0), M=rot_z(-0.03))
    frame = Prim(lambda x, y, z: smax(sd_box(x, y, z, 68.0, 48.0, 5.0, 2.5), -sd_box(x, y, z, 63.0, 43.0, 9.0), 1.0),
                 BoardMat(colors=("#8a3322", "#7a2c1d"), width=10.0, axis=0, seed=seed + 2), pos=(0, 104.0, 7.0), M=rot_z(-0.03))
    return U(post_l, post_r, board, frame)


def render_field_sign():
    H, W = 190, 170
    cam = Cam(W, H, (W / 2, H - 4), tilt=HOUSE_TILT)
    res = render(build_field_sign(), cam, bounds=(-90, 90, -5, 170, -30, 30), shadow_pad=(160, 100), shadow_center=(0.0, 4.0))
    return res, cam


LAMP_LIGHT = (13.0, -82.0)  # world px from the node origin (lamp_post.tscn Light)


def build_lamp_post():
    new_scene()
    seed = 606
    iron = MetalMat(color="#24262b", rust="#5a3a24", rust_amt=0.2, spec=0.8, shin=40.0, seed=seed)
    stone = StoneMat(freq=0.12, seed=seed + 1, moss=0.5, colors=("#8d8a83", "#7b776f", "#9d968a"))
    c20 = math.cos(math.radians(HOUSE_TILT))
    ly = -LAMP_LIGHT[1] * 2 / c20          # lantern centre height
    lx = LAMP_LIGHT[0] * 2
    top = ly + 46.0
    base = Prim(lambda x, y, z: sd_cyl(x, y - 6, z, 17.0, 6.0, 2.0), stone)
    foot = Prim(lambda x, y, z: sd_cone(x, y - 22, z, 10.0, 11.0, 6.0), iron)
    post = Prim(lambda x, y, z: sd_cyl(x, y - (top / 2 + 16), z, 4.6, top / 2 - 14, 1.0), iron)
    rings = Prim(lambda x, y, z: np.minimum(np.minimum(sd_torus(x, y - 40, z, 5.5, 2.2), sd_torus(x, y - 70, z, 5.0, 1.8)),
                                            sd_torus(x, y - (top - 6), z, 5.5, 2.2)), iron)
    finial = Prim(lambda x, y, z: np.minimum(sd_sphere(x, y - top - 6, z, 5.5), sd_cone(x, y - top - 16, z, 6.0, 3.0, 0.3)), iron)

    def arm(x, y, z):
        # quarter circle from the post top curling right, then the hook
        cx, cy = lx * 0.5 + 6.0, top - 12.0
        q = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) - (lx * 0.5 + 6.0)
        d = np.sqrt(q * q + z * z) - 2.4
        d = np.maximum(d, -(y - cy))
        d = np.minimum(d, sd_capsule(x, y, z, (0, top - 30, 0), (lx * 0.45, top - 8, 0), 1.8))
        d = np.minimum(d, sd_capsule(x, y, z, (lx, top - 12, 0), (lx, ly + 26, 0), 1.6))
        return d
    armp = Prim(arm, iron)
    # lantern
    def frame_f(x, y, z):
        outer = sd_box(x - lx, y - ly, z, 13.0, 17.0, 13.0, 1.5)
        cut = np.minimum(sd_box(x - lx, y - ly, z, 10.5, 14.5, 16.0), sd_box(x - lx, y - ly, z, 16.0, 14.5, 10.5))
        return np.maximum(outer, -cut)
    lframe = Prim(frame_f, iron)
    lroof = Prim(lambda x, y, z: sd_cone(x - lx, y - ly - 23, z, 6.0, 17.0, 3.0), iron)
    lbot = Prim(lambda x, y, z: sd_cone(x - lx, y - ly + 21, z, 4.0, 5.0, 13.0), iron)
    lglass = Prim(lambda x, y, z: sd_box(x - lx, y - ly, z, 11.0, 15.0, 11.0), GlassMat(glow="#ffcf7a", tint="#6b5a3e", glow_amt=1.6))
    flame = Prim(lambda x, y, z: sd_ellipsoid(x - lx, y - ly + 2, z, 3.5, 7.0, 3.5), EmissiveMat("#ffe9a8", "#ffc05a", 2.0))
    lantern = Bound(U(lframe, lroof, lbot, lglass), bsphere(lx, ly, 0, 34))
    return U(base, foot, post, rings, finial, armp, lantern), flame


def render_lamp_post():
    H, W = 300, 140
    cam = Cam(W, H, (W / 2, H - 2), tilt=HOUSE_TILT)
    scene, flame = build_lamp_post()
    res = render(scene, cam, bounds=(-60, 70, -5, 290, -30, 30), shadow_pad=(150, 70), shadow_center=(0.0, 2.0))
    return res, cam


# =============================================================================
# Trees and stumps
# =============================================================================

TREE_STYLES = {
    # crown: centre (x, y, z), radii (rx, ry, rz), puff count, puff radius range
    "tree_a": dict(seed=701, trunk_h=150.0, crown=((0, 252, 0), (112, 92, 84), 44, (32, 46)),
                   leaf=("#30601c", "#56962e", "#a2d052"), fruit=None),
    "tree_b": dict(seed=702, trunk_h=170.0, crown=((0, 282, 0), (82, 128, 74), 46, (28, 40)),
                   leaf=("#285a1e", "#468a30", "#8cc450"), fruit=None),
    "tree_c": dict(seed=703, trunk_h=136.0, crown=((0, 238, 0), (122, 84, 92), 44, (32, 46)),
                   leaf=("#32621e", "#5a9c32", "#a4d256"), fruit="#d8261c"),
}


def crown_puffs(center, radii, n, rrange, seed):
    """Leaf clumps on the surface of an ellipsoid (Fibonacci sphere), plus a core."""
    rng = np.random.default_rng(seed)
    cx, cy, cz = center
    rx, ry, rz = radii
    pts = []
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        yv = 1 - 2 * (i + 0.5) / n
        if yv < -0.6:
            continue
        rad = math.sqrt(max(0.0, 1 - yv * yv))
        th = golden * i
        jx, jy, jz = rng.uniform(-0.08, 0.08, 3)
        px = cx + (math.cos(th) * rad + jx) * rx * 0.86
        py = cy + (yv + jy) * ry * 0.86
        pz = cz + (math.sin(th) * rad + jz) * rz * 0.86
        pts.append((px, py, pz, rng.uniform(*rrange)))
    pts.append((cx, cy, cz, min(rx, ry, rz) * 0.92))
    return pts


def build_tree(name):
    new_scene()
    st = TREE_STYLES[name]
    seed = st["seed"]
    bark = BarkMat(seed=seed)
    th = st["trunk_h"]
    trunk = Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (0, -6, 0), (3, th + 20, 0), 21.0, 11.0), bark)
    roots = []
    for i in range(6):
        a = i * (2 * np.pi / 6) + 0.4
        ex, ez = math.sin(a) * 46.0, math.cos(a) * 36.0
        roots.append(Prim(lambda x, y, z, ex=ex, ez=ez: sd_capsule_taper(x, y, z, (0, 24, 0), (ex, -4, ez), 11.0, 3.0), bark))
    branches = [Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (2, th - 30, 0), (-66, th + 36, 20), 9.0, 4.0), bark),
                Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (2, th - 20, 0), (70, th + 30, 24), 9.0, 4.0), bark),
                Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (2, th - 10, 0), (-20, th + 70, 40), 7.0, 3.0), bark)]
    wood = SU(10.0, trunk, *roots, *branches)
    leaf = LeafMat(*st["leaf"], seed=seed + 1)
    center, radii, n, rr = st["crown"]
    pts = crown_puffs(center, radii, n, rr, seed)
    blobs = []
    for i, (cx, cy, cz, r) in enumerate(pts):
        # light puffs on top/front, darker deeper ones
        tone = 0.3 + 0.55 * hash_scalar(i, seed=seed) + 0.25 * (cy - center[1]) / radii[1]
        blobs.append(Prim(lambda x, y, z, r=r: sd_sphere(x, y, z, r), leaf, pos=(cx, cy, cz), tone=float(np.clip(tone, 0, 1))))
    crown = SU(5.0, *blobs)
    amp = 9.0

    def leafy(x, y, z):
        return ((fbm(x * 0.075, y * 0.075, z * 0.075, 2, seed + 5) - 0.5) * 2 * amp
                + (vnoise(x * 0.2, y * 0.2, z * 0.2, seed + 6) - 0.5) * 5.0)
    P = np.array([p[:3] for p in pts], F32)
    R = np.array([p[3] for p in pts], F32)

    def tight(x, y, z):
        d = None
        for (cx, cy, cz), r in zip(P, R):
            di = length3(x - cx, y - cy, z - cz) - r
            d = di if d is None else np.minimum(d, di)
        return d - amp - 6.0
    crown = Bound(Displace(crown, leafy), tight, 4.0)
    parts = [wood, crown]
    if st["fruit"]:
        rng = np.random.default_rng(seed + 9)
        apples = []
        fruit_mat = NoiseMat(st["fruit"], "#ff5a3a", freq=0.15, spec=0.9, shin=50.0, bump=0.2)
        for (cx, cy, cz, r) in pts[:-1]:
            if cz < 0 or rng.uniform() > 0.55:
                continue
            v = np.array([cx - center[0], cy - center[1], cz - center[2]], np.float64)
            v = v / (np.linalg.norm(v) + 1e-6)
            p = np.array([cx, cy, cz]) + v * (r - 2.0)
            apples.append((float(p[0]), float(p[1]), float(p[2])))
        parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_sphere(x - a, y - b, z - c, 7.5) for a, b, c in apples]), axis=0),
                          fruit_mat))
    return U(*parts)


def render_tree(name):
    H, W = 470, 360
    cam = Cam(W, H, (W / 2, H - 2), tilt=HOUSE_TILT)
    res = render(build_tree(name), cam, bounds=(-180, 180, -10, 440, -150, 150), relax=0.75, shadow_pad=(380, 200),
                 shadow_center=(0.0, 2.0), ink_depth=22.0, ink=0.45, ao_strength=1.15)
    return res, cam


class RingsMat(Mat):
    """Cut wood face: growth rings, radial cracks, sapwood and bark edge."""
    bump = 0.8

    def __init__(self, radius, seed=81):
        super().__init__()
        self.r = radius
        self.seed = seed

    def height(self, lx, ly, lz, prim):
        rr = np.sqrt(lx * lx + lz * lz)
        return np.sin(rr * 1.2 + vnoise(lx * 0.1, lz * 0.1, 0, self.seed) * 4) * 0.4

    def surface(self, c):
        rr = np.sqrt(c.lx ** 2 + c.lz ** 2) / self.r
        wob = vnoise(c.lx * 0.08, c.lz * 0.08, 0.0, self.seed) * 0.08
        ring = 0.5 + 0.5 * np.sin((rr + wob) * 46.0)
        alb = mix(col("#d9b07a"), col("#c08850"), ring * 0.7)
        alb = mix(alb, col("#e8c896"), smoothstep(0.75, 0.9, rr) * 0.6)
        alb = mix(alb, col("#5a3e2a"), smoothstep(0.93, 1.0, rr))
        ang = np.arctan2(c.lx, c.lz)
        crk = smoothstep(0.06, 0.0, np.abs(np.sin(ang * 3.0 + 0.7))) * smoothstep(0.1, 0.6, rr) * smoothstep(0.95, 0.7, rr)
        alb = alb * (1 - 0.5 * crk)[:, None]
        alb = alb * (0.9 + 0.15 * fbm(c.lx * 0.3, c.lz * 0.3, 0.0, 3, self.seed + 1))[:, None]
        return dict(alb=alb, spec=np.full(c.n, 0.06, F32), shin=np.full(c.n, 10.0, F32))


def build_stump(seed=801, h=40.0, r=22.0, chips=True, axe=False):
    new_scene()
    bark = BarkMat(seed=seed)
    top_y = h

    def stump_f(x, y, z):
        d = sd_capsule_taper(x, y, z, (0, -6, 0), (0, top_y + 20, 0), r + 2.0, r - 2.0)
        return np.maximum(d, y - top_y - 2.0 * np.sin(x * 0.08) - 1.5 * np.cos(z * 0.1))
    trunk = Prim(stump_f, bark)
    top = Prim(lambda x, y, z: np.maximum(sd_cyl(x, y - top_y + 1.5, z, r - 1.0, 2.0), -1e9), RingsMat(r - 1.0, seed + 1),
               pos=(0, 0, 0))
    roots = []
    for i in range(5):
        a = i * (2 * np.pi / 5) + 0.3
        ex, ez = math.sin(a) * (r + 22), math.cos(a) * (r + 14)
        roots.append(Prim(lambda x, y, z, ex=ex, ez=ez: sd_capsule_taper(x, y, z, (0, 14, 0), (ex, -3, ez), 9.0, 3.0), bark))
    parts = [SU(8.0, trunk, *roots), top]
    if chips:
        cm = NoiseMat("#e0b67e", "#c89456", freq=0.2)
        rng = np.random.default_rng(seed)
        for i in range(7):
            a = rng.uniform(-1.6, 1.6)
            d = rng.uniform(r + 14, r + 38)
            parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 5.0, 1.2, 2.6, 0.8), cm,
                              pos=(d * math.sin(a), 1.0, d * math.cos(a)), M=rot_y(rng.uniform(0, 3)) @ rot_z(rng.uniform(-0.3, 0.3))))
    if axe:
        handle = Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (0, 0, 0), (-38, 34, 6), 2.8, 2.4),
                      BoardMat(colors=("#a8763e", "#9a6a36"), width=4.0, axis=1, seed=seed + 5), pos=(4, top_y + 6, 4))
        head = Prim(lambda x, y, z: smax(sd_box(x, y, z, 11.0, 7.0, 2.0, 1.0), -sd_cyl(x - 12, z, y + 7, 9.0, 6.0), 1.0),
                    MetalMat(color="#8a8e94", rust_amt=0.2, spec=1.0, shin=60), pos=(6, top_y + 2, 6), M=rot_z(-0.6))
        parts += [handle, head]
    return U(*parts)


def render_stump(axe=False, seed=801):
    H, W = 140, 200
    cam = Cam(W, H, (W / 2, H - 30), tilt=HOUSE_TILT)
    res = render(build_stump(seed=seed, axe=axe), cam, bounds=(-100, 100, -10, 120, -80, 80), shadow_pad=(130, 80),
                 shadow_center=(0.0, 0.0))
    return res, cam


# =============================================================================
# Village: helper huts, the neighbor's minion huts, market stall, build lot
# =============================================================================

class MushStemMat(Mat):
    """Living mushroom stem used as a wall: cream, fibrous, a bit grubby near the ground."""
    bump = 0.8

    def __init__(self, color="#f6e4c2", dark="#d4b68c", seed=91, moss=26.0, tint=None):
        super().__init__(color=color)
        self.dark = col(dark)
        self.seed = seed
        self.moss = moss

    def height(self, lx, ly, lz, prim):
        th = np.arctan2(lx, lz)
        return vnoise(th * 22.0, ly * 0.03, 0.0, self.seed) * 1.6 + fbm(lx * 0.12, ly * 0.12, lz * 0.12, 2, self.seed + 1) * 0.8

    def surface(self, c):
        th = np.arctan2(c.lx, c.lz)
        fib = vnoise(th * 22.0, c.ly * 0.03, 0.0, self.seed)
        blot = fbm(c.lx * 0.03, c.ly * 0.03, c.lz * 0.03, 3, self.seed + 2)
        alb = mix(self.color, self.dark, np.clip(fib * 0.5 + blot * 0.5 - 0.15, 0, 1))
        alb = mix(alb, col("#8a7656"), smoothstep(30.0, 0.0, c.ly + blot * 20) * 0.55)
        if self.moss:
            mn = fbm(c.lx * 0.05, c.ly * 0.05, c.lz * 0.05, 3, self.seed + 3)
            m = smoothstep(self.moss, 0.0, c.ly + (mn - 0.5) * 30) * smoothstep(0.4, 0.62, mn)
            alb = mix(alb, mix(col("#4f6b1f"), col("#7c9a2e"), blot), m)
        return dict(alb=alb, spec=np.full(c.n, 0.12, F32), shin=np.full(c.n, 14.0, F32))


HUT_BASE_OFF = 16
HUT_STYLES = {
    "hut_farmhand": dict(cap=("#4c9a3a", "#72bb4c", "#2c6422", "#eef2c0"), icon="flower", fg="#d42a22", fg2="#f0c030",
                         glow="#ffb35c", seed=901),
    "hut_woodcutter": dict(cap=("#8e5c30", "#ad7844", "#5a3a1e", "#ecdcb4"), icon="axe", fg="#3a3a40", fg2="#8a5a30",
                           glow="#ffb35c", seed=902),
    "hut_guard": dict(cap=("#8b929c", "#acb3bc", "#5b616a", "#dfe3e8"), icon="shield", fg="#c42020", fg2="#f2f0ea",
                      glow="#ffb35c", seed=903),
    "hut_blue": dict(cap=("#2a5be0", "#4a78ef", "#17348f", "#dfe8f6"), icon="skull", fg="#16121a", fg2="#d8d2c0",
                     glow="#a77bff", seed=904),
}


def _log_pile(x0, z0, seed, rows=((-1, 0), (0, 0), (1, 0), (-0.5, 1), (0.5, 1), (0, 2)), r=9.0, ln=26.0):
    bark = BarkMat(seed=seed, moss=0.1)
    rings = RingsMat(r, seed + 1)
    logs = []
    for i, (cx, row) in enumerate(rows):
        px, py = x0 + cx * r * 2.05, r + row * r * 1.75
        M = rot_x(math.pi / 2) @ rot_z(0.0)
        logs.append(Prim(lambda x, y, z: sd_cyl(x, y, z, r, ln, 1.2), bark, pos=(px, py, z0), M=M))
        logs.append(Prim(lambda x, y, z: sd_cyl(x, y - ln, z, r - 1.2, 0.8), rings, pos=(px, py, z0), M=M))
    return U(*logs)


def build_hut(name):
    new_scene()
    st = HUT_STYLES[name]
    seed = st["seed"]
    capc = st["cap"]
    blue = name == "hut_blue"
    cap_mat = CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed, spot_freq=0.03, spot_size=0.33, spot_keep=0.35,
                     height_span=100.0, gloss=0.75 if name == "hut_guard" else 0.5)
    wall = MushStemMat(seed=seed + 1, color="#dccfba" if blue else "#f6e4c2", dark="#a99a86" if blue else "#d4b68c")
    door_mat = BoardMat(colors=("#3d2c35", "#33242c") if blue else ("#7a4a2a", "#6b3f22", "#84522e"), width=11.0, axis=1, seed=seed + 2)
    trim = BoardMat(colors=("#4c3a2c", "#3f3024") if blue else ("#8a5a33", "#7b4f2c"), width=8.0, axis=0, seed=seed + 3)
    iron = MetalMat(seed=seed + 4)
    glass = GlassMat(glow=st["glow"], seed=seed + 5)
    r_bot, r_top, h = 60.0, 54.0, 118.0
    stem = Prim(stem_profile_sdf(r_bot, r_top, h, bulge=4.0), wall)
    door_hw, door_sh = 24.0, 54.0
    stem = Sub(stem, Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 1, door_sh), z - 62.0, 20.0), wall))
    panel = Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 1.5, door_sh), z, 3.0, 0.8), door_mat, pos=(0, 0, r_bot - 5.0))
    knob = Prim(lambda x, y, z: sd_sphere(x - 14, y - 34, z - 5.0, 3.2), MetalMat(color="#c79a3a", spec=1.0, shin=60), pos=(0, 0, r_bot - 5.0))
    frame = Prim(lambda x, y, z: smax(extrude(np.abs(arch2d(x, y, door_hw + 4.0, door_sh)) - 4.5, z, 5.0, 1.2), -y, 2.0),
                 trim, pos=(0, 0, r_bot - 1.0))
    step = Prim(lambda x, y, z: sd_box(x, y, z, 30.0, 4.0, 10.0, 2.5), StoneMat(freq=0.12, seed=seed + 6, moss=0.5), pos=(0, 2.5, r_bot + 7.0))
    wpos, M = on_wall(-0.75, r_bot - 1.0, 78.0)
    wf = Prim(lambda x, y, z: sd_torus_front(x, y, z, 14.0, 4.0), trim, pos=wpos, M=M)
    wg = Prim(lambda x, y, z: sd_cyl(x, z, y, 14.0, 2.5), glass, pos=on_wall(-0.75, r_bot - 4.0, 78.0)[0], M=M)
    wm = Prim(lambda x, y, z: np.minimum(sd_box(x, y, z, 1.3, 13, 1.5), sd_box(x, y, z, 13, 1.3, 1.5)), trim,
              pos=on_wall(-0.75, r_bot - 2.5, 78.0)[0], M=M)
    window = Bound(U(wf, wg, wm), bsphere(*wpos, 26))
    cy = 134.0
    C = dict(rx=132.0, ry_up=84.0, ry_lo=40.0, cut=18.0, rz=112.0)
    cap = Prim(cap_sdf(C["rx"], C["ry_up"], C["ry_lo"], C["cut"], rz=C["rz"]), cap_mat, pos=(0, cy, 0))
    # emblem plaque on the cap front
    phi = math.radians(24)
    py_ = cy + C["ry_up"] * math.sin(phi)
    pz_ = C["rz"] * math.cos(phi)
    a = math.atan2(math.sin(phi) / C["ry_up"], math.cos(phi) / C["rz"])
    pM = rot_x(-a)
    plaque = Prim(lambda x, y, z: sd_cyl(x, z, y, 25.0, 3.0, 1.2), DecalMat("#f1e8d2", st["fg"], icon_mask(st["icon"]), 25.0, fg2=st["fg2"]),
                  pos=(0, py_, pz_ + 1.0), M=pM)
    ring = Prim(lambda x, y, z: sd_torus_front(x, y, z, 26.0, 3.6), MetalMat(color="#b08a3a" if not blue else "#3a3640", spec=0.9, shin=50),
                pos=(0, py_, pz_ + 1.5), M=pM)
    parts = [stem, panel, knob, frame, step, window, cap, plaque, ring]
    rng = np.random.default_rng(seed)
    if name == "hut_farmhand":
        # pitchfork leaning on the right, flower patch by the window
        wood = BoardMat(colors=("#a8763e", "#9a6a36"), width=4.0, axis=1, seed=seed + 7)
        parts.append(Prim(lambda x, y, z: sd_capsule(x, y, z, (78, 0, 30), (66, 120, 16), 2.6), wood))
        tines = MetalMat(color="#9a9ea4", spec=1.0, shin=60, seed=seed + 8)
        parts.append(Prim(lambda x, y, z: np.minimum(np.minimum(sd_capsule(x, y, z, (59, 120, 16), (58, 146, 14), 1.4),
                                                                sd_capsule(x, y, z, (66, 120, 16), (65, 148, 14), 1.4)),
                                                     np.minimum(sd_capsule(x, y, z, (73, 120, 16), (72, 146, 14), 1.4),
                                                                sd_capsule(x, y, z, (58, 120, 16), (74, 120, 16), 1.8))), tines))
        hay = NoiseMat("#e2c25a", "#b8963a", freq=0.15, bump=1.0, bump_freq=0.5, bump_amt=2.0)
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 26.0, 15.0, 17.0, 7.0), hay, pos=(-84.0, 15.0, 34.0), M=rot_y(0.3)))
        parts.append(Prim(lambda x, y, z: np.minimum(sd_torus(x - 12, y * 0.0 + 0, z, 0, 0) + 1e9, 1e9), hay))
    elif name == "hut_woodcutter":
        parts.append(_log_pile(-80.0, 26.0, seed + 9))
        block = BarkMat(seed=seed + 10, moss=0.2)
        parts.append(Prim(lambda x, y, z: sd_cyl(x, y - 10, z, 15.0, 10.0, 1.5), block, pos=(78.0, 0, 40.0)))
        parts.append(Prim(lambda x, y, z: sd_cyl(x, y - 20.5, z, 14.0, 0.8), RingsMat(14.0, seed + 11), pos=(78.0, 0, 40.0)))
        parts.append(Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (0, 0, 0), (-22, 26, 8), 2.4, 2.0),
                          BoardMat(colors=("#a8763e", "#9a6a36"), width=4.0, axis=1, seed=seed + 12), pos=(80.0, 24.0, 42.0)))
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 9.0, 6.0, 1.8, 1.0), MetalMat(color="#8a8e94", spec=1.0, shin=60),
                          pos=(84.0, 23.0, 42.0), M=rot_z(-0.5)))
    elif name == "hut_guard":
        pole = BoardMat(colors=("#6b4628", "#5a3a22"), width=4.0, axis=1, seed=seed + 13)
        parts.append(Prim(lambda x, y, z: sd_capsule(x, y, z, (82, 0, 26), (82, 178, 26), 2.8), pole))
        parts.append(Prim(lambda x, y, z: sd_sphere(x - 82, y - 181, z - 26, 4.5), MetalMat(color="#c79a3a", spec=1.0, shin=60)))

        def banner(x, y, z):
            wave = np.sin((x - 84) * 0.12) * 3.0
            d2 = np.maximum(np.maximum(x - 128 + (175 - y) * 0.0, 84 - x), np.maximum(y - 175, 138 - y + np.abs(x - 106) * 0.0))
            notch = -(np.abs(y - 156) * 1.2 - (x - 116))
            d2 = np.maximum(d2, notch)
            return extrude(d2, z - 26 - wave, 1.4, 0.4)
        parts.append(Prim(banner, NoiseMat("#c42020", "#e03a2a", freq=0.08, bump=0.3)))
        parts.append(Prim(lambda x, y, z: sd_cyl(x, z, y, 17.0, 2.5, 1.0), DecalMat("#c42020", "#f2f0ea", icon_mask("shield"), 17.0, fg2="#f2f0ea"),
                          pos=(-74.0, 30.0, 34.0), M=rot_y(-0.5) @ rot_x(-0.25)))
        parts.append(Prim(lambda x, y, z: sd_capsule(x, y, z, (-62, 0, 26), (-84, 150, 10), 2.2), pole))
        parts.append(Prim(lambda x, y, z: sd_cone(x + 84, y - 162, z - 10, 10.0, 4.5, 0.5), MetalMat(color="#a8acb2", spec=1.0, shin=70),
                          M=None))
    else:
        stake_mat = BoardMat(colors=("#5a4636", "#4c3a2c"), width=6.0, axis=1, seed=seed + 14)
        sk = []
        for i, th in enumerate((-1.3, -0.95, 0.95, 1.3)):
            pos, M = on_wall(th, r_bot + 10.0, 18.0)
            sk.append(Prim(lambda x, y, z, ln=30 + i * 4: sd_cone(x, y, z, ln / 2, 4.5, 0.6), stake_mat, pos=pos, M=M @ rot_x(0.35)))
        parts += sk
        parts.append(Prim(lambda x, y, z: sd_sphere(x, y, z, 7.0), Mat(color="#e8e0cc", spec=0.4, shin=30),
                          pos=(-84.0, 7.0, 30.0)))
    return U(*parts)


def render_hut(name):
    H, W = 320, 320
    cam = Cam(W, H, (W / 2, H - HUT_BASE_OFF), tilt=HOUSE_TILT)
    res = render(build_hut(name), cam, bounds=(-150, 150, -5, 260, -130, 130), shadow_pad=(320, 200),
                 shadow_center=(0.0, HUT_BASE_OFF))
    return res, cam


def build_market_stall():
    new_scene()
    seed = 950
    wood = BoardMat(colors=("#b57a42", "#a86f3a", "#c08548"), width=14.0, axis=1, seed=seed)
    top_wood = BoardMat(colors=("#c08a50", "#b47c44"), width=12.0, axis=0, seed=seed + 1)
    post_mat = BoardMat(colors=("#7a5232", "#6b4628"), width=6.0, axis=1, seed=seed + 2)
    cloth = NoiseMat("#c92a24", "#d83a2c", freq=0.05, bump=0.5, bump_freq=0.3, stripes=(18.0, ("#c9261f", "#f3e8d2")))
    counter = Prim(lambda x, y, z: sd_box(x, y - 36, z, 118.0, 36.0, 24.0, 2.0), wood, pos=(0, 0, 0))
    top = Prim(lambda x, y, z: sd_box(x, y - 76, z, 126.0, 4.5, 30.0, 2.0), top_wood)
    posts = []
    for px in (-112.0, 112.0):
        for pz in (-20.0, 22.0):
            hgt = 182.0 if pz < 0 else 160.0
            posts.append(Prim(lambda x, y, z, hgt=hgt: sd_capsule(x, y, z, (0, 0, 0), (0, hgt, 0), 4.0), post_mat, pos=(px, 0, pz)))
    # sloped striped awning with a scalloped valance
    def awning(x, y, z):
        # plane sloping from (y=186, z=-34) to (y=162, z=50)
        t = (z + 34.0) / 84.0
        yy = 186.0 - 24.0 * t
        sag = np.cos(np.clip(np.abs(x) / 138.0, 0, 1) * np.pi / 2) * 0.0
        d = np.abs(y - yy - sag) - 2.4
        d = np.maximum(d, np.maximum(np.abs(x) - 138.0, np.maximum(-34.0 - z, z - 50.0)))
        return d * 0.95
    aw = Prim(awning, cloth)
    def valance(x, y, z):
        sc = np.abs(((x + 138.0) % 23.0) - 11.5)
        bottom = 148.0 + np.sqrt(np.maximum(0, 11.5 ** 2 - sc ** 2)) * 0.0 - (11.5 - sc) * 0.9
        d2 = np.maximum(np.maximum(y - 163.0, bottom - y), np.abs(x) - 138.0)
        return extrude(d2, z - 50.0, 1.6, 0.5)
    val = Prim(valance, cloth)
    # flower crates on the counter
    crates = []
    crate_mat = BoardMat(colors=("#d9a86a", "#cf9a5a"), width=8.0, axis=0, seed=seed + 3)
    flowers = (("#e8322a", "#ff6a4a"), ("#3a68e8", "#7aa0ff"), ("#f2c230", "#ffe066"))
    for i, cx in enumerate((-72.0, 0.0, 72.0)):
        crates.append(Prim(lambda x, y, z: smax(sd_box(x, y, z, 30.0, 12.0, 18.0, 1.5), -sd_box(x, y - 6, z, 27.0, 10.0, 15.0), 1.0),
                           crate_mat, pos=(cx, 92.0, -2.0)))
        rng = np.random.default_rng(seed + i)
        heads = [(rng.uniform(-24, 24), rng.uniform(4, 12), rng.uniform(-12, 12)) for _ in range(9)]
        fm = NoiseMat(flowers[i][0], flowers[i][1], freq=0.3, spec=0.35, shin=24.0, bump=0.6, bump_freq=0.6)
        crates.append(Prim(lambda x, y, z, heads=heads: np.min(np.stack([sd_sphere(x - a, y - b, z - c, 6.5) for a, b, c in heads]), axis=0),
                           fm, pos=(cx, 100.0, -2.0)))
        crates.append(Prim(lambda x, y, z: sd_ellipsoid(x, y, z, 27.0, 6.0, 15.0), LeafMat(freq=0.25, seed=seed + 10 + i), pos=(cx, 100.0, -2.0)))
    tm = text_mask("FLOWERS", size=120, pad=10)
    sign = Prim(lambda x, y, z: sd_box(x, y, z, 64.0, 15.0, 2.5, 1.5),
                BoardMat(colors=("#2e3a2c", "#34402f"), width=40.0, axis=0, seed=seed + 4, grain=0.3, text_mask=tm,
                         text_col="#f4ead2", text_rect=(-56.0, -11.0, 56.0, 11.0)), pos=(0, 42.0, 25.5))
    sacks = Prim(lambda x, y, z: sd_ellipsoid(x, y - 15, z, 18.0, 17.0, 15.0), NoiseMat("#c8b088", "#a8906a", freq=0.2, bump=1.0, bump_freq=0.6),
                 pos=(132.0, 0, 34.0))
    return U(counter, top, *posts, aw, val, *crates, sign, sacks)


def render_market_stall():
    H, W = 320, 340
    cam = Cam(W, H, (W / 2, H - HUT_BASE_OFF), tilt=HOUSE_TILT)
    res = render(build_market_stall(), cam, bounds=(-160, 160, -5, 220, -60, 70), shadow_pad=(320, 180),
                 shadow_center=(0.0, HUT_BASE_OFF))
    return res, cam


LOT_TILT = 30.0


def build_build_lot():
    new_scene()
    seed = 970
    dirt = NoiseMat("#8a6542", "#6e4e32", freq=0.04, bump=1.0, bump_freq=0.25, bump_amt=2.0)
    patch = Prim(lambda x, y, z: sd_ellipsoid(x, y, z, 128.0, 5.0, 96.0), dirt, pos=(0, -1.0, 0))
    peb = StoneMat(freq=0.3, seed=seed + 1, moss=0.0)
    rng = np.random.default_rng(seed)
    pebs = [(rng.uniform(-100, 100), rng.uniform(-70, 70), rng.uniform(2.5, 5)) for _ in range(22)]
    pebs = [(a, b, r) for a, b, r in pebs if (a / 110) ** 2 + (b / 80) ** 2 < 1]
    pebbles = Prim(lambda x, y, z: np.min(np.stack([sd_ellipsoid(x - a, y - 2, z - b, r * 1.3, r * 0.7, r) for a, b, r in pebs]), axis=0), peb)
    stake_mat = BoardMat(colors=("#c9a066", "#b88f58"), width=5.0, axis=1, seed=seed + 2)
    corners = [(-104.0, -62.0), (104.0, -62.0), (104.0, 66.0), (-104.0, 66.0)]
    stakes = [Prim(lambda x, y, z: np.minimum(sd_box(x, y - 16, z, 3.5, 16.0, 3.5, 0.8), sd_cone(x, y - 35, z, 3.0, 3.5, 0.5)),
                   stake_mat, pos=(cx, 0, cz)) for cx, cz in corners]
    rope_m = NoiseMat("#efe4c8", "#cbbd98", freq=0.5)

    def rope(x, y, z):
        d = None
        for i in range(4):
            ax, az = corners[i]
            bx, bz = corners[(i + 1) % 4]
            vx, vz = bx - ax, bz - az
            L2 = vx * vx + vz * vz
            t = np.clip(((x - ax) * vx + (z - az) * vz) / L2, 0, 1)
            px, pz = ax + vx * t, az + vz * t
            py = 26.0 - 7.0 * np.sin(np.pi * t)
            di = length3(x - px, y - py, z - pz) - 1.3
            d = di if d is None else np.minimum(d, di)
        return d
    ropes = Prim(rope, rope_m)
    planks = BoardMat(colors=("#d6a868", "#c99a5a", "#deb478"), width=20.0, axis=0, seed=seed + 3)
    pile = [Prim(lambda x, y, z, k=k: sd_box(x, y, z, 40.0, 3.0, 9.0, 1.0), planks, pos=(-34.0 + k * 3, 3.5 + k * 6.2, -6.0 + k * 2), M=rot_y(0.1 * k - 0.15))
            for k in range(3)]
    hammer_h = Prim(lambda x, y, z: sd_capsule(x, y, z, (-14, 0, 0), (16, 0, 0), 2.2), BoardMat(colors=("#a8763e",), width=4, axis=0, seed=seed + 4),
                    pos=(-30.0, 25.5, -2.0), M=rot_y(0.5))
    hammer_head = Prim(lambda x, y, z: sd_box(x, y, z, 3.5, 3.5, 9.0, 1.0), MetalMat(color="#6a6e74", spec=1.0, shin=60),
                       pos=(-30.0 + 14 * math.cos(0.5), 25.5, -2.0 - 14 * math.sin(0.5)), M=rot_y(0.5))
    tm = text_mask("BUILD", size=110, pad=8)
    sign_post = Prim(lambda x, y, z: sd_box(x, y - 22, z, 2.5, 22.0, 2.5, 0.8), stake_mat, pos=(60.0, 0, -40.0))
    sign = Prim(lambda x, y, z: sd_box(x, y, z, 26.0, 10.0, 2.0, 1.2),
                BoardMat(colors=("#e8d2a0", "#dcc590"), width=20.0, axis=0, seed=seed + 5, grain=0.4, text_mask=tm, text_col="#5a2a12",
                         text_rect=(-22.0, -7.5, 22.0, 7.5)), pos=(60.0, 42.0, -37.0))
    return U(patch, pebbles, *stakes, ropes, *pile, hammer_h, hammer_head, sign_post, sign)


def render_build_lot():
    H, W = 200, 300
    cam = Cam(W, H, (W / 2, H / 2), tilt=LOT_TILT)
    res = render(build_build_lot(), cam, bounds=(-150, 150, -8, 80, -110, 110), shadow_pad=(160, 110), shadow_center=(0.0, 0.0),
                 ink=0.3, contact=0.5, shadow_strength=0.4)
    return res, cam


# =============================================================================
# Decorative props (baked ground shadow, anchor = centre of the PNG)
# =============================================================================

class RockMat(Mat):
    """A single stone: speckled grey-brown, cracks, lichen, moss on top."""
    bump = 1.0

    def __init__(self, a="#8f8b84", b="#6e6a64", seed=111, moss=0.45, lichen=0.3):
        super().__init__()
        self.a, self.b = col(a), col(b)
        self.seed = seed
        self.moss = moss
        self.lichen = lichen

    def height(self, lx, ly, lz, prim):
        f1, f2, _, _ = voronoi(lx * 0.022, ly * 0.022, lz * 0.022, self.seed)
        crack = smoothstep(0.03, 0.0, f2 - f1)
        return fbm(lx * 0.2, ly * 0.2, lz * 0.2, 3, self.seed + 1) * 2.4 - crack * 1.2

    def surface(self, c):
        t = fbm(c.lx * 0.06, c.ly * 0.06, c.lz * 0.06, 4, self.seed + 2)
        sp = vnoise(c.lx * 0.7, c.ly * 0.7, c.lz * 0.7, self.seed + 3)
        alb = mix(self.b, self.a, smoothstep(0.3, 0.7, t)) * (0.85 + 0.25 * sp)[:, None]
        f1, f2, _, _ = voronoi(c.lx * 0.022, c.ly * 0.022, c.lz * 0.022, self.seed)
        alb = alb * (1 - 0.35 * smoothstep(0.03, 0.0, f2 - f1))[:, None]
        if self.lichen:
            li = smoothstep(1 - self.lichen * 0.4, 1.0, fbm(c.lx * 0.12, c.ly * 0.12, c.lz * 0.12, 3, self.seed + 4))
            alb = mix(alb, col("#c9c38a"), li * 0.7)
        if self.moss:
            mn = fbm(c.lx * 0.07, c.ly * 0.07, c.lz * 0.07, 3, self.seed + 5)
            m = smoothstep(0.3, 0.8, c.ny) * smoothstep(1 - self.moss * 0.8, 1.15 - self.moss * 0.8, mn)
            alb = mix(alb, mix(col("#3c5a1a"), col("#6e8a2c"), sp), m * 0.9)
        return dict(alb=alb, spec=np.full(c.n, 0.15, F32), shin=np.full(c.n, 18.0, F32))


class GrassMat(Mat):
    """Grass blades / stems: dark at the base, sunny yellow-green at the tips."""

    def __init__(self, base="#2f5a1c", tip="#a8cf4c", height=60.0, seed=121, dry=0.0):
        super().__init__()
        self.base, self.tip = col(base), col(tip)
        self.h = height
        self.seed = seed
        self.dry = dry

    def surface(self, c):
        t = np.clip(c.y / self.h, 0, 1)
        alb = mix(self.base, self.tip, t ** 0.8)
        v = vnoise(c.x * 0.2, c.y * 0.05, c.z * 0.2, self.seed)
        alb = alb * (0.85 + 0.3 * v)[:, None]
        if self.dry:
            alb = mix(alb, col("#c8b064"), smoothstep(0.6, 0.9, v) * self.dry * t)
        return dict(alb=alb, spec=np.full(c.n, 0.25, F32), shin=np.full(c.n, 20.0, F32))


def _blob_union(items, f):
    """min over a list of shapes, items: list of tuples passed to f(x,y,z,*item)."""
    def g(x, y, z):
        d = None
        for it in items:
            di = f(x, y, z, *it)
            d = di if d is None else np.minimum(d, di)
        return d
    return g


def prop_rock(seed, rx, ry, rz, a="#8f8b84", b="#6e6a64", moss=0.45, amp=5.0):
    new_scene()
    mat = RockMat(a, b, seed=seed, moss=moss)

    def f(x, y, z):
        d = sd_ellipsoid(x, y - ry * 0.55, z, rx, ry, rz)
        return d + (fbm(x * 0.05, y * 0.05, z * 0.05, 3, seed) - 0.5) * amp * 2 + (vnoise(x * 0.15, y * 0.15, z * 0.15, seed + 1) - 0.5) * amp * 0.5
    return Inter(Prim(f, mat), Prim(lambda x, y, z: -y - 2.0, mat))


def prop_pebbles(seed):
    new_scene()
    rng = np.random.default_rng(seed)
    items = []
    for _ in range(9):
        a = rng.uniform(0, 2 * np.pi)
        r = rng.uniform(0, 26)
        s_ = rng.uniform(3.0, 6.5)
        items.append((r * math.cos(a), r * math.sin(a) * 0.8, s_))
    mat = RockMat("#a29c92", "#7a756d", seed=seed, moss=0.1, lichen=0.1)
    return Prim(_blob_union(items, lambda x, y, z, a, b, s_: sd_ellipsoid(x - a, y - s_ * 0.3, z - b, s_ * 1.3, s_ * 0.7, s_)), mat)


def prop_bush(seed, rx=52.0, ry=36.0, rz=42.0, leaf=("#2a5418", "#46822a", "#88b846"), extra=None):
    new_scene()
    leafm = LeafMat(*leaf, seed=seed, freq=0.13)
    pts = crown_puffs((0, ry * 0.95, 0), (rx, ry, rz), 26, (rx * 0.32, rx * 0.46), seed)
    blobs = [Prim(lambda x, y, z, r=r: sd_sphere(x, y, z, r), leafm, pos=(cx, cy, cz),
                  tone=float(np.clip(0.35 + 0.5 * hash_scalar(i, seed=seed) + 0.25 * (cy - ry) / ry, 0, 1)))
             for i, (cx, cy, cz, r) in enumerate(pts)]
    body = Displace(SU(4.0, *blobs), lambda x, y, z: (fbm(x * 0.09, y * 0.09, z * 0.09, 2, seed + 5) - 0.5) * 12.0)
    parts = [body]
    if extra:
        color, color2, size, count = extra
        rng = np.random.default_rng(seed + 3)
        dots = []
        for (cx, cy, cz, r) in pts[:-1]:
            if cz < -5 or rng.uniform() > 0.7:
                continue
            v = np.array([cx, cy - ry * 0.95, cz])
            v = v / (np.linalg.norm(v) + 1e-6)
            for k in range(count):
                j = rng.uniform(-0.5, 0.5, 3)
                p = np.array([cx, cy, cz]) + (v + j * 0.6) / np.linalg.norm(v + j * 0.6) * (r + 1.0)
                dots.append((float(p[0]), float(p[1]), float(p[2])))
        parts.append(Prim(_blob_union(dots, lambda x, y, z, a, b, c_: sd_sphere(x - a, y - b, z - c_, size)),
                          NoiseMat(color, color2, freq=0.3, spec=0.8, shin=50.0, bump=0.2)))
    return Inter(U(*parts), Prim(lambda x, y, z: -y, leafm))


def prop_fern(seed, n=8, length=58.0):
    new_scene()
    rng = np.random.default_rng(seed)
    mat = FernMat(seed=seed)
    fronds = []
    for k in range(n):
        a = k * 2 * np.pi / n + rng.uniform(-0.25, 0.25)
        L = length * rng.uniform(0.75, 1.1)
        rise = rng.uniform(0.7, 1.1)
        segs = []
        for i in range(4):
            t0, t1 = i / 4, (i + 1) / 4
            def arc(t, L=L, rise=rise):
                return (math.sin(a) * L * t, L * rise * (t * 1.4 - t * t * 1.15) + 2, math.cos(a) * L * t * 0.9)
            p0, p1 = arc(t0), arc(t1)
            mid = [(p0[j] + p1[j]) / 2 for j in range(3)]
            d = np.array(p1) - np.array(p0)
            ln = float(np.linalg.norm(d)) / 2 + 2.0
            w = (1.0 - t0 * 0.7) * 9.0
            # orient: local x along the segment, local y = up-ish normal (flat leaf)
            xa = d / np.linalg.norm(d)
            up = np.array([0.0, 1.0, 0.0])
            za = np.cross(xa, up)
            za = za / (np.linalg.norm(za) + 1e-6)
            ya = np.cross(za, xa)
            M = np.stack([xa, ya, za], axis=1)
            segs.append(Prim(lambda x, y, z, ln=ln, w=w: sd_ellipsoid(x, y, z, ln, 1.6, w), mat, pos=mid, M=M, axis_len=ln))
        fronds.append(U(*segs))
    return U(*fronds)


class FernMat(Mat):
    """Fern frond segments: pinnae stripes across the leaf, bright green."""

    def __init__(self, seed=131):
        super().__init__()
        self.seed = seed

    def surface(self, c):
        stripe = 0.5 + 0.5 * np.sin(c.lx * 1.3 + np.sign(c.lz) * 1.2)
        mid = smoothstep(1.8, 0.4, np.abs(c.lz))
        alb = mix(col("#2f6a1e"), col("#7cba3a"), stripe * 0.8)
        alb = mix(alb, col("#a8d060"), mid * 0.6)
        alb = alb * (0.85 + 0.25 * vnoise(c.x * 0.1, c.y * 0.1, c.z * 0.1, self.seed))[:, None]
        return dict(alb=alb, spec=np.full(c.n, 0.3, F32), shin=np.full(c.n, 24.0, F32))


def prop_grass(seed, n=30, h=56.0, base="#477d24", tip="#cdec6c", heads=False, spread=18.0):
    new_scene()
    rng = np.random.default_rng(seed)
    mat = GrassMat(base, tip, height=h, seed=seed, dry=0.6 if heads else 0.0)
    blades = []
    for i in range(n):
        a = rng.uniform(0, 2 * np.pi)
        r0 = rng.uniform(0, spread * 0.5)
        x0, z0 = r0 * math.cos(a), r0 * math.sin(a) * 0.7
        lean = rng.uniform(0.2, 0.75)
        hh = h * rng.uniform(0.6, 1.05)
        dx, dz = math.cos(a) * lean, math.sin(a) * lean * 0.6
        p0 = (x0, -1.0, z0)
        p1 = (x0 + dx * hh * 0.25, hh * 0.55, z0 + dz * hh * 0.25)
        p2 = (x0 + dx * hh * 0.85, hh * (0.95 - lean * 0.35), z0 + dz * hh * 0.85)
        blades.append((p0, p1, 2.0, 1.3))
        blades.append((p1, p2, 1.3, 0.35))
    shape = Prim(_blob_union(blades, lambda x, y, z, a, b, ra, rb: sd_capsule_taper(x, y, z, a, b, ra, rb)), mat)
    parts = [shape]
    if heads:
        tips = [b[1] for b in blades[1::2]][::2]
        parts.append(Prim(_blob_union(tips, lambda x, y, z, a, b, c_: sd_ellipsoid(x - a, y - b - 4, z - c_, 2.2, 6.0, 2.2)),
                          NoiseMat("#f0dc98", "#d0b870", freq=0.4, spec=0.3)))
    return U(*parts)


def _mushroom(x0, z0, h, capr, lean, cap_mat, stem_mat, cap_h=None, droop=0.25):
    cap_h = cap_h if cap_h is not None else capr * 0.7
    top = (x0 + lean * h, h, z0)
    stem = Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (x0, -2, z0), top, capr * 0.32, capr * 0.24), stem_mat)
    cap = Prim(cap_sdf(capr, cap_h, capr * 0.35, capr * 0.12, round_=2.0, droop=capr * droop), cap_mat, pos=top,
               M=rot_z(-lean * 0.8))
    return [stem, cap]


def prop_shrooms(kind, seed):
    new_scene()
    rng = np.random.default_rng(seed)
    if kind == "red":
        cap = CapMat("#d42a20", "#ec4c3a", "#9a1a14", "#f4ead0", seed=seed, spot_freq=0.12, spot_size=0.33, spot_keep=0.1,
                     height_span=12.0, gloss=0.7)
        stem = MushStemMat(seed=seed + 1, moss=0.0)
        specs = [(0, 0, 30, 13, 0.05), (-14, 8, 18, 9, -0.25), (13, 6, 13, 7, 0.3)]
    elif kind == "brown":
        cap = CapMat("#8a5226", "#a86a34", "#5a3416", "#c8a070", seed=seed, spot_freq=0.15, spot_size=0.2, spot_keep=0.85,
                     height_span=12.0, gloss=0.55)
        stem = MushStemMat(seed=seed + 1, color="#efe2c8", dark="#cdb48a", moss=0.0)
        specs = [(0, 0, 22, 15, 0.0), (-16, 8, 15, 10, -0.2), (15, 10, 11, 8, 0.25), (6, 16, 8, 6, 0.1)]
    else:  # glowing toadstools (bioluminescent, glow at night)
        cap = GlowCapMat(seed=seed)
        stem = MushStemMat(seed=seed + 1, color="#d8ecea", dark="#9ab8b6", moss=0.0)
        specs = [(0, 0, 26, 10, 0.08), (-11, 7, 18, 8, -0.3), (11, 4, 14, 7, 0.28), (-3, 14, 10, 5.5, -0.1), (17, 13, 8, 5, 0.4)]
    parts = []
    for (x0, z0, h, r, lean) in specs:
        parts += _mushroom(x0, z0, h, r, lean, cap, stem)
    grass = GrassMat(seed=seed + 2, height=14.0)
    tufts = [((rng.uniform(-18, 18), -1, rng.uniform(-2, 14)), rng.uniform(4, 7)) for _ in range(5)]
    parts.append(Prim(_blob_union(tufts, lambda x, y, z, p, r: sd_ellipsoid(x - p[0], y - p[1], z - p[2], r * 1.4, r * 0.6, r)),
                      LeafMat("#2c5a1a", "#4f8e2c", "#8cc043", seed=seed + 3, freq=0.4)))
    return U(*parts)


class GlowCapMat(Mat):
    """Bioluminescent cap: teal by day, glows cyan at night (glow layer)."""
    bump = 0.5

    def __init__(self, seed=141):
        super().__init__()
        self.seed = seed

    def height(self, lx, ly, lz, prim):
        return vnoise(lx * 0.5, ly * 0.5, lz * 0.5, self.seed) * 0.8

    def surface(self, c):
        v = vnoise(c.lx * 0.4, c.ly * 0.4, c.lz * 0.4, self.seed)
        alb = mix(col("#2aa6a0"), col("#7ae8d8"), v * 0.6 + np.clip(c.ly / 8.0, 0, 1) * 0.3)
        dots = smoothstep(0.75, 0.85, vnoise(c.lx * 0.8, c.ly * 0.8, c.lz * 0.8, self.seed + 1))
        alb = mix(alb, col("#e8fff8"), dots * 0.8)
        em = col("#4af0e0")[None, :] * (0.9 + 0.6 * dots)[:, None]
        return dict(alb=alb, spec=np.full(c.n, 0.6, F32), shin=np.full(c.n, 40.0, F32), emis=em,
                    unlit=alb * 0.12)


def prop_log(seed, length=48.0, r=15.0, shelf=True):
    new_scene()
    bark = BarkMat(seed=seed, moss=0.8, colors=("#5b4330", "#6e533b", "#4a3626"))
    rings = RingsMat(r - 1.2, seed + 1)
    M = rot_y(0.25) @ rot_z(math.pi / 2)
    log = Prim(lambda x, y, z: sd_cyl(x, y, z, r, length, 2.0) + (vnoise(x * 0.1, y * 0.05, z * 0.1, seed) - 0.5) * 2.0, bark,
               pos=(0, r - 2.0, 0), M=M)
    end1 = Prim(lambda x, y, z: sd_cyl(x, y - length + 0.6, z, r - 1.5, 1.0), rings, pos=(0, r - 2.0, 0), M=M)
    end2 = Prim(lambda x, y, z: sd_cyl(x, y + length - 0.6, z, r - 1.5, 1.0), rings, pos=(0, r - 2.0, 0), M=M)
    parts = [log, end1, end2]
    if shelf:
        fung = NoiseMat("#d8a050", "#a86a2a", freq=0.15, spec=0.3, shin=20.0)
        for i, (sx_, sy_) in enumerate(((-12.0, 0.0), (6.0, 2.0))):
            parts.append(Prim(lambda x, y, z, s_=8.0 - i * 2: sd_ellipsoid(x, y, z, s_, s_ * 0.35, s_ * 0.8), fung,
                              pos=(sx_ * math.cos(0.25), r + 2.0 + sy_, r * 0.9 - sx_ * math.sin(0.25) * 0.2)))
    return U(*parts)


def prop_fence(seed, kind="full"):
    new_scene()
    post_mat = BoardMat(colors=("#7d5a3a", "#6e4e32"), width=6.0, axis=1, seed=seed, grain=1.3)
    rail_mat = BoardMat(colors=("#8f6a44", "#82603c"), width=7.0, axis=0, seed=seed + 1, grain=1.3)

    def post(x0, h):
        return Prim(lambda x, y, z: np.maximum(sd_box(x, y - h / 2, z, 5.5, h / 2, 5.0, 1.2), (y - h) + np.abs(x) * 0.9),
                    post_mat, pos=(x0, 0, 0))
    if kind == "post":
        return U(post(0.0, 64.0))
    parts = [post(-40.0, 62.0), post(40.0, 60.0)]
    if kind == "full":
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 48.0, 4.0, 3.0, 1.2), rail_mat, pos=(0, 44.0, 5.0), M=rot_z(0.02)))
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 48.0, 4.0, 3.0, 1.2), rail_mat, pos=(0, 22.0, 5.0), M=rot_z(-0.015)))
    else:
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 48.0, 4.0, 3.0, 1.2), rail_mat, pos=(0, 44.0, 5.0), M=rot_z(0.02)))
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 26.0, 4.0, 3.0, 1.2), rail_mat, pos=(-18.0, 14.0, 8.0), M=rot_z(-0.55)))
    return U(*parts)


def prop_flowers(seed, kind):
    new_scene()
    rng = np.random.default_rng(seed)
    stem_m = GrassMat("#2f5a1c", "#6aa03a", height=30.0, seed=seed)
    heads = []
    stems = []
    for i in range(9):
        a = rng.uniform(0, 2 * np.pi)
        r = rng.uniform(0, 20)
        x0, z0 = r * math.cos(a), r * math.sin(a) * 0.7
        h = rng.uniform(14, 30)
        top = (x0 + rng.uniform(-4, 4), h, z0)
        stems.append(((x0, -1, z0), top, 1.4, 0.9))
        heads.append(top)
    parts = [Prim(_blob_union(stems, lambda x, y, z, a, b, ra, rb: sd_capsule_taper(x, y, z, a, b, ra, rb)), stem_m)]
    leaves = [((rng.uniform(-16, 16), 1, rng.uniform(-8, 10)), rng.uniform(5, 8)) for _ in range(6)]
    parts.append(Prim(_blob_union(leaves, lambda x, y, z, p, r: sd_ellipsoid(x - p[0], y - p[1], z - p[2], r * 1.5, r * 0.55, r)),
                      LeafMat("#2c5a1a", "#4f8e2c", "#8cc043", seed=seed + 3, freq=0.4)))
    if kind == "daisy":
        petal = NoiseMat("#f8f6ee", "#e6e2d6", freq=0.3, spec=0.3, shin=20)
        parts.append(Prim(_blob_union(heads, lambda x, y, z, a, b, c_: sd_ellipsoid(x - a, y - b, z - c_, 6.5, 1.6, 6.5)), petal))
        parts.append(Prim(_blob_union(heads, lambda x, y, z, a, b, c_: sd_sphere(x - a, y - b - 1.4, z - c_, 2.6)),
                          NoiseMat("#f2b81a", "#ffd84a", freq=0.5, spec=0.4, shin=20)))
    elif kind == "poppy":
        parts.append(Prim(_blob_union(heads, lambda x, y, z, a, b, c_: smax(sd_sphere(x - a, y - b, z - c_, 5.6), -sd_sphere(x - a, y - b - 4.5, z - c_, 3.6), 1.0)),
                          NoiseMat("#e0261c", "#ff4a2a", freq=0.3, spec=0.45, shin=26)))
        parts.append(Prim(_blob_union(heads, lambda x, y, z, a, b, c_: sd_sphere(x - a, y - b - 1.0, z - c_, 1.8)),
                          Mat(color="#1a1410", spec=0.3)))
    else:  # bluebells / lavender
        bells = []
        for (a, b, c_) in heads:
            for k in range(3):
                bells.append((a + (k - 1) * 2.2, b - k * 3.5, c_ + 1.0))
        parts.append(Prim(_blob_union(bells, lambda x, y, z, a, b, c_: sd_ellipsoid(x - a, y - b, z - c_, 2.6, 3.2, 2.6)),
                          NoiseMat("#6a48c8", "#9a7aee", freq=0.4, spec=0.4, shin=24)))
    return U(*parts)


def prop_barrel(seed):
    new_scene()
    staves = PlankWallMat(n_planks=14, colors=("#9a6a3a", "#8a5c32", "#a87640"), seed=seed, nails=(), moss=10.0)
    hoop = MetalMat(color="#3a3632", rust_amt=0.45, seed=seed + 1)
    h = 46.0

    def body(x, y, z):
        t = np.clip(y / h, 0, 1)
        r = 15.0 + 3.5 * np.sin(np.pi * t)
        return np.maximum((np.sqrt(x * x + z * z) - r) * 0.95, np.maximum(-y, y - h))
    b = Prim(body, staves)
    hoops = Prim(lambda x, y, z: np.minimum(np.minimum(sd_torus(x, y - 6, z, 16.4, 1.6), sd_torus(x, y - 40, z, 16.4, 1.6)),
                                            np.minimum(sd_torus(x, y - 17, z, 18.3, 1.5), sd_torus(x, y - 29, z, 18.3, 1.5))), hoop)
    lid = Prim(lambda x, y, z: sd_cyl(x, y - h + 1.0, z, 13.5, 1.2), BoardMat(colors=("#a87a48", "#9a6c3c"), width=6.0, axis=0, seed=seed + 2))
    return U(b, hoops, lid)


def prop_crate(seed, s=20.0, pos=(0, 0, 0), M=None):
    face = BoardMat(colors=("#c99a5a", "#bf8f50", "#d4a868"), width=s * 0.5, axis=0, seed=seed, nails=None)
    frame_m = BoardMat(colors=("#8a5e34", "#7c5430"), width=4.0, axis=1, seed=seed + 1)
    box = Prim(lambda x, y, z: sd_box(x, y - s, z, s, s, s, 1.0), face, pos=pos, M=M)

    def frame(x, y, z):
        yy = y - s
        e = s - 2.5
        bx = np.maximum(np.abs(np.abs(x) - e) - 2.6, np.maximum(np.abs(yy) - s - 0.6, np.abs(z) - s - 0.6))
        by = np.maximum(np.abs(np.abs(yy) - e) - 2.6, np.maximum(np.abs(x) - s - 0.6, np.abs(z) - s - 0.6))
        diag = np.maximum(np.abs(x - yy) * 0.7071 - 2.4, np.maximum(np.abs(z) - s - 0.6, np.maximum(np.abs(x) - s, np.abs(yy) - s)))
        return np.minimum(np.minimum(bx, by), diag)
    fr = Prim(frame, frame_m, pos=pos, M=M)
    return U(box, fr)


def prop_sack(seed, pos=(0, 0, 0), s=1.0):
    burlap = NoiseMat("#c8ae84", "#a88f66", freq=0.15, bump=1.0, bump_freq=0.9, bump_amt=1.0)
    body = Prim(lambda x, y, z: sd_ellipsoid(x, y - 15 * s, z, 16 * s, 16 * s, 13 * s) + np.maximum(0, (y - 22 * s)) * 0.3, burlap, pos=pos)
    neck = Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (0, 26 * s, 0), (2 * s, 37 * s, 0), 5 * s, 6 * s), burlap, pos=pos)
    tie = Prim(lambda x, y, z: sd_torus(x, y - 30 * s, z, 5.5 * s, 1.4 * s), NoiseMat("#7a5a32", "#5a4024", freq=0.5), pos=pos)
    return U(body, neck, tie)


def prop_crate_stack(seed):
    new_scene()
    return U(prop_crate(seed, 18.0, pos=(-10, 0, 0)), prop_crate(seed + 5, 14.0, pos=(-6, 36, 0), M=rot_y(0.3)),
             prop_sack(seed + 9, pos=(28, 0, 10)))


def prop_hay(seed):
    new_scene()
    hay = NoiseMat("#e2c25a", "#b8963a", freq=0.15, bump=1.2, bump_freq=0.6, bump_amt=2.0)
    band = NoiseMat("#7a5a32", "#5a4024", freq=0.5)
    return U(Prim(lambda x, y, z: sd_box(x, y - 16, z, 30.0, 16.0, 18.0, 7.0) + (vnoise(x * 0.3, y * 0.3, z * 0.3, seed) - 0.5) * 2.5, hay, M=rot_y(0.2)),
             Prim(lambda x, y, z: np.minimum(sd_box(x - 12, y - 16, z, 1.6, 16.6, 18.6, 1.0), sd_box(x + 12, y - 16, z, 1.6, 16.6, 18.6, 1.0)), band, M=rot_y(0.2)))


def prop_bucket(seed):
    new_scene()
    wood = PlankWallMat(n_planks=10, colors=("#a87a48", "#9a6c3c"), seed=seed, nails=(), moss=0.0)
    hoop = MetalMat(color="#4a4642", seed=seed + 1)
    body = Prim(lambda x, y, z: smax(sd_cone(x, y - 12, z, 12.0, 10.0, 12.5), -sd_cyl(x, y - 24, z, 10.5, 9.0), 1.0), wood)
    water = Prim(lambda x, y, z: sd_cyl(x, y - 18, z, 10.8, 0.6), GlassMat(tint="#2a5a7a", glow_amt=0.0))
    hoops = Prim(lambda x, y, z: np.minimum(sd_torus(x, y - 5, z, 11.0, 1.2), sd_torus(x, y - 19, z, 12.2, 1.2)), hoop)
    handle = Prim(lambda x, y, z: np.maximum(sd_torus_front(x, y - 24, z, 12.5, 1.0), -(y - 24)), hoop)
    return U(body, water, hoops, handle)


def prop_pot(seed, fcol=("#e8322a", "#ff6a3a")):
    new_scene()
    pot_mat = NoiseMat("#b8643a", "#9c5030", freq=0.08, bump=0.4)
    soil = NoiseMat("#3a2616", "#5a3c22", freq=0.3)
    pot = Prim(lambda x, y, z: sd_cone(x, y - 11, z, 11.0, 9.5, 13.0), pot_mat)
    rim = Prim(lambda x, y, z: sd_torus(x, y - 22, z, 13.0, 2.8), pot_mat)
    dirt = Prim(lambda x, y, z: sd_cyl(x, y - 21, z, 12.0, 1.5), soil)
    fl = [(math.cos(a) * 7, 32 + 4 * math.sin(a * 3), math.sin(a) * 7) for a in np.linspace(0, 2 * np.pi, 7, endpoint=False)]
    flw = Prim(_blob_union(fl, lambda x, y, z, a, b, c_: sd_sphere(x - a, y - b, z - c_, 5.2)), NoiseMat(fcol[0], fcol[1], freq=0.4, spec=0.3, shin=20.0))
    lv = Prim(lambda x, y, z: sd_ellipsoid(x, y - 26, z, 13.0, 7.0, 13.0), LeafMat(freq=0.4, seed=seed))
    return U(pot, rim, dirt, flw, lv)


def prop_woodpile(seed):
    new_scene()
    return _log_pile(0.0, 0.0, seed, rows=((-1.5, 0), (-0.5, 0), (0.5, 0), (1.5, 0), (-1, 1), (0, 1), (1, 1), (-0.5, 2), (0.5, 2)), r=9.0, ln=24.0)


# name -> (builder, canvas w, canvas h, outline px, kwargs for render)
PROPS = {
    "rock_1": (lambda: prop_rock(1001, 22, 14, 18), 70, 50, 2.0, {}),
    "rock_2": (lambda: prop_rock(1002, 16, 10, 14, a="#9a948a", b="#76706a", moss=0.3), 56, 40, 1.8, {}),
    "rock_3": (lambda: prop_rock(1003, 28, 12, 20, a="#8a857e", b="#625e58"), 80, 48, 2.0, {}),
    "boulder_1": (lambda: prop_rock(1004, 66, 44, 50, moss=0.6, amp=9.0), 170, 120, 2.2, {}),
    "boulder_2": (lambda: prop_rock(1005, 54, 52, 44, a="#958e84", b="#6a645c", moss=0.7, amp=10.0), 150, 130, 2.2, {}),
    "pebbles": (lambda: prop_pebbles(1006), 80, 40, 1.4, dict(contact=0.4)),
    "bush_1": (lambda: prop_bush(1101), 140, 100, 2.2, dict(relax=0.75)),
    "bush_2": (lambda: prop_bush(1102, rx=40, ry=30, rz=34, leaf=("#2a521c", "#477f2e", "#86b84c")), 120, 86, 2.2, dict(relax=0.75)),
    "bush_berry": (lambda: prop_bush(1103, rx=46, ry=32, rz=38, extra=("#c8141e", "#ff3a3a", 3.4, 3)), 130, 92, 2.2, dict(relax=0.75)),
    "bush_flower": (lambda: prop_bush(1104, rx=48, ry=34, rz=40, leaf=("#2e5a1e", "#4c8a30", "#90c450"), extra=("#f4a6c8", "#ffffff", 3.8, 2)), 130, 96, 2.2, dict(relax=0.75)),
    "fern_1": (lambda: prop_fern(1201), 150, 90, 1.6, dict(ink=0.3, contact=0.3, shadow_strength=0.35, shadow_pad=(130, 70))),
    "fern_2": (lambda: prop_fern(1202, n=6, length=46.0), 120, 76, 1.6, dict(ink=0.3, contact=0.3, shadow_strength=0.35, shadow_pad=(120, 70))),
    "grass_1": (lambda: prop_grass(1301), 90, 80, 0.0, dict(ink=0.0, contact=0.35, shadow_strength=0.3)),
    "grass_2": (lambda: prop_grass(1302, n=22, h=72.0, base="#4f7e2a", tip="#e0dc84", heads=True), 100, 100, 0.0, dict(ink=0.0, contact=0.35, shadow_strength=0.3)),
    "grass_3": (lambda: prop_grass(1303, n=40, h=40.0, spread=30.0), 110, 64, 0.0, dict(ink=0.0, contact=0.35, shadow_strength=0.3)),
    "shrooms_red": (lambda: prop_shrooms("red", 1401), 80, 70, 1.8, {}),
    "shrooms_brown": (lambda: prop_shrooms("brown", 1402), 80, 60, 1.8, {}),
    "shrooms_glow": (lambda: prop_shrooms("glow", 1403), 80, 64, 1.8, {}),
    "log_1": (lambda: prop_log(1501), 140, 70, 2.2, {}),
    "log_2": (lambda: prop_log(1502, length=30.0, r=13.0, shelf=False), 100, 60, 2.0, {}),
    "fence_1": (lambda: prop_fence(1601), 130, 100, 2.0, {}),
    "fence_2": (lambda: prop_fence(1602, kind="broken"), 130, 100, 2.0, {}),
    "fence_post": (lambda: prop_fence(1603, kind="post"), 40, 90, 2.0, {}),
    "flowers_daisy": (lambda: prop_flowers(1701, "daisy"), 76, 54, 1.4, dict(ink=0.2, contact=0.4)),
    "flowers_poppy": (lambda: prop_flowers(1702, "poppy"), 76, 54, 1.4, dict(ink=0.2, contact=0.4)),
    "flowers_bell": (lambda: prop_flowers(1703, "bell"), 76, 54, 1.4, dict(ink=0.2, contact=0.4)),
    "barrel": (lambda: prop_barrel(1801), 60, 70, 2.0, {}),
    "crate": (lambda: (new_scene(), prop_crate(1802))[1], 64, 64, 2.0, {}),
    "crate_stack": (lambda: prop_crate_stack(1803), 110, 100, 2.0, {}),
    "sack": (lambda: (new_scene(), prop_sack(1804))[1], 50, 56, 2.0, {}),
    "hay_bale": (lambda: prop_hay(1805), 90, 56, 2.0, {}),
    "bucket": (lambda: prop_bucket(1806), 44, 44, 1.8, {}),
    "flower_pot": (lambda: prop_pot(1807), 44, 54, 1.8, {}),
    "woodpile": (lambda: prop_woodpile(1808), 90, 70, 2.0, {}),
}


def render_prop(name):
    builder, W, H, ol, kw = PROPS[name]
    scene = builder()
    cam = Cam(W, H, (W / 2, H - 14), tilt=HOUSE_TILT)
    args = dict(bounds=(-W, W, -6, H * 1.3, -W, W), shadow_pad=(W // 2 + 50, 60), shadow_center=(0.0, 0.0),
                outline=ol, ink=0.4, ink_depth=8.0, contact_reach=26.0, shadow_strength=0.5)
    args.update(kw)
    res = render(scene, cam, **args)
    return res, cam


# =============================================================================
# Output
# =============================================================================

def crop_bottom_anchored(img: Image.Image, margin=3, box=None):
    """Trim a bottom-anchored sprite: keep the bottom row (node origin) and keep the
    anchor at the horizontal centre. Returns (cropped, box) so other layers can match."""
    if box is None:
        a = np.array(img)[..., 3]
        ys, xs = np.nonzero(a > 2)
        W, H = img.size
        cx = W // 2
        hw = int(math.ceil(max(cx - xs.min(), xs.max() + 1 - cx))) + margin
        top = max(0, int(ys.min()) - margin)
        box = (cx - hw, top, cx + hw, H)
    return img.crop(box), box


def write_building(res, out_dir, name, shadow=True, glow=True):
    """Main sprite (bottom-centre anchor) + _shadow (centred) + _glow (same canvas as main)."""
    img, box = crop_bottom_anchored(Image.fromarray(res.rgba))
    paths = [save(img, os.path.join(out_dir, name + ".png"))]
    if glow and res.glow is not None:
        g, _ = crop_bottom_anchored(Image.fromarray(res.glow), box=box)
        paths.append(save(g, os.path.join(out_dir, name + "_glow.png")))
    if shadow and res.shadow is not None:
        paths.append(save(crop_centered(Image.fromarray(res.shadow), margin=2), os.path.join(out_dir, name + "_shadow.png")))
    return paths


def bake_layers(res, cam):
    """Props: shadow + sprite on a canvas centred on the anchor; glow on the same canvas."""
    base = bake_shadow(res.rgba, res.shadow, cam)
    glow = None
    if res.glow is not None:
        empty = np.zeros_like(res.shadow)
        glow = bake_shadow(res.glow, empty, cam)
    # common centred crop
    a = np.array(base)[..., 3]
    if glow is not None:
        a = np.maximum(a, np.array(glow)[..., 3])
    ys, xs = np.nonzero(a > 2)
    W, H = base.size
    cx, cy = W // 2, H // 2
    hw = int(math.ceil(max(cx - xs.min(), xs.max() + 1 - cx))) + 2
    hh = int(math.ceil(max(cy - ys.min(), ys.max() + 1 - cy))) + 2
    box = (cx - hw, cy - hh, cx + hw, cy + hh)
    return base.crop(box), (glow.crop(box) if glow is not None else None)


def write_centred(res, cam, out_dir, name):
    img, glow = bake_layers(res, cam)
    paths = [save(img, os.path.join(out_dir, name + ".png"))]
    if glow is not None:
        paths.append(save(glow, os.path.join(out_dir, name + "_glow.png")))
    return paths


def write_fixed_bottom(res, cam, out_dir, name, size, shadow_dy=4):
    """Exact canvas size (w, h), bottom-centre anchor (= world origin), shadow baked in
    (field sign: it replaces a 150x170 sprite with the same offset)."""
    w, h = size
    sh = Image.fromarray(res.shadow)
    big = Image.new("RGBA", (w + sh.width, h + sh.height), (0, 0, 0, 0))
    # shadow canvas is centred on world origin + (0, shadow_dy)
    big.alpha_composite(sh, (w // 2, h + shadow_dy))
    base = big.crop((sh.width // 2, sh.height // 2, sh.width // 2 + w, sh.height // 2 + h))
    base.alpha_composite(Image.fromarray(res.rgba), (int(w // 2 - cam.ax), int(h - cam.ay)))
    return [save(base, os.path.join(out_dir, name + ".png"))]


def _task(job):
    kind, name = job
    t0 = time.time()
    if kind == "house":
        team, dmg = name.split(":")
        dmg = int(dmg)
        suffix = {0: "", 1: "_dmg1", 2: "_dmg2"}[dmg]
        res, cam = render_house(team, dmg)
        paths = write_building(res, OUT_BUILDINGS, "house_%s%s" % (team, suffix), shadow=(dmg == 0))
    elif kind == "ruin":
        res, cam = render_house_ruin(name)
        paths = write_building(res, OUT_BUILDINGS, "house_%s_ruin" % name)
    elif kind == "shop":
        res, cam = render_shop()
        paths = write_building(res, OUT_BUILDINGS, "shop")
    elif kind == "town_sign":
        res, cam = render_town_sign()
        paths = write_building(res, OUT_ENV, "town_sign")
    elif kind == "field_sign":
        res, cam = render_field_sign()
        paths = write_fixed_bottom(res, cam, OUT_ENV, "field_sign", (150, 170))
    elif kind == "lamp_post":
        res, cam = render_lamp_post()
        paths = write_building(res, OUT_ENV, "lamp_post")
    elif kind == "tree":
        res, cam = render_tree(name)
        paths = write_building(res, OUT_ENV, name)
    elif kind == "stump":
        res, cam = render_stump(seed=801)
        paths = write_centred(res, cam, OUT_ENV, "stump")
    elif kind == "hut":
        res, cam = render_hut(name)
        paths = write_building(res, OUT_VILLAGE, name)
    elif kind == "stall":
        res, cam = render_market_stall()
        paths = write_building(res, OUT_VILLAGE, "market_stall")
    elif kind == "lot":
        res, cam = render_build_lot()
        paths = write_centred(res, cam, OUT_VILLAGE, "build_site")
    elif kind == "prop":
        res, cam = render_prop(name)
        paths = write_centred(res, cam, OUT_PROPS, name)
    else:
        raise ValueError(kind)
    return "%-22s %5.1fs  %s" % (kind + ":" + name, time.time() - t0, ", ".join(os.path.relpath(p, ROOT) for p in paths))


def all_jobs():
    jobs = []
    for team in ("red", "blue"):
        for dmg in (2, 1, 0):
            jobs.append(("house", "%s:%d" % (team, dmg)))
        jobs.append(("ruin", team))
    jobs += [("shop", "shop"), ("tree", "tree_a"), ("tree", "tree_b"), ("tree", "tree_c")]
    for h in HUT_STYLES:
        jobs.append(("hut", h))
    jobs += [("stall", "market_stall"), ("lot", "build_site"), ("town_sign", "town_sign"), ("field_sign", "field_sign"),
             ("lamp_post", "lamp_post"), ("stump", "stump")]
    jobs += [("prop", p) for p in PROPS]
    return jobs


def contact_sheet(path):
    files = []
    for d in (OUT_BUILDINGS, OUT_ENV, OUT_VILLAGE, OUT_PROPS):
        for f in sorted(os.listdir(d)):
            if f.endswith(".png") and not f.endswith("_shadow.png") and not f.endswith("_glow.png"):
                files.append(os.path.join(d, f))
    ims = [Image.open(f).convert("RGBA") for f in files]
    W = 2400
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
    sheet.save(path)



# =============================================================================
# Prop layout (python3 tools/render_buildings.py --layout)
# Writes the deterministic decor layout into scenes/world/decor/prop_scatter.gd
# between "# BEGIN LAYOUT" and "# END LAYOUT". Positions are game px (world).
# Rules: off the road (overworld_ground*.png grey), clear of plots, doors,
# buildings, trees, lots, lamps and spawn points; medium props also stay off the
# lanes the neighbor/minions/helpers walk; solid props only outside WALK_AREA.
# =============================================================================

WORLD_X0, WORLD_X1 = -1440, 1920
WALK_Y0, WALK_Y1 = 500, 1490
SOUTH_Y0 = 960  # v0.11: the south meadow starts below the road
WORLD_Y1 = 1620
PROP_GD = os.path.join(ROOT, "scenes/world/decor/prop_scatter.gd")

# Game-px footprint radius (for spacing) and size class of every prop kind.
PROP_INFO = {
    # kind: (radius, class)  class: s = small decor, m = medium, b = big/solid
    "grass_1": (14, "s"), "grass_2": (16, "s"), "grass_3": (12, "s"),
    "flowers_daisy": (12, "s"), "flowers_poppy": (11, "s"), "flowers_bell": (11, "s"),
    "pebbles": (12, "s"), "rock_1": (11, "s"), "rock_2": (9, "s"), "rock_3": (13, "s"),
    "shrooms_red": (11, "s"), "shrooms_brown": (12, "s"), "shrooms_glow": (11, "s"),
    "fern_1": (26, "s"), "fern_2": (20, "s"),
    "bush_1": (32, "m"), "bush_2": (26, "m"), "bush_berry": (29, "m"), "bush_flower": (29, "m"),
    "fence_1": (24, "m"), "fence_2": (24, "m"), "fence_post": (5, "m"),
    "barrel": (11, "m"), "crate": (11, "m"), "crate_stack": (21, "m"), "sack": (9, "m"),
    "hay_bale": (17, "m"), "bucket": (8, "m"), "flower_pot": (8, "m"), "woodpile": (19, "m"),
    "boulder_1": (34, "b"), "boulder_2": (30, "b"), "log_1": (26, "b"), "log_2": (17, "b"),
}


# Approximate height (game px) of each prop above its anchor.
PROP_HEIGHT = {
    "barrel": 25, "boulder_1": 36, "boulder_2": 42, "bucket": 15, "bush_1": 43, "bush_2": 33, "bush_berry": 38,
    "bush_flower": 41, "crate": 23, "crate_stack": 34, "fence_1": 30, "fence_2": 30, "fence_post": 31,
    "fern_1": 17, "fern_2": 12, "flower_pot": 20, "flowers_bell": 15, "flowers_daisy": 15, "flowers_poppy": 16,
    "grass_1": 25, "grass_2": 31, "grass_3": 18, "hay_bale": 19, "log_1": 16, "log_2": 13, "pebbles": 6,
    "rock_1": 11, "rock_2": 9, "rock_3": 11, "sack": 21, "shrooms_brown": 16, "shrooms_glow": 16,
    "shrooms_red": 19, "woodpile": 28,
}


def _parse_tscn_positions(path):
    """{node name: (parent, (x, y))} for nodes with a position in a .tscn."""
    import re
    out = {}
    cur = None
    for line in open(path, encoding="utf-8"):
        m = re.match(r'\[node name="([^"]+)"(?: type="[^"]+")?(?: parent="([^"]*)")?', line)
        if m:
            cur = m.group(1)
            out[cur] = (m.group(2), (0.0, 0.0))
            continue
        m = re.match(r"position = Vector2\(([-\d.]+), ([-\d.]+)\)", line)
        if m and cur:
            out[cur] = (out[cur][0], (float(m.group(1)), float(m.group(2))))
    return out


def _road_mask():
    """Bool array [y, x - WORLD_X0] = road (grey path), dilated a little."""
    east = np.array(Image.open(os.path.join(ROOT, "assets/sprites/environment/overworld_ground.png")).convert("RGB")).astype(np.int16)
    west = np.array(Image.open(os.path.join(ROOT, "assets/sprites/environment/overworld_ground_west.png")).convert("RGB")).astype(np.int16)
    img = np.concatenate([west, east], axis=1)
    r, g, b = img[..., 0], img[..., 1], img[..., 2]
    road = (np.abs(r - g) < 24) & (np.abs(g - b) < 24) & (r < 170) & (r > 30)
    return road


def layout_blockers():
    ow = _parse_tscn_positions(os.path.join(ROOT, "scenes/world/overworld.tscn"))
    camp = _parse_tscn_positions(os.path.join(ROOT, "scenes/village/blue_camp/blue_camp.tscn"))
    rects = []  # (x0, y0, x1, y1, tag)
    def R(x, y, l, t, r, b, tag):
        rects.append((x - l, y - t, x + r, y + b, tag))
    for name, (parent, (x, y)) in ow.items():
        if parent == "Ground" and ("Plot" in name or name.startswith("Field")):
            R(x, y, 99 + 18, 95 + 18, 99 + 18, 24, "plot")
        if parent != "YSort":
            continue
        if name.endswith("House"):
            R(x, y, 112, 245, 112, 50, "house")
        elif name.endswith("Door"):
            R(x, y, 70, 100, 70, 52, "door")
        elif name == "Shop":
            R(x, y, 64, 312, 64, 56, "door")
        elif name == "TownSign":
            R(x, y, 86, 115, 86, 34, "sign")
        elif name.startswith("Tree"):
            R(x, y, 84, 200, 84, 46, "tree")
        elif name.startswith("VillageSite") or name.startswith("DefenseSite"):
            R(x, y, 106, 138, 106, 60, "lot")
        elif name == "TownHallBoard":
            R(x, y, 52, 84, 52, 30, "sign")
        elif name.startswith("LampPost"):
            R(x, y, 26, 125, 26, 24, "lamp")
        elif name in ("Player", "Neighbor"):
            R(x, y, 46, 50, 46, 40, "spawn")
    for name, (parent, (x, y)) in camp.items():
        if name.startswith("Hut") and parent == ".":
            R(x, y, 92, 132, 92, 56, "hut")
        elif name.startswith("Lv") and parent == ".":
            R(x, y, 70, 136, 70, 34, "hut")  # v0.7 blue village decor
    for name, (parent, (x, y)) in ow.items():
        if parent == "Markers":
            R(x, y, 46, 34, 46, 34, "door")
    return ow, camp, rects


def layout_lanes(ow, camp):
    """Straight walking lanes (segments) of the neighbor, minions and helpers."""
    pos = {n: p for n, (par, p) in ow.items()}
    red = pos["RedHouse"]
    attack = (red[0] + 110, red[1] - 15)
    lanes = [(pos["Neighbor"], attack), (pos["BlueHouse"], attack), (pos["BlueHouse"], pos["Neighbor"])]
    for name, (par, p) in camp.items():
        if name.startswith("Hut") and par == ".":
            lanes.append(((p[0], p[1] + 26), attack))
            lanes.append(((p[0], p[1] + 26), (red[0], red[1] + 40)))
    plots = [p for n, (par, p) in ow.items() if par == "Ground"]
    trees = [p for n, (par, p) in ow.items() if n.startswith("Tree")]
    for n, (par, p) in ow.items():
        if n.startswith("VillageSite"):
            home = (p[0], p[1] + 26)
            for q in plots:
                lanes.append((home, (q[0], q[1] - 40)))
            for q in trees:
                lanes.append((home, (q[0], q[1] + 14)))
            lanes.append((home, red))
    return lanes


def _seg_dist(px, py, a, b):
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    t = np.clip(((px - ax) * dx + (py - ay) * dy) / max(dx * dx + dy * dy, 1e-6), 0, 1)
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


_LANES_OFF = False


def make_layout():
    rng = np.random.default_rng(20260613)
    road = _road_mask()
    ow, camp, rects = layout_blockers()
    # v0.12: places the slot scenes fill at runtime (not in overworld.tscn): keep decor off them.
    for x0, y0, x1, y1, tag in ((1440, 1060, 1680, 1250, "mine"), (430, 1350, 700, 1490, "ruins"),
                                (200, 930, 470, 1030, "craft_yard"), (-20, 1070, 270, 1230, "festival"),
                                (-690, 1060, -350, 1220, "ranch_pen"), (500, 880, 590, 930, "mailbox")):
        rects.append((x0, y0, x1, y1, tag))
    lanes = layout_lanes(ow, camp)
    placed = []  # (kind, x, y, flip)

    def on_road(x, y, r):
        for ox, oy in ((0, 0), (-r, 0), (r, 0), (0, -r * 0.5), (0, r * 0.5)):
            xi, yi = int(x + ox - WORLD_X0), int(y + oy)
            if 0 <= xi < road.shape[1] and 0 <= yi < road.shape[0] and road[yi, xi]:
                return True
        return False

    def ok(kind, x, y, gap=0.65):
        r, cls = PROP_INFO[kind]
        if not (WORLD_X0 + 20 <= x <= WORLD_X1 - 20 and 385 <= y <= WORLD_Y1 - 8):
            return False
        if on_road(x, y, r + 8):
            return False
        for (x0, y0, x1, y1, tag) in rects:
            if x0 - r < x < x1 + r and y0 < y < y1 + r * 0.5:
                return False
        if cls != "s" and not _LANES_OFF:
            for a, b in lanes:
                if _seg_dist(x, y, a, b) < 30 + r:
                    return False
        if cls == "b" and (WALK_Y0 - 12 < y < SOUTH_Y0):
            return False  # solid props stay out of the village and off the road
        if y > WALK_Y1 and y - PROP_HEIGHT.get(kind, 30) < WALK_Y1 + 8:
            return False  # foreground props are drawn over characters: keep them below their feet
        for (k2, x2, y2, f2) in placed:
            r2 = PROP_INFO[k2][0]
            if (x - x2) ** 2 + ((y - y2) * 1.8) ** 2 < ((r + r2) * gap) ** 2:
                return False
        return True

    def put(kind, x, y, flip=None, gap=0.65):
        x, y = float(round(x)), float(round(y))
        if not ok(kind, x, y, gap):
            return False
        if flip is None:
            flip = bool(rng.random() < 0.5) if kind.startswith(("grass", "fern", "flowers")) else False
        placed.append((kind, x, y, flip))
        return True

    def pick(table):
        kinds = list(table.keys())
        w = np.array([table[k] for k in kinds], float)
        return kinds[int(rng.choice(len(kinds), p=w / w.sum()))]

    small = {"grass_1": 5, "grass_2": 1.5, "grass_3": 5, "flowers_daisy": 3, "flowers_poppy": 2.5, "flowers_bell": 2,
             "pebbles": 1.5, "rock_1": 1.2, "rock_2": 1.2, "rock_3": 1, "shrooms_red": 1.2, "shrooms_brown": 1.2,
             "fern_2": 1.5, "fern_1": 1.0, "shrooms_glow": 0.5}
    satellites = {"grass_1": 4, "grass_3": 4, "grass_2": 1, "fern_2": 2, "fern_1": 1.5, "flowers_daisy": 1.5,
                  "flowers_bell": 1, "rock_2": 1, "shrooms_brown": 1, "shrooms_red": 0.8, "pebbles": 0.6,
                  "shrooms_glow": 0.7}
    anchors_bg = {"bush_1": 4, "bush_2": 3, "bush_berry": 2, "bush_flower": 2, "boulder_1": 1.6, "boulder_2": 1.6,
                  "log_1": 1.0, "log_2": 0.8, "fern_1": 2}
    anchors_fg = {"bush_2": 2, "log_2": 0.8, "fern_1": 2, "rock_3": 1.5, "rock_1": 1.5,
                  "flowers_poppy": 1.5, "flowers_daisy": 1.5, "shrooms_red": 1, "grass_2": 1}

    def cluster(cx, cy, anchors, n_sat, spread):
        kind = pick(anchors)
        if not put(kind, cx, cy):
            return False
        for _ in range(n_sat):
            a = rng.uniform(0, 2 * math.pi)
            d = rng.uniform(0.5, 1.0) * spread
            put(pick(satellites), cx + math.cos(a) * d * 1.3, cy + abs(math.sin(a)) * d * 0.5 + rng.uniform(-4, 8))
        return True

    # 0) Hand-placed set dressing: fences framing the village, crates by the shop.
    for x in range(-1330, -600, 44):
        put("fence_1" if (x // 44) % 5 else "fence_2", x, 478 + (2 if (x // 44) % 2 else 0), gap=0.2)
    put("fence_post", -1352, 480, gap=0.2)
    global _LANES_OFF
    _LANES_OFF = True  # set dressing may stand by a lane (no collision)
    for kind, x, y in (("crate", 200, 808), ("barrel", 186, 796),
                       ("barrel", 8, 812), ("crate_stack", 22, 796), ("flower_pot", 40, 816),
                       ("hay_bale", -588, 722), ("crate", -592, 626), ("sack", -600, 640),
                       ("woodpile", -1100, 470), ("barrel", -1256, 472), ("crate_stack", -1232, 466),
                       ("hay_bale", -860, 472), ("sack", -840, 482),
                       ("woodpile", -1230, 1010), ("hay_bale", -1170, 1020), ("barrel", -1290, 1005),
                       ("crate", -660, 960), ("sack", -640, 968), ("bucket", -620, 972),
                       ("log_2", 1620, 462), ("log_1", 380, 455)):
        put(kind, x, y, gap=0.3)
    _LANES_OFF = False

    def fill(target, tries, gen):
        n = 0
        for _ in range(tries):
            if n >= target:
                break
            if gen():
                n += 1
        return n

    # 1) Background strip behind the walk area: dense clusters.
    fill(110, 4000, lambda: cluster(rng.uniform(WORLD_X0 + 30, WORLD_X1 - 30), rng.uniform(430, 488),
                                    anchors_bg, int(rng.integers(3, 7)), 40))
    fill(220, 5000, lambda: put(pick(small), rng.uniform(WORLD_X0 + 20, WORLD_X1 - 20), rng.uniform(392, 500), gap=0.9))

    # 2) Village band (where everyone walks): small decor in free spots.
    fill(380, 9000, lambda: put(pick(small), rng.uniform(WORLD_X0 + 20, WORLD_X1 - 20), rng.uniform(505, 885), gap=1.15))

    # 3) South meadow (v0.11): thickets of bushes, boulders and logs with undergrowth,
    #    then a carpet of small decor between them.
    fill(150, 9000, lambda: cluster(rng.uniform(WORLD_X0 + 40, WORLD_X1 - 40), rng.uniform(SOUTH_Y0, WALK_Y1 - 10),
                                    anchors_bg, int(rng.integers(3, 8)), 46))
    fill(760, 16000, lambda: put(pick(small), rng.uniform(WORLD_X0 + 20, WORLD_X1 - 20), rng.uniform(905, WALK_Y1), gap=1.05))

    # 4) Foreground below the walk area: low clusters and scattered bits.
    fill(60, 4000, lambda: cluster(rng.uniform(WORLD_X0 + 30, WORLD_X1 - 30), rng.uniform(WALK_Y1 + 45, WORLD_Y1 - 12),
                                   anchors_fg, int(rng.integers(2, 5)), 34))
    fill(170, 5000, lambda: put(pick(small), rng.uniform(WORLD_X0 + 20, WORLD_X1 - 20),
                                rng.uniform(WALK_Y1 + 20, WORLD_Y1 - 10), gap=1.2))

    placed.sort(key=lambda p: (p[2], p[1]))
    return placed, rects, lanes, road


def write_layout():
    placed, rects, lanes, road = make_layout()
    lines = ["const LAYOUT := ["]
    for kind, x, y, flip in placed:
        lines.append('\t[&"%s", %d, %d, %s],' % (kind, x, y, "true" if flip else "false"))
    lines.append("]")
    src = open(PROP_GD, encoding="utf-8").read()
    a = src.index("# BEGIN LAYOUT")
    b = src.index("# END LAYOUT")
    a = src.index("\n", a) + 1
    src = src[:a] + "\n".join(lines) + "\n" + src[b:]
    open(PROP_GD, "w", encoding="utf-8").write(src)
    counts = {}
    for k, *_ in placed:
        counts[k] = counts.get(k, 0) + 1
    print("layout: %d props -> %s" % (len(placed), os.path.relpath(PROP_GD, ROOT)))
    print("  " + ", ".join("%s %d" % kv for kv in sorted(counts.items())))
    return placed, rects, lanes, road


def layout_preview(path, placed, rects, lanes, road):
    """Debug picture: ground + blockers + lanes + props (1 px = 1 game px / 2)."""
    east = Image.open(os.path.join(ROOT, "assets/sprites/environment/overworld_ground.png")).convert("RGBA")
    west = Image.open(os.path.join(ROOT, "assets/sprites/environment/overworld_ground_west.png")).convert("RGBA")
    img = Image.new("RGBA", (WORLD_X1 - WORLD_X0, 1080))
    img.paste(west, (0, 0))
    img.paste(east, (1440, 0))
    d = ImageDraw.Draw(img, "RGBA")
    for (x0, y0, x1, y1, tag) in rects:
        d.rectangle((x0 - WORLD_X0, y0, x1 - WORLD_X0, y1), outline=(255, 0, 0, 255), width=2)
    for a, b in lanes:
        d.line((a[0] - WORLD_X0, a[1], b[0] - WORLD_X0, b[1]), fill=(255, 255, 0, 120), width=2)
    for kind, x, y, flip in placed:
        r, cls = PROP_INFO[kind]
        col = {"s": (255, 255, 255, 200), "m": (0, 160, 255, 230), "b": (255, 0, 255, 255)}[cls]
        d.ellipse((x - WORLD_X0 - r, y - r * 0.5, x - WORLD_X0 + r, y + r * 0.5), outline=col, width=2)
    d.rectangle((-1410 - WORLD_X0, WALK_Y0, -1410 + 3300 - WORLD_X0, WALK_Y1), outline=(0, 0, 0, 255), width=1)
    img.save(path)


def main(argv):
    if "--layout" in argv:
        res = write_layout()
        if os.environ.get("LAYOUT_PREVIEW"):
            layout_preview(os.environ["LAYOUT_PREVIEW"], *res)
        return
    preview = "--preview" in argv
    filters = [a for a in argv if not a.startswith("--")]
    jobs = [j for j in all_jobs() if not filters or any(f in j[0] + ":" + j[1] for f in filters)]
    for d in (OUT_BUILDINGS, OUT_ENV, OUT_VILLAGE, OUT_PROPS):
        os.makedirs(d, exist_ok=True)
    t0 = time.time()
    workers = int(os.environ.get("RENDER_WORKERS", "3"))
    if workers > 1 and len(jobs) > 1:
        import multiprocessing as mp
        with mp.get_context("fork").Pool(workers) as pool:
            for line in pool.imap_unordered(_task, jobs):
                print(line, flush=True)
    else:
        for j in jobs:
            print(_task(j), flush=True)
    print("rendered %d jobs in %.1fs" % (len(jobs), time.time() - t0))
    if preview:
        out = os.path.join(ROOT, "tools", "render_buildings_preview.png") if not os.environ.get("PREVIEW_OUT") else os.environ["PREVIEW_OUT"]
        contact_sheet(out)
        print("preview:", out)


if __name__ == "__main__":
    main(sys.argv[1:])
