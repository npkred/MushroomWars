extends RefCounted
## v0.12 RANCH: the pen in the west meadow (bought at the sign, solid rails with an open
## gate, Nav told), animals (buying, capacity, prices that grow), mood and what moves it
## (trough, petting, treats, weather + shed), the morning (products by mood, bees and
## blooms, breeds, babies), collecting (bag items, progress kinds, medal stats), selling,
## the rustler and the one rule that stops him, the menu, the items and the upgrades.
## No class names that use autoloads here (see smoke_test.gd).

const PRODUCTS: Array[StringName] = [&"honey", &"snail_silk", &"beetle_milk", &"ladybug_egg"]
const UPGRADES: Array[StringName] = [&"ranch_pen", &"ranch_fence", &"ranch_feeder", &"ranch_breeds"]


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var medals: Node = t.root.get_node("Medals")
	var arcade: Node = t.root.get_node("Arcade")
	var player = t.get_first_node_in_group("player")
	var area = t.get_first_node_in_group("ranch_area")
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var center: Vector2 = GameConfig.RANCH_PEN_CENTER
	var half: Vector2 = GameConfig.RANCH_PEN_HALF

	var progress: Dictionary = {}
	var on_progress := func(kind: StringName, amount: int) -> void: progress[kind] = int(progress.get(kind, 0)) + amount
	events.progress_made.connect(on_progress)
	var collected: Array = []
	var on_collected := func(item: StringName, amount: int, _pos: Vector2) -> void: collected.append([item, amount])
	events.ranch_product_collected.connect(on_collected)
	var rustled: Array = []
	var on_rustled := func(kind: StringName, saved: bool) -> void: rustled.append([kind, saved])
	events.ranch_animal_rustled.connect(on_rustled)
	var warned := [0]
	var on_warned := func(_night: int) -> void: warned[0] += 1
	events.ranch_rustler_warned.connect(on_warned)
	var nav := [0]
	var on_nav := func() -> void: nav[0] += 1
	events.nav_changed.connect(on_nav)

	print("  a new game")
	t.check(area != null and area.get_parent().name == "YSort" and area.name == "Ranch", "the ranch lives in Overworld/YSort/Ranch")
	t.check(not gs.has_ranch_pen() and gs.get_ranch_animals().is_empty() and gs.get_ranch_feed() == 0 and gs.get_ranch_capacity() == GameConfig.RANCH_CAPACITY
		and not gs.is_ranch_guarded() and gs.get_ranch_product_count() == 0, "no pen, no animals, an empty trough")
	t.check(not gs.extras.has("ranch") and not gs.extras.has("bag"), "reading the ranch does not create saved state")
	t.check(area.pen == null and area.animals.is_empty(), "nothing is fenced in yet")
	t.check(GameConfig.WALK_AREA.has_point(center) and center.x > -1400 and center.x < -250 and center.y > 960
		and GameConfig.WALK_AREA.encloses(area.get_pen_rect().grow(40)), "the pen spot is in the west meadow, inside the walk area")
	await t.physics_frame
	var blocked := 0
	for p: Vector2 in [center, center + Vector2(-half.x, 0), center + Vector2(half.x, 0), center + Vector2(0, half.y + 20), center + Vector2(0, -half.y)]:
		if _solid_at(space, p):
			blocked += 1
	t.check(blocked == 0, "nothing solid stands where the pen goes")
	for id in PRODUCTS:
		var item: Dictionary = ItemCatalog.get_item(id)
		t.check(item.get("kind") == &"product" and int(item.get("price", 0)) == int(GameConfig.RANCH_PRODUCT_PRICES[id])
			and ResourceLoader.exists(String(item.get("icon", ""))), "item %s: a product with a price and an icon" % id)
	for id in UPGRADES:
		t.check(UpgradeCatalog.get_by_id(id) != null, "shop upgrade %s exists" % id)
	for kind: StringName in GameConfig.RANCH_KINDS:
		t.check(PRODUCTS.has(GameConfig.RANCH_KINDS[kind].product) and RanchCatalog.LOOKS.has(kind) and RanchCatalog.icon(kind) != null,
			"animal kind %s has a product and a look" % kind)

	print("  the sign and the pen")
	var sign_post = area.sign_post
	t.check(sign_post.is_in_group("interactable") and sign_post.get_interact_prompt() == "[E] Animal pen for sale", "the sign offers the pen")
	gs.coins = 0
	t.check(gs.get_ranch_pen_problem() == "Not enough coins" and not gs.build_ranch_pen(), "no coins, no pen")
	gs.coins = 1000
	gs.wood = 0
	t.check(gs.get_ranch_pen_problem() == "Not enough wood", "it also costs wood")
	gs.wood = 50
	sign_post.interact(player)
	await t.wait_frames(2)
	t.check(area.menu.is_open() and area.menu.buttons.has("BuildPen") and t.paused, "E at the sign opens the ranch menu with BUILD THE PEN")
	nav[0] = 0
	(area.menu.buttons["BuildPen"] as Button).pressed.emit()
	await t.wait_frames(3)
	t.check(gs.has_ranch_pen() and gs.coins == 1000 - GameConfig.RANCH_PEN_COST.x and gs.wood == 50 - GameConfig.RANCH_PEN_COST.y, "the pen is bought for coins and wood")
	t.check(area.pen != null and area.pen.has_node("FenceBack") and area.pen.has_node("FenceFront") and area.trough != null, "the fence and the trough stand")
	t.check(nav[0] >= 1, "the new fence tells Nav (Events.nav_changed)")
	t.check(area.menu.buttons.has("BuySnail") and area.menu.buttons.has("Fill") and area.menu.buttons.has("Watch") and not area.menu.buttons.has("BuildPen"),
		"the menu now sells animals")
	area.menu.close()
	t.check(not t.paused and sign_post.get_interact_prompt() == "[E] Ranch", "closing it unpauses; the sign says Ranch")
	await t.physics_frame
	await t.physics_frame
	t.check(_solid_at(space, center + Vector2(0, -half.y - 4)) and _solid_at(space, center + Vector2(-half.x, 0)) and _solid_at(space, center + Vector2(half.x, 10))
		and _solid_at(space, center + Vector2(-half.x + 30, half.y - 4)) and _solid_at(space, center + Vector2(half.x - 30, half.y - 4)), "the rails are solid")
	t.check(not _solid_at(space, center + Vector2(0, half.y - 4)) and not _solid_at(space, center) and not _solid_at(space, area.get_gate_position()),
		"the gate is open and the inside is free")
	var nav_node: Node = t.root.get_node("Nav")
	await t.physics_frame
	t.check(nav_node.has_method("next_point_for"), "Nav is there")
	var hidden_ok := true
	for prop in area.get_parent().get_node("Props").get_children():
		if prop is Node2D and prop.visible and area.get_pen_rect().has_point(prop.global_position) and prop.find_children("*", "StaticBody2D", true, false).is_empty():
			hidden_ok = false
	t.check(hidden_ok, "decor props inside the fence are hidden")

	print("  animals")
	gs.coins = 0
	t.check(gs.get_ranch_buy_problem(&"snail") == "Not enough coins" and gs.buy_ranch_animal(&"snail").is_empty(), "animals cost coins")
	t.check(gs.get_ranch_buy_problem(&"dragon") == "Unknown animal", "unknown kinds are refused")
	gs.coins = 5000
	var owned0: int = medals.get_stat("animals_owned")
	var cost0: int = gs.get_ranch_animal_cost(&"snail")
	var snail: Dictionary = gs.buy_ranch_animal(&"snail")
	await t.wait_frames(2)
	t.check(not snail.is_empty() and gs.coins == 5000 - cost0 and cost0 == int(GameConfig.RANCH_KINDS[&"snail"].cost), "a snail is bought at its price")
	t.check(String(snail.name) != "" and int(snail.mood) == GameConfig.RANCH_MOOD_START and medals.get_stat("animals_owned") == owned0 + 1,
		"it has a name, a starting mood, and counts for Medals animals_owned")
	t.check(gs.get_ranch_animal_cost(&"snail") > cost0 and gs.get_ranch_animal_cost(&"bee") == int(GameConfig.RANCH_KINDS[&"bee"].cost), "the next snail is dearer, other kinds are not")
	var snail_node = area.get_animal(int(snail.id))
	t.check(snail_node != null and snail_node.is_in_group("interactable") and area.get_pen_rect().has_point(snail_node.global_position), "the snail walks in the pen")
	var name0 := String(snail.name)
	t.check(gs.rename_ranch_animal(int(snail.id)) != name0 and String(gs.get_ranch_animal(int(snail.id)).name) != name0, "RENAME gives it the next name")
	var bee: Dictionary = gs.buy_ranch_animal(&"bee")
	var beetle: Dictionary = gs.buy_ranch_animal(&"beetle")
	await t.wait_frames(2)
	t.check(gs.get_ranch_animals().size() == 3 and area.animals.size() == 3 and area.get_animal(int(bee.id)).is_hive(), "a hive and a dairy beetle move in")
	t.check(gs.get_ranch_buy_problem(&"ladybug") == "The pen is full", "the pen holds %d animals" % GameConfig.RANCH_CAPACITY)
	gs.upgrade_levels[&"ranch_pen"] = 1
	events.upgrade_purchased.emit(&"ranch_pen", 1)
	await t.wait_frames(2)
	t.check(gs.get_ranch_capacity() == GameConfig.RANCH_CAPACITY + 2 and gs.has_ranch_shelter() and area.pen.has_node("Shed"), "Bigger Pen: +2 room and a shed")
	arcade.set_state_mods(&"test_ranch", {&"ranch_capacity": [1.0, 1.0]})
	t.check(gs.get_ranch_capacity() == GameConfig.RANCH_CAPACITY + 3, "state mods can add room (ranch_capacity)")
	arcade.set_state_mods(&"test_ranch", {})

	print("  mood: petting, treats, the trough")
	player.global_position = snail_node.global_position + Vector2(0, 14)
	t.check(snail_node.get_action() == &"pet" and snail_node.get_interact_prompt().begins_with("[E] Pet "), "by day E pets an animal")
	var mood0 := int(snail.mood)
	progress.clear()
	snail_node.interact(player)
	t.check(int(snail.mood) == mood0 + GameConfig.RANCH_MOOD_PET and bool(snail.petted) and int(progress.get(&"pet", 0)) == 1, "petting cheers it up (progress kind pet)")
	t.check(not gs.pet_ranch_animal(int(snail.id)), "only once a day")
	gs.flowers = 0
	t.check(snail_node.get_action() == &"" and gs.get_ranch_treat_source(int(snail.id)) == &"", "nothing to give: no treat")
	gs.flowers = 10
	t.check(gs.get_ranch_treat_source(int(snail.id)) == &"flowers" and snail_node.get_action() == &"treat", "without its favourite it takes flowers")
	gs.add_item(&"fiber", 2)
	t.check(gs.get_ranch_treat_source(int(snail.id)) == &"fiber", "a snail's favourite is fiber")
	mood0 = int(snail.mood)
	snail_node.interact(player)
	t.check(int(snail.mood) == mood0 + GameConfig.RANCH_MOOD_TREAT and gs.get_item_count(&"fiber") == 1 and gs.flowers == 10 and bool(snail.treated),
		"the favourite treat: +%d mood for 1 fiber" % GameConfig.RANCH_MOOD_TREAT)
	t.check(gs.treat_ranch_animal(int(snail.id)) == 0, "one treat a day")
	mood0 = int(beetle.mood)
	t.check(gs.treat_ranch_animal(int(beetle.id)) == GameConfig.RANCH_MOOD_SNACK and gs.flowers == 10 - GameConfig.RANCH_SNACK_FLOWERS
		and int(beetle.mood) == mood0 + GameConfig.RANCH_MOOD_SNACK, "flowers are a smaller snack for a beetle")
	t.check(gs.treat_ranch_animal(int(bee.id)) == GameConfig.RANCH_MOOD_TREAT and gs.flowers == 10 - GameConfig.RANCH_SNACK_FLOWERS - int(GameConfig.RANCH_KINDS[&"bee"].treat_amount),
		"bees love flowers")
	arcade.set_state_mods(&"test_ranch", {&"ranch_mood": [0.0, 2.0]})
	t.check(gs.get_ranch_mood_gain(10) == 20 and gs.get_ranch_mood_gain(-10) == -10, "ranch_mood mods help the good changes only")
	arcade.set_state_mods(&"test_ranch", {})
	# The trough.
	var trough = area.trough
	t.check(trough.get_interact_prompt().begins_with("[E] Fill the trough (0/") and trough.can_repeat_interact(), "the trough asks to be filled (hold E)")
	var flowers0: int = gs.flowers
	trough.interact(player)
	t.check(gs.get_ranch_feed() == 1 and gs.get_item_count(&"fiber") == 0 and gs.flowers == flowers0, "a portion is made of fiber first")
	trough.interact(player)
	t.check(gs.get_ranch_feed() == 2 and gs.flowers == flowers0 - GameConfig.RANCH_FEED_FLOWERS, "then of %d flowers" % GameConfig.RANCH_FEED_FLOWERS)
	gs.flowers = 0
	t.check(gs.get_ranch_feed_problem() == "You carry nothing they eat" and gs.add_ranch_feed() == &"", "nothing to feed: nothing happens")
	gs.add_item(&"berry", 20)
	for i in 20:
		gs.add_ranch_feed()
	t.check(gs.get_ranch_feed() == GameConfig.RANCH_TROUGH_SIZE and gs.get_ranch_feed_problem() == "The trough is full"
		and gs.get_item_count(&"berry") == 20 - (GameConfig.RANCH_TROUGH_SIZE - 2), "the trough holds %d portions" % GameConfig.RANCH_TROUGH_SIZE)

	print("  products by mood")
	var sad: int = GameConfig.RANCH_MOOD_SAD
	var happy: int = GameConfig.RANCH_MOOD_HAPPY
	var prime: int = GameConfig.RANCH_MOOD_PRIME
	t.check(gs.get_ranch_yield(&"snail", sad - 1) == 0 and gs.get_ranch_yield(&"snail", sad) == 1 and gs.get_ranch_yield(&"snail", happy) == 2
		and gs.get_ranch_yield(&"snail", prime) == 3, "sad: nothing, fine: 1, happy: 2, overjoyed: 3")
	var per: int = GameConfig.RANCH_BEE_BLOOMS_PER_HONEY
	t.check(gs.get_ranch_yield(&"bee", sad, per) == 2 and gs.get_ranch_yield(&"bee", sad, per * 50) == 1 + GameConfig.RANCH_BEE_BLOOM_MAX
		and gs.get_ranch_yield(&"bee", sad - 1, per * 50) == 0 and gs.get_ranch_yield(&"snail", sad, per * 50) == 1, "bees make more honey when the fields bloom")
	gs.upgrade_levels[&"ranch_breeds"] = 2
	t.check(gs.get_ranch_yield(&"snail", happy - 2 * GameConfig.RANCH_BREED_MOOD) == 2, "Better Breeds count as extra mood")
	gs.upgrade_levels.erase(&"ranch_breeds")
	arcade.set_state_mods(&"test_ranch", {&"ranch_yield": [1.0, 1.0], &"ranch_price": [0.0, 2.0]})
	t.check(gs.get_ranch_yield(&"snail", sad) == 2 and gs.get_ranch_product_price(&"honey") == 2 * int(GameConfig.RANCH_PRODUCT_PRICES[&"honey"]),
		"state mods: ranch_yield and ranch_price")
	arcade.set_state_mods(&"test_ranch", {})
	var plot = t.get_first_node_in_group("red_plot")
	for i in 6:
		plot.spots[i].plant(&"daisy")
		plot.spots[i].stage = 5
	t.check(area.count_blooms() == 6, "the ranch counts the blooms on your fields")

	print("  the morning")
	# Yesterday: the snail was petted and treated, the trough is full.
	snail["mood"] = happy - GameConfig.RANCH_MOOD_FED
	beetle["mood"] = sad - GameConfig.RANCH_MOOD_FED - 1
	bee["mood"] = sad - GameConfig.RANCH_MOOD_FED
	bee["petted"] = true
	beetle["petted"] = true
	var report: Dictionary = gs.ranch_dawn(6)
	t.check(int(snail.mood) == happy and int(snail.ready) == 2 and int(beetle.ready) == 0 and int(bee.ready) == 1 + 6 / per,
		"fed animals cheer up; products follow the mood (snail 2, sad beetle 0, bees +blooms)")
	t.check(int(report.products) == 2 + 1 + 6 / per and int(report.hungry) == 0 and String(report.baby) == "" and not bool(report.weather), "the report counts them")
	t.check(not bool(snail.petted) and not bool(snail.treated) and gs.get_ranch_feed() == GameConfig.RANCH_TROUGH_SIZE - 3, "a new day: every animal ate a portion and wants a pet again")
	await t.wait_frames(2)
	t.check(snail_node.bubble.visible and snail_node.get_action() == &"collect" and snail_node.get_interact_prompt() == "[E] Collect 2 Snail Silk", "a bubble shows what waits; E collects")
	var stat0: int = medals.get_stat("products_collected")
	progress.clear()
	collected.clear()
	snail_node.interact(player)
	t.check(gs.get_item_count(&"snail_silk") == 2 and int(snail.ready) == 0 and int(progress.get(&"ranch", 0)) == 2
		and medals.get_stat("products_collected") == stat0 + 2 and collected == [[&"snail_silk", 2]], "2 snail silk in the bag (progress ranch, Medals products_collected, the signal)")
	await t.wait_frames(2)
	t.check(not snail_node.bubble.visible and snail_node.get_action() == &"pet", "then it wants its pet")
	# Hungry and lonely.
	gs.get_extra(&"ranch")["feed"] = 0
	mood0 = int(snail.mood)
	report = gs.ranch_dawn(0)
	t.check(int(report.hungry) == 3 and int(snail.mood) == mood0 + GameConfig.RANCH_MOOD_HUNGRY + GameConfig.RANCH_MOOD_LONELY, "an empty trough and no pet: the mood drops")
	gs.upgrade_levels[&"ranch_feeder"] = 1
	report = gs.ranch_dawn(0)
	t.check(int(report.hungry) == 0 and gs.get_ranch_feed() == GameConfig.RANCH_AUTO_FEED - 3, "the Auto-Feeder fills %d portions every morning" % GameConfig.RANCH_AUTO_FEED)
	gs.upgrade_levels.erase(&"ranch_feeder")
	for a: Dictionary in gs.get_ranch_animals():
		a["ready"] = GameConfig.RANCH_READY_MAX
		a["mood"] = 80
	gs.get_extra(&"ranch")["feed"] = 8
	report = gs.ranch_dawn(0)
	t.check(int(snail.ready) == GameConfig.RANCH_READY_MAX and int(report.products) == 0, "an animal holds at most %d products" % GameConfig.RANCH_READY_MAX)
	# Weather (SEASON provides GameState.get_weather(); the ranch only guards it).
	if not gs.has_method("get_weather"):
		t.check(not gs.is_ranch_bad_weather(), "no weather system: never bad weather")
	else:
		t.check(gs.is_ranch_bad_weather() == GameConfig.RANCH_BAD_WEATHER.has(gs.get_weather()), "bad weather follows GameState.get_weather()")
	# Selling.
	for a: Dictionary in gs.get_ranch_animals():
		gs.collect_ranch_animal(int(a.id))
	var value: int = gs.get_ranch_product_value()
	var coins0: int = gs.coins
	t.check(gs.get_ranch_product_count() == 2 + 3 * GameConfig.RANCH_READY_MAX and value > 0, "the bag holds the products")
	t.check(gs.sell_ranch_products() == value and gs.coins == coins0 + value and gs.get_ranch_product_count() == 0, "SELL pays their prices")

	print("  babies")
	gs.day_number = 1
	gs.get_extra(&"ranch")["feed"] = 8
	for a: Dictionary in gs.get_ranch_animals():
		a["mood"] = 50
		a["petted"] = true
	beetle["mood"] = GameConfig.RANCH_BABY_MOOD
	owned0 = medals.get_stat("animals_owned")
	report = gs.ranch_dawn(0)
	t.check(String(report.baby) == "beetle" and gs.get_ranch_animals().size() == 4 and medals.get_stat("animals_owned") == owned0 + 1, "a very happy beetle has a baby")
	var baby: Dictionary = gs.get_ranch_animals()[3]
	await t.wait_frames(2)
	var baby_node = area.get_animal(int(baby.id))
	t.check(String(baby.kind) == "beetle" and int(baby.baby) == GameConfig.RANCH_BABY_DAYS and baby_node != null and baby_node.is_baby()
		and baby_node.sprite.scale.x < 0.5, "the baby is small")
	for a: Dictionary in gs.get_ranch_animals():
		a["petted"] = true
	beetle["mood"] = 100
	baby["mood"] = 100
	report = gs.ranch_dawn(0)
	t.check(String(report.baby) == "" and int(baby.ready) == 0 and int(baby.baby) == 0, "one baby per season; a baby gives nothing while it grows")
	baby["petted"] = true
	beetle["petted"] = true
	gs.day_number = 1 + GameConfig.SEASON_DAYS
	gs.get_extra(&"ranch")["feed"] = 8
	report = gs.ranch_dawn(0)
	t.check(int(baby.ready) > 0 and String(report.baby) == "beetle" and gs.get_ranch_animals().size() == 5, "grown up it gives milk; next season, another baby")
	report = gs.ranch_dawn(0)
	t.check(String(report.baby) == "" and gs.get_ranch_animals().size() == gs.get_ranch_capacity(), "no babies in a full pen")
	gs.day_number = 1
	await t.wait_frames(2)
	t.check(area.animals.size() == 5, "every animal has its node")

	print("  the night: rustlers")
	t.check(not gs.is_ranch_rustler_night(GameConfig.RANCH_RUSTLER_FROM_NIGHT - 1) and gs.is_ranch_rustler_night(GameConfig.RANCH_RUSTLER_FROM_NIGHT), "rustlers come from night %d" % GameConfig.RANCH_RUSTLER_FROM_NIGHT)
	gs.upgrade_levels[&"ranch_fence"] = 1
	t.check(gs.is_ranch_rustler_night(5) and is_equal_approx(gs.get_ranch_rustler_break_sec(), GameConfig.RANCH_RUSTLER_BREAK_SEC * 2.0), "fence level 1: he needs twice as long")
	gs.upgrade_levels[&"ranch_fence"] = 2
	events.upgrade_purchased.emit(&"ranch_fence", 2)
	await t.wait_frames(2)
	t.check(gs.is_ranch_guarded() and not gs.is_ranch_rustler_night(5) and (area.pen.get_node("FenceBack") as Sprite2D).texture.resource_path.ends_with("fence_back_2.png"),
		"fence level 2 keeps rustlers out (and looks it)")
	gs.upgrade_levels.erase(&"ranch_fence")
	events.upgrade_purchased.emit(&"ranch_fence", 0)
	gs.coins = 0
	t.check(gs.get_ranch_watch_problem() == "Not enough coins" and not gs.buy_ranch_watch(), "the watch beetle costs coins")
	gs.coins = 1000
	t.check(gs.buy_ranch_watch() and gs.coins == 1000 - GameConfig.RANCH_WATCH_COST and gs.is_ranch_guarded() and not gs.is_ranch_rustler_night(5), "a watch beetle guards the pen")
	await t.wait_frames(2)
	t.check(area.watch != null and area.pen.has_node("Kennel"), "he patrols in front of the gate")
	gs.get_extra(&"ranch").erase("watch")
	events.ranch_changed.emit()
	await t.wait_frames(2)
	t.check(area.watch == null and not gs.is_ranch_guarded(), "(test: the watch beetle is sent away again)")
	# Night 2, scripted run: nothing comes by itself.
	gs.day_number = 2
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(tm.is_night() and not area.rustlers_on() and area._rustler_in < 0.0, "scripted runs: no rustler unless enabled_override is set")
	snail["ready"] = 0
	snail["petted"] = false
	t.check(snail_node._asleep and snail_node.get_action() == &"", "the animals sleep at night (no petting)")
	area.enabled_override = 1
	area.timing_scale = 0.02
	area._on_night_started(2)
	t.check(area._rustler_in > 0.0, "with the override the rustler is on his way")
	for i in 40:
		await t.physics_frame
		if area.rustler != null:
			break
	t.check(area.rustler != null and warned[0] == 1 and t.get_nodes_in_group("ranch_rustler").size() == 1, "he appears with one warning")
	var thief = area.rustler.helper
	t.check(thief.is_in_group("enemy") and thief.global_position.distance_to(GameConfig.RANCH_RUSTLER_SPAWN) < 40.0, "a blue minion at the west edge of the meadow")
	# Skip the walk: put him at the gate.
	thief.global_position = area.get_gate_position() + Vector2(0, 4)
	var moods: Array = []
	for a: Dictionary in gs.get_ranch_animals():
		moods.append(int(a.mood))
	for i in 120:
		await t.physics_frame
		if area.rustler.is_carrying():
			break
	var job = area.rustler
	t.check(job.is_carrying() and bool(job.victim.get("taken", false)) and String(job.victim.kind) != "bee", "he breaks in and grabs an animal (never the hive)")
	t.check(int(gs.get_ranch_animals()[0].mood) == maxi(0, moods[0] + GameConfig.RANCH_MOOD_SCARED), "everybody is scared")
	await t.wait_frames(2)
	var victim_node = area.get_animal(int(job.victim.id))
	t.check(victim_node != null and not victim_node.visible and victim_node.get_action() == &"", "the animal is gone from the pen")
	var count0: int = gs.get_ranch_animals().size()
	thief.health.take_damage(99999)
	await t.wait_frames(3)
	t.check(rustled == [[StringName(victim_node.kind), true]] and not victim_node.is_taken() and gs.get_ranch_animals().size() == count0 and not job.is_active(),
		"knock him out: the animal is back (Events.ranch_animal_rustled saved)")
	await t.wait_frames(2)
	t.check(victim_node.visible, "and it is in the pen again")
	# The second one gets away.
	rustled.clear()
	var thief2 = area.spawn_rustler(area.get_gate_position() + Vector2(0, 4))
	for i in 120:
		await t.physics_frame
		if area.rustler.is_carrying():
			break
	var lost_id := int(area.rustler.victim.get("id", 0))
	thief2.global_position = GameConfig.RANCH_RUSTLER_SPAWN + Vector2(10, 0)
	for i in 60:
		await t.physics_frame
		if not area.rustler.is_active():
			break
	await t.wait_frames(3)
	t.check(lost_id > 0 and gs.get_ranch_animal(lost_id).is_empty() and gs.get_ranch_animals().size() == count0 - 1 and rustled.size() == 1 and rustled[0][1] == false
		and area.get_animal(lost_id) == null, "a rustler who gets home takes the animal for good")
	# Only bees left: he empties the hives.
	for a: Dictionary in gs.get_ranch_animals().duplicate():
		if String(a.kind) != "bee":
			gs.remove_ranch_animal(int(a.id))
	bee["ready"] = 3
	area.spawn_rustler(area.get_gate_position() + Vector2(0, 4))
	for i in 120:
		await t.physics_frame
		if area.rustler.state == 2:
			break
	t.check(not area.rustler.is_carrying() and int(bee.ready) == 0, "with only bees he empties the hives")
	area.enabled_override = -1
	area.timing_scale = 1.0

	print("  dawn, save and load")
	gs.buy_ranch_animal(&"ladybug")
	bee["mood"] = 70
	bee["petted"] = true
	gs.get_extra(&"ranch")["feed"] = 4
	var messages: Array = []
	var on_message := func(text: String) -> void: messages.append(text)
	events.show_message.connect(on_message)
	tm.advance_phase()
	await t.wait_frames(4)
	t.check(tm.is_day() and t.get_nodes_in_group("ranch_rustler").is_empty() and area.rustler == null, "at dawn the rustler is gone")
	t.check(int(bee.ready) > 0 and messages.any(func(m: String) -> bool: return m.contains("new products")), "the morning runs by itself: products and a message")
	events.show_message.disconnect(on_message)
	var saver: Node = t.root.get_node("SaveManager")
	var ladybug: Dictionary = gs.get_ranch_animals()[1]
	ladybug["taken"] = true
	t.check(saver.save_game(), "the game saves")
	var bee_ready := int(bee.ready)
	gs.reset()
	t.check(not gs.has_ranch_pen(), "(reset clears the ranch)")
	t.check(saver.load_game(), "and loads")
	await t.wait_frames(6)
	area = t.get_first_node_in_group("ranch_area")
	t.check(gs.has_ranch_pen() and gs.get_ranch_animals().size() == 2 and int(gs.get_ranch_animals()[0].ready) == bee_ready
		and gs.get_ranch_feed() == 2, "the ranch comes back: pen, animals, products, feed")
	t.check(area.pen != null and area.animals.size() == 2 and not bool(gs.get_ranch_animals()[1].get("taken", false))
		and area.get_animal(int(gs.get_ranch_animals()[1].id)).visible, "the world shows it; nobody is still being carried after a load")
	t.check(gs.collect_ranch_animal(int(gs.get_ranch_animals()[0].id)) == bee_ready and gs.get_item_count(&"honey") == bee_ready, "loaded animals work (numbers came back as floats)")

	events.progress_made.disconnect(on_progress)
	events.ranch_product_collected.disconnect(on_collected)
	events.ranch_animal_rustled.disconnect(on_rustled)
	events.ranch_rustler_warned.disconnect(on_warned)
	events.nav_changed.disconnect(on_nav)


func _solid_at(space: PhysicsDirectSpaceState2D, pos: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = pos
	query.collision_mask = 8
	return not space.intersect_point(query, 1).is_empty()
