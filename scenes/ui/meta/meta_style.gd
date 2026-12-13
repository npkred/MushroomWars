class_name MetaStyle
extends RefCounted
## Shared look for the meta screens (title, medals, results, pause, how to play):
## chunky 3D arcade buttons in a few colours, dark wooden panels, ink labels.

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const BODY_FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")
const INK := Color(0.07, 0.04, 0.03)
const CREAM := Color(1, 0.96, 0.86)
const GOLD := Color(1, 0.82, 0.3)

const GREEN := Color(0.36, 0.78, 0.26)
const YELLOW := Color(1.0, 0.74, 0.16)
const BLUE := Color(0.27, 0.56, 0.98)
const RED := Color(0.92, 0.32, 0.25)
const PURPLE := Color(0.62, 0.38, 0.95)
const WOOD := Color(0.55, 0.36, 0.22)


static func _box(bg: Color, border: Color, top: int, bottom: int, radius: int, margin_top: float, margin_bottom: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 4
	sb.border_width_right = 4
	sb.border_width_top = top
	sb.border_width_bottom = bottom
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = margin_top
	sb.content_margin_bottom = margin_bottom
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 5)
	sb.anti_aliasing = true
	return sb


## Chunky 3D button in `color`. extra_bottom = room for a subtitle line.
static func style_button(button: Button, color: Color, font_size: int = 34, radius: int = 20, extra_bottom: float = 0.0) -> void:
	var border := color.darkened(0.72)
	button.add_theme_stylebox_override("normal", _box(color, border, 4, 12, radius, 8, 14 + extra_bottom))
	button.add_theme_stylebox_override("hover", _box(color.lightened(0.18), border, 4, 12, radius, 8, 14 + extra_bottom))
	button.add_theme_stylebox_override("pressed", _box(color.darkened(0.12), border, 9, 7, radius, 13, 9 + extra_bottom))
	button.add_theme_stylebox_override("disabled", _box(Color(0.38, 0.34, 0.32), Color(0.14, 0.12, 0.1), 4, 12, radius, 8, 14 + extra_bottom))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color(1, 0.95, 0.55)
	focus.set_border_width_all(5)
	focus.set_corner_radius_all(radius + 4)
	focus.set_expand_margin_all(5)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_font_override("font", TITLE_FONT)
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_constant_override("outline_size", maxi(6, font_size / 5))
	button.add_theme_color_override("font_outline_color", border.darkened(0.3))
	button.add_theme_color_override("font_color", Color(1, 0.99, 0.95))
	button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	button.add_theme_color_override("font_focus_color", Color(1, 1, 1))
	button.add_theme_color_override("font_pressed_color", Color(1, 0.95, 0.85))


static func make_button(text: String, color: Color, font_size: int = 34, min_size: Vector2 = Vector2(0, 70)) -> BouncyButton:
	var b := BouncyButton.new()
	b.text = text
	b.custom_minimum_size = min_size
	style_button(b, color, font_size)
	return b


## Dark panel with a coloured (tier/gold) frame.
static func panel_box(border: Color = Color(0.05, 0.03, 0.02), bg: Color = Color(0.14, 0.1, 0.08, 0.96), radius: int = 22, width: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 8)
	sb.anti_aliasing = true
	return sb


static func label(text: String, font_size: int = 28, color: Color = CREAM, title_font: bool = false, outline: int = -1) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", TITLE_FONT if title_font else BODY_FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", outline if outline >= 0 else maxi(4, font_size / 5))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 12,345
static func thousands(value: int) -> String:
	var s := str(absi(value))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if value < 0 else "") + s + out
