# B3 Mayhem: KO launches, coin flights, power-ups, MEGA BLUE

Branch `swarm/b3-mayhem`. Everything is driven from `Main/Mayhem`
(`scenes/mayhem/mayhem_director.tscn`, unchanged scene, new script), which listens
to `Events` and spawns world effects into `Overworld/YSort` and UI into its own
`CanvasLayer` (layer **7**, "MayhemUI": screen flash, coin flyers, boss bar).

## What you get

### KO launch (all KOs: neighbor, minions, guards, the boss)
- On `Events.enemy_knocked_out` the director spawns a `KoRagdoll`
  (`scenes/mayhem/fx/ko_ragdoll.gd`): a copy of the body's sprite (texture, frame,
  flip, scale, the modulate chain) flying along the **last hit direction** with a
  fake-3D arc (ground speed + height + gravity, ground shadow), spinning, an
  additive trail and ghosts, 2 bounces (squash, dust, stars, small shake), then a
  poof. The real body stays hidden as before (reward/emit timing unchanged).
- Direction: `Combat._apply_hit()` now calls `body.note_hit(push_dir, power)`
  before `take_damage()`; neighbor/helper store it and expose `ko_direction`,
  `ko_power` (falls back to attacker -> body, then random).
- Neighbor KO: white flash + short slow-mo (`KO_SLOWMO_*`, `KO_FLASH`, a bit more
  on crits). Boss KO: huge launch (3 bounces), long slow-mo, big white flash,
  confetti + gold, a ground ring, "MEGA OWNED!" callout. Minion crits get a tiny slow-mo.
- Slow-mo / hit-stop / flash all respect `Fx.hit_stop_enabled` (off in tests).

### Coin flights
- On `Events.coin_burst(world_pos, amount)`: `min(amount, clamp(2 + sqrt(amount)*2.2, 1, COIN_FLIGHT_MAX))`
  coins pop out in the world (little arc), then fly a curve into the HUD coin chip
  (`%CoinsChip`'s icon; fallback (70, 40)); each landing bumps the chip and
  twinkles. Purely visual, real-time (not slowed by slow-mo), max 90 at once.
  `coins_landed` / `last_coin_target` / `get_coin_flyer_count()` are for tests.

### Power-ups (night only)
- Drops from KOs at night: neighbor `POWERUP_DROP_CHANCE_NEIGHBOR`, minions/guards
  `POWERUP_DROP_CHANCE_MINION`, boss `POWERUP_BOSS_DROPS` (three different ones).
  Weighted pick (`powerup_catalog.gd`); Heal Caps get likelier the more hurt you are.
- Pickups (`scenes/mayhem/powerups/powerup.tscn`): pop out, bob, glow + rays +
  sparkles, magnet into you inside `GameState.get_magnet_radius()`, picked up at
  `POWERUP_PICKUP_RADIUS`, blink then fizzle after `POWERUP_LIFETIME_SEC`.
- On pickup: `Events.powerup_collected(id)` + `Events.callout(...)` + float text.
  - **Rage Shroom** (`&"rage"`): `Arcade.add_buff(&"rage_shroom", {damage x1.5, attack_cooldown x0.6}, 8 s)`.
    Red-hot pulsing copy of the player sprite, glow, embers.
  - **Spore Bomb** (`&"spore_bomb"`): cartoon mushroom cloud + flash + shake and
    `Combat.blast(center, SPORE_BOMB_RADIUS, 30 + 4/night, 950 knockback)`.
  - **Speedy Spores** (`&"speedy"`): `Arcade.add_buff(&"speedy_spores", {move_speed x1.4, dodge_cooldown x0.5}, 10 s)`.
    Cyan afterimages, speed lines, spore puffs while running.
  - **Heal Cap** (`&"heal"`): heals `HEAL_CAP_FRACTION` of max HP.
- Player visuals are runtime children of the Player named `MayhemBuff_<buff_id>`
  (`scenes/mayhem/fx/player_buff_fx.gd`), added on `Events.buff_changed`; they
  fade out when the Arcade buff ends. No player files edited.

### MEGA BLUE (blood-moon boss)
- On a blood-moon night (`GameState.is_blood_moon()`), the neighbor gets a
  `BossBrain` child (`scenes/mayhem/boss/boss_brain.gd`) at `night_started` (or at
  his respawn if he was KO'd then). It takes over `_physics_process`, swaps his
  look, feet shape (r 26), shadow, hides his small health bar, sets HP.
- HP = `(BOSS_BASE_HP + BOSS_HP_PER_NIGHT*(day-1)) * BLOOD_MOON_ENEMY_HP_MULT`
  (day 5 = 532). Damage = `(base + BOSS_DAMAGE_PER_NIGHT*(day-1)) * BLOOD_MOON_ENEMY_DAMAGE_MULT`.
  Reward = `BOSS_REWARD_COINS * GameState.get_reward_multiplier()` (blood moon x2 = 120).
- Moves (all telegraphed): **swipe** (close), **ground slam** (glowing filling
  ring + dashed danger ring, he rises, slams: an expanding shockwave ring you
  dodge-roll through or outrun; double wave when enraged), **charge** (lane with
  racing chevrons, then a dash with afterimages; crashing into a building =
  BONK, dazed `BOSS_DAZED_SEC`, free hits), **summon** 2 temporary minions at
  70 % and 40 % HP (they vanish at dawn, never respawn), **enrage** below 30 %
  (red, embers, faster, shorter tells, "MEGA MAD!!").
- Targets you when you're within `BOSS_AGGRO_RANGE` (x2.5 when you hit his
  house), else he pounds your house.
- Boss bar (`scenes/mayhem/ui/boss_bar.gd`): top-centre under the day clock
  (y 136..228), slides in on `boss_spawned`, damage trail, flash + shake on hits,
  summon/enrage ticks, "ENRAGED!" red, "DEFEATED!" stamp on `boss_defeated`. It
  ducks below the HUD message toast (`%MessagePanel`, y 160..218) while that's up.
  Runs in real time. Hidden while the tree is paused, at dawn and game over.
- Emits `boss_spawned(neighbor)`, `boss_health_changed`, `boss_defeated`.
  `enemy_knocked_out` kind is **`&"boss"`** for his KO (not `&"neighbor"`), plus
  `progress_made(&"boss_ko")` besides the usual `neighbor_ko`.
- At dawn he deflates back to the normal neighbor (stats reset). Beaten once per
  night (`_boss_beaten_night`): he respawns as the normal neighbor afterwards.
- Look: if `assets/sprites/characters/hd/boss_mega_blue.png` exists it's used as a
  sheet (constants at the top of `boss_brain.gd`: `SHEET_HFRAMES 10`,
  `SHEET_VFRAMES 1`, `SHEET_SCALE 0.5`, frames idle 0-1, walk 2-5, windup 6,
  slam 7, hurt 8, ko 9, bottom-centre anchored). Otherwise the neighbor's own
  sprite x `BOSS_SCALE` with a darker tint (mirrors whatever frame the hidden
  normal sprite shows, so A1's animation carries over).

## Files
New: `scenes/mayhem/mayhem_fx.gd` (`MayhemFx`, autoload-free helpers),
`scenes/mayhem/boss/{boss_brain,boss_aura,shockwave,slam_telegraph,charge_telegraph}.gd`,
`scenes/mayhem/fx/{ko_ragdoll,coin_flyer,player_buff_fx,spore_blast}.gd`,
`scenes/mayhem/powerups/{powerup.gd,powerup.tscn,powerup_catalog.gd}`,
`scenes/mayhem/ui/boss_bar.gd`, `assets/sprites/mayhem/{powerup_rage,powerup_heal,powerup_speedy,powerup_spore_bomb,rays}.png`
(rendered by `tools/render_mayhem.py`, numpy + PIL, < 1 s),
`tests/sections/70_mayhem.gd`, `tests/shots/b3_mayhem.gd`.
Changed: `scenes/mayhem/mayhem_director.gd`, `scenes/characters/neighbor/neighbor.gd`,
`scenes/characters/helper/helper.gd`, `scripts/utils/combat.gd`, `scripts/utils/fx.gd`,
`data/game_config.gd` (B3 section only), `scripts/autoload/events.gd` (1 signal at the end).

## API added
- `Events.mayhem_cue(kind, world_position)` (**new signal**, end of events.gd) for
  B4 audio: `ko_launch, ko_bounce, ko_poof, coin_land, powerup_drop, powerup_expire,
  spore_bomb, boss_hulk, boss_step, boss_swipe, slam_windup, slam, charge_windup,
  charge, boss_dazed, summon, enrage, boss_ko`. B4 should also hook
  `powerup_collected`, `boss_spawned`, `boss_defeated` (boss music), `coin_burst`.
- `Combat.try_hit(body, damage, attacker, crit=false, from=INF, knockback=-1)`:
  new optional `knockback` override. `Combat.can_hit(body, attacker)`.
  `Combat.blast(center, radius, damage, knockback, attacker) -> int` (night only,
  `enemy` group, falloff, one hit-stop).
- `Fx.slow_mo(scale, real_seconds)`, `Fx.flash(color, strength, seconds)` (needs a
  node in group `screen_flash`: the director), `Fx.ground_ring(...)`, new burst
  kinds `spores, embers, debris, ground_dust, stars, confetti`. `Fx.hit_stop()` now
  shares one time-scale owner with slow-mo (`_apply_time_scale()`, real-time end
  stamps, re-checks until both are over: time can't get stuck slowed).
  `Fx.afterimage()` now keeps the sprite-sheet frame/region and never parents the
  ghost to a moving body (walks up past CollisionObject2Ds).
- Neighbor: `is_boss()`, `is_knocked_out()`, `note_hit()`, `get_extra_height()`,
  `boss` (the brain or null), `ko_direction`, `ko_power`. Helper: `note_hit()`,
  `summoned`, `ko_direction`, `ko_power`.
- `MayhemFx.make_unshaded(node)` + `unlit(strength)`: see gotchas.

## Tests (tests/sections/70_mayhem.gd, ~10 s)
KO hides the body + pays + one ragdoll flies the hit's way, coin flyers land in the
chip, power-up drop + magnet pickup + Rage buff (damage x1.5) + aura node, Heal,
Speedy, Spore Bomb damage + knockback, blood moon -> MEGA BLUE (HP 532, bar
visible), slam hurts a standing player / rolling through dodges it, dawn reverts,
boss KO -> `boss_defeated`, `60 x 2` coins, ragdoll, no random drops in tests.
Pins: `Mayhem.drop_chance_override` (-1 = config; 0 = never; 1 = always) and
`Mayhem.drop_kind_override`; `boss_brain.force_move(&"slam"|&"charge"|&"swipe"|&"summon")`.
Random drops are off while `Arcade.paused` unless an override is set, so other
streams' tests never see surprise pickups.

## Screenshots
`xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --path . -s res://tests/shots/b3_mayhem.gd -- <dir>`
(~45 s): b3_01_ko_launch, 02_coin_flight, 03_powerups, 04_rage_aura,
05_speedy_trail, 06_spore_bomb, 07_mega_blue, 08_slam_telegraph, 09_shockwave,
10_charge_telegraph, 11_charge, 12_enraged_summon, 13_boss_ko, 14_boss_ko_late,
15_boss_drops.

## For the lead (merge notes)
1. **Boss HP / damage / reward** are computed in `boss_brain.gd`
   (`get_max_hp()`, `get_move_damage()`, `get_reward()`) because I may not edit
   `game_state.gd`. Golden rule 2 wants them in GameState "Derived stats"
   (e.g. `get_boss_max_hp()`, `get_boss_damage(base)`, `get_boss_reward()`):
   move them and make the brain call those.
2. **A1 CharacterLook**: when MEGA BLUE is active the neighbor's `$Sprite2D` is
   hidden and `neighbor.sprite` points at `BossRig/BossSprite`. CharacterLook should
   drive `$Sprite2D` by path (not `neighbor.sprite`) and must not force
   `visible = true` on it (or skip while `neighbor.is_boss()`). The fallback look
   mirrors `$Sprite2D`'s frame every frame, so A1's frames show up big for free.
   If A1's boss sheet layout differs, change the constants at the top of
   `boss_brain.gd` (one place).
3. **A4 / night tint**: glowing Mayhem effects use unshaded materials
   (`MayhemFx.make_unshaded`) and `MayhemFx.unlit(strength)` reads
   `Main/NightTint` to put a bit of night back. If A4 moves the colour grading
   off that CanvasModulate, update `MayhemFx.unlit()` (one function).
4. **B4 audio**: hook `Events.mayhem_cue` (kinds above) + `powerup_collected`,
   `boss_spawned`/`boss_defeated` (boss theme). Nothing in Mayhem plays sounds.
5. **B1 arcade**: buffs are `&"rage_shroom"` and `&"speedy_spores"`; callouts use
   style `&"epic"` (MEGA BLUE!, MEGA MAD!!, MEGA OWNED!, RAAAGE!) and the existing
   `&"crit"`, `&"troll"`, `&"hit"` for the other power-ups (see `powerup_catalog.gd`). Perk ideas like "spore explosion on KO" can call
   `get_tree().get_first_node_in_group("mayhem").spore_blast(pos, player)` or
   `Combat.blast(...)`.
6. Docs: add `mayhem_cue` to the signal table in ARCHITECTURE.md; CHANGELOG/DEVLOG
   lines; maybe a decision note "boss = brain node on the neighbor, not a new
   scene" (keeps saves, KO flow and tests; reverts cleanly at dawn).
7. Smoke-test time: my section takes ~10 s (one respawn wait at
   `Engine.time_scale = 8`). The suite has a global 120 s timeout scaled by
   time_scale: keep an eye on it once all sections land.
8. Flaky saves when several worktrees run tests at once: all of them share
   `user://` (same project name), so concurrent runs can clobber each other's
   save file ("coins and day restored" etc.). Rerun alone if that shows up.

## Gotchas
- `MayhemFx.make_unshaded()`: in Godot 4 (Compatibility) an unshaded canvas item
  skips the CanvasModulate *and* PointLight2Ds. Glowing effects use it so they stay
  readable at night without blowing out to white next to a lantern (scaling
  `modulate` by 1/tint did exactly that). The boss is unshaded at `UNLIT = 0.5`.
- Boss look tint lives in `boss_brain.tint` (tweened on enrage); windup glows use
  `look.modulate`; hit flashes keep using `self_modulate` (CLAUDE.md rule).
- The boss bar and coin flyers compute real-time deltas (`delta / Engine.time_scale`)
  so slow-mo doesn't freeze the UI.
- Summoned minions are `Helper`s with `summoned = true`: not in `enemy`/`minion`
  after KO, freed 2 s later, `_vanish()` at dawn; they still emit `helper_hired`.
