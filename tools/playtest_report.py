#!/usr/bin/env python3
"""Merge playtest logs into one markdown report (v0.9 SHIP).

The game's Playtest autoload writes one JSON log per session (run_*.json) and one file
per F8 note (feedback_*.json) into <user data>/playtest/ (debug builds and the
"* Playtest" export presets). Collect the folders your testers send you, then:

    python3 tools/playtest_report.py                       # this computer's logs
    python3 tools/playtest_report.py logs/anna logs/ben   # folders and/or files
    python3 tools/playtest_report.py logs/ -o report.md   # write to a file
    python3 tools/playtest_report.py logs/ --json summary.json   # numbers for scripts

Folders are searched recursively, so a folder of unzipped tester folders works.
What it reports: sessions and testers, how far runs got and where people stopped,
coins/wood per day and night, fights per night (damage, knock-outs and their causes,
Town Hall HP), raid waves, purchases (what, when, cost), menu time, and every F8 note
with its fun score. Only the Python standard library.
"""
from __future__ import annotations

import argparse
import glob
import json
import os
import statistics
import sys
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def user_dir_name() -> str:
    """project.godot custom_user_dir_name (the game's user folder), never hard-coded."""
    try:
        with open(os.path.join(ROOT, "project.godot"), encoding="utf-8") as f:
            for line in f:
                if line.startswith("config/custom_user_dir_name="):
                    return line.split("=", 1)[1].strip().strip('"')
    except OSError:
        pass
    return ""


def default_log_dir() -> str:
    name = user_dir_name()
    if sys.platform.startswith("win"):
        base = os.environ.get("APPDATA", os.path.expanduser("~"))
    elif sys.platform == "darwin":
        base = os.path.expanduser("~/Library/Application Support")
    else:
        base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    return os.path.join(base, name, "playtest")


def load(paths: list[str]) -> tuple[list[dict], list[dict]]:
    files: list[str] = []
    for p in paths:
        if os.path.isdir(p):
            files += glob.glob(os.path.join(p, "**", "*.json"), recursive=True)
        elif os.path.isfile(p):
            files.append(p)
    runs, notes, seen = [], [], set()
    for path in sorted(set(files)):
        base = os.path.basename(path)
        try:
            with open(path, encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, ValueError) as e:
            print(f"skipping {path}: {e}", file=sys.stderr)
            continue
        if base.startswith("run_") and isinstance(data, dict) and "phases" in data:
            if data.get("session_id") in seen:
                continue
            seen.add(data.get("session_id"))
            data["_file"] = path
            runs.append(data)
        elif base.startswith("feedback_") and isinstance(data, dict):
            data["_file"] = path
            notes.append(data)
    return runs, notes


# --- small helpers --------------------------------------------------------------------

def avg(values) -> float:
    values = [v for v in values if v is not None]
    return sum(values) / len(values) if values else 0.0


def med(values) -> float:
    values = [v for v in values if v is not None]
    return statistics.median(values) if values else 0.0


def fmt(v: float, digits: int = 0) -> str:
    return f"{v:,.{digits}f}" if digits else f"{round(v):,}"


def mins(sec: float) -> str:
    return f"{int(sec // 60)}:{int(sec % 60):02d}"


def phase_key(p: dict) -> tuple[int, int]:
    return (int(p.get("n", 0)), 0 if p.get("kind") == "day" else 1)


def phase_name(key: tuple[int, int]) -> str:
    return f"{'Day' if key[1] == 0 else 'Night'} {key[0]}"


def table(headers: list[str], rows: list[list], align: str = "") -> str:
    if not rows:
        return "_(no data)_\n"
    align = align or "l" + "r" * (len(headers) - 1)
    out = ["| " + " | ".join(headers) + " |",
           "|" + "|".join(":--" if a == "l" else "--:" for a in align) + "|"]
    for r in rows:
        out.append("| " + " | ".join(str(c) for c in r) + " |")
    return "\n".join(out) + "\n"


def reached(run: dict) -> int:
    """Nights this session got through (dawns seen), from its phases."""
    nights = [int(p.get("n", 0)) for p in run.get("phases", []) if p.get("kind") == "night"]
    end = run.get("end", {})
    last_night = max(nights) if nights else 0
    if end.get("phase") == "night" and int(end.get("day", 0)) == last_night:
        return max(0, last_night - 1)
    return last_night


# --- report ---------------------------------------------------------------------------

def build_report(runs: list[dict], notes: list[dict], sources: list[str]) -> tuple[str, dict]:
    md: list[str] = []
    summary: dict = {}
    testers = {r.get("tester", "?") for r in runs}
    play = [float(r.get("play_sec", 0)) for r in runs]
    md.append("# Playtest report\n")
    md.append(f"Sources: {', '.join('`%s`' % s for s in sources)}  \n")
    md.append(f"{len(runs)} sessions from {len(testers)} tester(s), {len(notes)} F8 notes, "
              f"{mins(sum(play))} played in total.\n")
    if not runs and not notes:
        md.append("\nNo logs found. Play a debug build or a `* Playtest` export (F8 = note), then point "
                  "this tool at the `playtest` folders.\n")
        return "\n".join(md), {"sessions": 0}

    # Overview
    versions = Counter(r.get("version", "?") for r in runs)
    builds = Counter(("demo" if r.get("build", {}).get("demo") else "full")
                     + (" debug" if r.get("build", {}).get("debug") else "") for r in runs)
    modes = Counter(r.get("mode", "?") for r in runs)
    diffs = Counter(r.get("difficulty_name", "?") for r in runs)
    grudges = Counter(int(r.get("grudge", 0)) for r in runs)
    started = Counter(r.get("started_as", "?") for r in runs)
    ends = Counter(r.get("end", {}).get("reason", "crashed / still open") if r.get("ended")
                   else "crashed / still open" for r in runs)
    nights = [reached(r) for r in runs]
    fun = [int(n.get("fun", 0)) for n in notes if int(n.get("fun", 0)) > 0]
    md.append("\n## Overview\n")
    md.append(table(["", "value"], [
        ["Versions", ", ".join(f"{k} ({v})" for k, v in versions.most_common())],
        ["Builds", ", ".join(f"{k} ({v})" for k, v in builds.most_common())],
        ["Modes", ", ".join(f"{k} ({v})" for k, v in modes.most_common())],
        ["Difficulty", ", ".join(f"{k} ({v})" for k, v in diffs.most_common())],
        ["Grudge level", ", ".join(f"{k} ({v})" for k, v in sorted(grudges.items()))],
        ["Started as", ", ".join(f"{k} ({v})" for k, v in started.most_common())],
        ["Session length", f"avg {mins(avg(play))}, median {mins(med(play))}, longest {mins(max(play))}"],
        ["Nights survived per session", f"avg {fmt(avg(nights), 1)}, median {fmt(med(nights), 1)}, best {max(nights)}"],
        ["Game overs", str(sum(1 for r in runs if r.get("game_over")))],
        ["Demo finished", str(sum(1 for r in runs if r.get("demo_ended")))],
        ["Fun (F8, 1-5)", f"avg {fmt(avg(fun), 2)} from {len(fun)} scores" if fun else "no scores yet"],
    ], "ll"))
    summary.update({"sessions": len(runs), "testers": len(testers), "play_sec": sum(play),
                    "avg_nights": avg(nights), "fun_avg": avg(fun), "fun_count": len(fun)})

    # Where they stopped
    md.append("\n## Where sessions ended\n")
    md.append(table(["How", "sessions"], [[k, v] for k, v in ends.most_common()], "lr"))
    stop = Counter()
    for r in runs:
        end = r.get("end", {})
        if r.get("ended") and end:
            stop[(int(end.get("day", 0)), 0 if end.get("phase") == "day" else 1)] += 1
        elif r.get("phases"):
            stop[max(phase_key(p) for p in r["phases"])] += 1
    md.append("\n" + table(["Stopped during", "sessions", "of which game over"], [
        [phase_name(k), v, sum(1 for r in runs if r.get("game_over") and
                               int(r["game_over"].get("day", -1)) == k[0])] for k, v in sorted(stop.items())]))
    quit_spots = Counter(r.get("end", {}).get("interior") or "outside" for r in runs if r.get("ended"))
    md.append("\nWhere the player stood: " + ", ".join(f"{k} ({v})" for k, v in quit_spots.most_common()) + "\n")

    # Economy per phase
    by_phase: dict[tuple[int, int], list[dict]] = defaultdict(list)
    for r in runs:
        for p in r.get("phases", []):
            if not p.get("resumed") or float(p.get("sec", 0)) > 5:
                by_phase[phase_key(p)].append(p)
    md.append("\n## Economy per day and night (averages over the sessions that played it)\n")
    rows = []
    for k in sorted(by_phase):
        ps = by_phase[k]
        rows.append([phase_name(k), len(ps), fmt(avg(float(p.get("sec", 0)) for p in ps)),
                     fmt(avg(p.get("coins_at_start", 0) for p in ps)),
                     fmt(avg(p.get("coins_earned", 0) for p in ps)), fmt(avg(p.get("coins_spent", 0) for p in ps)),
                     fmt(avg(p.get("wood_earned", 0) for p in ps)), fmt(avg(p.get("wood_spent", 0) for p in ps)),
                     fmt(avg(p.get("purchases", 0) for p in ps), 1), fmt(avg(p.get("village_level", 1) for p in ps), 1),
                     fmt(avg(float(p.get("menu_sec", 0)) for p in ps), 1)])
    md.append(table(["Phase", "n", "sec", "coins at start", "coins +", "coins -", "wood +", "wood -",
                     "buys", "Town Hall lv", "menu sec"], rows))
    progress_rows = []
    for k in sorted(by_phase):
        totals: Counter = Counter()
        for p in by_phase[k]:
            totals.update({kk: int(v) for kk, v in p.get("progress", {}).items()})
        if totals:
            n = len(by_phase[k])
            progress_rows.append([phase_name(k), ", ".join(f"{kk} {v / n:.1f}" for kk, v in totals.most_common(8))])
    if progress_rows:
        md.append("\nWhat players did (avg per session, `progress_made` kinds):\n\n")
        md.append(table(["Phase", "actions"], progress_rows, "ll"))

    # Fights per night
    md.append("\n## Nights: fights and the Town Hall\n")
    rows = []
    for k in sorted(by_phase):
        if k[1] != 1:
            continue
        ps = by_phase[k]
        kos: Counter = Counter()
        for p in ps:
            kos.update({kk: int(v) for kk, v in p.get("kos", {}).items()})
        th_min = [int(p.get("town_hall_min", -1)) / max(1, int(p.get("town_hall_max", 1)))
                  for p in ps if int(p.get("town_hall_min", -1)) >= 0]
        dawn = [p["town_hall_hp_at_dawn"][0] / max(1, p["town_hall_hp_at_dawn"][1])
                for p in ps if isinstance(p.get("town_hall_hp_at_dawn"), list) and p["town_hall_hp_at_dawn"][0] >= 0]
        stars = [int(p["stars"]) for p in ps if "stars" in p]
        rows.append([phase_name(k), len(ps), sum(1 for p in ps if p.get("blood_moon")),
                     fmt(avg(p.get("damage_taken", 0) for p in ps)), fmt(avg(p.get("player_kos", 0) for p in ps), 2),
                     fmt(sum(kos.values()) / len(ps), 1),
                     ", ".join(f"{kk} {v / len(ps):.1f}" for kk, v in kos.most_common(4)),
                     fmt(avg(p.get("town_hall_damage", 0) for p in ps)),
                     f"{avg(th_min):.0%}" if th_min else "-", f"{avg(dawn):.0%}" if dawn else "-",
                     f"{sum(p.get('waves_cleared', 0) for p in ps)}/{sum(p.get('waves_started', 0) for p in ps)}",
                     fmt(avg(p.get("buildings_wrecked", 0) for p in ps), 1),
                     fmt(avg(stars), 1) if stars else "-"])
    md.append(table(["Night", "n", "blood moon", "dmg taken", "you KO'd", "enemy KOs", "top KOs",
                     "Town Hall dmg", "TH lowest", "TH at dawn", "waves cleared", "wrecked", "stars"], rows))

    deaths = Counter()
    deaths_by_night: dict[str, Counter] = defaultdict(Counter)
    for r in runs:
        for d in r.get("deaths", []):
            deaths[d.get("cause", "unknown")] += 1
            deaths_by_night[d.get("phase", "?")][d.get("cause", "unknown")] += 1
    md.append("\n### What knocked players out\n")
    md.append(table(["Cause", "times"], [[k, v] for k, v in deaths.most_common()], "lr"))
    if deaths_by_night:
        md.append("\n" + table(["When", "causes"], [[k, ", ".join(f"{c} {n}" for c, n in v.most_common())]
                                                  for k, v in sorted(deaths_by_night.items())], "ll"))
    game_overs = Counter(r["game_over"].get("reason", "?") for r in runs if r.get("game_over"))
    if game_overs:
        md.append("\nGame overs: " + "; ".join(f"{k} ({v})" for k, v in game_overs.most_common()) + "\n")

    # Waves
    md.append("\n## Raid waves\n")
    wave_rows: dict[tuple[int, int], list[dict]] = defaultdict(list)
    for r in runs:
        for w in r.get("waves", []):
            wave_rows[(int(w.get("night", 0)), int(w.get("wave", 0)))].append(w)
    md.append(table(["Night", "wave", "seen", "raiders", "cleared", "avg clear sec"], [
        [k[0], f"{k[1]}/{ws[0].get('total', '?')}", len(ws), fmt(avg(w.get("enemies", 0) for w in ws), 1),
         f"{sum(1 for w in ws if w.get('cleared')) / len(ws):.0%}",
         fmt(avg(float(w["clear_sec"]) for w in ws if w.get("cleared")), 1) if any(w.get("cleared") for w in ws) else "-"]
        for k, ws in sorted(wave_rows.items())]))

    # Purchases
    md.append("\n## Purchases\n")
    first: dict[str, list] = defaultdict(list)
    costs: dict[str, list] = defaultdict(list)
    for r in runs:
        seen_items = set()
        for b in r.get("purchases", []):
            item = f"{b.get('kind')}: {b.get('id', '').split('@')[0]}" + (f" lv{b['level']}" if int(b.get("level", 1)) > 1 else "")
            costs[item].append((int(b.get("coins", 0)), int(b.get("wood", 0))))
            if item not in seen_items:
                seen_items.add(item)
                ph = b.get("phase", "-").split(" ")
                first[item].append((int(ph[1]), 0 if ph[0] == "day" else 1) if len(ph) == 2 and ph[1].isdigit() else None)
    rows = []
    for item in sorted(first, key=lambda i: (-len(first[i]), i)):
        keys = sorted(k for k in first[item] if k)
        mid = keys[len(keys) // 2] if keys else None
        rows.append([item, len(first[item]), f"{len(first[item]) / max(1, len(runs)):.0%}",
                     phase_name(mid) if mid else "-", fmt(avg(c for c, _ in costs[item])), fmt(avg(w for _, w in costs[item]))])
    md.append(table(["What", "sessions", "share", "median first buy", "avg coins", "avg wood"], rows))

    # Menus
    menu_count: Counter = Counter()
    menu_sec: Counter = Counter()
    for r in runs:
        menu_count.update(r.get("menus", {}))
        menu_sec.update({k: float(v) for k, v in r.get("menu_sec_by_kind", {}).items()})
    total_menu = sum(menu_sec.values())
    md.append("\n## Menus\n")
    md.append(f"{mins(total_menu)} of {mins(sum(play))} play time was spent in menus "
              f"({total_menu / max(1.0, sum(play)):.0%}; menus pause the game, so this is on top of play time).\n\n")
    md.append(table(["Menu", "opened", "total time", "avg per open (sec)"], [
        [k, v, mins(menu_sec.get(k, 0.0)), fmt(menu_sec.get(k, 0.0) / max(1, v), 1)] for k, v in menu_count.most_common()]))

    # Feedback
    md.append("\n## F8 notes\n")
    if fun:
        dist = Counter(fun)
        md.append("Fun scores: " + "  ".join(f"{i}: {dist.get(i, 0)}" for i in range(1, 6)) + f"  (avg {avg(fun):.2f})\n\n")
    rows = []
    for n in sorted(notes, key=lambda n: n.get("saved_at", "")):
        ctx = n.get("context", {})
        where = f"{ctx.get('phase', ctx.get('screen', '?'))} {ctx.get('day', '')}".strip()
        text = str(n.get("text", "")).replace("\n", " ").replace("|", "/")
        rows.append([n.get("saved_at", "")[:16].replace("T", " "), n.get("version", "?") + (" demo" if n.get("demo") else ""),
                     where, n.get("fun", 0) or "-", text or "_(no text)_"])
    md.append(table(["When", "version", "where", "fun", "note"], rows, "lllrl"))

    # Sessions
    md.append("\n## Sessions\n")
    rows = []
    for r in sorted(runs, key=lambda r: r.get("started_at", "")):
        b = r.get("build", {})
        flags = "+".join(f for f in ["demo" if b.get("demo") else "", "debug" if b.get("debug") else "",
                                      "playtest" if b.get("playtest") else ""] if f) or "release"
        rows.append([r.get("started_at", "")[:16].replace("T", " "), r.get("tester", "?"), r.get("version", "?"), flags,
                     r.get("mode", "?"), r.get("difficulty_name", "?"), r.get("grudge", 0), r.get("started_as", "?"),
                     f"day {r.get('start_day', '?')} -> {r.get('end', {}).get('day', '?')}", reached(r),
                     mins(float(r.get("play_sec", 0))),
                     r.get("end", {}).get("reason", "open/crash") if r.get("ended") else "open/crash"])
    md.append(table(["Started", "tester", "version", "build", "mode", "difficulty", "grudge", "as", "days",
                     "nights", "played", "ended"], rows, "lllllllllrrl"))
    return "\n".join(md), summary


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("paths", nargs="*", help="log folders or files (default: this computer's playtest folder)")
    ap.add_argument("-o", "--out", help="write the markdown here instead of printing it")
    ap.add_argument("--json", help="also write a small JSON summary here")
    args = ap.parse_args()
    paths = args.paths or [default_log_dir()]
    runs, notes = load(paths)
    text, summary = build_report(runs, notes, paths)
    if args.out:
        with open(args.out, "w", encoding="utf-8") as f:
            f.write(text)
        print(f"wrote {args.out} ({len(runs)} sessions, {len(notes)} notes)")
    else:
        print(text)
    if args.json:
        with open(args.json, "w", encoding="utf-8") as f:
            json.dump(summary, f, indent=2)
    return 0


if __name__ == "__main__":
    sys.exit(main())
