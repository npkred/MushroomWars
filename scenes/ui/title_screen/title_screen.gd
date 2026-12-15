extends Control
## First screen, Miniclip style: the bouncing logo, a giant PLAY button
## (CONTINUE when there is a save, with NEW GAME under it), MEDALS, HOW TO PLAY
## and QUIT, plus a records plaque (high score, best level, best day from the
## Arcade's records file; medal count). Golden-hour sky, the two rivals glaring
## at each other, fireflies and sparkles. Plays the menu theme.
## v0.9 RUN: PLAY without a save and NEW GAME open the NEW RUN panel (grudge level,
## SOLO / CO-OP / VERSUS, legacy bonuses, START); LEGACY opens the legacy unlocks; the
## results screen's NEW RUN comes back here with Legacy.open_new_run_panel set. A DEMO
## ribbon in demo builds (OS feature "demo", or demo_override for shots/tests).
## v0.10 SAVE: CONTINUE loads the current save slot (SaveManager.current_slot); the button
## under it is SAVE SLOTS now (still called new_game_button): a card per slot with
## CONTINUE / NEW RUN / DELETE (SaveSlotsPanel). A new run replaces its slot's old save.

const MAIN_SCENE := "res://scenes/main/main.tscn"
const TERRAIN_SHADER := preload("res://assets/shaders/terrain.gdshader")
const NOISE := preload("res://assets/sprites/fx/noise.png")
const VIGNETTE_SHADER := preload("res://assets/shaders/vignette.gdshader")
const TWINKLE := preload("res://assets/sprites/fx/twinkle.png")
## Warm evening light over the ground and buildings.
const GOLDEN_HOUR := Color(0.96, 0.84, 0.72)
## Top edge of the rival portraits (their feet sit at y 1000).
const HERO_TOP := 580.0

@onready var play_button: BouncyButton = %PlayButton
@onready var new_game_button: BouncyButton = %NewGameButton
@onready var legacy_button: BouncyButton = %LegacyButton
@onready var medals_button: BouncyButton = %MedalsButton
@onready var how_to_button: BouncyButton = %HowToButton
@onready var quit_button: BouncyButton = %QuitButton
@onready var settings_button: BouncyButton = %SettingsButton
@onready var version_label: Label = %VersionLabel
@onready var records_panel: PanelContainer = %Records
@onready var hero: TextureRect = %Hero
@onready var villain: TextureRect = %Villain
@onready var tagline: Label = %Tagline
@onready var logo: TitleLogo = %Logo
@onready var popups: Control = %Popups
@onready var menu: VBoxContainer = %Menu

## The values on the records plaque (tests read these).
var records: Dictionary = {}
var has_save: bool = false
var high_score_label: Label
var medal_count_label: Label

var _t: float = 0.0
var _vs: Label
var _sky_mat: ShaderMaterial
var _leaving: bool = false
var _sticker: Control
## v0.9 RUN: the open NEW RUN panel / LEGACY screen (tests read them).
var new_run_panel: NewRunPanel
var legacy_screen: LegacyScreen
## v0.10 SAVE: the open SAVE SLOTS panel, and the slot the NEW RUN panel was opened for
## (0 = the current slot).
var slots_panel: SaveSlotsPanel
var _new_run_slot: int = 0
## Shots/tests: show the demo ribbon without the "demo" feature.
static var demo_override: bool = false


func _ready() -> void:
	get_tree().paused = false
	TimeManager.stop()
	Medals.flush()
	_refresh_footer()
	Events.input_device_changed.connect(func(_p: int, _pad: bool) -> void: _refresh_footer())
	Events.controls_changed.connect(_refresh_footer)
	_build_backdrop()
	_style_buttons()
	tagline.text = GameConfig.GAME_TAGLINE
	_refresh_slots()
	_refresh_legacy_button()
	Events.legacy_changed.connect(_on_legacy_changed)
	play_button.pressed.connect(_on_play)
	new_game_button.pressed.connect(_on_new_game)
	legacy_button.pressed.connect(open_legacy)
	medals_button.pressed.connect(_open_medals)
	how_to_button.pressed.connect(_open_how_to)
	settings_button.pressed.connect(_open_settings)
	quit_button.pressed.connect(get_tree().quit)
	logo.poked.connect(func() -> void: Medals.bump("logo_pokes"))
	version_label.text = "v%s" % ProjectSettings.get_setting("application/config/version", "0.0.0")
	_build_records()
	_add_new_sticker()
	if OS.has_feature("demo") or demo_override:
		_add_demo_ribbon()
	play_button.grab_focus()
	Audio.play_music(&"menu")
	_intro()
	if Legacy.open_new_run_panel:
		Legacy.open_new_run_panel = false
		open_new_run.call_deferred()


## CONTINUE's second line: where the saved run stands (SaveManager.peek_save()).
static func continue_text(info: Dictionary) -> String:
	var day := int(info.get("day", 1))
	var nights := int(info.get("nights", GameConfig.RUN_NIGHTS))
	var text := (String(TranslationServer.translate("Endless  -  day %d")) % day) if bool(info.get("won", false)) else (String(TranslationServer.translate("Night %d / %d")) % [mini(day, nights), nights])
	var grudge := int(info.get("grudge", 0))
	if grudge > 0:
		text += String(TranslationServer.translate("  -  grudge %d")) % grudge
	return text + String(TranslationServer.translate("  -  %d coins")) % int(info.get("coins", 0))


func _on_legacy_changed(_points: int) -> void:
	_refresh_legacy_button()


func _refresh_legacy_button() -> void:
	legacy_button.text = tr("LEGACY  %d") % Legacy.points if Legacy.points > 0 else "LEGACY"


func _process(delta: float) -> void:
	_t += delta
	# The two rivals bounce, the hero a little eager, the villain smug.
	hero.position.y = HERO_TOP - absf(sin(_t * 4.2)) * 16.0
	hero.rotation = sin(_t * 4.2) * 0.06
	villain.position.y = HERO_TOP - absf(sin(_t * 3.1 + 1.0)) * 10.0
	villain.rotation = -sin(_t * 3.1 + 1.0) * 0.05
	var pulse := 1.0 + 0.08 * absf(sin(_t * 3.4))
	_vs.scale = Vector2(pulse, pulse)
	_vs.rotation = sin(_t * 1.9) * 0.08
	tagline.modulate.a = 0.85 + 0.15 * sin(_t * 2.0)
	if _sticker:
		_sticker.queue_redraw()
	# (The sky's clouds drift on their own; panning it would slide the mountains.)


func _style_buttons() -> void:
	MetaStyle.style_button(play_button, MetaStyle.GREEN, 78, 30, 26)
	MetaStyle.style_button(new_game_button, MetaStyle.WOOD.lightened(0.15), 30, 18)
	MetaStyle.style_button(legacy_button, MetaStyle.PURPLE.darkened(0.1), 30, 18)
	MetaStyle.style_button(medals_button, MetaStyle.YELLOW, 34, 20)
	MetaStyle.style_button(how_to_button, MetaStyle.BLUE, 34, 20)
	MetaStyle.style_button(settings_button, MetaStyle.PURPLE, 34, 20)
	MetaStyle.style_button(quit_button, MetaStyle.RED, 34, 20)


func _build_backdrop() -> void:
	# v0.6: the in-game sky and terrain (stream A4) at golden hour. The screen
	# shows world x 0..1920, y 0..1080, so the road runs where it does in game.
	_sky_mat = Atmosphere.make_sky_material(0.28, 0.95, Vector2(1500, 330))
	%Sky.material = _sky_mat
	%Ground.texture = null
	var terrain_mat := ShaderMaterial.new()
	terrain_mat.shader = TERRAIN_SHADER
	terrain_mat.set_shader_parameter("grass_tex", load("res://assets/sprites/terrain/grass.png"))
	terrain_mat.set_shader_parameter("dirt_tex", load("res://assets/sprites/terrain/dirt.png"))
	terrain_mat.set_shader_parameter("cobble_tex", load("res://assets/sprites/terrain/cobble.png"))
	terrain_mat.set_shader_parameter("soil_tex", load("res://assets/sprites/terrain/soil.png"))
	terrain_mat.set_shader_parameter("noise_tex", load("res://assets/sprites/terrain/cloud_noise.png"))
	terrain_mat.set_shader_parameter("darkness", 0.0)
	terrain_mat.set_shader_parameter("cobble_x", Vector2(-9000.0, -8000.0))  # plain dirt road
	var haze: Color = _sky_mat.get_shader_parameter("sky_hor")
	terrain_mat.set_shader_parameter("haze_color", Vector3(haze.r, haze.g, haze.b))
	var terrain := Sprite2D.new()
	terrain.name = "Terrain"
	terrain.texture = load(Terrain.MASK_PATH)
	terrain.centered = false
	terrain.position = Terrain.MASK_ORIGIN
	terrain.scale = Vector2.ONE * Terrain.MASK_SCALE
	terrain.material = terrain_mat
	%Ground.add_child(terrain)
	%Ground.modulate = GOLDEN_HOUR
	%Scene.modulate = GOLDEN_HOUR

	var motes := _particles(Fx.TEX_SOFT, 50, 6.0, Vector2(980, 360), Vector2(960, 720), Color(1.0, 0.92, 0.5))
	motes.preprocess = 6.0
	motes.direction = Vector2(1, -0.3)
	motes.spread = 60.0
	motes.initial_velocity_min = 10.0
	motes.initial_velocity_max = 30.0
	motes.tangential_accel_min = -20.0
	motes.tangential_accel_max = 20.0
	motes.scale_amount_min = 0.08
	motes.scale_amount_max = 0.18
	%Scene.add_child(motes)

	# Sparkles twinkling around the logo.
	var sparkles := _particles(TWINKLE, 18, 1.6, Vector2(560, 130), Vector2(960, 170), Color(1, 0.97, 0.8))
	sparkles.preprocess = 2.0
	sparkles.initial_velocity_min = 0.0
	sparkles.initial_velocity_max = 8.0
	sparkles.angular_velocity_min = -90.0
	sparkles.angular_velocity_max = 90.0
	sparkles.scale_amount_min = 0.25
	sparkles.scale_amount_max = 0.65
	add_child(sparkles)
	move_child(sparkles, %Logo.get_index())

	# "VS" between the two rivals.
	_vs = MetaStyle.label("VS", 92, MetaStyle.GOLD, true, 20)
	_vs.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	_vs.add_theme_constant_override("shadow_offset_y", 8)
	_vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vs.size = Vector2(200, 110)
	_vs.pivot_offset = _vs.size / 2.0
	_vs.position = Vector2(860, 872)
	add_child(_vs)
	move_child(_vs, %Scene.get_index() + 1)

	var vignette := ColorRect.new()
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vmat := ShaderMaterial.new()
	vmat.shader = VIGNETTE_SHADER
	vmat.set_shader_parameter("strength", 0.4)
	vignette.material = vmat
	%Scene.add_child(vignette)


func _particles(tex: Texture2D, amount: int, lifetime: float, extents: Vector2, pos: Vector2, color: Color) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.texture = tex
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = extents
	p.position = pos
	p.gravity = Vector2.ZERO
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	grad.colors = PackedColorArray([Color(color, 0.0), color, color, Color(color, 0.0)])
	p.color_ramp = grad
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	return p


## High score / best level / best day (Arcade records file) + medals.
func _build_records() -> void:
	for child in records_panel.get_children():
		child.queue_free()
	records = Medals.read_records()
	var sb := MetaStyle.panel_box(MetaStyle.GOLD.darkened(0.3), Color(0.15, 0.1, 0.07, 0.9), 24, 5)
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	records_panel.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	records_panel.add_child(row)
	var score := int(records.high_score)
	high_score_label = _record_block(row, &"gold", &"trophy", "HIGH SCORE", MetaStyle.thousands(score) if score > 0 else "---")
	_record_block(row, &"silver", &"star", "BEST LEVEL", str(records.best_level) if int(records.best_level) > 0 else "---")
	_record_block(row, &"bronze", &"moon", "BEST DAY", str(records.best_day) if int(records.best_day) > 0 else "---")
	medal_count_label = _record_block(row, &"platinum", &"gem", "MEDALS", "%d/%d" % [Medals.get_unlocked_count(), MedalCatalog.size()])


func _record_block(row: HBoxContainer, tier: StringName, icon: StringName, caption: String, value: String) -> Label:
	var block := HBoxContainer.new()
	block.add_theme_constant_override("separation", 8)
	row.add_child(block)
	var badge := TextureRect.new()
	badge.custom_minimum_size = Vector2(70, 70)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.texture = MedalCatalog.get_icon({"tier": tier, "icon": icon})
	block.add_child(badge)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	block.add_child(v)
	v.add_child(MetaStyle.label(caption, 17, MetaStyle.CREAM.darkened(0.1), true, 5))
	var value_label := MetaStyle.label(value, 36, MetaStyle.GOLD if tier == &"gold" else Color.WHITE, true, 9)
	value_label.name = caption.replace(" ", "")
	v.add_child(value_label)
	return value_label


## Buttons pop in one after another (BouncyButton springs back from a small scale).
func _intro() -> void:
	var i := 0
	for item: Control in [play_button, new_game_button, legacy_button, medals_button, how_to_button, settings_button, quit_button, records_panel]:
		if not item.visible:
			continue
		item.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_interval(0.45 + i * 0.08)
		tween.tween_callback(func() -> void:
			if item is BouncyButton:
				item.scale = Vector2(0.4, 0.4)
				(item as BouncyButton)._wobble = 1.0)
		tween.tween_property(item, "modulate:a", 1.0, 0.15)
		i += 1


func _open_medals() -> void:
	var screen := MedalsScreen.create()
	screen.closed.connect(func() -> void:
		_build_records()
		medals_button.grab_focus())
	popups.add_child(screen)


func _open_how_to() -> void:
	var screen := HowToPlay.create()
	screen.closed.connect(how_to_button.grab_focus)
	popups.add_child(screen)


## A spinning "NEW!" starburst next to the logo: what the version added (v0.9: the run).
func _add_new_sticker() -> void:
	var sticker := Control.new()
	sticker.name = "NewSticker"
	sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sticker.position = Vector2(1330, 250)
	add_child(sticker)
	move_child(sticker, logo.get_index() + 1)
	sticker.draw.connect(func() -> void:
		var pulse := 1.0 + 0.06 * sin(_t * 5.0)
		sticker.draw_set_transform(Vector2.ZERO, 0.18 + sin(_t * 1.7) * 0.05, Vector2(pulse, pulse))
		var star := PackedVector2Array()
		for i in 28:
			star.append(Vector2.from_angle(_t * 0.4 + TAU * i / 28.0) * (96.0 if i % 2 == 0 else 80.0))
		sticker.draw_colored_polygon(star, MetaStyle.INK)
		var inner := PackedVector2Array()
		for p in star:
			inner.append(p * 0.9)
		sticker.draw_colored_polygon(inner, MetaStyle.YELLOW)
		sticker.draw_circle(Vector2.ZERO, 62.0, MetaStyle.GOLD.lightened(0.2))
		for row in [["NEW!", -18.0, 40, MetaStyle.RED], ["WIN THE", 14.0, 24, MetaStyle.INK], ["FEUD!", 40.0, 24, MetaStyle.INK]]:
			var fs: int = row[2]
			if row[0] == "NEW!":
				sticker.draw_string_outline(MetaStyle.TITLE_FONT, Vector2(-90, row[1]), sticker.tr(row[0]), HORIZONTAL_ALIGNMENT_CENTER, 180, fs, 8, MetaStyle.INK)
			sticker.draw_string(MetaStyle.TITLE_FONT, Vector2(-90, row[1]), sticker.tr(row[0]), HORIZONTAL_ALIGNMENT_CENTER, 180, fs, row[3])
		sticker.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE))
	_sticker = sticker


func _open_settings() -> void:
	var screen := SettingsPanel.create()
	screen.closed.connect(settings_button.grab_focus)
	popups.add_child(screen)


## v0.9 RUN: a diagonal DEMO ribbon across the top-left corner.
func _add_demo_ribbon() -> void:
	var ribbon := Control.new()
	ribbon.name = "DemoRibbon"
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.position = Vector2(0, 0)
	add_child(ribbon)
	move_child(ribbon, popups.get_index())
	ribbon.draw.connect(func() -> void:
		ribbon.draw_set_transform(Vector2(150, 150), -PI / 4.0, Vector2.ONE)
		var r := Rect2(Vector2(-300, -38), Vector2(600, 76))
		ribbon.draw_rect(r.grow(5), MetaStyle.INK)
		ribbon.draw_rect(r, MetaStyle.RED)
		ribbon.draw_rect(Rect2(r.position + Vector2(0, 8), Vector2(r.size.x, 4)), Color(1, 1, 1, 0.35))
		ribbon.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 12), Vector2(r.size.x, 4)), Color(1, 1, 1, 0.35))
		var fs := 46
		ribbon.draw_string_outline(MetaStyle.TITLE_FONT, Vector2(-300, 17), ribbon.tr("DEMO"), HORIZONTAL_ALIGNMENT_CENTER, 600, fs, 10, MetaStyle.INK)
		ribbon.draw_string(MetaStyle.TITLE_FONT, Vector2(-300, 17), ribbon.tr("DEMO"), HORIZONTAL_ALIGNMENT_CENTER, 600, fs, Color(1, 0.97, 0.85))
		ribbon.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE))


func _on_play() -> void:
	if _leaving:
		return
	if not has_save:
		open_new_run(play_button)
		return
	TimeManager.reset()
	if SaveManager.load_game():
		_leave()


func _on_new_game() -> void:
	open_slots()


## v0.10 SAVE: what the big button and SAVE SLOTS show for the slots as they are now.
func _refresh_slots() -> void:
	SaveManager.use_best_slot()
	has_save = SaveManager.has_save()
	if has_save:
		play_button.text = "CONTINUE"
		var where := continue_text(SaveManager.peek_save())
		if SaveManager.current_slot != 1 or SaveManager.used_slots().size() > 1:
			where = tr("Slot %d") % SaveManager.current_slot + "  -  " + where
		play_button.subtitle = where
	else:
		play_button.text = "PLAY"
		play_button.subtitle = "Start a new run"
	new_game_button.text = "SAVE SLOTS"
	new_game_button.visible = has_save or SaveManager.has_any_save()


## v0.10 SAVE: the SAVE SLOTS panel (a card per slot: CONTINUE / NEW RUN / DELETE).
func open_slots() -> void:
	if _leaving or slots_panel != null or new_run_panel != null:
		return
	slots_panel = SaveSlotsPanel.create()
	slots_panel.continue_picked.connect(_on_slot_continue)
	slots_panel.new_run_picked.connect(_on_slot_new_run)
	slots_panel.closed.connect(func() -> void:
		slots_panel = null
		_refresh_slots()
		(new_game_button if new_game_button.visible else play_button).grab_focus())
	popups.add_child(slots_panel)
	UiKit.cue(&"ui_open")


func _on_slot_continue(slot: int) -> void:
	slots_panel = null
	if _leaving:
		return
	SaveManager.set_slot(slot)
	TimeManager.reset()
	if SaveManager.load_game():
		_leave()
	else:
		_refresh_slots()
		play_button.grab_focus()


func _on_slot_new_run(slot: int) -> void:
	slots_panel = null
	_refresh_slots()
	_new_run_slot = slot
	open_new_run(new_game_button if new_game_button.visible else play_button)


## v0.9 RUN: the NEW RUN panel (grudge, players, legacy bonuses); START starts the game.
func open_new_run(back_focus: Control = null) -> void:
	if _leaving or new_run_panel != null:
		return
	if back_focus == null:
		back_focus = new_game_button if has_save else play_button
	new_run_panel = NewRunPanel.create()
	new_run_panel.started.connect(start_new_run)
	new_run_panel.closed.connect(func() -> void:
		new_run_panel = null
		_new_run_slot = 0
		if is_instance_valid(back_focus) and back_focus.is_visible_in_tree():
			back_focus.grab_focus())
	popups.add_child(new_run_panel)
	UiKit.cue(&"ui_open")


## v0.9 RUN: the LEGACY screen (spend legacy points on unlocks).
func open_legacy() -> void:
	if _leaving or legacy_screen != null:
		return
	legacy_screen = LegacyScreen.create()
	legacy_screen.closed.connect(func() -> void:
		legacy_screen = null
		_refresh_legacy_button()
		legacy_button.grab_focus())
	popups.add_child(legacy_screen)
	UiKit.cue(&"ui_open")


## A fresh run from the setup the NEW RUN panel gave GameState.prepare_run().
func start_new_run() -> void:
	new_run_panel = null
	if _leaving:
		return
	# v0.10 SAVE: the run goes to the slot it was started for, and replaces that slot's
	# old save right now (not only at the first autosave).
	if _new_run_slot > 0:
		SaveManager.set_slot(_new_run_slot)
	SaveManager.delete_save()
	GameState.reset()
	Progress.reset()
	Arcade.reset()
	TimeManager.reset()
	SaveManager.clear_pending()
	_leave()


func _leave() -> void:
	_leaving = true
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fade)
	var tween := create_tween()
	tween.tween_property(fade, "color:a", 1.0, 0.3)
	tween.tween_callback(func() -> void: get_tree().change_scene_to_file(MAIN_SCENE))


## v0.9: the footer shows the menu buttons of a gamepad while one is in use.
func _refresh_footer() -> void:
	var footer := get_node_or_null("Footer") as Label
	if footer == null:
		return
	if not footer.has_meta("keyboard_text"):
		footer.set_meta("keyboard_text", footer.text)
	if Controls.using_pad(1):
		footer.text = tr("D-pad / L-stick  choose  -  A  select  -  B  back  -  In game: R-stick aim, %s attack, %s interact, %s roll") % [
			Controls.prompt(&"attack"), Controls.prompt(&"interact"), Controls.prompt(&"dodge")]
	else:
		footer.text = footer.get_meta("keyboard_text")
