extends Node
## Medals / achievements (autoload name: Medals), v0.6.
## Medals are GLOBAL: they survive new games and live in their own file
## (user://medals.json), not in the save.
##
## Contract: unlock(id), is_unlocked(id), persist (false in tests).
## Stream B2 owns this file (medal list, tracking, toasts, medals screen).

const PATH := "user://medals.json"

## false = never touch the disk (tests).
var persist: bool = true
## medal id (String) -> true
var unlocked: Dictionary = {}


func _ready() -> void:
	_load()


func is_unlocked(id: StringName) -> bool:
	return unlocked.has(String(id))


func unlock(id: StringName) -> void:
	if is_unlocked(id):
		return
	unlocked[String(id)] = true
	Events.medal_unlocked.emit(id)
	_save()


func _load() -> void:
	if not persist or not FileAccess.file_exists(PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		unlocked = parsed.get("unlocked", {})


func _save() -> void:
	if not persist:
		return
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"unlocked": unlocked}, "\t"))
