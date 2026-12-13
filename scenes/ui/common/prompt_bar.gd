class_name PromptBar
extends HBoxContainer
## v0.9 PAD: a row of button hints for a menu footer: "[LB][RB] tabs   [A] buy   [B] close".
## Each item is [action or [actions...], "caption"]; the glyphs follow the device the
## player uses (ButtonGlyph). Items whose actions have no binding on that device hide.
##   footer.add_child(PromptBar.make([[[&"ui_tab_prev", &"ui_tab_next"], "tabs"],
##       [&"ui_accept", "buy / equip"], [&"ui_cancel", "close"]]))
## A caption with no action (["", "text"]) is plain text. A third element &"pad" / &"keys"
## shows the item only for pad / keyboard players.

const FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")

var items: Array = []
var glyph_height: float = 40.0
var font_size: int = 24
var text_color: Color = Color(1, 0.94, 0.84, 0.88)
var player: int = 1


static func make(p_items: Array, height: float = 40.0, p_font_size: int = 24) -> PromptBar:
	var bar := PromptBar.new()
	bar.glyph_height = height
	bar.font_size = p_font_size
	bar.items = p_items
	return bar


func _init() -> void:
	add_theme_constant_override("separation", 26)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END


func _ready() -> void:
	Events.input_device_changed.connect(func(_p: int, _pad: bool) -> void: _rebuild())
	Events.controls_changed.connect(_rebuild)
	_rebuild()


func set_items(p_items: Array) -> void:
	items = p_items
	if is_inside_tree():
		_rebuild()


## The captions shown right now (tests).
func get_captions() -> PackedStringArray:
	var out := PackedStringArray()
	for item in get_children():
		if item.has_meta(&"caption"):
			out.append(String(item.get_meta(&"caption")))
	return out


## The key / button names shown right now, e.g. ["LB", "RB", "A", "B"] (tests).
func get_prompts() -> PackedStringArray:
	var out := PackedStringArray()
	for item in get_children():
		for g in item.get_children():
			if g is ButtonGlyph:
				out.append((g as ButtonGlyph).get_text())
	return out


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var pad := Controls.using_pad(player) or player == 2
	for item: Array in items:
		if item.size() > 2 and ((item[2] == &"pad" and not pad) or (item[2] == &"keys" and pad)):
			continue
		var actions: Array = item[0] if item[0] is Array else ([item[0]] if StringName(item[0]) != &"" else [])
		var shown: Array = []
		for a in actions:
			if Controls.prompt(StringName(a), player) != "":
				shown.append(StringName(a))
		if not actions.is_empty() and shown.is_empty():
			continue
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.set_meta(&"caption", String(item[1]))
		for a in shown:
			box.add_child(ButtonGlyph.make(a, glyph_height, player))
		var l := Label.new()
		l.text = String(item[1])
		l.add_theme_font_override("font", FONT)
		l.add_theme_font_size_override("font_size", font_size)
		l.add_theme_color_override("font_color", text_color)
		l.add_theme_color_override("font_outline_color", Color(0.07, 0.04, 0.03))
		l.add_theme_constant_override("outline_size", 6)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
		add_child(box)
