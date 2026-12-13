extends Sprite2D
## v0.7 F1: the shadow of the supply plane sweeping across the meadow (the plane
## itself is way up, out of the picture). FunDirector adds it, calls fly_over().

const TEX := preload("res://assets/sprites/fun/hd/plane_shadow.png")
## World px before / after the target spot where the flight starts / ends.
const RUN := 1100.0
## Darkness right under the plane (the grading lifts blacks a bit).
const PEAK_ALPHA := 0.7

var _from: Vector2
var _to: Vector2
var _t: float = 0.0
var _sec: float = 1.0


func _init() -> void:
	texture = TEX
	centered = true
	scale = Vector2(0.95, 0.95)
	modulate = Color(1, 1, 1, 0.0)
	z_as_relative = false
	z_index = 40


## Starts the flight over `spot` (west to east, slightly downhill).
## Returns the seconds until the plane is right above it.
func fly_over(spot: Vector2) -> float:
	_from = spot + Vector2(-RUN, -70.0)
	_to = spot + Vector2(RUN, 50.0)
	_sec = (RUN * 2.0) / GameConfig.SUPPLY_PLANE_SPEED
	global_position = _from
	return _sec * 0.5


func _process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / _sec, 0.0, 1.0)
	global_position = _from.lerp(_to, k)
	# Fade in/out at the ends of the run; a little wobble.
	modulate.a = PEAK_ALPHA * clampf(minf(k, 1.0 - k) * 6.0, 0.0, 1.0)
	rotation = sin(_t * 2.3) * 0.03
	if k >= 1.0:
		queue_free()
