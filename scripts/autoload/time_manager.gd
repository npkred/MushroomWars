extends Node
## Day / night clock (autoload name: TimeManager).
##
## DAY:   farm, sell flowers, buy upgrades. Shop is open, flowers grow.
## NIGHT: the blue neighbor attacks your house and you can raid his.
##
## Lengths live in GameConfig. Press F9 (debug_skip_phase) to skip ahead.

enum Phase { DAY, NIGHT }

var phase: Phase = Phase.DAY
var time_left: float = GameConfig.DAY_LENGTH_SEC
## Clock only ticks while a game world is running (not on the title screen).
var running: bool = false


func reset() -> void:
	phase = Phase.DAY
	time_left = GameConfig.DAY_LENGTH_SEC
	running = false


func begin() -> void:
	running = true
	if phase == Phase.DAY:
		Events.day_started.emit(GameState.day_number)
	else:
		Events.night_started.emit(GameState.day_number)


func stop() -> void:
	running = false


func _process(delta: float) -> void:
	if not running or GameState.is_game_over:
		return
	time_left -= delta
	Events.phase_time_changed.emit(maxf(time_left, 0.0), get_phase_length())
	if time_left <= 0.0:
		advance_phase()


func _unhandled_input(event: InputEvent) -> void:
	if running and OS.is_debug_build() and event.is_action_pressed("debug_skip_phase"):
		advance_phase()


func advance_phase() -> void:
	if phase == Phase.DAY:
		phase = Phase.NIGHT
		time_left = GameConfig.NIGHT_LENGTH_SEC
		Events.night_started.emit(GameState.day_number)
	else:
		GameState.day_number += 1
		phase = Phase.DAY
		time_left = GameConfig.DAY_LENGTH_SEC
		Events.day_started.emit(GameState.day_number)


func is_day() -> bool:
	return phase == Phase.DAY


func is_night() -> bool:
	return phase == Phase.NIGHT


func get_phase_length() -> float:
	return GameConfig.DAY_LENGTH_SEC if is_day() else GameConfig.NIGHT_LENGTH_SEC


func to_save_dict() -> Dictionary:
	return {"phase": int(phase), "time_left": time_left}


func from_save_dict(data: Dictionary) -> void:
	phase = int(data.get("phase", Phase.DAY)) as Phase
	time_left = float(data.get("time_left", GameConfig.DAY_LENGTH_SEC))
	running = false
