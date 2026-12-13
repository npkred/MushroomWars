extends Node
## v0.7 (G1 Guns): shows a crosshair mouse cursor while a gun is out and the game
## is running (no pause, no menu, not game over); the normal arrow otherwise.
## Child "GunCursor" of the Player. Runs while paused (PROCESS_MODE_ALWAYS) so it
## can put the arrow back for the pause menu.

const CROSSHAIR := preload("res://assets/sprites/weapons/hd/fx/crosshair.png")
const HOTSPOT := Vector2(24, 24)

var _player: Node
var _on: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent()
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _process(_delta: float) -> void:
	var want: bool = _player.has_gun_out() and not get_tree().paused and not _player.is_menu_open() \
		and not GameState.is_game_over and _player.is_visible_in_tree()
	if want != _on:
		_on = want
		Input.set_custom_mouse_cursor(CROSSHAIR if want else null, Input.CURSOR_ARROW, HOTSPOT)


func _exit_tree() -> void:
	if _on:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
	_on = false
