class_name DemoEndScreen
extends Control
## "Thanks for playing the demo" (v0.9 SHIP), shown by Main/Demo (DemoGate) at the
## end of a demo build. Your run in six tiles, what the full game adds, and the
## buttons: WISHLIST (Platform.open_store_page(); only when there is a store page),
## TITLE, QUIT (not on the web). Keyboard / gamepad focus starts on the first button;
## other keys do nothing while it is up (no pause menu, no town menu under it).
## Built in code; the game is paused underneath (the layer runs while paused).

const TITLE_SCENE := "res://scenes/ui/title_screen/title_screen.tscn"
const TILES := [
	["nights", "Nights survived", "res://assets/sprites/ui/medals/silver_moon.png"],
	["score", "Score", "res://assets/sprites/ui/medals/gold_trophy.png"],
	["kos", "Knockouts", "res://assets/sprites/ui/medals/silver_boom.png"],
	["village_level", "Town Hall level", "res://assets/sprites/ui/medals/bronze_castle.png"],
	["villagers", "Villagers", "res://assets/sprites/ui/medals/bronze_mushroom.png"],
	["best_combo", "Best combo", "res://assets/sprites/ui/medals/gold_bolt.png"],
]
## What the full game adds (keep in step with the store page, marketing/STORE_PAGE.md).
## %d = the nights of a full run (GameConfig.RUN_NIGHTS when it exists).
const FULL_GAME_LINES := [
	"Win the feud: hold out for %d nights, or flatten his house three times",
	"MEGA BLUE under the blood moon, all six guns, every defense",
	"Grudge levels, legacy unlocks and medals to chase",
	"Local co-op and versus: raid your friend's farm tonight",
]
## Keys that still work over the screen (focus navigation, F8 notes, F11).
const PASS_ACTIONS: Array[StringName] = [&"ui_accept", &"ui_select", &"ui_left", &"ui_right",
	&"ui_up", &"ui_down", &"ui_focus_next", &"ui_focus_prev"]
const PASS_KEYS: Array[int] = [KEY_F8, KEY_F11]

var stats: Dictionary = {}
var wishlist_button: BouncyButton
var title_button: BouncyButton
var quit_button: BouncyButton
var status_label: Label

var _t: float = 0.0
var _title: Label
var _panel: Control
var _confetti: CPUParticles2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _process(delta: float) -> void:
	_t += delta
	if _title:
		_title.rotation = sin(_t * 2.0) * 0.02
	queue_redraw()


## Fills the tiles, picks the buttons for this build and plays the intro.
func show_screen(data: Dictionary) -> void:
	stats = data
	for tile in TILES:
		var label := find_child("Value_" + tile[0], true, false) as Label
		if label:
			label.text = _value_text(tile[0])
	wishlist_button.visible = Platform.has_store_page()
	quit_button.visible = not OS.has_feature("web")
	show()
	_title.pivot_offset = _title.size / 2.0
	_title.scale = Vector2(2.4, 2.4)
	_title.modulate.a = 0.0
	_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(_title, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.3)
	tw.tween_callback(_confetti.restart)
	Audio.play(&"sweep")
	Audio.play_music(&"menu")
	first_button().grab_focus()


## The button that gets focus first (WISHLIST when there is a store page).
func first_button() -> BouncyButton:
	return wishlist_button if wishlist_button.visible else title_button


func _value_text(key: String) -> String:
	match key:
		"village_level":
			return "Lv %d" % int(stats.get(key, 1))
		"best_combo":
			var combo := int(stats.get(key, 0))
			return "%dx" % combo if combo > 0 else "-"
	return MetaStyle.thousands(int(stats.get(key, 0)))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event is InputEventMouse:
		return
	var key := event as InputEventKey
	if key and key.keycode in PASS_KEYS:
		return
	for action in PASS_ACTIONS:
		if event.is_action(action):
			return
	# Nothing else reaches the game underneath (pause, town menu, quick save, skip...).
	get_viewport().set_input_as_handled()


# --- Build --------------------------------------------------------------------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.05, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_confetti = _make_confetti()
	add_child(_confetti)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)

	_title = MetaStyle.label("THANKS FOR PLAYING!", 104, MetaStyle.GOLD, true, 22)
	_title.name = "Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	_title.add_theme_constant_override("shadow_offset_y", 8)
	column.add_child(_title)
	var sub := MetaStyle.label(tr("You reached the end of the %s demo.") % GameConfig.GAME_TITLE, 38, MetaStyle.CREAM, true, 9)
	sub.name = "Subtitle"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(sub)

	var panel := PanelContainer.new()
	_panel = panel
	panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.GOLD.darkened(0.3), Color(0.14, 0.1, 0.08, 0.97), 28, 6))
	panel.custom_minimum_size = Vector2(1280, 0)
	column.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 14)
	panel.add_child(inner)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 14)
	inner.add_child(grid)
	for tile in TILES:
		grid.add_child(_make_tile(tile[0], tile[1], tile[2]))

	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 8)
	inner.add_child(sep)
	inner.add_child(MetaStyle.label("IN THE FULL GAME", 32, MetaStyle.GOLD, true, 8))
	var run_nights := soft_config_int("RUN_NIGHTS", 10)
	for line in FULL_GAME_LINES:
		var text: String = tr(line) % run_nights if "%d" in line else tr(line)
		var l := MetaStyle.label("•  " + text, 27, MetaStyle.CREAM, false, 6)
		inner.add_child(l)
	var saved := MetaStyle.label("Your village is saved: the full game picks up right where you left off.", 24, Color(0.75, 1, 0.7), false, 6)
	saved.name = "SavedNote"
	inner.add_child(saved)

	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 26)
	column.add_child(buttons)
	wishlist_button = MetaStyle.make_button("WISHLIST NOW", MetaStyle.GREEN, 46, Vector2(440, 104))
	wishlist_button.name = "WishlistButton"
	wishlist_button.breathe = true
	wishlist_button.pressed.connect(_on_wishlist)
	buttons.add_child(wishlist_button)
	title_button = MetaStyle.make_button("TITLE", MetaStyle.YELLOW, 36, Vector2(260, 92))
	title_button.name = "TitleButton"
	title_button.pressed.connect(_on_title)
	buttons.add_child(title_button)
	quit_button = MetaStyle.make_button("QUIT", MetaStyle.RED, 36, Vector2(220, 92))
	quit_button.name = "QuitButton"
	quit_button.pressed.connect(_on_quit)
	buttons.add_child(quit_button)
	status_label = MetaStyle.label("", 24, MetaStyle.CREAM, false, 6)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(status_label)


func _make_tile(key: String, caption: String, icon_path: String) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", MetaStyle.panel_box(Color(0.05, 0.03, 0.02), Color(0.22, 0.16, 0.12, 0.95), 18, 3))
	box.custom_minimum_size = Vector2(400, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(64, 64)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)
	row.add_child(icon)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	row.add_child(v)
	var value := MetaStyle.label("0", 46, Color.WHITE, true, 10)
	value.name = "Value_" + key
	v.add_child(value)
	v.add_child(MetaStyle.label(caption, 24, MetaStyle.CREAM, false, 5))
	return box


func _make_confetti() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = Fx.TEX_PETAL
	p.amount = 120
	p.lifetime = 3.4
	p.one_shot = true
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(960, 10)
	p.position = Vector2(960, -20)
	p.direction = Vector2(0, 1)
	p.spread = 30.0
	p.gravity = Vector2(0, 260)
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 360.0
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.1
	var hues := Gradient.new()
	hues.colors = PackedColorArray([Color(1, 0.3, 0.3), Color(1, 0.85, 0.2), Color(0.4, 0.9, 0.4), Color(0.35, 0.6, 1)])
	hues.offsets = PackedFloat32Array([0.0, 0.33, 0.66, 1.0])
	p.color_initial_ramp = hues
	p.emitting = false
	return p


func _draw() -> void:
	# Slowly turning sunburst behind the panel (results-screen style).
	var c := Vector2(size.x / 2.0, size.y * 0.36)
	var r := size.length()
	for i in 18:
		var a0 := _t * 0.1 + TAU * i / 18.0
		var a1 := a0 + TAU / 36.0
		draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a0) * r, c + Vector2.from_angle(a1) * r]),
			Color(1, 0.75, 0.3, 0.05))


# --- Buttons ------------------------------------------------------------------------

func _on_wishlist() -> void:
	Playtest.note("demo end: WISHLIST clicked")  # i18n-skip
	Platform.open_store_page()
	status_label.text = "Opening the store page... thank you!"


func _on_title() -> void:
	get_tree().paused = false
	TimeManager.stop()
	get_tree().change_scene_to_file(TITLE_SCENE)


func _on_quit() -> void:
	Playtest.end_session("demo_end")
	get_tree().quit()


## An int constant from GameConfig that another stream may add (e.g. RUN_NIGHTS),
## read without naming it in code, so this compiles before and after the merge.
static func soft_config_int(const_name: String, fallback: int) -> int:
	var script := load("res://data/game_config.gd") as Script
	var value: Variant = script.get_script_constant_map().get(const_name, fallback) if script else fallback
	return int(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else fallback
