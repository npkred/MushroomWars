extends Control
## Top-right score box (under the HUD health bars): a rolling score counter,
## the multiplier badge ("x3.5", heat-coloured, with a ring that shows how
## long until it starts to drain) and the best score. Gains tick in underneath.
## Everything is drawn here (crisp, cheap); animations use real time so hit-stop
## and slow-mo don't slow the UI down.

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const BODY_FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")
const INK := Color(0.06, 0.03, 0.02)
const PANEL_BG := Color(0.16, 0.11, 0.09, 0.92)
const BADGE_CENTER := Vector2(58, 54)
const BADGE_RADIUS := 44.0
## Multiplier -> colour (x1 grey, x2 yellow, x3 orange, x5 red, x8 hot pink).
const HEAT := [
	[1.0, Color(0.78, 0.76, 0.72)],
	[2.0, Color(1.0, 0.86, 0.25)],
	[3.0, Color(1.0, 0.56, 0.14)],
	[5.0, Color(1.0, 0.24, 0.2)],
	[8.0, Color(1.0, 0.3, 0.85)],
]

var _shown_score: float = 0.0
var _shown_mult: float = 1.0
var _time: float = 0.0
var _number_punch: float = 0.0
var _badge_punch: float = 0.0
var _hurt_shake: float = 0.0
var _last_mult: float = 1.0
## Gains collected for the "+1,250" ticker under the panel.
var _ticker_points: int = 0
var _ticker_age: float = 99.0
var _ticker_reason: StringName = &""
## "-x1.5" drop when you get hurt.
var _loss_text: String = ""
var _loss_age: float = 99.0
var _panel_box: StyleBoxFlat


static func heat_color(mult: float) -> Color:
	if mult <= HEAT[0][0]:
		return HEAT[0][1]
	for i in range(1, HEAT.size()):
		if mult <= HEAT[i][0]:
			var t: float = (mult - HEAT[i - 1][0]) / (HEAT[i][0] - HEAT[i - 1][0])
			return (HEAT[i - 1][1] as Color).lerp(HEAT[i][1], t)
	return HEAT[HEAT.size() - 1][1]


static func format_number(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_box = StyleBoxFlat.new()
	_panel_box.bg_color = PANEL_BG
	_panel_box.border_color = INK
	_panel_box.set_border_width_all(4)
	_panel_box.border_width_bottom = 6
	_panel_box.set_corner_radius_all(22)
	_panel_box.shadow_color = Color(0, 0, 0, 0.3)
	_panel_box.shadow_size = 8
	_panel_box.shadow_offset = Vector2(0, 5)
	_shown_score = Arcade.score
	_shown_mult = Arcade.multiplier
	_last_mult = Arcade.multiplier


## Score went up (or the multiplier changed).
func on_score_changed(score: int, mult: float) -> void:
	var gained := score - int(_shown_score + 0.5) if score > _shown_score else 0
	if gained > 0:
		_number_punch = 1.0
	if mult > _last_mult + 0.04:
		_badge_punch = 1.0
	_last_mult = mult


## A gain to show under the panel ("+1,000 KO").
func add_ticker(points: int) -> void:
	if _ticker_age > 0.9:
		_ticker_points = 0
		_ticker_reason = &""
	_ticker_points += points
	_ticker_age = 0.0


## Names the current ticker if the reason is a big one (KO, RAID...).
func tag_ticker(reason: StringName) -> void:
	if _reason_tag(reason) != "":
		_ticker_reason = reason


func on_player_hurt(before_mult: float, after_mult: float) -> void:
	_hurt_shake = 1.0
	if before_mult - after_mult >= 0.1:
		_loss_text = "-x%.1f" % (before_mult - after_mult)
		_loss_age = 0.0


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.001)
	_time += real
	var target := float(Arcade.score)
	if _shown_score < target:
		var diff := target - _shown_score
		_shown_score = minf(target, _shown_score + maxf(diff * minf(1.0, real * 9.0), real * 120.0))
	else:
		_shown_score = target
	_shown_mult = lerpf(_shown_mult, Arcade.multiplier, minf(1.0, real * 12.0))
	_number_punch = maxf(0.0, _number_punch - real * 5.0)
	_badge_punch = maxf(0.0, _badge_punch - real * 4.0)
	_hurt_shake = maxf(0.0, _hurt_shake - real * 2.5)
	_ticker_age += real
	_loss_age += real
	queue_redraw()


func _draw() -> void:
	var shake := Vector2.ZERO
	if _hurt_shake > 0.0:
		shake = Vector2(sin(_time * 70.0), cos(_time * 53.0)) * 7.0 * _hurt_shake
	var panel := Rect2(Vector2(36, 8) + shake, Vector2(size.x - 36, 92))
	draw_style_box(_panel_box, panel)
	if _hurt_shake > 0.0:
		var red := _panel_box.duplicate() as StyleBoxFlat
		red.bg_color = Color(1, 0.15, 0.1, 0.45 * _hurt_shake)
		red.shadow_size = 0
		draw_style_box(red, panel)
	# Score: caption, number, best.
	var right := panel.end.x - 20.0
	var best := int(Arcade.records.get("high_score", 0))
	var beating := Arcade.record_at_start > 0 and Arcade.score > Arcade.record_at_start
	_text_right(BODY_FONT, Vector2(right, panel.position.y + 24), tr("SCORE"), 17, Color(1, 0.85, 0.45), 5)
	var num_scale := 1.0 + 0.16 * _number_punch
	var num_pos := Vector2(right, panel.position.y + 70)
	draw_set_transform(num_pos, 0.0, Vector2(num_scale, num_scale))
	var number_color := Color(1, 0.98, 0.92).lerp(Color(1, 0.86, 0.3), _number_punch)
	_text_right(TITLE_FONT, Vector2.ZERO, format_number(int(_shown_score)), 46, number_color, 10)
	draw_set_transform(Vector2.ZERO)
	var best_text := tr("NEW BEST!") if beating else tr("BEST %s") % format_number(best)
	var best_color := Color(1, 0.85, 0.25) if beating else Color(1, 1, 1, 0.6)
	if beating:
		best_color = best_color.lerp(Color.WHITE, 0.5 + 0.5 * sin(_time * 8.0))
	_text_right(BODY_FONT, Vector2(panel.end.x - 20.0, panel.end.y + 22), best_text, 17, best_color, 5)
	_draw_badge(BADGE_CENTER + shake)
	_draw_ticker(panel)


func _draw_badge(center: Vector2) -> void:
	var mult := _shown_mult
	var col := heat_color(mult)
	var hot := clampf((mult - 1.0) / 2.0, 0.0, 1.0)
	var pulse := 1.0 + 0.04 * hot * sin(_time * (6.0 + mult * 1.5))
	var scale := pulse + 0.3 * _badge_punch
	var wobble := 0.08 * hot * sin(_time * 3.1) - 0.15 * _badge_punch
	draw_set_transform(center, wobble, Vector2(scale, scale))
	# Spiky burst behind a hot multiplier.
	if mult >= 1.95:
		var spikes := PackedVector2Array()
		var n := 14
		var spin := _time * (0.6 + mult * 0.15)
		for i in n * 2:
			var r := BADGE_RADIUS * (1.42 if i % 2 == 0 else 1.05) * (1.0 + 0.06 * sin(_time * 9.0 + i))
			spikes.append(Vector2.RIGHT.rotated(spin + i * PI / n) * r)
		draw_colored_polygon(spikes, Color(col.lightened(0.15), 0.85))
		spikes.append(spikes[0])
		draw_polyline(spikes, INK, 4.0, true)
	draw_circle(Vector2.ZERO, BADGE_RADIUS + 4.0, INK)
	draw_circle(Vector2.ZERO, BADGE_RADIUS, col.darkened(0.25) if mult < 1.05 else col)
	draw_circle(Vector2(0, -6), BADGE_RADIUS * 0.82, Color(1, 1, 1, 0.14))
	# Hold ring: how long the multiplier keeps before it drains.
	var hold := Arcade.get_multiplier_hold()
	if hold > 0.0:
		draw_arc(Vector2.ZERO, BADGE_RADIUS - 5.0, -PI / 2.0, -PI / 2.0 + TAU * hold, 40, Color(1, 1, 1, 0.85), 5.0, true)
	elif mult > Arcade.get_multiplier_floor() + 0.05:
		# Draining: a blinking ring.
		var blink := 0.35 + 0.35 * sin(_time * 14.0)
		draw_arc(Vector2.ZERO, BADGE_RADIUS - 5.0, 0.0, TAU, 40, Color(1, 0.2, 0.15, blink), 5.0, true)
	var label := "x%.1f" % mult
	var size_px := 34 if label.length() <= 4 else 29
	var w := TITLE_FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var pos := Vector2(-w / 2.0, size_px * 0.36)
	draw_string_outline(TITLE_FONT, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 9, INK)
	draw_string(TITLE_FONT, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color.WHITE)
	draw_set_transform(Vector2.ZERO)
	# The loss when you got hurt drops away from the badge.
	if _loss_age < 1.0:
		var a := 1.0 - _loss_age
		var lp := center + Vector2(-26, BADGE_RADIUS + 26 + 40.0 * _loss_age)
		draw_string_outline(TITLE_FONT, lp, _loss_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 8, Color(INK, a))
		draw_string(TITLE_FONT, lp, _loss_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 0.35, 0.3, a))


func _draw_ticker(panel: Rect2) -> void:
	if _ticker_age > 1.3 or _ticker_points <= 0:
		return
	var a := clampf((1.3 - _ticker_age) / 0.4, 0.0, 1.0)
	var pop := 1.0 + 0.25 * maxf(0.0, 1.0 - _ticker_age * 6.0)
	var text := "+" + format_number(_ticker_points)
	var tag := _reason_tag(_ticker_reason)
	if tag != "":
		text += "  " + tag
	var pos := Vector2(panel.end.x - 20.0, panel.end.y + 52 + 10.0 * _ticker_age)
	draw_set_transform(pos, 0.0, Vector2(pop, pop))
	_text_right(TITLE_FONT, Vector2.ZERO, text, 26, Color(1, 0.88, 0.35, a), 8, a)
	draw_set_transform(Vector2.ZERO)


static func _reason_tag(reason: StringName) -> String:
	match reason:
		&"goal": return "GOAL"
		&"sweep": return "ALL GOALS"
		&"stars": return "NIGHT STARS"
		&"ko": return "KO"
		&"multi_ko": return "MULTI KO"
		&"raid": return "RAID"
		&"boss": return "BOSS"
		&"combo": return "COMBO"
		&"golden": return "GOLDEN"
		&"untouchable": return "UNTOUCHABLE"
	return ""


func _text_right(font: Font, pos: Vector2, text: String, size_px: int, color: Color, outline: int, alpha: float = 1.0) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var p := pos - Vector2(w, 0)
	draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, outline, Color(INK, alpha))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)
