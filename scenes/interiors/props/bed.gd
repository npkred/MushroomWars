extends Area2D
## Your bed. A nap heals you to full, once per day and once per night.

var _last_nap_key: int = -1


func _ready() -> void:
	add_to_group("interactable")


func _phase_key() -> int:
	return GameState.day_number * 2 + (1 if TimeManager.is_night() else 0)


func get_interact_prompt() -> String:
	return "[E] Take a nap (heal to full)" if _last_nap_key != _phase_key() else "Not sleepy yet"


func interact(player: Node) -> void:
	if _last_nap_key == _phase_key():
		Events.show_message.emit("You already napped. Come back later.")
		return
	_last_nap_key = _phase_key()
	if player.has_node("HealthComponent"):
		(player.get_node("HealthComponent") as HealthComponent).heal_full()
	Events.show_message.emit("Zzz... You feel fresh! (HP full)")
