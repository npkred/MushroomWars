#!/usr/bin/env python3
"""Render the overworld terrain (stream A4, v0.6): tileable ground textures,
the splat mask that says where they go, and a cloud noise for the sky.

    python3 tools/render_terrain.py            # everything
    python3 tools/render_terrain.py mask grass # only some parts

Deterministic (fixed seeds); needs numpy, scipy and PIL. Output goes to
assets/sprites/terrain/:

  grass.png    1024x1024 tile, lush grass: blades, clover, weeds, tiny flowers
  dirt.png     1024x1024 tile, the dirt road: grit, pebbles, half-buried stones
  cobble.png   1024x1024 tile, worn cobblestones with dirt and moss in the gaps
  soil.png     1024x1024 tile, packed earth (around fields, doors, village lots)
  terrain_mask.png  1680x380, world x -1440..1920, y 320..1080 at 2 px/texel:
               R = road, G = position across the road (for wheel ruts),
               B = packed soil, A = ground (0 above the horizon = sky)
  cloud_noise.png   512x512 tileable noise for the sky shader (4 channels)

All tiles are drawn at 2x density (1 texel = 0.5 world px, so one tile covers
512x512 world px) and tile seamlessly. RGB is albedo with the house light baked
in (key light from the upper left, cool sky fill, ambient occlusion);
ALPHA IS HEIGHT (0.06..1): the terrain shader height-blends the layers with it
and derives normals from it for night lights.

The road shape and the horizon come from the user's sketch
(assets/sprites/environment/overworld_ground*.png). Packed-soil patches are
placed at the farm plots, doors and village lots read from
scenes/world/overworld.tscn, so they follow the scene if things move
(rerun this tool after moving a field or a house).
"""
import math
import os
import re
import sys
import time

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets/sprites/terrain")
ENV = os.path.join(ROOT, "assets/sprites/environment")
TILE = 1024

# World area covered by the mask (must match scenes/world/overworld.tscn Terrain
# node + assets/shaders/terrain.gdshader).
MASK_ORIGIN = (-1440, 320)
MASK_WORLD = (3360, 1300)
SOUTH_ROWS = 540  # v0.11: the south meadow below the sketch (world y 1080..1620)
MASK_SCALE = 2  # world px per mask texel

# Light (same for every sprite, docs/swarm/BRIEF.md): direction TOWARD the light.
LIGHT = np.array([-0.45, -0.75, 0.5])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
KEY = np.array([1.0, 0.96, 0.88])
FILL = np.array([0.55, 0.65, 0.85])


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
def srgb(hexstr):
    hexstr = hexstr.lstrip("#")
    return np.array([int(hexstr[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def save_rgba(path, rgb, alpha=None):
    rgb = np.clip(rgb, 0.0, 1.0)
    if alpha is None:
        img = Image.fromarray((rgb * 255 + 0.5).astype(np.uint8), "RGB")
    else:
        a = np.clip(alpha, 0.0, 1.0)
        img = Image.fromarray((np.dstack([rgb, a]) * 255 + 0.5).astype(np.uint8), "RGBA")
    img.save(path, optimize=True)
    print("  wrote", os.path.relpath(path, ROOT), img.size, "%.1f MB" % (os.path.getsize(path) / 1e6))


def spectral_noise(shape, rng, beta=2.0, fmin=1.0, fmax=None, aniso=(1.0, 1.0)):
    """Tileable fractal noise from filtered white noise (periodic by
    construction). beta = spectral slope (2 ~ smooth fBm), fmin/fmax in cycles
    per tile. aniso stretches features (x, y). Returns values normalised to 0..1."""
    h, w = shape
    white = rng.standard_normal(shape)
    fy = np.fft.fftfreq(h)[:, None] * h / aniso[1]
    fx = np.fft.fftfreq(w)[None, :] * w / aniso[0]
    f = np.sqrt(fx * fx + fy * fy)
    filt = np.zeros_like(f)
    ok = f >= fmin
    if fmax is not None:
        ok &= f <= fmax
    filt[ok] = f[ok] ** (-beta / 2.0)
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * filt))
    out -= out.min()
    out /= max(out.max(), 1e-9)
    return out


def periodic_worley(shape, rng, n_points, jitter_grid=False):
    """F1, F2 (distances in px) and the index of the nearest feature point, on
    a torus (tileable)."""
    h, w = shape
    if jitter_grid:
        side = int(round(np.sqrt(n_points * w / h)))
        rows = max(1, int(round(n_points / side)))
        gx, gy = np.meshgrid((np.arange(side) + 0.5) * w / side, (np.arange(rows) + 0.5) * h / rows)
        pts = np.stack([gx.ravel(), gy.ravel()], 1)
        pts += (rng.random(pts.shape) - 0.5) * np.array([w / side, h / rows]) * 0.8
    else:
        pts = rng.random((n_points, 2)) * np.array([w, h])
    pts %= np.array([w, h])
    tree = cKDTree(pts, boxsize=[w, h])
    yy, xx = np.mgrid[0:h, 0:w]
    q = np.stack([xx.ravel() + 0.5, yy.ravel() + 0.5], 1) % np.array([w, h])
    d, idx = tree.query(q, k=2)
    return d[:, 0].reshape(h, w), d[:, 1].reshape(h, w), idx[:, 0].reshape(h, w), pts


def wrap_blur(a, sigma):
    return ndimage.gaussian_filter(a, sigma, mode="wrap")


def normals_from_height(hgt, strength):
    """Per-pixel normals (tileable) from a height field (0..1)."""
    gx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 0.5 * strength
    gy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 0.5 * strength
    n = np.dstack([-gx, -gy, np.ones_like(hgt)])
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def light(albedo, nrm, ao, key=1.0, fill=0.42, wrap=0.25):
    """Pre-rendered look: warm key light (half-Lambert-ish wrap) + cool sky fill
    from above, both times ambient occlusion."""
    ndl = np.clip((nrm @ LIGHT + wrap) / (1.0 + wrap), 0.0, 1.0)
    sky = np.clip(nrm[..., 2] * 0.5 + 0.5, 0.0, 1.0)
    shade = ndl[..., None] * KEY * key + sky[..., None] * FILL * fill
    return albedo * shade * ao[..., None]


def cavity_ao(hgt, sigma, strength):
    """Cheap ambient occlusion: darker where a pixel is lower than its
    surroundings (gaps between stones, under blades)."""
    return np.clip(1.0 - strength * np.maximum(wrap_blur(hgt, sigma) - hgt, 0.0), 0.0, 1.0)


def hsv_jitter(rgb, rng, dh=0.0, ds=0.0, dv=0.0):
    """Small random variations of a colour (cheap, not exact HSV)."""
    lum = rgb.mean()
    c = rgb + (rgb - lum) * rng.uniform(-ds, ds)
    c = c * (1.0 + rng.uniform(-dv, dv))
    c = c + np.array([1.0, 0.0, -1.0]) * rng.uniform(-dh, dh)
    return np.clip(c, 0.0, 1.0)


# -----------------------------------------------------------------------------
# Splat mask (from the sketch)
# -----------------------------------------------------------------------------
def scene_positions():
    """Positions of plots, doors, village lots and buildings in overworld.tscn."""
    path = os.path.join(ROOT, "scenes/world/overworld.tscn")
    nodes = {}
    current = None
    for line in open(path):
        m = re.match(r'\[node name="([^"]+)"', line)
        if m:
            current = m.group(1)
            continue
        if line.startswith("["):
            current = None
            continue
        pm = re.match(r"position = Vector2\(([-\d.]+), ([-\d.]+)\)", line)
        if pm and current:
            nodes[current] = (float(pm.group(1)), float(pm.group(2)))
    return nodes


def render_mask():
    print("mask")
    t0 = time.time()
    east = np.array(Image.open(os.path.join(ENV, "overworld_ground.png")).convert("RGBA")).astype(np.float32)
    west = np.array(Image.open(os.path.join(ENV, "overworld_ground_west.png")).convert("RGBA")).astype(np.float32)
    full = np.concatenate([west, east], axis=1)  # world x -1440..1920, y 0..1080
    # v0.11: the south meadow is plain grass below the sketch.
    south = np.zeros((SOUTH_ROWS, full.shape[1], 4), np.float32)
    south[...] = (60.0, 180.0, 60.0, 255.0)
    full[-6:, :, :] = (60.0, 180.0, 60.0, 255.0)  # the sketch's bottom ink line
    full = np.concatenate([full, south], axis=0)
    r, g, b, a = [full[..., i] for i in range(4)]
    solid = a > 128
    green = solid & (g - np.maximum(r, b) > 40)
    grey = solid & (np.abs(r - g) < 14) & (np.abs(g - b) < 14) & (g > 40) & (g < 150)
    # The road is the biggest grey blob (the little door steps are not).
    lab, n = ndimage.label(grey)
    sizes = ndimage.sum(grey, lab, range(1, n + 1))
    road = lab == (1 + int(np.argmax(sizes)))
    # Ink lines: give each ink pixel the class of the nearest coloured pixel.
    known = green | road
    _, (iy, ix) = ndimage.distance_transform_edt(~known, return_indices=True)
    road_full = road[iy, ix] & solid
    ground_full = solid.astype(np.float32)

    oy = MASK_ORIGIN[1]
    road_full = road_full[oy:, :].astype(np.float32)
    ground_full = ground_full[oy:, :]
    h, w = road_full.shape

    rng = np.random.default_rng(404)
    # Road: smooth the hand-drawn wobble a little, then a soft, slightly noisy edge.
    road_s = ndimage.gaussian_filter(road_full, (2.5, 6.0))
    edge_noise = ndimage.gaussian_filter(rng.standard_normal((h, w)), 9.0)
    edge_noise /= np.abs(edge_noise).max()
    road_s = np.clip((road_s - 0.5 + edge_noise * 0.18) * 1.6 + 0.5, 0.0, 1.0)

    # Across-road coordinate (0 = top edge, 1 = bottom edge), from the edges
    # of the (smoothed) road per column, extended 25% beyond each side.
    rb = road_s > 0.5
    ys = np.arange(h)[:, None].astype(np.float32)
    has = rb.any(0)
    top = np.where(has, np.argmax(rb, 0), 0).astype(np.float32)
    bot = np.where(has, h - 1 - np.argmax(rb[::-1], 0), 0).astype(np.float32)
    top = ndimage.gaussian_filter1d(top, 30.0)
    bot = ndimage.gaussian_filter1d(bot, 30.0)
    cross = (ys - top[None, :]) / np.maximum(bot - top, 1.0)[None, :]
    cross_enc = np.clip((cross + 0.25) / 1.5, 0.0, 1.0)

    # Ground vs sky: the sketch's horizon, softened.
    ground = ndimage.gaussian_filter(ground_full, 2.0)

    # Packed soil: fields, doors, village lots (positions from the scene).
    nodes = scene_positions()
    soil = np.zeros((h, w), np.float32)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    wx = xx + MASK_ORIGIN[0]
    wy = yy + MASK_ORIGIN[1]

    def blob(cx, cy, rx, ry, power=2.0, strength=1.0):
        d = (np.abs(wx - cx) / rx) ** power + (np.abs(wy - cy) / ry) ** power
        return strength * np.clip(1.0 - d, 0.0, 1.0)

    def add(v):
        nonlocal soil
        soil = np.maximum(soil, v)

    for name, (px, py) in nodes.items():
        if name in ("RedFarmPlot", "BlueFarmPlot") or re.fullmatch(r"Field\d+", name):
            # Plot art spans x -99..99, y -95..0 around its position.
            add(blob(px, py - 46, 116, 60, 2.6, 1.5))
        elif name.startswith("VillageSite"):
            add(blob(px, py - 24, 96, 46, 2.4, 1.4))
        elif name in ("RedHouseDoor", "BlueHouseDoor"):
            add(blob(px, py + 6, 50, 26, 2.0, 1.4))
        elif name == "Shop":
            add(blob(px, py + 6, 46, 24, 2.0, 1.4))
        elif name == "TownSign":
            add(blob(px, py + 2, 34, 14, 2.0, 1.1))
        elif name == "TownHallBoard":
            add(blob(px, py + 2, 30, 12, 2.0, 1.1))
    # Little worn footpaths: each door straight down to the road.
    for name in ("RedHouseDoor", "BlueHouseDoor", "Shop"):
        if name in nodes:
            px, py = nodes[name]
            add(blob(px, py + 40, 20, 50, 2.0, 1.3))
    # v0.11 south meadow: a worn trail that winds across it, three paths up to the
    # road and a few bare clearings.
    for tx in range(-1380, 1900, 14):
        ty = 1290 + 60 * math.sin(tx / 260.0) + 28 * math.sin(tx / 97.0 + 1.3)
        add(blob(tx, ty, 26, 15, 2.0, 1.25))
    for cx in (-900, 120, 1180):
        for ty in range(930, 1300, 12):
            add(blob(cx + 40 * math.sin(ty / 70.0), ty, 15, 20, 2.0, 1.15))
    for cx, cy, rx, ry in ((-1150, 1420, 80, 34), (-420, 1150, 70, 30), (560, 1440, 90, 36), (1560, 1180, 76, 32)):
        add(blob(cx, cy, rx, ry, 2.2, 1.2))
    soil_noise = ndimage.gaussian_filter(rng.standard_normal((h, w)), 6.0)
    soil_noise /= np.abs(soil_noise).max()
    soil = np.clip(soil + soil_noise * 0.35 - 0.1, 0.0, 1.0)
    soil = ndimage.gaussian_filter(soil, 2.0)
    soil *= 1.0 - road_s  # the road wins

    def half(x):
        return x.reshape(h // MASK_SCALE, MASK_SCALE, w // MASK_SCALE, MASK_SCALE).mean((1, 3))

    out = np.dstack([half(road_s), half(cross_enc), half(soil), half(ground)])
    img = Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    path = os.path.join(OUT, "terrain_mask.png")
    img.save(path, optimize=True)
    print("  wrote", os.path.relpath(path, ROOT), img.size, "(%.1fs)" % (time.time() - t0))


# -----------------------------------------------------------------------------
# Painter with a depth test on a torus (everything tiles)
# -----------------------------------------------------------------------------
class Canvas:
    """RGB + height + depth on a wrapping tile. Items are drawn far to near
    (by root y: lower on the tile = nearer in the 3/4 view); the depth test
    only matters for the copies that wrap around the tile edges."""

    def __init__(self, size, base_rgb, base_h):
        self.n = size
        self.rgb = base_rgb.astype(np.float32).copy()
        self.h = base_h.astype(np.float32).copy()
        self.depth = np.full((size, size), -1e9, np.float32)

    def grid(self, x0, y0, x1, y1):
        xs = np.arange(int(np.floor(x0)), int(np.ceil(x1)) + 1)
        ys = np.arange(int(np.floor(y0)), int(np.ceil(y1)) + 1)
        return xs, ys

    def put(self, xs, ys, cov, rgb, hgt, root_y, solid=0.5):
        """cov (len(ys), len(xs)) coverage 0..1, rgb (.., 3), hgt (..)."""
        n = self.n
        wy = ys % n
        wx = xs % n
        dpix = (root_y + (wy - ys))[:, None] + np.zeros((1, len(xs)), np.float32)
        iy, ix = np.ix_(wy, wx)
        ok = (cov > 0.004) & (dpix >= self.depth[iy, ix] - 0.5)
        if not ok.any():
            return
        c = (cov * ok)[..., None]
        self.rgb[iy, ix] = self.rgb[iy, ix] * (1.0 - c) + rgb * c
        hard = ok & (cov > solid)
        self.h[iy, ix] = np.where(hard, hgt, np.where(ok, np.maximum(self.h[iy, ix], hgt * cov), self.h[iy, ix]))
        self.depth[iy, ix] = np.where(hard, dpix, self.depth[iy, ix])


def bezier(p0, p1, p2, k):
    t = np.linspace(0.0, 1.0, k)[:, None]
    return (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2


def stroke_field(xs, ys, pts):
    """For pixel centres: distance to a polyline, position along it (0..1) and
    side (-1 left .. +1 right of the direction of travel)."""
    px = xs[None, :] + 0.5
    py = ys[:, None] + 0.5
    a = pts[:-1]
    b = pts[1:]
    best = np.full(py.shape[:1] + px.shape[1:], 1e9, np.float32)
    best_t = np.zeros_like(best)
    side = np.zeros_like(best)
    nseg = len(a)
    for i in range(nseg):
        ax, ay = a[i]
        dx, dy = b[i] - a[i]
        ll = dx * dx + dy * dy + 1e-9
        t = np.clip(((px - ax) * dx + (py - ay) * dy) / ll, 0.0, 1.0)
        qx = ax + t * dx - px
        qy = ay + t * dy - py
        d = np.sqrt(qx * qx + qy * qy)
        closer = d < best
        best = np.where(closer, d, best)
        best_t = np.where(closer, (i + t) / nseg, best_t)
        cr = dx * (py - ay) - dy * (px - ax)
        side = np.where(closer, np.sign(cr), side)
    return best, best_t, side


def draw_blade(cv, root, length, lean, bend, width, color, rng, h_max=1.0, dry_tip=0.0, depth=None):
    """One grass blade: a tapered, folded, curved stroke standing up from root."""
    p0 = np.array(root, np.float32)
    d = np.array([np.sin(lean), -np.cos(lean)], np.float32)
    perp = np.array([-d[1], d[0]], np.float32)
    p2 = p0 + d * length + perp * bend * length * 0.6 + np.array([0.0, bend * bend * length * 0.35], np.float32)
    p1 = p0 + d * length * 0.55 + perp * bend * length * 0.15
    pts = bezier(p0, p1, p2, 7)
    pad = width + 1.5
    xs, ys = cv.grid(pts[:, 0].min() - pad, pts[:, 1].min() - pad, pts[:, 0].max() + pad, pts[:, 1].max() + pad)
    dist, t, side = stroke_field(xs, ys, pts)
    hw = width * 0.5 * (1.0 - t) ** 0.75 + 0.18
    cov = np.clip(hw - dist + 0.5, 0.0, 1.0)
    if cov.max() <= 0.0:
        return
    across = np.clip(dist / np.maximum(hw, 0.3), 0.0, 1.0) * side  # -1..1
    # Folded blade: the half facing the light (left/up) is brighter, a glossy
    # streak runs along the midrib, the root sits in shadow (AO).
    lit_side = -np.sign(d[0] * 0.3 + perp[0] + 1e-3)
    fold = 1.0 + 0.16 * across * lit_side
    ao = 0.38 + 0.62 * np.clip(t / 0.55, 0.0, 1.0) ** 0.8
    spec = np.exp(-((across * lit_side + 0.25) / 0.28) ** 2) * (0.10 + 0.12 * t)
    c = color[None, None, :] * (fold * ao)[..., None]
    tipc = color * np.array([1.12, 1.08, 0.72]) + np.array([0.05, 0.04, 0.0])
    if dry_tip > 0.0:
        tipc = tipc * (1 - dry_tip) + np.array([0.62, 0.52, 0.28]) * dry_tip
    c = c + (tipc - color)[None, None, :] * (np.clip((t - 0.55) / 0.45, 0.0, 1.0) ** 1.5)[..., None] * ao[..., None]
    c = c + spec[..., None] * np.array([0.85, 0.95, 0.7])
    hgt = (0.12 + 0.88 * t * (length / 34.0)) * h_max
    cv.put(xs, ys, cov, c, hgt, root[1] if depth is None else depth)


def draw_disc_leaf(cv, center, rx, ry, angle, color, h, root_y, vein=0.0, jagged=0.0, chevron=0.0, notch=0.0):
    """A flat leaf lying on the ground (ellipse, optional notch / jagged edge /
    midrib vein / pale chevron), dome-shaded by the key light."""
    cx, cy = center
    r = max(rx, ry) + 2
    xs, ys = cv.grid(cx - r, cy - r, cx + r, cy + r)
    px = xs[None, :] + 0.5 - cx
    py = ys[:, None] + 0.5 - cy
    ca, sa = np.cos(angle), np.sin(angle)
    u = (px * ca + py * sa)
    v = (-px * sa + py * ca)
    # Leaves lie on the ground plane: squash the vertical axis.
    v2 = v
    rr = np.sqrt((u / rx) ** 2 + (v2 / ry) ** 2)
    edge = 1.0
    if jagged > 0.0:
        ang = np.arctan2(v2, u)
        edge = 1.0 - jagged * (0.5 + 0.5 * np.sin(ang * 9.0))
    if notch > 0.0:
        # heart-shaped leaflet: notch at the outer end (+u)
        nd = np.sqrt(((u - rx) / (rx * 0.35)) ** 2 + (v2 / (ry * 0.28)) ** 2)
        edge = edge * np.clip(nd, 0.0, 1.0) ** 0.25 if notch else edge
    cov = np.clip((edge - rr) * min(rx, ry) + 0.5, 0.0, 1.0)
    if cov.max() <= 0.0:
        return
    # dome normal
    nz = np.sqrt(np.clip(1.0 - np.minimum(rr, 1.0) ** 2, 0.0, 1.0)) + 0.35
    nx = px / (rx + 1e-3) * 0.6
    ny = py / (ry + 1e-3) * 0.6
    nn = np.sqrt(nx * nx + ny * ny + nz * nz)
    ndl = np.clip((nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]) / nn, 0.0, 1.0)
    shade = 0.55 + 0.6 * ndl
    c = color[None, None, :] * shade[..., None]
    if vein > 0.0:
        c = c + vein * np.exp(-(v2 / 0.7) ** 2)[..., None] * (np.abs(u) < rx * 0.9)[..., None] * 0.25
    if chevron > 0.0:
        ring = np.exp(-((rr - 0.55) / 0.12) ** 2)
        c = c * (1 - chevron * ring)[..., None] + np.array([0.75, 0.85, 0.65]) * (chevron * ring)[..., None]
    c = c * (0.82 + 0.18 * np.clip(rr * 1.4, 0, 1) ** 0.5 * 0 + 0.18 * (1 - np.clip(rr, 0, 1)) ** 0.3)[..., None]
    cv.put(xs, ys, cov, c, np.full(cov.shape, h, np.float32), root_y)


def draw_blob(cv, center, r, color, h, root_y, squash=0.8, gloss=0.3, rim=0.0):
    """Small round thing (flower head, berry, pebble top) with a highlight."""
    cx, cy = center
    xs, ys = cv.grid(cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1)
    px = xs[None, :] + 0.5 - cx
    py = (ys[:, None] + 0.5 - cy) / squash
    rr = np.sqrt(px * px + py * py) / r
    cov = np.clip((1.0 - rr) * r + 0.5, 0.0, 1.0)
    nz = np.sqrt(np.clip(1.0 - np.minimum(rr, 1.0) ** 2, 0.0, 1.0))
    ndl = np.clip(px / r * LIGHT[0] + py / r * LIGHT[1] + nz * LIGHT[2], 0.0, 1.0)
    c = color[None, None, :] * (0.5 + 0.65 * ndl)[..., None]
    hl = np.exp(-(((px / r + 0.35) ** 2 + (py / r + 0.4) ** 2) / 0.05)) * gloss
    c = c + hl[..., None]
    if rim > 0.0:
        c = c * (1.0 - rim * np.clip((rr - 0.75) / 0.25, 0, 1))[..., None]
    cv.put(xs, ys, cov, c, np.full(cov.shape, h, np.float32), root_y)


def render_grass():
    print("grass")
    t0 = time.time()
    n = TILE
    rng = np.random.default_rng(2024)
    # Ground under the blades: dark soil, moss and dead thatch.
    base_n = spectral_noise((n, n), rng, beta=2.2, fmin=3)
    fine = spectral_noise((n, n), rng, beta=1.0, fmin=40)
    soil = srgb("#2a2412")
    moss = srgb("#2f4712")
    base = soil[None, None] * (1 - base_n[..., None]) + moss[None, None] * base_n[..., None]
    base = base * (0.75 + 0.5 * fine[..., None])
    cv = Canvas(n, base, 0.04 + 0.05 * fine)

    # Thatch: dead blades lying flat (drawn first, they are under everything).
    for _ in range(2600):
        x, y = rng.random(2) * n
        ang = rng.uniform(0, np.pi)
        L = rng.uniform(8, 22)
        p0 = np.array([x, y])
        p2 = p0 + np.array([np.cos(ang), np.sin(ang) * 0.6]) * L
        p1 = (p0 + p2) / 2 + rng.normal(0, 2, 2)
        pts = bezier(p0, p1, p2, 5)
        xs, ys = cv.grid(pts[:, 0].min() - 2, pts[:, 1].min() - 2, pts[:, 0].max() + 2, pts[:, 1].max() + 2)
        dist, t, side = stroke_field(xs, ys, pts)
        cov = np.clip(0.9 - dist + 0.5, 0.0, 1.0) * 0.8
        col = hsv_jitter(srgb("#6b5a2e"), rng, 0.02, 0.2, 0.25)
        c = np.broadcast_to(col, cov.shape + (3,)) * (0.8 + 0.2 * side[..., None])
        cv.put(xs, ys, cov, c, np.full(cov.shape, 0.1, np.float32), -1e6)

    # Everything that stands up, sorted far -> near. Clover patches and weed
    # rosettes first, so the blades can thin out around them.
    items = []
    clear = np.zeros((n, n), np.float32)  # 0..1: how much grass gives way
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)

    def clearing(cx, cy, rx, ry, amount):
        dx = (xx - cx + n / 2) % n - n / 2
        dy = (yy - cy + n / 2) % n - n / 2
        np.maximum(clear, amount * np.clip(1.0 - (dx / rx) ** 2 - (dy / ry) ** 2, 0.0, 1.0) ** 0.5, out=clear)

    for _ in range(18):
        cx, cy = rng.random(2) * n
        rx = rng.uniform(22, 40)
        clearing(cx, cy, rx, rx * 0.65, 0.88)
        for _ in range(int(rx * 0.9)):
            a = rng.uniform(0, 2 * np.pi)
            rr = np.sqrt(rng.random())
            items.append((cy + np.sin(a) * rr * rx * 0.6, 1, cx + np.cos(a) * rr * rx))
    for kind, count in ((2, 8), (3, 8)):
        for _ in range(count):
            x, y = rng.random(2) * n
            clearing(x, y, 20, 13, 0.9)
            items.append((y, kind, x))
    density = spectral_noise((n, n), rng, beta=2.5, fmin=2)  # lush vs thinner spots
    hue_field = spectral_noise((n, n), rng, beta=2.5, fmin=2)
    greens = [srgb(c) for c in ("#4f8f23", "#5c9c2a", "#3f7f26", "#6aa632", "#467a1f", "#78b23a", "#3a6f2a")]
    n_blades = 52000
    for _ in range(n_blades):
        x, y = rng.random(2) * n
        dval = density[int(y) % n, int(x) % n]
        if rng.random() > (0.55 + 0.6 * dval) * (1.0 - clear[int(y) % n, int(x) % n]):
            continue
        items.append((y, 0, x))
    # Tiny flowers in little clusters (daisy, buttercup, speedwell); they
    # stand a bit in front of the blades around them.
    for kind in (4, 5, 6):
        for _ in range({4: 8, 5: 7, 6: 8}[kind]):
            cx, cy = rng.random(2) * n
            for _ in range(rng.integers(2, 6)):
                items.append((cy + rng.normal(0, 10) + 8, kind, cx + rng.normal(0, 14)))
    items.sort(key=lambda it: it[0])
    print("  %d items" % len(items))

    for y, kind, x in items:
        if kind == 0:
            hv = hue_field[int(y) % n, int(x) % n]
            base_c = greens[rng.integers(len(greens))]
            base_c = base_c * (0.85 + 0.3 * hv) + np.array([0.05, 0.02, -0.03]) * (hv - 0.5)
            col = hsv_jitter(base_c, rng, 0.02, 0.15, 0.12)
            dry = 0.0
            r = rng.random()
            if r < 0.06:
                col = hsv_jitter(srgb("#a39a4a"), rng, 0.02, 0.2, 0.15)  # straw
            elif r < 0.16:
                dry = rng.uniform(0.3, 0.8)
            L = rng.uniform(12, 30) if rng.random() < 0.85 else rng.uniform(28, 40)
            draw_blade(cv, (x, y), L, rng.normal(0, 0.38), rng.normal(0, 0.35), rng.uniform(2.0, 3.6), col, rng,
                       dry_tip=dry)
        elif kind == 1:  # clover: three heart-shaped leaflets
            size = rng.uniform(4.0, 6.0)
            rot = rng.uniform(0, 2 * np.pi)
            col = hsv_jitter(srgb("#5b9a3c"), rng, 0.01, 0.1, 0.12)
            stem_h = rng.uniform(4, 10)
            for k in range(3):
                a = rot + k * 2 * np.pi / 3
                off = np.array([np.cos(a), np.sin(a) * 0.62]) * size * 0.95
                draw_disc_leaf(cv, (x + off[0], y - stem_h + off[1]), size, size * 0.62 * 0.9, a, col, 0.55,
                               y, chevron=0.35, notch=1.0)
        elif kind == 2:  # plantain rosette: broad ribbed leaves
            for k in range(rng.integers(5, 8)):
                a = rng.uniform(0, 2 * np.pi)
                L = rng.uniform(9, 15)
                off = np.array([np.cos(a), np.sin(a) * 0.6]) * L * 0.6
                draw_disc_leaf(cv, (x + off[0], y + off[1]), L * 0.6, L * 0.24, np.arctan2(off[1], off[0]),
                               hsv_jitter(srgb("#4c7f2a"), rng, 0.01, 0.1, 0.1), 0.3, y, vein=0.6)
        elif kind == 3:  # dandelion rosette: jagged leaves
            for k in range(rng.integers(6, 9)):
                a = rng.uniform(0, 2 * np.pi)
                L = rng.uniform(10, 17)
                off = np.array([np.cos(a), np.sin(a) * 0.6]) * L * 0.55
                draw_disc_leaf(cv, (x + off[0], y + off[1]), L * 0.6, L * 0.17, np.arctan2(off[1], off[0]),
                               hsv_jitter(srgb("#5a8f2c"), rng, 0.01, 0.1, 0.1), 0.28, y, vein=0.5, jagged=0.35)
        else:  # tiny flower on a short stem
            stem = rng.uniform(8, 16)
            lean = rng.normal(0, 0.25)
            draw_blade(cv, (x, y - 8), stem, lean, rng.normal(0, 0.1), 1.3, srgb("#3d6e22"), rng, depth=y)
            head = (x + np.sin(lean) * stem, y - 8 - np.cos(lean) * stem)
            if kind == 4:  # daisy: white petals, yellow eye
                for k in range(12):
                    a = k * np.pi / 6 + rng.normal(0, 0.1)
                    off = np.array([np.cos(a), np.sin(a) * 0.7]) * 3.3
                    draw_disc_leaf(cv, (head[0] + off[0], head[1] + off[1]), 2.9, 1.1, np.arctan2(off[1], off[0]),
                                   srgb("#f4f1e6") * rng.uniform(0.9, 1.0), 0.95, y + 0.01)
                draw_blob(cv, head, 1.9, srgb("#f2b81c"), 1.0, y + 0.02, gloss=0.2)
            elif kind == 5:  # buttercup: glossy yellow cup
                draw_blob(cv, head, rng.uniform(3.0, 3.8), srgb("#f7d12a"), 1.0, y + 0.01, squash=0.8, gloss=0.55,
                          rim=0.35)
            else:  # speedwell: tiny sky-blue flower, white eye
                for k in range(4):
                    a = k * np.pi / 2 + 0.4
                    off = np.array([np.cos(a), np.sin(a) * 0.75]) * 1.6
                    draw_blob(cv, (head[0] + off[0], head[1] + off[1]), 1.6, srgb("#6f8ff0"), 0.95, y + 0.01,
                              gloss=0.15)
                draw_blob(cv, head, 0.7, srgb("#f6f6ff"), 1.0, y + 0.02, gloss=0.0)

    rgb = cv.rgb
    hgt = np.clip(cv.h, 0.0, 1.0)
    ao = cavity_ao(hgt, 2.5, 1.1) * cavity_ao(hgt, 8.0, 0.6)
    rgb = rgb * ao[..., None]
    # Cool sky fill in the gaps, warm key on the tops.
    rgb = rgb * (0.92 + 0.16 * hgt[..., None] * np.array([1.0, 0.98, 0.9]))
    save_rgba(os.path.join(OUT, "grass.png"), rgb, 0.06 + 0.94 * hgt)
    print("  (%.1fs)" % (time.time() - t0))


# -----------------------------------------------------------------------------
# Hard ground: dirt road, cobbles, packed soil (height field -> lit albedo)
# -----------------------------------------------------------------------------
def stamp_domes(hgt, rgb, rng, count, r_range, colors, squash=0.75, lift=1.0, base_lift=0.0,
                color_jit=0.15, flat=1.0, field=None):
    """Scatter little rounded stones / clods (wrapping). Each raises the height
    field with a dome and paints its colour. field: optional 0..1 density map."""
    n = hgt.shape[0]
    placed = 0
    tries = 0
    while placed < count and tries < count * 20:
        tries += 1
        x, y = rng.random(2) * n
        if field is not None and rng.random() > field[int(y) % n, int(x) % n]:
            continue
        placed += 1
        r = rng.uniform(*r_range)
        ry = r * squash * rng.uniform(0.85, 1.15)
        rx = r * rng.uniform(0.9, 1.25)
        ang = rng.uniform(-0.5, 0.5)
        xs = np.arange(int(x - rx - 2), int(x + rx + 3))
        ys = np.arange(int(y - ry - 2), int(y + ry + 3))
        px = xs[None, :] + 0.5 - x
        py = ys[:, None] + 0.5 - y
        u = px * np.cos(ang) + py * np.sin(ang)
        v = -px * np.sin(ang) + py * np.cos(ang)
        rr = np.sqrt((u / rx) ** 2 + (v / ry) ** 2)
        wob = 1.0 + 0.12 * np.sin(np.arctan2(v, u) * rng.integers(2, 5) + rng.uniform(0, 6))
        rr = rr * wob
        dome = np.sqrt(np.clip(1.0 - rr * rr, 0.0, 1.0)) ** flat
        cov = np.clip((1.0 - rr) * min(rx, ry) + 0.5, 0.0, 1.0)
        iy, ix = np.ix_(ys % n, xs % n)
        top = base_lift + dome * lift * r / 10.0
        new_h = np.maximum(hgt[iy, ix], hgt[iy, ix] * (1 - cov) + top * cov + 0.02 * cov)
        hgt[iy, ix] = new_h
        col = colors[rng.integers(len(colors))]
        col = hsv_jitter(col, rng, 0.015, 0.2, color_jit)
        speck = 1.0 + (rng.random(cov.shape) - 0.5) * 0.12
        rgb[iy, ix] = rgb[iy, ix] * (1 - cov[..., None]) + (col * speck[..., None]) * cov[..., None]
    return placed


def cast_shadows(hgt, depth_scale, steps=8, strength=0.55):
    """Soft directional shadows from the key light (falls down-right).
    depth_scale = texels per height unit."""
    lx, ly = -LIGHT[0], -LIGHT[1]
    norm = np.hypot(lx, ly)
    lx, ly = lx / norm, ly / norm
    slope = LIGHT[2] / np.hypot(LIGHT[0], LIGHT[1]) / depth_scale
    occ = np.zeros_like(hgt)
    for s in range(1, steps + 1):
        shifted = ndimage.shift(hgt, (ly * s, lx * s), order=1, mode="wrap")
        occ = np.maximum(occ, shifted - hgt - s * slope)
    occ = wrap_blur(occ, 0.8)
    return np.clip(1.0 - strength * np.clip(occ * 8.0, 0.0, 1.0), 0.0, 1.0)


def finish_ground(path, albedo, hgt, normal_strength, shadow_depth, ao_sigma=3.0, ao_strength=1.6,
                  shadow_strength=0.5):
    hgt = np.clip(hgt, 0.0, 1.0)
    nrm = normals_from_height(hgt, normal_strength)
    ao = cavity_ao(hgt, ao_sigma, ao_strength) * cavity_ao(hgt, ao_sigma * 4, ao_strength * 0.5)
    sh = cast_shadows(hgt, shadow_depth, strength=shadow_strength)
    rgb = light(albedo, nrm, ao * sh, key=0.95, fill=0.4)
    save_rgba(path, rgb, 0.06 + 0.94 * hgt)


def render_dirt():
    print("dirt")
    t0 = time.time()
    n = TILE
    rng = np.random.default_rng(77)
    big = spectral_noise((n, n), rng, beta=2.6, fmin=2)
    mid = spectral_noise((n, n), rng, beta=1.8, fmin=8)
    grit = rng.random((n, n))
    grit = wrap_blur(grit, 0.6)
    grit = (grit - grit.min()) / (grit.max() - grit.min())
    streak = spectral_noise((n, n), rng, beta=1.6, fmin=4, aniso=(8.0, 1.0))
    dusty = srgb("#b19c7c")
    brown = srgb("#8c7457")
    dark = srgb("#6a5640")
    albedo = dusty * big[..., None] + brown * (1 - big[..., None])
    albedo = albedo * (1 - 0.35 * (mid[..., None] < 0.35)) + dark * 0.35 * (mid[..., None] < 0.35)
    albedo = albedo * (0.84 + 0.3 * grit[..., None]) * (0.94 + 0.12 * streak[..., None])
    hgt = 0.18 + 0.1 * big + 0.08 * mid + 0.05 * grit + 0.04 * streak
    # Dry cracks in the lighter, dustier patches.
    f1, f2, _, _ = periodic_worley((n, n), rng, 260)
    edge = f2 - f1
    crack = np.clip(1.0 - edge / 1.6, 0.0, 1.0) * np.clip((big - 0.55) * 4.0, 0.0, 1.0)
    crack *= np.clip(spectral_noise((n, n), rng, beta=2.0, fmin=6) * 2.0 - 0.4, 0.0, 1.0)
    hgt -= crack * 0.08
    albedo *= (1.0 - crack * 0.45)[..., None]
    stones = [srgb(c) for c in ("#8d877e", "#a39074", "#6c6258", "#b9ab92", "#8b6a4d", "#9c9a93", "#5e5a55")]
    # Half-buried stones, then pebbles and grit.
    gravel_field = np.clip(spectral_noise((n, n), rng, beta=2.2, fmin=3) * 1.6 - 0.2, 0.05, 1.0)
    stamp_domes(hgt, albedo, rng, 30, (6.0, 12.0), stones, lift=0.45, base_lift=0.24, flat=0.6)
    stamp_domes(hgt, albedo, rng, 1400, (1.5, 4.0), stones, lift=0.9, base_lift=0.24, field=gravel_field)
    stamp_domes(hgt, albedo, rng, 9000, (0.6, 1.5), stones + [srgb("#7a6550"), srgb("#c2b08c")], lift=1.0,
                base_lift=0.24, color_jit=0.25, field=gravel_field)
    finish_ground(os.path.join(OUT, "dirt.png"), albedo, hgt, normal_strength=10.0, shadow_depth=10.0)
    print("  (%.1fs)" % (time.time() - t0))


def render_cobble():
    """Worn granite setts laid in rows along the road (rows run along x, the
    road's direction), seen at an angle: rounded tops, dirt and moss in the
    joints, a few grass blades growing out of them."""
    print("cobble")
    t0 = time.time()
    n = TILE
    rng = np.random.default_rng(31)
    rows = 52
    row_h = n / rows
    row_wave = spectral_noise((n, n), rng, beta=2.5, fmin=1)
    hgt = np.full((n, n), 0.16, np.float32)
    sdf_all = np.full((n, n), 99.0, np.float32)
    albedo = np.zeros((n, n, 3), np.float32)
    stone_cols = [srgb(c) for c in ("#9b958b", "#aaa192", "#8e887f", "#b5ac9a", "#858079", "#a3957f", "#978a7a")]
    edge_noise = spectral_noise((n, n), rng, beta=2.0, fmin=12)
    surf = spectral_noise((n, n), rng, beta=1.4, fmin=30)
    pits = spectral_noise((n, n), rng, beta=0.8, fmin=90)
    for r in range(rows):
        cy = (r + 0.5) * row_h
        # Stone widths for this row, adjusted so the row tiles.
        widths = []
        while sum(widths) < n - 24:
            widths.append(rng.uniform(19, 33))
        widths = np.array(widths) * (n / sum(widths))
        x = rng.uniform(0, n)
        for wdt in widths:
            cx = x + wdt / 2
            x += wdt
            cyw = cy + (row_wave[int(cy) % n, int(cx) % n] - 0.5) * 10.0
            hw = wdt / 2 - rng.uniform(0.8, 1.8)
            hh = row_h / 2 - rng.uniform(0.6, 1.5) + rng.uniform(-1.0, 1.5)
            ang = rng.normal(0, 0.07)
            ox, oy = rng.normal(0, 0.8), rng.normal(0, 0.6) + (cyw - cy)
            rad = min(hw, hh) * rng.uniform(0.55, 0.85)
            xs = np.arange(int(cx - hw - 4), int(cx + hw + 5))
            ys = np.arange(int(cy - hh - 4), int(cy + hh + 5))
            px = xs[None, :] + 0.5 - cx - ox
            py = ys[:, None] + 0.5 - cy - oy
            u = px * np.cos(ang) + py * np.sin(ang)
            v = -px * np.sin(ang) + py * np.cos(ang)
            qx = np.abs(u) - (hw - rad)
            qy = np.abs(v) - (hh - rad)
            sdf = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) + np.minimum(np.maximum(qx, qy), 0) - rad
            iy, ix = np.ix_(ys % n, xs % n)
            sdf = sdf + (edge_noise[iy, ix] - 0.5) * 2.4
            inside = sdf < sdf_all[iy, ix]
            dome = 1.0 - (1.0 - np.clip(-sdf / 6.0, 0.0, 1.0)) ** 2
            tilt = u * rng.normal(0, 0.003) + v * rng.normal(0, 0.006)
            h = 0.3 + rng.uniform(0.25, 0.36) * dome + tilt
            col = hsv_jitter(stone_cols[rng.integers(len(stone_cols))], rng, 0.012, 0.18, 0.1)
            write = inside & (sdf < 0.8)
            hgt[iy, ix] = np.where(write, np.maximum(h, 0.16), hgt[iy, ix])
            albedo[iy, ix] = np.where(write[..., None], col, albedo[iy, ix])
            sdf_all[iy, ix] = np.where(inside, sdf, sdf_all[iy, ix])
    is_stone = sdf_all < 0.0
    hgt += np.where(is_stone, 0.035 * surf - 0.03 * (pits > 0.8), 0.0)
    albedo = albedo * (0.88 + 0.22 * surf[..., None]) * (1 - 0.15 * (pits[..., None] > 0.8))
    wear = spectral_noise((n, n), rng, beta=2.4, fmin=2)
    top = np.clip(-sdf_all / 7.5, 0, 1)
    albedo = albedo * (1 + 0.1 * top[..., None] * wear[..., None])
    lichen = srgb("#aba67a")
    lich = np.clip((spectral_noise((n, n), rng, beta=1.6, fmin=12) - 0.74) * 6, 0, 1) * (1 - top) * is_stone
    albedo = albedo * (1 - lich[..., None] * 0.45) + lichen * lich[..., None] * 0.45
    dirt_n = spectral_noise((n, n), rng, beta=1.5, fmin=20)
    gap_col = srgb("#86735a") * (0.8 + 0.4 * dirt_n[..., None])
    moss = srgb("#56692a")
    mossy = np.clip((spectral_noise((n, n), rng, beta=2.0, fmin=5) - 0.45) * 3.0, 0, 1)[..., None]
    gap_col = gap_col * (1 - mossy * 0.65) + moss * mossy * 0.65
    t = np.clip((-sdf_all + 0.8) / 1.6, 0.0, 1.0)[..., None]
    albedo = gap_col * (1 - t) + albedo * t
    hgt = np.where(is_stone, hgt, 0.16 + 0.06 * dirt_n)
    # A few grass blades growing out of the joints.
    cv = Canvas(n, albedo, hgt)
    gx = np.argwhere(sdf_all > 1.0)
    pick = gx[rng.choice(len(gx), 1500, replace=False)]
    pick = pick[np.argsort(pick[:, 0])]
    greens = [srgb(c) for c in ("#4f8f23", "#5c9c2a", "#3f7f26", "#6aa632")]
    for y, x in pick:
        if rng.random() < 0.6:
            continue
        col = hsv_jitter(greens[rng.integers(len(greens))], rng, 0.02, 0.15, 0.15)
        draw_blade(cv, (x + 0.5, y + 0.5), rng.uniform(5, 11), rng.normal(0, 0.5), rng.normal(0, 0.4),
                   rng.uniform(1.4, 2.2), col, rng, h_max=0.75)
    finish_ground(os.path.join(OUT, "cobble.png"), cv.rgb, cv.h, normal_strength=9.0, shadow_depth=12.0,
                  ao_sigma=2.5, ao_strength=1.6)
    print("  (%.1fs)" % (time.time() - t0))


def render_soil():
    print("soil")
    t0 = time.time()
    n = TILE
    rng = np.random.default_rng(909)
    big = spectral_noise((n, n), rng, beta=2.6, fmin=2)
    mid = spectral_noise((n, n), rng, beta=1.6, fmin=10)
    fine = wrap_blur(rng.random((n, n)), 0.7)
    fine = (fine - fine.min()) / (fine.max() - fine.min())
    light_c = srgb("#957a58")
    dark_c = srgb("#6b5139")
    albedo = light_c * big[..., None] + dark_c * (1 - big[..., None])
    albedo = albedo * (0.82 + 0.3 * fine[..., None]) * (0.92 + 0.16 * mid[..., None])
    hgt = 0.2 + 0.1 * big + 0.1 * mid + 0.06 * fine
    # Footprints: shallow, smoother ovals pressed in.
    for _ in range(46):
        x, y = rng.random(2) * n
        ang = rng.uniform(-0.6, 0.6)
        rx, ry = rng.uniform(7, 10), rng.uniform(4, 6)
        xs = np.arange(int(x - 14), int(x + 15))
        ys = np.arange(int(y - 10), int(y + 11))
        px = xs[None, :] + 0.5 - x
        py = ys[:, None] + 0.5 - y
        u = px * np.cos(ang) + py * np.sin(ang)
        v = -px * np.sin(ang) + py * np.cos(ang)
        rr = np.sqrt((u / rx) ** 2 + (v / ry) ** 2)
        press = np.clip(1.0 - rr, 0.0, 1.0) ** 0.6
        iy, ix = np.ix_(ys % n, xs % n)
        hgt[iy, ix] -= press * 0.07
        albedo[iy, ix] *= (1 - 0.12 * press)[..., None]
    clods = [srgb(c) for c in ("#6e5236", "#7d5f40", "#5f4630", "#8b7050")]
    stones = [srgb(c) for c in ("#8d877e", "#a39074", "#6c6258", "#b9ab92")]
    stamp_domes(hgt, albedo, rng, 1100, (1.5, 4.5), clods, lift=0.7, base_lift=0.25, color_jit=0.12, flat=0.8)
    stamp_domes(hgt, albedo, rng, 160, (1.2, 3.0), stones, lift=0.9, base_lift=0.25)
    stamp_domes(hgt, albedo, rng, 7000, (0.5, 1.2), clods + stones, lift=0.9, base_lift=0.22, color_jit=0.2)
    # Straw bits and a few tiny sprouts.
    cv = Canvas(n, albedo, hgt)
    for _ in range(500):
        x, y = rng.random(2) * n
        ang = rng.uniform(0, np.pi)
        L = rng.uniform(5, 12)
        p0 = np.array([x, y])
        p2 = p0 + np.array([np.cos(ang), np.sin(ang) * 0.6]) * L
        pts = bezier(p0, (p0 + p2) / 2 + rng.normal(0, 1, 2), p2, 4)
        xs, ys = cv.grid(pts[:, 0].min() - 2, pts[:, 1].min() - 2, pts[:, 0].max() + 2, pts[:, 1].max() + 2)
        dist, t, side = stroke_field(xs, ys, pts)
        cov = np.clip(0.7 - dist + 0.5, 0.0, 1.0)
        col = hsv_jitter(srgb("#b59a5a"), rng, 0.02, 0.2, 0.2)
        cv.put(xs, ys, cov, np.broadcast_to(col, cov.shape + (3,)) * (0.85 + 0.15 * side[..., None]),
               np.full(cov.shape, 0.42, np.float32), -1e6)
    spots = sorted([tuple(rng.random(2) * n) for _ in range(140)], key=lambda p: p[1])
    for x, y in spots:
        for _ in range(rng.integers(1, 4)):
            draw_blade(cv, (x + rng.normal(0, 2), y), rng.uniform(4, 9), rng.normal(0, 0.5), rng.normal(0, 0.3),
                       rng.uniform(1.3, 2.0), hsv_jitter(srgb("#5c9c2a"), rng, 0.02, 0.15, 0.15), rng, h_max=0.7)
    finish_ground(os.path.join(OUT, "soil.png"), cv.rgb, cv.h, normal_strength=10.0, shadow_depth=10.0)
    print("  (%.1fs)" % (time.time() - t0))


# -----------------------------------------------------------------------------
# Sky noise
# -----------------------------------------------------------------------------
def render_cloud_noise():
    """512x512 tileable noise for assets/shaders/sky.gdshader:
    R billowy (Perlin-Worley) cumulus, G fine detail, B wispy streaks (cirrus),
    A soft cells (puffs)."""
    print("cloud noise")
    n = 512
    rng = np.random.default_rng(5150)

    def worley_inv(points):
        f1, _, _, _ = periodic_worley((n, n), rng, points)
        v = 1.0 - f1 / np.percentile(f1, 99.5)
        return np.clip(v, 0.0, 1.0)

    fbm = spectral_noise((n, n), rng, beta=2.2, fmin=2)
    w1 = worley_inv(24)
    w2 = worley_inv(96)
    billow = np.clip(fbm * 0.55 + w1 * 0.3 + w2 * 0.15, 0, 1)
    billow = (billow - billow.min()) / (billow.max() - billow.min())
    detail = spectral_noise((n, n), rng, beta=1.5, fmin=8)
    detail = 0.6 * detail + 0.4 * worley_inv(400)
    detail = (detail - detail.min()) / (detail.max() - detail.min())
    wisp = spectral_noise((n, n), rng, beta=2.0, fmin=1.5, aniso=(7.0, 1.0))
    puffs = worley_inv(60) * 0.7 + spectral_noise((n, n), rng, beta=2.0, fmin=4) * 0.3
    puffs = (puffs - puffs.min()) / (puffs.max() - puffs.min())
    out = np.dstack([billow, detail, wisp, puffs])
    img = Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA")
    path = os.path.join(OUT, "cloud_noise.png")
    img.save(path, optimize=True)
    print("  wrote", os.path.relpath(path, ROOT), img.size)


PARTS = {
    "mask": render_mask,
    "grass": render_grass,
    "dirt": render_dirt,
    "cobble": render_cobble,
    "soil": render_soil,
    "clouds": render_cloud_noise,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    wanted = sys.argv[1:] or list(PARTS)
    for name in wanted:
        PARTS[name]()


if __name__ == "__main__":
    main()
