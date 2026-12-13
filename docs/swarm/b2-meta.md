# Stream B2: Meta (medals, menus, results)

Branch `swarm/b2-meta`. Everything here is new UI around the game: a medal
system with 40 medals and toasts, a medals screen, a Miniclip-style title
screen, a "how to play" page, a restyled pause menu and a results screen at
game over.

## What you see
- **Title screen**: bouncing logo (click it; it jumps), tagline, giant green
  **PLAY** button (or **CONTINUE** "Day N - X coins" when there is a save, with a
  smaller **NEW GAME** under it), then **MEDALS / HOW TO PLAY / QUIT**. A records
  plaque shows HIGH SCORE, BEST LEVEL, BEST DAY (read from
  `user://arcade_records.json`, written by B1; "---" when missing or broken) and
  the medal count. Golden-hour sky, the two houses, the rivals bobbing with a
  pulsing **VS** between them, fireflies, logo sparkles. Buttons pop in one after
  another, wobble on hover, squash on press, PLAY breathes. Menu music `&"menu"`.
- **Medal toast** ("MEDAL GET!"): bottom-right, above the XP bar strip. Metal
  badge spins in with a flash and sparkles, tier + points, name, description, a
  shine sweeps across. Queued; holds 3.6 s, 2.2 s when more are waiting, 1.3 s
  when 3+ are waiting.
- **Medals screen**: header with completion % bar, medal points (bronze 5, silver
  10, gold 25, platinum 50), tier counts; a 5-column grid of 40 cards. Locked =
  dark badge with a padlock (secret = "?" badge, name "???" and a hint). Counted
  medals show a progress bar + "x/y". Unlocked show the date. Esc / BACK closes.
- **How to play**: four animated illustrated cards (farm by day, fight by night,
  upgrade, arcade: score/combos/medals), how you lose, keycaps for every
  control. Esc / GOT IT! closes.
- **Pause menu** (Esc in game): dim backdrop, PAUSED, a stats line (Day/Night N -
  Score - Level - Medals x/40), a rotating tip, RESUME, MEDALS, HOW TO PLAY,
  SAVE & QUIT TO TITLE. Medals / How to play open on CanvasLayer 7 over the menu.
- **Results screen** (game over): dim + rotating sunburst + confetti, a wobbling
  GAME OVER, a troll stamp (PROBLEM? / U MAD? / OWNED! ...), the reason, then an
  animated tally (day, nights survived, knockouts, best combo, level, perks,
  then the SCORE rolls up with coin ticks). HIGH SCORE box with a **NEW HIGH
  SCORE!** ribbon, the medals earned this run, "Medals: x / 40", and a **SO CLOSE!**
  block with the 2 nearest locked medals (progress bars) to pull you back in.
  Buttons: **PLAY AGAIN** (loads the last save; "Fresh start" if none), **NEW
  GAME**, **TITLE**. Any key/click skips the tally.

## How it works
- `Medals` autoload (`scripts/autoload/medals.gd`): keeps `unlock(id)`,
  `is_unlocked(id)`, `persist`. Lifetime counters (`stats`) and unlocks live in
  ONE global file `user://medals.json` (`{"version", "unlocked": {id: unix time},
  "stats": {...}}`), separate from the save game (no SAVE_VERSION bump needed).
  Written at most every 12 s when dirty, on unlock, on game over, on quit.
  `persist = false` -> never reads/writes disk (tests).
  - `bump(key, n)` adds to a counter, `record_best(key, v)` keeps a maximum;
    either checks the medals that use that stat (`MedalCatalog` `stat`/`target`).
  - `get_progress(id) -> Vector2i`, `get_closest(n)`, `get_unlocked_count()`,
    `get_completion()`, `get_points()`, `get_tier_counts()`, `read_records()`
    (B1's arcade records file, tolerant), `reset_all()`, `flush()`.
  - `completionist` unlocks when all the others are.
- Medal list: `data/medals/medal_catalog.gd` (`class_name MedalCatalog`), one
  medal per line. Badge art: `tools/make_medal_art.py` (numpy + PIL, ~6 s)
  reads the catalog and renders `assets/sprites/ui/medals/<tier>_<icon>.png`
  (192 px, pre-lit "3D" metal: bronze plain rim, silver milled, gold scalloped,
  platinum star plate; enamel centre + embossed icon). Rerun it after adding a
  medal with a new tier/icon pair (`--sheet out.png` makes a contact sheet).
- `MetaOverlay` (`scenes/ui/meta/meta_overlay.tscn`, CanvasLayer 6, process
  always): toasts + results. Groups `meta_overlay`, `results_screen_host`.
  On `Events.game_over` it waits for `Events.game_results_ready(results)` (B1)
  up to 0.45 s, then shows the results with a fallback built from
  Arcade/GameState/Progress + its own run counters. If B1's dictionary arrives
  later, the screen updates. All keys are optional (`ResultsScreen.read_int`
  accepts int/float/string/array(size)/bool).
- HUD (`hud.gd/.tscn`, pause + game-over parts only): if a `results_screen_host`
  exists, the old GameOverPanel stays hidden (its nodes, unique names and
  functions are untouched and still work without the overlay, e.g. scenes
  without MetaOverlay). The tree is still paused at game over as before.
- Shared UI bits in `scenes/ui/meta/`: `BouncyButton` (hover wobble, press
  squash, breathing, gloss, subtitle), `MetaStyle` (palette, fonts, button and
  panel styles), `MedalBadge`, `MedalToast`, `MedalsScreen.create()`,
  `HowToPlay.create()`, `ResultsScreen`.

## Medals (40)
| id | name | tier | how | stat |
|---|---|---|---|---|
| `first_harvest` | Green Thumb | bronze | Harvest your first flower | flowers 1 |
| `flowers_100` | Flower Power | silver | Harvest 100 flowers | flowers 100 |
| `flowers_1000` | Petal to the Metal | gold | Harvest 1,000 flowers | flowers 1000 |
| `golden_10` | Midas Shroom | silver | 10 golden flowers | golden 10 |
| `wood_100` | Lumbershroom | bronze | Chop 100 wood | wood 100 |
| `coins_1000` | Scrooge McShroom | silver | Hold 1,000 coins | most_coins 1000 |
| `sweep` | Overachiever | bronze | All daily goals in a day | sweeps 1 |
| `first_ko` | BONK! | bronze | Knock out an enemy | kos 1 |
| `kos_25` | Bruiser | silver | 25 KOs | kos 25 |
| `kos_100` | Shroom Destroyer | gold | 100 KOs | kos 100 |
| `combo_10/25/50` | Combo Starter / Combo Breaker / C-C-C-COMBO! | bronze/silver/gold | combo | best_combo |
| `dodge_25` | Can't Touch This | silver | 25 dodges | dodges 25 |
| `raid` | Home Wrecker | silver | Flatten his house | raids 1 |
| `boss` | MEGA BRUISED | gold | Defeat MEGA BLUE | bosses 1 |
| `flawless` | Flawless Night | gold | No damage to you or your house all night | flawless_nights 1 |
| `all_weapons` | Armed to the Caps | silver | Own every weapon | weapon_kinds = all |
| `night_3/5/10/20` | Night Owl / Insomniac / Unflattenable / Eternal Spore | bronze/silver/gold/platinum | nights survived in a game | best_night |
| `blood_moon` | Once in a Blood Moon | silver | Survive a blood moon | blood_moons 1 |
| `level_5/10/20` | Getting Spore-ious / Spore Lord / Mycelium Master | bronze/silver/gold | level | best_level |
| `perks_5` | Perk Hoarder | silver | 5 perks in a game | best_perks 5 |
| `score_10k` | High Roller | gold | 10,000 score | best_score |
| `score_50k` | Arcade Legend | platinum | 50,000 score | best_score |
| `helpers_3` | Middle Management | bronze | 3 helpers | most_helpers 3 |
| `build_all` | Town Planner | gold | Every village building kind | building_kinds = all |
| `trolled` (secret) | Problem? | bronze | Get knocked out | knocked_out 1 |
| `u_mad` (secret) | U Mad? | silver | Knocked out 10 times | knocked_out 10 |
| `rage_quit` (secret) | Rage Quit | bronze | Save & quit mid-night | rage_quits 1 |
| `logo_masher` (secret) | Button Masher | bronze | Poke the title logo 10x | logo_pokes 10 |
| `any_percent` (secret) | Speedrun Any% | bronze | Lose your house before night 3 | early_losses 1 |
| `thief` (secret) | Five-Finger Discount | silver | Steal 50 of his flowers | stolen 50 |
| `pacifist` (secret) | Conscientious Objector | bronze | Survive a night without landing a hit | pacifist_nights 1 |
| `window_shopper` (secret) | Just Looking | bronze | Visit the shop 25 times | shop_visits 25 |
| `completionist` | Fungus Maximus | platinum | Every other medal | - |

Signals listened to: `progress_made` (harvest/golden/wood/steal),
`enemy_knocked_out`, `boss_defeated` (a boss KO arriving on both counts once),
`player_knocked_out`, `player_dodged`, `player_hurt`, `player_hit_landed`,
`house_destroyed`, `house_health_changed`, `day_started`, `night_started`
(both ignore `TimeManager.resuming` re-emits for night results), `combo_changed`,
`goals_swept`, `level_up`, `perk_chosen`, `score_changed`, `coins_changed`,
`building_built`, `helper_hired`, `weapon_purchased`, `open_shop_requested`,
`game_over`. Emits `medal_unlocked(id)`.

## Files
New: `data/medals/medal_catalog.gd`, `scenes/ui/meta/{bouncy_button,how_to_play,
medal_badge,medal_toast,medals_screen,meta_style,results_screen}.gd` (+ `.uid`),
`assets/sprites/ui/medals/*.png` (40, + `.import`), `tools/make_medal_art.py`,
`tests/sections/60_meta.gd`, `tests/shots/b2_meta.gd`, this file.
Changed: `scripts/autoload/medals.gd` (stub filled in, contract kept),
`scenes/ui/meta/meta_overlay.gd` (stub filled in), `scenes/ui/title_screen/
{title_screen.gd,title_screen.tscn,title_logo.gd}`, `scenes/ui/hud/{hud.gd,hud.tscn}`
(pause + game-over parts only).
Not touched: `events.gd` (no new signals), `game_config.gd`, `project.godot`,
save format.

## Tests
`tests/sections/60_meta.gd`: catalog sanity (>= 30 medals, unique ids, all 4
tiers, art exists, >= 5 secrets), persistence off, unlocks from events (once
only), counters/progress, nights (flawless/pacifist broken by hurt/hit, blood
moon), toasts queue one after another, pause menu (MEDALS opens the grid),
results fallback + late B1 results replace it, a real game over (old panel
hidden, results visible, run medals listed), rage quit -> title, title records
(missing / valid / broken file), secret cards show ???, HOW TO PLAY, logo
poking. Screenshots: `tests/shots/b2_meta.gd`.

## For the lead when merging
1. **ARCHITECTURE.md**: canvas layer 7 = pause-menu popups (medals / how to play
   opened from the HUD); groups `meta_overlay`, `results_screen_host`; medal file
   `user://medals.json` (global, not in the save); `Medals` API above.
2. **B1**: emit `Events.game_results_ready(results)` at game over (before or
   after `game_over`, any order works; after 0.45 s the fallback shows and is then
   replaced). Keys used: score, high_score, new_high_score, level, day,
   nights_survived, kos, best_combo, perks (int or Array). B1 writes
   `user://arcade_records.json` {"high_score","best_level","best_day"}; the title
   only reads it. `perks_5` reads `Arcade.perks.size()` on `perk_chosen`;
   `score_*` uses `score_changed`; `level_*` uses `level_up`.
3. **B3**: `boss` medal counts `boss_defeated` or `enemy_knocked_out(kind &"boss")`
   (either or both). Dodge medal uses `player_dodged`.
4. **B4**: play a sound on `Events.medal_unlocked` (the toast is silent on
   purpose) and provide `assets/audio/music/menu.wav` (title calls
   `Audio.play_music(&"menu")`; until then only a "Missing sound" warning).
   The results tally uses existing sounds (`coin`, `star`, `hit`, `sweep`).
5. `tests/screenshot_tour.gd` doesn't set `Medals.persist = false`; the smoke
   test does. `tools/run_checks.sh` boots the real game, which writes a real
   `user://medals.json` (as the game should).
6. The title shows `v` + `application/config/version` (still 0.5.0 in
   project.godot): bump it for v0.6.
7. The title rivals still use the old character sprites; swap in A1's HD art
   (`%Hero`, `%Villain` TextureRects in `title_screen.tscn`) once merged.
8. HUD `_toggle_pause()` now ignores Esc while something else paused the tree
   (B1 perk cards), and the old GameOverPanel only shows when there is no
   MetaOverlay.
9. CHANGELOG/DEVLOG lines: "Medals (40, toasts, medals screen), new title
   screen, how to play, pause menu, results screen."
