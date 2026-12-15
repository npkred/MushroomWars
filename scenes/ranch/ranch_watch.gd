class_name RanchWatch
extends Node2D
## v0.11 [RANCH] The watch beetle: walks up and down in front of the pen by day and by
## night (he never sleeps on duty). Only a look: the rule he stands for is
## GameState.is_ranch_guarded().

const SPEED := 24.0
const FRAME_SEC := 0.2

var patrol: Rect2 = Rect2()
var sprite: Sprite2D

var _dir: float = 1.0
var _frame_t: float = 0.0
var _frame_b: bool = false
var _pause: float = 0.0


func _init() -> void:
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.scale = Vector2(0.5, 0.5)
	sprite.texture = RanchCatalog.texture("watch_a")
	add_child(sprite)


func _process(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		return
	global_position.x += _dir * SPEED * delta
	if (_dir > 0.0 and global_position.x >= patrol.end.x) or (_dir < 0.0 and global_position.x <= patrol.position.x):
		_dir = -_dir
		_pause = 1.5
	sprite.flip_h = _dir < 0.0
	_frame_t += delta
	if _frame_t >= FRAME_SEC:
		_frame_t = 0.0
		_frame_b = not _frame_b
		sprite.texture = RanchCatalog.texture("watch_b" if _frame_b else "watch_a")
