extends RefCounted
## v0.9 [ONB] onboarding: the guided first day + night (Main/Tutorial) advancing on real
## events, SKIP, the HUD revealed bit by bit (and everything on a later day), first-time
## hints shown once per profile, the settings written to this test's own settings file,
## the settings panel's TUTORIAL row, calmer callouts / toast limits and the how-to-play
## pages. Scripted runs keep all of it off unless a test turns it on (checked first).
## No class names that use autoloads here (see smoke_test.gd).

const TEST_SETTINGS := "user://onb_test/settings.cfg"


func run(t) -> void:
	var events: Node = t.root.get_node("Events")
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	_clean()
	Onboarding.settings_path = TEST_SETTINGS
	await t.new_game()
	var main: Node = t.current_scene
	var tut: Node = main.get_node("Tutorial")
	var hud: Node = main.get_node("HUD")
	var bubble: Control = tut.get_node("Root/StepBubble")
	var hint_card: Control = tut.get_node("Root/HintCard")
	var score_panel: Control = main.get_node("ArcadeOverlay/Root/ScorePanel")

	print("  off in scripted runs")
	t.check(not tut.is_active() and not bubble.visible, "scripted runs: no guided tutorial unless a test asks")
	t.check(not hud.reveal.active and hud.flowers_chip.visible and hud.goals_panel.visible and score_panel.visible,
			"scripted runs: the whole HUD shows")
	t.check(not hud.get_node("%SkipTutorialButton").visible, "no SKIP TUTORIAL in the pause menu without a tutorial")

	print("  guided day 1")
	var steps: Array = []
	var on_step := func(id: StringName, _i: int, _n: int) -> void: steps.append(id)
	events.tutorial_step_changed.connect(on_step)
	var revealed: Array = []
	var on_reveal := func(part: StringName) -> void: revealed.append(part)
	events.hud_part_revealed.connect(on_reveal)
	tut.enabled_override = 1
	tut.hints_override = 0
	tut.restart()
	await t.wait_frames(3)
	t.check(tut.is_active() and tut.get_step() == &"walk" and bubble.visible, "a new game starts the tutorial at WALK with its bubble")
	t.check(tut.step_count() >= 12, "the tutorial has a day, a night and a dawn part")
	t.check(hud.reveal.active and not hud.flowers_chip.visible and not hud.wood_chip.visible and not hud.goals_panel.visible
			and not hud.weapon_card.visible and not hud.house_bar.visible and not score_panel.visible,
			"day 1: flowers, wood, goals, weapon, bars and score wait to be revealed")
	t.check(hud.coins_chip.visible and hud.clock.visible and hud.player_bar.visible, "coins, the clock and your health show from the start")
	var village: Node = t.root.get_tree().get_first_node_in_group("red_village")
	var fun: Node = t.root.get_tree().get_first_node_in_group("fun_director")
	t.check(int(village.jobs_enabled_override) == 0 and not fun.auto_events, "farm steps: villager jobs and surprise events wait")
	tm.time_left = 5.0
	await t.wait_frames(2)
	t.check(tm.time_left >= GameConfig.ONB_DAY_HOLD_SEC - 0.5 and tm.is_day(), "the day-1 clock waits during the farm steps")
	t.check(tut.is_quiet(), "medal toasts wait while an instruction step is up")
	var file := ConfigFile.new()
	t.check(file.load(TEST_SETTINGS) == OK and file.get_value("tutorial", "step", "") == "walk",
			"the reached step is saved to the test's settings file")

	var player = t.root.get_tree().get_first_node_in_group("player")
	var start: Vector2 = player.global_position
	for i in 8:
		player.global_position = start + Vector2(40.0 if i % 2 == 0 else 0.0, 0.0)
		await t.wait_frames(1)
	player.global_position = start
	await _next(t, tut, &"plant")
	t.check(tut.get_step() == &"plant", "walking around finishes WALK -> PLANT")

	var spot = _empty_spot(t)
	player.global_position = spot.global_position
	gs.coins = 100
	spot.interact(player)
	await _next(t, tut, &"water")
	t.check(tut.get_step() == &"water", "planting a seed finishes PLANT -> WATER")
	await _wait_idle(t, player)
	spot.interact(player)
	await _next(t, tut, &"grow")
	t.check(tut.get_step() == &"grow", "watering finishes WATER -> GROW")
	var villager_plant: Node = _empty_spot(t)
	villager_plant.plant()  # somebody else's work: not yours
	await t.wait_frames(2)
	t.check(tut.get_step() == &"grow", "a seed planted by someone else doesn't count")
	spot.stage = 5
	await _next(t, tut, &"harvest")
	t.check(tut.get_step() == &"harvest", "a bloom finishes GROW -> HARVEST")
	await _wait_idle(t, player)
	spot.interact(player)
	await _next(t, tut, &"sell")
	t.check(tut.get_step() == &"sell" and gs.flowers > 0, "harvesting finishes HARVEST -> SELL")
	await t.wait_frames(2)
	t.check(hud.flowers_chip.visible and revealed.has(&"flowers"), "the first flowers reveal the flowers chip")

	events.open_shop_requested.emit()
	await t.wait_frames(3)
	t.check(main.get_node("ShopMenu").is_open() and bubble.visible and bubble.compact,
			"in the shop the step bubble stays up, docked and compact")
	gs.sell_all_flowers()
	await _next(t, tut, &"buy")
	t.check(tut.get_step() == &"buy", "selling finishes SELL -> BUY")
	gs.coins = 500
	gs.buy_weapon(&"pistol")
	await _next(t, tut, &"free")
	t.check(tut.get_step() == &"free", "buying a gun finishes BUY -> FREE TIME")
	await t.wait_frames(2)
	t.check(hud.weapon_card.visible and revealed.has(&"weapon"), "the first gun reveals the weapon card")
	main.get_node("ShopMenu").close()
	await t.wait_frames(2)
	t.check(int(village.jobs_enabled_override) == -1 and fun.auto_events, "free time: villager jobs and surprise events are back")
	tm.time_left = GameConfig.ONB_DUSK_WARN_SEC - 1.0
	await _next(t, tut, &"dusk")
	t.check(tut.get_step() == &"dusk", "the clock running low finishes FREE -> NIGHT IS COMING")
	await t.wait_frames(2)
	t.check(hud.house_bar.visible and hud.enemy_house_bar.visible, "the dusk warning reveals the Town Hall / his house bars")

	print("  guided night 1")
	tm.advance_phase()
	await _next(t, tut, &"attack")
	t.check(tut.get_step() == &"attack" and tm.is_night(), "nightfall moves on to ATTACK")
	var enemy = t.root.get_tree().get_first_node_in_group("enemy")
	events.player_hit_landed.emit(enemy, 5, false)
	await _next(t, tut, &"roll")
	t.check(tut.get_step() == &"roll", "landing a hit finishes ATTACK -> ROLL")
	await _wait_idle(t, player)
	player._roll_cooldown = 0.0
	player.dodge()
	await _next(t, tut, &"defend")
	t.check(tut.get_step() == &"defend", "a dodge roll finishes ROLL -> HOLD UNTIL DAWN")

	print("  dawn")
	tm.advance_phase()
	await _next(t, tut, &"town")
	t.check(tut.get_step() == &"town" and gs.day_number == 2, "dawn moves on to the TOWN HALL step")
	t.check(hud.village_chip.visible and hud.goals_panel.visible and score_panel.visible, "day 2: village, goals and score are revealed")
	events.open_town_menu_requested.emit()
	await _next(t, tut, &"jobs")
	t.check(tut.get_step() == &"jobs" and main.get_node("TownMenu").is_open(), "opening the Town Hall finishes TOWN -> DAY JOBS")
	main.get_node("TownMenu").close()
	await _next(t, tut, &"finish")
	t.check(tut.get_step() == &"finish", "closing the Town Hall (or changing a job) finishes DAY JOBS")
	var finished: Array = []
	var on_finish := func(skipped: bool) -> void: finished.append(skipped)
	events.tutorial_finished.connect(on_finish)
	tut._count(&"click")
	await t.wait_frames(3)
	t.check(not tut.is_active() and finished == [false] and Onboarding.is_tutorial_done(), "the last step ends the tutorial (done = true)")
	t.check(not hud.reveal.active and hud.get_node("ControlsHint").visible and hud.wood_chip.visible, "after the tutorial the whole HUD shows")
	t.check(steps.has(&"walk") and steps.has(&"attack") and steps.has(&"jobs") and steps.back() == &"", "tutorial_step_changed went through the steps")
	file = ConfigFile.new()
	file.load(TEST_SETTINGS)
	t.check(bool(file.get_value("tutorial", "done", false)), "settings.cfg [tutorial] done = true")

	print("  skip + the real-game rules")
	await t.new_game()
	main = t.current_scene
	tut = main.get_node("Tutorial")
	hud = main.get_node("HUD")
	bubble = tut.get_node("Root/StepBubble")
	tut.enabled_override = 2  # the settings decide: done = no tutorial
	tut.restart()
	await t.wait_frames(2)
	t.check(not tut.is_active() and not hud.reveal.active, "a finished tutorial doesn't start again")
	Onboarding.reset_progress()
	tut.restart()
	await t.wait_frames(2)
	t.check(tut.is_active() and tut.get_step() == &"walk", "REPLAY TUTORIAL: the next new game starts it again")
	hud._toggle_pause()
	await t.wait_frames(2)
	t.check(hud.get_node("%SkipTutorialButton").visible and not bubble.visible, "the pause menu offers SKIP TUTORIAL (bubble waits)")
	finished.clear()
	hud.get_node("%SkipTutorialButton").pressed.emit()
	await t.wait_frames(2)
	if t.paused:
		hud._toggle_pause()
	await t.wait_frames(2)
	t.check(not tut.is_active() and finished == [true] and Onboarding.is_tutorial_done(), "SKIP ends the tutorial for good")
	t.check(not bubble.visible and not hud.reveal.active and hud.flowers_chip.visible and hud.goals_panel.visible, "after a skip: no bubble, full HUD")
	Onboarding.set_enabled(false)
	Onboarding.set_tutorial_done(false)
	tut.restart()
	t.check(not tut.is_active(), "TUTORIAL HINTS: OFF = no tutorial")
	Onboarding.set_enabled(true)
	var mode_before: StringName = gs.session_mode
	gs.session_mode = &"coop"
	tut.restart()
	t.check(not tut.is_active(), "co-op / versus: no guided tutorial (it follows player 1 only)")
	gs.session_mode = mode_before

	print("  a loaded later save")
	tut.enabled_override = 1
	tut.restart()
	await t.wait_frames(2)
	t.check(tut.is_active() and hud.reveal.active and not hud.goals_panel.visible, "(a day-1 world hides the late HUD parts)")
	gs.day_number = 5
	tut.restart()
	await t.wait_frames(2)
	t.check(not tut.is_active() and not hud.reveal.active and hud.goals_panel.visible and hud.weapon_card.visible,
			"a later save never starts the tutorial and shows the whole HUD")
	gs.day_number = 1

	print("  first-time hints")
	tut.enabled_override = 0
	tut.hints_override = 1
	tut.restart()
	var shown: Array = []
	var on_hint := func(id: StringName) -> void: shown.append(id)
	events.first_hint_shown.connect(on_hint)
	gs.coins = 500
	gs.buy_weapon(&"pistol")
	await t.wait_frames(3)
	t.check(tut.current_hint == &"gun" and hint_card_visible(tut), "the first gun shows the gun hint")
	t.check(Onboarding.hint_seen(&"gun"), "the hint is remembered")
	tut._close_hint()
	gs.equip_weapon(&"fists")
	gs.equip_weapon(&"pistol")
	await t.wait_frames(3)
	t.check(shown.count(&"gun") == 1 and tut.current_hint == &"", "a hint shows once per profile")
	events.building_wrecked.emit("VillageSite1")
	await t.wait_frames(3)
	t.check(tut.current_hint == &"wrecked", "the first wrecked building shows its hint")
	tut._close_hint()
	var site: Node2D = null
	for s in t.root.get_tree().get_nodes_in_group("build_site"):
		if s.get_building() == null and s.is_unlocked():
			site = s
			break
	if site:
		player = t.root.get_tree().get_first_node_in_group("player")
		player.global_position = site.global_position + Vector2(0, 40)
		tut._since_start = 60.0
		await t.wait_sec(0.7)
		t.check(tut.current_hint == &"lot", "standing near a free lot shows the lot hint")
		tut._close_hint()
	file = ConfigFile.new()
	file.load(TEST_SETTINGS)
	t.check(bool(file.get_value("hints", "gun", false)) and bool(file.get_value("hints", "wrecked", false)),
			"settings.cfg [hints] lists the hints seen")
	t.check(file.has_section_key("tutorial", "enabled"), "other [tutorial] keys stay in the same file")
	Onboarding.reset_progress()
	t.check(not Onboarding.hint_seen(&"gun") and not Onboarding.is_tutorial_done(), "REPLAY TUTORIAL forgets the hints too")

	print("  settings panel row")
	hud._toggle_pause()
	await t.wait_frames(2)
	hud.get_node("%SettingsButton").pressed.emit()
	await t.wait_frames(3)
	var panel: Node = hud._popup_layer.get_child(0) if hud._popup_layer else null
	var toggle: Button = panel.find_child("TutorialHintsButton", true, false) if panel else null
	var replay: Button = panel.find_child("ReplayTutorialButton", true, false) if panel else null
	t.check(toggle != null and replay != null and toggle.focus_mode != Control.FOCUS_NONE, "settings has TUTORIAL HINTS + REPLAY (focusable)")
	var lang_button: Button = panel.find_child("LanguageButton", true, false) if panel else null
	t.check(lang_button != null and lang_button.text.contains("English"), "settings has a LANGUAGE button (English in tests)")
	if toggle:
		var settings_events: Array = []
		var on_setting := func(on: bool) -> void: settings_events.append(on)
		events.onboarding_setting_changed.connect(on_setting)
		toggle.pressed.emit()
		file = ConfigFile.new()
		file.load(TEST_SETTINGS)
		t.check(not Onboarding.is_enabled() and file.get_value("tutorial", "enabled", true) == false and settings_events == [false]
				and toggle.text.contains("OFF"), "TUTORIAL HINTS: OFF is saved to settings.cfg")
		toggle.pressed.emit()
		t.check(Onboarding.is_enabled() and toggle.text.contains("ON"), "and back ON")
		Onboarding.set_tutorial_done(true)
		replay.pressed.emit()
		t.check(not Onboarding.is_tutorial_done(), "REPLAY TUTORIAL resets the tutorial")
		events.onboarding_setting_changed.disconnect(on_setting)
	if panel and panel.has_method("close"):
		panel.close()
	await t.wait_frames(2)
	if t.paused:
		hud._toggle_pause()
	await t.wait_frames(2)

	print("  less clutter")
	for i in 6:
		hud.show_toast("TOAST %d" % i, Color.WHITE)
	hud.show_toast("TOAST 0", Color.WHITE)
	var live := 0
	for c in hud.toast_box.get_children():
		if not c.is_queued_for_deletion():
			live += 1
	t.check(live <= GameConfig.ONB_TOAST_MAX and hud._toast_queue.size() <= GameConfig.ONB_TOAST_QUEUE_MAX,
			"toasts: a few at a time, the rest wait in a short queue")
	hud.show_banner("FIRST", "one", Color.WHITE)
	hud.show_banner("SECOND", "two", Color.WHITE)
	t.check(hud.is_banner_busy() and hud.phase_title.text != "SECOND" and _queued(hud, "SECOND"), "one big banner at a time (the next waits)")
	events.banner_requested.emit("THIRD", "three", Color.WHITE)
	t.check(_queued(hud, "THIRD"), "Events.banner_requested queues a banner too")
	var callouts: Node = main.get_node("ArcadeOverlay").get("callouts")
	if callouts and callouts.has_method("is_calm"):
		events.open_shop_requested.emit()
		await t.wait_frames(2)
		t.check(callouts.is_calm(), "callouts calm down while a menu is open")
		main.get_node("ShopMenu").close()
		await t.wait_frames(2)
		t.check(not callouts.is_calm(), "and wake up when it closes")

	print("  how to play")
	var how = load("res://scenes/ui/meta/how_to_play.gd").create()
	hud.add_child(how)
	await t.wait_frames(2)
	t.check(how.name == "HowToPlay" and how.get_page_count() == 4 and how.find_child("BackButton", true, false) != null,
			"how to play has 4 pages and GOT IT")
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.pressed = true
	how._unhandled_input(key)
	t.check(how.page == 1, "E / RB turns the page")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_LEFT_SHOULDER
	pad.pressed = true
	how._unhandled_input(pad)
	t.check(how.page == 0, "LB turns it back")
	how.show_page(3)
	t.check(how.find_child("ControlsPage", true, false).visible, "the CONTROLS page shows keyboard + gamepad")
	how.close()
	await t.wait_frames(2)

	events.tutorial_step_changed.disconnect(on_step)
	events.hud_part_revealed.disconnect(on_reveal)
	events.tutorial_finished.disconnect(on_finish)
	events.first_hint_shown.disconnect(on_hint)
	tut.enabled_override = -1
	tut.hints_override = -1
	tut.restart()
	_clean()


func _queued(hud: Node, title: String) -> bool:
	for b in hud._banner_queue:
		if b[0] == title:
			return true
	return false


func hint_card_visible(tut: Node) -> bool:
	return (tut.get_node("Root/HintCard") as Control).visible


## Lets the "NICE!" gap pass quickly, then waits (a little) for `id` to be the step.
func _next(t, tut: Node, id: StringName) -> void:
	for i in 90:
		if tut.get("_gap") > 0.05:
			tut.set("_gap", 0.05)
		await t.wait_frames(1)
		if tut.get_step() == id and float(tut.get("_gap")) <= 0.0:
			return


func _wait_idle(t, player) -> void:
	for i in 240:
		if not player.is_busy():
			return
		await t.wait_frames(1)


func _empty_spot(t) -> Node2D:
	for plot in t.root.get_tree().get_nodes_in_group("red_plot"):
		if plot.has_method("is_unlocked") and not plot.is_unlocked():
			continue
		for spot in plot.spots:
			if spot.stage == 0:
				return spot
	return null


func _clean() -> void:
	Onboarding.settings_path = ""
	Onboarding.clear_memory()
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	var dir := ProjectSettings.globalize_path(TEST_SETTINGS.get_base_dir())
	if DirAccess.dir_exists_absolute(dir):
		DirAccess.remove_absolute(dir)
