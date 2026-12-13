extends Control
## First screen. Continue (load save), New Game, Quit.
## Golden-hour sky (the overworld's sky shader), fireflies, the bouncing logo
## and the two mushrooms glaring at each other. Plays the day theme.

const MAIN_SCENE := "res://scenes/main/main.tscn"
const SKY_SHADER := preload("res://assets/shaders/sky.gdshader")
const GROUND_SHADER := preload("res://assets/shaders/ground.gdshader")
const NOISE := preload("res://assets/sprites/fx/noise.png")
const VIGNETTE_SHADER := preload("res://assets/shaders/vignette.gdshader")
## Warm evening light over the ground and buildings.
const GOLDEN_HOUR := Color(0.96, 0.84, 0.72)

@onready var continue_button: Button = %ContinueButton
@onready var new_game_button: Button = %NewGameButton
@onready var quit_button: Button = %QuitButton
@onready var version_label: Label = %VersionLabel
@onready var save_info: Label = %SaveInfo
@onready var hero: TextureRect = %Hero
@onready var villain: TextureRect = %Villain
@onready var tagline: Label = %Tagline

var _t: float = 0.0
var _sky_mat: ShaderMaterial
var _leaving: bool = false


func _ready() -> void:
	get_tree().paused = false
	TimeManager.stop()
	_build_backdrop()
	continue_button.disabled = not SaveManager.has_save()
	continue_button.visible = not continue_button.disabled
	continue_button.pressed.connect(_on_continue)
	new_game_button.pressed.connect(_on_new_game)
	quit_button.pressed.connect(get_tree().quit)
	version_label.text = "v%s" % ProjectSettings.get_setting("application/config/version", "0.0.0")
	_show_save_info()
	(continue_button if continue_button.visible else new_game_button).grab_focus()
	Audio.play_music(&"day")
	_intro()


func _process(delta: float) -> void:
	_t += delta
	# The two rivals bounce, the hero a little eager, the villain smug.
	hero.position.y = 740.0 - absf(sin(_t * 4.2)) * 16.0
	hero.rotation = sin(_t * 4.2) * 0.06
	villain.position.y = 740.0 - absf(sin(_t * 3.1 + 1.0)) * 10.0
	villain.rotation = -sin(_t * 3.1 + 1.0) * 0.05
	tagline.modulate.a = 0.85 + 0.15 * sin(_t * 2.0)
	# Very slow drift so the hills and clouds feel alive.
	_sky_mat.set_shader_parameter("cam_rect", Vector4(_t * 6.0, 0.0, 1920.0, 1080.0))


func _build_backdrop() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	_sky_mat.set_shader_parameter("noise_tex", NOISE)
	_sky_mat.set_shader_parameter("horizon_y", 380.0)
	_sky_mat.set_shader_parameter("darkness", 0.28)
	_sky_mat.set_shader_parameter("sunset", 0.95)
	_sky_mat.set_shader_parameter("phase_progress", 0.9)
	%Sky.material = _sky_mat
	var ground_mat := ShaderMaterial.new()
	ground_mat.shader = GROUND_SHADER
	ground_mat.set_shader_parameter("noise_tex", NOISE)
	%Ground.material = ground_mat
	%Ground.modulate = GOLDEN_HOUR
	%Scene.modulate = GOLDEN_HOUR

	var motes := CPUParticles2D.new()
	motes.amount = 50
	motes.lifetime = 6.0
	motes.preprocess = 6.0
	motes.texture = Fx.TEX_SOFT
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(980, 360)
	motes.position = Vector2(960, 720)
	motes.direction = Vector2(1, -0.3)
	motes.spread = 60.0
	motes.gravity = Vector2.ZERO
	motes.initial_velocity_min = 10.0
	motes.initial_velocity_max = 30.0
	motes.tangential_accel_min = -20.0
	motes.tangential_accel_max = 20.0
	motes.scale_amount_min = 0.08
	motes.scale_amount_max = 0.18
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	var c := Color(1.0, 0.92, 0.5)
	grad.colors = PackedColorArray([Color(c, 0.0), c, c, Color(c, 0.0)])
	motes.color_ramp = grad
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	motes.material = mat
	%Scene.add_child(motes)

	var vignette := ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vmat := ShaderMaterial.new()
	vmat.shader = VIGNETTE_SHADER
	vmat.set_shader_parameter("strength", 0.4)
	vignette.material = vmat
	%Scene.add_child(vignette)


func _show_save_info() -> void:
	var info := SaveManager.peek_save()
	if info.is_empty():
		save_info.text = ""
		return
	var text := "Saved game: Day %d  -  %d coins" % [info.day, info.coins]
	if info.nights_survived > 0:
		text += "  -  %d nights survived" % info.nights_survived
	if info.best_combo >= 2:
		text += "  -  best combo %d" % info.best_combo
	save_info.text = text


## Buttons slide up one after another.
func _intro() -> void:
	var i := 0
	for button: Control in [continue_button, new_game_button, quit_button]:
		if not button.visible:
			continue
		button.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_interval(0.5 + i * 0.1)
		tween.tween_property(button, "modulate:a", 1.0, 0.25)
		i += 1


func _on_continue() -> void:
	if _leaving:
		return
	TimeManager.reset()
	if SaveManager.load_game():
		_leave()


func _on_new_game() -> void:
	if _leaving:
		return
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
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fade)
	var tween := create_tween()
	tween.tween_property(fade, "color:a", 1.0, 0.3)
	tween.tween_callback(func() -> void: get_tree().change_scene_to_file(MAIN_SCENE))
