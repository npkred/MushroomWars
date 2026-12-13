extends RefCounted
## v0.9 [VS]: local player 2. Player 2 is simulated with a fake pad
## (Controls.join_player2(FAKE_PAD)) and Input.action_press("p2_..."):
##   co-op   the join banner, a Buddy joins (red_helper), walks, swings at night, plants,
##           goes through doors with player 1, gets knocked out and comes back, split
##           screen on (shared world, own camera, tint fix), P2 HUD, name tags
##   versus  the neighbor obeys player 2 at night (walk, swing, roll, spore bomb) and his
##           AI stops; by day the AI farms again unless player 2 walks him; scoring
##   leaving back to solo: no buddy, no pilot, one camera exactly as before
##   keyboard shared-keyboard player 2 (arrows) and player 1 gets the arrows back
## Every check ends solo with no player 2 (the next sections expect it).

const FAKE_PAD := 7
const SPOT := Vector2(300, 700)

var gs: Node
var tm: Node
var controls: Node
var events: Node
var players: Node
var player
var ysort: Node
var cam_base: Vector2


func run(t) -> void:
	await t.new_game()
	gs = t.root.get_node("GameState")
	tm = t.root.get_node("TimeManager")
	controls = t.root.get_node("Controls")
	events = t.root.get_node("Events")
	players = t.get_first_node_in_group("local_players")
	player = t.get_first_node_in_group("player")
	ysort = player.get_parent()
	t.check(players != null and players.get_parent() == t.current_scene, "Main/Players runs local player 2")

	cam_base = player.camera.position
	var camera_pos: Vector2 = player.camera.position
	var camera_limit: int = player.camera.limit_right
	await _check_solo(t)
	await _check_coop(t)
	await _check_versus(t)
	await _check_keyboard(t)
	await _check_pause_entry(t)
	_release_all()
	if controls.has_player2():
		controls.leave_player2()
	gs.set_session_mode(&"solo")
	await t.wait_frames(2)
	t.check(not controls.has_player2() and gs.session_mode == &"solo" and players.get_p2_body() == null
		and not players.is_split(), "back to solo at the end")
	t.check(player.camera.position == camera_pos and player.camera.limit_right == camera_limit,
		"player 1's camera is exactly as before")
	player.set_physics_process(true)


func _release_all() -> void:
	for a in InputMap.get_actions():
		if String(a).begins_with("p2_"):
			Input.action_release(a)


# --- Solo ------------------------------------------------------------------------------------

func _check_solo(t) -> void:
	t.check(gs.session_mode == &"solo" and not controls.has_player2(), "(solo, no player 2)")
	t.check(players.get_p2_body() == null and t.get_first_node_in_group("buddy") == null
		and not players.is_split() and not players.banner.is_join_shown() and not players.hud.visible,
		"solo: no buddy, no split screen, no banner, no P2 panel")
	var neighbor = _neighbor(t)
	t.check(neighbor.pilot == null and not neighbor.is_piloted(), "solo: the neighbor is all AI")
	t.check(player.get_node_or_null("P1Tag") == null, "solo: no P1 name tag")


# --- Co-op -----------------------------------------------------------------------------------

func _check_coop(t) -> void:
	gs.set_session_mode(&"coop")
	await t.wait_frames(2)
	t.check(players.banner.is_join_shown() and players.get_p2_body() == null, "co-op without player 2: the join banner")
	# A on player 1's own pad doesn't join; A on another pad does (real input events).
	controls._p1_last_pad = 4
	await t.wait_frames(1)
	await _push_button(t, 4, JOY_BUTTON_A)
	await t.wait_frames(2)
	t.check(not controls.has_player2() and not controls.is_pressed(1, &"interact"),
		"A on player 1's pad: no join")
	await _push_button(t, 5, JOY_BUTTON_A)
	await t.wait_frames(2)
	t.check(controls.has_player2() and controls.p2_pad == 5 and controls.p1_pad == 4
		and not controls.is_pressed(1, &"interact"), "A on another pad: it joins as player 2 (player 1's button let go)")
	controls.leave_player2()
	controls._p1_last_pad = -1
	await t.wait_frames(2)
	var joined: Array = []
	var on_split := func(on: bool) -> void: joined.append(on)
	events.split_screen_changed.connect(on_split)
	controls.join_player2(FAKE_PAD)
	await t.wait_frames(3)
	events.split_screen_changed.disconnect(on_split)
	var buddy = t.get_first_node_in_group("buddy")
	t.check(buddy != null and buddy.is_in_group("red_helper") and buddy.visible, "a pad joins: a Buddy (red_helper) is there")
	t.check(buddy != null and buddy.global_position.distance_to(player.global_position) < 120.0, "it pops up next to player 1")
	t.check(not players.banner.is_join_shown(), "the banner goes away")
	t.check(players.is_split() and joined == [true], "split screen on (split_screen_changed)")
	t.check(player.get_node_or_null("P1Tag") != null and buddy.get_node_or_null("P2Tag") != null, "P1 / P2 name tags")
	t.check(players.hud.visible and players.hud.get_lines()[0].contains("BUDDY"), "the P2 panel shows the buddy")
	if buddy == null:
		return
	t.check(buddy.health.max_health == gs.get_buddy_max_hp() and gs.get_buddy_max_hp() == gs.get_player_max_hp(),
		"the buddy has player 1's max HP (BUDDY_HP_MULT)")
	var own_sheet: bool = ResourceLoader.exists(buddy.SHEET_PATH) and buddy.look.CHARACTERS.has(&"buddy")
	t.check(buddy.uses_fallback_look() != own_sheet, "buddy art: own sheet when it exists, else the tinted player sheet")
	await _check_split(t, buddy)

	# Walking.
	player.set_physics_process(false)
	buddy.global_position = SPOT
	await t.wait_frames(1)
	var p1_at: Vector2 = player.global_position
	Input.action_press("p2_move_right")
	await t.wait_sec(0.4)
	Input.action_release("p2_move_right")
	t.check(buddy.global_position.x > SPOT.x + 50.0 and absf(buddy.global_position.y - SPOT.y) < 4.0,
		"p2_move_right walks the buddy (%.0f px)" % (buddy.global_position.x - SPOT.x))
	t.check(player.global_position == p1_at, "player 1 stays put")
	# Rolling.
	Input.action_press("p2_dodge")
	await _phys(t, 3)
	t.check(buddy.is_rolling() or buddy.is_invulnerable(), "p2_dodge rolls")
	Input.action_release("p2_dodge")
	await t.wait_sec(0.6)

	await _check_buddy_farms(t, buddy)
	await _check_buddy_door(t, buddy)
	await _check_buddy_fight(t, buddy)
	await _check_buddy_respawn(t, buddy)
	player.set_physics_process(true)

	controls.leave_player2()
	await t.wait_frames(2)
	t.check(t.get_first_node_in_group("buddy") == null and not players.is_split(), "player 2 leaves: buddy gone, one camera")
	t.check(players.banner.is_join_shown(), "still co-op: the banner asks for a player 2 again")
	gs.set_session_mode(&"solo")
	await t.wait_frames(1)
	t.check(not players.banner.is_join_shown() and player.get_node_or_null("P1Tag") == null, "solo again: no banner, no tags")


func _check_split(t, buddy) -> void:
	var split = players.split
	t.check(split.viewport.world_2d == t.root.world_2d and split.viewport.own_world_3d,
		"player 2's view shares the world (own World3D: the grading is applied once)")
	var cam: Camera2D = player.camera
	t.check(cam.position.x > cam_base.x and cam.limit_right > int(GameConfig.WORLD_RECT.end.x),
		"player 1's camera moves over to the left half")
	t.check(split.layer < 2, "the split view sits below ScreenFx and the HUD")
	await t.wait_frames(2)
	t.check(split.camera.get_screen_center_position().distance_to(buddy.global_position) < 200.0,
		"player 2's camera follows the buddy")
	var f: Vector3 = split.get_tint_factor()
	t.check(f.is_equal_approx(Vector3.ONE) or (absf(f.x - 1.0) < 0.02 and absf(f.y - 1.0) < 0.02 and absf(f.z - 1.0) < 0.02),
		"same area: no tint correction (%s)" % f)
	players.split_enabled = false
	await t.wait_frames(1)
	t.check(not players.is_split() and cam.position == cam_base, "split screen can be switched off (one camera)")
	players.split_enabled = true
	await t.wait_frames(1)
	t.check(players.is_split(), "and on again")


func _check_buddy_farms(t, buddy) -> void:
	var plot = t.get_first_node_in_group("red_plot")
	var spot = null
	for s in plot.spots:
		if s.stage == 0:
			spot = s
			break
	if spot == null:
		t.check(false, "(an empty spot to plant)")
		return
	gs.coins = 500
	buddy.global_position = spot.global_position + Vector2(0, 6)
	await _phys(t, 4)
	t.check(buddy.get_current_interactable() == spot and buddy.get_prompt().contains("[A]"),
		"the buddy targets the spot, with player 2's button in the prompt (%s)" % buddy.get_prompt())
	var coins: int = gs.coins
	Input.action_press("p2_interact")
	await _phys(t, 3)
	Input.action_release("p2_interact")
	t.check(spot.stage != 0 and gs.coins == coins - GameConfig.SEED_COST, "p2_interact plants a seed (the team pays)")
	t.check(buddy.is_busy(), "planting keeps the buddy busy for a moment")
	await t.wait_sec(GameConfig.PLANT_SEC + 0.1)
	Input.action_press("p2_interact")
	await _phys(t, 3)
	Input.action_release("p2_interact")
	t.check(spot.water > 0.0, "and waters it")
	await t.wait_sec(GameConfig.WATERING_SEC + 0.1)
	t.check(players.hud.get_lines()[3] == buddy.get_prompt(), "the P2 panel shows the buddy's prompt")


func _check_buddy_door(t, buddy) -> void:
	var shop_room = ysort.get_node("ShopInterior")
	player.set_physics_process(true)
	ysort.get_node("Shop").interact(buddy)
	await t.wait_sec(0.8)
	t.check(player.current_interior == shop_room and buddy.current_interior == shop_room,
		"a door takes both players (the buddy used it)")
	t.check(shop_room.get_bounds().has_point(buddy.global_position) and not buddy.frozen
		and not buddy.is_in_group("red_helper"), "the buddy is in the room, can move, raiders ignore it there")
	await t.wait_frames(2)
	t.check(players.split.camera.limit_left == int(shop_room.get_bounds().position.x), "player 2's camera is locked to the room")
	shop_room.get_node("ExitDoor").interact(player)
	await t.wait_sec(0.8)
	t.check(player.current_interior == null and buddy.current_interior == null and buddy.is_in_group("red_helper"),
		"out again together")
	player.set_physics_process(false)


func _check_buddy_fight(t, buddy) -> void:
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_night(), "(night)")
	var neighbor = _neighbor(t)
	neighbor.set_physics_process(false)
	neighbor.global_position = SPOT + Vector2(40, 0)
	neighbor._knockback = Vector2.ZERO
	neighbor.health.setup(1000)
	buddy.global_position = SPOT
	buddy.aim_override = Vector2.RIGHT
	gs.equip_weapon(&"fists")
	buddy.equip(&"fists")
	buddy._attack_cooldown = 0.0
	await _phys(t, 2)
	var hp: int = neighbor.health.current_health
	Input.action_press("p2_attack")
	await _phys(t, 3)
	Input.action_release("p2_attack")
	await t.wait_frames(2)
	t.check(neighbor.health.current_health < hp, "p2_attack: the buddy's swing hurts the neighbor at night")
	t.check(neighbor in t.get_nodes_in_group("enemy") and buddy.is_in_group("red_helper"),
		"enemies can target the buddy (red_helper)")
	buddy.aim_override = Vector2.ZERO
	neighbor.health.setup(gs.get_neighbor_max_hp())


func _check_buddy_respawn(t, buddy) -> void:
	var downs: Array = []
	var on_down := func(p: int) -> void: downs.append(p)
	events.local_player_downed.connect(on_down)
	buddy.take_damage(99999, null)
	await t.wait_frames(2)
	events.local_player_downed.disconnect(on_down)
	t.check(buddy.is_knocked_out() and not buddy.visible and not buddy.is_in_group("red_helper") and downs == [2],
		"knocked out: hidden, not a target (local_player_downed)")
	t.check(players.hud.get_lines()[2].begins_with("KNOCKED OUT"), "the P2 panel counts down")
	await t.wait_sec(GameConfig.BUDDY_RESPAWN_SEC + 0.3)
	t.check(not buddy.is_knocked_out() and buddy.visible and buddy.is_in_group("red_helper")
		and buddy.health.current_health == buddy.health.max_health, "back after BUDDY_RESPAWN_SEC, full health")
	t.check(buddy.global_position.distance_to(player.spawn_position) < 120.0, "at the Town Hall (player 1's respawn spot)")
	tm.advance_phase()  # morning again
	await t.wait_frames(2)
	var neighbor = _neighbor(t)
	neighbor.global_position = neighbor.home_position
	neighbor.set_physics_process(true)


# --- Versus ----------------------------------------------------------------------------------

func _check_versus(t) -> void:
	gs.set_session_mode(&"versus")
	await t.wait_frames(2)
	t.check(players.banner.is_join_shown(), "versus without player 2: the join banner")
	controls.join_player2(FAKE_PAD)
	await t.wait_frames(3)
	var neighbor = _neighbor(t)
	var pilot = neighbor.pilot
	t.check(pilot != null and neighbor.is_piloted() and t.get_first_node_in_group("buddy") == null,
		"a pad joins in versus: player 2 drives the neighbor (no buddy)")
	t.check(players.is_split() and players.split.target == neighbor, "split screen: player 2's half follows the neighbor")
	t.check(players.hud.get_lines()[0].contains("NEIGHBOR") and neighbor.get_node_or_null("P2Tag") != null,
		"P2 panel + P2 tag on the neighbor")
	if pilot == null:
		return
	player.set_physics_process(false)
	player.global_position = SPOT + Vector2(-300, 0)

	# Night: his AI stands still without input, player 2 walks him.
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_night(), "(night)")
	neighbor.global_position = SPOT
	neighbor._knockback = Vector2.ZERO
	neighbor.duel.reset()
	await t.wait_sec(0.3)
	t.check(neighbor.global_position.distance_to(SPOT) < 1.0 and pilot.is_driving(),
		"at night his AI stops (no march without player 2's input)")
	Input.action_press("p2_move_left")
	await t.wait_sec(0.4)
	Input.action_release("p2_move_left")
	var walked: float = SPOT.x - neighbor.global_position.x
	t.check(walked > 60.0 and absf(neighbor.global_position.y - SPOT.y) < 4.0,
		"p2_move_left walks him left (%.0f px)" % walked)

	# Swing at player 1 in front of him.
	gs.neighbor_dodge_chance_override = 1.0  # his AI would roll away from... nothing: player 2 decides
	player.health.setup(5000)
	player.global_position = neighbor.global_position + Vector2(-34, 0)
	player._knockback = Vector2.ZERO
	pilot.aim_override = Vector2.LEFT
	neighbor._attack_cooldown = 0.0
	var hp: int = player.health.current_health
	Input.action_press("p2_attack")
	await _phys(t, 2)
	Input.action_release("p2_attack")
	t.check(neighbor._windup > 0.0, "p2_attack: his wind-up tell")
	await t.wait_sec(gs.get_vs_windup_sec() + 0.15)
	t.check(player.health.current_health == hp - gs.get_neighbor_damage(), "then the swing hits player 1 (his melee damage)")
	t.check(pilot.get_combo_hits() == 1, "a landed hit opens a combo")
	player.global_position = neighbor.global_position + Vector2(-34, 0)
	Input.action_press("p2_attack")
	await _phys(t, 2)
	Input.action_release("p2_attack")
	await t.wait_sec(GameConfig.DUEL_COMBO_WINDUP_SEC + 0.15)
	t.check(player.health.current_health == hp - 2 * gs.get_neighbor_damage(), "a quick follow-up within the combo window")

	# Player 1 swings at him: no automatic dodge while player 2 drives.
	neighbor._attack_cooldown = 99.0
	events.player_swing_started.emit(player.global_position, Vector2.RIGHT, 40.0)
	await t.wait_frames(1)
	t.check(not neighbor.is_rolling(), "no auto-dodge while piloted (player 2 rolls himself)")
	gs.neighbor_dodge_chance_override = -1.0

	# Roll.
	Input.action_press("p2_dodge")
	await _phys(t, 2)
	Input.action_release("p2_dodge")
	t.check(neighbor.is_rolling() and neighbor.is_evading(), "p2_dodge: his dodge roll (i-frames)")
	await t.wait_sec(GameConfig.DUEL_DODGE_SEC + 0.1)

	# Spore bomb.
	var tactics: Array = []
	var on_tactic := func(kind: StringName, _p: Vector2) -> void: tactics.append(kind)
	events.neighbor_tactic.connect(on_tactic)
	player.global_position = neighbor.global_position + Vector2(-180, 0)
	Input.action_press("p2_special")
	await _phys(t, 2)
	Input.action_release("p2_special")
	await t.wait_sec(GameConfig.DUEL_BOMB_WINDUP_SEC + 0.1)
	var bomb = ysort.get_node_or_null("SporeBomb")
	t.check(tactics.has(&"bomb_throw") and bomb != null and bomb.global_position.distance_to(player.global_position) < 2.0,
		"p2_special: a spore bomb, snapped to player 1 in the aim cone")
	t.check(pilot.get_bomb_cooldown() > 0.0 and pilot.get_status().contains("BOMB"), "bomb cooldown (shown in the P2 panel)")
	events.neighbor_tactic.disconnect(on_tactic)
	player.global_position = SPOT + Vector2(-600, 0)
	await t.wait_sec(1.6)

	# Score: player 1 knocked out by the blue side = points for player 2.
	var p2_before: int = players.p2_points
	players._on_p1_knocked_out()
	t.check(players.p2_points == p2_before + GameConfig.VS_POINTS_P1_KO and players.hud.get_lines()[3].contains("%d" % players.p2_points),
		"player 1 KO: points for player 2 (P2 panel)")

	# Morning: his AI takes over again without input.
	pilot.aim_override = Vector2.ZERO
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_day(), "(day)")
	pilot._day_drive = 0.0
	await t.wait_frames(2)
	t.check(not pilot.is_driving(), "by day his AI farms again when player 2 lets go")
	Input.action_press("p2_move_right")
	await _phys(t, 2)
	t.check(pilot.is_driving(), "player 2 may walk him around by day")
	Input.action_release("p2_move_right")
	t.check(pilot.get_status().begins_with("DAY"), "the P2 panel says: no fighting by day")

	# Leaving: the AI is back.
	controls.leave_player2()
	await t.wait_frames(2)
	t.check(neighbor.pilot == null and not neighbor.is_piloted() and not players.is_split(), "player 2 leaves: his AI is back alone")
	t.check(neighbor.get_node_or_null("P2Tag") == null or neighbor.get_node("P2Tag").is_queued_for_deletion(), "the P2 tag goes")
	gs.set_session_mode(&"solo")
	await t.wait_frames(1)
	player.global_position = SPOT
	player.health.setup(gs.get_player_max_hp())


# --- Shared keyboard -------------------------------------------------------------------------

func _check_keyboard(t) -> void:
	gs.set_session_mode(&"coop")
	await t.wait_frames(1)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	t.root.push_input(key)
	await t.wait_frames(2)
	var up := InputEventKey.new()
	up.physical_keycode = KEY_ENTER
	t.root.push_input(up)
	await t.wait_frames(2)
	t.check(controls.has_player2() and controls.is_keyboard_player2() and t.get_first_node_in_group("buddy") != null,
		"Enter while the banner shows: player 2 joins on the keyboard")
	t.check(_has_key(&"p2_move_left", KEY_LEFT) and not _has_key(&"move_left", KEY_LEFT) and _has_key(&"move_left", KEY_A),
		"the arrow keys move player 2 now (player 1 keeps WASD)")
	t.check(controls.p2_prompt(&"interact") == "Enter", "player 2's prompts name keys (%s)" % controls.p2_prompt(&"interact"))
	controls.leave_player2()
	await t.wait_frames(1)
	t.check(_has_key(&"move_left", KEY_LEFT) and not _has_key(&"p2_move_left", KEY_LEFT), "player 2 leaves: player 1 gets the arrows back")
	gs.set_session_mode(&"solo")
	await t.wait_frames(1)


func _has_key(action: StringName, code: int) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == code:
			return true
	return false


# --- Pause menu + unplugged pad --------------------------------------------------------------

func _check_pause_entry(t) -> void:
	var button = players.get_pause_button()
	t.check(button != null and button.get_parent().name == "VBox", "the pause menu has a PLAYER 2 button")
	if button:
		t.check(button.text.contains("OFF"), "PLAYER 2: OFF while solo")
		button.pressed.emit()
		t.check(gs.session_mode == &"coop" and button.text.contains("CO-OP"), "it switches to co-op")
		button.pressed.emit()
		t.check(gs.session_mode == &"versus", "then versus")
		button.pressed.emit()
		t.check(gs.session_mode == &"solo", "then off")
	# Player 2's pad unplugged: pause + reconnect card; it comes back: play on.
	gs.set_session_mode(&"coop")
	controls.join_player2(FAKE_PAD)
	await t.wait_frames(1)
	players._on_joy_connection_changed(FAKE_PAD, false)
	t.check(t.paused and players.banner.is_alert_shown(), "player 2's pad unplugged: the game pauses, reconnect card")
	players._on_joy_connection_changed(FAKE_PAD, true)
	t.check(not t.paused and not players.banner.is_alert_shown() and controls.has_player2(), "plugged back in: play on")
	players._on_joy_connection_changed(FAKE_PAD, false)
	players._play_on_alone()
	t.check(not t.paused and not controls.has_player2() and gs.session_mode == &"solo"
		and t.get_first_node_in_group("buddy") == null, "or player 1 plays on alone (solo)")


func _neighbor(t):
	for n in t.get_nodes_in_group("enemy"):
		if n.has_method("is_piloted"):
			return n
	return null


func _phys(t, n: int) -> void:
	for i in n:
		await t.physics_frame


func _push_button(t, device: int, button: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.device = device
		ev.button_index = button
		ev.pressed = pressed
		Input.parse_input_event(ev)
		if pressed:
			await t.process_frame
