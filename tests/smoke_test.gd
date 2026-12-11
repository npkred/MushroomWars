extends SceneTree
## Headless smoke test. Boots the real game, plays through a day and a night
## with scripted actions, and checks the save file round-trips.
##
## Run:  godot --headless --path . -s res://tests/smoke_test.gd
## Exit code 0 = pass, 1 = fail.
## NOTE: a -s script compiles BEFORE autoloads exist, so this file must not
## name classes that use autoloads (Player, House, ...). Use untyped vars and
## plain ints for their enums (FarmPlot.Stage: SEEDED=1, BLOOMING=5;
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

	var player = get_first_node_in_group("player")
	var plot = current_scene.get_node("Overworld/Ground/FarmPlot")
	var red_house = get_first_node_in_group("red_house")
	var blue_house = get_first_node_in_group("blue_house")
	var neighbor = get_first_node_in_group("enemy")
	check(player != null and red_house != null and blue_house != null and neighbor != null, "world nodes exist")

	print("Farming")
	plot.interact(player)
	check(plot.stage == 1, "planting seeds")
	check(gs.coins == GameConfig.START_COINS - GameConfig.SEED_COST, "seeds cost coins")
	plot.progress = GameConfig.GROWTH_STAGE_SEC * 4.0
	for i in 4:
		plot.progress = GameConfig.GROWTH_STAGE_SEC
		await wait_frames(2)
	check(plot.stage == 5, "flowers bloom")
	plot.interact(player)
	check(gs.flowers == GameConfig.FLOWERS_PER_HARVEST, "harvest gives flowers")
	var earned: int = gs.sell_all_flowers()
	check(earned == GameConfig.FLOWERS_PER_HARVEST * GameConfig.FLOWER_SELL_PRICE, "selling gives coins")

	print("Upgrades")
	gs.add_coins(500)
	check(gs.buy_upgrade(&"house_walls"), "buy house upgrade")
	check(red_house.health.max_health == GameConfig.HOUSE_BASE_HP + 50, "house walls raise max HP")
	check(gs.buy_upgrade(&"farm_fertilizer"), "buy farm upgrade")
	check(is_equal_approx(gs.get_growth_multiplier(), 1.25), "fertilizer speeds growth")
	check(UpgradeCatalog.all().size() == UpgradeCatalog.PATHS.size(), "catalog has all upgrades")
	for data in UpgradeCatalog.all():
		check(String(data.id) != "" and data.display_name != "", "upgrade %s has id + name" % data.id)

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

	print("Combat")
	player.global_position = neighbor.global_position + Vector2(-30, 0)
	player.facing = 1.0
	player.attack_area.scale.x = 1.0
	await physics_frame
	await physics_frame
	var n_hp: int = neighbor.health.current_health
	player._attack_cooldown = 0.0
	player.attack()
	check(neighbor.health.current_health == n_hp - gs.get_player_damage(), "player attack hurts neighbor")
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
