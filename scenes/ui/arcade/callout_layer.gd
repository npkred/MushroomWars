extends Control
## Big tilted comic callouts ("SPLAT!", "BONK!", "SOD OFF!") from
## Events.callout(text, style). Slams in huge, shakes, holds, then floats up and
## fades. Thick double outline (ink + colour), a drop shadow and, for the loud
## styles, a jagged comic "POW" burst behind the words. A new callout pushes
## the old one out quickly. The Arcade already rate-limits them.
## v0.9 [ONB] calmer: while a menu is open (or anything paused the game) only the loud
## styles (ko, troll, epic) show, smaller and see-through; during a tutorial step at most
## GameConfig.ONB_CALLOUT_TUTORIAL_MAX are on screen and they drop below the tutorial's
## bubble when it sits at the top.

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const INK := Color(0.06, 0.03, 0.02)

## style -> {size, fill, accent (inner outline), burst (Color or null), hold}
const STYLES := {
	&"hit": {"size": 78, "fill": Color(0.75, 0.97, 1.0), "accent": Color(0.12, 0.42, 0.75), "burst": null, "hold": 0.6},
	&"crit": {"size": 96, "fill": Color(1.0, 0.9, 0.25), "accent": Color(0.9, 0.3, 0.05), "burst": Color(1.0, 0.5, 0.12), "hold": 0.65},
	&"ko": {"size": 112, "fill": Color(1.0, 0.97, 0.9), "accent": Color(0.9, 0.1, 0.12), "burst": Color(1.0, 0.82, 0.18), "hold": 0.8},
	&"troll": {"size": 108, "fill": Color(0.68, 1.0, 0.3), "accent": Color(0.12, 0.4, 0.06), "burst": null, "hold": 0.95},
	&"epic": {"size": 120, "fill": Color(1.0, 0.86, 0.22), "accent": Color(0.48, 0.12, 0.78), "burst": Color(0.62, 0.3, 1.0), "hold": 1.05},
}
const SLAM_SEC := 0.14
## v0.9 [ONB] styles that still show (calmly) while a menu is open.
const LOUD_STYLES: Array[StringName] = [&"ko", &"troll", &"epic"]
const OUT_SEC := 0.28
const CENTER := Vector2(960, 315)

## Each callout: {text, style, age, pos, tilt, out_age (-1 = not leaving), burst: PackedVector2Array}
var _callouts: Array = []
## v0.9 [ONB] a menu is open (menu_visibility_changed).
var _menu_open: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.menu_visibility_changed.connect(func(open: bool) -> void: _menu_open = open)


## Calm mode: a menu is open or the game is paused (perk cards, pause menu).
func is_calm() -> bool:
	return _menu_open or (is_inside_tree() and get_tree().paused)


func show_callout(text: String, style: StringName) -> void:
	text = tr(text)
	var calm := is_calm()
	if calm and not style in LOUD_STYLES:
		return
	var tutorial := get_tree().get_first_node_in_group("tutorial") if is_inside_tree() else null
	var guided: bool = tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()
	for c in _callouts:
		if c.out_age < 0.0:
			c.out_age = 0.0
	var cfg: Dictionary = STYLES.get(style, STYLES[&"crit"])
	var center := Vector2(size.x / 2.0, CENTER.y) if size.x > 0.0 else CENTER
	if guided:
		var below: float = tutorial.get_top_bubble_bottom()
		if below > 0.0:
			center.y = maxf(center.y, below + float(cfg.size) * 0.8)
	var jitter := Vector2(randf_range(-150.0, 150.0), randf_range(-25.0, 25.0))
	if style == &"epic":
		jitter *= 0.3
	var w := TITLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, cfg.size).x
	var tilt := randf_range(0.06, 0.16) * (1.0 if randf() < 0.5 else -1.0)
	_callouts.append({
		"text": text, "style": style, "age": 0.0, "pos": center + jitter, "tilt": tilt,
		"out_age": -1.0, "width": w, "burst": _make_burst(w, float(cfg.size)), "calm": calm,
	})
	var cap := GameConfig.ONB_CALLOUT_TUTORIAL_MAX if guided else 3
	while _callouts.size() > cap:
		_callouts.pop_front()


## Jagged comic burst around a text of width w.
func _make_burst(w: float, h: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var n := 18
	var rx := w * 0.5 + h * 0.55
	var ry := h * 0.95
	for i in n * 2:
		var ang := i * PI / n + randf_range(-0.06, 0.06)
		var r := (1.0 if i % 2 == 0 else 0.7) * randf_range(0.92, 1.12)
		points.append(Vector2(cos(ang) * rx * r, sin(ang) * ry * r))
	return points


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.001)
	for c in _callouts:
		c.age += real
		var cfg: Dictionary = STYLES.get(c.style, STYLES[&"crit"])
		if c.out_age < 0.0 and c.age > SLAM_SEC + cfg.hold:
			c.out_age = 0.0
		elif c.out_age >= 0.0:
			c.out_age += real
	_callouts = _callouts.filter(func(c: Dictionary) -> bool: return c.out_age < OUT_SEC)
	if not _callouts.is_empty():
		queue_redraw()
	elif get_meta(&"drawn", false):
		set_meta(&"drawn", false)
		queue_redraw()


func _draw() -> void:
	for c in _callouts:
		_draw_callout(c)
		set_meta(&"drawn", true)
	draw_set_transform(Vector2.ZERO)


func _draw_callout(c: Dictionary) -> void:
	var cfg: Dictionary = STYLES.get(c.style, STYLES[&"crit"])
	var age: float = c.age
	# Slam: huge -> a bit small -> settle.
	var s := 1.0
	if age < SLAM_SEC:
		s = lerpf(2.6, 0.88, ease(age / SLAM_SEC, 0.5))
	elif age < SLAM_SEC + 0.12:
		s = lerpf(0.88, 1.0, (age - SLAM_SEC) / 0.12)
	var alpha := minf(1.0, age / 0.06)
	var pos: Vector2 = c.pos
	# Shake right after the slam.
	var shake := maxf(0.0, 1.0 - (age - SLAM_SEC) / 0.35) if age > SLAM_SEC else 0.0
	pos += Vector2(sin(age * 90.0), cos(age * 73.0)) * 9.0 * shake
	var tilt: float = c.tilt
	if c.style == &"troll":
		tilt += sin(age * 9.0) * 0.07
	if c.out_age >= 0.0:
		var o: float = c.out_age / OUT_SEC
		s *= 1.0 + 0.25 * o
		alpha *= 1.0 - o
		pos.y -= 50.0 * o
	if c.get("calm", false):
		s *= GameConfig.ONB_CALLOUT_MENU_SCALE
		alpha *= GameConfig.ONB_CALLOUT_MENU_ALPHA
	draw_set_transform(pos, tilt, Vector2(s, s))
	var size_px: int = cfg.size
	if cfg.burst != null:
		var burst: PackedVector2Array = c.burst
		var spin := Transform2D(age * 0.25, Vector2.ZERO)
		var outer := spin * burst
		var col: Color = cfg.burst
		draw_colored_polygon(outer, Color(col, 0.92 * alpha))
		var closed := outer.duplicate()
		closed.append(outer[0])
		draw_polyline(closed, Color(INK, alpha), 7.0, true)
		var inner := Transform2D(-age * 0.2, Vector2.ZERO).scaled(Vector2(0.72, 0.72)) * burst
		draw_colored_polygon(inner, Color(col.lightened(0.45), 0.9 * alpha))
	var w: float = c.width
	var p := Vector2(-w / 2.0, size_px * 0.36)
	var text: String = c.text
	var accent: Color = cfg.accent
	var fill: Color = cfg.fill
	var thick := maxi(14, size_px / 4)
	# Drop shadow, ink outline, coloured inner outline, then the letters.
	draw_string_outline(TITLE_FONT, p + Vector2(8, 10), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, thick + 10, Color(0, 0, 0, 0.45 * alpha))
	draw_string_outline(TITLE_FONT, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, thick + 12, Color(INK, alpha))
	draw_string_outline(TITLE_FONT, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, thick, Color(accent, alpha))
	draw_string(TITLE_FONT, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(fill, alpha))
