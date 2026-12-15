extends Node2D
## v0.10 [RIVAL]: the neighbor's KO launch inside a room. The Mayhem director's KO ragdoll
## keeps to the outdoor walk area, so a knock-out indoors shows this instead: a copy of
## his sprite flies off the way the last hit went, spinning, bounces once off the floor
## and poofs. Purely visual (the real body is hidden and respawns at home).

const SPEED := 330.0
const UP_SPEED := 420.0
const GRAVITY := 1500.0

var _pivot: Node2D = null
var _vel: Vector2 = Vector2.ZERO
var _z: float = 0.0
var _vz: float = UP_SPEED
var _spin: float = 12.0
var _bounced: bool = false
var _bounds: Rect2 = Rect2()
var _half_height: float = 32.0


## Call right after adding this node (to the world, at his feet).
func launch(sprite: Sprite2D, direction: Vector2) -> void:
	z_as_relative = false
	z_index = 30
	var dir := direction.normalized() if direction.length() > 0.01 else Vector2.RIGHT
	if absf(dir.x) < 0.35:
		dir.x = 0.35 * (1.0 if randf() < 0.5 else -1.0)
	_vel = Vector2(dir.x, dir.y * 0.4).normalized() * SPEED
	_spin = signf(_vel.x) * 13.0
	# Stay inside the room he was knocked out in.
	_bounds = Rect2(global_position - Vector2(300, 100), Vector2(600, 200))
	for child in get_parent().get_children():
		var room := child as Interior
		if room != null and room.get_bounds().has_point(global_position):
			_bounds = room.get_walk_rect().grow(10.0)
	_pivot = Node2D.new()
	add_child(_pivot)
	if sprite != null:
		var clone := sprite.duplicate(0) as Sprite2D
		var rect := sprite.get_rect()
		clone.visible = true
		clone.rotation = 0.0
		clone.skew = 0.0
		clone.modulate = Color.WHITE
		clone.self_modulate = Color(2.4, 2.2, 2.2)
		if clone.has_meta(&"base_scale"):
			clone.remove_meta(&"base_scale")
		clone.position = -rect.get_center() * clone.scale
		_half_height = rect.size.y * absf(clone.scale.y) * 0.5
		_pivot.add_child(clone)
		var tween := clone.create_tween()
		tween.tween_property(clone, "self_modulate", Color.WHITE, 0.25)
	_pivot.position.y = -_half_height
	Fx.burst(get_parent(), global_position + Vector2(0, -30), &"stars", Color.WHITE, 1.0)


func _process(delta: float) -> void:
	if _pivot == null:
		return
	position += _vel * delta
	if position.x < _bounds.position.x or position.x > _bounds.end.x:
		_vel.x *= -0.6
		position.x = clampf(position.x, _bounds.position.x, _bounds.end.x)
	if position.y < _bounds.position.y or position.y > _bounds.end.y:
		_vel.y *= -0.6
		position.y = clampf(position.y, _bounds.position.y, _bounds.end.y)
	_vz -= GRAVITY * delta
	_z += _vz * delta
	_pivot.rotation += _spin * delta
	if _z <= 0.0:
		_z = 0.0
		if not _bounced:
			_bounced = true
			_vz = UP_SPEED * 0.5
			_vel *= 0.5
			_spin *= 0.6
			Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 0.8)
		else:
			Fx.burst(get_parent(), global_position + Vector2(0, -24), &"poof", Color.WHITE, 1.0)
			Events.mayhem_cue.emit(&"ko_poof", global_position)
			queue_free()
			return
	_pivot.position.y = -_z - _half_height
