class_name SettingsPanel
extends Control
## "SETTINGS": master / music / sound-effect volume sliders, mute and fullscreen
## toggles. Used by the title screen and the pause menu (like HowToPlay).
## Volumes go through Audio.set_volume() (saved in user://settings.cfg).
## v0.8 [DUEL]: a DIFFICULTY row (EASY / NORMAL / HARD / BRUTAL) with a description
## line; GameState.set_difficulty() saves it in the same file ([gameplay]).

signal closed

const ROWS := [
	[&"master", "MASTER VOLUME"],
	[&"music", "MUSIC"],
	[&"sfx", "SOUND EFFECTS"],
]
## v0.8: button colour per difficulty (GameConfig.Difficulty order).
const DIFFICULTY_COLORS: Array[Color] = [MetaStyle.GREEN, MetaStyle.BLUE, MetaStyle.YELLOW, MetaStyle.RED]
const DIFFICULTY_OFF_COLOR := Color(0.36, 0.32, 0.36)

var sliders := {}
var mute_button: BouncyButton
var fullscreen_button: BouncyButton
var back_button: BouncyButton
## v0.8: one button per difficulty, and the line that explains the chosen one.
var difficulty_buttons: Array[BouncyButton] = []
var difficulty_label: Label
var _value_labels := {}
var _t: float = 0.0
var _gear: Control


static func create() -> SettingsPanel:
	var screen := SettingsPanel.new()
	screen.name = "SettingsPanel"
	return screen


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_sync()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)
	(sliders[&"master"] as HSlider).grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	if _gear:
		_gear.rotation = _t * 0.6


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.06, 0.9))


func set_volume(kind: StringName, value: float) -> void:
	(sliders[kind] as HSlider).value = value


func is_fullscreen() -> bool:
	var mode := get_window().mode
	return mode == Window.MODE_FULLSCREEN or mode == Window.MODE_EXCLUSIVE_FULLSCREEN


func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var sb := MetaStyle.panel_box(MetaStyle.BLUE.darkened(0.35), Color(0.14, 0.1, 0.08, 0.98), 30, 6)
	sb.content_margin_left = 54
	sb.content_margin_right = 54
	sb.content_margin_top = 30
	sb.content_margin_bottom = 34
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	column.custom_minimum_size = Vector2(860, 0)
	panel.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(head)
	var gear_holder := Control.new()
	gear_holder.custom_minimum_size = Vector2(84, 84)
	head.add_child(gear_holder)
	var gear := TextureRect.new()
	gear.texture = UiKit.GEAR
	gear.size = Vector2(84, 84)
	gear.pivot_offset = Vector2(42, 42)
	gear.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gear.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gear_holder.add_child(gear)
	_gear = gear
	head.add_child(MetaStyle.label("SETTINGS", 80, MetaStyle.GOLD, true, 16))

	for row in ROWS:
		column.add_child(_slider_row(row[0], row[1]))
	column.add_child(_difficulty_row())
	_v09_rows(column)

	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 22)
	toggles.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(toggles)
	mute_button = MetaStyle.make_button("SOUND: ON", MetaStyle.GREEN, 32, Vector2(410, 80))
	mute_button.name = "MuteButton"
	mute_button.pressed.connect(func() -> void:
		Audio.set_muted(not Audio.muted)
		_sync())
	toggles.add_child(mute_button)
	fullscreen_button = MetaStyle.make_button("FULLSCREEN: ON", MetaStyle.BLUE, 32, Vector2(410, 80))
	fullscreen_button.name = "FullscreenButton"
	fullscreen_button.pressed.connect(func() -> void:
		DisplaySettings.toggle_fullscreen()
		_sync.call_deferred())
	toggles.add_child(fullscreen_button)

	var hint := MetaStyle.label("Shortcuts in game:  M mute   F11 fullscreen", 24, Color(MetaStyle.CREAM, 0.7), false, 5)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(bottom)
	back_button = MetaStyle.make_button("BACK", MetaStyle.YELLOW, 40, Vector2(320, 86))
	back_button.name = "BackButton"
	back_button.pressed.connect(close)
	bottom.add_child(back_button)


func _slider_row(kind: StringName, caption: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var l := MetaStyle.label(caption, 32, MetaStyle.CREAM, true, 8)
	l.custom_minimum_size = Vector2(270, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	var slider := HSlider.new()
	slider.name = "Slider_" + String(kind)
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.custom_minimum_size = Vector2(440, 56)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_slider(slider)
	slider.value_changed.connect(func(v: float) -> void:
		Audio.set_volume(kind, v)
		(_value_labels[kind] as Label).text = "%d%%" % roundi(v * 100.0))
	slider.drag_ended.connect(func(_changed: bool) -> void: Audio.play(&"click"))
	row.add_child(slider)
	sliders[kind] = slider
	var value := MetaStyle.label("100%", 32, MetaStyle.GOLD, true, 8)
	value.custom_minimum_size = Vector2(100, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value)
	_value_labels[kind] = value
	return row


func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.06, 0.04, 0.03)
	track.border_color = MetaStyle.INK
	track.set_border_width_all(3)
	track.set_corner_radius_all(12)
	track.content_margin_top = 11
	track.content_margin_bottom = 11
	track.anti_aliasing = true
	slider.add_theme_stylebox_override("slider", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = MetaStyle.GOLD
	fill.border_color = MetaStyle.GOLD.darkened(0.4)
	slider.add_theme_stylebox_override("grabber_area", fill)
	var fill_hi := fill.duplicate() as StyleBoxFlat
	fill_hi.bg_color = MetaStyle.GOLD.lightened(0.25)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	slider.add_theme_icon_override("grabber", _knob(false))
	slider.add_theme_icon_override("grabber_highlight", _knob(true))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color(1, 1, 1, 0.8)
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(16)
	focus.expand_margin_left = 6
	focus.expand_margin_right = 6
	focus.expand_margin_top = 4
	focus.expand_margin_bottom = 4
	slider.add_theme_stylebox_override("focus", focus)


## A round knob as a radial GradientTexture2D (no image files needed).
func _knob(hot: bool) -> Texture2D:
	var g := Gradient.new()
	var face := Color(1, 0.95, 0.8) if hot else Color(0.98, 0.86, 0.5)
	g.offsets = PackedFloat32Array([0.0, 0.55, 0.62, 0.78, 0.82])
	g.colors = PackedColorArray([face.lightened(0.3), face, MetaStyle.INK, MetaStyle.INK, Color(0, 0, 0, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 44
	tex.height = 44
	return tex


## Pull the current Audio / window state into the widgets.
func _sync() -> void:
	for row in ROWS:
		var kind: StringName = row[0]
		var slider := sliders[kind] as HSlider
		slider.set_value_no_signal(Audio.get_volume(kind))
		(_value_labels[kind] as Label).text = "%d%%" % roundi(slider.value * 100.0)
	mute_button.text = "SOUND: OFF" if Audio.muted else "SOUND: ON"
	MetaStyle.style_button(mute_button, MetaStyle.RED if Audio.muted else MetaStyle.GREEN, 32, 18)
	var full := is_fullscreen()
	fullscreen_button.text = "FULLSCREEN: ON" if full else "FULLSCREEN: OFF"
	MetaStyle.style_button(fullscreen_button, MetaStyle.BLUE if full else Color(0.45, 0.4, 0.5), 32, 18)
	_sync_difficulty()


# --- v0.8 [DUEL] difficulty --------------------------------------------------------------

## "DIFFICULTY  [EASY] [NORMAL] [HARD] [BRUTAL]" + the chosen one's description.
func _difficulty_row() -> Control:
	var box := VBoxContainer.new()
	box.name = "DifficultyRow"
	box.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var l := MetaStyle.label("DIFFICULTY", 32, MetaStyle.CREAM, true, 8)
	l.custom_minimum_size = Vector2(270, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	difficulty_buttons.clear()
	for i in GameConfig.DIFFICULTY_NAMES.size():
		var b := MetaStyle.make_button(GameConfig.DIFFICULTY_NAMES[i], DIFFICULTY_COLORS[i], 26, Vector2(130, 64))
		b.name = "Difficulty_" + GameConfig.DIFFICULTY_NAMES[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var level := i
		b.pressed.connect(func() -> void:
			GameState.set_difficulty(level)
			Audio.play(&"click")
			_sync_difficulty())
		row.add_child(b)
		difficulty_buttons.append(b)
	difficulty_label = MetaStyle.label("", 24, MetaStyle.CREAM, false, 5)
	difficulty_label.name = "DifficultyText"
	difficulty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	difficulty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	difficulty_label.custom_minimum_size = Vector2(840, 0)
	box.add_child(difficulty_label)
	var hint := MetaStyle.label("Mid-game: tricks and damage change at once, enemy HP from the next night or respawn.",
		20, Color(MetaStyle.CREAM, 0.6), false, 4)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(840, 0)
	box.add_child(hint)
	return box


## Highlights the current difficulty (its colour; the others dimmed) + its description.
func _sync_difficulty() -> void:
	var current: int = GameState.difficulty
	for i in difficulty_buttons.size():
		var on := i == current
		MetaStyle.style_button(difficulty_buttons[i], DIFFICULTY_COLORS[i] if on else DIFFICULTY_OFF_COLOR, 26, 16)
		difficulty_buttons[i].modulate = Color.WHITE if on else Color(1, 1, 1, 0.82)
	if difficulty_label:
		difficulty_label.text = "%s:  %s" % [GameState.get_difficulty_name(), GameState.get_difficulty_description()]
		difficulty_label.add_theme_color_override("font_color", DIFFICULTY_COLORS[current].lightened(0.45))


# --- v0.9 extra rows: each stream fills ONLY its own function below -------------------------
func _v09_rows(column: VBoxContainer) -> void:
	_pad_rows(column)
	_onb_rows(column)
	_loc_rows(column)


# --- v0.9 [PAD] controls rows: fill below ---
func _pad_rows(_column: VBoxContainer) -> void:
	pass


# --- v0.9 [ONB] tutorial rows: fill below ---
## "TUTORIAL  [HINTS: ON]  [REPLAY]": the guided first day + first-time hints on/off, and
## a button that shows them all again (next new game). Saved by Onboarding in
## settings.cfg [tutorial] / [hints] (memory only in scripted runs).
var tutorial_button: BouncyButton
var replay_button: BouncyButton


func _onb_rows(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.name = "TutorialRow"
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	var l := MetaStyle.label("TUTORIAL", 32, MetaStyle.CREAM, true, 8)
	l.custom_minimum_size = Vector2(270, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	tutorial_button = MetaStyle.make_button("TUTORIAL HINTS: ON", MetaStyle.GREEN, 26, Vector2(330, 64))
	tutorial_button.name = "TutorialHintsButton"
	tutorial_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tutorial_button.pressed.connect(func() -> void:
		var on := not Onboarding.is_enabled()
		Onboarding.set_enabled(on)
		Events.onboarding_setting_changed.emit(on)
		Audio.play(&"click")
		_sync_onb())
	row.add_child(tutorial_button)
	replay_button = MetaStyle.make_button("REPLAY TUTORIAL", MetaStyle.PURPLE, 26, Vector2(250, 64))
	replay_button.name = "ReplayTutorialButton"
	replay_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	replay_button.pressed.connect(func() -> void:
		Onboarding.reset_progress()
		if not Onboarding.is_enabled():
			Onboarding.set_enabled(true)
			Events.onboarding_setting_changed.emit(true)
		Audio.play(&"click")
		replay_button.text = "SEE YOU NEXT GAME!"
		_sync_onb())
	row.add_child(replay_button)
	_sync_onb()


func _sync_onb() -> void:
	if tutorial_button == null:
		return
	var on := Onboarding.is_enabled()
	tutorial_button.text = "TUTORIAL HINTS: ON" if on else "TUTORIAL HINTS: OFF"
	MetaStyle.style_button(tutorial_button, MetaStyle.GREEN if on else DIFFICULTY_OFF_COLOR, 26, 16)
	MetaStyle.style_button(replay_button, MetaStyle.PURPLE, 26, 16)


# --- v0.9 [LOC] language row (lead, after the merge) ---
func _loc_rows(_column: VBoxContainer) -> void:
	pass
