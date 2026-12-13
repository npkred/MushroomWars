#!/usr/bin/env python3
"""Pre-rendered "3D" art for the farm, items, furniture and interiors (v0.6, stream A3).

    python3 tools/render_props.py              # everything
    python3 tools/render_props.py soil plants  # only some groups (see GROUPS at the bottom)
    python3 tools/render_props.py --preview    # also writes contact sheets to /tmp/a3_preview

A tiny deferred renderer written in numpy. Primitives (ellipsoids, tubes,
bevelled slabs, parametric sheets for leaves and petals, height fields for soil
and floors) are rasterised with supersampling into a G-buffer (depth, normal,
albedo, material). One lighting pass then lights everything with the shared v0.6
sun (key from the upper left and slightly in front, cool sky fill, subtle rim from
the back right), screen-space ambient occlusion, screen-space shadows, Blinn-Phong
specular and an environment reflection for metals. Finally the image is
downsampled (anti-aliasing) and gets a thin near-black outline.

All art is drawn at 2x world size and shown at scale 0.5 in Godot.
Deterministic: every random number comes from a fixed seed.
Needs: Python 3, numpy, scipy, pillow.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets/sprites")
PREVIEW_DIR = "/tmp/a3_preview"


# =============================================================================
# Colour helpers
# =============================================================================

def lin(c):
    """sRGB 0..255 (tuple or hex string) -> linear float RGB."""
    if isinstance(c, str):
        c = tuple(int(c.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4))
    return (np.asarray(c[:3], np.float32) / 255.0) ** 2.2


def to_srgb(c):
    return np.clip(c, 0.0, 1.0) ** (1.0 / 2.2)


def mix(a, b, t):
    t = np.asarray(t, np.float32)
    if t.ndim and (np.ndim(a) or np.ndim(b)) and t.shape[-1] not in (1, 3):
        t = t[..., None]
    return a + (b - a) * t


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def unit(v):
    v = np.asarray(v, np.float64)
    return v / np.linalg.norm(v)


# =============================================================================
# The shared v0.6 light rig (same for every art stream)
# =============================================================================

SUN = unit((-0.45, -0.75, 0.5))          # direction TOWARD the light (x right, y down, z to viewer)
SUN_COL = np.array((1.0, 0.96, 0.88), np.float32)
SKY_COL = np.array((0.55, 0.65, 0.85), np.float32) * 0.35
BOUNCE_COL = np.array((0.50, 0.42, 0.30), np.float32) * 0.12
RIM_DIR = unit((0.85, -0.35, 0.0))       # rim comes from the back right
RIM_COL = np.array((1.0, 0.97, 0.92), np.float32) * 0.40
AMBIENT = 0.05
OUTLINE = (0x12, 0x0A, 0x06)
# Ground planes (soil, floors) are seen from above at this angle (3/4 view).
GROUND_TILT = math.radians(50.0)


# =============================================================================
# Noise (deterministic hash-based value noise)
# =============================================================================

def _hash(ix, iy, seed):
    h = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = h ^ (h >> 16)
    return (h & 0xFFFF).astype(np.float32) / 65535.0 * 2.0 - 1.0


def vnoise(x, y, seed=0):
    """Smooth value noise in [-1, 1]."""
    x = np.asarray(x, np.float32)
    y = np.asarray(y, np.float32)
    x0 = np.floor(x)
    y0 = np.floor(y)
    fx = x - x0
    fy = y - y0
    ix = x0.astype(np.int64)
    iy = y0.astype(np.int64)
    u = fx * fx * (3 - 2 * fx)
    v = fy * fy * (3 - 2 * fy)
    a = _hash(ix, iy, seed)
    b = _hash(ix + 1, iy, seed)
    c = _hash(ix, iy + 1, seed)
    d = _hash(ix + 1, iy + 1, seed)
    return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v


def fbm(x, y, octaves=4, seed=0, lac=2.03, gain=0.5):
    total = np.zeros(np.broadcast(np.asarray(x), np.asarray(y)).shape, np.float32)
    amp = 1.0
    norm = 0.0
    fx, fy = np.asarray(x, np.float32), np.asarray(y, np.float32)
    for o in range(octaves):
        total += amp * vnoise(fx, fy, seed + o * 31)
        norm += amp
        amp *= gain
        fx = fx * lac + 17.3
        fy = fy * lac - 9.1
    return total / norm


def worley(x, y, scale, seed=0):
    """Distance to the nearest random feature point (cells of size `scale`). ~0..1."""
    x = np.asarray(x, np.float32) / scale
    y = np.asarray(y, np.float32) / scale
    ix = np.floor(x).astype(np.int64)
    iy = np.floor(y).astype(np.int64)
    best = np.full(x.shape, 9.0, np.float32)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx = ix + dx
            cy = iy + dy
            px = cx + 0.5 + 0.45 * _hash(cx, cy, seed)
            py = cy + 0.5 + 0.45 * _hash(cx, cy, seed + 7)
            d = (x - px) ** 2 + (y - py) ** 2
            best = np.minimum(best, d)
    return np.sqrt(best)


# =============================================================================
# Materials
# =============================================================================

class Mat:
    """Surface material. `col` is sRGB 0..255 (converted to linear)."""

    def __init__(self, col, spec=0.12, shin=18.0, metal=0.0, trans=0.0, env=0.0, emit=None, rim=1.0):
        self.col = lin(col) if not isinstance(col, np.ndarray) else col
        self.spec = spec
        self.shin = shin
        self.metal = metal
        self.trans = trans
        self.env = env
        self.emit = None if emit is None else np.asarray(emit, np.float32)
        self.rim = rim

    def but(self, **kw):
        m = Mat.__new__(Mat)
        m.__dict__.update(self.__dict__)
        for k, v in kw.items():
            setattr(m, k, lin(v) if k == "col" and not isinstance(v, np.ndarray) else v)
        return m


# =============================================================================
# Canvas: G-buffer + primitives + lighting
# =============================================================================

class Canvas:
    def __init__(self, w, h, ss=4):
        self.w, self.h, self.ss = int(w), int(h), int(ss)
        H, W = self.h * ss, self.w * ss
        self.z = np.full((H, W), -1e9, np.float32)
        self.n = np.zeros((H, W, 3), np.float32)
        self.n[..., 2] = 1.0
        self.alb = np.zeros((H, W, 3), np.float32)
        self.spec = np.zeros((H, W), np.float32)
        self.shin = np.full((H, W), 16.0, np.float32)
        self.metal = np.zeros((H, W), np.float32)
        self.trans = np.zeros((H, W), np.float32)
        self.env = np.zeros((H, W), np.float32)
        self.rim = np.ones((H, W), np.float32)
        self.emit = np.zeros((H, W, 3), np.float32)
        self.oid = np.zeros((H, W), np.int32)
        # Soft shadow cast on the (invisible) ground under the sprite: alpha 0..1.
        self.ground_shadow = np.zeros((H, W), np.float32)
        self._next = 1

    def new_id(self):
        self._next += 1
        return self._next

    # --- low level -------------------------------------------------------------

    def box(self, x0, y0, x1, y1):
        s = self.ss
        i0 = max(0, int(math.floor(y0 * s)))
        i1 = min(self.h * s, int(math.ceil(y1 * s)) + 1)
        j0 = max(0, int(math.floor(x0 * s)))
        j1 = min(self.w * s, int(math.ceil(x1 * s)) + 1)
        if i1 <= i0 or j1 <= j0:
            return None
        ys = (np.arange(i0, i1, dtype=np.float32) + 0.5) / s
        xs = (np.arange(j0, j1, dtype=np.float32) + 0.5) / s
        X, Y = np.meshgrid(xs, ys)
        return (slice(i0, i1), slice(j0, j1)), X, Y

    def write(self, sl, mask, z, n, alb, mat, oid=None, spec=None, metal=None, emit=None):
        zb = self.z[sl]
        m = mask & (z > zb)
        if not m.any():
            return m
        zb[m] = z[m]
        self.n[sl][m] = n[m]
        if np.ndim(alb) == 3:
            self.alb[sl][m] = alb[m]
        else:
            self.alb[sl][m] = alb
        self.spec[sl][m] = mat.spec if spec is None else (spec[m] if np.ndim(spec) else spec)
        self.shin[sl][m] = mat.shin
        self.metal[sl][m] = mat.metal if metal is None else (metal[m] if np.ndim(metal) else metal)
        self.trans[sl][m] = mat.trans
        self.env[sl][m] = mat.env
        self.rim[sl][m] = mat.rim
        e = emit if emit is not None else mat.emit
        if e is not None:
            self.emit[sl][m] = e[m] if np.ndim(e) == 3 else e
        else:
            self.emit[sl][m] = 0.0
        self.oid[sl][m] = oid if oid is not None else self.new_id()
        return m

    @staticmethod
    def _albedo(mat, tex, ctx):
        if tex is None:
            return mat.col
        return tex(ctx)

    # --- primitives ---------------------------------------------------------------

    def ellipsoid(self, c, r, mat, rot=0.0, oid=None, tex=None, clip=None, bump=None):
        """Ellipsoid centred at c=(x,y,z), radii r=(rx,ry,rz), rotated `rot` around the view axis.
        clip(ctx) -> bool mask to cut parts away. bump(ctx) -> height added (normals follow)."""
        cx, cy, cz = c
        rx, ry, rz = r
        R = max(rx, ry) + 1
        b = self.box(cx - R, cy - R, cx + R, cy + R)
        if b is None:
            return
        sl, X, Y = b
        dx, dy = X - cx, Y - cy
        cs, sn = math.cos(rot), math.sin(rot)
        lx = dx * cs + dy * sn
        ly = -dx * sn + dy * cs
        u = lx / rx
        v = ly / ry
        q = 1.0 - u * u - v * v
        m = q > 0
        w = np.sqrt(np.clip(q, 0, 1))
        z = cz + rz * w
        nlx, nly, nz = u / rx, v / ry, w / rz
        n = np.stack([nlx * cs - nly * sn, nlx * sn + nly * cs, nz], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9
        ctx = dict(X=X, Y=Y, u=u, v=v, w=w, n=n, z=z, m=m)
        if bump is not None:
            hb = bump(ctx) * m
            z = z + hb
            gy, gx = np.gradient(hb, 1.0 / self.ss)
            n = n + np.stack([-gx, -gy, np.zeros_like(gx)], -1) * n[..., 2:3]
            n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9
            ctx["n"] = n
        if clip is not None:
            m = m & clip(ctx)
        self.write(sl, m, z, n, self._albedo(mat, tex, ctx), mat, oid)

    def sphere(self, c, r, mat, **kw):
        self.ellipsoid(c, (r, r, r), mat, **kw)

    def tube(self, pts, radii, mat, oid=None, tex=None, flat=1.0):
        """A round tube along a 3D polyline (x, y, z) with a radius per point.
        tex(ctx) gets u (length along the tube, px) and v (-1..1 across)."""
        pts = np.asarray(pts, np.float32)
        radii = np.broadcast_to(np.asarray(radii, np.float32), (len(pts),))
        seg = np.linalg.norm(np.diff(pts[:, :2], axis=0), axis=1)
        cum = np.concatenate([[0.0], np.cumsum(seg)])
        if oid is None:
            oid = self.new_id()
        for i in range(len(pts) - 1):
            A, B = pts[i], pts[i + 1]
            ra, rb = float(radii[i]), float(radii[i + 1])
            R = max(ra, rb) + 1
            b = self.box(min(A[0], B[0]) - R, min(A[1], B[1]) - R, max(A[0], B[0]) + R, max(A[1], B[1]) + R)
            if b is None:
                continue
            sl, X, Y = b
            abx, aby = B[0] - A[0], B[1] - A[1]
            L2 = abx * abx + aby * aby
            if L2 < 1e-9:
                t = np.zeros_like(X)
            else:
                t = np.clip(((X - A[0]) * abx + (Y - A[1]) * aby) / L2, 0.0, 1.0)
            cxp = A[0] + t * abx
            cyp = A[1] + t * aby
            r = ra + (rb - ra) * t
            dx, dy = X - cxp, Y - cyp
            d2 = dx * dx + dy * dy
            m = d2 < r * r
            h = np.sqrt(np.clip(r * r - d2, 0, None))
            z = A[2] + (B[2] - A[2]) * t + h * flat
            n = np.stack([dx / np.maximum(r, 1e-6), dy / np.maximum(r, 1e-6), h / np.maximum(r, 1e-6) / max(flat, 1e-3)], -1)
            n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9
            L = math.sqrt(L2) if L2 > 0 else 1.0
            across = (dx * (-aby) + dy * abx) / L / np.maximum(r, 1e-6)
            ctx = dict(X=X, Y=Y, u=cum[i] + t * L, v=across, n=n, z=z, t=t, seg=i, m=m)
            self.write(sl, m, z, n, self._albedo(mat, tex, ctx), mat, oid)

    def poly_mask(self, poly, pad=2):
        """Rasterise a polygon (output px coords) at supersampled resolution.
        Returns (sl, X, Y, mask) for its bounding box."""
        poly = np.asarray(poly, np.float32)
        b = self.box(poly[:, 0].min() - pad, poly[:, 1].min() - pad, poly[:, 0].max() + pad, poly[:, 1].max() + pad)
        if b is None:
            return None
        sl, X, Y = b
        s = self.ss
        img = Image.new("L", (X.shape[1], X.shape[0]), 0)
        ox, oy = sl[1].start, sl[0].start
        pts = [(float(x * s - ox), float(y * s - oy)) for x, y in poly]
        ImageDraw.Draw(img).polygon(pts, fill=255)
        return sl, X, Y, np.asarray(img) > 127

    def heightmap(self, sl, X, Y, mask, hmap, z0, mat, oid=None, tex=None, extra=None):
        """Write a surface whose depth is z0 + hmap (output px); normals from the gradient."""
        gy, gx = np.gradient(hmap.astype(np.float32), 1.0 / self.ss)
        n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        z = z0 + hmap if np.ndim(z0) == 0 else z0 + hmap
        ctx = dict(X=X, Y=Y, n=n, z=z, h=hmap, m=mask)
        if extra:
            ctx.update(extra)
        return self.write(sl, mask, z, n, self._albedo(mat, tex, ctx), mat, oid)

    def slab(self, poly, z0, height, mat, bevel=3.0, oid=None, tex=None, profile="round", zfn=None, dome=0.0):
        """Bevelled extrusion of a polygon facing the viewer (planks, blades, boards).
        zfn(X, Y) adds a custom height; dome adds a pillow bulge."""
        r = self.poly_mask(poly)
        if r is None:
            return
        sl, X, Y, mask = r
        dist = ndimage.distance_transform_edt(mask) / self.ss
        x = np.clip(dist / max(bevel, 1e-3), 0, 1)
        if profile == "round":
            h = np.sqrt(1 - (1 - x) ** 2)
        elif profile == "chamfer":
            h = x
        else:
            h = x * x * (3 - 2 * x)
        hmap = height * h
        if dome:
            dmax = max(dist.max(), 1e-3)
            hmap = hmap + dome * np.sqrt(np.clip(dist / dmax, 0, 1))
        if zfn is not None:
            hmap = hmap + zfn(X, Y) * (dist > 0)
        self.heightmap(sl, X, Y, mask, hmap, z0, mat, oid, tex, extra=dict(dist=dist))

    def surface(self, fn, mat, nu=None, nv=None, oid=None, tex=None, back_tex=None, density=1.6):
        """Splat a parametric sheet. fn(U, V) -> (P[...,3], valid mask). U, V in [0, 1].
        Two sided: where the normal faces away, the back side (back_tex) shows."""
        s = self.ss
        if nu is None or nv is None:
            cu, cv = np.meshgrid(np.linspace(0, 1, 24), np.linspace(0, 1, 24))
            P, _ = fn(cu, cv)
            du = np.linalg.norm(np.diff(P[..., :2], axis=1), axis=-1).max() * 23
            dv = np.linalg.norm(np.diff(P[..., :2], axis=0), axis=-1).max() * 23
            nu = int(max(8, du * s * density))
            nv = int(max(8, dv * s * density))
        U, V = np.meshgrid(np.linspace(0, 1, nu, dtype=np.float32), np.linspace(0, 1, nv, dtype=np.float32))
        P, valid = fn(U, V)
        P = P.astype(np.float32)
        Pu = np.gradient(P, axis=1)
        Pv = np.gradient(P, axis=0)
        n = np.cross(Pu, Pv)
        n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-12
        front = n[..., 2] >= 0
        n = np.where(front[..., None], n, -n)
        ctx = dict(U=U, V=V, P=P, n=n, front=front)
        albf = self._albedo(mat, tex, ctx)
        if back_tex is not None:
            albb = back_tex(ctx)
            albf = np.where(front[..., None], np.broadcast_to(albf, P.shape), np.broadcast_to(albb, P.shape))
        else:
            albf = np.broadcast_to(albf, P.shape)
        ix = np.floor(P[..., 0] * s).astype(np.int64)
        iy = np.floor(P[..., 1] * s).astype(np.int64)
        H, W = self.z.shape
        ok = valid & (ix >= 0) & (iy >= 0) & (ix < W) & (iy < H)
        if not ok.any():
            return
        idx = (iy * W + ix)[ok]
        zz = P[..., 2][ok]
        order = np.lexsort((zz, idx))
        idx_s = idx[order]
        last = np.ones(len(idx_s), bool)
        last[:-1] = idx_s[1:] != idx_s[:-1]
        sel = order[last]
        pix = idx[sel]
        zsel = zz[sel]
        zflat = self.z.reshape(-1)
        win = zsel > zflat[pix]
        pix = pix[win]
        sel = sel[win]
        if oid is None:
            oid = self.new_id()
        zflat[pix] = zsel[win]
        self.n.reshape(-1, 3)[pix] = n[ok][sel]
        self.alb.reshape(-1, 3)[pix] = albf[ok][sel]
        self.spec.reshape(-1)[pix] = mat.spec
        self.shin.reshape(-1)[pix] = mat.shin
        self.metal.reshape(-1)[pix] = mat.metal
        self.trans.reshape(-1)[pix] = mat.trans
        self.env.reshape(-1)[pix] = mat.env
        self.rim.reshape(-1)[pix] = mat.rim
        self.emit.reshape(-1, 3)[pix] = 0.0 if mat.emit is None else mat.emit
        self.oid.reshape(-1)[pix] = oid
        # Close pin holes left by the splatting (1 ss-pixel gaps inside the sheet).
        self._fill_holes(oid)

    def _fill_holes(self, oid):
        mine = self.oid == oid
        closed = ndimage.binary_closing(mine, structure=np.ones((3, 3), bool))
        holes = closed & ~mine & (self.z < -1e8)
        if not holes.any():
            return
        # copy from the nearest pixel of this object
        _, (ii, jj) = ndimage.distance_transform_edt(~mine, return_indices=True)
        hi, hj = np.nonzero(holes)
        si, sj = ii[hi, hj], jj[hi, hj]
        for buf in (self.z, self.spec, self.shin, self.metal, self.trans, self.env, self.rim, self.oid):
            buf[hi, hj] = buf[si, sj]
        for buf in (self.n, self.alb, self.emit):
            buf[hi, hj] = buf[si, sj]

    def shadow_blob(self, cx, cy, rx, ry, alpha=0.45, soft=0.6):
        """Soft contact shadow on the ground under the sprite (composited under everything)."""
        R = max(rx, ry) * 1.6
        b = self.box(cx - R, cy - R, cx + R, cy + R)
        if b is None:
            return
        sl, X, Y = b
        d = np.sqrt(((X - cx) / rx) ** 2 + ((Y - cy) / ry) ** 2)
        a = alpha * (1.0 - smoothstep(1.0 - soft, 1.0 + soft * 0.5, d))
        self.ground_shadow[sl] = np.maximum(self.ground_shadow[sl], a)

    # --- lighting ----------------------------------------------------------------

    def filled(self):
        return self.oid > 0

    def ssao(self, radii=(2.0, 6.0), strength=(0.10, 0.05)):
        f = self.filled().astype(np.float32)
        zf = np.where(f > 0, self.z, 0.0).astype(np.float32)
        ao = np.ones_like(zf)
        for r, k in zip(radii, strength):
            sig = r * self.ss
            den = ndimage.gaussian_filter(f, sig) + 1e-6
            avg = ndimage.gaussian_filter(zf * f, sig) / den
            occ = np.clip(avg - self.z, 0, None)
            ao *= np.exp(-k * occ)
        return np.where(f > 0, ao, 1.0)

    def shadows(self, max_len=30.0, soft=1.2, bias=0.6):
        """Screen-space shadows: march toward the sun through the depth buffer."""
        s = self.ss
        z = self.z
        H, W = z.shape
        lxy = math.hypot(SUN[0], SUN[1])
        dx, dy = SUN[0] / lxy, SUN[1] / lxy
        rise = SUN[2] / lxy  # depth gained per output px travelled toward the light
        occ = np.zeros_like(z)
        steps = int(max_len)
        for k in range(1, steps + 1):
            ox = int(round(dx * k * s))
            oy = int(round(dy * k * s))
            shifted = np.full_like(z, -1e9)
            ys0, ys1 = max(0, -oy), min(H, H - oy)
            xs0, xs1 = max(0, -ox), min(W, W - ox)
            if ys1 <= ys0 or xs1 <= xs0:
                break
            shifted[ys0:ys1, xs0:xs1] = z[ys0 + oy:ys1 + oy, xs0 + ox:xs1 + ox]
            diff = shifted - (z + k * rise + bias)
            occ = np.maximum(occ, np.clip(diff / 2.0, 0, 1))
        if soft > 0:
            occ = ndimage.gaussian_filter(occ, soft * s)
        return 1.0 - np.clip(occ, 0, 1)

    def shade(self, shadows=True, ao=True, shadow_len=30.0, exposure=1.0, sun=None, sun_col=None,
              sky=None, extra_light=None):
        sun = SUN if sun is None else unit(sun)
        sun_col = SUN_COL if sun_col is None else np.asarray(sun_col, np.float32)
        sky = SKY_COL if sky is None else np.asarray(sky, np.float32)
        n = self.n
        alb = self.alb
        ndl = n @ sun.astype(np.float32)
        sh = self.shadows(shadow_len) if shadows else np.ones(self.z.shape, np.float32)
        occ = self.ssao() if ao else np.ones(self.z.shape, np.float32)
        hemi = np.clip(0.5 - 0.5 * n[..., 1], 0, 1)
        trans = self.trans[..., None]
        # wrap lighting on translucent surfaces (leaves, petals, cloth) for a softer look
        wrap = 0.35 * self.trans
        diff = np.clip((ndl + wrap) / (1 + wrap), 0, 1)
        direct = sun_col * (diff * sh)[..., None]
        ambient = (sky * hemi[..., None] + BOUNCE_COL * (1 - hemi)[..., None] + AMBIENT) * occ[..., None]
        col = alb * (direct + ambient)
        if extra_light is not None:
            col = col + alb * extra_light
        # back light through thin things
        back = np.clip(-ndl, 0, 1) * sh
        col = col + alb * trans * sun_col * (0.55 * back + 0.12)[..., None]
        # specular (Blinn-Phong)
        hv = unit(sun + np.array((0, 0, 1.0)))
        ndh = np.clip(n @ hv.astype(np.float32), 0, 1)
        spec = self.spec * ndh ** self.shin * (sh * (ndl > 0))
        metal = self.metal[..., None]
        spec_col = (1 - metal) * sun_col + metal * alb * 1.6
        # environment reflection (metals, varnish): sky above the horizon, warm ground below
        rz = 2 * n[..., 2] * n[..., 2] - 1
        ry = 2 * n[..., 2] * n[..., 1]
        rx = 2 * n[..., 2] * n[..., 0]
        up = -ry
        upc = np.clip(up, 0, 1)
        upk = upc ** 1.6
        sky_env = np.stack([0.16 + 0.95 * upk, 0.22 + 0.90 * upk, 0.36 + 0.78 * upk], -1)
        ground_env = np.stack([0.20 - 0.08 * up, 0.14 - 0.06 * up, 0.09 - 0.04 * up], -1)
        hz = smoothstep(-0.06, 0.06, up)[..., None]
        env = ground_env * (1 - hz) + sky_env * hz
        # a bright soft window streak (studio light) makes metal read as metal
        streak = np.exp(-((rx + 0.35) ** 2) / 0.03 - ((up - 0.45) ** 2) / 0.12)[..., None] * 1.6
        env = env + streak * SUN_COL
        envw = self.env[..., None]
        refl = env * occ[..., None]
        fres = (0.06 + 0.94 * (1 - np.clip(n[..., 2], 0, 1)) ** 4)[..., None]
        col = col * (1 - metal * 0.9) + metal * alb * refl * 1.05 + (1 - metal) * envw * fres * refl
        col = col + spec_col * spec[..., None]
        # rim from the back right
        rim = (1 - np.clip(n[..., 2], 0, 1)) ** 2.2 * np.clip(n[..., 0] * RIM_DIR[0] + n[..., 1] * RIM_DIR[1], 0, 1)
        col = col + RIM_COL * (rim * self.rim * occ)[..., None] * (0.4 + 0.6 * alb / (alb.max(-1, keepdims=True) + 1e-3))
        col = col + self.emit
        return col * exposure

    # --- output ------------------------------------------------------------------

    def inner_lines(self, thr=2.5, width=1.0):
        """Lines where one object passes in front of another (depth jump)."""
        z = self.z
        oid = self.oid
        line = np.zeros(z.shape, bool)
        for ax in (0, 1):
            a_id = oid
            b_id = np.roll(oid, -1, axis=ax)
            a_z = z
            b_z = np.roll(z, -1, axis=ax)
            edge = (a_id != b_id) & (a_id > 0) & (b_id > 0) & (np.abs(a_z - b_z) > thr)
            if ax == 0:
                edge[-1, :] = False
            else:
                edge[:, -1] = False
            behind_a = edge & (a_z < b_z)
            behind_b = edge & (b_z < a_z)
            line |= behind_a
            line |= np.roll(behind_b, 1, axis=ax)
        if width > 1.0 / self.ss:
            r = int(round(width * self.ss / 2))
            if r > 0:
                line = ndimage.binary_dilation(line, iterations=r)
        return line & self.filled()

    def render(self, outline=2.0, inner=1.0, inner_alpha=0.5, inner_thr=2.5, shadows=True, ao=True,
               shadow_len=30.0, exposure=1.0, outline_col=OUTLINE, extra_light=None, sun=None, sky=None,
               sun_col=None, post=None):
        """Light, anti-alias, outline. Returns a PIL RGBA image."""
        s = self.ss
        col = self.shade(shadows=shadows, ao=ao, shadow_len=shadow_len, exposure=exposure,
                         extra_light=extra_light, sun=sun, sky=sky, sun_col=sun_col)
        if post is not None:
            col = post(self, col)
        # soft tone curve (shoulder above 0.8)
        hi = col > 0.8
        col = np.where(hi, 0.8 + 0.2 * (1 - np.exp(-(col - 0.8) / 0.2)), col)
        f = self.filled().astype(np.float32)
        if inner > 0 and inner_alpha > 0:
            ln = self.inner_lines(inner_thr, inner).astype(np.float32) * inner_alpha
            oc = lin(outline_col)
            col = col * (1 - ln[..., None]) + oc * ln[..., None]
        srgb = to_srgb(col)
        H, W = self.h, self.w

        def down(a):
            if a.ndim == 2:
                return a.reshape(H, s, W, s).mean(axis=(1, 3))
            return a.reshape(H, s, W, s, a.shape[-1]).mean(axis=(1, 3))

        a = down(f)
        rgb = down(srgb * f[..., None]) / np.maximum(a[..., None], 1e-6)
        out = np.zeros((H, W, 4), np.float32)
        out[..., :3] = rgb
        out[..., 3] = a
        # outline: everything within `outline` px of the shape
        if outline > 0:
            dist = ndimage.distance_transform_edt(f < 0.5) / s
            ol = down(np.clip(outline + 0.5 - dist * 1.0, 0, 1) * (dist > 0)) if True else None
            ol = np.clip(ol, 0, 1)
            oc = np.asarray(outline_col, np.float32) / 255.0
            out = _over(out, np.concatenate([np.broadcast_to(oc, (H, W, 3)), ol[..., None]], -1))
        gs = down(self.ground_shadow)
        if gs.max() > 0:
            sh = np.zeros((H, W, 4), np.float32)
            sh[..., :3] = np.array((0.10, 0.07, 0.05))
            sh[..., 3] = gs
            out = _over(out, sh)
        return Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def _over(top, bottom):
    """Porter-Duff 'over' for straight-alpha float RGBA."""
    ta = top[..., 3:4]
    ba = bottom[..., 3:4]
    a = ta + ba * (1 - ta)
    rgb = (top[..., :3] * ta + bottom[..., :3] * ba * (1 - ta)) / np.maximum(a, 1e-6)
    return np.concatenate([rgb, a], -1)


def over_img(top, bottom, xy=(0, 0)):
    """Paste PIL RGBA `top` over `bottom` at xy (alpha composite in place)."""
    bottom.alpha_composite(top, dest=(int(xy[0]), int(xy[1])))
    return bottom


# =============================================================================
# Saving
# =============================================================================

WRITTEN = []


def save(img, rel):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, optimize=True)
    WRITTEN.append(rel)
    print("wrote", rel, img.size)


# =============================================================================
# Ground helpers
# =============================================================================

def ground_normals(h, ss, tilt=GROUND_TILT):
    """Normals of a ground height field seen in the 3/4 view (screen space).
    h is in output px; flat ground faces up-and-toward the viewer."""
    gy, gx = np.gradient(h.astype(np.float32), 1.0 / ss)
    # foreshortening: one screen px down = 1/sin(tilt) px of ground depth
    gy = gy * math.sin(tilt)
    nw = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    nw /= np.linalg.norm(nw, axis=-1, keepdims=True)
    se, ce = math.sin(tilt), math.cos(tilt)
    nx = nw[..., 0]
    ny = nw[..., 1] * se - nw[..., 2] * ce
    nz = nw[..., 1] * ce + nw[..., 2] * se
    return np.stack([nx, ny, nz], -1)


def splat_bumps(shape, ss, pts, radii, heights):
    """Sum of gaussian bumps (output px units) on a grid of `shape` (ss res)."""
    out = np.zeros(shape, np.float32)
    radii = np.asarray(radii)
    for lo, hi in ((0, 1.6), (1.6, 2.6), (2.6, 4.0), (4.0, 99)):
        sel = (radii >= lo) & (radii < hi)
        if not sel.any():
            continue
        imp = np.zeros(shape, np.float32)
        for (x, y), hgt in zip(np.asarray(pts)[sel], np.asarray(heights)[sel]):
            i, j = int(y * ss), int(x * ss)
            if 0 <= i < shape[0] and 0 <= j < shape[1]:
                imp[i, j] += hgt
        sig = radii[sel].mean() * ss * 0.6
        out += ndimage.gaussian_filter(imp, sig) * (2 * math.pi * sig * sig)
    return out


# =============================================================================
# Farm: soil plot, planting hills, wet patches
# =============================================================================

PLOT_W, PLOT_H = 198, 95   # world px (the plot's footprint; FarmPlot.PLOT_SIZE)
# Spot centres in plot px. KEEP IN SYNC with SPOT_CENTERS in scenes/farm/farm_plot/farm_plot.gd
SPOT_CENTERS = [(27, 39), (59, 22), (58, 47), (92, 26), (97, 50), (129, 30), (127, 58), (152, 41)]
# Pairs of spots that share one raised bed (the 4 diagonal rows of the original sketch).
BEDS = [(0, 1), (2, 3), (4, 5), (6, 7)]
SOIL_PAD = 12              # world px of margin around the plot (edge grass, shadow)
SOIL_SIZE = ((PLOT_W + 2 * SOIL_PAD) * 2, (PLOT_H + 2 * SOIL_PAD) * 2)
WET_SIZE = (88, 56)        # wet patch around one spot (2x px), anchored at its centre
HILL_SIZE = (48, 28)       # planting hill (2x px), anchor at HILL_ANCHOR
HILL_ANCHOR = (24, 15)

SOIL_DRY = Mat((112, 80, 56), spec=0.05, shin=8)
SOIL_WET = Mat((58, 38, 26), spec=0.2, shin=30, env=0.08)


def spot_px(mirrored):
    """Spot centres in soil-texture px (2x, with the padding)."""
    out = []
    for x, y in SPOT_CENTERS:
        if mirrored:
            x = PLOT_W - x
        out.append(((x + SOIL_PAD) * 2.0, (y + SOIL_PAD) * 2.0))
    return out


def _seg_dist(X, Y, p0, p1):
    d = np.array(p1) - np.array(p0)
    L2 = float(d @ d)
    t = np.clip(((X - p0[0]) * d[0] + (Y - p0[1]) * d[1]) / L2, -0.0, 1.0)
    return np.hypot(X - (p0[0] + t * d[0]), Y - (p0[1] + t * d[1])), t


def soil_fields(c, mirrored):
    """Height + material fields of the plot on canvas c (identical for dry and wet)."""
    H, W = c.z.shape
    s = c.ss
    ys = (np.arange(H, dtype=np.float32) + 0.5) / s
    xs = (np.arange(W, dtype=np.float32) + 0.5) / s
    X, Y = np.meshgrid(xs, ys)
    spots = spot_px(mirrored)
    ridge = np.zeros_like(X)
    d_union = np.full_like(X, 1e9)
    bed_u = np.zeros_like(X)  # coordinate along the nearest bed (for rake lines)
    rr = 19.0                 # bed half width (2x px)
    for a, b in BEDS:
        p0, p1 = np.array(spots[a]), np.array(spots[b])
        d = unit(p1 - p0)
        e0, e1 = p0 - d * 30, p1 + d * 30
        dist, t = _seg_dist(X, Y, e0, e1)
        # beds narrow a little at their ends
        r_here = rr * (0.85 + 0.15 * np.sin(np.clip(t, 0, 1) * math.pi))
        prof = np.clip(1 - (dist / r_here) ** 2, 0, 1) ** 0.75
        ends = smoothstep(0.0, 0.12, t) * smoothstep(1.0, 0.88, t)
        prof = prof * (0.35 + 0.65 * ends)
        closer = dist - r_here < d_union
        bed_u = np.where(closer, (X - e0[0]) * d[0] + (Y - e0[1]) * d[1], bed_u)
        # smooth union (polynomial smin) so the beds merge into one plot
        k = 26.0
        dd = dist - r_here
        hh = np.clip(0.5 + 0.5 * (dd - d_union) / k, 0, 1)
        d_union = np.where(d_union > 1e8, dd, d_union * hh + dd * (1 - hh) - k * hh * (1 - hh))
        ridge = np.maximum(ridge, prof)
    wob = fbm(X / 26.0, Y / 26.0, 3, seed=5 + mirrored) * 6 + fbm(X / 6.0, Y / 6.0, 2, seed=9) * 1.2
    d_plot = d_union - 8.0 + wob
    plateau = smoothstep(0.0, 14.0, -d_plot)
    inside = d_plot < 0
    # clods: cellular lumps + scattered bumps
    cells = 1.0 - worley(X, Y, 5.5, seed=11)
    cells2 = 1.0 - worley(X + 3.3, Y - 1.7, 2.6, seed=12)
    rng = np.random.default_rng(31 + mirrored)
    n = 520
    pts = np.stack([rng.uniform(0, c.w, n), rng.uniform(0, c.h, n)], -1)
    radii = rng.uniform(1.0, 4.2, n)
    hts = rng.uniform(0.6, 2.4, n)
    bumps = splat_bumps(X.shape, s, pts, radii, hts)
    fine = fbm(X / 1.6, Y / 1.6, 2, seed=13)
    rake = np.sin(bed_u * 0.9) * 0.35 * ridge
    h = plateau * (5.0 + 4.5 * ridge + 1.6 * np.clip(cells, 0, 1) ** 2.2 + 0.8 * np.clip(cells2, 0, 1) ** 2
                   + 0.9 * bumps + 0.35 * fine + rake)
    # drop off at the edge (the bed rises out of the grass)
    h = h * smoothstep(-1.0, 6.0, -d_plot)
    return dict(X=X, Y=Y, h=h, ridge=ridge, plateau=plateau, inside=inside, d_plot=d_plot,
                cells=cells, bumps=bumps, fine=fine, spots=spots)


def soil_albedo(f, wet):
    X, Y = f["X"], f["Y"]
    base = lin((116, 83, 58))
    dark = lin((84, 58, 40))
    light = lin((150, 114, 82))
    red = lin((128, 78, 50))
    n1 = fbm(X / 30.0, Y / 30.0, 3, seed=21) * 0.5 + 0.5
    n2 = fbm(X / 5.0, Y / 5.0, 2, seed=22) * 0.5 + 0.5
    furrow = (1 - f["ridge"]) * f["plateau"]
    alb = mix(base, red, n1 * 0.45)
    alb = mix(alb, dark, np.clip(furrow * 0.75 + (1 - f["plateau"]) * 0.3, 0, 1))
    # sun-dried crumbs on top of the clods
    top = np.clip(f["cells"] - 0.55, 0, 1) * 2.2 * f["ridge"]
    alb = mix(alb, light, np.clip(top * 0.8 + (n2 - 0.5) * 0.4, 0, 1))
    alb = alb * (0.86 + 0.28 * n2)[..., None]
    # crevices between the clods
    cav = smoothstep(0.05, 0.55, f["cells"]) * 0.7 + 0.3 * smoothstep(0.0, 1.2, f["bumps"])
    alb = alb * (0.70 + 0.30 * cav)[..., None]
    if wet:
        alb = alb * 0.26 * np.array((1.22, 0.95, 0.70), np.float32)
        alb = mix(alb, lin((34, 21, 13)), furrow * 0.5)
    return alb


def render_soil(mirrored=False, wet=False):
    W, H = SOIL_SIZE
    c = Canvas(W, H, ss=2)
    f = soil_fields(c, mirrored)
    s = c.ss
    h = f["h"]
    # wet earth: water fills the fine crevices, so the sheen is smoother and broader
    n = ground_normals(ndimage.gaussian_filter(h, 1.4 * s) if wet else h, s)
    mat = SOIL_WET if wet else SOIL_DRY
    alb = soil_albedo(f, wet)
    m = f["inside"]
    spec = None
    if wet:
        # puddles in the furrow bottoms: flat, dark and mirror-like
        pud = (f["ridge"] < 0.08) & (f["plateau"] > 0.6) & (fbm(f["X"] / 9.0, f["Y"] / 9.0, 2, seed=41) > 0.05)
        pud = ndimage.binary_opening(pud, iterations=2)
        flat = ground_normals(ndimage.gaussian_filter(h, 6 * s), s)
        n = np.where(pud[..., None], flat, n)
        alb = np.where(pud[..., None], lin((26, 17, 12)), alb)
        spec = np.where(pud, 1.4, mat.spec)
        c.env[...] = np.where(pud, 2.2, mat.env)
    c.write((slice(None), slice(None)), m, h.astype(np.float32), n.astype(np.float32), alb, mat, oid=1, spec=spec)
    if wet:
        c.env[~m] = 0
        pud_env = c.env.copy()
    rng = np.random.default_rng(57 + mirrored)
    spots = f["spots"]
    # pebbles
    for i in range(34):
        x, y = rng.uniform(20, W - 20), rng.uniform(16, H - 16)
        ii, jj = int(y * s), int(x * s)
        if not f["inside"][ii, jj] or f["plateau"][ii, jj] < 0.4:
            continue
        if min(math.hypot(x - sx, y - sy) for sx, sy in spots) < 14:
            continue
        r = rng.uniform(1.4, 3.6)
        tone = rng.uniform(0.75, 1.15)
        col = np.array(rng.choice([(150, 142, 128), (128, 120, 110), (170, 150, 120), (110, 100, 92)]), float) * tone
        pm = Mat(tuple(np.clip(col * (0.62 if wet else 1.0), 0, 255)), spec=0.7 if wet else 0.25,
                 shin=60 if wet else 22, env=0.5 if wet else 0.05)
        c.ellipsoid((x, y, h[ii, jj] + r * 0.3), (r * 1.25, r * 0.85, r), pm, rot=rng.uniform(-0.6, 0.6),
                    bump=lambda ctx: fbm(ctx["X"] * 0.9, ctx["Y"] * 0.9, 2, seed=77) * 0.25)
    # straw and dry stalks
    for i in range(22):
        x, y = rng.uniform(30, W - 30), rng.uniform(24, H - 24)
        ii, jj = int(y * s), int(x * s)
        if not f["inside"][ii, jj] or f["plateau"][ii, jj] < 0.5:
            continue
        if min(math.hypot(x - sx, y - sy) for sx, sy in spots) < 12:
            continue
        a = rng.uniform(0, math.pi)
        L = rng.uniform(5, 12)
        z0 = h[ii, jj] + 0.6
        p0 = (x - math.cos(a) * L / 2, y - math.sin(a) * L / 2 * 0.6, z0)
        p1 = (x + math.cos(a) * L / 2, y + math.sin(a) * L / 2 * 0.6, z0)
        sc = rng.uniform(0.85, 1.1)
        c.tube([p0, p1], [0.55, 0.45], Mat((int(196 * sc), int(170 * sc), int(108 * sc)), spec=0.2,
                                          shin=20).but(col=tuple(np.array((196, 170, 108)) * sc * (0.6 if wet else 1))))
    # edge grass: blades growing out of the grass around the bed
    edge = f["inside"] ^ ndimage.binary_erosion(f["inside"], iterations=2)
    ei, ej = np.nonzero(edge)
    order = rng.permutation(len(ei))[:380]
    greens = [(78, 150, 52), (96, 168, 60), (64, 132, 46), (110, 176, 70), (88, 140, 50)]
    for k in order:
        x = ej[k] / s + rng.uniform(-3, 3)
        y = ei[k] / s + rng.uniform(-1.5, 2.5)
        L = rng.uniform(5, 13) * (1.15 if y > H * 0.55 else 0.9)
        lean = rng.uniform(-0.7, 0.7)
        pts = []
        for t in np.linspace(0, 1, 4):
            pts.append((x + lean * L * t * t, y - L * t, 14 + t * 3))
        g = np.array(greens[rng.integers(len(greens))], float) * rng.uniform(0.85, 1.1)
        c.tube(pts, [1.0, 0.8, 0.5, 0.2], Mat(tuple(np.clip(g, 0, 255)), spec=0.25, shin=18, trans=0.5))
    # soft shadow of the raised bed on the grass (lower right)
    sh = ndimage.shift(f["inside"].astype(np.float32), (3 * s, 2 * s), order=1)
    sh = ndimage.gaussian_filter(sh, 3 * s)
    c.ground_shadow = np.clip(sh * 0.32, 0, 1)
    if wet:
        c.env = np.where(c.oid == 1, pud_env, c.env)
    img = c.render(outline=1.0, inner=0.0, shadows=True, shadow_len=12, outline_col=(58, 38, 24))
    return img, f


def render_hill(wet=False):
    """The small planting hill every planted spot sits on (dry / wet): a low heap
    of freshly loosened earth with a few clods. A ground height field, lit like the soil."""
    w, h = HILL_SIZE
    ax, ay = HILL_ANCHOR
    c = Canvas(w, h, ss=4)
    s = c.ss
    H, W = c.z.shape
    ys = (np.arange(H, dtype=np.float32) + 0.5) / s
    xs = (np.arange(W, dtype=np.float32) + 0.5) / s
    X, Y = np.meshgrid(xs, ys)
    dx = (X - ax) / 13.0
    dy = (Y - (ay - 1.0)) / 6.0
    d = np.sqrt(dx * dx + dy * dy) + fbm(X / 4.0, Y / 4.0, 2, seed=2) * 0.18
    mound = np.clip(1 - d * d, 0, 1) ** 1.2 * 3.2
    rng = np.random.default_rng(8)
    n = 26
    a = rng.uniform(0, 2 * math.pi, n)
    r = np.sqrt(rng.uniform(0, 1, n)) * 12
    pts = np.stack([ax + np.cos(a) * r, ay - 1.0 + np.sin(a) * r * 0.45], -1)
    clods = splat_bumps(X.shape, s, pts, rng.uniform(0.9, 2.2, n), rng.uniform(0.8, 1.8, n))
    cells = (1 - worley(X, Y, 1.9, seed=4)) ** 2
    hgt = mound + clods * 1.1 + cells * 0.7 * np.clip(mound, 0, 1) + fbm(X / 1.1, Y / 1.1, 2, seed=6) * 0.15
    alpha_d = d + 0.0
    mask = (alpha_d < 1.05) | (clods > 0.35)
    hgt = hgt * mask
    if wet:
        mat = Mat((50, 33, 23), spec=0.42, shin=42, env=0.12)
        base, top = lin((40, 25, 16)), lin((60, 40, 26))
    else:
        mat = Mat((112, 80, 56), spec=0.05, shin=10)
        base, top = lin((96, 68, 48)), lin((150, 112, 80))
    nz = fbm(X / 2.0, Y / 2.0, 3, seed=3) * 0.5 + 0.5
    alb = mix(base, top, np.clip(nz * 0.6 + np.clip(clods, 0, 1) * 0.35 + mound / 3.2 * 0.25, 0, 1))
    nrm = ground_normals(hgt, s)
    c.write((slice(None), slice(None)), mask, hgt.astype(np.float32), nrm.astype(np.float32), alb, mat, oid=2)
    edge_a = 1.0 - smoothstep(0.75, 1.05, alpha_d)
    img = c.render(outline=0.0, inner=0.0, shadow_len=6)
    # feather the rim into the soil underneath
    arr = np.asarray(img).astype(np.float32)
    fa = edge_a.reshape(h, s, w, s).mean(axis=(1, 3))
    cl = np.clip(clods, 0, 1).reshape(h, s, w, s).mean(axis=(1, 3))
    arr[..., 3] *= np.clip(np.maximum(fa, cl * 1.5), 0, 1)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def wet_patch(soil_wet, soil_alpha, centre, hill_wet, seed):
    """Crop of the wet soil around one spot, feathered, with the wet hill on top."""
    w, h = WET_SIZE
    cx, cy = centre
    x0, y0 = int(round(cx - w / 2)), int(round(cy - h / 2))
    crop = np.asarray(soil_wet.crop((x0, y0, x0 + w, y0 + h))).astype(np.float32) / 255.0
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dx = (xx + 0.5 - w / 2) / (w / 2 - 2)
    dy = (yy + 0.5 - h / 2) / (h / 2 - 2)
    d = np.sqrt(dx * dx + dy * dy) + fbm(xx / 7.0, yy / 7.0, 3, seed=seed) * 0.22
    a = 1.0 - smoothstep(0.55, 0.98, d)
    soil_a = np.asarray(soil_alpha.crop((x0, y0, x0 + w, y0 + h))).astype(np.float32) / 255.0
    crop[..., 3] = crop[..., 3] * a * soil_a
    img = Image.fromarray((crop * 255 + 0.5).astype(np.uint8), "RGBA")
    hx = int(w / 2 - HILL_ANCHOR[0])
    hy = int(h / 2 - HILL_ANCHOR[1])
    img.alpha_composite(hill_wet, dest=(hx, hy))
    return img


def build_soil():
    hill_dry = render_hill(False)
    hill_wet = render_hill(True)
    save(hill_dry, "farm/hd/hill_dry.png")
    save(hill_wet, "farm/hd/hill_wet.png")
    for mirrored in (False, True):
        suffix = "_mirrored" if mirrored else ""
        dry, f = render_soil(mirrored, False)
        wet, _ = render_soil(mirrored, True)
        save(dry, f"farm/hd/soil{suffix}.png")
        # alpha of the bare soil only (no grass) so wet patches never darken grass
        soil_only = Image.fromarray((f["inside"].reshape(SOIL_SIZE[1], 2, SOIL_SIZE[0], 2).mean(axis=(1, 3)) * 255)
                                    .astype(np.uint8), "L")
        for i, centre in enumerate(f["spots"]):
            save(wet_patch(wet, soil_only, centre, hill_wet, 60 + i), f"farm/hd/wet{suffix}_{i}.png")
        if PREVIEW:
            wet.save(os.path.join(PREVIEW_DIR, f"soil_wet{suffix}.png"))


# =============================================================================
# Farm: plants (one sprite per spot, per growth stage)
# =============================================================================

PLANT_SIZE = (80, 100)     # 2x px
PLANT_ANCHOR = (40, 90)    # the stem base = the CropSpot's origin
PLANT_VARIANTS = 3

LEAF = Mat((64, 132, 44), spec=0.28, shin=22, trans=0.55)
LEAF_YOUNG = Mat((118, 186, 62), spec=0.3, shin=22, trans=0.6)
STEM = Mat((84, 140, 52), spec=0.25, shin=20, trans=0.3)

FLOWER_COLOURS = {
    # petal, petal dark (base / veins), petal light (edges), centre, stamens
    "red": dict(petal=(206, 26, 30), dark=(120, 8, 18), light=(240, 84, 70), centre=(46, 22, 26),
                stamen=(250, 212, 84), mat=dict(spec=0.32, shin=26, trans=0.55)),
    "blue": dict(petal=(52, 96, 232), dark=(22, 36, 140), light=(120, 170, 255), centre=(30, 24, 50),
                 stamen=(246, 236, 170), mat=dict(spec=0.32, shin=26, trans=0.55)),
    "gold": dict(petal=(255, 184, 40), dark=(160, 84, 8), light=(255, 226, 120), centre=(120, 50, 8),
                 stamen=(255, 240, 170), mat=dict(spec=1.6, shin=60, metal=1.0, trans=0.0)),
}


def _frame(d3, nh):
    """Orthonormal side + normal for a sheet pointing along d3 that faces roughly nh."""
    d3 = unit(d3)
    side = np.cross(unit(nh), d3)
    if np.linalg.norm(side) < 1e-4:
        side = np.cross((0, 0, 1.0), d3)
    side = unit(side)
    nrm = unit(np.cross(d3, side))
    return d3, side, nrm


def dir3(angle, tilt=0.0):
    """Screen angle (0 = right, -pi/2 = up) + tilt toward the viewer -> 3D unit vector."""
    return np.array((math.cos(angle) * math.cos(tilt), math.sin(angle) * math.cos(tilt), math.sin(tilt)))


def leaf_tex(base, vein=0.12, rib=0.25, tip=(0, 0, 0), seed=0):
    """base: linear RGB array (Mat.col) or an sRGB tuple."""
    base = base if isinstance(base, np.ndarray) else lin(base)

    def tex(ctx):
        s, t = ctx["U"], ctx["V"] * 2 - 1
        col = np.broadcast_to(base, s.shape + (3,)).copy()
        midrib = np.exp(-(t / 0.08) ** 2)
        veins = np.clip(np.cos((s * 7.0 - np.abs(t) * 2.2) * math.pi * 2) - 0.75, 0, 1) * 4
        noise = fbm(s * 6 + seed, t * 3, 2, seed=seed) * 0.5 + 0.5
        col = col * (1 + rib * midrib[..., None] + vein * veins[..., None] * (1 - midrib)[..., None])
        col = col * (0.88 + 0.24 * noise)[..., None]
        col = col * (1 - 0.18 * (np.abs(t) ** 4))[..., None]
        if any(tip):
            col = mix(col, lin(tip), smoothstep(0.75, 1.0, s) * 0.35)
        return col
    return tex


def leaf(c, base, d3, nh, length, width, mat, oid=None, droop=0.0, fold=0.25, serr=0.0, teeth=6,
         shape="lance", tex=None, back=None, curl=0.0, seed=0):
    """A leaf (or any thin blade): s along, t across. Two sided."""
    d3, side, nrm = _frame(d3, nh)
    base = np.asarray(base, float)

    def width_at(s):
        s = np.clip(s, 0, 1)
        if shape == "lance":
            w = np.sin(math.pi * s ** 0.72) ** 0.95
        elif shape == "oval":
            w = np.sqrt(np.clip(1 - ((s - 0.5) / 0.5) ** 2, 0, 1))
        elif shape == "petal":
            w = np.sqrt(np.clip(1 - ((s - 0.58) / 0.47) ** 2, 0, 1))
            w = np.maximum(w, 0.28 * np.clip(s / 0.16, 0, 1))
        else:
            w = 1 - s
        if serr:
            w = w * (1 - serr * (0.5 + 0.5 * np.cos(s * 2 * math.pi * teeth)) ** 6 * smoothstep(0.1, 0.3, s))
        return w * width

    def fn(U, V):
        s = U
        t = V * 2 - 1
        w = width_at(s)
        a = s * length
        b = t * w
        P = (base + a[..., None] * d3 + b[..., None] * side
             + (fold * np.abs(b) + curl * (b * b) / max(width, 1e-3))[..., None] * nrm
             + (droop * length * s * s)[..., None] * np.array((0.0, 1.0, -0.35)))
        return P, w > 0.05
    c.surface(fn, mat, oid=oid, tex=tex or leaf_tex(mat.col, seed=seed),
              back_tex=back or (lambda ctx: np.broadcast_to(mat.col * 1.25 + 0.02, ctx["U"].shape + (3,))))


def stem(c, pts, r0, r1, mat=STEM, oid=None):
    pts = np.asarray(pts, float)
    radii = np.linspace(r0, r1, len(pts))

    def tex(ctx):
        v = ctx["v"]
        col = np.broadcast_to(mat.col, v.shape + (3,)).copy()
        stripe = 0.92 + 0.08 * np.cos(v * 9.0)
        return col * stripe[..., None]
    c.tube(pts, radii, mat, oid=oid, tex=tex)


def bezier(p0, p1, p2, n=8):
    p0, p1, p2 = (np.asarray(p, float) for p in (p0, p1, p2))
    t = np.linspace(0, 1, n)[:, None]
    return (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2


def petal_tex(pal, golden=False, seed=0):
    petal, dark, light = lin(pal["petal"]), lin(pal["dark"]), lin(pal["light"])

    def tex(ctx):
        s, t = ctx["U"], ctx["V"] * 2 - 1
        veins = np.cos(t * math.pi * 6.5 + fbm(s * 3, t * 2, 2, seed=seed) * 2.0) * 0.5 + 0.5
        col = mix(petal, dark, np.clip((1 - smoothstep(0.0, 0.32, s)) * 0.85 + veins[..., None][..., 0] * 0.12, 0, 1))
        col = mix(col, light, smoothstep(0.7, 1.0, s) * 0.45 + np.clip(fbm(s * 8, t * 6, 2, seed=seed + 1), 0, 1) * 0.15)
        if golden:
            col = col * (0.85 + 0.3 * veins)[..., None]
        return col
    return tex


def flower(c, centre, facing, radius, pal, rng, oid=None, golden=False, n_petals=5, open_angle=0.45):
    """A poppy-like bloom: two rings of cupped petals, a dark centre and a ring of stamens."""
    centre = np.asarray(centre, float)
    F = unit(facing)
    e1 = unit(np.cross(F, (0, 0, 1.0))) if abs(F[2]) < 0.99 else np.array((1.0, 0, 0))
    e2 = unit(np.cross(F, e1))
    m = Mat(pal["petal"], **pal["mat"])
    back = lambda ctx: np.broadcast_to(lin(pal["petal"]) * (0.8 if golden else 1.15), ctx["U"].shape + (3,))
    phase = rng.uniform(0, 2 * math.pi)
    rings = [(n_petals, radius, open_angle, 0.0), (max(3, n_petals - 1), radius * 0.68, open_angle + 0.55, 0.5)]
    for ring, (count, L, beta, off) in enumerate(rings):
        for k in range(count):
            phi = phase + (k + off) * 2 * math.pi / count + rng.uniform(-0.18, 0.18)
            radial = math.cos(phi) * e1 + math.sin(phi) * e2
            d = unit(math.cos(beta) * radial + math.sin(beta) * F)
            side = unit(np.cross(F, radial))

            def fn(U, V, d=d, side=side, L=L * rng.uniform(0.9, 1.08), ring=ring):
                s = U
                t = V * 2 - 1
                w = np.sqrt(np.clip(1 - ((s - 0.58) / 0.47) ** 2, 0, 1))
                w = np.maximum(w, 0.3 * np.clip(s / 0.16, 0, 1)) * L * 0.62
                a = s * L
                b = t * w
                ruffle = 0.35 * np.sin(t * 7.0 + phi * 3) * s ** 2 * (1.0 if ring == 0 else 0.5)
                up = 0.35 * (b * b) / L + 0.22 * a * a / L + ruffle
                P = centre + a[..., None] * d + b[..., None] * side + up[..., None] * F
                return P, w > 0.04
            c.surface(fn, m, oid=oid if oid else None, tex=petal_tex(pal, golden, seed=int(phi * 100) % 97),
                      back_tex=back)
    # centre: seed pod + stamens
    pod_c = centre + F * radius * 0.18
    cm = Mat(pal["centre"], spec=0.5 if not golden else 1.0, shin=40, metal=1.0 if golden else 0.0)
    c.ellipsoid(tuple(pod_c), (radius * 0.26, radius * 0.24, radius * 0.22), cm,
                bump=lambda ctx: np.cos(np.arctan2(ctx["v"], ctx["u"]) * 6) * 0.15 * ctx["w"])
    sm = Mat(pal["stamen"], spec=0.6 if not golden else 1.2, shin=30, metal=0.6 if golden else 0.0,
             emit=lin(pal["stamen"]) * 0.08)
    n = 14
    for k in range(n):
        a = k * 2 * math.pi / n + rng.uniform(-0.1, 0.1)
        p = pod_c + (math.cos(a) * e1 + math.sin(a) * e2) * radius * 0.36 + F * radius * 0.05
        c.sphere(tuple(p), radius * 0.085 + 0.25, sm)


def bud(c, tip_base, d, size, pal, rng, golden=False, opening=0.3):
    """A closed flower bud on its stalk: green sepals, petal colour showing at the tip."""
    d = unit(d)
    ang = math.atan2(d[1], d[0]) + math.pi / 2
    centre = np.asarray(tip_base, float) + d * size * 0.9
    petal = lin(pal["petal"])
    sepal = lin((72, 140, 50))

    def tex(ctx):
        v = ctx["v"]  # -1 at the tip (up), +1 at the base
        u = ctx["u"]
        stripes = np.cos(np.arctan2(u, ctx["w"] + 0.2) * 5.0) > (0.2 - opening)
        show = (v < -0.15 + opening * 0.6) & stripes
        col = np.where(show[..., None], petal, sepal)
        col = col * (0.85 + 0.25 * (fbm(ctx["X"] * 2, ctx["Y"] * 2, 2) * 0.5 + 0.5))[..., None]
        return col
    m = Mat(pal["petal"], **pal["mat"]) if golden else Mat(pal["petal"], spec=0.35, shin=30, trans=0.3)
    c.ellipsoid(tuple(centre), (size * 0.62, size, size * 0.62), m, rot=ang, tex=tex)
    # little sepal tips curling off the bud
    for k in range(3):
        a = ang - math.pi / 2 + (k - 1) * 0.9 + rng.uniform(-0.2, 0.2)
        dd = dir3(a + math.pi, 0.3)
        base = centre + d * size * 0.2 + np.array((math.cos(a + math.pi / 2), math.sin(a + math.pi / 2), 0)) * 0
        leaf(c, base - d * size * 0.3, unit(dd * 0.4 - d * 0.9 + np.array((0, 0, 0.3))), (0, -0.5, 0.85),
             size * 0.75, size * 0.28, Mat((80, 150, 54), spec=0.3, shin=22, trans=0.5), shape="lance", fold=0.2)


def rosette(c, base, rng, n, lmin, lmax, wmin, wmax, mat=LEAF, serr=0.35, droop=0.25):
    """Leaves fanning out from the base of the plant."""
    base = np.asarray(base, float)
    angs = np.linspace(-math.pi * 0.95, -math.pi * 0.05, n) + rng.uniform(-0.18, 0.18, n)
    rng.shuffle(angs)
    for i, a in enumerate(angs):
        tilt = rng.uniform(0.1, 0.65)
        L = rng.uniform(lmin, lmax) * (1.0 - 0.25 * abs(math.sin(a + math.pi / 2)) ** 0.0)
        W = rng.uniform(wmin, wmax)
        nh = (rng.uniform(-0.2, 0.2), -0.75, 0.65)
        col = np.asarray(mat.col) * rng.uniform(0.85, 1.12)
        leaf(c, base + np.array((0, 0, rng.uniform(-1, 3))), dir3(a, tilt), nh, L, W, mat.but(col=col),
             droop=droop * rng.uniform(0.6, 1.3), serr=serr, teeth=rng.integers(5, 8), seed=int(rng.integers(100)))


def plant_canvas():
    w, h = PLANT_SIZE
    return Canvas(w, h, ss=4)


def render_plant(stage, colour, variant):
    """stage 1..5 = SEEDED, SPROUT, GROWING, BUDDING, BLOOMING. colour red/blue/gold."""
    rng = np.random.default_rng(1000 * stage + 17 * variant + {"red": 0, "blue": 500, "gold": 900}[colour])
    golden = colour == "gold"
    pal = FLOWER_COLOURS[colour]
    c = plant_canvas()
    ax, ay = PLANT_ANCHOR
    base = np.array((ax, ay - 2.0, 4.0))
    if stage == 1:
        # a poked hole with seeds lying around it
        c.ellipsoid((ax, ay - 2.6, 0.0), (4.2, 2.0, 0.3), Mat((26, 17, 12), spec=0.0))
        c.ellipsoid((ax, ay - 1.8, 0.2), (3.2, 1.1, 0.3), Mat((60, 40, 28), spec=0.0))
        seed_m = Mat((226, 196, 132), spec=0.45, shin=34)
        spots = [(-7.5, -3.5, 0.4), (6.5, -1.6, -0.5), (-1.5, 2.2, 0.9)]
        for k, (dx, dy, rot) in enumerate(spots[: 2 + variant % 2]):
            c.ellipsoid((ax + dx + rng.uniform(-1, 1), ay + dy, 2.0), (2.9, 1.9, 1.7), seed_m, rot=rot,
                        tex=lambda ctx: mix(seed_m.col, lin((150, 112, 66)), np.clip(ctx["u"] * 0.5 + 0.3, 0, 1)))
        for k in range(4):
            a = rng.uniform(0, 2 * math.pi)
            c.ellipsoid((ax + math.cos(a) * 9, ay - 2 + math.sin(a) * 3.5, 1.0), (1.4, 1.0, 1.0),
                        Mat((88, 62, 44), spec=0.05))
        c.shadow_blob(ax, ay - 1, 9, 3, alpha=0.15)
        return c.render(outline=1.2, inner=0.0, shadow_len=4, outline_col=(40, 26, 16))
    if stage == 2:
        top = base + np.array((rng.uniform(-2, 2), -13 - variant * 1.5, 2))
        pts = bezier(base, base + np.array((rng.uniform(-3, 3), -8, 1)), top, 6)
        stem(c, pts, 1.3, 1.0, Mat((140, 190, 80), spec=0.3, shin=20, trans=0.4))
        for side in (-1, 1):
            a = -math.pi / 2 + side * rng.uniform(0.95, 1.25)
            leaf(c, top, dir3(a, 0.35), (0, -0.7, 0.7), rng.uniform(8.5, 10.5), 4.4, LEAF_YOUNG, shape="oval",
                 fold=0.15, droop=0.05, seed=side + 3)
        # first true leaves peeking out
        leaf(c, top + np.array((0, 0, 1)), dir3(-math.pi / 2 + 0.25, 0.5), (0, -0.4, 0.9), 4.5, 1.8,
             LEAF.but(col=(96, 164, 56)), shape="lance", fold=0.3)
        if variant == 1:  # seed husk still stuck on a leaf tip
            c.ellipsoid(tuple(top + np.array((7.5, -3.0, 3.0))), (1.8, 1.2, 1.0), Mat((200, 170, 110), spec=0.3),
                        rot=0.6)
        c.shadow_blob(ax + 2, ay - 1, 10, 3.5, alpha=0.25)
        return c.render(outline=1.6, inner=0.6, inner_alpha=0.35, shadow_len=10)
    if stage == 3:
        rosette(c, base, rng, 6 + variant % 2, 14, 19, 4.4, 5.6, serr=0.3, droop=0.3)
        top = base + np.array((rng.uniform(-2, 2), -27 - variant * 2, 3))
        stem(c, bezier(base, base + np.array((rng.uniform(-4, 4), -12, 2)), top), 1.4, 1.0)
        for k, h in enumerate((0.5, 0.8, 1.0)):
            p = base + (top - base) * h
            sgn = -1 if k % 2 == 0 else 1
            leaf(c, p, dir3(-math.pi / 2 + sgn * rng.uniform(0.6, 1.0), 0.4), (0, -0.7, 0.7),
                 rng.uniform(8, 11) * (1.1 - h * 0.3), 3.4, LEAF.but(col=(80, 150, 50)), serr=0.3, droop=0.2,
                 seed=k)
        c.shadow_blob(ax + 2, ay - 1, 15, 5, alpha=0.3)
        return c.render(outline=1.6, inner=0.7, inner_alpha=0.35, shadow_len=14)
    # stage 4 and 5: several stems with buds or flowers
    rosette(c, base, rng, 6, 14, 20, 4.4, 6.0, serr=0.35, droop=0.35)
    n_heads = 3 if (stage == 5 or variant != 1) else 2
    xs = [-16, 0, 16] if n_heads == 3 else [-10, 10]
    heights = rng.permutation([40, 58, 47][:n_heads]) if stage == 5 else rng.permutation([34, 44, 38][:n_heads])
    order = np.argsort([-h for h in heights])  # tall ones (behind) first
    for k in order:
        hx = xs[k] + rng.uniform(-2.5, 2.5)
        hh = heights[k] + rng.uniform(-3, 3)
        zback = -4.0 if hh > 50 else 0.0
        top = base + np.array((hx, -hh, 6 + zback + k))
        mid = base + np.array((hx * 0.35 + rng.uniform(-3, 3), -hh * 0.55, 4))
        pts = bezier(base + np.array((hx * 0.1, 0, 0)), mid, top, 8)
        stem(c, pts, 1.45, 1.05)
        # a leaf or two along the stem
        for j, h in enumerate((0.35, 0.6)[: 1 + (k % 2)]):
            i = int(h * (len(pts) - 1))
            sgn = 1 if (hx > 0) ^ (j % 2 == 1) else -1
            leaf(c, pts[i], dir3(-math.pi / 2 + sgn * rng.uniform(0.7, 1.1), 0.35), (0, -0.7, 0.7),
                 rng.uniform(8, 11), 3.2, LEAF.but(col=(76, 146, 50)), serr=0.3, droop=0.25, seed=j + k)
        d = unit(top - pts[-3])
        if stage == 4:
            bud(c, top, d, 5.2 + rng.uniform(-0.4, 0.6), pal, rng, golden=golden, opening=0.15 + 0.15 * k)
        else:
            lean = hx / 26.0
            facing = (lean + rng.uniform(-0.15, 0.15), -0.66 + rng.uniform(-0.12, 0.12), 0.75)
            # sepal cup under the bloom
            c.ellipsoid(tuple(top - unit(facing) * 1.5), (2.6, 2.0, 2.0), Mat((70, 130, 46), spec=0.2))
            flower(c, top, facing, 12.0 + rng.uniform(-0.8, 0.8), pal, rng, golden=golden)
    if stage == 5 and variant == 2:
        # a late bud next to the flowers
        p = base + np.array((22, -26, 8))
        stem(c, bezier(base + np.array((3, 0, 0)), base + np.array((14, -14, 6)), p, 6), 1.2, 0.9)
        bud(c, p, unit((0.5, -1, 0.2)), 4.2, pal, rng, golden=golden, opening=0.25)
    c.shadow_blob(ax + 3, ay - 1, 19, 6, alpha=0.32)
    img = c.render(outline=1.7, inner=0.7, inner_alpha=0.35, shadow_len=20)
    if golden:
        img = add_glints(img, rng, 4)
    return img


def add_glints(img, rng, count):
    """Bake a few bright 4-point star glints on the brightest gold pixels."""
    arr = np.asarray(img).astype(np.float32) / 255.0
    lum = arr[..., :3].mean(-1) * (arr[..., 3] > 0.9)
    flat = np.argsort(lum.ravel())[::-1]
    chosen = []
    for idx in flat[:4000]:
        y, x = divmod(int(idx), lum.shape[1])
        if all(abs(x - a) + abs(y - b) > 14 for a, b in chosen):
            chosen.append((x, y))
        if len(chosen) >= count:
            break
    H, W = lum.shape
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    glow = np.zeros((H, W), np.float32)
    for k, (x, y) in enumerate(chosen):
        L = 5.0 + 2.5 * (k == 0)
        dx, dy = np.abs(xx - x), np.abs(yy - y)
        star = np.exp(-dy * dy / 0.35) * np.clip(1 - dx / L, 0, 1) + np.exp(-dx * dx / 0.35) * np.clip(1 - dy / L, 0, 1)
        star += np.exp(-(dx * dx + dy * dy) / 2.0) * 0.8
        glow = np.maximum(glow, star)
    glow = np.clip(glow, 0, 1)
    arr[..., :3] = arr[..., :3] + (1 - arr[..., :3]) * glow[..., None] * np.array((1.0, 0.97, 0.85))
    arr[..., 3] = np.maximum(arr[..., 3], glow * 0.9)
    return Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def build_plants():
    for colour in ("red", "blue"):
        for stage in range(1, 6):
            for v in range(PLANT_VARIANTS):
                save(render_plant(stage, colour, v), f"farm/hd/plant_{colour}_{stage}_{v}.png")
    for v in range(PLANT_VARIANTS):
        save(render_plant(5, "gold", v), f"farm/hd/plant_gold_5_{v}.png")


# =============================================================================
# Items: weapons and tools (pointing RIGHT, grip at the left, like before)
# =============================================================================

class Xf:
    """Affine placement of a model: local (x, y) -> canvas, rotated + scaled."""

    def __init__(self, ox=0.0, oy=0.0, ang=0.0, sc=1.0, oz=0.0):
        self.ox, self.oy, self.ang, self.sc, self.oz = ox, oy, ang, sc, oz
        self.c, self.s = math.cos(ang), math.sin(ang)

    def p(self, x, y, z=0.0):
        return (self.ox + (x * self.c - y * self.s) * self.sc, self.oy + (x * self.s + y * self.c) * self.sc, z * self.sc + self.oz)

    def pts(self, pts):
        return [self.p(*q) for q in pts]

    def poly(self, pts):
        return [self.p(x, y)[:2] for x, y in pts]

    def inv(self, X, Y):
        dx, dy = (X - self.ox) / self.sc, (Y - self.oy) / self.sc
        return dx * self.c + dy * self.s, -dx * self.s + dy * self.c

    def r(self, v):
        return v * self.sc


STEEL = Mat((200, 206, 216), spec=1.3, shin=90, metal=1.0)
DARK_STEEL = Mat((118, 120, 128), spec=0.9, shin=40, metal=1.0)
BRASS = Mat((222, 168, 72), spec=1.3, shin=60, metal=1.0)
LEATHER = Mat((104, 60, 36), spec=0.35, shin=26)
WOOD_LIGHT = Mat((182, 134, 82), spec=0.3, shin=24)
WOOD_DARK = Mat((120, 78, 44), spec=0.3, shin=24)


def wood_grain(mat, scale=1.0, seed=0, knots=False, along="u"):
    """Tube texture: grain streaks along the tube."""
    base = mat.col

    def tex(ctx):
        u, v = ctx["u"] * scale, ctx["v"]
        warp = fbm(u * 0.06 + seed, v * 1.3, 3, seed=seed) * 1.6
        g = np.sin((v * 2.4 + warp) * math.pi * 3.0) * 0.5 + 0.5
        fine = fbm(u * 0.9, v * 9.0, 2, seed=seed + 3) * 0.5 + 0.5
        col = base * (0.78 + 0.30 * g[..., None] ** 2 + 0.12 * fine[..., None])
        return col
    return tex


def plank_grain(base, seed=0, along_x=True, scale=1.0, ring=3.0):
    """Flat wood texture (slabs, planks): local coordinates from ctx X, Y."""
    base = base if isinstance(base, np.ndarray) else lin(base)

    def tex(ctx):
        X, Y = ctx["X"] * scale, ctx["Y"] * scale
        a, b = (X, Y) if along_x else (Y, X)
        warp = fbm(a * 0.012 + seed, b * 0.08, 4, seed=seed) * 2.2
        g = np.sin((b * 0.22 + warp) * math.pi * ring / 3.0) * 0.5 + 0.5
        fine = fbm(a * 0.25, b * 2.2, 2, seed=seed + 5) * 0.5 + 0.5
        return base * (0.76 + 0.30 * g[..., None] ** 1.5 + 0.14 * fine[..., None])
    return tex


def leather_wrap(mat, turns=0.45):
    def tex(ctx):
        u, v = ctx["u"], ctx["v"]
        band = np.sin((u * turns + v * 1.2) * math.pi * 2.0)
        seam = smoothstep(0.75, 0.95, np.abs(band))
        col = mat.col * (0.95 + 0.15 * (fbm(u * 0.8, v * 4, 2) * 0.5 + 0.5))[..., None]
        return col * (1 - 0.45 * seam)[..., None]
    return tex


def brushed(mat, seed=0, along=0.0):
    """Brushed steel: fine streaks along the blade + a little grime."""
    def tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        a = X * math.cos(along) + Y * math.sin(along)
        b = -X * math.sin(along) + Y * math.cos(along)
        streak = fbm(a * 0.05, b * 3.0, 2, seed=seed) * 0.5 + 0.5
        grime = smoothstep(0.35, 0.8, fbm(X * 0.15, Y * 0.15, 3, seed=seed + 4) * 0.5 + 0.5)
        col = mat.col * (0.88 + 0.2 * streak)[..., None]
        return col * (1 - 0.18 * grime)[..., None]
    return tex


def model_sword(c, xf):
    """Sword along +x: pommel at x 6, grip 9..27, guard 27..35, blade 35..116."""
    # blade: diamond cross-section (chamfer to the centre line), fuller groove
    blade = [(33, 14.2), (100, 15.2), (117, 20), (100, 24.8), (33, 25.8)]
    fuller = lambda X, Y: -0.9 * np.exp(-((xf.inv(X, Y)[1] - 20) / 1.1) ** 2) * smoothstep(38, 44, xf.inv(X, Y)[0]) * smoothstep(84, 76, xf.inv(X, Y)[0])
    c.slab(xf.poly(blade), xf.r(3.0), xf.r(3.2), STEEL, bevel=xf.r(5.6), profile="chamfer",
           zfn=lambda X, Y: fuller(X, Y) * xf.sc, tex=brushed(STEEL, 3, xf.ang))
    # crossguard with knobs
    c.tube(xf.pts([(31, 6, 5), (31, 34, 5)]), xf.r(2.6), BRASS)
    for y in (5.5, 34.5):
        c.sphere(xf.p(31, y, 5.4), xf.r(3.4), BRASS)
    c.ellipsoid(xf.p(33, 20, 6.5), (xf.r(3.2), xf.r(5.0), xf.r(3.0)), BRASS, rot=xf.ang)
    # grip: leather wrap
    c.tube(xf.pts([(9, 20, 4), (28, 20, 4)]), xf.r(3.4), LEATHER, tex=leather_wrap(LEATHER, 0.28))
    # pommel
    c.sphere(xf.p(6.5, 20, 4.5), xf.r(4.6), BRASS)
    c.sphere(xf.p(4.3, 20, 6.5), xf.r(1.6), STEEL)


def model_bow(c, xf):
    """Recurve bow, string on the left (x ~10), grip at x ~45."""
    t = np.linspace(-1, 1, 23)
    pts = []
    for tt in t:
        y = 60 + tt * 54
        x = 46 - 32 * tt * tt + 6 * max(0, abs(tt) - 0.82) / 0.18 * -1.0 * 0
        # recurve: tips flick back to the right
        x += 7 * smoothstep(0.82, 1.0, abs(tt))
        pts.append((x, y, 4 - 2 * tt * tt))
    radii = [3.6 - 2.0 * abs(tt) ** 1.2 for tt in t]
    c.tube(xf.pts(pts), [xf.r(r) for r in radii], WOOD_DARK, tex=wood_grain(WOOD_DARK.but(col=(132, 84, 44)), 1.0, 7))
    # leather grip + arrow rest
    c.tube(xf.pts([(46.5, 50, 6), (46.5, 70, 6)]), xf.r(4.3), LEATHER, tex=leather_wrap(LEATHER, 0.5))
    c.ellipsoid(xf.p(44, 49, 9), (xf.r(2.2), xf.r(1.4), xf.r(1.2)), BRASS, rot=xf.ang)
    # string from tip to tip
    tip_a, tip_b = pts[1], pts[-2]
    c.tube(xf.pts([(tip_a[0] - 1, tip_a[1], 2), (11, 60, 2), (tip_b[0] - 1, tip_b[1], 2)]), xf.r(0.75),
           Mat((236, 226, 200), spec=0.4, shin=20))
    for q in (pts[0], pts[-1]):
        c.sphere(xf.p(q[0], q[1], q[2] + 1), xf.r(1.8), BRASS)


def model_arrow(c, xf):
    c.tube(xf.pts([(8, 12, 3), (84, 12, 3)]), xf.r(1.5), WOOD_LIGHT, tex=wood_grain(WOOD_LIGHT, 1.0, 2))
    head = [(80, 7.5), (92, 9.5), (99, 12), (92, 14.5), (80, 16.5), (83, 12)]
    c.slab(xf.poly(head), xf.r(3.0), xf.r(2.2), STEEL, bevel=xf.r(3.2), profile="chamfer", tex=brushed(STEEL, 5))
    c.tube(xf.pts([(78, 12, 3.4), (82, 12, 3.4)]), xf.r(2.0), LEATHER)
    feather = Mat((214, 40, 38), spec=0.25, shin=18, trans=0.5)
    for sgn, z in ((-1, 4.0), (1, 4.0)):
        vane = [(6, 12), (10, 12 + sgn * 6.5), (24, 12 + sgn * 6.0), (28, 12 + sgn * 1.6), (28, 12)]
        c.slab(xf.poly(vane), xf.r(z - 1.0), xf.r(1.0), feather, bevel=xf.r(1.5),
               tex=lambda ctx: feather.col * (0.85 + 0.25 * (np.sin(xf.inv(ctx["X"], ctx["Y"])[0] * 2.4) * 0.5 + 0.5))[..., None])
    c.tube(xf.pts([(3.5, 12, 3), (8, 12, 3)]), xf.r(1.9), Mat((236, 226, 200), spec=0.4))


def model_fist(c, xf):
    """A clenched fist (back of the hand toward the viewer) with a red wrist wrap."""
    skin = Mat((238, 214, 172), spec=0.25, shin=20, trans=0.25)

    def skin_tex(ctx):
        n = fbm(ctx["X"] * 0.12, ctx["Y"] * 0.12, 3, seed=8) * 0.5 + 0.5
        return skin.col * (0.92 + 0.12 * n)[..., None]
    # wrist with wrap
    c.tube(xf.pts([(36, 104, 0), (42, 82, 4)]), [xf.r(15), xf.r(16)], Mat((204, 36, 34), spec=0.3, shin=20),
           tex=lambda ctx: lin((204, 36, 34)) * (0.8 + 0.2 * (np.sin(ctx["u"] * 0.9 + ctx["v"] * 1.5) > 0))[..., None])
    # back of the hand
    c.ellipsoid(xf.p(58, 62, 10), (xf.r(27), xf.r(22), xf.r(14)), skin, rot=xf.ang - 0.2, tex=skin_tex)
    # four curled fingers (rolls) across the front
    for k in range(4):
        x = 40 + k * 14
        c.ellipsoid(xf.p(x, 46 - k * 2.2, 22), (xf.r(8.0), xf.r(11.0), xf.r(9)), skin, rot=xf.ang - 0.25, tex=skin_tex)
        c.ellipsoid(xf.p(x + 1, 36 - k * 2.2, 26), (xf.r(5.2), xf.r(3.4), xf.r(2.4)), skin.but(col=(250, 232, 200)),
                    rot=xf.ang - 0.25)
    # thumb across the front fingers
    c.tube(xf.pts([(28, 74, 18), (44, 64, 30), (68, 60, 31)]), [xf.r(9), xf.r(8.5), xf.r(7)], skin, tex=skin_tex)
    c.ellipsoid(xf.p(70, 59, 34), (xf.r(6), xf.r(4.4), xf.r(2)), Mat((246, 226, 210), spec=0.6, shin=50), rot=xf.ang)


def model_watering_can(c, xf):
    """Painted metal can: back handle at the left (grip x ~6), spout up to the right."""
    paint = Mat((58, 150, 156), spec=0.7, shin=50, env=0.6)
    zinc = Mat((180, 186, 192), spec=1.0, shin=60, metal=1.0)

    def body_tex(ctx):
        X, Y = xf.inv(ctx["X"], ctx["Y"])
        chip = fbm(X * 0.35, Y * 0.35, 3, seed=12) > 0.42
        rim = (np.abs(Y - 24) < 1.2) | (np.abs(Y - 58) < 1.2)
        col = np.where((chip | rim)[..., None], zinc.col * 0.9, paint.col)
        n = fbm(X * 0.1, Y * 0.1, 2, seed=13) * 0.5 + 0.5
        return col * (0.92 + 0.12 * n)[..., None]
    cyl = lambda X, Y: 9.0 * np.sqrt(np.clip(1 - ((xf.inv(X, Y)[0] - 35) / 23.5) ** 2, 0, 1)) * xf.sc
    body = [(12, 24), (14, 22), (56, 22), (58, 24), (58, 58), (56, 60), (14, 60), (12, 58)]
    c.slab(xf.poly(body), xf.r(6), xf.r(1.5), paint, bevel=xf.r(1.5), zfn=cyl, tex=body_tex)
    # rims
    for y in (23, 59):
        c.tube(xf.pts([(12, y, 6), (58, y, 6)]), xf.r(1.4), zinc)
    # top lid + handle across the top
    c.ellipsoid(xf.p(35, 22, 12), (xf.r(22), xf.r(3), xf.r(4)), paint.but(col=(46, 128, 134)), rot=xf.ang)
    c.tube(xf.pts([(16, 22, 13), (24, 8, 13), (40, 6, 13), (50, 18, 13)]), xf.r(2.0), zinc)
    # back handle (what you hold)
    c.tube(xf.pts([(13, 28, 10), (5, 30, 10), (4, 42, 10), (6, 52, 10), (13, 54, 10)]), xf.r(2.4), zinc)
    # spout + brass rose
    c.tube(xf.pts([(55, 50, 12), (68, 34, 12), (82, 15, 12)]), [xf.r(3.4), xf.r(2.6), xf.r(2.2)], paint,
           tex=body_tex)
    c.ellipsoid(xf.p(84.5, 12.5, 13), (xf.r(4.6), xf.r(4.6), xf.r(2.4)), BRASS, rot=xf.ang)
    for k in range(6):
        a = k * math.pi / 3
        q = xf.p(85.8 + math.cos(a) * 1.8, 11.8 + math.sin(a) * 2.2, 15.5)
        c.sphere(q, xf.r(0.55), Mat((40, 30, 20), spec=0.0))


def model_axe(c, xf):
    c.tube(xf.pts([(4, 27, 4), (40, 25.5, 4), (84, 23, 4)]), [xf.r(2.6), xf.r(2.4), xf.r(3.0)], WOOD_LIGHT,
           tex=wood_grain(WOOD_LIGHT, 1.2, 4))
    c.sphere(xf.p(4, 27, 4), xf.r(3.2), WOOD_DARK)
    head = [(64, 13), (72, 9), (80, 10), (92, 3), (97, 14), (97, 32), (92, 45), (80, 36), (72, 36), (64, 33)]
    c.slab(xf.poly(head), xf.r(4.0), xf.r(3.0), DARK_STEEL, bevel=xf.r(4.0), tex=brushed(DARK_STEEL, 9, 1.57))
    # polished cutting edge
    edge = [(88, 6), (93, 3.5), (97.5, 14), (97.5, 32), (93, 45), (88, 40), (91, 30), (91, 16)]
    c.slab(xf.poly(edge), xf.r(6.6), xf.r(1.0), STEEL, bevel=xf.r(2.0), profile="chamfer")
    # wedge + eye
    c.ellipsoid(xf.p(70, 23, 8), (xf.r(4.2), xf.r(6.5), xf.r(1.5)), WOOD_DARK, rot=xf.ang)
    c.sphere(xf.p(70, 17, 9), xf.r(1.0), STEEL)


def model_spear(c, xf):
    c.tube(xf.pts([(4, 12, 3), (106, 12, 3)]), xf.r(2.3), WOOD_LIGHT, tex=wood_grain(WOOD_LIGHT.but(col=(170, 124, 76)), 1.3, 6))
    c.sphere(xf.p(4, 12, 3), xf.r(2.8), BRASS)
    c.tube(xf.pts([(94, 12, 3.5), (106, 12, 3.5)]), xf.r(3.0), LEATHER, tex=leather_wrap(LEATHER, 0.5))
    head = [(104, 12), (110, 5.5), (124, 4.5), (138, 12), (124, 19.5), (110, 18.5)]
    c.slab(xf.poly(head), xf.r(3.2), xf.r(3.0), STEEL, bevel=xf.r(6.0), profile="chamfer", tex=brushed(STEEL, 2))
    c.tube(xf.pts([(103, 12, 4.5), (110, 12, 4.5)]), [xf.r(2.8), xf.r(2.2)], DARK_STEEL)


def model_club(c, xf):
    pts = [(4, 18, 4), (28, 17.8, 5), (52, 17, 7), (70, 16.5, 8), (77, 16.8, 8)]
    radii = [3.2, 4.3, 7.4, 10.5, 8.8]
    bark = Mat((116, 78, 46), spec=0.15, shin=12)

    def bark_tex(ctx):
        u, v = ctx["u"], ctx["v"]
        ridges = np.sin((v * 5.0 + fbm(u * 0.12, v, 3, seed=3) * 2.5) * math.pi) * 0.5 + 0.5
        col = bark.col * (0.65 + 0.5 * ridges[..., None] ** 2)
        return col * (0.9 + 0.2 * (fbm(u * 0.5, v * 4, 2) * 0.5 + 0.5))[..., None]
    c.tube(xf.pts(pts), [xf.r(r) for r in radii], bark, tex=bark_tex)
    # knots and iron studs on the fat end
    for (x, y, r) in ((40, 12.5, 2.4), (57, 23, 2.8), (64, 9, 2.2)):
        c.ellipsoid(xf.p(x, y, 9 + r * 0.3), (xf.r(r * 1.2), xf.r(r), xf.r(r * 0.8)), WOOD_DARK, rot=xf.ang)
    for (x, y) in ((62, 15), (70, 22.5), (73, 10), (67, 6.5), (79, 16.5), (64, 26)):
        c.sphere(xf.p(x, y, 16.0), xf.r(1.8), DARK_STEEL)
    c.tube(xf.pts([(8, 18, 6), (20, 17.8, 6)]), xf.r(3.8), LEATHER, tex=leather_wrap(LEATHER, 0.5))


# held sprites: (model, canvas size, outline). Sizes and grip points match the old art.
HELD = {
    "weapons/hd/sword.png": (model_sword, (120, 40)),
    "weapons/hd/bow.png": (model_bow, (60, 120)),
    "weapons/hd/arrow.png": (model_arrow, (100, 24)),
    "tools/hd/watering_can.png": (model_watering_can, (90, 64)),
    "tools/hd/axe.png": (model_axe, (100, 48)),
    "tools/hd/spear.png": (model_spear, (140, 24)),
    "tools/hd/club.png": (model_club, (90, 36)),
}


def render_item(model, size, xf=None, outline=2.0, ss=4):
    w, h = size
    c = Canvas(w, h, ss=ss)
    model(c, xf or Xf())
    return c.render(outline=outline, inner=1.0, inner_alpha=0.55, shadow_len=12)


def render_icon(model, local_box, angle, size=128, pad=12, outline=3.0):
    """Fit a model diagonally into a square icon."""
    x0, y0, x1, y1 = local_box
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    ca, sa = abs(math.cos(angle)), abs(math.sin(angle))
    w, h = x1 - x0, y1 - y0
    bw, bh = w * ca + h * sa, w * sa + h * ca
    sc = (size - 2 * pad) / max(bw, bh)
    xf = Xf(0, 0, angle, sc)
    ox, oy = xf.p(cx, cy)[:2]
    xf = Xf(size / 2 - ox, size / 2 - oy, angle, sc)
    c = Canvas(size, size, ss=3)
    model(c, xf)
    c.shadow_blob(size / 2 + 6, size - pad * 0.9, size * 0.34, 5, alpha=0.25)
    return c.render(outline=outline, inner=1.4, inner_alpha=0.5, shadow_len=18)


def build_items():
    for rel, (model, size) in HELD.items():
        save(render_item(model, size), rel)
    save(render_icon(model_sword, (0, 2, 120, 38), -math.pi / 4), "weapons/hd/sword_icon.png")
    save(render_icon(model_bow, (2, 4, 58, 116), -math.pi / 4), "weapons/hd/bow_icon.png")
    save(render_icon(model_fist, (8, 18, 98, 118), 0.0, pad=8), "weapons/hd/fists_icon.png")


# =============================================================================
# Furniture (3/4 view: top faces tilt up like the ground, front faces look at you)
# =============================================================================

TOP_SLOPE = math.cos(GROUND_TILT) / math.sin(GROUND_TILT)  # depth gained per px down a top face


def face_top(c, poly, y_front, z_front, mat, bevel=2.0, tex=None, zfn=None, oid=None, height=1.5):
    """A horizontal surface (table top, mattress top): z grows toward its front edge."""
    ramp = lambda X, Y: (Y - y_front) * TOP_SLOPE + (zfn(X, Y) if zfn else 0)
    c.slab(poly, z_front, height, mat, bevel=bevel, tex=tex, zfn=ramp, oid=oid)


def face_front(c, poly, z, mat, bevel=2.0, tex=None, zfn=None, oid=None, height=2.0, profile="round", dome=0.0):
    c.slab(poly, z, height, mat, bevel=bevel, tex=tex, zfn=zfn, oid=oid, profile=profile, dome=dome)


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def box(c, x0, x1, y_back, y_front, y_bottom, z, mat, top_tex=None, front_tex=None, bevel=2.5, top_mat=None):
    face_front(c, rect(x0, y_front, x1, y_bottom), z, mat, bevel=bevel, tex=front_tex)
    face_top(c, rect(x0, y_back, x1, y_front + bevel * 0.5), y_front, z + 0.5, top_mat or mat, bevel=bevel, tex=top_tex)


def turned_leg(c, x, y0, y1, z, r, mat, tex=None):
    """A lathe-turned wooden leg (rings and bulges)."""
    n = 14
    ys = np.linspace(y0, y1, n)
    t = np.linspace(0, 1, n)
    radii = r * (0.75 + 0.3 * np.exp(-((t - 0.22) / 0.09) ** 2) + 0.25 * np.exp(-((t - 0.6) / 0.18) ** 2)
                 - 0.2 * t)
    c.tube([(x, y, z) for y in ys], radii, mat, tex=tex)


def quilt_tex(colours, cell=26.0, seed=0, stitch=(250, 240, 220), pattern="patch"):
    cols = [lin(cc) for cc in colours]
    stitch = lin(stitch)

    def tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        ci = np.floor(X / cell).astype(int)
        cj = np.floor(Y / cell).astype(int)
        h = (ci * 7 + cj * 13 + seed) % len(cols)
        col = np.zeros(X.shape + (3,), np.float32)
        for k, cc in enumerate(cols):
            col[h == k] = cc
        fx = X / cell - ci
        fy = Y / cell - cj
        if pattern == "patch":
            # small motif in every other patch: a dot (mushroom spot)
            dot = ((fx - 0.5) ** 2 + (fy - 0.5) ** 2 < 0.05) & ((ci + cj) % 2 == 0)
            col[dot] = col[dot] * 0.3 + lin((250, 240, 225)) * 0.7
        elif pattern == "stars":
            a = np.arctan2(fy - 0.5, fx - 0.5)
            r = np.hypot(fx - 0.5, fy - 0.5)
            star = (r < 0.13 + 0.07 * np.cos(a * 5)) & ((ci + cj) % 2 == 0)
            col[star] = lin((240, 210, 90))
        seam = (np.minimum(fx, 1 - fx) < 0.05) | (np.minimum(fy, 1 - fy) < 0.05)
        dash = (np.sin((X + Y) * 1.3) > 0)
        col = np.where((seam & dash)[..., None], col * 0.4 + stitch * 0.6, col)
        col = col * (0.9 + 0.15 * (fbm(X * 0.2, Y * 0.2, 2, seed=seed) * 0.5 + 0.5))[..., None]
        return col
    return tex


def quilt_puff(cell=26.0, amp=1.6):
    return lambda X, Y: amp * (np.sin(math.pi * (X / cell % 1.0)) * np.sin(math.pi * (Y / cell % 1.0))) ** 0.6


def fabric(colour, seed=0, weave=0.06):
    base = lin(colour)

    def tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        w = (np.sin(X * 2.2) * np.sin(Y * 2.2)) * weave
        n = fbm(X * 0.08, Y * 0.08, 3, seed=seed) * 0.5 + 0.5
        return base * (0.9 + 0.16 * n + w)[..., None]
    return tex


def render_bed(team):
    w, h = 420, 250
    c = Canvas(w, h, ss=3)
    blue = team == "blue"
    wood = Mat((120, 74, 40) if not blue else (70, 52, 44), spec=0.45, shin=40, env=0.6)
    wood_tex = plank_grain(wood.col, seed=3 if not blue else 8)
    vgrain = plank_grain(wood.col, seed=4, along_x=False)
    # legs + frame rail
    for x in (36, 384):
        turned_leg(c, x, 186, 246, 18, 8.5, wood, tex=wood_grain(wood, 1, 2))
    face_front(c, rect(22, 162, 400, 206), 20, wood, bevel=3.5, tex=wood_tex)
    face_front(c, rect(30, 170, 392, 198), 22.5, wood.but(col=np.asarray(wood.col) * 0.85), bevel=2.5, height=1.2,
               tex=wood_tex)
    # mattress
    ticking = Mat((236, 228, 210), spec=0.15, shin=12, trans=0.2)
    face_front(c, rect(56, 144, 392, 176), 23, ticking, bevel=7, height=5, tex=lambda ctx: lin((236, 228, 210)) * (
        0.92 + 0.08 * (np.sin(ctx["X"] * 0.8) > 0.6))[..., None])
    face_top(c, rect(60, 100, 390, 150), 150, 25, ticking, bevel=8, height=4, tex=fabric((238, 230, 214), 2))
    # pillow(s)
    pill_tex = fabric((246, 242, 232) if not blue else (214, 222, 240), 5)
    wrinkles = lambda ctx: (fbm(ctx["X"] * 0.05, ctx["Y"] * 0.09, 2, seed=6) * 1.4
                            + 0.8 * np.exp(-((ctx["u"] + 0.1) ** 2) / 0.02) * (1 - np.abs(ctx["v"]))) * ctx["w"]
    c.ellipsoid((112, 112, 34), (52, 25, 16), ticking.but(col=(246, 242, 232)), rot=-0.06, tex=pill_tex, bump=wrinkles)
    deco = (200, 40, 40) if not blue else (40, 70, 170)
    c.ellipsoid((156, 124, 44), (26, 20, 12), Mat(deco, spec=0.3, shin=20, trans=0.2), rot=0.25,
                tex=fabric(deco, 7, 0.1), bump=wrinkles)
    # quilt: top + front drape with a wavy hem
    if not blue:
        q_cols = [(196, 34, 36), (236, 222, 196), (150, 24, 30), (222, 120, 60), (196, 34, 36)]
        qtex = quilt_tex(q_cols, 26, 1, pattern="patch")
    else:
        q_cols = [(40, 74, 190), (26, 40, 110), (90, 120, 210), (40, 74, 190)]
        qtex = quilt_tex(q_cols, 26, 2, stitch=(200, 210, 240), pattern="stars")
    quilt = Mat(q_cols[0], spec=0.18, shin=14, trans=0.15)
    face_top(c, rect(178, 96, 396, 152), 152, 31, quilt, bevel=6, height=3.5, tex=qtex, zfn=quilt_puff(26, 1.4))
    hem = [(178, 148)] + [(x, 148) for x in (396,)] + [(398, 190 + 6 * math.sin(398 * 0.12))]
    hem += [(x, 192 + 7 * math.sin(x * 0.11) + 3 * math.sin(x * 0.37)) for x in np.linspace(396, 178, 30)]
    folds = lambda X, Y: 2.4 * np.sin(X * 0.11) * smoothstep(150, 190, Y) + quilt_puff(26, 1.2)(X, Y)
    face_front(c, hem, 33, quilt, bevel=5, height=3, tex=qtex, zfn=folds)
    # turned-down sheet
    face_top(c, rect(170, 98, 196, 152), 152, 33, ticking.but(col=(250, 248, 240)), bevel=4, height=3,
             tex=fabric((250, 248, 240), 9))
    # headboard + footboard
    face_front(c, [(18, 60), (30, 40), (60, 40), (72, 60), (72, 204), (18, 204)], 10, wood, bevel=4, height=3,
               tex=vgrain)
    face_front(c, [(26, 70), (64, 70), (64, 150), (26, 150)], 13, wood.but(col=np.asarray(wood.col) * 0.8), bevel=3,
               height=1.5, tex=vgrain)
    for x in (18, 72):
        c.tube([(x, 206, 14), (x, 44, 14)], 6.5, wood, tex=wood_grain(wood, 1, 5))
        c.sphere((x, 38, 16), 8.5, wood)
    c.tube([(398, 206, 26), (398, 102, 26)], 6.5, wood, tex=wood_grain(wood, 1, 6))
    c.sphere((398, 96, 28), 8.5, wood)
    if not blue:
        # a little mushroom carved into the headboard
        c.ellipsoid((45, 92, 15.5), (13, 9, 3), Mat((196, 40, 36), spec=0.4), clip=lambda ctx: ctx["v"] < 0.15)
        c.tube([(45, 94, 15), (45, 108, 15)], 4.5, Mat((238, 222, 190), spec=0.3))
    else:
        # skull-and-crossbones sticker. He's evil.
        c.sphere((45, 98, 15.5), 8, Mat((230, 230, 220), spec=0.3))
        for e in (-3.2, 3.2):
            c.sphere((45 + e, 97, 22.6), 2.1, Mat((20, 20, 20), spec=0.0))
    c.shadow_blob(212, 236, 205, 16, alpha=0.4, soft=0.7)
    return c.render(outline=2.5, inner=1.2, inner_alpha=0.5, shadow_len=24)


def flower_vase(c, x, y_base, z, pal_name, rng, scale=1.0):
    pal = FLOWER_COLOURS[pal_name]
    glass = Mat((150, 196, 210), spec=1.2, shin=80, env=1.6, trans=0.3)
    c.ellipsoid((x, y_base - 14 * scale, z), (11 * scale, 15 * scale, 9 * scale), glass,
                clip=lambda ctx: ctx["v"] > -0.75)
    c.tube([(x, y_base - 26 * scale, z), (x, y_base - 34 * scale, z)], 5.5 * scale, glass)
    for k, (dx, hh) in enumerate(((-12, 52), (0, 64), (13, 50))):
        top = (x + dx * scale, y_base - hh * scale, z + 4 + k)
        stem(c, bezier((x, y_base - 30 * scale, z + 2), (x + dx * 0.3 * scale, y_base - hh * 0.6 * scale, z + 3), top, 6),
             1.2 * scale, 1.0 * scale)
        flower(c, top, (dx / 30.0, -0.6, 0.78), 9.5 * scale, pal, rng)


def render_table(variant):
    w, h = 300, 210
    c = Canvas(w, h, ss=3)
    blue = variant == "blue"
    wood = Mat((150, 98, 54) if not blue else (86, 60, 48), spec=0.5, shin=45, env=0.7)
    gtex = plank_grain(wood.col, seed=11)
    # back legs (darker, behind)
    for x in (56, 244):
        turned_leg(c, x, 100, 176, 2, 6.0, wood.but(col=np.asarray(wood.col) * 0.6))
    for x in (40, 260):
        turned_leg(c, x, 112, 202, 16, 8.5, wood, tex=wood_grain(wood, 1, 9))
    face_front(c, rect(30, 112, 270, 132), 12, wood.but(col=np.asarray(wood.col) * 0.85), bevel=2, tex=gtex)
    box(c, 8, 292, 64, 104, 118, 18, wood, top_tex=gtex, front_tex=gtex, bevel=3)
    rng = np.random.default_rng(42)
    if not blue:
        # lace doily, a vase of poppies and a mug
        c.ellipsoid((150, 84, 20.0), (62, 15, 0.6), Mat((248, 244, 236), spec=0.1, trans=0.3),
                    tex=lambda ctx: lin((248, 244, 236)) * (0.85 + 0.15 * (np.cos(np.arctan2(ctx["v"], ctx["u"]) * 16) > 0))[..., None])
        flower_vase(c, 150, 86, 30, "red", rng)
        mug = Mat((214, 60, 48), spec=0.8, shin=60, env=0.8)
        c.tube([(222, 72, 26), (222, 90, 26)], 9.5, mug)
        c.ellipsoid((222, 72, 30), (9.5, 3.2, 1), Mat((70, 40, 24), spec=0.9, shin=80))
        c.tube([(231, 75, 26), (238, 78, 26), (238, 86, 26), (231, 88, 26)], 2.0, mug)
        # bread loaf on a board
        c.ellipsoid((74, 86, 22), (28, 7, 3), Mat((170, 120, 70), spec=0.3))
        c.ellipsoid((72, 78, 28), (20, 10, 9), Mat((206, 140, 66), spec=0.35, shin=20),
                    bump=lambda ctx: np.abs(np.sin(ctx["u"] * 9)) * -0.8 * ctx["w"])
    else:
        # the evil plan: a map with a red X, a dagger stuck in it, a candle
        paper = Mat((232, 214, 170), spec=0.05)

        def map_tex(ctx):
            X, Y = ctx["X"], ctx["Y"]
            col = np.broadcast_to(paper.col, X.shape + (3,)).copy() * (0.85 + 0.15 * (fbm(X * 0.1, Y * 0.1, 3) * 0.5 + 0.5))[..., None]
            road = np.abs(Y - 84 - 6 * np.sin(X * 0.08)) < 1.4
            col[road] = lin((110, 90, 70))
            xmark = ((np.abs((X - 132) - (Y - 82) * 1.8) < 2.0) | (np.abs((X - 132) + (Y - 82) * 1.8) < 2.0)) & (np.abs(X - 132) < 9)
            col[xmark] = lin((200, 20, 20))
            house = ((X - 166) ** 2 / 64 + (Y - 80) ** 2 / 25) < 1
            col[house] = lin((200, 40, 40))
            return col
        face_top(c, [(84, 70), (206, 66), (214, 98), (92, 102)], 100, 20.5, paper, bevel=1.0, height=0.5, tex=map_tex)
        c.slab([(140, 30), (146, 30), (145, 76), (141, 76)], 34, 1.5, STEEL, bevel=2.5, profile="chamfer")
        c.tube([(143, 30, 36), (143, 14, 36)], 2.8, LEATHER, tex=leather_wrap(LEATHER, 0.4))
        c.tube([(135, 30, 37), (151, 30, 37)], 2.0, BRASS)
        c.sphere((143, 11, 37), 3.4, BRASS)
        # candle
        c.tube([(238, 90, 24), (238, 96, 24)], 12, BRASS)
        c.tube([(238, 52, 26), (238, 90, 26)], 6.5, Mat((236, 230, 210), spec=0.3, trans=0.5))
        c.ellipsoid((238, 44, 30), (3.0, 6.5, 3.0), Mat((255, 200, 90), emit=lin((255, 190, 80)) * 3.0))
    c.shadow_blob(150, 200, 140, 12, alpha=0.38)
    return c.render(outline=2.5, inner=1.2, inner_alpha=0.5, shadow_len=24)


def coins_heap(c, cx, cy, rx, ry, z0, n, rng, glow=0.0):
    gold = Mat((255, 196, 60), spec=1.4, shin=70, metal=1.0)
    for i in range(n):
        a = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(rng.uniform(0, 1))
        x = cx + math.cos(a) * r * rx
        y = cy + math.sin(a) * r * ry - (1 - r) * ry * 0.9
        z = z0 + (1 - r) * 10 + rng.uniform(0, 2)
        tilt = rng.uniform(-0.8, 0.8)
        m = gold if glow == 0 else gold.but(emit=lin((255, 200, 80)) * glow * rng.uniform(0.5, 1.0))
        c.ellipsoid((x, y, z), (5.2, 2.6 + abs(tilt) * 1.5, 1.2), m, rot=tilt,
                    bump=lambda ctx: -0.3 * (np.hypot(ctx["u"], ctx["v"]) < 0.7))


def render_chest(open_):
    w, h = 180, 150
    c = Canvas(w, h, ss=3)
    wood = Mat((132, 82, 44), spec=0.35, shin=30, env=0.4)
    vg = plank_grain(wood.col, seed=21, along_x=True)
    iron = DARK_STEEL.but(col=(84, 84, 92))
    # body
    face_front(c, rect(12, 70, 168, 144), 20, wood, bevel=3, tex=vg)
    for y in (84, 110):
        c.tube([(14, y, 22), (166, y, 22)], 0.8, wood.but(col=(70, 44, 24)))
    for x in (34, 146):
        face_front(c, rect(x - 7, 70, x + 7, 144), 23, iron, bevel=2, height=1.5)
        for y in (78, 100, 122, 138):
            c.sphere((x, y, 25), 2.0, STEEL)
    face_front(c, rect(10, 136, 170, 146), 23, iron, bevel=2, height=1.5)
    rng = np.random.default_rng(5)
    if not open_:
        # barrel lid
        lid = lambda X, Y: 9.0 * np.sqrt(np.clip(1 - ((Y - 56) / 26.0) ** 2, 0, 1))
        face_front(c, rect(10, 30, 170, 74), 16, wood, bevel=3, tex=vg, zfn=lid)
        for x in (34, 146):
            face_front(c, rect(x - 7, 30, x + 7, 74), 19, iron, bevel=2, height=1.5, zfn=lid)
            for y in (40, 56, 68):
                c.sphere((x, y, 21 + float(lid(np.array([x]), np.array([y]))[0])), 2.0, STEEL)
        face_front(c, rect(10, 70, 170, 76), 26, iron, bevel=1.5, height=1.5)
        # lock
        face_front(c, [(78, 58), (102, 58), (102, 84), (90, 92), (78, 84)], 28, BRASS, bevel=2.5, height=2)
        c.ellipsoid((90, 70, 31.5), (2.2, 2.6, 0.5), Mat((20, 14, 10), spec=0.0))
        c.tube([(90, 72, 31.5), (90, 79, 31.5)], 1.1, Mat((20, 14, 10), spec=0.0))
    else:
        # lid swung open (inside of the lid faces us), the chest is full of gold
        inner = wood.but(col=(96, 60, 32))
        face_front(c, rect(12, 8, 168, 46), 6, inner, bevel=3, tex=plank_grain(inner.col, seed=23))
        for x in (34, 146):
            face_front(c, rect(x - 7, 8, x + 7, 46), 8, iron, bevel=2, height=1.5)
        face_top(c, rect(16, 46, 164, 74), 74, 14, Mat((40, 26, 16), spec=0.0), bevel=2, height=1)
        coins_heap(c, 90, 66, 70, 14, 16, 70, rng, glow=0.25)
        # a ruby and a pearl among the coins
        c.ellipsoid((60, 58, 30), (5, 4, 3), Mat((220, 20, 60), spec=1.5, shin=120, env=1.5))
        c.sphere((122, 60, 30), 3.6, Mat((240, 236, 226), spec=1.0, shin=60, env=1.0))
        face_front(c, rect(10, 70, 170, 76), 26, iron, bevel=1.5, height=1.5)
        face_front(c, [(78, 74), (102, 74), (102, 92), (90, 98), (78, 92)], 28, BRASS, bevel=2.5, height=2)
    c.shadow_blob(92, 142, 86, 10, alpha=0.4)
    return c.render(outline=2.5, inner=1.2, inner_alpha=0.5, shadow_len=20)


def render_counter():
    w, h = 620, 270
    c = Canvas(w, h, ss=2)
    wood = Mat((150, 96, 52), spec=0.5, shin=50, env=0.8)
    dark = wood.but(col=(104, 64, 34))
    g = plank_grain(wood.col, seed=31)
    vg = plank_grain(dark.col, seed=32, along_x=False)
    face_front(c, rect(12, 120, 608, 266), 20, dark, bevel=3, tex=vg)
    for x0 in (36, 182, 328, 474):
        face_front(c, rect(x0, 138, x0 + 110, 244), 22, wood, bevel=7, height=3.5, tex=plank_grain(wood.col, seed=x0, along_x=False), dome=1.5)
    face_front(c, rect(10, 250, 610, 268), 24, dark.but(col=(70, 44, 26)), bevel=2)
    box(c, 0, 620, 74, 106, 122, 26, wood, top_tex=g, front_tex=g, bevel=3)
    rng = np.random.default_rng(77)
    # brass scale (left)
    c.tube([(100, 92, 34), (100, 50, 34)], 3.0, BRASS)
    c.tube([(64, 52, 36), (136, 52, 36)], 2.2, BRASS)
    for x in (64, 136):
        c.ellipsoid((x, 78, 38), (20, 5, 4), BRASS, clip=lambda ctx: ctx["v"] > -0.2)
        for dx in (-14, 14):
            c.tube([(x, 52, 37), (x + dx, 76, 37)], 0.6, BRASS)
    c.ellipsoid((100, 94, 32), (18, 6, 3), BRASS)
    # seed jar with a cork
    glass = Mat((170, 210, 220), spec=1.3, shin=90, env=1.8, trans=0.4)
    for k in range(40):
        a, r = rng.uniform(0, 2 * math.pi), rng.uniform(0, 14)
        c.ellipsoid((210 + math.cos(a) * r, 80 + rng.uniform(-14, 12), 36 + math.sin(a) * 4), (2.2, 1.5, 1.4),
                    Mat(tuple(rng.choice([(226, 196, 132), (180, 120, 60), (90, 60, 40)])), spec=0.4))
    # glass jar: only its rim, edges and a highlight streak are drawn, so the seeds show through
    c.ellipsoid((210, 76, 30), (17, 26, 12), glass.but(col=(200, 230, 240)),
                clip=lambda ctx: (np.abs(ctx["v"]) < 0.86) & ((np.abs(ctx["u"]) > 0.8) | (np.abs(ctx["u"] + 0.42) < 0.07)),
                tex=lambda ctx: lin((210, 236, 244)) * (0.5 + 0.5 * (np.abs(ctx["u"] + 0.42) < 0.07))[..., None])
    c.ellipsoid((210, 52, 31), (16, 4, 3), glass.but(col=(200, 230, 240)), clip=lambda ctx: np.abs(ctx["u"]) > 0.6)
    c.tube([(210, 50, 34), (210, 42, 34)], 9, Mat((180, 140, 96), spec=0.2))
    # coin stacks
    # (the middle of the counter stays clear: the shopkeeper stands behind it)
    for (x, n) in ((232, 6), (252, 4), (243, 9)):
        for i in range(n):
            c.ellipsoid((x, 96 - i * 3.2, 40 + i * 0.4 + (x == 243) * 4), (8.5, 3.4, 2), BRASS.but(col=(255, 196, 60)))
    # cash register (right)
    reg = Mat((196, 150, 70), spec=1.0, shin=50, metal=0.9)
    face_front(c, [(452, 44), (566, 44), (572, 98), (446, 98)], 34, reg, bevel=5, height=3)
    face_front(c, [(470, 14), (548, 14), (552, 46), (466, 46)], 30, reg.but(col=(170, 120, 50)), bevel=4, height=3)
    face_front(c, rect(484, 18, 534, 36), 34, Mat((30, 24, 20), spec=0.8, shin=60), bevel=2, height=1)
    for k in range(3):
        x = 488 + k * 16
        c.ellipsoid((x, 27, 36), (5, 6, 1), Mat((240, 230, 200), emit=lin((255, 240, 200)) * 0.5))
    for i in range(3):
        for j in range(5):
            c.sphere((466 + j * 22, 58 + i * 12, 41), 4.2, Mat((236, 228, 210), spec=0.6, shin=40))
    face_front(c, rect(440, 96, 578, 112), 38, reg.but(col=(150, 104, 44)), bevel=3, height=2)
    # a bunch of poppies wrapped in paper
    for k, dx in enumerate((-10, 0, 10)):
        top = (404 + dx, 52 - (k == 1) * 10, 40 + k)
        stem(c, [(400 + dx * 0.3, 98, 34), top], 1.2, 1.0)
        flower(c, top, (dx / 30, -0.6, 0.78), 10.5, FLOWER_COLOURS["red"], rng)
    face_front(c, [(386, 70), (422, 70), (410, 104), (398, 104)], 38, Mat((232, 214, 170), spec=0.1, trans=0.4),
               bevel=4, height=2, tex=lambda ctx: lin((232, 214, 170)) * (0.9 + 0.1 * np.sin(ctx["X"] * 0.6))[..., None])
    c.shadow_blob(310, 262, 300, 10, alpha=0.4)
    return c.render(outline=2.5, inner=1.2, inner_alpha=0.5, shadow_len=24)


def terracotta(seed=0):
    def tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        n = fbm(X * 0.1, Y * 0.1, 3, seed=seed) * 0.5 + 0.5
        moss = smoothstep(0.62, 0.8, fbm(X * 0.05, Y * 0.05, 3, seed=seed + 1) * 0.5 + 0.5) * smoothstep(0.5, 0.9, (Y % 100) / 100.0)
        col = lin((190, 96, 58)) * (0.82 + 0.28 * n)[..., None]
        return mix(col, lin((110, 120, 70)), moss * 0.4)
    return tex


def render_plant_pot(size=(140, 200), leaves=9, seed=3):
    w, h = size
    c = Canvas(w, h, ss=3)
    cx = w / 2
    pot = Mat((190, 96, 58), spec=0.25, shin=20)
    potz = lambda X, Y: 10.0 * np.sqrt(np.clip(1 - ((X - cx) / 38.0) ** 2, 0, 1))
    c.slab([(cx - 34, h - 64), (cx + 34, h - 64), (cx + 26, h - 8), (cx - 26, h - 8)], 10, 2, pot, bevel=3,
           zfn=potz, tex=terracotta(seed))
    c.slab([(cx - 40, h - 76), (cx + 40, h - 76), (cx + 38, h - 60), (cx - 38, h - 60)], 13, 2, pot, bevel=3,
           zfn=lambda X, Y: 11.0 * np.sqrt(np.clip(1 - ((X - cx) / 42.0) ** 2, 0, 1)), tex=terracotta(seed + 2))
    c.ellipsoid((cx, h - 75, 8), (36, 6, 2), Mat((60, 40, 28), spec=0.0))
    rng = np.random.default_rng(seed)
    glossy = Mat((40, 110, 46), spec=0.9, shin=50, trans=0.35, env=0.6)
    base = np.array((cx, h - 78, 14.0))
    angs = np.linspace(-math.pi * 0.92, -math.pi * 0.08, leaves) + rng.uniform(-0.1, 0.1, leaves)
    order = np.argsort(-np.abs(angs + math.pi / 2))
    for i in order:
        a = angs[i]
        L = rng.uniform(52, 70) * (1.0 - 0.25 * abs(math.cos(a)))
        top = base + np.array((math.cos(a) * L * 0.45, math.sin(a) * L * 0.6, 6 + rng.uniform(0, 8)))
        stem(c, bezier(base, base + np.array((math.cos(a) * 8, -20, 4)), top, 5), 2.0, 1.5, STEM.but(col=(60, 120, 50)))
        leaf(c, top, dir3(a, 0.35), (0, -0.5, 0.85), rng.uniform(34, 44), rng.uniform(13, 17), glossy, shape="oval",
             fold=0.35, droop=0.18, seed=i, tex=leaf_tex(glossy.col, vein=0.05, rib=0.35, seed=i))
    c.shadow_blob(cx + 4, h - 8, 34, 7, alpha=0.4)
    return c.render(outline=2.5, inner=1.0, inner_alpha=0.45, shadow_len=24)


def render_barrel():
    w, h = 120, 150
    c = Canvas(w, h, ss=3)
    wood = Mat((150, 98, 56), spec=0.35, shin=30)
    cx = w / 2
    bulge = lambda X, Y: 16.0 * np.sqrt(np.clip(1 - ((X - cx) / 50.0) ** 2, 0, 1))

    def staves(ctx):
        X, Y = ctx["X"], ctx["Y"]
        k = np.floor((X - 8) / 13.0)
        col = wood.col * (0.8 + 0.25 * ((k * 37) % 5) / 5.0)[..., None]
        gap = ((X - 8) % 13.0) < 1.2
        col = col * (0.88 + 0.2 * (fbm(X * 0.3, Y * 0.03, 3, seed=4) * 0.5 + 0.5))[..., None]
        return np.where(gap[..., None], col * 0.45, col)
    body = [(14, 34), (106, 34), (112, 80), (106, 140), (14, 140), (8, 80)]
    c.slab(body, 12, 2, wood, bevel=4, zfn=bulge, tex=staves)
    for y, x in ((42, 13), (70, 10), (108, 10), (132, 13)):
        c.slab(rect(x - 2, y - 4, w - x + 2, y + 4), 12, 2.5, DARK_STEEL.but(col=(80, 80, 88)), bevel=2,
               zfn=lambda X, Y: bulge(X, Y) + 1.0)
    face_top(c, [(14, 18), (106, 18), (106, 40), (14, 40)], 40, 26, wood.but(col=(130, 84, 46)), bevel=5, height=2,
             tex=plank_grain(lin((130, 84, 46)), seed=6))
    rng = np.random.default_rng(9)
    for k in range(60):
        a, r = rng.uniform(0, 2 * math.pi), math.sqrt(rng.uniform(0, 1))
        c.ellipsoid((cx + math.cos(a) * r * 40, 28 + math.sin(a) * r * 8 - (1 - r) * 6, 30 + (1 - r) * 6),
                    (2.6, 1.7, 1.5), Mat(tuple(rng.choice([(226, 196, 132), (200, 170, 100), (170, 120, 60)])), spec=0.4))
    c.shadow_blob(cx + 3, h - 8, 50, 8, alpha=0.4)
    return c.render(outline=2.5, inner=1.0, inner_alpha=0.5, shadow_len=20)


def render_sack():
    w, h = 110, 110
    c = Canvas(w, h, ss=3)
    burlap = Mat((196, 166, 112), spec=0.1, shin=10, trans=0.2)

    def weave(ctx):
        X, Y = ctx["X"], ctx["Y"]
        wv = (np.sin(X * 2.6) * 0.5 + 0.5) * (np.sin(Y * 2.6) * 0.5 + 0.5)
        n = fbm(X * 0.08, Y * 0.08, 3, seed=2) * 0.5 + 0.5
        col = burlap.col * (0.78 + 0.22 * wv + 0.15 * n)[..., None]
        stamp = ((X - 55) ** 2 / 300 + (Y - 70) ** 2 / 140) < 1
        ring = np.abs(((X - 55) ** 2 / 300 + (Y - 70) ** 2 / 140) - 0.75) < 0.12
        col[ring & stamp] = lin((160, 40, 40))
        return col
    wr = lambda ctx: fbm(ctx["X"] * 0.06, ctx["Y"] * 0.1, 3, seed=7) * 2.5 * ctx["w"]
    c.ellipsoid((55, 70, 10), (44, 34, 26), burlap, tex=weave, bump=wr)
    c.ellipsoid((55, 36, 20), (36, 12, 10), burlap.but(col=(170, 140, 92)), tex=weave, bump=wr)
    c.ellipsoid((55, 34, 24), (28, 7, 2), Mat((90, 70, 44), spec=0.1))
    rng = np.random.default_rng(13)
    for k in range(45):
        a, r = rng.uniform(0, 2 * math.pi), math.sqrt(rng.uniform(0, 1))
        c.ellipsoid((55 + math.cos(a) * r * 24, 32 + math.sin(a) * r * 5 - (1 - r) * 5, 28 + (1 - r) * 5),
                    (2.4, 1.6, 1.4), Mat(tuple(rng.choice([(226, 196, 132), (200, 170, 100)])), spec=0.4))
    c.shadow_blob(58, 102, 44, 7, alpha=0.4)
    return c.render(outline=2.5, inner=1.0, inner_alpha=0.5, shadow_len=18)


def build_furniture():
    save(render_bed("red"), "furniture/hd/bed_red.png")
    save(render_bed("blue"), "furniture/hd/bed_blue.png")
    save(render_table("red"), "furniture/hd/table.png")
    save(render_table("blue"), "furniture/hd/table_blue.png")
    save(render_chest(False), "furniture/hd/chest_closed.png")
    save(render_chest(True), "furniture/hd/chest_open.png")
    save(render_counter(), "furniture/hd/counter.png")
    save(render_plant_pot(), "furniture/hd/plant_pot.png")
    save(render_barrel(), "furniture/hd/barrel.png")
    save(render_sack(), "furniture/hd/seed_sack.png")


# =============================================================================
# Interiors: 1920x1080 backgrounds (960x540 rooms at 2x)
# =============================================================================

ROOM_W, ROOM_H = 1920, 1080
WALL_Y = 460          # wall meets the floor (2x px)
BEAM_Y = (96, 134)    # ceiling beam
# interior light: warm key from the upper left, warm ambient
ROOM_SUN_COL = np.array((1.0, 0.90, 0.76), np.float32) * 0.9
ROOM_SKY = np.array((0.62, 0.58, 0.55), np.float32) * 0.42

ROOM_STYLES = {
    "red": dict(paper=(238, 222, 194), motif=(198, 70, 60), wains=(170, 112, 62), floor=(160, 108, 64),
                gill=(236, 208, 190), beam=(122, 78, 44), rug="braided"),
    "blue": dict(paper=(58, 66, 112), motif=(110, 124, 180), wains=(70, 50, 44), floor=(112, 82, 60),
                 gill=(170, 176, 200), beam=(64, 48, 40), rug="target"),
    "shop": dict(paper=(176, 120, 70), motif=None, wains=(132, 84, 46), floor=(150, 100, 60),
                 gill=(236, 210, 188), beam=(110, 70, 40), rug="runner"),
}


def _grid(w, h, y0=0):
    ys = np.arange(y0, y0 + h, dtype=np.float32) + 0.5
    xs = np.arange(w, dtype=np.float32) + 0.5
    return np.meshgrid(xs, ys)


def groove(x, period, width, offset=0.0):
    """0..1 groove profile (1 in the groove centre) repeating every `period` px."""
    d = np.abs(((x - offset) % period) - period / 2) - (period / 2 - width)
    return np.clip(1 - np.clip(d, 0, None) / width, 0, 1) * (d > 0)


def room_wall(style):
    """Gills + beam + wallpaper/planks + chair rail + wainscot + baseboard. Returns (rgba, heights)."""
    st = ROOM_STYLES[style]
    W, H = ROOM_W, WALL_Y
    X, Y = _grid(W, H)
    h = np.zeros((H, W), np.float32)
    alb = np.zeros((H, W, 3), np.float32)
    spec = np.full((H, W), 0.08, np.float32)
    # --- gills: radial lamellae under the cap, fanning out from the stem above the screen
    vx, vy = W / 2, -420.0
    ang = np.arctan2(X - vx, Y - vy)
    warp = fbm(ang * 6.0, Y * 0.004, 3, seed=2) * 0.010
    a2 = (ang + warp) * 96.0
    lam = np.cos(a2 * math.pi) * 0.5 + 0.5
    short = np.cos(a2 * math.pi * 0.5 + 0.7) * 0.5 + 0.5  # every other gill is a short one
    gl = np.maximum(lam ** 4, (np.cos(a2 * math.pi + math.pi) * 0.5 + 0.5) ** 4 * smoothstep(40, 100, Y) * short)
    gill_h = gl * 2.2
    deep = smoothstep(0, BEAM_Y[0], Y)
    gill = lin(st["gill"]) * (0.30 + 0.40 * deep ** 1.5 + 0.16 * gl)[..., None]
    gill = gill * (0.9 + 0.14 * (fbm(X * 0.01, Y * 0.04, 3, seed=3) * 0.5 + 0.5))[..., None]
    top = Y < BEAM_Y[1]
    h = np.where(top, gill_h, h)
    alb = np.where(top[..., None], gill, alb)
    # --- wall below the beam
    wall = ~top
    if style == "shop":
        # horizontal log-cabin planks
        pl = 44.0
        row = np.floor((Y - BEAM_Y[1]) / pl)
        seam = groove(Y - BEAM_Y[1], pl, 3.0)
        endseam = groove(X + (row % 3) * 230, 690, 2.5)
        tone = 0.85 + 0.18 * ((row * 7.3) % 1.0)
        wood = plank_grain(lin(st["paper"]), seed=41)(dict(X=X + row * 300, Y=Y * 1.0))
        paper = wood * tone[..., None]
        hp = 2.5 * np.sqrt(np.clip(1 - ((((Y - BEAM_Y[1]) % pl) - pl / 2) / (pl / 2)) ** 2, 0, 1)) - 2.0 * seam - 1.5 * endseam
        paper = paper * (1 - 0.55 * np.maximum(seam, endseam))[..., None]
    else:
        base = lin(st["paper"])
        n = fbm(X * 0.004, Y * 0.004, 4, seed=5) * 0.5 + 0.5
        paper = base * (0.9 + 0.14 * n)[..., None]
        if style == "red":
            # little mushroom motifs on a diamond grid + thin stripes
            gx, gy = 120.0, 104.0
            cx = (np.floor(X / gx) + 0.5) * gx + (np.floor(Y / gy) % 2) * gx / 2
            cy = (np.floor(Y / gy) + 0.5) * gy
            lx, ly = (X - cx) % gx - 0.0, (Y - cy)
            lx = (X - cx + gx / 2) % gx - gx / 2
            cap = ((lx / 13.0) ** 2 + ((ly + 3) / 9.0) ** 2 < 1) & (ly < -1)
            stem_ = (np.abs(lx) < 4.0) & (ly >= -1) & (ly < 10)
            dots = ((np.hypot(lx - 22, ly + 30) < 2.5) | (np.hypot(lx + 30, ly - 26) < 2.0))
            motif = cap | stem_
            paper = np.where(motif[..., None], mix(paper, lin(st["motif"]), 0.55), paper)
            paper = np.where(dots[..., None], mix(paper, lin(st["motif"]), 0.35), paper)
            stripe = groove(X, 60, 1.2) * 0.1
            paper = paper * (1 - stripe)[..., None]
        else:
            # pinstripes + damp stains + peeling corners (he never cleans)
            stripe = groove(X, 48, 2.0)
            paper = mix(paper, lin(st["motif"]), stripe * 0.5)
            stain = smoothstep(0.55, 0.85, fbm(X * 0.006, Y * 0.01, 4, seed=7) * 0.5 + 0.5)
            paper = paper * (1 - 0.35 * stain)[..., None]
        hp = fbm(X * 0.08, Y * 0.08, 2, seed=6) * 0.3
    alb = np.where(wall[..., None], paper, alb)
    h = np.where(wall, hp, h)
    # --- wainscot + chair rail + baseboard
    rail0, rail1, base0 = 318, 336, 432
    wz = (Y >= rail1) & (Y < base0)
    board = 64.0
    bseam = groove(X, board, 2.5)
    wwood = plank_grain(lin(st["wains"]), seed=12, along_x=False)(dict(X=X * 1.0, Y=Y))
    wwood = wwood * (0.9 + 0.12 * ((np.floor(X / board) * 0.37) % 1.0))[..., None]
    alb = np.where(wz[..., None], wwood * (1 - 0.6 * bseam)[..., None], alb)
    h = np.where(wz, 3.0 - 2.5 * bseam, h)
    spec = np.where(wz, 0.3, spec)
    rz = (Y >= rail0) & (Y < rail1)
    t = (Y - rail0) / (rail1 - rail0)
    alb = np.where(rz[..., None], lin(st["wains"]) * 1.05, alb)
    h = np.where(rz, 6.0 + 4.0 * np.sin(np.clip(t, 0, 1) * math.pi), h)
    spec = np.where(rz, 0.4, spec)
    bz = Y >= base0
    t = (Y - base0) / (H - base0)
    alb = np.where(bz[..., None], lin(st["wains"]) * 0.7, alb)
    h = np.where(bz, 5.0 + 2.0 * (t < 0.2) * np.sin(np.clip(t / 0.2, 0, 1) * math.pi), h)
    spec = np.where(bz, 0.35, spec)
    # --- beam
    bm = (Y >= BEAM_Y[0]) & (Y < BEAM_Y[1])
    t = (Y - BEAM_Y[0]) / (BEAM_Y[1] - BEAM_Y[0])
    bw = plank_grain(lin(st["beam"]), seed=19)(dict(X=X, Y=Y * 2.0))
    alb = np.where(bm[..., None], bw, alb)
    h = np.where(bm, 14.0 + 6.0 * np.sqrt(np.clip(np.sin(np.clip(t, 0, 1) * math.pi), 0, 1)), h)
    spec = np.where(bm, 0.25, spec)
    for bx in range(150, W, 405):
        bracket = (np.abs(X - bx) < 14) & bm
        alb = np.where(bracket[..., None], lin((60, 60, 66)), alb)
        h = np.where(bracket, h + 1.5, h)
        spec = np.where(bracket, 0.8, spec)
    return h, alb, spec


def shade_flat(h, alb, spec, normals=None, shin=30.0, ao=None, env=0.0, key=1.0):
    """Light a big height field (walls, floors) with the interior rig."""
    if normals is None:
        gy, gx = np.gradient(h)
        n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
    else:
        n = normals
    ndl = np.clip(n @ SUN.astype(np.float32), 0, 1)
    hemi = np.clip(0.5 - 0.5 * n[..., 1], 0, 1)
    occ = 1.0 if ao is None else ao[..., None]
    col = alb * (ROOM_SUN_COL * ndl[..., None] * key + (ROOM_SKY * hemi[..., None] + 0.06) * occ)
    hv = unit(SUN + np.array((0, 0, 1.0))).astype(np.float32)
    sp = spec * np.clip(n @ hv, 0, 1) ** shin
    col = col + ROOM_SUN_COL * sp[..., None]
    if env:
        col = col + env * (0.06 + 0.94 * (1 - np.clip(n[..., 2], 0, 1)) ** 4)[..., None] * np.array((0.6, 0.55, 0.5))
    return col


def room_floor(style):
    st = ROOM_STYLES[style]
    W, H = ROOM_W, ROOM_H - WALL_Y
    X, Y = _grid(W, H)
    X = X + {"red": 0.0, "blue": 1373.0, "shop": 2711.0}[style]
    # planks run left-right; rows get a little taller toward the viewer (perspective)
    yy = Y / H
    rowc = (Y + 0.45 * Y * Y / H) / 58.0
    row = np.floor(rowc)
    fr = rowc - row
    seam = np.clip(1 - np.minimum(fr, 1 - fr) * 58.0 / 2.2, 0, 1)
    ri = row.astype(np.int64)
    plank_len = 380.0 + 220.0 * (_hash(ri, ri * 0 + 3, 61) * 0.5 + 0.5)
    shift = (_hash(ri, ri * 0 + 5, 62) * 0.5 + 0.5) * plank_len
    px = X + shift
    pidx = np.floor(px / plank_len)
    endx = px - pidx * plank_len
    end = np.clip(1 - np.minimum(endx, plank_len - endx) / 2.0, 0, 1)
    pid = pidx.astype(np.int64)
    wood = plank_grain(lin(st["floor"]), seed=51)(dict(X=X + row * 333.0 + pidx * 911.0, Y=rowc * 58.0))
    tone = 0.80 + 0.30 * (_hash(ri, pid, 63) * 0.5 + 0.5)
    hue = _hash(ri, pid, 64)[..., None] * np.array((0.04, 0.0, -0.04), np.float32)
    alb = wood * tone[..., None] * (1 + hue)
    # wear: lighter, less glossy paths where people walk (centre and toward the door)
    path = np.exp(-((X - X[:, :1] - W / 2) / 360.0) ** 2) * smoothstep(0.1, 0.9, yy)
    wear = smoothstep(0.3, 0.9, fbm(X * 0.01, Y * 0.03, 4, seed=52) * 0.5 + 0.5 + path * 0.3)
    alb = mix(alb, alb * 1.22 + 0.01, wear * 0.35)
    scuff = smoothstep(0.7, 0.95, fbm(X * 0.04, Y * 0.12, 3, seed=53) * 0.5 + 0.5)
    alb = alb * (1 - 0.25 * scuff)[..., None]
    alb = alb * (1 - 0.7 * np.maximum(seam, end))[..., None]
    # nail heads at plank ends
    nails = np.zeros_like(X, bool)
    for dx in (9.0, -9.0):
        ex = np.minimum(endx, plank_len - endx)
        nd = np.abs(ex - abs(dx))
        nails |= (np.hypot(nd, (fr - 0.28) * 58) < 2.2) | (np.hypot(nd, (fr - 0.72) * 58) < 2.2)
    alb = np.where(nails[..., None], lin((46, 42, 40)), alb)
    h = 2.0 * np.sqrt(np.clip(np.sin(np.clip(fr, 0, 1) * math.pi), 0, 1)) - 1.6 * end + 0.4 * fbm(X * 0.05, Y * 0.2, 2, seed=54)
    spec = 0.35 * (1 - wear * 0.6)
    n = ground_normals(h, 1)
    return h, alb, spec, n, X, Y


def render_room_base(style):
    """Returns the bare room as a float RGB array (linear) + helper masks."""
    hw, aw, sw = room_wall(style)
    wall = shade_flat(hw, aw, sw, shin=24)
    hf, af, sf, nf, FX, FY = room_floor(style)
    floor = shade_flat(hf, af, sf, normals=nf, shin=40, env=0.25)
    img = np.concatenate([wall, floor], 0)
    X, Y = _grid(ROOM_W, ROOM_H)
    # ambient occlusion: under the beam, the wall/floor corner, the room corners
    ao = 1.0
    ao = ao * (1 - 0.45 * np.exp(-np.clip(Y - BEAM_Y[1], 0, None) / 22.0) * (Y >= BEAM_Y[1]))
    ao = ao * (1 - 0.5 * np.exp(-np.abs(Y - WALL_Y) / 16.0))
    ao = ao * (1 - 0.25 * np.exp(-np.clip(Y - WALL_Y, 0, None) / 70.0) * (Y >= WALL_Y))
    ao = ao * (1 - 0.35 * (np.exp(-X / 140.0) + np.exp(-(ROOM_W - X) / 140.0)))
    # soft vignette: the room is darker at the edges, brightest in the middle
    v = np.hypot((X - ROOM_W * 0.5) / (ROOM_W * 0.62), (Y - ROOM_H * 0.55) / (ROOM_H * 0.75))
    ao = ao * (1 - 0.32 * smoothstep(0.45, 1.15, v))
    img = img * ao[..., None]
    return img


def finish_rgb(img):
    hi = img > 0.8
    img = np.where(hi, 0.8 + 0.2 * (1 - np.exp(-(img - 0.8) / 0.2)), img)
    return Image.fromarray((to_srgb(img) * 255 + 0.5).astype(np.uint8), "RGB").convert("RGBA")


# --- wall props -----------------------------------------------------------------

def ring_tube(c, cx, cy, r, z, rad, mat, tex=None, n=64):
    pts = [(cx + r * math.cos(a), cy + r * math.sin(a), z) for a in np.linspace(0, 2 * math.pi, n)]
    c.tube(pts, rad, mat, tex=tex)


def curtain(c, x0, x1, y0, y1, z, colour, side, seed=0):
    """A gathered curtain hanging from y0, tied back toward `side` (-1 left, +1 right)."""
    m = Mat(colour, spec=0.2, shin=14, trans=0.35)
    w = x1 - x0

    def outline_x(t):  # curtain narrows at the tie-back
        tie = np.exp(-((t - 0.62) / 0.16) ** 2)
        return tie * 0.45

    poly = []
    for t in np.linspace(0, 1, 30):
        y = y0 + (y1 - y0) * t
        k = outline_x(t)
        if side < 0:
            poly.append((x0, y))
        else:
            poly.append((x0 + w * k, y))
    for t in np.linspace(1, 0, 30):
        y = y0 + (y1 - y0) * t
        k = outline_x(t)
        poly.append((x1 - w * k, y) if side < 0 else (x1, y))
    folds = lambda X, Y: 3.2 * np.sin((X - x0) * 0.32 + np.sin((Y - y0) * 0.02) * 2) * (0.6 + 0.4 * smoothstep(y0, y1, Y))

    def tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        col = lin(colour) * (0.85 + 0.15 * (np.sin(X * 0.32) * 0.5 + 0.5))[..., None]
        trim = (Y > y1 - 10)
        col[trim] = lin((236, 206, 120))
        return col * (0.92 + 0.1 * (fbm(X * 0.05, Y * 0.02, 2, seed=seed) * 0.5 + 0.5))[..., None]
    c.slab(poly, z, 4, m, bevel=4, zfn=folds, tex=tex)
    tx = x0 + w * 0.5 if side < 0 else x1 - w * 0.5
    tx = (x0 + w * 0.3) if side < 0 else (x1 - w * 0.3)
    ty = y0 + (y1 - y0) * 0.62
    c.ellipsoid((tx, ty, z + 9), (w * 0.32, 5, 3), Mat((236, 200, 110), spec=0.6, shin=40, metal=0.5))


def window_view(w, h, night, seed=0):
    """What you see through a window: sky, clouds, hills, trees (day) or stars + moon (night)."""
    X, Y = _grid(w, h)
    t = Y / h
    if not night:
        sky = mix(lin((120, 180, 245)), lin((220, 236, 250)), t ** 1.4)
        cl = smoothstep(0.55, 0.8, fbm(X * 0.012 + seed, Y * 0.03, 4, seed=71) * 0.5 + 0.5) * (1 - t)
        sky = mix(sky, lin((255, 255, 255)), cl * 0.9)
        hill1 = h * 0.62 + 10 * np.sin(X * 0.03 + seed) + 6 * np.sin(X * 0.07)
        hill2 = h * 0.74 + 8 * np.sin(X * 0.05 + 2 + seed)
        sky = np.where((Y > hill1)[..., None], mix(lin((110, 160, 120)), lin((140, 180, 140)), 0.5) * 0.9, sky)
        trees = (Y > hill2 - 10 - 8 * (np.abs(np.sin(X * 0.09 + seed)) ** 0.5)) & (Y > hill2 - 18)
        sky = np.where((Y > hill2)[..., None] | trees[..., None], lin((60, 120, 60)) * (0.8 + 0.3 * (fbm(X * 0.1, Y * 0.1, 2) * 0.5 + 0.5))[..., None], sky)
        sky = np.where((Y > h * 0.86)[..., None], lin((90, 150, 70)), sky)
    else:
        sky = mix(lin((10, 14, 40)), lin((34, 40, 86)), t)
        rng = np.random.default_rng(seed + 3)
        for k in range(int(w * h / 500)):
            x, y = rng.uniform(0, w), rng.uniform(0, h * 0.7)
            b = rng.uniform(0.3, 1.0)
            star = np.exp(-((X - x) ** 2 + (Y - y) ** 2) / 1.2) * b
            sky = sky + star[..., None] * 1.2
        mx, my, mr = w * 0.68, h * 0.28, min(w, h) * 0.12
        moon = np.hypot(X - mx, Y - my) < mr
        crater = fbm(X * 0.15, Y * 0.15, 3, seed=5) * 0.1
        sky = np.where(moon[..., None], lin((246, 240, 210)) * (0.9 + crater)[..., None], sky)
        halo = np.exp(-np.clip(np.hypot(X - mx, Y - my) - mr, 0, None) / (mr * 0.8)) * 0.25
        sky = sky + halo[..., None] * lin((200, 210, 255))
        hill = h * 0.74 + 8 * np.sin(X * 0.05 + 2 + seed)
        sky = np.where((Y > hill)[..., None], lin((8, 14, 20)), sky)
    # glass sheen
    sheen = np.exp(-(((X - Y * 0.8) - w * 0.25) / (w * 0.06)) ** 2) * 0.35 + np.exp(-(((X - Y * 0.8) - w * 0.42) / (w * 0.02)) ** 2) * 0.2
    sky = sky + sheen[..., None] * (0.5 if not night else 0.15)
    return sky


def prop_window(r, curtain_col, seed=0, frame_col=(132, 86, 48)):
    """Round porthole window with mullions and curtains. Returns (frame RGBA, glass mask, view box)."""
    pad = int(r * 0.9)
    w, h = int(2 * r + 2 * pad), int(2 * r + 70)
    c = Canvas(w, h, ss=2)
    cx, cy = w / 2, r + 34
    frame = Mat(frame_col, spec=0.45, shin=40, env=0.6)
    ft = wood_grain(frame, 1.0, seed)
    ring_tube(c, cx, cy, r + 6, 10, 13, frame, tex=ft, n=90)
    ring_tube(c, cx, cy, r - 6, 8, 5, frame.but(col=np.asarray(frame.col) * 0.8), n=90)
    for a in (0, math.pi / 2):
        c.tube([(cx + math.cos(a) * (r - 4), cy + math.sin(a) * (r - 4), 9), (cx - math.cos(a) * (r - 4), cy - math.sin(a) * (r - 4), 9)],
               4.5, frame, tex=ft)
    c.sphere((cx, cy, 13), 7, BRASS)
    # sill
    box(c, cx - r * 0.75, cx + r * 0.75, cy + r + 4, cy + r + 20, cy + r + 30, 18, frame, top_tex=plank_grain(frame.col, seed=seed + 1), front_tex=plank_grain(frame.col, seed=seed + 2), bevel=3)
    # curtain rod + curtains
    c.tube([(cx - r - pad * 0.95, 20, 26), (cx + r + pad * 0.95, 20, 26)], 4.5, BRASS)
    for x in (cx - r - pad * 0.95, cx + r + pad * 0.95):
        c.sphere((x, 20, 26), 8, BRASS)
    if curtain_col is not None:
        curtain(c, cx - r - pad * 0.85, cx - r * 0.62, 24, h - 8, 22, curtain_col, -1, seed)
        curtain(c, cx + r * 0.62, cx + r + pad * 0.85, 24, h - 8, 22, curtain_col, +1, seed + 1)
    img = c.render(outline=2.5, inner=1.2, inner_alpha=0.45, shadow_len=18)
    X, Y = _grid(w, h)
    glass = (np.hypot(X - cx, Y - cy) < r - 4).astype(np.float32)
    glass = glass * (1 - np.asarray(img)[..., 3] / 255.0)
    return img, glass, (int(cx - r), int(cy - r), int(cx + r), int(cy + r))


def jar(c, x, y_base, z, h, r, contents, lid=(196, 60, 50)):
    """Glass jar with straight sides, flat lid and contents filling ~3/4 of it."""
    cyl = lambda X, Y: r * 0.6 * np.sqrt(np.clip(1 - ((X - x) / r) ** 2, 0, 1))
    glass = Mat((206, 222, 226), spec=1.5, shin=90, env=1.2)
    c.slab(rect(x - r, y_base - h, x + r, y_base), z, 1, glass, bevel=2.5, zfn=cyl,
           tex=lambda ctx: lin((176, 196, 204)) * (0.8 + 0.25 * smoothstep(x - r, x + r, ctx["X"]))[..., None])
    fill = y_base - h * 0.74
    c.slab(rect(x - r + 2.2, fill, x + r - 2.2, y_base - 2.2), z + 0.6, 1, Mat(contents, spec=0.5, shin=40, trans=0.3), bevel=2.5,
           zfn=cyl, tex=lambda ctx: lin(contents) * (0.7 + 0.4 * (fbm(ctx["X"] * 0.25, ctx["Y"] * 0.25, 2, seed=int(x)) * 0.5 + 0.5))[..., None]
           * (0.75 + 0.35 * smoothstep(x + r, x - r * 0.3, ctx["X"]))[..., None])
    # glass highlights (vertical streaks, in front of the contents)
    c.ellipsoid((x - r * 0.5, y_base - h * 0.52, z + r * 0.7 + 2), (r * 0.12, h * 0.36, 0.6), Mat((255, 255, 255), emit=lin((255, 255, 255)) * 0.55))
    c.ellipsoid((x + r * 0.55, y_base - h * 0.45, z + r * 0.6 + 2), (r * 0.06, h * 0.2, 0.6), Mat((255, 255, 255), emit=lin((255, 255, 255)) * 0.3))
    # lid with a cloth cover tied with string
    lz = lambda X, Y: (r + 2) * 0.6 * np.sqrt(np.clip(1 - ((X - x) / (r + 2)) ** 2, 0, 1))
    c.slab(rect(x - r - 2, y_base - h - 6, x + r + 2, y_base - h + 4), z + 1, 1.5, Mat(lid, spec=0.4, shin=24), bevel=2.5, zfn=lz,
           tex=lambda ctx: lin(lid) * (0.85 + 0.2 * (np.sin(ctx["X"] * 1.4) * 0.5 + 0.5))[..., None])
    c.ellipsoid((x, y_base - h - 6, z + 2), (r + 2, 3.5, r * 0.5), Mat(lid, spec=0.4, shin=24))
    c.tube([(x - r - 2, y_base - h + 1, z + r * 0.7 + 2.5), (x + r + 2, y_base - h + 1, z + r * 0.7 + 2.5)], 0.9, Mat((236, 220, 170), spec=0.2))


def book_row(c, x0, x1, y_base, z, rng, max_h=44):
    x = x0
    while x < x1 - 8:
        bw = rng.uniform(7, 14)
        bh = rng.uniform(max_h * 0.65, max_h)
        col = tuple(int(v) for v in rng.choice([(150, 40, 40), (40, 80, 140), (60, 110, 60), (170, 130, 50), (90, 50, 110), (120, 80, 50)]))
        lean = 0 if rng.uniform() < 0.85 else rng.uniform(-0.25, 0.25)
        poly = [(x, y_base), (x + bw, y_base), (x + bw + lean * bh, y_base - bh), (x + lean * bh, y_base - bh)]
        face_front(c, poly, z, Mat(col, spec=0.3, shin=20), bevel=2, height=2,
                   tex=lambda ctx, col=col, bh=bh: lin(col) * (1 - 0.5 * ((np.abs(ctx["Y"] - (y_base - bh * 0.25)) < 2) | (np.abs(ctx["Y"] - (y_base - bh * 0.8)) < 2)))[..., None])
        x += bw + rng.uniform(0.5, 2)


def prop_shelf(w, items, seed=0, wood_col=(132, 86, 48), h=120):
    """A wall shelf with brackets; `items(c, rng, y_board)` puts things on it."""
    c = Canvas(w, h, ss=2)
    wood = Mat(wood_col, spec=0.4, shin=40, env=0.5)
    yb = h - 30
    for x in (24, w - 24):
        c.slab([(x - 5, yb), (x + 5, yb), (x + 5, yb + 6), (x - 2, yb + 26), (x - 5, yb + 26)], 4, 3, wood.but(col=np.asarray(wood.col) * 0.75), bevel=2)
    box(c, 4, w - 4, yb - 12, yb, yb + 9, 10, wood, top_tex=plank_grain(wood.col, seed=seed), front_tex=plank_grain(wood.col, seed=seed + 1), bevel=2.5)
    rng = np.random.default_rng(seed)
    items(c, rng, yb - 4)
    return c.render(outline=2.2, inner=1.2, inner_alpha=0.45, shadow_len=16)


def prop_painting(w, h, subject, seed=0):
    c = Canvas(w, h, ss=2)
    gold = BRASS.but(col=(214, 168, 80))
    fw = 14
    X0, Y0, X1, Y1 = fw, fw, w - fw, h - fw
    gtex = lambda ctx: lin((214, 168, 80)) * (0.85 + 0.2 * (np.sin((ctx["X"] + ctx["Y"]) * 0.9) * 0.5 + 0.5))[..., None]
    for bar in ([(0, 0), (w, 0), (X1, Y0), (X0, Y0)], [(w, 0), (w, h), (X1, Y1), (X1, Y0)],
                [(w, h), (0, h), (X0, Y1), (X1, Y1)], [(0, h), (0, 0), (X0, Y0), (X0, Y1)]):
        face_front(c, bar, 6, gold, bevel=fw * 0.5, height=6, profile="round", tex=gtex)

    def canvas_tex(ctx):
        X, Y = (ctx["X"] - X0) / (X1 - X0), (ctx["Y"] - Y0) / (Y1 - Y0)
        if subject == "landscape":
            col = mix(lin((150, 190, 230)), lin((240, 220, 190)), Y[..., None] ** 1.5)
            hill = Y > 0.55 + 0.08 * np.sin(X * 7 + 1) + 0.05 * np.sin(X * 17)
            col = np.where(hill[..., None], lin((80, 130, 70)) * (0.8 + 0.3 * Y)[..., None], col)
            sun = np.hypot(X - 0.72, Y - 0.3) < 0.08
            col = np.where(sun[..., None], lin((255, 230, 150)), col)
            mush = (((X - 0.3) / 0.12) ** 2 + ((Y - 0.62) / 0.08) ** 2 < 1) & (Y < 0.62)
            col = np.where(mush[..., None], lin((200, 40, 40)), col)
            st_ = (np.abs(X - 0.3) < 0.035) & (Y >= 0.62) & (Y < 0.75)
            col = np.where(st_[..., None], lin((240, 225, 200)), col)
        elif subject == "portrait":
            col = mix(lin((60, 40, 50)), lin((110, 80, 70)), Y[..., None])
            cap = (((X - 0.5) / 0.36) ** 2 + ((Y - 0.42) / 0.26) ** 2 < 1) & (Y < 0.45)
            face = (np.abs(X - 0.5) < 0.16) & (Y >= 0.42) & (Y < 0.85)
            col = np.where(face[..., None], lin((236, 214, 176)), col)
            col = np.where(cap[..., None], lin((200, 36, 36)), col)
            spots = cap & ((np.hypot(X - 0.38, Y - 0.3) < 0.05) | (np.hypot(X - 0.6, Y - 0.25) < 0.06))
            col = np.where(spots[..., None], lin((240, 230, 210)), col)
            mou = (np.abs(Y - 0.68 - 0.06 * ((X - 0.5) / 0.12) ** 2) < 0.012) & (np.abs(X - 0.5) < 0.12)
            eye = (np.abs(Y - 0.55) < 0.015) & ((np.abs(X - 0.44) < 0.03) | (np.abs(X - 0.56) < 0.03))
            mus = (np.abs(Y - 0.62) < 0.02) & (np.abs(X - 0.5) < 0.09)
            col = np.where((mou | eye | mus)[..., None], lin((30, 20, 16)), col)
        else:  # sea
            col = mix(lin((180, 200, 230)), lin((40, 90, 150)), smoothstep(0.45, 0.5, Y)[..., None])
            wave = np.sin(X * 40 + Y * 20) > 0.7
            col = np.where((wave & (Y > 0.5))[..., None], lin((200, 220, 240)), col)
        n = fbm(ctx["X"] * 0.3, ctx["Y"] * 0.3, 2, seed=seed) * 0.5 + 0.5
        brush = np.sin(ctx["X"] * 1.1 + ctx["Y"] * 0.7) * 0.03
        return col * (0.9 + 0.12 * n + brush)[..., None]
    face_front(c, rect(X0, Y0, X1, Y1), 7, Mat((200, 200, 200), spec=0.25, shin=30), bevel=1, height=0.5, tex=canvas_tex)
    return c.render(outline=2.2, inner=1.0, inner_alpha=0.5, shadow_len=14)


def prop_clock(r=46):
    w, h = int(r * 2 + 20), int(r * 2 + 150)
    c = Canvas(w, h, ss=2)
    cx, cy = w / 2, r + 10
    wood = Mat((110, 66, 36), spec=0.6, shin=50, env=0.8)
    face_front(c, [(cx - r * 0.55, cy), (cx + r * 0.55, cy), (cx + r * 0.55, h - 26), (cx, h - 8), (cx - r * 0.55, h - 26)], 6, wood, bevel=5, height=4, tex=plank_grain(wood.col, seed=3, along_x=False))
    face_front(c, [(cx - r * 0.36, cy + r + 4), (cx + r * 0.36, cy + r + 4), (cx + r * 0.36, h - 34), (cx - r * 0.36, h - 34)], 9, Mat((40, 30, 24), spec=0.9, shin=70, env=1.2), bevel=2, height=1)
    c.tube([(cx, cy + r, 11), (cx + 6, h - 56, 11)], 1.6, BRASS)
    c.ellipsoid((cx + 7, h - 52, 12), (9, 9, 3), BRASS)
    ring_tube(c, cx, cy, r - 4, 10, 7, wood, n=72)
    c.ellipsoid((cx, cy, 9), (r - 8, r - 8, 2.5), Mat((244, 236, 214), spec=0.3),
                tex=lambda ctx: lin((244, 236, 214)) * (1 - 0.8 * ((np.abs(np.hypot(ctx["u"], ctx["v"]) - 0.82) < 0.05) & (np.cos(np.arctan2(ctx["v"], ctx["u"]) * 12) > 0.93)))[..., None])
    for a, L, wd in ((-2.2, r * 0.45, 2.6), (-0.6, r * 0.7, 1.8)):
        c.tube([(cx, cy, 12), (cx + math.cos(a) * L, cy + math.sin(a) * L, 12)], wd, Mat((30, 24, 20), spec=0.5))
    c.sphere((cx, cy, 13), 3.2, BRASS)
    return c.render(outline=2.2, inner=1.0, inner_alpha=0.5, shadow_len=14)


def prop_fireplace(style="red"):
    """Stone fireplace standing on the floor line: surround, dark firebox, logs, mantel.
    The flames themselves are animated sprites (fire_*.png)."""
    w, h = 340, 330
    c = Canvas(w, h, ss=2)
    stone = Mat((150, 140, 128) if style != "blue" else (110, 112, 124), spec=0.2, shin=20)
    X0, X1 = 20, w - 20
    ytop, ybot = 70, h - 20

    def stones_h(X, Y):
        cells = worley(X * 1.0, Y * 1.3, 26.0, seed=5)
        edge = smoothstep(0.30, 0.48, cells)
        return 5.0 * (1 - edge) ** 0.6 + fbm(X * 0.15, Y * 0.15, 2, seed=6) * 0.8

    def stones_tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        cells = worley(X * 1.0, Y * 1.3, 26.0, seed=5)
        idx = np.floor(X / 26.0) * 7 + np.floor(Y * 1.3 / 26.0) * 3
        tone = 0.75 + 0.35 * ((np.sin(idx * 12.9898) * 43758.5453) % 1.0)
        col = stone.col * tone[..., None] * (0.85 + 0.2 * (fbm(X * 0.08, Y * 0.08, 3, seed=7) * 0.5 + 0.5))[..., None]
        mortar = smoothstep(0.34, 0.48, cells)
        return mix(col, lin((90, 82, 74)), mortar * 0.8)
    outer = [(X0, ybot), (X0, ytop + 30), (X1, ytop + 30), (X1, ybot)]
    c.slab(outer, 6, 3, stone, bevel=4, zfn=stones_h, tex=stones_tex)
    # firebox (arched opening, recessed + sooty)
    fx0, fx1, fy0 = 90, w - 90, 170
    arch = [(fx0, ybot)] + [((fx0 + fx1) / 2 - math.cos(a) * (fx1 - fx0) / 2, fy0 + 30 - math.sin(a) * 40) for a in np.linspace(0, math.pi, 24)] + [(fx1, ybot)]
    def soot(ctx):
        X, Y = ctx["X"], ctx["Y"]
        t = smoothstep(fy0, ybot, Y)
        return mix(lin((14, 10, 8)), lin((60, 40, 30)), t * 0.6)[..., None][..., 0] if False else (mix(lin((16, 12, 10)), lin((70, 46, 32)), t ** 2))
    c.slab(arch, 18, 0.5, Mat((20, 14, 10), spec=0.0, shin=4), bevel=1, tex=soot)
    # andirons + logs + glowing embers
    bark = Mat((92, 60, 38), spec=0.1)
    c.tube([((fx0 + fx1) / 2 - 56, ybot - 26, 22), ((fx0 + fx1) / 2 + 52, ybot - 34, 24)], 11, bark, tex=wood_grain(bark, 1, 3))
    c.tube([((fx0 + fx1) / 2 - 50, ybot - 40, 20), ((fx0 + fx1) / 2 + 40, ybot - 24, 26)], 10, bark, tex=wood_grain(bark, 1, 4))
    erng = np.random.default_rng(3)
    for k in range(16):
        ex = erng.uniform(fx0 + 16, fx1 - 16)
        er = erng.uniform(2.5, 6)
        hot = erng.uniform(1.2, 2.6)
        c.ellipsoid((ex, ybot - 8 - erng.uniform(0, 6), 28 + erng.uniform(0, 4)), (er, er * 0.6, er * 0.5),
                    Mat((255, 120, 30), emit=lin((255, 110, 30)) * hot))
        c.ellipsoid((ex + er, ybot - 8, 26), (er * 1.2, er * 0.7, er * 0.5), Mat((60, 56, 54), spec=0.0))
    for x in (fx0 + 14, fx1 - 14):
        c.tube([(x, ybot - 2, 30), (x, ybot - 30, 30)], 3, DARK_STEEL)
        c.sphere((x, ybot - 32, 30), 5, BRASS)
    # mantel
    mw = Mat((116, 72, 40) if style != "blue" else (70, 52, 44), spec=0.5, shin=40, env=0.6)
    box(c, 2, w - 2, ytop + 4, ytop + 22, ytop + 44, 20, mw, top_tex=plank_grain(mw.col, seed=8), front_tex=plank_grain(mw.col, seed=9), bevel=3)
    rng = np.random.default_rng(11)
    if style == "red":
        for x in (40, 66):
            c.tube([(x, ytop + 10, 26), (x, ytop - 34 + (x == 66) * 10, 26)], 5, Mat((240, 232, 214), spec=0.3, trans=0.5))
            c.tube([(x, ytop + 14, 26), (x, ytop + 8, 26)], 9, BRASS)
            c.ellipsoid((x, ytop - 40 + (x == 66) * 10, 28), (2.6, 5.5, 2.6), Mat((255, 210, 120), emit=lin((255, 200, 100)) * 3.0))
        jar(c, 270, ytop + 12, 26, 30, 10, (230, 150, 40), lid=(200, 60, 50))
        jar(c, 296, ytop + 12, 26, 24, 9, (180, 30, 40), lid=(90, 120, 60))
        c.ellipsoid((160, ytop - 6, 28), (22, 18, 9), Mat((200, 40, 40), spec=0.5), clip=lambda ctx: ctx["v"] < 0.2)
        c.tube([(160, ytop - 4, 26), (160, ytop + 12, 26)], 6, Mat((238, 222, 190), spec=0.3))
    else:
        c.ellipsoid((60, ytop - 2, 28), (16, 15, 12), Mat((236, 230, 214), spec=0.4))
        for e in (-6, 6):
            c.sphere((60 + e, ytop - 4, 39), 4, Mat((20, 20, 20), spec=0.0))
        c.tube([(60, ytop - 20, 30), (60, ytop - 34, 30)], 4, Mat((220, 210, 180), trans=0.5))
        c.ellipsoid((60, ytop - 40, 31), (2.4, 5, 2.4), Mat((140, 255, 160), emit=lin((140, 255, 160)) * 2.5))
        c.tube([(260, ytop + 12, 26), (260, ytop - 14, 26)], 12, BRASS.but(col=(220, 180, 60)))
        c.ellipsoid((260, ytop - 22, 28), (18, 10, 6), BRASS.but(col=(220, 180, 60)), clip=lambda ctx: ctx["v"] > -0.2)
        for e in (-18, 18):
            ring_tube(c, 260 + e, ytop - 12, 7, 28, 1.6, BRASS.but(col=(220, 180, 60)), n=20)
    # hearth stone on the floor
    face_top(c, rect(6, ybot - 6, w - 6, h - 2), h - 2, 8, stone.but(col=np.asarray(stone.col) * 0.9), bevel=3, tex=stones_tex)
    img = c.render(outline=2.5, inner=1.2, inner_alpha=0.45, shadow_len=20)
    fire_box = ((fx0 + fx1) / 2, ybot - 16)
    return img, fire_box


def fire_frames(n=8, w=120, h=120, seed=0, palette="warm"):
    """Looping flame animation frames (one horizontal strip)."""
    frames = []
    X, Y = _grid(w, h)
    for k in range(n):
        t = k / n
        u = (X - w / 2) / (w / 2)
        v = (h - Y) / h
        flick = sum(fbm(X * f + 9 * np.cos(2 * math.pi * (t + o)), (Y + 140 * t * f * 8) * f, 3, seed=seed + int(f * 100))
                    for f, o in ((0.035, 0.0), (0.07, 0.4))) * 0.5
        shape = 1 - (np.abs(u) / (0.95 - 0.75 * v + 0.25 * flick)) ** 2
        shape = shape - v * 0.9 + flick * 0.6
        a = smoothstep(0.0, 0.35, shape)
        heat = np.clip(shape * 1.3, 0, 1)
        if palette == "warm":
            col = np.stack([np.ones_like(heat), 0.35 + 0.6 * heat, 0.05 + 0.6 * heat ** 3], -1)
        else:
            col = np.stack([0.4 + 0.5 * heat ** 2, 0.8 + 0.2 * heat, 0.5 + 0.5 * heat], -1)
        arr = np.zeros((h, w, 4), np.float32)
        arr[..., :3] = np.clip(col, 0, 1)
        arr[..., 3] = a * smoothstep(0.0, 0.1, v)
        frames.append(Image.fromarray((arr * 255).astype(np.uint8), "RGBA"))
    strip = Image.new("RGBA", (w * n, h))
    for k, f in enumerate(frames):
        strip.paste(f, (k * w, 0))
    return strip


def soft_glow(w, h, col=(255, 170, 80)):
    X, Y = _grid(w, h)
    d = np.hypot((X - w / 2) / (w / 2), (Y - h / 2) / (h / 2))
    a = np.clip(1 - d, 0, 1) ** 2
    arr = np.zeros((h, w, 4), np.float32)
    arr[..., :3] = np.array(col) / 255.0
    arr[..., 3] = a
    return Image.fromarray((arr * 255).astype(np.uint8), "RGBA")


def prop_bookcase(w=250, h=330, seed=0, wood_col=(110, 70, 40)):
    c = Canvas(w, h, ss=2)
    wood = Mat(wood_col, spec=0.4, shin=40, env=0.5)
    face_front(c, rect(6, 10, w - 6, h - 4), 4, wood, bevel=4, height=3, tex=plank_grain(wood.col, seed=seed, along_x=False))
    face_front(c, rect(20, 24, w - 20, h - 18), 2, wood.but(col=np.asarray(wood.col) * 0.45), bevel=1, height=0.5)
    rng = np.random.default_rng(seed)
    shelves = [100, 180, 260]
    for k, y in enumerate(shelves + [h - 18]):
        box(c, 14, w - 14, y - 8, y, y + 8, 10, wood, top_tex=plank_grain(wood.col, seed=seed + k), front_tex=plank_grain(wood.col, seed=seed + k + 9), bevel=2)
    book_row(c, 24, w * 0.62, 96, 14, rng, 60)
    jar(c, w - 60, 96, 16, 40, 13, (110, 160, 60))
    book_row(c, w * 0.4, w - 22, 176, 14, rng, 56)
    c.ellipsoid((60, 166, 16), (24, 10, 8), Mat((200, 40, 40), spec=0.5), clip=lambda ctx: ctx["v"] < 0.2)
    c.tube([(60, 166, 15), (60, 176, 15)], 7, Mat((238, 222, 190), spec=0.3))
    book_row(c, 24, w - 100, 256, 14, rng, 52)
    c.tube([(w - 60, 256, 16), (w - 60, 236, 16)], 14, Mat((190, 96, 58), spec=0.3), tex=terracotta(4))
    for k in range(5):
        a = -math.pi / 2 + (k - 2) * 0.35
        c.tube([(w - 60, 236, 18), (w - 60 + math.cos(a) * 18, 236 + math.sin(a) * 26, 20)], 4.5, Mat((80, 150, 70), spec=0.4))
    book_row(c, 26, w - 26, h - 20, 14, rng, 50)
    return c.render(outline=2.5, inner=1.2, inner_alpha=0.45, shadow_len=18)


# --- floor props (rugs) -----------------------------------------------------------

def prop_rug(kind, w, h, seed=0):
    """Rugs are ground surfaces: lit like the floor, with a soft shadow at the edge."""
    c = Canvas(w, h, ss=2)
    s = c.ss
    Hs, Ws = c.z.shape
    ys = (np.arange(Hs, dtype=np.float32) + 0.5) / s
    xs = (np.arange(Ws, dtype=np.float32) + 0.5) / s
    X, Y = np.meshgrid(xs, ys)
    u = (X - w / 2) / (w / 2 - 4)
    v = (Y - h / 2) / (h / 2 - 4)
    if kind == "runner":
        d = np.maximum(np.abs(u), np.abs(v))
        mask = d < 1
    else:
        d = np.hypot(u, v)
        mask = d < 1
    fib = fbm(X * 0.5, Y * 0.5, 2, seed=seed) * 0.5 + 0.5
    if kind == "braided":
        ring = d * 9.0
        rk = np.floor(ring)
        cols = [lin(c_) for c_ in ((180, 40, 40), (236, 214, 180), (140, 30, 34), (220, 140, 70), (236, 214, 180))]
        alb = np.zeros(X.shape + (3,), np.float32)
        for k, cc in enumerate(cols):
            alb[(rk.astype(int) % len(cols)) == k] = cc
        ang = np.arctan2(v, u)
        braid = np.sin(ang * 60 * (1 + rk * 0.3) + (ring % 1) * 6) * 0.5 + 0.5
        hgt = 2.0 * np.sin(np.clip(ring % 1, 0, 1) * math.pi) ** 0.6 + braid * 0.6
        alb = alb * (0.8 + 0.25 * braid)[..., None]
    elif kind == "target":
        ring = d * 6.0
        rk = np.floor(ring).astype(int)
        cols = [lin(c_) for c_ in ((180, 30, 34), (34, 44, 110), (210, 200, 180), (34, 44, 110), (60, 70, 150), (30, 36, 80))]
        alb = np.zeros(X.shape + (3,), np.float32)
        for k, cc in enumerate(cols):
            alb[rk == k] = cc
        hgt = 1.2 + 0.4 * fib
        fringe = d > 0.93
        alb[fringe] = lin((200, 190, 160))
    else:  # runner: red with a golden border and diamonds
        alb = np.broadcast_to(lin((160, 30, 34)), X.shape + (3,)).copy()
        border = (np.abs(u) > 0.78) | (np.abs(v) > 0.9)
        alb[border] = lin((214, 170, 70))
        inner = (np.abs(u) > 0.7) & ~border
        alb[inner] = lin((90, 20, 24))
        dia = (np.abs((u * 0.5)) + np.abs(((v * h / w * 2.2) % 0.5) - 0.25) * 1.0 < 0.18)
        alb[dia & ~border & ~inner] = lin((214, 170, 70))
        hgt = 1.2 + 0.4 * fib
        fringe = np.abs(v) > 0.97
        alb[fringe] = lin((230, 220, 190))
    alb = alb * (0.86 + 0.2 * fib)[..., None]
    edge = smoothstep(1.0, 0.9, d)
    hgt = hgt * edge
    n = ground_normals(hgt, s)
    c.write((slice(None), slice(None)), mask, hgt.astype(np.float32), n.astype(np.float32), alb, Mat((200, 50, 50), spec=0.05, shin=8, trans=0.2), oid=2)
    sh = ndimage.gaussian_filter(ndimage.shift(mask.astype(np.float32), (2 * s, 2 * s), order=1), 3 * s)
    c.ground_shadow = np.clip(sh * 0.3, 0, 1)
    return c.render(outline=0.0, inner=0.0, shadows=False, ao=False)


def prop_doormat(w=250, h=70):
    c = Canvas(w, h, ss=2)
    s = c.ss
    Hs, Ws = c.z.shape
    X, Y = np.meshgrid((np.arange(Ws) + 0.5) / s, (np.arange(Hs) + 0.5) / s)
    fib = (np.sin(X * 3.0) * 0.5 + 0.5) * (np.sin(Y * 3.0 + X * 0.5) * 0.5 + 0.5)
    alb = lin((150, 110, 60)) * (0.75 + 0.35 * fib)[..., None] * (0.9 + 0.15 * (fbm(X * 0.1, Y * 0.1, 3) * 0.5 + 0.5))[..., None]
    border = (X < 10) | (X > w - 10) | (Y < 8) | (Y > h - 8)
    alb[border] = alb[border] * 0.55
    img_t = Image.new("L", (Ws, Hs), 0)
    d = ImageDraw.Draw(img_t)
    font = ImageFont.load_default(size=int(28 * s))
    d.text((Ws / 2, Hs / 2), "WELCOME", font=font, fill=255, anchor="mm")
    txt = np.asarray(img_t).astype(np.float32) / 255.0
    alb = mix(alb, lin((50, 30, 20)), txt * 0.85)
    hgt = 1.0 + fib * 0.6 - txt * 0.4
    mask = np.ones(X.shape, bool)
    n = ground_normals(hgt, s)
    c.write((slice(None), slice(None)), mask, hgt.astype(np.float32), n.astype(np.float32), alb, Mat((150, 110, 60), spec=0.03), oid=2)
    return c.render(outline=1.5, inner=0.0, shadows=False, ao=False, outline_col=(40, 28, 18))


# --- more wall props --------------------------------------------------------------

def paper_tex(col=(236, 226, 196), seed=0):
    def tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        n = fbm(X * 0.05, Y * 0.05, 3, seed=seed) * 0.5 + 0.5
        return lin(col) * (0.86 + 0.18 * n)[..., None]
    return tex


def text_mask(w, h, items, s=1):
    """Rasterise text items [(x, y, text, size, anchor)] into a float mask (canvas px * s)."""
    img = Image.new("L", (int(w * s), int(h * s)), 0)
    d = ImageDraw.Draw(img)
    for x, y, txt, size, anchor in items:
        try:
            font = ImageFont.load_default(size=int(size * s))
        except TypeError:
            font = ImageFont.load_default()
        d.text((x * s, y * s), txt, font=font, fill=255, anchor=anchor)
    return np.asarray(img).astype(np.float32) / 255.0


def textured_text(colour, w, h, items, base_tex):
    """A texture function that prints text onto `base_tex` (canvas coordinates)."""
    cache = {}

    def tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        if "m" not in cache:
            cache["m"] = text_mask(w, h, items, 2)
        m = cache["m"]
        xi = np.clip((X * 2).astype(int), 0, m.shape[1] - 1)
        yi = np.clip((Y * 2).astype(int), 0, m.shape[0] - 1)
        return mix(base_tex(ctx), lin(colour), m[yi, xi] * 0.92)
    return tex


def pin(c, x, y, col=(200, 40, 40)):
    c.sphere((x, y, 14), 4.2, Mat(col, spec=1.0, shin=60))


def prop_corkboard(w=300, h=200):
    """The neighbour's evil plans: cork board, pinned sketches and red string."""
    c = Canvas(w, h, ss=2)
    frame = Mat((96, 62, 38), spec=0.4, shin=30)
    face_front(c, rect(0, 0, w, h), 4, frame, bevel=6, height=4, tex=plank_grain(frame.col, seed=21))

    def cork(ctx):
        X, Y = ctx["X"], ctx["Y"]
        n = fbm(X * 0.4, Y * 0.4, 2, seed=22) * 0.5 + 0.5
        g = (np.sin(X * 2.3 + Y * 1.7) * np.sin(X * 1.1 - Y * 2.9)) * 0.5 + 0.5
        return lin((176, 128, 80)) * (0.72 + 0.3 * n + 0.1 * g)[..., None]
    face_front(c, rect(12, 12, w - 12, h - 12), 6, Mat((176, 128, 80), spec=0.05), bevel=1, height=0.5, tex=cork)
    rng = np.random.default_rng(23)

    def sheet(x0, y0, x1, y1, ang, tex):
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        ca, sa = math.cos(ang), math.sin(ang)
        poly = [(cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
        face_front(c, poly, 8, Mat((236, 226, 196), spec=0.1), bevel=1, height=0.6, tex=tex)

    # 1: sketch of the red house with a big X
    def house_sketch(ctx):
        X, Y = ctx["X"], ctx["Y"]
        base = paper_tex(seed=24)(ctx)
        u, v = (X - 30) / 100.0, (Y - 26) / 80.0
        cap = (np.abs(((u - 0.5) / 0.42) ** 2 + ((v - 0.42) / 0.3) ** 2 - 1) < 0.12) & (v < 0.45)
        stem_ = ((np.abs(u - 0.32) < 0.015) | (np.abs(u - 0.68) < 0.015)) & (v > 0.42) & (v < 0.9)
        xx = ((np.abs((u - 0.5) - (v - 0.5)) < 0.03) | (np.abs((u - 0.5) + (v - 0.5)) < 0.03)) & (np.abs(u - 0.5) < 0.4) & (np.abs(v - 0.5) < 0.4)
        col = np.where((cap | stem_)[..., None], lin((50, 50, 80)), base)
        return np.where(xx[..., None], lin((200, 20, 20)), col)
    sheet(30, 26, 130, 106, -0.06, house_sketch)

    # 2: map with a dotted path
    def map_tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        base = paper_tex((230, 214, 170), seed=25)(ctx)
        land = fbm(X * 0.04, Y * 0.04, 3, seed=26) > 0.0
        col = np.where(land[..., None], base * np.array((0.85, 0.95, 0.8)), base * np.array((0.8, 0.9, 1.05)))
        path = (np.abs(Y - (60 + 18 * np.sin(X * 0.06))) < 1.6) & (np.sin(X * 0.9) > 0)
        return np.where(path[..., None], lin((160, 30, 30)), col)
    sheet(150, 22, 270, 110, 0.05, map_tex)

    # 3: note "PLAN #47"
    note = textured_text((40, 40, 70), w, h, [(92, 152, "PLAN #47", 17, "mm"), (92, 172, "steal flowers", 11, "mm")], paper_tex((250, 238, 150), seed=27))
    sheet(40, 126, 146, 184, 0.04, note)
    # 4: little sketch of a sword
    def sword_tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        base = paper_tex(seed=28)(ctx)
        blade = (np.abs(X - Y * 0.9 - 32) < 2.0) & (X > 180) & (X < 250)
        return np.where(blade[..., None], lin((50, 50, 80)), base)
    sheet(168, 124, 268, 186, -0.05, sword_tex)
    pins = [(80, 30), (210, 26), (92, 130), (218, 128)]
    for x, y in pins:
        pin(c, x, y, (200, 40, 40) if x < 150 else (40, 90, 200))
    # red string between the pins
    for a, b in ((0, 1), (1, 3), (0, 2), (2, 3)):
        (x0, y0), (x1, y1) = pins[a], pins[b]
        mid = ((x0 + x1) / 2, (y0 + y1) / 2 + 6)
        c.tube([(x0, y0, 15), (mid[0], mid[1], 15), (x1, y1, 15)], 1.1, Mat((210, 30, 30), spec=0.3))
    return c.render(outline=2.2, inner=1.0, inner_alpha=0.45, shadow_len=14)


def prop_wanted(w=150, h=200):
    """WANTED poster of the red mushroom (you!)."""
    c = Canvas(w, h, ss=2)
    items = [(w / 2, 24, "WANTED", 26, "mm"), (w / 2, h - 30, "100 COINS", 16, "mm")]
    base = paper_tex((226, 204, 160), seed=31)

    def tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        col = textured_text((60, 30, 20), w, h, items, base)(ctx)
        # burnt / aged edges
        edge = np.minimum(np.minimum(X, w - X), np.minimum(Y, h - Y))
        col = col * (0.55 + 0.45 * smoothstep(0, 14, edge + 4 * fbm(X * 0.1, Y * 0.1, 2, seed=32)))[..., None]
        # portrait frame + red mushroom face
        u, v = (X - w / 2) / 50.0, (Y - 92) / 50.0
        frame = (np.abs(u) < 1) & (np.abs(v) < 1)
        col = np.where(frame[..., None], col * 0.92, col)
        cap = ((u / 0.8) ** 2 + ((v + 0.05) / 0.55) ** 2 < 1) & (v < 0.0)
        face = (np.abs(u) < 0.36) & (v >= 0.0) & (v < 0.7)
        col = np.where(face[..., None], lin((236, 214, 176)), col)
        col = np.where(cap[..., None], lin((200, 36, 36)), col)
        dots = cap & ((np.hypot(u + 0.35, v + 0.3) < 0.13) | (np.hypot(u - 0.3, v + 0.35) < 0.15) | (np.hypot(u, v + 0.45) < 0.08))
        col = np.where(dots[..., None], lin((240, 230, 210)), col)
        eyes = (np.abs(v - 0.25) < 0.05) & ((np.abs(u - 0.14) < 0.05) | (np.abs(u + 0.14) < 0.05))
        mouth = (np.abs(v - 0.48 + 0.08 * (u / 0.2) ** 2) < 0.03) & (np.abs(u) < 0.18)
        col = np.where((eyes | mouth)[..., None], lin((30, 20, 16)), col)
        return col
    poly = [(4, 2), (w - 2, 6), (w - 6, h - 2), (2, h - 6)]
    face_front(c, poly, 4, Mat((226, 204, 160), spec=0.08), bevel=1.5, height=0.8, tex=tex,
               zfn=lambda X, Y: 2.5 * smoothstep(h * 0.75, h, Y) * (np.sin(X * 0.08) * 0.5 + 0.5))
    pin(c, w / 2, 8, (60, 60, 60))
    pin(c, w - 12, h - 14, (60, 60, 60))
    return c.render(outline=2.2, inner=1.0, inner_alpha=0.45, shadow_len=14)


def prop_sign(w=220, h=150, text="SHOP"):
    """Hanging wooden sign on two chains."""
    c = Canvas(w, h, ss=2)
    wood = Mat((150, 98, 52), spec=0.45, shin=36, env=0.5)
    bx0, by0, bx1, by1 = 10, 50, w - 10, h - 8
    tex = textured_text((250, 226, 150), w, h, [(w / 2, (by0 + by1) / 2 + 2, text, 46, "mm")], plank_grain(wood.col, seed=33))
    face_front(c, rect(bx0, by0, bx1, by1), 6, wood, bevel=6, height=5, tex=tex,
               zfn=lambda X, Y: -1.2 * text_mask(w, h, [(w / 2, (by0 + by1) / 2 + 2, text, 46, "mm")], 1)[
                   np.clip(Y.astype(int), 0, h - 1), np.clip(X.astype(int), 0, w - 1)])
    for x in (36, w - 36):
        for k in range(6):
            y = 4 + k * 8
            ring_tube(c, x, y + 4, 3.6, 10, 1.3, DARK_STEEL, n=16)
        c.sphere((x, by0 + 4, 14), 4, BRASS)
    # tiny painted mushroom left of the text
    c.ellipsoid((34, by0 + 30, 15), (12, 9, 4), Mat((210, 40, 40), spec=0.6, shin=40), clip=lambda ctx: ctx["v"] < 0.15)
    c.tube([(34, by0 + 30, 13), (34, by0 + 44, 13)], 4.5, Mat((238, 222, 190), spec=0.3))
    return c.render(outline=2.5, inner=1.2, inner_alpha=0.45, shadow_len=16)


def prop_lantern(h=170):
    """Hanging lantern (lit): chain, brass cage, glowing glass."""
    w = 70
    c = Canvas(w, h, ss=2)
    cx = w / 2
    for k in range(int((h - 100) / 9)):
        ring_tube(c, cx, 4 + k * 9, 3.2, 10, 1.2, DARK_STEEL, n=16)
    yt = h - 100
    c.ellipsoid((cx, yt + 12, 10), (22, 10, 10), DARK_STEEL, clip=lambda ctx: ctx["v"] < 0.1)
    ring_tube(c, cx, yt + 2, 5, 12, 1.6, BRASS, n=18)
    glow = Mat((255, 220, 140), emit=lin((255, 200, 110)) * 1.7, spec=1.0, shin=80)
    c.tube([(cx, yt + 14, 8), (cx, yt + 44, 8), (cx, yt + 74, 8)], [18, 20, 18], glow, flat=0.8)
    c.ellipsoid((cx, yt + 44, 14), (5, 12, 4), Mat((255, 250, 220), emit=lin((255, 240, 200)) * 3.0))
    for dx in (-19, -7, 7, 19):
        zz = 8 + math.sqrt(max(0.0, 21 ** 2 - dx ** 2)) * 0.9 + 2
        c.tube([(cx + dx * 0.9, yt + 14, zz), (cx + dx * 1.05, yt + 44, zz + 1), (cx + dx * 0.9, yt + 74, zz)], 1.8, BRASS)
    for yy in (yt + 16, yt + 72):
        c.ellipsoid((cx, yy, 12), (21, 3.5, 16), BRASS)
    c.ellipsoid((cx, yt + 78, 10), (22, 6, 8), DARK_STEEL)
    c.ellipsoid((cx, yt + 86, 10), (8, 5, 6), BRASS)
    return c.render(outline=2.2, inner=1.0, inner_alpha=0.45, shadow_len=10)


def model_shield(c, xf, colour=(40, 80, 160)):
    r = 34
    paint = Mat(colour, spec=0.4, shin=30)
    c.ellipsoid(xf.p(0, 0, 2), (xf.r(r), xf.r(r), xf.r(8)), paint,
                tex=lambda ctx: lin(colour) * (0.85 + 0.25 * ((np.abs(ctx["u"]) < 0.12) | (np.abs(ctx["v"]) < 0.12)))[..., None] *
                (0.9 + 0.15 * (fbm(ctx["X"] * 0.1, ctx["Y"] * 0.1, 2) * 0.5 + 0.5))[..., None])
    pts = [xf.p(math.cos(a) * r, math.sin(a) * r, 6) for a in np.linspace(0, 2 * math.pi, 48)]
    c.tube(pts, xf.r(3.2), DARK_STEEL)
    c.sphere(xf.p(0, 0, 9), xf.r(9), STEEL)
    for a in np.linspace(0, 2 * math.pi, 9)[:-1]:
        c.sphere(xf.p(math.cos(a) * (r - 7), math.sin(a) * (r - 7), 9), xf.r(2.2), BRASS)


def price_tag(c, x, y, txt):
    tag = textured_text((40, 30, 20), 400, 400, [(x, y + 9, txt, 12, "mm")], paper_tex((240, 228, 196), seed=7))
    face_front(c, rect(x - 17, y, x + 17, y + 18), 16, Mat((240, 228, 196), spec=0.1), bevel=1, height=0.5, tex=tag)
    c.tube([(x, y, 16), (x - 4, y - 10, 15)], 0.8, Mat((200, 190, 160)))


def prop_weapon_rack(w=340, h=270):
    """Shop wall: a rack with a sword, a bow and a shield for sale."""
    c = Canvas(w, h, ss=2)
    wood = Mat((120, 76, 42), spec=0.4, shin=30, env=0.4)
    face_front(c, rect(8, 8, w - 8, h - 8), 4, wood, bevel=5, height=4, tex=plank_grain(wood.col, seed=41, along_x=False))
    for y in (16, h - 26):
        face_front(c, rect(2, y, w - 2, y + 18), 8, wood.but(col=np.asarray(wood.col) * 0.8), bevel=3, height=3, tex=plank_grain(wood.col, seed=42))
    for x, y in ((48, 70), (92, 70), (150, 50), (150, 240)):
        c.tube([(x, y, 10), (x, y, 24)], 4.0, WOOD_DARK)
        c.sphere((x, y, 25), 5, WOOD_DARK)
    model_sword(c, Xf(70, 252, -math.pi / 2, 1.85, oz=14))
    model_bow(c, Xf(112, 34, 0.0, 1.7, oz=14))
    model_shield(c, Xf(272, 128, 0.0, 1.3, oz=14), (170, 40, 40))
    price_tag(c, 34, 150, "60")
    price_tag(c, 196, 200, "120")
    price_tag(c, 300, 196, "90")
    return c.render(outline=2.5, inner=1.2, inner_alpha=0.45, shadow_len=18)


def seed_packet(c, x, y, colour, z=16, w=26, h=36):
    def tex(ctx):
        X, Y = ctx["X"], ctx["Y"]
        base = paper_tex((236, 222, 186), seed=int(x))(ctx)
        top = Y < y - h + 8
        base = np.where(top[..., None], base * 0.85, base)
        fl = np.hypot(X - x, Y - (y - h * 0.45)) < w * 0.26
        ring = (np.hypot(X - x, Y - (y - h * 0.45)) < w * 0.34) & ~fl
        base = np.where(ring[..., None], lin(colour), base)
        base = np.where(fl[..., None], lin((250, 210, 60)), base)
        st_ = (np.abs(X - x) < 1.2) & (Y > y - h * 0.45 + w * 0.3)
        return np.where(st_[..., None], lin((60, 130, 50)), base)
    face_front(c, rect(x - w / 2, y - h, x + w / 2, y), z, Mat((236, 222, 186), spec=0.15), bevel=1.5, height=1.5, tex=tex)


def potted_flower(c, x, yb, z, colour, rng, size=1.0):
    pot = Mat((190, 96, 58), spec=0.25, shin=20)
    c.tube([(x, yb - 2, z), (x, yb - 24 * size, z)], [10 * size, 13 * size], pot, tex=terracotta(int(x)))
    c.tube([(x, yb - 22 * size, z + 1), (x, yb - 27 * size, z + 1)], 14 * size, pot, tex=terracotta(int(x) + 1))
    for k in range(3):
        dx = (k - 1) * 9 * size + rng.uniform(-2, 2)
        top = (x + dx, yb - (46 + rng.uniform(0, 16)) * size, z + 6)
        c.tube([(x + dx * 0.3, yb - 26 * size, z + 3), top], 1.6, STEM)
        c.ellipsoid((x + dx * 0.6 + 5, yb - 36 * size, z + 5), (6 * size, 3 * size, 2), LEAF.but(col=(70, 140, 60)), rot=-0.5)
        pal = FLOWER_COLOURS[colour]
        for p in range(5):
            a = p * 2 * math.pi / 5 + rng.uniform(0, 0.3)
            c.ellipsoid((top[0] + math.cos(a) * 5 * size, top[1] + math.sin(a) * 4 * size, top[2] + 2), (5 * size, 4 * size, 2.5),
                        Mat(pal["petal"], spec=0.4, shin=30, trans=0.4))
        c.sphere((top[0], top[1], top[2] + 5), 2.8 * size, Mat((250, 210, 60), spec=0.6))


def trophy(c, x, yb, z, s=1.0):
    gold = BRASS.but(col=(236, 184, 60))
    c.tube([(x, yb - 2, z), (x, yb - 10 * s, z)], 14 * s, WOOD_DARK)
    c.tube([(x, yb - 10 * s, z + 1), (x, yb - 22 * s, z + 1)], [4 * s, 3 * s], gold)
    c.ellipsoid((x, yb - 36 * s, z + 2), (15 * s, 15 * s, 10 * s), gold, clip=lambda ctx: ctx["v"] > -0.25)
    for e in (-1, 1):
        ring_tube(c, x + e * 16 * s, yb - 40 * s, 7 * s, z + 4, 2.0 * s, gold, n=20)


def coin_stack(c, x, yb, z, n, r=8):
    gold = BRASS.but(col=(240, 196, 70))
    for k in range(n):
        c.ellipsoid((x + (k % 2) * 1.2, yb - 3 - k * 3.4, z + 1), (r, 3, r * 0.6), gold)


def prop_cobweb(w=220, h=180, flip=False):
    """Corner cobweb (straight-alpha RGBA, no lighting needed)."""
    s = 2
    img = Image.new("L", (w * s, h * s), 0)
    d = ImageDraw.Draw(img)
    spokes = [math.radians(a) for a in (2, 18, 34, 50, 66, 82, 88)]
    ox, oy = 0, 0
    for ring in range(1, 8):
        r = ring * 26 * s * (1 + 0.04 * ring)
        pts = []
        for k, a in enumerate(spokes):
            rr = r * (0.92 + 0.08 * ((k * 7 + ring * 3) % 5) / 4)
            pts.append((ox + math.cos(a) * rr, oy + math.sin(a) * rr))
        for (x0, y0), (x1, y1) in zip(pts[:-1], pts[1:]):
            mx, my = (x0 + x1) / 2, (y0 + y1) / 2
            sag = 0.12
            cx_, cy_ = mx - (mx - ox) * sag, my - (my - oy) * sag
            seg = [(x0 + (cx_ - x0) * t * 2, y0 + (cy_ - y0) * t * 2) if t < 0.5 else (cx_ + (x1 - cx_) * (t - 0.5) * 2, cy_ + (y1 - cy_) * (t - 0.5) * 2) for t in np.linspace(0, 1, 9)]
            d.line(seg, fill=150, width=s)
    for a in spokes:
        d.line([(ox, oy), (ox + math.cos(a) * w * 1.2 * s, oy + math.sin(a) * w * 1.2 * s)], fill=190, width=s)
    a = np.asarray(img.resize((w, h), Image.LANCZOS)).astype(np.float32) / 255.0
    X, Y = _grid(w, h)
    a = a * np.clip(1 - np.hypot(X / w, Y / h) * 0.9, 0, 1)
    arr = np.zeros((h, w, 4), np.float32)
    arr[..., :3] = 0.92
    arr[..., 3] = a * 0.85
    out = Image.fromarray((arr * 255).astype(np.uint8), "RGBA")
    return out.transpose(Image.FLIP_LEFT_RIGHT) if flip else out


# --- room composition -----------------------------------------------------------

def _np_rgba(img):
    return np.asarray(img).astype(np.float32) / 255.0


class Room:
    """A room background being composed: float sRGB array + helpers."""

    def __init__(self, style):
        self.style = style
        self.canvas = finish_rgb(render_room_base(style))
        self.windows = []      # (glass mask full-size, view box) for the night overlay + sunbeams
        self.fire = None       # fire box centre (2x px)

    def shadow(self, img, x, y, dx=12, dy=12, blur=9, strength=0.35):
        a = _np_rgba(img)[..., 3]
        H, W = a.shape
        pad = int(blur * 3 + max(abs(dx), abs(dy)))
        big = np.zeros((H + 2 * pad, W + 2 * pad), np.float32)
        big[pad:pad + H, pad:pad + W] = a
        sh = ndimage.gaussian_filter(ndimage.shift(big, (dy, dx), order=1), blur) * strength
        x0, y0 = int(x) - pad, int(y) - pad
        arr = np.asarray(self.canvas).astype(np.float32)
        ys0, xs0 = max(0, y0), max(0, x0)
        ys1, xs1 = min(ROOM_H, y0 + big.shape[0]), min(ROOM_W, x0 + big.shape[1])
        if ys1 <= ys0 or xs1 <= xs0:
            return
        sub = sh[ys0 - y0:ys1 - y0, xs0 - x0:xs1 - x0]
        arr[ys0:ys1, xs0:xs1, :3] *= (1 - sub)[..., None]
        self.canvas = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")

    def put(self, img, x, y, shadow=True, **kw):
        x, y = int(round(x)), int(round(y))
        if shadow:
            self.shadow(img, x, y, **kw)
        self.canvas.alpha_composite(img, dest=(x, y)) if x >= 0 and y >= 0 else self._put_clipped(img, x, y)

    def _put_clipped(self, img, x, y):
        cx0, cy0 = max(0, -x), max(0, -y)
        self.canvas.alpha_composite(img.crop((cx0, cy0, img.width, img.height)), dest=(x + cx0, y + cy0))

    def window(self, cx, cy, r, curtain_col, seed=0, frame_col=(132, 86, 48)):
        img, glass, (vx0, vy0, vx1, vy1) = prop_window(r, curtain_col, seed, frame_col)
        x0, y0 = int(cx - img.width / 2), int(cy - (r + 34))
        view = window_view(img.width, img.height, False, seed)
        va = np.zeros((img.height, img.width, 4), np.float32)
        va[..., :3] = to_srgb(np.clip(view, 0, None))
        va[..., 3] = glass
        self.canvas.alpha_composite(Image.fromarray((np.clip(va, 0, 1) * 255).astype(np.uint8), "RGBA"), dest=(x0, y0))
        self.put(img, x0, y0, dx=10, dy=12, blur=8, strength=0.4)
        self.windows.append((x0, y0, img.width, img.height, glass, seed))

    def floor_shadow(self, x0, x1, y, depth=30, strength=0.45):
        """Contact shadow on the floor in front of something standing on the wall line."""
        arr = np.asarray(self.canvas).astype(np.float32)
        X, Y = _grid(ROOM_W, ROOM_H)
        m = smoothstep(x0 - 20, x0 + 10, X) * smoothstep(x1 + 40, x1 + 6, X) * np.exp(-np.clip(Y - y, 0, None) / depth) * (Y >= y)
        arr[..., :3] *= (1 - strength * m)[..., None]
        self.canvas = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")

    def doorway(self):
        """Exit gap in the bottom wall (bottom centre): dark threshold + door posts + light spill."""
        arr = np.asarray(self.canvas).astype(np.float32) / 255.0
        X, Y = _grid(ROOM_W, ROOM_H)
        x0, x1, y0 = 830, 1090, 1016
        inside = (X > x0) & (X < x1) & (Y > y0)
        t = smoothstep(y0, ROOM_H, Y)
        dark = mix(np.array((0.16, 0.11, 0.08)), np.array((0.30, 0.36, 0.20)), t ** 1.5)
        arr[..., :3] = np.where(inside[..., None], dark, arr[..., :3])
        # threshold plank
        th = (X > x0 - 6) & (X < x1 + 6) & (Y > y0 - 10) & (Y <= y0 + 2)
        arr[..., :3] = np.where(th[..., None], np.array((0.42, 0.28, 0.16)) * (0.9 + 0.1 * np.sin(X * 0.05))[..., None], arr[..., :3])
        edge = (np.abs(Y - (y0 - 10)) < 1.5) & (X > x0 - 6) & (X < x1 + 6)
        arr[..., :3] = np.where(edge[..., None], np.array((0.07, 0.04, 0.02)), arr[..., :3])
        # posts
        for px in (x0 - 18, x1):
            post = (X > px) & (X < px + 18) & (Y > y0 - 30)
            sh = 0.75 + 0.35 * np.sin((X - px) / 18 * math.pi)
            arr[..., :3] = np.where(post[..., None], np.array((0.40, 0.26, 0.15)) * sh[..., None], arr[..., :3])
        # light spilling in from outside (day)
        self.canvas = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGBA")

    def overlays(self, name):
        """Night window views (shown by darkness), sunbeams (day, additive) and the fire glow."""
        out = {}
        # night windows: one full-room sized layer is wasteful, so crop to the windows' bounding box
        xs = [w[0] for w in self.windows] + [w[0] + w[2] for w in self.windows]
        ys = [w[1] for w in self.windows] + [w[1] + w[3] for w in self.windows]
        if self.windows:
            bx0, by0, bx1, by1 = min(xs), min(ys), max(xs), max(ys)
            layer = np.zeros((by1 - by0, bx1 - bx0, 4), np.float32)
            for (x0, y0, w, h, glass, seed) in self.windows:
                view = to_srgb(np.clip(window_view(w, h, True, seed), 0, None))
                sl = (slice(y0 - by0, y0 - by0 + h), slice(x0 - bx0, x0 - bx0 + w))
                layer[sl][..., :3] = np.where(glass[..., None] > 0, view, layer[sl][..., :3])
                layer[sl][..., 3] = np.maximum(layer[sl][..., 3], glass)
            out["window_night"] = (Image.fromarray((np.clip(layer, 0, 1) * 255).astype(np.uint8), "RGBA"), (bx0, by0))
            # sunbeams: light shafts from each window falling down-right onto the floor
            X, Y = _grid(ROOM_W, ROOM_H)
            beam = np.zeros((ROOM_H, ROOM_W), np.float32)
            for (x0, y0, w, h, glass, seed) in self.windows:
                gy, gx = np.nonzero(glass > 0.5)
                cx, cy = x0 + gx.mean(), y0 + gy.mean()
                r = (gx.max() - gx.min()) / 2
                for t in np.linspace(0, 1, 60):
                    px, py = cx + t * 260, cy + t * 520
                    fall = (1 - t) ** 0.7 * 0.5 + 0.5 * smoothstep(0.55, 0.9, t) * (1 - t) * 2
                    d = np.hypot(X - px, (Y - py) * (1.0 if t < 0.6 else 1.8))
                    beam = np.maximum(beam, (d < r * (1 + 0.25 * t)) * (0.10 + 0.06 * t) * fall)
                # the bright patch where the window shape lands on the floor
                fx, fy = cx + 300, max(cy + 560, WALL_Y + 220)
                d = np.hypot((X - fx) / (r * 1.25), (Y - fy) / (r * 0.6))
                patch = (d < 1).astype(np.float32)
                bars = (np.abs(X - fx) < 4) | (np.abs(Y - fy) < 3)
                beam = np.maximum(beam, patch * np.where(bars, 0.08, 0.32))
            beam = ndimage.gaussian_filter(beam, 6)
            nz = np.nonzero(beam > 0.004)
            by0_, by1_, bx0_, bx1_ = nz[0].min(), nz[0].max() + 1, nz[1].min(), nz[1].max() + 1
            arr = np.zeros((by1_ - by0_, bx1_ - bx0_, 4), np.float32)
            arr[..., :3] = np.array((1.0, 0.86, 0.58))
            arr[..., 3] = np.clip(beam[by0_:by1_, bx0_:bx1_], 0, 1)
            out["sunbeam"] = (Image.fromarray((arr * 255 + 0.5).astype(np.uint8), "RGBA"), (int(bx0_), int(by0_)))
        return out


def items_jars(c, rng, yb):
    jar(c, 40, yb, 16, 46, 15, (230, 150, 40))
    jar(c, 78, yb, 16, 36, 13, (180, 30, 40), lid=(90, 120, 60))
    book_row(c, 102, 160, yb, 14, rng, 50)
    jar(c, 186, yb, 16, 40, 14, (120, 170, 60), lid=(200, 170, 60))
    potted_flower(c, 220, yb, 16, "red", rng, 0.8)


def items_trophies(c, rng, yb):
    trophy(c, 46, yb, 16, 1.1)
    jar(c, 100, yb, 16, 44, 14, (200, 40, 40), lid=(40, 70, 150))  # stolen red flowers
    coin_stack(c, 140, yb, 16, 6)
    coin_stack(c, 160, yb, 16, 9)
    c.ellipsoid((206, yb - 12, 18), (20, 14, 10), Mat((40, 80, 200), spec=0.6, shin=40), clip=lambda ctx: ctx["v"] < 0.2)
    c.tube([(206, yb - 10, 16), (206, yb - 2, 16)], 7, Mat((220, 214, 200), spec=0.3))


def items_shop_jars_l(c, rng, yb):
    cols = [(230, 150, 40), (180, 30, 40), (120, 170, 60), (240, 210, 80), (110, 60, 150)]
    for k in range(5):
        jar(c, 28 + k * 38, yb, 16, 34 + (k % 3) * 6, 13, cols[k], lid=[(196, 60, 50), (90, 120, 60), (200, 170, 60)][k % 3])


def items_shop_jars_r(c, rng, yb):
    cols = [(40, 90, 170), (230, 150, 40), (180, 30, 40), (120, 170, 60)]
    for k in range(4):
        jar(c, 30 + k * 38, yb, 16, 40 - (k % 2) * 6, 13, cols[k], lid=[(200, 170, 60), (196, 60, 50), (90, 120, 60)][k % 3])
    coin_stack(c, 184, yb, 16, 7)


def items_shop_back_low(c, rng, yb):
    x = 36
    for k, col in enumerate([(200, 40, 40), (40, 90, 200), (240, 200, 60), (200, 40, 40), (150, 80, 200), (40, 90, 200),
                             (240, 200, 60), (200, 40, 40), (40, 90, 200), (150, 80, 200), (200, 40, 40), (240, 200, 60)]):
        seed_packet(c, x + k * 31 + (k // 4) * 24, yb, col)
    book_row(c, 470, 600, yb, 14, rng, 46)


def items_flowers(c, rng, yb):
    for k, (x, col) in enumerate(((40, "red"), (100, "blue"), (160, "gold"), (222, "red"), (284, "blue"))):
        potted_flower(c, x, yb, 16, col, rng, 0.95)


def build_rooms():
    rugs = {}
    # ---------------- red house ----------------
    r = Room("red")
    shelf = prop_shelf(260, items_jars, seed=3)
    r.put(shelf, 130, 236)
    r.window(560, 262, 90, (190, 40, 46), seed=1)
    fp, fire = prop_fireplace("red")
    r.floor_shadow(800, 1120, WALL_Y + 20, 26, 0.35)
    r.put(fp, 960 - fp.width // 2, WALL_Y + 34 - fp.height, dx=14, dy=6, blur=10, strength=0.4)
    r.fire = (960 - fp.width // 2 + fire[0], WALL_Y + 34 - fp.height + fire[1])
    cl = prop_clock(40)
    r.put(cl, 1190 - cl.width // 2, 168)
    pt = prop_painting(180, 136, "landscape", seed=4)
    r.put(pt, 1310, 182)
    bc = prop_bookcase(250, 330, seed=5)
    r.floor_shadow(1630, 1880, WALL_Y + 8, 22, 0.35)
    r.put(bc, 1640, WALL_Y + 12 - bc.height, dx=14, dy=4, blur=10, strength=0.4)
    rug = prop_rug("braided", 700, 270, seed=6)
    r.put(rug, 960 - 350, 770 - 135, shadow=False)
    mat = prop_doormat(250, 70)
    r.put(mat, 960 - 125, 930, shadow=False)
    r.doorway()
    rooms = {"house_red": r}
    # ---------------- blue house ----------------
    b = Room("blue")
    wp = prop_wanted(150, 200)
    b.put(wp, 230, 230)
    cb = prop_corkboard(300, 200)
    b.put(cb, 520, 170)
    fp, fire = prop_fireplace("blue")
    b.floor_shadow(800, 1120, WALL_Y + 20, 26, 0.35)
    b.put(fp, 960 - fp.width // 2, WALL_Y + 34 - fp.height, dx=14, dy=6, blur=10, strength=0.4)
    b.fire = (960 - fp.width // 2 + fire[0], WALL_Y + 34 - fp.height + fire[1])
    b.window(1420, 268, 90, (40, 60, 150), seed=2, frame_col=(84, 60, 48))
    tsh = prop_shelf(250, items_trophies, seed=7, wood_col=(84, 60, 48))
    b.put(tsh, 1640, 200)
    rug = prop_rug("target", 640, 250, seed=8)
    b.put(rug, 960 - 320, 770 - 125, shadow=False)
    for flip, x in ((False, 0), (True, ROOM_W - 220)):
        b.canvas.alpha_composite(prop_cobweb(220, 180, flip), dest=(x, BEAM_Y[1]))
    b.canvas.alpha_composite(prop_cobweb(160, 130, False), dest=(1240, WALL_Y - 130 - 120))
    b.doorway()
    rooms["house_blue"] = b
    # ---------------- shop ----------------
    s = Room("shop")
    s.put(prop_shelf(300, items_flowers, seed=9, h=110), 120, 262)
    s.put(prop_shelf(220, items_shop_jars_l, seed=10, h=110), 636, 150)
    s.put(prop_shelf(220, items_shop_jars_r, seed=13, h=110), 1064, 150)
    s.put(prop_shelf(640, items_shop_back_low, seed=11, h=100), 640, 236)
    sign = prop_sign(220, 130, "SHOP")
    s.put(sign, 960 - sign.width // 2, BEAM_Y[1] - 4, dx=10, dy=10, blur=7, strength=0.35)
    rack = prop_weapon_rack(340, 270)
    s.put(rack, 1320, 170)
    s.window(1790, 284, 66, (60, 130, 70), seed=3)
    for x in (520, 1290):
        ln = prop_lantern(170)
        s.put(ln, x - ln.width // 2, BEAM_Y[1] - 8, dx=12, dy=14, blur=8, strength=0.3)
    rug = prop_rug("runner", 220, 420, seed=12)
    s.put(rug, 960 - 110, 600, shadow=False)
    s.doorway()
    rooms["shop"] = s
    layout = {}
    for name, room in rooms.items():
        save(room.canvas.convert("RGB").convert("RGBA"), f"interiors/hd/{name}.png")
        for key, (img, pos) in room.overlays(name).items():
            save(img, f"interiors/hd/{name}_{key}.png")
            layout[f"{name}_{key}"] = pos
        if room.fire:
            layout[f"{name}_fire"] = room.fire
    save(fire_frames(8, 120, 120, seed=1), "interiors/hd/fire_strip.png")
    save(fire_frames(8, 120, 120, seed=2, palette="cold"), "interiors/hd/fire_strip_green.png")
    save(soft_glow(256, 256), "interiors/hd/glow.png")
    for k, v in layout.items():
        print("layout", k, tuple(int(round(t)) for t in v))
    return layout


# =============================================================================
# Main
# =============================================================================

PREVIEW = False
GROUPS = {
    "soil": lambda: build_soil(),
    "plants": lambda: build_plants(),
    "items": lambda: build_items(),
    "furniture": lambda: build_furniture(),
    "rooms": lambda: build_rooms(),
}

if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    PREVIEW = "--preview" in sys.argv
    if PREVIEW:
        os.makedirs(PREVIEW_DIR, exist_ok=True)
    np.seterr(invalid="ignore")
    for name, fn in GROUPS.items():
        if not args or name in args:
            fn()
