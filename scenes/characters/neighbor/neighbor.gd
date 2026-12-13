class_name Neighbor
extends CharacterBody2D
## The evil blue mushroom next door. Simple state-machine AI.
##
##  DAY   -> farms his own plot: plants, waters and harvests one spot at a
##           a time (FARM state), otherwise wanders near home.
##  NIGHT -> marches to your house and hits it. Chases you if you come close
##           or if you attack HIS house. Retreats at dawn. If one of your
##           guard helpers hits him he turns on that guard instead.
## Gets stronger every night (see GameState.get_neighbor_*()).
## Buildings are solid: when he bumps into one he detours "behind" it (up).
## v0.5: before hitting a character he winds up for NEIGHBOR_WINDUP_SEC
## (leans back, glows): roll away or land a crit to cancel it. Hits knock him back.
## v0.6 (B3): on blood-moon nights he hulks out into MEGA BLUE: a BossBrain child
## (scenes/mayhem/boss/boss_brain.gd) takes over his body, looks and moves until
## he's beaten or the sun comes up. KOs remember the last hit (ko_direction,
## ko_power) so the Mayhem director can launch his ragdoll that way.

enum State { HOME, MARCH, ATTACK_HOUSE, CHASE_PLAYER, RETREAT, KNOCKED_OUT, FARM }

## Seconds to keep steering upward after getting blocked by a building.
const DETOUR_SEC := 0.6
const BOSS_BRAIN := preload("res://scenes/mayhem/boss/boss_brain.gd")

@onready var sprite: Sprite2D = $Sprite2D
@onready var health: HealthComponent = $HealthComponent
@onready var health_bar: ProgressBar = $HealthBar

var state: State = State.HOME
var home_position: Vector2
var _attack_cooldown: float = 0.0
var _wander_time: float = 0.0
var _detour_time: float = 0.0
var _farm_think: float = 0.0
var _farm_work: float = 0.0
var _farm_target: CropSpot = null
## Who CHASE_PLAYER chases: you, or a guard that hit him.
var _chase_target: Node2D = null
var _knockback: Vector2 = Vector2.ZERO
## Seconds left of an attack wind-up, and who it is aimed at.
var _windup: float = 0.0
var _windup_target: Node2D = null
var _windup_tween: Tween
## MEGA BLUE's brain while he is hulked out (null = plain neighbor).
var boss: Node = null
## Night (day number) MEGA BLUE was beaten: he stays normal for the rest of it.
var _boss_beaten_night: int = -1
## The hit being taken right now (set by Combat via note_hit, else from the attacker).
var _hit_dir: Vector2 = Vector2.ZERO
var _hit_power: float = 0.0
## Direction and push of the hit that knocked him out (the KO launch uses them).
var ko_direction: Vector2 = Vector2.RIGHT
var ko_power: float = 0.0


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
	if GameState.is_game_over or state == State.KNOCKED_OUT:
		return
	if boss != null:
		boss.physics_step(delta)
		return
	if step_knockback(delta) and _windup <= 0.0:
		return
	if _windup > 0.0:
		_windup -= delta
		velocity = Vector2.ZERO
		if _windup <= 0.0:
			_release_attack()
		return
	var player := _get_player()
	var red_house := _get_red_house()

	match state:
		State.HOME:
			_wander_time += delta
			var wander := home_position + Vector2(sin(_wander_time * 0.7) * 40.0, 0)
			_move_toward(wander, GameConfig.NEIGHBOR_SPEED * 0.3)
			if TimeManager.is_day():
				_farm_think -= delta
				if _farm_think <= 0.0:
					_farm_think = GameConfig.NEIGHBOR_FARM_THINK_SEC
					_look_for_farm_job()
		State.FARM:
			if not TimeManager.is_day() or not is_instance_valid(_farm_target) or not _farm_target.needs_work():
				state = State.HOME
			elif _move_toward(_farm_target.global_position, GameConfig.NEIGHBOR_SPEED * 0.6, 6.0):
				_farm_work += delta
				if _farm_work >= GameConfig.NEIGHBOR_FARM_ACTION_SEC:
					_farm_target.do_work()
					Fx.pop(sprite, 0.15)
					state = State.HOME
		State.MARCH:
			if _player_in_aggro(player):
				_start_chase(player)
			elif _move_toward(red_house.get_attack_point(), GameConfig.NEIGHBOR_SPEED):
				state = State.ATTACK_HOUSE
		State.ATTACK_HOUSE:
			if _player_in_aggro(player):
				_start_chase(player)
			elif red_house.is_destroyed():
				state = State.RETREAT
			elif _attack_cooldown <= 0.0:
				_attack_cooldown = GameConfig.NEIGHBOR_ATTACK_COOLDOWN
				Fx.pop(sprite, 0.2)
				red_house.take_damage(GameState.get_neighbor_damage(), self)
		State.CHASE_PLAYER:
			var target = _chase_target if is_instance_valid(_chase_target) else player
			if target == null or target.is_knocked_out() or not target.visible \
					or global_position.distance_to(target.global_position) > GameConfig.NEIGHBOR_AGGRO_RANGE * 1.6:
				_chase_target = null
				state = State.MARCH
			elif _move_toward(target.global_position, GameConfig.NEIGHBOR_SPEED, GameConfig.NEIGHBOR_ATTACK_RANGE):
				if _attack_cooldown <= 0.0:
					_start_windup(target)
		State.RETREAT:
			if _move_toward(home_position, GameConfig.NEIGHBOR_SPEED):
				state = State.HOME
		State.KNOCKED_OUT:
			pass


## Slides him along with the push of a hit. Returns true while he is being pushed.
func step_knockback(delta: float) -> bool:
	if _knockback.length() <= 10.0:
		return false
	velocity = _knockback
	move_and_slide()
	global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	_knockback = _knockback.lerp(Vector2.ZERO, minf(1.0, GameConfig.KNOCKBACK_DECAY * delta))
	return true


## Leans back and glows for NEIGHBOR_WINDUP_SEC, then swings (_release_attack).
func _start_windup(target: Node2D) -> void:
	_windup = GameConfig.NEIGHBOR_WINDUP_SEC
	_windup_target = target
	var facing := -1.0 if sprite.flip_h else 1.0
	if _windup_tween:
		_windup_tween.kill()
	_windup_tween = create_tween().set_parallel(true)
	_windup_tween.tween_property(sprite, "skew", -0.35 * facing, _windup)
	_windup_tween.tween_property(sprite, "modulate", Color(1.6, 0.75, 0.6), _windup)


func _release_attack() -> void:
	_windup = 0.0
	_attack_cooldown = GameConfig.NEIGHBOR_ATTACK_COOLDOWN
	_reset_windup_look(true)
	var target = _windup_target
	_windup_target = null
	if not is_instance_valid(target) or not target.visible:
		return
	if global_position.distance_to(target.global_position) <= GameConfig.NEIGHBOR_ATTACK_RANGE * GameConfig.WINDUP_REACH_MULT:
		target.take_damage(GameState.get_neighbor_damage(), self)
	else:
		Audio.play(&"swing", -4.0, 0.8)


func _cancel_windup() -> void:
	if _windup > 0.0:
		_windup = 0.0
		_windup_target = null
		_attack_cooldown = GameConfig.NEIGHBOR_ATTACK_COOLDOWN * 0.5
		_reset_windup_look(false)
		Fx.float_text(get_parent(), global_position, "INTERRUPTED!", Color(1, 0.85, 0.4))


func _reset_windup_look(swing: bool) -> void:
	if _windup_tween:
		_windup_tween.kill()
	sprite.modulate = Color.WHITE
	var facing := -1.0 if sprite.flip_h else 1.0
	_windup_tween = create_tween()
	if swing:
		sprite.skew = 0.3 * facing
		Fx.pop(sprite, 0.2)
	_windup_tween.tween_property(sprite, "skew", 0.0, 0.12)


## Pushed back by a hit. A crit-sized push also cancels his wind-up.
func apply_knockback(push: Vector2) -> void:
	if state == State.KNOCKED_OUT:
		return
	if boss != null:
		_knockback += push * GameConfig.BOSS_KNOCKBACK_TAKEN
		return
	_knockback += push
	if push.length() >= GameConfig.CRIT_KNOCKBACK * 0.9:
		_cancel_windup()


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
	var dir := to_target.normalized()
	if _detour_time > 0.0:
		_detour_time -= get_physics_process_delta_time()
		dir = (dir + Vector2(0, -1.5)).normalized()
	velocity = dir * speed
	if absf(velocity.x) > 1.0:
		sprite.flip_h = velocity.x < 0
	var before := global_position
	move_and_slide()
	# Stuck on a building? Go around it for a moment.
	if get_slide_collision_count() > 0 \
			and global_position.distance_to(before) < speed * get_physics_process_delta_time() * 0.5:
		_detour_time = DETOUR_SEC
	global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	return false


func _look_for_farm_job() -> void:
	var plot := get_tree().get_first_node_in_group("blue_plot") as FarmPlot
	if plot == null:
		return
	var job := plot.get_next_job()
	if job:
		_farm_target = job
		_farm_work = 0.0
		state = State.FARM


func take_damage(amount: int, attacker: Node = null) -> void:
	if state == State.KNOCKED_OUT:
		return
	if attacker and attacker.is_in_group("red_helper") and state in [State.MARCH, State.ATTACK_HOUSE]:
		_start_chase(attacker as Node2D)
	if _hit_dir == Vector2.ZERO and attacker is Node2D:
		_hit_dir = (global_position - (attacker as Node2D).global_position).normalized()
		_hit_power = GameConfig.KNOCKBACK
	if boss != null:
		boss.on_damaged(amount)
	health.take_damage(amount)
	Fx.hit_flash(sprite)
	_hit_dir = Vector2.ZERO
	_hit_power = 0.0


## Combat calls this just before take_damage(): which way the hit pushes, how hard.
func note_hit(direction: Vector2, power: float) -> void:
	_hit_dir = direction
	_hit_power = power


func is_knocked_out() -> bool:
	return state == State.KNOCKED_OUT


func is_boss() -> bool:
	return boss != null


## How much higher than a normal mushroom his middle is (hit sparks, numbers).
func get_extra_height() -> float:
	return boss.get_extra_height() if boss != null else 0.0


## On a blood-moon night he turns into MEGA BLUE (once per night, unless beaten).
func _maybe_hulk_out() -> void:
	if boss == null and GameState.is_blood_moon() and _boss_beaten_night != GameState.day_number:
		boss = BOSS_BRAIN.new()
		boss.name = "BossBrain"
		add_child(boss)


## Back to the plain neighbor (dawn, or knocked out as the boss).
func _calm_down(animated: bool) -> void:
	if boss == null:
		return
	var brain := boss
	boss = null
	brain.revert(animated)
	brain.queue_free()
	health_bar.visible = true


func _start_chase(target: Node2D) -> void:
	_chase_target = target
	state = State.CHASE_PLAYER


func _player_in_aggro(player: Player) -> bool:
	return player != null and not player.is_knocked_out() \
		and global_position.distance_to(player.global_position) <= GameConfig.NEIGHBOR_AGGRO_RANGE


func _reset_stats() -> void:
	health.setup(boss.get_max_hp() if boss != null else GameState.get_neighbor_max_hp())


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	if boss != null:
		boss.on_health_changed(current, maximum)


func _on_died() -> void:
	state = State.KNOCKED_OUT
	ko_direction = _hit_dir if _hit_dir != Vector2.ZERO else Vector2.RIGHT.rotated(randf_range(-PI, PI))
	ko_power = _hit_power
	_windup = 0.0
	_knockback = Vector2.ZERO
	_reset_windup_look(false)
	var was_boss := boss != null
	if was_boss:
		boss.on_knocked_out()
	var chest := Vector2(0, -26 - get_extra_height())
	Fx.burst(get_parent(), global_position + chest, &"poof", Color.WHITE, 2.0 if was_boss else 1.0)
	Fx.burst(get_parent(), global_position + chest, &"coins", Color.WHITE, 3.0 if was_boss else 1.0)
	Fx.shake(1.0 if was_boss else 0.55)
	visible = false
	var reward: int = boss.get_reward() if was_boss else GameState.get_neighbor_ko_reward()
	GameState.add_coins(reward)
	Events.neighbor_knocked_out.emit()
	Events.enemy_knocked_out.emit(self, global_position, &"boss" if was_boss else &"neighbor")
	if was_boss:
		_boss_beaten_night = GameState.day_number
		Events.boss_defeated.emit()
	Events.coin_burst.emit(global_position + chest, reward)
	Events.progress_made.emit(&"neighbor_ko", 1)
	if was_boss:
		Events.progress_made.emit(&"boss_ko", 1)
		Events.show_message.emit("MEGA BLUE is down! +%d coins" % reward)
		_calm_down(false)
	else:
		Events.show_message.emit("Neighbor knocked out! +%d coins" % reward)
	await get_tree().create_timer(GameConfig.NEIGHBOR_RESPAWN_SEC).timeout
	global_position = home_position
	_maybe_hulk_out()
	_reset_stats()
	visible = true
	Fx.burst(get_parent(), global_position + Vector2(0, -26), &"dust")
	state = State.MARCH if TimeManager.is_night() else State.HOME


func _on_night_started(_day: int) -> void:
	if state != State.KNOCKED_OUT:
		_maybe_hulk_out()
		_reset_stats()
		state = State.MARCH


func _on_day_started(_day: int) -> void:
	var was_boss := boss != null
	_calm_down(not TimeManager.resuming and state != State.KNOCKED_OUT)
	_windup = 0.0
	_reset_windup_look(false)
	if state != State.KNOCKED_OUT:
		if was_boss:
			_reset_stats()
		state = State.RETREAT


func _on_own_house_attacked(_attacker: Node) -> void:
	if state in [State.MARCH, State.ATTACK_HOUSE, State.HOME, State.FARM]:
		_start_chase(_get_player())


func _get_player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


func _get_red_house() -> House:
	return get_tree().get_first_node_in_group("red_house") as House


func _get_blue_house() -> House:
	return get_tree().get_first_node_in_group("blue_house") as House
