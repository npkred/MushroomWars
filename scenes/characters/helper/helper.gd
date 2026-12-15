class_name Helper
extends CharacterBody2D
## A mushroom villager. One class for both teams; what it does is its `job`.
##
## Yours (RED, living in a village hut, see BuildSite):
##   FARMER      day: plants (paying SEED_COST), waters and harvests your fields
##   WOODCUTTER  day: chops the nearest standing tree, wood goes to you
##   GUARD       night: stands by your house and fights anything blue nearby
## FARMER and WOODCUTTER walk home at night and sleep in their hut.
##
## The neighbor's (BLUE, job MINION, spawned by BlueCamp):
##   day: farms his plot like he does; night: raids your house, and hits you
##   or your helpers when you come close. Players and guards can knock them out.
##
## Movement is the same cheap steering as the Neighbor: walk straight, detour
## upward for a moment when a building blocks the way.
## v0.5: minions wind up (MINION_WINDUP_SEC) before hitting you or your helpers;
## hits knock helpers back.
## v0.6 (B3): KOs remember the last hit (ko_direction, ko_power) for the KO launch.
## MEGA BLUE's summoned minions are `summoned`: they don't respawn and vanish at dawn.
## v0.7 (V1): a helper knows its hut (`home_site`, a BuildSite): hut levels make
## workers faster (set_gear) and give guards guns (Lv 2+: they shoot RED bullets
## from a distance instead of poking with the spear). A wrecked hut's workers
## stop working until it is repaired at dawn.

const NAMES: Array[String] = ["Morel", "Button", "Truffle", "Chanterelle", "Puffball",
	"Shiitake", "Enoki", "Porcini", "Oyster", "Inky", "Toadstool", "Russula"]
const TEXTURES := {
	GameConfig.Team.RED: preload("res://assets/sprites/characters/helper_red.png"),
	GameConfig.Team.BLUE: preload("res://assets/sprites/characters/helper_blue.png"),
}
const TOOLS := {
	GameConfig.HelperJob.FARMER: preload("res://assets/sprites/tools/hd/watering_can.png"),
	GameConfig.HelperJob.WOODCUTTER: preload("res://assets/sprites/tools/hd/axe.png"),
	GameConfig.HelperJob.GUARD: preload("res://assets/sprites/tools/hd/spear.png"),
	GameConfig.HelperJob.MINION: preload("res://assets/sprites/tools/hd/club.png"),
}
const JOB_NAMES := {
	GameConfig.HelperJob.FARMER: "farmhand",
	GameConfig.HelperJob.WOODCUTTER: "woodcutter",
	GameConfig.HelperJob.GUARD: "guard",
	GameConfig.HelperJob.MINION: "minion",
}
## Seconds to keep steering upward after getting blocked by a building.
const DETOUR_SEC := 0.6
## How often (s) an idle worker looks for a job.
const THINK_SEC := 0.8

@onready var sprite: Sprite2D = $Sprite2D
@onready var tool_pivot: Node2D = $ToolPivot
@onready var tool_sprite: Sprite2D = $ToolPivot/ToolSprite
@onready var health: HealthComponent = $HealthComponent
@onready var health_bar: ProgressBar = $HealthBar
@onready var feet: CollisionShape2D = $CollisionShape2D

var team: int = GameConfig.Team.RED
var job: int = GameConfig.HelperJob.FARMER
var display_name: String = ""
var home_position: Vector2
## Where a guard stands / a minion hits the house, relative to that house.
var post_offset: Vector2 = Vector2.ZERO

var _target: Node2D = null
var _work: float = 0.0
var _cooldown: float = 0.0
var _detour: float = 0.0
var _think: float = 0.0
var _wander: float = 0.0
var _knocked_out: bool = false
var _asleep: bool = false
var _knockback: Vector2 = Vector2.ZERO
var _windup: float = 0.0
var _windup_target: Node2D = null
## Summoned by the boss for one night: no respawn, gone at dawn.
var summoned: bool = false
## The hit being taken right now (Combat.note_hit, else from the attacker).
var _hit_dir: Vector2 = Vector2.ZERO
var _hit_power: float = 0.0
## Direction and push of the hit that knocked it out (the KO launch uses them).
var ko_direction: Vector2 = Vector2.RIGHT
var ko_power: float = 0.0
## v0.7: the BuildSite this helper lives in (RED only; null for minions).
var home_site: Node = null
## v0.7: work speed from the hut level (1.0 = normal).
var work_speed: float = 1.0
## v0.7: a guard's gun (null / unarmed = spear).
var gun: VillageGun = null
## v0.10 [RAID]: a minion's job for the night (ThiefJob); its tick() runs instead of the raid.
var night_job: RefCounted = null


## Call before add_child().
func setup(p_team: int, p_job: int, home: Vector2, index: int) -> void:
	team = p_team
	job = p_job
	home_position = home
	position = home
	display_name = NAMES[(index * 5 + p_job * 3 + p_team * 7) % NAMES.size()]
	post_offset = Vector2(-70 + 70 * (index % 3), 30 + 12 * (index / 3))


func _ready() -> void:
	_wander = randf() * 10.0
	sprite.texture = TEXTURES[team]
	tool_sprite.texture = TOOLS.get(job)
	if team == GameConfig.Team.RED:
		add_to_group("red_helper")
		collision_layer = 2
	else:
		add_to_group("enemy")
		add_to_group("minion")
		collision_layer = 4
	health.died.connect(_on_died)
	health.health_changed.connect(func(c: int, m: int) -> void:
		health_bar.max_value = m
		health_bar.value = c)
	Events.night_started.connect(_on_night_started)
	if summoned:
		Events.day_started.connect(func(_day: int) -> void: _vanish())
	_reset_hp()


func get_job_name() -> String:
	return JOB_NAMES.get(job, "helper")


## v0.7: hut level gear: work speed (workers) and gun (guards; &"" = spear).
func set_gear(speed: float, gun_id: StringName) -> void:
	work_speed = maxf(0.1, speed)
	if job != GameConfig.HelperJob.GUARD:
		return
	var had := gun.id if gun else &""
	if gun_id == had:
		return
	gun = VillageGun.new(gun_id) if gun_id != &"" else null
	if not is_node_ready():
		await ready
	var tex := VillageGun.texture(gun_id) if gun else null
	if tex:
		tool_sprite.texture = tex
		tool_sprite.scale = Vector2.ONE * 0.24
		tool_sprite.offset = Vector2(-4, -tex.get_height() * 0.5)
	else:
		tool_sprite.texture = TOOLS.get(job)
		tool_sprite.scale = Vector2.ONE * 0.4
		tool_sprite.offset = Vector2(-6, -20)


## v0.7: false while the hut this worker lives in is wrecked.
func _home_ok() -> bool:
	return home_site == null or not is_instance_valid(home_site) \
			or not home_site.has_method(&"is_working") or home_site.call(&"is_working")


func is_knocked_out() -> bool:
	return _knocked_out


func is_asleep() -> bool:
	return _asleep


func _physics_process(delta: float) -> void:
	if _knocked_out or GameState.is_game_over:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	if _knockback.length() > 10.0:
		velocity = _knockback
		move_and_slide()
		global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
		_knockback = _knockback.lerp(Vector2.ZERO, minf(1.0, GameConfig.KNOCKBACK_DECAY * delta))
		return
	if _windup > 0.0:
		_windup -= delta
		velocity = Vector2.ZERO
		if _windup <= 0.0:
			_release_attack()
		return
	match job:
		GameConfig.HelperJob.FARMER:
			if _worker_sleeps_at_night():
				_farm(delta)
		GameConfig.HelperJob.WOODCUTTER:
			if _worker_sleeps_at_night():
				_chop_trees(delta)
		GameConfig.HelperJob.GUARD:
			_guard()
		GameConfig.HelperJob.MINION:
			if TimeManager.is_night():
				_raid()
			else:
				_farm(delta)


# --- Workers ------------------------------------------------------------------

## Returns true when it is work time. At night: walk home, then sleep inside.
func _worker_sleeps_at_night() -> bool:
	if TimeManager.is_day():
		if _asleep:
			_set_asleep(false)
		if not _home_ok():
			_release_target()
			_idle_near_home()
			return false
		return true
	_release_target()
	if not _asleep and _move_to(home_position, GameConfig.HELPER_SPEED):
		_set_asleep(true)
	return false


func _set_asleep(on: bool) -> void:
	_asleep = on
	visible = not on
	feet.set_deferred("disabled", on)


func _farm(delta: float) -> void:
	var spot := _target as CropSpot
	if spot == null or not is_instance_valid(spot) or not _spot_needs_me(spot):
		_release_target()
		_think -= delta
		if _think <= 0.0:
			_think = THINK_SEC
			_claim(_find_spot())
		if _target == null:
			_idle_near_home()
		return
	if _move_to(spot.global_position + Vector2(0, 6), GameConfig.HELPER_SPEED * 0.8, 6.0):
		_work += delta
		_face(spot.global_position)
		if _work >= GameConfig.HELPER_WORK_SEC / work_speed:
			_work = 0.0
			if team == GameConfig.Team.RED:
				spot.work_as_helper()
			else:
				spot.do_work()
			Fx.pop(sprite, 0.15)
			_release_target()


func _spot_needs_me(spot: CropSpot) -> bool:
	if spot.claimed_by != null and spot.claimed_by != self:
		return false
	if team != GameConfig.Team.RED:
		return spot.needs_work()
	if spot.stage == CropSpot.Stage.EMPTY:
		return GameState.coins >= GameConfig.SEED_COST
	return spot.stage == CropSpot.Stage.BLOOMING or spot.can_water()


func _find_spot() -> CropSpot:
	var group := "red_plot" if team == GameConfig.Team.RED else "blue_plot"
	var best: CropSpot = null
	var best_dist := INF
	for plot in get_tree().get_nodes_in_group(group):
		if not plot.is_unlocked():
			continue
		for spot: CropSpot in plot.spots:
			if spot.claimed_by == null and _spot_needs_me(spot):
				var d := global_position.distance_squared_to(spot.global_position)
				if d < best_dist:
					best = spot
					best_dist = d
	return best


func _chop_trees(delta: float) -> void:
	var tree := _target as WoodTree
	if tree == null or not is_instance_valid(tree) or not tree.is_standing():
		_release_target()
		_think -= delta
		if _think <= 0.0:
			_think = THINK_SEC
			_claim(_find_tree())
		if _target == null:
			_idle_near_home()
		return
	if _move_to(tree.get_chop_point(), GameConfig.HELPER_SPEED, 10.0):
		_face(tree.global_position)
		_work += delta
		if _work >= GameConfig.HELPER_CHOP_SEC / work_speed:
			_work = 0.0
			_swing_tool()
			var wood := tree.chop()
			if wood > 0:
				Fx.float_text(get_parent(), global_position, tr("+%d wood") % wood, Color(1.0, 0.85, 0.5))
				_release_target()


func _find_tree() -> WoodTree:
	var best: WoodTree = null
	var best_dist := INF
	for tree: WoodTree in get_tree().get_nodes_in_group("tree"):
		if tree.is_standing() and tree.claimed_by == null:
			var d := global_position.distance_squared_to(tree.global_position)
			if d < best_dist:
				best = tree
				best_dist = d
	return best


func _claim(target: Node2D) -> void:
	_target = target
	_work = 0.0
	if target:
		target.claimed_by = self


func _release_target() -> void:
	if is_instance_valid(_target) and "claimed_by" in _target and _target.claimed_by == self:
		_target.claimed_by = null
	_target = null
	_work = 0.0


func _idle_near_home() -> void:
	_wander += get_physics_process_delta_time()
	_move_to(home_position + Vector2(sin(_wander * 0.6) * 30.0, 18.0), GameConfig.HELPER_SPEED * 0.3)


# --- Fighters -----------------------------------------------------------------

func _guard() -> void:
	if TimeManager.is_day():
		_idle_near_home()
		return
	var house := get_tree().get_first_node_in_group("red_house") as Node2D
	if house == null:
		return
	var post := house.global_position + post_offset
	if gun and gun.is_armed():
		_guard_with_gun(post)
		return
	var enemy := _nearest_in_group("enemy", post, GameConfig.GUARD_AGGRO_RANGE)
	if enemy:
		_fight(enemy, GameConfig.GUARD_DAMAGE, GameConfig.GUARD_ATTACK_COOLDOWN)
	else:
		_move_to(post, GameConfig.HELPER_SPEED)


## v0.7: armed guards keep their distance and shoot (VillageGun, RED bullets).
func _guard_with_gun(post: Vector2) -> void:
	gun.tick(get_physics_process_delta_time())
	var reach := gun.get_range()
	var enemy := _nearest_in_group("enemy", post, maxf(GameConfig.GUARD_AGGRO_RANGE, reach * 0.9))
	if enemy == null:
		_move_to(post, GameConfig.HELPER_SPEED)
		return
	var d := global_position.distance_to(enemy.global_position)
	if d > reach * 0.85:
		_move_to(enemy.global_position, GameConfig.HELPER_SPEED, reach * 0.8)
		return
	if d < GameConfig.VILLAGER_GUN_KEEP_AWAY:
		_move_to(global_position + (global_position - enemy.global_position).normalized() * 40.0, GameConfig.HELPER_SPEED * 0.8, 4.0)
	else:
		velocity = Vector2.ZERO
	_face(enemy.global_position)
	if gun.can_fire():
		gun.fire(self, get_parent(), enemy)
		_cooldown = gun.get_cooldown()
		_kick_gun()


func _kick_gun() -> void:
	var tween := create_tween()
	tween.tween_property(tool_sprite, "position:x", -4.0, 0.04)
	tween.tween_property(tool_sprite, "position:x", 0.0, 0.1)


func _raid() -> void:
	if night_job != null and night_job.tick(get_physics_process_delta_time()):  # v0.10 [RAID]
		return
	var house = get_tree().get_first_node_in_group("red_house")
	if house == null or house.is_destroyed():
		_move_to(home_position, GameConfig.HELPER_SPEED)
		return
	var victim := _pick_raid_victim()
	if victim:
		if _move_to(victim.global_position, GameConfig.HELPER_SPEED, GameConfig.HELPER_ATTACK_RANGE):
			_face(victim.global_position)
			if _cooldown <= 0.0:
				_start_windup(victim)
	elif _move_to(house.get_attack_point() + Vector2(post_offset.x, 0), GameConfig.HELPER_SPEED):
		if _cooldown <= 0.0:
			_cooldown = GameConfig.MINION_ATTACK_COOLDOWN
			_swing_tool()
			house.take_damage(GameState.get_minion_damage(), self)


## The player or one of your helpers, if close enough to bother with.
func _pick_raid_victim() -> Node2D:
	var player = get_tree().get_first_node_in_group("player")
	if player and not player.is_knocked_out() and player.current_interior == null \
			and global_position.distance_to(player.global_position) <= GameConfig.MINION_AGGRO_RANGE:
		return player
	return _nearest_in_group("red_helper", global_position, GameConfig.MINION_AGGRO_RANGE)


## Closest visible, standing member of `group` within `radius` of `center`.
func _nearest_in_group(group: String, center: Vector2, radius: float) -> Node2D:
	var best: Node2D = null
	var best_dist := radius
	for node: Node2D in get_tree().get_nodes_in_group(group):
		if node == self or not node.visible:
			continue
		if node.has_method("is_knocked_out") and node.call("is_knocked_out"):
			continue
		var d := center.distance_to(node.global_position)
		if d <= best_dist:
			best = node
			best_dist = d
	return best


func _fight(enemy: Node2D, damage: int, cooldown: float) -> void:
	if _move_to(enemy.global_position, GameConfig.HELPER_SPEED, GameConfig.HELPER_ATTACK_RANGE):
		_face(enemy.global_position)
		if _cooldown <= 0.0:
			_cooldown = cooldown
			_swing_tool()
			enemy.take_damage(damage, self)


## Minions lean back and glow before they hit a character (dodge it!).
func _start_windup(target: Node2D) -> void:
	_windup = GameConfig.MINION_WINDUP_SEC
	_windup_target = target
	var tween := create_tween().set_parallel(true)
	tween.tween_property(tool_pivot, "rotation", -1.2, _windup)
	tween.tween_property(sprite, "modulate", Color(1.6, 0.75, 0.6), _windup)


func _release_attack() -> void:
	_windup = 0.0
	_cooldown = GameConfig.MINION_ATTACK_COOLDOWN
	sprite.modulate = Color.WHITE
	_swing_tool()
	var target = _windup_target
	_windup_target = null
	if is_instance_valid(target) and target.visible and \
			global_position.distance_to(target.global_position) <= GameConfig.HELPER_ATTACK_RANGE * GameConfig.WINDUP_REACH_MULT:
		target.take_damage(GameState.get_minion_damage(), self)


func apply_knockback(push: Vector2) -> void:
	if _knocked_out or _asleep:
		return
	_knockback += push
	if _windup > 0.0 and push.length() >= GameConfig.CRIT_KNOCKBACK * 0.9:
		_windup = 0.0
		_windup_target = null
		sprite.modulate = Color.WHITE
		tool_pivot.rotation = 0.0


func take_damage(amount: int, attacker: Node = null) -> void:
	if _knocked_out or _asleep:
		return
	if _hit_dir == Vector2.ZERO and attacker is Node2D:
		_hit_dir = (global_position - (attacker as Node2D).global_position).normalized()
		_hit_power = GameConfig.KNOCKBACK
	health.take_damage(amount)
	Fx.hit_flash(sprite)
	_hit_dir = Vector2.ZERO
	_hit_power = 0.0
	# Guards and minions hitting each other also get pushed around.
	if is_instance_valid(attacker) and attacker is Helper:
		apply_knockback((global_position - (attacker as Node2D).global_position).normalized() * GameConfig.KNOCKBACK * 0.6)


## Combat calls this just before take_damage(): which way the hit pushes, how hard.
func note_hit(direction: Vector2, power: float) -> void:
	_hit_dir = direction
	_hit_power = power


## A summoned minion leaves at dawn (poof).
func _vanish() -> void:
	if not _knocked_out:
		Fx.burst(get_parent(), global_position + Vector2(0, -20), &"poof", Color(0.7, 0.8, 1.0), 0.7)
	queue_free()


func _reset_hp() -> void:
	match job:
		GameConfig.HelperJob.GUARD:
			health.setup(GameConfig.GUARD_HP)
		GameConfig.HelperJob.MINION:
			health.setup(GameState.get_minion_max_hp())
		_:
			health.setup(GameConfig.HELPER_WORKER_HP)


func _on_night_started(_day: int) -> void:
	if not _knocked_out:
		_reset_hp()
	_windup = 0.0
	sprite.modulate = Color.WHITE


func _on_died() -> void:
	_knocked_out = true
	ko_direction = _hit_dir if _hit_dir != Vector2.ZERO else Vector2.RIGHT.rotated(randf_range(-PI, PI))
	ko_power = _hit_power
	_windup = 0.0
	_knockback = Vector2.ZERO
	sprite.modulate = Color.WHITE
	_release_target()
	Fx.burst(get_parent(), global_position + Vector2(0, -20), &"poof", Color.WHITE, 0.7)
	visible = false
	feet.set_deferred("disabled", true)
	if team == GameConfig.Team.BLUE:
		var reward := GameState.get_minion_ko_reward()
		GameState.add_coins(reward)
		Events.enemy_knocked_out.emit(self, global_position, &"minion")
		Events.coin_burst.emit(global_position + Vector2(0, -20), reward)
		Fx.burst(get_parent(), global_position + Vector2(0, -20), &"coins", Color.WHITE, 0.6)
		Events.progress_made.emit(&"minion_ko", 1)
		Events.show_message.emit(tr("Knocked out a blue minion! +%d coins") % reward)
	else:
		Events.show_message.emit(tr("%s the %s got knocked out!") % [display_name, tr(get_job_name())])
	if summoned:
		# Boss minions don't come back (the ragdoll already flew off with its looks).
		remove_from_group("enemy")
		remove_from_group("minion")
		await Fx.node_timer(self, 2.0)
		queue_free()
		return
	await Fx.node_timer(self, GameConfig.HELPER_RESPAWN_SEC)
	global_position = home_position
	_reset_hp()
	_knocked_out = false
	visible = true
	Fx.burst(get_parent(), global_position + Vector2(0, -20), &"dust")
	feet.set_deferred("disabled", false)


# --- Movement & looks ---------------------------------------------------------

## Moves toward target. Returns true once within stop_distance.
func _move_to(target: Vector2, speed: float, stop_distance: float = 8.0) -> bool:
	var to_target := target - global_position
	if to_target.length() <= stop_distance:
		velocity = Vector2.ZERO
		return true
	var dir := to_target.normalized()
	if _detour > 0.0:
		_detour -= get_physics_process_delta_time()
		dir = (dir + Vector2(0, -1.5)).normalized()
	velocity = dir * speed
	_face(target)
	var before := global_position
	move_and_slide()
	if get_slide_collision_count() > 0 \
			and global_position.distance_to(before) < speed * get_physics_process_delta_time() * 0.5:
		_detour = DETOUR_SEC
	global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	return false


func _face(point: Vector2) -> void:
	var dx := point.x - global_position.x
	if absf(dx) > 2.0:
		var left := dx < 0
		sprite.flip_h = left
		tool_pivot.scale.x = -1.0 if left else 1.0


func _swing_tool() -> void:
	Fx.pop(sprite, 0.15)
	var tween := create_tween()
	tween.tween_property(tool_pivot, "rotation", -0.9, 0.06)
	tween.tween_property(tool_pivot, "rotation", 0.5, 0.1)
	tween.tween_property(tool_pivot, "rotation", 0.0, 0.1)
