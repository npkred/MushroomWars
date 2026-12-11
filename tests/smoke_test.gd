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
	player._attack_cooldown = 0.0
	player.attack()
	await physics_frame
	await physics_frame


func _run() -> void:
	# Fail instead of hanging forever if something stalls.
	create_timer(60.0).timeout.connect(func() -> void:
		print("TIMEOUT"); quit(1))
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	sm.delete_save()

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

	print("Game over")
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait_frames(5)
	red_house = get_first_node_in_group("red_house")
	red_house.take_damage(999999, null)
	await wait_frames(2)
	check(gs.is_game_over, "losing your house ends the game")

	sm.delete_save()
	paused = false
	print("")
	if _failures.is_empty():
		print("ALL SMOKE TESTS PASSED")
		quit(0)
	else:
		print("%d FAILURE(S): %s" % [_failures.size(), _failures])
		quit(1)
