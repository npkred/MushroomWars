extends Area2D
## The shopkeeper behind the counter. Talk (E) to buy and sell.


func _ready() -> void:
	add_to_group("interactable")


func get_interact_prompt() -> String:
	return "[E] Shop (buy & sell)" if TimeManager.is_day() else "\"We're closed for the night!\""


func interact(_player: Node) -> void:
	if TimeManager.is_night():
		Events.show_message.emit("Shopkeeper: \"Closed! Go protect your house!\"")
		return
	Events.open_shop_requested.emit()
