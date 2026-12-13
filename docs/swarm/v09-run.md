# v0.9 RUN stream: a run with an ending, legacy unlocks, grudge levels

Brief: `docs/swarm/BRIEF_v09.md`, section "RUN". Test section `tests/sections/30_run.gd`
(`SMOKE_ONLY=30_run`), shots `tests/shots/v09_run.gd`.

## What it does

- **A run has an ending.** A run lasts `GameConfig.RUN_NIGHTS` = **12** nights.
  - **Final Night** = night 12: `GameState.is_final_night()` makes `is_blood_moon_night()`
    true, so MEGA BLUE, blood-moon waves, coins x2, music, sky all just work, plus
    `RUN_FINAL_EXTRA_WAVES` = 1 more raid wave. See its dawn with the Town Hall standing:
    **"HE MOVED OUT!"** (`won_by = final_night`).
  - **Three strikes**: his house flattened on `RUN_STRIKES_TO_WIN` = 3 *different* nights
    wins early (`won_by = strikes`). One strike per night (a rebuilt house flattened again the
    same night doesn't count twice).
  - **Lose**: your Town Hall falls (Main's `game_over`, unchanged).
  - After a win: victory results (confetti, title "HE MOVED OUT!", stamp "FEUD WON!" /
    "3 STRIKES!", legacy points, "GRUDGE N UNLOCKED!"), buttons **KEEP PLAYING** (endless:
    same village, more nights, nothing more to win; a later game over shows the normal
    results), **NEW RUN** (title + new-run panel), **TITLE**.
- **Why 12 nights**: a day + night is 70 + 50 s = 2 min of game clock, so 12 nights = 24 min
  of clock. The shop / build / town menus and perk cards pause the clock (measured feel:
  +20-25 %), so a NORMAL run is **~28-32 min**, inside the 25-40 min target. With
  `BLOOD_MOON_EVERY` = 5 the blood moons on nights 5 and 10 are the mid-run exams and night
  12 the finale (night 12 isn't a natural blood moon, so the finale is clearly "extra").
  The brief said "about 10": 10 nights = ~24 min, a bit short once the early nights get
  faster with experience, and night 10 would already be a natural blood moon.
- **Run badge** (`scenes/run/run_badge.gd`, Main/Run's own CanvasLayer 3, top-centre under
  the day clock; slides down under the HUD's wave badge at night): "NIGHT 4 / 12", a grudge
  pill ("G3"), three strike houses (crossed out red when struck, flash on a strike),
  "FINAL NIGHT TONIGHT!" on the last day, a big centred "FINAL NIGHT - Survive till dawn!"
  warning at dusk (3 s, `RUN_FINAL_WARNING_SEC`) that settles into the badge,
  "ENDLESS - NIGHT 14" after the win.
- **Legacy** (meta progression, `Legacy` autoload, `user://legacy.json`): every run pays
  legacy points, spent on the title's **LEGACY** screen on **15 unlocks**.
  - Points = nights survived x 2 + your KOs / 10 + strikes x 3 + MEGA BLUEs beaten x 5 +
    a win: 20 + 10 x grudge level; all x the difficulty's reward multiplier (EASY 0.8 ..
    BRUTAL 1.5), rounded. A loss on night 6 pays ~12-15, a grudge-0 win ~50-60, a grudge-5
    win ~110-120. Paid by Main/Run: at the win (everything incl. the win bonus) and at the
    game over (only what wasn't paid yet: endless nights). `run_legacy_paid` is saved
    and patched into the save file right away (`SaveManager.patch_run()`), so PLAY AGAIN
    (reload the dawn save) can never pay the same nights twice.
  - Unlocks (`GameConfig.LEGACY_UNLOCKS`; id, cost, kind, value):
    | id | cost | kind | effect |
    |---|---|---|---|
    | nest_egg | 10 | start | +40 start coins |
    | woodpile | 10 | start | +20 start wood |
    | scavenger | 12 | stat | supply crates x1.3 coins (`crate_coins` state mod) |
    | quick_feet | 15 | stat | move speed x1.08 |
    | thick_cap | 15 | stat | +20 max HP |
    | fertile_soil | 18 | stat | growth x1.15 |
    | sidearm | 20 | start | a pistol, equipped |
    | sturdy_hall | 22 | rule | Town Hall +60 HP |
    | town_charter | 25 | rule | the run's first Town Hall upgrade costs half |
    | free_home | 30 | start | a Mushroom Home on `VillageSite4` |
    | lucky_start | 35 | start | a perk card pick at the start |
    | head_start | 60 | start | Town Hall level 2 |
    | cap_gold | 20 | cosmetic | golden cap (one cap colour at a time) |
    | cap_purple | 20 | cosmetic | purple cap |
    | fireworks | 12 | cosmetic | fireworks over the Town Hall at every dawn |
  - A new run takes a **snapshot** of the owned gameplay unlocks (`GameState.run_legacy`,
    saved with the run). Cosmetics are looks only and read live (`Legacy.is_cosmetic_on()`),
    switchable ON/OFF on their card.
- **Grudge levels 0..10** (`GameConfig.GRUDGE_LEVELS`, cumulative: level N = modifiers 1..N):
  1 Thick Skulls (enemy HP x1.15), 2 Armed and Dangerous (his blaster from night 1),
  3 Flower Glut (flowers -1 coin), 4 Reinforcements (+1 wave a night), 5 Hard Hitters
  (enemy damage x1.15), 6 Stingy Neighbor (KO coins x0.75), 7 Angry Mobs (waves x1.2),
  8 MEGA MEGA BLUE (boss HP x1.35, damage x1.2), 9 Thin Walls (Town Hall HP x0.8),
  10 Blood Feud (a blood moon every 3rd night). Winning at N unlocks N+1
  (`Legacy.grudge_unlocked`). Difficulty (EASY..BRUTAL) stays the accessibility setting; the
  grudge level is saved with the run.
- **New-run panel** (`scenes/ui/legacy/new_run_panel.gd`): title PLAY (no save) / NEW GAME,
  and the results screen's NEW GAME / NEW RUN. Grudge -/+ (stops at the highest unlocked
  level, lists the active rules, says what the next level is), PLAYERS: SOLO / CO-OP /
  VERSUS (`GameState.set_session_mode()`), the legacy bonuses that apply, BACK / START.
  START: `Legacy.remember_grudge()`, `set_session_mode()`, `GameState.prepare_run(grudge,
  Legacy.get_run_unlocks())`, then the title does the usual reset + fade to Main.
- **Title**: LEGACY button (shows your points) next to NEW GAME, CONTINUE's second line
  "Night 4 / 12 - grudge 3 - 230 coins" (or "Endless - day 15"), the tagline from
  `GameConfig.GAME_TAGLINE`, the NEW! sticker says "WIN THE FEUD!", a DEMO ribbon when
  `OS.has_feature("demo")` (or the static `demo_override` of title_screen.gd).
- **Results screen**: the meme taunts are gone ("GET OFF MY LAWN!", "SOD OFF!", "HOME
  WRECKED!", "MY LAWN NOW!", "BETTER LUCK NEXT HARVEST", "NICE TRY, NEIGHBOR", "SPLAT!"),
  "None this time. Next run!", a Strikes row, the LEGACY box on both variants.
- **Medals** (appended, ids are save keys): feud_won, final_night, three_strikes, wins_5,
  grudge_3, grudge_6, grudge_10, legacy_5, so_close (secret). They reuse existing medal art
  pairs (no new PNGs).
- **Sounds** (existing files only, `audio.gd` CUE_SOUNDS "v0.9 [RUN] cues"): `run_strike`
  (stamp), `run_victory` (waves_victory), `run_final_night` (callout_epic), `run_firework`
  (explosion_small, world), `legacy_unlock` (highscore).

## Files

- New: `scripts/autoload/legacy.gd` (filled the stub), `scenes/run/run_director.gd` (filled
  the stub), `scenes/run/run_badge.gd`, `scenes/run/dawn_fireworks.gd`,
  `scenes/run/cap_paint.gdshader`, `scenes/ui/legacy/new_run_panel.gd`,
  `scenes/ui/legacy/legacy_screen.gd`, `tests/sections/30_run.gd`, `tests/shots/v09_run.gd`.
- Changed: `scenes/ui/title_screen/title_screen.gd/.tscn` (SubRow with NEW GAME + LEGACY),
  `scenes/ui/meta/results_screen.gd`, `scenes/ui/meta/meta_overlay.gd`,
  `scripts/autoload/save_manager.gd`, `data/medals/medal_catalog.gd` (append),
  markers in `data/game_config.gd`, `scripts/autoload/game_state.gd`,
  `scripts/autoload/events.gd`, `scripts/autoload/audio.gd`.
- `scenes/main/main.gd` is NOT changed: the game over stays Main's; Main/Run listens to
  `Events.game_over` for the legacy payout.

## GameState hooks (outside the RUN marker, each commented "v0.9 [RUN]")

All neutral at grudge 0 with no legacy unlocks (tests check it):

| getter | hook |
|---|---|
| `reset()` | `_reset_run()` after the weapons, before `reset_villager_jobs()` |
| `is_blood_moon_night(night)` | `night % get_blood_moon_every() == 0 or is_final_night(night)` |
| `_enemy_hp_multiplier()` | x `get_grudge_enemy_hp_mult()` |
| `_enemy_damage_multiplier()` | x `get_grudge_enemy_damage_mult()` |
| `_ko_reward(base)` | x `get_grudge_ko_mult()` |
| `get_boss_max_hp()` | x `get_grudge_boss_hp_mult()` (enemy HP x MEGA MEGA BLUE) |
| `get_boss_move_damage(base)` | x `get_grudge_boss_damage_mult()` |
| `get_neighbor_gun_from_night()` | `get_grudge_neighbor_gun_night(...)` |
| `get_flower_price()` | `maxi(1, ... - get_grudge_flower_price_cut())` |
| `get_wave_count(night)` | `+ get_run_extra_waves(night)` (after the WAVES_MAX cap) |
| `get_wave_size(...)` | `size *= get_run_wave_size_mult()` before the clamp |
| `get_red_house_max_hp()` | `get_run_town_hall_hp(...)` (Sturdy Town Hall, Thin Walls) |
| `get_village_upgrade_cost()` | `get_run_village_cost(...)` (Town Charter) |

The "stat" unlocks are Arcade state mods (`Arcade.set_state_mods(&"legacy", ...)`, applied
by `GameState.apply_run_start()` from Main/Run's `_ready`, since `Arcade.reset()` clears
them): they enter the existing `Arcade.modify()` calls in `get_player_speed()`,
`get_growth_multiplier()`, max HP and crate coins.

## Signals (add to ARCHITECTURE's table)

| signal | from | to |
|---|---|---|
| `run_changed` | GameState (reset, strike, win, endless, load) | RunBadge |
| `run_strike(strikes, night)` | GameState.add_run_strike() | RunBadge (flash) |
| `run_won(how)` | Main/Run (after RUN_VICTORY_DELAY_SEC, tree paused) | MetaOverlay (victory results) |
| `run_endless_started` | GameState.start_endless() (KEEP PLAYING) | (free for HUD/Audio) |
| `legacy_changed(points)` | Legacy | title LEGACY button |

## Save v9 (`SaveManager`, `GameConfig.SAVE_VERSION = 9`)

New top-level section `"run"`: `grudge`, `nights` (the run's length), `strikes`,
`strike_nights`, `won`, `won_by`, `endless`, `legacy` (the unlock snapshot), `bosses`,
`legacy_paid`. Migration v8 -> v9: grudge 0, no strikes, no legacy, not won, `nights =
max(RUN_NIGHTS, day reached - 1 + RUN_MIGRATION_MIN_NIGHTS_LEFT)` (an old save already past
night 12 still has its Final Night ahead). `peek_save()` also returns `grudge`, `nights`,
`won` (title CONTINUE line). `patch_run(keys)` rewrites the run section of the existing file
(win / payout). A run saved at its victory dawn loads as endless.
`settings.cfg` untouched; `user://legacy.json`:
`{"version": 1, "points", "earned_total", "unlocked": [ids], "cosmetics_off": [ids],
"grudge_unlocked", "best_grudge_won", "runs", "wins", "last_grudge"}`. Scripted runs never
read or write it (`Legacy.persist = false`, like `Arcade.persist`).

## Shots (`tests/shots/v09_run.gd`)

`v09_run_01_title` (LEGACY button, DEMO ribbon, sticker), `_02_new_run_panel`,
`_03_legacy_screen`, `_04_badge_day` (grudge pill, golden cap), `_05_strike_two`,
`_05b_badge_night_strikes`, `_06_final_day`, `_07_final_night_warning`,
`_08_final_night_badge` (MEGA BLUE arrives), `_09_dawn_fireworks`, `_10_victory_intro`,
`_11_victory_results`, `_12_endless_badge`, `_13_loss_results`. On a busy machine the
script takes 20+ minutes (llvmpipe): run it alone.

## Tests / neutrality

- `GameState.prepare_run()` is consumed ONCE by the next `reset()`, then cleared: every
  `t.new_game()` is a grudge-0 run without legacy, so all older sections play the plain game.
- `Legacy` in tests starts at 0 points / nothing unlocked / grudge 0 only; `30_run` resets it
  at the end. Game overs in other sections still pay points into the in-memory Legacy
  (harmless: unlocks only apply through `prepare_run()`).
- Existing expectations kept: `get_wave_count(1) == WAVES_BASE`, `get_wave_count(99) ==
  WAVES_MAX` (the Final Night bonus is exact `night == run_nights`), results screen keys,
  `PlayAgainButton`, fallback results, medal art for every medal.

## Merge notes

- **ONB (HUD)**: the HUD's "BLOOD MOON" banner also fires on the Final Night (it IS a blood
  moon). Suggest a "FINAL NIGHT" banner variant: `GameState.is_final_night(night)`. The HUD
  tip that says "a blood moon every 5 nights" should use `GameState.get_blood_moon_every()`
  (Blood Feud = 3). How-to-play text: run goal (12 nights or 3 strikes), grudge, legacy.
- **VS**: the new-run panel only calls `GameState.set_session_mode()`; joining is yours.
  Results dicts carry `session_mode`. The VS results can read `victory` / `won_by`.
- **SHIP**: `Playtest` can log `GameState.run_grudge`, `run_strikes`, `run_won_by`. The demo
  gate (dawn after night 3) comes long before the Final Night, no conflict. The title's DEMO
  ribbon is RUN's (`_add_demo_ribbon()`).
- **PAD**: new screens grab focus on open, Esc/B (`ui_cancel` / `pause`) closes, every card
  / button is a focusable Button; the results screen focuses KEEP PLAYING on a win.
- **ID**: medal names in my appended entries are feud-flavoured already; results taunts done.
- Not done (need files RUN doesn't own): "+1 perk choice" (needs a choice-count hook in
  `arcade.gd`), "fewer dawn repairs" grudge (house.gd uses the constant directly), "a faster
  MEGA BLUE" (speed lives in `boss_brain.gd`; RUN's level 8 is HP + damage instead),
  "faster first day" (TimeManager).
- The cap paint is a ShaderMaterial on the player's `Sprite2D` (recolours strongly saturated
  red; note a canvas_item fragment's COLOR already holds the texture, so the shader keeps the
  vertex tint in a varying); the KO ragdoll / afterimage copies don't take it.
- The FINAL NIGHT warning grows at 70 % of the screen height because the HUD's dusk banner
  ("BLOOD MOON" + subtitle) owns the upper middle at the same moment.
- Results screen layout: the LEGACY box sits beside HIGH SCORE (the breakdown is its
  tooltip); the victory hides "SO CLOSE!" to make room for its medals. PAD: the results
  buttons are still ResultsScreen's own (`KeepPlayingButton`, `PlayAgainButton`,
  `NewGameButton`, `TitleButton`).
- For the lead's docs: ARCHITECTURE (Main/Run, Legacy autoload, signals above),
  SAVE_SYSTEM (v9 "run" + legacy.json), CHANGELOG/DEVLOG, CLAUDE.md status line
  ("v0.9: runs end: 12 nights / 3 strikes, legacy unlocks, grudge 0..10, save v9").
