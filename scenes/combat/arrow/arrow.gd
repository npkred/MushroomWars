class_name Arrow
extends Area2D
## An arrow shot by the bow. Flies straight at "feet level" (so it hits the
## same footprint/feet shapes melee does) while the sprite is drawn at hand height.
## Stops at the first body it touches (neighbor, house, furniture...).

var direction: Vector2 = Vector2.RIGHT
var speed: float = 700.0
var max_distance: float = 500.0
var damage: int = 10
var crit: bool = false
var shooter: Node = null

var _travelled: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D


func setup(p_shooter: Node, from: Vector2, dir: Vector2, weapon: WeaponData, p_damage: int, p_crit: bool = false) -> void:
	shooter = p_shooter
	crit = p_crit
	global_position = from
	direction = dir.normalized()
	speed = weapon.projectile_speed
	max_distance = weapon.reach
	damage = p_damage
	sprite.rotation = direction.angle()


## Call setup() right after adding the arrow to the tree.
func _ready() -> void:
	collision_mask = Combat.ATTACK_MASK
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if crit and Engine.get_physics_frames() % 2 == 0:
		Fx.burst(get_parent(), global_position + Vector2(0, -20), &"sparkle", Color(1, 0.7, 0.3), 0.15)
	var step := speed * delta
	global_position += direction * step
	_travelled += step
	if _travelled >= max_distance:
		queue_free()


func _on_body_entered(body: Node) -> void:
	if body == shooter:
		return
	Combat.try_hit(body, damage, shooter, crit, global_position - direction * 40.0)
	queue_free()
