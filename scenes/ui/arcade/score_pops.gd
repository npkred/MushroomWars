extends Control
## Floating "+1,000" score pops, pinned to the world spot they came from
## (world -> screen through the viewport's canvas transform every frame, so
## they stay on the enemy while the camera moves). Pops of the same kind close
## together merge into one bigger number instead of piling up.

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const INK := Color(0.06, 0.03, 0.02)
const MAX_POPS := 28
const LIFE := 1.05
const MERGE_SEC := 0.35
const MERGE_DIST := 48.0

## Style per reason: [font size, colour, screen offset].
const STYLES := {
	&"hit": [26, Color(1.0, 0.92, 0.55), Vector2(46, -30)],
	&"crit": [32, Color(1.0, 0.68, 0.2), Vector2(52, -40)],
	&"ko": [46, Color(1.0, 0.86, 0.25), Vector2(0, -20)],
	&"multi_ko": [44, Color(1.0, 0.45, 0.95), Vector2(0, -20)],
	&"raid": [58, Color(1.0, 0.86, 0.25), Vector2(0, 0)],
	&"boss": [62, Color(1.0, 0.86, 0.25), Vector2(0, 0)],
	&"assist": [24, Color(0.85, 0.85, 0.85), Vector2(0, -10)],
	&"golden": [38, Color(1.0, 0.85, 0.25), Vector2(0, -20)],
	&"combo": [30, Color(1.0, 0.6, 0.3), Vector2(0, -60)],
	&"dodge": [28, Color(0.6, 0.95, 1.0), Vector2(0, -30)],
	&"powerup": [30, Color(0.7, 1.0, 0.5), Vector2(0, -30)],
}
const FARM_STYLE := [24, Color(0.85, 1.0, 0.65), Vector2(0, -24)]

## Each pop: {points, world, reason, age, punch, tilt}
var _pops: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add_pop(points: int, world_position: Vector2, reason: StringName) -> void:
	for pop in _pops:
		if pop.reason == reason and pop.age < MERGE_SEC and (pop.world as Vector2).distance_to(world_position) < MERGE_DIST:
			pop.points += points
			pop.age = minf(pop.age, 0.08)
			pop.punch = 1.0
			return
	_pops.append({"points": points, "world": world_position, "reason": reason, "age": 0.0,
		"punch": 1.0, "tilt": randf_range(-0.12, 0.12)})
	while _pops.size() > MAX_POPS:
		_pops.pop_front()


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.001)
	for pop in _pops:
		pop.age += real
		pop.punch = maxf(0.0, pop.punch - real * 6.0)
	_pops = _pops.filter(func(p: Dictionary) -> bool: return p.age < LIFE)
	queue_redraw()


func _draw() -> void:
	if _pops.is_empty():
		return
	var xf := get_viewport().get_canvas_transform()
	for pop in _pops:
		var style: Array = STYLES.get(pop.reason, FARM_STYLE)
		var t: float = pop.age / LIFE
		var size_px: int = style[0]
		if pop.points >= 1000 and size_px < 40:
			size_px = 40
		var screen: Vector2 = xf * (pop.world as Vector2) + (style[2] as Vector2)
		screen.y -= 70.0 * (1.0 - pow(1.0 - t, 2.0))
		var appear := minf(1.0, pop.age / 0.1)
		var s: float = (0.4 + 0.6 * appear) * (1.0 + 0.3 * pop.punch)
		var a := 1.0 if t < 0.65 else 1.0 - (t - 0.65) / 0.35
		var text := "+" + _format(pop.points)
		if pop.reason == &"assist":
			text += " assist"
		var w := TITLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		draw_set_transform(screen, pop.tilt, Vector2(s, s))
		var p := Vector2(-w / 2.0, size_px * 0.35)
		draw_string_outline(TITLE_FONT, p + Vector2(0, 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, maxi(8, size_px / 4), Color(0, 0, 0, 0.4 * a))
		draw_string_outline(TITLE_FONT, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, maxi(8, size_px / 4), Color(INK, a))
		draw_string(TITLE_FONT, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(style[1], a))
	draw_set_transform(Vector2.ZERO)


static func _format(value: int) -> String:
	var digits := str(value)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return digits + out
