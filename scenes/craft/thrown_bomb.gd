extends Node2D
## v0.12 CRAFT: the bomb you throw from the bag (CraftDirector.use_item(&"bomb")). It flies in
## an arc from `from` to `to` (GameConfig.CRAFT_BOMB_FLY_SEC) and blows up where it lands:
## Combat.blast_all() (the blue side at night, crates / goblins / targets at any time; your side
## is safe), creatures of the WILD stream through Combat.try_hit(), + Events.explosion (team RED:
## GunWorldFx draws the fireball and shakes the screen). Lives in Overworld/YSort.

const TEXTURE := preload("res://assets/sprites/characters/hd/raider_bomb.png")
const ANCHOR := Vector2(32, 61)
const ARC_HEIGHT := 70.0

var attacker: Node = null
var from: Vector2 = Vector2.ZERO
var to: Vector2 = Vector2.ZERO

var _sprite: Sprite2D
var _shadow: Node2D
var _t: float = 0.0
var _done: bool = false


func _ready() -> void:
	_shadow = Node2D.new()
	_shadow.z_index = -1
	_shadow.draw.connect(func() -> void:
		_shadow.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.4))
		_shadow.draw_circle(Vector2.ZERO, 10.0, Color(0, 0, 0, 0.3)))
	add_child(_shadow)
	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURE
	_sprite.centered = false
	_sprite.offset = -ANCHOR
	_sprite.scale = Vector2(0.5, 0.5)
	add_child(_sprite)
	var area := GameConfig.WALK_AREA
	if to.x < 2300.0:  # outdoors: land inside the walk area (rooms keep their own walls out of it)
		to = to.clamp(area.position, area.end)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	var k := clampf(_t / GameConfig.CRAFT_BOMB_FLY_SEC, 0.0, 1.0)
	global_position = from.lerp(to, k)
	_sprite.position.y = -ARC_HEIGHT * 4.0 * k * (1.0 - k) - 20.0 * (1.0 - k)
	_sprite.rotation = k * TAU * 1.5
	if k >= 1.0:
		_explode()


func _explode() -> void:
	_done = true
	var at := global_position
	var who: Node = attacker if is_instance_valid(attacker) else null
	var damage := GameState.get_craft_bomb_damage()
	var radius := GameConfig.CRAFT_BOMB_RADIUS
	Events.explosion.emit(at, radius, GameConfig.Team.RED)
	Combat.blast_all(at, radius, damage, GameConfig.CRAFT_BOMB_KNOCKBACK, who)
	# WILD's creatures (hittable by day through their own arm in Combat.try_hit).
	for node in get_tree().get_nodes_in_group("wild_creature"):
		var body := node as Node2D
		if body == null or not body.visible or body.is_in_group("enemy") or body.is_in_group(Combat.ANY_TIME_GROUP):
			continue
		if body.global_position.distance_to(at) <= radius:
			Combat.try_hit(body, damage, who, true, at, GameConfig.CRAFT_BOMB_KNOCKBACK, true)
	queue_free()
