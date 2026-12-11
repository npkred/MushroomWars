class_name HealthComponent
extends Node
## Reusable hit points. Add as a child of anything that can be damaged
## (player, neighbor, houses) and call take_damage().

signal health_changed(current: int, maximum: int)
signal damaged(amount: int)
signal died

@export var max_health: int = 100
var current_health: int = 100


func _ready() -> void:
	current_health = max_health


## Change max HP. Pass current = -1 to fill to full.
func setup(new_max: int, current: int = -1) -> void:
	max_health = maxi(1, new_max)
	current_health = max_health if current < 0 else clampi(current, 0, max_health)
	health_changed.emit(current_health, max_health)


func take_damage(amount: int) -> void:
	if is_dead() or amount <= 0:
		return
	current_health = maxi(0, current_health - amount)
	damaged.emit(amount)
	health_changed.emit(current_health, max_health)
	if current_health == 0:
		died.emit()


func heal(amount: int) -> void:
	current_health = mini(max_health, current_health + amount)
	health_changed.emit(current_health, max_health)


func heal_full() -> void:
	heal(max_health)


func is_dead() -> bool:
	return current_health <= 0


func get_ratio() -> float:
	return float(current_health) / float(max_health)
