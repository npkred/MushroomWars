class_name Bullet
extends Node2D
## v0.7: one bullet (or pellet, slug, rocket) fired by any gun: the player's, a
## villager's, a turret's or a raider's. Moves straight at "feet level" (the
## same line arrows and melee use) and is drawn BULLET_DRAW_HEIGHT px higher.
## Each physics frame it ray-casts from where it was to where it is, so fast
## bullets can't skip through thin bodies.
##
## Teams: RED bullets hurt the blue side through Combat.try_hit_feel() (night only,
## except any-time targets: by day they fly through enemies); they stop at
## buildings. BLUE bullets hurt your side through Combat.try_hit_red() and fly
## through blue buildings. explosion_radius > 0 = it blows up on impact (rocket):
## Combat.blast_all() + Events.explosion (GunWorldFx draws the fireball).
##
## Looks (G1): RED = a hot tracer streak (bullet / pellet / long white slug with
## a smoke trail / rocket with flame + smoke trail); BLUE = a slow glowing blue
## plasma bolt (easy to see and dodge). Tracers are additive + unshaded, so they
## glow at night. Impacts: GunFx.impact() per surface.
##
## Bullets are "fat": when the centre line misses, two side lines (hit_radius px
## either side) can still catch a character (never a building), so shots that
## look like hits are hits (characters only have small feet shapes).
##
## Contract (docs/swarm/BRIEF_v07.md): keep spawn()'s signature and the opts
## keys stable. G1 added the optional keys "muzzle_px" and "radius".

const SCENE_PATH := "res://scenes/combat/bullet/bullet.tscn"
const TEX_ROCKET := preload("res://assets/sprites/weapons/hd/fx/rocket.png")
const TEX_FLAME := preload("res://assets/sprites/weapons/hd/fx/rocket_flame.png")
const TEX_GLOW := preload("res://assets/sprites/fx/soft_circle.png")
const TEX_PUFF := preload("res://assets/sprites/fx/puff.png")
## Tracer looks: [length, width, head colour, tail colour, glow radius, glow colour].
const LOOKS := {
	&"bullet": [48.0, 3.2, Color(1.0, 0.97, 0.8), Color(1.0, 0.55, 0.12, 0.0), 8.0, Color(1.0, 0.75, 0.35, 0.6)],
	&"pellet": [28.0, 2.8, Color(1.0, 0.92, 0.65), Color(1.0, 0.45, 0.1, 0.0), 6.0, Color(1.0, 0.6, 0.25, 0.55)],
	&"slug": [96.0, 4.2, Color(1.0, 1.0, 1.0), Color(0.55, 0.8, 1.0, 0.0), 12.0, Color(0.7, 0.88, 1.0, 0.75)],
}
const BLUE_LOOK := [26.0, 5.0, Color(0.85, 0.95, 1.0), Color(0.25, 0.5, 1.0, 0.0), 13.0, Color(0.35, 0.6, 1.0, 0.85)]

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
## The first N px of the path are still inside the gun: no tracer drawn there
## (bullets start near the shooter's middle so point-blank hits still count).
var muzzle_px: float = 0.0
## Half the width of the bullet's hit lane (see the class doc).
var hit_radius: float = 0.0

var _travelled: float = 0.0
var _exclude: Array[RID] = []
var _done: bool = false
var _direct: Node = null
var _trail: CPUParticles2D = null
var _flame: Sprite2D = null
var _t: float = 0.0


## Fires one bullet. opts (all optional): speed, range, crit, pierce,
## explosion_radius, knockback, kind, weapon_id, muzzle_px, radius (hit lane
## half-width; default GUN_BULLET_RADIUS for RED, GUN_ENEMY_BULLET_RADIUS for BLUE).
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
	bullet.muzzle_px = float(opts.get("muzzle_px", 0.0))
	var lane := GameConfig.GUN_BULLET_RADIUS if p_team == GameConfig.Team.RED else GameConfig.GUN_ENEMY_BULLET_RADIUS
	bullet.hit_radius = float(opts.get("radius", lane))
	parent.add_child(bullet)
	bullet.global_position = from
	bullet.rotation = 0.0
	return bullet


func _ready() -> void:
	var source := _source()
	if source is CollisionObject2D:
		_exclude.append((source as CollisionObject2D).get_rid())
	material = GunFx.ADD
	if kind == &"rocket":
		_build_rocket()
	if explosion_radius > 0.0:
		GunWorldFx.ensure(get_parent())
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
		var hit := _cast(space, from, to)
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
		return
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if _flame:
		var flicker := 0.85 + 0.3 * absf(sin(_t * 47.0)) + 0.1 * sin(_t * 91.0)
		_flame.scale = Vector2(0.5 * flicker, 0.5 * (0.9 + 0.2 * sin(_t * 63.0)))


## The first thing between `from` and `to` (see "fat" in the class doc).
func _cast(space: PhysicsDirectSpaceState2D, from: Vector2, to: Vector2) -> Dictionary:
	var hit := _ray(space, from, to, _exclude)
	if not hit.is_empty() or hit_radius <= 0.0:
		return hit
	var best := {}
	var best_dist := INF
	var side := direction.orthogonal() * hit_radius
	for offset: Vector2 in [side, -side]:
		var skip: Array[RID] = _exclude.duplicate()
		for _j in 4:
			var h := _ray(space, from + offset, to + offset, skip)
			if h.is_empty():
				break
			var target := Combat.target_of(h.collider)
			if _is_building(target) or not _lane_target(target):
				skip.append(h.rid)
				continue
			var dist := from.distance_to(h.position - offset)
			if dist < best_dist:
				best_dist = dist
				best = h
				best.position = h.position - offset  # back on the centre line
			break
	return best


func _ray(space: PhysicsDirectSpaceState2D, from: Vector2, to: Vector2, exclude: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, _mask())
	query.exclude = exclude
	return space.intersect_ray(query)


## Characters the side lines may catch.
func _lane_target(target: Node) -> bool:
	if team == GameConfig.Team.RED:
		return Combat.can_hit_now(target, _source())
	return Combat.is_red_target(target)


## The shooter, or null once it's gone (raiders and villagers can be freed while
## their bullets fly). Never touch `shooter` directly.
func _source() -> Node:
	return shooter if is_instance_valid(shooter) else null


## A shot of the player (screen feel is only for those).
func _from_player() -> bool:
	var source := _source()
	return source != null and source.is_in_group(&"player")


func _mask() -> int:
	return Combat.ATTACK_MASK if team == GameConfig.Team.RED else Combat.ENEMY_ATTACK_MASK


## Handles touching `collider`. Returns true if the bullet stops here.
func _on_hit(collider: Node, at: Vector2) -> bool:
	var target := Combat.target_of(collider)
	var source := _source()
	if team == GameConfig.Team.RED:
		if Combat.can_hit_now(target, source):
			if Combat.is_evading(target):  # v0.8: he rolled out of the way: fly on
				Combat.whiff(target)
				return false
			if explosion_radius > 0.0:
				_direct = target
				return true
			var feel := _hit_feel()
			Combat.try_hit_feel(target, damage, source, crit, at - direction * 40.0, knockback, feel.x, feel.y)
			if pierce > 0 and not _is_building(target):
				pierce -= 1
				GunFx.impact(get_parent(), at + _lift(), &"flesh", direction, _impact_strength())
				return false
			return true
		# Enemies you may not hurt yet (daylight): fly through. Buildings stop it.
		return _is_building(target)
	# BLUE bullet.
	if target.is_in_group("blue_house") or target.is_in_group("blue_building") or target.is_in_group("enemy"):
		return false
	if Combat.is_red_target(target):
		if explosion_radius <= 0.0:
			Combat.try_hit_red(target, damage, source, at - direction * 40.0)
		return true
	return _is_building(target)


## (shake, hit-stop) for one hit of a RED bullet: guns that fire often shake less
## per hit and skip the hit-stop. Only YOUR shots shake the screen (guards,
## militia and turrets fire RED bullets too).
func _hit_feel() -> Vector2:
	if not _from_player():
		return Vector2.ZERO
	var weapon := WeaponCatalog.get_by_id(weapon_id) if weapon_id != &"" else null
	if weapon == null or weapon.kind != WeaponData.Kind.GUN:
		return Vector2(0.04, 0.0)
	var often := clampf(weapon.cooldown / 0.6, 0.12, 1.0)
	var shake := GameConfig.GUN_HIT_SHAKE * often * (0.45 if weapon.pellets > 1 else 1.0)
	var stop := 0.0
	if not weapon.automatic:
		stop = GameConfig.GUN_HIT_STOP_SEC * (2.3 if crit else 1.0)
	return Vector2(shake, stop)


func _impact_strength() -> float:
	var s := 1.0
	match kind:
		&"pellet": s = 0.55
		&"slug": s = 1.4
	if weapon_id == &"smg" or weapon_id == &"minigun":
		s = 0.6
	return s * (1.35 if crit else 1.0)


func _is_building(node: Node) -> bool:
	if node is StaticBody2D:
		return true
	for group in [&"red_house", &"blue_house", &"red_building", &"blue_building", &"red_defense"]:
		if node.is_in_group(group):
			return true
	return false


func _surface_of(collider: Node) -> StringName:
	return &"wood" if _is_building(Combat.target_of(collider)) else &"flesh"


func _lift() -> Vector2:
	return Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT)


func _finish(at: Vector2, surface: StringName) -> void:
	_done = true
	global_position = at
	if explosion_radius > 0.0:
		_explode(at)
	else:
		Events.bullet_impact.emit(at, surface)
		var fx_at := at if surface == &"ground" else at + _lift()
		GunFx.impact(get_parent(), fx_at, surface, direction, _impact_strength() if team == GameConfig.Team.RED else 0.8)
	if kind == &"slug" and team == GameConfig.Team.RED:
		_leave_slug_trail(at)
	_release_trail()
	queue_free()


func _explode(at: Vector2) -> void:
	Events.explosion.emit(at, explosion_radius, team)
	var power := knockback if knockback >= 0.0 else 700.0
	if team == GameConfig.Team.RED:
		var direct := _direct if is_instance_valid(_direct) else null
		Combat.blast_all(at, explosion_radius, damage, power, _source(), direct)
		return
	for group in Combat.RED_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			var body := node as Node2D
			if body and body.visible and body.global_position.distance_to(at) <= explosion_radius:
				Combat.try_hit_red(body, damage, _source(), at, power * 0.4)


# --- Looks -----------------------------------------------------------------------

func _draw() -> void:
	if kind == &"rocket" and team == GameConfig.Team.RED:
		return  # the rocket sprite + flame children draw it
	var look: Array = BLUE_LOOK if team == GameConfig.Team.BLUE else LOOKS.get(kind, LOOKS[&"bullet"])
	var shown := _travelled - muzzle_px
	if shown <= 0.0:
		return
	var length := minf(float(look[0]) * (1.25 if crit else 1.0), shown)
	var width: float = look[1]
	var head := _lift()
	var tail := head - direction * length
	var side := direction.orthogonal() * width * 0.5
	var head_col: Color = look[2]
	var tail_col: Color = look[3]
	draw_polygon(PackedVector2Array([tail, head + side, head + direction * width, head - side]),
		PackedColorArray([tail_col, head_col, head_col, head_col]))
	var glow: float = look[4] * (1.3 if crit else 1.0)
	draw_texture_rect(TEX_GLOW, Rect2(head - Vector2(glow, glow), Vector2(glow, glow) * 2.0), false, look[5])
	if team == GameConfig.Team.BLUE:
		draw_circle(head, width * 0.7, Color(0.9, 0.97, 1.0))


func _build_rocket() -> void:
	var lift := _lift()
	# Smoke trail (left behind in the world, outlives the rocket).
	_trail = CPUParticles2D.new()
	_trail.texture = TEX_PUFF
	_trail.amount = 120
	_trail.lifetime = 1.1
	_trail.local_coords = false
	# The trail node turns with the rocket; puffs start anywhere on the stretch
	# it covers in one frame (no gaps at low frame rates).
	_trail.rotation = direction.angle()
	_trail.direction = Vector2.LEFT
	_trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_trail.emission_rect_extents = Vector2(speed / 60.0, 1.5)
	_trail.spread = 14.0
	_trail.initial_velocity_min = 10.0
	_trail.initial_velocity_max = 40.0
	_trail.gravity = Vector2(0, -26)
	_trail.damping_min = 20.0
	_trail.damping_max = 40.0
	_trail.scale_amount_min = 0.17
	_trail.scale_amount_max = 0.3
	_trail.scale_amount_curve = GunFx._get_grow_curve()
	_trail.angle_min = 0.0
	_trail.angle_max = 360.0
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	grad.colors = PackedColorArray([Color(1.0, 0.86, 0.6, 0.8), Color(0.85, 0.83, 0.8, 0.55), Color(0.6, 0.6, 0.62, 0.0)])
	_trail.color_ramp = grad
	_trail.position = lift - direction * (14.0 + speed / 60.0)
	_trail.z_as_relative = false
	_trail.z_index = Fx.FX_Z - 2
	add_child(_trail)
	_trail.emitting = true
	# Exhaust flame (glows) behind the rocket body.
	_flame = Sprite2D.new()
	_flame.texture = TEX_FLAME
	_flame.centered = false
	_flame.offset = Vector2(-TEX_FLAME.get_width() + 2.0, -TEX_FLAME.get_height() / 2.0)
	_flame.material = GunFx.ADD
	_flame.position = lift - direction * 12.0
	_flame.rotation = direction.angle()
	_flame.scale = Vector2(0.5, 0.5)
	add_child(_flame)
	var body := Sprite2D.new()
	body.texture = TEX_ROCKET
	body.position = lift
	body.rotation = direction.angle()
	body.scale = Vector2(0.5, 0.5)
	# Don't draw it upside down when flying left (the light comes from the top).
	if direction.x < -0.01:
		body.flip_v = true
	add_child(body)


## The rocket's smoke trail stays in the world and fades out.
func _release_trail() -> void:
	if _trail == null or not is_instance_valid(_trail):
		return
	var parent := get_parent()
	var keep := _trail
	_trail = null
	var at := keep.global_position
	remove_child(keep)
	parent.add_child(keep)
	keep.global_position = at
	keep.emitting = false
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = keep.lifetime + 0.1
	timer.timeout.connect(keep.queue_free)
	keep.add_child(timer)
	timer.start()


## A rifle slug leaves a thin white streak along its path that fades.
func _leave_slug_trail(end: Vector2) -> void:
	var trail := _SlugTrail.new()
	trail.a = end - direction * maxf(0.0, _travelled - muzzle_px) + _lift()
	trail.b = end + _lift()
	trail.material = GunFx.ADD
	trail.z_as_relative = false
	trail.z_index = Fx.FX_Z - 1
	get_parent().add_child(trail)
	var tween := trail.create_tween()
	tween.tween_property(trail, "modulate:a", 0.0, 0.35).from(0.45)
	tween.tween_callback(trail.queue_free)


class _SlugTrail extends Node2D:
	var a: Vector2
	var b: Vector2

	func _draw() -> void:
		draw_line(a, b, Color(0.75, 0.88, 1.0, 0.6), 2.0, true)
		draw_line(a, b, Color(0.6, 0.75, 1.0, 0.18), 6.0, true)
