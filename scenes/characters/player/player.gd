class_name Player
extends CharacterBody2D
## The red mushroom (you).
##
## Controls: WASD/arrows move, E interacts (plant, water, harvest, shop),
## Space/J attacks (only does damage at night).
## Has the game Camera2D as a child (zoom from GameConfig.CAMERA_ZOOM).
## Collides with buildings (physics layer 4) but walks over farm plots.
## Stats (speed, damage) come from GameState so upgrades apply instantly.

@onready var sprite: Sprite2D = $Sprite2D
@onready var health: HealthComponent = $HealthComponent
@onready var attack_area: Area2D = $AttackArea
@onready var interact_area: Area2D = $InteractArea
@onready var attack_fx: Polygon2D = $AttackArea/AttackFx
@onready var health_bar: ProgressBar = $HealthBar
@onready var camera: Camera2D = $Camera2D

var spawn_position: Vector2
var facing: float = 1.0 ## 1 = right, -1 = left
var _attack_cooldown: float = 0.0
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
	camera.zoom = Vector2.ONE * GameConfig.CAMERA_ZOOM
	camera.position_smoothing_speed = GameConfig.CAMERA_SMOOTHING_SPEED
	camera.reset_smoothing.call_deferred()
	_on_health_changed(health.current_health, health.max_health)


func _physics_process(delta: float) -> void:
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if _knocked_out or GameState.is_game_over:
		velocity = Vector2.ZERO
		return

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = input * GameState.get_player_speed()
	move_and_slide()
	global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)

	if absf(input.x) > 0.1:
		facing = signf(input.x)
		sprite.flip_h = facing < 0
		attack_area.scale.x = facing

	_update_interact_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if _knocked_out or GameState.is_game_over:
		return
	if event.is_action_pressed("attack"):
		attack()
	elif event.is_action_pressed("interact") and is_instance_valid(_current_interactable):
		_current_interactable.interact(self)
		_update_interact_prompt()


func attack() -> void:
	if _attack_cooldown > 0.0:
		return
	_attack_cooldown = GameConfig.PLAYER_ATTACK_COOLDOWN
	_play_attack_fx()
	for body in attack_area.get_overlapping_bodies():
		if body == self or not body.has_method("take_damage"):
			continue
		if body.is_in_group("enemy") or body.is_in_group("blue_house"):
			if TimeManager.is_night():
				body.take_damage(GameState.get_player_damage(), self)
			else:
				Events.show_message.emit("No fighting in daylight! Wait for the night.")
				return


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
	global_position = spawn_position
	health.heal_full()
	visible = true
	_knocked_out = false
	Events.player_respawned.emit()


func _play_attack_fx() -> void:
	attack_fx.visible = true
	attack_fx.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_property(attack_fx, "modulate:a", 0.0, 0.15)
	tween.tween_callback(func() -> void: attack_fx.visible = false)
	Fx.pop(sprite, 0.12)
