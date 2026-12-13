extends Node2D
## Charge tell (v0.6, B3): a red lane from MEGA BLUE to where he'll stop.
## It fills up over the wind-up; chevrons race along it. Freed when he dashes.
## The lane is as wide as his hit zone on the (flat) ground.

var vec: Vector2 = Vector2.RIGHT * 400.0
var hit_radius: float = 48.0
var duration: float = 0.8
var _t: float = 0.0


func setup(p_vec: Vector2, p_hit_radius: float, p_sec: float) -> void:
	vec = p_vec
	hit_radius = p_hit_radius
	duration = p_sec


func _ready() -> void:
	z_as_relative = false
	z_index = -5
	MayhemFx.make_unshaded(self)


func _process(delta: float) -> void:
	_t += delta
	modulate = MayhemFx.unlit(0.9)
	queue_redraw()


func _draw() -> void:
	var length := vec.length()
	if length < 4.0:
		return
	var k := clampf(_t / duration, 0.0, 1.0)
	var dir := vec / length
	var n := dir.orthogonal()
	# Half-width on the flat ground ellipse (narrower when the lane runs sideways).
	var hw := (hit_radius + 16.0) / Vector2(n.x, n.y / GameConfig.BOSS_GROUND_SQUASH).length()
	var pulse := 0.5 + 0.5 * sin(_t * 20.0)
	var lane := PackedVector2Array([n * hw, n * hw + dir * length, -n * hw + dir * length, -n * hw])
	draw_colored_polygon(lane, Color(1.0, 0.15, 0.1, 0.16))
	var filled := length * k
	draw_colored_polygon(PackedVector2Array([n * hw, n * hw + dir * filled, -n * hw + dir * filled, -n * hw]),
		Color(1.0, 0.35, 0.15, 0.3))
	var edge := Color(1.0, 0.3, 0.18, 0.6 + 0.4 * pulse)
	draw_line(n * hw, n * hw + dir * length, edge, 4.0, true)
	draw_line(-n * hw, -n * hw + dir * length, edge, 4.0, true)
	# Arrowhead at the end.
	var tip := dir * (length + hw * 0.9)
	draw_colored_polygon(PackedVector2Array([n * hw * 1.3 + dir * length, tip, -n * hw * 1.3 + dir * length]),
		Color(1.0, 0.3, 0.18, 0.45 + 0.4 * pulse))
	# Chevrons racing toward the end.
	var spacing := 46.0
	var offset := fmod(_t * 260.0, spacing)
	var d := offset
	while d < length - 10.0:
		var c := dir * d
		var a := clampf(1.0 - absf(d / length - k), 0.25, 1.0)
		var w := hw * 0.6
		draw_polyline(PackedVector2Array([c + n * w - dir * 12.0, c + dir * 8.0, c - n * w - dir * 12.0]),
			Color(1.0, 0.85, 0.6, 0.8 * a), 5.0, true)
		d += spacing
