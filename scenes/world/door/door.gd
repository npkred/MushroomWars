class_name Door
extends Area2D
## A door you walk through with E (with a short fade). Two kinds:
##   * Outdoor door: `interior` points at an Interior room; you appear at its EntrySpawn.
##   * Exit door (inside a room): `is_exit = true`; you go back to the room's exit marker outdoors.
## `access` can lock it by day or by night (e.g. shop closes at night, the
## neighbor's house is only open at night).

enum Access { ALWAYS, DAY_ONLY, NIGHT_ONLY }

@export var prompt: String = "[E] Enter"
@export var interior: NodePath
@export var is_exit: bool = false
@export var access: Access = Access.ALWAYS
@export var locked_prompt: String = "Locked"
@export var locked_message: String = "It's locked."
## v0.10 [RIVAL]: shown instead of `prompt` while set and the door is open (Main/Rival
## hints that somebody lurks inside).
var prompt_override: String = ""


func _ready() -> void:
	add_to_group("interactable")


func is_open() -> bool:
	match access:
		Access.DAY_ONLY:
			return TimeManager.is_day()
		Access.NIGHT_ONLY:
			return TimeManager.is_night()
	return true


func get_interact_prompt() -> String:
	if not is_open():
		return locked_prompt
	return prompt_override if prompt_override != "" else prompt


func interact(_player: Node) -> void:
	if not is_open():
		Events.show_message.emit(locked_message)
		return
	if is_exit:
		var room := _find_my_interior()
		if room:
			Events.travel_requested.emit(room.get_exit_position(), null)
		return
	var target := get_node_or_null(interior) as Interior
	if target == null:
		push_error("Door %s has no valid interior" % get_path())
		return
	Events.travel_requested.emit(target.get_entry_position(), target)


func _find_my_interior() -> Interior:
	var node := get_parent()
	while node and not node is Interior:
		node = node.get_parent()
	return node as Interior
