class_name PerkIcon
extends Control
## A perk's icon, drawn as chunky vector art with ink outlines (no textures, so
## it is crisp at any size). Set `icon` to a perk's "icon" field
## (data/perks/perk_catalog.gd). Designed in a 100x100 box, scaled to `size`.
## Other UI (results screen, medals) may reuse it: PerkIcon.new(), icon = ...

const INK := Color(0.06, 0.03, 0.02)
const OUT := 5.0
const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")

const RED := Color(0.93, 0.22, 0.25)
const GOLD := Color(1.0, 0.8, 0.2)
const GOLD_DARK := Color(0.78, 0.52, 0.08)
const SKIN := Color(0.98, 0.8, 0.62)
const STEEL := Color(0.82, 0.86, 0.92)
const GREEN := Color(0.4, 0.82, 0.3)
const WHITE := Color(1, 0.98, 0.94)

@export var icon: StringName = &"star":
	set(value):
		icon = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, size / 100.0)
	match icon:
		&"heart": _heart(Vector2(50, 46), 2.4, RED)
		&"fist": _fist()
		&"boot": _boot()
		&"crosshair": _crosshair()
		&"clock": _clock()
		&"spring": _spring()
		&"sprout": _sprout()
		&"magnet": _magnet()
		&"roll": _roll()
		&"spikes": _spikes()
		&"drumstick": _drumstick()
		&"coin": _coin(Vector2(50, 50), 34.0)
		&"coins": _coins()
		&"axe": _axe()
		&"megaphone": _megaphone()
		&"brain": _brain()
		&"impact": _impact()
		&"flower": _flower(Color(0.95, 0.3, 0.38), Color(1, 0.85, 0.3))
		&"flower_gold": _flower(GOLD, Color(1, 0.55, 0.15), true)
		&"fang": _fang()
		&"shield": _shield(Color(0.45, 0.62, 0.9), &"heart")
		&"armor": _shield(Color(0.62, 0.5, 0.85), &"star")
		&"piggy": _piggy()
		&"tornado": _tornado()
		&"star": _star_icon()
		&"flame": _flame(Vector2(50, 52), 1.0)
		&"bomb": _bomb()
		&"bolt": _bolt(Color(1, 0.9, 0.2))
		&"bolt_red": _bolt(Color(1, 0.35, 0.25))
		&"drop": _drop_icon()
		&"diamond": _diamond()
		&"rage": _rage()
		&"clover": _clover()
		&"sunglasses": _sunglasses()
		&"skull": _skull()
		&"crown": _crown()
		&"mushroom_cloud": _mushroom_cloud()
		_: _star_icon()
	draw_set_transform(Vector2.ZERO)


# --- Drawing helpers -------------------------------------------------------------

func _poly(points: PackedVector2Array, fill: Color, outline: bool = true) -> void:
	draw_colored_polygon(points, fill)
	if outline:
		var closed := points.duplicate()
		closed.append(points[0])
		draw_polyline(closed, INK, OUT, true)


func _circle(c: Vector2, r: float, fill: Color) -> void:
	draw_circle(c, r, INK)
	draw_circle(c, r - OUT * 0.8, fill)


## Several circles that read as one blob (outline around the whole group).
func _blob(circles: Array, fill: Color) -> void:
	for c in circles:
		draw_circle(Vector2(c[0], c[1]), c[2] + OUT * 0.8, INK)
	for c in circles:
		draw_circle(Vector2(c[0], c[1]), c[2], fill)


func _line(a: Vector2, b: Vector2, width: float, color: Color) -> void:
	draw_line(a, b, INK, width + OUT * 1.6)
	draw_circle(a, (width + OUT * 1.6) / 2.0, INK)
	draw_circle(b, (width + OUT * 1.6) / 2.0, INK)
	draw_line(a, b, color, width)
	draw_circle(a, width / 2.0, color)
	draw_circle(b, width / 2.0, color)


func _ellipse_pts(c: Vector2, rx: float, ry: float, rot: float = 0.0, n: int = 28) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		points.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	return points


func _star_pts(c: Vector2, r_out: float, r_in: float, n: int, rot: float = -PI / 2.0) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in n * 2:
		var r := r_out if i % 2 == 0 else r_in
		points.append(c + Vector2.RIGHT.rotated(rot + i * PI / n) * r)
	return points


func _rect_pts(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _gloss(c: Vector2, rx: float, ry: float) -> void:
	draw_colored_polygon(_ellipse_pts(c, rx, ry, -0.6, 16), Color(1, 1, 1, 0.5))


func _sparkle(c: Vector2, r: float) -> void:
	_poly(_star_pts(c, r, r * 0.32, 4, 0.0), Color(1, 1, 0.85), false)


## Teardrop with the tip at `tip` and a round bottom of radius r around `center`.
func _drop_pts(tip: Vector2, center: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array([tip])
	var up := (tip - center).angle()
	for i in range(1, 22):
		var a := up + 0.55 + (TAU - 1.1) * i / 22.0
		points.append(center + Vector2.RIGHT.rotated(a) * r)
	return points


# --- Icons ------------------------------------------------------------------------

func _heart(c: Vector2, s: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 40:
		var t := TAU * i / 40.0
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		points.append(c + Vector2(x, -y) * s)
	_poly(points, color)
	_gloss(c + Vector2(-14, -12) * s / 2.4, 8.0 * s / 2.4, 5.0 * s / 2.4)


func _fist() -> void:
	# Sleeve cuff + back of the hand.
	_poly(_rect_pts(Rect2(35, 76, 32, 17)), RED)
	_poly(PackedVector2Array([Vector2(23, 46), Vector2(79, 46), Vector2(77, 72), Vector2(68, 82),
		Vector2(34, 82), Vector2(23, 72)]), SKIN)
	# Four curled fingers, knuckles towards you: all ink first, then the fills.
	var tops := [35.0, 30.0, 30.0, 34.0]
	for i in 4:
		var x := 31.0 + i * 13.3
		draw_line(Vector2(x, tops[i]), Vector2(x, 54), INK, 13.0 + OUT * 1.6)
		draw_circle(Vector2(x, tops[i]), (13.0 + OUT * 1.6) / 2.0, INK)
	for i in 4:
		var x := 31.0 + i * 13.3
		draw_line(Vector2(x, tops[i]), Vector2(x, 56), SKIN, 13.0)
		draw_circle(Vector2(x, tops[i]), 6.5, SKIN)
		draw_circle(Vector2(x - 2.0, tops[i] - 1.0), 2.6, Color(1, 1, 1, 0.55))
	for i in 3:
		var x := 37.6 + i * 13.3
		draw_line(Vector2(x, maxf(tops[i], tops[i + 1]) - 2.0), Vector2(x, 52), INK, 3.0)
	# Thumb folded across the front.
	_line(Vector2(27, 64), Vector2(57, 59), 13.0, SKIN.darkened(0.04))
	draw_line(Vector2(50, 55), Vector2(51, 63), INK, 2.5)
	# Little anger marks.
	for p in [Vector2(86, 22), Vector2(14, 24)]:
		_line(p + Vector2(-5, -5), p + Vector2(5, 5), 3.0, RED)
		_line(p + Vector2(5, -5), p + Vector2(-5, 5), 3.0, RED)


func _boot() -> void:
	for y in [36.0, 52.0, 68.0]:
		_line(Vector2(6 + (y - 36) * 0.2, y), Vector2(26, y), 4.0, WHITE)
	_poly(PackedVector2Array([Vector2(38, 14), Vector2(66, 14), Vector2(66, 54), Vector2(88, 62),
		Vector2(92, 80), Vector2(36, 80), Vector2(36, 58)]), Color(0.85, 0.28, 0.2))
	_poly(_rect_pts(Rect2(34, 76, 60, 12)), Color(0.96, 0.9, 0.74))
	_poly(_rect_pts(Rect2(35, 12, 34, 10)), Color(0.96, 0.9, 0.74))
	_gloss(Vector2(46, 34), 4, 10)


func _crosshair() -> void:
	var c := Vector2(50, 50)
	draw_arc(c, 30, 0, TAU, 48, INK, 13.0, true)
	draw_arc(c, 30, 0, TAU, 48, RED, 6.0, true)
	draw_arc(c, 13, 0, TAU, 32, INK, 8.0, true)
	draw_arc(c, 13, 0, TAU, 32, WHITE, 3.0, true)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_line(c + d * 20.0, c + d * 44.0, 5.0, WHITE)
	_circle(c, 6, RED)


func _clock() -> void:
	var c := Vector2(54, 56)
	_poly(_rect_pts(Rect2(47, 10, 14, 10)), STEEL)
	_circle(c, 36, GOLD)
	draw_circle(c, 26, WHITE)
	_line(c, c + Vector2(0, -18), 4.0, INK)
	_line(c, c + Vector2(13, 7), 3.0, RED)
	draw_circle(c, 4, INK)
	for i in 3:
		draw_arc(Vector2(54, 56), 44 + i * 0.0, PI * 0.8 + i * 0.22, PI * 0.92 + i * 0.22, 6, Color(1, 1, 1, 0.9), 4.0)


func _spring() -> void:
	_poly(_rect_pts(Rect2(18, 80, 64, 10)), Color(0.45, 0.45, 0.5))
	var coil := PackedVector2Array()
	for i in 8:
		coil.append(Vector2(28.0 if i % 2 == 0 else 72.0, 78.0 - i * 6.0))
	draw_polyline(coil, INK, 11.0, true)
	draw_polyline(coil, STEEL, 5.0, true)
	var cap := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		cap.append(Vector2(50, 36) + Vector2(cos(a) * 34, sin(a) * 26))
	_poly(cap, RED)
	draw_circle(Vector2(38, 24), 5, WHITE)
	draw_circle(Vector2(58, 19), 4, WHITE)
	draw_circle(Vector2(72, 30), 3.5, WHITE)


func _sprout() -> void:
	var mound := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		mound.append(Vector2(50, 88) + Vector2(cos(a) * 36, sin(a) * 14))
	_line(Vector2(50, 84), Vector2(50, 46), 5.0, GREEN.darkened(0.15))
	_poly(_ellipse_pts(Vector2(33, 46), 19, 9, -0.55), GREEN)
	_poly(_ellipse_pts(Vector2(68, 38), 21, 10, 0.5), GREEN.lightened(0.2))
	draw_line(Vector2(20, 54), Vector2(44, 40), INK, 2.5)
	draw_line(Vector2(54, 30), Vector2(82, 46), INK, 2.5)
	_poly(mound, Color(0.55, 0.36, 0.2))
	_sparkle(Vector2(18, 22), 9)
	_sparkle(Vector2(86, 16), 7)


func _magnet() -> void:
	var c := Vector2(50, 46)
	draw_arc(c, 24, 0, PI, 24, INK, 24.0)
	_line(Vector2(26, 46), Vector2(26, 22), 14.0, RED)
	_line(Vector2(74, 46), Vector2(74, 22), 14.0, RED)
	draw_arc(c, 24, 0, PI, 24, RED, 14.0)
	_poly(_rect_pts(Rect2(17, 8, 18, 14)), STEEL)
	_poly(_rect_pts(Rect2(65, 8, 18, 14)), STEEL)
	for i in 2:
		draw_arc(Vector2(50, 96), 14 + i * 10, PI * 1.25, PI * 1.75, 10, Color(1, 1, 1, 0.8), 3.0)


func _arrow_arc(c: Vector2, r: float, from: float, to: float, color: Color) -> void:
	draw_arc(c, r, from, to, 24, INK, 14.0)
	draw_arc(c, r, from, to, 24, color, 7.0)
	var tip := c + Vector2.RIGHT.rotated(to) * r
	var tangent := Vector2.RIGHT.rotated(to + PI / 2.0)
	var normal := Vector2.RIGHT.rotated(to)
	_poly(PackedVector2Array([tip + tangent * 14.0, tip - normal * 12.0, tip + normal * 12.0]), color)


func _roll() -> void:
	var c := Vector2(50, 50)
	_arrow_arc(c, 30, PI * 1.05, PI * 1.85, Color(0.4, 0.85, 1.0))
	_arrow_arc(c, 30, PI * 0.05, PI * 0.85, Color(0.4, 0.85, 1.0))
	_circle(c, 12, WHITE)


func _spikes() -> void:
	var c := Vector2(50, 72)
	for i in 5:
		var a := PI + PI * (i + 1) / 6.0
		var base_l := c + Vector2(cos(a - 0.16) * 36, sin(a - 0.16) * 32)
		var base_r := c + Vector2(cos(a + 0.16) * 36, sin(a + 0.16) * 32)
		var tip := c + Vector2(cos(a) * 52, sin(a) * 50)
		_poly(PackedVector2Array([base_l, tip, base_r]), STEEL)
	var cap := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		cap.append(c + Vector2(cos(a) * 38, sin(a) * 34))
	_poly(cap, RED)
	draw_circle(Vector2(36, 58), 5, WHITE)
	draw_circle(Vector2(56, 50), 6, WHITE)
	draw_circle(Vector2(70, 62), 4, WHITE)


func _drumstick() -> void:
	_line(Vector2(62, 62), Vector2(80, 80), 8.0, WHITE)
	_blob([[84, 78, 7], [78, 86, 7]], WHITE)
	_poly(_ellipse_pts(Vector2(44, 44), 31, 24, 0.75), Color(0.78, 0.45, 0.2))
	_gloss(Vector2(34, 34), 10, 5)


func _coin(c: Vector2, r: float) -> void:
	_circle(c, r, GOLD)
	draw_arc(c, r * 0.7, 0, TAU, 32, GOLD_DARK, 3.0)
	var size_px := int(r * 1.2)
	var w := TITLE_FONT.get_string_size("$", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_string(TITLE_FONT, c + Vector2(-w / 2.0, size_px * 0.36), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, GOLD_DARK)
	_gloss(c + Vector2(-r * 0.4, -r * 0.45), r * 0.25, r * 0.14)


func _coins() -> void:
	_coin(Vector2(32, 62), 22)
	_coin(Vector2(68, 62), 22)
	_coin(Vector2(50, 38), 26)
	_sparkle(Vector2(84, 22), 9)
	_sparkle(Vector2(14, 30), 7)


func _axe() -> void:
	_line(Vector2(28, 88), Vector2(64, 20), 8.0, Color(0.62, 0.4, 0.22))
	_poly(PackedVector2Array([Vector2(54, 14), Vector2(72, 10), Vector2(90, 26), Vector2(92, 50),
		Vector2(74, 42), Vector2(60, 32)]), STEEL)
	draw_line(Vector2(76, 16), Vector2(90, 42), WHITE, 3.0)


func _megaphone() -> void:
	_poly(_rect_pts(Rect2(40, 58, 9, 18)), Color(0.4, 0.4, 0.45))
	_poly(PackedVector2Array([Vector2(28, 42), Vector2(70, 20), Vector2(70, 80), Vector2(28, 58)]), Color(1, 0.55, 0.2))
	_poly(_rect_pts(Rect2(16, 40, 14, 20)), Color(0.4, 0.4, 0.45))
	_poly(_ellipse_pts(Vector2(70, 50), 7, 30), Color(1, 0.75, 0.35))
	for i in 3:
		draw_arc(Vector2(76, 50), 14 + i * 8, -0.6, 0.6, 10, INK, 7.0)
		draw_arc(Vector2(76, 50), 14 + i * 8, -0.6, 0.6, 10, WHITE, 3.0)


func _brain() -> void:
	var pink := Color(1.0, 0.62, 0.72)
	_blob([[34, 46, 17], [52, 34, 19], [68, 46, 17], [42, 62, 17], [62, 62, 17]], pink)
	draw_line(Vector2(51, 20), Vector2(51, 78), pink.darkened(0.35), 3.0)
	draw_arc(Vector2(36, 48), 9, -0.5, 2.2, 10, pink.darkened(0.35), 3.0)
	draw_arc(Vector2(66, 46), 9, 0.9, 3.6, 10, pink.darkened(0.35), 3.0)
	draw_arc(Vector2(44, 66), 7, 3.5, 6.0, 10, pink.darkened(0.35), 3.0)
	draw_arc(Vector2(62, 66), 7, 3.3, 5.6, 10, pink.darkened(0.35), 3.0)
	_gloss(Vector2(44, 28), 8, 4)


func _impact() -> void:
	var c := Vector2(50, 50)
	_poly(_star_pts(c, 46, 25, 12, 0.0), Color(1, 0.55, 0.12))
	_poly(_star_pts(c, 28, 15, 12, 0.26), Color(1, 0.92, 0.45))
	_circle(c, 8, WHITE)


func _flower(petal: Color, middle: Color, shiny: bool = false) -> void:
	_line(Vector2(50, 60), Vector2(50, 92), 5.0, GREEN.darkened(0.1))
	_poly(_ellipse_pts(Vector2(63, 80), 13, 6, -0.5), GREEN)
	var c := Vector2(50, 40)
	var petals: Array = []
	for i in 5:
		var p := c + Vector2.UP.rotated(i * TAU / 5.0) * 18.0
		petals.append([p.x, p.y, 14.0])
	_blob(petals, petal)
	_circle(c, 12, middle)
	_gloss(c + Vector2(-12, -18), 5, 3)
	if shiny:
		_sparkle(Vector2(16, 18), 10)
		_sparkle(Vector2(86, 30), 8)
		_sparkle(Vector2(80, 70), 6)


func _fang() -> void:
	_poly(_drop_pts(Vector2(50, 40), Vector2(50, 70), 21), Color(0.85, 0.08, 0.14))
	_gloss(Vector2(42, 64), 6, 4)
	_poly(_rect_pts(Rect2(16, 6, 68, 10)), Color(0.6, 0.08, 0.12))
	_poly(PackedVector2Array([Vector2(24, 15), Vector2(42, 15), Vector2(33, 42)]), WHITE)
	_poly(PackedVector2Array([Vector2(58, 15), Vector2(76, 15), Vector2(67, 42)]), WHITE)


func _shield(color: Color, emblem: StringName) -> void:
	var pts := PackedVector2Array([Vector2(50, 8), Vector2(86, 20), Vector2(82, 58), Vector2(50, 92),
		Vector2(18, 58), Vector2(14, 20)])
	_poly(pts, color)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(Vector2(50, 48) + (p - Vector2(50, 48)) * 0.72)
	_poly(inner, color.lightened(0.25))
	if emblem == &"heart":
		_heart(Vector2(50, 44), 1.1, RED)
	else:
		_poly(_star_pts(Vector2(50, 47), 18, 8, 5), GOLD)


func _piggy() -> void:
	var pink := Color(1.0, 0.66, 0.76)
	for x in [26.0, 40.0, 58.0, 70.0]:
		_poly(_rect_pts(Rect2(x, 72, 9, 14)), pink.darkened(0.1))
	_poly(_ellipse_pts(Vector2(48, 58), 36, 26), pink)
	_poly(PackedVector2Array([Vector2(56, 36), Vector2(70, 22), Vector2(70, 42)]), pink.darkened(0.08))
	_poly(_ellipse_pts(Vector2(82, 60), 9, 11), pink.darkened(0.15))
	draw_circle(Vector2(80, 56), 2.2, INK)
	draw_circle(Vector2(80, 64), 2.2, INK)
	draw_circle(Vector2(66, 50), 3.5, INK)
	draw_line(Vector2(36, 37), Vector2(54, 37), INK, 4.0)
	_coin(Vector2(45, 16), 11)
	_gloss(Vector2(34, 46), 9, 5)


func _tornado() -> void:
	var col := Color(0.75, 0.88, 1.0)
	var rings := [[50, 20, 38, 9], [55, 36, 30, 8], [47, 50, 23, 7], [54, 63, 16, 6], [49, 75, 10, 5]]
	for i in range(rings.size() - 1, -1, -1):
		var r: Array = rings[i]
		_poly(_ellipse_pts(Vector2(r[0], r[1]), r[2], r[3]), col.darkened(0.06 * i))
	_bolt_shape(Vector2(78, 72), 0.4, Color(1, 0.9, 0.2))


func _star_icon() -> void:
	_poly(_star_pts(Vector2(50, 54), 44, 19, 5), GOLD)
	_gloss(Vector2(40, 42), 7, 4)
	_sparkle(Vector2(84, 18), 9)
	_sparkle(Vector2(16, 22), 7)


func _flame(c: Vector2, s: float) -> void:
	var outer := PackedVector2Array([Vector2(50, 6), Vector2(60, 28), Vector2(76, 36), Vector2(80, 60),
		Vector2(70, 84), Vector2(50, 92), Vector2(30, 84), Vector2(20, 62), Vector2(26, 40), Vector2(36, 48), Vector2(38, 26)])
	var pts := PackedVector2Array()
	for p in outer:
		pts.append(c + (p - Vector2(50, 52)) * s)
	_poly(pts, Color(1, 0.45, 0.12))
	var inner := PackedVector2Array()
	for p in outer:
		inner.append(c + Vector2(0, 16) * s + (p - Vector2(50, 52)) * s * 0.55)
	_poly(inner, Color(1, 0.86, 0.3), false)


func _bomb() -> void:
	_line(Vector2(66, 30), Vector2(80, 16), 4.0, Color(0.7, 0.5, 0.3))
	_poly(PackedVector2Array([Vector2(56, 26), Vector2(70, 34), Vector2(64, 44), Vector2(50, 36)]), Color(0.5, 0.5, 0.55))
	_circle(Vector2(44, 60), 31, Color(0.22, 0.24, 0.28))
	_gloss(Vector2(32, 48), 9, 5)
	for p in [Vector2(52, 70), Vector2(38, 74), Vector2(58, 56)]:
		draw_circle(p, 4.5, Color(0.6, 1.0, 0.35))
	_poly(_star_pts(Vector2(84, 14), 13, 5, 6, 0.2), Color(1, 0.85, 0.2))


func _bolt_shape(c: Vector2, s: float, color: Color) -> void:
	var raw := [Vector2(60, 6), Vector2(26, 52), Vector2(46, 52), Vector2(36, 94), Vector2(76, 42), Vector2(55, 42), Vector2(68, 6)]
	var pts := PackedVector2Array()
	for p in raw:
		pts.append(c + (p - Vector2(50, 50)) * s)
	_poly(pts, color)


func _bolt(color: Color) -> void:
	_bolt_shape(Vector2(50, 50), 1.0, color)
	_gloss(Vector2(52, 24), 4, 8)


func _drop_icon() -> void:
	_poly(_drop_pts(Vector2(50, 8), Vector2(50, 60), 28), Color(0.35, 0.65, 1.0))
	_gloss(Vector2(40, 54), 7, 10)
	_poly(_drop_pts(Vector2(18, 24), Vector2(18, 40), 9), Color(0.5, 0.78, 1.0))
	_poly(_drop_pts(Vector2(84, 34), Vector2(84, 50), 9), Color(0.5, 0.78, 1.0))


func _diamond() -> void:
	var col := Color(0.62, 0.92, 1.0)
	_poly(PackedVector2Array([Vector2(30, 18), Vector2(70, 18), Vector2(90, 40), Vector2(50, 90), Vector2(10, 40)]), col)
	var facet := Color(INK, 0.8)
	draw_line(Vector2(10, 40), Vector2(90, 40), facet, 2.5)
	draw_polyline(PackedVector2Array([Vector2(30, 18), Vector2(40, 40), Vector2(50, 18), Vector2(60, 40), Vector2(70, 18)]), facet, 2.5)
	draw_line(Vector2(40, 40), Vector2(50, 90), facet, 2.5)
	draw_line(Vector2(60, 40), Vector2(50, 90), facet, 2.5)
	draw_colored_polygon(PackedVector2Array([Vector2(32, 22), Vector2(46, 22), Vector2(38, 36)]), Color(1, 1, 1, 0.6))
	_sparkle(Vector2(86, 14), 10)


func _rage() -> void:
	var c := Vector2(50, 50)
	for i in 4:
		var ang := PI / 4.0 + i * PI / 2.0
		var center := c + Vector2.RIGHT.rotated(ang) * 30.0
		draw_arc(center, 18, ang + PI - 0.95, ang + PI + 0.95, 16, INK, 17.0)
	for i in 4:
		var ang := PI / 4.0 + i * PI / 2.0
		var center := c + Vector2.RIGHT.rotated(ang) * 30.0
		draw_arc(center, 18, ang + PI - 0.95, ang + PI + 0.95, 16, RED, 9.0)


func _clover() -> void:
	_line(Vector2(52, 60), Vector2(62, 92), 5.0, GREEN.darkened(0.25))
	_blob([[36, 36, 15], [64, 36, 15], [36, 62, 15], [64, 62, 15], [42, 30, 11], [58, 30, 11],
		[30, 42, 11], [70, 42, 11], [30, 56, 11], [70, 56, 11], [42, 68, 11], [58, 68, 11]], GREEN)
	draw_line(Vector2(50, 26), Vector2(50, 72), GREEN.darkened(0.35), 3.0)
	draw_line(Vector2(26, 49), Vector2(74, 49), GREEN.darkened(0.35), 3.0)
	_gloss(Vector2(36, 32), 6, 3)
	_sparkle(Vector2(86, 16), 9)


func _sunglasses() -> void:
	var lens := Color(0.1, 0.1, 0.12)
	_poly(_rect_pts(Rect2(6, 34, 88, 9)), lens)
	_poly(PackedVector2Array([Vector2(12, 40), Vector2(46, 40), Vector2(44, 58), Vector2(34, 66), Vector2(20, 62), Vector2(13, 52)]), lens)
	_poly(PackedVector2Array([Vector2(54, 40), Vector2(88, 40), Vector2(87, 52), Vector2(80, 62), Vector2(66, 66), Vector2(56, 58)]), lens)
	draw_line(Vector2(20, 54), Vector2(30, 44), Color(1, 1, 1, 0.7), 3.0)
	draw_line(Vector2(62, 54), Vector2(72, 44), Color(1, 1, 1, 0.7), 3.0)
	_sparkle(Vector2(84, 22), 9)


func _skull() -> void:
	var bone := Color(0.96, 0.93, 0.84)
	_poly(_rect_pts(Rect2(32, 60, 36, 26)), bone)
	_circle(Vector2(50, 44), 33, bone)
	draw_rect(Rect2(36.5, 58, 27, 24), bone)
	_circle(Vector2(37, 46), 10, INK)
	_circle(Vector2(63, 46), 10, INK)
	draw_circle(Vector2(37, 47), 4, RED)
	draw_circle(Vector2(63, 47), 4, RED)
	_poly(PackedVector2Array([Vector2(50, 56), Vector2(45, 66), Vector2(55, 66)]), INK, false)
	for x in [42.0, 50.0, 58.0]:
		draw_line(Vector2(x, 72), Vector2(x, 86), INK, 3.0)
	_gloss(Vector2(38, 24), 8, 4)


func _crown() -> void:
	var gold := GOLD
	_poly(PackedVector2Array([Vector2(12, 82), Vector2(12, 32), Vector2(31, 54), Vector2(50, 20),
		Vector2(69, 54), Vector2(88, 32), Vector2(88, 82)]), gold)
	_poly(_rect_pts(Rect2(12, 68, 76, 14)), GOLD_DARK.lightened(0.2))
	_circle(Vector2(50, 75), 7, RED)
	_circle(Vector2(29, 75), 5.5, Color(0.3, 0.55, 1.0))
	_circle(Vector2(71, 75), 5.5, GREEN)
	for p in [Vector2(12, 30), Vector2(50, 18), Vector2(88, 30)]:
		_circle(p, 6, Color(1, 0.95, 0.7))
	_gloss(Vector2(36, 48), 6, 3)


func _mushroom_cloud() -> void:
	_blob([[28, 86, 10], [50, 88, 12], [72, 86, 10]], Color(0.7, 0.72, 0.68))
	_poly(PackedVector2Array([Vector2(42, 48), Vector2(58, 48), Vector2(64, 84), Vector2(36, 84)]), Color(1, 0.65, 0.25))
	_blob([[28, 38, 17], [50, 28, 21], [72, 38, 17], [50, 46, 16], [36, 48, 12], [64, 48, 12]], Color(0.78, 1.0, 0.38))
	draw_circle(Vector2(40, 30), 4, Color(1, 1, 1, 0.7))
	draw_circle(Vector2(62, 26), 3, Color(1, 1, 1, 0.7))
	_gloss(Vector2(42, 20), 9, 4)
