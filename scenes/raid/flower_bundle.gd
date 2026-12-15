extends Node2D
## v0.10 [RAID]: the flowers a knocked-out thief drops. Pops out of him, bounces, then
## bobs and glows (unshaded: easy to spot at night). Within
## GameState.get_magnet_radius() it flies to you (or your co-op buddy); touching it
## gives the flowers back (GameState.add_flowers). It fizzles after
## GameConfig.RAID_BUNDLE_LIFETIME_SEC (blinks for the last 3 s): then they are lost.
## Made by the RaidDirector (setup() before add_child()).

signal collected(amount: int, world_position: Vector2)
signal fizzled(amount: int)

const TEX := preload("res://assets/sprites/raid/hd/flower_bundle.png")
const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const SHADOW := Vector2(15, 5)
const COLOR := Color(1.0, 0.55, 0.6)

var amount: int = 2
var life: float = GameConfig.RAID_BUNDLE_LIFETIME_SEC

var _icon: Sprite2D
var _glow: Sprite2D
var _t: float = 0.0
var _z: float = 18.0
var _vz: float = 300.0
var _vel: Vector2 = Vector2.ZERO
var _bounced: bool = false
var _magnet: bool = false
var _speed: float = 0.0
var _gone: bool = false


## Call before add_child(). `kick` = how it pops out (ground px/s).
func setup(p_amount: int, kick: Vector2 = Vector2.ZERO, pop_up: float = 300.0) -> void:
	amount = maxi(1, p_amount)
	_vel = kick
	_vz = pop_up


func _ready() -> void:
	add_to_group("flower_bundle")
	_glow = Sprite2D.new()
	_glow.name = "Glow"
	_glow.texture = SOFT
	_glow.material = MayhemFx.unshaded_material(true)
	_glow.self_modulate = Color(COLOR, 0.55)
	add_child(_glow)
	_icon = Sprite2D.new()
	_icon.name = "Icon"
	_icon.texture = TEX
	_icon.centered = false
	_icon.scale = Vector2.ONE * 0.5
	_icon.offset = Vector2(-TEX.get_width() / 2.0, -TEX.get_height())
	_icon.material = MayhemFx.unshaded_material(false)
	add_child(_icon)
	Events.sfx_cue.emit(&"raid_bundle_drop", global_position)
	_update_look()


func _physics_process(delta: float) -> void:
	if _gone:
		return
	_t += delta
	life -= delta
	if _z > 0.0 or _vz > 0.0:
		_vz -= 1300.0 * delta
		_z += _vz * delta
		global_position += _vel * delta
		if _z <= 0.0:
			_z = 0.0
			if not _bounced and absf(_vz) > 120.0:
				_bounced = true
				_vz = -_vz * 0.35
				_vel *= 0.4
				Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 0.4)
			else:
				_vz = 0.0
				_vel = Vector2.ZERO
		global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	elif _t > 0.3:
		_seek()
	if _gone:
		return
	if life <= 0.0:
		_fizzle()
		return
	_update_look()


## You or your co-op buddy, whoever is closer.
func _nearest_picker() -> Node2D:
	var best: Node2D = null
	var best_d := INF
	for group: StringName in [&"player", &"buddy"]:
		for node in get_tree().get_nodes_in_group(group):
			var body := node as Node2D
			if body == null or not body.visible or body.get("current_interior") != null:
				continue
			if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
				continue
			var d := body.global_position.distance_to(global_position)
			if d < best_d:
				best = body
				best_d = d
	return best


func _seek() -> void:
	var picker := _nearest_picker()
	if picker == null:
		_magnet = false
		_speed = 0.0
		return
	var to_picker := picker.global_position - global_position
	var dist := to_picker.length()
	if dist <= GameConfig.POWERUP_PICKUP_RADIUS:
		_collect()
		return
	if dist <= GameState.get_magnet_radius() or _magnet:
		var delta := get_physics_process_delta_time()
		_magnet = true
		_speed = minf(GameConfig.POWERUP_MAGNET_SPEED, _speed + GameConfig.POWERUP_MAGNET_SPEED * 3.0 * delta)
		global_position += to_picker / dist * minf(dist, _speed * delta)


func _update_look() -> void:
	var bob := 0.0 if _z > 0.0 or _magnet else (sin(_t * 3.2) * 0.5 + 0.5) * 5.0
	var lift := Vector2(0, -_z - bob - 2.0)
	_icon.position = lift
	_icon.rotation = sin(_t * 2.4) * 0.08
	_glow.position = lift + Vector2(0, -16)
	_glow.scale = Vector2.ONE * 1.1 * (0.85 + 0.15 * sin(_t * 5.0))
	# Glows through the night; blinks when it is about to fizzle.
	modulate = MayhemFx.unlit(0.8)
	if life < 3.0:
		modulate.a = 0.35 if fmod(_t, 0.24) < 0.1 else 1.0
	queue_redraw()


func _draw() -> void:
	var k := clampf(1.0 - (_z + 4.0) / 120.0, 0.4, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, SHADOW.y / SHADOW.x) * k)
	draw_circle(Vector2.ZERO, SHADOW.x, Color(0, 0, 0, 0.3))


func _collect() -> void:
	if _gone:
		return
	_gone = true
	var at := global_position
	GameState.add_flowers(amount)
	if not Arcade.paused:
		Arcade.add_score(GameConfig.SCORE_HARVEST_PER_FLOWER * amount, at + Vector2(0, -30), &"harvest")
	Fx.float_text(get_parent(), at, tr("+%d flowers back!") % amount, Color(1.0, 0.7, 0.75))
	Fx.burst(get_parent(), at + Vector2(0, -20), &"petals")
	Fx.burst(get_parent(), at + Vector2(0, -20), &"sparkle", COLOR.lerp(Color.WHITE, 0.4), 1.2)
	Events.sfx_cue.emit(&"raid_bundle_pickup", at)
	Events.field_loot_recovered.emit(amount, at)
	collected.emit(amount, at)
	queue_free()


func _fizzle() -> void:
	_gone = true
	Fx.burst(get_parent(), global_position + Vector2(0, -16), &"poof", Color(1, 1, 1, 0.7), 0.5)
	fizzled.emit(amount)
	queue_free()


## Tests / tools: pick it up right now (as if you walked into it).
func collect_now() -> void:
	_collect()
