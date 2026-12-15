class_name WildUse
extends Area2D
## v0.12 WILD: a plain thing you use with E (the mine entrance, the stairs down, the mine
## cart): a pre-rendered sprite (PNG centre = the spot it stands on), an optional solid
## footprint, and two callables from its owner: `prompt_fn() -> String` ("" = nothing to do)
## and `use_fn(player)`.

var sprite: Sprite2D
var body: StaticBody2D
var prompt_fn: Callable
var use_fn: Callable


static func make(texture: Texture2D, pos: Vector2, reach: Vector2, reach_offset: Vector2 = Vector2.ZERO,
		footprint: Vector2 = Vector2.ZERO, footprint_offset: Vector2 = Vector2.ZERO) -> WildUse:
	var use := WildUse.new()
	use.position = pos
	use.collision_layer = 16
	use.collision_mask = 0
	use.monitoring = false
	use.add_to_group("interactable")
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = reach
	shape.shape = rect
	shape.position = reach_offset
	use.add_child(shape)
	use.sprite = Sprite2D.new()
	use.sprite.name = "Sprite"
	use.sprite.texture = texture
	use.sprite.scale = Vector2(0.5, 0.5)
	use.add_child(use.sprite)
	if footprint != Vector2.ZERO:
		use.body = StaticBody2D.new()
		use.body.name = "Body"
		use.body.collision_layer = 8
		use.body.collision_mask = 0
		var solid := CollisionShape2D.new()
		var solid_rect := RectangleShape2D.new()
		solid_rect.size = footprint
		solid.shape = solid_rect
		solid.position = footprint_offset
		use.body.add_child(solid)
		use.add_child(use.body)
	return use


## Shown and usable, or hidden and out of reach.
func set_active(on: bool) -> void:
	visible = on
	set_deferred("monitorable", on)
	if body:
		body.collision_layer = 8 if on else 0


func get_interact_prompt() -> String:
	return String(prompt_fn.call()) if visible and prompt_fn.is_valid() else ""


func interact(player: Node) -> void:
	if visible and use_fn.is_valid():
		use_fn.call(player)


func set_highlighted(on: bool) -> void:
	sprite.self_modulate = Color(1.15, 1.15, 1.05) if on else Color.WHITE
	if on:
		Fx.pop(sprite, 0.03)
