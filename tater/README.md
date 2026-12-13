# Tater the skinny pig

A little AI creature that lives in its own world. Tater is a skinny pig (a hairless
guinea pig) in a cozy pen. Tater gets hungry, thirsty, tired, bored and *cold*, and
explores, collects treasures, paints veggie-juice art, keeps a diary and slowly forms
beliefs about who Tater is. This is a standalone program, unrelated to the game in the
parent folder.

## Setup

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
| `save/world.json` | The world, Tater's body, goal, mood and beliefs about themself |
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

Each moment is one Claude request (plus a reflection every 8). It uses `claude-opus-5-5`
at low effort; a painting moment costs more because Tater writes the SVG. Fewer
moments means a smaller bill: `--every 300` is one moment every 5 minutes. To try another
model, set `TATER_MODEL`.

## Ideas for next steps

- Friends: a second pig with its own brain, and they can meet.
- Seasons, toys, a garden outside.
- A small web page or Godot scene that shows Tater moving around.
- Let Tater look at its own old paintings (send the SVG back) and paint a series.
