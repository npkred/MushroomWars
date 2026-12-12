extends SceneTree
## Takes screenshots of key moments (title, day, night fight, shop, weapons,
## interiors) so you can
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
	current_scene.get_node("ShopMenu").close()
	paused = false
	await wait(0.2)

	# Weapons: sword in hand, then an arrow in flight.
	gs.add_coins(200)
	gs.buy_weapon(&"sword")
	gs.buy_weapon(&"bow")
	gs.equip_weapon(&"sword")
	player.global_position = Vector2(700, 900)
	player.aim = Vector2.RIGHT
	await wait(0.6)
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.08)
	await shot("05_sword")
	gs.equip_weapon(&"bow")
	await wait(0.3)
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.15)
	await shot("06_bow_arrow")

	# Interiors (travel instantly via enter_area, skipping the fade).
	var shop_room = root.find_child("ShopInterior", true, false)
	player.enter_area(shop_room, shop_room.get_entry_position() + Vector2(0, -60))
	await wait(0.8)
	await shot("07_shop_interior")
	var red_room = root.find_child("RedHouseInterior", true, false)
	player.enter_area(red_room, red_room.get_entry_position() + Vector2(-60, -90))
	await wait(0.8)
	await shot("08_red_house_interior")
	tm.advance_phase()
	var blue_room = root.find_child("BlueHouseInterior", true, false)
	player.enter_area(blue_room, blue_room.get_entry_position() + Vector2(-260, -40))
	await wait(0.8)
	await shot("09_blue_house_interior_night")

	# v0.4: homestead (fields, watering, trees, village, helpers).
	player.enter_area(null, Vector2(-300, 760))
	tm.advance_phase()  # day
	gs.add_coins(600)
	gs.add_wood(80)
	gs.buy_upgrade(&"farm_more_fields")
	gs.buy_upgrade(&"farm_more_fields")
	var ground = current_scene.get_node("Overworld/Ground")
	var ysort = current_scene.get_node("Overworld/YSort")
	var field2 = ground.get_node("Field2")
	for i in field2.spots.size():
		field2.spots[i].stage = [1, 2, 3, 4, 5, 2, 3, 1][i]
		field2.spots[i].water = [0.0, 14.0, 6.0, 20.0, 0.0, 3.0, 0.0, 18.0][i]
		field2.spots[i]._refresh_visual(false)
	player.global_position = field2.global_position + Vector2(24, 10)
	await wait(1.0)
	var thirsty = field2.spots[6]  # next to the player, so E picks it
	thirsty.interact(player)
	await wait(0.18)
	await shot("10_watering")

	gs.build("VillageSite1", &"farmhand_hut")
	gs.build("VillageSite2", &"woodcutter_hut")
	gs.build("VillageSite4", &"guard_hut")
	gs.build("VillageSite5", &"market_stall")
	ysort.get_node("Tree3").felled_on_day = gs.day_number
	ysort.get_node("Tree3")._refresh()
	player.global_position = Vector2(-900, 760)
	await wait(4.0)
	await shot("11_village")
	ysort.get_node("VillageSite3").interact(player)
	await wait(0.4)
	await shot("12_build_menu")
	current_scene.get_node("BuildMenu").close()

	tm.advance_phase()  # night: he hires at the next dawn, so skip a full day
	tm.advance_phase()
	tm.advance_phase()
	player.global_position = Vector2(560, 760)
	await wait(7.0)
	await shot("13_night_minions")

	sm.delete_save()
	quit(0)
