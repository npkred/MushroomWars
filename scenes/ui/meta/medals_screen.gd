class_name MedalsScreen
extends Control
## Full-screen medal cabinet: completion %, medal points, tier counts and a
## scrolling grid of every medal. Locked medals are dark silhouettes (secret
## ones show "???" and a hint), counted medals show a progress bar.
## Used by the title screen and the pause menu. Esc / BACK closes it.
## v0.9 PAD: card texts are >= 16 px (readable at 1280x800 on a Steam Deck); B / Esc closes.

signal closed

const COLUMNS := 5
const CARD_SIZE := Vector2(346, 136)

var cards: Array[Control] = []
var _t: float = 0.0
var _back: BouncyButton
var _grid: GridContainer


static func create() -> MedalsScreen:
	var screen := MedalsScreen.new()
	screen.name = "MedalsScreen"
	return screen


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	_back.grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.04, 0.05, 0.94))
	var c := Vector2(size.x / 2.0, -120)
	for i in 16:
		var a0 := _t * 0.05 + TAU * i / 16.0
		var pts := PackedVector2Array([c, c + Vector2.from_angle(a0) * 2600.0, c + Vector2.from_angle(a0 + TAU / 32.0) * 2600.0])
		draw_colored_polygon(pts, Color(1, 0.8, 0.35, 0.035))


func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 60)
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
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	center.add_child(_grid)
	for medal in MedalCatalog.all():
		var card := _make_card(medal)
		_grid.add_child(card)
		cards.append(card)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(bottom)
	_back = MetaStyle.make_button("BACK", MetaStyle.RED, 36, Vector2(300, 80))
	_back.name = "BackButton"
	_back.pressed.connect(close)
	bottom.add_child(_back)


func _build_header() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.GOLD.darkened(0.35), Color(0.15, 0.1, 0.08, 0.97), 24, 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 34)
	panel.add_child(row)

	var trophy := TextureRect.new()
	trophy.custom_minimum_size = Vector2(120, 120)
	trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var tex := MedalCatalog.get_icon({"tier": &"gold", "icon": &"trophy"})
	if tex:
		trophy.texture = tex
	row.add_child(trophy)

	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", 2)
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title_col)
	var title := MetaStyle.label("MEDALS", 76, MetaStyle.GOLD, true, 16)
	title_col.add_child(title)
	var count := Medals.get_unlocked_count()
	var pct := roundi(Medals.get_completion() * 100.0)
	var sub := MetaStyle.label(tr("%d / %d unlocked   -   %d%% complete") % [count, MedalCatalog.size(), pct], 28, MetaStyle.CREAM, false, 6)
	sub.name = "CompletionLabel"
	title_col.add_child(sub)
	var bar := ProgressBar.new()
	bar.name = "CompletionBar"
	bar.custom_minimum_size = Vector2(620, 26)
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = Medals.get_completion()
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = MetaStyle.GOLD
	fill.set_corner_radius_all(10)
	fill.set_border_width_all(3)
	fill.border_color = MetaStyle.INK
	bar.add_theme_stylebox_override("fill", fill)
	title_col.add_child(bar)

	var tiers := VBoxContainer.new()
	tiers.add_theme_constant_override("separation", 2)
	row.add_child(tiers)
	var points := MetaStyle.label(tr("MEDAL POINTS  %d / %d") % [Medals.get_points(), Medals.get_max_points()], 26, MetaStyle.GOLD, true, 7)
	points.name = "PointsLabel"
	tiers.add_child(points)
	var tier_row := HBoxContainer.new()
	tier_row.add_theme_constant_override("separation", 18)
	tiers.add_child(tier_row)
	for tier in MedalCatalog.TIERS:
		var counts := Medals.get_tier_counts(tier)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", -4)
		var badge := MedalBadge.new()
		badge.custom_minimum_size = Vector2(64, 64)
		badge.setup(_sample_medal(tier), false)
		box.add_child(badge)
		var l := MetaStyle.label("%d/%d" % [counts.x, counts.y], 24, MedalCatalog.tier_color(tier), true, 6)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
		tier_row.add_child(box)
	return panel


func _sample_medal(tier: StringName) -> Dictionary:
	for medal in MedalCatalog.all():
		if medal.tier == tier and not medal.get("secret", false):
			return medal
	return {"tier": tier, "icon": &"star"}


func _make_card(medal: Dictionary) -> Control:
	var unlocked := Medals.is_unlocked(medal.id)
	var secret := bool(medal.get("secret", false))
	var tier_col := MedalCatalog.tier_color(medal.tier)
	var card := PanelContainer.new()
	card.name = "Card_%s" % medal.id
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_ALL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := MetaStyle.panel_box(tier_col.darkened(0.25) if unlocked else Color(0.05, 0.03, 0.03),
			Color(0.2, 0.14, 0.11, 0.97) if unlocked else Color(0.1, 0.08, 0.08, 0.92), 18, 4)
	style.content_margin_left = 10
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.shadow_size = 6
	card.add_theme_stylebox_override("panel", style)
	var focus_style := style.duplicate() as StyleBoxFlat
	focus_style.border_color = Color(1, 0.95, 0.55)
	card.focus_entered.connect(func() -> void: card.add_theme_stylebox_override("panel", focus_style))
	card.focus_exited.connect(func() -> void: card.add_theme_stylebox_override("panel", style))
	card.mouse_entered.connect(func() -> void: card.modulate = Color(1.12, 1.12, 1.12))
	card.mouse_exited.connect(func() -> void: card.modulate = Color.WHITE)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var badge := MedalBadge.new()
	badge.name = "Badge"
	badge.custom_minimum_size = Vector2(104, 104)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.setup(medal, not unlocked)
	row.add_child(badge)

	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text)
	var hidden := secret and not unlocked
	var name_label := MetaStyle.label("???" if hidden else String(medal.name), 24,
			Color.WHITE if unlocked else Color(0.72, 0.68, 0.66), true, 6)
	name_label.name = "NameLabel"
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size = Vector2(208, 0)
	text.add_child(name_label)
	var tier_label := MetaStyle.label(MedalCatalog.tier_name(medal.tier) + ("  -  SECRET" if secret else ""), 16,
			tier_col if unlocked else tier_col.darkened(0.35), true, 4)
	text.add_child(tier_label)
	var desc := MetaStyle.label(String(medal.get("hint", "Secret medal")) if hidden else String(medal.desc), 18,
			Color(1, 0.95, 0.86, 0.92 if unlocked else 0.6), false, 4)
	desc.name = "DescLabel"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(208, 0)
	desc.max_lines_visible = 2
	desc.add_theme_constant_override("line_spacing", -5)
	text.add_child(desc)
	card.tooltip_text = "%s\n%s" % [name_label.text, desc.text]

	var progress := Medals.get_progress(medal.id)
	if not unlocked and progress.y > 1:
		var bar_row := HBoxContainer.new()
		bar_row.add_theme_constant_override("separation", 6)
		text.add_child(bar_row)
		var bar := ProgressBar.new()
		bar.name = "ProgressBar"
		bar.custom_minimum_size = Vector2(110, 14)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = progress.y
		bar.value = progress.x
		bar.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = tier_col
		fill.set_corner_radius_all(6)
		bar.add_theme_stylebox_override("fill", fill)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.55)
		bg.set_corner_radius_all(6)
		bar.add_theme_stylebox_override("background", bg)
		bar_row.add_child(bar)
		var amount := MetaStyle.label("%s/%s" % [MetaStyle.thousands(progress.x), MetaStyle.thousands(progress.y)], 16, MetaStyle.CREAM, false, 4)
		bar_row.add_child(amount)
	elif unlocked:
		var when := int(Medals.unlocked.get(String(medal.id), 0))
		var got := MetaStyle.label("UNLOCKED" + (("  " + Time.get_date_string_from_unix_time(when)) if when > 0 else ""), 16, Color(0.6, 1, 0.5), true, 4)
		text.add_child(got)
	return card
