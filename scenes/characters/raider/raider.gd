class_name Raider
extends CharacterBody2D
## v0.7 (G2 Waves): a raider from the blue village. Spawned at the east edge by
## the WaveDirector (Main/Waves); one scene, four kinds (setup() before add_child):
##
##   grunt   club brawler: walks at the nearest target, winds up (red glow,
##           RAIDER_WINDUP_SEC: roll away!) and bonks it.
##   gunner  keeps its distance, aims (laser + ground reticle; the aim locks for
##           the last GUNNER_AIM_LOCK_SEC) and fires slow glowing blue bullets
##           (Bullet.spawn, team BLUE): step aside or dodge-roll through them.
##   bomber  runs at a building with a lit bomb on its back, lights the final
##           fuse (BOMBER_FUSE_SEC) and blows up: Combat.try_hit_red on your
##           side + Events.explosion. Knock it out first and its bomb drops:
##           that one blows up the blue side instead.
##   shield  slow and tough. Its shield (a StaticBody2D on the enemy layer, group
##           raider_shield) stops bullets from the front and breaks after
##           GameState.get_raider_shield_hits() blocks; melee, blasts and shots
##           from behind get through.
##
## Targets (re-picked every RETARGET_SEC, sticky): your villagers (red_helper),
## buildings (red_building, wrecked ones skipped), defenses (red_defense), the
## Town Hall (red_house) and you when you come close. Bombers only go for
## structures. Hitting a raider makes it turn on you (not bombers).
## KO: coins, Events.enemy_knocked_out(self, pos, &"raider") (the Mayhem director
## launches the ragdoll and may drop a power-up), progress_made(&"raider_ko").
## `gone` fires once when it is knocked out, blew itself up or ran home at dawn.
## CharacterLook polls velocity, _windup (club wind-up / aiming / final fuse),
## _cooldown (rises on every swing or shot) and is_knocked_out().

signal gone(raider: Node, world_position: Vector2)

enum State { ENTER, FIGHT, FLEE, DONE }

const KINDS: Array[StringName] = [&"grunt", &"gunner", &"bomber", &"shield"]
const SHEETS := {
	&"grunt": &"raider_grunt",
	&"gunner": &"raider_gunner",
	&"bomber": &"raider_bomber",
	&"shield": &"raider_shield",
}
const BROKEN_SHIELD_SHEET := &"raider_shield_broken"
const AIM_LASER := preload("res://scenes/characters/raider/fx/aim_laser.gd")
const SHOT_GLOW := preload("res://scenes/characters/raider/fx/raider_shot_glow.gd")
const BOMB_BLAST := preload("res://scenes/characters/raider/fx/bomb_blast.gd")
const DROPPED_BOMB := preload("res://scenes/characters/raider/fx/dropped_bomb.gd")
const FUSE_SPARK := preload("res://scenes/characters/raider/fx/fuse_spark.gd")

const RETARGET_SEC := 0.5
## Seconds to keep steering upward after getting blocked by a building.
const DETOUR_SEC := 0.6
## How close (px, to the footprint / attack point) to hit a structure.
const STRUCTURE_REACH := 30.0
## Raiders keep about this far apart while walking.
const SEPARATION := 28.0
const SETTLE_SEC := 1.5  # max time spent walking to its spot at a building
## Gunner's muzzle and bomber's fuse tip per sheet frame, in sheet pixels
## (2x art, frame-local; measured on tools/render_raiders.py output).
const MUZZLE_PX: Array[Vector2] = [Vector2(137, 112), Vector2(137, 112), Vector2(139, 115),
	Vector2(140, 114), Vector2(139, 115), Vector2(140, 114), Vector2(146, 98),
	Vector2(133, 82), Vector2(113, 55), Vector2(125, 84)]
const FUSE_PX: Array[Vector2] = [Vector2(47, 65), Vector2(47, 65), Vector2(61, 60),
	Vector2(61, 59), Vector2(61, 60), Vector2(61, 59), Vector2(43, 65),
	Vector2(50, 62), Vector2(30, 73), Vector2(40, 70)]
## Push of an enemy bullet hit.
const BULLET_KNOCKBACK := 120.0
## A raider that leaves stays (hidden) this long, so bullets it fired still
## have a valid shooter when they land.
const BULLET_GRACE_SEC := 1.6

## Last war cry (msec), shared so a whole wave doesn't scream at once.
static var _last_warcry_msec: int = -100000

@onready var sprite: Sprite2D = $Sprite2D
@onready var look: CharacterLook = $CharacterLook
@onready var health: HealthComponent = $HealthComponent
@onready var health_bar: ProgressBar = $HealthBar
@onready var feet: CollisionShape2D = $CollisionShape2D

var kind: StringName = &"grunt"
## Which wave of the night it belongs to (0 = none, e.g. tests).
var wave: int = 0
var state: State = State.ENTER
var speed: float = 150.0
var damage: int = 6
## Direction and push of the hit that knocked it out (the KO launch uses them).
var ko_direction: Vector2 = Vector2.RIGHT
var ko_power: float = 0.0

var _target: Node2D = null
var _target_is_structure: bool = false
var _retarget: float = 0.0
## Where around a target it likes to stand (spreads a crowd out).
var _slot: Vector2 = Vector2.ZERO
var _cooldown: float = 0.0
var _windup: float = 0.0
var _windup_target: Node2D = null
var _glow_tween: Tween
var _aim_dir: Vector2 = Vector2.LEFT
var _aim_point: Vector2 = Vector2.ZERO
var _burst_left: int = 0
var _burst_index: int = 0
var _burst_t: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _detour: float = 0.0
var _settle: float = 0.0
var _detour_dir: Vector2 = Vector2.UP
var _hit_dir: Vector2 = Vector2.ZERO
var _hit_power: float = 0.0
var _knocked_out: bool = false
var _gone_sent: bool = false
var _last_attacker: Node = null
## Who hit this raider last (Medals asks it for the "defense_kos" credit).
var last_attacker: Node:
	get:
		return _last_attacker if is_instance_valid(_last_attacker) else null
var _flee_left: float = 0.0
var _fuse_t: float = 0.0
var _shield_hits_left: int = 0
var _shield_root: Node2D = null
var _shield_body: StaticBody2D = null
var _blocks: int = 0
var _laser: AIM_LASER = null
var _spark: FUSE_SPARK = null
## v0.10 [RAID]: a job before the raid (FieldRaidJob: stomp plants); its tick() runs instead.
var field_job: RefCounted = null


## Call before add_child(): which raider, and which wave it belongs to.
func setup(p_kind: StringName, p_wave: int = 0) -> void:
	kind = p_kind if SHEETS.has(p_kind) else &"grunt"
	wave = p_wave


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("raider")
	look.display_scale = float(GameConfig.RAIDER_DISPLAY_SCALE.get(kind, 0.8))
	look.set_character(SHEETS[kind])
	var size := look.display_scale / 0.8
	health_bar.offset_top = -64.0 * size
	health_bar.offset_bottom = health_bar.offset_top + 5.0
	speed = float(GameConfig.RAIDER_SPEED.get(kind, 150.0)) * randf_range(0.93, 1.07)
	damage = GameState.get_raider_damage(kind)
	health.died.connect(_on_died)
	health.health_changed.connect(_on_health_changed)
	health.setup(GameState.get_raider_max_hp(kind))
	_slot = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	_cooldown = randf_range(0.2, 0.6)
	# Outside the walkable area while running in: nothing blocks it yet.
	if not GameConfig.WALK_AREA.has_point(global_position):
		collision_mask = 0
	else:
		state = State.FIGHT
	match kind:
		&"gunner":
			_laser = AIM_LASER.new()
			_laser.name = "AimLaser"
			add_child(_laser)
		&"bomber":
			_spark = FUSE_SPARK.new()
			_spark.name = "FuseSpark"
			add_child(_spark)
		&"shield":
			_make_shield()
	Events.day_started.connect(_on_day_started)
	if TimeManager.is_day():
		flee.call_deferred()


func is_knocked_out() -> bool:
	return _knocked_out


## True while it is aiming its gun (gunners): the laser tell is showing.
func is_aiming() -> bool:
	return kind == &"gunner" and _windup > 0.0


## True while the bomber's final fuse burns.
func is_fuse_lit() -> bool:
	return kind == &"bomber" and _windup > 0.0


func has_shield() -> bool:
	return _shield_body != null


func get_target() -> Node2D:
	return _target if is_instance_valid(_target) else null


func _physics_process(delta: float) -> void:
	if _knocked_out or GameState.is_game_over:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	_update_attachments()
	if state == State.FLEE:
		_flee(delta)
		return
	if _knockback.length() > 10.0:
		velocity = _knockback
		move_and_slide()
		_clamp()
		_knockback = _knockback.lerp(Vector2.ZERO, minf(1.0, GameConfig.KNOCKBACK_DECAY * delta))
		if is_fuse_lit():
			_tick_fuse(delta)  # the fuse keeps burning while it flies
		return
	_knockback = Vector2.ZERO
	if field_job != null and field_job.tick(delta):  # v0.10 [RAID]
		return
	_retarget -= delta
	if _retarget <= 0.0 or not _target_ok(_target):
		_retarget = RETARGET_SEC
		_choose_target()
	match kind:
		&"gunner":
			_gunner(delta)
		&"bomber":
			_bomber(delta)
		_:
			_brawler(delta)


# --- Behaviours ----------------------------------------------------------------

func _brawler(delta: float) -> void:
	if _windup > 0.0:
		_windup -= delta
		velocity = Vector2.ZERO
		if _windup <= 0.0:
			_release_swing()
		return
	if _target == null:
		velocity = Vector2.ZERO
		return
	if state == State.FIGHT and _reach(_target) <= _melee_reach(_target):
		# At a building: first walk along its front to this raider's own spot
		# (a wave lines up along the Town Hall instead of piling on a corner).
		if _target_is_structure and _settle < SETTLE_SEC and global_position.distance_to(_approach_point()) > 12.0:
			_settle += delta
			_move_to(_approach_point(), speed)
			return
		_shuffle_apart()
		_face(_target_point(_target))
		if _cooldown <= 0.0:
			_start_windup()
	else:
		_move_to(_approach_point(), speed)


func _gunner(delta: float) -> void:
	if _burst_left > 0:
		velocity = Vector2.ZERO
		_burst_t -= delta
		if _burst_t <= 0.0:
			_fire_one()
		return
	if _windup > 0.0:
		velocity = Vector2.ZERO
		_windup -= delta
		var locked := _windup <= GameConfig.GUNNER_AIM_LOCK_SEC
		if not locked and _target_ok(_windup_target):
			_aim_point = _target_point(_windup_target)
			_aim_dir = (_aim_point - global_position).normalized()
		_face(global_position + _aim_dir)
		var length := clampf(global_position.distance_to(_aim_point), 40.0, GameConfig.RAIDER_BULLET_RANGE)
		var progress := 1.0 - _windup / GameConfig.GUNNER_AIM_SEC
		_laser.aim(to_global(muzzle_position()), global_position, _aim_dir, length, progress, locked)
		if _windup <= 0.0:
			_laser.clear()
			_burst_left = GameState.get_gunner_burst()
			_burst_index = 0
			_fire_one()
		return
	if _target == null:
		velocity = Vector2.ZERO
		return
	var reach := _reach(_target)
	if state == State.ENTER or reach > GameConfig.GUNNER_RANGE:
		_move_to(_target_point(_target), speed)
	elif reach < GameConfig.GUNNER_MIN_RANGE and not _target_is_structure and _cooldown > 0.0:
		# Too close: back off while the gun cools down.
		var away := (global_position - _target.global_position).normalized()
		_move_to(global_position + away * 40.0 + Vector2(0.0, _slot.y * 20.0), speed * 0.7)
		_face(_target.global_position)
	else:
		velocity = Vector2.ZERO
		_face(_target.global_position)
		if _cooldown <= 0.0:
			_start_aim()


func _bomber(delta: float) -> void:
	if _windup > 0.0:
		velocity = Vector2.ZERO
		_tick_fuse(delta)
		return
	if _target == null:
		velocity = Vector2.ZERO
		return
	if state == State.FIGHT and _reach(_target) <= _melee_reach(_target) + 4.0:
		_light_fuse()
	else:
		_move_to(_approach_point(), speed)


# --- Melee ---------------------------------------------------------------------

## Leans back and glows red for RAIDER_WINDUP_SEC, then swings.
func _start_windup() -> void:
	_windup = GameConfig.RAIDER_WINDUP_SEC
	_windup_target = _target
	if _glow_tween:
		_glow_tween.kill()
	_glow_tween = create_tween()
	_glow_tween.tween_property(sprite, "modulate", Color(1.6, 0.75, 0.6), _windup)
	if not _target_is_structure:
		_warcry()


func _release_swing() -> void:
	_windup = 0.0
	_cooldown = GameConfig.RAIDER_ATTACK_COOLDOWN * randf_range(0.9, 1.2)
	_reset_glow()
	Fx.pop(sprite, 0.15)
	var target := _windup_target
	_windup_target = null
	if _target_ok(target) and _reach(target) <= _melee_reach(target) * GameConfig.WINDUP_REACH_MULT:
		Combat.try_hit_red(target, damage, self, global_position, 200.0)


func _cancel_windup() -> void:
	if _windup <= 0.0 or kind == &"bomber":
		return
	_windup = 0.0
	_windup_target = null
	_reset_glow()
	if _laser:
		_laser.clear()
	_cooldown = maxf(_cooldown, 0.6)
	Fx.float_text(get_parent(), global_position, "INTERRUPTED!", Color(1, 0.85, 0.4))


func _reset_glow() -> void:
	if _glow_tween:
		_glow_tween.kill()
		_glow_tween = null
	sprite.modulate = Color.WHITE
	sprite.position.x = 0.0


# --- Gun -----------------------------------------------------------------------

func _start_aim() -> void:
	_windup = GameConfig.GUNNER_AIM_SEC
	_windup_target = _target
	_aim_point = _target_point(_target)
	_aim_dir = (_aim_point - global_position).normalized()
	if not _target_is_structure:
		_warcry()


func _fire_one() -> void:
	_burst_left -= 1
	var dir := _aim_dir
	# The first bullet flies exactly where the laser was; the rest of a burst spreads.
	if _burst_index > 0:
		dir = dir.rotated(deg_to_rad(randf_range(-GameConfig.GUNNER_SPREAD_DEG, GameConfig.GUNNER_SPREAD_DEG)))
	_burst_index += 1
	_burst_t = GameConfig.GUNNER_BURST_GAP_SEC
	if _burst_index == 1:
		_cooldown = GameConfig.GUNNER_COOLDOWN * randf_range(0.9, 1.25)
	else:
		look.force_pose(CharacterLook.Pose.STRIKE, 0.14)
	fire_blue_bullet(self, dir, damage, &"raider_gun", GameConfig.RAIDER_BULLET_SPEED, to_global(muzzle_position()))
	Fx.pop(sprite, 0.1)


## Fires one slow glowing blue enemy bullet from `shooter`'s feet (raider
## gunners and the neighbor's gun). `muzzle` = where the flash goes (world).
static func fire_blue_bullet(shooter: Node2D, dir: Vector2, dmg: int, weapon_id: StringName, bullet_speed: float, muzzle: Vector2) -> Node2D:
	var parent := shooter.get_parent()
	var opts := {
		"speed": bullet_speed,
		"range": GameConfig.RAIDER_BULLET_RANGE,
		"kind": &"bullet",
		"weapon_id": weapon_id,
		"knockback": BULLET_KNOCKBACK,
	}
	var bullet := Bullet.spawn(parent, shooter, shooter.global_position + dir * 6.0, dir, dmg, GameConfig.Team.BLUE, opts)
	var glow := SHOT_GLOW.new()
	glow.name = "ShotGlow"
	bullet.add_child(glow)
	Events.gun_fired.emit(weapon_id, muzzle, GameConfig.Team.BLUE)
	MayhemFx.impact_flash(parent, muzzle, 46.0, Color(0.45, 0.8, 1.0), 0.14)
	return bullet


## Where the gun's muzzle is right now (local), from the current sheet frame.
func muzzle_position() -> Vector2:
	return _sheet_point(MUZZLE_PX[clampi(look.get_frame_index(), 0, MUZZLE_PX.size() - 1)])


# --- Bomb ----------------------------------------------------------------------

func _light_fuse() -> void:
	_windup = GameConfig.BOMBER_FUSE_SEC
	_fuse_t = 0.0
	Events.sfx_cue.emit(&"bomber_fuse", global_position)
	_warcry(true)


func _tick_fuse(delta: float) -> void:
	_windup -= delta
	_fuse_t += delta
	var k := clampf(1.0 - _windup / GameConfig.BOMBER_FUSE_SEC, 0.0, 1.0)
	var blink := fmod(_fuse_t * lerpf(5.0, 16.0, k), 1.0) < 0.5
	sprite.modulate = Color(1.9, 0.75, 0.45) if blink else Color(1.15, 1.0, 0.95)
	sprite.position.x = sin(_fuse_t * 70.0) * 1.6 * k
	if _windup <= 0.0:
		_explode()


## The bomber blows itself up: hurts your side, no KO, no coins.
func _explode() -> void:
	if _knocked_out:
		return
	_knocked_out = true
	state = State.DONE
	var at := global_position
	var world := get_parent()
	var radius := GameConfig.BOMBER_BLAST_RADIUS
	_reset_glow()
	visible = false
	feet.set_deferred("disabled", true)
	remove_from_group("enemy")
	remove_from_group("raider")
	GunWorldFx.own_blast(at)  # BOMB_BLAST below is the look
	Events.explosion.emit(at, radius, GameConfig.Team.BLUE)
	blast_red_side(get_tree(), at, radius, damage, self)
	var fx := BOMB_BLAST.new()
	fx.radius = radius
	world.add_child(fx)
	fx.global_position = at
	_emit_gone()
	queue_free()


## Damages your side around `at`: structures by their footprint (full damage),
## characters (you, villagers) by distance (x BOMBER_CHARACTER_DAMAGE_MULT),
## pushed away from the centre. Returns how many got hit.
static func blast_red_side(tree: SceneTree, at: Vector2, radius: float, dmg: int, attacker: Node) -> int:
	var done := {}
	var hits := 0
	for group in Combat.RED_GROUPS:
		for node in tree.get_nodes_in_group(group):
			var body := node as Node2D
			if body == null or done.has(body) or not body.visible:
				continue
			done[body] = true
			var structure := not (body is CharacterBody2D)
			var d := structure_distance(body, at) if structure else at.distance_to(body.global_position)
			if d > radius:
				continue
			var amount := dmg if structure else maxi(1, roundi(dmg * GameConfig.BOMBER_CHARACTER_DAMAGE_MULT))
			var push := GameConfig.BOMBER_BLAST_KNOCKBACK * lerpf(1.0, 0.55, clampf(d / radius, 0.0, 1.0))
			if Combat.try_hit_red(body, amount, attacker, at, push):
				hits += 1
	return hits


func _drop_bomb(at: Vector2) -> void:
	var bomb := DROPPED_BOMB.new()
	bomb.name = "DroppedBomb"
	bomb.attacker = _last_attacker if is_instance_valid(_last_attacker) else null
	bomb.damage = GameState.get_dropped_bomb_damage()
	bomb.kick = ko_direction * 90.0
	get_parent().add_child(bomb)
	bomb.global_position = at


# --- Shield --------------------------------------------------------------------

func _make_shield() -> void:
	_shield_hits_left = GameState.get_raider_shield_hits()
	# A plain Node2D in between, so Combat.target_of() doesn't pass shield hits
	# on to the raider: bullets see a solid, unhittable thing and stop.
	_shield_root = Node2D.new()
	_shield_root.name = "Shield"
	add_child(_shield_root)
	_shield_body = StaticBody2D.new()
	_shield_body.name = "ShieldBody"
	_shield_body.collision_layer = 4
	_shield_body.collision_mask = 0
	_shield_body.add_to_group("raider_shield")
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(8, 42)
	shape.shape = rect
	shape.position = Vector2(0, -6)
	_shield_body.add_child(shape)
	_shield_root.add_child(_shield_body)
	Events.bullet_impact.connect(_on_bullet_impact)
	_update_shield_side()


func _update_shield_side() -> void:
	if _shield_body:
		_shield_body.position = Vector2(17.0 * _facing(), 0.0)


## Bullets stopped by the shield report a "wood" impact right at it.
func _on_bullet_impact(at: Vector2, surface: StringName) -> void:
	if _shield_body == null or _knocked_out or surface != &"wood":
		return
	if at.distance_to(_shield_body.global_position + Vector2(0, -6)) > 26.0:
		return
	_shield_hits_left -= 1
	_blocks += 1
	var spark_at := at + Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT)
	Fx.burst(get_parent(), spark_at, &"hit", Color(0.75, 0.9, 1.0), 0.5)
	MayhemFx.impact_flash(get_parent(), spark_at, 44.0, Color(1.0, 0.95, 0.75), 0.12)
	Fx.pop(sprite, 0.06)
	if _shield_hits_left <= 0:
		_break_shield()
	elif _blocks % 4 == 1 and _shield_hits_left > 3:  # (no overlap with SHIELD BROKEN!)
		Fx.float_text(get_parent(), global_position + Vector2(_facing() * 14.0, -6.0), "BLOCKED!", Color(0.75, 0.9, 1.0))


func _break_shield() -> void:
	var at := _shield_body.global_position + Vector2(0, -24)
	_shield_root.queue_free()
	_shield_root = null
	_shield_body = null
	look.set_character(BROKEN_SHIELD_SHEET)
	Fx.burst(get_parent(), at, &"wood", Color.WHITE, 1.4)
	Fx.burst(get_parent(), at, &"debris", Color.WHITE, 0.8)
	Fx.float_text(get_parent(), global_position + Vector2(0, -10), "SHIELD BROKEN!", Color(1, 0.85, 0.4))
	Fx.shake(0.2)
	speed *= 1.2


# --- Damage --------------------------------------------------------------------

func take_damage(amount: int, attacker: Node = null) -> void:
	if _knocked_out or state == State.DONE:
		return
	if _hit_dir == Vector2.ZERO and attacker is Node2D:
		_hit_dir = (global_position - (attacker as Node2D).global_position).normalized()
		_hit_power = GameConfig.KNOCKBACK
	if is_instance_valid(attacker):
		_last_attacker = attacker
	health.take_damage(amount)
	Fx.hit_flash(sprite)
	_hit_dir = Vector2.ZERO
	_hit_power = 0.0
	# Hit by you or a guard: turn on them (bombers keep running at their building).
	if not _knocked_out and kind != &"bomber" and _windup <= 0.0 and _burst_left <= 0 \
			and attacker is CharacterBody2D and attacker != _target \
			and (attacker.is_in_group("player") or attacker.is_in_group("red_helper")):
		_set_target(attacker as Node2D)
		_retarget = 1.5


## Combat calls this just before take_damage(): which way the hit pushes, how hard.
func note_hit(direction: Vector2, power: float) -> void:
	_hit_dir = direction
	_hit_power = power


func apply_knockback(push: Vector2) -> void:
	if _knocked_out or state == State.FLEE:
		return
	_knockback += push * (0.55 if kind == &"shield" else 1.0)
	if push.length() >= GameConfig.CRIT_KNOCKBACK * 0.9:
		_cancel_windup()


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_bar.visible = current < maximum and current > 0


func _on_died() -> void:
	_knocked_out = true
	state = State.DONE
	ko_direction = _hit_dir if _hit_dir != Vector2.ZERO else Vector2.RIGHT.rotated(randf_range(-PI, PI))
	ko_power = _hit_power
	_windup = 0.0
	_burst_left = 0
	_knockback = Vector2.ZERO
	_reset_glow()
	if _laser:
		_laser.clear()
	var at := global_position
	var world := get_parent()
	var reward := GameState.get_raider_ko_reward(kind)
	GameState.add_coins(reward)
	Events.enemy_knocked_out.emit(self, at, &"raider")
	Events.coin_burst.emit(at + Vector2(0, -20), reward)
	Events.progress_made.emit(&"raider_ko", 1)
	Fx.burst(world, at + Vector2(0, -20), &"poof", Color.WHITE, 0.7)
	if kind == &"bomber":
		_drop_bomb(at)
	visible = false
	feet.set_deferred("disabled", true)
	if _shield_root:
		_shield_root.queue_free()
		_shield_root = null
		_shield_body = null
	remove_from_group("enemy")
	remove_from_group("raider")
	_emit_gone()
	await Fx.node_timer(self, 2.0)
	queue_free()


func _emit_gone() -> void:
	if _gone_sent:
		return
	_gone_sent = true
	gone.emit(self, global_position)


# --- Dawn: run home -------------------------------------------------------------

## Stops fighting and runs back east, then vanishes (dawn, or the director says so).
func flee() -> void:
	if _knocked_out or state == State.FLEE or state == State.DONE:
		return
	state = State.FLEE
	_windup = 0.0
	_windup_target = null
	_burst_left = 0
	_reset_glow()
	if _laser:
		_laser.clear()
	collision_mask = 0
	remove_from_group("enemy")
	_flee_left = 4.0


func _flee(delta: float) -> void:
	_flee_left -= delta
	velocity = Vector2(speed * 1.25, 0.0)
	_face(global_position + Vector2.RIGHT)
	move_and_slide()
	if global_position.x >= GameConfig.RAIDER_SPAWN_X or _flee_left <= 0.0:
		vanish()


## Leaves the world (poof) without a KO: no coins, no events but `gone`.
## Freed a moment later, so its bullets still in the air keep a valid shooter.
func vanish() -> void:
	if state == State.DONE:
		return
	if visible and is_inside_tree():
		Fx.burst(get_parent(), global_position + Vector2(0, -20), &"poof", Color(0.7, 0.8, 1.0), 0.7)
	state = State.DONE
	_knocked_out = true
	visible = false
	collision_layer = 0
	collision_mask = 0
	if _laser:
		_laser.clear()
	if _shield_root:
		_shield_root.queue_free()
		_shield_root = null
		_shield_body = null
	remove_from_group("enemy")
	remove_from_group("raider")
	_emit_gone()
	await Fx.node_timer(self, BULLET_GRACE_SEC)
	queue_free()


func _on_day_started(_day: int) -> void:
	flee()


# --- Targets -------------------------------------------------------------------

func _choose_target() -> void:
	var best: Node2D = null
	var best_score := INF
	var me := global_position
	if kind != &"bomber":
		var aggro := GameConfig.GUNNER_AGGRO_RANGE if kind == &"gunner" else GameConfig.RAIDER_AGGRO_RANGE
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if _target_ok(player):
			var d := me.distance_to(player.global_position)
			if d <= aggro:
				best = player
				best_score = _sticky(player, d * 0.35)  # close = he is THE target
		for node in get_tree().get_nodes_in_group("red_helper"):
			var helper := node as Node2D
			if _target_ok(helper):
				var s := _sticky(helper, me.distance_to(helper.global_position) * 0.85 + 30.0)
				if s < best_score:
					best = helper
					best_score = s
	for group: StringName in [&"red_defense", &"red_building", &"red_house"]:
		var weight := 1.15 if group == &"red_house" else (0.9 if group == &"red_defense" else 1.0)
		if kind == &"bomber" and group != &"red_house":
			weight *= 0.8
		for node in get_tree().get_nodes_in_group(group):
			var structure := node as Node2D
			if _target_ok(structure):
				var s := _sticky(structure, structure_distance(structure, me) * weight)
				if s < best_score:
					best = structure
					best_score = s
	_set_target(best)


func _sticky(node: Node2D, score: float) -> float:
	return score * 0.75 if node == _target else score


func _set_target(node: Node2D) -> void:
	if node == _target:
		return
	_target = node
	_target_is_structure = node != null and not (node is CharacterBody2D)
	_settle = 0.0
	if node != null and node.is_in_group("player") and state == State.FIGHT:
		_warcry()


## Still worth attacking? (alive, visible, outdoors, not wrecked)
func _target_ok(node: Node2D) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree() or not node.visible:
		return false
	if node.has_method("is_knocked_out") and node.call("is_knocked_out"):
		return false
	if node.has_method("is_asleep") and node.call("is_asleep"):
		return false
	if node.has_method("is_wrecked") and node.call("is_wrecked"):
		return false
	if node.has_method("is_destroyed") and node.call("is_destroyed"):
		return false
	if node.is_in_group("player") and node.get("current_interior") != null:
		return false
	if node.is_in_group("red_building") and node.has_method("get_building") and node.call("get_building") == null:
		return false
	return node.has_method("take_damage")


## Distance from this raider to `node` as far as hitting it goes.
func _reach(node: Node2D) -> float:
	if node == null:
		return INF
	if node is CharacterBody2D:
		return global_position.distance_to(node.global_position)
	return structure_distance(node, global_position)


func _melee_reach(node: Node2D) -> float:
	return GameConfig.RAIDER_MELEE_RANGE if node is CharacterBody2D else STRUCTURE_REACH


## The point to shoot at / face: a character's feet, else the nearest point
## just inside a structure's footprint (so a bullet aimed there hits it).
func _target_point(node: Node2D) -> Vector2:
	if node is CharacterBody2D:
		return node.global_position
	var r := footprint_of(node).grow(-4.0)
	return Vector2(clampf(global_position.x, r.position.x, r.end.x), clampf(global_position.y, r.position.y, r.end.y))


## Where to walk to hit the current target. Characters: beside them, spread
## out by _slot. Structures: a spot along the front of the footprint (in front
## of the art so the raider stays visible), spread out by _slot so a wave
## lines up along the Town Hall instead of piling onto one corner.
func _approach_point() -> Vector2:
	if _target == null:
		return global_position
	if _target is CharacterBody2D:
		var side := signf(global_position.x - _target.global_position.x)
		if side == 0.0:
			side = 1.0
		return _target.global_position + Vector2(side * (20.0 + absf(_slot.x) * 16.0), _slot.y * 18.0)
	var r := footprint_of(_target)
	var x := r.position.x + r.size.x * (0.5 + _slot.x * 0.55)
	var y := maxf(r.end.y + 10.0, _target.global_position.y + 6.0) + absf(_slot.y) * 4.0
	return Vector2(x, minf(y, r.end.y + STRUCTURE_REACH - 4.0))


## A structure's solid footprint in world space (its StaticBody2D rectangle),
## else a small box at its feet.
static func footprint_of(node: Node2D) -> Rect2:
	var bodies: Array[Node] = []
	if node is StaticBody2D:
		bodies.append(node)
	for child in node.get_children():
		if child is StaticBody2D:
			bodies.append(child)
	for body: Node in bodies:
		for child in body.get_children():
			var shape_node := child as CollisionShape2D
			if shape_node and not shape_node.disabled and shape_node.shape is RectangleShape2D:
				var size := (shape_node.shape as RectangleShape2D).size * shape_node.global_scale.abs()
				return Rect2(shape_node.global_position - size * 0.5, size)
	return Rect2(node.global_position - Vector2(22, 16), Vector2(44, 20))


## Distance from `point` to a structure's footprint (0 inside it).
static func structure_distance(node: Node2D, point: Vector2) -> float:
	var r := footprint_of(node)
	var closest := Vector2(clampf(point.x, r.position.x, r.end.x), clampf(point.y, r.position.y, r.end.y))
	return point.distance_to(closest)


# --- Movement & looks ------------------------------------------------------------

## Moves toward `target`. Returns true once within stop_distance.
func _move_to(target: Vector2, move_speed: float, stop_distance: float = 6.0) -> bool:
	var to_target := target - global_position
	if to_target.length() <= stop_distance:
		velocity = Vector2.ZERO
		return true
	var dt := get_physics_process_delta_time()
	var dir := to_target.normalized()
	if _detour > 0.0:
		_detour -= dt
		dir = (dir + _detour_dir * 1.5).normalized()
	dir = (dir + _separation() * 0.9).normalized()
	velocity = dir * move_speed
	if absf(velocity.x) > 1.0:
		_face(global_position + velocity)
	var before := global_position
	move_and_slide()
	if get_slide_collision_count() > 0 and global_position.distance_to(before) < move_speed * dt * 0.5:
		# Walk along whatever blocks us, on the side that leads to the target.
		var tangent := get_slide_collision(0).get_normal().orthogonal()
		_detour_dir = tangent if tangent.dot(to_target) >= 0.0 else -tangent
		_detour = DETOUR_SEC
	if state == State.ENTER:
		if GameConfig.WALK_AREA.has_point(global_position):
			state = State.FIGHT
			collision_mask = 9
			if randf() < 0.5:
				_warcry()
	else:
		_clamp()
	return false


## In reach and waiting for the cooldown: drift gently away from raiders
## standing on top of this one (they spread around the target).
func _shuffle_apart() -> void:
	var push := _separation()
	if push.length() < 0.25:
		velocity = Vector2.ZERO
		return
	velocity = push.limit_length(1.0) * 60.0
	move_and_slide()
	_clamp()


## Push away from raiders that are too close (no blob of raiders).
func _separation() -> Vector2:
	var push := Vector2.ZERO
	for node in get_tree().get_nodes_in_group("raider"):
		if node == self:
			continue
		var away := global_position - (node as Node2D).global_position
		var d := away.length()
		if d < SEPARATION and d > 0.01:
			push += away / d * (SEPARATION - d) / SEPARATION
	return push


func _clamp() -> void:
	if state != State.ENTER:
		global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)


func _face(point: Vector2) -> void:
	var dx := point.x - global_position.x
	if absf(dx) > 2.0:
		sprite.flip_h = dx < 0.0
		_update_shield_side()


func _facing() -> float:
	return -1.0 if sprite.flip_h else 1.0


## A sheet pixel (frame-local, 2x art) -> this node's local space, following
## the sprite's flip, bob, lean and scale.
func _sheet_point(px: Vector2) -> Vector2:
	var local := px - CharacterLook.ANCHOR
	if sprite.flip_h:
		local.x = -local.x
	return sprite.position + (local * sprite.scale).rotated(sprite.rotation)


## Keeps the fuse spark on the bomb and the shield in front.
func _update_attachments() -> void:
	if _spark:
		var frame := clampi(look.get_frame_index(), 0, FUSE_PX.size() - 1)
		_spark.position = _sheet_point(FUSE_PX[frame])
		_spark.intensity = 2.4 if is_fuse_lit() else 1.0


func _warcry(force: bool = false) -> void:
	var now := Time.get_ticks_msec()
	if not force and now - _last_warcry_msec < 1400:
		return
	_last_warcry_msec = now
	Events.sfx_cue.emit(&"raider_warcry", global_position)
