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
## Farm/chop actions call play_action(): a short busy moment with a tool in
## hand (watering can, axe). Holding E repeats actions on the next spot/tree
## (interactables opt in with can_repeat_interact()).
## v0.5: Shift/K dodge-rolls (invulnerable for GameConfig.DODGE_IFRAMES_SEC),
## swings and arrows can crit, enemy hits push you back, a lantern lights
## the night (NightLight child), BodyAnimator makes you waddle.

@onready var sprite: Sprite2D = $Sprite2D
@onready var health: HealthComponent = $HealthComponent
@onready var interact_area: Area2D = $InteractArea
@onready var weapon_pivot: Node2D = $WeaponPivot
@onready var weapon_sprite: Sprite2D = $WeaponPivot/WeaponSprite
@onready var attack_fx: Polygon2D = $WeaponPivot/AttackFx
@onready var health_bar: ProgressBar = $HealthBar
@onready var camera: Camera2D = $Camera2D
@onready var body_animator: BodyAnimator = $BodyAnimator

const ARROW_SCENE := preload("res://scenes/combat/arrow/arrow.tscn")
const TOOL_TEXTURES := {
	&"water": preload("res://assets/sprites/tools/hd/watering_can.png"),
	&"chop": preload("res://assets/sprites/tools/hd/axe.png"),
}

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
## Seconds left of the current farm/chop action (can't move meanwhile).
var _busy: float = 0.0
var _repeat_wait: float = 0.0
var _tool_tween: Tween
var _last_prompt: String = ""
## Dodge roll: time left of the roll, cooldown, invulnerability, direction.
var _roll_time: float = 0.0
var _roll_cooldown: float = 0.0
var _iframes: float = 0.0
var _roll_dir: Vector2 = Vector2.RIGHT
var _roll_queued: bool = false
var _ghost_timer: float = 0.0
## Push from enemy hits (fades out).
var _knockback: Vector2 = Vector2.ZERO
var _step_timer: float = 0.0


func _ready() -> void:
	add_to_group("player")
	spawn_position = global_position
	health.setup(GameState.get_player_max_hp())
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	attack_fx.visible = false
	Events.weapon_equipped.connect(func(_id: StringName) -> void: _show_weapon())
	Events.day_started.connect(_on_day_started)
	Events.stats_changed.connect(_on_stats_changed)
	_show_weapon()
	camera.zoom = Vector2.ONE * GameConfig.CAMERA_ZOOM
	camera.position_smoothing_speed = GameConfig.CAMERA_SMOOTHING_SPEED
	camera.reset_smoothing.call_deferred()
	_on_health_changed(health.current_health, health.max_health)


func _physics_process(delta: float) -> void:
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_roll_cooldown = maxf(0.0, _roll_cooldown - delta)
	_iframes = maxf(0.0, _iframes - delta)
	if _knocked_out or GameState.is_game_over or frozen:
		velocity = Vector2.ZERO
		_roll_queued = false
		return
	if _roll_queued:
		_roll_queued = false
		_start_roll()
	if _roll_time > 0.0:
		_process_roll(delta)
		return
	if _busy > 0.0:
		_busy -= delta
		velocity = Vector2.ZERO
		if _busy <= 0.0:
			_show_weapon()
		_update_interact_prompt()
		return

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = input * GameState.get_player_speed() + _knockback
	_knockback = _knockback.lerp(Vector2.ZERO, minf(1.0, GameConfig.KNOCKBACK_DECAY * delta))
	move_and_slide()
	var walk := get_walk_rect()
	global_position = global_position.clamp(walk.position, walk.end)
	if input.length() > 0.1:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.3
			Fx.burst(get_parent(), global_position + Vector2(0, -2), &"dust", Color.WHITE, 0.3)

	if input.length() > 0.1:
		aim = input.normalized()
		if absf(input.x) > 0.1:
			sprite.flip_h = input.x < 0
		_aim_weapon()

	if _attack_queued:
		_attack_queued = false
		_perform_attack()

	_update_interact_prompt()
	_repeat_held_interact(delta)


## Holding E keeps planting / watering / harvesting / chopping.
func _repeat_held_interact(delta: float) -> void:
	_repeat_wait -= delta
	if _repeat_wait > 0.0 or not Input.is_action_pressed("interact"):
		return
	if is_instance_valid(_current_interactable) and _current_interactable.has_method("can_repeat_interact") \
			and _current_interactable.can_repeat_interact():
		_do_interact()


func _do_interact() -> void:
	_repeat_wait = GameConfig.INTERACT_REPEAT_SEC
	_current_interactable.interact(self)
	_update_interact_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if _knocked_out or GameState.is_game_over or frozen:
		return
	if event.is_action_pressed("attack"):
		attack()
	elif event.is_action_pressed("dodge"):
		dodge()
	elif event.is_action_pressed("switch_weapon"):
		GameState.cycle_weapon()
	elif event.is_action_pressed("interact") and is_instance_valid(_current_interactable) and _busy <= 0.0:
		_do_interact()


## Queues an attack with the equipped weapon. It happens on the next physics
## frame (physics queries are only safe there).
func attack() -> void:
	if _attack_cooldown <= 0.0:
		_attack_queued = true


## Queues a dodge roll (performed on the next physics frame).
func dodge() -> void:
	if can_dodge():
		_roll_queued = true


func can_dodge() -> bool:
	return _roll_cooldown <= 0.0 and _roll_time <= 0.0 and _busy <= 0.0 \
		and not _knocked_out and not frozen and not GameState.is_game_over


func is_rolling() -> bool:
	return _roll_time > 0.0


func is_invulnerable() -> bool:
	return _iframes > 0.0


func _start_roll() -> void:
	if not can_dodge():
		return
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	_roll_dir = input.normalized() if input.length() > 0.1 else aim
	_roll_time = GameConfig.DODGE_SEC
	_roll_cooldown = GameState.get_dodge_cooldown()
	_iframes = GameConfig.DODGE_IFRAMES_SEC
	_knockback = Vector2.ZERO
	if absf(_roll_dir.x) > 0.1:
		sprite.flip_h = _roll_dir.x < 0
	body_animator.suspended = true
	# Spin around the body's middle instead of the feet.
	sprite.offset.y += 32.0
	sprite.position.y = -32.0
	var spin := TAU * (-1.0 if sprite.flip_h else 1.0)
	var tween := create_tween()
	sprite.rotation = 0.0
	tween.tween_property(sprite, "rotation", spin, GameConfig.DODGE_SEC).set_ease(Tween.EASE_OUT)
	Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 0.8)
	Audio.play(&"dodge")


func _process_roll(delta: float) -> void:
	_roll_time -= delta
	var t := 1.0 - _roll_time / GameConfig.DODGE_SEC
	velocity = _roll_dir * GameConfig.DODGE_SPEED * lerpf(1.0, 0.45, t)
	move_and_slide()
	var walk := get_walk_rect()
	global_position = global_position.clamp(walk.position, walk.end)
	_ghost_timer -= delta
	if _ghost_timer <= 0.0:
		_ghost_timer = 0.035
		Fx.afterimage(sprite)
	if _roll_time <= 0.0:
		_end_roll()


func _end_roll() -> void:
	_roll_time = 0.0
	sprite.rotation = 0.0
	sprite.offset.y -= 32.0
	sprite.position.y = 0.0
	body_animator.suspended = false
	Fx.pop(sprite, 0.12)


func _perform_attack() -> void:
	if _attack_cooldown > 0.0:
		return
	var weapon := GameState.get_equipped_weapon()
	_attack_cooldown = GameState.get_attack_cooldown(weapon)
	var crit := randf() < GameState.get_crit_chance()
	var damage := GameState.get_weapon_damage(weapon)
	if crit:
		damage = GameState.get_crit_damage(damage)
	if weapon.kind == WeaponData.Kind.GUN:
		_fire_gun(weapon, damage, crit)
	elif weapon.kind == WeaponData.Kind.RANGED:
		_shoot_arrow(weapon, damage, crit)
	else:
		_melee_attack(weapon, damage, crit)


## Hits every valid body in a circle in front of you (at feet level, where
## footprints and feet shapes are).
func _melee_attack(weapon: WeaponData, damage: int, crit: bool) -> void:
	_play_swing(weapon)
	Audio.play(&"swing", 0.0, 1.15 if crit else 1.0)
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
		Combat.try_hit(body, damage, self, crit)


func _shoot_arrow(weapon: WeaponData, damage: int, crit: bool) -> void:
	var arrow := ARROW_SCENE.instantiate() as Arrow
	get_parent().add_child(arrow)
	arrow.setup(self, global_position + aim * 20.0, aim, weapon, damage, crit)
	Audio.play(&"arrow")
	var tween := create_tween()
	tween.tween_property(weapon_sprite, "position:x", -6.0, 0.06)
	tween.tween_property(weapon_sprite, "position:x", 0.0, 0.12)


## v0.7 groundwork: a basic gun shot (G1 adds ammo, reloads, mouse aim, recoil,
## muzzle flash...). Pellets spread evenly over spread_deg.
func _fire_gun(weapon: WeaponData, damage: int, crit: bool) -> void:
	var pellets := maxi(1, weapon.pellets)
	for i in pellets:
		var t := 0.0 if pellets == 1 else float(i) / float(pellets - 1) - 0.5
		var dir := aim.rotated(deg_to_rad(weapon.spread_deg) * t)
		Bullet.spawn(get_parent(), self, global_position + aim * 24.0, dir, damage, GameConfig.Team.RED, {
			"speed": weapon.projectile_speed, "range": weapon.reach, "crit": crit,
			"pierce": weapon.pierce, "explosion_radius": weapon.explosion_radius,
			"kind": weapon.bullet_kind, "weapon_id": weapon.id,
		})
	Events.gun_fired.emit(weapon.id, global_position, GameConfig.Team.RED)


## Moves the player to a room (or outdoors when interior is null) and sets the
## camera limits to match. Main calls this halfway through the door fade.
func enter_area(interior: Interior, destination: Vector2) -> void:
	current_interior = interior
	global_position = destination
	velocity = Vector2.ZERO
	var bounds := interior.get_bounds() if interior else GameConfig.WORLD_RECT
	camera.limit_left = int(bounds.position.x)
	camera.limit_top = int(bounds.position.y)
	camera.limit_right = int(bounds.end.x)
	camera.limit_bottom = int(bounds.end.y)
	camera.reset_smoothing()
	$Lantern.visible = interior == null
	Events.area_changed.emit(interior)


func get_walk_rect() -> Rect2:
	return current_interior.get_walk_rect() if current_interior else GameConfig.WALK_AREA


func take_damage(amount: int, attacker: Node = null) -> void:
	if _knocked_out:
		return
	if is_invulnerable():
		Fx.float_text(get_parent(), global_position, "DODGED!", Color(0.6, 0.95, 1.0))
		Events.player_dodged.emit()
		Events.progress_made.emit(&"dodge", 1)
		return
	health.take_damage(amount)
	Fx.hit_flash(sprite)
	Fx.damage_number(get_parent(), global_position, amount, false, Color(1.0, 0.45, 0.4))
	Fx.shake(0.35)
	Events.player_hurt.emit(amount)
	if attacker is Node2D:
		var push := (global_position - (attacker as Node2D).global_position).normalized()
		apply_knockback(push * GameConfig.PLAYER_KNOCKBACK)


## Pushes you away (enemy hits). Fades out by itself.
func apply_knockback(push: Vector2) -> void:
	_knockback += push


func is_knocked_out() -> bool:
	return _knocked_out


# --- Interaction -----------------------------------------------------------------

## Picks the best "interactable" in reach: lowest get_interact_priority()
## first (e.g. a thirsty plant beats a watered one), then the closest.
## Highlights it (if it can be highlighted) and shows its prompt. Prompt text is re-read every frame so
## live values (growth %) stay current; the signal only fires on changes.
func _update_interact_prompt() -> void:
	var best: Node = null
	var best_score := INF
	for area in interact_area.get_overlapping_areas():
		if area.is_in_group("interactable") and area.has_method("interact"):
			var score := global_position.distance_squared_to(area.global_position)
			if area.has_method("get_interact_priority"):
				score += area.get_interact_priority() * 1.0e6
			if score < best_score:
				best = area
				best_score = score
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

## Perks/buffs changed: grow (or shrink) max HP, keeping the HP you've lost.
func _on_stats_changed() -> void:
	var new_max := GameState.get_player_max_hp()
	if new_max == health.max_health:
		return
	var lost := health.max_health - health.current_health
	health.setup(new_max, maxi(1, new_max - lost) if health.current_health > 0 else 0)


## A good night's sleep: back to full health at dawn.
func _on_day_started(_day: int) -> void:
	if TimeManager.resuming or health.current_health <= 0:
		return
	if health.current_health < health.max_health:
		health.heal(health.max_health)
		Fx.burst(get_parent(), global_position + Vector2(0, -30), &"sparkle")


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	Events.player_health_changed.emit(current, maximum)


func _on_died() -> void:
	_knocked_out = true
	if _roll_time > 0.0:
		_end_roll()
	_knockback = Vector2.ZERO
	Fx.burst(get_parent(), global_position + Vector2(0, -24), &"poof")
	Fx.shake(0.6)
	visible = false
	Events.player_knocked_out.emit()
	Events.show_message.emit("You got knocked out! Respawning at home...")
	await Fx.node_timer(self, GameConfig.PLAYER_RESPAWN_SEC)
	enter_area(null, spawn_position)
	health.heal_full()
	visible = true
	_knocked_out = false
	Fx.burst(get_parent(), global_position + Vector2(0, -24), &"sparkle")
	Fx.pop(sprite, 0.25)
	Events.player_respawned.emit()


# --- Farm / chop actions ------------------------------------------------------

## A short action at `at` (water, plant, harvest, chop): face it, show the
## tool and stand still for `seconds`. Called by the thing you interact with.
func play_action(kind: StringName, at: Vector2, seconds: float) -> void:
	_busy = seconds
	var dir := at - global_position
	if absf(dir.x) > 2.0:
		sprite.flip_h = dir.x < 0
	Fx.pop(sprite, 0.1)
	Audio.play(kind)
	var tex: Texture2D = TOOL_TEXTURES.get(kind)
	if tex == null:
		return
	var left := sprite.flip_h
	var side := -1.0 if left else 1.0
	var base := PI if left else 0.0
	weapon_sprite.texture = tex
	weapon_sprite.visible = true
	weapon_sprite.offset = Vector2(-6, -tex.get_size().y / 2.0)
	weapon_pivot.scale.y = -1.0 if left else 1.0
	if _tool_tween:
		_tool_tween.kill()
	_tool_tween = create_tween()
	if kind == &"water":
		# Tip the can over the plant, hold it while it pours, tip it back.
		weapon_pivot.rotation = base
		_tool_tween.tween_property(weapon_pivot, "rotation", base + 0.75 * side, seconds * 0.25)
		_tool_tween.tween_interval(seconds * 0.5)
		_tool_tween.tween_property(weapon_pivot, "rotation", base, seconds * 0.25)
	else:
		weapon_pivot.rotation = base - 1.3 * side
		_tool_tween.tween_property(weapon_pivot, "rotation", base + 0.5 * side, seconds * 0.5)


func is_busy() -> bool:
	return _busy > 0.0


# --- Weapon visuals --------------------------------------------------------------

## Puts the equipped weapon's sprite in your hand (none for fists).
func _show_weapon() -> void:
	if _tool_tween:
		_tool_tween.kill()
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
	if (_swing_tween and _swing_tween.is_running()) or _busy > 0.0:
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
