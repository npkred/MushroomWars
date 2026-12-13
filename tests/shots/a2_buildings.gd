extends SceneTree
## Stream A2 screenshots: pre-rendered buildings, damage looks, village, trees,
## lamp posts and the decor props, by day and at night.
## Needs a real display (xvfb is fine):
##   godot --rendering-driver opengl3 --path . -s res://tests/shots/a2_buildings.gd -- <out_dir>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots/a2"
var cam: Camera2D
var main: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func look(at: Vector2, zoom: float = 2.0) -> void:
	cam.global_position = at
	cam.zoom = Vector2(zoom, zoom)
	cam.make_current()
	await wait(0.25)


func hud(on: bool) -> void:
	for c in main.get_children():
		if c is CanvasLayer and c.layer >= 2:
			c.visible = on


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	main = current_scene
	var world: Node = main.get_node("Overworld")
	var ysort: Node = world.get_node("YSort")
	var player = get_first_node_in_group("player")
	var neighbor = get_first_node_in_group("enemy")
	neighbor.process_mode = Node.PROCESS_MODE_DISABLED
	neighbor.global_position = Vector2(1180, 760)
	player.global_position = Vector2(300, 700)
	cam = Camera2D.new()
	world.add_child(cam)
	hud(false)

	# Village: every building + the neighbor's answer.
	gs.add_coins(5000)
	gs.add_wood(500)
	gs.build("VillageSite1", &"farmhand_hut")
	gs.build("VillageSite2", &"woodcutter_hut")
	gs.build("VillageSite4", &"guard_hut")
	gs.build("VillageSite5", &"market_stall")
	await wait(0.2)
	ysort.get_node("BlueCamp").hire_up_to_target(false)
	for h in get_nodes_in_group("red_helper") + get_nodes_in_group("minion"):
		h.process_mode = Node.PROCESS_MODE_DISABLED
	await wait(0.3)

	# --- Day -----------------------------------------------------------------
	await look(Vector2(330, 700))
	await shot("a2_01_home_day")
	await look(Vector2(1120, 720))
	await shot("a2_02_neighbor_day")
	await look(Vector2(-960, 700))
	await shot("a2_03_village_day")
	await look(Vector2(-420, 680))
	await shot("a2_04_fields_trees_day")
	await look(Vector2(1520, 720))
	await shot("a2_05_blue_camp_day")
	await look(Vector2(480, 640), 1.0)
	await shot("a2_06_wide_day")
	await look(Vector2(-700, 640), 1.0)
	await shot("a2_06b_wide_west_day")

	# Close-ups.
	await look(Vector2(462, 740), 3.0)
	await shot("a2_10_red_house_close")
	await look(Vector2(116, 700), 3.0)
	await shot("a2_11_shop_close")
	await look(Vector2(1790, 820), 3.0)
	await shot("a2_12_town_sign_lamp_close")
	await look(Vector2(-95, 500), 3.0)
	await shot("a2_13_tree_close")

	# Damage looks: cracked red house, wrecked blue house, then the ruin.
	var red = get_first_node_in_group("red_house")
	var blue = get_first_node_in_group("blue_house")
	red.health.take_damage(int(red.health.max_health * 0.45))
	blue.health.take_damage(int(blue.health.max_health * 0.8))
	await wait(0.6)
	await look(Vector2(712, 720), 2.0)
	await shot("a2_20_damage_cracked_wrecked")
	await look(Vector2(462, 740), 3.0)
	await shot("a2_21_red_cracked_close")
	await look(Vector2(962, 760), 3.0)
	await shot("a2_22_blue_wrecked_close")
	red.health.take_damage(int(red.health.max_health * 0.3))
	await wait(0.2)
	await look(Vector2(462, 740), 3.0)
	await shot("a2_23_red_wrecked_close")
	blue.take_damage(blue.health.current_health)
	await wait(1.0)
	await look(Vector2(962, 780), 3.0)
	await shot("a2_24_blue_ruin_close")

	# --- Night ---------------------------------------------------------------
	tm.advance_phase()
	tm.time_left = 60.0
	await wait(0.5)
	await look(Vector2(330, 700))
	await shot("a2_30_home_night")
	await look(Vector2(1120, 720))
	await shot("a2_31_neighbor_ruin_night")
	await look(Vector2(-960, 700))
	await shot("a2_32_village_night")
	await look(Vector2(1520, 720))
	await shot("a2_33_blue_camp_night")
	await look(Vector2(480, 640), 1.0)
	await shot("a2_34_wide_night")
	await look(Vector2(-700, 640), 1.0)
	await shot("a2_35_wide_west_night")

	# Dawn: the neighbor rebuilds.
	tm.advance_phase()
	await wait(0.6)
	await look(Vector2(962, 760), 3.0)
	await shot("a2_40_blue_rebuilt_dawn")
	quit(0)
