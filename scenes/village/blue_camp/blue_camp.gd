extends Node2D
## The neighbor's side of the arms race: his helper huts and his minions.
## At dawn (and when the world loads) he hires up to
## GameState.get_neighbor_helper_count() minions: one hut appears per minion.
## So when you build a hut, he answers the next morning.
##
## Children: Hut1, Hut2, Hut3... (Sprite2D + Body), shown as he hires.

const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")

var minions: Array[Helper] = []


func _ready() -> void:
	add_to_group("blue_camp")
	Events.day_started.connect(func(_day: int) -> void: hire_up_to_target(true))
	for hut in _huts():
		_show_hut(hut, false)
	hire_up_to_target.call_deferred(false)


func _huts() -> Array[Node2D]:
	var list: Array[Node2D] = []
	for child in get_children():
		if child.name.begins_with("Hut"):
			list.append(child)
	return list


func _show_hut(hut: Node2D, on: bool) -> void:
	hut.visible = on
	(hut.get_node("Body") as StaticBody2D).collision_layer = 8 if on else 0


func hire_up_to_target(announce: bool) -> void:
	var huts := _huts()
	var target := mini(GameState.get_neighbor_helper_count(), huts.size())
	var hired := 0
	while minions.size() < target:
		var hut := huts[minions.size()]
		_show_hut(hut, true)
		var minion := HELPER_SCENE.instantiate() as Helper
		minion.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, hut.global_position + Vector2(0, 26), minions.size())
		get_parent().add_child(minion)
		minions.append(minion)
		if announce:
			Fx.pop(hut, 0.25)
		Events.helper_hired.emit(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION)
		hired += 1
	if announce and hired > 0:
		Events.show_message.emit("The blue neighbor hired %s! He has %d now." % ["a minion" if hired == 1 else "%d minions" % hired, minions.size()])
