class_name LegacyScreen
extends Control
## v0.9 RUN: the LEGACY screen (title screen): your legacy points, your record (runs,
## wins, grudge ladder) and a card for every unlock (GameConfig.LEGACY_UNLOCKS). Press a
## card to buy it (Legacy.buy()); an owned cosmetic card switches it ON / OFF. Gameplay
## unlocks apply to the NEXT new run (GameState.prepare_run() via the new-run panel).
## BACK / Esc / B closes it. Keyboard + gamepad: every card is a focusable Button.

signal closed

const COLUMNS := 5
const CARD_SIZE := Vector2(338, 196)
const KIND_TEXT := {&"start": "START", &"stat": "STAT", &"rule": "RULE", &"cosmetic": "LOOK"}
const KIND_COLOR := {
	&"start": Color(0.45, 0.85, 0.4),
	&"stat": Color(0.45, 0.7, 1.0),
	&"rule": Color(1.0, 0.7, 0.3),
	&"cosmetic": Color(0.9, 0.55, 1.0),
}

## Card per unlock id (tests press them).
var cards: Dictionary = {}
var points_label: Label
var stats_label: Label

var _t: float = 0.0
var _back: BouncyButton


static func create() -> LegacyScreen:
	var screen := LegacyScreen.new()
	screen.name = "LegacyScreen"
	return screen


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	refresh()
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	_focus_first.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	UiKit.cue(&"ui_close")
	closed.emit()
	queue_free()


func _focus_first() -> void:
	# The first card you can buy, else the first card.
	for unlock in GameConfig.LEGACY_UNLOCKS:
		if Legacy.get_buy_problem(unlock.id) == "":
			(cards[unlock.id] as Control).grab_focus()
			return
	if not GameConfig.LEGACY_UNLOCKS.is_empty():
		(cards[GameConfig.LEGACY_UNLOCKS[0].id] as Control).grab_focus()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.04, 0.09, 0.95))
	var c := Vector2(size.x / 2.0, -120)
	for i in 16:
		var a0 := _t * 0.05 + TAU * i / 16.0
		var pts := PackedVector2Array([c, c + Vector2.from_angle(a0) * 2600.0, c + Vector2.from_angle(a0 + TAU / 32.0) * 2600.0])
		draw_colored_polygon(pts, Color(0.8, 0.5, 1.0, 0.035))


## Press a card: buy it, or switch an owned cosmetic on/off.
func press(id: StringName) -> void:
	if Legacy.is_unlocked(id):
		if Legacy.is_cosmetic(id):
			Legacy.set_cosmetic(id, not Legacy.is_cosmetic_on(id))
			UiKit.cue(&"ui_tab")
		else:
			UiKit.cue(&"ui_deny")
	elif Legacy.buy(id):
		UiKit.cue(&"legacy_unlock")
		_pop(cards[id])
	else:
		UiKit.cue(&"ui_deny")
		_shake(cards[id])
	refresh()


# --- Build -------------------------------------------------------------------------------------

func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 50)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)
	column.add_child(_build_header())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	column.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	center.add_child(grid)
	for unlock in GameConfig.LEGACY_UNLOCKS:
		var card := _make_card(unlock)
		grid.add_child(card)
		cards[unlock.id] = card

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(bottom)
	_back = MetaStyle.make_button("BACK", MetaStyle.RED, 36, Vector2(300, 80))
	_back.name = "BackButton"
	_back.pressed.connect(close)
	bottom.add_child(_back)


func _build_header() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.PURPLE.darkened(0.3), Color(0.15, 0.08, 0.2, 0.97), 24, 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	panel.add_child(row)
	var crown := TextureRect.new()
	crown.custom_minimum_size = Vector2(110, 110)
	crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crown.texture = MedalCatalog.get_icon({"tier": &"gold", "icon": &"crown"})
	row.add_child(crown)
	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", 0)
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title_col)
	title_col.add_child(MetaStyle.label("LEGACY", 64, Color(0.86, 0.7, 1.0), true, 12))
	var sub := MetaStyle.label("Every run pays legacy points. Spend them on bonuses for every run after.", 22, MetaStyle.CREAM, false, 6)
	title_col.add_child(sub)
	stats_label = MetaStyle.label("", 20, Color(1, 0.94, 0.84, 0.75), false, 5)
	title_col.add_child(stats_label)
	var points_col := VBoxContainer.new()
	points_col.add_theme_constant_override("separation", -4)
	points_col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(points_col)
	var cap := MetaStyle.label("POINTS", 24, MetaStyle.CREAM, true, 6)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	points_col.add_child(cap)
	points_label = MetaStyle.label("0", 72, MetaStyle.GOLD, true, 14)
	points_label.name = "PointsLabel"
	points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	points_label.custom_minimum_size = Vector2(220, 0)
	points_col.add_child(points_label)
	return panel


func _make_card(unlock: Dictionary) -> Button:
	var card := Button.new()
	card.name = "Card_%s" % unlock.id
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_ALL
	card.pressed.connect(press.bind(unlock.id))
	card.mouse_entered.connect(card.grab_focus)
	card.tooltip_text = String(unlock.desc)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14
	v.offset_right = -14
	v.offset_top = 10
	v.offset_bottom = -10
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(64, 64)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := String(unlock.get("icon", ""))
	if path != "" and ResourceLoader.exists(path):
		icon.texture = load(path)
	top.add_child(icon)
	var name_col := VBoxContainer.new()
	name_col.add_theme_constant_override("separation", -4)
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(name_col)
	var kind: StringName = unlock.get("kind", &"start")
	var kind_label := MetaStyle.label(KIND_TEXT.get(kind, ""), 16, KIND_COLOR.get(kind, Color.WHITE), true, 5)
	kind_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_child(kind_label)
	var name_label := MetaStyle.label(String(unlock.name), 27, Color.WHITE, true, 7)
	name_label.name = "NameLabel"
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size = Vector2(220, 0)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_col.add_child(name_label)
	var desc := MetaStyle.label(String(unlock.desc), 19, MetaStyle.CREAM, false, 5)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(desc)
	var state := MetaStyle.label("", 24, MetaStyle.GOLD, true, 7)
	state.name = "StateLabel"
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(state)
	return card


# --- Refresh -----------------------------------------------------------------------------------

func refresh() -> void:
	points_label.text = MetaStyle.thousands(Legacy.points)
	var best := "-" if Legacy.best_grudge_won < 0 else str(Legacy.best_grudge_won)
	stats_label.text = tr("Runs %d   Wins %d   Best win at grudge %s   Grudge unlocked %d / %d   Unlocks %d / %d") % [
		Legacy.runs, Legacy.wins, best, Legacy.grudge_unlocked, GameConfig.GRUDGE_MAX,
		Legacy.get_unlocked_count(), GameConfig.LEGACY_UNLOCKS.size()]
	for unlock in GameConfig.LEGACY_UNLOCKS:
		_refresh_card(cards[unlock.id], unlock)


func _refresh_card(card: Button, unlock: Dictionary) -> void:
	var id: StringName = unlock.id
	var owned := Legacy.is_unlocked(id)
	var affordable := Legacy.get_buy_problem(id) == ""
	var state: Label = card.find_child("StateLabel", true, false)
	var border := Color(0.05, 0.03, 0.02)
	var bg := Color(0.17, 0.12, 0.1, 0.97)
	if owned:
		if Legacy.is_cosmetic(id):
			var on := Legacy.is_cosmetic_on(id)
			state.text = "ON" if on else "OFF"
			state.add_theme_color_override("font_color", Color(0.5, 1, 0.42) if on else Color(1, 0.6, 0.5))
		else:
			state.text = "OWNED"
			state.add_theme_color_override("font_color", Color(0.5, 1, 0.42))
		border = Color(0.36, 0.78, 0.26)
		bg = Color(0.12, 0.2, 0.1, 0.97)
	else:
		state.text = tr("%d POINTS") % int(unlock.cost)
		state.add_theme_color_override("font_color", MetaStyle.GOLD if affordable else Color(1, 0.45, 0.4))
		if affordable:
			border = MetaStyle.GOLD.darkened(0.15)
	card.modulate = Color.WHITE if owned or affordable else Color(0.78, 0.74, 0.74)
	for style in ["normal", "disabled"]:
		card.add_theme_stylebox_override(style, _card_box(bg, border))
	card.add_theme_stylebox_override("hover", _card_box(bg.lightened(0.08), border.lightened(0.2)))
	card.add_theme_stylebox_override("pressed", _card_box(bg.darkened(0.1), border))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color(1, 0.95, 0.55)
	focus.set_border_width_all(5)
	focus.set_corner_radius_all(22)
	focus.set_expand_margin_all(5)
	card.add_theme_stylebox_override("focus", focus)


func _card_box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 4)
	sb.anti_aliasing = true
	return sb


func _pop(card: Control) -> void:
	card.pivot_offset = card.size / 2.0
	var tw := create_tween()
	tw.tween_property(card, "scale", Vector2(1.12, 1.12), 0.08)
	tw.tween_property(card, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var burst := MetaStyle.label("UNLOCKED!", 34, Color(0.5, 1, 0.42), true, 9)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(burst)
	burst.position = card.global_position - global_position + Vector2(CARD_SIZE.x / 2.0 - 90, -10)
	var tb := create_tween()
	tb.tween_property(burst, "position:y", burst.position.y - 60, 0.8)
	tb.parallel().tween_property(burst, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tb.tween_callback(burst.queue_free)


func _shake(card: Control) -> void:
	var x := card.position.x
	var tw := create_tween()
	for i in 4:
		tw.tween_property(card, "position:x", x + (8.0 if i % 2 == 0 else -8.0), 0.04)
	tw.tween_property(card, "position:x", x, 0.04)
