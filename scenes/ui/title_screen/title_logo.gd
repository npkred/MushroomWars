class_name TitleLogo
extends Control
## "MUSHROOM WARS" drawn letter by letter: each letter bobs on a wave, MUSHROOM
## in red, WARS in blue, thick ink outline, a glossy rim and a drop shadow.
## The letters drop in one after another when the screen opens.

const FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const INK := Color(0.07, 0.04, 0.03)
const RED := Color(0.94, 0.27, 0.3)
const BLUE := Color(0.33, 0.5, 1.0)

@export var text_top: String = "MUSHROOM"
@export var text_bottom: String = "WARS"
@export var font_size: int = 150
@export var wave_height: float = 9.0

var _t: float = 0.0
var _intro: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	_intro = minf(_intro + delta * 1.6, 1.0)
	queue_redraw()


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
		var pos := Vector2(x, baseline_center.y + bob + drop)
		var tilt := sin(_t * 1.7 - n * 0.8) * 0.05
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
