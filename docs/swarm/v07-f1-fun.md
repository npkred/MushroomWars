# F1 Fun: supply drops, the loot goblin, the Target Range, goals + medals

Branch `swarm7/f1-fun`. The user asked for "more fun shit to do": the DAY now has
Miniclip-style surprises too. Everything day-eventy is driven by `Main/Fun`
(`scenes/fun/fun_director.tscn`, same scene, new script `fun_director.gd`).

## What you get

### Supply drops (1-2 a day)
- At planned moments of the day (`SUPPLY_DROP_TIMES` +- jitter, only outdoors, not
  while a menu pauses the tree) a cargo plane's **shadow** sweeps over the meadow
  (`plane_shadow.gd`, z 40 so it darkens everything), then a **crate on a red/cream
  parachute** sways down for `SUPPLY_DROP_FALL_SEC` onto **open grass** 150-360 px
  from you (`Terrain.is_open_grass` + a physics check for buildings/props). A
  pulsing gold ring marks the drop zone; landing = dust, shake, chute collapses.
- Open it with **E** (prompt "Open the supply crate") **or shoot/hit it** (it is an
  any-time target once landed, layer 4 + `Combat.ANY_TIME_GROUP`): the lid flies
  off, confetti + sparkles, and the loot (weights `CRATE_LOOT_WEIGHTS`):
  coins (`get_crate_coins()`, coin burst), wood (`get_crate_wood()`), a Mayhem
  power-up (never the spore bomb by day), an **ammo crate** (`player.refill_ammo()`
  if G1 adds it + an Arcade buff `&"ammo_crate"`: magazine x1.5, reload x0.5 for
  45 s), or (rare) a **free gun** you don't own and the Town Hall allows
  (`get_weapon_lock_problem`); no gun left = a double-coin "JACKPOT!".
- Unopened crates vanish at the next dawn.

### The loot goblin (some days, always on `GOBLIN_FROM_DAY`)
- A golden thief mushroom (bandit mask, gold tooth, coin sack; own CharacterLook
  sheet `goblin`) poofs in near you around 30 % of the day: "LOOT GOBLIN!" callout.
- Sneaks around, **runs** when you come close (zig-zag, pushed off the walk-area
  edges), **dodge-dashes** (afterimages, "WHOOSH") when you shoot/swing near him,
  taunts ("NYAH NYAH", "LOL", ...), golden sparkles.
- Any-time target (by day): **every hit pays coins** (`get_goblin_hit_coins()`,
  `coin_burst`, cue `goblin_coin`), a gold HP bar; caught = **jackpot**
  (`get_goblin_jackpot()`), "GOBLIN GOT!", `enemy_knocked_out(goblin, pos, &"goblin")`
  (so Mayhem's KO ragdoll launches him), `progress_made(&"goblin")`.
- Escapes after `GOBLIN_STAY_SEC` or at dusk: laugh, "LOL BYE!", poof.

### The Target Range (village building)
- `data/buildings/target_range.tres`: category `&"fun"`, village lot, Town Hall
  Lv 2, 90 coins + 20 wood, max 1, 2 levels (Lv 2: +5 s rounds, more HP).
  Scene `scenes/fun/target_range/target_range.tscn` (`setup(site)`, `set_level()`).
- A carnival booth: striped awning, "TARGET RANGE" sign, teal star wall with a
  painted bullseye, a ledge with bulbs, a counter. **Two lanes** of pop-up targets:
  back lane (behind the ledge) and front lane (behind the counter); the front one
  covers the back one.
- **E by day** (with any ranged weapon; it hands you your best gun/bow if you hold
  a melee weapon) -> 3-2-1 countdown -> 20 s round. Targets flip up, slide, flip
  down: **bullseye** (10, centre 25), **blue neighbor cut-out** (15, head 30),
  **gold star** (50, small + fast, back lane), the **friendly red cut-out** (-20,
  breaks the streak). Hit streaks raise a x2/x3 multiplier. A scoreboard plate
  over the sign shows points, multiplier and seconds (red in the last 5 s).
- End: "SCORE n!", a message with accuracy/streak/coins, **"NEW RECORD!"** callout;
  the **first round of a day pays coins** (`get_range_coins(score)`), then
  `RANGE_PRACTICE_ROUNDS` practice rounds (no coins, the record counts), then closed
  until tomorrow. Closed at night (a running round ends at dusk).
- Bullets fly over the counter: the BuildSite's solid footprint is moved to the
  world layer 1 (it still blocks walking, not shots).

### Daily goals (`data/goals/goal_catalog.gd`, tracked in `progress.gd`)
Day: `crate` (needs drops today), `goblin` (needs a goblin today), `range_score`
(best, needs a range), `build` (build or upgrade, from day 2), `village_up` (from
day 2, while the Town Hall can grow). Night: `gun_hit` / `gun_ko` (need a gun; a
hit/KO counts when your equipped gun fired within 0.9 s / 2.5 s), `wave`,
`all_waves` (need `Main/Waves` with a script).

### Medals (`data/medals/medal_catalog.gd`, tracked in `medals.gd`), 17 new
first_gun, all_guns (dynamic: every GUN in WeaponCatalog), gun_kos_100,
defense_kos_25, all_waves, waves_25, village_3, village_5, upgrades_10, goblin_1,
goblin_10, crates_10, crates_50, range_300, range_600; secret: goblin_escapes
("LOL BYE"), friendly_fire ("Not That One!"). New badge icons: gun, turret,
waves, castle, goblin, crate, target (bronze/silver/gold).
New stats: guns_owned, gun_kos, defense_kos, waves, all_wave_nights,
best_village, building_upgrades, goblins, goblin_escapes, crates, best_range, range_oops.

## Events, cues, progress kinds
- Emits (existing v0.7 signals): `fun_event_started(kind, pos)` /
  `fun_event_ended(kind, success)` for `&"supply_drop"` (true = opened, false =
  vanished), `&"loot_goblin"` (true = caught, false = escaped), `&"target_range"`
  (success = new record); `coin_burst`, `enemy_knocked_out(.., &"goblin")`,
  `weapon_purchased` (free gun), `wood_changed`, `show_message`, `callout` (via
  `Arcade.shout`).
- `sfx_cue` kinds (S1 maps them): `plane_flyby crate_land crate_open goblin_laugh
  goblin_coin target_pop target_hit range_start range_end` (exactly the agreed list).
- `progress_made` kinds: `crate`, `goblin`, `range_score` (amount = the score),
  `range_oops`, `gun_ko` (Progress emits it for Medals), plus Progress listens to
  `wave_cleared` / `all_waves_cleared` / `building_built` / `building_upgraded` /
  `village_level_changed(upgraded)`.
- No new signals, no `events.gd` edits.

## Files
- New: `scenes/fun/fun_director.gd` (rewritten), `scenes/fun/common/interact_proxy.gd`,
  `scenes/fun/supply_drop/{supply_crate,plane_shadow}.gd`,
  `scenes/fun/loot_goblin/loot_goblin.{tscn,gd}`,
  `scenes/fun/target_range/{target_range.tscn,target_range.gd,range_target.gd,range_bull.gd}`,
  `data/buildings/target_range.tres`, `tools/render_fun.py`,
  `assets/sprites/fun/**` (crate, open crate, lid, shadow, parachute, plane shadow,
  4 target kinds + hit variants, booth + glow + shadow + ledge + counter layers,
  1x menu composite), `tests/sections/75_fun.gd`, `tests/shots/f1_fun.gd`.
- Outside `assets/sprites/fun/` (written by `render_fun.py`, nobody else owns them):
  `assets/sprites/characters/hd/goblin.png` (11-frame CharacterLook sheet) and 16
  medal badges `assets/sprites/ui/medals/{bronze,silver,gold}_{gun,turret,waves,castle,goblin,crate,target}.png`
  (only the tier/icon pairs the catalog uses).
- Shared, inside the rules: `data/game_config.gd` (numbers under `[F1 FUN]`),
  `game_state.gd` (getters under the F1 marker: `get_crate_coins/wood`,
  `get_goblin_hp/hit_coins/jackpot`, `get_range_round_sec`, `get_range_coins`;
  Arcade stats `&"crate_coins"`, `&"goblin_coins"` for future perks),
  `building_catalog.gd` (target_range appended at the end of `PATHS`).
- Owned + edited: `data/goals/goal_catalog.gd`, `data/medals/medal_catalog.gd`,
  `scripts/autoload/progress.gd`, `scripts/autoload/medals.gd`.

## Save
`Main/Fun` is `saveable` (`save_id` "fun"): `range_best`, `range_day`,
`range_rounds_today`. Missing keys keep defaults, so no SAVE_VERSION bump. Crates
and the goblin are not saved (a crate dropped before a save is gone after load).
On load mid-day (`TimeManager.resuming`) the day's events that are already past
are marked done, so nothing re-fires.

## Tests + screenshots
- `tests/sections/75_fun.gd` (~4 s): plan determinism, drop (plane, falling =
  not hittable, land, E opens: coins, a real bullet opens: wood, gun, double-coin
  fallback, ammo buff, power-up), dawn vanish, goblin (any-time by day, coins per
  hit + burst + cue, KO kind goblin + jackpot, escape), range (built on a lot,
  footprint layer, real bullets over the counter, bull, lane cover, streak x2,
  friend penalty, pay once, record, practice limit, save/load, closed at night),
  goals (catalog, availability, counting), medals (unlock paths, turret-KO heuristic).
- Pins: `fun.auto_events`, `drop_count_override`, `goblin_chance_override`,
  `loot_override`, `fun.rng`, `range.auto_spawn`, `range.rng`, goblin
  `dodge_chance_override`. Auto events are off while `Arcade.paused` (scripted runs)
  unless an override is set.
- `tests/shots/f1_fun.gd`: plane shadow, crate falling, landed, opened, goblin
  chase, range countdown, range mid-round, range result, medal toast. Note: under
  xvfb the game runs at ~2-5 fps, so the script waits in GAME time.

## Gotchas
- `Area2D` already has a `priority` property: the interact proxy uses
  `interact_priority` (`get_interact_priority()` -1 wins over lots/houses).
- Range hit bursts live in the lane nodes too: `get_targets()` filters by
  `has_method("register_hit")`.
- `CharacterLook.CHARACTERS` doesn't list `goblin`; the goblin scene sets
  `character = &"goblin"` explicitly (fine; add it if U1/A-tools want the list).
- `range_target.gd` keeps a static texture cache, dropped in `_exit_tree` by the
  last target.

## For the lead when merging
1. **`Fx.float_text` bug (shared fx.gd, not fixed here: "new functions only")**: it
   sets `label.scale = 0.25` BEFORE `label.global_position`, and in Godot 4.5
   `set_global_position` places the scaled transform's origin, so every float text
   in the game lands ~120 px LEFT (and ~18 px up) of `world_pos` (visible in all
   screenshots with "+18 COINS", "NICE! +10"...). Fix: move the
   `label.scale = Vector2(0.25, 0.25)` line below the `label.global_position = ...`
   line (as `damage_number` does).
2. **G1**: ammo crates call `player.refill_ammo()` if it exists (refill every gun's
   magazine) and add the Arcade buff `&"ammo_crate"` on stats `&"magazine"` /
   `&"reload"` (G1's getters already go through `Arcade.modify`).
3. **G2/V2**: `defense_kos` (medal "Set It and Forget It") first asks the KO'd enemy
   for a `last_attacker` property (counts if it's in `red_defense` / `red_helper`);
   without it, a heuristic: a RED `gun_fired` away from the player within 1.2 s and
   no player attack in that time. Storing `last_attacker` in raiders/neighbor/minions
   would make it exact.
4. **G2**: the `wave` / `all_waves` goals appear when `Main/Waves` has a script with
   methods; `wave_cleared` / `all_waves_cleared` drive goals + medals.
5. **S1**: map the 9 F1 cues above. Crates/goblin/range don't call `Audio.play()`.
6. **Arcade**: range target hits are real `Combat` hits, so they emit
   `player_hit_landed` (score/XP/multiplier + a damage number). If that feels too
   generous, skip targets in group `range_target` in `Arcade._on_player_hit_landed`.
7. `tools/make_medal_art.py` doesn't know the 7 new icons: rerunning it alone would
   not touch them, but to re-render them run `python3 tools/render_fun.py medal`
   (it injects its icons into make_medal_art and renders the catalog's pairs).
   `python3 tools/render_fun.py` re-renders all F1 art (deterministic); job
   filters: `goblin crate parachute target range plane medal`, `--preview DIR`.
8. The booth's lantern glow (`target_range_glow.png`) is used by BuildSite's
   `_glow` convention at night; the range is closed at night anyway.
9. Free guns from crates don't cost coins and emit `weapon_purchased`, so the HUD,
   Medals ("Lock and Load") and Audio react like a purchase.
