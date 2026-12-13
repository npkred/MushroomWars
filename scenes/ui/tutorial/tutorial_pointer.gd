class_name TutorialPointer
extends Control
## v0.9 [ONB] a bouncing arrow at the tutorial's target and a soft pulsing highlight:
##   * a world point (screen position worked out by the Tutorial): a glowing ellipse
##     on the ground and the arrow above it; off screen, the arrow waits at the screen
##     edge and points the way;
##   * a screen rect (a HUD widget, a menu button): a glowing rounded frame around it
##     and the arrow beside it.
## Full-rect, ignores the mouse, animates in real time (works while menus pause the game).

const GOLD := Color(1, 0.82, 0.3)
const INK := Color(0.07, 0.04, 0.03)
const EDGE_MARGIN := 70.0
const ARROW_GAP := 18.0

## &"" = nothing, &"world" = a point on the ground, &"rect" = a screen rect.
var kind: StringName = &""
var point: Vector2 = Vector2.ZERO
var rect: Rect2 = Rect2()
var _t: float = 0.0
var _fade: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func point_at_world(screen_pos: Vector2) -> void:
	kind = &"world"
	point = screen_pos


func point_at_rect(r: Rect2) -> void:
	kind = &"rect"
	rect = r


func clear() -> void:
	kind = &""


func is_pointing() -> bool:
	return kind != &""


func _process(delta: float) -> void:
	_t += delta
	_fade = move_toward(_fade, 1.0 if kind != &"" else 0.0, delta * 5.0)
	if _fade > 0.0 or kind != &"":
		queue_redraw()


func _draw() -> void:
	if kind == &"" or _fade <= 0.0:
		return
	var view := Rect2(Vector2.ZERO, size)
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	var bob := absf(sin(_t * 5.0)) * 14.0
	if kind == &"rect":
		_draw_frame(rect.grow(8.0 + pulse * 4.0), pulse)
		# Arrow from the side with the most room, pointing at the rect.
		var c := rect.get_center()
		var from := Vector2.UP
		if rect.position.y < 150.0:
			# Top bar: from below in the middle, from the side at the corners (the HUD
			# stacks bars there, an arrow from below would cover the next one).
			from = Vector2.DOWN
			if c.x > size.x * 0.6:
				from = Vector2.LEFT
			elif c.x < size.x * 0.25:
				from = Vector2.RIGHT
		if rect.position.x > size.x - 240.0:
			from = Vector2.LEFT
		var tip := c + Vector2(from.x * (rect.size.x / 2.0 + ARROW_GAP), from.y * (rect.size.y / 2.0 + ARROW_GAP))
		_draw_arrow(tip + from * bob, -from)
		return
	var inner := view.grow(-EDGE_MARGIN)
	if inner.has_point(point):
		_draw_ring(point, pulse)
		var tip := point + Vector2(0, -78.0 - bob)
		_draw_arrow(tip, Vector2.DOWN)
	else:
		# Off screen: the arrow waits at the edge and points the way.
		var c := size / 2.0
		var d := (point - c)
		var t := INF
		if absf(d.x) > 0.01:
			t = minf(t, (inner.size.x / 2.0) / absf(d.x))
		if absf(d.y) > 0.01:
			t = minf(t, (inner.size.y / 2.0) / absf(d.y))
		var edge := c + d * minf(t, 1.0)
		var dir := d.normalized()
		_draw_arrow(edge - dir * bob * 0.6, dir)


func _draw_ring(c: Vector2, pulse: float) -> void:
	var a := 0.55 * _fade
	for i in 3:
		var r := 34.0 + i * 9.0 + pulse * 6.0
		_ellipse(c, Vector2(r, r * 0.5), Color(GOLD, a * (1.0 - i * 0.3)), 5.0 - i)


func _ellipse(c: Vector2, radii: Vector2, color: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 33:
		var ang := TAU * i / 32.0
		pts.append(c + Vector2(cos(ang) * radii.x, sin(ang) * radii.y))
	draw_polyline(pts, color, width, true)


func _draw_frame(r: Rect2, pulse: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color(GOLD, (0.55 + 0.4 * pulse) * _fade)
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(GOLD, 0.35 * pulse * _fade)
	sb.shadow_size = 16
	sb.anti_aliasing = true
	draw_style_box(sb, r)


## A chunky gold arrow whose tip is at `tip`, pointing along `dir`.
func _draw_arrow(tip: Vector2, dir: Vector2) -> void:
	var d := dir.normalized()
	var n := Vector2(-d.y, d.x)
	var head := 34.0
	var shaft := 30.0
	var hw := 26.0
	var sw := 10.0
	var base := tip - d * head
	var pts := PackedVector2Array([
		tip, base + n * hw, base + n * sw, base - d * shaft + n * sw,
		base - d * shaft - n * sw, base - n * sw, base - n * hw,
	])
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(3, 5))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.35 * _fade))
	draw_colored_polygon(pts, Color(GOLD, _fade))
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, Color(INK, _fade), 4.0, true)
