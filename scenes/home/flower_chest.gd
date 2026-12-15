extends Area2D
## v0.10 [HOME] the flower chest in your house: [E] opens the ChestMenu (put flowers in,
## take them out). The flowers live in GameState.get_extra(&"home")["chest"]; the chest
## stands open (flowers peeking out) while it holds any. A fixture: it can't be moved.

const CLOSED := preload("res://assets/sprites/home/hd/flower_chest_closed.png")
const OPEN := preload("res://assets/sprites/home/hd/flower_chest_open.png")

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	add_to_group("interactable")
	Events.home_changed.connect(_refresh)
	Events.game_loaded.connect(_refresh)
	Events.area_changed.connect(func(_interior: Node) -> void: _refresh())
	_refresh()


func _room() -> HomeRoom:
	return get_parent() as HomeRoom


func get_interact_prompt() -> String:
	var room := _room()
	if room == null or not room.is_usable():
		return ""
	return tr("[E] Flower chest (%d/%d)") % [GameState.get_chest_flowers(), GameState.get_chest_capacity()]


func interact(_player: Node) -> void:
	var room := _room()
	if room:
		room.open_chest()


func set_highlighted(on: bool) -> void:
	sprite.self_modulate = Color(1.15, 1.15, 0.95) if on else Color.WHITE


func _refresh() -> void:
	sprite.texture = OPEN if GameState.get_chest_flowers() > 0 else CLOSED
