#!/usr/bin/env python3
"""Tater the skinny pig: a little AI creature that lives in its own world.

  python tater.py run               # live forever, one moment every 60 s (Ctrl+C to stop)
  python tater.py run --ticks 10 --every 5
  python tater.py talk "hi Tater!"  # say something; Tater hears it next moment
  python tater.py status            # how is Tater doing?
  python tater.py run --offline     # test without Claude (random brain, no cost)

Everything Tater does is saved in save/:
  diary.md      Tater's thoughts, moment by moment
  art/*.svg     Tater's paintings (open save/gallery.html to see them all)
  world.json    the world and Tater's body, goals and beliefs about themself
  memory.jsonl  the long-term memory of everything that happened

  python tater.py site OUT_DIR      # build the public website (index.html + data.json + art/)
"""

import argparse
import html
import os
import shutil
from datetime import datetime, timezone
import json
import re
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

from world import World

SAVE = Path(__file__).parent / "save"
REFLECT_EVERY = 8  # ticks between reflections


# --- memory --------------------------------------------------------------------

def remember(entry):
    SAVE.mkdir(parents=True, exist_ok=True)
    with open(SAVE / "memory.jsonl", "a") as f:
        f.write(json.dumps(entry) + "\n")


def recall(n=10):
    path = SAVE / "memory.jsonl"
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text().splitlines()[-n:]]


def memory_text(world):
    s = world.s
    lines = ["=== Who you are (your own beliefs) ===", *("- " + b for b in s["about_me"]),
             f"Your current goal: {s['current_goal']}", f"Your mood lately: {s['mood']}", "",
             "=== Your recent memories ==="]
    for m in recall(8):
        lines.append(f"[{m['time']}] at {m['place']}: I thought \"{m['thought']}\" and did {m['action']}"
                     f"{' ' + m['target'] if m['target'] else ''}. {m['result']}")
    if s["recent_events"]:
        lines += ["", "=== Things that happened around you ===", *s["recent_events"][-5:]]
    return "\n".join(lines)


# --- diary and art ---------------------------------------------------------------

def diary(text):
    SAVE.mkdir(parents=True, exist_ok=True)
    with open(SAVE / "diary.md", "a") as f:
        f.write(text + "\n")


def clean_svg(svg: str):
    """Keep Tater's art safe to open: no scripts, events, links or embedded files."""
    svg = svg.strip()
    if not svg.startswith("<svg") or len(svg) > 60_000:
        return None
    svg = re.sub(r"<script.*?</script>", "", svg, flags=re.S | re.I)
    svg = re.sub(r"<(foreignObject|image)\b[^>]*/>", "", svg, flags=re.I)
    svg = re.sub(r"<(foreignObject|image)\b.*?</\1>", "", svg, flags=re.S | re.I)
    svg = re.sub(r"</?a\b[^>]*>", "", svg, flags=re.I)  # unwrap links, keep what they contain
    svg = re.sub(r"\son\w+\s*=\s*(\"[^\"]*\"|'[^']*')", "", svg, flags=re.I)
    svg = re.sub(r"\s(xlink:)?href\s*=\s*(\"[^\"#][^\"]*\"|'[^'#][^']*')", "", svg, flags=re.I)
    if 'xmlns="http://www.w3.org/2000/svg"' not in svg:
        svg = svg.replace("<svg", '<svg xmlns="http://www.w3.org/2000/svg"', 1)
    try:
        ET.fromstring(svg)
    except ET.ParseError:
        return None
    return svg


def save_art(world, art):
    svg = clean_svg(art.get("svg", ""))
    if not svg:
        return None
    n = len(world.s["artworks"]) + 1
    slug = re.sub(r"[^a-z0-9]+", "-", art["title"].lower()).strip("-")[:40] or "untitled"
    (SAVE / "art").mkdir(parents=True, exist_ok=True)
    name = f"{n:03d}-{slug}.svg"
    (SAVE / "art" / name).write_text(svg)
    world.s["artworks"].append({"file": name, "title": art["title"] or "Untitled",
                                "description": art["description"], "when": world.clock()})
    build_gallery(world)
    return name


def build_gallery(world):
    cards = "\n".join(
        f'<figure><img src="art/{html.escape(a["file"])}" alt="{html.escape(a["title"])}">'
        f'<figcaption><b>{html.escape(a["title"])}</b><br><small>{html.escape(a["when"])}</small>'
        f'<p>{html.escape(a["description"])}</p></figcaption></figure>'
        for a in reversed(world.s["artworks"]))
    (SAVE / "gallery.html").write_text(f"""<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Tater's Gallery</title>
<style>body{{font-family:Georgia,serif;background:#f6efe4;color:#4a3b2f;margin:2rem}}
h1{{font-weight:normal}} main{{display:grid;grid-template-columns:repeat(auto-fill,minmax(280px,1fr));gap:1.5rem}}
figure{{margin:0;background:#fffaf2;padding:1rem;border-radius:12px;box-shadow:0 2px 8px #0001}}
img{{width:100%;border-radius:6px;background:white}} p{{margin:.4rem 0 0}}</style></head>
<body><h1>Tater's Gallery</h1><p>Painted with veggie juice by a skinny pig.</p><main>
{cards}
</main></body></html>""")


# --- one moment of Tater's life ------------------------------------------------------

def pop_inbox():
    path = SAVE / "inbox.jsonl"
    if not path.exists():
        return []
    msgs = [json.loads(line)["text"] for line in path.read_text().splitlines() if line.strip()]
    path.unlink()
    return msgs


def tick(world, brain):
    event = world.maybe_random_event()
    inbox = pop_inbox()
    when, place = world.clock(), world.s["location"]

    choice = brain.decide(world.describe(), memory_text(world), inbox)
    result = world.apply(choice["action"], choice["target"])
    world.s["mood"] = choice["mood"] or world.s["mood"]

    art_file = None
    if choice["action"] == "draw" and place == "art_corner":
        art_file = save_art(world, choice["art"])
        result += f' It is called "{choice["art"]["title"]}".' if art_file else " But it smudged into a blob."

    moment = {"tick": world.s["tick"], "time": when, "place": place, "mood": choice["mood"], "event": event,
              "thought": choice["thought"], "action": choice["action"], "target": choice["target"],
              "result": result, "heard": inbox, "said": choice["speech"], "art": art_file or ""}
    remember(moment)
    (SAVE / "last_moment.json").write_text(json.dumps(moment, indent=2))

    # diary + console
    entry = [f"### {when} - {place} ({choice['mood']})"]
    if event:
        entry.append(f"*{event}*")
    for m in inbox:
        entry.append(f'> Human: "{m}"')
    entry.append(f"**Thought:** {choice['thought']}")
    entry.append(f"**Did:** {choice['action']} {choice['target']}".rstrip() + f" -> {result}")
    if choice["speech"]:
        entry.append(f'**Said:** "{choice["speech"]}"')
    if art_file:
        entry.append(f"![{choice['art']['title']}](art/{art_file})")
    diary("\n".join(entry) + "\n")
    print("\n".join(entry), "\n", flush=True)

    if world.s["tick"] % REFLECT_EVERY == 0:
        r = brain.reflect(memory_text(world))
        if r and r.get("about_me"):
            world.s["about_me"] = r["about_me"][:7]
            world.s["current_goal"] = r["current_goal"]
            text = "**Reflection:**\n" + "\n".join("- " + b for b in world.s["about_me"]) + \
                   f"\n- New goal: {world.s['current_goal']}\n"
            diary(text)
            print(text, flush=True)
            with open(SAVE / "reflections.jsonl", "a") as f:
                f.write(json.dumps({"tick": world.s["tick"], "time": world.clock(),
                                    "about_me": world.s["about_me"], "goal": world.s["current_goal"]}) + "\n")

    world.save()


# --- the public website ----------------------------------------------------------------

def build_site(world, out: Path):
    """index.html (the page) + data.json (Tater's life) + art/ (the paintings)."""
    out.mkdir(parents=True, exist_ok=True)
    shutil.copy(Path(__file__).parent / "web" / "index.html", out / "index.html")
    if (SAVE / "art").exists():
        shutil.copytree(SAVE / "art", out / "art", dirs_exist_ok=True)
    moments = recall(60)
    for m in moments:
        m["kind"] = "moment"
    path = SAVE / "reflections.jsonl"
    refl = [json.loads(line) | {"kind": "reflect"} for line in path.read_text().splitlines()[-10:]] if path.exists() else []
    log = sorted(moments + refl, key=lambda m: (m.get("tick", 0), m["kind"] == "reflect"), reverse=True)
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    data = {"updated": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "note_url": f"https://github.com/{repo}/issues/new?title=Note+for+Tater" if repo else "",
            "world": world.s, "log": log}
    (out / "data.json").write_text(json.dumps(data))
    (out / ".nojekyll").write_text("")
    print(f"Website built in {out}")


# --- command line -------------------------------------------------------------------

def main():
    ap = argparse.ArgumentParser(description="Tater the skinny pig")
    sub = ap.add_subparsers(dest="cmd", required=True)
    run = sub.add_parser("run", help="let Tater live")
    run.add_argument("--ticks", type=int, default=0, help="how many moments (0 = forever)")
    run.add_argument("--every", type=float, default=60, help="seconds between moments")
    run.add_argument("--offline", action="store_true", help="random brain, no API calls")
    talk = sub.add_parser("talk", help="say something to Tater")
    talk.add_argument("text")
    sub.add_parser("status", help="show how Tater is doing")
    site = sub.add_parser("site", help="build the public website")
    site.add_argument("out", type=Path)
    args = ap.parse_args()

    world = World(SAVE)

    if args.cmd == "talk":
        SAVE.mkdir(parents=True, exist_ok=True)
        with open(SAVE / "inbox.jsonl", "a") as f:
            f.write(json.dumps({"text": args.text}) + "\n")
        print("Tater's ears twitch. They'll hear you next moment.")
        return

    if args.cmd == "site":
        build_site(world, args.out)
        return

    if args.cmd == "status":
        print(world.clock(), "-", world.s["location"], "-", world.s["mood"])
        print(world.describe())
        print("\nAbout me:", *("  - " + b for b in world.s["about_me"]), sep="\n")
        print("Goal:", world.s["current_goal"])
        print(f"Artworks: {len(world.s['artworks'])}  Treasures: {len(world.s['treasures'])}")
        return

    if args.offline:
        from brain import DummyBrain
        brain = DummyBrain()
    else:
        from brain import ClaudeBrain
        brain = ClaudeBrain()

    if world.s["tick"] == 0:
        diary("# Tater's Diary\n")
    print(f"Tater wakes up. {world.clock()}. (Ctrl+C to stop)\n", flush=True)
    done = 0
    try:
        while True:
            tick(world, brain)
            done += 1
            if args.ticks and done >= args.ticks:
                break
            time.sleep(args.every)
    except KeyboardInterrupt:
        world.save()
        print("\nTater curls up. Saved. See you soon!")


if __name__ == "__main__":
    sys.exit(main())
