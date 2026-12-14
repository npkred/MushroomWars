extends CanvasLayer
## In-game overlay: resource chips, today's goals, the day/night clock, health
## bars, combo counter, phase banners, toasts, the dawn night report, prompts,
## messages, pause menu and game-over screen. Only listens to Events.
## v0.6: the game-over screen is the MetaOverlay's results screen (group
## "results_screen_host"); GameOverPanel here is only the fallback without it.
## The pause menu opens the medals screen / how-to-play on a layer above all.
## v0.9 [ONB]: less clutter. Big banners queue (one at a time, Events.banner_requested
## too), toasts dedupe + queue (max GameConfig.ONB_TOAST_MAX on screen), messages stay
## at least ONB_MESSAGE_MIN_SEC (then queue) and drop below the tutorial bubble, "under
## attack" alerts are rate-limited overall. HudReveal (child) hides late parts in a new
## game and pops them in; the controls line follows the device (Controls.prompt());
## the pause menu gets SKIP TUTORIAL while the tutorial runs. Group "hud":
## get_part_rect(part) for the tutorial's arrows, is_pause_menu_open().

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
@onready var weapon_card: WeaponCard = %WeaponCard
@onready var wave_badge: WaveBadge = %WaveBadge
@onready var village_chip: ResourceChip = %VillageChip
@onready var population_chip: ResourceChip = %PopulationChip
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
## site_id -> last "under attack" alert time (msec), so alerts don't spam.
var _attack_alerts := {}
var _building_hp := {}
## v0.9 [ONB] clutter control.
var reveal: HudReveal
var _banner_queue: Array = []
var _banner_busy: bool = false
var _toast_queue: Array = []
## toast text -> msec it was last shown (dedupe).
var _toast_recent := {}
var _last_attack_alert: int = -100000
var _message_queue: Array[String] = []
var _message_shown_at: int = -100000
## What the HUD itself wants for the population / helpers chips (before the reveal).
var _population_wanted: bool = false


func _ready() -> void:
	add_to_group("hud")
	reveal = HudReveal.new()
	reveal.name = "HudReveal"
	reveal.resolver = _part_controls
	add_child(reveal)
	Events.banner_requested.connect(show_banner)
	Events.input_device_changed.connect(func(player: int, _pad: bool) -> void:
		if player == 1:
			_refresh_controls_hint())
	Events.tutorial_step_changed.connect(func(_s: StringName, _i: int, _n: int) -> void: _refresh_skip_button())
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
	Events.village_level_changed.connect(_on_village_level_changed)
	Events.population_changed.connect(_on_population_changed)
	Events.building_wrecked.connect(_on_building_wrecked)
	Events.building_health_changed.connect(_on_building_health_changed)
	Events.building_repaired.connect(func(id: String) -> void: _building_hp.erase(id))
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
	%SettingsButton.pressed.connect(_open_popup.bind(&"settings"))
	%LoadButton.pressed.connect(_on_load_last_save)
	%TitleButton.pressed.connect(_go_to_title)
	%SkipTutorialButton.pressed.connect(_on_skip_tutorial)
	_style_pause_menu()
	_refresh_controls_hint()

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


## A message; one that arrives while another is fresh waits its turn (queue of 3).
func show_message(text: String) -> void:
	var now := Time.get_ticks_msec()
	if message_panel.visible and text == message_label.text:
		_message_shown_at = now
		_show_message_now(text)
		return
	if message_panel.visible and now - _message_shown_at < int(GameConfig.ONB_MESSAGE_MIN_SEC * 1000.0):
		if not _message_queue.has(text):
			_message_queue.append(text)
			while _message_queue.size() > GameConfig.ONB_MESSAGE_QUEUE_MAX:
				_message_queue.pop_front()
		return
	_show_message_now(text)


func _process(_delta: float) -> void:
	if not _message_queue.is_empty() and (not message_panel.visible
			or Time.get_ticks_msec() - _message_shown_at >= int(GameConfig.ONB_MESSAGE_MIN_SEC * 1000.0)):
		_show_message_now(_message_queue.pop_front())


func _show_message_now(text: String) -> void:
	_message_shown_at = Time.get_ticks_msec()
	message_label.text = text
	if _message_tween:
		_message_tween.kill()
	# Below the tutorial bubble when it sits at the top of the screen.
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	var below: float = tutorial.get_top_bubble_bottom() if tutorial and tutorial.has_method("get_top_bubble_bottom") else 0.0
	message_panel.offset_top = maxf(224.0, below + 14.0)
	message_panel.offset_bottom = message_panel.offset_top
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


## Big centred "NIGHT 4" title with a subtitle; slams in, then fades away. One at a
## time: a banner that arrives while another shows waits (the same title twice = once).
func show_banner(title: String, subtitle: String, color: Color) -> void:
	if _banner_busy:
		if (phase_title.text == title and phase_banner.visible) or _banner_queue.any(func(b: Array) -> bool: return b[0] == title):
			return
		_banner_queue.append([title, subtitle, color])
		while _banner_queue.size() > GameConfig.ONB_BANNER_QUEUE_MAX:
			_banner_queue.pop_front()
		return
	_play_banner(title, subtitle, color)


func is_banner_busy() -> bool:
	return _banner_busy


func _play_banner(title: String, subtitle: String, color: Color) -> void:
	_banner_busy = true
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
	# Shorter when another banner waits.
	_banner_tween.chain().tween_interval(BANNER_SECONDS if _banner_queue.is_empty() else BANNER_SECONDS * 0.6)
	_banner_tween.chain().tween_property(phase_banner, "modulate:a", 0.0, 0.6)
	_banner_tween.chain().tween_callback(_on_banner_done)


func _on_banner_done() -> void:
	phase_banner.hide()
	_banner_busy = false
	if not _banner_queue.is_empty():
		var b: Array = _banner_queue.pop_front()
		_play_banner(b[0], b[1], b[2])


## Small slide-in note under the goals list ("GOAL! Water 6 plants +8"). The same text
## again soon only bumps the one on screen; with ONB_TOAST_MAX up, new ones wait.
func show_toast(text: String, color: Color, big: bool = false) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_toast_recent.get(text, -100000)) < int(GameConfig.ONB_TOAST_DEDUPE_SEC * 1000.0):
		for panel in toast_box.get_children():
			if not panel.is_queued_for_deletion() and (panel.get_child(0) as Label).text == text:
				panel.scale = Vector2(1.12, 1.12)
				panel.pivot_offset = panel.size / 2.0
				panel.create_tween().tween_property(panel, "scale", Vector2.ONE, 0.2)
				return
		if _toast_queue.any(func(q: Array) -> bool: return q[0] == text):
			return
	if _live_toasts() >= GameConfig.ONB_TOAST_MAX and big:
		# Big ones (wrecked!, Town Hall LV) never wait: the oldest toast makes room.
		for old in toast_box.get_children():
			if not old.is_queued_for_deletion():
				toast_box.remove_child(old)
				old.queue_free()
				break
	elif _live_toasts() >= GameConfig.ONB_TOAST_MAX:
		_toast_queue.append([text, color, big])
		while _toast_queue.size() > GameConfig.ONB_TOAST_QUEUE_MAX:
			_toast_queue.pop_front()
		return
	_toast_recent[text] = now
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
	tween.tween_callback(func() -> void:
		panel.queue_free()
		_next_toast.call_deferred())
	# Keep the stack short (safety net; the queue above normally keeps it there).
	while toast_box.get_child_count() > GameConfig.ONB_TOAST_MAX + 1:
		var old := toast_box.get_child(0)
		toast_box.remove_child(old)
		old.queue_free()


func _live_toasts() -> int:
	var n := 0
	for c in toast_box.get_children():
		if not c.is_queued_for_deletion():
			n += 1
	return n


func _next_toast() -> void:
	if _toast_queue.is_empty() or not is_inside_tree() or _live_toasts() >= GameConfig.ONB_TOAST_MAX:
		return
	var q: Array = _toast_queue.pop_front()
	show_toast(q[0], q[1], q[2])


## Nodes in the world were ready before the HUD, so read their values once.
func _pull_initial_state() -> void:
	coins_chip.set_value(GameState.coins, false)
	flowers_chip.set_value(GameState.flowers, false)
	wood_chip.set_value(GameState.wood, false)
	_update_helpers()
	_refresh_goals()
	weapon_card.refresh()
	_on_village_level_changed(GameState.village_level, false)
	if not _population_wanted:
		reveal.set_wanted(population_chip, false)
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		player_bar.set_values(player.health.current_health, player.health.max_health)
	for house: House in get_tree().get_nodes_in_group("red_house") + get_tree().get_nodes_in_group("blue_house"):
		_on_house_health_changed(house.team, house.health.current_health, house.health.max_health)
	_on_phase_time_changed(TimeManager.time_left, TimeManager.get_phase_length())
	if TimeManager.is_day():
		show_banner(tr("DAY %d") % GameState.day_number, "Plant, water, harvest, sell!", Color(1, 0.9, 0.5))
	else:
		_on_night_started(GameState.day_number, true)


func _refresh_goals() -> void:
	goals_panel.set_goals(Progress.goals, Progress.swept)


func _on_goal_completed(text: String, reward: int) -> void:
	show_toast(tr("GOAL!  %s  +%d") % [text, reward], Color(0.6, 1, 0.5))


func _on_goals_swept(bonus: int) -> void:
	show_toast(tr("ALL GOALS DONE!  +%d") % bonus, Color(1, 0.85, 0.3), true)


func _on_village_level_changed(level: int, upgraded: bool) -> void:
	village_chip.set_text(tr("LV %d") % level)
	if upgraded:
		village_chip.bump(village_chip.gain_color)
		show_toast(tr("TOWN HALL LV %d!") % level, Color(1, 0.85, 0.3), true)


func _on_population_changed(team: int, count: int, capacity: int) -> void:
	if team != GameConfig.Team.RED:
		return
	_population_wanted = count > 0 or capacity > 0
	reveal.set_wanted(population_chip, _population_wanted)
	population_chip.set_text("%d/%d" % [count, capacity] if capacity > 0 else str(count))


func _building_name(site_id: String) -> String:
	var data := GameState.get_building_at(site_id)
	return tr(data.display_name if data else "A building")


func _on_building_wrecked(site_id: String) -> void:
	show_toast(tr("%s WRECKED!") % _building_name(site_id).to_upper(), Color(1, 0.4, 0.32), true)


## "Guard Hut is under attack!" once in a while when a building loses HP.
func _on_building_health_changed(site_id: String, current: int, _maximum: int) -> void:
	var before: int = _building_hp.get(site_id, current)
	_building_hp[site_id] = current
	if current >= before or current <= 0:
		return
	var now := Time.get_ticks_msec()
	if now - int(_attack_alerts.get(site_id, -100000)) < int(GameConfig.U1_ATTACK_ALERT_SEC * 1000.0):
		return
	if now - _last_attack_alert < int(GameConfig.ONB_ATTACK_ALERT_GLOBAL_SEC * 1000.0):
		return
	_attack_alerts[site_id] = now
	_last_attack_alert = now
	show_toast(tr("%s is under attack!") % _building_name(site_id), Color(1, 0.7, 0.35))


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
	reveal.set_wanted(helpers_chip, mine + his > 0)
	helpers_chip.set_text(tr("%d vs %d") % [mine, his])


func _on_phase_time_changed(time_left: float, _phase_length: float) -> void:
	clock.set_state(TimeManager.is_day(), TimeManager.get_phase_progress(), TimeManager.get_darkness(),
			GameState.day_number, GameState.is_blood_moon(), time_left)


func _on_day_started(day: int) -> void:
	if TimeManager.resuming:
		return
	show_banner(tr("DAY %d") % day, "Your house was patched up. Game saved!", Color(1, 0.9, 0.5))


func _on_night_started(day: int, force: bool = false) -> void:
	_update_helpers.call_deferred()
	if TimeManager.resuming and not force:
		return
	if GameState.is_final_night(day):
		show_banner("FINAL NIGHT", "MEGA BLUE and one more raid wave. Hold on!", Color(1, 0.55, 0.2))
	elif GameState.is_blood_moon_night(day):
		show_banner("BLOOD MOON", "Enemies hit harder... and pay double!", Color(1, 0.3, 0.3))
	else:
		show_banner(tr("NIGHT %d") % day, "Defend your house - raid his!", Color(0.65, 0.75, 1))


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
	Events.menu_visibility_changed.emit(pausing)
	if pausing:
		_refresh_pause_info()
		_refresh_skip_button()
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
	MetaStyle.style_button(%SettingsButton, MetaStyle.PURPLE, 32, 18)
	MetaStyle.style_button(%SaveQuitButton, MetaStyle.RED, 28, 18)
	MetaStyle.style_button(%SkipTutorialButton, Color(0.45, 0.4, 0.5), 24, 18)


## Day, score, level, medals + a (different) tip every time you pause.
func _refresh_pause_info() -> void:
	var night := tr("Night") if TimeManager.is_night() else tr("Day")
	%PauseStats.text = tr("%s %d   -   Score %s   -   Level %d   -   Medals %d/%d") % [night, GameState.day_number,
			MetaStyle.thousands(Arcade.score), Arcade.level, Medals.get_unlocked_count(), MedalCatalog.size()]
	_tip_index = (_tip_index + 1 + randi() % (PAUSE_TIPS.size() - 1)) % PAUSE_TIPS.size()
	var tip: String = PAUSE_TIPS[_tip_index]
	%PauseTip.text = tr(tip) % GameState.get_blood_moon_every() if tip.contains("%d") else tip


## Medals screen / how to play over the pause menu, on their own top layer.
func _open_popup(kind: StringName) -> void:
	if _popup_layer:
		return
	_popup_layer = CanvasLayer.new()
	_popup_layer.layer = POPUP_LAYER
	_popup_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_popup_layer)
	var screen: Control
	var back_to: Control
	match kind:
		&"medals":
			screen = MedalsScreen.create()
			back_to = %MedalsButton
		&"settings":
			screen = SettingsPanel.create()
			back_to = %SettingsButton
		_:
			screen = HowToPlay.create()
			back_to = %HowToButton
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


# --- v0.9 [ONB] onboarding hooks ----------------------------------------------------------

## The pause menu (or one of its popups) is up: the tutorial hides its bubble.
func is_pause_menu_open() -> bool:
	return pause_panel.visible or _popup_layer != null


## Screen rect of a HUD widget for the tutorial's arrow (Rect2() = hidden / unknown).
## Parts: coins, flowers, wood, village, clock, wave, player_bar, house_bar, enemy_bar,
## goals, weapon, prompt.
func get_part_rect(part: StringName) -> Rect2:
	var c: Control = null
	match part:
		&"coins": c = coins_chip
		&"flowers": c = flowers_chip
		&"wood": c = wood_chip
		&"village": c = village_chip
		&"clock": c = clock
		&"wave": c = wave_badge
		&"player_bar": c = player_bar
		&"house_bar": c = house_bar
		&"enemy_bar": c = enemy_house_bar
		&"goals": c = goals_panel
		&"weapon": c = weapon_card
		&"prompt": c = prompt_panel
	if c == null or not c.is_visible_in_tree():
		return Rect2()
	return c.get_global_rect()


## The controls of a HudReveal part (the score panel and XP bar live in the ArcadeOverlay).
func _part_controls(part: StringName) -> Array:
	match part:
		&"flowers": return [flowers_chip]
		&"wood": return [wood_chip]
		&"bars": return [house_bar, enemy_house_bar]
		&"weapon": return [weapon_card]
		&"goals": return [goals_panel]
		&"village": return [village_chip, population_chip, helpers_chip]
		&"hint": return [get_node("ControlsHint")]
		&"score":
			var out: Array = []
			var main := get_parent()
			for path in ["ArcadeOverlay/Root/ScorePanel", "ArcadeOverlay/Root/XpBar"]:
				var n := main.get_node_or_null(path) if main else null
				if n is Control:
					out.append(n)
			return out
	return []


## The bottom line of controls, for the keyboard or the gamepad (whichever player 1 uses).
func _refresh_controls_hint() -> void:
	var hint := get_node_or_null("ControlsHint") as Label
	if hint == null:
		return
	var p := func(action: StringName) -> String:
		var s := Controls.prompt(action)
		return "Esc" if s == "Escape" else s
	if Controls.using_pad(1):
		hint.text = tr("L-stick move   R-stick aim   %s attack   %s reload   %s weapon   %s roll   %s interact   %s town   %s pause") % [
			p.call(&"attack"), p.call(&"reload"), p.call(&"switch_weapon"), p.call(&"dodge"),
			p.call(&"interact"), p.call(&"open_town"), p.call(&"pause")]
	else:
		var move := "%s%s%s%s" % [p.call(&"move_up"), p.call(&"move_left"), p.call(&"move_down"), p.call(&"move_right")]
		hint.text = tr("%s move   Mouse aim   Click/%s attack   %s reload   1-6/%s weapon   %s roll   %s interact   %s town   %s mute   %s pause") % [
			move, p.call(&"attack"), p.call(&"reload"), p.call(&"switch_weapon"), p.call(&"dodge"),
			p.call(&"interact"), p.call(&"open_town"), p.call(&"toggle_mute"), p.call(&"pause")]


func _tutorial() -> Node:
	return get_tree().get_first_node_in_group("tutorial") if is_inside_tree() else null


func _refresh_skip_button() -> void:
	var tutorial := _tutorial()
	%SkipTutorialButton.visible = tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()


func _on_skip_tutorial() -> void:
	var tutorial := _tutorial()
	if pause_panel.visible:
		_toggle_pause()
	if tutorial and tutorial.has_method("skip"):
		tutorial.skip()
	_refresh_skip_button()
