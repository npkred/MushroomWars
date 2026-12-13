extends Node2D
## One coin of a coin burst (v0.6, stream B3). Lives on the Mayhem UI layer:
## first it pops out of the spot in the WORLD (follows the camera), then it
## swoops along an arc into the HUD coin counter and tells the director it
## landed (the counter bumps). Purely visual: GameState already paid.
## Runs on real time, so slow-mo KOs don't keep coins hanging.

signal landed(flyer: Node2D)

const COIN := preload("res://assets/sprites/ui/icons/coin.png")
const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const POP_GRAVITY := 950.0

var target: Vector2 = Vector2(70, 40)
var size: float = 0.5

var _world_pos: Vector2
var _world_vel: Vector2
var _delay: float = 0.0
var _pop_time: float = 0.35
var _fly_time: float = 0.6
var _t: float = 0.0
var _flying: bool = false
var _from: Vector2
var _ctrl: Vector2
var _spin: float = 0.0
var _spin_speed: float = 14.0
var _coin: Sprite2D
var _glow: Sprite2D


func setup(world_pos: Vector2, world_vel: Vector2, delay: float, pop_time: float, fly_time: float, p_target: Vector2) -> void:
	_world_pos = world_pos
	_world_vel = world_vel
	_delay = delay
	_pop_time = pop_time
	_fly_time = fly_time
	target = p_target
	_spin = randf() * TAU
	_spin_speed = randf_range(11.0, 17.0)


func _ready() -> void:
	_glow = Sprite2D.new()
	_glow.texture = SOFT
	_glow.modulate = Color(1.0, 0.8, 0.25, 0.55)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = mat
	_glow.scale = Vector2.ONE * size * 1.3
	add_child(_glow)
	_coin = Sprite2D.new()
	_coin.texture = COIN
	_coin.scale = Vector2.ONE * size
	add_child(_coin)
	visible = false
	position = _to_screen(_world_pos)


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	_t += real
	if _t < _delay:
		position = _to_screen(_world_pos)
		return
	visible = true
	var t := _t - _delay
	_spin += _spin_speed * real
	# Coin turning over: squeeze its width.
	_coin.scale.x = size * (0.22 + 0.78 * absf(cos(_spin)))
	if not _flying:
		_world_vel.y += POP_GRAVITY * real
		_world_pos += _world_vel * real
		position = _to_screen(_world_pos)
		var pop := clampf(t / 0.12, 0.0, 1.0)
		scale = Vector2.ONE * lerpf(0.3, 1.0, pop)
		if t >= _pop_time:
			_flying = true
			_from = position
			var mid := (_from + target) * 0.5
			_ctrl = mid + Vector2(randf_range(-160.0, 160.0), -randf_range(160.0, 320.0))
			_ctrl.y = minf(_ctrl.y, minf(_from.y, target.y) - 60.0)
		return
	var u := clampf((t - _pop_time) / _fly_time, 0.0, 1.0)
	# Slow start, fast finish: sucked into the counter.
	var e := u * u * (1.6 - 0.6 * u)
	var a := _from.lerp(_ctrl, e)
	var b := _ctrl.lerp(target, e)
	position = a.lerp(b, e)
	scale = Vector2.ONE * lerpf(1.05, 0.75, u)
	_glow.modulate.a = 0.55 + 0.35 * u
	if u >= 1.0:
		landed.emit(self)
		queue_free()


func _to_screen(world: Vector2) -> Vector2:
	var vp := get_viewport()
	return vp.get_canvas_transform() * world if vp else world


func is_flying() -> bool:
	return _flying
