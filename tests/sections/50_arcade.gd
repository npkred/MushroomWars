extends RefCounted
## v0.6 stream B1 (arcade): scoring from Events, the multiplier, XP -> level-up
## -> perk cards, perk effects, callouts, results on game over, and the global
## records file staying untouched by tests.


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var arcade: Node = t.root.get_node("Arcade")
	var events: Node = t.root.get_node("Events")
	var effects: Node = arcade.get_node("PerkEffects")
	var catalog = load("res://data/perks/perk_catalog.gd")
	var player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")

	# --- The records file is never touched by tests -------------------------------
	var records_path: String = GameConfig.ARCADE_RECORDS_PATH
	var file_existed := FileAccess.file_exists(records_path)
	var file_before := FileAccess.get_file_as_string(records_path) if file_existed else ""
	var records_before: Dictionary = arcade.records.duplicate()
	t.check(not arcade.persist and not arcade.offer_perks, "scripted runs don't persist records or pop perk cards")
	t.check(arcade.records.keys().size() == 3 and arcade.records.has("high_score")
		and arcade.records.has("best_level") and arcade.records.has("best_day"), "records = high_score, best_level, best_day")

	# Listeners for what the Arcade tells the rest of the game.
	var callouts: Array = []
	var pops: Array = []
	var offers: Array = []
	var chosen: Array = []
	var results: Array = []
	var on_callout := func(text: String, style: StringName) -> void: callouts.append([text, style])
	var on_pop := func(points: int, pos: Vector2, reason: StringName) -> void: pops.append([points, pos, reason])
	var on_offer := func(choices: Array) -> void: offers.append(choices)
	var on_chosen := func(id: StringName) -> void: chosen.append(id)
	var on_results := func(r: Dictionary) -> void: results.append(r)
	events.callout.connect(on_callout)
	events.score_popped.connect(on_pop)
	events.perk_choice_requested.connect(on_offer)
	events.perk_chosen.connect(on_chosen)
	events.game_results_ready.connect(on_results)

	# --- Paused (the default in tests): gameplay events score nothing -------------
	events.progress_made.emit(&"sell", 30)
	events.player_hit_landed.emit(neighbor, 10, false)
	await t.wait_frames(2)
	t.check(arcade.score == 0 and arcade.xp == 0, "paused arcade ignores gameplay events")

	# --- Scoring from Events -------------------------------------------------------
	arcade.paused = false
	events.progress_made.emit(&"sell", 30)
	t.check(arcade.score == GameConfig.SCORE_SELL_PER_COIN * 30, "selling scores per coin")
	t.check(arcade.xp == 30 / GameConfig.XP_SELL_COINS_PER_XP, "selling gives XP")
	t.check(arcade.multiplier > 1.0, "scoring builds the multiplier")

	var m: float = arcade.multiplier
	var score0: int = arcade.score
	pops.clear()
	events.player_hit_landed.emit(neighbor, 10, false)
	t.check(arcade.score - score0 == roundi(10 * GameConfig.SCORE_PER_DAMAGE * m), "hits score by damage x multiplier")
	t.check(pops.size() == 1 and pops[0][2] == &"hit" and pops[0][1] != Vector2.INF, "hits pop their points in the world")
	t.check(arcade.multiplier > m, "hits build the multiplier")

	m = arcade.multiplier
	score0 = arcade.score
	arcade.reset_callout_limit()
	callouts.clear()
	events.player_hit_landed.emit(neighbor, 10, true)
	t.check(arcade.score - score0 == roundi(10 * GameConfig.SCORE_PER_DAMAGE * GameConfig.SCORE_CRIT_MULT * m), "crits score double")
	t.check(callouts.size() == 1 and callouts[0][1] == &"crit", "crits shout a callout")

	# KO credit: you hit him (above), so the KO is yours.
	m = arcade.multiplier
	score0 = arcade.score
	arcade.reset_callout_limit()
	callouts.clear()
	events.enemy_knocked_out.emit(neighbor, neighbor.global_position, &"neighbor")
	t.check(arcade.kos == 1, "your knock-outs are counted")
	t.check(arcade.score - score0 == roundi(GameConfig.SCORE_KO[&"neighbor"] * m), "a neighbor KO scores big")
	t.check(callouts.size() == 1, "a KO shouts a callout")
	# Someone else's KO (never hit by you): just an assist.
	var stranger := Node2D.new()
	stranger.add_to_group("enemy")
	t.current_scene.add_child(stranger)
	m = arcade.multiplier
	score0 = arcade.score
	events.enemy_knocked_out.emit(stranger, Vector2(500, 600), &"minion")
	t.check(arcade.kos == 1 and arcade.score - score0 == roundi(roundi(GameConfig.SCORE_KO[&"minion"] * GameConfig.SCORE_ASSIST_FRACTION) * m),
		"a KO you had no part in is only an assist")
	stranger.queue_free()

	m = arcade.multiplier
	score0 = arcade.score
	events.goal_completed.emit("Test goal", 5)
	t.check(arcade.score - score0 == roundi(GameConfig.SCORE_GOAL * m), "completed goals score")

	# Farming: yours (credited) scores in full with XP; a helper's only a bit.
	m = arcade.multiplier
	score0 = arcade.score
	var xp0: int = arcade.xp
	arcade.credit_next_action(player.global_position)
	events.progress_made.emit(&"plant", 1)
	t.check(arcade.score - score0 == roundi(GameConfig.SCORE_PLANT * m) and arcade.xp == xp0 + GameConfig.XP_PLANT,
		"your planting scores + XP")
	m = arcade.multiplier
	score0 = arcade.score
	xp0 = arcade.xp
	events.progress_made.emit(&"plant", 1)
	await t.wait_frames(2)
	t.check(arcade.score - score0 == roundi(roundi(GameConfig.SCORE_PLANT * GameConfig.SCORE_HELPER_FRACTION) * m)
		and arcade.xp == xp0, "a helper's planting scores a little, no XP")

	# --- Multiplier: grows, waits, drains, hurts --------------------------------
	arcade._set_multiplier(1.0)
	arcade._mult_milestone = 0
	arcade.reset_callout_limit()
	callouts.clear()
	arcade.add_heat(2.0)
	t.check(is_equal_approx(arcade.multiplier, 3.0), "heat builds the multiplier")
	t.check(callouts.any(func(c: Array) -> bool: return c[0] == "ON FIRE!"), "x3 shouts ON FIRE!")
	arcade.add_heat(99.0)
	t.check(is_equal_approx(arcade.multiplier, GameConfig.MULT_MAX), "the multiplier is capped")
	arcade._set_multiplier(3.0)
	arcade.add_heat(0.0)
	arcade._tick_multiplier(1.0)
	t.check(is_equal_approx(arcade.multiplier, 3.0) and arcade.get_multiplier_hold() > 0.0, "the multiplier holds a while")
	arcade._idle = arcade.get_multiplier_idle_limit() + 0.01
	arcade._tick_multiplier(1.0)
	t.check(arcade.multiplier < 3.0 and arcade.multiplier > 1.0, "idle: the multiplier drains")
	t.check(arcade.get_multiplier_hold() == 0.0, "draining shows an empty hold ring")
	arcade._idle = 0.0
	arcade._set_multiplier(3.0)
	events.player_hurt.emit(5)
	t.check(is_equal_approx(arcade.multiplier, 1.0 + 2.0 * GameConfig.MULT_HURT_KEEP), "getting hurt costs part of the multiplier")
	arcade._set_multiplier(5.0)
	events.player_knocked_out.emit()
	t.check(is_equal_approx(arcade.multiplier, 1.0), "getting knocked out resets the multiplier")
	arcade.add_perk(&"clout")
	arcade._set_multiplier(1.0)
	t.check(is_equal_approx(arcade.multiplier, 1.0 + GameConfig.CLOUT_FLOOR_PER_STACK), "Clout: the multiplier has a floor")
	arcade.add_perk(&"plot_armor")
	arcade._set_multiplier(4.0)
	events.player_hurt.emit(5)
	t.check(is_equal_approx(arcade.multiplier, 1.0 + 3.0 * GameConfig.PLOT_ARMOR_HURT_KEEP), "Plot Armor: getting hurt costs less")
	arcade.reset()

	# --- Callouts are rate-limited ------------------------------------------------
	arcade.reset_callout_limit()
	t.check(arcade.shout("ONE", &"hit"), "a callout shows")
	t.check(not arcade.shout("TWO", &"hit"), "a second one right away is dropped")
	t.check(arcade.shout("THREE", &"epic"), "a more important one gets through")
	arcade.reset_callout_limit()
	t.check(arcade.shout("small", &"crit", true), "small chatter shows")
	arcade.reset_callout_limit()
	arcade._small_callout_time = Time.get_ticks_msec() / 1000.0
	t.check(not arcade.shout("small again", &"crit", true), "small chatter has a cooldown")

	# --- XP -> level up -> perk cards (only when not paused) -----------------------
	offers.clear()
	arcade.paused = true
	arcade.offer_perks = true
	arcade.add_xp(arcade.get_xp_to_next())
	await t.wait_frames(3)
	t.check(arcade.level == 2 and arcade.pending_perks == 0 and offers.is_empty(), "paused: level-ups offer no perks")
	arcade.paused = false
	arcade.offer_perks = false
	arcade.add_xp(arcade.get_xp_to_next())
	await t.wait_frames(3)
	t.check(arcade.level == 3 and offers.is_empty(), "offer_perks off: no cards")
	arcade.offer_perks = true
	callouts.clear()
	arcade.reset_callout_limit()
	arcade.add_xp(arcade.get_xp_to_next())
	await t.wait_frames(2)
	t.check(arcade.level == 4 and callouts.any(func(c: Array) -> bool: return c[0] == "LEVEL UP!"), "level-up shouts LEVEL UP!")
	t.check(offers.size() == 1 and offers[0].size() == GameConfig.PERK_CHOICES, "a level-up asks for a perk pick")
	var offer: Array = offers[0] if offers.size() > 0 else []
	var distinct := {}
	for id in offer:
		distinct[id] = true
	t.check(distinct.size() == offer.size() and arcade.current_offer == offer, "the cards are different perks")
	# The overlay shows the cards: the game pauses, a key picks.
	var cards_screen = t.current_scene.get_node("ArcadeOverlay").perk_cards
	await t.wait_sec(0.8)
	t.check(cards_screen.is_open() and t.paused, "the perk cards pause the game")
	await t.wait_sec(0.6)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_2
	key.keycode = KEY_2
	key.pressed = true
	t.root.push_input(key)
	await t.wait_frames(1)
	var picked: StringName = offer[1] if offer.size() > 1 else &""
	t.check(arcade.perk_count(picked) == 1 and chosen.has(picked), "pressing 2 picks the second card")
	t.check(arcade.pending_perks == 0 and arcade.current_offer.is_empty(), "the pick clears the offer")
	await t.wait_sec(1.3)
	t.check(not cards_screen.is_open() and not t.paused, "the cards close and the game goes on")
	# (Drop the random pick so the numbers below stay exact.)
	arcade.perks.clear()
	arcade._rebuild_mods()
	# Two level-ups at once: picks wait their turn.
	offers.clear()
	arcade.add_xp(arcade.get_xp_to_next() + roundi(GameConfig.XP_BASE * pow(GameConfig.XP_GROWTH, arcade.level)))
	await t.wait_frames(2)
	t.check(arcade.pending_perks == 2 and offers.size() == 1, "two level-ups: one pick now, one waiting")
	arcade.choose_perk(arcade.current_offer[0])
	await t.wait_frames(2)
	t.check(arcade.pending_perks == 1 and offers.size() == 2, "the next pick comes after the first")
	arcade.choose_perk(arcade.current_offer[0])
	await t.wait_sec(0.8)
	t.check(not cards_screen.is_open() and not t.paused, "picks made elsewhere close no cards (stale offers skipped)")
	arcade.offer_perks = false

	# --- Rolling cards: weights, maxed perks, Lucky Clover ---------------------------
	var all_perks: Array = catalog.all()
	var ids := {}
	var rarities := {}
	var specials := 0
	var valid := true
	for perk in all_perks:
		ids[perk.id] = true
		rarities[perk.rarity] = true
		if perk.get("special", false):
			specials += 1
		for stat in perk.get("mods", {}):
			if not (stat in arcade.STATS or stat in arcade.ARCADE_STATS or stat in catalog.V10_STATS):
				valid = false
		if String(perk.get("name", "")) == "" or String(perk.get("text", "")) == "" or int(perk.get("max", 0)) < 1:
			valid = false
	t.check(all_perks.size() >= 50 and ids.size() == all_perks.size(), "50+ perks with unique ids (%d)" % all_perks.size())
	t.check(rarities.size() == 4 and specials >= 20, "every rarity, lots of special perks (%d)" % specials)
	t.check(valid, "every perk has a name, text, max and known stats")
	arcade.reset()
	for i in 5:
		arcade.add_perk(&"thicc_stem")
		arcade.add_perk(&"angry_spores")
		arcade.add_perk(&"zoomies")
	t.check(not arcade.add_perk(&"thicc_stem"), "a maxed perk can't stack more")
	var maxed_offered := false
	for i in 60:
		var roll: Array = arcade.roll_perk_choices()
		if roll.size() != GameConfig.PERK_CHOICES or roll.has(&"thicc_stem") or roll.has(&"angry_spores") or roll.has(&"zoomies"):
			maxed_offered = true
	t.check(not maxed_offered, "maxed perks are never offered")
	t.check(arcade.get_rarity_weight(&"common") > arcade.get_rarity_weight(&"legendary"), "legendary cards are rare")
	arcade.add_perk(&"lucky_clover")
	t.check(arcade.get_choice_count() == GameConfig.PERK_CHOICES + 1, "Lucky Clover: one more card")
	arcade.reset()

	# --- Choosing a perk applies it --------------------------------------------------
	var speed: float = gs.get_player_speed()
	chosen.clear()
	arcade.choose_perk(&"zoomies")
	t.check(chosen == [&"zoomies"] and is_equal_approx(gs.get_player_speed(), speed * 1.12), "a chosen perk applies at once")
	m = arcade.multiplier
	score0 = arcade.score
	arcade.choose_perk(&"show_off")
	arcade.add_score(100)
	t.check(arcade.score - score0 == roundi(100 * m * 1.2), "Show Off: more score")
	arcade.reset()

	# --- Special perks -------------------------------------------------------------
	# Vampire Cap: heal from damage dealt.
	arcade.add_perk(&"vampire_cap")
	player.health.setup(player.health.max_health, 50)
	events.player_hit_landed.emit(neighbor, 50, false)
	t.check(player.health.current_health == 50 + roundi(50 * GameConfig.LIFESTEAL_FRACTION), "Vampire Cap heals")
	# Snack Break: KOs heal.
	arcade.add_perk(&"snack_break")
	var hp: int = player.health.current_health
	events.enemy_knocked_out.emit(neighbor, neighbor.global_position, &"neighbor")
	t.check(player.health.current_health == hp + GameConfig.SNACK_HEAL, "Snack Break: KOs heal")
	# Cha-Ching Crits: coins from crits.
	arcade.add_perk(&"cha_ching")
	var coins: int = gs.coins
	events.player_hit_landed.emit(neighbor, 10, true)
	t.check(gs.coins == coins + GameConfig.CRIT_COINS, "Cha-Ching: crits drop coins")
	# Green Thumb: extra flowers per harvest.
	arcade.add_perk(&"green_thumb")
	var flowers: int = gs.flowers
	events.progress_made.emit(&"harvest", 3)
	t.check(gs.flowers == flowers + GameConfig.EXTRA_FLOWERS_PER_HARVEST, "Green Thumb: bonus flower")
	# Adrenaline: a dodge gives a buff.
	arcade.add_perk(&"adrenaline")
	events.player_dodged.emit()
	t.check(arcade.has_buff(&"adrenaline") and gs.get_player_speed() > speed, "Adrenaline: dodging gives a speed buff")
	# Berserker: low HP = more damage.
	arcade.reset()
	arcade.clear_buffs()
	var dmg: int = gs.get_player_damage()
	arcade.add_perk(&"berserker")
	player.health.setup(player.health.max_health, roundi(player.health.max_health * 0.3))
	t.check(arcade.has_state(&"berserk") and gs.get_player_damage() == roundi(dmg * 1.4), "Berserker: low HP hits harder")
	player.health.heal_full()
	t.check(not arcade.has_state(&"berserk") and gs.get_player_damage() == dmg, "Berserker: off again when healed")
	arcade.reset()

	# Fighting perks need the night and more than one enemy.
	gs.day_number = 7
	var camp = t.current_scene.get_node("Overworld/YSort/BlueCamp")
	camp.hire_up_to_target(false)
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(camp.minions.size() >= 1, "a minion to test fighting perks on")
	if camp.minions.size() >= 1:
		var minion = camp.minions[0]
		player.global_position = Vector2(700, 760)
		neighbor.global_position = Vector2(900, 700)
		minion.global_position = Vector2(950, 700)
		for other in camp.minions:
			if other != minion:
				other.global_position = Vector2(-400, 900)
		# Zap Cap: a hit sparks to the nearest other enemy.
		arcade.add_perk(&"zap_cap")
		var m_hp: int = minion.health.current_health
		events.player_hit_landed.emit(neighbor, 20, false)
		t.check(minion.health.current_health == m_hp - roundi(20 * GameConfig.CHAIN_DAMAGE_FRACTION), "Zap Cap: hits jump to the next enemy")
		arcade.reset()
		# Spore Lord: (pinned) hits set off a small blast.
		arcade.add_perk(&"spore_lord")
		effects.spore_lord_chance_override = 1.0
		neighbor.global_position = Vector2(900, 700)
		minion.global_position = Vector2(930, 700)
		m_hp = minion.health.current_health
		events.player_hit_landed.emit(neighbor, 20, false)
		await t.wait_frames(1)
		t.check(minion.health.current_health < m_hp, "Spore Lord: hits blast nearby enemies")
		effects.spore_lord_chance_override = -1.0
		arcade.reset()
		# Kaboom Spores: a KO explodes, hurting and flinging enemies around it.
		arcade.add_perk(&"kaboom_spores")
		neighbor.global_position = Vector2(900, 700)
		var n_hp: int = neighbor.health.current_health
		events.enemy_knocked_out.emit(minion, Vector2(960, 700), &"minion")
		await t.wait_frames(1)
		var blast := roundi(gs.get_player_damage() * GameConfig.SPORE_BLAST_DAMAGE_FRACTION)
		t.check(neighbor.health.current_health == n_hp - blast, "Kaboom Spores: a KO blasts the enemies near it")
		t.check(neighbor._knockback.length() > 0.0 or neighbor.global_position.distance_to(Vector2(960, 700)) > 61.0,
			"Kaboom Spores: the blast flings them")
		t.check(effects.spore_blast(Vector2(-3000, 0), 100.0, 5, 0.0) == 0, "a blast far away hits nobody")
		arcade.reset()

	# --- New high score + results on game over ----------------------------------------
	arcade.reset()
	arcade.records.high_score = 100
	arcade.record_at_start = 100
	arcade.reset_callout_limit()
	callouts.clear()
	arcade.add_score(150)
	t.check(callouts.any(func(c: Array) -> bool: return c[0] == "NEW HIGH SCORE!"), "beating the record shouts NEW HIGH SCORE!")
	arcade.add_perk(&"zoomies")
	arcade.save_records()
	events.game_over.emit("test")
	await t.wait_frames(1)
	t.check(results.size() == 1, "game over sends the results")
	if results.size() == 1:
		var r: Dictionary = results[0]
		var keys_ok := true
		for k in ["score", "high_score", "new_high_score", "level", "day", "nights_survived", "kos", "best_combo", "perks"]:
			if not r.has(k):
				keys_ok = false
		t.check(keys_ok, "results have every key")
		t.check(r.score == 150 and r.high_score == 150 and r.new_high_score is bool and r.new_high_score, "results: new high score")
		t.check(r.perks is Array and r.perks.has(&"zoomies") and r.day == gs.day_number, "results: perks + day")
	t.check(FileAccess.file_exists(records_path) == file_existed
		and (FileAccess.get_file_as_string(records_path) if file_existed else "") == file_before, "tests never touch the records file")

	# --- Clean up ---------------------------------------------------------------------
	events.callout.disconnect(on_callout)
	events.score_popped.disconnect(on_pop)
	events.perk_choice_requested.disconnect(on_offer)
	events.perk_chosen.disconnect(on_chosen)
	events.game_results_ready.disconnect(on_results)
	arcade.records = records_before
	arcade.offer_perks = false
	t.paused = false
	await t.new_game()
