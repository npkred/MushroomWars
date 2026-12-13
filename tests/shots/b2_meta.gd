extends SceneTree
## Stream B2 screenshots: title, medals screen, how to play, a medal toast in
## game, the pause menu and the results screen. Medals never touch the disk
## (persist off) and the arcade records come from a temp file.
##
## Run: xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 \
##        --path . -s res://tests/shots/b2_meta.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots_b2"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	var medals: Node = root.get_node("Medals")
	var arcade: Node = root.get_node("Arcade")
	var events: Node = root.get_node("Events")
	root.size = Vector2i(1920, 1080)

	# A player who has been at it for a while (in memory only).
	medals.persist = false
	medals.reset_all()
	var now := int(Time.get_unix_time_from_system())
	for id in ["first_harvest", "flowers_100", "first_ko", "combo_10", "night_3", "raid", "level_5", "trolled",
			"logo_masher", "sweep", "golden_10", "boss", "wood_100", "helpers_3", "kos_25"]:
		medals.unlocked[id] = now
	medals.stats = {"flowers": 420, "kos": 31, "best_combo": 18, "best_night": 4, "dodges": 9, "wood": 120,
		"golden": 11, "best_level": 7, "best_score": 6400, "most_coins": 640, "stolen": 12, "knocked_out": 3, "shop_visits": 8}
	var records_path := out_dir.path_join("arcade_records_b2.json")
	var f := FileAccess.open(records_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"high_score": 48210, "best_level": 12, "best_day": 9}))
	f.close()
	medals.records_path = records_path

	change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await wait(1.8)
	await shot("b2_01_title")

	current_scene._open_medals()
	await wait(0.6)
	await shot("b2_02_medals")
	current_scene.popups.get_child(0).close()
	await wait(0.2)
	current_scene._open_how_to()
	await wait(0.8)
	await shot("b2_03_how_to_play")
	current_scene.popups.get_child(0).close()

	# In game: a medal toast.
	gs.reset()
	tm.reset()
	sm.clear_pending()
	arcade.reset()
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(1.0)
	var player = get_first_node_in_group("player")
	player.global_position = Vector2(420, 820)
	await wait(2.6)  # the DAY 1 banner fades first
	medals.unlock(&"flowers_1000")
	medals.unlock(&"combo_25")
	await wait(1.25)
	await shot("b2_04_medal_toast")

	# Pause menu.
	var hud = current_scene.get_node("HUD")
	hud._toggle_pause()
	await wait(0.5)
	await shot("b2_05_pause_menu")
	hud._toggle_pause()
	await wait(0.2)

	# Results: game over + the arcade's results.
	arcade.score = 52340
	arcade.level = 9
	gs.day_number = 6
	gs.is_game_over = true
	tm.stop()
	events.game_over.emit("The evil blue neighbor flattened your house on night 6!")
	events.game_results_ready.emit({"score": 52340, "high_score": 52340, "new_high_score": true, "level": 9,
		"day": 6, "nights_survived": 5, "kos": 23, "best_combo": 31, "perks": [&"thicc_stem", &"zoomies", &"angry_spores"]})
	await wait(1.6)
	await shot("b2_06_results_tally")
	await wait(6.0)
	await shot("b2_07_results")

	DirAccess.remove_absolute(records_path)
	paused = false
	quit(0)
