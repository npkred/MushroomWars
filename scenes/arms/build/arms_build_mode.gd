class_name ArmsBuildMode
extends Node2D
## v0.10 [ARMS]: build mode (child "BuildMode" of the ArmsField).
## The `build_mode` action (B / click the left stick) switches it on and off; Esc leaves.
## While it is on, a ghost of the chosen piece floats at the spot you point at:
##   mouse    the pointer (as far as GameConfig.ARMS_BUILD_REACH from you),
##   pad      a step ahead of you; the right stick pushes it out up to the reach,
##   keys     a step ahead of the way you face.
## Green = it fits (ArmsField.get_place_problem() == ""), red = it doesn't (the build bar
## says why). The ghost snaps to GameConfig.ARMS_GRID so rows of walls line up.
##   attack              place the piece
##   switch_weapon (Q, RB) / weapon_prev (LB) / weapon_1..3   choose the piece
##   reload (R, Y)       turn a wall (along the lane / across it)
## E keeps its normal use (it picks up the piece you stand at).
## Build mode is player 1's. It is refused indoors, while knocked out, while a menu is
## open and during the guided tutorial; opening a menu or a door ends it.
## Input order: this node sits after the Player in the tree, so it gets unhandled input
## first and swallows what it uses (the Player then never swings or swaps weapons).

const GHOST_OK := Color(0.45, 1.0, 0.5)
const GHOST_BAD := Color(1.0, 0.38, 0.32)
const SLOT_ACTIONS: Array[StringName] = [&"weapon_1", &"weapon_2", &"weapon_3", &"weapon_4", &"weapon_5", &"weapon_6"]

## True while build mode is on (player.gd asks, so a held trigger doesn't fire a gun).
static var _on: bool = false

var field: ArmsField = null
var active: bool = false
## Index into GameConfig.ARMS_KINDS.
var index: int = 0
var turned: bool = false
## Where the piece would stand (its origin: bottom-centre of the footprint).
var ghost_position: Vector2 = Vector2.ZERO
## "" = the ghost fits.
var problem: String = ""
## Tests: put the ghost here instead of following the player / mouse (INF = off).
var ghost_override: Vector2 = Vector2.INF

var _t: float = 0.0
## The frame in which player 1 went from keyboard to pad (see _unhandled_input).
var _pad_wake_frame: int = -1


static func is_on() -> bool:
	return _on


## Same test as GameState / Arcade: a `-s` script runs the game (tests, shots).
static func is_scripted_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


func _ready() -> void:
	z_as_relative = false
	z_index = 60
	material = MayhemFx.unshaded_material(false)
	Events.menu_visibility_changed.connect(_on_menu_visibility_changed)
	Events.area_changed.connect(_on_area_changed)
	Events.player_knocked_out.connect(leave)
	Events.input_device_changed.connect(_on_input_device_changed)


func _exit_tree() -> void:
	_on = false


# --- On / off ------------------------------------------------------------------------------

func get_kind() -> StringName:
	return GameConfig.ARMS_KINDS[clampi(index, 0, GameConfig.ARMS_KINDS.size() - 1)]


## Why build mode can't be used right now ("" = it can).
func get_block_reason() -> String:
	var player := field.get_player() if is_instance_valid(field) else null
	if player == null or GameState.is_game_over:
		return "Not now"
	if field.is_tutorial_active():
		return "Finish the tutorial first"
	if player.get("current_interior") != null:
		return "You can only build outdoors"
	if player.has_method("is_knocked_out") and player.call("is_knocked_out"):
		return "Not now"
	if bool(player.get("frozen")) or (player.has_method("is_menu_open") and player.call("is_menu_open")):
		return "Not now"
	return ""


func enter() -> bool:
	if active:
		return true
	var reason := get_block_reason()
	if reason != "":
		if reason != "Not now":
			Events.show_message.emit(reason)
		return false
	active = true
	_on = true
	_update_ghost()
	Events.build_mode_changed.emit(true)
	Events.sfx_cue.emit(&"ui_open", ghost_position)
	queue_redraw()
	return true


func leave() -> void:
	if not active:
		return
	active = false
	_on = false
	Events.build_mode_changed.emit(false)
	Events.sfx_cue.emit(&"ui_close", ghost_position)
	queue_redraw()


func toggle() -> void:
	if active:
		leave()
	else:
		enter()


## Chooses piece `i` (wraps around).
func select(i: int) -> void:
	var n := GameConfig.ARMS_KINDS.size()
	index = ((i % n) + n) % n
	if not ArmsCatalog.can_turn(get_kind()):
		turned = false
	Events.sfx_cue.emit(&"ui_tab", ghost_position)
	_update_ghost()


func cycle(step: int) -> void:
	select(index + step)


func turn() -> void:
	if not ArmsCatalog.can_turn(get_kind()):
		return
	turned = not turned
	Events.sfx_cue.emit(&"ui_tab", ghost_position)
	_update_ghost()


## Places the ghost's piece (pays for it). True if it now stands.
func confirm() -> bool:
	if not active:
		return false
	var player := field.get_player()
	if player == null or (player.has_method("is_busy") and player.call("is_busy")):
		return false
	_update_ghost()
	var piece := field.place(get_kind(), ghost_position, turned) if problem == "" else null
	if piece == null:
		Events.sfx_cue.emit(&"ui_deny", ghost_position)
		if problem != "":
			Fx.float_text(field, ghost_position, tr(problem), GHOST_BAD)
		return false
	if player.has_method("play_action"):
		player.play_action(&"build", ghost_position, GameConfig.ARMS_PLACE_SEC)
	_update_ghost()
	return true


# --- Input ---------------------------------------------------------------------------------

## Esc leaves build mode instead of opening the pause menu (the HUD reads `pause` as
## unhandled input before this node would, so it is caught here). Keyboard only: START on a
## pad still pauses.
func _input(event: InputEvent) -> void:
	if active and event is InputEventKey and event.is_action_pressed(&"pause"):
		leave()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and not Controls.is_fresh_press(event):
		return
	if event.is_action_pressed(&"build_mode"):
		# The pad press that takes player 1 over from the keyboard only wakes the pad: a stray
		# click on the stick while picking it up opens nothing (tests/sections/66_pad.gd also
		# uses that button as its "any pad button").
		if event is InputEventJoypadButton and not active and Engine.get_process_frames() == _pad_wake_frame:
			return
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not active:
		return
	if event.is_action_pressed(&"attack"):
		var player := field.get_player()
		if event is InputEventMouseButton and player and player.has_method("is_mouse_over_ui") and player.call("is_mouse_over_ui"):
			return
		confirm()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"switch_weapon"):
		cycle(1)
		get_viewport().set_input_as_handled()
	elif InputMap.has_action(&"weapon_prev") and event.is_action_pressed(&"weapon_prev"):
		cycle(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"reload"):
		turn()
		get_viewport().set_input_as_handled()
	else:
		for i in SLOT_ACTIONS.size():
			if event.is_action_pressed(SLOT_ACTIONS[i]):
				if i < GameConfig.ARMS_KINDS.size():
					select(i)
				get_viewport().set_input_as_handled()
				break


# --- Ghost ---------------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not active:
		return
	if get_block_reason() != "":
		leave()
		return
	_update_ghost()


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	queue_redraw()


## Where the ghost wants to be: the footprint centred on the pointed spot, snapped.
func _wanted_position() -> Vector2:
	if ghost_override != Vector2.INF:
		return ghost_override
	var player := field.get_player()
	if player == null:
		return ghost_position
	var size := ArmsCatalog.size_of(get_kind(), turned)
	var from := player.global_position
	var reach := GameConfig.ARMS_BUILD_REACH
	var spot := from
	if player.has_method("is_mouse_aiming") and player.call("is_mouse_aiming"):
		spot = get_global_mouse_position()
		if from.distance_to(spot) > reach:
			spot = from + (spot - from).normalized() * reach
	else:
		var stick := Controls.get_aim(1)
		if stick != Vector2.ZERO:
			spot = from + stick * reach
		else:
			# A step ahead: far enough that the piece clears your own feet.
			var aim: Vector2 = player.get("aim") if player.get("aim") != null else Vector2.RIGHT
			aim = aim.normalized()
			spot = from + aim * (GameConfig.ARMS_BUILD_AHEAD + absf(aim.y) * size.y * 0.5)
	return (spot + Vector2(0, size.y * 0.5)).snapped(GameConfig.ARMS_GRID)


func _update_ghost() -> void:
	ghost_position = _wanted_position()
	problem = field.get_place_problem(get_kind(), ghost_position, turned)


func _draw() -> void:
	if not active:
		return
	var kind := get_kind()
	var color := GHOST_OK if problem == "" else GHOST_BAD
	var alpha := 0.66 + 0.12 * sin(_t * 6.0)
	var rect := ArmsCatalog.rect_at(kind, ghost_position, turned)
	# What it reaches: the trigger circle (traps) and the blast (mine), flat on the ground.
	var radius := GameState.get_arms_stat(kind, &"radius")
	var blast := GameState.get_arms_stat(kind, &"blast_radius")
	if radius > 0.0 or blast > 0.0:
		draw_set_transform(rect.get_center(), 0.0, Vector2(1.0, GameConfig.DEFENSE_GROUND_SQUASH))
		if blast > 0.0:
			MayhemFx.draw_dashed_ring(self, blast, Color(color, 0.45), 2.0, 40, _t * 0.4)
		if radius > 0.0:
			draw_circle(Vector2.ZERO, radius, Color(color, 0.12))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color(color, 0.7), 1.5, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(rect, Color(color, 0.22))
	draw_rect(rect, Color(color, 0.9), false, 1.5)
	var tex := ArmsCatalog.texture(kind, turned)
	if tex:
		var size := tex.get_size() * BuildingArt.SCALE
		var top_left := ghost_position + Vector2(-floorf(tex.get_size().x / 2.0) * BuildingArt.SCALE, -size.y)
		draw_texture_rect(tex, Rect2(top_left, size), false, Color(color.lerp(Color.WHITE, 0.45), alpha))


func _on_menu_visibility_changed(menu_open: bool) -> void:
	if menu_open:
		leave()


func _on_area_changed(_interior: Node) -> void:
	leave()


func _on_input_device_changed(player: int, is_pad: bool) -> void:
	if player == 1 and is_pad:
		_pad_wake_frame = Engine.get_process_frames()
