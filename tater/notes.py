#!/usr/bin/env python3
"""Visitors talk to Tater by opening a GitHub issue titled "Note for Tater".

  python notes.py fetch   # before a moment: open notes -> save/inbox.jsonl
  python notes.py reply   # after the moment: Tater answers on each note and closes it
  python notes.py letter  # post Tater's new weekly letter (if any) on the letters issue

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
            notes.append({"number": i["number"], "from": i["author"]["login"], "text": text})
    SAVE.mkdir(parents=True, exist_ok=True)
    with open(SAVE / "inbox.jsonl", "a") as f:
        for n in notes:
            f.write(json.dumps({"text": n["text"], "from": n["from"]}) + "\n")
    PENDING.write_text(json.dumps([{"number": n["number"], "from": n["from"]} for n in notes]))
    print(f"{len(notes)} note(s) for Tater")


def reply():
    if not PENDING.exists():
        return
    pending = json.loads(PENDING.read_text())
    moment = json.loads((SAVE / "last_moment.json").read_text())
    friends_path = SAVE / "friends.json"
    friends = json.loads(friends_path.read_text()) if friends_path.exists() else {}
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    owner, _, name = repo.partition("/")
    lines = ["Tater's ears twitch. Tater heard your note!", "",
             f"**Tater thought:** {moment['thought']}"]
    if moment.get("said"):
        lines.append(f"**Tater said:** \"{moment['said']}\"")
    lines.append(f"**Then:** {moment['result']}")
    if moment.get("learned"):
        lines += ["", f"**Tater found out:** {moment['learned']}"]
    if owner:
        lines += ["", f"Visit Tater: https://{owner.lower()}.github.io/{name}/"]
    for p in pending:
        count = friends.get(p["from"], {}).get("notes", 1)
        bond = ("Tater has met you for the first time." if count <= 1 else
                f"This is your note #{count}. Tater remembers you" +
                (", her good friend." if count >= 4 else "."))
        gh("issue", "comment", str(p["number"]), "--body", "\n".join(lines + ["", f"_{bond}_"]))
        gh("issue", "close", str(p["number"]))
    print(f"Answered {len(pending)} note(s)")


LETTERS_TITLE = "Tater's weekly letters"


def letter():
    outbox = SAVE / "outbox_letter.json"
    if not outbox.exists():
        return
    l = json.loads(outbox.read_text())
    found = json.loads(gh("issue", "list", "--state", "open", "--search", f'"{LETTERS_TITLE}" in:title',
                          "--limit", "5", "--json", "number,title,url"))
    issue = next((i for i in found if i["title"] == LETTERS_TITLE), None)
    if issue:
        number, url = str(issue["number"]), issue["url"]
    else:
        url = gh("issue", "create", "--title", LETTERS_TITLE, "--body",
                 "Every Monday Tater the skinny pig writes a letter about her week, and posts it here.\n\n"
                 "**Want her letters by email?** Press *Subscribe* on this issue.\n\n"
                 "To write to Tater, open a new issue titled \"Note for Tater\".").strip()
        number = url.rstrip("/").rsplit("/", 1)[-1]
    gh("issue", "comment", number, "--body", f"**Week {l['week']}**\n\n{l['text']}")
    (SAVE / "letter_issue.json").write_text(json.dumps({"url": url}))
    outbox.unlink()
    print(f"Posted the letter for {l['week']}")


if __name__ == "__main__":
    {"fetch": fetch, "reply": reply, "letter": letter}[sys.argv[1]]()
