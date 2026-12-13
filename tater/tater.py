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
  world.json    the world, Tater's body and heart, goals, wonder list and beliefs about herself
  friends.json  the visitors Tater knows
  discoveries.jsonl  everything Tater looked up on the web
  letters.jsonl Tater's weekly letters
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
    found = read_jsonl("discoveries.jsonl", 4)
    if found:
        lines += ["", "=== Things you found out recently ==="]
        lines += [f"- {d['question']}: {d['learned'][:240]}" for d in found]
    lines += ["", "=== Your wonder list (questions you'd love to find out about) ===",
              *("- " + q for q in s["wonder_list"][:6]),
              f"(You can research {world.research_left()} more time(s) today.)"]
    return "\n".join(lines)


def read_jsonl(name, n):
    path = SAVE / name
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text().splitlines()[-n:] if line.strip()]


def append_jsonl(name, entry):
    SAVE.mkdir(parents=True, exist_ok=True)
    with open(SAVE / name, "a") as f:
        f.write(json.dumps(entry) + "\n")


# --- friends ---------------------------------------------------------------------

def load_friends():
    path = SAVE / "friends.json"
    return json.loads(path.read_text()) if path.exists() else {}


def friendship(notes):
    return ("a new visitor" if notes <= 1 else "an acquaintance" if notes <= 3
            else "a good friend" if notes <= 7 else "one of your best friends")


def meet(friends, login, text, when):
    f = friends.setdefault(login, {"notes": 0, "first": when, "said": []})
    f["notes"] += 1
    f["last"] = when
    f["said"] = (f["said"] + [text])[-3:]
    return f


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
    """Notes waiting for Tater: [{"text": ..., "from": login or ""}]."""
    path = SAVE / "inbox.jsonl"
    if not path.exists():
        return []
    msgs = [json.loads(line) for line in path.read_text().splitlines() if line.strip()]
    path.unlink()
    return [{"text": m["text"], "from": m.get("from", "")} for m in msgs]


def tick(world, brain):
    event = world.maybe_random_event()
    notes = pop_inbox()
    when, place = world.clock(), world.s["location"]

    # who wrote? Tater remembers visitors and grows closer to them note by note
    friends = load_friends()
    heard, note_lines = [], []
    for m in notes:
        who = m["from"]
        if who:
            f = friends.get(who, {"notes": 0, "said": []})
            earlier = f'; earlier they wrote: {" / ".join(f["said"])}' if f["said"] else ""
            note_lines.append(f'- {who} ({friendship(f["notes"] + 1)}, note #{f["notes"] + 1}{earlier}): "{m["text"]}"')
            meet(friends, who, m["text"], when)
            heard.append(f"{who}: {m['text']}")
        else:
            note_lines.append(f'- the human: "{m["text"]}"')
            heard.append(m["text"])
    if notes:
        world.feel({"joy": 6 * len(notes)})
        (SAVE / "friends.json").write_text(json.dumps(friends, indent=2))

    choice = brain.decide(world.describe(), memory_text(world), note_lines)
    if choice["action"] == "research" and world.research_left() == 0:
        choice["action"] = "explore"  # out of research for today: poke around instead
    result = world.apply(choice["action"], choice["target"])
    world.s["mood"] = choice["mood"] or world.s["mood"]

    # research: Tater looks something up on the web, on her own or because of a note
    found = None
    if choice["action"] == "research":
        question = (choice["target"] or (world.s["wonder_list"] or ["What is the world like?"])[0])[:200]
        found = brain.research(question, memory_text(world))
        world.s["research_done"] += 1
        if found:
            asked_by = next((m["from"] for m in notes if m["from"] and any(
                w in question.lower() for w in m["text"].lower().split() if len(w) > 4)), "")
            found |= {"tick": world.s["tick"], "time": when, "question": question, "because": asked_by}
            append_jsonl("discoveries.jsonl", found)
            world.s["wonder_list"] = [q for q in world.s["wonder_list"] if q.strip().lower() != question.strip().lower()]
            if found["new_wonder"]:
                world.s["wonder_list"].append(found["new_wonder"])
            world.feel({"wonder": 15, "joy": 5})
            result += f' Tater looks up "{question}".'
        else:
            result += " The tablet is being difficult today. Hmph."
    if choice.get("new_wonder"):
        world.s["wonder_list"].append(choice["new_wonder"][:200])
    world.s["wonder_list"] = list(dict.fromkeys(world.s["wonder_list"]))[-8:]

    art_file = None
    if choice["action"] == "draw" and place == "art_corner":
        art_file = save_art(world, choice["art"])
        result += f' It is called "{choice["art"]["title"]}".' if art_file else " But it smudged into a blob."

    moment = {"tick": world.s["tick"], "time": when, "place": place, "mood": choice["mood"], "event": event,
              "thought": choice["thought"], "action": choice["action"], "target": choice["target"],
              "result": result, "heard": heard, "said": choice["speech"], "art": art_file or "",
              "learned": found["learned"] if found else "", "sources": found["sources"] if found else [],
              "because": found["because"] if found else "",
              "replied_to": [m["from"] for m in notes if m["from"]]}
    remember(moment)
    (SAVE / "last_moment.json").write_text(json.dumps(moment, indent=2))

    # diary + console
    entry = [f"### {when} - {place} ({choice['mood']})"]
    if event:
        entry.append(f"*{event}*")
    for m in heard:
        entry.append(f'> Note: "{m}"')
    entry.append(f"**Thought:** {choice['thought']}")
    entry.append(f"**Did:** {choice['action']} {choice['target']}".rstrip() + f" -> {result}")
    if choice["speech"]:
        entry.append(f'**Said:** "{choice["speech"]}"')
    if art_file:
        entry.append(f"![{choice['art']['title']}](art/{art_file})")
    if found:
        entry.append(f"**Learned:** {found['learned']}")
    diary("\n".join(entry) + "\n")
    print("\n".join(entry), "\n", flush=True)

    if world.s["tick"] % REFLECT_EVERY == 0:
        r = brain.reflect(memory_text(world))
        if r and r.get("about_me"):
            world.s["about_me"] = r["about_me"][:7]
            world.s["current_goal"] = r["current_goal"]
            if r.get("wonder_list"):
                world.s["wonder_list"] = [q[:200] for q in r["wonder_list"][:6]]
            text = "**Reflection:**\n" + "\n".join("- " + b for b in world.s["about_me"]) + \
                   f"\n- New goal: {world.s['current_goal']}\n"
            diary(text)
            print(text, flush=True)
            with open(SAVE / "reflections.jsonl", "a") as f:
                f.write(json.dumps({"tick": world.s["tick"], "time": world.clock(),
                                    "about_me": world.s["about_me"], "goal": world.s["current_goal"]}) + "\n")

    maybe_write_letter(world, brain)
    world.save()


# --- the weekly letter -----------------------------------------------------------------

def maybe_write_letter(world, brain):
    """Every Monday (UTC), Tater writes one letter to everyone who visits."""
    now = datetime.now(timezone.utc)
    year, week, _ = now.isocalendar()
    week_id = f"{year}-W{week:02d}"
    if not (now.weekday() == 0 or os.environ.get("TATER_FORCE_LETTER")) or world.s["last_letter_week"] == week_id:
        return
    moments = recall(48 * 7)[-60:]
    found = read_jsonl("discoveries.jsonl", 10)
    friends = load_friends()
    art = [a["title"] for a in world.s["artworks"][-6:]]
    context = memory_text(world) + "\n\n=== Your week, moment by moment (most recent last) ===\n" + \
        "\n".join(f"[{m['time']}] {m['thought']} ({m['result']})" for m in moments[::3]) + \
        "\n\n=== Things you found out ===\n" + "\n".join(f"- {d['question']}" for d in found) + \
        "\n\n=== Friends who wrote to you ===\n" + \
        "\n".join(f"- {k} ({friendship(v['notes'])})" for k, v in friends.items()) + \
        "\n\n=== Paintings you made ===\n" + "\n".join(f"- {t}" for t in art)
    text = brain.letter(context)
    if not text:
        return
    letter = {"week": week_id, "date": now.date().isoformat(), "time": world.clock(), "text": text[:4000]}
    append_jsonl("letters.jsonl", letter)
    (SAVE / "outbox_letter.json").write_text(json.dumps(letter))
    world.s["last_letter_week"] = week_id
    diary(f"**Weekly letter ({week_id}):**\n\n{text}\n")
    print(f"Tater wrote her weekly letter:\n{text}\n", flush=True)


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
    friends = sorted(({"name": k, "notes": v["notes"], "level": friendship(v["notes"]), "first": v["first"],
                       "last": v.get("last", "")} for k, v in load_friends().items()),
                     key=lambda f: -f["notes"])
    letter_issue = SAVE / "letter_issue.json"
    data = {"updated": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "note_url": f"https://github.com/{repo}/issues/new?title=Note+for+Tater" if repo else "",
            "letters_url": json.loads(letter_issue.read_text())["url"] if letter_issue.exists() else "",
            "world": world.s, "log": log, "friends": friends[:40],
            "discoveries": list(reversed(read_jsonl("discoveries.jsonl", 30))),
            "letters": list(reversed(read_jsonl("letters.jsonl", 8)))}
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
        print("Tater's ears twitch. She'll hear you next moment.")
        return

    if args.cmd == "site":
        build_site(world, args.out)
        return

    if args.cmd == "status":
        print(world.clock(), "-", world.s["location"], "-", world.s["mood"])
        print(world.describe())
        print("\nAbout me:", *("  - " + b for b in world.s["about_me"]), sep="\n")
        print("Goal:", world.s["current_goal"])
        print("Wondering about:", *("  - " + q for q in world.s["wonder_list"]), sep="\n")
        print(f"Artworks: {len(world.s['artworks'])}  Treasures: {len(world.s['treasures'])}  "
              f"Friends: {len(load_friends())}  Things learned: {len(read_jsonl('discoveries.jsonl', 10**6))}")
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
