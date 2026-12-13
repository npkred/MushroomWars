extends Node
## v0.7 (G1 Guns): shows a crosshair mouse cursor while a gun is out and the game
## is running (no pause, no menu, not game over); the normal arrow otherwise.
## Child "GunCursor" of the Player. Runs while paused (PROCESS_MODE_ALWAYS) so it
## can put the arrow back for the pause menu.
##
## v0.9 PAD: while player 1 plays with a gamepad there is no mouse crosshair (Controls
## hides the pointer); instead an in-world reticle (`Reticle`, a Node2D drawn over the
## world, unshaded so it reads at night) sits PAD_RETICLE_DIST along the shot direction.
## It hides while the aim assist has locked a target (GunOverlay marks that one).

const CROSSHAIR := preload("res://assets/sprites/weapons/hd/fx/crosshair.png")
const HOTSPOT := Vector2(24, 24)
const INK := Color(0.07, 0.04, 0.03, 0.85)
const RETICLE_COLOR := Color(1.0, 0.92, 0.55)

var _player: Node
var _on: bool = false
var _reticle: Node2D
var _t: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent()
	_reticle = Node2D.new()
	_reticle.name = "Reticle"
	_reticle.top_level = true
	_reticle.visible = false
	_reticle.z_as_relative = false
	_reticle.z_index = Fx.TEXT_Z - 1
	_reticle.material = GunFx.UNSHADED
	_reticle.draw.connect(_draw_reticle)
	add_child(_reticle)
	if DisplayServer.get_name() == "headless":
		# No cursor to set; the reticle still follows (tests read it).
		_on = false


func _process(delta: float) -> void:
	_t += delta
	var playing: bool = _player.has_gun_out() and not get_tree().paused and not _player.is_menu_open() \
		and not GameState.is_game_over and _player.is_visible_in_tree()
	var pad := Controls.using_pad(1)
	var want := playing and not pad
	if want != _on and DisplayServer.get_name() != "headless":
		_on = want
		Input.set_custom_mouse_cursor(CROSSHAIR if want else null, Input.CURSOR_ARROW, HOTSPOT)
	var show_reticle: bool = playing and pad and _player.get_assist_target() == null
	_reticle.visible = show_reticle
	if show_reticle:
		var dir: Vector2 = _player.get_shot_dir()
		_reticle.global_position = _player.get_aim_origin() + dir * GameConfig.PAD_RETICLE_DIST
		_reticle.queue_redraw()


## True while the pad reticle shows (tests).
func is_reticle_shown() -> bool:
	return _reticle != null and _reticle.visible


func _draw_reticle() -> void:
	var r := 11.0 + 1.0 * sin(_t * 6.0)
	_reticle.draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, INK, 5.0, true)
	_reticle.draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, RETICLE_COLOR, 2.4, true)
	for i in 4:
		var d := Vector2.from_angle(i * PI * 0.5 + PI * 0.25)
		_reticle.draw_line(d * (r + 3.0), d * (r + 9.0), INK, 5.0, true)
		_reticle.draw_line(d * (r + 3.0), d * (r + 9.0), RETICLE_COLOR, 2.4, true)
	_reticle.draw_circle(Vector2.ZERO, 2.6, INK)
	_reticle.draw_circle(Vector2.ZERO, 1.6, RETICLE_COLOR)


func _exit_tree() -> void:
	if _on:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
	_on = false
