class_name GuardSnail
extends CharacterBody2D
## v0.10 [ARMS]: the guard snail. Slow and very tough, bought once in the shop (the
## upgrade "arms_guard_snail"). By day it dozes at its post beside your Town Hall. At
## night it crawls at the nearest enemy within GameConfig.SNAIL_GUARD_RADIUS (ground px)
## of that post and bites it (Combat.try_hit_defense: a defense's hit, the perk stat
## "defense_damage"; a KO by its bite bumps the medal stat "snail_kos").
## The blue side may hurt it (group `red_defense`, physics layer 2 like your helpers).
## Knocked out, it hides in its shell where it is (no target, no collisions) and comes
## back at dawn, whole, at its post. Group `guard_snail`. Nothing of it is saved but the
## upgrade: after a load it stands at its post with full HP.
## Stats: GameState.get_snail_max_hp() / get_snail_damage() / get_snail_speed().

const ART := "res://assets/sprites/arms/hd/"
const BAR_SIZE := Vector2(30, 4)

var field: ArmsField = null
var health: HealthComponent = null
var sprite: Sprite2D = null
## Bites landed / enemies its bite knocked out (tests read these).
var bites: int = 0
var kos: int = 0

var _in_shell: bool = false
var _target: Node2D = null
var _retarget: float = 0.0
var _cooldown: float = 0.0
var _bar: Node2D = null


func _ready() -> void:
	add_to_group(&"guard_snail")
	add_to_group(&"red_defense")
	collision_layer = 2
	collision_mask = 9
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 11.0
	shape_node.shape = circle
	shape_node.position = Vector2(0, -6)
	add_child(shape_node)
	var shadow := GroundShadow.new()
	shadow.name = "Shadow"
	add_child(shadow)
	BuildingArt.place_shadow(shadow, BuildingArt.load_tex(ART + "snail_shadow.png"))
	# (The shadow art is centred on the model's middle, 5 px above the feet.)
	shadow.position = Vector2(0, -5)
	sprite = Sprite2D.new()
	sprite.name = "Sprite2D"
	add_child(sprite)
	_show("snail")
	health = HealthComponent.new()
	health.name = "HealthComponent"
	health.max_health = GameState.get_snail_max_hp()
	add_child(health)
	health.died.connect(_on_died)
	_bar = Node2D.new()
	_bar.name = "Bar"
	_bar.z_index = 5
	_bar.material = MayhemFx.unshaded_material(false)
	_bar.draw.connect(_draw_bar)
	add_child(_bar)
	health.health_changed.connect(func(_c: int, _m: int) -> void: _bar.queue_redraw())
	Events.day_started.connect(_on_day_started)
	global_position = get_post()


func get_post() -> Vector2:
	return field.get_snail_post() if is_instance_valid(field) else global_position


func is_knocked_out() -> bool:
	return _in_shell


func get_target() -> Node2D:
	return _target if is_instance_valid(_target) else null


## It just moved in: a pop, sparkles, a word.
func celebrate() -> void:
	Fx.pop(sprite, 0.25)
	Fx.burst(get_parent(), global_position + Vector2(0, -16), &"sparkle", Color(0.8, 1.0, 0.6))
	Events.sfx_cue.emit(&"turret_build", global_position)
	Events.show_message.emit("A guard snail moved in beside your house!")


func take_damage(amount: int, _attacker: Node = null) -> void:
	if _in_shell or amount <= 0:
		return
	health.take_damage(amount)
	Fx.hit_flash(sprite)


func _on_died() -> void:
	_in_shell = true
	_target = null
	velocity = Vector2.ZERO
	collision_layer = 0
	_show("snail_shell")
	_bar.queue_redraw()
	Fx.burst(get_parent(), global_position + Vector2(0, -12), &"poof", Color.WHITE, 0.6)
	Events.show_message.emit("Your guard snail hid in its shell. It comes back at dawn.")


## Dawn: out of the shell, whole again, back at its post.
func _on_day_started(_day: int) -> void:
	if TimeManager.resuming:
		return
	health.setup(GameState.get_snail_max_hp())
	_target = null
	if _in_shell:
		_in_shell = false
		collision_layer = 2
		global_position = get_post()
		_show("snail")
		Fx.pop(sprite, 0.25)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _in_shell or GameState.is_game_over:
		return
	if not TimeManager.is_night():
		_target = null
		_crawl_to(get_post(), 6.0)
		return
	_retarget -= delta
	if _retarget <= 0.0 or not _is_valid(_target):
		_retarget = 0.4
		_target = _find_target()
	if _target == null:
		_crawl_to(get_post(), 6.0)
	elif global_position.distance_to(_target.global_position) <= GameConfig.SNAIL_BITE_RANGE:
		velocity = Vector2.ZERO
		_face(_target.global_position)
		if _cooldown <= 0.0:
			_bite(_target)
	else:
		_crawl_to(_target.global_position, 4.0)


## An enemy it may bite right now, inside the guard circle around the post.
func _is_valid(body: Node2D) -> bool:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree() or not body.visible:
		return false
	if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
		return false
	if not Combat.can_hit_now(body, self):
		return false
	return MayhemFx.ground_distance(get_post(), body.global_position, GameConfig.DEFENSE_GROUND_SQUASH) <= GameConfig.SNAIL_GUARD_RADIUS


func _find_target() -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group(&"enemy"):
		var body := node as Node2D
		if not _is_valid(body):
			continue
		var dist := global_position.distance_squared_to(body.global_position)
		if dist < best_dist:
			best = body
			best_dist = dist
	return best


func _crawl_to(goal: Vector2, stop: float) -> void:
	if global_position.distance_to(goal) <= stop:
		velocity = Vector2.ZERO
		return
	var to := Nav.next_point(global_position, goal) - global_position
	if to.length() < 1.0:
		to = goal - global_position
	velocity = to.normalized() * GameState.get_snail_speed()
	_face(global_position + velocity)
	move_and_slide()
	global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)


func _bite(target: Node2D) -> void:
	_cooldown = GameConfig.SNAIL_BITE_COOLDOWN
	Fx.pop(sprite, 0.18)
	Events.sfx_cue.emit(&"arms_snail_bite", global_position)
	if not Combat.try_hit_defense(target, GameState.get_snail_damage(), self, global_position, GameConfig.SNAIL_BITE_KNOCKBACK):
		return
	bites += 1
	if not is_instance_valid(target) or (target.has_method("is_knocked_out") and target.call("is_knocked_out")):
		kos += 1
		Medals.bump("snail_kos")
		_target = null


func _face(point: Vector2) -> void:
	if absf(point.x - global_position.x) > 1.0:
		sprite.flip_h = point.x < global_position.x


func _show(frame: String) -> void:
	var tex := BuildingArt.load_tex(ART + frame + ".png")
	if tex == null:
		return
	# (Not BuildingArt.place(): a pop may be tweening the scale.)
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = Vector2(-floorf(tex.get_size().x / 2.0), -tex.get_size().y)
	if not sprite.has_meta(&"base_scale"):
		sprite.scale = Vector2(BuildingArt.SCALE, BuildingArt.SCALE)


func _draw_bar() -> void:
	if _in_shell or health == null or health.current_health >= health.max_health:
		return
	var origin := Vector2(-BAR_SIZE.x * 0.5, -40.0)
	_bar.draw_rect(Rect2(origin - Vector2.ONE, BAR_SIZE + Vector2(2, 2)), Color(0.05, 0.03, 0.02, 0.85))
	_bar.draw_rect(Rect2(origin, Vector2(BAR_SIZE.x * health.get_ratio(), BAR_SIZE.y)), Color(0.4, 0.85, 0.3))
