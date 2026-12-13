# v0.9 swarm brief: "Ready for the store"

The user asked which improvements would make the game **sell**, got a prioritized list,
and answered: *"Do everything"*. The list was:

1. **Rename** (the old name is taken by an existing game series) and drop the rage-comic /
   troll meme look for an original, ownable style.
2. A **run with an ending** (a win condition) and a reason to replay: **meta progression**
   between runs and a **challenge ladder** (grudge levels).
3. **Local 2-player**: co-op and versus ("raid your friend's farm tonight"), which also
   gives Steam Remote Play Together for free.
4. **The first 10 minutes**: a guided first day/night, HUD revealed bit by bit, less clutter.
5. **Steam features**: achievements from medals, leaderboard from the high score, cloud
   saves, **controller + Steam Deck** support.
6. **Store art + trailer** (capsules, key art, a trailer of the best moments).
7. **Playtests, demo, store page**: a playtest log, a Next Fest demo (first nights), store
   copy, press kit, clips.
8. **Price + localization** (localization is done by the lead AFTER the merge).

Six streams build it in parallel, each in its own git worktree; then the lead merges,
localizes, records the trailer with the final art and writes the docs. Read this whole
file, then `CLAUDE.md` (project rules), `docs/ARCHITECTURE.md`, and the notes of the
systems you touch (`docs/swarm/*.md`; v0.6 `BRIEF.md` "Technical art rules" is still the
art standard; `BRIEF_v07.md` explains the v0.7 systems; `v08-duel.md` the neighbor).

## Groundwork already in the code (contracts; don't break them)
- **Working title: "Shroom Feud"** — `GameConfig.GAME_TITLE` / `GAME_TITLE_TOP` ("SHROOM",
  red) / `GAME_TITLE_BOTTOM` ("FEUD", blue) / `GAME_TAGLINE` ("Farm by day. Raid your
  neighbor by night.") / `STORE_URL` ("" = not public yet: hide wishlist buttons).
  `project.godot` `config/name="Shroom Feud"`; the title logo already reads the constants.
  Never write the name as a literal anywhere: use the constants (it may change again).
- **User data** lives in a fixed folder (`custom_user_dir_name="ShroomFeud"`); the new
  first autoload **`Boot`** copies the old "Mushroom Wars" folder's files once.
- **`Controls` autoload** (`scripts/autoload/controls.gd`): local players and devices.
  Player 1 = keyboard + mouse + (while solo) every gamepad: gamepad events are added to
  the project.godot actions at runtime (`PAD_LAYOUT`: left stick/D-pad move, RT or X
  attack, A interact, B or LT dodge, Y reload, RB switch weapon, LB special (player 2
  only), BACK town, START pause). Player 2 = `p2_` actions on the pad given to
  `join_player2(device)`. API: `get_move(player)`, `get_aim(player)` (right stick),
  `is_pressed/just_pressed(player, action)`, `event_pressed(player, event, action)`,
  `action_name(player, action)`, `using_pad(player)`, `prompt(action, player)` ("E",
  "Click", "A", "RT"...), `has_player2()`, `player_of_device(device)`, `leave_player2()`.
- **`GameState.session_mode`**: `&"solo"`, `&"coop"` (player 2 = a second red mushroom),
  `&"versus"` (player 2 = the blue neighbor). Not saved; `set_session_mode()`,
  `is_two_player()`. Events: `session_mode_changed`, `local_player_joined(player, device)`,
  `local_player_left(player)`, `input_device_changed(player, is_pad)`.
- **Autoload stubs** you fill: `Legacy` (RUN), `Platform` (PAD; its contract
  `is_steam()`, `unlock_achievement()`, `submit_score()`, `has_store_page()`,
  `open_store_page()` already works without Steam), `Playtest` (SHIP).
- **Scene slots in `main.tscn`** (each a scene you own; change the root type if you like):
  `Main/Run` (`scenes/run/run_director.tscn`, RUN), `Main/Players`
  (`scenes/coop/local_players.tscn`, VS), `Main/Tutorial` (`scenes/ui/tutorial/tutorial.tscn`,
  ONB), `Main/Demo` (`scenes/ship/demo_gate.tscn`, SHIP).
- **Markers** (add only below YOUR marker): `data/game_config.gd` (`# --- v0.9 [RUN] ...`),
  `scripts/autoload/game_state.gd` (before `# --- v0.7 end of derived stats ---`),
  `scripts/autoload/events.gd` (end), `audio.gd` `CUE_SOUNDS` (existing sounds only),
  `settings_panel.gd` (`_pad_rows()`, `_onb_rows()`; LOC's row is the lead's),
  `controls.gd` (`# --- v0.9 [VS]` at the end; everything above is PAD's).
- Test sections: ID=05, RUN=30, VS=40, ONB=64, PAD=66, SHIP=90
  (`tests/sections/<NN>_<stream>.gd`). Shots: `tests/shots/v09_<stream>*.gd`.

## Streams and file ownership
Only edit files you own (plus your markers). Need a change elsewhere? Write it in your
notes for the lead (`docs/swarm/v09-<stream>.md`). Small, surgical edits to a file another
stream owns are allowed ONLY where this table says so.

### ID — identity art: faces, logo, icon, store art
- **New face style everywhere** (replace the rage-comic "troll" grins with an original,
  ownable cartoon style). Direction: big expressive eyes (white, big dark pupils with a
  shine), thick eyebrows that carry the emotion, small varied mouths (smirk, gritted teeth,
  "O" of pain), cheeks. **Red hero**: cheeky, determined. **Blue neighbor**: the villain:
  smug heavy-lidded eyes, one raised brow, a **bushy mustache** (his trademark). Villagers:
  simple varied friendly faces. Raiders: angry brows, gritted teeth. Loot goblin: sly grin
  + gold tooth. MEGA BLUE: the neighbor, huge, furious, glowing eyes. Keep every frame
  layout, expression name (`smug`, `smug_b`, `rage`, `pain`, `ko`, `roll`, `cheer`) and
  output path, then re-run the renderers (`render_characters.py`, `render_raiders.py`,
  `render_mayhem.py`, the goblin in `render_fun.py`, medal/UI art that shows faces).
  Title-screen portraits come out of the same renders.
- **A `buddy` character sheet** for co-op player 2: the player's body with a **yellow-orange
  cap** and its own face, same layout/paths pattern as the player (`.../hd/buddy*.png`),
  registered in `CharacterLook.CHARACTERS` as `&"buddy"` (VS uses it, with a tinted-player
  fallback until the merge).
- **De-meme the text**: replace meme phrases ("PROBLEM?", "U MAD?", "TROLOLOL", "GET REKT",
  "NO HOUSE 4 U", "OWNED!"...) with feud-flavoured lines of your own ("SOD OFF!", "GET OFF
  MY LAWN!", "HOME WRECKED!", "SPLAT!"...) in `arcade.gd` text constants,
  `medal_catalog.gd` names/descs (never ids: they are save keys and Steam achievement
  ids), `loot_goblin.gd`, `boss_brain.gd`, `perk_effects.gd`, `powerup_catalog.gd`
  callout texts, `character_look.gd`/`villager.gd` comments or lines. Style ids like
  `&"troll"` (callout style, sound name) may stay internally. (RUN cleans the results screen.)
- **Logo + icon + splash**: make the logo ownable (e.g. a mushroom cap sitting on a letter,
  a crack/fence between the words; keep `TitleLogo` code-drawn and reading the constants);
  render an **app icon** (`assets/branding/icon.png` 1024x1024, `icon_256.png`, `icon.ico`
  with 16..256 sizes for the Windows export) and a **boot splash**
  (`assets/branding/splash.png`). You MAY edit exactly these `project.godot` lines:
  `config/icon` and `[application] boot_splash/*` (bg color, image, fullsize, show_image).
- **Store art** with a new `tools/render_store_art.py` (deterministic, from the renders):
  Steam **header capsule 920x430**, **small 462x174**, **main 1232x706**, **vertical
  748x896**, **page background 1438x810**, **library capsule 600x900**, **library hero
  3840x1240** (no text), **library logo 1280x720** (transparent PNG, logo only),
  **community icon 184x184**, itch.io **cover 630x500**. Readable at small sizes: big
  logo, the two rivals glaring, a hint of farm + night raid. Output `marketing/steam/`
  and `marketing/itch/` (create `marketing/.gdignore`).
- Owns: `tools/render_characters.py`, `render_raiders.py`, `render_mayhem.py`,
  `render_fun.py` (faces only), `make_medal_art.py`, `make_ui_art.py` (faces only; append
  new outputs), new `tools/render_store_art.py`, `assets/sprites/characters/**`,
  raider/boss/goblin/medal outputs, `assets/branding/**`, `marketing/steam|itch/**`,
  `scenes/ui/title_screen/title_logo.gd`, `scripts/components/character_look.gd`, the
  text constants listed above.

### RUN — a run with an ending, legacy unlocks, grudge levels
- **Win the feud.** A run lasts `RUN_NIGHTS` (about 10) nights. Two ways to win: (a)
  **Final Night**: the last night is a blood moon finale (MEGA BLUE + the biggest waves);
  see dawn with your Town Hall standing => "**He moved out!**" victory; (b) **Three
  strikes**: flatten his house on 3 different nights => early victory. Lose: your Town Hall
  falls (the existing `game_over`). HUD badge of your own (in `Main/Run`, its own
  CanvasLayer 3, top-centre under the day clock): "NIGHT 4 / 10", strikes as 3 icons,
  "FINAL NIGHT" warning. After a win: victory results, then **Keep playing (endless)** or
  title. Use `GameState.is_blood_moon()` (make the final night one) so MEGA BLUE and the
  blood-moon systems just work.
- **Legacy (meta progression)**, global `user://legacy.json` (like `medals.json`, never in
  the save; scripted runs must not write it, like `Arcade.persist`): every run earns
  **legacy points** (nights survived, KOs, a win bonus x grudge level), spent on the title
  screen's **LEGACY** screen on permanent unlocks (10-15): starting coins/wood, a pistol
  at start, a starting perk card, +1 perk choice, a free Mushroom Home lot, cheaper first
  Town Hall upgrade, extra max HP, faster first day, cosmetic cap colours... Effects enter
  ONLY through `GameState` (reset() / derived stats under your marker).
- **Grudge levels 0..10** (a challenge ladder like ascension): pick one when starting a run;
  winning at N unlocks N+1. Each level adds one cumulative modifier (tougher raiders, the
  neighbor's gun from night 1, less coin per flower, an extra wave, fewer dawn repairs,
  a faster MEGA BLUE...). Difficulty (EASY..BRUTAL) stays the accessibility setting; the
  grudge level is saved with the run. Wire the grudge multipliers into the existing enemy
  multiplier getters in GameState (allowed; note exactly which).
- **New-run panel** (title screen PLAY/NEW GAME without a save, NEW GAME with one): grudge
  level, **players: SOLO / CO-OP / VERSUS** (`GameState.set_session_mode()`; VS handles
  the joining in game), the legacy bonuses that apply, START. A **demo ribbon** on the
  title screen when `OS.has_feature("demo")`. Every screen you build works with
  keyboard and gamepad focus (grab focus on open, B/Esc back).
- **Save v9**: the run fields (grudge level, strikes, nights to win, won/endless...).
  Bump `SAVE_VERSION`, migration for v8 (grudge 0, no strikes, nights from the day reached).
- Results screen: a **victory** variant (confetti, "HE MOVED OUT!", legacy points earned,
  grudge level unlocked) and the **meme taunts replaced** with feud lines.
- Medals for wins / grudge levels / strikes (`data/medals/`; append, ids are save keys).
- Owns: `scripts/autoload/legacy.gd`, `scenes/run/**`, `scenes/ui/title_screen/title_screen.gd/.tscn`
  (not `title_logo.gd`), `scenes/ui/meta/results_screen.gd`, `meta_overlay.gd`,
  new `scenes/ui/legacy/**`, `scripts/autoload/save_manager.gd` (migration),
  `data/medals/**` (append), `scenes/main/main.gd` (only the victory/defeat hook).

### VS — local co-op and versus (player 2)
- **Co-op**: player 2 is a **Buddy** (new `scenes/coop/buddy/`): a red-team mushroom
  (group `red_helper` + `buddy` so enemies target him) with move, dodge roll, melee swing
  (`Combat.try_hit`), a gun (aims with the right stick, auto-aim assist), interact
  (plant/water/harvest via the CropSpot helper API, chop trees, open crates), KO =>
  respawn at the Town Hall after a few seconds. Art: `CharacterLook` `&"buddy"` (from ID)
  or the player sheet with a yellow-orange cap tint until then.
- **Versus**: player 2 **is the blue neighbor**. By night the neighbor obeys the `p2_`
  actions instead of his AI (move, attack/combo, dodge roll, `special` = spore bomb, gun
  when he has one); by day the AI keeps farming, P2 may walk him around (no fighting by
  day anyway). `NeighborDuel` tricks only when P2 presses them. P2 scores for KOs on P1 and
  wrecked buildings; the run rules decide who wins (Town Hall falls = blue wins).
- **Joining**: with `session_mode` co-op/versus (from RUN's new-run panel) a banner asks
  "PLAYER 2: press A on a controller"; the first pad that isn't player 1's joins
  (`Controls.join_player2`). Pad unplugged => pause + "reconnect" banner. Pause menu entry
  to add/remove player 2 is welcome (small edit in `game_menu.gd` allowed).
- **Camera**: both players on screen. Recommended: **split screen** (two SubViewports
  sharing the main `World2D`, left/right) because players can be in different rooms
  (interiors are far east); check night tint, lights and ScreenFx look right in both
  halves and the HUD stays on top; switch back to one camera when player 2 leaves. A
  shared zoom-out camera is the fallback if split screen can't look right. Document it.
- Doors: in co-op both players go through together (listen to `travel_requested`).
- P2 HUD: a name tag "P2" over the head, P2 health/weapon panel (your own CanvasLayer).
- Optional: a **shared-keyboard** player 2 (arrows + right-hand keys; player 1 keeps
  WASD + mouse) under the `[VS]` marker at the end of `controls.gd`.
- Steam **Remote Play Together** works with this out of the box (remote players appear as
  pads): mention it in your notes.
- Owns: `scenes/coop/**`, `scenes/characters/neighbor/neighbor.gd` + `neighbor_duel.gd`
  (player-2 control only), the `[VS]` part of `controls.gd`, small edits in `game_menu.gd`
  (player 2 entry) and `main.gd` (doors for player 2) noted for the lead.

### ONB — the first 10 minutes
- **Guided first day + night** (`Main/Tutorial`), for a new game when the tutorial isn't
  done (global, `settings.cfg [tutorial]`, skippable, a settings toggle "Tutorial hints"
  in `_onb_rows()`): walk -> plant -> water -> harvest -> sell at the shop -> buy something
  -> dusk warning -> night: fight raiders (attack, roll) -> dawn: Town Hall (T) + day jobs.
  Each step finishes on real events. A bubble with the right button for the device
  (`Controls.prompt()`), an arrow to the world target / HUD widget, a soft highlight.
- **HUD revealed bit by bit** in a new game: chips/panels appear (with a pop) when they
  matter (wood after the first log, ammo card with the first gun, goals from day 2, score
  / XP after the first night, village chips at the first build...). Loading a later save
  shows everything.
- **Less clutter**: one big banner at a time (queue), toast rate limits, no medal toasts
  during tutorial steps, calmer callouts while menus are open.
- **First-time hints** (once per profile, `settings.cfg [hints]`): villagers start working
  ("T: set day jobs"), first gun ("R reload, 1-6"), first blood moon, first perk card, first
  free lot, first wrecked building.
- **How to play** updated (gamepad, the run goal and how to win, co-op/versus, grudge,
  legacy): use the descriptions in this brief.
- Owns: `scenes/ui/hud/**`, `scenes/ui/tutorial/**`, `scenes/ui/meta/how_to_play.gd`,
  `scenes/ui/arcade/callout_layer.gd`, `scenes/ui/meta/medal_toast.gd` (queueing only),
  settings `_onb_rows()`.

### PAD — controller, Steam Deck, Steam
- **Gamepad everywhere for player 1**: right-stick aim in `player.gd` (`Controls.get_aim(1)`
  + aim assist toward the nearest enemy in a cone for pads), `using_pad` hides the mouse
  crosshair; **every existing menu** navigable with pad/keyboard focus: shop, build, town,
  pause/game menu, settings, medals, perk cards ("perk cards with a gamepad" is on the
  roadmap), meta overlay, results buttons; visible focus style; B/Esc = back; LB/RB =
  tabs. (RUN, ONB and VS make their NEW screens focus-friendly themselves.)
- **Button prompts**: in-world and menu hints ("E plant", "[Enter] buy", "[Esc] close")
  follow `Controls.prompt()` / `input_device_changed`; small glyph icons for A/B/X/Y/LB/RB/
  LT/RT/START/BACK + a keycap (append to `make_ui_art.py`).
- **Rebinding** (keyboard) and controller options (aim assist, vibration) in settings
  (`_pad_rows()`, saved in `settings.cfg [controls]`); **rumble** on hits/explosions/KOs.
- **Steam Deck**: everything readable and clickable at **1280x800** (16:10): check every
  screen with a shot at that size, fix overlaps, minimum font sizes.
- **Steam** in `Platform`: GodotSteam (GDExtension) **when installed** (`ClassDB.class_exists
  ("Steam")`, never a hard dependency; never commit its binaries): init with
  `GameConfig.STEAM_APP_ID` (0 = off), medals -> achievements (`Events.medal_unlocked`;
  achievement API name = medal id), high score -> leaderboard, rich presence (day/night,
  co-op), overlay -> pause. Cloud saves = Steam Auto-Cloud: document the exact paths
  (custom user dir "ShroomFeud" on Windows/Linux/macOS). `tools/export_achievements.py`
  -> `marketing/steam/achievements/` (CSV of id/name/desc + 64x64 icons from medal art).
  `docs/STEAM.md`: install GodotSteam, app id, achievements upload, Deck checklist.
- Owns: `scripts/autoload/controls.gd` (except `[VS]`), `scripts/autoload/platform.gd`,
  `scenes/characters/player/player.gd` (aim/pad parts), `scenes/combat/gun/gun_cursor.gd`,
  `scenes/ui/{shop_menu,build_menu,town_menu,common,meta (except how_to_play, results,
  meta_overlay, medal_toast),arcade/perk_*}/**` (focus + prompts), `_pad_rows()`,
  `tools/export_achievements.py`, `docs/STEAM.md`.

### SHIP — demo, playtests, release, store page, trailer pipeline
- **Demo build** (`Main/Demo`): when `OS.has_feature("demo")` (test override
  `demo_override`), the dawn after night `DEMO_LAST_NIGHT` (3) shows **"Thanks for
  playing the demo"**: stats, **WISHLIST** (`Platform.open_store_page()`, hidden without a
  store page), title, quit. The demo build's saves can continue into the full game.
- **`export_presets.cfg`**: Windows, Linux, macOS, Web (an itch.io web demo), each also as
  a demo preset (custom feature `demo`). Icon `assets/branding/icon.ico` (from ID). Try a
  real export if the 4.7.2 templates fit (check disk first; `builds/` is git-ignored);
  else document. Update `docs/BUILD_AND_EXPORT.md`.
- **Playtest kit** (`Playtest` autoload): a per-run JSON log in `user://playtest/` (mode,
  difficulty, grudge, per day/night coins earned/spent, purchases, damage taken, KOs,
  deaths + cause, Town Hall HP at dawn, wave results, menu time, where the player quit);
  **F8** = quick feedback box (text + fun 1-5) saved next to it; on in debug builds or
  feature `playtest`, off in release. `tools/playtest_report.py` merges logs into a
  markdown report. Optional: an economy table tool from `GameConfig`.
- **Store page kit** in `marketing/`: `STORE_PAGE.md` (short description <= 300 chars,
  long description with feature list and GIF slots, tags, genres, system requirements,
  content notes), `PRESS_KIT.md`, `LAUNCH_PLAN.md` (Steamworks checklist and fees,
  "coming soon" timing, Next Fest, demo, price recommendation **$7.99** with reasoning and
  launch discount, wishlist plan, clip plan, outreach template, trademark search to-do,
  what only the user can do).
- **Trailer pipeline**: `tests/shots/v09_trailer.gd` stages the best moments (village by
  day, villagers working, shop, guns, a raid wave, KO launch, spore bomb, MEGA BLUE, the
  rocket, victory) and `tools/make_trailer.sh` records them with Godot's Movie Maker
  (`--write-movie`, xvfb, opengl3) and cuts them with ffmpeg (title cards from
  `GameConfig.GAME_TITLE`/`GAME_TAGLINE`, music from `assets/audio/music/`) into
  `marketing/trailer/` (mp4 git-ignored); plus 15-30 s vertical clips for socials and
  store-page GIFs. A draft now; the lead re-records after the merge with ID's art.
- Store screenshots: a shots script for 8-10 curated 1920x1080 shots -> `marketing/screenshots/`.
- Owns: `scenes/ship/**`, `scripts/autoload/playtest.gd`, `export_presets.cfg`,
  `marketing/*.md`, `marketing/trailer/**`, `marketing/screenshots/**`,
  `tools/make_trailer.sh`, `tools/playtest_report.py`, `docs/BUILD_AND_EXPORT.md`,
  `.gitignore` (append).

## Shared rules
- **Golden rules** in `CLAUDE.md` hold: numbers in `GameConfig` (your marker), stat math in
  GameState, cross-scene talk through `Events`, saveables, `Fx.node_timer`, no `Audio.play`
  of names without a sound file (sounds: existing files only; `make_sounds.py` is frozen
  this round), art only through the Python tools.
- `project.godot`: don't edit (exception: ID's icon/splash lines). `main.tscn`: don't edit
  (use your slot). Need an input action, autoload or setting? Notes for the lead.
- `tests/smoke_test.gd`, `tests/screenshot_tour.gd`: don't edit. Add your section file.
- Docs (`CHANGELOG`, `DEVLOG`, `ARCHITECTURE`, `README`, `CLAUDE.md`, `ROADMAP`): don't
  edit. Write `docs/swarm/v09-<stream>.md`: what you built, how it works, files, numbers,
  new signals/settings/save fields, gotchas, what the lead must do at the merge.
- **Testing**: Godot 4.7.2 binary:
  `/tmp/claude-0/s/535982821226/scratchpad/godot47/Godot_v4.7.2-stable_linux.x86_64`.
  Give every run your OWN user folder so parallel streams don't clobber each other's
  `user://` files: `export XDG_DATA_HOME=/tmp/claude-0/s/535982821226/scratchpad/xdg_<stream>`.
  Full gate: `GODOT=<bin> tools/run_checks.sh` (minutes); one section:
  `SMOKE_ONLY=<name> <bin> --headless --path . -s res://tests/smoke_test.gd`. Shots:
  `xvfb-run -a -s "-screen 0 1920x1080x24" <bin> --rendering-driver opengl3 --fixed-fps 30
  --path . -s res://tests/shots/<x>.gd -- <outdir>` (put shot output in your scratchpad,
  look at the images). Never edit `tools/run_checks.sh` while it runs.
- Faces stay original (never the copyrighted Trollface, and after ID: no meme faces at all).
- Commit in your worktree branch with clear messages (end each with the lines below);
  the lead merges. Don't push.
  ```
  Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_01QTrwfQ2ssEY739VC8cWu6Y
  ```
- When done: the full gate passes in your worktree, your notes are written, and your
  final message lists what you built, what you could not do, and the merge notes.
