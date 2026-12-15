extends Area2D
## v0.10 [HOME] the table with the mail-order book in your house: [E] opens the furniture
## catalog (HomeRoom.open_catalog()). A fixture: it can't be moved (GameConfig.HOME_FIXTURE_CELLS).

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	add_to_group("interactable")


func _room() -> HomeRoom:
	return get_parent() as HomeRoom


func get_interact_prompt() -> String:
	var room := _room()
	if room == null or not room.is_usable():
		return ""
	return "[E] Furniture catalog"


func interact(_player: Node) -> void:
	var room := _room()
	if room:
		room.open_catalog()


func set_highlighted(on: bool) -> void:
	sprite.self_modulate = Color(1.15, 1.15, 0.95) if on else Color.WHITE
