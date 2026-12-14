extends Area2D
## The Town Hall notice board next to your house (v0.7). E opens the town menu
## (Events.open_town_menu_requested; Main/TownMenu: village level, population,
## buildings). The prompt shows the village level and population at a glance.


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("town_hall_board")


func get_interact_prompt() -> String:
	return tr("[E] Town Hall Lv %d  -  %d/%d villagers") % [GameState.village_level,
		GameState.get_population(), GameState.get_population_capacity()]


func interact(_player: Node) -> void:
	Events.open_town_menu_requested.emit()
