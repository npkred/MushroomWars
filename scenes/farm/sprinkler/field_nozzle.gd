class_name FieldNozzle
extends Node2D
## v0.10 [FARM] The little pipe head a sprinkler puts at the back edge of a field it
## waters (FarmWorks makes one per watered field; it y-sorts with the characters).
## spray() sends a WaterArc from its head to a plant. Pops in when the field gets
## covered, out when no working sprinkler reaches it any more.
## Art: tools/render_v10_farm.py (sprinkler_head.png, 2x, bottom-centre anchor).

const TEXTURE := preload("res://assets/sprites/farm/hd/sprinkler_head.png")
const SHADOW := preload("res://assets/sprites/farm/hd/sprinkler_head_shadow.png")
## The brass head, world px from the node origin (the tool prints it).
const HEAD_OFFSET := Vector2(0, -24.7)

var sprite: Sprite2D
var shadow: GroundShadow
var shown: bool = false
## Arcs started since it was made (tests).
var sprays: int = 0


func _ready() -> void:
	shadow = GroundShadow.new()
	shadow.texture = SHADOW
	shadow.scale = Vector2(BuildingArt.SCALE, BuildingArt.SCALE)
	add_child(shadow)
	sprite = Sprite2D.new()
	add_child(sprite)
	BuildingArt.place(sprite, TEXTURE)
	sprite.set_meta(&"base_scale", sprite.scale)
	visible = shown


func set_shown(on: bool) -> void:
	if on == shown:
		return
	shown = on
	visible = on
	if on and is_inside_tree():
		Fx.pop(sprite, 0.25)
		Fx.burst(get_parent(), global_position + Vector2(0, -6), &"dust", Color(0.75, 0.6, 0.45), 0.5)


func get_head_position() -> Vector2:
	return global_position + HEAD_OFFSET


## A water arc from the head to `to` (world px); `on_land` runs when it arrives.
func spray(to: Vector2, sec: float, on_land: Callable = Callable()) -> WaterArc:
	sprays += 1
	Fx.pop(sprite, 0.08)
	return WaterArc.spawn(get_parent(), get_head_position(), to, sec, on_land)
