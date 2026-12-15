extends SceneTree
## v0.10 [HOME] screenshots: your house with the starter furniture, fully furnished by day
## and at night, the furniture catalog and the flower chest menu.
## Needs a real display (not --headless):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v10_home.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots_v10_home"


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


func frames(n: int) -> void:
	for i in n:
		await process_frame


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
	await frames(20)
	var catalog = load("res://data/furniture/furniture_catalog.gd")
	var player = get_first_node_in_group("player")
	var room = current_scene.get_node("Overworld/YSort/RedHouseInterior")
	var home = room.get_node("Home")
	var hud = current_scene.get_node("HUD")
	player.enter_area(room, room.get_entry_position() + Vector2(-60, -60))
	await frames(10)
	await shot("home_1_start")

	# Everything from the catalog.
	gs.coins = 5000
	gs.wood = 500
	for id in catalog.get_ids(false):
		gs.buy_furniture(id)
	gs.coins = 240
	gs.wood = 12
	gs.flowers = 34
	gs.store_flowers(20)
	hud.visible = false
	await frames(20)
	await shot("home_2_furnished_day")
	tm.advance_phase()
	await frames(40)
	await shot("home_3_furnished_night")
	hud.visible = true

	# The catalog: some pieces owned, one asking "SELL FOR n?", some too dear.
	for id in [&"stove", &"tub", &"gramophone", &"portrait"]:
		gs.sell_furniture(id)
	gs.coins = 130
	gs.wood = 4
	home.get_node("CatalogTable").interact(player)
	await frames(30)
	home.catalog_menu.get_card(&"armchair").pressed.emit()
	await frames(20)
	await shot("home_4_catalog")
	home.catalog_menu.close()
	await frames(5)

	home.get_node("FlowerChest").interact(player)
	await frames(40)
	await shot("home_5_chest")
	home.chest_menu.close()
	await frames(5)
	quit()
