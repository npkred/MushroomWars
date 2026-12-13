extends Control
## MEGA BLUE's health bar (v0.6, stream B3): top-centre, just under the HUD's
## day clock (y 136..228 of the 1920x1080 UI); it ducks under the HUD's message
## toast while one is showing. Slides in on Events.boss_spawned,
## shakes and flashes on hits, a pale "damage trail" catches up behind the
## fill, ticks mark the summon / enrage thresholds, turns red when he's
## enraged, stamps DEFEATED! and slides away on Events.boss_defeated.

const FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const SKULL := preload("res://assets/sprites/ui/icons/skull.png")
const WIDTH := 760.0
const TOP := 146.0
const BAR := Rect2(-300.0, 42.0, 660.0, 26.0)

var ratio: float = 1.0
var current: int = 0
var maximum: int = 1
var enraged: bool = false
var defeated: bool = false

var _trail: float = 1.0
var _trail_wait: float = 0.0
var _flash: float = 0.0
var _shake: float = 0.0
var _t: float = 0.0
var _name: Label
var _hp: Label
var _stamp: Label
var _tween: Tween
var _box: StyleBoxFlat
## Slide-in offset (tweened) and the smoothed "duck under the toast" offset.
var slide: float = 0.0
var _dodge: float = 0.0
var _toast: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Anchored at the top-centre point: x stays centred whatever the window size.
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = 0.0
	offset_right = 0.0
	offset_top = TOP
	offset_bottom = TOP
	_name = _make_label("MEGA BLUE", 34, Color(0.85, 0.9, 1.0))
	_name.position = Vector2(-300, -2)
	_hp = _make_label("", 22, Color(1, 1, 1, 0.85))
	_hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp.position = Vector2(160, 8)
	_hp.size = Vector2(200, 30)
	_stamp = _make_label("DEFEATED!", 64, Color(1.0, 0.85, 0.3))
	_stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp.size = Vector2(600, 80)
	_stamp.position = Vector2(-300, 10)
	_stamp.pivot_offset = _stamp.size / 2.0
	_stamp.visible = false
	visible = false


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.08))
	label.add_theme_constant_override("outline_size", 10)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func show_boss(cur: int, maxi_: int, delay: float = 0.0) -> void:
	defeated = false
	enraged = false
	_stamp.visible = false
	set_health(cur, maxi_, false)
	_trail = ratio
	visible = true
	modulate.a = 0.0
	slide = -70.0
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	if delay > 0.0:
		_tween.tween_interval(delay)
	_tween.tween_property(self, "modulate:a", 1.0, 0.25)
	_tween.parallel().tween_property(self, "slide", 0.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_health(cur: int, maxi_: int, animate: bool = true) -> void:
	var old := ratio
	current = cur
	maximum = maxi(1, maxi_)
	ratio = clampf(float(cur) / float(maximum), 0.0, 1.0)
	_hp.text = "%d / %d" % [cur, maximum]
	if animate and ratio < old:
		_trail_wait = 0.35
		_flash = 1.0
		_shake = clampf((old - ratio) * 40.0, 3.0, 14.0)
	elif ratio > _trail:
		_trail = ratio
	if not enraged and ratio <= GameConfig.BOSS_ENRAGE_AT and cur > 0 and visible:
		enraged = true
		_name.text = "MEGA BLUE  -  ENRAGED!"
		_name.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	elif ratio > GameConfig.BOSS_ENRAGE_AT:
		_name.text = "MEGA BLUE"
		_name.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))


func show_defeated() -> void:
	if not visible:
		return
	defeated = true
	set_health(0, maximum)
	_name.text = "MEGA BLUE"
	_name.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	_stamp.visible = true
	_stamp.scale = Vector2(2.4, 2.4)
	_stamp.rotation = -0.12
	_stamp.modulate.a = 0.0
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(_stamp, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_stamp, "modulate:a", 1.0, 0.12)
	_tween.tween_interval(1.8)
	_tween.tween_property(self, "modulate:a", 0.0, 0.5)
	_tween.tween_callback(func() -> void: visible = false)


func hide_bar() -> void:
	if not visible or defeated:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "modulate:a", 0.0, 0.4)
	_tween.tween_callback(func() -> void: visible = false)


func _process(scaled_delta: float) -> void:
	if not visible:
		return
	# UI runs in real time: hit-stop and boss-KO slow-mo don't slow the bar.
	var delta := scaled_delta / maxf(Engine.time_scale, 0.01)
	_t += delta
	_flash = maxf(0.0, _flash - delta * 4.0)
	_shake = maxf(0.0, _shake - delta * 40.0)
	_trail_wait -= delta
	if _trail_wait <= 0.0 and _trail > ratio:
		_trail = maxf(ratio, _trail - delta * 0.8)
	_dodge = lerpf(_dodge, _toast_dodge(), minf(1.0, delta * 12.0))
	position.y = TOP + slide + _dodge
	queue_redraw()


## How far to move down so the HUD's message toast (top-centre, y 160..218)
## stays readable while it is up.
func _toast_dodge() -> float:
	if _toast == null or not is_instance_valid(_toast):
		var hud := get_tree().current_scene.get_node_or_null("HUD") if get_tree().current_scene else null
		_toast = hud.get_node_or_null("%MessagePanel") as Control if hud else null
		if _toast == null:
			return 0.0
	if not _toast.is_visible_in_tree() or _toast.modulate.a < 0.05:
		return 0.0
	return maxf(0.0, _toast.get_global_rect().end.y + 18.0 - TOP)


func _draw() -> void:
	var jolt := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake) * 0.5)
	draw_set_transform(jolt)
	# Plate.
	var plate := Rect2(-WIDTH / 2.0, -6.0, WIDTH, 84.0)
	_round_rect(plate.grow(4.0), Color(0.02, 0.01, 0.04, 0.85), 22.0)
	_round_rect(plate, Color(0.1, 0.08, 0.2, 0.92) if not enraged else Color(0.25, 0.05, 0.06, 0.92), 18.0)
	# Skull badge.
	var pulse := 0.5 + 0.5 * sin(_t * (9.0 if enraged else 3.0))
	var badge := Vector2(-WIDTH / 2.0 + 36.0, 36.0)
	draw_circle(badge, 34.0, Color(0.02, 0.01, 0.04))
	draw_circle(badge, 30.0, Color(0.85, 0.15, 0.1).lerp(Color(1.0, 0.4, 0.2), pulse * (1.0 if enraged else 0.3)))
	draw_texture_rect(SKULL, Rect2(badge - Vector2(22, 22), Vector2(44, 44)), false)
	# Bar.
	var bar := BAR
	_round_rect(bar.grow(3.0), Color(0.02, 0.01, 0.04), 14.0)
	_round_rect(bar, Color(0.16, 0.13, 0.28), 12.0)
	if _trail > ratio:
		var trail := Rect2(bar.position, Vector2(bar.size.x * _trail, bar.size.y))
		_round_rect(trail, Color(1.0, 0.92, 0.6), 12.0)
	if ratio > 0.0:
		var fill := Rect2(bar.position, Vector2(maxf(bar.size.x * ratio, 14.0), bar.size.y))
		var col := Color(0.3, 0.5, 1.0).lerp(Color(0.55, 0.3, 1.0), 1.0 - ratio)
		if enraged:
			col = Color(1.0, 0.25, 0.15).lerp(Color(1.0, 0.55, 0.2), pulse)
		col = col.lerp(Color.WHITE, _flash * 0.8)
		_round_rect(fill, col, 12.0)
		var shine := Rect2(fill.position + Vector2(6, 3), Vector2(fill.size.x - 12.0, fill.size.y * 0.32))
		if shine.size.x > 4.0:
			_round_rect(shine, Color(1, 1, 1, 0.3), 5.0)
	# Threshold ticks: minion summons (white), enrage (red).
	for at in GameConfig.BOSS_SUMMON_AT:
		_tick(bar, float(at), Color(1, 1, 1, 0.75))
	_tick(bar, GameConfig.BOSS_ENRAGE_AT, Color(1.0, 0.3, 0.25, 0.95))


func _tick(bar: Rect2, at: float, color: Color) -> void:
	var x := bar.position.x + bar.size.x * at
	draw_line(Vector2(x, bar.position.y - 4.0), Vector2(x, bar.end.y + 4.0), Color(0.02, 0.01, 0.04), 5.0)
	draw_line(Vector2(x, bar.position.y - 3.0), Vector2(x, bar.end.y + 3.0), color, 2.0)


func _round_rect(rect: Rect2, color: Color, radius: float) -> void:
	# StyleBoxFlat turns into polygons right away, so one box can be reused.
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.anti_aliasing = true
	_box.bg_color = color
	_box.set_corner_radius_all(int(minf(radius, rect.size.y * 0.5)))
	draw_style_box(_box, rect)
