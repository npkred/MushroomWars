extends Control
## XP bar: a thin glowing bar along the very bottom edge of the screen (under
## the HUD's controls hint) and a level badge in the bottom-right corner.
## Fills smoothly, flashes on gains, floats "+12 XP", and bursts on level-up.

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const BODY_FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")
const INK := Color(0.06, 0.03, 0.02)
const BAR_HEIGHT := 12.0
const FILL_A := Color(0.52, 0.27, 1.0)
const FILL_B := Color(0.95, 0.42, 1.0)
const BADGE_RADIUS := 40.0
const GOLD := Color(1.0, 0.82, 0.3)

var _xp: int = 0
var _to_next: int = 100
var _level: int = 1
var _shown: float = 0.0
var _flash_from: float = 0.0
var _flash: float = 0.0
var _time: float = 0.0
var _level_burst: float = 0.0
var _badge_punch: float = 0.0
## Pending level-ups to animate (bar fills up, then empties).
var _rolls: int = 0
var _gain_text_points: int = 0
var _gain_age: float = 99.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_values(Arcade.xp, Arcade.get_xp_to_next(), Arcade.level, false)


func set_values(xp: int, to_next: int, level: int, animate: bool = true) -> void:
	var before_level := _level
	var gained := 0
	if level == _level:
		gained = xp - _xp
	_xp = xp
	_to_next = maxi(1, to_next)
	_level = level
	if not animate:
		_shown = _ratio()
		_rolls = 0
		return
	if level > before_level:
		_rolls += level - before_level
	elif gained > 0:
		_flash_from = _shown
		_flash = 1.0
		_gain_text_points = (_gain_text_points if _gain_age < 0.8 else 0) + gained
		_gain_age = 0.0


func on_level_up() -> void:
	_level_burst = 1.0
	_badge_punch = 1.0


func _ratio() -> float:
	return clampf(float(_xp) / _to_next, 0.0, 1.0)


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.001)
	_time += real
	if _rolls > 0:
		# Run the bar to the end, then start from 0 again.
		_shown = minf(1.0, _shown + real * 2.5)
		if _shown >= 1.0:
			_rolls -= 1
			_shown = 0.0
			_flash_from = 0.0
	else:
		var target := _ratio()
		_shown = target if _shown > target else lerpf(_shown, target, minf(1.0, real * 6.0))
	_flash = maxf(0.0, _flash - real * 2.2)
	_level_burst = maxf(0.0, _level_burst - real * 1.2)
	_badge_punch = maxf(0.0, _badge_punch - real * 3.0)
	_gain_age += real
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var bar := Rect2(0, size.y - BAR_HEIGHT, w - 70.0, BAR_HEIGHT)
	# Track.
	draw_rect(Rect2(bar.position - Vector2(0, 3), Vector2(bar.size.x, bar.size.y + 3)), Color(INK, 0.9))
	draw_rect(bar, Color(0.12, 0.07, 0.16, 0.85))
	# Fill: purple gradient, glossy top line, bright tip.
	var fill_w := bar.size.x * _shown
	if fill_w > 1.0:
		var steps := 24
		for i in steps:
			var x0 := fill_w * i / steps
			var x1 := fill_w * (i + 1) / steps
			var col := FILL_A.lerp(FILL_B, float(i) / steps)
			if _level_burst > 0.0:
				col = col.lerp(Color.WHITE, _level_burst * 0.7)
			draw_rect(Rect2(bar.position.x + x0, bar.position.y, x1 - x0 + 0.5, bar.size.y), col)
		draw_rect(Rect2(bar.position.x, bar.position.y + 2, fill_w, 3), Color(1, 1, 1, 0.35))
		var tip := Vector2(bar.position.x + fill_w, bar.position.y + bar.size.y / 2.0)
		var glow := 0.5 + 0.3 * sin(_time * 7.0) + _flash * 0.6
		draw_circle(tip, 9.0, Color(1, 0.75, 1.0, 0.35 * glow))
		draw_circle(tip, 4.0, Color(1, 1, 1, 0.9))
	# Fresh XP glows white.
	if _flash > 0.0 and fill_w > bar.size.x * _flash_from:
		var x0 := bar.size.x * _flash_from
		draw_rect(Rect2(bar.position.x + x0, bar.position.y, fill_w - x0, bar.size.y), Color(1, 1, 1, 0.75 * _flash))
	# Ticks every 10%.
	for i in range(1, 10):
		var x := bar.position.x + bar.size.x * i / 10.0
		draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(INK, 0.45), 2.0)
	_draw_numbers(bar)
	_draw_badge(Vector2(w - 54.0, size.y - 46.0))


func _draw_numbers(bar: Rect2) -> void:
	var text := tr("%d / %d XP") % [_xp, _to_next]
	var size_px := 17
	var tw := BODY_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var pos := Vector2(bar.end.x - 32.0 - tw, bar.position.y - 10.0)
	draw_string_outline(BODY_FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 6, INK)
	draw_string(BODY_FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(0.92, 0.82, 1.0))
	if _gain_age < 1.0 and _gain_text_points > 0:
		var a := clampf((1.0 - _gain_age) / 0.4, 0.0, 1.0)
		var gain := tr("+%d XP") % _gain_text_points
		var gw := TITLE_FONT.get_string_size(gain, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var gp := Vector2(bar.end.x - 32.0 - gw, bar.position.y - 34.0 - 26.0 * _gain_age)
		draw_string_outline(TITLE_FONT, gp, gain, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, Color(INK, a))
		draw_string(TITLE_FONT, gp, gain, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.85, 0.6, 1.0, a))


func _draw_badge(center: Vector2) -> void:
	var scale := 1.0 + 0.35 * _badge_punch + 0.03 * sin(_time * 2.4)
	# Rays when you just levelled up.
	if _level_burst > 0.0:
		var n := 12
		for i in n:
			var ang := _time * 1.5 + i * TAU / n
			var a := Vector2.RIGHT.rotated(ang) * BADGE_RADIUS * 0.8
			var b := Vector2.RIGHT.rotated(ang) * BADGE_RADIUS * (1.4 + 1.6 * (1.0 - _level_burst))
			draw_line(center + a, center + b, Color(1, 0.9, 0.5, _level_burst), 6.0)
	draw_set_transform(center, -0.12 * _badge_punch, Vector2(scale, scale))
	# Star-shaped rim.
	var rim := PackedVector2Array()
	var points := 10
	for i in points * 2:
		var r := BADGE_RADIUS * (1.12 if i % 2 == 0 else 0.98)
		rim.append(Vector2.UP.rotated(i * PI / points) * r)
	draw_colored_polygon(rim, GOLD)
	rim.append(rim[0])
	draw_polyline(rim, INK, 4.0, true)
	draw_circle(Vector2.ZERO, BADGE_RADIUS * 0.84, INK)
	draw_circle(Vector2.ZERO, BADGE_RADIUS * 0.78, FILL_A.lerp(Color.WHITE, 0.6 * _level_burst))
	draw_circle(Vector2(0, -8), BADGE_RADIUS * 0.58, Color(1, 1, 1, 0.14))
	var lv := tr("LV")
	var lw := BODY_FONT.get_string_size(lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string_outline(BODY_FONT, Vector2(-lw / 2.0, -12), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, INK)
	draw_string(BODY_FONT, Vector2(-lw / 2.0, -12), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
	var num := str(_level)
	var size_px := 34 if num.length() < 3 else 26
	var nw := TITLE_FONT.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_string_outline(TITLE_FONT, Vector2(-nw / 2.0, 20), num, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 9, INK)
	draw_string(TITLE_FONT, Vector2(-nw / 2.0, 20), num, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color.WHITE)
	draw_set_transform(Vector2.ZERO)
