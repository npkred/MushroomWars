extends CanvasLayer
## In-game overlay: coins, flowers, day/night clock, health, prompts,
## messages, pause menu and game-over screen. Only listens to Events.

const TITLE_SCENE := "res://scenes/ui/title_screen/title_screen.tscn"
const MESSAGE_SECONDS := 3.0

@onready var coins_label: Label = %CoinsLabel
@onready var flowers_label: Label = %FlowersLabel
@onready var wood_label: Label = %WoodLabel
@onready var helpers_label: Label = %HelpersLabel
@onready var day_label: Label = %DayLabel
@onready var weapon_icon: TextureRect = %WeaponIcon
@onready var weapon_label: Label = %WeaponLabel
@onready var phase_bar: ProgressBar = %PhaseBar
@onready var player_hp_label: Label = %PlayerHpLabel
@onready var house_hp_label: Label = %HouseHpLabel
@onready var enemy_house_hp_label: Label = %EnemyHouseHpLabel
@onready var prompt_label: Label = %PromptLabel
@onready var message_label: Label = %MessageLabel
@onready var pause_panel: Control = %PausePanel
@onready var game_over_panel: Control = %GameOverPanel
@onready var game_over_reason: Label = %GameOverReason

var _message_tween: Tween


func _ready() -> void:
	Events.coins_changed.connect(func(v: int) -> void: coins_label.text = "Coins %d" % v)
	Events.flowers_changed.connect(func(v: int) -> void: flowers_label.text = "Flowers %d" % v)
	Events.wood_changed.connect(func(v: int) -> void: wood_label.text = "Wood %d" % v)
	Events.helper_hired.connect(func(_t: int, _j: int) -> void: _update_helpers_label.call_deferred())
	Events.phase_time_changed.connect(_on_phase_time_changed)
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.player_health_changed.connect(_on_player_health_changed)
	Events.house_health_changed.connect(_on_house_health_changed)
	Events.interact_prompt_changed.connect(func(t: String) -> void: prompt_label.text = t)
	Events.show_message.connect(show_message)
	Events.game_over.connect(_on_game_over)
	Events.weapon_equipped.connect(_on_weapon_equipped)
	Events.weapon_purchased.connect(_on_weapon_equipped)
	Events.upgrade_purchased.connect(func(_id: StringName, _l: int) -> void: _on_weapon_equipped(&""))
	Events.area_changed.connect(_on_area_changed)

	%ResumeButton.pressed.connect(_toggle_pause)
	%SaveQuitButton.pressed.connect(_on_save_quit)
	%LoadButton.pressed.connect(_on_load_last_save)
	%TitleButton.pressed.connect(_go_to_title)

	pause_panel.hide()
	game_over_panel.hide()
	prompt_label.text = ""
	message_label.modulate.a = 0.0
	_pull_initial_state.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not GameState.is_game_over:
		_toggle_pause()
		get_viewport().set_input_as_handled()


func show_message(text: String) -> void:
	message_label.text = text
	if _message_tween:
		_message_tween.kill()
	message_label.modulate.a = 1.0
	_message_tween = create_tween()
	_message_tween.tween_interval(MESSAGE_SECONDS)
	_message_tween.tween_property(message_label, "modulate:a", 0.0, 0.6)


## Nodes in the world were ready before the HUD, so read their values once.
func _pull_initial_state() -> void:
	coins_label.text = "Coins %d" % GameState.coins
	flowers_label.text = "Flowers %d" % GameState.flowers
	wood_label.text = "Wood %d" % GameState.wood
	_update_helpers_label()
	_update_day_label()
	_on_weapon_equipped(GameState.equipped_weapon)
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		_on_player_health_changed(player.health.current_health, player.health.max_health)
	for house: House in get_tree().get_nodes_in_group("red_house") + get_tree().get_nodes_in_group("blue_house"):
		_on_house_health_changed(house.team, house.health.current_health, house.health.max_health)
	if TimeManager.is_day():
		show_message("Day %d - plant flowers and sell them at the shop!" % GameState.day_number)
	else:
		show_message("Night %d - defend your house!" % GameState.day_number)


func _on_weapon_equipped(_id: StringName) -> void:
	var weapon := GameState.get_equipped_weapon()
	weapon_icon.texture = weapon.icon
	var hint := "  [Q]" if GameState.owned_weapons.size() > 1 else ""
	weapon_label.text = "%s (%d)%s" % [weapon.display_name, GameState.get_weapon_damage(weapon), hint]


func _on_area_changed(interior: Node) -> void:
	if interior:
		show_message(interior.display_name)


## "Helpers 2 vs 1": yours against the neighbor's minions (hidden until either has one).
func _update_helpers_label() -> void:
	var mine := get_tree().get_nodes_in_group("red_helper").size()
	var his := get_tree().get_nodes_in_group("minion").size()
	helpers_label.text = "Helpers %d vs %d" % [mine, his] if mine + his > 0 else ""


func _update_day_label() -> void:
	var phase_name := "Day" if TimeManager.is_day() else "Night"
	day_label.text = "%s %d" % [phase_name, GameState.day_number]


func _on_phase_time_changed(time_left: float, phase_length: float) -> void:
	phase_bar.value = 1.0 - time_left / phase_length


func _on_day_started(day: int) -> void:
	_update_day_label()
	show_message("Morning of day %d! Your house was patched up. (Game saved)" % day)


func _on_night_started(day: int) -> void:
	_update_day_label()
	show_message("Night %d falls... The blue neighbor is coming!" % day)


func _on_player_health_changed(current: int, maximum: int) -> void:
	player_hp_label.text = "You %d/%d" % [current, maximum]


func _on_house_health_changed(team: int, current: int, maximum: int) -> void:
	if team == GameConfig.Team.RED:
		house_hp_label.text = "House %d/%d" % [current, maximum]
	else:
		enemy_house_hp_label.text = "Blue house %d/%d" % [current, maximum]


func _toggle_pause() -> void:
	var pausing := not get_tree().paused
	get_tree().paused = pausing
	pause_panel.visible = pausing
	if pausing:
		%ResumeButton.grab_focus()


func _on_save_quit() -> void:
	SaveManager.save_game()
	_go_to_title()


func _on_game_over(reason: String) -> void:
	game_over_reason.text = reason
	game_over_panel.show()
	%LoadButton.disabled = not SaveManager.has_save()
	%LoadButton.grab_focus()
	get_tree().paused = true


func _on_load_last_save() -> void:
	get_tree().paused = false
	TimeManager.reset()
	if SaveManager.load_game():
		get_tree().reload_current_scene()
	else:
		_go_to_title()


func _go_to_title() -> void:
	get_tree().paused = false
	TimeManager.stop()
	get_tree().change_scene_to_file(TITLE_SCENE)
