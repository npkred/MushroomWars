extends CanvasLayer
## In-game overlay: resource chips, today's goals, the day/night clock, health
## bars, combo counter, phase banners, toasts, the dawn night report, prompts,
## messages, pause menu and game-over screen. Only listens to Events.
## v0.6: the game-over screen is the MetaOverlay's results screen (group
## "results_screen_host"); GameOverPanel here is only the fallback without it.
## The pause menu opens the medals screen / how-to-play on a layer above all.

const TITLE_SCENE := "res://scenes/ui/title_screen/title_screen.tscn"
const MESSAGE_SECONDS := 3.0
const BANNER_SECONDS := 2.6
const TOAST_SECONDS := 3.2
const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
## Pause menu popups (medals, how to play) draw above every other layer.
const POPUP_LAYER := 7
const PAUSE_TIPS := [
	"Tip: roll (Shift) right before his swing lands. No damage, pure style.",
	"Tip: hit HIS house at night. Flatten it for a fat pile of coins.",
	"Tip: every %d nights a blood moon rises: enemies hit harder but pay double.",
	"Tip: combos pay coins. Keep the hits coming.",
	"Tip: finish every daily goal for a big bonus.",
	"Tip: village huts bring helpers who farm, chop and guard for you.",
	"Tip: golden flowers are worth a lot. Harvest them fast.",
	"Tip: some medals are secret. Poke things. Do weird stuff.",
	"Tip: the neighbor gets tougher every night. So should you.",
]

@onready var coins_chip: ResourceChip = %CoinsChip
@onready var flowers_chip: ResourceChip = %FlowersChip
@onready var wood_chip: ResourceChip = %WoodChip
@onready var helpers_chip: ResourceChip = %HelpersChip
@onready var goals_panel: GoalsPanel = %Goals
@onready var toast_box: VBoxContainer = %ToastBox
@onready var clock: DayClock = %Clock
@onready var player_bar: StatBar = %PlayerBar
@onready var house_bar: StatBar = %HouseBar
@onready var enemy_house_bar: StatBar = %EnemyHouseBar
@onready var combo: ComboCounter = %Combo
@onready var night_report: NightReport = %NightReport
@onready var weapon_icon: TextureRect = %WeaponIcon
@onready var weapon_label: Label = %WeaponLabel
@onready var weapon_hint: Label = %WeaponHint
@onready var prompt_panel: Control = %PromptPanel
@onready var prompt_label: Label = %PromptLabel
@onready var message_panel: Control = %MessagePanel
@onready var message_label: Label = %MessageLabel
@onready var phase_banner: Control = %PhaseBanner
@onready var phase_title: Label = %PhaseTitle
@onready var phase_subtitle: Label = %PhaseSubtitle
@onready var pause_panel: Control = %PausePanel
@onready var pause_dim: Control = %PauseDim
@onready var game_over_panel: Control = %GameOverPanel
@onready var game_over_reason: Label = %GameOverReason

var _message_tween: Tween
var _banner_tween: Tween
## Medals screen / how to play opened from the pause menu (null = none).
var _popup_layer: CanvasLayer
var _tip_index: int = -1


func _ready() -> void:
	Events.coins_changed.connect(func(v: int) -> void: coins_chip.set_value(v))
	Events.flowers_changed.connect(func(v: int) -> void: flowers_chip.set_value(v))
	Events.wood_changed.connect(func(v: int) -> void: wood_chip.set_value(v))
	Events.helper_hired.connect(func(_t: int, _j: int) -> void: _update_helpers.call_deferred())
	Events.phase_time_changed.connect(_on_phase_time_changed)
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.player_health_changed.connect(func(c: int, m: int) -> void: player_bar.set_values(c, m))
	Events.house_health_changed.connect(_on_house_health_changed)
	Events.interact_prompt_changed.connect(_on_prompt_changed)
	Events.show_message.connect(show_message)
	Events.game_over.connect(_on_game_over)
	Events.weapon_equipped.connect(_on_weapon_equipped)
	Events.weapon_purchased.connect(_on_weapon_equipped)
	Events.upgrade_purchased.connect(func(_id: StringName, _l: int) -> void: _on_weapon_equipped(&""))
	Events.area_changed.connect(_on_area_changed)
	Events.goals_changed.connect(_refresh_goals)
	Events.goal_completed.connect(_on_goal_completed)
	Events.goals_swept.connect(_on_goals_swept)
	Events.combo_changed.connect(combo.show_count)
	Events.night_report_ready.connect(night_report.show_report)

	%ResumeButton.pressed.connect(_toggle_pause)
	%SaveQuitButton.pressed.connect(_on_save_quit)
	%MedalsButton.pressed.connect(_open_popup.bind(&"medals"))
	%HowToButton.pressed.connect(_open_popup.bind(&"how_to"))
	%LoadButton.pressed.connect(_on_load_last_save)
	%TitleButton.pressed.connect(_go_to_title)
	_style_pause_menu()

	pause_panel.hide()
	pause_dim.hide()
	game_over_panel.hide()
	prompt_panel.hide()
	message_panel.hide()
	phase_banner.hide()
	_pull_initial_state.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not GameState.is_game_over and _popup_layer == null:
		_toggle_pause()
		get_viewport().set_input_as_handled()


func show_message(text: String) -> void:
	message_label.text = text
	if _message_tween:
		_message_tween.kill()
	message_panel.show()
	message_panel.modulate.a = 0.0
	message_panel.pivot_offset = message_panel.size / 2.0
	message_panel.scale = Vector2(0.85, 0.85)
	_message_tween = create_tween()
	_message_tween.set_parallel(true)
	_message_tween.tween_property(message_panel, "modulate:a", 1.0, 0.12)
	_message_tween.tween_property(message_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_message_tween.chain().tween_interval(MESSAGE_SECONDS)
	_message_tween.chain().tween_property(message_panel, "modulate:a", 0.0, 0.5)
	_message_tween.chain().tween_callback(message_panel.hide)


## Big centred "NIGHT 4" title with a subtitle; slams in, then fades away.
func show_banner(title: String, subtitle: String, color: Color) -> void:
	phase_title.text = title
	phase_title.add_theme_color_override("font_color", color)
	phase_subtitle.text = subtitle
	if _banner_tween:
		_banner_tween.kill()
	phase_banner.show()
	phase_banner.pivot_offset = phase_banner.size / 2.0
	phase_banner.scale = Vector2(2.2, 2.2)
	phase_banner.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(phase_banner, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_property(phase_banner, "modulate:a", 1.0, 0.15)
	_banner_tween.chain().tween_interval(BANNER_SECONDS)
	_banner_tween.chain().tween_property(phase_banner, "modulate:a", 0.0, 0.6)
	_banner_tween.chain().tween_callback(phase_banner.hide)


## Small slide-in note under the goals list ("GOAL! Water 6 plants +8").
func show_toast(text: String, color: Color, big: bool = false) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"ChipPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", TITLE_FONT)
	label.add_theme_font_size_override("font_size", 30 if big else 24)
	label.add_theme_color_override("font_color", color)
	panel.add_child(label)
	toast_box.add_child(panel)
	panel.modulate.a = 0.0
	var tween := panel.create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.15)
	tween.tween_interval(TOAST_SECONDS)
	tween.tween_property(panel, "modulate:a", 0.0, 0.4)
	tween.tween_callback(panel.queue_free)
	# Keep the stack short.
	while toast_box.get_child_count() > 3:
		var old := toast_box.get_child(0)
		toast_box.remove_child(old)
		old.queue_free()


## Nodes in the world were ready before the HUD, so read their values once.
func _pull_initial_state() -> void:
	coins_chip.set_value(GameState.coins, false)
	flowers_chip.set_value(GameState.flowers, false)
	wood_chip.set_value(GameState.wood, false)
	_update_helpers()
	_refresh_goals()
	_on_weapon_equipped(GameState.equipped_weapon)
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		player_bar.set_values(player.health.current_health, player.health.max_health)
	for house: House in get_tree().get_nodes_in_group("red_house") + get_tree().get_nodes_in_group("blue_house"):
		_on_house_health_changed(house.team, house.health.current_health, house.health.max_health)
	_on_phase_time_changed(TimeManager.time_left, TimeManager.get_phase_length())
	if TimeManager.is_day():
		show_banner("DAY %d" % GameState.day_number, "Plant, water, harvest, sell!", Color(1, 0.9, 0.5))
	else:
		_on_night_started(GameState.day_number, true)


func _refresh_goals() -> void:
	goals_panel.set_goals(Progress.goals, Progress.swept)


func _on_goal_completed(text: String, reward: int) -> void:
	show_toast("GOAL!  %s  +%d" % [text, reward], Color(0.6, 1, 0.5))


func _on_goals_swept(bonus: int) -> void:
	show_toast("ALL GOALS DONE!  +%d" % bonus, Color(1, 0.85, 0.3), true)


func _on_weapon_equipped(_id: StringName) -> void:
	var weapon := GameState.get_equipped_weapon()
	weapon_icon.texture = weapon.icon
	weapon_label.text = "%s  %d" % [weapon.display_name, GameState.get_weapon_damage(weapon)]
	var hint := "Space attack  -  Shift roll"
	if GameState.owned_weapons.size() > 1:
		hint += "  -  Q swap"
	weapon_hint.text = hint


func _on_area_changed(interior: Node) -> void:
	if interior:
		show_message(interior.display_name)


func _on_prompt_changed(text: String) -> void:
	prompt_label.text = text
	prompt_panel.visible = not text.is_empty()
	# Re-centre: the panel shrinks/grows with its text.
	prompt_panel.reset_size()


## "2 vs 1": your helpers against the neighbor's minions (hidden until either has one).
func _update_helpers() -> void:
	if not is_inside_tree():
		return
	var mine := get_tree().get_nodes_in_group("red_helper").size()
	var his := get_tree().get_nodes_in_group("minion").size()
	helpers_chip.visible = mine + his > 0
	helpers_chip.set_text("%d vs %d" % [mine, his])


func _on_phase_time_changed(time_left: float, _phase_length: float) -> void:
	clock.set_state(TimeManager.is_day(), TimeManager.get_phase_progress(), TimeManager.get_darkness(),
			GameState.day_number, GameState.is_blood_moon(), time_left)


func _on_day_started(day: int) -> void:
	if TimeManager.resuming:
		return
	show_banner("DAY %d" % day, "Your house was patched up. Game saved!", Color(1, 0.9, 0.5))


func _on_night_started(day: int, force: bool = false) -> void:
	_update_helpers.call_deferred()
	if TimeManager.resuming and not force:
		return
	if GameState.is_blood_moon_night(day):
		show_banner("BLOOD MOON", "Enemies hit harder... and pay double!", Color(1, 0.3, 0.3))
	else:
		show_banner("NIGHT %d" % day, "Defend your house - raid his!", Color(0.65, 0.75, 1))


func _on_house_health_changed(team: int, current: int, maximum: int) -> void:
	if team == GameConfig.Team.RED:
		house_bar.set_values(current, maximum)
	else:
		enemy_house_bar.set_values(current, maximum)


func _toggle_pause() -> void:
	var pausing := not pause_panel.visible
	# Something else paused the game (shop, perk cards): leave it alone.
	if pausing and get_tree().paused:
		return
	get_tree().paused = pausing
	pause_panel.visible = pausing
	pause_dim.visible = pausing
	if pausing:
		_refresh_pause_info()
		pause_panel.pivot_offset = pause_panel.size / 2.0
		pause_panel.scale = Vector2(0.7, 0.7)
		pause_panel.modulate.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(pause_panel, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(pause_panel, "modulate:a", 1.0, 0.12)
		%ResumeButton.grab_focus()


func _style_pause_menu() -> void:
	pause_panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.GOLD.darkened(0.3), Color(0.14, 0.1, 0.08, 0.97), 28, 6))
	MetaStyle.style_button(%ResumeButton, MetaStyle.GREEN, 44, 22)
	MetaStyle.style_button(%MedalsButton, MetaStyle.YELLOW, 32, 18)
	MetaStyle.style_button(%HowToButton, MetaStyle.BLUE, 32, 18)
	MetaStyle.style_button(%SaveQuitButton, MetaStyle.RED, 28, 18)


## Day, score, level, medals + a (different) tip every time you pause.
func _refresh_pause_info() -> void:
	var night := "Night" if TimeManager.is_night() else "Day"
	%PauseStats.text = "%s %d   -   Score %s   -   Level %d   -   Medals %d/%d" % [night, GameState.day_number,
			MetaStyle.thousands(Arcade.score), Arcade.level, Medals.get_unlocked_count(), MedalCatalog.size()]
	_tip_index = (_tip_index + 1 + randi() % (PAUSE_TIPS.size() - 1)) % PAUSE_TIPS.size()
	var tip: String = PAUSE_TIPS[_tip_index]
	%PauseTip.text = tip % GameConfig.BLOOD_MOON_EVERY if tip.contains("%d") else tip


## Medals screen / how to play over the pause menu, on their own top layer.
func _open_popup(kind: StringName) -> void:
	if _popup_layer:
		return
	_popup_layer = CanvasLayer.new()
	_popup_layer.layer = POPUP_LAYER
	_popup_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_popup_layer)
	var screen: Control = MedalsScreen.create() if kind == &"medals" else HowToPlay.create()
	var back_to: Control = %MedalsButton if kind == &"medals" else %HowToButton
	screen.tree_exited.connect(func() -> void:
		if is_instance_valid(_popup_layer):
			_popup_layer.queue_free()
		_popup_layer = null
		if pause_panel.visible and back_to.is_inside_tree():
			back_to.grab_focus())
	_popup_layer.add_child(screen)


func _on_save_quit() -> void:
	if TimeManager.is_night():
		Medals.bump("rage_quits")  # secret medal: quitting mid-night
	SaveManager.save_game()
	_go_to_title()


func _on_game_over(reason: String) -> void:
	pause_panel.hide()
	pause_dim.hide()
	if _popup_layer:
		_popup_layer.queue_free()
		_popup_layer = null
	get_tree().paused = true
	# The MetaOverlay shows the results screen (PLAY AGAIN / NEW GAME / TITLE).
	if get_tree().get_first_node_in_group("results_screen_host"):
		return
	game_over_reason.text = reason
	game_over_panel.show()
	%LoadButton.disabled = not SaveManager.has_save()
	%LoadButton.grab_focus()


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
