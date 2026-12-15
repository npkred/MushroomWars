class_name DigSpot
extends Area2D
## v0.12 WILD: a mound at the ruins. Hold E: GameConfig.WILD_DIG_SWINGS digs open it. What
## comes out is decided by its owner (WildRuins.open_spot(): a relic or a small find).
## A dug spot stays an open hole for the rest of the day.

const ART := "res://assets/sprites/wild/hd/"

var index: int = 0
var digs: int = 0
var dug: bool = false
var ruins: Node = null
var sprite: Sprite2D


static func make(p_index: int, pos: Vector2, p_ruins: Node) -> DigSpot:
	var spot := DigSpot.new()
	spot.index = p_index
	spot.position = pos
	spot.ruins = p_ruins
	spot.name = "Dig%d" % p_index
	spot.collision_layer = 16
	spot.collision_mask = 0
	spot.monitoring = false
	spot.add_to_group("interactable")
	spot.add_to_group("dig_spot")
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 22.0
	shape.shape = circle
	spot.add_child(shape)
	spot.sprite = Sprite2D.new()
	spot.sprite.name = "Sprite"
	spot.sprite.texture = load(ART + "dig_mound.png")
	spot.sprite.scale = Vector2(0.5, 0.5)
	spot.sprite.z_index = -1
	spot.add_child(spot.sprite)
	return spot


func get_interact_prompt() -> String:
	if dug:
		return ""
	return tr("[E] Dig (%d/%d)  -  hold E") % [digs, GameConfig.WILD_DIG_SWINGS]


func can_repeat_interact() -> bool:
	return not dug


func set_highlighted(on: bool) -> void:
	sprite.self_modulate = Color(1.25, 1.2, 1.05) if on else Color.WHITE


func interact(player: Node) -> void:
	if dug:
		return
	if player and player.has_method("play_action"):
		player.play_action(&"plant", global_position, GameConfig.WILD_MINE_SWING_SEC)
	dig()


## One dig. Returns true when that opened it.
func dig() -> bool:
	if dug:
		return false
	digs += 1
	Events.sfx_cue.emit(&"dig", global_position)
	Fx.burst(get_parent(), global_position + Vector2(0, -6), &"dust", Color(0.75, 0.6, 0.45), 0.7)
	Fx.pop(sprite, 0.08)
	if digs < GameConfig.WILD_DIG_SWINGS:
		return false
	set_dug(true)
	if ruins != null and ruins.has_method("open_spot"):
		ruins.open_spot(self)
	return true


func set_dug(on: bool) -> void:
	dug = on
	digs = 0
	sprite.texture = load(ART + ("dig_hole.png" if on else "dig_mound.png"))
	set_deferred("monitorable", not on)
