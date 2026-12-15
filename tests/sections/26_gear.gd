extends RefCounted
## v0.11 GEAR: the gear catalog (24 pieces, 4 slots, 4 rarities, the four crafted ids), wearing
## a piece (state mods per slot, the bag, the worn look), upgrading (ore / crystal / coins, the
## tinkerer's price), salvage and selling, armor, loot (off in scripted runs, the override, the
## rarity weights, bosses drop rare or better, the pickup), the legendary effects, the bag
## screen (unknown ids, item_user, the buttons), the tinkerer's entry and the save round trip.


class FakeUser extends Node:
	var used: Array = []

	func can_use_item(id: StringName) -> bool:
		return id == &"bandage"

	func use_item(id: StringName) -> bool:
		used.append(id)
		return Engine.get_main_loop().root.get_node("GameState").take_item(id, 1)


func run(t) -> void:
	print("v0.11 GEAR: equipment, loot, the bag")
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var medals: Node = t.root.get_node("Medals")
	var catalog = load("res://data/gear/gear_catalog.gd")
	var items = load("res://data/items/item_catalog.gd")
	await t.new_game()
	var main: Node = t.root.get_node("Main")
	var director = main.get_node("Gear")
	var player = t.get_first_node_in_group("player")
	var bag = director.bag

	# --- Catalog -----------------------------------------------------------------------------
	var pieces: Array = catalog.PIECES
	var per_slot := {}
	var per_rarity := {}
	var sound := true
	for piece in pieces:
		per_slot[piece.slot] = int(per_slot.get(piece.slot, 0)) + 1
		per_rarity[piece.rarity] = int(per_rarity.get(piece.rarity, 0)) + 1
		var mods: Dictionary = piece.mods
		if not String(piece.id).begins_with("gear_") or piece.kind != &"gear" or not ResourceLoader.exists(String(piece.icon)) \
				or mods.size() < 1 or mods.size() > 3 or not items.has_item(piece.id) or int(piece.price) <= 0:
			sound = false
			print("    bad piece: ", piece.id)
		for stat in mods:
			if not catalog.STAT_INFO.has(stat):
				sound = false
				print("    unknown stat: ", stat)
		if (piece.rarity == &"legendary") != catalog.EFFECT_TEXT.has(piece.get("effect", &"")):
			sound = false
			print("    effect mismatch: ", piece.id)
	t.check(pieces.size() == 24 and sound, "24 gear pieces, each a bag item with an icon and 1 to 3 known stats")
	t.check(per_slot.size() == 4 and per_slot.get(&"head") == 6 and per_slot.get(&"body") == 6 and per_slot.get(&"hand") == 6
		and per_slot.get(&"charm") == 6, "six pieces per slot")
	t.check(per_rarity.size() == 4 and per_rarity.get(&"legendary") == 4, "four rarities, one legendary per slot")
	var crafted := true
	for id in [&"gear_wood_shield", &"gear_ore_blade", &"gear_shell_armor", &"gear_crystal_charm"]:
		if not catalog.is_gear(id) or id in catalog.droppable(catalog.rarity_of(id)):
			crafted = false
	t.check(crafted, "the four crafted pieces exist and never drop")

	# --- Wearing -----------------------------------------------------------------------------
	t.check(gs.get_equipped(&"head") == &"" and gs.get_gear_level(&"gear_acorn_helmet") == 0 and not gs.extras.has("gear")
		and not gs.extras.has("bag"), "a new game wears nothing and reading does not create the gear extra")
	var hp0: int = gs.get_player_max_hp()
	t.check(not director.equip(&"gear_acorn_helmet"), "you cannot wear what is not in the bag")
	gs.add_item(&"gear_acorn_helmet", 1)
	gs.add_item(&"gear_straw_hat", 1)
	t.check(director.equip(&"gear_acorn_helmet") and gs.get_equipped(&"head") == &"gear_acorn_helmet"
		and gs.get_item_count(&"gear_acorn_helmet") == 0, "wearing a piece takes it out of the bag")
	await t.wait_frames(2)
	t.check(gs.get_player_max_hp() == hp0 + 10 and player.health.max_health == hp0 + 10, "the Acorn Helmet gives +10 max health")
	var look = player.get_node_or_null("Sprite2D/GearLook")
	t.check(look != null and look.get_shown(&"head") == &"gear_acorn_helmet" and look.get_node("Head").visible
		and not look.get_node("Body").visible, "the hat shows on the player")
	var growth0: float = gs.get_growth_multiplier() if gs.has_method("get_growth_multiplier") else 1.0
	t.check(director.equip(&"gear_straw_hat") and gs.get_item_count(&"gear_acorn_helmet") == 1
		and gs.get_player_max_hp() == hp0, "a second hat swaps: the old one returns to the bag, its bonus ends")
	if gs.has_method("get_growth_multiplier"):
		t.check(gs.get_growth_multiplier() > growth0, "the Straw Hat speeds growth up")
	t.check(director.unequip(&"head") and gs.get_equipped(&"head") == &"" and gs.get_item_count(&"gear_straw_hat") == 1
		and not director.unequip(&"head"), "taking a piece off puts it back")

	# --- Upgrading, salvage, selling ---------------------------------------------------------
	director.equip(&"gear_acorn_helmet")
	gs.coins = 0
	var cost: Dictionary = gs.get_gear_upgrade_cost(&"gear_acorn_helmet")
	t.check(cost.ore == GameConfig.GEAR_UPGRADE_ORE[0] and cost.coins == GameConfig.GEAR_UPGRADE_COINS[0]
		and director.get_upgrade_problem(&"gear_acorn_helmet") == "Not enough ore" and not director.upgrade(&"gear_acorn_helmet"),
		"an upgrade needs ore")
	gs.add_item(&"ore", 20)
	t.check(director.get_upgrade_problem(&"gear_acorn_helmet") == "Not enough coins", "... and coins")
	gs.coins = 1000
	t.check(gs.get_gear_upgrade_cost(&"gear_acorn_helmet", true).coins == roundi(cost.coins * GameConfig.GEAR_TINKER_DISCOUNT)
		and gs.get_gear_upgrade_cost(&"gear_spore_crown").coins > cost.coins, "the tinkerer is cheaper, better pieces cost more")
	t.check(director.upgrade(&"gear_acorn_helmet") and gs.get_gear_level(&"gear_acorn_helmet") == 1
		and gs.get_item_count(&"ore") == 20 - int(cost.ore) and gs.coins == 1000 - int(cost.coins), "the upgrade is paid")
	t.check(gs.get_player_max_hp() == hp0 + roundi(10 * (1.0 + GameConfig.GEAR_LEVEL_BONUS)), "+1 makes the bonus bigger")
	t.check(director.get_upgrade_problem(&"gear_acorn_helmet") == "Not enough crystal", "level 2 wants a crystal")
	gs.add_item(&"crystal", 10)
	t.check(director.upgrade(&"gear_acorn_helmet") and director.upgrade(&"gear_acorn_helmet")
		and gs.get_gear_level(&"gear_acorn_helmet") == GameConfig.GEAR_MAX_LEVEL
		and gs.get_gear_upgrade_cost(&"gear_acorn_helmet").is_empty() and not director.upgrade(&"gear_acorn_helmet"),
		"+3 is the top")
	var ore_before: int = gs.get_item_count(&"ore")
	t.check(not director.salvage(&"gear_acorn_helmet"), "a worn piece cannot be salvaged")
	t.check(director.salvage(&"gear_straw_hat") and gs.get_item_count(&"gear_straw_hat") == 0
		and gs.get_item_count(&"ore") == ore_before + GameConfig.GEAR_SALVAGE_ORE[0], "salvage turns a piece into ore")
	gs.add_item(&"gear_miner_lamp", 2)
	var coins_before: int = gs.coins
	var half: int = gs.get_item_sell_price(&"gear_miner_lamp")
	t.check(half == roundi(35 * GameConfig.BAG_SELL_FACTOR) and gs.get_item_sell_price(&"gear_miner_lamp", true) == 35
		and not director.is_at_shop(), "half price in the field, full price in the shop")
	t.check(director.sell(&"gear_miner_lamp", 5) == half * 2 and gs.coins == coins_before + half * 2
		and gs.get_item_count(&"gear_miner_lamp") == 0, "selling pays and never sells more than you have")

	# --- Armor -------------------------------------------------------------------------------
	gs.add_item(&"gear_shell_armor", 1)
	director.equip(&"gear_shell_armor")
	await t.wait_frames(2)
	t.check(is_equal_approx(gs.get_gear_armor(), 0.15), "Shell Armor = 15% armor")
	player.health.heal_full()
	var full: int = player.health.current_health
	player.take_damage(20, null)
	t.check(player.health.current_health == full - (20 - roundi(20 * 0.15)), "armor gives part of a hit back")
	player.health.heal_full()

	# --- Loot --------------------------------------------------------------------------------
	t.check(gs.get_gear_drop_chance(&"boss") == 0.0, "no gear drops in scripted runs")
	events.enemy_knocked_out.emit(null, Vector2(500, 700), &"boss")
	t.check(t.get_nodes_in_group("gear_pickup").is_empty(), "... so a boss KO leaves nothing")
	t.check(director.roll_rarity(0, 0.0) == &"common" and director.roll_rarity(0, 0.9999) == &"legendary"
		and director.roll_rarity(1, 0.0) == &"rare", "the rarity roll (bosses start at rare)")
	var w1: Array = gs.get_gear_rarity_weights(1)
	var w12: Array = gs.get_gear_rarity_weights(12)
	t.check(w12[0] < w1[0] and w12[3] > w1[3], "later nights drop better gear")
	director.drop_chance_override = 1.0
	var found_before: int = medals.get_stat("gear_found")
	var rare_before: int = medals.get_stat("rare_gear_found")
	var seen := {"drop": &"", "pick": &""}
	var on_drop := func(id: StringName, _pos: Vector2, _rarity: StringName) -> void: seen.drop = id
	var on_pick := func(id: StringName, _rarity: StringName) -> void: seen.pick = id
	events.gear_dropped.connect(on_drop)
	events.gear_picked_up.connect(on_pick)
	var all_rare := true
	for i in 12:
		events.enemy_knocked_out.emit(null, Vector2(500 + i * 10, 700), &"boss")
		if catalog.rarity_index(seen.drop) < GameConfig.GEAR_BOSS_MIN_RARITY:
			all_rare = false
	var pickups: Array = t.get_nodes_in_group("gear_pickup")
	t.check(pickups.size() == 12 and all_rare and catalog.is_gear(seen.drop), "with the override every boss KO drops a rare or better piece")
	var first = pickups[0]
	var first_id: StringName = first.id
	var had: int = gs.get_item_count(first_id)
	first.collect_now()
	t.check(seen.pick == first_id and gs.get_item_count(first_id) == had + 1 and medals.get_stat("gear_found") == found_before + 1
		and medals.get_stat("rare_gear_found") == rare_before + 1, "picking it up puts it in the bag (and counts for the medals)")
	for p in pickups:
		p.collect_now()
	await t.wait_frames(2)
	events.sfx_cue.emit(&"crate_open", Vector2(600, 700))
	var from_crate: Array = t.get_nodes_in_group("gear_pickup")
	t.check(from_crate.size() == 1, "an opened crate can drop a piece")
	# Near the player a pickup flies to him by itself.
	from_crate[0].global_position = player.global_position + Vector2(30, 0)
	await t.wait_sec(1.2)
	t.check(t.get_nodes_in_group("gear_pickup").is_empty(), "walking close collects it")
	director.drop_chance_override = -1.0
	events.gear_dropped.disconnect(on_drop)
	events.gear_picked_up.disconnect(on_pick)

	# --- The bag screen ----------------------------------------------------------------------
	for id in gs.get_items().keys():
		if String(id).begins_with("gear_"):
			gs.take_item(StringName(id), gs.get_item_count(StringName(id)))
	gs.add_item(&"gear_lucky_pebble", 1)
	gs.add_item(&"mystery_thing", 3)
	gs.add_item(&"bandage", 2)
	var key := InputEventAction.new()
	key.action = &"open_bag"
	key.pressed = true
	Input.parse_input_event(key)
	await t.wait_frames(3)
	t.check(bag.is_open() and t.paused and bag.layer == 5, "I opens the bag (a menu on layer 5)")
	t.check(bag.buttons.has("Item_gear_lucky_pebble") and bag.buttons.has("Item_mystery_thing") and bag.buttons.has("Item_ore")
		and bag.buttons.has("Slot_head") and bag.buttons.has("Slot_charm"), "the grid shows every item, the four slots too")
	t.check(bag.selected == &"gear_lucky_pebble" and bag.buttons.has("Wear") and bag.buttons.has("Upgrade")
		and bag.buttons.has("Salvage") and bag.buttons.has("Sell"), "gear comes first, with WEAR / UPGRADE / SALVAGE / SELL")
	bag.buttons["Item_mystery_thing"].pressed.emit()
	await t.wait_frames(2)
	t.check(bag.detail_lines.size() > 0 and bag.detail_lines[0] == "mystery_thing" and not bag.buttons.has("Sell")
		and not bag.buttons.has("Use"), "an id nobody listed shows by its id")
	bag.buttons["Item_bandage"].pressed.emit()
	await t.wait_frames(2)
	t.check(not bag.buttons.has("Use"), "no USE button while nobody can use the item")
	var user := FakeUser.new()
	user.add_to_group("item_user")
	main.add_child(user)
	bag._refresh()
	await t.wait_frames(2)
	t.check(bag.buttons.has("Use"), "group item_user decides what can be used")
	bag.buttons["Use"].pressed.emit()
	await t.wait_frames(2)
	t.check(user.used == [&"bandage"] and gs.get_item_count(&"bandage") == 1, "USE calls use_item()")
	user.queue_free()
	bag.buttons["Item_gear_lucky_pebble"].pressed.emit()
	await t.wait_frames(2)
	bag.buttons["Wear"].pressed.emit()
	await t.wait_frames(3)
	t.check(gs.get_equipped(&"charm") == &"gear_lucky_pebble" and bag.selected_worn and bag.buttons.has("TakeOff")
		and not bag.buttons.has("Item_gear_lucky_pebble") and not bag.buttons["Slot_charm"].disabled, "WEAR moves it to its slot")
	bag.buttons["TakeOff"].pressed.emit()
	await t.wait_frames(3)
	t.check(gs.get_equipped(&"charm") == &"" and bag.buttons.has("Item_gear_lucky_pebble"), "TAKE OFF moves it back")
	var release := InputEventAction.new()
	release.action = &"open_bag"
	release.pressed = false
	Input.parse_input_event(release)
	await t.wait_frames(2)
	Input.parse_input_event(key)
	await t.wait_frames(3)
	t.check(not bag.is_open() and not t.paused, "I closes it again")
	Input.parse_input_event(release)
	await t.wait_frames(2)

	# The tinkerer's entry (one button on TOWN's tinker page).
	var town = main.get_node_or_null("Overworld/YSort/TownArea")
	if town and town.get("board"):
		town.board.open_page(&"tinker")
		await t.wait_frames(3)
		t.check(town.board.buttons.has("Forge"), "the tinkerer offers to upgrade gear")
		town.board.buttons["Forge"].pressed.emit()
		await t.wait_frames(3)
		t.check(bag.is_open() and bag.forge and not town.board.is_open(), "... which opens the bag as his forge")
		bag.close()
		await t.wait_frames(2)
	t.check(not t.paused, "closing the menus unpauses")

	# --- Save round trip ---------------------------------------------------------------------
	gs.take_item(&"mystery_thing", 3)
	var hp_worn: int = gs.get_player_max_hp()
	gs.from_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
	director.apply()
	t.check(gs.get_equipped(&"head") == &"gear_acorn_helmet" and gs.get_equipped(&"body") == &"gear_shell_armor"
		and gs.get_gear_level(&"gear_acorn_helmet") == GameConfig.GEAR_MAX_LEVEL and gs.get_player_max_hp() == hp_worn,
		"worn pieces and their levels survive a save")

	# --- Legendary effects -------------------------------------------------------------------
	gs.add_item(&"gear_spore_crown", 1)
	gs.add_item(&"gear_lucky_clover", 1)
	gs.add_item(&"gear_moonfang", 1)
	director.equip(&"gear_spore_crown")
	director.equip(&"gear_lucky_clover")
	await t.wait_frames(2)
	player.health.heal_full()
	player.health.take_damage(30)
	var hp_hurt: int = player.health.current_health
	coins_before = gs.coins
	events.enemy_knocked_out.emit(null, Vector2(500, 700), &"raider")
	t.check(player.health.current_health == hp_hurt + GameConfig.GEAR_CROWN_HEAL, "the Sporeking Crown heals on a knock-out")
	t.check(gs.coins == coins_before + GameConfig.GEAR_CLOVER_COINS, "the Lucky Clover pays on a knock-out")
	var dmg_bare: int = gs.get_player_damage()
	director.equip(&"gear_moonfang")
	var dmg_day: int = gs.get_player_damage()
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(dmg_day >= dmg_bare and gs.get_player_damage() > dmg_day, "Moonfang hits harder at night")
	for slot in GameConfig.GEAR_SLOTS:
		director.unequip(slot)
	await t.wait_frames(2)
	t.check(gs.get_player_max_hp() == hp0 and gs.get_gear_armor() == 0.0 and gs.get_player_damage() == dmg_bare,
		"with everything off the numbers are the old ones")
	await t.wait_frames(40)
