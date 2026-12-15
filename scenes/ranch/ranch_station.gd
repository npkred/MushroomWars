class_name RanchStation
extends Area2D
## v0.11 [RANCH] A thing at the ranch you use with E: the sign (opens the ranch menu, or
## sells you the pen) and the feed trough. RanchArea builds it and gives it two
## callables: `prompt_fn() -> String` and `use_fn(player)`. Art: PNG centre = where it
## stands (tools/render_v11_ranch.py).

var sprite: Sprite2D
var prompt_fn: Callable
var use_fn: Callable
var repeat: bool = false


func _init() -> void:
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.scale = Vector2(0.5, 0.5)
	add_child(sprite)


## Call before add_child(). `reach` = the size of the area E works in; `solid` = a footprint
## (Vector2.ZERO = you can walk through it).
func setup(texture: Texture2D, reach: Vector2, solid: Vector2 = Vector2.ZERO) -> void:
	sprite.texture = texture
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = reach
	shape.shape = rect
	shape.position = Vector2(0, -4)
	add_child(shape)
	if solid != Vector2.ZERO:
		var body := StaticBody2D.new()
		body.name = "Footprint"
		body.collision_layer = 8
		body.collision_mask = 0
		var solid_shape := CollisionShape2D.new()
		var solid_rect := RectangleShape2D.new()
		solid_rect.size = solid
		solid_shape.shape = solid_rect
		solid_shape.position = Vector2(0, -solid.y / 2.0)
		body.add_child(solid_shape)
		add_child(body)


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("ranch_station")


func get_interact_prompt() -> String:
	return String(prompt_fn.call()) if prompt_fn.is_valid() else ""


func can_repeat_interact() -> bool:
	return repeat


func interact(player: Node) -> void:
	if use_fn.is_valid():
		use_fn.call(player)


func set_highlighted(on: bool) -> void:
	sprite.self_modulate = Color(1.2, 1.18, 1.05) if on else Color.WHITE
