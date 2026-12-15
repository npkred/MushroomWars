#!/usr/bin/env python3
"""v0.12 SEASON art: HUD chip icons (4 seasons, 6 weathers), screen particles and ground decor.

    python3 tools/render_v11_season.py

Flat, ink-outlined icons in the style of tools/make_ui_art.py (drawn 4x, shrunk).
Outputs (2x art, shown at 0.5) in assets/sprites/season/hd/:
  season_<spring|summer|autumn|winter>.png (96x96)     the chip's season icon
  weather_<clear|rain|storm|heat|snow|fog>.png (96x96) today's weather / the forecast
  p_leaf.png, p_snow.png, p_pollen.png, p_rain.png     screen particles (white-ish: tinted in code)
  puddle.png (160x64), snow_patch.png (200x84)         ground decor, flat on the ground

Deterministic. Needs: Python 3, numpy, scipy, pillow.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets/sprites/season/hd")
SS = 4
INK = (18, 10, 8)


def canvas(w, h):
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def S(*v):
    return [x * SS for x in v]


def finish(img, name, outline=3.0, shade=True):
    """Soft top-left light, an ink outline, shrink, save."""
    a = np.asarray(img).astype(np.float32) / 255.0
    alpha = a[..., 3]
    if shade:
        h = a.shape[0]
        ramp = np.linspace(1.12, 0.86, h)[:, None, None]
        a[..., :3] = np.clip(a[..., :3] * ramp, 0, 1)
    if outline > 0:
        grown = ndimage.maximum_filter(alpha, size=int(outline * SS * 2) | 1)
        grown = ndimage.gaussian_filter(grown, SS * 0.4)
        ink = np.zeros_like(a)
        ink[..., :3] = np.array(INK) / 255.0
        ink[..., 3] = np.clip(grown, 0, 1)
        out = ink.copy()
        out[..., :3] = ink[..., :3] * (1 - alpha[..., None]) + a[..., :3] * alpha[..., None]
        out[..., 3] = np.maximum(ink[..., 3], alpha)
        a = out
    res = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGBA")
    res = res.resize((img.width // SS, img.height // SS), Image.LANCZOS)
    res.save(os.path.join(OUT, name + ".png"))
    print("wrote", name)


def sun(d, cx, cy, r, col=(255, 205, 60), rays=10, ray=1.55):
    for i in range(rays):
        a = math.tau * i / rays
        b = 0.17
        pts = [(cx + math.cos(a - b) * r * 1.05, cy + math.sin(a - b) * r * 1.05),
               (cx + math.cos(a) * r * ray, cy + math.sin(a) * r * ray),
               (cx + math.cos(a + b) * r * 1.05, cy + math.sin(a + b) * r * 1.05)]
        d.polygon([(x * SS, y * SS) for x, y in pts], fill=col)
    d.ellipse(S(cx - r, cy - r, cx + r, cy + r), fill=col)
    d.ellipse(S(cx - r * 0.62, cy - r * 0.7, cx + r * 0.25, cy + r * 0.1), fill=(255, 236, 140))


def cloud(d, cx, cy, s, col=(240, 244, 250)):
    for dx, dy, r in ((-0.55, 0.15, 0.42), (0.0, -0.18, 0.58), (0.55, 0.1, 0.46), (0.0, 0.25, 0.5)):
        d.ellipse(S(cx + (dx - r) * s, cy + (dy - r) * s, cx + (dx + r) * s, cy + (dy + r) * s), fill=col)
    d.rounded_rectangle(S(cx - 0.9 * s, cy + 0.1 * s, cx + 0.95 * s, cy + 0.6 * s), radius=0.25 * s * SS, fill=col)


def drop(d, cx, cy, s, col=(90, 170, 255)):
    d.polygon([(cx * SS, (cy - s * 1.3) * SS), ((cx - s * 0.75) * SS, (cy + s * 0.1) * SS),
               ((cx + s * 0.75) * SS, (cy + s * 0.1) * SS)], fill=col)
    d.ellipse(S(cx - s * 0.78, cy - s * 0.55, cx + s * 0.78, cy + s * 0.9), fill=col)


def flake(d, cx, cy, r, col=(255, 255, 255), w=2.4):
    for i in range(3):
        a = math.pi * i / 3
        dx, dy = math.cos(a) * r, math.sin(a) * r
        d.line(S(cx - dx, cy - dy, cx + dx, cy + dy), fill=col, width=int(w * SS))
        for sgn in (-1, 1):
            bx, by = cx + sgn * dx * 0.6, cy + sgn * dy * 0.6
            for t in (-0.9, 0.9):
                ex = bx + math.cos(a + t) * r * 0.32 * sgn
                ey = by + math.sin(a + t) * r * 0.32 * sgn
                d.line(S(bx, by, ex, ey), fill=col, width=int(w * 0.8 * SS))


def leaf(d, cx, cy, s, rot, col, vein=None):
    pts = []
    for i in range(24):
        t = math.tau * i / 24
        x = math.cos(t) * s * (1.0 if math.cos(t) > 0 else 0.85)
        y = math.sin(t) * s * 0.5 * (1 - 0.35 * math.cos(t))
        pts.append((x, y))
    pts.insert(0, (s * 1.35, 0))
    c, n = math.cos(rot), math.sin(rot)
    d.polygon([((cx + x * c - y * n) * SS, (cy + x * n + y * c) * SS) for x, y in pts], fill=col)
    if vein:
        d.line(S(cx - s * c, cy - s * n, cx + s * 1.1 * c, cy + s * 1.1 * n), fill=vein, width=int(1.6 * SS))


def bolt(d, cx, cy, s, col=(255, 226, 70)):
    pts = [(0.15, -1.0), (-0.5, 0.1), (-0.05, 0.1), (-0.3, 1.0), (0.55, -0.2), (0.08, -0.2), (0.45, -1.0)]
    d.polygon([((cx + x * s) * SS, (cy + y * s) * SS) for x, y in pts], fill=col)


def icons():
    # Seasons.
    img, d = canvas(96, 96)  # spring: a blossom
    for i in range(5):
        a = math.tau * i / 5 - math.pi / 2
        x, y = 48 + math.cos(a) * 20, 46 + math.sin(a) * 20
        d.ellipse(S(x - 15, y - 15, x + 15, y + 15), fill=(255, 150, 190))
    d.ellipse(S(37, 35, 59, 57), fill=(255, 220, 80))
    leaf(d, 70, 78, 12, 0.5, (110, 200, 80))
    leaf(d, 26, 78, 12, math.pi - 0.5, (110, 200, 80))
    finish(img, "season_spring")
    img, d = canvas(96, 96)  # summer: a big sun
    sun(d, 48, 48, 22, rays=12, ray=1.7)
    finish(img, "season_summer")
    img, d = canvas(96, 96)  # autumn: two leaves
    leaf(d, 40, 56, 26, -0.9, (236, 120, 30), (150, 60, 10))
    leaf(d, 60, 44, 20, -0.2, (250, 180, 40), (170, 90, 10))
    finish(img, "season_autumn")
    img, d = canvas(96, 96)  # winter: a snowflake
    flake(d, 48, 48, 34, (200, 232, 255), 5.0)
    finish(img, "season_winter")
    # Weathers.
    img, d = canvas(96, 96)
    sun(d, 48, 48, 19)
    finish(img, "weather_clear")
    img, d = canvas(96, 96)
    cloud(d, 48, 36, 30, (200, 212, 232))
    for x, y in ((28, 72), (48, 80), (68, 72)):
        drop(d, x, y, 7)
    finish(img, "weather_rain")
    img, d = canvas(96, 96)
    cloud(d, 48, 34, 30, (130, 138, 170))
    bolt(d, 48, 66, 22)
    drop(d, 22, 74, 6)
    drop(d, 76, 74, 6)
    finish(img, "weather_storm")
    img, d = canvas(96, 96)
    sun(d, 48, 40, 20, (255, 120, 40), rays=12, ray=1.6)
    for x in (26, 48, 70):
        pts = [(x + math.sin(t * 2.4) * 4, 70 + t * 5.5) for t in range(5)]
        d.line([(px * SS, py * SS) for px, py in pts], fill=(255, 90, 50), width=5 * SS, joint="curve")
    finish(img, "weather_heat")
    img, d = canvas(96, 96)
    cloud(d, 48, 34, 30, (226, 234, 246))
    for x, y, r in ((26, 74, 9), (48, 80, 10), (70, 74, 9)):
        flake(d, x, y, r, (255, 255, 255), 2.2)
    finish(img, "weather_snow")
    img, d = canvas(96, 96)
    for i, (x0, x1) in enumerate(((16, 70), (26, 82), (12, 62), (30, 80))):
        y = 26 + i * 15
        d.rounded_rectangle(S(x0, y, x1, y + 9), radius=4.5 * SS, fill=(206, 214, 222))
    finish(img, "weather_fog", shade=False)


def particles():
    img, d = canvas(32, 32)
    leaf(d, 14, 16, 10, 0.3, (255, 255, 255), (190, 190, 190))
    finish(img, "p_leaf", outline=0, shade=False)
    img, d = canvas(24, 24)
    flake(d, 12, 12, 9, (255, 255, 255), 1.6)
    d.ellipse(S(8, 8, 16, 16), fill=(255, 255, 255, 235))
    img = img.filter(ImageFilter.GaussianBlur(SS * 0.5))
    finish(img, "p_snow", outline=0, shade=False)
    img, d = canvas(16, 16)
    d.ellipse(S(4, 4, 12, 12), fill=(255, 255, 255, 255))
    img = img.filter(ImageFilter.GaussianBlur(SS * 1.4))
    finish(img, "p_pollen", outline=0, shade=False)
    img, d = canvas(12, 64)
    for i in range(56):
        a = int(255 * (i / 55.0) ** 1.5)
        d.rectangle(S(4, 4 + i, 8, 5 + i), fill=(255, 255, 255, a))
    img = img.filter(ImageFilter.GaussianBlur(SS * 0.4))
    finish(img, "p_rain", outline=0, shade=False)


def blob(w, h, seed, base, rim, rim_w=0.16, top=None):
    """An organic flat patch (noisy ellipse) with a soft edge."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx, ny = (xx - w / 2) / (w / 2 - 3), (yy - h / 2) / (h / 2 - 3)
    ang = np.arctan2(ny, nx)
    wob = sum(rng.uniform(0.03, 0.08) * np.sin(ang * k + rng.uniform(0, 6.28)) for k in (2, 3, 5, 7))
    r = np.sqrt(nx * nx + ny * ny) / (0.86 + wob)
    alpha = np.clip((1.0 - r) / 0.08, 0, 1)
    edge = np.clip((r - (1.0 - rim_w)) / rim_w, 0, 1)[..., None]
    col = np.array(base, np.float32)[None, None, :] * (1 - edge) + np.array(rim, np.float32)[None, None, :] * edge
    if top is not None:
        glint = np.clip(1.0 - np.sqrt(((nx + 0.3) / 0.45) ** 2 + ((ny + 0.35) / 0.3) ** 2), 0, 1)[..., None]
        col = col * (1 - glint * 0.6) + np.array(top, np.float32)[None, None, :] * glint * 0.6
    out = np.dstack([col[..., :3], alpha * (col[..., 3] if col.shape[2] == 4 else 255)])
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


def decor():
    p = blob(160, 64, 7, (74, 112, 150, 170), (60, 76, 92, 150), top=(190, 222, 250, 200))
    p.save(os.path.join(OUT, "puddle.png"))
    print("wrote puddle")
    s = blob(200, 84, 11, (246, 250, 255, 235), (206, 220, 240, 215), rim_w=0.3)
    s.save(os.path.join(OUT, "snow_patch.png"))
    print("wrote snow_patch")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    icons()
    particles()
    decor()
