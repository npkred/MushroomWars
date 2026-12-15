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
## v0.7 (G2): from night NEIGHBOR_GUN_FROM_NIGHT he carries a blaster. Between
## melee attacks, when you're NEIGHBOR_GUN_MIN_RANGE..NEIGHBOR_GUN_RANGE away
## and outdoors, he stops, aims (laser tell, locks for the last
## GUNNER_AIM_LOCK_SEC) and fires a burst of slow blue bullets
## (Raider.fire_blue_bullet, gun_fired &"neighbor_gun"). A crit push cancels
## the aim. Never as MEGA BLUE. The gun nodes are made in code (_make_gun).
## v0.8 [DUEL]: a smarter, tougher duelist. His tricks (dodge roll with i-frames,
## combos, lunge, strafing, spore bombs, rage) live in the NeighborDuel child
## (neighbor_duel.gd, made in code as "Duel"); this script hooks it in (see the
## "v0.8 duel tactics" section at the end). Wind-up, gun aim time and gun lead
## follow the difficulty (GameState.get_neighbor_*()). None of it as MEGA BLUE.
## v0.10 [RIVAL]: he schemes at night: trample trips to your fields, following you into
## rooms, an ambush in his own house, a Flower Snack. All of it in the NeighborSchemes
## child (neighbor_schemes.gd, made in code as "Schemes"), started by Main/Rival
## (rival_director.gd); this script hooks it in (see "v0.10 rival schemes").
## current_interior = the room he is in (null = outdoors). What he bought with his own
## coins enters through GameState (get_neighbor_max_hp / _damage / _speed).

enum State { HOME, MARCH, ATTACK_HOUSE, CHASE_PLAYER, RETREAT, KNOCKED_OUT, FARM }

## Seconds to keep steering upward after getting blocked by a building.
const DETOUR_SEC := 0.6
const BOSS_BRAIN := preload("res://scenes/mayhem/boss/boss_brain.gd")
const AIM_LASER := preload("res://scenes/characters/raider/fx/aim_laser.gd")
const GUN_TEXTURE := preload("res://assets/sprites/characters/hd/raider_blaster.png")
## Gun art: grip (held in the fist) and muzzle, in texture pixels (2x art).
const GUN_GRIP := Vector2(22, 30)
const GUN_MUZZLE := Vector2(66, 23)
const GUN_SCALE := 0.36
## His fist in the STRIKE frame of his sheet (2x art, frame-local).
const GUN_HAND_PX := Vector2(132, 105)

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
## v0.7 (G2) gun: cooldown, aim time left, who/where he aims, burst state.
var _gun_cooldown: float = 0.0
var _gun_aim: float = 0.0
var _gun_target: Node2D = null
var _gun_dir: Vector2 = Vector2.LEFT
## v0.8: the spot the laser tracks (the target + his lead).
var _gun_aim_point: Vector2 = Vector2.ZERO
var _gun_burst_left: int = 0
var _gun_burst_index: int = 0
var _gun_burst_t: float = 0.0
## Seconds the gun stays out after a burst.
var _gun_shown: float = 0.0
var _gun: Sprite2D = null
var _gun_laser: AIM_LASER = null
var _look: CharacterLook = null
## v0.8 [DUEL]: total aim time of the current aim (per difficulty).
var _gun_aim_total: float = GameConfig.NEIGHBOR_GUN_AIM_SEC
## v0.8 [DUEL]: his tricks (neighbor_duel.gd).
var duel: NeighborDuel = null
## v0.10 [RIVAL]: his night schemes (neighbor_schemes.gd) and the room he is in.
var schemes: NeighborSchemes = null
var current_interior: Interior = null


func _ready() -> void:
	add_to_group("enemy")
	home_position = global_position
	health.died.connect(_on_died)
	health.health_changed.connect(_on_health_changed)
	Events.night_started.connect(_on_night_started)
	Events.day_started.connect(_on_day_started)
	_make_duel()
	_make_schemes()
	_reset_stats()
	_make_gun()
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
	if pilot != null and pilot.drive(delta):  # v0.9 [VS]: player 2 drives him (versus)
		return
	if duel.physics_step(delta):  # v0.8: a roll / lunge / throw owns his body
		return
	if step_knockback(delta) and _windup <= 0.0:
		return
	if _gun_step(delta):
		return
	if _windup > 0.0:
		_windup -= delta
		velocity = Vector2.ZERO
		if _windup <= 0.0:
			_release_attack()
		return
	if schemes.physics_step(delta):  # v0.10: a trample trip, a door, a room, an ambush
		return
	var player := _get_player()
	var red_house := _get_red_house()
	if duel.try_start_move():  # v0.8: lunge or spore bomb
		return

	match state:
		State.HOME:
			_wander_time += delta
			var wander := home_position + Vector2(sin(_wander_time * 0.7) * 40.0, 0)
			_move_toward(wander, _speed() * 0.3)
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
					var bloom := _farm_target.stage == CropSpot.Stage.BLOOMING
					_farm_target.do_work()
					if bloom:  # v0.10 [RIVAL]: his own harvest pays into his purse
						schemes.on_farm_harvest(_farm_target)
					Fx.pop(sprite, 0.15)
					state = State.HOME
		State.MARCH:
			if _player_in_aggro(player):
				_start_chase(player)
			elif _move_toward(red_house.get_attack_point(), _speed()):
				state = State.ATTACK_HOUSE
		State.ATTACK_HOUSE:
			if _player_in_aggro(player):
				_start_chase(player)
			elif red_house.is_destroyed():
				state = State.RETREAT
			elif _attack_cooldown <= 0.0:
				_attack_cooldown = GameConfig.NEIGHBOR_ATTACK_COOLDOWN * duel.cooldown_mult()
				Fx.pop(sprite, 0.2)
				red_house.take_damage(GameState.get_neighbor_damage(), self)
		State.CHASE_PLAYER:
			var target = _chase_target if is_instance_valid(_chase_target) else player
			if target == null or target.is_knocked_out() or not target.visible \
					or global_position.distance_to(target.global_position) > GameConfig.NEIGHBOR_AGGRO_RANGE * 1.6:
				_chase_target = null
				state = State.MARCH
			elif _move_toward(target.global_position, _speed(), GameConfig.NEIGHBOR_ATTACK_RANGE, duel.strafe_side(target)):
				if _attack_cooldown <= 0.0:
					_start_windup(target)
		State.RETREAT:
			if _move_toward(home_position, _speed()):
				state = State.HOME
		State.KNOCKED_OUT:
			pass


## Slides him along with the push of a hit. Returns true while he is being pushed.
func step_knockback(delta: float) -> bool:
	if _knockback.length() <= 10.0:
		return false
	velocity = _knockback
	move_and_slide()
	var area := get_walk_rect()  # v0.10: the room he is in, else the walk area
	global_position = global_position.clamp(area.position, area.end)
	_knockback = _knockback.lerp(Vector2.ZERO, minf(1.0, GameConfig.KNOCKBACK_DECAY * delta))
	return true


## Leans back and glows for NEIGHBOR_WINDUP_SEC (x the difficulty's DUEL_WINDUP_MULT;
## `seconds` > 0 = a combo follow-up's short tell), then swings (_release_attack).
func _start_windup(target: Node2D, seconds: float = -1.0) -> void:
	_windup = seconds if seconds > 0.0 else GameState.get_neighbor_windup_sec()
	_windup_target = target
	var facing := -1.0 if sprite.flip_h else 1.0
	if _windup_tween:
		_windup_tween.kill()
	_windup_tween = create_tween().set_parallel(true)
	_windup_tween.tween_property(sprite, "skew", -0.35 * facing, _windup)
	_windup_tween.tween_property(sprite, "modulate", Color(1.6, 0.75, 0.6), _windup)


func _release_attack() -> void:
	_windup = 0.0
	_reset_windup_look(true)
	var target = _windup_target
	_windup_target = null
	if is_instance_valid(target) and target.visible \
			and global_position.distance_to(target.global_position) <= GameConfig.NEIGHBOR_ATTACK_RANGE * GameConfig.WINDUP_REACH_MULT:
		target.take_damage(GameState.get_neighbor_damage(), self)
		# v0.8: a combo goes on with a quick follow-up swing (no cooldown in between).
		if duel.next_combo_swing(target):
			return
	elif is_instance_valid(target) and target.visible:
		Audio.play(&"swing", -4.0, 0.8)
	duel.end_combo()
	_attack_cooldown = GameConfig.NEIGHBOR_ATTACK_COOLDOWN * duel.cooldown_mult()


func _cancel_windup() -> void:
	if _windup > 0.0:
		_windup = 0.0
		_windup_target = null
		_attack_cooldown = GameConfig.NEIGHBOR_ATTACK_COOLDOWN * 0.5
		duel.end_combo()
		_reset_windup_look(false)
		Fx.float_text(get_parent(), global_position, "INTERRUPTED!", Color(1, 0.85, 0.4))


func _reset_windup_look(swing: bool) -> void:
	if _windup_tween:
		_windup_tween.kill()
	sprite.modulate = base_tint()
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
	if is_evading():
		return
	_knockback += push
	if push.length() >= GameConfig.CRIT_KNOCKBACK * 0.9:
		_cancel_windup()
		_cancel_gun(true)
		duel.interrupt()


func _connect_to_house() -> void:
	var house := _get_blue_house()
	if house:
		house.damaged_by.connect(_on_own_house_attacked)


## Moves toward target. Returns true once within stop_distance.
## v0.8: `side` is added to the heading (his zig-zag while strafing).
func _move_toward(target: Vector2, speed: float, stop_distance: float = 8.0, side: Vector2 = Vector2.ZERO) -> bool:
	var to_target := target - global_position
	if to_target.length() <= stop_distance:
		velocity = Vector2.ZERO
		return true
	# v0.10: the way comes from Nav (a path around buildings; `target` itself when the
	# way is clear), which also gets him unstuck. The old upward detour is gone.
	var dir := (global_position.direction_to(Nav.next_point_for(self, target)) + side).normalized()
	if dir == Vector2.ZERO:
		dir = to_target.normalized()
	velocity = dir * speed
	if absf(velocity.x) > 1.0:
		sprite.flip_h = velocity.x < 0
	move_and_slide()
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
	if state == State.KNOCKED_OUT or schemes.is_hidden():  # v0.10: hiding = nothing to hit
		return
	if is_evading():  # v0.8: rolling with i-frames (guards, thorns... miss too)
		on_hit_evaded()
		return
	schemes.on_damaged(attacker)  # v0.10 [RIVAL]: a hit calls off a trample trip / a snack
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
	if is_piloted():  # v0.9 [VS]: no MEGA BLUE while player 2 drives him
		return
	if boss == null and GameState.is_blood_moon() and _boss_beaten_night != GameState.day_number:
		_cancel_gun(false)
		duel.reset()  # v0.8: no tricks (or rage) as MEGA BLUE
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
	duel.calm()  # v0.8: rage lasts one life
	health.setup(boss.get_max_hp() if boss != null else GameState.get_neighbor_max_hp())


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	if boss != null:
		boss.on_health_changed(current, maximum)
	else:
		duel.on_health_changed(current, maximum)  # v0.8: rage below DUEL_RAGE_AT


func _on_died() -> void:
	state = State.KNOCKED_OUT
	ko_direction = _hit_dir if _hit_dir != Vector2.ZERO else Vector2.RIGHT.rotated(randf_range(-PI, PI))
	ko_power = _hit_power
	_windup = 0.0
	_knockback = Vector2.ZERO
	duel.stop_moves()
	duel.end_combo()
	_reset_windup_look(false)
	_cancel_gun(false)
	var ambush_won := schemes.on_knocked_out()  # v0.10 [RIVAL] (before he is hidden)
	var was_boss := boss != null
	var boss_name := GameState.get_boss_name(boss.boss_kind) if was_boss else ""
	var new_boss: bool = was_boss and boss.is_new_boss()
	if was_boss:
		boss.on_knocked_out()
	var chest := Vector2(0, -26 - get_extra_height())
	Fx.burst(get_parent(), global_position + chest, &"poof", Color.WHITE, 2.0 if was_boss else 1.0)
	Fx.burst(get_parent(), global_position + chest, &"coins", Color.WHITE, 3.0 if was_boss else 1.0)
	Fx.shake(1.0 if was_boss else 0.55)
	visible = false
	var reward: int = boss.get_reward() if was_boss else GameState.get_neighbor_ko_reward()
	if ambush_won:
		reward += GameState.get_ambush_win_coins()
	GameState.add_coins(reward)
	Events.neighbor_knocked_out.emit()
	Events.enemy_knocked_out.emit(self, global_position, &"boss" if was_boss else &"neighbor")
	if was_boss:
		_boss_beaten_night = GameState.day_number
		Events.boss_defeated.emit()
		boss.sync_bar_name()  # v0.10 [RIVAL]: the "DEFEATED!" bar names a variant too
	Events.coin_burst.emit(global_position + chest, reward)
	Events.progress_made.emit(&"neighbor_ko", 1)
	if was_boss:
		Events.progress_made.emit(&"boss_ko", 1)
		if new_boss:  # v0.10 [RIVAL]: a variant, or MEGA BLUE with a learned move
			Medals.bump("new_bosses_beaten")
		if boss_name == "MEGA BLUE":
			Events.show_message.emit(tr("MEGA BLUE is down! +%d coins") % reward)
		else:
			Events.show_message.emit(tr("%s is down! +%d coins") % [tr(boss_name), reward])
		_calm_down(false)
	elif ambush_won:
		Medals.bump("ambushes_won")
		Events.rival_scheme.emit(&"ambush_won", global_position)
		Events.sfx_cue.emit(&"rival_ambush_won", global_position)
		Events.show_message.emit(tr("Ambush beaten! Neighbor knocked out! +%d coins") % reward)
	else:
		Events.show_message.emit(tr("Neighbor knocked out! +%d coins") % reward)
	schemes.after_knocked_out()
	await Fx.node_timer(self, GameConfig.NEIGHBOR_RESPAWN_SEC)
	global_position = home_position
	_maybe_hulk_out()
	_reset_stats()
	duel.on_night_started()
	schemes.on_respawned()
	visible = true
	Fx.burst(get_parent(), global_position + Vector2(0, -26), &"dust")
	state = State.MARCH if TimeManager.is_night() else State.HOME


func _on_night_started(_day: int) -> void:
	schemes.on_night_started()
	if state != State.KNOCKED_OUT:
		_maybe_hulk_out()
		_reset_stats()
		duel.on_night_started()
		state = State.MARCH


func _on_day_started(_day: int) -> void:
	var was_boss := boss != null
	_calm_down(not TimeManager.resuming and state != State.KNOCKED_OUT)
	_windup = 0.0
	duel.reset()
	_reset_windup_look(false)
	_cancel_gun(false)
	schemes.on_day_started(TimeManager.resuming)  # v0.10: out of any room first
	if state != State.KNOCKED_OUT:
		if was_boss:
			_reset_stats()
		state = State.RETREAT


# --- v0.10 rival schemes (RIVAL stream; the schemes themselves: neighbor_schemes.gd) -----

func _make_schemes() -> void:
	schemes = NeighborSchemes.new()
	schemes.name = "Schemes"
	add_child(schemes)


## Where he may walk: the room he is in, else the outdoor walk area.
func get_walk_rect() -> Rect2:
	return current_interior.get_walk_rect() if is_instance_valid(current_interior) else GameConfig.WALK_AREA


## True while he lies in wait in his house (unseen, can't be hit).
func is_hiding() -> bool:
	return schemes != null and schemes.is_hidden()


# --- v0.7 (G2): his gun -----------------------------------------------------------

func _make_gun() -> void:
	_look = get_node_or_null(^"CharacterLook") as CharacterLook
	# Siblings of the Sprite2D (not children): the KO ragdoll copies the sprite only.
	_gun = Sprite2D.new()
	_gun.name = "Gun"
	_gun.texture = GUN_TEXTURE
	_gun.centered = false
	_gun.offset = -GUN_GRIP
	_gun.scale = Vector2.ONE * GUN_SCALE
	_gun.visible = false
	add_child(_gun)
	_gun_laser = AIM_LASER.new()
	_gun_laser.name = "GunLaser"
	add_child(_gun_laser)
	_gun_cooldown = GameConfig.NEIGHBOR_GUN_COOLDOWN * 0.5


func has_gun() -> bool:
	return boss == null and TimeManager.is_night() and GameState.neighbor_has_gun()


## True while he aims or fires (the laser tell is up / a burst is going).
func is_aiming_gun() -> bool:
	return _gun_aim > 0.0 or _gun_burst_left > 0


## Runs the gun. Returns true while it takes over his body (aiming, firing).
## v0.9 [VS]: auto = false never starts an aim (player 2 starts his own).
func _gun_step(delta: float, auto: bool = true) -> bool:
	_gun_cooldown = maxf(0.0, _gun_cooldown - delta)
	if _gun_shown > 0.0:
		_gun_shown -= delta
		if _gun_shown <= 0.0 and not is_aiming_gun():
			_gun.visible = false
	if _gun_burst_left > 0:
		velocity = Vector2.ZERO
		_pose_gun()
		_gun_burst_t -= delta
		if _gun_burst_t <= 0.0:
			_fire_gun()
		return true
	if _gun_aim > 0.0:
		velocity = Vector2.ZERO
		_gun_aim -= delta
		var locked := _gun_aim <= GameConfig.GUNNER_AIM_LOCK_SEC
		if not locked and is_instance_valid(_gun_target) and _gun_target.visible:
			# v0.8: he aims where you're going (the laser shows it).
			_gun_aim_point = _gun_target.global_position + duel.gun_lead(_gun_target)
			_gun_dir = (_gun_aim_point - global_position).normalized()
		_pose_gun()
		var length := GameConfig.RAIDER_BULLET_RANGE
		if is_instance_valid(_gun_target):
			length = clampf(global_position.distance_to(_gun_aim_point), 40.0, length)
		var progress := 1.0 - _gun_aim / _gun_aim_total
		_gun_laser.aim(_gun_muzzle(), global_position, _gun_dir, length, progress, locked)
		if _gun_aim <= 0.0:
			_gun_laser.clear()
			_gun_burst_left = GameConfig.NEIGHBOR_GUN_BURST
			_gun_burst_index = 0
			_fire_gun()
		return true
	if not auto:
		return false
	if _windup > 0.0 or _gun_cooldown > 0.0 or not has_gun() or duel.is_busy() \
			or schemes.is_busy() or current_interior != null:  # v0.10: no gun on a scheme / in a room
		return false
	if state not in [State.MARCH, State.ATTACK_HOUSE, State.CHASE_PLAYER]:
		return false
	var player := _get_player()
	if player == null or player.is_knocked_out() or player.current_interior != null:
		return false
	var d := global_position.distance_to(player.global_position)
	if d < GameConfig.NEIGHBOR_GUN_MIN_RANGE or d > GameConfig.NEIGHBOR_GUN_RANGE:
		return false
	_gun_target = player
	_gun_aim_total = GameState.get_neighbor_gun_aim_sec()
	_gun_aim = _gun_aim_total
	_gun_aim_point = player.global_position
	_gun_dir = (player.global_position - global_position).normalized()
	_gun.visible = true
	Fx.pop(_gun, 0.3)
	velocity = Vector2.ZERO
	_pose_gun()
	return true


func _fire_gun() -> void:
	_gun_burst_left -= 1
	var dir := _gun_dir
	if _gun_burst_index > 0:
		dir = dir.rotated(deg_to_rad(randf_range(-GameConfig.NEIGHBOR_GUN_SPREAD_DEG, GameConfig.NEIGHBOR_GUN_SPREAD_DEG)))
	_gun_burst_index += 1
	_gun_burst_t = GameConfig.NEIGHBOR_GUN_BURST_GAP_SEC
	Raider.fire_blue_bullet(self, dir, GameState.get_neighbor_gun_damage(), &"neighbor_gun",
		GameConfig.NEIGHBOR_BULLET_SPEED, _gun_muzzle())
	# Recoil kick on the gun.
	_gun.rotation += -0.35 * (-1.0 if _gun_dir.x < 0.0 else 1.0)
	if _gun_burst_left <= 0:
		_gun_cooldown = GameConfig.NEIGHBOR_GUN_COOLDOWN * randf_range(0.9, 1.2) * duel.cooldown_mult()
		_gun_shown = 0.6
		_attack_cooldown = maxf(_attack_cooldown, 0.4)


## Stops aiming/firing. interrupted = a crit knocked the aim off (says so).
func _cancel_gun(interrupted: bool) -> void:
	var was_aiming := _gun_aim > 0.0
	_gun_aim = 0.0
	_gun_burst_left = 0
	_gun_target = null
	if _gun_laser:
		_gun_laser.clear()
	if _gun:
		_gun.visible = false
	if interrupted and was_aiming:
		_gun_cooldown = maxf(_gun_cooldown, GameConfig.NEIGHBOR_GUN_COOLDOWN * 0.5)
		Fx.float_text(get_parent(), global_position, "INTERRUPTED!", Color(1, 0.85, 0.4))


## Holds the gun out in his fist (STRIKE pose), pointing along _gun_dir.
func _pose_gun() -> void:
	var left := _gun_dir.x < 0.0
	sprite.flip_h = left
	if _look:
		_look.force_pose(CharacterLook.Pose.STRIKE, 0.12)
	var hand := GUN_HAND_PX - CharacterLook.ANCHOR
	if left:
		hand.x = -hand.x
	_gun.position = sprite.position + hand * sprite.scale
	_gun.flip_v = left
	var want := _gun_dir.angle()
	_gun.rotation = lerp_angle(_gun.rotation, want, 0.35) if _gun.visible else want


## The gun's muzzle in world space.
func _gun_muzzle() -> Vector2:
	var px := GUN_MUZZLE
	if _gun.flip_v:
		px.y = GUN_TEXTURE.get_height() - px.y
	return _gun.to_global(_gun.offset + px)


func _on_own_house_attacked(_attacker: Node) -> void:
	schemes.on_house_attacked()  # v0.10 [RIVAL]: no more hiding in there
	if state in [State.MARCH, State.ATTACK_HOUSE, State.HOME, State.FARM]:
		_start_chase(_get_player())


func _get_player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


func _get_red_house() -> House:
	return get_tree().get_first_node_in_group("red_house") as House


func _get_blue_house() -> House:
	return get_tree().get_first_node_in_group("blue_house") as House


# --- v0.8 duel tactics (DUEL stream; the tricks themselves: neighbor_duel.gd) -------

func _make_duel() -> void:
	duel = NeighborDuel.new()
	duel.name = "Duel"
	add_child(duel)


## Walk speed (v0.8: x1.2 while enraged; v0.10: + the Quick Feet he bought).
func _speed() -> float:
	return GameState.get_neighbor_speed() * duel.speed_mult()


## True while he dodge-rolls (CharacterLook shows the roll frame).
func is_rolling() -> bool:
	return duel != null and duel.is_rolling()


## True during his roll's i-frames: Combat lets your hits whiff (Combat.is_evading).
func is_evading() -> bool:
	return duel != null and boss == null and duel.is_evading()


## Combat.whiff(): a hit passed through him while he rolled.
func on_hit_evaded() -> void:
	duel.on_hit_evaded()


## True while enraged (below DUEL_RAGE_AT HP, once per life).
func is_enraged() -> bool:
	return duel != null and duel.enraged


## His resting colour: red while enraged.
func base_tint() -> Color:
	return duel.base_tint() if duel != null and boss == null else Color.WHITE


# --- v0.9 [VS] player 2 control (versus; scenes/coop/versus/neighbor_pilot.gd) -------

## Player 2's controls (a NeighborPilot child, added by Main/Players in versus; null =
## his AI alone). Typed Node: neighbor_pilot.gd refers back to this class.
var pilot: Node = null


## True while player 2 drives him (versus with a player 2): his AI's own tricks
## (auto-dodge, lunge, bombs) and MEGA BLUE stay off then.
func is_piloted() -> bool:
	return pilot != null and pilot.is_enabled()


# --- v0.10 [SAVE] mid-game saves (docs/SAVE_SYSTEM.md). Appended block: keep it last. ---

var save_id := "neighbor"
## The boss kind of the save being loaded (&"" = none), known before the resumed night
## hulks him out: a boss picker can read it to bring the same boss back.
var saved_boss_kind: StringName = &""


func _enter_tree() -> void:
	add_to_group("saveable")


## His place and HP, and MEGA BLUE's state while he is hulked out. Knocked out = he
## starts from home again.
func save_data() -> Dictionary:
	var data := {
		"pos": [global_position.x, global_position.y],
		"hp": health.current_health,
		"max_hp": health.max_health,
		"ko": state == State.KNOCKED_OUT,
		"boss_beaten_night": _boss_beaten_night,
	}
	if boss != null and boss.has_method("save_data"):
		data["boss"] = boss.save_data()
	return data


## Early pass (before the saved phase is announced): what the night start must know.
func load_data(data: Dictionary) -> void:
	_boss_beaten_night = int(data.get("boss_beaten_night", -1))
	saved_boss_kind = StringName(String((data.get("boss", {}) as Dictionary).get("kind", "")))


## Late pass (after the resumed night_started hulked him out and reset his stats).
func load_data_late(data: Dictionary) -> void:
	saved_boss_kind = &""
	var pos: Array = data.get("pos", [])
	if bool(data.get("ko", false)) or int(data.get("hp", 1)) <= 0 or pos.size() < 2:
		return
	# Boss HP only goes back onto a boss, plain HP only onto the plain neighbor.
	if data.has("boss") != (boss != null):
		return
	if boss != null and boss.has_method("load_data"):
		boss.load_data(data["boss"])
	health.setup(health.max_health, SaveManager.hp_from_save(data, health.max_health))
	var at := Vector2(float(pos[0]), float(pos[1]))
	if GameConfig.WALK_AREA.grow(GameConfig.SAVE_POSITION_MARGIN).has_point(at):
		global_position = at
