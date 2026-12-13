class_name Butterfly
extends Node2D
## A little butterfly that flutters around `home` by day and hides at night.
## Drawn in code (sketchy black outline) so it needs no art. Spawned by Atmosphere.

const COLORS: Array[Color] = [Color(1.0, 0.62, 0.2), Color(1.0, 1.0, 0.95), Color(1.0, 0.88, 0.3),
	Color(0.55, 0.8, 1.0), Color(1.0, 0.6, 0.8)]
const SPEED := 38.0
const ROAM := 150.0

var home: Vector2
var color: Color = Color.WHITE
var _t: float = 0.0
var _target: Vector2
var _retarget: float = 0.0


func _ready() -> void:
	z_as_relative = false
	z_index = 30
	_t = randf() * 10.0
	color = COLORS[randi() % COLORS.size()]
	_target = home
	position = home


func _process(delta: float) -> void:
	var dark := TimeManager.get_darkness()
	modulate.a = clampf(1.0 - dark * 2.0, 0.0, 1.0)
	visible = modulate.a > 0.01
	if not visible:
		return
	_t += delta
	_retarget -= delta
	if _retarget <= 0.0 or position.distance_to(_target) < 8.0:
		_retarget = randf_range(1.5, 4.0)
		_target = home + Vector2(randf_range(-ROAM, ROAM), randf_range(-ROAM * 0.4, ROAM * 0.4))
	var dir := (_target - position).normalized()
	position += dir * SPEED * delta + Vector2(sin(_t * 2.7), cos(_t * 4.3) * 1.6) * 22.0 * delta
	queue_redraw()


func _draw() -> void:
	var flap := 0.25 + 0.75 * absf(sin(_t * 15.0))
	for side in [-1.0, 1.0]:
		var upper := _wing(Vector2(side * 4.5 * flap, -2.0), Vector2(4.5 * flap, 3.6))
		var lower := _wing(Vector2(side * 3.2 * flap, 2.2), Vector2(3.2 * flap, 2.6))
		for wing in [upper, lower]:
			draw_colored_polygon(wing, color)
			draw_polyline(wing + PackedVector2Array([wing[0]]), Color(0.05, 0.03, 0.03), 1.0)
	draw_line(Vector2(0, -3.5), Vector2(0, 3.5), Color(0.08, 0.05, 0.05), 1.6)


func _wing(center: Vector2, radius: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := TAU * i / 10.0
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	return pts
