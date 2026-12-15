extends RefCounted
## v0.12 FOLK: the six named folk (slot, gift_target contract, bench at home in scripted
## runs), friendship (talk once a day, gifts with reactions, hearts, heart rewards through
## ONE Arcade state), lines (intro, tier, season, weather, last night), requests (asked by
## talking, counted, delivered), the story (chapters in order, letters, Granny's letter
## through Perry), the living part behind enabled_override (morning post, mail at dawn,
## festival + contest, Perry's wares, Sarge and Granny at night, Doc's house call), the
## menus (talk, mail, trader, journal on open_journal) and the save round trip.


func run(t) -> void:
	print("FOLK: named villagers, friendship, requests, story, festival")
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var arcade: Node = t.root.get_node("Arcade")
	var medals: Node = t.root.get_node("Medals")
	var catalog = load("res://data/folk/folk_catalog.gd")
	var story = load("res://data/folk/folk_story.gd")
	var items = load("res://data/items/item_catalog.gd")
	await t.new_game()
	var main: Node = t.root.get_node("Main")
	var folk = main.get_node("Folk")
	var places = main.get_node("Overworld/YSort/FolkPlaces")
	var player = t.get_first_node_in_group("player")

	# --- The slot -----------------------------------------------------------------------------
	t.check(catalog.FOLK.size() == 6 and t.get_nodes_in_group("folk_person").size() == 6
		and t.get_nodes_in_group("gift_target").size() == 6, "six named folk stand in the village (group gift_target)")
	var all_home := true
	var sheets := true
	for f in catalog.FOLK:
		var person = places.get_person(f.id)
		if person == null or person.global_position.distance_to(f.home) > 2.0 or not person.has_method("receive_gift"):
			all_home = false
		if not ResourceLoader.exists("res://assets/sprites/characters/hd/%s.png" % f.sheet) or f.hearts.size() != 5 \
				or f.requests.size() != 3 or f.lines.low.size() != 3 or f.lines.high.size() != 3:
			sheets = false
	t.check(all_home and not folk.is_live(), "scripted runs: the living part is off and everyone stays on their bench")
	t.check(sheets, "every folk has a sheet, 5 heart rewards, 3 requests and lines for every mood")
	for id in [&"gift_blue_jam", &"gift_scarf", &"gift_ribbon", &"gift_invitation"]:
		t.check(items.has_item(id) and ResourceLoader.exists(items.get_item(id).icon), "item %s is in the catalog with an icon" % id)
	t.check(places.mailbox != null and places.mailbox.visible and not places.prize_table.visible and not places.trader.visible,
		"the mailbox stands by the house; no festival and no trader on a plain day")
	folk.journal.open_menu()
	await t.wait_frames(2)
	for p in [&"requests", &"story", &"folk"]:
		folk.journal.show_page(p)
	folk.journal.close()
	t.check(not gs.extras.has("folk") and not gs.extras.has("bag"), "a new game (and reading the journal) creates no folk state")

	# --- Hearts and talking ---------------------------------------------------------------------
	t.check(gs.get_folk_hearts_for(0) == 0 and gs.get_folk_hearts_for(GameConfig.FOLK_HEART_POINTS[1]) == 1
		and gs.get_folk_hearts_for(GameConfig.FOLK_HEART_POINTS[3] - 1) == 2 and gs.get_folk_hearts_for(999) == 5,
		"hearts come from points (GameState.get_folk_hearts_for)")
	var granny: Dictionary = catalog.get_folk(&"granny")
	t.check(folk.pick_line(&"granny") == granny.lines.intro, "the first chat is an introduction")
	var said: Dictionary = folk.talk(&"granny")
	t.check(said.text == granny.lines.intro and folk.has_met(&"granny") and folk.get_points(&"granny") == GameConfig.FOLK_TALK_POINTS,
		"talking pays friendship")
	said = folk.talk(&"granny")
	t.check(folk.get_points(&"granny") == GameConfig.FOLK_TALK_POINTS and said.text in granny.lines.low,
		"only the first chat of a day counts; strangers get the cool lines")
	folk.add_points(&"granny", GameConfig.FOLK_HEART_POINTS[4])
	t.check(folk.get_hearts(&"granny") == 4 and folk.pick_line(&"granny") in granny.lines.high, "good friends get the warm lines")
	# Season, weather, last night: day 2 + index 0 -> topic 2 (tier); sarge (index 1) on day 3 -> topic 1.
	folk.talk(&"sarge")
	gs.day_number = 3
	var sarge: Dictionary = catalog.get_folk(&"sarge")
	t.check(folk.pick_line(&"sarge") == sarge.lines.season[&"spring"], "a first chat of the day can be about the season")
	folk.weather_override = &"storm"
	t.check(folk.pick_line(&"sarge") == sarge.lines.weather[&"storm"], "...or about the weather (SEASON's get_weather is guarded)")
	folk.weather_override = &""
	gs.day_number = 2
	folk.last_night = "lost"
	t.check(folk.pick_line(&"sarge") == sarge.lines.night["lost"], "...or about how last night went")
	folk.last_night = ""
	gs.day_number = 1

	# --- Gifts ----------------------------------------------------------------------------------
	t.check(catalog.reaction(&"granny", &"honey") == &"loved" and catalog.reaction(&"granny", &"flowers") == &"liked"
		and catalog.reaction(&"granny", &"bomb") == &"disliked" and catalog.reaction(&"granny", &"no_such_thing") == &"neutral"
		and catalog.reaction(&"button", &"relic_old_coin") == &"loved", "likes: loved / liked / disliked, a prefix (relic_*), unknown = neutral")
	t.check(folk.get_gift_problem(&"doc", &"flowers") != "" and folk.give_gift(&"doc", &"flowers") == &"", "no flowers, no gift")
	gs.add_flowers(10)
	gs.add_item(&"herb", 2)
	gs.add_item(&"gift_invitation", 1)
	var giftable: Array = []
	for entry in folk.get_giftables():
		giftable.append(entry[0])
	t.check(giftable[0] == &"flowers" and &"herb" in giftable and not (&"gift_invitation" in giftable),
		"the bag's gifts: flowers in bunches first, never the story letter")
	gs.take_item(&"gift_invitation", 1)
	var seen := {"gift": 0, "how": &"", "progress": 0}
	var on_gift := func(_id: StringName, _item: StringName, how: StringName) -> void:
		seen.gift += 1
		seen.how = how
	var on_progress := func(kind: StringName, n: int) -> void:
		if kind == &"gift":
			seen.progress += n
	events.folk_gift_given.connect(on_gift)
	events.progress_made.connect(on_progress)
	var gifts_before: int = medals.get_stat("gifts_given")
	var doc_person = places.get_person(&"doc")
	t.check(doc_person.receive_gift(&"herb") and seen.how == &"loved" and gs.get_item_count(&"herb") == 1
		and folk.get_points(&"doc") == GameConfig.FOLK_GIFT_POINTS[&"loved"] and folk.get_hearts(&"doc") == 1,
		"receive_gift (the cross-stream contract): a loved gift, taken from the bag, a heart")
	t.check(seen.gift == 1 and seen.progress == 1 and medals.get_stat("gifts_given") == gifts_before + 1
		and folk.get_known_reaction(&"doc", &"herb") == &"loved" and folk.get_known_reaction(&"doc", &"honey") == &"",
		"a gift: folk_gift_given, progress 'gift', Medals gifts_given, and the journal learns the like")
	t.check(gs.get_item_count(&"bandage") == 2, "Doc's first heart pays two bandages")
	t.check(not doc_person.receive_gift(&"herb") and gs.get_item_count(&"herb") == 1, "one gift per person and day")
	t.check(folk.give_gift(&"sarge", &"flowers") == &"neutral" and gs.flowers == 10 - GameConfig.FOLK_FLOWER_GIFT
		and folk.last_gift_line == sarge.gift_special[&"flowers"], "a bunch of flowers costs three; some gifts get a line of their own")
	events.folk_gift_given.disconnect(on_gift)
	events.progress_made.disconnect(on_progress)

	# --- Heart rewards --------------------------------------------------------------------------
	var hp_before: int = gs.get_player_max_hp()
	t.check(arcade.has_state(folk.MODS_STATE) and hp_before == GameConfig.PLAYER_MAX_HP + 25,
		"Granny at 4 hearts: +10 and +15 max health through one Arcade state")
	t.check(gs.get_item_count(&"gift_scarf") == 1, "her first heart: a scarf (paid once)")
	var friends_before: int = medals.get_stat("friends_made")
	folk.add_points(&"chanty", GameConfig.FOLK_HEART_POINTS[3])
	t.check(gs.flowers == 10 - GameConfig.FOLK_FLOWER_GIFT + 6 and is_equal_approx(arcade.modify(1.0, &"growth"), 1.08)
		and medals.get_stat("friends_made") == friends_before + 1, "Chanty: flowers once, growth x1.08, a friend at 3 hearts")
	folk.add_points(&"chanty", -GameConfig.FOLK_HEART_POINTS[3])
	t.check(is_equal_approx(arcade.modify(1.0, &"growth"), 1.0), "hearts lost, bonus gone")
	folk.add_points(&"chanty", GameConfig.FOLK_HEART_POINTS[3])
	t.check(gs.flowers == 10 - GameConfig.FOLK_FLOWER_GIFT + 6, "...and a heart won back does not pay twice")
	folk.add_points(&"granny", 100)
	t.check(folk.get_hearts(&"granny") == 5 and (gs.get_item_count(&"gear_crystal_charm") == 1 or gs.coins >= 150),
		"Granny's fifth heart: the charm if GEAR has it, coins if not")

	# --- Requests -------------------------------------------------------------------------------
	var req: Dictionary = folk.get_request(&"sarge")
	t.check(req.index == 0 and req.asked and req.count[0] == &"raider_ko" and req.have == 0, "talking is how a favour gets asked")
	t.check(not folk.get_request(&"truffle").asked, "nobody you have not talked to asks for anything")
	var coins_before: int = gs.coins
	var points_before: int = folk.get_points(&"sarge")
	events.progress_made.emit(&"raider_ko", 3)
	t.check(folk.get_request(&"sarge").have == 3, "counting favours count progress_made")
	events.progress_made.emit(&"raider_ko", 2)
	t.check(folk.get_requests_done(&"sarge") == 1 and gs.coins == coins_before + 25
		and folk.get_points(&"sarge") == points_before + GameConfig.FOLK_REQUEST_POINTS, "done: coins and friendship")
	t.check(folk.get_request(&"sarge").index == 1 and not folk.get_request(&"sarge").asked, "the next favour waits for the next chat")
	folk.talk(&"sarge")
	t.check(folk.get_request(&"sarge").asked and not folk.can_deliver_request(&"sarge"), "a delivery needs the goods")
	gs.add_wood(15)
	t.check(folk.can_deliver_request(&"sarge") and folk.deliver_request(&"sarge") and gs.wood == 0
		and folk.get_requests_done(&"sarge") == 2, "handing over 15 wood finishes it")
	t.check(folk.get_request(&"button").locked == false and folk.get_request(&"sarge").locked == (folk.get_hearts(&"sarge") < 3),
		"later favours need hearts")

	# --- The story ------------------------------------------------------------------------------
	t.check(story.CHAPTERS.size() == 6 and folk.get_open_chapters() == 0 and folk.pending_chapter_for(&"granny") == 0,
		"six chapters, none open, Granny says nothing before the first letter")
	var chapters_before: int = medals.get_stat("story_chapters")
	gs.day_number = 2
	t.check(folk.post_letter(&"complaint") and not folk.post_letter(&"complaint") and folk.has_mail(), "a letter arrives once")
	places._sync()
	t.check(places.mailbox.sprite.texture == places._mail_full, "the mailbox shows its flag")
	places.mailbox.interact(player)
	await t.wait_frames(2)
	t.check(folk.talk_menu.is_open() and folk.talk_menu.mode == &"mail" and folk.talk_menu.letter.id == &"complaint"
		and folk.talk_menu.find_child("Letter", true, false) != null, "E at the mailbox opens the letter")
	folk.talk_menu.close()
	t.check(folk.is_chapter_open(1) and not folk.has_mail() and medals.get_stat("story_chapters") == chapters_before + 1,
		"reading it opens chapter 1 (Medals story_chapters)")
	gs.day_number = 3
	t.check(folk.pending_chapter_for(&"granny") == 2, "day 3: Granny has chapter 2 to tell")
	said = folk.talk(&"granny")
	t.check(said.chapter == 2 and folk.is_chapter_open(2) and said.text.contains("Little Bluebell"), "she tells it when you talk")
	gs.day_number = 8
	t.check(folk.pending_chapter_for(&"granny") == 0, "chapter 5 waits for Sarge's and Perry's parts")
	folk.add_points(&"sarge", 40)
	t.check(folk.talk(&"sarge").chapter == 3, "Sarge (2 hearts) tells chapter 3")
	t.check(folk.talk_trader().chapter == 4, "Perry tells chapter 4")
	t.check(folk.talk(&"granny").chapter == 5 and gs.get_item_count(&"gift_invitation") == 1, "chapter 5: Granny confesses and hands you her letter")
	t.check(not folk.can_open_chapter(6) and folk.can_deliver_letter() and folk.deliver_letter()
		and gs.get_item_count(&"gift_invitation") == 0, "the letter goes east with Perry")
	t.check(not ("reply" in folk.get_mail()), "no reply before day %d" % GameConfig.FOLK_STORY_DAYS[6])
	gs.day_number = GameConfig.FOLK_STORY_DAYS[6]
	folk._check_reply()
	t.check("reply" in folk.get_mail(), "then the neighbor writes back")
	t.check(folk.read_next_letter().id == &"reply" and folk.is_chapter_open(6) and folk.get_open_chapters() == 6,
		"reading the reply opens the last chapter")

	# --- Menus ----------------------------------------------------------------------------------
	gs.day_number = 9
	var chanty_person = places.get_person(&"chanty")
	chanty_person._talk_area.interact(player)
	await t.wait_frames(3)
	var menu = folk.talk_menu
	t.check(menu.is_open() and menu.mode == &"person" and menu.folk_id == &"chanty" and menu.speech != ""
		and menu.buttons.has("Gift_flowers"), "E at a person opens the talk menu with a gift button for flowers")
	t.check(t.root.gui_get_focus_owner() != null and menu.is_ancestor_of(t.root.gui_get_focus_owner()), "the menu takes the focus (pad)")
	var chanty_points: int = folk.get_points(&"chanty")
	menu.buttons["Gift_flowers"].pressed.emit()
	await t.wait_frames(2)
	t.check(folk.get_points(&"chanty") == mini(100, chanty_points + GameConfig.FOLK_GIFT_POINTS[&"loved"])
		and menu.speech == catalog.get_folk(&"chanty").lines.gift[&"loved"] and menu.buttons["Gift_flowers"].disabled,
		"a gift from the menu: he loves flowers, says so, and that was today's gift")
	menu.close()
	t.check(t.root.gui_get_focus_owner() == null or not menu.is_ancestor_of(t.root.gui_get_focus_owner()), "closing releases the focus")
	var press := InputEventAction.new()
	press.action = &"open_journal"
	press.pressed = true
	Input.parse_input_event(press)
	await t.wait_frames(3)
	t.check(folk.journal.is_open(), "[N] (open_journal) opens the journal")
	folk.journal.show_page(&"story")
	await t.wait_frames(2)
	t.check(folk.journal.find_child("StoryText", true, false) != null and folk.journal.buttons.has("Story_c6")
		and folk.journal.buttons.has("Story_lreply"), "the story page lists chapters and read letters")
	folk.journal._tab_step(1)
	t.check(folk.journal.page == &"folk" and folk.journal.find_child("Card_granny", true, false) != null, "tabs turn the pages")
	Input.parse_input_event(press)
	await t.wait_frames(3)
	t.check(not folk.journal.is_open() and not t.paused, "[N] closes it again and the game runs")

	# --- Save -----------------------------------------------------------------------------------
	var hearts_before: int = folk.get_hearts(&"granny")
	gs.from_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
	folk.apply_mods()
	t.check(folk.get_hearts(&"granny") == hearts_before and folk.is_chapter_open(6) and folk.get_requests_done(&"sarge") == 2
		and folk.get_known_reaction(&"doc", &"herb") == &"loved" and gs.get_player_max_hp() == hp_before,
		"hearts, story, favours and known likes survive a save (JSON)")

	# --- The living part (enabled_override) -------------------------------------------------------
	await t.new_game()
	main = t.root.get_node("Main")
	folk = main.get_node("Folk")
	places = main.get_node("Overworld/YSort/FolkPlaces")
	player = t.get_first_node_in_group("player")
	folk.enabled_override = 1
	t.check(folk.is_live() and not folk.is_festival_on() and not folk.is_trader_here(), "day 1: no festival, no trader")
	folk.add_points(&"granny", GameConfig.FOLK_HEART_POINTS[3])
	folk.add_points(&"truffle", GameConfig.FOLK_HEART_POINTS[3])
	folk.add_points(&"sarge", GameConfig.FOLK_HEART_POINTS[3])
	folk.add_points(&"doc", GameConfig.FOLK_HEART_POINTS[3])
	var scarves: int = gs.get_item_count(&"gift_scarf")
	var coins0: int = gs.coins
	# Dusk: Sarge reports for duty, Doc patches you up.
	player.health.take_damage(40)
	var hp_hurt: int = player.health.current_health
	tm.advance_phase()
	await t.wait_frames(4)
	t.check(is_instance_valid(folk.sarge_ally) and folk.sarge_ally.is_in_group("red_helper")
		and folk.sarge_ally.health.max_health == gs.get_folk_ally_hp(false)
		and folk.sarge_ally.get_node("CharacterLook").get_character() == &"folk_sarge", "night: Sarge (3 hearts) fights beside you, in his own colours")
	t.check(player.health.current_health == mini(player.health.max_health, hp_hurt + GameConfig.FOLK_DUSK_HEAL), "Doc's house call heals at dusk")
	await t.wait_sec(0.6)
	t.check(places.get_person(&"granny").is_indoors() and not places.get_person(&"granny").visible, "the folk are indoors at night")
	tm.advance_phase()
	await t.wait_frames(4)
	t.check(not is_instance_valid(folk.sarge_ally), "Sarge goes home at dawn")
	t.check(gs.get_item_count(&"gift_scarf") == scarves + 1 and gs.coins >= coins0 + 12 and int(folk.peek().get("daily", 0)) == 2,
		"morning post: Granny's scarf, Truffle's coins (%d %d %d)" % [gs.get_item_count(&"gift_scarf") - scarves, gs.coins - coins0, int(folk.peek().get("daily", 0))])
	t.check("complaint" in folk.get_mail() and folk.last_night == "won", "day 2: the neighbor's letter is in the mailbox; last night is remembered")
	await t.wait_sec(0.6)
	t.check(places.get_person(&"granny").visible and not places.get_person(&"granny").is_indoors(), "dawn: everyone is back outside")
	# Routine: by the afternoon they have somewhere to be.
	tm.time_left = GameConfig.DAY_LENGTH_SEC * 0.3
	t.check(places.get_person(&"doc").get_routine_spot() == catalog.get_folk(&"doc").afternoon, "afternoon: the routine names another spot")
	tm.time_left = GameConfig.DAY_LENGTH_SEC
	# Festival: day 3 = the last day of spring.
	tm.advance_phase()
	await t.wait_frames(4)
	var fest_seen := {"started": &"", "ended": -1}
	var on_start := func(season: StringName) -> void: fest_seen.started = season
	var on_end := func(_season: StringName, tier: int) -> void: fest_seen.ended = tier
	events.festival_started.connect(on_start)
	events.festival_ended.connect(on_end)
	tm.advance_phase()
	await t.wait_frames(4)
	places._sync()
	t.check(gs.day_number == 3 and gs.is_festival_day() and folk.is_festival_on() and fest_seen.started == &"spring"
		and places.prize_table.visible and places.festival_decor.visible and "festival_spring" in folk.get_mail(),
		"day 3: the Spring Festival (decor, prize table, an invitation in the mail)")
	var spot: Vector2 = places.get_person(&"button").get_routine_spot()
	t.check(spot.distance_to(GameConfig.FOLK_FESTIVAL_POS) < 160.0, "everyone heads for the festival ground")
	t.check(folk.get_festival_score() == 0 and folk.claim_festival() == 0, "nothing harvested, nothing to claim")
	var tiers: Array = GameConfig.FESTIVAL_TIERS[&"spring"]
	events.progress_made.emit(&"harvest", tiers[1])
	t.check(folk.get_festival_score() == tiers[1] and folk.get_festival_tier() == 2, "the Bloom Count counts today's harvest")
	var coins1: int = gs.coins
	places.prize_table.interact(player)
	t.check(folk.is_festival_claimed() and gs.coins == coins1 + GameConfig.FESTIVAL_PRIZE_COINS[2] and fest_seen.ended == 2
		and folk.claim_festival() == 0, "E at the prize table: silver, paid once")
	events.festival_started.disconnect(on_start)
	events.festival_ended.disconnect(on_end)
	t.check(folk.pick_line(&"chanty") == catalog.get_folk(&"chanty").lines.intro, "(a stranger still introduces himself at a festival)")
	folk.talk(&"chanty")
	t.check(folk.get_points(&"chanty") == GameConfig.FOLK_TALK_POINTS + GameConfig.FOLK_FESTIVAL_POINTS, "a chat at the festival is worth more")
	# Perry.
	gs.day_number = GameConfig.FOLK_TRADER_FROM_DAY
	places._sync()
	t.check(folk.is_trader_here() and places.trader.visible, "from day %d Perry waits by his crate" % GameConfig.FOLK_TRADER_FROM_DAY)
	gs.add_flowers(20)
	t.check(folk.get_ware_problem(&"jam") == "" and folk.buy_ware(&"jam") and gs.get_item_count(&"gift_blue_jam") == 1
		and folk.get_ware_left(&"jam") == 1, "8 flowers buy a jar of blue jam (two a day)")
	var coins2: int = gs.coins
	t.check(folk.buy_ware(&"scarf") and gs.coins == coins2 + 25, "he pays 25 coins for one of Granny's scarves")
	places.trader.interact(player)
	await t.wait_frames(3)
	t.check(folk.talk_menu.is_open() and folk.talk_menu.mode == &"trader" and folk.talk_menu.buttons.has("Ware_jam"), "E at the crate opens his wares")
	folk.talk_menu.close()
	# The Final Night with the story told: Granny joins.
	gs.day_number = GameConfig.RUN_NIGHTS
	folk._list("story").append_array([1, 2, 3, 4, 5, 6])
	tm.advance_phase()
	await t.wait_frames(4)
	t.check(gs.is_final_night(gs.day_number) and is_instance_valid(folk.final_ally)
		and folk.final_ally.health.max_health == gs.get_folk_ally_hp(true, true), "Final Night, story told: Granny joins the fight")
	t.check(not places.trader.visible or not folk.is_trader_here(), "Perry is gone by night")
	folk.enabled_override = -1
	await t.wait_frames(40)
