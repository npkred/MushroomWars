class_name CraftStation
extends Area2D
## v0.12 CRAFT: the workbench or the cooking pot in the craft yard (built by CraftYard).
## An interactable (layer 16; E opens its recipes through the CraftDirector), solid at its
## base (layer 4 footprint), in group "workstation". Inert while the tutorial runs.
## Art: tools/render_v11_craft.py (PNG centre = the spot it stands on, shadow baked in).

var station: StringName = &"bench"
var prompt: String = ""
var sprite: Sprite2D

var _steam: CPUParticles2D


## Call before add_child().
func setup(p_station: StringName, p_prompt: String, texture: Texture2D, footprint: Vector2) -> void:
	station = p_station
	prompt = p_prompt
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	sprite = Sprite2D.new()
	sprite.name = "Sprite2D"
	sprite.texture = texture
	sprite.scale = Vector2(0.5, 0.5)
	add_child(sprite)
	var reach := CollisionShape2D.new()
	var reach_shape := RectangleShape2D.new()
	reach_shape.size = Vector2(footprint.x + 40.0, footprint.y + 70.0)
	reach.shape = reach_shape
	reach.position = Vector2(0, -footprint.y / 2.0)
	add_child(reach)
	var body := StaticBody2D.new()
	body.name = "Footprint"
	body.collision_layer = 8
	body.collision_mask = 0
	var solid := CollisionShape2D.new()
	var solid_shape := RectangleShape2D.new()
	solid_shape.size = footprint
	solid.shape = solid_shape
	solid.position = Vector2(0, -footprint.y / 2.0)
	body.add_child(solid)
	add_child(body)
	if station == &"pot":
		_steam = CPUParticles2D.new()
		_steam.name = "Steam"
		_steam.texture = preload("res://assets/sprites/fx/puff.png")
		_steam.amount = 5
		_steam.lifetime = 1.6
		_steam.position = Vector2(0, -34)
		_steam.direction = Vector2(0, -1)
		_steam.spread = 18.0
		_steam.gravity = Vector2.ZERO
		_steam.initial_velocity_min = 10.0
		_steam.initial_velocity_max = 18.0
		_steam.scale_amount_min = 0.12
		_steam.scale_amount_max = 0.22
		_steam.color = Color(1, 1, 1, 0.35)
		add_child(_steam)


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("workstation")


func get_interact_prompt() -> String:
	return "" if _tutorial_active() else prompt


func interact(_player: Node) -> void:
	var director := get_tree().get_first_node_in_group("craft_director")
	if director:
		director.open_station(station)


func set_highlighted(on: bool) -> void:
	if sprite == null:
		return
	sprite.modulate = Color(1.12, 1.1, 1.02) if on else Color.WHITE
	if on:
		Fx.pop(sprite, 0.035)


func _tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()
