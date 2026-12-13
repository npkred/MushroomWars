# Tater the skinny pig

A little AI creature that lives in her own world. Tater is a skinny pig (a hairless
guinea pig) in a cozy pen. She gets hungry, thirsty, tired, bored and *cold*, and she has
feelings too (wonder, joy, calm). She explores, collects treasures, paints veggie-juice art,
keeps a diary, slowly forms beliefs about who she is, and is endlessly curious: she keeps a
wonder list and researches it on the web by herself (up to 6 times a Tater-day). She
remembers every visitor who writes to her, and every Monday she writes a letter about her week. This is a standalone program, unrelated to the game in the
parent folder.

## Tater's website (one shared Tater for everyone)

Tater can live on GitHub, for free hosting: every 30 minutes a GitHub Actions job
(`.github/workflows/tater.yml`) runs one moment of Tater's life, saves it to the
`tater-life` branch and publishes the website (`web/index.html` + `data.json` + the
paintings) with GitHub Pages. Everyone who visits sees the same Tater.

Visitors talk to Tater with **Leave Tater a note**, which opens a GitHub issue titled
"Note for Tater". Tater reads up to 3 notes a moment, answers in a comment and closes them.
She remembers each visitor by GitHub name and grows closer with every note (new visitor,
acquaintance, good friend, best friend). If a note makes her curious, she may look it up.

Every Monday her letter goes on the website and into a comment on the issue
"Tater's weekly letters" (created the first time). Subscribing to that issue = letters by email.

Turning it on (once):

1. Merge this into the repository's default branch (scheduled jobs only run from there).
2. Settings > Secrets and variables > Actions > New repository secret:
   `ANTHROPIC_API_KEY` = a key from the Claude Console.
3. Settings > Pages > Build and deployment > Source: **GitHub Actions**.
4. Actions > "Tater lives" > **Run workflow** for the very first moment.

The site is then at `https://<your-username>.github.io/<repository>/`.

- Pause Tater: Actions > "Tater lives" > Disable workflow.
- Change the pace: edit the `cron` line in the workflow (GitHub may run it a few minutes late).
- Change the model: add a repository *variable* `TATER_MODEL` (for example `claude-sonnet-5-5`).
- Start over: delete the `tater-life` branch.

## Running it on your own computer

```bash
pip install -r requirements.txt
```

Credentials for the Claude API (pick one):

```bash
ant auth login
```

```bash
export ANTHROPIC_API_KEY=sk-ant-...
```

(If Claude Code warns that its own `/login` is expiring or has ended, run `/login` first.)

## Play

```bash
python tater.py run
```

```bash
python tater.py talk "Good morning Tater! Want a pepper?"
```

```bash
python tater.py status
```

```bash
python tater.py run --offline --ticks 20 --every 0
```

- `run` lives one moment (30 minutes of Tater-time) every 60 seconds until Ctrl+C.
  `--ticks N` stops after N moments; `--every S` sets the seconds between them.
- `talk` leaves a message; Tater hears it on the next moment and may answer.
- `--offline` uses a random brain: no API calls, no cost. Good for testing.

## What to look at

| File | What it is |
|---|---|
| `save/diary.md` | Every thought, action and word, plus reflections |
| `save/gallery.html` | All of Tater's paintings |
| `save/art/*.svg` | The paintings themselves |
| `save/world.json` | The world, Tater's body and heart, goal, mood, wonder list and beliefs about herself |
| `save/discoveries.jsonl` | Everything Tater looked up, what she learned and her sources |
| `save/friends.json` | The visitors Tater knows |
| `save/letters.jsonl` | Her weekly letters |
| `save/memory.jsonl` | Long-term memory (one line per moment) |

Delete `save/` to start a brand new Tater.

## How it works

```
see the world -> remember -> think -> choose ONE action -> world applies it -> remember
                                     (every 8 moments: reflect, rewrite "about me", pick a new goal)
```

- `world.py`: the rules, in plain code. Places, needs, day and night, morning veggies,
  random events (sunbeams, thunder, dandelions). The brain only *chooses*; the world
  decides what actually happens.
- `brain.py`: Tater's personality and one request to Claude per moment, answered as
  JSON (thought, action, target, speech, mood, art). Art is an SVG Tater writes.
- `tater.py`: the life loop, memory, diary, art saving (cleaned of scripts and links)
  and the gallery.

## Cost

Each moment is one Claude request (plus a reflection every 8). A research moment adds a
request with up to 3 web searches (web search is billed per search on top of tokens), at most
6 a day; the weekly letter is one more request. It uses `claude-opus-5-5`
at low effort; a painting moment costs more because Tater writes the SVG. On the website's
schedule (48 moments a day) expect very roughly one to a few dollars a day: check your
usage in the Claude Console after the first day. Fewer moments or a smaller model
(`TATER_MODEL`) means a smaller bill. GitHub Actions and Pages are free for public repositories.

## Ideas for next steps

- Friends: a second pig with its own brain, and they can meet.
- Seasons, toys, a garden outside.
- A Godot scene that shows Tater moving around, reading the same `data.json`.
- Let Tater look at its own old paintings (send the SVG back) and paint a series.
