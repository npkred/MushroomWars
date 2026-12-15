extends RefCounted
## v0.10 [HOME]: furniture with fixed spots (buy = it stands in your house, sell = it is
## gone), comfort -> max health and chest size, the flower chest, the save round trip, and
## the two menus (focus on open, released on close, pad-style navigation).


func run(t) -> void:
	var gs: Node = t.root.get_node("GameState")
	var events: Node = t.root.get_node("Events")
	var arcade: Node = t.root.get_node("Arcade")
	var medals: Node = t.root.get_node("Medals")
	var controls: Node = t.root.get_node("Controls")
	var catalog = load("res://data/furniture/furniture_catalog.gd")
	var layout = load("res://scenes/home/home_layout.gd")
	await t.new_game()
	var main: Node = t.current_scene
	var player: Node = t.get_first_node_in_group("player")
	var red_room: Node = main.get_node("Overworld/YSort/RedHouseInterior")
	var home: Node = red_room.get_node("Home")

	# --- The catalog and the fresh room --------------------------------------------------------
	var ids: Array = catalog.get_ids(false)
	t.check(ids.size() >= 8 and ids.size() <= 12, "the catalog sells 8 to 12 pieces (%d)" % ids.size())
	var art_ok := true
	for piece in catalog.all():
		art_ok = art_ok and catalog.get_texture(piece) != null
	t.check(art_ok, "every piece has its picture")
	var spot_problems: PackedStringArray = layout.check_catalog()
	t.check(spot_problems.is_empty(), "all fixed spots fit in the room together %s" % [spot_problems])
	t.check(home.is_in_group("home_room") and home.get_piece_node(&"rug_braided") != null
		and home.get_piece_node(&"plant_pot") != null and home.get_piece_node(&"clock") != null,
		"the pieces that come with the house stand in the fresh room")
	t.check(home.get_piece_node(&"armchair") == null and not gs.owns_furniture(&"armchair") and gs.owns_furniture(&"clock"),
		"nothing from the catalog is owned at the start (the starters are)")
	var base_hp: int = gs.get_player_max_hp()
	var base_cap: int = gs.get_chest_capacity()
	t.check(gs.get_home_comfort() == 0 and base_cap == GameConfig.HOME_CHEST_BASE_CAPACITY and gs.get_comfort_max_hp() == 0,
		"no comfort yet: plain max health, the chest holds its base size")

	# --- Buying --------------------------------------------------------------------------------
	var chair: Dictionary = catalog.get_piece(&"armchair")
	gs.coins = 0
	gs.wood = 0
	t.check(gs.get_furniture_problem(&"armchair") == "Not enough coins" and not gs.buy_furniture(&"armchair"),
		"no coins, no armchair")
	gs.coins = 500
	t.check(gs.get_furniture_problem(&"armchair") == "Not enough wood", "pieces that cost wood need the wood")
	t.check(gs.get_furniture_problem(&"no_such_piece") != "", "unknown pieces can't be bought")
	gs.wood = 50
	var seen := {"bought": &"", "changed": 0}
	var on_bought := func(id: StringName) -> void: seen.bought = id
	var on_changed := func() -> void: seen.changed += 1
	events.furniture_bought.connect(on_bought)
	events.home_changed.connect(on_changed)
	var stat_before: int = medals.get_stat("furniture_bought")
	t.check(gs.buy_furniture(&"armchair") and gs.coins == 500 - chair.cost.x and gs.wood == 50 - chair.cost.y,
		"buying takes the coins and the wood")
	t.check(seen.bought == &"armchair" and seen.changed >= 1 and medals.get_stat("furniture_bought") == stat_before + 1,
		"buying says so (furniture_bought, home_changed, the medal counter)")
	var node = home.get_piece_node(&"armchair")
	t.check(node != null and node.position.is_equal_approx(layout.get_anchor(chair)) and node.body != null
		and node.body.collision_layer == 8, "the armchair stands on its spot, solid like the bed")
	t.check(gs.get_furniture_problem(&"armchair") == "You already have one", "one of each")
	var hp_gain: int = int(chair.comfort) * GameConfig.HOME_COMFORT_HP_PER_POINT
	t.check(gs.get_home_comfort() == int(chair.comfort) and gs.get_player_max_hp() == base_hp + hp_gain
		and player.health.max_health == base_hp + hp_gain, "comfort gives max health (the player has it at once)")
	t.check(gs.get_chest_capacity() == roundi(arcade.modify(GameConfig.HOME_CHEST_BASE_CAPACITY
		+ int(chair.comfort) * GameConfig.HOME_CHEST_CAPACITY_PER_COMFORT, &"chest_capacity")) and gs.get_chest_capacity() > base_cap,
		"comfort makes the chest bigger (through Arcade.modify chest_capacity)")
	# Somebody standing on a spot steps aside when the piece arrives.
	var lamp: Dictionary = catalog.get_piece(&"floor_lamp")
	player.enter_area(red_room, red_room.get_entry_position())
	player.global_position = home.to_global(layout.get_anchor(lamp) + Vector2(0, -10))
	gs.buy_furniture(&"floor_lamp")
	var lamp_node = home.get_piece_node(&"floor_lamp")
	t.check(lamp_node != null and lamp_node.glow != null
		and not layout.body_rect(lamp).grow(11.0).has_point(home.to_local(player.global_position)),
		"the lamp glows, and you step aside when it lands where you stand")

	# --- The chest -----------------------------------------------------------------------------
	var cap: int = gs.get_chest_capacity()
	gs.flowers = cap + 20
	var stored_before: int = medals.get_stat("chest_flowers_stored")
	t.check(gs.store_flowers(100000) == cap and gs.get_chest_flowers() == cap and gs.flowers == 20
		and medals.get_stat("chest_flowers_stored") == stored_before + cap, "the chest takes flowers up to its size")
	t.check(gs.store_flowers(5) == 0 and gs.flowers == 20, "a full chest takes no more")
	t.check(gs.take_flowers(10) == 10 and gs.flowers == 30 and gs.get_chest_flowers() == cap - 10, "take some out again")
	var chest: Node = home.get_node("FlowerChest")
	t.check(chest.sprite.texture.resource_path.contains("open") and chest.get_interact_prompt().contains(str(cap - 10)),
		"the chest stands open while it holds flowers and its prompt counts them")

	# --- Save round trip, new game ---------------------------------------------------------------
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	gs.reset()
	home.sync()
	t.check(home.get_piece_node(&"armchair") == null and gs.get_home_comfort() == 0 and gs.get_chest_flowers() == 0
		and home.get_piece_node(&"clock") != null, "a new game: bought furniture and stored flowers are gone, starters stay")
	gs.from_save_dict(saved)
	events.game_loaded.emit()
	t.check(home.get_piece_node(&"armchair") != null and home.get_piece_node(&"floor_lamp") != null
		and gs.get_home_comfort() == int(chair.comfort) + int(lamp.comfort) and gs.get_chest_flowers() == cap - 10,
		"furniture and chest flowers survive a save (through JSON)")

	# --- Selling ---------------------------------------------------------------------------------
	var refund: Vector2i = gs.get_furniture_sell_price(&"armchair")
	var coins_before: int = gs.coins
	var wood_before: int = gs.wood
	t.check(refund == Vector2i(floori(chair.cost.x * GameConfig.HOME_SELL_REFUND), floori(chair.cost.y * GameConfig.HOME_SELL_REFUND))
		and gs.sell_furniture(&"armchair") and gs.coins == coins_before + refund.x and gs.wood == wood_before + refund.y,
		"selling pays part of the price back")
	t.check(home.get_piece_node(&"armchair") == null and gs.get_home_comfort() == int(lamp.comfort)
		and player.health.max_health == base_hp + int(lamp.comfort) * GameConfig.HOME_COMFORT_HP_PER_POINT,
		"a sold piece leaves the room and takes its comfort along")
	t.check(not gs.sell_furniture(&"armchair") and not gs.sell_furniture(&"clock"), "can't sell what you don't have, or a starter")
	t.check(gs.get_chest_flowers() > gs.get_chest_capacity() - 100 and gs.take_flowers(100000) == cap - 10,
		"flowers stay in the chest when it shrinks")
	events.furniture_bought.disconnect(on_bought)
	events.home_changed.disconnect(on_changed)

	# --- The catalog menu -------------------------------------------------------------------------
	gs.coins = 500
	gs.wood = 50
	var table: Node = home.get_node("CatalogTable")
	t.check(table.get_interact_prompt().contains("catalog"), "the table offers the catalog")
	var tutorial: Node = t.get_first_node_in_group("tutorial")
	if tutorial:
		tutorial.active = true
		table.interact(player)
		chest.interact(player)
		t.check(not home.is_usable() and home.catalog_menu == null and home.chest_menu == null and table.get_interact_prompt() == "",
			"catalog and chest stay shut while the tutorial runs")
		tutorial.active = false
	table.interact(player)
	await t.wait_frames(3)
	var menu: Node = home.catalog_menu
	var focus: Control = t.root.gui_get_focus_owner()
	t.check(menu != null and menu.is_open() and t.paused and menu.cards.size() == ids.size(),
		"[E] at the table opens the catalog (one card per piece) and pauses the game")
	t.check(focus != null and menu.root.is_ancestor_of(focus), "the catalog focuses a card when it opens")
	controls.send_action(&"ui_right")
	await t.wait_frames(3)
	var moved: Control = t.root.gui_get_focus_owner()
	t.check(moved != null and moved != focus and menu.root.is_ancestor_of(moved), "pad / arrows move from card to card")
	var pouf_card = menu.get_card(&"pouf")
	pouf_card.pressed.emit()
	t.check(gs.owns_furniture(&"pouf") and home.get_piece_node(&"pouf") != null and pouf_card.get_state() == &"owned",
		"pressing a card buys the piece: it stands in the room")
	pouf_card.pressed.emit()
	t.check(gs.owns_furniture(&"pouf") and String(pouf_card.spec.get("button", "")).begins_with("SELL"),
		"pressing an owned card asks first")
	pouf_card.pressed.emit()
	t.check(not gs.owns_furniture(&"pouf") and home.get_piece_node(&"pouf") == null and pouf_card.get_state() == &"buy",
		"pressing again sells it")
	gs.coins = 0
	menu.get_card(&"stove").pressed.emit()
	t.check(not gs.owns_furniture(&"stove"), "a card you can't afford does nothing")
	controls.send_action(&"ui_cancel")
	await t.wait_frames(3)
	t.check(not menu.is_open() and not t.paused and t.root.gui_get_focus_owner() == null,
		"B / Esc closes the catalog, unpauses and drops the focus")

	# --- The chest menu -----------------------------------------------------------------------------
	gs.flowers = 12
	chest.interact(player)
	await t.wait_frames(3)
	var chest_menu: Node = home.chest_menu
	focus = t.root.gui_get_focus_owner()
	t.check(chest_menu != null and chest_menu.is_open() and t.paused and focus == chest_menu.store_all_button,
		"[E] at the chest opens its menu on STORE ALL")
	controls.send_action(&"ui_accept")
	await t.wait_frames(3)
	t.check(gs.flowers == 0 and gs.get_chest_flowers() == 12 and chest_menu.chest_label.text.begins_with("12 "),
		"accept on STORE ALL stores the bag")
	chest_menu.take_some_button.pressed.emit()
	t.check(gs.flowers == GameConfig.HOME_CHEST_STEP and gs.get_chest_flowers() == 12 - GameConfig.HOME_CHEST_STEP, "TAKE 10 takes ten")
	chest_menu.take_all_button.pressed.emit()
	chest_menu.take_all_button.pressed.emit()
	t.check(gs.flowers == 12 and gs.get_chest_flowers() == 0, "TAKE ALL empties the chest (and again does nothing)")
	controls.send_action(&"ui_cancel")
	await t.wait_frames(3)
	t.check(not chest_menu.is_open() and not t.paused and t.root.gui_get_focus_owner() == null,
		"closing the chest menu unpauses and drops the focus")
	t.check(chest.sprite.texture.resource_path.contains("closed"), "the empty chest is shut")
