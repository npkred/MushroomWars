extends Node2D
## Root of a play session. Owns the world, the night tint, HUD and menus,
## and moves the player through doors (fade out, teleport, fade in).
## Started from the title screen (New Game or Continue).

@onready var night_tint: CanvasModulate = $NightTint
@onready var door_fade: ColorRect = $DoorFade/Black

var _travelling: bool = false


func _ready() -> void:
	# Children are ready now, so saved node data (houses, farm) can be applied.
	SaveManager.apply_pending_node_data()
	Events.house_destroyed.connect(_on_house_destroyed)
	Events.travel_requested.connect(_on_travel_requested)
	door_fade.color.a = 0.0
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


## Day is bright, night is blue (red under a blood moon), with a warm
## orange glow halfway through dusk and dawn. Rooms are always lit (INTERIOR_TINT).
func _compute_tint() -> Color:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player and player.current_interior:
		return GameConfig.INTERIOR_TINT
	var dark := TimeManager.get_darkness()
	var night_tint := GameConfig.NIGHT_TINT
	if GameState.is_blood_moon_night(GameState.day_number):
		night_tint = GameConfig.BLOOD_MOON_TINT
	var tint := GameConfig.DAY_TINT.lerp(night_tint, dark)
	return tint * GameConfig.DAY_TINT.lerp(GameConfig.DUSK_TINT, sin(dark * PI))


func _on_travel_requested(destination: Vector2, interior: Node) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if _travelling or player == null:
		return
	_travelling = true
	player.frozen = true
	var tween := create_tween()
	tween.tween_property(door_fade, "color:a", 1.0, GameConfig.DOOR_FADE_SEC)
	await tween.finished
	player.enter_area(interior as Interior, destination)
	night_tint.color = _compute_tint()
	tween = create_tween()
	tween.tween_property(door_fade, "color:a", 0.0, GameConfig.DOOR_FADE_SEC)
	await tween.finished
	player.frozen = false
	_travelling = false


func _on_house_destroyed(team: int) -> void:
	if team == GameConfig.Team.RED:
		GameState.is_game_over = true
		TimeManager.stop()
		Events.game_over.emit("The evil blue neighbor flattened your house on night %d!" % GameState.day_number)
