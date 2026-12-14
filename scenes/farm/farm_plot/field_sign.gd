extends Area2D
## The FOR SALE sign on a field you don't own yet (child of FarmPlot).
## E buys the next "More Farmland" level, but only for the next field in line.

## Set by the FarmPlot.
var plot: Node = null


func _ready() -> void:
	add_to_group("interactable")


func _is_next_in_line() -> bool:
	return plot != null and plot.unlock_level == GameState.get_upgrade_level(&"farm_more_fields") + 1


func get_interact_prompt() -> String:
	if _is_next_in_line():
		return tr("[E] Buy this field (%d coins)") % GameState.get_upgrade_cost(&"farm_more_fields")
	return "Field for sale (buy the one closer to the shop first)"


func interact(_player: Node) -> void:
	if not _is_next_in_line():
		Events.show_message.emit("Buy the field closer to the shop first.")
	elif not GameState.buy_upgrade(&"farm_more_fields"):
		Events.show_message.emit(tr("Not enough coins for this field (%d).") % GameState.get_upgrade_cost(&"farm_more_fields"))
