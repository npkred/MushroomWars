extends SceneTree
## v0.9 [VS] screenshots: local player 2. The join banner, co-op by day (farming
## together, split screen), co-op apart (two places at once), co-op at night (both
## fighting), versus (player 2 = the neighbor: a duel at night, player 1 in a room),
## the pause menu's PLAYER 2 button and the "controller gone" card. Player 2 is a fake
## pad (Controls.join_player2) driven with Input.action_press("p2_..."). Needs a
## display (not --headless):
##
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 \
##       --fixed-fps 30 --path . -s res://tests/shots/v09_vs.gd -- <output_folder>
##
## Same rules as tests/smoke_test.gd: no class names that use autoloads.

const FAKE_PAD := 7

var out_dir := "user://shots_v09_vs"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func hold(action: String, sec: float) -> void:
	Input.action_press(action)
	await wait(sec)
	Input.action_release(action)


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	var controls: Node = root.get_node("Controls")
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	root.get_node("Medals").persist = false
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	sm.clear_pending()
	gs.set_session_mode(&"coop")
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	var main := current_scene
	var players: Node = main.get_node("Players")
	var player = get_first_node_in_group("player")
	var neighbor = null
	for n in get_nodes_in_group("enemy"):
		if n.has_method("is_piloted"):
			neighbor = n
	var ysort: Node = player.get_parent()
	tm.time_left = 999.0
	gs.add_coins(600)

	# 0. Co-op chosen, nobody joined yet: the banner.
	player.global_position = Vector2(560, 900)
	await wait(0.8)
	await shot("vs_00_join_banner")

	# 1. A pad joins: the buddy pops up, split screen. Farming together by day.
	controls.join_player2(FAKE_PAD)
	await wait(0.3)
	var buddy = get_first_node_in_group("buddy")
	var plot = get_first_node_in_group("red_plot")
	player.set_physics_process(false)
	player.global_position = plot.spots[1].global_position + Vector2(-6, 8)
	buddy.global_position = plot.spots[5].global_position + Vector2(0, 6)
	plot.spots[1].interact(player)
	await wait(0.3)
	await hold("p2_interact", 0.1)
	await wait(0.25)
	await shot("vs_01_coop_day_farming")
	await wait(1.0)
	await hold("p2_interact", 0.1)  # water it
	await wait(0.2)
	await shot("vs_02_coop_watering")

	# 2. Apart: player 2 off chopping trees in the homestead, player 1 at the shop.
	player.set_physics_process(true)
	player.global_position = Vector2(1180, 860)
	var tree: Node2D = null
	for n in ysort.get_children():
		if String(n.name).begins_with("Tree"):
			tree = n
			break
	if tree:
		buddy.global_position = tree.global_position + Vector2(-34, 12)
		buddy.aim_override = Vector2.RIGHT
	await wait(0.8)
	await hold("p2_interact", 0.1)
	await wait(0.2)
	await shot("vs_03_coop_apart")
	buddy.aim_override = Vector2.ZERO

	# 3. Night: both fight the neighbor at the house; player 2 with a pistol.
	gs.buy_weapon(&"pistol")
	tm.advance_phase()
	tm.time_left = 999.0
	await wait(0.4)
	player.global_position = Vector2(620, 860)
	buddy.global_position = Vector2(560, 900)
	buddy.equip(&"pistol")
	neighbor.set_physics_process(false)
	neighbor.global_position = Vector2(760, 885)
	neighbor.get_node("Sprite2D").flip_h = true
	await wait(0.8)
	buddy.aim_override = Vector2.RIGHT
	Input.action_press("p2_attack")
	await wait(0.12)
	player._attack_cooldown = 0.0
	player.aim = Vector2.RIGHT
	player.attack()
	await wait(0.06)
	await shot("vs_04_coop_night_fight")
	Input.action_release("p2_attack")
	buddy.aim_override = Vector2.ZERO
	neighbor.set_physics_process(true)

	# 4. Versus: player 2 takes the neighbor (same pad), a duel by the house.
	gs.set_session_mode(&"versus")
	controls.join_player2(FAKE_PAD)
	await wait(0.4)
	var pilot = neighbor.pilot
	player.set_physics_process(false)
	player.global_position = Vector2(600, 880)
	player.health.setup(5000)
	neighbor.global_position = Vector2(700, 880)
	neighbor._attack_cooldown = 0.0
	pilot.aim_override = Vector2.LEFT
	await wait(0.6)
	await hold("p2_attack", 0.05)
	await wait(0.18)
	await shot("vs_05_versus_windup")
	await wait(0.5)
	await hold("p2_special", 0.05)
	await wait(0.45)
	await shot("vs_06_versus_spore_bomb")
	await wait(1.2)
	await hold("p2_dodge", 0.05)
	await wait(0.08)
	await shot("vs_07_versus_roll")

	# 5. Versus, player 1 in the Town Hall (the shop is shut at night), player 2 outside:
	# two tints, one screen.
	var hall_room = ysort.get_node("RedHouseInterior")
	ysort.get_node("RedHouseDoor").interact(player)
	await wait(0.9)
	pilot.aim_override = Vector2.ZERO
	await hold("p2_move_right", 0.6)
	await wait(0.4)
	await shot("vs_08_versus_p1_indoors")
	hall_room.get_node("ExitDoor").interact(player)
	await wait(0.9)

	# 6. The pause menu's PLAYER 2 button, and the "controller gone" card.
	var pause := InputEventAction.new()
	pause.action = &"pause"
	pause.pressed = true
	Input.parse_input_event(pause)
	await wait(0.5)
	await shot("vs_09_pause_menu")
	var unpause := InputEventAction.new()
	unpause.action = &"pause"
	unpause.pressed = false
	Input.parse_input_event(unpause)
	await process_frame
	pause = InputEventAction.new()
	pause.action = &"pause"
	pause.pressed = true
	Input.parse_input_event(pause)
	await wait(0.4)
	Input.parse_input_event(unpause)
	players._on_joy_connection_changed(FAKE_PAD, false)
	await wait(0.3)
	await shot("vs_10_pad_lost")
	players._play_on_alone()
	await wait(0.4)
	await shot("vs_11_back_to_solo")

	controls.leave_player2()
	gs.set_session_mode(&"solo")
	paused = false
	sm.delete_save()
	quit(0)
