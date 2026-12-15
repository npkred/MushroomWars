extends Node2D
## v0.11 [GEAR] A piece of gear lying in the world: it pops out of whoever dropped it, then
## bobs under a light beam in its rarity colour. Inside GameState.get_magnet_radius() it flies
## to you; touching it collects it (the GearDirector puts it in the bag). It blinks for its
## last 5 s and is gone after GameConfig.GEAR_PICKUP_LIFETIME_SEC. Not saved.

signal collected(pickup: Node2D)

const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const ICON_PX := 34.0

var id: StringName = &""
var life: float = GameConfig.GEAR_PICKUP_LIFETIME_SEC
var rarity: StringName = &"common"

var _icon: Sprite2D
var _glow: Sprite2D
var _color: Color = Color.WHITE
var _t: float = 0.0
var _z: float = 18.0
var _vz: float = 320.0
var _vel: Vector2 = Vector2.ZERO
var _magnet: bool = false
var _speed: float = 0.0
var _gone: bool = false


## Call before add_child(). `kick` = how it pops out (ground px/s).
func setup(p_id: StringName, kick: Vector2 = Vector2.ZERO) -> void:
	id = p_id
	_vel = kick


func _ready() -> void:
	add_to_group("gear_pickup")
	rarity = GearCatalog.rarity_of(id)
	_color = GearCatalog.rarity_color(rarity)
	_glow = Sprite2D.new()
	_glow.texture = SOFT
	_glow.self_modulate = Color(_color, 0.75)
	add_child(_glow)
	_icon = Sprite2D.new()
	_icon.texture = load(String(ItemCatalog.get_item(id).get("icon", GearCatalog.PLAIN_ICON)))
	_icon.scale = Vector2.ONE * ICON_PX / maxf(1.0, _icon.texture.get_height())
	add_child(_icon)
	MayhemFx.make_unshaded(self)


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
			_vz = 0.0
			_vel = Vector2.ZERO
			Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 0.4)
		global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	elif _t > 0.35:
		_seek_player(delta)
	if life <= 0.0:
		_gone = true
		Fx.burst(get_parent(), global_position + Vector2(0, -20), &"poof", Color(1, 1, 1, 0.7), 0.5)
		queue_free()
		return
	var bob := 0.0 if _z > 0.0 or _magnet else (sin(_t * 3.0) * 0.5 + 0.5) * 6.0
	_icon.position = Vector2(0, -_z - bob - 20.0)
	_icon.rotation = sin(_t * 2.2) * 0.1
	_glow.position = _icon.position
	_glow.scale = Vector2.ONE * (1.1 + 0.12 * sin(_t * 5.0))
	modulate = MayhemFx.unlit(0.8)
	if life < 5.0:
		modulate.a = 0.35 if fmod(_t, 0.24) < 0.1 else 1.0
	queue_redraw()


func _seek_player(delta: float) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player == null or not player.visible or player.is_knocked_out() or player.current_interior != null:
		_magnet = false
		_speed = 0.0
		return
	var to_player: Vector2 = player.global_position - global_position
	var dist := to_player.length()
	if dist <= GameConfig.GEAR_PICKUP_RADIUS:
		collect_now()
		return
	if dist <= GameState.get_magnet_radius() or _magnet:
		_magnet = true
		_speed = minf(GameConfig.POWERUP_MAGNET_SPEED, _speed + GameConfig.POWERUP_MAGNET_SPEED * 3.0 * delta)
		global_position += to_player / dist * minf(dist, _speed * delta)


func _draw() -> void:
	# Shadow, then the beam: a tall soft column, wider and brighter for better pieces.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, 15.0, Color(0, 0, 0, 0.3))
	draw_circle(Vector2.ZERO, 22.0, Color(_color, 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _z > 0.0:
		return
	var tier := maxi(0, GameConfig.GEAR_RARITIES.find(rarity))
	var height := 90.0 + 40.0 * tier
	var half := 5.0 + 2.0 * tier + sin(_t * 4.0)
	var top := Color(_color, 0.0)
	var base := Color(_color, 0.34 + 0.08 * tier)
	draw_polygon(PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(half * 0.5, -height), Vector2(-half * 0.5, -height)]),
		PackedColorArray([base, base, top, top]))
	var core := Color(1, 1, 1, 0.3 + 0.06 * tier)
	draw_polygon(PackedVector2Array([Vector2(-half * 0.3, 0), Vector2(half * 0.3, 0), Vector2(half * 0.15, -height * 0.8), Vector2(-half * 0.15, -height * 0.8)]),
		PackedColorArray([core, core, Color(1, 1, 1, 0), Color(1, 1, 1, 0)]))


## Collect it right now (as if you walked into it); tests call it too.
func collect_now() -> void:
	if _gone:
		return
	_gone = true
	collected.emit(self)
	Fx.burst(get_parent(), global_position + Vector2(0, -24), &"sparkle", _color.lerp(Color.WHITE, 0.4), 1.2)
	Fx.ground_ring(get_parent(), global_position, 60.0, _color, 0.35, 8.0)
	queue_free()
