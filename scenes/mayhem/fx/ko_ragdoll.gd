extends Node2D
## KO launch (v0.6, stream B3): a ragdoll copy of a knocked-out enemy's sprite
## flies off the way the last hit went, spinning, in a fake-3D arc (ground
## speed + height + a shadow that stays on the ground), leaves a trail,
## bounces once or twice and poofs. Purely visual: the real body is hidden and
## respawns on its own timer. Spawned by the Mayhem director into Overworld/YSort
## (this node sits on the ground point, so y-sorting still works).

const SOFT := preload("res://assets/sprites/fx/soft_circle.png")

## Bounces before it poofs.
var max_bounces: int = 2
## Heavier = less ground speed after bounces, bigger thuds (boss).
var weight: float = 1.0
var tint: Color = Color.WHITE

var _pivot: Node2D
var _clone: Node2D
var _trail: Line2D
var _ground_vel: Vector2 = Vector2.ZERO
var _z: float = 0.0
var _vz: float = 0.0
var _spin: float = 0.0
var _bounces: int = 0
var _height: float = 64.0
var _shadow: Vector2 = Vector2(22, 7)
var _t: float = 0.0
var _ghost_t: float = 0.0
var _rest: float = -1.0
var _done: bool = false
var _base_scale: Vector2 = Vector2.ONE
var _rect_center: Vector2 = Vector2(0, -32)


## Copies `sprite` (frame, flip, scale, tint) and throws it. Call right after
## adding this node to the world, with its position = the enemy's feet.
## `power` = the knock-out hit's push (px/s, like GameState.get_knockback()).
func launch(sprite: Node2D, owner_body: Node2D, direction: Vector2, power: float, up_mult: float = 1.0) -> void:
	_pivot = Node2D.new()
	add_child(_pivot)
	_clone = _make_clone(sprite, owner_body)
	_pivot.add_child(_clone)
	var dir := direction.normalized() if direction.length() > 0.01 else Vector2.RIGHT
	# Mostly sideways (it's a side-ish view), a bit of depth.
	var ground_dir := Vector2(dir.x, dir.y * 0.55)
	if absf(ground_dir.x) < 0.35:
		ground_dir.x = 0.35 * (1.0 if randf() < 0.5 else -1.0)
	ground_dir = ground_dir.normalized()
	var speed := (GameConfig.KO_LAUNCH_SPEED + power * GameConfig.KO_LAUNCH_KNOCKBACK_SCALE) / sqrt(weight)
	_ground_vel = ground_dir * speed
	_vz = GameConfig.KO_LAUNCH_UP_SPEED * up_mult * randf_range(0.92, 1.08)
	_spin = signf(ground_dir.x) * randf_range(11.0, 16.0) / sqrt(weight)
	_shadow = Vector2(22, 7) * clampf(_height / 64.0, 0.6, 2.6)
	_trail = Line2D.new()
	_trail.top_level = true
	_trail.width = clampf(_height * 0.42, 14.0, 70.0)
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	var grad := Gradient.new()
	grad.set_color(0, Color(tint.r, tint.g, tint.b, 0.0))
	grad.set_color(1, Color(1, 1, 1, 0.55))
	_trail.gradient = grad
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.1))
	curve.add_point(Vector2(1, 1))
	_trail.width_curve = curve
	_trail.material = MayhemFx.unshaded_material(true)
	_trail.z_index = -1
	add_child(_trail)
	_update_pose()
	# Impact: white flash on the copy + a burst of stars where it got hit.
	_clone.self_modulate = Color(2.6, 2.4, 2.4)
	var tween := _clone.create_tween()
	tween.tween_property(_clone, "self_modulate", Color.WHITE, 0.25)
	var chest := global_position + Vector2(0, -_height * 0.5)
	Fx.burst(get_parent(), chest, &"stars", Color.WHITE, clampf(weight, 0.6, 2.5))
	MayhemFx.impact_flash(get_parent(), chest, _height * 1.4, Color(1.0, 0.95, 0.8))
	Events.mayhem_cue.emit(&"ko_launch", global_position)


func _make_clone(sprite: Node2D, owner_body: Node2D) -> Node2D:
	var clone: Node2D
	if sprite:
		clone = sprite.duplicate(0) as Node2D
	else:
		var s := Sprite2D.new()
		s.texture = preload("res://assets/sprites/characters/blue_mushroom.png")
		s.centered = false
		s.offset = Vector2(-29, -64)
		clone = s
	var gscale := sprite.global_transform.get_scale() if sprite else Vector2.ONE
	var rect := Rect2(-29, -64, 58, 64)
	if clone is Sprite2D and (clone as Sprite2D).texture:
		rect = (clone as Sprite2D).get_rect()
	clone.visible = true
	clone.rotation = 0.0
	clone.skew = 0.0
	clone.scale = gscale
	if clone.has_meta(&"base_scale"):
		clone.remove_meta(&"base_scale")
	_base_scale = gscale
	_rect_center = rect.get_center()
	clone.position = -_rect_center * gscale
	_height = rect.size.y * absf(gscale.y)
	# Same tint as on screen (rig/sprite modulates), minus wind-up glows.
	var m := Color.WHITE
	var node: Node = sprite.get_parent() if sprite else null
	while node != null and node is CanvasItem and node != owner_body:
		m *= (node as CanvasItem).modulate
		node = node.get_parent()
	clone.modulate = m
	return clone


func _process(delta: float) -> void:
	if _pivot == null or _done:
		return
	_t += delta
	if _rest >= 0.0:
		_rest -= delta
		if _rest <= 0.0:
			_poof()
		return
	position += _ground_vel * delta
	var area := GameConfig.WALK_AREA.grow(30.0)
	if position.x < area.position.x or position.x > area.end.x:
		_ground_vel.x *= -0.6
		position.x = clampf(position.x, area.position.x, area.end.x)
	if position.y < area.position.y or position.y > area.end.y:
		_ground_vel.y *= -0.6
		position.y = clampf(position.y, area.position.y, area.end.y)
	_vz -= GameConfig.KO_LAUNCH_GRAVITY * delta
	_z += _vz * delta
	_pivot.rotation += _spin * delta
	if _z <= 0.0:
		_z = 0.0
		_land()
	_update_pose()
	_ghost_t -= delta
	if _ghost_t <= 0.0 and _z > 12.0:
		_ghost_t = 0.05
		_ghost()


func _land() -> void:
	if _bounces < max_bounces and absf(_vz) > 140.0:
		_bounces += 1
		_vz = -_vz * GameConfig.KO_BOUNCE_KEEP
		_ground_vel *= 0.55
		_spin *= 0.55
		var squash := Vector2(1.3, 0.75)
		_pivot.scale = squash
		var tween := _pivot.create_tween()
		tween.tween_property(_pivot, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 0.8 * weight)
		Fx.burst(get_parent(), global_position + Vector2(0, -_height * 0.4), &"stars", Color.WHITE, 0.4)
		Fx.shake(clampf(0.1 * weight, 0.08, 0.45))
		Events.mayhem_cue.emit(&"ko_bounce", global_position)
	else:
		# Comes to rest, flat on its back for a beat, then poof.
		_vz = 0.0
		_ground_vel = Vector2.ZERO
		_spin = 0.0
		var tween := _pivot.create_tween()
		var flat := PI * 0.5 * (1.0 if fmod(_pivot.rotation + TAU * 8.0, TAU) < PI else -1.0)
		tween.tween_property(_pivot, "rotation", flat, 0.12)
		Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 0.6 * weight)
		_rest = 0.22


func _update_pose() -> void:
	# Fake 3D: the body rises off the ground; high up it draws over neighbours
	# and looks a bit bigger (closer to the camera).
	var lift := clampf(_z / 260.0, 0.0, 0.35)
	_pivot.position = Vector2(0, -_z - _height * 0.5 * _pivot.scale.y)
	_clone.scale = _base_scale * (1.0 + lift)
	_clone.position = -_rect_center * _clone.scale
	z_index = 4 if _z > 26.0 else 0
	if _trail:
		_trail.add_point(_pivot.global_position)
		while _trail.get_point_count() > 14:
			_trail.remove_point(0)
		_trail.modulate = MayhemFx.unlit(0.7)
	queue_redraw()


func _ghost() -> void:
	var ghost := _clone.duplicate(0) as Node2D
	get_parent().add_child(ghost)
	ghost.global_transform = _clone.global_transform
	ghost.z_as_relative = false
	ghost.z_index = 2
	ghost.modulate = Color(tint.r, tint.g, tint.b, 0.35) * Color(1.2, 1.2, 1.4)
	ghost.self_modulate = Color.WHITE
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tween.tween_callback(ghost.queue_free)


func _poof() -> void:
	_done = true
	var chest := global_position + Vector2(0, -_height * 0.35)
	Fx.burst(get_parent(), chest, &"poof", tint.lerp(Color.WHITE, 0.6), clampf(weight, 0.7, 2.2))
	Fx.burst(get_parent(), chest, &"sparkle", Color.WHITE, 0.6)
	Events.mayhem_cue.emit(&"ko_poof", global_position)
	var tween := create_tween()
	tween.tween_property(_pivot, "scale", Vector2(1.3, 1.3), 0.06)
	tween.tween_property(_pivot, "scale", Vector2.ZERO, 0.12).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


func _draw() -> void:
	# Shadow on the ground: smaller and fainter the higher it flies.
	var k := clampf(1.0 - _z / 300.0, 0.35, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, _shadow.y / _shadow.x) * k)
	draw_circle(Vector2.ZERO, _shadow.x, Color(0, 0, 0, 0.3 * k))


## True while it is still in the air or bouncing (tests).
func is_flying() -> bool:
	return not _done
