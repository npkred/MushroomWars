extends SceneTree
## Takes screenshots of key moments (title, day, night fight, shop) so you can
## check the look without playing. Needs a real display (not --headless).
##
## Run:  godot --path . -s res://tests/screenshot_tour.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots"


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


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	root.size = Vector2i(1920, 1080)

	change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await wait(0.5)
	await shot("01_title")

	gs.reset()
	tm.reset()
	sm.clear_pending()
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.5)
	var plot = get_first_node_in_group("red_plot")
	var player = get_first_node_in_group("player")
	# A mix of stages so every look is visible: empty, thirsty, watered, blooming.
	var stages := [5, 4, 3, 2, 1, 0, 5, 3]
	for i in plot.spots.size():
		var spot = plot.spots[i]
		spot.stage = stages[i]
		spot.water = GameConfig.WATER_LASTS_SEC if i % 3 != 1 else 0.0
		spot._refresh_visual(false)
	var blue_plot = get_first_node_in_group("blue_plot")
	for i in blue_plot.spots.size():
		blue_plot.spots[i].stage = [5, 4, 2, 5, 3, 1, 5, 4][i]
		blue_plot.spots[i]._refresh_visual(false)
	player.global_position = Vector2(330, 870)
	await wait(1.2)
	await shot("02_day_farming")
	player.global_position = Vector2(1180, 740)
	await wait(1.2)
	await shot("02b_neighbor_farm")

	tm.advance_phase()
	tm.time_left = 40.0
	player.global_position = Vector2(640, 800)
	await wait(5.0)
	await shot("03_night_neighbor_attacks")

	tm.advance_phase()
	await wait(0.3)
	gs.add_coins(120)
	gs.add_flowers(12)
	root.get_node("Events").open_shop_requested.emit()
	await wait(0.4)
	await shot("04_shop")

	paused = false
	sm.delete_save()
	quit(0)
