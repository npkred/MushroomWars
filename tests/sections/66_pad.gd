extends RefCounted
## v0.9 PAD: gamepad play for player 1 (simulated pad events through Input: stick move,
## right-stick aim + aim assist, trigger edges, LB / RB weapons), the pad reticle, menus
## driven by ui_* actions (shop focus + repeat + tabs + Y sell + B close, pause menu with
## focus rescue and B = back, settings tabs + key capture, perk cards), button prompts
## that follow the device, keyboard rebinding saved / loaded in the test's own folder,
## rumble, and Platform (no Steam here: no-ops; medals -> achievement ids; a fake backend).
## (No class names that use autoloads: -s scripts compile before the autoloads exist.)

## An open spot east of the blue farm (same as 12_guns): nothing solid around.
const SPOT := Vector2(1400, 760)
const PAD := 0
const TEST_DIR := "user://test_pad"
const TEST_SETTINGS := "user://test_pad/settings.cfg"

var t


## Counts InputEventAction presses (the D-pad repeat) even while the game is paused.
class _Spy extends Node:
	var presses := {}

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(e: InputEvent) -> void:
		if e is InputEventAction and e.pressed:
			presses[e.action] = int(presses.get(e.action, 0)) + 1


class _Target extends CharacterBody2D:
	func _init() -> void:
		collision_layer = 4
		collision_mask = 0
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 14.0
		shape.shape = circle
		add_child(shape)
		add_to_group(Combat.ANY_TIME_GROUP)

	func take_damage(_amount: int, _attacker: Node = null) -> void:
		pass


func run(runner) -> void:
	t = runner
	await t.new_game()
	var controls: Node = t.root.get_node("Controls")
	var gs: Node = t.root.get_node("GameState")
	var events: Node = t.root.get_node("Events")
	var player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	neighbor.set_physics_process(false)
	neighbor.global_position = SPOT + Vector2(0, 400)
	controls.set_pad_used(1, false)

	# --- Actions ----------------------------------------------------------------------------
	t.check(_has_button(&"ui_accept", JOY_BUTTON_A) and _has_button(&"ui_cancel", JOY_BUTTON_B),
		"A = ui_accept, B = ui_cancel")
	t.check(_has_button(&"ui_tab_prev", JOY_BUTTON_LEFT_SHOULDER) and _has_button(&"ui_tab_next", JOY_BUTTON_RIGHT_SHOULDER)
		and _has_key(&"ui_tab_prev", KEY_Q) and _has_key(&"ui_tab_next", KEY_E), "LB / RB and Q / E = menu tabs")
	t.check(not _has_pad(&"ui_down") and not _has_pad(&"ui_left"),
		"the D-pad / stick reach ui_* only through Controls (with repeat)")
	t.check(_has_button(&"weapon_prev", JOY_BUTTON_LEFT_SHOULDER), "LB = previous weapon")

	# --- Device + prompts -------------------------------------------------------------------
	var device_events: Array = []
	var on_device := func(p: int, is_pad: bool) -> void: device_events.append([p, is_pad])
	events.input_device_changed.connect(on_device)
	t.check(controls.prompt(&"interact") == "E" and controls.fill_prompt("[E] Plant") == "[E] Plant",
		"keyboard: prompts name the keys")
	await _button(JOY_BUTTON_LEFT_STICK, true)
	await _button(JOY_BUTTON_LEFT_STICK, false)
	t.check(controls.using_pad(1) and device_events.has([1, true]), "a pad button switches player 1 to the pad")
	t.check(controls.prompt(&"interact") == "A" and controls.glyph(&"interact") != null, "pad: interact = A (glyph)")
	t.check(controls.fill_prompt("[E] Plant") == "[A] Plant" and controls.fill_prompt("Hold E to water") == "Hold A to water"
		and controls.fill_prompt("Press T to grow") == "Press BACK to grow", "pad: hint texts name the pad buttons")
	t.check(controls.prompt(&"attack") == "RT" and controls.prompt(&"dodge") == "B" and controls.prompt(&"reload") == "Y",
		"pad: RT fire, B dodge, Y reload")
	t.check(controls.prompt(&"interact", 1, -1) == "E" and controls.glyph(&"interact", 1, -1) == null,
		"device -1 still names the key (keycap)")
	await _key(KEY_SCROLLLOCK)
	t.check(not controls.using_pad(1) and device_events.back() == [1, false], "a key switches back to keyboard prompts")
	events.input_device_changed.disconnect(on_device)

	# --- Player 1 on the pad: move, aim, assist, reticle, triggers, weapons -------------------
	gs.coins = 1000000
	gs.wood = 1000000
	while gs.upgrade_village():
		pass
	gs.buy_weapon(&"pistol")
	gs.buy_weapon(&"shotgun")
	player.select_slot(1)
	player.aim_assist = true
	_place(player, SPOT)
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	await _physics(12)
	t.check(controls.using_pad(1) and controls.get_move(1).x > 0.9, "left stick = move right")
	t.check(player.global_position.x > SPOT.x + 20.0, "the stick walks the player")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	_place(player, SPOT)
	await _axis(JOY_AXIS_RIGHT_X, -1.0)
	await _physics(3)
	t.check(controls.get_aim(1).x < -0.9 and player.is_stick_aiming(), "right stick aims")
	t.check(player.aim.x < -0.95 and player.sprite.flip_h, "aim + facing follow the right stick")
	var cursor: Node = player.get_node("GunCursor")
	await t.wait_frames(2)
	t.check(player.has_gun_out() and cursor.is_reticle_shown(), "pad + gun: the in-world reticle shows")
	var target := _Target.new()
	player.get_parent().add_child(target)
	target.global_position = player.global_position + Vector2(-220, 12)
	await _physics(3)
	t.check(player.get_assist_target() == target, "pad aim assist locks on inside its cone")
	await t.wait_frames(2)
	t.check(not cursor.is_reticle_shown(), "the reticle hides while locked on (the lock marker shows)")
	controls.set_aim_assist(false)
	await _physics(2)
	t.check(player.get_assist_target() == null, "aim assist off in settings: no lock")
	controls.set_aim_assist(true)
	target.global_position = player.global_position + Vector2(-220, 140)  # ~32 deg off: only the keyboard cone
	await _physics(2)
	t.check(player.get_assist_target() == null, "the stick's cone is narrower than the keyboard one")
	target.queue_free()
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	await _physics(2)
	t.check(player.is_stick_aiming() and player.aim.x < -0.95, "the aim stays a moment after letting go")
	await t.wait_sec(GameConfig.PAD_AIM_HOLD_SEC + 0.15)
	t.check(not player.is_stick_aiming(), "then the walk direction aims again")

	# Analog triggers: one press per squeeze (no stream of presses while held).
	var e1 := _motion(JOY_AXIS_TRIGGER_RIGHT, 0.7)
	var e2 := _motion(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	controls._input(e1)
	var first_fresh: bool = controls.is_fresh_press(e1) and controls.event_pressed(1, e1, &"attack")
	controls._input(e2)
	t.check(first_fresh and not controls.is_fresh_press(e2), "the trigger crossing is a press, holding it is not")
	controls._input(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	var e3 := _motion(JOY_AXIS_TRIGGER_RIGHT, 0.8)
	controls._input(e3)
	t.check(controls.is_fresh_press(e3), "release + squeeze again = a new press")
	controls._input(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	var shots := [0]
	var on_shot := func(_id: StringName, pos: Vector2, _team: int) -> void:
		if Combat.is_player_shot(t.root.get_tree(), pos):
			shots[0] += 1
	events.gun_fired.connect(on_shot)
	_place(player, SPOT)
	for v in [0.7, 0.8, 0.9, 1.0]:
		await _axis(JOY_AXIS_TRIGGER_RIGHT, v)
		await t.wait_sec(0.3)
	t.check(shots[0] == 1, "holding RT fires the pistol once")
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	await t.wait_sec(0.3)
	t.check(shots[0] == 2, "squeezing RT again fires again")
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	events.gun_fired.disconnect(on_shot)

	# LB / RB: previous / next weapon (same order as Q).
	var owned: Array = []
	for data in WeaponCatalog.all():
		if gs.owns_weapon(data.id):
			owned.append(data.id)
	gs.equip_weapon(&"pistol")
	var prev: StringName = owned[(owned.find(&"pistol") - 1 + owned.size()) % owned.size()]
	await _button(JOY_BUTTON_LEFT_SHOULDER, true)
	await _button(JOY_BUTTON_LEFT_SHOULDER, false)
	t.check(gs.equipped_weapon == prev, "LB = previous weapon")
	await _button(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _button(JOY_BUTTON_RIGHT_SHOULDER, false)
	t.check(gs.equipped_weapon == &"pistol", "RB = next weapon")
	player.aim_assist = false

	# --- Shop: focus, D-pad repeat, tabs, Y sell, B close, prompts ------------------------------
	var spy := _Spy.new()
	t.root.add_child(spy)
	var shop: Node = t.current_scene.get_node("ShopMenu")
	shop.open_menu()
	await t.wait_frames(3)
	var focus: Control = t.root.gui_get_focus_owner()
	t.check(focus != null and shop.root.is_ancestor_of(focus), "the shop focuses a card when it opens")
	var bar: Node = shop.find_child("Prompts", true, false)
	var pad_prompts: PackedStringArray = bar.get_prompts() if bar else PackedStringArray()
	t.check(bar != null and "A" in pad_prompts and "B" in pad_prompts and "LB" in pad_prompts and "Y" in pad_prompts,
		"pad: the shop footer shows A / B / LB / RB / Y glyphs")
	await _dpad(JOY_BUTTON_DPAD_RIGHT, true)
	await t.wait_frames(2)
	var moved: Control = t.root.gui_get_focus_owner()
	t.check(moved != null and moved != focus, "D-pad right moves the focus to the next card")
	await t.wait_sec(0.75)
	var repeats: int = spy.presses.get(&"ui_right", 0)
	await _dpad(JOY_BUTTON_DPAD_RIGHT, false)
	t.check(repeats >= 3 and repeats <= 9, "holding the D-pad repeats like a key (%d presses in ~0.8 s)" % repeats)
	var tab_before: StringName = shop.tab
	await _button(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _button(JOY_BUTTON_RIGHT_SHOULDER, false)
	t.check(shop.tab != tab_before, "RB = next shop tab")
	await _button(JOY_BUTTON_LEFT_SHOULDER, true)
	await _button(JOY_BUTTON_LEFT_SHOULDER, false)
	t.check(shop.tab == tab_before, "LB = previous shop tab")
	gs.flowers = 3
	var coins_before: int = gs.coins
	await _button(JOY_BUTTON_Y, true)
	await _button(JOY_BUTTON_Y, false)
	t.check(gs.flowers == 0 and gs.coins > coins_before, "Y sells all flowers in the shop")
	await _button(JOY_BUTTON_B, true)
	await _button(JOY_BUTTON_B, false)
	t.check(not shop.is_open() and not t.paused, "B closes the shop")
	t.check(t.root.gui_get_focus_owner() == null, "closing a menu drops its focus (A won't press hidden buttons)")
	await _key(KEY_SCROLLLOCK)
	var key_prompts: PackedStringArray = bar.get_prompts() if bar else PackedStringArray()
	t.check(bar != null and "Enter" in key_prompts and "Esc" in key_prompts and not "Y" in key_prompts,
		"keyboard: the footer shows Enter / Esc (no pad-only items)")

	# --- Pause menu: START, focus, D-pad, focus rescue, B back -----------------------------------
	var hud: Node = t.current_scene.get_node("HUD")
	await _button(JOY_BUTTON_START, true)
	await _button(JOY_BUTTON_START, false)
	await t.wait_frames(2)
	t.check(t.paused and hud.pause_panel.visible, "START pauses")
	t.root.gui_release_focus()
	await _dpad(JOY_BUTTON_DPAD_DOWN, true)
	await t.wait_frames(2)
	await _dpad(JOY_BUTTON_DPAD_DOWN, false)
	var rescued: Control = t.root.gui_get_focus_owner()
	t.check(rescued != null and hud.pause_panel.is_ancestor_of(rescued), "a D-pad press focuses a pause menu button")
	await _button(JOY_BUTTON_B, true)
	await _button(JOY_BUTTON_B, false)
	await t.wait_frames(2)
	t.check(not t.paused and not hud.pause_panel.visible, "B in the pause menu = back to the game")

	# --- Settings: GAME / CONTROLS tabs, key capture, B back ---------------------------------------
	hud._toggle_pause()
	hud.get_node("%SettingsButton").pressed.emit()
	await t.wait_frames(2)
	var panel: Node = hud._popup_layer.get_child(0) if hud._popup_layer else null
	t.check(panel != null and panel.tab == panel.TAB_GAME, "settings open on the GAME tab")
	if panel:
		await _button(JOY_BUTTON_RIGHT_SHOULDER, true)
		await _button(JOY_BUTTON_RIGHT_SHOULDER, false)
		t.check(panel.tab == panel.TAB_CONTROLS and panel.controls_page.visible and not panel.game_page.visible,
			"RB = CONTROLS tab")
		t.check(panel.key_buttons.size() == controls.REBINDABLE.size(), "a key row per rebindable action")
		var was_assist: bool = controls.aim_assist
		panel.aim_assist_button.pressed.emit()
		t.check(controls.aim_assist != was_assist and panel.aim_assist_button.text.contains("OFF" if was_assist else "ON"),
			"the AIM ASSIST button toggles the option")
		panel.aim_assist_button.pressed.emit()
		panel.start_capture(&"interact", 0)
		await _key(KEY_F)
		t.check(controls.get_keys(&"interact")[0] == KEY_F and panel.key_buttons[&"interact"][0].text == "F",
			"a slot captures the next key")
		panel.start_capture(&"interact", 0)
		await _key(KEY_ESCAPE)
		t.check(panel.capturing.is_empty() and controls.get_keys(&"interact")[0] == KEY_F and hud._popup_layer != null,
			"Esc cancels a capture (and keeps the panel open)")
		controls.reset_keys()
		t.check(controls.get_keys(&"interact")[0] == KEY_E and panel.key_buttons[&"interact"][0].text == "E",
			"RESET KEYS restores the defaults")
		await _button(JOY_BUTTON_LEFT_SHOULDER, true)
		await _button(JOY_BUTTON_LEFT_SHOULDER, false)
		t.check(panel.tab == panel.TAB_GAME, "LB = back to the GAME tab")
		await _button(JOY_BUTTON_B, true)
		await _button(JOY_BUTTON_B, false)
		await t.wait_frames(2)
	t.check(hud._popup_layer == null and t.paused, "B closes the settings (back to the pause menu)")
	hud._toggle_pause()
	await t.wait_frames(1)

	# --- Perk cards with the pad --------------------------------------------------------------------
	var arcade: Node = t.root.get_node("Arcade")
	arcade.paused = false
	arcade.offer_perks = true
	arcade.add_xp(arcade.get_xp_to_next())
	await t.wait_sec(0.8)
	var cards_screen = t.current_scene.get_node("ArcadeOverlay").perk_cards
	var offer: Array = arcade.current_offer.duplicate()
	t.check(cards_screen.is_open() and offer.size() >= 2, "a level-up shows the perk cards")
	await t.wait_sec(0.6)
	await _dpad(JOY_BUTTON_DPAD_RIGHT, true)
	await _dpad(JOY_BUTTON_DPAD_RIGHT, false)
	await _dpad(JOY_BUTTON_DPAD_RIGHT, true)
	await _dpad(JOY_BUTTON_DPAD_RIGHT, false)
	await _button(JOY_BUTTON_A, true)
	await _button(JOY_BUTTON_A, false)
	var picked: StringName = offer[1] if offer.size() > 1 else &""
	t.check(arcade.perk_count(picked) == 1, "D-pad right twice + A picks the second card")
	await t.wait_sec(1.3)
	t.check(not cards_screen.is_open() and not t.paused, "the cards close")
	arcade.perks.clear()
	arcade.offer_perks = false
	arcade.paused = true
	spy.queue_free()

	# --- Rumble ----------------------------------------------------------------------------------
	t.check(events.player_hurt.is_connected(controls._on_player_hurt) and events.explosion.is_connected(controls._on_explosion)
		and events.enemy_knocked_out.is_connected(controls._on_enemy_knocked_out), "rumble listens to hits, booms and KOs")
	await _button(JOY_BUTTON_LEFT_STICK, true)
	await _button(JOY_BUTTON_LEFT_STICK, false)
	controls.last_rumble = []
	controls._on_player_hurt(10)
	t.check(controls.last_rumble.size() == 4 and controls.last_rumble[0] == 1 and controls.last_rumble[2] > 0.5,
		"getting hurt rumbles player 1's pad")
	controls.last_rumble = []
	controls._on_explosion(player.global_position + Vector2(5000, 0), 120.0, GameConfig.Team.BLUE)
	t.check(controls.last_rumble.is_empty(), "far explosions don't rumble")
	controls._on_explosion(player.global_position + Vector2(60, 0), 120.0, GameConfig.Team.BLUE)
	t.check(not controls.last_rumble.is_empty(), "close explosions do")
	controls.set_vibration(false)
	controls.last_rumble = []
	controls._on_player_hurt(10)
	t.check(controls.last_rumble.is_empty(), "vibration off: no rumble")
	controls.set_vibration(true)
	await _key(KEY_SCROLLLOCK)
	controls.last_rumble = []
	controls._on_player_hurt(10)
	t.check(controls.last_rumble.is_empty(), "keyboard players get no rumble")

	# --- Rebinding saved + loaded (own folder) ---------------------------------------------------
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	var seed := ConfigFile.new()
	seed.set_value("audio", "music", 0.3)
	seed.save(TEST_SETTINGS)
	controls.settings_path = TEST_SETTINGS
	var stolen: StringName = controls.set_key(&"interact", 0, KEY_F)
	t.check(stolen == &"" and controls.get_keys(&"interact")[0] == KEY_F, "interact rebound to F")
	t.check(controls.prompt(&"interact") == "F" and controls.fill_prompt("[E] Plant") == "[F] Plant",
		"prompts follow the new key")
	stolen = controls.set_key(&"reload", 1, KEY_F)
	t.check(stolen == &"interact" and not KEY_F in controls.get_keys(&"interact")
		and controls.get_keys(&"reload")[1] == KEY_F, "a key taken by another action moves (no double bindings)")
	controls.set_aim_assist(false)
	var cfg := ConfigFile.new()
	cfg.load(TEST_SETTINGS)
	t.check(cfg.get_value("controls", "aim_assist", true) == false and KEY_F in cfg.get_value("controls", "keys_reload", [])
		and cfg.get_value("audio", "music", 0.0) == 0.3, "settings.cfg [controls] saved, other sections kept")
	controls.settings_path = ""
	controls.reset_keys()
	controls.set_aim_assist(true)
	t.check(controls.load_settings(TEST_SETTINGS) and controls.get_keys(&"reload")[1] == KEY_F
		and not controls.aim_assist, "loading settings.cfg brings the bindings back")
	controls.reset_keys()
	controls.set_aim_assist(true)
	t.check(controls.get_keys(&"interact") == [KEY_E] and controls.get_keys(&"reload") == [KEY_R], "defaults restored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	t.check(not FileAccess.file_exists(GameConfig.SETTINGS_PATH) or not _file_has(GameConfig.SETTINGS_PATH, "keys_reload = [82, 70]"),
		"the real settings.cfg was never touched")

	# --- Platform (no Steam in tests) ---------------------------------------------------------
	var platform: Node = t.root.get_node("Platform")
	t.check(not platform.is_steam() and platform.status != "", "no Steam in scripted runs (%s)" % platform.status)
	platform.unlock_achievement(&"first_ko")
	platform.submit_score(&"high_score", 1234)
	platform.update_presence()
	t.check(platform.calls.is_empty(), "without Steam every Platform call is a no-op")
	t.check(platform.has_store_page() == (GameConfig.STORE_URL != ""), "store page = STORE_URL without Steam")
	var ids := {}
	var valid := true
	for medal in MedalCatalog.all():
		var id: String = platform.achievement_id(medal.id)
		valid = valid and id == String(medal.id) and id.is_valid_ascii_identifier() and not ids.has(id)
		ids[id] = true
	t.check(valid and ids.size() == MedalCatalog.all().size(), "every medal maps to a unique achievement API name (= medal id)")
	t.check(events.medal_unlocked.is_connected(platform._on_medal_unlocked)
		and events.game_results_ready.is_connected(platform._on_game_results), "Platform listens to medals and results")
	platform.use_backend(RefCounted.new())
	platform._on_medal_unlocked(&"first_ko")
	t.check(platform.calls.has([&"setAchievement", "first_ko"]) and platform.calls.has([&"storeStats"]),
		"a medal unlocks its Steam achievement")
	platform._on_game_results({"score": 4321})
	t.check(platform.calls.has([&"findOrCreateLeaderboard", GameConfig.STEAM_LEADERBOARD, 2, 1]), "the run score finds the leaderboard")
	platform._on_leaderboard_found(77, 1)
	t.check(platform.calls.has([&"uploadLeaderboardScore", 4321, true, PackedInt32Array(), 77]), "then uploads the score")
	platform.submit_score(StringName(GameConfig.STEAM_LEADERBOARD), 99)
	t.check(platform.calls.back() == [&"uploadLeaderboardScore", 99, true, PackedInt32Array(), 77], "a known board uploads at once")
	platform.update_presence()
	t.check(platform.calls.has([&"setRichPresence", "steam_display", "#Day"]), "rich presence: day")
	var n: int = platform.calls.size()
	platform.update_presence()
	t.check(platform.calls.size() == n, "rich presence only sends changes")
	t.root.get_node("TimeManager").advance_phase()
	gs.set_session_mode(&"coop")
	t.check(platform.presence_state().steam_display == "#CoopNight", "rich presence: co-op night")
	gs.set_session_mode(&"solo")
	platform.use_backend(null)
	t.check(not platform.is_steam(), "back to no Steam")


# --- helpers --------------------------------------------------------------------------------------

func _place(player, pos: Vector2) -> void:
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO


func _physics(n: int) -> void:
	for i in n:
		await t.physics_frame


## A pad button through Input (the real path: state + _input / GUI / _unhandled_input).
func _button(index: int, pressed: bool) -> void:
	var b := InputEventJoypadButton.new()
	b.button_index = index as JoyButton
	b.device = PAD
	b.pressed = pressed
	b.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(b)
	await t.wait_frames(2)


## The D-pad: held until released (Controls repeats it in menus).
func _dpad(index: int, pressed: bool) -> void:
	await _button(index, pressed)


func _motion(axis: int, value: float) -> InputEventJoypadMotion:
	var m := InputEventJoypadMotion.new()
	m.axis = axis as JoyAxis
	m.axis_value = value
	m.device = PAD
	return m


func _axis(axis: int, value: float) -> void:
	Input.parse_input_event(_motion(axis, value))
	await t.wait_frames(2)


func _key(code: int) -> void:
	for pressed in [true, false]:
		var k := InputEventKey.new()
		k.physical_keycode = code as Key
		k.keycode = code as Key
		k.pressed = pressed
		Input.parse_input_event(k)
		await t.wait_frames(1)
	await t.wait_frames(1)


func _has_pad(action: StringName) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			return true
	return false


func _has_button(action: StringName, index: int) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == index:
			return true
	return false


func _has_key(action: StringName, code: int) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and ((ev as InputEventKey).physical_keycode == code or (ev as InputEventKey).keycode == code):
			return true
	return false


func _file_has(path: String, text: String) -> bool:
	return FileAccess.get_file_as_string(path).contains(text)
