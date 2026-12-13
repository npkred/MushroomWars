# v0.9 ID: identity art (faces, buddy, logo, icon, splash, store art)

Goal: an original look we own. The rage-comic "troll" grins (a dated meme, and too close
to the copyrighted Trollface) are gone from every character, badge and icon. In their
place is our own cartoon face style. The name moved to "Shroom Feud" (v0.9 core), so the
logo, app icon, boot splash and all Steam/itch store images are new as well. Everything is
still made by the deterministic Python tools; no PNG was edited by hand.

Tests: `tests/sections/05_id.gd`. Shots: `tests/shots/v09_id.gd` (title, day village, a
day close-up, every sheet's faces at game scale, a night fight, a night close-up, and the
faces in the other art).

## The face style

Faces are painted as a 2D decal (512 px, 4x supersampled) and wrapped onto the head in
`tools/render_characters.py`. The old grin functions were replaced by a small **parts
library** (search for `# --- Face parts`):

- `eye(...)`: a white eye with an ink rim, a big dark pupil (optional iris colour or glow)
  and a shine. Upper and lower lids are cut as slanted lines, which is what makes an eye
  smug, sleepy or angry. Helpers: `_angry_eyes`, `_shut_eyes`, `_happy_eye`, `_x_eye`,
  `_spiral_eye`, `_squeeze_eye`, `_closed_eye`.
- `brow` / `bushy_brow`: thick tapered strokes. **The brows carry the emotion.** Helpers:
  `_angry_brows`, `_worried_brows`.
- Mouths, all small: `smirk` (optional gold tooth and dimple), `gritted` (teeth and gap),
  `o_mouth` (pain), `yell`, `laugh` (optional gold tooth), `wavy_mouth` (KO), `frown`,
  `smile_line`.
- Extras: `cheeks` (blush), `freckles`, `mustache`, `nose_bulb`, `_sweat`, `_vein`.

Features are sized for **game scale**: sheet pixels are 1:1 on a 1080p screen (2x art at
0.5 scale under the 2x camera). That is why eyes are ~0.27 x 0.34 of the face and mouths
sit low (v about -0.42). Smaller features turn into mush in game. Check new faces with the
shot script; a big preview can mislead.

Personalities:

| Character | smug / idle | rage (wind-up, strike) | notes |
|---|---|---|---|
| Hero (player) | cheeky smirk, one brow up | angry eyes, gritted teeth | blush cheeks |
| Buddy (co-op P2) | wide-eyed happy laugh | determined, gritted | yellow-orange cap, freckles |
| Neighbor | heavy-lidded smug eyes, one cocked brow, smirk under the **bushy mustache**, bulb nose | yelling under a bristling mustache | the villain |
| MEGA BLUE | the neighbor, glowing red irises, vein | furious | boss sheet |
| Helpers / villagers | goofy (buck teeth), cheery, sleepy, toothy grin, elder (white bushy brows and goatee), derp (tongue) | generic angry | `face=` in `CHARACTERS` |
| Shopkeeper | gold monocle with a chain, raised brow, gold-tooth smirk | | |
| Raiders | brute: unibrow, stubble, gap teeth; sniper: squint, cheek scar; maniac: mismatched eyes, sweat; stoic: flat heavy brows, eye scar | each has its own | `render_raiders.py` |
| Loot goblin | sly eyes on the mask, smirk with a gold tooth | laughing, gold tooth, tears | `render_fun.py` |

Shared expressions (`rc._common`): pain = shut eyes, worried brows, small "O" and a sweat
drop; KO = X eyes (spirals for goofy, minion and derp) and a wavy mouth; roll = gritted;
cheer = happy closed eyes and a laugh. Expression names, frame layouts and output paths
are unchanged (`smug`, `smug_b`, `rage`, `pain`, `ko`, `roll`, `cheer`).

Other art with faces:

- Power-ups: `render_mayhem.py` `draw_face`.
- Medal badges in `make_medal_art.py`:
  - `icon_troll` is now "Faceplant": X eyes, wobbly mouth, a bump.
  - `icon_rage` is now "Seeing Stars": spiral eyes and stars.
  - `icon_goblin`: `render_fun.py medal`.
- UI icons `villager` and `tab_hero`: `make_ui_art.py` `_mushroom_head`.
- Target Range cut-outs: `render_fun.py target`.

Icon ids are unchanged.

## Buddy (co-op player 2)

`assets/sprites/characters/hd/buddy.png` (11 frames, 1760x144, the player layout) and
`portrait_buddy.png`. It is registered as `&"buddy"` in `CharacterLook.CHARACTERS`, and
`_resolve_character()` maps a body whose script class is `Buddy` to it. You can also set
`character = &"buddy"`. In `render_characters.py` it is `CHARACTERS["buddy"]`, with cap
(246,158,26), `face="buddy"` and seed 19.

## Text: de-memed

Ids never changed (they are save keys and Steam achievement ids), and neither did style
ids such as `&"troll"`.

- `arcade.gd`:
  - `DODGE_TEXTS`: "LOL NO" -> "WHOOSH!"
  - `NEIGHBOR_KO_TEXTS`: BONKED!, SQUASHED!, K.O.!, GET OFF MY LAWN!, STAY DOWN!, SIT DOWN!
  - `MULTI_KO_TEXTS` last: "SPORE STORM!"
  - `RAID_TEXTS`: RAIDED!, HOME WRECKED!, HOUSE PARTY!, KNOCK KNOCK!, FLATTENED!
  - `FAIL_TEXTS`: OOF!, WHOOPS!, FACEPLANT!, OUCH!, TRY AGAIN!
  - `MULT_MILESTONE_TEXTS` last: "SPORE-TACULAR!"
  - "EPIC WIN!" -> "BIG WIN!"
- `medal_catalog.gd` (names only):

  | id | old name | new name |
  |---|---|---|
  | `coins_1000` | Scrooge McShroom | Deep Pockets |
  | `combo_25` | Combo Breaker | Combo Crusher |
  | `combo_50` | C-C-C-COMBO! | Combo Machine |
  | `dodge_25` | Can't Touch This | Untouchable |
  | `goblin_10` | Goblin Mode | Goblin Wrangler |
  | `trolled` | Problem? | Faceplant |
  | `u_mad` | U Mad? | Seeing Stars |
  | `goblin_escapes` | LOL BYE | Slippery Customers |

- `loot_goblin.gd`:
  - The "LOL" taunt is now "MINE NOW!".
  - The escape texts are now "SO LONG!", "TOO SLOW!" and "BYE-BYE!".
- `village_lines.gd`: "Smurfo" -> "Ceruleo", "Toady" -> "Porcini" (trademark-adjacent).
- Kept deliberately:
  - Perk shout "RAGE QUIT!!": a gaming term, not the meme face.
  - Boss "MEGA MAD!!".
  - Power-up callouts (RAAAGE!, ZOOM ZOOM!, ...).

## Logo (code-drawn `TitleLogo`)

`scenes/ui/title_screen/title_logo.gd` still reads `GameConfig.GAME_TITLE_TOP` and
`GAME_TITLE_BOTTOM`. It adds:

- A red mushroom cap on the first letter of the top word and a blue one on the last
  letter of the bottom word. The caps tilt and bob with their letters.
- **The garden fence** between the words. Each neighbor painted his half (red / blue),
  and the middle picket is snapped. The fence rises with the intro drop.

The exports `show_caps` and `show_fence` turn them off. All sizes are constants at the
top, as fractions of the font size. `tools/render_store_art.py` draws the same design
with PIL (same constants, same font); keep the two in sync.

## Branding and store art: `tools/render_store_art.py`

The tool is deterministic and needs numpy, scipy and pillow; scipy is already used by
other tools. Run it with `python3 tools/render_store_art.py`:

- With no arguments it renders everything (~5 min).
- Job names as arguments filter the jobs (`logo`, `icon`, `splash`, `header`, ...).
- `--cache DIR` keeps the big character renders between runs.
- `--preview DIR` writes a contact sheet.

Where the pieces come from:

- Characters are re-rendered big (7.5x to 9x) through `render_characters.render_frame`,
  so they are sharp at 3840 px.
- Houses, trees, the soil and flowers are taken from the existing renders in
  `assets/sprites`.
- The scene is split day | night: the hero by day with the farm, the neighbor by night
  with raiders, and the red/blue fence with the snapped picket between them.

Outputs:

| File | Size | Notes |
|---|---|---|
| `assets/branding/icon.png` | 1024 | `config/icon`. Hero head on a split red/blue rayed rounded square |
| `assets/branding/icon_256.png` | 256 | small uses |
| `assets/branding/icon.ico` | 16, 24, 32, 48, 64, 128, 256 | for the Windows export (SHIP). Godot does not import `.ico`; that is fine |
| `assets/branding/splash.png` | 1920x1080 | boot splash: logo and tagline on `(26,20,36)` |
| `assets/branding/logo.png` | 1600 wide | transparent logo with tagline (press kit) |
| `marketing/steam/header_capsule.png` | 920x430 | |
| `marketing/steam/small_capsule.png` | 462x174 | the logo stays readable |
| `marketing/steam/main_capsule.png` | 1232x706 | |
| `marketing/steam/vertical_capsule.png` | 748x896 | |
| `marketing/steam/page_background.png` | 1438x810 | dimmed, blurred, vignette |
| `marketing/steam/library_capsule.png` | 600x900 | |
| `marketing/steam/library_hero.png` | 3840x1240 | no text, no logo (Steam rule) |
| `marketing/steam/library_logo.png` | 1280x720 | transparent, logo only |
| `marketing/steam/community_icon.png` | 184x184 | |
| `marketing/itch/cover.png` | 630x500 | |

`marketing/.gdignore` keeps Godot from importing the store art.

### Renaming the game later

1. Change `GAME_TITLE`, `GAME_TITLE_TOP`, `GAME_TITLE_BOTTOM` and `GAME_TAGLINE` in
   `data/game_config.gd` (and `config/name` in project.godot).
2. The in-game logo follows on its own (code-drawn).
3. Run `python3 tools/render_store_art.py`. This redoes the splash, the logo PNG and all
   store art; the icon has no text.
4. Run `godot --headless --path . --import`.

Each layout scales the logo to a fixed width, so a longer name simply comes out smaller.
Check the small capsule (462x174) after a rename.

## project.godot (the allowed lines only)

```
config/icon="res://assets/branding/icon.png"
boot_splash/bg_color=Color(0.101961, 0.0784314, 0.141176, 1)
boot_splash/image="res://assets/branding/splash.png"
boot_splash/show_image=true
```

The stretch mode stays at the default (keep aspect). `res://icon.svg` is no longer
referenced; it is left in place.

## Re-render order (if you touch the faces)

```
python3 tools/render_characters.py          # all main sheets + portraits (~6 min)
python3 tools/render_raiders.py
python3 tools/make_medal_art.py             # then (it overwrites some badges):
python3 tools/render_fun.py goblin target medal
python3 tools/render_mayhem.py
python3 tools/make_ui_art.py                # only villager / tab_hero change
python3 tools/render_store_art.py           # uses render_characters for the big figures
godot --headless --path . --import
```

## Fixes on the way

- `render_fun.py` `_goblin_pose()` did not accept the `villager` argument that
  `render_characters.make_pose` passes now, so `render_fun.py goblin` crashed (pre-existing
  break since v0.8 villagers). Fixed.

## Merge notes for the lead

- **Conflicts to expect:**
  - `make_ui_art.py`: PAD appends glyph icons. I only changed `_mushroom_head` (faces).
  - `medal_catalog.gd`: RUN appends medals. I changed `name` strings on existing lines and
    the "# --- Secret" comment line.
  - `project.godot`: only the icon/splash lines above.
- **VS:**
  - The Buddy class gets the buddy sheet automatically when its script is
    `class_name Buddy`; otherwise set `character = &"buddy"` on its `CharacterLook`.
  - Drop the tinted-player fallback after the merge.
  - `portrait_buddy.png` exists for menus.
- **SHIP:** `assets/branding/icon.ico` is the Windows icon. The store images are in
  `marketing/steam/` and `marketing/itch/`. SHIP owns `marketing/*.md`; we both may create
  `marketing/.gdignore` (an empty file, so a both-added merge is trivial).
- **PAD:** `export_achievements` can use the redrawn medal art. The badge file names did
  not change.
- **Meme text left in files I don't own** (please clean at the merge or hand to the owner):
  - `scenes/ui/meta/results_screen.gd:15` `TAUNTS` and `:158` "PROBLEM?" stamp (RUN).
  - `scenes/mayhem/mayhem_director.gd:150` "MEGA OWNED!" (suggestion: "MEGA BONK!").
  - Doc comments with "OWNED!" / "U MAD?": `scenes/ui/arcade/callout_layer.gd:2`,
    `scenes/ui/arcade/arcade_overlay.gd:7`, `scripts/autoload/events.gd:88`.
  - `tests/shots/b1_arcade.gd:106` "U MAD?" demo callout, and the
    `tests/sections/75_fun.gd:255` check label "secret: LOL BYE". Both are only labels.
  - `tools/make_sounds.py` `_trololo` (the `callout_troll` vocal) is frozen this round.
    Re-voice it next round; the cue name can stay.
- **Docs for the lead to update:**
  - Faces are described as rage-comic/troll in `README.md:23`,
    `docs/ART_AND_ASSETS.md:5,28-30,139`, `docs/GAME_DESIGN.md:366`,
    `docs/ARCHITECTURE.md:73` ("troll face" -> "face") and `CLAUDE.md:46` (history line;
    add a v0.9 line).
  - Add `render_store_art.py` and `assets/branding/` to `docs/ART_AND_ASSETS.md`.
  - Suggested CLAUDE.md gotcha: "Logo/icon/splash/store art: `tools/render_store_art.py`
    reads the title from GameConfig; rerun it after a rename; keep it in sync with
    `TitleLogo`."
  - A decision file ("original face style, no meme faces") would fit next to 0014.
- `tools/__pycache__/` appears after running the tools. It is not committed; consider
  adding it to `.gitignore`.
