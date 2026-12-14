class_name ButtonGlyph
extends Control
## v0.9 PAD: the picture of the button for an action, on the device the player uses now:
## a pad button / stick / trigger or a mouse button (Controls.glyph()), or the key name
## on a keycap. Follows Events.input_device_changed and controls_changed by itself.
##   var g := ButtonGlyph.make(&"interact", 44)      # E keycap / A button
##   ButtonGlyph.draw_glyph(canvas_item, &"ui_accept", rect)   # inside a _draw()

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const INK := Color(0.07, 0.04, 0.03)
## Keycap nine-patch margins (key_cap.png is 96 px).
const CAP_MARGIN := 30.0

var action: StringName = &"":
	set(value):
		action = value
		_update()
var player: int = 1:
	set(value):
		player = value
		_update()
## Height of the glyph in px (the width follows: keycaps grow with long key names).
var glyph_height: float = 44.0:
	set(value):
		glyph_height = value
		_update()
## 0 = the device the player uses now, 1 = always the pad, -1 = always keyboard / mouse.
var device: int = 0:
	set(value):
		device = value
		_update()

var _texture: Texture2D
var _text: String = ""


static func make(p_action: StringName, height: float = 44.0, p_player: int = 1) -> ButtonGlyph:
	var g := ButtonGlyph.new()
	g.glyph_height = height
	g.player = p_player
	g.action = p_action
	return g


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _ready() -> void:
	Events.input_device_changed.connect(func(_p: int, _pad: bool) -> void: _update())
	Events.controls_changed.connect(_update)
	_update()


## True when it shows a keyboard key (not a picture).
func is_key() -> bool:
	return _texture == null


func get_text() -> String:
	return _text


func _update() -> void:
	_texture = Controls.glyph(action, player, device) if action != &"" else null
	_text = tr(Controls.prompt(action, player, device)) if action != &"" else ""   # "Arrows", "Click"...
	custom_minimum_size = glyph_size(action, glyph_height, player, device)
	queue_redraw()


func _draw() -> void:
	draw_glyph(self, action, Rect2(Vector2.ZERO, size), player, device)


## Width x height the glyph needs at `height`.
static func glyph_size(p_action: StringName, height: float, p_player: int = 1, p_device: int = 0) -> Vector2:
	if p_action == &"" or Controls.glyph(p_action, p_player, p_device) != null:
		return Vector2(height, height)
	var text := Controls.prompt(p_action, p_player, p_device)
	var fs := _font_size(height)
	var w := TITLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + height * 0.5
	return Vector2(maxf(height, ceilf(w)), height)


## Draws the glyph for `p_action` into `rect` of any CanvasItem (perk cards, bubbles).
## `tint` multiplies it (fade it with tint = Color(1, 1, 1, alpha)).
static func draw_glyph(ci: CanvasItem, p_action: StringName, rect: Rect2, p_player: int = 1, p_device: int = 0,
		tint: Color = Color.WHITE) -> void:
	if p_action == &"":
		return
	var tex := Controls.glyph(p_action, p_player, p_device)
	if tex:
		var s := minf(rect.size.x, rect.size.y)
		ci.draw_texture_rect(tex, Rect2(rect.position + (rect.size - Vector2(s, s)) / 2.0, Vector2(s, s)), false, tint)
		return
	var text := Controls.prompt(p_action, p_player, p_device)
	_draw_keycap(ci, rect, tint)
	var fs := _font_size(rect.size.y)
	var w := TITLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := rect.position + Vector2((rect.size.x - w) / 2.0, rect.size.y * 0.5 + fs * 0.3)
	ci.draw_string(TITLE_FONT, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK * tint)


static func _font_size(height: float) -> int:
	return maxi(10, roundi(height * 0.5))


## The keycap as a nine-patch (any width).
static func _draw_keycap(ci: CanvasItem, rect: Rect2, tint: Color = Color.WHITE) -> void:
	var tex := Controls.KEY_CAP
	var src := Vector2(tex.get_width(), tex.get_height())
	var m := minf(CAP_MARGIN, src.x / 2.0 - 1.0)
	var scale := rect.size.y / src.y
	var dm := m * scale
	var xs := [0.0, m, src.x - m, src.x]
	var ys := [0.0, m, src.y - m, src.y]
	var dx := [rect.position.x, rect.position.x + dm, rect.end.x - dm, rect.end.x]
	var dy := [rect.position.y, rect.position.y + dm, rect.end.y - dm, rect.end.y]
	for i in 3:
		for j in 3:
			var s := Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j])
			var d := Rect2(dx[i], dy[j], dx[i + 1] - dx[i], dy[j + 1] - dy[j])
			if d.size.x > 0.0 and d.size.y > 0.0:
				ci.draw_texture_rect_region(tex, d, s, tint)
