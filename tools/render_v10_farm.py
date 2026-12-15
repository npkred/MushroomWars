#!/usr/bin/env python3
"""v0.10 FARM art: flower kinds, the well, the sprinkler, seed icons.

    python3 tools/render_v10_farm.py                 # everything
    python3 tools/render_v10_farm.py plants icons    # groups: plants icons well sprinkler
    python3 tools/render_v10_farm.py --preview DIR   # also writes contact sheets to DIR

Three existing tools are used as libraries, so the new art matches the old:
  * tools/render_props.py (the farm's G-buffer renderer): plants per kind and stage,
    same light, outline and anchor rule as the v0.6 plants.
  * tools/render_buildings.py (the SDF ray marcher of the buildings): the well and the
    sprinkler, with their `_shadow` layers (and `_lv2`, `_lv3`, `_ruin` for the sprinkler).
  * tools/make_ui_art.py (flat HUD / shop icons): seed icons and the Seed Catalog icon.

Outputs (2x art, shown at scale 0.5), all under assets/sprites/farm/:
  hd/plant_<kind>_<stage 1..5>_<variant 0..2>.png   kind = marigold sunflower thornrose moonbell
  hd/plant_gold_<kind>_<variant>.png                golden bloom of that kind
      The stem base (the CropSpot origin) is at (width / 2, height - 10), like the daisy's
      80x100 picture with its anchor at (40, 90). Sizes differ per kind (PLANT_SIZES).
  hd/seed_<kind>.png (96x96)                         HUD seed chip (also daisy)
  hd/up_seeds.png (192x192)                          shop icon of the Seed Catalog upgrade
  hd/well.png + well_shadow.png                      the well (bottom-centre anchor)
  hd/sprinkler.png, _lv2, _lv3, _ruin (+ _shadow)    the sprinkler building per level
  hd/sprinkler_head.png + _shadow                    the little pipe head at a watered field
  sprinkler.png                                      1x fallback (BuildingData.texture)
The sprinkler group prints where the nozzles are (world px from the node origin): keep
NOZZLES in scenes/farm/sprinkler/sprinkler.gd in sync with it.

Deterministic (fixed seeds). Needs: Python 3, numpy, scipy, pillow.
"""
import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_props as rp  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets/sprites/farm")
OUT_HD = os.path.join(OUT, "hd")
VARIANTS = 3
KINDS = ("marigold", "sunflower", "thornrose", "moonbell")
## Canvas per kind (2x px). The stem base sits at (w / 2, h - 10).
PLANT_SIZES = {"marigold": (80, 100), "sunflower": (100, 156), "thornrose": (92, 112), "moonbell": (92, 116)}

PAL = {
    "marigold": dict(petal=(250, 128, 14), dark=(196, 62, 6), light=(255, 196, 70), centre=(170, 70, 10),
                     stamen=(255, 214, 90), mat=dict(spec=0.3, shin=24, trans=0.5)),
    "sunflower": dict(petal=(252, 196, 24), dark=(222, 122, 8), light=(255, 236, 110), centre=(70, 40, 20),
                      stamen=(130, 84, 34), mat=dict(spec=0.3, shin=24, trans=0.55)),
    "thornrose": dict(petal=(222, 34, 112), dark=(110, 8, 52), light=(255, 120, 170), centre=(120, 10, 50),
                      stamen=(250, 208, 96), mat=dict(spec=0.4, shin=30, trans=0.45)),
    "moonbell": dict(petal=(186, 178, 250), dark=(104, 96, 204), light=(240, 244, 255), centre=(250, 250, 210),
                     stamen=(190, 255, 240), mat=dict(spec=0.5, shin=40, trans=0.7)),
}
GOLD = rp.FLOWER_COLOURS["gold"]
## Leaves, young leaves and stems per kind.
GREENS = {
    "marigold": ((70, 138, 44), (126, 190, 64), (92, 146, 52)),
    "sunflower": ((74, 142, 40), (128, 192, 60), (104, 152, 52)),
    "thornrose": ((34, 96, 46), (86, 150, 60), (96, 62, 44)),
    "moonbell": ((52, 128, 112), (112, 190, 168), (70, 140, 120)),
}
WRITTEN = []
PREVIEW_DIR = None


def save(img, rel):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, optimize=True)
    WRITTEN.append(path)
    print("wrote", os.path.relpath(path, ROOT), img.size)


def lin(c):
    return rp.lin(c)


def leaf_mats(kind):
    leaf, young, stem = GREENS[kind]
    return (rp.Mat(leaf, spec=0.28, shin=22, trans=0.55), rp.Mat(young, spec=0.3, shin=22, trans=0.6),
            rp.Mat(stem, spec=0.25, shin=20, trans=0.3))


# =============================================================================
# Flower heads
# =============================================================================

def _basis(facing):
    F = rp.unit(facing)
    e1 = rp.unit(np.cross(F, (0, 0, 1.0))) if abs(F[2]) < 0.99 else np.array((1.0, 0, 0))
    e2 = rp.unit(np.cross(F, e1))
    return F, e1, e2


def petal_rings(c, centre, facing, rings, pal, rng, golden=False, width=0.62, ruffle=0.35, cup=0.35, lift=0.22,
                ray=False):
    """Rings of petals around `centre` facing `facing`. rings: (count, length, beta, phase offset);
    beta = 0 lies flat in the flower's plane, pi/2 stands straight up along `facing`.
    ray = long narrow petals (sunflower) instead of round cupped ones."""
    centre = np.asarray(centre, float)
    F, e1, e2 = _basis(facing)
    m = rp.Mat(pal["petal"], **pal["mat"])
    back = lambda ctx: np.broadcast_to(lin(pal["petal"]) * (0.8 if golden else 1.15), ctx["U"].shape + (3,))
    phase = rng.uniform(0, 2 * math.pi)
    for ring, (count, L, beta, off) in enumerate(rings):
        for k in range(count):
            phi = phase + (k + off) * 2 * math.pi / count + rng.uniform(-0.12, 0.12)
            radial = math.cos(phi) * e1 + math.sin(phi) * e2
            d = rp.unit(math.cos(beta) * radial + math.sin(beta) * F)
            side = rp.unit(np.cross(F, radial))
            Lk = L * rng.uniform(0.92, 1.06)

            def fn(U, V, d=d, side=side, L=Lk, ring=ring, phi=phi):
                s = U
                t = V * 2 - 1
                if ray:
                    w = np.sin(math.pi * np.clip(s, 0, 1) ** 0.75) ** 0.9 * L * width
                else:
                    w = np.sqrt(np.clip(1 - ((s - 0.58) / 0.47) ** 2, 0, 1))
                    w = np.maximum(w, 0.3 * np.clip(s / 0.16, 0, 1)) * L * width
                a = s * L
                b = t * w
                rf = ruffle * np.sin(t * 7.0 + phi * 3) * s ** 2 * (1.0 if ring == 0 else 0.5)
                up = cup * (b * b) / L + lift * a * a / L + rf
                P = centre + a[..., None] * d + b[..., None] * side + up[..., None] * F
                return P, w > 0.04
            c.surface(fn, m, tex=rp.petal_tex(pal, golden, seed=int(phi * 100) % 97), back_tex=back)


def marigold_head(c, centre, facing, radius, pal, rng, golden=False):
    """A ruffled pom-pom: three tight rings of short broad petals."""
    rings = [(9, radius, 0.25, 0.0), (8, radius * 0.78, 0.7, 0.5), (6, radius * 0.5, 1.1, 0.25)]
    petal_rings(c, centre, facing, rings, pal, rng, golden, width=0.7, ruffle=0.9, cup=0.25, lift=0.3)
    F = rp.unit(facing)
    cm = rp.Mat(pal["centre"], spec=0.5 if not golden else 1.2, shin=40, metal=1.0 if golden else 0.0)
    c.ellipsoid(tuple(np.asarray(centre, float) + F * radius * 0.3), (radius * 0.22, radius * 0.2, radius * 0.2), cm)


def sunflower_head(c, centre, facing, radius, pal, rng, golden=False):
    """Long ray petals around a big seed disc."""
    centre = np.asarray(centre, float)
    F = rp.unit(facing)
    rings = [(15, radius, 0.12, 0.0), (13, radius * 0.86, 0.32, 0.5)]
    petal_rings(c, centre, facing, rings, pal, rng, golden, width=0.2, ruffle=0.12, cup=0.5, lift=0.12, ray=True)
    disc_r = radius * 0.5
    dark, mid, core = lin(pal["centre"]), lin(pal["stamen"]), lin((120, 130, 40) if not golden else (255, 226, 120))

    def tex(ctx):
        u, v = ctx["u"], ctx["v"]
        rr = np.sqrt(u * u + v * v)
        ang = np.arctan2(v, u)
        dots = np.cos(ang * 13 + rr * 15.0) * np.cos(ang * -8 + rr * 15.0)
        col = rp.mix(dark, mid, np.clip(dots * 0.5 + 0.35, 0, 1) * rp.smoothstep(0.15, 0.5, rr))
        return rp.mix(col, core, (1 - rp.smoothstep(0.0, 0.34, rr)) * 0.7)

    def bump(ctx):
        u, v = ctx["u"], ctx["v"]
        rr = np.sqrt(u * u + v * v)
        ang = np.arctan2(v, u)
        return (np.cos(ang * 13 + rr * 15.0) * np.cos(ang * -8 + rr * 15.0)) * 0.35 * ctx["w"]
    dm = rp.Mat(pal["centre"], spec=0.25 if not golden else 1.2, shin=20, metal=1.0 if golden else 0.0)
    c.ellipsoid(tuple(centre + F * radius * 0.16), (disc_r, disc_r * (0.72 + 0.28 * abs(F[2])), radius * 0.2), dm,
                tex=tex, bump=bump)


def rose_head(c, centre, facing, radius, pal, rng, golden=False):
    """Layered, cupped petals spiralling into a tight heart."""
    rings = [(6, radius, 0.38, 0.0), (5, radius * 0.82, 0.8, 0.5), (4, radius * 0.62, 1.12, 0.2),
             (3, radius * 0.44, 1.38, 0.6)]
    petal_rings(c, centre, facing, rings, pal, rng, golden, width=0.78, ruffle=0.3, cup=0.6, lift=0.34)
    F = rp.unit(facing)
    cm = rp.Mat(pal["dark"], spec=0.4 if not golden else 1.2, shin=30, metal=1.0 if golden else 0.0)
    c.ellipsoid(tuple(np.asarray(centre, float) + F * radius * 0.42), (radius * 0.2, radius * 0.24, radius * 0.2), cm)


def bell(c, top, axis, L, R, pal, rng, golden=False, glow=0.0):
    """A hanging bell: a sheet of revolution around `axis` (pointing down), scalloped rim."""
    top = np.asarray(top, float)
    A = rp.unit(axis)
    e1 = rp.unit(np.cross(A, (0, 0, 1.0)))
    e2 = rp.unit(np.cross(A, e1))
    kw = dict(pal["mat"])
    if glow > 0 and not golden:
        kw["emit"] = lin(pal["light"]) * glow
    m = rp.Mat(pal["petal"], **kw)
    petal, dark, light = lin(pal["petal"]), lin(pal["dark"]), lin(pal["light"])
    ph = rng.uniform(0, 2 * math.pi)

    def fn(U, V):
        ang = V * 2 * math.pi + ph
        lobes = 0.5 + 0.5 * np.cos(ang * 5)
        s = U * (0.84 + 0.16 * lobes)
        r = R * (0.2 + 0.8 * np.sin(np.clip(s, 0, 1) * math.pi / 2) ** 0.7) + R * 0.4 * rp.smoothstep(0.72, 1.0, s)
        P = top + (s * L)[..., None] * A + (r * np.cos(ang))[..., None] * e1 + (r * np.sin(ang))[..., None] * e2
        return P, np.ones(U.shape, bool)

    def tex(ctx):
        s = ctx["U"]
        ang = ctx["V"] * 2 * math.pi
        col = rp.mix(dark, petal, rp.smoothstep(0.0, 0.35, s))
        col = rp.mix(col, light, rp.smoothstep(0.55, 1.0, s) * 0.8)
        veins = np.clip(np.cos(ang * 10) - 0.8, 0, 1) * 3.0
        return col * (1 - 0.12 * veins)[..., None]
    inside = lambda ctx: np.broadcast_to(mix_in, ctx["U"].shape + (3,))
    mix_in = (dark * 0.7 + petal * 0.3) if not golden else petal * 0.7
    c.surface(fn, m, tex=tex, back_tex=inside)
    # little green cap + the clapper peeking out
    c.ellipsoid(tuple(top + A * 0.6), (R * 0.42, R * 0.34, R * 0.4), rp.Mat((84, 150, 110), spec=0.3))
    sm = rp.Mat(pal["stamen"], spec=0.8, shin=40, metal=0.7 if golden else 0.0,
                emit=None if golden else lin(pal["stamen"]) * (0.25 + glow))
    c.sphere(tuple(top + A * L * 0.98 + np.array((0, 0, 1.0))), R * 0.24 + 0.3, sm)


def seeds(c, ax, ay, rng, variant, kind):
    """Stage 1: a poked hole with this kind's seeds around it."""
    c.ellipsoid((ax, ay - 2.6, 0.0), (4.2, 2.0, 0.3), rp.Mat((26, 17, 12), spec=0.0))
    c.ellipsoid((ax, ay - 1.8, 0.2), (3.2, 1.1, 0.3), rp.Mat((60, 40, 28), spec=0.0))
    looks = {
        # colour, tip colour, radii, emit
        "marigold": ((52, 40, 34), (224, 196, 150), (4.2, 1.1, 1.0), None),
        "sunflower": ((60, 56, 60), (232, 228, 214), (4.2, 2.6, 2.0), None),
        "thornrose": ((150, 44, 40), (214, 110, 70), (2.6, 2.3, 2.1), None),
        "moonbell": ((190, 204, 240), (240, 248, 255), (2.4, 2.2, 2.0), lin((120, 150, 255)) * 0.35),
    }
    col, tip, radii, emit = looks[kind]
    seed_m = rp.Mat(col, spec=0.5, shin=34, emit=emit)
    spots = [(-8.0, -3.5, 0.4), (7.0, -1.6, -0.5), (-1.5, 2.4, 0.9)]
    for dx, dy, rot in spots[: 2 + variant % 2]:
        if kind == "sunflower":
            tex = lambda ctx: rp.mix(seed_m.col, lin(tip), (np.cos(ctx["v"] * 7.0) > 0.2) * 0.9)
        else:
            tex = lambda ctx: rp.mix(seed_m.col, lin(tip), np.clip(ctx["u"] * 0.6 + 0.25, 0, 1))
        c.ellipsoid((ax + dx + rng.uniform(-1, 1), ay + dy, 2.0), radii, seed_m, rot=rot + rng.uniform(-0.3, 0.3), tex=tex)
    for _ in range(4):
        a = rng.uniform(0, 2 * math.pi)
        c.ellipsoid((ax + math.cos(a) * 9, ay - 2 + math.sin(a) * 3.5, 1.0), (1.4, 1.0, 1.0), rp.Mat((88, 62, 44), spec=0.05))
    c.shadow_blob(ax, ay - 1, 9, 3, alpha=0.15)
    return c.render(outline=1.2, inner=0.0, shadow_len=4, outline_col=(40, 26, 16))


def thorns(c, pts, rng, every=2, size=3.4):
    """Little spikes sticking out of a cane."""
    tm = rp.Mat((150, 60, 44), spec=0.4, shin=30)
    pts = np.asarray(pts, float)
    for i in range(1, len(pts) - 1, every):
        d = pts[i + 1] - pts[i - 1]
        nrm = rp.unit((-d[1], d[0], 0.0)) * (1 if (i // every) % 2 == 0 else -1)
        p = pts[i] + np.array((0, 0, 1.0))
        q = p + nrm * size + np.array((0, -size * 0.35, 0.6))
        c.tube([p, q], [1.15, 0.15], tm)


# =============================================================================
# Plants
# =============================================================================

def plant_canvas(kind):
    w, h = PLANT_SIZES[kind]
    return rp.Canvas(w, h, ss=4), w / 2.0, h - 10.0


def render_plant(kind, stage, variant, golden=False):
    """stage 1..5 = SEEDED, SPROUT, GROWING, BUDDING, BLOOMING."""
    rng = np.random.default_rng(7000 + 1000 * stage + 17 * variant + 131 * KINDS.index(kind) + (5000 if golden else 0))
    pal = GOLD if golden else PAL[kind]
    c, ax, ay = plant_canvas(kind)
    base = np.array((ax, ay - 2.0, 4.0))
    if stage == 1:
        return seeds(c, ax, ay, rng, variant, kind)
    fn = {"marigold": _marigold, "sunflower": _sunflower, "thornrose": _thornrose, "moonbell": _moonbell}[kind]
    img = fn(c, base, ax, ay, stage, variant, rng, pal, golden)
    if golden:
        img = rp.add_glints(img, rng, 4)
    return img


def _sprout(c, base, rng, variant, kind, height=13.0, leaf_len=9.5, leaf_w=4.4, shape="oval"):
    LEAF, YOUNG, STEM = leaf_mats(kind)
    top = base + np.array((rng.uniform(-2, 2), -height - variant * 1.5, 2))
    pts = rp.bezier(base, base + np.array((rng.uniform(-3, 3), -height * 0.6, 1)), top, 6)
    rp.stem(c, pts, 1.3, 1.0, STEM.but(col=tuple(int(v * 1.25) for v in GREENS[kind][2])))
    for side in (-1, 1):
        a = -math.pi / 2 + side * rng.uniform(0.95, 1.25)
        rp.leaf(c, top, rp.dir3(a, 0.35), (0, -0.7, 0.7), leaf_len * rng.uniform(0.9, 1.1), leaf_w, YOUNG, shape=shape,
                fold=0.15, droop=0.05, seed=side + 3)
    rp.leaf(c, top + np.array((0, 0, 1)), rp.dir3(-math.pi / 2 + 0.25, 0.5), (0, -0.4, 0.9), 4.5, 1.8, LEAF, shape="lance", fold=0.3)
    return top


def _marigold(c, base, ax, ay, stage, variant, rng, pal, golden):
    LEAF, YOUNG, STEM = leaf_mats("marigold")
    if stage == 2:
        _sprout(c, base, rng, variant, "marigold", height=11.0, leaf_len=8.5, leaf_w=2.6, shape="lance")
        c.shadow_blob(ax + 2, ay - 1, 10, 3.5, alpha=0.25)
        return c.render(outline=1.6, inner=0.6, inner_alpha=0.35, shadow_len=10)
    # a low, feathery bush
    rp.rosette(c, base, rng, 9 + variant % 2, 13, 18, 3.0, 4.2, mat=LEAF, serr=0.75, droop=0.3)
    if stage == 3:
        for k in range(3):
            a = -math.pi / 2 + (k - 1) * 0.5 + rng.uniform(-0.15, 0.15)
            rp.leaf(c, base + np.array((0, -4, 3)), rp.dir3(a, 0.5), (0, -0.6, 0.8), rng.uniform(15, 20), 3.6,
                    YOUNG.but(col=(100, 170, 56)), serr=0.75, teeth=7, droop=0.1, seed=k)
        c.shadow_blob(ax + 2, ay - 1, 15, 5, alpha=0.3)
        return c.render(outline=1.6, inner=0.7, inner_alpha=0.35, shadow_len=14)
    n = 4 if variant != 1 else 3
    xs = [-18, -6, 8, 19][:n] if n == 4 else [-14, 0, 14]
    hs = list(rng.permutation([24, 36, 29, 40][:n]))
    order = np.argsort([-h for h in hs])
    for k in order:
        hx = xs[k] + rng.uniform(-2, 2)
        hh = hs[k] * (0.86 if stage == 4 else 1.0) + rng.uniform(-2, 2)
        top = base + np.array((hx, -hh, 6 + (0 if hh < 34 else -3) + k))
        pts = rp.bezier(base + np.array((hx * 0.15, 0, 0)), base + np.array((hx * 0.5 + rng.uniform(-2, 2), -hh * 0.55, 4)), top, 7)
        rp.stem(c, pts, 1.35, 1.0, STEM)
        i = len(pts) // 2
        sgn = 1 if hx > 0 else -1
        rp.leaf(c, pts[i], rp.dir3(-math.pi / 2 + sgn * rng.uniform(0.8, 1.2), 0.35), (0, -0.7, 0.7), rng.uniform(8, 11), 2.8,
                LEAF.but(col=(82, 150, 50)), serr=0.7, teeth=6, droop=0.25, seed=int(k))
        d = rp.unit(top - pts[-3])
        if stage == 4:
            rp.bud(c, top, d, 4.6 + rng.uniform(-0.3, 0.5), pal, rng, golden=golden, opening=0.2 + 0.12 * k)
        else:
            facing = (hx / 30.0 + rng.uniform(-0.12, 0.12), -0.7 + rng.uniform(-0.1, 0.1), 0.72)
            c.ellipsoid(tuple(top - rp.unit(facing) * 1.6), (3.0, 2.6, 2.4), rp.Mat((70, 130, 46), spec=0.2))
            marigold_head(c, top, facing, 9.6 + rng.uniform(-0.6, 0.8), pal, rng, golden=golden)
    c.shadow_blob(ax + 3, ay - 1, 19, 6, alpha=0.32)
    return c.render(outline=1.7, inner=0.7, inner_alpha=0.35, shadow_len=20)


def _sunflower(c, base, ax, ay, stage, variant, rng, pal, golden):
    LEAF, YOUNG, STEM = leaf_mats("sunflower")
    if stage == 2:
        _sprout(c, base, rng, variant, "sunflower", height=16.0, leaf_len=12.0, leaf_w=6.0)
        c.shadow_blob(ax + 2, ay - 1, 12, 4, alpha=0.25)
        return c.render(outline=1.6, inner=0.6, inner_alpha=0.35, shadow_len=12)
    height = {3: 52.0, 4: 92.0, 5: 112.0}[stage] + variant * 3.0
    lean = rng.uniform(-5, 5)
    top = base + np.array((lean, -height, 5))
    mid = base + np.array((lean * 0.2 + rng.uniform(-3, 3), -height * 0.5, 4))
    pts = rp.bezier(base, mid, top, 12)
    # big heart-shaped leaves up the stalk (drawn first: the stalk runs in front)
    n_leaves = {3: 4, 4: 6, 5: 7}[stage]
    for j in range(n_leaves):
        h = 0.14 + 0.66 * j / max(1, n_leaves - 1)
        p = pts[int(h * (len(pts) - 1))]
        sgn = -1 if j % 2 == 0 else 1
        L = rng.uniform(19, 24) * (1.08 - 0.42 * h) * (0.8 if stage == 3 else 1.0)
        rp.leaf(c, p + np.array((0, 0, -1 if j % 3 == 0 else 2)), rp.dir3(-math.pi / 2 + sgn * rng.uniform(1.0, 1.4), 0.3),
                (0, -0.75, 0.66), L, L * 0.36, LEAF.but(col=tuple(np.asarray(GREENS["sunflower"][0]) * rng.uniform(0.9, 1.1))),
                shape="oval", serr=0.12, teeth=9, droop=0.3, fold=0.2, seed=j + 7 * variant)
    rp.stem(c, pts, 2.6, 1.9, STEM)
    if stage == 3:
        for side in (-1, 1):
            rp.leaf(c, top, rp.dir3(-math.pi / 2 + side * 0.6, 0.45), (0, -0.6, 0.8), 11, 4.2, YOUNG, shape="oval", fold=0.25, seed=side + 2)
        c.shadow_blob(ax + 3, ay - 1, 17, 5.5, alpha=0.3)
        return c.render(outline=1.7, inner=0.7, inner_alpha=0.35, shadow_len=18)
    facing = rp.unit((-0.18 + lean / 40.0, -0.38, 0.9))
    head = top + np.array((0, -2, 5))
    if stage == 4:
        # a fat green bud wrapped in pointed bracts, a little yellow showing
        for k in range(9):
            a = k * 2 * math.pi / 9 + rng.uniform(-0.1, 0.1)
            rp.leaf(c, head + np.array((0, 3, -2)), rp.unit((math.cos(a) * 0.9, math.sin(a) * 0.9 - 0.2, 0.45)), (0, -0.5, 0.85), 12, 3.4,
                    YOUNG.but(col=(96, 160, 52)), shape="lance", fold=0.3, seed=k)
        c.ellipsoid(tuple(head), (8.5, 8.0, 7.0), rp.Mat((92, 150, 48), spec=0.3, shin=24),
                    tex=lambda ctx: rp.mix(lin((92, 150, 48)), lin(pal["petal"]), rp.smoothstep(0.35, 0.0, np.sqrt(ctx["u"] ** 2 + (ctx["v"] + 0.25) ** 2))),
                    bump=lambda ctx: np.cos(np.arctan2(ctx["v"], ctx["u"]) * 7) * 0.3 * ctx["w"])
    else:
        # green bracts behind the head
        for k in range(10):
            a = k * 2 * math.pi / 10
            rp.leaf(c, head - facing * 3.0, rp.unit((math.cos(a), math.sin(a), -0.1)), facing, 13, 3.4,
                    LEAF.but(col=(70, 130, 44)), shape="lance", fold=0.15, seed=k)
        sunflower_head(c, head, facing, 21.0 + rng.uniform(-0.8, 1.0), pal, rng, golden=golden)
        if variant == 2:  # a side bud
            p = pts[7] + np.array((15, -8, 5))
            rp.stem(c, rp.bezier(pts[6], pts[6] + np.array((9, -1, 3)), p, 5), 1.3, 1.0, STEM)
            rp.bud(c, p, rp.unit((0.5, -1, 0.2)), 4.6, pal, rng, golden=golden, opening=0.3)
    c.shadow_blob(ax + 4, ay - 1, 21, 6.5, alpha=0.34)
    return c.render(outline=1.7, inner=0.7, inner_alpha=0.35, shadow_len=26)


def _thornrose(c, base, ax, ay, stage, variant, rng, pal, golden):
    LEAF, YOUNG, STEM = leaf_mats("thornrose")
    cane = rp.Mat((104, 66, 46), spec=0.3, shin=22)
    if stage == 2:
        top = _sprout(c, base, rng, variant, "thornrose", height=13.0, leaf_len=8.0, leaf_w=3.6)
        pts = rp.bezier(base, (base + top) / 2, top, 5)
        thorns(c, pts, rng, every=1, size=2.4)
        c.shadow_blob(ax + 2, ay - 1, 10, 3.5, alpha=0.25)
        return c.render(outline=1.6, inner=0.6, inner_alpha=0.35, shadow_len=10)
    n = {3: 3, 4: 3, 5: 3}[stage]
    xs = [-17, 1, 18]
    hs = list(rng.permutation({3: [26, 38, 31], 4: [38, 52, 44], 5: [42, 60, 50]}[stage]))
    order = np.argsort([-h for h in hs])
    for k in order[:n]:
        hx = xs[k] + rng.uniform(-2.5, 2.5)
        hh = hs[k] + rng.uniform(-2, 2)
        top = base + np.array((hx, -hh, 6 + (0 if hh < 48 else -4) + k))
        bow = base + np.array((hx * 0.2 + rng.uniform(-5, 5), -hh * 0.6, 4))
        pts = rp.bezier(base + np.array((hx * 0.12, 0, 0)), bow, top, 9)
        rp.stem(c, pts, 1.7, 1.15, cane)
        thorns(c, pts, rng, every=2, size=3.6)
        # leaflets in threes
        for j, h in enumerate((0.3, 0.55, 0.8)):
            i = int(h * (len(pts) - 1))
            sgn = 1 if (hx > 0) ^ (j % 2 == 1) else -1
            for off in (-0.35, 0.0, 0.35):
                rp.leaf(c, pts[i] + np.array((0, 0, 1.5)), rp.dir3(-math.pi / 2 + sgn * rng.uniform(0.95, 1.2) + off, 0.35), (0, -0.7, 0.7),
                        rng.uniform(6.5, 8.5) * (1.0 if off == 0.0 else 0.8), 3.0, LEAF.but(col=tuple(np.asarray(GREENS["thornrose"][0]) * rng.uniform(0.9, 1.25))),
                        shape="oval", serr=0.45, teeth=7, droop=0.2, seed=j + int(k))
        d = rp.unit(top - pts[-3])
        if stage == 3:
            rp.leaf(c, top, d, (0, -0.6, 0.8), 7.5, 2.8, YOUNG.but(col=(140, 96, 70)), shape="lance", fold=0.3)
        elif stage == 4:
            rp.bud(c, top, d, 5.0 + rng.uniform(-0.3, 0.5), pal, rng, golden=golden, opening=0.12 + 0.14 * k)
        else:
            facing = (hx / 28.0 + rng.uniform(-0.12, 0.12), -0.62 + rng.uniform(-0.1, 0.1), 0.78)
            for q in range(5):  # sepals
                a = q * 2 * math.pi / 5
                rp.leaf(c, top - rp.unit(facing) * 1.5, rp.unit((math.cos(a), math.sin(a) + 0.5, 0.0)), facing, 6.5, 2.2,
                        LEAF.but(col=(48, 110, 50)), shape="lance", fold=0.2, seed=q)
            rose_head(c, top, facing, 11.0 + rng.uniform(-0.6, 0.8), pal, rng, golden=golden)
    c.shadow_blob(ax + 3, ay - 1, 20, 6, alpha=0.32)
    return c.render(outline=1.7, inner=0.7, inner_alpha=0.35, shadow_len=20)


def _moonbell(c, base, ax, ay, stage, variant, rng, pal, golden):
    LEAF, YOUNG, STEM = leaf_mats("moonbell")
    if stage == 2:
        top = base + np.array((rng.uniform(-2, 2), -14 - variant * 1.5, 2))
        rp.stem(c, rp.bezier(base, base + np.array((rng.uniform(-3, 3), -8, 1)), top, 6), 1.3, 1.0, STEM)
        # one rolled leaf unfurling, like lily of the valley
        rp.leaf(c, base + np.array((0, -3, 3)), rp.dir3(-math.pi / 2 + 0.12, 0.3), (0.3, -0.5, 0.8), 17 + variant, 4.6, YOUNG, shape="lance",
                fold=0.9, curl=0.5, seed=3)
        rp.leaf(c, base + np.array((0, -2, 1)), rp.dir3(-math.pi / 2 - 0.5, 0.3), (-0.3, -0.5, 0.8), 11, 3.6, LEAF, shape="lance", fold=0.6, seed=4)
        c.shadow_blob(ax + 2, ay - 1, 10, 3.5, alpha=0.25)
        return c.render(outline=1.6, inner=0.6, inner_alpha=0.35, shadow_len=10)
    # broad upright blades
    blades = {3: 4, 4: 4, 5: 5}[stage]
    angs = np.linspace(-0.85, 0.85, blades) + rng.uniform(-0.1, 0.1, blades)
    for i, a in enumerate(angs):
        L = rng.uniform(30, 38) * (0.78 if stage == 3 else 1.0) * (1.0 - 0.18 * abs(a))
        rp.leaf(c, base + np.array((a * 6, 0, i % 2 * 2.0)), rp.dir3(-math.pi / 2 + a, 0.25), (a * 0.4, -0.55, 0.8), L, L * 0.2,
                LEAF.but(col=tuple(np.asarray(GREENS["moonbell"][0]) * rng.uniform(0.9, 1.15))), shape="lance", fold=0.35, droop=0.12,
                seed=i + 3 * variant)
    if stage == 3:
        c.shadow_blob(ax + 2, ay - 1, 15, 5, alpha=0.3)
        return c.render(outline=1.6, inner=0.7, inner_alpha=0.35, shadow_len=14)
    stalks = [(-1, 62.0), (1, 50.0)] if variant != 1 else [(1, 62.0), (-1, 48.0)]
    glow = 0.0 if stage == 4 else 0.45
    for si, (sgn, hh) in enumerate(stalks):
        hh *= 0.86 if stage == 4 else 1.0
        tip = base + np.array((sgn * (24 + rng.uniform(-2, 2)), -hh * 0.72, 8 + si * 2))
        ctrl = base + np.array((sgn * 2.0, -hh * 1.25, 6))
        pts = rp.bezier(base + np.array((sgn * 2.0, 0, 2)), ctrl, tip, 12)
        rp.stem(c, pts, 1.4, 0.8, STEM)
        n_b = 3 if si == 0 else 2
        for b in range(n_b):
            i = len(pts) - 1 - b * 2 - (0 if b == 0 else 1)
            p = pts[max(4, i)]
            hang = p + np.array((sgn * 1.5, 4.5 + b * 0.5, 2.5))
            c.tube([p, hang], [0.7, 0.6], STEM)
            size = (5.4 if stage == 5 else 3.2) * (1.0 - 0.08 * b)
            axis = (sgn * 0.22 + rng.uniform(-0.08, 0.08), 1.0, 0.25)
            if stage == 4:
                c.ellipsoid(tuple(hang + np.array((0, size * 0.9, 0))), (size * 0.7, size, size * 0.7),
                            rp.Mat(pal["petal"], spec=0.4, shin=30, trans=0.4),
                            tex=lambda ctx: rp.mix(lin((120, 180, 150)), lin(pal["petal"]), rp.smoothstep(-0.6, 0.5, ctx["v"])))
            else:
                bell(c, hang, axis, size * 2.1, size, pal, rng, golden=golden, glow=glow)
    c.shadow_blob(ax + 3, ay - 1, 20, 6, alpha=0.32)
    return c.render(outline=1.7, inner=0.7, inner_alpha=0.35, shadow_len=20)


def build_plants():
    made = {}
    for kind in KINDS:
        for stage in range(1, 6):
            for v in range(VARIANTS):
                img = render_plant(kind, stage, v)
                assert img.size == PLANT_SIZES[kind], (kind, img.size)
                save(img, f"hd/plant_{kind}_{stage}_{v}.png")
                made[(kind, stage, v)] = img
        for v in range(VARIANTS):
            img = render_plant(kind, 5, v, golden=True)
            save(img, f"hd/plant_gold_{kind}_{v}.png")
            made[(kind, 6, v)] = img
    if PREVIEW_DIR:
        cell_w, cell_h = 104, 160
        sheet = Image.new("RGBA", (cell_w * 6 * 2, cell_h * len(KINDS) * 2 // 2 * 2), (86, 120, 60, 255))
        sheet = Image.new("RGBA", (cell_w * 18, cell_h * len(KINDS)), (86, 120, 60, 255))
        for r, kind in enumerate(KINDS):
            for stage in range(1, 7):
                for v in range(VARIANTS):
                    img = made[(kind, stage, v)]
                    x = ((stage - 1) * VARIANTS + v) * cell_w + (cell_w - img.width) // 2
                    y = r * cell_h + cell_h - img.height - 2
                    sheet.alpha_composite(img, (x, y))
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        sheet = sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST)
        sheet.save(os.path.join(PREVIEW_DIR, "plants.png"))
        print("preview", os.path.join(PREVIEW_DIR, "plants.png"))


# =============================================================================
# Icons (flat HUD / shop style of tools/make_ui_art.py)
# =============================================================================

def _ui():
    import make_ui_art as mu
    mu.OUT = OUT_HD
    return mu


def _icon_stem(mu, ic, x=50.0, top=52.0, col="#3f9a35", leaf="#56b847"):
    ic.part(mu._rect(x - 3, top, x + 3, 96, 2), col, bevel=2, gloss=0.4)
    ic.part(mu._poly([(x, 80), (x - 22, 68), (x - 24, 76), (x - 6, 86)]), leaf, bevel=2.5, gloss=0.4)
    ic.part(mu._poly([(x, 72), (x + 22, 60), (x + 24, 68), (x + 6, 78)]), leaf, bevel=2.5, gloss=0.4)


def seed_icon(kind, size=96):
    """One flower head per kind on a short stem: the HUD seed chip."""
    mu = _ui()
    ic = mu.Icon(size)
    cx, cy = 50.0, 38.0
    if kind == "daisy":
        _icon_stem(mu, ic)
        for k in range(6):
            a = math.radians(k * 60 - 90)
            ic.part(mu._ellipse(cx + 19 * math.cos(a), cy + 19 * math.sin(a), 14.5, 14.5), "#e8322a", bevel=4, gloss=0.6)
        ic.part(mu._ellipse(cx, cy, 12, 12), "#ffd23a", bevel=4, gloss=0.8)
    elif kind == "marigold":
        _icon_stem(mu, ic)
        for ring, (r, n, col, pr) in enumerate(((25, 11, "#d2500a", 9.5), (17, 9, "#f07a10", 9.0), (9, 6, "#ffa51e", 8.0))):
            for k in range(n):
                a = math.radians(k * 360.0 / n + ring * 17)
                ic.part(mu._ellipse(cx + r * math.cos(a), cy + r * math.sin(a), pr, pr), col, bevel=3, gloss=0.5)
        ic.part(mu._ellipse(cx, cy, 7, 7), "#ffc846", bevel=3, gloss=0.7)
    elif kind == "sunflower":
        _icon_stem(mu, ic, col="#4a8f2c", leaf="#6ab03c")
        for k in range(14):
            a = math.radians(k * 360.0 / 14)
            tip = (cx + 35 * math.cos(a), cy + 35 * math.sin(a))
            l = (cx + 16 * math.cos(a - 0.36), cy + 16 * math.sin(a - 0.36))
            r = (cx + 16 * math.cos(a + 0.36), cy + 16 * math.sin(a + 0.36))
            ic.part(mu._poly([l, tip, r]), "#fcc418" if k % 2 == 0 else "#f0a80c", bevel=2.5, gloss=0.5)
        ic.part(mu._ellipse(cx, cy, 18, 18), "#5a341a", bevel=6, gloss=0.5)
        ic.part(mu._ellipse(cx, cy, 10, 10), "#7a4a22", bevel=3, gloss=0.4)
    elif kind == "thornrose":
        _icon_stem(mu, ic, col="#5a3a2a", leaf="#2f7a3a")
        for x, y, dx in ((47, 70, -9), (53, 62, 9), (47, 88, -9)):
            ic.part(mu._poly([(x, y - 4), (x + dx, y), (x, y + 4)]), "#3a2418", bevel=1.2, gloss=0.3)
        ic.part(mu._ellipse(cx, cy, 30, 28), "#a80f52", bevel=7, gloss=0.5)
        ic.part(mu._ellipse(cx - 9, cy + 6, 19, 18), "#de2270", bevel=5, gloss=0.6)
        ic.part(mu._ellipse(cx + 10, cy + 3, 18, 19), "#f04a8a", bevel=5, gloss=0.6)
        ic.part(mu._ellipse(cx + 1, cy - 8, 15, 13), "#de2270", bevel=4, gloss=0.6)
        ic.part(mu._ellipse(cx + 1, cy - 2, 8, 7), "#ff8ab4", bevel=3, gloss=0.7)
        ic.part(mu._ellipse(cx + 1, cy - 2, 3.5, 3), "#a80f52", bevel=1.5, gloss=0.3)
    else:  # moonbell
        ic.part(mu._poly([(36, 96), (40, 40), (58, 16), (66, 18), (48, 44), (44, 96)]), "#468c78", bevel=2.5, gloss=0.4)
        ic.part(mu._poly([(40, 84), (16, 74), (16, 82), (36, 92)]), "#70be9e", bevel=2.5, gloss=0.4)
        ic.part(mu._ellipse(63, 86, 5, 6), "#fff6c0", bevel=2.5, gloss=0.9)
        ic.part(mu._poly([(40, 62), (86, 62), (94, 82), (82, 76), (74, 86), (63, 76), (52, 86), (44, 76), (32, 82)]), "#8f88e6", bevel=4, gloss=0.6)
        ic.part(mu._ellipse(63, 46, 23, 26), "#b4aef6", bevel=9, gloss=0.8)
        ic.part(mu._rect(40, 46, 86, 66, 3), "#b4aef6", bevel=6, gloss=0.5)
        ic.part(mu._ellipse(20, 24, 12, 12), "#fff1a8", bevel=4, gloss=0.8)
        ic.part(mu._ellipse(26, 20, 10, 10), (0.0, 0.0, 0.0), flat=True)
        ic.alpha[ic.mask(mu._ellipse(26, 20, 10, 10)) > 0.5] = 0.0
        ic.highlight(mu._rect(48, 30, 56, 60, 4), 0.4, 1.5)
    return ic


def up_seeds_icon(size=192):
    """Seed Catalog (shop): a seed packet with a flower on it, loose seeds beside it."""
    mu = _ui()
    ic = mu.Icon(size)
    ic.part(mu._poly(mu._rot([(22, 20), (72, 20), (76, 92), (18, 92)], -7)), "#f2e2c0", bevel=5, gloss=0.3)
    ic.part(mu._poly(mu._rot([(20, 12), (74, 12), (73, 26), (21, 26)], -7)), "#d6453a", bevel=3, gloss=0.4)
    fx, fy = 45.0, 58.0
    for k in range(6):
        a = math.radians(k * 60 - 90)
        ic.part(mu._ellipse(fx + 12 * math.cos(a), fy + 12 * math.sin(a), 9, 9), "#f07a10" if k % 2 else "#de2270", bevel=3, gloss=0.6)
    ic.part(mu._ellipse(fx, fy, 7.5, 7.5), "#ffd23a", bevel=3, gloss=0.8)
    for x, y, d in ((84, 50, 20), (90, 66, -30), (80, 80, 50), (92, 86, 10)):
        ic.part(mu._poly(mu._rot([(x - 5, y), (x, y - 3.2), (x + 5, y), (x, y + 3.2)], d, x, y)), "#8a5a2a", bevel=1.5, gloss=0.5)
    ic.part(mu._poly([(80, 34), (88, 18), (92, 22), (84, 38)]), "#56b847", bevel=2, gloss=0.4)
    ic.part(mu._poly([(82, 36), (74, 24), (70, 28), (80, 40)]), "#3f9a35", bevel=2, gloss=0.4)
    ic.highlight(mu._rect(26, 30, 34, 84, 3), 0.3, 1.5)
    return ic


def build_icons():
    made = []
    for kind in ("daisy",) + KINDS:
        ic = seed_icon(kind)
        path = ic.save("seed_" + kind)
        WRITTEN.append(path)
        made.append(Image.open(path))
        print("wrote", os.path.relpath(path, ROOT))
    path = up_seeds_icon().save("up_seeds")
    WRITTEN.append(path)
    made.append(Image.open(path))
    print("wrote", os.path.relpath(path, ROOT))
    if PREVIEW_DIR:
        sheet = Image.new("RGBA", (96 * 5 + 192 + 70, 212), (60, 50, 44, 255))
        for i, im in enumerate(made):
            sheet.alpha_composite(im, (10 + i * 106, 10 if i == 5 else 58))
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        sheet = sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST)
        sheet.save(os.path.join(PREVIEW_DIR, "icons.png"))
        print("preview", os.path.join(PREVIEW_DIR, "icons.png"))


# =============================================================================
# The well and the sprinkler (SDF ray marcher of tools/render_buildings.py)
# =============================================================================

WELL_BASE_OFF = 12          # the node origin is 6 world px in front of the ring's centre
SPRINKLER_BASE_OFF = 16     # like the huts (render_buildings.HUT_BASE_OFF)
HEAD_BASE_OFF = 8
## Sprinkler cap (base, top, rim, spots): water-teal, so it reads as "the water thing"
## (the neighbor's blue is a royal blue; this is green-teal).
SPRINKLER_CAP = ("#2f9c8e", "#55c2ae", "#1a6a62", "#f0f6e6")
WELL_CAP = ("#d8492f", "#ee7350", "#a02a1a", "#f6ead0")
COPPER = dict(color="#b8703a", rust="#3f8f78", rust_amt=0.16, spec=0.9, shin=50.0)
BRASS = dict(color="#d8a93a", rust="#6b5a2a", rust_amt=0.1, spec=1.0, shin=70.0)


def _rb():
    import render_buildings as rb
    return rb


def _bucket(rb, x0, y0, z0, seed, s=1.0):
    wood = rb.PlankWallMat(n_planks=10, colors=("#a87a48", "#9a6c3c"), seed=seed, nails=(), moss=0.0)
    hoop = rb.MetalMat(color="#4a4642", seed=seed + 1)
    body = rb.Prim(lambda x, y, z: rb.smax(rb.sd_cone(x, y - 12 * s, z, 12.0 * s, 9.0 * s, 12.0 * s),
                                           -rb.sd_cyl(x, y - 24 * s, z, 10.0 * s, 9.0 * s), 1.0), wood, pos=(x0, y0, z0))
    water = rb.Prim(lambda x, y, z: rb.sd_cyl(x, y - 19 * s, z, 10.2 * s, 0.6), rb.GlassMat(tint="#2f7fb4", glow_amt=0.0),
                    pos=(x0, y0, z0))
    hoops = rb.Prim(lambda x, y, z: np.minimum(rb.sd_torus(x, y - 5 * s, z, 10.2 * s, 1.2), rb.sd_torus(x, y - 20 * s, z, 11.8 * s, 1.2)),
                    hoop, pos=(x0, y0, z0))
    handle = rb.Prim(lambda x, y, z: np.maximum(rb.sd_torus_front(x, y - 24 * s, z, 12.0 * s, 1.0), -(y - 24 * s)), hoop,
                     pos=(x0, y0, z0))
    return [body, water, hoops, handle]


def build_well():
    rb = _rb()
    rb.new_scene()
    seed = 3101
    stone = rb.StoneMat(freq=0.105, seed=seed, moss=0.5)
    cap_stone = rb.StoneMat(colors=("#a9a59c", "#98938a", "#b7b0a2"), freq=0.16, seed=seed + 1, moss=0.25)
    post_mat = rb.BoardMat(colors=("#8a5a33", "#7b4f2c", "#96643a"), width=7.0, axis=1, seed=seed + 2)
    beam_mat = rb.BoardMat(colors=("#9a6a3a", "#8a5c32"), width=6.0, axis=0, seed=seed + 3)
    rope = rb.NoiseMat("#d9c48a", "#b89e62", freq=0.5, bump=0.8, bump_freq=1.2)
    iron = rb.MetalMat(color="#3a3632", rust_amt=0.35, seed=seed + 4)
    water = rb.GlassMat(tint="#2f7fb4", glow_amt=0.0)
    capc = WELL_CAP
    cap_mat = rb.CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed + 5, spot_freq=0.05, spot_size=0.34, spot_keep=0.4,
                        height_span=46.0, gloss=0.55)
    R, r_in, h = 38.0, 28.0, 36.0
    ring = rb.Sub(rb.Prim(lambda x, y, z: rb.sd_cyl(x, y - h / 2, z, R, h / 2, 2.0), stone),
                  rb.Prim(lambda x, y, z: rb.sd_cyl(x, y - h / 2 - 8, z, r_in, h / 2), stone))
    rim = rb.Prim(lambda x, y, z: rb.sd_torus(x, y - h, z, (R + r_in) / 2, 6.0), cap_stone)
    pool = rb.Prim(lambda x, y, z: rb.sd_cyl(x, y - (h - 7), z, r_in + 1.0, 0.7), water)
    step = rb.Prim(lambda x, y, z: rb.sd_box(x, y - 3, z, 20.0, 3.5, 8.0, 2.0), cap_stone, pos=(-6.0, 0.0, R + 7.0))
    top = 128.0
    posts = [rb.Prim(lambda x, y, z: rb.sd_box(x, y - (h + top) / 2, z, 4.2, (top - h) / 2 + 4, 4.2, 1.0), post_mat, pos=(px, 0, 0))
             for px in (-R + 4.0, R - 4.0)]
    axle_y = 98.0
    axle = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (-R + 2, axle_y, 0), (R + 6, axle_y, 0), 3.6), beam_mat)
    spool = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (-11, axle_y, 0), (11, axle_y, 0), 5.6), rope)
    crank = rb.Prim(lambda x, y, z: np.minimum(rb.sd_capsule(x, y, z, (R + 6, axle_y, 0), (R + 6, axle_y - 15, 3), 1.9),
                                               rb.sd_capsule(x, y, z, (R + 6, axle_y - 15, 3), (R + 17, axle_y - 15, 3), 2.3)), iron)
    line = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (3, axle_y - 4, 5), (3, 72, 5), 1.2), rope)
    cap = rb.Prim(rb.cap_sdf(60.0, 36.0, 15.0, 7.0, rz=50.0), cap_mat, pos=(0, top + 6.0, 0))
    under = rb.Prim(lambda x, y, z: rb.sd_cyl(x, y - (top + 1), z, 44.0, 2.2, 1.0), beam_mat)
    parts = [ring, rim, pool, step, axle, spool, crank, line, cap, under] + posts + _bucket(rb, 3.0, 47.0, 5.0, seed + 6, 0.92)
    return rb.U(*parts)


def render_well():
    rb = _rb()
    W, H = 220, 260
    cam = rb.Cam(W, H, (W / 2, H - WELL_BASE_OFF), tilt=rb.HOUSE_TILT)
    res = rb.render(build_well(), cam, bounds=(-90, 90, -5, 190, -70, 70), shadow_pad=(170, 96),
                    shadow_center=(0.0, WELL_BASE_OFF))
    return res, cam


def _nozzle(rb, x0, y0, z0, seed, s=1.0):
    """A brass sprinkler head: a ball with a T bar and two little jets."""
    brass = rb.MetalMat(seed=seed, **BRASS)
    ball = rb.Prim(lambda x, y, z: rb.sd_sphere(x, y, z, 4.6 * s), brass, pos=(x0, y0, z0))
    bar = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (-13 * s, 1 * s, 0), (13 * s, 1 * s, 0), 2.3 * s), brass, pos=(x0, y0, z0))
    tips = rb.Prim(lambda x, y, z: np.minimum(rb.sd_capsule(x, y, z, (-13 * s, 1 * s, 0), (-15 * s, 5 * s, 2 * s), 2.0 * s),
                                              rb.sd_capsule(x, y, z, (13 * s, 1 * s, 0), (15 * s, 5 * s, -2 * s), 2.0 * s)),
                   brass, pos=(x0, y0, z0))
    return [ball, bar, tips]


def _standpipe(rb, x0, z0, h, seed):
    copper = rb.MetalMat(seed=seed, **COPPER)
    iron = rb.MetalMat(color="#3a3632", rust_amt=0.3, seed=seed + 1)
    pipe = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (0, 0, 0), (0, h, 0), 3.3), copper, pos=(x0, 0, z0))
    collar = rb.Prim(lambda x, y, z: np.minimum(rb.sd_torus(x, y - 4, z, 5.0, 2.4), rb.sd_torus(x, y - (h - 5), z, 4.2, 1.8)),
                     iron, pos=(x0, 0, z0))
    return [pipe, collar] + _nozzle(rb, x0, h + 3.0, z0, seed + 2)


def sprinkler_nozzles(level):
    """Nozzle heads (x, y, z in render units) of the sprinkler at `level`."""
    heads = [(76.0, 61.0, 46.0)]
    if level >= 2:
        heads.append((-76.0, 53.0, 46.0))
    if level >= 3:
        heads.append((0.0, 75.0 + 96.0 + 4.0 + 40.0 + 20.0, 0.0))
    return heads


def build_sprinkler(level):
    rb = _rb()
    rb.new_scene()
    seed = 3200
    stone = rb.StoneMat(freq=0.1, seed=seed, moss=0.45)
    staves = rb.PlankWallMat(n_planks=16, colors=("#a8763e", "#99683a", "#b78548", "#8f6034"), seed=seed + 1, nails=(), moss=14.0)
    leg_mat = rb.BoardMat(colors=("#7a5232", "#6b4628", "#86603c"), width=6.0, axis=1, seed=seed + 2)
    deck = rb.BoardMat(colors=("#b07e48", "#a2713e"), width=12.0, axis=0, seed=seed + 3)
    hoop_mat = rb.MetalMat(seed=seed + 4, **(BRASS if level >= 3 else dict(color="#3f3b38", rust_amt=0.4)))
    copper = rb.MetalMat(seed=seed + 5, **COPPER)
    capc = SPRINKLER_CAP
    cap_mat = rb.CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed + 6, spot_freq=0.045, spot_size=0.34, spot_keep=0.4,
                        height_span=60.0, gloss=0.6)
    tank_h = {1: 70.0, 2: 84.0, 3: 96.0}[level]
    tank_r = {1: 38.0, 2: 42.0, 3: 44.0}[level]
    deck_y = 72.0
    parts = [rb.Prim(lambda x, y, z: rb.sd_cyl(x, y - 5, z, 60.0, 5.0, 2.5), stone)]
    for sx in (-1, 1):
        for sz in (-1, 1):
            parts.append(rb.Prim(lambda x, y, z, sx=sx, sz=sz: rb.sd_capsule(x, y, z, (sx * 38.0, 8, sz * 28.0), (sx * 31.0, deck_y, sz * 23.0), 4.4),
                                 leg_mat))
        parts.append(rb.Prim(lambda x, y, z, sx=sx: np.minimum(
            rb.sd_capsule(x, y, z, (sx * 37.0, 16, 28.0), (-sx * 32.0, deck_y - 8, 24.0), 2.4),
            rb.sd_capsule(x, y, z, (sx * 37.0, 16, -28.0), (-sx * 32.0, deck_y - 8, -24.0), 2.4)), leg_mat))
    parts.append(rb.Prim(lambda x, y, z: rb.sd_cyl(x, y - deck_y, z, tank_r + 8.0, 3.0, 1.0), deck))

    def tank(x, y, z):
        t = np.clip((y - deck_y - 3) / tank_h, 0, 1)
        r = tank_r + 3.5 * np.sin(np.pi * t)
        return np.maximum((np.sqrt(x * x + z * z) - r) * 0.95, np.maximum(deck_y + 3 - y, y - deck_y - 3 - tank_h))
    parts.append(rb.Prim(tank, staves))
    hoops_y = [deck_y + 3 + tank_h * f for f in ((0.14, 0.5, 0.86) if level == 1 else (0.12, 0.38, 0.64, 0.88))]

    def hoops(x, y, z):
        d = np.full(np.shape(x), 1e9, np.float32)
        for hy in hoops_y:
            t = (hy - deck_y - 3) / tank_h
            d = np.minimum(d, rb.sd_torus(x, y - hy, z, tank_r + 3.5 * math.sin(math.pi * t) + 0.8, 1.9))
        return d
    parts.append(rb.Prim(hoops, hoop_mat))
    cap_y = deck_y + 3 + tank_h + 4.0
    crx = tank_r + {1: 16.0, 2: 19.0, 3: 22.0}[level]
    parts.append(rb.Prim(rb.cap_sdf(crx, 40.0, 15.0, 6.0, rz=crx * 0.86), cap_mat, pos=(0, cap_y, 0)))
    # A water drop on the tank front (blue glass, lit rim).
    drop_y = deck_y + 3 + tank_h * 0.52
    drop = rb.Prim(lambda x, y, z: rb.smin(rb.sd_sphere(x, y + 3, z, 9.5), rb.sd_cone(x, y - 9, z, 9.0, 7.0, 0.6), 3.0) * 0.9,
                   rb.GlassMat(tint="#3f9fe0", glow_amt=0.0), pos=(0, drop_y, tank_r + 4.0))
    plate = rb.Prim(lambda x, y, z: rb.sd_cyl(x, z, y, 17.0, 2.0, 1.0), rb.Mat(color="#f1e8d2", spec=0.2, shin=20), pos=(0, drop_y + 2, tank_r + 1.5))
    parts += [plate, drop]
    # Pipes: down from the tank, along the ground to the standpipes.
    feeds = [(76.0, 46.0)] + ([(-76.0, 46.0)] if level >= 2 else [])
    for fx, fz in feeds:
        parts.append(rb.Prim(lambda x, y, z, fx=fx, fz=fz: np.minimum(np.minimum(
            rb.sd_capsule(x, y, z, (fx * 0.34, deck_y - 2, 30.0), (fx * 0.34, 12, 36.0), 3.0),
            rb.sd_capsule(x, y, z, (fx * 0.34, 12, 36.0), (fx, 8, fz), 3.0)), 1e9), copper))
    parts += _standpipe(rb, 76.0, 46.0, 58.0, seed + 10)
    if level >= 2:
        parts += _standpipe(rb, -76.0, 46.0, 50.0, seed + 20)
        # A glass water gauge on the tank's right side.
        parts.append(rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (0, deck_y + 14, 0), (0, deck_y + tank_h - 8, 0), 3.0),
                             rb.GlassMat(tint="#3f9fe0", glow_amt=0.0), pos=(tank_r * 0.72, 0, tank_r * 0.74)))
    if level >= 3:
        mast_top = cap_y + 40.0 + 17.0
        parts.append(rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (0, cap_y + 30, 0), (0, mast_top, 0), 2.8), copper))
        parts += _nozzle(rb, 0.0, mast_top + 3.0, 0.0, seed + 30, 1.15)
        parts.append(rb.Prim(lambda x, y, z: rb.sd_torus(x, y - (cap_y - 3), z, crx * 0.93, 2.2), rb.MetalMat(seed=seed + 31, **BRASS)))
    return rb.U(*parts)


def build_sprinkler_ruin():
    import render_village as rv
    rb = _rb()
    wall = rb.PlankWallMat(n_planks=16, colors=("#8a6236", "#7a5630", "#96703e"), seed=3251, nails=(), moss=20.0, damage=3)
    copper = rb.MetalMat(seed=3252, **COPPER)
    scene = rv._ruin(SPRINKLER_CAP, 3250, r_bot=42.0, cap_rx=96.0, wall=wall)
    # A bent standpipe still standing beside it.
    pipe = rb.Prim(lambda x, y, z: np.minimum(rb.sd_capsule(x, y, z, (76, 0, 46), (72, 30, 46), 3.3),
                                              rb.sd_capsule(x, y, z, (72, 30, 46), (58, 44, 50), 3.3)), copper)
    return rb.U(scene, pipe)


def render_sprinkler(level):
    rb = _rb()
    W, H = 320, 340
    cam = rb.Cam(W, H, (W / 2, H - SPRINKLER_BASE_OFF), tilt=rb.HOUSE_TILT)
    scene = build_sprinkler_ruin() if level == 0 else build_sprinkler(level)
    res = rb.render(scene, cam, bounds=(-150, 150, -5, 300, -110, 110), shadow_pad=(300, 170),
                    shadow_center=(0.0, SPRINKLER_BASE_OFF))
    return res, cam


def build_sprinkler_head():
    rb = _rb()
    rb.new_scene()
    seed = 3300
    stone = rb.StoneMat(freq=0.2, seed=seed, moss=0.5)
    parts = [rb.Prim(lambda x, y, z: rb.sd_cyl(x, y - 3, z, 11.0, 3.0, 2.0), stone)]
    parts += _standpipe(rb, 0.0, 0.0, 40.0, seed + 1)
    iron = rb.MetalMat(color="#b23a2a", rust_amt=0.1, spec=0.6, seed=seed + 5)
    parts.append(rb.Prim(lambda x, y, z: rb.sd_torus_front(x, y - 20, z - 5.5, 5.5, 1.5), iron))
    return rb.U(*parts)


def render_sprinkler_head():
    rb = _rb()
    W, H = 80, 96
    cam = rb.Cam(W, H, (W / 2, H - HEAD_BASE_OFF), tilt=rb.HOUSE_TILT)
    res = rb.render(build_sprinkler_head(), cam, bounds=(-40, 40, -5, 70, -30, 30), shadow_pad=(70, 40),
                    shadow_center=(0.0, HEAD_BASE_OFF), outline=1.8, ink=0.45, ink_depth=8.0, contact_reach=22.0)
    return res, cam


def _to_world(cam, base_off, x, y, z):
    """Render-space point -> world px from the node origin (the sprite's bottom-centre)."""
    return round(x / 2.0, 1), round(-((y * cam.c - z * cam.s) + base_off) / 2.0, 1)


def _write(rb, res, name, shadow=True):
    paths = rb.write_building(res, OUT_HD, name, shadow=shadow, glow=False)
    for path in paths:
        WRITTEN.append(path)
        print("wrote", os.path.relpath(path, ROOT), Image.open(path).size)
    return Image.open(paths[0])


def build_well_art():
    rb = _rb()
    res, cam = render_well()
    img = _write(rb, res, "well")
    print("well: bucket at world px", _to_world(cam, WELL_BASE_OFF, 3.0, 60.0, 5.0), "(Well.BUCKET_OFFSET)")
    if PREVIEW_DIR:
        _preview([img], "well.png")


def build_sprinkler_art():
    rb = _rb()
    made = []
    for level in (1, 2, 3, 0):
        res, cam = render_sprinkler(level)
        name = {0: "sprinkler_ruin", 1: "sprinkler", 2: "sprinkler_lv2", 3: "sprinkler_lv3"}[level]
        img = _write(rb, res, name)
        made.append(img)
        if level > 0:
            print("sprinkler lv%d nozzles (world px):" % level,
                  [_to_world(cam, SPRINKLER_BASE_OFF, *p) for p in sprinkler_nozzles(level)])
        if level == 1:
            # 1x picture (BuildingData.texture; build menu card + fallback).
            small = img.resize((img.width // 2, img.height // 2), Image.LANCZOS)
            save(small, "sprinkler.png")
    res, cam = render_sprinkler_head()
    made.append(_write(rb, res, "sprinkler_head"))
    print("sprinkler_head nozzle (world px):", _to_world(cam, HEAD_BASE_OFF, 0.0, 44.0, 0.0), "(FieldNozzle.HEAD_OFFSET)")
    if PREVIEW_DIR:
        _preview(made, "sprinkler.png")


def _preview(images, name):
    w = sum(im.width for im in images) + 20 * (len(images) + 1)
    h = max(im.height for im in images) + 40
    sheet = Image.new("RGBA", (w, h), (96, 132, 66, 255))
    x = 20
    for im in images:
        sheet.alpha_composite(im, (x, h - 20 - im.height))
        x += im.width + 20
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    sheet.save(os.path.join(PREVIEW_DIR, name))
    print("preview", os.path.join(PREVIEW_DIR, name))


# =============================================================================
# Main
# =============================================================================

GROUPS = {
    "plants": lambda: build_plants(),
    "icons": lambda: build_icons(),
    "well": lambda: build_well_art(),
    "sprinkler": lambda: build_sprinkler_art(),
}

if __name__ == "__main__":
    argv = sys.argv[1:]
    if "--preview" in argv:
        i = argv.index("--preview")
        PREVIEW_DIR = argv[i + 1] if i + 1 < len(argv) else "/tmp/v10_farm_preview"
        argv = argv[:i] + argv[i + 2:]
    np.seterr(invalid="ignore")
    for name, fn in GROUPS.items():
        if not argv or name in argv:
            fn()
