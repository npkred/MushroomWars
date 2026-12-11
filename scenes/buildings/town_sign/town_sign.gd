extends Area2D
## Sign pointing to TOWN. Placeholder for a future area (see docs/ROADMAP.md).


func _ready() -> void:
	add_to_group("interactable")


func get_interact_prompt() -> String:
	return "[E] Read sign"


func interact(_player: Node) -> void:
	Events.show_message.emit("TOWN ->  (The road to town is still being built. Coming soon!)")
