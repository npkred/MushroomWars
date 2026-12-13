class_name Atmosphere
extends Node2D
## The overworld's mood: animated sky, ground shader, floating pollen by day,
## fireflies by night and butterflies. Everything is created in code.
##
##   SkyLayer   CanvasLayer (layer -1) with a full-screen sky shader
##              (assets/shaders/sky.gdshader). The ground pictures have their
##              sky cut out, so it shows through above the horizon.
##   Ground     `ground_sprites` get assets/shaders/ground.gdshader (grass
##              patches, gravel, drifting cloud shadows).
##   Particles  follow the camera; pollen by day, fireflies by night.
## Hidden while the player is inside a room (interiors are in the same world).

const SKY_SHADER := preload("res://assets/shaders/sky.gdshader")
const GROUND_SHADER := preload("res://assets/shaders/ground.gdshader")
const NOISE := preload("res://assets/sprites/fx/noise.png")
const BUTTERFLY_HOMES: Array[Vector2] = [Vector2(330, 760), Vector2(-190, 700), Vector2(-440, 760),
	Vector2(-960, 640), Vector2(700, 640), Vector2(1500, 620), Vector2(1160, 790), Vector2(-1300, 700)]

@export var ground_sprites: Array[CanvasItem] = []
## World y of the far horizon (just above the ground picture's horizon line).
@export var horizon_y: float = 380.0

var _sky_layer: CanvasLayer
var _sky_mat: ShaderMaterial
var _ground_mat: ShaderMaterial
var _pollen: CPUParticles2D
var _fireflies: CPUParticles2D
var _critters: Node2D
var _indoors: bool = false


func _ready() -> void:
	_sky_layer = CanvasLayer.new()
	_sky_layer.name = "SkyLayer"
	_sky_layer.layer = -1
	add_child(_sky_layer)
	var sky := ColorRect.new()
	sky.name = "Sky"
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	_sky_mat.set_shader_parameter("noise_tex", NOISE)
	_sky_mat.set_shader_parameter("horizon_y", horizon_y)
	sky.material = _sky_mat
	_sky_layer.add_child(sky)

	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = GROUND_SHADER
	_ground_mat.set_shader_parameter("noise_tex", NOISE)
	for item in ground_sprites:
		item.material = _ground_mat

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


func _update() -> void:
	var vp := get_viewport()
	var inv := vp.get_canvas_transform().affine_inverse()
	var top_left := inv * Vector2.ZERO
	var bottom_right := inv * vp.get_visible_rect().size
	var cam := Rect2(top_left, bottom_right - top_left)
	var dark := TimeManager.get_darkness()
	var blood := 1.0 if GameState.is_blood_moon_night(GameState.day_number) and (TimeManager.is_night() or dark > 0.0) else 0.0

	_sky_layer.visible = not _indoors
	_sky_mat.set_shader_parameter("cam_rect", Vector4(cam.position.x, cam.position.y, cam.size.x, cam.size.y))
	_sky_mat.set_shader_parameter("darkness", dark)
	_sky_mat.set_shader_parameter("sunset", sin(dark * PI))
	_sky_mat.set_shader_parameter("blood", blood)
	_sky_mat.set_shader_parameter("phase_progress", TimeManager.get_phase_progress())
	_ground_mat.set_shader_parameter("darkness", dark)

	var center := cam.get_center()
	for p in [_pollen, _fireflies]:
		p.global_position = center
		p.emission_rect_extents = cam.size * 0.6
	_pollen.emitting = not _indoors and dark < 0.5
	_fireflies.emitting = not _indoors and dark > 0.5
	_critters.visible = not _indoors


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
