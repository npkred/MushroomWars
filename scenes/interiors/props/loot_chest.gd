extends Area2D
## The neighbor's coin chest. Loot it once per night (you can only get in
## at night anyway). Refills every dawn. Amount: GameState.get_chest_loot().

const CLOSED := preload("res://assets/sprites/furniture/hd/chest_closed.png")
const OPEN := preload("res://assets/sprites/furniture/hd/chest_open.png")

@onready var sprite: Sprite2D = $Sprite2D

var looted: bool = false


func _ready() -> void:
	add_to_group("interactable")
	Events.day_started.connect(func(_d: int) -> void: _set_looted(false))


func get_interact_prompt() -> String:
	return "Empty..." if looted else tr("[E] Grab his coins (+%d)") % GameState.get_chest_loot()


func interact(_player: Node) -> void:
	if looted:
		Events.show_message.emit("Already empty. He refills it every morning...")
		return
	var amount := GameState.get_chest_loot()
	GameState.add_coins(amount)
	Events.coin_burst.emit(global_position + Vector2(0, -16), amount)
	_set_looted(true)
	Events.show_message.emit(tr("You swiped %d coins from his chest!") % amount)


func _set_looted(value: bool) -> void:
	looted = value
	sprite.texture = OPEN if looted else CLOSED
