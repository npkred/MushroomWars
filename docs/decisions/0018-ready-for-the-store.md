# 0018. Ready for the store: a new name, our own faces, runs that end, two players
Date: 2026-12-14    Status: accepted
## Context
The owner asked what would make the game sell and then said "do everything". The game
played well, but it could not be sold as it was:
- The name clashed with an existing console game ("Mushroom Wars 2").
- The characters wore rage-comic grins close to the copyrighted Trollface. A game with
  Trollface was pulled from a console store over it.
- A game had no ending and nothing carried over between games.
- It was single-player on one keyboard.
- The first minutes threw every system at the player at once.
- There was no controller, Steam, store art, demo, export or trailer setup.

v0.9 was built like v0.6 to v0.8: a contract-first groundwork commit, then six parallel
streams (ID, RUN, VS, ONB, PAD, SHIP; brief `docs/swarm/BRIEF_v09.md`, notes
`docs/swarm/v09-*.md`), then a lead merge, localization and docs.
## Decision
- **Working title "Shroom Feud"**, kept in ONE place (`GameConfig.GAME_TITLE*`, tagline,
  `config/name`). The logo is drawn in code, and the store art comes from a tool
  (`tools/render_store_art.py`), so a later rename is a constant change plus one tool run.
  User data lives in a fixed folder (`custom_user_dir_name = "ShroomFeud"`). The `Boot`
  autoload copies old "Mushroom Wars" files over once.
- **Our own face style.** A parts library (eyes, brows, small mouths) in the renderers.
  The brows carry the emotion. No meme faces or meme catchphrases anywhere. Ids that are
  save keys or achievement ids stay as they are.
- **A run has an ending.** 12 nights; the 12th is the Final Night (blood moon plus one
  more wave). Flattening his house on 3 different nights also wins. After a win you can
  keep playing in endless mode.
  - Between runs, **legacy points** buy 15 unlocks (`Legacy` autoload,
    `user://legacy.json`, outside the save).
  - **Grudge levels 0-10** stack modifiers for replay; each win opens the next level.
  - Difficulty (EASY..BRUTAL) stays the accessibility setting.
  - Save format v9 stores the run.
- **Two players on one machine.**
  - Co-op: player 2 is a Buddy mushroom.
  - Versus: player 2 drives the neighbor at night.
  - Split screen: player 1 uses the root viewport, player 2 a SubViewport on the same
    World2D.
  - Joining: A on a second pad, or Enter on a shared keyboard.
  - Steam Remote Play Together works because remote players arrive as local pads.
- **Onboarding.**
  - A 15-step tutorial on day 1, night 1 and day 2, using real events only.
  - The HUD grows part by part.
  - Banners, toasts and messages queue instead of stacking.
  - One-time hints for the big "firsts".
  - A how-to-play screen with four tabs.
- **Controller and Steam.**
  - The whole game plays with a gamepad: pad events are added at runtime, and menus are
    navigated through `Controls._tick_nav`.
  - Button prompts follow the device in use.
  - Keys can be rebound, and pads rumble.
  - Steam talks through GodotSteam only when it is installed and an app id is set
    (`Platform`, all calls dynamic). Medals map to achievements, and the run score goes
    to a leaderboard.
- **Shipping kit.** A demo build (an export feature flag that ends after a few nights),
  export presets, an opt-in playtest log with a report tool, store and press texts, a
  launch plan and a scripted trailer.
- **Languages.** The English text is the key. Controls translate themselves, and code
  wraps `%` templates in `tr()`. Translations are JSON files per language
  (`assets/i18n/<code>.json`, kept with `tools/i18n.py`), loaded by the `Loc` autoload.
  The language is a global setting. Scripted runs stay English.
## Consequences
- Renaming again is cheap, but the trademark search is still the owner's job.
- Every new player-facing text must work with `tr()`:
  - Write the template in English and wrap it.
  - Write key hints with the default keys and pass them through
    `Controls.fill_prompt()`.
  - Run `tools/i18n.py extract`, then fill the gaps (`missing` / `merge`).
- New screens must give focus on open and release it on close, or pads cannot use them.
- Two-player features add a second camera and doubled world drawing (~1.6x GPU), and
  player 1's HUD still spans both halves (a polish item).
- Run length, legacy prices and grudge modifiers are first guesses: they need real
  playtests, which the playtest log is there for.
- Store work outside the code stays the owner's job: the Steamworks fee and app id,
  the trademark search, real playtesters, and posting clips.
