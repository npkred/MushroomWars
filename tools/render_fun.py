#!/usr/bin/env python3
"""Pre-rendered art for the v0.7 "fun" stream (F1): supply drops, the loot
goblin, the Target Range and the new medal badges.

    python3 tools/render_fun.py                  # everything (~1-2 min on 4 cores)
    python3 tools/render_fun.py goblin crate     # only jobs whose name contains these
    python3 tools/render_fun.py --preview DIR    # also writes a contact sheet to DIR
    RENDER_WORKERS=<n> sets the number of processes (default: all cores, max 4).

It reuses the shared v0.6 renderers so everything is lit by the same sun:
  * tools/render_characters.py (A1): the LOOT GOBLIN is one more character
    (golden cap, bandit mask, loot sack, original sneaky rage-comic grin), same
    11-frame layout as every CharacterLook sheet (160 x 144 frames, feet at
    (80, 140)): assets/sprites/characters/hd/goblin.png
  * tools/render_buildings.py (A2): ray-marched SDF props (crate, parachute,
    pop-up targets, the Target Range booth + its front counter).
  * tools/make_medal_art.py (B2): the medal badge renderer, with new emblems
    (gun, crate, goblin, target, turret, waves, castle).

Outputs (2x art, shown at scale 0.5 in Godot):
  assets/sprites/fun/hd/crate.png, crate_open.png, crate_lid.png   (bottom-centre anchor)
  assets/sprites/fun/hd/parachute.png                              (hem centre = bottom-centre - HEM_LIFT px)
  assets/sprites/fun/hd/plane_shadow.png                           (centred, black + alpha)
  assets/sprites/fun/hd/target_<kind>.png / target_<kind>_hit.png  (stick base = bottom-centre)
      kinds: bullseye, blue (neighbor cutout), friend (red villager cutout: don't shoot!), gold
  assets/sprites/fun/hd/target_range.png (+ _shadow, _glow)        (booth: BuildSite sprite)
  assets/sprites/fun/hd/target_range_counter.png                   (front counter, same canvas)
  assets/sprites/fun/target_range.png                              (1x booth + counter, menus)
  assets/sprites/ui/medals/<tier>_<icon>.png                       (new medal badges)

Deterministic (fixed seeds): reruns give identical PNGs.
NOTE: make_medal_art.py does not know the new emblems; if you rerun it, rerun
`python3 tools/render_fun.py medals` afterwards (or move the icon_* functions over).
"""
import math
import os
import sys
from multiprocessing import Pool

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
sys.path.insert(0, TOOLS)

import numpy as np  # noqa: E402
from PIL import Image, ImageDraw, ImageFilter  # noqa: E402
from scipy import ndimage as ndi  # noqa: E402

import render_characters as rc  # noqa: E402
import render_buildings as rb  # noqa: E402

OUT_FUN = os.path.join(ROOT, "assets/sprites/fun/hd")
OUT_FUN_1X = os.path.join(ROOT, "assets/sprites/fun")
OUT_CHAR = os.path.join(ROOT, "assets/sprites/characters/hd")
OUT_MEDALS = os.path.join(ROOT, "assets/sprites/ui/medals")
F32 = np.float32
INK = (18, 10, 6)


# =============================================================================
# The loot goblin (a CharacterLook sheet)
# =============================================================================

C_MASK = (40, 26, 48, 255)
C_MASK_EDGE = (22, 12, 28, 255)
C_WHITE = rc.C_SCLERA

rc.CHARACTERS["goblin"] = dict(cap=(238, 182, 36), spots=(255, 242, 176), stem=(244, 220, 170),
                               limbs=(96, 62, 36), face="goblin", seed=89, spot_layout=2,
                               cap_scale=(0.97, 1.06, 0.97), sack=True)


def _mask_band(f):
    """The bandit mask: a dark band over the eyes, tied at the back (tails at the sides)."""
    top = rc.bez((-0.8, 0.6), (-0.35, 0.7), (0.35, 0.72), (0.8, 0.62), n=60)
    right = rc.bez((0.8, 0.62), (0.98, 0.6), (0.98, 0.18), (0.8, 0.14), n=24)
    bot = rc.bez((0.8, 0.14), (0.45, 0.1), (0.2, 0.2), (0.02, 0.1), n=40)
    bot2 = rc.bez((0.02, 0.1), (-0.2, 0.2), (-0.45, 0.1), (-0.8, 0.12), n=40)
    left = rc.bez((-0.8, 0.12), (-0.98, 0.16), (-0.98, 0.58), (-0.8, 0.6), n=24)
    band = np.concatenate([top, right, bot, bot2, left])
    f.poly(band, C_MASK, spec=90)
    f.stroke(np.concatenate([band, band[:1]]), 0.035, 0.035, color=C_MASK_EDGE, caps=False)


def _sneaky_eye(f, cx, cy, w, h, look=0.55, lid=0.35):
    """White almond eye on the mask, heavy lid, pupil glancing sideways."""
    upper = rc.bez((cx - w, cy - h * 0.1), (cx - w * 0.4, cy + h * (1.0 - lid)), (cx + w * 0.5, cy + h * (1.0 - lid)),
                   (cx + w, cy + h * 0.15))
    lower = rc.bez((cx + w, cy + h * 0.15), (cx + w * 0.4, cy - h * 0.85), (cx - w * 0.4, cy - h * 0.8), (cx - w, cy - h * 0.1))
    f.poly(np.concatenate([upper, lower]), C_WHITE, spec=120)
    px, py = cx + w * look, cy - h * 0.05
    f.dot((px, py), h * 0.55, (34, 20, 12, 255), spec=90)
    f.dot((px - h * 0.18, py + h * 0.2), h * 0.17, (255, 255, 255, 255), spec=255)
    # the lid line sits on the mask: draw it as a darker crease
    f.stroke(upper, 0.03, 0.03, wmid=0.05, color=C_MASK_EDGE)


def _arc_eye(f, cx, cy, w, up=True):
    """^ ^ happy squeezed eye (white on the mask)."""
    s = 1.0 if up else -1.0
    pts = rc.bez((cx - w, cy - 0.03 * s), (cx - w * 0.45, cy + 0.11 * s), (cx + w * 0.45, cy + 0.11 * s), (cx + w, cy - 0.03 * s))
    f.stroke(pts, 0.04, 0.04, wmid=0.065, color=C_WHITE, spec=120)


def _x_eye_w(f, cx, cy, s=0.1):
    f.stroke(np.array([(cx - s, cy + s), (cx + s, cy - s)]), 0.05, 0.05, color=C_WHITE, spec=120)
    f.stroke(np.array([(cx - s, cy - s), (cx + s, cy + s)]), 0.05, 0.05, color=C_WHITE, spec=120)


def _squeeze_eye_w(f, cx, cy, sgn, s=0.1):
    tip = (cx - sgn * s * 0.7, cy)
    f.stroke(np.array([(cx + sgn * s, cy + s * 0.7), tip, (cx + sgn * s, cy - s * 0.6)]), 0.04, 0.04, wmid=0.06,
             color=C_WHITE, spec=120)


def paint_goblin_face(expr):
    f = rc.FaceCanvas()
    le, re = (-0.36, 0.36), (0.36, 0.38)
    waggle = 0.08 if expr == "smug_b" else 0.0
    if expr in ("smug", "smug_b"):
        # Mischievous brows over the mask: one cocked way up.
        rc._brow(f, rc.bez((-0.6, 0.66), (-0.48, 0.78), (-0.3, 0.8), (-0.12, 0.72)), 0.085)
        rc._brow(f, rc.bez((0.12, 0.72 + waggle), (0.26, 0.9 + waggle * 1.5), (0.46, 0.9 + waggle * 1.5), (0.62, 0.7 + waggle)), 0.09)
        _mask_band(f)
        _sneaky_eye(f, le[0], le[1], 0.17, 0.12, look=0.6)
        _sneaky_eye(f, re[0], re[1], 0.17, 0.13, look=0.64, lid=0.26)
        rc._crescent_grin(f, (-0.66, 0.0), (0.74, 0.1), -0.14, -0.78, n_teeth=10, gold=(0.56, 0.66))
        rc._cheek_creases(f, (-0.66, 0.0), (0.74, 0.1))
        rc._chin(f, -0.82)
        f.blush_spot((-0.6, -0.06), 0.15, 0.1, 140)
        f.blush_spot((0.64, 0.0), 0.13, 0.1, 140)
    elif expr == "laugh":
        rc._brow(f, rc.bez((-0.6, 0.7), (-0.46, 0.84), (-0.3, 0.86), (-0.12, 0.76)), 0.085)
        rc._brow(f, rc.bez((0.12, 0.76), (0.3, 0.88), (0.46, 0.86), (0.62, 0.72)), 0.085)
        _mask_band(f)
        _arc_eye(f, le[0], le[1], 0.14)
        _arc_eye(f, re[0], re[1], 0.14)
        rc._yell_mouth(f, sharp=False, wide=1.05)
        # a gold tooth in the upper row
        f.poly(np.array([(0.18, 0.09), (0.3, 0.1), (0.29, -0.03), (0.19, -0.04)]), rc.C_GOLD, spec=255)
        f.blush_spot((-0.6, -0.04), 0.2, 0.14, 220)
        f.blush_spot((0.64, 0.02), 0.18, 0.14, 220)
        # tears of joy
        for x, s in ((-0.62, -1), (0.62, 1)):
            f.dot((x, 0.12), 0.05, rc.C_SWEAT, spec=255, ry=0.07)
    elif expr == "pain":
        rc._brow(f, rc.bez((-0.6, 0.62), (-0.44, 0.66), (-0.26, 0.76), (-0.1, 0.86)), 0.085)
        rc._brow(f, rc.bez((0.1, 0.86), (0.26, 0.76), (0.44, 0.68), (0.6, 0.64)), 0.085)
        _mask_band(f)
        _squeeze_eye_w(f, le[0], le[1], -1)
        _squeeze_eye_w(f, re[0], re[1], 1)
        rc._grimace(f)
        rc._sweat(f, -0.74, 0.74)
    elif expr == "ko":
        _mask_band(f)
        _x_eye_w(f, le[0], le[1])
        _x_eye_w(f, re[0], re[1])
        rc._ko_mouth(f)
    else:  # roll
        _mask_band(f)
        _squeeze_eye_w(f, le[0], le[1], -1)
        _squeeze_eye_w(f, re[0], re[1], 1)
        rc._crescent_grin(f, (-0.6, 0.0), (0.66, 0.08), -0.14, -0.66, n_teeth=9, gold=(0.56, 0.66))
    return f.finish()


_orig_paint_face = rc.paint_face


def _paint_face(style, expr):
    if style == "goblin":
        return paint_goblin_face(expr)
    return _orig_paint_face(style, expr)


rc.paint_face = _paint_face

_orig_make_pose = rc.make_pose


def _goblin_pose(name, boss=False):
    """Sneaky thief poses on top of the shared rig."""
    p = _orig_make_pose(name, boss)
    arm = rc._arm
    if name in ("idle_a", "idle_b"):
        # Hunched, rubbing his hands: "hehehe".
        rub = 1.5 if name == "idle_b" else 0.0
        p.update(lean=0.1, cap_tilt=0.06, leg_f=(5.0, 0.0), leg_b=(-5.0, 0.0),
                 arm_f=arm((5, -5, 7), (3 + rub, -11, 12)), arm_b=arm((-1, -5, 8), (5 - rub, -12, 11)))
    elif name.startswith("walk_"):
        k = int(name[-1])
        stride = 11.0
        legs = [((stride, 0.0), (-stride, 4.0)), ((1.0, 0.0), (-1.0, 9.0)),
                ((-stride, 4.0), (stride, 0.0)), ((-1.0, 9.0), (1.0, 0.0))][k]
        # Tip-toe sneak: leaning in, both hands up like a cartoon burglar.
        p.update(lean=0.2, bob=[0.0, 1.5, 0.0, 1.5][k], leg_f=legs[0], leg_b=legs[1], cap_tilt=0.05,
                 arm_f=arm((8, 4, 5), (12, 12, 7)), arm_b=arm((-2, 4, 6), (4, 12, 8)))
    elif name == "windup":
        # Laughing his cap off, holding his belly.
        p.update(lean=-0.22, bob=1.5, expr="laugh", cap_tilt=0.14, head_roll=0.08, leg_f=(8.0, 0.0), leg_b=(-6.0, 0.0),
                 arm_f=arm((7, -9, 6), (2, -17, 12)), arm_b=arm((-3, -9, 7), (3, -18, 11)))
    elif name == "strike":
        # Nyah nyah: thumb on the nose, fingers wiggling.
        p.update(lean=0.05, expr="laugh", cap_tilt=0.04, head_roll=-0.06, leg_f=(9.0, 0.0), leg_b=(-6.0, 3.0),
                 arm_f=arm((9, 8, 9), (8, 24, 22)), arm_b=arm((-8, -4, 0), (-14, -6, 2)))
    return p


rc.make_pose = _goblin_pose


class GoblinModel(rc.Model):
    """The shared mushroom model plus a loot sack slung over his back."""

    def _limb_parts(self):
        if hasattr(self, "_limbs"):
            return self._limbs
        out = super()._limb_parts()
        if self.spec.get("sack"):
            sack_c = self.body.apply(np.array([-25.0, 40.0, -13.0]))
            knot = self.body.apply(np.array([-19.0, 60.0, -9.0]))
            strap_a = self.body.apply(np.array([-16.0, 58.0, -6.0]))
            strap_b = self.body.apply(np.array([12.0, 40.0, 12.0]))
            prims = [("ell", sack_c, np.array([16.0, 19.0, 15.0])), ("sph", knot, 6.0),
                     ("cap", strap_a, strap_b, 2.2, 2.2)]
            c = (sack_c + knot) * 0.5
            rad = max(np.linalg.norm(sack_c - c) + 19.0, np.linalg.norm(strap_b - c) + 3.0)
            out.append((prims, c, rad))
        return out


rc.Model = GoblinModel


def render_goblin_frame(frame):
    return rc.render_frame("goblin", frame)


# =============================================================================
# Shared prop helpers (render_buildings' SDF renderer, 2x pixels = world units)
# =============================================================================

TILT = rb.HOUSE_TILT
COS, SIN = math.cos(math.radians(TILT)), math.sin(math.radians(TILT))


def _prop_render(scene, W, H, base, bounds, shadow=True, pad=None, **kw):
    cam = rb.Cam(W, H, (W / 2, H - base), tilt=TILT)
    args = dict(bounds=bounds, shadow_pad=pad or (W // 2 + 40, 70), shadow_center=(0.0, 0.0), outline=2.0,
                ink=0.45, ink_depth=8.0, contact_reach=26.0, shadow_strength=0.5, ground_shadow=shadow)
    args.update(kw)
    return rb.render(scene, cam, **args), cam


def _crop_box_union(imgs, margin=3):
    """One bottom-anchored crop box (centred on the anchor column) that fits every image."""
    a = np.zeros(np.array(imgs[0]).shape[:2], np.uint8)
    for im in imgs:
        a = np.maximum(a, np.array(im)[..., 3])
    ys, xs = np.nonzero(a > 2)
    W, H = imgs[0].size
    cx = W // 2
    hw = int(math.ceil(max(cx - xs.min(), xs.max() + 1 - cx))) + margin
    top = max(0, int(ys.min()) - margin)
    return (cx - hw, top, cx + hw, H)


def _save(img, path):
    rb.save(img, path)
    print("wrote", os.path.relpath(path, ROOT), "%dx%d" % img.size)
    return path


# =============================================================================
# Supply crate (+ open crate, flying lid)
# =============================================================================

CRATE_S = (36.0, 30.0, 30.0)   # half sizes (x, y, z); the body stands on y = 0


def _qmark_mask():
    """Emblem for the crate front: a fat "?" (1.0) on a disc."""
    tm = rb.text_mask("?", size=150, pad=6)
    h, w = tm.shape
    s = 180
    out = np.zeros((s, s), F32)
    y0, x0 = (s - h) // 2 + 4, (s - w) // 2
    out[y0:y0 + h, x0:x0 + w] = np.maximum(out[y0:y0 + h, x0:x0 + w], tm)
    return out


def build_crate(lid=True, body=True, open_=False):
    rb.new_scene()
    sx, sy, sz = CRATE_S
    seed = 1201
    planks = rb.BoardMat(colors=("#d89c58", "#cc904e", "#e0a864"), width=12.0, axis=0, seed=seed)
    batten = rb.BoardMat(colors=("#a06a38", "#96622f"), width=5.0, axis=1, seed=seed + 1)
    metal = rb.MetalMat(color="#3a3a40", rust_amt=0.3, seed=seed + 2)
    parts = []
    if body:
        box = rb.Prim(lambda x, y, z: rb.sd_box(x, y - sy, z, sx, sy, sz, 1.5), planks)
        if open_:
            box = rb.Sub(box, rb.Prim(lambda x, y, z: rb.sd_box(x, y - sy - 6.0, z, sx - 4.0, sy, sz - 4.0, 1.0),
                                      rb.NoiseMat("#3a2414", "#2a180c", freq=0.2)))
        parts.append(box)

        def frame(x, y, z):
            yy = y - sy
            # a hollow tube just outside the faces: battens are pieces of it
            shell = np.maximum(rb.sd_box(x, yy, z, sx + 1.2, sy + 0.4, sz + 1.2, 1.0),
                               -rb.sd_box(x, yy, z, sx - 2.5, sy + 6.0, sz - 2.5))
            band = np.maximum(shell, np.abs(np.abs(yy) - sy + 4.0) - 4.0)
            corner = np.maximum(shell, np.maximum(sx - 7.0 - np.abs(x), sz - 7.0 - np.abs(z)))
            diag = np.maximum(np.maximum(shell, np.abs(x * 0.64 - yy * 0.77) - 3.4),
                              np.maximum(sz - 2.5 - np.abs(z), np.abs(yy) - sy + 7.0))
            return np.minimum(np.minimum(band, corner), diag)
        parts.append(rb.Prim(frame, batten))
        # metal corner brackets
        def brackets(x, y, z):
            yy = y - sy
            shell = np.maximum(rb.sd_box(x, yy, z, sx + 2.0, sy + 1.0, sz + 2.0, 1.2),
                               -rb.sd_box(x, yy, z, sx - 1.5, sy - 1.5, sz - 1.5))
            return np.maximum(shell, np.maximum(np.maximum(sx - 8.0 - np.abs(x), sy - 8.0 - np.abs(yy)),
                                                sz - 8.0 - np.abs(z)))
        parts.append(rb.Prim(brackets, metal))
        # rope handles on the sides
        rope = rb.NoiseMat("#d8c08a", "#a88a58", freq=0.4, bump=0.8, bump_freq=1.2)
        parts.append(rb.Prim(lambda x, y, z: np.minimum(
            rb.sd_torus_front(z, y - sy - 2.0, np.abs(x) - sx - 2.0, 8.0, 1.8),
            np.full_like(x, 1e9)), rope))
        # the "?" emblem on the front
        mask = _qmark_mask()
        decal = rb.DecalMat("#d8352a", "#fff2c8", mask, 19.0, fg2="#f5c64a", seed=seed + 3)
        parts.append(rb.Prim(lambda x, y, z: rb.extrude(np.sqrt(x * x + y * y) - 19.0, z, 1.2, 0.6), decal,
                             pos=(0.0, sy - 1.0, sz + 0.6)))
        if open_:
            straw = rb.NoiseMat("#e8c868", "#c8a040", freq=0.3, bump=1.2, bump_freq=1.0, bump_amt=2.5)
            parts.append(rb.Displace(rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y - sy * 2 + 8.0, z, sx - 6.0, 8.0, sz - 6.0),
                                             straw), lambda x, y, z: (rb.fbm(x * 0.15, y * 0.15, z * 0.15, 2, 9) - 0.5) * 3.0))
            gold = rb.MetalMat(color="#f2b630", rust="#fff0a0", rust_amt=0.2, spec=1.0, shin=60.0, seed=seed + 5)
            coins = [(-14.0, -4.0, 1.0, 0.3), (6.0, 6.0, 3.0, -0.4), (16.0, -8.0, 2.0, 0.6), (-4.0, 10.0, 4.0, 0.1)]
            for cx, cz, lift, ang in coins:
                M = rb.rot_x(0.35 + ang * 0.3) @ rb.rot_z(ang)
                parts.append(rb.Prim(lambda x, y, z: rb.sd_cyl(x, y, z, 7.5, 1.4, 0.6), gold,
                                     pos=(cx, sy * 2 - 2.0 + lift, cz), M=M))
    if lid:
        lid_mat = rb.BoardMat(colors=("#c99050", "#bd8648", "#d49c5c"), width=12.0, axis=1, seed=seed + 6)
        ly = sy * 2 + 4.0
        parts.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y - ly, z, sx + 2.0, 4.0, sz + 2.0, 1.5), lid_mat))
        parts.append(rb.Prim(lambda x, y, z: np.maximum(np.abs(np.abs(x) - 14.0) - 3.2, rb.sd_box(x, y - ly - 1.5, z, sx + 2.6, 4.2, sz + 2.6, 1.0)),
                             batten))
    return rb.U(*parts)


def render_crate(kind):
    sx, sy, sz = CRATE_S
    W, H = 128, 128
    bounds = (-60, 60, -2, 90, -50, 50)
    if kind == "crate":
        return _prop_render(build_crate(), W, H, 18, bounds, pad=(90, 60))
    if kind == "crate_open":
        return _prop_render(build_crate(lid=False, open_=True), W, H, 18, bounds, shadow=False)
    # the lid alone, centred on its own middle (it spins off when the crate opens)
    res, cam = _prop_render(build_crate(body=False), W, H, 18, bounds, shadow=False)
    return res, cam


# =============================================================================
# Parachute (canopy + shroud lines; the crate hangs from the bottom-centre)
# =============================================================================

CHUTE_LINES = 118.0     # canopy hem height above the hook (render px)
CHUTE_R = 96.0


class GoreMat(rb.Mat):
    """Parachute silk: alternating red / cream gores with darker seams."""
    bump = 0.4

    def __init__(self, a="#d8352a", b="#f6ead0", n=10, seed=1301):
        super().__init__(spec=0.25, shin=18.0)
        self.a, self.b = rb.col(a), rb.col(b)
        self.n = n
        self.seed = seed

    def height(self, lx, ly, lz, prim):
        ang = np.arctan2(lz, lx) / (2 * np.pi) * self.n
        f = ang - np.floor(ang)
        return -rb.smoothstep(0.04, 0.0, np.minimum(f, 1 - f)) * 1.2

    def surface(self, c):
        ang = np.arctan2(c.lz, c.lx) / (2 * np.pi) * self.n + 0.5
        k = np.floor(ang).astype(np.int64) % 2
        alb = np.where(k[:, None] == 0, self.a, self.b).astype(F32)
        f = ang - np.floor(ang)
        seam = rb.smoothstep(0.05, 0.0, np.minimum(f, 1 - f))
        alb = alb * (1 - 0.35 * seam)[:, None]
        # a soft vent ring near the top
        r = np.sqrt(c.lx ** 2 + c.lz ** 2)
        vent = rb.smoothstep(16.0, 12.0, r) * rb.smoothstep(0.0, 6.0, c.ly)
        alb = rb.mix(alb, rb.col("#fff6dc"), vent * 0.6)
        t = rb.fbm(c.lx * 0.05, c.ly * 0.05, c.lz * 0.05, 2, self.seed)
        alb = alb * (0.9 + 0.18 * t)[:, None]
        return dict(alb=alb, spec=np.full(c.n, 0.22, F32), shin=np.full(c.n, 18.0, F32))


def build_parachute():
    rb.new_scene()
    R = CHUTE_R
    hy = CHUTE_LINES

    def canopy(x, y, z):
        yy = y - hy
        outer = rb.sd_ellipsoid(x, yy, z, R, 62.0, R)
        inner = rb.sd_ellipsoid(x, yy, z, R - 3.0, 59.0, R - 3.0)
        shell = np.maximum(outer, -inner)
        # scalloped hem: cut a little higher between the lines
        ang = np.arctan2(z, x) * 5.0
        hem = 4.0 + 7.0 * np.abs(np.sin(ang))
        return np.maximum(shell, hem - yy) * 0.9
    return rb.Prim(canopy, GoreMat())


def render_parachute():
    W, H = 232, 236
    res, cam = _prop_render(build_parachute(), W, H, 10, (-110, 110, 100, 200, -110, 110), shadow=False,
                            ink=0.3, self_shadow=True)
    img = Image.fromarray(res.rgba)
    # Shroud lines: from points on the front hem to the hook (anchor), drawn over the canopy's underside.
    lines = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lines)
    hook = (cam.ax, cam.ay)
    for deg in (180, 216, 252, 288, 324, 0):
        a = math.radians(deg)
        x, z = CHUTE_R * 0.985 * math.cos(a), CHUTE_R * 0.985 * math.sin(a)
        if z < -1.0 and deg not in (180, 0):
            continue
        y = CHUTE_LINES + 4.0
        px, py = cam.project(x, y, z)
        d.line([(px, py), hook], fill=(52, 40, 30, 235), width=2)
    for deg in (36, 72, 108, 144):
        a = math.radians(deg)
        x, z = CHUTE_R * 0.985 * math.cos(a), CHUTE_R * 0.985 * math.sin(a)
        px, py = cam.project(x, CHUTE_LINES + 4.0, z)
        d.line([(px, py), hook], fill=(40, 30, 22, 255), width=2)
    # a little harness ring at the hook
    d.ellipse([hook[0] - 4, hook[1] - 6, hook[0] + 4, hook[1] + 2], outline=INK + (255,), width=2)
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    # back lines behind the canopy, front lines in front
    out.alpha_composite(lines)
    out.alpha_composite(img)
    front = Image.new("RGBA", img.size, (0, 0, 0, 0))
    fd = ImageDraw.Draw(front)
    for deg in (36, 72, 108, 144):
        a = math.radians(deg)
        x, z = CHUTE_R * 0.985 * math.cos(a), CHUTE_R * 0.985 * math.sin(a)
        px, py = cam.project(x, CHUTE_LINES + 4.0, z)
        fd.line([(px, py), hook], fill=(40, 30, 22, 255), width=2)
    out.alpha_composite(front)
    res.rgba = np.array(out)
    return res, cam


# =============================================================================
# Plane shadow (a cargo plane's silhouette seen from below, soft)
# =============================================================================

def render_plane_shadow():
    S = 2
    W, H = 420 * S, 300 * S
    im = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(im)
    cx, cy = W / 2, H / 2

    def P(pts):
        return [(cx + x * S, cy + y * S) for x, y in pts]
    # fuselage (nose to the right)
    d.ellipse(P([(-150, -20), (170, 20)])[0] + P([(-150, -20), (170, 20)])[1], fill=255)
    d.polygon(P([(-150, -12), (-190, -6), (-190, 6), (-150, 12)]), fill=255)
    # wings (slightly swept), engines
    d.polygon(P([(10, -18), (-20, -140), (-48, -140), (-40, -18)]), fill=255)
    d.polygon(P([(10, 18), (-20, 140), (-48, 140), (-40, 18)]), fill=255)
    for ey in (-58, -100, 58, 100):
        d.ellipse(P([(-2, ey - 9), (34, ey + 9)])[0] + P([(-2, ey - 9), (34, ey + 9)])[1], fill=255)
    # tail
    d.polygon(P([(-150, -8), (-170, -62), (-186, -62), (-180, -8)]), fill=255)
    d.polygon(P([(-150, 8), (-170, 62), (-186, 62), (-180, 8)]), fill=255)
    im = im.filter(ImageFilter.GaussianBlur(2.5 * S))
    im = im.resize((W // S, H // S), Image.LANCZOS)
    a = np.asarray(im, F32) / 255.0
    out = np.zeros(a.shape + (4,), np.uint8)
    out[..., 0], out[..., 1], out[..., 2] = 10, 8, 16
    out[..., 3] = np.clip(a * 255, 0, 255).astype(np.uint8)
    return Image.fromarray(out)


# =============================================================================
# Pop-up targets (stick base = bottom-centre; the disc/cutout centre is
# TARGET_CENTER px above it)
# =============================================================================

TARGET_STICK = 84.0       # disc centre height above the stick base (render px)
TARGET_R = {"bullseye": 30.0, "gold": 21.0}


class RingMat(rb.Mat):
    """Painted bullseye rings on a wooden disc (local xy plane)."""
    bump = 0.5

    def __init__(self, radius, cols=("#d8352a", "#f6ead0"), rings=5, hole=False, seed=1401):
        super().__init__(spec=0.2, shin=20.0)
        self.r = radius
        self.cols = [rb.col(c) for c in cols]
        self.n = rings
        self.hole = hole
        self.seed = seed

    def height(self, lx, ly, lz, prim):
        return rb.fbm(lx * 0.3, ly * 0.3, lz * 0.3, 2, self.seed) * 0.5

    def surface(self, c):
        r = np.sqrt(c.lx ** 2 + c.ly ** 2)
        k = np.floor(r / (self.r * 0.86) * self.n).astype(np.int64)
        alb = np.where((k % 2 == 0)[:, None], self.cols[0], self.cols[1]).astype(F32)
        rim = rb.smoothstep(self.r * 0.86, self.r * 0.9, r)
        alb = rb.mix(alb, rb.col("#8a5a32"), rim)
        # front face only: the edge is bare wood
        edge = rb.smoothstep(0.6, 0.3, c.nz)
        alb = rb.mix(alb, rb.col("#9a6a3a"), edge)
        if self.hole:
            ang = np.arctan2(c.ly, c.lx)
            crack = rb.smoothstep(0.16, 0.0, np.abs(np.sin(ang * 3.0 + 0.6))) * rb.smoothstep(self.r * 0.55, 6.0, r)
            scorch = rb.smoothstep(13.0, 6.0, r)
            alb = rb.mix(alb, rb.col("#2a1a10"), np.maximum(crack * 0.9, scorch * 0.75))
        wear = rb.fbm(c.lx * 0.08, c.ly * 0.08, 0.0, 3, self.seed + 1)
        alb = alb * (0.86 + 0.22 * wear)[:, None]
        return dict(alb=alb, spec=np.full(c.n, 0.2, F32), shin=np.full(c.n, 20.0, F32))


class GoldStarMat(rb.Mat):
    """A golden medallion target with an embossed star."""
    bump = 1.2

    def __init__(self, radius, hole=False, seed=1501):
        super().__init__(spec=1.0, shin=50.0)
        self.r = radius
        self.hole = hole
        self.seed = seed
        im = Image.new("L", (128, 128), 0)
        d = ImageDraw.Draw(im)
        pts = []
        for i in range(10):
            rr = 50 if i % 2 == 0 else 21
            a = math.radians(-90 + i * 36)
            pts.append((64 + rr * math.cos(a), 64 + rr * math.sin(a)))
        d.polygon(pts, fill=255)
        im = im.filter(ImageFilter.GaussianBlur(2))
        self.star = np.asarray(im, F32) / 255.0

    def _m(self, lx, ly):
        return rb.sample2d(self.star, lx / (2 * self.r) + 0.5, 0.5 - ly / (2 * self.r))

    def height(self, lx, ly, lz, prim):
        r = np.sqrt(lx ** 2 + ly ** 2)
        return self._m(lx, ly) * 1.5 + rb.smoothstep(self.r * 0.74, self.r * 0.8, r) * 1.2

    def surface(self, c):
        m = self._m(c.lx, c.ly)
        base = rb.mix(rb.col("#e8a820"), rb.col("#ffe27a"), m)
        r = np.sqrt(c.lx ** 2 + c.ly ** 2)
        base = rb.mix(base, rb.col("#c88a18"), rb.smoothstep(self.r * 0.74, self.r * 0.8, r) * 0.6)
        if self.hole:
            ang = np.arctan2(c.ly, c.lx)
            crack = rb.smoothstep(0.16, 0.0, np.abs(np.sin(ang * 2.5 + 0.3))) * rb.smoothstep(self.r * 0.7, 4.0, r)
            base = rb.mix(base, rb.col("#3a2008"), np.maximum(crack * 0.8, rb.smoothstep(8.0, 4.0, r) * 0.9))
        return dict(alb=base, spec=np.full(c.n, 0.9, F32), shin=np.full(c.n, 46.0, F32))


def _stick_prims(top, seed=1601):
    wood = rb.BoardMat(colors=("#a8743e", "#9a6a38"), width=7.0, axis=1, seed=seed)
    return [rb.Prim(lambda x, y, z: rb.sd_box(x, y - top / 2.0, z + 2.0, 3.6, top / 2.0, 2.4, 1.0), wood)]


def build_disc_target(kind, hit=False):
    rb.new_scene()
    r = TARGET_R[kind]
    cy = TARGET_STICK
    parts = _stick_prims(cy)
    if kind == "bullseye":
        disc = rb.Prim(lambda x, y, z: rb.extrude(np.sqrt(x * x + y * y) - r, z, 3.2, 1.4),
                       RingMat(r, hole=hit), pos=(0.0, cy, 2.0))
    else:
        disc = rb.Prim(lambda x, y, z: rb.extrude(np.sqrt(x * x + y * y) - r, z, 2.6, 1.6),
                       GoldStarMat(r, hole=hit), pos=(0.0, cy, 2.0))
    if hit:
        hole = rb.Prim(lambda x, y, z: rb.sd_cyl(x, z, y, 4.2, 9.0), rb.NoiseMat("#1a0f08", "#120a06", freq=0.3),
                       pos=(2.0, cy + 3.0, 2.0))
        disc = rb.Sub(disc, hole)
    parts.append(disc)
    return rb.U(*parts)


def render_disc_target(kind, hit):
    W, H = 96, 140
    res, cam = _prop_render(build_disc_target(kind, hit), W, H, 6, (-45, 45, -2, 130, -20, 20), shadow=False,
                            ink=0.4)
    return res, cam


def render_stick_only():
    rb.new_scene()
    scene = rb.U(*_stick_prims(TARGET_STICK))
    res, cam = _prop_render(scene, 40, 120, 6, (-15, 15, -2, 100, -10, 10), shadow=False)
    return res, cam


def _sheet_frame(name, index):
    sheet = Image.open(os.path.join(OUT_CHAR, name + ".png")).convert("RGBA")
    fw = rc.FRAME_W
    return sheet.crop((index * fw, 0, (index + 1) * fw, sheet.height))


def make_cutout_target(sheet, hit, stick):
    """A plywood cut-out of a character on a stick (carnival style): the rendered
    character, a fat cream plywood border with a bevel, an ink outline."""
    frame = _sheet_frame(sheet, 8 if hit else 0)
    sc = 0.6
    frame = frame.resize((int(frame.width * sc), int(frame.height * sc)), Image.LANCZOS)
    pad = 20
    big = Image.new("RGBA", (frame.width + pad * 2, frame.height + pad * 2), (0, 0, 0, 0))
    big.alpha_composite(frame, (pad, pad))
    a = np.asarray(big, F32)[..., 3] / 255.0
    inside = a > 0.4
    dist = ndi.distance_transform_edt(~inside)
    board = np.clip(6.5 - dist, 0, 1)
    # bevelled plywood: lit from the upper left
    gy, gx = np.gradient(ndi.gaussian_filter(board, 1.5))
    shade = np.clip(1.0 + (-gx * 0.45 - gy * 0.75) * 6.0, 0.7, 1.3)
    ply = np.zeros(a.shape + (3,), F32)
    ply[...] = (0.93, 0.84, 0.66)
    grain = ndi.gaussian_filter(np.random.default_rng(7).random(a.shape).astype(F32), (0.6, 3.0))
    ply *= (0.92 + 0.16 * grain)[..., None] * shade[..., None]
    ol = np.clip(8.6 - dist, 0, 1) * (1 - board)
    out = np.zeros(a.shape + (4,), F32)
    out[..., :3] = ply * board[..., None] + np.array(INK, F32)[None, None, :] / 255.0 * ol[..., None]
    out[..., 3] = np.clip(board + ol, 0, 1)
    base = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8))
    base.alpha_composite(big)
    # crop to content
    bb = base.getbbox()
    base = base.crop(bb)
    # assemble: stick under the board, the board's centre at TARGET_STICK above the base
    W = max(96, base.width + 4)
    H = int(TARGET_STICK + base.height / 2 + 8)
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    st = Image.fromarray(stick.rgba)
    canvas.alpha_composite(st, (int(W / 2 - stick_cam.ax), int(H - st.height)))
    canvas.alpha_composite(base, (int(W / 2 - base.width / 2), int(H - TARGET_STICK - base.height / 2)))
    return canvas


# =============================================================================
# Target Range booth (BuildSite sprite) + middle ledge + front counter
# Geometry (render px; the world origin is RANGE_BASE px above the sprite's bottom row)
# =============================================================================

RANGE_BASE = 24
RANGE_HW = 168.0                       # half width
COUNTER = dict(z=34.0, hz=14.0, h=64.0)
LEDGE = dict(z=-22.0, hz=4.0, h=142.0)
BACK_Z = -60.0
AWN_FRONT = (290.0, 42.0)              # (y, z) of the awning's front edge
AWN_BACK = (312.0, -72.0)
RANGE_LANES = dict(front=dict(y=118.0, z=8.0), back=dict(y=176.0, z=-40.0))


def godot_y(y, z):
    """Render point (y up, z toward the viewer) -> Godot local y below the BuildSite origin."""
    return (-RANGE_BASE - (y * COS - z * SIN)) / 2.0


def _bullseye_mask(size=160):
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    for i, v in enumerate((255, 0, 255, 0, 255)):
        r = size * (0.48 - i * 0.095)
        d.ellipse((size / 2 - r, size / 2 - r, size / 2 + r, size / 2 + r), fill=v)
    return np.asarray(im.filter(ImageFilter.GaussianBlur(1.0)), F32) / 255.0


def build_range(parts=("booth", "ledge", "counter")):
    rb.new_scene()
    seed = 1701
    hw = RANGE_HW
    out = []
    post_mat = rb.BoardMat(colors=("#7a5232", "#6b4628"), width=7.0, axis=1, seed=seed)
    trim = rb.BoardMat(colors=("#f0d070", "#e8c460"), width=10.0, axis=0, seed=seed + 9, grain=0.4)
    if "booth" in parts:
        # deck
        deck = rb.BoardMat(colors=("#a87a4a", "#9c6e40", "#b0824e"), width=13.0, axis=0, seed=seed + 1)
        out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y - 4.0, z + 12.0, hw, 4.0, 52.0, 1.5), deck))
        # painted back wall: dark teal planks with cream stars
        star = Image.new("L", (512, 256), 0)
        sd = ImageDraw.Draw(star)
        rng = np.random.default_rng(seed)
        for _ in range(16):
            cx, cy, rr = rng.uniform(20, 492), rng.uniform(20, 236), rng.uniform(6, 13)
            pts = []
            for i in range(10):
                r2 = rr if i % 2 == 0 else rr * 0.45
                a = math.radians(-90 + i * 36)
                pts.append((cx + r2 * math.cos(a), cy + r2 * math.sin(a)))
            sd.polygon(pts, fill=255)
        stars = np.asarray(star.filter(ImageFilter.GaussianBlur(1.0)), F32) / 255.0
        wall = rb.BoardMat(colors=("#2c5a52", "#27524a", "#30625a"), width=16.0, axis=1, seed=seed + 2, grain=0.6,
                           text_mask=stars, text_col="#f3e3b0", text_rect=(-hw + 8, 40.0, hw - 8, 300.0))
        out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y - 150.0, z - BACK_Z + 5.0, hw - 6.0, 150.0, 5.0, 1.0), wall))
        # big painted bullseye on the wall (behind the targets)
        bm = _bullseye_mask()
        out.append(rb.Prim(lambda x, y, z: rb.extrude(np.sqrt(x * x + y * y) - 46.0, z, 0.8, 0.4),
                           rb.DecalMat("#2c5a52", "#c8402e", bm, 46.0, fg2="#7a3a2a", seed=seed + 3),
                           pos=(0.0, 222.0, BACK_Z + 0.6)))
        # posts
        for px in (-hw + 4.0, hw - 4.0):
            for pz, ph in ((BACK_Z - 6.0, AWN_BACK[0] - 4.0), (AWN_FRONT[1] - 4.0, AWN_FRONT[0] - 4.0)):
                out.append(rb.Prim(lambda x, y, z, ph=ph: rb.sd_box(x, y - ph / 2.0, z, 6.0, ph / 2.0, 6.0, 1.5), post_mat,
                                   pos=(px, 0.0, pz)))
            # side rail between the posts (low)
            out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y - 150.0, z, 3.0, 4.0, 48.0, 1.0), post_mat,
                               pos=(px, 0.0, -14.0)))
        # striped awning + scalloped valance
        cloth = rb.NoiseMat("#c92a24", "#d83a2c", freq=0.05, bump=0.5, bump_freq=0.3,
                            stripes=(24.0, ("#d02c24", "#f6ead0")))
        (yb, zb), (yf, zf) = AWN_BACK, AWN_FRONT
        aw_hw = hw + 18.0

        def awning(x, y, z):
            t = (z - zb) / (zf - zb)
            yy = yb + (yf - yb) * t
            d = np.abs(y - yy) - 2.6
            return np.maximum(d, np.maximum(np.abs(x) - aw_hw, np.maximum(zb - z, z - zf))) * 0.92
        out.append(rb.Prim(awning, cloth))

        def valance(x, y, z):
            sc = np.abs(((x + aw_hw) % 24.0) - 12.0)
            bottom = yf - 26.0 + (12.0 - sc) * 0.0 - np.sqrt(np.maximum(0, 144.0 - (12.0 - sc) ** 2)) * 0.55
            d2 = np.maximum(np.maximum(y - yf, bottom - y), np.abs(x) - aw_hw)
            return rb.extrude(d2, z - zf, 1.8, 0.6)
        out.append(rb.Prim(valance, cloth))
        # sign board on top: "TARGET RANGE" + bullseyes
        tm = rb.text_mask("TARGET RANGE", size=110, pad=8)
        sign_y = yf + 34.0
        sign = rb.BoardMat(colors=("#8a2a1e", "#7e261c"), width=60.0, axis=0, seed=seed + 4, grain=0.3, text_mask=tm,
                           text_col="#fff0c0", text_rect=(-104.0, -14.0, 104.0, 14.0))
        out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 128.0, 24.0, 3.0, 2.0), sign, pos=(0.0, sign_y, zf - 18.0)))
        out.append(rb.Prim(lambda x, y, z: np.maximum(rb.sd_box(x, y, z, 133.0, 29.0, 2.4, 3.0),
                                                      -rb.sd_box(x, y, z, 126.0, 22.0, 6.0, 1.0)), trim,
                           pos=(0.0, sign_y, zf - 18.0)))
        for sx_ in (-150.0, 150.0):
            out.append(rb.Prim(lambda x, y, z: rb.extrude(np.sqrt(x * x + y * y) - 18.0, z, 3.0, 1.2),
                               RingMat(18.0, rings=4), pos=(sx_, sign_y, zf - 18.0)))
        # sign legs
        for lx_ in (-90.0, 90.0):
            out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, 3.0, 14.0, 2.0, 0.8), post_mat,
                               pos=(lx_, sign_y - 30.0, zf - 20.0)))
        # lanterns hanging under the awning corners
        lamp = rb.EmissiveMat(color="#ffe6a0", glow="#ffb347", amt=1.3)
        cage = rb.MetalMat(color="#2e2c2e", rust_amt=0.2)
        for lx_ in (-hw + 18.0, hw - 18.0):
            out.append(rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 7.0, 9.0, 7.0), lamp, pos=(lx_, yf - 44.0, zf - 8.0)))
            out.append(rb.Prim(lambda x, y, z: np.minimum(rb.sd_cyl(x, y - 10.0, z, 6.0, 2.0, 0.8),
                                                          rb.sd_capsule(x, y, z, (0, 10, 0), (0, 22, 0), 1.0)), cage,
                               pos=(lx_, yf - 44.0, zf - 8.0)))
    if "ledge" in parts:
        ledge_mat = rb.BoardMat(colors=("#c8402e", "#bc3a2a"), width=40.0, axis=0, seed=seed + 6, grain=0.4)
        lz, lhz, lh = LEDGE["z"], LEDGE["hz"], LEDGE["h"]
        out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y - lh / 2.0, z - lz, hw - 10.0, lh / 2.0, lhz, 1.0), ledge_mat))
        out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y - lh, z - lz, hw - 8.0, 3.0, lhz + 2.0, 1.0), trim))
        # carnival bulbs along the top
        bulb = rb.EmissiveMat(color="#fff2b0", glow="#ffc860", amt=0.7)
        n = 11
        for i in range(n):
            bx = -hw + 26.0 + i * (2 * hw - 52.0) / (n - 1)
            out.append(rb.Prim(lambda x, y, z: rb.sd_sphere(x, y, z, 3.6), bulb, pos=(bx, lh - 12.0, lz + lhz + 2.0)))
    if "counter" in parts:
        cz, chz, ch = COUNTER["z"], COUNTER["hz"], COUNTER["h"]
        tm = rb.text_mask("WIN COINS!", size=110, pad=8)
        front = rb.BoardMat(colors=("#2c5a52", "#30625a"), width=16.0, axis=1, seed=seed + 7, grain=0.5,
                            text_mask=tm, text_col="#ffe08a", text_rect=(-74.0, 18.0, 74.0, 44.0))
        out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y - ch / 2.0, z - cz, hw - 4.0, ch / 2.0, chz, 1.5), front))
        top = rb.BoardMat(colors=("#c08a50", "#b47c44"), width=12.0, axis=0, seed=seed + 8)
        out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y - ch - 3.5, z - cz, hw + 4.0, 3.5, chz + 6.0, 1.5), top))
        out.append(rb.Prim(lambda x, y, z: rb.sd_box(x, y - 5.0, z - cz, hw, 5.0, chz + 2.0, 1.0), trim))
        for sx_ in (-128.0, 128.0):
            out.append(rb.Prim(lambda x, y, z: rb.extrude(np.sqrt(x * x + y * y) - 17.0, z, 2.0, 1.0),
                               RingMat(17.0, rings=4, seed=1402), pos=(sx_, ch / 2.0 + 2.0, cz + chz + 1.0)))
    return rb.U(*out)


def render_range(parts):
    W, H = 400, 480
    cam = rb.Cam(W, H, (W / 2, H - RANGE_BASE), tilt=TILT)
    shadow = "booth" in parts
    res = rb.render(build_range(parts), cam, bounds=(-200, 200, -5, 380, -90, 70), shadow_pad=(380, 200),
                    shadow_center=(0.0, RANGE_BASE * 0.5), ground_shadow=shadow, ink=0.5, ink_depth=12.0)
    return res, cam


# =============================================================================
# Medal emblems (new icons for make_medal_art's badge renderer)
# =============================================================================

def _medal_icons():
    import make_medal_art as mm

    def icon_gun(d):
        d.rounded_rectangle([70, 150, 420, 250], radius=24, fill=255)          # slide
        d.rectangle([420, 172, 470, 228], fill=215)                            # muzzle
        d.line([(96, 176), (400, 176)], fill=0, width=10)
        for x in range(300, 400, 26):
            d.line([(x, 200), (x + 12, 236)], fill=150, width=9)               # grip lines on slide
        d.polygon([(90, 250), (210, 250), (176, 440), (60, 440)], fill=230)    # grip
        d.line([(100, 290), (170, 290)], fill=150, width=10)
        d.ellipse([196, 236, 300, 330], fill=200)                              # trigger guard
        d.ellipse([220, 256, 276, 310], fill=0)
        d.line([(244, 256), (236, 292)], fill=255, width=14)                   # trigger

    def icon_crate(d):
        d.rounded_rectangle([80, 120, 432, 452], radius=18, fill=215)
        d.rounded_rectangle([110, 150, 402, 422], radius=8, fill=170)
        for y in (240, 332):
            d.line([(110, y), (402, y)], fill=0, width=10)
        d.line([(120, 410), (392, 162)], fill=235, width=46)
        for x, y in ((80, 120), (432, 120), (80, 452), (432, 452)):
            d.rectangle([x - 34, y - 34, x + 34, y + 34], fill=255)
        # parachute dome on top
        d.chord([140, 20, 372, 170], 180, 360, fill=255)
        for x in (180, 256, 332):
            d.line([(x, 96), (256 + (x - 256) * 0.4, 128)], fill=0, width=8)

    def icon_goblin(d):
        d.chord([50, 40, 462, 380], 180, 360, fill=255)                       # cap
        for x, y, r in ((150, 120, 30), (300, 90, 26), (390, 170, 24)):
            d.ellipse([x - r, y - r, x + r, y + r], fill=200)
        d.rounded_rectangle([110, 206, 402, 470], radius=90, fill=225)        # face
        d.rounded_rectangle([100, 236, 412, 312], radius=36, fill=80)         # bandit mask
        d.ellipse([160, 252, 230, 296], fill=255)
        d.ellipse([282, 252, 352, 296], fill=255)
        d.ellipse([196, 262, 222, 288], fill=60)
        d.ellipse([318, 262, 344, 288], fill=60)
        d.chord([150, 300, 362, 440], 0, 180, fill=0)                        # grin
        d.chord([166, 300, 346, 410], 0, 180, fill=255)
        d.rectangle([272, 352, 300, 386], fill=170)                           # gold tooth

    def icon_target(d):
        for i, v in enumerate((255, 120, 255, 120, 255)):
            r = 226 - i * 46
            d.ellipse([256 - r, 256 - r, 256 + r, 256 + r], fill=v)
        d.line([(256, 256), (470, 42)], fill=0, width=34)
        d.line([(256, 256), (470, 42)], fill=235, width=18)
        d.polygon([(470, 42), (400, 52), (460, 112)], fill=235)

    def icon_turret(d):
        d.polygon([(110, 462), (402, 462), (360, 330), (152, 330)], fill=215)   # base
        d.line([(132, 400), (380, 400)], fill=0, width=10)
        d.chord([140, 200, 372, 420], 180, 360, fill=255)                     # dome
        d.rounded_rectangle([300, 230, 486, 282], radius=20, fill=235)        # barrel
        d.rectangle([470, 222, 492, 290], fill=200)
        d.ellipse([200, 246, 244, 290], fill=120)

    def icon_waves(d):
        for i, y in enumerate((150, 270, 390)):
            pts = []
            for k in range(41):
                x = 40 + k * 432 / 40
                pts.append((x, y - 48 * math.sin(k / 40 * math.pi * 2.5 + i * 0.8)))
            d.line(pts, fill=255 - i * 40, width=56, joint="curve")

    def icon_castle(d):
        d.rectangle([110, 190, 402, 470], fill=215)
        for x in range(110, 402, 74):
            d.rectangle([x, 140, x + 40, 200], fill=215)
        d.rectangle([200, 60, 312, 200], fill=255)
        for x in range(200, 312, 44):
            d.rectangle([x, 30, x + 24, 70], fill=255)
        d.rounded_rectangle([212, 340, 300, 470], radius=44, fill=60)
        d.ellipse([234, 100, 278, 150], fill=90)
        d.polygon([(256, 30), (256, -40), (330, -10)], fill=235)

    for name, fn in (("gun", icon_gun), ("crate", icon_crate), ("goblin", icon_goblin), ("target", icon_target),
                     ("turret", icon_turret), ("waves", icon_waves), ("castle", icon_castle)):
        mm.ICONS[name] = fn
    return mm


NEW_ICONS = ("gun", "crate", "goblin", "target", "turret", "waves", "castle")


def render_medals():
    """Badges for medal catalog entries that use the new emblems."""
    mm = _medal_icons()
    out = []
    for tier, icon in mm.catalog_pairs():
        if icon in NEW_ICONS:
            img = mm.render(tier, icon)
            out.append(_save(img, os.path.join(OUT_MEDALS, "%s_%s.png" % (tier, icon))))
    return out


# =============================================================================
# Jobs
# =============================================================================

def _job(job):
    kind, arg = job
    if kind == "goblin":
        return kind, arg, render_goblin_frame(arg)
    if kind == "crate":
        res, cam = render_crate(arg)
        return kind, arg, (res.rgba, res.shadow)
    if kind == "parachute":
        res, cam = render_parachute()
        return kind, arg, res.rgba
    if kind == "target":
        name, hit = arg
        res, cam = render_disc_target(name, hit)
        return kind, arg, res.rgba
    if kind == "range":
        res, cam = render_range(arg)
        return kind, arg, (res.rgba, res.glow, res.shadow)
    if kind == "stick":
        res, cam = render_stick_only()
        return kind, arg, (res.rgba, cam.ax, cam.ay)
    raise ValueError(kind)


stick_cam = None


def main():
    global stick_cam
    args = [a for a in sys.argv[1:]]
    preview = None
    if "--preview" in args:
        i = args.index("--preview")
        preview = args[i + 1]
        del args[i:i + 2]
    want = args

    def on(name):
        return not want or any(w in name for w in want)

    jobs = []
    if on("goblin"):
        jobs += [("goblin", f) for f in rc.FRAMES]
    if on("crate"):
        jobs += [("crate", k) for k in ("crate", "crate_open", "crate_lid")]
    if on("parachute"):
        jobs.append(("parachute", None))
    if on("target"):
        jobs += [("target", (k, h)) for k in ("bullseye", "gold") for h in (False, True)]
        jobs.append(("stick", None))
    if on("range"):
        jobs += [("range", ("booth", "ledge", "counter")), ("range", ("booth",)), ("range", ("ledge",)),
                 ("range", ("counter",))]
    # slow ones first
    order = {"range": 0, "goblin": 1}
    jobs.sort(key=lambda j: order.get(j[0], 2))
    workers = min(int(os.environ.get("RENDER_WORKERS", os.cpu_count() or 1)), 4)
    if workers > 1 and len(jobs) > 1:
        with Pool(workers) as pool:
            results = pool.map(_job, jobs, chunksize=1)
    else:
        results = [_job(j) for j in jobs]
    os.makedirs(OUT_FUN, exist_ok=True)
    written = []
    goblin_frames = {}
    targets = {}
    ranges = {}
    stick = None
    for kind, arg, data in results:
        if kind == "goblin":
            goblin_frames[arg] = data
        elif kind == "crate":
            rgba, shadow = data
            img = Image.fromarray(rgba)
            if arg == "crate_lid":
                written.append(_save(rb.crop_centered(img, margin=2), os.path.join(OUT_FUN, "crate_lid.png")))
            else:
                img, _ = rb.crop_bottom_anchored(img)
                written.append(_save(img, os.path.join(OUT_FUN, arg + ".png")))
                if shadow is not None:
                    written.append(_save(rb.crop_centered(Image.fromarray(shadow), margin=2),
                                         os.path.join(OUT_FUN, "crate_shadow.png")))
        elif kind == "parachute":
            img, _ = rb.crop_bottom_anchored(Image.fromarray(data))
            written.append(_save(img, os.path.join(OUT_FUN, "parachute.png")))
        elif kind == "target":
            targets[arg] = Image.fromarray(data)
        elif kind == "stick":
            stick = data
        elif kind == "range":
            ranges[arg] = data
    if goblin_frames:
        strip = np.concatenate([goblin_frames[f] for f in rc.FRAMES], axis=1)
        written.append(_save(Image.fromarray(strip, "RGBA"), os.path.join(OUT_CHAR, "goblin.png")))
    if targets:
        for (name, hit), img in targets.items():
            img, _ = rb.crop_bottom_anchored(img)
            written.append(_save(img, os.path.join(OUT_FUN, "target_%s%s.png" % (name, "_hit" if hit else ""))))
    if stick is not None:
        class _Cam:
            pass
        stick_cam = _Cam()
        rgba, stick_cam.ax, stick_cam.ay = stick

        class _Res:
            pass
        st = _Res()
        st.rgba = rgba
        for name, sheet in (("blue", "neighbor"), ("friend", "helper_red")):
            for hit in (False, True):
                img = make_cutout_target(sheet, hit, st)
                written.append(_save(img, os.path.join(OUT_FUN, "target_%s%s.png" % (name, "_hit" if hit else ""))))
    if ranges:
        full = ranges.get(("booth", "ledge", "counter"))
        layers = {"booth": ranges.get(("booth",)), "ledge": ranges.get(("ledge",)), "counter": ranges.get(("counter",))}
        imgs = [Image.fromarray(full[0])] + [Image.fromarray(v[0]) for v in layers.values() if v is not None]
        box = _crop_box_union(imgs)
        # the BuildSite sprite: the full render (ledge + counter get covered by their own layers)
        written.append(_save(Image.fromarray(full[0]).crop(box), os.path.join(OUT_FUN, "target_range.png")))
        glow = np.zeros_like(full[0])
        for v in [full] + [v for v in layers.values() if v is not None]:
            if v[1] is not None:
                glow = np.maximum(glow, v[1])
        written.append(_save(Image.fromarray(glow).crop(box), os.path.join(OUT_FUN, "target_range_glow.png")))
        written.append(_save(rb.crop_centered(Image.fromarray(full[2]), margin=2),
                             os.path.join(OUT_FUN, "target_range_shadow.png")))
        if layers["ledge"] is not None:
            written.append(_save(Image.fromarray(layers["ledge"][0]).crop(box), os.path.join(OUT_FUN, "target_range_ledge.png")))
        if layers["counter"] is not None:
            written.append(_save(Image.fromarray(layers["counter"][0]).crop(box),
                                 os.path.join(OUT_FUN, "target_range_counter.png")))
        # 1x composite for menus: back targets -> ledge -> front targets -> counter
        comp = Image.fromarray(full[0]).crop(box)
        w, h = comp.size
        cx = w / 2.0
        demo = [("target_blue.png", -60.0, "back"), ("target_bullseye.png", 70.0, "back"),
                ("target_bullseye.png", -20.0, "front"), ("target_gold.png", 104.0, "front")]
        for stage in ("back", "ledge", "front", "counter"):
            if stage in ("ledge", "counter"):
                if layers[stage] is not None:
                    comp.alpha_composite(Image.fromarray(layers[stage][0]).crop(box))
                continue
            for fname, x, lane in demo:
                p = os.path.join(OUT_FUN, fname)
                if lane != stage or not os.path.exists(p):
                    continue
                t = Image.open(p).convert("RGBA")
                ln = RANGE_LANES[lane]
                # disc centre in sprite px: bottom row = origin
                sy = h + 2 * godot_y(ln["y"], ln["z"])
                comp.alpha_composite(t, (int(cx + x - t.width / 2), int(sy + TARGET_STICK - t.height)))
        small = comp.resize((w // 2, h // 2), Image.LANCZOS)
        written.append(_save(small, os.path.join(OUT_FUN_1X, "target_range.png")))
        print("Target Range lanes (Godot local y of the disc centre, BuildSite origin):")
        for k, ln in RANGE_LANES.items():
            print("  %s: %.1f" % (k, godot_y(ln["y"], ln["z"])))
        print("  counter top front edge: %.1f, ledge top: %.1f" % (
            godot_y(COUNTER["h"] + 7.0, COUNTER["z"] + COUNTER["hz"] + 6.0), godot_y(LEDGE["h"] + 3.0, LEDGE["z"] + LEDGE["hz"])))
        print("  sprite size (2x): %dx%d" % (w, h))
    if on("plane"):
        written.append(_save(render_plane_shadow(), os.path.join(OUT_FUN, "plane_shadow.png")))
    if on("medal"):
        written += render_medals()
    if preview:
        os.makedirs(preview, exist_ok=True)
        pngs = [p for p in written if p.endswith(".png")]
        thumbs = []
        for p in pngs:
            im = Image.open(p).convert("RGBA")
            if im.width > 420:
                im = im.resize((im.width // 2, im.height // 2), Image.LANCZOS)
            thumbs.append(im)
        cols = 6
        cw = max(t.width for t in thumbs) + 8
        chh = max(t.height for t in thumbs) + 8
        rows = (len(thumbs) + cols - 1) // cols
        sheet = Image.new("RGBA", (cols * cw, rows * chh), (112, 170, 84, 255))
        for i, t in enumerate(thumbs):
            sheet.alpha_composite(t, ((i % cols) * cw + 4, (i // cols) * chh + 4))
        sheet.save(os.path.join(preview, "fun_sheet.png"))
        print("preview:", os.path.join(preview, "fun_sheet.png"))


if __name__ == "__main__":
    main()
