class_name NewRunPanel
extends Control
## v0.9 RUN: the NEW RUN panel (title screen: PLAY / NEW GAME without a save, NEW GAME
## with one, and the results screen's NEW RUN). Pick:
##   * the GRUDGE level (0..Legacy.grudge_unlocked; each level adds one cumulative
##     modifier, GameConfig.GRUDGE_LEVELS),
##   * the PLAYERS: SOLO / CO-OP / VERSUS (GameState.set_session_mode(); VS handles the
##     joining in game),
## and see the legacy bonuses this run starts with. START hands the setup to GameState
## (prepare_run(), used by the next reset()) and emits `started`: the title screen then
## starts the new game. BACK / Esc / B closes it (`closed`).
## Keyboard + gamepad: focus starts on START, arrows move between the buttons.

signal started
signal closed

const MODES: Array[StringName] = [&"solo", &"coop", &"versus"]
const MODE_TEXT := {
	&"solo": ["SOLO", "Just you"],
	&"coop": ["CO-OP", "2 red shrooms"],
	&"versus": ["VERSUS", "P2 = neighbor"],
}
const PANEL_WIDTH := 1320.0

## What START will use (tests set these directly too).
var grudge: int = 0
var mode: StringName = &"solo"

var _t: float = 0.0
var _start: BouncyButton
var _back: BouncyButton
var _minus: BouncyButton
var _plus: BouncyButton
var _grudge_value: Label
var _grudge_name: Label
var _grudge_list: Label
var _grudge_next: Label
var _mode_buttons: Dictionary = {}
var _bonus_box: HFlowContainer
var _done: bool = false


static func create() -> NewRunPanel:
	var panel := NewRunPanel.new()
	panel.name = "NewRunPanel"
	return panel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	grudge = clampi(Legacy.last_grudge, 0, Legacy.grudge_unlocked)
	mode = GameState.session_mode if GameState.session_mode in MODES else &"solo"
	_build()
	_refresh()
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	_start.grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	if _done:
		return
	_done = true
	UiKit.cue(&"ui_close")
	closed.emit()
	queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.05, 0.9))
	var c := Vector2(size.x / 2.0, -160)
	for i in 16:
		var a0 := _t * 0.05 + TAU * i / 16.0
		var pts := PackedVector2Array([c, c + Vector2.from_angle(a0) * 2600.0, c + Vector2.from_angle(a0 + TAU / 32.0) * 2600.0])
		draw_colored_polygon(pts, Color(1, 0.45, 0.3, 0.035))


# --- Choices ---------------------------------------------------------------------------

func set_grudge(level: int) -> void:
	var clamped := clampi(level, 0, Legacy.grudge_unlocked)
	if clamped == grudge:
		if level != grudge:
			UiKit.cue(&"ui_deny")
		return
	grudge = clamped
	UiKit.cue(&"ui_tab")
	_refresh()
	_bump(_grudge_value)


func set_mode(new_mode: StringName) -> void:
	if not new_mode in MODES:
		return
	if new_mode != mode:
		UiKit.cue(&"ui_tab")
	mode = new_mode
	_refresh()


## Hands the setup to GameState (and remembers the grudge) and tells the title to go.
func start() -> void:
	if _done:
		return
	_done = true
	Legacy.remember_grudge(grudge)
	GameState.set_session_mode(mode)
	GameState.prepare_run(grudge, Legacy.get_run_unlocks())
	UiKit.cue(&"ui_buy")
	started.emit()
	queue_free()


# --- Build ---------------------------------------------------------------------------------

func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.GOLD.darkened(0.35), Color(0.14, 0.1, 0.08, 0.98), 28, 6))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var title := MetaStyle.label("NEW RUN", 72, MetaStyle.GOLD, true, 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var goal := MetaStyle.label(tr("Survive %d nights (the last one is the FINAL NIGHT) or flatten his house on %d different nights.") \
		% [GameConfig.RUN_NIGHTS, GameConfig.RUN_STRIKES_TO_WIN], 24, MetaStyle.CREAM, false, 6)
	goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal.custom_minimum_size = Vector2(PANEL_WIDTH - 80, 0)
	column.add_child(goal)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 30)
	column.add_child(body)
	body.add_child(_build_grudge())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	right.custom_minimum_size = Vector2(560, 0)
	body.add_child(right)
	right.add_child(_build_modes())
	right.add_child(_build_bonuses())

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 30)
	column.add_child(buttons)
	_back = MetaStyle.make_button("BACK", MetaStyle.RED, 36, Vector2(240, 88))
	_back.name = "BackButton"
	_back.pressed.connect(close)
	buttons.add_child(_back)
	_start = MetaStyle.make_button("START", MetaStyle.GREEN, 54, Vector2(420, 110))
	MetaStyle.style_button(_start, MetaStyle.GREEN, 54, 22, 18)
	_start.name = "StartButton"
	_start.breathe = true
	_start.pressed.connect(start)
	buttons.add_child(_start)


func _section(text: String, color: Color) -> Label:
	return MetaStyle.label(text, 30, color, true, 8)


func _build_grudge() -> Control:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(640, 520)
	box.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.RED.darkened(0.4), Color(0.2, 0.07, 0.06, 0.92), 20, 4))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	v.add_child(_section("GRUDGE LEVEL", Color(1, 0.55, 0.45)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	v.add_child(row)
	_minus = MetaStyle.make_button("-", MetaStyle.WOOD.lightened(0.15), 54, Vector2(96, 90))
	_minus.name = "GrudgeDown"
	_minus.pressed.connect(func() -> void: set_grudge(grudge - 1))
	row.add_child(_minus)
	_grudge_value = MetaStyle.label("0", 84, Color.WHITE, true, 14)
	_grudge_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_grudge_value.custom_minimum_size = Vector2(170, 0)
	row.add_child(_grudge_value)
	_plus = MetaStyle.make_button("+", MetaStyle.WOOD.lightened(0.15), 54, Vector2(96, 90))
	_plus.name = "GrudgeUp"
	_plus.pressed.connect(func() -> void: set_grudge(grudge + 1))
	row.add_child(_plus)
	_grudge_name = MetaStyle.label("", 30, MetaStyle.GOLD, true, 8)
	_grudge_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_grudge_name)
	_grudge_list = MetaStyle.label("", 21, MetaStyle.CREAM, false, 5)
	_grudge_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_grudge_list.custom_minimum_size = Vector2(580, 0)
	_grudge_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_grudge_list)
	_grudge_next = MetaStyle.label("", 20, Color(1, 0.94, 0.84, 0.7), false, 5)
	_grudge_next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_grudge_next.custom_minimum_size = Vector2(580, 0)
	v.add_child(_grudge_next)
	return box


func _build_modes() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.add_child(_section("PLAYERS", Color(0.6, 0.8, 1.0)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	for m in MODES:
		var b := MetaStyle.make_button(MODE_TEXT[m][0], MetaStyle.WOOD, 32, Vector2(178, 106))
		MetaStyle.style_button(b, MetaStyle.WOOD, 32, 18, 22)
		b.name = "Mode_%s" % m
		b.subtitle = MODE_TEXT[m][1]
		b.pressed.connect(set_mode.bind(m))
		row.add_child(b)
		_mode_buttons[m] = b
	var hint := MetaStyle.label("Player 2 joins in game with a second pad (or the keyboard).", 18, Color(1, 0.94, 0.84, 0.7), false, 5)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(560, 0)
	v.add_child(hint)
	return v


func _build_bonuses() -> Control:
	var box := PanelContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.PURPLE.darkened(0.3), Color(0.15, 0.08, 0.2, 0.92), 20, 4))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	box.add_child(v)
	v.add_child(_section("LEGACY BONUSES", Color(0.86, 0.7, 1.0)))
	_bonus_box = HFlowContainer.new()
	_bonus_box.add_theme_constant_override("h_separation", 8)
	_bonus_box.add_theme_constant_override("v_separation", 6)
	_bonus_box.custom_minimum_size = Vector2(540, 0)
	v.add_child(_bonus_box)
	var ids: Array[StringName] = Legacy.get_run_unlocks()
	ids.append_array(Legacy.get_active_cosmetics())
	if ids.is_empty():
		var none := MetaStyle.label("None yet. Every run pays legacy points: spend them on the LEGACY screen.", 20, MetaStyle.CREAM, false, 5)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.custom_minimum_size = Vector2(540, 0)
		v.add_child(none)
	for id in ids:
		_bonus_box.add_child(_bonus_chip(GameState.get_legacy_unlock(id)))
	return box


func _bonus_chip(unlock: Dictionary) -> Control:
	var chip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.3, 0.17, 0.4, 0.9)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 8
	sb.content_margin_right = 12
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", sb)
	chip.tooltip_text = String(unlock.get("desc", ""))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	chip.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(36, 36)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path := String(unlock.get("icon", ""))
	if path != "" and ResourceLoader.exists(path):
		icon.texture = load(path)
	row.add_child(icon)
	row.add_child(MetaStyle.label(String(unlock.get("name", "?")), 20, Color.WHITE, false, 5))
	return chip


# --- Refresh ---------------------------------------------------------------------------------

func _refresh() -> void:
	_grudge_value.text = str(grudge)
	_grudge_value.add_theme_color_override("font_color", Color.WHITE if grudge == 0 else Color(1, 0.45 - grudge * 0.02, 0.35))
	_minus.disabled = grudge <= 0
	_plus.disabled = grudge >= Legacy.grudge_unlocked
	if grudge == 0:
		_grudge_name.text = "Plain feud"
		_grudge_list.text = "No extra rules: the neighbor as you know him."
	else:
		_grudge_name.text = String(GameConfig.GRUDGE_LEVELS[grudge - 1].name)
		var lines: PackedStringArray = []
		for i in grudge:
			var level: Dictionary = GameConfig.GRUDGE_LEVELS[i]
			lines.append("%d. %s: %s" % [i + 1, tr(level.name), tr(level.desc)])
		_grudge_list.text = "\n".join(lines)
	if Legacy.grudge_unlocked < GameConfig.GRUDGE_MAX:
		_grudge_next.text = tr("Win at grudge %d to unlock grudge %d (%s). Wins at higher grudge pay more legacy points.") \
			% [Legacy.grudge_unlocked, Legacy.grudge_unlocked + 1, tr(GameConfig.GRUDGE_LEVELS[Legacy.grudge_unlocked].name)]
	else:
		_grudge_next.text = "Every grudge level unlocked. Respect."
	for m in MODES:
		var b: BouncyButton = _mode_buttons[m]
		var color := MetaStyle.GREEN if m == mode else MetaStyle.WOOD
		MetaStyle.style_button(b, color, 32, 18, 22)


func _bump(label: Label) -> void:
	label.pivot_offset = label.size / 2.0
	var tw := create_tween()
	tw.tween_property(label, "scale", Vector2(1.3, 1.3), 0.06)
	tw.tween_property(label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
