extends CanvasLayer
## Full-screen effects between the world and the HUD:
## - assets/shaders/vignette.gdshader: soft dark corners (stronger at night), a
##   red pulse when you get hurt, a red rim under the blood moon, and warm light
##   rays + golden haze streaming from the sun at dusk and dawn.
## - a WorldEnvironment (canvas background) for colour grading (saturation,
##   contrast) and glow, per time of day (GameConfig GRADE_*). It only touches
##   canvas layers up to this one (world, sky, this overlay), never the HUD.

const VIGNETTE_SHADER := preload("res://assets/shaders/vignette.gdshader")
const NOISE := preload("res://assets/sprites/terrain/cloud_noise.png")
const DAY_STRENGTH := 0.18
const NIGHT_STRENGTH := 0.45
## Dusk/dawn light rays at full golden hour (0..1).
const RAYS := 0.55

var _mat: ShaderMaterial
var _hurt: float = 0.0
var _env: Environment


func _ready() -> void:
	layer = 2
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = VIGNETTE_SHADER
	_mat.set_shader_parameter("noise_tex", NOISE)
	rect.material = _mat
	add_child(rect)
	Events.player_hurt.connect(func(_a: int) -> void: _hurt = 1.0)

	_env = Environment.new()
	_env.background_mode = Environment.BG_CANVAS
	_env.background_canvas_max_layer = layer
	_env.glow_enabled = true
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_env.glow_bloom = 0.0
	_env.adjustment_enabled = true
	var world_env := WorldEnvironment.new()
	world_env.name = "Grading"
	world_env.environment = _env
	add_child(world_env)
	_process(0.0)


func _process(delta: float) -> void:
	_hurt = maxf(0.0, _hurt - delta * 2.2)
	var dark := WorldMood.darkness()
	var player = get_tree().get_first_node_in_group("player")
	var indoors: bool = player != null and player.current_interior != null
	var sunset := 0.0 if indoors else WorldMood.sunset()
	if indoors:
		dark = 0.3
	_mat.set_shader_parameter("strength", lerpf(DAY_STRENGTH, NIGHT_STRENGTH, dark))
	_mat.set_shader_parameter("hurt", _hurt * _hurt)
	_mat.set_shader_parameter("blood", 1.0 if GameState.is_blood_moon() else 0.0)

	# Light rays from the sun (it may be off screen).
	var vp := get_viewport()
	var inv := vp.get_canvas_transform().affine_inverse()
	var top_left := inv * Vector2.ZERO
	var cam := Rect2(top_left, inv * vp.get_visible_rect().size - top_left)
	var sun := WorldMood.sun_position(cam)
	var size := vp.get_visible_rect().size
	_mat.set_shader_parameter("sun_uv", (sun - cam.position) / cam.size)
	_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_mat.set_shader_parameter("rays", sunset * RAYS * (1.0 - WorldMood.blood()))
	_mat.set_shader_parameter("ray_color", Color(1.0, 0.72, 0.42) if not WorldMood.is_dawn() else Color(1.0, 0.8, 0.62))

	# Grading + glow.
	var g: Vector4
	if indoors:
		g = GameConfig.GRADE_INDOORS
	else:
		var night := GameConfig.GRADE_BLOOD if WorldMood.blood() > 0.0 else GameConfig.GRADE_NIGHT
		g = GameConfig.GRADE_DAY.lerp(night, dark).lerp(GameConfig.GRADE_DUSK, sunset)
	_env.adjustment_saturation = g.x
	_env.adjustment_contrast = g.y
	_env.glow_intensity = g.z
	_env.glow_hdr_threshold = g.w


## The grading environment (for tests).
func get_grading_environment() -> Environment:
	return _env
