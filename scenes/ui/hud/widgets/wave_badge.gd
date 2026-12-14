class_name WaveBadge
extends Control
## Night wave indicator under the day clock: "WAVE 2 / 3", one pip per wave and a
## bar of raiders left. Flashes on "WAVE CLEARED!" / "ALL WAVES CLEARED!" and hides by day.

const HOLD_SEC := 4.0

var wave: int = 0
var total: int = 0
var enemies: int = 0
var left: int = 0
var cleared: int = 0
## "" or a flash text ("WAVE CLEARED!") shown for a moment.
var flash_text: String = ""

var _t: float = 0.0
var _pop: float = 0.0
var _flash: float = 0.0
var _hide_in: float = -1.0
var _shown: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.wave_started.connect(_on_wave_started)
	Events.wave_cleared.connect(_on_wave_cleared)
	Events.all_waves_cleared.connect(_on_all_cleared)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.day_started.connect(func(_d: int) -> void: reset())
	reset()


func reset() -> void:
	wave = 0
	total = 0
	enemies = 0
	left = 0
	cleared = 0
	flash_text = ""
	_hide_in = -1.0
	visible = false


func is_active() -> bool:
	return visible and wave > 0


func _on_wave_started(p_wave: int, p_total: int, enemy_count: int) -> void:
	wave = p_wave
	total = maxi(p_total, p_wave)
	cleared = p_wave - 1
	enemies = maxi(0, enemy_count)
	left = enemies
	flash_text = ""
	_hide_in = -1.0
	_pop = 1.0
	_shown = 0.0
	visible = true


func _on_wave_cleared(p_wave: int, p_total: int) -> void:
	wave = p_wave
	total = maxi(p_total, p_wave)
	cleared = p_wave
	left = 0
	_flash_now(tr("WAVE %d CLEARED!") % p_wave)
	visible = true


func _on_all_cleared(_night: int, bonus: int) -> void:
	cleared = total
	left = 0
	_flash_now("ALL WAVES CLEARED!" + ("  +%d" % bonus if bonus > 0 else ""))
	_hide_in = HOLD_SEC
	visible = true


func _on_enemy_knocked_out(_enemy: Node, _pos: Vector2, kind: StringName) -> void:
	if wave > 0 and left > 0 and kind == &"raider":
		left -= 1
		_pop = maxf(_pop, 0.35)


func _flash_now(text: String) -> void:
	flash_text = text
	_flash = 1.0
	_pop = 1.0


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_shown += delta
	_pop = maxf(0.0, _pop - delta * 2.5)
	_flash = maxf(0.0, _flash - delta * 0.4)
	if _flash <= 0.0 and flash_text != "" and _hide_in < 0.0:
		flash_text = ""
	if _hide_in >= 0.0:
		_hide_in -= delta
		if _hide_in < 0.0:
			reset()
			return
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var drop := minf(1.0, _shown * 5.0)
	var sc := 1.0 + 0.12 * sin(_pop * PI)
	draw_set_transform(Vector2(w / 2.0, h / 2.0 - (1.0 - drop) * 30.0), 0.0, Vector2(sc, sc))
	var r := Rect2(Vector2(-w / 2.0, -h / 2.0), Vector2(w, h))
	var red := Color(0.85, 0.2, 0.18)
	var gold := UiKit.GOLD
	var done := flash_text != ""
	draw_style_box(UiKit.box(Color(0, 0, 0, 0.35), 18), Rect2(r.position + Vector2(0, 5), r.size))
	draw_style_box(UiKit.box(Color(0.16, 0.08, 0.08, 0.92) if not done else Color(0.12, 0.2, 0.08, 0.95), 18,
			(red if not done else Color(0.5, 1, 0.4)).lerp(Color.WHITE, 0.4 * _flash), 4), r)
	if done:
		var fs := UiKit.fit_size(UiKit.TITLE_FONT, flash_text, 30, w - 30, 16)
		UiKit.text(self, UiKit.TITLE_FONT, Vector2(r.position.x, 12), flash_text, fs, UiKit.OK.lerp(gold, 0.5 + 0.5 * sin(_t * 8.0)), 8, HORIZONTAL_ALIGNMENT_CENTER, w)
	else:
		# Skull-ish swords icon + "WAVE n / m".
		draw_texture_rect(UiKit.SWORDS, Rect2(Vector2(r.position.x + 8, -h / 2.0 + 6), Vector2(h - 12, h - 12)), false)
		UiKit.text(self, UiKit.TITLE_FONT, Vector2(r.position.x + h, -6), tr("WAVE %d / %d") % [wave, total], 28, Color.WHITE, 8)
		# Pips per wave.
		var px := r.end.x - 16.0 - (total - 1) * 22.0
		for i in total:
			var c := Vector2(px + i * 22.0, -15)
			draw_circle(c, 9.0, UiKit.INK)
			var col := gold if i < cleared else (red.lightened(0.2) if i == wave - 1 else Color(1, 1, 1, 0.15))
			var rad := 7.0 + (1.5 * sin(_t * 6.0) if i == wave - 1 else 0.0)
			draw_circle(c, rad, col)
		# Raiders left.
		var bar := Rect2(Vector2(r.position.x + h, 4), Vector2(w - h - 16, 20))
		UiKit.draw_bar(self, bar, float(left) / maxf(1.0, enemies), red.lightened(0.15))
		var txt := (tr("%d RAIDER LEFT") if left == 1 else tr("%d RAIDERS LEFT")) % left
		UiKit.text(self, UiKit.TITLE_FONT, bar.position + Vector2(0, 16), txt, 16, Color.WHITE, 5, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
