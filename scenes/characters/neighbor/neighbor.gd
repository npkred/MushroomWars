class_name Neighbor
extends CharacterBody2D
## The evil blue mushroom next door. Simple state-machine AI.
##
##  DAY   -> stays home and wanders a little.
##  NIGHT -> marches to your house and hits it. Chases you if you come close
##           or if you attack HIS house. Retreats at dawn.
## Gets stronger every night (see GameState.get_neighbor_*()).

enum State { HOME, MARCH, ATTACK_HOUSE, CHASE_PLAYER, RETREAT, KNOCKED_OUT }

@onready var sprite: Sprite2D = $Sprite2D
@onready var health: HealthComponent = $HealthComponent
@onready var health_bar: ProgressBar = $HealthBar

var state: State = State.HOME
var home_position: Vector2
var _attack_cooldown: float = 0.0
var _wander_time: float = 0.0


func _ready() -> void:
	add_to_group("enemy")
	home_position = global_position
	health.died.connect(_on_died)
	health.health_changed.connect(_on_health_changed)
	Events.night_started.connect(_on_night_started)
	Events.day_started.connect(_on_day_started)
	_reset_stats()
	# Defend his own house when the player raids it. Deferred so the house
	# has finished _ready() (and joined its group) first.
	_connect_to_house.call_deferred()


func _physics_process(delta: float) -> void:
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if GameState.is_game_over:
		return
	var player := _get_player()
	var red_house := _get_red_house()

	match state:
		State.HOME:
			_wander_time += delta
			var wander := home_position + Vector2(sin(_wander_time * 0.7) * 40.0, 0)
			_move_toward(wander, GameConfig.NEIGHBOR_SPEED * 0.3)
		State.MARCH:
			if _player_in_aggro(player):
				state = State.CHASE_PLAYER
			elif _move_toward(red_house.get_attack_point(), GameConfig.NEIGHBOR_SPEED):
				state = State.ATTACK_HOUSE
		State.ATTACK_HOUSE:
			if _player_in_aggro(player):
				state = State.CHASE_PLAYER
			elif red_house.is_destroyed():
				state = State.RETREAT
			elif _attack_cooldown <= 0.0:
				_attack_cooldown = GameConfig.NEIGHBOR_ATTACK_COOLDOWN
				Fx.pop(sprite, 0.2)
				red_house.take_damage(GameState.get_neighbor_damage(), self)
		State.CHASE_PLAYER:
			if player == null or player.is_knocked_out() \
					or global_position.distance_to(player.global_position) > GameConfig.NEIGHBOR_AGGRO_RANGE * 1.6:
				state = State.MARCH
			elif _move_toward(player.global_position, GameConfig.NEIGHBOR_SPEED, GameConfig.NEIGHBOR_ATTACK_RANGE):
				if _attack_cooldown <= 0.0:
					_attack_cooldown = GameConfig.NEIGHBOR_ATTACK_COOLDOWN
					Fx.pop(sprite, 0.2)
					player.take_damage(GameState.get_neighbor_damage(), self)
		State.RETREAT:
			if _move_toward(home_position, GameConfig.NEIGHBOR_SPEED):
				state = State.HOME
		State.KNOCKED_OUT:
			pass


func _connect_to_house() -> void:
	var house := _get_blue_house()
	if house:
		house.damaged_by.connect(_on_own_house_attacked)


## Moves toward target. Returns true once within stop_distance.
func _move_toward(target: Vector2, speed: float, stop_distance: float = 8.0) -> bool:
	var to_target := target - global_position
	if to_target.length() <= stop_distance:
		velocity = Vector2.ZERO
		return true
	velocity = to_target.normalized() * speed
	if absf(velocity.x) > 1.0:
		sprite.flip_h = velocity.x < 0
	move_and_slide()
	global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	return false


func take_damage(amount: int, _attacker: Node = null) -> void:
	if state == State.KNOCKED_OUT:
		return
	health.take_damage(amount)
	Fx.hit_flash(sprite)


func _player_in_aggro(player: Player) -> bool:
	return player != null and not player.is_knocked_out() \
		and global_position.distance_to(player.global_position) <= GameConfig.NEIGHBOR_AGGRO_RANGE


func _reset_stats() -> void:
	health.setup(GameState.get_neighbor_max_hp())


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current


func _on_died() -> void:
	state = State.KNOCKED_OUT
	visible = false
	GameState.add_coins(GameConfig.NEIGHBOR_KO_REWARD_COINS)
	Events.neighbor_knocked_out.emit()
	Events.show_message.emit("Neighbor knocked out! +%d coins" % GameConfig.NEIGHBOR_KO_REWARD_COINS)
	await get_tree().create_timer(GameConfig.NEIGHBOR_RESPAWN_SEC).timeout
	global_position = home_position
	_reset_stats()
	visible = true
	state = State.MARCH if TimeManager.is_night() else State.HOME


func _on_night_started(_day: int) -> void:
	if state != State.KNOCKED_OUT:
		_reset_stats()
		state = State.MARCH


func _on_day_started(_day: int) -> void:
	if state != State.KNOCKED_OUT:
		state = State.RETREAT


func _on_own_house_attacked(_attacker: Node) -> void:
	if state in [State.MARCH, State.ATTACK_HOUSE, State.HOME]:
		state = State.CHASE_PLAYER


func _get_player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


func _get_red_house() -> House:
	return get_tree().get_first_node_in_group("red_house") as House


func _get_blue_house() -> House:
	return get_tree().get_first_node_in_group("blue_house") as House
