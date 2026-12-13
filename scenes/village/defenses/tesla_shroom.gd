class_name TeslaShroom
extends DefenseBase
## v0.7 [V2 DEFENSES]: the Tesla Shroom, a copper-coiled mushroom that zaps. Its
## orb charges up (glows brighter) while a raider is in range, then a bolt jumps
## to it and chains on to the next raiders close by (chain, chain_range), each
## hop a bit weaker (chain_falloff). Little idle arcs crackle around the orb at night.
## Stats: GameConfig.DEFENSE_STATS.tesla_shroom (range, damage, chain, ...).

const BOLT_TEX := preload("res://assets/sprites/defenses/hd/spark_bolt.png")
const ORB_TEX := preload("res://assets/sprites/fx/soft_circle.png")
const BOLT_COLOR := Color(0.62, 0.82, 1.0)
const BOLT_SEC := 0.32
## The orb glows up this long before a zap (s).
const CHARGE_SEC := 0.5

@onready var orb: Sprite2D = $Orb

## Zaps fired and the bodies the last one hit, in order (tests read these).
var zaps: int = 0
var last_chain: Array[Node2D] = []

var _reload: float = 0.0
var _retarget: float = 0.0
var _target: Node2D = null
var _charge: float = 0.0
var _flare: float = 0.0
var _idle_arc_left: float = 1.0
var _t: float = 0.0


func _setup() -> void:
	orb.texture = ORB_TEX
	orb.material = MayhemFx.unshaded_material(true)
	orb.z_index = 1
	_t = float(hash(site.site_id) % 100) * 0.1


func _apply_level() -> void:
	orb.position = DefenseArt.TESLA_ORB[level]
	ring_radius = stat(&"range")


func smoke_point() -> Vector2:
	return DefenseArt.TESLA_ORB.get(level, Vector2(0, -110)) + Vector2(0, 10)


func _physics_process(delta: float) -> void:
	if site == null:
		return
	_t += delta
	_reload = maxf(0.0, _reload - delta)
	_flare = move_toward(_flare, 0.0, delta * 4.0)
	if not is_active():
		_target = null
		_charge = move_toward(_charge, 0.0, delta * 3.0)
		_update_orb()
		return
	var max_range := stat(&"range")
	_retarget -= delta
	if _target != null and (not is_valid_target(_target) or ground_dist(global_position, _target.global_position) > max_range):
		_target = null
	if _target == null and _retarget <= 0.0:
		_retarget = 0.15
		_target = find_target(max_range)
	if _target != null:
		_charge = clampf(1.0 - _reload / CHARGE_SEC, 0.0, 1.0)
		if _reload <= 0.0:
			_zap(_target)
			_reload = stat(&"reload")
	else:
		_charge = move_toward(_charge, 0.0, delta * 2.0)
		_idle_arc_left -= delta
		if _idle_arc_left <= 0.0:
			_idle_arc_left = randf_range(0.7, 1.6)
			var from := orb.global_position
			var to := from + Vector2(randf_range(-38.0, 38.0), randf_range(8.0, 34.0))
			Bolt.spawn(fx_parent(), [from, to], 0.12, 0.45)
	_update_orb()


func _update_orb() -> void:
	var dark := TimeManager.get_darkness()
	var lit := 0.0 if is_wrecked() else lerpf(0.25, 0.65, dark)
	var flicker := 0.9 + 0.1 * sin(_t * 23.0) * sin(_t * 7.0)
	var a := clampf((lit + _charge * 0.6 + _flare) * flicker, 0.0, 1.0)
	orb.visible = a > 0.02
	orb.modulate = Color(BOLT_COLOR.r, BOLT_COLOR.g, BOLT_COLOR.b, a) * MayhemFx.unlit(1.0)
	var size := (38.0 + 30.0 * _charge + 40.0 * _flare) / ORB_TEX.get_width()
	orb.scale = Vector2(size, size)


## One zap: the target, then up to chain - 1 more raiders hop by hop.
func _zap(first: Node2D) -> void:
	var chain: Array[Node2D] = [first]
	var count := int(stat(&"chain"))
	var hop := stat(&"chain_range")
	while chain.size() < count:
		var next := find_target(hop, 0.0, chain.back().global_position, chain)
		if next == null:
			break
		chain.append(next)
	var damage := stat(&"damage")
	var falloff := stat(&"chain_falloff")
	var knockback := stat(&"knockback")
	var points: Array[Vector2] = [orb.global_position]
	var from := global_position
	for i in chain.size():
		var body := chain[i]
		var lift := 30.0
		if body.has_method("get_extra_height"):
			lift += float(body.call("get_extra_height"))
		var chest := body.global_position + Vector2(0, -lift)
		points.append(chest)
		Combat.try_hit_defense(body, maxi(1, roundi(damage * pow(falloff, i))), self, from, knockback)
		MayhemFx.impact_flash(fx_parent(), chest, 60.0, BOLT_COLOR, 0.16)
		from = body.global_position
	Bolt.spawn(fx_parent(), points, BOLT_SEC, 1.0)
	MayhemFx.impact_flash(fx_parent(), orb.global_position, 110.0, BOLT_COLOR, 0.2)
	Events.sfx_cue.emit(&"tesla_zap", global_position)
	zaps += 1
	last_chain = chain
	_charge = 0.0
	_flare = 1.0


func _on_damaged(_amount: int) -> void:
	_flare = 0.6


func _on_wreck_changed(wrecked: bool) -> void:
	if wrecked:
		_target = null
		_charge = 0.0
		Bolt.spawn(fx_parent(), [orb.global_position, global_position + Vector2(randf_range(-30, 30), -10)], 0.2, 0.8)
	_update_orb()


## A crackling bolt through `points` (world px): a wide textured glow plus a white
## core, re-jagged every few frames, fading out. Unshaded, above everything.
class Bolt:
	extends Node2D

	const JITTER_SEC := 0.035

	var points: Array[Vector2] = []
	var life: float = 0.3
	var strength: float = 1.0
	var _t: float = 0.0
	var _next_jitter: float = 0.0
	var _glow: Array[Line2D] = []
	var _core: Array[Line2D] = []

	static func spawn(parent: Node, p_points: Array, p_life: float, p_strength: float) -> void:
		if not is_instance_valid(parent) or p_points.size() < 2:
			return
		var bolt := Bolt.new()
		for p in p_points:
			bolt.points.append(p)
		bolt.life = p_life
		bolt.strength = p_strength
		bolt.z_as_relative = false
		bolt.z_index = Fx.FX_Z - 5
		# Points are world px: put the bolt's origin on the world origin.
		bolt.position = -(parent as Node2D).global_position if parent is Node2D else Vector2.ZERO
		parent.add_child(bolt)

	func _ready() -> void:
		var add := MayhemFx.unshaded_material(true)
		for i in points.size() - 1:
			var glow := Line2D.new()
			glow.texture = TeslaShroom.BOLT_TEX
			glow.texture_mode = Line2D.LINE_TEXTURE_STRETCH
			glow.width = 22.0 * strength
			glow.default_color = TeslaShroom.BOLT_COLOR
			glow.joint_mode = Line2D.LINE_JOINT_ROUND
			glow.material = add
			add_child(glow)
			_glow.append(glow)
			var core := Line2D.new()
			core.width = 2.5 * strength
			core.default_color = Color(0.95, 0.98, 1.0)
			core.joint_mode = Line2D.LINE_JOINT_ROUND
			core.material = add
			add_child(core)
			_core.append(core)
		_jag()

	func _process(delta: float) -> void:
		_t += delta
		if _t >= life:
			queue_free()
			return
		_next_jitter -= delta
		if _next_jitter <= 0.0:
			_jag()
		var fade := 1.0 - _t / life
		modulate = Color(1, 1, 1, fade * fade) * MayhemFx.unlit(1.0)

	func _jag() -> void:
		_next_jitter = JITTER_SEC
		for i in _glow.size():
			var a := to_local(points[i])
			var b := to_local(points[i + 1])
			var length := a.distance_to(b)
			var steps := maxi(3, int(length / 20.0))
			var normal := (b - a).orthogonal().normalized()
			var amp := minf(14.0, length * 0.09) * strength
			var line := PackedVector2Array()
			line.append(a)
			for s in range(1, steps):
				line.append(a.lerp(b, float(s) / steps) + normal * randf_range(-amp, amp))
			line.append(b)
			_glow[i].points = line
			_core[i].points = line
