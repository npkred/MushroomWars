class_name DayClock
extends Control
## The day/night clock at the top of the screen: a little dome of sky where the
## sun (or moon) travels from left to right as the phase passes, and a plate
## underneath with "DAY 3" / "NIGHT 3" and the time left. Red under a blood moon.

const SUN := preload("res://assets/sprites/ui/icons/sun.png")
const MOON := preload("res://assets/sprites/ui/icons/moon.png")
const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const DAY_SKY := Color(0.42, 0.78, 0.95)
const NIGHT_SKY := Color(0.09, 0.1, 0.27)
const BLOOD_SKY := Color(0.45, 0.06, 0.09)
const DUSK_SKY := Color(1.0, 0.6, 0.4)
const INK := Color(0.05, 0.03, 0.02)

var is_day: bool = true
var progress: float = 0.0
var darkness: float = 0.0
var day: int = 1
var blood: bool = false
var time_left: float = 0.0
var _t: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(300, 140)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_state(p_is_day: bool, p_progress: float, p_darkness: float, p_day: int, p_blood: bool, p_time_left: float) -> void:
	is_day = p_is_day
	progress = p_progress
	darkness = p_darkness
	day = p_day
	blood = p_blood
	time_left = p_time_left
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta


func _draw() -> void:
	var center := Vector2(size.x / 2.0, 92.0)
	var radius := 82.0
	var sky := DAY_SKY.lerp(BLOOD_SKY if blood else NIGHT_SKY, darkness).lerp(DUSK_SKY, sin(darkness * PI) * 0.6)
	# Dome.
	var dome := PackedVector2Array()
	for i in 33:
		var a := PI + PI * i / 32.0
		dome.append(center + Vector2(cos(a), sin(a)) * radius)
	draw_colored_polygon(dome, sky)
	if darkness > 0.5:
		for i in 7:
			var sp := center + Vector2(cos(PI + 0.4 + i * 0.37) * radius * (0.45 + 0.08 * (i % 3)), -absf(sin(i * 1.7)) * 50.0 - 12.0)
			draw_circle(sp, 1.6 + 0.6 * sin(_t * 3.0 + i), Color(1, 1, 0.9, darkness))
	draw_polyline(dome, INK, 5.0, true)
	draw_line(center + Vector2(-radius - 2, 0), center + Vector2(radius + 2, 0), INK, 5.0)
	# Sun / moon on the arc.
	var a := PI + PI * clampf(progress, 0.0, 1.0)
	var body := center + Vector2(cos(a), sin(a)) * (radius - 24.0)
	var tex := SUN if is_day else MOON
	var s := 44.0 + (3.0 * sin(_t * 3.0) if is_day else 0.0)
	var tint := Color(1.0, 0.45, 0.4) if blood and not is_day else Color.WHITE
	draw_texture_rect(tex, Rect2(body - Vector2(s, s) / 2.0, Vector2(s, s)), false, tint)
	# Plate with the day number and the time left.
	var plate := Rect2(center.x - 106, center.y - 6, 212, 48)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.45, 0.07, 0.09) if blood and not is_day else Color(0.16, 0.11, 0.09)
	box.border_color = INK
	box.set_border_width_all(4)
	box.set_corner_radius_all(14)
	draw_style_box(box, plate)
	var title := tr("DAY %d" if is_day else ("BLOOD MOON %d" if blood else "NIGHT %d")) % day
	var title_width := plate.size.x - 84.0
	var size_px := 30
	while size_px > 14 and TITLE_FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > title_width:
		size_px -= 2
	_draw_text(title, Vector2(plate.position.x + 12, plate.position.y + 24 + size_px * 0.34), size_px, Color(1, 0.95, 0.8), title_width)
	var secs := maxi(0, ceili(time_left))
	var clock := "%d:%02d" % [secs / 60, secs % 60]
	var warn := time_left < 10.0 and fmod(_t, 0.6) < 0.3
	_draw_text(clock, Vector2(plate.end.x - 62, plate.position.y + 32), 22, Color(1, 0.5, 0.4) if warn else Color(0.85, 0.8, 0.7), 54, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_text(text: String, pos: Vector2, font_size: int, color: Color, width: float, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string_outline(TITLE_FONT, pos, text, align, width, font_size, 6, INK)
	draw_string(TITLE_FONT, pos, text, align, width, font_size, color)
