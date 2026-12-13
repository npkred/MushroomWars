extends Node2D
## A power-up lying in the world (v0.6, stream B3). Pops out of a knocked-out
## enemy, bounces, then bobs and glows. Inside GameState.get_magnet_radius()
## it flies to you; touching it collects it (the Mayhem director applies it).
## Fizzles out after POWERUP_LIFETIME_SEC (blinks for the last 3 s).

signal collected(pickup: Node2D)

const CATALOG := preload("res://scenes/mayhem/powerups/powerup_catalog.gd")
const SHADOW := Vector2(16, 5)

var id: StringName = &"rage"
var life: float = GameConfig.POWERUP_LIFETIME_SEC

@onready var glow: Sprite2D = $Glow
@onready var rays: Sprite2D = $Rays
@onready var icon: Sprite2D = $Icon
@onready var sparkles: CPUParticles2D = $Sparkles

var _t: float = 0.0
var _z: float = 0.0
var _vz: float = 0.0
var _vel: Vector2 = Vector2.ZERO
var _bounced: bool = false
var _magnet: bool = false
var _speed: float = 0.0
var _gone: bool = false
var _color: Color = Color.WHITE


## Call before add_child(). `kick` = how it pops out (ground px/s).
func setup(p_id: StringName, kick: Vector2 = Vector2.ZERO, pop_up: float = 340.0) -> void:
	id = p_id
	_vel = kick
	_vz = pop_up
	_z = 18.0


func _ready() -> void:
	add_to_group("powerup")
	var def := CATALOG.get_def(id)
	_color = def.get("color", Color.WHITE)
	icon.texture = CATALOG.get_texture(id)
	var tex_size := icon.texture.get_size()
	# 2x art: shown at half size, bottom-centre on the ground point.
	icon.scale = Vector2.ONE * (0.5 if tex_size.y > 64.0 else 48.0 / tex_size.y)
	icon.offset = Vector2(-tex_size.x / 2.0, -tex_size.y)
	glow.self_modulate = Color(_color, 0.7)
	rays.self_modulate = Color(_color.lerp(Color.WHITE, 0.4), 0.5)
	sparkles.color = _color.lerp(Color.WHITE, 0.5)
	MayhemFx.make_unshaded(self)
	Events.mayhem_cue.emit(&"powerup_drop", global_position)


func _physics_process(delta: float) -> void:
	if _gone:
		return
	_t += delta
	life -= delta
	if _z > 0.0 or _vz > 0.0:
		_vz -= 1300.0 * delta
		_z += _vz * delta
		global_position += _vel * delta
		if _z <= 0.0:
			_z = 0.0
			if not _bounced and absf(_vz) > 120.0:
				_bounced = true
				_vz = -_vz * 0.35
				_vel *= 0.4
				Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 0.4)
			else:
				_vz = 0.0
				_vel = Vector2.ZERO
		global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	elif _t > 0.3:
		_seek_player(delta)
	if life <= 0.0:
		_fizzle()
	_update_look()


func _seek_player(delta: float) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player == null or not player.visible or player.is_knocked_out() or player.current_interior != null:
		_magnet = false
		_speed = 0.0
		return
	var to_player: Vector2 = player.global_position - global_position
	var dist := to_player.length()
	if dist <= GameConfig.POWERUP_PICKUP_RADIUS:
		_collect()
		return
	if dist <= GameState.get_magnet_radius() or _magnet:
		_magnet = true
		_speed = minf(GameConfig.POWERUP_MAGNET_SPEED, _speed + GameConfig.POWERUP_MAGNET_SPEED * 3.0 * delta)
		global_position += to_player / dist * minf(dist, _speed * delta)


func _update_look() -> void:
	var bob := 0.0 if _z > 0.0 or _magnet else (sin(_t * 3.2) * 0.5 + 0.5) * 7.0
	var lift := Vector2(0, -_z - bob - 4.0)
	icon.position = lift
	icon.rotation = sin(_t * 2.4) * 0.12
	glow.position = lift + Vector2(0, -22)
	rays.position = glow.position
	rays.rotation = _t * 0.8
	var pulse := 0.85 + 0.15 * sin(_t * 5.0)
	glow.scale = Vector2.ONE * 1.2 * pulse
	rays.scale = Vector2.ONE * 0.9 * (1.0 + 0.08 * sin(_t * 3.0))
	sparkles.position = glow.position
	# Glows through the night; blinks when it's about to fizzle.
	modulate = MayhemFx.unlit(0.75)
	if life < 3.0:
		modulate.a = 0.35 if fmod(_t, 0.24) < 0.1 else 1.0
	queue_redraw()


func _draw() -> void:
	var k := clampf(1.0 - (_z + 4.0) / 120.0, 0.4, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, SHADOW.y / SHADOW.x) * k)
	draw_circle(Vector2.ZERO, SHADOW.x, Color(0, 0, 0, 0.3))


func _collect() -> void:
	if _gone:
		return
	_gone = true
	collected.emit(self)
	Fx.burst(get_parent(), global_position + Vector2(0, -24), &"sparkle", _color.lerp(Color.WHITE, 0.4), 1.4)
	Fx.ground_ring(get_parent(), global_position, 70.0, _color, 0.35, 8.0)
	queue_free()


func _fizzle() -> void:
	_gone = true
	Fx.burst(get_parent(), global_position + Vector2(0, -20), &"poof", Color(1, 1, 1, 0.7), 0.5)
	Events.mayhem_cue.emit(&"powerup_expire", global_position)
	queue_free()


## Tests / tools: collect it right now (as if you walked into it).
func collect_now() -> void:
	_collect()
