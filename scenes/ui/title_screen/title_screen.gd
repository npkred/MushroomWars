extends Control
## First screen. Continue (load save), New Game, Quit.

const MAIN_SCENE := "res://scenes/main/main.tscn"

@onready var continue_button: Button = %ContinueButton
@onready var new_game_button: Button = %NewGameButton
@onready var quit_button: Button = %QuitButton
@onready var version_label: Label = %VersionLabel


func _ready() -> void:
	get_tree().paused = false
	TimeManager.stop()
	continue_button.disabled = not SaveManager.has_save()
	continue_button.pressed.connect(_on_continue)
	new_game_button.pressed.connect(_on_new_game)
	quit_button.pressed.connect(get_tree().quit)
	version_label.text = "v%s" % ProjectSettings.get_setting("application/config/version", "0.0.0")
	(continue_button if not continue_button.disabled else new_game_button).grab_focus()


func _on_continue() -> void:
	TimeManager.reset()
	if SaveManager.load_game():
		get_tree().change_scene_to_file(MAIN_SCENE)


func _on_new_game() -> void:
	GameState.reset()
	TimeManager.reset()
	SaveManager.clear_pending()
	get_tree().change_scene_to_file(MAIN_SCENE)
