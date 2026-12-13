extends Node2D
## v0.7 (G2): a burning fuse tip: a flickering star spark with a warm glow that
## spits tiny sparks. On a bomber's back (Raider keeps it on the fuse tip of
## the current sheet frame) and on dropped bombs. `intensity` > 1 = about to
## blow (bigger, faster). Unshaded + additive so it glows at night.

const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const MAX_BITS := 10

var intensity: float = 1.0
var _t: float = 0.0
var _spawn: float = 0.0
## Flying bits: [position, velocity, life left].
var _bits: Array = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	z_index = 2
	material = MayhemFx.unshaded_material(true)
	_rng.seed = get_instance_id()


func _process(delta: float) -> void:
	_t += delta
	_spawn -= delta * intensity
	if _spawn <= 0.0 and _bits.size() < MAX_BITS:
		_spawn = 0.07
		var dir := Vector2.from_angle(_rng.randf_range(-PI * 0.95, -PI * 0.05))
		_bits.append([Vector2.ZERO, dir * _rng.randf_range(25.0, 60.0) * (0.7 + 0.3 * intensity), _rng.randf_range(0.18, 0.35)])
	for bit in _bits:
		bit[1] += Vector2(0, 160.0) * delta
		bit[0] += bit[1] * delta
		bit[2] -= delta
	_bits = _bits.filter(func(b: Array) -> bool: return b[2] > 0.0)
	queue_redraw()


func _draw() -> void:
	var flicker := 0.75 + 0.25 * sin(_t * 47.0) * sin(_t * 23.0 + 1.3)
	var size := (10.0 + 6.0 * intensity) * flicker
	draw_texture_rect(SOFT, Rect2(-Vector2(size, size), Vector2(size, size) * 2.0), false, Color(1.0, 0.55, 0.15, 0.55))
	var star := (4.0 + 2.5 * intensity) * flicker
	for i in 4:
		var a := float(i) * PI * 0.25 + _t * 9.0
		var d := Vector2.from_angle(a) * star * (1.3 if i % 2 == 0 else 0.8)
		draw_line(-d, d, Color(1.0, 0.92, 0.5, 0.95), 1.6, true)
	draw_circle(Vector2.ZERO, 2.0 + 0.6 * intensity, Color(1, 1, 0.9))
	for bit in _bits:
		var p: Vector2 = bit[0]
		var v: Vector2 = bit[1]
		draw_line(p, p - v * 0.04, Color(1.0, 0.8, 0.35, clampf(bit[2] * 4.0, 0.0, 1.0)), 1.4, true)
