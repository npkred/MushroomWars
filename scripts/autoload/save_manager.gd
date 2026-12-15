extends Node
## Save / load to disk (autoload name: SaveManager).
##
## File: GameConfig.SAVE_PATH (user://savegame.json). "user://" is a per-user
## folder Godot manages; see docs/SAVE_SYSTEM.md for where it is on each OS.
##
## What is saved:
##   * GameState  (coins, flowers, wood, day, upgrades, weapons, village, and since v10
##                "extras": one dictionary per feature, GameState.get_extra())
##   * TimeManager (phase + time left)
##   * Progress  (daily goals, records)
##   * Arcade    (score, XP, level, perks). Medals live in their own file.
##   * the run   (v9: grudge level, strikes, nights to win, won/endless, legacy snapshot;
##                GameState.run_to_save_dict()). Legacy points live in user://legacy.json.
##   * every node in the "saveable" group. Such a node needs:
##       - a unique `save_id: String` property
##       - save_data() -> Dictionary
##       - load_data(data: Dictionary) -> void
##
## When it saves: automatically at every dawn, on F5 (quick_save),
## on "Save & Quit" and when the window is closed during play.
##
## Bump GameConfig.SAVE_VERSION when the format changes and handle old
## versions in _migrate().

## Per-node data read from disk, applied once the world scene exists.
var _pending_node_data: Dictionary = {}


func _ready() -> void:
	Events.day_started.connect(_on_day_started)


func has_save() -> bool:
	return FileAccess.file_exists(GameConfig.SAVE_PATH)


func save_game() -> bool:
	var nodes := {}
	for node in get_tree().get_nodes_in_group("saveable"):
		if node.has_method("save_data"):
			nodes[node.save_id] = node.save_data()
	var data := {
		"version": GameConfig.SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"game_state": GameState.to_save_dict(),
		"time": TimeManager.to_save_dict(),
		"progress": Progress.to_save_dict(),
		"arcade": Arcade.to_save_dict(),
		"run": GameState.run_to_save_dict(),
		"nodes": nodes,
	}
	var file := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	Events.game_saved.emit()
	return true


## Reads the save into GameState/TimeManager. Node data is applied later by
## apply_pending_node_data() once the world scene is loaded.
func load_game() -> bool:
	if not has_save():
		return false
	var text := FileAccess.get_file_as_string(GameConfig.SAVE_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Save file is corrupted: %s" % GameConfig.SAVE_PATH)
		return false
	var data: Dictionary = _migrate(parsed)
	GameState.from_save_dict(data.get("game_state", {}))
	GameState.run_from_save_dict(data.get("run", {}))
	TimeManager.from_save_dict(data.get("time", {}))
	Progress.from_save_dict(data.get("progress", {}))
	Arcade.from_save_dict(data.get("arcade", {}))
	_pending_node_data = data.get("nodes", {})
	Events.game_loaded.emit()
	return true


## A quick look at the save for the title screen, without loading it:
## {day, coins, nights_survived, best_combo, grudge, nights, won}. Empty if there is no
## (valid) save. (v9: the run's grudge level, nights to win and whether it is won.)
func peek_save() -> Dictionary:
	if not has_save():
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GameConfig.SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	parsed = _migrate(parsed)
	var gs: Dictionary = parsed.get("game_state", {})
	var records: Dictionary = parsed.get("progress", {}).get("records", {})
	var run: Dictionary = parsed.get("run", {})
	return {
		"day": int(gs.get("day_number", 1)),
		"coins": int(gs.get("coins", 0)),
		"nights_survived": int(records.get("nights_survived", 0)),
		"best_combo": int(records.get("best_combo", 0)),
		"grudge": int(run.get("grudge", 0)),
		"nights": int(run.get("nights", GameConfig.RUN_NIGHTS)),
		"won": bool(run.get("won", false)),
	}


## v0.9 RUN: copies `keys` of the current run (GameState.run_to_save_dict(); all of them
## when empty) into the existing save file, leaving everything else as it was. Main/Run
## calls it when legacy points are paid (a win, a game over) so reloading the last dawn
## save can't pay the same run twice. Returns false when there is no (valid) save.
func patch_run(keys: Array = []) -> bool:
	if not has_save():
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GameConfig.SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = _migrate(parsed)
	var run: Dictionary = data.get("run", {})
	var now := GameState.run_to_save_dict()
	for key in (now.keys() if keys.is_empty() else keys):
		run[key] = now.get(key)
	data["run"] = run
	var file := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true


func apply_pending_node_data() -> void:
	for node in get_tree().get_nodes_in_group("saveable"):
		if _pending_node_data.has(node.save_id) and node.has_method("load_data"):
			node.load_data(_pending_node_data[node.save_id])
	_pending_node_data = {}


func clear_pending() -> void:
	_pending_node_data = {}


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SAVE_PATH))


## Upgrade old save files to the current format here.
func _migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 1))
	if version < 2:
		# v1 had one whole-plot crop: {stage, progress}. v2 plants spot by spot.
		var nodes: Dictionary = data.get("nodes", {})
		var old: Dictionary = nodes.get("farm_plot_1", {})
		if old.has("stage"):
			var spots := []
			for i in FarmPlot.SPOT_CENTERS.size():
				spots.append({"stage": old.get("stage", 0), "progress": old.get("progress", 0.0), "water": 0.0})
			nodes["farm_plot_1"] = {"spots": spots}
		data["nodes"] = nodes
		data["version"] = 2
	if version < 3:
		# v3 added weapons. Old saves start with fists only.
		var gs: Dictionary = data.get("game_state", {})
		gs["owned_weapons"] = gs.get("owned_weapons", ["fists"])
		gs["equipped_weapon"] = gs.get("equipped_weapon", "fists")
		data["game_state"] = gs
		data["version"] = 3
	if version < 4:
		# v4 added wood and the village. Extra fields/trees load as new.
		var gs4: Dictionary = data.get("game_state", {})
		gs4["wood"] = gs4.get("wood", 0)
		gs4["village"] = gs4.get("village", {})
		data["game_state"] = gs4
		data["version"] = 4
	if version < 5:
		# v5 added Progress (goals, records) and golden flowers on crop spots.
		# Missing goals are rolled fresh; spots without "golden" load as normal.
		data["progress"] = data.get("progress", {})
		data["version"] = 5
	if version < 6:
		# v6 added the Arcade layer (score, XP, level, perks). Old runs start at level 1.
		data["arcade"] = data.get("arcade", {})
		data["version"] = 6
	if version < 7:
		# v7 added the village level (Town Hall) and building levels. Old villages
		# start at level 1 with every building at level 1.
		var gs7: Dictionary = data.get("game_state", {})
		gs7["village_level"] = gs7.get("village_level", 1)
		gs7["building_levels"] = gs7.get("building_levels", {})
		data["game_state"] = gs7
		data["version"] = 7
	if version < 8:
		# v8 added villager jobs (game_state.villager_jobs). Old saves get an even
		# split of every villager (GameState.from_save_dict); nothing to convert.
		data["version"] = 8
	if version < 9:
		# v9 (v0.9 RUN) added the run: grudge level, strikes, nights to win, won/endless,
		# the legacy unlocks it started with. Old saves = a grudge-0 run without legacy
		# bonuses or strikes; the Final Night is RUN_NIGHTS, or a little after the day
		# reached when the save is already that far (RUN_MIGRATION_MIN_NIGHTS_LEFT).
		var gs9: Dictionary = data.get("game_state", {})
		var day := maxi(1, int(gs9.get("day_number", 1)))
		data["run"] = {
			"grudge": 0, "strikes": 0, "strike_nights": [], "won": false, "won_by": "", "endless": false,
			"nights": maxi(GameConfig.RUN_NIGHTS, day - 1 + GameConfig.RUN_MIGRATION_MIN_NIGHTS_LEFT),
			"legacy": [], "bosses": 0, "legacy_paid": 0,
		}
		data["version"] = 9
	if version < 10:
		# v10 (v0.10) added game_state.extras: one dictionary per feature (flower kinds,
		# furniture, quests...). Old saves start with none; each feature reads defaults.
		var gs10: Dictionary = data.get("game_state", {})
		gs10["extras"] = gs10.get("extras", {})
		data["game_state"] = gs10
		data["version"] = 10
	# Next format change: add "if version < 11:" here.
	if version > GameConfig.SAVE_VERSION:
		push_warning("Save is from a newer version of the game (%d)." % version)
	return data


func _on_day_started(_day: int) -> void:
	# Deferred so houses finish their dawn repairs before we write the file.
	if TimeManager.running and not TimeManager.resuming:
		save_game.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and TimeManager.running and not GameState.is_game_over:
		save_game()
