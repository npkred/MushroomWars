class_name RunBadge
extends Control
## v0.9 RUN: the run badge, top-centre under the day clock (Main/Run's CanvasLayer 3).
## "NIGHT 4 / 12", the grudge level, three strike houses (crossed out when his house fell
## that night), a red "FINAL NIGHT" line, "ENDLESS - NIGHT 14" after a win. At dusk of
## the Final Night it grows big in the middle of the screen for a moment, then settles.
## Code-drawn; it only reads GameState and listens to Events.

const SIZE := Vector2(400, 58)
## Top edge by day (right under the clock) and at night (under the HUD's wave badge).
const DAY_Y := 148.0
const NIGHT_Y := 220.0
## Where the FINAL NIGHT warning shows (fraction of the screen height).
const WARN_Y := 0.7
const BG := Color(0.1, 0.07, 0.06, 0.82)
const RED := Color(1.0, 0.3, 0.26)
const STRIKE_RED := Color(0.92, 0.22, 0.2)

## The lines shown now (tests read them).
var main_text: String = ""
var sub_text: String = ""

var _t: float = 0.0
var _y: float = DAY_Y
var _warn: float = 0.0
var _pop: float = 0.0
var _flash_strike: int = -1
var _flash: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = SIZE
	Events.run_changed.connect(refresh)
	Events.run_strike.connect(_on_strike)
	Events.day_started.connect(func(_d: int) -> void: refresh())
	Events.night_started.connect(_on_night_started)
	_y = NIGHT_Y if TimeManager.is_night() else DAY_Y
	refresh()


func _process(delta: float) -> void:
	_t += delta
	_warn = maxf(0.0, _warn - delta)
	_pop = maxf(0.0, _pop - delta * 2.5)
	_flash = maxf(0.0, _flash - delta)
	var target_y := NIGHT_Y if TimeManager.is_night() else DAY_Y
	_y = lerpf(_y, target_y, minf(1.0, delta * 6.0))
	var view := get_viewport_rect().size
	size = SIZE
	position = Vector2(roundf((view.x - SIZE.x) / 2.0), roundf(_y))
	queue_redraw()


## Reads the run from GameState.
func refresh() -> void:
	var night := GameState.day_number
	sub_text = ""
	if GameState.run_won:
		main_text = tr("ENDLESS  -  NIGHT %d") % night
		sub_text = "HE MOVED OUT!" if not GameState.run_endless else ""
	elif GameState.is_final_night(night):
		if TimeManager.is_night():
			main_text = "FINAL NIGHT"
			sub_text = "Survive till dawn!"
		else:
			main_text = tr("NIGHT %d / %d") % [night, GameState.run_nights]
			sub_text = "FINAL NIGHT TONIGHT!"
	else:
		main_text = tr("NIGHT %d / %d") % [mini(night, GameState.run_nights), GameState.run_nights]
	queue_redraw()


## Shows the big FINAL NIGHT warning (Main/Run calls it at dusk of the Final Night).
func warn_final() -> void:
	_warn = GameConfig.RUN_FINAL_WARNING_SEC
	refresh()


func is_warning() -> bool:
	return _warn > 0.0


func _on_night_started(night: int) -> void:
	refresh()
	if GameState.is_final_night(night) and not TimeManager.resuming:
		warn_final()


func _on_strike(strikes: int, _night: int) -> void:
	_flash_strike = strikes - 1
	_flash = 1.2
	_pop = 1.0
	refresh()


func _draw() -> void:
	var font := MetaStyle.TITLE_FONT
	var final := main_text == "FINAL NIGHT"
	# The warning: grows from big in the middle of the screen back into the badge.
	var k := 0.0
	if _warn > 0.0:
		var since := GameConfig.RUN_FINAL_WARNING_SEC - _warn
		k = 1.0 if _warn > 0.6 else _warn / 0.6
		k *= minf(1.0, since / 0.25)
	var s := 1.0 + k * 1.3 + _pop * 0.12
	var view := get_viewport_rect().size
	var centre := SIZE / 2.0
	# Lower middle: the HUD's dusk banner owns the upper middle of the screen.
	var offset := Vector2.ZERO.lerp(Vector2(view.x / 2.0, view.y * WARN_Y) - (position + centre), k)
	draw_set_transform(centre + offset, sin(_t * 9.0) * 0.03 * k, Vector2(s, s))
	var r := Rect2(-centre, SIZE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.32, 0.03, 0.04, 0.9) if final else BG
	sb.border_color = RED if final or GameState.is_final_night(GameState.day_number) else MetaStyle.GOLD.darkened(0.25)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(16)
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 5
	draw_style_box(sb, r)

	var x := r.position.x + 14.0
	# Grudge level pill.
	if GameState.run_grudge > 0:
		var pill := Rect2(Vector2(x, r.position.y + 11), Vector2(54, 36))
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color(0.55, 0.08, 0.1)
		psb.set_corner_radius_all(10)
		psb.anti_aliasing = true
		draw_style_box(psb, pill)
		_text(font, pill.position + Vector2(0, 17), pill.size.x, "G%d" % GameState.run_grudge, 22, Color(1, 0.86, 0.7), HORIZONTAL_ALIGNMENT_CENTER)
		_text(font, pill.position + Vector2(0, 32), pill.size.x, "GRUDGE", 10, Color(1, 0.7, 0.6, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
		x += 62.0
	# Strike houses on the right (not after the win).
	var strikes_w := 0.0
	if not GameState.run_won:
		strikes_w = 3 * 34.0 + 8.0
		for i in GameConfig.RUN_STRIKES_TO_WIN:
			var c := Vector2(r.end.x - strikes_w + 6.0 + i * 34.0 + 14.0, r.position.y + SIZE.y / 2.0 + 3.0)
			var hit := i < GameState.run_strikes
			var bump := 1.0 + (0.4 * _flash if i == _flash_strike else 0.0)
			_house(c, 13.0 * bump, hit)
	# Main line + sub line.
	var w := r.end.x - strikes_w - x - 6.0
	var color := RED.lerp(Color(1, 0.85, 0.8), 0.5 + 0.5 * sin(_t * 6.0)) if final else MetaStyle.CREAM
	if GameState.run_won:
		color = MetaStyle.GOLD
	var main_size := 28 if sub_text == "" else 24
	var main_y := r.position.y + (38.0 if sub_text == "" else 28.0)
	_text(font, Vector2(x, main_y), w, main_text, main_size, color, HORIZONTAL_ALIGNMENT_CENTER)
	if sub_text != "":
		var sub_color := RED if not GameState.run_won else MetaStyle.GOLD
		_text(MetaStyle.BODY_FONT, Vector2(x, r.position.y + 50.0), w, sub_text, 16, sub_color, HORIZONTAL_ALIGNMENT_CENTER)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _text(font: Font, pos: Vector2, width: float, text: String, fs: int, color: Color, align: HorizontalAlignment) -> void:
	text = tr(text)
	draw_string_outline(font, pos, text, align, width, fs, maxi(4, fs / 4), MetaStyle.INK)
	draw_string(font, pos, text, align, width, fs, color)


## One strike icon: a little house, red and crossed out once struck.
func _house(c: Vector2, h: float, struck: bool) -> void:
	var body := Rect2(c + Vector2(-h * 0.75, -h * 0.2), Vector2(h * 1.5, h * 1.1))
	var roof := PackedVector2Array([c + Vector2(-h, -h * 0.15), c + Vector2(0, -h * 1.15), c + Vector2(h, -h * 0.15)])
	var fill := STRIKE_RED if struck else Color(0.3, 0.27, 0.32)
	draw_colored_polygon(roof, fill.darkened(0.2))
	draw_rect(body, fill)
	draw_polyline(PackedVector2Array([roof[0], roof[1], roof[2], roof[0]]), MetaStyle.INK, 2.5, true)
	draw_rect(body, MetaStyle.INK, false, 2.5)
	if struck:
		var a := c + Vector2(-h * 0.85, -h * 0.95)
		var b := c + Vector2(h * 0.85, h * 0.95)
		draw_line(a, b, Color.WHITE, 4.0, true)
		draw_line(Vector2(b.x, a.y), Vector2(a.x, b.y), Color.WHITE, 4.0, true)
