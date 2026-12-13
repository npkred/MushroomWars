class_name ShakeCamera
extends Camera2D
## The game camera. Screen shake uses "trauma" (0..1): Fx.shake() adds some,
## it fades over time, and the shake strength is trauma squared (small hits
## barely move the screen, big ones really kick).

const MAX_OFFSET := Vector2(10, 7)
const MAX_ROLL := 0.025
## Trauma lost per second.
const DECAY := 2.4

var trauma: float = 0.0
var _noise_t: float = 0.0


func _ready() -> void:
	add_to_group(&"shake_camera")
	ignore_rotation = false


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	if trauma <= 0.0:
		if offset != Vector2.ZERO:
			offset = Vector2.ZERO
			rotation = 0.0
		return
	trauma = maxf(0.0, trauma - DECAY * delta)
	_noise_t += delta * 40.0
	var s := trauma * trauma
	offset = Vector2(sin(_noise_t * 1.1) * MAX_OFFSET.x, cos(_noise_t * 1.37) * MAX_OFFSET.y) * s \
		+ Vector2(randf_range(-1, 1), randf_range(-1, 1)) * s * 2.0
	rotation = sin(_noise_t * 0.9) * MAX_ROLL * s
