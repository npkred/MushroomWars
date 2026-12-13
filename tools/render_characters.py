#!/usr/bin/env python3
"""Render the v0.6 "pre-rendered 3D" mushroom characters with troll faces.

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

The face is painted as bold rage-comic ink (an original smug "troll" grin, NOT a
tracing of the Trollface image) into a texture with PIL and wrapped around the
head, so it follows the head's curvature, shadows and lighting.

Output (all at 2x, shown at scale 0.5 in Godot), one row of frames per sheet:
  assets/sprites/characters/hd/{player,neighbor,helper_red,helper_blue,shopkeeper}.png
      FRAME_W x FRAME_H = 160 x 144, feet (anchor) at (80, 140)
  assets/sprites/characters/hd/boss_mega_blue.png
      352 x 320 frames, feet (anchor) at (176, 314)
Frame order (same in every sheet, see FRAMES and docs/swarm/a1-characters.md):
  0 idle_a  1 idle_b  2-5 walk  6 windup  7 strike  8 hurt  9 ko  10 roll
  (boss: 0-1 idle, 2-5 walk, 6 windup, 7 slam, 8 hurt, 9 ko; no roll)
v0.7 (V1 village): villager sheets (VILLAGERS below) with hats, other cap
shades and their own original grins; same 11-frame layout, but frame 6 is a
CHEER (arms up, laughing) and frame 7 an AIM (arms forward, for militia guns):
  assets/sprites/characters/hd/villager_{red,blue}_<n>.png
Plus single big menu renders (3x the sheet resolution, 480 x 432, feet at (240, 420)):
  assets/sprites/characters/hd/portrait_{player,neighbor,player_strike,neighbor_windup}.png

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
from PIL import Image, ImageDraw, ImageFilter  # noqa: E402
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
# Faces: bold ink painted into a texture (u, v in -1..1), wrapped on the head
# =============================================================================

FACE_TEX = 512           # final face texture size
FACE_SS = 4              # drawn at FACE_TEX * FACE_SS, then downsampled
C_INK = (18, 10, 6, 255)
C_TEETH = (246, 238, 214, 255)
C_TEETH_SHADE = (196, 182, 156, 255)
C_MOUTH = (74, 12, 16, 255)
C_TONGUE = (226, 96, 106, 255)
C_SCLERA = (250, 246, 236, 255)
C_GOLD = (246, 196, 64, 255)
C_BLUSH = (232, 92, 70)
C_SWEAT = (150, 205, 245, 255)
C_VEIN = (215, 40, 40, 255)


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
        outline = np.concatenate([left, right[::-1]], axis=0)
        self.poly(outline, color, spec)
        if caps:
            for i in (0, n - 1):
                if widths[i] > 0.004:
                    self.dot(pts[i], widths[i] * 0.5, color, spec)

    def glow_dot(self, c, r, amount=255):
        x, y = self.px([c])[0]
        self.dg.ellipse([x - self.w(r), y - self.w(r), x + self.w(r), y + self.w(r)], fill=amount)

    def blush_spot(self, c, rx, ry, amount=150):
        x, y = self.px([c])[0]
        self.db.ellipse([x - self.w(rx), y - self.w(ry), x + self.w(rx), y + self.w(ry)], fill=amount)

    def finish(self):
        """Returns (rgba float 0..1 (H,W,4) straight alpha, spec (H,W), glow (H,W))."""
        blush = self.blush.filter(ImageFilter.GaussianBlur(self.S * 0.035))
        glow = self.glow.filter(ImageFilter.GaussianBlur(self.S * 0.012))
        size = (FACE_TEX, FACE_TEX)
        rgba = np.asarray(self.img.resize(size, Image.LANCZOS), dtype=np.float64) / 255.0
        spec = np.asarray(self.spec.resize(size, Image.LANCZOS), dtype=np.float64) / 255.0
        bl = np.asarray(blush.resize(size, Image.LANCZOS), dtype=np.float64) / 255.0
        # Blush sits under the ink: composite it into the decal as a soft tint.
        bcol = np.array(C_BLUSH) / 255.0
        a = rgba[..., 3:4]
        b = bl[..., None] * 0.55
        col = rgba[..., :3] * a + bcol * b * (1 - a)
        alpha = a + b * (1 - a)
        rgb = np.where(alpha > 1e-6, col / np.maximum(alpha, 1e-6), 0.0)
        gl = np.asarray(glow.resize(size, Image.LANCZOS), dtype=np.float64) / 255.0
        return np.concatenate([rgb, alpha], axis=2), spec, gl


# --- Face parts -------------------------------------------------------------
# Face space: the face looks toward +u (the character faces right on screen).
# Eyes sit around v = 0.32, the grin spans v = 0.1 .. -0.62.

def _eye_squint(f, cx, cy, w, h, look=(0.35, 0.1), lid_drop=0.0, pupil=0.055, lid_w=0.075,
                lower_w=0.045, sclera=True, outer_up=1.0, iris=None):
    """Smug squinted eye: heavy arched upper lid, cheek-pushed lower lid."""
    sgn = 1.0 if cx >= 0 else -1.0
    left = (cx - w, cy + 0.01 * outer_up * (-sgn))
    right = (cx + w, cy + 0.01 * outer_up * sgn)
    top = cy + h - lid_drop
    upper = bez(left, (cx - w * 0.5, top + 0.02), (cx + w * 0.5, top), right)
    lower = bez(right, (cx + w * 0.45, cy - h * 0.75), (cx - w * 0.45, cy - h * 0.6), left)
    if sclera:
        f.poly(np.concatenate([upper, lower]), C_SCLERA, spec=110)
        # Pupil, clipped to the eye opening: drawn as a dot, then the lids paint over.
        px = cx + w * look[0]
        py = cy - h * 0.1 + h * look[1]
        if iris is not None:
            f.dot((px, py), pupil * 1.7, iris, spec=200)
            f.glow_dot((px, py), pupil * 2.0)
        f.dot((px, py), pupil, C_INK, spec=90)
        f.dot((px - pupil * 0.35, py + pupil * 0.4), pupil * 0.32, (255, 255, 255, 255), spec=255)
        # Re-cover what pokes out of the opening with skin-coloured nothing: we
        # simply redraw the lids thick enough to hide the pupil overflow.
    f.stroke(upper, lid_w * 0.5, lid_w * 0.6, wmid=lid_w * 1.25)
    f.stroke(lower, lower_w * 0.4, lower_w * 0.4, wmid=lower_w)


def _eye_mask_fill(f, upper, lower):
    f.poly(np.concatenate([upper, lower]), C_SCLERA, spec=110)


def _brow(f, pts, w=0.085, color=C_INK):
    f.stroke(pts, w * 0.35, w * 0.55, wmid=w * 1.2, color=color)


def _crescent_grin(f, left, right, upper_dip, lower_dip, teeth="square", n_teeth=9,
                   gold=None, gap=None, buck=False, lip_w=0.07, bite=0.45):
    """The big crescent grin: both lips curve up into the cheeks."""
    lx, ly = left
    rx, ry = right
    upper = bez(left, (lx + (rx - lx) * 0.25, upper_dip), (lx + (rx - lx) * 0.72, upper_dip + 0.02), right, n=60)
    lower = bez(right, (lx + (rx - lx) * 0.75, lower_dip), (lx + (rx - lx) * 0.25, lower_dip + 0.03), left, n=60)
    outline = np.concatenate([upper, lower])
    lower_fwd = lower[::-1]
    if teeth == "sharp":
        f.poly(outline, C_MOUTH, spec=160)
        mid = upper * (1 - bite) + lower_fwd * bite
        # Upper fangs hang from the upper lip, lower fangs rise between them.
        nt = n_teeth
        for k in range(nt):
            s0, s1 = k / nt, (k + 1) / nt
            i0, i1 = int(s0 * 59), int(s1 * 59)
            im = (i0 + i1) // 2
            tip = upper[im] * 0.15 + lower_fwd[im] * 0.85 if k % 2 == 0 else mid[im]
            tri = np.array([upper[i0], upper[i1], tip * 0.5 + mid[im] * 0.5 if k % 2 else tip])
            tri = np.array([upper[i0], upper[i1], mid[im] * 0.35 + lower_fwd[im] * 0.65])
            f.poly(tri, C_TEETH, spec=200)
        for k in range(nt - 1):
            s0, s1 = (k + 0.5) / nt, (k + 1.5) / nt
            i0, i1 = int(s0 * 59), int(s1 * 59)
            im = (i0 + i1) // 2
            tri = np.array([lower_fwd[i0], lower_fwd[i1], upper[im] * 0.6 + mid[im] * 0.4])
            f.poly(tri, C_TEETH_SHADE, spec=180)
        for k in range(nt):
            i0, i1 = int(k / nt * 59), int((k + 1) / nt * 59)
            im = (i0 + i1) // 2
            f.stroke(np.array([upper[i0], mid[im] * 0.35 + lower_fwd[im] * 0.65, upper[i1]]), 0.018, 0.018, caps=False)
    else:
        f.poly(outline, C_TEETH, spec=200)
        mid = upper * (1 - bite) + lower_fwd * bite
        # Shade the deep corners of the mouth.
        for side in (0, 1):
            idx = slice(0, 9) if side == 0 else slice(51, 60)
            corner = np.concatenate([upper[idx], lower_fwd[idx][::-1]])
            f.poly(corner, C_TEETH_SHADE, spec=150)
        if gold is not None:
            i0, i1 = int(gold[0] * 59), int(gold[1] * 59)
            f.poly(np.concatenate([upper[i0:i1 + 1], mid[i0:i1 + 1][::-1]]), C_GOLD, spec=255)
        if gap is not None:
            i0, i1 = int(gap[0] * 59), int(gap[1] * 59)
            f.poly(np.concatenate([lower_fwd[i0:i1 + 1], mid[i0:i1 + 1][::-1]]), C_MOUTH, spec=150)
        if buck:
            # Two big front teeth hang below the bite line.
            c0, c1, c2 = 22, 30, 38
            for a, b in ((c0, c1), (c1, c2)):
                tooth = np.concatenate([mid[a:b + 1], (mid[a:b + 1] * 0.45 + lower_fwd[a:b + 1] * 0.55)[::-1]])
                f.poly(tooth, C_TEETH, spec=220)
                f.stroke(np.concatenate([mid[a:a + 1], (mid[a:b + 1] * 0.45 + lower_fwd[a:b + 1] * 0.55), mid[b:b + 1]]),
                         0.018, 0.018, caps=False)
        # Bite line between the rows, and the tooth separators.
        f.stroke(mid[3:-3], 0.022, 0.022, wmid=0.032)
        for k in range(1, n_teeth):
            s = k / n_teeth
            i = int(s * 59)
            if buck and 22 <= i <= 38:
                continue
            top_pt = upper[i]
            m = mid[i]
            bot = lower_fwd[i]
            f.stroke(np.array([top_pt, m]), 0.016, 0.012, caps=False)
            j = int(min(59, (s + 0.5 / n_teeth) * 59))
            f.stroke(np.array([mid[j], lower_fwd[j]]), 0.012, 0.016, caps=False)
    f.stroke(upper, lip_w * 0.45, lip_w * 0.45, wmid=lip_w)
    f.stroke(lower, lip_w * 0.45, lip_w * 0.45, wmid=lip_w * 1.15)
    return upper, lower


def _cheek_creases(f, left, right, w=0.045, lift=1.0):
    lx, ly = left
    rx, ry = right
    # Smile folds hugging the mouth corners, curling up toward the eyes.
    f.stroke(bez((lx - 0.02, ly - 0.16), (lx - 0.14, ly - 0.02), (lx - 0.12, ly + 0.14 * lift), (lx - 0.03, ly + 0.24 * lift)),
             w * 0.2, w * 0.3, wmid=w)
    f.stroke(bez((rx + 0.02, ry - 0.16), (rx + 0.13, ry - 0.02), (rx + 0.11, ry + 0.14 * lift), (rx + 0.03, ry + 0.24 * lift)),
             w * 0.2, w * 0.3, wmid=w)
    # Little dimple ticks at the corners.
    f.stroke(np.array([(lx + 0.01, ly + 0.0), (lx - 0.05, ly + 0.05)]), w * 0.8, w * 0.2)
    f.stroke(np.array([(rx - 0.01, ry + 0.0), (rx + 0.05, ry + 0.05)]), w * 0.8, w * 0.2)


def _chin(f, y=-0.74, w=0.04):
    f.stroke(bez((-0.16, y + 0.03), (-0.06, y - 0.03), (0.06, y - 0.03), (0.17, y + 0.03)), w * 0.2, w * 0.2, wmid=w)


def _nose(f, x=0.06, y=0.14, w=0.045):
    f.stroke(bez((x - 0.02, y + 0.12), (x + 0.07, y + 0.02), (x + 0.06, y - 0.06), (x - 0.04, y - 0.05)), w * 0.3, w * 0.4, wmid=w)
    f.dot((x - 0.07, y - 0.035), 0.016, C_INK)


def _forehead(f, y=0.78, w=0.032, count=2):
    for i in range(count):
        yy = y + i * 0.06
        f.stroke(bez((-0.22, yy), (-0.08, yy + 0.04), (0.08, yy - 0.02), (0.22, yy + 0.03)), w * 0.2, w * 0.2, wmid=w)


def _crows_feet(f, x, y, sgn, w=0.026):
    for i, dy in enumerate((0.05, -0.01, -0.07)):
        f.stroke(np.array([(x, y + dy * 0.6), (x + sgn * 0.08, y + dy)]), w, w * 0.3)


def _glabella(f, y=0.55, w=0.03):
    f.stroke(np.array([(-0.03, y - 0.06), (-0.015, y + 0.06)]), w * 0.4, w)
    f.stroke(np.array([(0.035, y - 0.05), (0.025, y + 0.06)]), w * 0.4, w)


def _x_eye(f, cx, cy, s=0.11, w=0.06):
    f.stroke(np.array([(cx - s, cy + s), (cx + s, cy - s)]), w, w)
    f.stroke(np.array([(cx - s, cy - s), (cx + s, cy + s)]), w, w)


def _spiral_eye(f, cx, cy, r=0.12, w=0.035, turns=2.3):
    a = np.linspace(0, turns * 2 * math.pi, 120)
    rr = r * (0.12 + 0.88 * a / a[-1])
    pts = np.stack([cx + rr * np.cos(a), cy + rr * np.sin(a)], axis=1)
    f.stroke(pts, w * 0.5, w)


def _squeeze_eye(f, cx, cy, sgn, s=0.11, w=0.07):
    """>_< : a chevron pointing at the nose, plus strain ticks."""
    tip = (cx - sgn * s * 0.7, cy)
    f.stroke(np.array([(cx + sgn * s, cy + s * 0.7), tip, (cx + sgn * s, cy - s * 0.6)]), w * 0.6, w * 0.6, wmid=w)
    for dy in (0.08, 0.0, -0.08):
        f.stroke(np.array([(cx + sgn * (s + 0.03), cy + dy * 1.1), (cx + sgn * (s + 0.09), cy + dy * 1.6)]), 0.025, 0.012)


def _round_eye(f, cx, cy, rx, ry, look=(0.3, 0.0), pupil=0.06, w=0.05, lid=None):
    f.dot((cx, cy), rx, C_SCLERA, spec=110, ry=ry)
    px, py = cx + rx * look[0], cy + ry * look[1]
    f.dot((px, py), pupil, C_INK, spec=90)
    f.dot((px - pupil * 0.35, py + pupil * 0.4), pupil * 0.33, (255, 255, 255, 255), spec=255)
    f.stroke(ellipse_pts((cx, cy), rx, ry, n=80), w, w, caps=False)
    if lid is not None:
        # Heavy upper lid: fill the top part of the eye with ink.
        a = np.linspace(0, math.pi, 40)
        top = np.stack([cx + rx * np.cos(a), cy + ry * np.sin(a)], axis=1)
        cut = cy + ry * lid
        f.poly(np.concatenate([top, np.array([(cx - rx, cut), (cx + rx, cut)])]), C_INK, spec=60)


def _yell_mouth(f, sharp=False, w=0.075, wide=1.0):
    """RAGE: mouth ripped open, teeth top and bottom, tongue."""
    top = bez((-0.6 * wide, 0.08), (-0.25, 0.2), (0.3, 0.2), (0.66 * wide, 0.1), n=60)
    bot = bez((0.66 * wide, 0.1), (0.55, -0.78), (-0.5, -0.8), (-0.6 * wide, 0.08), n=60)
    outline = np.concatenate([top, bot])
    f.poly(outline, C_MOUTH, spec=170)
    # Throat darkness + tongue.
    f.dot((0.03, -0.38), 0.3, (40, 6, 8, 255), spec=150, ry=0.2)
    f.dot((0.05, -0.52), 0.33, C_TONGUE, spec=210, ry=0.15)
    f.stroke(bez((0.05, -0.42), (0.06, -0.5), (0.05, -0.56), (0.04, -0.62)), 0.02, 0.01)
    # Upper teeth band.
    band = top[6:-6]
    lower_band = band + np.array([0.0, -0.13])
    if sharp:
        for k in range(len(band) - 1):
            if k % 5 == 0 and k + 5 < len(band):
                tri = np.array([band[k], band[k + 5], (band[k] + band[k + 5]) * 0.5 + np.array([0, -0.17])])
                f.poly(tri, C_TEETH, spec=220)
    else:
        f.poly(np.concatenate([band, lower_band[::-1]]), C_TEETH, spec=220)
        for k in range(1, 8):
            i = int(k / 8 * (len(band) - 1))
            f.stroke(np.array([band[i], lower_band[i]]), 0.016, 0.012, caps=False)
    # Lower teeth.
    lb = bot[12:-12]
    ub = lb + np.array([0.0, 0.11])
    if sharp:
        for k in range(0, len(lb) - 5, 5):
            tri = np.array([lb[k], lb[k + 5], (lb[k] + lb[k + 5]) * 0.5 + np.array([0, 0.15])])
            f.poly(tri, C_TEETH_SHADE, spec=200)
    else:
        f.poly(np.concatenate([lb, ub[::-1]]), C_TEETH_SHADE, spec=200)
        for k in range(1, 6):
            i = int(k / 6 * (len(lb) - 1))
            f.stroke(np.array([lb[i], ub[i]]), 0.014, 0.012, caps=False)
    f.stroke(top, w * 0.5, w * 0.5, wmid=w)
    f.stroke(bot, w * 0.5, w * 0.5, wmid=w * 1.2)


def _grimace(f, w=0.065):
    """PAIN: wide wobbly clenched-teeth grimace."""
    xs = np.linspace(-0.6, 0.62, 60)
    top = np.stack([xs, -0.02 + 0.05 * np.sin(xs * 13) - 0.08 * (xs ** 2)], axis=1)
    bot = np.stack([xs[::-1], -0.42 + 0.05 * np.sin(xs[::-1] * 11 + 1) + 0.12 * (xs[::-1] ** 2)], axis=1)
    f.poly(np.concatenate([top, bot]), C_TEETH, spec=200)
    mid = (top + bot[::-1]) * 0.5
    f.stroke(mid[2:-2], 0.024, 0.024)
    for k in range(1, 9):
        i = int(k / 9 * 59)
        f.stroke(np.array([top[i], bot[::-1][i]]), 0.016, 0.016, caps=False)
    f.stroke(top, w * 0.6, w * 0.6, wmid=w)
    f.stroke(bot, w * 0.6, w * 0.6, wmid=w)
    # Strain lines at the corners.
    for sgn in (-1, 1):
        x = 0.64 * sgn
        for dy in (0.05, -0.12, -0.3):
            f.stroke(np.array([(x, -0.2 + dy * 0.4), (x + 0.1 * sgn, -0.2 + dy)]), 0.03, 0.012)


def _ko_mouth(f, w=0.06):
    top = bez((-0.45, -0.12), (-0.2, 0.02), (0.2, -0.22), (0.5, -0.06), n=50)
    bot = bez((0.5, -0.06), (0.35, -0.5), (-0.3, -0.42), (-0.45, -0.12), n=50)
    f.poly(np.concatenate([top, bot]), C_MOUTH, spec=160)
    # Tongue lolling out over the lower lip, toward the facing side.
    tongue = bez((0.0, -0.3), (0.05, -0.8), (0.42, -0.85), (0.38, -0.3), n=50)
    f.poly(tongue, C_TONGUE, spec=220)
    f.stroke(bez((0.18, -0.34), (0.2, -0.5), (0.22, -0.62), (0.24, -0.7)), 0.022, 0.012)
    f.stroke(tongue, 0.035, 0.035, caps=False)
    f.stroke(top, w * 0.5, w * 0.5, wmid=w)
    f.stroke(bot[:30], w * 0.5, w * 0.6, wmid=w)
    # One sad tooth.
    f.poly(np.array([(-0.18, -0.06), (-0.06, -0.1), (-0.09, -0.2), (-0.17, -0.18)]), C_TEETH, spec=220)
    f.stroke(np.array([(-0.18, -0.06), (-0.17, -0.18), (-0.09, -0.2), (-0.06, -0.1)]), 0.016, 0.016, caps=False)


def _moustache(f, y=-0.02, w=1.0):
    for sgn in (-1, 1):
        pts = bez((0.02 * sgn, y + 0.06), (0.25 * sgn, y + 0.1), (0.45 * sgn, y - 0.05), (0.58 * sgn, y + 0.16), n=40)
        f.stroke(pts, 0.11 * w, 0.02, wmid=0.12 * w)
        curl = ellipse_pts((0.6 * sgn, y + 0.24), 0.06, 0.07, a0=-math.pi / 2 if sgn > 0 else -math.pi / 2,
                           a1=math.pi if sgn > 0 else -2 * math.pi, n=30)
        f.stroke(curl, 0.03, 0.012)


def _sweat(f, x=-0.72, y=0.58):
    drop = np.concatenate([
        bez((x, y + 0.16), (x - 0.03, y + 0.06), (x - 0.09, y - 0.02), (x - 0.06, y - 0.08), n=20),
        ellipse_pts((x, y - 0.06), 0.065, 0.065, a0=math.pi, a1=2 * math.pi, n=20),
        bez((x + 0.06, y - 0.08), (x + 0.09, y - 0.02), (x + 0.03, y + 0.06), (x, y + 0.16), n=20)])
    f.poly(drop, C_SWEAT, spec=255)
    f.stroke(drop, 0.022, 0.022, caps=False)
    f.dot((x - 0.02, y - 0.04), 0.018, (255, 255, 255, 255), spec=255)


def _vein(f, x=-0.62, y=0.82, s=0.09):
    """Comic anger mark."""
    for a in range(4):
        ang = a * math.pi / 2 + math.pi / 4
        c = np.array([x + math.cos(ang) * s * 0.75, y + math.sin(ang) * s * 0.75])
        d = np.array([math.cos(ang + math.pi / 2), math.sin(ang + math.pi / 2)]) * s * 0.55
        f.stroke(quad(c - d, c - np.array([math.cos(ang), math.sin(ang)]) * s * 0.55, c + d), 0.045, 0.045, color=C_VEIN, spec=120)


# --- Expressions per face style ------------------------------------------------

FACE_STYLES = ("hero", "evil", "goofy", "minion", "salesman", "boss",
               "cheery", "sleepy", "toothy", "elder", "derp")
EXPRESSIONS = ("smug", "smug_b", "rage", "pain", "ko", "roll", "cheer")
VILLAGER_FACES = ("cheery", "sleepy", "toothy", "elder", "derp")


def _happy_eye(f, cx, cy, w=0.15, h=0.11, lw=0.075):
    """^ ^ : a laughing eye squeezed shut into an arch."""
    f.stroke(bez((cx - w, cy - 0.03), (cx - w * 0.45, cy + h), (cx + w * 0.45, cy + h), (cx + w, cy - 0.03)),
             lw * 0.45, lw * 0.45, wmid=lw)


def _laugh_mouth(f, w=0.075, wide=1.0):
    """CHEER: a big open D-shaped laugh with the upper teeth and a tongue."""
    top = bez((-0.62 * wide, 0.14), (-0.25, 0.04), (0.3, 0.04), (0.68 * wide, 0.18), n=60)
    bot = bez((0.68 * wide, 0.18), (0.52, -0.72), (-0.46, -0.72), (-0.62 * wide, 0.14), n=60)
    f.poly(np.concatenate([top, bot]), C_MOUTH, spec=170)
    f.dot((0.06, -0.46), 0.3, C_TONGUE, spec=210, ry=0.15)
    f.stroke(bez((0.06, -0.36), (0.07, -0.44), (0.06, -0.5), (0.05, -0.56)), 0.02, 0.01)
    band = top[5:-5]
    lower_band = band + np.array([0.0, -0.12])
    f.poly(np.concatenate([band, lower_band[::-1]]), C_TEETH, spec=220)
    for k in range(1, 8):
        i = int(k / 8 * (len(band) - 1))
        f.stroke(np.array([band[i], lower_band[i]]), 0.016, 0.012, caps=False)
    f.stroke(top, w * 0.5, w * 0.5, wmid=w)
    f.stroke(bot, w * 0.5, w * 0.5, wmid=w * 1.2)


def _paint_villager_face(f, style, expr, le, re):
    """Smug/idle faces of the villagers (original rage-comic grins)."""
    waggle = 0.07 if expr == "smug_b" else 0.0
    if expr == "cheer":
        _happy_eye(f, le[0], le[1] - 0.02, 0.15)
        _happy_eye(f, re[0], re[1] - 0.01, 0.15)
        _brow(f, bez((-0.58, 0.58), (-0.46, 0.74), (-0.3, 0.76), (-0.14, 0.66)), 0.075)
        _brow(f, bez((0.14, 0.68), (0.28, 0.8), (0.44, 0.78), (0.58, 0.62)), 0.075)
        _laugh_mouth(f)
        if style == "elder":
            _moustache(f, y=0.1, w=0.9)
        f.blush_spot((-0.6, 0.02), 0.18, 0.12, 220)
        f.blush_spot((0.62, 0.06), 0.16, 0.12, 220)
        return
    if style == "cheery":
        _round_eye(f, le[0], le[1] + 0.02, 0.12, 0.14, look=(0.45, 0.15), pupil=0.06)
        _round_eye(f, re[0], re[1] + 0.03, 0.13, 0.15, look=(0.45, 0.15), pupil=0.065)
        _brow(f, bez((-0.56, 0.62 + waggle), (-0.46, 0.76 + waggle), (-0.3, 0.77 + waggle), (-0.18, 0.7 + waggle)), 0.07)
        _brow(f, bez((0.16, 0.72 + waggle), (0.28, 0.82 + waggle), (0.44, 0.82 + waggle), (0.56, 0.72 + waggle)), 0.07)
        _crescent_grin(f, (-0.62, 0.04), (0.66, 0.12), -0.12, -0.7, n_teeth=8)
        _cheek_creases(f, (-0.62, 0.04), (0.66, 0.12), w=0.04)
        _nose(f, y=0.13)
        f.blush_spot((-0.6, -0.02), 0.17, 0.11, 200)
        f.blush_spot((0.62, 0.02), 0.15, 0.11, 200)
    elif style == "sleepy":
        _eye_squint(f, le[0], le[1], 0.16, 0.09, look=(0.4, 0.0), lid_drop=0.07, lid_w=0.095, pupil=0.05)
        _eye_squint(f, re[0], re[1], 0.15, 0.095, look=(0.45, 0.0), lid_drop=0.065, lid_w=0.095, pupil=0.05)
        _brow(f, bez((-0.58, 0.5 + waggle), (-0.46, 0.58 + waggle), (-0.3, 0.58 + waggle), (-0.14, 0.52 + waggle)), 0.07)
        _brow(f, bez((0.14, 0.54), (0.28, 0.62), (0.44, 0.6), (0.58, 0.5)), 0.07)
        _crescent_grin(f, (-0.48, 0.0), (0.54, 0.08), -0.1, -0.5, n_teeth=7)
        _cheek_creases(f, (-0.48, 0.0), (0.54, 0.08), w=0.035, lift=0.8)
        _nose(f, y=0.14)
        f.blush_spot((-0.58, -0.02), 0.15, 0.1, 160)
        f.blush_spot((0.6, 0.02), 0.13, 0.1, 160)
    elif style == "toothy":
        _round_eye(f, le[0] - 0.02, le[1] + 0.02, 0.15, 0.17, look=(0.35, 0.2), pupil=0.05)
        _round_eye(f, re[0] + 0.02, re[1] + 0.04, 0.12, 0.13, look=(0.5, 0.2), pupil=0.045)
        _brow(f, bez((-0.6, 0.72 + waggle), (-0.46, 0.82 + waggle), (-0.3, 0.82 + waggle), (-0.18, 0.74 + waggle)), 0.065)
        _brow(f, bez((0.18, 0.62), (0.3, 0.7), (0.44, 0.7), (0.56, 0.62)), 0.065)
        _crescent_grin(f, (-0.68, 0.06), (0.72, 0.14), -0.16, -0.78, n_teeth=8, buck=True, gap=(0.2, 0.28))
        _cheek_creases(f, (-0.68, 0.06), (0.72, 0.14), w=0.04)
        _nose(f, y=0.15)
        f.blush_spot((-0.62, -0.02), 0.15, 0.1, 150)
    elif style == "elder":
        _eye_squint(f, le[0], le[1], 0.15, 0.07, look=(0.5, 0.2), lid_drop=0.03, lid_w=0.08)
        _eye_squint(f, re[0], re[1], 0.14, 0.075, look=(0.55, 0.2), lid_drop=0.02, lid_w=0.08)
        # Big bushy brows.
        _brow(f, bez((-0.64, 0.5 + waggle), (-0.5, 0.66 + waggle), (-0.3, 0.66 + waggle), (-0.12, 0.56 + waggle)), 0.14)
        _brow(f, bez((0.12, 0.58 + waggle), (0.28, 0.72 + waggle * 1.5), (0.46, 0.7 + waggle * 1.5), (0.64, 0.52 + waggle)), 0.14)
        _crows_feet(f, -0.55, 0.3, -1)
        _crows_feet(f, 0.52, 0.33, 1)
        _forehead(f, 0.8, count=2)
        _crescent_grin(f, (-0.54, -0.04), (0.6, 0.04), -0.16, -0.62, n_teeth=8, gold=(0.3, 0.38))
        _moustache(f, y=0.0, w=1.05)
        _chin(f, -0.76)
    else:  # derp
        _round_eye(f, le[0], le[1] + 0.02, 0.14, 0.15, look=(0.55, 0.35), pupil=0.055)
        _round_eye(f, re[0], re[1] + 0.03, 0.14, 0.15, look=(-0.35, -0.3), pupil=0.055)
        _brow(f, bez((-0.56, 0.66 + waggle), (-0.44, 0.7 + waggle), (-0.3, 0.68 + waggle), (-0.2, 0.62 + waggle)), 0.06)
        _brow(f, bez((0.18, 0.7), (0.3, 0.8), (0.44, 0.82), (0.56, 0.74)), 0.06)
        upper, lower = _crescent_grin(f, (-0.6, 0.0), (0.66, 0.12), -0.12, -0.66, n_teeth=7, gap=(0.55, 0.66))
        # Tongue poking out of the corner.
        f.poly(bez((0.36, -0.36), (0.46, -0.66), (0.66, -0.62), (0.6, -0.3), n=30), C_TONGUE, spec=220)
        f.stroke(bez((0.36, -0.36), (0.46, -0.66), (0.66, -0.62), (0.6, -0.3), n=30), 0.03, 0.03, caps=False)
        _nose(f, y=0.12)
        f.blush_spot((-0.6, -0.02), 0.16, 0.1, 170)
        f.blush_spot((0.62, 0.02), 0.14, 0.1, 170)


def paint_face(style, expr):
    f = FaceCanvas()
    sharp = style in ("evil", "boss", "minion")
    # Eye positions: the face is drawn for a head turned ~20 deg to the right.
    le, re = (-0.36, 0.33), (0.34, 0.35)
    if style in VILLAGER_FACES and expr in ("smug", "smug_b", "cheer"):
        _paint_villager_face(f, style, expr, le, re)
    elif expr == "cheer":
        _paint_villager_face(f, "cheery", expr, le, re)
    elif expr in ("smug", "smug_b", "roll"):
        waggle = 0.07 if expr == "smug_b" else 0.0
        if expr == "roll":
            _squeeze_eye(f, le[0], le[1], -1)
            _squeeze_eye(f, re[0], re[1], 1)
            _brow(f, bez((-0.58, 0.5), (-0.45, 0.62), (-0.28, 0.6), (-0.12, 0.52)), 0.075)
            _brow(f, bez((0.12, 0.52), (0.28, 0.62), (0.45, 0.62), (0.58, 0.5)), 0.075)
        elif style == "hero":
            _eye_squint(f, le[0], le[1], 0.17, 0.085, look=(0.45, 0.25))
            _eye_squint(f, re[0], re[1], 0.16, 0.09, look=(0.5, 0.25))
            _brow(f, bez((-0.6, 0.48 + waggle), (-0.5, 0.7 + waggle), (-0.3, 0.72 + waggle), (-0.12, 0.6 + waggle)), 0.09)
            _brow(f, bez((0.12, 0.62 + waggle), (0.26, 0.8 + waggle * 1.6), (0.46, 0.78 + waggle * 1.6), (0.6, 0.55 + waggle)), 0.09)
            _crows_feet(f, -0.55, 0.32, -1)
            _crows_feet(f, 0.52, 0.34, 1)
            _glabella(f)
        elif style in ("evil", "boss"):
            iris = (235, 40, 24, 255) if style == "boss" else None
            _eye_squint(f, le[0], le[1] - 0.01, 0.17, 0.075, look=(0.5, 0.2), lid_drop=0.02, pupil=0.045, lid_w=0.09,
                        iris=iris)
            _eye_squint(f, re[0], re[1], 0.16, 0.08, look=(0.55, 0.2), lid_drop=0.02, pupil=0.045, lid_w=0.09,
                        iris=iris)
            # Evil V brows: inner ends dive toward the nose, outer ends flick up.
            _brow(f, bez((-0.62, 0.66 + waggle), (-0.48, 0.62 + waggle), (-0.3, 0.52), (-0.1, 0.42)), 0.1)
            _brow(f, bez((0.1, 0.44), (0.28, 0.54), (0.46, 0.66 + waggle), (0.62, 0.72 + waggle)), 0.1)
            _glabella(f, 0.5)
            _crows_feet(f, -0.56, 0.3, -1)
            _crows_feet(f, 0.52, 0.33, 1)
            if style == "boss":
                _vein(f, -0.58, 0.76)
        elif style == "goofy":
            _round_eye(f, le[0], le[1] + 0.02, 0.13, 0.15, look=(0.4, 0.2), pupil=0.065)
            _round_eye(f, re[0], re[1] + 0.03, 0.15, 0.17, look=(0.35, -0.1), pupil=0.07)
            _brow(f, bez((-0.55, 0.6 + waggle), (-0.45, 0.72 + waggle), (-0.3, 0.73 + waggle), (-0.2, 0.66 + waggle)), 0.06)
            _brow(f, bez((0.18, 0.7 + waggle), (0.3, 0.8 + waggle), (0.45, 0.8 + waggle), (0.55, 0.7 + waggle)), 0.06)
        elif style == "minion":
            _eye_squint(f, le[0], le[1], 0.15, 0.06, look=(0.5, 0.2), pupil=0.045, lid_w=0.08)
            _round_eye(f, re[0] + 0.02, re[1] + 0.03, 0.15, 0.16, look=(0.4, 0.1), pupil=0.05)
            _brow(f, bez((-0.58, 0.56), (-0.44, 0.52), (-0.3, 0.46), (-0.14, 0.42)), 0.09)
            _brow(f, bez((0.14, 0.62 + waggle), (0.26, 0.78 + waggle), (0.44, 0.8 + waggle), (0.56, 0.66 + waggle)), 0.08)
        elif style == "salesman":
            _eye_squint(f, le[0], le[1], 0.16, 0.075, look=(0.5, 0.15), lid_drop=0.035, lid_w=0.085)
            _eye_squint(f, re[0], re[1], 0.16, 0.085, look=(0.55, 0.15), lid_drop=0.02, lid_w=0.085)
            _brow(f, bez((-0.58, 0.5), (-0.46, 0.56), (-0.3, 0.56), (-0.14, 0.5)), 0.08)
            _brow(f, bez((0.12, 0.6 + waggle), (0.24, 0.86 + waggle), (0.44, 0.86 + waggle), (0.6, 0.62 + waggle)), 0.085)
            _crows_feet(f, 0.52, 0.33, 1)
        # Mouth.
        if style == "hero":
            _crescent_grin(f, (-0.66, 0.06), (0.7, 0.14), -0.12, -0.78, n_teeth=10)
            _cheek_creases(f, (-0.66, 0.06), (0.7, 0.14))
            _nose(f)
            _chin(f)
            f.blush_spot((-0.6, 0.0), 0.16, 0.1)
            f.blush_spot((0.62, 0.05), 0.14, 0.1)
        elif style in ("evil", "boss"):
            _crescent_grin(f, (-0.72, 0.12), (0.76, 0.2), -0.1, -0.82, teeth="sharp", n_teeth=9)
            _cheek_creases(f, (-0.72, 0.12), (0.76, 0.2), lift=1.2)
            _nose(f, y=0.17)
            _chin(f, -0.8)
        elif style == "goofy":
            _crescent_grin(f, (-0.6, 0.02), (0.64, 0.1), -0.14, -0.7, n_teeth=8, buck=True, gap=(0.62, 0.72))
            _cheek_creases(f, (-0.6, 0.02), (0.64, 0.1), w=0.04)
            _nose(f, y=0.12)
            f.blush_spot((-0.58, -0.02), 0.17, 0.11, 190)
            f.blush_spot((0.6, 0.02), 0.15, 0.11, 190)
        elif style == "minion":
            _crescent_grin(f, (-0.62, 0.0), (0.7, 0.16), -0.12, -0.72, teeth="sharp", n_teeth=7)
            _cheek_creases(f, (-0.62, 0.0), (0.7, 0.16), w=0.04)
            _nose(f, y=0.12)
        elif style == "salesman":
            _crescent_grin(f, (-0.62, 0.0), (0.66, 0.1), -0.16, -0.72, n_teeth=10, gold=(0.55, 0.64))
            _moustache(f, y=0.02)
            _cheek_creases(f, (-0.62, 0.0), (0.66, 0.1), w=0.04)
            _chin(f)
            f.blush_spot((-0.6, -0.04), 0.15, 0.1, 120)
            f.blush_spot((0.62, 0.0), 0.13, 0.1, 120)
        if expr == "roll" and style not in ("hero",):
            pass
    elif expr == "rage":
        f.blush_spot((-0.55, 0.1), 0.2, 0.14, 230)
        f.blush_spot((0.58, 0.12), 0.18, 0.14, 230)
        if style == "goofy":
            _round_eye(f, le[0], le[1] + 0.02, 0.12, 0.11, look=(0.1, 0.0), pupil=0.035)
            _round_eye(f, re[0], re[1] + 0.03, 0.13, 0.12, look=(0.1, 0.0), pupil=0.035)
        else:
            _round_eye(f, le[0], le[1], 0.13, 0.1, look=(0.25, 0.0), pupil=0.032, lid=0.45)
            _round_eye(f, re[0], re[1] + 0.01, 0.12, 0.1, look=(0.25, 0.0), pupil=0.032, lid=0.45)
            if style == "boss":
                for c in ((le[0] + 0.13 * 0.25, le[1]), (re[0] + 0.12 * 0.25, re[1] + 0.01)):
                    f.dot(c, 0.05, (235, 40, 24, 255), spec=200)
                    f.dot(c, 0.028, C_INK)
                    f.glow_dot(c, 0.07)
        # Brows slammed down into a deep V.
        _brow(f, bez((-0.64, 0.66), (-0.46, 0.6), (-0.26, 0.48), (-0.06, 0.34)), 0.115)
        _brow(f, bez((0.06, 0.36), (0.26, 0.5), (0.46, 0.62), (0.64, 0.68)), 0.115)
        _glabella(f, 0.5)
        _forehead(f, 0.72)
        _yell_mouth(f, sharp=style in ("evil", "boss", "minion"))
        _vein(f, -0.62, 0.8)
    elif expr == "pain":
        _squeeze_eye(f, le[0], le[1], -1, s=0.12)
        _squeeze_eye(f, re[0], re[1], 1, s=0.11)
        # Worried brows: inner ends shoot up.
        _brow(f, bez((-0.6, 0.46), (-0.44, 0.5), (-0.26, 0.6), (-0.1, 0.72)), 0.085)
        _brow(f, bez((0.1, 0.72), (0.26, 0.6), (0.44, 0.52), (0.6, 0.48)), 0.085)
        _forehead(f, 0.8, count=2)
        _grimace(f)
        _sweat(f)
    elif expr == "ko":
        if style in ("goofy", "minion"):
            _spiral_eye(f, le[0], le[1], 0.12)
            _spiral_eye(f, re[0], re[1], 0.12)
        else:
            _x_eye(f, le[0], le[1], 0.11)
            _x_eye(f, re[0], re[1], 0.11)
        _brow(f, bez((-0.58, 0.56), (-0.44, 0.6), (-0.3, 0.6), (-0.16, 0.56)), 0.06)
        _brow(f, bez((0.16, 0.56), (0.3, 0.6), (0.44, 0.6), (0.58, 0.56)), 0.06)
        _ko_mouth(f)
    return f.finish()


# =============================================================================
# Characters
# =============================================================================

CHARACTERS = {
    "player": dict(cap=(216, 32, 31), spots=(244, 232, 206), stem=(246, 220, 172), limbs=(58, 40, 32),
                   face="hero", seed=11, spot_layout=0),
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

FACE_SPAN = 0.98            # radians of head longitude covered by u = -1..1
FACE_V_SCALE = 0.93         # head heights covered by v = -1..1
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
PORTRAITS = [("player", "idle_a"), ("neighbor", "idle_a"), ("player", "strike"), ("neighbor", "windup")]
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
