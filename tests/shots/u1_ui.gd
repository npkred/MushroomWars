extends SceneTree
## Stream U1 screenshots: the shop (every tab, a buy, a locked gun), the build
## menu (empty village lot, defense lot, upgrade panel), the Town Hall menu,
## the HUD at night (ammo, hotbar, wave, village chips, wreck alert), the pause
## menu + settings, the title screen and how to play.
##
## Run: xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 \
##        --path . -s res://tests/shots/u1_ui.gd -- <output_folder> [only_prefix]
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots_u1"
var only := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		only = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)
	await process_frame


func wait(sec: float) -> void:
	# Menus pause the tree: wait in real time.
	await create_timer(sec, true, false, true).timeout


func want(prefix: String) -> bool:
	return only == "" or prefix.begins_with(only)


func _new_game() -> void:
	var gs: Node = root.get_node("GameState")
	gs.reset()
	root.get_node("TimeManager").reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Arcade").reset()
	root.get_node("Progress").reset()
	paused = false
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var events: Node = root.get_node("Events")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	root.get_node("Progress").paused = true

	await _new_game()
	var player = get_first_node_in_group("player")
	player.global_position = Vector2(180, 840)
	await wait(2.8)  # DAY 1 banner fades

	if want("u1_0"):
		# Shop: a mid-game wallet, Town Hall Lv 2, a few things owned.
		gs.coins = 260
		gs.wood = 40
		gs.flowers = 14
		gs.village_level = 2
		gs.owned_weapons.append(&"pistol")
		gs.owned_weapons.append(&"sword")
		gs.equip_weapon(&"pistol")
		gs.upgrade_levels[&"house_walls"] = 2
		gs.upgrade_levels[&"player_strength"] = 1
		gs.upgrade_levels[&"farm_fertilizer"] = 5
		events.open_shop_requested.emit()
		var shop = current_scene.get_node("ShopMenu")
		await wait(0.8)
		await shot("u1_01_shop_guns")
		var shotgun = shop.get_card(&"shotgun")
		shotgun.grab_focus()
		await wait(0.3)
		shop._on_card_pressed(shotgun)
		await wait(0.22)
		await shot("u1_02_shop_buy")
		await wait(1.2)
		shop._on_card_pressed(shop.get_card(&"rifle"))
		await wait(0.15)
		await shot("u1_03_shop_locked")
		for t in [&"melee", &"hero", &"farm", &"town"]:
			shop.select_tab(t)
			await wait(0.7)
			await shot("u1_04_shop_" + String(t))
		shop.close()
		await wait(0.2)

	if want("u1_1"):
		# Build menu: an empty village lot, a defense lot, then an upgrade panel.
		gs.coins = 180
		gs.wood = 30
		gs.village_level = 2
		gs.build("VillageSite2", &"woodcutter_hut")
		var bmenu = current_scene.get_node("BuildMenu")
		events.open_build_menu_requested.emit("VillageSite1")
		await wait(0.8)
		await shot("u1_10_build_village_lot")
		bmenu._on_card_pressed(bmenu.get_card(&"guard_hut"))
		await wait(0.25)
		await shot("u1_11_build_built")
		await wait(0.6)
		events.open_build_menu_requested.emit("DefenseSite1")
		await wait(0.8)
		await shot("u1_12_build_defense_lot")
		bmenu.close()
		var hut: Resource = load("res://data/buildings/guard_hut.tres")
		var old_max: int = hut.max_level
		var old_costs: Array[int] = hut.level_coin_costs
		var old_wood: Array[int] = hut.level_wood_costs
		hut.max_level = 3
		hut.level_coin_costs = [60, 140] as Array[int]
		hut.level_wood_costs = [10, 25] as Array[int]
		events.open_build_menu_requested.emit("VillageSite1")
		await wait(0.8)
		await shot("u1_13_build_upgrade_panel")
		bmenu._on_upgrade_pressed()
		await wait(0.35)
		await shot("u1_14_build_upgraded")
		bmenu.close()
		hut.max_level = old_max
		hut.level_coin_costs = old_costs
		hut.level_wood_costs = old_wood

	if want("u1_2"):
		# Town Hall menu.
		gs.coins = 420
		gs.wood = 90
		gs.village_level = 2
		if not gs.village.has("VillageSite3"):
			gs.build("VillageSite3", &"farmhand_hut")
		events.population_changed.emit(0, 4, 6)
		events.blue_village_level_changed.emit(2)
		events.open_town_menu_requested.emit()
		await wait(0.8)
		await shot("u1_20_town_menu")
		var town = current_scene.get_node("TownMenu")
		town._on_upgrade_pressed()
		await wait(0.4)
		await shot("u1_21_town_upgraded")
		town.close()

	if want("u1_3"):
		# HUD at night: gun with ammo + reload, hotbar, wave badge, village chips, alerts.
		gs.coins = 340
		gs.wood = 60
		gs.village_level = 3
		root.get_node("Arcade").paused = true
		for w in [&"pistol", &"shotgun", &"smg", &"sword"]:
			if not gs.owns_weapon(w):
				gs.owned_weapons.append(w)
		gs.equip_weapon(&"shotgun")
		if not gs.village.has("VillageSite1"):
			gs.build("VillageSite1", &"guard_hut")
		tm.advance_phase()
		await wait(1.2)
		events.village_level_changed.emit(3, false)
		events.population_changed.emit(0, 5, 8)
		events.ammo_changed.emit(&"shotgun", 3, 6, false)
		events.wave_started.emit(2, 3, 8)
		for i in 3:
			events.enemy_knocked_out.emit(null, Vector2.ZERO, &"raider")
		events.building_health_changed.emit("VillageSite1", 120, 120)
		events.building_health_changed.emit("VillageSite1", 80, 120)
		await wait(3.0)
		await shot("u1_30_hud_night")
		events.ammo_changed.emit(&"shotgun", 0, 6, true)
		events.reload_started.emit(&"shotgun", 1.6)
		events.building_wrecked.emit("VillageSite1")
		await wait(0.8)
		await shot("u1_31_hud_reload_wreck")
		events.reload_finished.emit(&"shotgun")
		events.ammo_changed.emit(&"shotgun", 6, 6, false)
		events.wave_cleared.emit(2, 3)
		await wait(0.5)
		await shot("u1_32_hud_wave_cleared")
		events.all_waves_cleared.emit(gs.day_number, 75)
		gs.equip_weapon(&"sword")
		await wait(0.5)
		await shot("u1_33_hud_all_clear_melee")

	if want("u1_4"):
		# Pause menu + settings popup.
		var hud = current_scene.get_node("HUD")
		hud._toggle_pause()
		await wait(0.6)
		await shot("u1_40_pause")
		hud.get_node("%SettingsButton").pressed.emit()
		await wait(0.6)
		await shot("u1_41_settings")
		hud._popup_layer.get_child(0).close()
		await wait(0.2)
		hud._toggle_pause()
		await wait(0.2)

	if want("u1_5"):
		# Title screen + how to play.
		paused = false
		change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
		await wait(3.0)
		print("time_scale ", Engine.time_scale, " fps ", Engine.get_frames_per_second())
		await shot("u1_50_title")
		current_scene._open_settings()
		await wait(0.6)
		await shot("u1_51_title_settings")
		current_scene.popups.get_child(0).close()
		await wait(0.2)
		current_scene._open_how_to()
		await wait(0.8)
		await shot("u1_52_how_to_play")

	paused = false
	quit(0)
