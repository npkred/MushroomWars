class_name NeighborDuel
extends Node
## v0.8 [DUEL]: the neighbor's duel tactics ("make the PvP more difficult"). A child
## of the Neighbor (made in code, like his gun), driving his body for a moment when
## a move needs it: Neighbor._physics_process calls physics_step() right after the
## MEGA BLUE check and stops there while it returns true. Every move has a tell:
##
##   DODGE   you shoot at him (Events.gun_fired from your muzzle, the shot line passes
##           near him) or start a melee swing in reach (Events.player_swing_started):
##           with a chance per difficulty he rolls sideways (spin, dust, "DODGE!") with
##           i-frames: Combat makes hits whiff (is_evading), bullets fly through.
##   COMBO   a landed wound-up hit is followed by quick swings (short glow tell) while
##           you stay in reach (Neighbor._release_attack -> next_combo_swing()).
##   LUNGE   at mid range in a chase: crouch + glow over a red ground lane (the boss's
##           charge telegraph), then a dash to where you stood; hits you if you're
##           still in the lane. A short recovery after it (free hits).
##   STRAFE  chasing you while you hold a gun and he can't attack yet: he zig-zags
##           (strafe_side(), used by Neighbor._move_toward).
##   BOMB    lobs a spore bomb at you (+ a little lead): a ground ring marks the blast
##           during the flight and fuse (spore_bomb.gd), roll or run out of it.
##   RAGE    below DUEL_RAGE_AT HP he enrages once per life: red, steaming,
##           "ENRAGED!", faster (speed_mult()) with shorter cooldowns (cooldown_mult()).
## His gun's lead (gun_lead()) and the per-difficulty wind-up / aim times are read by
## the Neighbor from GameState. Nothing here runs while he is MEGA BLUE; on EASY the
## numbers switch every trick off (he fights like v0.7). Numbers: GameConfig "[DUEL]",
## per-difficulty values through GameState.get_neighbor_*().
## v0.10 [RIVAL]: room-aware (clamps to Neighbor.get_walk_rect(); in a room he only rolls
## and combos, NeighborSchemes drives the rest), and the "Twin Bombs" trick he can buy:
## a second, quicker spore bomb right after the first, on the way you ran.

const LUNGE_TELEGRAPH := preload("res://scenes/mayhem/boss/charge_telegraph.gd")
const SPORE_BOMB := preload("res://scenes/characters/neighbor/spore_bomb.gd")

enum Move { NONE, ROLL, LUNGE_WINDUP, LUNGE, LUNGE_RECOVER, THROW }

## The dodge spin pivots mid-body like the player's roll (player.gd shifts the sprite
## this much; CharacterLook adds the rest for 2x art while is_rolling()).
const ROLL_PIVOT := 32.0
## Where his throwing hand is (above the feet, facing side).
const HAND := Vector2(16.0, -46.0)
const DODGE_COLOR := Color(0.55, 0.85, 1.0)
const RAGE_TEXT_COLOR := Color(1.0, 0.5, 0.36)
const GHOST_TINT := Color(0.45, 0.6, 1.0, 0.5)
## A combo follow-up steps up to COMBO_STEP px after you, stopping COMBO_STEP_KEEP short.
const COMBO_STEP := 24.0
const COMBO_STEP_KEEP := 34.0

var body: Neighbor
var move: Move = Move.NONE
var enraged: bool = false

var _move_time: float = 0.0
var _iframes: float = 0.0
var _dodge_cooldown: float = 0.0
var _lunge_cooldown: float = 0.0
var _bomb_cooldown: float = 0.0
var _gap: float = 0.0
var _roll_dir: Vector2 = Vector2.RIGHT
var _lunge_dir: Vector2 = Vector2.RIGHT
var _lunge_left: float = 0.0
var _lunge_hit: bool = false
var _throw_target: Node2D = null
## v0.9 [VS]: where player 2's bomb lands (INF = at _throw_target, the AI's throw).
var _throw_point: Vector2 = Vector2.INF
## v0.10 [RIVAL] Twin Bombs: the throw being wound up is the second of a pair, and where
## the first one lands.
var _twin_second: bool = false
var _twin_first: Vector2 = Vector2.ZERO
var _combo_left: int = 0
var _in_combo: bool = false
var _strafing: bool = false
var _strafe_t: float = 0.0
var _ghost_t: float = 0.0
var _steam_t: float = 0.0
var _dust_t: float = 0.0
var _telegraph: Node2D = null
var _look_tween: Tween
var _spin_tween: Tween
var _rolled_sprite: bool = false


func _ready() -> void:
	body = get_parent() as Neighbor
	Events.gun_fired.connect(_on_gun_fired)
	Events.player_swing_started.connect(_on_player_swing_started)
	on_night_started()


func _exit_tree() -> void:
	_clear_telegraph()


# --- API for the Neighbor ---------------------------------------------------------

## True while he dodge-rolls (CharacterLook shows the roll frame).
func is_rolling() -> bool:
	return move == Move.ROLL


## True while his roll's i-frames last: hits whiff (Combat.is_evading).
func is_evading() -> bool:
	return _iframes > 0.0


## True while a move owns his body (roll, lunge, throw).
func is_busy() -> bool:
	return move != Move.NONE


## Speed factor (rage).
func speed_mult() -> float:
	return GameConfig.DUEL_RAGE_SPEED_MULT if enraged else 1.0


## Cooldown factor (rage).
func cooldown_mult() -> float:
	return GameConfig.DUEL_RAGE_COOLDOWN_MULT if enraged else 1.0


## His sprite's resting colour (modulate): red while enraged.
func base_tint() -> Color:
	return GameConfig.DUEL_RAGE_TINT if enraged else Color.WHITE


## Fresh cooldowns for a night / a new life (no trick in the first moments).
func on_night_started() -> void:
	_dodge_cooldown = 0.0
	_lunge_cooldown = GameState.get_neighbor_lunge_cooldown() * 0.4
	_bomb_cooldown = GameState.get_neighbor_bomb_cooldown() * 0.5
	_gap = 0.0
	end_combo()


## Stops any move (KO, dawn, hulking out) and calms him down.
func reset() -> void:
	stop_moves()
	calm()
	end_combo()


func stop_moves() -> void:
	match move:
		Move.ROLL:
			_end_roll()
		Move.LUNGE_WINDUP, Move.LUNGE, Move.LUNGE_RECOVER, Move.THROW:
			_end_body_move()
	move = Move.NONE
	_iframes = 0.0
	_throw_target = null
	_throw_point = Vector2.INF
	_twin_second = false
	_clear_telegraph()


func calm() -> void:
	if not enraged:
		return
	enraged = false
	if body.boss == null and body._windup <= 0.0:
		body.sprite.modulate = Color.WHITE


## Runs the tricks. Returns true while a move drives his body (the Neighbor stops there).
func physics_step(delta: float) -> bool:
	_iframes = maxf(0.0, _iframes - delta)
	_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	_lunge_cooldown = maxf(0.0, _lunge_cooldown - delta)
	_bomb_cooldown = maxf(0.0, _bomb_cooldown - delta)
	_gap = maxf(0.0, _gap - delta)
	_strafe_t += delta
	if enraged:
		_steam(delta)
	match move:
		Move.ROLL:
			_roll_step(delta)
		Move.LUNGE_WINDUP:
			_lunge_windup_step(delta)
		Move.LUNGE:
			_lunge_step(delta)
		Move.LUNGE_RECOVER:
			body.velocity = Vector2.ZERO
			body.step_knockback(delta)
			_move_time -= delta
			if _move_time <= 0.0:
				_end_body_move()
				move = Move.NONE
		Move.THROW:
			_throw_step(delta)
		_:
			return false
	return true


## Starts a lunge or a bomb throw at the player when one fits. True = started.
func try_start_move() -> bool:
	if move != Move.NONE or _gap > 0.0 or not _can_act():
		return false
	var player := body._get_player()
	if not _player_ok(player):
		return false
	var d := body.global_position.distance_to(player.global_position)
	var chasing_you: bool = body.state == Neighbor.State.CHASE_PLAYER \
		and (body._chase_target == null or body._chase_target == player)
	if chasing_you and _lunge_cooldown <= 0.0 and GameState.get_neighbor_lunge_cooldown() > 0.0 \
			and d >= GameConfig.DUEL_LUNGE_MIN_RANGE and d <= GameConfig.DUEL_LUNGE_MAX_RANGE:
		_start_lunge(player)
		return true
	if _bomb_cooldown <= 0.0 and GameState.neighbor_throws_bombs() \
			and d >= GameConfig.DUEL_BOMB_MIN_RANGE and d <= GameConfig.DUEL_BOMB_MAX_RANGE:
		_start_throw(player)
		return true
	return false


## Sideways push for his walk while chasing `target` (zero = walk straight).
func strafe_side(target: Node2D) -> Vector2:
	var want := _strafe_ok(target)
	if want and not _strafing:
		Events.neighbor_tactic.emit(&"strafe", body.global_position)
	_strafing = want
	if not want:
		return Vector2.ZERO
	var to_target := (target.global_position - body.global_position).normalized()
	return to_target.orthogonal() * sin(_strafe_t * TAU * GameConfig.DUEL_STRAFE_HZ) * GameConfig.DUEL_STRAFE_WEAVE


## Where his gun aims ahead of `target` (added to its position while the laser tracks).
func gun_lead(target: Node2D) -> Vector2:
	var lead := GameState.get_neighbor_gun_lead()
	if lead <= 0.0 or not ("velocity" in target):
		return Vector2.ZERO
	var travel := body.global_position.distance_to(target.global_position) / GameConfig.NEIGHBOR_BULLET_SPEED
	return ((target.get("velocity") as Vector2) * travel * lead).limit_length(GameConfig.DUEL_GUN_MAX_LEAD)


## Called after a wound-up melee hit landed on `target`: starts the next quick
## swing of the combo (true) or ends the combo (false).
func next_combo_swing(target: Node2D) -> bool:
	if body.boss != null:
		return false
	if not _in_combo:
		_in_combo = true
		_combo_left = GameState.get_neighbor_combo_hits() - 1
	if _combo_left <= 0 or not is_instance_valid(target) or not target.visible \
			or (target.has_method("is_knocked_out") and target.call("is_knocked_out")) \
			or body.global_position.distance_to(target.global_position) > GameConfig.NEIGHBOR_ATTACK_RANGE * GameConfig.WINDUP_REACH_MULT:
		end_combo()
		return false
	_combo_left -= 1
	# Press on: a short step after you (the hit pushed you back a bit).
	var to_target := target.global_position - body.global_position
	if to_target.length() > COMBO_STEP_KEEP:
		body.move_and_collide(to_target.normalized() * minf(COMBO_STEP, to_target.length() - COMBO_STEP_KEEP))
	if body._look:
		body._look.force_pose(CharacterLook.Pose.STRIKE, 0.07)
	body._start_windup(target, GameConfig.DUEL_COMBO_WINDUP_SEC)
	Events.neighbor_tactic.emit(&"combo", body.global_position)
	return true


func end_combo() -> void:
	_in_combo = false
	_combo_left = 0


## A crit knocked him off balance: a lunge or throw being wound up is cancelled.
func interrupt() -> void:
	if move != Move.LUNGE_WINDUP and move != Move.THROW:
		return
	stop_moves()
	_gap = GameConfig.DUEL_MOVE_GAP_SEC
	_lunge_cooldown = maxf(_lunge_cooldown, GameState.get_neighbor_lunge_cooldown() * 0.5)
	_bomb_cooldown = maxf(_bomb_cooldown, GameState.get_neighbor_bomb_cooldown() * 0.3)
	Fx.float_text(body.get_parent(), body.global_position, "INTERRUPTED!", Color(1, 0.85, 0.4))


## A hit whiffed on him during the roll (Combat.whiff): a puff where it passed.
func on_hit_evaded() -> void:
	Fx.burst(body.get_parent(), body.global_position + Vector2(0, -26), &"dust", Color(0.8, 0.9, 1.0), 0.35)


func on_health_changed(current: int, maximum: int) -> void:
	if enraged or current <= 0 or body.boss != null or not GameState.neighbor_can_enrage():
		return
	if float(current) / float(maxi(1, maximum)) <= GameConfig.DUEL_RAGE_AT:
		_enrage()


# --- Dodge roll ------------------------------------------------------------------------

func _on_gun_fired(_weapon_id: StringName, from: Vector2, team: int) -> void:
	if team != GameConfig.Team.RED or not Combat.is_player_shot(get_tree(), from):
		return
	var player := body._get_player()
	if player == null:
		return
	var dir: Vector2 = player.get_shot_dir() if player.has_method("get_shot_dir") else player.aim
	var origin := player.global_position
	var rel := body.global_position - origin
	var along := rel.dot(dir)
	if along < 0.0 or along > GameConfig.DUEL_DODGE_SHOT_RANGE:
		return
	var off := dir.cross(rel)
	if absf(off) > GameConfig.DUEL_DODGE_SHOT_LANE:
		return
	_try_roll(dir, signf(off) if absf(off) > 2.0 else 0.0, 0.0)


func _on_player_swing_started(at: Vector2, direction: Vector2, reach: float) -> void:
	# The swing's hit circle (player._melee_attack): reach in radius, 0.75 reach ahead.
	var center := at + Vector2(0, -8) + direction * reach * 0.75
	if body.global_position.distance_to(center) > reach + GameConfig.DUEL_DODGE_SWING_MARGIN:
		return
	var off := direction.cross(body.global_position - at)
	_try_roll(direction, signf(off) if absf(off) > 2.0 else 0.0, 0.6)


## Maybe roll out of an attack coming along `threat_dir`. side = which side of the
## attack line he's on (+1 / -1, 0 = pick one); away = how much he also backs off.
func _try_roll(threat_dir: Vector2, side: float, away: float) -> void:
	if move != Move.NONE or _dodge_cooldown > 0.0 or not _can_act() or body._windup > 0.0 or body.is_aiming_gun():
		return
	if body.schemes != null and body.schemes.blocks_tricks():  # v0.10: mid-stomp, munching, pouncing
		return
	if not _player_ok(body._get_player()):
		return
	if randf() >= GameState.get_neighbor_dodge_chance():
		_dodge_cooldown = GameConfig.DUEL_DODGE_RETRY_SEC
		return
	if side == 0.0:
		side = 1.0 if randf() < 0.5 else -1.0
	var perp := threat_dir.orthogonal() * side
	_start_roll((perp + threat_dir * away + _edge_push()).normalized())


func _start_roll(dir: Vector2) -> void:
	move = Move.ROLL
	_move_time = GameConfig.DUEL_DODGE_SEC
	_iframes = GameConfig.DUEL_DODGE_IFRAMES_SEC
	_dodge_cooldown = GameConfig.DUEL_DODGE_COOLDOWN * cooldown_mult()
	_roll_dir = dir
	_ghost_t = 0.0
	body._knockback = Vector2.ZERO
	end_combo()
	if not body.is_aiming_gun() and body._gun:
		body._gun.visible = false
		body._gun_shown = 0.0
	var sprite := body.sprite
	if absf(dir.x) > 0.1:
		sprite.flip_h = dir.x < 0.0
	_set_animator(true)
	# Spin around the body's middle (like the player's roll).
	sprite.offset.y += ROLL_PIVOT
	sprite.position.y = -ROLL_PIVOT
	sprite.rotation = 0.0
	_rolled_sprite = true
	if _spin_tween:
		_spin_tween.kill()
	_spin_tween = sprite.create_tween()
	_spin_tween.tween_property(sprite, "rotation", TAU * (-1.0 if sprite.flip_h else 1.0), GameConfig.DUEL_DODGE_SEC).set_ease(Tween.EASE_OUT)
	Fx.pop(sprite, 0.25)
	var world := body.get_parent()
	Fx.burst(world, body.global_position, &"dust", Color.WHITE, 1.0)
	Fx.float_text(world, body.global_position, "DODGE!", DODGE_COLOR)
	Events.sfx_cue.emit(&"neighbor_dodge", body.global_position)
	Events.neighbor_tactic.emit(&"dodge", body.global_position)


func _roll_step(delta: float) -> void:
	_move_time -= delta
	var t := 1.0 - _move_time / GameConfig.DUEL_DODGE_SEC
	body.velocity = _roll_dir * GameConfig.DUEL_DODGE_SPEED * lerpf(1.0, 0.45, t)
	body.move_and_slide()
	_clamp_body()
	_ghost_t -= delta
	if _ghost_t <= 0.0:
		_ghost_t = 0.035
		Fx.afterimage(body.sprite, GHOST_TINT)
	if _move_time <= 0.0:
		_end_roll()
		move = Move.NONE


func _end_roll() -> void:
	if _spin_tween:
		_spin_tween.kill()
		_spin_tween = null
	var sprite := body.sprite
	sprite.rotation = 0.0
	if _rolled_sprite:
		sprite.offset.y -= ROLL_PIVOT
		sprite.position.y = 0.0
		_rolled_sprite = false
	_set_animator(false)
	move = Move.NONE
	body.velocity = Vector2.ZERO
	# Let CharacterLook drop its roll shift right away (a KO ragdoll copies the sprite).
	if body._look:
		body._look._update(0.0)
	Fx.pop(sprite, 0.12)
	Fx.burst(body.get_parent(), body.global_position, &"dust", Color.WHITE, 0.5)


# --- Lunge -------------------------------------------------------------------------------

func _start_lunge(target: Node2D) -> void:
	move = Move.LUNGE_WINDUP
	_move_time = GameState.get_neighbor_lunge_windup_sec()
	var from := body.global_position
	var to := target.global_position
	_lunge_dir = (to - from).normalized() if from.distance_to(to) > 1.0 else Vector2.RIGHT
	var length := minf(from.distance_to(to) + GameConfig.DUEL_LUNGE_OVERSHOOT,
		GameConfig.DUEL_LUNGE_MAX_RANGE + GameConfig.DUEL_LUNGE_OVERSHOOT)
	var area := body.get_walk_rect()
	var end := (from + _lunge_dir * length).clamp(area.position, area.end)
	_lunge_left = from.distance_to(end)
	_lunge_hit = false
	_dust_t = 0.0
	body.velocity = Vector2.ZERO
	end_combo()
	var sprite := body.sprite
	sprite.flip_h = _lunge_dir.x < 0.0
	_clear_telegraph()
	var tele := LUNGE_TELEGRAPH.new()
	tele.name = "LungeTelegraph"
	tele.setup(end - from, GameConfig.DUEL_LUNGE_HIT_RADIUS, _move_time)
	body.get_parent().add_child(tele)
	tele.global_position = from
	_telegraph = tele
	# Crouch low, lean back and glow: he's about to spring.
	if body._look:
		body._look.force_pose(CharacterLook.Pose.WINDUP, _move_time + 0.05)
	_set_animator(true)
	var base := _base_scale()
	var facing := -1.0 if sprite.flip_h else 1.0
	_kill_look_tween()
	_look_tween = sprite.create_tween().set_parallel(true)
	_look_tween.tween_property(sprite, "scale", base * Vector2(1.16, 0.8), _move_time * 0.7).set_ease(Tween.EASE_OUT)
	_look_tween.tween_property(sprite, "skew", -0.3 * facing, _move_time * 0.7)
	_look_tween.tween_property(sprite, "modulate", Color(1.7, 0.8, 0.55), _move_time)
	Events.sfx_cue.emit(&"neighbor_lunge_windup", from)
	Events.neighbor_tactic.emit(&"lunge_windup", from)


func _lunge_windup_step(delta: float) -> void:
	body.velocity = Vector2.ZERO
	body.step_knockback(delta)
	_move_time -= delta
	_dust_t -= delta
	if _dust_t <= 0.0:
		_dust_t = 0.14
		Fx.burst(body.get_parent(), body.global_position - _lunge_dir * 14.0, &"dust", Color.WHITE, 0.45)
	if _move_time <= 0.0:
		_begin_lunge()


func _begin_lunge() -> void:
	_clear_telegraph()
	_kill_look_tween()
	var sprite := body.sprite
	sprite.scale = _base_scale() * Vector2(0.86, 1.14)
	sprite.skew = 0.3 * (-1.0 if sprite.flip_h else 1.0)
	sprite.modulate = body.base_tint()
	if body._look:
		body._look.force_pose(CharacterLook.Pose.STRIKE, 0.4)
	move = Move.LUNGE
	_move_time = 1.0  # safety
	_ghost_t = 0.0
	Fx.burst(body.get_parent(), body.global_position, &"ground_dust", Color.WHITE, 0.6)
	Events.sfx_cue.emit(&"neighbor_lunge", body.global_position)
	Events.neighbor_tactic.emit(&"lunge", body.global_position)


func _lunge_step(delta: float) -> void:
	_move_time -= delta
	var before := body.global_position
	body.velocity = _lunge_dir * GameConfig.DUEL_LUNGE_SPEED * speed_mult()
	body.move_and_slide()
	_clamp_body()
	var moved := body.global_position.distance_to(before)
	_lunge_left -= moved
	_ghost_t -= delta
	if _ghost_t <= 0.0:
		_ghost_t = 0.03
		Fx.afterimage(body.sprite, GHOST_TINT)
	var hit := _lunge_hits()
	var expected := body.velocity.length() * delta
	if hit or _lunge_left <= 0.0 or moved < expected * 0.25 or _move_time <= 0.0:
		_recover()


## Hits the player if they're still in the lane (once per lunge). True = hit.
func _lunge_hits() -> bool:
	if _lunge_hit:
		return false
	var player := body._get_player()
	if not _player_ok(player):
		return false
	if MayhemFx.ground_distance(body.global_position, player.global_position, GameConfig.BOSS_GROUND_SQUASH) \
			> GameConfig.DUEL_LUNGE_HIT_RADIUS + 16.0:
		return false
	_lunge_hit = true
	var dodged: bool = player.has_method("is_invulnerable") and player.call("is_invulnerable")
	var hit := Combat.try_hit_red(player, GameState.get_neighbor_lunge_damage(), body,
		body.global_position - _lunge_dir * 30.0, GameConfig.DUEL_LUNGE_KNOCKBACK)
	if hit and not dodged:
		player.apply_knockback(_lunge_dir * GameConfig.DUEL_LUNGE_KNOCKBACK)
		Fx.burst(body.get_parent(), player.global_position + Vector2(0, -26), &"crit", Color.WHITE, 0.6)
	return true


func _recover() -> void:
	move = Move.LUNGE_RECOVER
	_move_time = GameConfig.DUEL_LUNGE_RECOVER_SEC
	body.velocity = Vector2.ZERO
	var sprite := body.sprite
	_kill_look_tween()
	_look_tween = sprite.create_tween().set_parallel(true)
	_look_tween.tween_property(sprite, "skew", 0.0, 0.15)
	_look_tween.tween_property(sprite, "scale", _base_scale(), 0.15)
	Fx.burst(body.get_parent(), body.global_position, &"dust", Color.WHITE, 0.8)
	_lunge_cooldown = GameState.get_neighbor_lunge_cooldown() * cooldown_mult()
	_gap = GameConfig.DUEL_MOVE_GAP_SEC + GameConfig.DUEL_LUNGE_RECOVER_SEC
	body._attack_cooldown = maxf(body._attack_cooldown, GameConfig.DUEL_LUNGE_RECOVER_SEC)


# --- Spore bomb ----------------------------------------------------------------------------

func _start_throw(target: Node2D) -> void:
	_throw_target = target
	_begin_throw(target.global_position)


## The throw's wind-up, facing `toward` (v0.9 [VS]: split out of _start_throw for player 2).
## v0.10: `seconds` > 0 = a shorter wind-up (the second of his Twin Bombs).
func _begin_throw(toward: Vector2, seconds: float = -1.0) -> void:
	move = Move.THROW
	_move_time = seconds if seconds > 0.0 else GameConfig.DUEL_BOMB_WINDUP_SEC
	body.velocity = Vector2.ZERO
	end_combo()
	var sprite := body.sprite
	sprite.flip_h = toward.x < body.global_position.x
	if body._look:
		body._look.force_pose(CharacterLook.Pose.WINDUP, _move_time)
	_set_animator(true)
	var facing := -1.0 if sprite.flip_h else 1.0
	_kill_look_tween()
	_look_tween = sprite.create_tween().set_parallel(true)
	_look_tween.tween_property(sprite, "skew", -0.4 * facing, _move_time)
	_look_tween.tween_property(sprite, "modulate", Color(1.25, 1.35, 1.6), _move_time)
	Fx.burst(body.get_parent(), body.global_position + Vector2(HAND.x * -facing, HAND.y), &"spores", Color(0.55, 0.8, 1.0), 0.25)


func _throw_step(delta: float) -> void:
	body.velocity = Vector2.ZERO
	body.step_knockback(delta)
	_move_time -= delta
	if _move_time > 0.0:
		return
	var target := _throw_target
	_throw_target = null
	var point := _throw_point
	_throw_point = Vector2.INF
	var twin := _twin_second
	_twin_second = false
	_end_body_move()
	move = Move.NONE
	_bomb_cooldown = GameState.get_neighbor_bomb_cooldown() * cooldown_mult()
	_gap = GameConfig.DUEL_MOVE_GAP_SEC
	var land: Vector2 = point  # v0.9 [VS]: player 2 picked the spot
	if point == Vector2.INF:
		if not _player_ok(target):
			return
		land = target.global_position
		if twin:
			# v0.10 Twin Bombs: the second one covers the way you ran from the first.
			var away := land - _twin_first
			if away.length() < GameConfig.RIVAL_TWIN_BOMB_SPREAD:
				var side := away.normalized() if away.length() > 1.0 else Vector2(-1.0 if body.sprite.flip_h else 1.0, 0.0)
				land = _twin_first + side * GameConfig.RIVAL_TWIN_BOMB_SPREAD
		elif "velocity" in target:
			land += (target.get("velocity") as Vector2).limit_length(GameConfig.PLAYER_SPEED) * GameConfig.DUEL_BOMB_LEAD_SEC
	var area := body.get_walk_rect()
	land = land.clamp(area.position, area.end)
	var facing := -1.0 if body.sprite.flip_h else 1.0
	var bomb := SPORE_BOMB.new()
	bomb.name = "SporeBomb"
	bomb.attacker = body
	bomb.damage = GameState.get_neighbor_bomb_damage()
	bomb.radius = GameConfig.DUEL_BOMB_RADIUS
	bomb.start = body.global_position + Vector2(HAND.x * facing, 0.0)
	bomb.start_height = -HAND.y
	body.get_parent().add_child(bomb)
	bomb.global_position = land
	if body._look:
		body._look.force_pose(CharacterLook.Pose.STRIKE, 0.25)
	Fx.pop(body.sprite, 0.2)
	Events.sfx_cue.emit(&"neighbor_bomb_throw", body.global_position)
	Events.neighbor_tactic.emit(&"bomb_throw", land)
	# v0.10 [RIVAL] Twin Bombs (a trick he bought; his AI's throws only): one more, quicker.
	if point == Vector2.INF and not twin and GameState.rival_has_trick(&"twin_bombs") and _can_act() and _player_ok(target):
		_twin_first = land
		_twin_second = true
		_throw_target = target
		_begin_throw(target.global_position, GameConfig.RIVAL_TWIN_BOMB_WINDUP_SEC)
		Events.rival_scheme.emit(&"twin_bomb", land)


# --- Rage --------------------------------------------------------------------------------------

func _enrage() -> void:
	enraged = true
	var sprite := body.sprite
	if body._windup <= 0.0 and move == Move.NONE:
		sprite.modulate = base_tint()
	body._attack_cooldown *= GameConfig.DUEL_RAGE_COOLDOWN_MULT
	_lunge_cooldown *= GameConfig.DUEL_RAGE_COOLDOWN_MULT
	_bomb_cooldown *= GameConfig.DUEL_RAGE_COOLDOWN_MULT
	body._gun_cooldown *= GameConfig.DUEL_RAGE_COOLDOWN_MULT
	var world := body.get_parent()
	var pos := body.global_position
	Fx.float_text(world, pos + Vector2(0, -14), "ENRAGED!", RAGE_TEXT_COLOR)
	Fx.pop(sprite, 0.35)
	Fx.burst(world, pos + Vector2(0, -40), &"embers", Color.WHITE, 1.4)
	Fx.burst(world, pos + Vector2(0, -60), &"poof", Color(1.0, 0.85, 0.85, 0.8), 0.6)
	Fx.shake(0.25)
	Events.sfx_cue.emit(&"neighbor_rage", pos)
	Events.neighbor_tactic.emit(&"rage", pos)


## Puffs of steam out of his cap while he's mad.
func _steam(delta: float) -> void:
	_steam_t -= delta
	if _steam_t > 0.0 or not body.visible:
		return
	_steam_t = 0.22
	var side := 9.0 if fmod(_strafe_t * 4.5, 2.0) < 1.0 else -9.0
	Fx.burst(body.get_parent(), body.global_position + Vector2(side, -64), &"poof", Color(1.0, 0.92, 0.9, 0.7), 0.22)


# --- Helpers -------------------------------------------------------------------------------------

## May he use a trick right now? (Night, plain neighbor, fighting, awake; v0.9: not
## while player 2 drives him, his tricks are player 2's buttons then.)
func _can_act() -> bool:
	return body.boss == null and not body.is_piloted() and body.visible and body.is_physics_processing() \
		and not GameState.is_game_over and TimeManager.is_night() \
		and body.state in [Neighbor.State.MARCH, Neighbor.State.ATTACK_HOUSE, Neighbor.State.CHASE_PLAYER]


func _player_ok(player: Node) -> bool:
	if player == null or not is_instance_valid(player) or not (player as Node2D).visible:
		return false
	if player.has_method("is_knocked_out") and player.call("is_knocked_out"):
		return false
	# v0.10 [RIVAL]: only while you are where he is (outdoors, or in the same room).
	return not ("current_interior" in player) or player.get("current_interior") == body.current_interior


func _strafe_ok(target: Node2D) -> bool:
	if not GameState.neighbor_strafes() or not is_instance_valid(target) or not target.is_in_group("player"):
		return false
	if not (target.has_method("has_gun_out") and target.call("has_gun_out")):
		return false
	if body.global_position.distance_to(target.global_position) <= GameConfig.NEIGHBOR_ATTACK_RANGE + 30.0:
		return false
	return body._attack_cooldown > 0.0 or _lunge_cooldown > 0.0


## Away from the walk-area edges (so a roll doesn't press him into one).
func _edge_push() -> Vector2:
	var area := body.get_walk_rect()
	var p := body.global_position
	var push := Vector2.ZERO
	var margin := 80.0
	push.x += clampf((area.position.x + margin - p.x) / margin, 0.0, 1.0)
	push.x -= clampf((p.x - (area.end.x - margin)) / margin, 0.0, 1.0)
	push.y += clampf((area.position.y + margin * 0.6 - p.y) / (margin * 0.6), 0.0, 1.0)
	push.y -= clampf((p.y - (area.end.y - margin * 0.6)) / (margin * 0.6), 0.0, 1.0)
	return push * 1.5


func _clamp_body() -> void:
	var area := body.get_walk_rect()
	body.global_position = body.global_position.clamp(area.position, area.end)


## Back to the plain look after a lunge / throw.
func _end_body_move() -> void:
	_clear_telegraph()
	_kill_look_tween()
	var sprite := body.sprite
	sprite.skew = 0.0
	sprite.scale = _base_scale()
	if body._windup <= 0.0:
		sprite.modulate = body.base_tint()
	_set_animator(false)
	body.velocity = Vector2.ZERO
	if body._look:
		body._look.force_pose(CharacterLook.Pose.IDLE, 0.0)  # drop a forced tell pose


## His sprite's resting scale (Fx.pop's base_scale meta; set here first if missing so a
## pop never mistakes a squash for the resting size).
func _base_scale() -> Vector2:
	var sprite := body.sprite
	if not sprite.has_meta(&"base_scale"):
		sprite.set_meta(&"base_scale", Vector2.ONE * CharacterLook.ART_SCALE)
	return sprite.get_meta(&"base_scale")


func _kill_look_tween() -> void:
	if _look_tween:
		_look_tween.kill()
		_look_tween = null


func _set_animator(suspend: bool) -> void:
	var animator := body.get_node_or_null(^"BodyAnimator") as BodyAnimator
	if animator:
		animator.suspended = suspend
		if not suspend:
			body.sprite.rotation = 0.0


func _clear_telegraph() -> void:
	if is_instance_valid(_telegraph):
		_telegraph.queue_free()
	_telegraph = null


# --- v0.9 [VS] player 2's buttons (neighbor_pilot.gd; versus only) ------------------------

## Player 2 pressed dodge: roll along `dir` (same roll, i-frames and tell as his AI's);
## `cooldown` replaces his AI's dodge cooldown. True = rolling.
func player_roll(dir: Vector2, cooldown: float) -> bool:
	if move != Move.NONE or _dodge_cooldown > 0.0 or body.boss != null or not body.visible:
		return false
	_start_roll((dir if dir.length() > 0.01 else Vector2.RIGHT).normalized())
	_dodge_cooldown = cooldown
	return true


## Player 2 pressed special: lob a spore bomb at `point` (his AI's wind-up, bomb and
## ground ring). True = throwing.
func player_throw(point: Vector2) -> bool:
	if move != Move.NONE or body.boss != null or not body.visible:
		return false
	_throw_target = null
	_throw_point = point
	_begin_throw(point)
	return true
