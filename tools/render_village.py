#!/usr/bin/env python3
"""v0.7 (V1 Village) pre-rendered village art, in the v0.6 look.

Uses tools/render_buildings.py as a library (same SDF ray marcher, materials,
light, outline and output conventions; see its docstring):
  * buildings: anchor = bottom-centre of the PNG, + _glow (same canvas) and
    _shadow (centred) layers;   * lots/props: shadow baked, anchor = centre.

Outputs (2x art, shown at scale 0.5):
  assets/sprites/village/hd/
    mushroom_home.png, mushroom_home_lv2.png, mushroom_home_lv3.png, mushroom_home_ruin.png
    armory.png, armory_lv2.png, armory_lv3.png, armory_ruin.png
    hut_{farmhand,woodcutter,guard}_lv2.png / _lv3.png / _ruin.png
    market_stall_lv2.png, market_stall_lv3.png, market_stall_ruin.png
    lot_locked_<2..5>.png, lot_defense.png, lot_defense_locked_<2..5>.png   (centred)
    town_hall_board.png                       (Town Hall notice board, bottom-centre)
    blue_banner.png, blue_campfire.png, blue_tower.png, blue_fence.png, blue_totem.png
  assets/sprites/buildings/hd/
    house_red_lv<2..5>.png (+ _dmg1, _dmg2): the Town Hall per village level

BuildSite picks <texture>_lv<N> / _ruin automatically (scenes/village/build_site).
House (the Town Hall) picks house_red_lv<N> by GameState.village_level.

Deterministic. Run from the repo root:
    python3 tools/render_village.py              # everything (~3-4 min on 4 cores)
    python3 tools/render_village.py home lot     # only jobs whose name contains these
    python3 tools/render_village.py --preview    # + contact sheet (PREVIEW_OUT=<png>)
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
from render_buildings import (  # noqa: E402
    Prim, U, Sub, Inter, Bound, Mat, Cam, CapMat, FleshMat, PlankWallMat, BoardMat, StoneMat, MetalMat, GlassMat,
    NoiseMat, DecalMat, BarkMat, RingsMat, EmissiveMat, MushStemMat, LeafMat,
    sd_sphere, sd_ellipsoid, sd_box, sd_cyl, sd_capsule, sd_capsule_taper, sd_torus, sd_torus_front, sd_cone,
    smin, smax, rot_x, rot_y, rot_z, extrude, arch2d, on_wall, cap_sdf, stem_profile_sdf, bsphere, bbox,
    text_mask, icon_mask, hash_scalar, vnoise, fbm, length3, new_scene, render, write_building, write_centred,
    HOUSE_TILT, HUT_BASE_OFF, HOUSE_BASE_OFF, LOT_TILT, HUT_STYLES,
)

ROOT = rb.ROOT
OUT_VILLAGE = rb.OUT_VILLAGE
OUT_BUILDINGS = rb.OUT_BUILDINGS

GOLD = dict(color="#d8a93a", rust="#6b5a2a", rust_amt=0.1, spec=1.0, shin=70.0)


# =============================================================================
# Shared bits
# =============================================================================

def _flag(pole_base, pole_h, color, color2="#f4e8cc", width=34.0, height=22.0, seed=0, pole_r=2.6, wave=0.1):
    """A pole with a waving pennant flag (points to +x). Returns a list of prims."""
    bx, by, bz = pole_base
    pole = Prim(lambda x, y, z: sd_capsule(x, y, z, (0, 0, 0), (0, pole_h, 0), pole_r),
                BoardMat(colors=("#6b4628", "#5a3a22"), width=4.0, axis=1, seed=seed + 1), pos=(bx, by, bz))
    knob = Prim(lambda x, y, z: sd_sphere(x, y - pole_h - 2.5, z, pole_r + 1.8), MetalMat(**GOLD, seed=seed + 2), pos=(bx, by, bz))
    top = pole_h - 2.0

    def pennant(x, y, z):
        t = np.clip(x / width, 0, 1)
        half = height * 0.5 * (1.0 - t * 0.85)
        cy = top - height * 0.5 - t * 4.0
        d2 = np.maximum(np.maximum(-x, x - width), np.abs(y - cy) - half)
        zz = z - np.sin(x * wave + seed) * 3.0
        return extrude(d2, zz, 1.2, 0.4)
    cloth = NoiseMat(color, color, freq=0.08, bump=0.3, stripes=(width * 0.34, (color, color, color2)), seed=seed + 3)
    flag = Prim(pennant, cloth, pos=(bx + pole_r, by, bz))
    return [pole, knob, flag]


def _banner(pos, w, h, color, emblem=None, fg="#f4e8cc", seed=0, M=None):
    """A hanging cloth banner with a notched bottom and an optional emblem."""
    def f(x, y, z):
        d2 = np.maximum(np.abs(x) - w, np.abs(y + h * 0.5) - h * 0.5)
        # Notched bottom: the corners hang lower than the middle.
        d2 = np.maximum(d2, (-h + 12.0 * (1.0 - np.abs(x) / w)) - y)
        zz = z - np.sin(y * 0.08 + seed) * 1.5
        return extrude(d2, zz, 1.3, 0.4)
    if emblem:
        mat = DecalMat(color, fg, icon_mask(emblem), w * 0.8, fg2=fg, seed=seed + 5)
        prim = Prim(lambda x, y, z: f(x, y, z), mat, pos=pos, M=M)
        # Decal mask is centred on the local origin: shift the emblem to the banner middle.
        prim.f = lambda x, y, z, h=h: f(x, y - h * 0.45, z)
        prim.pos = np.asarray(pos, np.float64) + np.array([0.0, -h * 0.45, 0.0])
        return prim
    return Prim(f, NoiseMat(color, color, freq=0.1, bump=0.3, seed=seed), pos=pos, M=M)


def _bunting(a, b, sag, n, colors, seed=0):
    """A string of little triangle flags from a to b (world points), sagging by `sag`."""
    ax, ay, az = a
    bx, by, bz = b
    pts = []
    for i in range(n):
        t = (i + 0.5) / n
        pts.append((ax + (bx - ax) * t, ay + (by - ay) * t - sag * math.sin(math.pi * t), az + (bz - az) * t, i))
    string = Prim(lambda x, y, z: _string_d(x, y, z, a, b, sag), Mat(color="#3a2a1e", spec=0.05))
    flags = []
    for k, c in enumerate(colors):
        sel = [p for p in pts if p[3] % len(colors) == k]
        if not sel:
            continue

        def f(x, y, z, sel=sel):
            d = None
            for px, py, pz, _ in sel:
                lx, ly = x - px, y - py
                tri = np.maximum(np.maximum(-ly - 9.0, ly + 1.0 - 0.0), np.abs(lx) - (ly + 9.0) * 0.45 - 0.0)
                tri = np.maximum(np.maximum(ly - 0.5, -9.0 - ly), np.abs(lx) * 1.0 - (ly + 9.0) * 0.6)
                di = extrude(tri, z - pz, 0.9, 0.3)
                d = di if d is None else np.minimum(d, di)
            return d
        flags.append(Prim(f, NoiseMat(c, c, freq=0.1, bump=0.0, seed=seed + k)))
    return [string] + flags


def _string_d(x, y, z, a, b, sag, r=0.9, n=10):
    d = None
    prev = a
    for i in range(1, n + 1):
        t = i / n
        p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t - sag * math.sin(math.pi * t), a[2] + (b[2] - a[2]) * t)
        di = sd_capsule(x, y, z, prev, p, r)
        d = di if d is None else np.minimum(d, di)
        prev = p
    return d


def _lantern_post(x0, z0, seed, h=70.0):
    iron = MetalMat(seed=seed)
    post = Prim(lambda x, y, z: sd_capsule(x, y, z, (0, 0, 0), (0, h, 0), 2.6),
                BoardMat(colors=("#6b4628", "#5a3a22"), width=4.0, axis=1, seed=seed + 1), pos=(x0, 0, z0))
    arm = Prim(lambda x, y, z: sd_capsule(x, y, z, (0, h - 4, 0), (10, h - 4, 0), 1.6), iron, pos=(x0, 0, z0))
    cage = Prim(lambda x, y, z: smax(sd_box(x - 10, y - h + 16, z, 5.5, 7.5, 5.5, 1.0),
                                     -np.minimum(sd_box(x - 10, y - h + 16, z, 4.0, 6.0, 8.0), sd_box(x - 10, y - h + 16, z, 8.0, 6.0, 4.0)), 0.5),
                iron, pos=(x0, 0, z0))
    glass = Prim(lambda x, y, z: sd_box(x - 10, y - h + 16, z, 4.2, 6.0, 4.2), GlassMat(glow="#ffc070", tint="#5a4630", glow_amt=1.4),
                 pos=(x0, 0, z0))
    roof = Prim(lambda x, y, z: sd_cone(x - 10, y - h + 6, z, 3.0, 8.0, 1.5), iron, pos=(x0, 0, z0))
    return [post, arm, cage, glass, roof]


def _crate(pos, s, seed, M=None, label=None):
    wood = BoardMat(colors=("#b8864a", "#a87840", "#c49254"), width=9.0, axis=0, seed=seed)
    box = Prim(lambda x, y, z: sd_box(x, y - s, z, s, s, s, 1.5), wood, pos=pos, M=M)
    rim = Prim(lambda x, y, z: smax(sd_box(x, y - s, z, s + 0.8, s + 0.8, s + 0.8, 1.5),
                                    -np.minimum(np.minimum(sd_box(x, y - s, z, s - 3, s - 3, s + 3), sd_box(x, y - s, z, s + 3, s - 3, s - 3)),
                                                sd_box(x, y - s, z, s - 3, s + 3, s - 3)), 0.5),
               BoardMat(colors=("#7a5232", "#6b4628"), width=5.0, axis=1, seed=seed + 1), pos=pos, M=M)
    return [box, rim]


def _sandbags(cx, cz, n, r_ring, a0, a1, seed, rows=2):
    sack = NoiseMat("#c8b088", "#a8906a", freq=0.2, bump=1.0, bump_freq=0.6, seed=seed)
    items = []
    for row in range(rows):
        for i in range(n - row):
            t = (i + 0.5 * (row + 1)) / n
            a = a0 + (a1 - a0) * t
            items.append((cx + math.sin(a) * r_ring, 6.5 + row * 10.5, cz + math.cos(a) * r_ring, a))

    def f(x, y, z):
        d = None
        for px, py, pz, a in items:
            ca, sa = math.cos(a), math.sin(a)
            lx = (x - px) * ca - (z - pz) * sa
            lz = (x - px) * sa + (z - pz) * ca
            di = sd_ellipsoid(lx, y - py, lz, 13.0, 6.5, 8.0)
            d = di if d is None else np.minimum(d, di)
        return d
    return Prim(f, sack)


def _rifle(base, lean, seed, yaw=0.0):
    """A rifle standing on its stock (for weapon racks)."""
    wood = BoardMat(colors=("#7a4a26", "#6a3e1e"), width=3.0, axis=1, seed=seed)
    metal = MetalMat(color="#3a3c40", spec=0.9, shin=60, seed=seed + 1)
    M = rot_y(yaw) @ rot_z(lean)
    stock = Prim(lambda x, y, z: sd_box(x, y - 10, z, 3.2, 10.0, 2.0, 1.0), wood, pos=base, M=M)
    body = Prim(lambda x, y, z: sd_box(x, y - 26, z, 2.2, 8.0, 1.8, 0.6), wood, pos=base, M=M)
    barrel = Prim(lambda x, y, z: sd_capsule(x, y, z, (0, 30, 0), (0, 58, 0), 1.2), metal, pos=base, M=M)
    return [stock, body, barrel]


def _ruin(capc, seed, r_bot=60.0, cap_rx=132.0, wall=None, extra_mat=None):
    """Generic small-building ruin: jagged stump, fallen cap shard, planks, stones."""
    new_scene()
    cap_mat = CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed, damage=3, spot_freq=0.03, spot_size=0.33,
                     spot_keep=0.35, height_span=100.0)
    flesh = FleshMat(scorch=0.7)
    wall = wall or MushStemMat(seed=seed + 1)
    stone = StoneMat(freq=0.1, seed=seed + 2, moss=0.3, damage=2)
    board = BoardMat(colors=("#6a4a2e", "#5c3f26", "#77553a"), width=22.0, axis=0, seed=seed + 3, damage=3)
    n_pl = 14

    def stump_f(x, y, z):
        th = np.arctan2(x, z)
        k = np.floor((th / (2 * np.pi) + 0.5) * n_pl)
        hh = 18.0 + 52.0 * rb.hash01(k.astype(np.int32), np.zeros_like(k, np.int32), np.zeros_like(k, np.int32), seed + 9) ** 1.4
        base = stem_profile_sdf(r_bot, r_bot * 0.9, 120.0, shell=8.0)(x, y, z)
        return np.maximum(base, (y - hh) * 0.7)
    parts = [Prim(stump_f, wall)]
    capM = rot_z(0.35) @ rot_x(-0.7)
    cap = Prim(cap_sdf(cap_rx * 0.8, cap_rx * 0.5, 30.0, 14.0, rz=cap_rx * 0.7), cap_mat, pos=(-28.0, 40.0, -46.0), M=capM)
    bites = U(Prim(lambda x, y, z: sd_sphere(x, y, z, 40.0), flesh, pos=(-120.0, 60.0, -30.0)),
              Prim(lambda x, y, z: sd_sphere(x, y, z, 28.0), flesh, pos=(40.0, 20.0, 10.0)))
    parts.append(Sub(cap, bites, k=4.0))
    rng = np.random.default_rng(seed)
    for i in range(5):
        a = rng.uniform(-1.3, 1.3)
        r = rng.uniform(r_bot + 18, r_bot + 60)
        parts.append(Prim(lambda x, y, z, ln=rng.uniform(20, 34): sd_box(x, y, z, ln, 3.2, 8.0, 1.2), board,
                          pos=(r * math.sin(a), 5.0 + rng.uniform(0, 6), r * math.cos(a)),
                          M=rot_y(rng.uniform(0, 3)) @ rot_z(rng.uniform(-0.25, 0.25))))
    for i in range(7):
        a = rng.uniform(-1.4, 1.4)
        r = rng.uniform(r_bot - 5, r_bot + 50)
        parts.append(Prim(lambda x, y, z, s_=rng.uniform(5, 9): sd_ellipsoid(x, y, z, s_ * 1.3, s_, s_ * 1.1), stone,
                          pos=(r * math.sin(a), 3.0, r * math.cos(a)), M=rot_y(rng.uniform(0, 3))))
    chunk = CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed + 4, damage=2, spot_freq=0.05, spot_size=0.33, height_span=30.0)
    for i, (x0, z0, a, b, c_) in enumerate(((90, 50, 22, 11, 16), (-95, 70, 17, 9, 13), (50, 95, 14, 8, 11))):
        M = rot_y(i * 1.4 + 0.3)
        shard = Prim(lambda x, y, z, a=a, b=b, c_=c_: sd_ellipsoid(x, y, z, a, b, c_), chunk, pos=(x0, 3.0, z0), M=M)
        parts.append(Sub(shard, Prim(lambda x, y, z, a=a: sd_box(x - a * 0.9, y, z, a * 0.6, 30.0, 30.0), flesh, pos=(x0, 3.0, z0), M=M)))
    if extra_mat is not None:
        parts += extra_mat
    scene = U(*parts)
    return Inter(scene, Prim(lambda x, y, z: -y, stone))


def wall_r(r_bot, r_top, h, bulge, y):
    """Radius of a stem_profile_sdf wall at height y (to put windows ON the wall)."""
    t = min(max(y / h, 0.0), 1.0)
    return (r_bot + (r_top - r_bot) * t + bulge * math.sin(math.pi * t)) * 0.97


def _render_building(scene, W=320, H=320, base_off=HUT_BASE_OFF, bounds=(-180, 180, -5, 300, -160, 160), pad=(340, 210)):
    cam = Cam(W, H, (W / 2, H - base_off), tilt=HOUSE_TILT)
    res = render(scene, cam, bounds=bounds, shadow_pad=pad, shadow_center=(0.0, base_off))
    return res, cam


# =============================================================================
# Job huts: level 2 / 3 add-ons, ruins
# =============================================================================

HUT_ACCENT = {
    "hut_farmhand": ("#d42a22", "#f0c030"),
    "hut_woodcutter": ("#8a5a30", "#f0d8a0"),
    "hut_guard": ("#c42020", "#f2f0ea"),
}


def _annex(x0, z0, scale, capc, seed, wall_col=("#f6e4c2", "#d4b68c"), window=True):
    """A small side mushroom room (annex) for upgraded buildings."""
    cap_mat = CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed, spot_freq=0.04, spot_size=0.33, spot_keep=0.35, height_span=60.0)
    wall = MushStemMat(seed=seed + 1, color=wall_col[0], dark=wall_col[1])
    r_bot, h = 34.0 * scale, 70.0 * scale
    parts = [Prim(stem_profile_sdf(r_bot, r_bot * 0.9, h, bulge=3.0), wall, pos=(x0, 0, z0)),
             Prim(cap_sdf(72.0 * scale, 46.0 * scale, 24.0 * scale, 11.0 * scale, rz=62.0 * scale), cap_mat, pos=(x0, h + 12 * scale, z0))]
    if window:
        trim = BoardMat(colors=("#8a5a33", "#7b4f2c"), width=8.0, axis=0, seed=seed + 2)
        th = 0.35 if x0 > 0 else -0.35
        wpos, M = on_wall(th, r_bot - 1.0, h * 0.55)
        wpos = (wpos[0] + x0, wpos[1], wpos[2] + z0)
        parts.append(Prim(lambda x, y, z: sd_torus_front(x, y, z, 9.0 * scale, 2.8), trim, pos=wpos, M=M))
        gpos = (wpos[0] - math.sin(th) * 2.0, wpos[1], wpos[2] - math.cos(th) * 2.0)
        parts.append(Prim(lambda x, y, z: sd_cyl(x, z, y, 9.0 * scale, 1.8), GlassMat(glow="#ffb35c", seed=seed + 3), pos=gpos, M=M))
    return parts


def build_hut_level(name, level):
    """The v0.6 hut + level add-ons (bigger silhouette, flags, annexes, gold trim)."""
    base = rb.build_hut(name)          # new_scene() inside: PRIMS restart
    st = HUT_STYLES[name]
    seed = st["seed"] + 40 * level
    capc = st["cap"]
    acc, acc2 = HUT_ACCENT[name]
    cy, C = 134.0, dict(rx=132.0, ry_up=84.0)
    parts = [base]
    # Lv 2: a side annex (back right), a pennant on the cap, a lantern post.
    parts += _annex(104.0, -44.0, 0.95 if level == 2 else 1.1, capc, seed + 1)
    parts += _flag((0.0, cy + C["ry_up"] - 6.0, -6.0), 52.0 if level == 2 else 64.0, acc, acc2, seed=seed + 2)
    parts += _lantern_post(-112.0, 40.0, seed + 3)
    if level >= 3:
        # Lv 3: a second annex (back left), a gold ring round the cap, side banners.
        parts += _annex(-108.0, -52.0, 0.9, capc, seed + 4)
        gold = MetalMat(**GOLD, seed=seed + 5)
        parts.append(Prim(lambda x, y, z: sd_torus(x / 1.0, (y - cy + 14.0) * 1.0, z * (132.0 / 112.0), 128.0, 3.6), gold))
        for sx in (-1.0, 1.0):
            pos, M = on_wall(sx * 0.62, 61.0, 118.0)
            parts.append(_banner(pos, 11.0, 44.0, acc, seed=seed + 6 + int(sx), M=M))
        if name == "hut_farmhand":
            hay = NoiseMat("#e2c25a", "#b8963a", freq=0.15, bump=1.0, bump_freq=0.5, bump_amt=2.0)
            parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 20.0, 12.0, 14.0, 6.0), hay, pos=(70.0, 12.0, 62.0), M=rot_y(-0.3)))
        elif name == "hut_woodcutter":
            parts.append(rb._log_pile(84.0, 58.0, seed + 7, rows=((-0.5, 0), (0.5, 0), (0, 1)), r=8.0, ln=20.0))
        elif name == "hut_guard":
            parts.append(_sandbags(0.0, 0.0, 6, 92.0, 0.55, 1.35, seed + 8))
            parts.append(_sandbags(0.0, 0.0, 6, 92.0, -1.35, -0.55, seed + 9))
    return U(*parts)


def render_hut_level(name, level):
    return _render_building(build_hut_level(name, level), W=400, H=360, bounds=(-200, 200, -5, 300, -170, 170), pad=(360, 220))


def render_hut_ruin(name):
    st = HUT_STYLES[name]
    return _render_building(_ruin(st["cap"], st["seed"] + 500), W=360, H=240, bounds=(-180, 180, -5, 160, -160, 160))


# =============================================================================
# Market stall levels
# =============================================================================

def build_stall_level(level):
    base = rb.build_market_stall()
    seed = 960 + level * 10
    parts = [base]
    parts += _flag((-112.0, 182.0, -20.0), 40.0, "#c92a24", "#f3e8d2", seed=seed)
    parts += _flag((112.0, 182.0, -20.0), 40.0, "#f0c030", "#c92a24", seed=seed + 5)
    parts += _crate((-150.0, 0.0, 30.0), 13.0, seed + 1, M=rot_y(0.3))
    if level >= 3:
        parts += _bunting((-112.0, 176.0, -20.0), (112.0, 176.0, -20.0), 20.0, 9, ("#c92a24", "#f0c030", "#3a68e8"), seed=seed + 2)
        parts += _crate((150.0, 0.0, 34.0), 12.0, seed + 3, M=rot_y(-0.2))
        parts += _crate((146.0, 24.0, 30.0), 9.0, seed + 4, M=rot_y(0.4))
        coin = MetalMat(**GOLD, seed=seed + 6)
        parts.append(Prim(lambda x, y, z: np.minimum(sd_cyl(x, y - 4, z, 12.0, 4.0, 1.0), sd_cyl(x - 4, y - 11, z + 2, 9.0, 3.0, 1.0)),
                          coin, pos=(-140.0, 26.0, 30.0)))
    return U(*parts)


def render_stall_level(level):
    return _render_building(build_stall_level(level), W=380, H=340, bounds=(-190, 190, -5, 240, -70, 80), pad=(340, 190))


def render_stall_ruin():
    capc = ("#c92a24", "#d83a2c", "#8a1a14", "#f3e8d2")
    return _render_building(_ruin(capc, 1950, r_bot=40.0, cap_rx=110.0), W=360, H=240, bounds=(-180, 180, -5, 160, -160, 160))


# =============================================================================
# Mushroom Home (villager housing)
# =============================================================================

HOME_CAP = ("#e0563a", "#f07a52", "#a8301c", "#f6ead0")


def build_mushroom_home(level):
    new_scene()
    seed = 1200 + level * 7
    cap_mat = CapMat(*HOME_CAP, seed=seed, spot_freq=0.03, spot_size=0.36, spot_keep=0.32, height_span=110.0, gloss=0.6)
    wall = MushStemMat(seed=seed + 1, color="#f7e6c6", dark="#d8bc92")
    door_mat = BoardMat(colors=("#5f8a3a", "#527a32", "#6a9642"), width=11.0, axis=1, seed=seed + 2)
    trim = BoardMat(colors=("#8a5a33", "#7b4f2c"), width=8.0, axis=0, seed=seed + 3)
    glass = GlassMat(glow="#ffbe6a", seed=seed + 4)
    r_bot = 54.0
    h = 112.0 if level == 1 else (138.0 if level == 2 else 160.0)
    stem = Prim(stem_profile_sdf(r_bot, r_bot - 6.0, h, bulge=5.0), wall)
    door_hw, door_sh = 20.0, 44.0
    stem = Sub(stem, Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 1, door_sh), z - 56.0, 18.0), wall))
    panel = Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 1.5, door_sh), z, 3.0, 0.8), door_mat, pos=(0, 0, r_bot - 5.0))
    knob = Prim(lambda x, y, z: sd_sphere(x - 11, y - 28, z - 5.0, 2.8), MetalMat(**GOLD), pos=(0, 0, r_bot - 5.0))
    frame = Prim(lambda x, y, z: smax(extrude(np.abs(arch2d(x, y, door_hw + 4.0, door_sh)) - 4.0, z, 5.0, 1.2), -y, 2.0),
                 trim, pos=(0, 0, r_bot - 1.0))
    step = Prim(lambda x, y, z: sd_box(x, y, z, 26.0, 3.5, 9.0, 2.0), StoneMat(freq=0.12, seed=seed + 5, moss=0.5), pos=(0, 2.5, r_bot + 6.0))
    parts = [stem, panel, knob, frame, step]
    windows = [(-0.8, 66.0, 12.0), (0.78, 62.0, 11.0)]
    if level >= 2:
        windows.append((0.0, 106.0, 12.0))
    if level >= 3:
        windows.append((-0.55, 134.0, 10.0))
    for i, (th, wy, wr) in enumerate(windows):
        pos, M = on_wall(th, wall_r(r_bot, r_bot - 6.0, h, 5.0, wy) + 0.5, wy)
        parts.append(Prim(lambda x, y, z, wr=wr: sd_torus_front(x, y, z, wr, 3.4), trim, pos=pos, M=M))
        gpos = (pos[0] - math.sin(th) * 3.0, pos[1], pos[2] - math.cos(th) * 3.0)
        parts.append(Prim(lambda x, y, z, wr=wr: sd_cyl(x, z, y, wr, 2.0), glass, pos=gpos, M=M))
        parts.append(Prim(lambda x, y, z, wr=wr: np.minimum(sd_box(x, y, z, 1.2, wr - 1, 1.4), sd_box(x, y, z, wr - 1, 1.2, 1.4)), trim,
                          pos=(pos[0] - math.sin(th) * 1.5, pos[1], pos[2] - math.cos(th) * 1.5), M=M))
    # flower box under the left window
    pos, M = on_wall(-0.8, wall_r(r_bot, r_bot - 6.0, h, 5.0, 45.0) + 7.0, 66.0 - 12.0 - 9.0)
    parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 18.0, 5.5, 6.0, 1.2), BoardMat(colors=("#9b3b26", "#8a3320"), width=8.0, axis=0, seed=seed + 6), pos=pos, M=M))
    fl = [(-13 + i * 6.5, 8 + hash_scalar(i, seed=seed) * 4, (hash_scalar(i, seed=seed + 1) - 0.5) * 4) for i in range(5)]
    parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_sphere(x - a, y - b, z - c, 3.8) for a, b, c in fl]), axis=0),
                      NoiseMat("#f2c230", "#ff8a3a", freq=0.4, spec=0.3, shin=20.0), pos=pos, M=M))
    # cap
    cy = h + 16.0
    rx = 104.0 if level == 1 else (114.0 if level == 2 else 122.0)
    parts.append(Prim(cap_sdf(rx, 78.0 + level * 4, 36.0, 16.0, rz=rx * 0.86), cap_mat, pos=(0, cy, 0)))
    # chimney
    chim = StoneMat(colors=("#9a5a44", "#8a4c3a", "#a86a50", "#7a4232"), freq=0.12, seed=seed + 7, moss=0.3, mortar_w=0.12)
    ch_x, ch_z = (-62.0, -30.0)
    parts.append(Prim(lambda x, y, z: sd_cyl(x, y - 30, z, 10.0, 30.0, 1.5), chim, pos=(ch_x, cy + 20.0, ch_z), M=rot_z(0.1)))
    parts.append(Prim(lambda x, y, z: sd_torus(x, y - 60, z, 10.0, 3.2), chim, pos=(ch_x, cy + 20.0, ch_z), M=rot_z(0.1)))
    # a mailbox / welcome sign
    mb = BoardMat(colors=("#3a68e8", "#2f58c8"), width=8.0, axis=0, seed=seed + 8)
    parts.append(Prim(lambda x, y, z: sd_capsule(x, y, z, (0, 0, 0), (0, 34, 0), 2.0), trim, pos=(74.0, 0, 46.0)))
    parts.append(Prim(lambda x, y, z: sd_box(x, y - 38, z, 8.0, 6.0, 5.0, 2.0), mb, pos=(74.0, 0, 46.0)))
    if level >= 2:
        # side annex + clothes line
        parts += _annex(-96.0, -40.0, 0.85, HOME_CAP, seed + 9, wall_col=("#f7e6c6", "#d8bc92"))
        parts += _bunting((52.0, 70.0, 20.0), (120.0, 62.0, -10.0), 8.0, 4, ("#f4f0e8", "#5a8ae8", "#f2c230"), seed=seed + 10)
        parts.append(Prim(lambda x, y, z: sd_capsule(x, y, z, (0, 0, 0), (0, 64, 0), 2.0), trim, pos=(120.0, 0, -10.0)))
    if level >= 3:
        # balcony with a little rail, and a second annex
        parts += _annex(98.0, -52.0, 0.8, HOME_CAP, seed + 11, wall_col=("#f7e6c6", "#d8bc92"))
        bal_y = 118.0
        parts.append(Prim(lambda x, y, z: smax(sd_cyl(x, y - bal_y, z, r_bot + 12.0, 2.5, 1.0), -z + 10.0, 2.0),
                          BoardMat(colors=("#a8763e", "#9a6a36"), width=6.0, axis=0, seed=seed + 12)))
        rail = BoardMat(colors=("#8a5a33", "#7b4f2c"), width=4.0, axis=1, seed=seed + 13)
        posts = [(math.sin(a) * (r_bot + 10.0), math.cos(a) * (r_bot + 10.0)) for a in np.linspace(-1.1, 1.1, 9)]
        parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_capsule(x, y, z, (px, bal_y, pz), (px, bal_y + 14.0, pz), 1.5) for px, pz in posts]), axis=0), rail))
        parts.append(Prim(lambda x, y, z: smax(sd_torus(x, y - bal_y - 14.0, z, r_bot + 10.0, 1.8), -z + 16.0, 2.0), rail))
        parts += _flag((0.0, cy + 82.0 + level * 4 - 8.0, -6.0), 44.0, "#e0563a", "#f6ead0", seed=seed + 14)
    return U(*parts)


def render_mushroom_home(level):
    return _render_building(build_mushroom_home(level), W=360, H=380, bounds=(-180, 180, -5, 340, -160, 160), pad=(340, 220))


def render_home_ruin():
    return _render_building(_ruin(HOME_CAP, 1290, r_bot=54.0, cap_rx=112.0), W=340, H=240, bounds=(-170, 170, -5, 160, -150, 150))


# =============================================================================
# Armory (militia weapons)
# =============================================================================

ARMORY_CAP = ("#4f6a3a", "#6a8a4c", "#2e4222", "#d8d0a8")


def build_armory(level):
    new_scene()
    seed = 1300 + level * 9
    cap_mat = CapMat(*ARMORY_CAP, seed=seed, spot_freq=0.025, spot_size=0.3, spot_keep=0.3, height_span=110.0, gloss=0.4)
    stone = StoneMat(colors=("#c4bcaa", "#b0a894", "#d2cab6", "#a39b88"), freq=0.07, seed=seed + 1, moss=0.25)
    door_mat = BoardMat(colors=("#7a5232", "#6b4628", "#84603a"), width=12.0, axis=1, seed=seed + 2)
    iron = MetalMat(color="#3a3a3e", seed=seed + 3)
    trim = BoardMat(colors=("#6b4628", "#5a3a22"), width=8.0, axis=0, seed=seed + 4)
    r_bot, h = 70.0, 124.0
    body = Prim(stem_profile_sdf(r_bot, r_bot - 4.0, h, bulge=2.0), stone)
    door_hw, door_sh = 26.0, 46.0
    body = Sub(body, Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 1, door_sh), z - 72.0, 18.0), stone))
    panel = Prim(lambda x, y, z: extrude(arch2d(x, y, door_hw - 1.5, door_sh), z, 3.0, 0.8), door_mat, pos=(0, 0, r_bot - 5.0))
    straps = Prim(lambda x, y, z: np.minimum(sd_box(x, y - 16, z - 3.5, door_hw - 4, 2.6, 1.3, 0.6), sd_box(x, y - 44, z - 3.5, door_hw - 6, 2.6, 1.3, 0.6)),
                  iron, pos=(0, 0, r_bot - 5.0))
    parts = [body, panel, straps]
    # crossed-rifles plaque over the door
    ppos = (0.0, door_sh + door_hw + 20.0, wall_r(r_bot, r_bot - 4.0, h, 2.0, 92.0) + 1.0)
    parts.append(Prim(lambda x, y, z: sd_cyl(x, z, y, 17.0, 2.6, 1.0), DecalMat("#d8d0a8", "#2e2a26", icon_mask("shield"), 17.0, fg2="#c42020"), pos=ppos))
    # slit windows
    for th in (-0.85, 0.85):
        pos, M = on_wall(th, wall_r(r_bot, r_bot - 4.0, h, 2.0, 70.0) - 1.0, 70.0)
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 4.0, 13.0, 6.0, 1.0), Mat(color="#141010", spec=0.0), pos=pos, M=M))
        gpos = (pos[0] + math.sin(th) * 4.5, pos[1], pos[2] + math.cos(th) * 4.5)
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 3.2, 12.0, 1.0), GlassMat(glow="#ffb35c", seed=seed + 5), pos=gpos, M=M))
    # flat-ish helmet cap
    cy = h + 10.0
    parts.append(Prim(cap_sdf(112.0, 52.0, 22.0, 12.0, rz=98.0), cap_mat, pos=(0, cy, 0)))
    parts.append(Prim(lambda x, y, z: sd_torus(x, y - cy + 8.0, z * (112.0 / 98.0), 108.0, 4.0), iron))
    # weapon rack on the right, sandbags on the left, ammo crates
    rack_x, rack_z = 96.0, 30.0
    parts.append(Prim(lambda x, y, z: np.minimum(sd_box(x, y - 4, z, 26.0, 3.0, 6.0, 1.0), sd_box(x, y - 44, z + 4, 26.0, 2.5, 3.0, 1.0)),
                      trim, pos=(rack_x, 0, rack_z)))
    for i in range(4 if level == 1 else 5):
        parts += _rifle((rack_x - 20.0 + i * 10.0, 6.0, rack_z - 2.0), 0.08, seed + 10 + i)
    parts.append(_sandbags(0.0, 0.0, 5, r_bot + 30.0, -1.45, -0.7, seed + 20))
    parts += _crate((-56.0, 0.0, 86.0), 11.0, seed + 21, M=rot_y(0.25))
    if level >= 2:
        parts += _crate((-80.0, 0.0, 70.0), 10.0, seed + 22, M=rot_y(-0.2))
        parts += _crate((-62.0, 22.0, 82.0), 8.0, seed + 23, M=rot_y(0.5))
        parts += _flag((0.0, cy + 46.0, -8.0), 54.0, "#c42020", "#f2f0ea", seed=seed + 24)
        parts += _annex(-108.0, -44.0, 0.85, ARMORY_CAP, seed + 25, wall_col=("#a8a49a", "#8a867c"), window=False)
    if level >= 3:
        # lookout platform on top + a second flag + more sandbags
        plat_y = cy + 46.0
        wood = BoardMat(colors=("#8a5a33", "#7b4f2c"), width=6.0, axis=0, seed=seed + 26)
        parts.append(Prim(lambda x, y, z: sd_cyl(x, y - plat_y, z, 40.0, 3.0, 1.0), wood))
        posts = [(math.sin(a) * 38.0, math.cos(a) * 38.0) for a in np.linspace(0, 2 * math.pi, 9)[:-1]]
        parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_capsule(x, y, z, (px, plat_y, pz), (px, plat_y + 16.0, pz), 1.8) for px, pz in posts]), axis=0), wood))
        parts.append(Prim(lambda x, y, z: sd_torus(x, y - plat_y - 16.0, z, 38.0, 2.0), wood))
        parts.append(_sandbags(0.0, 0.0, 5, r_bot + 30.0, 0.7, 1.45, seed + 27))
        parts += _annex(108.0, -50.0, 0.8, ARMORY_CAP, seed + 28, wall_col=("#a8a49a", "#8a867c"), window=False)
    return U(*parts)


def render_armory(level):
    return _render_building(build_armory(level), W=380, H=360, bounds=(-190, 190, -5, 320, -170, 170), pad=(360, 220))


def render_armory_ruin():
    stone_wall = StoneMat(freq=0.07, seed=1391, moss=0.2, damage=2)
    return _render_building(_ruin(ARMORY_CAP, 1390, r_bot=70.0, cap_rx=118.0, wall=stone_wall), W=360, H=240,
                            bounds=(-180, 180, -5, 160, -160, 160))


# =============================================================================
# Town Hall (your house) per village level
# =============================================================================

def _tower(x0, z0, h, capc, seed, r=34.0, flag=None):
    stone = StoneMat(colors=("#a29a8c", "#8f897e", "#b3aa99", "#7d776d"), freq=0.09, seed=seed, moss=0.35)
    cap_mat = CapMat(capc[0], capc[1], capc[2], capc[3], seed=seed + 1, spot_freq=0.04, spot_size=0.34, spot_keep=0.3, height_span=70.0)
    parts = [Prim(stem_profile_sdf(r, r - 4.0, h, bulge=1.5), stone, pos=(x0, 0, z0)),
             Prim(cap_sdf(r + 22.0, 58.0, 18.0, 10.0, rz=r + 18.0, droop=6.0), cap_mat, pos=(x0, h + 8.0, z0))]
    # crenel ring under the cap
    parts.append(Prim(lambda x, y, z: sd_torus(x, y - h + 4.0, z, r + 1.0, 4.0), stone, pos=(x0, 0, z0)))
    for th in (-0.5, 0.5):
        pos, M = on_wall(th, r - 1.0, h * 0.62)
        pos = (pos[0] + x0, pos[1], pos[2] + z0)
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 3.6, 10.0, 5.0, 1.0), Mat(color="#141010"), pos=pos, M=M))
        gpos = (pos[0] - math.sin(th) * 3.0, pos[1], pos[2] - math.cos(th) * 3.0)
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 2.8, 9.0, 1.0), GlassMat(glow="#ffb35c", seed=seed + 2), pos=gpos, M=M))
    if flag:
        parts += _flag((x0, h + 60.0, z0), 40.0, flag[0], flag[1], seed=seed + 3)
    return parts


def _crown(cy, seed):
    """A golden crown sitting on top of the cap (cy = bottom of the band)."""
    gold = MetalMat(**GOLD, seed=seed)
    gem_r = Mat(color="#d42030", spec=1.0, shin=90.0)
    gem_b = Mat(color="#2a60e0", spec=1.0, shin=90.0)
    R, hh = 50.0, 13.0
    parts = [Prim(lambda x, y, z: smax(sd_cyl(x, y - hh, z, R, hh, 2.0), -sd_cyl(x, y - hh, z, R - 6.0, hh + 4.0), 1.0), gold, pos=(0, cy, 0))]
    spikes = [(math.sin(a) * (R - 3.0), math.cos(a) * (R - 3.0)) for a in np.linspace(0, 2 * math.pi, 9)[:-1]]
    parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_cone(x - a, y - 2 * hh - 13.0, z - b, 13.0, 10.0, 1.5) for a, b in spikes]), axis=0),
                      gold, pos=(0, cy, 0)))
    parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_sphere(x - a, y - 2 * hh - 28.0, z - b, 5.0) for a, b in spikes]), axis=0), gold, pos=(0, cy, 0)))
    gems = [(math.sin(a) * (R + 0.5), math.cos(a) * (R + 0.5)) for a in (-0.7, 0.0, 0.7)]
    parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_sphere(x - a, y - hh, z - b, 6.0) for a, b in gems[::2]]), axis=0), gem_b, pos=(0, cy, 0)))
    parts.append(Prim(lambda x, y, z: sd_sphere(x - gems[1][0], y - hh, z - gems[1][1], 7.5), gem_r, pos=(0, cy, 0)))
    return parts


def build_town_hall(level, dmg=0):
    base = rb.build_house("red", dmg)       # new_scene() inside
    S, C = rb.HOUSE_STEM, rb.HOUSE_CAP
    seed = 3000 + level * 13 + dmg
    capc = ("#d8201f", "#e8483a", "#9d1414", "#f3e5c6")
    parts = [base]
    cap_top = C["y"] + C["ry_up"]
    # Lv 2+: pennant on the cap, red/gold banners on the walls, bunting across the front.
    parts += _flag((0.0, cap_top - 10.0, -10.0), 70.0, "#d8201f", "#f2c230", seed=seed + 1)
    for sx in (-1.0, 1.0):
        pos, M = on_wall(sx * 0.42, S["r_bot"] + 1.0, 214.0)
        parts.append(_banner(pos, 15.0, 62.0, "#c41c1c", emblem="flower", fg="#f2c230", seed=seed + 2 + int(sx), M=M))
    parts += _bunting((-150.0, C["y"] - 40.0, 92.0), (150.0, C["y"] - 40.0, 92.0), 30.0, 11,
                      ("#d8201f", "#f2c230", "#f4ead2"), seed=seed + 4)
    if level >= 3:
        # A stone tower behind on the left + a gold ring on the cap.
        parts += _tower(-170.0, -120.0, 250.0, capc, seed + 5, flag=("#f2c230", "#d8201f") if level >= 5 else None)
        gold = MetalMat(**GOLD, seed=seed + 6)
        parts.append(Prim(lambda x, y, z: sd_torus(x, (y - C["y"] + 22.0), z * (C["rx"] / C["rz"]), C["rx"] - 6.0, 5.0), gold))
    if level >= 4:
        # A second tower (right) and a TOWN HALL sign over the door.
        parts += _tower(172.0, -126.0, 290.0, capc, seed + 7, r=36.0, flag=("#d8201f", "#f2c230") if level >= 5 else None)
        tm = text_mask("TOWN HALL", size=110, pad=8)
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 62.0, 13.0, 3.0, 1.5),
                          BoardMat(colors=("#2e3a2c", "#34402f"), width=40.0, axis=0, seed=seed + 8, grain=0.3, text_mask=tm,
                                   text_col="#f2c230", text_rect=(-56.0, -9.5, 56.0, 9.5)),
                          pos=(0.0, 176.0, S["r_bot"] + 4.0)))
        gold = MetalMat(**GOLD, seed=seed + 9)
        parts.append(Prim(lambda x, y, z: smax(sd_box(x, y, z, 65.0, 16.0, 2.0, 1.5), -sd_box(x, y, z, 61.0, 12.0, 4.0), 0.5), gold,
                          pos=(0.0, 176.0, S["r_bot"] + 5.0)))
    if level >= 5:
        # A golden crown on top and big banners.
        parts += _crown(cap_top - 8.0, seed + 10)
        for sx in (-1.0, 1.0):
            pos, M = on_wall(sx * 1.05, S["r_bot"] + 1.0, 200.0)
            parts.append(_banner(pos, 13.0, 84.0, "#f2c230", emblem="flower", fg="#c41c1c", seed=seed + 11 + int(sx), M=M))
    return U(*parts)


def render_town_hall(level, dmg):
    H, W = 600, 600
    cam = Cam(W, H, (W / 2, H - HOUSE_BASE_OFF), tilt=HOUSE_TILT)
    res = render(build_town_hall(level, dmg), cam, bounds=(-280, 280, -10, 520, -230, 230), shadow_pad=(460, 320),
                 shadow_center=(0.0, HOUSE_BASE_OFF))
    return res, cam


# =============================================================================
# Town Hall notice board (E: town menu)
# =============================================================================

def build_town_hall_board():
    new_scene()
    seed = 3500
    wood = BoardMat(colors=("#8a5a33", "#7b4f2c"), width=6.0, axis=1, seed=seed)
    board_wood = BoardMat(colors=("#b8864a", "#a87840", "#c49254"), width=14.0, axis=0, seed=seed + 1)
    parts = [Prim(lambda x, y, z: sd_capsule(x, y, z, (-44, 0, 0), (-44, 112, 0), 4.0), wood),
             Prim(lambda x, y, z: sd_capsule(x, y, z, (44, 0, 0), (44, 112, 0), 4.0), wood),
             Prim(lambda x, y, z: sd_box(x, y - 78, z, 50.0, 30.0, 3.0, 1.5), board_wood)]
    # little roof
    parts.append(Prim(lambda x, y, z: smax(sd_box(x, y - 118, z, 60.0, 14.0, 12.0, 2.0), (y - 118) * 0.9 + np.abs(z) * 0.9 - 6.0, 2.0),
                      CapMat("#d8201f", "#e8483a", "#9d1414", "#f3e5c6", seed=seed + 2, spot_freq=0.06, spot_size=0.34, height_span=30.0)))
    # header sign
    tm = text_mask("TOWN HALL", size=110, pad=8)
    parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 46.0, 9.0, 2.5, 1.2),
                      BoardMat(colors=("#2e3a2c", "#34402f"), width=40.0, axis=0, seed=seed + 3, grain=0.3, text_mask=tm,
                               text_col="#f2c230", text_rect=(-42.0, -6.5, 42.0, 6.5)), pos=(0.0, 98.0, 3.5)))
    # pinned notes
    paper = NoiseMat("#f4ecd8", "#e0d4b4", freq=0.2, bump=0.2, seed=seed + 4)
    notes = [(-26.0, 72.0, 0.1), (2.0, 68.0, -0.08), (28.0, 74.0, 0.12), (-10.0, 56.0, 0.05)]
    for i, (nx_, ny_, rz) in enumerate(notes):
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 10.0, 12.0, 0.6, 0.3), paper, pos=(nx_, ny_, 3.6), M=rot_z(rz)))
        parts.append(Prim(lambda x, y, z: sd_sphere(x, y, z, 1.8), Mat(color="#d42a22", spec=0.6, shin=40.0), pos=(nx_, ny_ + 10.0, 4.6)))
    # scribbles on the notes
    ink = Mat(color="#3a3a40")
    lines = []
    for nx_, ny_, rz in notes:
        for k in range(3):
            lines.append((nx_ - 6.0, ny_ + 4.0 - k * 4.5, nx_ + 6.0 - (k == 2) * 4.0))
    parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_box(x - (a + b) / 2, y - yy, z - 4.3, (b - a) / 2, 0.6, 0.3) for a, yy, b in lines]), axis=0), ink))
    # a bell on the right post
    parts.append(Prim(lambda x, y, z: sd_cone(x - 56, y - 86, z, 7.0, 8.0, 3.0), MetalMat(**GOLD, seed=seed + 5)))
    parts.append(Prim(lambda x, y, z: sd_capsule(x, y, z, (44, 96, 0), (56, 96, 0), 1.5), MetalMat(seed=seed + 6)))
    parts.append(Prim(lambda x, y, z: sd_box(x, y - 3, z, 58.0, 3.0, 12.0, 1.5), StoneMat(freq=0.15, seed=seed + 7, moss=0.4)))
    return U(*parts)


def render_town_hall_board():
    return _render_building(build_town_hall_board(), W=200, H=200, base_off=12, bounds=(-90, 90, -5, 160, -40, 40), pad=(160, 110))


# =============================================================================
# Lots: locked village lots, defense lots
# =============================================================================

def _lot_patch(seed, grass=False, stone=False):
    dirt = NoiseMat("#8a6542", "#6e4e32", freq=0.04, bump=1.0, bump_freq=0.25, bump_amt=2.0, seed=seed)
    parts = [Prim(lambda x, y, z: sd_ellipsoid(x, y, z, 128.0, 5.0, 96.0), dirt, pos=(0, -1.0, 0))]
    if stone:
        cob = StoneMat(colors=("#9d968a", "#8d8a83", "#aaa397", "#7b776f"), freq=0.08, seed=seed + 1, moss=0.25, mortar_w=0.1)
        parts.append(Prim(lambda x, y, z: smax(sd_cyl(x, y, z * 1.25, 96.0, 2.5, 1.5), -y - 3.0, 1.0), cob, pos=(0, 1.0, 0)))
    if grass:
        moss = NoiseMat("#4f7a26", "#7da83a", freq=0.15, bump=1.0, bump_freq=0.6, bump_amt=1.5, seed=seed + 2)
        rng = np.random.default_rng(seed)
        tufts = [(rng.uniform(-95, 95), rng.uniform(-60, 60), rng.uniform(7, 14)) for _ in range(26)]
        tufts = [(a, b, r) for a, b, r in tufts if (a / 105) ** 2 + (b / 75) ** 2 < 1]
        parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_ellipsoid(x - a, y - 1.5, z - b, r, 3.0, r * 0.8) for a, b, r in tufts]), axis=0), moss))
    return parts


def _barrier(corners, seed, striped=True, h=26.0):
    """Corner stakes + rope (striped red/white when locked)."""
    stake_mat = BoardMat(colors=("#c9a066", "#b88f58"), width=5.0, axis=1, seed=seed)
    parts = [Prim(lambda x, y, z: np.minimum(sd_box(x, y - 16, z, 3.5, 16.0, 3.5, 0.8), sd_cone(x, y - 35, z, 3.0, 3.5, 0.5)),
                  stake_mat, pos=(cx, 0, cz)) for cx, cz in corners]

    class RopeMat(Mat):
        def surface(self, c):
            if not striped:
                return dict(alb=np.tile(rb.col("#efe4c8"), (c.n, 1)), spec=np.full(c.n, 0.1, np.float32), shin=np.full(c.n, 10.0, np.float32))
            k = (np.floor((c.x + c.z * 0.7) / 9.0).astype(np.int64)) % 2
            cols = np.stack([rb.col("#d42a22"), rb.col("#f4efe2")])[k]
            return dict(alb=cols, spec=np.full(c.n, 0.2, np.float32), shin=np.full(c.n, 16.0, np.float32))

    def rope(x, y, z):
        d = None
        for i in range(len(corners)):
            ax, az = corners[i]
            bx, bz = corners[(i + 1) % len(corners)]
            vx, vz = bx - ax, bz - az
            L2 = vx * vx + vz * vz
            t = np.clip(((x - ax) * vx + (z - az) * vz) / L2, 0, 1)
            px, pz = ax + vx * t, az + vz * t
            py = h - 7.0 * np.sin(np.pi * t)
            di = length3(x - px, y - py, z - pz) - (1.8 if striped else 1.3)
            d = di if d is None else np.minimum(d, di)
        return d
    parts.append(Prim(rope, RopeMat()))
    return parts


def _lot_sign(text, x0, z0, seed, bg=("#e8d2a0", "#dcc590"), fg="#5a2a12", w=30.0, padlock=False):
    stake_mat = BoardMat(colors=("#c9a066", "#b88f58"), width=5.0, axis=1, seed=seed)
    tm = text_mask(text, size=110, pad=8)
    parts = [Prim(lambda x, y, z: sd_box(x, y - 22, z, 2.5, 22.0, 2.5, 0.8), stake_mat, pos=(x0, 0, z0)),
             Prim(lambda x, y, z: sd_box(x, y, z, w, 12.0, 2.0, 1.2),
                  BoardMat(colors=bg, width=20.0, axis=0, seed=seed + 1, grain=0.4, text_mask=tm, text_col=fg,
                           text_rect=(-w + 4.0, -8.5, w - 4.0, 8.5)), pos=(x0, 44.0, z0 + 3.0))]
    if padlock:
        iron = MetalMat(color="#c79a3a", rust="#5d6b3a", rust_amt=0.15, spec=1.0, shin=60.0, seed=seed + 2)
        parts.append(Prim(lambda x, y, z: sd_box(x, y, z, 7.0, 6.0, 2.5, 1.5), iron, pos=(x0 + w - 2.0, 30.0, z0 + 6.0)))
        parts.append(Prim(lambda x, y, z: smax(sd_torus_front(x, y, z, 4.5, 1.4), -y, 0.5), MetalMat(color="#8a8e94", spec=1.0, shin=60), pos=(x0 + w - 2.0, 36.0, z0 + 6.0)))
    return parts


def build_lot_locked(level):
    new_scene()
    seed = 3700 + level
    parts = _lot_patch(seed, grass=True)
    corners = [(-104.0, -62.0), (104.0, -62.0), (104.0, 66.0), (-104.0, 66.0)]
    parts += _barrier(corners, seed + 1, striped=True)
    parts += _lot_sign("LV %d" % level, 56.0, -40.0, seed + 2, padlock=True, w=24.0)
    return U(*parts)


def build_lot_defense(locked_level=0):
    new_scene()
    seed = 3800 + locked_level
    parts = _lot_patch(seed, grass=locked_level > 0, stone=True)
    # painted shield emblem on the pad
    parts.append(Prim(lambda x, y, z: sd_cyl(x, z, y, 34.0, 0.6),
                      DecalMat("#8d8a83", "#c42020", icon_mask("shield"), 34.0, fg2="#f2f0ea", seed=seed + 1),
                      pos=(0.0, 3.6, 4.0), M=rot_x(-math.pi / 2)))
    parts.append(_sandbags(0.0, 0.0, 4, 108.0, 0.9, 1.6, seed + 2, rows=1))
    parts.append(_sandbags(0.0, 0.0, 4, 108.0, -1.6, -0.9, seed + 3, rows=1))
    if locked_level:
        corners = [(-112.0, -66.0), (112.0, -66.0), (112.0, 70.0), (-112.0, 70.0)]
        parts += _barrier(corners, seed + 4, striped=True)
        parts += _lot_sign("LV %d" % locked_level, 60.0, -44.0, seed + 5, padlock=True, w=24.0)
    else:
        parts += _lot_sign("DEFENSE", 60.0, -44.0, seed + 6, bg=("#3a4a34", "#34402f"), fg="#f2f0ea", w=34.0)
    return U(*parts)


def render_lot(scene):
    H, W = 220, 320
    cam = Cam(W, H, (W / 2, H / 2), tilt=LOT_TILT)
    res = render(scene, cam, bounds=(-160, 160, -8, 90, -120, 120), shadow_pad=(170, 120), shadow_center=(0.0, 0.0),
                 ink=0.3, contact=0.5, shadow_strength=0.4)
    return res, cam


# =============================================================================
# Blue village decor (appears as the neighbor's village grows)
# =============================================================================

BLUE_CAP = ("#2a5be0", "#4a78ef", "#17348f", "#dfe8f6")


def build_blue_banner():
    new_scene()
    seed = 4000
    parts = _flag((0.0, 0.0, 0.0), 130.0, "#2a5be0", "#16121a", width=54.0, height=34.0, seed=seed, pole_r=3.4)
    parts.append(_banner((0.0, 106.0, 5.0), 17.0, 50.0, "#1f3f9a", emblem="skull", fg="#e8e0cc", seed=seed + 4))
    parts.append(Prim(lambda x, y, z: sd_cyl(x, y - 5, z, 12.0, 5.0, 2.0), StoneMat(freq=0.15, seed=seed + 5, moss=0.2)))
    return U(*parts)


def build_blue_campfire():
    new_scene()
    seed = 4100
    stone = StoneMat(colors=("#7c7c88", "#6b6b78", "#8a8996", "#5f5e6b"), freq=0.2, seed=seed, moss=0.1)
    ring = [(math.sin(a) * 30.0, math.cos(a) * 30.0) for a in np.linspace(0, 2 * math.pi, 11)[:-1]]
    parts = [Prim(lambda x, y, z: np.min(np.stack([sd_ellipsoid(x - a, y - 4, z - b, 8.0, 6.0, 7.0) for a, b in ring]), axis=0), stone)]
    bark = BarkMat(seed=seed + 1, moss=0.0)
    for i in range(4):
        a = i * math.pi / 2 + 0.4
        parts.append(Prim(lambda x, y, z: sd_capsule(x, y, z, (math.sin(a) * 22.0, 3.0, math.cos(a) * 22.0), (0.0, 20.0, 0.0), 4.0), bark))
    parts.append(Prim(lambda x, y, z: sd_cone(x, y - 22, z, 14.0, 12.0, 0.5), EmissiveMat(color="#ffe08a", glow="#ff8a2a", amt=1.4)))
    parts.append(Prim(lambda x, y, z: sd_cone(x - 6, y - 18, z + 4, 9.0, 7.0, 0.5), EmissiveMat(color="#ffd060", glow="#ff6a1a", amt=1.2)))
    # spit with a roasting... flower
    iron = MetalMat(seed=seed + 2)
    parts.append(Prim(lambda x, y, z: np.minimum(sd_capsule(x, y, z, (-36, 0, 0), (-36, 46, 0), 1.8), sd_capsule(x, y, z, (36, 0, 0), (36, 46, 0), 1.8)), iron))
    parts.append(Prim(lambda x, y, z: sd_capsule(x, y, z, (-40, 44, 0), (40, 44, 0), 1.5), iron))
    parts.append(Prim(lambda x, y, z: sd_sphere(x, y - 44, z, 7.0), NoiseMat("#3a68e8", "#7aa0ff", freq=0.3, spec=0.3)))
    return U(*parts)


def build_blue_tower():
    new_scene()
    seed = 4200
    wood = BoardMat(colors=("#5a4636", "#4c3a2c", "#66503c"), width=6.0, axis=1, seed=seed)
    plank = BoardMat(colors=("#6a5040", "#5c4434"), width=12.0, axis=0, seed=seed + 1)
    legs = [(-26.0, -22.0), (26.0, -22.0), (26.0, 24.0), (-26.0, 24.0)]
    top = 150.0
    parts = [Prim(lambda x, y, z: np.min(np.stack([sd_capsule(x, y, z, (a * 1.2, 0, b * 1.2), (a * 0.85, top, b * 0.85), 3.6) for a, b in legs]), axis=0), wood)]
    # cross braces
    braces = []
    for i in range(4):
        a, b = legs[i]
        c, d = legs[(i + 1) % 4]
        braces.append(((a * 1.12, 20.0, b * 1.12), (c * 0.98, 95.0, d * 0.98)))
    parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_capsule(x, y, z, p, q, 2.0) for p, q in braces]), axis=0), wood))
    parts.append(Prim(lambda x, y, z: sd_box(x, y - top, z, 38.0, 3.5, 34.0, 1.0), plank))
    # walls of the hut on top
    parts.append(Prim(lambda x, y, z: smax(sd_box(x, y - top - 14, z, 36.0, 14.0, 32.0, 1.0), -sd_box(x, y - top - 18, z, 32.0, 14.0, 28.0), 0.5), plank))
    cap_mat = CapMat(*BLUE_CAP, seed=seed + 2, spot_freq=0.05, spot_size=0.34, spot_keep=0.3, height_span=50.0)
    parts.append(Prim(cap_sdf(54.0, 40.0, 14.0, 8.0, rz=48.0, droop=4.0), cap_mat, pos=(0, top + 38.0, 0)))
    parts += _flag((0.0, top + 70.0, 0.0), 30.0, "#2a5be0", "#16121a", seed=seed + 3)
    # ladder
    parts.append(Prim(lambda x, y, z: np.minimum(sd_capsule(x, y, z, (-8, 0, 40), (-8, top, 30), 1.8), sd_capsule(x, y, z, (8, 0, 40), (8, top, 30), 1.8)), wood))
    rungs = [(k * 16.0 + 10.0) for k in range(9)]
    parts.append(Prim(lambda x, y, z: np.min(np.stack([sd_capsule(x, y, z, (-8, r, 40 - r / top * 10), (8, r, 40 - r / top * 10), 1.4) for r in rungs]), axis=0), wood))
    parts.append(Prim(lambda x, y, z: sd_box(x, y - top - 14, z - 33, 10.0, 4.0, 1.0), GlassMat(glow="#a77bff", seed=seed + 4)))
    return U(*parts)


def build_blue_fence():
    new_scene()
    seed = 4300
    stake_mat = BoardMat(colors=("#5a4636", "#4c3a2c"), width=6.0, axis=1, seed=seed)
    rng = np.random.default_rng(seed)
    stakes = []
    for i in range(13):
        x = -120.0 + i * 20.0
        stakes.append((x, 50.0 + rng.uniform(-8, 10), rng.uniform(-3, 3)))
    parts = [Prim(lambda x, y, z: np.min(np.stack([np.minimum(sd_cyl(x - a, y - h * 0.5, z - c, 7.5, h * 0.5, 1.0),
                                                              sd_cone(x - a, y - h - 7.0, z - c, 7.0, 7.5, 0.5)) for a, h, c in stakes]), axis=0), stake_mat)]
    rope = NoiseMat("#c8b088", "#a8906a", freq=0.3, seed=seed + 1)
    parts.append(Prim(lambda x, y, z: np.minimum(sd_capsule(x, y, z, (-124, 16, 8), (124, 16, 8), 1.8), sd_capsule(x, y, z, (-124, 38, 8), (124, 38, 8), 1.8)), rope))
    parts.append(Prim(lambda x, y, z: sd_sphere(x - 2, y - 66, z - 6, 8.0), Mat(color="#e8e0cc", spec=0.4, shin=30)))
    return U(*parts)


def build_blue_totem():
    new_scene()
    seed = 4400
    bark = BarkMat(seed=seed, moss=0.2)
    parts = [Prim(lambda x, y, z: sd_cyl(x, y - 70, z, 17.0, 70.0, 2.0), bark)]
    # three stacked carved mushroom heads painted blue with grins
    paint = NoiseMat("#2a5be0", "#4a78ef", freq=0.1, bump=0.2, seed=seed + 1)
    for i, hy in enumerate((40.0, 82.0, 124.0)):
        parts.append(Prim(lambda x, y, z, hy=hy: sd_ellipsoid(x, y - hy, z, 22.0, 15.0, 20.0), bark))
        parts.append(Prim(lambda x, y, z, hy=hy: sd_box(x, y - hy + 2, z - 19.0, 14.0, 2.5, 2.0, 1.0), Mat(color="#16121a")))
        for sx in (-8.0, 8.0):
            parts.append(Prim(lambda x, y, z, hy=hy, sx=sx: sd_sphere(x - sx, y - hy - 6, z - 18.0, 3.4), Mat(color="#f2f0ea", spec=0.5, shin=40)))
    parts.append(Prim(cap_sdf(40.0, 26.0, 10.0, 6.0, rz=36.0), CapMat(*BLUE_CAP, seed=seed + 2, spot_freq=0.06, spot_size=0.34, height_span=30.0),
                      pos=(0, 152.0, 0)))
    # wings
    parts.append(Prim(lambda x, y, z: np.minimum(sd_box(x - 32, y - 100, z, 16.0, 6.0, 2.5, 2.0), sd_box(x + 32, y - 100, z, 16.0, 6.0, 2.5, 2.0)), paint))
    parts.append(Prim(lambda x, y, z: sd_cyl(x, y - 4, z, 24.0, 4.0, 2.0), StoneMat(colors=("#7c7c88", "#6b6b78", "#8a8996", "#5f5e6b"), freq=0.15, seed=seed + 3)))
    return U(*parts)


def render_decor(scene, W=260, H=320, bounds=(-130, 130, -5, 260, -60, 60)):
    return _render_building(scene, W=W, H=H, base_off=14, bounds=bounds, pad=(220, 140))


# =============================================================================
# Jobs
# =============================================================================

def _task(job):
    kind, name = job
    t0 = time.time()
    if kind == "hut":
        hut, lv = name.split(":")
        if lv == "ruin":
            res, cam = render_hut_ruin(hut)
            paths = write_building(res, OUT_VILLAGE, hut + "_ruin", glow=False)
        else:
            res, cam = render_hut_level(hut, int(lv))
            paths = write_building(res, OUT_VILLAGE, "%s_lv%s" % (hut, lv))
    elif kind == "stall":
        if name == "ruin":
            res, cam = render_stall_ruin()
            paths = write_building(res, OUT_VILLAGE, "market_stall_ruin", glow=False)
        else:
            res, cam = render_stall_level(int(name))
            paths = write_building(res, OUT_VILLAGE, "market_stall_lv%s" % name)
    elif kind == "home":
        if name == "ruin":
            res, cam = render_home_ruin()
            paths = write_building(res, OUT_VILLAGE, "mushroom_home_ruin", glow=False)
        else:
            res, cam = render_mushroom_home(int(name))
            paths = write_building(res, OUT_VILLAGE, "mushroom_home" + ("" if name == "1" else "_lv" + name))
    elif kind == "armory":
        if name == "ruin":
            res, cam = render_armory_ruin()
            paths = write_building(res, OUT_VILLAGE, "armory_ruin", glow=False)
        else:
            res, cam = render_armory(int(name))
            paths = write_building(res, OUT_VILLAGE, "armory" + ("" if name == "1" else "_lv" + name))
    elif kind == "hall":
        lv, dmg = (int(v) for v in name.split(":"))
        res, cam = render_town_hall(lv, dmg)
        suffix = {0: "", 1: "_dmg1", 2: "_dmg2"}[dmg]
        paths = write_building(res, OUT_BUILDINGS, "house_red_lv%d%s" % (lv, suffix), shadow=(dmg == 0))
    elif kind == "board":
        res, cam = render_town_hall_board()
        paths = write_building(res, OUT_VILLAGE, "town_hall_board")
    elif kind == "lot":
        if name.startswith("locked"):
            lv = int(name.split(":")[1])
            res, cam = render_lot(build_lot_locked(lv))
            paths = write_centred(res, cam, OUT_VILLAGE, "lot_locked_%d" % lv)
        elif name.startswith("defense_locked"):
            lv = int(name.split(":")[1])
            res, cam = render_lot(build_lot_defense(lv))
            paths = write_centred(res, cam, OUT_VILLAGE, "lot_defense_locked_%d" % lv)
        else:
            res, cam = render_lot(build_lot_defense(0))
            paths = write_centred(res, cam, OUT_VILLAGE, "lot_defense")
    elif kind == "blue":
        builders = {"banner": (build_blue_banner, dict(W=200, H=320)), "campfire": (build_blue_campfire, dict(W=200, H=160)),
                    "tower": (build_blue_tower, dict(W=240, H=420, bounds=(-120, 120, -5, 360, -80, 80))),
                    "fence": (build_blue_fence, dict(W=300, H=180, bounds=(-150, 150, -5, 120, -40, 40))),
                    "totem": (build_blue_totem, dict(W=200, H=280))}
        fn, kw = builders[name]
        res, cam = render_decor(fn(), **kw)
        paths = write_building(res, OUT_VILLAGE, "blue_" + name)
    else:
        raise ValueError(kind)
    return "%-26s %5.1fs  %s" % (kind + ":" + name, time.time() - t0, ", ".join(os.path.relpath(p, ROOT) for p in paths))


def all_jobs():
    jobs = []
    # Big ones first.
    for lv in (5, 4, 3, 2):
        for dmg in (0, 1, 2):
            jobs.append(("hall", "%d:%d" % (lv, dmg)))
    for hut in ("hut_farmhand", "hut_woodcutter", "hut_guard"):
        jobs += [("hut", hut + ":2"), ("hut", hut + ":3"), ("hut", hut + ":ruin")]
    jobs += [("stall", "2"), ("stall", "3"), ("stall", "ruin")]
    jobs += [("home", "1"), ("home", "2"), ("home", "3"), ("home", "ruin")]
    jobs += [("armory", "1"), ("armory", "2"), ("armory", "3"), ("armory", "ruin")]
    jobs += [("board", "town_hall_board")]
    jobs += [("lot", "locked:%d" % lv) for lv in (2, 3, 4, 5)]
    jobs += [("lot", "defense")] + [("lot", "defense_locked:%d" % lv) for lv in (2, 3, 4, 5)]
    jobs += [("blue", n) for n in ("banner", "campfire", "tower", "fence", "totem")]
    return jobs


def contact_sheet(path, names):
    ims = []
    for n in names:
        p = os.path.join(OUT_VILLAGE, n) if os.path.exists(os.path.join(OUT_VILLAGE, n)) else os.path.join(OUT_BUILDINGS, n)
        if os.path.exists(p):
            ims.append(Image.open(p).convert("RGBA"))
    if not ims:
        return
    cols = 6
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
        out = os.environ.get("PREVIEW_OUT", os.path.join(ROOT, "tools", "render_village_preview.png"))
        names = []
        for line in done:
            for p in line.split("  ")[-1].split(", "):
                if p.endswith(".png") and "_shadow" not in p and "_glow" not in p:
                    names.append(os.path.basename(p))
        contact_sheet(out, sorted(names))
        print("preview:", out)


if __name__ == "__main__":
    main(sys.argv[1:])
