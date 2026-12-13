extends RefCounted
## v0.9 SHIP: the demo gate (ends a demo build at the dawn after night DEMO_LAST_NIGHT,
## only with the "demo" feature / override; resumes straight into the end screen; the
## screen blocks game keys and its TITLE button works), the playtest log (off in
## scripted runs; when a test turns it on: the expected fields per session, day and
## night, written to the test's own folder) and the F8 feedback note.
## No class names that use autoloads here (see smoke_test.gd).

const TEST_DIR := "user://ship_test_playtest"


func run(t) -> void:
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var playtest: Node = t.root.get_node("Playtest")
	var sm: Node = t.root.get_node("SaveManager")

	# --- Playtest is off in scripted runs ------------------------------------------------
	t.check(playtest.enabled == false and not playtest.should_enable(), "playtest log is off in scripted runs")
	await t.new_game()
	t.check(not playtest.is_active(), "no session (and no file) while it is off")

	# --- Not a demo build: nothing ends ------------------------------------------------
	print("  demo gate: full game")
	var main: Node = t.current_scene
	var gate: Node = main.get_node("Demo")
	t.check(gate.demo_override == -1 and not gate.is_demo(), "the editor / test run is not a demo build")
	var ended_nights: Array = []
	var on_end := func(n: int) -> void: ended_nights.append(n)
	events.demo_ended.connect(on_end)
	gate.end_delay = 0.15
	await _play_to_dawn(t, GameConfig.DEMO_LAST_NIGHT + 1)
	await t.wait_sec(0.4)
	t.check(not gate.ended and main.get_node_or_null("DemoEndLayer") == null and not t.paused,
		"full game: no demo end after night %d" % GameConfig.DEMO_LAST_NIGHT)

	# --- Demo build: ends at the right dawn --------------------------------------------
	print("  demo gate: demo build")
	await t.new_game()
	main = t.current_scene
	gate = main.get_node("Demo")
	gate.demo_override = 1
	gate.end_delay = 0.15
	t.check(gate.is_demo(), "demo_override = 1 makes a demo")
	await _play_to_dawn(t, GameConfig.DEMO_LAST_NIGHT)
	await t.wait_sec(0.4)
	t.check(not gate.ended and ended_nights.is_empty(), "the demo goes on through day %d" % GameConfig.DEMO_LAST_NIGHT)
	await _play_to_dawn(t, GameConfig.DEMO_LAST_NIGHT + 1)
	t.check(gate.ended and main.get_node_or_null("DemoEndLayer") == null, "the screen waits for the sunrise")
	await t.wait_sec(0.4)
	var layer: Node = main.get_node_or_null("DemoEndLayer")
	t.check(layer != null and t.paused, "the dawn after night %d: end screen up, game paused" % GameConfig.DEMO_LAST_NIGHT)
	t.check(ended_nights == [GameConfig.DEMO_LAST_NIGHT], "Events.demo_ended(%d)" % GameConfig.DEMO_LAST_NIGHT)
	t.check(int(sm.peek_save().get("day", 0)) == GameConfig.DEMO_LAST_NIGHT + 1,
		"the dawn autosave ran first (the full game continues the demo's save)")
	if layer:
		var screen: Node = layer.get_node("DemoEndScreen")
		var platform: Node = t.root.get_node("Platform")
		t.check(screen.wishlist_button.visible == platform.has_store_page(), "WISHLIST only with a store page")
		t.check(screen.title_button.visible and screen.quit_button.visible, "TITLE and QUIT buttons")
		await t.wait_frames(2)
		t.check(screen.first_button().has_focus(), "keyboard / gamepad focus on the first button")
		t.check(screen.find_child("Value_nights", true, false).text == str(GameConfig.DEMO_LAST_NIGHT),
			"stats: nights survived")
		t.check(screen.find_child("Subtitle", true, false).text.contains(GameConfig.GAME_TITLE),
			"the screen names the game from GameConfig")
		# Game keys don't reach the world underneath (T would open the town menu).
		var town: CanvasLayer = main.get_node("TownMenu")
		_press(t, KEY_T)
		await t.wait_frames(3)
		t.check(not town.visible and t.paused, "game keys are blocked under the end screen")
		gate.end_demo()
		t.check(main.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("DemoEndLayer")).size() == 1,
			"end_demo() is idempotent")
		screen.title_button.pressed.emit()
		await t.wait_frames(4)
		t.check(t.current_scene.name == "TitleScreen" and not t.paused, "TITLE goes back to the title screen")
	events.demo_ended.disconnect(on_end)

	# --- Loading a demo save past the end: straight to the screen ----------------------
	print("  demo gate: resume")
	await t.new_game()
	main = t.current_scene
	gate = main.get_node("Demo")
	gate.demo_override = 1
	gs.day_number = GameConfig.DEMO_LAST_NIGHT + 2
	tm.begin()  # what a load does: re-announce the phase with resuming = true
	await t.wait_frames(2)
	t.check(gate.ended and main.get_node_or_null("DemoEndLayer") != null, "a save past the demo's end opens the screen at once")
	t.paused = false

	# --- Playtest log ------------------------------------------------------------------
	print("  playtest log")
	_clear_dir(TEST_DIR)
	playtest.enabled = true
	playtest.log_dir = TEST_DIR
	await t.new_game()
	main = t.current_scene
	t.check(playtest.is_active() and playtest.session.started_as == "new", "a new game opens a session")
	var path: String = playtest.session_path
	t.check(path.begins_with(TEST_DIR) and FileAccess.file_exists(path), "the log is written to the test's folder")
	var player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	var house = t.get_first_node_in_group("red_house")
	player.global_position = Vector2(-600, 760)
	gs.add_coins(500)
	var coins_before: int = gs.coins
	t.check(gs.buy_weapon(&"pistol"), "buy the pistol")
	var price: int = coins_before - gs.coins
	await t.wait_frames(2)
	events.open_shop_requested.emit()
	await t.wait_sec(0.25)
	main.get_node("ShopMenu").close()
	await t.wait_frames(2)
	tm.advance_phase()  # night 1
	await t.wait_frames(2)
	player.take_damage(7, null)
	events.enemy_knocked_out.emit(null, Vector2.ZERO, &"minion")
	house.take_damage(30, null)
	events.wave_started.emit(1, 2, 5)
	events.wave_cleared.emit(1, 2)
	neighbor.global_position = player.global_position + Vector2(60, 0)
	neighbor.set_physics_process(false)
	player.take_damage(99999, null)
	await t.wait_frames(2)
	neighbor.set_physics_process(true)
	var hp_at_dawn: int = house.health.current_health
	tm.advance_phase()  # dawn, day 2
	await t.wait_frames(2)
	t.check(playtest.write_now(), "write_now()")
	var log := _read_json(path)
	for key in ["log_version", "game", "version", "session_id", "build", "mode", "difficulty",
			"difficulty_name", "grudge", "started_as", "start_day", "phases", "purchases", "deaths",
			"waves", "feedback", "totals", "timeline", "play_sec", "menus"]:
		t.check(log.has(key), "log field %s" % key)
	t.check(log.get("game") == GameConfig.GAME_TITLE and log.get("mode") == "solo"
		and int(log.get("difficulty", -1)) == gs.difficulty, "game, mode and difficulty")
	var phases: Array = log.get("phases", [])
	t.check(phases.size() == 3 and phases[0].kind == "day" and phases[1].kind == "night" and phases[2].kind == "day",
		"one record per day / night (day 1, night 1, day 2)")
	if phases.size() >= 2:
		var day1: Dictionary = phases[0]
		var night1: Dictionary = phases[1]
		t.check(int(day1.coins_earned) >= 500 and int(day1.coins_spent) >= price, "day 1: coins earned and spent")
		t.check(int(night1.damage_taken) >= 7 and int(night1.player_kos) == 1, "night 1: damage taken, knocked out once")
		t.check(int(night1.kos.get("minion", 0)) == 1, "night 1: KOs by kind")
		t.check(int(night1.town_hall_damage) >= 30 and int(night1.town_hall_min) <= hp_at_dawn,
			"night 1: Town Hall damage and lowest HP")
		t.check(night1.get("town_hall_hp_at_dawn", [])[0] == hp_at_dawn, "night 1: Town Hall HP at dawn")
		t.check(int(night1.waves_started) == 1 and int(night1.waves_cleared) == 1, "night 1: waves started / cleared")
	var buys: Array = log.get("purchases", [])
	t.check(buys.size() == 1 and buys[0].id == "pistol" and int(buys[0].coins) == price and buys[0].phase == "day 1",
		"purchase with its cost (%d)" % price)
	var deaths: Array = log.get("deaths", [])
	t.check(deaths.size() == 1 and deaths[0].cause == "neighbor", "knocked out: cause = the nearest enemy")
	var waves: Array = log.get("waves", [])
	t.check(waves.size() == 1 and waves[0].cleared == true and int(waves[0].enemies) == 5, "wave results")
	t.check(int(log.get("menus", {}).get("shop", 0)) == 1 and float(log.get("menu_sec", 0.0)) > 0.0, "menu opens and menu time")

	# --- F8 feedback -------------------------------------------------------------------
	print("  F8 feedback")
	_press(t, KEY_F8)
	await t.wait_frames(3)
	var box: CanvasLayer = playtest.feedback_box
	t.check(box != null and box.visible and t.paused, "F8 opens the feedback box (game paused)")
	if box:
		t.check(not box.submit(), "an empty note is not sent")
		box.pick_fun(4)
		box.text_edit.text = "Night 1 was too easy"
		t.check(box.submit() and not box.visible and not t.paused, "SEND saves, closes and unpauses")
	var notes := DirAccess.get_files_at(TEST_DIR)
	var note_file := ""
	for f in notes:
		if f.begins_with("feedback_"):
			note_file = TEST_DIR.path_join(f)
	var note := _read_json(note_file) if note_file != "" else {}
	t.check(note.get("text") == "Night 1 was too easy" and int(note.get("fun", 0)) == 4,
		"the note is saved next to the log (text + fun)")
	t.check(note.get("session_id") == playtest.session.session_id and int(note.get("context", {}).get("day", 0)) == 2,
		"the note knows its session, day and phase")
	t.check((_read_json(path).get("feedback", []) as Array).size() == 1, "and is in the session log")

	# --- Game over + end of session ----------------------------------------------------
	print("  game over + end of session")
	house.take_damage(999999, null)
	await t.wait_frames(3)
	t.check(not (_read_json(path).get("game_over", {}) as Dictionary).is_empty(), "game over is logged")
	t.paused = false
	await t.new_game()  # leaving the world ends the session, the new world opens another
	log = _read_json(path)
	t.check(log.get("ended") == true and log.get("end", {}).get("reason") == "game_over", "the session ends (reason game_over)")
	t.check(playtest.is_active() and playtest.session_path != path, "the next world opens a new session")
	t.check(sm.save_game() and sm.load_game(), "save + load (continue)")
	t.change_scene_to_file("res://scenes/main/main.tscn")
	await t.wait_frames(5)
	t.check(playtest.is_active() and playtest.session.started_as == "continue", "a loaded game logs as a continue")
	playtest.end_session("test")
	playtest.enabled = false
	playtest.log_dir = GameConfig.PLAYTEST_DIR
	_clear_dir(TEST_DIR)
	await t.new_game()


## Advances the clock to the morning of `day` (day/night phases, real dawn events).
func _play_to_dawn(t, day: int) -> void:
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var player = t.get_first_node_in_group("player")
	while gs.day_number < day:
		if player:
			player.global_position = Vector2(-600, 760)  # out of the neighbor's way
			player.health.setup(9999)
		tm.advance_phase()
		await t.wait_frames(2)


func _press(t, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	t.root.push_input(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	t.root.push_input(up)


func _read_json(path: String) -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _clear_dir(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for f in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(f))
	DirAccess.remove_absolute(dir_path)
