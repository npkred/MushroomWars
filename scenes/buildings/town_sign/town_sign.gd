extends Area2D
## v0.10 TOWN: the town gate at the east edge (it was the "coming soon" sign; the node is
## still Overworld/YSort/TownSign). By day E takes you to the town street (TownArea, group
## "town_area", a room at GameConfig.TOWN_AREA_ORIGIN); you come back out at
## Overworld/Markers/TownOutside. Closed at night and while the tutorial runs
## (TownDirector.get_entry_problem() says why). The lanterns glow at night (Glow).
## Player 1 leads the way: co-op player 2 follows through every door by himself.

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("town_gate")


func _town() -> TownArea:
	return get_tree().get_first_node_in_group("town_area") as TownArea


## "" = the gate is open; else the line to show.
func get_problem() -> String:
	var town := _town()
	if town == null or town.director == null:
		return "The road to town is closed."
	return town.director.get_entry_problem()


func is_open() -> bool:
	return get_problem() == ""


func get_interact_prompt() -> String:
	if is_open():
		return "[E] Go to town"
	return "Town gate: closed at night" if TimeManager.is_night() else "[E] Town gate"


func interact(_player: Node) -> void:
	var problem := get_problem()
	if problem != "":
		Events.show_message.emit(problem)
		return
	var town := _town()
	Events.travel_requested.emit(town.get_entry_position(), town)


func set_highlighted(on: bool) -> void:
	sprite.modulate = Color(1.1, 1.08, 1.0) if on else Color.WHITE
	if on:
		Fx.pop(sprite, 0.03)
