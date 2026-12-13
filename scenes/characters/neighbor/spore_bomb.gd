extends Node2D
## v0.8 [DUEL]: the neighbor's spore bomb (NeighborDuel lobs it at you). The node sits
## on the spot where it lands (Overworld/YSort); from the throw on, a red ring there
## shows the blast radius (the TELL). The bomb arcs in from his hand (`start`,
## `start_height` px up) in DUEL_BOMB_FLIGHT_SEC, bounces, fizzes and blinks while the
## ring fills up (DUEL_BOMB_FUSE_SEC), then blows up the RED side inside the ring:
## you, your villagers / militia (by the flat ground distance) and your buildings,
## defenses and Town Hall (by their footprint), through Combat.try_hit_red() (your
## dodge roll's i-frames still say DODGED!). The fireball and boom come from
## Events.explosion (GunWorldFx + Audio); this adds a puff of blue spores.

const TEXTURE := preload("res://assets/sprites/characters/hd/raider_bomb.png")
const FUSE_SPARK := preload("res://scenes/characters/raider/fx/fuse_spark.gd")
## Feet anchor and fuse tip in the bomb texture (2x art).
const ANCHOR := Vector2(32, 61)
const FUSE_TIP := Vector2(27.5, 5.0)
const ART_SCALE := 0.42
## His colour, so you can tell it from a raider's bomb.
const BOMB_TINT := Color(0.62, 0.8, 1.0)
const RING_COLOR := Color(1.0, 0.3, 0.18)
## Peak of the lob above the straight line (px).
const ARC_HEIGHT := 90.0
## Characters count as inside the ring this much past its edge (their feet circle).
const FEET_SLACK := 8.0

## Who threw it (the neighbor). The blast pushes away from the bomb itself.
var attacker: Node = null
var damage: int = 12
var radius: float = GameConfig.DUEL_BOMB_RADIUS
var flight_sec: float = GameConfig.DUEL_BOMB_FLIGHT_SEC
var fuse_sec: float = GameConfig.DUEL_BOMB_FUSE_SEC
## Where it was thrown from (world, ground point under his hand) and how high up.
var start: Vector2 = Vector2.ZERO
var start_height: float = 46.0

var _t: float = 0.0
var _landed: bool = false
var _exploded: bool = false
var _ring: Node2D
var _shadow: Node2D
var _sprite: Sprite2D
var _spark: Node2D
var _trail_t: float = 0.0


func _ready() -> void:
	if start == Vector2.ZERO:
		start = global_position
	_ring = Node2D.new()
	_ring.name = "Ring"
	_ring.z_as_relative = false
	_ring.z_index = -5
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	MayhemFx.make_unshaded(_ring)
	_shadow = Node2D.new()
	_shadow.z_index = -1
	_shadow.draw.connect(func() -> void:
		_shadow.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.4))
		_shadow.draw_circle(Vector2.ZERO, 10.0, Color(0, 0, 0, 0.32)))
	add_child(_shadow)
	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURE
	_sprite.centered = false
	_sprite.offset = -ANCHOR
	_sprite.scale = Vector2.ONE * ART_SCALE
	_sprite.self_modulate = BOMB_TINT
	add_child(_sprite)
	_spark = FUSE_SPARK.new()
	_spark.set("intensity", 1.6)
	add_child(_spark)
	_place(0.0)


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	_t += delta
	var k := 0.0
	if not _landed:
		k = clampf(_t / flight_sec, 0.0, 1.0)
		_place(k)
		_trail_t -= delta
		if _trail_t <= 0.0:
			_trail_t = 0.06
			Fx.burst(get_parent(), global_position + _sprite.position + Vector2(0, -10), &"spores", BOMB_TINT, 0.12)
		if k >= 1.0:
			_land()
	else:
		var f := clampf((_t - flight_sec) / fuse_sec, 0.0, 1.0)
		var blink := fmod(_t * lerpf(5.0, 18.0, f), 1.0) < 0.5
		_sprite.position = Vector2(sin(_t * 60.0) * 1.2 * f, 0.0)
		_sprite.modulate = Color(2.0, 0.65, 0.5) if blink else Color.WHITE
		_sprite.scale = Vector2.ONE * ART_SCALE * (1.0 + 0.16 * f * float(blink))
		_spark.set("intensity", lerpf(1.6, 3.0, f))
		if f >= 1.0:
			_explode()
	_spark.position = _sprite.position + (FUSE_TIP - ANCHOR) * _sprite.scale
	_ring.modulate = MayhemFx.unlit(0.9)
	_ring.queue_redraw()


## Seconds until it blows up (tests, UI).
func time_left() -> float:
	return maxf(0.0, flight_sec + fuse_sec - _t)


func is_landed() -> bool:
	return _landed


## The sprite along the lob at flight progress k (0 = in his hand, 1 = on the ground).
func _place(k: float) -> void:
	var ground := start.lerp(global_position, k)
	var height := lerpf(start_height, 0.0, k) + ARC_HEIGHT * 4.0 * k * (1.0 - k)
	_sprite.position = ground - global_position + Vector2(0, -height)
	_sprite.rotation = k * TAU * 1.5
	_shadow.position = ground - global_position
	_shadow.scale = Vector2.ONE * lerpf(0.6, 1.0, k)


func _land() -> void:
	_landed = true
	_sprite.rotation = 0.0
	_shadow.position = Vector2.ZERO
	_shadow.scale = Vector2.ONE
	Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 0.6)
	Events.sfx_cue.emit(&"bomber_fuse", global_position)


func _explode() -> void:
	_exploded = true
	var at := global_position
	var world := get_parent()
	GunWorldFx.ensure(world)
	Events.explosion.emit(at, radius, GameConfig.Team.BLUE)
	Fx.burst(world, at + Vector2(0, -20), &"spores", BOMB_TINT, 0.9)
	blast_red_side(get_tree(), at, radius, damage, self)
	Events.neighbor_tactic.emit(&"bomb_blast", at)
	queue_free()


## Hurts the red side inside the ring around `at` (see the class doc). Returns hits.
static func blast_red_side(tree: SceneTree, at: Vector2, blast_radius: float, dmg: int, source: Node) -> int:
	var done := {}
	var hits := 0
	for group in Combat.RED_GROUPS:
		for node in tree.get_nodes_in_group(group):
			var body := node as Node2D
			if body == null or done.has(body) or not body.visible:
				continue
			done[body] = true
			var structure := not (body is CharacterBody2D)
			var d := Raider.structure_distance(body, at) if structure \
				else MayhemFx.ground_distance(at, body.global_position, GameConfig.BOSS_GROUND_SQUASH) - FEET_SLACK
			if d > blast_radius:
				continue
			var push := GameConfig.DUEL_BOMB_KNOCKBACK * lerpf(1.0, 0.55, clampf(d / blast_radius, 0.0, 1.0))
			if Combat.try_hit_red(body, dmg, source, at, push):
				hits += 1
	return hits


func _draw_ring() -> void:
	var f := clampf((_t - flight_sec) / fuse_sec, 0.0, 1.0) if _landed else 0.0
	var appear := clampf(_t / 0.15, 0.0, 1.0)
	var pulse := 0.5 + 0.5 * sin(_t * lerpf(10.0, 30.0, f))
	_ring.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GameConfig.BOSS_GROUND_SQUASH))
	_ring.draw_circle(Vector2.ZERO, radius, Color(RING_COLOR, (0.12 + 0.1 * f) * appear))
	if f > 0.0:
		_ring.draw_circle(Vector2.ZERO, radius * f, Color(1.0, 0.45, 0.2, (0.22 + 0.2 * f) * appear))
	MayhemFx.draw_dashed_ring(_ring, radius, Color(1.0, 0.82, 0.5, (0.6 + 0.4 * pulse) * appear), 4.0, 24, _t * 1.4)
	_ring.draw_arc(Vector2.ZERO, radius + 5.0, 0.0, TAU, 48, Color(RING_COLOR, (0.35 + 0.45 * pulse) * appear), 6.0, true)
