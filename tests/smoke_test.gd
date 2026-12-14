extends SceneTree
## Headless smoke test. Boots the real game, plays through a day and a night
## with scripted actions, and checks the save file round-trips.
##
## Run:  godot --headless --path . -s res://tests/smoke_test.gd
## Exit code 0 = pass, 1 = fail.
## NOTE: a -s script compiles BEFORE autoloads exist, so this file must not
## name classes that use autoloads (Player, House, ...). Use untyped vars and
## plain ints for their enums (CropSpot.Stage: EMPTY=0, SEEDED=1, BLOOMING=5;
## Neighbor.State: MARCH=1). Run it before every commit (docs/HOW_TO.md).

var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, what: String) -> void:
	if condition:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		_failures.append(what)


func wait_frames(n: int) -> void:
	for i in n:
		await process_frame


func wait_sec(sec: float) -> void:
	await create_timer(sec).timeout


## Attack with the equipped weapon (attacks happen on the next physics frame).
func swing(player) -> void:
	while player.is_busy():  # a farm/chop action finishes first
		await physics_frame
	player._attack_cooldown = 0.0
	player.attack()
	await physics_frame
	await physics_frame


## Fresh run in main.tscn with the test-friendly settings (no random crits or
## golden flowers, Progress/Arcade paused, no hit-stop). Sections start with this.
func new_game() -> void:
	var gs: Node = root.get_node("GameState")
	gs.reset()
	root.get_node("TimeManager").reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Progress").reset()
	root.get_node("Arcade").reset()
	root.get_node("Arcade").clear_buffs()
	gs.crit_chance_override = 0.0
	gs.golden_chance_override = 0.0
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	paused = false
	Engine.time_scale = 1.0
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait_frames(5)


## v0.6: every tests/sections/*.gd file (sorted by name) is a test section with
## `func run(t) -> void` (t = this runner: t.check(), t.new_game(), t.wait_frames(),
## t.wait_sec(), t.swing(), t.root ...). Same rules as this file: no class names
## that use autoloads; get autoloads with t.root.get_node("Name").
func run_sections() -> void:
	var dir := DirAccess.open("res://tests/sections")
	if dir == null:
		return
	var files: Array[String] = []
	for f in dir.get_files():
		if f.ends_with(".gd"):
			files.append(f)
	files.sort()
	# SMOKE_ONLY=75_fun (any part of a file name; several with commas: 03_loc,62_ui) runs
	# just the matching sections.
	var only := OS.get_environment("SMOKE_ONLY")
	for f in files:
		if only != "" and not Array(only.split(",", false)).any(func(p: String) -> bool: return f.contains(p.strip_edges())):
			continue
		print("Section ", f.get_basename())
		var section: Object = load("res://tests/sections/" + f).new()
		await section.run(self)


func _run() -> void:
	# Fail instead of hanging forever if something stalls.
	create_timer(420.0).timeout.connect(func() -> void:
		print("TIMEOUT"); quit(1))
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	var progress: Node = root.get_node("Progress")
	sm.delete_save()
	# Exact numbers: no random crits / golden flowers, no goal or combo coins,
	# no hit-stop slow-motion (sections below switch these on to test them).
	gs.crit_chance_override = 0.0
	gs.golden_chance_override = 0.0
	progress.paused = true
	Fx.hit_stop_enabled = false
	root.get_node("Arcade").paused = true
	root.get_node("Medals").persist = false

	print("Title screen")
	change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await wait_frames(3)
	check(current_scene.name == "TitleScreen", "title screen loads")

	print("New game")
	gs.reset()
	tm.reset()
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait_frames(5)
	check(current_scene.name == "Main", "main scene loads")
	check(tm.running and tm.is_day(), "day clock running")
	check(gs.coins == GameConfig.START_COINS, "start coins")
	check(gs.owned_weapons == [&"fists"] and gs.equipped_weapon == &"fists", "start with fists only")

	var player = get_first_node_in_group("player")
	var plot = get_first_node_in_group("red_plot")
	var blue_plot = get_first_node_in_group("blue_plot")
	var red_house = get_first_node_in_group("red_house")
	var blue_house = get_first_node_in_group("blue_house")
	var neighbor = get_first_node_in_group("enemy")
	check(player != null and red_house != null and blue_house != null and neighbor != null, "world nodes exist")
	check(plot != null and blue_plot != null, "both farm plots exist")
	check(plot.spots.size() == 8 and blue_plot.spots.size() == 8, "plots have 8 spots each")

	print("Camera + collision")
	var cam = player.get_node("Camera2D")
	check(cam.is_current() and cam.zoom == Vector2.ONE * GameConfig.CAMERA_ZOOM, "zoomed camera follows player")
	var house_side := Transform2D(0.0, red_house.global_position + Vector2(-110, -20))
	check(player.test_move(house_side, Vector2(120, 0)), "player bumps into a house")
	var behind := Transform2D(0.0, red_house.global_position + Vector2(0, -120))
	check(not player.test_move(behind, Vector2(60, 0)), "player can walk behind a house")

	print("Farming: one seed at a time + watering")
	var spot = plot.spots[0]
	spot.interact(player)
	check(spot.stage == 1, "planting one seed")
	check(plot.spots[1].stage == 0, "other spots stay empty")
	check(gs.coins == GameConfig.START_COINS - GameConfig.SEED_COST, "one seed costs SEED_COST")
	check(spot.is_thirsty(), "new seed needs water")
	await wait_frames(10)
	check(spot.progress == 0.0, "dry plant does not grow")
	spot.interact(player)
	check(spot.water > 0.0 and not spot.is_thirsty(), "watering")
	await wait_frames(10)
	check(spot.progress > 0.0, "watered plant grows")
	for i in 4:
		spot.water = GameConfig.WATER_LASTS_SEC
		spot.progress = GameConfig.GROWTH_STAGE_SEC
		await wait_frames(2)
	check(spot.stage == 5, "flowers bloom")
	spot.interact(player)
	check(gs.flowers >= GameConfig.FLOWERS_PER_SPOT and spot.stage == 0, "harvest gives flowers and empties spot")
	var flowers_now: int = gs.flowers
	var earned: int = gs.sell_all_flowers()
	check(earned == flowers_now * GameConfig.FLOWER_SELL_PRICE, "selling gives coins")

	print("Neighbor farms his plot")
	Engine.time_scale = 4.0
	var planted := false
	for i in 900:
		await physics_frame
		for s2 in blue_plot.spots:
			if s2.stage > 0:
				planted = true
		if planted:
			break
	Engine.time_scale = 1.0
	check(planted, "neighbor plants his own spots during the day")
	check(blue_plot.spots[0].get_interact_prompt().begins_with("Neighbor"), "his spots are not yours to farm")

	print("Upgrades")
	gs.add_coins(500)
	check(gs.buy_upgrade(&"house_walls"), "buy house upgrade")
	check(red_house.health.max_health == GameConfig.HOUSE_BASE_HP + 50, "house walls raise max HP")
	check(gs.buy_upgrade(&"farm_fertilizer"), "buy farm upgrade")
	check(is_equal_approx(gs.get_growth_multiplier(), 1.25), "fertilizer speeds growth")
	check(UpgradeCatalog.all().size() == UpgradeCatalog.PATHS.size(), "catalog has all upgrades")
	for data in UpgradeCatalog.all():
		check(String(data.id) != "" and data.display_name != "", "upgrade %s has id + name" % data.id)

	print("Weapons")
	check(WeaponCatalog.all().size() == WeaponCatalog.PATHS.size(), "all weapons load")
	check(gs.buy_weapon(&"sword") and gs.equipped_weapon == &"sword", "buy + auto-equip sword")
	check(player.weapon_sprite.visible, "sword shows in hand")
	check(not gs.buy_weapon(&"sword"), "can't buy the same weapon twice")
	check(gs.buy_weapon(&"bow") and gs.equipped_weapon == &"bow", "buy bow")
	gs.cycle_weapon()
	check(gs.equipped_weapon == &"fists", "Q cycles weapons")
	check(not player.weapon_sprite.visible, "fists = empty hand")

	print("Night")
	tm.advance_phase()
	await wait_frames(2)
	check(tm.is_night(), "night starts")
	check(neighbor.state == 1, "neighbor marches at night")
	player.global_position = Vector2(200, 600)  # out of the way
	var hp_before: int = red_house.health.current_health
	for i in 600:
		await physics_frame
		if red_house.health.current_health < hp_before:
			break
	check(red_house.health.current_health < hp_before, "neighbor damages your house")

	print("Steal")
	var bspot = blue_plot.spots[7]
	bspot.stage = 5
	bspot._refresh_visual(false)
	var fl: int = gs.flowers
	bspot.interact(player)
	check(gs.flowers == fl + GameConfig.FLOWERS_PER_SPOT and bspot.stage == 0, "steal blue flowers at night")

	print("Combat")
	player.global_position = neighbor.global_position + Vector2(-30, 0)
	player.aim = Vector2.RIGHT
	await physics_frame
	await physics_frame
	gs.equip_weapon(&"fists")
	var n_hp: int = neighbor.health.current_health
	await swing(player)
	check(neighbor.health.current_health == n_hp - gs.get_player_damage(), "fists hurt neighbor")
	gs.equip_weapon(&"sword")
	player.global_position = neighbor.global_position + Vector2(-50, 0)
	n_hp = neighbor.health.current_health
	await swing(player)
	check(neighbor.health.current_health == n_hp - gs.get_weapon_damage(WeaponCatalog.get_by_id(&"sword")), "sword hurts neighbor, longer reach")
	gs.equip_weapon(&"bow")
	player.global_position = neighbor.global_position + Vector2(-220, 0)
	n_hp = neighbor.health.current_health
	await swing(player)
	for i in 90:
		await physics_frame
		if neighbor.health.current_health < n_hp:
			break
	check(neighbor.health.current_health == n_hp - gs.get_weapon_damage(WeaponCatalog.get_by_id(&"bow")), "arrow flies and hurts neighbor")
	gs.equip_weapon(&"fists")
	gs.add_coins(100)
	gs.buy_upgrade(&"house_thorns")
	n_hp = neighbor.health.current_health
	red_house.take_damage(1, neighbor)
	check(neighbor.health.current_health == n_hp - 3, "thorny fence hurts attacker")

	print("Raid")
	var coins_before: int = gs.coins
	blue_house.take_damage(99999, player)
	check(blue_house.is_destroyed(), "blue house can be destroyed")
	check(gs.coins == coins_before + GameConfig.RAID_REWARD_COINS, "raid reward paid")

	print("Dawn + autosave")
	tm.advance_phase()
	await wait_frames(3)
	check(tm.is_day() and gs.day_number == 2, "day 2 starts")
	check(not blue_house.is_destroyed(), "blue house rebuilt")
	check(sm.has_save(), "autosaved at dawn")

	print("Load")
	var saved_coins: int = gs.coins
	gs.coins = 0
	tm.reset()
	check(sm.load_game(), "load_game succeeds")
	check(gs.coins == saved_coins and gs.day_number == 2, "coins and day restored")
	check(gs.get_upgrade_level(&"house_walls") == 1, "upgrades restored")
	check(gs.owns_weapon(&"sword") and gs.owns_weapon(&"bow"), "weapons restored")

	print("Interiors")
	var ysort = current_scene.get_node("Overworld/YSort")
	var shop_room = ysort.get_node("ShopInterior")
	check(tm.is_day(), "(it is day)")
	ysort.get_node("Shop").interact(player)
	await wait_sec(0.8)
	check(player.current_interior == shop_room and shop_room.get_bounds().has_point(player.global_position), "enter the shop")
	check(player.camera.limit_left == int(shop_room.global_position.x), "camera locked to the room")
	shop_room.get_node("Shopkeeper").interact(player)
	var menu = current_scene.get_node("ShopMenu")
	check(menu.visible, "shopkeeper opens the shop menu")
	menu.close()
	shop_room.get_node("ExitDoor").interact(player)
	await wait_sec(0.8)
	check(player.current_interior == null and player.global_position.distance_to(current_scene.get_node("Overworld/Markers/ShopOutside").global_position) < 1.0, "exit the shop")

	ysort.get_node("BlueHouseDoor").interact(player)
	await wait_sec(0.8)
	check(player.current_interior == null, "neighbor's door locked by day")

	var red_room = ysort.get_node("RedHouseInterior")
	ysort.get_node("RedHouseDoor").interact(player)
	await wait_sec(0.8)
	check(player.current_interior == red_room, "enter your house")
	player.health.take_damage(40)
	red_room.get_node("Bed").interact(player)
	check(player.health.current_health == player.health.max_health, "nap heals to full")
	player.health.take_damage(10)
	red_room.get_node("Bed").interact(player)
	check(player.health.current_health < player.health.max_health, "only one nap per day")
	red_room.get_node("ExitDoor").interact(player)
	await wait_sec(0.8)

	tm.advance_phase()
	var blue_room = ysort.get_node("BlueHouseInterior")
	ysort.get_node("BlueHouseDoor").interact(player)
	await wait_sec(0.8)
	check(player.current_interior == blue_room, "sneak into neighbor's house at night")
	var coins_before_loot: int = gs.coins
	blue_room.get_node("Chest").interact(player)
	check(gs.coins == coins_before_loot + gs.get_chest_loot(), "loot his chest")
	blue_room.get_node("Chest").interact(player)
	check(gs.coins == coins_before_loot + gs.get_chest_loot(), "chest only once per night")
	blue_room.get_node("ExitDoor").interact(player)
	await wait_sec(0.8)
	check(player.current_interior == null, "back outside")

	print("Homestead: more fields")
	tm.advance_phase()
	await wait_frames(3)
	check(tm.is_day() and gs.day_number == 3, "(day 3)")
	var ground = current_scene.get_node("Overworld/Ground")
	var field2 = ground.get_node("Field2")
	var field3 = ground.get_node("Field3")
	check(not field2.is_unlocked() and field2.for_sale_sign.visible, "extra field starts for sale")
	check(field2.spots[0].collision_layer == 0, "locked field can't be planted")
	gs.add_coins(500)
	field3.for_sale_sign.interact(player)
	check(not field3.is_unlocked(), "fields are bought in order")
	field2.for_sale_sign.interact(player)
	check(field2.is_unlocked() and gs.get_field_count() == 2, "buy a field at its FOR SALE sign")
	check(field2.spots[0].collision_layer == 16 and not field2.for_sale_sign.visible, "bought field can be planted")

	print("Watering feel")
	player.global_position = field2.global_position + Vector2(0, 10)
	await wait_frames(3)
	check(field2.spots[0].show_details, "water meters show near your field")
	Engine.time_scale = 3.0
	Input.action_press("interact")
	for i in 600:  # until nothing in reach needs planting or watering
		await physics_frame
		var target = player._current_interactable
		if i > 10 and not player.is_busy() and (target == null or not target.has_player_action()):
			break
	Input.action_release("interact")
	Engine.time_scale = 1.0
	var planted_count := 0
	var all_watered := true
	for s2 in field2.spots:
		if s2.stage > 0:
			planted_count += 1
			all_watered = all_watered and s2.water > 0.0
	check(planted_count >= 3, "holding E plants spot after spot (%d)" % planted_count)
	check(all_watered, "holding E also waters them")
	await wait_sec(0.6)
	for s2 in field2.spots:
		s2.stage = 2
		s2.water = 0.0
	field2.spots[2].interact(player)
	check(field2.spots[1].water == 0.0, "(no splash without the Big Watering Can)")
	gs.buy_upgrade(&"farm_watering_can")
	for s2 in field2.spots:
		s2.water = 0.0
	field2.spots[2].interact(player)
	var splashed := 0
	for s2 in field2.spots:
		if s2.water > 0.0:
			splashed += 1
	check(splashed >= 3, "Big Watering Can splashes nearby plants (%d)" % splashed)
	field2.spots[3].water = GameConfig.WATER_LASTS_SEC * 0.5
	check(field2.spots[3].can_water() and field2.spots[3].get_interact_prompt().begins_with("[E] Top up"), "top up water before it runs dry")

	print("Trees and wood")
	var tree = ysort.get_node("Tree4")
	var wood_before: int = gs.wood
	for i in GameConfig.CHOPS_PER_TREE:
		tree.interact(player)
	check(not tree.is_standing() and gs.wood == wood_before + GameConfig.WOOD_PER_TREE, "chop a tree for wood")
	tree.interact(player)
	check(gs.wood == wood_before + GameConfig.WOOD_PER_TREE, "a stump gives nothing")

	print("Village + helpers")
	var site1 = ysort.get_node("VillageSite1")
	site1.interact(player)
	var bmenu = current_scene.get_node("BuildMenu")
	check(bmenu.visible and paused, "an empty lot opens the build menu")
	bmenu.close()
	gs.wood = 0
	check(gs.get_build_problem(&"farmhand_hut") == "Not enough wood", "huts need wood")
	check(not gs.build("VillageSite1", &"farmhand_hut"), "can't build without wood")
	gs.add_wood(100)
	gs.add_coins(300)
	check(BuildingCatalog.all().size() == BuildingCatalog.PATHS.size(), "all buildings load")
	check(gs.build("VillageSite1", &"farmhand_hut"), "build a farmhand hut")
	await wait_frames(2)
	check(site1.helper != null and site1.helper.job == GameConfig.HelperJob.FARMER, "a farmhand moves in")
	check(site1.body.collision_layer == 8, "the hut is solid")
	check(not gs.build("VillageSite1", &"guard_hut"), "one building per lot")
	check(gs.build("VillageSite2", &"woodcutter_hut") and gs.build("VillageSite3", &"guard_hut") \
		and gs.build("VillageSite4", &"market_stall"), "build woodcutter, guard and market stall")
	check(not gs.build("VillageSite5", &"market_stall"), "only one market stall")
	check(gs.get_helper_count() == 3, "three helpers")
	var camp = ysort.get_node("BlueCamp")
	check(camp.minions.size() == 0, "the neighbor hires at dawn, not right away")

	player.global_position = Vector2(1500, 600)  # out of the way
	for s2 in field2.spots:
		s2.stage = 2
		s2.water = 0.0
	var wood_start: int = gs.wood
	var watered_by_helper := false
	Engine.time_scale = 4.0
	for i in 900:
		await physics_frame
		for s2 in field2.spots:
			if s2.water > 0.0:
				watered_by_helper = true
		if watered_by_helper and gs.wood > wood_start:
			break
	Engine.time_scale = 1.0
	check(watered_by_helper, "the farmhand waters your plants")
	check(gs.wood > wood_start, "the woodcutter brings wood")

	var stall = ysort.get_node("VillageSite4")
	gs.flowers = 0
	gs.add_flowers(5)
	var coins_stall: int = gs.coins
	stall.interact(player)
	check(gs.flowers == 0 and gs.coins == coins_stall + 5 * gs.get_flower_price(), "sell flowers at the market stall")
	gs.add_flowers(4)
	coins_stall = gs.coins
	tm.advance_phase()
	await wait_frames(2)
	check(tm.is_night() and gs.flowers == 0 and gs.coins == coins_stall + 4 * gs.get_flower_price(), "the stall sells leftover flowers at dusk")

	tm.advance_phase()
	await wait_frames(3)
	check(tm.is_day() and gs.day_number == 4, "(day 4)")
	check(camp.minions.size() == 3, "the neighbor hires a minion for each of your helpers")
	check(tree.is_standing(), "trees grow back at dawn")

	tm.advance_phase()
	await wait_frames(2)
	var minion = camp.minions[0]
	var m_hp: int = minion.health.current_health
	minion.take_damage(5, player)
	check(minion.health.current_health == m_hp - 5, "his minions can be hurt")
	var guard = ysort.get_node("VillageSite3").helper
	var house_hp: int = red_house.health.current_health
	var guard_fought := false
	Engine.time_scale = 4.0
	for i in 900:
		await physics_frame
		for m in camp.minions:
			if m.health.current_health < m.health.max_health and m != minion:
				guard_fought = true
		if guard_fought and red_house.health.current_health < house_hp:
			break
	Engine.time_scale = 1.0
	check(guard_fought, "your guard fights his minions")
	check(red_house.health.current_health < house_hp, "minions raid your house")
	check(site1.helper.is_asleep(), "the farmhand sleeps in his hut at night")

	print("Village save/load")
	check(sm.save_game(), "save with a village")
	var village_wood: int = gs.wood
	gs.reset()
	check(sm.load_game(), "load the village save")
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait_frames(6)
	ysort = current_scene.get_node("Overworld/YSort")
	check(gs.wood == village_wood and gs.get_helper_count() == 3, "wood and village restored")
	check(ysort.get_node("VillageSite1").helper != null, "helpers move back in after loading")
	check(current_scene.get_node("Overworld/Ground/Field2").is_unlocked(), "bought fields stay bought")
	check(ysort.get_node("BlueCamp").minions.size() == 3, "his minions come back too")

	print("Old (v1) save migrates")
	var f := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "game_state": {"coins": 7, "day_number": 4}, "time": {"phase": 0, "time_left": 50.0}, "nodes": {"farm_plot_1": {"stage": 3, "progress": 2.0}}}))
	f.close()
	check(sm.load_game(), "v1 save loads")
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait_frames(5)
	plot = get_first_node_in_group("red_plot")
	check(gs.coins == 7 and gs.day_number == 4, "v1 values restored")
	check(plot.spots[5].stage == 3, "v1 whole-plot crop becomes per-spot crops")
	check(gs.owned_weapons == [&"fists"], "v1 save gets starting weapon")
	check(gs.wood == 0 and gs.village.is_empty(), "v1 save gets an empty village")

	print("v0.5: crits, dodge, golden flowers, goals, combo, night report, blood moon")
	var events: Node = root.get_node("Events")
	gs.reset()
	tm.reset()
	sm.clear_pending()
	progress.reset()
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait_frames(5)
	player = get_first_node_in_group("player")
	plot = get_first_node_in_group("red_plot")
	red_house = get_first_node_in_group("red_house")
	neighbor = get_first_node_in_group("enemy")

	# Golden flower (forced): pays bonus coins on harvest.
	gs.golden_chance_override = 1.0
	spot = plot.spots[0]
	player.global_position = spot.global_position + Vector2(0, 30)
	spot.interact(player)
	for i in 5:
		spot.water = GameConfig.WATER_LASTS_SEC
		spot.progress = GameConfig.GROWTH_STAGE_SEC
		await wait_frames(2)
	check(spot.stage == 5 and spot.golden, "a forced golden flower blooms golden")
	var coins_b: int = gs.coins
	spot.interact(player)
	check(gs.coins == coins_b + gs.get_golden_coins() and not spot.golden, "golden harvest pays bonus coins")
	gs.golden_chance_override = 0.0

	# Daily goals: finishing a goal pays it; finishing all pays the sweep bonus.
	progress.paused = false
	progress.goals.clear()
	progress.goals.append({"kind": "plant", "text": "Plant 2 seeds", "target": 2, "count": 0,
		"reward": 7, "best": false, "night": false, "done": false})
	progress.swept = false
	var swept_bonus := [0]
	events.goals_swept.connect(func(b: int) -> void: swept_bonus[0] = b)
	coins_b = gs.coins
	events.progress_made.emit(&"plant", 1)
	check(not progress.goals[0].done, "goal counts progress")
	events.progress_made.emit(&"plant", 1)
	check(progress.goals[0].done, "goal completes at its target")
	check(swept_bonus[0] == gs.get_goal_sweep_bonus() and gs.coins == coins_b + 7 + gs.get_goal_sweep_bonus(), "goal reward + sweep bonus paid")

	# Night: crits, knockback, combo coins, dodge i-frames.
	progress.goals.clear()
	tm.advance_phase()
	await wait_frames(2)
	check(tm.is_night() and not gs.is_blood_moon(), "night 1 (no blood moon)")
	player.global_position = neighbor.global_position + Vector2(-30, 0)
	player.aim = Vector2.RIGHT
	await physics_frame
	gs.crit_chance_override = 1.0
	gs.equip_weapon(&"fists")
	var n_hp2: int = neighbor.health.current_health
	await swing(player)
	check(neighbor.health.current_health == n_hp2 - gs.get_crit_damage(gs.get_player_damage()), "critical hit does crit damage")
	check(neighbor._knockback.length() > 0.0 or neighbor.global_position.x > player.global_position.x + 30.0, "hits knock the neighbor back")
	gs.crit_chance_override = 0.0
	check(progress.combo == 1, "a hit starts a combo")
	coins_b = gs.coins
	for i in GameConfig.COMBO_COIN_EVERY - 1:
		events.player_hit_landed.emit(neighbor, 1, false)
	check(progress.combo == GameConfig.COMBO_COIN_EVERY and gs.coins == coins_b + GameConfig.COMBO_COINS, "combo pays coins every COMBO_COIN_EVERY hits")
	progress._combo_timer = 0.0
	await wait_frames(2)
	check(progress.combo == 0, "combo ends after its window")

	var p_hp: int = player.health.current_health
	player.dodge()
	await physics_frame
	await physics_frame
	check(player.is_rolling() and player.is_invulnerable(), "dodge roll gives i-frames")
	player.take_damage(10, neighbor)
	check(player.health.current_health == p_hp, "rolling through a hit takes no damage")
	await wait_sec(GameConfig.DODGE_IFRAMES_SEC + 0.1)
	player.take_damage(10, neighbor)
	check(player.health.current_health == p_hp - 10, "after the roll hits land again")

	# Dawn: the night report pays a star for each goal of the night; you wake up healed.
	var report := {}
	events.night_report_ready.connect(func(r: Dictionary) -> void: report.merge(r))
	coins_b = gs.coins
	tm.advance_phase()
	await wait_frames(3)
	check(report.get("night", 0) == 1 and report.stars[0], "night report after night 1")
	check(int(report.coins) == int(report.star_count) * gs.get_night_star_coins(1) and gs.coins >= coins_b + int(report.coins), "night stars pay coins")
	check(player.health.current_health == player.health.max_health, "you wake up at full health")
	check(progress.goals.size() == GameConfig.GOALS_PER_DAY, "new goals every morning")

	# Blood moon on night BLOOD_MOON_EVERY.
	gs.day_number = GameConfig.BLOOD_MOON_EVERY
	var base_ko: int = gs.get_neighbor_ko_reward()
	tm.advance_phase()
	await wait_frames(2)
	check(gs.is_blood_moon(), "blood moon on night %d" % GameConfig.BLOOD_MOON_EVERY)
	check(gs.get_neighbor_ko_reward() == base_ko * GameConfig.BLOOD_MOON_REWARD_MULT, "blood moon doubles fight rewards")
	var normal_hp: int = GameConfig.NEIGHBOR_BASE_HP + GameConfig.NEIGHBOR_HP_PER_NIGHT * (gs.day_number - 1)
	check(gs.get_neighbor_max_hp() == roundi(normal_hp * GameConfig.BLOOD_MOON_ENEMY_HP_MULT), "blood moon neighbor is tougher")
	tm.advance_phase()
	await wait_frames(2)

	# Save v5: records, goals and golden flowers survive; no second dawn repair on load.
	progress.paused = true
	progress.records.best_combo = 42
	plot.spots[3].stage = 5
	plot.spots[3]._set_golden(true)
	red_house.health.take_damage(30)
	var hp_at_save: int = red_house.health.current_health
	check(sm.save_game(), "save v5")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameConfig.SAVE_PATH))
	check(int(saved.version) == GameConfig.SAVE_VERSION and saved.has("progress"), "save has version + progress")
	check(sm.peek_save().get("day", 0) == gs.day_number, "title screen can peek at the save")
	progress.reset()
	tm.reset()
	check(sm.load_game(), "load v5")
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait_frames(6)
	plot = get_first_node_in_group("red_plot")
	red_house = get_first_node_in_group("red_house")
	check(int(progress.records.best_combo) == 42, "records restored")
	check(plot.spots[3].golden, "golden flower restored")
	check(red_house.health.current_health == hp_at_save, "loading does not repair the house again")
	progress.paused = true

	await run_sections()

	print("Game over")
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait_frames(5)
	red_house = get_first_node_in_group("red_house")
	red_house.take_damage(999999, null)
	await wait_frames(2)
	check(gs.is_game_over, "losing your house ends the game")

	sm.delete_save()
	paused = false
	# Let one-shot timers started by the game-over screens run out, so none is
	# still pending at exit ("ObjectDB instances leaked" warning).
	await create_timer(1.0).timeout
	print("")
	if _failures.is_empty():
		print("ALL SMOKE TESTS PASSED")
		quit(0)
	else:
		print("%d FAILURE(S): %s" % [_failures.size(), _failures])
		quit(1)
