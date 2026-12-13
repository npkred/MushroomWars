extends SceneTree
## v0.9 PAD screenshots: menus driven by a (simulated) gamepad with their focus and pad
## prompts (title, HUD prompt, pad reticle, shop, build, town, pause, settings GAME +
## CONTROLS, medals, how to play, perk cards, results), plus keyboard versions of the
## shop footer and the settings CONTROLS tab. Run it once at 1920x1080 and once at the
## Steam Deck's 1280x800 (16:10: the canvas becomes 1920x1200) to check every screen.
##
## Run: xvfb-run -a -s "-screen 0 1280x800x24" godot --rendering-driver opengl3 \
##        --path . -s res://tests/shots/v09_pad.gd -- <output_folder> [1280x800]
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.
## Settings are never written (scripted run); medals stay in memory.

var out_dir := "user://screenshots_v09_pad"
var screen_size := Vector2i(1920, 1080)
var tag := "1080"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1 and args[1].contains("x"):
		var parts: PackedStringArray = args[1].split("x")
		screen_size = Vector2i(int(parts[0]), int(parts[1]))
		tag = parts[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join("v09pad_%s_%s.png" % [tag, shot_name]))
	print("saved ", shot_name)
	await process_frame


func wait(sec: float) -> void:
	# Menus pause the tree: wait in real time.
	await create_timer(sec, true, false, true).timeout


func pad_button(index: int, hold: float = 0.0) -> void:
	for pressed in [true, false]:
		var b := InputEventJoypadButton.new()
		b.button_index = index as JoyButton
		b.device = 0
		b.pressed = pressed
		b.pressure = 1.0 if pressed else 0.0
		Input.parse_input_event(b)
		await wait(hold if pressed and hold > 0.0 else 0.05)


func pad_axis(axis: int, value: float) -> void:
	var m := InputEventJoypadMotion.new()
	m.axis = axis as JoyAxis
	m.axis_value = value
	m.device = 0
	Input.parse_input_event(m)
	await wait(0.05)


func key(code: int) -> void:
	for pressed in [true, false]:
		var k := InputEventKey.new()
		k.physical_keycode = code as Key
		k.keycode = code as Key
		k.pressed = pressed
		Input.parse_input_event(k)
		await wait(0.05)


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
	var controls: Node = root.get_node("Controls")
	var medals: Node = root.get_node("Medals")
	var arcade: Node = root.get_node("Arcade")
	root.size = screen_size
	medals.persist = false
	root.get_node("Progress").paused = true
	arcade.paused = true
	var now := int(Time.get_unix_time_from_system())
	for id in ["first_harvest", "flowers_100", "first_ko", "combo_10", "night_3", "raid", "trolled", "sweep"]:
		medals.unlocked[id] = now

	# Title: the pad's first press focuses PLAY.
	change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await wait(1.8)
	await pad_button(JOY_BUTTON_DPAD_DOWN)
	await wait(0.4)
	await shot("01_title_pad")

	# In game by day: interaction prompt names the pad button.
	await _new_game()
	var player = get_first_node_in_group("player")
	var plot = get_first_node_in_group("red_plot")
	player.global_position = plot.spots[0].global_position + Vector2(0, 30)
	await pad_button(JOY_BUTTON_LEFT_STICK)
	await wait(2.8)  # the DAY 1 banner fades
	await shot("02_hud_day_pad_prompt")

	# Night with a gun: the in-world reticle follows the right stick.
	gs.coins = 900
	gs.wood = 200
	while gs.upgrade_village():
		pass
	for w in [&"pistol", &"shotgun", &"smg"]:
		if not gs.owns_weapon(w):
			gs.owned_weapons.append(w)
	gs.equip_weapon(&"shotgun")
	tm.advance_phase()
	player.global_position = Vector2(1400, 760)
	await wait(1.4)
	await pad_axis(JOY_AXIS_RIGHT_X, 0.8)
	await pad_axis(JOY_AXIS_RIGHT_Y, -0.45)
	await wait(0.5)
	await shot("03_night_pad_reticle")
	await pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	await pad_axis(JOY_AXIS_RIGHT_Y, 0.0)

	# Shop / build / town with the pad.
	gs.flowers = 12
	events.open_shop_requested.emit()
	await wait(0.8)
	await pad_button(JOY_BUTTON_DPAD_RIGHT)
	await wait(0.3)
	await shot("04_shop_pad")
	await pad_button(JOY_BUTTON_RIGHT_SHOULDER)
	await wait(0.6)
	await shot("05_shop_melee_pad")
	await key(KEY_SCROLLLOCK)
	await wait(0.3)
	await shot("06_shop_keyboard")
	await pad_button(JOY_BUTTON_B)
	await wait(0.3)
	await pad_button(JOY_BUTTON_LEFT_STICK)
	events.open_build_menu_requested.emit("VillageSite1")
	await wait(0.8)
	await pad_button(JOY_BUTTON_DPAD_RIGHT)
	await wait(0.3)
	await shot("07_build_pad")
	await pad_button(JOY_BUTTON_B)
	await wait(0.3)
	events.open_town_menu_requested.emit()
	await wait(0.8)
	await shot("08_town_pad")
	await pad_button(JOY_BUTTON_B)
	await wait(0.3)

	# Pause menu + its popups.
	await pad_button(JOY_BUTTON_START)
	await wait(0.5)
	await pad_button(JOY_BUTTON_DPAD_DOWN)
	await wait(0.3)
	await shot("09_pause_pad")
	var hud = current_scene.get_node("HUD")
	hud.get_node("%SettingsButton").pressed.emit()
	await wait(0.5)
	await shot("10_settings_game_pad")
	await pad_button(JOY_BUTTON_RIGHT_SHOULDER)
	await wait(0.4)
	await shot("11_settings_controls_pad")
	await key(KEY_SCROLLLOCK)
	var panel = hud._popup_layer.get_child(0)
	panel.start_capture(&"interact", 0)
	await wait(0.3)
	await shot("12_settings_controls_keys")
	panel.cancel_capture()
	await pad_button(JOY_BUTTON_B)
	await wait(0.3)
	await pad_button(JOY_BUTTON_LEFT_STICK)
	hud.get_node("%MedalsButton").pressed.emit()
	await wait(0.6)
	await pad_button(JOY_BUTTON_DPAD_RIGHT)
	await wait(0.3)
	await shot("13_medals_pad")
	await pad_button(JOY_BUTTON_B)
	await wait(0.3)
	hud.get_node("%HowToButton").pressed.emit()
	await wait(0.8)
	await shot("14_how_to_play")
	await pad_button(JOY_BUTTON_B)
	await wait(0.3)
	if hud._popup_layer:
		hud._popup_layer.get_child(0).queue_free()
		await wait(0.2)
	hud._toggle_pause()
	await wait(0.3)

	# Perk cards with the pad hint.
	arcade.paused = false
	arcade.offer_perks = true
	arcade.add_xp(arcade.get_xp_to_next())
	await wait(1.4)
	await pad_button(JOY_BUTTON_DPAD_RIGHT)
	await wait(0.4)
	await shot("15_perk_cards_pad")
	await pad_button(JOY_BUTTON_A)
	await wait(1.6)
	arcade.offer_perks = false
	arcade.paused = true

	# Results (RUN's screen) at this size.
	arcade.score = 52340
	arcade.level = 9
	gs.day_number = 6
	gs.is_game_over = true
	tm.stop()
	events.game_over.emit("The evil blue neighbor flattened your house on night 6!")
	events.game_results_ready.emit({"score": 52340, "high_score": 52340, "new_high_score": true, "level": 9,
		"day": 6, "nights_survived": 5, "kos": 23, "best_combo": 31, "perks": [&"thicc_stem", &"zoomies"]})
	await wait(7.5)
	await pad_button(JOY_BUTTON_DPAD_DOWN)
	await wait(0.3)
	await shot("16_results_pad")

	controls.set_pad_used(1, false)
	paused = false
	quit(0)
