class_name BossBrain
extends Node
## MEGA BLUE (v0.6, stream B3): the neighbor hulked out on a blood-moon night.
##
## The Neighbor adds this as a child (Neighbor._maybe_hulk_out) and hands it his
## body: while it exists, Neighbor._physics_process only calls physics_step().
## It swaps in a big boss sprite (neighbor.sprite points at it, so his hit
## flashes / pops / facing keep working), and fights with telegraphed moves:
##   SWIPE   close-range wind-up punch (like the normal neighbor, harder)
##   SLAM    leaps up over a glowing ring, lands -> a shockwave ring grows
##           outward (BossShockwave): dodge-roll through it or outrun it
##   CHARGE  a red lane shows where he'll dash, then he barrels down it;
##           ramming a building leaves him DAZED (free hits)
##   SUMMON  calls in BOSS_SUMMON_COUNT minions at each BOSS_SUMMON_AT HP fraction
##   ENRAGE  below BOSS_ENRAGE_AT: red, faster, shorter tells, double shockwaves
## With no player around he pounds your house.
## Emits boss_spawned / boss_health_changed (boss_defeated: Neighbor._on_died).
## v0.10 [RIVAL]: the boss grows. `boss_kind` names who hulked out (GameState.get_boss_kind():
## MEGA BLUE, or MEGA MOLD on every second blood moon: his own sheet, slower on his feet,
## quicker with his moves, spore bombs from the start). `extra_moves` are the moves learned
## on later blood moons (GameState.get_boss_extra_moves()), each with its tell:
##   LEAP     a target ring follows you, locks, and he jumps on it (leave the ring)
##   BARRAGE  "SPORE BARRAGE!", then a volley of spore bombs: every bomb shows its ring
## Tests (Arcade.paused) and every scripted (-s) run get plain MEGA BLUE with the v0.6
## set unless GameState.rival_boss_kind_override / rival_boss_moves_override are set.
##
## ART: uses A1's sheet SHEET_PATH if it exists (frames: see FRAME_*), else the
## normal neighbor sprite scaled BOSS_SCALE with a dark tint (and it follows
## whatever frame the hidden normal sprite shows). Switching = just the file.

const SHEET_PATH := "res://assets/sprites/characters/hd/boss_mega_blue.png"
## Sheet layout: one row of 10 frames, drawn at 2x (shown at scale 0.5).
const SHEET_HFRAMES := 10
const SHEET_VFRAMES := 1
const SHEET_SCALE := 0.5
## Where the feet sit inside one frame of the sheet (A1: 352x320 frames).
const SHEET_FEET := Vector2(176, 314)
const FRAME_IDLE: Array[int] = [0, 1]
const FRAME_WALK: Array[int] = [2, 3, 4, 5]
const FRAME_WINDUP := 6
const FRAME_SLAM := 7
const FRAME_HURT := 8
const FRAME_KO := 9
## Fallback look (no sheet): the neighbor sprite, scaled up, darker.
const FALLBACK_TINT := Color(0.68, 0.7, 0.95)
const ENRAGE_TINT := Color(1.25, 0.55, 0.55)
## He is the star of the night: drawn unshaded with only this much of the
## night/blood-moon tint taken away (MayhemFx.unlit), so he never turns into
## a black blob far from the lanterns.
const UNLIT := 0.5

const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")
const SHOCKWAVE := preload("res://scenes/mayhem/boss/shockwave.gd")
const SLAM_TELEGRAPH := preload("res://scenes/mayhem/boss/slam_telegraph.gd")
const CHARGE_TELEGRAPH := preload("res://scenes/mayhem/boss/charge_telegraph.gd")
const BOSS_AURA := preload("res://scenes/mayhem/boss/boss_aura.gd")
const SPORE_BOMB := preload("res://scenes/characters/neighbor/spore_bomb.gd")

enum Move { INTRO, FIGHT, SWIPE_WINDUP, SLAM_WINDUP, CHARGE_WINDUP, CHARGE, RECOVER, DAZED, SUMMON,
	LEAP_WINDUP, LEAP, BARRAGE_WINDUP, BARRAGE }  # v0.10: the last four

const INTRO_SEC := 1.5
const SWIPE_WINDUP_SEC := 0.5
const SWIPE_COOLDOWN := 1.1
const HOUSE_HIT_COOLDOWN := 1.3
const SUMMON_SEC := 0.8
const STEP_SEC := 0.42

## The neighbor whose body this brain drives.
var body: Neighbor
var look: Sprite2D
var rig: Node2D
var aura: Node2D
var move: Move = Move.INTRO
var enraged: bool = false
## Base colour of the boss (fallback tint, then red when enraged).
var tint: Color = Color.WHITE
## Tests: force the next special move (&"slam", &"charge", &"swipe", &"summon").
var _forced: StringName = &""
## v0.10 [RIVAL]: which boss this is (GameConfig.RIVAL_BOSS_KINDS). Picked for tonight in
## _ready; set it later (a loaded save) and the look and move set follow.
var boss_kind: StringName = &"mega_blue":
	set(value):
		var kind: StringName = value if GameConfig.RIVAL_BOSS_KINDS.has(value) else &"mega_blue"
		if kind == boss_kind:
			return
		boss_kind = kind
		if is_instance_valid(look):
			_apply_kind()
## v0.10: the moves he knows tonight on top of the v0.6 set (&"leap", &"barrage").
var extra_moves: Array[StringName] = []
var _sheet: String = ""
var _leap_target: Node2D = null
var _leap_from: Vector2 = Vector2.ZERO
var _leap_to: Vector2 = Vector2.ZERO
var _leap_total: float = 1.0
var _barrage_target: Node2D = null
var _barrage_left: int = 0
var _barrage_t: float = 0.0

var _has_sheet: bool = false
var _old_sprite: Sprite2D
var _old_target: Node2D
var _old_shadow: Vector2
var _old_shape: Shape2D
var _animator: BodyAnimator
var _feet: CollisionShape2D
var _move_time: float = 0.0
var _cooldown: float = GameConfig.BOSS_MOVE_COOLDOWN
var _swipe_cooldown: float = 0.0
var _house_cooldown: float = 0.0
var _hurt_time: float = 0.0
var _anim_t: float = 0.0
var _step_t: float = 0.0
var _ghost_t: float = 0.0
var _pending_summons: int = 0
var _summons_done: int = 0
var _swipe_target: Node2D = null
var _charge_dir: Vector2 = Vector2.RIGHT
var _charge_left: float = 0.0
var _charge_hit: Dictionary = {}
var _telegraph: Node2D = null
var _provoked: float = 0.0
var _look_tween: Tween
var _last_move: StringName = &""


# --- Numbers (the math lives in GameState's derived stats) ------------------

## Boss HP: config x the blood-moon HP multiplier (he only shows up under one).
static func get_max_hp() -> int:
	return GameState.get_boss_max_hp()


## Damage of a move (base from config) on tonight's night, x the blood-moon damage multiplier.
static func get_move_damage(base: int) -> int:
	return GameState.get_boss_move_damage(base)


## Coins for beating him (blood moon doubles it like every fight reward).
static func get_reward() -> int:
	return GameState.get_boss_reward()


## Seconds to hold the boss callout / message / bar: at nightfall the HUD's
## blood-moon banner owns the top of the screen for a few seconds.
static func intro_ui_delay() -> float:
	var elapsed := TimeManager.get_phase_length() - TimeManager.time_left
	return GameConfig.BOSS_INTRO_UI_DELAY_SEC if TimeManager.is_night() and elapsed < 1.0 else 0.0


func _announce(delay: float) -> void:
	if delay > 0.0:
		await Fx.node_timer(self, delay)
	if boss_kind == &"mega_blue":
		Events.callout.emit("MEGA BLUE!", &"epic")
		Events.show_message.emit("Blood moon! The neighbor hulked out into MEGA BLUE!")
	else:  # v0.10 [RIVAL]: the variant
		var kind_name := tr(GameState.get_boss_name(boss_kind))
		Events.callout.emit(kind_name + "!", &"epic")
		Events.show_message.emit(tr("Blood moon! The neighbor rotted into %s: slow, but he throws spore bombs!") % kind_name)
	var new_move := GameState.get_boss_new_move()
	if new_move != &"" and extra_moves.has(new_move):
		Events.show_message.emit(tr("He learned a new move: %s") % tr(String(GameConfig.RIVAL_BOSS_MOVE_TEXTS.get(new_move, ""))))


# --- Setup / teardown --------------------------------------------------------------

func _ready() -> void:
	body = get_parent() as Neighbor
	_old_sprite = body.sprite
	_feet = body.get_node_or_null("CollisionShape2D") as CollisionShape2D
	_animator = body.get_node_or_null("BodyAnimator") as BodyAnimator
	boss_kind = GameState.get_boss_kind()  # v0.10 [RIVAL] (before the look exists)
	extra_moves = _moves_for_kind()
	_sheet = _find_sheet()
	_has_sheet = _sheet != ""

	var boss_aura := BOSS_AURA.new()
	boss_aura.brain = self
	aura = boss_aura
	body.add_child(aura)
	rig = Node2D.new()
	rig.name = "BossRig"
	body.add_child(rig)
	look = Sprite2D.new()
	look.name = "BossSprite"
	rig.add_child(look)
	_setup_look()
	_old_sprite.visible = false
	body.sprite = look
	if _animator:
		_old_target = _animator.target
		_old_shadow = _animator.shadow_size
		_animator.target = look
		_animator.shadow_size = _old_shadow * GameConfig.BOSS_SCALE * 0.9
	if _feet:
		_old_shape = _feet.shape
		var big := CircleShape2D.new()
		big.radius = 26.0
		_feet.shape = big
	body.health_bar.visible = false
	body.health.setup(get_max_hp())
	body._knockback = Vector2.ZERO

	# Hulk-out: grows with a wobble, roars, shakes the screen.
	rig.scale = Vector2.ONE * (1.0 if not _has_sheet else 0.45)
	var tween := rig.create_tween()
	tween.tween_property(rig, "scale", _rig_scale() * 1.15, 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(rig, "scale", _rig_scale(), 0.25)
	var pos := body.global_position
	Fx.burst(body.get_parent(), pos + Vector2(0, -40), &"poof", Color(0.55, 0.65, 1.0), 2.0)
	Fx.burst(body.get_parent(), pos, &"ground_dust", Color.WHITE, 1.2)
	Fx.ground_ring(body.get_parent(), pos, 220.0, Color(0.6, 0.3, 1.0, 0.9), 0.6, 14.0)
	Fx.shake(0.7)
	Fx.flash(Color(0.45, 0.2, 0.9), 0.35, 0.5)
	move = Move.INTRO
	_move_time = INTRO_SEC
	var blue_house := get_tree().get_first_node_in_group("blue_house")
	if blue_house and blue_house.has_signal("damaged_by"):
		blue_house.connect("damaged_by", _on_own_house_attacked)
	_announce(intro_ui_delay())
	Events.mayhem_cue.emit(&"boss_hulk", pos)
	Events.boss_spawned.emit(body)
	Events.boss_health_changed.emit(body.health.current_health, body.health.max_health)


func _rig_scale() -> Vector2:
	return Vector2.ONE if _has_sheet else Vector2.ONE * GameConfig.BOSS_SCALE


func _setup_look() -> void:
	if _has_sheet:
		var tex := load(_sheet) as Texture2D
		look.texture = tex
		look.hframes = SHEET_HFRAMES
		look.vframes = SHEET_VFRAMES
		look.frame = FRAME_IDLE[0]
		look.centered = false
		look.offset = -SHEET_FEET
		look.scale = Vector2.ONE * SHEET_SCALE
		look.material = MayhemFx.unshaded_material()
		tint = _kind_tint()
	else:
		_sync_fallback_frame()
		look.scale = _old_sprite.scale
		tint = FALLBACK_TINT * _kind_tint()
	look.flip_h = _old_sprite.flip_h


## Fallback look: mirror whatever the (hidden) normal sprite shows right now.
func _sync_fallback_frame() -> void:
	if look.texture != _old_sprite.texture:
		look.texture = _old_sprite.texture
	look.hframes = _old_sprite.hframes
	look.vframes = _old_sprite.vframes
	look.frame = _old_sprite.frame
	look.centered = _old_sprite.centered
	look.offset = _old_sprite.offset
	look.region_enabled = _old_sprite.region_enabled
	look.region_rect = _old_sprite.region_rect
	look.material = _old_sprite.material if _old_sprite.material else MayhemFx.unshaded_material()


## Back to the plain neighbor (dawn or KO). animated = a deflate puff.
func revert(animated: bool) -> void:
	_clear_telegraph()
	if _animator:
		_animator.target = _old_target
		_animator.shadow_size = _old_shadow
	if _feet and _old_shape:
		_feet.shape = _old_shape
	body.sprite = _old_sprite
	_old_sprite.visible = true
	_old_sprite.flip_h = look.flip_h
	if animated:
		var pos := body.global_position
		Fx.burst(body.get_parent(), pos + Vector2(0, -40), &"poof", Color(0.7, 0.75, 1.0), 1.6)
		Fx.ground_ring(body.get_parent(), pos, 140.0, Color(0.6, 0.6, 1.0, 0.7), 0.5)
		Fx.pop(_old_sprite, 0.3)
		if boss_kind == &"mega_blue":
			Events.show_message.emit("Dawn! MEGA BLUE shrinks back to his puny self.")
		else:
			Events.show_message.emit(tr("Dawn! %s shrinks back to his puny self.") % tr(GameState.get_boss_name(boss_kind)))
	rig.queue_free()
	aura.queue_free()


func on_knocked_out() -> void:
	_clear_telegraph()
	if _feet:
		_feet.set_deferred("disabled", false)  # v0.10: knocked out of a leap
	if _has_sheet:
		look.frame = FRAME_KO
	look.skew = 0.0
	look.modulate = Color.WHITE
	rig.position = Vector2.ZERO
	Events.mayhem_cue.emit(&"boss_ko", body.global_position)


func on_damaged(_amount: int) -> void:
	_hurt_time = 0.16
	if move == Move.FIGHT and _provoked <= 0.0:
		_provoked = 4.0


func on_health_changed(current: int, maximum: int) -> void:
	var ratio := float(current) / float(maxi(1, maximum))
	if current > 0:
		while _summons_done < GameConfig.BOSS_SUMMON_AT.size() and ratio <= float(GameConfig.BOSS_SUMMON_AT[_summons_done]):
			_summons_done += 1
			_pending_summons += 1
		if not enraged and ratio <= GameConfig.BOSS_ENRAGE_AT:
			_enrage()
	Events.boss_health_changed.emit(current, maximum)


## How much higher than a normal mushroom his middle is (hit sparks, damage numbers).
func get_extra_height() -> float:
	return maxf(0.0, _visual_height() * 0.5 - 26.0)


func _visual_height() -> float:
	if not is_instance_valid(look) or look.texture == null:
		return 140.0
	return look.get_rect().size.y * absf(look.scale.y) * _rig_scale().y


## Tests: make the next thought this move (&"slam", &"charge", &"swipe", &"summon";
## v0.10: &"leap", &"barrage", whether he has learned them or not).
func force_move(kind: StringName) -> void:
	_forced = kind
	_cooldown = 0.0
	_swipe_cooldown = 0.0
	if move == Move.INTRO:
		_move_time = 0.0


func get_move_name() -> String:
	return Move.keys()[move]


# --- Brain -------------------------------------------------------------------------

func physics_step(delta: float) -> void:
	var speed_mult := GameConfig.BOSS_ENRAGE_COOLDOWN_MULT if enraged else 1.0
	_cooldown -= delta / speed_mult
	_swipe_cooldown -= delta
	_house_cooldown -= delta
	_hurt_time -= delta
	_provoked -= delta
	_move_time -= delta
	match move:
		Move.INTRO:
			body.velocity = Vector2.ZERO
			if _move_time <= 0.0:
				move = Move.FIGHT
		Move.FIGHT:
			if body.step_knockback(delta):
				return
			_think(delta)
		Move.SWIPE_WINDUP:
			body.velocity = Vector2.ZERO
			if _move_time <= 0.0:
				_release_swipe()
		Move.SLAM_WINDUP:
			body.velocity = Vector2.ZERO
			if _move_time <= 0.0:
				_slam()
		Move.CHARGE_WINDUP:
			body.velocity = Vector2.ZERO
			if _move_time <= 0.0:
				_begin_charge()
		Move.CHARGE:
			_charge_step(delta)
		Move.RECOVER, Move.DAZED:
			body.velocity = Vector2.ZERO
			body.step_knockback(delta)
			if _move_time <= 0.0:
				move = Move.FIGHT
		Move.SUMMON:
			body.velocity = Vector2.ZERO
			if _move_time <= 0.0:
				_summon()
		Move.LEAP_WINDUP:  # v0.10 [RIVAL]
			_leap_windup_step()
		Move.LEAP:
			_leap_step()
		Move.BARRAGE_WINDUP:
			body.velocity = Vector2.ZERO
			if _move_time <= 0.0:
				move = Move.BARRAGE
				_barrage_t = 0.0
		Move.BARRAGE:
			_barrage_step(delta)


func _think(delta: float) -> void:
	if _pending_summons > 0 or _forced == &"summon":
		_start_summon()
		return
	var player := _get_target_player()
	if player == null:
		_attack_house(delta)
		return
	var to_player: Vector2 = player.global_position - body.global_position
	var dist := to_player.length()
	if _forced in [&"slam", &"charge", &"leap", &"barrage"] or (_cooldown <= 0.0 and dist < GameConfig.BOSS_CHARGE_DISTANCE):
		var kind := _forced if _forced != &"" else _pick_move(dist)
		if kind == &"slam":
			_start_slam()
			return
		if kind == &"charge":
			_start_charge(player.global_position)
			return
		if kind == &"leap":  # v0.10 [RIVAL]
			_start_leap(player)
			return
		if kind == &"barrage":
			_start_barrage(player)
			return
	if dist > GameConfig.BOSS_SWIPE_RANGE * 0.85:
		_walk_to(player.global_position, GameConfig.BOSS_SWIPE_RANGE * 0.8)
	else:
		body.velocity = Vector2.ZERO
		_face(player.global_position)
		if _swipe_cooldown <= 0.0 or _forced == &"swipe":
			_start_swipe(player)


## Close: mostly slams. Mid-range: mostly charges. Never three of the same in a row.
func _pick_move(dist: float) -> StringName:
	var slam_chance := 0.75 if dist < 200.0 else 0.3
	var kind := &"slam" if randf() < slam_chance else &"charge"
	if kind == _last_move and randf() < 0.5:
		kind = &"charge" if kind == &"slam" else &"slam"
	# v0.10 [RIVAL]: now and then one of the moves he learned on a later blood moon.
	var extra := _pick_extra(dist)
	if extra != &"" and randf() < GameConfig.BOSS_EXTRA_MOVE_CHANCE:
		kind = extra
	return kind


## You, if you're outdoors, standing and close (or you just raided his house).
func _get_target_player() -> Node2D:
	var player = body._get_player()
	if player == null or player.is_knocked_out() or not player.visible or player.current_interior != null:
		return null
	var range_limit := GameConfig.BOSS_AGGRO_RANGE * (2.5 if _provoked > 0.0 else 1.0)
	if body.global_position.distance_to(player.global_position) > range_limit:
		return null
	return player


func _attack_house(_delta: float) -> void:
	var house = body._get_red_house()
	if house == null or house.is_destroyed():
		_walk_to(body.home_position, 8.0)
		return
	if _walk_to(house.get_attack_point() + Vector2(34, 0), 10.0):
		_face(house.global_position)
		if _house_cooldown <= 0.0:
			_house_cooldown = HOUSE_HIT_COOLDOWN * (GameConfig.BOSS_ENRAGE_COOLDOWN_MULT if enraged else 1.0)
			_punch_pose()
			house.take_damage(get_move_damage(GameConfig.BOSS_SWIPE_DAMAGE), body)
			Fx.burst(body.get_parent(), house.global_position + Vector2(60, -40), &"debris", Color.WHITE, 0.7)
			if _player_near(500.0):
				Fx.shake(0.18)


## Walks with heavy footsteps. Returns true once there.
func _walk_to(target: Vector2, stop: float) -> bool:
	var speed := GameConfig.BOSS_SPEED * (GameConfig.BOSS_ENRAGE_SPEED_MULT if enraged else 1.0) * _kind_speed_mult()
	var arrived: bool = body._move_toward(target, speed, stop)
	if not arrived:
		_step_t -= get_physics_process_delta_time()
		if _step_t <= 0.0:
			_step_t = STEP_SEC
			Fx.burst(body.get_parent(), body.global_position, &"dust", Color.WHITE, 0.8)
			Events.mayhem_cue.emit(&"boss_step", body.global_position)
			if _player_near(380.0):
				Fx.shake(0.07)
	return arrived


func _face(point: Vector2) -> void:
	var dx := point.x - body.global_position.x
	if absf(dx) > 2.0:
		look.flip_h = dx < 0.0


func _player_near(radius: float) -> bool:
	var player = body._get_player()
	return player != null and player.current_interior == null \
		and player.global_position.distance_to(body.global_position) <= radius


func _windup_mult() -> float:
	return GameConfig.BOSS_ENRAGE_WINDUP_MULT if enraged else 1.0


func _end_move(kind: StringName, recover_sec: float) -> void:
	_last_move = kind
	_forced = &""
	_cooldown = GameConfig.BOSS_MOVE_COOLDOWN * _kind_cooldown_mult()
	move = Move.RECOVER
	_move_time = recover_sec


# --- Swipe ---------------------------------------------------------------------------

func _start_swipe(target: Node2D) -> void:
	_forced = &""
	move = Move.SWIPE_WINDUP
	_move_time = SWIPE_WINDUP_SEC * _windup_mult()
	_swipe_target = target
	_kill_look_tween()
	var facing := -1.0 if look.flip_h else 1.0
	_look_tween = look.create_tween().set_parallel(true)
	_look_tween.tween_property(look, "skew", -0.3 * facing, _move_time)
	_look_tween.tween_property(look, "modulate", Color(1.6, 0.75, 0.6), _move_time)


func _release_swipe() -> void:
	_swipe_cooldown = SWIPE_COOLDOWN * (GameConfig.BOSS_ENRAGE_COOLDOWN_MULT if enraged else 1.0)
	move = Move.FIGHT
	_punch_pose()
	var target := _swipe_target
	_swipe_target = null
	Events.mayhem_cue.emit(&"boss_swipe", body.global_position)
	if is_instance_valid(target) and target.visible and \
			body.global_position.distance_to(target.global_position) <= GameConfig.BOSS_SWIPE_RANGE * GameConfig.WINDUP_REACH_MULT:
		target.take_damage(get_move_damage(GameConfig.BOSS_SWIPE_DAMAGE), body)
		Fx.shake(0.25)


func _punch_pose() -> void:
	_kill_look_tween()
	var facing := -1.0 if look.flip_h else 1.0
	look.modulate = Color.WHITE
	look.skew = 0.35 * facing
	Fx.pop(look, 0.22)
	_look_tween = look.create_tween()
	_look_tween.tween_property(look, "skew", 0.0, 0.14)


func _kill_look_tween() -> void:
	if _look_tween:
		_look_tween.kill()
	look.skew = 0.0
	look.modulate = Color.WHITE
	rig.position = Vector2.ZERO


# --- Ground slam -------------------------------------------------------------------------

func _start_slam() -> void:
	move = Move.SLAM_WINDUP
	_move_time = GameConfig.BOSS_SLAM_WINDUP_SEC * _windup_mult()
	_clear_telegraph()
	var tele := SLAM_TELEGRAPH.new()
	tele.setup(GameConfig.BOSS_SLAM_TELEGRAPH_RADIUS, GameConfig.BOSS_SHOCKWAVE_RADIUS, _move_time)
	body.get_parent().add_child(tele)
	tele.global_position = body.global_position
	_telegraph = tele
	# Crouch, then rise into the air, glowing.
	_kill_look_tween()
	_look_tween = rig.create_tween()
	_look_tween.tween_property(rig, "position:y", 6.0, _move_time * 0.25).set_ease(Tween.EASE_OUT)
	_look_tween.tween_property(rig, "position:y", -46.0, _move_time * 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_look_tween.parallel().tween_property(look, "modulate", Color(1.5, 0.9, 0.7), _move_time * 0.75)
	Fx.burst(body.get_parent(), body.global_position, &"dust", Color.WHITE, 1.2)
	Events.mayhem_cue.emit(&"slam_windup", body.global_position)


func _slam() -> void:
	_clear_telegraph()
	_kill_look_tween()
	var pos := body.global_position
	_spawn_shockwave(pos)
	if enraged:
		get_tree().create_timer(0.32, false).timeout.connect(func() -> void:
			if is_instance_valid(body):
				_spawn_shockwave(pos))
	if _has_sheet:
		look.frame = FRAME_SLAM
	# Land with a big squash.
	look.scale = look.scale * Vector2(1.25, 0.75)
	var base: Vector2 = look.get_meta(&"base_scale", look.scale * Vector2(0.8, 1.333))
	if not look.has_meta(&"base_scale"):
		look.set_meta(&"base_scale", base)
	_look_tween = look.create_tween()
	_look_tween.tween_property(look, "scale", base, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var parent := body.get_parent()
	Fx.burst(parent, pos, &"ground_dust", Color.WHITE, 1.4)
	Fx.burst(parent, pos + Vector2(0, -10), &"debris", Color.WHITE, 1.2)
	Fx.ground_ring(parent, pos, 120.0, Color(1.0, 0.6, 0.3, 1.0), 0.3, 16.0)
	Fx.shake(0.75)
	Events.mayhem_cue.emit(&"slam", pos)
	_end_move(&"slam", 0.6)


func _spawn_shockwave(pos: Vector2) -> void:
	var wave := SHOCKWAVE.new()
	wave.setup(body, GameConfig.BOSS_SHOCKWAVE_RADIUS, GameConfig.BOSS_SHOCKWAVE_SEC,
		GameConfig.BOSS_SHOCKWAVE_BAND, get_move_damage(GameConfig.BOSS_SLAM_DAMAGE))
	body.get_parent().add_child(wave)
	wave.global_position = pos


# --- Charge ----------------------------------------------------------------------------------

func _start_charge(target: Vector2) -> void:
	move = Move.CHARGE_WINDUP
	_move_time = GameConfig.BOSS_CHARGE_WINDUP_SEC * _windup_mult()
	var from := body.global_position
	var to_target := target - from
	_charge_dir = to_target.normalized() if to_target.length() > 1.0 else Vector2(-1.0 if look.flip_h else 1.0, 0.0)
	var walk := GameConfig.WALK_AREA
	var end := (from + _charge_dir * minf(GameConfig.BOSS_CHARGE_DISTANCE, to_target.length() + 140.0)).clamp(walk.position, walk.end)
	_charge_left = from.distance_to(end)
	_charge_hit = {}
	_face(end)
	_clear_telegraph()
	var tele := CHARGE_TELEGRAPH.new()
	tele.setup(end - from, GameConfig.BOSS_CHARGE_HIT_RADIUS, _move_time)
	body.get_parent().add_child(tele)
	tele.global_position = from
	_telegraph = tele
	# Lean back and paw the ground like a bull.
	_kill_look_tween()
	var facing := -1.0 if look.flip_h else 1.0
	_look_tween = look.create_tween().set_parallel(true)
	_look_tween.tween_property(look, "skew", -0.4 * facing, _move_time * 0.6)
	_look_tween.tween_property(look, "modulate", Color(1.6, 0.75, 0.6), _move_time)
	for i in 3:
		get_tree().create_timer(_move_time * (0.2 + i * 0.25), false).timeout.connect(func() -> void:
			if is_instance_valid(body) and move == Move.CHARGE_WINDUP:
				Fx.burst(body.get_parent(), body.global_position - _charge_dir * 20.0, &"dust", Color.WHITE, 0.9))
	Events.mayhem_cue.emit(&"charge_windup", from)


func _begin_charge() -> void:
	_clear_telegraph()
	_kill_look_tween()
	var facing := -1.0 if look.flip_h else 1.0
	look.skew = 0.25 * facing
	move = Move.CHARGE
	_move_time = 2.0  # safety
	Fx.burst(body.get_parent(), body.global_position, &"ground_dust", Color.WHITE, 0.8)
	Events.mayhem_cue.emit(&"charge", body.global_position)


func _charge_step(delta: float) -> void:
	var before := body.global_position
	body.velocity = _charge_dir * GameConfig.BOSS_CHARGE_SPEED * (GameConfig.BOSS_ENRAGE_SPEED_MULT if enraged else 1.0)
	body.move_and_slide()
	body.global_position = body.global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	var moved := body.global_position.distance_to(before)
	_charge_left -= moved
	_ghost_t -= delta
	if _ghost_t <= 0.0:
		_ghost_t = 0.03
		Fx.afterimage(look, Color(0.5, 0.6, 1.0, 0.5))
		Fx.burst(body.get_parent(), body.global_position, &"dust", Color.WHITE, 0.5)
	_charge_hits()
	var expected := body.velocity.length() * delta
	if body.get_slide_collision_count() > 0 and moved < expected * 0.35:
		_crash()
	elif _charge_left <= 0.0 or moved < expected * 0.1 or _move_time <= 0.0:
		look.skew = 0.0
		Fx.burst(body.get_parent(), body.global_position, &"ground_dust", Color.WHITE, 0.6)
		_end_move(&"charge", 0.5)


## Anyone on his side in the lane gets bowled over (once per charge).
func _charge_hits() -> void:
	var victims: Array = get_tree().get_nodes_in_group("red_helper")
	var player = body._get_player()
	if player:
		victims.append(player)
	for victim in victims:
		if _charge_hit.has(victim) or not victim.visible or not victim.has_method("take_damage"):
			continue
		if victim.has_method("is_knocked_out") and victim.is_knocked_out():
			continue
		if "current_interior" in victim and victim.current_interior != null:
			continue
		if SHOCKWAVE.ground_distance(body.global_position, victim.global_position) <= GameConfig.BOSS_CHARGE_HIT_RADIUS + 16.0:
			_charge_hit[victim] = true
			var dodged: bool = victim.has_method("is_invulnerable") and victim.is_invulnerable()
			victim.take_damage(get_move_damage(GameConfig.BOSS_CHARGE_DAMAGE), body)
			if not dodged and victim.has_method("apply_knockback"):
				victim.apply_knockback(_charge_dir * 520.0)
				Fx.shake(0.45)
				Fx.burst(body.get_parent(), victim.global_position + Vector2(0, -24), &"stars", Color.WHITE, 0.6)


## Rammed a building: BONK, dazed for a while (and your house feels it).
func _crash() -> void:
	look.skew = 0.0
	var pos := body.global_position
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i).get_collider() as Node
		while hit != null and not hit.is_in_group("red_house"):
			hit = hit.get_parent()
		if hit != null and hit.has_method("take_damage"):
			hit.take_damage(get_move_damage(GameConfig.BOSS_CHARGE_DAMAGE), body)
			break
	body.apply_knockback(-_charge_dir * 900.0)
	Fx.burst(body.get_parent(), pos + _charge_dir * 30.0 + Vector2(0, -50), &"stars", Color.WHITE, 1.2)
	Fx.burst(body.get_parent(), pos + _charge_dir * 30.0, &"debris", Color.WHITE, 1.0)
	Fx.shake(0.6)
	Fx.pop(look, 0.3)
	Fx.float_text(body.get_parent(), pos + Vector2(0, -80), "BONK!", Color(1.0, 0.9, 0.4))
	Events.mayhem_cue.emit(&"boss_dazed", pos)
	_end_move(&"charge", GameConfig.BOSS_DAZED_SEC)
	move = Move.DAZED


# --- v0.10 [RIVAL]: boss kinds, the leap and the spore barrage -----------------------------------

## True for a boss you did not meet on your first blood moon: a variant, or MEGA BLUE
## with a learned move (Neighbor._on_died bumps the "new_bosses_beaten" medal stat).
func is_new_boss() -> bool:
	return boss_kind != &"mega_blue" or not extra_moves.is_empty()


## The kind's own sheet (boss_<kind>.png), else MEGA BLUE's, else "" (the scaled neighbor).
func _find_sheet() -> String:
	var own := "res://assets/sprites/characters/hd/boss_%s.png" % boss_kind
	if ResourceLoader.exists(own):
		return own
	return SHEET_PATH if ResourceLoader.exists(SHEET_PATH) else ""


## A variant without its own sheet is a recolour of MEGA BLUE.
func _kind_tint() -> Color:
	if boss_kind == &"mega_mold" and _sheet.get_file() != "boss_mega_mold.png":
		return GameConfig.MOLD_TINT
	return Color.WHITE


func _kind_speed_mult() -> float:
	return GameConfig.MOLD_SPEED_MULT if boss_kind == &"mega_mold" else 1.0


func _kind_cooldown_mult() -> float:
	return GameConfig.MOLD_MOVE_COOLDOWN_MULT if boss_kind == &"mega_mold" else 1.0


## Tonight's learned moves; MEGA MOLD always has the barrage.
func _moves_for_kind() -> Array[StringName]:
	var moves := GameState.get_boss_extra_moves()
	if boss_kind == &"mega_mold" and not moves.has(&"barrage"):
		moves.append(&"barrage")
	return moves


## boss_kind was set after _ready (a loaded save): swap the sheet and the move set.
func _apply_kind() -> void:
	_sheet = _find_sheet()
	_has_sheet = _sheet != ""
	_setup_look()
	extra_moves = _moves_for_kind()


## A learned move that fits the distance (not the one he just did); &"" = none.
func _pick_extra(dist: float) -> StringName:
	var fits: Array[StringName] = []
	for kind in extra_moves:
		if kind == _last_move:
			continue
		if kind == &"leap" and dist >= GameConfig.BOSS_LEAP_MIN_RANGE and dist <= GameConfig.BOSS_LEAP_MAX_RANGE:
			fits.append(kind)
		elif kind == &"barrage" and dist >= GameConfig.BOSS_BARRAGE_MIN_RANGE:
			fits.append(kind)
	return fits[randi() % fits.size()] if not fits.is_empty() else &""


## You and your villagers, outdoors and on their feet.
func _red_side() -> Array:
	var list: Array = []
	var all: Array = get_tree().get_nodes_in_group("red_helper")
	var player = body._get_player()
	if player:
		all.append(player)
	for victim in all:
		if not victim.visible or not victim.has_method("take_damage"):
			continue
		if victim.has_method("is_knocked_out") and victim.is_knocked_out():
			continue
		if "current_interior" in victim and victim.current_interior != null:
			continue
		list.append(victim)
	return list


## LEAP: a ring on the ground follows `target` for the first BOSS_LEAP_LOCK_AT of the
## tell, then stays put; he jumps and lands on it.
func _start_leap(target: Node2D) -> void:
	move = Move.LEAP_WINDUP
	_move_time = GameConfig.BOSS_LEAP_WINDUP_SEC * _windup_mult()
	_leap_total = _move_time
	_leap_target = target
	var area := GameConfig.WALK_AREA
	_leap_to = target.global_position.clamp(area.position, area.end)
	_face(_leap_to)
	_clear_telegraph()
	var tele := SLAM_TELEGRAPH.new()
	tele.name = "LeapTelegraph"
	tele.setup(GameConfig.BOSS_LEAP_RADIUS, GameConfig.BOSS_LEAP_RADIUS * 1.12, _move_time + GameConfig.BOSS_LEAP_AIR_SEC)
	body.get_parent().add_child(tele)
	tele.global_position = _leap_to
	_telegraph = tele
	# Crouch low and glow: he's about to jump.
	_kill_look_tween()
	_look_tween = rig.create_tween()
	_look_tween.tween_property(rig, "position:y", 10.0, _move_time * 0.6).set_ease(Tween.EASE_OUT)
	_look_tween.parallel().tween_property(look, "modulate", Color(1.5, 0.9, 0.7), _move_time)
	Fx.burst(body.get_parent(), body.global_position, &"dust", Color.WHITE, 1.0)
	Events.sfx_cue.emit(&"boss_leap_windup", body.global_position)
	Events.mayhem_cue.emit(&"leap_windup", body.global_position)


func _leap_windup_step() -> void:
	body.velocity = Vector2.ZERO
	var tracking := _move_time > _leap_total * (1.0 - GameConfig.BOSS_LEAP_LOCK_AT)
	if tracking and is_instance_valid(_leap_target) and is_instance_valid(_telegraph):
		var area := GameConfig.WALK_AREA
		_leap_to = _leap_target.global_position.clamp(area.position, area.end)
		_telegraph.global_position = _leap_to
		_face(_leap_to)
	if _move_time <= 0.0:
		_kill_look_tween()
		move = Move.LEAP
		_move_time = GameConfig.BOSS_LEAP_AIR_SEC
		_leap_from = body.global_position
		if _feet:
			_feet.set_deferred("disabled", true)  # he flies over whatever is in the way
		Fx.burst(body.get_parent(), _leap_from, &"ground_dust", Color.WHITE, 1.0)
		Events.mayhem_cue.emit(&"boss_swipe", _leap_from)


func _leap_step() -> void:
	var k := clampf(1.0 - _move_time / GameConfig.BOSS_LEAP_AIR_SEC, 0.0, 1.0)
	body.velocity = Vector2.ZERO
	body.global_position = _leap_from.lerp(_leap_to, k)
	rig.position.y = -GameConfig.BOSS_LEAP_HEIGHT * 4.0 * k * (1.0 - k)
	if k >= 1.0:
		_land_leap()


func _land_leap() -> void:
	_clear_telegraph()
	rig.position = Vector2.ZERO
	if _feet:
		_feet.set_deferred("disabled", false)
	var pos := body.global_position
	var parent := body.get_parent()
	var damage := get_move_damage(GameConfig.BOSS_LEAP_DAMAGE)
	for victim in _red_side():
		if SHOCKWAVE.ground_distance(pos, victim.global_position) > GameConfig.BOSS_LEAP_RADIUS + 8.0:
			continue
		var dodged: bool = victim.has_method("is_invulnerable") and victim.is_invulnerable()
		victim.take_damage(damage, body)
		if not dodged and victim.has_method("apply_knockback"):
			var away: Vector2 = victim.global_position - pos
			victim.apply_knockback((away.normalized() if away.length() > 1.0 else Vector2.RIGHT) * GameConfig.BOSS_LEAP_KNOCKBACK)
	Fx.burst(parent, pos, &"ground_dust", Color.WHITE, 1.4)
	Fx.burst(parent, pos + Vector2(0, -10), &"debris", Color.WHITE, 1.0)
	Fx.ground_ring(parent, pos, GameConfig.BOSS_LEAP_RADIUS * 1.3, Color(1.0, 0.6, 0.3, 1.0), 0.3, 16.0)
	Fx.pop(look, 0.3)
	Fx.shake(0.6)
	Events.sfx_cue.emit(&"boss_leap_land", pos)
	Events.mayhem_cue.emit(&"leap", pos)
	_end_move(&"leap", GameConfig.BOSS_LEAP_RECOVER_SEC)


## BARRAGE: leans back under a "SPORE BARRAGE!" shout, then lobs BOSS_BARRAGE_BOMBS spore
## bombs: the first at `target`, the rest around it. Each bomb draws its own blast ring.
func _start_barrage(target: Node2D) -> void:
	move = Move.BARRAGE_WINDUP
	_move_time = GameConfig.BOSS_BARRAGE_WINDUP_SEC * _windup_mult()
	_barrage_target = target
	_barrage_left = GameConfig.BOSS_BARRAGE_BOMBS
	_face(target.global_position)
	_kill_look_tween()
	var facing := -1.0 if look.flip_h else 1.0
	_look_tween = look.create_tween().set_parallel(true)
	_look_tween.tween_property(look, "skew", -0.3 * facing, _move_time)
	_look_tween.tween_property(look, "modulate", Color(1.2, 1.5, 1.2), _move_time)
	var parent := body.get_parent()
	Fx.burst(parent, body.global_position + Vector2(0, -_visual_height() * 0.7), &"spores", Color(0.6, 1.0, 0.6), 1.0)
	Fx.float_text(parent, body.global_position + Vector2(0, -_visual_height() * 0.5), "SPORE BARRAGE!", Color(0.7, 1.0, 0.6))
	Events.sfx_cue.emit(&"boss_barrage_windup", body.global_position)
	Events.mayhem_cue.emit(&"barrage_windup", body.global_position)


func _barrage_step(delta: float) -> void:
	body.velocity = Vector2.ZERO
	_barrage_t -= delta
	if _barrage_t > 0.0:
		return
	_barrage_t = GameConfig.BOSS_BARRAGE_GAP_SEC
	_throw_barrage_bomb(GameConfig.BOSS_BARRAGE_BOMBS - _barrage_left)
	_barrage_left -= 1
	if _barrage_left <= 0:
		_end_move(&"barrage", GameConfig.BOSS_BARRAGE_RECOVER_SEC)


func _throw_barrage_bomb(index: int) -> void:
	var facing := -1.0 if look.flip_h else 1.0
	var land := body.global_position + Vector2(160.0 * facing, 0.0)
	if is_instance_valid(_barrage_target):
		land = _barrage_target.global_position
	if index > 0:
		var angle := TAU * float(index) / float(maxi(1, GameConfig.BOSS_BARRAGE_BOMBS - 1)) + randf_range(-0.4, 0.4)
		land += Vector2(cos(angle), sin(angle) * GameConfig.BOSS_GROUND_SQUASH) * GameConfig.BOSS_BARRAGE_SCATTER * randf_range(0.75, 1.0)
	var area := GameConfig.WALK_AREA
	land = land.clamp(area.position, area.end)
	var bomb := SPORE_BOMB.new()
	bomb.name = "BossSporeBomb"
	bomb.attacker = body
	bomb.damage = get_move_damage(GameConfig.BOSS_BARRAGE_DAMAGE)
	bomb.radius = GameConfig.BOSS_BARRAGE_RADIUS
	bomb.start = body.global_position + Vector2(40.0 * facing, 0.0)
	bomb.start_height = _visual_height() * 0.7
	body.get_parent().add_child(bomb)
	bomb.global_position = land
	_punch_pose()
	Events.sfx_cue.emit(&"boss_barrage_throw", body.global_position)
	Events.mayhem_cue.emit(&"barrage", land)


## The boss bar (Mayhem's, not ours) writes "MEGA BLUE": a variant puts its own name there
## (every frame from _process, and once more when the bar stamps "DEFEATED!").
func sync_bar_name() -> void:
	if boss_kind == &"mega_blue":
		return
	var scene := get_tree().current_scene
	var mayhem := scene.get_node_or_null("Mayhem") if scene != null else null
	var bar = mayhem.get("boss_bar") if mayhem != null else null
	var label := bar.get("_name") as Label if bar != null else null
	if label != null and label.text.contains("MEGA BLUE"):
		label.text = label.text.replace("MEGA BLUE", GameState.get_boss_name(boss_kind))


# --- Summon / enrage ---------------------------------------------------------------------------

func _start_summon() -> void:
	_forced = &""
	_pending_summons = maxi(0, _pending_summons - 1)
	move = Move.SUMMON
	_move_time = SUMMON_SEC
	_kill_look_tween()
	_look_tween = rig.create_tween()
	_look_tween.tween_property(rig, "position:y", -14.0, SUMMON_SEC * 0.6).set_ease(Tween.EASE_OUT)
	_look_tween.tween_property(rig, "position:y", 0.0, SUMMON_SEC * 0.4).set_ease(Tween.EASE_IN)
	Events.callout.emit("GET 'EM, BOYS!", &"troll")


func _summon() -> void:
	move = Move.FIGHT
	var pos := body.global_position
	var walk := GameConfig.WALK_AREA
	Fx.shake(0.4)
	Fx.burst(body.get_parent(), pos, &"ground_dust", Color.WHITE, 1.0)
	for i in GameConfig.BOSS_SUMMON_COUNT:
		var side := -1.0 if i % 2 == 0 else 1.0
		var spot := (pos + Vector2(side * (70.0 + 24.0 * (i / 2)), 18.0 + 10.0 * i)).clamp(walk.position, walk.end)
		var minion := HELPER_SCENE.instantiate() as Helper
		minion.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, spot, 20 + _summons_done * 2 + i)
		minion.summoned = true
		body.get_parent().add_child(minion)
		Fx.burst(body.get_parent(), spot + Vector2(0, -16), &"poof", Color(0.6, 0.7, 1.0), 0.8)
		Fx.burst(body.get_parent(), spot, &"debris", Color.WHITE, 0.6)
		Fx.pop(minion.sprite, 0.6)
		Events.helper_hired.emit(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION)
	Events.mayhem_cue.emit(&"summon", pos)


func _enrage() -> void:
	enraged = true
	_cooldown = minf(_cooldown, 0.6)
	var tween := rig.create_tween()
	tween.tween_property(self, "tint", ENRAGE_TINT if not _has_sheet else Color(1.3, 0.75, 0.75), 0.4)
	Fx.flash(Color(1.0, 0.15, 0.1), 0.4, 0.45)
	Fx.shake(0.6)
	Fx.pop(look, 0.35)
	Fx.burst(body.get_parent(), body.global_position + Vector2(0, -60), &"embers", Color.WHITE, 2.0)
	Events.callout.emit("MEGA MAD!!", &"epic")
	Events.mayhem_cue.emit(&"enrage", body.global_position)


func _on_own_house_attacked(_attacker: Node) -> void:
	_provoked = 8.0


func _clear_telegraph() -> void:
	if is_instance_valid(_telegraph):
		_telegraph.queue_free()
	_telegraph = null


# --- Looks ----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_instance_valid(look) or body.is_knocked_out():
		return
	rig.modulate = tint * MayhemFx.unlit(UNLIT)
	_anim_t += delta
	sync_bar_name()
	if not _has_sheet:
		_sync_fallback_frame()
		return
	var frame: int
	if _hurt_time > 0.0:
		frame = FRAME_HURT
	elif move in [Move.SWIPE_WINDUP, Move.SLAM_WINDUP, Move.CHARGE_WINDUP, Move.SUMMON,
			Move.LEAP_WINDUP, Move.LEAP, Move.BARRAGE_WINDUP]:
		frame = FRAME_WINDUP
	elif move == Move.BARRAGE or (move == Move.RECOVER and _last_move in [&"slam", &"leap"] and _move_time > 0.25):
		frame = FRAME_SLAM
	elif move == Move.CHARGE or body.velocity.length() > 12.0:
		frame = FRAME_WALK[int(_anim_t * (14.0 if move == Move.CHARGE else 8.0)) % FRAME_WALK.size()]
	else:
		frame = FRAME_IDLE[int(_anim_t * 2.5) % FRAME_IDLE.size()]
	look.frame = frame


# --- v0.10 [SAVE] mid-night saves (docs/SAVE_SYSTEM.md). Appended block: keep it last. ---

## What a save keeps of the boss besides his HP (the Neighbor stores that): his kind
## (`boss_kind`, when the brain has one), his rage and the summons he already called.
func save_data() -> Dictionary:
	var data := {"enraged": enraged, "summons_done": _summons_done, "pending_summons": _pending_summons}
	if "boss_kind" in self:
		data["kind"] = String(get("boss_kind"))
	return data


## The Neighbor calls this BEFORE he sets the saved HP, so the HP marks passed before
## the save do not call the summons or the rage a second time.
func load_data(data: Dictionary) -> void:
	_summons_done = int(data.get("summons_done", _summons_done))
	_pending_summons = int(data.get("pending_summons", 0))
	if bool(data.get("enraged", false)) and not enraged:
		enraged = true
		tint = ENRAGE_TINT if not _has_sheet else Color(1.3, 0.75, 0.75)
	if data.has("kind") and "boss_kind" in self and String(get("boss_kind")) != String(data["kind"]):
		set("boss_kind", StringName(String(data["kind"])))
