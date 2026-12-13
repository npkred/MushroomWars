class_name MenuTab
extends Button
## A chunky icon tab for the big menus (shop GUNS / MELEE / HERO / FARM / TOWN).
## The selected tab stands up in its accent colour; the others sit lower and
## darker and pop up when hovered. Drawn by hand; click or keyboard.

var icon_tex: Texture2D
var label: String = ""
var accent: Color = UiKit.GOLD
var selected: bool = false:
	set(value):
		selected = value
		queue_redraw()
## Small count bubble (e.g. items you can afford), 0 = hidden.
var count: int = 0:
	set(value):
		count = value
		queue_redraw()

var _hover: float = 0.0
var _is_hover: bool = false
var _t: float = 0.0
var _pop: float = 0.0


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(196, 78)
	for style in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())


func _ready() -> void:
	mouse_entered.connect(func() -> void: _is_hover = true)
	mouse_exited.connect(func() -> void: _is_hover = false)
	focus_entered.connect(func() -> void: _is_hover = true)
	focus_exited.connect(func() -> void: _is_hover = false)


func pop() -> void:
	_pop = 1.0


func _process(delta: float) -> void:
	_t += delta
	_hover = move_toward(_hover, 1.0 if _is_hover else 0.0, delta * 8.0)
	_pop = maxf(0.0, _pop - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	var up := 10.0 if selected else 4.0 * _hover
	var r := Rect2(Vector2(0, 12.0 - up), Vector2(size.x, size.y - 12.0 + up + 8.0))
	var col := accent if selected else accent.darkened(0.55).lerp(accent.darkened(0.3), _hover)
	var sb := UiKit.box(col, 18, UiKit.INK, 4)
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.border_width_bottom = 0
	draw_style_box(sb, r)
	draw_style_box(UiKit.box(Color(1, 1, 1, 0.18 if selected else 0.08), 12), Rect2(r.position + Vector2(8, 5), Vector2(r.size.x - 16, 16)))
	var icon_s := 54.0 + 6.0 * _pop
	var wob := sin(_t * 14.0) * 0.12 * _pop + (sin(_t * 3.0) * 0.05 if selected else 0.0)
	var ic := Vector2(16.0 + icon_s / 2.0, r.position.y + r.size.y / 2.0 - 4.0)
	if icon_tex:
		draw_set_transform(ic, wob, Vector2.ONE)
		draw_texture_rect(icon_tex, Rect2(Vector2(-icon_s, -icon_s) / 2.0, Vector2(icon_s, icon_s)), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var fs := UiKit.fit_size(UiKit.TITLE_FONT, label, 30, size.x - icon_s - 34.0)
	var tc := Color.WHITE if selected else Color(1, 0.95, 0.88, 0.8 + 0.2 * _hover)
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(icon_s + 22.0, ic.y + fs * 0.36), label, fs, tc, 7)
	if count > 0:
		var bc := Vector2(size.x - 12.0, r.position.y + 6.0)
		draw_circle(bc, 15.0, UiKit.INK)
		draw_circle(bc, 12.0, MetaStyle.GREEN)
		UiKit.text(self, UiKit.TITLE_FONT, Vector2(bc.x - 15, bc.y + 6.5), str(count), 18, Color.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER, 30)
