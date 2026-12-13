class_name Bullet
extends Node2D
## v0.7: one bullet (or pellet, slug, rocket) fired by any gun: the player's, a
## villager's, a turret's or a raider's. Moves straight at "feet level" (the
## same line arrows and melee use) and is drawn BULLET_DRAW_HEIGHT px higher.
## Each physics frame it ray-casts from where it was to where it is, so fast
## bullets can't skip through thin bodies.
##
## Teams: RED bullets hurt the blue side through Combat.try_hit() (night only,
## except any-time targets: by day they fly through enemies); they stop at
## buildings. BLUE bullets hurt your side through Combat.try_hit_red() and fly
## through blue buildings. explosion_radius > 0 = it blows up on impact (rocket).
##
## Contract (docs/swarm/BRIEF_v07.md): keep spawn()'s signature and the opts
## keys stable. G1 owns the look (tracers, impacts, rocket trail).

const SCENE_PATH := "res://scenes/combat/bullet/bullet.tscn"

var team: int = GameConfig.Team.RED
var shooter: Node = null
var direction: Vector2 = Vector2.RIGHT
var speed: float = GameConfig.BULLET_DEFAULT_SPEED
var max_distance: float = 600.0
var damage: int = 10
var crit: bool = false
## Characters it still passes through (rifle).
var pierce: int = 0
var explosion_radius: float = 0.0
## Push strength on hit (< 0 = GameState.get_knockback()).
var knockback: float = -1.0
## Look: &"bullet", &"pellet", &"slug", &"rocket".
var kind: StringName = &"bullet"
## Which gun fired it (for effects/sounds).
var weapon_id: StringName = &""

var _travelled: float = 0.0
var _exclude: Array[RID] = []
var _done: bool = false


## Fires one bullet. opts (all optional): speed, range, crit, pierce,
## explosion_radius, knockback, kind, weapon_id.
static func spawn(parent: Node, p_shooter: Node, from: Vector2, dir: Vector2, p_damage: int, p_team: int, opts: Dictionary = {}) -> Bullet:
	var bullet := (load(SCENE_PATH) as PackedScene).instantiate() as Bullet
	bullet.shooter = p_shooter
	bullet.team = p_team
	bullet.direction = dir.normalized() if dir.length() > 0.001 else Vector2.RIGHT
	bullet.damage = p_damage
	bullet.speed = float(opts.get("speed", GameConfig.BULLET_DEFAULT_SPEED))
	bullet.max_distance = float(opts.get("range", 600.0))
	bullet.crit = bool(opts.get("crit", false))
	bullet.pierce = int(opts.get("pierce", 0))
	bullet.explosion_radius = float(opts.get("explosion_radius", 0.0))
	bullet.knockback = float(opts.get("knockback", -1.0))
	bullet.kind = StringName(opts.get("kind", &"bullet"))
	bullet.weapon_id = StringName(opts.get("weapon_id", &""))
	parent.add_child(bullet)
	bullet.global_position = from
	bullet.rotation = 0.0
	return bullet


func _ready() -> void:
	if shooter is CollisionObject2D:
		_exclude.append((shooter as CollisionObject2D).get_rid())
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _done:
		return
	var step := minf(speed * delta, max_distance - _travelled)
	var from := global_position
	var to := from + direction * step
	var space := get_world_2d().direct_space_state
	# Walk the segment: a piercing bullet may pass several bodies in one frame.
	for _i in 8:
		var query := PhysicsRayQueryParameters2D.create(from, to, _mask())
		query.exclude = _exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var collider: Node = hit.collider
		_exclude.append(hit.rid)
		if _on_hit(collider, hit.position):
			_finish(hit.position, _surface_of(collider))
			return
	global_position = to
	_travelled += step
	if _travelled >= max_distance - 0.01:
		_finish(global_position, &"ground")


func _mask() -> int:
	return Combat.ATTACK_MASK if team == GameConfig.Team.RED else Combat.ENEMY_ATTACK_MASK


## Handles touching `collider`. Returns true if the bullet stops here.
func _on_hit(collider: Node, at: Vector2) -> bool:
	var target := Combat.target_of(collider)
	if team == GameConfig.Team.RED:
		if Combat.can_hit_now(target, shooter):
			if explosion_radius > 0.0:
				return true
			Combat.try_hit(target, damage, shooter, crit, at - direction * 40.0, knockback, true)
			if pierce > 0 and not _is_building(target):
				pierce -= 1
				return false
			return true
		# Enemies you may not hurt yet (daylight): fly through. Buildings stop it.
		return _is_building(target)
	# BLUE bullet.
	if target.is_in_group("blue_house") or target.is_in_group("blue_building") or target.is_in_group("enemy"):
		return false
	if Combat.is_red_target(target):
		if explosion_radius <= 0.0:
			Combat.try_hit_red(target, damage, shooter, at - direction * 40.0)
		return true
	return _is_building(target)


func _is_building(node: Node) -> bool:
	if node is StaticBody2D:
		return true
	for group in [&"red_house", &"blue_house", &"red_building", &"blue_building", &"red_defense"]:
		if node.is_in_group(group):
			return true
	return false


func _surface_of(collider: Node) -> StringName:
	return &"wood" if _is_building(Combat.target_of(collider)) else &"flesh"


func _finish(at: Vector2, surface: StringName) -> void:
	_done = true
	global_position = at
	if explosion_radius > 0.0:
		_explode(at)
	else:
		Events.bullet_impact.emit(at, surface)
	queue_free()


func _explode(at: Vector2) -> void:
	Events.explosion.emit(at, explosion_radius, team)
	Fx.burst(get_parent(), at + Vector2(0, -20), &"crit")
	Fx.shake(0.5)
	var power := knockback if knockback >= 0.0 else 700.0
	if team == GameConfig.Team.RED:
		Combat.blast(at, explosion_radius, damage, power, shooter)
		return
	for group in Combat.RED_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			var body := node as Node2D
			if body and body.visible and body.global_position.distance_to(at) <= explosion_radius:
				Combat.try_hit_red(body, damage, shooter, at, power * 0.4)


func _draw() -> void:
	# Placeholder look (G1 replaces it): a short bright streak at hand height.
	var lift := Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT)
	var color := Color(1.0, 0.85, 0.35) if team == GameConfig.Team.RED else Color(0.55, 0.8, 1.0)
	var length := 22.0 if kind != &"pellet" else 10.0
	var width := 3.0 if kind != &"rocket" else 7.0
	draw_line(lift - direction * length, lift, color, width, true)
