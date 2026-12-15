extends Node
## Save / load to disk (autoload name: SaveManager).
##
## Files: GameConfig.SAVE_SLOTS save slots (v0.10). Slot 1 is GameConfig.SAVE_PATH
## (user://savegame.json, the one file older versions wrote), slots 2 and 3 are
## GameConfig.SAVE_SLOT_PATH (user://savegame_2.json, ..._3.json). "user://" is a
## per-user folder Godot manages; see docs/SAVE_SYSTEM.md for where it is on each OS.
## `current_slot` is the slot this session plays: save_game(), load_game(), has_save(),
## peek_save(), patch_run() and delete_save() mean that slot unless they are given one.
## set_slot() changes it and remembers it in settings.cfg ([save] slot). Medals, records,
## legacy points and settings are NOT per slot: every slot shares them.
## Scripted (-s) runs always start on slot 1 and never touch the real settings file.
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
##       - save_data() -> Dictionary   ({} = nothing to keep, left out of the file)
##       - load_data(data: Dictionary) -> void
##       - optional: load_data_late(data: Dictionary) -> void   (v11, see below)
##
## Loading runs in two passes (v11, mid-night saves):
##   1. load_data(): Main._ready() -> apply_pending_node_data(), BEFORE TimeManager.begin()
##      announces the saved phase. For what the phase handlers must already see (crops,
##      house and building HP, where the player stands).
##   2. load_data_late(): right after every listener handled that resumed day_started /
##      night_started. For what those handlers would overwrite (the neighbor's HP and
##      place, MEGA BLUE, the raid wave that was running).
##
## When it saves: automatically at every dawn, on F5 (quick_save),
## on "Save & Quit" and when the window is closed during play.
##
## Bump GameConfig.SAVE_VERSION when the format changes and handle old
## versions in _migrate().

const SETTINGS_SECTION := "save"

## The slot this session plays (1..GameConfig.SAVE_SLOTS). Change it with set_slot().
var current_slot: int = 1
## Where the last slot is remembered. "" = nowhere (scripted runs, unless a test points
## this at its own file); the real game uses GameConfig.SETTINGS_PATH.
var settings_path: String = ""

## Per-node data read from disk, applied once the world scene exists.
var _pending_node_data: Dictionary = {}
## save_id -> data for the nodes that also have load_data_late().
var _late_node_data: Dictionary = {}


func _ready() -> void:
	Events.day_started.connect(_on_day_started)
	if not _is_scripted_run():
		settings_path = GameConfig.SETTINGS_PATH
		current_slot = read_slot_setting(settings_path)


# --- Slots ---------------------------------------------------------------------------

## The file of a slot (0 = the current one).
func slot_path(slot: int = 0) -> String:
	var n := _slot(slot)
	return GameConfig.SAVE_PATH if n <= 1 else GameConfig.SAVE_SLOT_PATH % n


## Plays `slot` from now on and remembers it for the next start of the game.
func set_slot(slot: int) -> void:
	current_slot = clampi(slot, 1, GameConfig.SAVE_SLOTS)
	if settings_path != "":
		write_slot_setting(settings_path, current_slot)


## The slots that hold a save file, lowest first.
func used_slots() -> Array[int]:
	var used: Array[int] = []
	for slot in range(1, GameConfig.SAVE_SLOTS + 1):
		if has_save(slot):
			used.append(slot)
	return used


func has_any_save() -> bool:
	return not used_slots().is_empty()


## The first slot without a save file (0 = all of them are in use).
func first_empty_slot() -> int:
	for slot in range(1, GameConfig.SAVE_SLOTS + 1):
		if not has_save(slot):
			return slot
	return 0


## The title screen calls this: when the current slot is empty but another one holds a
## run, that one (the one saved last) becomes the current slot, so CONTINUE never hides
## behind an empty slot. Returns the current slot. Scripted runs stay on their slot
## unless the test set a settings_path.
func use_best_slot() -> int:
	if has_save() or settings_path == "":
		return current_slot
	var best := 0
	var best_time := -1
	for slot in used_slots():
		var time := int(FileAccess.get_modified_time(slot_path(slot)))
		if time > best_time:
			best_time = time
			best = slot
	if best > 0:
		set_slot(best)
	return current_slot


## [save] slot from a settings file (slot 1 if there is none).
func read_slot_setting(path: String) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return 1
	return clampi(int(cfg.get_value(SETTINGS_SECTION, "slot", 1)), 1, GameConfig.SAVE_SLOTS)


## Writes [save] slot, keeping the file's other sections (volumes, keys, difficulty).
func write_slot_setting(path: String, slot: int) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SETTINGS_SECTION, "slot", slot)
	return cfg.save(path) == OK


# --- Save / load ---------------------------------------------------------------------

func has_save(slot: int = 0) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func save_game() -> bool:
	var nodes := {}
	for node in get_tree().get_nodes_in_group("saveable"):
		if node.has_method("save_data"):
			var node_data: Dictionary = node.save_data()
			if not node_data.is_empty():
				nodes[node.save_id] = node_data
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
	var file := FileAccess.open(slot_path(), FileAccess.WRITE)
	if file == null:
		push_error("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	Events.game_saved.emit()
	return true


## Reads the current slot's save into GameState/TimeManager. Node data is applied later
## by apply_pending_node_data() once the world scene is loaded.
func load_game() -> bool:
	var data := _read(current_slot)
	if data.is_empty():
		if has_save():
			push_error("Save file is corrupted: %s" % slot_path())
		return false
	GameState.from_save_dict(data.get("game_state", {}))
	GameState.run_from_save_dict(data.get("run", {}))
	TimeManager.from_save_dict(data.get("time", {}))
	Progress.from_save_dict(data.get("progress", {}))
	Arcade.from_save_dict(data.get("arcade", {}))
	_pending_node_data = data.get("nodes", {})
	_late_node_data = {}
	Events.game_loaded.emit()
	return true


## A quick look at a slot's save (0 = the current slot) for the title screen, without
## loading it: {day, coins, nights_survived, best_combo, grudge, nights, won} and, since
## v0.10, {slot, strikes, endless, at_night, saved_at}. Empty if the slot has no (valid)
## save. (v9: the run's grudge level, nights to win and whether it is won.)
func peek_save(slot: int = 0) -> Dictionary:
	var parsed := _read(slot)
	if parsed.is_empty():
		return {}
	var gs: Dictionary = parsed.get("game_state", {})
	var records: Dictionary = parsed.get("progress", {}).get("records", {})
	var run: Dictionary = parsed.get("run", {})
	var time: Dictionary = parsed.get("time", {})
	return {
		"day": int(gs.get("day_number", 1)),
		"coins": int(gs.get("coins", 0)),
		"nights_survived": int(records.get("nights_survived", 0)),
		"best_combo": int(records.get("best_combo", 0)),
		"grudge": int(run.get("grudge", 0)),
		"nights": int(run.get("nights", GameConfig.RUN_NIGHTS)),
		"won": bool(run.get("won", false)),
		"slot": _slot(slot),
		"strikes": int(run.get("strikes", 0)),
		"endless": bool(run.get("endless", false)),
		"at_night": int(time.get("phase", 0)) == int(TimeManager.Phase.NIGHT),
		"saved_at": String(parsed.get("saved_at", "")),
	}


## v0.9 RUN: copies `keys` of the current run (GameState.run_to_save_dict(); all of them
## when empty) into the current slot's save file, leaving everything else as it was.
## Main/Run calls it when legacy points are paid (a win, a game over) so reloading the
## last dawn save can't pay the same run twice. Returns false when there is no (valid) save.
func patch_run(keys: Array = []) -> bool:
	var data := _read(current_slot)
	if data.is_empty():
		return false
	var run: Dictionary = data.get("run", {})
	var now := GameState.run_to_save_dict()
	for key in (now.keys() if keys.is_empty() else keys):
		run[key] = now.get(key)
	data["run"] = run
	var file := FileAccess.open(slot_path(), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true


## Hands the loaded node data to the "saveable" nodes of the fresh world: load_data()
## right now, load_data_late() once the resumed phase signal went round (see the top).
func apply_pending_node_data() -> void:
	_late_node_data = {}
	for node in get_tree().get_nodes_in_group("saveable"):
		if not _pending_node_data.has(node.save_id):
			continue
		var node_data: Dictionary = _pending_node_data[node.save_id]
		if node.has_method("load_data"):
			node.load_data(node_data)
		if node.has_method("load_data_late"):
			_late_node_data[node.save_id] = node_data
	_pending_node_data = {}
	_watch_resumed_phase(not _late_node_data.is_empty())


func clear_pending() -> void:
	_pending_node_data = {}
	_late_node_data = {}
	_watch_resumed_phase(false)


## Deletes a slot's save file (0 = the current slot).
func delete_save(slot: int = 0) -> void:
	if has_save(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_path(slot)))


## Mid-game HP out of a node's save data ({hp, max_hp}): the saved number, or the same
## share of the new maximum when that changed since the save (another difficulty).
## Never 0: knocked-out / wrecked things are saved as such, not as 0 HP.
static func hp_from_save(data: Dictionary, max_hp: int) -> int:
	var hp := int(data.get("hp", max_hp))
	var saved_max := int(data.get("max_hp", max_hp))
	if saved_max > 0 and saved_max != max_hp:
		hp = roundi(float(hp) * float(max_hp) / float(saved_max))
	return clampi(hp, 1, maxi(1, max_hp))


# --- Internals -----------------------------------------------------------------------

func _slot(slot: int) -> int:
	return clampi(current_slot if slot <= 0 else slot, 1, GameConfig.SAVE_SLOTS)


## A slot's save, migrated to the current format. {} if there is none or it is broken.
func _read(slot: int) -> Dictionary:
	if not has_save(slot):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(slot_path(slot)))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return _migrate(parsed)


## The late pass waits for the resumed phase signal. Connected last (after every node of
## the new world connected in its _ready), so it runs after all of their handlers.
func _watch_resumed_phase(on: bool) -> void:
	for phase_signal: Signal in [Events.day_started, Events.night_started]:
		if phase_signal.is_connected(_on_resumed_phase):
			phase_signal.disconnect(_on_resumed_phase)
		if on:
			phase_signal.connect(_on_resumed_phase)


func _on_resumed_phase(_day: int) -> void:
	var late := _late_node_data
	_late_node_data = {}
	_watch_resumed_phase(false)
	# Not the phase TimeManager.begin() re-announces: the data is stale, drop it.
	if not TimeManager.resuming:
		return
	for node in get_tree().get_nodes_in_group("saveable"):
		if late.has(node.save_id) and node.has_method("load_data_late"):
			node.load_data_late(late[node.save_id])


static func _is_scripted_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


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
	if version < 11:
		# v11 (v0.10 SAVE) added mid-game node state: nodes.player, nodes.neighbor,
		# nodes.waves and nodes.site_<lot> (docs/SAVE_SYSTEM.md). Old saves have none of
		# them, and a node without data starts the old way (at spawn, full HP, wave 1):
		# nothing to convert.
		data["version"] = 11
	# Next format change: add "if version < 12:" here.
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
