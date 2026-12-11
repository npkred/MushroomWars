class_name Player
extends CharacterBody2D
## The red mushroom (you).
##
## Controls: WASD/arrows move, E interacts (plant, water, harvest, doors...),
## Space/J attacks with the equipped weapon (damage only at night), Q switches weapon.
## Aim = the last direction you moved (8 directions).
## Can be outdoors (current_interior == null) or inside an Interior room;
## enter_area() moves the player and re-limits the camera.
## Has the game Camera2D as a child (zoom from GameConfig.CAMERA_ZOOM).
## Collides with buildings (physics layer 4) but walks over farm plots.
## Stats (speed, damage) come from GameState so upgrades apply instantly.

@onready var sprite: Sprite2D = $Sprite2D
@onready var health: HealthComponent = $HealthComponent
@onready var interact_area: Area2D = $InteractArea
@onready var weapon_pivot: Node2D = $WeaponPivot
@onready var weapon_sprite: Sprite2D = $WeaponPivot/WeaponSprite
@onready var attack_fx: Polygon2D = $WeaponPivot/AttackFx
@onready var health_bar: ProgressBar = $HealthBar
@onready var camera: Camera2D = $Camera2D

const ARROW_SCENE := preload("res://scenes/combat/arrow/arrow.tscn")

var spawn_position: Vector2
## Direction attacks go (last movement direction, normalized).
var aim: Vector2 = Vector2.RIGHT
## The room the player is in, or null when outdoors.
var current_interior: Interior = null
## True while walking through a door (Main fades the screen).
var frozen: bool = false
var _attack_cooldown: float = 0.0
var _attack_queued: bool = false
var _swing_tween: Tween
var _knocked_out: bool = false
var _current_interactable: Node = null
var _last_prompt: String = ""


func _ready() -> void:
	add_to_group("player")
	spawn_position = global_position
	health.setup(GameConfig.PLAYER_MAX_HP)
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	attack_fx.visible = false
	Events.weapon_equipped.connect(func(_id: StringName) -> void: _show_weapon())
	_show_weapon()
	camera.zoom = Vector2.ONE * GameConfig.CAMERA_ZOOM
	camera.position_smoothing_speed = GameConfig.CAMERA_SMOOTHING_SPEED
	camera.reset_smoothing.call_deferred()
	_on_health_changed(health.current_health, health.max_health)


func _physics_process(delta: float) -> void:
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if _knocked_out or GameState.is_game_over or frozen:
		velocity = Vector2.ZERO
		return

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = input * GameState.get_player_speed()
	move_and_slide()
	var walk := get_walk_rect()
	global_position = global_position.clamp(walk.position, walk.end)

	if input.length() > 0.1:
		aim = input.normalized()
		if absf(input.x) > 0.1:
			sprite.flip_h = input.x < 0
		_aim_weapon()

	if _attack_queued:
		_attack_queued = false
		_perform_attack()

	_update_interact_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if _knocked_out or GameState.is_game_over or frozen:
		return
	if event.is_action_pressed("attack"):
		attack()
	elif event.is_action_pressed("switch_weapon"):
		GameState.cycle_weapon()
	elif event.is_action_pressed("interact") and is_instance_valid(_current_interactable):
		_current_interactable.interact(self)
		_update_interact_prompt()


## Queues an attack with the equipped weapon. It happens on the next physics
## frame (physics queries are only safe there).
func attack() -> void:
	if _attack_cooldown <= 0.0:
		_attack_queued = true


func _perform_attack() -> void:
	if _attack_cooldown > 0.0:
		return
	var weapon := GameState.get_equipped_weapon()
	_attack_cooldown = weapon.cooldown
	if weapon.kind == WeaponData.Kind.RANGED:
		_shoot_arrow(weapon)
	else:
		_melee_attack(weapon)


## Hits every valid body in a circle in front of you (at feet level, where
## footprints and feet shapes are).
func _melee_attack(weapon: WeaponData) -> void:
	_play_swing(weapon)
	var shape := CircleShape2D.new()
	shape.radius = weapon.reach
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, global_position + Vector2(0, -8) + aim * weapon.reach * 0.75)
	query.collision_mask = Combat.ATTACK_MASK
	query.exclude = [get_rid()]
	var already_hit := {}
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var body: Node = hit.collider
		if already_hit.has(body):
			continue
		already_hit[body] = true
		Combat.try_hit(body, GameState.get_weapon_damage(weapon), self)


func _shoot_arrow(weapon: WeaponData) -> void:
	var arrow := ARROW_SCENE.instantiate() as Arrow
	get_parent().add_child(arrow)
	arrow.setup(self, global_position + aim * 20.0, aim, weapon, GameState.get_weapon_damage(weapon))
	var tween := create_tween()
	tween.tween_property(weapon_sprite, "position:x", -6.0, 0.06)
	tween.tween_property(weapon_sprite, "position:x", 0.0, 0.12)


## Moves the player to a room (or outdoors when interior is null) and sets the
## camera limits to match. Main calls this halfway through the door fade.
func enter_area(interior: Interior, destination: Vector2) -> void:
	current_interior = interior
	global_position = destination
	velocity = Vector2.ZERO
	var bounds := interior.get_bounds() if interior else Rect2(Vector2.ZERO, GameConfig.WORLD_SIZE)
	camera.limit_left = int(bounds.position.x)
	camera.limit_top = int(bounds.position.y)
	camera.limit_right = int(bounds.end.x)
	camera.limit_bottom = int(bounds.end.y)
	camera.reset_smoothing()
	Events.area_changed.emit(interior)


func get_walk_rect() -> Rect2:
	return current_interior.get_walk_rect() if current_interior else GameConfig.WALK_AREA


func take_damage(amount: int, _attacker: Node = null) -> void:
	if _knocked_out:
		return
	health.take_damage(amount)
	Fx.hit_flash(sprite)


func is_knocked_out() -> bool:
	return _knocked_out


# --- Interaction -----------------------------------------------------------------

## Picks the closest "interactable" in reach, highlights it (if it can be
## highlighted) and shows its prompt. Prompt text is re-read every frame so
## live values (growth %) stay current; the signal only fires on changes.
func _update_interact_prompt() -> void:
	var best: Node = null
	var best_dist := INF
	for area in interact_area.get_overlapping_areas():
		if area.is_in_group("interactable") and area.has_method("interact"):
			var d := global_position.distance_squared_to(area.global_position)
			if d < best_dist:
				best = area
				best_dist = d
	if best != _current_interactable:
		if is_instance_valid(_current_interactable) and _current_interactable.has_method("set_highlighted"):
			_current_interactable.set_highlighted(false)
		_current_interactable = best
		if best and best.has_method("set_highlighted"):
			best.set_highlighted(true)
	var text := ""
	if best and best.has_method("get_interact_prompt"):
		text = best.get_interact_prompt()
	if text != _last_prompt:
		_last_prompt = text
		Events.interact_prompt_changed.emit(text)


# --- Knock-out / respawn --------------------------------------------------------

func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	Events.player_health_changed.emit(current, maximum)


func _on_died() -> void:
	_knocked_out = true
	visible = false
	Events.player_knocked_out.emit()
	Events.show_message.emit("You got knocked out! Respawning at home...")
	await get_tree().create_timer(GameConfig.PLAYER_RESPAWN_SEC).timeout
	enter_area(null, spawn_position)
	health.heal_full()
	visible = true
	_knocked_out = false
	Events.player_respawned.emit()


# --- Weapon visuals --------------------------------------------------------------

## Puts the equipped weapon's sprite in your hand (none for fists).
func _show_weapon() -> void:
	var weapon := GameState.get_equipped_weapon()
	weapon_sprite.texture = weapon.held_texture
	weapon_sprite.visible = weapon.held_texture != null
	if weapon.held_texture:
		var size := weapon.held_texture.get_size()
		# Melee: hold the handle (left end). Bow: hold it near the middle.
		var grip_x := 6.0 if weapon.kind == WeaponData.Kind.MELEE else size.x * 0.75
		weapon_sprite.offset = Vector2(-grip_x, -size.y / 2.0)
	_aim_weapon()


func _aim_weapon() -> void:
	if _swing_tween and _swing_tween.is_running():
		return
	weapon_pivot.rotation = aim.angle()
	# Don't draw the weapon upside down when aiming left.
	weapon_pivot.scale.y = -1.0 if aim.x < -0.01 else 1.0


func _play_swing(weapon: WeaponData) -> void:
	Fx.pop(sprite, 0.12)
	if weapon.held_texture == null:
		attack_fx.visible = true
		attack_fx.modulate.a = 1.0
		var fx_tween := create_tween()
		fx_tween.tween_property(attack_fx, "modulate:a", 0.0, 0.15)
		fx_tween.tween_callback(func() -> void: attack_fx.visible = false)
		return
	var base := aim.angle()
	var dir := weapon_pivot.scale.y
	if _swing_tween:
		_swing_tween.kill()
	_swing_tween = create_tween()
	weapon_pivot.rotation = base - 1.3 * dir
	_swing_tween.tween_property(weapon_pivot, "rotation", base + 1.1 * dir, 0.12)
	_swing_tween.tween_property(weapon_pivot, "rotation", base, 0.1)
