# v0.9 PAD: controller, Steam Deck, Steam

Stream PAD of the v0.9 swarm (`docs/swarm/BRIEF_v09.md`, section "PAD"). Goal: the whole
game plays with a gamepad (player 1), reads well on a Steam Deck (1280x800), and talks to
Steam when GodotSteam is installed. Keyboard + mouse play is unchanged.
Tests: `tests/sections/66_pad.gd`. Screenshots: `tests/shots/v09_pad.gd` (run at 1920x1080
and 1280x800). Steam how-to: `docs/STEAM.md`.

## Default pad layout (player 1, Xbox names; PlayStation / Switch pads map to the same)

| In game | | Menus | |
|---|---|---|---|
| Left stick / D-pad | move | D-pad / left stick | move the focus (key-like repeat) |
| Right stick | aim guns (twin-stick, own aim assist) | A | select / buy / build |
| RT or X | attack / fire (one shot per squeeze) | B | back / close (pause menu: resume) |
| A | use / farm (hold = repeat, like E) | LB / RB | tabs (shop, settings) |
| B or LT | dodge roll | Y | sell all flowers (shop) |
| Y | reload | START | pause / resume |
| RB / LB | next / previous weapon | | |
| BACK | Town Hall menu | | |
| START | pause | | |

Player 2's pad (VS stream) keeps the lead's layout: same buttons, LB = `special`.

## How it works

### Controls (`scripts/autoload/controls.gd`, everything above the `[VS]` marker)
- **Pad events** for player 1 are added at runtime to the project.godot actions
  (`PAD_LAYOUT`); `weapon_prev` (LB) is created at runtime (`RUNTIME_ACTIONS`), so
  project.godot is untouched.
- **Menu actions**: `ui_accept` += A, `ui_cancel` += B (Godot 4.7's defaults have no
  pad buttons there), new `ui_tab_prev` / `ui_tab_next` (LB / RB and Q / E). The pads'
  own events are REMOVED from `ui_left/right/up/down`: `_tick_nav()` sends those as
  `InputEventAction`s with key-like repeat (`PAD_NAV_REPEAT_DELAY`, `PAD_NAV_REPEAT_SEC`)
  while `menus_active()` (tree paused, a menu open, or no player = title / other screens).
  Without that a stick past its deadzone moved the focus every frame.
- **Focus rescue**: a nav / A press in a menu with nothing focused focuses the first
  button of the top-most visible CanvasLayer. **B fallback**: a B nobody used while the
  game is paused presses `pause` (= back to the game from the pause menu; HUD untouched).
- **Device tracking**: `using_pad(player)`, `Events.input_device_changed(player, is_pad)`;
  the mouse pointer hides while playing with a pad and comes back when the mouse moves.
  On a Steam Deck (`SteamDeck=1`) prompts start as pad glyphs.
- **Triggers**: analog triggers stream events while held; `is_fresh_press(event)` only
  passes the crossing of `PAD_TRIGGER_PRESS`; `attack` / `dodge` deadzones = that too.
- **Prompts**: `prompt(action, player, device)` ("E", "A", "RT", "Click", "Esc"...),
  `glyph(...)` (pad / mouse picture, null = keycap), pseudo actions `ui_nav`, `pad_move`,
  `pad_aim`, and `fill_prompt(text)`: rewrites the DEFAULT keys written in hint texts
  ("[E] Plant", "hold E", "press T") into the button of the device in use / the rebound
  key, in one RegEx pass (`PROMPT_TOKENS`). `player.gd` runs every interaction prompt
  through it, so crop spots, doors, trees, lots... need no change.
- **Rebinding**: `REBINDABLE` actions (move x4, attack, interact, dodge, reload, next
  weapon, Town Hall), 2 key slots each: `get_keys`, `set_key(action, slot, physical)`
  (a key taken from another action moves; returns that action), `reset_keys()`.
  Options `aim_assist`, `vibration`. Saved in `settings.cfg [controls]`
  (`keys_<action> = [physical keycodes]`, other sections kept). Scripted runs never touch
  the real file (`settings_path == ""`); tests point it at their own folder.
- **Rumble** (`rumble(player, weak, strong, sec)`, `last_rumble` for tests): hurt, your
  hits / crits, KOs and explosions (scaled by distance), slams / MEGA BLUE hulk-outs,
  heavy gun recoil (player's own shots only). Presets `RUMBLE_*` in GameConfig.
- **Pad unplugged** mid-game (player 1) = pause.

### UI
- `scenes/ui/common/button_glyph.gd` (`ButtonGlyph`): a Control showing an action's
  glyph or a keycap with the key name; follows device / bindings by itself.
  `ButtonGlyph.draw_glyph(ci, action, rect)` for `_draw()` code (perk cards).
- `scenes/ui/common/prompt_bar.gd` (`PromptBar`): a footer row of glyph + caption items;
  pad-only / keys-only items; `GameMenu.prompt_bar(items)` helper.
- `GameMenu` (shop / build / town): panel centred on any canvas shape (16:10 = taller),
  B closes, LB/RB/Q/E -> `_tab_step()`, focus released on close, footers = PromptBar.
  `keep_focus_visible(scroll, margin)`: the card scrolls (shop, build) follow the focus
  with a margin so card tags / section titles stay in view (town list: `follow_focus`).
  Shop: Y sells all flowers (pad), Tab still cycles.
- Settings panel: GAME / CONTROLS tabs (LB / RB, click, or Q / E), content in a scroll
  that fits the screen (`_fit_scroll`). `_pad_rows()` builds the CONTROLS page: AIM
  ASSIST + VIBRATION toggles, the pad layout legend (glyphs), KEYBOARD rebinding grid
  (click a slot, press a key; Esc cancels; Delete / Backspace clears) + RESET KEYS.
  ONB's `_onb_rows` / `_loc_rows` stubs still get the GAME page column.
- Perk cards: D-pad / stick highlight, A takes the highlighted card (first A only
  highlights), pad hint drawn with glyphs.
- Player: right stick aims (`is_stick_aiming()`, held `PAD_AIM_HOLD_SEC` after release),
  stick aim assist with its own narrower cone (`PAD_AIM_ASSIST_DEG`), camera leans along
  the stick (`PAD_CAMERA_LEAD`), LB = `cycle_weapon_back()`.
- GunCursor: no mouse crosshair while on a pad; an in-world `Reticle` (unshaded ring)
  `PAD_RETICLE_DIST` along the shot direction, hidden while the assist has a target.
- Glyph art: `tools/make_ui_art.py` section `# --- v0.9 [PAD] button glyphs` (pad_a/b/x/y,
  lb/rb, lt/rt, start/back, dpad, lstick/rstick, key_cap nine-patch, mouse_left/right,
  tab_pad). Existing icons re-render byte-identical.

### Platform / Steam (`scripts/autoload/platform.gd`)
GodotSteam only when `ClassDB.class_exists("Steam")` + singleton AND
`GameConfig.STEAM_APP_ID > 0`; never in scripted runs; all calls dynamic (`call()`), so no
hard dependency. Medals -> achievements (API name = medal id, already-unlocked medals
synced at start), run score -> leaderboard `high_score`, rich presence (menu / day /
night / blood moon / co-op / versus tokens), overlay opening mid-game = pause,
`open_store_page()` via the overlay, `is_steam_deck()`. Tests: `use_backend(fake)` +
`calls` log. `tools/export_achievements.py` -> `marketing/steam/achievements/`
(CSV + 64x64 achieved / locked icons). `/addons/godotsteam/` is git-ignored.

## Numbers (GameConfig, `# --- v0.9 [PAD]`)
`STEAM_APP_ID` 0, `STEAM_LEADERBOARD` "high_score", `STEAM_PRESENCE_SEC` 5,
`PAD_NAV_DEADZONE` 0.5, `PAD_NAV_REPEAT_DELAY` 0.38, `PAD_NAV_REPEAT_SEC` 0.11,
`PAD_AIM_HOLD_SEC` 0.45, `PAD_AIM_ASSIST_DEG` 14 (keyboard 22), `PAD_AIM_ASSIST_RANGE` 1.0,
`PAD_CAMERA_LEAD` 40, `PAD_RETICLE_DIST` 118, `RUMBLE_*` presets [weak, strong, sec],
`RUMBLE_BOOM_RANGE` 700, `RUMBLE_SHOT_RECOIL` 650, `RUMBLE_SHOT_SEC` 0.07.

## New signal
`Events.controls_changed` (bindings / controller options changed: redraw prompts).
Add to the table in `docs/ARCHITECTURE.md` (lead).

## Gotchas
- Pads never reach `ui_left/right/up/down` through InputMap: a new screen gets pad
  navigation for free through `_tick_nav` + normal Godot focus; don't add pad events to
  those actions again (the stick would race through menus).
- A new hint text: write it with the DEFAULT keys ("[E] ...", "press T") and pass it
  through `Controls.fill_prompt()`, or use `PromptBar` / `ButtonGlyph`.
- Screens must give something focus when they open (or rely on the focus rescue) and
  release it when they close (`GameMenu.close()` does), else A presses a hidden button.
- `Controls.is_fresh_press(event)` before acting on `InputEventJoypadMotion` presses.
- `GameMenu._center_panel()` writes the panel's OFFSETS: `panel.position = ...` would bake
  the hidden menu's stale (too tall) minimum size into the panel (the shop footer fell
  off the screen that way).
- Tests drive pads with `Input.parse_input_event()` + a couple of frames (headless
  dispatches it to nodes on the next frame).

## Merge notes for the lead
- project.godot NOT edited (runtime actions only). `.gitignore` += `/addons/godotsteam/`.
- `tools/make_ui_art.py`: PAD appended a section before `main()` and `main()` now loops
  over `{**ICONS, **GLYPHS}`; ID edits this file too: keep both.
- `data/game_config.gd`, `events.gd`: only below the PAD markers.
- `scenes/ui/common/game_menu.gd`: VS may add a player-2 entry there: no overlap expected
  (PAD changed open/close/_unhandled_input and added `_center_panel`, `prompt_bar`).
- `settings_panel.gd`: restructured into GAME / CONTROLS tabs inside a scroll. ONB's
  `_onb_rows(column)` / `_loc_rows(column)` still receive the GAME page column (same
  call order as before); anything they add scrolls with it.
- HUD (ONB): its controls hint / "PRESS R!" / any "[E]" text should go through
  `Controls.fill_prompt()` or a `PromptBar`; pause-menu B works already (Controls
  fallback), START toggles as before.
- Results screen / meta overlay (RUN), how to play (ONB), new screens (RUN, ONB, VS):
  focus a button on open; A/B/LB/RB already map to ui_accept / ui_cancel / ui_tab_*.
  How to play could add a "Controller" page using `ButtonGlyph` (device = 1).
- VS: rumble for player 2 = `Controls.rumble(2, ...)` (`_rumble_preset(2, ...)`);
  Controls already tracks `using_pad(2)`; prompts for player 2 = `prompt(action, 2)`.
  Steam Remote Play Together: remote players arrive as pads, so they join like pad 2.
- SHIP: `Platform.open_store_page()` opens the Steam overlay store page when Steam is on;
  `docs/STEAM.md` has the Auto-Cloud paths + Deck checklist for `LAUNCH_PLAN.md`.
- CHANGELOG / DEVLOG / ARCHITECTURE / CLAUDE.md lines are the lead's (suggested
  CLAUDE.md gotcha: "Pads reach ui_* directions only via Controls._tick_nav; hint texts
  go through Controls.fill_prompt()").

## Steam Deck pass (1280x800) — what is left for other streams
Shots: `tests/shots/v09_pad.gd -- <outdir> 1280x800` (16 screens). PAD's screens (shop,
build, town, pause, settings, medals, perk cards) fit at 1280x800 and read fine in the
shots (16 canvas px = about 10.7 px on the Deck; Valve asks for about 9 px). Not PAD's files:
- HUD (ONB): the bottom controls hint ("WASD move  Mouse aim ...") and the weapon panel
  sub-lines ("Space / click to swing", "R reload  1-6 / Q swap") are keyboard-only and
  about 8-9 px on the Deck: bigger font + `Controls.fill_prompt()` / `PromptBar`.
- Title (RUN): the bottom controls hint is keyboard-only (pad focus / A / B work).
- Results (RUN): pad works (PLAY AGAIN focused); the "SO CLOSE!" rows are small on the Deck.
- How to play (ONB): keyboard legend only; a pad legend via `ButtonGlyph` (device 1)
  when `Controls.using_pad()`.
