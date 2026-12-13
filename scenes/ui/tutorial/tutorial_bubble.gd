class_name TutorialBubble
extends PanelContainer
## v0.9 [ONB] the coach bubble of the guided tutorial (style &"step") and the first-time
## hint card (style &"hint"): a title, one or two lines of text and a row of button caps
## for the device in use (keyboard keys or gamepad buttons, see `make_cap()`).
## The Tutorial positions it; it only draws and animates (real time, works while paused).

signal skip_pressed
## A click on the bubble (info steps close on it).
signal clicked

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const BODY_FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")
const INK := Color(0.07, 0.04, 0.03)
const CREAM := Color(1, 0.96, 0.86)
const GOLD := Color(1, 0.82, 0.3)
const HINT_BLUE := Color(0.45, 0.75, 1.0)
const OK_GREEN := Color(0.5, 1, 0.42)
## Gamepad face buttons get their usual colours.
const PAD_COLORS := {
	"A": Color(0.36, 0.78, 0.26), "B": Color(0.92, 0.32, 0.25),
	"X": Color(0.27, 0.56, 0.98), "Y": Color(1.0, 0.74, 0.16),
}
const WIDTH := 820.0
const COMPACT_WIDTH := 640.0
const HINT_WIDTH := 640.0

var style: StringName = &"step"
var compact: bool = false

var _title: Label
var _text: Label
var _counter: Label
var _caps: HBoxContainer
var _skip: Button
var _t: float = 0.0
var _done: float = -1.0
var _tween: Tween


func _init(bubble_style: StringName = &"step") -> void:
	style = bubble_style


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_box()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	_title = _label("", 34, GOLD if style == &"step" else HINT_BLUE, TITLE_FONT, 8)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_counter = _label("", 20, Color(CREAM, 0.6), TITLE_FONT, 5)
	_counter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_counter)
	if style == &"step":
		_skip = Button.new()
		_skip.name = "SkipButton"
		_skip.text = "SKIP TUTORIAL"
		_skip.focus_mode = Control.FOCUS_NONE
		_skip.flat = true
		_skip.add_theme_font_override("font", TITLE_FONT)
		_skip.add_theme_font_size_override("font_size", 18)
		_skip.add_theme_color_override("font_color", Color(CREAM, 0.55))
		_skip.add_theme_color_override("font_hover_color", Color(1, 0.6, 0.5))
		_skip.pressed.connect(func() -> void: skip_pressed.emit())
		head.add_child(_skip)
	_text = _label("", 25, CREAM, BODY_FONT, 6)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(_width() - 60.0, 0)
	v.add_child(_text)
	_caps = HBoxContainer.new()
	_caps.add_theme_constant_override("separation", 22)
	_caps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_caps)
	custom_minimum_size = Vector2(_width(), 0)
	visible = false
	resized.connect(func() -> void: pivot_offset = Vector2(size.x / 2.0, size.y))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		clicked.emit()
		accept_event()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _done >= 0.0:
		_done += delta
	queue_redraw()


func _width() -> float:
	if style == &"hint":
		return HINT_WIDTH
	return COMPACT_WIDTH if compact else WIDTH


func set_compact(on: bool) -> void:
	if on == compact or _text == null:
		compact = on
		return
	compact = on
	custom_minimum_size = Vector2(_width(), 0)
	_text.custom_minimum_size = Vector2(_width() - 60.0, 0)
	_text.add_theme_font_size_override("font_size", 21 if on else 25)
	_title.add_theme_font_size_override("font_size", 28 if on else 34)
	reset_size()


## caps: Array of [[button names...], caption]. counter: "3 / 15" or "".
func show_text(title: String, text: String, caps: Array, counter: String = "") -> void:
	_title.text = title
	_text.text = text
	_text.visible = text != ""
	_counter.text = counter
	_counter.visible = counter != ""
	if _skip:
		_skip.visible = true
	set_caps(caps)
	_done = -1.0
	var was_visible := visible
	if _tween and _tween.is_valid():
		# A fade-out on its way would hide the new text; a pop-in half done stays half.
		_tween.kill()
		was_visible = false
	modulate = Color.WHITE
	scale = Vector2.ONE
	reset_size()
	visible = true
	if not was_visible:
		_pop_in()


func set_caps(caps: Array) -> void:
	for c in _caps.get_children():
		_caps.remove_child(c)
		c.queue_free()
	for entry: Array in caps:
		var group := HBoxContainer.new()
		group.add_theme_constant_override("separation", 6)
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pad: bool = entry.size() > 2 and bool(entry[2])
		for b: String in entry[0]:
			group.add_child(make_cap(b, pad))
		if str(entry[1]) != "":
			var l := _label(str(entry[1]), 22, CREAM, TITLE_FONT, 6)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			group.add_child(l)
		_caps.add_child(group)
	_caps.visible = not caps.is_empty()
	reset_size()


## "NICE!" with a green check, then the Tutorial hides it (or shows the next step).
func show_done(text: String = "NICE!") -> void:
	_title.text = text
	_title.add_theme_color_override("font_color", OK_GREEN)
	_text.visible = false
	_caps.visible = false
	_counter.visible = false
	if _skip:
		_skip.visible = false
	reset_size()
	_done = 0.0
	if _tween:
		_tween.kill()  # may be a pop-in or fade-out halfway: show fully
	modulate = Color.WHITE
	scale = Vector2(1.08, 1.08)
	_tween = create_tween()
	_tween.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_bubble() -> void:
	if not visible:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 0.18)
	_tween.tween_callback(func() -> void:
		visible = false
		modulate.a = 1.0
		_restore_title_color())


func is_showing_done() -> bool:
	return _done >= 0.0


func _restore_title_color() -> void:
	_title.add_theme_color_override("font_color", GOLD if style == &"step" else HINT_BLUE)


func _pop_in() -> void:
	_restore_title_color()
	if _tween:
		_tween.kill()
	scale = Vector2(0.82, 0.82)
	modulate.a = 0.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate:a", 1.0, 0.14)


func _apply_box() -> void:
	var rim := GOLD.darkened(0.25) if style == &"step" else HINT_BLUE.darkened(0.35)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.09, 0.07, 0.95) if style == &"step" else Color(0.08, 0.1, 0.16, 0.94)
	sb.border_color = rim
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(24)
	sb.content_margin_left = 30 if style == &"step" else 86
	sb.content_margin_right = 26
	sb.content_margin_top = 14
	sb.content_margin_bottom = 16
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 7)
	sb.anti_aliasing = true
	add_theme_stylebox_override("panel", sb)


func _draw() -> void:
	if style == &"hint":
		_draw_bulb(Vector2(44, size.y / 2.0))
	if _done >= 0.0:
		# A green check stamp on the right.
		var c := Vector2(size.x - 54, size.y / 2.0)
		var k := clampf(_done / 0.2, 0.0, 1.0)
		draw_circle(c, 26.0 * k, OK_GREEN.darkened(0.25))
		draw_arc(c, 26.0 * k, 0.0, TAU, 32, INK, 4.0, true)
		if k >= 1.0:
			draw_polyline(PackedVector2Array([c + Vector2(-12, 0), c + Vector2(-3, 10), c + Vector2(14, -10)]), CREAM, 6.0, true)
	elif style == &"step":
		# A little pulsing dot in the top-left corner: "a step is waiting on you".
		var a := 0.55 + 0.45 * sin(_t * 5.0)
		draw_circle(Vector2(14, 14), 6.0, Color(GOLD, a))


func _draw_bulb(c: Vector2) -> void:
	var glow := 0.6 + 0.4 * sin(_t * 3.0)
	draw_circle(c + Vector2(0, -6), 30.0, Color(1, 0.9, 0.4, 0.18 * glow))
	draw_circle(c + Vector2(0, -6), 20.0, Color(1, 0.9, 0.45))
	draw_arc(c + Vector2(0, -6), 20.0, 0.0, TAU, 28, INK, 4.0, true)
	draw_rect(Rect2(c + Vector2(-9, 12), Vector2(18, 12)), Color(0.6, 0.6, 0.65))
	draw_rect(Rect2(c + Vector2(-9, 12), Vector2(18, 12)), INK, false, 3.0)
	draw_line(c + Vector2(-6, -8), c + Vector2(0, 2), Color(1, 0.6, 0.2), 3.0)
	draw_line(c + Vector2(6, -8), c + Vector2(0, 2), Color(1, 0.6, 0.2), 3.0)


func _label(text: String, font_size: int, color: Color, font: Font, outline: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## One button cap: a keyboard key ("E", "Shift", "Click"...) or, with `pad`, a gamepad
## button ("A" green circle, "LB"/"RT" shoulder pill, "L-stick" stick). Drawn, no image files.
static func make_cap(button: String, pad: bool = false) -> Control:
	var cap := Control.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kind := _cap_kind(button) if pad else &"key"
	var fs := 24 if button.length() <= 2 else (19 if button.length() <= 6 else 16)
	var tw := TITLE_FONT.get_string_size(button, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := 46.0
	match kind:
		&"face":
			w = 46.0
		&"stick":
			w = 50.0
		_:
			w = maxf(46.0, tw + 26.0)
	cap.custom_minimum_size = Vector2(w, 48)
	cap.draw.connect(func() -> void: _draw_cap(cap, button, kind, w, fs, tw))
	return cap


static func _cap_kind(button: String) -> StringName:
	if PAD_COLORS.has(button):
		return &"face"
	if button.ends_with("-stick"):
		return &"stick"
	if button in ["LB", "RB", "LT", "RT", "START", "BACK", "D-pad", "L3", "R3"]:
		return &"pad"
	return &"key"


static func _draw_cap(cap: Control, button: String, kind: StringName, w: float, fs: int, tw: float) -> void:
	match kind:
		&"face":
			var col: Color = PAD_COLORS[button]
			var c := Vector2(w / 2.0, 23)
			cap.draw_circle(c + Vector2(0, 3), 21.0, col.darkened(0.55))
			cap.draw_circle(c, 21.0, col)
			cap.draw_arc(c, 21.0, 0.0, TAU, 32, INK, 3.0, true)
			cap.draw_string(TITLE_FONT, Vector2(c.x - tw / 2.0, c.y + fs * 0.36), button, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, CREAM)
		&"stick":
			var c := Vector2(w / 2.0, 24)
			cap.draw_circle(c, 22.0, Color(0.2, 0.2, 0.24))
			cap.draw_arc(c, 22.0, 0.0, TAU, 32, INK, 3.0, true)
			cap.draw_circle(c + Vector2(0, -2), 14.0, Color(0.42, 0.42, 0.48))
			cap.draw_arc(c + Vector2(0, -2), 14.0, 0.0, TAU, 24, Color(0.75, 0.75, 0.8), 2.0, true)
			var letter := button.substr(0, 1)
			var lw := TITLE_FONT.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			cap.draw_string(TITLE_FONT, Vector2(c.x - lw / 2.0, c.y + 5), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CREAM)
		&"pad":
			var base := StyleBoxFlat.new()
			base.bg_color = Color(0.22, 0.22, 0.26)
			base.border_color = INK
			base.set_border_width_all(3)
			base.border_width_bottom = 7
			base.set_corner_radius_all(16)
			base.anti_aliasing = true
			cap.draw_style_box(base, Rect2(Vector2.ZERO, Vector2(w, 46)))
			cap.draw_string(TITLE_FONT, Vector2((w - tw) / 2.0, 20 + fs * 0.36), button, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, CREAM)
		_:
			var base := StyleBoxFlat.new()
			base.bg_color = Color(0.62, 0.6, 0.58)
			base.border_color = INK
			base.set_border_width_all(3)
			base.border_width_bottom = 8
			base.set_corner_radius_all(9)
			base.anti_aliasing = true
			cap.draw_style_box(base, Rect2(Vector2.ZERO, Vector2(w, 46)))
			var top := StyleBoxFlat.new()
			top.bg_color = Color(0.96, 0.94, 0.9)
			top.set_corner_radius_all(6)
			cap.draw_style_box(top, Rect2(Vector2(5, 4), Vector2(w - 10, 30)))
			cap.draw_string(TITLE_FONT, Vector2((w - tw) / 2.0, 19 + fs * 0.36), button, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.15, 0.1, 0.08))
