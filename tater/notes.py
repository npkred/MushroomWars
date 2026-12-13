#!/usr/bin/env python3
"""Visitors talk to Tater by opening a GitHub issue titled "Note for Tater".

  python notes.py fetch   # before a moment: open notes -> save/inbox.jsonl
  python notes.py reply   # after the moment: Tater answers on each note and closes it

Runs inside GitHub Actions, using the `gh` CLI with the workflow's token.
Notes are written by anyone on the internet: they only ever reach Tater as
something "the human said", trimmed and limited to a few per moment.
"""

import json
import os
import subprocess
import sys
from pathlib import Path

SAVE = Path(__file__).parent / "save"
PENDING = Path(os.environ.get("RUNNER_TEMP", "/tmp")) / "tater_notes.json"
MAX_NOTES = 3
MAX_CHARS = 200


def gh(*args):
    return subprocess.run(["gh", *args], check=True, capture_output=True, text=True).stdout


def fetch():
    issues = json.loads(gh("issue", "list", "--state", "open", "--search", '"Note for Tater" in:title',
                           "--limit", str(MAX_NOTES), "--json", "number,title,body,author"))
    notes = []
    for i in issues:
        text = (i.get("body") or "").strip() or i["title"].replace("Note for Tater", "").strip(" :-")
        text = " ".join(text.split())[:MAX_CHARS]
        if text:
            notes.append({"number": i["number"], "text": f'{i["author"]["login"]} says: {text}'})
    SAVE.mkdir(parents=True, exist_ok=True)
    with open(SAVE / "inbox.jsonl", "a") as f:
        for n in notes:
            f.write(json.dumps({"text": n["text"]}) + "\n")
    PENDING.write_text(json.dumps([n["number"] for n in notes]))
    print(f"{len(notes)} note(s) for Tater")


def reply():
    if not PENDING.exists():
        return
    numbers = json.loads(PENDING.read_text())
    moment = json.loads((SAVE / "last_moment.json").read_text())
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    owner, _, name = repo.partition("/")
    lines = ["Tater's ears twitch. Tater heard your note!", "",
             f"**Tater thought:** {moment['thought']}"]
    if moment.get("said"):
        lines.append(f"**Tater said:** \"{moment['said']}\"")
    lines.append(f"**Then:** {moment['result']}")
    if owner:
        lines += ["", f"Visit Tater: https://{owner.lower()}.github.io/{name}/"]
    body = "\n".join(lines)
    for n in numbers:
        gh("issue", "comment", str(n), "--body", body)
        gh("issue", "close", str(n))
    print(f"Answered {len(numbers)} note(s)")


if __name__ == "__main__":
    {"fetch": fetch, "reply": reply}[sys.argv[1]]()
