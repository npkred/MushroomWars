#!/usr/bin/env python3
"""Cut the recorded trailer footage into a trailer, vertical social clips and store GIFs.

Input: the folder tools/make_trailer.sh records into (default marketing/trailer/raw/):
  raw.avi     Godot Movie Maker output of tests/shots/v09_trailer.gd (1920x1080, 30 fps,
              MJPEG + 48 kHz PCM with the game's sound effects; in-game music is muted)
  marks.json  beat name -> first/last movie frame, plus the GameConfig title strings

Output (default marketing/trailer/, all git-ignored):
  trailer_draft.mp4        1920x1080 H.264, captions + soundtrack from assets/audio/music
  clip_<name>.mp4          1080x1920 vertical clips (TikTok / Shorts / Reels), 15-30 s
  gif_<name>.gif           store-page GIFs, 616 px wide (Steam description width), <= 3 MB
  frames/                  contact frames from every output, to eyeball the cut

    python3 tools/trailer_cut.py                         # everything
    python3 tools/trailer_cut.py --only trailer --fast   # quick preview of the trailer
    python3 tools/trailer_cut.py --list                  # beats found in marks.json

The edit lives in the tables below (TRAILER, CLIPS, GIFS): beat, in point and length in
seconds from the beat's start, caption. Change them and rerun; no re-recording needed
unless the staging in v09_trailer.gd changes. Needs ffmpeg/ffprobe on PATH (drawtext
with libfreetype, libx264). Only the Python standard library.
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = "assets/fonts/LilitaOne-Regular.woff2"
MUSIC_DIR = "assets/audio/music"
FPS = 30

# Brand colors of the code-drawn logo (TitleLogo): top word red, bottom word blue.
RED = "0xF4505C"
BLUE = "0x4F86F7"
CREAM = "0xFFF6DC"
GOLD = "0xFFD54A"
INK = "0x140A06"

# --- The edit ---------------------------------------------------------------------------
# (beat, in sec, length sec, caption). The cold open has no music: the rocket's boom
# lands, then the logo hits with the music.
TRAILER = [
    ("night_rocket", 0.35, 2.5, ""),
    ("title_card", 0.25, 3.9, ""),
    ("day_village", 0.3, 4.0, "Grow a mushroom village"),
    ("day_farm", 0.35, 3.6, "Farm by day"),
    ("day_build", 0.3, 3.0, "Build defenses"),
    ("day_shop", 0.4, 2.2, "Buy bigger guns"),
    ("dusk", 4.0, 4.2, "Then night falls..."),
    ("night_minigun", 2.0, 4.2, "Hold the line"),
    ("duel_bomb", 0.2, 3.8, "Your neighbor fights dirty"),
    ("ko_launch", 0.3, 2.4, "So do you"),
    ("raid", 0.0, 2.4, "Raid his house"),
    ("mega_blue", 0.3, 5.3, "Survive the blood moon"),
    ("victory", 0.1, 2.6, ""),
    ("end_card", 0.2, 5.0, ""),
]
# (first index, last index, music file, volume): which TRAILER segments each loop covers.
TRAILER_MUSIC = [
    (1, 5, "day", 0.9),
    (6, 10, "siege", 0.9),
    (11, 12, "boss", 0.9),
    (13, 13, "menu", 0.9),
]

# Vertical clips: segments as above plus an optional horizontal focus (0 = left edge,
# 0.5 = centre, 1 = right edge of the 1920 frame) for the 1200 px wide crop.
CLIPS = {
    "night_raid": {
        "music": [(0, 5, "siege", 0.9)],
        "segments": [
            ("night_rocket", 0.35, 2.5, "One rocket.", 0.6),
            ("night_minigun", 2.0, 4.0, "One minigun.", 0.6),
            ("duel_bomb", 0.2, 3.8, "He throws bombs...", 0.55),
            ("ko_launch", 0.3, 2.4, "...you throw HIM", 0.55),
            ("raid", 0.0, 2.4, "Then raid his house", 0.6),
            ("end_card", 0.6, 3.4, "", 0.5),
        ],
    },
    "day_to_night": {
        "music": [(0, 3, "day", 0.9), (4, 6, "siege", 0.9)],
        "segments": [
            ("day_village", 0.3, 3.6, "Farm by day", 0.5),
            ("day_farm", 0.35, 3.4, "Golden flowers pay extra", 0.5),
            ("day_build", 0.3, 3.0, "Build defenses", 0.5),
            ("day_shop", 0.4, 2.0, "Buy guns", 0.5),
            ("dusk", 4.0, 4.2, "Night falls...", 0.5),
            ("night_minigun", 2.0, 4.0, "Defend your village", 0.6),
            ("end_card", 0.6, 3.4, "", 0.5),
        ],
    },
    "boss_fight": {
        "music": [(0, 1, "siege", 0.9), (2, 4, "boss", 0.9)],
        "segments": [
            ("ko_launch", 0.3, 2.4, "Knock him out...", 0.55),
            ("raid", 0.0, 2.4, "...wreck his house...", 0.6),
            ("mega_blue", 0.2, 5.5, "...and he comes back HUGE", 0.6),
            ("victory", 0.1, 2.6, "...then win the feud", 0.5),
            ("end_card", 0.6, 3.6, "", 0.5),
        ],
    },
}

# Store GIFs: (name, beat, in, length).
GIFS = [
    ("rocket", "night_rocket", 0.35, 2.5),
    ("ko_launch", "ko_launch", 0.3, 2.3),
    ("village", "day_village", 0.6, 3.4),
]
# GIF encodes tried in turn, (fps, width), until one fits GIF_MAX_MB (keeps the store page
# light; Steam shows description images at most 616 px wide).
GIF_TRIES = [(15, 616), (12, 616), (12, 540), (10, 480)]
GIF_MAX_MB = 3.0


# --- Helpers ----------------------------------------------------------------------------

def run(cmd: list[str], quiet: bool = True) -> None:
    res = subprocess.run(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0:
        print(" ".join(cmd), file=sys.stderr)
        print(res.stderr[-4000:], file=sys.stderr)
        raise SystemExit(f"ffmpeg failed ({res.returncode})")
    if not quiet:
        print(res.stderr[-2000:])


def shown(path: str) -> str:
    r = os.path.relpath(path, ROOT)
    return path if r.startswith("..") else r


def rel(path: str) -> str:
    """ffmpeg filter arguments choke on ':' (Windows drives): pass paths relative to ROOT."""
    return os.path.relpath(path, ROOT).replace("\\", "/")


def text_filter(work: str, key: str, text: str, size: int, color: str, y: str, start: float = 0.15,
                length: float = 0.0, border: int = 9) -> str:
    """A drawtext filter that fades in at `start` and out before `length` (0 = never)."""
    path = os.path.join(work, f"text_{key}.txt")
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    fade_in = f"if(lt(t,{start}),0,if(lt(t,{start + 0.18}),(t-{start})/0.18,1))"
    alpha = fade_in if length <= 0 else f"if(gt(t,{length - 0.25}),max(0,({length}-t)/0.25),{fade_in})"
    if start < 0:  # always on (the clip's title bands)
        alpha = "1"
    return (f"drawtext=fontfile={FONT}:textfile={rel(path)}:fontsize={size}:fontcolor={color}"
            f":borderw={border}:bordercolor={INK}:shadowx=0:shadowy=6:shadowcolor={INK}@0.6"
            f":x=(w-text_w)/2:y={y}:alpha='{alpha}'")


class Footage:
    def __init__(self, raw_dir: str):
        self.raw_dir = raw_dir
        self.avi = os.path.join(raw_dir, "raw.avi")
        with open(os.path.join(raw_dir, "marks.json"), encoding="utf-8") as f:
            self.marks = json.load(f)
        self.fps = float(self.marks.get("fps", FPS))
        self.beats = {b["name"]: b for b in self.marks.get("beats", [])}
        if not os.path.isfile(self.avi):
            raise SystemExit(f"no footage at {self.avi}: run tools/make_trailer.sh first")

    def span(self, beat: str, t_in: float, length: float) -> tuple[float, float]:
        if beat not in self.beats:
            raise SystemExit(f"beat '{beat}' is not in marks.json (re-record?)")
        b = self.beats[beat]
        start = b["start"] / self.fps
        end = b["end"] / self.fps
        s = min(start + t_in, end - 0.5)
        return s, max(0.5, min(length, end - s))


def encode_segment(foot: Footage, work: str, idx: int, seg: tuple, layout: str, fast: bool,
                   cta: str, first: bool, last: bool) -> tuple[str, float]:
    beat, t_in, length, caption = seg[:4]
    focus = seg[4] if len(seg) > 4 else 0.5
    start, length = foot.span(beat, t_in, length)
    out = os.path.join(work, f"seg_{idx:02d}.mp4")
    chain = []
    if layout == "wide":
        chain.append("[0:v]fps=30,scale=1920:1080,setsar=1")
        if caption:
            chain.append(text_filter(work, f"{idx}", caption, 92, CREAM, "h*0.80", 0.15, length))
    else:
        crop_x = int(round((1920 - 1200) * focus))
        title_top = foot.marks.get("title_top", "")
        title_bottom = foot.marks.get("title_bottom", "")
        chain.append(
            "[0:v]fps=30,split[a][b];"
            "[a]scale=-2:1920,crop=1080:1920,gblur=sigma=38,eq=brightness=-0.16:saturation=1.2[bg];"
            f"[b]crop=1200:1080:{crop_x}:0,scale=1080:972[fg];"
            "[bg][fg]overlay=0:474,setsar=1")
        chain.append(text_filter(work, f"{idx}_t1", title_top, 150, RED, "70", -1.0, 0.0, 12))
        chain.append(text_filter(work, f"{idx}_t2", title_bottom, 150, BLUE, "230", -1.0, 0.0, 12))
        if caption:
            chain.append(text_filter(work, f"{idx}_c", caption, 84, CREAM, "1530", 0.1, length))
        if cta:
            chain.append(text_filter(work, f"{idx}_cta", cta, 64, GOLD, "1740", -1.0, 0.0))
    if first:
        chain.append("fade=t=in:st=0:d=0.25")
    if last:
        chain.append(f"fade=t=out:st={max(0.0, length - 0.9):.3f}:d=0.9")
    vf = ",".join(chain) + "[v]"
    af = (f"[0:a]aresample=48000,aformat=channel_layouts=stereo,afade=t=in:d=0.03,"
          f"afade=t=out:st={max(0.0, length - 0.06):.3f}:d=0.06[a]")
    run(["ffmpeg", "-y", "-v", "error", "-ss", f"{start:.3f}", "-t", f"{length:.3f}", "-i", rel(foot.avi),
         "-filter_complex", vf + ";" + af, "-map", "[v]", "-map", "[a]",
         "-c:v", "libx264", "-preset", "ultrafast" if fast else "medium", "-crf", "30" if fast else "18",
         "-pix_fmt", "yuv420p", "-r", "30", "-c:a", "pcm_s16le", "-ar", "48000", rel(out)])
    return out, length


def cut(foot: Footage, segments: list, music: list, out_path: str, layout: str, fast: bool, cta: str,
        work: str) -> None:
    os.makedirs(work, exist_ok=True)
    parts, lengths = [], []
    for i, seg in enumerate(segments):
        p, length = encode_segment(foot, work, i, seg, layout, fast, cta, i == 0, i == len(segments) - 1)
        parts.append(p)
        lengths.append(length)
        print(f"  {seg[0]:<14} {length:4.1f} s  {seg[3]}")
    listing = os.path.join(work, "concat.txt")
    with open(listing, "w", encoding="utf-8") as f:
        for p in parts:
            f.write(f"file '{os.path.abspath(p)}'\n")
    joined = os.path.join(work, "joined.mkv")
    run(["ffmpeg", "-y", "-v", "error", "-f", "concat", "-safe", "0", "-i", rel(listing), "-c", "copy", rel(joined)])
    total = sum(lengths)
    # Soundtrack: each music region loops its file under its segments, fades at both ends
    # and overlaps the next region by a short crossfade; the game's sound effects sit on top.
    inputs = ["-i", rel(joined)]
    filters, labels = ["[0:a]volume=0.85[sfx]"], ["[sfx]"]
    for n, (first, last, name, vol) in enumerate(music):
        t0 = sum(lengths[:first])
        dur = sum(lengths[first:last + 1]) + (0.6 if last < len(lengths) - 1 else 0.0)
        fade_out = 0.6 if last < len(lengths) - 1 else min(1.2, dur / 3)
        inputs += ["-stream_loop", "-1", "-i", rel(os.path.join(ROOT, MUSIC_DIR, name + ".wav"))]
        ms = int(round(t0 * 1000))
        filters.append(f"[{n + 1}:a]aresample=48000,aformat=channel_layouts=stereo,atrim=0:{dur:.3f},"
                       f"afade=t=in:d=0.12,afade=t=out:st={dur - fade_out:.3f}:d={fade_out:.3f},"
                       f"volume={vol},adelay={ms}|{ms}[m{n}]")
        labels.append(f"[m{n}]")
    filters.append("".join(labels) + f"amix=inputs={len(labels)}:duration=first:normalize=0,"
                   "loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000[mix]")
    run(["ffmpeg", "-y", "-v", "error"] + inputs +
        ["-filter_complex", ";".join(filters), "-map", "0:v", "-map", "[mix]", "-c:v", "copy",
         "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", "-t", f"{total:.3f}", rel(out_path)])
    print(f"-> {shown(out_path)}  ({total:.1f} s, {os.path.getsize(out_path) / 1e6:.1f} MB)")


def gif(foot: Footage, name: str, beat: str, t_in: float, length: float, out_dir: str) -> None:
    start, length = foot.span(beat, t_in, length)
    out = os.path.join(out_dir, f"gif_{name}.gif")
    for fps, width in GIF_TRIES:
        run(["ffmpeg", "-y", "-v", "error", "-ss", f"{start:.3f}", "-t", f"{length:.3f}", "-i", rel(foot.avi),
             "-filter_complex", f"fps={fps},scale={width}:-1:flags=lanczos,split[a][b];"
             "[a]palettegen=max_colors=160:stats_mode=diff[p];"
             "[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle",
             "-loop", "0", rel(out)])
        if os.path.getsize(out) <= GIF_MAX_MB * 1e6:
            break
    print(f"-> {shown(out)}  ({length:.1f} s, {fps} fps, {width} px, {os.path.getsize(out) / 1e6:.1f} MB)")


def contact_frames(video: str, frames_dir: str, every: float) -> None:
    os.makedirs(frames_dir, exist_ok=True)
    stem = os.path.splitext(os.path.basename(video))[0]
    run(["ffmpeg", "-y", "-v", "error", "-i", rel(video), "-vf", f"fps=1/{every},scale=640:-2",
         rel(os.path.join(frames_dir, f"{stem}_%02d.jpg"))])


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("raw_dir", nargs="?", default=os.path.join(ROOT, "marketing", "trailer", "raw"))
    ap.add_argument("out_dir", nargs="?", default=os.path.join(ROOT, "marketing", "trailer"))
    ap.add_argument("--only", choices=["trailer", "clips", "gifs"], help="make just one kind")
    ap.add_argument("--fast", action="store_true", help="quick low-quality encode (preview)")
    ap.add_argument("--cta", default="Wishlist now on Steam", help="call to action on the vertical clips")
    ap.add_argument("--list", action="store_true", help="print the recorded beats and exit")
    ap.add_argument("--no-frames", action="store_true", help="skip the contact frames")
    args = ap.parse_args()
    if not shutil.which("ffmpeg"):
        raise SystemExit("ffmpeg not found on PATH")
    raw_dir = os.path.abspath(args.raw_dir)
    out_dir = os.path.abspath(args.out_dir)
    foot = Footage(raw_dir)
    if args.list:
        for name, b in foot.beats.items():
            print(f"{name:<14} {b['start'] / foot.fps:7.2f} s  {(b['end'] - b['start']) / foot.fps:5.2f} s")
        return 0
    os.makedirs(out_dir, exist_ok=True)
    work = os.path.join(raw_dir, "cut_work")
    frames = os.path.join(out_dir, "frames")
    if args.only in (None, "trailer"):
        print("trailer:")
        out = os.path.join(out_dir, "trailer_draft.mp4")
        cut(foot, TRAILER, TRAILER_MUSIC, out, "wide", args.fast, "", os.path.join(work, "trailer"))
        if not args.no_frames:
            contact_frames(out, frames, 2.0)
    if args.only in (None, "clips"):
        for name, clip in CLIPS.items():
            print(f"clip {name}:")
            out = os.path.join(out_dir, f"clip_{name}.mp4")
            cut(foot, clip["segments"], clip["music"], out, "vertical", args.fast, args.cta,
                os.path.join(work, "clip_" + name))
            if not args.no_frames:
                contact_frames(out, frames, 4.0)
    if args.only in (None, "gifs"):
        print("gifs:")
        for name, beat, t_in, length in GIFS:
            gif(foot, name, beat, t_in, length, out_dir)
    shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
