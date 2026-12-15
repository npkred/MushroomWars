extends RefCounted
## v0.9 RUN: a run with an ending. Win by the Final Night, win by three strikes, lose;
## legacy points + unlock effects on a new run; grudge multipliers; save v9 round trip +
## v8 migration; the new-run panel (grudge, players) and the legacy screen.
## Legacy never touches the disk here (persist is off in scripted runs) and is reset at the
## end, so later sections play the plain game again.


func run(t) -> void:
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var legacy: Node = t.root.get_node("Legacy")
	var sm: Node = t.root.get_node("SaveManager")
	var events: Node = t.root.get_node("Events")
	var arcade: Node = t.root.get_node("Arcade")
	var medals: Node = t.root.get_node("Medals")
	t.check(not legacy.persist, "Legacy never writes its file in scripted runs")
	legacy.reset_all()

	await _plain_run(t, gs)
	_grudge_numbers(t, gs)
	await _win_final_night(t, gs, tm, legacy, medals)
	await _win_strikes(t, gs, events, legacy)
	await _new_run_panel(t, gs, legacy)
	await _loss(t, gs, tm, events, legacy, medals)
	await _legacy_unlocks(t, gs, legacy, arcade)
	await _legacy_screen(t, legacy)
	await _save_v9(t, gs, sm)

	# Back to the plain game for every later section.
	legacy.reset_all()
	gs.set_session_mode(&"solo")
	gs.prepare_run(0, [])
	t.paused = false
	await t.new_game()


# --- A plain run ---------------------------------------------------------------------------

func _plain_run(t, gs: Node) -> void:
	print("  a plain run")
	await t.new_game()
	t.check(gs.run_grudge == 0 and gs.run_legacy.is_empty() and gs.run_strikes == 0 and not gs.run_won,
		"a new game = grudge 0, no legacy bonuses, no strikes")
	t.check(gs.run_nights == GameConfig.RUN_NIGHTS, "a run lasts RUN_NIGHTS nights (%d)" % GameConfig.RUN_NIGHTS)
	var run = t.current_scene.get_node("Run")
	t.check(run.badge != null and run.badge.main_text == "NIGHT 1 / %d" % GameConfig.RUN_NIGHTS,
		"run badge: %s" % (run.badge.main_text if run.badge else "?"))
	t.check(run.badge.get_parent() is CanvasLayer and run.badge.get_parent().layer == 3, "the badge has its own CanvasLayer 3")
	t.check(gs.coins == GameConfig.START_COINS and gs.wood == 0 and gs.owned_weapons == [&"fists"],
		"no legacy = the usual start")


# --- Grudge levels -----------------------------------------------------------------------------

func _grudge_numbers(t, gs: Node) -> void:
	print("  grudge levels")
	t.check(GameConfig.GRUDGE_LEVELS.size() == GameConfig.GRUDGE_MAX, "one modifier per grudge level")
	gs.run_grudge = 0
	var hp: float = gs._enemy_hp_multiplier()
	var dmg: float = gs._enemy_damage_multiplier()
	var gun: int = gs.get_neighbor_gun_from_night()
	var price: int = gs.get_flower_price()
	var waves: int = gs.get_wave_count(2)
	var size: int = gs.get_wave_size(2, 1)
	var ko: int = gs._ko_reward(100)
	var boss_hp: int = gs.get_boss_max_hp()
	var boss_dmg: int = gs.get_boss_move_damage(100)
	var hall: int = gs.get_red_house_max_hp()
	t.check(gs.get_blood_moon_every() == GameConfig.BLOOD_MOON_EVERY and gs.get_grudge_enemy_hp_mult() == 1.0
		and gs.get_run_extra_waves(2) == 0 and gs.get_run_wave_size_mult() == 1.0, "grudge 0 changes nothing")
	gs.run_grudge = 1
	t.check(is_equal_approx(gs._enemy_hp_multiplier(), hp * GameConfig.GRUDGE_ENEMY_HP_MULT) and gs._enemy_damage_multiplier() == dmg,
		"grudge 1: Thick Skulls (enemy HP x%s)" % GameConfig.GRUDGE_ENEMY_HP_MULT)
	gs.run_grudge = 2
	t.check(gs.get_neighbor_gun_from_night() == mini(gun, GameConfig.GRUDGE_NEIGHBOR_GUN_NIGHT), "grudge 2: his blaster from night 1")
	gs.run_grudge = 3
	t.check(gs.get_flower_price() == maxi(1, price - GameConfig.GRUDGE_FLOWER_PRICE_CUT), "grudge 3: flowers sell for less")
	gs.run_grudge = 4
	t.check(gs.get_wave_count(2) == waves + GameConfig.GRUDGE_EXTRA_WAVES, "grudge 4: one more wave")
	gs.run_grudge = 5
	t.check(is_equal_approx(gs._enemy_damage_multiplier(), dmg * GameConfig.GRUDGE_ENEMY_DAMAGE_MULT), "grudge 5: enemies hit harder")
	gs.run_grudge = 6
	t.check(gs._ko_reward(100) == roundi(ko * GameConfig.GRUDGE_KO_COINS_MULT), "grudge 6: KOs pay less (%d)" % gs._ko_reward(100))
	gs.run_grudge = 7
	t.check(gs.get_wave_size(2, 1) >= size and gs.get_run_wave_size_mult() == GameConfig.GRUDGE_WAVE_SIZE_MULT, "grudge 7: bigger waves")
	gs.run_grudge = 8
	t.check(gs.get_boss_max_hp() > boss_hp and gs.get_boss_move_damage(100) > boss_dmg, "grudge 8: MEGA MEGA BLUE")
	gs.run_grudge = 9
	t.check(gs.get_red_house_max_hp() == roundi(hall * GameConfig.GRUDGE_TOWN_HALL_HP_MULT), "grudge 9: thin Town Hall walls")
	gs.run_grudge = 10
	t.check(gs.get_blood_moon_every() == GameConfig.GRUDGE_BLOOD_MOON_EVERY and gs.is_blood_moon_night(GameConfig.GRUDGE_BLOOD_MOON_EVERY),
		"grudge 10: a blood moon every %d nights" % GameConfig.GRUDGE_BLOOD_MOON_EVERY)
	t.check(gs.grudge_has(&"thick_skulls") and gs.grudge_has(&"blood_feud"), "grudge levels are cumulative")
	gs.run_grudge = 0
	# The Final Night: a blood moon with one more wave.
	var n: int = gs.run_nights
	gs.run_won = true
	var plain_waves: int = gs.get_wave_count(n)
	gs.run_won = false
	t.check(gs.is_final_night(n) and gs.is_blood_moon_night(n), "the Final Night is a blood moon")
	t.check(gs.get_wave_count(n) == plain_waves + GameConfig.RUN_FINAL_EXTRA_WAVES, "the Final Night has one more wave")
	t.check(not gs.is_final_night(n - 1) and not gs.is_final_night(n + 1), "only the last night is final")


# --- Win: the Final Night -------------------------------------------------------------------

func _win_final_night(t, gs: Node, tm: Node, legacy: Node, medals: Node) -> void:
	print("  win by the Final Night")
	await t.new_game()
	var run = t.current_scene.get_node("Run")
	var overlay = t.current_scene.get_node("MetaOverlay")
	gs.day_number = gs.run_nights
	run.badge.refresh()
	t.check(run.badge.sub_text == "FINAL NIGHT TONIGHT!", "the last day warns about tonight")
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(gs.is_final_night_now() and gs.is_blood_moon(), "night %d is the Final Night (a blood moon)" % gs.run_nights)
	t.check(run.badge.main_text == "FINAL NIGHT" and run.badge.is_warning(), "badge: FINAL NIGHT + the big warning")
	var points_before: int = legacy.points
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(gs.run_won and gs.run_won_by == &"final_night", "seeing the dawn with the Town Hall standing wins the feud")
	t.check(run.victory_pending and not t.paused, "the victory waits a moment (see the sunrise)")
	var award: Dictionary = legacy.last_award
	var expect := GameConfig.RUN_NIGHTS * GameConfig.LEGACY_POINTS_PER_NIGHT + GameConfig.LEGACY_WIN_POINTS
	t.check(legacy.points - points_before == int(award.points) and int(award.points) >= expect,
		"a win pays legacy points (%d >= %d)" % [int(award.get("points", 0)), expect])
	t.check(legacy.grudge_unlocked == 1 and int(award.grudge_unlocked) == 1 and legacy.wins == 1, "winning at grudge 0 unlocks grudge 1")
	t.check(medals.is_unlocked(&"feud_won") and medals.is_unlocked(&"final_night"), "medals: Feud Won + Last Shroom Standing")
	await t.wait_sec(GameConfig.RUN_VICTORY_DELAY_SEC + 0.6)
	var screen = overlay.results_screen
	t.check(t.paused and screen != null and screen.visible and bool(screen.results.get("victory", false)),
		"the victory results (game paused)")
	t.check(screen != null and screen._title.text == "HE MOVED OUT!" and screen._stamp.text == "FEUD WON!", "HE MOVED OUT! / FEUD WON!")
	if screen == null:
		return
	screen.finish_now()
	var keep = screen.find_child("KeepPlayingButton", true, false)
	t.check(keep != null and keep.visible and not screen.find_child("PlayAgainButton", true, false).visible,
		"KEEP PLAYING instead of PLAY AGAIN")
	t.check(screen._legacy_box.visible and int(screen.results.legacy_points) == int(award.points)
		and screen._grudge_ribbon.visible, "legacy points + GRUDGE 1 UNLOCKED on the results")
	for taunt in ["PROBLEM?", "U MAD?", "TROLOLOL", "GET REKT"]:
		t.check(not screen.TAUNTS.has(taunt), "no meme taunt '%s' left" % taunt)
	keep.pressed.emit()
	await t.wait_frames(2)
	t.check(not t.paused and not screen.visible and gs.run_endless, "KEEP PLAYING: endless, the game goes on")
	t.check(run.badge.main_text.begins_with("ENDLESS"), "badge: %s" % run.badge.main_text)
	var paid: int = legacy.points
	tm.advance_phase()
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(not run.victory_pending and legacy.wins == 1 and legacy.points == paid, "no second victory in endless")


# --- Win: three strikes ----------------------------------------------------------------------------

func _win_strikes(t, gs: Node, events: Node, legacy: Node) -> void:
	print("  win by three strikes")
	await t.new_game()
	var run = t.current_scene.get_node("Run")
	var overlay = t.current_scene.get_node("MetaOverlay")
	t.root.get_node("TimeManager").advance_phase()
	await t.wait_frames(1)
	events.house_destroyed.emit(GameConfig.Team.BLUE)
	events.house_destroyed.emit(GameConfig.Team.BLUE)
	t.check(gs.run_strikes == 1 and gs.run_strike_nights == [1], "his house down = one strike (one per night)")
	t.check(not gs.run_won, "one strike doesn't win")
	gs.day_number = 3
	events.house_destroyed.emit(GameConfig.Team.BLUE)
	t.check(gs.run_strikes == 2 and not gs.run_won, "strike two on another night")
	gs.day_number = 5
	events.house_destroyed.emit(GameConfig.Team.BLUE)
	t.check(gs.run_strikes == 3 and gs.run_won and gs.run_won_by == &"strikes", "STRIKE THREE wins the feud early")
	t.check(int(legacy.last_award.points) > 0 and int(legacy.last_award.grudge_unlocked) == -1,
		"strikes pay points (grudge 1 was already unlocked)")
	await t.wait_sec(GameConfig.RUN_VICTORY_DELAY_SEC + 0.6)
	var screen = overlay.results_screen
	t.check(screen != null and screen.visible and screen._stamp.text == "3 STRIKES!" and int(screen.results.strikes) == 3,
		"victory results: 3 STRIKES!")
	if screen == null:
		return
	screen.finish_now()
	# NEW RUN: to the title, which opens the new-run panel.
	screen.find_child("NewGameButton", true, false).pressed.emit()
	await t.wait_frames(4)
	t.check(t.current_scene.name == "TitleScreen" and not t.paused, "NEW RUN goes to the title")
	t.check(t.current_scene.new_run_panel != null and t.current_scene.new_run_panel.is_inside_tree(),
		"... and opens the new-run panel")


# --- The new-run panel -------------------------------------------------------------------------------

func _new_run_panel(t, gs: Node, legacy: Node) -> void:
	print("  new-run panel")
	var title = t.current_scene
	if title.name != "TitleScreen" or title.new_run_panel == null:
		t.check(false, "new-run panel open on the title")
		return
	var panel = title.new_run_panel
	t.check(panel.get_viewport().gui_get_focus_owner() == panel._start, "START has the focus (keyboard / pad)")
	panel.set_grudge(5)
	t.check(panel.grudge == legacy.grudge_unlocked, "the grudge stops at the highest unlocked level (%d)" % legacy.grudge_unlocked)
	panel.set_grudge(0)
	panel.set_grudge(1)
	panel.set_mode(&"versus")
	t.check(panel.mode == &"versus" and panel._grudge_list.text.contains(String(GameConfig.GRUDGE_LEVELS[0].name)),
		"VERSUS picked, the grudge rules are listed")
	panel.start()
	t.check(gs.session_mode == &"versus", "START sets the session mode (GameState.set_session_mode)")
	await t.wait_sec(0.7)
	t.check(t.current_scene.name == "Main" and gs.run_grudge == 1 and gs.next_run_grudge == 0,
		"START begins a grudge-1 run (prepare_run used once)")
	t.check(legacy.last_grudge == 1, "the panel remembers the grudge level")
	gs.set_session_mode(&"solo")
	# Back on the title (a demo build: the DEMO ribbon): BACK / Esc closes the panel.
	var title_script = load("res://scenes/ui/title_screen/title_screen.gd")
	title_script.demo_override = true
	t.change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await t.wait_frames(3)
	title = t.current_scene
	title_script.demo_override = false
	t.check(title.find_child("DemoRibbon", false, false) != null, "a DEMO ribbon in demo builds")
	t.check(title.continue_text({"day": 4, "nights": 12, "grudge": 3, "coins": 230}) == "Night 4 / 12  -  grudge 3  -  230 coins"
		and title.continue_text({"day": 15, "won": true, "coins": 5}).begins_with("Endless"), "CONTINUE tells where the run stands")
	t.check(title.legacy_button.visible and title.legacy_button.text.begins_with("LEGACY"), "a LEGACY button on the title")
	title.open_new_run()
	await t.wait_frames(2)
	t.check(title.new_run_panel != null and title.new_run_panel.grudge == 1, "the panel opens at the last grudge")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await t.wait_frames(3)
	t.check(title.new_run_panel == null, "Esc closes the new-run panel")
	title.open_legacy()
	await t.wait_frames(2)
	t.check(title.legacy_screen != null and title.legacy_screen.cards.size() == GameConfig.LEGACY_UNLOCKS.size(),
		"LEGACY opens a card for every unlock")
	title.legacy_screen.close()
	await t.wait_frames(2)
	t.check(title.legacy_screen == null, "BACK closes it")


# --- Loss ------------------------------------------------------------------------------------------------

func _loss(t, gs: Node, tm: Node, events: Node, legacy: Node, medals: Node) -> void:
	print("  loss")
	await t.new_game()
	var overlay = t.current_scene.get_node("MetaOverlay")
	gs.day_number = gs.run_nights
	tm.advance_phase()
	await t.wait_frames(1)
	var runs: int = legacy.runs
	var points: int = legacy.points
	events.house_destroyed.emit(GameConfig.Team.RED)
	await t.wait_frames(2)
	t.check(gs.is_game_over and not gs.run_won, "the Town Hall falls: the run is lost")
	var expect: int = (gs.run_nights - 1) * GameConfig.LEGACY_POINTS_PER_NIGHT
	t.check(legacy.points - points == expect and legacy.runs == runs + 1 and not bool(legacy.last_award.won),
		"a loss still pays the nights survived (%d)" % (legacy.points - points))
	t.check(medals.is_unlocked(&"so_close"), "secret: losing on the Final Night -> So Close!")
	await t.wait_sec(overlay.RESULTS_WAIT_SEC + 0.4)
	var screen = overlay.results_screen
	t.check(screen != null and screen.visible and screen._title.text == "GAME OVER"
		and screen.find_child("PlayAgainButton", true, false).visible
		and not screen.find_child("KeepPlayingButton", true, false).visible, "loss results: GAME OVER + PLAY AGAIN")
	t.check(screen != null and int(screen.results.legacy_points) == expect, "the results show the legacy points")
	t.paused = false


# --- Legacy unlocks ---------------------------------------------------------------------------------------

func _legacy_unlocks(t, gs: Node, legacy: Node, arcade: Node) -> void:
	print("  legacy unlocks")
	legacy.reset_all()
	t.check(legacy.get_buy_problem(&"nest_egg") != "" and not legacy.buy(&"nest_egg"), "no points, no unlock")
	legacy.add_points(1000)
	var ids := [&"nest_egg", &"woodpile", &"sidearm", &"thick_cap", &"quick_feet", &"sturdy_hall",
		&"head_start", &"free_home", &"lucky_start", &"town_charter", &"cap_gold", &"cap_purple"]
	var bought := 0
	for id in ids:
		if legacy.buy(id):
			bought += 1
	t.check(bought == ids.size() and not legacy.buy(&"nest_egg"), "buy unlocks (each once)")
	t.check(legacy.is_cosmetic_on(&"cap_purple") and not legacy.is_cosmetic_on(&"cap_gold"), "one cap colour at a time")
	t.check(not legacy.get_run_unlocks().has(&"cap_gold") and legacy.get_run_unlocks().has(&"nest_egg"),
		"a run's unlocks = the gameplay ones")
	# A run WITHOUT prepare_run stays plain (tests, PLAY AGAIN of an old save).
	await t.new_game()
	t.check(gs.coins == GameConfig.START_COINS and gs.run_legacy.is_empty(), "unlocks only apply through the new-run setup")
	gs.prepare_run(0, legacy.get_run_unlocks())
	await t.new_game()
	t.check(gs.coins == GameConfig.START_COINS + int(gs.get_legacy_unlock(&"nest_egg").value), "Nest Egg: more start coins")
	t.check(gs.wood == int(gs.get_legacy_unlock(&"woodpile").value), "Woodpile: start wood")
	t.check(gs.owned_weapons.has(&"pistol") and gs.equipped_weapon == &"pistol", "Sidearm: a pistol at start")
	t.check(gs.village_level == 2 and gs.get_run_start_village_level() == 2, "Head Start: Town Hall level 2")
	t.check(gs.village.get(GameConfig.LEGACY_FREE_HOME_SITE, &"") == &"mushroom_home", "Free Home: a Mushroom Home lot")
	t.check(gs.get_run_town_hall_hp(100) == 100 + int(gs.get_legacy_unlock(&"sturdy_hall").value), "Sturdy Town Hall: more HP")
	t.check(is_equal_approx(arcade.modify(100.0, &"max_hp"), 100.0 + float(gs.get_legacy_unlock(&"thick_cap").value)),
		"Thick Cap: more max HP (an Arcade state mod)")
	t.check(is_equal_approx(arcade.modify(100.0, &"move_speed"), 100.0 * float(gs.get_legacy_unlock(&"quick_feet").value)),
		"Quick Feet: faster")
	t.check(arcade.pending_perks == 1, "Lucky Start: a perk pick at the start")
	arcade.pending_perks = 0
	var cost: Vector2i = gs.get_village_upgrade_cost()
	gs.run_legacy.erase(&"town_charter")
	var full: Vector2i = gs.get_village_upgrade_cost()
	gs.run_legacy.append(&"town_charter")
	t.check(cost.x < full.x, "Town Charter: the first Town Hall upgrade costs less (%d < %d)" % [cost.x, full.x])
	var player = t.get_first_node_in_group("player")
	var sprite = player.get_node_or_null("Sprite2D") if player else null
	t.check(sprite != null and sprite.material is ShaderMaterial, "a cap colour paints the player's cap")
	# Points for a run.
	var pts: Dictionary = legacy.points_for_run(5, 25, 1, 1, true, 3)
	var want := 5 * GameConfig.LEGACY_POINTS_PER_NIGHT + 25 / GameConfig.LEGACY_KOS_PER_POINT + GameConfig.LEGACY_POINTS_PER_STRIKE \
		+ GameConfig.LEGACY_POINTS_PER_BOSS + GameConfig.LEGACY_WIN_POINTS + 3 * GameConfig.LEGACY_WIN_POINTS_PER_GRUDGE
	t.check(int(pts.points) == want, "points: nights, KOs, strikes, MEGA BLUE, a win x grudge (%d)" % int(pts.points))
	t.check(int(legacy.points_for_run(5, 0, 0, 0, false, 0, 1.5).points) == roundi(5 * GameConfig.LEGACY_POINTS_PER_NIGHT * 1.5),
		"the difficulty multiplies the points")
	var data: Dictionary = legacy.to_dict()
	legacy.reset_all()
	legacy.from_dict(data)
	t.check(legacy.is_unlocked(&"sidearm") and legacy.points == int(data.points) and legacy.is_cosmetic_on(&"cap_purple"),
		"legacy.json round trip")
	legacy.from_dict({"unlocked": ["nest_egg", "bogus"], "points": -5, "grudge_unlocked": 99})
	t.check(legacy.unlocked == [&"nest_egg"] and legacy.points == 0 and legacy.grudge_unlocked == GameConfig.GRUDGE_MAX,
		"a broken legacy file is cleaned up")


# --- Legacy screen -----------------------------------------------------------------------------------------

func _legacy_screen(t, legacy: Node) -> void:
	print("  legacy screen")
	legacy.reset_all()
	legacy.add_points(15)
	var screen = load("res://scenes/ui/legacy/legacy_screen.gd").new()
	t.current_scene.add_child(screen)
	await t.wait_frames(2)
	t.check(screen.cards.size() == GameConfig.LEGACY_UNLOCKS.size() and screen.points_label.text == "15", "a card per unlock, the points")
	t.check(screen.get_viewport().gui_get_focus_owner() is Button, "a card has the focus (keyboard / pad)")
	screen.press(&"scavenger")
	t.check(legacy.is_unlocked(&"scavenger") and legacy.points == 15 - legacy.get_cost(&"scavenger"), "press a card to buy it")
	screen.press(&"head_start")
	t.check(not legacy.is_unlocked(&"head_start"), "too expensive: nothing happens")
	t.check(screen.cards[&"scavenger"].find_child("StateLabel", true, false).text == "OWNED", "the card says OWNED")
	var closed := [false]
	screen.closed.connect(func() -> void: closed[0] = true)
	screen.close()
	t.check(closed[0], "BACK closes it")
	await t.wait_frames(1)
	legacy.reset_all()


# --- Save v9 ---------------------------------------------------------------------------------------------------

func _save_v9(t, gs: Node, sm: Node) -> void:
	print("  save v9")
	await t.new_game()
	t.check(GameConfig.SAVE_VERSION >= 9, "save format v9 or newer")
	gs.run_grudge = 4
	gs.add_run_strike(2)
	gs.run_bosses = 1
	gs.run_legacy.clear()
	gs.run_legacy.append_array([&"nest_egg", &"quick_feet"])
	gs.run_legacy_paid = 7
	t.check(sm.save_game(), "save")
	var peek: Dictionary = sm.peek_save()
	t.check(int(peek.get("grudge", -1)) == 4 and int(peek.get("nights", 0)) == GameConfig.RUN_NIGHTS and not bool(peek.get("won", true)),
		"peek_save tells the title the run (grudge, nights, won)")
	gs.reset()
	t.check(gs.run_grudge == 0 and gs.run_strikes == 0, "(reset)")
	t.root.get_node("TimeManager").reset()
	t.check(sm.load_game(), "load")
	t.check(gs.run_grudge == 4 and gs.run_strike_nights == [2] and gs.run_bosses == 1 and gs.run_legacy_paid == 7
		and gs.run_legacy == [&"nest_egg", &"quick_feet"] and not gs.run_won, "the run comes back from the save")
	sm.clear_pending()
	# A won run saved at its victory dawn continues as endless.
	gs.run_from_save_dict({"won": true, "won_by": "strikes", "strike_nights": [1, 2, 3]})
	t.check(gs.run_won and gs.run_endless and gs.run_won_by == &"strikes" and gs.run_strikes == 3, "a won save loads as endless")
	# v8 -> v9 migration.
	var v8 := {"version": 8, "game_state": {"day_number": 5, "coins": 10}}
	var migrated: Dictionary = sm._migrate(v8.duplicate(true))
	var r: Dictionary = migrated.get("run", {})
	t.check(int(migrated.version) == GameConfig.SAVE_VERSION and int(r.get("grudge", -1)) == 0 and int(r.get("strikes", -1)) == 0 and not bool(r.get("won", true)),
		"v8 save: grudge 0, no strikes, not won")
	t.check(int(r.get("nights", 0)) == GameConfig.RUN_NIGHTS, "v8 save on day 5: the usual %d nights" % GameConfig.RUN_NIGHTS)
	v8.game_state.day_number = 15
	r = sm._migrate(v8.duplicate(true)).get("run", {})
	t.check(int(r.get("nights", 0)) == 14 + GameConfig.RUN_MIGRATION_MIN_NIGHTS_LEFT,
		"v8 save past the end: the Final Night is still ahead (%d)" % int(r.get("nights", 0)))
	sm.delete_save()
	gs.reset()
