extends Node2D
## MEGA BLUE's aura (v0.6, B3): a dark glow under his feet, embers when he is
## enraged, stars circling his head while he's dazed. Child of the neighbor,
## added by BossBrain (drawn behind him; the stars ride on a front layer).

const TWINKLE := preload("res://assets/sprites/fx/twinkle.png")
const SOFT := preload("res://assets/sprites/fx/soft_circle.png")

var brain: Node
var _t: float = 0.0
var _front: Node2D
var _embers: CPUParticles2D


func _ready() -> void:
	z_index = -1
	_front = Node2D.new()
	_front.z_index = 3
	_front.draw.connect(_draw_front)
	add_child(_front)
	_embers = CPUParticles2D.new()
	_embers.amount = 24
	_embers.lifetime = 0.9
	_embers.local_coords = false
	_embers.texture = preload("res://assets/sprites/fx/spark.png")
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.emission_rect_extents = Vector2(46, 30)
	_embers.direction = Vector2.UP
	_embers.spread = 25.0
	_embers.gravity = Vector2(0, -160)
	_embers.initial_velocity_min = 30.0
	_embers.initial_velocity_max = 90.0
	_embers.scale_amount_min = 0.3
	_embers.scale_amount_max = 0.6
	_embers.particle_flag_align_y = true
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.8, 0.3))
	grad.set_color(1, Color(1.0, 0.1, 0.05, 0.0))
	_embers.color_ramp = grad
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_embers.material = mat
	_embers.emitting = false
	_embers.z_index = 4
	add_child(_embers)
	MayhemFx.make_unshaded(self)


func _process(delta: float) -> void:
	_t += delta
	if brain == null or not is_instance_valid(brain):
		return
	var height: float = brain._visual_height()
	_embers.position = Vector2(0, -height * 0.55)
	_embers.emitting = brain.enraged
	modulate = MayhemFx.unlit(0.6)
	queue_redraw()
	_front.queue_redraw()


func _draw() -> void:
	if brain == null:
		return
	var pulse := 0.5 + 0.5 * sin(_t * 3.0)
	var hot: bool = brain.enraged
	var col := Color(1.0, 0.15, 0.1) if hot else Color(0.45, 0.2, 0.9)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.38))
	draw_texture_rect(SOFT, Rect2(Vector2(-110, -110), Vector2(220, 220)), false, Color(col, 0.35 + 0.15 * pulse))
	draw_texture_rect(SOFT, Rect2(Vector2(-70, -70), Vector2(140, 140)), false, Color(0.05, 0.0, 0.1, 0.45))


func _draw_front() -> void:
	if brain == null or not is_instance_valid(brain) or brain.get_move_name() != "DAZED":
		return
	var height: float = brain._visual_height()
	for i in 4:
		var a := _t * 5.0 + i * TAU / 4.0
		var p := Vector2(cos(a) * 34.0, -height - 6.0 + sin(a) * 10.0)
		var s := 18.0 + 4.0 * sin(a)
		_front.draw_texture_rect(TWINKLE, Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1.0, 0.95, 0.4))
