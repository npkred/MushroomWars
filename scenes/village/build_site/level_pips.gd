class_name LevelPips
extends Node2D
## v0.7 (V1): little gold stars on a dark plate showing a building's level
## (filled) out of its max level (dim). Vector-drawn, so crisp at any zoom.
## BuildSite puts it at the building's feet.

const STAR_R := 4.6
const GAP := 11.0
const PLATE := Color(0.09, 0.06, 0.04, 0.72)
const GOLD := Color(1.0, 0.82, 0.22)
const GOLD_DARK := Color(0.72, 0.45, 0.08)
const EMPTY := Color(0.45, 0.4, 0.36, 0.85)
const INK := Color(0.07, 0.04, 0.02)

var level: int = 0:
	set(v):
		level = v
		queue_redraw()
var max_level: int = 0:
	set(v):
		max_level = v
		queue_redraw()


func _draw() -> void:
	if max_level <= 1 or level <= 0:
		return
	var w := GAP * (max_level - 1)
	var plate := Rect2(-w / 2.0 - 8.0, -7.0, w + 16.0, 14.0)
	draw_style_box(_plate_box(), plate)
	for i in max_level:
		var c := Vector2(-w / 2.0 + GAP * i, 0.0)
		var pts := _star(c, STAR_R, STAR_R * 0.45)
		var on := i < level
		draw_colored_polygon(_star(c, STAR_R + 1.3, (STAR_R + 1.3) * 0.45), INK)
		draw_colored_polygon(pts, GOLD if on else EMPTY)
		if on:
			# A darker lower half gives the star a bit of bevel.
			draw_colored_polygon(_star(c + Vector2(0, 0.8), STAR_R * 0.55, STAR_R * 0.25), GOLD_DARK.lerp(GOLD, 0.5))


static func _star(c: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 10:
		var r := r_out if k % 2 == 0 else r_in
		var a := -PI / 2.0 + k * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static var _box: StyleBoxFlat = null


static func _plate_box() -> StyleBoxFlat:
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.bg_color = PLATE
		_box.set_corner_radius_all(6)
		_box.border_color = Color(0.85, 0.65, 0.3, 0.55)
		_box.set_border_width_all(1)
	return _box


func _exit_tree() -> void:
	_box = null
