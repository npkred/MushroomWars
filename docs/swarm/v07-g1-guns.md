# v0.7 G1 Guns: ammo, reloads, mouse aim, recoil, flashes, casings, explosions

Branch `swarm7/g1-guns`. The player's six guns now play like an old Miniclip
top-down shooter: magazines and reloads, mouse aim (or keyboard + aim assist),
hold-to-fire automatics, a minigun that spins up, recoil that shoves you and
kicks the camera, muzzle flashes that light up the night, tracers, brass that
bounces on the grass, sparks/splinters/dust on impact, and rockets that leave a
smoke trail and blow up into a **mushroom cloud**. All guns, icons and effects are
pre-rendered by a new deterministic tool, `tools/render_guns.py`.

## How it plays

| | Pistol | Boomstick | Spore-Matic SMG | Cap Rifle | Boom Tube | Shroom Shredder |
|---|---|---|---|---|---|---|
| slot | 1 | 2 | 3 | 4 | 5 | 6 |
| damage | 16 | 9 x 7 pellets | 8 | 50, pierces 3 | 70 blast r130 | 7 |
| cooldown s | 0.22 | 0.72 | 0.075 (auto) | 0.7 | 0.9 | 0.05 (auto, 0.55 s spin-up) |
| magazine / reload s | 9 / 0.85 | 5 / 1.35 | 32 / 1.35 | 5 / 1.6 | 2 / 1.8 | 200 / 3.0 |
| reach px / speed | 640 / 1700 | 380 / 1350 | 540 / 1650 | 1100 / 2600 | 820 / 720 | 620 / 1800 |
| move speed | 1.0 | 0.95 | 1.0 | 0.95 | 0.85 | 0.6 |

(Costs and unlock levels unchanged. All in `data/weapons/<id>.tres`.)

- **Ammo**: every gun has its own magazine (`player._mags`, kept while you swap).
  Infinite reserve: only the magazine matters. **R** reloads, an empty magazine
  reloads by itself, a trigger pull while empty/reloading clicks (`dry_fire`).
  Swapping away cancels that gun's reload. **Dawn refills every gun** (also on
  respawn); `player.refill_ammo()` does the same (supply crates).
- **Aim**: aims at the mouse for `GUN_MOUSE_AIM_SEC` after it moved/clicked, else
  along your walk direction, where a light **aim assist** (cone `GUN_AIM_ASSIST_DEG`,
  `GUN_AIM_ASSIST_RANGE` x reach) locks onto the best hittable target (red marker).
  `player.aim_assist = false` turns it off. The camera leans a little toward the mouse.
- **Firing**: click/Space fires once; automatics (SMG, minigun) keep firing while
  held. Presses are buffered (`GUN_INPUT_BUFFER_SEC`) so a click just before the
  gun is ready still fires. A **swap** takes `GUN_SWAP_SEC` (the shot waits for it).
  Single-bullet guns have **bloom** (first shots tight, spread opens over
  `GUN_BLOOM_SHOTS`). Pellets spread evenly with a deterministic jitter.
- **Never fires** while a menu is open (`Events.menu_visibility_changed(true)`; a
  held button stays blocked until released) or when the click lands on a UI control
  (`player.is_mouse_over_ui()`; full-screen click-through layers don't count).
- **Feel**: recoil pushes you back (`recoil`), the camera kicks (`GUN_KICK_*`),
  shake per shot (`shake`), the gun slides back and climbs, heavy guns pop the
  body. Hits shake less for guns that fire often and only semi-autos hit-stop
  (`Combat.try_hit_feel`). Heavy guns slow you (`move_speed_mult`).
- **Hotbar**: keys **1-6** = `WeaponCatalog.SLOTS` (pistol, shotgun, smg, rifle,
  rocket, minigun); an unowned slot says "No X yet!"; pressing the slot of the
  gun in your hand switches back to the previous weapon. **Q** still cycles all
  owned weapons (melee too).
- **Strength upgrade on guns**: +`GUN_STRENGTH_PCT_PER_POINT` (2%) per strength
  point on EACH bullet/pellet (`GameState.get_gun_damage`), so a shotgun doesn't
  get +5 x 7.
- **Fat bullets**: characters only have small feet shapes, so when a bullet's
  centre line misses, two side lines `GUN_BULLET_RADIUS` (10 px; BLUE bullets
  `GUN_ENEMY_BULLET_RADIUS` 5 px) either side still catch a character (never a
  building). Opts key `"radius"` overrides it.
- **Other shooters** (guards, militia, turrets) fire RED bullets too: `bullet.gd`
  never touches `shooter` directly (`_source()` = null once the shooter is freed)
  and only the player's own shots shake / hit-stop (`_hit_feel()`); muzzle flash,
  recoil, kick and ammo live in `player.gd`, so they only happen for your shots.

## Looks

- Guns are held at bullet height (`BULLET_DRAW_HEIGHT`) so tracers leave the
  muzzle; the gun flips/sorts behind the body when aiming up. Reload animations:
  the pistol twirls, the others dip and bounce. The minigun's barrels turn
  (`guns/minigun_spin.png`, 4 frames) as it spins.
- **Muzzle flash** (`WeaponPivot/WeaponSprite/MuzzleFlash`, additive, 3 frames per
  kind) + one `MuzzleLight` (PointLight2D, only lit for a few frames).
- **Tracers** (`bullet.gd` `_draw`): additive streaks per kind (bullet, pellet,
  long white slug + a fading slug trail), hidden inside the gun (`muzzle_px`).
  BLUE bullets: slow glowing blue plasma bolts (easy to see and dodge).
- **Casings** (`GunWorldFx`, pooled, max `GUN_CASINGS_MAX`): brass / red shells fly
  out of the ejection port, bounce three times (fake height + shadowless sprite),
  lie still, fade after `GUN_CASING_LIFE_SEC`. `shell_drop` cue on the first bounce.
- **Impacts** (`GunFx.impact`): flesh = sparks + spores, wood = splinters + sparks,
  ground = dirt + dust.
- **Rocket**: sprite + flickering additive flame + a CPUParticles2D smoke trail
  that stays in the world after the hit; back blast smoke + flash behind you.
- **Explosion** (`GunFx.explosion`, drawn by `GunWorldFx` for EVERY
  `Events.explosion`): 12-frame fire layer (unshaded) over a lit smoke layer: white
  flash, fireball, then a rising **mushroom cloud** (cap + stem + dust skirt) that
  breaks up; one PointLight2D for 0.5 s, the ground ring (radius), debris + embers,
  a scorch decal that fades after `GUN_SCORCH_SEC`, distance-scaled shake, and a
  screen flash for big ones.
- **Crosshair cursor** (`GunCursor`): `fx/crosshair.png` while a gun is out and the
  game runs (arrow for pause/menus/game over). Off when headless.
- Reload bar (yellow) under the health bar + aim-assist marker: `GunOverlay`.

Light budget: the muzzle light + one per explosion for 0.5 s (16-lights rule).
Particles are CPU, few and short; casings are pooled sprites.

## API for other streams

- `Bullet.spawn(parent, shooter, from, dir, damage, team, opts)` unchanged; opts
  keys: speed, range, crit, pierce, explosion_radius, knockback, kind
  (`&"bullet" | &"pellet" | &"slug" | &"rocket"`), weapon_id, **muzzle_px** (no
  tracer for the first N px), **radius** (hit lane half-width).
- `GunFx` (static, autoload-free): `muzzle_flash(parent, pos, dir, &"small"|&"big"|&"rocket", size)`,
  `impact(parent, pos, surface, dir, strength)`, `smoke_puff(parent, pos, dir, amount)`,
  `explosion(parent, pos, radius)` (don't call it for your blasts: emit
  `Events.explosion` and `GunWorldFx` draws it; call `GunWorldFx.ensure(parent)`
  once if nothing else did: explosive bullets do it themselves). `GunFx.ADD` /
  `GunFx.UNSHADED` materials, `GunFx.rand01()` (own random stream for looks).
- `GunWorldFx.ensure(ysort)` -> the shared node (group `gun_world_fx`):
  `eject(port, ground_y, side, shell)` throws a casing (villagers/turrets may use it).
- Player: `has_gun_out()`, `get_ammo(id = equipped)`, `is_reloading()`,
  `get_reload_progress()`, `reload()`, `refill_ammo()`, `select_slot(1..6)`,
  `get_shot_dir()`, `get_muzzle_position()`, `get_assist_target()`,
  `is_mouse_aiming()`, `is_mouse_over_ui()`, `is_menu_open()`, `aim_assist`.
- `WeaponCatalog.SLOTS`, `get_slot_weapon(slot)`, `get_slot_of(id)` (U1 hotbar).
- `WeaponData` new fields: `knockback`, `grip`/`muzzle`/`eject` (rig, written by
  render_guns.py), `casing`, `flash`, `flash_scale`.
- `GameState` (G1 section): `get_gun_damage(weapon)` (per bullet/pellet),
  `get_gun_cooldown(weapon)`, `get_gun_knockback(weapon, crit)`,
  `get_move_speed_with(weapon)`.
- `Combat` (new functions only): `try_hit_feel(body, damage, attacker, crit, from,
  knockback, shake, hit_stop)` and `blast_all(center, radius, damage, knockback,
  attacker, direct)` (blast() + any-time targets by day + the thing the rocket hit,
  e.g. the blue house).

## Events / cues

No new signals. Emits: `gun_fired(id, muzzle_pos, RED)`, `ammo_changed(id, in_mag,
size, reloading)` (non-guns: `(id, 0, 0, false)`), `reload_started(id, sec)`,
`reload_finished(id)`, `bullet_impact(pos, surface)` (flesh/wood/ground),
`explosion(pos, radius, team)`, `sfx_cue`: `dry_fire`, `shell_drop`,
`minigun_spin` (when the spin-up starts), `weapon_swap`. No `Audio.play()` calls.

## Numbers (`data/game_config.gd`, G1 section)

`GUN_MIN_COOLDOWN`, `GUN_STRENGTH_PCT_PER_POINT`, `GUN_SWAP_SEC`,
`GUN_INPUT_BUFFER_SEC`, `GUN_MOUSE_AIM_SEC`, `GUN_AIM_ASSIST_DEG/RANGE`,
`GUN_HOLD_FORWARD`, `GUN_KICK_PER_RECOIL/RETURN`, `GUN_CAMERA_LEAD/_MAX`,
`GUN_BLOOM_MIN/SHOTS/RECOVER`, `GUN_SPIN_DOWN_MULT`, `GUN_DRY_FIRE_REPEAT_SEC`,
`GUN_CASINGS_MAX`, `GUN_CASING_LIFE_SEC`, `GUN_HIT_SHAKE`, `GUN_HIT_STOP_SEC`,
`GUN_SCORCH_SEC`, `GUN_BULLET_RADIUS`, `GUN_ENEMY_BULLET_RADIUS`.

## Files

- `scenes/characters/player/player.gd` (gun system), `player.tscn` (MuzzleFlash,
  MuzzleLight, GunOverlay, GunCursor nodes).
- `scenes/combat/bullet/bullet.gd` (looks, fat lanes, rocket, hit feel, explosions).
- `scenes/combat/fx/gun_fx.gd`, `gun_world_fx.gd`, `add_unshaded.tres`, `unshaded.tres`.
- `scenes/combat/gun/gun_overlay.gd`, `gun_cursor.gd`.
- `data/weapons/*.tres`, `weapon_data.gd`, `weapon_catalog.gd`.
- `tools/render_guns.py` -> `assets/sprites/weapons/hd/guns/<id>.png`, `<id>_icon.png`,
  `minigun_spin.png`, `assets/sprites/weapons/hd/fx/*` (flashes, casing, shell,
  rocket, rocket_flame, explosion_fire/smoke, scorch, crosshair). Run
  `python3 tools/render_guns.py [guns] [fx] [--preview DIR]` (~10 s); it also
  writes each gun's rig into its `.tres`. Built on `render_props.py`'s renderer.
- Shared, additions only: `data/game_config.gd`, `scripts/autoload/game_state.gd`,
  `scripts/utils/combat.gd`.
- Tests: `tests/sections/12_guns.gd` (slots, ammo per gun, R + auto reload, dry
  fire, semi vs auto, minigun spin-up, pellets, pierce, rocket blast, day rule,
  aim assist, menu block, dawn refill, gun stats). Screenshots:
  `tests/shots/g1_guns.gd` (run it with `--fixed-fps 30`, see its header).

## Gotchas

- The player runs `process_priority = 10` so its `_process` adds the gun kick and
  mouse lean to `camera.offset` AFTER `ShakeCamera` wrote the shake.
- Gun shots go through `_fire_buffer` / `_process_trigger()` in `_physics_process`
  (not `_perform_attack`). `attack()` with a gun = a trigger pull.
- `CharacterLook` shows the STRIKE frame when `_attack_cooldown` jumps: guns keep
  setting it per shot.
- Hit-stop: only semi-auto hits (`GUN_HIT_STOP_SEC`); never per SMG/minigun hit.
- `GunWorldFx` must exist before the first casing: the player creates it deferred
  (`GunWorldFx.ensure(get_parent())`); it also clears `GunFx` static caches in
  `_exit_tree` (no leaks).
- The explosion sheets are 3840x320 x2 (fire + smoke). Anchor `EXPLOSION_ANCHOR`
  (160, 250) is shared by `render_guns.py` and `gun_fx.gd`.

## For the lead (merge)

- HUD/shop show `GameState.get_weapon_damage()` (+5 per strength point): for guns
  they should show `get_gun_damage()` (per bullet) and `pellets` (U1).
- U1's HUD: `Events.ammo_changed` / `reload_*` + `player.get_reload_progress()`;
  hotbar = `WeaponCatalog.SLOTS`. Menus must emit `menu_visibility_changed`
  (the player already listens).
- F1 supply crate "ammo refill": `player.refill_ammo()`.
- S1: cues `dry_fire shell_drop minigun_spin weapon_swap` as agreed; `minigun_spin`
  fires once per spin-up (a long sound, or loop it while the minigun fires).
- G2/V1/V2 gunners: `Bullet.spawn` as before; for muzzle flashes use
  `GunFx.muzzle_flash()`; for blasts emit `Events.explosion` (+ hurt things
  yourself), GunWorldFx draws them, so don't draw a second fireball.
- No `project.godot` / `main.tscn` / docs edits. CHANGELOG/DEVLOG/ARCHITECTURE: the
  lead adds a line (new classes `GunFx`, `GunWorldFx`; no new signals).
