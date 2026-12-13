class_name Atmosphere
extends Node2D
## The overworld's mood: animated sky, floating pollen by day, fireflies by
## night and butterflies. Everything is created in code.
##
##   SkyLayer   CanvasLayer (layer -1) with the sky shader
##              (assets/shaders/overworld_sky.gdshader): gradient, sun / moon,
##              stars, lit cumulus, god rays at dusk and dawn, snowy blue
##              mountains, forested hills + tree line.
##              The meadow (Terrain) covers it below the crest.
##   Particles  follow the camera; pollen by day, fireflies by night.
## The sky palette lives here (horizon_color() is also the Terrain's haze), the
## sun/moon positions and tint in WorldMood. Hidden while the player is inside
## a room (interiors are in the same world).

const SKY_SHADER := preload("res://assets/shaders/overworld_sky.gdshader")
const CLOUD_NOISE := preload("res://assets/sprites/terrain/cloud_noise.png")
const BUTTERFLY_HOMES: Array[Vector2] = [Vector2(330, 760), Vector2(-190, 700), Vector2(-440, 760),
	Vector2(-960, 640), Vector2(700, 640), Vector2(1500, 620), Vector2(1160, 790), Vector2(-1300, 700)]
## Below this world y the sky is always hidden by the meadow: not drawn.
const SKY_BOTTOM_Y := 470.0

## Sky gradient (top, middle, horizon) for each mood.
const DAY := [Color(0.16, 0.39, 0.78), Color(0.38, 0.62, 0.9), Color(0.77, 0.88, 0.93)]
const DUSK := [Color(0.2, 0.2, 0.45), Color(0.8, 0.47, 0.47), Color(1.0, 0.66, 0.36)]
const DAWN := [Color(0.24, 0.27, 0.52), Color(0.74, 0.56, 0.66), Color(1.0, 0.74, 0.55)]
const NIGHT := [Color(0.01, 0.015, 0.05), Color(0.03, 0.05, 0.12), Color(0.08, 0.11, 0.21)]
const BLOOD := [Color(0.07, 0.0, 0.02), Color(0.22, 0.02, 0.04), Color(0.46, 0.07, 0.06)]

var _sky_layer: CanvasLayer
var _sky: ColorRect
var _sky_mat: ShaderMaterial
var _pollen: CPUParticles2D
var _fireflies: CPUParticles2D
var _critters: Node2D
var _indoors: bool = false


func _ready() -> void:
	_sky_layer = CanvasLayer.new()
	_sky_layer.name = "SkyLayer"
	_sky_layer.layer = -1
	add_child(_sky_layer)
	_sky = ColorRect.new()
	_sky.name = "Sky"
	_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_mat = make_sky_material(0.0, 0.0)
	_sky.material = _sky_mat
	_sky_layer.add_child(_sky)

	_pollen = _make_particles(44, 7.0, Color(1, 1, 0.92, 0.55), Vector2(0.04, 0.09), false)
	_pollen.direction = Vector2(1, -0.25)
	_pollen.spread = 35.0
	_pollen.initial_velocity_min = 8.0
	_pollen.initial_velocity_max = 24.0
	_fireflies = _make_particles(40, 5.0, Color(0.85, 1.0, 0.45, 1.0), Vector2(0.08, 0.16), true)
	_fireflies.initial_velocity_min = 5.0
	_fireflies.initial_velocity_max = 18.0
	_fireflies.tangential_accel_min = -25.0
	_fireflies.tangential_accel_max = 25.0

	_critters = Node2D.new()
	_critters.name = "Butterflies"
	add_child(_critters)
	for home in BUTTERFLY_HOMES:
		var b := Butterfly.new()
		b.home = home
		_critters.add_child(b)

	Events.area_changed.connect(func(interior: Node) -> void: _indoors = interior != null)
	_update()


func _process(_delta: float) -> void:
	_update()


## Sky gradient for the current mood: [top, middle, horizon].
static func sky_colors() -> Array[Color]:
	var dark := WorldMood.darkness()
	var sunset := WorldMood.sunset()
	var blood := WorldMood.blood()
	var golden: Array = DAWN if WorldMood.is_dawn() else DUSK
	var out: Array[Color] = []
	for i in 3:
		var c: Color = (DAY[i] as Color).lerp(NIGHT[i], dark)
		c = c.lerp(golden[i], sunset * 0.88)
		c = c.lerp(BLOOD[i], blood)
		out.append(c)
	return out


## The sky's colour at the horizon (the far meadow fades into it).
static func horizon_color() -> Color:
	return sky_colors()[2]


## A ready-made overworld sky for screens outside the game world (e.g. the
## title screen): golden hour by default. sun_pos is in the sky's world
## coordinates; set "cam_rect" (world x, y, w, h on screen) to pan it.
static func make_sky_material(darkness: float = 0.28, sunset: float = 0.95,
		sun_pos: Vector2 = Vector2(1500, 330)) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	mat.set_shader_parameter("cloud_tex", CLOUD_NOISE)
	mat.set_shader_parameter("horizon_y", WorldMood.HORIZON_Y)
	mat.set_shader_parameter("cam_rect", Vector4(0, 0, 1920, 1080))
	mat.set_shader_parameter("darkness", darkness)
	mat.set_shader_parameter("sunset", sunset)
	var names := ["sky_top", "sky_mid", "sky_hor"]
	for i in 3:
		var c: Color = (DAY[i] as Color).lerp(NIGHT[i], darkness).lerp(DUSK[i], sunset * 0.88)
		mat.set_shader_parameter(names[i], c)
	mat.set_shader_parameter("sun_pos", sun_pos)
	mat.set_shader_parameter("moon_pos", Vector2(-5000, -5000))
	mat.set_shader_parameter("sun_color", Color(1.0, 0.95, 0.82).lerp(Color(1.0, 0.6, 0.3), sunset))
	return mat


func _update() -> void:
	var vp := get_viewport()
	var inv := vp.get_canvas_transform().affine_inverse()
	var top_left := inv * Vector2.ZERO
	var bottom_right := inv * vp.get_visible_rect().size
	var cam := Rect2(top_left, bottom_right - top_left)
	var dark := WorldMood.darkness()

	# Only draw the part of the screen the meadow can't cover.
	var frac := clampf((SKY_BOTTOM_Y - cam.position.y) / maxf(cam.size.y, 1.0), 0.0, 1.0)
	_sky_layer.visible = not _indoors and frac > 0.0
	_sky.anchor_bottom = frac
	_sky.offset_bottom = 0.0
	var cols := sky_colors()
	_sky_mat.set_shader_parameter("cam_rect", Vector4(cam.position.x, cam.position.y, cam.size.x, cam.size.y))
	_sky_mat.set_shader_parameter("darkness", dark)
	_sky_mat.set_shader_parameter("sunset", WorldMood.sunset())
	_sky_mat.set_shader_parameter("blood", WorldMood.blood())
	_sky_mat.set_shader_parameter("sky_top", cols[0])
	_sky_mat.set_shader_parameter("sky_mid", cols[1])
	_sky_mat.set_shader_parameter("sky_hor", cols[2])
	_sky_mat.set_shader_parameter("sun_pos", WorldMood.sun_position(cam))
	_sky_mat.set_shader_parameter("moon_pos", WorldMood.moon_position(cam))
	_sky_mat.set_shader_parameter("sun_color", Color(1.0, 0.95, 0.82).lerp(Color(1.0, 0.6, 0.3), WorldMood.sunset()))

	var center := cam.get_center()
	for p in [_pollen, _fireflies]:
		p.global_position = center
		p.emission_rect_extents = cam.size * 0.6
	_pollen.emitting = not _indoors and dark < 0.5
	_fireflies.emitting = not _indoors and dark > 0.5
	_critters.visible = not _indoors


## True while the sky is being drawn (outdoors, horizon on screen). For tests.
func is_sky_visible() -> bool:
	return _sky_layer.visible


func get_sky_material() -> ShaderMaterial:
	return _sky_mat


func _make_particles(amount: int, life: float, color: Color, size: Vector2, glow: bool) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.texture = Fx.TEX_SOFT
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.direction = Vector2.UP
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.scale_amount_min = size.x
	p.scale_amount_max = size.y
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	grad.colors = PackedColorArray([Color(color, 0.0), color, color, Color(color, 0.0)])
	p.color_ramp = grad
	if glow:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		p.material = mat
	p.z_as_relative = false
	p.z_index = 45
	add_child(p)
	return p
