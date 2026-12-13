class_name StatBar
extends HBoxContainer
## Icon + chunky health bar with a fighting-game style "damage trail": when the
## value drops, a pale bar shows what was lost and drains away after a moment.
## The bar flashes on damage and the icon throbs when it gets low.

@export var icon: Texture2D
@export var fill_color: Color = Color(0.92, 0.3, 0.3)
@export var bar_size: Vector2 = Vector2(250, 30)
@export var caption: String = ""

var _ratio: float = 1.0
var _trail: float = 1.0
var _trail_wait: float = 0.0
var _flash: float = 0.0
var _t: float = 0.0
var _bar: Control
var _label: Label
var _icon_rect: TextureRect
var _bg := StyleBoxFlat.new()
var _fill := StyleBoxFlat.new()
var _trail_box := StyleBoxFlat.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	_icon_rect = TextureRect.new()
	_icon_rect.texture = icon
	_icon_rect.custom_minimum_size = Vector2(44, 44)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.resized.connect(func() -> void: _icon_rect.pivot_offset = _icon_rect.size / 2.0)
	add_child(_icon_rect)
	_bar = Control.new()
	_bar.custom_minimum_size = bar_size
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.draw.connect(_draw_bar)
	add_child(_bar)
	_label = Label.new()
	_label.theme_type_variation = &"NumberLabel"
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_constant_override("outline_size", 6)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar.add_child(_label)
	for box in [_bg, _fill, _trail_box]:
		box.set_corner_radius_all(10)
	_bg.bg_color = Color(0.08, 0.05, 0.04, 0.88)
	_bg.border_color = Color(0.03, 0.02, 0.02)
	_bg.set_border_width_all(3)
	_bg.shadow_color = Color(0, 0, 0, 0.3)
	_bg.shadow_size = 3
	_bg.shadow_offset = Vector2(0, 2)
	_fill.bg_color = fill_color
	_trail_box.bg_color = Color(1.0, 0.93, 0.75)


func set_values(current: int, maximum: int) -> void:
	var r := clampf(float(current) / maxf(1.0, float(maximum)), 0.0, 1.0)
	if r < _ratio - 0.001:
		_flash = 1.0
		_trail_wait = 0.45
	_ratio = r
	if _trail < _ratio:
		_trail = _ratio
	var prefix := caption + "  " if caption != "" else ""
	_label.text = "%s%d/%d" % [prefix, current, maximum]


func _process(delta: float) -> void:
	_t += delta
	_flash = maxf(0.0, _flash - delta * 4.0)
	_trail_wait -= delta
	if _trail_wait <= 0.0:
		_trail = move_toward(_trail, _ratio, delta * 0.6)
	if _ratio < 0.3 and _ratio > 0.0:
		var s := 1.0 + 0.12 * absf(sin(_t * 6.0))
		_icon_rect.scale = Vector2(s, s)
	else:
		_icon_rect.scale = Vector2.ONE
	_bar.queue_redraw()


func _draw_bar() -> void:
	var rect := Rect2(Vector2.ZERO, _bar.size)
	_bg.draw(_bar.get_canvas_item(), rect)
	var inner := rect.grow(-4.0)
	if _trail > _ratio:
		_trail_box.draw(_bar.get_canvas_item(), Rect2(inner.position, Vector2(inner.size.x * _trail, inner.size.y)))
	if _ratio > 0.0:
		var w := maxf(inner.size.x * _ratio, 12.0)
		_fill.bg_color = fill_color.lerp(Color.WHITE, _flash * 0.7)
		_fill.draw(_bar.get_canvas_item(), Rect2(inner.position, Vector2(w, inner.size.y)))
		# Glossy highlight on the top half.
		_bar.draw_rect(Rect2(inner.position + Vector2(6, 3), Vector2(maxf(w - 12.0, 0.0), 4)), Color(1, 1, 1, 0.28))
