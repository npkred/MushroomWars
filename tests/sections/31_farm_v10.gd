extends RefCounted
## v0.10 [FARM]: flower kinds (catalog, unlock by the Seed Catalog, the seed key, growth /
## thirst / yield per kind, the night flower, thorns, saved per spot), the watering can
## that runs dry + the well (water_source), the sprinkler building, the farm HUD chip.
## The can and the sprinkler are off in scripted runs unless switched on (checked first).

const KINDS: Array[StringName] = [&"marigold", &"sunflower", &"thornrose", &"moonbell"]


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var ev: Node = t.root.get_node("Events")
	var medals: Node = t.root.get_node("Medals")
	var arcade: Node = t.root.get_node("Arcade")
	var controls: Node = t.root.get_node("Controls")
	var main: Node = t.root.get_node("Main")
	var ysort: Node = main.get_node("Overworld/YSort")
	var works = ysort.get_node("FarmWorks")
	var player = t.get_first_node_in_group("player")
	var neighbor = ysort.get_node("Neighbor")
	var plot = null
	for p in t.get_nodes_in_group("red_plot"):
		if p.is_unlocked():
			plot = p
			break
	var spot = plot.spots[0]
	gs.coins = 100000
	gs.wood = 10000

	print("  catalog + art")
	t.check(FlowerCatalog.ORDER.size() == 5 and FlowerCatalog.ORDER[0] == &"daisy", "five flower kinds, the daisy first")
	t.check(FlowerCatalog.get_seed_cost(&"daisy") == GameConfig.SEED_COST
		and is_equal_approx(FlowerCatalog.get_stage_sec(&"daisy"), GameConfig.GROWTH_STAGE_SEC)
		and is_equal_approx(FlowerCatalog.get_water_sec(&"daisy"), GameConfig.WATER_LASTS_SEC)
		and FlowerCatalog.get_yield(&"daisy") == GameConfig.FLOWERS_PER_SPOT, "the daisy keeps the old numbers")
	var art_ok := true
	for kind in KINDS:
		for stage in range(1, 6):
			for v in 3:
				art_ok = art_ok and ResourceLoader.exists("res://assets/sprites/farm/hd/plant_%s_%d_%d.png" % [kind, stage, v])
		art_ok = art_ok and ResourceLoader.exists("res://assets/sprites/farm/hd/plant_gold_%s_0.png" % kind)
	for kind in FlowerCatalog.ORDER:
		art_ok = art_ok and ResourceLoader.exists(FlowerCatalog.get_icon_path(kind))
	t.check(art_ok, "every kind has its plant art per stage, a golden bloom and a seed icon")
	var in_shop := false
	for u in UpgradeCatalog.get_by_category(1):
		in_shop = in_shop or (u.id == GameConfig.SEED_CATALOG_UPGRADE and u.icon != null)
	t.check(in_shop, "the Seed Catalog shows up in the shop's FARM tab with its icon")

	print("  unlocking + the seed key")
	t.check(gs.get_unlocked_flowers() == [&"daisy"] and gs.get_selected_seed() == &"daisy", "a new game: only daisies")
	t.check(gs.get_flower_lock_problem(&"marigold") != "" and not gs.select_seed(&"marigold"), "locked kinds can't be picked")
	t.check(works.cycle_seed() == &"daisy", "the seed key does nothing with one kind")
	var picked: Array = []
	var on_seed := func(kind: StringName) -> void: picked.append(kind)
	ev.seed_selected.connect(on_seed)
	t.check(gs.buy_upgrade(GameConfig.SEED_CATALOG_UPGRADE), "buy the Seed Catalog")
	t.check(gs.get_unlocked_flowers() == [&"daisy", &"marigold"] and gs.get_selected_seed() == &"marigold"
		and picked == [&"marigold"], "level 1 unlocks the Marigold and selects it")
	gs.upgrade_levels[GameConfig.SEED_CATALOG_UPGRADE] = 4
	t.check(gs.get_unlocked_flowers().size() == 5, "level 4: all five kinds")
	controls.send_action(&"cycle_seed")
	await t.wait_frames(3)
	t.check(gs.get_selected_seed() == &"sunflower", "the cycle_seed action picks the next seed")
	for i in 3:
		works.cycle_seed()
	t.check(gs.get_selected_seed() == &"daisy", "the seed key wraps around to the daisy")
	ev.seed_selected.disconnect(on_seed)

	print("  planting + growing a kind")
	gs.select_seed(&"marigold")
	var coins: int = gs.coins
	t.check(spot.get_interact_prompt().contains("Marigold"), "the plant prompt names the seed")
	spot.interact(player)
	t.check(spot.kind == &"marigold" and gs.coins == coins - FlowerCatalog.get_seed_cost(&"marigold")
		and spot.plant_sprite.texture.resource_path.contains("plant_marigold_1_"), "you plant the selected kind and pay its seed")
	t.check(plot.get_seed_kind() == &"marigold", "the field remembers the kind for helpers")
	spot.water_plant()
	_grow(spot, 12.6)
	t.check(spot.stage == 5 and spot.get_plant_colour() == "marigold", "a Marigold blooms in 12 s on one watering")
	var daisy = plot.spots[1]
	daisy.plant()
	daisy.water_plant()
	_grow(daisy, 12.6)
	t.check(daisy.kind == &"daisy" and daisy.stage >= 2 and daisy.stage <= 3 and daisy.is_thirsty(),
		"a daisy is not half way and thirsty by then")
	var rare: int = medals.get_stat("rare_flowers")
	var flowers: int = gs.flowers
	spot.interact(player)
	t.check(gs.flowers == flowers + FlowerCatalog.get_yield(&"marigold") and medals.get_stat("rare_flowers") == rare + 1,
		"harvesting it gives its yield and bumps rare_flowers")
	spot.plant(&"sunflower")
	spot.stage = 5
	flowers = gs.flowers
	t.check(spot.steal_bloom() == 5 and gs.flowers == flowers and spot.stage == 0 and spot.kind == &"daisy",
		"steal_bloom() returns the kind's yield and empties the spot")
	daisy.trample()

	print("  helpers plant the field's kind")
	coins = gs.coins
	t.check(spot.work_as_helper() and spot.kind == &"marigold" and gs.coins == coins - 2, "a helper plants the field's kind")
	spot.trample()
	gs.coins = 1
	t.check(spot.work_as_helper() and spot.kind == &"daisy" and gs.coins == 0, "too poor for it: a daisy goes in")
	spot.trample()
	gs.coins = 100000

	print("  save")
	spot.plant(&"thornrose")
	spot.stage = 3
	var saved: Dictionary = JSON.parse_string(JSON.stringify(plot.save_data()))
	t.check(saved.spots[0].get("kind") == "thornrose" and not saved.spots[1].has("kind") and saved.get("seed") == "marigold",
		"the save keeps the kind per spot (daisies write none)")
	spot.trample()
	plot.seed_kind = &"daisy"
	plot.load_data(saved)
	t.check(spot.kind == &"thornrose" and spot.stage == 3 and plot.spots[1].kind == &"daisy" and plot.get_seed_kind() == &"marigold",
		"kinds load back; a missing kind is a daisy")
	gs.select_seed(&"moonbell")
	var gs_saved: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	gs.select_seed(&"daisy")
	gs.from_save_dict(gs_saved)
	t.check(gs.get_selected_seed() == &"moonbell", "the selected seed is saved")

	print("  the night flower + thorns")
	var bell = plot.spots[2]
	bell.plant(&"moonbell")
	bell.water_plant()
	_grow(bell, 6.0)
	t.check(bell.stage == 1 and not bell.can_grow_now() and is_equal_approx(bell.water, 30.0), "a Moonbell sleeps by day")
	var hp: int = neighbor.health.current_health
	t.check(spot.trample(neighbor) and neighbor.health.current_health == hp, "by day thorns don't prick (no fighting in daylight)")
	tm.advance_phase()
	await t.wait_frames(2)
	_grow(bell, 24.6)
	t.check(tm.is_night() and bell.stage == 5, "at night it blooms on that one watering")
	spot.plant(&"thornrose")
	spot.stage = 5
	spot._refresh_visual(false)
	hp = neighbor.health.current_health
	var taken: int = spot.steal_bloom(neighbor)
	t.check(taken == 4 and neighbor.health.current_health == hp - gs.get_flower_thorn_damage(),
		"a Thornrose pricks the thief (%d damage), who still gets the bloom" % gs.get_flower_thorn_damage())
	spot.plant(&"thornrose")
	spot.stage = 5
	neighbor.health.current_health = 1
	t.check(spot.steal_bloom(neighbor) == 0 and spot.stage == 5 and neighbor.is_knocked_out(),
		"a thief the thorns knock out takes nothing")
	spot.trample()
	bell.trample()
	tm.advance_phase()
	await t.wait_frames(2)

	print("  the watering can")
	t.check(gs.has_method("refill_watering_can") and gs.has_method("get_can_water") and gs.has_method("get_can_capacity"),
		"GameState has the can contract")
	t.check(not gs.is_can_limited() and gs.get_can_water() == gs.get_can_capacity(), "scripted runs: the can never runs dry")
	arcade.paused = false
	t.check(gs.is_can_limited(), "the real game: the can is limited")
	arcade.paused = true
	gs.can_limit_override = 1
	var cap: int = gs.get_can_capacity()
	t.check(cap == GameConfig.CAN_BASE_POURS and gs.get_can_water() == cap, "the can starts full (%d pours)" % cap)
	var changes: Array = []
	var on_can := func(w: int, c: int) -> void: changes.append([w, c])
	ev.can_water_changed.connect(on_can)
	spot.plant()
	spot.interact(player)
	t.check(spot.water > 0.0 and gs.get_can_water() == cap - 1 and changes == [[cap - 1, cap]], "watering a plant uses one pour")
	gs.get_extra(&"farm")["can_used"] = cap
	daisy.plant()
	daisy.interact(player)
	t.check(gs.get_can_water() == 0 and daisy.is_thirsty() and not daisy.has_player_action()
		and daisy.get_interact_prompt().contains("empty"), "an empty can waters nothing and says so")
	t.check(daisy.work_as_helper() and not daisy.is_thirsty(), "helpers are not limited by the can")
	t.check(gs.buy_upgrade(&"farm_watering_can") and gs.get_can_capacity() == cap + GameConfig.CAN_POURS_PER_LEVEL
		and gs.get_can_water() == GameConfig.CAN_POURS_PER_LEVEL and gs.get_watering_radius() > 0.0,
		"the Big Watering Can holds more (and still splashes)")
	cap = gs.get_can_capacity()

	print("  the well")
	var well = t.get_first_node_in_group("water_source")
	t.check(well != null and well.is_in_group("interactable") and well.global_position.is_equal_approx(GameConfig.WELL_POSITION),
		"the well stands in the farm's slot and is a water_source")
	t.check(well.wants_attention() == gs.is_can_low(), "the well shows a drop while the can is low")
	gs.get_extra(&"farm")["can_used"] = cap
	var fills: int = medals.get_stat("well_refills")
	well.interact(player)
	t.check(gs.get_can_water() == GameConfig.WELL_PULL_POURS and well.can_repeat_interact(), "one pull at the well: %d pours" % GameConfig.WELL_PULL_POURS)
	for i in 5:
		well.interact(player)
	t.check(gs.get_can_water() == cap and medals.get_stat("well_refills") == fills + 1 and not well.can_repeat_interact(),
		"holding on fills the can (well_refills counts full cans)")
	gs.get_extra(&"farm")["can_used"] = 3
	t.check(gs.refill_watering_can() == 3 and gs.get_can_water() == cap and gs.refill_watering_can() == 0,
		"refill_watering_can() fills it and returns the pours added")
	player.global_position = well.global_position + Vector2(0, 12)
	await t.wait_frames(6)
	t.check(player._current_interactable == well, "you can reach the well from in front of it")
	var props: Node = ysort.get_node_or_null("Props")
	var clear := true
	if props:
		for c in props.get_children():
			clear = clear and not (c is Node2D and Rect2(well.global_position + well.KEEP_CLEAR.position, well.KEEP_CLEAR.size).has_point(c.global_position))
	t.check(clear, "no scattered props under the well")
	gs_saved = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	gs.get_extra(&"farm")["can_used"] = 5
	gs_saved.extras.farm["can_used"] = 2
	gs.from_save_dict(gs_saved)
	t.check(gs.get_can_water() == cap - 2, "the water in the can is saved")
	ev.can_water_changed.disconnect(on_can)

	print("  the farm HUD")
	var hud = works.hud
	await t.wait_frames(2)
	t.check(hud.visible and Rect2(20, 770, 300, 90).encloses(hud.get_global_rect()), "the farm HUD sits in its region")
	t.check(hud.water == gs.get_can_water() and hud.capacity == cap and hud.seed_row_shown and hud.seed_kind == gs.get_selected_seed(),
		"it shows the can and the selected seed")
	ev.menu_visibility_changed.emit(true)
	await t.wait_frames(2)
	t.check(not hud.visible, "hidden while a menu is open")
	ev.menu_visibility_changed.emit(false)
	await t.wait_frames(2)
	t.check(hud.visible, "back when it closes")

	print("  the sprinkler")
	var data = BuildingCatalog.get_by_id(&"sprinkler")
	t.check(data != null and data.max_level == 3 and data.lot_kind == &"village" and ResourceLoader.exists(data.scene_path),
		"the Sprinkler is a village building with three levels")
	var levels_ok := true
	for suffix in ["", "_lv2", "_lv3", "_ruin", "_shadow"]:
		levels_ok = levels_ok and ResourceLoader.exists("res://assets/sprites/farm/hd/sprinkler%s.png" % suffix)
	t.check(levels_ok, "it has art per level, a ruin and a shadow")
	t.check(gs.get_build_problem(&"sprinkler") != "", "it needs a bigger village first")
	gs.village_level = 2
	t.check(gs.build("VillageSite1", &"sprinkler"), "build a Sprinkler")
	await t.wait_frames(3)
	var site = ysort.get_node("VillageSite1")
	var sprinkler = site.building_scene
	t.check(sprinkler != null and sprinkler.has_method("pulse") and not sprinkler.is_running(), "it stands, and waits in scripted runs")
	for s in plot.spots:
		s.trample()
		s.plant()
	var waters: int = medals.get_stat("sprinkler_waters")
	var seen: Array = []
	var on_sprinkle := func(id: String, count: int) -> void: seen.append([id, count])
	ev.sprinkler_watered.connect(on_sprinkle)
	var n: int = sprinkler.pulse()
	t.check(n == GameConfig.SPRINKLER_SPOTS[0] and works.has_nozzle(plot), "a pulse sends water to %d thirsty plants of the nearest field" % n)
	await t.wait_sec(GameConfig.SPRINKLER_ARC_SEC + 0.3)
	var wet := 0
	for s in plot.spots:
		wet += 0 if s.is_thirsty() else 1
	t.check(wet == n and medals.get_stat("sprinkler_waters") == waters + n and seen == [["VillageSite1", n]],
		"the arcs land: %d plants watered (sprinkler_waters, sprinkler_watered)" % wet)
	t.check(gs.get_can_water() == cap - 2, "the sprinkler doesn't use the can")
	var slow: float = gs.get_sprinkler_interval("VillageSite1")
	gs.building_levels["VillageSite1"] = 3
	t.check(gs.get_sprinkler_interval("VillageSite1") < slow and gs.get_sprinkler_spots("VillageSite1") > n
		and gs.get_sprinkler_fields("VillageSite1") > 1, "levels: faster, more plants, more fields")
	gs.sprinkler_enabled_override = 1
	sprinkler._cooldown = 0.0
	await t.wait_sec(GameConfig.SPRINKLER_ARC_SEC + 0.4)
	wet = 0
	for s in plot.spots:
		wet += 0 if s.is_thirsty() else 1
	t.check(sprinkler.is_running() and wet > n, "switched on it waters by itself on its timer")
	site.take_damage(99999)
	await t.wait_frames(2)
	t.check(not sprinkler.is_running() and sprinkler.pulse() == 0 and not works.has_nozzle(plot), "a wrecked sprinkler stops")
	ev.sprinkler_watered.disconnect(on_sprinkle)
	gs.sprinkler_enabled_override = -1
	gs.can_limit_override = -1


## Steps the spot's own clock (deterministic: no waiting for real time).
func _grow(spot, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		spot._process(0.1)
		left -= 0.1
