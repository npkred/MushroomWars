extends RefCounted
## v0.9 groundwork: the working title in one place, the user-data move (Boot), local
## players (Controls: player 2 actions, joining a pad, button prompts) and the session mode.


func run(t) -> void:
	var gs: Node = t.root.get_node("GameState")
	var controls: Node = t.root.get_node("Controls")
	var boot: Node = t.root.get_node("Boot")

	# --- Name -----------------------------------------------------------------------------
	t.check(ProjectSettings.get_setting("application/config/name") == GameConfig.GAME_TITLE,
		"project name = GameConfig.GAME_TITLE")
	t.check(GameConfig.GAME_TITLE.to_upper() == "%s %s" % [GameConfig.GAME_TITLE_TOP, GameConfig.GAME_TITLE_BOTTOM],
		"the logo halves spell the title")
	t.check(bool(ProjectSettings.get_setting("application/config/use_custom_user_dir"))
		and str(ProjectSettings.get_setting("application/config/custom_user_dir_name")) != "",
		"user data has a fixed folder (renames never move saves)")

	# --- Boot: copies old files once, never overwrites -------------------------------------
	var src := ProjectSettings.globalize_path("user://boot_test_src")
	var dst := ProjectSettings.globalize_path("user://boot_test_dst")
	DirAccess.make_dir_recursive_absolute(src)
	DirAccess.make_dir_recursive_absolute(dst)
	_write(src.path_join("savegame.json"), "{\"old\": true}")
	_write(src.path_join("medals.json"), "{}")
	_write(src.path_join("godot.log"), "log")
	_write(dst.path_join("medals.json"), "{\"new\": true}")
	var n: int = boot.copy_missing(src, dst)
	t.check(n == 1 and FileAccess.file_exists(dst.path_join("savegame.json")),
		"Boot copies a missing save from the old folder")
	t.check(FileAccess.get_file_as_string(dst.path_join("medals.json")).contains("new"),
		"Boot never overwrites a newer file")
	t.check(not FileAccess.file_exists(dst.path_join("godot.log")), "Boot skips logs")
	t.check(FileAccess.file_exists(boot.MARKER) and boot.migrate() == 0, "the move happens only once")
	for d in [src, dst]:
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))
		DirAccess.remove_absolute(d)

	# --- Controls -------------------------------------------------------------------------
	for action in ["move_left", "attack", "interact", "dodge", "special", "pause"]:
		t.check(InputMap.has_action("p2_" + action), "player 2 action p2_%s exists" % action)
	t.check(not controls.has_player2() and controls.get_move(2) == Vector2.ZERO
		and not controls.is_pressed(2, &"attack"), "no player 2 until a pad joins")
	t.check(_has_pad_event(&"attack", -1), "player 1's attack has gamepad events (any pad while solo)")
	t.check(controls.action_name(2, &"attack") == &"p2_attack" and controls.action_name(1, &"attack") == &"attack",
		"action names per player")
	t.check(controls.prompt(&"interact") == "E", "keyboard prompt for interact is E")
	var joined: Array = []
	var on_join := func(p: int, d: int) -> void: joined.append([p, d])
	t.root.get_node("Events").local_player_joined.connect(on_join)
	controls.join_player2(3)
	t.check(controls.has_player2() and joined == [[2, 3]], "player 2 joins with pad 3 (event)")
	t.check(_has_pad_event(&"p2_attack", 3) and not _has_pad_event(&"attack", 3),
		"pad 3 drives p2_ actions, not player 1's")
	t.check(controls.player_of_device(3) == 2, "pad 3 belongs to player 2")
	t.check(controls.prompt(&"interact", 2) == "A", "player 2's prompt names the pad button")
	controls.leave_player2()
	t.root.get_node("Events").local_player_joined.disconnect(on_join)
	t.check(not controls.has_player2() and _has_pad_event(&"attack", -1)
		and not _has_pad_event(&"p2_attack", 3), "player 2 leaves: back to solo bindings")

	# --- Session mode ---------------------------------------------------------------------
	t.check(gs.session_mode == &"solo" and not gs.is_two_player(), "solo by default")
	gs.set_session_mode(&"coop")
	t.check(gs.is_two_player(), "co-op = two players")
	gs.set_session_mode(&"solo")


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _has_pad_event(action: StringName, device: int) -> bool:
	for ev in InputMap.action_get_events(action):
		if (ev is InputEventJoypadButton or ev is InputEventJoypadMotion) and ev.device == device:
			return true
	return false
