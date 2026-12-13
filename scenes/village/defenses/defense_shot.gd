class_name DefenseShot
extends Node2D
## v0.7 [V2 DEFENSES]: one round from a Spore Turret (machine-gun tracer or the
## Lv 3 spore cannon ball). Like Bullet it travels at feet level and ray-casts
## each physics frame, but it only touches enemies (it flies over your walls),
## hurts them through Combat.try_hit_defense() (no hit-stop or shake per round:
## a turret fires many) and starts at the muzzle height, sinking to the usual
## bullet height (GameConfig.BULLET_DRAW_HEIGHT) on the way.
## Impacts are reported with Events.bullet_impact like every bullet.

## Physics layer of enemy feet (Combat.ATTACK_MASK without the buildings).
const ENEMY_MASK := 4

var shooter: Node2D = null
var direction: Vector2 = Vector2.RIGHT
var speed: float = 1500.0
var damage: int = 5
var knockback: float = 40.0
var max_distance: float = 400.0
## Cannon ball: blows up (DefenseBase.explode) on impact or at the end.
var explosion_radius: float = 0.0
## Drawn this high above its ground point at the start (muzzle) and at `lift_distance`.
var lift_start: float = 60.0
var lift_distance: float = 300.0
var tint: Color = Color(0.85, 1.0, 0.45)

var _travelled: float = 0.0
var _exclude: Array[RID] = []
var _done: bool = false


## Fires one round from ground point `from` along `dir`. opts: speed, damage,
## knockback, range, explosion_radius, lift (muzzle height), lift_distance, tint.
static func fire(parent: Node, p_shooter: Node2D, from: Vector2, dir: Vector2, opts: Dictionary) -> DefenseShot:
	var shot := DefenseShot.new()
	shot.shooter = p_shooter
	shot.direction = dir.normalized() if dir.length() > 0.001 else Vector2.RIGHT
	shot.speed = float(opts.get("speed", 1500.0))
	shot.damage = int(opts.get("damage", 5))
	shot.knockback = float(opts.get("knockback", 40.0))
	shot.max_distance = float(opts.get("range", 400.0))
	shot.explosion_radius = float(opts.get("explosion_radius", 0.0))
	shot.lift_start = float(opts.get("lift", 60.0))
	shot.lift_distance = maxf(1.0, float(opts.get("lift_distance", shot.max_distance)))
	shot.tint = opts.get("tint", shot.tint)
	shot.z_index = 2
	shot.material = MayhemFx.unshaded_material(true)
	parent.add_child(shot)
	shot.global_position = from
	return shot


func _physics_process(delta: float) -> void:
	if _done:
		return
	var step := minf(speed * delta, max_distance - _travelled)
	var from := global_position
	var to := from + direction * step
	var space := get_world_2d().direct_space_state
	for _i in 6:
		var query := PhysicsRayQueryParameters2D.create(from, to, ENEMY_MASK)
		query.exclude = _exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		_exclude.append(hit.rid)
		var target := Combat.target_of(hit.collider)
		if not Combat.can_hit_now(target, shooter):
			continue
		if target.has_method("is_knocked_out") and target.call("is_knocked_out"):
			continue
		_finish(hit.position, target)
		return
	global_position = to
	_travelled += step
	queue_redraw()
	if _travelled >= max_distance - 0.01:
		_finish(global_position, null)


func _finish(at: Vector2, target: Node) -> void:
	_done = true
	global_position = at
	var parent := get_parent()
	if explosion_radius > 0.0:
		DefenseBase.explode(parent, at, explosion_radius, damage, knockback, shooter if is_instance_valid(shooter) else null, Color(0.75, 1.0, 0.45))
		Fx.burst(parent, at + Vector2(0, -20), &"spores", Color.WHITE, 0.6)
	elif target != null:
		Combat.try_hit_defense(target, damage, shooter if is_instance_valid(shooter) else null, at - direction * 40.0, knockback)
		Events.bullet_impact.emit(at, &"flesh")
	else:
		Fx.burst(parent, at, &"dust", Color.WHITE, 0.35)
		Events.bullet_impact.emit(at, &"ground")
	queue_free()


func _current_lift() -> float:
	var t := clampf(_travelled / lift_distance, 0.0, 1.0)
	return lerpf(lift_start, GameConfig.BULLET_DRAW_HEIGHT, t)


func _draw() -> void:
	var lift := Vector2(0, -_current_lift())
	# Slope of the drop toward the target, so the streak points where it flies.
	var drop := (GameConfig.BULLET_DRAW_HEIGHT - lift_start) / lift_distance if _travelled < lift_distance else 0.0
	var back := -(direction + Vector2(0, -drop)).normalized()
	if explosion_radius > 0.0:
		# A glowing spore ball with a short smoky tail.
		for i in 5:
			var p := lift + back * (6.0 + i * 7.0)
			draw_circle(p, 7.0 - i * 1.1, Color(tint, 0.35 - i * 0.06))
		draw_circle(lift, 8.0, Color(tint, 0.9))
		draw_circle(lift, 4.5, Color(1, 1, 0.9, 1))
		return
	var length := minf(30.0, _travelled + 6.0)
	draw_line(lift + back * length, lift, Color(tint, 0.45), 5.0, true)
	draw_line(lift + back * length * 0.8, lift, Color(1.0, 1.0, 0.85, 0.95), 2.0, true)
