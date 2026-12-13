# v0.9 ONB: the first 10 minutes

Stream ONB of the v0.9 swarm (brief: `BRIEF_v09.md`, section "ONB"). A new player gets a
guided first day + night, a HUD that grows with them instead of everything at once, fewer
things shouting at the same time, one-time hints for the big "firsts", and a how-to-play
screen that explains the run goal, two-player modes, grudge levels and legacy.
Tests: `tests/sections/64_onboarding.gd`. Screenshots: `tests/shots/v09_onb.gd`
(xvfb, see its header).

## Guided tutorial (`Main/Tutorial`, `scenes/ui/tutorial/tutorial.gd`)
`tutorial.tscn` root is now a **CanvasLayer 6** (above the shop / build / Town Hall menus
on 5, under the pause popups on 7), `process_mode = ALWAYS`, group `tutorial`.

| # | id | phase | finishes on | arrow points at |
|---|---|---|---|---|
| 1 | walk | day 1 | `ONB_WALK_DISTANCE` px walked (door teleports don't count) | - |
| 2 | plant | day 1 | `progress_made(plant)` done by YOU (see below) | nearest empty spot |
| 3 | water | day 1 | your `progress_made(water)` | nearest dry plant |
| 4 | grow | day 1 | a bloom exists (or a harvest) | dry / empty spot |
| 5 | harvest | day 1 | your `progress_made(harvest)` | nearest bloom |
| 6 | sell | day 1 | `progress_made(sell)` | shop door / shopkeeper / SELL button |
| 7 | buy | day 1 | `weapon_purchased`, `upgrade_purchased`, `building_built`, Town Hall up | shop / Spore Pistol card |
| 8 | free | day 1 | clock <= `ONB_DUSK_WARN_SEC` | the day clock |
| 9 | dusk | day 1 | nightfall | Town Hall HP bar |
| 10 | attack | night 1 | `player_hit_landed` | nearest enemy in the walk area |
| 11 | roll | night 1 | the player is mid-roll | - |
| 12 | defend | night 1 | dawn (then `ONB_DAWN_DELAY_SEC` for the banner + report) | Town Hall HP bar |
| 13 | town | day 2 | the Town Hall menu opens | the Town Hall board |
| 14 | jobs | day 2 | `villager_jobs_changed` or closing the Town Hall menu | the DAY JOBS box |
| 15 | finish | day 2 | a click on the bubble or `ONB_INFO_STEP_SEC` | - |

- **Real events only.** Farm steps count a `progress_made` only if the player is busy
  with the action at the end of that frame (villagers farm too; same rule as `Arcade`).
- **Already done?** A step finished before it shows (you planted during the walk) passes
  silently after the "NICE!" gap. A phase that is over (night came early, a loaded save)
  jumps to the first step of the current phase.
- **The world waits during the farm steps (1-7):** the day-1 clock never drops below
  `ONB_DAY_HOLD_SEC` (for at most `ONB_DAY_HOLD_MAX_SEC` in total, so a player who can't
  afford anything isn't stuck); `RedVillage.jobs_enabled_override = 0` (only if it was -1) and
  `FunDirector.auto_events = false` (no supply drop yet). Released at step 8 (free time),
  on skip/stop and in `_exit_tree`.
- **Bubble** (`TutorialBubble`, style `step`): title, text, "n / 15", the buttons of the
  device in use (`Controls.prompt()` / drawn caps, redrawn on
  `Events.input_device_changed`), a flat **SKIP TUTORIAL** button. Slots: bottom-centre;
  the **top** slot when the arrow target is under the bottom one (1.5 s hysteresis);
  **docked + compact** at the top while the shop / build / Town Hall menu is open (only
  for steps that happen there: sell, buy, town, jobs, finish; other steps hide until the
  menu closes). Hidden under the pause menu. HUD messages and callouts move below a top
  bubble (`get_top_bubble_bottom()`).
- **Pointer** (`TutorialPointer`): a pulsing gold ring + bouncing arrow on a world point
  (off screen: an arrow at the edge pointing the way), or a glowing frame + arrow on a
  HUD widget (`HUD.get_part_rect(part)`) or a menu control.
- **Skip:** the bubble's SKIP TUTORIAL (mouse), or **SKIP TUTORIAL** in the pause menu
  (shown only while the tutorial runs; keyboard / pad focus). Sets `[tutorial] done = true`.
- **Remembered:** the reached step is saved (`[tutorial] step`), so a loaded day-1 save
  resumes; a night-1 save starts at "attack"; a day-2 save after night 1 starts at
  "town"; any later save never starts it.
- `Events.tutorial_step_changed(step, index, total)` (step `&""` when it ends),
  `Events.tutorial_finished(skipped)`.
- **Medal toasts wait** (`MedalToast.held`, a static in `medal_toast.gd`) while the
  current step is an instruction step (`quiet`), also during its "NICE!" gap; they come
  out in free time, dusk, "hold until dawn" and the last step.

## First-time hints (once per profile)
A blue hint card (`TutorialBubble` style `hint`, lightbulb), `ONB_HINT_SEC` on screen
(click to close), one at a time, `Events.first_hint_shown(id)`, remembered in
settings.cfg `[hints]`. They also run without the guided tutorial (Tutorial hints ON).
During the tutorial they wait for a non-instruction step (except the perk hint).

| id | when |
|---|---|
| jobs | villagers have day jobs and are working (polled, after `ONB_HINT_START_DELAY_SEC`) |
| gun | the first gun bought / equipped: aim, fire, R reload, 1-6 / Q (pad: RT, Y, RB) |
| blood_moon | a blood-moon night starts |
| perk | the first perk card offer (at the bottom, under the cards; closes on `perk_chosen`) |
| lot | within `ONB_LOT_HINT_DISTANCE` of an unlocked empty lot |
| wrecked | the first wrecked building |

## HUD reveal (`scenes/ui/hud/hud_reveal.gd`, child of the HUD)
Starts on `Events.hud_reveal_started` (the tutorial sends it). Parts not relevant yet
hide and pop in (scale pop + gold flash, wide bars slide up, cue `hud_reveal`) when they
first matter:

| part | controls | revealed by |
|---|---|---|
| flowers | flowers chip | first flowers |
| wood | wood chip | first log |
| weapon | weapon card + hotbar | a weapon bought / equipped, the attack step, night 1 |
| bars | Town Hall + his house HP | the dusk step, night 1, your Town Hall hurt |
| goals | daily goals | a goal done, day 2 |
| score | score panel + XP bar (ArcadeOverlay) | first level-up, day 2 |
| village | LV chip, villagers, helpers | first build / Town Hall upgrade, the town step |
| hint | the controls line at the bottom | when the tutorial ends |

Always visible: coins, the clock, your HP, the interact prompt. A part already relevant
when the reveal starts stays visible (loaded saves). The tutorial ending (or never
starting) emits `hud_reveal_requested(&"all")`: everything shows. The HUD's own rules
(population / helpers chips) go through `reveal.set_wanted(control, want)`.

## Less clutter
- **Banners:** one at a time. `HUD.show_banner()` queues (max `ONB_BANNER_QUEUE_MAX`,
  same title not twice, shorter hold while others wait). Other streams: emit
  `Events.banner_requested(title, subtitle, color)` instead of drawing their own.
- **Toasts:** at most `ONB_TOAST_MAX` on screen, the rest queue (`ONB_TOAST_QUEUE_MAX`);
  the same text within `ONB_TOAST_DEDUPE_SEC` bumps the one on screen; "X is under
  attack!" at most once per `ONB_ATTACK_ALERT_GLOBAL_SEC` overall.
- **Messages:** each stays at least `ONB_MESSAGE_MIN_SEC`, the next ones queue (max 3).
- **Callouts** (`callout_layer.gd`): while a menu is open or the game is paused only
  ko / troll / epic callouts show, smaller and see-through (`ONB_CALLOUT_MENU_*`); during
  a tutorial step at most `ONB_CALLOUT_TUTORIAL_MAX`, pushed below a top bubble.
- **Controls line** follows the device (keyboard vs pad text).

## Settings (`Onboarding`, `scenes/ui/tutorial/onboarding.gd`)
Autoload-free static helper over `user://settings.cfg` (keeps the other sections):
`[tutorial] enabled` ("Tutorial hints", default true), `done`, `step`; `[hints] <id>`.
Settings panel `_onb_rows()`: **TUTORIAL HINTS: ON/OFF** (emits
`Events.onboarding_setting_changed`; turning it off mid-tutorial stops it) and
**REPLAY TUTORIAL** (`Onboarding.reset_progress()`: done = false, hints forgotten; the
next new game starts it). Both are BouncyButtons (keyboard / pad focus).
Scripted (`-s`) runs: memory only unless a test sets `Onboarding.settings_path`
(64_onboarding uses `user://onb_test/settings.cfg` and deletes it).

## Tests / scripted runs
Off in scripted runs: `Tutorial.enabled_override` / `hints_override`: -1 auto (off when
scripted), 0 off, 1 on, 2 = the settings decide even when scripted. Call
`tutorial.restart()` after changing them. `force_step(id)`, `queue_hint(id)`,
`hold_clock = false` (the day-1 clock never waits) are there for tests / shot scripts
(`force_step` forgets what was done, so the step really shows).
With the tutorial off the HUD shows everything, so no older test sees a change.

## How to play (`scenes/ui/meta/how_to_play.gd`)
Four tabs (Q / E, LB / RB, click or focus a tab; caps follow the device):
BASICS (the old 4 cards), WIN THE FEUD (Final Night after `GameConfig.RUN_NIGHTS`
nights, read at runtime with a fallback of 10 so it compiles before RUN merges; three
strikes; grudge levels 0-10; legacy points), TWO PLAYERS (co-op buddy, versus = P2 is
the blue neighbor, join with A on a pad, Remote Play Together), CONTROLS (keyboard +
mouse and gamepad, from `Controls.PAD_LAYOUT`). Still `HowToPlay.create()`, node
"HowToPlay", "BackButton" = GOT IT!, Esc / B closes.

## Numbers (`GameConfig`, ONB section)
`ONB_DAY_HOLD_SEC` 25, `ONB_DAY_HOLD_MAX_SEC` 150, `ONB_DUSK_WARN_SEC` 14, `ONB_STEP_GAP_SEC` 1.4,
`ONB_DAWN_DELAY_SEC` 4, `ONB_INFO_STEP_SEC` 8, `ONB_WALK_DISTANCE` 170, `ONB_HINT_SEC` 7.5,
`ONB_HINT_START_DELAY_SEC` 5, `ONB_LOT_HINT_DISTANCE` 150, `ONB_TOAST_DEDUPE_SEC` 4,
`ONB_TOAST_MAX` 3, `ONB_TOAST_QUEUE_MAX` 4, `ONB_ATTACK_ALERT_GLOBAL_SEC` 3,
`ONB_MESSAGE_MIN_SEC` 1.4, `ONB_MESSAGE_QUEUE_MAX` 3, `ONB_BANNER_QUEUE_MAX` 3,
`ONB_CALLOUT_MENU_SCALE` / `_ALPHA` 0.55, `ONB_CALLOUT_TUTORIAL_MAX` 1, `ONB_REVEAL_POP_SEC` 0.5.
Cues (`audio.gd` CUE_SOUNDS, existing sounds): `tutorial_step` (card_flip),
`tutorial_done` (goal), `tutorial_hint` (shine), `hud_reveal` (score_pop).

## Merge notes (for the lead)
- New signals (ARCHITECTURE table): `tutorial_step_changed`, `tutorial_finished`,
  `first_hint_shown`, `hud_reveal_started`, `hud_reveal_requested`, `hud_part_revealed`,
  `banner_requested`, `onboarding_setting_changed`.
- RUN / VS banners ("FINAL NIGHT", "PLAYER 2: press A") should go through
  `Events.banner_requested` so they queue with DAY / NIGHT instead of overlapping.
- The tutorial touches other streams' knobs only through their public overrides:
  `RedVillage.jobs_enabled_override`, `FunDirector.auto_events`, `TimeManager.time_left`
  (day-1 clamp). If RUN's legacy "faster first day" shortens day 1, the hold still works.
- The guided tutorial stays off when `GameState.is_two_player()` at the start of a game
  (it follows player 1 only); first-time hints still show. A player 2 joining mid-tutorial
  does not stop it.
- PAD's glyphs could replace `TutorialBubble.make_cap()` (drawn caps; `pad` flag picks
  face buttons vs keyboard keys); `Controls.prompt()` names are used as-is.
- The how-to-play WIN page reads `RUN_NIGHTS` by name; if RUN names it differently,
  change `HowToPlay._run_nights()`.
- The pause menu got a `SkipTutorialButton` (hud.tscn) above SAVE & QUIT.
- Check the bubble on Steam Deck (1280x800): widths are 820 / 640 px at 1080p and scale
  with the canvas.
- `MedalToast.held` holds the toast inside `medal_toast.gd`; meta_overlay's queue (RUN)
  is untouched and simply waits behind the held toast.
