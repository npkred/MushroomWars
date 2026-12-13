extends Node2D
## Looks of a power-up buff on the player (v0.6, stream B3). Added at runtime by
## the Mayhem director as a child of the Player (no player files edited) and
## removes itself when Arcade's buff ends.
##   &"rage_shroom"    red glow under you, a red-hot copy of your sprite
##                     pulsing over you, embers rising
##   &"speedy_spores"  cyan afterimages + a spore trail while you move

const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const SPARK := preload("res://assets/sprites/fx/spark.png")
const PUFF := preload("res://assets/sprites/fx/puff.png")

var buff_id: StringName = &"rage_shroom"
## The Player (untyped: its class uses autoloads).
var player

var _t: float = 0.0
var _fading: bool = false
var _overlay: Sprite2D
var _particles: CPUParticles2D
var _ghost_t: float = 0.0
## Speed streaks behind you while running (0..1) and the way you run.
var _streaks: float = 0.0
var _move_dir: Vector2 = Vector2.RIGHT
var _color: Color = Color(1.0, 0.25, 0.1)


func _ready() -> void:
	player = get_parent()
	z_index = -1
	var rage := buff_id == &"rage_shroom"
	_color = Color(1.0, 0.25, 0.1) if rage else Color(0.3, 1.0, 0.85)
	if rage:
		_overlay = Sprite2D.new()
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_overlay.material = mat
		_overlay.z_index = 2
		add_child(_overlay)
	_particles = CPUParticles2D.new()
	_particles.local_coords = false
	_particles.z_index = 2
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var grad := Gradient.new()
	if rage:
		_particles.amount = 26
		_particles.lifetime = 0.7
		_particles.texture = SPARK
		_particles.material = add
		_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		_particles.emission_rect_extents = Vector2(18, 20)
		_particles.position = Vector2(0, -28)
		_particles.direction = Vector2.UP
		_particles.spread = 20.0
		_particles.gravity = Vector2(0, -220)
		_particles.initial_velocity_min = 20.0
		_particles.initial_velocity_max = 70.0
		_particles.scale_amount_min = 0.25
		_particles.scale_amount_max = 0.5
		_particles.particle_flag_align_y = true
		grad.set_color(0, Color(1.0, 0.85, 0.35))
		grad.set_color(1, Color(1.0, 0.1, 0.05, 0.0))
	else:
		_particles.amount = 22
		_particles.lifetime = 0.8
		_particles.texture = PUFF
		_particles.position = Vector2(0, -4)
		_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		_particles.emission_sphere_radius = 8.0
		_particles.direction = Vector2.UP
		_particles.spread = 60.0
		_particles.gravity = Vector2(0, -20)
		_particles.initial_velocity_min = 10.0
		_particles.initial_velocity_max = 40.0
		_particles.scale_amount_min = 0.12
		_particles.scale_amount_max = 0.26
		grad.set_color(0, Color(0.6, 1.0, 0.85, 0.8))
		grad.set_color(1, Color(0.4, 0.9, 1.0, 0.0))
	_particles.color_ramp = grad
	add_child(_particles)
	MayhemFx.make_unshaded(self)
	var flash_size := 60.0 if rage else 46.0
	MayhemFx.impact_flash(player.get_parent(), player.global_position + Vector2(0, -28), flash_size * 2.0, _color)


func _process(delta: float) -> void:
	_t += delta
	if not _fading and not Arcade.has_buff(buff_id):
		_fade_out()
	var left := Arcade.get_buff_time_left(buff_id)
	# Blink for the last 2 seconds.
	var blink := 1.0 if left > 2.0 or _fading else (0.45 if fmod(_t, 0.25) < 0.12 else 1.0)
	modulate = MayhemFx.unlit(0.7) * Color(1, 1, 1, blink if not _fading else modulate.a)
	var moving: bool = player.velocity.length() > 40.0 if "velocity" in player else false
	if buff_id == &"speedy_spores":
		_particles.emitting = moving and not _fading
		_streaks = move_toward(_streaks, 1.0 if moving and not _fading else 0.0, delta * 5.0)
		if moving:
			_move_dir = player.velocity.normalized()
		_ghost_t -= delta
		if moving and _ghost_t <= 0.0 and not _fading:
			_ghost_t = 0.045
			Fx.afterimage(player.sprite, Color(0.35, 1.0, 0.85, 0.6))
	else:
		_particles.emitting = not _fading
		_sync_overlay()
	queue_redraw()


## The red-hot copy of the player sprite (follows its frame, flip and pose).
func _sync_overlay() -> void:
	var src: Sprite2D = player.sprite if "sprite" in player else null
	if src == null or _overlay == null:
		return
	_overlay.texture = src.texture
	_overlay.hframes = src.hframes
	_overlay.vframes = src.vframes
	_overlay.frame = src.frame
	_overlay.centered = src.centered
	_overlay.offset = src.offset
	_overlay.region_enabled = src.region_enabled
	_overlay.region_rect = src.region_rect
	_overlay.flip_h = src.flip_h
	_overlay.visible = src.visible and player.visible
	_overlay.position = src.position
	_overlay.rotation = src.rotation
	var pulse := 0.5 + 0.5 * sin(_t * 9.0)
	_overlay.scale = src.scale * (1.04 + 0.03 * pulse)
	_overlay.self_modulate = Color(1.0, 0.2, 0.05, 0.35 + 0.3 * pulse)


func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_t * (9.0 if buff_id == &"rage_shroom" else 5.0))
	draw_set_transform(Vector2(0, -2), 0.0, Vector2(1.0, 0.4))
	draw_texture_rect(SOFT, Rect2(-46, -46, 92, 92), false, Color(_color, 0.45 + 0.25 * pulse))
	if buff_id == &"rage_shroom":
		draw_set_transform(Vector2(0, -30), 0.0, Vector2(1.0, 1.15))
		draw_texture_rect(SOFT, Rect2(-40, -40, 80, 80), false, Color(_color, 0.22 + 0.18 * pulse))
	elif _streaks > 0.01:
		# Cartoon speed lines streaming off your back.
		draw_set_transform(Vector2.ZERO)
		var back := -_move_dir
		var side := Vector2(-back.y, back.x)
		for i in 6:
			var phase := fmod(_t * 5.0 + i * 0.41, 1.0)
			var from := Vector2(0, -30) + side * (-27.0 + i * 11.0) + back * (14.0 + 34.0 * phase)
			var length := 28.0 + 16.0 * absf(sin(i * 2.3))
			var col := Color(0.45, 1.0, 0.95, 0.9 * (1.0 - phase) * _streaks)
			draw_line(from, from + back * length, col, 4.0, true)


func _fade_out() -> void:
	_fading = true
	_particles.emitting = false
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.35)
	tween.tween_callback(queue_free)
