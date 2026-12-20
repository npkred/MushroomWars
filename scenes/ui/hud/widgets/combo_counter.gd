class_name ComboCounter
extends Control
## Big combo number on the right of the screen. Punches in on every hit, gets
## hotter (white -> yellow -> orange -> red) as it grows and fades out when the
## combo ends. Every GameConfig.COMBO_COIN_EVERY hits it shows the coin bonus.

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")

var _number: Label
var _caption: Label
var _bonus: Label
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(240, 150)
	pivot_offset = Vector2(120, 60)
	_number = _make_label(84, 12)
	_number.position = Vector2(0, 0)
	_caption = _make_label(26, 7)
	_caption.text = "HIT COMBO"
	_caption.position = Vector2(0, 92)
	_bonus = _make_label(24, 6)
	_bonus.position = Vector2(0, 124)
	_bonus.add_theme_color_override("font_color", Color(1, 0.88, 0.35))
	modulate.a = 0.0


func _make_label(font_size: int, outline: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", TITLE_FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(240, font_size * 1.2)
	add_child(l)
	return l


func show_count(count: int) -> void:
	if Arcade.calm:
		return  # v0.13 calm screen
	if _tween:
		_tween.kill()
	if count < 2:
		_tween = create_tween()
		_tween.tween_property(self, "modulate:a", 0.0, 0.4)
		return
	_number.text = str(count)
	var heat := clampf(count / 20.0, 0.0, 1.0)
	var col := Color(1, 1, 0.95).lerp(Color(1, 0.85, 0.25), minf(heat * 2.0, 1.0)).lerp(Color(1, 0.3, 0.2), maxf(heat * 2.0 - 1.0, 0.0))
	_number.add_theme_color_override("font_color", col)
	_bonus.text = tr("+%d coins!") % GameConfig.COMBO_COINS if count % GameConfig.COMBO_COIN_EVERY == 0 else ""
	modulate.a = 1.0
	scale = Vector2(1.45, 1.45)
	rotation = randf_range(-0.12, 0.12)
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "rotation", 0.0, 0.2)
