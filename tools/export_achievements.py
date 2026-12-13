#!/usr/bin/env python3
"""Export the medals as Steam achievements (v0.9 [PAD]).

    python3 tools/export_achievements.py

Reads data/medals/medal_catalog.gd (one medal per line) and the badge art from
assets/sprites/ui/medals/<tier>_<icon>.png, and writes into marketing/steam/achievements/:

  * achievements.csv   one row per medal: api_name (= medal id, what Platform sends to
                       Steam), display_name, description, hidden (1 = secret medal; the
                       Steam description is then the medal's hint), tier, icon, icon_locked
  * icons/<id>.png     64x64 achieved icon (badge on a dark plate, no transparency:
                       Steam shows icons on its own dark UI and re-encodes them)
  * icons/<id>_locked.png  64x64 locked icon (same badge, greyscale + dimmed)

Steamworks has no bulk import for achievements: enter each row by hand in
App Admin > Stats & Achievements > Achievements (docs/STEAM.md); the CSV is the checklist.
Deterministic: same catalog + art = same files. Needs: Python 3, pillow.
"""
import csv
import os
import re
import sys

from PIL import Image, ImageEnhance, ImageOps

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CATALOG = os.path.join(ROOT, "data/medals/medal_catalog.gd")
ART = os.path.join(ROOT, "assets/sprites/ui/medals")
OUT = os.path.join(ROOT, "marketing/steam/achievements")
ICON_SIZE = 64
PLATE = (27, 21, 33)            # dark plate behind the badge (MetaStyle ink, a bit lighter)
BADGE_SCALE = 1.22              # the badge PNG has a margin for its shadow: crop it a bit
LOCKED_DIM = 0.55


def _field(line, name):
    """String value of `"name": "..."` (or &"..." / StringName) in one catalog line."""
    m = re.search(r'"%s":\s*&?"((?:[^"\\]|\\.)*)"' % name, line)
    return m.group(1).replace('\\"', '"') if m else ""


def read_medals():
    medals = []
    with open(CATALOG, encoding="utf-8") as f:
        for line in f:
            if '"id": &"' not in line:
                continue
            medals.append({
                "id": _field(line, "id"),
                "name": _field(line, "name"),
                "desc": _field(line, "desc"),
                "tier": _field(line, "tier"),
                "icon": _field(line, "icon"),
                "secret": bool(re.search(r'"secret":\s*true', line)),
                "hint": _field(line, "hint"),
            })
    return medals


def make_icon(badge_path):
    badge = Image.open(badge_path).convert("RGBA")
    big = ICON_SIZE * 4
    side = int(round(big * BADGE_SCALE))
    badge = badge.resize((side, side), Image.LANCZOS)
    plate = Image.new("RGBA", (big, big), PLATE + (255,))
    off = (big - side) // 2
    plate.alpha_composite(badge, (off, off))
    icon = plate.resize((ICON_SIZE, ICON_SIZE), Image.LANCZOS).convert("RGB")
    locked = ImageOps.grayscale(icon).convert("RGB")
    locked = ImageEnhance.Brightness(locked).enhance(LOCKED_DIM)
    return icon, locked


def main():
    medals = read_medals()
    if not medals:
        sys.exit("no medals found in %s" % CATALOG)
    icons_dir = os.path.join(OUT, "icons")
    os.makedirs(icons_dir, exist_ok=True)
    rows = []
    for m in medals:
        badge = os.path.join(ART, "%s_%s.png" % (m["tier"], m["icon"]))
        if not os.path.exists(badge):
            sys.exit("missing badge art %s (run tools/make_medal_art.py)" % badge)
        icon, locked = make_icon(badge)
        icon_name = "%s.png" % m["id"]
        locked_name = "%s_locked.png" % m["id"]
        icon.save(os.path.join(icons_dir, icon_name), optimize=True)
        locked.save(os.path.join(icons_dir, locked_name), optimize=True)
        rows.append({
            "api_name": m["id"],
            "display_name": m["name"],
            "description": m["hint"] if m["secret"] and m["hint"] else m["desc"],
            "hidden": 1 if m["secret"] else 0,
            "tier": m["tier"],
            "icon": "icons/" + icon_name,
            "icon_locked": "icons/" + locked_name,
        })
    with open(os.path.join(OUT, "achievements.csv"), "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0].keys()), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    print("%d achievements -> %s" % (len(rows), os.path.relpath(OUT, ROOT)))


if __name__ == "__main__":
    main()
