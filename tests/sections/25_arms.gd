extends RefCounted
## v0.10 [ARMS]: build mode and its pieces (log wall, spike trap, bomb-shroom mine), the
## piece cap by village level, the save in GameState.get_extra(&"arms"), the guard snail
## and the bow's quiver. Enemies here are frozen blue minions; the neighbor is parked.

const HELPER_SCENE := "res://scenes/characters/helper/helper.tscn"


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var medals: Node = t.root.get_node("Medals")
	var ctl: Node = t.root.get_node("Controls")
	var field = t.get_first_node_in_group("arms_field")
	var player = t.get_first_node_in_group("player")
	t.check(field != null and String(field.get_path()).ends_with("YSort/ArmsField"), "the ArmsField sits in Overworld/YSort")
	if field == null or player == null:
		return
	_park_enemies(t)
	await t.physics_frame
	await t.physics_frame

	var seen := {"nav": 0, "placed": [], "removed": [], "sprung": [], "trap_progress": 0, "booms": [], "mode": [], "ammo": [], "cues": []}
	var on_nav := func() -> void: seen.nav += 1
	var on_placed := func(kind: StringName, _pos: Vector2) -> void: seen.placed.append(kind)
	var on_removed := func(kind: StringName, _pos: Vector2) -> void: seen.removed.append(kind)
	var on_sprung := func(kind: StringName, _pos: Vector2) -> void: seen.sprung.append(kind)
	var on_progress := func(kind: StringName, amount: int) -> void:
		if kind == &"trap":
			seen.trap_progress += amount
	var on_boom := func(_pos: Vector2, _radius: float, team: int) -> void: seen.booms.append(team)
	var on_mode := func(on: bool) -> void: seen.mode.append(on)
	var on_ammo := func(id: StringName, left: int, size: int, busy: bool) -> void: seen.ammo.append([id, left, size, busy])
	var on_cue := func(kind: StringName, _pos: Vector2) -> void: seen.cues.append(kind)
	events.nav_changed.connect(on_nav)
	events.arms_piece_placed.connect(on_placed)
	events.arms_piece_removed.connect(on_removed)
	events.trap_sprung.connect(on_sprung)
	events.progress_made.connect(on_progress)
	events.explosion.connect(on_boom)
	events.build_mode_changed.connect(on_mode)
	events.ammo_changed.connect(on_ammo)
	events.sfx_cue.connect(on_cue)

	# --- Rules: village level, money, cap ---------------------------------------------------
	var wall_wood: int = GameConfig.ARMS_PIECES[&"wall"][&"wood"]
	t.check(gs.get_arms_cap() == GameConfig.ARMS_PIECE_CAP[0], "piece cap at Town Hall Lv 1 = %d" % GameConfig.ARMS_PIECE_CAP[0])
	gs.coins = 0
	gs.wood = 0
	t.check(gs.get_arms_problem(&"wall") == "Not enough wood" and gs.get_arms_problem(&"spike_trap") == "Not enough coins",
		"no money: the wall wants wood, the trap coins")
	gs.coins = 100000
	gs.wood = 10000
	t.check(gs.get_arms_problem(&"wall") == "" and gs.get_arms_problem(&"spike_trap") == "", "with money the wall and the spike trap are fine")
	t.check(gs.get_arms_problem(&"mine").begins_with("Needs Town Hall"), "the bomb-shroom needs Town Hall Lv 2")
	t.check(gs.get_arms_problem(&"nope") != "", "an unknown piece is refused")

	# --- Where a piece may stand -------------------------------------------------------------
	var used: Array = [player.global_position]
	var spot: Vector2 = _free_spot(field, &"wall", used)
	t.check(spot != Vector2.INF and field.get_place_problem(&"wall", spot) == "", "a free spot on your side fits a wall")
	t.check(field.get_spot_problem(&"wall", Vector2(GameConfig.ARMS_BUILD_MAX_X + 60.0, spot.y)) == "Only on your side of the valley",
		"not past x %d" % int(GameConfig.ARMS_BUILD_MAX_X))
	var plot = null
	for p in t.get_nodes_in_group("red_plot"):
		if p.is_unlocked():
			plot = p
			break
	t.check(plot != null and field.get_spot_problem(&"spike_trap", plot.global_position + Vector2(0, -30)) != "", "not on a farm field")
	var lot = t.get_nodes_in_group("build_site")[0]
	t.check(field.get_spot_problem(&"wall", lot.global_position) != "", "not on a building lot")
	var house = t.get_first_node_in_group("red_house")
	t.check(field.get_spot_problem(&"wall", house.global_position + Vector2(0, -12)) != "", "not on the Town Hall's footprint")

	# --- Wall: placed, solid, hurt, shoved, whole at dawn, broken ----------------------------
	var walls0: int = medals.get_stat("walls_placed")
	var nav0: int = seen.nav
	var wall = field.place(&"wall", spot)
	t.check(wall != null and gs.wood == 10000 - wall_wood and field.count() == 1 and gs.get_arms_count() == 1, "placing a wall pays %d wood" % wall_wood)
	if wall == null:
		return
	var rows: Array = gs.get_extra(&"arms").get("pieces", [])
	t.check(rows.size() == 1 and rows[0].get("k") == "wall", "the wall is a row in get_extra(arms).pieces")
	t.check(seen.nav > nav0 and seen.placed == [&"wall"] and medals.get_stat("walls_placed") == walls0 + 1,
		"a new wall emits nav_changed + arms_piece_placed and bumps walls_placed")
	t.check(wall.is_in_group("red_defense") and wall.has_method("take_damage") and wall.body.collision_layer == 8,
		"the wall is a red defense with a body on the buildings layer")
	t.check(wall.sprite.texture != null and wall.sprite.texture.resource_path.ends_with("arms/hd/wall.png"), "the wall shows its art")
	await t.physics_frame
	await t.physics_frame
	var point := PhysicsPointQueryParameters2D.new()
	point.position = wall.get_center()
	point.collision_mask = 8
	t.check(not field.get_world_2d().direct_space_state.intersect_point(point, 4).is_empty(), "the wall is solid where it stands")
	t.check(field.get_spot_problem(&"spike_trap", spot) == "Too close to another piece", "no piece on top of another")
	var max_hp: int = wall.get_max_hp()
	var minion = _spawn_minion(field, spot + Vector2(0, 10))
	minion.health.setup(900)
	t.check(Combat.try_hit_red(wall.body, 30, minion, minion.global_position, 0.0) and wall.hp == max_hp - 30 and int(rows[0].get("hp", 0)) == max_hp - 30,
		"the blue side can hurt the wall (through its body); the row keeps the HP")
	await t.wait_sec(GameConfig.ARMS_WALL_SHOVE_TICK + 0.3)
	t.check(wall.shove_hits == 0, "nobody shoves a wall by day")
	tm.advance_phase()
	await t.wait_sec(GameConfig.ARMS_WALL_SHOVE_TICK + 0.3)
	t.check(tm.is_night() and wall.shove_hits >= 1 and wall.hp < max_hp - 30, "at night a blue walker standing against the wall wears it down")
	t.check(int(gs.get_arms_refund(&"wall", wall.get_left_share()).y) < wall_wood, "a damaged wall gives less back")
	minion.global_position = Vector2(1850, 300)
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_day() and wall.hp == max_hp, "walls still standing are whole again at dawn")
	nav0 = seen.nav
	wall.take_damage(max_hp + 50, minion)
	await t.wait_frames(2)
	t.check(field.count() == 0 and rows.is_empty() and seen.removed == [&"wall"] and seen.nav > nav0 and &"arms_wall_break" in seen.cues,
		"a wall at 0 HP breaks: gone from the field and the save, nav_changed again")

	# --- Spike trap ---------------------------------------------------------------------------
	var trap_spot: Vector2 = _free_spot(field, &"spike_trap", used)
	var coins0: int = gs.coins
	var trap = field.place(&"spike_trap", trap_spot)
	t.check(trap != null and gs.coins == coins0 - int(GameConfig.ARMS_PIECES[&"spike_trap"][&"coins"]), "placing a spike trap pays coins")
	if trap == null:
		return
	t.check(not trap.has_method("take_damage") and trap.get_node_or_null("Body") == null, "traps are not solid and can't be hurt")
	var sprung0: int = medals.get_stat("traps_sprung")
	minion.global_position = trap.get_center()
	await t.wait_sec(0.4)
	t.check(trap.sprung_count == 0, "traps sleep by day")
	tm.advance_phase()
	var hp0: int = minion.health.current_health
	await t.wait_sec(0.4)
	var uses_max: int = trap.get_max_uses()
	t.check(trap.sprung_count == 1 and minion.health.current_health < hp0, "at night the spike trap hurts whoever steps on it")
	t.check(field.snare.is_slowed(minion), "... and makes them limp")
	var from: Vector2 = minion.global_position
	for i in 6:
		minion.global_position += Vector2(10, 0)
		await t.physics_frame
	var walked: float = minion.global_position.x - from.x
	t.check(walked > 5.0 and walked < 45.0, "a limping enemy covers less ground (%d of 60 px)" % int(walked))
	field.snare.release_all()
	minion.global_position = trap.get_center()
	t.check(seen.sprung == [&"spike_trap"] and seen.trap_progress == 1 and medals.get_stat("traps_sprung") == sprung0 + 1,
		"a snap: trap_sprung, progress_made(trap, 1), Medals traps_sprung")
	t.check(trap.uses == uses_max - 1 and int(gs.get_extra(&"arms").pieces[0].get("u", 0)) == uses_max - 1, "a snap uses a charge (saved in the row)")
	trap.uses = 1
	await t.wait_sec(float(GameConfig.ARMS_PIECES[&"spike_trap"][&"cooldown"]) + 0.4)
	t.check(field.count() == 0 and seen.removed.back() == &"spike_trap", "the last charge takes the trap away")

	# --- Bomb-shroom --------------------------------------------------------------------------
	t.check(gs.upgrade_village() and gs.get_arms_problem(&"mine") == "" and gs.get_arms_cap() == GameConfig.ARMS_PIECE_CAP[1],
		"Town Hall Lv 2: the bomb-shroom unlocks, the cap grows to %d" % GameConfig.ARMS_PIECE_CAP[1])
	minion.global_position = Vector2(1850, 300)
	var mine_spot: Vector2 = _free_spot(field, &"mine", used)
	var mine = field.place(&"mine", mine_spot)
	t.check(mine != null and field.count(&"mine") == 1, "placing a bomb-shroom")
	if mine == null:
		return
	await t.wait_sec(0.3)
	t.check(not mine.is_fuse_lit(), "a bomb-shroom waits while nobody is near")
	minion.health.setup(900)
	minion.global_position = mine.get_center() + Vector2(12, 0)
	await t.wait_sec(0.25)
	t.check(mine.is_fuse_lit() and &"bomber_fuse" in seen.cues, "an enemy in reach lights the fuse")
	await t.wait_sec(float(GameConfig.ARMS_PIECES[&"mine"][&"fuse"]) + 0.3)
	t.check(seen.booms.has(GameConfig.Team.RED) and minion.health.current_health < 900, "it blows up: Events.explosion (RED) and splash damage")
	t.check(field.count() == 0 and seen.removed.back() == &"mine" and seen.sprung.back() == &"mine", "the blast uses the bomb-shroom up")

	# --- Cap ----------------------------------------------------------------------------------
	minion.global_position = Vector2(1850, 300)
	var cap: int = gs.get_arms_cap()
	for i in cap:
		var s: Vector2 = _free_spot(field, &"spike_trap", used)
		field.place(&"spike_trap", s, false, false)
	t.check(field.count() == cap and gs.get_arms_problem(&"wall").begins_with("Piece limit"), "at the cap (%d) nothing more may be placed" % cap)
	t.check(field.place(&"wall", _free_spot(field, &"wall", used)) == null and field.count() == cap, "place() refuses past the cap")
	field.clear()
	t.check(field.count() == 0 and gs.get_arms_count() == 0, "clear() empties the field")

	# --- Save round trip + pick up -------------------------------------------------------------
	tm.advance_phase()
	await t.wait_frames(2)
	used = [player.global_position]
	var a_spot: Vector2 = _free_spot(field, &"wall", used, true)
	var turned_wall = field.place(&"wall", a_spot, true)
	var b_spot: Vector2 = _free_spot(field, &"spike_trap", used)
	var saved_trap = field.place(&"spike_trap", b_spot)
	t.check(turned_wall != null and turned_wall.turned and saved_trap != null, "a turned wall and a trap stand")
	if turned_wall == null or saved_trap == null:
		return
	t.check(turned_wall.sprite.texture.resource_path.ends_with("wall_turned.png") and turned_wall.get_rect().size == GameConfig.ARMS_PIECES[&"wall"][&"size_turned"],
		"the turned wall has its own art and footprint")
	turned_wall.take_damage(40, null)
	saved_trap.uses = 2
	saved_trap.entry["u"] = 2
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	gs.extras = {}
	await t.wait_frames(2)
	t.check(field.count() == 0, "an emptied state takes the pieces out of the world")
	gs.from_save_dict(saved)
	await t.wait_frames(3)
	var back_wall = null
	var back_trap = null
	for piece in field.pieces():
		if piece.kind == &"wall":
			back_wall = piece
		elif piece.kind == &"spike_trap":
			back_trap = piece
	t.check(field.count() == 2 and back_wall != null and back_trap != null, "a loaded save puts the pieces back")
	if back_wall != null and back_trap != null:
		t.check(back_wall.turned and back_wall.hp == max_hp - 40 and back_wall.global_position.distance_to(a_spot) < 0.5,
			"the wall is back where it stood, turned, with its HP")
		t.check(back_trap.uses == 2 and back_trap.global_position.distance_to(b_spot) < 0.5, "the trap is back with its charges")
		t.check(back_wall.get_interact_prompt().contains("Pick up") and back_wall.is_in_group("interactable"), "E on a piece: pick it up")
		var wood0: int = gs.wood
		back_wall.interact(player)
		var want: int = int(floor(wall_wood * float(max_hp - 40) / float(max_hp)))
		t.check(field.count() == 1 and gs.wood == wood0 + want, "picking up a damaged wall gives part of the wood back (%d)" % want)
		coins0 = gs.coins
		back_trap.interact(player)
		t.check(field.count() == 0 and gs.coins > coins0 and gs.get_extra(&"arms").pieces.is_empty(), "picking up a trap gives coins back; the save is empty")

	# --- Build mode ----------------------------------------------------------------------------
	var bm = field.build_mode
	t.check(InputMap.has_action(&"build_mode") and not bm.active and not field.bar.visible, "build mode is off until asked for")
	var tutorial = t.get_first_node_in_group("tutorial")
	if tutorial != null:
		tutorial.active = true
		t.check(not bm.enter(), "no build mode during the guided tutorial")
		tutorial.active = false
	seen.mode.clear()
	ctl.send_action(&"build_mode")
	await t.wait_frames(3)
	t.check(bm.active and seen.mode == [true] and field.bar.visible, "the build_mode action switches it on (bar shows)")
	# (Bottom-centre anchored: x 560..1360, y 860..930 on the 1920x1080 UI; headless windows are not 16:9.)
	var bar_rect: Rect2 = field.bar.get_global_rect()
	var view: Vector2 = field.bar.get_viewport_rect().size
	t.check(absf(bar_rect.position.x - (view.x * 0.5 - 400.0)) < 2.0 and absf(bar_rect.position.y - (view.y - 220.0)) < 2.0
		and bar_rect.size.distance_to(Vector2(800, 70)) < 2.0, "the bar is 800x70, bottom-centre, 220 px above the bottom edge (%s)" % bar_rect)
	used = [player.global_position]
	var g_spot: Vector2 = _free_spot(field, &"wall", used)
	bm.ghost_override = g_spot
	await t.physics_frame
	await t.physics_frame
	t.check(bm.get_kind() == &"wall" and bm.problem == "" and bm.ghost_position == g_spot, "the ghost is green on a free spot")
	bm.ghost_override = Vector2(GameConfig.ARMS_BUILD_MAX_X + 80.0, g_spot.y)
	await t.physics_frame
	await t.physics_frame
	t.check(bm.problem == "Only on your side of the valley", "... and red (with the reason) where it can't stand")
	ctl.send_action(&"attack")
	await t.wait_frames(3)
	t.check(field.count() == 0 and &"ui_deny" in seen.cues, "attack on a red ghost places nothing")
	if not gs.owns_weapon(&"bow"):
		gs.buy_weapon(&"bow")
	gs.equip_weapon(&"bow")
	await t.wait_frames(2)
	var arrows0: int = gs.get_arrows()
	bm.ghost_override = g_spot
	await t.physics_frame
	await t.physics_frame
	var wood1: int = gs.wood
	ctl.send_action(&"attack")
	await t.wait_frames(3)
	await t.physics_frame
	await t.physics_frame
	t.check(field.count(&"wall") == 1 and gs.wood == wood1 - wall_wood and gs.get_arrows() == arrows0,
		"attack on a green ghost places the piece (and shoots no arrow)")
	await t.wait_sec(GameConfig.ARMS_PLACE_SEC + 0.2)
	ctl.send_action(&"switch_weapon")
	await t.wait_frames(3)
	t.check(bm.index == 1 and bm.get_kind() == &"spike_trap" and gs.equipped_weapon == &"bow", "switch_weapon picks the next piece, not the next weapon")
	ctl.send_action(&"weapon_1")
	await t.wait_frames(3)
	t.check(bm.index == 0 and gs.equipped_weapon == &"bow", "weapon_1 picks the first piece")
	ctl.send_action(&"reload")
	await t.wait_frames(3)
	t.check(bm.turned, "reload turns the wall")
	ctl.send_action(&"build_mode")
	await t.wait_frames(3)
	t.check(not bm.active and seen.mode.back() == false and not field.bar.visible, "the same action leaves build mode (bar hides)")
	ctl.send_action(&"build_mode")
	await t.wait_frames(3)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await t.wait_frames(3)
	t.check(not bm.active and not t.paused, "Esc leaves build mode without opening the pause menu")
	var esc_up := InputEventKey.new()
	esc_up.keycode = KEY_ESCAPE
	esc_up.physical_keycode = KEY_ESCAPE
	esc_up.pressed = false
	Input.parse_input_event(esc_up)
	t.check(bm.enter(), "enter() again")
	events.menu_visibility_changed.emit(true)
	t.check(not bm.active, "opening a menu ends build mode")
	events.menu_visibility_changed.emit(false)
	# Pad: click the left stick (the press that takes over from the keyboard only wakes the pad).
	ctl.set_pad_used(1, false)
	await _pad_click(t, JOY_BUTTON_LEFT_STICK)
	t.check(ctl.using_pad(1) and not bm.active, "the pad press that takes over from the keyboard opens nothing")
	await _pad_click(t, JOY_BUTTON_LEFT_STICK)
	t.check(bm.active, "pad: clicking the left stick opens build mode")
	await _pad_click(t, JOY_BUTTON_RIGHT_SHOULDER)
	t.check(bm.index == 1 and gs.equipped_weapon == &"bow", "pad: RB picks the next piece")
	await _pad_click(t, JOY_BUTTON_LEFT_STICK)
	t.check(not bm.active, "pad: clicking it again leaves")
	ctl.set_pad_used(1, false)
	bm.select(0)
	bm.ghost_override = Vector2.INF
	field.clear()

	# --- The bow's quiver -----------------------------------------------------------------------
	var quiver = field.quiver
	var capacity: int = gs.get_arrow_capacity()
	t.check(capacity == GameConfig.ARROW_QUIVER and gs.get_arrows() == capacity, "a full quiver holds %d arrows" % capacity)
	var chip = t.root.find_child("ArmsQuiverChip", true, false)
	t.check(chip != null and chip.visible and chip.capacity == capacity, "the weapon card shows the quiver while the bow is out")
	seen.ammo.clear()
	await t.swing(player)
	t.check(gs.get_arrows() == capacity - 1 and seen.ammo.has([&"bow", capacity - 1, capacity, false]), "a shot takes an arrow and tells ammo_changed")
	gs.set_arrows(0)
	gs.wood = 0
	seen.cues.clear()
	await t.swing(player)
	t.check(gs.get_arrows() == 0 and not quiver.crafting and &"dry_fire" in seen.cues, "an empty quiver with no wood: a click, no shot")
	var crafted0: int = medals.get_stat("arrows_crafted")
	gs.wood = 2
	seen.ammo.clear()
	ctl.send_action(&"reload")
	await t.wait_frames(3)
	t.check(quiver.crafting and seen.ammo.has([&"bow", 0, capacity, true]), "R with the bow starts making arrows")
	await t.swing(player)
	t.check(gs.get_arrows() == 0, "no shot while making arrows")
	await t.wait_sec(gs.get_arrow_craft_sec() + 0.3)
	var made: int = mini(capacity, 2 * GameConfig.ARROWS_PER_WOOD)
	t.check(not quiver.crafting and gs.get_arrows() == made and gs.wood == 0, "2 wood make %d arrows" % made)
	t.check(medals.get_stat("arrows_crafted") == crafted0 + made and seen.ammo.has([&"bow", made, capacity, false]),
		"Medals arrows_crafted and ammo_changed follow")
	t.check(int(gs.get_extra(&"arms").get("arrows", -1)) == made, "the arrows are saved in get_extra(arms)")
	tm.advance_phase()
	await t.wait_frames(2)
	if tm.is_night():
		tm.advance_phase()
		await t.wait_frames(2)
	t.check(gs.get_arrows() == capacity, "the quiver is full again at dawn")
	gs.equip_weapon(&"fists")
	await t.wait_frames(2)
	t.check(not chip.visible, "no quiver on the card without the bow")

	# --- Guard snail -----------------------------------------------------------------------------
	t.check(not gs.has_snail() and t.get_first_node_in_group("guard_snail") == null, "no snail before you buy one")
	gs.coins = 100000
	t.check(gs.buy_upgrade(&"arms_guard_snail") and gs.has_snail() and not gs.buy_upgrade(&"arms_guard_snail"), "the guard snail is bought once")
	await t.wait_frames(2)
	var snail = t.get_first_node_in_group("guard_snail")
	t.check(snail != null and snail == field.snail and snail.global_position.distance_to(field.get_snail_post()) < 3.0,
		"the snail moves in at its post beside the Town Hall")
	if snail == null:
		return
	t.check(snail.sprite.texture != null and snail.sprite.texture.resource_path.ends_with("snail.png") and snail.is_in_group("red_defense"),
		"the snail shows its art and is a red defense")
	minion.health.setup(900)
	minion.global_position = snail.global_position + Vector2(26, 0)
	await t.wait_sec(0.5)
	t.check(snail.bites == 0, "the snail dozes by day")
	if tm.is_day():
		tm.advance_phase()
	await t.wait_sec(0.6)
	t.check(snail.bites >= 1 and minion.health.current_health < 900 and &"arms_snail_bite" in seen.cues, "at night it bites an enemy near its post")
	var snail_kos0: int = medals.get_stat("snail_kos")
	minion.health.setup(900, 1)
	await t.wait_sec(GameConfig.SNAIL_BITE_COOLDOWN + 0.4)
	t.check(snail.kos == 1 and medals.get_stat("snail_kos") == snail_kos0 + 1, "a KO by its bite bumps snail_kos")
	t.check(Combat.try_hit_red(snail, 20, null, snail.global_position + Vector2(20, 0), 0.0) and snail.health.current_health == gs.get_snail_max_hp() - 20,
		"the blue side can hurt the snail")
	snail.take_damage(99999, null)
	await t.wait_frames(2)
	t.check(snail.is_knocked_out() and snail.collision_layer == 0 and snail.sprite.texture.resource_path.ends_with("snail_shell.png"),
		"knocked out, it hides in its shell")
	t.check(not Combat.try_hit_red(snail, 20, null), "... where nothing can hurt it")
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_day() and not snail.is_knocked_out() and snail.health.current_health == gs.get_snail_max_hp()
		and snail.global_position.distance_to(field.get_snail_post()) < 3.0, "at dawn it is back at its post, whole")

	events.nav_changed.disconnect(on_nav)
	events.arms_piece_placed.disconnect(on_placed)
	events.arms_piece_removed.disconnect(on_removed)
	events.trap_sprung.disconnect(on_sprung)
	events.progress_made.disconnect(on_progress)
	events.explosion.disconnect(on_boom)
	events.build_mode_changed.disconnect(on_mode)
	events.ammo_changed.disconnect(on_ammo)
	events.sfx_cue.disconnect(on_cue)


## A spot where `kind` fits, away from every point in `used` (the spot is added to it).
func _free_spot(field, kind: StringName, used: Array, turned: bool = false) -> Vector2:
	for y in range(640, 1000, 32):
		for x in range(160, 1000, 40):
			var p := Vector2(x, y)
			var far := true
			for u: Vector2 in used:
				if p.distance_to(u) < 110.0:
					far = false
					break
			if far and field.get_spot_problem(kind, p, turned) == "":
				used.append(p)
				return p
	return Vector2.INF


## A pad button pressed and let go (the real path: Input, Controls, _unhandled_input).
func _pad_click(t, index: int) -> void:
	for pressed in [true, false]:
		var b := InputEventJoypadButton.new()
		b.button_index = index as JoyButton
		b.device = 0
		b.pressed = pressed
		b.pressure = 1.0 if pressed else 0.0
		Input.parse_input_event(b)
		await t.wait_frames(2)


## The neighbor (and anything else blue) waits far away, frozen.
func _park_enemies(t) -> void:
	for enemy in t.get_nodes_in_group("enemy"):
		enemy.set_physics_process(false)
		enemy.global_position = Vector2(1850, 260)


## A frozen blue minion standing at `at`.
func _spawn_minion(field, at: Vector2):
	var minion = (load(HELPER_SCENE) as PackedScene).instantiate()
	minion.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, at, 0)
	field.get_parent().add_child(minion)
	minion.set_physics_process(false)
	return minion
