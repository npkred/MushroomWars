# v0.9 VS: local player 2 (co-op buddy, versus neighbor, split screen)

Two people on one machine. **Co-op**: player 2 is a second red mushroom (the Buddy)
who farms, chops, opens doors and fights next to you. **Versus**: player 2 IS the evil
blue neighbor at night and tries to flatten your Town Hall. Solo play is unchanged:
nothing of this exists until the session is co-op / versus and a second player joins.
Tests: `tests/sections/40_vs.gd` (SMOKE_ONLY=40_vs). Screenshots: `tests/shots/v09_vs.gd`.

## Who is who

- **Session mode** (`GameState.session_mode`, lead groundwork): `&"solo"`, `&"coop"`,
  `&"versus"`. Not saved. Set by the new-run panel (ONB), by the pause menu's
  **PLAYER 2** button (below), or by a pad joining while solo (= co-op; back to solo
  when it leaves).
- **Devices** (`Controls`, lead groundwork + PAD): player 2 = the `p2_*` actions on
  `Controls.p2_pad`. Player 2 code only asks `Controls.get_move(2)`, `get_aim(2)`,
  `is_pressed(2, action)`; buttons are polled once per physics frame with our own edge
  detection, so presses between frames and `Input.action_press("p2_...")` in tests work.
- **`Main/Players`** (`scenes/coop/local_players.gd`, group `local_players`) is the
  one place that decides, in `sync()` (idempotent; runs on `session_mode_changed`,
  `local_player_joined/left`):

  | session | player 2 joined | what exists |
  |---|---|---|
  | solo | - | nothing (exactly v0.8) |
  | coop / versus | no | the join banner |
  | coop | yes | a `Buddy` next to player 1, split screen, P2 panel, P1/P2 name tags |
  | versus | yes | a `NeighborPilot` child on the Neighbor, split screen, P2 panel, tags |

## Joining, leaving, unplugging

- Banner (`scenes/coop/ui/p2_banner.gd`, CanvasLayer 19, runs while paused): "PLAYER 2:
  press A on a controller" (versus: in blue) while the session wants a player 2.
- **A or START** (`GameConfig.P2_JOIN_BUTTONS`) on a pad that is not player 1's last pad
  (`Controls.get_p1_last_pad()` as of the frame before, new `[VS]` accessor) joins:
  `Controls.join_player2_keeping(dev, p1_pad_before)` (`[VS]`: player 1 keeps the pad
  they used, whichever `_input` sees the join press first).
  The press is marked handled and player 1's actions are released (every pad drives
  player 1 while solo, so the join press would otherwise stick as "held E").
- **Enter** joins player 2 on the **shared keyboard** (`Controls.join_player2_keyboard()`,
  `[VS]` section of `controls.gd`): fake device `Controls.KEYBOARD_P2` (99), keys
  `Controls.P2_KEYS` (arrows move; `.`/Num0 attack, `/`/Num. dodge, Enter/NumEnter use,
  `;`/Num1 reload, `'`/Num2 switch weapon, `,`/Num3 special). The arrows are taken off
  player 1's move actions meanwhile and given back when player 2 leaves (or a pad takes
  over). `Controls.p2_prompt(action)` names keys or pad buttons for player 2.
  Caveat: `Controls._apply_bindings()` (PAD) wipes p2_ events; if PAD calls it while a
  keyboard player 2 plays (rebinding), they must rejoin.
- **Pad unplugged** (`Input.joy_connection_changed`, player 2's pad, not the keyboard):
  the game pauses with a card "PLAYER 2'S CONTROLLER IS GONE". Plugged back in = play
  on; A on another pad = that pad is player 2 now; player 1's pause button = play on
  alone (session -> solo).
- **Pause menu**: `Main/Players` adds a `Player2Button` ("PLAYER 2: OFF / CO-OP /
  VERSUS", cycles) to `HUD/PausePanel/VBox` before `SaveQuitButton` at runtime (no edit
  of the ONB-owned hud.tscn). Picking OFF drops player 2. If ONB restructures the
  pause menu, the button is skipped quietly (look for `_add_pause_entry()`).

## Co-op: the Buddy (`scenes/coop/buddy/`, `class_name Buddy`)

A CharacterBody2D like the player (layer 2, mask 9), groups `red_helper` (raiders,
minions and the neighbor target it) and `buddy`. Spawned into `Overworld/YSort` at
player 1 + `BUDDY_SPAWN_OFFSET`; not saved (it comes back on load if player 2 is still
joined).
- **Moves** with the left stick (`GameState.get_move_speed_with(weapon)`), **rolls**
  (B: player's dodge numbers, i-frames, "DODGED!"), **aims** with the right stick or
  where it walks, with **aim assist** (`BUDDY_AIM_ASSIST_DEG` for guns,
  `BUDDY_MELEE_ASSIST_DEG` for swings) toward hittable enemies.
- **Weapons**: the village's owned weapons, its own pick (RB cycles, starts with player
  1's), its own magazines/reload (Y); melee and bow like the player, guns through
  `Bullet.spawn(..., RED)` + `Events.gun_fired` from its muzzle. Hit rules:
  `Combat.try_hit(..., quiet = true)` (no "No fighting in daylight!" toast for
  player 2), so `Combat.is_player()` is false: no shake/hit-stop for its hits.
- **Uses** (A, hold A repeats): crop spots (plant / water / harvest / steal at night),
  trees (chop), doors, loot chests and supply crates (`Buddy.USABLE_SCRIPTS`; the shop,
  town board, build lots stay player 1's, they open menus that take player 1's input).
  The prompt shows player 2's button ("[A] Plant ...").
- **HP** `GameState.get_buddy_max_hp()` = player max HP x `BUDDY_HP_MULT` (upgrades and
  perks count). KO -> invisible, out of `red_helper`, `Events.local_player_downed(2)`,
  back after `BUDDY_RESPAWN_SEC` at player 1's spawn (Town Hall) +
  `BUDDY_RESPAWN_OFFSET`, full HP (`local_player_respawned(2)`). Heals at dawn.
- **Doors**: player 2 always goes with player 1. On `Events.travel_requested` the Buddy
  freezes; on `Events.area_changed` it is put next to player 1 in the new area
  (`Buddy.enter_area()`: walk rect, lantern, out of `red_helper` indoors) and unfreezes
  after the fade. A Buddy using a door moves both. Player 1 respawning outdoors pulls
  the Buddy out of a room too. **No `main.gd` edit was needed.**
- **Art**: `CharacterLook` sheet `&"buddy"` once it is in `CharacterLook.CHARACTERS`
  and `assets/sprites/characters/hd/buddy.png` exists (ID stream); until then the
  player sheet with `buddy_cap.gdshader` (hue-shifts the red cap to yellow-orange,
  `BUDDY_CAP_HUE_SHIFT`). A "P2" name tag over its head (`NameTag`), a lantern at night.

## Versus: player 2 drives the neighbor (`scenes/coop/versus/neighbor_pilot.gd`)

`NeighborPilot` ("Pilot") is a child of the Neighbor; `Neighbor._physics_process` asks
`pilot.drive(delta)` right after the MEGA BLUE check (true = player 2 moved him, the AI
skips its turn). Night: always player 2's. Day: no fighting; player 2 may walk (and
roll) him; his AI farms again `VS_DAY_HANDBACK_SEC` after the last input.

| Button | What |
|---|---|
| left stick | walk, `get_vs_neighbor_speed()` (= his speed x `VS_NEIGHBOR_SPEED_MULT`, x rage) |
| right stick | aim (else he aims where he walks / faces) |
| attack (X/RT) | his glow tell `get_vs_windup_sec()` (difficulty x `VS_WINDUP_MULT`), then a hit in a circle in front (`VS_SWING_REACH`, `Combat.ENEMY_ATTACK_MASK` + `Combat.try_hit_red`: you, villagers, the Buddy, buildings, defenses), his melee damage. Again within `VS_COMBO_WINDOW_SEC` after a hit = quick follow-up (`DUEL_COMBO_WINDUP_SEC`), up to `VS_COMBO_HITS`. Cooldown `VS_ATTACK_COOLDOWN` |
| dodge (B/LT) | his v0.8 dodge roll (i-frames, "DODGE!"), also out of his own tell/aim; `VS_DODGE_COOLDOWN` |
| special (LB) | spore bomb `VS_BOMB_THROW_RANGE` ahead, snapping to a red-side character in the `VS_BOMB_ASSIST_DEG` cone; `VS_BOMB_COOLDOWN`; works on every difficulty |
| switch weapon (RB) | fists <-> blaster once he has one (`has_gun()`: night >= his gun night). In blaster mode attack = his laser tell `VS_GUN_AIM_SEC` (stick steers it until it locks), then his burst; `VS_GUN_COOLDOWN`; `VS_GUN_ASSIST_DEG` |

Presses that come too early (tell, roll, cooldown) are buffered `VS_INPUT_BUFFER_SEC`.
His AI tricks (auto-dodge, lunge, strafe, AI bombs) are off while piloted:
`NeighborDuel._can_act()` checks `Neighbor.is_piloted()`. Rage still happens (passive).
**No MEGA BLUE while piloted** (`_maybe_hulk_out()` returns): player 2 would lose
control for a whole blood-moon night. (Driving MEGA BLUE = stretch goal, not done.)
Small hooks in the DUEL scripts: `Neighbor._gun_step(delta, auto = true)` (false = never
starts an aim), `NeighborDuel.player_roll(dir, cooldown)`, `player_throw(point)` (the
throw's wind-up got split into `_begin_throw(toward)`; the AI path is unchanged).

**Scoring** (`Main/Players.p1_points / p2_points`, `Events.versus_score_changed`,
shown in the P2 panel): player 2 gets `VS_POINTS_P1_KO` per player 1 KO (any blue-side
KO counts), `VS_POINTS_WRECK` per wrecked building, `VS_POINTS_TOWN_HALL` + "BLUE
WINS!" when the Town Hall falls (that is the normal game over). Player 1 gets
`VS_POINTS_NEIGHBOR_KO` per neighbor/boss KO. Reset when the session mode changes.

## Camera: split screen (decision)

Tried split screen first and kept it (`scenes/coop/split_screen/split_screen.gd`):
- **Player 1's half = the root viewport itself.** Player 1's Camera2D is shifted right
  by a quarter screen (`camera.position.x`) so the player sits mid-left, and its right
  limit is pushed out by half a screen. Everything that reads the root camera keeps
  working for player 1 unchanged: mouse aim, the sky layer, ScreenFx sun rays and
  grading, `Fx.shake`, the gun kick, world-to-screen UI. No second render of player 1.
- **Player 2's half = a SubViewport** sharing the root's `World2D` (same world, same
  lights, same night CanvasModulate) with its own Camera2D (follows player 2's
  character inside its area, snaps after jumps, copies player 1's shake trauma) and its
  own sky (CanvasLayer -1 in the SubViewport, `Atmosphere.make_sky_material`). It has
  `own_world_3d = true`, so the root's WorldEnvironment (ScreenFx grading/glow) grades
  the composite once (no double grading). It renders at window pixel size
  (`size_2d_override` = half the canvas), shown by a TextureRect on CanvasLayer 1
  (below ScreenFx 2 and the HUD 3+), with a 6 px seam.
- **Night tint**: CanvasModulate is one per canvas, Main sets it for player 1's area.
  When the halves are in different places (versus: player 1 in the Town Hall, the
  neighbor outside) `split_view.gdshader` multiplies player 2's half by (wanted tint / canvas
  tint) below the sky line.
- `Main/Players.split_enabled = false` gives one shared camera on player 1 (fallback,
  tests). Leaving player 2 restores player 1's camera exactly (position + limit).
Why not a shared zoomed-out camera: the 2x follow camera is the game's look (decision 0006);
zooming out far enough for a versus duel across the map (3360 px) would make
everything tiny, and versus players are usually far apart.

Known limits (fine for now, listed for later polish):
- Player 1's HUD spans the whole screen (top-right bars sit over player 2's half); the
  P2 panel is bottom-right. ScreenFx vignette spans the whole screen.
- Score pops, coin flyers, positional audio and Atmosphere weather particles follow
  player 1's view (they read the root camera).
- In the right half, world sprites that overlap the sky band are not tint-corrected
  when the halves are in different areas (rare: tall trees at the top).
- Player 1's gun camera lead in `player.gd` assumes the player is at screen centre
  (PAD/G1 code): with split screen the lean is a little off-centre. Harmless.
- Two halves = the world is drawn twice: expect ~1.6x GPU time in two-player.
- Meta-layer toasts (medal get) sit bottom-right over the P2 panel for a few seconds.

## Steam Remote Play Together

Remote Play Together streams the host's screen and audio to the friend and sends the
friend's controller to the host as a **virtual local gamepad** (Steam Input/XInput).
To the game it is exactly a second local pad, so everything here works as-is: the
friend presses A, joins as player 2, sees the full screen (both halves). Notes for SHIP:
- Steamworks: tick "Remote Play Together" + "Shared/Split Screen" (co-op and PvP) in
  the app's categories; no SDK call is needed for this.
- Guest keyboard/mouse is merged into the host's: recommend a pad for the guest (the
  shared-keyboard player 2 works but both type on "one" keyboard).
- When the guest leaves, their virtual pad disconnects: the "controller gone" card
  pauses the game; the host presses pause to play on alone or invites someone else
  (their pad presses A).
- Versus over the internet has the guest's stream latency (tells are 0.2-0.35 s; the
  input buffer helps). Co-op is the friendlier mode for Remote Play.

## Screenshots

`tests/shots/v09_vs.gd` (xvfb, see its header): vs_00 join banner, vs_01/02 co-op
farming + watering, vs_03 co-op apart (buddy chopping in the homestead), vs_04 co-op
night fight, vs_05 versus wind-up, vs_06 spore bomb, vs_07 roll, vs_08 versus with
player 1 indoors (per-half night tint), vs_09 pause menu with PLAYER 2 button, vs_10
controller-gone card, vs_11 back to solo (one camera).

## Files

- `scenes/coop/local_players.gd` (stub filled; `Main/Players`), `local_players.tscn` unchanged.
- `scenes/coop/buddy/buddy.gd|.tscn`, `buddy_cap.gdshader`
- `scenes/coop/versus/neighbor_pilot.gd`
- `scenes/coop/split_screen/split_screen.gd`, `split_view.gdshader`
- `scenes/coop/ui/p2_hud.gd` (CanvasLayer 3 "P2Hud", panel bottom-right),
  `p2_banner.gd` (CanvasLayer 19), `scenes/coop/name_tag.gd` (`NameTag`)
- Small edits: `neighbor.gd` (pilot hook, `_gun_step(auto)`, no hulk-out while piloted,
  `[VS]` section), `neighbor_duel.gd` (`_can_act` + piloted, `player_roll/throw`,
  `_throw_point`), `controls.gd` `[VS]` section, `GameConfig`/`GameState`/`Events` `[VS]`
  markers.

## Merge notes (for the lead)

- **ARCHITECTURE.md signals** (Events `[VS]`): `local_player_downed(player)`,
  `local_player_respawned(player)`, `p2_health_changed(current, maximum)`,
  `versus_score_changed(p1_points, p2_points)`, `split_screen_changed(on)`.
  Classes: `Buddy`, `NeighborPilot`, `SplitScreen`, `P2Hud`, `P2Banner`, `NameTag`.
  Groups: `local_players`, `buddy`.
- **ID stream**: when the `&"buddy"` sheet lands, add it to `CharacterLook.CHARACTERS`
  and the Buddy switches to it by itself (drops the cap shader).
- **ONB**: the new-run panel can just call `GameState.set_session_mode()`; the banner
  and joining are automatic. The pause button is injected at runtime (see above).
- **PAD**: `Controls.get_p1_last_pad()`, `join_player2_keeping()`, `join_player2_keyboard()`, `is_keyboard_player2()`,
  `p2_prompt()`, `KEYBOARD_P2`, `P2_KEYS` live in the `[VS]` section. `prompt(action, 2)`
  returns "" for a keyboard player 2; use `p2_prompt()`.
- `tests/sections/40_vs.gd` exists next to `40_world.gd` (both run; names sort fine).
- No input actions, autoloads, project settings or main.tscn changes were needed.
- CLAUDE.md gotcha candidates: "Player 2 code asks `Controls` (`get_move(2)`,
  `is_pressed(2, a)`), polled per physics frame; tests press `p2_*` actions and wait
  physics frames, not process frames." and "Versus: the neighbor's AI tricks are off
  while `Neighbor.is_piloted()`; no MEGA BLUE then."
  And: "Canvas-item shaders (Godot 4.7 compat): in `fragment()` COLOR already holds the
  texture, so `texture(TEXTURE, UV) * COLOR` squares it (darker, contrasty). Pass the
  vertex colour through a `varying` set in `vertex()` instead (see `split_view.gdshader`)."
