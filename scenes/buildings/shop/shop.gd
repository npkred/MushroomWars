extends Area2D
## The SHOP tower. Interact during the day to sell flowers and buy upgrades.
## Closed at night.


func _ready() -> void:
	add_to_group("interactable")


func get_interact_prompt() -> String:
	if TimeManager.is_night():
		return "Shop is closed at night"
	return "[E] Open shop"


func interact(_player: Node) -> void:
	if TimeManager.is_night():
		Events.show_message.emit("The shop is closed at night. Go defend your house!")
		return
	Events.open_shop_requested.emit()
