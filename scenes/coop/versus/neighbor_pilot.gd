class_name NeighborPilot
extends Node
## v0.9 [VS]: player 2 drives the blue neighbor in versus. A child of the Neighbor
## ("Pilot", added by Main/Players), hooked in by Neighbor._physics_process right after
## the MEGA BLUE check: drive() returns true while it owns his body this frame.
##
##   NIGHT  always player 2's. Left stick walks, the right stick aims (no stick: he aims
##          where he walks / faces).
##          attack (X / RT)     melee: his glow tell (get_vs_windup_sec), then a hit in
##                              front; pressing again within VS_COMBO_WINDOW_SEC after a
##                              hit swings a quick follow-up (combo, up to VS_COMBO_HITS).
##                              In blaster mode: the laser tell, then a burst.
##          dodge (B / LT)      his dodge roll (i-frames, "DODGE!"), also out of a tell.
##          special (LB)        a spore bomb VS_BOMB_THROW_RANGE ahead (snaps to someone in
##                              the VS_BOMB_ASSIST_DEG cone).
##          switch_weapon (RB)  fists <-> blaster, once he has one (NEIGHBOR_GUN_FROM_NIGHT).
##   DAY    no fighting. Player 2 may walk him around (and roll); his AI farms again
##          VS_DAY_HANDBACK_SEC after the last input.
## Presses that come too early (tell, roll, cooldown) wait VS_INPUT_BUFFER_SEC.
## His AI's own tricks stay off meanwhile (NeighborDuel._can_act checks is_piloted()).
## Hit rules: Combat.try_hit_red (the blue side's), like his AI and the raiders.

const ACTIONS: Array[StringName] = [&"attack", &"dodge", &"special", &"switch_weapon", &"reload", &"interact"]
const TAG_HEIGHT := 104.0

var body: Neighbor
## Where he aims (unit vector).
var aim: Vector2 = Vector2.LEFT
## Blaster out (attack aims the gun) instead of fists.
var gun_mode: bool = false
## Tests: a fixed aim instead of the right stick / walk direction.
var aim_override: Vector2 = Vector2.ZERO

var _held: Dictionary = {}
var _buffer: Dictionary = {}
var _day_drive: float = 0.0
var _bomb_cooldown: float = 0.0
var _combo_hits: int = 0
var _combo_window: float = 0.0
var _was_firing: bool = false
var _tag: NameTag = null


func _ready() -> void:
	name = "Pilot"
	body = get_parent() as Neighbor
	for a in ACTIONS:
		_held[a] = false
		_buffer[a] = 0.0
	_tag = NameTag.make("P2", GameConfig.P2_BLUE_TAG_COLOR, TAG_HEIGHT)
	_tag.name = "P2Tag"
	body.add_child.call_deferred(_tag)
	if is_instance_valid(body.health_bar):
		body.health_bar.visible = true


func _exit_tree() -> void:
	if is_instance_valid(_tag):
		_tag.queue_free()
	if body != null and is_instance_valid(body) and body.pilot == self:
		body.pilot = null
	# Leave his body as his AI expects it.
	if body != null and is_instance_valid(body) and body.is_inside_tree() and not body.is_queued_for_deletion():
		if body._windup > 0.0 and body._windup_target == null:
			body._windup = 0.0
			body._reset_windup_look(false)
		if body.is_aiming_gun() and body._gun_target == null:
			body._cancel_gun(false)


## Versus with a player 2: player 2's (drive() may still hand the day back to his AI).
func is_enabled() -> bool:
	return GameState.session_mode == &"versus" and Controls.has_player2()


## Called by Neighbor._physics_process every frame. True = player 2 moved him this
## frame (his AI skips its turn); false = his AI's turn (day without input, MEGA BLUE).
func drive(delta: float) -> bool:
	_read_buttons(delta)
	if not is_enabled() or body.boss != null:
		return false
	var night := TimeManager.is_night()
	if night or _touched():
		_day_drive = GameConfig.VS_DAY_HANDBACK_SEC
	else:
		_day_drive = maxf(0.0, _day_drive - delta)
		if _day_drive <= 0.0 and body._windup <= 0.0 and not body.duel.is_busy():
			return false
	_step(delta, night)
	return true


## True while player 2 has him right now (tests, HUD).
func is_driving() -> bool:
	return is_enabled() and body.boss == null and (TimeManager.is_night() or _day_drive > 0.0)


## One line for the P2 HUD ("FISTS | BOMB READY").
func get_status() -> String:
	if not TimeManager.is_night():
		return "DAY - no fighting, walk around"
	var parts := PackedStringArray()
	parts.append("BLASTER" if is_gun_out() else "FISTS")
	if body.has_gun() and not gun_mode:
		parts.append(tr("%s: blaster") % Controls.p2_prompt(&"switch_weapon"))
	parts.append("BOMB READY" if _bomb_cooldown <= 0.0 else tr("BOMB %ds") % ceili(_bomb_cooldown))
	if body.is_enraged():
		parts.append("ENRAGED")
	return " | ".join(parts)


func is_gun_out() -> bool:
	return gun_mode and body.has_gun()


func get_bomb_cooldown() -> float:
	return _bomb_cooldown


func get_combo_hits() -> int:
	return _combo_hits


# --- Input -----------------------------------------------------------------------------

## Edge detection by polling (presses also work when they happen between physics
## frames or come from Input.action_press in tests); a press is kept for
## VS_INPUT_BUFFER_SEC until it can be used.
func _read_buttons(delta: float) -> void:
	for a: StringName in ACTIONS:
		var down := Controls.is_pressed(2, a)
		_buffer[a] = maxf(0.0, float(_buffer[a]) - delta)
		if down and not _held[a]:
			_buffer[a] = GameConfig.VS_INPUT_BUFFER_SEC
		_held[a] = down


func _wants(action: StringName) -> bool:
	return float(_buffer[action]) > 0.0


func _use(action: StringName) -> void:
	_buffer[action] = 0.0


func _touched() -> bool:
	if Controls.get_move(2) != Vector2.ZERO:
		return true
	for a: StringName in ACTIONS:
		if _held[a]:
			return true
	return false


func _update_aim() -> void:
	if aim_override != Vector2.ZERO:
		aim = aim_override.normalized()
		return
	var stick := Controls.get_aim(2)
	if stick != Vector2.ZERO:
		aim = stick.normalized()
		return
	var move := Controls.get_move(2)
	if move.length() > 0.2:
		aim = move.normalized()
	elif absf(aim.x) < 0.01 or (aim.x < 0.0) != body.sprite.flip_h:
		aim = Vector2.LEFT if body.sprite.flip_h else Vector2.RIGHT


# --- His turn ----------------------------------------------------------------------------

func _step(delta: float, night: bool) -> void:
	var n := body
	_bomb_cooldown = maxf(0.0, _bomb_cooldown - delta)
	_combo_window = maxf(0.0, _combo_window - delta)
	if _combo_window <= 0.0 and n._windup <= 0.0:
		_combo_hits = 0
	_update_aim()
	if n.duel.physics_step(delta):  # a roll / bomb throw owns his body
		return
	if n.step_knockback(delta) and n._windup <= 0.0:
		return
	if not night and (gun_mode or n.is_aiming_gun()):
		if n.is_aiming_gun():
			n._cancel_gun(false)
	_steer_gun()
	var firing := n._gun_step(delta, false)
	if _was_firing and not firing and n._gun_burst_left <= 0 and n._gun_aim <= 0.0:
		n._gun_cooldown = GameConfig.VS_GUN_COOLDOWN * n.duel.cooldown_mult()
	_was_firing = firing
	if firing:
		# A roll still gets him out of his own aim (not out of a burst).
		if _wants(&"dodge") and n._gun_burst_left <= 0:
			n._cancel_gun(false)
			_was_firing = false
			_roll()
		return
	if n._windup > 0.0:
		n.velocity = Vector2.ZERO
		if _wants(&"dodge"):
			_cancel_swing()
			_roll()
			return
		n._windup -= delta
		if n._windup <= 0.0:
			_release_swing()
		return
	if _wants(&"dodge") and _roll():
		return
	if night:
		if _wants(&"switch_weapon"):
			_use(&"switch_weapon")
			_toggle_gun()
		if _wants(&"special") and _throw():
			return
		if _wants(&"attack") and _attack():
			return
	_walk()


func _walk() -> void:
	var n := body
	var move := Controls.get_move(2)
	if move.length() < 0.05:
		n.velocity = Vector2.ZERO
		return
	n.velocity = move.limit_length(1.0) * GameState.get_vs_neighbor_speed() * n.duel.speed_mult()
	if absf(n.velocity.x) > 1.0:
		n.sprite.flip_h = n.velocity.x < 0.0
	n.move_and_slide()
	n.global_position = n.global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)


func _roll() -> bool:
	var dir := Controls.get_move(2)
	if dir.length() < 0.2:
		dir = aim
	if body.duel.player_roll(dir, GameConfig.VS_DODGE_COOLDOWN * body.duel.cooldown_mult()):
		_use(&"dodge")
		_combo_hits = 0
		_combo_window = 0.0
		return true
	return false


func _throw() -> bool:
	if _bomb_cooldown > 0.0:
		return false
	if body.duel.player_throw(_bomb_point()):
		_use(&"special")
		_bomb_cooldown = GameConfig.VS_BOMB_COOLDOWN * body.duel.cooldown_mult()
		return true
	return false


func _toggle_gun() -> void:
	if not body.has_gun():
		gun_mode = false
		Fx.float_text(body.get_parent(), body.global_position, "NO BLASTER YET", Color(0.7, 0.8, 1.0))
		return
	gun_mode = not gun_mode
	body._gun.visible = gun_mode
	body._gun_shown = 0.8 if gun_mode else 0.0
	if gun_mode:
		body._gun_dir = aim
		body._pose_gun()
		Fx.pop(body._gun, 0.3)
	Events.sfx_cue.emit(&"weapon_swap", body.global_position)


func _attack() -> bool:
	var n := body
	if is_gun_out():
		if n._gun_cooldown > 0.0 or n._attack_cooldown > 0.0:
			return false
		_use(&"attack")
		n._gun_target = null
		n._gun_aim_total = GameConfig.VS_GUN_AIM_SEC
		n._gun_aim = n._gun_aim_total
		n._gun_dir = _gun_aim_dir()
		n._gun_aim_point = n.global_position + n._gun_dir * GameConfig.RAIDER_BULLET_RANGE
		n._gun.visible = true
		Fx.pop(n._gun, 0.3)
		n.velocity = Vector2.ZERO
		n._pose_gun()
		_was_firing = true
		return true
	var combo := _combo_hits > 0 and _combo_window > 0.0 and _combo_hits < GameConfig.VS_COMBO_HITS
	if not combo and n._attack_cooldown > 0.0:
		return false
	_use(&"attack")
	if absf(aim.x) > 0.1:
		n.sprite.flip_h = aim.x < 0.0
	if combo:
		_combo_window = 0.0
		if n._look:
			n._look.force_pose(CharacterLook.Pose.STRIKE, 0.07)
		n._start_windup(null, GameConfig.DUEL_COMBO_WINDUP_SEC)
		Events.neighbor_tactic.emit(&"combo", n.global_position)
	else:
		n._start_windup(null, GameState.get_vs_windup_sec())
	n.velocity = Vector2.ZERO
	return true


## The swing after the tell: everything of the red side in a circle in front of him.
func _release_swing() -> void:
	var n := body
	n._windup = 0.0
	n._windup_target = null
	n._reset_windup_look(true)
	var reach := GameConfig.VS_SWING_REACH
	var shape := CircleShape2D.new()
	shape.radius = reach
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, n.global_position + Vector2(0, -8) + aim * reach * 0.75)
	query.collision_mask = Combat.ENEMY_ATTACK_MASK
	query.exclude = [n.get_rid()]
	var seen := {}
	var landed := false
	for hit in n.get_world_2d().direct_space_state.intersect_shape(query, 16):
		var target := Combat.target_of(hit.collider)
		if target == null or seen.has(target):
			continue
		seen[target] = true
		if Combat.try_hit_red(target, GameState.get_neighbor_damage(), n, n.global_position, GameConfig.VS_SWING_KNOCKBACK):
			landed = true
	Audio.play(&"swing", -3.0, 0.8)
	var cooldown := GameConfig.VS_ATTACK_COOLDOWN * n.duel.cooldown_mult()
	if landed:
		_combo_hits += 1
		if _combo_hits < GameConfig.VS_COMBO_HITS:
			_combo_window = GameConfig.VS_COMBO_WINDOW_SEC
		else:
			_combo_hits = 0
			_combo_window = 0.0
			cooldown *= 1.6  # the combo's last hit: a breather
	else:
		_combo_hits = 0
		_combo_window = 0.0
	n._attack_cooldown = cooldown


func _cancel_swing() -> void:
	var n := body
	n._windup = 0.0
	n._windup_target = null
	n._reset_windup_look(false)
	_combo_hits = 0
	_combo_window = 0.0


## While the laser is up (not locked yet) the stick still steers it.
func _steer_gun() -> void:
	var n := body
	if n._gun_aim > GameConfig.GUNNER_AIM_LOCK_SEC:
		n._gun_dir = _gun_aim_dir()
		n._gun_aim_point = n.global_position + n._gun_dir * GameConfig.RAIDER_BULLET_RANGE


func _gun_aim_dir() -> Vector2:
	var t := _assist_target(GameConfig.RAIDER_BULLET_RANGE, GameConfig.VS_GUN_ASSIST_DEG)
	if t != null:
		return (t.global_position + Vector2(0, -8) - body.global_position).normalized()
	return aim


## Where his bomb lands: ahead of him, or on someone in the assist cone.
func _bomb_point() -> Vector2:
	var t := _assist_target(GameConfig.VS_BOMB_THROW_RANGE * 1.25, GameConfig.VS_BOMB_ASSIST_DEG)
	var point := t.global_position if t != null else body.global_position + aim * GameConfig.VS_BOMB_THROW_RANGE
	return point.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)


## The red-side character closest to his aim within `cone_deg` and `reach` (outdoors,
## awake), or null.
func _assist_target(reach: float, cone_deg: float) -> Node2D:
	var best: Node2D = null
	var best_angle := deg_to_rad(cone_deg)
	for group: StringName in [&"player", &"red_helper"]:
		for node in get_tree().get_nodes_in_group(group):
			var c := node as Node2D
			if c == null or not c.visible or c == body:
				continue
			if c.has_method(&"is_knocked_out") and c.call(&"is_knocked_out"):
				continue
			if "current_interior" in c and c.get(&"current_interior") != null:
				continue
			var to := c.global_position - body.global_position
			if to.length() > reach or to.length() < 1.0:
				continue
			var angle := absf(aim.angle_to(to))
			if angle <= best_angle:
				best_angle = angle
				best = c
	return best
