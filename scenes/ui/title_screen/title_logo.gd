class_name TitleLogo
extends Control
## The game title (GameConfig.GAME_TITLE_TOP / _BOTTOM) drawn letter by letter: each
## letter bobs on a wave, the top word in red, the bottom word in blue, thick ink outline, a glossy rim and a drop shadow.
## The letters drop in one after another when the screen opens.
## Click it and the letters jump (poked: a secret medal counts the pokes).

signal poked

const FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const INK := Color(0.07, 0.04, 0.03)
const RED := Color(0.94, 0.27, 0.3)
const BLUE := Color(0.33, 0.5, 1.0)

@export var text_top: String = GameConfig.GAME_TITLE_TOP
@export var text_bottom: String = GameConfig.GAME_TITLE_BOTTOM
@export var font_size: int = 150
@export var wave_height: float = 9.0

var _t: float = 0.0
var _intro: float = 0.0
## Jump impulse from a poke: decays, travels along the letters.
var _poke: float = 0.0
var _poke_t: float = 10.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _process(delta: float) -> void:
	_t += delta
	_intro = minf(_intro + delta * 1.6, 1.0)
	_poke = maxf(0.0, _poke - delta * 1.8)
	_poke_t += delta
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		poke()
		accept_event()


## Makes the letters jump (and counts toward the secret medal).
func poke() -> void:
	_poke = 1.0
	_poke_t = 0.0
	poked.emit()


func _draw() -> void:
	_draw_word(text_top, Vector2(size.x / 2.0, font_size * 0.95), font_size, RED, 0)
	_draw_word(text_bottom, Vector2(size.x / 2.0, font_size * 1.95), int(font_size * 1.1), BLUE, text_top.length())


func _draw_word(word: String, baseline_center: Vector2, fsize: int, color: Color, index_offset: int) -> void:
	var total := FONT.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + (word.length() - 1) * 4.0
	var x := baseline_center.x - total / 2.0
	for i in word.length():
		var ch := word[i]
		var w := FONT.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var n := i + index_offset
		# Letters drop in one after another, then keep bobbing.
		var appear := clampf(_intro * 2.2 - n * 0.09, 0.0, 1.0)
		if appear <= 0.0:
			x += w + 4.0
			continue
		var drop := (1.0 - _ease_out_back(appear)) * -120.0
		var bob := sin(_t * 2.4 - n * 0.55) * wave_height
		# A poke sends a jump wave through the letters.
		var wave := clampf(_poke_t * 9.0 - n * 0.6, 0.0, PI)
		var jump := -sin(wave) * 46.0 * _poke if wave < PI else 0.0
		var pos := Vector2(x, baseline_center.y + bob + drop + jump)
		var tilt := sin(_t * 1.7 - n * 0.8) * 0.05 + sin(wave) * 0.2 * _poke * (1.0 if n % 2 == 0 else -1.0)
		draw_set_transform(pos + Vector2(w / 2.0, -fsize * 0.35), tilt, Vector2.ONE)
		var local := Vector2(-w / 2.0, fsize * 0.35)
		draw_string_outline(FONT, local + Vector2(6, 10), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 22, Color(0, 0, 0, 0.35))
		draw_string_outline(FONT, local, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 22, INK)
		# Lighter fill nudged up-left, then the real fill: a cheap glossy rim.
		draw_string(FONT, local + Vector2(-3, -4), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, color.lightened(0.45))
		draw_string(FONT, local + Vector2(1, 1), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, color)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		x += w + 4.0


static func _ease_out_back(t: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
