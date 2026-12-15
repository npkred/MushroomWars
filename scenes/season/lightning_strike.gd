class_name LightningStrike
extends Node2D
## v0.12 [SEASON] One lightning strike: a tell on the ground (a ring that closes for
## GameConfig.LIGHTNING_TELL_SEC), then the bolt: whoever stands inside the ring is hurt,
## your side (you, the buddy, helpers, villagers) and the blue side (raiders, minions, the
## neighbor: x LIGHTNING_ENEMY_MULT) alike. Buildings are safe. The damage comes from
## GameState.get_lightning_damage(). Made by SeasonDirector.strike_at().

const BOLT_SEC := 0.35
const RED_GROUPS: Array[StringName] = [&"player", &"red_helper", &"villager"]

var radius: float = GameConfig.LIGHTNING_RADIUS
var tell_sec: float = GameConfig.LIGHTNING_TELL_SEC
## Who the bolt hurt (tests).
var victims: Array = []
var struck: bool = false

var _t: float = 0.0
var _bolt: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	z_as_relative = false
	z_index = 40
	material = MayhemFx.unshaded_material(false)
	Events.lightning_warned.emit(global_position, radius)
	Events.sfx_cue.emit(&"thunder_tell", global_position)


func _process(delta: float) -> void:
	_t += delta
	if not struck and _t >= tell_sec:
		_strike()
	elif struck and _t >= tell_sec + BOLT_SEC:
		queue_free()
	queue_redraw()


func _strike() -> void:
	struck = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(global_position)
	var p := Vector2.ZERO
	_bolt = PackedVector2Array([p])
	while p.y > -620.0:
		p += Vector2(rng.randf_range(-34.0, 34.0), -rng.randf_range(40.0, 80.0))
		_bolt.append(p)
	var seen := {}
	for group in RED_GROUPS:
		_hurt_group(group, GameState.get_lightning_damage(false), seen)
	_hurt_group(&"enemy", GameState.get_lightning_damage(true), seen)
	Events.lightning_struck.emit(global_position, radius)
	Events.sfx_cue.emit(&"thunder", global_position)
	Fx.ground_ring(get_parent(), global_position, radius * 1.3, Color(0.8, 0.9, 1.0), 0.4)
	Fx.burst(get_parent(), global_position, &"dust", Color(0.85, 0.9, 1.0), 1.2)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player != null and player.global_position.distance_to(global_position) < 700.0:
		Fx.flash(Color(0.86, 0.92, 1.0), 0.32, 0.3)
		Fx.shake(0.45)


func _hurt_group(group: StringName, damage: int, seen: Dictionary) -> void:
	for node in get_tree().get_nodes_in_group(group):
		var body := node as Node2D
		if body == null or seen.has(body) or not body.is_visible_in_tree() or not body.has_method("take_damage"):
			continue
		if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
			continue
		if MayhemFx.ground_distance(body.global_position, global_position) > radius:
			continue
		seen[body] = true
		victims.append(body)
		body.call("take_damage", damage, null)


func _draw() -> void:
	if not struck:
		# The tell: a dashed ring that spins, and a bright disc that closes in.
		var k := clampf(_t / tell_sec, 0.0, 1.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.6))
		draw_circle(Vector2.ZERO, radius, Color(0.75, 0.88, 1.0, 0.1 + 0.16 * k))
		MayhemFx.draw_dashed_ring(self, radius, Color(0.9, 0.96, 1.0, 0.55 + 0.4 * k), 4.0, 20, _t * 3.0)
		draw_arc(Vector2.ZERO, radius * (1.0 - k), 0.0, TAU, 32, Color(1.0, 1.0, 0.7, 0.9), 3.0)
		draw_set_transform(Vector2.ZERO)
		return
	var fade := 1.0 - clampf((_t - tell_sec) / BOLT_SEC, 0.0, 1.0)
	if _bolt.size() >= 2:
		draw_polyline(_bolt, Color(0.6, 0.8, 1.0, 0.5 * fade), 16.0)
		draw_polyline(_bolt, Color(1.0, 1.0, 0.9, fade), 5.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.6))
	draw_circle(Vector2.ZERO, radius * (0.6 + 0.4 * fade), Color(1.0, 1.0, 0.85, 0.6 * fade))
	draw_set_transform(Vector2.ZERO)
