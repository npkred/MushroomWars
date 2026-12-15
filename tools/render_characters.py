#!/usr/bin/env python3
"""Render the "pre-rendered 3D" mushroom characters with their cartoon faces.

    python3 tools/render_characters.py                 # every sheet
    python3 tools/render_characters.py --only player   # one character
    python3 tools/render_characters.py --preview DIR   # also write big preview PNGs

Each character is a small signed-distance-field (SDF) model: a stem body (head +
torso, fibrous), a mushroom cap with raised spots, pores and shaded gills, and
little rubbery limbs. It is ray-marched per pixel with numpy (orthographic camera,
a few degrees above eye level) and lit by the shared v0.6 sun: a warm key light
from the upper left, a cool sky fill from above, a subtle rim light from the back
right, soft shadows, ambient occlusion, specular highlights and a warm
subsurface glow on the cap. Then a thin near-black outline and depth-edge ink
lines are added.

The face (v0.9 "Shroom Feud" style, our own: big white eyes with a dark pupil and
a shine, thick brows that carry the emotion, small varied mouths, rosy cheeks; the
neighbor's trademark is his bushy mustache) is painted with PIL into a texture
and wrapped around the head, so it follows the head's curvature, shadows and
lighting. See "Faces" below; docs/swarm/v09-id.md has the style notes.

Output (all at 2x, shown at scale 0.5 in Godot), one row of frames per sheet:
  assets/sprites/characters/hd/{player,buddy,neighbor,helper_red,helper_blue,shopkeeper}.png
      (buddy = v0.9 co-op player 2: the hero's body, yellow-orange cap, own face)
      FRAME_W x FRAME_H = 160 x 144, feet (anchor) at (80, 140)
  assets/sprites/characters/hd/boss_mega_blue.png
  assets/sprites/characters/hd/boss_mega_mold.png   (v0.10: the boss variant, same layout)
      352 x 320 frames, feet (anchor) at (176, 314)
Frame order (same in every sheet, see FRAMES and docs/swarm/a1-characters.md):
  0 idle_a  1 idle_b  2-5 walk  6 windup  7 strike  8 hurt  9 ko  10 roll
  (boss: 0-1 idle, 2-5 walk, 6 windup, 7 slam, 8 hurt, 9 ko; no roll)
v0.7 (V1 village): villager sheets (VILLAGERS below) with hats, other cap
shades and their own faces; same 11-frame layout, but frame 6 is a
CHEER (arms up, laughing) and frame 7 an AIM (arms forward, for militia guns):
  assets/sprites/characters/hd/villager_{red,blue}_<n>.png
Plus single big menu renders (3x the sheet resolution, 480 x 432, feet at (240, 420)):
  assets/sprites/characters/hd/portrait_{player,neighbor,buddy,player_strike,neighbor_windup}.png

Deterministic (fixed seeds, no time-based input): reruns give identical PNGs.
Needs Python 3, numpy, scipy, pillow. About a minute on 4 cores.
"""
import argparse
import math
import os
import sys
from multiprocessing import Pool

# One BLAS thread per worker process (the pool already uses every core).
for _var in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ.setdefault(_var, "1")

import numpy as np  # noqa: E402
from PIL import Image, ImageChops, ImageDraw, ImageFilter  # noqa: E402
from scipy import ndimage as ndi  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT_DIR = os.path.join(ROOT, "assets/sprites/characters/hd")

# --- Sheet layout ------------------------------------------------------------
FRAMES = ["idle_a", "idle_b", "walk_0", "walk_1", "walk_2", "walk_3",
          "windup", "strike", "hurt", "ko", "roll"]
FRAME_W, FRAME_H = 160, 144
ANCHOR_X, ANCHOR_Y = 80, 140          # feet, in frame pixels
BOSS_SCALE = 2.2
BOSS_FRAME_W, BOSS_FRAME_H = 352, 320
BOSS_ANCHOR_X, BOSS_ANCHOR_Y = 176, 314
BOSS_FRAMES = ["idle_a", "idle_b", "walk_0", "walk_1", "walk_2", "walk_3",
               "windup", "slam", "hurt", "ko"]

SUPERSAMPLE = 3                       # rays per pixel (per axis)

# --- Shared light rig (docs/swarm/BRIEF.md) ---------------------------------
# View space: x right, y up, z toward the viewer.
KEY_DIR_VIEW = np.array([-0.45, 0.75, 0.5])
KEY_COL = np.array([1.0, 0.96, 0.88])
SKY_COL = np.array([0.55, 0.65, 0.85])
SKY_AMOUNT = 0.42
RIM_DIR_VIEW = np.array([0.75, 0.35, -0.55])
RIM_COL = np.array([1.0, 0.93, 0.82])
GROUND_COL = np.array([0.42, 0.55, 0.25])
CAM_ELEVATION = math.radians(9.0)    # camera looks down a little
OUTLINE_PX = 2.6                     # silhouette outline, frame pixels (2x)
INNER_LINE_PX = 1.3                  # depth-edge lines inside the silhouette
INK = (18, 10, 6)                    # #120A06


def srgb_to_lin(c):
    c = np.asarray(c, dtype=np.float64) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def lin_to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def normalize(v):
    v = np.asarray(v, dtype=np.float64)
    return v / np.linalg.norm(v)


# =============================================================================
# Transforms
# =============================================================================

def rot_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]], dtype=np.float64)


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], dtype=np.float64)


def rot_z(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]], dtype=np.float64)


class Xf:
    """Rigid transform: p_parent = R @ p_local + t."""

    def __init__(self, R=None, t=(0.0, 0.0, 0.0)):
        self.R = np.eye(3) if R is None else np.asarray(R, dtype=np.float64)
        self.t = np.asarray(t, dtype=np.float64)

    def __mul__(self, other):
        return Xf(self.R @ other.R, self.R @ other.t + self.t)

    def apply(self, p):
        return np.asarray(p, dtype=np.float64) @ self.R.T + self.t

    def to_local(self, P):
        """World points (N,3) -> local points (N,3)."""
        return (P - self.t) @ self.R

    def dir_to_local(self, D):
        return D @ self.R


def T(x, y, z=0.0):
    return Xf(None, (x, y, z))


def R(m):
    return Xf(m)


# =============================================================================
# SDF primitives (vectorised over (N,3) arrays)
# =============================================================================

def rowdot(a, b):
    return np.einsum("ij,ij->i", a, b)


def sd_ellipsoid(p, r):
    """Approximate ellipsoid distance (Inigo Quilez), p in the ellipsoid's frame."""
    x = p[:, 0] / r[0]
    y = p[:, 1] / r[1]
    z = p[:, 2] / r[2]
    k0 = np.sqrt(x * x + y * y + z * z)
    x /= r[0]
    y /= r[1]
    z /= r[2]
    k1 = np.sqrt(x * x + y * y + z * z)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def sd_sphere(p, c, r):
    d = p - c
    return np.sqrt(rowdot(d, d)) - r


def sd_tapered_capsule(p, a, b, r1, r2):
    """Capsule from a (radius r1) to b (radius r2); near-exact for gentle tapers."""
    ba = b - a
    l2 = float(ba @ ba)
    pa = p - a
    h = np.clip((pa @ ba) / l2, 0.0, 1.0)
    d = pa - h[:, None] * ba
    return np.sqrt(rowdot(d, d)) - (r1 + (r2 - r1) * h)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


# =============================================================================
# Procedural noise (lattice + cubic spline lookup: smooth and deterministic)
# =============================================================================

class Noise3:
    def __init__(self, seed, size=40):
        rng = np.random.default_rng(seed)
        grid = rng.random((size, size, size))
        self.size = size
        self.grid = ndi.spline_filter(grid, order=3, mode="grid-wrap")

    def __call__(self, P, freq, offset=0.0):
        c = (np.asarray(P, dtype=np.float64) * freq + offset).T
        return ndi.map_coordinates(self.grid, c, order=3, mode="grid-wrap", prefilter=False)

    def fbm(self, P, freq, octaves=3, gain=0.5):
        total = np.zeros(len(P))
        amp, norm, f = 1.0, 0.0, freq
        for i in range(octaves):
            total += amp * (self(P, f, offset=i * 7.31) - 0.5)
            norm += amp
            amp *= gain
            f *= 2.03
        return total / norm


# =============================================================================
# Faces (v0.9 "Shroom Feud" style): big cartoon eyes (white, a big dark pupil
# with a shine), thick brows that carry the emotion, small varied mouths and
# rosy cheeks. Painted into a texture (u, v in -1..1) with PIL and wrapped on
# the head. Our own cartoon style: no meme faces.
# =============================================================================

FACE_TEX = 512           # final face texture size
FACE_SS = 4              # drawn at FACE_TEX * FACE_SS, then downsampled
C_INK = (18, 10, 6, 255)
C_TEETH = (250, 245, 228, 255)
C_TEETH_SHADE = (214, 200, 172, 255)
C_MOUTH = (110, 26, 30, 255)
C_MOUTH_DEEP = (58, 10, 14, 255)
C_TONGUE = (236, 110, 118, 255)
C_SCLERA = (253, 250, 242, 255)
C_PUPIL = (24, 15, 12, 255)
C_SHINE = (255, 255, 255, 255)
C_GOLD = (250, 200, 60, 255)
C_BLUSH = (238, 94, 82)
C_SWEAT = (150, 205, 245, 255)
C_VEIN = (215, 40, 40, 255)
C_STACHE = (52, 40, 58, 255)        # the neighbor's bushy mustache (his trademark)
C_STACHE_HI = (112, 98, 124, 255)
C_WHITE_HAIR = (240, 236, 228, 255)
C_WHITE_HAIR_SH = (186, 180, 172, 255)
C_FRECKLE = (200, 118, 74, 255)
C_NOSE = (236, 168, 140, 255)
C_RED_GLOW = (255, 56, 30, 255)


def bez(p0, p1, p2, p3, n=48):
    t = np.linspace(0.0, 1.0, n)[:, None]
    p0, p1, p2, p3 = (np.asarray(p, dtype=np.float64) for p in (p0, p1, p2, p3))
    return ((1 - t) ** 3) * p0 + 3 * ((1 - t) ** 2) * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3


def quad(p0, p1, p2, n=40):
    t = np.linspace(0.0, 1.0, n)[:, None]
    p0, p1, p2 = (np.asarray(p, dtype=np.float64) for p in (p0, p1, p2))
    return ((1 - t) ** 2) * p0 + 2 * (1 - t) * t * p1 + t * t * p2


def ellipse_pts(c, rx, ry, a0=0.0, a1=2 * math.pi, n=64, rot=0.0):
    a = np.linspace(a0, a1, n)
    x = rx * np.cos(a)
    y = ry * np.sin(a)
    cr, sr = math.cos(rot), math.sin(rot)
    return np.stack([c[0] + x * cr - y * sr, c[1] + x * sr + y * cr], axis=1)


def rrect(c, w, h, r=None, curve=0.0, n=14):
    """Rounded rectangle outline (centre c, size w x h), bent into a smile by
    `curve` (> 0: corners up, < 0: corners down)."""
    cx, cy = c
    r = min(w, h) * 0.45 if r is None else r
    pts = []
    corners = [(cx + w / 2 - r, cy + h / 2 - r, 0.0), (cx - w / 2 + r, cy + h / 2 - r, 0.5 * math.pi),
               (cx - w / 2 + r, cy - h / 2 + r, math.pi), (cx + w / 2 - r, cy - h / 2 + r, 1.5 * math.pi)]
    for x, y, a0 in corners:
        a = np.linspace(a0, a0 + 0.5 * math.pi, n)
        pts.append(np.stack([x + r * np.cos(a), y + r * np.sin(a)], axis=1))
    pts = np.concatenate(pts)
    pts[:, 1] += curve * ((pts[:, 0] - cx) / (w / 2)) ** 2
    return pts


class FaceCanvas:
    """Draws in face space (u right, v up, both -1..1) on a supersampled canvas."""

    def __init__(self):
        self.S = FACE_TEX * FACE_SS
        self.img = Image.new("RGBA", (self.S, self.S), (0, 0, 0, 0))
        self.spec = Image.new("L", (self.S, self.S), 0)
        self.blush = Image.new("L", (self.S, self.S), 0)
        self.glow = Image.new("L", (self.S, self.S), 0)
        self.dg = ImageDraw.Draw(self.glow)
        self.d = ImageDraw.Draw(self.img)
        self.ds = ImageDraw.Draw(self.spec)
        self.db = ImageDraw.Draw(self.blush)
        self._saved = []

    def px(self, pts):
        pts = np.atleast_2d(np.asarray(pts, dtype=np.float64))
        x = (pts[:, 0] + 1.0) * 0.5 * self.S
        y = (1.0 - pts[:, 1]) * 0.5 * self.S
        return [(float(a), float(b)) for a, b in zip(x, y)]

    def w(self, width):
        return width * 0.5 * self.S

    def poly(self, pts, color, spec=None):
        self.d.polygon(self.px(pts), fill=color)
        if spec is not None:
            self.ds.polygon(self.px(pts), fill=spec)

    def dot(self, c, r, color, spec=None, ry=None):
        ry = r if ry is None else ry
        x, y = self.px([c])[0]
        box = [x - self.w(r), y - self.w(ry), x + self.w(r), y + self.w(ry)]
        self.d.ellipse(box, fill=color)
        if spec is not None:
            self.ds.ellipse(box, fill=spec)

    def stroke(self, pts, w0, w1=None, wmid=None, color=C_INK, spec=70, caps=True):
        """Tapered brush stroke along a polyline (widths in face units)."""
        pts = np.asarray(pts, dtype=np.float64)
        n = len(pts)
        if n < 2:
            return
        w1 = w0 if w1 is None else w1
        s = np.linspace(0.0, 1.0, n)
        widths = w0 + (w1 - w0) * s
        if wmid is not None:
            widths = widths + (wmid - (w0 + w1) * 0.5) * np.sin(s * math.pi)
        tang = np.gradient(pts, axis=0)
        tang /= np.maximum(np.linalg.norm(tang, axis=1, keepdims=True), 1e-9)
        nrm = np.stack([-tang[:, 1], tang[:, 0]], axis=1)
        left = pts + nrm * widths[:, None] * 0.5
        right = pts - nrm * widths[:, None] * 0.5
        # One quad per segment (robust on tight curves where a single outline polygon self-crosses).
        for i in range(n - 1):
            self.poly(np.array([left[i], left[i + 1], right[i + 1], right[i]]), color, spec)
        if caps:
            for i in (0, n - 1):
                if widths[i] > 0.004:
                    self.dot(pts[i], widths[i] * 0.5, color, spec)
        else:
            # Round joints between the quads so thick curves have no notches.
            for i in range(1, n - 1):
                if widths[i] > 0.02:
                    self.dot(pts[i], widths[i] * 0.5, color, spec)

    def loop(self, pts, w, color=C_INK, spec=70):
        """Closed outline of a shape, constant width."""
        pts = np.asarray(pts, dtype=np.float64)
        self.stroke(np.concatenate([pts, pts[:2]]), w, w, color=color, spec=spec, caps=False)

    def glow_dot(self, c, r, amount=255):
        x, y = self.px([c])[0]
        self.dg.ellipse([x - self.w(r), y - self.w(r), x + self.w(r), y + self.w(r)], fill=amount)

    def blush_spot(self, c, rx, ry, amount=150):
        x, y = self.px([c])[0]
        self.db.ellipse([x - self.w(rx), y - self.w(ry), x + self.w(rx), y + self.w(ry)], fill=amount)

    # --- clipping: draw a part on its own layer, keep it only inside a mask ---
    def mask(self):
        return Image.new("L", (self.S, self.S), 0)

    def mask_poly(self, m, pts, value=255):
        ImageDraw.Draw(m).polygon(self.px(pts), fill=value)

    def begin_clip(self):
        self._saved.append((self.img, self.spec, self.d, self.ds))
        self.img = Image.new("RGBA", (self.S, self.S), (0, 0, 0, 0))
        self.spec = Image.new("L", (self.S, self.S), 0)
        self.d = ImageDraw.Draw(self.img)
        self.ds = ImageDraw.Draw(self.spec)

    def end_clip(self, m):
        layer, slayer = self.img, self.spec
        self.img, self.spec, self.d, self.ds = self._saved.pop()
        a = ImageChops.multiply(layer.getchannel("A"), m)
        layer.putalpha(a)
        self.img.alpha_composite(layer)
        self.spec.paste(slayer, (0, 0), a)

    def ring(self, m, width, color=C_INK, spec=70):
        """Ink outline around the opaque part of mask m (outside, `width` face units)."""
        arr = np.asarray(m) > 127
        ys, xs = np.nonzero(arr)
        if ys.size == 0:
            return
        wpx = self.w(width)
        pad = int(wpx) + 4
        y0, y1 = max(0, ys.min() - pad), min(self.S, ys.max() + pad + 1)
        x0, x1 = max(0, xs.min() - pad), min(self.S, xs.max() + pad + 1)
        sub = arr[y0:y1, x0:x1]
        d_out = ndi.distance_transform_edt(~sub)
        d_in = ndi.distance_transform_edt(sub)
        a = np.where(sub, np.clip(2.5 - d_in, 0.0, 1.0), np.clip(wpx - d_out + 0.5, 0.0, 1.0))
        ring = Image.fromarray((a * 255).astype(np.uint8), "L")
        self.img.paste(color, (int(x0), int(y0), int(x1), int(y1)), ring)
        self.spec.paste(spec, (int(x0), int(y0), int(x1), int(y1)), ring)

    def finish(self):
        """Returns (rgba float 0..1 (H,W,4) straight alpha, spec (H,W), glow (H,W))."""
        blush = self.blush.filter(ImageFilter.GaussianBlur(self.S * 0.03))
        glow = self.glow.filter(ImageFilter.GaussianBlur(self.S * 0.012))
        size = (FACE_TEX, FACE_TEX)
        rgba = np.asarray(self.img.resize(size, Image.LANCZOS), dtype=np.float64) / 255.0
        spec = np.asarray(self.spec.resize(size, Image.LANCZOS), dtype=np.float64) / 255.0
        bl = np.asarray(blush.resize(size, Image.LANCZOS), dtype=np.float64) / 255.0
        # Blush sits under the ink: composite it into the decal as a soft tint.
        bcol = np.array(C_BLUSH) / 255.0
        a = rgba[..., 3:4]
        b = bl[..., None] * 0.6
        col = rgba[..., :3] * a + bcol * b * (1 - a)
        alpha = a + b * (1 - a)
        rgb = np.where(alpha > 1e-6, col / np.maximum(alpha, 1e-6), 0.0)
        gl = np.asarray(glow.resize(size, Image.LANCZOS), dtype=np.float64) / 255.0
        return np.concatenate([rgb, alpha], axis=2), spec, gl


# --- Face parts ---------------------------------------------------------------
# Face space: the face looks toward +u (the character faces right on screen; the
# head is turned ~20 degrees, so u = -0.36 is the middle of the head on screen and
# things at u > 0.5 get squeezed by the curve). Eyes sit around v = 0.3, brows
# around v = 0.6, the mouth around v = -0.3.

LE, RE = (-0.42, 0.2), (0.42, 0.22)   # default eye centres


def _lid_curve(cx, cy, rx, ry, hl, hr, sag=0.0, n=40, over=1.3):
    """A lid line across an eye: heights (in ry from the centre) at the left / right
    end, `sag` > 0 bows the middle up."""
    xs = np.linspace(cx - rx * over, cx + rx * over, n)
    t = (xs - xs[0]) / (xs[-1] - xs[0])
    ys = cy + ry * (hl + (hr - hl) * t) + ry * sag * np.sin(np.pi * t)
    return np.stack([xs, ys], axis=1)


def eye(f, c, rx, ry, look=(0.3, 0.0), pupil=0.6, upper=None, lower=None, w=0.046, lid_w=0.095,
        lower_w=None, iris=None, glow=0.0, shine=True, pupil_ry=None, sclera=C_SCLERA, lash=0.0):
    """Big cartoon eye: a white oval, a big dark pupil with a shine, an ink rim.
    upper / lower = (h_left, h_right, sag): lid lines in units of ry from the centre;
    the upper lid hides what is above it (sleepy, smug, angry), the lower lid what is
    below (a smile pushing the cheek up). look = pupil offset (-1..1 of the room left).
    iris = a coloured ring around the pupil; glow = emissive amount (MEGA BLUE).
    lash = a little flick at the outer corner of the upper lid (length)."""
    cx, cy = c
    m = f.mask()
    f.mask_poly(m, ellipse_pts(c, rx, ry, n=96))
    top = bot = None
    far = 3.0
    if upper is not None:
        top = _lid_curve(cx, cy, rx, ry, *upper)
        f.mask_poly(m, np.concatenate([top, [(top[-1, 0], cy + ry * far), (top[0, 0], cy + ry * far)]]), 0)
    if lower is not None:
        bot = _lid_curve(cx, cy, rx, ry, *lower)
        f.mask_poly(m, np.concatenate([bot, [(bot[-1, 0], cy - ry * far), (bot[0, 0], cy - ry * far)]]), 0)
    pr = rx * pupil
    pry = pr * 1.1 if pupil_ry is None else pupil_ry
    pcx = cx + (rx - pr * 0.85) * look[0]
    pcy = cy + (ry - pry * 0.85) * look[1]
    f.begin_clip()
    f.dot(c, rx * 1.05, sclera, spec=130, ry=ry * 1.05)
    if iris is not None:
        f.dot((pcx, pcy), pr * 1.0, iris, spec=210, ry=pry)
        f.dot((pcx, pcy), pr * 0.55, C_PUPIL, spec=90, ry=pry * 0.6)
    else:
        f.dot((pcx, pcy), pr, C_PUPIL, spec=90, ry=pry)
    if shine:
        f.dot((pcx - pr * 0.36, pcy + pry * 0.36), pr * 0.36, C_SHINE, spec=255)
        f.dot((pcx + pr * 0.38, pcy - pry * 0.42), pr * 0.15, C_SHINE, spec=255)
    f.end_clip(m)
    if glow > 0:
        f.glow_dot((pcx, pcy), pr * 1.5, int(255 * glow))
    f.ring(m, w)
    for curve, lw in ((top, lid_w), (bot, lower_w if lower_w is not None else lid_w * 0.6)):
        if curve is None:
            continue
        inside = ((curve[:, 0] - cx) / rx) ** 2 + ((curve[:, 1] - cy) / ry) ** 2 <= 1.04
        if inside.sum() >= 2:
            seg = curve[inside]
            f.stroke(seg, lw * 0.75, lw * 0.75, wmid=lw)
    if lash and top is not None:
        sgn = 1.0 if cx > 0 else -1.0
        inside = ((top[:, 0] - cx) / rx) ** 2 + ((top[:, 1] - cy) / ry) ** 2 <= 1.04
        if inside.any():
            idx = np.nonzero(inside)[0]
            p = top[idx[-1]] if sgn > 0 else top[idx[0]]
            f.stroke(np.array([p, p + np.array([sgn * lash, lash * 0.55])]), lid_w * 0.8, lid_w * 0.2)
    return pcx, pcy


def brow(f, inner, outer, arch=0.05, w=0.13, color=C_INK, spec=70):
    """Thick brow: fat at the inner end (near the nose), tapering outward."""
    p0 = np.asarray(inner, dtype=np.float64)
    p3 = np.asarray(outer, dtype=np.float64)
    p1 = p0 + (p3 - p0) * 0.32 + np.array([0.0, arch * 1.33])
    p2 = p0 + (p3 - p0) * 0.68 + np.array([0.0, arch * 1.33])
    f.stroke(bez(p0, p1, p2, p3, n=40), w * 0.92, w * 0.4, wmid=w * 1.02, color=color, spec=spec)


def bushy_brow(f, inner, outer, arch=0.05, w=0.14, color=C_WHITE_HAIR, shade=C_WHITE_HAIR_SH):
    """A big fluffy brow (the elder): scalloped clump with an ink edge."""
    p0 = np.asarray(inner, dtype=np.float64)
    p3 = np.asarray(outer, dtype=np.float64)
    p1 = p0 + (p3 - p0) * 0.32 + np.array([0.0, arch * 1.33])
    p2 = p0 + (p3 - p0) * 0.68 + np.array([0.0, arch * 1.33])
    spine = bez(p0, p1, p2, p3, n=7)
    for i, p in enumerate(spine):
        r = w * (0.62 - 0.03 * i)
        f.dot(p + np.array([0.0, 0.0]), r + 0.022, C_INK, spec=60)
    for i, p in enumerate(spine):
        r = w * (0.62 - 0.03 * i)
        f.dot(p, r, shade, spec=40)
        f.dot(p + np.array([-0.012, 0.016]), r * 0.78, color, spec=60)


def mouth(f, pts, teeth_top=0.0, teeth_bot=0.0, tongue=0.0, n_teeth=0, gold=None, bite=False,
          lw=0.046, fill=C_MOUTH):
    """An open mouth: a filled shape, teeth along the top / bottom, a tongue, an ink rim.
    pts = outline polygon. teeth_* = band height as a share of the mouth height;
    n_teeth > 0 draws separators; gold = index of a gold tooth in the top row."""
    pts = np.asarray(pts, dtype=np.float64)
    x0, x1 = pts[:, 0].min(), pts[:, 0].max()
    y0, y1 = pts[:, 1].min(), pts[:, 1].max()
    W, H = x1 - x0, y1 - y0
    cx = (x0 + x1) * 0.5
    m = f.mask()
    f.mask_poly(m, pts)
    f.begin_clip()
    f.poly(pts, fill, spec=150)
    f.dot((cx, y0 + H * 0.42), W * 0.36, C_MOUTH_DEEP, spec=150, ry=H * 0.34)
    if tongue > 0:
        f.dot((cx + W * 0.06, y0 + H * 0.05), W * 0.34, C_TONGUE, spec=220, ry=H * tongue)
        f.stroke(np.array([(cx + W * 0.06, y0 + H * tongue * 0.9), (cx + W * 0.06, y0 + H * 0.02)]), 0.014, 0.008)
    seps = []
    if teeth_top > 0:
        top_y = y1 - H * teeth_top
        f.poly(np.array([(x0 - 0.1, y1 + 0.1), (x1 + 0.1, y1 + 0.1), (x1 + 0.1, top_y), (x0 - 0.1, top_y)]),
               C_TEETH, spec=220)
        if gold is not None and n_teeth > 0:
            k = gold
            gx0 = x0 + W * k / n_teeth
            f.poly(np.array([(gx0, y1 + 0.1), (gx0 + W / n_teeth, y1 + 0.1), (gx0 + W / n_teeth, top_y),
                             (gx0, top_y)]), C_GOLD, spec=255)
        f.stroke(np.array([(x0 - 0.05, top_y), (x1 + 0.05, top_y)]), 0.02, 0.02, caps=False)
        seps.append((top_y, y1 + 0.1))
    if teeth_bot > 0:
        bot_y = y0 + H * teeth_bot
        f.poly(np.array([(x0 - 0.1, y0 - 0.1), (x1 + 0.1, y0 - 0.1), (x1 + 0.1, bot_y), (x0 - 0.1, bot_y)]),
               C_TEETH_SHADE, spec=200)
        f.stroke(np.array([(x0 - 0.05, bot_y), (x1 + 0.05, bot_y)]), 0.02, 0.02, caps=False)
        seps.append((y0 - 0.1, bot_y))
    if bite:
        f.stroke(np.array([(x0 - 0.05, (y0 + y1) * 0.5), (x1 + 0.05, (y0 + y1) * 0.5)]), 0.024, 0.024, caps=False)
    if n_teeth > 1:
        for k in range(1, n_teeth):
            x = x0 + W * k / n_teeth
            for (ya, yb) in seps:
                f.stroke(np.array([(x, ya), (x, yb)]), 0.016, 0.016, caps=False)
    f.end_clip(m)
    f.ring(m, lw)


def smile_line(f, left, right, dip=0.06, lw=0.055, ticks=True):
    """A closed-mouth smile: one curved ink line with little corner ticks."""
    l = np.asarray(left, dtype=np.float64)
    r = np.asarray(right, dtype=np.float64)
    pts = bez(l, l + (r - l) * 0.3 + np.array([0.0, -dip]), l + (r - l) * 0.7 + np.array([0.0, -dip]), r, n=40)
    f.stroke(pts, lw * 0.55, lw * 0.55, wmid=lw)
    if ticks:
        for p, s in ((l, -1.0), (r, 1.0)):
            f.stroke(np.array([p + np.array([-s * 0.035, 0.03]), p + np.array([s * 0.02, -0.03])]), lw * 0.5, lw * 0.3)


def smirk(f, c, w, lift=0.09, open_=0.0, side=1.0, lw=0.048, teeth=0.55, tongue=0.0, gold=None, n_teeth=0,
          dimple=True):
    """Lopsided grin: the corner on `side` (+1 = the facing side) curls up.
    open_ = how far the mouth opens (0 = a closed line)."""
    cx, cy = c
    lo, hi = (lift * 0.1, lift) if side > 0 else (lift, lift * 0.1)
    left = np.array([cx - w / 2, cy + lo])
    right = np.array([cx + w / 2, cy + hi])
    if open_ <= 0:
        smile_line(f, left, right, dip=0.04 + lift * 0.3, lw=lw, ticks=False)
    else:
        top = bez(left, left + (right - left) * 0.3 + np.array([0.0, -0.015]),
                  left + (right - left) * 0.7 + np.array([0.0, -0.015]), right, n=40)
        bot = bez(right, right + (left - right) * 0.25 + np.array([0.0, -open_]),
                  right + (left - right) * 0.7 + np.array([0.0, -open_]), left, n=40)
        mouth(f, np.concatenate([top, bot]), teeth_top=teeth, tongue=tongue, gold=gold, n_teeth=n_teeth, lw=lw)
    if dimple:
        p = right if side > 0 else left
        s = 1.0 if side > 0 else -1.0
        f.stroke(bez(p + np.array([s * 0.0, 0.07]), p + np.array([s * 0.07, 0.05]), p + np.array([s * 0.075, -0.0]),
                     p + np.array([s * 0.035, -0.05]), n=16), lw * 0.3, lw * 0.25, wmid=lw * 0.7)


def gritted(f, c, w, h, curve=0.0, n_teeth=5, lw=0.048, gap=None):
    """Gritted teeth: a rounded box full of teeth, bite line in the middle."""
    pts = rrect(c, w, h, r=h * 0.42, curve=curve)
    m = f.mask()
    f.mask_poly(m, pts)
    f.begin_clip()
    cx, cy = c
    f.poly(pts, C_TEETH, spec=220)
    f.poly(np.array([(cx - w, cy - h * 0.02), (cx + w, cy - h * 0.02), (cx + w, cy - h), (cx - w, cy - h)])
           + np.array([0.0, curve * 0.0]), C_TEETH_SHADE, spec=200)
    xs = np.linspace(cx - w / 2, cx + w / 2, 30)
    mid = np.stack([xs, cy + curve * ((xs - cx) / (w / 2)) ** 2], axis=1)
    f.stroke(mid, 0.024, 0.024, caps=False)
    for k in range(1, n_teeth):
        x = cx - w / 2 + w * k / n_teeth
        yc = cy + curve * ((x - cx) / (w / 2)) ** 2
        f.stroke(np.array([(x, yc + h), (x, yc)]), 0.016, 0.016, caps=False)
        f.stroke(np.array([(x + w / n_teeth * 0.5, yc), (x + w / n_teeth * 0.5, yc - h)]), 0.016, 0.016, caps=False)
    if gap is not None:
        x = cx - w / 2 + w * gap / n_teeth
        yc = cy + curve * ((x - cx) / (w / 2)) ** 2
        f.poly(np.array([(x, yc + h), (x + w / n_teeth, yc + h), (x + w / n_teeth, yc), (x, yc)]), C_MOUTH_DEEP, spec=120)
    f.end_clip(m)
    f.ring(m, lw)


def o_mouth(f, c, rx, ry, lw=0.048, tongue=True):
    """A round 'O' (pain, surprise)."""
    pts = ellipse_pts(c, rx, ry, n=60)
    mouth(f, pts, tongue=0.38 if tongue else 0.0, lw=lw)


def yell(f, c, w, h, lw=0.05, teeth_top=0.26, teeth_bot=0.2, tongue=0.34, n_teeth=5, square=0.55):
    """A shouting mouth: a wide rounded trapezoid, teeth top and bottom, tongue."""
    cx, cy = c
    top = bez((cx - w * 0.5, cy + h * 0.5), (cx - w * 0.2, cy + h * 0.58), (cx + w * 0.2, cy + h * 0.58),
              (cx + w * 0.5, cy + h * 0.5), n=30)
    bot = bez((cx + w * 0.5, cy + h * 0.5), (cx + w * 0.5 * square, cy - h * 0.7),
              (cx - w * 0.5 * square, cy - h * 0.7), (cx - w * 0.5, cy + h * 0.5), n=30)
    mouth(f, np.concatenate([top, bot]), teeth_top=teeth_top, teeth_bot=teeth_bot, tongue=tongue,
          n_teeth=n_teeth, lw=lw)


def laugh(f, c, w, h, lw=0.048, tongue=0.4, gold=None):
    """CHEER: an open 'D' laugh, upper teeth, tongue (gold = index of a gold tooth)."""
    cx, cy = c
    top = bez((cx - w * 0.5, cy + h * 0.45), (cx - w * 0.2, cy + h * 0.36), (cx + w * 0.2, cy + h * 0.36),
              (cx + w * 0.5, cy + h * 0.5), n=30)
    bot = bez((cx + w * 0.5, cy + h * 0.5), (cx + w * 0.42, cy - h * 0.75), (cx - w * 0.42, cy - h * 0.75),
              (cx - w * 0.5, cy + h * 0.45), n=30)
    mouth(f, np.concatenate([top, bot]), teeth_top=0.28, tongue=tongue, n_teeth=4, gold=gold, lw=lw)


def wavy_mouth(f, c, w, amp=0.035, lw=0.055, tongue=True):
    """KO: a wobbly line, tongue hanging out of the facing corner."""
    cx, cy = c
    xs = np.linspace(cx - w / 2, cx + w / 2, 40)
    ys = cy + amp * np.sin((xs - cx) / w * 3.0 * 2 * math.pi)
    if tongue:
        tx = cx + w * 0.22
        t = bez((tx - 0.07, cy + 0.0), (tx - 0.08, cy - 0.2), (tx + 0.1, cy - 0.22), (tx + 0.08, cy - 0.0), n=30)
        f.poly(t, C_TONGUE, spec=220)
        f.loop(t, 0.03)
        f.stroke(np.array([(tx + 0.005, cy - 0.02), (tx + 0.01, cy - 0.13)]), 0.016, 0.008)
    f.stroke(np.stack([xs, ys], axis=1), lw, lw)


def frown(f, c, w, depth=0.06, lw=0.055):
    cx, cy = c
    f.stroke(bez((cx - w / 2, cy - depth), (cx - w * 0.2, cy + depth * 0.6), (cx + w * 0.2, cy + depth * 0.6),
                 (cx + w / 2, cy - depth), n=30), lw * 0.55, lw * 0.55, wmid=lw)


def mustache(f, c, w, h, flare=1.0, droop=0.0, bristle=0.0, color=C_STACHE, hi=C_STACHE_HI, lw=0.044):
    """The neighbor's trademark: a big bushy mustache. Two puffy lobes meet under the
    nose, the lower edge is tufted, the tips flick up (flare) or hang (droop).
    bristle > 0 spikes the tufts (rage)."""
    cx, cy = c
    shapes = []
    for sgn in (-1.0, 1.0):
        tip = np.array([cx + sgn * w * 0.5, cy + h * (0.42 * flare - 0.5 * droop)])
        top = bez((cx, cy + h * 0.36), (cx + sgn * w * 0.16, cy + h * 0.62), (cx + sgn * w * 0.36, cy + h * 0.56),
                  tip, n=30)
        n_t = 5
        k = np.linspace(0.0, 1.0, n_t * 10 + 1)
        xs = tip[0] - sgn * (w * 0.5) * k
        base = cy - h * 0.42 * np.sin(np.pi * (0.15 + 0.85 * k)) ** 0.8 + (tip[1] - cy) * (1 - k) ** 3
        scallop = np.abs(np.sin(np.pi * k * n_t))
        spike = bristle * (1.0 - scallop) ** 3
        ys = base - h * 0.16 * scallop * (0.6 + 0.4 * k) - h * spike * 0.25
        bottom = np.stack([xs, ys], axis=1)
        shapes.append(np.concatenate([top, bottom[1:]]))
    for shp in shapes:
        f.poly(shp, color, spec=50)
        f.loop(shp, lw)
    # Hair strands: lighter strokes fanning out from the middle.
    for sgn in (-1.0, 1.0):
        for i, (a, b) in enumerate(((0.08, 0.1), (0.16, 0.02), (0.26, 0.06), (0.36, -0.04))):
            p0 = np.array([cx + sgn * w * a, cy + h * (0.28 - 0.05 * i)])
            p1 = np.array([cx + sgn * w * (a + 0.12), cy + h * (b - 0.08)])
            f.stroke(np.array([p0, (p0 + p1) * 0.5 + np.array([0.0, h * 0.06]), p1]), 0.016, 0.006, color=hi, spec=90)


def nose_bulb(f, c, rx, ry, color=C_NOSE, lw=0.044):
    """A round cartoon nose (the neighbor's sits right on his mustache)."""
    m = f.mask()
    f.mask_poly(m, ellipse_pts(c, rx, ry, n=60))
    f.begin_clip()
    f.dot(c, rx, color, spec=90, ry=ry)
    f.dot((c[0] + rx * 0.2, c[1] - ry * 0.3), rx * 0.8, (214, 140, 116, 255), spec=60, ry=ry * 0.6)
    f.dot((c[0] - rx * 0.3, c[1] + ry * 0.35), rx * 0.25, (255, 236, 222, 255), spec=255)
    f.end_clip(m)
    f.ring(m, lw)


def cheeks(f, l=(-0.74, -0.2), r=(0.8, -0.16), amount=200, size=1.2):
    f.blush_spot(l, 0.2 * size, 0.13 * size, amount)
    f.blush_spot(r, 0.15 * size, 0.12 * size, amount)


def freckles(f, centres, seed=3):
    rng = np.random.default_rng(seed)
    for (x, y) in centres:
        for _ in range(4):
            f.dot((x + rng.uniform(-0.09, 0.09), y + rng.uniform(-0.05, 0.05)), rng.uniform(0.02, 0.027), C_FRECKLE,
                  spec=40)


def _sweat(f, x=-0.84, y=0.56):
    drop = np.concatenate([
        bez((x, y + 0.16), (x - 0.03, y + 0.06), (x - 0.09, y - 0.02), (x - 0.06, y - 0.08), n=20),
        ellipse_pts((x, y - 0.06), 0.065, 0.065, a0=math.pi, a1=2 * math.pi, n=20),
        bez((x + 0.06, y - 0.08), (x + 0.09, y - 0.02), (x + 0.03, y + 0.06), (x, y + 0.16), n=20)])
    f.poly(drop, C_SWEAT, spec=255)
    f.loop(drop, 0.022)
    f.dot((x - 0.02, y - 0.04), 0.018, (255, 255, 255, 255), spec=255)


def _vein(f, x=-0.72, y=0.9, s=0.1):
    """Comic anger mark."""
    for a in range(4):
        ang = a * math.pi / 2 + math.pi / 4
        c = np.array([x + math.cos(ang) * s * 0.75, y + math.sin(ang) * s * 0.75])
        d = np.array([math.cos(ang + math.pi / 2), math.sin(ang + math.pi / 2)]) * s * 0.55
        f.stroke(quad(c - d, c - np.array([math.cos(ang), math.sin(ang)]) * s * 0.55, c + d), 0.045, 0.045,
                 color=C_VEIN, spec=120)


def _x_eye(f, cx, cy, s=0.15, w=0.09):
    f.stroke(np.array([(cx - s, cy + s), (cx + s, cy - s)]), w, w)
    f.stroke(np.array([(cx - s, cy - s), (cx + s, cy + s)]), w, w)


def _spiral_eye(f, cx, cy, r=0.15, w=0.05, turns=2.3):
    a = np.linspace(0, turns * 2 * math.pi, 120)
    rr = r * (0.12 + 0.88 * a / a[-1])
    pts = np.stack([cx + rr * np.cos(a), cy + rr * np.sin(a)], axis=1)
    f.stroke(pts, w * 0.5, w)


def _squeeze_eye(f, cx, cy, sgn, s=0.16, w=0.1):
    """>_< : a chevron pointing at the nose."""
    tip = (cx - sgn * s * 0.75, cy)
    f.stroke(np.array([(cx + sgn * s, cy + s * 0.72), tip, (cx + sgn * s, cy - s * 0.62)]), w * 0.6, w * 0.6, wmid=w)


def _happy_eye(f, cx, cy, w=0.19, h=0.15, lw=0.1):
    """^ ^ : a laughing eye squeezed shut into an arch."""
    f.stroke(bez((cx - w, cy - 0.04), (cx - w * 0.45, cy + h), (cx + w * 0.45, cy + h), (cx + w, cy - 0.04)),
             lw * 0.5, lw * 0.5, wmid=lw)


def _closed_eye(f, cx, cy, w=0.16, lw=0.075, curve=-0.05):
    """A calm shut eye (lid line curving down)."""
    f.stroke(bez((cx - w, cy), (cx - w * 0.4, cy + curve), (cx + w * 0.4, cy + curve), (cx + w, cy)),
             lw * 0.5, lw * 0.5, wmid=lw)


# --- Expressions ------------------------------------------------------------------
# Every style has the same expressions: smug (idle/walk), smug_b (idle eyebrow
# waggle), rage (windup/strike), pain (hurt), ko, roll (dodge) and cheer (the
# villagers' windup). The shared ones live in _generic_*; styles override them.

FACE_STYLES = ("hero", "buddy", "evil", "goofy", "minion", "salesman", "boss",
               "cheery", "sleepy", "toothy", "elder", "derp")
EXPRESSIONS = ("smug", "smug_b", "rage", "pain", "ko", "roll", "cheer")
VILLAGER_FACES = ("cheery", "sleepy", "toothy", "elder", "derp")


def _angry_eyes(f, size=1.0, pupil=0.45, look=(0.25, -0.1), iris=None, glow=0.0, le=LE, re=RE):
    """Furious eyes: the upper lids slam down toward the nose."""
    rx, ry = 0.25 * size, 0.3 * size
    eye(f, (le[0], le[1] - 0.02), rx, ry, look=look, pupil=pupil, upper=(0.6, -0.08, 0.0), iris=iris, glow=glow,
        lid_w=0.12)
    eye(f, (re[0], re[1] - 0.02), rx * 0.96, ry, look=look, pupil=pupil, upper=(-0.08, 0.6, 0.0), iris=iris,
        glow=glow, lid_w=0.12)


def _angry_brows(f, w=0.17, drop=0.0):
    brow(f, (-0.1, 0.42 - drop), (-0.7, 0.76), arch=-0.02, w=w)
    brow(f, (0.1, 0.44 - drop), (0.72, 0.8), arch=-0.02, w=w)


def _worried_brows(f, w=0.15, lift=0.0):
    brow(f, (-0.12, 0.8 + lift), (-0.66, 0.56), arch=0.03, w=w)
    brow(f, (0.12, 0.82 + lift), (0.68, 0.58), arch=0.03, w=w)


def _shut_eyes(f):
    """>_< (pain, dodge roll)."""
    _squeeze_eye(f, LE[0], LE[1], -1, s=0.2, w=0.12)
    _squeeze_eye(f, RE[0], RE[1], 1, s=0.17, w=0.12)


def _generic_rage(f, style):
    cheeks(f, amount=230)
    _angry_eyes(f)
    _angry_brows(f)
    yell(f, (0.05, -0.44), 0.56, 0.42, lw=0.055)
    _vein(f)


def _generic_pain(f, style):
    _shut_eyes(f)
    _worried_brows(f)
    o_mouth(f, (0.05, -0.46), 0.16, 0.2, lw=0.055)
    _sweat(f)


def _generic_ko(f, style, spiral=False):
    if spiral:
        _spiral_eye(f, LE[0], LE[1], 0.2, 0.065)
        _spiral_eye(f, RE[0], RE[1], 0.17, 0.065)
    else:
        _x_eye(f, LE[0], LE[1], 0.16, 0.11)
        _x_eye(f, RE[0], RE[1], 0.14, 0.11)
    brow(f, (-0.16, 0.66), (-0.64, 0.7), arch=0.05, w=0.12)
    brow(f, (0.16, 0.68), (0.66, 0.72), arch=0.05, w=0.12)
    wavy_mouth(f, (0.05, -0.42), 0.5, amp=0.04, lw=0.065)


def _generic_roll(f, style):
    _shut_eyes(f)
    brow(f, (-0.12, 0.54), (-0.66, 0.66), arch=0.0, w=0.15)
    brow(f, (0.12, 0.56), (0.68, 0.68), arch=0.0, w=0.15)
    gritted(f, (0.05, -0.42), 0.5, 0.2, curve=0.02, n_teeth=4, lw=0.055)


def _generic_cheer(f, style):
    _happy_eye(f, LE[0], LE[1] - 0.02, w=0.24, h=0.19, lw=0.125)
    _happy_eye(f, RE[0], RE[1] - 0.01, w=0.2, h=0.18, lw=0.125)
    brow(f, (-0.16, 0.64), (-0.66, 0.7), arch=0.09, w=0.13)
    brow(f, (0.16, 0.66), (0.68, 0.72), arch=0.09, w=0.13)
    laugh(f, (0.05, -0.38), 0.6, 0.46, lw=0.055)
    cheeks(f, amount=230)


def _common(f, style, expr):
    """Shared expressions; returns True when it painted the face."""
    if expr == "rage":
        _generic_rage(f, style)
    elif expr == "pain":
        _generic_pain(f, style)
    elif expr == "ko":
        _generic_ko(f, style, spiral=style in ("goofy", "minion", "derp"))
    elif expr == "roll":
        _generic_roll(f, style)
    elif expr == "cheer":
        _generic_cheer(f, style)
    else:
        return False
    return True


# --- The red hero: cheeky, determined ----------------------------------------------

def _face_hero(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.09 if expr == "smug_b" else 0.0
        eye(f, LE, 0.27, 0.34, look=(0.45, 0.0), pupil=0.58, upper=(0.78, 0.55, 0.0), lower=(-0.86, -0.8, 0.28))
        eye(f, RE, 0.26, 0.34, look=(0.45, 0.0), pupil=0.58, upper=(0.55 + wag * 2.0, 0.78 + wag * 2.0, 0.0),
            lower=(-0.8, -0.86, 0.28), lash=0.07)
        brow(f, (-0.14, 0.66), (-0.7, 0.76), arch=0.04, w=0.17)
        brow(f, (0.14, 0.68 + wag * 0.8), (0.72, 0.8 + wag * 1.6), arch=0.05 + wag * 0.4, w=0.17)
        smirk(f, (0.08, -0.42), 0.56, lift=0.12 + wag * 0.3, open_=0.17, teeth=0.5, n_teeth=0, lw=0.055)
        cheeks(f, amount=210)
        return
    if expr == "rage":
        cheeks(f, amount=230)
        _angry_eyes(f, size=1.04, pupil=0.48)
        _angry_brows(f)
        gritted(f, (0.06, -0.44), 0.56, 0.26, curve=-0.03, n_teeth=5, lw=0.055)
        return
    _common(f, "hero", expr)


# --- Co-op player 2 (yellow-orange cap): a friendly, eager buddy ----------------------

BUDDY_FRECKLES = [(-0.74, -0.14), (0.78, -0.1)]


def _face_buddy(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.08 if expr == "smug_b" else 0.0
        eye(f, LE, 0.27, 0.35, look=(0.4, 0.15), pupil=0.64, lower=(-0.86, -0.8, 0.2))
        eye(f, RE, 0.26, 0.35, look=(0.4, 0.15), pupil=0.64, lower=(-0.8, -0.86, 0.2))
        brow(f, (-0.16, 0.72 + wag), (-0.66, 0.8 + wag), arch=0.09, w=0.15)
        brow(f, (0.16, 0.74 + wag), (0.68, 0.82 + wag), arch=0.09, w=0.15)
        laugh(f, (0.06, -0.4), 0.5, 0.36, tongue=0.45, lw=0.055)
        freckles(f, BUDDY_FRECKLES)
        cheeks(f, amount=190)
        return
    if expr == "rage":
        # Determined, not furious: gritted teeth, brows down.
        cheeks(f, amount=210)
        eye(f, (LE[0], LE[1] - 0.01), 0.26, 0.32, look=(0.5, 0.0), pupil=0.56, upper=(0.45, 0.1, 0.0), lid_w=0.12)
        eye(f, (RE[0], RE[1] - 0.01), 0.25, 0.32, look=(0.5, 0.0), pupil=0.56, upper=(0.1, 0.45, 0.0), lid_w=0.12)
        _angry_brows(f, w=0.15)
        gritted(f, (0.06, -0.42), 0.52, 0.24, curve=0.03, n_teeth=5, lw=0.055)
        freckles(f, BUDDY_FRECKLES)
        return
    _common(f, "buddy", expr)
    if expr in ("pain", "ko", "roll", "cheer"):
        freckles(f, BUDDY_FRECKLES)


# --- The blue neighbor: the villain. Smug heavy lids, one raised brow, bushy mustache ---

STACHE_C = (0.04, -0.3)
STACHE_W, STACHE_H = 1.02, 0.34
NOSE_C = (0.06, -0.08)


def _nose(f, dy=0.0):
    nose_bulb(f, (NOSE_C[0], NOSE_C[1] + dy), 0.13, 0.12)


def _face_evil(f, expr, boss=False):
    iris = C_RED_GLOW if boss else None
    glow = 1.0 if boss else 0.0
    if expr in ("smug", "smug_b"):
        wag = 0.1 if expr == "smug_b" else 0.0
        if boss:
            _angry_eyes(f, size=1.04, pupil=0.58, look=(0.3, -0.05), iris=iris, glow=glow)
            _angry_brows(f, w=0.17)
            _vein(f)
        else:
            # Heavy, bored, smug lids; pupils slid toward the rival.
            eye(f, LE, 0.27, 0.31, look=(0.6, -0.35), pupil=0.58, upper=(0.2, 0.05, 0.0),
                lower=(-0.8, -0.78, 0.15), lid_w=0.13)
            eye(f, RE, 0.26, 0.31, look=(0.6, -0.35), pupil=0.58, upper=(0.03 - wag, 0.22 - wag, 0.0),
                lower=(-0.78, -0.8, 0.15), lid_w=0.13, lash=0.05)
            # One brow flat and low, the other cocked way up.
            brow(f, (-0.12, 0.5), (-0.7, 0.56), arch=0.0, w=0.17)
            brow(f, (0.14, 0.66 + wag * 0.5), (0.72, 0.84 + wag * 1.6), arch=0.1 + wag * 0.5, w=0.17)
        # A smug little smirk peeks out from under the mustache.
        smirk(f, (0.14, -0.58), 0.3, lift=0.07, open_=0.0, lw=0.05, dimple=False)
        mustache(f, STACHE_C, STACHE_W, STACHE_H, flare=1.0 + wag * 0.6)
        _nose(f)
        return
    if expr == "rage":
        cheeks(f, amount=230)
        _angry_eyes(f, size=1.04, pupil=0.55 if boss else 0.45, iris=iris, glow=glow)
        _angry_brows(f, w=0.17, drop=0.02)
        yell(f, (0.07, -0.6), 0.5, 0.32, teeth_top=0.34, teeth_bot=0.28, lw=0.055)
        mustache(f, (STACHE_C[0], STACHE_C[1] + 0.03), STACHE_W * 1.04, STACHE_H, flare=1.5, bristle=1.0)
        _nose(f, 0.02)
        _vein(f)
        return
    if expr == "pain":
        _shut_eyes(f)
        _worried_brows(f, w=0.16)
        o_mouth(f, (0.07, -0.62), 0.11, 0.12, lw=0.05)
        mustache(f, STACHE_C, STACHE_W, STACHE_H, flare=0.4, droop=0.5)
        _nose(f)
        _sweat(f)
        return
    if expr == "ko":
        _x_eye(f, LE[0], LE[1], 0.16, 0.11)
        _x_eye(f, RE[0], RE[1], 0.14, 0.11)
        brow(f, (-0.16, 0.66), (-0.64, 0.7), arch=0.05, w=0.12)
        brow(f, (0.16, 0.68), (0.66, 0.72), arch=0.05, w=0.12)
        wavy_mouth(f, (0.07, -0.62), 0.34, lw=0.06)
        mustache(f, STACHE_C, STACHE_W, STACHE_H, flare=0.0, droop=1.0)
        _nose(f)
        return
    if expr == "roll":
        _shut_eyes(f)
        _angry_brows(f, w=0.15)
        mustache(f, STACHE_C, STACHE_W, STACHE_H, flare=1.2)
        _nose(f)
        return
    _common(f, "evil", expr)


def _face_boss(f, expr):
    _face_evil(f, expr, boss=True)


# --- Helpers: farmhands (goofy) and the neighbor's minions -------------------------

def _face_goofy(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.07 if expr == "smug_b" else 0.0
        eye(f, (LE[0], LE[1] + 0.01), 0.25, 0.31, look=(0.35, 0.3), pupil=0.52)
        eye(f, (RE[0] + 0.01, RE[1] + 0.04), 0.28, 0.36, look=(0.2, -0.2), pupil=0.52)
        brow(f, (-0.18, 0.66 + wag), (-0.66, 0.78 + wag), arch=0.06, w=0.13)
        brow(f, (0.18, 0.8 + wag), (0.68, 0.86 + wag), arch=0.07, w=0.13)
        # Small grin with two big buck teeth.
        top = bez((-0.22, -0.38), (-0.08, -0.43), (0.15, -0.43), (0.35, -0.33), n=30)
        bot = bez((0.35, -0.33), (0.25, -0.62), (-0.08, -0.64), (-0.22, -0.38), n=30)
        mouth(f, np.concatenate([top, bot]), tongue=0.3, lw=0.055)
        for x0 in (-0.03, 0.08):
            tooth = rrect((x0 + 0.05, -0.47), 0.1, 0.16, r=0.03)
            f.poly(tooth, C_TEETH, spec=220)
            f.loop(tooth, 0.026)
        freckles(f, [(-0.72, -0.16), (0.76, -0.12)], seed=5)
        cheeks(f, amount=140)
        return
    _common(f, "goofy", expr)


def _face_minion(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.08 if expr == "smug_b" else 0.0
        # Sneaky: one eye narrowed, one wide; a toothy smirk with a fang.
        eye(f, LE, 0.25, 0.28, look=(0.6, -0.1), pupil=0.56, upper=(0.15, -0.1, 0.0), lid_w=0.13)
        eye(f, (RE[0], RE[1] + 0.02), 0.26, 0.34, look=(0.4, 0.0), pupil=0.56)
        brow(f, (-0.12, 0.46), (-0.68, 0.6), arch=-0.02, w=0.16)
        brow(f, (0.16, 0.76 + wag), (0.68, 0.88 + wag * 1.4), arch=0.08, w=0.15)
        smirk(f, (0.07, -0.42), 0.52, lift=0.12, open_=0.15, teeth=0.5, n_teeth=4, lw=0.055)
        fang = np.array([(0.15, -0.33), (0.25, -0.32), (0.21, -0.47)])
        f.poly(fang, C_TEETH, spec=220)
        f.loop(fang, 0.022)
        return
    if expr == "rage":
        cheeks(f, amount=210)
        _angry_eyes(f)
        _angry_brows(f, w=0.15)
        gritted(f, (0.06, -0.44), 0.56, 0.26, curve=-0.03, n_teeth=5, lw=0.055)
        _vein(f)
        return
    _common(f, "minion", expr)


# --- The shopkeeper: a smooth salesman (monocle, gold tooth) -------------------------

def _face_salesman(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.08 if expr == "smug_b" else 0.0
        eye(f, LE, 0.25, 0.3, look=(0.5, 0.05), pupil=0.56, upper=(0.4, 0.25, 0.0), lower=(-0.8, -0.75, 0.3),
            lid_w=0.12)
        eye(f, RE, 0.26, 0.33, look=(0.5, 0.05), pupil=0.56, lower=(-0.75, -0.8, 0.3))
        # Monocle on the far eye, chain dangling.
        f.loop(ellipse_pts(RE, 0.28, 0.36, n=60), 0.055, color=C_GOLD, spec=255)
        f.loop(ellipse_pts(RE, 0.31, 0.39, n=60), 0.022)
        f.stroke(bez((RE[0] + 0.16, RE[1] - 0.3), (RE[0] + 0.3, RE[1] - 0.6), (RE[0] + 0.12, RE[1] - 0.78),
                     (RE[0] + 0.3, RE[1] - 1.05), n=24), 0.026, 0.026, color=C_GOLD, spec=255)
        brow(f, (-0.13, 0.56), (-0.68, 0.62), arch=0.03, w=0.15)
        brow(f, (0.14, 0.74 + wag), (0.7, 0.88 + wag * 1.3), arch=0.08, w=0.15)
        smirk(f, (0.05, -0.44), 0.56, lift=0.1, open_=0.16, teeth=0.6, n_teeth=5, gold=3, lw=0.055)
        cheeks(f, amount=110)
        return
    _common(f, "salesman", expr)


# --- Villagers: simple, varied, friendly ---------------------------------------------

def _face_cheery(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.07 if expr == "smug_b" else 0.0
        eye(f, (LE[0], LE[1] + 0.02), 0.25, 0.31, look=(0.4, 0.2), pupil=0.62, lower=(-0.85, -0.8, 0.25))
        eye(f, (RE[0], RE[1] + 0.03), 0.25, 0.31, look=(0.4, 0.2), pupil=0.62, lower=(-0.8, -0.85, 0.25))
        brow(f, (-0.16, 0.7 + wag), (-0.64, 0.78 + wag), arch=0.09, w=0.13)
        brow(f, (0.16, 0.72 + wag), (0.66, 0.8 + wag), arch=0.09, w=0.13)
        laugh(f, (0.05, -0.4), 0.46, 0.34, tongue=0.45, lw=0.055)
        cheeks(f, amount=210)
        return
    _common(f, "cheery", expr)


def _face_sleepy(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.06 if expr == "smug_b" else 0.0
        eye(f, LE, 0.26, 0.28, look=(0.4, -0.5), pupil=0.6, upper=(0.0 + wag, 0.0 + wag, -0.1), lid_w=0.13)
        eye(f, RE, 0.25, 0.28, look=(0.4, -0.5), pupil=0.6, upper=(0.05, 0.05, -0.1), lid_w=0.13)
        brow(f, (-0.16, 0.56 + wag), (-0.66, 0.54 + wag), arch=0.05, w=0.13)
        brow(f, (0.16, 0.58), (0.68, 0.56), arch=0.05, w=0.13)
        smile_line(f, (-0.14, -0.42), (0.28, -0.38), dip=0.08, lw=0.055)
        cheeks(f, amount=150)
        return
    _common(f, "sleepy", expr)


def _face_toothy(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.07 if expr == "smug_b" else 0.0
        eye(f, (LE[0] - 0.01, LE[1] + 0.02), 0.28, 0.35, look=(0.3, 0.25), pupil=0.56)
        eye(f, (RE[0] + 0.01, RE[1] + 0.03), 0.23, 0.28, look=(0.45, 0.25), pupil=0.56)
        brow(f, (-0.18, 0.8 + wag), (-0.66, 0.88 + wag), arch=0.06, w=0.13)
        brow(f, (0.16, 0.7), (0.64, 0.74), arch=0.05, w=0.13)
        # A big open grin, a full row of teeth on top and bottom.
        top = bez((-0.28, -0.34), (-0.1, -0.4), (0.18, -0.4), (0.38, -0.3), n=30)
        bot = bez((0.38, -0.3), (0.3, -0.64), (-0.12, -0.66), (-0.28, -0.34), n=30)
        mouth(f, np.concatenate([top, bot]), teeth_top=0.36, teeth_bot=0.24, n_teeth=5, lw=0.055)
        cheeks(f, amount=150)
        return
    _common(f, "toothy", expr)


def _face_elder(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.07 if expr == "smug_b" else 0.0
        eye(f, LE, 0.23, 0.26, look=(0.5, 0.1), pupil=0.62, lower=(-0.7, -0.6, 0.4))
        eye(f, RE, 0.23, 0.26, look=(0.5, 0.1), pupil=0.62, lower=(-0.6, -0.7, 0.4))
        # Wrinkles: crow's feet at the outer corners.
        for sgn, (x, y) in ((-1, LE), (1, RE)):
            for dy in (0.05, -0.05):
                f.stroke(np.array([(x + sgn * 0.24, y + dy * 0.5), (x + sgn * 0.34, y + dy * 1.6)]), 0.026, 0.014)
        bushy_brow(f, (-0.14, 0.56 + wag), (-0.7, 0.6 + wag), arch=0.06, w=0.19)
        bushy_brow(f, (0.14, 0.58 + wag), (0.72, 0.64 + wag * 1.5), arch=0.07, w=0.19)
        smile_line(f, (-0.16, -0.4), (0.3, -0.36), dip=0.08, lw=0.055)
        # A white tuft of a goatee on the chin.
        tuft = bez((-0.08, -0.56), (-0.13, -0.8), (0.08, -0.94), (0.13, -0.98), n=20)
        tuft = np.concatenate([tuft, bez((0.13, -0.98), (0.2, -0.8), (0.2, -0.62), (0.13, -0.56), n=20)])
        f.poly(tuft, C_WHITE_HAIR, spec=60)
        f.loop(tuft, 0.032)
        cheeks(f, amount=170)
        return
    _common(f, "elder", expr)


def _face_derp(f, expr):
    if expr in ("smug", "smug_b"):
        wag = 0.08 if expr == "smug_b" else 0.0
        eye(f, (LE[0], LE[1] + 0.01), 0.28, 0.33, look=(0.7, 0.4), pupil=0.46)
        eye(f, (RE[0], RE[1] + 0.04), 0.22, 0.27, look=(-0.6, -0.4), pupil=0.5)
        brow(f, (-0.18, 0.72 + wag), (-0.66, 0.8 + wag), arch=0.05, w=0.12)
        brow(f, (0.16, 0.7), (0.64, 0.84), arch=0.04, w=0.12)
        smile_line(f, (-0.18, -0.38), (0.34, -0.35), dip=0.1, lw=0.055)
        t = bez((0.06, -0.45), (0.03, -0.7), (0.27, -0.72), (0.27, -0.43), n=30)
        f.poly(t, C_TONGUE, spec=220)
        f.loop(t, 0.034)
        f.stroke(np.array([(0.16, -0.47), (0.16, -0.62)]), 0.02, 0.01)
        cheeks(f, amount=170)
        return
    _common(f, "derp", expr)


FACE_PAINTERS = {
    "hero": _face_hero, "buddy": _face_buddy, "evil": _face_evil, "boss": _face_boss, "goofy": _face_goofy,
    "minion": _face_minion, "salesman": _face_salesman, "cheery": _face_cheery, "sleepy": _face_sleepy,
    "toothy": _face_toothy, "elder": _face_elder, "derp": _face_derp,
}


def paint_face(style, expr):
    """Face texture for a style + expression: (rgba, spec, glow) arrays."""
    f = FaceCanvas()
    FACE_PAINTERS.get(style, _face_cheery)(f, expr)
    return f.finish()


# =============================================================================
# Characters
# =============================================================================

CHARACTERS = {
    "player": dict(cap=(216, 32, 31), spots=(244, 232, 206), stem=(246, 220, 172), limbs=(58, 40, 32),
                   face="hero", seed=11, spot_layout=0),
    # v0.9: co-op player 2, the hero's body with a yellow-orange cap and his own face.
    "buddy": dict(cap=(246, 158, 26), spots=(255, 244, 214), stem=(246, 222, 176), limbs=(66, 44, 30),
                  face="buddy", seed=19, spot_layout=2),
    "neighbor": dict(cap=(42, 91, 224), spots=(238, 234, 222), stem=(236, 216, 180), limbs=(40, 36, 48),
                     face="evil", seed=23, spot_layout=1, cap_scale=(1.04, 1.0, 1.04)),
    "helper_red": dict(cap=(226, 112, 38), spots=(246, 230, 200), stem=(246, 222, 178), limbs=(62, 44, 34),
                       face="goofy", seed=37, spot_layout=2),
    "helper_blue": dict(cap=(64, 142, 232), spots=(236, 238, 230), stem=(234, 216, 184), limbs=(36, 40, 54),
                        face="minion", seed=41, spot_layout=3),
    "shopkeeper": dict(cap=(142, 64, 192), spots=(240, 230, 214), stem=(246, 222, 182), limbs=(54, 38, 46),
                       face="salesman", seed=53, spot_layout=1, bowtie=True),
    "boss_mega_blue": dict(cap=(30, 62, 200), spots=(232, 236, 226), stem=(200, 182, 160), limbs=(30, 26, 40),
                           face="boss", seed=67, spot_layout=1, boss=True, cap_scale=(1.12, 1.06, 1.12)),
    # v0.10 [RIVAL]: MEGA MOLD, the boss variant (BossBrain.boss_kind &"mega_mold"): a wide,
    # flat, toxic green cap with sickly spots on a grey-green body. Same frames as MEGA BLUE.
    "boss_mega_mold": dict(cap=(78, 138, 36), spots=(214, 236, 112), stem=(172, 180, 138), limbs=(36, 46, 30),
                           face="boss", seed=71, spot_layout=3, boss=True, cap_scale=(1.3, 0.92, 1.26)),
}

# v0.7 villagers (V1): smaller (VILLAGER_LAYOUT), hats, cap shades, own faces.
# hat: None, "straw", "top", "beanie", "flower", "helmet"; hat_col / hat_col2.
VILLAGERS = {
    "villager_red_1": dict(cap=(196, 30, 40), spots=(248, 240, 226), stem=(246, 222, 180), limbs=(64, 42, 34),
                           face="cheery", seed=101, spot_layout=0, cap_scale=(1.0, 1.0, 1.0)),
    "villager_red_2": dict(cap=(232, 86, 42), spots=(250, 232, 196), stem=(240, 214, 170), limbs=(70, 48, 30),
                           face="sleepy", seed=103, spot_layout=2, hat="straw", hat_col=(222, 186, 104),
                           hat_col2=(176, 44, 40), cap_scale=(1.05, 0.9, 1.05)),
    "villager_red_3": dict(cap=(228, 104, 140), spots=(252, 244, 236), stem=(248, 226, 190), limbs=(80, 44, 52),
                           face="toothy", seed=107, spot_layout=3, hat="flower", hat_col=(252, 250, 240),
                           hat_col2=(250, 200, 40), cap_scale=(0.92, 1.08, 0.92)),
    "villager_red_4": dict(cap=(142, 26, 34), spots=(246, 214, 120), stem=(232, 208, 172), limbs=(44, 32, 30),
                           face="elder", seed=109, spot_layout=1, hat="top", hat_col=(44, 36, 46),
                           hat_col2=(190, 40, 40), cap_scale=(1.08, 0.94, 1.08)),
    "villager_red_5": dict(cap=(238, 118, 86), spots=(250, 238, 214), stem=(246, 224, 186), limbs=(58, 46, 40),
                           face="derp", seed=113, spot_layout=0, hat="beanie", hat_col=(70, 142, 84),
                           hat_col2=(236, 224, 196), cap_scale=(0.96, 1.0, 0.96)),
    "villager_red_6": dict(cap=(176, 60, 36), spots=(240, 226, 200), stem=(238, 212, 168), limbs=(52, 38, 30),
                           face="cheery", seed=127, spot_layout=1, hat="helmet", hat_col=(120, 126, 132),
                           hat_col2=(70, 74, 80), cap_scale=(1.0, 0.95, 1.0)),
    "villager_blue_1": dict(cap=(96, 168, 236), spots=(240, 244, 236), stem=(236, 220, 190), limbs=(40, 44, 60),
                            face="sleepy", seed=131, spot_layout=3, hat="straw", hat_col=(214, 182, 110),
                            hat_col2=(40, 70, 160), cap_scale=(1.04, 0.92, 1.04)),
    "villager_blue_2": dict(cap=(44, 150, 170), spots=(236, 242, 236), stem=(232, 216, 186), limbs=(34, 44, 52),
                            face="toothy", seed=137, spot_layout=2, hat="beanie", hat_col=(230, 120, 40),
                            hat_col2=(246, 236, 214), cap_scale=(0.94, 1.04, 0.94)),
    "villager_blue_3": dict(cap=(36, 60, 150), spots=(232, 236, 230), stem=(228, 210, 182), limbs=(30, 30, 44),
                            face="elder", seed=139, spot_layout=1, hat="top", hat_col=(30, 30, 40),
                            hat_col2=(90, 140, 230), cap_scale=(1.06, 0.96, 1.06)),
}
for _vid, _vspec in VILLAGERS.items():
    _vspec["villager"] = True
CHARACTERS.update(VILLAGERS)
# Villagers are rendered a bit smaller than the hero (room for hats in the frame).
VILLAGER_SCALE = 0.86

# Spot layouts on the cap: (azimuth deg from front, elevation deg, radius rad).
SPOT_LAYOUTS = [
    [(5, 30, 0.30), (-58, 22, 0.25), (62, 24, 0.24), (-22, 66, 0.22), (34, 70, 0.19), (-105, 18, 0.22),
     (110, 16, 0.2), (180, 45, 0.3), (-150, 30, 0.22), (150, 28, 0.2)],
    [(-8, 32, 0.28), (50, 28, 0.27), (-64, 16, 0.22), (12, 72, 0.24), (-40, 62, 0.17), (98, 20, 0.2),
     (-118, 26, 0.24), (170, 40, 0.3), (135, 50, 0.2)],
    [(0, 26, 0.26), (-48, 40, 0.2), (55, 40, 0.22), (-90, 14, 0.2), (95, 12, 0.18), (-5, 75, 0.2),
     (175, 40, 0.3)],
    [(10, 30, 0.24), (-40, 22, 0.25), (60, 50, 0.22), (-15, 70, 0.2), (-95, 30, 0.22), (110, 18, 0.2),
     (175, 40, 0.3)],
]


# =============================================================================
# Poses
# =============================================================================
# Body space: feet centre at the origin, x toward the facing side (screen right),
# y up, z toward the camera. Limb targets are offsets from the joint.

def _arm(elbow, hand):
    return {"elbow": np.array(elbow, dtype=np.float64), "hand": np.array(hand, dtype=np.float64)}


REST_FRONT_ARM = _arm((7, -8, 3), (10, -17, 5))
REST_BACK_ARM = _arm((-7, -8, -1), (-9, -17, 0))


def base_pose():
    return {
        "lean": 0.0, "bob": 0.0, "breath": 0.0, "head_roll": 0.0, "head_yaw": 0.0, "cap_tilt": 0.0,
        "cap_roll": 0.0, "cap_shift": (0.0, 0.0), "cap_squash": 1.0,
        "leg_f": (3.0, 0.0), "leg_b": (-3.0, 0.0),          # ankle (dx, lift) of front / back leg
        "arm_f": REST_FRONT_ARM, "arm_b": REST_BACK_ARM,
        "expr": "smug",
    }


def make_pose(name, boss=False, villager=False):
    p = base_pose()
    if villager and name == "windup":
        # CHEER: both arms up, a little hop, laughing.
        p.update(lean=-0.05, bob=4.0, expr="cheer", cap_tilt=0.06, head_roll=-0.04, breath=1.2,
                 leg_f=(4.0, 2.0), leg_b=(-4.0, 2.0),
                 arm_f=_arm((13, 9, 5), (22, 25, 7)), arm_b=_arm((-13, 9, -2), (-22, 24, -1)))
        return p
    if villager and name == "strike":
        # AIM: both hands forward at chest height (a militia gun is drawn there).
        p.update(lean=0.05, expr="rage", cap_tilt=-0.02, leg_f=(8.0, 0.0), leg_b=(-7.0, 0.0),
                 arm_f=_arm((10, -2, 4), (21, -1, 6)), arm_b=_arm((7, -5, 5), (17, -4, 7)))
        return p
    if name == "idle_a":
        pass
    elif name == "idle_b":
        p.update(breath=1.6, cap_squash=0.97, expr="smug_b", head_roll=-0.03,
                 arm_f=_arm((8, -7, 3), (12, -15, 5)), arm_b=_arm((-8, -7, -1), (-11, -15, 0)))
    elif name.startswith("walk_"):
        k = int(name[-1])
        # Contact, passing, contact (other leg), passing.
        stride = 9.0
        legs = [((stride, 0.0), (-stride, 2.5)), ((1.0, 0.0), (-1.0, 7.0)),
                ((-stride, 2.5), (stride, 0.0)), ((-1.0, 7.0), (1.0, 0.0))][k]
        swing = [1.0, 0.0, -1.0, 0.0][k]
        p.update(lean=0.09, bob=[0.0, 1.0, 0.0, 1.0][k], leg_f=legs[0], leg_b=legs[1],
                 head_roll=[0.02, -0.01, 0.02, -0.01][k], cap_tilt=[0.0, 0.04, 0.0, 0.04][k],
                 arm_f=_arm((5 - 5 * swing, -8, 3), (6 - 11 * swing, -16 + 2 * abs(swing), 5)),
                 arm_b=_arm((-5 + 5 * swing, -8, -1), (-6 + 11 * swing, -16 + 2 * abs(swing), 0)))
    elif name == "windup":
        if boss:
            # Flexing both fists up beside the head before the slam.
            p.update(lean=-0.1, bob=2.0, expr="rage", cap_tilt=0.1, leg_f=(10.0, 0.0), leg_b=(-10.0, 0.0),
                     arm_f=_arm((13, 3, 4), (17, 20, 6)), arm_b=_arm((-13, 3, -2), (-17, 20, 0)))
        else:
            p.update(lean=-0.17, expr="rage", cap_tilt=0.08, head_roll=0.06, leg_f=(9.0, 0.0), leg_b=(-6.0, 0.0),
                     arm_f=_arm((-4, 9, 2), (-12, 17, 2)), arm_b=_arm((6, -6, 2), (12, -10, 4)))
    elif name in ("strike", "slam"):
        if boss:
            # Both fists smashed into the ground in front of him.
            p.update(lean=0.14, bob=-6.0, expr="rage", cap_tilt=-0.05, cap_squash=0.94, leg_f=(12.0, 0.0),
                     leg_b=(-12.0, 0.0), arm_f=_arm((14, -12, 8), (25, -32, 12)),
                     arm_b=_arm((10, -12, 6), (19, -33, 10)), breath=-1.5)
        else:
            p.update(lean=0.22, expr="rage", cap_tilt=-0.04, head_roll=-0.05, leg_f=(12.0, 0.0), leg_b=(-9.0, 1.5),
                     arm_f=_arm((12, 1, 4), (25, 3, 6)), arm_b=_arm((-7, -5, -2), (-14, -9, -1)))
    elif name == "hurt":
        p.update(lean=-0.24, bob=3.0, expr="pain", cap_tilt=0.16, cap_roll=0.12, head_roll=0.1,
                 leg_f=(7.0, 5.0), leg_b=(-4.0, 0.0),
                 arm_f=_arm((9, 6, 3), (16, 14, 5)), arm_b=_arm((-9, 6, -1), (-15, 13, 0)))
    elif name == "ko":
        p.update(lean=-0.3, bob=1.0, expr="ko", cap_tilt=0.22, cap_roll=0.32, cap_shift=(4.0, -3.0), head_roll=0.14,
                 leg_f=(12.0, 6.0), leg_b=(-6.0, 0.0), breath=-1.0,
                 arm_f=_arm((10, 4, 3), (19, 7, 5)), arm_b=_arm((-10, 3, -1), (-19, 6, 0)))
    elif name == "roll":
        p.update(lean=0.25, bob=8.0, expr="roll", breath=-2.5, head_roll=-0.1, cap_tilt=-0.06,
                 leg_f=(8.0, 12.0), leg_b=(-2.0, 12.0),
                 arm_f=_arm((8, -4, 7), (14, -10, 10)), arm_b=_arm((-2, -5, 6), (4, -11, 9)))
    return p


# =============================================================================
# The model (one per character + pose)
# =============================================================================

class Model:
    """SDF mushroom character. Distances in frame pixels (2x)."""

    def __init__(self, spec, pose, scale=1.0):
        self.spec = spec
        self.pose = pose
        self.scale = scale
        boss = spec.get("boss", False)
        self.boss = boss
        b = pose["breath"]
        # Build (proportions). The boss is beefier: wide torso, big arms/fists.
        if boss:
            self.torso_c = np.array([0.0, 35.0 + b * 0.3, 0.0])
            self.torso_r = np.array([31.0, 21.0 + b, 25.0])
            self.head_c_body = np.array([0.0, 71.0 + b, 0.0])
            self.head_r = np.array([32.0, 29.0, 27.0])
            arm_r, hand_r, leg_r = (8.5, 7.0), 9.5, (8.5, 6.5)
            self.shoulder_f = np.array([28.0, 48.0, 4.0])
            self.shoulder_b = np.array([-28.0, 48.0, -5.0])
            self.hip_f = np.array([11.0, 22.0, 3.0])
            self.hip_b = np.array([-11.0, 22.0, -3.0])
        else:
            self.torso_c = np.array([0.0, 32.0 + b * 0.3, 0.0])
            self.torso_r = np.array([23.0, 16.0 + b, 19.0])
            self.head_c_body = np.array([0.0, 67.0 + b, 0.0])
            self.head_r = np.array([35.0, 32.0, 29.0])
            arm_r, hand_r, leg_r = (5.0, 3.9), 5.8, (6.5, 5.0)
            self.shoulder_f = np.array([21.0, 44.0, 4.0])
            self.shoulder_b = np.array([-21.0, 44.0, -4.0])
            self.hip_f = np.array([9.0, 21.0, 3.0])
            self.hip_b = np.array([-9.0, 21.0, -3.0])
        self.arm_r, self.hand_r, self.leg_r = arm_r, hand_r, leg_r
        # Body transform: bob, then lean around the feet.
        self.body = R(rot_z(-pose["lean"])) * T(0, pose["bob"], 0)
        yaw = 0.36 + pose["head_yaw"]
        self.head = self.body * T(*self.head_c_body) * R(rot_z(-pose["head_roll"])) * R(rot_y(yaw))
        self.torso = self.body * T(*self.torso_c) * R(rot_y(yaw * 0.6))
        cs = np.array(spec.get("cap_scale", (1.0, 1.0, 1.0)), dtype=np.float64)
        self.cap_scale = cs
        sx, sy = pose["cap_shift"]
        self.cap = (self.body * T(*self.head_c_body) * R(rot_z(-pose["head_roll"])) *
                    T(sx, 24.0 + sy, 0.0) * R(rot_z(-pose["cap_roll"])) *
                    R(rot_x(-(0.24 + pose["cap_tilt"]))) * R(rot_y(yaw * 0.5)))
        self.cap_squash = pose["cap_squash"]
        # Limbs in body space -> world points.
        sf, sb = self.shoulder_f, self.shoulder_b
        af, ab = pose["arm_f"], pose["arm_b"]
        self.arms = []
        for sh, arm in ((sf, af), (sb, ab)):
            e = sh + arm["elbow"]
            h = sh + arm["hand"]
            self.arms.append((self.body.apply(sh), self.body.apply(e), self.body.apply(h)))
        self.legs = []
        for hip, (dx, lift), sgn in ((self.hip_f, pose["leg_f"], 1), (self.hip_b, pose["leg_b"], -1)):
            ankle_body = np.array([hip[0] * 0.75 + dx, 6.0 + lift, hip[2]])
            hip_w = self.body.apply(hip)
            # Feet stay on the ground unless lifted: only the hip leans with the body.
            ankle_w = np.array([ankle_body[0] + (hip_w[0] - hip[0]) * 0.35, ankle_body[1] + pose["bob"] * 0.0, ankle_body[2]])
            if lift > 0:
                ankle_w[1] = 6.0 + lift
            knee = (hip_w + ankle_w) * 0.5 + np.array([2.5 + 0.25 * lift, 0.0, 0.0])
            self.legs.append((hip_w, knee, ankle_w))
        # Raised spots: unit directions + angular radii, in cap space.
        rng = np.random.default_rng(spec["seed"])
        self.spots = []
        for az, el, rad in SPOT_LAYOUTS[spec["spot_layout"]]:
            az = math.radians(az + rng.uniform(-6, 6))
            el = math.radians(el + rng.uniform(-4, 4))
            d = np.array([math.sin(az) * math.cos(el), math.sin(el), math.cos(az) * math.cos(el)])
            self.spots.append((d, rad * rng.uniform(0.9, 1.1), rng.uniform(0, 2 * math.pi), rng.uniform(0.06, 0.14)))
        self.spot_dirs = np.array([s[0] for s in self.spots])
        self.spot_rad = np.array([s[1] for s in self.spots])
        self.spot_phase = np.array([s[2] for s in self.spots])
        self.spot_wob = np.array([s[3] for s in self.spots])
        self.spot_cos_cut = np.cos(self.spot_rad * (1.0 + self.spot_wob + 0.05) + 0.05)
        self.spot_tan, self.spot_bit = [], []
        for d in self.spot_dirs:
            tangent = np.cross(d, [0.0, 1.0, 0.0])
            if np.linalg.norm(tangent) < 1e-6:
                tangent = np.array([1.0, 0.0, 0.0])
            tangent /= np.linalg.norm(tangent)
            self.spot_tan.append(tangent)
            self.spot_bit.append(np.cross(d, tangent))
        # Cap shape (cap space: rim plane at y = 0).
        self.cap_outer_r = np.array([55.0, 39.0, 50.0]) * cs
        self.cap_inner_c = np.array([0.0, -10.0, 0.0])
        self.cap_inner_r = np.array([48.0, 22.0, 43.0]) * cs
        self.hat = spec.get("hat")
        if self.hat == "flower":
            az, el = math.radians(-35.0), math.radians(52.0)
            d = np.array([math.sin(az) * math.cos(el), math.sin(el), math.cos(az) * math.cos(el)])
            # Point on the cap surface along d (ellipsoid), lifted a little.
            k = 1.0 / math.sqrt(np.sum((d / self.cap_outer_r) ** 2))
            self.flower_c = d * (k + 2.0)
            self.flower_n = d / np.linalg.norm(d)
            t = np.cross(self.flower_n, [0.0, 0.0, 1.0])
            self.flower_t = t / np.linalg.norm(t)
            self.flower_b = np.cross(self.flower_n, self.flower_t)

    def _hat_dist(self, P):
        """(distance, cap-space point, 'second colour' mask) of the hat; inf without one."""
        if not self.hat:
            return np.full(len(P), 1e9), None, None
        q = self.cap.to_local(P)
        q[:, 1] /= self.cap_squash
        top = self.cap_outer_r[1]
        cx, cz = self.cap_outer_r[0], self.cap_outer_r[2]
        y = q[:, 1]
        rxz = np.sqrt(q[:, 0] ** 2 + q[:, 2] ** 2)
        second = np.zeros(len(P), dtype=bool)
        if self.hat == "straw":
            brim = sd_ellipsoid(q - np.array([0.0, top * 0.74, 0.0]), np.array([cx * 0.98, 4.4, cz * 0.98]))
            crown = sd_ellipsoid(q - np.array([0.0, top * 0.88, 0.0]), np.array([24.0, 18.0, 22.0]))
            d = smin(brim, crown, 2.5)
            second = (y > top * 0.74 + 2.0) & (y < top * 0.74 + 6.5) & (rxz < 27.0)
        elif self.hat == "top":
            base = top * 0.8
            brim = sd_ellipsoid(q - np.array([0.0, base, 0.0]), np.array([31.0, 2.8, 28.0]))
            crown = np.maximum(rxz - 16.0, np.abs(y - (base + 15.0)) - 15.0)
            d = smin(brim, crown, 1.5)
            second = (y > base + 2.0) & (y < base + 6.5)
        elif self.hat == "beanie":
            shell = sd_ellipsoid(q - np.array([0.0, top * 0.5, 0.0]), np.array([cx * 0.8, 28.0, cz * 0.8]))
            d = smax(shell, top * 0.48 - y, 2.0)
            pom = sd_sphere(q, np.array([0.0, top * 0.5 + 30.0, 0.0]), 8.0)
            d = smin(d, pom, 3.0)
            # Ribbed cuff + stripes.
            second = ((y < top * 0.48 + 6.0) | (np.sin(y * 0.45) > 0.55)) & (y < top * 0.5 + 24.0)
        elif self.hat == "helmet":
            shell = sd_ellipsoid(q - np.array([0.0, top * 0.42, 0.0]), np.array([cx * 0.86, 31.0, cz * 0.86]))
            d = smax(shell, top * 0.42 - y, 1.5)
            rim = sd_ellipsoid(q - np.array([0.0, top * 0.44, 0.0]), np.array([cx * 0.92, 3.0, cz * 0.92]))
            d = smin(d, rim, 1.0)
            second = y < top * 0.44 + 3.5
        else:  # flower
            rel = q - self.flower_c
            u = rel @ self.flower_t
            v = rel @ self.flower_b
            w = rel @ self.flower_n
            d = np.full(len(P), 1e9)
            for i in range(5):
                a = i * 2.0 * math.pi / 5.0
                pc = np.array([math.cos(a) * 7.5, math.sin(a) * 7.5])
                dp = np.sqrt((u - pc[0]) ** 2 + (v - pc[1]) ** 2) / 6.0
                petal = (np.sqrt(dp ** 2 * 36.0 + (w / 1.8) ** 2 * 3.24) - 6.0) * 0.5
                d = np.minimum(d, petal)
            center = np.sqrt(u ** 2 + v ** 2 + (w - 1.5) ** 2) - 4.2
            d = smin(d, center, 1.0)
            second = center < 0.8
        return d, q, second

    # --- distance fields in unit (pre-scale) space ---
    def _spot_mask(self, q):
        """0..1 'inside a spot' for cap-space points q (soft edge, wobbly outline)."""
        nq = q / np.maximum(np.sqrt(rowdot(q, q)), 1e-9)[:, None]
        dots = nq @ self.spot_dirs.T
        m = np.zeros(len(q))
        for i in range(len(self.spot_dirs)):
            near = np.nonzero(dots[:, i] > self.spot_cos_cut[i])[0]
            if near.size == 0:
                continue
            ang = np.arccos(np.clip(dots[near, i], -1.0, 1.0))
            nn = nq[near]
            phi = np.arctan2(nn @ self.spot_bit[i], nn @ self.spot_tan[i])
            r = self.spot_rad[i] * (1.0 + self.spot_wob[i] * np.sin(3 * phi + self.spot_phase[i]) +
                                    0.05 * np.sin(5 * phi + 2 * self.spot_phase[i]))
            m[near] = np.maximum(m[near], np.clip((r - ang) / 0.045 + 0.5, 0.0, 1.0))
        return m

    def _cap_dist(self, P, with_spots=True):
        q = self.cap.to_local(P)
        q[:, 1] /= self.cap_squash
        outer = sd_ellipsoid(q, self.cap_outer_r)
        inner = sd_ellipsoid(q - self.cap_inner_c, self.cap_inner_r)
        d = smax(outer, -q[:, 1] - 3.0, 3.0)
        d = smax(d, -inner, 4.0)
        if with_spots:
            near = np.nonzero(d < 4.0)[0]
            if near.size:
                m = self._spot_mask(q[near])
                d[near] -= 1.6 * m * m * (3 - 2 * m)
        return d, q, inner

    def _stem_dist(self, P):
        hq = self.head.to_local(P)
        tq = self.torso.to_local(P)
        dh = sd_ellipsoid(hq, self.head_r)
        dt = sd_ellipsoid(tq, self.torso_r)
        # Cheeks push the grin out a little.
        ch = min(self.head_r[0], 40.0)
        dc1 = sd_sphere(hq, np.array([-0.5 * ch, -9.0, 0.66 * self.head_r[2]]), 9.0)
        dc2 = sd_sphere(hq, np.array([0.48 * ch, -7.0, 0.66 * self.head_r[2]]), 8.5)
        d = smin(dh, dt, 11.0)
        d = smin(d, np.minimum(dc1, dc2), 7.0)
        if self.boss:
            # Hulked out: pecs and shoulder bulges.
            dm = np.minimum(sd_sphere(tq, np.array([-12.0, 7.0, 14.0]), 12.5),
                            sd_sphere(tq, np.array([12.0, 7.0, 14.0]), 12.5))
            dm = np.minimum(dm, np.minimum(sd_sphere(tq, np.array([-26.0, 13.0, 0.0]), 11.5),
                                           sd_sphere(tq, np.array([26.0, 13.0, 0.0]), 11.5)))
            d = smin(d, dm, 6.0)
        return d, hq, tq

    def _limb_parts(self):
        """Primitive list for the limbs + a bounding sphere per limb."""
        if hasattr(self, "_limbs"):
            return self._limbs
        limbs = []
        rm = (self.arm_r[0] + self.arm_r[1]) * 0.5
        for sh, el, ha in self.arms:
            prims = [("cap", sh, el, self.arm_r[0], rm), ("cap", el, ha, rm, self.arm_r[1]),
                     ("sph", ha, self.hand_r)]
            limbs.append(prims)
        lm = (self.leg_r[0] + self.leg_r[1]) * 0.5
        for hip, knee, ank in self.legs:
            foot_c = ank + np.array([3.5, -2.0, 0.5]) * (1.5 if self.boss else 1.0)
            fr = np.array([9.5, 5.5, 7.5]) * (1.45 if self.boss else 1.0)
            prims = [("cap", hip, knee, self.leg_r[0], lm), ("cap", knee, ank, lm, self.leg_r[1]),
                     ("ell", foot_c, fr)]
            limbs.append(prims)
        out = []
        for prims in limbs:
            pts = []
            for pr in prims:
                if pr[0] == "cap":
                    pts += [(pr[1], pr[3]), (pr[2], pr[4])]
                elif pr[0] == "sph":
                    pts.append((pr[1], pr[2]))
                else:
                    pts.append((pr[1], float(max(pr[2]))))
            c = np.mean([p for p, _ in pts], axis=0)
            rad = max(np.linalg.norm(p - c) + r for p, r in pts)
            out.append((prims, c, rad))
        self._limbs = out
        return out

    def _limb_dist(self, P):
        d = np.full(len(P), 1e9)
        for prims, c, rad in self._limb_parts():
            db = sd_sphere(P, c, rad)       # lower bound of the limb's distance
            near = np.nonzero(db < 3.0)[0]
            if near.size == 0:
                d = np.minimum(d, db)
                continue
            Q = P[near]
            dn = np.full(len(near), 1e9)
            for pr in prims:
                if pr[0] == "cap":
                    dn = np.minimum(dn, sd_tapered_capsule(Q, pr[1], pr[2], pr[3], pr[4]))
                elif pr[0] == "sph":
                    dn = np.minimum(dn, sd_sphere(Q, pr[1], pr[2]))
                else:
                    dn = np.minimum(dn, sd_ellipsoid(Q - pr[1], pr[2]))
            db[near] = dn
            d = np.minimum(d, db)
        return d

    def dist_unit(self, P):
        dc, _, _ = self._cap_dist(P)
        ds, _, _ = self._stem_dist(P)
        dl = self._limb_dist(P)
        d = np.minimum(np.minimum(dc, ds), dl)
        if self.hat:
            d = np.minimum(d, self._hat_dist(P)[0])
        return d

    def dist(self, P):
        s = self.scale
        return self.dist_unit(P / s) * s

    def parts_unit(self, P):
        """Per-part distances + local coordinates, for materials (unit space)."""
        dc, cq, inner = self._cap_dist(P)
        ds, hq, tq = self._stem_dist(P)
        dl = self._limb_dist(P)
        dh, _, hat2 = self._hat_dist(P)
        return {"cap": dc, "cap_q": cq, "cap_inner": inner, "stem": ds, "head_q": hq, "torso_q": tq,
                "limb": dl, "body_q": self.body.to_local(P), "hat": dh, "hat_second": hat2}


# =============================================================================
# Ray marching + shading
# =============================================================================

FACE_SPAN = 0.84            # radians of head longitude covered by u = -1..1
FACE_V_SCALE = 0.8         # head heights covered by v = -1..1
_face_cache = {}
_noise_cache = {}


def face_texture(style, expr):
    key = (style, expr)
    if key not in _face_cache:
        _face_cache[key] = paint_face(style, expr)
    return _face_cache[key]


def noise_for(seed):
    if seed not in _noise_cache:
        _noise_cache[seed] = (Noise3(seed), Noise3(seed + 1000))
    return _noise_cache[seed]


def sample_tex(tex, u, v):
    """Bilinear lookup of an (N,N,C) texture at face coords u,v (-1..1), 0 outside."""
    n = tex.shape[0]
    col = (u + 1.0) * 0.5 * (n - 1)
    row = (1.0 - v) * 0.5 * (n - 1)
    out = []
    chans = tex.shape[2] if tex.ndim == 3 else 1
    for c in range(chans):
        ch = tex[..., c] if tex.ndim == 3 else tex
        out.append(ndi.map_coordinates(ch, [row, col], order=1, mode="constant", cval=0.0))
    return np.stack(out, axis=1)


def camera_basis():
    e = CAM_ELEVATION
    fwd = np.array([0.0, -math.sin(e), -math.cos(e)])
    right = np.array([1.0, 0.0, 0.0])
    up = np.array([0.0, math.cos(e), -math.sin(e)])
    return fwd, right, up


def view_to_world(v):
    fwd, right, up = camera_basis()
    v = normalize(v)
    return normalize(v[0] * right + v[1] * up - v[2] * fwd)


def march(model, ro, rd, t0, t1, eps, max_steps=140):
    t = t0.copy()
    hit = np.zeros(len(ro), dtype=bool)
    active = t0 < t1
    for _ in range(max_steps):
        idx = np.nonzero(active)[0]
        if idx.size == 0:
            break
        p = ro[idx] + rd * t[idx, None]
        d = model.dist(p)
        done = d < eps
        hit[idx[done]] = True
        step = np.where(done, 0.0, d * 0.8)
        t[idx] += step
        gone = t[idx] > t1[idx]
        active[idx[done | gone]] = False
    return hit, t


def calc_normals(model, P, h):
    k = np.array([[1, -1, -1], [-1, -1, 1], [-1, 1, -1], [1, 1, 1]], dtype=np.float64)
    n = np.zeros_like(P)
    for kk in k:
        n += kk * model.dist(P + kk * h)[:, None]
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def soft_shadow(model, P, L, s, k=7.0):
    res = np.ones(len(P))
    t = np.full(len(P), 1.2 * s)
    active = np.ones(len(P), dtype=bool)
    for _ in range(48):
        idx = np.nonzero(active)[0]
        if idx.size == 0:
            break
        h = model.dist(P[idx] + L * t[idx, None])
        res[idx] = np.minimum(res[idx], k * h / t[idx])
        t[idx] += np.clip(h, 0.5 * s, 8.0 * s)
        stop = (res[idx] < 0.0) | (t[idx] > 170.0 * s)
        active[idx[stop]] = False
    res = np.clip(res, 0.0, 1.0)
    return res * res * (3 - 2 * res)


def ambient_occlusion(model, P, N, s):
    occ = np.zeros(len(P))
    w = 1.0
    for h in (1.5, 4.0, 8.0, 13.0, 20.0):
        d = model.dist(P + N * (h * s))
        occ += (h * s - d) / (h * s) * w
        w *= 0.72
    return np.clip(1.0 - occ * 0.33, 0.0, 1.0)


def bump(N, grad, strength):
    g = grad - np.sum(grad * N, axis=1, keepdims=True) * N
    strength = np.asarray(strength, dtype=np.float64)
    if strength.ndim == 1:
        strength = strength[:, None]
    n2 = N - g * strength
    return n2 / np.maximum(np.linalg.norm(n2, axis=1, keepdims=True), 1e-9)


def noise_grad(fn, P, h=0.6):
    base = fn(P)
    g = np.zeros_like(P)
    for i in range(3):
        o = np.zeros(3)
        o[i] = h
        g[:, i] = (fn(P + o) - base) / h
    return base, g


def bowtie_mask(tq, torso_r):
    """Shopkeeper's bow tie on the torso front (torso-local coords)."""
    x = tq[:, 0]
    y = tq[:, 1] - torso_r[1] * 0.78
    front = tq[:, 2] > 0
    ax = np.abs(x)
    wing = (ax < 14.0) & (np.abs(y) < 2.5 + ax * 0.42) & (ax > 2.0)
    knot = (ax <= 3.6) & (np.abs(y) < 3.6)
    edge_w = (ax < 15.2) & (np.abs(y) < 3.6 + ax * 0.42) & (ax > 1.0)
    return front & (wing | knot), front & edge_w & ~(wing | knot), front & knot


def render_frame(char, frame, layout=None):
    """Renders one frame. layout = (scale, frame_w, frame_h, anchor_x, anchor_y, supersample)."""
    spec = CHARACTERS[char]
    boss = spec.get("boss", False)
    villager = spec.get("villager", False)
    if layout is None and villager:
        layout = (VILLAGER_SCALE, FRAME_W, FRAME_H, ANCHOR_X, ANCHOR_Y, SUPERSAMPLE)
    if layout is None:
        if boss:
            layout = (BOSS_SCALE, BOSS_FRAME_W, BOSS_FRAME_H, BOSS_ANCHOR_X, BOSS_ANCHOR_Y, 2)
        else:
            layout = (1.0, FRAME_W, FRAME_H, ANCHOR_X, ANCHOR_Y, SUPERSAMPLE)
    s, fw, fh, ax, ay, ss = layout
    pose = make_pose(frame, boss, villager)
    model = Model(spec, pose, s)
    W, H = fw * ss, fh * ss
    xs = (np.arange(W) + 0.5) / ss - ax
    ys = ay - (np.arange(H) + 0.5) / ss
    X, Y = np.meshgrid(xs, ys)
    fwd, right, up = camera_basis()
    ro = (X.reshape(-1, 1) * right + Y.reshape(-1, 1) * up) - fwd * 300.0 * s
    rd = fwd
    # Bounding box slab test.
    lo = np.array([-95.0, -6.0, -85.0]) * s
    hi = np.array([95.0, 150.0, 85.0]) * s
    with np.errstate(divide="ignore", invalid="ignore"):
        inv = 1.0 / np.where(np.abs(rd) < 1e-9, 1e-9, rd)
    ta = (lo - ro) * inv
    tb = (hi - ro) * inv
    t0 = np.max(np.minimum(ta, tb), axis=1)
    t1 = np.min(np.maximum(ta, tb), axis=1)
    t0 = np.maximum(t0, 0.0)
    hit, t = march(model, ro, rd, t0, t1, eps=0.02 * s)
    idx = np.nonzero(hit)[0]
    P = ro[idx] + rd * t[idx, None]
    N = calc_normals(model, P, 0.1 * s)
    Pu = P / s
    parts = model.parts_unit(Pu)
    dmat = np.stack([parts["cap"], parts["stem"], parts["limb"], parts["hat"]], axis=1)
    mat = np.argmin(dmat, axis=1)          # 0 cap, 1 stem, 2 limbs, 3 hat
    n_a, n_b = noise_for(spec["seed"])

    albedo = np.zeros((len(idx), 3))
    specular = np.zeros(len(idx))
    shininess = np.full(len(idx), 30.0)
    scatter = np.zeros(len(idx))
    emissive = np.zeros((len(idx), 3))
    face_pop = np.zeros(len(idx))        # decal coverage: lit flatter so faces read

    # --- cap ---
    cm = mat == 0
    cq = parts["cap_q"][cm]
    under = (parts["cap_inner"][cm] < 1.2) | (cq[:, 1] < -1.5)
    m_spot = model._spot_mask(cq)
    cap_lin = srgb_to_lin(spec["cap"])
    spot_lin = srgb_to_lin(spec["spots"])
    height = np.clip(cq[:, 1] / model.cap_outer_r[1], 0.0, 1.0)
    blot = n_a.fbm(cq, 0.09, 3)
    pores = n_b(cq, 0.85)
    tone = (0.72 + 0.42 * height) * (1.0 + 0.5 * blot)
    cap_col = cap_lin[None, :] * tone[:, None]
    cap_col *= (1.0 - 0.22 * np.clip((pores - 0.66) * 7.0, 0.0, 1.0))[:, None]
    spot_col = spot_lin[None, :] * (0.93 + 0.5 * blot[:, None]) * (1.0 - 0.1 * np.clip((pores - 0.66) * 5, 0, 1))[:, None]
    # A thin darker ring where each spot meets the cap.
    ring = np.clip(1.0 - np.abs(m_spot - 0.5) * 2.2, 0.0, 1.0)
    col = cap_col * (1 - m_spot[:, None]) + spot_col * m_spot[:, None]
    col *= (1.0 - 0.18 * ring)[:, None]
    gill_a = np.arctan2(cq[:, 0], cq[:, 2])
    gills = 0.5 + 0.5 * np.cos(gill_a * 64.0 + 2.0 * n_a(cq, 0.2))
    gill_col = srgb_to_lin((222, 196, 156))[None, :] * (0.72 + 0.28 * gills[:, None])
    # Underside towards the rim is the cap colour, the deep inside is gills.
    rimmy = np.clip((np.sqrt(cq[:, 0] ** 2 + cq[:, 2] ** 2) - 0.86 * model.cap_inner_r[0]) / 5.0, 0.0, 1.0)
    gill_col = gill_col * (1 - rimmy[:, None]) + cap_lin[None, :] * 0.8 * rimmy[:, None]
    col = np.where(under[:, None], gill_col, col)
    albedo[cm] = col
    specular[cm] = np.where(under, 0.05, 0.35 * (1 - m_spot) + 0.18 * m_spot)
    shininess[cm] = np.where(under, 8.0, 46.0)
    scatter[cm] = np.where(under, 0.15, 1.0 - 0.6 * m_spot)
    # Pore bumps on the cap.
    _, g = noise_grad(lambda q: n_b(q, 0.85), cq)
    nc = N[cm]
    # Grad is in cap space: rotate to world.
    gw = g @ model.cap.R.T
    N[cm] = bump(nc, gw, 0.45 * (1.0 - under) * (1.0 - 0.6 * m_spot))

    # --- stem (head + torso) ---
    sm = mat == 1
    bq = parts["body_q"][sm]
    hq = parts["head_q"][sm]
    tq = parts["torso_q"][sm]
    stem_lin = srgb_to_lin(spec["stem"])
    fib = n_a(bq * np.array([0.55, 0.045, 0.55]), 1.0)
    fib2 = n_b(bq * np.array([1.3, 0.11, 1.3]), 1.0)
    blotch = n_b.fbm(bq, 0.07, 2)
    yb = np.clip(bq[:, 1] / 100.0, 0.0, 1.0)
    shade = (0.94 + 0.1 * yb) * (1.0 + 0.09 * (fib - 0.5) + 0.05 * (fib2 - 0.5) + 0.1 * blotch)
    col = stem_lin[None, :] * shade[:, None]
    # Warmer, peachier skin up on the head; a touch more yellow toward the feet.
    col *= (np.array([1.03, 0.99, 0.93]) * yb[:, None] + np.array([1.0, 0.98, 0.9]) * (1 - yb[:, None]))
    spec_s = np.full(len(bq), 0.1)
    # Face decal.
    u = np.arctan2(hq[:, 0] / model.head_r[0], hq[:, 2] / model.head_r[2]) / FACE_SPAN
    v = hq[:, 1] / (model.head_r[1] * FACE_V_SCALE)
    ftex, fspec, fglow = face_texture(spec["face"], pose["expr"])
    fs = sample_tex(ftex, u, v)
    fsp = sample_tex(fspec[..., None], u, v)[:, 0]
    fgl = sample_tex(fglow[..., None], u, v)[:, 0] * (hq[:, 2] > -2.0)
    a = fs[:, 3] * (hq[:, 2] > -2.0)
    face_lin = srgb_to_lin(fs[:, :3] * 255.0)
    col = col * (1 - a[:, None]) + face_lin * a[:, None]
    spec_s = spec_s * (1 - a) + fsp * 0.9 * a
    if spec.get("bowtie"):
        tie, tie_edge, knot = bowtie_mask(tq, model.torso_r)
        tie_col = srgb_to_lin((236, 178, 40)) * np.where(knot, 0.85, 1.0)[:, None]
        col = np.where(tie[:, None], tie_col, col)
        col = np.where(tie_edge[:, None], srgb_to_lin(INK)[None, :], col)
        spec_s = np.where(tie, 0.5, spec_s)
    albedo[sm] = col
    emissive[sm] = np.array([1.0, 0.16, 0.06])[None, :] * (0.9 * fgl)[:, None]
    scatter[sm] = 0.35 * (1 - a)
    face_pop[sm] = a
    specular[sm] = spec_s
    shininess[sm] = 22.0 + 40.0 * a
    _, g = noise_grad(lambda q: n_a(q * np.array([0.55, 0.045, 0.55]), 1.0), bq)
    gw = g @ model.body.R.T
    N[sm] = bump(N[sm], gw, 0.75 * (1 - a))

    # --- limbs ---
    lm = mat == 2
    limb_lin = srgb_to_lin(spec["limbs"])
    lq = Pu[lm]
    albedo[lm] = limb_lin[None, :] * (1.0 + 0.25 * n_a.fbm(lq, 0.3, 2))[:, None]
    specular[lm] = 0.55
    shininess[lm] = 38.0

    # --- hat (villagers) ---
    hm = mat == 3
    if np.any(hm):
        hat_lin = srgb_to_lin(spec.get("hat_col", (200, 170, 110)))
        hat2_lin = srgb_to_lin(spec.get("hat_col2", spec.get("hat_col", (200, 170, 110))))
        second = parts["hat_second"][hm]
        hq2 = Pu[hm]
        weave = 1.0 + 0.16 * (n_b(hq2 * np.array([1.0, 2.5, 1.0]), 0.9) - 0.5)
        col = np.where(second[:, None], hat2_lin[None, :], hat_lin[None, :]) * weave[:, None]
        albedo[hm] = col
        metal = spec.get("hat") in ("helmet",)
        specular[hm] = 0.7 if metal else (0.4 if spec.get("hat") == "top" else 0.15)
        shininess[hm] = 60.0 if metal else 20.0
        scatter[hm] = 0.0

    # --- lighting ---
    L = view_to_world(KEY_DIR_VIEW)
    Rim = view_to_world(RIM_DIR_VIEW)
    V = -fwd
    world_up = np.array([0.0, 1.0, 0.0])
    sh = soft_shadow(model, P + N * 0.3 * s, L, s)
    ao = ambient_occlusion(model, P, N, s)
    ndl = np.clip(N @ L, 0.0, 1.0)
    key_vis = 0.32 + 0.68 * sh
    key = KEY_COL[None, :] * (ndl * key_vis)[:, None]
    sky = SKY_COL[None, :] * (SKY_AMOUNT * (0.55 + 0.45 * (N @ world_up)) * ao)[:, None]
    bounce = GROUND_COL[None, :] * (0.14 * np.clip(-(N @ world_up), 0.0, 1.0) * ao)[:, None]
    ndv = np.clip(N @ V, 0.0, 1.0)
    rim = RIM_COL[None, :] * (0.55 * (1 - ndv) ** 3 * np.clip(N @ Rim + 0.2, 0.0, 1.0) * np.sqrt(ao))[:, None]
    Hh = normalize(L + V)
    spec_term = KEY_COL[None, :] * (specular * np.power(np.clip(N @ Hh, 0.0, 1.0), shininess) * sh *
                                    (shininess + 8) / 40.0)[:, None]
    wrap = np.clip((N @ L + 0.55) / 1.55, 0.0, 1.0) - ndl
    glow = np.where((mat == 0)[:, None], (cap_lin + np.array([0.25, 0.05, 0.02]))[None, :],
                    np.array([[1.0, 0.62, 0.38]]))
    sss = glow * (scatter * (0.55 * wrap * key_vis + 0.25 * (1 - ndv) ** 2 * ao))[:, None]
    light = key + sky + bounce
    # Faces are lit a little flatter than the body so the ink always reads.
    light = light * (1 - 0.35 * face_pop[:, None]) + 0.35 * face_pop[:, None] * 0.95
    color = albedo * light + spec_term + rim * (0.35 + albedo) + sss * albedo * 1.4 + emissive
    color *= (0.62 + 0.38 * ao)[:, None]
    # Filmic-ish shoulder, then sRGB.
    color = color * 1.08
    color = color / (1.0 + 0.18 * color)
    rgb_hit = lin_to_srgb(color)

    # --- assemble at supersampled resolution ---
    img = np.zeros((H * W, 3))
    img[idx] = rgb_hit
    mask = hit.reshape(H, W)
    img = img.reshape(H, W, 3)
    depth = np.where(hit, t, np.inf).reshape(H, W)
    ink = np.array(INK) / 255.0
    # Inner ink lines at depth steps (outline of whatever is in front).
    r = max(1, int(round(INNER_LINE_PX * ss)))
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
    disk = (xx * xx + yy * yy) <= r * r + 0.5
    dmin = ndi.minimum_filter(depth, footprint=disk, mode="constant", cval=np.inf)
    with np.errstate(invalid="ignore"):
        inner = mask & ((depth - dmin) > 5.0 * s)
    img = np.where(inner[..., None], ink * 0.92 + img * 0.08, img)
    # Silhouette outline.
    dist_out = ndi.distance_transform_edt(~mask)
    out_a = np.clip(OUTLINE_PX * ss - dist_out + 0.5, 0.0, 1.0)
    alpha = np.where(mask, 1.0, out_a)
    img = np.where(mask[..., None], img, ink)
    # Downsample (premultiplied box filter).
    pre = img * alpha[..., None]
    pre = pre.reshape(fh, ss, fw, ss, 3).mean(axis=(1, 3))
    a = alpha.reshape(fh, ss, fw, ss).mean(axis=(1, 3))
    rgb = np.where(a[..., None] > 1e-6, pre / np.maximum(a[..., None], 1e-6), 0.0)
    out = np.concatenate([rgb, a[..., None]], axis=2)
    return (np.clip(out, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


# =============================================================================
# Sheets
# =============================================================================

# Big single renders for menus (title screen, results): 3x the in-game size.
PORTRAITS = [("player", "idle_a"), ("neighbor", "idle_a"), ("buddy", "idle_a"), ("player", "strike"),
             ("neighbor", "windup")]
PORTRAIT_LAYOUT = (3.0, 480, 432, 240, 420, 2)


def frames_for(char):
    return BOSS_FRAMES if CHARACTERS[char].get("boss") else FRAMES


def _job(args):
    char, frame, layout = args
    return char, frame, layout, render_frame(char, frame, layout)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--only", nargs="*", help="character names (default: all)")
    ap.add_argument("--frames", nargs="*", help="only these frames (preview only, no sheets written)")
    ap.add_argument("--preview", help="folder for enlarged preview PNGs")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 1)
    args = ap.parse_args()
    chars = args.only or list(CHARACTERS)
    jobs = [(c, f, None) for c in chars for f in frames_for(c) if not args.frames or f in args.frames]
    # Big boss frames first, so no worker idles at the end.
    jobs.sort(key=lambda j: not CHARACTERS[j[0]].get("boss", False))
    if not args.frames:
        jobs = [(c, f, PORTRAIT_LAYOUT) for c, f in PORTRAITS if c in chars] + jobs
    if args.jobs > 1:
        with Pool(args.jobs) as pool:
            results = pool.map(_job, jobs, chunksize=1)
    else:
        results = [_job(j) for j in jobs]
    by_char = {}
    os.makedirs(OUT_DIR, exist_ok=True)
    for char, frame, layout, img in results:
        if layout is PORTRAIT_LAYOUT or layout == PORTRAIT_LAYOUT:
            name = "portrait_%s%s.png" % (char, "" if frame == "idle_a" else "_" + frame)
            path = os.path.join(OUT_DIR, name)
            Image.fromarray(img, "RGBA").save(path, optimize=True)
            print("wrote", os.path.relpath(path, ROOT), img.shape[1], "x", img.shape[0])
            continue
        by_char.setdefault(char, {})[frame] = img
    for char, frames in by_char.items():
        names = [f for f in frames_for(char) if f in frames]
        strip = np.concatenate([frames[f] for f in names], axis=1)
        if "roll" in frames:
            ys = np.nonzero(frames["roll"][..., 3] > 8)[0]
            print("  %s roll frame: rows %d..%d, centre row %.1f" % (char, ys.min(), ys.max(), (ys.min() + ys.max()) / 2))
        if not args.frames:
            path = os.path.join(OUT_DIR, char + ".png")
            Image.fromarray(strip, "RGBA").save(path, optimize=True)
            print("wrote", os.path.relpath(path, ROOT), strip.shape[1], "x", strip.shape[0])
        if args.preview:
            os.makedirs(args.preview, exist_ok=True)
            bg = Image.new("RGBA", (strip.shape[1], strip.shape[0]), (112, 170, 84, 255))
            bg.alpha_composite(Image.fromarray(strip, "RGBA"))
            bg = bg.resize((bg.width * 3, bg.height * 3), Image.NEAREST)
            bg.save(os.path.join(args.preview, char + "_preview.png"))


if __name__ == "__main__":
    sys.exit(main())
