extends SceneTree
## v0.12 CRAFT screenshots: the craft yard by the house (workbench, cooking pot, the meal
## chip on the HUD), a scarecrow by the field, the workbench menu and the pot menu.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v11_craft.gd -- <out dir>

var out_dir := "user://screenshots_v11_craft"
var player
var cam: Camera2D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func look_at(pos: Vector2, zoom: float = 2.0) -> void:
	player.global_position = pos
	cam.zoom = Vector2(zoom, zoom)
	cam.reset_smoothing()
	await wait(0.3)


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	root.get_node("TimeManager").reset()
	root.get_node("SaveManager").clear_pending()
	gs.golden_chance_override = 0.0
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	player = get_first_node_in_group("player")
	cam = player.get_node("Camera2D")
	var main: Node = root.get_node("Main")
	var craft = main.get_node("Craft")
	var plot = main.get_node("Overworld/Ground/RedFarmPlot")
	gs.coins = 400
	gs.wood = 40
	gs.flowers = 12
	for row in [[&"fish", 6], [&"berry", 5], [&"herb", 4], [&"stone", 9], [&"ore", 3], [&"fiber", 6], [&"honey", 1],
			[&"meal_stew", 2], [&"bandage", 1], [&"bomb", 2], [&"scarecrow_kit", 1], [&"fertilizer", 1]]:
		gs.add_item(row[0], row[1])

	# 1. The yard, a meal on the HUD, a scarecrow by the field above it.
	for i in plot.spots.size():
		plot.spots[i].plant(&"daisy")
		plot.spots[i].stage = 2 + i % 4
		plot.spots[i]._refresh_visual(false)
	await look_at(plot.get_center() + Vector2(0, 70))
	craft.use_item(&"scarecrow_kit")
	craft.use_item(&"meal_stew")
	await look_at(Vector2(332, 1040))
	await wait(0.6)
	await shot("v11_craft_yard")
	await look_at(Vector2(332, 940), 1.0)
	await shot("v11_craft_yard_wide")

	# 2. The menus.
	craft.menu.open_station(&"bench")
	await wait(0.6)
	craft.menu.select(&"gear_wood_shield")
	await wait(0.2)
	await shot("v11_craft_bench_menu")
	craft.menu.close()
	craft.menu.open_station(&"pot")
	await wait(0.6)
	craft.menu.select(&"meal_stew")
	await wait(0.2)
	await shot("v11_craft_pot_menu")
	craft.menu.close()
	quit()
