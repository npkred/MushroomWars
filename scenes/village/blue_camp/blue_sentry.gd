class_name BlueSentry
extends BlueBuilding
## v0.10 [RAID]: the defense of the neighbor's village that shoots back: the Spore Sentry
## (BlueCamp/Lv2Sentry, from blue village Lv 2), a squat turret with a spore cannon. It is
## a BlueBuilding: hurt it at night, wreck it for loot, he rebuilds it a few dawns later.
##
## At night, when you (or your co-op buddy) stand inside his village (east of
## GameConfig.RAID_SENTRY_ZONE_MIN_X) and within RAID_SENTRY_RANGE, it takes
## RAID_SENTRY_SPOT_SEC to notice you, then aims with the raiders' laser tell (cyan while
## it tracks you, red and blinking once the aim is locked for the last
## RAID_SENTRY_AIM_LOCK_SEC), fires RAID_SENTRY_BURST slow blue bullets
## (Raider.fire_blue_bullet: team BLUE, Combat.try_hit_red, dodge-roll through them) and
## cools down. Damage: GameState.get_blue_sentry_damage().
## Armed only while the Raid director is enabled (RaidRules.is_enabled: off in scripted
## runs unless its enabled_override is set), so other tests can walk past it.

enum Mode { IDLE, AIM, BURST }

const AIM_LASER := preload("res://scenes/characters/raider/fx/aim_laser.gd")
## Sound of the shot (Audio picks the gun sound by the keyword "spore" in the id).
const WEAPON_ID := &"blue_spore_sentry"
## The gun's tip in local px, with the art as rendered (the cannon points left).
const MUZZLE := Vector2(-27, -20)
const SPREAD_DEG := 4.0

var mode: Mode = Mode.IDLE
## -1 = automatic (RaidRules.is_enabled), 0 = never shoots, 1 = always armed at night (tests).
var armed_override: int = -1

var _t: float = 0.0
var _cooldown: float = 0.0
var _target: Node2D = null
var _aim_dir: Vector2 = Vector2.LEFT
var _aim_point: Vector2 = Vector2.ZERO
var _burst_left: int = 0
var _shots: int = 0
var _faces_right: bool = false
## Seconds a target has been in sight (it shoots only after RAID_SENTRY_SPOT_SEC).
var _spotted: float = 0.0
var _laser: AIM_LASER


func _ready() -> void:
	super()
	_laser = AIM_LASER.new()
	_laser.name = "AimLaser"
	add_child(_laser)
	_cooldown = 0.6


func is_aiming() -> bool:
	return mode == Mode.AIM


func get_target() -> Node2D:
	return _target if is_instance_valid(_target) else null


func get_range() -> float:
	return GameConfig.RAID_SENTRY_RANGE


## Where the gun's tip is right now (world).
func get_muzzle_position() -> Vector2:
	return global_position + Vector2(-MUZZLE.x if _faces_right else MUZZLE.x, MUZZLE.y)


func is_armed() -> bool:
	if not is_working() or not TimeManager.is_night() or GameState.is_game_over:
		return false
	if armed_override >= 0:
		return armed_override == 1
	return RaidRules.is_enabled(get_tree())


func _physics_process(delta: float) -> void:
	if not is_armed():
		if mode != Mode.IDLE:
			_stand_down(0.5)
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	match mode:
		Mode.IDLE:
			var target := _find_target()
			_spotted = _spotted + delta if target else 0.0
			if target and _cooldown <= 0.0 and _spotted >= GameConfig.RAID_SENTRY_SPOT_SEC:
				_start_aim(target)
		Mode.AIM:
			_aim(delta)
		Mode.BURST:
			_t -= delta
			if _t <= 0.0:
				_fire_one()


func _start_aim(target: Node2D) -> void:
	mode = Mode.AIM
	_target = target
	_t = GameConfig.RAID_SENTRY_AIM_SEC
	_aim_point = target.global_position
	_aim_dir = (_aim_point - global_position).normalized()
	_face(_aim_dir)
	Events.sfx_cue.emit(&"blue_sentry_aim", global_position)
	RaidRules.tip(get_tree(), "sentry", "His village shoots back! Watch the laser, roll through the blue shots, then smash it.")


func _aim(delta: float) -> void:
	_t -= delta
	var total := GameConfig.RAID_SENTRY_AIM_SEC
	var locked := _t <= GameConfig.RAID_SENTRY_AIM_LOCK_SEC
	if not locked:
		if not _target_ok(_target):
			_stand_down(0.4)
			return
		_aim_point = _target.global_position
		_aim_dir = (_aim_point - global_position).normalized()
		_face(_aim_dir)
	var length := clampf(global_position.distance_to(_aim_point), 40.0, GameConfig.RAIDER_BULLET_RANGE)
	_laser.aim(get_muzzle_position(), global_position, _aim_dir, length, 1.0 - _t / total, locked)
	if _t <= 0.0:
		_laser.clear()
		_burst_left = GameConfig.RAID_SENTRY_BURST
		_shots = 0
		_fire_one()


func _fire_one() -> void:
	_burst_left -= 1
	var dir := _aim_dir
	# The first bullet flies exactly where the laser was; the rest of a burst spreads.
	if _shots > 0:
		dir = dir.rotated(deg_to_rad(randf_range(-SPREAD_DEG, SPREAD_DEG)))
	_shots += 1
	Raider.fire_blue_bullet(self, dir, GameState.get_blue_sentry_damage(), WEAPON_ID,
		GameConfig.RAID_SENTRY_BULLET_SPEED, get_muzzle_position())
	Fx.pop(sprite, 0.07)
	if _burst_left > 0:
		mode = Mode.BURST
		_t = GameConfig.RAID_SENTRY_BURST_GAP_SEC
	else:
		mode = Mode.IDLE
		_target = null
		_cooldown = GameConfig.RAID_SENTRY_COOLDOWN * randf_range(0.9, 1.15)


func _stand_down(wait: float) -> void:
	mode = Mode.IDLE
	_target = null
	_burst_left = 0
	_cooldown = maxf(_cooldown, wait)
	if _laser:
		_laser.clear()


## Wrecked while aiming: the laser must not hang in the air.
func _wreck(attacker: Node) -> void:
	_stand_down(0.0)
	super(attacker)


## You or your co-op buddy, the closest one in range (outdoors, standing).
func _find_target() -> Node2D:
	var best: Node2D = null
	var best_d := get_range()
	for group: StringName in [&"player", &"buddy"]:
		for node in get_tree().get_nodes_in_group(group):
			var body := node as Node2D
			if not _target_ok(body):
				continue
			var d := global_position.distance_to(body.global_position)
			if d <= best_d:
				best = body
				best_d = d
	return best


func _target_ok(node: Node2D) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree() or not node.visible:
		return false
	if node.has_method("is_knocked_out") and node.call("is_knocked_out"):
		return false
	if node.get("current_interior") != null or node.global_position.x < GameConfig.RAID_SENTRY_ZONE_MIN_X:
		return false
	# It keeps aiming a little past its range, so stepping back one pixel is no escape.
	return global_position.distance_to(node.global_position) <= get_range() * 1.25


func _face(dir: Vector2) -> void:
	if absf(dir.x) < 0.05:
		return
	_faces_right = dir.x > 0.0
	_apply_facing()


func _on_art_changed() -> void:
	_apply_facing()


## The rendered sentry points its cannon left: mirror it (and its glow) to look right.
func _apply_facing() -> void:
	var flip := _faces_right and not is_wrecked()
	if sprite:
		sprite.flip_h = flip
	if glow:
		glow.flip_h = flip
