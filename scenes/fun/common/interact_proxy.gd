extends Area2D
## v0.7 F1: an "interactable" area that forwards the player's E to `target`
## (supply crate, Target Range counter). The target implements
## interact(player) and get_interact_prompt(); set_highlighted(on) is optional.
## Bodies that bullets must hit can't be areas, hence this little helper.

var target: Node = null
## Lower wins when several interactables overlap the player (see player.gd).
var interact_priority: int = 0


static func make(p_target: Node, radius: float, offset: Vector2, p_priority: int = 0) -> Area2D:
	var area: Area2D = load("res://scenes/fun/common/interact_proxy.gd").new()
	area.name = "InteractArea"
	area.target = p_target
	area.interact_priority = p_priority
	area.position = offset
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	area.add_child(shape)
	return area


func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	add_to_group("interactable")


## Turns it off (out of the "interactable" group and no longer detected).
func disable() -> void:
	remove_from_group("interactable")
	set_deferred("monitorable", false)


func enable() -> void:
	add_to_group("interactable")
	set_deferred("monitorable", true)


func interact(player: Node) -> void:
	if is_instance_valid(target) and is_in_group("interactable"):
		target.interact(player)


func get_interact_prompt() -> String:
	return target.get_interact_prompt() if is_instance_valid(target) else ""


func get_interact_priority() -> int:
	return interact_priority


func set_highlighted(on: bool) -> void:
	if is_instance_valid(target) and target.has_method("set_highlighted"):
		target.set_highlighted(on)
