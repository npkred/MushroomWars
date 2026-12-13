extends Node
## Who plays with which device (autoload name: Controls). v0.9 groundwork by the lead;
## the PAD stream owns it from here (rebinding, glyphs, menus with a pad...).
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
##   action_name(player, action) -> StringName
##   using_pad(player) -> bool             (the player's last input came from a pad)
##   prompt(action, player = 1) -> String  ("E", "Click", "A", "RT"...: button hints)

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
	&"special": [[&"button", JOY_BUTTON_LEFT_SHOULDER]],
	&"open_town": [[&"button", JOY_BUTTON_BACK]],
	&"pause": [[&"button", JOY_BUTTON_START]],
}
## PAD_LAYOUT actions player 1 doesn't have (only player 2 = the neighbor uses them).
const P2_ONLY: Array[StringName] = [&"special"]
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

## Player 1's own pad once player 2 has joined (-1 = keyboard only then).
var p1_pad: int = -1
## Player 2's pad (-1 = no player 2).
var p2_pad: int = -1

## Index = player (0 unused): did their last input come from a pad?
var _pad_used: Array[bool] = [false, false, false]
## The pad player 1 touched last (right-stick aim while every pad is player 1's).
var _p1_last_pad: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_bindings()


func _input(event: InputEvent) -> void:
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


# --- Asking about input --------------------------------------------------------------------

func action_name(player: int, action: StringName) -> StringName:
	return StringName(P2_PREFIX + action) if player == 2 else action


func get_move(player: int = 1) -> Vector2:
	return Input.get_vector(action_name(player, &"move_left"), action_name(player, &"move_right"),
		action_name(player, &"move_up"), action_name(player, &"move_down"))


## The right stick of the player's pad (length 0..1), ZERO when centred or no pad.
func get_aim(player: int = 1) -> Vector2:
	var device := p2_pad if player == 2 else (p1_pad if p2_pad >= 0 else _p1_last_pad)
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
	return InputMap.has_action(a) and event.is_action_pressed(a)


## A short name of the button for `action` on the device the player uses now
## ("E", "Click", "Shift", "A", "RT"...). "" if it has no binding there.
func prompt(action: StringName, player: int = 1) -> String:
	var a := action_name(player, action)
	if not InputMap.has_action(a):
		return ""
	var pad := using_pad(player) or player == 2
	for ev in InputMap.action_get_events(a):
		if pad and ev is InputEventJoypadButton:
			return BUTTON_NAMES.get((ev as InputEventJoypadButton).button_index, "Pad")
		if pad and ev is InputEventJoypadMotion:
			return AXIS_NAMES.get((ev as InputEventJoypadMotion).axis, "Stick")
		if not pad and ev is InputEventKey:
			var key := ev as InputEventKey
			var code := key.keycode
			if code == KEY_NONE:
				# The layout's key for a physical key (headless has no keyboard layouts).
				code = key.physical_keycode if DisplayServer.get_name() == "headless" \
					else DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
			return OS.get_keycode_string(code)
		if not pad and ev is InputEventMouseButton:
			return "Click" if (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT else "Right-click"
	return ""


# --- Internals -----------------------------------------------------------------------------

func _set_pad_used(player: int, value: bool) -> void:
	if _pad_used[player] == value:
		return
	_pad_used[player] = value
	Events.input_device_changed.emit(player, value)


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
