class_name TitleLogo
extends Control
## The game title (GameConfig.GAME_TITLE_TOP / _BOTTOM) drawn letter by letter: each
## letter bobs on a wave, the top word in red, the bottom word in blue, thick ink outline, a glossy rim and a drop shadow.
## The letters drop in one after another when the screen opens.
## Click it and the letters jump (poked: a secret medal counts the pokes).
## v0.9 identity: a red mushroom cap sits on the first letter, a blue one on the last,
## and the garden fence runs behind the bottom word (each neighbor painted his half,
## the middle picket is snapped). All code-drawn from the GameConfig strings, so a new
## name needs no new art. tools/render_store_art.py draws the same logo for the
## icon/store images: keep the numbers below in sync with it.

signal poked

const FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const INK := Color(0.07, 0.04, 0.03)
const RED := Color(0.94, 0.27, 0.3)
const BLUE := Color(0.33, 0.5, 1.0)
const WOOD_RED := Color(0.886, 0.486, 0.408)
const WOOD_BLUE := Color(0.486, 0.604, 0.894)
const WOOD_RAW := Color(0.839, 0.69, 0.502)
const CAP_GILLS := Color(0.91, 0.808, 0.651)
const SPOT := Color(1.0, 0.98, 0.933)
## Logo geometry in units of font_size (same numbers as tools/render_store_art.py).
const CAP_WIDTH := 1.18          ## cap width / letter width
const CAP_DOME := 0.5            ## dome height / cap width
const CAP_SINK := 0.12           ## rim below the letter top
const CAP_TILT := 0.25           ## radians (first letter leans left, last right)
const CAP_OUTLINE := 0.04
## Spots on the dome: (x, y, radius) in dome radii.
const CAP_SPOTS: Array[Vector3] = [Vector3(-0.5, 0.42, 0.2), Vector3(0.12, 0.72, 0.2), Vector3(0.6, 0.34, 0.15)]
const LETTER_TOP := 0.71         ## cap height of Lilita One / font size
const FENCE_MARGIN := 0.42       ## fence reaches past the bottom word on both sides
const FENCE_PICKET := 0.13
const FENCE_GAP := 0.23
const FENCE_TOP := 1.02          ## picket tops / bottoms / rail above the bottom baseline (bottom size)
const FENCE_BOTTOM := 0.25
const FENCE_RAIL := 0.78
const FENCE_OUTLINE := 0.028

@export var text_top: String = GameConfig.GAME_TITLE_TOP
@export var text_bottom: String = GameConfig.GAME_TITLE_BOTTOM
@export var font_size: int = 150
@export var wave_height: float = 9.0
## The mushroom caps on the first / last letter and the fence behind the bottom word.
@export var show_caps: bool = true
@export var show_fence: bool = true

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
	var bottom_size := int(font_size * 1.1)
	if show_fence and text_bottom != "":
		_draw_fence(Vector2(size.x / 2.0, font_size * 1.95), bottom_size)
	_draw_word(text_top, Vector2(size.x / 2.0, font_size * 0.95), font_size, RED, 0)
	_draw_word(text_bottom, Vector2(size.x / 2.0, font_size * 1.95), bottom_size, BLUE, text_top.length())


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
		var last := text_top.length() + text_bottom.length() - 1
		if show_caps and (n == 0 or n == last):
			var top := local + Vector2(w / 2.0, -fsize * LETTER_TOP)
			_draw_cap(top, w * CAP_WIDTH, RED if n == 0 else BLUE, -CAP_TILT if n == 0 else CAP_TILT)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		x += w + 4.0


## A mushroom cap worn on a letter: gill rim, spotted dome, ink outline.
func _draw_cap(top_center: Vector2, width: float, color: Color, ang: float) -> void:
	var fs := float(font_size)
	var rx := width * 0.5
	var ry := width * CAP_DOME
	var base := top_center + Vector2(0.0, fs * CAP_SINK)
	var rim := _rotated(_ellipse(base, rx * 0.97, fs * 0.05, 0.0, TAU, 32, false), ang, base)
	var dome := _ellipse(base, rx, ry, PI, TAU, 40, true)
	dome.append_array(_ellipse(base, rx, fs * 0.03, 0.0, PI, 16, false))
	dome = _rotated(dome, ang, base)
	var ink := fs * CAP_OUTLINE
	_inked_polygon(rim, CAP_GILLS, ink)
	_inked_polygon(dome, color, ink)
	for s in CAP_SPOTS:
		var c := base + Vector2(s.x * rx, -s.y * ry)
		draw_colored_polygon(_rotated(_ellipse(c, s.z * rx, s.z * rx * 0.78, 0.0, TAU, 20, false), ang, base), SPOT)


## The garden fence behind the bottom word: left half red, right half blue, the
## middle picket snapped. Rises into place with the letters.
func _draw_fence(baseline_center: Vector2, bottom_size: int) -> void:
	var appear := clampf(_intro * 2.2 - 0.35, 0.0, 1.0)
	if appear <= 0.0:
		return
	var fs := float(font_size)
	var fsb := float(bottom_size)
	var word := FONT.get_string_size(text_bottom, HORIZONTAL_ALIGNMENT_LEFT, -1, bottom_size).x \
			+ (text_bottom.length() - 1) * 4.0
	var x0 := baseline_center.x - word / 2.0 - fs * FENCE_MARGIN
	var x1 := baseline_center.x + word / 2.0 + fs * FENCE_MARGIN
	var pw := fs * FENCE_PICKET
	var gap := fs * FENCE_GAP
	var n := int((x1 - x0 - pw) / gap) + 1
	var span := (n - 1) * gap + pw
	var left := (x0 + x1) / 2.0 - span / 2.0
	var mid_x := (x0 + x1) / 2.0
	var mid := (n - 1) / 2.0
	var top := baseline_center.y - fsb * FENCE_TOP
	var bot := baseline_center.y - fsb * FENCE_BOTTOM
	var rail := baseline_center.y - fsb * FENCE_RAIL
	var shapes: Array = []   # [points, color]
	shapes.append([_rect(left - fs * 0.05, rail - fs * 0.04, mid_x, rail + fs * 0.04), WOOD_RED])
	shapes.append([_rect(mid_x, rail - fs * 0.04, left + span + fs * 0.05, rail + fs * 0.04), WOOD_BLUE])
	for i in n:
		var x := left + i * gap
		var t := top + fs * 0.04 * sin(i * 1.7)
		if absf(i - mid) < 0.6:
			var h := (bot - t) * 0.45
			shapes.append([PackedVector2Array([Vector2(x, bot), Vector2(x, t + h), Vector2(x + pw * 0.3, t + h - fs * 0.05),
				Vector2(x + pw * 0.55, t + h + fs * 0.02), Vector2(x + pw * 0.8, t + h - fs * 0.04),
				Vector2(x + pw, t + h + fs * 0.01), Vector2(x + pw, bot)]), WOOD_RAW])
			continue
		shapes.append([PackedVector2Array([Vector2(x, bot), Vector2(x, t + pw * 0.5), Vector2(x + pw * 0.5, t),
			Vector2(x + pw, t + pw * 0.5), Vector2(x + pw, bot)]), WOOD_RED if i < mid else WOOD_BLUE])
	var ink := fs * FENCE_OUTLINE
	draw_set_transform(Vector2(fs * 0.04, fs * 0.06 + (1.0 - _ease_out_back(appear)) * 60.0))
	for shape in shapes:
		draw_colored_polygon(shape[0], Color(0, 0, 0, 0.3 * appear))
	draw_set_transform(Vector2(0.0, (1.0 - _ease_out_back(appear)) * 60.0))
	for shape in shapes:
		_inked_polygon(shape[0], shape[1], ink)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Filled polygon (lit from above: a bit darker toward the bottom) with an ink rim.
func _inked_polygon(pts: PackedVector2Array, color: Color, ink: float) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, INK, ink * 2.0, true)
	for p in pts:
		draw_circle(p, ink, INK)
	var y0 := INF
	var y1 := -INF
	for p in pts:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var cols := PackedColorArray()
	for p in pts:
		var k := clampf((p.y - y0) / maxf(y1 - y0, 1.0) * 1.6 - 0.6, 0.0, 1.0)
		cols.append(color.lerp(color.darkened(0.22), k))
	draw_polygon(pts, cols)


## Points on an ellipse from angle a0 to a1 (ends included only if `ends`).
static func _ellipse(c: Vector2, rx: float, ry: float, a0: float, a1: float, n: int, ends: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		if not ends and (i == 0 or i == n - 1) and not is_equal_approx(absf(a1 - a0), TAU):
			continue
		if is_equal_approx(absf(a1 - a0), TAU) and i == n - 1:
			continue
		var a := a0 + (a1 - a0) * float(i) / float(n - 1)
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return out


static func _rotated(pts: PackedVector2Array, ang: float, origin: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(origin + (p - origin).rotated(ang))
	return out


static func _rect(xa: float, ya: float, xb: float, yb: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(xa, ya), Vector2(xb, ya), Vector2(xb, yb), Vector2(xa, yb)])


static func _ease_out_back(t: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
