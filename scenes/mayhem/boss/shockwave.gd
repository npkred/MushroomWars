extends Node2D
## MEGA BLUE's slam shockwave (v0.6, B3): a ring on the ground that grows from
## his feet to `max_radius` in `duration` seconds. Whoever the ring's band
## sweeps over takes `damage` once: you (unless your dodge roll's i-frames are
## on: Player.take_damage() says DODGED!) and your helpers. Outrun it or roll
## through it. Distances use the flat ground ellipse (MayhemFx.ground_distance).

const DUST := preload("res://assets/sprites/fx/puff.png")
const DUST_COUNT := 18

var source: Node2D
var max_radius: float = 340.0
var duration: float = 0.8
var band: float = 36.0
var damage: int = 10
var radius: float = 0.0

var _t: float = 0.0
var _prev: float = 0.0
var _hit: Dictionary = {}
var _seed: float = 0.0


static func ground_distance(a: Vector2, b: Vector2) -> float:
	return MayhemFx.ground_distance(a, b, GameConfig.BOSS_GROUND_SQUASH)


func setup(p_source: Node2D, p_radius: float, p_sec: float, p_band: float, p_damage: int) -> void:
	source = p_source
	max_radius = p_radius
	duration = p_sec
	band = p_band
	damage = p_damage


func _ready() -> void:
	z_as_relative = false
	z_index = -5
	_seed = randf() * TAU
	MayhemFx.make_unshaded(self)


func _physics_process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / duration, 0.0, 1.0)
	_prev = radius
	radius = max_radius * (1.0 - pow(1.0 - k, 1.6))
	if k < 1.0:
		_check_hits()
	modulate = MayhemFx.unlit(0.85)
	modulate.a = 1.0 if k < 1.0 else maxf(0.0, 1.0 - (_t - duration) / 0.2)
	queue_redraw()
	if _t >= duration + 0.2:
		queue_free()


func _check_hits() -> void:
	var targets: Array = get_tree().get_nodes_in_group("red_helper")
	var player := get_tree().get_first_node_in_group("player")
	if player:
		targets.append(player)
	var lo := _prev - band * 0.5
	var hi := radius + band * 0.5
	for target in targets:
		if _hit.has(target) or not is_instance_valid(target) or not target.visible:
			continue
		if target.has_method("is_knocked_out") and target.is_knocked_out():
			continue
		if "current_interior" in target and target.current_interior != null:
			continue
		var d := ground_distance(global_position, target.global_position)
		if d >= lo and d <= hi:
			_hit[target] = true
			target.take_damage(damage, source if is_instance_valid(source) else null)


## Hit already? (tests)
func has_hit(target: Node) -> bool:
	return _hit.has(target)


func _draw() -> void:
	var k := clampf(_t / duration, 0.0, 1.0)
	var fade := 1.0 - k * k * k
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GameConfig.BOSS_GROUND_SQUASH))
	# Scorched trail inside the ring.
	draw_circle(Vector2.ZERO, radius, Color(0.35, 0.12, 0.05, 0.16 * fade))
	# Ring: wide soft glow, hot core, bright leading edge.
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 72, Color(1.0, 0.35, 0.12, 0.35 * fade), band * 1.7, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 72, Color(1.0, 0.72, 0.35, 0.85 * fade), band * 0.6, true)
	draw_arc(Vector2.ZERO, radius + band * 0.3, 0.0, TAU, 72, Color(1.0, 1.0, 0.85, 0.9 * fade), 3.0, true)
	# Dust kicked up along the ring.
	var size := 26.0 + radius * 0.12
	for i in DUST_COUNT:
		var a := _seed + i * TAU / DUST_COUNT + sin(i * 7.3) * 0.12
		var p := Vector2(cos(a), sin(a)) * (radius + sin(i * 3.1 + _t * 9.0) * 6.0)
		draw_texture_rect(DUST, Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), false,
			Color(0.9, 0.8, 0.65, 0.55 * fade))
