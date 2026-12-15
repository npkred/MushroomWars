#!/usr/bin/env python3
"""v0.10 (RAID) pre-rendered art: the blue camp as a target, and field thieves.

Uses tools/render_buildings.py and tools/render_village.py as libraries (same SDF ray
marcher, materials, light, outline and output conventions; see their docstrings).

Outputs (2x art, shown at scale 0.5):
  assets/sprites/village/hd/
    hut_blue_lv2.png .. hut_blue_lv5.png (+ _glow, _shadow)   his huts per blue village level
        Lv 2 palisade + war pennant, Lv 3 annex + iron bands + cap spikes,
        Lv 4 horns + second annex + sandbags, Lv 5 lookout mast + braziers + big banner
    hut_blue_ruin.png                                          a wrecked hut
    blue_sentry.png (+ _glow, _shadow), blue_sentry_ruin.png   the Spore Sentry (shoots at you)
    blue_tower_ruin.png                                        the wrecked watchtower
  assets/sprites/raid/hd/
    thief_sack.png, thief_sack_full.png   what a field thief carries (bottom-centre)
    flower_bundle.png                     the pickup a knocked-out thief drops (bottom-centre)

BlueBuilding (scenes/village/blue_camp/blue_building.gd) picks hut_blue_lv<N> by the blue
village level (falling back to lower levels) and <name>_ruin when wrecked.

Deterministic. Run from the repo root:
    python3 tools/render_v10_raid.py             # everything (~2 min on 4 cores)
    python3 tools/render_v10_raid.py hut:4 sack  # only jobs whose name contains these
    python3 tools/render_v10_raid.py --preview   # + contact sheet (PREVIEW_OUT=<png>)
RENDER_WORKERS=<n> processes (default 4).
"""
from __future__ import annotations

import math
import os
import sys
import time

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_buildings as rb  # noqa: E402
import render_village as rv  # noqa: E402
from render_buildings import (  # noqa: E402
    Prim, U, Sub, Mat, Cam, CapMat, BoardMat, StoneMat, MetalMat, GlassMat, NoiseMat, EmissiveMat, MushStemMat,
    LeafMat, sd_sphere, sd_ellipsoid, sd_box, sd_cyl, sd_capsule, sd_capsule_taper, sd_torus, sd_cone,
    rot_x, rot_y, rot_z, on_wall, cap_sdf, stem_profile_sdf, new_scene, render, write_building,
    HOUSE_TILT, HUT_STYLES,
)

ROOT = rb.ROOT
OUT_VILLAGE = rb.OUT_VILLAGE
OUT_RAID = os.path.join(ROOT, "assets/sprites/raid/hd")

BLUE_CAP = rv.BLUE_CAP
BLUE_WALL = dict(color="#dccfba", dark="#a99a86")
DARK_IRON = dict(color="#34323a", rust="#3a2c24", rust_amt=0.25, spec=0.9, shin=50.0)
BONE = dict(color="#e8e0cc", spec=0.4, shin=30)
PURPLE = "#a77bff"

# The v0.6 hut (render_buildings.build_hut): stem r 60 / h 118, cap centre y 134, rx 132, ry_up 84, rz 112.
STEM_R = 60.0
CAP_Y = 134.0
CAP_RX, CAP_UP, CAP_RZ = 132.0, 84.0, 112.0


# =============================================================================
# Hut add-ons
# =============================================================================

def _stakes(thetas, radius, length, seed, lean=0.35, r=4.5):
    """Sharpened palisade stakes leaning out of the ground around a round wall."""
    mat = BoardMat(colors=("#8a6a4a", "#77593c", "#9a7a56"), width=6.0, axis=1, seed=seed)
    parts = []
    for i, th in enumerate(thetas):
        pos, M = on_wall(th, radius, length * 0.5 - 2.0)
        ln = length + (i % 3) * 5.0
        parts.append(Prim(lambda x, y, z, ln=ln: sd_cone(x, y, z, ln / 2, r, 0.6), mat, pos=pos, M=M @ rot_x(lean)))
    return parts


def _cap_spikes(n, seed, a0=-1.45, a1=1.45, size=17.0):
    """Bone spikes along the cap's rim (front half), pointing out and a little up."""
    bone = Mat(**BONE)
    parts = []
    for i in range(n):
        a = a0 + (a1 - a0) * i / (n - 1)
        px, pz = math.sin(a) * (CAP_RX + 4.0), math.cos(a) * (CAP_RZ + 4.0)
        M = rot_y(a) @ rot_x(1.25)
        parts.append(Prim(lambda x, y, z, s=size + (i % 2) * 5.0: sd_cone(x, y, z, s, 7.0, 0.5), bone,
                          pos=(px, CAP_Y - 2.0, pz), M=M))
    return parts


def _horn(side, base_y, length, seed):
    """A big curved horn growing out of the cap (side = -1 left, +1 right)."""
    bone = NoiseMat("#e8e0cc", "#c9bda0", freq=0.12, bump=0.6, bump_freq=0.4, spec=0.4, shin=30, seed=seed)
    a = (side * 78.0, base_y, 8.0)
    b = (side * (112.0 + length * 0.35), base_y + length * 0.45, 10.0)
    c = (side * (104.0 + length * 0.3), base_y + length, 12.0)
    return [Prim(lambda x, y, z: np.minimum(sd_capsule_taper(x, y, z, a, b, 13.0, 8.5), sd_capsule_taper(x, y, z, b, c, 8.5, 1.6)), bone),
            Prim(lambda x, y, z: sd_torus(x, y, z, 13.5, 2.6), MetalMat(**DARK_IRON, seed=seed + 1),
                 pos=(side * 84.0, base_y + 4.0, 8.0), M=rot_z(-side * 1.0))]


def _iron_bands(seed, ys=(34.0, 92.0)):
    iron = MetalMat(**DARK_IRON, seed=seed)
    return [Prim(lambda x, y, z, y0=y0: sd_torus(x, y - y0, z, STEM_R + 3.0, 2.6), iron) for y0 in ys]


def _brazier(x0, z0, seed, h=44.0):
    """An iron fire bowl on three legs with a purple spore flame (glows at night)."""
    iron = MetalMat(**DARK_IRON, seed=seed)
    legs = [(math.sin(a) * 10.0, math.cos(a) * 10.0) for a in (0.4, 2.5, 4.6)]
    parts = [Prim(lambda x, y, z: np.min(np.stack([sd_capsule(x, y, z, (a * 1.3, 0, b * 1.3), (a * 0.3, h, b * 0.3), 1.8) for a, b in legs]), axis=0),
                  iron, pos=(x0, 0, z0)),
             Prim(lambda x, y, z: np.maximum(sd_ellipsoid(x, y - h - 2, z, 14.0, 9.0, 14.0), y - h - 3.0), iron, pos=(x0, 0, z0)),
             Prim(lambda x, y, z: sd_cone(x, y - h - 15, z, 14.0, 10.0, 0.5), EmissiveMat(color="#b98aff", glow=PURPLE, amt=1.6), pos=(x0, 0, z0)),
             Prim(lambda x, y, z: sd_cone(x - 4, y - h - 9, z + 3, 8.0, 7.0, 0.5), EmissiveMat(color="#e0c8ff", glow="#7a4aff", amt=1.4), pos=(x0, 0, z0))]
    return parts


def _lookout(seed, top=292.0):
    """A crow's nest on a mast behind the hut, with a little blue cap and a war flag."""
    wood = BoardMat(colors=("#5a4636", "#4c3a2c", "#66503c"), width=6.0, axis=1, seed=seed)
    plank = BoardMat(colors=("#6a5040", "#5c4434"), width=10.0, axis=0, seed=seed + 1)
    x0, z0 = 30.0, -70.0
    parts = [Prim(lambda x, y, z: sd_capsule(x, y, z, (0, 0, 0), (0, top, 0), 5.0), wood, pos=(x0, 0, z0)),
             Prim(lambda x, y, z: sd_cyl(x, y - top, z, 26.0, 3.0, 1.0), plank, pos=(x0, 0, z0)),
             Prim(lambda x, y, z: np.maximum(sd_cyl(x, y - top - 9.0, z, 26.0, 9.0, 1.0), -sd_cyl(x, y - top - 12.0, z, 22.0, 10.0)), plank, pos=(x0, 0, z0)),
             Prim(lambda x, y, z: sd_capsule(x, y, z, (0, top, 0), (0, top + 34.0, 0), 2.4), wood, pos=(x0, 0, z0)),
             Prim(cap_sdf(38.0, 26.0, 10.0, 6.0, rz=34.0, droop=3.0),
                  CapMat(*BLUE_CAP, seed=seed + 2, spot_freq=0.06, spot_size=0.34, spot_keep=0.3, height_span=30.0),
                  pos=(x0, top + 40.0, z0)),
             Prim(lambda x, y, z: sd_box(x, y - top - 10.0, z - 25.5, 7.0, 3.0, 1.0), GlassMat(glow=PURPLE, seed=seed + 3), pos=(x0, 0, z0))]
    parts += rv._flag((x0, top + 60.0, z0), 30.0, "#2a5be0", "#16121a", width=40.0, height=24.0, seed=seed + 4)
    return parts


def _blue_annex(x0, z0, scale, seed):
    """A side room with a blue cap and a purple window."""
    cap_mat = CapMat(*BLUE_CAP, seed=seed, spot_freq=0.04, spot_size=0.33, spot_keep=0.35, height_span=60.0)
    wall = MushStemMat(seed=seed + 1, **BLUE_WALL)
    r_bot, h = 34.0 * scale, 70.0 * scale
    parts = [Prim(stem_profile_sdf(r_bot, r_bot * 0.9, h, bulge=3.0), wall, pos=(x0, 0, z0)),
             Prim(cap_sdf(72.0 * scale, 46.0 * scale, 24.0 * scale, 11.0 * scale, rz=62.0 * scale), cap_mat, pos=(x0, h + 12 * scale, z0))]
    trim = BoardMat(colors=("#4c3a2c", "#3f3024"), width=8.0, axis=0, seed=seed + 2)
    th = 0.35 if x0 > 0 else -0.35
    wpos, M = on_wall(th, r_bot - 1.0, h * 0.55)
    wpos = (wpos[0] + x0, wpos[1], wpos[2] + z0)
    parts.append(Prim(lambda x, y, z: rb.sd_torus_front(x, y, z, 9.0 * scale, 2.8), trim, pos=wpos, M=M))
    gpos = (wpos[0] - math.sin(th) * 2.0, wpos[1], wpos[2] - math.cos(th) * 2.0)
    parts.append(Prim(lambda x, y, z: sd_cyl(x, z, y, 9.0 * scale, 1.8), GlassMat(glow=PURPLE, seed=seed + 3), pos=gpos, M=M))
    return parts


def build_blue_hut(level):
    """The v0.6 blue hut + what his village level adds (cumulative: bigger and meaner)."""
    base = rb.build_hut("hut_blue")          # new_scene() inside: PRIMS restart
    seed = HUT_STYLES["hut_blue"]["seed"] + 60 * level
    parts = [base]
    # Lv 2: a palisade of stakes round the front, a skull war pennant on the cap.
    parts += _stakes((-1.7, -1.3, -0.95, -0.66, 0.66, 0.95, 1.3, 1.7), STEM_R + 24.0, 54.0, seed + 1, lean=0.42, r=6.0)
    parts += rv._flag((0.0, CAP_Y + CAP_UP - 6.0, -6.0), 54.0, "#2a5be0", "#16121a", width=40.0, height=26.0, seed=seed + 2)
    if level >= 3:
        # Lv 3: a side room, iron bands round the stem, bone spikes on the cap rim.
        parts += _blue_annex(106.0, -46.0, 0.98, seed + 3)
        parts += _iron_bands(seed + 4)
        parts += _cap_spikes(9, seed + 5)
    if level >= 4:
        # Lv 4: horns, a second room, sandbags by the door.
        parts += _horn(-1.0, CAP_Y + 34.0, 96.0, seed + 6)
        parts += _horn(1.0, CAP_Y + 34.0, 96.0, seed + 7)
        parts += _blue_annex(-110.0, -52.0, 0.92, seed + 8)
        parts.append(rv._sandbags(0.0, 0.0, 5, 96.0, 0.55, 1.3, seed + 9))
        parts.append(rv._sandbags(0.0, 0.0, 5, 96.0, -1.3, -0.55, seed + 10))
    if level >= 5:
        # Lv 5: a lookout mast behind, purple braziers at the door, a second ring of stakes.
        parts += _lookout(seed + 11)
        parts += _brazier(-58.0, 86.0, seed + 12)
        parts += _brazier(58.0, 86.0, seed + 13)
        parts += _stakes((-2.05, -1.85, 1.85, 2.05), STEM_R + 26.0, 52.0, seed + 14, lean=0.3, r=5.5)
        parts.append(Prim(lambda x, y, z: sd_torus(x, (y - CAP_Y + 14.0), z * (CAP_RX / CAP_RZ), CAP_RX - 4.0, 3.4),
                          MetalMat(**DARK_IRON, seed=seed + 15)))
    return U(*parts)


HUT_CANVAS = {
    2: dict(W=360, H=400, bounds=(-180, 180, -5, 330, -150, 150)),
    3: dict(W=420, H=400, bounds=(-210, 210, -5, 330, -160, 160)),
    4: dict(W=480, H=440, bounds=(-240, 240, -5, 370, -170, 170)),
    5: dict(W=480, H=560, bounds=(-240, 240, -5, 480, -170, 170)),
}


def render_blue_hut(level):
    return rv._render_building(build_blue_hut(level), pad=(380, 230), **HUT_CANVAS[level])


def render_blue_hut_ruin():
    seed = HUT_STYLES["hut_blue"]["seed"] + 500
    # (_ruin() starts a new scene: prims of our own have to be made after it.)
    scene = rv._ruin(BLUE_CAP, seed, wall=MushStemMat(seed=seed + 1, **BLUE_WALL))
    extra = _stakes((-1.3, 0.95), STEM_R + 14.0, 30.0, seed + 30)
    return rv._render_building(U(scene, *extra), W=360, H=240, bounds=(-180, 180, -5, 160, -160, 160))


# =============================================================================
# Spore Sentry (a blue defense that shoots at you) + ruins
# =============================================================================

def build_blue_sentry():
    new_scene()
    seed = 4600
    stone = StoneMat(colors=("#7c7c88", "#6b6b78", "#8a8996", "#5f5e6b"), freq=0.16, seed=seed, moss=0.15)
    wall = MushStemMat(seed=seed + 1, **BLUE_WALL)
    iron = MetalMat(**DARK_IRON, seed=seed + 2)
    cap_mat = CapMat(*BLUE_CAP, seed=seed + 3, spot_freq=0.05, spot_size=0.34, spot_keep=0.3, height_span=50.0)
    parts = [Prim(lambda x, y, z: sd_cyl(x, y - 9, z, 46.0, 9.0, 3.0), stone),
             Prim(stem_profile_sdf(36.0, 31.0, 86.0, bulge=4.0), wall, pos=(0, 14, 0)),
             Prim(lambda x, y, z: np.minimum(sd_torus(x, y - 34, z, 38.5, 2.8), sd_torus(x, y - 78, z, 35.5, 2.6)), iron),
             Prim(cap_sdf(74.0, 46.0, 20.0, 10.0, rz=64.0, droop=5.0), cap_mat, pos=(0, 108, 0))]
    # A glowing red eye slit under the cap brim (the "it sees you" tell at night).
    eye_pos, eye_M = on_wall(0.38, 37.5, 60.0)
    parts.append(Prim(lambda x, y, z: sd_ellipsoid(x, y, z, 11.0, 6.5, 3.0), EmissiveMat(color="#ff5a44", glow="#ff3a2a", amt=1.5),
                      pos=eye_pos, M=eye_M))
    parts.append(Prim(lambda x, y, z: sd_sphere(x, y, z - 2.0, 3.4), Mat(color="#1a0808", spec=0.6, shin=40), pos=eye_pos, M=eye_M))
    parts.append(Prim(lambda x, y, z: np.maximum(sd_ellipsoid(x, y, z, 14.5, 10.0, 3.6), -sd_ellipsoid(x, y, z, 11.0, 6.5, 8.0)), iron, pos=eye_pos, M=eye_M))
    # The spore cannon: a fat barrel out of the front-left, with a flared muzzle.
    a = (-10.0, 52.0, 30.0)
    b = (-44.0, 48.0, 74.0)
    parts.append(Prim(lambda x, y, z: sd_capsule_taper(x, y, z, a, b, 10.0, 8.0), iron))
    mM = rot_y(math.atan2(b[0] - a[0], b[2] - a[2]))
    parts.append(Prim(lambda x, y, z: sd_torus(x, z, y, 10.5, 3.2), MetalMat(color="#8a8e94", spec=1.0, shin=60, seed=seed + 5), pos=b, M=mM @ rot_x(0.0)))
    parts.append(Prim(lambda x, y, z: sd_sphere(x, y, z, 6.0), EmissiveMat(color="#bfe0ff", glow="#4a8aff", amt=1.2),
                      pos=(b[0] - 1.0, b[1], b[2] + 2.0)))
    parts += _stakes((-1.5, -1.0, 1.0, 1.5, 2.3, -2.3), 52.0, 30.0, seed + 6, lean=0.5, r=4.0)
    parts.append(Prim(lambda x, y, z: sd_sphere(x, y, z, 7.0), Mat(**BONE), pos=(52.0, 22.0, 34.0)))
    return U(*parts)


def render_blue_sentry():
    return rv._render_building(build_blue_sentry(), W=260, H=260, base_off=14, bounds=(-130, 130, -5, 200, -100, 110), pad=(240, 150))


def render_blue_sentry_ruin():
    seed = 4700
    scene = rv._ruin(BLUE_CAP, seed, r_bot=36.0, cap_rx=74.0, wall=MushStemMat(seed=seed + 1, **BLUE_WALL))
    iron = MetalMat(**DARK_IRON, seed=seed + 2)
    extra = [Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (30, 8, 40), (70, 6, 66), 10.0, 8.0), iron),
             Prim(lambda x, y, z: sd_torus(x, y - 6, z, 38.0, 2.6), iron, pos=(-6, 0, 4))]
    return rv._render_building(U(scene, *extra), W=260, H=180, base_off=14, bounds=(-130, 130, -5, 120, -110, 110), pad=(240, 150))


def render_blue_tower_ruin():
    """The watchtower after you were done with it: two broken legs, the platform on the ground."""
    new_scene()
    seed = 4800
    wood = BoardMat(colors=("#5a4636", "#4c3a2c", "#66503c"), width=6.0, axis=1, seed=seed, damage=2)
    plank = BoardMat(colors=("#6a5040", "#5c4434"), width=12.0, axis=0, seed=seed + 1, damage=3)
    cap_mat = CapMat(*BLUE_CAP, seed=seed + 2, damage=3, spot_freq=0.05, spot_size=0.34, spot_keep=0.3, height_span=50.0)
    legs = [((-31.0, 0, -26.0), (-27.0, 62.0, -22.0)), ((31.0, 0, -26.0), (29.0, 38.0, -24.0)), ((31.0, 0, 29.0), (33.0, 20.0, 30.0))]
    parts = [Prim(lambda x, y, z: np.min(np.stack([sd_capsule(x, y, z, p, q, 3.6) for p, q in legs]), axis=0), wood),
             Prim(lambda x, y, z: sd_capsule(x, y, z, (-40, 4, 34), (36, 5, 52), 3.4), wood),
             Prim(lambda x, y, z: sd_box(x, y, z, 38.0, 3.5, 30.0, 1.0), plank, pos=(8.0, 10.0, 6.0), M=rot_z(0.22) @ rot_y(0.3)),
             Prim(cap_sdf(54.0, 40.0, 14.0, 8.0, rz=48.0, droop=4.0), cap_mat, pos=(-46.0, 20.0, 30.0), M=rot_z(0.9) @ rot_x(-0.4))]
    rng = np.random.default_rng(seed)
    for i in range(5):
        a = rng.uniform(-1.4, 1.4)
        r = rng.uniform(30, 74)
        parts.append(Prim(lambda x, y, z, ln=rng.uniform(14, 26): sd_box(x, y, z, ln, 2.6, 5.0, 1.0), plank,
                          pos=(r * math.sin(a), 4.0 + rng.uniform(0, 4), r * math.cos(a) * 0.7),
                          M=rot_y(rng.uniform(0, 3)) @ rot_z(rng.uniform(-0.2, 0.2))))
    return rv._render_building(U(*parts), W=260, H=200, base_off=14, bounds=(-130, 130, -5, 130, -90, 90), pad=(240, 150))


# =============================================================================
# Field thieves: the sack, the dropped bundle
# =============================================================================

def _flower_heads(heads, seed, k=1.0):
    """Red blooms (the player's flowers) on short stems sticking out of something."""
    stem_m = LeafMat("#2c5a1a", "#4f8e2c", "#8cc043", seed=seed, freq=0.4)
    petal = NoiseMat("#e0261c", "#ff5a3a", freq=0.3, spec=0.45, shin=26, seed=seed + 1)
    parts = [Prim(rb._blob_union(heads, lambda x, y, z, base, top: sd_capsule(x, y, z, base, top, 1.5 * k)), stem_m)]
    tops = [h[1] for h in heads]
    parts.append(Prim(rb._blob_union(tops, lambda x, y, z, a, b, c_: sd_ellipsoid(x - a, y - b, z - c_, 6.6 * k, 5.0 * k, 6.6 * k)), petal))
    parts.append(Prim(rb._blob_union(tops, lambda x, y, z, a, b, c_: sd_sphere(x - a, y - b - 3.0 * k, z - c_ - 2.0 * k, 2.4 * k)),
                      NoiseMat("#f2b81a", "#ffd84a", freq=0.5, spec=0.4, shin=20, seed=seed + 2)))
    return parts


def build_sack(full, s=1.4):
    new_scene()
    seed = 5000 + (1 if full else 0)
    burlap = NoiseMat("#b8a076", "#8e7650", freq=0.15, bump=1.0, bump_freq=0.9, bump_amt=1.0, seed=seed)
    patch = NoiseMat("#2a5be0", "#4a78ef", freq=0.2, bump=0.3, seed=seed + 1)
    fat = 1.0 if full else 0.72
    parts = [Prim(lambda x, y, z: sd_ellipsoid(x, y - 16 * s * fat, z, 18 * s * fat, 17 * s * fat, 14 * s * fat) + np.maximum(0, (y - 24 * s * fat)) * 0.3, burlap),
             Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (0, 27 * s * fat, 0), (3 * s, 39 * s * fat, 0), 5.5 * s, 7 * s), burlap),
             Prim(lambda x, y, z: sd_torus(x, y - 31 * s * fat, z, 6.2 * s, 1.5 * s), NoiseMat("#5a4024", "#3f2c18", freq=0.5, seed=seed + 2)),
             Prim(lambda x, y, z: sd_box(x, y, z, 6.0 * s, 5.0 * s, 1.4, 1.0), patch, pos=(-5.0 * s, 14.0 * s * fat, 13.2 * s * fat), M=rot_z(0.2))]
    if full:
        top = 39.0 * s
        heads = [((0.0, top - 4, 0.0), (-9.0 * s, top + 13 * s, 3.0)), ((2.0, top - 4, 0.0), (6.0 * s, top + 17 * s, 1.0)),
                 ((1.0, top - 4, 0.0), (15.0 * s, top + 8 * s, 4.0))]
        parts += _flower_heads(heads, seed + 3, s)
    return U(*parts)


def build_flower_bundle(k=1.5):
    """The pickup: a tied bunch of stolen red flowers lying in a dropped sack."""
    new_scene()
    seed = 5100
    burlap = NoiseMat("#b8a076", "#8e7650", freq=0.15, bump=1.0, bump_freq=0.9, bump_amt=1.0, seed=seed)
    parts = [Prim(lambda x, y, z: sd_ellipsoid(x, y - 9 * k, z, 22.0 * k, 10.0 * k, 15.0 * k), burlap),
             Prim(lambda x, y, z: sd_torus(x, y, z, 7.0 * k, 1.6 * k), NoiseMat("#2a5be0", "#4a78ef", freq=0.3, seed=seed + 1),
                  pos=(12.0 * k, 14.0 * k, 2.0 * k), M=rot_z(-0.7)),
             Prim(lambda x, y, z: sd_capsule_taper(x, y, z, (8 * k, 12 * k, 0), (18 * k, 20 * k, 0), 6.0 * k, 7.5 * k), burlap)]
    base = (16.0 * k, 18.0 * k, 0.0)
    tops = ((30.0, 34.0, 4.0), (20.0, 40.0, -2.0), (36.0, 24.0, 6.0), (10.0, 36.0, 3.0), (27.0, 44.0, 0.0))
    heads = [(base, (a * k, b * k, c * k)) for a, b, c in tops]
    parts += _flower_heads(heads, seed + 2, k)
    return U(*parts)


def _render_small(scene, W, H):
    cam = Cam(W, H, (W / 2, H - 8), tilt=HOUSE_TILT)
    res = render(scene, cam, bounds=(-W, W, -6, H * 1.3, -W, W), ground_shadow=False, outline=2.0, ink=0.4, ink_depth=8.0)
    return res, cam


# =============================================================================
# Jobs
# =============================================================================

def _task(job):
    kind, name = job
    t0 = time.time()
    if kind == "hut":
        if name == "ruin":
            res, cam = render_blue_hut_ruin()
            paths = write_building(res, OUT_VILLAGE, "hut_blue_ruin", glow=False)
        else:
            res, cam = render_blue_hut(int(name))
            paths = write_building(res, OUT_VILLAGE, "hut_blue_lv%s" % name)
    elif kind == "sentry":
        if name == "ruin":
            res, cam = render_blue_sentry_ruin()
            paths = write_building(res, OUT_VILLAGE, "blue_sentry_ruin", glow=False)
        else:
            res, cam = render_blue_sentry()
            paths = write_building(res, OUT_VILLAGE, "blue_sentry")
    elif kind == "tower":
        res, cam = render_blue_tower_ruin()
        paths = write_building(res, OUT_VILLAGE, "blue_tower_ruin", glow=False)
    elif kind == "sack":
        res, cam = _render_small(build_sack(name == "full"), 120, 150)
        paths = write_building(res, OUT_RAID, "thief_sack" + ("_full" if name == "full" else ""), shadow=False, glow=False)
    elif kind == "bundle":
        res, cam = _render_small(build_flower_bundle(), 180, 130)
        paths = write_building(res, OUT_RAID, "flower_bundle", shadow=False, glow=False)
    else:
        raise ValueError(kind)
    return "%-16s %5.1fs  %s" % (kind + ":" + name, time.time() - t0, ", ".join(os.path.relpath(p, ROOT) for p in paths))


def all_jobs():
    jobs = [("hut", "5"), ("hut", "4"), ("hut", "3"), ("hut", "2"), ("hut", "ruin")]
    jobs += [("sentry", "1"), ("sentry", "ruin"), ("tower", "ruin")]
    jobs += [("sack", "empty"), ("sack", "full"), ("bundle", "1")]
    return jobs


def contact_sheet(path, files):
    ims = [Image.open(p).convert("RGBA") for p in files if os.path.exists(p)]
    if not ims:
        return
    cols = 5
    cw = max(i.width for i in ims)
    ch = max(i.height for i in ims)
    rows = (len(ims) + cols - 1) // cols
    sheet = Image.new("RGBA", (cw * cols, ch * rows), (112, 170, 84, 255))
    for k, im in enumerate(ims):
        sheet.alpha_composite(im, ((k % cols) * cw + (cw - im.width) // 2, (k // cols) * ch + ch - im.height))
    sheet.save(path)


def main(argv):
    preview = "--preview" in argv
    filters = [a for a in argv if not a.startswith("--")]
    jobs = [j for j in all_jobs() if not filters or any(f in j[0] + ":" + j[1] for f in filters)]
    os.makedirs(OUT_VILLAGE, exist_ok=True)
    os.makedirs(OUT_RAID, exist_ok=True)
    t0 = time.time()
    workers = int(os.environ.get("RENDER_WORKERS", "4"))
    done = []
    if workers > 1 and len(jobs) > 1:
        import multiprocessing as mp
        with mp.get_context("fork").Pool(workers) as pool:
            for line in pool.imap_unordered(_task, jobs):
                print(line, flush=True)
                done.append(line)
    else:
        for j in jobs:
            line = _task(j)
            print(line, flush=True)
            done.append(line)
    print("rendered %d jobs in %.1fs" % (len(jobs), time.time() - t0))
    if preview:
        out = os.environ.get("PREVIEW_OUT", os.path.join(ROOT, "tools", "render_v10_raid_preview.png"))
        files = [os.path.join(OUT_VILLAGE, "hut_blue.png")]
        for line in sorted(done):
            for p in line.split("  ")[-1].split(", "):
                if p.endswith(".png") and "_shadow" not in p and "_glow" not in p:
                    files.append(os.path.join(ROOT, p))
        contact_sheet(out, files)
        print("preview:", out)


if __name__ == "__main__":
    main(sys.argv[1:])
