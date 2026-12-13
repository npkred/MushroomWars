#!/usr/bin/env python3
"""Identity art (v0.9, stream ID): the logo, the app icon, the boot splash and
the Steam / itch.io store images, all made from the game's own renders.

    python3 tools/render_store_art.py              # everything (~5 min on 4 cores)
    python3 tools/render_store_art.py logo icon    # only jobs whose name contains these
    python3 tools/render_store_art.py --preview DIR   # also a contact sheet in DIR
    python3 tools/render_store_art.py --cache DIR     # keep the big character renders
                                                      # in DIR between runs (layout work)

The game title is never written here: it is read from data/game_config.gd
(GAME_TITLE_TOP / GAME_TITLE_BOTTOM / GAME_TAGLINE), so renaming the game is
"change the constants, rerun this tool" (docs/swarm/v09-id.md).

The logo is the same design as the code-drawn TitleLogo
(scenes/ui/title_screen/title_logo.gd): the top word in red, the bottom word in
blue (Lilita One, thick ink outline, glossy rim, drop shadow), a red mushroom cap
on the first letter, a blue one on the last letter, and the garden fence between
the two words: each neighbor painted his half (red / blue) and the middle picket
is snapped. Keep the two in sync.

Characters come from tools/render_characters.py (render_frame with a big layout),
buildings / trees / flowers from the existing renders in assets/sprites.

Outputs:
  assets/branding/icon.png (1024), icon_256.png, icon.ico (16..256), splash.png
  (1920 x 1080, the boot splash), logo.png (transparent logo, 1600 wide)
  marketing/steam/header_capsule.png        920 x 430
  marketing/steam/small_capsule.png         462 x 174
  marketing/steam/main_capsule.png          1232 x 706
  marketing/steam/vertical_capsule.png      748 x 896
  marketing/steam/page_background.png       1438 x 810
  marketing/steam/library_capsule.png       600 x 900
  marketing/steam/library_hero.png          3840 x 1240 (no text, no logo)
  marketing/steam/library_logo.png          1280 x 720 (transparent, logo only)
  marketing/steam/community_icon.png        184 x 184
  marketing/itch/cover.png                  630 x 500
Deterministic (fixed seeds, no time input). Needs numpy, scipy, pillow.
"""
import math
import os
import re
import sys
from multiprocessing import Pool

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
sys.path.insert(0, TOOLS)

for _var in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ.setdefault(_var, "1")

import numpy as np  # noqa: E402
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont  # noqa: E402
from scipy import ndimage as ndi  # noqa: E402

FONT_PATH = os.path.join(ROOT, "assets", "fonts", "LilitaOne-Regular.woff2")
BRAND_DIR = os.path.join(ROOT, "assets", "branding")
STEAM_DIR = os.path.join(ROOT, "marketing", "steam")
ITCH_DIR = os.path.join(ROOT, "marketing", "itch")
SPRITES = os.path.join(ROOT, "assets", "sprites")


def _config_string(name):
    src = open(os.path.join(ROOT, "data", "game_config.gd"), encoding="utf-8").read()
    m = re.search(r'^const %s\s*:?=\s*"([^"]*)"' % name, src, re.M)
    if not m:
        raise SystemExit("render_store_art: %s not found in data/game_config.gd" % name)
    return m.group(1)


TITLE_TOP = _config_string("GAME_TITLE_TOP")
TITLE_BOTTOM = _config_string("GAME_TITLE_BOTTOM")
TAGLINE = _config_string("GAME_TAGLINE")

# Same colours as TitleLogo.
INK = (18, 10, 8)
RED = (240, 69, 77)
BLUE = (84, 128, 255)
WOOD_RED = (226, 124, 104)
WOOD_BLUE = (124, 154, 228)
WOOD_RAW = (214, 176, 128)
CAP_GILLS = (232, 206, 166)
SPOT = (255, 250, 238)


def _font(size):
    return ImageFont.truetype(FONT_PATH, int(round(size)))


def _lighten(c, t):
    return tuple(int(round(v + (255 - v) * t)) for v in c[:3])


def _darken(c, t):
    return tuple(int(round(v * (1.0 - t))) for v in c[:3])


# =============================================================================
# The logo
# =============================================================================
# Geometry in units of fs (the top word's font size); TitleLogo uses the same numbers.
LOGO_SPACING = 0.027          # extra space between letters
LOGO_BOTTOM_SCALE = 1.1       # bottom word font size / top word font size
LOGO_TOP_BASE = 1.12          # baselines (y, from the top of the logo box)
LOGO_BOTTOM_BASE = 2.12
LOGO_OUTLINE = 0.075          # ink outline radius
LOGO_WAVE = 0.06              # letter bob (static pose here)
LOGO_W = 4.6                  # logo box width / fs (TitleLogo centres the words in its rect)
LOGO_H = 2.42
CAP_WIDTH = 1.18              # cap width / letter width
CAP_TILT = 0.25               # radians (first letter's cap leans left, last one right)
LETTER_TOP = 0.71             # cap height of Lilita One / font size
CAP_DOME = 0.5                # cap dome height / width
CAP_SINK = 0.12               # how far the cap's rim sits below the letter top
CAP_SPOTS = ((-0.5, 0.42, 0.2), (0.12, 0.72, 0.2), (0.6, 0.34, 0.15))   # (x, y, r) in dome radii
FENCE_MARGIN = 0.42           # the fence reaches past the bottom word on both sides
FENCE_PICKET = 0.13           # picket width
FENCE_GAP = 0.23              # picket spacing
FENCE_TOP = 1.02              # picket tops / bottoms above the bottom word's baseline (in its size)
FENCE_BOTTOM = 0.25
FENCE_RAIL = 0.78
FENCE_OUTLINE = 0.028


def _ellipse_poly(cx, cy, rx, ry, a0=0.0, a1=2 * math.pi, n=48):
    a = np.linspace(a0, a1, n)
    return [(cx + rx * math.cos(t), cy + ry * math.sin(t)) for t in a]


def _rot_pts(pts, ang, ox, oy):
    c, s = math.cos(ang), math.sin(ang)
    return [(ox + (x - ox) * c - (y - oy) * s, oy + (x - ox) * s + (y - oy) * c) for x, y in pts]


def _cap_shapes(cx, top_y, width, color, ang, fs):
    """A mushroom cap worn on a letter: a dome with spots over a thin gill rim.
    Returns (polygon, fill, inked) in draw order, rotated by ang around the rim."""
    rx = width * 0.5
    ry = width * CAP_DOME
    base_y = top_y + fs * CAP_SINK
    rim = _ellipse_poly(cx, base_y, rx * 0.97, fs * 0.05, 0.0, 2 * math.pi, 32)
    dome = _ellipse_poly(cx, base_y, rx, ry, math.pi, 2 * math.pi, 40)
    dome += _ellipse_poly(cx, base_y, rx, fs * 0.03, 0.0, math.pi, 16)
    spots = [_ellipse_poly(cx + dx * rx, base_y - dy * ry, r * rx, r * rx * 0.78, 0.0, 2 * math.pi, 20)
             for dx, dy, r in CAP_SPOTS]
    out = [(rim, CAP_GILLS, True), (dome, color, True)]
    out += [(sp, SPOT, False) for sp in spots]
    return [(_rot_pts(pts, ang, cx, base_y), c, ink) for pts, c, ink in out]


def _fence_shapes(x0, x1, base_y, fsb, fs):
    """The garden fence behind the bottom word: the left half painted red, the right
    half blue, the middle picket snapped."""
    shapes = []
    pw, gap = fs * FENCE_PICKET, fs * FENCE_GAP
    top = base_y - fsb * FENCE_TOP
    bot = base_y - fsb * FENCE_BOTTOM
    n = int((x1 - x0 - pw) / gap) + 1
    span = (n - 1) * gap + pw
    left = (x0 + x1) * 0.5 - span * 0.5
    midx = (x0 + x1) * 0.5
    mid = (n - 1) / 2.0
    y = base_y - fsb * FENCE_RAIL
    for col, xa, xb in ((WOOD_RED, left - fs * 0.05, midx), (WOOD_BLUE, midx, left + span + fs * 0.05)):
        shapes.append(([(xa, y - fs * 0.04), (xb, y - fs * 0.04), (xb, y + fs * 0.04), (xa, y + fs * 0.04)], col, True))
    for i in range(n):
        x = left + i * gap
        col = WOOD_RED if i < mid else WOOD_BLUE
        t = top + fs * 0.04 * math.sin(i * 1.7)       # a bit uneven
        if abs(i - mid) < 0.6:
            # The snapped picket: a stump with a jagged top.
            h = (bot - t) * 0.45
            jag = [(x, bot), (x, t + h), (x + pw * 0.3, t + h - fs * 0.05), (x + pw * 0.55, t + h + fs * 0.02),
                   (x + pw * 0.8, t + h - fs * 0.04), (x + pw, t + h + fs * 0.01), (x + pw, bot)]
            shapes.append((jag, WOOD_RAW, True))
            continue
        pts = [(x, bot), (x, t + pw * 0.5), (x + pw * 0.5, t), (x + pw, t + pw * 0.5), (x + pw, bot)]
        shapes.append((pts, col, True))
    return shapes


def logo_layout(fs):
    """Letter boxes: list of (char, x, baseline_y, size, colour, index)."""
    out = []
    for word, size, base, color, off in ((TITLE_TOP, fs, LOGO_TOP_BASE * fs, RED, 0),
                                         (TITLE_BOTTOM, fs * LOGO_BOTTOM_SCALE, LOGO_BOTTOM_BASE * fs, BLUE,
                                          len(TITLE_TOP))):
        font = _font(size)
        widths = [font.getlength(ch) for ch in word]
        total = sum(widths) + (len(word) - 1) * LOGO_SPACING * fs
        x = LOGO_W * fs * 0.5 - total * 0.5
        for i, ch in enumerate(word):
            out.append((ch, x, base, size, color, off + i, widths[i]))
            x += widths[i] + LOGO_SPACING * fs
    return out


def _poly_layer(size, shapes, ink_w, ss):
    """Draws (polygon, fill, inked) shapes with an ink outline (supersampled)."""
    W, H = size
    img = Image.new("RGBA", (W * ss, H * ss), (0, 0, 0, 0))
    r = int(math.ceil(ink_w * ss)) + 2
    for pts, fill, inked in shapes:
        P = np.array(pts, dtype=np.float64) * ss
        # Work on the shape's bounding box only (+ the ink margin).
        bx0, by0 = np.floor(P.min(axis=0)).astype(int) - r
        bx1, by1 = np.ceil(P.max(axis=0)).astype(int) + r
        m = Image.new("L", (bx1 - bx0, by1 - by0), 0)
        ImageDraw.Draw(m).polygon([(x - bx0, y - by0) for x, y in P], fill=255)
        if inked and ink_w > 0:
            dist = ndi.distance_transform_edt(np.array(m) < 128)
            ink = Image.fromarray((np.clip(ink_w * ss - dist + 0.5, 0, 1) * 255).astype(np.uint8))
            img.paste(Image.new("RGBA", m.size, INK + (255,)), (int(bx0), int(by0)), ink)
        # Fill with a light top band and a darker bottom (a cheap "lit" look).
        fill_img = Image.new("RGBA", m.size, fill + (255,))
        grad = np.linspace(0.0, 1.0, m.size[1])[:, None] * np.ones((1, m.size[0]))
        shade = Image.new("RGBA", m.size, _darken(fill, 0.22) + (255,))
        fill_img = Image.composite(shade, fill_img, Image.fromarray((np.clip(grad * 1.6 - 0.6, 0, 1) * 255)
                                                                     .astype(np.uint8)))
        img.paste(fill_img, (int(bx0), int(by0)), m)
    return img.resize(size, Image.LANCZOS) if ss > 1 else img


def draw_logo(fs, tagline=False, shadow=True, ss=3):
    """The logo on a transparent canvas (LOGO_W x LOGO_H in fs units, + tagline)."""
    W = int(LOGO_W * fs)
    H = int((LOGO_H + (0.42 if tagline else 0.0)) * fs)
    pad = int(fs * 0.3)
    canvas = Image.new("RGBA", (W + pad * 2, H + pad * 2), (0, 0, 0, 0))
    letters = logo_layout(fs)
    bottom_letters = [l for l in letters if l[5] >= len(TITLE_TOP)]
    x0 = bottom_letters[0][1] - fs * FENCE_MARGIN
    x1 = bottom_letters[-1][1] + bottom_letters[-1][6] + fs * FENCE_MARGIN
    fsb = fs * LOGO_BOTTOM_SCALE
    # Fence behind the bottom word.
    fence = _fence_shapes(x0 + pad, x1 + pad, LOGO_BOTTOM_BASE * fs + pad, fsb, fs)
    fence_img = _poly_layer(canvas.size, fence, fs * FENCE_OUTLINE, ss)
    if shadow:
        sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        sh.paste(Image.new("RGBA", canvas.size, (0, 0, 0, 90)), (int(fs * 0.04), int(fs * 0.06)), fence_img.split()[3])
        canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(fs * 0.02)))
    canvas.alpha_composite(fence_img)
    ow = max(1, int(round(LOGO_OUTLINE * fs)))
    for ch, x, base, size, color, n, w in letters:
        font = _font(size * ss)
        # Static "bob" pose: the same wave TitleLogo animates.
        bob = math.sin(-n * 0.55 + 0.9) * LOGO_WAVE * fs
        tilt = math.sin(-n * 0.8 + 0.6) * 0.05
        lw, lh = int((w + fs) * ss), int(size * 1.9 * ss)
        layer = Image.new("RGBA", (lw, lh), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        ox, oy = fs * 0.5 * ss, size * 1.25 * ss          # baseline-left inside the layer
        if shadow:
            sh = Image.new("RGBA", (lw, lh), (0, 0, 0, 0))
            ImageDraw.Draw(sh).text((ox + fs * 0.04 * ss, oy + fs * 0.065 * ss), ch, font=font, anchor="ls",
                                    fill=(0, 0, 0, 92), stroke_width=ow * ss, stroke_fill=(0, 0, 0, 92))
            layer.alpha_composite(sh)
        d.text((ox, oy), ch, font=font, anchor="ls", fill=INK + (255,), stroke_width=ow * ss, stroke_fill=INK + (255,))
        d.text((ox - fs * 0.02 * ss, oy - fs * 0.027 * ss), ch, font=font, anchor="ls", fill=_lighten(color, 0.45))
        d.text((ox + fs * 0.007 * ss, oy + fs * 0.007 * ss), ch, font=font, anchor="ls", fill=color)
        caps = []
        cap_w = w * CAP_WIDTH
        letter_top = oy - size * LETTER_TOP * ss
        if n == 0:
            caps = _cap_shapes(ox + w * 0.5 * ss, letter_top, cap_w * ss, RED, -CAP_TILT, fs * ss)
        elif n == len(TITLE_TOP) + len(TITLE_BOTTOM) - 1:
            caps = _cap_shapes(ox + w * 0.5 * ss, letter_top, cap_w * ss, BLUE, CAP_TILT, fs * ss)
        if caps:
            cap_img = _poly_layer((lw, lh), caps, fs * 0.04 * ss, 1)
            layer.alpha_composite(cap_img)
        # Rotate around the letter's middle (TitleLogo pivots at baseline - 0.35 size).
        piv = (ox + w * 0.5 * ss, oy - size * 0.35 * ss)
        layer = layer.rotate(-math.degrees(tilt), resample=Image.BICUBIC, center=piv)
        layer = layer.resize((lw // ss, lh // ss), Image.LANCZOS)
        canvas.alpha_composite(layer, (int(round(x + pad - fs * 0.5)), int(round(base + bob + pad - size * 1.25))))
    if tagline:
        _draw_tagline(canvas, W * 0.5 + pad, (LOGO_H + 0.22) * fs + pad, fs * 0.26)
    return canvas


def _draw_tagline(img, cx, cy, size, color=(255, 246, 228)):
    font = _font(size)
    d = ImageDraw.Draw(img)
    ow = max(1, int(size * 0.12))
    d.text((cx + size * 0.05, cy + size * 0.08), TAGLINE, font=font, anchor="mm", fill=(0, 0, 0, 110),
           stroke_width=ow, stroke_fill=(0, 0, 0, 110))
    d.text((cx, cy), TAGLINE, font=font, anchor="mm", fill=color, stroke_width=ow, stroke_fill=INK + (255,))


def trim(img, margin=0):
    bbox = img.split()[3].point(lambda v: 255 if v > 4 else 0).getbbox()
    if not bbox:
        return img
    l, t, r, b = bbox
    return img.crop((max(0, l - margin), max(0, t - margin), min(img.width, r + margin), min(img.height, b + margin)))


# =============================================================================
# Big character renders (the game's own models, just bigger)
# =============================================================================
# name: (renderer, sheet id, frame, scale). Scale 1 = the 2x sprite sheets.
BIG_SCALE = 7.5
BIG = {
    "hero": ("rc", "player", "windup", BIG_SCALE),
    "neighbor": ("rc", "neighbor", "idle_a", BIG_SCALE),
    "icon_hero": ("rc", "player", "idle_a", 9.0),
    "grunt": ("rr", "raider_grunt", "walk_1", 2.6),
    "gunner": ("rr", "raider_gunner", "windup", 2.6),
    "bomber": ("rr", "raider_bomber", "walk_3", 2.6),
}


def _render_big(name):
    kind, char, frame, s = BIG[name]
    import render_characters as rc
    layout = (s, int(160 * s), int(144 * s), 80 * s, 140 * s, 1)
    if kind == "rr":
        import render_raiders as rr
        arr = rr.render_frame(char, frame, layout)
    else:
        arr = rc.render_frame(char, frame, layout)
    img = Image.fromarray(arr, "RGBA")
    l, t, r, b = img.split()[3].point(lambda v: 255 if v > 6 else 0).getbbox()
    # feet = the layout anchor, relative to the crop
    return name, img.crop((l, t, r, b)), (80 * s - l, 140 * s - t)


def render_bigs(names, workers):
    names = [n for n in names if n in BIG]
    if workers > 1:
        with Pool(workers) as pool:
            res = pool.map(_render_big, names, chunksize=1)
    else:
        res = [_render_big(n) for n in names]
    return {n: (img, feet) for n, img, feet in res}


# =============================================================================
# The scene: the hero's farm by day on the left, the neighbor's raid by night on
# the right, the painted fence between them.
# =============================================================================

def _smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _load(rel):
    return Image.open(os.path.join(SPRITES, rel)).convert("RGBA")


def _scaled(img, h=None, w=None):
    if h is not None:
        h = max(1, int(round(h)))
        w = max(1, int(round(img.width * h / img.height)))
    else:
        w = max(1, int(round(w)))
        h = max(1, int(round(img.height * w / img.width)))
    return img.resize((w, h), Image.LANCZOS)


def _paste_feet(canvas, img, x, y):
    """Bottom-centre anchored paste (like every world sprite in the game)."""
    canvas.alpha_composite(img, (int(round(x - img.width / 2)), int(round(y - img.height))))


def _blob_shadow(canvas, x, y, w, h, alpha=110):
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([x - w / 2, y - h / 2, x + w / 2, y + h / 2], fill=(10, 8, 20, alpha))
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(max(1.0, h * 0.25))))


def _night_grade(rgb):
    lum = rgb @ np.array([0.3, 0.55, 0.15])
    rgb = rgb * 0.6 + lum[..., None] * 0.4
    return rgb * np.array([0.42, 0.48, 0.82]) + np.array([6.0, 8.0, 26.0])


class Scene:
    """Painter for one store image. unit = the hero's height in pixels."""

    def __init__(self, W, H, horizon, unit, split=0.5, seed=7):
        self.W, self.H = W, H
        self.hz = horizon * H
        self.u = unit
        self.split = split * W
        self.rng = np.random.default_rng(seed)
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        slant = (yy - H * 0.5) * 0.18
        self.night = _smoothstep(self.split - W * 0.035, self.split + W * 0.035, xx + slant)
        self.world = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        self.glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    # --- sky ---------------------------------------------------------------------
    def sky(self):
        H, W = self.H, self.W
        t = np.clip(np.arange(H, dtype=np.float32) / max(self.hz, 1.0), 0.0, 1.0)[:, None, None]
        day = np.array([96, 170, 236.0]) * (1 - t) + np.array([255, 226, 178.0]) * t
        night = np.array([12, 16, 52.0]) * (1 - t) + np.array([74, 58, 120.0]) * t
        n = self.night[..., None]
        sky = day * (1 - n) + night * n
        img = Image.fromarray(np.clip(sky, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
        u = self.u
        # The sun (day side) and the moon + stars (night side).
        glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(glow)
        sx, sy, sr = W * 0.24, self.hz * 0.2, u * 0.13
        d.ellipse([sx - sr * 2.6, sy - sr * 2.6, sx + sr * 2.6, sy + sr * 2.6], fill=(255, 240, 190, 70))
        glow = glow.filter(ImageFilter.GaussianBlur(sr))
        d = ImageDraw.Draw(glow)
        d.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=(255, 246, 214, 255))
        mx, my, mr = W * 0.9, self.hz * 0.28, u * 0.12
        mg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(mg).ellipse([mx - mr * 2.4, my - mr * 2.4, mx + mr * 2.4, my + mr * 2.4], fill=(180, 190, 255, 60))
        glow.alpha_composite(mg.filter(ImageFilter.GaussianBlur(mr)))
        d = ImageDraw.Draw(glow)
        d.ellipse([mx - mr, my - mr, mx + mr, my + mr], fill=(242, 240, 226, 255))
        for cx, cy, r in ((-0.3, -0.2, 0.22), (0.25, 0.15, 0.3), (-0.1, 0.45, 0.16)):
            d.ellipse([mx + (cx - r) * mr, my + (cy - r) * mr, mx + (cx + r) * mr, my + (cy + r) * mr], fill=(214, 212, 200, 255))
        for _ in range(int(W * self.hz / 2600) + 12):
            x = self.rng.uniform(0, W)
            y = self.rng.uniform(0, self.hz * 0.85)
            r = self.rng.uniform(0.6, 1.8) * max(1.0, u / 300)
            a = int(self.rng.uniform(120, 255))
            if self.night[int(y), int(x)] > 0.6:
                d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 250, 230, a))
        img.alpha_composite(glow)
        # Soft clouds on the day side.
        clouds = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(clouds)
        for _ in range(9):
            cx = self.rng.uniform(0.0, 0.5) * W
            cy = self.rng.uniform(0.12, 0.6) * self.hz
            cw = self.rng.uniform(0.5, 1.1) * u
            for k in range(5):
                ox = self.rng.uniform(-0.5, 0.5) * cw
                oy = self.rng.uniform(-0.12, 0.05) * cw
                r = self.rng.uniform(0.16, 0.3) * cw
                d.ellipse([cx + ox - r, cy + oy - r * 0.7, cx + ox + r, cy + oy + r * 0.7], fill=(255, 252, 246, 150))
        clouds = clouds.filter(ImageFilter.GaussianBlur(u * 0.025))
        a = np.array(clouds.split()[3], dtype=np.float32) * (1.0 - self.night)
        clouds.putalpha(Image.fromarray(a.astype(np.uint8)))
        img.alpha_composite(clouds)
        self.sky_img = img

    # --- ground ------------------------------------------------------------------
    def hills(self):
        W, u, hz = self.W, self.u, self.hz
        for k, (col, amp, off, freq) in enumerate((((136, 178, 120), 0.16, -0.1, 2.3), ((104, 158, 86), 0.1, 0.02, 3.7))):
            xs = np.linspace(0, W, 200)
            ys = hz + off * u - amp * u * (0.6 + 0.4 * np.sin(xs / W * freq * math.pi + k * 1.3)) \
                * (0.7 + 0.3 * np.sin(xs / W * freq * 2.7 * math.pi + 0.4))
            pts = list(zip(xs, ys)) + [(W, self.H), (0, self.H)]
            layer = Image.new("RGBA", (W, self.H), (0, 0, 0, 0))
            ImageDraw.Draw(layer).polygon(pts, fill=col + (255,))
            self.world.alpha_composite(layer.filter(ImageFilter.GaussianBlur(max(0.6, u * 0.004))))

    def ground(self):
        W, H, u, hz = self.W, self.H, self.u, self.hz
        tile = _load("terrain/grass.png")
        ts = max(64, int(u * 0.9))
        tile = tile.resize((ts, ts), Image.LANCZOS)
        g = Image.new("RGBA", (W, int(H - hz) + 2))
        for y in range(0, g.height, ts):
            for x in range(0, W, ts):
                g.paste(tile, (x, y))
        arr = np.array(g, dtype=np.float32)
        t = np.linspace(0.0, 1.0, g.height)[:, None, None]
        arr[..., :3] = arr[..., :3] * (0.82 + 0.3 * t) * np.array([0.95, 1.02, 0.9])
        arr[..., 3] = 255
        g = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
        self.world.alpha_composite(g, (0, int(hz)))

    def props(self, spec):
        """Houses, trees, the farm, the lamp: positions in (x / W, y below horizon / unit, height / unit)."""
        for name, fx, fy, fh in spec:
            x, y, h = fx * self.W, self.hz + fy * self.u, fh * self.u
            if name == "farm":
                soil = _scaled(_load("farm/hd/soil.png"), w=h * 2.0)
                self.world.alpha_composite(soil, (int(x - soil.width / 2), int(y - soil.height / 2)))
                ph = h * 0.42
                for row in range(2):
                    for col in range(4):
                        kind = "gold" if (row + col) % 5 == 3 else "red"
                        pl = _scaled(_load("farm/hd/plant_%s_5_2.png" % kind), h=ph)
                        px = x + (col - 1.5) * soil.width * 0.22 + (row - 0.5) * soil.width * 0.05
                        py = y - soil.height * 0.12 + row * soil.height * 0.32
                        _paste_feet(self.world, pl, px, py)
                continue
            img = _load({"house_red": "buildings/hd/house_red.png", "house_blue": "buildings/hd/house_blue.png",
                         "tree": "environment/hd/tree_a.png", "lamp": "environment/hd/lamp_post.png",
                         "bush": "environment/hd/props/bush_flower.png"}[name])
            img = _scaled(img, h=h)
            _blob_shadow(self.world, x, y, img.width * 0.8, img.width * 0.14, 90)
            _paste_feet(self.world, img, x, y)
            glow_src = {"house_blue": "buildings/hd/house_blue_glow.png", "lamp": "environment/hd/lamp_post_glow.png"}
            if name in glow_src:
                gl = _scaled(_load(glow_src[name]), h=h)
                a = np.array(gl, dtype=np.float32)
                a[..., :3] = np.clip(a[..., :3] * 1.3 + np.array([40, 30, 0]), 0, 255)
                gl = Image.fromarray(a.astype(np.uint8), "RGBA")
                big = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
                _paste_feet(big, gl, x, y)
                self.glow.alpha_composite(big.filter(ImageFilter.GaussianBlur(max(1.0, h * 0.04))))
                self.glow.alpha_composite(big)

    def raiders(self, bigs, spec):
        for name, fx, fy, depth in spec:
            img, feet = bigs[name]
            # same size as the hero in game (scale 1 sheets), times depth (further back = smaller)
            s = self.u / BIG_HERO_H * BIG_SCALE / BIG[name][3] * depth
            img = img.resize((max(1, int(img.width * s)), max(1, int(img.height * s))), Image.LANCZOS)
            img = img.transpose(Image.FLIP_LEFT_RIGHT)
            x, y = fx * self.W, self.hz + fy * self.u
            _blob_shadow(self.world, x, y, img.width * 0.7, img.width * 0.12, 100)
            self.world.alpha_composite(img, (int(x - (img.width - feet[0] * s)), int(y - feet[1] * s)))

    def fence(self, base_fy, height):
        """The property line: a picket fence across the whole picture, red on the
        hero's side, blue on the neighbor's, one snapped picket in the middle."""
        u = self.u
        base = self.hz + base_fy * u
        top = base - height * u
        pw, gap = u * 0.085, u * 0.15
        shapes = []
        rail_ys = (base - height * u * 0.72, base - height * u * 0.28)
        for ry in rail_ys:
            shapes.append(([(-10, ry - u * 0.018), (self.split, ry - u * 0.018), (self.split, ry + u * 0.018),
                            (-10, ry + u * 0.018)], WOOD_RED, True))
            shapes.append(([(self.split, ry - u * 0.018), (self.W + 10, ry - u * 0.018), (self.W + 10, ry + u * 0.018),
                            (self.split, ry + u * 0.018)], WOOD_BLUE, True))
        n = int(self.W / gap) + 2
        first = self.split - pw / 2 - math.ceil(self.split / gap) * gap
        for i in range(n):
            x = first + i * gap
            t = top + u * 0.015 * math.sin(i * 1.9)
            if abs(x + pw / 2 - self.split) < gap * 0.4:
                h = (base - t) * 0.45
                shapes.append(([(x, base), (x, t + h), (x + pw * 0.3, t + h - u * 0.03), (x + pw * 0.55, t + h + u * 0.012),
                                (x + pw * 0.8, t + h - u * 0.025), (x + pw, t + h + u * 0.006), (x + pw, base)], WOOD_RAW, True))
                # the broken-off top lies in the grass
                bx, by = x + pw * 2.2, base + u * 0.02
                shapes.append(([(bx - h * 0.9, by - pw * 0.25), (bx, by - pw * 0.7), (bx + pw * 0.3, by - pw * 0.1),
                                (bx - h * 0.9, by + pw * 0.3)], WOOD_RAW, True))
                continue
            col = WOOD_RED if x + pw / 2 < self.split else WOOD_BLUE
            shapes.append(([(x, base), (x, t + pw * 0.5), (x + pw * 0.5, t), (x + pw, t + pw * 0.5), (x + pw, base)],
                           col, True))
        layer = _poly_layer((self.W, self.H), shapes, max(1.0, u * 0.009), 2)
        sh = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        sh.paste(Image.new("RGBA", sh.size, (20, 14, 30, 80)), (int(u * 0.03), int(u * 0.012)), layer.split()[3])
        self.world.alpha_composite(sh.filter(ImageFilter.GaussianBlur(max(1.0, u * 0.01))))
        self.world.alpha_composite(layer)

    # --- finish ------------------------------------------------------------------
    def compose(self):
        """Sky + world (graded by the day/night mask) + night glows."""
        arr = np.array(self.world, dtype=np.float32)
        n = self.night[..., None]
        arr[..., :3] = arr[..., :3] * (1 - n) + _night_grade(arr[..., :3]) * n
        world = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
        out = self.sky_img.copy()
        out.alpha_composite(world)
        g = np.array(self.glow, dtype=np.float32)
        g[..., 3] *= self.night
        glow = Image.fromarray(np.clip(g, 0, 255).astype(np.uint8), "RGBA")
        out = ImageChops.add(out.convert("RGB"), _premult(glow)).convert("RGBA")
        return out


def _premult(img):
    a = np.array(img, dtype=np.float32)
    rgb = a[..., :3] * a[..., 3:4] / 255.0
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")


BIG_HERO_H = 1.0   # set from the hero render in make_scene


def place_character(canvas, big, x, feet_y, height, flip=False, tint=None, night=False):
    """Pastes a big render so its feet are at (x, feet_y) and it is `height` px tall."""
    img, feet = big
    s = height / BIG_HERO_H
    img = img.resize((max(1, int(img.width * s)), max(1, int(img.height * s))), Image.LANCZOS)
    fx, fy = feet[0] * s, feet[1] * s
    if flip:
        img = img.transpose(Image.FLIP_LEFT_RIGHT)
        fx = img.width - fx
    if night:
        a = np.array(img, dtype=np.float32)
        a[..., :3] = a[..., :3] * np.array([0.78, 0.82, 1.0]) + np.array([0, 4, 18])
        img = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    _blob_shadow(canvas, x, feet_y, img.width * 0.62, img.width * 0.1, 130)
    canvas.alpha_composite(img, (int(round(x - fx)), int(round(feet_y - fy))))


def make_scene(W, H, L, bigs, logo=True, tagline=False):
    """One store image from a layout dict L (see LAYOUTS)."""
    global BIG_HERO_H
    BIG_HERO_H = bigs["hero"][0].height
    u = L["unit"] * H
    sc = Scene(W, H, L["horizon"], u, L.get("split", 0.5))
    sc.sky()
    sc.hills()
    sc.ground()
    sc.props(L["props"])
    if L.get("raiders"):
        sc.raiders(bigs, L["raiders"])
    sc.fence(L.get("fence_y", 0.42), L.get("fence_h", 0.3))
    img = sc.compose()
    hx, nx, fy = L["hero_x"] * W, L["neighbor_x"] * W, H - L["feet"] * u
    place_character(img, bigs["hero"], hx, fy, u)
    place_character(img, bigs["neighbor"], nx, fy, u * L.get("neighbor_h", 1.04), flip=True, night=True)
    if L.get("vignette", 0) > 0:
        img = _vignette(img, L["vignette"])
    if logo and "logo" in L:
        cx, cy, lw = L["logo"]
        lg = trim(draw_logo(512, tagline=tagline), 4)
        lg = _scaled(lg, w=lw * W)
        # a soft dark halo so the logo reads on any background
        halo = Image.new("RGBA", img.size, (0, 0, 0, 0))
        x0, y0 = int(cx * W - lg.width / 2), int(cy * H - lg.height / 2)
        halo.paste((16, 10, 30, 130), (x0, y0, x0 + lg.width, y0 + lg.height), lg.split()[3])
        img.alpha_composite(halo.filter(ImageFilter.GaussianBlur(lg.height * 0.06)))
        img.alpha_composite(lg, (int(cx * W - lg.width / 2), int(cy * H - lg.height / 2)))
    return img


def _vignette(img, amount):
    W, H = img.size
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    r = np.sqrt(((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2)
    k = 1.0 - amount * _smoothstep(0.55, 1.45, r)
    a = np.array(img, dtype=np.float32)
    a[..., :3] *= k[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


# =============================================================================
# Layouts (fractions of the image; unit = the hero's height / image height;
# props: (name, x / W, y below the horizon / unit, height / unit))
# =============================================================================
_WIDE_PROPS = [("tree", 0.03, -0.02, 0.75), ("tree", 0.4, -0.04, 0.5), ("house_red", 0.3, 0.0, 0.56),
               ("farm", 0.38, 0.17, 0.36), ("house_blue", 0.7, 0.0, 0.56), ("tree", 0.6, -0.04, 0.5),
               ("lamp", 0.6, 0.1, 0.46), ("tree", 0.98, -0.02, 0.75)]
_WIDE_RAIDERS = [("gunner", 0.58, 0.16, 0.38), ("grunt", 0.65, 0.2, 0.4)]
_TALL_PROPS = [("tree", 0.04, -0.02, 0.5), ("house_red", 0.22, 0.04, 0.42), ("farm", 0.3, 0.17, 0.26),
               ("house_blue", 0.8, 0.04, 0.42), ("lamp", 0.62, 0.1, 0.36), ("tree", 0.97, -0.02, 0.5)]
_TALL_RAIDERS = [("gunner", 0.64, 0.16, 0.3), ("grunt", 0.73, 0.2, 0.32)]

LAYOUTS = {
    "header_capsule": dict(dir="steam", size=(920, 430), horizon=0.58, unit=0.76, hero_x=0.15, neighbor_x=0.85,
                           feet=0.03, props=_WIDE_PROPS, raiders=_WIDE_RAIDERS, fence_y=0.36, fence_h=0.17,
                           logo=(0.5, 0.37, 0.53)),
    "small_capsule": dict(dir="steam", size=(462, 174), horizon=0.62, unit=1.05, hero_x=0.1, neighbor_x=0.9,
                          feet=-0.12, props=_WIDE_PROPS, fence_y=0.3, fence_h=0.15, logo=(0.5, 0.5, 0.62)),
    "main_capsule": dict(dir="steam", size=(1232, 706), horizon=0.58, unit=0.7, hero_x=0.19, neighbor_x=0.81,
                         feet=0.03, props=_WIDE_PROPS, raiders=_WIDE_RAIDERS, fence_y=0.38, fence_h=0.17,
                         logo=(0.5, 0.33, 0.52), tagline=True),
    "vertical_capsule": dict(dir="steam", size=(748, 896), horizon=0.5, unit=0.5, hero_x=0.27, neighbor_x=0.73,
                             feet=0.05, props=_TALL_PROPS, raiders=_TALL_RAIDERS, fence_y=0.36, fence_h=0.14,
                             logo=(0.5, 0.2, 0.88), tagline=True),
    "page_background": dict(dir="steam", size=(1438, 810), horizon=0.56, unit=0.62, hero_x=0.12, neighbor_x=0.88,
                            feet=0.04, props=_WIDE_PROPS, raiders=_WIDE_RAIDERS, fence_y=0.38, fence_h=0.17,
                            vignette=0.55, dim=0.62),
    "library_capsule": dict(dir="steam", size=(600, 900), horizon=0.52, unit=0.46, hero_x=0.27, neighbor_x=0.73,
                            feet=0.05, props=_TALL_PROPS, raiders=_TALL_RAIDERS, fence_y=0.36, fence_h=0.14,
                            logo=(0.5, 0.17, 0.92)),
    "library_hero": dict(dir="steam", size=(3840, 1240), horizon=0.56, unit=0.78, hero_x=0.37, neighbor_x=0.63,
                         feet=0.04, props=[("tree", 0.05, 0.0, 0.8), ("house_red", 0.17, 0.05, 0.62),
                                           ("tree", 0.27, -0.02, 0.7), ("farm", 0.24, 0.26, 0.3),
                                           ("house_blue", 0.83, 0.05, 0.62), ("lamp", 0.73, 0.16, 0.5),
                                           ("tree", 0.95, 0.0, 0.8)],
                         raiders=[("gunner", 0.75, 0.22, 0.4), ("grunt", 0.8, 0.27, 0.42), ("bomber", 0.87, 0.25, 0.4)],
                         fence_y=0.38, fence_h=0.17),
    "cover": dict(dir="itch", size=(630, 500), horizon=0.56, unit=0.66, hero_x=0.17, neighbor_x=0.83, feet=0.03,
                  props=_WIDE_PROPS, raiders=_WIDE_RAIDERS, fence_y=0.36, fence_h=0.17, logo=(0.5, 0.31, 0.68),
                  tagline=True),
}


# =============================================================================
# Branding: app icon, boot splash, transparent logo
# =============================================================================

def make_icon(bigs, size=1024):
    """The hero's head on a rounded square split red / blue (the feud). Reads as a
    red spotted cap even at 16 px."""
    S = size * 2
    W = S
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    n = _smoothstep(-0.02 * S, 0.02 * S, (xx - S * 0.5) + (yy - S * 0.5) * 0.35)[..., None]
    t = (yy / S)[..., None]
    red = np.array([255, 196, 120.0]) * (1 - t) + np.array([236, 92, 70.0]) * t
    blue = np.array([96, 132, 236.0]) * (1 - t) + np.array([34, 40, 110.0]) * t
    bg = red * (1 - n) + blue * n
    img = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    # rays behind the head
    rays = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(rays)
    for k in range(16):
        a0 = k * math.pi / 8
        d.polygon([(S * 0.5, S * 0.6), (S * 0.5 + math.cos(a0) * S, S * 0.6 + math.sin(a0) * S),
                   (S * 0.5 + math.cos(a0 + 0.2) * S, S * 0.6 + math.sin(a0 + 0.2) * S)], fill=(255, 255, 255, 34))
    img.alpha_composite(rays)
    head, feet = bigs["icon_hero"]
    # crop: the cap and the face (top 62% of the render)
    hc = head.crop((0, 0, head.width, int(head.height * 0.7)))
    hc = _scaled(hc, w=int(S * 0.86))
    img.alpha_composite(hc, (int(S * 0.5 - hc.width * 0.5), int(S * 1.0 - hc.height)))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([S * 0.03, S * 0.03, S * 0.97, S * 0.97], radius=S * 0.2, fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    # ink rim
    rim = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(rim).rounded_rectangle([S * 0.03, S * 0.03, S * 0.97, S * 0.97], radius=S * 0.2,
                                          outline=INK + (255,), width=int(S * 0.022))
    out.alpha_composite(rim)
    return out.resize((size, size), Image.LANCZOS)


def make_splash(W=1920, H=1080):
    """Boot splash: the logo + tagline on the splash colour (project.godot bg_color)."""
    img = Image.new("RGBA", (W, H), SPLASH_BG + (255,))
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    r = np.sqrt(((xx - W / 2) / W) ** 2 + ((yy - H * 0.46) / H) ** 2)
    glow = np.clip(1.0 - r * 1.6, 0, 1) ** 2
    a = np.array(img, dtype=np.float32)
    a[..., :3] += glow[..., None] * np.array([60, 40, 70])
    img = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    lg = _scaled(trim(draw_logo(400, tagline=True), 4), w=W * 0.56)
    img.alpha_composite(lg, (int(W / 2 - lg.width / 2), int(H * 0.47 - lg.height / 2)))
    return img


SPLASH_BG = (26, 20, 36)     # project.godot boot_splash/bg_color = Color(0.102, 0.078, 0.141)


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, optimize=True)
    print("wrote", os.path.relpath(path, ROOT), "%d x %d" % img.size)


# =============================================================================
# Main
# =============================================================================

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    preview = None
    cache = None
    for i, a in enumerate(sys.argv):
        if a == "--preview" and i + 1 < len(sys.argv):
            preview = sys.argv[i + 1]
            args = [x for x in args if x != preview]
        if a == "--cache" and i + 1 < len(sys.argv):
            cache = sys.argv[i + 1]
            args = [x for x in args if x != cache]

    def want(job):
        return not args or any(a in job for a in args)

    jobs = ["logo", "icon", "splash"] + list(LAYOUTS)
    jobs = [j for j in jobs if want(j)]
    need = set()
    if any(j in LAYOUTS for j in jobs):
        need |= {"hero", "neighbor", "grunt", "gunner", "bomber"}
    if "icon" in jobs or "community_icon" in jobs:
        need |= {"icon_hero"}
    bigs = {}
    todo = sorted(need)
    if cache:
        os.makedirs(cache, exist_ok=True)
        for n in list(todo):
            p = os.path.join(cache, n + ".png")
            if os.path.exists(p):
                im = Image.open(p)
                bigs[n] = (im.copy(), tuple(float(v) for v in im.info.get("feet", "0,0").split(",")))
                todo.remove(n)
    workers = int(os.environ.get("RENDER_WORKERS", min(4, os.cpu_count() or 1)))
    if todo:
        print("rendering", ", ".join(todo))
        fresh = render_bigs(todo, workers)
        bigs.update(fresh)
        if cache:
            from PIL import PngImagePlugin
            for n, (im, feet) in fresh.items():
                info = PngImagePlugin.PngInfo()
                info.add_text("feet", "%f,%f" % feet)
                im.save(os.path.join(cache, n + ".png"), pnginfo=info)
    made = []
    if "logo" in jobs:
        lg = trim(draw_logo(560, tagline=False), 8)
        save(_scaled(lg, w=1600), os.path.join(BRAND_DIR, "logo.png"))
        # Steam library logo: transparent, logo only, centred with room around it.
        canvas = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
        l2 = _scaled(lg, w=1100)
        if l2.height > 620:
            l2 = _scaled(lg, h=620)
        canvas.alpha_composite(l2, ((1280 - l2.width) // 2, (720 - l2.height) // 2))
        save(canvas, os.path.join(STEAM_DIR, "library_logo.png"))
        made.append(canvas)
    if "icon" in jobs:
        icon = make_icon(bigs)
        save(icon, os.path.join(BRAND_DIR, "icon.png"))
        save(icon.resize((256, 256), Image.LANCZOS), os.path.join(BRAND_DIR, "icon_256.png"))
        icon.save(os.path.join(BRAND_DIR, "icon.ico"), sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64),
                                                              (128, 128), (256, 256)])
        print("wrote assets/branding/icon.ico (16..256)")
        com = Image.new("RGBA", (184, 184), (0, 0, 0, 0))
        com.alpha_composite(icon.resize((184, 184), Image.LANCZOS))
        save(com, os.path.join(STEAM_DIR, "community_icon.png"))
        made.append(icon)
    if "splash" in jobs:
        sp = make_splash()
        save(sp.convert("RGB"), os.path.join(BRAND_DIR, "splash.png"))
        made.append(sp)
    for name in jobs:
        if name not in LAYOUTS:
            continue
        L = LAYOUTS[name]
        W, H = L["size"]
        img = make_scene(W, H, L, bigs, logo="logo" in L, tagline=L.get("tagline", False))
        if L.get("dim"):
            a = np.array(img, dtype=np.float32)
            a[..., :3] *= L["dim"]
            img = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA").filter(ImageFilter.GaussianBlur(1.2))
        out = os.path.join(STEAM_DIR if L["dir"] == "steam" else ITCH_DIR, name + ".png")
        save(img.convert("RGB"), out)
        made.append(img)
    if preview and made:
        os.makedirs(preview, exist_ok=True)
        for k, im in enumerate(made):
            im.save(os.path.join(preview, "store_%02d.png" % k))


if __name__ == "__main__":
    main()
