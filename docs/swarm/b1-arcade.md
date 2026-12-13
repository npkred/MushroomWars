# v0.6 stream B1: Arcade (score, multiplier, XP, perks, callouts, high score)

The arcade layer on top of the farm/fight loop: every good thing you do scores
points times a multiplier you have to keep hot, XP fills levels, each level-up
stops the game for a "LEVEL UP!" pick of 3 perk cards (37 perks, 4 rarities,
20 with special effects), big meme callouts punctuate the fight, and a global
high score keeps you coming back.

## How it works

### Score (`Arcade`, `scripts/autoload/arcade.gd`)
Gameplay only reports what happened on the `Events` bus. The Arcade turns it into
score (x multiplier x `score_gain` perks), XP and callouts:

| Event | Score | XP | Heat (multiplier) |
|---|---|---|---|
| `player_hit_landed` | damage x 5 (crit x2) | 2 (+2 crit) | +0.1 (crit +0.25) |
| `enemy_knocked_out` (yours) | neighbor 1000, minion 400, boss 10000 | 40 / 20 / 300 | +1 / +0.5 / +3 |
| same, not yours (no hit from you in the last 4 s) | 25% "assist" | - | - |
| multi-KO (KOs within 3 s) | +500 per extra KO | - | +0.5 |
| `combo_changed` every 5 hits | 100 x (combo/5) | - | +0.4 |
| `house_destroyed` (blue) = raid | 2500 | 80 | +1.5 |
| `progress_made` plant / water / harvest / wood | 10 / 5 / 15 per flower / 10 per piece | 4 / 3 / 3 / 2 | +0.05 |
| `progress_made` golden / steal / sell / dodge | 250 / 30 per flower / 5 per coin / 60 | 25 / 4 / coins÷3 / 6 | +0.5 / +0.1 / +0.3 / +0.3 |
| `goal_completed` / `goals_swept` | 500 / 2000 | 30 / 75 | +0.5 |
| `night_report_ready` | 750 per star (+1500 for 3 stars) | 12 per star | - |
| `boss_defeated` / `powerup_collected` | 5000 / 200 | 150 / 8 | - |
| 15 s fighting at night without getting hurt ("UNTOUCHABLE!") | 300 | - | +0.5 |

Farm work counts as yours when the player is busy with that action (checked at
the end of the frame, because CropSpot reports before `play_action()`) or when a
perk did it (`credit_next_action(pos)`). Helpers' farm work scores 50%, no XP,
no pop. All numbers: `GameConfig`, section `[B1 ARCADE]`.

### Multiplier x1..x8
Heat from the table above (x `mult_gain` perks). After `MULT_IDLE_SEC` (4 s)
without heat it drains (faster when high). Getting hurt keeps only half the
bonus (`MULT_HURT_KEEP`), getting knocked out resets it to x1. Passing x3 / x5 /
x8 shouts ON FIRE! / UNSTOPPABLE! / GODLIKE!. `get_multiplier_hold()` (1..0)
drives the countdown ring around the badge.

### XP, level-ups, perk cards
`XP_BASE * XP_GROWTH^(level-1)` per level (unchanged core numbers). A level-up
shouts "LEVEL UP!" and (if `offer_perks` and not `paused`) adds a pending pick;
the Arcade rolls `get_choice_count()` (3, Lucky Clover 4) different perks,
weighted by rarity (`PERK_RARITY_WEIGHT` + `_PER_LEVEL`, maxed perks skipped)
and emits `perk_choice_requested(ids)`. The overlay pauses the tree, shows the
cards, and calls `Arcade.choose_perk(id)`. Several level-ups queue
(`pending_perks`); the next card set comes after the pick. Offers wait while
the tree is paused (menus) or the game is over. Everything maxed: +3000 points
"MAXED OUT!".

### Perks (`data/perks/perk_catalog.gd`, effects in `data/perks/perk_effects.gd`)
37 perks: 15 common, 12 rare, 7 epic, 3 legendary. Fields: id, name, text,
rarity, max (stacks), icon, mods `{stat: [add, mult]}`, special.
Stat perks go through `Arcade.modify()` (the existing contract) plus three
arcade stats the Arcade applies itself: `score_gain`, `xp_gain`, `mult_gain`
(`Arcade.ARCADE_STATS`). Special ones (`PerkEffects`, a child node of Arcade,
pure Events listener, no gameplay script edited):
kaboom_spores (KO explodes: damage + fling, chains), zap_cap (hit sparks to the
nearest other enemy), spore_lord (15% of hits blast), vampire_cap (lifesteal),
cha_ching (crits drop coins + `coin_burst`), spiky_cap (thorns), rolling_thunder
(rolls hit), rage_quit (KO nukes around you, keeps multiplier), snack_break
(KOs heal), adrenaline (dodge -> 3 s buff), berserker (state mods below 40% HP via
`Arcade.set_state_mods`), green_thumb, sprinkler_hat (auto-water aura),
haggler, lumberjack, piggy_bank (dawn interest); plot_armor, hype_man, clout,
lucky_clover are rules inside the Arcade. Perk damage goes through
`Combat.try_hit()` (night only, enemies only) so it scores, combos and shows
numbers; perk hits never trigger more perk hits (no loops), KO blasts may chain.
Test ids `thicc_stem`, `angry_spores`, `zoomies` are unchanged.

### Callouts
`Arcade.shout(text, style, small=false) -> bool` emits `Events.callout`,
rate-limited: within `CALLOUT_GAP_SEC` only a more important style gets through
(hit < crit < ko = troll < epic); small chatter (crits, dodges) at most every
3 s. Texts: CRIT/SPLAT/BONK..., OWNED!/GET REKT!/U MAD?/PROBLEM?/SIT DOWN!,
DOUBLE KO! ... MUSHROOM MASSACRE!, RAIDED!/TROLOLO!, EPIC FAIL/WASTED, BLING!,
FLAWLESS!, PERFECT NIGHT!, BOSS DOWN!, EPIC WIN!, NEW HIGH SCORE!, KABOOM!,
BERSERK!, RAGE QUIT!!. `reset_callout_limit()` lets the next one through.

### High score + results
Global records in `user://arcade_records.json` = exactly
`{"high_score", "best_level", "best_day"}` (`Arcade.records`), loaded at start,
written at dawn (not when resuming), on `game_saved`, on window close and at
game over. Never touched when `persist` is false. `Events.game_over` ->
`Events.game_results_ready(results)` with `score, high_score, new_high_score
(bool), level, day, nights_survived, kos, best_combo, best_multiplier, perks`
(also `Arcade.get_results()`). Passing the previous record mid-run shouts
"NEW HIGH SCORE!" once.

### Overlay (`scenes/ui/arcade/`, CanvasLayer 4, process ALWAYS, real-time animation)
- `score_panel.gd`: top-right under the health bars (x1540-1900, y170-330):
  rolling score, multiplier badge in heat colours (spiky burst from x2, hold
  ring that blinks red while draining, "-x1.5" drop when hurt), BEST / NEW BEST!,
  "+1,250 KO" ticker.
- `xp_bar.gd`: 12 px bar on the bottom edge (y1064-1076), purple with ticks and
  a glowing tip, "+40 XP" floats, "62 / 135 XP", star-rim level badge in the
  bottom-right corner (rays on level-up). Clear of the prompt pill and controls hint.
- `score_pops.gd`: "+1,000" pinned to the world spot (follows the camera), style
  per reason, same-reason pops merge.
- `callout_layer.gd`: comic callouts at top-centre (y~315): slam-in, jagged
  burst, double outline, shake; styles hit/crit/ko/troll/epic; max 3 on screen.
- `perk_cards.gd`: the LEVEL UP! screen (dim + turning sunburst, title slam,
  "+2 MORE!" sticker when picks are queued); cards fly in, hover lift, rarity
  glow/pill/rays/sparkles, stack pips + NEW!/OWNED n/m; pick with the mouse or
  1/2/3(/4); arrows/A-D + Enter/Space/E once you used the keyboard to highlight
  (so mashing Space mid-fight never picks); 0.5 s input lock; eats Esc while
  open. Only unpauses what it paused.
- `perk_icon.gd` (`class_name PerkIcon`): 37 vector icons, reusable anywhere
  (`PerkIcon.new(); icon = perk.icon`), e.g. by B2's results screen.

## Files
- `scripts/autoload/arcade.gd` (contract API kept; lots added)
- `data/perks/perk_catalog.gd`, `data/perks/perk_effects.gd` (new)
- `scenes/ui/arcade/arcade_overlay.gd` (tscn unchanged), new `score_panel.gd`,
  `xp_bar.gd`, `score_pops.gd`, `callout_layer.gd`, `perk_cards.gd`, `perk_icon.gd`
- `data/game_config.gd`: only below `# --- v0.6 [B1 ARCADE]`
- `tests/sections/50_arcade.gd` (73 checks), `tests/shots/b1_arcade.gd`
- No `events.gd`, `game_state.gd`, `player.gd`, `project.godot` or test-runner edits.

## New API (beyond the contract)
`persist`, `offer_perks` (both auto-false when a `-s` script drives the game),
`records`, `kos`, `best_multiplier`, `pending_perks`, `current_offer`,
`record_at_start`, `get_results()`, `save_records()`, `shout()`,
`reset_callout_limit()`, `credit(enemy)`, `credit_next_action(pos)`,
`add_heat(amount)`, `get_multiplier_hold/floor/idle_limit()`,
`set_state_mods(id, mods)` / `has_state(id)`, `get_choice_count()`,
`roll_perk_choices(count)`, `get_rarity_weight(rarity)`, `get_buff_time_left(id)`,
`ARCADE_STATS`, `RECORD_KEYS`. `PerkEffects.spore_blast(...)`, `sprinkle(radius)`,
`spore_lord_chance_override` (tests). `PerkCatalog.get_rarity_color()`, `RARITIES`.

## Save
Inside the existing v6 `"arcade"` dict, extra keys (read with defaults, so no
version bump or migration needed): `kos`, `pending_perks`, `record_at_start`,
`best_multiplier`. Buffs are not saved; berserk state is recomputed.

## Notes for the lead (merging)
- **Tests**: scripted runs are detected (`Engine.get_main_loop().get_script()`),
  so smoke test and screenshot tours never write the records file nor pop perk
  cards, without editing them. Section 50 switches `offer_perks` on to test the
  cards and restores everything (`t.new_game()` at the end).
- **B2 Meta**: title screen reads `user://arcade_records.json` (or
  `Arcade.records`) keys `high_score`, `best_level`, `best_day`; results screen
  listens to `Events.game_results_ready` (dict above; `perks` = Array of
  StringName, render with `PerkIcon` + `PerkCatalog.get_perk(id)`). The HUD
  game-over panel pauses the tree on `game_over`; results are emitted in the same
  frame. Title screen calls `Arcade.reset()` on new game (already does).
  If medals want them: `perk_chosen`, `level_up`, `Arcade.kos`, `best_multiplier`.
- **B3 Mayhem**: relies on `Combat.try_hit(body, damage, attacker, crit, from)`
  emitting `player_hit_landed`, and `enemy_knocked_out(enemy, pos, kind)` with
  kind neighbor/minion/boss (boss KO always counts as yours). Emit
  `boss_defeated` / `powerup_collected` and they score. A slow-mo on boss KO is
  fine: arcade UI animates in real time.
- **B4 Audio**: hook `Events.callout(text, style)` (style = intensity),
  `level_up`, `perk_choice_requested` (cards open), `perk_chosen` (pick),
  `score_popped` (reason ko/multi_ko/raid/boss for big stingers). Cards are drawn
  Controls, not Buttons (no automatic click sounds), and the tree is PAUSED while
  they are up: card sounds need an AudioStreamPlayer with process_mode ALWAYS.
- **A-streams**: overlay positions above avoid the HUD; if the HUD moves (bars
  at top-right, controls hint at the bottom), re-check `score_panel` offsets in
  `arcade_overlay.gd` and the XP bar height.
- Docs to merge: Events table (no new signals; B1 emits `score_changed`,
  `score_popped`, `xp_changed`, `level_up`, `perk_choice_requested`,
  `perk_chosen`, `stats_changed`, `callout`, `buff_changed`, `game_results_ready`),
  CLAUDE.md gotchas: "perk cards pause the tree; tests auto-disable them
  (`Arcade.offer_perks`)", "special perk effects live in `PerkEffects`, not in
  gameplay scripts", "records file is global, `Arcade.persist` false in tests".

## Gotchas
- Screenshot scripts: saving a PNG stalls a frame; real-time UI tweens jump
  ahead after it (`tests/shots/b1_arcade.gd` waits a frame after each save).
- `shout()` uses wall-clock time (works during hit-stop slow-mo and pauses).
- The KO pop sits low on the enemy (world y-50) so the callout above the fight
  doesn't cover it.

## Screenshots
`tests/shots/b1_arcade.gd`: day farming score, night hits + crit, KO callout,
each callout style, hurt multiplier, LEVEL UP!, perk cards (3, hover, picked,
4 with every rarity + "+2 MORE!"), Zap Cap spark, Kaboom Spores blast, game over.
