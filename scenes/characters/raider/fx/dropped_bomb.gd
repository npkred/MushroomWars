extends Node2D
## v0.7 (G2): the bomb a knocked-out bomber drops. It bounces out of the KO,
## fizzes and blinks faster and faster (DROPPED_BOMB_FUSE_SEC) and blows up
## the BLUE side: Combat.blast() (night only; raiders, minions, the neighbor)
## credited to whoever knocked the bomber out, + Events.explosion (team RED).
## Your side is safe from it. Sits on the ground point in Overworld/YSort.

const TEXTURE := preload("res://assets/sprites/characters/hd/raider_bomb.png")
const BOMB_BLAST := preload("res://scenes/characters/raider/fx/bomb_blast.gd")
const FUSE_SPARK := preload("res://scenes/characters/raider/fx/fuse_spark.gd")
## Feet anchor and fuse tip in the bomb texture (2x art, shown at 0.5).
const ANCHOR := Vector2(32, 61)
const FUSE_TIP := Vector2(27.5, 5.0)
const ART_SCALE := 0.5

var attacker: Node = null
var damage: int = 30
var radius: float = GameConfig.DROPPED_BOMB_RADIUS
var fuse_sec: float = GameConfig.DROPPED_BOMB_FUSE_SEC
## Ground push when it pops out of the bomber (px/s).
var kick: Vector2 = Vector2.ZERO

var _sprite: Sprite2D
var _spark: FUSE_SPARK
var _shadow: Node2D
var _t: float = 0.0
var _z: float = 0.0
var _vz: float = 190.0
var _exploded: bool = false


func _ready() -> void:
	_shadow = Node2D.new()
	_shadow.z_index = -1
	_shadow.draw.connect(func() -> void:
		_shadow.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.4))
		_shadow.draw_circle(Vector2.ZERO, 11.0, Color(0, 0, 0, 0.3)))
	add_child(_shadow)
	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURE
	_sprite.centered = false
	_sprite.offset = -ANCHOR
	_sprite.scale = Vector2.ONE * ART_SCALE
	add_child(_sprite)
	_spark = FUSE_SPARK.new()
	_spark.intensity = 2.0
	add_child(_spark)
	kick.y *= 0.5


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	_t += delta
	# A small hop out of the KO, then a bounce.
	_vz -= 900.0 * delta
	_z = maxf(0.0, _z + _vz * delta)
	if _z <= 0.0 and _vz < 0.0:
		_vz = -_vz * 0.35 if absf(_vz) > 80.0 else 0.0
		kick *= 0.5
	global_position += kick * delta
	kick = kick.lerp(Vector2.ZERO, minf(1.0, 3.0 * delta))
	global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	var k := clampf(_t / fuse_sec, 0.0, 1.0)
	var blink := fmod(_t * lerpf(4.0, 18.0, k), 1.0) < 0.5
	_sprite.position = Vector2(sin(_t * 60.0) * 1.2 * k, -_z)
	_sprite.modulate = Color(2.0, 0.6, 0.45) if blink else Color.WHITE
	var pulse := 1.0 + 0.18 * k * float(blink)
	_sprite.scale = Vector2.ONE * ART_SCALE * pulse
	_spark.position = _sprite.position + (FUSE_TIP - ANCHOR) * _sprite.scale
	_spark.intensity = lerpf(1.6, 3.0, k)
	if _t >= fuse_sec:
		_explode()


func _explode() -> void:
	_exploded = true
	var at := global_position
	var world := get_parent()
	GunWorldFx.own_blast(at)  # BOMB_BLAST below is the look
	Events.explosion.emit(at, radius, GameConfig.Team.RED)
	var who: Node = attacker if is_instance_valid(attacker) else null
	Combat.blast(at, radius, damage, GameConfig.BOMBER_BLAST_KNOCKBACK, who)
	var fx := BOMB_BLAST.new()
	fx.radius = radius
	world.add_child(fx)
	fx.global_position = at
	queue_free()
