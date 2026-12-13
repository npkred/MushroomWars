class_name ResourceChip
extends PanelContainer
## Rounded HUD counter: icon + number. set_value() rolls the number to the new
## value and bumps the chip (gold flash when it goes up, red when it goes down).

@export var icon: Texture2D
@export var icon_size: float = 40.0
@export var font_size: int = 34
@export var gain_color: Color = Color(1.4, 1.25, 0.7)
@export var loss_color: Color = Color(1.4, 0.6, 0.55)

var value: int = 0
var _shown: float = 0.0
var _label: Label
var _roll: Tween
var _bump: Tween


func _ready() -> void:
	theme_type_variation = &"ChipPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	add_child(hb)
	var icon_rect := TextureRect.new()
	icon_rect.texture = icon
	icon_rect.custom_minimum_size = Vector2(icon_size, icon_size)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(icon_rect)
	_label = Label.new()
	_label.theme_type_variation = &"NumberLabel"
	_label.add_theme_font_size_override("font_size", font_size)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(_label)
	resized.connect(func() -> void: pivot_offset = size / 2.0)
	_refresh()


func set_text(text: String) -> void:
	_label.text = text


func set_value(new_value: int, animate: bool = true) -> void:
	var old := value
	value = new_value
	if not animate or not is_inside_tree():
		_shown = new_value
		_refresh()
		return
	if _roll:
		_roll.kill()
	_roll = create_tween()
	_roll.tween_method(func(x: float) -> void:
		_shown = x
		_refresh(), _shown, float(new_value), 0.35)
	if new_value != old:
		bump(gain_color if new_value > old else loss_color)


func bump(flash: Color) -> void:
	if _bump:
		_bump.kill()
	scale = Vector2(1.18, 1.18)
	modulate = flash
	_bump = create_tween().set_parallel(true)
	_bump.tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bump.tween_property(self, "modulate", Color.WHITE, 0.35)


func _refresh() -> void:
	if _label:
		_label.text = str(roundi(_shown))
