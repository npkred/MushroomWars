extends SceneTree
## v0.6 stream A3 screenshots: farm plots at every stage, watered vs dry,
## golden flowers, the neighbor's plot, interiors, weapons and tools in hand.
## Needs a real display (not --headless):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --path . \
##       -s res://tests/shots/a3_farm.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots_a3"
var hud_visible := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		hud_visible = args[1] == "hud"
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


func set_plot(plot, stages: Array, waters: Array = []) -> void:
	for i in plot.spots.size():
		var spot = plot.spots[i]
		spot.stage = stages[i % stages.size()]
		spot.water = 0.0
		if waters.size() > 0:
			spot.water = float(waters[i % waters.size()])
		spot.golden = false
		spot._set_golden(false)
		spot._refresh_visual(false)
		spot._update_wet(0.0, true)


func look_at(player, pos: Vector2) -> void:
	player.global_position = pos
	var cam = player.get_node("Camera2D")
	cam.reset_smoothing()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	sm.clear_pending()
	gs.golden_chance_override = 0.0
	root.get_node("Progress").paused = true
	if root.has_node("Arcade"):
		root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	var hud = current_scene.get_node("HUD")
	hud.visible = hud_visible
	var report = current_scene.find_child("NightReport", true, false)
	var player = get_first_node_in_group("player")
	var plot = get_first_node_in_group("red_plot")
	var ground = current_scene.get_node("Overworld/Ground")
	var red_plot = ground.get_node("RedFarmPlot")
	var blue_plot = ground.get_node("BlueFarmPlot")
	tm.time_left = 999.0

	# 1. Your plot: every stage side by side, some watered.
	set_plot(red_plot, [1, 2, 3, 4, 5, 3, 4, 5], [0, 20, 8, 0, 0, 14, 0, 0])
	look_at(player, red_plot.global_position + Vector2(150, 40))
	await wait(1.0)
	await shot("a3_01_red_plot_mixed")

	# 2. Watered vs dry: left half soaked, right half dry, same stage.
	set_plot(red_plot, [2, 2, 3, 3, 3, 3, 2, 2], [20, 20, 20, 20, 0, 0, 0, 0])
	await wait(0.3)
	await shot("a3_02_watered_vs_dry")

	# 3. Golden blooms next to normal ones.
	set_plot(red_plot, [5])
	red_plot.spots[1]._set_golden(true)
	red_plot.spots[4]._set_golden(true)
	red_plot.spots[7]._set_golden(true)
	await wait(1.0)
	await shot("a3_03_golden")
	set_plot(red_plot, [5])

	# 4. The four extra fields, one stage each (seeded, sprout, leafy, buds).
	gs.add_coins(5000)
	for i in 4:
		gs.buy_upgrade(&"farm_more_fields")
	await wait(0.3)
	var fields := ["Field2", "Field3", "Field4", "Field5"]
	for i in fields.size():
		set_plot(ground.get_node(fields[i]), [i + 1], [20 if i % 2 == 0 else 0])
	look_at(player, Vector2(-315, 860))
	await wait(1.0)
	await shot("a3_04_fields_stages_1_to_4")

	# 5. The neighbor's mirrored plot.
	set_plot(blue_plot, [5, 4, 3, 5, 2, 5, 1, 4], [0, 20, 0, 0, 20, 0, 0, 20])
	look_at(player, blue_plot.global_position + Vector2(-150, 40))
	await wait(1.0)
	await shot("a3_05_blue_plot")

	# 6. Tools in hand: watering and chopping.
	set_plot(red_plot, [3, 2, 4, 3, 2, 3, 4, 2], [0])
	var spot = red_plot.spots[6]
	look_at(player, spot.global_position + Vector2(-28, 10))
	await wait(0.6)
	spot.interact(player)
	await wait(0.2)
	await shot("a3_06_watering")
	var tree = current_scene.get_node("Overworld/YSort/Tree1")
	look_at(player, tree.global_position + Vector2(-40, 16))
	await wait(0.6)
	if tree.has_method("interact"):
		tree.interact(player)
	await wait(0.12)
	await shot("a3_07_chop")

	# 7. Weapons in hand.
	gs.buy_weapon(&"sword")
	gs.buy_weapon(&"bow")
	gs.equip_weapon(&"sword")
	look_at(player, Vector2(700, 900))
	player.aim = Vector2.RIGHT
	await wait(0.6)
	await shot("a3_08_sword_idle")
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.08)
	await shot("a3_09_sword_swing")
	gs.equip_weapon(&"bow")
	await wait(0.3)
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.12)
	await shot("a3_10_bow_arrow")
	hud.visible = true
	await wait(0.2)
	await shot("a3_11_weapon_card_hud")
	hud.visible = hud_visible

	# 8. Interiors (instant travel). Day first, then night.
	var shop_room = root.find_child("ShopInterior", true, false)
	player.enter_area(shop_room, shop_room.get_entry_position() + Vector2(0, -40))
	await wait(0.8)
	await shot("a3_12_shop_interior")
	var red_room = root.find_child("RedHouseInterior", true, false)
	player.enter_area(red_room, red_room.get_entry_position() + Vector2(-60, -60))
	await wait(0.8)
	await shot("a3_13_red_house_day")
	tm.advance_phase()
	tm.time_left = 60.0
	await wait(2.0)
	await shot("a3_14_red_house_night")
	var blue_room = root.find_child("BlueHouseInterior", true, false)
	player.enter_area(blue_room, blue_room.get_entry_position() + Vector2(-200, -40))
	await wait(0.8)
	await shot("a3_15_blue_house_night")
	blue_room.get_node("Chest").interact(player)
	await wait(0.6)
	await shot("a3_16_blue_house_chest_open")

	# 9. Night farm (mood).
	player.enter_area(null, red_plot.global_position + Vector2(150, 40))
	set_plot(red_plot, [5, 4, 5, 3, 5, 4, 5, 5], [0, 20, 0, 20, 0, 0, 0, 0])
	red_plot.spots[2]._set_golden(true)
	await wait(1.5)
	if report:
		report.hide()
	await shot("a3_17_night_farm")
	quit()
