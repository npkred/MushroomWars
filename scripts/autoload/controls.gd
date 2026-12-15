extends Node
## Who plays with which device (autoload name: Controls). v0.9 groundwork by the lead;
## the PAD stream owns everything above the `[VS]` marker at the end.
##
## Player 1 = keyboard + mouse, plus gamepads: every pad while nobody else plays, only
## `p1_pad` once player 2 has joined. Player 2 = the pad `p2_pad` (joined with
## join_player2()). Player 1 keeps the project.godot actions (move_left, attack...);
## gamepad events are added to them HERE at runtime (PAD_LAYOUT). Player 2 gets the same
## actions prefixed "p2_" (p2_move_left, p2_attack, ..., p2_special), created at startup
## with no events until a pad joins, so asking about them is always safe.
##
## Gameplay that may be player 2 asks here instead of Input:
##   get_move(player) -> Vector2           (left stick / dpad / WASD)
##   get_aim(player) -> Vector2            (right stick, ZERO when centred or no pad)
##   is_pressed(player, action), just_pressed(player, action)
##   event_pressed(player, event, action)  (for _unhandled_input)
##   is_fresh_press(event)                 (analog triggers: only the crossing counts)
##   action_name(player, action) -> StringName
##   using_pad(player) -> bool             (the player's last input came from a pad)
##   prompt(action, player = 1) -> String  ("E", "Click", "A", "RT"...: button hints)
##   glyph(action, player = 1) -> Texture2D (pad / mouse picture; null = a key: draw a keycap)
##   fill_prompt(text, player = 1)         ("[E] Plant" -> "[A] Plant" with a pad)
##   rumble(player, weak, strong, sec)     (vibration; off in settings)
##
## v0.9 PAD:
## - Menus with a pad: A = ui_accept, B = ui_cancel, LB / RB (and Q / E) = ui_tab_prev /
##   ui_tab_next. The D-pad and the left stick move the focus with key-like repeat (sent
##   as ui_left/right/up/down InputEventActions while a menu is up: menus_active()), so a
##   held stick doesn't race through a menu. A menu that forgot to focus something gets
##   its first button focused on the first pad/arrow press (focus rescue), and an unused
##   B in a paused game works like START (back to the game).
## - Keyboard rebinding of REBINDABLE actions (2 keys each), aim assist + vibration
##   options; saved in settings.cfg [controls] (never by scripted runs unless a test
##   points `settings_path` at its own file).
## - Rumble on hits, KOs, explosions and heavy gun shots (Events listeners below).
## - The mouse pointer hides while you play with a pad and comes back when it moves.
## - On a Steam Deck (env SteamDeck=1) prompts start as pad glyphs.

## Gamepad layout (Xbox names; Godot maps PlayStation/Switch pads to the same indices).
## Entries: [&"button", JOY_BUTTON_*] or [&"axis", JOY_AXIS_*, direction].
const PAD_LAYOUT := {
	&"move_left": [[&"axis", JOY_AXIS_LEFT_X, -1.0], [&"button", JOY_BUTTON_DPAD_LEFT]],
	&"move_right": [[&"axis", JOY_AXIS_LEFT_X, 1.0], [&"button", JOY_BUTTON_DPAD_RIGHT]],
	&"move_up": [[&"axis", JOY_AXIS_LEFT_Y, -1.0], [&"button", JOY_BUTTON_DPAD_UP]],
	&"move_down": [[&"axis", JOY_AXIS_LEFT_Y, 1.0], [&"button", JOY_BUTTON_DPAD_DOWN]],
	&"attack": [[&"axis", JOY_AXIS_TRIGGER_RIGHT, 1.0], [&"button", JOY_BUTTON_X]],
	&"interact": [[&"button", JOY_BUTTON_A]],
	&"dodge": [[&"button", JOY_BUTTON_B], [&"axis", JOY_AXIS_TRIGGER_LEFT, 1.0]],
	&"reload": [[&"button", JOY_BUTTON_Y]],
	&"switch_weapon": [[&"button", JOY_BUTTON_RIGHT_SHOULDER]],
	## v0.9 PAD: LB = previous weapon for player 1 (player 2's LB is `special`).
	&"weapon_prev": [[&"button", JOY_BUTTON_LEFT_SHOULDER]],
	&"special": [[&"button", JOY_BUTTON_LEFT_SHOULDER]],
	&"open_town": [[&"button", JOY_BUTTON_BACK]],
	## v0.10: click the sticks. Left = build mode (ARMS), right = next seed (FARM).
	&"build_mode": [[&"button", JOY_BUTTON_LEFT_STICK]],
	&"cycle_seed": [[&"button", JOY_BUTTON_RIGHT_STICK]],
	&"pause": [[&"button", JOY_BUTTON_START]],
}
## PAD_LAYOUT actions player 1 doesn't have (only player 2 = the neighbor uses them).
const P2_ONLY: Array[StringName] = [&"special"]
## Actions this script creates for player 1 when project.godot has none (pad only).
const RUNTIME_ACTIONS: Array[StringName] = [&"weapon_prev"]
const P2_PREFIX := "p2_"
const BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_BACK: "BACK", JOY_BUTTON_START: "START",
	JOY_BUTTON_DPAD_LEFT: "D-pad", JOY_BUTTON_DPAD_RIGHT: "D-pad",
	JOY_BUTTON_DPAD_UP: "D-pad", JOY_BUTTON_DPAD_DOWN: "D-pad",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
}
const AXIS_NAMES := {
	JOY_AXIS_LEFT_X: "L-stick", JOY_AXIS_LEFT_Y: "L-stick",
	JOY_AXIS_RIGHT_X: "R-stick", JOY_AXIS_RIGHT_Y: "R-stick",
	JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT",
}
## Button pictures (tools/make_ui_art.py, GLYPHS).
const GLYPH_DIR := "res://assets/sprites/ui/hd/"
const BUTTON_GLYPHS := {
	JOY_BUTTON_A: "pad_a", JOY_BUTTON_B: "pad_b", JOY_BUTTON_X: "pad_x", JOY_BUTTON_Y: "pad_y",
	JOY_BUTTON_LEFT_SHOULDER: "pad_lb", JOY_BUTTON_RIGHT_SHOULDER: "pad_rb",
	JOY_BUTTON_BACK: "pad_back", JOY_BUTTON_START: "pad_start",
	JOY_BUTTON_DPAD_LEFT: "pad_dpad", JOY_BUTTON_DPAD_RIGHT: "pad_dpad",
	JOY_BUTTON_DPAD_UP: "pad_dpad", JOY_BUTTON_DPAD_DOWN: "pad_dpad",
	JOY_BUTTON_LEFT_STICK: "pad_lstick", JOY_BUTTON_RIGHT_STICK: "pad_rstick",
}
const AXIS_GLYPHS := {
	JOY_AXIS_LEFT_X: "pad_lstick", JOY_AXIS_LEFT_Y: "pad_lstick",
	JOY_AXIS_RIGHT_X: "pad_rstick", JOY_AXIS_RIGHT_Y: "pad_rstick",
	JOY_AXIS_TRIGGER_LEFT: "pad_lt", JOY_AXIS_TRIGGER_RIGHT: "pad_rt",
}
const MOUSE_GLYPHS := {MOUSE_BUTTON_LEFT: "mouse_left", MOUSE_BUTTON_RIGHT: "mouse_right"}
## The blank keycap drawn behind key names (ButtonGlyph uses it as a nine-patch).
const KEY_CAP := preload("res://assets/sprites/ui/hd/key_cap.png")
## Pseudo actions for prompts that aren't one action: [pad name, pad glyph, key name].
## ui_nav = "pick" in menus (D-pad / Arrows), pad_move / pad_aim = the sticks.
const PSEUDO := {
	&"ui_nav": ["D-pad", "pad_dpad", "Arrows"],
	&"pad_move": ["L-stick", "pad_lstick", "WASD"],
	&"pad_aim": ["R-stick", "pad_rstick", "Mouse"],
}
## Shorter key names for prompts.
const KEY_SHORT := {"Escape": "Esc", "Enter": "Enter", "Kp Enter": "Enter", "BackSpace": "Bksp"}

## Menu actions the pads drive (device -1 = every pad). ui_left/right/up/down are NOT
## here: the D-pad and the left stick send them with repeat (_tick_nav).
const UI_PAD_BUTTONS := {
	&"ui_accept": [JOY_BUTTON_A],
	&"ui_cancel": [JOY_BUTTON_B],
	&"ui_tab_prev": [JOY_BUTTON_LEFT_SHOULDER],
	&"ui_tab_next": [JOY_BUTTON_RIGHT_SHOULDER],
}
## Keys of the tab actions (created here; menus with tabs listen to ui_tab_prev/next).
const UI_TAB_KEYS := {&"ui_tab_prev": KEY_Q, &"ui_tab_next": KEY_E}
const NAV_ACTIONS: Array[StringName] = [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]

## Keyboard actions players can rebind (settings, CONTROLS tab), in display order.
const REBINDABLE: Array[StringName] = [
	&"move_up", &"move_down", &"move_left", &"move_right", &"attack",
	&"interact", &"dodge", &"reload", &"switch_weapon", &"open_town",
	&"build_mode", &"cycle_seed",
	&"open_bag", &"open_skills", &"open_journal",
]
const ACTION_LABELS := {
	&"move_up": "MOVE UP", &"move_down": "MOVE DOWN", &"move_left": "MOVE LEFT",
	&"move_right": "MOVE RIGHT", &"attack": "ATTACK / FIRE", &"interact": "USE / FARM",
	&"dodge": "DODGE ROLL", &"reload": "RELOAD", &"switch_weapon": "NEXT WEAPON",
	&"open_town": "TOWN HALL",
	&"build_mode": "BUILD MODE", &"cycle_seed": "NEXT SEED",
	&"open_bag": "BAG", &"open_skills": "SKILLS", &"open_journal": "JOURNAL",
}
## Keys per rebindable action (primary + secondary).
const KEY_SLOTS := 2
## "[E]" style tokens in prompt texts (written with the DEFAULT keys) -> their action.
const PROMPT_TOKENS := {
	"E": &"interact", "R": &"reload", "T": &"open_town", "Q": &"switch_weapon",
	"B": &"build_mode", "G": &"cycle_seed",
	"I": &"open_bag", "L": &"open_skills", "N": &"open_journal",
	"Space": &"attack", "Shift": &"dodge", "Esc": &"pause", "Enter": &"ui_accept",
}
const SETTINGS_SECTION := "controls"

## Player 1's own pad once player 2 has joined (-1 = keyboard only then).
var p1_pad: int = -1
## Player 2's pad (-1 = no player 2).
var p2_pad: int = -1

## Options (settings.cfg [controls]). Aim assist covers the right stick and the
## walk-direction aim (keyboard without a mouse); the mouse never gets assist.
var aim_assist: bool = true
var vibration: bool = true
## Where [controls] is read and written. "" = never (scripted runs: tests and shots set
## their own file).
var settings_path: String = ""
## Tests: the last rumble asked for [player, weak, strong, seconds] (even with no real pad).
var last_rumble: Array = []

## Index = player (0 unused): did their last input come from a pad?
var _pad_used: Array[bool] = [false, false, false]
## The pad player 1 touched last (right-stick aim while every pad is player 1's).
var _p1_last_pad: int = -1
## Pads seen so far (menu navigation polls them; tests' simulated pads count too).
var _known_pads: Dictionary = {}
## Analog triggers: device * 16 + axis -> held past PAD_TRIGGER_PRESS.
var _trigger_down: Dictionary = {}
## The last trigger event that crossed PAD_TRIGGER_PRESS (is_fresh_press()).
var _edge_event: InputEvent = null
## Menu navigation from the D-pad / left stick: the ui_* direction held and its repeat timer.
var _nav_dir: StringName = &""
var _nav_wait: float = 0.0
var _menu_open: bool = false
## Keyboard keys from project.godot (reset_keys()): action -> [physical keycodes].
var _default_keys: Dictionary = {}
var _token_regex: RegEx


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action in RUNTIME_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, GameConfig.PAD_MOVE_DEADZONE)
	_apply_bindings()
	_setup_ui_actions()
	for action in REBINDABLE:
		_default_keys[action] = get_keys(action)
	if not _is_scripted_run():
		settings_path = GameConfig.SETTINGS_PATH
		load_settings()
		if OS.get_environment("SteamDeck") == "1":
			_pad_used[1] = true
	Events.menu_visibility_changed.connect(func(open: bool) -> void: _menu_open = open)
	Events.player_hurt.connect(_on_player_hurt)
	Events.player_hit_landed.connect(_on_player_hit_landed)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.player_knocked_out.connect(func() -> void: _rumble_preset(1, GameConfig.RUMBLE_KNOCKED_OUT))
	Events.explosion.connect(_on_explosion)
	Events.gun_fired.connect(_on_gun_fired)
	Events.mayhem_cue.connect(_on_mayhem_cue)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_known_pads[event.device] = true
		_track_trigger(event)
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion
			and absf((event as InputEventJoypadMotion).axis_value) > GameConfig.PAD_AIM_DEADZONE):
		var player := player_of_device(event.device)
		if player == 1:
			_p1_last_pad = event.device
		if player > 0:
			_set_pad_used(player, true)
	elif event is InputEventKey or event is InputEventMouseButton \
			or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0):
		_set_pad_used(1, false)
	# A menu with nothing focused: the first arrow / pad press focuses its first button.
	if _is_focus_press(event) and menus_active() and get_viewport().gui_get_focus_owner() == null:
		if rescue_focus():
			get_viewport().set_input_as_handled()


## B nobody used while the game is paused: same as START (pause menu -> back to the game).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_action_pressed(&"ui_cancel") and get_tree().paused \
			and get_tree().get_first_node_in_group("player") != null:
		get_viewport().set_input_as_handled()
		send_action(&"pause")


func _process(delta: float) -> void:
	_tick_nav(delta / maxf(Engine.time_scale, 0.001))


# --- Players and devices -------------------------------------------------------------------

func has_player2() -> bool:
	return p2_pad >= 0


## Which player a pad belongs to: 1, 2, or 0 = nobody (a spare pad once 2 play).
func player_of_device(device: int) -> int:
	if p2_pad >= 0 and device == p2_pad:
		return 2
	if p2_pad < 0 or device == p1_pad:
		return 1
	return 0


## Player 2 takes `device`. Player 1 keeps another connected pad, or the keyboard.
func join_player2(device: int) -> void:
	p2_pad = device
	p1_pad = -1
	if _p1_last_pad >= 0 and _p1_last_pad != device:
		p1_pad = _p1_last_pad
	else:
		for pad in Input.get_connected_joypads():
			if pad != device:
				p1_pad = pad
				break
	_apply_bindings()
	_set_pad_used(2, true)
	Events.local_player_joined.emit(2, device)


func leave_player2() -> void:
	if p2_pad < 0:
		return
	p2_pad = -1
	p1_pad = -1
	_apply_bindings()
	Events.local_player_left.emit(2)


func using_pad(player: int = 1) -> bool:
	return _pad_used[clampi(player, 0, 2)]


## The pad a player uses now (-1 = none / keyboard).
func pad_of(player: int = 1) -> int:
	if player == 2:
		return p2_pad
	return p1_pad if p2_pad >= 0 else _p1_last_pad


## Tests / a Steam Deck: say which device player 1 uses now (prompts follow).
func set_pad_used(player: int, value: bool) -> void:
	_set_pad_used(clampi(player, 1, 2), value)


# --- Asking about input --------------------------------------------------------------------

func action_name(player: int, action: StringName) -> StringName:
	return StringName(P2_PREFIX + action) if player == 2 else action


func get_move(player: int = 1) -> Vector2:
	return Input.get_vector(action_name(player, &"move_left"), action_name(player, &"move_right"),
		action_name(player, &"move_up"), action_name(player, &"move_down"))


## The right stick of the player's pad (length 0..1), ZERO when centred or no pad.
func get_aim(player: int = 1) -> Vector2:
	var device := pad_of(player)
	if device < 0:
		return Vector2.ZERO
	var v := Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y))
	if v.length() < GameConfig.PAD_AIM_DEADZONE:
		return Vector2.ZERO
	return v.limit_length(1.0)


func is_pressed(player: int, action: StringName) -> bool:
	var a := action_name(player, action)
	return InputMap.has_action(a) and Input.is_action_pressed(a)


func just_pressed(player: int, action: StringName) -> bool:
	var a := action_name(player, action)
	return InputMap.has_action(a) and Input.is_action_just_pressed(a)


func event_pressed(player: int, event: InputEvent, action: StringName) -> bool:
	var a := action_name(player, action)
	return InputMap.has_action(a) and event.is_action_pressed(a) and is_fresh_press(event)


## False for the stream of events an analog trigger sends while it is held: only the
## one that crosses GameConfig.PAD_TRIGGER_PRESS counts as a press. Everything else: a
## press that isn't a key echo.
func is_fresh_press(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		if m.axis == JOY_AXIS_TRIGGER_LEFT or m.axis == JOY_AXIS_TRIGGER_RIGHT:
			return event == _edge_event
		return absf(m.axis_value) >= GameConfig.PAD_NAV_DEADZONE
	return event.is_pressed() and not event.is_echo()


## A short name of the button for `action` on the device the player uses now
## ("E", "Click", "Shift", "A", "RT"...). "" if it has no binding there.
## device: 0 = the one in use, 1 = always the pad, -1 = always keyboard / mouse.
func prompt(action: StringName, player: int = 1, device: int = 0) -> String:
	if PSEUDO.has(action):
		return PSEUDO[action][0 if _wants_pad(player, device) else 2]
	var ev := _prompt_event(action, player, device)
	if ev is InputEventJoypadButton:
		return BUTTON_NAMES.get((ev as InputEventJoypadButton).button_index, "Pad")
	if ev is InputEventJoypadMotion:
		return AXIS_NAMES.get((ev as InputEventJoypadMotion).axis, "Stick")
	if ev is InputEventKey:
		var key := ev as InputEventKey
		return key_name(key.physical_keycode if key.keycode == KEY_NONE else key.keycode, key.keycode == KEY_NONE)
	if ev is InputEventMouseButton:
		return "Click" if (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT else "Right-click"
	return ""


## The picture for `action` on the device the player uses now: a pad button / stick /
## trigger or a mouse button. null = a keyboard key (draw prompt() on KEY_CAP) or no binding.
func glyph(action: StringName, player: int = 1, device: int = 0) -> Texture2D:
	if PSEUDO.has(action):
		return _glyph_tex(PSEUDO[action][1]) if _wants_pad(player, device) else null
	var ev := _prompt_event(action, player, device)
	if ev is InputEventJoypadButton:
		return _glyph_tex(BUTTON_GLYPHS.get((ev as InputEventJoypadButton).button_index, ""))
	if ev is InputEventJoypadMotion:
		return _glyph_tex(AXIS_GLYPHS.get((ev as InputEventJoypadMotion).axis, ""))
	if ev is InputEventMouseButton:
		return _glyph_tex(MOUSE_GLYPHS.get((ev as InputEventMouseButton).button_index, ""))
	return null


## Swaps the default keys written in a hint ("[E] Plant", "hold E", "press T") for the
## button the player uses now: "[A] Plant" with a pad, "[F] Plant" after rebinding.
func fill_prompt(text: String, player: int = 1) -> String:
	# v0.9 LOC: translate first (the English text is the key; translations keep the "[E]" tokens).
	text = tr(text)
	if text.is_empty() or not (text.contains("[") or text.contains("old ") or text.contains("ress ")):
		return text
	if _token_regex == null:
		var names := "|".join(PROMPT_TOKENS.keys())
		_token_regex = RegEx.create_from_string("\\[(%s)\\]|(?<=[Hh]old |[Pp]ress )(%s)\\b" % [names, names])
	# One pass, so a rebound key never gets swapped twice ("[E]" -> "[R]" -> "[E]").
	var out := ""
	var at := 0
	for m in _token_regex.search_all(text):
		var bracket := m.get_string(1) != ""
		var token := m.get_string(1) if bracket else m.get_string(2)
		var now := prompt(PROMPT_TOKENS[token], player)
		if now == "":
			now = token
		out += text.substr(at, m.get_start() - at) + ("[%s]" % now if bracket else now)
		at = m.get_end()
	return out + text.substr(at)


## A key's name as prompts show it ("E", "Space", "Esc").
func key_name(code: int, physical: bool = true) -> String:
	if code == KEY_NONE:
		return ""
	var shown := code
	if physical and DisplayServer.get_name() != "headless":
		var mapped := DisplayServer.keyboard_get_keycode_from_physical(code)
		if mapped != KEY_NONE:
			shown = mapped
	var s := OS.get_keycode_string(shown)
	return KEY_SHORT.get(s, s)


# --- Menus ---------------------------------------------------------------------------------

## True while a menu screen wants the pad: the game is paused, a menu is open
## (menu_visibility_changed), or there is no player at all (title and other screens).
func menus_active() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	if tree.paused or _menu_open:
		return true
	return tree.get_first_node_in_group("player") == null


## Focuses the first usable control of the top-most visible layer (a menu that didn't
## grab focus itself). True if something got focus.
func rescue_focus() -> bool:
	var found := {"control": null, "layer": -1000000}
	_scan_focus(get_tree().root, 0, found)
	var control: Control = found.control
	if control == null:
		return false
	control.grab_focus()
	return true


## Sends an action press (and its release) through Input, as if a button did it.
func send_action(action: StringName, pressed: bool = true, release: bool = true) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)
	if pressed and release:
		var up := InputEventAction.new()
		up.action = action
		up.pressed = false
		Input.parse_input_event(up)


# --- Keyboard rebinding + options ----------------------------------------------------------

## Physical keycodes of an action's keyboard keys, in order (at most KEY_SLOTS).
func get_keys(action: StringName) -> Array[int]:
	var keys: Array[int] = []
	if not InputMap.has_action(action):
		return keys
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and keys.size() < KEY_SLOTS:
			var k := ev as InputEventKey
			keys.append(int(k.physical_keycode) if k.physical_keycode != KEY_NONE else int(k.keycode))
	return keys


## Puts `physical` on slot 0/1 of `action` (KEY_NONE clears the slot). Another
## rebindable action that had this key loses it. Returns that action (&"" = none).
func set_key(action: StringName, slot: int, physical: int) -> StringName:
	if not action in REBINDABLE or slot < 0 or slot >= KEY_SLOTS:
		return &""
	var taken_from: StringName = &""
	if physical != KEY_NONE:
		for other in REBINDABLE:
			var other_keys := get_keys(other)
			if other != action and physical in other_keys:
				other_keys.erase(physical)
				_set_keys(other, other_keys)
				taken_from = other
	var keys := get_keys(action)
	while keys.size() < KEY_SLOTS:
		keys.append(KEY_NONE)
	if physical != KEY_NONE and physical in keys:
		keys[keys.find(physical)] = KEY_NONE
	keys[slot] = physical
	_set_keys(action, keys)
	_changed()
	return taken_from


## Back to the project.godot keys.
func reset_keys() -> void:
	for action in REBINDABLE:
		_set_keys(action, _default_keys.get(action, []))
	_changed()


func set_aim_assist(on: bool) -> void:
	aim_assist = on
	_changed()


func set_vibration(on: bool) -> void:
	vibration = on
	_changed()
	if on:
		rumble(1, 0.4, 0.4, 0.15)


## [controls] keys_<action> = [physical keycodes], aim_assist, vibration. Keeps the
## file's other sections. False if there is no file to write to.
func save_settings(path: String = settings_path) -> bool:
	if path == "":
		return false
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SETTINGS_SECTION, "aim_assist", aim_assist)
	cfg.set_value(SETTINGS_SECTION, "vibration", vibration)
	for action in REBINDABLE:
		cfg.set_value(SETTINGS_SECTION, "keys_" + String(action), get_keys(action))
	return cfg.save(path) == OK


func load_settings(path: String = settings_path) -> bool:
	var cfg := ConfigFile.new()
	if path == "" or cfg.load(path) != OK:
		return false
	aim_assist = bool(cfg.get_value(SETTINGS_SECTION, "aim_assist", true))
	vibration = bool(cfg.get_value(SETTINGS_SECTION, "vibration", true))
	for action in REBINDABLE:
		var saved = cfg.get_value(SETTINGS_SECTION, "keys_" + String(action), null)
		if saved is Array:
			var keys: Array[int] = []
			for k in saved:
				if (k is int or k is float) and keys.size() < KEY_SLOTS:
					keys.append(int(k))
			_set_keys(action, keys)
	Events.controls_changed.emit()
	return true


# --- Rumble --------------------------------------------------------------------------------

## Vibrates the player's pad (only while they play with one and vibration is on).
## weak / strong = the two motors 0..1.
func rumble(player: int, weak: float, strong: float, sec: float) -> void:
	if not vibration or not using_pad(player) or sec <= 0.0:
		return
	var device := pad_of(player)
	if device < 0:
		return
	weak = clampf(weak, 0.0, 1.0)
	strong = clampf(strong, 0.0, 1.0)
	last_rumble = [player, weak, strong, sec]
	Input.start_joy_vibration(device, weak, strong, sec)


func _rumble_preset(player: int, preset: Array, scale: float = 1.0) -> void:
	rumble(player, float(preset[0]) * scale, float(preset[1]) * scale, float(preset[2]))


func _on_player_hurt(amount: int) -> void:
	var r: Array = GameConfig.RUMBLE_HURT
	rumble(1, r[0], float(r[1]) + amount * GameConfig.RUMBLE_HURT_PER_DAMAGE, r[2])


func _on_player_hit_landed(_target: Node, _damage: int, crit: bool) -> void:
	_rumble_preset(1, GameConfig.RUMBLE_CRIT if crit else GameConfig.RUMBLE_HIT)


func _on_enemy_knocked_out(_enemy: Node, world_position: Vector2, _kind: StringName) -> void:
	_rumble_preset(1, GameConfig.RUMBLE_KO, _closeness(world_position))


func _on_explosion(world_position: Vector2, radius: float, _team: int) -> void:
	var s := _closeness(world_position) * clampf(radius / 130.0, 0.4, 1.3)
	if s > 0.05:
		_rumble_preset(1, GameConfig.RUMBLE_BOOM, s)


func _on_gun_fired(weapon_id: StringName, world_position: Vector2, team: int) -> void:
	if team != GameConfig.Team.RED or not Combat.is_player_shot(get_tree(), world_position):
		return
	var data := WeaponCatalog.get_by_id(weapon_id)
	if data == null:
		return
	var w := clampf(data.recoil / GameConfig.RUMBLE_SHOT_RECOIL, 0.05, 0.6)
	rumble(1, w, w * 0.8 if data.recoil >= 300.0 else 0.0, GameConfig.RUMBLE_SHOT_SEC * (1.6 if data.recoil >= 300.0 else 1.0))


func _on_mayhem_cue(kind: StringName, world_position: Vector2) -> void:
	if kind == &"slam" or kind == &"boss_hulk":
		_rumble_preset(1, GameConfig.RUMBLE_SLAM, _closeness(world_position))


## 1 on top of player 1 .. 0 at RUMBLE_BOOM_RANGE (1 when there is no player).
func _closeness(world_position: Vector2) -> float:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return 1.0
	return clampf(1.0 - player.global_position.distance_to(world_position) / GameConfig.RUMBLE_BOOM_RANGE, 0.0, 1.0)


# --- Internals -----------------------------------------------------------------------------

static func _is_scripted_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


func _set_pad_used(player: int, value: bool) -> void:
	if _pad_used[player] == value:
		return
	_pad_used[player] = value
	if player == 1:
		# Play with a pad: hide the mouse pointer (it comes back when the mouse moves).
		if value and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		elif not value and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Events.input_device_changed.emit(player, value)


func _changed() -> void:
	save_settings()
	Events.controls_changed.emit()


func _glyph_tex(file: String) -> Texture2D:
	if file == "":
		return null
	var path := GLYPH_DIR + file + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## The binding a prompt shows: the first pad event (pad players) or the first key /
## mouse event (keyboard players) of the player's action.
func _prompt_event(action: StringName, player: int, device: int = 0) -> InputEvent:
	# Player 2's actions have no events before a pad joins: show player 1's layout then.
	var a := action_name(player, action)
	if player == 2 and InputMap.has_action(a) and InputMap.action_get_events(a).is_empty():
		a = action
	if not InputMap.has_action(a):
		return null
	var pad := _wants_pad(player, device)
	for ev in InputMap.action_get_events(a):
		var is_pad := ev is InputEventJoypadButton or ev is InputEventJoypadMotion
		var is_kbm := ev is InputEventKey or ev is InputEventMouseButton
		if (pad and is_pad) or (not pad and is_kbm):
			return ev
	return null


func _wants_pad(player: int, device: int) -> bool:
	if device != 0:
		return device > 0
	return using_pad(player) or player == 2


func _set_keys(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		return
	var others: Array[InputEvent] = []
	for ev in InputMap.action_get_events(action):
		if not ev is InputEventKey:
			others.append(ev)
	InputMap.action_erase_events(action)
	for code in keys:
		if int(code) != KEY_NONE:
			var k := InputEventKey.new()
			k.physical_keycode = int(code) as Key
			InputMap.action_add_event(action, k)
	# Keys first (prompts show the first one), then the mouse and pad events.
	for ev in others:
		InputMap.action_add_event(action, ev)


func _track_trigger(event: InputEvent) -> void:
	var m := event as InputEventJoypadMotion
	if m == null or not (m.axis == JOY_AXIS_TRIGGER_LEFT or m.axis == JOY_AXIS_TRIGGER_RIGHT):
		return
	var key := m.device * 16 + m.axis
	var down := m.axis_value >= GameConfig.PAD_TRIGGER_PRESS
	var was: bool = _trigger_down.get(key, false)
	_trigger_down[key] = down
	if down and not was:
		_edge_event = event


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		_known_pads[device] = true
		return
	# Player 1's pad went away mid-game: pause (VS shows its own banner for player 2).
	if device == pad_of(1) and using_pad(1) and not get_tree().paused \
			and get_tree().get_first_node_in_group("player") != null and not GameState.is_game_over:
		send_action(&"pause")


## Menu actions for pads + the tab actions; the pad's own ui_* direction events go
## (the D-pad and stick directions are sent with repeat by _tick_nav instead).
func _setup_ui_actions() -> void:
	for action: StringName in UI_TAB_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.5)
			var k := InputEventKey.new()
			k.physical_keycode = UI_TAB_KEYS[action]
			InputMap.action_add_event(action, k)
	for action: StringName in UI_PAD_BUTTONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.5)
		for button: int in UI_PAD_BUTTONS[action]:
			var b := InputEventJoypadButton.new()
			b.button_index = button as JoyButton
			b.device = -1
			if not InputMap.action_has_event(action, b):
				InputMap.action_add_event(action, b)
	for action in NAV_ACTIONS:
		_clear_pad_events(action)
	# Triggers count as pressed past PAD_TRIGGER_PRESS (also for Input.is_action_pressed).
	for action in [&"attack", &"dodge"]:
		if InputMap.has_action(action):
			InputMap.action_set_deadzone(action, GameConfig.PAD_TRIGGER_PRESS)
		if InputMap.has_action(action_name(2, action)):
			InputMap.action_set_deadzone(action_name(2, action), GameConfig.PAD_TRIGGER_PRESS)


## A press that should focus something in a menu that has no focus.
func _is_focus_press(event: InputEvent) -> bool:
	if event is InputEventAction:
		return event.is_pressed() and event.action in NAV_ACTIONS
	if not (event is InputEventKey or event is InputEventJoypadButton) or not event.is_pressed() or event.is_echo():
		return false
	if event is InputEventKey:
		var code := (event as InputEventKey).physical_keycode
		return code in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_TAB]
	return event.is_action_pressed(&"ui_accept")


func _scan_focus(node: Node, layer: int, found: Dictionary) -> void:
	if node is CanvasLayer:
		if not (node as CanvasLayer).visible:
			return
		layer = (node as CanvasLayer).layer
	elif node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is Control:
		var c := node as Control
		if c.focus_mode == Control.FOCUS_ALL and layer > int(found.layer) and c.is_visible_in_tree() \
				and not (c is BaseButton and (c as BaseButton).disabled) and c.size.x > 0.0 and c.size.y > 0.0:
			found.control = c
			found.layer = layer
	for child in node.get_children():
		_scan_focus(child, layer, found)


## D-pad / left stick of any pad -> ui_left/right/up/down with key-like repeat, while
## menus_active(). The first press goes out at once, then after PAD_NAV_REPEAT_DELAY
## every PAD_NAV_REPEAT_SEC.
func _tick_nav(delta: float) -> void:
	var dir := _pad_nav_direction() if menus_active() else &""
	if dir != _nav_dir:
		if _nav_dir != &"":
			send_action(_nav_dir, false, false)
		_nav_dir = dir
		_nav_wait = GameConfig.PAD_NAV_REPEAT_DELAY
		if dir != &"":
			send_action(dir, true, false)
		return
	if dir == &"":
		return
	_nav_wait -= delta
	if _nav_wait <= 0.0:
		_nav_wait = GameConfig.PAD_NAV_REPEAT_SEC
		send_action(dir, true, false)


func _pad_nav_direction() -> StringName:
	var v := Vector2.ZERO
	for device: int in _known_pads:
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT):
			v.x -= 1.0
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT):
			v.x += 1.0
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP):
			v.y -= 1.0
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN):
			v.y += 1.0
		var stick := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		if stick.length() >= GameConfig.PAD_NAV_DEADZONE:
			v += stick
	if v.length() < 0.5:
		return &""
	if absf(v.x) > absf(v.y):
		return &"ui_right" if v.x > 0.0 else &"ui_left"
	return &"ui_down" if v.y > 0.0 else &"ui_up"


## Rebuilds the gamepad events of player 1's actions and the p2_ actions.
func _apply_bindings() -> void:
	for action: StringName in PAD_LAYOUT:
		if not action in P2_ONLY and InputMap.has_action(action):
			_clear_pad_events(action)
			if p2_pad < 0:
				_add_pad_events(action, action, -1)
			elif p1_pad >= 0:
				_add_pad_events(action, action, p1_pad)
		var a2 := action_name(2, action)
		if not InputMap.has_action(a2):
			InputMap.add_action(a2, GameConfig.PAD_MOVE_DEADZONE)
		InputMap.action_erase_events(a2)
		if p2_pad >= 0:
			_add_pad_events(a2, action, p2_pad)


func _clear_pad_events(action: StringName) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			InputMap.action_erase_event(action, ev)


func _add_pad_events(target: StringName, layout_action: StringName, device: int) -> void:
	for entry: Array in PAD_LAYOUT[layout_action]:
		if entry[0] == &"button":
			var b := InputEventJoypadButton.new()
			b.button_index = entry[1]
			b.device = device
			InputMap.action_add_event(target, b)
		else:
			var m := InputEventJoypadMotion.new()
			m.axis = entry[1]
			m.axis_value = entry[2]
			m.device = device
			InputMap.action_add_event(target, m)


# --- v0.9 [VS] shared-keyboard player 2 (optional): add below ---

## The pad player 1 touched last (-1 = none yet). Main/Players won't let that pad join
## as player 2.
func get_p1_last_pad() -> int:
	return _p1_last_pad


## Player 2 joins with `device` while player 1 keeps `p1_device` (the pad player 1 used
## before the join press: the press itself may already have counted as player 1's).
func join_player2_keeping(device: int, p1_device: int) -> void:
	if p1_device >= 0 and p1_device != device:
		_p1_last_pad = p1_device
	join_player2(device)


## Player 2 on the shared keyboard stands in as this (fake) pad number.
const KEYBOARD_P2 := 99
## A keyboard player 2's keys (physical). Player 1 keeps WASD, J/K, E, Q, R..., the mouse;
## the arrow keys move player 2 instead of player 1 meanwhile.
const P2_KEYS := {
	&"move_left": [KEY_LEFT], &"move_right": [KEY_RIGHT], &"move_up": [KEY_UP], &"move_down": [KEY_DOWN],
	&"attack": [KEY_PERIOD, KEY_KP_0],
	&"dodge": [KEY_SLASH, KEY_KP_PERIOD],
	&"interact": [KEY_ENTER, KEY_KP_ENTER],
	&"reload": [KEY_SEMICOLON, KEY_KP_1],
	&"switch_weapon": [KEY_APOSTROPHE, KEY_KP_2],
	&"special": [KEY_COMMA, KEY_KP_3],
}
## Key events taken off player 1's actions while player 2 plays on the keyboard.
var _lent_keys: Dictionary = {}


func is_keyboard_player2() -> bool:
	return p2_pad == KEYBOARD_P2


## Player 2 joins on the right side of the keyboard (P2_KEYS).
func join_player2_keyboard() -> void:
	join_player2(KEYBOARD_P2)
	for action: StringName in P2_KEYS:
		var a2 := action_name(2, action)
		for code: int in P2_KEYS[action]:
			var key := InputEventKey.new()
			key.physical_keycode = code as Key
			InputMap.action_add_event(a2, key)
			_lend_key(code)
	_set_pad_used(2, false)
	if not Events.local_player_left.is_connected(_on_keyboard_p2_left):
		Events.local_player_left.connect(_on_keyboard_p2_left)
	if not Events.local_player_joined.is_connected(_on_keyboard_p2_replaced):
		Events.local_player_joined.connect(_on_keyboard_p2_replaced)


## A button name for player 2 (keys for a keyboard player 2, else prompt(action, 2)).
func p2_prompt(action: StringName) -> String:
	if not is_keyboard_player2():
		return prompt(action, 2)
	for ev in InputMap.action_get_events(action_name(2, action)):
		if ev is InputEventKey:
			return OS.get_keycode_string((ev as InputEventKey).physical_keycode)
	return ""


## Takes a key off player 1's own actions (the arrows) while player 2 has it.
func _lend_key(code: int) -> void:
	for action in InputMap.get_actions():
		if String(action).begins_with(P2_PREFIX) or String(action).begins_with("ui_"):
			continue
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey and (ev as InputEventKey).physical_keycode == code:
				InputMap.action_erase_event(action, ev)
				if not _lent_keys.has(action):
					_lent_keys[action] = []
				_lent_keys[action].append(ev)


func _on_keyboard_p2_left(_player: int) -> void:
	_return_keys()


func _on_keyboard_p2_replaced(_player: int, _device: int) -> void:
	if not is_keyboard_player2():
		_return_keys()


## Player 2 left the keyboard: player 1 gets the keys back.
func _return_keys() -> void:
	for action: StringName in _lent_keys:
		if InputMap.has_action(action):
			for ev: InputEvent in _lent_keys[action]:
				InputMap.action_add_event(action, ev)
	_lent_keys.clear()
	if Events.local_player_left.is_connected(_on_keyboard_p2_left):
		Events.local_player_left.disconnect(_on_keyboard_p2_left)
	if Events.local_player_joined.is_connected(_on_keyboard_p2_replaced):
		Events.local_player_joined.disconnect(_on_keyboard_p2_replaced)
