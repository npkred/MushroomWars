extends RefCounted
## v0.10 TOWN: the market factor (off in scripted runs, pinned by overrides, saved seed),
## the gate and the town room (enter by day, walk rect, places, townsfolk), the menu pages
## (market / quests / tinkerer / fortune teller), quests (take, count, deliver, rewards
## through quest_reward, trinkets), the tinkerer's wares, the tracker, dusk (bell + walked
## out, never stuck in town at night) and the save round trip.


func run(t) -> void:
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var arcade: Node = t.root.get_node("Arcade")
	var medals: Node = t.root.get_node("Medals")
	var catalog = load("res://data/quests/quest_catalog.gd")
	await t.new_game()
	var main: Node = t.root.get_node("Main")
	var town = main.get_node("Overworld/YSort/TownArea")
	var gate = main.get_node("Overworld/YSort/TownSign")
	var outside: Node2D = main.get_node("Overworld/Markers/TownOutside")
	var player = t.get_first_node_in_group("player")
	var director = town.director
	var board = town.board
	var fade: float = GameConfig.DOOR_FADE_SEC * 2.0 + 0.35

	# --- Market ------------------------------------------------------------------------------
	var normal: int = gs.get_flower_price()
	t.check(not gs.is_market_active() and gs.get_market_factor() == 1.0 and normal == GameConfig.FLOWER_SELL_PRICE,
		"the market is off (x1.0) in scripted runs")
	gs.market_factor_override = 1.4
	t.check(gs.get_flower_price() == roundi(normal * 1.4) and gs.get_normal_flower_price() == normal,
		"market_factor_override multiplies the one flower price")
	gs.market_factor_override = -1.0
	gs.market_enabled_override = 1
	var allowed: Array = []
	for row in GameConfig.MARKET_FACTORS:
		allowed.append(float(row[0]))
	var valid := true
	var varied := false
	var poor_pairs := 0
	for d in range(1, 60):
		var f: float = gs.get_market_factor(d)
		if not (f in allowed) or f != gs.get_market_factor(d):
			valid = false
		if f != 1.0:
			varied = true
		if d > 1 and f < 1.0 and gs.get_market_factor(d - 1) < 1.0:
			poor_pairs += 1
	t.check(gs.get_market_factor(1) == 1.0 and valid and varied, "market days: day 1 normal, table factors, the same every time you ask")
	t.check(poor_pairs == 0, "a poor market day never follows a poor one")
	t.check(gs.get_flower_price_on(7) == maxi(1, roundi(normal * gs.get_market_factor(7))), "tomorrow's price is known today")
	var seed_before: int = gs.get_town_seed()
	var f9: float = gs.get_market_factor(9)
	gs.from_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
	t.check(gs.get_town_seed() == seed_before and gs.get_market_factor(9) == f9, "the market survives a save (the seed is in the extras)")
	gs.market_enabled_override = -1

	# --- The gate and the street ---------------------------------------------------------------
	t.check(town is Node2D and town.global_position == GameConfig.TOWN_AREA_ORIGIN and town.get_bounds().size == GameConfig.TOWN_ROOM_SIZE,
		"the town is a room at TOWN_AREA_ORIGIN")
	t.check(gate.is_open() and gate.get_interact_prompt() == "[E] Go to town", "the gate is open by day")
	gate.interact(player)
	await t.wait_sec(fade)
	t.check(player.current_interior == town and town.get_bounds().has_point(player.global_position), "E at the gate takes you to the town street")
	var cam = player.get_node("Camera2D")
	t.check(cam.limit_left == int(town.get_bounds().position.x) and cam.limit_right == int(town.get_bounds().end.x)
		and player.get_walk_rect() == town.get_walk_rect(), "camera limits and walk rect are the room's")
	t.check(town.places.size() == 4 and town.get_place(&"market") != null and town.get_place(&"quests") != null
		and town.get_place(&"tinker") != null and town.get_place(&"fortune") != null, "four places stand in the street")
	var reachable := true
	for kind in town.places:
		var p: Node2D = town.places[kind]
		if not town.get_walk_rect().grow(-4.0).has_point(p.global_position + Vector2(0, 26)):
			reachable = false
	t.check(reachable, "every place can be walked up to")
	t.check(town.folk.size() == GameConfig.TOWN_FOLK_COUNT and t.get_nodes_in_group("town_folk").size() == town.folk.size(), "townsfolk are about")
	town.folk[0].chat(player)
	t.check(town.folk[0].chats == 1 and town.folk[0].last_line != "", "a townsperson chats")
	t.check(town.get_exit_position() == outside.global_position, "the way home leads to TownOutside")

	# --- Market board ---------------------------------------------------------------------------
	gs.add_flowers(6)
	town.get_place(&"market").interact(player)
	await t.wait_frames(3)
	t.check(board.is_open() and board.page == &"market" and t.paused and board.buttons.has("SellAll"), "the market board opens its page (the game pauses)")
	var focus: Control = board.get_viewport().gui_get_focus_owner()
	t.check(focus != null and board.root.is_ancestor_of(focus), "the menu takes the focus when it opens")
	var coins: int = gs.coins
	board.buttons["SellAll"].pressed.emit()
	t.check(gs.flowers == 0 and gs.coins == coins + 6 * gs.get_flower_price(), "SELL ALL sells at today's price")
	await t.wait_frames(2)
	t.check(board.buttons["SellAll"].disabled, "nothing left to sell")
	board.close()
	focus = board.get_viewport().gui_get_focus_owner()
	t.check(not t.paused and not board.is_open() and (focus == null or not board.root.is_ancestor_of(focus)), "closing unpauses and lets the focus go")

	# --- Quests ---------------------------------------------------------------------------------
	t.check(director.get_offers().size() == GameConfig.QUEST_OFFERS, "the board has offers on a new game")
	var ids: Array = director.get_offers().map(func(q: Dictionary) -> String: return q.id)
	director.roll_offers()
	t.check(director.get_offers().map(func(q: Dictionary) -> String: return q.id) == ids, "the same day gives the same offers")
	var kinds_ok := true
	var known := ["plant", "water", "harvest", "sell", "wood", "golden", "neighbor_ko", "minion_ko", "raider_ko", "raid_damage",
		"steal", "wave", "fish", "forage", "trap", "defend_field", "wreck_blue", "flowers"]
	for tmpl in catalog.QUESTS:
		if not (tmpl.kind in known):
			kinds_ok = false
	t.check(kinds_ok and catalog.QUESTS.size() >= 5, "quest templates use known progress kinds")
	var harvest: Dictionary = catalog.make_quest(catalog.get_template("harvest"), 1, "coins", normal)
	harvest["uid"] = "t_0"
	var bring: Dictionary = catalog.make_quest(catalog.get_template("bring_flowers"), 1, "coins", normal)
	bring["uid"] = "t_1"
	var raiders: Dictionary = catalog.make_quest(catalog.get_template("raider_ko"), 1, "wood", normal)
	raiders["uid"] = "t_2"
	director.state()["offers"] = [harvest, bring, raiders]
	town.get_place(&"quests").interact(player)
	await t.wait_frames(3)
	t.check(board.page == &"quests" and board.buttons.has("Take_t_0") and board.buttons.has("Take_t_2"), "the quest board lists the offers")
	board.buttons["Take_t_0"].pressed.emit()
	await t.wait_frames(2)
	t.check(director.get_active().size() == 1 and director.get_offers().size() == 2 and board.buttons.has("Drop_t_0"), "TAKE moves a quest to your list")
	t.check(director.accept_quest("t_1") and not director.accept_quest("t_2") and GameConfig.QUEST_ACTIVE_MAX == 2, "your hands are full at QUEST_ACTIVE_MAX")
	await t.wait_frames(2)
	t.check(board.buttons.has("HandIn_t_1") and board.buttons["HandIn_t_1"].disabled and board.buttons["Take_t_2"].disabled,
		"a delivery shows HAND IN (off until you carry enough)")
	board.close()
	var seen := {"done": 0, "quest": 0}
	var on_done := func(_text: String, _reward: Dictionary) -> void: seen.done += 1
	var on_progress := func(kind: StringName, _n: int) -> void:
		if kind == &"quest":
			seen.quest += 1
	events.quest_completed.connect(on_done)
	events.progress_made.connect(on_progress)
	var target: int = harvest.target
	events.progress_made.emit(&"harvest", target - 1)
	t.check(director.get_quest_count(harvest) == target - 1 and director.get_active().size() == 2, "progress_made counts for a quest of that kind")
	var tracker = town.tracker
	await t.wait_frames(2)
	t.check(tracker.visible and tracker.lines.size() == 2 and tracker.position.x >= 1590.0 and tracker.position.y >= 330.0
		and tracker.size.y <= 230.0, "the tracker shows your quests in TOWN's HUD region")
	events.menu_visibility_changed.emit(true)
	await t.wait_frames(2)
	var hidden_in_menu: bool = not tracker.visible
	events.menu_visibility_changed.emit(false)
	await t.wait_frames(2)
	t.check(hidden_in_menu and tracker.visible, "the tracker hides while a menu is open")
	coins = gs.coins
	var done_before: int = medals.get_stat("quests_done")
	events.progress_made.emit(&"harvest", 1)
	t.check(gs.coins == coins + gs.get_quest_reward(int(harvest.reward.coins)) and director.get_active().size() == 1,
		"a finished quest pays by itself")
	t.check(seen.done == 1 and seen.quest == 1 and director.get_done_count() == 1 and medals.get_stat("quests_done") == done_before + 1,
		"it says so: quest_completed, progress_made(quest), Medals quests_done")
	arcade.set_state_mods(&"town_test", {&"quest_reward": [0.0, 2.0]})
	t.check(gs.get_quest_reward(10) == 20, "Arcade's quest_reward stat scales what quests pay")
	arcade.set_state_mods(&"town_test", {})
	t.check(not director.deliver_quest("t_1"), "no delivery without the goods")
	gs.add_flowers(int(bring.target) + 2)
	coins = gs.coins
	t.check(director.deliver_quest("t_1") and gs.flowers == 2 and gs.coins == coins + gs.get_quest_reward(int(bring.reward.coins)),
		"HAND IN takes the flowers and pays")
	gs.add_flowers(-2)
	var wood_before: int = gs.wood
	t.check(director.accept_quest("t_2"), "the next quest can be taken")
	events.progress_made.emit(&"raider_ko", int(raiders.target))
	t.check(gs.wood == wood_before + gs.get_quest_reward(int(raiders.reward.wood)) and director.get_active().is_empty(), "a wood reward pays wood")
	var charm: Dictionary = catalog.make_quest(catalog.get_template("plant"), 3, "lucky_clover", normal)
	charm["uid"] = "t_3"
	var dropped: Dictionary = catalog.make_quest(catalog.get_template("sell"), 1, "coins", normal)
	dropped["uid"] = "t_4"
	director.state()["offers"] = [charm, dropped]
	t.check(director.accept_quest("t_4") and director.drop_quest("t_4") and director.get_active().is_empty(), "DROP gives a quest up")
	t.check(int(charm.target) > int(catalog.make_quest(catalog.get_template("plant"), 3, "coins", normal).target), "a trinket quest asks for more")
	director.accept_quest("t_3")
	var crit: float = arcade.modify(GameConfig.CRIT_CHANCE, &"crit_chance")
	events.progress_made.emit(&"plant", int(charm.target))
	t.check(director.has_trinket("lucky_clover") and is_equal_approx(arcade.modify(GameConfig.CRIT_CHANCE, &"crit_chance"), crit + 0.03),
		"a trinket gives its bonus (an Arcade state)")
	events.quest_completed.disconnect(on_done)
	events.progress_made.disconnect(on_progress)

	# --- Save round trip (JSON: numbers come back as floats) ---------------------------------
	var again: Dictionary = catalog.make_quest(catalog.get_template("wood"), 2, "coins", normal)
	again["uid"] = "t_5"
	director.state()["offers"] = [again]
	director.accept_quest("t_5")
	events.progress_made.emit(&"wood", 3)
	gs.from_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
	arcade.reset()
	arcade.paused = true
	director.apply_trinkets()
	t.check(director.has_trinket("lucky_clover") and director.get_done_count() == 4 and director.get_active().size() == 1
		and director.get_quest_count(director.get_active()[0]) == 3, "quests, trinkets and counts survive a save")
	t.check(is_equal_approx(arcade.modify(GameConfig.CRIT_CHANCE, &"crit_chance"), crit + 0.03), "trinket bonuses come back after a load")
	events.progress_made.emit(&"wood", 500)
	t.check(director.get_active().is_empty() and director.get_done_count() == 5, "a loaded quest still counts and finishes")

	# --- The tinkerer ---------------------------------------------------------------------------
	gs.add_coins(2000)
	var bought := {"n": 0}
	var on_buy := func(_id: StringName) -> void: bought.n += 1
	events.town_purchase.connect(on_buy)
	var purchases_before: int = medals.get_stat("town_purchases")
	town.get_place(&"tinker").interact(player)
	await t.wait_frames(3)
	t.check(board.page == &"tinker" and board.buttons.has("Buy_repair_kit") and board.buttons.has("Buy_guard")
		and board.buttons.has("Buy_fertilizer") and board.buttons.has("Buy_stew"), "the tinkerer shows his wares")
	var growth: float = gs.get_growth_multiplier()
	coins = gs.coins
	board.buttons["Buy_fertilizer"].pressed.emit()
	t.check(gs.coins == coins - gs.get_tinker_price(&"fertilizer")
		and is_equal_approx(gs.get_growth_multiplier(), growth * GameConfig.TINKER_FERTILIZER_GROWTH), "fertilizer: flowers grow faster until dusk")
	await t.wait_frames(2)
	t.check(board.buttons["Buy_fertilizer"].disabled and director.get_ware_problem(&"fertilizer") == "Sold out today", "one of each a day")
	t.check(director.buy_ware(&"repair_kit") and director.has_repair_kit() and director.buy_ware(&"guard") and director.buy_ware(&"stew")
		and director.is_guard_hired() and director.is_stew_ready(), "kit, guard and stew are packed")
	board.close()
	var house = t.get_first_node_in_group("red_house")
	var hp = house.get_node("HealthComponent")
	var hit: int = int(hp.max_health * 0.6)
	hp.take_damage(hit)
	await t.wait_frames(3)
	t.check(not director.has_repair_kit() and hp.current_health == hp.max_health - hit + roundi(hp.max_health * GameConfig.TINKER_REPAIR_HEAL),
		"the repair kit patches the Town Hall when it drops below half")
	hp.heal_full()

	# --- The fortune teller ---------------------------------------------------------------------
	town.get_place(&"fortune").interact(player)
	await t.wait_frames(3)
	t.check(board.page == &"fortune" and board.buttons.has("Ask"), "the fortune teller asks for coins first")
	coins = gs.coins
	board.buttons["Ask"].pressed.emit()
	await t.wait_frames(2)
	t.check(director.has_fortune() and gs.coins == coins - gs.get_fortune_price() and not board.buttons.has("Ask")
		and board.find_child("Night%d" % (gs.day_number + 1), true, false) != null, "a reading shows tonight and tomorrow night")
	var fc: Dictionary = director.get_forecast(gs.day_number + 1)
	t.check(fc.waves == gs.get_wave_count(gs.day_number + 1) and not fc.blood_moon
		and director.get_forecast(gs.get_blood_moon_every()).blood_moon, "the forecast is GameState's truth (waves, blood moon)")
	board.close()
	t.check(bought.n == 5 and medals.get_stat("town_purchases") == purchases_before + 5, "purchases: town_purchase + Medals town_purchases")
	events.town_purchase.disconnect(on_buy)

	# --- Dusk: the bell, and out you go ---------------------------------------------------------
	t.check(player.current_interior == town, "still in town at the end of the day")
	town.get_place(&"market").interact(player)
	await t.wait_frames(2)
	board.close()
	tm.advance_phase()
	await t.wait_sec(fade)
	t.check(player.current_interior == null and player.global_position.distance_to(outside.global_position) < 6.0
		and director.bells_rung == 1, "at dusk the bell rings and you are walked out to TownOutside")
	t.check(not gate.is_open(), "the gate is closed at night")
	gate.interact(player)
	await t.wait_sec(fade)
	t.check(player.current_interior == null, "no way in at night")
	town.get_place(&"market").interact(player)
	t.check(not board.is_open(), "the places are closed at night")
	await t.wait_frames(3)
	t.check(is_instance_valid(director.hired_guard) and director.hired_guard.is_in_group("red_helper"), "the hired guard takes his post at dusk")
	t.check(arcade.has_buff(&"town_stew") and not arcade.has_buff(&"town_fertilizer"), "at night the stew works and the fertilizer is over")
	player.enter_area(town, town.get_entry_position())
	await t.wait_sec(1.2 + fade)
	t.check(player.current_interior == null and director.bells_rung == 1, "a player found in town at night is sent home (nobody gets stuck)")
	tm.advance_phase()
	await t.wait_frames(4)
	t.check(not is_instance_valid(director.hired_guard), "the hired guard leaves at dawn")
	t.check(director.get_offers().size() == GameConfig.QUEST_OFFERS and int(director.peek().get("offers_day", 0)) == gs.day_number
		and director.get_bought_today().is_empty() and not director.has_fortune(), "dawn: new offers, new stock, a new reading")
	t.check(gate.is_open(), "the gate opens again in the morning")
	gs.market_factor_override = -1.0
	gs.market_enabled_override = -1
