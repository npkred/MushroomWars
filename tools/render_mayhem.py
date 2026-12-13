#!/usr/bin/env python3
"""Renders the v0.6 Mayhem art (stream B3): power-up pickups + a light-ray glow.

Pre-rendered "3D" look like the rest of v0.6: analytic shapes (ellipsoids,
spheres, lathed stems) with real normals, lit by the shared key light (upper
left, a bit in front), a cool sky fill, a subtle back-right rim, Blinn specular,
ambient occlusion, procedural surface texture (cap pores, stem fibres), a thin
near-black outline and cartoon faces on the stems (the v0.9 character style).

Drawn at 2x (shown at scale 0.5 in game), supersampled 3x for clean edges.
Deterministic (fixed seeds). Run:  python3 tools/render_mayhem.py
Writes assets/sprites/mayhem/*.png
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sprites", "mayhem")
SS = 3  # supersampling
INK = (18, 10, 6)

LIGHT = np.array([-0.45, -0.75, 0.5])
LIGHT /= np.linalg.norm(LIGHT)
KEY = np.array([1.0, 0.96, 0.88])
SKY = np.array([0.55, 0.65, 0.85])
VIEW = np.array([0.0, 0.0, 1.0])
HALF = (LIGHT + VIEW) / np.linalg.norm(LIGHT + VIEW)


def value_noise(h, w, scale, seed):
    """Smooth value noise in 0..1 (bilinear-upsampled random grid)."""
    rng = np.random.default_rng(seed)
    gh, gw = int(h / scale) + 3, int(w / scale) + 3
    grid = rng.random((gh, gw))
    img = Image.fromarray((grid * 255).astype(np.uint8)).resize((int(gw * scale), int(gh * scale)), Image.BICUBIC)
    return np.asarray(img, dtype=np.float32)[:h, :w] / 255.0


def fbm(h, w, scale, seed, octaves=4):
    total = np.zeros((h, w), np.float32)
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        total += value_noise(h, w, max(1.0, scale / (2 ** o)), seed + o * 17) * amp
        norm += amp
        amp *= 0.5
    return total / norm


class Canvas:
    """Painter's-algorithm layer stack with per-pixel colour + alpha (premultiplied-free)."""

    def __init__(self, w, h):
        self.w, self.h = w * SS, h * SS
        self.rgb = np.zeros((self.h, self.w, 3), np.float32)
        self.a = np.zeros((self.h, self.w), np.float32)
        yy, xx = np.mgrid[0:self.h, 0:self.w].astype(np.float32)
        self.x, self.y = (xx + 0.5) / SS, (yy + 0.5) / SS  # in 2x pixels

    def paint(self, rgb, alpha):
        alpha = np.clip(alpha, 0, 1)
        self.rgb = self.rgb * (1 - alpha[..., None]) + rgb * alpha[..., None]
        self.a = self.a + alpha * (1 - self.a)

    def image(self, outline=2.5):
        rgb = np.clip(self.rgb, 0, 1)
        img = Image.fromarray(np.dstack([rgb * 255, self.a * 255]).astype(np.uint8), "RGBA")
        if outline > 0:
            # Near-black outline: dilate the alpha and put it underneath.
            a = Image.fromarray((self.a * 255).astype(np.uint8))
            grow = a.filter(ImageFilter.MaxFilter(int(outline * SS) * 2 + 1))
            grow = grow.filter(ImageFilter.GaussianBlur(SS * 0.4))
            base = Image.new("RGBA", img.size, INK + (0,))
            base.putalpha(grow)
            base.alpha_composite(img)
            img = base
        return img.resize((self.w // SS, self.h // SS), Image.LANCZOS)


def shade(albedo, n, ao=1.0, spec=0.35, shininess=28.0, rim=0.3, ambient=0.16):
    ndl = np.clip(np.einsum("...k,k->...", n, LIGHT), 0, 1)
    up = np.clip(-n[..., 1] * 0.5 + 0.5, 0, 1)
    light = KEY * ndl[..., None] + SKY * (0.35 * (0.45 + 0.55 * up))[..., None] + ambient
    col = albedo * light * np.atleast_1d(ao)[..., None] if np.ndim(ao) else albedo * light * ao
    ndh = np.clip(np.einsum("...k,k->...", n, HALF), 0, 1)
    col = col + (KEY * (ndh ** shininess * spec)[..., None])
    fres = (1 - np.clip(n[..., 2], 0, 1)) ** 2.5
    rim_amt = fres * np.clip(n[..., 0] * 0.7 - n[..., 1] * 0.3, 0, 1) * rim
    col = col + np.array([0.75, 0.85, 1.0]) * rim_amt[..., None]
    return col


def ellipsoid(cv, cx, cy, a, b, c=None, cut=None):
    """Front half of an ellipsoid (screen radii a, b; depth c). cut = keep y <= cy + cut."""
    c = c or min(a, b)
    u = (cv.x - cx) / a
    v = (cv.y - cy) / b
    r2 = u * u + v * v
    inside = r2 < 1.0
    z = np.sqrt(np.clip(1 - r2, 0, 1))
    n = np.dstack([u / a, v / b, z / c])
    n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-9
    edge = np.clip((1 - np.sqrt(np.clip(r2, 0, 1))) * min(a, b) * SS * 0.8, 0, 1)
    mask = edge * inside
    if cut is not None:
        mask = mask * np.clip((cy + cut - cv.y) * SS + 0.5, 0, 1)
    return mask, n, u, v, z


def lathe(cv, cx, top, bottom, radius_fn):
    """A stem: radius_fn(t) for t 0 (top) .. 1 (bottom)."""
    t = np.clip((cv.y - top) / (bottom - top), 0, 1)
    r = radius_fn(t)
    u = (cv.x - cx) / r
    inside = (np.abs(u) < 1) & (cv.y >= top) & (cv.y <= bottom)
    z = np.sqrt(np.clip(1 - u * u, 0, 1))
    n = np.dstack([u, np.zeros_like(u) - 0.08, z])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    edge = np.clip((1 - np.abs(u)) * r * SS * 0.8, 0, 1)
    edge = edge * np.clip((bottom - cv.y) * SS, 0, 1)
    return edge * inside, n, u, t


def stem_albedo(cv, u, t, base, seed):
    fib = value_noise(cv.h, cv.w, 2.0 * SS, seed)
    streak = value_noise(cv.h, cv.w, 1.0, seed + 3)
    fib = np.asarray(Image.fromarray((fib * 255).astype(np.uint8)).resize((cv.w, cv.h)), np.float32) / 255
    alb = np.array(base, np.float32)[None, None, :] * (0.9 + 0.12 * fib[..., None])
    alb = alb * (0.92 + 0.08 * np.sin(u * 9 + streak * 4)[..., None])
    return alb


def draw_face(img, cx, cy, scale, mood):
    """v0.9 cartoon face (same style as the characters: big white eyes with a pupil
    and a shine, thick brows, a small mouth), on a supersampled layer (2x px coords)."""
    s = SS * 4
    W, H = img.size
    layer = Image.new("RGBA", (W * s // SS, H * s // SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    k = s // SS * scale

    def P(x, y):
        return ((cx + x * scale) * s // SS, (cy + y * scale) * s // SS)

    def box(x0, y0, x1, y1):
        (a, b), (c, e) = P(x0, y0), P(x1, y1)
        return [a, b, c, e]

    lw = max(2, int(1.7 * k))
    ink = INK + (255,)
    clear = (0, 0, 0, 0)
    white = (253, 250, 242, 255)
    mouth_c = (110, 26, 30, 255)
    tongue_c = (236, 110, 120, 255)
    if mood not in ("rage", "smug", "happy"):
        return
    # Eyes: white, ink rim, a big pupil glancing right, a shine.
    look = 1.2 if mood != "smug" else 1.8
    for ex in (-7.0, 7.0):
        ey = -6.0
        eye_l = Image.new("RGBA", layer.size, clear)
        de = ImageDraw.Draw(eye_l)
        de.ellipse(box(ex - 5.6, ey - 6.6, ex + 5.6, ey + 6.6), fill=ink)
        de.ellipse(box(ex - 4.2, ey - 5.2, ex + 4.2, ey + 5.2), fill=white)
        px, py = ex + look, ey + (0.6 if mood != "happy" else -0.4)
        de.ellipse(box(px - 2.9, py - 3.2, px + 2.9, py + 3.2), fill=(24, 15, 12, 255))
        de.ellipse(box(px - 2.1, py - 2.4, px - 0.5, py - 0.8), fill=(255, 255, 255, 255))
        # Lids: cut the top of the eye off (angry: slanting down to the nose; smug: flat and heavy).
        if mood == "rage":
            inner = 1.0 if ex < 0 else -1.0
            lid = [P(ex - 7 * inner, ey - 8), P(ex - 7 * inner, ey - 4.5), P(ex + 7 * inner, ey - 0.5), P(ex + 7 * inner, ey - 8)]
            de.polygon(lid, fill=clear)
            de.line([P(ex - 5.4 * inner, ey - 4.3), P(ex + 5.4 * inner, ey - 0.8)], fill=ink, width=lw + 1)
        elif mood == "smug":
            de.rectangle(box(ex - 7, ey - 8, ex + 7, ey - 1.2), fill=clear)
            de.line([P(ex - 5.6, ey - 1.2), P(ex + 5.6, ey - 1.2)], fill=ink, width=lw + 1)
        layer.alpha_composite(eye_l)
    # Brows.
    bw = lw + max(1, lw // 2)
    if mood == "rage":
        d.line([P(-14, -15), P(-2.5, -9.5)], fill=ink, width=bw + 1)
        d.line([P(14, -15), P(2.5, -9.5)], fill=ink, width=bw + 1)
    elif mood == "smug":
        d.line([P(-13, -11), P(-2.5, -10)], fill=ink, width=bw)
        d.arc(box(2, -20, 15, -9), 200, 340, fill=ink, width=bw)
    else:
        d.arc(box(-14, -19, -1, -11), 200, 340, fill=ink, width=bw)
        d.arc(box(1, -19, 14, -11), 200, 340, fill=ink, width=bw)
    # Mouth.
    if mood == "rage":
        d.rounded_rectangle(box(-7.5, 4, 8.5, 11), radius=int(2.6 * k), fill=ink)
        d.rounded_rectangle(box(-6.2, 5.2, 7.2, 9.8), radius=int(1.8 * k), fill=white)
        d.line([P(-6, 7.5), P(7, 7.5)], fill=ink, width=max(1, lw // 2))
        for x in (-3.4, -0.2, 3.0):
            d.line([P(x, 5.4), P(x, 9.6)], fill=ink, width=max(1, lw // 2))
    elif mood == "smug":
        pts = [P(-6, 6.5), P(-1, 8.2), P(4, 7.4), P(8.5, 3.8)]
        d.line(pts, fill=ink, width=lw + 1, joint="curve")
        d.line([P(8.5, 3.8), P(10, 2.6)], fill=ink, width=max(1, lw - 1))
    else:
        d.chord(box(-7, 0.5, 8, 14), 0, 180, fill=ink)
        d.chord(box(-5.6, 1.8, 6.6, 12.6), 0, 180, fill=mouth_c)
        d.ellipse(box(-2.6, 7.8, 4.6, 12.4), fill=tongue_c)
        d.rectangle(box(-5.4, 7.0, 6.4, 7.0 + 2.2), fill=white)
    # Rosy cheeks.
    for x in (-12.5, 12.5):
        d.ellipse(box(x - 3.2, 1, x + 3.2, 4.6), fill=(238, 94, 82, 90))
    layer = layer.resize(img.size, Image.LANCZOS)
    img.alpha_composite(layer)


def mushroom(name, size, cap_color, spot_color, stem_color, spot_kind, mood, seed, cap_shape=(1.0, 1.0)):
    w, h = size
    cv = Canvas(w, h)
    cx = w / 2
    rng = np.random.default_rng(seed)
    # Stem.
    stem_top, stem_bot = h * 0.48, h - 4
    m, n, u, t = lathe(cv, cx, stem_top, stem_bot, lambda t: w * (0.2 + 0.05 * np.sin(t * 3.1) + 0.03 * t))
    alb = stem_albedo(cv, u, t, stem_color, seed)
    ao = 0.55 + 0.45 * np.clip(t * 3.0, 0, 1)   # shadowed under the cap
    ao = ao * (0.85 + 0.15 * np.clip(t * 1.5, 0, 1))
    cv.paint(shade(alb, n, ao, spec=0.12, shininess=10, rim=0.25), m)
    stem_mask = m
    # Cap.
    a = w * 0.47 * cap_shape[0]
    b = h * 0.36 * cap_shape[1]
    ccy = h * 0.47
    m, n, cu, cvv, z = ellipsoid(cv, cx, ccy, a, b, c=a * 0.9, cut=b * 0.18)
    pores = fbm(cv.h, cv.w, 6.0 * SS, seed + 11)
    alb = np.array(cap_color, np.float32)[None, None, :] * (0.82 + 0.3 * pores[..., None])
    # Spots.
    spot = np.zeros((cv.h, cv.w), np.float32)
    if spot_kind == "dots":
        for (su, sv, sr) in [(-0.5, -0.45, 0.2), (0.15, -0.7, 0.17), (0.6, -0.25, 0.16), (-0.1, -0.15, 0.13),
                             (-0.75, 0.0, 0.12), (0.35, 0.05, 0.11)]:
            d = np.sqrt((cu - su) ** 2 + (cvv - sv) ** 2)
            wob = 1 + 0.15 * np.sin(np.arctan2(cvv - sv, cu - su) * 5 + rng.random() * 6)
            spot = np.maximum(spot, np.clip((sr * wob - d) * 40, 0, 1))
    elif spot_kind == "flames":
        for (su, sv, sr) in [(-0.45, -0.4, 0.2), (0.2, -0.65, 0.18), (0.6, -0.2, 0.16), (-0.05, -0.12, 0.15), (-0.78, 0.0, 0.12)]:
            du, dv = cu - su, cvv - sv
            ang = np.arctan2(dv, du)
            d = np.sqrt(du ** 2 + (dv * (1.0 + 0.6 * (dv < 0))) ** 2)
            flame = sr * (1 + 0.35 * np.cos(ang * 3 + 1.6) ** 2)
            spot = np.maximum(spot, np.clip((flame - d) * 35, 0, 1))
    elif spot_kind == "heart":
        def heart(su, sv, sr):
            # Implicit heart (x^2 + y^2 - 1)^3 - x^2 y^3 < 0, antialiased by f / |grad f|.
            x = (cu - su) / sr * 1.1
            y = -(cvv - sv) / sr * 1.15 + 0.1
            f = (x * x + y * y - 1) ** 3 - x * x * y ** 3
            gy, gx = np.gradient(f)
            dist = f / (np.sqrt(gx * gx + gy * gy) + 1e-6)
            return np.clip(0.5 - dist, 0, 1) * (np.abs(x) < 2) * (np.abs(y) < 2)
        spot = np.maximum(spot, heart(0.0, -0.45, 0.38))
        spot = np.maximum(spot, heart(-0.68, -0.05, 0.17))
        spot = np.maximum(spot, heart(0.66, -0.08, 0.17))
    elif spot_kind == "stripes":
        sw = np.sin((cu * 2.2 - cvv * 1.2) * 6.0)
        spot = np.clip(sw * 3 - 1.8, 0, 1) * np.clip(-cvv * 3 + 0.6, 0, 1)
    alb = alb * (1 - spot[..., None]) + np.array(spot_color, np.float32)[None, None, :] * spot[..., None]
    # Underside rim darker (gills in shadow).
    under = np.clip((cvv - 0.0) * 5, 0, 1)
    ao = 1.0 - 0.45 * under - 0.15 * np.clip(np.sqrt(cu ** 2 + cvv ** 2) - 0.85, 0, 1) * 4
    nb = n.copy()
    nb[..., 0] += (pores - 0.5) * 0.18
    nb[..., 1] += (fbm(cv.h, cv.w, 3.0 * SS, seed + 5) - 0.5) * 0.18
    nb /= np.linalg.norm(nb, axis=2, keepdims=True)
    cv.paint(shade(alb, nb, ao, spec=0.45, shininess=36, rim=0.35), m)
    # Gill band under the cap.
    band = np.clip(1 - np.abs(cv.y - (ccy + b * 0.16)) / (b * 0.08), 0, 1) * (np.abs(cv.x - cx) < a * 0.92)
    cv.paint(np.array(cap_color, np.float32) * 0.35 + 0.05, band * m * 0.8)
    img = cv.image()
    if mood:
        draw_face(img, cx, h * 0.735, w / 96.0 * 1.12, mood)
    return img


def flames(size, cx, base_y, spans, seed):
    """Cartoon flame tongues (behind the Rage Shroom's cap)."""
    w, h = size
    layer = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    rng = np.random.default_rng(seed)
    for (dx, height, width) in spans:
        x0 = (cx + dx) * SS
        y0 = base_y * SS
        for k, (col, shrink) in enumerate([(INK, 1.0), ((235, 70, 20), 0.86), ((255, 170, 40), 0.62), ((255, 240, 150), 0.34)]):
            hh, ww = height * shrink * SS, width * shrink * SS
            lean = rng.uniform(-0.25, 0.25) * hh if k == 0 else 0
            pts = []
            for i in range(25):
                t = i / 24.0
                ang = t * np.pi
                # Teardrop: wide base, pointy wavy tip.
                rx = np.sin(ang) * ww * (1 - t * 0.55)
                pts.append((x0 - np.cos(ang) * ww * 0.9 * (1 - t * 0.2) + 0, y0 - np.sin(ang) * hh * 0.25))
            tip = (x0 + lean * 0.4, y0 - hh)
            poly = [(x0 - ww, y0), (x0 - ww * 0.55, y0 - hh * 0.45), (x0 - ww * 0.2, y0 - hh * 0.62),
                    tip, (x0 + ww * 0.35, y0 - hh * 0.55), (x0 + ww * 0.6, y0 - hh * 0.35), (x0 + ww, y0)]
            d.polygon(poly, fill=col + (255,))
    layer = layer.filter(ImageFilter.GaussianBlur(SS * 0.35))
    return layer.resize(size, Image.LANCZOS)


def rage(size, seed):
    """Taller canvas: the mushroom sits at the bottom, flames lick up from its cap."""
    w, h = size
    head = 22
    body = mushroom("rage", size, (0.72, 0.07, 0.05), (1.0, 0.72, 0.12), (0.95, 0.88, 0.74), "flames", "rage", seed)
    full = (w, h + head)
    out = Image.new("RGBA", full, (0, 0, 0, 0))
    out.alpha_composite(flames(full, w / 2, head + h * 0.2, [(-24, 30, 11), (-2, 42, 14), (20, 28, 10)], seed))
    out.alpha_composite(body, (0, head))
    return out


def speedy(name, size, seed):
    img = mushroom(name, size, (0.15, 0.75, 0.85), (0.85, 1.0, 0.95), (0.93, 0.88, 0.76), "stripes", "smug", seed,
                   cap_shape=(1.0, 1.15))
    # Little feathered wings on the stem (behind it). Wider canvas for them.
    pad = 16
    body_w, h = size
    w = body_w + pad * 2
    size = (w, h)
    wing = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(wing)
    for side in (-1, 1):
        x0, y0 = w / 2 + side * body_w * 0.16, h * 0.74
        feathers = []
        for i, (ang, ln) in enumerate([(-0.55, 0.56), (-0.3, 0.5), (-0.05, 0.42), (0.2, 0.32)]):
            a = ang
            tipx = x0 + side * np.cos(a) * body_w * ln
            tipy = y0 + np.sin(a) * body_w * ln
            feathers.append((tipx, tipy, i))
        for col, grow in [(INK, 2.2), ((220, 240, 255), 0.0)]:
            for (tx, ty, i) in feathers:
                bx = x0 + side * i * 1.5
                pts = [(bx, y0 + 4 - i), (tx - side * 3, ty - 6 + i), (tx + side * 3, ty + 1), (bx + side * 2, y0 + 8)]
                cxp = sum(p[0] for p in pts) / 4
                cyp = sum(p[1] for p in pts) / 4
                pts = [((px + (px - cxp) * grow / 10.0) * SS, (py + (py - cyp) * grow / 10.0) * SS) for px, py in pts]
                d.polygon(pts, fill=col + (255,))
        for (tx, ty, i) in feathers:
            d.line([((x0 + side * i * 1.5) * SS, (y0 + 5) * SS), ((tx * 0.7 + x0 * 0.3) * SS, (ty * 0.7 + y0 * 0.3) * SS)],
                   fill=(150, 190, 220, 255), width=SS)
    wing = wing.filter(ImageFilter.GaussianBlur(SS * 0.3)).resize(size, Image.LANCZOS)
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    out.alpha_composite(wing)
    out.alpha_composite(img, (pad, 0))
    return out


def spore_bomb(size, seed):
    w, h = size
    cv = Canvas(w, h)
    cx, cy, r = w / 2, h * 0.6, w * 0.4
    m, n, u, v, z = ellipsoid(cv, cx, cy, r, r * 0.95, c=r)
    warts = fbm(cv.h, cv.w, 4.0 * SS, seed)
    bumps = np.clip((value_noise(cv.h, cv.w, 5.0 * SS, seed + 2) - 0.62) * 6, 0, 1)
    alb = np.array([0.55, 0.32, 0.72], np.float32)[None, None, :] * (0.8 + 0.35 * warts[..., None])
    alb = alb * (1 - bumps[..., None]) + np.array([0.75, 0.95, 0.45])[None, None, :] * bumps[..., None]
    nb = n.copy()
    nb[..., 0] += (warts - 0.5) * 0.3
    nb[..., 1] += (fbm(cv.h, cv.w, 2.5 * SS, seed + 9) - 0.5) * 0.3
    nb /= np.linalg.norm(nb, axis=2, keepdims=True)
    ao = 0.75 + 0.25 * z
    cv.paint(shade(alb, nb, ao, spec=0.5, shininess=40, rim=0.4), m)
    # Fuse nub on top.
    m2, n2, _, _, _ = ellipsoid(cv, cx + w * 0.05, cy - r * 0.95, w * 0.09, h * 0.06)
    cv.paint(shade(np.array([0.35, 0.25, 0.18]) + np.zeros((cv.h, cv.w, 3)), n2, 1.0, spec=0.2), m2)
    img = cv.image()
    d = ImageDraw.Draw(img)
    # Fuse cord + spark.
    fx, fy = cx + w * 0.05, cy - r * 0.98
    d.line([(fx, fy), (fx + 6, fy - 8), (fx + 3, fy - 15)], fill=INK + (255,), width=4)
    d.line([(fx, fy), (fx + 6, fy - 8), (fx + 3, fy - 15)], fill=(200, 170, 120, 255), width=2)
    sx, sy = fx + 3, fy - 17
    for i in range(8):
        ang = i * np.pi / 4
        ln = 9 if i % 2 == 0 else 5
        d.line([(sx, sy), (sx + np.cos(ang) * ln, sy + np.sin(ang) * ln)], fill=(255, 240, 150, 255), width=2)
    d.ellipse([sx - 3, sy - 3, sx + 3, sy + 3], fill=(255, 255, 235, 255))
    draw_face(img, cx, cy + 4, w / 96.0 * 0.95, "smug")
    return img


def rays(size=128):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    dx, dy = xx - size / 2 + 0.5, yy - size / 2 + 0.5
    r = np.sqrt(dx * dx + dy * dy) / (size / 2)
    ang = np.arctan2(dy, dx)
    beams = (np.cos(ang * 8) * 0.5 + 0.5) ** 6 + 0.5 * (np.cos(ang * 8 + np.pi / 8) * 0.5 + 0.5) ** 10
    fall = np.clip(1 - r, 0, 1) ** 1.6
    a = np.clip(beams * fall * 1.2 + np.clip(1 - r * 2.2, 0, 1) ** 2 * 0.6, 0, 1)
    img = np.dstack([np.ones_like(a) * 255] * 3 + [a * 255]).astype(np.uint8)
    return Image.fromarray(img, "RGBA")


def main():
    os.makedirs(OUT, exist_ok=True)
    size = (96, 104)
    outputs = {
        "powerup_rage.png": rage(size, 7),
        "powerup_heal.png": mushroom("heal", size, (0.97, 0.95, 0.93), (0.92, 0.12, 0.25), (0.98, 0.85, 0.82),
                                     "heart", "happy", 13),
        "powerup_speedy.png": speedy("speedy", size, 21),
        "powerup_spore_bomb.png": spore_bomb(size, 31),
        "rays.png": rays(),
    }
    for fname, img in outputs.items():
        path = os.path.join(OUT, fname)
        img.save(path)
        print("wrote", os.path.relpath(path, ROOT), img.size)


if __name__ == "__main__":
    main()
