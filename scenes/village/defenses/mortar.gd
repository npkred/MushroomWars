class_name PuffballMortar
extends DefenseBase
## v0.7 [V2 DEFENSES]: the Puffball Mortar. Slow and strong against groups: the
## tube turns toward a raider (16 pre-rendered frames), leads its run and lobs a
## shell (MortarShell) in a high arc; a red marker shows where it will land and
## the blast (DefenseBase.explode) hurts and throws back everything around it.
## It can't hit what is too close (min_range). Lv 3 has twin tubes: two shells,
## the second one a little to the side.
## Stats: GameConfig.DEFENSE_STATS.mortar (range, min_range, damage, radius, ...).

const REST_AZIMUTH := PI * 0.3
## The twin tube fires this much later (s).
const SECOND_SHELL_DELAY := 0.22

@onready var tube: Sprite2D = $Tube

var azimuth: float = REST_AZIMUTH
var target: Node2D = null
## Shells launched (tests read this).
var shells_fired: int = 0

var _reload: float = 0.0
var _retarget: float = 0.0
var _kick: float = 0.0
var _muzzle_height: Array[float] = []


func _apply_level() -> void:
	tube.texture = load(DefenseArt.DIR + "mortar_tube_l%d.png" % level) as Texture2D
	tube.hframes = DefenseArt.MORTAR_FRAMES
	tube.centered = false
	tube.offset = DefenseArt.TUBE_SHEET[level][1]
	tube.scale = Vector2(0.5, 0.5)
	tube.set_meta(&"base_scale", tube.scale)
	_muzzle_height.clear()
	for barrel: Array in DefenseArt.TUBE_MUZZLES[level]:
		var sum := 0.0
		for p: Vector2 in barrel:
			sum += p.y
		_muzzle_height.append(-sum / barrel.size())
	ring_radius = stat(&"range")
	ring_min_radius = stat(&"min_range")
	_update_tube()


func smoke_point() -> Vector2:
	return Vector2(0, -45)


func _physics_process(delta: float) -> void:
	if site == null:
		return
	_reload = maxf(0.0, _reload - delta)
	_kick = move_toward(_kick, 0.0, delta * 5.0)
	if not is_active():
		target = null
		if not is_wrecked():
			azimuth = rotate_toward(azimuth, REST_AZIMUTH, delta * 1.0)
		_update_tube()
		return
	var max_range := stat(&"range")
	var min_range := stat(&"min_range")
	_retarget -= delta
	if target != null and (not is_instance_valid(target) or not _target_ok(target, min_range, max_range)):
		target = null
	if target == null and _retarget <= 0.0:
		_retarget = 0.2
		target = find_target(max_range, min_range)
	if target != null:
		var landing := _landing_point(target, min_range, max_range)
		var want := _azimuth_to(landing)
		azimuth = rotate_toward(azimuth, want, stat(&"turn_speed") * delta)
		if _reload <= 0.0 and absf(angle_difference(azimuth, want)) < 0.2:
			_fire(landing)
			_reload = stat(&"reload")
	_update_tube()


func _target_ok(body: Node2D, min_range: float, max_range: float) -> bool:
	if not is_valid_target(body):
		return false
	var dist := ground_dist(global_position, body.global_position)
	return dist <= max_range * 1.05 and dist >= min_range * 0.9


## Where the shell should land to meet `body` (its run led by the flight time), kept in range.
func _landing_point(body: Node2D, min_range: float, max_range: float) -> Vector2:
	var landing := predict(body, stat(&"flight_sec"))
	var dist := ground_dist(global_position, landing)
	if dist > max_range:
		landing = global_position + (landing - global_position) * (max_range / dist)
	elif dist < min_range:
		landing = body.global_position
	return landing


func _azimuth_to(point: Vector2) -> float:
	var d := point - global_position
	return atan2(d.y / DefenseArt.TILT_SIN, d.x)


func _frame() -> int:
	return posmod(roundi(azimuth / TAU * DefenseArt.MORTAR_FRAMES), DefenseArt.MORTAR_FRAMES)


func _update_tube() -> void:
	tube.frame = _frame()
	# Recoil: the tube squats down and springs back.
	var squat := _kick * _kick
	tube.scale = Vector2(0.5 * (1.0 + 0.05 * squat), 0.5 * (1.0 - 0.1 * squat))
	tube.position = Vector2(0, 3) if is_wrecked() else Vector2.ZERO


func _fire(landing: Vector2) -> void:
	_launch(0, landing)
	if int(stat(&"shells")) > 1 and DefenseArt.TUBE_MUZZLES[level].size() > 1:
		# The twin tube: a moment later, a bit to the side (ground perpendicular).
		var d := landing - global_position
		var side := Vector2(-d.y, d.x * GameConfig.DEFENSE_GROUND_SQUASH * GameConfig.DEFENSE_GROUND_SQUASH).normalized()
		_launch_later(1, landing + side * stat(&"radius") * 0.6, SECOND_SHELL_DELAY)


func _launch_later(barrel: int, landing: Vector2, delay: float) -> void:
	await Fx.node_timer(self, delay)
	if is_active():
		_launch(barrel, landing)


func _launch(barrel: int, landing: Vector2) -> void:
	var muzzle: Vector2 = DefenseArt.TUBE_MUZZLES[level][barrel][_frame()]
	var at := global_position + muzzle
	var parent := fx_parent()
	MortarShell.launch(parent, self, at, _muzzle_height[barrel], landing, {
		"damage": roundi(stat(&"damage")), "radius": stat(&"radius"),
		"knockback": stat(&"knockback"), "flight": stat(&"flight_sec"),
	})
	shells_fired += 1
	_kick = 1.0
	Fx.burst(parent, at, &"poof", Color(0.7, 0.68, 0.65), 0.28)
	Fx.burst(parent, at, &"embers", Color.WHITE, 0.6)
	MayhemFx.impact_flash(parent, at, 80.0, Color(1.0, 0.8, 0.5), 0.14)
	shake_near(0.14, global_position)
	Events.gun_fired.emit(&"mortar", at, GameConfig.Team.RED)


func _on_damaged(_amount: int) -> void:
	Fx.hit_flash(tube)


func _on_wreck_changed(wrecked: bool) -> void:
	tube.modulate = WRECK_TINT if wrecked else Color.WHITE
	if wrecked:
		target = null
	_update_tube()


func _on_night_started(day: int) -> void:
	super(day)
	_reload = 0.6
