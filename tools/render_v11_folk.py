#!/usr/bin/env python3
"""Pre-rendered art for the v0.12 FOLK stream (named villagers, mailbox, festival).

Characters use the character ray marcher of tools/render_characters.py (the villager body,
new caps / hats / faces); props use the building ray marcher of tools/render_buildings.py.
2x art shown at 0.5, bottom-centre anchors, deterministic (fixed seeds).

  assets/sprites/characters/hd/folk_<id>.png     one row of 11 frames (CharacterLook sheets):
      granny, sarge, chanty, button, truffle, doc and perry (the blue-side trader)
  assets/sprites/folk/hd/<prop>.png (+ _shadow)  mailbox, mailbox_full, festival_arch,
      festival_table, festival_pole, folk_bench, trader_crate
  assets/sprites/folk/icons/<id>.png             gift item icons (96 px)

Run from the repo root:
    python3 tools/render_v11_folk.py            # everything (a few minutes)
    python3 tools/render_v11_folk.py folk       # only the character sheets
    python3 tools/render_v11_folk.py props      # only the props
    python3 tools/render_v11_folk.py icons      # only the icons
    python3 tools/render_v11_folk.py granny mailbox   # names containing these
"""
from __future__ import annotations

import math
import os
import sys
import time

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_characters as rc  # noqa: E402
import render_buildings as rb  # noqa: E402
from render_buildings import (  # noqa: E402
    Prim, U, Cam, Mat, BoardMat, MetalMat, NoiseMat, sd_box, sd_sphere, sd_cyl, sd_cone, sd_capsule,
    sd_torus, extrude, rot_z, render, new_scene, HOUSE_TILT)

ROOT = rb.ROOT
PROP_OUT = os.path.join(ROOT, "assets/sprites/folk/hd")
ICON_OUT = os.path.join(ROOT, "assets/sprites/folk/icons")

# =============================================================================
# Faces of their own
# =============================================================================
LE, RE = rc.LE, rc.RE


def _glasses(f, rx=0.3, ry=0.3, color=rc.C_INK, w=0.05):
    for c in (LE, RE):
        f.loop(rc.ellipse_pts(c, rx, ry, n=60), w, color=color, spec=200)
    f.stroke(np.array([(LE[0] + rx, LE[1] + 0.04), (RE[0] - rx, RE[1] + 0.04)]), 0.04, 0.04, color=color)


def _face_granny(f, expr):
    """Small sharp eyes behind round glasses, a knowing little smile."""
    if expr in ("smug", "smug_b"):
        wag = 0.06 if expr == "smug_b" else 0.0
        rc.eye(f, LE, 0.19, 0.2, look=(0.4, 0.0), pupil=0.66, upper=(0.25, 0.1, 0.0))
        rc.eye(f, RE, 0.19, 0.2, look=(0.4, 0.0), pupil=0.66, upper=(0.1, 0.25, 0.0))
        _glasses(f, color=rc.C_GOLD)
        rc.bushy_brow(f, (-0.16, 0.62 + wag), (-0.66, 0.6), arch=0.05, w=0.13)
        rc.bushy_brow(f, (0.16, 0.66 + wag * 1.6), (0.68, 0.66 + wag), arch=0.06, w=0.13)
        rc.smirk(f, (0.04, -0.42), 0.4, lift=0.07, lw=0.055, teeth=0.0)
        for sgn, (x, y) in ((-1, LE), (1, RE)):
            f.stroke(np.array([(x + sgn * 0.33, y - 0.16), (x + sgn * 0.42, y - 0.26)]), 0.026, 0.014)
        rc.cheeks(f, amount=190)
        return
    rc._common(f, "granny", expr)


def _face_kid(f, expr):
    """Huge eyes, freckles, a gap-toothed grin."""
    if expr in ("smug", "smug_b"):
        wag = 0.08 if expr == "smug_b" else 0.0
        rc.eye(f, (LE[0], LE[1] + 0.02), 0.31, 0.38, look=(0.35, 0.3), pupil=0.7)
        rc.eye(f, (RE[0], RE[1] + 0.03), 0.3, 0.37, look=(0.35, 0.3), pupil=0.7)
        rc.brow(f, (-0.2, 0.86 + wag), (-0.62, 0.9 + wag), arch=0.06, w=0.1)
        rc.brow(f, (0.2, 0.88 + wag), (0.64, 0.92 + wag), arch=0.06, w=0.1)
        top = rc.bez((-0.24, -0.36), (-0.08, -0.4), (0.16, -0.4), (0.34, -0.33), n=30)
        bot = rc.bez((0.34, -0.33), (0.26, -0.66), (-0.14, -0.68), (-0.24, -0.36), n=30)
        rc.mouth(f, np.concatenate([top, bot]), teeth_top=0.34, n_teeth=2, tongue=0.3, lw=0.055)
        rc.freckles(f, [(-0.74, -0.12), (0.78, -0.08)])
        rc.cheeks(f, amount=220)
        return
    rc._common(f, "derp", expr)


def _face_deadpan(f, expr):
    """Half-closed eyes, half-moon glasses low on the face, a flat line of a mouth."""
    if expr in ("smug", "smug_b"):
        wag = 0.05 if expr == "smug_b" else 0.0
        rc.eye(f, LE, 0.24, 0.26, look=(0.3, -0.2), pupil=0.56, upper=(0.55, 0.55, 0.0), lid_w=0.13)
        rc.eye(f, RE, 0.24, 0.26, look=(0.3, -0.2), pupil=0.56, upper=(0.55 - wag * 4, 0.55 - wag * 4, 0.0), lid_w=0.13)
        for c in (LE, RE):
            f.stroke(rc.ellipse_pts((c[0], c[1] - 0.1), 0.3, 0.24, a0=math.pi, a1=2 * math.pi, n=30), 0.045, 0.045)
        f.stroke(np.array([(LE[0] + 0.3, LE[1] - 0.1), (RE[0] - 0.3, RE[1] - 0.1)]), 0.04, 0.04)
        rc.brow(f, (-0.14, 0.6), (-0.68, 0.6), arch=0.0, w=0.14)
        rc.brow(f, (0.14, 0.62 + wag * 3), (0.7, 0.64 + wag * 3), arch=0.0, w=0.14)
        f.stroke(np.array([(-0.2, -0.44), (0.32, -0.44)]), 0.055, 0.055)
        rc.cheeks(f, amount=90)
        return
    rc._common(f, "deadpan", expr)


def _face_nervous(f, expr):
    """Wide eyes looking over his shoulder, a wobbly mouth, sweat."""
    if expr in ("smug", "smug_b"):
        side = -0.7 if expr == "smug_b" else 0.7
        rc.eye(f, LE, 0.27, 0.33, look=(side, 0.1), pupil=0.42)
        rc.eye(f, RE, 0.26, 0.32, look=(side, 0.1), pupil=0.42)
        rc._worried_brows(f, w=0.13, lift=0.04)
        rc.wavy_mouth(f, (0.05, -0.44), 0.44, amp=0.035, lw=0.055, tongue=False)
        rc._sweat(f)
        rc.cheeks(f, amount=120)
        return
    rc._common(f, "nervous", expr)


rc.FACE_PAINTERS.update({"granny": _face_granny, "kid": _face_kid, "deadpan": _face_deadpan,
                         "nervous": _face_nervous})

# The folk: villager bodies with caps, hats and faces of their own.
FOLK = {
    "folk_granny": dict(cap=(170, 88, 152), spots=(250, 240, 226), stem=(244, 222, 190), limbs=(70, 46, 62),
                        face="granny", seed=211, spot_layout=1, hat="flower", hat_col=(252, 250, 240),
                        hat_col2=(250, 200, 40), cap_scale=(1.08, 0.9, 1.08)),
    "folk_sarge": dict(cap=(98, 126, 62), spots=(226, 220, 170), stem=(236, 214, 176), limbs=(50, 44, 30),
                       face="elder", seed=223, spot_layout=2, hat="helmet", hat_col=(132, 138, 142),
                       hat_col2=(78, 82, 88), cap_scale=(1.06, 0.98, 1.06)),
    "folk_chanty": dict(cap=(238, 172, 44), spots=(252, 238, 190), stem=(246, 226, 180), limbs=(84, 58, 30),
                        face="sleepy", seed=227, spot_layout=3, hat="straw", hat_col=(224, 190, 110),
                        hat_col2=(92, 150, 70), cap_scale=(1.02, 0.86, 1.02)),
    "folk_button": dict(cap=(236, 222, 200), spots=(204, 166, 118), stem=(248, 232, 204), limbs=(72, 52, 40),
                        face="kid", seed=229, spot_layout=0, hat="beanie", hat_col=(206, 52, 46),
                        hat_col2=(246, 238, 220), cap_scale=(0.84, 0.98, 0.84)),
    "folk_truffle": dict(cap=(74, 50, 48), spots=(234, 192, 92), stem=(240, 218, 184), limbs=(40, 30, 34),
                         face="salesman", seed=233, spot_layout=1, hat="top", hat_col=(96, 46, 116),
                         hat_col2=(236, 196, 80), cap_scale=(1.1, 1.0, 1.1)),
    "folk_doc": dict(cap=(146, 206, 188), spots=(246, 250, 244), stem=(246, 236, 214), limbs=(46, 60, 62),
                     face="deadpan", seed=239, spot_layout=2, cap_scale=(0.82, 1.14, 0.82)),
    "folk_perry": dict(cap=(146, 158, 238), spots=(238, 240, 250), stem=(232, 218, 196), limbs=(38, 42, 62),
                       face="nervous", seed=241, spot_layout=3, hat="beanie", hat_col=(44, 48, 66),
                       hat_col2=(70, 76, 100), cap_scale=(0.96, 1.0, 0.96)),
}
for _spec in FOLK.values():
    _spec["villager"] = True
rc.CHARACTERS.update(FOLK)


def render_folk(names):
    from multiprocessing import Pool
    jobs = [(c, f, None) for c in names for f in rc.FRAMES]
    workers = int(os.environ.get("RENDER_WORKERS", str(os.cpu_count() or 2)))
    if workers > 1:
        with Pool(workers) as pool:
            results = pool.map(rc._job, jobs, chunksize=1)
    else:
        results = [rc._job(j) for j in jobs]
    by_char = {}
    for char, frame, _layout, img in results:
        by_char.setdefault(char, {})[frame] = img
    for char, frames in by_char.items():
        strip = np.concatenate([frames[f] for f in rc.FRAMES], axis=1)
        path = os.path.join(rc.OUT_DIR, char + ".png")
        Image.fromarray(strip, "RGBA").save(path, optimize=True)
        print("wrote", os.path.relpath(path, ROOT), strip.shape[1], "x", strip.shape[0], flush=True)


# =============================================================================
# Props
# =============================================================================
BASE = 8  # node origin = this many 2x px above the sprite's bottom edge


def _bunting(x0, x1, y, z, n, colors, sag=14.0, size=13.0, seed=0):
    """A sagging string of little triangular flags from (x0, y) to (x1, y)."""
    prims = []
    for i in range(n):
        t = (i + 0.5) / n
        fx = x0 + (x1 - x0) * t
        fy = y - sag * math.sin(math.pi * t)
        c = colors[(i + seed) % len(colors)]

        def flag(px, py, pz, s=size):
            tri = np.maximum(np.abs(px) - s * 0.6 * np.clip((py + s * 1.5) / (s * 1.5), 0.0, 1.0), np.maximum(py, -py - s * 1.5))
            return extrude(tri, pz, 1.2, 0.4)
        prims.append(Prim(flag, Mat(color=c), pos=(fx, fy, z)))
    rope = Mat(color="#5a4630")
    for i in range(n):
        ta, tb = i / n, (i + 1) / n
        a = (x0 + (x1 - x0) * ta, y - sag * math.sin(math.pi * ta), z)
        b = (x0 + (x1 - x0) * tb, y - sag * math.sin(math.pi * tb), z)
        prims.append(Prim(lambda px, py, pz, a=a, b=b: sd_capsule(px, py, pz, a, b, 1.3), rope))
    return prims


FLAGS = ("#e2483c", "#f2c230", "#3f9ad8", "#63b84a", "#f4efe2")


def build_mailbox(full):
    new_scene()
    post = BoardMat(colors=("#7a5232", "#6b4628"), width=7.0, axis=1, seed=2101, grain=1.2)
    red = Mat(color="#d8402f", spec=0.5, shin=30.0)
    dark = Mat(color="#5a1c16")
    brass = MetalMat(color="#c79a3a", rust="#5d6b3a", rust_amt=0.15, spec=1.0, shin=50.0, seed=2103)
    parts = [Prim(lambda x, y, z: sd_box(x, y - 30, z, 5.0, 30.0, 5.0, 1.5), post)]

    def box(x, y, z):
        body = sd_box(x, y - 70, z, 24.0, 9.0, 15.0, 2.0)
        roof = np.maximum(np.sqrt((y - 78) ** 2 + z ** 2) - 15.0, np.abs(x) - 24.0)
        return np.minimum(body, np.maximum(roof, 78 - y - 1.0))
    parts.append(Prim(box, red))
    # The door (front, toward the viewer) with a slot and a knob.
    parts.append(Prim(lambda x, y, z: sd_box(x, y - 74, z - 15.5, 14.0, 2.2, 0.8, 0.4), dark))
    parts.append(Prim(lambda x, y, z: sd_sphere(x, y - 66, z - 16.5, 2.4), brass))
    if full:
        flag = Mat(color="#f2c230", spec=0.4)
        parts.append(Prim(lambda x, y, z: sd_box(x - 26.5, y - 86, z, 1.4, 14.0, 1.4, 0.4), brass))
        parts.append(Prim(lambda x, y, z: sd_box(x - 27.0, y - 95, z + 7.0, 1.2, 6.0, 8.0, 0.6), flag))
        paper = Mat(color="#f6f0de")
        parts.append(Prim(lambda x, y, z: sd_box(x + 2, y - 76, z - 17.0, 10.0, 6.0, 0.8, 0.3), paper, M=rot_z(0.12)))
    else:
        parts.append(Prim(lambda x, y, z: sd_box(x - 26.5, y - 70, z + 6, 1.4, 1.4, 12.0, 0.4), brass))
    return U(*parts)


def render_mailbox(full):
    W, H = 120, 150
    cam = Cam(W, H, (W / 2, H - BASE), tilt=HOUSE_TILT)
    return render(build_mailbox(full), cam, bounds=(-50, 50, -5, 120, -30, 30), shadow_pad=(140, 80),
                  shadow_center=(0.0, BASE)), cam


def build_arch():
    new_scene()
    pole = BoardMat(colors=("#8a5c36", "#7a5030"), width=8.0, axis=1, seed=2201, grain=1.2)
    parts = []
    for sx in (-1.0, 1.0):
        parts.append(Prim(lambda x, y, z: sd_cyl(x, y - 120, z, 6.0, 120.0, 1.5), pole, pos=(sx * 170.0, 0, 0)))
        parts.append(Prim(lambda x, y, z: sd_sphere(x, y - 246, z, 9.0), Mat(color="#f2c230", spec=0.6, shin=30.0),
                          pos=(sx * 170.0, 0, 0)))
        # Ribbons wound round the pole.
        for k in range(5):
            c = FLAGS[(k + (0 if sx < 0 else 2)) % len(FLAGS)]
            parts.append(Prim(lambda x, y, z, k=k: sd_torus(x, y - (40 + k * 40), z, 7.0, 2.2), Mat(color=c),
                              pos=(sx * 170.0, 0, 0)))
    beam = BoardMat(colors=("#c98d45", "#b7793a", "#d39b55"), width=16.0, axis=0, seed=2203)
    parts.append(Prim(lambda x, y, z: sd_box(x, y - 232, z, 182.0, 7.0, 4.0, 2.0), beam))
    parts += _bunting(-166.0, 166.0, 222.0, 5.0, 11, FLAGS, sag=40.0, size=15.0)
    parts += _bunting(-166.0, 166.0, 200.0, -4.0, 9, FLAGS, sag=70.0, size=13.0, seed=2)
    # A flower garland on top.
    for i in range(9):
        fx = -160.0 + i * 40.0
        c = ("#f4efe2", "#f2c230", "#e96a8a")[i % 3]
        parts.append(Prim(lambda x, y, z, fx=fx: sd_sphere(x - fx, y - 243, z - 3, 8.5), Mat(color=c, spec=0.2)))
        parts.append(Prim(lambda x, y, z, fx=fx: sd_sphere(x - fx - 20, y - 241, z - 2, 6.5), Mat(color="#4f9a34")))
    return U(*parts)


def render_arch():
    W, H = 420, 300
    cam = Cam(W, H, (W / 2, H - BASE), tilt=HOUSE_TILT)
    return render(build_arch(), cam, bounds=(-200, 200, -5, 270, -30, 30), shadow_pad=(460, 120),
                  shadow_center=(0.0, BASE)), cam


def build_table():
    new_scene()
    wood = BoardMat(colors=("#a8713c", "#9a6634", "#b47c44"), width=14.0, axis=1, seed=2301)
    cloth = NoiseMat("#f4efe2", "#e8dfca", freq=0.05, bump=0.4, bump_freq=0.3, stripes=(20.0, ("#f4efe2", "#e2483c")))
    gold = MetalMat(color="#e8b830", rust="#a8781c", rust_amt=0.1, spec=1.2, shin=60.0, seed=2303)
    parts = []
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            parts.append(Prim(lambda x, y, z: sd_box(x, y - 24, z, 4.0, 24.0, 4.0, 1.0), wood, pos=(sx * 76.0, 0, sz * 22.0)))
    parts.append(Prim(lambda x, y, z: sd_box(x, y - 52, z, 90.0, 4.0, 32.0, 2.0), wood))
    parts.append(Prim(lambda x, y, z: sd_box(x, y - 44, z - 31.0, 92.0, 14.0, 2.0, 2.0), cloth))
    parts.append(Prim(lambda x, y, z: sd_box(x, y - 57, z, 92.0, 1.6, 33.0, 1.0), cloth))

    # The cup.
    def cup(x, y, z):
        rr = np.sqrt(x * x + z * z)
        bowl = np.maximum(np.sqrt(rr * rr + (y - 104) ** 2) - 20.0, y - 106)
        stem = np.maximum(rr - 4.0, np.abs(y - 76) - 12.0)
        foot = np.maximum(rr - 13.0, np.abs(y - 62) - 3.5)
        return np.minimum(np.minimum(bowl, stem), foot)
    parts.append(Prim(cup, gold))
    for sx in (-1.0, 1.0):
        parts.append(Prim(lambda x, y, z, sx=sx: sd_torus(x - sx * 22.0, z, y - 98, 8.0, 2.4), gold))
    # A pie and a jar of jam beside it.
    parts.append(Prim(lambda x, y, z: sd_cyl(x + 56, y - 63, z - 4, 18.0, 4.5, 2.5), Mat(color="#d89a48", spec=0.2)))
    parts.append(Prim(lambda x, y, z: sd_cyl(x + 56, y - 68.5, z - 4, 13.0, 1.6, 1.2), Mat(color="#b3402e")))
    parts.append(Prim(lambda x, y, z: sd_cyl(x - 56, y - 69, z - 2, 10.0, 11.0, 3.0), Mat(color="#4a58c8", spec=0.9, shin=50.0)))
    parts.append(Prim(lambda x, y, z: sd_cyl(x - 56, y - 82, z - 2, 10.5, 2.5, 1.0), Mat(color="#f4efe2")))
    # Rosettes on the cloth.
    for i, c in enumerate(("#3f9ad8", "#e2483c", "#f2c230")):
        fx = -52.0 + i * 52.0
        parts.append(Prim(lambda x, y, z, fx=fx: sd_cyl(x - fx, z - 33.5, y - 42, 8.0, 1.2, 0.6), Mat(color=c, spec=0.3)))
    return U(*parts)


def render_table():
    W, H = 240, 190
    cam = Cam(W, H, (W / 2, H - BASE - 26), tilt=HOUSE_TILT)
    return render(build_table(), cam, bounds=(-100, 100, -5, 130, -40, 40), shadow_pad=(280, 130),
                  shadow_center=(0.0, BASE + 26)), cam


def build_pole():
    new_scene()
    pole = BoardMat(colors=("#f0e6d2", "#e6dac2"), width=8.0, axis=1, seed=2401, grain=0.6)
    parts = [Prim(lambda x, y, z: sd_cyl(x, y - 130, z, 5.0, 130.0, 1.5), pole)]
    parts.append(Prim(lambda x, y, z: sd_torus(x, y - 258, z, 20.0, 5.0), Mat(color="#4f9a34")))
    for i in range(8):
        a = i * math.tau / 8
        c = ("#f4efe2", "#f2c230", "#e96a8a", "#e2483c")[i % 4]
        parts.append(Prim(lambda x, y, z, a=a: sd_sphere(x - math.cos(a) * 20, y - 258, z - math.sin(a) * 20, 7.0), Mat(color=c)))
    # Ribbons from the wreath down to the ground, fanned out.
    for i in range(6):
        a = i * math.tau / 6 + 0.3
        end = (math.cos(a) * 92.0, 6.0, math.sin(a) * 40.0)
        mid = (end[0] * 0.5, 110.0, end[2] * 0.5)
        c = FLAGS[i % len(FLAGS)]
        parts.append(Prim(lambda x, y, z, m=mid: sd_capsule(x, y, z, (0.0, 252.0, 0.0), m, 2.4), Mat(color=c)))
        parts.append(Prim(lambda x, y, z, m=mid, e=end: sd_capsule(x, y, z, m, e, 2.4), Mat(color=c)))
    return U(*parts)


def render_pole():
    W, H = 240, 310
    cam = Cam(W, H, (W / 2, H - BASE - 14), tilt=HOUSE_TILT)
    return render(build_pole(), cam, bounds=(-110, 110, -5, 290, -50, 50), shadow_pad=(260, 130),
                  shadow_center=(0.0, BASE + 14)), cam


def build_bench():
    new_scene()
    wood = BoardMat(colors=("#a8713c", "#9a6634", "#b47c44"), width=10.0, axis=0, seed=2501)
    leg = BoardMat(colors=("#6f4a2c", "#614024"), width=6.0, axis=1, seed=2502)
    parts = [Prim(lambda x, y, z: sd_box(x, y - 26, z, 46.0, 3.5, 13.0, 1.5), wood),
             Prim(lambda x, y, z: sd_box(x, y - 48, z + 12, 46.0, 9.0, 2.5, 1.5), wood)]
    for sx in (-1.0, 1.0):
        parts.append(Prim(lambda x, y, z: sd_box(x, y - 12, z, 3.5, 12.0, 11.0, 1.0), leg, pos=(sx * 38.0, 0, 0)))
        parts.append(Prim(lambda x, y, z: sd_box(x, y - 40, z + 12, 3.0, 18.0, 2.5, 1.0), leg, pos=(sx * 38.0, 0, 0)))
    return U(*parts)


def render_bench():
    W, H = 130, 96
    cam = Cam(W, H, (W / 2, H - BASE - 8), tilt=HOUSE_TILT)
    return render(build_bench(), cam, bounds=(-56, 56, -5, 66, -24, 24), shadow_pad=(160, 80),
                  shadow_center=(0.0, BASE + 8)), cam


def build_crate():
    new_scene()
    wood = BoardMat(colors=("#8a6a48", "#7c5e3e", "#967650"), width=12.0, axis=1, seed=2601)
    cloth = NoiseMat("#3a56b8", "#4a6ad0", freq=0.05, bump=0.5, bump_freq=0.3)
    parts = [Prim(lambda x, y, z: sd_box(x, y - 22, z, 34.0, 22.0, 22.0, 2.0), wood),
             Prim(lambda x, y, z: sd_box(x - 44, y - 14, z + 4, 18.0, 14.0, 16.0, 2.0), wood),
             Prim(lambda x, y, z: sd_box(x, y - 45, z, 36.0, 2.0, 24.0, 1.5), cloth),
             Prim(lambda x, y, z: sd_box(x, y - 36, z - 23.0, 30.0, 9.0, 1.2, 1.0), cloth)]
    # Jam jars on top and a shuttered lantern.
    for i, fx in enumerate((-20.0, -2.0, 16.0)):
        parts.append(Prim(lambda x, y, z, fx=fx: sd_cyl(x - fx, y - 55, z - 6, 7.0, 8.0, 2.0),
                          Mat(color=("#4a58c8", "#6a48b8", "#4a58c8")[i], spec=0.9, shin=50.0)))
        parts.append(Prim(lambda x, y, z, fx=fx: sd_cyl(x - fx, y - 64.5, z - 6, 7.4, 1.8, 0.8), Mat(color="#f4efe2")))
    iron = MetalMat(color="#3a3c42", rust="#6b3a1f", rust_amt=0.3, seed=2603)
    parts.append(Prim(lambda x, y, z: sd_box(x + 44, y - 36, z + 4, 6.0, 8.0, 6.0, 1.0), iron))
    parts.append(Prim(lambda x, y, z: sd_cone(x + 44, y - 47, z + 4, 3.0, 8.0, 1.5), iron))
    return U(*parts)


def render_crate():
    W, H = 170, 110
    cam = Cam(W, H, (W / 2 + 6, H - BASE - 14), tilt=HOUSE_TILT)
    return render(build_crate(), cam, bounds=(-70, 44, -5, 76, -30, 30), shadow_pad=(200, 100),
                  shadow_center=(0.0, BASE + 14)), cam


PROPS = {
    "mailbox": lambda: render_mailbox(False),
    "mailbox_full": lambda: render_mailbox(True),
    "festival_arch": render_arch,
    "festival_table": render_table,
    "festival_pole": render_pole,
    "folk_bench": render_bench,
    "trader_crate": render_crate,
}


def _prop_task(name):
    t0 = time.time()
    res, _cam = PROPS[name]()
    paths = rb.write_building(res, PROP_OUT, name, glow=False)
    return "%-16s %5.1fs  %s" % (name, time.time() - t0, ", ".join(os.path.relpath(p, ROOT) for p in paths))


# =============================================================================
# Icons (flat, drawn 4x and scaled down)
# =============================================================================
def _icon(draw_fn, size=96):
    s = size * 4
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    draw_fn(d, s)
    return img.resize((size, size), Image.LANCZOS)


INK = (32, 20, 14, 255)


def _jam(d, s):
    d.rounded_rectangle((s * 0.24, s * 0.34, s * 0.76, s * 0.9), s * 0.1, fill=(74, 88, 200, 255), outline=INK, width=s // 28)
    d.rounded_rectangle((s * 0.3, s * 0.5, s * 0.7, s * 0.76), s * 0.04, fill=(246, 240, 222, 255), outline=INK, width=s // 40)
    d.ellipse((s * 0.42, s * 0.55, s * 0.58, s * 0.71), fill=(110, 124, 230, 255), outline=INK, width=s // 48)
    d.rounded_rectangle((s * 0.2, s * 0.16, s * 0.8, s * 0.36), s * 0.05, fill=(226, 72, 60, 255), outline=INK, width=s // 28)
    for i in range(4):
        x = s * (0.28 + i * 0.15)
        d.line((x, s * 0.2, x, s * 0.32), fill=(246, 240, 222, 255), width=s // 30)
    d.ellipse((s * 0.3, s * 0.4, s * 0.38, s * 0.5), fill=(160, 172, 250, 255))


def _scarf(d, s):
    stripes = [(226, 72, 60, 255), (246, 240, 222, 255)]
    d.rounded_rectangle((s * 0.14, s * 0.2, s * 0.86, s * 0.48), s * 0.12, fill=stripes[0], outline=INK, width=s // 28)
    for i in range(5):
        x0 = s * (0.2 + i * 0.13)
        d.rectangle((x0, s * 0.23, x0 + s * 0.06, s * 0.45), fill=stripes[1])
    d.rounded_rectangle((s * 0.52, s * 0.36, s * 0.76, s * 0.84), s * 0.05, fill=stripes[0], outline=INK, width=s // 28)
    for i in range(3):
        y0 = s * (0.46 + i * 0.12)
        d.rectangle((s * 0.545, y0, s * 0.735, y0 + s * 0.05), fill=stripes[1])
    for i in range(4):
        x = s * (0.55 + i * 0.06)
        d.line((x, s * 0.84, x, s * 0.93), fill=INK, width=s // 36)


def _ribbon(d, s):
    blue, light = (58, 110, 214, 255), (120, 170, 250, 255)
    d.polygon([(s * 0.36, s * 0.5), (s * 0.26, s * 0.94), (s * 0.4, s * 0.84), (s * 0.5, s * 0.94), (s * 0.5, s * 0.5)],
              fill=blue, outline=INK)
    d.polygon([(s * 0.64, s * 0.5), (s * 0.74, s * 0.94), (s * 0.6, s * 0.84), (s * 0.5, s * 0.94), (s * 0.5, s * 0.5)],
              fill=blue, outline=INK)
    pts = []
    for i in range(24):
        a = i * math.tau / 24
        r = s * (0.31 if i % 2 == 0 else 0.26)
        pts.append((s * 0.5 + math.cos(a) * r, s * 0.38 + math.sin(a) * r))
    d.polygon(pts, fill=blue, outline=INK)
    d.line(pts + [pts[0]], fill=INK, width=s // 32)
    d.ellipse((s * 0.31, s * 0.19, s * 0.69, s * 0.57), fill=light, outline=INK, width=s // 32)
    d.text((s * 0.44, s * 0.24), "1", fill=(246, 240, 222, 255), font=rb_font(int(s * 0.26)))


def _invitation(d, s):
    d.polygon([(s * 0.14, s * 0.3), (s * 0.86, s * 0.24), (s * 0.9, s * 0.74), (s * 0.18, s * 0.8)],
              fill=(232, 220, 190, 255), outline=INK)
    d.line([(s * 0.14, s * 0.3), (s * 0.86, s * 0.24), (s * 0.9, s * 0.74), (s * 0.18, s * 0.8), (s * 0.14, s * 0.3)], fill=INK, width=s // 30)
    d.line([(s * 0.14, s * 0.3), (s * 0.52, s * 0.56), (s * 0.86, s * 0.24)], fill=INK, width=s // 36)
    d.ellipse((s * 0.44, s * 0.48, s * 0.6, s * 0.64), fill=(226, 72, 60, 255), outline=INK, width=s // 40)
    d.ellipse((s * 0.2, s * 0.62, s * 0.3, s * 0.72), fill=(190, 170, 130, 255))


def rb_font(size):
    from PIL import ImageFont
    try:
        return ImageFont.truetype(rb.FONT_PATH, size)
    except Exception:
        return ImageFont.load_default()


ICONS = {"gift_blue_jam": _jam, "gift_scarf": _scarf, "gift_ribbon": _ribbon, "gift_invitation": _invitation}


def main(argv):
    want = [a for a in argv if not a.startswith("--")]

    def wanted(group, name):
        return not want or group in want or any(w in name for w in want if w not in ("folk", "props", "icons"))
    t0 = time.time()
    icons = [n for n in ICONS if wanted("icons", n)]
    if icons:
        os.makedirs(ICON_OUT, exist_ok=True)
        for n in icons:
            _icon(ICONS[n]).save(os.path.join(ICON_OUT, n + ".png"))
            print("wrote assets/sprites/folk/icons/%s.png" % n, flush=True)
    props = [n for n in PROPS if wanted("props", n)]
    if props:
        os.makedirs(PROP_OUT, exist_ok=True)
        import multiprocessing as mp
        with mp.get_context("fork").Pool(int(os.environ.get("RENDER_WORKERS", "3"))) as pool:
            for line in pool.imap_unordered(_prop_task, props):
                print(line, flush=True)
    folk = [n for n in FOLK if wanted("folk", n)]
    if folk:
        render_folk(folk)
    print("done in %.1fs" % (time.time() - t0))


if __name__ == "__main__":
    main(sys.argv[1:])
