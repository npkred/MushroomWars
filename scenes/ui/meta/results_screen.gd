class_name ResultsScreen
extends Control
## Game-over results: GAME OVER slams in (with a stamp from the neighbor: a feud
## line), then the run is tallied row by row with ticking numbers, the SCORE counts up,
## a NEW HIGH SCORE ribbon + confetti if you beat it, the medals you earned this
## run pop in, the LEGACY points it paid, and the buttons appear: PLAY AGAIN (last
## save), NEW GAME (the title's new-run panel), TITLE.
## Any key / click / pad button during the tally skips to the end.
## v0.9 RUN: the VICTORY variant ("victory": true): "HE MOVED OUT!", confetti at once,
## strikes, legacy points + the grudge level it unlocked, KEEP PLAYING (endless) / NEW
## RUN / TITLE.
##
## Built in code by MetaOverlay. `results` keys (all optional, tolerant):
##   score, high_score, new_high_score, level, day, nights_survived, kos,
##   best_combo, perks (int or Array of ids), fallback (true = built locally);
##   v0.9: victory, won_by ("final_night"/"strikes"), strikes, grudge, run_nights,
##   endless (lost after a win), legacy_points, legacy_total, legacy_breakdown,
##   grudge_unlocked (-1 = none), session_mode.

const MAIN_SCENE := "res://scenes/main/main.tscn"
const TITLE_SCENE := "res://scenes/ui/title_screen/title_screen.tscn"
## The neighbor's parting shot when your Town Hall falls (v0.9: feud lines, no memes).
const TAUNTS := ["GET OFF MY LAWN!", "SOD OFF!", "HOME WRECKED!", "MY LAWN NOW!", "BETTER LUCK NEXT HARVEST",
	"NICE TRY, NEIGHBOR", "SPLAT!"]
## Victory stamps by how you won.
const WIN_STAMPS := {"final_night": "FEUD WON!", "strikes": "3 STRIKES!"}
const WIN_REASONS := {
	"final_night": "You saw the dawn after the Final Night. He packed his bags!",
	"strikes": "You flattened his house on three different nights. He packed his bags!",
}
const ICONS := {
	"day": "res://assets/sprites/ui/medals/bronze_check.png",
	"nights_survived": "res://assets/sprites/ui/medals/silver_moon.png",
	"kos": "res://assets/sprites/ui/medals/silver_boom.png",
	"best_combo": "res://assets/sprites/ui/medals/gold_bolt.png",
	"level": "res://assets/sprites/ui/medals/gold_star.png",
	"perks": "res://assets/sprites/ui/medals/silver_cards.png",
	"score": "res://assets/sprites/ui/medals/gold_trophy.png",
	"strikes": "res://assets/sprites/ui/medals/silver_house.png",
}
const ROWS := [
	["day", "Day reached"],
	["nights_survived", "Nights survived"],
	["strikes", "Strikes"],
	["kos", "Knockouts"],
	["best_combo", "Best combo"],
	["level", "Level"],
	["perks", "Perks"],
]
## Rows the victory variant leaves out.
const VICTORY_HIDDEN_ROWS := ["day"]
const LOSS_TITLE_COLOR := Color(1, 0.3, 0.28)
const WIN_TITLE_COLOR := Color(1, 0.84, 0.25)

var results: Dictionary = {}
var reason: String = ""
var run_medals: Array = []
## True while the numbers are still counting (input skips it).
var tallying: bool = false

var _t: float = 0.0
var _rays_alpha: float = 0.0
var _dim: ColorRect
var _title: Label
var _reason_label: Label
var _stamp: Label
var _panel: PanelContainer
var _row_nodes: Array = []  # [HBox, value Label, key]
var _score_row: Control
var _score_label: Label
var _high_label: Label
var _ribbon: Control
var _high_box: PanelContainer
var _medal_box: HFlowContainer
var _medal_hint: Label
var _close_box: VBoxContainer
var _buttons: HBoxContainer
var _play_again: BouncyButton
var _tween: Tween
var _confetti: CPUParticles2D
## v0.9 RUN
var _keep_playing: BouncyButton
var _new_game: BouncyButton
var _legacy_box: PanelContainer
var _legacy_points: Label
var _legacy_lines: Label
var _grudge_ribbon: Label
var _victory: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _process(delta: float) -> void:
	_t += delta
	if _title:
		_title.rotation = sin(_t * 2.2) * 0.025
	if _ribbon and _ribbon.visible:
		_ribbon.position = _high_box.global_position - global_position + Vector2((_high_box.size.x - _ribbon.size.x) / 2.0, -46)
		_ribbon.rotation = -0.07 + sin(_t * 5.0) * 0.03
		var s := 1.0 + 0.04 * sin(_t * 8.0)
		_ribbon.scale = Vector2(s, s)
	queue_redraw()


## Shows the screen and starts the tally.
func show_results(data: Dictionary, game_over_reason: String, medals: Array) -> void:
	results = data
	reason = game_over_reason
	run_medals = medals
	show()
	_fill()
	_play_intro()


## Real results arrived after a fallback: use them (re-tally if still counting).
func update_results(data: Dictionary) -> void:
	results = data
	_fill()
	if tallying:
		_play_intro()
	else:
		_finish_values()


static func read_int(data: Dictionary, key: String) -> int:
	var v: Variant = data.get(key, 0)
	match typeof(v):
		TYPE_INT, TYPE_FLOAT:
			return int(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return int(String(v)) if String(v).is_valid_int() else 0
		TYPE_ARRAY:
			return (v as Array).size()
		TYPE_BOOL:
			return 1 if v else 0
	return 0


func _input(event: InputEvent) -> void:
	if not visible or not tallying:
		return
	var skip: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed)
	if skip:
		finish_now()
		get_viewport().set_input_as_handled()


# --- Build ------------------------------------------------------------------------

func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.03, 0.01, 0.02, 0.0)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	# Confetti falls behind the panel (in front of the dimmed game).
	_confetti = _make_confetti()
	add_child(_confetti)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)

	var title_holder := Control.new()
	title_holder.custom_minimum_size = Vector2(1200, 150)
	title_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title_holder)
	_title = MetaStyle.label("GAME OVER", 136, LOSS_TITLE_COLOR, true, 26)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	_title.add_theme_constant_override("shadow_offset_y", 10)
	_title.size = Vector2(1200, 160)
	_title.pivot_offset = Vector2(600, 90)
	title_holder.add_child(_title)
	_stamp = MetaStyle.label(TAUNTS[0], 46, Color(0.55, 0.75, 1.0), true, 12)
	_stamp.position = Vector2(930, 100)
	_stamp.rotation = -0.22
	_stamp.pivot_offset = Vector2(100, 30)
	title_holder.add_child(_stamp)

	_reason_label = MetaStyle.label("", 28, MetaStyle.CREAM, false, 7)
	_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reason_label.custom_minimum_size = Vector2(1200, 40)
	column.add_child(_reason_label)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(Color(0.05, 0.03, 0.02), Color(0.14, 0.1, 0.08, 0.97), 28, 6))
	_panel.custom_minimum_size = Vector2(1240, 0)
	column.add_child(_panel)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 34)
	_panel.add_child(hbox)

	var rows := VBoxContainer.new()
	rows.custom_minimum_size = Vector2(640, 0)
	rows.add_theme_constant_override("separation", 4)
	hbox.add_child(rows)
	for row in ROWS:
		if row[0] == "perks" and not GameConfig.PERK_CARDS:
			continue
		var made := _make_row(row[0], row[1], 32, MetaStyle.CREAM)
		rows.add_child(made[0])
		_row_nodes.append([made[0], made[1], row[0]])
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 10)
	rows.add_child(sep)
	var score_made := _make_row("score", "SCORE", 54, MetaStyle.GOLD, true)
	_score_row = score_made[0]
	_score_label = score_made[1]
	rows.add_child(_score_row)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(500, 0)
	right.add_theme_constant_override("separation", 12)
	hbox.add_child(right)
	# v0.9 RUN: the high score and the legacy points side by side.
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	right.add_child(top_row)
	var high_box := PanelContainer.new()
	_high_box = high_box
	high_box.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.GOLD.darkened(0.2), Color(0.22, 0.14, 0.06, 0.95), 20, 4))
	high_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(high_box)
	var high_v := VBoxContainer.new()
	high_v.add_theme_constant_override("separation", 0)
	high_box.add_child(high_v)
	var hl := MetaStyle.label("HIGH SCORE", 26, MetaStyle.GOLD, true, 7)
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	high_v.add_child(hl)
	_high_label = MetaStyle.label("0", 50, Color.WHITE, true, 10)
	_high_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	high_v.add_child(_high_label)
	_build_legacy_box(top_row)

	var medals_title := MetaStyle.label("MEDALS THIS RUN", 26, MetaStyle.CREAM, true, 7)
	right.add_child(medals_title)
	_medal_box = HFlowContainer.new()
	_medal_box.add_theme_constant_override("h_separation", 6)
	_medal_box.add_theme_constant_override("v_separation", 6)
	_medal_box.custom_minimum_size = Vector2(500, 76)
	right.add_child(_medal_box)
	_medal_hint = MetaStyle.label("", 22, Color(1, 0.94, 0.84, 0.75), false, 5)
	_medal_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_medal_hint.custom_minimum_size = Vector2(500, 0)
	right.add_child(_medal_hint)
	_close_box = VBoxContainer.new()
	_close_box.add_theme_constant_override("separation", 4)
	right.add_child(_close_box)


	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 26)
	column.add_child(_buttons)
	# v0.9 RUN: the victory's first button (hidden after a loss).
	_keep_playing = MetaStyle.make_button("KEEP PLAYING", MetaStyle.GREEN, 42, Vector2(440, 104))
	MetaStyle.style_button(_keep_playing, MetaStyle.GREEN, 42, 22, 16)
	_keep_playing.breathe = true
	_keep_playing.name = "KeepPlayingButton"
	_keep_playing.subtitle = "Endless nights, same village"
	_keep_playing.pressed.connect(_on_keep_playing)
	_buttons.add_child(_keep_playing)
	_play_again = MetaStyle.make_button("PLAY AGAIN", MetaStyle.GREEN, 46, Vector2(420, 104))
	MetaStyle.style_button(_play_again, MetaStyle.GREEN, 46, 22, 16)
	_play_again.breathe = true
	_play_again.name = "PlayAgainButton"
	_play_again.pressed.connect(_on_play_again)
	_buttons.add_child(_play_again)
	_new_game = MetaStyle.make_button("NEW GAME", MetaStyle.YELLOW, 34, Vector2(280, 88))
	_new_game.name = "NewGameButton"
	_new_game.pressed.connect(_on_new_game)
	_buttons.add_child(_new_game)
	var title := MetaStyle.make_button("TITLE", MetaStyle.RED, 34, Vector2(220, 88))
	title.name = "TitleButton"
	title.pressed.connect(_on_title)
	_buttons.add_child(title)

	# NEW HIGH SCORE ribbon: floats over the high score box (outside the containers).
	_ribbon = _make_ribbon()
	add_child(_ribbon)


## v0.9 RUN: what the run paid in legacy points (+ the grudge level a win unlocked).
func _build_legacy_box(parent: Control) -> void:
	_legacy_box = PanelContainer.new()
	_legacy_box.name = "LegacyBox"
	var sb := MetaStyle.panel_box(MetaStyle.PURPLE.darkened(0.25), Color(0.16, 0.08, 0.22, 0.95), 20, 4)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	_legacy_box.add_theme_stylebox_override("panel", sb)
	_legacy_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legacy_box.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(_legacy_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_legacy_box.add_child(v)
	_legacy_points = MetaStyle.label("+0", 44, Color(0.86, 0.7, 1.0), true, 10)
	_legacy_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_legacy_points)
	var cap := MetaStyle.label("LEGACY POINTS", 20, Color(0.86, 0.7, 1.0), true, 6)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cap)
	_legacy_lines = MetaStyle.label("", 17, MetaStyle.CREAM, false, 5)
	_legacy_lines.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_legacy_lines)
	_grudge_ribbon = MetaStyle.label("", 19, MetaStyle.GOLD, true, 6)
	_grudge_ribbon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_grudge_ribbon)


func _make_row(key: String, text: String, font_size: int, color: Color, big: bool = false) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size = Vector2(0, 76 if big else 50)
	var icon_path: String = ICONS.get(key, "")
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(68, 68) if big else Vector2(46, 46)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if icon_path != "" and ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)
	row.add_child(icon)
	var name_label := MetaStyle.label(text, font_size, color, big, -1)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)
	var value := MetaStyle.label("0", font_size + (6 if big else 4), Color.WHITE if not big else MetaStyle.GOLD, true, -1)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.custom_minimum_size = Vector2(220, 0)
	value.pivot_offset = Vector2(220, 30)
	row.add_child(value)
	return [row, value]


func _make_ribbon() -> Control:
	var ribbon := Control.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.custom_minimum_size = Vector2(0, 0)
	ribbon.size = Vector2(440, 70)
	ribbon.pivot_offset = Vector2(220, 35)
	ribbon.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, ribbon.size)
		var tails := PackedVector2Array([Vector2(-26, 12), Vector2(20, 12), Vector2(20, 64), Vector2(-26, 64), Vector2(-8, 38)])
		ribbon.draw_colored_polygon(tails, Color(0.7, 0.08, 0.1))
		var tails_r := PackedVector2Array([Vector2(r.size.x + 26, 12), Vector2(r.size.x - 20, 12), Vector2(r.size.x - 20, 64), Vector2(r.size.x + 26, 64), Vector2(r.size.x + 8, 38)])
		ribbon.draw_colored_polygon(tails_r, Color(0.7, 0.08, 0.1))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.95, 0.16, 0.18)
		sb.border_color = MetaStyle.INK
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(10)
		sb.anti_aliasing = true
		ribbon.draw_style_box(sb, r)
		var fs := 40
		var text := ribbon.tr("NEW HIGH SCORE!")
		var w := MetaStyle.TITLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2((r.size.x - w) / 2.0, r.size.y / 2.0 + fs * 0.36)
		ribbon.draw_string_outline(MetaStyle.TITLE_FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, MetaStyle.INK)
		ribbon.draw_string(MetaStyle.TITLE_FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.5)))
	ribbon.hide()
	return ribbon


func _make_confetti() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = Fx.TEX_PETAL
	p.amount = 140
	p.lifetime = 3.2
	p.one_shot = true
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(900, 10)
	p.position = Vector2(960, -20)
	p.direction = Vector2(0, 1)
	p.spread = 30.0
	p.gravity = Vector2(0, 260)
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 380.0
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.1
	var hues := Gradient.new()
	hues.colors = PackedColorArray([Color(1, 0.3, 0.3), Color(1, 0.85, 0.2), Color(0.4, 0.9, 0.4), Color(0.35, 0.6, 1), Color(0.9, 0.45, 1)])
	hues.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	p.color_initial_ramp = hues
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	p.color_ramp = fade
	p.emitting = false
	return p


# --- Fill + animate -----------------------------------------------------------------

func _fill() -> void:
	_victory = bool(results.get("victory", false))
	_reason_label.text = reason
	var save := SaveManager.peek_save()
	_play_again.subtitle = (tr("Retry from day %d") % int(save.day)) if not save.is_empty() else "Fresh start"
	_stamp.text = TAUNTS[absi(read_int(results, "day")) % TAUNTS.size()]
	_fill_run()
	_high_label.text = MetaStyle.thousands(read_int(results, "high_score"))
	for child in _medal_box.get_children():
		child.queue_free()
	for id in run_medals:
		var badge := MedalBadge.new()
		badge.custom_minimum_size = Vector2(72, 72)
		badge.pivot_offset = Vector2(36, 36)
		badge.setup(MedalCatalog.get_medal(id), false)
		badge.tooltip_text = String(MedalCatalog.get_medal(id).get("name", id))
		badge.mouse_filter = Control.MOUSE_FILTER_PASS
		_medal_box.add_child(badge)
	var count_text := tr("Medals: %d / %d") % [Medals.get_unlocked_count(), MedalCatalog.size()]
	_medal_hint.text = (count_text if not run_medals.is_empty() else "None this time. Next run!   " + count_text)
	_fill_so_close()


## v0.9 RUN: victory or loss look, the strikes row, the legacy box, the buttons.
func _fill_run() -> void:
	var won_by := String(results.get("won_by", "final_night"))
	var grudge := read_int(results, "grudge")
	if _victory:
		_title.text = "HE MOVED OUT!"
		_title.add_theme_font_size_override("font_size", 116)
		_title.add_theme_color_override("font_color", WIN_TITLE_COLOR)
		_stamp.text = WIN_STAMPS.get(won_by, "FEUD WON!")
		_stamp.add_theme_color_override("font_color", Color(0.55, 1.0, 0.5))
		var text: String = tr(WIN_REASONS.get(won_by, WIN_REASONS.final_night))
		if grudge > 0:
			text += tr("  (Grudge %d)") % grudge
		_reason_label.text = text if reason == "" else reason
	else:
		_title.text = "GAME OVER"
		_title.add_theme_font_size_override("font_size", 136)
		_title.add_theme_color_override("font_color", LOSS_TITLE_COLOR)
		_stamp.add_theme_color_override("font_color", Color(0.55, 0.75, 1.0))
		if bool(results.get("endless", false)):
			_reason_label.text = (reason + "  " if reason != "" else "") + "(Endless: the feud was already won.)"
	for row in _row_nodes:
		var key: String = row[2]
		var shown := true
		if _victory and key in VICTORY_HIDDEN_ROWS:
			shown = false
		elif key == "strikes" and not results.has("strikes"):
			shown = false
		(row[0] as Control).visible = shown
	# Legacy points this run paid (none in a fallback without a payout).
	var pts := read_int(results, "legacy_points")
	var unlocked := read_int(results, "grudge_unlocked") if results.has("grudge_unlocked") else -1
	_legacy_box.visible = pts > 0 or unlocked > 0
	_legacy_points.text = "+%s" % MetaStyle.thousands(pts)
	# The breakdown (nights, KOs, strikes, win...) as the box's tooltip.
	var lines: PackedStringArray = []
	var breakdown: Variant = results.get("legacy_breakdown", [])
	if breakdown is Array:
		for part in breakdown:
			if part is Array and (part as Array).size() >= 2:
				lines.append("%s  +%d" % [str(part[0]), int(part[1])])
	_legacy_box.tooltip_text = "\n".join(lines)
	_legacy_lines.text = (tr("Total to spend: %s") % MetaStyle.thousands(read_int(results, "legacy_total"))) \
		if results.has("legacy_total") else ""
	_grudge_ribbon.visible = unlocked > 0
	_grudge_ribbon.text = tr("GRUDGE %d UNLOCKED!") % unlocked
	# The victory needs the room for its medals; "so close" is the loss's hook.
	_close_box.visible = not _victory
	# Buttons: KEEP PLAYING / NEW RUN / TITLE after a win.
	_keep_playing.visible = _victory
	_play_again.visible = not _victory
	_new_game.text = "NEW RUN" if _victory else "NEW GAME"
	_new_game.subtitle = "Pick a grudge"


## The medals you almost have: the "one more game" hook.
func _fill_so_close() -> void:
	for child in _close_box.get_children():
		child.queue_free()
	var closest := Medals.get_closest(2)
	if closest.is_empty():
		return
	_close_box.add_child(MetaStyle.label("SO CLOSE!", 24, Color(1, 0.55, 0.85), true, 7))
	for id in closest:
		var medal := MedalCatalog.get_medal(id)
		var p := Medals.get_progress(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var badge := MedalBadge.new()
		badge.custom_minimum_size = Vector2(48, 48)
		badge.setup(medal, true)
		row.add_child(badge)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		var nl := MetaStyle.label("%s  -  %s" % [tr(medal.name), tr(medal.desc)], 18, MetaStyle.CREAM, false, 5)
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nl.custom_minimum_size = Vector2(300, 0)
		v.add_child(nl)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 14)
		bar.max_value = p.y
		bar.value = p.x
		bar.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = MedalCatalog.tier_color(medal.tier)
		fill.set_corner_radius_all(6)
		bar.add_theme_stylebox_override("fill", fill)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.5)
		bg.set_corner_radius_all(6)
		bar.add_theme_stylebox_override("background", bg)
		v.add_child(bar)
		row.add_child(MetaStyle.label("%s/%s" % [MetaStyle.thousands(p.x), MetaStyle.thousands(p.y)], 20, Color.WHITE, true, 5))
		_close_box.add_child(row)


func _play_intro() -> void:
	if _tween:
		_tween.kill()
	tallying = true
	_ribbon.hide()
	_buttons.modulate.a = 0.0
	_buttons.visible = true
	for b in _buttons.get_children():
		(b as Control).focus_mode = Control.FOCUS_NONE
	for row in _row_nodes:
		row[0].modulate.a = 0.0
		row[1].text = "0"
	_score_row.modulate.a = 0.0
	_score_label.text = "0"
	for badge in _medal_box.get_children():
		badge.scale = Vector2.ZERO
	_title.scale = Vector2(3, 3)
	_title.modulate.a = 0.0
	_stamp.modulate.a = 0.0
	_stamp.scale = Vector2(3, 3)
	_panel.modulate.a = 0.0
	_reason_label.modulate.a = 0.0
	_legacy_box.modulate.a = 0.0

	_tween = create_tween()
	_tween.tween_property(_dim, "color:a", 0.74, 0.35)
	_tween.parallel().tween_property(self, "_rays_alpha", 1.0, 0.8)
	_tween.parallel().tween_property(_title, "modulate:a", 1.0, 0.12)
	_tween.parallel().tween_property(_title, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_reason_label, "modulate:a", 1.0, 0.25)
	_tween.tween_property(_stamp, "modulate:a", 1.0, 0.05)
	_tween.parallel().tween_property(_stamp, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	_tween.tween_callback(func() -> void: Audio.play(&"hit", 0.0, 0.7))
	if _victory:
		_tween.tween_callback(_victory_burst)
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.25)
	for i in _row_nodes.size():
		var row: Array = _row_nodes[i]
		if not (row[0] as Control).visible:
			continue
		var target := read_int(results, row[2])
		_tween.tween_property(row[0], "modulate:a", 1.0, 0.12)
		_tween.tween_method(_count.bind(row[1], target), 0.0, 1.0, 0.18 + minf(0.5, target * 0.03))
		_tween.tween_callback(_bump.bind(row[1]))
		# Each finished row "stamps" a little higher.
		_tween.tween_callback(Audio.play.bind(&"tally", 0.0, 1.0 + i * 0.05, 0.0))
	_tween.tween_property(_score_row, "modulate:a", 1.0, 0.15)
	_tween.tween_method(_count.bind(_score_label, read_int(results, "score")), 0.0, 1.0, 1.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_tween.tween_callback(_bump.bind(_score_label))
	_tween.tween_callback(_maybe_high_score)
	for badge in _medal_box.get_children():
		_tween.tween_property(badge, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_callback(func() -> void: Audio.play(&"star", 0.0, 1.2))
	if _legacy_box.visible:
		_tween.tween_property(_legacy_box, "modulate:a", 1.0, 0.2)
		_tween.tween_callback(_bump.bind(_legacy_points))
		_tween.tween_callback(func() -> void: Audio.play(&"highscore", -4.0))
	_tween.tween_callback(_show_buttons)


func _count(progress: float, label: Label, target: int) -> void:
	var value := roundi(target * progress)
	var text := MetaStyle.thousands(value)
	if label.text != text:
		label.text = text
		Audio.play(&"coin", -9.0, 0.9 + progress * 0.6, 0.0)


func _bump(label: Label) -> void:
	label.pivot_offset = Vector2(label.size.x, label.size.y / 2.0)
	var tw := create_tween()
	tw.tween_property(label, "scale", Vector2(1.35, 1.35), 0.07)
	tw.tween_property(label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _maybe_high_score() -> void:
	if not bool(results.get("new_high_score", false)):
		return
	_ribbon.show()
	_ribbon.scale = Vector2(3, 3)
	var tw := create_tween()
	tw.tween_property(_ribbon, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_rain_confetti()
	Audio.play(&"sweep")
	Fx.shake(0.3)


func _rain_confetti() -> void:
	_confetti.position = Vector2(get_viewport_rect().size.x / 2.0, -20)
	_confetti.emission_rect_extents = Vector2(get_viewport_rect().size.x / 2.0, 10)
	_confetti.restart()
	_confetti.emitting = true


## v0.9 RUN: the victory rains confetti right away.
func _victory_burst() -> void:
	_rain_confetti()
	Audio.play(&"sweep")


func _show_buttons() -> void:
	tallying = false
	var tw := create_tween()
	tw.tween_property(_buttons, "modulate:a", 1.0, 0.2)
	for b in _buttons.get_children():
		(b as Control).focus_mode = Control.FOCUS_ALL
	if _victory:
		_keep_playing.grab_focus()
	else:
		_play_again.grab_focus()


## Skip the tally: everything at its final value.
func finish_now() -> void:
	if _tween:
		_tween.kill()
	_dim.color.a = 0.74
	_rays_alpha = 1.0
	for node: CanvasItem in [_title, _reason_label, _stamp, _panel, _score_row, _legacy_box]:
		node.modulate.a = 1.0
	_title.scale = Vector2.ONE
	_stamp.scale = Vector2.ONE
	_finish_values()
	_maybe_high_score()
	_show_buttons()


func _finish_values() -> void:
	for row in _row_nodes:
		row[0].modulate.a = 1.0
		row[1].text = MetaStyle.thousands(read_int(results, row[2]))
	_legacy_box.modulate.a = 1.0
	_score_label.text = MetaStyle.thousands(read_int(results, "score"))
	for badge in _medal_box.get_children():
		badge.scale = Vector2.ONE


func _draw() -> void:
	if _rays_alpha <= 0.0:
		return
	# Slowly turning sunburst behind everything (Miniclip results vibe).
	var c := Vector2(size.x / 2.0, size.y * 0.38)
	var r := size.length()
	var n := 18
	for i in n:
		var a0 := _t * 0.12 + TAU * i / n
		var a1 := a0 + TAU / n * 0.5
		var pts := PackedVector2Array([c, c + Vector2.from_angle(a0) * r, c + Vector2.from_angle(a1) * r])
		draw_colored_polygon(pts, Color(1, 0.55, 0.3, 0.06 * _rays_alpha))


# --- Buttons -----------------------------------------------------------------------

func _on_play_again() -> void:
	get_tree().paused = false
	TimeManager.reset()
	if SaveManager.has_save() and SaveManager.load_game():
		get_tree().change_scene_to_file(MAIN_SCENE)
	else:
		_restart_fresh()


## No save to retry from: a fresh run with the same grudge level and legacy bonuses.
func _restart_fresh() -> void:
	GameState.prepare_run(GameState.run_grudge, Legacy.get_run_unlocks())
	GameState.reset()
	Progress.reset()
	Arcade.reset()
	TimeManager.reset()
	SaveManager.clear_pending()
	get_tree().change_scene_to_file(MAIN_SCENE)


## v0.9 RUN: NEW GAME / NEW RUN goes to the title's new-run panel (grudge, mode, bonuses).
func _on_new_game() -> void:
	get_tree().paused = false
	if _victory:
		SaveManager.save_game()
	Legacy.open_new_run_panel = true
	TimeManager.stop()
	get_tree().change_scene_to_file(TITLE_SCENE)


func _on_title() -> void:
	get_tree().paused = false
	if _victory:
		# The won run stays CONTINUE-able (as an endless run).
		GameState.start_endless()
		SaveManager.save_game()
	TimeManager.stop()
	get_tree().change_scene_to_file(TITLE_SCENE)


## v0.9 RUN: the feud is won, the game goes on (endless): more nights, the badge says
## ENDLESS, a later game over shows the normal results again.
func _on_keep_playing() -> void:
	GameState.start_endless()
	get_tree().paused = false
	SaveManager.save_game()
	hide()
	_confetti.emitting = false
