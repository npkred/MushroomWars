extends Node2D
## Root of a play session. Owns the world, the night tint, HUD and menus.
## Started from the title screen (New Game or Continue).

@onready var night_tint: CanvasModulate = $NightTint


func _ready() -> void:
	# Children are ready now, so saved node data (houses, farm) can be applied.
	SaveManager.apply_pending_node_data()
	Events.house_destroyed.connect(_on_house_destroyed)
	TimeManager.begin()
	GameState.emit_all()
	night_tint.color = _compute_tint()


func _process(_delta: float) -> void:
	night_tint.color = _compute_tint()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quick_save") and not GameState.is_game_over:
		if SaveManager.save_game():
			Events.show_message.emit("Game saved!")


func _exit_tree() -> void:
	TimeManager.stop()


## Day is bright, night is blue, with a fade during the last TWILIGHT_SEC.
func _compute_tint() -> Color:
	var fade := clampf(1.0 - TimeManager.time_left / GameConfig.TWILIGHT_SEC, 0.0, 1.0)
	if TimeManager.is_day():
		return GameConfig.DAY_TINT.lerp(GameConfig.NIGHT_TINT, fade)
	return GameConfig.NIGHT_TINT.lerp(GameConfig.DAY_TINT, fade)


func _on_house_destroyed(team: int) -> void:
	if team == GameConfig.Team.RED:
		GameState.is_game_over = true
		TimeManager.stop()
		Events.game_over.emit("The evil blue neighbor flattened your house on night %d!" % GameState.day_number)
