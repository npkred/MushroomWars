# G2 Waves: night raid waves, raiders, enemy guns

Branch `swarm7/g2-waves`. Nights are now **raid waves** from the blue village:
`Main/Waves` plans and runs them, raiders (grunt / gunner / bomber / shield) run in
from the east edge and go for your villagers, buildings, defenses, the Town Hall
and you; the neighbor carries a gun from night 3. Tests: `tests/sections/72_waves.gd`.
Screenshots: `tests/shots/g2_waves.gd`.

## What you get

### The wave director (`Main/Waves`, `scenes/waves/wave_director.gd`)
- `night_started` -> `start_night(night)` builds tonight's **plan**: `GameState.get_wave_count(night)`
  waves, each `GameState.get_wave_size(night, wave, blue_level)` raiders. The mix comes from
  the kinds unlocked by tonight (`RAIDER_UNLOCK_NIGHT`), weighted (`RAIDER_WEIGHT`), capped
  per wave (`RAIDER_MAX_PER_WAVE`), sorted front line first (shields, grunts, gunners,
  bombers last). Seeded by night + wave: a night always plays the same. A kind's first
  night forces one into wave 1 and shows a tip message ("GUNNERS! A laser shows where
  they shoot...").
- `blue_village_level` (V1) is read with `GameState.get("blue_village_level")` (missing = 1)
  and kept current through `Events.blue_village_level_changed`.
- Timing: first wave after `WAVE_FIRST_DELAY_SEC` (`WAVE_FIRST_DELAY_BOSS_SEC` on boss
  nights). `WAVE_WARNING_SEC` before each wave: `sfx_cue(&"wave_horn")` + callout
  "WAVE n!" / "FINAL WAVE!". Then `wave_started(wave, total, count)` + a message, and the
  raiders run in one by one (`WAVE_SPAWN_GAP_SEC`). The night (minus `WAVE_END_MARGIN_SEC`)
  is shared out evenly between waves (at least `WAVE_MIN_SEC` each); a cleared wave
  brings the next one after a `WAVE_BREATHER_SEC` breather.
- **Never too many**: at most `WAVE_MAX_ALIVE` (8) raiders alive; while MEGA BLUE stands
  (`boss_spawned` .. `boss_defeated`) only `WAVE_MAX_ALIVE_BOSS` (3). The rest wait.
  Wave sizes cap at `WAVE_RAIDERS_MAX` (10).
- A wave is cleared when all its raiders are gone (KO'd or blown up; raiders that flee at
  dawn don't count): `wave_cleared(wave, total)` + `GameState.add_coins(get_wave_clear_coins)`
  + `coin_burst` + callout "WAVE CLEARED!". All of tonight's waves cleared:
  `all_waves_cleared(night, bonus)` + `get_all_waves_bonus` coins + `coin_burst` at you +
  callout "VILLAGE DEFENDED!" (`&"epic"`).
- Dawn: the queue is dropped, live raiders `flee()` east and `vanish()`.
- Off in scripted runs: `enabled_override` (-1 auto = off while `Arcade.paused`, 0 off,
  1 on). `timing_scale` shrinks every delay (tests). `spawn_raider(kind, wave, at)`,
  `make_plan(night, blue_level)`, `get_alive()`, `get_queue_size()` are public.

Plans (blue level 1): night 1 = 2 waves (2, 3 raiders, grunts); night 2 = 2 waves
(+gunners); night 3 = 3 waves (3, 4, 5; +bombers); night 4 = 3 waves (+shields);
night 5 (blood moon) = 4 waves x1.3 size. Each blue village level adds 0.75 per wave.

### Raiders (`scenes/characters/raider/raider.tscn` + `raider.gd`, `class_name Raider`)
One scene, `setup(kind, wave)` before `add_child`. Groups `enemy` + `raider`. Layer 4,
mask 9 (mask 0 while running in from outside `WALK_AREA`). HP bar, wind-up glow tells,
knockback (`apply_knockback`, crits cancel the wind-up), `note_hit` (`ko_direction`,
`ko_power` for the Mayhem KO launch), hit flash on `self_modulate`, `is_knocked_out()`.
CharacterLook sheets `raider_<kind>` (WINDUP frame from `_windup`, STRIKE from `_cooldown`).
- **Targets** (re-picked every 0.5 s, sticky): you when within `RAIDER_AGGRO_RANGE`
  (gunners `GUNNER_AGGRO_RANGE`) and outdoors, villagers (`red_helper`), defenses
  (`red_defense`), buildings (`red_building`, not `is_wrecked()`), the Town Hall
  (`red_house`). Being hit makes it turn on the attacker. Structures are hit by their
  footprint (first `RectangleShape2D` of a StaticBody2D on the node or a child);
  raiders line up along the front of a building instead of piling on one corner.
- **grunt**: club, `Combat.try_hit_red(target, dmg, self, from, 200)` after a 0.45 s wind-up.
- **gunner**: keeps `GUNNER_MIN_RANGE`..`GUNNER_RANGE`; aims with a **visible laser**
  (cyan tracking, then red blinking when locked `GUNNER_AIM_LOCK_SEC` before the shot,
  ground reticle), then fires `get_gunner_burst()` slow glowing blue bullets:
  `Bullet.spawn(..., GameConfig.Team.BLUE, {speed RAIDER_BULLET_SPEED, range, kind &"bullet",
  weapon_id &"raider_gun", knockback})` + `gun_fired(&"raider_gun", pos, BLUE)`. Bullets are
  slow enough to step aside or dodge-roll through (the roll's i-frames).
- **bomber**: skips characters, prefers non-Town-Hall buildings; runs at one, lights the
  fuse (`sfx_cue bomber_fuse` + war cry, blinking, shaking, fuse spark), explodes after
  `BOMBER_FUSE_SEC`: `Events.explosion(pos, BOMBER_BLAST_RADIUS, BLUE)` + `Raider.blast_red_side()`
  (structures full damage by footprint distance, characters x0.5, knockback) + `BombBlast` fx.
  **KO'd before that, it drops its lit bomb** (`DroppedBomb`) which blows up for YOUR side:
  `Events.explosion(.., RED)` + `Combat.blast(..)` hurts the raiders around it.
- **shield**: a `StaticBody2D` shield (layer 4, group `raider_shield`) on its facing side
  stops RED bullets from the front (`get_raider_shield_hits()` hits, "BLOCKED!", sparks),
  then breaks ("SHIELD BROKEN!", sheet `raider_shield_broken`, runs faster). Melee and
  shots from behind always hit him.
- KO: reward coins `get_raider_ko_reward(kind)` + `Events.enemy_knocked_out(self, pos, &"raider")`
  (Mayhem launch + power-up drops work as for minions) + `coin_burst` + `progress_made(&"raider_ko", 1)`.
- `vanish()`: gone now (poof, hidden, out of groups, `gone` emitted) but the node lives
  `BULLET_GRACE_SEC` (1.6 s) more so its bullets in flight still have a valid shooter.

### The neighbor's gun (`scenes/characters/neighbor/neighbor.gd`)
From night `NEIGHBOR_GUN_FROM_NIGHT` (3), not as MEGA BLUE: between melee attacks, when you
are outdoors `NEIGHBOR_GUN_MIN_RANGE`..`NEIGHBOR_GUN_RANGE` away and he's marching / attacking
the house / chasing, he stops, raises a blaster (sprite `raider_blaster.png` in his fist,
strike pose) with the same aim laser for `NEIGHBOR_GUN_AIM_SEC`, then a `NEIGHBOR_GUN_BURST`
burst (`gun_fired(&"neighbor_gun", ...)`, damage `get_neighbor_gun_damage()`), cooldown
`NEIGHBOR_GUN_COOLDOWN`. Crits / hulk-out / KO / dawn cancel it. `has_gun()`, `is_aiming_gun()`.
No neighbor numbers changed.

### Art (`tools/render_raiders.py`, deterministic)
`assets/sprites/characters/hd/raider_{grunt,gunner,bomber,shield,shield_broken}.png`
(CharacterLook sheets, 10 frames of 160x144, same layout as A1's) and props
`raider_blaster.png` (96x48) + `raider_bomb.png` (64x64). Blue-capped pre-rendered
mushrooms built on A1's model (`render_characters.py` is imported) plus SDF gear, with
original rage-comic faces (never the Trollface): grunt = horned helmet + spiked club,
gunner = goggles + glowing blaster, bomber = bomb backpack + lit fuse, shield = crested
helmet + round shield. ~40 s to render.
FX are drawn in code (`scenes/characters/raider/fx/`): `aim_laser.gd`, `raider_shot_glow.gd`
(a ShotGlow child on each raider bullet), `fuse_spark.gd`, `bomb_blast.gd` (ink-outlined
fireball, smoke column, debris, scorch), `dropped_bomb.gd`.

## Numbers and stats
- `data/game_config.gd`, G2 section: `WAVES_*`, `WAVE_*` (sizes, caps, timing, rewards),
  `RAIDER_*` (unlock night, weight, per-wave cap, spawn x/y, HP, damage, speed, KO coins,
  display scale, melee), `GUNNER_*`, `RAIDER_BULLET_*`, `BOMBER_*`, `DROPPED_BOMB_*`,
  `RAIDER_SHIELD_*`, `NEIGHBOR_GUN_*`, `NEIGHBOR_BULLET_SPEED`.
- `GameState` G2 getters: `get_wave_count`, `get_wave_size`, `get_wave_clear_coins`,
  `get_all_waves_bonus`, `get_raider_max_hp`, `get_raider_damage`, `get_raider_ko_reward`,
  `get_gunner_burst`, `get_raider_shield_hits`, `get_dropped_bomb_damage`,
  `neighbor_has_gun`, `get_neighbor_gun_damage` (blood moon multipliers included).

## Signals, cues, kinds
- No new `Events` signals. Emits `wave_started`, `wave_cleared`, `all_waves_cleared`,
  `gun_fired(&"raider_gun"|&"neighbor_gun", pos, BLUE)`, `explosion`, `enemy_knocked_out(.., &"raider")`,
  `coin_burst`, `callout`, `show_message`, `progress_made`.
- `sfx_cue` kinds: `wave_horn` (the warning, `WAVE_WARNING_SEC` before `wave_started`),
  `raider_spawn`, `raider_warcry` (rate-limited, 1.4 s), `bomber_fuse`.
- `progress_made` kinds (for F1 goals/medals): `&"raider_ko"`, `&"wave_cleared"`, `&"all_waves_cleared"`.

## Gotchas
- Waves are OFF while `Arcade.paused` (every scripted run) unless `enabled_override = 1`.
- `bullet.gd` passes its shooter to `Combat.try_hit_red()` without a validity check: never
  `queue_free()` a raider directly, use `vanish()` (or the KO path, which waits 2 s).
- The shield is unhittable on purpose (`Combat.target_of` finds the StaticBody2D, which has
  no `take_damage`), so bullet.gd stops there and reports a `&"wood"` impact; the raider
  counts those impacts near its shield.
- Waits use `Fx.node_timer`; the director uses `_process` countdowns (no timers).

## For the lead on merge
1. S1: `wave_horn` is the warning cue 1.5 s before `wave_started`; if `audio.gd` also plays a
   horn on `wave_started`, keep only one (suggest: horn on the cue, a drum hit on the signal).
2. G1: raider bullets add their own `ShotGlow` child (glowing blue orb + trail) on top of
   whatever bullet.gd draws for BLUE bullets; if G1 restyles BLUE bullets, keep one look.
   G1/S1 may add a `&"shield"` impact surface for the `raider_shield` group (now `&"wood"`).
   Optionally guard `try_hit_red`'s shooter with `is_instance_valid` in bullet.gd.
3. If G1/V2 add a global `Events.explosion` visual, the bomber/dropped bomb already draw
   `BombBlast`: pick one so blasts don't double.
4. U1: wave banners are `Events.callout` + `show_message` for now; the HUD wave indicator
   can listen to `wave_started` / `wave_cleared` (or poll `Main/Waves`: `current_wave`,
   `get_total_waves()`, `get_alive()`, `get_queue_size()`).
5. Arcade: raider KOs use the minion fallbacks for score/XP/multiplier/KO texts
   (`SCORE_KO` etc. have no `&"raider"` key); add one if raiders should score differently.
6. V1: `blue_village_level` is read via `GameState.get()` (no hard dependency) and the
   `blue_village_level_changed` signal; if V1 names it differently, fix `start_night()`.
7. Balance pass: with V2 defenses and armed villagers, raider HP/damage or `WAVE_MAX_ALIVE`
   may want a tweak; everything is in the G2 GameConfig section.
