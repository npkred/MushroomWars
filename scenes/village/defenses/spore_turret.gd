class_name SporeTurret
extends DefenseBase
## v0.7 [V2 DEFENSES]: the Spore Turret, a machine gun under a red spotted cap.
## The head turns toward the nearest raider (24 pre-rendered frames), leads its
## run and fires bursts of glowing spore tracers (DefenseShot) with a muzzle
## flash, recoil and flying casings. Lv 2 = twin barrels, Lv 3 = twin guns plus
## a spore cannon that lobs a splash round every few bursts.
## Stats: GameConfig.DEFENSE_STATS.spore_turret (range, damage, burst, ...).

## Rest pose by day (frame direction: down-right, looking at the village road).
const REST_AZIMUTH := PI * 0.3
## Spread of a burst: each round turns by spread * this (first round dead on).
const SPREAD_PATTERN: Array[float] = [0.0, 0.55, -0.55, 0.25, -0.9, 0.9, -0.25, 0.7]
const FLASH_SEC := 0.05
const CASING_TEX := preload("res://assets/sprites/defenses/hd/casing.png")
const FLASH_TEX := preload("res://assets/sprites/defenses/hd/muzzle_flash.png")

@onready var head: Sprite2D = $Head
@onready var head_glow: NightGlow = $Head/Glow
@onready var flash: Sprite2D = $Flash

## Ground azimuth the head looks along (0 = right, PI/2 = toward you).
var azimuth: float = REST_AZIMUTH
var target: Node2D = null
## Rounds fired / bursts started (tests read these).
var shots_fired: int = 0
var bursts_fired: int = 0

var _retarget: float = 0.0
var _cooldown: float = 0.0
var _burst_left: int = 0
var _shot_timer: float = 0.0
var _barrel: int = 0
var _recoil: float = 0.0
var _flash_left: float = 0.0
var _scan_t: float = 0.0
## Per barrel: screen y of the muzzle ring's centre (its height above the ground).
var _muzzle_height: Array[float] = []
var _casings: CasingLayer = null


func _setup() -> void:
	flash.texture = FLASH_TEX
	flash.centered = false
	flash.offset = Vector2(-FLASH_TEX.get_width() * 0.22, -FLASH_TEX.get_height() * 0.5)
	flash.material = MayhemFx.unshaded_material(true)
	flash.visible = false
	flash.z_index = 3
	_casings = CasingLayer.new()
	_casings.name = "Casings"
	_casings.texture = CASING_TEX
	_casings.z_index = 1
	add_child(_casings)
	_scan_t = float(hash(site.site_id) % 100) * 0.1


func _apply_level() -> void:
	var path := DefenseArt.DIR + "turret_head_l%d" % level
	head.texture = load(path + ".png") as Texture2D
	head.hframes = DefenseArt.HEAD_FRAMES
	head.centered = false
	head.offset = DefenseArt.HEAD_SHEET[level][1]
	head.scale = Vector2(0.5, 0.5)
	head.set_meta(&"base_scale", head.scale)
	head_glow.texture = BuildingArt.load_tex(path + "_glow.png")
	head_glow.hframes = DefenseArt.HEAD_FRAMES
	head_glow.centered = false
	head_glow.offset = head.offset
	head_glow.lit = head_glow.texture != null
	_muzzle_height.clear()
	for barrel: Array in DefenseArt.HEAD_MUZZLES[level]:
		var sum := 0.0
		for p: Vector2 in barrel:
			sum += p.y
		_muzzle_height.append(-sum / barrel.size())
	ring_radius = stat(&"range")
	_barrel = 0
	_update_head()


func smoke_point() -> Vector2:
	return Vector2(0, -60)


## Machine-gun barrels at this level (the Lv 3 cannon is the last muzzle).
func _gun_barrels() -> int:
	return 1 if level == 1 else 2


func _physics_process(delta: float) -> void:
	if site == null:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	_recoil = move_toward(_recoil, 0.0, delta * 45.0)
	if _flash_left > 0.0:
		_flash_left -= delta
		flash.visible = _flash_left > 0.0
	if not is_active():
		target = null
		_burst_left = 0
		if not is_wrecked():
			azimuth = rotate_toward(azimuth, REST_AZIMUTH, delta * 1.2)
		_update_head()
		return
	var max_range := stat(&"range")
	_retarget -= delta
	if not is_instance_valid(target) or not _target_ok(target, max_range):
		target = null
	if target == null and _retarget <= 0.0:
		_retarget = 0.15
		target = find_target(max_range)
	if target == null:
		_burst_left = 0
		_scan(delta)
		_update_head()
		return
	var aim_point := predict(target, global_position.distance_to(target.global_position) / stat(&"bullet_speed"))
	var want := _azimuth_to(aim_point)
	azimuth = rotate_toward(azimuth, want, stat(&"turn_speed") * delta)
	var on_target := absf(angle_difference(azimuth, want)) < 0.22
	if _burst_left > 0:
		_shot_timer -= delta
		while _shot_timer <= 0.0 and _burst_left > 0:
			_fire_round(aim_point)
			_burst_left -= 1
			_shot_timer += stat(&"shot_gap")
		if _burst_left == 0:
			_cooldown = stat(&"burst_pause")
	elif _cooldown <= 0.0 and on_target:
		bursts_fired += 1
		var every := int(stat(&"cannon_every"))
		if every > 0 and bursts_fired % every == 0:
			_fire_cannon(aim_point)
			_cooldown = stat(&"burst_pause")
		else:
			_burst_left = int(stat(&"burst"))
			_shot_timer = 0.0
	_update_head()


func _target_ok(body: Node2D, max_range: float) -> bool:
	return is_valid_target(body) and ground_dist(global_position, body.global_position) <= max_range * 1.08


## Night, nothing in range: sweep slowly toward the east (raids come from there).
func _scan(delta: float) -> void:
	_scan_t += delta
	var want := sin(_scan_t * 0.7) * 0.9 + 0.15
	azimuth = rotate_toward(azimuth, want, delta * 1.4)


func _azimuth_to(point: Vector2) -> float:
	var d := point - global_position
	return atan2(d.y / DefenseArt.TILT_SIN, d.x)


func _frame() -> int:
	return posmod(roundi(azimuth / TAU * DefenseArt.HEAD_FRAMES), DefenseArt.HEAD_FRAMES)


func _update_head() -> void:
	var frame := _frame()
	head.frame = frame
	head_glow.frame = frame
	var dir := DefenseArt.frame_dir(frame, DefenseArt.HEAD_FRAMES)
	head.position = -dir.normalized() * _recoil + (Vector2(0, 3) if is_wrecked() else Vector2.ZERO)


## One machine-gun round from the next barrel.
func _fire_round(aim_point: Vector2) -> void:
	var barrel := _barrel % _gun_barrels()
	_barrel += 1
	var spread := deg_to_rad(stat(&"spread_deg")) * SPREAD_PATTERN[shots_fired % SPREAD_PATTERN.size()]
	shots_fired += 1
	var muzzle := _muzzle(barrel)
	var ground := global_position + muzzle + Vector2(0, _muzzle_height[barrel])
	var dir := (aim_point - ground).rotated(spread)
	var reach := stat(&"range")
	DefenseShot.fire(fx_parent(), self, ground, dir, {
		"speed": stat(&"bullet_speed"), "damage": roundi(stat(&"damage")), "knockback": stat(&"knockback"),
		"range": reach * 1.1, "lift": _muzzle_height[barrel],
		"lift_distance": maxf(40.0, (aim_point - ground).length()),
	})
	_recoil = 2.5
	_show_flash(muzzle, 1.0)
	_casings.eject(Vector2(0, -_muzzle_height[0] + 4.0), DefenseArt.frame_dir(_frame(), DefenseArt.HEAD_FRAMES))
	Events.gun_fired.emit(&"turret_mg", global_position + muzzle, GameConfig.Team.RED)


## Lv 3: the spore cannon lobs one splash round.
func _fire_cannon(aim_point: Vector2) -> void:
	var muzzles: Array = DefenseArt.HEAD_MUZZLES[level]
	var barrel := muzzles.size() - 1
	var muzzle := _muzzle(barrel)
	var ground := global_position + muzzle + Vector2(0, _muzzle_height[barrel])
	DefenseShot.fire(fx_parent(), self, ground, aim_point - ground, {
		"speed": stat(&"bullet_speed") * 0.6, "damage": roundi(stat(&"cannon_damage")),
		"knockback": stat(&"knockback") * 6.0, "range": maxf(40.0, (aim_point - ground).length()),
		"explosion_radius": stat(&"cannon_radius"), "lift": _muzzle_height[barrel],
		"lift_distance": maxf(40.0, (aim_point - ground).length()), "tint": Color(0.7, 1.0, 0.4),
	})
	_recoil = 7.0
	_show_flash(muzzle, 1.6)
	Fx.burst(fx_parent(), global_position + muzzle, &"spores", Color.WHITE, 0.22)
	shake_near(0.12, global_position)
	Events.gun_fired.emit(&"turret_cannon", global_position + muzzle, GameConfig.Team.RED)


## Muzzle point of `barrel` for the current frame (local px, recoil included).
func _muzzle(barrel: int) -> Vector2:
	var frames: Array = DefenseArt.HEAD_MUZZLES[level][barrel]
	return frames[_frame()] + head.position


func _show_flash(muzzle: Vector2, size: float) -> void:
	var dir := DefenseArt.frame_dir(_frame(), DefenseArt.HEAD_FRAMES)
	flash.position = muzzle
	flash.rotation = dir.angle()
	var flip := -1.0 if shots_fired % 2 == 0 else 1.0
	var reach := clampf(dir.length(), 0.55, 1.0)
	flash.scale = Vector2(0.5 * reach, 0.5 * flip) * size * randf_range(0.85, 1.15)
	flash.modulate = MayhemFx.unlit(1.0)
	flash.visible = true
	_flash_left = FLASH_SEC * size
	MayhemFx.impact_flash(fx_parent(), global_position + muzzle, 46.0 * size, Color(1.0, 0.9, 0.55), 0.09)


func _on_damaged(_amount: int) -> void:
	Fx.hit_flash(head)


func _on_wreck_changed(wrecked: bool) -> void:
	head.modulate = WRECK_TINT if wrecked else Color.WHITE
	head_glow.lit = not wrecked and head_glow.texture != null
	if wrecked:
		target = null
		_burst_left = 0
		flash.visible = false
	_update_head()


## Brass casings: tiny sprites that pop out of the head, bounce once and fade.
## Drawn by one node (no node per casing).
class CasingLayer:
	extends Node2D

	const LIFE := 0.9
	const GRAVITY := 900.0

	var texture: Texture2D
	var _items: Array[Dictionary] = []

	func eject(from: Vector2, aim: Vector2) -> void:
		var side := Vector2(-aim.y, aim.x).normalized()
		if side.y > 0.0:
			side = -side
		var vel := side * randf_range(60.0, 110.0) + Vector2(0, -randf_range(140.0, 220.0))
		_items.append({"p": from, "v": vel, "floor": randf_range(-2.0, 14.0), "t": 0.0,
			"r": randf() * TAU, "spin": randf_range(-18.0, 18.0), "bounced": false})
		if _items.size() > 40:
			_items.pop_front()
		set_process(true)

	func _ready() -> void:
		set_process(false)

	func _process(delta: float) -> void:
		for item in _items:
			item.t += delta
			item.v.y += GRAVITY * delta
			item.p += item.v * delta
			item.r += item.spin * delta
			if item.p.y > item.floor and item.v.y > 0.0:
				item.p.y = item.floor
				if item.bounced:
					item.v = Vector2.ZERO
					item.spin = 0.0
				else:
					item.bounced = true
					item.v = Vector2(item.v.x * 0.4, -item.v.y * 0.3)
					item.spin *= 0.5
		_items = _items.filter(func(item: Dictionary) -> bool: return item.t < LIFE)
		if _items.is_empty():
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		if texture == null:
			return
		var half := texture.get_size() * 0.25
		for item in _items:
			var alpha := clampf((LIFE - item.t) / 0.3, 0.0, 1.0)
			draw_set_transform(item.p, item.r, Vector2(0.5, 0.5))
			draw_texture(texture, -half * 2.0, Color(1, 1, 1, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
