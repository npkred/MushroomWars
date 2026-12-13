# v0.8 DUEL: a harder neighbor + a difficulty setting

The owner asked: *"I want to make the pvp more difficult."* PvP = the night fights
against the blue neighbor (`scenes/characters/neighbor/neighbor.gd`) and his side.
This stream makes him a real duelist with readable, telegraphed tricks, bumps his
stats, and adds a global **difficulty** setting (EASY / NORMAL / HARD / BRUTAL) that
scales every enemy and turns the tricks up or off.
Tests: `tests/sections/14_neighbor_duel.gd`. Screenshots: `tests/shots/v08_duel.gd`.

## What you get

### Difficulty setting
- `GameConfig.Difficulty { EASY, NORMAL, HARD, BRUTAL }`, `DIFFICULTY_DEFAULT` (NORMAL),
  `DIFFICULTY_NAMES`, `DIFFICULTY_DESCRIPTIONS` (one line each, shown in the panel).
- `GameState.difficulty` (int). A **global setting**, not part of the save: read from
  `user://settings.cfg`, section `[gameplay]`, key `difficulty` when GameState starts;
  written by `GameState.set_difficulty(d)` (clamped; the file is loaded first so the
  other sections of settings.cfg survive), which always emits
  `Events.difficulty_changed(difficulty)`. `reset()` (new game) does not touch it.
- Scripted (`-s`) runs never read or write it and start on NORMAL (same check as
  `Arcade`: the main loop has a script). Tests that change it set NORMAL back.
- Helpers: `get_difficulty_name(level = -1)`, `get_difficulty_description(level = -1)`,
  `read_difficulty_setting(path)`, `write_difficulty_setting(path, value)`,
  `get_difficulty_hp_mult/_damage_mult/_reward_mult(level = -1)`.
- What it scales (all in GameState, nothing re-checked in scene scripts):
  - `_enemy_hp_multiplier()` / `_enemy_damage_multiplier()` = blood moon x difficulty, so
    the neighbor, his minions, raiders and his spore bombs all follow it, and a blood
    moon stacks on top.
  - MEGA BLUE: `get_boss_max_hp()` and `get_boss_move_damage()` x the difficulty mults
    (the blood-moon mults were already there).
  - The neighbor's gun damage (through `_enemy_damage_multiplier`) and the night he
    gets it (`get_neighbor_gun_from_night()`).
  - KO rewards: neighbor, minion, raider and boss coins go through `_ko_reward(base)` =
    base x blood-moon reward mult x `DIFFICULTY_REWARD_MULT` (harder pays more), min 1.
  - The duel tricks (below): which are on, their cooldowns, wind-up lengths, aim lead.
- Mid-game change: tricks, damage and rewards change at once; enemy max HP is set when
  an enemy spawns / at nightfall / on his respawn, so it applies from the next one
  (the panel says so).
- **Settings panel** (`scenes/ui/meta/settings_panel.gd`): a `DifficultyRow` under the
  volume sliders: "DIFFICULTY" + 4 buttons (`Difficulty_EASY` ... green / blue / yellow /
  red; the current one in its colour, the others dimmed), the current level's description
  in its colour (`DifficultyText`), and a small hint about mid-game changes. The panel is
  809 px tall at 1080p (fits).

### The smarter neighbor (`scenes/characters/neighbor/neighbor_duel.gd`, `class_name NeighborDuel`)
A child node `Duel` of the Neighbor (made in `_make_duel()`), like `BossBrain` for
MEGA BLUE. It owns every new trick; the Neighbor asks it each physics frame
(`duel.physics_step()` runs a move and returns true while it drives his body,
`duel.try_start_move()` starts a lunge or a bomb). **No tricks while he is MEGA BLUE**
(`boss != null`; `_maybe_hulk_out()` calls `duel.reset()`), none by day, none while
he is parked (physics off), knocked out or indoors-you. Every trick emits
`Events.neighbor_tactic(kind, pos)` and has a sound cue.

| Trick | Tell / what you see | Rules |
|---|---|---|
| **Dodge roll** (`dodge`) | quick spin + squash, afterimages, dust, "DODGE!" | When you shoot along a line through him (player's shots only: `gun_fired` RED + `Combat.is_player_shot`; lane `DUEL_DODGE_SHOT_LANE` px, up to `DUEL_DODGE_SHOT_RANGE`) or start a melee swing that would reach him (`Events.player_swing_started`, reach + `DUEL_DODGE_SWING_MARGIN`). Chance `DUEL_DODGE_CHANCE[d]`, then `DUEL_DODGE_COOLDOWN` (a failed roll retries after `DUEL_DODGE_RETRY_SEC`). Rolls sideways off the line for `DUEL_DODGE_SEC` at `DUEL_DODGE_SPEED`, i-frames `DUEL_DODGE_IFRAMES_SEC`. Never during his own wind-up, gun aim, lunge or throw (those are your punish windows). |
| **Combo** (`combo`) | quick STRIKE pose + a short 0.18 s glow before each follow-up | After a wound-up melee hit lands, `DUEL_COMBO_HITS[d]` hits in total, each follow-up after `DUEL_COMBO_WINDUP_SEC`; he steps in 24 px so your knockback doesn't end it; stops if you're out of reach (a whiff) or KO'd. Cooldown after the last hit. |
| **Lunge** (`lunge_windup`, `lunge`) | crouch + lean + orange glow, dust, a lane on the ground (`charge_telegraph.gd`, the boss charge's tell) | While chasing you at `DUEL_LUNGE_MIN_RANGE`..`MAX_RANGE`: tell for `DUEL_LUNGE_WINDUP_SEC[d]`, then a dash at `DUEL_LUNGE_SPEED` to where you stood (+ `OVERSHOOT`). Hits once within `DUEL_LUNGE_HIT_RADIUS` (+16 feet slack, ground distance) for neighbor damage x `DUEL_LUNGE_DAMAGE_MULT` and `DUEL_LUNGE_KNOCKBACK`; dodge-rolling through it works. Then `DUEL_LUNGE_RECOVER_SEC` standing still (free hits). Cooldown `DUEL_LUNGE_COOLDOWN[d]` (0 = never). A crit during the tell interrupts it. |
| **Strafe** (`strafe`) | zig-zag walk | While chasing you **and you hold a gun**, beyond melee reach, and his attack or lunge is on cooldown: a sideways weave `DUEL_STRAFE_WEAVE` at `DUEL_STRAFE_HZ`. `DUEL_STRAFE[d]`. |
| **Spore bomb** (`bomb_throw`, `bomb_blast`) | wind-up with a spore puff, the bomb arcs (`spore_bomb.gd`), a blue ground ring fills during the fuse, blinking fuse spark | From night `DUEL_BOMB_FROM_NIGHT[d]` (-1 = never), at `DUEL_BOMB_MIN_RANGE`..`MAX_RANGE`, not while aiming his gun, cooldown `DUEL_BOMB_COOLDOWN[d]`. Lands where you'll be (`DUEL_BOMB_LEAD_SEC` of your velocity), `FLIGHT_SEC` + `FUSE_SEC`, then `Events.explosion(pos, DUEL_BOMB_RADIUS, Team.BLUE)` (GunWorldFx draws the boom) and `SporeBomb.blast_red_side()` hurts the red side in the radius through `Combat.try_hit_red` (structures by footprint like raider bombs, characters by ground distance). Damage `get_neighbor_bomb_damage()` = (12 + 2/night) x enemy damage mult. |
| **Gun** | (v0.7 laser tell) | From night `DUEL_GUN_FROM_NIGHT[d]` (NORMAL+: 2, EASY: 3). Aim time `NEIGHBOR_GUN_AIM_SEC x DUEL_GUN_AIM_MULT[d]` (the red lock stays `GUNNER_AIM_LOCK_SEC`). Leads a moving target by your velocity x bullet travel time x `DUEL_GUN_LEAD[d]` (max `DUEL_GUN_MAX_LEAD` px); the laser shows the lead point. Won't start while a trick is running. |
| **Rage** (`rage`) | "ENRAGED!", embers, red tint (`DUEL_RAGE_TINT`), steam puffs from his cap, shake | Once per life when HP <= `DUEL_RAGE_AT` (not EASY): speed x `DUEL_RAGE_SPEED_MULT`, every cooldown x `DUEL_RAGE_COOLDOWN_MULT`. A new life (respawn, nightfall) calms him. |

Between two moves (lunge/bomb) there is always `DUEL_MOVE_GAP_SEC`. On nightfall and on
respawn the lunge starts at 40% and the bomb at 50% of its cooldown (no trick in the
first second). EASY ~ v0.7: no dodge, no combo, no lunge, no strafe, no bombs, no rage,
no gun lead, gun from night 3, slower wind-ups, 0.8x HP / 0.75x damage.

Wind-up of his normal melee: `GameState.get_neighbor_windup_sec()` =
`NEIGHBOR_WINDUP_SEC x DUEL_WINDUP_MULT[d]`.

### Hooks in shared code (small, additive)
- `Combat.is_evading(body)` / `Combat.whiff(body)` (new functions at the end of
  combat.gd): `try_hit`, `try_hit_feel`, `try_hit_defense`, `blast` and `blast_all`
  skip a body whose `is_evading()` is true and call its `on_hit_evaded()` (a dust puff).
  Hit rules stay in Combat.
- `bullet.gd` (RED side): a bullet flies through an evading body.
- `player.gd` `_melee_attack()`: emits `Events.player_swing_started(pos, aim, reach)`
  first (the neighbor may roll out before the hit is checked).
- `neighbor.gd`: `take_damage` / `apply_knockback` ignore hits while evading (guards,
  thorns, explosions too); speed through `_speed()` (rage); cooldowns x
  `duel.cooldown_mult()`; `_release_attack()` hands a landed hit to
  `duel.next_combo_swing()`; `base_tint()` for the resting colour; new
  `is_rolling()` (CharacterLook shows the ROLL frame with the player's pivot fix),
  `is_evading()`, `on_hit_evaded()`, `is_enraged()`.

### New signals (`scripts/autoload/events.gd`, DUEL section) - **lead: add to docs/ARCHITECTURE.md**
| Signal | Emitted by | Used by |
|---|---|---|
| `difficulty_changed(difficulty: int)` | `GameState.set_difficulty` | settings panel (and anything that wants to react) |
| `player_swing_started(world_position, direction, reach)` | `Player._melee_attack` | `NeighborDuel` (dodge a swing) |
| `neighbor_tactic(kind: StringName, world_position)` | `NeighborDuel`, `SporeBomb` | tests (kinds: dodge, combo, lunge_windup, lunge, strafe, bomb_throw, bomb_blast, rage) |

### Sounds (`scripts/autoload/audio.gd`, rows only in `CUE_SOUNDS`)
`neighbor_dodge` (dodge), `neighbor_lunge_windup` (boss_windup, quieter),
`neighbor_lunge` (swing), `neighbor_bomb_throw` (swing), `neighbor_rage` (boss_roar,
quieter). The spore bomb's fuse reuses the existing `bomber_fuse` cue. No new sound files.

## Numbers (`data/game_config.gd`)
Changed in place (each marked `# v0.8: was X`):

| Constant | Was | Now |
|---|---|---|
| `NEIGHBOR_BASE_HP` | 60 | 80 |
| `NEIGHBOR_HP_PER_NIGHT` | 15 | 20 |
| `NEIGHBOR_BASE_DAMAGE` | 6 | 7 |
| `NEIGHBOR_SPEED` | 160 | 172 |
| `NEIGHBOR_ATTACK_COOLDOWN` | 0.9 | 0.8 |
| `NEIGHBOR_AGGRO_RANGE` | 200 | 260 |
| `NEIGHBOR_RESPAWN_SEC` | 9 | 7 |
| `NEIGHBOR_KO_REWARD_COINS` | 12 | 15 |
| `MINION_AGGRO_RANGE` | 160 | 200 |
| `NEIGHBOR_GUN_FROM_NIGHT` | 3 | 2 (the NORMAL value; per level in `DUEL_GUN_FROM_NIGHT`) |

New, in the `v0.8 [DUEL]` section (per-difficulty arrays are [EASY, NORMAL, HARD, BRUTAL]):

| Constant | Value |
|---|---|
| `DIFFICULTY_ENEMY_HP_MULT` | [0.8, 1.0, 1.25, 1.5] |
| `DIFFICULTY_ENEMY_DAMAGE_MULT` | [0.75, 1.0, 1.2, 1.4] |
| `DIFFICULTY_REWARD_MULT` | [0.8, 1.0, 1.25, 1.5] |
| `DUEL_WINDUP_MULT` | [1.3, 1.0, 0.85, 0.72] |
| `DUEL_DODGE_CHANCE` | [0, 0.3, 0.45, 0.6] |
| `DUEL_DODGE_COOLDOWN` / `_RETRY_SEC` / `_SEC` / `_SPEED` / `_IFRAMES_SEC` | 1.6 / 0.4 / 0.25 / 520 / 0.3 |
| `DUEL_DODGE_SHOT_LANE` / `_SHOT_RANGE` / `_SWING_MARGIN` | 46 / 560 / 26 |
| `DUEL_COMBO_HITS` | [1, 2, 3, 3] |
| `DUEL_COMBO_WINDUP_SEC` | 0.18 |
| `DUEL_LUNGE_COOLDOWN` | [0 (never), 4.5, 3.6, 2.8] |
| `DUEL_LUNGE_WINDUP_SEC` | [0.45, 0.45, 0.4, 0.36] |
| `DUEL_LUNGE_MIN_RANGE` / `_MAX_RANGE` / `_OVERSHOOT` / `_SPEED` | 90 / 230 / 40 / 860 |
| `DUEL_LUNGE_HIT_RADIUS` / `_DAMAGE_MULT` / `_KNOCKBACK` / `_RECOVER_SEC` | 34 / 1.25 / 380 / 0.4 |
| `DUEL_STRAFE` | [false, true, true, true] |
| `DUEL_STRAFE_WEAVE` / `_HZ` | 0.95 / 0.85 |
| `DUEL_BOMB_FROM_NIGHT` | [-1 (never), 2, 2, 1] |
| `DUEL_BOMB_COOLDOWN` | [7, 7, 6, 5] |
| `DUEL_BOMB_MIN_RANGE` / `_MAX_RANGE` | 150 / 420 |
| `DUEL_BOMB_WINDUP_SEC` / `_FLIGHT_SEC` / `_FUSE_SEC` / `_LEAD_SEC` | 0.3 / 0.6 / 0.9 / 0.3 |
| `DUEL_BOMB_RADIUS` / `_DAMAGE` / `_DAMAGE_PER_NIGHT` / `_KNOCKBACK` | 80 / 12 / 2 / 420 |
| `DUEL_GUN_FROM_NIGHT` | [3, 2, 2, 2] |
| `DUEL_GUN_AIM_MULT` | [1.15, 1.0, 0.85, 0.78] |
| `DUEL_GUN_LEAD` | [0, 0.5, 0.8, 1.0] |
| `DUEL_GUN_MAX_LEAD` | 220 |
| `DUEL_MOVE_GAP_SEC` | 0.7 |
| `DUEL_RAGE` | [false, true, true, true] |
| `DUEL_RAGE_AT` / `_SPEED_MULT` / `_COOLDOWN_MULT` | 0.4 / 1.2 / 0.75 |
| `DUEL_RAGE_TINT` | Color(1.4, 0.68, 0.62) |

Plus `Difficulty`, `DIFFICULTY_DEFAULT`, `DIFFICULTY_NAMES`, `DIFFICULTY_DESCRIPTIONS`,
`SETTINGS_PATH` ("user://settings.cfg").

## Files touched
- New: `scenes/characters/neighbor/neighbor_duel.gd`, `scenes/characters/neighbor/spore_bomb.gd`
  (+ `.uid`), `tests/sections/14_neighbor_duel.gd`, `tests/shots/v08_duel.gd`, this file.
- `data/game_config.gd` (in-place neighbor/minion numbers + the DUEL section).
- `scripts/autoload/game_state.gd` (enemy functions in place + the DUEL section; the save
  functions are untouched).
- `scripts/autoload/events.gd` (DUEL section: 3 signals).
- `scripts/autoload/audio.gd` (5 `CUE_SOUNDS` rows).
- `scripts/utils/combat.gd` (evade checks + 2 new functions).
- `scenes/combat/bullet/bullet.gd` (RED bullets fly through an evading body).
- `scenes/characters/player/player.gd` (one emit in `_melee_attack`).
- `scenes/characters/neighbor/neighbor.gd` (hooks listed above).
- `scenes/ui/meta/settings_panel.gd` (DIFFICULTY row).
- `tests/sections/72_waves.gd` (the neighbor's gun now from night 2 on NORMAL; was 3).

## Tests (`tests/sections/14_neighbor_duel.gd`)
Difficulty: tables have 4 values; every enemy stat / KO reward / boss HP + move damage /
bomb damage / wind-up follows the multipliers per level; EASY < NORMAL < BRUTAL; gun
night per level; bombs from night 2; HARD's shorter aim keeps the laser lock; blood moon
x difficulty stacks (HP and rewards); `set_difficulty` emits, clamps, never writes
settings.cfg in scripted runs; a new game keeps it; the file round-trip keeps other
sections; no file = NORMAL; the panel row (4 buttons, sets + describes, highlight,
fits 1080p). Tactics (night 1/2, NORMAL unless named): a shot makes him roll (i-frames:
`Combat.try_hit` whiffs, bullets fly through, direct `take_damage` misses), the roll
ends sideways and hits land again, cooldown, a shot the other way = no roll, a melee
swing in reach = roll, chance 0 = the swing lands, a parked neighbor never rolls;
combos = 2 / 3 / 1 hits on NORMAL / HARD / EASY at his damage, out of reach = no
follow-up hit; the lunge tell (lane node, standing still), dash, hit for the lunge
damage, recovery, a sidestep during the tell = miss; strafing vs a gun, straight vs
fists; the spore bomb (lands on you, ring, BLUE explosion, hurts in the ring, not
outside); gun lead per level + the laser aims ahead; rage once below 40% (red, faster),
calm on a new life; EASY = no lunge / bomb / strafe / rage; MEGA BLUE never rolls.
Randomness: dodge chance is 0 while `Arcade.paused` unless
`GameState.neighbor_dodge_chance_override` (>= 0) is set, so other sections stay
deterministic. Other tricks are deterministic (cooldowns), tests pin them by hand.

## Known limitations / for the lead
- Add the 3 signals to the table in `docs/ARCHITECTURE.md`, a CHANGELOG/DEVLOG line,
  and maybe a decision file (difficulty = global setting outside the save).
- He doesn't dodge **arrows** (the bow doesn't emit `gun_fired`). Gun shots (rockets
  included) and melee swings are read; blasts and every other hit miss him only while
  his i-frames last.
- The bomb damage ignores the house's own armor rules: structures take it like a raider
  bomb (`Raider.structure_distance`).
- Rage tint uses `modulate` (a state), hit flashes keep using `self_modulate`.
- Mid-game difficulty changes don't rescale the HP of enemies already alive.
- Real-play balance not done: the numbers are first guesses (dodge 30% on NORMAL may
  feel strong with slow guns like the rifle; the lunge on HARD/BRUTAL is quick).

## Ideas skipped
- Parry / block stance for him, feints (fake wind-ups), taunts after hitting you.
- Minions using the tricks (only the neighbor duels).
- Per-difficulty raid-wave sizes (waves already scale through enemy HP/damage).
- A difficulty pick on the title screen / new-game dialog (only in Settings now).
