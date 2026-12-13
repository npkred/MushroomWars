extends SceneTree
## v0.9 ONB look check: the guided tutorial step by step (day 1, night 1, dawn), the bubble
## docked over the shop / Town Hall menus, first-time hints (gun, perk, lot), gamepad
## button caps, the decluttered day-1 HUD vs the full HUD of a later save, the pause menu's
## SKIP TUTORIAL, the settings TUTORIAL row and the four how-to-play pages.
## Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v09_onb.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots_v09_onb"
var gs: Node
var tm: Node
var events: Node
var main: Node
var hud: Node
var tut: Node
var player


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func place(pos: Vector2) -> void:
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.camera.reset_smoothing()


## Lets the "NICE!" gap pass quickly, then waits for `id` to be on screen.
func next_step(id: StringName) -> void:
	for i in 150:
		if tut._gap > 0.05:
			tut._gap = 0.05
		await process_frame
		if tut.get_step() == id and tut._gap <= 0.0:
			break
	await wait(0.45)


func nearest_spot(state: StringName):
	return tut._find_spot(state)


func _run() -> void:
	gs = root.get_node("GameState")
	tm = root.get_node("TimeManager")
	events = root.get_node("Events")
	var arcade: Node = root.get_node("Arcade")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	root.get_node("SaveManager").clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	arcade.paused = true
	Fx.hit_stop_enabled = false
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.8)
	main = current_scene
	hud = main.get_node("HUD")
	tut = main.get_node("Tutorial")
	player = get_first_node_in_group("player")
	var neighbor = get_first_node_in_group("enemy")
	tut.enabled_override = 1
	tut.hints_override = 1
	tut.restart()
	await wait(1.2)
	await shot("01_day1_walk_decluttered_hud")

	# --- Day 1 -------------------------------------------------------------------------
	tut._walked = 999.0
	await next_step(&"plant")
	var plot = null
	for p in get_nodes_in_group("red_plot"):
		if p.is_unlocked():
			plot = p
			break
	place(plot.global_position + Vector2(-260, 60))
	await wait(0.8)
	await shot("02_plant_arrow")
	var spot = nearest_spot(&"empty")
	place(spot.global_position + Vector2(0, 6))
	spot.interact(player)
	await next_step(&"water")
	await shot("03_water")
	while player.is_busy():
		await process_frame
	spot.interact(player)
	await next_step(&"grow")
	await shot("04_grow")
	spot.stage = 5
	spot._refresh_visual(false)
	await next_step(&"harvest")
	while player.is_busy():
		await process_frame
	spot.interact(player)
	await next_step(&"sell")
	await wait(0.2)
	await shot("05_flowers_chip_pops_sell")
	place(main.get_node("Overworld/YSort/Shop").global_position + Vector2(0, 160))
	await wait(0.8)
	await shot("06_sell_arrow_to_shop")
	events.open_shop_requested.emit()
	await wait(0.8)
	await shot("07_shop_sell_docked")
	gs.sell_all_flowers()
	gs.coins = maxi(gs.coins, 60)
	await next_step(&"buy")
	await shot("08_shop_buy_pistol")
	gs.buy_weapon(&"pistol")
	await next_step(&"free")
	main.get_node("ShopMenu").close()
	place(plot.global_position + Vector2(-200, 140))
	await wait(1.4)
	await shot("09_free_time_gun_hint")
	tut._close_hint()
	tm.time_left = 12.0
	await next_step(&"dusk")
	await wait(0.4)
	await shot("10_dusk_warning")

	# --- Night 1 ------------------------------------------------------------------------
	tm.advance_phase()
	neighbor.process_mode = Node.PROCESS_MODE_DISABLED
	neighbor.global_position = player.global_position + Vector2(330, -20)
	await next_step(&"attack")
	await wait(1.0)
	await shot("11_night_attack")
	events.player_hit_landed.emit(neighbor, 5, false)
	await next_step(&"roll")
	await shot("12_night_roll")
	tut._count(&"roll")
	await next_step(&"defend")
	await shot("13_night_defend")

	# --- Dawn -------------------------------------------------------------------------
	tm.advance_phase()
	await next_step(&"town")
	await wait(1.6)
	await shot("14_dawn_town_hall")
	events.open_town_menu_requested.emit()
	await next_step(&"jobs")
	await shot("15_town_jobs_docked")
	main.get_node("TownMenu").close()
	await next_step(&"finish")
	await shot("16_finish")
	tut._count(&"click")
	await wait(0.4)
	await shot("17_all_done_full_hud")
	await wait(1.6)

	# --- Hints ------------------------------------------------------------------------
	arcade.paused = false
	arcade.offer_perks = true
	arcade.add_xp(arcade.get_xp_to_next() - arcade.xp)
	await wait(1.8)
	await shot("18_perk_hint")
	var cards = main.get_node("ArcadeOverlay").perk_cards
	if cards and cards.has_method("_choose"):
		cards._choose(0)
	await wait(1.2)
	arcade.paused = true
	paused = false
	for site in get_nodes_in_group("build_site"):
		if site.get_building() == null and site.is_unlocked():
			place(site.global_position + Vector2(-40, 60))
			break
	tut._since_start = 60.0
	await wait(1.5)
	await shot("19_villagers_hint")
	tut._close_hint()
	await wait(0.8)
	await shot("19b_lot_hint")
	tut._close_hint()

	# --- Gamepad caps, late save, pause, settings, how to play ---------------------------
	gs.day_number = 1
	tut.force_step(&"plant")
	place(plot.global_position + Vector2(-260, 60))
	root.get_node("Controls")._set_pad_used(1, true)
	await wait(1.0)
	await shot("20_gamepad_caps")
	hud._toggle_pause()
	await wait(0.6)
	await shot("21_pause_skip_tutorial")
	hud._toggle_pause()
	root.get_node("Controls")._set_pad_used(1, false)
	gs.day_number = 5
	tut.restart()
	await wait(1.4)
	await shot("22_late_save_full_hud")
	hud._toggle_pause()
	await wait(0.4)
	hud.get_node("%SettingsButton").pressed.emit()
	await wait(0.6)
	await shot("23_settings_tutorial_row")
	var panel = hud._popup_layer.get_child(0) if hud._popup_layer else null
	if panel:
		panel.close()
	await wait(0.3)
	var how = load("res://scenes/ui/meta/how_to_play.gd").create()
	var popup := CanvasLayer.new()
	popup.layer = 7  # like the pause menu's popups
	main.add_child(popup)
	popup.add_child(how)
	for i in 4:
		how.show_page(i)
		await wait(0.6)
		await shot("%d_how_to_play_page%d" % [24 + i, i + 1])
	root.get_node("Controls")._set_pad_used(1, true)
	await wait(0.3)
	await shot("28_how_to_play_pad_tabs")
	root.get_node("Controls")._set_pad_used(1, false)
	how.close()
	await wait(0.2)
	tut.enabled_override = -1
	tut.hints_override = -1
	quit()
