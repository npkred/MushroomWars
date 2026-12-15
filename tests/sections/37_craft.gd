extends RefCounted
## v0.12 CRAFT: the craft yard (two solid work stations by the house), the recipe catalog
## (every recipe sound, items listed, icons there), crafting (costs, problems, max, tiers,
## upgrades, unknown item ids of other streams), meals (one at a time, state mods, the
## clock, the chip), bandage / fertilizer / bomb / scarecrow / seed pouch / build kit,
## fishing + foraging filling the bag, the menu, and the saved state.
## No class names that use autoloads here (see smoke_test.gd).

const EMPTY := 0
const BLOOMING := 5


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var arcade: Node = t.root.get_node("Arcade")
	var medals: Node = t.root.get_node("Medals")
	var player = t.get_first_node_in_group("player")
	var craft = t.current_scene.get_node("Craft")
	var yard = t.get_first_node_in_group("craft_yard")
	var plot = t.current_scene.get_node("Overworld/Ground/RedFarmPlot")
	var raid = t.current_scene.get_node("Raid")
	var recipes = load("res://data/recipes/recipe_catalog.gd")
	var items = load("res://data/items/item_catalog.gd")
	var seen := {"progress": [], "crafted": [], "used": [], "meals": [], "booms": [], "upgrades": []}
	events.progress_made.connect(func(kind: StringName, n: int) -> void: seen.progress.append([kind, n]))
	events.recipe_crafted.connect(func(id: StringName, n: int) -> void: seen.crafted.append([id, n]))
	events.item_used.connect(func(id: StringName) -> void: seen.used.append(id))
	events.meal_changed.connect(func(id: StringName, _sec: float) -> void: seen.meals.append(id))
	events.explosion.connect(func(_p: Vector2, _r: float, team: int) -> void: seen.booms.append(team))
	events.craft_station_upgraded.connect(func(s: StringName, tier: int) -> void: seen.upgrades.append([s, tier]))

	print("  the yard")
	t.check(craft != null and craft.is_in_group("item_user") and yard != null and yard.get_parent().name == "YSort",
		"Main/Craft (group item_user) and Overworld/YSort/CraftYard are there")
	var stations: Array = t.get_nodes_in_group("workstation")
	t.check(stations.size() == 2 and yard.stations.has(&"bench") and yard.stations.has(&"pot"), "two work stations: a workbench and a cooking pot")
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	await t.physics_frame
	for st in stations:
		var at: Vector2 = st.global_position
		t.check(GameConfig.WALK_AREA.has_point(at) and at.y > 940 and at.y < 1080 and absf(at.x - 330.0) < 130.0,
			"the %s stands in the yard south of the road (%d, %d)" % [st.station, at.x, at.y])
		t.check(_solid_at(space, at + Vector2(0, -8)) and not _solid_at(space, at + Vector2(0, 30)),
			"the %s is solid and open in front" % st.station)
		t.check(st.is_in_group("interactable") and st.get_interact_prompt() != "", "the %s has an [E] prompt" % st.station)
	t.check(not gs.extras.has("craft") and not gs.extras.has("bag"), "a new game has no craft state and no bag yet")
	t.check(gs.get_craft_tier(&"bench") == 1 and gs.get_craft_tier(&"pot") == 1 and craft.get_meal() == &"" and not gs.extras.has("craft"),
		"reading tiers and the meal does not create the state")

	print("  the catalog")
	var ids := {}
	var sound := true
	for r in recipes.RECIPES:
		sound = sound and not ids.has(r.id) and recipes.STATION_NAMES.has(r.station) and int(r.tier) >= 1 \
			and int(r.tier) <= GameConfig.CRAFT_MAX_TIER and (r.has("makes") or r.has("upgrade") or r.has("special")) \
			and recipes.display_name(r) != "" and recipes.icon(r) != null
		ids[r.id] = true
		for id in r.get("makes", {}):
			if not String(id).begins_with("gear_"):
				sound = sound and items.has_item(id)
	t.check(sound and ids.size() >= 22, "%d recipes, each with a station, a tier, a result, a name and an icon" % ids.size())
	var listed := true
	for id in [&"fish", &"berry", &"herb", &"meal_stew", &"meal_pie", &"meal_tea", &"meal_feast", &"fertilizer", &"bandage", &"bomb", &"scarecrow_kit"]:
		var item: Dictionary = items.get_item(id)
		listed = listed and not item.is_empty() and ResourceLoader.exists(String(item.get("icon", ""))) and int(item.get("price", 0)) > 0
	t.check(listed, "the contract items are in the item catalog with an icon and a price")
	for gear in [&"gear_wood_shield", &"gear_ore_blade", &"gear_shell_armor", &"gear_crystal_charm"]:
		t.check(not recipes.get_recipe(gear).is_empty(), "there is a recipe for %s" % gear)
	var meals_ok := true
	for id in GameConfig.CRAFT_MEALS:
		meals_ok = meals_ok and items.get_item(id).get("kind") == &"food" and not recipes.get_recipe(id).is_empty() and gs.get_meal_sec(id) > 0.0
		for stat in GameConfig.CRAFT_MEALS[id].mods:
			meals_ok = meals_ok and (GameConfig.CRAFT_MEALS[id].mods[stat] as Array).size() == 2
	t.check(meals_ok and GameConfig.CRAFT_MEALS.size() >= 5, "every meal is a food item with a recipe, a duration and [add, mult] mods")
	t.check(recipes.item_icon(&"no_such_item") != null and recipes.display_name({"makes": {&"no_such_item": 1}}) == "no_such_item",
		"an item id the catalog does not know shows its id and the plain icon")

	print("  crafting")
	t.check(craft.get_problem(&"meal_stew") == "Missing materials" and craft.max_count(&"meal_stew") == 0 and craft.craft(&"meal_stew") == 0,
		"no materials: no stew")
	gs.add_item(&"fish", 5)
	gs.add_item(&"herb", 3)
	t.check(craft.get_problem(&"meal_stew") == "" and craft.max_count(&"meal_stew") == 2, "5 fish + 3 herbs = up to 2 stews")
	var crafted_before: int = medals.get_stat("meals_cooked")
	t.check(craft.craft(&"meal_stew", 1) == 1 and gs.get_item_count(&"meal_stew") == 1 and gs.get_item_count(&"fish") == 3
		and gs.get_item_count(&"herb") == 2, "cooking takes 2 fish + 1 herb and gives a stew")
	t.check(seen.crafted == [[&"meal_stew", 1]] and seen.progress.has([&"cook", 1]) and medals.get_stat("meals_cooked") == crafted_before + 1,
		"it reports recipe_crafted, progress 'cook' and the meals_cooked stat")
	gs.wood = 3
	gs.flowers = 4
	gs.add_item(&"fiber", 2)
	t.check(craft.get_problem(&"scarecrow_kit") == "Not enough wood", "a recipe can want wood")
	gs.wood = 12
	var made_before: int = medals.get_stat("items_crafted")
	t.check(craft.craft(&"scarecrow_kit", 5) == 1 and gs.wood == 7 and gs.flowers == 2 and gs.get_item_count(&"fiber") == 0
		and gs.get_item_count(&"scarecrow_kit") == 1, "craft max makes what the materials allow and pays wood, flowers and items")
	t.check(seen.progress.has([&"craft", 1]) and medals.get_stat("items_crafted") == made_before + 1, "progress 'craft' and the items_crafted stat")
	# Tiers and upgrades.
	gs.add_item(&"stone", 20)
	gs.add_item(&"ore", 20)
	gs.add_item(&"crystal", 5)
	gs.add_item(&"honey", 3)
	t.check(craft.get_problem(&"bomb").begins_with("Needs") and craft.craft(&"bomb") == 0, "a tier 2 recipe needs the upgraded bench")
	gs.coins = 10
	gs.wood = 60
	t.check(craft.get_problem(&"bench_tier_2") == "Not enough coins", "the upgrade costs coins")
	gs.coins = 500
	t.check(craft.craft(&"bench_tier_2") == 1 and gs.get_craft_tier(&"bench") == 2 and gs.coins == 500 - 30 and seen.upgrades == [[&"bench", 2]],
		"building the Tool Rack raises the workbench to tier 2")
	t.check(craft.get_problem(&"bench_tier_2") == "Already built" and gs.get_craft_tier(&"pot") == 1, "once only, and the pot is its own track")
	gs.add_item(&"fiber", 9)
	t.check(craft.craft(&"bomb", 2) == 2 and gs.get_item_count(&"bomb") == 2, "now the bench makes bombs")
	t.check(craft.craft(&"gear_ore_blade") == 1 and gs.get_item_count(&"gear_ore_blade") == 1, "a gear recipe puts the gear_ item in the bag (GEAR does the rest)")
	t.check(craft.craft(&"bench_tier_3") == 1 and craft.craft(&"gear_crystal_charm") == 1 and gs.get_item_count(&"gear_crystal_charm") == 1,
		"tier 3 unlocks the crystal charm")
	gs.set_arrows(1)
	t.check(craft.craft(&"arrows") == 1 and gs.get_arrows() == gs.get_arrow_capacity() and craft.get_problem(&"arrows") == "The quiver is full",
		"the arrow bundle fills the quiver")

	print("  meals")
	var hp_before: int = gs.get_player_max_hp()
	player.health.current_health = 20
	t.check(craft.can_use_item(&"meal_stew") and not craft.can_use_item(&"meal_pie") and not craft.can_use_item(&"stone"),
		"you can eat what you have; a stone is not food")
	t.check(craft.use_item(&"meal_stew") and gs.get_item_count(&"meal_stew") == 0 and craft.get_meal() == &"meal_stew", "eating takes the stew from the bag")
	t.check(arcade.has_state(&"craft_meal") and gs.get_player_max_hp() == hp_before + 25 and player.health.current_health >= 50,
		"Pond Stew: +25 max HP through a state mod, and a heal")
	t.check(seen.meals == [&"meal_stew"] and seen.progress.has([&"eat", 1]) and seen.used.has(&"meal_stew"), "meal_changed, progress 'eat', item_used")
	var left: float = craft.get_meal_left()
	await t.wait_frames(10)
	t.check(craft.get_meal_left() < left and craft.chip.visible, "the meal's clock runs and the HUD chip shows it")
	t.check(Rect2(20, 700, 300, 60).encloses(Rect2(craft.chip.position, craft.chip.size)), "the chip stays in its HUD region")
	gs.add_item(&"meal_salad", 1)
	craft.use_item(&"meal_salad")
	t.check(craft.get_meal() == &"meal_salad" and gs.get_player_max_hp() == hp_before, "one meal at a time: the salad replaces the stew")
	t.check(arcade.modify(100.0, &"move_speed") > 100.0, "the salad makes you faster")
	gs.get_extra(&"craft")["meal_left"] = 0.05
	await t.wait_frames(8)
	t.check(craft.get_meal() == &"" and not arcade.has_state(&"craft_meal") and seen.meals[seen.meals.size() - 1] == &"", "a meal wears off")
	await t.wait_frames(2)
	t.check(not craft.chip.visible, "and the chip goes")

	print("  bandage, fertilizer, bomb")
	gs.add_item(&"bandage", 2)
	player.health.current_health = player.health.max_health
	t.check(not craft.use_item(&"bandage") and gs.get_item_count(&"bandage") == 2, "no bandage at full health (nothing wasted)")
	player.health.current_health = 10
	t.check(craft.use_item(&"bandage") and player.health.current_health == 10 + GameConfig.CRAFT_BANDAGE_HEAL, "a bandage heals")
	gs.add_item(&"fertilizer", 2)
	var growth: float = gs.get_growth_multiplier()
	t.check(craft.use_item(&"fertilizer") and gs.is_fertilized() and is_equal_approx(gs.get_growth_multiplier(), growth * GameConfig.CRAFT_FERTILIZER_GROWTH),
		"fertilizer: every field grows faster today")
	t.check(not craft.use_item(&"fertilizer") and gs.get_item_count(&"fertilizer") == 1, "one dose a day")
	await t.wait_frames(2)
	t.check(craft.chip.visible, "the chip tells about the fertilizer")
	player.global_position = Vector2(-600, 1200)
	player.aim = Vector2.RIGHT
	t.check(craft.use_item(&"bomb") and gs.get_item_count(&"bomb") == 1, "a bomb leaves the bag")
	for i in 60:
		await t.physics_frame
		if not seen.booms.is_empty():
			break
	t.check(seen.booms == [GameConfig.Team.RED], "and blows up on your side's team after its flight")
	t.check(gs.get_craft_bomb_damage() >= GameConfig.CRAFT_BOMB_DAMAGE, "bomb damage comes from GameState")

	print("  scarecrow, seed pouch, build kit")
	t.check(craft.get_use_problem(&"scarecrow_kit") == "Stand next to one of your fields", "a scarecrow needs a field")
	player.global_position = plot.get_center() + Vector2(0, 70)
	for spot in plot.spots:
		spot.stage = BLOOMING
	var free_before: int = raid.count_free_spots(true)
	t.check(free_before == plot.spots.size(), "field raiders see %d blooms" % free_before)
	t.check(craft.use_item(&"scarecrow_kit") and yard.get_scarecrow_count() == 1 and yard.is_guarded(plot), "the scarecrow goes up by the field")
	t.check(raid.count_free_spots(true) == 0 and raid.count_free_spots(false) == 0, "thieves and tramplers find nothing to go for there")
	t.check(craft.get_use_problem(&"scarecrow_kit") != "", "one scarecrow per field")
	for spot in plot.spots:
		spot.stage = EMPTY
		spot._refresh_visual(false)
	gs.add_item(&"seed_pouch", 1)
	var coins: int = gs.coins
	t.check(craft.use_item(&"seed_pouch") and gs.coins == coins, "the seed pouch costs no coins")
	var planted := 0
	for spot in plot.spots:
		planted += int(spot.stage != EMPTY)
	t.check(planted == plot.spots.size() and craft.get_use_problem(&"seed_pouch") != "", "and plants every empty spot of the field")
	gs.add_item(&"build_kit", 1)
	coins = gs.coins
	var wood: int = gs.wood
	var kind: StringName = GameConfig.ARMS_PIECES.keys()[0]
	var cost: Vector2i = gs.get_arms_cost(kind)
	gs.try_spend(cost.x)
	gs.wood -= cost.y
	events.arms_piece_placed.emit(kind, Vector2(-600, 1200))
	t.check(gs.coins == coins and gs.wood == wood and gs.get_item_count(&"build_kit") == 0, "a build kit pays the next piece back and is used up")

	print("  the world fills the bag")
	var fish: int = gs.get_item_count(&"fish")
	events.fish_caught.emit(&"carp", 9, false, Vector2.ZERO)
	events.fish_caught.emit(&"boot", 1, false, Vector2.ZERO)
	t.check(gs.get_item_count(&"fish") == fish + 2, "a carp is 2 fish for the pot; a boot is none")
	events.forage_picked.emit(&"berries", Vector2.ZERO, player)
	events.forage_picked.emit(&"herbs", Vector2.ZERO, player)
	events.forage_picked.emit(&"acorns", Vector2.ZERO, player)
	t.check(gs.get_item_count(&"berry") == 2 and gs.get_item_count(&"herb") == 4, "berries and herbs from foraging land in the bag")

	print("  the menu")
	var menu = craft.menu
	t.check(menu.layer == 5 and not menu.is_open(), "the craft menu is a layer 5 menu, closed")
	stations[0].interact(player)
	await t.wait_frames(3)
	t.check(menu.is_open() and t.paused and menu.station == stations[0].station, "E at a station opens its recipes (paused)")
	menu.close()
	menu.open_station(&"pot")
	await t.wait_frames(3)
	t.check(menu.buttons.has("Recipe_meal_stew") and menu.buttons.has("Recipe_meal_feast") and not menu.buttons.has("Recipe_bomb"),
		"the pot lists the pot's recipes")
	var focus: Control = t.root.gui_get_focus_owner()
	t.check(focus != null and menu.root.is_ancestor_of(focus), "the menu takes the focus (pad)")
	menu.select(&"meal_stew")
	await t.wait_frames(2)
	var stews: int = gs.get_item_count(&"meal_stew")
	t.check(menu.buttons.has("Craft") and not menu.buttons["Craft"].disabled, "the stew can be cooked")
	menu.buttons["Craft"].pressed.emit()
	await t.wait_frames(3)
	t.check(gs.get_item_count(&"meal_stew") == stews + 1 and menu.buttons.has("Use") and menu.buttons.has("Bag_meal_stew"),
		"COOK makes one; EAT and the bag row offer it")
	menu.buttons["Bag_meal_stew"].pressed.emit()
	await t.wait_frames(3)
	t.check(craft.get_meal() == &"meal_stew" and gs.get_item_count(&"meal_stew") == stews, "eating from the menu")
	menu.select(&"meal_tea")
	await t.wait_frames(2)
	t.check(menu.buttons["Craft"].disabled, "a locked tier can't be cooked")
	menu.close()
	await t.wait_frames(2)
	t.check(not t.paused and t.root.gui_get_focus_owner() == null, "closing unpauses and lets the focus go")

	print("  saved state")
	var copy = JSON.parse_string(JSON.stringify(gs.extras))
	arcade.reset()
	gs.extras = copy
	await t.wait_frames(3)
	t.check(gs.get_craft_tier(&"bench") == 3 and craft.get_meal() == &"meal_stew" and arcade.has_state(&"craft_meal") and gs.is_fertilized()
		and arcade.has_state(&"craft_fertilizer"), "tiers, the meal and the fertilizer come back from the saved extras")
	yard.sync_scarecrows()
	t.check(yard.get_scarecrow_count() == 1 and yard.is_guarded(plot), "and so does the scarecrow")
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(tm.is_night() and yard.is_guarded(plot), "the scarecrow stands through the night")
	tm.advance_phase()
	await t.wait_frames(5)
	t.check(tm.is_day() and yard.get_scarecrow_count() == 0 and not yard.is_guarded(plot) and not gs.is_fertilized()
		and not arcade.has_state(&"craft_fertilizer"), "at the next dawn the scarecrow and the fertilizer are gone")
	await t.wait_frames(40)


func _solid_at(space: PhysicsDirectSpaceState2D, at: Vector2) -> bool:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = at
	q.collision_mask = 8
	return not space.intersect_point(q, 1).is_empty()
