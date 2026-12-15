#!/usr/bin/env python3
"""v0.10 [ARMS] art: the build-mode pieces and the guard snail.

Same SDF ray-marcher and light rig as every other world sprite (tools/render_buildings.py,
helpers from tools/render_defenses.py). Deterministic: rerun it, never hand-edit the PNGs.

Outputs (assets/sprites/arms/hd/, 2x art shown at 0.5, bottom-centre anchor):
  wall.png, wall_turned.png   log wall along x / along the depth (the turned one)
  spike_trap.png              a board full of spikes (drawn under the characters)
  mine.png                    the bomb-shroom
  snail.png, snail_shell.png  the guard snail (looks right; the game flips it) / in its shell
  + <name>_shadow.png         ground shadow, centred on the footprint centre

A piece's node origin is the bottom-centre of its footprint (ArmsCatalog.rect_at), so the
3D origin (the middle of the model) sits half a footprint above the bottom row of the
picture: FOOT below = the footprint in world px (keep in sync with GameConfig.ARMS_PIECES).

    python3 tools/render_v10_arms.py            # everything (about a minute)
    python3 tools/render_v10_arms.py wall mine  # only jobs whose name contains these
RENDER_WORKERS=<n> sets the number of processes (default 4).
"""
from __future__ import annotations

import math
import os
import sys
import time

import numpy as np
from PIL import Image

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
from render_buildings import (  # noqa: E402
    sd_sphere, sd_ellipsoid, sd_box, sd_cyl, sd_capsule, sd_capsule_taper, sd_torus, sd_cone,
    rot_x, rot_z, U, CapMat, MetalMat, BarkMat, NoiseMat, EmissiveMat, MushStemMat, RingsMat, Mat,
    Cam, render, new_scene, save, crop_bottom_anchored, crop_centered, cap_sdf, stem_profile_sdf,
)
from render_defenses import P, xform, wood, iron, red_cap, TILT  # noqa: E402

ROOT = os.path.dirname(TOOLS)
OUT_HD = os.path.join(ROOT, "assets/sprites/arms/hd")

# Footprints in world px (GameConfig.ARMS_PIECES "size" / "size_turned").
FOOT = {"wall": (58, 14), "wall_turned": (14, 44), "spike_trap": (38, 20), "mine": (26, 16)}
SNAIL_SCALE = 1.35
SNAIL_BASE_OFF = 10      # the snail's feet: 2x px below the 3D origin

ALONG_X = rot_z(-math.pi / 2)   # turns a y-axis shape to lie along x
ALONG_Z = rot_x(math.pi / 2)    # ... along the depth


def _log(length, radius, seed, pos, M):
    """A log with cut faces at both ends."""
    bark = BarkMat(seed=seed, moss=0.12)
    half = length / 2.0
    return [
        P(lambda x, y, z: sd_cyl(x, y, z, radius, half, 2.0), bark, pos=pos, M=M),
        P(lambda x, y, z: sd_cyl(x, y - half, z, radius - 1.0, 0.8), RingsMat(radius - 1.0, seed + 1), pos=pos, M=M),
        P(lambda x, y, z: sd_cyl(x, y + half, z, radius - 1.0, 0.8), RingsMat(radius - 1.0, seed + 2), pos=pos, M=M),
    ]


def _stake(pos, height, seed):
    w = wood(seed, axis=1, width=5.0, colors=("#b98a52", "#a87a46", "#c49660"))
    tip = wood(seed + 1, axis=1, width=4.0, colors=("#d9b07a", "#cba068"))
    return [
        P(lambda x, y, z: sd_cyl(x, y - (height - 10.0) / 2, z, 4.6, (height - 10.0) / 2, 1.0), w, pos=pos),
        P(lambda x, y, z: sd_cone(x, y - (height - 5.0), z, 5.0, 4.6, 0.5), tip, pos=pos),
    ]


def wall(turned):
    """Three stacked logs between four sharpened stakes."""
    seed = 2500 + (7 if turned else 0)
    parts = []
    r = 9.5
    length = 150.0 if turned else 104.0
    M = ALONG_Z if turned else ALONG_X
    rng = np.random.default_rng(seed)
    for i in range(3):
        jitter = float(rng.uniform(-2.5, 2.5))
        pos = (0.0, r + i * (2 * r - 1.5), jitter) if turned else (jitter, r + i * (2 * r - 1.5), 0.0)
        parts += _log(length - i * 6.0, r, seed + i * 10, pos, M)
    span = length / 2 - 18.0
    rope = NoiseMat("#d8c89a", "#a8966a", freq=0.6, bump=0.6, bump_freq=1.2)
    for sgn in (-1.0, 1.0):
        for side in (-1.0, 1.0):
            pos = (side * (r + 3.5), 0.0, sgn * span) if turned else (sgn * span, 0.0, side * (r + 3.5))
            parts += _stake(pos, 66.0, seed + 40 + int(sgn * 2 + side))
        # a rope around the pair of stakes, over the top log
        ring_pos = (0.0, 50.0, sgn * span) if turned else (sgn * span, 50.0, 0.0)
        parts.append(P(lambda x, y, z: sd_torus(x, y, z, r + 4.5, 1.8), rope, pos=ring_pos))
    return U(*parts)


def spike_trap():
    seed = 2600
    parts = []
    board = wood(seed, axis=0, width=12.0, colors=("#8f6236", "#80582f", "#9c6c3c"))
    hx, hz = 35.0, 34.0
    parts.append(P(lambda x, y, z: sd_box(x, y - 2.5, z, hx, 2.5, hz, 1.5), board))
    strap = iron(seed + 1, rust=0.35)
    for sx in (-1.0, 1.0):
        parts.append(P(lambda x, y, z: sd_box(x, y - 3.2, z, 2.6, 2.9, hz + 0.8, 1.0), strap, pos=(sx * (hx - 7.0), 0.0, 0.0)))
    spike = MetalMat(color="#a9adb4", rust="#6b3a1f", rust_amt=0.12, spec=1.1, shin=70.0, seed=seed + 2)
    rng = np.random.default_rng(seed)
    for row in range(3):
        for c in range(4 if row % 2 == 0 else 3):
            n = 4 if row % 2 == 0 else 3
            px = (c - (n - 1) / 2.0) * 17.0
            pz = (row - 1) * 21.0
            h = 9.5 + float(rng.uniform(-1.0, 1.5))
            lean = rot_z(float(rng.uniform(-0.12, 0.12)))
            parts.append(P(lambda x, y, z, h=h: sd_cone(x, y - h, z, h, 4.2, 0.15), spike, pos=(px, 4.0, pz), M=lean))
            parts.append(P(lambda x, y, z: sd_cyl(x, y, z, 5.2, 1.2, 0.5), strap, pos=(px, 5.0, pz)))
    return U(*parts)


def mine():
    """The bomb-shroom: a squat dark cap with hot spots and a lit fuse."""
    seed = 2700
    parts = []
    stem = MushStemMat(seed=seed, moss=6.0)
    parts.append(P(stem_profile_sdf(10.0, 8.5, 13.0, bulge=2.0), stem))
    cap = CapMat("#3b3546", "#5a5368", "#221d2b", "#ff6a3a", seed=seed + 1, spot_freq=0.085, spot_size=0.3,
                 spot_keep=0.3, height_span=26.0, gloss=0.9)
    parts.append(P(cap_sdf(23.0, 19.0, 7.0, 4.5, round_=4.0), cap, pos=(0.0, 15.0, 0.0)))
    rope = NoiseMat("#d8c89a", "#8a7850", freq=0.6, bump=0.6, bump_freq=1.2)
    parts.append(P(lambda x, y, z: sd_capsule(x, y, z, (0.0, 32.0, 0.0), (7.0, 43.0, 0.0), 1.9), rope))
    parts.append(P(lambda x, y, z: sd_sphere(x, y, z, 3.6), EmissiveMat("#ffe08a", "#ff9a2a", 1.4), pos=(7.5, 44.5, 0.0)))
    return U(*parts)


def _snail_shell_parts(seed, pos, tilt):
    cap = red_cap(seed, span=34.0, freq=0.075, size=0.3, keep=0.34, gloss=0.75)
    lip = NoiseMat("#f3e5c6", "#d8c296", freq=0.2, bump=0.4)
    M = rot_z(tilt)
    return [
        P(lambda x, y, z: sd_ellipsoid(x, y, z, 21.0, 20.0, 15.0), cap, pos=pos, M=M),
        # the cream lip of the opening (bottom front) and a swirl bump on the side facing us
        P(lambda x, y, z: sd_torus(x, y, z, 9.0, 3.0), lip, pos=(pos[0] + 13.0 * math.cos(tilt - 0.9), pos[1] + 13.0 * math.sin(tilt - 0.9), pos[2]),
          M=rot_z(tilt - 0.9 - math.pi / 2)),
        P(lambda x, y, z: sd_ellipsoid(x, y, z, 9.0, 9.0, 4.0), cap, pos=(pos[0] - 1.0, pos[1] + 1.0, pos[2] + 12.5), M=M),
    ]


def snail(in_shell):
    seed = 2800
    parts = []
    if in_shell:
        # only the shell on the ground, the opening tipped down
        parts += _snail_shell_parts(seed, (0.0, 19.0, 0.0), -0.35)
        return U(*parts)
    skin = NoiseMat("#e9d7a8", "#c9b27e", freq=0.09, bump=0.5, bump_freq=0.5, spec=0.3, shin=24.0)
    # foot (a slug along x, the tail thin) and the raised neck + head
    parts.append(P(lambda x, y, z: sd_capsule_taper(x, y, z, (-30.0, 4.5, 0.0), (20.0, 6.5, 0.0), 4.0, 7.0), skin))
    parts.append(P(lambda x, y, z: sd_capsule_taper(x, y, z, (18.0, 7.0, 0.0), (29.0, 23.0, 0.0), 7.0, 7.5), skin))
    parts.append(P(lambda x, y, z: sd_ellipsoid(x, y, z, 9.5, 8.5, 8.0), skin, pos=(31.0, 25.0, 0.0)))
    white = Mat(color="#fbf7ee", spec=0.9, shin=60.0)
    dark = Mat(color="#1c1820", spec=0.9, shin=60.0)
    for side in (-1.0, 1.0):
        # (the far eye stands a little back so the two do not hide each other)
        top = (33.0 + side * 5.0, 44.0 - side * 1.5, side * 4.0)
        parts.append(P(lambda x, y, z, top=top, side=side: sd_capsule(x, y, z, (31.0 + side * 2.0, 30.0, side * 3.0), top, 1.8), skin))
        parts.append(P(lambda x, y, z: sd_sphere(x, y, z, 4.8), white, pos=top))
        parts.append(P(lambda x, y, z: sd_sphere(x, y, z, 2.3), dark, pos=(top[0] + 1.8, top[1] - 0.2, top[2] + 3.4)))
    # a grumpy mouth and two fangs (it bites)
    parts.append(P(lambda x, y, z: sd_capsule(x, y, z, (38.5, 21.5, -4.0), (38.5, 21.0, 5.0), 1.5), dark))
    for side in (-1.0, 1.0):
        parts.append(P(lambda x, y, z: sd_cone(x, y, z, 2.6, 0.2, 1.5), white, pos=(39.6, 19.0, side * 2.8 + 0.5)))
    parts += _snail_shell_parts(seed, (-6.0, 25.0, 0.0), 0.25)
    return U(*parts)


# -----------------------------------------------------------------------------
# Jobs
# -----------------------------------------------------------------------------

def _render(scene, w, h, base_off, bounds, pad, scale=1.0):
    cam = Cam(w, h, (w / 2, h - base_off), tilt=TILT)
    return render(scene, cam, bounds=bounds, shadow_pad=pad, shadow_center=(0.0, 0.0), shadow_strength=0.42,
                  contact=0.6, contact_reach=30.0, cast_falloff=70.0)


def job(name):
    new_scene()
    if name == "wall":
        return _render(wall(False), 180, 140, FOOT["wall"][1], (-80, 80, -4, 84, -40, 40), (130, 60))
    if name == "wall_turned":
        return _render(wall(True), 110, 230, FOOT["wall_turned"][1], (-40, 40, -4, 84, -100, 100), (90, 110))
    if name == "spike_trap":
        return _render(spike_trap(), 130, 110, FOOT["spike_trap"][1], (-50, 50, -4, 40, -50, 50), (90, 60))
    if name == "mine":
        return _render(mine(), 110, 130, FOOT["mine"][1], (-40, 40, -4, 60, -40, 40), (70, 50))
    if name in ("snail", "snail_shell"):
        with xform(scale=SNAIL_SCALE):
            scene = snail(name == "snail_shell")
        return _render(scene, 190, 150, SNAIL_BASE_OFF, (-80, 80, -4, 84, -40, 40), (120, 60))
    raise ValueError(name)


JOBS = ["wall", "wall_turned", "spike_trap", "mine", "snail", "snail_shell"]
# The shell lies on the snail's own shadow: no second shadow file.
NO_SHADOW = ("snail_shell",)


def _task(name):
    t0 = time.time()
    res = job(name)
    return dict(name=name, rgba=res.rgba, shadow=res.shadow, secs=time.time() - t0)


def write(r):
    name = r["name"]
    img, _ = crop_bottom_anchored(Image.fromarray(r["rgba"]))
    paths = [save(img, os.path.join(OUT_HD, name + ".png"))]
    if r["shadow"] is not None and name not in NO_SHADOW:
        paths.append(save(crop_centered(Image.fromarray(r["shadow"]), margin=2), os.path.join(OUT_HD, name + "_shadow.png")))
    return paths


def main(argv):
    filters = [a for a in argv if not a.startswith("--")]
    jobs = [j for j in JOBS if not filters or any(f in j for f in filters)]
    os.makedirs(OUT_HD, exist_ok=True)
    t0 = time.time()
    workers = int(os.environ.get("RENDER_WORKERS", "4"))
    if workers > 1 and len(jobs) > 1:
        import multiprocessing as mp
        with mp.get_context("fork").Pool(workers) as pool:
            results = list(pool.imap_unordered(_task, jobs, chunksize=1))
    else:
        results = [_task(j) for j in jobs]
    for r in sorted(results, key=lambda r: r["name"]):
        for p in write(r):
            print("wrote %s (%.1fs)" % (os.path.relpath(p, ROOT), r["secs"]))
    print("rendered %d jobs in %.1fs" % (len(results), time.time() - t0))


if __name__ == "__main__":
    main(sys.argv[1:])
