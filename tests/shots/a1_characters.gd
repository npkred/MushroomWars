extends SceneTree
## A1 (characters) screenshots: the pre-rendered troll-faced mushrooms in the
## real game, by day and at night, close-ups, every expression, the dodge roll,
## the shopkeeper and the MEGA BLUE boss sheet. Needs a display (not --headless):
##
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 \
##       --path . -s res://tests/shots/a1_characters.gd -- <output_folder>
##
## Same rules as tests/smoke_test.gd: no class names that use autoloads.

var out_dir := "user://shots_a1"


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


## A static sprite showing one sheet frame (feet at `pos`), like CharacterLook does.
func puppet(parent: Node, id: StringName, frame: int, pos: Vector2, flip := false) -> Sprite2D:
	var frames: Array = CharacterLook.load_frames(id)
	var s := Sprite2D.new()
	s.texture = frames[frame]
	s.centered = false
	s.offset = -(CharacterLook.BOSS_ANCHOR if id == CharacterLook.BOSS else CharacterLook.ANCHOR)
	s.scale = Vector2.ONE * CharacterLook.ART_SCALE
	s.flip_h = flip
	s.position = pos
	parent.add_child(s)
	return s


func spawn_helper(ysort: Node, team: int, job: int, pos: Vector2, index: int):
	var helper = load("res://scenes/characters/helper/helper.tscn").instantiate()
	helper.setup(team, job, pos, index)
	ysort.add_child(helper)
	helper.set_physics_process(false)  # stand still (CharacterLook keeps running)
	return helper


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	root.get_node("Medals").persist = false
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	sm.clear_pending()
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	var main := current_scene
	var hud := main.get_node("HUD")
	var player = get_first_node_in_group("player")
	var neighbor = get_first_node_in_group("enemy")
	var ysort: Node = player.get_parent()
	var cam: Camera2D = player.get_node("Camera2D")
	tm.time_left = 999.0

	# 1. Day: everybody in front of the houses, game zoom (2x) with the HUD.
	neighbor.set_physics_process(false)
	neighbor.global_position = Vector2(700, 905)
	neighbor.get_node("Sprite2D").flip_h = true
	player.global_position = Vector2(560, 900)
	var red := GameConfig.Team.RED
	spawn_helper(ysort, red, GameConfig.HelperJob.FARMER, Vector2(470, 915), 0)
	spawn_helper(ysort, red, GameConfig.HelperJob.WOODCUTTER, Vector2(400, 890), 1)
	spawn_helper(ysort, red, GameConfig.HelperJob.GUARD, Vector2(630, 925), 2)
	var minion = spawn_helper(ysort, GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, Vector2(790, 915), 0)
	minion.get_node("Sprite2D").flip_h = true
	minion.get_node("ToolPivot").scale.x = -1.0
	await wait(1.0)
	await shot("a1_01_day_game_view")
	hud.visible = false
	cam.zoom = Vector2(4, 4)
	await wait(0.4)
	await shot("a1_02_day_closeup")

	# 2. Every frame / expression of every sheet, at native size (2x art at 0.5).
	var grid := Node2D.new()
	ysort.add_child(grid)
	var ids: Array[StringName] = [&"player", &"neighbor", &"helper_red", &"helper_blue", &"shopkeeper"]
	var origin := Vector2(1040, 600)
	for r in ids.size():
		for f in 11:
			puppet(grid, ids[r], f, origin + Vector2(f * 82, r * 74))
	player.global_position = origin + Vector2(5 * 82, 2 * 74 - 30)
	player.visible = false
	cam.zoom = Vector2(2, 2)
	cam.reset_smoothing()
	await wait(0.4)
	await shot("a1_03_all_frames_day")
	cam.zoom = Vector2(4, 4)
	player.global_position = origin + Vector2(2 * 82 + 40, 74 - 30)
	cam.reset_smoothing()
	await wait(0.3)
	await shot("a1_04_frames_closeup")
	grid.queue_free()

	# 3. The MEGA BLUE boss sheet, next to the normal neighbor for scale.
	var boss_grid := Node2D.new()
	ysort.add_child(boss_grid)
	var bo := Vector2(1050, 700)
	for f in 10:
		puppet(boss_grid, CharacterLook.BOSS, f, bo + Vector2((f % 5) * 175, (f / 5) * 190))
	puppet(boss_grid, &"neighbor", 0, bo + Vector2(-95, 0))
	player.global_position = bo + Vector2(330, 60)
	cam.zoom = Vector2(2, 2)
	cam.reset_smoothing()
	await wait(0.4)
	await shot("a1_05_boss_sheet")
	boss_grid.queue_free()

	# 4. Night: the lineup again, lantern lit; neighbor winding up (rage + glow).
	tm.advance_phase()
	tm.time_left = 999.0
	await wait(0.3)
	player.visible = true
	player.global_position = Vector2(560, 900)
	neighbor.global_position = Vector2(640, 905)
	cam.zoom = Vector2(2, 2)
	cam.reset_smoothing()
	hud.visible = true
	await wait(1.2)
	await shot("a1_06_night_game_view")
	hud.visible = false
	neighbor._start_windup(player)
	minion._start_windup(player)
	cam.zoom = Vector2(4, 4)
	await wait(0.22)
	await shot("a1_07_night_windup_closeup")
	await wait(0.4)
	neighbor.take_damage(5, player)
	await wait(0.05)
	await shot("a1_08_night_neighbor_hurt")

	# 5. Dodge roll: mid-spin, ghosts behind.
	tm.advance_phase()
	tm.time_left = 999.0
	neighbor.global_position = Vector2(900, 905)
	player.global_position = Vector2(520, 900)
	cam.zoom = Vector2(3, 3)
	cam.reset_smoothing()
	await wait(0.6)
	player.aim = Vector2.RIGHT
	player.dodge()
	await wait(0.11)
	await shot("a1_09_dodge_roll")

	# 6. Walking + attacking (game zoom with HUD).
	await wait(0.5)
	Input.action_press("move_right")
	await wait(0.33)
	await shot("a1_10_walk")
	Input.action_release("move_right")
	gs.add_coins(200)
	gs.buy_weapon(&"sword")
	gs.equip_weapon(&"sword")
	await wait(0.3)
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.07)
	await shot("a1_11_sword_strike")

	# 7. Shop interior: the smug salesman.
	var shop_room = root.find_child("ShopInterior", true, false)
	player.enter_area(shop_room, shop_room.get_entry_position() + Vector2(-40, -90))
	cam.zoom = Vector2(2, 2)
	await wait(0.8)
	await shot("a1_12_shopkeeper")
	cam.zoom = Vector2(4, 4)
	player.global_position = shop_room.get_entry_position() + Vector2(0, -160)
	cam.reset_smoothing()
	await wait(0.5)
	await shot("a1_13_shopkeeper_closeup")

	sm.delete_save()
	quit(0)
