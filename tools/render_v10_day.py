#!/usr/bin/env python3
"""Art of the v0.10 DAY stream: the fishing pond and the forage plants.

    python3 tools/render_v10_day.py                # everything (under a minute)
    python3 tools/render_v10_day.py pond reeds     # only some (pond, reeds, bobber, forage)
    python3 tools/render_v10_day.py --preview DIR  # also writes DIR/day_sheet.png

Same pre-rendered 3D look as the buildings and props: this file only builds scenes and
hands them to the ray-marcher in tools/render_buildings.py (light from the upper left,
near-black outline, baked ground shadow). Deterministic: fixed seeds, no randomness at run
time. Output (2x art, shown at scale 0.5): assets/sprites/day/hd/

    pond.png             water + muddy bank + rocks + lily pads + the dock, flat on the
                         ground (camera tilt 30 like the build lots). The PNG centre is the
                         centre of the water (the Pond node's origin).
    reeds_a/b.png        cattail clumps (PNG centre = where they stand), placed around the
                         pond by scenes/day/pond/pond.gd and y-sorted with the characters
    bobber.png           the float on the water (PNG centre = its middle)
    forage_berries.png, forage_herbs.png, forage_acorns.png, forage_truffle.png
                         (PNG centre = where they stand)

Numbers the game shares with this file (keep in sync with scenes/day/pond/pond.gd):
    WATER = 226 x 107 world px (the solid footprint is a little smaller),
    the dock = 44 world px wide, its middle 20 px right of the pond centre, from 16 px to
    62 px below the centre.
Needs: Python 3, numpy, scipy, pillow.
"""
import math
import os
import sys
from multiprocessing import Pool

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
sys.path.insert(0, TOOLS)

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

import render_buildings as rb  # noqa: E402

OUT = os.path.join(ROOT, "assets/sprites/day/hd")
F32 = np.float32

# The pond, in 2x pixels on the ground plane (x right, z toward the viewer; a ground
# distance z shows as z * sin(30 deg) = z / 2 on screen).
WX, WZ = 226.0, 214.0          # water radii: 452 x 214 px on screen = 226 x 107 world px
DOCK_X = 40.0                  # dock middle (20 world px right of the pond centre)
DOCK_HALF_W = 44.0             # 44 world px wide
DOCK_Z0, DOCK_Z1 = 64.0, 248.0  # from inside the water out onto the bank (16..62 world px below the centre)


class WaterMat(rb.Mat):
    """Pond water: deep blue in the middle, turquoise at the shore, pale ripple streaks."""

    def surface(self, c):
        r = np.sqrt((c.x / WX) ** 2 + (c.z / WZ) ** 2)
        alb = rb.mix(rb.col("#123f66"), rb.col("#1c618c"), rb.smoothstep(0.0, 0.7, r))
        alb = rb.mix(alb, rb.col("#3f97a8"), rb.smoothstep(0.74, 1.0, r))
        far = rb.smoothstep(WZ, -WZ, c.z)  # the far side mirrors more sky
        alb = alb * (0.86 + 0.24 * far)[:, None]
        rip = rb.smoothstep(0.62, 0.88, rb.vnoise(c.x * 0.034, np.zeros_like(c.x), c.z * 0.12, 77))
        alb = rb.mix(alb, rb.col("#9fd6e6"), rip * 0.32)
        return dict(alb=alb.astype(F32), spec=np.full(c.n, 0.45, F32), shin=np.full(c.n, 60.0, F32))


class DeckMat(rb.Mat):
    """Dock planks running across the dock (gaps along z), each a slightly different tone."""

    def surface(self, c):
        k = np.floor(c.z / 17.0)
        f = c.z / 17.0 - k
        tone = rb.hash01(k.astype(np.int64), np.zeros(c.n, np.int64), np.zeros(c.n, np.int64), 7)
        alb = rb.mix(rb.col("#a9793f"), rb.col("#d3a56c"), tone)
        grain = rb.vnoise(c.x * 0.06, c.y * 0.4, c.z * 0.5, 9)
        alb = alb * (0.86 + 0.24 * grain)[:, None]
        gap = rb.smoothstep(0.42, 0.5, np.abs(f - 0.5))
        alb = alb * (1.0 - 0.55 * gap)[:, None]
        return dict(alb=alb.astype(F32), spec=np.full(c.n, 0.12, F32), shin=np.full(c.n, 14.0, F32))


def _rock(cx, cz, rx, ry, rz, seed):
    mat = rb.RockMat("#8f8b84", "#6a665f", seed=seed, moss=0.5)

    def f(x, y, z):
        d = rb.sd_ellipsoid(x, y - ry * 0.45, z, rx, ry, rz)
        return d + (rb.fbm(x * 0.06, y * 0.06, z * 0.06, 3, seed) - 0.5) * 7.0
    prim = rb.Prim(f, mat, pos=(cx, 0.0, cz))
    return rb.Bound(prim, rb.bsphere(cx, ry * 0.4, cz, max(rx, rz) + 10.0))


def build_pond():
    rb.new_scene()
    mud = rb.NoiseMat("#7a6040", "#57422b", freq=0.045, seed=311, bump=0.9, bump_freq=0.22, bump_amt=2.2)

    def bank_f(x, y, z):
        # a muddy ring with a wobbly outline (the radius changes a little with the angle)
        ang = np.arctan2(z / WZ, x / WX)
        k = 1.0 + 0.035 * np.sin(3.0 * ang + 1.0) + 0.025 * np.sin(7.0 * ang + 0.4) + 0.015 * np.sin(13.0 * ang)
        return rb.sd_ellipsoid(x / k, y, z / k, WX + 24.0, 4.0, WZ + 28.0)
    bank = rb.Prim(bank_f, mud)
    # The water: a flat slab a little higher than the mud, so its edge is one clean line.
    wm = WaterMat()
    water = rb.Inter(rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, WX, 40.0, WZ), wm), rb.Prim(lambda x, y, z: y - 5.0, wm))
    parts = [bank, water]
    # Lily pads (flat discs) and one blossom.
    pad_m = rb.NoiseMat("#4a9a3c", "#2f7430", freq=0.09, seed=41, bump=0.3, spec=0.35, shin=30.0)
    pads = [(-128.0, -70.0, 17.0), (-98.0, -96.0, 12.0), (-150.0, -30.0, 11.0), (150.0, -100.0, 15.0), (118.0, -124.0, 10.0),
            (-40.0, 120.0, 13.0), (-70.0, 138.0, 9.0)]
    parts.append(rb.Prim(rb._blob_union(pads, lambda x, y, z, a, b, r: rb.sd_ellipsoid(x - a, y - 5.6, z - b, r, 1.5, r)), pad_m))
    petals = [(-128.0 + 7.0 * math.cos(k * 1.257), 10.0, -70.0 + 7.0 * math.sin(k * 1.257), 4.6) for k in range(5)]
    parts.append(rb.Prim(rb._blob_union(petals, lambda x, y, z, a, b, c_, r: rb.sd_ellipsoid(x - a, y - b, z - c_, r, r * 0.7, r)),
                         rb.NoiseMat("#ffd0e4", "#f48fb8", freq=0.3, seed=43, bump=0.2, spec=0.3)))
    parts.append(rb.Prim(lambda x, y, z: rb.sd_sphere(x, y, z, 3.4), rb.Mat(color="#ffd84a", spec=0.3), pos=(-128.0, 12.0, -70.0)))
    # Rocks along the shore (none where the dock comes out).
    rocks = [(-0.92, 0.42, 24, 15, 18), (-0.72, -0.78, 30, 19, 22), (-0.2, -1.02, 20, 13, 16), (0.46, -0.94, 26, 17, 20),
             (0.98, -0.24, 22, 14, 18), (0.86, 0.62, 18, 11, 14), (-0.55, 0.9, 20, 12, 15), (0.9, -0.55, 14, 9, 12)]
    for i, (ux, uz, rx, ry, rz) in enumerate(rocks):
        parts.append(_rock(ux * (WX + 8.0), uz * (WZ + 10.0), rx, ry, rz, 500 + i * 7))
    # The dock: a plank deck on six posts.
    zc, hz = (DOCK_Z0 + DOCK_Z1) / 2.0, (DOCK_Z1 - DOCK_Z0) / 2.0
    deck = rb.Prim(lambda x, y, z: rb.sd_box(x, y, z, DOCK_HALF_W, 3.0, hz, 1.0), DeckMat(), pos=(DOCK_X, 15.0, zc))
    post_m = rb.NoiseMat("#7a5230", "#5c3c20", freq=0.12, seed=21, bump=0.6, bump_freq=0.5)
    posts = []
    for sx in (-1.0, 1.0):
        for pz in (DOCK_Z0 + 8.0, zc, DOCK_Z1 - 8.0):
            posts.append((DOCK_X + sx * (DOCK_HALF_W - 3.0), pz))
    post = rb.Prim(rb._blob_union(posts, lambda x, y, z, a, b: rb.sd_capsule(x, y, z, (a, -2.0, b), (a, 26.0, b), 6.0)), post_m)
    dock = rb.Bound(rb.U(deck, post), rb.bbox(DOCK_X - DOCK_HALF_W - 4, DOCK_X + DOCK_HALF_W + 4, -4, 36, DOCK_Z0 - 6, DOCK_Z1 + 6))
    parts.append(dock)
    return rb.U(*parts)


def render_pond():
    W, H = 600, 380
    cam = rb.Cam(W, H, (W / 2, H / 2), tilt=rb.LOT_TILT)
    res = rb.render(build_pond(), cam, bounds=(-300, 300, -12, 60, -300, 300), ground_shadow=False, ink=0.3)
    return rb.crop_centered(Image.fromarray(res.rgba), margin=2)


def build_reeds(seed, n=16, h=104.0, cattails=4):
    scene = rb.prop_grass(seed, n=n, h=h, base="#2f6427", tip="#a6cf5e", heads=False, spread=30.0)
    rng = np.random.default_rng(seed + 1)
    stalks, heads = [], []
    for _ in range(cattails):
        x0, z0 = rng.uniform(-13, 13), rng.uniform(-6, 6)
        hh = h * rng.uniform(0.92, 1.18)
        lean = rng.uniform(-0.12, 0.12)
        top = (x0 + lean * hh, hh, z0)
        stalks.append(((x0, -1.0, z0), top))
        heads.append(((x0 + lean * hh * 0.74, hh * 0.74, z0), (x0 + lean * hh * 0.93, hh * 0.93, z0)))
    stem_m = rb.GrassMat("#3a6a2a", "#8fb24e", height=h, seed=seed + 2)
    head_m = rb.NoiseMat("#7a4a26", "#55301a", freq=0.4, seed=seed + 3, bump=0.5, bump_freq=0.9, spec=0.1)
    return rb.U(scene,
                rb.Prim(rb._blob_union(stalks, lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 1.5)), stem_m),
                rb.Prim(rb._blob_union(heads, lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 5.0)), head_m))


def build_bobber():
    rb.new_scene()

    class BobMat(rb.Mat):
        def surface(self, c):
            red = c.y > 1.5
            band = np.abs(c.y - 1.5) < 1.3
            alb = np.where(red[:, None], rb.col("#e2342c"), rb.col("#f6f2ea"))
            alb = np.where(band[:, None], rb.col("#2a1a14"), alb)
            return dict(alb=alb.astype(F32), spec=np.full(c.n, 0.8, F32), shin=np.full(c.n, 50.0, F32))
    ball = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 10.0, 11.0, 10.0), BobMat())
    pin = rb.Prim(lambda x, y, z: rb.sd_capsule(x, y, z, (0, 9.0, 0), (0, 21.0, 0), 1.6), rb.Mat(color="#f6f2ea", spec=0.4))
    tip = rb.Prim(lambda x, y, z: rb.sd_sphere(x, y, z, 2.6), rb.Mat(color="#e2342c", spec=0.6), pos=(0, 22.0, 0))
    return rb.U(ball, pin, tip)


def build_berries():
    return rb.prop_bush(4101, rx=36.0, ry=25.0, rz=29.0, leaf=("#234c16", "#3d7a26", "#7fb244"),
                        extra=("#e02a44", "#96122a", 3.6, 3))


def build_herbs():
    return rb.prop_bush(4202, rx=27.0, ry=17.0, rz=21.0, leaf=("#2c6a4c", "#55a678", "#aee6b6"),
                        extra=("#fbf8ff", "#c9b2f4", 2.7, 4))


def build_acorns():
    rb.new_scene()
    rng = np.random.default_rng(4303)
    nut_m = rb.NoiseMat("#d09444", "#a86a26", freq=0.2, seed=51, bump=0.2, spec=0.6, shin=40.0)
    cap_m = rb.NoiseMat("#6a4424", "#472b14", freq=0.5, seed=52, bump=1.0, bump_freq=1.2, bump_amt=1.4)
    leaf_m = rb.NoiseMat("#7f9a34", "#b9862a", freq=0.06, seed=53, bump=0.4)
    nuts, caps = [], []
    for cx, cz in ((-17.0, 3.0), (3.0, -6.0), (20.0, 5.0), (0.0, 12.0)):
        a = rng.uniform(0.3, math.pi - 0.3)
        dx, dz = math.cos(a) * 7.0, math.sin(a) * 3.0
        nuts.append(((cx - dx, 10.0, cz - dz), (cx + dx * 0.5, 12.0, cz + dz * 0.5)))
        caps.append((cx - dx * 1.2, 10.2, cz - dz * 1.2))
    parts = [
        rb.Prim(rb._blob_union([(-24.0, 1.4, -8.0, 17.0, 9.0), (25.0, 1.4, -8.0, 15.0, 8.0)],
                               lambda x, y, z, a, b, c_, rx, rz: rb.sd_ellipsoid(x - a, y - b, z - c_, rx, 1.6, rz)), leaf_m),
        rb.Prim(rb._blob_union(nuts, lambda x, y, z, a, b: rb.sd_capsule(x, y, z, a, b, 9.5)), nut_m),
        rb.Prim(rb._blob_union(caps, lambda x, y, z, a, b, c_: rb.sd_sphere(x - a, y - b, z - c_, 10.6)), cap_m),
    ]
    return rb.U(*parts)


def build_truffle():
    rb.new_scene()
    dirt = rb.NoiseMat("#7a5a3a", "#5a4028", freq=0.08, seed=61, bump=1.0, bump_freq=0.3, bump_amt=2.4)
    lump = rb.NoiseMat("#3b2a20", "#221610", freq=0.25, seed=62, bump=1.2, bump_freq=0.6, bump_amt=2.6, spec=0.25, shin=24.0)
    mound = rb.Prim(lambda x, y, z: rb.sd_ellipsoid(x, y, z, 36.0, 7.0, 24.0)
                    + (rb.fbm(x * 0.1, y * 0.1, z * 0.1, 2, 6) - 0.5) * 4.0, dirt)
    blobs = [(0.0, 12.0, 2.0, 17.0), (-12.0, 9.0, 6.0, 11.0), (12.0, 10.0, -1.0, 12.0), (3.0, 18.0, -4.0, 10.0)]
    truffle = rb.Prim(lambda x, y, z: rb._blob_union(blobs, lambda x, y, z, a, b, c_, r: rb.sd_sphere(x - a, y - b, z - c_, r))(x, y, z)
                      + (rb.fbm(x * 0.3, y * 0.3, z * 0.3, 2, 8) - 0.5) * 3.0, lump)
    crumbs = [(-27.0, 3.5, 11.0, 3.6), (25.0, 3.5, 12.0, 3.2), (31.0, 3.5, -4.0, 2.8), (-32.0, 3.5, -3.0, 3.0), (-6.0, 3.5, 19.0, 2.6)]
    crumb = rb.Prim(rb._blob_union(crumbs, lambda x, y, z, a, b, c_, r: rb.sd_sphere(x - a, y - b, z - c_, r)), dirt)
    return rb.Inter(rb.U(mound, truffle, crumb), rb.Prim(lambda x, y, z: -y, dirt))


def _small(scene, W, H, base=14, outline=2.0, **kw):
    """A prop: PNG centred on the spot it stands on, ground shadow baked in."""
    cam = rb.Cam(W, H, (W / 2, H - base), tilt=rb.HOUSE_TILT)
    args = dict(bounds=(-W, W, -6, H * 1.3, -W, W), shadow_pad=(W // 2 + 50, 60), shadow_center=(0.0, 0.0),
                outline=outline, ink=0.4, ink_depth=8.0, contact_reach=26.0, shadow_strength=0.5)
    args.update(kw)
    res = rb.render(scene, cam, **args)
    img, _ = rb.bake_layers(res, cam)
    return img


def render_bobber():
    W, H = 44, 64
    cam = rb.Cam(W, H, (W / 2, H / 2 + 6), tilt=rb.HOUSE_TILT)
    res = rb.render(build_bobber(), cam, bounds=(-20, 20, -14, 30, -20, 20), ground=False, ground_shadow=False, outline=2.0, ink=0.4)
    return rb.crop_centered(Image.fromarray(res.rgba), margin=2)


JOBS = {
    "pond": render_pond,
    "reeds_a": lambda: _small(build_reeds(4001, n=16, h=104.0, cattails=4), 150, 190),
    "reeds_b": lambda: _small(build_reeds(4002, n=11, h=82.0, cattails=2), 130, 160),
    "bobber": render_bobber,
    "forage_berries": lambda: _small(build_berries(), 130, 110),
    "forage_herbs": lambda: _small(build_herbs(), 110, 90),
    "forage_acorns": lambda: _small(build_acorns(), 120, 80, base=26),
    "forage_truffle": lambda: _small(build_truffle(), 120, 90, base=28),
}


def _job(name):
    return name, np.asarray(JOBS[name]())


def main():
    args = [a for a in sys.argv[1:]]
    preview = None
    if "--preview" in args:
        i = args.index("--preview")
        preview = args[i + 1]
        del args[i:i + 2]
    names = [n for n in JOBS if not args or any(n.startswith(a) for a in args)]
    with Pool(min(len(names), os.cpu_count() or 2)) as pool:
        done = pool.map(_job, names)
    written = []
    for name, arr in done:
        written.append(rb.save(Image.fromarray(arr), os.path.join(OUT, name + ".png")))
        print("wrote", os.path.relpath(written[-1], ROOT), arr.shape[1], "x", arr.shape[0])
    if preview:
        os.makedirs(preview, exist_ok=True)
        thumbs = [Image.open(p).convert("RGBA") for p in written]
        w = sum(t.width + 12 for t in thumbs) + 12
        h = max(t.height for t in thumbs) + 24
        sheet = Image.new("RGBA", (w, h), (104, 160, 80, 255))
        x = 12
        for t in thumbs:
            sheet.alpha_composite(t, (x, h - t.height - 12))
            x += t.width + 12
        sheet.save(os.path.join(preview, "day_sheet.png"))
        print("preview:", os.path.join(preview, "day_sheet.png"))


if __name__ == "__main__":
    main()
