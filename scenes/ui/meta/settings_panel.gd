class_name SettingsPanel
extends Control
## "SETTINGS": master / music / sound-effect volume sliders, mute and fullscreen
## toggles. Used by the title screen and the pause menu (like HowToPlay).
## Volumes go through Audio.set_volume() (saved in user://settings.cfg).
## v0.8 [DUEL]: a DIFFICULTY row (EASY / NORMAL / HARD / BRUTAL) with a description
## line; GameState.set_difficulty() saves it in the same file ([gameplay]).
## v0.9 PAD: two tabs, GAME (the rows above + other streams' _v09_rows) and CONTROLS
## (_pad_rows: aim assist, vibration, the pad layout, keyboard rebinding). LB / RB or
## Q / E switch tabs; the page scrolls (follows the focus) when it is taller than the
## screen allows, so the panel always fits (1080 high, or 1200 on a 16:10 Steam Deck).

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

## v0.9 PAD: tabs and pages.
const TAB_GAME := &"game"
const TAB_CONTROLS := &"controls"
const TAB_PAD_ICON := preload("res://assets/sprites/ui/hd/tab_pad.png")
## Space the panel keeps above and below on the canvas.
const SCREEN_MARGIN := 24.0
var tab: StringName = TAB_GAME
var tabs: Dictionary = {}
var game_page: VBoxContainer
var controls_page: VBoxContainer
var scroll: ScrollContainer
var _frame_column: VBoxContainer
## CONTROLS tab widgets.
var aim_assist_button: BouncyButton
var vibration_button: BouncyButton
var reset_keys_button: BouncyButton
## action -> [slot buttons]
var key_buttons: Dictionary = {}
var rebind_note: Label
## [action, slot] while waiting for a key (empty = not capturing).
var capturing: Array = []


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
	resized.connect(_fit_scroll)
	_fit_scroll.call_deferred()
	Events.controls_changed.connect(_sync_controls)


func _process(delta: float) -> void:
	_t += delta
	if _gear:
		_gear.rotation = _t * 0.6


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_tab_prev") or event.is_action_pressed(&"ui_tab_next"):
		select_tab(TAB_CONTROLS if tab == TAB_GAME else TAB_GAME)
		get_viewport().set_input_as_handled()


## v0.9 PAD: while a key slot waits for a key, the next key press is the new binding
## (Esc, B or a click cancels); nothing else sees it.
func _input(event: InputEvent) -> void:
	if capturing.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code := (event as InputEventKey).physical_keycode
		if code == KEY_NONE:
			code = (event as InputEventKey).keycode
		if code == KEY_ESCAPE:
			cancel_capture()
		elif code == KEY_DELETE or code == KEY_BACKSPACE:
			bind_captured(KEY_NONE)
		else:
			bind_captured(code)
		get_viewport().set_input_as_handled()
	elif (event is InputEventJoypadButton and event.pressed) or (event is InputEventMouseButton and event.pressed):
		cancel_capture()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()


func close() -> void:
	capturing.clear()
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
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 16)
	frame.custom_minimum_size = Vector2(1000, 0)
	panel.add_child(frame)
	_frame_column = frame

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	frame.add_child(head)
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
	frame.add_child(_build_tabs())

	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	frame.add_child(scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages)
	game_page = VBoxContainer.new()
	game_page.name = "GamePage"
	game_page.add_theme_constant_override("separation", 22)
	game_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages.add_child(game_page)
	controls_page = VBoxContainer.new()
	controls_page.name = "ControlsPage"
	controls_page.add_theme_constant_override("separation", 16)
	controls_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls_page.visible = false
	pages.add_child(controls_page)
	var column := game_page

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
	bottom.add_theme_constant_override("separation", 30)
	frame.add_child(bottom)
	back_button = MetaStyle.make_button("BACK", MetaStyle.YELLOW, 40, Vector2(320, 86))
	back_button.name = "BackButton"
	back_button.pressed.connect(close)
	bottom.add_child(back_button)
	var prompts := PromptBar.make([[[&"ui_tab_prev", &"ui_tab_next"], "tabs"], [&"ui_cancel", "back"]], 38.0, 24)
	prompts.name = "Prompts"
	bottom.add_child(prompts)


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
		difficulty_label.text = "%s:  %s" % [tr(GameState.get_difficulty_name()), tr(GameState.get_difficulty_description())]
		difficulty_label.add_theme_color_override("font_color", DIFFICULTY_COLORS[current].lightened(0.45))


# --- v0.9 extra rows: each stream fills ONLY its own function below -------------------------
func _v09_rows(column: VBoxContainer) -> void:
	_pad_rows(column)
	_onb_rows(column)
	_loc_rows(column)


# --- v0.9 [PAD] controls rows: fill below ---
## The CONTROLS tab (not the GAME column it is handed): controller options, the pad
## layout, keyboard rebinding.
func _pad_rows(_column: VBoxContainer) -> void:
	var page := controls_page
	page.add_child(_section_label("CONTROLLER"))
	var options := HBoxContainer.new()
	options.name = "PadOptions"
	options.add_theme_constant_override("separation", 22)
	options.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(options)
	aim_assist_button = MetaStyle.make_button("AIM ASSIST: ON", MetaStyle.GREEN, 30, Vector2(440, 74))
	aim_assist_button.name = "AimAssistButton"
	aim_assist_button.pressed.connect(func() -> void:
		Controls.set_aim_assist(not Controls.aim_assist)
		Audio.play(&"click"))
	options.add_child(aim_assist_button)
	vibration_button = MetaStyle.make_button("VIBRATION: ON", MetaStyle.GREEN, 30, Vector2(440, 74))
	vibration_button.name = "VibrationButton"
	vibration_button.pressed.connect(func() -> void:
		Controls.set_vibration(not Controls.vibration)
		Audio.play(&"click"))
	options.add_child(vibration_button)
	page.add_child(_pad_legend())

	var key_head := HBoxContainer.new()
	key_head.add_theme_constant_override("separation", 18)
	page.add_child(key_head)
	var kl := _section_label("KEYBOARD")
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key_head.add_child(kl)
	reset_keys_button = MetaStyle.make_button("RESET KEYS", MetaStyle.RED, 24, Vector2(220, 56))
	reset_keys_button.name = "ResetKeysButton"
	reset_keys_button.pressed.connect(func() -> void:
		cancel_capture()
		Controls.reset_keys()
		_note("Keys are back to the defaults.")
		Audio.play(&"click"))
	key_head.add_child(reset_keys_button)
	var grid := GridContainer.new()
	grid.name = "KeyGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 8)
	page.add_child(grid)
	key_buttons.clear()
	for action in Controls.REBINDABLE:
		grid.add_child(_key_row(action))
	rebind_note = MetaStyle.label("Click a key, then press the new one (Esc cancels). Mouse: aim + left click fires.",
		22, Color(MetaStyle.CREAM, 0.75), false, 5)
	rebind_note.name = "RebindNote"
	rebind_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rebind_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rebind_note.custom_minimum_size = Vector2(960, 0)
	page.add_child(rebind_note)
	_sync_controls()


## GAME / CONTROLS tab buttons.
func _build_tabs() -> Control:
	var row := HBoxContainer.new()
	row.name = "Tabs"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.add_child(ButtonGlyph.make(&"ui_tab_prev", 40.0))
	for def in [[TAB_GAME, "GAME", UiKit.GEAR, MetaStyle.BLUE], [TAB_CONTROLS, "CONTROLS", TAB_PAD_ICON, MetaStyle.GREEN]]:
		var mt := MenuTab.new()
		mt.name = "Tab_" + String(def[0])
		mt.label = def[1]
		mt.icon_tex = def[2]
		mt.accent = def[3]
		mt.custom_minimum_size = Vector2(250, 78)
		mt.selected = def[0] == tab
		mt.pressed.connect(select_tab.bind(def[0]))
		row.add_child(mt)
		tabs[def[0]] = mt
	row.add_child(ButtonGlyph.make(&"ui_tab_next", 40.0))
	return row


func select_tab(id: StringName) -> void:
	if not tabs.has(id) or game_page == null:
		return
	cancel_capture()
	var changed := id != tab
	tab = id
	for key in tabs:
		(tabs[key] as MenuTab).selected = key == id
	game_page.visible = id == TAB_GAME
	controls_page.visible = id == TAB_CONTROLS
	if changed:
		(tabs[id] as MenuTab).pop()
		UiKit.cue(&"ui_tab")
		scroll.scroll_vertical = 0
	_fit_scroll()
	var first: Control = sliders[&"master"] if id == TAB_GAME else aim_assist_button
	if first and first.is_inside_tree():
		first.grab_focus.call_deferred()


## The page area is as tall as the taller page, but never taller than the screen allows.
func _fit_scroll() -> void:
	if scroll == null or _frame_column == null:
		return
	var need := maxf(game_page.get_combined_minimum_size().y, controls_page.get_combined_minimum_size().y)
	var fixed := 0.0
	for child in _frame_column.get_children():
		if child != scroll and child is Control and (child as Control).visible:
			fixed += (child as Control).get_combined_minimum_size().y
	fixed += _frame_column.get_theme_constant("separation") * (_frame_column.get_child_count() - 1)
	# Never taller than the 1080 design height (a 16:10 canvas is taller: more air).
	var screen_h := minf(size.y, 1080.0) if size.y > 0.0 else 1080.0
	# Panel margins (30 + 34) and some air above and below.
	var room := screen_h - fixed - 64.0 - SCREEN_MARGIN * 2.0
	scroll.custom_minimum_size = Vector2(0, clampf(need, 240.0, maxf(240.0, room)))


func _section_label(text: String) -> Label:
	var l := MetaStyle.label(text, 32, MetaStyle.GOLD, true, 8)
	return l


## The pad layout: glyph + what it does (always the pad's buttons).
func _pad_legend() -> Control:
	var grid := GridContainer.new()
	grid.name = "PadLegend"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 6)
	for entry in [[[&"pad_move"], "Move"], [[&"pad_aim"], "Aim"], [[&"attack"], "Attack / fire"],
			[[&"interact"], "Use / farm (hold)"], [[&"dodge"], "Dodge roll"], [[&"reload"], "Reload"],
			[[&"weapon_prev", &"switch_weapon"], "Weapons"], [[&"open_town"], "Town Hall"], [[&"pause"], "Pause"]]:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		cell.custom_minimum_size = Vector2(300, 46)
		for a: StringName in entry[0]:
			var g := ButtonGlyph.make(a, 42.0)
			g.device = 1
			cell.add_child(g)
		var l := MetaStyle.label(entry[1], 24, MetaStyle.CREAM, false, 5)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.add_child(l)
		grid.add_child(cell)
	var center := CenterContainer.new()
	center.add_child(grid)
	return center


## "DODGE ROLL  [Shift] [K]": two key slots (buttons) per action.
func _key_row(action: StringName) -> Control:
	var row := HBoxContainer.new()
	row.name = "Keys_" + String(action)
	row.add_theme_constant_override("separation", 8)
	var l := MetaStyle.label(Controls.ACTION_LABELS.get(action, String(action).to_upper()), 22, MetaStyle.CREAM, true, 6)
	l.custom_minimum_size = Vector2(200, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	var buttons: Array = []
	for slot in Controls.KEY_SLOTS:
		var b := Button.new()
		b.name = "Slot%d" % slot
		b.custom_minimum_size = Vector2(124, 52)
		b.focus_mode = Control.FOCUS_ALL
		_style_key_button(b, false)
		b.pressed.connect(start_capture.bind(action, slot))
		row.add_child(b)
		buttons.append(b)
	key_buttons[action] = buttons
	return row


func _style_key_button(b: Button, waiting: bool) -> void:
	var face := Color(1.0, 0.84, 0.35) if waiting else Color(0.95, 0.92, 0.85)
	var normal := StyleBoxFlat.new()
	normal.bg_color = face
	normal.border_color = face.darkened(0.45)
	normal.set_border_width_all(2)
	normal.border_width_bottom = 7
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.anti_aliasing = true
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = face.lightened(0.15)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.border_width_bottom = 3
	pressed.border_width_top = 5
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color(1, 0.95, 0.55)
	focus.set_border_width_all(4)
	focus.set_corner_radius_all(13)
	focus.set_expand_margin_all(4)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_font_override("font", MetaStyle.TITLE_FONT)
	b.add_theme_font_size_override("font_size", 24)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, MetaStyle.INK)
	# Dark letters on a light cap: no theme outline / shadow (they turn the letters into blobs).
	b.add_theme_constant_override("outline_size", 0)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))


## Waits for a key for `action` slot `slot` (the button shows "PRESS A KEY").
func start_capture(action: StringName, slot: int) -> void:
	cancel_capture()
	capturing = [action, slot]
	var b: Button = key_buttons[action][slot]
	b.text = "PRESS..."
	_style_key_button(b, true)
	_note(tr("Press the new key for %s (Esc cancels, Delete clears).") % Controls.ACTION_LABELS.get(action, String(action)))


func cancel_capture() -> void:
	if capturing.is_empty():
		return
	capturing.clear()
	_sync_controls()


## The captured key goes on the slot (another action using it loses it).
func bind_captured(physical: int) -> void:
	if capturing.is_empty():
		return
	var action: StringName = capturing[0]
	var slot: int = capturing[1]
	capturing.clear()
	var lost := Controls.set_key(action, slot, physical)
	var key := Controls.key_name(physical)
	if physical == KEY_NONE:
		_note(tr("%s: key %d cleared.") % [Controls.ACTION_LABELS.get(action, ""), slot + 1])
	elif lost != &"":
		_note(tr("%s is now %s (taken from %s).") % [key, Controls.ACTION_LABELS.get(action, ""), Controls.ACTION_LABELS.get(lost, "")])
	else:
		_note(tr("%s is now %s.") % [key, Controls.ACTION_LABELS.get(action, "")])
	Audio.play(&"click")
	_sync_controls()


func _note(text: String) -> void:
	if rebind_note:
		rebind_note.text = text


## Option buttons + key names from Controls.
func _sync_controls() -> void:
	if aim_assist_button == null:
		return
	aim_assist_button.text = "AIM ASSIST: ON" if Controls.aim_assist else "AIM ASSIST: OFF"
	MetaStyle.style_button(aim_assist_button, MetaStyle.GREEN if Controls.aim_assist else DIFFICULTY_OFF_COLOR, 30, 18)
	vibration_button.text = "VIBRATION: ON" if Controls.vibration else "VIBRATION: OFF"
	MetaStyle.style_button(vibration_button, MetaStyle.GREEN if Controls.vibration else DIFFICULTY_OFF_COLOR, 30, 18)
	for action in key_buttons:
		var keys := Controls.get_keys(action)
		for slot in Controls.KEY_SLOTS:
			var b: Button = key_buttons[action][slot]
			var waiting: bool = capturing.size() == 2 and capturing[0] == action and capturing[1] == slot
			if waiting:
				continue
			b.text = Controls.key_name(keys[slot]) if slot < keys.size() else "-"
			_style_key_button(b, false)


# --- v0.9 [ONB] tutorial rows: fill below ---
## "TUTORIAL  [HINTS: ON]  [REPLAY]": the guided first day + first-time hints on/off, and
## a button that shows them all again (next new game). Saved by Onboarding in
## settings.cfg [tutorial] / [hints] (memory only in scripted runs).
var tutorial_button: BouncyButton
var language_button: Button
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
## LANGUAGE: one button that steps through the languages the game has (Loc.available).
## Language names are never translated.
func _loc_rows(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.name = "LanguageRow"
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	var l := MetaStyle.label("LANGUAGE", 32, MetaStyle.CREAM, true, 8)
	l.custom_minimum_size = Vector2(270, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	language_button = MetaStyle.make_button("<  English  >", MetaStyle.PURPLE, 26, Vector2(330, 64))
	language_button.name = "LanguageButton"
	language_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	language_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	language_button.pressed.connect(func() -> void:
		var codes := Loc.available
		var next := codes[(codes.find(Loc.language) + 1) % codes.size()]
		Loc.set_language(next)
		Audio.play(&"click")
		_sync_language())
	row.add_child(language_button)
	_sync_language()


func _sync_language() -> void:
	if language_button == null:
		return
	language_button.text = "<  %s  >" % Loc.display_name(Loc.language)
	language_button.disabled = Loc.available.size() < 2
