#!/usr/bin/env python3
"""Render the v0.7 night RAIDERS (angry blue mushrooms with gear).

    python3 tools/render_raiders.py                      # every sheet + props
    python3 tools/render_raiders.py --only raider_grunt  # one sheet
    python3 tools/render_raiders.py --preview DIR        # also big preview PNGs
    python3 tools/render_raiders.py --frames idle_a windup --preview DIR   # quick look

Same pre-rendered 3D look as the v0.6 characters: this tool imports
tools/render_characters.py (A1's SDF mushroom model, light rig, face painter and
ray marcher) and adds GEAR to it as extra SDF parts with their own materials:

  raider_grunt   steel horned helmet + spiked wooden club     (melee)
  raider_gunner  tinted goggles + chunky blaster with a glowing core (shoots)
  raider_bomber  bomb backpack with a lit fuse + chest straps (runs at buildings)
  raider_shield  crested helmet + big round shield            (blocks bullets)
  raider_shield_broken  the same raider after his shield broke (bare fists)

Faces use A1's v0.9 face parts (our own cartoon style: angry brows, gritted
teeth): brute (unibrow + gap-toothed grimace + stubble), sniper (squint +
stitched scar), maniac (mismatched wild eyes + wide teeth), stoic (flat heavy
brows + scar over the eye).

Output (2x art, shown at scale 0.5 x CharacterLook.display_scale in Godot):
  assets/sprites/characters/hd/raider_{grunt,gunner,bomber,shield,shield_broken}.png
      one row of 10 frames of 160 x 144, feet (anchor) at (80, 140):
      0 idle_a  1 idle_b  2-5 walk  6 windup  7 strike  8 hurt  9 ko  (no roll frame)
      gunner: windup = aiming, strike = firing (recoil).
      bomber: windup/strike = fuse about to blow (arms up).
  assets/sprites/characters/hd/raider_blaster.png  96 x 48, the held blaster alone
      (pointing right; grip/hand at pixel (22, 30)) for the neighbor's gun.
  assets/sprites/characters/hd/raider_bomb.png     64 x 64, the bomb alone,
      bottom-centre anchored (dropped bomb of a knocked-out bomber).

Deterministic (fixed seeds). Needs numpy, scipy, pillow. ~40 s on 4 cores.
"""
import argparse
import math
import os
import sys
from multiprocessing import Pool

for _var in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ.setdefault(_var, "1")

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402
from scipy import ndimage as ndi  # noqa: E402

import render_characters as rc  # noqa: E402

ROOT = rc.ROOT
OUT_DIR = rc.OUT_DIR

FRAMES = ["idle_a", "idle_b", "walk_0", "walk_1", "walk_2", "walk_3", "windup", "strike", "hurt", "ko"]

# --- Characters ----------------------------------------------------------------
RAIDERS = {
    "raider_grunt": dict(cap=(36, 76, 206), spots=(234, 236, 228), stem=(230, 210, 176), limbs=(34, 32, 48),
                         face="brute", seed=71, spot_layout=0, gear="grunt"),
    "raider_gunner": dict(cap=(26, 120, 212), spots=(228, 240, 240), stem=(232, 214, 182), limbs=(28, 36, 52),
                          face="sniper", seed=73, spot_layout=2, gear="gunner"),
    "raider_bomber": dict(cap=(82, 64, 202), spots=(240, 232, 236), stem=(236, 214, 178), limbs=(40, 30, 50),
                          face="maniac", seed=79, spot_layout=3, gear="bomber"),
    "raider_shield": dict(cap=(24, 56, 168), spots=(226, 232, 236), stem=(224, 204, 172), limbs=(30, 30, 44),
                          face="stoic", seed=83, spot_layout=1, gear="shield", cap_scale=(1.03, 1.0, 1.03)),
    # The shield raider after his shield broke: same guy, bare fists.
    "raider_shield_broken": dict(cap=(24, 56, 168), spots=(226, 232, 236), stem=(224, 204, 172), limbs=(30, 30, 44),
                                 face="stoic", seed=83, spot_layout=1, gear="shield_broken",
                                 cap_scale=(1.03, 1.0, 1.03)),
}

# --- Gear materials --------------------------------------------------------------
M_STEEL, M_WOOD, M_GUNMETAL, M_GLOW, M_LEATHER, M_GLASS, M_BONE, M_BOMB, M_ROPE, M_SPARK, M_PAINT = range(11)
GEAR_ALBEDO = {
    M_STEEL: (150, 158, 170), M_WOOD: (132, 84, 46), M_GUNMETAL: (44, 50, 66), M_GLOW: (120, 220, 255),
    M_LEATHER: (88, 56, 36), M_GLASS: (28, 70, 84), M_BONE: (236, 222, 192), M_BOMB: (22, 22, 30),
    M_ROPE: (196, 160, 106), M_SPARK: (255, 200, 90), M_PAINT: (40, 84, 210),
}
GEAR_SPEC = {M_STEEL: (0.9, 70.0), M_WOOD: (0.12, 12.0), M_GUNMETAL: (0.7, 55.0), M_GLOW: (0.6, 40.0),
             M_LEATHER: (0.2, 14.0), M_GLASS: (1.4, 90.0), M_BONE: (0.35, 30.0), M_BOMB: (1.1, 70.0),
             M_ROPE: (0.05, 8.0), M_SPARK: (0.0, 8.0), M_PAINT: (0.3, 26.0)}
GEAR_EMISSIVE = {M_GLOW: (0.35, 0.85, 1.25), M_SPARK: (1.6, 0.9, 0.25)}


# =============================================================================
# SDF helpers (unit space = frame pixels at scale 1)
# =============================================================================

def sd_round_box(q, half, r):
    d = np.abs(q) - (np.asarray(half, dtype=np.float64) - r)
    outside = np.sqrt(np.sum(np.maximum(d, 0.0) ** 2, axis=1))
    inside = np.minimum(np.max(d, axis=1), 0.0)
    return outside + inside - r


def sd_cyl_x(q, x0, x1, r):
    """Capped cylinder along local x from x0 to x1."""
    dx = np.maximum(x0 - q[:, 0], q[:, 0] - x1)
    dr = np.sqrt(q[:, 1] ** 2 + q[:, 2] ** 2) - r
    return np.minimum(np.maximum(dx, dr), 0.0) + np.sqrt(np.maximum(dx, 0.0) ** 2 + np.maximum(dr, 0.0) ** 2)


def sd_torus_x(q, R, r):
    """Torus around the local x axis (ring in the y/z plane)."""
    ring = np.sqrt(q[:, 1] ** 2 + q[:, 2] ** 2) - R
    return np.sqrt(ring ** 2 + q[:, 0] ** 2) - r


def frame_from(d, up_hint=(0.0, 1.0, 0.0)):
    """Rotation whose local x = d (unit), local y as close to up_hint as possible."""
    d = rc.normalize(d)
    u = np.asarray(up_hint, dtype=np.float64)
    u = u - d * float(u @ d)
    if np.linalg.norm(u) < 1e-6:
        u = np.array([0.0, 0.0, 1.0]) - d * d[2]
    u = rc.normalize(u)
    s = np.cross(d, u)
    return np.stack([d, u, s], axis=1)


class Part:
    """One gear item: primitives (fn(P) -> distance, material) + a bounding sphere."""

    def __init__(self, center, radius):
        self.center = np.asarray(center, dtype=np.float64)
        self.radius = float(radius)
        self.prims = []

    def add(self, mat, fn):
        self.prims.append((mat, fn))
        return self


# =============================================================================
# Poses
# =============================================================================

def _arm(elbow, hand):
    return rc._arm(elbow, hand)


def raider_pose(kind, name):
    p = rc.make_pose(name)
    walk = name.startswith("walk_")
    k = int(name[-1]) if walk else 0
    swing = [1.0, 0.0, -1.0, 0.0][k] if walk else 0.0
    back_swing = _arm((-5 + 5 * swing, -8, -1), (-6 + 11 * swing, -16 + 2 * abs(swing), 0))
    if kind == "grunt":
        p["club"] = (0.72, 0.7, 0.05)
        if name in ("idle_a", "idle_b") or walk:
            p["arm_f"] = _arm((7, -9, 4), (12, -13, 7))
            if walk:
                p["arm_b"] = back_swing
        elif name == "windup":     # club cocked back behind him, low (baseball backswing)
            p["arm_f"] = _arm((-14, -6, 16), (-38, -8, 12))
            p["club"] = (-0.8, 0.58, -0.12)
            p["lean"] = -0.2
        elif name == "strike":
            p["arm_f"] = _arm((8, -4, 6), (13, -8, 8))
            p["club"] = (0.82, -0.52, 0.05)
        elif name == "hurt":
            p["club"] = (0.35, 0.94, 0.0)
        elif name == "ko":
            p["club"] = (0.95, -0.3, 0.05)
    elif kind == "gunner":
        p["gun"] = (0.95, -0.3, 0.0)
        if name in ("idle_a", "idle_b") or walk:
            p["arm_f"] = _arm((6, -10, 5), (13, -13, 8))
            if walk:
                p["arm_b"] = back_swing
        elif name == "windup":     # aiming: arm out straight, steady, rage squint
            p.update(lean=0.04, head_roll=0.02, cap_tilt=0.03, leg_f=(9.0, 0.0), leg_b=(-7.0, 0.0))
            p["arm_f"] = _arm((11, -3, 5), (21, -4, 8))
            p["arm_b"] = _arm((10, -7, 6), (18, -8, 8))
            p["gun"] = (1.0, 0.0, 0.0)
        elif name == "strike":     # firing: recoil kicks the blaster up
            p.update(lean=-0.1, head_roll=0.05, cap_tilt=0.08, leg_f=(9.0, 0.0), leg_b=(-8.0, 0.0))
            p["arm_f"] = _arm((10, -1, 5), (17, 2, 8))
            p["arm_b"] = _arm((8, -6, 6), (14, -6, 8))
            p["gun"] = (0.88, 0.48, 0.0)
        elif name == "hurt":
            p["gun"] = (0.5, 0.87, 0.0)
        elif name == "ko":
            p["gun"] = (0.9, -0.42, 0.0)
    elif kind == "bomber":
        if walk:
            # Running flat out: bigger lean, pumping arms.
            p["lean"] = 0.17
            p["arm_f"] = _arm((5 - 7 * swing, -6, 3), (8 - 14 * swing, -12 + 4 * abs(swing), 5))
            p["arm_b"] = _arm((-5 + 7 * swing, -6, -1), (-8 + 14 * swing, -12 + 4 * abs(swing), 0))
        elif name in ("windup", "strike"):
            # Fuse about to blow: arms flung up, cackling.
            up = 1.0 if name == "windup" else 1.15
            p.update(lean=-0.06 if name == "windup" else 0.04, bob=2.0, expr="rage", cap_tilt=0.08,
                     leg_f=(8.0, 0.0), leg_b=(-8.0, 0.0), head_roll=0.04 if name == "windup" else -0.04)
            p["arm_f"] = _arm((6, 8 * up, 4), (11, 19 * up, 6))
            p["arm_b"] = _arm((-6, 8 * up, -1), (-11, 19 * up, 0))
    elif kind == "shield":
        p["shield"] = (0.0, 0.0)
        if name in ("idle_a", "idle_b") or walk:
            p["arm_f"] = _arm((7, -7, 6), (12, -10, 9))
            if walk:
                p["arm_b"] = back_swing
        elif name == "windup":     # pulls the shield back for a bash
            p["arm_f"] = _arm((3, -7, 8), (5, -10, 10))
            p["lean"] = -0.2
        elif name == "strike":     # shield bash
            p["arm_f"] = _arm((12, -4, 6), (21, -6, 8))
            p["lean"] = 0.24
        elif name == "hurt":
            p["arm_f"] = _arm((8, -2, 6), (13, 2, 9))
        elif name == "ko":
            p["arm_f"] = _arm((10, 2, 4), (18, 3, 7))
            p["shield"] = (0.0, -0.6)
    return p


# =============================================================================
# The raider model: A1's mushroom + gear
# =============================================================================

class RaiderModel(rc.Model):
    def __init__(self, spec, pose, scale=1.0):
        super().__init__(spec, pose, scale)
        self.kind = spec["gear"]
        self.parts = []
        self.glows = []          # (world point, radius, colour) for the sheet's emissive halos
        build = {"grunt": self._gear_grunt, "gunner": self._gear_gunner, "bomber": self._gear_bomber,
                 "shield": self._gear_shield,
                 "shield_broken": lambda: self._helmet(horns=False, crest=True)}[self.kind]
        build()

    # --- gear builders ---------------------------------------------------------
    def _helmet(self, horns=True, crest=False):
        cap = self.cap
        squash = self.cap_squash
        outer = self.cap_outer_r * np.array([1.06, 1.1, 1.06])

        def cap_q(P):
            q = cap.to_local(P)
            q[:, 1] /= squash
            return q

        top = cap.apply(np.array([0.0, outer[1], 0.0]))
        part = Part(cap.apply(np.array([0.0, 22.0, 0.0])), max(outer) + 30.0)

        def shell(P):
            q = cap_q(P)
            d = rc.sd_ellipsoid(q, outer)
            return rc.smax(d, 15.0 - q[:, 1], 2.0)

        def band(P):
            q = cap_q(P)
            ring = np.abs(rc.sd_ellipsoid(q, outer * np.array([1.015, 1.0, 1.015]))) - 1.8
            return np.maximum(ring, np.abs(q[:, 1] - 17.0) - 3.2)

        part.add(M_STEEL, shell).add(M_STEEL, band)
        # Rivets around the band.
        rivets = []
        for a in np.linspace(0.0, 2 * math.pi, 10, endpoint=False):
            rr = np.array([math.sin(a) * outer[0] * 1.02, 17.0, math.cos(a) * outer[2] * 1.02])
            rr[0] *= math.sqrt(max(0.0, 1.0 - (17.0 / outer[1]) ** 2)) * 1.01
            rr[2] *= math.sqrt(max(0.0, 1.0 - (17.0 / outer[1]) ** 2)) * 1.01
            rivets.append(rr)
        rivets = np.array(rivets)

        def rivet_fn(P):
            q = cap_q(P)
            d = np.full(len(q), 1e9)
            for r in rivets:
                d = np.minimum(d, rc.sd_sphere(q, r, 2.3))
            return d

        part.add(M_STEEL, rivet_fn)
        if horns:
            for sgn in (-1.0, 1.0):
                a = np.array([sgn * outer[0] * 0.8, 21.0, 2.0])
                b = np.array([sgn * (outer[0] + 8.0), 26.0, 4.0])
                c = np.array([sgn * (outer[0] + 11.0), 39.0, 5.0])

                def horn(P, a=a, b=b, c=c):
                    q = cap_q(P)
                    return np.minimum(rc.sd_tapered_capsule(q, a, b, 6.5, 4.2),
                                      rc.sd_tapered_capsule(q, b, c, 4.2, 1.0))

                part.add(M_BONE, horn)
        if crest:
            def crest_fn(P):
                q = cap_q(P)
                fin = np.abs(q[:, 0]) - 2.6
                dome = rc.sd_ellipsoid(q - np.array([0.0, 4.0, -4.0]), outer * np.array([1.0, 1.12, 1.08]))
                return rc.smax(np.maximum(fin, dome), 22.0 - q[:, 1], 1.5)

            part.add(M_PAINT, crest_fn)
        self.parts.append(part)
        return top

    def _hand(self):
        return self.arms[0][2]

    def _gear_grunt(self):
        self._helmet(horns=True)
        h = self._hand()
        d = rc.normalize(self.pose["club"])
        R = frame_from(d, (0.0, 0.0, 1.0))
        part = Part(h + d * 18.0, 34.0)
        base = h - d * 6.0
        mid = h + d * 16.0
        tip = h + d * 34.0
        part.add(M_WOOD, lambda P: rc.sd_tapered_capsule(P, base, mid, 2.6, 3.8))
        part.add(M_WOOD, lambda P: rc.sd_tapered_capsule(P, h + d * 14.0, tip, 4.8, 8.6))
        part.add(M_STEEL, lambda P: rc.sd_tapered_capsule(P, h + d * 13.0, h + d * 15.5, 5.4, 5.4))
        spikes = []
        for k, (a, off) in enumerate(((0.0, 24.0), (math.pi * 0.5, 27.0), (math.pi, 23.0), (math.pi * 1.5, 26.0),
                                      (math.pi * 0.25, 31.0), (math.pi * 1.25, 30.0), (math.pi * 0.75, 33.0))):
            side = R[:, 1] * math.cos(a) + R[:, 2] * math.sin(a)
            root = h + d * off
            rad = 4.8 + (off - 14.0) / 20.0 * 3.8
            spikes.append((root + side * (rad - 1.0), root + side * (rad + 6.5)))

        def spike_fn(P):
            dd = np.full(len(P), 1e9)
            for a, b in spikes:
                dd = np.minimum(dd, rc.sd_tapered_capsule(P, a, b, 2.2, 0.4))
            return dd

        part.add(M_STEEL, spike_fn)
        self.parts.append(part)

    def _gear_gunner(self):
        # Goggles over the eyes + strap around the head.
        head = self.head
        rx, ry, rz = self.head_r
        lenses = []
        for fu, fv in (rc.LE, rc.RE):
            lon = fu * rc.FACE_SPAN
            y = fv * ry * rc.FACE_V_SCALE
            lat = math.asin(max(-0.95, min(0.95, y / ry)))
            p = np.array([rx * math.sin(lon) * math.cos(lat), y, rz * math.cos(lon) * math.cos(lat)])
            n = rc.normalize(np.array([p[0] / rx ** 2, p[1] / ry ** 2, p[2] / rz ** 2]))
            lenses.append((p, n))
        lens_y = (lenses[0][0][1] + lenses[1][0][1]) * 0.5
        part = Part(head.apply(np.array([0.0, lens_y, 0.0])), max(self.head_r) + 14.0)
        head_r = np.array(self.head_r, dtype=np.float64)

        def strap(P):
            q = head.to_local(P)
            ring = np.abs(rc.sd_ellipsoid(q, head_r + 1.6)) - 1.7
            return np.maximum(ring, np.abs(q[:, 1] - lens_y) - 3.4)

        part.add(M_LEATHER, strap)
        for p, n in lenses:
            Rl = frame_from(n, (0.0, 1.0, 0.0))
            xf = rc.Xf(Rl, p)

            def frame_fn(P, xf=xf):
                q = xf.to_local(head.to_local(P))
                return sd_cyl_x(q, -2.0, 4.6, 9.6)

            def glass_fn(P, xf=xf):
                q = xf.to_local(head.to_local(P))
                return rc.sd_sphere(q, np.array([-2.5, 0.0, 0.0]), 9.0)

            part.add(M_GUNMETAL, frame_fn).add(M_GLASS, glass_fn)
        self.parts.append(part)
        # Blaster.
        self._blaster(self._hand(), rc.normalize(self.pose["gun"]))

    def _blaster(self, h, d, scale=1.0):
        R = frame_from(d, (0.0, 1.0, 0.0))
        xf = rc.Xf(R, h)
        s = scale
        part = Part(h + d * 10.0 * s, 30.0 * s)

        def loc(P):
            return xf.to_local(P) / s

        part.add(M_GUNMETAL, lambda P: sd_round_box(loc(P) - np.array([7.0, 2.5, 0.0]), (12.5, 5.2, 4.4), 1.8) * s)
        part.add(M_GUNMETAL, lambda P: sd_round_box(loc(P) - np.array([-6.5, 1.2, 0.0]), (5.0, 3.6, 3.0), 1.2) * s)
        part.add(M_LEATHER, lambda P: sd_round_box(loc(P) - np.array([-0.5, -5.5, 0.0]), (2.6, 5.4, 3.0), 1.1) * s)
        part.add(M_STEEL, lambda P: sd_cyl_x(loc(P) - np.array([0.0, 2.6, 0.0]), 18.0, 29.0, 2.6) * s)
        part.add(M_STEEL, lambda P: sd_cyl_x(loc(P) - np.array([0.0, 2.6, 0.0]), 27.0, 31.0, 3.7) * s)
        part.add(M_GLOW, lambda P: sd_cyl_x(loc(P) - np.array([0.0, 7.4, 0.0]), 0.0, 15.0, 3.1) * s)
        part.add(M_STEEL, lambda P: sd_round_box(loc(P) - np.array([16.0, 9.3, 0.0]), (1.5, 2.0, 0.9), 0.4) * s)
        part.add(M_GLOW, lambda P: sd_torus_x(loc(P) - np.array([22.5, 2.6, 0.0]), 3.2, 0.9) * s)
        self.parts.append(part)
        self.glows.append((h + R @ np.array([7.5, 7.4, 0.0]) * s, 7.0 * s, (0.4, 0.85, 1.0)))

    def _bomb_parts(self, xf, c):
        """Bomb + nozzle + fuse + spark around centre c, in the local space of xf."""
        nozzle = c + np.array([4.5, 18.0, 0.0])
        f0 = nozzle + np.array([0.0, 3.0, 0.0])
        f1 = f0 + np.array([-1.0, 9.0, 1.0])
        f2 = f1 + np.array([-6.0, 7.0, 1.5])
        f3 = f2 + np.array([-7.0, 0.0, 1.5])
        part = Part(xf.apply(c + np.array([-2.0, 12.0, 0.0])), 42.0)

        def lq(P):
            return xf.to_local(P)

        part.add(M_BOMB, lambda P: rc.sd_sphere(lq(P), c, 19.0))
        part.add(M_STEEL, lambda P: sd_round_box(lq(P) - nozzle, (5.2, 3.2, 5.2), 1.2))
        part.add(M_STEEL, lambda P: sd_round_box(lq(P) - (nozzle + np.array([0.0, -2.2, 0.0])), (6.4, 1.2, 6.4), 0.6))
        part.add(M_ROPE, lambda P: np.minimum(np.minimum(rc.sd_tapered_capsule(lq(P), f0, f1, 1.7, 1.6),
                                                         rc.sd_tapered_capsule(lq(P), f1, f2, 1.6, 1.5)),
                                              rc.sd_tapered_capsule(lq(P), f2, f3, 1.5, 1.4)))
        part.add(M_SPARK, lambda P: rc.sd_sphere(lq(P), f3, 3.4))
        self.parts.append(part)
        self.glows.append((xf.apply(f3), 11.0, (1.0, 0.62, 0.2)))
        return xf.apply(f3)

    def _gear_bomber(self):
        body = self.body
        self.fuse_tip = self._bomb_parts(body, np.array([-28.0, 38.0, -8.0]))
        tor_c = self.torso_c
        tor_r = np.array(self.torso_r, dtype=np.float64)
        part = Part(body.apply(tor_c), float(max(tor_r)) + 8.0)

        def tq(P):
            return body.to_local(P) - tor_c

        def straps(P):
            q = tq(P)
            shell = np.abs(rc.sd_ellipsoid(q, tor_r + 1.6)) - 1.5
            belt = np.maximum(shell, np.abs(q[:, 1] + 3.0) - 2.6)
            n = rc.normalize(np.array([0.62, 1.0, 0.0]))
            sash = np.maximum(shell, np.abs(q @ n - 2.0) - 2.4)
            return np.minimum(belt, sash)

        part.add(M_LEATHER, straps)
        buckle = np.array([3.0, 4.0, tor_r[2] + 1.0])
        part.add(M_STEEL, lambda P: sd_round_box(tq(P) - buckle, (2.6, 2.6, 1.4), 0.6))
        self.parts.append(part)

    def _gear_shield(self):
        self._helmet(horns=False, crest=True)
        h = self._hand()
        tilt = self.pose.get("shield", (0.0, 0.0))
        n = rc.normalize(np.array([1.0, tilt[1], 0.72]))
        c = h + np.array([5.0, 2.0, 6.0])
        R = frame_from(n, (0.0, 1.0, 0.0))
        xf = rc.Xf(R, c)
        part = Part(c, 36.0)
        self.shield_xf = xf

        def loc(P):
            return xf.to_local(P)

        part.add(M_WOOD, lambda P: sd_cyl_x(loc(P), -2.6, 2.6, 27.0))
        part.add(M_STEEL, lambda P: sd_torus_x(loc(P), 27.0, 2.8))
        part.add(M_STEEL, lambda P: rc.sd_sphere(loc(P), np.array([1.5, 0.0, 0.0]), 6.2))
        self.parts.append(part)

    # --- distance -----------------------------------------------------------------
    def gear_dist(self, P):
        d = np.full(len(P), 1e9)
        mat = np.zeros(len(P), dtype=np.int64)
        for part in self.parts:
            db = rc.sd_sphere(P, part.center, part.radius)
            near = np.nonzero(db < 3.0)[0]
            if near.size == 0:
                d = np.minimum(d, db)
                continue
            Q = P[near]
            best = np.full(len(near), 1e9)
            best_m = np.zeros(len(near), dtype=np.int64)
            for m, fn in part.prims:
                dd = fn(Q)
                closer = dd < best
                best = np.where(closer, dd, best)
                best_m = np.where(closer, m, best_m)
            sub = d[near]
            take = best < sub
            d = np.minimum(d, db)
            d[near] = np.where(take, best, sub)
            mat[near] = np.where(take, best_m, mat[near])
        return d, mat

    def dist_unit(self, P):
        return np.minimum(super().dist_unit(P), self.gear_dist(P)[0])


class GearOnlyModel(RaiderModel):
    """Just a prop (the blaster or the bomb) for single sprites."""

    def __init__(self, what, scale=1.0):
        self.scale = scale
        self.parts = []
        self.glows = []
        self.boss = False
        if what == "blaster":
            self._blaster(np.array([0.0, 0.0, 0.0]), np.array([1.0, 0.0, 0.0]), 1.35)
        else:
            # Sitting on the ground at the origin.
            self._bomb_parts(rc.Xf(), np.array([0.0, 19.0, 0.0]))

    def dist_unit(self, P):
        return self.gear_dist(P)[0]


# =============================================================================
# Faces (v0.9 style, A1's face parts): every raider has angry brows and gritted
# teeth. brute = unibrow + gap-toothed grimace + stubble, sniper = squint + scar
# (under his goggles), maniac = mismatched wild eyes + wide teeth, stoic = flat
# heavy brows + scar over the eye. pain / ko reuse A1's shared expressions.
# =============================================================================

_face_cache = {}
PAIN_BASE = {"brute": "minion", "sniper": "minion", "maniac": "goofy", "stoic": "hero"}
C_SCAR = (150, 58, 60, 255)


def _stubble(f, seed=5):
    rng = np.random.default_rng(seed)
    for _ in range(46):
        a = rng.uniform(-2.7, -0.45)
        r = rng.uniform(0.7, 0.95)
        f.dot((math.cos(a) * r * 0.8, math.sin(a) * r * 0.9 - 0.12), 0.016, (92, 72, 70, 255), spec=40)


def _scar_cheek(f):
    scar = rc.bez((-0.86, 0.02), (-0.78, -0.12), (-0.7, -0.26), (-0.62, -0.42))
    f.stroke(scar, 0.04, 0.03, color=C_SCAR)
    for t in (8, 20, 32, 44):
        p = scar[t]
        f.stroke(np.array([p + (-0.06, -0.025), p + (0.06, 0.025)]), 0.024, 0.024)


def _scar_eye(f):
    x, y = rc.RE
    f.stroke(np.array([(x - 0.1, y + 0.56), (x + 0.0, y + 0.2), (x + 0.08, y - 0.3)]), 0.045, 0.03, color=C_SCAR)


def _unibrow(f, wag=0.0, drop=0.0):
    """One heavy brow, dipping hard over the nose."""
    pts = np.concatenate([rc.bez((-0.74, 0.74 + wag), (-0.46, 0.66 + wag * 0.6), (-0.2, 0.5 - drop), (0.0, 0.44 - drop)),
                          rc.bez((0.0, 0.44 - drop), (0.2, 0.5 - drop), (0.46, 0.7 + wag), (0.74, 0.8 + wag * 1.5))[1:]])
    f.stroke(pts, 0.13, 0.13, wmid=0.2)


def _accessories(f, style):
    if style == "brute":
        _stubble(f)
    elif style == "sniper":
        _scar_cheek(f)
    elif style == "stoic":
        _scar_eye(f)


def paint_raider_face(style, expr):
    f = rc.FaceCanvas()
    LE, RE = rc.LE, rc.RE
    if expr in ("pain", "ko"):
        rc._common(f, PAIN_BASE[style], expr)
        _accessories(f, style)
        return f.finish()
    wag = 0.08 if expr == "smug_b" else 0.0
    rage = expr == "rage"
    if style == "brute":
        rc.cheeks(f, amount=150 if not rage else 230)
        if rage:
            rc._angry_eyes(f, size=0.92, pupil=0.5)
        else:
            rc.eye(f, LE, 0.22, 0.26, look=(0.5, 0.0), pupil=0.5, upper=(0.4, 0.0, 0.0), lid_w=0.12)
            rc.eye(f, RE, 0.21, 0.26, look=(0.5, 0.0), pupil=0.5, upper=(0.0, 0.4, 0.0), lid_w=0.12)
        _unibrow(f, wag, drop=0.06 if rage else 0.0)
        if rage:
            rc.yell(f, (0.05, -0.46), 0.58, 0.42, lw=0.055, n_teeth=5)
            rc._vein(f)
        else:
            rc.gritted(f, (0.05, -0.44), 0.56, 0.24, curve=-0.04, n_teeth=5, lw=0.055, gap=2)
    elif style == "sniper":
        rc.eye(f, LE, 0.24, 0.26, look=(0.6, 0.0), pupil=0.5, upper=(0.25, -0.05, 0.0), lid_w=0.12)
        rc.eye(f, RE, 0.24, 0.3, look=(0.6, 0.0), pupil=0.5, upper=(0.0, 0.3, 0.0), lid_w=0.12)
        rc._angry_brows(f, w=0.15, drop=0.04 if rage else -0.04 - wag)
        if rage:
            rc.yell(f, (0.06, -0.46), 0.52, 0.38, lw=0.055)
        else:
            rc.smirk(f, (0.07, -0.44), 0.5, lift=0.12, open_=0.14, teeth=0.75, n_teeth=4, lw=0.055, dimple=False)
    elif style == "maniac":
        rc.cheeks(f, amount=190)
        rc.eye(f, (LE[0] - 0.02, LE[1] + 0.04), 0.3, 0.37, look=(0.1, 0.05), pupil=0.32)
        rc.eye(f, (RE[0] + 0.02, RE[1] + 0.0), 0.2, 0.22, look=(0.5, 0.45), pupil=0.34)
        rc.brow(f, (-0.14, 0.62 + wag), (-0.7, 0.9 + wag), arch=0.06, w=0.14)
        rc.brow(f, (0.12, 0.44), (0.64, 0.6 + wag), arch=-0.02, w=0.15)
        if rage:
            rc.yell(f, (0.05, -0.46), 0.62, 0.44, lw=0.055, n_teeth=6)
        else:
            rc.gritted(f, (0.05, -0.44), 0.66, 0.26, curve=0.05, n_teeth=6, lw=0.055)
        rc._sweat(f, 0.82, 0.64)
    elif style == "stoic":
        rc.eye(f, LE, 0.24, 0.24, look=(0.55, 0.0), pupil=0.55, upper=(0.15, 0.0, 0.0), lid_w=0.13)
        rc.eye(f, RE, 0.23, 0.24, look=(0.55, 0.0), pupil=0.55, upper=(0.0, 0.15, 0.0), lid_w=0.13)
        if rage:
            rc._angry_brows(f, w=0.18, drop=0.06)
            rc.gritted(f, (0.05, -0.44), 0.56, 0.28, curve=-0.05, n_teeth=5, lw=0.055)
            rc._vein(f)
        else:
            rc.brow(f, (-0.12, 0.42), (-0.7, 0.5), arch=0.0, w=0.18)
            rc.brow(f, (0.12, 0.44 + wag * 0.4), (0.72, 0.52 + wag), arch=0.0, w=0.18)
            rc.gritted(f, (0.05, -0.44), 0.46, 0.18, curve=0.0, n_teeth=4, lw=0.055)
    _accessories(f, style)
    return f.finish()


def face_texture(style, expr):
    key = (style, expr)
    if key not in _face_cache:
        _face_cache[key] = paint_raider_face(style, expr)
    return _face_cache[key]


# =============================================================================
# Rendering (A1's render_frame + a gear material)
# =============================================================================

def _gear_shading(model, Pu, N, gmat, n_a, n_b):
    """Albedo, specular, shininess, emissive, bumped normals for gear points."""
    n = len(Pu)
    albedo = np.zeros((n, 3))
    spec = np.zeros(n)
    shin = np.zeros(n)
    emis = np.zeros((n, 3))
    for m, col in GEAR_ALBEDO.items():
        sel = gmat == m
        if not np.any(sel):
            continue
        lin = rc.srgb_to_lin(col)
        a = np.tile(lin, (int(sel.sum()), 1))
        q = Pu[sel]
        if m == M_WOOD:
            grain = n_a(q * np.array([0.25, 0.25, 0.25]), 1.0)
            rings = 0.5 + 0.5 * np.sin(q @ np.array([0.9, 0.35, 0.6]) * 1.3 + 6.0 * grain)
            a *= (0.72 + 0.4 * rings)[:, None]
        elif m in (M_STEEL, M_GUNMETAL, M_BOMB):
            scratch = n_b(q, 0.45)
            a *= (0.85 + 0.3 * scratch)[:, None]
        elif m == M_LEATHER:
            a *= (0.85 + 0.3 * n_a(q, 0.6))[:, None]
        elif m == M_PAINT:
            a *= (0.9 + 0.2 * n_b(q, 0.3))[:, None]
        albedo[sel] = a
        spec[sel], shin[sel] = GEAR_SPEC[m]
        if m in GEAR_EMISSIVE:
            emis[sel] = np.array(GEAR_EMISSIVE[m])[None, :]
    # Painted blue disc on the shield front.
    if hasattr(model, "shield_xf"):
        sel = gmat == M_WOOD
        if np.any(sel):
            q = model.shield_xf.to_local(Pu[sel])
            r = np.sqrt(q[:, 1] ** 2 + q[:, 2] ** 2)
            front = q[:, 0] > 1.5
            paint = front & (r < 17.0)
            stripe = front & (np.abs(q[:, 2]) < 2.4) & (r < 25.5)
            planks = 0.88 + 0.12 * np.cos(q[:, 2] * 0.75)
            a = albedo[sel] * planks[:, None]
            a = np.where(paint[:, None], rc.srgb_to_lin(GEAR_ALBEDO[M_PAINT])[None, :] * 1.05, a)
            a = np.where((front & (np.abs(r - 17.0) < 1.3))[:, None], rc.srgb_to_lin((236, 230, 214))[None, :], a)
            a = np.where(stripe[:, None] & ~paint[:, None], rc.srgb_to_lin((236, 230, 214))[None, :], a)
            albedo[sel] = a
            s2 = spec[sel]
            spec[sel] = np.where(paint, 0.35, s2)
    return albedo, spec, shin, emis


def render_frame(char, frame, layout=None, prop=None):
    """One frame (or a single prop if prop = 'blaster' / 'bomb')."""
    if layout is None:
        layout = (1.0, rc.FRAME_W, rc.FRAME_H, rc.ANCHOR_X, rc.ANCHOR_Y, rc.SUPERSAMPLE)
    s, fw, fh, ax, ay, ss = layout
    if prop:
        model = GearOnlyModel(prop)
        model.scale = s
        spec = dict(seed=91)
        pose = None
    else:
        spec = RAIDERS[char]
        pose = raider_pose(spec["gear"], frame)
        model = RaiderModel(spec, pose, s)
    W, H = fw * ss, fh * ss
    xs = (np.arange(W) + 0.5) / ss - ax
    ys = ay - (np.arange(H) + 0.5) / ss
    X, Y = np.meshgrid(xs, ys)
    fwd, right, up = rc.camera_basis()
    ro = (X.reshape(-1, 1) * right + Y.reshape(-1, 1) * up) - fwd * 300.0 * s
    rd = fwd
    lo = np.array([-100.0, -8.0, -90.0]) * s
    hi = np.array([100.0, 155.0, 90.0]) * s
    inv = 1.0 / np.where(np.abs(rd) < 1e-9, 1e-9, rd)
    ta = (lo - ro) * inv
    tb = (hi - ro) * inv
    t0 = np.maximum(np.max(np.minimum(ta, tb), axis=1), 0.0)
    t1 = np.min(np.maximum(ta, tb), axis=1)
    hit, t = rc.march(model, ro, rd, t0, t1, eps=0.02 * s)
    idx = np.nonzero(hit)[0]
    P = ro[idx] + rd * t[idx, None]
    N = rc.calc_normals(model, P, 0.1 * s)
    Pu = P / s
    n_a, n_b = rc.noise_for(spec["seed"])
    gd, gmat = model.gear_dist(Pu)
    n = len(idx)
    albedo = np.zeros((n, 3))
    specular = np.zeros(n)
    shininess = np.full(n, 30.0)
    scatter = np.zeros(n)
    emissive = np.zeros((n, 3))
    face_pop = np.zeros(n)
    if prop:
        mat = np.full(n, 3)
    else:
        parts = model.parts_unit(Pu)
        dmat = np.stack([parts["cap"], parts["stem"], parts["limb"], gd], axis=1)
        mat = np.argmin(dmat, axis=1)          # 0 cap, 1 stem, 2 limbs, 3 gear

        # --- cap (as A1) ---
        cm = mat == 0
        cq = parts["cap_q"][cm]
        under = (parts["cap_inner"][cm] < 1.2) | (cq[:, 1] < -1.5)
        m_spot = model._spot_mask(cq)
        cap_lin = rc.srgb_to_lin(spec["cap"])
        spot_lin = rc.srgb_to_lin(spec["spots"])
        height = np.clip(cq[:, 1] / model.cap_outer_r[1], 0.0, 1.0)
        blot = n_a.fbm(cq, 0.09, 3)
        pores = n_b(cq, 0.85)
        tone = (0.72 + 0.42 * height) * (1.0 + 0.5 * blot)
        cap_col = cap_lin[None, :] * tone[:, None]
        cap_col *= (1.0 - 0.22 * np.clip((pores - 0.66) * 7.0, 0.0, 1.0))[:, None]
        spot_col = spot_lin[None, :] * (0.93 + 0.5 * blot[:, None]) * (1.0 - 0.1 * np.clip((pores - 0.66) * 5, 0, 1))[:, None]
        ring = np.clip(1.0 - np.abs(m_spot - 0.5) * 2.2, 0.0, 1.0)
        col = cap_col * (1 - m_spot[:, None]) + spot_col * m_spot[:, None]
        col *= (1.0 - 0.18 * ring)[:, None]
        gill_a = np.arctan2(cq[:, 0], cq[:, 2])
        gills = 0.5 + 0.5 * np.cos(gill_a * 64.0 + 2.0 * n_a(cq, 0.2))
        gill_col = rc.srgb_to_lin((222, 196, 156))[None, :] * (0.72 + 0.28 * gills[:, None])
        rimmy = np.clip((np.sqrt(cq[:, 0] ** 2 + cq[:, 2] ** 2) - 0.86 * model.cap_inner_r[0]) / 5.0, 0.0, 1.0)
        gill_col = gill_col * (1 - rimmy[:, None]) + cap_lin[None, :] * 0.8 * rimmy[:, None]
        col = np.where(under[:, None], gill_col, col)
        albedo[cm] = col
        specular[cm] = np.where(under, 0.05, 0.35 * (1 - m_spot) + 0.18 * m_spot)
        shininess[cm] = np.where(under, 8.0, 46.0)
        scatter[cm] = np.where(under, 0.15, 1.0 - 0.6 * m_spot)
        _, g = rc.noise_grad(lambda q: n_b(q, 0.85), cq)
        gw = g @ model.cap.R.T
        N[cm] = rc.bump(N[cm], gw, 0.45 * (1.0 - under) * (1.0 - 0.6 * m_spot))

        # --- stem + face (as A1) ---
        sm = mat == 1
        bq = parts["body_q"][sm]
        hq = parts["head_q"][sm]
        stem_lin = rc.srgb_to_lin(spec["stem"])
        fib = n_a(bq * np.array([0.55, 0.045, 0.55]), 1.0)
        fib2 = n_b(bq * np.array([1.3, 0.11, 1.3]), 1.0)
        blotch = n_b.fbm(bq, 0.07, 2)
        yb = np.clip(bq[:, 1] / 100.0, 0.0, 1.0)
        shade = (0.94 + 0.1 * yb) * (1.0 + 0.09 * (fib - 0.5) + 0.05 * (fib2 - 0.5) + 0.1 * blotch)
        col = stem_lin[None, :] * shade[:, None]
        col *= (np.array([1.03, 0.99, 0.93]) * yb[:, None] + np.array([1.0, 0.98, 0.9]) * (1 - yb[:, None]))
        u = np.arctan2(hq[:, 0] / model.head_r[0], hq[:, 2] / model.head_r[2]) / rc.FACE_SPAN
        v = hq[:, 1] / (model.head_r[1] * rc.FACE_V_SCALE)
        ftex, fspec, fglow = face_texture(spec["face"], pose["expr"])
        fs = rc.sample_tex(ftex, u, v)
        fsp = rc.sample_tex(fspec[..., None], u, v)[:, 0]
        fgl = rc.sample_tex(fglow[..., None], u, v)[:, 0] * (hq[:, 2] > -2.0)
        a = fs[:, 3] * (hq[:, 2] > -2.0)
        face_lin = rc.srgb_to_lin(fs[:, :3] * 255.0)
        col = col * (1 - a[:, None]) + face_lin * a[:, None]
        spec_s = 0.1 * (1 - a) + fsp * 0.9 * a
        albedo[sm] = col
        emissive[sm] = np.array([1.0, 0.16, 0.06])[None, :] * (0.9 * fgl)[:, None]
        scatter[sm] = 0.35 * (1 - a)
        face_pop[sm] = a
        specular[sm] = spec_s
        shininess[sm] = 22.0 + 40.0 * a
        _, g = rc.noise_grad(lambda q: n_a(q * np.array([0.55, 0.045, 0.55]), 1.0), bq)
        gw = g @ model.body.R.T
        N[sm] = rc.bump(N[sm], gw, 0.75 * (1 - a))

        # --- limbs ---
        lm = mat == 2
        limb_lin = rc.srgb_to_lin(spec["limbs"])
        lq = Pu[lm]
        albedo[lm] = limb_lin[None, :] * (1.0 + 0.25 * n_a.fbm(lq, 0.3, 2))[:, None]
        specular[lm] = 0.55
        shininess[lm] = 38.0

    # --- gear ---
    gm = mat == 3
    if np.any(gm):
        ga, gs, gsh, ge = _gear_shading(model, Pu[gm], N[gm], gmat[gm], n_a, n_b)
        albedo[gm] = ga
        specular[gm] = gs
        shininess[gm] = gsh
        emissive[gm] = ge
        _, g = rc.noise_grad(lambda q: n_b(q, 0.6), Pu[gm])
        rough = np.isin(gmat[gm], [M_WOOD, M_LEATHER, M_ROPE, M_STEEL]).astype(np.float64)
        N[gm] = rc.bump(N[gm], g, 0.18 * rough)

    # --- lighting (A1's rig) ---
    L = rc.view_to_world(rc.KEY_DIR_VIEW)
    Rim = rc.view_to_world(rc.RIM_DIR_VIEW)
    V = -fwd
    world_up = np.array([0.0, 1.0, 0.0])
    sh = rc.soft_shadow(model, P + N * 0.3 * s, L, s)
    ao = rc.ambient_occlusion(model, P, N, s)
    ndl = np.clip(N @ L, 0.0, 1.0)
    key_vis = 0.32 + 0.68 * sh
    key = rc.KEY_COL[None, :] * (ndl * key_vis)[:, None]
    sky = rc.SKY_COL[None, :] * (rc.SKY_AMOUNT * (0.55 + 0.45 * (N @ world_up)) * ao)[:, None]
    bounce = rc.GROUND_COL[None, :] * (0.14 * np.clip(-(N @ world_up), 0.0, 1.0) * ao)[:, None]
    ndv = np.clip(N @ V, 0.0, 1.0)
    rim = rc.RIM_COL[None, :] * (0.55 * (1 - ndv) ** 3 * np.clip(N @ Rim + 0.2, 0.0, 1.0) * np.sqrt(ao))[:, None]
    Hh = rc.normalize(L + V)
    spec_term = rc.KEY_COL[None, :] * (specular * np.power(np.clip(N @ Hh, 0.0, 1.0), shininess) * sh *
                                       (shininess + 8) / 40.0)[:, None]
    # Fake environment reflection on glass and metal (sky up top, dark ground below).
    refl = np.clip(N @ world_up * 0.5 + 0.5, 0.0, 1.0)
    metal = np.zeros(n)
    if np.any(gm):
        metal[gm] = np.isin(gmat[gm], [M_STEEL, M_GUNMETAL, M_GLASS]).astype(np.float64) + 0.35 * (gmat[gm] == M_BOMB)
    env = (rc.SKY_COL[None, :] * refl[:, None] * 0.55 + 0.05) * (metal * (0.25 + 0.75 * (1 - ndv) ** 2))[:, None]
    wrap = np.clip((N @ L + 0.55) / 1.55, 0.0, 1.0) - ndl
    if prop:
        sss = np.zeros((n, 3))
    else:
        cap_lin = rc.srgb_to_lin(spec["cap"])
        glow = np.where((mat == 0)[:, None], (cap_lin + np.array([0.25, 0.05, 0.02]))[None, :],
                        np.array([[1.0, 0.62, 0.38]]))
        sss = glow * (scatter * (0.55 * wrap * key_vis + 0.25 * (1 - ndv) ** 2 * ao))[:, None]
    light = key + sky + bounce
    light = light * (1 - 0.35 * face_pop[:, None]) + 0.35 * face_pop[:, None] * 0.95
    color = albedo * light + spec_term + rim * (0.35 + albedo) + sss * albedo * 1.4 + env + emissive
    color *= (0.62 + 0.38 * ao)[:, None]
    color = color * 1.08
    color = color / (1.0 + 0.18 * color)
    rgb_hit = rc.lin_to_srgb(color)

    img = np.zeros((H * W, 3))
    img[idx] = rgb_hit
    mask = hit.reshape(H, W)
    img = img.reshape(H, W, 3)
    depth = np.where(hit, t, np.inf).reshape(H, W)
    ink = np.array(rc.INK) / 255.0
    r = max(1, int(round(rc.INNER_LINE_PX * ss)))
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
    disk = (xx * xx + yy * yy) <= r * r + 0.5
    dmin = ndi.minimum_filter(depth, footprint=disk, mode="constant", cval=np.inf)
    with np.errstate(invalid="ignore"):
        inner = mask & ((depth - dmin) > 5.0 * s)
    img = np.where(inner[..., None], ink * 0.92 + img * 0.08, img)
    dist_out = ndi.distance_transform_edt(~mask)
    out_a = np.clip(rc.OUTLINE_PX * ss - dist_out + 0.5, 0.0, 1.0)
    alpha = np.where(mask, 1.0, out_a)
    img = np.where(mask[..., None], img, ink)
    # Soft additive halos around glowing bits (blaster core, fuse spark).
    if model.glows:
        Xs = (np.arange(W) + 0.5) / ss - ax
        Ys = ay - (np.arange(H) + 0.5) / ss
        GX, GY = np.meshgrid(Xs, Ys)
        for gp, gr, gc in model.glows:
            sp = gp * s if not prop else gp * s
            # Project the 3D point to the screen plane.
            sx = float(sp @ right)
            sy = float(sp @ up)
            d2 = ((GX - sx) ** 2 + (GY - sy) ** 2) / (gr * s) ** 2
            halo = np.exp(-d2 * 1.6) * 0.55
            img = np.clip(img + halo[..., None] * np.array(gc)[None, None, :], 0.0, 1.0)
            alpha = np.maximum(alpha, np.clip(halo * 0.9, 0.0, 1.0))
            img = np.where((~mask & (out_a < 0.5))[..., None], np.array(gc)[None, None, :] * 0.9 + 0.1, img)
    pre = img * alpha[..., None]
    pre = pre.reshape(fh, ss, fw, ss, 3).mean(axis=(1, 3))
    a = alpha.reshape(fh, ss, fw, ss).mean(axis=(1, 3))
    rgb = np.where(a[..., None] > 1e-6, pre / np.maximum(a[..., None], 1e-6), 0.0)
    out = np.concatenate([rgb, a[..., None]], axis=2)
    return (np.clip(out, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


# =============================================================================
# Sheets
# =============================================================================

# Single props: (name, kind, layout = (scale, w, h, anchor_x, anchor_y, supersample)).
PROPS = [
    ("raider_blaster", "blaster", (1.0, 96, 48, 22, 30, 3)),
    ("raider_bomb", "bomb", (1.0, 64, 64, 32, 61, 3)),
]


def _job(args):
    char, frame, layout, prop = args
    return char, frame, render_frame(char, frame, layout, prop)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--only", nargs="*", help="sheet / prop names (default: all)")
    ap.add_argument("--frames", nargs="*", help="only these frames (preview only, no sheets written)")
    ap.add_argument("--preview", help="folder for enlarged preview PNGs")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 1)
    args = ap.parse_args()
    names = args.only or (list(RAIDERS) + [p[0] for p in PROPS])
    jobs = [(c, f, None, None) for c in names if c in RAIDERS for f in FRAMES
            if not args.frames or f in args.frames]
    if not args.frames:
        jobs += [(name, "prop", layout, kind) for name, kind, layout in PROPS if name in names]
    if args.jobs > 1:
        with Pool(args.jobs) as pool:
            results = pool.map(_job, jobs, chunksize=1)
    else:
        results = [_job(j) for j in jobs]
    os.makedirs(OUT_DIR, exist_ok=True)
    by_char = {}
    for char, frame, img in results:
        if frame == "prop":
            path = os.path.join(OUT_DIR, char + ".png")
            Image.fromarray(img, "RGBA").save(path, optimize=True)
            print("wrote", os.path.relpath(path, ROOT), img.shape[1], "x", img.shape[0])
            if args.preview:
                os.makedirs(args.preview, exist_ok=True)
                bg = Image.new("RGBA", (img.shape[1], img.shape[0]), (112, 170, 84, 255))
                bg.alpha_composite(Image.fromarray(img, "RGBA"))
                bg.resize((bg.width * 4, bg.height * 4), Image.NEAREST).save(os.path.join(args.preview, char + "_preview.png"))
            continue
        by_char.setdefault(char, {})[frame] = img
    for char, frames in by_char.items():
        order = [f for f in FRAMES if f in frames]
        strip = np.concatenate([frames[f] for f in order], axis=1)
        if not args.frames:
            path = os.path.join(OUT_DIR, char + ".png")
            Image.fromarray(strip, "RGBA").save(path, optimize=True)
            print("wrote", os.path.relpath(path, ROOT), strip.shape[1], "x", strip.shape[0])
        if args.preview:
            os.makedirs(args.preview, exist_ok=True)
            bg = Image.new("RGBA", (strip.shape[1], strip.shape[0]), (112, 170, 84, 255))
            bg.alpha_composite(Image.fromarray(strip, "RGBA"))
            bg = bg.resize((bg.width * 2, bg.height * 2), Image.LANCZOS)
            bg.save(os.path.join(args.preview, char + "_preview.png"))


if __name__ == "__main__":
    sys.exit(main())
