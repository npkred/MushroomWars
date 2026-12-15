extends RefCounted
## v0.6 B2 meta: medals unlock from Events (once), persist stays off in tests,
## toasts queue, the pause menu opens the medals screen, game over shows the
## results screen (fallback, then the Arcade's results), the title screen
## reads the arcade records file (missing / valid / broken).
## No class names that use autoloads here (see smoke_test.gd); MedalCatalog is fine.


func run(t) -> void:
	var medals: Node = t.root.get_node("Medals")
	var events: Node = t.root.get_node("Events")
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var arcade: Node = t.root.get_node("Arcade")

	print("  catalog")
	var ids := {}
	var tiers := {}
	var art_ok := true
	for medal in MedalCatalog.all():
		ids[medal.id] = true
		tiers[medal.tier] = true
		if MedalCatalog.get_icon(medal) == null:
			art_ok = false
	t.check(MedalCatalog.size() >= 119, "119+ medals (%d)" % MedalCatalog.size())
	t.check(ids.size() == MedalCatalog.size(), "medal ids are unique")
	t.check(tiers.size() == 4 and tiers.has(&"platinum"), "bronze, silver, gold and platinum medals")
	t.check(art_ok, "every medal has its badge art")
	t.check(MedalCatalog.all().filter(func(m: Dictionary) -> bool: return m.get("secret", false)).size() >= 5, "secret troll medals")

	print("  persistence off")
	t.check(medals.persist == false, "medals never touch the disk in tests")
	medals.reset_all()
	t.check(medals._save() == false, "saving is a no-op with persist off")
	t.check(medals.get_unlocked_count() == 0, "fresh medal cabinet")

	await t.new_game()
	var got: Array = []
	var on_unlock := func(id: StringName) -> void: got.append(id)
	events.medal_unlocked.connect(on_unlock)

	print("  medals from events")
	events.progress_made.emit(&"harvest", 3)
	t.check(medals.is_unlocked(&"first_harvest"), "harvest event -> Green Thumb")
	events.progress_made.emit(&"harvest", 2)
	t.check(got.count(&"first_harvest") == 1, "a medal unlocks only once")
	medals.unlock(&"first_harvest")
	t.check(got.count(&"first_harvest") == 1, "unlock() twice does not re-announce")
	t.check(medals.get_stat("flowers") == 5, "lifetime flower counter")
	t.check(medals.get_progress(&"flowers_100") == Vector2i(5, 100), "progress toward Flower Power")
	events.enemy_knocked_out.emit(null, Vector2.ZERO, &"minion")
	t.check(medals.is_unlocked(&"first_ko"), "KO event -> BONK!")
	events.combo_changed.emit(12)
	t.check(medals.is_unlocked(&"combo_10") and not medals.is_unlocked(&"combo_25"), "12-hit combo -> Combo Starter only")
	events.level_up.emit(5)
	t.check(medals.is_unlocked(&"level_5"), "level 5 medal")
	events.house_destroyed.emit(GameConfig.Team.BLUE)
	t.check(medals.is_unlocked(&"raid"), "flattening his house -> Home Wrecker")
	events.enemy_knocked_out.emit(null, Vector2.ZERO, &"boss")
	events.boss_defeated.emit()
	t.check(medals.is_unlocked(&"boss"), "boss defeated -> MEGA BRUISED")
	t.check(medals.get_stat("bosses") == 1, "a boss KO + boss_defeated count as one boss")
	events.player_knocked_out.emit()
	t.check(medals.is_unlocked(&"trolled"), "secret: getting knocked out -> Problem?")
	gs.add_coins(1000)
	t.check(medals.is_unlocked(&"coins_1000"), "holding 1,000 coins")
	t.check(not got.has(&"completionist"), "no Completionist yet")

	print("  nights: survived, blood moon, flawless, pacifist")
	tm.resuming = false
	medals._on_night_started(3)
	medals._on_day_started(4)
	t.check(medals.is_unlocked(&"night_3"), "surviving night 3")
	t.check(medals.is_unlocked(&"flawless") and medals.is_unlocked(&"pacifist"), "untouched night -> Flawless + Pacifist")
	medals._on_night_started(4)
	events.player_hurt.emit(3)
	events.player_hit_landed.emit(null, 5, false)
	medals._on_day_started(5)
	t.check(medals.get_stat("flawless_nights") == 1 and medals.get_stat("pacifist_nights") == 1, "getting hurt / hitting breaks them")
	var blood: int = GameConfig.BLOOD_MOON_EVERY
	medals._on_night_started(blood)
	medals._on_day_started(blood + 1)
	t.check(medals.is_unlocked(&"blood_moon"), "surviving a blood moon")
	t.check(not medals.get_closest(2).is_empty(), "the results can show the closest medals")

	print("  toasts")
	var overlay = t.current_scene.get_node("MetaOverlay")
	t.check(overlay.current_toast != null, "a MEDAL GET! toast is showing")
	t.check(overlay.toast_queue.size() >= 1, "more medals wait in the toast queue")
	t.check(overlay.run_medals.has(&"first_harvest"), "medals are remembered for this run")
	var first: StringName = overlay.current_toast.medal_id
	var queued: int = overlay.toast_queue.size()
	Engine.time_scale = 8.0
	await t.wait_sec(6.0)  # game seconds: the first toast holds longest (it was alone)
	Engine.time_scale = 1.0
	t.check(overlay.current_toast != null and overlay.current_toast.medal_id != first and overlay.toast_queue.size() < queued, "toasts play one after another")

	print("  pause menu")
	var hud = t.current_scene.get_node("HUD")
	hud._toggle_pause()
	t.check(t.paused and hud.pause_panel.visible, "Esc pauses with the restyled menu")
	hud.get_node("%MedalsButton").pressed.emit()
	await t.wait_frames(2)
	var popup: Node = hud._popup_layer.get_child(0) if hud._popup_layer else null
	t.check(popup != null and popup.name == "MedalsScreen", "MEDALS opens the medals screen")
	t.check(popup != null and popup.cards.size() == MedalCatalog.size(), "a card for every medal")
	if popup:
		popup.close()
	await t.wait_frames(2)
	t.check(hud._popup_layer == null and t.paused, "closing it returns to the pause menu")
	hud._toggle_pause()
	t.check(not t.paused and not hud.pause_panel.visible, "RESUME unpauses")

	print("  results fallback (no Arcade results)")
	# A detached overlay: only told about the game over, never given results.
	var lone = load("res://scenes/ui/meta/meta_overlay.tscn").instantiate()
	lone.name = "LoneMetaOverlay"
	t.current_scene.add_child(lone)
	lone.run_medals.append(&"first_ko")
	lone._on_game_over("test: no arcade results")
	await t.wait_sec(lone.RESULTS_WAIT_SEC + 0.3)
	var fallback_screen = lone.results_screen
	t.check(lone.results_shown and fallback_screen != null and fallback_screen.visible, "results screen appears without the Arcade's results")
	t.check(fallback_screen != null and bool(fallback_screen.results.get("fallback", false)), "fallback results are built locally")
	t.check(fallback_screen != null and int(fallback_screen.results.day) == gs.day_number and int(fallback_screen.results.score) == arcade.score, "fallback has day + score")
	t.check(fallback_screen != null and fallback_screen.run_medals.has(&"first_ko"), "medals earned this run are listed")
	lone._on_game_results_ready({"score": 777, "new_high_score": true, "perks": [&"zoomies"]})
	t.check(int(fallback_screen.results.score) == 777 and not fallback_screen.results.has("fallback"), "late Arcade results replace the fallback")
	t.check(fallback_screen.results.has("level") and fallback_screen.read_int(fallback_screen.results, "perks") == 1, "missing keys are filled, perks may be a list")
	fallback_screen.finish_now()
	t.check(not fallback_screen.tallying and fallback_screen._score_label.text == "777", "any key skips the tally")
	t.check(fallback_screen.find_child("PlayAgainButton", true, false) != null, "PLAY AGAIN button")
	lone.queue_free()
	await t.wait_frames(1)

	print("  game over -> results screen")
	gs.day_number = 1
	events.house_destroyed.emit(GameConfig.Team.RED)
	await t.wait_frames(2)
	t.check(gs.is_game_over and t.paused, "losing the house ends + pauses the game")
	t.check(medals.is_unlocked(&"any_percent"), "secret: losing on day 1 -> Speedrun Any%")
	t.check(not hud.game_over_panel.visible, "the old game-over panel gives way")
	await t.wait_sec(0.8)
	var screen = overlay.results_screen
	t.check(overlay.results_shown and screen != null and screen.visible, "results screen on game over")
	t.check(screen != null and screen.run_medals.has(&"any_percent"), "this run's medals on the results screen")
	t.check(screen != null and screen.results.has("score") and screen.results.has("nights_survived"), "results have every key")
	t.paused = false

	print("  rage quit + title screen records")
	await t.new_game()
	tm.advance_phase()
	await t.wait_frames(1)
	t.current_scene.get_node("HUD")._on_save_quit()
	t.check(medals.is_unlocked(&"rage_quit"), "secret: quitting mid-night -> Rage Quit")
	await t.wait_frames(3)
	t.check(t.current_scene.name == "TitleScreen", "Save & Quit goes to the title")

	var path := "user://b2_test_arcade_records.json"
	medals.records_path = path
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	t.change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await t.wait_frames(3)
	var title = t.current_scene
	t.check(title.name == "TitleScreen" and int(title.records.high_score) == 0 and title.high_score_label.text == "---", "title without a records file")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"high_score": 4321, "best_level": 7, "best_day": 9}))
	f.close()
	t.change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await t.wait_frames(3)
	title = t.current_scene
	t.check(title.high_score_label.text == "4,321" and int(title.records.best_level) == 7 and int(title.records.best_day) == 9, "title shows high score, best level, best day")
	t.check(title.medal_count_label.text == "%d/%d" % [medals.get_unlocked_count(), MedalCatalog.size()], "title shows the medal count")
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	t.change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await t.wait_frames(3)
	title = t.current_scene
	t.check(title.name == "TitleScreen" and int(title.records.high_score) == 0, "a broken records file is ignored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	medals.records_path = medals.RECORDS_PATH

	title._open_medals()
	await t.wait_frames(2)
	var cabinet = title.popups.get_child(0)
	var secret_card = cabinet.find_child("Card_u_mad", true, false)
	t.check(secret_card != null and secret_card.find_child("NameLabel", true, false).text == "???", "locked secret medals show ???")
	cabinet.close()
	title._open_how_to()
	await t.wait_frames(2)
	t.check(title.popups.get_child_count() > 0 and title.popups.get_child(title.popups.get_child_count() - 1).name == "HowToPlay", "HOW TO PLAY opens")
	for i in 10:
		title.logo.poke()
	t.check(medals.is_unlocked(&"logo_masher"), "secret: poking the logo 10 times")

	events.medal_unlocked.disconnect(on_unlock)
	medals.reset_all()
