extends RefCounted
## v0.6 A1 characters: every mushroom has a CharacterLook driving a pre-rendered
## sheet; frames + faces follow what the character does (walk, swing, wind-up,
## hurt, KO, dodge roll) without breaking the roll pivot, hit flashes, pops,
## wind-up glow or the helper scale.


func run(t) -> void:
	await t.new_game()
	var player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	var events: Node = t.root.get_node("Events")
	var look = player.get_node("CharacterLook")
	var sprite: Sprite2D = player.get_node("Sprite2D")

	# Sheets.
	for id in CharacterLook.CHARACTERS:
		var frames: Array = CharacterLook.load_frames(id)
		var want := 10 if id == CharacterLook.BOSS else 11
		var size := CharacterLook.BOSS_FRAME_SIZE if id == CharacterLook.BOSS else CharacterLook.FRAME_SIZE
		t.check(frames.size() == want and (frames[0] as Texture2D).get_size() == size,
			"sheet %s: %d frames of %s" % [id, want, size])
	t.check(look.get_character() == &"player" and look.get_frame_count() == 11, "player has a CharacterLook")
	t.check(CharacterLook.is_look_texture(sprite.texture) and sprite.hframes == 1, "player sprite shows a sheet frame")
	t.check(sprite.scale == Vector2(0.5, 0.5) and sprite.offset == -CharacterLook.ANCHOR and not sprite.centered,
		"2x art at scale 0.5, feet at the origin")
	var n_look = neighbor.get_node("CharacterLook")
	t.check(n_look.get_character() == &"neighbor", "neighbor has a CharacterLook")
	var shopkeeper = t.root.find_child("Shopkeeper", true, false)
	var s_look = shopkeeper.get_node_or_null("CharacterLook") if shopkeeper else null
	t.check(s_look != null and s_look.get_character() == &"shopkeeper"
		and CharacterLook.is_look_texture(shopkeeper.get_node("Sprite2D").texture), "shopkeeper has a CharacterLook")

	# Idle -> walk: frames change while moving.
	neighbor.set_physics_process(false)
	neighbor.velocity = Vector2.ZERO
	await t.wait_frames(3)
	t.check(look.get_pose() == CharacterLook.Pose.IDLE and look.get_expression() in [&"smug", &"smug_b"], "idle = smug face")
	Input.action_press("move_right")
	var seen := {}
	for i in 40:
		await t.physics_frame
		seen[look.get_frame_index()] = true
	Input.action_release("move_right")
	t.check(look.get_pose() == CharacterLook.Pose.WALK, "moving = walk pose")
	var walk_frames: Array = seen.keys().filter(func(f: int) -> bool: return f in CharacterLook.POSE_FRAMES[CharacterLook.Pose.WALK])
	t.check(walk_frames.size() >= 3, "walk cycles through its frames (%s)" % [walk_frames])
	t.check(not sprite.flip_h, "walking right faces right")
	player.velocity = Vector2.ZERO
	await t.wait_frames(3)

	# Attack = strike frame with the rage face; hurt = pain face.
	await t.swing(player)
	t.check(look.get_pose() == CharacterLook.Pose.STRIKE and look.get_expression() == &"rage", "attacking = strike pose, rage face")
	await t.wait_sec(GameConfig.CHARACTER_STRIKE_POSE_SEC + 0.1)
	t.check(look.get_pose() == CharacterLook.Pose.IDLE, "back to idle after the swing")
	player.take_damage(3, null)
	t.check(look.get_pose() == CharacterLook.Pose.HURT and look.get_expression() == &"pain", "hurt = pain face")
	t.check(sprite.self_modulate != Color.WHITE, "hit flash (self_modulate) still plays")
	await t.wait_sec(GameConfig.CHARACTER_HURT_POSE_SEC + 0.15)
	t.check(look.get_pose() != CharacterLook.Pose.HURT and sprite.self_modulate == Color.WHITE, "pain face wears off")
	Fx.pop(sprite, 0.2)
	await t.wait_sec(0.35)
	t.check(sprite.scale.is_equal_approx(Vector2(0.5, 0.5)), "Fx.pop returns to the 0.5 art scale")

	# Dodge roll: tucked frame, spin pivots on the frame's centre, offset restored.
	player.aim = Vector2.RIGHT
	player.dodge()
	await t.physics_frame
	await t.physics_frame
	t.check(player.is_rolling() and look.get_pose() == CharacterLook.Pose.ROLL and look.get_expression() == &"roll", "dodge = roll frame")
	t.check(absf(sprite.offset.y + CharacterLook.ROLL_PIVOT_ROW) < 0.5 and sprite.position.y == -32.0,
		"roll spins around the body's middle")
	var ghosts_ok := true
	var ghosts := 0
	for c in player.get_parent().get_children():
		if c is Sprite2D and c != sprite and CharacterLook.is_look_texture(c.texture):
			ghosts += 1
			ghosts_ok = ghosts_ok and absf(c.offset.y - sprite.offset.y) < 0.5
	t.check(ghosts > 0 and ghosts_ok, "afterimages line up with the rolling sprite")
	await t.wait_sec(GameConfig.DODGE_SEC + 0.1)
	t.check(not player.is_rolling() and sprite.offset == -CharacterLook.ANCHOR and sprite.position.y <= 0.0,
		"after the roll the feet are back at the origin")

	# Neighbor: wind-up = rage face (and the glow still shows), KO face at once.
	t.root.get_node("TimeManager").advance_phase()
	await t.wait_frames(2)
	neighbor.set_physics_process(true)
	neighbor.global_position = player.global_position + Vector2(40, 0)
	neighbor._start_windup(player)
	await t.physics_frame
	await t.physics_frame
	t.check(n_look.get_pose() == CharacterLook.Pose.WINDUP and n_look.get_expression() == &"rage", "neighbor wind-up = rage face")
	await t.wait_sec(0.12)
	t.check(neighbor.get_node("Sprite2D").modulate != Color.WHITE, "wind-up glow (modulate) still shows")
	var ko_face := [&""]
	var on_ko := func(enemy: Node, _pos: Vector2, _kind: StringName) -> void:
		if enemy == neighbor:
			ko_face[0] = n_look.get_expression()
	events.enemy_knocked_out.connect(on_ko)
	neighbor.take_damage(999999, player)
	events.enemy_knocked_out.disconnect(on_ko)
	t.check(ko_face[0] == &"ko", "KO frame is up before enemy_knocked_out fires")

	# Helpers pick their team's sheet (Helper._ready sets an old texture first).
	var ysort: Node = player.get_parent()
	var helper_scene: PackedScene = load("res://scenes/characters/helper/helper.tscn")
	var red_helper = helper_scene.instantiate()
	red_helper.setup(GameConfig.Team.RED, GameConfig.HelperJob.WOODCUTTER, player.global_position + Vector2(-60, 0), 0)
	ysort.add_child(red_helper)
	var minion = helper_scene.instantiate()
	minion.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, player.global_position + Vector2(200, 0), 1)
	ysort.add_child(minion)
	await t.wait_frames(2)
	var r_sprite: Sprite2D = red_helper.get_node("Sprite2D")
	var m_sprite: Sprite2D = minion.get_node("Sprite2D")
	t.check(red_helper.get_node("CharacterLook").get_character() == &"helper_red"
		and (r_sprite.texture as AtlasTexture).atlas.resource_path.ends_with("hd/helper_red.png"), "red helper wears the red sheet")
	t.check(minion.get_node("CharacterLook").get_character() == &"helper_blue"
		and (m_sprite.texture as AtlasTexture).atlas.resource_path.ends_with("hd/helper_blue.png"), "minion wears the blue sheet")
	t.check(r_sprite.scale.is_equal_approx(Vector2(0.375, 0.375)), "helpers are drawn at 0.75")
	minion.take_damage(1, player)
	t.check(minion.get_node("CharacterLook").get_pose() == CharacterLook.Pose.HURT, "helpers flinch too")

	# Scripted poses (B3's boss can hold a wind-up) and the boss sheet swap.
	var b_look = minion.get_node("CharacterLook")
	b_look.force_pose(CharacterLook.Pose.WINDUP, 0.2)
	t.check(b_look.get_pose() == CharacterLook.Pose.WINDUP, "force_pose shows a pose on demand")
	b_look.set_character(CharacterLook.BOSS)
	t.check(b_look.get_frame_count() == 10 and m_sprite.offset == -CharacterLook.BOSS_ANCHOR, "set_character swaps to the boss sheet")
	red_helper.queue_free()
	minion.queue_free()
	await t.wait_frames(2)
