# v0.10 ARMS: build mode, walls, traps, the guard snail, arrows that run out

Stream ARMS of the v0.10 swarm (`docs/swarm/BRIEF_v10.md`, section "ARMS"). Built as the
"finish fast" core set: the simplest version of each item that works and is tested. The
cuts are listed below.
Tests: `tests/sections/25_arms.gd`. Screenshots: `tests/shots/v10_arms.gd`.
Art: `python3 tools/render_v10_arms.py` (deterministic, about 2 seconds).

## What exists

**Build mode** (`scenes/arms/build/arms_build_mode.gd`, child `BuildMode` of the ArmsField).
- `build_mode` (B / click the left stick) switches it on and off; Esc also leaves.
- A ghost of the chosen piece: at the mouse pointer (up to `ARMS_BUILD_REACH` from you), a
  step ahead of you on keys, pushed out by the right stick on a pad. It snaps to an 8 px
  grid. Green = it fits, red = it does not, and the bar says why.
- attack places it. `switch_weapon` (Q / RB) = next piece, `weapon_prev` (LB) = previous,
  `weapon_1..3` pick one, `reload` (R / Y) turns a wall (along the lane / across it).
- E keeps its normal use. E on a piece picks it up: you get back the price times what is
  left of it (HP of a wall, charges of a trap).
- Player 1 only. Refused indoors, while knocked out, while a menu is open and while the
  tutorial is active. Opening a menu, a door or a knock-out ends it. While it is on, a held
  trigger does not fire a gun (`ArmsBuildMode.is_on()`).
- By day and at night, same speed.

**The bar** (`scenes/arms/ui/arms_build_bar.gd`, own CanvasLayer 3): 800x70, anchored
bottom-centre = x 560..1360, y 860..930 on the 1920x1080 UI. Only while build mode is on,
no menu is open and the tutorial is not active. Shows the pieces with their keys (locked
ones with the Town Hall level they need), the name, what it does or why the ghost is red,
the keys, the price and "standing / cap".

**Pieces** (`scenes/arms/pieces/`; origin = bottom-centre of the footprint):

| Piece | Price | Unlock | What it does |
|---|---|---|---|
| Log Wall `wall` | 6 wood | Lv 1 | Solid (StaticBody2D `Body`, layer bit 8), 110 HP, footprint 58x14 or turned 14x44. Group `red_defense`: raiders pick it like any defense and bullets of both sides stop at it. Blue walkers that are no raiders (the neighbor, minions, MEGA BLUE) wear it down while they stand against it (9 per 0.8 s, the boss x4), so nothing can be walled off for good. At 0 HP it is gone. Walls still standing are whole again at dawn. |
| Spike Trap `spike_trap` | 12 coins + 4 wood | Lv 1 | Not solid, cannot be hurt. At night whoever steps within 21 px gets 14 damage and walks at 45% speed for 2.5 s. 6 snaps (0.8 s apart), then it is gone. |
| Bomb-Shroom `mine` | 30 coins | Lv 2 | At night the first enemy within 34 px lights a 0.4 s fuse, then `DefenseBase.explode()`: `Events.explosion` (team RED), 60 damage with falloff in 96 px. One use. |

Where a piece may stand is `ArmsField.get_spot_problem()`: x below 1050, inside the walk
area, `Nav.is_walkable`, not on a farm field, a building lot, a doorway, an exit marker,
another piece, close to something you use with E, or anything solid (physics layers 1 and
8); walls also not on top of somebody. Whether you may place one at all is
`GameState.get_arms_problem(kind)` ("" = OK): Town Hall level, the cap, the money.

**Cap**: `GameConfig.ARMS_PIECE_CAP` = 6 / 9 / 12 / 16 / 20 pieces at village level 1..5.

**Guard snail** (`scenes/arms/snail/guard_snail.gd`): the shop upgrade `arms_guard_snail`
(60 coins, bought once, category HOUSE). 260 HP, speed 34. By day it waits beside the Town
Hall. At night it crawls at the nearest enemy within 240 px of its post and bites (9 damage
every 1.1 s, `Combat.try_hit_defense`). The blue side can hurt it; knocked out it hides in
its shell and is back at its post, whole, at dawn.

**Quiver** (`scenes/arms/arms_quiver.gd`): the bow holds 12 arrows. A shot takes one. R (or
shooting an empty bow) makes arrows from wood: 4 arrows per wood, as many as are missing
and you can pay for, after 0.9 s. Full again at dawn, after a respawn and from a supply
crate (`Player.refill_ammo()`). The weapon panel hears it through
`Events.ammo_changed(&"bow", arrows, capacity, crafting)`; `ArmsQuiverChip` draws it on the
weapon card.

**Bow**: damage 12 -> 15, cooldown 0.7 -> 0.6, reach 560 -> 600, arrow speed 750 -> 800.

## Files
- `scenes/arms/`: `arms_field.gd` (+ `.tscn`, the groundwork slot), `arms_catalog.gd`,
  `arms_snare.gd`, `arms_quiver.gd`, `build/arms_build_mode.gd`, `ui/arms_build_bar.gd`,
  `ui/arms_quiver_chip.gd`, `pieces/arms_piece.gd`, `arms_wall.gd`, `arms_trap.gd`,
  `spike_trap.gd`, `mine.gd`, `snail/guard_snail.gd`.
- `data/upgrades/arms_guard_snail.tres`, `data/weapons/bow.tres`.
- `assets/sprites/arms/hd/*.png` from `tools/render_v10_arms.py`.
- Under my markers: `data/game_config.gd` (all numbers), `scripts/autoload/game_state.gd`
  (`get_arms_*`, `get_wall_shove_damage`, `has_snail`, `get_snail_*`, `get_arrow_*`,
  `get_arrows` / `set_arrows`), `scripts/autoload/events.gd`, `audio.gd` `CUE_SOUNDS`,
  `upgrade_catalog.gd` `PATHS`.
- `scenes/characters/player/player.gd`: five one-line hooks marked `# v0.10 [ARMS]`
  (`_perform_attack`, `reload`, `refill_ammo`, `_emit_ammo`, `is_trigger_held`).
- Not edited: `raider.gd`, `building_catalog.gd`, `scenes/village/defenses/**`,
  `scenes/combat/**`.

## Contract names
- Used as the brief names them: `Medals.bump("traps_sprung")`, `("walls_placed")`,
  `("snail_kos")`, `("arrows_crafted", n)`; `Events.progress_made.emit(&"trap", 1)`;
  `Arcade.modify(base, &"trap_damage")` (trap and mine damage) and `&"arrow_capacity"`;
  `Events.nav_changed` when a wall appears and when it goes.
- Also read: `Arcade.modify(..., &"defense_damage")` (snail bite) and `&"reload"` (time to
  make arrows).
- New signals (for the table in `docs/ARCHITECTURE.md`): `build_mode_changed(active)`,
  `arms_piece_placed(kind, world_position)`, `arms_piece_removed(kind, world_position)`,
  `trap_sprung(kind, world_position)`.
- New groups: `arms_field`, `arms_piece`, `arms_wall`, `arms_trap`, `guard_snail`,
  `arms_quiver`. Walls, traps and the snail are in `red_defense` (their KOs count as
  defense KOs in Medals); only walls and the snail have `take_damage`.
- Save: `GameState.get_extra(&"arms")` = `{"pieces": [{"k", "x", "y", "t", "hp", "u"}],
  "arrows": n, "hint": 1}`. `k` kind, `t` 1 = turned, `hp` walls, `u` charges left. The
  snail is the upgrade level. No `SAVE_VERSION` bump.
- API for other streams: `ArmsField.place(kind, pos, turned := false, pay := true)`,
  `get_place_problem()`, `get_spot_problem()`, `pieces()`, `count(kind)`, `piece_at()`,
  `remove_piece()`, `clear()`; `ArmsSnare.slow(body, factor, seconds)`;
  `ArmsBuildMode.is_on()`.

## Cut (not built)
- The sticky trap.
- The snail's slime trail; snail upgrades (one level); the snail's HP is not saved.
- Repair with E (E only picks up). Used-up traps and broken walls are simply gone.
- Slower building at night.
- Any `raider.gd` hook: raiders treat a wall as a defense target, they do not "walk
  around or break" by choice. With the straight-line `Nav` stub they may also just push
  against a wall that is not their target.
- Placing with interact: only attack places (E stays free for picking up).
- Damaged / wrecked / sprung art, crawl and bite frames for the snail, a glow for the mine.
- A bigger-quiver upgrade. The perk name `arrow_capacity` is read, nothing sells it.
- Co-op: build mode is player 1's; the buddy's bow (`buddy.gd`) still never runs out.
- The tutorial does not teach build mode. One `show_message` hint the morning of day 2.

## Gotchas
- A static function on a script class must not be called `reload`, and a method must not
  be called `snapped`: `GDScript.reload()` and the global `snapped()` win.
- The pad press that takes player 1 over from the keyboard does not open build mode
  (`_pad_wake_frame` in `arms_build_mode.gd`). `66_pad` and `tests/shots/v09_pad.gd` press
  L3 as their "any pad button"; without this they open build mode and `66_pad` fails. If
  you would rather change the test, delete those lines.
- The quiver chip is added at runtime as a child of the HUD's `%WeaponCard` (`hud.gd` is
  not edited). Cleaner later: let `WeaponCard` draw ammo for any weapon whose stored
  magazine size is above 0, then delete `arms_quiver_chip.gd` and `_attach_chip()`.
- `Player.refill_ammo()` also runs on load, so a loaded game starts with a full quiver.
- Walls block bullets of both sides, yours too.
- The ArmsField notices a new game or a loaded save in `_process` (the `pieces` array is
  another object) and rebuilds its nodes.
- Balance is untested in play: raiders prefer `red_defense` targets (weight 0.9), so a row
  of walls is a strong decoy.

## Sounds wished for
Mapped to existing sounds for now (`CUE_SOUNDS`): `arms_wall_break` (building_wreck),
`arms_trap_snap` (impact_wood), `arms_snail_bite` (chop), `arms_arrows` (reload_end).
Reused cues: `hammer`, `barricade_hit`, `bomber_fuse`, `dry_fire`, `turret_build`,
`ui_open` / `ui_close` / `ui_tab` / `ui_deny`. Own sounds would help for: a wall
breaking, the trap's snap, the snail's bite, whittling arrows, placing a piece.

## Merge steps for the lead
1. `player.gd`: keep the five `# v0.10 [ARMS]` lines.
2. Add the four signals to `docs/ARCHITECTURE.md`; CHANGELOG / DEVLOG lines.
3. Run `tools/i18n.py extract`: new texts are the piece names and hints, the placement
   problems, the bar ("PIECES", the keys line), the quiver chip, the snail and arrow
   messages, the upgrade's name and description.
4. `[B]` and `[R]` / `[Q]` / `[Space]` in the bar go through `Controls.fill_prompt()`.
5. If PATH's grid lands: walls already emit `Events.nav_changed`; `get_spot_problem()`
   already asks `Nav.is_walkable()`, and the snail walks with `Nav.next_point()`.
6. If DAY wants medals or goals for these: the stats above are bumped already.
